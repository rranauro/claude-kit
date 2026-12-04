#!/usr/bin/env bash
set -uo pipefail

# C7: scripts/lint.sh passes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> scripts/lint.sh"
if "$ROOT/scripts/lint.sh" >/dev/null 2>"${TMPDIR:-/tmp}/441-c7-lint.err"; then
  echo "  ok   scripts/lint.sh exits 0"
  echo
  echo "1 passed, 0 failed"
else
  echo "  FAIL scripts/lint.sh exits non-zero" >&2
  sed 's/^/       /' "${TMPDIR:-/tmp}/441-c7-lint.err" >&2
  echo
  echo "0 passed, 1 failed"
  exit 1
fi
