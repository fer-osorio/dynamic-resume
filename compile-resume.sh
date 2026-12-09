#!/bin/bash

# =============================================================================
# Resume Compiler v3.0
# =============================================================================
# Compiles LaTeX resume with role-specific customization
# Supports 4 role variants, optional sections, and multiple languages
# =============================================================================

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# =============================================================================
# Configuration Variables
# =============================================================================
ROLE=""
ROLE_FLAG=""
ROLE_NAME=""
OUTPUT_SUFFIX=""

INCLUDE_SOFT_SKILLS=false # Default OFF (more management-oriented)
INCLUDE_SEC_PORTFOLIO=""      # Empty: the role's default (default_sec_portfolio)
INCLUDE_CONFERENCES=false # Default OFF (more research-oriented)

# Projects (docs/designs/17-resume-config-and-length.md §D2): an ordered list
# of IDs, the role's defaults unless set; --thesis and --no-pixel-lab edit it.
PROJECTS=()
PROJECTS_SET=false
FLAG_THESIS=false
FLAG_NO_PIXEL_LAB=false

DOC_LANG="en"
SUPPORTED_LANGS=("en" "es")

PREVIEW_MODE=false
CLEAN_ONLY=false

# Page budget (docs/designs/17-resume-config-and-length.md §D3)
MAX_PAGES=2
EXPERIENCE_LAST_PAGE=1

# Config file (docs/designs/17-resume-config-and-length.md §D1). CLI flags win
# over it; it wins over the role's defaults. CLI_SET lists what the CLI set.
LOCAL_CONFIG="config.local.json"
CONFIG_FILE=""
NO_CONFIG=false
CLI_SET=" "
OUTPUT_OVERRIDE=""

# =============================================================================
# Helper Functions
# =============================================================================

print_header() {
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Resume Compiler v3.0${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

show_help() {
    print_header
    echo -e "${BOLD}USAGE:${NC}"
    echo -e "  ./compile-resume.sh <role> [options]"
    echo ""
    echo -e "${BOLD}ROLES (choose exactly one):${NC}"
    echo -e "  ${CYAN}--crypto${NC}              Cryptography Engineer (most specialized)"
    echo -e "  ${CYAN}--security${NC}            Security Engineer (Cryptography Focus)"
    echo -e "  ${CYAN}--software${NC}            Software Engineer (Secure Development)"
    echo -e "  ${CYAN}--applied${NC}             Applied Cryptographer (research focus)"
    echo ""
    echo -e "${BOLD}OPTIONS:${NC}"
    echo -e "  ${CYAN}--thesis${NC}              Add the thesis project"
    echo -e "  ${CYAN}--soft-skills${NC}         Include professional/soft skills section"
    echo -e "  ${CYAN}--conferences${NC}         Include conference presentations section"
    echo -e "  ${CYAN}--no-pixel-lab${NC}        Remove the Pixel Lab project"
    echo -e "  ${CYAN}--sec-portfolio${NC}       Include the security portfolio section (default: all roles but --software)"
    echo -e "  ${CYAN}--no-sec-portfolio${NC}    Exclude the security portfolio section"
    echo -e "  ${CYAN}--lang <code>${NC}         Output language: en (default), es"
    echo -e "  ${CYAN}--config <file>${NC}       Read role, language, projects and sections from a JSON file"
    echo -e "                        (default: ${LOCAL_CONFIG} when it exists; flags override it)"
    echo -e "  ${CYAN}--no-config${NC}           Do not read ${LOCAL_CONFIG}"
    echo -e "  ${CYAN}--preview${NC}             Show configuration without compiling"
    echo -e "  ${CYAN}--clean${NC}               Clean auxiliary files and exit"
    echo -e "  ${CYAN}--help${NC}                Show this help message"
    echo ""
    echo -e "${BOLD}EXAMPLES:${NC}"
    echo -e "  ${GREEN}# Cryptography Engineer with thesis${NC}"
    echo -e "  ./compile-resume.sh --crypto --thesis"
    echo ""
    echo -e "  ${GREEN}# Software Engineer with its default projects (sandbox, ops automation, AES)${NC}"
    echo -e "  ./compile-resume.sh --software"
    echo ""
    echo -e "  ${GREEN}# Security Engineer, preview before compile${NC}"
    echo -e "  ./compile-resume.sh --security --preview"
    echo ""
    echo -e "  ${GREEN}# Applied Cryptographer with all research sections${NC}"
    echo -e "  ./compile-resume.sh --applied --thesis --conferences"
    echo ""
    echo -e "${BOLD}OUTPUT FILES:${NC}"
    echo -e "  resume-cryptography-engineer.pdf"
    echo -e "  resume-security-engineer.pdf"
    echo -e "  resume-software-engineer.pdf"
    echo -e "  resume-applied-cryptographer.pdf"
    echo ""
    echo -e "  (suffixes added for projects added to (-<id>) or removed from (-no-<id>) the"
    echo -e "   role's defaults, --soft-skills, --conferences, a security portfolio differing from"
    echo -e "   the role's default (-sec-portfolio / -no-sec-portfolio), --lang <non-en>)"
    echo ""
}

clean_auxiliary_files() {
    print_info "Cleaning auxiliary files..."
    # With a job name, remove only that build's files; without one (--clean),
    # only files this driver can have produced.
    local job="$1"
    if [ -n "$job" ]; then
        rm -f "$job.aux" "$job.log" "$job.out" temp_resume.tex 2>/dev/null
    else
        rm -f resume-*.aux resume-*.log resume-*.out temp_resume.tex 2>/dev/null
    fi
    print_success "Cleanup complete"
}

# Warns when a content file still holds \placeholder{...} figures. Counts
# the whole file, so a role that doesn't show them is warned too.
warn_placeholders() {
    local label=$1 file=$2 n
    n=$(grep -o '\\placeholder{' "$file" | wc -l)
    if [ "$n" -gt 0 ]; then
        print_warning "${label} holds ${n} placeholder(s) (\\placeholder{...}); check the PDF before sending it."
    fi
}

# set_role <crypto|security|software|applied>
set_role() {
    ROLE="$1"
    case $1 in
        crypto)
            ROLE_FLAG="cryptoengineertrue"
            ROLE_NAME="Cryptography Engineer"
            OUTPUT_SUFFIX="cryptography-engineer"
            ;;
        security)
            ROLE_FLAG="securityengineertrue"
            ROLE_NAME="Security Engineer (Cryptography Focus)"
            OUTPUT_SUFFIX="security-engineer"
            ;;
        software)
            ROLE_FLAG="softwareengineertrue"
            ROLE_NAME="Software Engineer (Secure Development)"
            OUTPUT_SUFFIX="software-engineer"
            ;;
        applied)
            ROLE_FLAG="appliedcryptotrue"
            ROLE_NAME="Applied Cryptographer"
            OUTPUT_SUFFIX="applied-cryptographer"
            ;;
    esac
}

