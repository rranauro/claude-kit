#!/usr/bin/env bash
set -uo pipefail

# C4: scripts/lint.sh passes, and every suite CI runs passes.
#
# The suites are read from the CI workflow's run steps rather than listed here,
# so a suite CI adds is a suite this checks.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/lint.yml"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

run_one() { # path-relative-to-root
  local rel="$1" out code
  out="$(cd "$ROOT" && "./$rel" 2>&1)"
  code=$?
  if [ "$code" -eq 0 ]; then
    ok "$rel exits 0"
  else
    bad "$rel exits $code, expected 0"
    printf '%s\n' "$out" | tail -n 30 | sed 's/^/       /' >&2
  fi
}

echo "==> scripts/lint.sh"
run_one scripts/lint.sh

echo "==> every suite CI runs"

if [ ! -f "$WORKFLOW" ]; then
  bad ".github/workflows/lint.yml exists"
else
  suites="$(sed -nE 's/^[[:space:]]*-?[[:space:]]*run:[[:space:]]*\.\/(tests\/[^[:space:]]+)[[:space:]]*$/\1/p' "$WORKFLOW")"
  if [ -z "$suites" ]; then
    bad "the CI workflow names at least one suite under tests/"
  fi
  while IFS= read -r suite; do
    [ -n "$suite" ] || continue
    run_one "$suite"
  done <<<"$suites"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
