#!/usr/bin/env bash
set -uo pipefail

# C2: a reader of main after a ticket's PR merges finds none of that ticket's
# frozen acceptance tests in the repo, and the ones already there are gone.
#
# A frozen acceptance test is named for its ticket and criterion,
# <issue>-c<n>-<what> (or with underscores). This ticket's own frozen files are
# excused: they are what its branch is checked by, and leave with its merge.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
THIS_ISSUE=484

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> frozen acceptance tests left in the repo"

left="$(cd "$ROOT" && find . \( -path ./.git -o -path ./.claude \) -prune -o -type f -print \
  | grep -E '/[0-9]+[-_]c[0-9]+[-_][^/]*$' \
  | grep -vE "/${THIS_ISSUE}[-_]c[0-9]+[-_][^/]*$" \
  | sed 's|^\./||' | sort)"

if [ -z "$left" ]; then
  ok "no earlier ticket's frozen acceptance test is left in the repo"
else
  n="$(printf '%s\n' "$left" | wc -l | tr -d ' ')"
  bad "no earlier ticket's frozen acceptance test is left in the repo ($n found, e.g. $(printf '%s\n' "$left" | head -3 | tr '\n' ' '))"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
