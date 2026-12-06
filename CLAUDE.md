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
- **Do not commit build outputs** (`*.pdf`, `temp_*.tex`, `*.log`). There is no
  `.gitignore`.
- **Keep ARCHITECTURE.md §Known issues current**: remove a row when fixing it,
  add one when finding a defect you are not fixing.

## Verifying changes

- `pdflatex` may be absent in the sandbox. If so, say the build is unverified;
  do not claim a PDF renders correctly.
- Project selection and output filenames can be checked without TeX: put a
  stub `pdflatex` (`exit 0`) first on `PATH` in the scratchpad, run
  `echo n | bash compile-cover-letter.sh <role> --json <cfg> --preview`. The
  `n` cancels before any file is written. The design's scenario table
  (`docs/designs/known-issues-fixes.md` §Implementation plan) is the
  regression set.
- With TeX available: the variant loop in BUILDING.md §Verify every variant,
  then open the PDFs — exit 0 does not prove correct content.

## Privacy

The masters contain the author's real name, phone number, email and profile
URLs, and `configs/` names target employers. Never send these to external
services, and do not add new personal data without being asked.
