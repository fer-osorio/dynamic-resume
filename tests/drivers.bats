#!/usr/bin/env bats
# Tier 1: driver behaviour against the pdflatex stub (filenames, cleanup,
# dependency checks, failure handling, generated LaTeX).

load helpers

setup() {
    make_sandbox
    use_stub
}

# Directory containing only the given tools (symlinks), for PATH tests.
tools_dir() {
    local dir="$BATS_TEST_TMPDIR/tools" t
    mkdir -p "$dir"
    for t in "$@"; do ln -sf "$(command -v "$t")" "$dir/$t"; done
    echo "$dir"
}
BASE_TOOLS=(sed tr cut paste grep cat rm mktemp dirname)

# Writes a cover-letter config with the given company/customization JSON.
write_config() {
    local path=$1 company=$2 customization=${3:-null}
    cat > "$path" <<EOF
{
  "company": $company,
  "job_requirements": { "primary": "lattice cryptography" },
  "projects": { "mode": "auto" },
  "customization": $customization
}
EOF
}

@test "resume output filename reflects every option" {
    local -a cases=(
        "--security|resume-security-engineer.pdf"
        "--crypto --thesis --soft-skills --conferences|resume-cryptography-engineer-thesis-soft-conf.pdf"
        "--applied --no-pixel-lab|resume-applied-cryptographer-no-pixel-lab.pdf"
        "--software --sec-portfolio --lang es|resume-software-engineer-sec-portfolio-es.pdf"
        "--security --no-sec-portfolio|resume-security-engineer-no-sec-portfolio.pdf"
        "--software --no-sec-portfolio|resume-software-engineer.pdf"
        "--applied --thesis --conferences --no-pixel-lab --no-sec-portfolio --lang es|resume-applied-cryptographer-thesis-conf-no-pixel-lab-no-sec-portfolio-es.pdf"
    )
    local c args want failed=()
    for c in "${cases[@]}"; do
        args=${c%%|*}; want=${c#*|}
        # shellcheck disable=SC2086
        run preview_resume $args
        [ "$status" -eq 0 ] && [ "$(expected_output)" = "$want" ] \
            || failed+=("$args -> $(expected_output) (want $want, status $status)")
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "every resume role's default projects validate and are listed in the preview" {
    local role failed=()
    for role in "${ROLES_RESUME[@]}"; do
        run preview_resume "$role"
        [ "$status" -eq 0 ] && grep -qE '^  1\. [a-z-]+$' <<<"$output" \
            || failed+=("$role: status $status: ${output: -300}")
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

# Design 17 §D2 table.
@test "per-role default projects and security portfolio" {
    local -a cases=(
        "--crypto|projectNtru projectAes projectPixelLab|true"
        "--security|projectClaudeSandbox projectNtru projectAes|true"
        "--software|projectClaudeSandbox projectOpsAutomation projectAes|false"
        "--applied|projectNtru projectAes projectPixelLab|true"
    )
    local c role want sp got failed=()
    for c in "${cases[@]}"; do
        IFS='|' read -r role want sp <<<"$c"
        run run_driver compile-resume.sh "$role"
        got=$(sed -n '/^\\def\\selectedprojects{%$/,/^}$/p' "$STUB_CAPTURE" | sed -n 's/^\\\(project[A-Za-z]*\)$/\1/p' | paste -sd' ' -)
        [ "$got" = "$want" ] && grep -qx "\\\\includesecportfolio$sp" "$STUB_CAPTURE" \
            || failed+=("$role: projects '$got' (want '$want'), portfolio $(grep -o 'includesecportfolio[a-z]*' "$STUB_CAPTURE")")
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "resume projects are written to \\selectedprojects in order" {
    use_stub
    run run_driver compile-resume.sh --applied --thesis --no-pixel-lab
    [ "$status" -eq 0 ]
    run grep -A4 '^\\def\\selectedprojects{%$' "$STUB_CAPTURE"
    [ "${lines[1]}" = '\projectNtru' ]
    [ "${lines[2]}" = '\projectAes' ]
    [ "${lines[3]}" = '\projectThesis' ]
    [ "${lines[4]}" = '}' ]
}

@test "cover output filename slugifies the company name" {
    write_config "$BATS_TEST_TMPDIR/c.json" '{ "name": "Acme & Co. Labs" }'
    run preview_cover --security --json "$BATS_TEST_TMPDIR/c.json" --lang es
    [ "$status" -eq 0 ]
    [ "$(expected_output)" = "cover-letter-acme--co-labs-security-es.pdf" ]
}

@test "resume build removes only its own auxiliary files; --clean only resume-*" {
    touch "$SANDBOX/unrelated.log" "$SANDBOX/unrelated.aux" "$SANDBOX/resume-old.log"
    run run_driver compile-resume.sh --security
    [ "$status" -eq 0 ]
    [ -f "$SANDBOX/resume-security-engineer.pdf" ]
    for f in resume-security-engineer.aux resume-security-engineer.log resume-security-engineer.out temp_resume.tex; do
        [ ! -e "$SANDBOX/$f" ] || { echo "left behind: $f"; return 1; }
    done
    [ -f "$SANDBOX/unrelated.log" ] && [ -f "$SANDBOX/unrelated.aux" ] && [ -f "$SANDBOX/resume-old.log" ]

    run run_driver compile-resume.sh --clean
    [ "$status" -eq 0 ]
    [ ! -e "$SANDBOX/resume-old.log" ]
    [ -f "$SANDBOX/unrelated.log" ] && [ -f "$SANDBOX/unrelated.aux" ]
}

@test "cover build removes only its own auxiliary files; --clean only cover-letter-*" {
    touch "$SANDBOX/unrelated.log" "$SANDBOX/cover-letter-old.log"
    run run_driver compile-cover-letter.sh --crypto --json "$FIXTURES/auto.json"
    [ "$status" -eq 0 ]
    [ -f "$SANDBOX/cover-letter-example-corp-crypto.pdf" ]
    [ ! -e "$SANDBOX/cover-letter-example-corp-crypto.log" ]
    [ ! -e "$SANDBOX/temp_cover_letter.tex" ]
    [ -f "$SANDBOX/unrelated.log" ] && [ -f "$SANDBOX/cover-letter-old.log" ]

    run run_driver compile-cover-letter.sh --clean
    [ ! -e "$SANDBOX/cover-letter-old.log" ]
    [ -f "$SANDBOX/unrelated.log" ]
}

@test "missing pdflatex is reported by both drivers" {
    local dir bash_bin
    dir=$(tools_dir "${BASE_TOOLS[@]}" python3)
    bash_bin=$(command -v bash)
    run bash -c "cd '$SANDBOX' && PATH='$dir' '$bash_bin' compile-resume.sh --security 2>&1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Missing dependency: pdflatex"* ]]
    run bash -c "cd '$SANDBOX' && PATH='$dir' '$bash_bin' compile-cover-letter.sh --security --json '$FIXTURES/auto.json' 2>&1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"pdflatex"* ]]
}

@test "missing python3 is reported even when python exists" {
    local dir bash_bin
    dir=$(tools_dir "${BASE_TOOLS[@]}")
    ln -sf "$STUB_BIN/pdflatex" "$dir/pdflatex"
    ln -sf "$(command -v python3)" "$dir/python"   # only 'python', as on some systems
    bash_bin=$(command -v bash)
    run bash -c "cd '$SANDBOX' && PATH='$dir' '$bash_bin' compile-cover-letter.sh --security --json '$FIXTURES/auto.json' 2>&1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"python3"* ]]
}

@test "generator failure aborts before pdflatex runs" {
    sed -i 's/% GENERATED_FLAGS_AND_MACROS_HERE/% marker removed by test/' "$SANDBOX/cover-letter.tex"
    ! grep -q GENERATED_FLAGS_AND_MACROS_HERE "$SANDBOX/cover-letter.tex"
    run run_driver compile-cover-letter.sh --crypto --json "$FIXTURES/auto.json"
    [ "$status" -eq 1 ]
    [[ "$output" == *"LaTeX generation failed"* ]]
    [ ! -e "$STUB_LOG" ]
}

@test "config path with a quote and a space works" {
    local dir="$BATS_TEST_TMPDIR/it's a dir"
    mkdir -p "$dir"
    cp "$FIXTURES/auto.json" "$dir/my config.json"
    run preview_cover --crypto --json "$dir/my config.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Configuration validated"* ]]
    [ "$(selected_ids)" = "ntru,aes,thesis" ]
}

