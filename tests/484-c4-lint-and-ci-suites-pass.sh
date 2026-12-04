#!/usr/bin/env bash
set -uo pipefail

# C4: scripts/lint.sh passes, and every suite CI runs passes.
#
# The suites are read from the workflow's run steps rather than listed here, so
# a suite CI gains or loses is followed without editing this file.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

steps="$(grep -hE '^[[:space:]]*-[[:space:]]*run:[[:space:]]*\./' "$ROOT"/.github/workflows/*.yml \
  | sed -E 's/^[[:space:]]*-[[:space:]]*run:[[:space:]]*//')"

echo "==> every check CI runs"

if printf '%s\n' "$steps" | grep -qx './scripts/lint.sh'; then
  ok "CI runs scripts/lint.sh"
else
  bad "CI runs scripts/lint.sh"
fi

while IFS= read -r step; do
  [ -n "$step" ] || continue
  out="$(cd "$ROOT" && bash -c "$step" 2>&1)"
  code=$?
  if [ "$code" -eq 0 ]; then
    ok "$step exits 0"
  else
    bad "$step exits $code, expected 0"
    printf '%s\n' "$out" | tail -20 | sed 's/^/       /' >&2
  fi
done <<< "$steps"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
