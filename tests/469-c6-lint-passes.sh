#!/usr/bin/env bash
set -uo pipefail

# C6: scripts/lint.sh passes on this checkout.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
current="scripts/lint.sh passes"
echo "==> $current"

out="$("$ROOT/scripts/lint.sh" 2>&1)"
code=$?
if [ "$code" -eq 0 ]; then
  echo "  ok   $current — exits 0"; passed=$((passed + 1))
else
  echo "  FAIL $current — exits $code, expected 0" >&2
  printf '%s\n' "$out" | sed 's/^/       /' >&2
  failed=$((failed + 1))
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
