# Add the operations role and its engineering projects

## Status
Accepted

## Context

The résumé lists one position: a research assistantship that ended in
July 2025. Since 4 May 2026 the author has been Assistant Director of
Operations at a retail company and, on the author's own initiative, built:

- three Python pipelines that automate operational reporting and
  notifications (Excel in, an Outlook draft that a person reviews out),
  plus a repository comparing them;
- dev-env, a rootless-container development environment for a managed
  corporate Windows laptop, approved by the company's security team;
- claude-sandbox, a hardened container sandbox for running coding agents:
  non-root, dropped capabilities, an egress allowlist, a threat model and
  architecture decision records.

None of this is on the résumé. Every role reads as research only, and the
gap since July 2025 is unexplained. The main target is the
security-minded software engineer posting (`--software`), with
`--security` next.

Constraints decided on 2026-12-08:

- **No new role.** `--security` and `--software` take the new material.
  `--crypto` and `--applied` stay as they are, except for the job line.
- **The employer stays generic.** This repository is public.
- **Impact figures are placeholders** until the author provides them.
- **The four pipeline-family repositories become public after this
  change.** claude-sandbox is already public. A first audit, a grep over
  every commit, found no secrets, no committed data files and no
  employer names. A full gitleaks scan on the host is still pending.

## Decision

### D1. A second experience entry, listed first

`\professionalexperience` in `resume.tex` gets a new entry above the
existing one, in reverse chronological order.

| Part | Roles | Macros (content files) |
|---|---|---|
| Title line: *Assistant Director of Operations \| retail company, Mexico \| May 2026 – Present* | all four | `\expOpsTitle` |
| 2–3 outcome bullets (automated procedures, review safeguards, the approved dev environment), with impact figures as placeholders | `security`, `software` | `\expOpsAutomation{Security,Software}`, `\expOpsDevEnvShared` |

The existing entry and its macros (`\expTitle`, `\expOpening*`, …) do not
change. Renaming `\expTitle` would touch every content file for no
reader-visible gain.

The bullets describe **outcomes**: what changed in operations. D2
describes the engineering behind them. That split avoids saying the same
thing twice on one page.

### D2. Two résumé projects, shown only on `security` and `software`

| Entry | Link | Macros |
|---|---|---|
| Agent sandbox (claude-sandbox) | `github.com/fer-osorio/claude-sandbox` | `\subSandbox`, `\dateSandbox`, `\projSandbox{Security,Software}*` |
| Operations automation suite (the three pipelines) | `github.com/fer-osorio/excel-outlook-pipeline-docs`, the family's landing page, which links the three repositories | `\subOpsSuite`, `\dateOpsSuite`, `\projOpsSuite{Security,Software}*` |

Both are wrapped in `\showsecurityorsoftware{…}` and placed **first** in
`\projectsection`. There are no new `--no-*` flags: those exist for
optional sections, and these two always appear for their roles.

### D3. Skills and summary for `security` and `software`

- A new line `\skillsPlatformSecurity` (rootless Podman/Docker hardening,
  egress allowlisting, CI test gates, architecture decision records), shown
  with `\showsecurityorsoftware`. The shared macros
  (`\skillsSecurityEngShared`, …) also appear on the `crypto` résumé, so
  they are left unchanged.
- `\summarySecurity` and `\summarySoftware` gain one sentence on the
  current role.

### D4. Placeholders that are visible and reported

- `resume.tex` and `cover-letter.tex` define
  `\newcommand{\placeholder}[1]{\textbf{[#1]}}`. Content files use
  `\placeholder{N hours/week}` wherever a figure is pending.
- Each driver greps its content file for `\placeholder{` and warns at
  build time, with a count, so a PDF carrying placeholders isn't sent by
  mistake.
- A `drivers.bats` test runs against a temporary copy with one
  placeholder injected and asserts that the warning appears. The test
  doesn't depend on whether the real content still holds placeholders.
