#!/usr/bin/env bash
set -uo pipefail

# C2: an operator running the runner finds no mode that drains an observation
# store. The runner's other modes behave as before.
#
# The runner is run against a throwaway repository whose main checkout holds a
# store with a record waiting on a ticket, with `claude` and `gh` stubbed on
# PATH. Whether the runner refuses an old drain flag or ignores it is the
# implementer's call; either way it must file nothing from the store and leave
# the store as it found it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/ship-startable.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
current=""
ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | tail -n 25 | sed 's/^/         /' >&2 ;;
  esac
}

assert_lacks() { # haystack needle label
  case "$1" in
    *"$2"*) bad "$3"; printf '       expected NOT to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | tail -n 25 | sed 's/^/         /' >&2 ;;
    *)      ok "$3" ;;
  esac
}

assert_eq() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; printf '       expected: %s\n       actual:   %s\n' "$2" "$1" >&2; fi
}

# A record as the store held it, waiting on a ticket — the kind a drain filed.
RECORD='{"v": 3, "id": "readme-says-hello-where-it-should-say-goodbye", "at": "2026-12-05", "by": "kit:grilling", "ctx": {"repo": null, "issue": null, "branch": "main", "pr": null}, "claim": "README says hello where it should say goodbye", "who": "agent", "affected": "an agent reads the wrong thing", "check": "grep -c hello README.md", "witness": "1", "surfaced": "a pass saw it", "action": "a ticket that changes the README greeting", "waiting": "ticket", "decision": "change it to goodbye"}'

new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  MAIN="$SANDBOX/main"

  git init -q "$MAIN"
  git -C "$MAIN" symbolic-ref HEAD refs/heads/main
  git -C "$MAIN" config user.email test@example.com
  git -C "$MAIN" config user.name "Test"
  echo hello > "$MAIN/README.md"
  git -C "$MAIN" add -A
  git -C "$MAIN" commit -qm initial

  mkdir -p "$MAIN/.claude" "$SANDBOX/bin"
  printf '%s\n' "$RECORD" > "$MAIN/.claude/observations.jsonl"
  echo ".claude/observations.jsonl" >> "$MAIN/.git/info/exclude"

  REPLY_FILE="$SANDBOX/list-reply.txt"
  CALLS="$SANDBOX/claude-calls.log"
  GH_CALLS="$SANDBOX/gh-calls.log"
  SESSIONS="$SANDBOX/sessions"
  PR_LIST_FIXTURE="$SANDBOX/pr-list.json"
  : > "$CALLS"; : > "$GH_CALLS"
  echo '[]' > "$PR_LIST_FIXTURE"

  # Answers `/kit:list` from the fixture, a filing request with an issue number,
  # and anything else with a token line. A `--bg` launch is reported done at once.
  cat > "$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
if [ "${1-}" = agents ]; then
  sep=""; printf '['
  if [ -f "$SESSIONS" ]; then
    while IFS= read -r n; do
      printf '%s{"name": "%s", "state": "done"}' "$sep" "$n"; sep=", "
    done < "$SESSIONS"
  fi
  echo ']'
  exit 0
fi
[ "${1-}" = stop ] && exit 0
mode="" prompt="" name=""
while [ $# -gt 0 ]; do
  case "$1" in
    -p)     prompt="$2"; mode=p; shift 2 ;;
    --bg)   mode=bg; shift ;;
    --name) name="$2"; shift 2 ;;
    --settings|--model|--plugin-dir|--permission-mode|--add-dir|--append-system-prompt) shift 2 ;;
    *)      prompt="$1"; shift ;;
  esac
done
echo "$mode $prompt" >> "$CALLS"
case "$prompt" in
  */kit:list*) cat "$REPLY_FILE" ;;
  *--reply\ *)
    r="$(printf '%s\n' "$prompt" | sed -n 's/.*--reply \([^ ]*\).*/\1/p')"
    [ -n "$r" ] && echo "filed: 90" > "$r" ;;
  *) echo "ship-ticket stub ran" ;;
esac
[ "$mode" = bg ] && echo "$name" >> "$SESSIONS"
exit 0
CLAUDE
  chmod +x "$SANDBOX/bin/claude"

  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_CALLS"
