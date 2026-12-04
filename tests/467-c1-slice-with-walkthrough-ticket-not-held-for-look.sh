#!/usr/bin/env bash
set -uo pipefail

# C1: a person reviewing a PR for a slice whose set has a walkthrough ticket
# finds it not held for in-app verification or for its kind's acceptance being
# a look — whether that hold would have come from triage, design or hand-off —
# and its Gist names the walkthrough ticket as where it will be looked at.
#
# The PR is the product of prompt files the kit ships, so what a reviewer finds
# on it is what those files tell a pass to do. Each hold source reaches the PR
# along its own path: triage's and design's answer is a label on the issue that
# the PR-opening command transcribes; the kind hold is written at hand-off. Each
# path has to say that a slice whose set has a walkthrough ticket does not get
# that hold, and whatever writes the PR body has to put the walkthrough ticket
# in its Gist. Any file along a path may carry it — the criterion does not say
# which — but a paragraph waiving the kind hold alone does not answer for the
# hold a person asked for on the issue.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Paragraphs of the given files, one per line, each prefixed with its file.
paragraphs() {
  python3 - "$ROOT" "$@" <<'PY'
import os, re, sys
root = sys.argv[1]
for f in sys.argv[2:]:
    if not os.path.isfile(f):
        continue
    for para in re.split(r"\n\s*\n", open(f).read()):
        print(os.path.relpath(f, root) + ": " + " ".join(para.split()))
PY
}

WT='walkthrough (ticket|issue)'
# A paragraph that lets the walkthrough ticket stand in for a hold: it names the
# walkthrough ticket and says the hold is not applied, skipped or not needed.
NOT_HELD="(\bnot\b|\bno\b|\bnever\b|n't|skip|without|instead|in place of|stands? in|rather than|unheld|drop|omit|leave[s]? (it|the pr|the label)? ?(off|unheld))"
HOLDISH="(hold|held|kit-hold|transcri|in-app verification|label)"

holds_off_for_walkthrough() { # paragraphs-on-stdin
  grep -iE "$WT" | grep -iE "$HOLDISH" | grep -iE "$NOT_HELD"
}

TRIAGE_PATH=("$K/commands/triage.md" "$K/commands/new-pull-request.md" "$K/commands/ship-ticket.md" "$K"/skills/ticket-loop/*.md)
DESIGN_PATH=("$K/commands/design.md" "$K/commands/new-pull-request.md" "$K/commands/ship-ticket.md" "$K"/skills/ticket-loop/*.md)
HANDOFF_PATH=("$K"/skills/ticket-loop/*.md)
BODY_PATH=("$K/skills/visual-pr/SKILL.md" "$K/commands/new-pull-request.md" "$K"/skills/ticket-loop/*.md)

echo "==> a PR for a slice whose set has a walkthrough ticket"

if paragraphs "${TRIAGE_PATH[@]}" | holds_off_for_walkthrough | grep -iE "in-app|transcri|on the issue|issue.s|triage" | grep -q .; then
  ok "the in-app verification hold triage asks for is not put on such a slice's PR"
else
  bad "the in-app verification hold triage asks for is not put on such a slice's PR (nothing from triage to the PR opening says a slice whose set has a walkthrough ticket is not held)"
fi

if paragraphs "${DESIGN_PATH[@]}" | holds_off_for_walkthrough | grep -iE "in-app|transcri|on the issue|issue.s|design" | grep -q .; then
  ok "the in-app verification hold design asks for is not put on such a slice's PR"
else
  bad "the in-app verification hold design asks for is not put on such a slice's PR (nothing from design to the PR opening says a slice whose set has a walkthrough ticket is not held)"
fi

if paragraphs "${HANDOFF_PATH[@]}" | holds_off_for_walkthrough | grep -iE "kind|look" | grep -q .; then
  ok "hand-off does not hold such a slice's PR for its kind's acceptance being a look"
else
  bad "hand-off does not hold such a slice's PR for its kind's acceptance being a look (no paragraph of kit:ticket-loop says the kind hold gives way to the set's walkthrough ticket)"
fi

if paragraphs "${BODY_PATH[@]}" | grep -iE "$WT" | grep -qiE "gist"; then
  ok "the PR's Gist names the walkthrough ticket as where it will be looked at"
else
  bad "the PR's Gist names the walkthrough ticket as where it will be looked at (nothing that writes the PR body puts the walkthrough ticket in the Gist)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
