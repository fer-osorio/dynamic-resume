#!/usr/bin/env bats
# Tier 2: real pdflatex builds, checked through pdftotext. Skipped without
# TeX; failed instead when REQUIRE_TEX=1 (CI).

load helpers

setup() {
    require_tex
    make_sandbox
}

# flag (--crypto) -> macro suffix (Crypto)
role_suffix() {
    case $1 in
        --crypto) echo Crypto ;; --security) echo Security ;; --software) echo Software ;;
        --applied) echo Applied ;; --general) echo General ;;
    esac
}

# assert_pdf_has / assert_pdf_lacks <text-file> <phrase>
assert_pdf_has()   { grep -qF -- "$2" "$1" || { echo "missing: '$2'"; return 1; }; }
assert_pdf_lacks() { ! grep -qF -- "$2" "$1" || { echo "unexpected: '$2'"; return 1; }; }

@test "every resume role builds in en and es and shows its title" {
    local lang role title text failed=()
    for lang in en es; do
        for role in "${ROLES_RESUME[@]}"; do
            if ! build compile-resume.sh "$role" --lang "$lang" >/dev/null || [ ! -s "$BUILT_PDF" ]; then
                failed+=("$role $lang: build failed"); continue
            fi
            title=$(role_title "$SANDBOX/content/$lang.tex" "$(role_suffix "$role")")
            text=$(pdf_text "$BUILT_PDF")
            grep -qF -- "$title" <<<"$text" \
                || failed+=("$role $lang: title '$title' not found in: ${text:0:200} | fonts: $(pdffonts "$BUILT_PDF" | awk 'NR>2 {print $1 "/" $2}' | paste -sd' ' -)")
        done
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

# Design 17 §D3: every role's default build, and the example config, fit in
# 2 pages with Professional Experience ending on page 1. Opt-in sections are
# exempt. "Could not measure" fails too, so a broken check cannot pass.
@test "default resume builds and the example config fit the page budget" {
    local lang role out failed=()
    local budget='pages (budget|Professional Experience ends on page|Could not measure the page budget'
    for lang in en es; do
        for role in "${ROLES_RESUME[@]}"; do
            out=$(build compile-resume.sh "$role" --lang "$lang") \
                || { failed+=("$role $lang: build failed"); continue; }
            grep -E "$budget" <<<"$out" >/dev/null && failed+=("$role $lang: $(grep -E "$budget" <<<"$out" | paste -sd' ' -)")
        done
    done
    out=$(build compile-resume.sh --config config.local.example.json) \
        || failed+=("example config: build failed")
    grep -E "$budget" <<<"$out" >/dev/null && failed+=("example config: $(grep -E "$budget" <<<"$out" | paste -sd' ' -)")
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "resume with every optional section builds" {
    build compile-resume.sh --applied --thesis --soft-skills --conferences
    [ -s "$BUILT_PDF" ]
}

@test "every cover role builds in en and es and shows its title" {
    local lang role title text failed=()
    for lang in en es; do
        for role in "${ROLES_COVER[@]}"; do
            if ! build compile-cover-letter.sh "$role" --json "$FIXTURES/auto.json" --lang "$lang" >/dev/null \
                || [ ! -s "$BUILT_PDF" ]; then
                failed+=("$role $lang: build failed"); continue
            fi
            title=$(role_title "$SANDBOX/content/$lang-cover.tex" "$(role_suffix "$role")")
            text=$(pdf_text "$BUILT_PDF")
            grep -qF -- "$title" <<<"$text" \
                || failed+=("$role $lang: title '$title' not found in: ${text:0:200} | fonts: $(pdffonts "$BUILT_PDF" | awk 'NR>2 {print $1 "/" $2}' | paste -sd' ' -)")
        done
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}

@test "PDFs use only vector (Type 1) fonts" {
    # Type 3 means bitmap fonts: blurry, and their text cannot be extracted.
    local pdf fonts failed=()
    build compile-resume.sh --applied --thesis --conferences --lang es >/dev/null
    local resume=$BUILT_PDF
    build compile-cover-letter.sh --general --json "$FIXTURES/filled-optional.json" --lang es >/dev/null
    for pdf in "$resume" "$BUILT_PDF"; do
        fonts=$(pdffonts "$pdf" | awk 'NR>2')
        grep -q 'Type 3' <<<"$fonts" && failed+=("$(basename "$pdf"): $(grep 'Type 3' <<<"$fonts" | awk '{print $1}' | paste -sd' ' -)")
    done
    [ ${#failed[@]} -eq 0 ] || { printf 'Type 3 fonts in %s\n' "${failed[@]}"; return 1; }
}

# #8 D2: empty optional fields must fall back to the default text.

@test "en: null position and opening_hook render the fallback text" {
    build compile-cover-letter.sh --crypto --json "$FIXTURES/empty-optional.json"
    pdf_text "$BUILT_PDF" > "$BATS_TEST_TMPDIR/text"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Talent Acquisition Team"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "As a cryptography specialist"
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "Hiring Team"
}

@test "en: set position and opening_hook replace the fallback text" {
    build compile-cover-letter.sh --crypto --json "$FIXTURES/filled-optional.json"
    pdf_text "$BUILT_PDF" > "$BATS_TEST_TMPDIR/text"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Hiring Team"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Your lattice work stands out."
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "Talent Acquisition Team"
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "As a cryptography specialist"
}

@test "es: null position and opening_hook render the fallback text" {
    build compile-cover-letter.sh --crypto --json "$FIXTURES/empty-optional.json" --lang es
    pdf_text "$BUILT_PDF" > "$BATS_TEST_TMPDIR/text"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Equipo de Adquisición de Talento"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Como especialista en criptografía"
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "Equipo de Contratación"
}

@test "es: set position and opening_hook replace the fallback text" {
    build compile-cover-letter.sh --crypto --json "$FIXTURES/filled-optional.json" --lang es
    pdf_text "$BUILT_PDF" > "$BATS_TEST_TMPDIR/text"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Equipo de Contratación"
    assert_pdf_has   "$BATS_TEST_TMPDIR/text" "Your lattice work stands out."
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "Equipo de Adquisición de Talento"
    assert_pdf_lacks "$BATS_TEST_TMPDIR/text" "Como especialista en criptografía"
}
