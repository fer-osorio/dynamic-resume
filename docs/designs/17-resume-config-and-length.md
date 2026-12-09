# Résumé config file, page-length checks and a secure-development software profile

## Status
Accepted

## Context

Issue #17. The `--software` résumé built with default options runs to about
2.1 pages, measured from the PDF built on 2026-12-09. Professional Experience
ends 9 lines into page 2, and the PDF is still over two pages with
`--no-pixel-lab --no-sec-portfolio`.

1. **The same work is described twice.**
   - The first two research bullets describe NTRU and the AES library. The
     NTRU and AES project entries describe them again.
   - The two disagree on one figure: one says "20x performance
     improvement", the other "improving throughput by 2000%", which is 21x.
2. **Some sections are verbose.**
   - The summary runs to 8 lines and the skills list to 7 items.
   - Docker appears in two skill lines.
   - Some research bullets carry little weight for an engineering reader:
     SHA-512, the educational videos, the seminars, and "integration time
     60%".
3. **Projects are hard-coded.** `\projectsection` fixes which projects
   appear and in what order. The only switch, `--no-pixel-lab`, covers one
   project. Nothing measures the length of the PDF.
4. **`--software` doesn't match the target.** It is the main target, but its
   summary leads with cryptography rather than application security and
   secure development.

Decided on 2026-12-09:

- Rewrite `--software` rather than add a fifth role.
- The shortening applies to every role.
- A gitignored `config.local.json` holds personal settings, and a committed
  `config.local.example.json` documents them.

## Decision

### D1. A JSON config for the résumé

```json
{
  "role": "software",
  "lang": "en",
  "projects": ["claude-sandbox", "ops-automation", "aes"],
  "sections": { "secPortfolio": false, "softSkills": false, "conferences": false },
  "output": "resume-software-engineer.pdf"
}
```

**Keys.** Every key is optional.
- An absent key falls back to the role's default (D2), or to today's value.
- An unknown key is an error, so a typo can't be silently ignored.
- `projects` is ordered.
- `output` names the PDF. Without it, the filename is built as it is today.

**Where it comes from.**
- `compile-resume.sh --config PATH` reads `PATH`.
- Without `--config`, the driver reads `config.local.json` from the repo
  root if that file exists, and prints `Using config: config.local.json` so
  the build is never silently shaped by hidden state.
- `--no-config` skips the automatic read.
- Running with no arguments still prints help, unless `config.local.json`
  exists, in which case it builds from that file.

**Precedence:** CLI flags, then the config, then the role defaults.
- `--thesis` appends `thesis` to the project list if it is absent.
- `--no-pixel-lab` removes `pixel-lab`.
- `--no-sec-portfolio`, `--soft-skills` and `--conferences` set their
  section.
- A role flag replaces the config's role, and the project list is then
  validated against the new role.

**Parsing.** `python3 -I` with the standard `json` module. The cover-letter
driver already requires `python3`, and `check_dependencies` in the résumé
driver gains it. Validation errors name the key and list the valid values.

**Git.**
- A new `.gitignore` lists `config.local.json`.
- `config.local.example.json` is committed and passes validation. A test
  builds it.

**Tests stay hermetic.** `make_sandbox` copies only tracked files, so a
developer's `config.local.json` never reaches a test run.

### D2. Projects as an ordered list of IDs

**One macro per project.** Each project block in `\projectsection` moves
into its own macro in `resume.tex`, and the per-role wording stays in the
content files:

| ID | Macro | Roles with wording |
|---|---|---|
| `claude-sandbox` | `\projectClaudeSandbox` | security, software |
| `ops-automation` | `\projectOpsAutomation` | security, software |
| `ntru` | `\projectNtru` | all |
| `aes` | `\projectAes` | all |
| `pixel-lab` | `\projectPixelLab` | all |
| `thesis` | `\projectThesis` | all |

- The IDs are spelled as in the cover-letter catalogue, but the two lists
  remain separate (ARCHITECTURE.md §Facts stored in more than one place).
