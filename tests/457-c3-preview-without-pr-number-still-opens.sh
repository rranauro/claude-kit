#!/usr/bin/env bash
set -uo pipefail

# C3: a preview whose PR number can't be determined still opens, with a title
# no worse than today's.
#
# Each renderer is run as its usage line documents — the Markdown file and
# nothing else — on a file whose PR number nothing reveals: one written to a
# fresh temporary directory, as an unattended pass does, and one written under a
# branch name because no PR exists yet. The branch and the issue carry numbers
# that are not a PR's, so a title that passes one off as the PR's is caught.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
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
cat > "$SANDBOX/bin/open" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$SANDBOX/opened"
SH
chmod +x "$SANDBOX/bin/open"

title_of() {
  python3 -I -c '
import html, re, sys
m = re.search(r"<title>(.*?)</title>", open(sys.argv[1], encoding="utf-8").read(), re.S)
print(html.unescape(m.group(1)).strip() if m else "")
' "$1"
}

PR_BODY='Closes #900

## Gist

Widgets are now counted once per order rather than once per line.

## Reversibility

**Undo:** easy
'
REVIEW='## Criteria — criteria-reviewer

Every criterion is met.
'

# check <case name> <skill> <markdown file> <markdown>
check() {
  local skill="$2" file="$3" dir out code page title
  current="$1"
  echo "==> $current"
  dir="$(dirname "$file")"
  mkdir -p "$dir"
  printf '%s' "$4" > "$file"
  : > "$SANDBOX/opened"
  out="$(cd "$SANDBOX" && PATH="$SANDBOX/bin:$ORIG_PATH" \
    python3 -I "$ROOT/plugins/kit/skills/$skill/scripts/render_html.py" "$file" 2>&1)"; code=$?
  [ "$code" -eq 0 ] && ok "the renderer exits 0" || bad "the renderer exits 0 (exit $code; output: $out)"

  page="$(ls -t "$dir"/*.html 2>/dev/null | head -1)"
  if [ -z "$page" ]; then
    bad "a page is written beside the Markdown"
    return
  fi
  ok "a page is written beside the Markdown"

  if [ "$(uname)" = "Darwin" ]; then
    grep -qF "$page" "$SANDBOX/opened" && ok "the page is opened" \
      || bad "the page is opened (asked to open: $(tr '\n' ' ' < "$SANDBOX/opened"))"
  fi

  title="$(title_of "$page")"
  [ -n "$title" ] && ok "the page has a title ('$title')" || bad "the page has a title"
  printf '%s' "$title" | grep -Eqi 'None|null|undefined|NaN|[{}<>]|#([^0-9]|$)' \
    && bad "the title carries no unfilled placeholder (title: '$title')" \
    || ok "the title carries no unfilled placeholder"
  printf '%s' "$title" | grep -Eqi '#(457|900)|^[^A-Za-z0-9]*(PR[^A-Za-z0-9]*)?(457|900)([^0-9]|$)' \
    && bad "the title passes off no branch or issue number as the PR's (title: '$title')" \
    || ok "the title passes off no branch or issue number as the PR's"
}

TMP_OUT="$(mktemp -d "$SANDBOX/tmp.XXXXXX")"
check "a visual-pr preview written to a fresh temporary directory" \
  visual-pr "$TMP_OUT/visual-pr-body.md" "$PR_BODY"
check "a visual-pr preview written under a branch name before any PR exists" \
  visual-pr "$SANDBOX/docs/reviews/pr-457-preview-tab-names-its-pr/visual-pr-body.md" "$PR_BODY"
TMP_OUT="$(mktemp -d "$SANDBOX/tmp.XXXXXX")"
check "a visual-review preview whose page names no PR, in a fresh temporary directory" \
  visual-review "$TMP_OUT/visual-review.md" "$REVIEW"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
