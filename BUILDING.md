# Building

How to set up a machine to produce the PDFs, and how to verify a build.
Usage of the two compilers (roles, options, JSON configs) is in
[README.md](README.md); how the build works internally is in
[ARCHITECTURE.md](ARCHITECTURE.md).

## Prerequisites

| Tool | Required by | Minimum | Notes |
|------|-------------|---------|-------|
| `bash` | both scripts | 3.2 (inferred) | Uses arrays, `[[ ]]`, process substitution. Not POSIX `sh`. |
| `pdflatex` (TeX Live / MacTeX) | both scripts | any current TeX Live | Single pass; no `bibtex`/`latexmk`. |
| `python3` | cover letter; résumé only with a config file | 3.6 (f-strings) | Standard library only (`json`, `os`, `sys`); no `pip` packages. |
| `sed`, `tr`, `cut`, `mktemp` | cover letter only | — | Coreutils; present on Linux and macOS. |

No other runtime, package manager, or network access is needed.

### LaTeX packages

The documents load `inputenc`, `fontenc`, `lmodern`, `babel` (with
`english` and `spanish`), `geometry`, `titlesec`, `enumitem`, `hyperref`,
`parskip`, `microtype` (cover letter only), and read `glyphtounicode.tex`.
`lmodern` provides vector fonts: without it, a TeX install lacking
`cm-super` falls back to bitmap fonts whose text cannot be extracted.

| Platform | Install |
|----------|---------|
| Debian / Ubuntu | `sudo apt-get install texlive-latex-base texlive-latex-extra texlive-lang-spanish lmodern python3` |
| Fedora | `sudo dnf install texlive-scheme-full python3` |
| macOS | `brew install --cask mactex` (full scheme; `python3` ships with the Xcode CLT) |

`texlive-lang-spanish` is only needed for `--lang es`; without it Babel
fails on the Spanish build. Package-to-distro mapping varies between
releases, so check rather than trust the table:

```bash
for p in inputenc fontenc lmodern babel geometry titlesec enumitem hyperref parskip microtype; do
  printf '%-10s %s\n' "$p" "$(kpsewhich "$p.sty" || echo MISSING)"
done
kpsewhich glyphtounicode.tex || echo "glyphtounicode.tex MISSING"
kpsewhich spanish.ldf || echo "spanish.ldf MISSING (needed for --lang es)"
```

## Build

Run from the repository root. `compile-resume.sh` reads `resume.tex` and
`content/` relative to the working directory, and both scripts write their
temp file and PDF to the working directory
([ARCHITECTURE.md §Filesystem side effects](ARCHITECTURE.md#filesystem-side-effects)).

```bash
./compile-resume.sh --security
./compile-cover-letter.sh --crypto --json configs/examples/crypto-anthropic.json
```

Outputs (`resume-*.pdf`, `cover-letter-*.pdf`) land in the repository root
and are not tracked. `.gitignore` lists only `config.local.json`, so keep
them out of commits by hand.

## Tests

The suite uses [bats-core](https://github.com/bats-core/bats-core). Design
and rationale: [docs/designs/10-test-suite.md](docs/designs/10-test-suite.md).

| Tool | Needed for |
|------|-----------|
| `bats` ≥ 1.5 | everything (`apt-get install bats`, `brew install bats-core`) |
| `pdflatex` + `pdftotext` (`poppler-utils`) | the rendering tier; skipped without them |

```bash
bats tests/                      # whole suite
bats tests/selection.bats        # one file
REQUIRE_TEX=1 bats tests/        # fail, instead of skip, when TeX is missing (CI sets this)
DR_REPO=/path/to/worktree bats tests/   # run these tests against other code
```

| File | Checks |
|------|--------|
| `static.bats` | syntax, `en`/`es` macro parity, JSON validity, catalogue completeness, schema enums = catalogue IDs, executable bits, Markdown links |
| `selection.bats` | cover-letter project selection |
| `drivers.bats` | filenames, cleanup, dependency checks, generator failure, generated LaTeX (against a stub `pdflatex`) |
| `render.bats` | real builds of every role × language, role titles and optional-field text in the PDFs, vector fonts only |

Tests run on a copy of the repository in a temp directory and never write
to the checkout. CI (`.github/workflows/test.yml`) runs the whole suite
with TeX Live on every push and pull request. Failures show up as
annotations on the run. A manual run with `under_test_ref` runs the
current tests against an older commit.

### Clean

```bash
./compile-resume.sh --clean        # removes resume-*.{aux,log,out} and temp_resume.tex
./compile-cover-letter.sh --clean  # removes cover-letter-*.{aux,log,out} and temp_cover_letter.tex
```

Each removes only files its own builds produce (`resume-*` or
`cover-letter-*`). A successful build already removes its own auxiliary
files.

## Reproducible output

Both documents print `\today`, so PDFs differ day to day. To pin the date
(pdfTeX ≥ 1.40.17):

```bash
SOURCE_DATE_EPOCH=$(git log -1 --format=%ct) FORCE_SOURCE_DATE=1 bash compile-resume.sh --security
```

Not verified in this repository's CI (there is none).

## Troubleshooting the build environment

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Missing dependency: pdflatex` | TeX Live not installed or not on `PATH` | Install TeX Live; `command -v pdflatex` |
| `! LaTeX Error: File 'X.sty' not found` in the `.log` | Missing TeX package | Run the `kpsewhich` loop above; install the collection that provides it |
| `Unknown option 'spanish'` / Babel error on `--lang es` | Spanish Babel support missing | Install `texlive-lang-spanish` (or full scheme) |
| `Missing dependencies: python3` (cover letter) | Only `python`, or no Python, installed | Install `python3` |

LaTeX errors are hidden on the terminal (`pdflatex` output goes to
`/dev/null`); on failure the `<output-name>.log` is kept for inspection.
