#!/usr/bin/env bash
set -uo pipefail

# C3: the phase agent's description says which model it runs on, accurately.
#
# A phase runs on the orchestrating session's model whether or not the project
# sets CLAUDE_CODE_SUBAGENT_MODEL, and CLAUDE_CODE_SUBAGENT_MODEL_FORCE still
# overrides it. A description saying "the session's" is only true when
# something above the variable holds it there — the frontmatter's `inherit`, or
# the session's own model passed on the call — and a description saying it
# pins no model is false beside a frontmatter that names one.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AGENT="$ROOT/plugins/kit/agents/ticket-phase.md"
LOOP="$ROOT/plugins/kit/skills/ticket-loop/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The value of one key in the file's leading YAML frontmatter, unquoted.
frontmatter_value() { # file key
  awk -v key="$2" '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    NR > 1 {
      k = $0; sub(/:.*/, "", k)
      if (k == key) { v = $0; sub(/^[^:]*:[ \t]*/, "", v); gsub(/^["\047]|["\047][ \t]*$/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
    }
  ' "$1"
}

echo "==> kit:ticket-phase's description on its model"

desc="$(frontmatter_value "$AGENT" description)"
model="$(frontmatter_value "$AGENT" model | tr '[:upper:]' '[:lower:]')"
launch="$(awk 'BEGIN { RS = "" } /kit:ticket-phase/ && /Agent tool/ { gsub(/\n/, " "); print; exit }' "$LOOP")"

[ -n "$desc" ] && ok "it has a description" || bad "it has a description"

if printf '%s' "$desc" | grep -qiE "session's( own)? model|model of the (orchestrating |launching )?session|session's\b|main conversation's model"; then
  ok "the description says it runs on the session's model"
else
  bad "the description says it runs on the session's model (got: $desc)"
fi

if printf '%s' "$desc" | grep -qiE 'pins? (no|nothing)|no model (pin|of its own)|names no model'; then
  bad "the description does not say it pins no model (got: $desc)"
else
  ok "the description does not say it pins no model"
fi

if printf '%s' "$desc" | grep -oE 'CLAUDE_CODE_SUBAGENT_MODEL[A-Z_]*' | grep -qvx 'CLAUDE_CODE_SUBAGENT_MODEL_FORCE' \
   && ! printf '%s' "$desc" | grep -qiE 'whether or not|regardless|not CLAUDE_CODE_SUBAGENT_MODEL|ignor|even (when|if|with)'; then
  bad "the description does not hand its model to CLAUDE_CODE_SUBAGENT_MODEL (got: $desc)"
else
  ok "the description does not hand its model to CLAUDE_CODE_SUBAGENT_MODEL"
fi

if [ "$model" = "inherit" ] \
   || printf '%s' "$launch" | grep -qiE "pass(es|ing)?( it)? (this|the|its|the orchestrating) session's (own )?model|session's (own )?model on the (Agent )?call"; then
  ok "what the description says holds with CLAUDE_CODE_SUBAGENT_MODEL set (the session's model is chosen ahead of the variable)"
else
  bad "what the description says holds with CLAUDE_CODE_SUBAGENT_MODEL set (frontmatter model '${model:-<none>}' falls through to the variable, so 'the session's' is not accurate)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
