#!/usr/bin/env bash
set -uo pipefail

# C1: a server already running for the worktree before an unattended pass's
# boot is still running after that pass's stop — even when it was still booting
# and did not answer the boot's first probe. The pass did not start it, so it is
# not the pass's to stop.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# A real HTTP server on a real port, so the pass sees what it would see in a
# project: `fake-server <path> <seconds>` takes the worktree's pidfile at once,
# the way `bin/rails server` does, then spends <seconds> booting before it
# listens. A second one started while the first holds the pidfile refuses and
# exits, as a second `bin/rails server` does. `fake-stop <path>` is a project's
# `stop` line: it stops the server the worktree's pidfile names.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree"
  mkdir -p "$SANDBOX/bin"
  git init -q "$WT"
  : > "$SANDBOX/boots"
  FAKE_PORT="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
  URL="http://127.0.0.1:$FAKE_PORT/"
  export SANDBOX FAKE_PORT

  cat > "$SANDBOX/bin/fake-server" <<'PY'
#!/usr/bin/env python3
import http.server, os, sys, time
path, slow = sys.argv[1], float(sys.argv[2])
with open(os.path.join(os.environ["SANDBOX"], "boots"), "a") as f:
    f.write("%d\n" % os.getpid())
pidfile = os.path.join(path, "tmp", "server.pid")
os.makedirs(os.path.dirname(pidfile), exist_ok=True)
if os.path.exists(pidfile):
    try:
        os.kill(int(open(pidfile).read()), 0)
        print("A server is already running", flush=True)
        sys.exit(1)
    except (ProcessLookupError, ValueError):
        pass
with open(pidfile, "w") as f:
    f.write(str(os.getpid()))
time.sleep(slow)
class Ok(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
    def log_message(self, *a):
        pass
http.server.HTTPServer(("127.0.0.1", int(os.environ["FAKE_PORT"])), Ok).serve_forever()
PY
  cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
pidfile="$1/tmp/server.pid"
[ -s "$pidfile" ] && kill "$(cat "$pidfile")" 2>/dev/null
rm -f "$pidfile"
exit 0
SH
  chmod +x "$SANDBOX/bin/"*
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

boot_for_pass() { # server-line → sets OUT, CODE
  OUT="$("$SCRIPT" --server "$1" --url "$URL" --remove "just del <branch>" \
    --stop "fake-stop <path>" --branch 454-feature --path "$WT" --wait 20 2>"$SANDBOX/err")"
  CODE=$?
}

stop_for_pass() { # → sets OUT, CODE
  OUT="$("$SCRIPT" stop --url "$URL" --stop "fake-stop <path>" \
    --branch 454-feature --path "$WT" 2>"$SANDBOX/err")"
  CODE=$?
}

answers() { curl -s -o /dev/null --max-time 2 "$URL"; }

alive() { kill -0 "$1" 2>/dev/null; }

reap() {
  pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null
  rm -rf "$SANDBOX"
  export PATH="$ORIG_PATH"
}

finish() {
  echo
  echo "$passed passed, $failed failed"
  [ "$failed" -eq 0 ]
}

new_sandbox "a server still booting before the pass's boot survives the pass's stop"
( fake-server "$WT" 4 >/dev/null 2>&1 & )
for _ in $(seq 50); do [ -s "$WT/tmp/server.pid" ] && break; sleep 0.1; done
before="$(cat "$WT/tmp/server.pid" 2>/dev/null)"
[ -n "$before" ] && alive "$before" && ok "a server is running before the boot" \
  || bad "a server is running before the boot"
answers && bad "the running server does not yet answer the boot's first probe" \
  || ok "the running server does not yet answer the boot's first probe"
boot_for_pass "fake-server <path> 0"
for _ in $(seq 100); do answers && break; sleep 0.1; done
stop_for_pass
if alive "$before"; then
  ok "the server running before the boot is still running after the pass's stop"
else
  bad "the server running before the boot is still running after the pass's stop (stop exit $CODE; stop stdout: $OUT)"
fi
answers && ok "the URL still answers after the pass's stop" \
  || bad "the URL still answers after the pass's stop (stop exit $CODE; stdout: $OUT)"
reap

finish
