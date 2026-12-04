#!/usr/bin/env bash
set -uo pipefail

# C2: a kit:visual-pr preview, too, tells a person with several open which PR
# each tab belongs to, with the PR number before the rest of the title.
#
# Each preview is rendered the way kit:visual-pr's Output section tells an agent
# to: its documented render command, with the body written where the skill puts
# it for that PR. The issue the PR closes carries a different number, so a title
# that leads with it is caught.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL_DIR="$ROOT/plugins/kit/skills/visual-pr"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT
mkdir -p "$SANDBOX/bin"
# `open` records what it was asked to open instead of raising a browser tab.
cat > "$SANDBOX/bin/open" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$(dirname "$0")/../opened"
SH
chmod +x "$SANDBOX/bin/open"

# The render command the skill documents, placeholders filled for PR $1 at $2.
render_command() {
  local pr="$1" location="$2" cmd
  cmd="$(grep -o '`python3[^`]*render_html\.py[^`]*`' "$SKILL_DIR/SKILL.md" | head -1 | tr -d '`')"
  [ -n "$cmd" ] || return 1
  cmd="${cmd//"<this skill's base directory>"/$SKILL_DIR}"
  cmd="${cmd//<location>/$location}"
  printf '%s' "$cmd" | PR="$pr" perl -pe 's/<[^>]*(?:\bpr\b|number|\bn\b)[^>]*>/$ENV{PR}/gi; s/<[^>]+>/Widgets/g'
}

title_of() {
  python3 -I -c '
import html, re, sys
m = re.search(r"<title>(.*?)</title>", open(sys.argv[1], encoding="utf-8").read(), re.S)
print(html.unescape(m.group(1)).strip() if m else "")
' "$1"
}

# Writes a PR body for PR $1 (closing issue $2, titled $3) and renders it.
# Prints the rendered page's title.
preview() {
  local pr="$1" issue="$2" name="$3" location cmd page
  location="$SANDBOX/docs/reviews/pr-$pr"
  mkdir -p "$location"
  cat > "$location/visual-pr-body.md" <<MD
Closes #$issue

## Gist

$name are now counted once per order rather than once per line.

## Acceptance Criteria

- C1 met, clear

## Evidence

- **Before:** 3 failed
  **After:** 3 passed

### Screenshots

None — no visual change

## Instructions

1. Run the suite.

## Reversibility

**Undo:** easy

Revert the commit.

**Blast Radius:** none

Nothing outside the counter.
MD
  cmd="$(render_command "$pr" "$location")" || { echo "NO-COMMAND"; return; }
  (cd "$SANDBOX" && PATH="$SANDBOX/bin:$ORIG_PATH" eval "$cmd") > /dev/null 2>&1 \
    || { echo "RENDER-FAILED: $cmd"; return; }
  page="$(ls -t "$location"/*.html 2>/dev/null | head -1)"
  [ -n "$page" ] || { echo "NO-PAGE"; return; }
  title_of "$page"
}

leads_with() {
  # The first number in the title is the PR's, and words follow it.
  local first rest
  first="$(printf '%s' "$2" | grep -Eo '[0-9]+' | head -1)"
  rest="${2#*"$1"}"
  [ "$first" = "$1" ] && [[ "$rest" =~ [A-Za-z] ]]
}

current="two visual-pr previews open side by side"
echo "==> $current"
A="$(preview 457 900 Widgets)"
B="$(preview 458 901 Gadgets)"

if [ "$A" = "NO-COMMAND" ]; then
  bad "kit:visual-pr documents a render command"
else
  ok "kit:visual-pr documents a render command"
fi
case "$A$B" in *RENDER-FAILED*|*NO-PAGE*) bad "both previews render (got: '$A' / '$B')" ;; *) ok "both previews render" ;; esac

leads_with 457 "$A" && ok "PR #457's tab title leads with 457 (title: '$A')" \
  || bad "expected PR #457's tab title to lead with 457, got '$A'"
leads_with 458 "$B" && ok "PR #458's tab title leads with 458 (title: '$B')" \
  || bad "expected PR #458's tab title to lead with 458, got '$B'"
[ -n "$A" ] && [ "$A" != "$B" ] && ok "the two tab titles differ" \
  || bad "expected the two previews' tab titles to differ, both were '$A'"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
