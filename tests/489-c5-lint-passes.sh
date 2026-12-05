#!/usr/bin/env bash
set -uo pipefail

# C5: scripts/lint.sh passes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> scripts/lint.sh"
out="$(cd "$ROOT" && ./scripts/lint.sh 2>&1)"
code=$?
if [ "$code" -eq 0 ]; then
  ok "scripts/lint.sh exits 0"
else
  bad "scripts/lint.sh exits $code, expected 0"
  printf '%s\n' "$out" | tail -n 30 | sed 's/^/       /' >&2
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
