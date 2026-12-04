#!/usr/bin/env bash
set -uo pipefail

# C4: the kit still derives no port or hostname — the address it uses is the
# one the project gives. Asserted on the worktree server's boot with `curl`
# stubbed on PATH, recording every address asked, and on the kit's own
# statement of the rule.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# `curl` records each address it is asked in $SANDBOX/asked and answers only
# while the pid in $SANDBOX/up is alive. `fake-server` raises it and stays in
# the foreground; `fake-stop` stops it.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree"
  mkdir -p "$SANDBOX/bin"
  git init -q "$WT"
  : > "$SANDBOX/asked"
  export SANDBOX

  cat > "$SANDBOX/bin/curl" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in http*) echo "$a" >> "$SANDBOX/asked" ;; esac; done
[ -s "$SANDBOX/up" ] && kill -0 "$(cat "$SANDBOX/up")" 2>/dev/null || exit 7
exit 0
SH
  cat > "$SANDBOX/bin/fake-server" <<'SH'
#!/usr/bin/env bash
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

only_asked() { # url — every address the script asked is the one given
  local other
  other="$(grep -vxF "$1" "$SANDBOX/asked")"
  if [ -s "$SANDBOX/asked" ] && [ -z "$other" ]; then
    ok "asked only $1"
  else
    bad "asked only $1 (also asked: ${other:-nothing at all})"
  fi
}

# An address no kit default would produce: an odd port, a literal IP, a path.
URL="http://127.0.0.9:47613/under/a/path"

new_sandbox "an attended boot asks only the address the project gives"
OUT="$("$SCRIPT" --server "fake-server" --url "$URL" --remove "just del <branch>" \
  --branch 445-feature --path "$WT" --wait 5 2>&1)"
printf '%s\n' "$OUT" | grep -qF "$URL" && ok "its record names the address given" \
  || bad "its record names the address given (got: $OUT)"
only_asked "$URL"
reap

new_sandbox "a pass's own boot and stop ask only the address the project gives"
OUT="$("$SCRIPT" --server "fake-server" --url "$URL" --remove "just del <branch>" \
  --stop "fake-stop" --branch 445-feature --path "$WT" --wait 5 2>&1)"
printf '%s\n' "$OUT" | grep -qF "$URL" && ok "the boot's record names the address given" \
  || bad "the boot's record names the address given (got: $OUT)"
OUT="$("$SCRIPT" stop --url "$URL" --stop "fake-stop" --branch 445-feature --path "$WT" --wait 5 2>&1)"
printf '%s\n' "$OUT" | grep -qF "$URL" && ok "the stop's record names the address given" \
  || bad "the stop's record names the address given (got: $OUT)"
only_asked "$URL"
reap

current="the kit's own rule"
echo "==> $current"
rule="$(grep -rhiE --include='*.md' 'derive' "$ROOT/plugins/kit/skills/worktree-conventions" "$ROOT/docs" \
  | tr -s '[:space:]' ' ' | grep -iE '\bport' | grep -iE 'host ?name')"
[ -n "$rule" ] && ok "the kit says it derives no port or hostname" \
  || bad "the kit says it derives no port or hostname"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
