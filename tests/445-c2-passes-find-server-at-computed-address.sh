#!/usr/bin/env bash
set -uo pipefail

# C2: every pass that looks for the worktree's server — the attended boot, the
# unattended capture, the walkthrough — finds it at the address the project's
# command gives. Each of those passes either says so itself or runs
# kit:worktree-conventions *The worktree's server*, so that section, which says
# where a pass asks for the server, must name the address a command gives.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/worktree-conventions/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The units of a Markdown file, or of one section of it — paragraphs, list items
# and table rows, each on one line. With a heading prefix, from that heading to
# the next at its level or above; headings inside fenced code are not headings.
units() { # file [heading-prefix]
  python3 -c '
import re, sys
text = open(sys.argv[1]).read()
want = sys.argv[2] if len(sys.argv) > 2 else None
if want is not None:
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
    text = "\n".join(out)
for para in re.split(r"\n\s*\n", text):
    cur = []
    for line in para.splitlines():
        if re.match(r"\s*([-*|]|\d+\.)\s", line) and cur:
            print(" ".join(" ".join(cur).split())); cur = []
        cur.append(line)
    if cur:
        print(" ".join(" ".join(cur).split()))
' "$@"
}

# A unit that speaks of an address, of a command, and of the command producing it.
says_computed_address() {
  grep -iE '\burls?\b|\baddress\b' | grep -iE '\bcommand|\brecipe|\bscript' \
    | grep -iE 'comput|\bprint|\boutput|stdout|standard output|\bgives\b|\bgiven by\b|\bemit|\breturns?\b|\becho'
}

echo "==> where a pass looks for the worktree's server"

section="$(units "$SKILL" "The worktree's server")"
[ -n "$section" ] && ok "kit:worktree-conventions has The worktree's server" \
  || bad "kit:worktree-conventions has The worktree's server"

if hit="$(printf '%s\n' "$section" | says_computed_address)" && [ -n "$hit" ]; then
  ok "The worktree's server finds the server at the address the project's command gives"
else
  bad "The worktree's server finds the server at the address the project's command gives (no paragraph or list item in it speaks of an address a command computes or prints)"
fi

# Each pass reaches that address either through the section above or by saying
# so itself.
for pass in \
  "attended boot|$ROOT/plugins/kit/skills/start-ticket/SKILL.md" \
  "unattended capture|$ROOT/plugins/kit/skills/visual-pr/SKILL.md" \
  "walkthrough|$ROOT/plugins/kit/commands/walkthrough.md"
do
  name="${pass%%|*}" file="${pass#*|}"
  all="$(units "$file")"
  if printf '%s\n' "$all" | grep -q "The worktree's server"; then
    ok "the $name runs The worktree's server"
  elif printf '%s\n' "$all" | says_computed_address | grep -qiE 'comput'; then
    ok "the $name says itself where the computed address comes from"
  else
    bad "the $name neither runs The worktree's server nor says where a computed address comes from"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
