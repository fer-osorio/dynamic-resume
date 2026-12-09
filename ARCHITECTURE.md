# Architecture

This document is for people changing the system. Using it is covered in
[README.md](README.md); setting up a toolchain is covered in
[BUILDING.md](BUILDING.md).

## Bird's-eye view

The repo produces two kinds of PDF, résumés and cover letters. Each comes
from **one** LaTeX master document. A Bash driver specialises the master
for one *role* and one *language* by putting a generated block of
`\newif` flags and `\newcommand` strings in front of it. The cover-letter
driver also chooses up to three portfolio projects and fills in the
job-specific fields from a JSON file.

```mermaid
flowchart LR
  subgraph inputs[Inputs]
    CLI[CLI flags<br/>role · options · --lang]
    JSON[configs/*.json<br/>job-specific fields]
    DB[projects/project-definitions.json]
    C[content/&lt;lang&gt;.tex<br/>content/&lt;lang&gt;-cover.tex]
    RM[resume.tex]
    CM[cover-letter.tex]
  end
  CLI --> RS[compile-resume.sh]
  C --> RS
  RM --> RS
  RS -->|cat| TR[temp_resume.tex]
  CLI --> CS[compile-cover-letter.sh]
  JSON --> CS
  DB --> CS
  CS -->|select projects| PY[embedded Python<br/>generator]
  C --> PY
  CM --> PY
  JSON --> PY
  DB --> PY
  PY -->|marker replace| TC[temp_cover_letter.tex]
  TR --> L[pdflatex]
  TC --> L
  L --> O[(resume-*.pdf<br/>cover-letter-*.pdf)]
```

The same thing as steps, since Mermaid does not render in a terminal:

1. The driver parses flags and validates the role and language. The
   cover letter also validates the JSON and selects projects
   ([§Project selection](#project-selection)).
2. The driver builds one self-contained `.tex` translation unit
   ([§Translation-unit assembly](#translation-unit-assembly)).
3. `pdflatex -jobname=<output-name>` runs once with its output discarded.
   On success the driver deletes auxiliary files and the temp file. On
   failure it keeps the `.log`.

## Code map

```
.
├── resume.tex                  Résumé master: layout + \show* role helpers + section macros. No literal prose.
├── cover-letter.tex            Cover-letter master: same idea; contains the injection marker.
├── compile-resume.sh           Résumé driver (Bash only).
├── compile-cover-letter.sh     Cover-letter driver (Bash + embedded Python heredoc).
├── content/
│   ├── en.tex, es.tex          Résumé strings, one \newcommand per string, plus \documentlanguage.
│   └── en-cover.tex, es-cover.tex   Cover-letter strings and paragraph templates.
├── projects/
│   └── project-definitions.json   Project catalogue: name, url, per-role relevance score and description.
└── configs/
    ├── schema.json             JSON Schema for cover-letter configs (documentation only; not enforced).
    ├── templates/              Blank configs to copy.
    └── examples/               Filled-in configs.
tests/                          bats suite (BUILDING.md §Tests); helpers.bash, stubs/pdflatex, fixtures/
.github/workflows/test.yml      CI: the suite with TeX Live
```

The two pipelines have **no shared code**. They share a convention (role
flags, `\show*` helpers, `content/<lang>*.tex`), and each copy of that
convention is kept by hand.

## Translation-unit assembly

The architecture comes down to this: **structure lives in the master, words
live in `content/`, and choices live in a generated block**. `pdflatex`
only ever sees the concatenated result.

**Résumé:** plain concatenation, with the generated block *before*
`\documentclass` (legal, because `\newif` and `\newcommand` need no class):

```
temp_resume.tex
┌───────────────────────────────────────────────────────────────┐
│ generated  \newif ×9; all role flags false; one role true;     │  compile-resume.sh heredoc + echo
│            five section flags true/false                       │
├───────────────────────────────────────────────────────────────┤
│ content/<lang>.tex   \documentlanguage, all string macros      │  cat
├───────────────────────────────────────────────────────────────┤
│ resume.tex           \documentclass … \begin{document} … \end  │  cat
└───────────────────────────────────────────────────────────────┘
```

**Cover letter:** marker replacement. The generated block goes *after*
`\documentclass`, at `% GENERATED_FLAGS_AND_MACROS_HERE`
(`cover-letter.tex:22`):

```
temp_cover_letter.tex
┌───────────────────────────────────────────────────────────────┐
│ cover-letter.tex up to the marker  (\documentclass)            │
├───────────────────────────────────────────────────────────────┤
│ generated  role \newif ×5; project-slot \newif ×3;             │  Python generator in generate_temp_latex
│            \CompanyName … \ClosingNote from JSON (escaped);    │
│            \ProjectName/URL/Desc{One,Two,Three} from the DB    │
├───────────────────────────────────────────────────────────────┤
│ content/<lang>-cover.tex                                       │  inlined by the same Python
├───────────────────────────────────────────────────────────────┤
│ cover-letter.tex after the marker  (helpers, packages, body)   │
└───────────────────────────────────────────────────────────────┘
```

`\documentlanguage`, defined in each content file, feeds
`\usepackage[\documentlanguage]{babel}` in both masters. This is why the
content file must come before the package list.

## Variant selection

Exactly one role flag is true. The masters never test flags directly in
prose; they wrap content in `\show*` helpers defined at the top of each
master (`\showcrypto`, `\showsecurityorsoftware`, `\showengineering`, …).

| Flag | Set by | Résumé | Cover letter |
|------|--------|:------:|:------------:|
| `\ifcryptoengineer` `\ifsecurityengineer` `\ifsoftwareengineer` `\ifappliedcrypto` | role CLI flag | ✓ | ✓ |
| `\ifgeneralapplication` | `--general` | — | ✓ |
| `\ifincludesoftskills` `\ifincludeconferences` | opt-in CLI flags | ✓ | — |
| `\ifincludesecportfolio` | the role's default (`default_sec_portfolio`), `--sec-portfolio` / `--no-sec-portfolio`, config | ✓ | — |
| `\selectedprojects` (a `\def`, not a flag) | the role's default project list, edited by `--thesis` and `--no-pixel-lab` | ✓ | — |
| `\ifprojectone` `\ifprojecttwo` `\ifprojectthree` | project selection | — | ✓ |

The output filename comes from the same choices (README
§Output filename convention). Every option that changes the résumé adds a
suffix, so variants never overwrite each other.

## Project selection

**Résumé.** `compile-resume.sh` builds an ordered list of project IDs: the
role's `default_projects`, replaced by the config's `projects` if given,
then edited by `--thesis` (append) and `--no-pixel-lab` (remove).
`validate_projects` rejects unknown and duplicate IDs, and IDs whose
`project_roles` exclude the current role. The list becomes
`\selectedprojects`, a `\def` calling one `\project*` macro per ID; an
empty list omits the section. Design:
[docs/designs/17-resume-config-and-length.md §D2](docs/designs/17-resume-config-and-length.md#d2-projects-as-an-ordered-list-of-ids).

**Cover letter.** `select_projects` in `compile-cover-letter.sh` fills at most three slots.
Explicit requests go first, and a request that can't be honoured is an
error, never a silent skip (decision record:
[docs/designs/8-known-issues-fixes.md §D1](docs/designs/8-known-issues-fixes.md#d1-project-selection-explicit-picks-first-ki-2-ki-3)).

```mermaid
flowchart TD
  A[read catalogue IDs, JSON add/remove, CLI add/remove] --> V{any check fails?<br/>unknown ID · add in mode auto ·<br/>ID in both add and remove}
  V -- yes --> X1[exit 1]
  V -- no --> E[explicit = ntru unless removed,<br/>then JSON add, then --add-project, de-duplicated]
  E --> O{more than 3?}
  O -- yes --> X2[exit 1, naming the extras]
  O -- no --> M{mode ∈ auto, hybrid?}
  M -- yes --> F[fill free slots from catalogue sorted by<br/>relevance for role, skipping explicit and removed]
  M -- no --> Z
  F --> Z{empty?}
  Z -- yes --> X3[exit 1]
  Z -- no --> H[slots 1..n in this order]
```

The same as steps:

1. Read the valid IDs from `project-definitions.json`. Collect `remove`
   (JSON ∪ CLI) and `add` (JSON `add`, then `--add-project`).
2. Exit with an error if any ID is unknown, if the JSON has `add` while
   `mode` is `auto`, or if an ID appears in both `add` and `remove`.
3. Explicit picks are `ntru` (unless removed) followed by `add`, without
   duplicates. More than 3 is an error.
4. `auto`/`hybrid`: fill the free slots by relevance for the role. Ties
   keep catalogue order, because Python's `sorted` is stable.
5. An empty result is an error.

The JSON `add` list is only read in `manual` and `hybrid`;
`--add-project` works in every mode.

## Data contracts

| Artifact | Contract | Enforced by |
|----------|----------|-------------|
| `configs/*.json` | Shape defined in `configs/schema.json` | **Not the schema.** The driver checks by hand: the file exists and parses; `company.name`, `job_requirements.primary` and `projects.mode ∈ {auto,manual,hybrid}` are present; `add`/`remove` IDs exist in the catalogue. |
| `projects/project-definitions.json` | Each project has `id`, `name`, `url`, `relevance.<role>`, `descriptions.<role>` for all five roles | Nothing. A missing `descriptions.<role>` falls back to `general`; a missing `relevance.<role>` sorts as 0. |
| `content/<lang>.tex` vs `content/en.tex` | Same set of macro names (likewise for `*-cover.tex`) | Nothing until LaTeX hits an undefined macro, and only on the code path that uses it. Check: `diff <(grep -o 'newcommand{\\[A-Za-z]*}' content/en.tex \| sort) <(grep -o 'newcommand{\\[A-Za-z]*}' content/es.tex \| sort)` |
| Generated cover macros | Defined with `\newcommand*`; empty when the JSON field is null, and the templates test that with `\ifx\X\empty`. `esc()` turns newlines into spaces because a short macro can't contain `\par`. | `drivers.bats` (generated source), `render.bats` (fallback text in the PDF) |

## Facts stored in more than one place

There is no single source of truth for roles or languages. Project IDs
have one source (the catalogue), plus the static schema. When you change
one, update every location listed:

| Fact | Locations |
|------|-----------|
| Role set | both drivers (`case` arms, `validate_role` message, `show_help`; in `compile-resume.sh` also `set_role` and `ROLES` in `CONFIG_PARSER`); both masters (`\show*` helpers, header/footer title lines); `roleTitle*` and per-role body macros in every `content/*.tex`; `relevance`/`descriptions` keys in `project-definitions.json`; README tables |
| Project IDs | `project-definitions.json` (the driver reads its IDs from here); `schema.json` `enum` ×2 (static, kept by hand); README |
| Résumé projects | One `\project*` macro per ID in `resume.tex` + `sub*`/`date*`/body macros in `content/{en,es}.tex`; the ID table, per-project roles and per-role defaults in `compile-resume.sh` (`static.bats` checks IDs against macros). **Not** read from `project-definitions.json`. |
| Résumé config keys | `CONFIG_PARSER` and `load_config` in `compile-resume.sh`; README §Config File; `config.local.example.json` |
| Languages | `SUPPORTED_LANGS` in both drivers; `show_help` in both; the `content/` file set |
| Contact details, author name | `resume.tex` and `cover-letter.tex` (header, `\hypersetup`), separately |

### Extension checklists

**Add a role:** add a `\newif` + default `…false` to the generated block of
each driver that should support it (`compile-resume.sh` heredoc; the
`lines` list in the Python generator), a `case` arm, a `\show<role>`
helper in each master, `\roleTitle<Role>` and per-role body macros in
**every** content file, and `relevance`/`descriptions` keys for every
project.

**Add a language:** copy `content/en.tex` → `content/<code>.tex` and
`content/en-cover.tex` → `content/<code>-cover.tex`, translate them, set
`\documentlanguage` to a Babel language name, add `<code>` to both
`SUPPORTED_LANGS`, and run the macro-parity `diff` above and the variant
suite ([BUILDING.md §Tests](BUILDING.md#tests)).

**Add a cover-letter project:** add it to `project-definitions.json` and to
both `schema.json` enums.

## Cross-cutting concerns

### Trust boundary and escaping

All inputs are the operator's own files, so the threat model is mistakes,
not attackers. Still:

- JSON string fields go through `esc()`, which escapes `\ & % $ # _ { } ^ ~`
  in a single pass, before they become macro bodies. Project `url` is
  **not** escaped; see [§Known issues](#known-issues).
- Inline `python3 -c` helpers receive paths and IDs through `sys.argv`,
  and the generator receives them through environment variables. Nothing
  is interpolated into Python source, so a quote in a path can't break the
  code or inject into it. Keep it that way.
- The résumé config is read by `CONFIG_PARSER` in `compile-resume.sh`,
  which validates every value against an allowlist or a restricted
  character set before printing `key=value` lines for the shell. `output`
  must be a bare file name ending in `.pdf`, so a config can't make the
  driver write outside the working directory.

### Filesystem side effects

- Both drivers write `temp_*.tex`, the PDF, and auxiliary files to the
  **current directory**. `compile-resume.sh` also *reads* `resume.tex` and
  `content/` from it, so it only works from the repo root.
  `compile-cover-letter.sh` resolves its inputs via `SCRIPT_DIR`.
- A successful build deletes only `<jobname>.{aux,log,out}` and its temp
  file. `--clean` deletes `resume-*` or `cover-letter-*` auxiliary files
  (depending on the driver) and the temp file.
- The Python generator is written to `mktemp /tmp/cl_gen_XXXXXX.py` and
  removed after it runs.

### Fonts and text extraction

Both masters load `lmodern` (vector Type 1 fonts for `T1` encoding) and
set `\pdfgentounicode=1`, so the text of every PDF, including
ligatures, can be extracted. That matters for applicant-tracking systems.
Without `lmodern`, a TeX install lacking `cm-super` silently produces
bitmap fonts. `render.bats` fails on any Type 3 font.

### Placeholders

Content files may hold `\placeholder{…}` for figures not yet supplied.
Both masters define it to print `[…]` in bold. After a successful build,
each driver counts `\placeholder{` in its content file and prints a
warning. The count covers the whole file, so a role that shows none of
them is warned too. This is a reminder, not a gate: the PDF is still
produced. Placeholders can't go in `project-definitions.json`, because
`esc()` prints the backslash literally. Design:
[docs/designs/13-operations-experience-and-projects.md §D4](docs/designs/13-operations-experience-and-projects.md#d4-placeholders-that-are-visible-and-reported).

### Résumé config file

`compile-resume.sh` reads `--config FILE`, or `config.local.json` when it
exists and `--no-config` isn't given, and always says which file it read.
Values apply in three layers: CLI flags, then the config, then the role's
defaults (`CLI_SET` records what the CLI set). `config.local.json` is
gitignored, and the test sandbox copies only tracked files, so a local
config never reaches a test run. Design:
[docs/designs/17-resume-config-and-length.md §D1](docs/designs/17-resume-config-and-length.md#d1-a-json-config-for-the-résumé).

### Page budget

After a successful build, `check_length` in `compile-resume.sh` reads the
page count from the pdflatex log (lines joined first, because TeX wraps
them) and the page of `\label{dr:end-experience}` from the `.aux`. The
label sits inside the last experience item, so a page break right after
the list can't move it. The driver warns when the PDF exceeds
`MAX_PAGES` (2), when the experience ends after `EXPERIENCE_LAST_PAGE`
(1), or when either value can't be found. It never fails the build. The
render tier fails instead, for every role's default build in both
languages and for `config.local.example.json`. Design:
[docs/designs/17-resume-config-and-length.md §D3](docs/designs/17-resume-config-and-length.md#d3-page-length-checks).

### Error handling

Both drivers check that the tools they run are present before starting.
`pdflatex` output goes to `/dev/null`; only the exit code and the kept
`.log` remain. If the cover-letter generator fails, the driver prints the
generator's error and exits without running `pdflatex`.

## Known issues

> **Correction (2026-12-06):** an earlier row 1 claimed `\ifx\X\empty`
> was always false for `\newcommand`-defined macros. CI disproved it:
> the rendering tests pass against the code before #8's `\newcommand*`
> change. That change is harmless but was not a fix.

| # | Issue | Effect | Evidence |
|---|-------|--------|----------|
| 1 | Project `url` is not LaTeX-escaped | A `%` or `#` in a URL breaks or truncates `\href` (no current URL has one) | `purl` in the generator |
