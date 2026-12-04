#!/usr/bin/env bash
set -uo pipefail

# C4: the agents' own sections still appear as each agent handed them back.
#
# The visual-review skill's page carries one section per voting agent —
# criteria-reviewer, stakes-reviewer, shape-reviewer — holding what that agent
# handed back, unsummarised and unreconciled.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# For one agent: exit 0 when the page template has a heading naming it whose
# section body says it holds what the agent handed back.
section_as_handed_back() { # agent
  python3 - "$SKILL" "$1" <<'PY'
import re, sys
text, agent = open(sys.argv[1]).read(), sys.argv[2]
m = re.search(r"^#+\s+Template\s*$.*?^```[a-z]*\n(.*?)^```", text, re.M | re.S)
if not m:
    sys.exit(1)
lines = m.group(1).split("\n")
for i, l in enumerate(lines):
    if re.match(r"^#+\s", l) and agent in l:
        body = []
        for b in lines[i + 1:]:
            if re.match(r"^#+\s", b) or b.strip() == "---":
                break
            body.append(b)
        sys.exit(0 if re.search(r"as (it was )?handed back", " ".join(body), re.I) else 1)
sys.exit(1)
PY
}

echo "==> the agents' own sections"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

for agent in criteria-reviewer stakes-reviewer shape-reviewer; do
  if section_as_handed_back "$agent"; then
    ok "the page has $agent's section, as it handed it back"
  else
    bad "the page has $agent's section, as it handed it back"
  fi
done

if tr '\n' ' ' < "$SKILL" | tr -s ' ' | grep -qiE "(do not|don't|never) summari[sz]e"; then
  ok "the skill still forbids summarising an agent's section"
else
  bad "the skill still forbids summarising an agent's section"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
