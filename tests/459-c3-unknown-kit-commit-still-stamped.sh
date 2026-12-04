#!/usr/bin/env bash
set -uo pipefail

# C3: where the kit's commit can't be determined, the review is still written
# and says the commit is unknown, rather than leaving the stamp out.
#
# Headless: pr-review.sh runs from a copy of the kit that is no git checkout and
# has no install record beside it (HOME is a fresh directory), against a
# throwaway checkout of the reviewed repository, with `gh` and `claude` stubbed.
# The stubbed session ends its comment on the Footer argument verbatim, as
# kit:visual-review *Headless* asks of a real one.
#
# Attended: the page is written by a session following kit:visual-review, so
# the skill must say what the stamp reads when the commit cannot be found.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
MAIN="$SANDBOX/repo"
KIT="$SANDBOX/kit"
mkdir -p "$SANDBOX/bin" "$SANDBOX/home" "$MAIN"
cp -R "$ROOT/plugins/kit" "$KIT"
rm -rf "$KIT/.git"
SCRIPT="$KIT/scripts/pr-review.sh"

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
footer="$(printf '%s\n' "$prompt" | sed -n '/^- Footer:/,$p' | tail -n +2)"
printf '<!-- claude-pr-review -->\n## Automated review — three votes on `abc`\n\nfine\n%s\n' "$footer"
CLAUDE
cat > "$SANDBOX/bin/git" <<GIT
#!/usr/bin/env bash
for arg; do [ "\$arg" = fetch ] && exit 0; done
exec "$(command -v git)" "\$@"
GIT
chmod +x "$SANDBOX/bin/gh" "$SANDBOX/bin/claude" "$SANDBOX/bin/git"
export PATH="$SANDBOX/bin:$ORIG_PATH"
export HOME="$SANDBOX/home"

git -C "$MAIN" init -q -b main
git -C "$MAIN" config user.email t@example.com
git -C "$MAIN" config user.name test
git -C "$MAIN" remote add origin https://github.com/owner/repo.git
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"
git -C "$MAIN" add -A && git -C "$MAIN" commit -qm fixture

REVIEWED_SHORT="$(git -C "$MAIN" rev-parse HEAD | cut -c1-7)"
CHECKOUT_SHORT="$(git -C "$ROOT" rev-parse HEAD | cut -c1-7)"

echo "==> a headless review from a kit whose commit cannot be found"

if git -C "$KIT" rev-parse HEAD >/dev/null 2>&1; then
  bad "the kit copy is outside any git checkout (fixture broken)"
else
  ok "the kit copy is outside any git checkout"
fi

OUT="$(cd "$MAIN" && "$SCRIPT" --no-post 7 2>&1)"
code=$?
FILE="$MAIN/tmp/reviews/pr-7/claude-review.md"

if [ "$code" -eq 0 ] && [ -f "$FILE" ]; then
  ok "the review is still written"
else
  bad "the review is still written (exit $code, file at $FILE: $([ -f "$FILE" ] && echo yes || echo no))"
  printf '%s\n' "$OUT" | sed 's/^/         /' >&2
fi

foot="$(grep -v '^[[:space:]]*$' "$FILE" 2>/dev/null | tail -n 3)"

if printf '%s\n' "$foot" | grep -iE 'unknown' | grep -qiE '\bkit\b|commit'; then
  ok "its foot says the kit's commit is unknown"
else
  bad "its foot says the kit's commit is unknown (no closing line names the kit or its commit as unknown)"
  printf '       the comment ends:\n%s\n' "$foot" | sed 's/^/         /' >&2
fi

case "$foot" in
  *"$REVIEWED_SHORT"*) bad "its foot does not pass off the reviewed repository's commit ($REVIEWED_SHORT) as the kit's" ;;
  *) ok "its foot does not pass off the reviewed repository's commit as the kit's" ;;
esac

case "$foot" in
  *"$CHECKOUT_SHORT"*) bad "its foot names no commit the copy it ran from does not have ($CHECKOUT_SHORT)" ;;
  *) ok "its foot names no commit the copy it ran from does not have" ;;
esac

PATH="$ORIG_PATH"
HOME="$ORIG_HOME"
rm -rf "$SANDBOX"

echo "==> an attended page whose kit commit cannot be found"

if python3 - "$SKILL" <<'PY'
import re, sys
text = " ".join(open(sys.argv[1]).read().split())
for s in re.split(r"(?<=[.;])\s+", text):
    if re.search(r"unknown", s, re.I) and re.search(r"commit", s, re.I) and re.search(r"\bkit\b", s, re.I):
        sys.exit(0)
sys.exit(1)
PY
then
  ok "kit:visual-review says the page's stamp reads unknown when the kit's commit cannot be found"
else
  bad "kit:visual-review says the page's stamp reads unknown when the kit's commit cannot be found (no sentence names the kit's commit as unknown)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
