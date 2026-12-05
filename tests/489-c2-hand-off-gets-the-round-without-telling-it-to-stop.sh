#!/usr/bin/env bash
set -uo pipefail

# C2: hand-off receives from the review round everything it acts on today —
# what was fixed and pushed, holds written or not written, parks — without
# having to instruct the round to stop before readiness and arming.
#
# The change is that the hand-off phase no longer tells the round whose round
# it is so that the round stops short of marking the PR ready and arming
# auto-merge. The rest are guards: readiness and arming stay hand-off's own
# acts, and what the round leaves behind is still acted on — a pushed head is
# judged, a hold the round could not write keeps the PR in draft, a written
# hold is read from the label, and where the round runs outside the phase's
# own context, a park in it still reaches the phase.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
HANDOFF="$K/skills/ticket-loop/hand-off.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

units() { # file -> one unit (paragraph or list item) per line
  python3 - "$1" <<'PY'
import os, re, sys
p = sys.argv[1]
if os.path.isfile(p):
    for para in re.split(r"\n\s*\n", open(p).read()):
        for u in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para):
            print(" ".join(u.split()))
PY
}

if [ -f "$HANDOFF" ]; then
  ok "plugins/kit/skills/ticket-loop/hand-off.md exists"
else
  bad "plugins/kit/skills/ticket-loop/hand-off.md exists"
fi

H="$(units "$HANDOFF")"

echo "==> hand-off does not instruct the round to stop before readiness and arming"

found="$(printf '%s\n' "$H" | grep -iE "round is \`?/?kit:ship-ticket\`?['’]s|stops? at (its )?Step 8|\bTell it\b[^.]*\b(stop|ship-ticket|ready|readiness|arm)|\bstops?\b (here |short )?(before|ahead of) [^.]*\b(ready|readiness|arm)" )"
report "$found" "hand-off tells the round neither whose round it is nor to stop before readiness and arming"

echo "==> readiness and arming are still hand-off's own"

# has <pattern>... : some unit of hand-off matches every pattern (grep -iE).
has() {
  local rest="$H" pat
  for pat in "$@"; do
    rest="$(grep -iE -- "$pat" <<<"$rest")"
  done
  [ -n "$rest" ]
}

if has 'gh pr ready'; then
  ok "hand-off marks the PR ready itself"
else
  bad "hand-off marks the PR ready itself"
fi

if has 'gh pr merge' '--auto'; then
  ok "hand-off arms auto-merge itself"
else
  bad "hand-off arms auto-merge itself"
fi

echo "==> what the round leaves behind is still acted on"

if has '\bround\b' '\b(push(ed|es)?|added|moved)\b'; then
  ok "hand-off judges what the round fixed and pushed"
else
  bad "hand-off judges what the round fixed and pushed"
fi

if has '\bhold\b' '\bdraft\b' "could not|couldn['’]t|not written|not in place|refused|failed|did not land"; then
  ok "a hold the round could not write keeps the PR in draft"
else
  bad "a hold the round could not write keeps the PR in draft"
fi

if has 'kit-hold' '\b(arm|armed|arming|label)\b'; then
  ok "a hold the round wrote is read from the kit-hold label before arming"
else
  bad "a hold the round wrote is read from the kit-hold label before arming"
fi

# Run inline, a park inside the round is the phase's own park, which
# kit:ticket-phase hands back as `parked`. Run in an agent — one hand-off
# launches naming review-copilot, or a kit agent whose own file runs it —
# nothing reaches the phase unless hand-off says what it does with the
# round's park.
round_agents="$(python3 - "$K" "$HANDOFF" <<'PY2'
import os, re, sys
k, handoff = sys.argv[1], sys.argv[2]
text = open(handoff).read() if os.path.isfile(handoff) else ""
for name in sorted(set(re.findall(r"`/?kit:([\w-]+)", text))):
    p = f"{k}/agents/{name}.md"
    if os.path.isfile(p) and "review-copilot" in open(p).read():
        print(name)
PY2
)"
isolated="$(grep -iE 'Agent tool|\bsubagent\b' <<<"$H" | grep -iE 'review-copilot')"
if [ -z "$isolated" ] && [ -z "$round_agents" ]; then
  ok "the round runs in the phase's own context, so a park in it is the phase's park"
else
  names="review-copilot|review round|\bthe round\b"
  for a in $round_agents; do names="$names|kit:$a"; done
  if has '\bpark(s|ed)?\b' "$names"; then
    ok "the round runs in an agent, and hand-off acts on a park the round hands back"
  else
    bad "the round runs in an agent, and hand-off acts on a park the round hands back"
  fi
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
