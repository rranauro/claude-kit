#!/usr/bin/env bash
set -uo pipefail

# C2: CLAUDE_CODE_SUBAGENT_MODEL_FORCE still overrides a phase's model, as it
# overrides every kit agent.
#
# With the force variable set to 1, Claude Code ignores every agent's `model`
# field and runs each subagent on CLAUDE_CODE_SUBAGENT_MODEL. So the phase stays
# under it so long as the kit documents that lever as reaching every agent and
# nothing exempts the phase from it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$ROOT/docs/commands.md"
AGENT="$ROOT/plugins/kit/agents/ticket-phase.md"
LOOP_DIR="$ROOT/plugins/kit/skills/ticket-loop"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> CLAUDE_CODE_SUBAGENT_MODEL_FORCE over a phase"

joined="$(tr '\n' ' ' < "$DOC" | tr -s ' ')"

if printf '%s' "$joined" | grep -qiE 'CLAUDE_CODE_SUBAGENT_MODEL_FORCE[^.]{0,200}(ignores|overrides|replaces|beats|outranks|wins over)[^.]{0,40}(every|all|each)[^.]{0,40}(agent|subagent)'; then
  ok "docs/commands.md says the force variable overrides every agent's model"
else
  bad "docs/commands.md says the force variable overrides every agent's model"
fi

exempt="$(python3 - "$DOC" "$AGENT" "$LOOP_DIR"/*.md <<'PY'
import re, sys
text = " ".join(" ".join(open(f).read().split()) for f in sys.argv[1:])
for s in re.split(r"(?<=[.;])\s+", text):
    if "CLAUDE_CODE_SUBAGENT_MODEL_FORCE" not in s or not re.search(r"ticket-phase|\bphase", s, re.I):
        continue
    if re.search(r"FORCE`?[^.;]{0,80}?\b(does not|doesn't|cannot|can't|never|will not|won't)\s+(override|reach|apply to|affect|touch)", s, re.I) \
       or re.search(r"\b(not|never)\s+(overridden|reached|affected)\s+by[^.;]{0,40}FORCE", s, re.I) \
       or re.search(r"\b(except|exempt|immune|outside the reach)\b", s, re.I):
        print(s)
PY
)"
if [ -z "$exempt" ]; then
  ok "nothing says the force variable leaves a phase alone"
else
  bad "nothing says the force variable leaves a phase alone (found: $exempt)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
