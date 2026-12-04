#!/usr/bin/env bash
set -uo pipefail

# C1: a project whose worktree address is computed by a command of its own can
# declare that in `## Worktrees`. The kit reads `## Worktrees` through
# kit:worktree-conventions Step 1, which lists what each declared line means;
# a declaration the kit acts on is one that list describes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/worktree-conventions/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The units of one section of a Markdown file — paragraphs, list items and table
# rows, each on one line — from the heading starting with $2 to the next heading
# at its level or above. Headings inside fenced code are not headings.
section_units() { # file heading-prefix
  python3 -c '
import re, sys
text, want = open(sys.argv[1]).read(), sys.argv[2]
out, level, fence = [], None, False
for line in text.splitlines():
    if line.lstrip().startswith("```"):
        fence = not fence
    m = None if fence else re.match(r"(#+) (.*)", line)
    if m and level is not None and len(m.group(1)) <= level:
        break
    if m and level is None and m.group(2).startswith(want):
        level = len(m.group(1))
    if level is not None:
        out.append(line)
for para in re.split(r"\n\s*\n", "\n".join(out)):
    cur = []
    for line in para.splitlines():
        if re.match(r"\s*([-*|]|\d+\.)\s", line) and cur:
            print(" ".join(" ".join(cur).split())); cur = []
        cur.append(line)
    if cur:
        print(" ".join(" ".join(cur).split()))
' "$1" "$2"
}

# A unit that speaks of an address, of a command, and of the command producing it.
says_computed_address() {
  grep -iE '\burls?\b|\baddress\b' | grep -iE '\bcommand|\brecipe|\bscript' \
    | grep -iE 'comput|\bprint|\boutput|stdout|standard output|\bgives\b|\bgiven by\b|\bemit|\breturns?\b|\becho'
}

echo "==> the kit's reading of ## Worktrees"

units="$(section_units "$SKILL" "Step 1")"
[ -n "$units" ] && ok "kit:worktree-conventions has a Step 1" \
  || bad "kit:worktree-conventions has a Step 1"

if hit="$(printf '%s\n' "$units" | says_computed_address)" && [ -n "$hit" ]; then
  ok "Step 1 describes a ## Worktrees declaration whose address a project's command gives"
else
  bad "Step 1 describes a ## Worktrees declaration whose address a project's command gives (no paragraph or list item there speaks of an address a command computes or prints)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
