#!/usr/bin/env bash
set -uo pipefail

# C5: a project that declares a `url` with placeholders sees no change. Its
# `<branch>` and `<path>` are still replaced and nothing else; the server is
# still booted and found there; a pass's own boot is still stopped.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# `curl` records each address it is asked in $SANDBOX/asked and answers only
# while the pid in $SANDBOX/up is alive. `fake-server` records each boot in
# $SANDBOX/boots, raises it and stays in the foreground; `fake-stop` stops it.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree"
  mkdir -p "$SANDBOX/bin"
  git init -q "$WT"
  : > "$SANDBOX/asked"
  : > "$SANDBOX/boots"
  export SANDBOX

  cat > "$SANDBOX/bin/curl" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in http*) echo "$a" >> "$SANDBOX/asked" ;; esac; done
[ -s "$SANDBOX/up" ] && kill -0 "$(cat "$SANDBOX/up")" 2>/dev/null || exit 7
exit 0
SH
  cat > "$SANDBOX/bin/fake-server" <<'SH'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >> "$SANDBOX/boots"
echo "$$" > "$SANDBOX/up"
sleep 30
SH
  cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null
rm -f "$SANDBOX/up"
exit 0
SH
  chmod +x "$SANDBOX/bin/"*
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

reap() { pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null; rm -rf "$SANDBOX"; export PATH="$ORIG_PATH"; }
answers() { curl -s -o /dev/null --max-time 2 "$1"; }

DECLARED='http://<branch>.localhost:3000/w?at=<path>'
BRANCH=445-feature

new_sandbox "an attended boot of a url with placeholders"
WANT="http://$BRANCH.localhost:3000/w?at=$WT"
OUT="$("$SCRIPT" --server "fake-server" --url "$DECLARED" --remove "just del <branch>" \
  --branch "$BRANCH" --path "$WT" --wait 5 2>&1)"; CODE=$?
[ "$CODE" -eq 0 ] && ok "exits 0" || bad "exits 0 (exit $CODE; output: $OUT)"
[ "$OUT" = "$(printf 'booted\t%s' "$WANT")" ] && ok "reports booted at the url with its placeholders replaced" \
  || bad "reports booted at the url with its placeholders replaced (got: $OUT)"
[ "$(grep -c . "$SANDBOX/boots")" -eq 1 ] && ok "boots the server once" \
  || bad "boots the server once (booted $(grep -c . "$SANDBOX/boots"))"
other="$(grep -vxF "$WANT" "$SANDBOX/asked")"
[ -z "$other" ] && ok "asks no other address" || bad "asks no other address (also asked: $other)"
OUT="$("$SCRIPT" --server "fake-server" --url "$DECLARED" --remove "just del <branch>" \
  --branch "$BRANCH" --path "$WT" --wait 5 2>&1)"
[ "$OUT" = "$(printf 'answering\t%s' "$WANT")" ] && ok "a second call finds it answering there" \
  || bad "a second call finds it answering there (got: $OUT)"
[ "$(grep -c . "$SANDBOX/boots")" -eq 1 ] && ok "and boots no second server" \
  || bad "and boots no second server"
reap

new_sandbox "a pass's own boot and stop of a url with placeholders"
WANT="http://$BRANCH.localhost:3000/w?at=$WT"
OUT="$("$SCRIPT" --server "fake-server" --url "$DECLARED" --remove "just del <branch>" \
  --stop "fake-stop" --branch "$BRANCH" --path "$WT" --wait 5 2>&1)"
[ "$OUT" = "$(printf 'booted\t%s' "$WANT")" ] && ok "reports booted at the url with its placeholders replaced" \
  || bad "reports booted at the url with its placeholders replaced (got: $OUT)"
OUT="$("$SCRIPT" stop --url "$DECLARED" --stop "fake-stop" --branch "$BRANCH" --path "$WT" --wait 5 2>&1)"
[ "$OUT" = "$(printf 'stopped\t%s' "$WANT")" ] && ok "reports stopped at the same url" \
  || bad "reports stopped at the same url (got: $OUT)"
answers "$WANT" && bad "nothing answers after the stop" || ok "nothing answers after the stop"
if pgrep -f "$SANDBOX/bin/fake-server" >/dev/null; then
  bad "the server the pass booted is no longer running"
else
  ok "the server the pass booted is no longer running"
fi
reap

current="the kit's reading of url"
echo "==> $current"
SKILL="$ROOT/plugins/kit/skills/worktree-conventions/SKILL.md"
line="$(tr -s '[:space:]' ' ' < "$SKILL" | grep -oE '\*\*url\*\*[^*]*' | head -n1)"
if printf '%s' "$line" | grep -qF '<branch>' && printf '%s' "$line" | grep -qF '<path>'; then
  ok "url is still read with <branch> and <path> substituted"
else
  bad "url is still read with <branch> and <path> substituted (got: ${line:-no url entry})"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