- The driver emits `\newcommand{\selectedprojects}{\projectX\projectY…}`
  in the configured order.
- `\projectsection` prints its heading and `\selectedprojects`, or nothing
  when the list is empty.
- `\ifincludepixellab` and `\ifincludethesis` go away. Membership in the
  list replaces them.

**The driver rejects:**
- an unknown ID;
- a duplicate ID;
- a project with no wording for the role, such as `claude-sandbox` on
  `--crypto`. Otherwise that project would print a heading with no bullets.

**Per-role defaults** sit in one table in the driver, together with the
section defaults:

| Role | Default projects | Security portfolio |
|---|---|---|
| crypto | ntru, aes, pixel-lab | on |
| security | claude-sandbox, ntru, aes | on |
| software | claude-sandbox, ops-automation, aes | off |
| applied | ntru, aes, pixel-lab | on |

These defaults are a proposal. The D3 check decides whether they fit.
Changing the defaults changes what a plain `--security` or `--software`
build produces, and that change is intended.

### D3. Page-length checks

**In `resume.tex`.** `\label{dr:end-experience}` is placed at the end of
`\professionalexperience`.

**In the driver, after a successful build and before cleanup:**
- It reads the page count from the log line `Output written on … (N pages`.
- It reads the label's page from `<job>.aux`, from the second brace group
  of `\newlabel{dr:end-experience}`.
- It warns on either of these:
  - more than 2 pages;
  - experience ending after page 1.
- It also warns when it can't find either value, so a renamed label or a
  changed log format doesn't pass silently.
- It warns rather than fails, so a long build on purpose (`--thesis
  --conferences`) still produces a PDF.

**Tests:**
- **`drivers.bats`:** the pdflatex stub gains `STUB_PAGES` and
  `STUB_EXP_PAGE`, which it writes into the log and the `.aux`. Three
  cases:
  - 3 pages: warns;
  - experience on page 2: warns;
  - 2 pages with experience on page 1: no warning.

  These run locally.
- **`render.bats`:** a new test builds every role's default in `en` and
  `es`, plus `config.local.example.json`, and fails on either warning. It
  runs only in CI, because the sandbox has no TeX.
  - The opt-in sections (`--thesis`, `--soft-skills`, `--conferences`)
    are exempt.
  - Spanish runs longer than English, so `es` is the binding case.

**Seen failing:**
- The render test is pushed in a commit of its own before the content
  cuts (D4). CI must fail on it, at least for `--software en`, and that run
  is the evidence that the check bites.
- The stub tests are run against the parent commit.

### D4. Shorter content, every role

These budgets guide the wording. Only the page check of D3 enforces
anything.

| Part | Budget |
|---|---|
| Summary | ≤ 4 lines |
| Skills | ≤ 5 items, ≤ 2 lines each |
| Operations job | 2 bullets (unchanged) |
| Research job | ≤ 5 bullets per role |
| Each project | ≤ 2 bullets |

**Experience states outcomes; projects state the engineering.** No fact
appears in both places.
- For NTRU and the AES library, the research bullet keeps the result and
  the project entry keeps how it was built.
- A role that doesn't list a project keeps that project's outcome in its
  research bullet.

**Cuts already identified:**
- **Skills.**
  - Merge Docker into one line.
  - Fold "Systems & Platforms" into the tools line.
  - Drop "Documentation & Collaboration" for the engineering roles.
- **Research bullets** for security and software: drop SHA-512, the
  educational videos, the seminars and "integration time 60%". Crypto and
  applied keep the seminar and teaching bullets, within their 5-bullet
  budget.
- **Speed-up figure.** Use one figure in both places. **The author has to
  say which is correct.**

### D5. `--software` rewritten toward secure development

**Title.** "Software Engineer (Secure Development)" replaces "Software
Engineer (Security Focus)".
- The new title matches what the projects show: threat modelling, least
  privilege, input validation, test gates and key storage in an HSM.
- "Application Security" was considered and rejected. It suggests code
  review, SAST/DAST and vulnerability-finding experience that the résumé
  doesn't show.
