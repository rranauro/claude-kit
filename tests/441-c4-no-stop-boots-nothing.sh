#!/usr/bin/env bash
set -uo pipefail

# C4: where `server` is declared but `stop` is not, the script's boot for a pass
# starts nothing and reports a reason naming `stop` as what the project would
# need to declare. A server booted with no stop is a process nothing would end.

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

new_sandbox "a pass's boot with no stop declared starts nothing and names stop"
boot_for_pass ""
assert_boots=$(boots)
[ "$assert_boots" -eq 0 ] && ok "the boot starts nothing" \
  || bad "the boot starts nothing (started $assert_boots)"
answers && bad "nothing answers at the declared URL" || ok "nothing answers at the declared URL"
# The reason is the script's record on stdout, where every other refusal it
# makes is reported; a usage error on stderr is not a reason.
if printf '%s\n' "$OUT" | grep -qE '(^|[^-[:alnum:]_])stop([^[:alnum:]_]|$)'; then
  ok "the reported reason names stop"
else
  bad "the reported reason names stop (exit $CODE; stdout: $OUT; stderr: $ERR)"
fi
reap

finish
