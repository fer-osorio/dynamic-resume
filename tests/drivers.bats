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
        "--software --no-sec-portfolio --lang es|resume-software-engineer-no-sec-portfolio-es.pdf"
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
