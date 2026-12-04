#!/usr/bin/env bash
set -uo pipefail

# C3: a PR for a ticket in no set with a walkthrough ticket is held exactly as
# it is today.
#
# Today's holds for a look: triage and design each ask whether to hold the PR
# for in-app verification and label the issue; the PR-opening command
# transcribes that label onto the PR; hand-off holds a derived plan's PR for its
# kind. Each must still be there.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
TRIAGE="$K/commands/triage.md"
DESIGN="$K/commands/design.md"
NEWPR="$K/commands/new-pull-request.md"
HANDOFF="$K/skills/ticket-loop/hand-off.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

flat() { tr '\n' ' ' < "$1" | tr -s ' '; }

echo "==> a ticket in no set with a walkthrough ticket"

if grep -q 'Hold the PR for in-app verification before it merges?' "$TRIAGE" \
   && flat "$TRIAGE" | grep -qE 'gh issue edit <n> --add-label kit-hold'; then
  ok "triage still asks whether to hold the PR for in-app verification, and labels the issue"
else
  bad "triage still asks whether to hold the PR for in-app verification, and labels the issue"
fi

if grep -q 'Hold the PR for in-app verification before it merges?' "$DESIGN" \
   && flat "$DESIGN" | grep -qE 'gh issue edit <n> --add-label kit-hold'; then
  ok "design still asks whether to hold the PR for in-app verification, and labels the issue"
else
  bad "design still asks whether to hold the PR for in-app verification, and labels the issue"
fi

if flat "$NEWPR" | grep -qE 'gh pr edit <pr-number> --add-label kit-hold'; then
  ok "the PR-opening command still transcribes the issue's kit-hold onto the PR"
else
  bad "the PR-opening command still transcribes the issue's kit-hold onto the PR"
fi

if grep -qE "^Held: the plan was designed unattended and this ticket's kind" "$HANDOFF"; then
  ok "hand-off still holds a derived plan's PR for its kind"
else
  bad "hand-off still holds a derived plan's PR for its kind"
fi

if grep -qE "^Held: the plan was designed unattended and its change adds a migration" "$HANDOFF"; then
  ok "hand-off still holds a derived plan's PR for a migration"
else
  bad "hand-off still holds a derived plan's PR for a migration"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
