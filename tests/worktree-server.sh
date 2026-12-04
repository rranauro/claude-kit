#!/usr/bin/env bash
set -uo pipefail

# The worktree server's boot, asserted with curl stubbed on PATH and a fake
# server that records every boot. The trap is a second server: a pass that
# boots without asking whether one already answers leaves two processes fighting
# for one URL, and the one the person sees may be serving the other checkout.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_eq() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; diff <(printf '%s\n' "$2") <(printf '%s\n' "$1") | sed 's/^/       /' >&2; fi
}

# A sandbox holds a worktree and two stubs: `curl` answers while $SANDBOX/up
# exists and records each URL it was asked, and `fake-server` appends its cwd
# and argv to $SANDBOX/boots, raises $SANDBOX/up, then stays in the foreground
# the way `bin/rails server` does.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree"
  mkdir -p "$SANDBOX/bin"
  git init -q "$WT"
  : > "$SANDBOX/boots"
  export SANDBOX

  cat > "$SANDBOX/bin/curl" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in http*) echo "$a" >> "$SANDBOX/asked" ;; esac; done
[ -e "$SANDBOX/up" ] || exit 7
exit 0
SH
  cat > "$SANDBOX/bin/fake-server" <<'SH'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >> "$SANDBOX/boots"
echo "listening"
sleep "${FAKE_DELAY:-0}"
[ "${1:-}" = "--never-answers" ] || : > "$SANDBOX/up"
sleep 30
SH
  chmod +x "$SANDBOX/bin/"*
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

serve() { # server-line url [extra args] → sets OUT_LINE and CODE
  local line="$1" url="$2"; shift 2
  OUT_LINE="$("$SCRIPT" --server "$line" --url "$url" --remove "just del <branch>" \
    --branch 42-feature --path "$WT" "$@")"
  CODE=$?
}

boots() { grep -c . "$SANDBOX/boots"; }

reap() { pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null; rm -rf "$SANDBOX"; }

new_sandbox "a stopped server is booted and found at its URL"
serve "fake-server" "http://localhost:3000/"
assert_eq "$CODE" 0 "exits 0"
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3000/')" "says it booted"
assert_eq "$(boots)" 1 "boots once"
assert_eq "$(cut -d'|' -f1 "$SANDBOX/boots")" "$WT" "runs from the worktree"
assert_eq "$(cut -d'|' -f2 "$SANDBOX/boots")" "" "a line naming no placeholder gets no argument appended"
reap

new_sandbox "a server already answering is not booted again"
: > "$SANDBOX/up"
serve "fake-server" "http://localhost:3000/"
assert_eq "$CODE" 0 "exits 0"
assert_eq "$OUT_LINE" "$(printf 'answering\thttp://localhost:3000/')" "says it already answers"
assert_eq "$(boots)" 0 "boots nothing"
reap

new_sandbox "a second call after a boot finds the first server"
serve "fake-server" "http://localhost:3000/"
serve "fake-server" "http://localhost:3000/"
assert_eq "$OUT_LINE" "$(printf 'answering\thttp://localhost:3000/')" "says it already answers"
assert_eq "$(boots)" 1 "still one boot"
reap

new_sandbox "two overlapping calls boot one server"
export FAKE_DELAY=1
serve "fake-server" "http://localhost:3000/" & first=$!
serve "fake-server" "http://localhost:3000/" & second=$!
wait "$first" "$second"
unset FAKE_DELAY
assert_eq "$(boots)" 1 "boots once"
assert_eq "$([ -e "$(git -C "$WT" rev-parse --absolute-git-dir)/kit-server.lock" ] && echo held || echo released)" \
  "released" "releases the lock"
reap

new_sandbox "a lock nobody released expires"
: > "$(git -C "$WT" rev-parse --absolute-git-dir)/kit-server.lock"
serve "fake-server" "http://localhost:3000/" --wait 2
assert_eq "$CODE" 0 "exits 0"
assert_eq "$(boots)" 1 "boots once"
reap

new_sandbox "the boot outlives the call"
serve "fake-server" "http://localhost:3000/"
if pgrep -f "$SANDBOX/bin/fake-server" >/dev/null; then ok "the server is still running"
else bad "the server is still running"; fi
assert_eq "$(cat "$(git -C "$WT" rev-parse --absolute-git-dir)/kit-server.log")" "listening" \
  "its output is logged in the worktree's git directory"
