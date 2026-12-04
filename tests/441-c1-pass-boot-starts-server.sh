#!/usr/bin/env bash
set -uo pipefail

# C1: with `server`, `url` and `stop` declared and nothing answering at the URL,
# the worktree server script's boot for a pass — given the `stop` line — starts
# the server, and it answers there.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
ORIG_PATH="$PATH"
URL="http://localhost:3000/"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# The conventions of tests/worktree-server.sh, made to tell a live server from a
# dead one: `curl` answers only while the pid written to $SANDBOX/up is alive,
# so a server killed by any means stops answering. `fake-server` records each
# boot in $SANDBOX/boots and stays in the foreground the way `bin/rails server`
# does. `fake-stop` is a project's `stop` line: it records each call in
# $SANDBOX/stops and stops whatever fake server is running.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree"
  mkdir -p "$SANDBOX/bin"
  git init -q "$WT"
  : > "$SANDBOX/boots"
  : > "$SANDBOX/stops"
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
echo "listening"
echo "$$" > "$SANDBOX/up"
sleep 30
SH
  cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >> "$SANDBOX/stops"
pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null
rm -f "$SANDBOX/up"
exit 0
SH
  chmod +x "$SANDBOX/bin/"*
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

# The project's `## Worktrees` lines reach the script one flag per line, as
# --server, --url and --remove already do; an undeclared line is passed empty.
boot_for_pass() { # stop-line → sets OUT, ERR, CODE
  OUT="$("$SCRIPT" --server "fake-server" --url "$URL" --remove "just del <branch>" \
    --stop "$1" --branch 441-feature --path "$WT" --wait 5 2>"$SANDBOX/err")"
  CODE=$?
  ERR="$(cat "$SANDBOX/err")"
}

stop_for_pass() { # stop-line → sets OUT, CODE
  OUT="$("$SCRIPT" stop --server "fake-server" --url "$URL" --remove "just del <branch>" \
    --stop "$1" --branch 441-feature --path "$WT" 2>"$SANDBOX/err")"
  CODE=$?
}

answers() { curl -s -o /dev/null --max-time 2 "$URL"; }

boots() { grep -c . "$SANDBOX/boots"; }

reap() { pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null; rm -rf "$SANDBOX"; export PATH="$ORIG_PATH"; }

finish() {
  echo
  echo "$passed passed, $failed failed"
  [ "$failed" -eq 0 ]
}

new_sandbox "a pass's boot, given the stop line, starts the server and it answers"
answers && bad "nothing answers before the boot" || ok "nothing answers before the boot"
boot_for_pass "fake-stop <branch>"
assert_boots=$(boots)
[ "$assert_boots" -eq 1 ] && ok "the boot starts the server once" \
  || bad "the boot starts the server once (started $assert_boots; exit $CODE; stdout: $OUT; stderr: $ERR)"
answers && ok "the server answers at the declared URL" \
  || bad "the server answers at the declared URL (exit $CODE; stdout: $OUT; stderr: $ERR)"
reap

finish
