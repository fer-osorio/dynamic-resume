#!/usr/bin/env bats
# Tier 0: checks that read the repository without running the drivers.

load helpers

macro_names() {
    grep -o 'newcommand{\\[A-Za-z]*}' "$1" | sort
}

@test "drivers have valid bash syntax" {
    bash -n "$DR_REPO/compile-resume.sh"
    bash -n "$DR_REPO/compile-cover-letter.sh"
}

@test "resume content files define the same macros (en = es)" {
    diff <(macro_names "$DR_REPO/content/en.tex") <(macro_names "$DR_REPO/content/es.tex")
}

@test "cover-letter content files define the same macros (en-cover = es-cover)" {
    diff <(macro_names "$DR_REPO/content/en-cover.tex") <(macro_names "$DR_REPO/content/es-cover.tex")
}

# Résumé projects are stored twice: the driver's table and the \project*
# macros in resume.tex (design 17 §D2).
@test "resume driver's project table matches the \\project* macros" {
    local driver="$DR_REPO/compile-resume.sh"
    local ids arms table macros
    ids=$(sed -n 's/^PROJECT_IDS=(\(.*\))$/\1/p' "$driver" | tr ' ' '\n' | sort)
    arms=$(sed -n '/^project_macro()/,/^}/s/^ *\([a-z-]*\)) .*/\1/p' "$driver" | sort)
    table=$(sed -n '/^project_macro()/,/^}/s/.*echo \(project[A-Za-z]*\).*/\1/p' "$driver" | sort)
    macros=$(grep -o '^\\newcommand{\\project[A-Z][A-Za-z]*}' "$DR_REPO/resume.tex" \
        | sed 's/.*{\\\(.*\)}/\1/' | sort)
    [ -n "$ids" ] && [ -n "$table" ]
    diff <(echo "$ids") <(echo "$arms")
    diff <(echo "$table") <(echo "$macros")
}

@test "every tracked JSON file parses" {
    cd "$DR_REPO"
    git ls-files -z '*.json' | xargs -0 -n1 python3 -c 'import json, sys; json.load(open(sys.argv[1]))'
}

@test "every catalogue project has id, name, url and all five roles" {
    python3 - "$DR_REPO/projects/project-definitions.json" <<'EOF'
import json, sys
roles = {"crypto", "security", "software", "applied", "general"}
bad = []
for p in json.load(open(sys.argv[1]))["projects"]:
    for key in ("id", "name", "url"):
        if not p.get(key):
            bad.append(f"{p.get('id', '?')}: missing {key}")
    for key in ("relevance", "descriptions"):
        missing = roles - set(p.get(key, {}))
        if missing:
            bad.append(f"{p.get('id', '?')}: {key} missing {sorted(missing)}")
print("\n".join(bad))
sys.exit(1 if bad else 0)
EOF
}

@test "schema.json project-ID enums match the catalogue" {
    python3 - "$DR_REPO/configs/schema.json" "$DR_REPO/projects/project-definitions.json" <<'EOF'
import json, sys
schema = json.load(open(sys.argv[1]))
ids = {p["id"] for p in json.load(open(sys.argv[2]))["projects"]}
bad = False
for field in ("add", "remove"):
    enum = set(schema["properties"]["projects"]["properties"][field]["items"]["enum"])
    if enum != ids:
        print(f"{field}: schema-only {sorted(enum - ids)}, catalogue-only {sorted(ids - enum)}")
        bad = True
sys.exit(1 if bad else 0)
EOF
}

@test "drivers are executable in git" {
    run git -C "$DR_REPO" ls-files -s compile-resume.sh compile-cover-letter.sh
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    for line in "${lines[@]}"; do
        [[ "$line" == 100755* ]] || { echo "not executable: $line"; return 1; }
    done
}

@test "relative Markdown links and anchors resolve" {
    cd "$DR_REPO"
    local files=()
    while IFS= read -r -d '' f; do files+=("$f"); done < <(git ls-files -z '*.md')
    python3 "$TESTS_DIR/lib/check_anchors.py" "$DR_REPO" "${files[@]}"
}
