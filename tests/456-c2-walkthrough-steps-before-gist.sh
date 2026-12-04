#!/usr/bin/env bash
set -uo pipefail

# C2: on a review that proposes walkthrough steps, the reviewer meets them
# before the Gist and the rest of the non-voting context.
#
# The page a review writes is the visual-review skill's Template. Wherever the
# walkthrough steps sit in it — under their own heading, as a numbered list, or
# as a column of the votes table — the first of them must come above the
# non-voting context and its Gist.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Line indexes within the skill's page template, as "walk gist nonvoting",
# each -1 when absent.
positions() {
  python3 - "$SKILL" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(r"^#+\s+Template\s*$.*?^```[a-z]*\n(.*?)^```", text, re.M | re.S)
if not m:
    print("-1 -1 -1"); sys.exit()
lines = m.group(1).split("\n")
def first(pred):
    return next((i for i, l in enumerate(lines) if pred(l)), -1)
walk_marks = [
    first(lambda l: re.match(r"^#+\s.*walkthrough", l, re.I)),
    first(lambda l: re.match(r"^\s*\d+\.\s", l)),
    first(lambda l: l.lstrip().startswith("|") and re.search(r"walkthrough|\bsteps?\b", l, re.I)),
]
found = [i for i in walk_marks if i >= 0]
walk = min(found) if found else -1
gist = first(lambda l: re.match(r"^#+\s+Gist\b", l, re.I))
nonvoting = first(lambda l: re.search(r"non-voting context", l, re.I))
print(walk, gist, nonvoting)
PY
}

echo "==> where a review's walkthrough steps sit"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

read -r walk gist nonvoting <<<"$(positions)"

[ "$walk" -ge 0 ] && ok "the page template has walkthrough steps" \
  || bad "the page template has walkthrough steps"
[ "$gist" -ge 0 ] && ok "the page template has a Gist" \
  || bad "the page template has a Gist"

if [ "$walk" -ge 0 ] && [ "$gist" -ge 0 ] && [ "$walk" -lt "$gist" ]; then
  ok "the walkthrough steps come before the Gist"
else
  bad "the walkthrough steps come before the Gist (first step at template line $walk, Gist at $gist)"
fi

if [ "$nonvoting" -lt 0 ] || { [ "$walk" -ge 0 ] && [ "$walk" -lt "$nonvoting" ]; }; then
  ok "the walkthrough steps come before the rest of the non-voting context"
else
  bad "the walkthrough steps come before the rest of the non-voting context (first step at template line $walk, non-voting context opens at $nonvoting)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
