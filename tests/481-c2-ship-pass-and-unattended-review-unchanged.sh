#!/usr/bin/env bash
set -uo pipefail

# C2: a ship pass, attended or unattended, closes its own review round as it does
# today, and `/kit:review-copilot <N> unattended` behaves as it does today.
#
# Today a ship pass opens its PR as a draft, invokes review-copilot on it in the
# hand-off phase (adding `unattended` when the pass is), and only then takes the
# PR out of draft and arms auto-merge. review-copilot takes `unattended` beside
# the PR number, never infers it, closes the round in both modes with a marker
# comment and the `kit-review-closed` label, and unattended decides the merge
# itself: a held PR is closed but not merged, an unescalated one is armed, and a
# failing required check escalates rather than being repaired.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
REVIEW="$K/commands/review-copilot.md"
HANDOFF="$K/skills/ticket-loop/hand-off.md"
OPEN_PR="$K/skills/ticket-loop/open-pr.md"
SHIP="$K/commands/ship-ticket.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

has() { # text extended-regex description label
  if printf '%s' "$1" | grep -qiE -- "$2"; then ok "$3"; else bad "$3 (no match for /$2/ in $4)"; fi
}

section() { # file start-regex stop-regex
  python3 - "$1" "$2" "$3" <<'PY'
import re, sys
path, start, stop = sys.argv[1:]
try:
    text = open(path).read()
except OSError:
    sys.exit()
m = re.search(start, text, re.M)
if not m:
    sys.exit()
rest = text[m.start():]
n = re.search(stop, rest[1:], re.M)
print(rest[: n.start() + 1] if n else rest)
PY
}

review="$(cat "$REVIEW" 2>/dev/null)"
close="$(section "$REVIEW" '^\*\*Step 7\.5\b' '^\*\*Step 7\.6\b|^\*\*Step 8\b|^## ')"
unattended="$(section "$REVIEW" '^## Unattended\b' '^## ')"
handoff="$(cat "$HANDOFF" 2>/dev/null)"
open_pr="$(cat "$OPEN_PR" 2>/dev/null)"
ship="$(cat "$SHIP" 2>/dev/null)"

echo "==> /kit:review-copilot <N> unattended"

has "$review" '/kit:review-copilot [0-9]+ unattended' \
  "review-copilot still takes unattended beside the PR number" "review-copilot.md"
has "$review" 'never inferred' \
  "unattended is still passed by a caller, never inferred" "review-copilot.md"
has "$close" 'in both modes' \
  "Step 7.5 still closes the round in both modes" "review-copilot.md Step 7.5"
has "$close" '<!-- kit-review-closed -->' \
  "closing the round still posts the marker comment" "review-copilot.md Step 7.5"
has "$close" 'gh pr edit <N> --add-label kit-review-closed' \
  "closing the round still adds kit-review-closed" "review-copilot.md Step 7.5"
has "$close" 'gh pr edit <N> --add-label kit-hold' \
  "an escalating round still holds the PR" "review-copilot.md Step 7.5"
has "$unattended" 'held PR still gets its round closed' \
  "unattended, a held PR still gets its round closed" "review-copilot.md ## Unattended"
has "$unattended" 'does not call `gh pr merge`' \
  "unattended, a held PR is still not merged" "review-copilot.md ## Unattended"
has "$unattended" 'gh pr merge <N> --auto --<method>' \
  "unattended, an unescalated round still arms auto-merge itself" "review-copilot.md ## Unattended"
has "$unattended" 'gh pr checks <N>' \
  "unattended, a failing required check still escalates" "review-copilot.md ## Unattended"
has "$unattended" 'Repairing it is not your' \
  "unattended, a red check is still not repaired" "review-copilot.md ## Unattended"

echo "==> a ship pass closes its own review round"

has "$open_pr" 'kit:new-pull-request` via the Skill tool with `draft`' \
  "a ship pass still opens its PR as a draft" "open-pr.md"
has "$handoff" 'Invoke `kit:review-copilot` via the Skill tool' \
  "hand-off still runs the review round itself" "hand-off.md"
has "$handoff" 'adding `unattended` when this pass' \
  "hand-off still runs it unattended when the pass is, attended otherwise" "hand-off.md"
has "$handoff" '^gh pr ready <pr-number>' \
  "hand-off still takes the PR out of draft after the round" "hand-off.md"
has "$handoff" '^gh pr merge <pr-number> --auto --<method>' \
  "hand-off still arms auto-merge itself" "hand-off.md"
has "$ship" 'review round closes before the PR leaves draft' \
  "ship-ticket still says the round closes before the PR leaves draft" "ship-ticket.md"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
