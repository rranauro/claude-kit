# The variables that move a headless Claude session off the subscription login,
# and the one way a kit launcher clears them. Sourced, never run: each launcher
# kept its own list, a variable added to one copy was missing from the other,
# and a launcher that never copied the guard billed to another account without
# a word. tests/subscription-auth.sh fails on a launcher that does not source it.
#
# Only the switches that pick a route belong here. The settings a provider reads
# once switched on — a project id, a region — do nothing while the switch is off.
KIT_BILLING_VARS=(
  ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL
  CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY
)

# Unsets the whole set in the calling shell, so every print-mode child starts on
# the subscription, and leaves the names that were set in KIT_BILLING_CLEARED
# for the caller's local log. Names only: a value has no business in any log.
kit_clear_billing_env() {
  local var
  KIT_BILLING_CLEARED=""
  for var in "${KIT_BILLING_VARS[@]}"; do
    [ -n "${!var:-}" ] && KIT_BILLING_CLEARED="${KIT_BILLING_CLEARED:+$KIT_BILLING_CLEARED }$var"
    unset "$var"
  done
}