assert_eq "$(git -C "$WT" status --porcelain)" "" "leaves the worktree clean"
reap

new_sandbox "placeholders in both lines are the worktree's"
serve "fake-server --name <branch> --root '<path>'" "http://<branch>.localhost/"
assert_eq "$(cut -d'|' -f2 "$SANDBOX/boots")" "--name 42-feature --root $WT" "the server line gets branch and path"
assert_eq "$(tail -1 "$SANDBOX/asked")" "http://42-feature.localhost/" "the URL gets the branch"
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://42-feature.localhost/')" "reports the resolved URL"
reap

new_sandbox "the line is never run through a shell"
serve "fake-server a && touch $SANDBOX/pwned" "http://localhost:3000/"
assert_eq "$(cut -d'|' -f2 "$SANDBOX/boots")" "a && touch $SANDBOX/pwned" "&& is a literal argument"
assert_eq "$([ -e "$SANDBOX/pwned" ] && echo yes || echo no)" "no" "nothing after && ran"
reap

new_sandbox "a server that never answers is its own failure"
serve "fake-server --never-answers" "http://localhost:3000/" --wait 2
assert_eq "$CODE" 4 "exits 4"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1-2)" "$(printf 'not-answering\thttp://localhost:3000/')" "says it did not answer"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f3)" "$(git -C "$WT" rev-parse --absolute-git-dir)/kit-server.log" "names the log"
reap

new_sandbox "a server command that cannot start is its own failure"
serve "no-such-server-binary" "http://localhost:3000/"
assert_eq "$CODE" 5 "exits 5"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "not-started" "says it did not start"
reap

new_sandbox "an unparseable server line is its own failure"
serve "fake-server 'unclosed" "http://localhost:3000/"
assert_eq "$CODE" 5 "exits 5"
assert_eq "$(boots)" 0 "boots nothing"
reap

new_sandbox "a server with no remove declared is never booted"
OUT_LINE="$("$SCRIPT" --server fake-server --url "http://localhost:3000/" --remove "" \
  --branch b --path "$WT")"; CODE=$?
assert_eq "$CODE" 6 "exits 6"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "no-remove" "says nothing could stop it"
assert_eq "$(boots)" 0 "boots nothing"
reap

# A pass's own boot is `--stop` given; `fake-stop` is the project's stop line,
# and lowers $SANDBOX/up the way stopping the real server would.
pass_stop_line() {
  cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
echo "stopping" >> "$SANDBOX/stops"
pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null
rm -f "$SANDBOX/up"
exit "${FAKE_STOP_EXIT:-0}"
SH
  chmod +x "$SANDBOX/bin/fake-stop"
}

for_pass() { # [stop] → sets OUT_LINE and CODE
  OUT_LINE="$("$SCRIPT" "$@" --server fake-server --url "http://localhost:3000/" --remove "" \
    --stop "fake-stop" --branch 42-feature --path "$WT" --wait 2)"
  CODE=$?
}

stops() { grep -c . "$SANDBOX/stops" 2>/dev/null || echo 0; }

new_sandbox "a pass's boot needs stop, not remove"
pass_stop_line
for_pass
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3000/')" "boots with no remove declared"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'stopped\thttp://localhost:3000/')" "stops what it booted"
assert_eq "$(stops)" 1 "runs the stop line once"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "a second stop finds nothing to stop"
assert_eq "$(stops)" 1 "and runs no stop line"
reap

new_sandbox "a mark an earlier pass left is dropped when its server is found answering"
pass_stop_line
: > "$(git -C "$WT" rev-parse --absolute-git-dir)/kit-server.pass"
: > "$SANDBOX/up"
for_pass
assert_eq "$OUT_LINE" "$(printf 'answering\thttp://localhost:3000/')" "uses the server already answering"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "does not stop it"
assert_eq "$(stops)" 0 "runs no stop line"
reap

new_sandbox "a stop line that fails keeps the mark for a later stop"
pass_stop_line
for_pass
export FAKE_STOP_EXIT=3
for_pass stop
unset FAKE_STOP_EXIT
assert_eq "$CODE" 9 "exits 9"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "stop-failed" "says the stop failed"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'stopped\thttp://localhost:3000/')" "a later stop still runs it"
reap

