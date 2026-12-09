# CLAUDE.md — dynamic-resume

LaTeX résumé and cover-letter generator. Usage: [README.md](README.md).
Internals, duplicated facts, known issues: [ARCHITECTURE.md](ARCHITECTURE.md).
Toolchain: [BUILDING.md](BUILDING.md). Read the relevant one before editing; do
not restate them here.

## Working rules

- **Content vs. structure.** Wording goes in `content/*.tex`; layout and role
  logic in `resume.tex` / `cover-letter.tex`. Any macro added to or renamed in
  one content file must be added to its sibling (`en`↔`es`, `en-cover`↔`es-cover`).
  Run the parity `diff` in ARCHITECTURE.md §Data contracts after the edit.
- **No single source of truth.** Changing a role, project ID, or language
  means touching every location in ARCHITECTURE.md §Facts stored in more than
  one place. Grep for the old value before finishing.
- **Résumé projects ≠ cover-letter projects.** `projects/project-definitions.json`
  feeds cover letters only.
- **Run from the repo root** (the résumé driver reads its inputs from the CWD).
  For throwaway runs, invoke the cover-letter driver from a scratch directory:
  it writes PDFs, `temp_*.tex`, and aux files to the CWD.
- **Do not commit build outputs** (`*.pdf`, `temp_*.tex`, `*.log`). The
  `.gitignore` covers only `config.local.json`.
- **Keep ARCHITECTURE.md §Known issues current**: remove a row when fixing it,
  add one when finding a defect you are not fixing.

## Verifying changes

- Run `bats tests/` before every commit (BUILDING.md §Tests). Without TeX
  the rendering tier skips. Report that as unverified rendering, never as
  passing; CI runs it with TeX Live.
- A new regression test must be seen failing against the code it guards:
  `DR_REPO=<git worktree of the old commit> bats tests/<file>`.
- CI job logs may be unreachable from the sandbox. Read results from the run's
  annotations (`gh api repos/<owner>/<repo>/check-runs/<job-id>/annotations`).

## Privacy

The masters contain the author's real name, phone number, email and profile
URLs, and `configs/` names target employers. Never send these to external
services, and do not add new personal data without being asked.
