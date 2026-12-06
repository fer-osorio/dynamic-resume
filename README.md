# dynamic-resume

A LaTeX-based system for generating role-specific resumes and cover letters from a single master document per artifact.

| Document | Read it to |
|----------|-----------|
| README.md (this file) | Use the two compilers |
| [BUILDING.md](BUILDING.md) | Install the toolchain and verify a build |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Understand or change how it works; known issues |

---

## Table of Contents

- [Overview](#overview)
- [Role Variants](#role-variants)
- [Resume System](#resume-system)
  - [Quick Start](#quick-start)
  - [Optional Sections](#optional-sections)
  - [Usage Examples](#usage-examples)
  - [Customizing Content](#customizing-content)
- [Cover Letter System](#cover-letter-system)
  - [Quick Start](#quick-start-1)
  - [JSON Configuration](#json-configuration)
  - [CLI Reference](#cli-reference)
  - [Usage Examples](#usage-examples-1)
  - [Project Relevance Matrix](#project-relevance-matrix)
- [Language Support](#language-support)
- [Troubleshooting](#troubleshooting)
- [Best Practices](#best-practices)
- [FAQ](#faq)

---

## Overview

Two compilation systems sharing a common content directory:

- **Resume Compilation System** — generates role-specific resumes from `resume.tex` via `compile-resume.sh`
- **Cover Letter Automation System** — generates role-specific cover letters from `cover-letter.tex` via `compile-cover-letter.sh`

Both follow the same design: a language-agnostic LaTeX master, role flags injected as a generated preamble, and `content/` macro files holding the text ([ARCHITECTURE.md](ARCHITECTURE.md)). Dependencies and setup: [BUILDING.md](BUILDING.md).

Run both scripts from the repository root; PDFs are written there.

---

## Role Variants

Both systems support the same role flags:

| Flag | Title | Best For |
|------|-------|----------|
| `--crypto` | Cryptography Engineer | Defense contractors, cryptography-focused companies, research labs |
| `--security` | Security Engineer | Tech companies, cybersecurity vendors, fintech |
| `--software` | Software Engineer | General tech, startups, product teams |
| `--applied` | Applied Cryptographer | R&D teams, research institutions, academic-industry hybrid roles |
| `--general` | General Application | Cover letters only: networking, open applications |

---

## Resume System

### Quick Start

```bash
# Make executable (first time only; the scripts are committed without +x)
chmod +x compile-resume.sh

# Compile for security engineer role
./compile-resume.sh --security
# Output: resume-security-engineer.pdf

# See all options
./compile-resume.sh --help
```

### Optional Sections

#### Thesis (`--thesis`)

Include when applying to research-oriented roles, targeting companies valuing academic contributions, or where the position emphasizes R&D or cryptographic protocol design. Exclude for pure software engineering roles or when space is limited. Default: excluded.

#### Soft Skills (`--soft-skills`)

Include for senior or team lead positions, roles emphasizing collaboration or stakeholder management, and defense/government/enterprise targets. Exclude for pure IC technical roles, research-heavy positions, or startups where culture is assessed in interview. Default: excluded.

#### Conference Presentations (`--conferences`)

Include when applying to research-oriented roles or positions that value thought leadership, publications, or technical evangelism. Exclude for pure engineering/implementation roles or when space is limited. Default: excluded.

#### Security Portfolio (`--no-sec-portfolio`)

Included by default. Showcases web development, open-source contributions, and interactive cryptographic demonstrations. Exclude with `--no-sec-portfolio` for space-constrained or pure backend/systems roles with no frontend component.

#### Pixel Lab Project (`--no-pixel-lab`)

Included by default. Demonstrates Python, security testing, and statistical analysis skills. Exclude with `--no-pixel-lab` for strict 1-page requirements, pure C/C++ roles, or when the resume already shows sufficient Python coverage.

### Usage Examples

```bash
# Basic compilation
./compile-resume.sh --crypto
./compile-resume.sh --security
./compile-resume.sh --software
./compile-resume.sh --applied

# With optional sections
./compile-resume.sh --security --thesis --soft-skills
# Output: resume-security-engineer-thesis-soft.pdf

./compile-resume.sh --applied --thesis --conferences --no-pixel-lab
# Output: resume-applied-cryptographer-thesis-conf.pdf

./compile-resume.sh --crypto --thesis --no-pixel-lab
# Output: resume-cryptography-engineer-thesis.pdf

# Preview configuration, then confirm interactively (y/n)
./compile-resume.sh --security --thesis --preview

# Remove auxiliary LaTeX files
./compile-resume.sh --clean
```

**Output filename convention:**

```
resume-<role>[-thesis][-soft][-conf][-<lang>].pdf
```

`--no-pixel-lab` and `--no-sec-portfolio` do not change the filename, so they overwrite the default variant's PDF.

### Customizing Content

`resume.tex` holds layout and role logic; the words live in `content/en.tex` and `content/es.tex`. To change wording, edit the macro in **both** content files. To show something for one role only, wrap it in a helper:

```latex
\showcrypto{\item Bullet shown only for --crypto}
\showsecurityorsoftware{\item Bullet shown for --security or --software}
\showengineering{\item Bullet shown for every role except --applied}
```

Section order is the sequence of section macros (`\professionalsummary`, `\technicalskills`, …) after `\begin{document}` in `resume.tex`. Adding a role, language, or project touches several files: follow [ARCHITECTURE.md §Extension checklists](ARCHITECTURE.md#extension-checklists).

---

## Cover Letter System

### Quick Start

```bash
# Make executable (first time only)
chmod +x compile-cover-letter.sh

# Copy and edit a config template
cp configs/templates/role-specific.json configs/mycompany.json
$EDITOR configs/mycompany.json

# Compile
./compile-cover-letter.sh --security --json configs/mycompany.json
# Output: cover-letter-<company-slug>-security.pdf
```

The company slug comes from `company.name` in the JSON (lower-cased, spaces → hyphens, other characters dropped, 30 characters max), not from the config's filename.

### JSON Configuration

Required: `company.name`, `job_requirements.primary`, `projects.mode`. Everything else is optional (`null` or omitted). All fields:

```json
{
  "company": {
    "name": "Anthropic",
    "position": "Security Engineer",
    "focus_area": "cryptographic safety research"
  },
  "job_requirements": {
    "primary": "post-quantum cryptography",
    "secondary": "NIST compliance",
    "tertiary": null
  },
  "projects": {
    "mode": "auto",
    "add": [],
    "remove": []
  },
  "customization": {
    "opening_hook": null,
    "closing_note": null
  }
}
```

The script checks the required fields itself; `configs/schema.json` documents the format but is not used to validate it.

**`projects.mode`** — at most 3 projects; `ntru` is placed first unless removed.

| Value | Behaviour |
|-------|-----------|
| `auto` | `ntru` + top-ranked projects for the role until 3 slots are full |
| `manual` | `ntru` + the `add` list, in order |
| `hybrid` | As `auto`, then `add`. Because `auto` already fills all 3 slots, `add` is in practice skipped with a warning; `remove` only promotes the next-ranked project. |

`--add-project` behaves the same way: it only lands if a slot is still free. To pick projects exactly, use `manual`. See [ARCHITECTURE.md §Project selection](ARCHITECTURE.md#project-selection).

**Project IDs:** `ntru` · `aes` · `pixel-lab` · `thesis` · `security-portfolio`

### CLI Reference

```bash
./compile-cover-letter.sh <role> --json <path> [options]

Roles (choose one):  --crypto  --security  --software  --applied  --general

Required:
  --json <path>           JSON configuration file

Project overrides:
  --add-project <id>      Add a project if a slot is free (repeatable)
  --remove-project <id>   Remove a project (repeatable)

Options:
  --lang <code>           Output language: en (default), es
  --preview               Show configuration, prompt before compiling
  --clean                 Remove auxiliary LaTeX files
  --help                  Show help
```

### Usage Examples

The files under `configs/examples/` exist in the repo; `configs/<company>.json` stands for a config you create.

```bash
# Crypto engineer, auto selection
./compile-cover-letter.sh --crypto --json configs/examples/crypto-anthropic.json

# General application, manual selection
./compile-cover-letter.sh --general --json configs/examples/general-janestreet.json

# Applied cryptographer, preview first
./compile-cover-letter.sh --applied --json configs/<company>.json --preview

# Drop a project (the next-ranked one takes its slot)
./compile-cover-letter.sh --software --json configs/<company>.json --remove-project security-portfolio
```

**Output filename convention:**

```
cover-letter-<company-slug>-<role>[-<lang>].pdf
```

### Project Relevance Matrix

Source of truth: `projects/project-definitions.json`. Snapshot; higher = selected earlier.

| Project | crypto | security | software | applied | general |
|---------|--------|----------|----------|---------|---------|
| ntru | 10 | 9 | 7 | 10 | 8 |
| aes | 9 | 10 | 8 | 7 | 7 |
| pixel-lab | 7 | 8 | 9 | 8 | 6 |
| thesis | 8 | 7 | 5 | 10 | 6 |
| security-portfolio | 5 | 6 | 7 | 6 | 8 |

---

## Language Support

Both systems take `--lang`: `en` (default) or `es`. The language suffix is appended only for non-English output, so `--lang en` produces the same filename as omitting the flag.

```bash
./compile-resume.sh --security --lang es
# Output: resume-security-engineer-es.pdf

./compile-resume.sh --applied --thesis --conferences --lang es
# Output: resume-applied-cryptographer-thesis-conf-es.pdf

./compile-cover-letter.sh --security --json configs/<company>.json --lang es
# Output: cover-letter-<company-slug>-security-es.pdf
```

Spanish builds need TeX's Spanish Babel support ([BUILDING.md](BUILDING.md#latex-packages)). Adding a language: [ARCHITECTURE.md §Extension checklists](ARCHITECTURE.md#extension-checklists).

---

## Troubleshooting

Toolchain problems (missing `pdflatex`, `.sty` files, permissions): [BUILDING.md §Troubleshooting](BUILDING.md#troubleshooting-the-build-environment).

### Resume

**Compilation fails** — `pdflatex` output is suppressed; read `resume-<role>….log`, which is kept on failure. `resume.tex` cannot be compiled on its own (it needs the generated flags and a content file), so debug through the script.

**Wrong content appears** — use `--preview` to inspect the active configuration, then clean and recompile:
```bash
./compile-resume.sh --clean
./compile-resume.sh --security --preview
```

**"Multiple roles specified"** — exactly one role flag is allowed.

### Cover Letter

**Compilation fails** — check `<output-name>.log`. If there is no log, or it is stale, the Python generator probably failed first (for example, an unknown project ID in the JSON `add` list); its traceback is printed above the error.

**"Project limit (3) reached; skipping …"** — expected in `auto`/`hybrid`; see [`projects.mode`](#json-configuration).

**"No projects selected"** — the remove list eliminated all projects. Shorten `remove` or use `manual` with an `add` list.

**"Invalid project ID"** — valid IDs are: `ntru`, `aes`, `pixel-lab`, `thesis`, `security-portfolio`.

**JSON parse errors** — common causes: trailing commas, unescaped quotes.

---

## Best Practices

### Choosing a Role

| Job Posting Signals | Recommended Role |
|---------------------|------------------|
| "Cryptography", "post-quantum", "cryptographic protocols" | `--crypto` |
| "Security engineer", "cryptographic implementations", "NIST compliance" | `--security` |
| "Software engineer", "backend", "C++", "systems" | `--software` |
| "Applied cryptographer", "research", "R&D" | `--applied` |

### Resume Length Guidelines

- **1 page:** `--software` — exclude thesis, exclude soft skills
- **1.5–2 pages:** `--security` / `--crypto` — include thesis OR soft skills
- **2 pages:** `--applied` — include thesis AND soft skills

### Verifying All Variants

After editing any `.tex` file, build every role × language: [BUILDING.md §Verify every variant](BUILDING.md#verify-every-variant).

---

## FAQ

**Can I use multiple roles at once?**
No. Both systems enforce mutual exclusivity. Choose the single best-matching role.

**What is the difference between `--crypto` and `--applied`?**
`--crypto` emphasizes engineering and implementation; `--applied` emphasizes research and theory.

**Should I always include soft skills?**
No — only for senior roles, management positions, or when collaboration is explicitly emphasized in the job description.

**How do I add a project to the resume?**
Edit `\projectsection` in `resume.tex` and add its strings to both `content/en.tex` and `content/es.tex`. Resume projects are independent of `projects/project-definitions.json`, which only feeds cover letters.

**How do I force a specific project into a cover letter?**
Use `"mode": "manual"` with an `add` list. In `auto`/`hybrid`, `--add-project` and `add` are skipped once 3 slots are filled, which is almost always.

---

*Resume Compilation System v3.0 · Cover Letter Automation System v2.0 · Last Updated: 2026-12-06 · Author: Alexis Fernando Osorio Sarabio*
