"""Check relative Markdown links: the target file exists and any #fragment
matches a heading slug in it (GitHub's slug rules). Usage:
    python3 check_anchors.py <repo-root> <file.md>...
Prints one line per broken link; exits 1 if any."""
import os
import re
import sys

LINK = re.compile(r"\]\(([^)\s]+)\)")
FENCE = re.compile(r"^\s*(```|~~~)")


def slugs(path):
    seen, result, in_fence = {}, set(), False
    with open(path, encoding="utf-8") as f:
        for line in f:
            if FENCE.match(line):
                in_fence = not in_fence
                continue
            m = None if in_fence else re.match(r"#{1,6} (.*)", line)
            if not m:
                continue
            slug = re.sub(r"[^\w\- ]", "", m.group(1).strip().lower()).replace(" ", "-")
            n = seen.get(slug, 0)
            seen[slug] = n + 1
            result.add(slug if n == 0 else f"{slug}-{n}")
    return result


def links(path):
    in_fence = False
    with open(path, encoding="utf-8") as f:
        for line in f:
            if FENCE.match(line):
                in_fence = not in_fence
            elif not in_fence:
                yield from LINK.findall(line)


def main(root, files):
    broken = 0
    for md in files:
        for target in links(os.path.join(root, md)):
            if re.match(r"[a-z]+:", target):  # http:, https:, mailto:
                continue
            file_part, _, frag = target.partition("#")
            dest = os.path.normpath(os.path.join(root, os.path.dirname(md), file_part)) if file_part \
                else os.path.join(root, md)
            if not os.path.exists(dest):
                print(f"{md}: missing file {target}")
                broken += 1
            elif frag and dest.endswith(".md") and frag not in slugs(dest):
                print(f"{md}: missing anchor {target}")
                broken += 1
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