@test "generated macros are short (\\newcommand*) and empty when unset" {
    write_config "$BATS_TEST_TMPDIR/c.json" '{ "name": "Example Corp", "position": null }'
    run run_driver compile-cover-letter.sh --general --json "$BATS_TEST_TMPDIR/c.json"
    [ "$status" -eq 0 ]
    grep -qxF '\newcommand*{\PositionTitle}{}' "$STUB_CAPTURE"
    grep -qxF '\newcommand*{\OpeningHook}{}' "$STUB_CAPTURE"
    grep -qxF '\newcommand*{\ClosingNote}{}' "$STUB_CAPTURE"
    # Every macro the generator defines is short
    local block
    block=$(sed -n '/Auto-generated flags and macros/,/End auto-generated/p' "$STUB_CAPTURE")
    [ -n "$block" ]
    ! grep -q '^\\newcommand{' <<<"$block"
}

@test "newlines in JSON text become single spaces" {
    write_config "$BATS_TEST_TMPDIR/c.json" '{ "name": "Example Corp" }' \
        '{ "closing_note": "line one\n\n   line two" }'
    run run_driver compile-cover-letter.sh --crypto --json "$BATS_TEST_TMPDIR/c.json"
    [ "$status" -eq 0 ]
    grep -qxF '\newcommand*{\ClosingNote}{line one line two}' "$STUB_CAPTURE"
}