# Checks the config's shape and values, then prints one key=value line per
# setting. Values are restricted to safe characters, so the shell can read them
# without quoting. Project IDs are checked against the table afterwards.
CONFIG_PARSER='
import json, re, sys
KEYS = ("role", "lang", "projects", "sections", "output")
ROLES = ("crypto", "security", "software", "applied")
SECTIONS = ("secPortfolio", "softSkills", "conferences")

def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)

try:
    with open(sys.argv[1], encoding="utf-8") as f:
        c = json.load(f)
except OSError as e:
    fail("cannot read it: %s" % e.strerror)
except ValueError as e:
    fail("invalid JSON: %s" % e)
if not isinstance(c, dict):
    fail("the top level must be an object")
for k in c:
    if k not in KEYS:
        fail("unknown key %r (valid keys: %s)" % (k, ", ".join(KEYS)))
if "role" in c:
    if c["role"] not in ROLES:
        fail("role must be one of: %s" % ", ".join(ROLES))
    print("role=" + c["role"])
if "lang" in c:
    if not isinstance(c["lang"], str) or not re.fullmatch(r"[a-z]{2,3}", c["lang"]):
        fail("lang must be a language code such as en")
    print("lang=" + c["lang"])
if "projects" in c:
    p = c["projects"]
    if not isinstance(p, list) or not all(
            isinstance(i, str) and re.fullmatch(r"[a-z0-9][a-z0-9-]*", i) for i in p):
        fail("projects must be a list of project IDs")
    print("projects=" + " ".join(p))
if "sections" in c:
    s = c["sections"]
    if not isinstance(s, dict):
        fail("sections must be an object")
    for k, v in s.items():
        if k not in SECTIONS:
            fail("unknown section %r (valid: %s)" % (k, ", ".join(SECTIONS)))
        if not isinstance(v, bool):
            fail("section %r must be true or false" % k)
        print("%s=%s" % (k, str(v).lower()))
