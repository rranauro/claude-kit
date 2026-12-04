#!/usr/bin/env bash
set -uo pipefail

# C2: every other reason a PR is held applies to a PR whose plan was designed
# unattended and whose change adds a migration, unchanged.
#
# Those reasons are the frozen acceptance tests failing the hand-off check, a
# derived plan's kind, a shape review that holds it, a hold a person set at
# triage and carried onto the PR, a person declining auto-merge, and a review
# pass escalating a finding. Each must still be decided where it is today, and
# the glossary must still name each.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HANDOFF="$ROOT/plugins/kit/skills/ticket-loop/hand-off.md"
NEW_PR="$ROOT/plugins/kit/commands/new-pull-request.md"
REVIEW="$ROOT/plugins/kit/commands/review-copilot.md"
TRIAGE="$ROOT/plugins/kit/commands/triage.md"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

has() { # file extended-regex description
  if grep -qiE "$2" "$1"; then ok "$3"; else bad "$3 (no match for /$2/ in ${1#$ROOT/})"; fi
}

echo "==> a derived plan's hold, at hand-off"

has "$HANDOFF" '\*\*Its frozen tests failed that check\.\*\*' \
  "frozen tests that fail the hand-off check still hold the PR"
has "$HANDOFF" '^Held: the frozen acceptance tests did not pass the hand-off check' \
  "the frozen-test hold still posts its comment"
has "$HANDOFF" '\*\*Its kind\.\*\*' \
  "a derived plan's kind still holds the PR"
has "$HANDOFF" "^Held: the plan was designed unattended and this ticket's kind" \
  "the kind hold still posts its comment"
has "$HANDOFF" '^gh pr edit <pr-number> --add-label kit-hold' \
  "hand-off still writes kit-hold on a held PR"

echo "==> a shape review that holds it"

has "$HANDOFF" '\*\*Findings, unattended, holding\*\*' \
  "unattended shape findings that hold the PR still hold it"
has "$HANDOFF" 'whether to post the review and hold the PR' \
  "attended shape findings still offer the hold"

echo "==> a hold set by a person"

has "$TRIAGE" 'Ask it of every kind' \
  "triage still asks the hold question of every kind"
has "$TRIAGE" 'gh issue edit <n> --add-label' \
  "triage still records a hold on the issue"
has "$NEW_PR" 'gh pr edit <pr-number> --add-label kit-hold' \
  "an issue's hold is still carried onto the PR"
has "$HANDOFF" 'a hold transcribed from triage is on it' \
  "hand-off still reads a carried hold from the PR's labels before arming"
has "$REVIEW" 'If the user declines, record it as `kit-hold` on the PR' \
  "declining auto-merge still holds the PR"

echo "==> a review pass's escalation"

has "$REVIEW" '^gh pr edit <N> --add-label kit-hold' \
  "an escalation the review pass may not settle still holds the PR"

echo "==> the glossary's kit-hold entry"

entry="$(python3 - "$GLOSSARY" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
start = next((i for i, l in enumerate(lines) if re.match(r"^\*\*kit-hold\*\*:", l)), None)
if start is None:
    sys.exit()
out = []
for l in lines[start:]:
    if not l.strip():
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
)"

for pair in \
  'walked in the running app|must be walked in the running app' \
  'declined auto-merge|a person declining auto-merge' \
  'escalated a finding|the review pass escalating a finding' \
  'held it on the shape review|a person holding it on the shape review' \
  'designed unattended for a kind whose acceptance is a look|a derived plan whose kind is accepted by a look' \
  'Set at triage on the issue and transcribed onto the PR|a hold set at triage and transcribed'; do
  pat="${pair%%|*}"; what="${pair#*|}"
  if printf '%s' "$entry" | grep -qiF "$pat"; then
    ok "the glossary still names $what"
  else
    bad "the glossary still names $what (no \"$pat\" in the kit-hold entry)"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
