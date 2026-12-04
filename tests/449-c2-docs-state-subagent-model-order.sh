#!/usr/bin/env bash
set -uo pipefail

# C2: docs/commands.md states the order in which a subagent's model is chosen
# as the current Claude Code docs give it, and its rule about who names a model
# still holds under that order.
#
# The Claude Code subagent docs give the order as: the model passed on the
# invocation itself, then the model field in the subagent's definition (its
# frontmatter), then the CLAUDE_CODE_SUBAGENT_MODEL environment variable, then
# the model of the conversation (or subagent) that started it. So the
# environment's setting does not beat a pinned frontmatter; only a model
# passed on the call does — which is why a launcher passes none.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$ROOT/docs/commands.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> docs/commands.md on how a subagent's model is chosen"

[ -f "$DOC" ] && ok "docs/commands.md exists" || bad "docs/commands.md exists"

# Some section names all four sources, in the documented order, each within a
# short reach of the one before it.
if python3 - "$DOC" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
sections = re.split(r"(?m)^#{1,6} ", text)
call    = r"(?:per-invocation|Agent(?: tool)? call|\bthe call\b|\bmodel parameter\b|\bparameter\b|\bpassed (?:for|to|on|in)\b)"
fm      = r"(?:frontmatter|`model:?`|\bmodel:? field|\bdefinition\b|\bits own file\b|\bpin(?:ned|s)?\b)"
env     = r"(?:CLAUDE_CODE_SUBAGENT_MODEL|\benvironment\b|\benv(?:ironment)? var|subagent-model)"
session = r"(?:main conversation|\bsession(?:'s)?\b|conversation's model|\bparent\b|\bspawn|\binherit|\blauncher's\b|\bcaller's\b|\bits caller\b|\bcurrent model\b|that (?:started|launched|starts|launches) it)"
gap = r"[\s\S]{0,500}?"
order = re.compile(call + gap + fm + gap + env + gap + session, re.I)
sys.exit(0 if any(order.search(" ".join(s.split())) for s in sections) else 1)
PY
then
  ok "it states the order: model on the call, then frontmatter, then the environment variable, then the launching conversation's model"
else
  bad "it states the order: model on the call, then frontmatter, then the environment variable, then the launching conversation's model (no section names those four in that order)"
fi

# The rule about who names a model must not rest on the environment's setting
# beating a pin — under the documented order it does not.
claims="$(python3 - "$DOC" <<'PY'
import re, sys
text = " ".join(open(sys.argv[1]).read().split())
env  = r"(?:CLAUDE_CODE_SUBAGENT_MODEL|\benvironment\b|\benv(?:ironment)? var|subagent-model)"
beat = r"(?:wins? over|overrides|beats?|takes? precedence over|outranks?|replaces?)"
fm   = r"(?:frontmatter|`model:?`|\bmodel:? field|\bdefinition\b|\bpin(?:ned|s)?\b)"
for sentence in re.split(r"(?<=[.;:])\s+", text):
    if re.search(env + r"[^.]{0,80}?" + beat + r"[^.]{0,40}?" + fm, sentence, re.I):
        print(sentence)
PY
)"
if [ -z "$claims" ]; then
  ok "it does not say the environment's subagent model wins over a subagent's frontmatter"
else
  bad "it does not say the environment's subagent model wins over a subagent's frontmatter (found: $claims)"
fi

# The rule itself: a prompt that launches a pinned subagent passes no model.
if tr '\n' ' ' < "$DOC" | tr -s ' ' | grep -qiE 'pass(es)? no model|launch(es)? it with none|names? no model|passes none|without (passing )?a model'; then
  ok "it still says a launcher of a pinned subagent passes no model"
else
  bad "it still says a launcher of a pinned subagent passes no model"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
