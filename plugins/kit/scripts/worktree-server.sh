#!/usr/bin/env bash
# Make the server a project declares for one worktree answer at its declared
# URL, booting it only when nothing is there. Prints one tab-separated
# record and never prompts; kit:worktree-conventions decides whether a pass may
# boot at all. The trap is a second server: booting without asking first leaves
# two processes contending for one URL.
#
#   worktree-server.sh [stop] --server LINE (--url URL | --url-command LINE)
#                      --remove LINE [--stop LINE] --branch BRANCH --path PATH
#                      [--wait SECONDS]
#
# --url-command is the project's `url-command` line, for an address it computes
# rather than writes down: run in the worktree, called as `server` is, and the
# first non-empty line it prints is the address. --url wins where both are given.
# A pass's boot records the address in its mark, so its stop asks no command.
#
# --remove is the project's `remove` line, passed so an empty one refuses here:
# remove is the only teardown the kit runs for a server that lives as long as
# its worktree, so one booted without it is a process nothing will ever stop.
# It is never called.
#
# --stop is the project's `stop` line, and passing it — empty when none is
# declared — makes the boot the pass's own: a pass that must leave nothing
# running needs `stop` rather than `remove`, and an empty one refuses. A boot
# that starts a server marks it with the worktree's lease, which names the pass
# holding it; finding one already there clears any mark. `stop` runs the `stop` line
# only where the mark carries the lease standing now, so a later pass never
# stops what an earlier one left, and keeps the mark until the URL stops
# answering, so a stop that did not take is tried again. kit:worktree-conventions
# says why.
#
# A server already there is used and left alone, answering or not: the trap is
# stopping a person's server that was only slow. One that accepts the probe but
# does not reply in time is listening, so nothing is launched. One not yet
# listening cannot be told from no server by its address, so the line is
# launched — and where it exits non-zero before anything answers, it started
# nothing, and the boot leaves no mark. A start command that exits 0 on a
# running server is the gap left: from outside, it looks like one that started
# a server and daemonized.
#
# Records, and exit codes:
#   answering<TAB>url              0  something already answers, or the server line
#                                     refused and then it did; nothing booted
#   booted<TAB>url                 0  booted, and it answered within --wait
#   not-answering<TAB>url<TAB>log  4  booted, or found a listener, but nothing
#                                     answered within --wait
#   not-started<TAB>reason         5  the server line did not parse or run
#   no-remove<TAB>reason           6  no remove declared; nothing asked or booted
#   no-stop<TAB>reason             7  a pass's boot or stop with no stop declared
#   stopped<TAB>url                0  stop: ran the stop line; nothing answers
#   none<TAB>url                   0  stop: this pass started no server here
#   still-answering<TAB>url<TAB>log 8 stop: ran the stop line; the URL still answers
#   stop-failed<TAB>reason         9  stop: the stop line did not parse or run
#   no-url<TAB>reason             10  the url-command gave no address; nothing booted
#   (usage on stderr)              2
#
# Any HTTP response is an answer, a 500 included: the server is up, and what it
# serves is the caller's to judge.
set -uo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/declared-call.sh"

server="" url="" url_command="" remove="" remove_given="" stop="" stop_given="" branch="" path="" wait=120
mode=boot
[ "${1:-}" = stop ] && { mode=stop; shift; }

while [ $# -gt 0 ]; do
  case "$1" in
    --server) server="$2"; shift 2 ;;
    --remove) remove="$2"; remove_given=1; shift 2 ;;
    --stop)   stop="$2"; stop_given=1; shift 2 ;;
    --url)    url="$2"; shift 2 ;;
    --url-command) url_command="$2"; shift 2 ;;
    --branch) branch="$2"; shift 2 ;;
    --path)   path="$2"; shift 2 ;;
    --wait)   wait="$2"; shift 2 ;;
    *) echo "worktree-server: unknown argument: $1" >&2; exit 2 ;;
  esac
done

usage() { echo "worktree-server: $1" >&2; exit 2; }
[ -n "$url" ] || [ -n "$url_command" ] || usage "--url or --url-command is required"
[ -z "$url" ] || url_command=""
for required in branch path; do
  [ -n "${!required}" ] || usage "--$required is required"
