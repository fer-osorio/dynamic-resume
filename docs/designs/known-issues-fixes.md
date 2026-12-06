# Fix project selection, empty-field rendering, and driver hygiene

## Status
Accepted

## Corrections

**2026-12-06.** D2's premise was wrong. `render.bats` (#10), run in CI with
`under_test_ref=67cdd88^`, passes against the code *before* the
`\newcommand*` change: empty `position` and `opening_hook` already
rendered their fallback text. The `\ifx\X\empty` tests worked with
`\newcommand`-defined macros on that TeX Live, contrary to the analysis
in *Context*, and the mechanism wasn't investigated further. D2 is
harmless and stays; it fixes nothing. The other decisions are unaffected:
each was seen failing before its fix in the same run.

## Context

[ARCHITECTURE.md §Known issues](../../ARCHITECTURE.md#known-issues)
lists eight defects, and §Cross-cutting concerns describes four more. This
document fixes all of them except the ones listed under *Out of scope*. The
evidence for each one is in those sections and is not repeated here.

Two of them change behaviour a user can see:

- **KI 2:** `add` and `--add-project` never take effect in `auto`/`hybrid`.
  The intended meaning was decided on 2026-12-06: explicit picks come
  first, and an explicit request that can't be honoured is an error, not a
  warning.
- **KI 1:** `\ifx\X\empty` can never be true for the generated cover-letter
  macros, so empty optional fields probably render as if they had values.
  This comes from reading the LaTeX and has **not been confirmed by a
  build**.

## Decision

### D1. Project selection: explicit picks first (KI 2, KI 3)

`select_projects` in `compile-cover-letter.sh` is rewritten to follow this
order. Every error exits non-zero before any LaTeX is generated.

1. **Valid IDs come from `projects/project-definitions.json`**, read in a
   single `python3` call. This replaces `VALID_PROJECT_IDS` and both
   hard-coded "Valid IDs" strings. Error messages and `--help` print the
   list read from the catalogue.
2. **Gather the inputs.** `remove` = JSON `remove` ∪ `--remove-project`.
   `add` = JSON `add` (only read in `manual` or `hybrid`), followed by
   `--add-project`.
3. **Validate.** Every ID in JSON `add`/`remove` and in the CLI flags must
   be in the catalogue; today only the CLI flags are checked. Reject an ID
   that appears in both `add` and `remove`. Reject a non-empty JSON `add`
   when `mode` is `auto`, with a message suggesting `hybrid`.
4. **Explicit picks.** Build `explicit` = `ntru` (unless removed), then
   `add`, in that order, without duplicates. If it has more than 3
   entries, exit with an error that names the extra IDs and points out that
   removing `ntru` frees a slot.
5. **Auto fill (`auto`/`hybrid` only).** Fill the remaining slots, up to
   3, from the catalogue sorted by relevance for the role (stable sort),
   skipping anything already in `explicit` or in `remove`.
6. **Empty result:** exit with an error, as today.

The `Project limit (3) reached; skipping` warning goes away: under these
rules no explicit pick is ever skipped. The logic stays in Bash, reordered;
moving it into Python is a separate decision (see *Alternatives*).

### D2. Empty-field tests (KI 1)

In the Python generator, `nc()` emits `\newcommand*` instead of
`\newcommand`. A macro defined with `\newcommand*` is not `\long`, so
`\ifx\X\empty` is true when its body is empty, which is what the `\ifx`
tests in `cover-letter.tex` and `content/*-cover.tex` assume. Only
generated macros are tested with `\ifx`, so the templates and content files
need no edits.

A non-`\long` macro must not contain `\par`. `esc()` therefore collapses
every run of whitespace that contains a newline to a single space, so a
JSON string with a blank line cannot produce a paragraph break inside a
macro body.

### D3. Driver hygiene

| KI | Change |
|----|--------|
| 4 | Rename the drivers' `LANG` variable to `DOC_LANG` in both scripts, so the exported locale is left alone. |
| 5 | `build_output_filename` (résumé) adds `-no-pixel-lab` and `-no-sec-portfolio` after `-conf` and before `-<lang>`. |
| 6 | The cover-letter dependency check requires `python3` (drop the `python` fallback). The résumé driver gets the same `pdflatex` check it currently lacks. |
| 7 | `git update-index --chmod=+x compile-*.sh`. |
| 8 | Set `schema.json` `$id` to `https://github.com/fer-osorio/dynamic-resume/blob/main/configs/schema.json`. |
| §Error handling | Check `generate_temp_latex`'s exit status; on failure, print the generator's error and exit before running `pdflatex`. |
| §Trust boundary | Every inline `python3 -c` helper (`json_get`, the syntax check, `get_project_field`, `get_sorted_projects_for_role`, the `add`/`remove` readers) receives file paths and IDs via `sys.argv` instead of having them interpolated into its source. |
| §Trust boundary | Delete the unused `escape_latex` Bash function. |
| §Filesystem side effects | After a build, delete only `<jobname>.{aux,log,out}` and the temp file. `--clean` deletes `resume-*.{aux,log,out}` or `cover-letter-*.{aux,log,out}` (per driver) and the temp file, never an arbitrary `*.log`. |

### Out of scope

- Escaping project URLs. No current URL contains `%` or `#`, and fixing it
  properly means catcode handling in `\href`.
- Feeding the résumé's project list from `project-definitions.json`.
- A shared Bash library for the two drivers. The small `pdflatex` check is
  duplicated instead.
- Automated regression tests or CI. Proposed as a follow-up; adding one
  would go through `mechanism-verification`.
- The project-ID `enum` in `schema.json` stays hand-maintained, because a
  static schema can't read from the catalogue. It remains in
  ARCHITECTURE.md §Facts stored in more than one place.

## Consequences

**Easier**
- What you ask for is what you get. Every explicit project request is
  either honoured or rejected with a reason, and `--preview` shows the
  result.
- Adding a project to the catalogue no longer requires editing the driver.
- Cover letters with a null `position`/`opening_hook` render their
  intended fallback text (once D2 is verified).

**Harder or different**
- **Behaviour changes** for existing invocations. A config with `add`
  under `mode: auto`, an `add` that also appears in `remove`, or explicit
  picks beyond 3 used to produce a PDF with a warning; now it fails. Of the
  repo's configs, only `general-janestreet.json` has an `add` list (`manual`,
  3 IDs including `ntru`), and it still works.