case "$*" in
  *"pr list --state all"*) cat "$PR_LIST_FIXTURE" ;;
  *--json*)                echo '[]' ;;
  *)                       : ;;
esac
GH
  chmod +x "$SANDBOX/bin/gh"

  export REPLY_FILE CALLS GH_CALLS SESSIONS PR_LIST_FIXTURE
  export SHIP_STARTABLE_MIN_SECONDS=0
  export SHIP_STARTABLE_BG_POLL=0
  export PATH="$SANDBOX/bin:$ORIG_PATH"
  export HOME="$SANDBOX"
}

end_sandbox() {
  PATH="$ORIG_PATH"
  HOME="$ORIG_HOME"
  [ -n "${SANDBOX:-}" ] && rm -rf "$SANDBOX"
}

reply() { cat > "$REPLY_FILE"; }
pr_list() { cat > "$PR_LIST_FIXTURE"; }
store() { cat "$MAIN/.claude/observations.jsonl" 2>/dev/null; }

run() { # args... -> the runner against $MAIN with stdin closed, and its status
  "$SCRIPT" "$@" --repo "$MAIN" --max 1 --poll-seconds 1 </dev/null 2>&1
}

# ========================================================================
# Change · no mode drains an observation store
# ========================================================================

current="the runner's usage"
echo "==> $current"
usage="$("$SCRIPT" </dev/null 2>&1)"
assert_has "$usage" "usage" "running it with no label prints its usage"
case "$(printf '%s' "$usage" | tr '[:upper:]' '[:lower:]')" in
  *observ*) bad "the usage offers no observation mode"
            printf '       in:\n%s\n' "$usage" | sed 's/^/         /' >&2 ;;
  *)        ok "the usage offers no observation mode" ;;
esac

current="the runner's own description"
echo "==> $current"
found="$(grep -niE 'observations?\b|observe\.sh|/kit:observe|drains? the .*store' "$SCRIPT" | head -n 10)"
if [ -z "$found" ]; then ok "the runner describes no observation store or drain"
else bad "the runner describes no observation store or drain"
  printf '%s\n' "$found" | sed 's/^/         /' >&2; fi

new_sandbox "a drained label asked to drain the store files nothing from it"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
before="$(store)"
out="$(run bug --observations)"
assert_lacks "$(cat "$CALLS")" "/kit:observe" "no session is started to file a record"
assert_lacks "$(cat "$CALLS")" "--reply" "no filing reply is asked for"
assert_lacks "$(cat "$CALLS")" "/kit:ship-ticket" "nothing is shipped from the store"
assert_lacks "$out" "readme-says-hello" "the run reports no record"
assert_lacks "$out" "records remaining" "the summary counts no store"
assert_eq "$(store)" "$before" "the store is left as it was"
end_sandbox

# ========================================================================
# Keep · the runner's other modes behave as before
# ========================================================================

new_sandbox "an empty line is the quiet nothing-startable path"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(run bug)"
assert_lacks "$out" "taking #" "nothing is taken"
assert_has "$out" "done: nothing startable" "the run ends saying nothing was startable"
assert_lacks "$(cat "$CALLS")" "/kit:observe" "and files nothing"
end_sandbox

new_sandbox "a startable ticket is shipped and its PR found"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52,58
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","headRefName":"stop-swallowing-the-409",
  "closingIssuesReferences":[{"number":52}]}]
J
out="$(run bug)"
assert_has "$out" "taking #52" "the lowest number on the line is taken"
assert_has "$(cat "$CALLS")" "/kit:ship-ticket 52" "it is shipped by number"
assert_has "$out" "shipped #52 as PR #61" "the PR is found by its closing link"
end_sandbox

new_sandbox "--bg ships the ticket as a background session"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","closingIssuesReferences":[{"number":52}]}]
J
out="$(run bug --bg)"
assert_has "$(grep '/kit:ship-ticket 52' "$CALLS")" "bg " "the ship call is a background session"
assert_lacks "$(grep '/kit:list' "$CALLS")" "bg " "the list call is not"
assert_has "$out" "shipped #52 as PR #61" "the PR is found"
end_sandbox

current="an unknown option"
echo "==> $current"
"$SCRIPT" bug --no-such-option </dev/null >/dev/null 2>&1
assert_eq "$?" "2" "is refused with status 2"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
