#!/usr/bin/env bash
set -uo pipefail

# C2: the same PR — a slice whose set has a walkthrough ticket — is still held
# when its frozen tests fail the hand-off check, when the review advises
# investigation, or when a finding is left for the person.
#
# Those three holds are stated where they are written today: the frozen-test
# hold at kit:ticket-loop hand-off, the other two in the review round. Each must
# still be stated as a hold, and none may be waived for a set's walkthrough
# ticket — the walkthrough ticket stands in only for a look.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
HANDOFF="$K/skills/ticket-loop/hand-off.md"
REVIEW="$K/commands/review-copilot.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Paragraphs of the given files, one per line, each prefixed with its file; a
# list item is its own unit, so a reason stated in one bullet is not read as
# sharing the words of its neighbours.
units() {
  python3 - "$ROOT" "$@" <<'PY'
import os, re, sys
root = sys.argv[1]
for f in sys.argv[2:]:
    if not os.path.isfile(f):
        continue
    for para in re.split(r"\n\s*\n", open(f).read()):
        # A fenced block is one unit per line: each line there is its own record.
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for unit in parts:
            print(os.path.relpath(f, root) + ": " + " ".join(unit.split()))
PY
}

# Sentences that waive a hold for a set's walkthrough ticket — naming the
# walkthrough ticket and letting the PR off, without saying it holds even so.
waived() { # units-on-stdin
  python3 -c '
import re, sys
for unit in sys.stdin.read().split("\n"):
    for s in re.split(r"(?<=[.;])\s+", unit):
        if re.search(r"walkthrough (ticket|issue)", s, re.I) \
           and re.search(r"not held|no hold|skip|waive|drop|instead|stands? in|in place of", s, re.I) \
           and not re.search(r"\beven\b|\bstill\b|regardless|whether or not|not stand|n.t stand|never stand", s, re.I):
            print(s)
'
}

echo "==> holds a set's walkthrough ticket does not stand in for"

frozen="$(units "$HANDOFF" | grep -iE 'frozen' | grep -iE 'hand-off check|failed that check' | grep -iE 'held|hold')"
if [ -n "$frozen" ]; then
  ok "hand-off holds a PR whose frozen tests fail the hand-off check"
else
  bad "hand-off holds a PR whose frozen tests fail the hand-off check"
fi
if printf '%s\n' "$frozen" | waived | grep -q .; then
  bad "the frozen-test hold is not waived for a set's walkthrough ticket"
else
  ok "the frozen-test hold is not waived for a set's walkthrough ticket"
fi

invest="$(units "$REVIEW" | grep -iE 'requires investigation' | grep -iE 'hold|held')"
if [ -n "$invest" ]; then
  ok "the review round holds a PR whose review advises investigation"
else
  bad "the review round holds a PR whose review advises investigation"
fi
if printf '%s\n' "$invest" | waived | grep -q .; then
  bad "the investigation hold is not waived for a set's walkthrough ticket"
else
  ok "the investigation hold is not waived for a set's walkthrough ticket"
fi

left="$(units "$REVIEW" | grep -iE 'left (it )?(a finding )?for the person|finding for the person' | grep -iE 'hold|held')"
if [ -n "$left" ]; then
  ok "the review round holds a PR with a finding left for the person"
else
  bad "the review round holds a PR with a finding left for the person"
fi
if printf '%s\n' "$left" | waived | grep -q .; then
  bad "the left-for-the-person hold is not waived for a set's walkthrough ticket"
else
  ok "the left-for-the-person hold is not waived for a set's walkthrough ticket"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
