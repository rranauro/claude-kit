#!/usr/bin/env bash
set -uo pipefail

# C2: every claim a stored plan or a question to the person rests on still
# cites its `file:line`, as today.
#
# Today the design command tells the session to cite `file:line` for what it
# verified, and the grilling pass it runs before storing the plan writes each
# assertion put to the person with its evidence — a `file:line` among it. Both
# must still say so once grounding's discovery happens elsewhere.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESIGN="$ROOT/plugins/kit/commands/design.md"
GRILL="$ROOT/plugins/kit/skills/grilling/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> claims a design rests on cite file:line"

[ -f "$DESIGN" ] && ok "plugins/kit/commands/design.md exists" \
  || bad "plugins/kit/commands/design.md exists"

if tr '\n' ' ' < "$DESIGN" | tr -s ' ' | grep -qiE 'cit(e|es|ed|ing)[^.]{0,80}file:line'; then
  ok "the design command still has what it establishes cited file:line"
else
  bad "the design command still has what it establishes cited file:line"
fi

grep -q 'kit:grilling' "$DESIGN" && ok "the design command still puts its direction to kit:grilling" \
  || bad "the design command still puts its direction to kit:grilling"

# The assertion template a grilling pass puts to the person carries its
# evidence, and file:line is named as that evidence.
if python3 - "$GRILL" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
blocks = re.findall(r"```[^\n]*\n(.*?)```", text, re.S)
sys.exit(0 if any("file:line" in b and re.search(r"evidence", b, re.I) for b in blocks) else 1)
PY
then
  ok "each assertion grilling puts to the person still carries its file:line evidence"
else
  bad "each assertion grilling puts to the person still carries its file:line evidence"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
