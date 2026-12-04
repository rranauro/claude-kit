#!/usr/bin/env bash
set -uo pipefail

# C5: scripts/lint.sh passes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> scripts/lint.sh"
out="$(cd "$ROOT" && ./scripts/lint.sh 2>&1)"
code=$?
if [ "$code" -eq 0 ]; then
  echo "  ok   scripts/lint.sh exits 0"
  echo
  echo "1 passed, 0 failed"
else
  echo "  FAIL scripts/lint.sh exits $code, expected 0" >&2
  printf '%s\n' "$out" | sed 's/^/       /' >&2
  echo
  echo "0 passed, 1 failed"
  exit 1
fi
