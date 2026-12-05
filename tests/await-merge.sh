#!/usr/bin/env bash
set -uo pipefail

# The wait `kit:ticket-loop` `land` blocks on, with `gh` stubbed on PATH so the
# PR's state is a fixture rather than a network call.
#
# The properties that matter are the outcome each state ends on and the order
# they are read in. An auto-merge the operator turned off has to end the wait
# before a conflict is acted on, or a pass integrates into a PR somebody just
# held (#196). And a PR GitHub has not finished computing has to keep the wait
# going rather than read as clean or as conflicting.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/agent-scripts/await-merge.sh"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
  esac
}

assert_lacks() { # haystack needle label
  case "$1" in
    *"$2"*) bad "$3"; printf '       expected NOT to find: %s\n' "$2" >&2 ;;
    *)      ok "$3" ;;
  esac
}

assert_status() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; printf '       exit status %s, expected %s\n' "$1" "$2" >&2; fi
}

assert_at_most() { # actual ceiling label
  if [ "$1" -le "$2" ]; then ok "$3"
  else bad "$3"; printf '       was %s, expected at most %s\n' "$1" "$2" >&2; fi
}

new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  GH_FIXTURES="$SANDBOX/fixtures"
  mkdir -p "$GH_FIXTURES" "$SANDBOX/bin"

  # The stub answers `gh pr view` with what its `--jq` would leave on stdout:
  # `<state> <mergeable> <mergeStateStatus> <armed>`. A `pr.at` fixture
  # replaces it once the PR has been read `pr.atN` times — "turns conflicting
  # on a later poll" without depending on wall-clock luck. Every other call is
  # recorded, so a case can assert the wait wrote nothing to the PR.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
if [ "$1" = "repo" ]; then echo "owner/repo"; exit 0; fi
if [ "$1" = "pr" ] && [ "$2" = "view" ]; then
  n=$(( $(cat "$GH_FIXTURES/pr.count" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$GH_FIXTURES/pr.count"
  if [ -f "$GH_FIXTURES/pr.at" ] && [ "$n" -ge "$(cat "$GH_FIXTURES/pr.atN")" ]; then
    cat "$GH_FIXTURES/pr.at"; exit 0
  fi
  cat "$GH_FIXTURES/pr"; exit 0
fi
printf '%s\n' "$*" >> "$GH_FIXTURES/writes"
exit 0
GH
  chmod +x "$SANDBOX/bin/gh"
  export GH_FIXTURES
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

end_sandbox() {
  PATH="$ORIG_PATH"
  rm -rf "$SANDBOX"
}

pr()    { echo "$*" > "$GH_FIXTURES/pr"; }
pr_at() { local n="$1"; shift; echo "$n" > "$GH_FIXTURES/pr.atN"; echo "$*" > "$GH_FIXTURES/pr.at"; }
writes() { cat "$GH_FIXTURES/writes" 2>/dev/null; }

run() { # extra args -> sets OUT and STATUS
  OUT="$("$SCRIPT" 464 --repo owner/repo --poll-seconds 1 "$@" 2>&1)"
  STATUS=$?
}

new_sandbox "a merged PR ends the wait at once"
pr MERGED UNKNOWN UNKNOWN false
SECONDS=0
run --ceiling-seconds 20
assert_status "$STATUS" 0           "exits 0"
assert_has "$OUT" "outcome: merged"  "reports merged"
assert_at_most "$SECONDS" 5          "does not poll to the ceiling"
end_sandbox

new_sandbox "a PR that merges on a later poll"
pr OPEN MERGEABLE BLOCKED true
pr_at 3 MERGED UNKNOWN UNKNOWN false
run --ceiling-seconds 20
assert_has "$OUT" "outcome: merged" "picks up the merge once it lands"
end_sandbox

new_sandbox "a closed PR"
pr CLOSED UNKNOWN UNKNOWN false
run --ceiling-seconds 20
assert_has "$OUT" "outcome: closed" "reports closed"
end_sandbox

new_sandbox "a PR that turns conflicting"
pr OPEN MERGEABLE BLOCKED true
pr_at 2 OPEN CONFLICTING DIRTY true
run --ceiling-seconds 20
assert_has "$OUT" "outcome: conflicting"  "reports conflicting"
assert_has "$OUT" "merge state: DIRTY"    "names the merge state"
assert_status "$STATUS" 0                 "exits 0"
end_sandbox

new_sandbox "auto-merge turned off ends the wait"
pr OPEN MERGEABLE CLEAN false
run --ceiling-seconds 20
assert_has "$OUT" "outcome: auto-merge off" "reports auto-merge off"
end_sandbox

new_sandbox "auto-merge off wins over a conflict"
# An operator who disarmed the PR has held it. Reporting the conflict first
# would send the pass to integrate into a PR somebody just took back.
pr OPEN CONFLICTING DIRTY false
run --ceiling-seconds 20
assert_has "$OUT" "outcome: auto-merge off"   "reads the disable first"
assert_lacks "$OUT" "outcome: conflicting"    "does not report the conflict as the outcome"
end_sandbox

new_sandbox "a mergeable armed PR waits out the ceiling"
pr OPEN MERGEABLE BLOCKED true
run --ceiling-seconds 2
assert_has "$OUT" "outcome: timeout"      "reports the wait ran out"
assert_has "$OUT" "merge state: BLOCKED"  "names the merge state it was left in"
assert_status "$STATUS" 0                 "a timeout is not a failure"
end_sandbox

new_sandbox "a mergeability GitHub has not computed keeps the wait going"
pr OPEN UNKNOWN UNKNOWN true
run --ceiling-seconds 2
assert_has "$OUT" "outcome: timeout" "UNKNOWN is neither clean nor conflicting"
end_sandbox

new_sandbox "the wait writes nothing to the PR"
pr OPEN MERGEABLE BLOCKED true
pr_at 2 OPEN CONFLICTING DIRTY true
run --ceiling-seconds 20
assert_lacks "$(writes)" "merge"  "never arms, merges or updates the branch"
assert_lacks "$(writes)" "edit"   "never edits the PR"
end_sandbox

new_sandbox "no PR argument"
OUT="$("$SCRIPT" 2>&1)"; STATUS=$?
assert_status "$STATUS" 1 "usage error exits non-zero"
assert_has "$OUT" "error" "says what was wrong"
end_sandbox

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ] || exit 1