if "output" in c:
    o = c["output"]
    if not isinstance(o, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*[.]pdf", o):
        fail("output must be a file name ending in .pdf, with no directory")
    print("output=" + o)
'

# load_config <file>: applies the config wherever the CLI did not set a value.
load_config() {
    local file=$1 parsed line key val
    if ! command -v python3 &>/dev/null; then
        print_error "Missing dependency: python3 (to read ${file})"
        exit 1
    fi
    if ! parsed=$(python3 -I -c "$CONFIG_PARSER" "$file" 2>&1); then
        print_error "Config ${file}: ${parsed}"
        exit 1
    fi
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        key=${line%%=*}
        val=${line#*=}
        case "$key" in
            role)
                [ -n "$ROLE" ] || set_role "$val"
                ;;
            projects)
                read -r -a PROJECTS <<< "$val"
                PROJECTS_SET=true
                ;;
            output)
                OUTPUT_OVERRIDE="$val"
                ;;
            *)
                [[ "$CLI_SET" == *" $key "* ]] && continue
                case "$key" in
                    lang)         DOC_LANG="$val" ;;
                    secPortfolio) INCLUDE_SEC_PORTFOLIO="$val" ;;
                    softSkills)   INCLUDE_SOFT_SKILLS="$val" ;;
                    conferences)  INCLUDE_CONFERENCES="$val" ;;
                esac
                ;;
        esac
    done <<< "$parsed"
}

# check_length <job>: warns when the PDF exceeds MAX_PAGES or Professional
# Experience ends after EXPERIENCE_LAST_PAGE. Reads the page count from the log
# (joined, since TeX wraps long lines) and the page of \label{dr:end-experience}
# from the .aux. Warns, too, when either cannot be found.
check_length() {
    local job=$1 pages exp_page
    pages=$(tr -d '\n' < "$job.log" 2>/dev/null \
        | grep -o 'Output written on [^(]*([0-9]* page' | grep -o '[0-9]* page$' | grep -o '^[0-9]*')
    exp_page=$(sed -n 's/^\\newlabel{dr:end-experience}{{[^}]*}{\([0-9][0-9]*\)}.*/\1/p' "$job.aux" 2>/dev/null)
    if [ -z "$pages" ] || [ -z "$exp_page" ]; then
        print_warning "Could not measure the page budget (page count: ${pages:-not found}; end of experience: ${exp_page:-not found}); check the PDF."
        return
    fi
    if [ "$pages" -gt "$MAX_PAGES" ]; then
        print_warning "The PDF runs to ${pages} pages (budget: ${MAX_PAGES})."
    fi
    if [ "$exp_page" -gt "$EXPERIENCE_LAST_PAGE" ]; then
        print_warning "Professional Experience ends on page ${exp_page} (budget: page ${EXPERIENCE_LAST_PAGE})."
    fi
}

validate_role() {
    if [ -z "$ROLE" ]; then
        print_error "No role specified"
        echo ""
        echo "Please specify exactly one role:"
        echo "  --crypto, --security, --software, or --applied"
        echo ""
        echo "Run './compile-resume.sh --help' for usage information"
        exit 1
    fi
}

# Résumé project table. Keep the IDs in sync with the \project* macros in
# resume.tex (static.bats checks it).
PROJECT_IDS=(claude-sandbox ops-automation ntru aes pixel-lab thesis)

project_macro() {
    case $1 in
        claude-sandbox) echo projectClaudeSandbox ;;
        ops-automation) echo projectOpsAutomation ;;
        ntru)           echo projectNtru ;;
        aes)            echo projectAes ;;
        pixel-lab)      echo projectPixelLab ;;
        thesis)         echo projectThesis ;;
    esac
}

# Roles the content files have wording for. Any other role would print the
# project's heading with no bullets.
project_roles() {
    case $1 in
        claude-sandbox|ops-automation) echo "security software" ;;
        *) echo "crypto security software applied" ;;
    esac
}

default_projects() {
    case $1 in
        crypto|applied) echo "ntru aes pixel-lab" ;;
        security)       echo "claude-sandbox ntru aes" ;;
        software)       echo "claude-sandbox ops-automation aes" ;;
    esac
}

default_sec_portfolio() {
    case $1 in
        software) echo false ;;
        *)        echo true ;;
    esac
}

