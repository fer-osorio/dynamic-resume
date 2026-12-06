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
| `python3` | cover letter only | 3.6 (f-strings) | Standard library only (`json`, `os`, `sys`); no `pip` packages. |
| `sed`, `tr`, `cut`, `mktemp` | cover letter only | — | Coreutils; present on Linux and macOS. |

No other runtime, package manager, or network access is needed.

### LaTeX packages

The documents load `inputenc`, `fontenc`, `babel` (with `english` and
`spanish`), `geometry`, `titlesec`, `enumitem`, `hyperref`, `parskip`, and
`microtype` (cover letter only).

| Platform | Install |
|----------|---------|
| Debian / Ubuntu | `sudo apt-get install texlive-latex-base texlive-latex-extra texlive-lang-spanish python3` |
| Fedora | `sudo dnf install texlive-scheme-full python3` |
| macOS | `brew install --cask mactex` (full scheme; `python3` ships with the Xcode CLT) |

`texlive-lang-spanish` is only needed for `--lang es`; without it Babel
fails on the Spanish build. Package-to-distro mapping varies between
releases, so check rather than trust the table:

```bash
for p in inputenc fontenc babel geometry titlesec enumitem hyperref parskip microtype; do
  printf '%-10s %s\n' "$p" "$(kpsewhich "$p.sty" || echo MISSING)"
done
kpsewhich spanish.ldf || echo "spanish.ldf MISSING (needed for --lang es)"
```

## Build

Run from the repository root. `compile-resume.sh` reads `resume.tex` and
`content/` relative to the working directory, and both scripts write their
temp file and PDF to the working directory
([ARCHITECTURE.md §Filesystem side effects](ARCHITECTURE.md#filesystem-side-effects)).

The scripts are committed without the executable bit (mode `100644`), so
either `chmod +x compile-*.sh` once or invoke them through `bash`:

```bash
bash compile-resume.sh --security
bash compile-cover-letter.sh --crypto --json configs/examples/crypto-anthropic.json
```

Outputs (`resume-*.pdf`, `cover-letter-*.pdf`) land in the repository root
and are not tracked. There is no `.gitignore`, so keep them out of commits
by hand.

### Verify every variant

There are no automated tests or CI. This loop is the regression check
after editing any `.tex` file or a content file:

```bash
for lang in en es; do
  for role in --crypto --security --software --applied; do
    bash compile-resume.sh "$role" --lang "$lang" || echo "FAIL resume $role $lang"
  done
  for role in --crypto --security --software --applied --general; do
    bash compile-cover-letter.sh "$role" --json configs/examples/crypto-anthropic.json \
      --lang "$lang" || echo "FAIL cover $role $lang"
  done
done
```

A clean exit only proves LaTeX produced a PDF; it does not prove the
right content appeared (see the `\ifx` issue in
[ARCHITECTURE.md §Known issues](ARCHITECTURE.md#known-issues)). Open the
PDFs.

### Clean

```bash
bash compile-resume.sh --clean        # removes *.aux *.log *.out temp_resume.tex
bash compile-cover-letter.sh --clean  # same, plus temp_cover_letter.tex
```

Both delete **every** `*.aux`, `*.log`, `*.out` in the working directory,
not only their own.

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
| `Compilation failed!` with no `.log` produced | `pdflatex` not on `PATH` (the resume script does not check) | Install TeX Live; `command -v pdflatex` |
| `! LaTeX Error: File 'X.sty' not found` in the `.log` | Missing TeX package | Run the `kpsewhich` loop above; install the collection that provides it |
| `Unknown option 'spanish'` / Babel error on `--lang es` | Spanish Babel support missing | Install `texlive-lang-spanish` (or full scheme) |
| `Permission denied` running `./compile-*.sh` | Files committed as `100644` | `chmod +x compile-*.sh`, or run through `bash` |
| Cover letter: dependency check passes, then `python3: command not found` | Only `python` is installed; the check accepts it, the script calls `python3` | Install `python3` or provide a `python3` on `PATH` |

LaTeX errors are hidden on the terminal (`pdflatex` output goes to
`/dev/null`); on failure the `<output-name>.log` is kept for inspection.
