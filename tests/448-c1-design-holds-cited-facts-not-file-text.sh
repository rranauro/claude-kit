#!/usr/bin/env bash
set -uo pipefail

# C1: after grounding, a design session holds each fact grounding established,
# cited `file:line`, and not the text of the files read to establish it.
#
# The design command's grounding step is where the session would otherwise
# read the files itself. For the session to end grounding holding facts rather
# than file text, that step hands its discovery to an agent the kit ships —
# one that runs isolated and hands back the facts it established, each cited
# `file:line`, without the text it read to establish them.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESIGN="$ROOT/plugins/kit/commands/design.md"
AGENTS="$ROOT/plugins/kit/agents"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The design command's grounding section, joined onto one line: from a heading
# naming grounding to the next heading of the same or a higher level. The whole
# file when no heading names it.
ground_section() {
  python3 - "$DESIGN" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
lines = text.split("\n")
start = None
for i, l in enumerate(lines):
    m = re.match(r"^(#{1,6})\s+.*\bground", l, re.I)
    if m:
        start, level = i, len(m.group(1))
        break
if start is None:
    print(" ".join(text.split())); sys.exit()
out = [lines[start]]
for l in lines[start + 1:]:
    m = re.match(r"^(#{1,6})\s", l)
    if m and len(m.group(1)) <= level:
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
}

# The kit agents a piece of text names, one per line, that ship as a file.
shipped_agents_named() { # text
  printf '%s' "$1" | grep -oE 'kit:[a-z0-9-]+' | sed 's/^kit://' | sort -u | while read -r n; do
    [ -f "$AGENTS/$n.md" ] && echo "$n"
  done
}

# An agent file's body (after the frontmatter) and description, on one line.
agent_text() { # name
  tr '\n' ' ' < "$AGENTS/$1.md" | tr -s ' '
}

echo "==> what the design session holds after grounding"

[ -f "$DESIGN" ] && ok "plugins/kit/commands/design.md exists" \
  || bad "plugins/kit/commands/design.md exists"

ground="$(ground_section)"
agents="$(shipped_agents_named "$ground")"

if [ -n "$agents" ]; then
  ok "the grounding step hands its discovery to an agent the kit ships (kit:$(echo $agents | sed 's/ /, kit:/g'))"
else
  bad "the grounding step hands its discovery to an agent the kit ships (its section names no kit:<agent> with a file under plugins/kit/agents/ — so the session reads the files itself and holds their text)"
fi

combined="$ground"
for a in $agents; do combined="$combined $(agent_text "$a")"; done

if printf '%s' "$combined" | grep -qiE 'fact' && printf '%s' "$combined" | grep -q 'file:line'; then
  if [ -n "$agents" ]; then
    ok "what grounding hands back is the facts it established, each cited file:line"
  else
    bad "what grounding hands back is the facts it established, each cited file:line (no grounding agent to hand them back)"
  fi
else
  bad "what grounding hands back is the facts it established, each cited file:line (neither the grounding step nor its agent says so)"
fi

if printf '%s' "$combined" | grep -qiE "(\bnot\b|\bnever\b|\bno\b|without|rather than|instead of|leaves? out|keeps? out)[^.]{0,80}\b(text|contents?|excerpts?|quot(e|es|ed|ing)|dumps?|bod(y|ies)|source)\b"; then
  if [ -n "$agents" ]; then
    ok "the text of the files read to establish them does not come back to the session"
  else
    bad "the text of the files read to establish them does not come back to the session (no grounding agent keeps it out)"
  fi
else
  bad "the text of the files read to establish them does not come back to the session (neither the grounding step nor its agent says the file text stays out)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
