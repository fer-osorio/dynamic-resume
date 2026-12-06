"""Turn bats TAP output into GitHub Actions annotations: one ::error per
failing test (with its diagnostic lines) and one ::notice with the totals
and the names of all failing tests.
Usage: python3 tap_annotations.py results.tap
Exits 1 if the TAP stream has failures or no plan line (so a crashed run
is not reported as clean)."""
import re
import sys


def esc(s, prop=False):
    s = s.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    return s.replace(":", "%3A").replace(",", "%2C") if prop else s


def main(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    plan = next((l for l in lines if re.match(r"^1\.\.\d+", l)), None)
    passed = skipped = 0
    failures = []
    current = None
    for line in lines:
        m = re.match(r"^(ok|not ok) \d+ (.*)$", line)
        if m:
            current = None
            if m.group(1) == "not ok":
                current = [m.group(2), []]
                failures.append(current)
            elif "# skip" in m.group(2):
                skipped += 1
            else:
                passed += 1
        elif current is not None and line.startswith("#"):
            current[1].append(line[1:].strip())
    for name, diag in failures:
        body = "\n".join(diag[-40:]) or "(no diagnostics)"
        print(f"::error title={esc(name, prop=True)}::{esc(body)}")
    summary = f"{passed} passed, {len(failures)} failed, {skipped} skipped"
    if plan is None:
        summary += " (no TAP plan line: the run did not complete)"
    # GitHub shows at most 10 error annotations per step; the notice names
    # every failure so none is hidden.
    if failures:
        summary += "\nFailed:\n" + "\n".join(f"- {name}" for name, _ in failures)
    print(f"::notice title=bats::{esc(summary)}")
    return 1 if failures or plan is None else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
