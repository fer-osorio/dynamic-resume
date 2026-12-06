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
│ generated  role \newif ×5; project-slot \newif ×3;             │  Python (compile-cover-letter.sh:393-508)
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
| `\ifincludethesis` `\ifincludesoftskills` `\ifincludeconferences` | opt-in CLI flags | ✓ | — |
| `\ifincludesecportfolio` `\ifincludepixellab` | opt-out CLI flags | ✓ | — |
| `\ifprojectone` `\ifprojecttwo` `\ifprojectthree` | project selection | — | ✓ |

The output filename comes from the same choices (README
§Output filename convention). It does not include `--no-pixel-lab` or
`--no-sec-portfolio`, so those variants overwrite the default PDF.

## Project selection

`select_projects` (`compile-cover-letter.sh:257-349`) fills at most three
slots. The order of the steps is what matters:

```mermaid
flowchart TD
  A[remove = JSON remove ∪ --remove-project] --> B{ntru in remove?}
  B -- no --> B1[slot ← ntru]
  B -- yes --> C
  B1 --> C{mode ∈ auto, hybrid?}
  C -- yes --> C1[fill to 3 from DB sorted by relevance for role,<br/>skipping removed]
  C -- no --> D
  C1 --> D{mode ∈ manual, hybrid?}
  D -- yes --> D1[append JSON add while < 3<br/>else warn and skip]
  D -- no --> E
  D1 --> E[append --add-project while < 3<br/>else warn and skip]
  E --> F[drop anything in remove]
  F --> G{empty?}
  G -- yes --> X[exit 1]
  G -- no --> H[slots 1..n in this order]
```