- Placeholders never go in `project-definitions.json`: `esc()` would
  print the backslash literally. Catalogue descriptions carry no figures.

This is a reminder, not enforcement: nothing stops anyone from using a
PDF with a warning.

### D5. Cover letters

- The catalogue gets the IDs `claude-sandbox` and `ops-automation`, with
  descriptions for all five roles. Relevance scores:

  | ID | crypto | security | software | applied | general |
  |---|---|---|---|---|---|
  | `claude-sandbox` | 4 | 10 | 10 | 3 | 8 |
  | `ops-automation` | 2 | 6 | 10 | 2 | 8 |

  Ties keep catalogue order and the new entries are appended, so `auto`
  gives:
  - `--crypto`: ntru, aes, thesis (unchanged, so `selection.bats`
    expectations hold)
  - `--security`: ntru, aes, claude-sandbox
  - `--software`: ntru, claude-sandbox, ops-automation
- `\openingBodySecurity` and `\openingBodySoftware` in `*-cover.tex` gain
  one sentence on the current role.
- Each catalogue project also needs, as ARCHITECTURE.md §Facts stored in
  more than one place requires:
  - the `schema.json` enums (×2);
  - the README relevance matrix;
  - the "Valid IDs" message expected in `selection.bats`.

### D6. English and Spanish

Every new macro is defined in both `en` and `es` (`en-cover` and
`es-cover` for D5). The parity checks in `static.bats` already enforce
this.

## Consequences

- **Easier:** both target résumés show current, verifiable work, and
  every role explains the time since July 2025.
- **Harder:**
  - The `security` and `software` résumés get longer. The page count can't
    be checked here (no TeX), and CI checks text, not length. If a page
    overflows, cutting content is the author's decision, not this design's.
  - Two links point at repositories that are private until they are
    published. **A PDF must not be sent before the five repositories are
    public.**
  - More placeholders mean more state to track until the figures arrive.

## Alternatives considered

- **New roles (`--devsecops`, `--automation`).**
  - *Attractive:* a title and summary aimed at each kind of posting.
  - *Rejected:* every role needs per-role macros in all four content
    files, every catalogue project, both drivers and both masters
    (ARCHITECTURE.md §Extension checklists). The pipelines alone are too
    thin to carry a dedicated automation title, and the primary target is
    already the `software` role.
- **A research/enterprise track crossed with roles.**
  - *Attractive:* one switch reshapes any role.
  - *Rejected:* it doubles the variants to test. Option D1–D3 gives the
    same result for the two roles that need it.
- **Leaving the job off the research résumés.**
  - *Attractive:* those résumés stay exactly as they are.
  - *Rejected:* a current job left off is a gap a reviewer asks about.
    One title line costs little.
- **The pipelines as experience only, with no project entry.**
  - *Attractive:* shorter.
  - *Rejected:* the experience bullets can't carry links or the
    engineering detail, and the code is what makes the claims checkable.

## Implementation plan

1. `docs: design for operations experience and projects (#N)`: this
   document.
2. `feat: add a placeholder macro and build-time warning (#N)` (D4),
   with its `drivers.bats` test.
3. `feat(resume): add the operations position to experience (#N)` (D1,
   en and es).
4. `feat(resume): add the sandbox and automation projects (#N)` (D2).
5. `feat(resume): add platform-security skills and summary lines (#N)`
   (D3).
6. `feat(cover-letter): add the sandbox and automation projects to the
   catalogue (#N)` (D5: catalogue, schema enums, README matrix, test
   expectation).
7. `feat(cover-letter): mention the current role in the engineering
   openings (#N)` (D5).
8. `docs: update ARCHITECTURE.md for the new projects (closes #N)`.

Before merging: run `bats tests/` locally (the render tier skips here)
and wait for CI's render tier. Before using a PDF, make the repositories
public and replace the placeholders.
