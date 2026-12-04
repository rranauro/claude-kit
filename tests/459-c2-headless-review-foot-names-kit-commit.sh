#!/usr/bin/env bash
set -uo pipefail

# C2: a person reading a headless review comment finds at its foot the commit of
# the kit that wrote it.
#
# The headless review is the one pr-review.sh delivers. It runs here against a
# throwaway checkout of the reviewed repository, with `gh` and `claude` stubbed
# on PATH. The stubbed session does what kit:visual-review *Headless* asks of a
# real one — ends its comment on the Footer argument, verbatim — so whatever the
# comment ends on is what the script handed it or added itself.
#
# The kit that wrote the review is the one the script ran from: this checkout,
# at its HEAD. The reviewed repository's own commit is not the kit's.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/pr-review.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
MAIN="$SANDBOX/repo"
mkdir -p "$SANDBOX/bin" "$SANDBOX/home" "$MAIN"

# The runner's own PR, written to a file by --no-post so the comment can be read.
cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "repo view"*)         echo "owner/repo" ;;
  "api user"*)          echo "me" ;;
  *"--json author"*)    echo "me"; echo "2"; echo "2 files changed, +5 -1"; echo "feature-7"; echo "main" ;;
  *"/pulls/7/files"*)   echo "app/models/user.rb" ;;
esac
exit 0
GH
cat > "$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
for arg; do prompt="$arg"; done
printf '%s' "$prompt" > "$PROMPT_SEEN"
footer="$(printf '%s\n' "$prompt" | sed -n '/^- Footer:/,$p' | tail -n +2)"
printf '<!-- claude-pr-review -->\n## Automated review — three votes on `abc`\n\nfine\n%s\n' "$footer"
CLAUDE
cat > "$SANDBOX/bin/git" <<GIT
#!/usr/bin/env bash
for arg; do [ "\$arg" = fetch ] && exit 0; done
exec "$(command -v git)" "\$@"
GIT
chmod +x "$SANDBOX/bin/gh" "$SANDBOX/bin/claude" "$SANDBOX/bin/git"
export PROMPT_SEEN="$SANDBOX/prompt-seen"
export PATH="$SANDBOX/bin:$ORIG_PATH"
export HOME="$SANDBOX/home"

git -C "$MAIN" init -q -b main
git -C "$MAIN" config user.email t@example.com
git -C "$MAIN" config user.name test
git -C "$MAIN" remote add origin https://github.com/owner/repo.git
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"
git -C "$MAIN" add -A && git -C "$MAIN" commit -qm fixture

KIT_SHA="$(git -C "$ROOT" rev-parse HEAD)"
KIT_SHORT="${KIT_SHA:0:7}"
REVIEWED_SHORT="$(git -C "$MAIN" rev-parse HEAD | cut -c1-7)"

echo "==> the headless review comment's foot"

OUT="$(cd "$MAIN" && "$SCRIPT" --no-post 7 2>&1)"
FILE="$MAIN/tmp/reviews/pr-7/claude-review.md"

if [ -f "$FILE" ]; then
  ok "the review comment is written"
else
  bad "the review comment is written (no file at $FILE)"
  printf '%s\n' "$OUT" | sed 's/^/         /' >&2
fi

foot="$(grep -v '^[[:space:]]*$' "$FILE" 2>/dev/null | tail -n 3)"

case "$foot" in
  *"$KIT_SHORT"*) ok "its foot names the commit of the kit that wrote it ($KIT_SHORT)" ;;
  *) bad "its foot names the commit of the kit that wrote it (expected $KIT_SHORT, the kit checkout's HEAD)"
     printf '       the comment ends:\n%s\n' "$foot" | sed 's/^/         /' >&2 ;;
esac

case "$foot" in
  *"$REVIEWED_SHORT"*) bad "its foot does not pass off the reviewed repository's commit ($REVIEWED_SHORT) as the kit's" ;;
  *) ok "its foot does not pass off the reviewed repository's commit as the kit's" ;;
esac

PATH="$ORIG_PATH"
HOME="$ORIG_HOME"
rm -rf "$SANDBOX"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