- The title is stored in `\roleTitleSoftware` (en, es) and in `ROLE_NAME`
  in the driver.
- The output filename stays `resume-software-engineer.pdf`.

**Summary.** It leads with a secure SDLC: threat modelling, least
privilege, CI test gates and human review of automated output. Cryptography
becomes supporting depth.

**Skills.** Secure development comes first. The platform-security line
stays, and C/C++ performance work moves down.

**Research bullets.** The `*Software` variants reframe the AES library
around key management through PKCS#11 and HSM storage, and around testing
against NIST vectors.

### D6. English and Spanish

Every new or rewritten macro is written in both languages, and the parity
checks in `static.bats` enforce this. Spanish is held to the same page
check.

## Consequences

**Easier:**
- One file describes a build.
- Projects can be reordered per application without editing `resume.tex`.
- Length regressions fail in CI instead of being found in the PDF.

**Harder:**
- **More places hold the same facts.** These become new rows in
  ARCHITECTURE.md §Facts stored in more than one place:
  - the résumé project IDs: the driver's table and the `\project*`
    macros;
  - which roles have wording for each project;
  - the per-role defaults.

  A `static.bats` test checks that the driver's IDs match the `\project*`
  macros.
- **A hidden local file can shape a build.** The `Using config:` notice
  and `--no-config` are the mitigation.
- **Default builds of `--security` and `--software` change** (D2).
- **The page check measures pages, not quality.** A cut that fits but reads
  badly passes.
- **The cover letter isn't covered.** The cover letter's software opening
  still leads with cryptography, and its relevance scores are unchanged.
  That is a follow-up issue, not this one.

## Alternatives considered

- **More `--no-*` flags, one per project** (`--no-ntru`, `--no-aes`).
  - *Attractive:* about ten lines of driver code.
  - *Rejected:* it adds one flag per project forever, can't reorder, and
    doesn't check the length.
- **A fifth role for application security.**
  - *Attractive:* keeps today's `--software` text as it is.
  - *Rejected:* the role set is stored in every content file, both
    drivers, both masters and the catalogue (ARCHITECTURE.md §Extension
    checklists). The author doesn't need today's `--software` text.
- **Making the driver fail when the length is exceeded.**
  - *Attractive:* nothing over two pages could ever be produced.
  - *Rejected:* it blocks deliberate long builds. CI fails on the default
    builds instead.
- **Reading `config.local.json` only through `--config`.**
  - *Attractive:* no hidden state.
  - *Rejected:* the point of a local file is to build without retyping
    its path. The notice makes the automatic read visible.
- **Adding build outputs to the new `.gitignore`.**
  - *Attractive:* removes the "do not commit build outputs" hazard.
  - *Rejected here:* it changes a separate convention (CLAUDE.md). A
    one-line follow-up can do it.

## Implementation plan

1. `docs: design for résumé config and length checks (#17)`: this
   document.
2. `refactor(resume): select projects by an ordered ID list (#17)`
   (D2).
   - Today's per-role output is unchanged: the default lists reproduce the
     current set and order.
   - Includes the ID/macro `static.bats` test.
3. `feat(resume): read a JSON config and config.local.json (#17)`
   (D1). Includes `.gitignore`, `config.local.example.json` and the driver
   tests.
4. `feat(resume): warn when the PDF overflows its page budget (#17)`
   (D3: label, driver, stub, `drivers.bats`).
5. `test(render): fail when a default build overflows (#17)`. Pushed
   alone, CI is expected to fail on it.
6. `refactor(content): shorten shared content for every role (#17)`
   (D4, en and es). Needs the author's answer on the speed-up figure.
7. `feat(resume): change per-role default projects and sections (#17)`
   (D2 table).
8. `feat(content): rewrite the software role toward secure development
   (#17)` (D5).
9. `docs: update README, ARCHITECTURE.md and CLAUDE.md (closes #17)`.

Steps 6 to 8 repeat until CI's render tier passes. The sandbox can't check
the length, so each round needs a push.
