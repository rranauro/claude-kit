#!/usr/bin/env bash
set -uo pipefail

# C1: a phase runs on the orchestrating session's model whether or not the
# project sets CLAUDE_CODE_SUBAGENT_MODEL.
#
# Claude Code runs a subagent on the first of these that names a model: a model
# passed on the Agent call, the `model` in the agent's frontmatter, the
# CLAUDE_CODE_SUBAGENT_MODEL environment variable, the launching session's
# model. A frontmatter that names no model therefore falls through to the
# variable whenever a project sets it. Only a source above the variable that
# resolves to the session's model holds a phase there: the frontmatter value
# `inherit`, which Claude Code documents as "the main conversation's model", or
# the launcher putting the session's own model on the call.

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

# The paragraph of the loop that tells it how to launch a phase agent, joined
# onto one line.
launch_paragraph() {
  awk 'BEGIN { RS = "" } /kit:ticket-phase/ && /Agent tool/ { gsub(/\n/, " "); print; exit }' "$LOOP"
}

echo "==> the model a kit:ticket-phase agent runs on"

[ -f "$AGENT" ] && ok "plugins/kit/agents/ticket-phase.md exists" \
  || bad "plugins/kit/agents/ticket-phase.md exists"

model="$(frontmatter_value "$AGENT" model)"
model_lc="$(printf '%s' "$model" | tr '[:upper:]' '[:lower:]')"
launch="$(launch_paragraph)"

if [ "$model_lc" = "inherit" ]; then
  ok "its frontmatter resolves to the session's model ahead of CLAUDE_CODE_SUBAGENT_MODEL (model: inherit)"
elif [ -z "$model" ] && printf '%s' "$launch" | grep -qiE "pass(es|ing)?( it)? (this|the|its|the orchestrating) session's (own )?model|session's (own )?model on the (Agent )?call"; then
  ok "the loop puts the session's own model on the Agent call, ahead of CLAUDE_CODE_SUBAGENT_MODEL"
else
  bad "a phase runs on the session's model even with CLAUDE_CODE_SUBAGENT_MODEL set (frontmatter model is '${model:-<none>}', and the loop's launch puts no session model on the call — so the variable decides whenever a project sets it)"
fi

if [ -n "$model" ] && [ "$model_lc" != "inherit" ]; then
  bad "its frontmatter does not pin a fixed model in place of the session's (got '$model')"
else
  ok "its frontmatter does not pin a fixed model in place of the session's"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