The consequence: in `auto` and `hybrid`, step C1 always fills all three
slots while at least three non-removed projects exist, so **adds never take
effect**, and a remove just promotes the next-ranked project. Checked with
`--preview` (`--crypto --remove-project aes --add-project security-portfolio`
gives `ntru, thesis, pixel-lab` plus a "limit reached" warning). Adds only
work reliably in `manual`. See [§Known issues](#known-issues).

Ties in relevance keep catalogue order (Python's `sorted` is stable).

## Data contracts

| Artifact | Contract | Enforced by |
|----------|----------|-------------|
| `configs/*.json` | Shape defined in `configs/schema.json` | **Not the schema.** The driver checks by hand: the file exists and parses, plus `company.name`, `job_requirements.primary`, `projects.mode ∈ {auto,manual,hybrid}`. `add`/`remove` IDs from JSON are not validated. |
| `projects/project-definitions.json` | Each project has `id`, `name`, `url`, `relevance.<role>`, `descriptions.<role>` for all five roles | Nothing. A missing `descriptions.<role>` falls back to `general`; a missing `relevance.<role>` sorts as 0. |
| `content/<lang>.tex` vs `content/en.tex` | Same set of macro names (likewise for `*-cover.tex`) | Nothing until LaTeX hits an undefined macro, and only on the code path that uses it. Check: `diff <(grep -o 'newcommand{\\[A-Za-z]*}' content/en.tex \| sort) <(grep -o 'newcommand{\\[A-Za-z]*}' content/es.tex \| sort)` |
| Generated cover macros | `\newcommand`, so every one of them is a `\long` macro | — (this matters; see the `\ifx` issue below) |

## Facts stored in more than one place

There is no single source of truth for roles, project IDs, or languages.
When you change one, update every location listed:

| Fact | Locations |
|------|-----------|
| Role set | both drivers (`case` arms, `validate_role` message, `show_help`); both masters (`\show*` helpers, header/footer title lines); `roleTitle*` and per-role body macros in every `content/*.tex`; `relevance`/`descriptions` keys in `project-definitions.json`; README tables |
| Project IDs | `project-definitions.json`; `VALID_PROJECT_IDS` (`compile-cover-letter.sh:47`); two hard-coded "Valid IDs" strings (`:280`, `:600`); `schema.json` `enum` ×2; README |
| Résumé projects | Hard-coded in `\projectsection` in `resume.tex` + `sub*`/`date*`/body macros in `content/{en,es}.tex`. **Not** read from `project-definitions.json`. |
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
loop in [BUILDING.md](BUILDING.md#verify-every-variant).

**Add a cover-letter project:** add it to `project-definitions.json`,
`VALID_PROJECT_IDS`, both "Valid IDs" strings, and the `schema.json` enums.

## Cross-cutting concerns

### Trust boundary and escaping

All inputs are the operator's own files, so the threat model is mistakes,
not attackers. Still:

- JSON string fields go through `esc()` (backslash first, then
  `& % $ # _ { } ^ ~`) before they become macro bodies. Project `url` is
  **not** escaped (`:476`); a `%` or `#` in a URL breaks or truncates
  `\href`.
- `json_get` and the syntax check interpolate the `--json` path into Python
  source (`open('$file')`, `:132`, `:159`). A path containing `'` breaks
  the check, or runs code. The generator itself passes values through
  environment variables, which is the safe pattern; the helpers do not
  follow it.
- `escape_latex` (`:372`) is dead code; `esc()` in the Python generator
  is the one in use.

### Filesystem side effects

- Both drivers write `temp_*.tex`, the PDF, and auxiliary files to the
  **current directory**. `compile-resume.sh` also *reads* `resume.tex` and
  `content/` from it, so it only works from the repo root.
  `compile-cover-letter.sh` resolves its inputs via `SCRIPT_DIR`.
- Cleanup is `rm -f *.aux *.log *.out` in the current directory, which
  includes files unrelated to the build.
- The Python generator is written to `mktemp /tmp/cl_gen_XXXXXX.py` and
  removed after it runs.

### Error handling

`pdflatex` output goes to `/dev/null`; only the exit code and the kept
`.log` remain. The generator's exit status is ignored
(`generate_temp_latex` at `:724`), so a generator failure surfaces later as
a misleading "Compilation failed".

## Known issues

Found while writing this document. None are fixed here.

| # | Issue | Effect | Evidence |
|---|-------|--------|----------|
| 1 | `\ifx\X\empty` tests compare against `\newcommand`-defined (hence `\long`) macros, and `\empty` is not `\long`, so the test is always false | Empty optional fields probably count as present: the default opening sentence would be dropped when `opening_hook` is null, and "Hiring Team — **(blank)**" printed when `position` is null | Analysis of LaTeX semantics; **not confirmed with a build** (no `pdflatex` in the sandbox where this was written). `cover-letter.tex:121,164`; `content/*-cover.tex` |
| 2 | `add` is unreachable in `auto`/`hybrid` | `--add-project` and JSON `add` are ignored with a warning, contrary to README's previous claim | Reproduced with `--preview`; [§Project selection](#project-selection) |
| 3 | JSON `add`/`remove` IDs not validated | Unknown ID in `add` → `StopIteration` in the generator → misleading "Compilation failed" | `compile-cover-letter.sh:276-283` validates CLI IDs only |
| 4 | Drivers assign `LANG="en"/"es"`, shadowing the exported locale variable | Child processes (`python3`, `pdflatex`) inherit an invalid locale | `compile-resume.sh:33`, `compile-cover-letter.sh:31` |
| 5 | `--no-pixel-lab` / `--no-sec-portfolio` not reflected in the filename | Silent overwrite of the default variant's PDF | `build_output_filename` in `compile-resume.sh` |
| 6 | Dependency check accepts `python` but the script calls `python3` | Passes the check, then fails | `compile-cover-letter.sh:108` |
| 7 | Scripts committed as `100644` | `./compile-*.sh` fails on a fresh clone | `git ls-files -s '*.sh'` |
| 8 | `schema.json` `$id` still points at the pre-merge `cover-letter/` path | Cosmetic; `$id` is an identifier, not fetched | `configs/schema.json:3` |
