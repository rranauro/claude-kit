#!/usr/bin/env bash
set -uo pipefail

# C3: a design session holds what grounding established, cited `file:line`,
# and not the text of the files read — attended and unattended alike.
#
# So the design command's grounding step hands its discovery to the agent the
# kit ships in both modes: the step names that agent with no condition on the
# mode, and the command's unattended mode neither exempts grounding from it nor
# has the session read the code itself.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESIGN="$ROOT/plugins/kit/commands/design.md"
AGENTS="$ROOT/plugins/kit/agents"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# A section of the design command, joined onto one line: from the first heading
# matching the pattern to the next heading of the same or a higher level.
section() { # heading-regex
  python3 - "$DESIGN" "$1" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
start = None
for i, l in enumerate(lines):
    m = re.match(r"^(#{1,6})\s+.*(" + sys.argv[2] + ")", l, re.I)
    if m:
        start, level = i, len(m.group(1))
        break
if start is None:
    sys.exit()
out = [lines[start]]
for l in lines[start + 1:]:
    m = re.match(r"^(#{1,6})\s", l)
    if m and len(m.group(1)) <= level:
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
}

echo "==> grounding in either mode"

ground="$(section '\bground')"
unattended="$(section 'unattended mode')"

[ -n "$ground" ] && ok "the design command has a grounding step" \
  || bad "the design command has a grounding step"
[ -n "$unattended" ] && ok "the design command has its unattended mode" \
  || bad "the design command has its unattended mode"

agents="$(printf '%s' "$ground" | grep -oE 'kit:[a-z0-9-]+' | sed 's/^kit://' | sort -u | while read -r n; do
  [ -f "$AGENTS/$n.md" ] && echo "$n"; done)"

if [ -z "$agents" ]; then
  bad "grounding hands its discovery to an agent the kit ships in both modes (the grounding step names no kit:<agent> with a file under plugins/kit/agents/, attended or unattended)"
else
  # Sentences of the grounding step that name its agent must not confine it to
  # one mode.
  limited=""
  for a in $agents; do
    limited="$limited$(printf '%s' "$ground" | python3 -c '
import re, sys
a = sys.argv[1]
text = sys.stdin.read()
for s in re.split(r"(?<=[.;])\s+", text):
    if "kit:" + a in s and re.search(r"\b(only|unless|except|when|if)\b[^.]{0,40}\b(un)?attended\b|\b(un)?attended\b[^.]{0,20}\bonly\b", s, re.I):
        print(s)
' "$a")"
  done
  if [ -z "$limited" ]; then
    ok "grounding hands its discovery to an agent the kit ships, with no condition on the mode"
  else
    bad "grounding hands its discovery to an agent the kit ships, with no condition on the mode (found: $limited)"
  fi
fi

# Unattended mode must not take grounding back into the session.
if printf '%s' "$unattended" | python3 -c '
import re, sys
text = sys.stdin.read()
for s in re.split(r"(?<=[.;])\s+", text):
    if re.search(r"(step 1|\bground)", s, re.I) and re.search(r"\b(skip|instead|inline|yourself|directly|itself|without (the|its) agent|not launch|no agent)\b", s, re.I):
        print(s); sys.exit(1)
'; then
  ok "unattended mode does not exempt grounding or have the session read the code itself"
else
  bad "unattended mode does not exempt grounding or have the session read the code itself"
fi

if printf '%s' "$unattended" | grep -qiE 'every step[^.]{0,40}(still )?runs?'; then
  ok "unattended mode still runs every step, grounding among them"
else
  bad "unattended mode still runs every step, grounding among them"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