- **Output filenames change** for `--no-pixel-lab` / `--no-sec-portfolio`
  résumés. Any script or habit that expects the old names breaks.
- JSON text fields can no longer contain paragraph breaks; they become
  spaces.
- **Verification gap.** D2 and the cleanup change can only be confirmed
  with a real `pdflatex`. This sandbox has none. Under the global
  interpreter policy, TeX Live may not be installed ad hoc, so either the
  image gets rebuilt with TeX Live or you verify those steps locally.
  Until then, D2 stays unconfirmed.

## Alternatives considered

**Selection, overflow handling:** warn and drop extras, as today. Rejected
(decided 2026-12-06): a silently dropped explicit request is exactly the
defect being fixed.

**Selection, implementation:** move the whole selection into one Python
function. It would make the set logic shorter and read the catalogue once,
instead of the roughly six `python3` start-ups today. Rejected for now: it
mixes a refactor into a bug fix and makes the diff harder to review.
Reasonable as a later `refactor`.

**Empty tests:** `etoolbox`'s `\ifdefempty`, which handles `\long` and
short macros alike. Rejected: it adds a package dependency and needs about
20 edits per language file plus `cover-letter.tex`, where D2 is a
one-token change in one place.

**Empty tests:** the generator emits boolean flags (`\ifhasopeninghook`,
…) and the templates test those. This is semantically the cleanest, since
emptiness is decided in Python where the data is. Rejected for the same
edit count as above. Worth revisiting if the templates grow more optional
fields.

**Empty tests:** `\if\relax\detokenize\expandafter{\X}\relax`. No package
needed, but it is an opaque idiom repeated at about 20 sites.

## Implementation plan

Each step is one commit referencing `#8`. Branch:
`fix/known-issues`.

| # | Commit | Verification |
|---|--------|--------------|
| 1 | `docs: design for known-issues fixes (#8)` | — |
| 2 | `fix(cover-letter): define generated macros with \newcommand*` (D2) | **Needs TeX:** build `general-janestreet.json` (`position: null`) and a config without `opening_hook` in `en` and `es`; `pdftotext` shows the fallback text and no "Hiring Team —". |
| 3 | `fix(cover-letter): pass paths and IDs to python via argv` | `--preview` with a config path containing a space and a `'` works. |
| 4 | `fix(cover-letter): place explicit project picks before auto fill` (D1) | Stubbed `pdflatex` + `--preview`: the scenario table below. |
| 5 | `fix(cover-letter): abort when the LaTeX generator fails` | Step 4 removes the unknown-ID path, so force a failure another way: temporarily delete the marker from `cover-letter.tex` (reverted afterwards) and run with a stub `pdflatex` that logs its calls → exit 1, stub never called. |
| 6 | `refactor(cover-letter): remove unused escape_latex` | `grep escape_latex` is empty. |
| 7 | `fix: stop overriding the LANG locale variable in the drivers` | `grep -n '\bLANG\b' compile-*.sh` is empty; `--lang es` preview still reports `es`. |
| 8 | `fix(resume): include excluded sections in the output filename` | `--preview` shows `…-no-pixel-lab-no-sec-portfolio-es.pdf`. |
| 9 | `fix: check for the tools each driver runs` | Without `pdflatex` on `PATH`, both drivers report it; without `python3`, the cover driver reports it. |
| 10 | `fix: limit auxiliary-file cleanup to build outputs` | Stub run with a planted `unrelated.log` leaves it in place. **Needs TeX** for a real build. |
| 11 | `chore: mark compile scripts executable` | `git ls-files -s '*.sh'` shows `100755`. |
| 12 | `chore(configs): correct schema $id` | — |
| 13 | `docs: update docs for known-issues fixes (closes #8)` | README selection rules and filename convention, ARCHITECTURE flowchart, §Known issues rows removed, BUILDING and CLAUDE.md references. |

Selection scenarios for step 4 (role `--crypto`, catalogue order by
relevance: ntru 10, aes 9, thesis 8, pixel-lab 7, security-portfolio 5):

| Input | Expected |
|-------|----------|
| `auto` | ntru, aes, thesis |
| `auto` + `--add-project security-portfolio` | ntru, security-portfolio, aes |
| `auto` + JSON `add` | error: use `hybrid` |
| `hybrid`, `add:[security-portfolio]`, `remove:[aes]` | ntru, security-portfolio, thesis |
| `manual`, `add:[thesis]` | ntru, thesis |
| `manual`, `add:[aes,thesis,pixel-lab]` | error: 4 explicit picks; remove `ntru` |
| `--add-project aes --remove-project aes` | error: in both add and remove |
| JSON `add:[bogus]` (`hybrid`) | error: unknown ID, lists catalogue IDs |
| `remove:[ntru,aes,thesis,pixel-lab,security-portfolio]` | error: no projects selected |
