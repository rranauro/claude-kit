#!/usr/bin/env bash
set -uo pipefail

# The one set of variables that moves a headless session off the subscription
# login, and the check that every kit script launching one clears it. The
# launchers' own tests prove their sessions inherit none of the set; this one
# catches the launcher that never sourced the guard at all — no test of its own
# would export a billing variable at it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GUARD="$ROOT/plugins/kit/scripts/subscription-auth.sh"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# shellcheck source=/dev/null
. "$GUARD"

current="the set"
echo "==> $current"
for v in ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL \
         CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX; do
  case " ${KIT_BILLING_VARS[*]} " in
    *" $v "*) ok "names $v" ;;
    *)        bad "names $v" ;;
  esac
done

current="clearing"
echo "==> $current"
out="$(
  for v in "${KIT_BILLING_VARS[@]}"; do export "$v=value-of-$v"; done
  unset ANTHROPIC_BASE_URL
  kit_clear_billing_env
  printf 'cleared=%s\n' "$KIT_BILLING_CLEARED"
  for v in "${KIT_BILLING_VARS[@]}"; do [ -n "${!v+set}" ] && printf 'left=%s\n' "$v"; done
  env | grep -E "^($(IFS='|'; echo "${KIT_BILLING_VARS[*]}"))=" | sed 's/^/inherited=/'
)"
case "$out" in *left=*|*inherited=*) bad "every variable in the set is gone, and no child sees one" ;;
                *)                   ok "every variable in the set is gone, and no child sees one" ;; esac
case "$out" in *"cleared=ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_USE_BEDROCK"*) ok "reports the names that were set" ;;
               *) bad "reports the names that were set"; printf '%s\n' "$out" >&2 ;; esac
case "$out" in *"cleared="*ANTHROPIC_BASE_URL*) bad "does not report one that was never set" ;;
               *) ok "does not report one that was never set" ;; esac
case "$out" in *value-of-*) bad "never reports a value" ;; *) ok "never reports a value" ;; esac

# A launcher is any kit script with a line, outside a comment, that starts
# `claude` in print or background mode. Each must source the guard and call it.
current="every launcher clears the set"
echo "==> $current"
launchers=0
for f in "$ROOT"/plugins/kit/scripts/*.sh "$ROOT"/scripts/*.sh; do
  [ "$f" = "$GUARD" ] && continue
  grep -Eq '^[^#]*(\bclaude|CLAUDE_BIN"?)[[:space:]]+(-p|--print|--bg)\b' "$f" || continue
  launchers=$((launchers + 1))
  name="${f#"$ROOT"/}"
  if grep -Eq '^[^#]*\.[[:space:]].*subscription-auth\.sh' "$f" &&
     grep -Eq '^[^#]*\bkit_clear_billing_env\b' "$f"; then
    ok "$name sources the guard and clears the set"
  else
    bad "$name launches a headless session without clearing the set"
  fi
done
[ "$launchers" -ge 2 ] && ok "found the launchers ($launchers)" || bad "found the launchers ($launchers)"

echo
echo "passed: $passed  failed: $failed"
[ "$failed" -eq 0 ]
