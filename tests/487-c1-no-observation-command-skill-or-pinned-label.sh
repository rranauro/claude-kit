#!/usr/bin/env bash
set -uo pipefail

# C1: a person using the kit finds no observation command or skill, and no
# `kit-pinned` among the labels the kit names or applies.
#
# What a person finds is what the kit ships under plugins/kit — its commands,
# skills, agents, hooks and scripts — and the pages that list them: the command
# reference, the label reference, the README and the glossary. ADRs are left
# out: a superseded decision may still say what it decided.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | head -n 15 | sed 's/^/    /'))"; fi
}

# The pages outside the plugin that name what it ships.
listing_pages() {
  for f in "$ROOT"/docs/*.md "$ROOT/README.md" "$ROOT/CONTEXT.md"; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
}

echo "==> the kit ships no observation command"

[ -d "$K/commands" ] && ok "plugins/kit/commands exists" || bad "plugins/kit/commands exists"

found="$(find "$K/commands" -maxdepth 1 -type f -iname '*observ*' 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no command file is named for observations"

found="$(grep -liE '^(name|description):.*observ' "$K"/commands/*.md 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no command's frontmatter presents it as an observation command"

echo "==> the kit ships no observation skill"

[ -d "$K/skills" ] && ok "plugins/kit/skills exists" || bad "plugins/kit/skills exists"

found="$(find "$K/skills" -mindepth 1 -maxdepth 1 -type d -iname '*observ*' 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no skill directory is named for observations"

found="$(grep -liE '^name:.*observ' "$K"/skills/*/SKILL.md 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no skill's frontmatter names it for observations"

echo "==> nothing a person reads points them at one"

found="$(grep -rnE '/kit:observe\b|kit:observations\b' "$K" $(listing_pages) 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no prompt file or listing page names /kit:observe or kit:observations"

echo "==> kit-pinned is not a label the kit names or applies"

found="$(grep -rn 'kit-pinned' "$K" 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "nothing under plugins/kit names or applies kit-pinned"

found="$(grep -n 'kit-pinned' $(listing_pages) 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "the label reference, command reference, README and glossary do not name kit-pinned"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
