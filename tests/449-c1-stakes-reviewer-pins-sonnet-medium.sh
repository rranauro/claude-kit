#!/usr/bin/env bash
set -uo pipefail

# C1: `kit:stakes-reviewer` runs on Sonnet at medium effort, pinned in its own
# file — the agent's own frontmatter, not a model its launcher passes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AGENT="$ROOT/plugins/kit/agents/stakes-reviewer.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The value of one key in the file's leading YAML frontmatter, unquoted.
frontmatter_value() { # file key
  awk -v key="$2" '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    NR > 1 {
      k = $0; sub(/:.*/, "", k)
      if (k == key) { v = $0; sub(/^[^:]*:[ \t]*/, "", v); gsub(/^["\047]|["\047][ \t]*$/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
    }
  ' "$1"
}

echo "==> kit:stakes-reviewer's own file"

if [ -f "$AGENT" ]; then
  ok "plugins/kit/agents/stakes-reviewer.md exists"
else
  bad "plugins/kit/agents/stakes-reviewer.md exists"
fi

name="$(frontmatter_value "$AGENT" name)"
[ "$name" = "stakes-reviewer" ] && ok "its frontmatter names it stakes-reviewer" \
  || bad "its frontmatter names it stakes-reviewer (got '$name')"

model="$(frontmatter_value "$AGENT" model)"
case "$(printf '%s' "$model" | tr '[:upper:]' '[:lower:]')" in
  sonnet|claude-sonnet-*) ok "it pins model sonnet" ;;
  *) bad "it pins model sonnet (frontmatter model is '$model')" ;;
esac

effort="$(frontmatter_value "$AGENT" effort)"
[ "$effort" = "medium" ] && ok "it pins effort medium" \
  || bad "it pins effort medium (frontmatter effort is '$effort')"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
