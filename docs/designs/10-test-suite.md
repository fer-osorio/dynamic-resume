# Test suite and CI

## Status
Accepted

## Implementation notes

Changes made during implementation, 2026-12-06:

- **CI results as annotations** (`tests/lib/tap_annotations.py`): job logs
  live on a host the development sandbox cannot reach, and GitHub keeps at
  most ten error annotations per step, so a notice lists every failing
  test.
- **Rendering found two product defects, both fixed on this branch.**
  PDF text fonts were Type 3 bitmaps whenever `cm-super` was incomplete
  (now `lmodern`), and ligatures had no Unicode mapping (now
  `glyphtounicode`). A test fails on any Type 3 font.
- **Backslash escaping bug** found while writing `drivers.bats`; recorded
  as a known issue, with its test skipped until fixed.
- **D2 verdict:** the pre-fix run passed the D2 render tests. See the
  correction in [8-known-issues-fixes.md](8-known-issues-fixes.md#corrections).

## Context

The project has no tests and no CI (ARCHITECTURE.md §Facts stored in more
than one place, BUILDING.md §Verify every variant). The #8 fixes were
checked by hand with throwaway stubs
([8-known-issues-fixes.md §Implementation plan](8-known-issues-fixes.md#implementation-plan)).
Those checks disappear with the session, and the most important one never
ran: the `\newcommand*` fix (D2) needs a real `pdflatex`, which this
sandbox doesn't have and can't install.

Already decided (2026-12-06): use **bats-core** as the test runner, and run
the suite in **GitHub Actions**, where TeX Live can be installed.

## Decision

### Layout

```
tests/
├── helpers.bash          setup/teardown, sandbox copy, preview/build wrappers, require_tex
├── stubs/pdflatex        fake pdflatex: logs argv, copies the input .tex, touches <job>.{aux,log,out,pdf}
├── lib/check_anchors.py  Markdown link-fragment checker (stdlib only)
├── fixtures/*.json       one cover-letter config per scenario
├── static.bats           tier 0: no execution of the drivers
├── selection.bats        tier 1: project selection
├── drivers.bats          tier 1: everything else the drivers do, against the stub
└── render.bats           tier 2: real pdflatex + pdftotext
.github/workflows/test.yml
```

Run with `bats tests/`. There is no wrapper script.

### Isolation

The **repo under test** is `$DR_REPO`, which defaults to the checkout that
contains `tests/`. Each test copies that tree's tracked files (taken from
`git ls-files` in `$DR_REPO`, read from the working tree so uncommitted
edits are tested) into `$BATS_TEST_TMPDIR/repo` and runs the drivers from
there. Consequences:

- A test never writes to the real checkout. PDFs, temp files and planted
  files all live in the bats temp dir.
- Destructive probes, such as deleting the injection marker for the
  generator-abort test, edit the copy.
- Pointing `$DR_REPO` at an older commit (a `git worktree`) runs today's
  tests against yesterday's code. That is how each regression test is shown
  to fail (see *Verification*).

### Driving the scripts

Tier 1 uses the drivers' existing interface: `--preview` with `n` piped to
stdin, ANSI colour codes stripped, then assertions on lines such as
`Expected Output:`, `1. <id> —` and the `✘` error lines. The drivers don't
change.

### Tiers

| Tier | Needs | Content |
|------|-------|---------|
| 0 `static` | bash, python3 | `bash -n` on both drivers; `en`/`es` macro parity for the résumé and cover sets; all `*.json` files parse; every catalogue project has `relevance` and `descriptions` for all 5 roles; the `schema.json` project-ID enums equal the catalogue IDs (catches drift in the one duplicated fact left after #8); drivers are mode `100755` in git; all Markdown link fragments resolve. |
| 1 `selection` | + stub | The 9 scenarios from 8-known-issues-fixes.md, plus every `configs/examples/*.json` × every role it supports previews without error. |
| 1 `drivers` | + stub | Résumé filename matrix (every optional flag, `--lang es`); company slug in the cover filename; a successful build and `--clean` leave planted `unrelated.{log,aux}` alone and delete the build's own files; missing `pdflatex` / `python3` is reported by name; a missing marker → exit 1 and the stub never called; a config path containing `'` and a space works; generated `.tex`: optional macros use `\newcommand*`, a newline in JSON becomes a space, `& % $ # _ { } ^ ~` are escaped. |
| 2 `render` | + `pdflatex`, `pdftotext` | Build every résumé role × `en`/`es` and every cover role × `en`/`es`; each exits 0 and produces a PDF whose text contains that role's title. **#8 D2:** with `position` and `opening_hook` null, the text contains "Talent Acquisition Team" / "Equipo de Adquisición de Talento" and the default opening sentence, and contains no "Hiring Team" / "Equipo de Contratación". With both set, the reverse holds. |

Tier-2 text matching collapses whitespace and only uses short phrases with
no ligature (`fi`, `fl`, `ff`), so line breaks and font ligatures can't
cause false failures.

**Skip policy.** `require_tex` skips tier 2 when `pdflatex` or `pdftotext`
is missing. With `REQUIRE_TEX=1` it **fails** instead. CI always sets it,
so a broken TeX install can't turn into a green run full of skips.

### CI (`.github/workflows/test.yml`)

- Triggers on `push` and `pull_request`, plus `workflow_dispatch` with an
  optional `under_test_ref` input. When the input is set, the job checks
  that ref out into a subdirectory and sets `DR_REPO` to it.
- `ubuntu-latest`. Runs `apt-get install texlive-latex-base
  texlive-latex-recommended texlive-latex-extra texlive-lang-spanish
  poppler-utils bats`, then `REQUIRE_TEX=1 bats --print-output-on-failure tests/`.
- `permissions: contents: read`; no secrets. Third-party actions
  (`actions/checkout` only) are pinned to a full commit SHA, resolved
  at implementation time.
- Tests stick to bats features available since 1.5, because Ubuntu's
  packaged bats is older than the 1.14 in this sandbox.

### Verification of the suite itself

Following `mechanism-verification`: each regression test must be **seen
failing** against the code it guards, not just passing against the fix.

| Tests | Seen failing against | Where |
|-------|---------------------|-------|
| selection, filenames, cleanup, deps, abort, quoting, generated macros | `main` (before #8), via `DR_REPO=<worktree of main>` | this sandbox |
| static schema/catalogue drift, parity, anchors, exec bit | a deliberately broken copy (one change per check, reverted afterwards) | this sandbox |
| render D2 | commit `67cdd88^` (before `\newcommand*`), via `workflow_dispatch under_test_ref` | CI |

The render-D2 row also settles the open question in #8. If it **fails**
before `67cdd88` and passes after, the `\ifx` analysis was right and the
fix works. If it passes on both, the analysis was wrong, and the fix needs
revisiting rather than #8 being closed.

### Out of scope

- `shellcheck`: not installed here, and adopting it would mean triaging
  warnings in existing code. Better as a follow-up.
- Validating configs against `schema.json` with `jsonschema` (not
  installed). The schema-enum check above covers the drift risk that
  matters.
- Pixel-level or layout assertions (page count, overflow).
- A machine-readable `--dry-run` mode in the drivers; see *Alternatives*.

## Consequences

**Easier**
- `bats tests/` replaces the ad-hoc stub sessions in CLAUDE.md and the
  manual variant loop in BUILDING.md.
- #8's open verification gets done in CI, with evidence in both
  directions.
- A future edit that breaks `en`/`es` parity, the schema/catalogue
  agreement, or a doc anchor fails immediately.

**Harder or different**
- New development dependency: `bats` (and `poppler-utils` for tier 2).
  Building PDFs still needs neither.
- Tier-1 tests are coupled to `--preview`'s human-readable wording, so
  rewording it means updating the tests.
- CI depends on Ubuntu's TeX Live packages. A package rename breaks the
  workflow, not the product.
- CI runs take a few minutes, mostly for `apt`.

## Alternatives considered

**Plain-Bash runner.** Rejected (decided): it would re-implement
isolation, skip reporting and failure output.

**A `--dry-run` / machine-readable selection output in the drivers.** This
would make tier 1 independent of preview wording. Rejected for now: it
changes the product to suit the tests, and preview *is* the contract users
rely on. Worth doing if the preview text changes often.

**Running the drivers in the real checkout and cleaning up afterwards.**
Simpler, but a failing test or a destructive probe could leave files in, or
modify, the developer's tree. The copy costs milliseconds.

**A TeX Live Docker image (e.g. `texlive/texlive`) in CI instead of
`apt`.** It has every package and the latest TeX Live, but it is a large
image whose version is decided by a third party, and it differs from the
Debian/Ubuntu packages BUILDING.md tells users to install. Testing what
users install is worth more.

**Asserting on the generated `.tex` alone for D2.** Tier 1 already does
this, but it can't tell whether `\ifx` behaves as analysed. Only a
rendered PDF can.

## Implementation plan

Branch `test/suite`, stacked on `fix/known-issues` (PR #9). Each step is
one commit referencing `#10`.

1. `docs: design for test suite (#10)`
2. `test: add bats harness, pdflatex stub and static checks (#10)`
3. `test: add project-selection scenarios (#10)`
4. `test: add driver behaviour tests (#10)`
5. `test: add TeX rendering tests (#10)`. Run locally as skips;
   `REQUIRE_TEX=1` locally must fail.
6. `ci: run the test suite with TeX Live (#10)`. Push and confirm a green
   run on the branch, then dispatch with `under_test_ref=67cdd88^` and
   record the result.
7. `docs: document running the tests (#10)`: BUILDING.md (test
   dependencies and usage), CLAUDE.md (replace the stub recipe with
   `bats tests/`), ARCHITECTURE.md (code map; Known issues row 1 resolved
   or updated, depending on step 6). Close this issue, and #8 if step 6
   confirmed D2.

For steps 3–5, the commit body records which tests were seen failing
against `main`, as described in *Verification of the suite itself*.