new_sandbox "a stop that leaves the URL answering keeps the mark"
pass_stop_line
for_pass
cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
echo "stopping" >> "$SANDBOX/stops"
exit 0
SH
for_pass stop
assert_eq "$CODE" 8 "exits 8"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "still-answering" "says it still answers"
pass_stop_line
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'stopped\thttp://localhost:3000/')" "a later stop runs the line again"
reap

new_sandbox "a later pass never stops the server an earlier pass left"
pass_stop_line
git -C "$WT" -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m base
LINKED="$SANDBOX/linked"
git -C "$WT" worktree add -q --detach "$LINKED"
git -C "$WT" worktree lock --reason "kit:ship #42 since earlier" "$LINKED"
OUT_LINE="$("$SCRIPT" --server fake-server --url "http://localhost:3000/" --remove "" \
  --stop fake-stop --branch 42-feature --path "$LINKED" --wait 2)"
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3000/')" "the earlier pass boots"
git -C "$WT" worktree unlock "$LINKED"
git -C "$WT" worktree lock --reason "kit:ship #42 since later" "$LINKED"
OUT_LINE="$("$SCRIPT" stop --url "http://localhost:3000/" --stop fake-stop \
  --branch 42-feature --path "$LINKED" --wait 2)"
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "the later pass finds nothing of its own"
assert_eq "$(stops)" 0 "and runs no stop line"
git -C "$WT" worktree unlock "$LINKED"
reap

# A computed address: `fake-url` is the project's url-command, run in the
# worktree with the placeholders replaced, and prints the address on stdout.
url_command() { # stdout-line [exit]
  cat > "$SANDBOX/bin/fake-url" <<SH
#!/usr/bin/env bash
printf '%s|%s\n' "\$PWD" "\$*" >> "\$SANDBOX/urls"
printf '%s' "$1"
echo "noise on stderr" >&2
exit ${2:-0}
SH
  chmod +x "$SANDBOX/bin/fake-url"
}

new_sandbox "a url-command's address is the one asked and booted at"
url_command $'\r\n  http://localhost:3042/  \r\nignored\n'
OUT_LINE="$("$SCRIPT" --server fake-server --url-command "fake-url <branch>" --remove "just del <branch>" \
  --branch 42-feature --path "$WT")"; CODE=$?
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3042/')" "boots at the address the command printed"
assert_eq "$(cat "$SANDBOX/urls")" "$WT|42-feature" "runs the command in the worktree with placeholders replaced"
assert_eq "$(sort -u "$SANDBOX/asked")" "http://localhost:3042/" "asks that address and no other"
reap

new_sandbox "a pass's own boot and stop find a url-command's address"
pass_stop_line
url_command "http://localhost:3042/"
OUT_LINE="$("$SCRIPT" --server fake-server --url-command fake-url --remove "" \
  --stop fake-stop --branch 42-feature --path "$WT" --wait 2)"
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3042/')" "the pass boots there"
OUT_LINE="$("$SCRIPT" stop --url-command fake-url --stop fake-stop \
  --branch 42-feature --path "$WT" --wait 2)"
assert_eq "$OUT_LINE" "$(printf 'stopped\thttp://localhost:3042/')" "and stops what it booted there"
reap

new_sandbox "a url-command that fails boots nothing and names itself"
url_command "http://localhost:3042/" 3
OUT_LINE="$("$SCRIPT" --server fake-server --url-command "fake-url <branch>" --remove "just del <branch>" \
  --branch 42-feature --path "$WT")"; CODE=$?
assert_eq "$CODE" 10 "exits 10"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "no-url" "says it has no address"
case "$OUT_LINE" in *"fake-url 42-feature"*) ok "names the command" ;; *) bad "names the command: $OUT_LINE" ;; esac
assert_eq "$(boots)" 0 "boots nothing"
reap

new_sandbox "a url-command that prints nothing boots nothing"
url_command ""
OUT_LINE="$("$SCRIPT" --server fake-server --url-command fake-url --remove "just del <branch>" \
  --branch 42-feature --path "$WT")"; CODE=$?
