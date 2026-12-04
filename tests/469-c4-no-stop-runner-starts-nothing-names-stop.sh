#!/usr/bin/env bash
set -uo pipefail

# C4: where the project declares no way to stop the server, a runner pass
# starts nothing, and the PR's "Not captured" line names the missing stop
# declaration as the reason. A server booted with no stop is a process nothing
# would end; a reason that blames something else sends the reader to the wrong
# fix.
#
# A runner session can run only what the runner's grant allows, so the pass is
# played here as kit:visual-pr reads unattended, under that grant: the pass's
# own boot where the grant allows it — a refused boot taking the declared
# address as it stands — then the kit's default capture of the page, then the
# pass's own stop where the grant allows it. A record other than `answering` or
# `booted` is the page's "Not captured" line, with the reason the record gives.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERVER_SCRIPT="$ROOT/plugins/kit/scripts/worktree-server.sh"
CAPTURE="$ROOT/plugins/kit/scripts/capture-page.sh"
GRANT="$ROOT/plugins/kit/scripts/ship-settings.json"
ORIG_PATH="$PATH"
URL="http://localhost:3000/"
BRANCH="469-feature"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

# `curl` answers only while the pid in $SANDBOX/up is alive. `fake-server` is a
# project's `server` line: it records each boot in $SANDBOX/boots and its
# working directory in $SANDBOX/up-cwd, and stays in the foreground. `fake-stop`
# is a project's `stop` line. `lsof` reports the live server as the one
# listener, in the directory it was started from; `chrome` writes the image
# --screenshot names.
new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  WT="$SANDBOX/worktree" SHOTS="$SANDBOX/shots"
  mkdir -p "$SANDBOX/bin" "$SHOTS"
  git init -q "$WT"
  : > "$SANDBOX/boots"
  export SANDBOX

  cat > "$SANDBOX/bin/curl" <<'SH'
#!/usr/bin/env bash
[ -s "$SANDBOX/up" ] && kill -0 "$(cat "$SANDBOX/up")" 2>/dev/null || exit 7
exit 0
SH
  cat > "$SANDBOX/bin/fake-server" <<'SH'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >> "$SANDBOX/boots"
pwd -P > "$SANDBOX/up-cwd"
echo "$$" > "$SANDBOX/up"
sleep 30
SH
  cat > "$SANDBOX/bin/fake-stop" <<'SH'
#!/usr/bin/env bash
pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null
rm -f "$SANDBOX/up"
exit 0
SH
  cat > "$SANDBOX/bin/lsof" <<'SH'
#!/usr/bin/env bash
[ -s "$SANDBOX/up" ] && kill -0 "$(cat "$SANDBOX/up")" 2>/dev/null || exit 1
case " $* " in
  *" -t "*) cat "$SANDBOX/up" ;;
  *" -d cwd "*) printf 'p%s\nfcwd\nn%s\n' "$(cat "$SANDBOX/up")" "$(cat "$SANDBOX/up-cwd")" ;;
esac
SH
  cat > "$SANDBOX/bin/chrome" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do
  case "$a" in --screenshot=*) printf 'PNG' > "${a#--screenshot=}" ;; esac
done
exit 0
SH
  chmod +x "$SANDBOX/bin/"*
  export KIT_CHROME="$SANDBOX/bin/chrome"
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

# Every Bash(...) rule of the runner's grant under allow or deny, as a bash
# glob: a trailing ":*" is a prefix match.
rule_globs() { # allow|deny
  python3 -c '
import json, sys
for e in json.load(open(sys.argv[1]))["permissions"].get(sys.argv[2], []):
    if e.startswith("Bash(") and e.endswith(")"):
        p = e[5:-1]
        if p.endswith(":*"):
            p = p[:-2] + "*"
        print(p)
' "$GRANT" "$1"
}

# 0 when the runner's grant lets a session run the command: some allow rule
# matches it and no deny rule does.
granted() {
  local cmd="$1" glob allowed=""
  while IFS= read -r glob; do
    # shellcheck disable=SC2053
    [[ "$cmd" == $glob ]] && return 1
  done < <(rule_globs deny)
  while IFS= read -r glob; do
    # shellcheck disable=SC2053
    [[ "$cmd" == $glob ]] && allowed=1
  done < <(rule_globs allow)
  [ -n "$allowed" ]
}

# One runner pass's capture of the page, as kit:visual-pr reads it unattended.
# Sets BOOT, SHOT (an image path or a "Not captured" line) and STOP.
runner_pass() { # stop-line
  local stop_line="$1" page="" not_captured=""
  local boot_cmd="$SERVER_SCRIPT --server 'fake-server' --url '$URL' --remove '' --stop '$stop_line' --branch $BRANCH --path $WT"
  local stop_cmd="$SERVER_SCRIPT stop --url '$URL' --stop '$stop_line' --branch $BRANCH --path $WT"
  if granted "$boot_cmd"; then
    BOOT="$("$SERVER_SCRIPT" --server 'fake-server' --url "$URL" --remove '' --stop "$stop_line" \
      --branch "$BRANCH" --path "$WT" --wait 5 2>&1)"
    case "${BOOT%%$'\t'*}" in
      answering|booted) page="$(printf '%s' "$BOOT" | cut -f2)" ;;
      *) not_captured="Not captured — $(printf '%s' "$BOOT" | cut -f2-)" ;;
    esac
  else
    BOOT="(the runner's grant refuses the boot)"
    page="$URL"
  fi
  if [ -n "$page" ]; then
    SHOT="$(cd "$WT" && "$CAPTURE" "$page" "$SHOTS/page.png" 2>&1)"
  else
    SHOT="$not_captured"
  fi
  if granted "$stop_cmd"; then
    STOP="$("$SERVER_SCRIPT" stop --url "$URL" --stop "$stop_line" --branch "$BRANCH" --path "$WT" 2>&1)"
  else
    STOP="(the runner's grant refuses the stop)"
  fi
}

answers() { curl -s -o /dev/null --max-time 2 "$URL"; }

reap() { pkill -f "$SANDBOX/bin/fake-server" 2>/dev/null; rm -rf "$SANDBOX"; export PATH="$ORIG_PATH"; }

finish() {
  echo
  echo "$passed passed, $failed failed"
  [ "$failed" -eq 0 ]
}


new_sandbox "a runner pass with no stop declared starts nothing and names stop"
runner_pass ""
assert_boots=$(grep -c . "$SANDBOX/boots")
[ "$assert_boots" -eq 0 ] && ok "the pass starts nothing" \
  || bad "the pass starts nothing (servers started: $assert_boots)"
answers && bad "nothing answers at the declared address" \
  || ok "nothing answers at the declared address"
case "$SHOT" in
  "Not captured — "*) ok "the page is reported as Not captured" ;;
  *) bad "the page is reported as Not captured; got: $SHOT" ;;
esac
if printf '%s\n' "$SHOT" | grep -qE '(^|[^-[:alnum:]_])stop([^[:alnum:]_]|$)'; then
  ok "the Not captured line names the missing stop declaration"
else
  bad "expected the Not captured line to name the missing stop declaration; got: $SHOT (boot: $BOOT)"
fi
reap

finish