# has_project <id> <list...>
has_project() {
    local id=$1 p
    shift
    for p in "$@"; do
        [ "$p" = "$id" ] && return 0
    done
    return 1
}

# Fills in the role's defaults for whatever the CLI and config left unset:
# the security portfolio and PROJECTS (then applies the project flag edits).
resolve_defaults() {
    local p kept=()
    if [ -z "$INCLUDE_SEC_PORTFOLIO" ]; then
        INCLUDE_SEC_PORTFOLIO=$(default_sec_portfolio "$ROLE")
    fi
    if [ "$PROJECTS_SET" != true ]; then
        read -r -a PROJECTS <<< "$(default_projects "$ROLE")"
    fi
    if [ "$FLAG_THESIS" = true ] && ! has_project thesis "${PROJECTS[@]}"; then
        PROJECTS+=(thesis)
    fi
    if [ "$FLAG_NO_PIXEL_LAB" = true ]; then
        for p in "${PROJECTS[@]}"; do
            [ "$p" = pixel-lab ] || kept+=("$p")
        done
        PROJECTS=("${kept[@]}")
    fi
}

validate_projects() {
    local p seen=()
    for p in "${PROJECTS[@]}"; do
        if [ -z "$(project_macro "$p")" ]; then
            print_error "Unknown project ID: '${p}'"
            echo "  Valid IDs: ${PROJECT_IDS[*]}"
            exit 1
        fi
        if has_project "$p" "${seen[@]}"; then
            print_error "Project listed twice: '${p}'"
            exit 1
        fi
        seen+=("$p")
        case " $(project_roles "$p") " in
            *" $ROLE "*) ;;
            *)
                print_error "Project '${p}' has no wording for the ${ROLE} role (roles: $(project_roles "$p"))"
                exit 1
                ;;
        esac
    done
}

validate_lang() {
    for l in "${SUPPORTED_LANGS[@]}"; do
        [ "$DOC_LANG" = "$l" ] && return 0
    done
    print_error "Unsupported language: '${DOC_LANG}'"
    echo ""
    echo "  Supported languages: $(IFS=' | '; echo "${SUPPORTED_LANGS[*]}")"
    echo ""
    echo "  Run './compile-resume.sh --help' for usage information."
    exit 1
}

check_dependencies() {
    if ! command -v pdflatex &>/dev/null; then
        print_error "Missing dependency: pdflatex (install texlive-latex-base; see BUILDING.md)"
        exit 1
    fi
}

build_output_filename() {
    if [ -n "$OUTPUT_OVERRIDE" ]; then
        echo "$OUTPUT_OVERRIDE"
        return
    fi
    local filename="resume-${OUTPUT_SUFFIX}" p defaults
    read -r -a defaults <<< "$(default_projects "$ROLE")"

    # Projects added to the role's defaults (order alone adds nothing)
    for p in "${PROJECTS[@]}"; do
        has_project "$p" "${defaults[@]}" || filename="${filename}-${p}"
    done

    if [ "$INCLUDE_SOFT_SKILLS" = true ]; then
        filename="${filename}-soft"
    fi

    if [ "$INCLUDE_CONFERENCES" = true ]; then
        filename="${filename}-conf"
    fi

    # Removals get suffixes too, so they never overwrite the default PDF
    for p in "${defaults[@]}"; do
        has_project "$p" "${PROJECTS[@]}" || filename="${filename}-no-${p}"
    done

    if [ "$INCLUDE_SEC_PORTFOLIO" != "$(default_sec_portfolio "$ROLE")" ]; then
        if [ "$INCLUDE_SEC_PORTFOLIO" = true ]; then
            filename="${filename}-sec-portfolio"
        else
            filename="${filename}-no-sec-portfolio"
        fi
    fi

    if [ "$DOC_LANG" != "en" ]; then
        filename="${filename}-${DOC_LANG}"
    fi

    echo "${filename}.pdf"
}