assert_eq "$CODE" 10 "exits 10"
assert_eq "$(printf '%s' "$OUT_LINE" | cut -f1)" "no-url" "says it has no address"
assert_eq "$(boots)" 0 "boots nothing"
reap

new_sandbox "a pass's stop asks no command, using the address its boot recorded"
pass_stop_line
url_command "http://localhost:3042/"
"$SCRIPT" --server fake-server --url-command fake-url --remove "" \
  --stop fake-stop --branch 42-feature --path "$WT" --wait 2 >/dev/null
url_command "" 1
: > "$SANDBOX/urls"
OUT_LINE="$("$SCRIPT" stop --url-command fake-url --stop fake-stop \
  --branch 42-feature --path "$WT" --wait 2)"
assert_eq "$OUT_LINE" "$(printf 'stopped\thttp://localhost:3042/')" "stops at the recorded address"
assert_eq "$(grep -c . "$SANDBOX/urls")" 0 "without running the url-command"
reap

new_sandbox "url wins over url-command"
url_command "http://localhost:3042/"
OUT_LINE="$("$SCRIPT" --server fake-server --url "http://localhost:3000/" --url-command fake-url \
  --remove "just del <branch>" --branch 42-feature --path "$WT")"
assert_eq "$OUT_LINE" "$(printf 'booted\thttp://localhost:3000/')" "boots at the url"
assert_eq "$(cat "$SANDBOX/urls" 2>/dev/null)" "" "and never runs the command"
reap

# A server that took the connection but has not replied: curl connects, then
# times out — exit 28 with a connect time — until $SANDBOX/slow goes.
slow_listener() {
  : > "$SANDBOX/slow"
  cat > "$SANDBOX/bin/curl" <<'SH'
#!/usr/bin/env bash
w=""; for a in "$@"; do [ "$a" = -w ] && w=1; done
if [ -e "$SANDBOX/slow" ]; then
  n=$(( $(cat "$SANDBOX/probes" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$SANDBOX/probes"
  [ "$n" -ge "${SLOW_FOR:-1000}" ] && { rm -f "$SANDBOX/slow"; : > "$SANDBOX/up"; }
  [ -z "$w" ] || printf '0.000412'; exit 28
fi
[ -e "$SANDBOX/up" ] || { [ -z "$w" ] || printf '0.000000'; exit 7; }
exit 0
SH
  chmod +x "$SANDBOX/bin/curl"
}

new_sandbox "a pass finding a slow listener boots nothing, marks nothing, and stops nothing"
pass_stop_line
slow_listener
export SLOW_FOR=3
for_pass
unset SLOW_FOR
assert_eq "$OUT_LINE" "$(printf 'answering\thttp://localhost:3000/')" "says it already answers once the listener replies"
assert_eq "$(boots)" 0 "launches no server line"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "its stop finds nothing of the pass's"
assert_eq "$(cat "$SANDBOX/stops" 2>/dev/null)" "" "and never runs the stop line"
reap

new_sandbox "a listener that never replies is not-answering, and still not the pass's"
pass_stop_line
slow_listener
for_pass
assert_eq "$CODE" 4 "exits 4"
assert_eq "$(boots)" 0 "launches no server line"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "its stop finds nothing of the pass's"
reap

new_sandbox "a server line that exits non-zero before anything answers leaves no mark"
pass_stop_line
cat > "$SANDBOX/bin/fake-server" <<'SH'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >> "$SANDBOX/boots"
echo "A server is already running"
( sleep 1; : > "$SANDBOX/up" ) &
exit 1
SH
for_pass
assert_eq "$OUT_LINE" "$(printf 'answering\thttp://localhost:3000/')" "says it answers, not that it booted"
for_pass stop
assert_eq "$OUT_LINE" "$(printf 'none\thttp://localhost:3000/')" "its stop finds nothing of the pass's"
assert_eq "$(cat "$SANDBOX/stops" 2>/dev/null)" "" "and never runs the stop line"
reap

new_sandbox "a missing argument is a usage error"
OUT_LINE="$("$SCRIPT" --server fake-server --branch b --path "$WT" 2>/dev/null)"; CODE=$?
assert_eq "$CODE" 2 "exits 2 without --url"
reap

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
