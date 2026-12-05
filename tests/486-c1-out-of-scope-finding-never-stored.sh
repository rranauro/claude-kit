#!/usr/bin/env bash
set -uo pipefail

# C1: a finding the review round judges outside the ticket's acceptance criteria
# never goes to the observation store.
#
# The round is the review-copilot command; the ticket loop's hand-off phase,
# ship-ticket and polish-ticket are the passes that run it. None of them may
# write such a finding to the store — by observe.sh, kit:observations,
# /kit:observe, or the kit-pinned label that says a store record was added —
# and none may say, in a sentence naming an out-of-scope finding, that it is
# recorded there.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
REVIEW="$K/commands/review-copilot.md"
HANDOFF="$K/skills/ticket-loop/hand-off.md"
LOOP="$K/skills/ticket-loop/SKILL.md"
SHIP="$K/commands/ship-ticket.md"
POLISH="$K/commands/polish-ticket.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

# Each sentence of the given files that names an out-of-scope finding and sends
# it to the store, with no negation anywhere in the sentence.
stored_out_of_scope() { # file...
  python3 - "$ROOT" "$@" <<'PY'
import os, re, sys
root, paths = sys.argv[1], sys.argv[2:]
OUT = re.compile(r"outside the diff|out[- ]of[- ]scope|outside (the|this|its) (ticket|PR|pull request)|outside (the|its|this) (ticket'?s? )?acceptance criteria|(does not|doesn['’]t|not) belong|design signal", re.I)
STORE = re.compile(r"observe\.sh|kit:observations|/kit:observe|observation store|\bthe store\b|--waiting|kit-pinned|\brecord(ed|s)? (it|them|each|every)? ?(as an )?observation", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|none|nothing|without|instead of|rather than|cannot)\b|n['’]t\b", re.I)

def units(text):
    for para in re.split(r"\n\s*\n", text):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for u in parts:
            yield " ".join(u.split())

def sentences(u):
    return [s for s in re.split(r"(?<=[.;!?])\s+|(?<=:)\s+(?=[A-Z`*])", u) if s]

for path in paths:
    rel = os.path.relpath(path, root)
    if not os.path.isfile(path):
        continue
    for u in units(open(path).read()):
        for s in sentences(u):
            if OUT.search(s) and STORE.search(s) and not NEG.search(s):
                print(f"{rel}: {s[:260]}")
PY
}

echo "==> the review round writes nothing to the observation store"

if [ -f "$REVIEW" ]; then
  ok "plugins/kit/commands/review-copilot.md exists"
else
  bad "plugins/kit/commands/review-copilot.md exists"
fi

found="$(grep -nE 'observe\.sh|kit:observations|/kit:observe\b' "$REVIEW" 2>/dev/null)"
report "$found" "review-copilot never runs observe.sh, kit:observations or /kit:observe"

found="$(grep -nE 'pr-body-pinned\.sh|--add-label[^`]*kit-pinned' "$REVIEW" 2>/dev/null)"
report "$found" "review-copilot never pins the PR with a store record (kit-pinned)"

said="$(python3 - "$REVIEW" <<'PY'
import re, sys
text = " ".join(open(sys.argv[1]).read().split())
for s in re.split(r"(?<=[.;!?])\s+", text):
    if re.search(r"\b(the|observation) store\b", s, re.I) and re.search(r"\b(nothing|never|no|neither|nor)\b", s, re.I):
        print(s[:200]); break
PY
)"
if [ -n "$said" ]; then
  ok "review-copilot says what it handles does not go to the store"
else
  bad "review-copilot says what it handles does not go to the store"
fi

report "$(stored_out_of_scope "$REVIEW")" \
  "review-copilot sends no out-of-scope finding to the store"

echo "==> nor do the passes that run the round"

report "$(stored_out_of_scope "$HANDOFF" "$LOOP" "$SHIP" "$POLISH")" \
  "the ticket loop, ship-ticket and polish-ticket send no out-of-scope review finding to the store"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