@test "LaTeX special characters in JSON text are escaped" {
    write_config "$BATS_TEST_TMPDIR/c.json" '{ "name": "A&B%C$D#E_F{G}H^I~J" }'
    run run_driver compile-cover-letter.sh --crypto --json "$BATS_TEST_TMPDIR/c.json"
    [ "$status" -eq 0 ]
    grep -qxF '\newcommand*{\CompanyName}{A\&B\%C\$D\#E\_F\{G\}H\textasciicircum{}I\textasciitilde{}J}' "$STUB_CAPTURE"
}

@test "backslash in JSON text is escaped as \\textbackslash{}" {
    write_config "$BATS_TEST_TMPDIR/c.json" '{ "name": "A\\B" }'
    run run_driver compile-cover-letter.sh --crypto --json "$BATS_TEST_TMPDIR/c.json"
    [ "$status" -eq 0 ]
    grep -qxF '\newcommand*{\CompanyName}{A\textbackslash{}B}' "$STUB_CAPTURE"
}

@test "both drivers warn when the content file holds placeholders" {
    # Start from content without placeholders, whatever the real files hold.
    sed -i 's/\\placeholder{[^}]*}/X/g' "$SANDBOX"/content/*.tex

    run run_driver compile-resume.sh --software
    [ "$status" -eq 0 ]
    [[ "$output" != *"placeholder"* ]]
    run run_driver compile-cover-letter.sh --software --json "$FIXTURES/auto.json"
    [ "$status" -eq 0 ]
    [[ "$output" != *"placeholder"* ]]

    printf '%s\n' '\newcommand{\dummyA}{\placeholder{N}}' '\newcommand{\dummyB}{\placeholder{M}}' \
        | tee -a "$SANDBOX/content/es.tex" >> "$SANDBOX/content/es-cover.tex"
    run run_driver compile-resume.sh --software --lang es
    [ "$status" -eq 0 ]
    [[ "$output" == *"content/es.tex holds 2 placeholder"* ]]
    run run_driver compile-cover-letter.sh --software --lang es --json "$FIXTURES/auto.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *"content/es-cover.tex holds 2 placeholder"* ]]
}

# --- Résumé config file (design 17 §D1) ---

@test "resume config sets role, language, projects, sections and output" {
    cat > "$SANDBOX/cfg.json" <<'JSON'
{ "role": "crypto", "lang": "es", "projects": ["aes", "thesis"],
  "sections": { "secPortfolio": false, "softSkills": true }, "output": "mine.pdf" }
JSON
    run run_driver compile-resume.sh --config cfg.json
    [ "$status" -eq 0 ]
    [[ "$output" == *"Using config: cfg.json"* ]]
    [ -f "$SANDBOX/mine.pdf" ]
    grep -qx '\\cryptoengineertrue' "$STUB_CAPTURE"
    grep -qx '\\includesecportfoliofalse' "$STUB_CAPTURE"
    grep -qx '\\includesoftskillstrue' "$STUB_CAPTURE"
    grep -qF 'content/es.tex' "$STUB_CAPTURE"
    run grep -A3 '^\\def\\selectedprojects{%$' "$STUB_CAPTURE"
    [ "${lines[1]}" = '\projectAes' ] && [ "${lines[2]}" = '\projectThesis' ] && [ "${lines[3]}" = '}' ]
}

@test "resume CLI flags override the config; unset ones keep it" {
    cat > "$SANDBOX/cfg.json" <<'JSON'
{ "role": "crypto", "lang": "es", "projects": ["ntru"], "sections": { "secPortfolio": false } }
JSON
    run preview_resume --config cfg.json --applied --lang en --thesis
    [ "$status" -eq 0 ]
    [[ "$output" == *"Role:             Applied Cryptographer"* ]]
    [[ "$output" == *"Language:         en"* ]]
    [[ "$output" == *"Sec Portfolio:  ✗ EXCLUDED"* ]]
    [[ "$output" == *"  1. ntru"$'\n'"  2. thesis"* ]]
}

@test "config.local.json is read automatically, with a notice; --no-config skips it" {
    cp "$SANDBOX/config.local.example.json" "$SANDBOX/config.local.json"
    run run_driver compile-resume.sh
    [ "$status" -eq 0 ]
    [[ "$output" == *"Using config: config.local.json"* ]]
    [ -f "$SANDBOX/resume-software-engineer-custom.pdf" ]

    run preview_resume --crypto --no-config
    [ "$status" -eq 0 ]
    [[ "$output" != *"Using config"* ]]
    [[ "$output" == *"Expected Output:  resume-cryptography-engineer.pdf"* ]]

    rm "$SANDBOX/config.local.json"
    run run_driver compile-resume.sh
    [ "$status" -eq 0 ]
    [[ "$output" == *"USAGE:"* ]]
}

@test "invalid resume configs are rejected before pdflatex runs" {
    local -a cases=(
        '{"role": "crypto", "colour": 1}|unknown key'
        '{"role": "manager"}|role must be one of'
        '{"role": "crypto", "projects": ["nope"]}|Unknown project ID'
        '{"role": "crypto", "projects": ["aes", "aes"]}|Project listed twice'
        '{"role": "crypto", "projects": ["claude-sandbox"]}|no wording for the crypto role'
        '{"role": "crypto", "output": "../x.pdf"}|output must be a file name'
        '{"role": "crypto", "sections": {"softSkills": "yes"}}|must be true or false'
        '{"role": "crypto",|invalid JSON'
        '[]|top level must be an object'
    )
    local c json want failed=()
    for c in "${cases[@]}"; do
        json=${c%|*}; want=${c##*|}
        printf '%s\n' "$json" > "$SANDBOX/bad.json"
        rm -f "$STUB_LOG"
        run run_driver compile-resume.sh --config bad.json
        [ "$status" -eq 1 ] && [[ "$output" == *"$want"* ]] && [ ! -e "$STUB_LOG" ] \
            || failed+=("$json -> status $status, want '$want': ${output: -200}")
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "an empty project list leaves \\selectedprojects empty" {
    echo '{"role": "security", "projects": []}' > "$SANDBOX/cfg.json"
    run run_driver compile-resume.sh --config cfg.json
    [ "$status" -eq 0 ]
    run grep -A1 '^\\def\\selectedprojects{%$' "$STUB_CAPTURE"
    [ "${lines[1]}" = '}' ]
}

@test "config.local.json is gitignored and the example is tracked" {
    git -C "$DR_REPO" check-ignore -q config.local.json
    [ -n "$(git -C "$DR_REPO" ls-files config.local.example.json)" ]
}

# --- Page budget (design 17 §D3) ---

@test "resume driver warns when the PDF overflows its page budget" {
    local -a cases=(
        "3 1|The PDF runs to 3 pages"
        "2 2|Professional Experience ends on page 2"
        "none 1|Could not measure the page budget"
        "2 none|Could not measure the page budget"
    )
    local c pages exp want failed=()
    for c in "${cases[@]}"; do
        read -r pages exp <<<"${c%|*}"; want=${c#*|}
        run env STUB_PAGES="$pages" STUB_EXP_PAGE="$exp" bash -c \
            "cd '$SANDBOX' && echo n | PATH='$STUB_PATH' bash compile-resume.sh --software 2>&1"
        [ "$status" -eq 0 ] && [[ "$output" == *"$want"* ]] \
            || failed+=("pages=$pages exp=$exp: want '$want': ${output: -300}")
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "resume driver is silent when the PDF fits its page budget" {
    run env STUB_PAGES=2 STUB_EXP_PAGE=1 bash -c \
        "cd '$SANDBOX' && echo n | PATH='$STUB_PATH' bash compile-resume.sh --software 2>&1"
    [ "$status" -eq 0 ]
    [[ "$output" != *"pages (budget"* ]]
    [[ "$output" != *"Professional Experience ends"* ]]
    [[ "$output" != *"Could not measure"* ]]
}

# The render tier's page-budget test relies on budget_warnings; prove the
# detector itself here, where it can run without TeX.
@test "budget_warnings detects each page-budget warning and nothing else" {
    local c pages exp out rc
    for c in "3 1" "2 2" "none 1"; do
        read -r pages exp <<<"$c"
        out=$(cd "$SANDBOX" && STUB_PAGES=$pages STUB_EXP_PAGE=$exp PATH="$STUB_PATH" bash compile-resume.sh --software 2>&1 | strip_ansi)
        budget_warnings "$out" >/dev/null && rc=0 || rc=$?
        [ "$rc" -eq 0 ] || { echo "pages=$pages exp=$exp: status $rc"; return 1; }
    done
    out=$(cd "$SANDBOX" && STUB_PAGES=2 STUB_EXP_PAGE=1 PATH="$STUB_PATH" bash compile-resume.sh --software 2>&1 | strip_ansi)
    budget_warnings "$out" >/dev/null && rc=0 || rc=$?
    [ "$rc" -eq 1 ]
}