done
[ "$mode" = stop ] || [ -n "$server" ] || usage "--server is required"
[ "$mode" = boot ] || [ -n "$stop_given" ] || usage "stop needs --stop, empty when none is declared"

if [ "$mode" = boot ] && [ -z "$stop_given" ]; then
  [ -n "$remove_given" ] || usage "--remove is required, empty when none is declared"
  if [ -z "$remove" ]; then
    printf 'no-remove\tthis project declares a worktree server but no remove, so nothing would stop it\n'
    exit 6
  fi
fi

no_stop() {
  printf 'no-stop\tthis project declares a worktree server but no stop in ## Worktrees, so a pass could not stop one it booted\n'
  exit 7
}

# The worktree's own git directory, not its tree: the log and the lock there are
# never tracked, never show in `git status`, and go when the worktree does.
if ! gitdir="$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)"; then
  printf 'not-started\t%s is not a git worktree\n' "$path"
  exit 5
fi
log="$gitdir/kit-server.log"
lock="$gitdir/kit-server.lock"
mark="$gitdir/kit-server.pass"
exited="$gitdir/kit-server.exit"

# The address, written down or computed. Only a boot asks the command: a pass's
# stop reads the address its boot recorded.
if [ -z "$url_command" ]; then
  url="$(declared_text "$url" "$branch" "$path")"
elif [ "$mode" = boot ]; then
  if ! declared_argv "$url_command" "$branch" "$path"; then
    printf 'no-url\turl-command line could not be parsed: %s\n' "$url_command"
    exit 10
  fi
  if ! printed="$(cd "$path" && "${DECLARED_ARGV[@]}" 2>>"$log" </dev/null)"; then
    printf 'no-url\t%s exited non-zero; its output is in %s\n' "${DECLARED_ARGV[*]}" "$log"
    exit 10
  fi
  url="$(printf '%s\n' "$printed" | awk '{ gsub(/^[ \t\r]+|[ \t\r]+$/, "") } length { print; exit }')"
  if [ -z "$url" ]; then
    printf 'no-url\t%s printed no address\n' "${DECLARED_ARGV[*]}"
    exit 10
  fi
fi

# The lock reason git holds for this worktree: the lease of the pass in it, or
# nothing where none is held.
top="$(git -C "$path" rev-parse --show-toplevel)"
lease="$(git -C "$path" worktree list --porcelain | awk -v wt="worktree $top" '
  $0 == wt { here = 1; next }
  /^worktree / { here = 0 }
  here && /^locked/ { sub(/^locked ?/, ""); print; exit }')"

# Held from the first probe to the last poll, so a second caller asks the URL
# only once the first has booted or given up — and finds its server. Probing
# outside it lets two callers both see nothing and boot one each. No holder
# outlives its own --wait, so a lock older than that was left by one that died.
# Taken by bash's own exclusive create, not `mkdir`: an external mkdir is
# whichever coreutils the host ships, and on ubuntu-26.04 two overlapping
# callers both got past it. `rm -rf` still clears a directory lock an older
# copy of this script left.
lock_deadline=$((SECONDS + wait + 5))
until ( set -o noclobber; : > "$lock" ) 2>/dev/null; do
  [ "$SECONDS" -lt "$lock_deadline" ] || { rm -rf "$lock"; continue; }
  sleep 0.2
done
trap 'rm -f "$lock"' EXIT

answers() { curl -s -o /dev/null --max-time 2 "$url"; }

# What the address says: `up` for any HTTP response; `listening` where the
# connection was made but no reply came in time (timeout, empty reply, receive
# failure); `down` for everything else — refused, unresolvable, never connected.
probe() {
  local connected code
  connected="$(curl -s -o /dev/null -w '%{time_connect}' --max-time 2 "$url" 2>/dev/null)"
  code=$?
  [ "$code" -eq 0 ] && { echo up; return; }
  case "$code" in
    28|52|56) awk -v t="${connected:-0}" 'BEGIN { exit !(t + 0 > 0) }' && { echo listening; return; } ;;
  esac
  echo down
}

# Non-zero once the launched server line has exited non-zero: it started nothing.
refused() { [ -s "$exited" ] && [ "$(cat "$exited")" != 0 ]; }