show_preview() {
    local output_file=$(build_output_filename)

    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  PREVIEW MODE${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${BOLD}Role:${NC}             ${ROLE_NAME}"
    echo -e "${BOLD}Role Flag:${NC}        ${ROLE_FLAG}"
    echo -e "${BOLD}Language:${NC}         ${DOC_LANG}"
    echo ""
    echo -e "${BOLD}Optional Sections:${NC}"

    if [ "$INCLUDE_SOFT_SKILLS" = true ]; then
        echo -e "  Soft Skills:    ${GREEN}✓ INCLUDED${NC}"
    else
        echo -e "  Soft Skills:    ${YELLOW}✗ EXCLUDED${NC} (default)"
    fi

    if [ "$INCLUDE_CONFERENCES" = true ]; then
        echo -e "  Conferences:    ${GREEN}✓ INCLUDED${NC}"
    else
        echo -e "  Conferences:    ${YELLOW}✗ EXCLUDED${NC} (default)"
    fi

    local sp_note=""
    [ "$INCLUDE_SEC_PORTFOLIO" = "$(default_sec_portfolio "$ROLE")" ] && sp_note=" (role default)"
    if [ "$INCLUDE_SEC_PORTFOLIO" = true ]; then
        echo -e "  Sec Portfolio:  ${GREEN}✓ INCLUDED${NC}${sp_note}"
    else
        echo -e "  Sec Portfolio:  ${YELLOW}✗ EXCLUDED${NC}${sp_note}"
    fi

    echo ""
    echo -e "${BOLD}Projects:${NC}"
    if [ ${#PROJECTS[@]} -eq 0 ]; then
        echo -e "  (none: the section is omitted)"
    else
        local i=1 p
        for p in "${PROJECTS[@]}"; do
            echo -e "  ${i}. ${p}"
            i=$((i + 1))
        done
    fi

    echo ""
    echo -e "${BOLD}Expected Output:${NC}  ${output_file}"
    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
}

# =============================================================================
# Argument Parsing
# =============================================================================

# With no arguments: build from config.local.json if there is one, else help.
if [ $# -eq 0 ] && [ ! -f "$LOCAL_CONFIG" ]; then
    show_help
    exit 0
fi

# Parse arguments
while [ $# -gt 0 ]; do
    case "$1" in
        --crypto)
            if [ -n "$ROLE" ]; then
                print_error "Multiple roles specified. Choose only one role."
                exit 1
            fi
            set_role crypto
            ;;
        --security)
            if [ -n "$ROLE" ]; then
                print_error "Multiple roles specified. Choose only one role."
                exit 1
            fi
            set_role security
            ;;
        --software)
            if [ -n "$ROLE" ]; then
                print_error "Multiple roles specified. Choose only one role."
                exit 1
            fi
            set_role software
            ;;
        --applied)
            if [ -n "$ROLE" ]; then
                print_error "Multiple roles specified. Choose only one role."
                exit 1
            fi
            set_role applied
            ;;
        --thesis)
            FLAG_THESIS=true
            ;;
        --soft-skills)
            INCLUDE_SOFT_SKILLS=true
            CLI_SET+="softSkills "
            ;;
        --conferences)
            INCLUDE_CONFERENCES=true
            CLI_SET+="conferences "
            ;;
        --no-pixel-lab)
            FLAG_NO_PIXEL_LAB=true
            ;;
        --sec-portfolio)
            INCLUDE_SEC_PORTFOLIO=true
            CLI_SET+="secPortfolio "
            ;;
        --no-sec-portfolio)
            INCLUDE_SEC_PORTFOLIO=false
            CLI_SET+="secPortfolio "
            ;;
        --lang)
            shift
            if [ -z "$1" ]; then
                print_error "--lang requires a language code (e.g. en, es)"
                exit 1
            fi
            DOC_LANG="$1"
            CLI_SET+="lang "
            ;;
        --config)
            shift
            if [ -z "$1" ]; then
                print_error "--config requires a path to a JSON file"
                exit 1
            fi
            CONFIG_FILE="$1"
            ;;
        --no-config)
            NO_CONFIG=true
            ;;
        --preview)
            PREVIEW_MODE=true
            ;;
        --clean)
            CLEAN_ONLY=true
            ;;
        --help)
            show_help
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            echo ""
            echo "Run './compile-resume.sh --help' for usage information"
            exit 1
            ;;
    esac
    shift
done

# =============================================================================
# Main Execution
# =============================================================================

print_header

# Handle clean-only mode
if [ "$CLEAN_ONLY" = true ]; then
    clean_auxiliary_files
    exit 0
fi

# Read the config file, if any, under the CLI flags
if [ -z "$CONFIG_FILE" ] && [ "$NO_CONFIG" != true ] && [ -f "$LOCAL_CONFIG" ]; then
    CONFIG_FILE="$LOCAL_CONFIG"
fi
if [ -n "$CONFIG_FILE" ]; then
    print_info "Using config: ${CONFIG_FILE}"
    load_config "$CONFIG_FILE"
