# Shared helpers for the dynamic-resume test suite.
# Design: docs/designs/10-test-suite.md. Load with: load helpers
#
# DR_REPO is the repository under test (default: the checkout holding these
# tests). Point it at a git worktree of an older commit to run today's tests
# against older code.

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXTURES="$TESTS_DIR/fixtures"
DR_REPO="${DR_REPO:-$(cd "$TESTS_DIR/.." && pwd)}"

ROLES_RESUME=(--crypto --security --software --applied)
ROLES_COVER=(--crypto --security --software --applied --general)

# Copies the tracked files of DR_REPO (working-tree contents) to
# $BATS_TEST_TMPDIR/repo and sets SANDBOX. Drivers always run there, so a
# test never writes to, or edits, the real checkout.
make_sandbox() {
    SANDBOX="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$SANDBOX"
    git -C "$DR_REPO" ls-files -z \
        | tar -C "$DR_REPO" --null -T - -cf - \
        | tar -C "$SANDBOX" -xf -
}

# Puts the pdflatex stub first on PATH (as STUB_PATH) and sets its log and
# capture files.
use_stub() {
    STUB_BIN="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUB_BIN"
    cp "$TESTS_DIR/stubs/pdflatex" "$STUB_BIN/pdflatex"
    export STUB_LOG="$BATS_TEST_TMPDIR/pdflatex.calls"
    export STUB_CAPTURE="$BATS_TEST_TMPDIR/captured.tex"
    STUB_PATH="$STUB_BIN:$PATH"
}

strip_ansi() { sed 's/\x1b\[[0-9;]*m//g'; }

# run_driver <script> <args...>: runs a driver in SANDBOX with the stub,
# stdin "n" (declines --preview's prompt), ANSI stripped. Returns the
# driver's exit status.
run_driver() {
    local script=$1 out rc
    shift
    out=$(cd "$SANDBOX" && echo n | PATH="$STUB_PATH" bash "$script" "$@" 2>&1)
    rc=$?
    printf '%s\n' "$out" | strip_ansi
    return $rc
}

preview_cover()  { run_driver compile-cover-letter.sh "$@" --preview; }
preview_resume() { run_driver compile-resume.sh "$@" --preview; }

# Comma-separated project IDs from preview output in $output.
selected_ids() {
    printf '%s\n' "$output" \
        | sed -nE 's/^[[:space:]]+[0-9]+\. ([a-z0-9-]+) —.*/\1/p' \
        | paste -sd, -
}

# Value of the "Expected Output:" preview line in $output.
expected_output() {
    printf '%s\n' "$output" | sed -nE 's/^Expected Output:[[:space:]]+//p'
}

# Tier 2 gate: skip without TeX, unless REQUIRE_TEX=1 (CI), then fail.
require_tex() {
    if command -v pdflatex >/dev/null && command -v pdftotext >/dev/null; then
        return 0
    fi
    if [ "${REQUIRE_TEX:-0}" = 1 ]; then
        echo "REQUIRE_TEX=1 but pdflatex or pdftotext is missing" >&2
        return 1
    fi
    skip "pdflatex or pdftotext not installed"
}

# Text of a PDF normalised for phrase matching: ligatures expanded, words
# hyphenated across lines rejoined, whitespace runs collapsed to one space.
pdf_text() {
    pdftotext -enc UTF-8 "$1" - | python3 -c '
import re, sys
t = sys.stdin.read()
for lig, s in (("ﬀ", "ff"), ("ﬁ", "fi"), ("ﬂ", "fl"), ("ﬃ", "ffi"), ("ﬄ", "ffl")):
    t = t.replace(lig, s)
t = re.sub(r"(\w)-\s*\n\s*(\w)", r"\1\2", t)
print(re.sub(r"\s+", " ", t))
'
}

# build <script> <args...>: real build in SANDBOX (no stub). Prints the
# driver output; sets BUILT_PDF to the PDF path the driver reported.
# Call it directly, not through `run`, which would lose BUILT_PDF.
build() {
    local script=$1 out rc
    shift
    out=$(set -o pipefail; cd "$SANDBOX" && bash "$script" "$@" 2>&1 | strip_ansi)
    rc=$?
    printf '%s\n' "$out"
    BUILT_PDF="$SANDBOX/$(printf '%s\n' "$out" | sed -nE 's/.*Output( file)?: +([^ ]+\.pdf).*/\2/p' | tail -1)"
    return $rc
}

# budget_warnings <driver-output>: prints the résumé driver's page-budget
# warnings (design 17 §D3). Status 0 = found, 1 = none, 2 = grep error; fixed
# strings, because the messages contain "(".
budget_warnings() {
    grep -F -e 'pages (budget' -e 'Professional Experience ends on page' \
        -e 'Could not measure the page budget' <<<"$1"
}

# role_title <content-file> <Crypto|Security|Software|Applied|General>:
# the \roleTitle<Role> text, with \& unescaped.
role_title() {
    sed -nE "s/^\\\\newcommand\\{\\\\roleTitle$2\\}\\{(.*)\\}$/\\1/p" "$1" | sed 's/\\&/\&/g'
}
