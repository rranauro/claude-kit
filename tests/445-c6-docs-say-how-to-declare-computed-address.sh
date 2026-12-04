#!/usr/bin/env bash
set -uo pipefail

# C6: a person reading the kit's documentation for `## Worktrees` can tell how
# to declare a computed address — one a command of the project's own gives.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The units of every page of the kit's documentation that speaks of
# `## Worktrees` — paragraphs, list items and table rows, each on one line,
# prefixed with its file.
worktrees_doc_units() {
  python3 -c '
import glob, os, re, sys
root = sys.argv[1]
for f in sorted(glob.glob(os.path.join(root, "docs", "*.md")) + [os.path.join(root, "README.md")]):
    text = open(f).read()
    if "## Worktrees" not in text:
        continue
    for para in re.split(r"\n\s*\n", text):
        cur = []
        for line in para.splitlines():
            if re.match(r"\s*([-*|]|\d+\.)\s", line) and cur:
                print(os.path.relpath(f, root) + ": " + " ".join(" ".join(cur).split())); cur = []
            cur.append(line)
        if cur:
            print(os.path.relpath(f, root) + ": " + " ".join(" ".join(cur).split()))
' "$ROOT"
}

echo "==> the kit's documentation for ## Worktrees"

units="$(worktrees_doc_units)"
[ -n "$units" ] && ok "a page of the documentation speaks of ## Worktrees" \
  || bad "a page of the documentation speaks of ## Worktrees"

if printf '%s\n' "$units" | grep -iE '\burls?\b|\baddress\b' | grep -iE '\bcommand|\brecipe|\bscript' \
     | grep -qiE 'comput|\bprint|\boutput|stdout|standard output|\bgives\b|\bgiven by\b|\bemit|\breturns?\b|\becho'; then
  ok "it says how to declare an address a project's command gives"
else
  bad "it says how to declare an address a project's command gives (no paragraph, list item or table row on a ## Worktrees page speaks of an address a command computes or prints)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
