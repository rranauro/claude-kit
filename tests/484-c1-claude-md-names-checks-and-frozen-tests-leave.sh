#!/usr/bin/env bash
set -uo pipefail

# C1: an agent reading this repo's CLAUDE.md learns which automated checks
# exist — scripts/lint.sh and the per-script suites CI runs — how to run them
# before opening a PR, and that frozen acceptance tests are per-ticket and do
# not stay.
#
# Read paragraph by paragraph (a list item is its own unit), so each fact must
# be stated together in one place rather than assembled from stray words.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLAUDE_MD="$ROOT/CLAUDE.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

units() {
  python3 - "$CLAUDE_MD" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
for para in re.split(r"\n\s*\n", text):
    for unit in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para):
        print(" ".join(unit.split()))
PY
}

all_units="$(units)"

# The suites CI runs, read from the workflow rather than assumed.
suites="$(grep -hoE 'run:[[:space:]]*\./tests/[^[:space:]]+' "$ROOT"/.github/workflows/*.yml \
  | sed -E 's/run:[[:space:]]*\.\///' | sort -u)"

echo "==> CLAUDE.md on the repo's automated checks"

if printf '%s\n' "$all_units" | grep -q 'scripts/lint\.sh'; then
  ok "CLAUDE.md names scripts/lint.sh"
else
  bad "CLAUDE.md names scripts/lint.sh"
fi

# The suites are learned either by name, every one CI runs, or as the tests/
# directory CI runs script by script.
missing=""
for s in $suites; do
  printf '%s\n' "$all_units" | grep -qF "$s" || missing="$missing $s"
done
if [ -z "$missing" ] \
   || printf '%s\n' "$all_units" | grep -E '(^|[^[:alnum:]_/])tests/' | grep -qiE 'CI|workflow|lint\.yml'; then
  ok "CLAUDE.md names the per-script suites CI runs"
else
  bad "CLAUDE.md names the per-script suites CI runs (neither tests/ beside CI nor each suite:${missing})"
fi

if printf '%s\n' "$all_units" | grep -qiE 'scripts/lint\.sh[^.]*\bis the whole automated check'; then
  bad "CLAUDE.md no longer calls scripts/lint.sh the whole automated check"
else
  ok "CLAUDE.md no longer calls scripts/lint.sh the whole automated check"
fi

if printf '%s\n' "$all_units" | grep -iE 'tests/|suite' | grep -iE '\brun' \
     | grep -qiE 'before (opening|you open|pushing|you push)[^.]*\b(PR|pull request|push)|before (a|the|every|each) (PR|pull request|push)'; then
  ok "CLAUDE.md says to run the suites before opening a PR"
else
  bad "CLAUDE.md says to run the suites before opening a PR"
fi

echo
echo "==> CLAUDE.md on frozen acceptance tests"

frozen="$(printf '%s\n' "$all_units" | grep -iE 'frozen|acceptance test')"
if printf '%s\n' "$frozen" | grep -iE 'ticket' \
     | grep -qiE "remov|delet|don.t stay|do not stay|never stay|not kept|never kept|are gone|leave|dropped|do not survive|don.t survive|never land|never reach|not merged|never merged|throwaway|temporary|discard"; then
  ok "CLAUDE.md says frozen acceptance tests are per-ticket and do not stay"
else
  bad "CLAUDE.md says frozen acceptance tests are per-ticket and do not stay"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