fi

# Validate role selection
validate_role
validate_lang
resolve_defaults
validate_projects
check_dependencies

# Show preview if requested
if [ "$PREVIEW_MODE" = true ]; then
    show_preview

    # Ask for confirmation
    echo -ne "${BOLD}Proceed with compilation?${NC} (y/n): "
    read -r response
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        print_info "Compilation cancelled"
        exit 0
    fi
    echo ""
fi

# Build output filename
OUTPUT_FILE=$(build_output_filename)

# Display compilation info
print_info "Compiling: ${BOLD}${ROLE_NAME}${NC}"
if [ "$INCLUDE_SOFT_SKILLS" = true ] || [ "$INCLUDE_CONFERENCES" = true ]; then
    echo -ne "  Optional sections: "
    [ "$INCLUDE_SOFT_SKILLS" = true ] && echo -n "soft-skills "
    [ "$INCLUDE_CONFERENCES" = true ] && echo -n "conferences "
    echo ""
fi
echo "  Projects: ${PROJECTS[*]:-(none)}"

# =============================================================================
# Create temporary LaTeX file with flags
# =============================================================================

cat > temp_resume.tex << 'PREAMBLE_END'
% Auto-generated preamble - DO NOT EDIT MANUALLY
\newif\ifcryptoengineer
\newif\ifsecurityengineer
\newif\ifsoftwareengineer
\newif\ifappliedcrypto
\newif\ifincludesoftskills
\newif\ifincludesecportfolio
\newif\ifincludeconferences

% Set role flags (only one should be true)
\cryptoengineerfalse
\securityengineerfalse
\softwareengineerfalse
\appliedcryptofalse

PREAMBLE_END

# Add the selected role flag
echo "\\${ROLE_FLAG}" >> temp_resume.tex

# Add optional section flags
if [ "$INCLUDE_SOFT_SKILLS" = true ]; then
    echo "\\includesoftskillstrue" >> temp_resume.tex
else
    echo "\\includesoftskillsfalse" >> temp_resume.tex
fi

if [ "$INCLUDE_SEC_PORTFOLIO" = true ]; then
    echo "\\includesecportfoliotrue" >> temp_resume.tex
else
    echo "\\includesecportfoliofalse" >> temp_resume.tex
fi

if [ "$INCLUDE_CONFERENCES" = true ]; then
    echo "\\includeconferencestrue" >> temp_resume.tex
else
    echo "\\includeconferencesfalse" >> temp_resume.tex
fi

# Selected projects, in order (\def, so \projectsection can test it against \empty)
{
    echo "\\def\\selectedprojects{%"
    for p in "${PROJECTS[@]}"; do
        echo "\\$(project_macro "$p")"
    done
    echo "}"
} >> temp_resume.tex

# Inject language content file
CONTENT_FILE="content/${DOC_LANG}.tex"
if [ ! -f "$CONTENT_FILE" ]; then
    print_error "Content file not found: ${CONTENT_FILE}"
    echo ""
    echo "  Expected path: ${CONTENT_FILE}"
    rm -f temp_resume.tex
    exit 1
fi
cat "$CONTENT_FILE" >> temp_resume.tex

# Append the main resume content
cat resume.tex >> temp_resume.tex

# =============================================================================
# Compile with pdflatex
# =============================================================================

print_info "Running pdflatex..."
echo ""

# Run pdflatex (suppress most output, show only errors)
if pdflatex -interaction=nonstopmode -jobname="${OUTPUT_FILE%.pdf}" temp_resume.tex > /dev/null 2>&1; then
    print_success "Compilation successful!"
    echo ""
    print_success "Output file: ${BOLD}${OUTPUT_FILE}${NC}"
    warn_placeholders "$CONTENT_FILE" "$CONTENT_FILE"
    check_length "${OUTPUT_FILE%.pdf}"

    # Clean up auxiliary files
    clean_auxiliary_files "${OUTPUT_FILE%.pdf}"

    echo ""
    print_info "Done! Your resume is ready."
else
    print_error "Compilation failed!"
    echo ""
    print_warning "Check the log file for details:"
    echo "  ${OUTPUT_FILE%.pdf}.log"
    echo ""

    # Don't clean files on error so user can debug
    rm -f temp_resume.tex
    exit 1
fi

# Remove temporary file
rm -f temp_resume.tex

exit 0