# 0 once the URL is `up` or `down`, as asked, within --wait.
wait_for() {
  local deadline=$((SECONDS + wait)) now
  while [ "$SECONDS" -lt "$deadline" ]; do
    answers && now=up || now=down
    [ "$now" = "$1" ] && return 0
    sleep 0.2
  done
  return 1
}

if [ "$mode" = stop ]; then
  [ -e "$mark" ] && [ "$(sed -n 1p "$mark")" = "$lease" ] || { printf 'none\t%s\n' "$url"; exit 0; }
  recorded="$(sed -n 2p "$mark")"
  url="${recorded:-$url}"
  [ -n "$stop" ] || no_stop   # the declaration lost `stop` since the boot
  if ! declared_argv "$stop" "$branch" "$path"; then
    printf 'stop-failed\tstop line could not be parsed: %s\n' "$stop"
    exit 9
  fi
  if ! (cd "$path" && "${DECLARED_ARGV[@]}") >>"$log" 2>&1 </dev/null; then
    printf 'stop-failed\t%s exited non-zero; its output is in %s\n' "${DECLARED_ARGV[0]}" "$log"
    exit 9
  fi
  if wait_for down; then
    rm -f "$mark"
    printf 'stopped\t%s\n' "$url"
    exit 0
  fi
  printf 'still-answering\t%s\t%s\n' "$url" "$log"
  exit 8
fi

found="$(probe)"
if [ "$found" = up ]; then
  rm -f "$mark"
  printf 'answering\t%s\n' "$url"
  exit 0
fi
if [ "$found" = listening ]; then
  rm -f "$mark"
  if wait_for up; then
    printf 'answering\t%s\n' "$url"
    exit 0
  fi
  printf 'not-answering\t%s\t%s\n' "$url" "$log"
  exit 4
fi

[ -z "$stop_given" ] || [ -n "$stop" ] || no_stop

if ! declared_argv "$server" "$branch" "$path"; then
  printf 'not-started\tserver line could not be parsed: %s\n' "$server"
  exit 5
fi

# A new session, so the server is not in the calling shell's process group and
# outlives the pass that booted it — which is the whole point of booting it. A
# waiter forked into that session launches the line and records how it exited,
# which is how a boot learns that the line refused because a server was there.
rm -f "$exited"
if ! reason="$(python3 -c '
import os, subprocess, sys
cwd, log, exited, argv = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
r, w = os.pipe()
if os.fork():
    os.close(w)
    reason = os.read(r, 4096).decode()
    print(reason, end="")
    sys.exit(1 if reason else 0)
os.close(r)
os.setsid()
devnull = os.open(os.devnull, os.O_RDWR)
for fd in (0, 1, 2):
    os.dup2(devnull, fd)
try:
    with open(log, "ab") as out:
        server = subprocess.Popen(argv, cwd=cwd, stdin=subprocess.DEVNULL,
                                  stdout=out, stderr=subprocess.STDOUT)
except OSError as e:
    os.write(w, str(e.strerror or e).encode() or b"failed")
    os._exit(1)
os.close(w)
code = server.wait()
with open(exited, "w") as f:
    f.write("%d\n" % code)
os._exit(0)
' "$path" "$log" "$exited" "${DECLARED_ARGV[@]}" 2>&1)"; then
  printf 'not-started\t%s: %s\n' "${DECLARED_ARGV[0]}" "$reason"
  exit 5
fi
[ -z "$stop_given" ] || printf '%s\n%s\n' "$lease" "$url" > "$mark"

# Up, or given up on — and where the line refused first, what answers is not
# the pass's, so its mark goes.
deadline=$((SECONDS + wait))
while ! answers && [ "$SECONDS" -lt "$deadline" ]; do sleep 0.2; done
answers && now=up || now=down
if refused; then
  rm -f "$mark"
  [ "$now" = up ] && { printf 'answering\t%s\n' "$url"; exit 0; }
fi
if [ "$now" = up ]; then
  printf 'booted\t%s\n' "$url"
  exit 0
fi

printf 'not-answering\t%s\t%s\n' "$url" "$log"
exit 4
