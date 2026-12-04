#!/usr/bin/env bash
# Make the server a project declares for one worktree answer at its declared
# URL, booting it only when nothing answers there. Prints one tab-separated
# record and never prompts; kit:worktree-conventions decides whether a pass may
# boot at all. The trap is a second server: booting without asking first leaves
# two processes contending for one URL.
#
#   worktree-server.sh [stop] --server LINE --url URL --remove LINE
#                      [--stop LINE] --branch BRANCH --path PATH [--wait SECONDS]
#
# --remove is the project's `remove` line, passed so an empty one refuses here:
# remove is the only teardown the kit runs for a server that lives as long as
# its worktree, so one booted without it is a process nothing will ever stop.
# It is never called.
#
# --stop is the project's `stop` line, and passing it — empty when none is
# declared — makes the boot the pass's own: an unattended pass boots only to
# capture and must leave nothing running, so `stop` rather than `remove` is
# what it needs, and an empty one refuses. Only a boot that started a server
# marks it as the pass's. A server that already answered is never marked, and
# finding one clears a mark an earlier pass left, so the pass stops only what
# it started.
#
# `stop` runs the `stop` line only where that mark is, then waits up to --wait
# for the URL to stop answering.
#
# Records, and exit codes:
#   answering<TAB>url              0  something already answers; nothing booted
#   booted<TAB>url                 0  booted, and it answered within --wait
#   not-answering<TAB>url<TAB>log  4  booted, but nothing answered within --wait
#   not-started<TAB>reason         5  the server line did not parse or run
#   no-remove<TAB>reason           6  no remove declared; nothing asked or booted
#   no-stop<TAB>reason             7  a pass's boot or stop with no stop declared
#   stopped<TAB>url                0  stop: ran the stop line; nothing answers
#   none<TAB>url                   0  stop: this pass started no server here
#   still-answering<TAB>url<TAB>log 8 stop: ran the stop line; the URL still answers
#   stop-failed<TAB>reason         9  stop: the stop line did not parse or run
#   (usage on stderr)              2
#
# Any HTTP response is an answer, a 500 included: the server is up, and what it
# serves is the caller's to judge.
set -uo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/declared-call.sh"

server="" url="" remove="" remove_given="" stop="" stop_given="" branch="" path="" wait=120
mode=boot
[ "${1:-}" = stop ] && { mode=stop; shift; }

while [ $# -gt 0 ]; do
  case "$1" in
    --server) server="$2"; shift 2 ;;
    --remove) remove="$2"; remove_given=1; shift 2 ;;
    --stop)   stop="$2"; stop_given=1; shift 2 ;;
    --url)    url="$2"; shift 2 ;;
    --branch) branch="$2"; shift 2 ;;
    --path)   path="$2"; shift 2 ;;
    --wait)   wait="$2"; shift 2 ;;
    *) echo "worktree-server: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ "$mode" = stop ]; then required_args="url branch path"; else required_args="server url branch path"; fi
for required in $required_args; do
  [ -n "${!required}" ] || { echo "worktree-server: --$required is required" >&2; exit 2; }
done

if [ "$mode" = stop ] || [ -n "$stop_given" ]; then
  [ -n "$stop_given" ] || { echo "worktree-server: stop needs --stop, empty when none is declared" >&2; exit 2; }
else
  [ -n "$remove_given" ] || { echo "worktree-server: --remove is required, empty when none is declared" >&2; exit 2; }
  if [ -z "$remove" ]; then
    printf 'no-remove\tthis project declares a worktree server but no remove, so nothing would stop it\n'
    exit 6
  fi
fi

no_stop() {
  printf 'no-stop\tthis project declares a worktree server but no stop in ## Worktrees, so a pass could not stop one it booted\n'
  exit 7
}

url="$(declared_text "$url" "$branch" "$path")"

# The worktree's own git directory, not its tree: the log and the lock there are
# never tracked, never show in `git status`, and go when the worktree does.
if ! gitdir="$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)"; then
  printf 'not-started\t%s is not a git worktree\n' "$path"
  exit 5
fi
log="$gitdir/kit-server.log"
lock="$gitdir/kit-server.lock"
mark="$gitdir/kit-server.pass"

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

if [ "$mode" = stop ]; then
  [ -e "$mark" ] || { printf 'none\t%s\n' "$url"; exit 0; }
  [ -n "$stop" ] || no_stop
  if ! declared_argv "$stop" "$branch" "$path"; then
    printf 'stop-failed\tstop line could not be parsed: %s\n' "$stop"
    exit 9
  fi
  if ! (cd "$path" && "${DECLARED_ARGV[@]}") >>"$log" 2>&1 </dev/null; then
    printf 'stop-failed\t%s exited non-zero; its output is in %s\n' "${DECLARED_ARGV[0]}" "$log"
    exit 9
  fi
  rm -f "$mark"
  deadline=$((SECONDS + wait))
  while answers; do
    [ "$SECONDS" -lt "$deadline" ] || { printf 'still-answering\t%s\t%s\n' "$url" "$log"; exit 8; }
    sleep 0.2
  done
  printf 'stopped\t%s\n' "$url"
  exit 0
fi

if answers; then
  rm -f "$mark"
  printf 'answering\t%s\n' "$url"
  exit 0
fi

[ -z "$stop_given" ] || [ -n "$stop" ] || no_stop

if ! declared_argv "$server" "$branch" "$path"; then
  printf 'not-started\tserver line could not be parsed: %s\n' "$server"
  exit 5
fi

# A new session, so the server is not in the calling shell's process group and
# outlives the pass that booted it — which is the whole point of booting it.
if ! reason="$(python3 -c '
import subprocess, sys
cwd, log, argv = sys.argv[1], sys.argv[2], sys.argv[3:]
try:
    with open(log, "ab") as out:
        subprocess.Popen(argv, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                         stderr=subprocess.STDOUT, start_new_session=True)
except OSError as e:
    print(e.strerror or e, end="")
    sys.exit(1)
' "$path" "$log" "${DECLARED_ARGV[@]}" 2>&1)"; then
  printf 'not-started\t%s: %s\n' "${DECLARED_ARGV[0]}" "$reason"
  exit 5
fi
[ -z "$stop_given" ] || : > "$mark"

deadline=$((SECONDS + wait))
while [ "$SECONDS" -lt "$deadline" ]; do
  if answers; then
    printf 'booted\t%s\n' "$url"
    exit 0
  fi
  sleep 0.2
done

printf 'not-answering\t%s\t%s\n' "$url" "$log"
exit 4
