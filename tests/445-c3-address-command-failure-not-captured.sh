#!/usr/bin/env bash
set -uo pipefail

# C3: where the project's address command fails or gives no address, the PR
# still opens and says "Not captured — <why>" for each page that needed the
# server, naming the command, and the pass does not stop. The kit's prompts are
# what a pass writes its PR body from, so one of them must carry a
# "Not captured — " line for that case, speaking of the address command.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Every unit of every prompt file and script the kit ships — paragraphs, list
# items and table rows, each on one line, prefixed with its file.
kit_units() {
  python3 -c '
import glob, os, re, sys
root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, "plugins", "kit", "**", "*.md"), recursive=True)
               + glob.glob(os.path.join(root, "plugins", "kit", "scripts", "*.sh")))
for f in files:
    for para in re.split(r"\n\s*\n", open(f).read()):
        cur = []
        for line in para.splitlines():
            if re.match(r"\s*([-*|#]|\d+\.)\s", line) and cur:
                print(os.path.relpath(f, root) + ": " + " ".join(" ".join(cur).split())); cur = []
            cur.append(line)
        if cur:
            print(os.path.relpath(f, root) + ": " + " ".join(" ".join(cur).split()))
' "$ROOT"
}

echo "==> a Not captured line for an address command that fails or gives nothing"

not_captured="$(kit_units | grep -F 'Not captured — ')"
[ -n "$not_captured" ] && ok "the kit writes Not captured lines" \
  || bad "the kit writes Not captured lines"

# The quoted line itself, or what the unit says leads to it, must speak of the
# address or the command that computes it. "A capture command that fails" is not
# that command, so the lead must name the address.
for_address_command() {
  python3 -c '
import re, sys
for unit in sys.stdin:
    for m in re.finditer(r"Not captured — ", unit):
        said = re.split(r"[\"”]", unit[m.end():])[0]
        lead = unit[:m.start()]
        if re.search(r"\baddress\b|comput|\bcommand\b", said, re.I) \
           or re.search(r"\baddress\b|comput", lead, re.I):
            print(unit.strip())
            break
'
}

if hit="$(printf '%s\n' "$not_captured" | for_address_command)" && [ -n "$hit" ]; then
  ok "a Not captured line speaks of the command that gives the address"
else
  bad "a Not captured line speaks of the command that gives the address (none of the kit's \"Not captured — \" lines mentions an address, a computed one, or a command)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
