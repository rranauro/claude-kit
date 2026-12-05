#!/usr/bin/env bash
set -uo pipefail

# The one set of variables that moves a headless session off the subscription
# login, and the check that every kit script launching one clears it. The
# launchers' own tests prove their sessions inherit none of the set; this one
# catches the launcher that never sourced the guard at all — no test of its own
# would export a billing variable at it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GUARD="$ROOT/plugins/kit/lib/subscription-auth.sh"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
  esac
}

assert_lacks() { # haystack needle label
  case "$1" in
    *"$2"*) bad "$3"; printf '       expected NOT to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
    *)      ok "$3" ;;
  esac
}

# shellcheck source=/dev/null
. "$GUARD"

# Pins the routes the set must never lose, not a copy of it: the launchers'
# tests export whatever the guard names, so a member added there needs no edit here.
current="the set"
echo "==> $current"
for v in ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL \
         CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX; do
  assert_has " $KIT_BILLING_NAMES " " $v " "names $v"
done

current="clearing"
echo "==> $current"
out="$(
  for v in "${KIT_BILLING_VARS[@]}"; do export "$v=value-of-$v"; done
  unset ANTHROPIC_BASE_URL
  kit_clear_billing_env
  printf 'cleared=%s\n' "$KIT_BILLING_CLEARED"
  for v in "${KIT_BILLING_VARS[@]}"; do [ -n "${!v+set}" ] && printf 'left=%s\n' "$v"; done
)"
assert_lacks "$out" "left=" "every variable in the set is gone"
assert_has "$out" "cleared=ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_USE_BEDROCK" "reports the names that were set"
assert_lacks "$out" "ANTHROPIC_BASE_URL" "does not report one that was never set"
assert_lacks "$out" "value-of-" "never reports a value"

current="settings"
echo "==> $current"
out="$(printf '{"env": {"KEEP": "1"}}' | kit_blank_billing_settings)"
for v in "${KIT_BILLING_VARS[@]}"; do assert_has "$out" "\"$v\": \"\"" "blanks $v"; done
assert_has "$out" '"KEEP": "1"' "keeps the rest of the env block"

# A launcher is any kit script with a line, outside a comment, that starts
# `claude` in print or background mode. Each must source the guard and call it.
current="every launcher clears the set"
echo "==> $current"
launchers=0
for f in "$ROOT"/plugins/kit/{agent-scripts,run,lib}/*.sh "$ROOT"/plugins/kit/hooks/*.sh "$ROOT"/scripts/*.sh; do
  [ -f "$f" ] && [ "$f" != "$GUARD" ] || continue
  grep -Eq '^[^#]*(\bclaude|CLAUDE_BIN\}?"?)[[:space:]][^|;&#]*(-p|--print|--bg)\b' "$f" || continue
  launchers=$((launchers + 1))
  name="${f#"$ROOT"/}"
  if grep -Eq '^[^#]*\.[[:space:]].*subscription-auth\.sh' "$f" &&
     grep -Eq '^[^#]*\bkit_clear_billing_env\b' "$f"; then
    ok "$name sources the guard and clears the set"
  else
    bad "$name launches a headless session without clearing the set"
  fi
done
# The floor is the alarm for a pattern that stopped matching the launchers it knows.
[ "$launchers" -ge 2 ] && ok "found the launchers ($launchers)" || bad "found the launchers ($launchers)"

echo
echo "passed: $passed  failed: $failed"
[ "$failed" -eq 0 ]
