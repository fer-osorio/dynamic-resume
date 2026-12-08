#!/usr/bin/env bats
# Tier 1: cover-letter project selection (docs/designs/8-known-issues-fixes.md
# §D1). Role --crypto ranks: ntru 10, aes 9, thesis 8, pixel-lab 7,
# security-portfolio 5.

load helpers

setup() {
    make_sandbox
    use_stub
}

@test "auto: ntru then top-ranked" {
    run preview_cover --crypto --json "$FIXTURES/auto.json"
    [ "$status" -eq 0 ]
    [ "$(selected_ids)" = "ntru,aes,thesis" ]
}

@test "auto + --add-project: explicit pick precedes auto fill" {
    run preview_cover --crypto --json "$FIXTURES/auto.json" --add-project security-portfolio
    [ "$status" -eq 0 ]
    [ "$(selected_ids)" = "ntru,security-portfolio,aes" ]
    [[ "$output" != *"skipping"* ]]
}

@test "auto + JSON add: rejected, suggests hybrid" {
    run preview_cover --crypto --json "$FIXTURES/auto-add.json"
    [ "$status" -eq 1 ]
    [[ "$output" == *"projects.add is not used in mode 'auto'"* ]]
}

@test "hybrid: add placed, removed project replaced by next-ranked" {
    run preview_cover --crypto --json "$FIXTURES/hybrid-add-remove.json"
    [ "$status" -eq 0 ]
    [ "$(selected_ids)" = "ntru,security-portfolio,thesis" ]
}

@test "manual: explicit picks only" {
    run preview_cover --crypto --json "$FIXTURES/manual-one.json"
    [ "$status" -eq 0 ]
    [ "$(selected_ids)" = "ntru,thesis" ]
}

@test "more than 3 explicit picks: rejected, names the extra" {
    run preview_cover --crypto --json "$FIXTURES/manual-three.json"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Too many projects requested: 4"* ]]
    [[ "$output" == *"Over the limit: pixel-lab"* ]]
}

@test "same ID added and removed: rejected" {
    run preview_cover --crypto --json "$FIXTURES/auto.json" --add-project aes --remove-project aes
    [ "$status" -eq 1 ]
    [[ "$output" == *"Project 'aes' is both added and removed"* ]]
}

@test "unknown ID in JSON add: rejected with catalogue IDs" {
    run preview_cover --crypto --json "$FIXTURES/hybrid-bogus.json"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Invalid project ID: 'bogus'"* ]]
    [[ "$output" == *"Valid IDs: ntru | aes | pixel-lab | thesis | security-portfolio | claude-sandbox | ops-automation"* ]]
}

@test "everything removed: rejected" {
    run preview_cover --crypto --json "$FIXTURES/remove-all.json"
    [ "$status" -eq 1 ]
    [[ "$output" == *"No projects selected"* ]]
}

@test "every example config previews for every cover role" {
    local cfg role failed=()
    for cfg in "$SANDBOX"/configs/examples/*.json; do
        for role in "${ROLES_COVER[@]}"; do
            run preview_cover "$role" --json "$cfg"
            local n
            n=$(selected_ids | tr ',' '\n' | grep -c .)
            if [ "$status" -ne 0 ] || [ "$n" -lt 1 ] || [ "$n" -gt 3 ]; then
                failed+=("$(basename "$cfg") $role (status $status, $n projects)")
            fi
        done
    done
    [ ${#failed[@]} -eq 0 ] || { printf '%s\n' "${failed[@]}"; return 1; }
}
