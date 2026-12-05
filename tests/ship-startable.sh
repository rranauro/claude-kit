#!/usr/bin/env bash
set -uo pipefail

# Every acceptance criterion that lives in the runner is asserted here against a
# throwaway repository, with `claude` and `gh` stubbed on PATH so both the
# /kit:list reply and the PR listing are fixtures the test holds still.
#
# Each is the point rather than a convenience. One defect was that a reply
# meaning *take nothing* was read as naming a ticket, so the test that separates
# the two feeds in a reply whose prose says one thing and whose offer block says
# the other. The other was that a PR was resolved from its branch name, so the
# test that separates the two feeds in a PR whose branch carries no issue number
# and whose closing link does.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/ship-startable.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

# The billing set comes from the guard itself, so a variable added there is
# exported at the runner here without this file changing.
# shellcheck source=/dev/null
. "$ROOT/plugins/kit/scripts/subscription-auth.sh"

passed=0
failed=0
current=""

# --- assertions ---------------------------------------------------------

ok()   { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad()  { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
  esac
}

assert_lacks() { # haystack needle label
  case "$1" in
    *"$2"*) bad "$3"; printf '       expected NOT to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
    *)      ok "$3" ;;
  esac
}

assert_eq() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; printf '       expected: %s\n       actual:   %s\n' "$2" "$1" >&2; fi
}

# --- sandbox ------------------------------------------------------------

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

  REPLY_FILE="$SANDBOX/list-reply.txt"
  mkdir -p "$SANDBOX/bin"

  # Answers `/kit:list` from the fixture and anything else with a token line.
  # Every call returns at once, which clears the runner's too-fast floor only
  # because the sandbox below turns it off. A `--bg` launch does its work at once — writing
  # whichever reply file its prompt names — and `agents --json` then reports
  # every session it launched as done. Each call is logged with its launcher and
  # whether its grant may file issues, which are what the drain criteria are about.
  cat > "$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
if [ "${1-}" = agents ]; then
  sep="" ; printf '['
  if [ -f "$SESSIONS" ]; then
    while IFS= read -r n; do
      printf '%s{"name": "%s", "state": "done"}' "$sep" "$n"; sep=", "
    done < "$SESSIONS"
  fi
  echo ']'
  exit 0
fi
[ "${1-}" = stop ] && exit 0

mode="" prompt="" name="" settings="" told=no
while [ $# -gt 0 ]; do
  case "$1" in
    -p)                prompt="$2"; mode=p; shift 2 ;;
    --bg)              mode=bg; shift ;;
    --name)            name="$2"; shift 2 ;;
    --settings)        settings="$2"; shift 2 ;;
    --append-system-prompt) case "$2" in *redirect*) told=yes ;; esac; shift 2 ;;
    --model|--plugin-dir|--permission-mode|--add-dir) shift 2 ;;
    *)                 prompt="$1"; shift ;;
  esac
done
# One interpreter per call reads the whole grant: this stub runs on every call
# the runner makes, and an interpreter start per question was most of the
# test's wall time once nothing slept.
files=no denies_writes=no blanks=no write=none skips=no
if [ -n "$settings" ]; then
  read -r files denies_writes blanks write skips < <(python3 -c '
import json, os, sys
grant = json.load(open(sys.argv[1]))
allow = grant["permissions"]["allow"]
deny = grant["permissions"].get("deny", [])
env = grant.get("env", {})
yn = lambda b: "yes" if b else "no"
w = [a for a in allow if a in ("Write", "Edit") or a.startswith(("Write(", "Edit("))]
print(
    # Deny beats allow, so a grant files only with the allow and no deny.
    yn(any("gh issue create" in a for a in allow)
       and not any("gh issue create" in d for d in deny)),
    # A bare Edit deny covers Write as well, and deny beats allow, so it
    # cancels every scoped write rule the grant carries.
    yn("Edit" in deny or "Write" in deny),
    # A --bg session never sees the launcher environment, so the settings file
    # is what has to blank every one; this stub cannot prove the inheritance.
    yn(all(env.get(n) == "" for n in os.environ["KIT_BILLING_NAMES"].split())),
    "bare" if "Write" in w or "Edit" in w else ",".join(w) or "none",
    yn(env.get("SKIP_PR_REVIEW") == "1"),
)
' "$settings")
fi
# Which billing variables reached this call, by name: the runner must start
# every session on the subscription login, whatever its caller exported.
auth="$(for v in $KIT_BILLING_NAMES; do
  [ -n "${!v-}" ] && printf '%s,' "$v"; done)"
echo "$mode files-issues=$files write=$write denies-all-writes=$denies_writes told=$told auth=${auth:-none} blanks-auth=$blanks skips-review=$skips $prompt" >> "$CALLS"

after() { printf '%s\n' "$prompt" | sed -n "s/.*$1 \([^ ]*\).*/\1/p"; }
case "$prompt" in
  */kit:list*)
    cat "$REPLY_FILE" ;;
  */kit:observe\ file*)
    cp "$FILE_REPLY" "$(after --reply)" ;;
  *)
    echo "ship-ticket stub ran" ;;
esac
[ "$mode" = bg ] && echo "$name" >> "$SESSIONS"
exit 0
CLAUDE
  chmod +x "$SANDBOX/bin/claude"

  # Answers the PR listing from a fixture, an issue's labels from a per-issue
  # file, and every other lookup with an empty, well-formed result — enough for
  # the script's preflight, and enough that a test says nothing about GitHub
  # state it did not set. Writes are logged, never performed.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_CALLS"
case "$*" in
  *"pr list --state all"*) cat "$PR_LIST_FIXTURE" ;;
  "issue view "*" --json labels"*)
    n="${3-}"; [ -f "$LABELS_DIR/$n" ] && cat "$LABELS_DIR/$n" ;;
  "issue view "*" --json body"*)
    [ -n "${GH_BODY_FAILS:-}" ] && exit 1
    echo "the filed body" ;;
  *--json*)                echo '[]' ;;
  *)                       : ;;
esac
GH
  chmod +x "$SANDBOX/bin/gh"

  CALLS="$SANDBOX/claude-calls.log"
  GH_CALLS="$SANDBOX/gh-calls.log"
  SESSIONS="$SANDBOX/sessions"
  FILE_REPLY="$SANDBOX/file-reply.txt"
  LABELS_DIR="$SANDBOX/labels"
  mkdir -p "$LABELS_DIR"
  : > "$CALLS"; : > "$GH_CALLS"
  export CALLS GH_CALLS SESSIONS FILE_REPLY LABELS_DIR
  # The floor off and the background poll at nothing, so no stub has to sleep
  # past five seconds to look like real work. The floor cases unset the first.
  export SHIP_STARTABLE_MIN_SECONDS=0
  export SHIP_STARTABLE_BG_POLL=0

  PR_LIST_FIXTURE="$SANDBOX/pr-list.json"
  echo '[]' > "$PR_LIST_FIXTURE"

  export REPLY_FILE PR_LIST_FIXTURE
  export PATH="$SANDBOX/bin:$ORIG_PATH"
  # The script writes its log under $HOME; keep that inside the sandbox.
  export HOME="$SANDBOX"
}

end_sandbox() {
  PATH="$ORIG_PATH"
  HOME="$ORIG_HOME"
  [ -n "${SANDBOX:-}" ] && rm -rf "$SANDBOX"
}

reply() { cat > "$REPLY_FILE"; }
file_reply() { cat > "$FILE_REPLY"; }
labels_of() { cat > "$LABELS_DIR/$1"; }
pr_list() { cat > "$PR_LIST_FIXTURE"; }

run() { # args... -> runs the script against $MAIN with stdin closed
  "$SCRIPT" "$@" --repo "$MAIN" --max 1 --poll-seconds 1 </dev/null 2>&1
}

# ========================================================================
# AC · The block's line for the label is the only thing the run reads.
# ========================================================================

new_sandbox "a block line with numbers offers the lowest"
reply <<'R'
ready-for-agent + bug
  #52  Reconcile the webhook retry window
  #58  Stop the importer swallowing a 409

<!-- kit-startable: begin -->
bug: 52,58
<!-- kit-startable: end -->
R
out="$(run bug)"
assert_has "$out" "taking #52" "the lowest number on the line is taken"
end_sandbox

new_sandbox "prose naming an excluded ticket offers nothing"
reply <<'R'
#52 already has open PR #61 ("Closes #52") — condition 5 fails, so it is not
startable.

ready-for-agent + bug
  nothing startable (#52 already has open PR #61)

<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(run bug)"
assert_lacks "$out" "taking #" "a ticket named only to exclude it is not taken"
assert_has "$out" "done: nothing startable" "an empty line is the quiet nothing-startable path"
end_sandbox

new_sandbox "a reply with no block is unreadable"
reply <<'R'
ready-for-agent + bug
  #52  Reconcile the webhook retry window
R
out="$(run bug)"
assert_lacks "$out" "taking #" "nothing is taken from a reply with no block"
assert_has "$out" "unreadable" "the run stops naming the reply as unreadable"
end_sandbox

new_sandbox "a mistyped label is unreadable, not a drained backlog"
reply <<'R'
ready-for-agent + bg
  no such label — did you mean `bug`?

<!-- kit-startable: begin -->
<!-- kit-startable: end -->
R
out="$(run bg)"
assert_lacks "$out" "taking #" "nothing is taken when the label has no line"
assert_has "$out" "unreadable" "a missing line stops the run"
assert_lacks "$out" "done: nothing startable" "a missing line does not read as a drained backlog"
end_sandbox

new_sandbox "a line that is not numbers is unreadable"
reply <<'R'
ready-for-agent + bug
  #52  Reconcile the webhook retry window

<!-- kit-startable: begin -->
bug: see #52 above
<!-- kit-startable: end -->
R
out="$(run bug)"
assert_lacks "$out" "taking #" "a number is not dug out of a malformed line"
assert_has "$out" "unreadable" "a malformed line stops the run"
end_sandbox

# ========================================================================
# AC · An issue's PR is resolved from GitHub's closing link, not its branch.
# ========================================================================

new_sandbox "a PR whose branch carries no issue number is still found"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","headRefName":"stop-swallowing-the-409",
  "closingIssuesReferences":[{"number":52}]}]
J
out="$(run bug)"
assert_has "$out" "shipped #52 as PR #61" "the closing link finds the PR"
assert_lacks "$out" "ANOMALY" "a clean ship is not reported as an anomaly"
end_sandbox

new_sandbox "a PR closing a different issue is not claimed"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","headRefName":"52-reconcile-the-retry-window",
  "closingIssuesReferences":[{"number":99}]}]
J
out="$(run bug)"
assert_lacks "$out" "shipped #52" "a branch prefix alone does not make it this issue's PR"
assert_has "$out" "ANOMALY" "a ticket with no PR linked to it is an anomaly"
end_sandbox

# ========================================================================
# AC · A drained label files one record waiting on a ticket, ships it by
#      number, and drops the record once the issue has a PR or a park.
# ========================================================================

OBSERVE="$ROOT/plugins/kit/scripts/observe.sh"

observe() { # extra-args...
  (cd "$MAIN" && "$OBSERVE" \
    --by "kit:grilling" \
    --check "grep -c hello README.md" \
    --surfaced "a pass saw it" \
    --who agent \
    --affected "an agent reads the wrong thing" \
    "$@" >/dev/null 2>&1)
}

STORE_OF() { cat "$MAIN/.claude/observations.jsonl" 2>/dev/null; }

seed_store() {
  observe --claim "a call only the owner can make" --waiting owner \
    --action "the owner decides whether this is worth doing"
  observe --claim "README says hello where it should say goodbye" --waiting ticket \
    --action "a ticket that changes the README greeting" \
    --decision "change it to goodbye"
}

drain() { run bug --observations; }

new_sandbox "a drained label files the oldest ticket record and ships it by number"
seed_store
owner_line="$(STORE_OF | grep 'only the owner')"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
out="$(drain)"
assert_has "$(cat "$CALLS")" "/kit:observe file readme-says-hello" "the ticket record is filed"
assert_lacks "$(cat "$CALLS")" "/kit:observe file a-call-only" "the owner's record is not"
assert_has "$(cat "$CALLS")" "/kit:ship-ticket 90 unattended" "the filed issue is shipped by its number"
assert_has "$out" "#90 -> PR #91" "the summary names the issue and its PR"
assert_has "$out" "from readme-says-hello" "and the record it came from"
assert_lacks "$(STORE_OF)" "README says hello" "the filed record is gone from the store"
assert_eq "$(STORE_OF | grep 'only the owner')" "$owner_line" "the owner's record is untouched"
assert_has "$out" "records remaining: 1" "the summary counts what is left"
assert_has "$out" "cap (1) reached" "a filed record counts toward the cap"
end_sandbox

new_sandbox "every call that does work in a draining run is a background session"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
out="$(drain)"
assert_lacks "$(grep -v '/kit:list' "$CALLS")" "p files-issues" "nothing but the list runs on -p"
assert_lacks "$(grep '/kit:list' "$CALLS")" "bg " "the list call is not a background session"
assert_has "$(grep '/kit:observe file' "$CALLS")" "bg " "the filing call is a background session"
assert_has "$out" "claude attach" "the operator is told how to attach"
end_sandbox

new_sandbox "the filing session and the ship grant may file an issue"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
out="$(drain)"
assert_has "$(grep '/kit:observe file' "$CALLS")" "files-issues=yes" "filing runs under a grant that files"
assert_has "$(grep '/kit:ship-ticket' "$CALLS")" "files-issues=yes" "shipping may file too, for its review round"
assert_has "$(grep '/kit:list' "$CALLS")" "files-issues=no" "but listing may not"
assert_lacks "$(grep '/kit:observe file' "$CALLS")" "write=bare" "the filing grant cannot write anywhere it likes"
assert_has "$(grep '/kit:observe file' "$CALLS")" "write=Edit(//" "only under the run's reply directory"
assert_has "$(grep '/kit:observe file' "$CALLS")" "denies-all-writes=no" "and no deny cancels that rule"
filing="$(grep '/kit:observe file' "$CALLS")"
reply_dir="$(dirname "$(printf '%s\n' "$filing" | sed -n 's/.*--reply \([^ ]*\).*/\1/p')")"
assert_has "$filing" "Edit(/$(cd "$(dirname "$reply_dir")" && pwd -P)/$(basename "$reply_dir")/**)" "naming the reply directory by the resolved path a write is checked against"
assert_lacks "$(cat "$CALLS")" "told=no" "every session is told what don't-ask mode refuses"
end_sandbox

new_sandbox "a TMPDIR inside the repository does not put the reply under its deny"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
mkdir -p "$MAIN/tmp"
out="$(TMPDIR="$MAIN/tmp" drain)"
filing="$(grep '/kit:observe file' "$CALLS")"
assert_has "$filing" "--reply " "the record is still filed"
assert_lacks "$(printf '%s\n' "$filing" | sed -n 's/.*--reply \([^ ]*\).*/\1/p')" "$MAIN/" "with its reply outside the repository"
end_sandbox

new_sandbox "a record that cannot be dropped stops the run before it is filed again"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
chmod 555 "$MAIN/.claude"
out="$(drain)"
chmod 755 "$MAIN/.claude"
assert_has "$out" "could not be dropped after #90" "the run stops naming the record"
assert_eq "$(grep -c '/kit:observe file' "$CALLS")" "1" "and files it only once"
end_sandbox

new_sandbox "a filed issue whose body cannot be read is not overwritten"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
GH_BODY_FAILS=1 out="$(GH_BODY_FAILS=1 drain)"
assert_lacks "$(cat "$GH_CALLS")" "issue edit 90" "the body is never written back"
assert_has "$(STORE_OF)" "README says hello" "the record is kept"
assert_has "$out" "could not be parked" "and the run stops saying so"
end_sandbox

new_sandbox "a record the filing session declines stays in the store"
seed_store
before="$(STORE_OF)"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
declined: no acceptance criteria can be stated for it
F
out="$(drain)"
assert_eq "$(STORE_OF)" "$before" "the store is unchanged"
assert_lacks "$(cat "$CALLS")" "/kit:ship-ticket" "nothing is shipped"
assert_has "$out" "declined: 1" "the summary counts the decline"
assert_has "$out" "no acceptance criteria can be stated" "with its reason"
assert_has "$out" "done: nothing startable" "and the run ends rather than refiling it"
end_sandbox

new_sandbox "a decline moves on to the next record without asking the label again"
seed_store
observe --claim "README still greets the reader" --waiting ticket \
  --action "a ticket that rewrites the README greeting"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
declined: the premise is gone
F
out="$(drain)"
assert_eq "$(grep -c '/kit:observe file' "$CALLS")" "2" "both ticket records are offered for filing"
assert_eq "$(grep -c '/kit:list' "$CALLS")" "1" "on one reading of the label"
assert_has "$out" "declined: 2" "and both declines are reported"
end_sandbox

new_sandbox "a record whose check has moved is not filed"
seed_store
echo goodbye > "$MAIN/README.md"
before="$(STORE_OF)"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(drain)"
assert_lacks "$(cat "$CALLS")" "/kit:observe file" "no filing session runs"
assert_eq "$(STORE_OF)" "$before" "the store is unchanged"
end_sandbox

new_sandbox "a drain that files nothing says what the store holds instead"
observe --claim "a call only the owner can make" --waiting owner \
  --action "the owner decides whether this is worth doing"
printf '%s\n' '{"v": 2, "id": "a-v2-record", "at": "2026-10-20", "by": "kit:grilling", "ctx": {}, "claim": "README still says hello", "who": "agent", "affected": "a reader", "check": "grep -c hello README.md", "witness": "1", "surfaced": "an older pass", "action": "this backlog"}' \
  >> "$MAIN/.claude/observations.jsonl"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(drain)"
assert_lacks "$(cat "$CALLS")" "/kit:observe file" "no filing session runs"
assert_has "$out" "records remaining: 2 (ticket 0 · owner 1 · no waiting 1)" \
  "the summary splits what is left by what it waits on"
assert_has "$out" "fileable: 0" "and says none of it could be filed"
end_sandbox

new_sandbox "a filed ticket that parks drops its record"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
labels_of 90 <<'L'
kit-blocked
L
out="$(drain)"
assert_lacks "$(STORE_OF)" "README says hello" "the record is gone"
assert_has "$out" "#90 (from readme-says-hello-where-it-should-say-goodbye)" "the park is reported against its record"
assert_lacks "$(cat "$GH_CALLS")" "issue comment 90" "the runner adds no park of its own"
end_sandbox

new_sandbox "a filed ticket the run cannot trace is parked by the runner"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
out="$(drain)"
assert_has "$(cat "$GH_CALLS")" "issue comment 90" "the runner comments on the issue"
assert_has "$(cat "$GH_CALLS")" "issue edit 90 --add-label kit-blocked" "and labels it kit-blocked"
assert_lacks "$(STORE_OF)" "README says hello" "the record is dropped, since the issue carries it"
assert_has "$out" "#90 (from readme-says-hello" "the park is reported"
end_sandbox

new_sandbox "a filing session that leaves no reply files nothing it is not told of"
seed_store
before="$(STORE_OF)"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
: > "$FILE_REPLY"
out="$(drain)"
assert_eq "$(STORE_OF)" "$before" "the store is unchanged"
assert_lacks "$(cat "$CALLS")" "/kit:ship-ticket" "nothing is shipped"
assert_has "$out" "readme-says-hello" "the record is reported as not filed"
end_sandbox

new_sandbox "without --observations the store is never read"
seed_store
before="$(STORE_OF)"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(run bug)"
assert_lacks "$(cat "$CALLS")" "/kit:observe" "no filing session runs"
assert_eq "$(STORE_OF)" "$before" "the store is unchanged"
assert_lacks "$out" "records remaining" "and the summary says nothing about it"
end_sandbox

new_sandbox "under --bg the list runs in print mode and only the ship is a session"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
out="$(run bug --bg)"
assert_has "$out" "taking #52" "the offer line on stdout is what is taken"
assert_has "$(cat "$CALLS")" "p files-issues" "the list call is a -p call"
assert_lacks "$(grep '/kit:list' "$CALLS")" "bg " "no list call is a background session"
assert_has "$(grep 'ship-ticket 52' "$CALLS")" "bg " "the ship call is a background session"
assert_lacks "$(cat "$SESSIONS" 2>/dev/null)" "list-" "no list session is left to stop"
end_sandbox

# ========================================================================
# AC · A call or session that returns under the operator's floor with
#      nothing to show is an anomaly, never a clean result.
# ========================================================================

# Every other case runs with the floor off. These unset it, so the runner falls
# back to the five seconds an operator gets, which a stub that answers at once
# is under on any machine. Each ship case links a PR to the ticket, so a runner
# that stopped checking the floor would report a ship rather than an anomaly.

new_sandbox "a list call that returns at once with no output stops the run"
unset SHIP_STARTABLE_MIN_SECONDS
: > "$REPLY_FILE"
out="$(run bug)"
assert_has "$out" "did not behave like a resolved plugin command" "the run stops on the floor"
assert_lacks "$out" "unreadable" "rather than reading the empty reply as a label"
end_sandbox

new_sandbox "a print-mode ship call that returns at once is an anomaly"
unset SHIP_STARTABLE_MIN_SECONDS
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","closingIssuesReferences":[{"number":52}]}]
J
out="$(run bug)"
assert_has "$out" "ANOMALY on #52" "the fast return is flagged"
assert_lacks "$out" "shipped #52" "even with a PR linked to the ticket"
end_sandbox

new_sandbox "a background ship session that finishes at once is an anomaly"
unset SHIP_STARTABLE_MIN_SECONDS
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
pr_list <<'J'
[{"number":61,"state":"OPEN","closingIssuesReferences":[{"number":52}]}]
J
out="$(run bug --bg)"
assert_has "$out" "ANOMALY on #52" "the fast session is flagged"
assert_lacks "$out" "shipped #52" "even with a PR linked to the ticket"
end_sandbox

# ========================================================================
# AC · Every session runs on the subscription login, whatever the caller
#      exported, and the log says a key was cleared.
# ========================================================================

with_billing_env() ( # args... -> runs the script with the whole set exported
  for v in $KIT_BILLING_NAMES; do export "$v=billing-test-$v"; done
  run "$@"
)

new_sandbox "an exported API key reaches no print-mode session"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
out="$(with_billing_env bug)"
assert_has "$(grep '/kit:list' "$CALLS")" "auth=none" "the list call does not inherit the key"
assert_has "$(grep 'ship-ticket 52' "$CALLS")" "auth=none" "the ship call does not inherit the key"
assert_has "$out" "cleared ANTHROPIC_API_KEY" "the log says the key was cleared"
assert_has "$out" "CLAUDE_CODE_USE_BEDROCK" "and the Bedrock switch with it"
assert_lacks "$out" "billing-test-" "and never prints a value"
end_sandbox

new_sandbox "an exported API key reaches no background session"
seed_store
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
file_reply <<'F'
filed: 90
F
pr_list <<'J'
[{"number":91,"state":"OPEN","closingIssuesReferences":[{"number":90}]}]
J
out="$(with_billing_env bug --observations)"
assert_eq "$(grep -vc 'auth=none' "$CALLS")" "0" "no session inherits any billing variable"
assert_has "$(grep '/kit:observe file' "$CALLS")" "auth=none" "the filing session included"
assert_lacks "$(cat "$CALLS")" "blanks-auth=no" "every session's settings blank the whole set"
assert_has "$(grep 'ship-ticket\|/kit:list' "$CALLS")" "blanks-auth=yes" "the ship grant blanks them"
assert_has "$(grep '/kit:observe file' "$CALLS")" "blanks-auth=yes" "the filing grant blanks them"
end_sandbox

# ========================================================================
# The runner's PRs get no Claude review, and so no round waits on one: every
# session that can open a PR loads SKIP_PR_REVIEW from its settings, which a
# --bg session reads where it never sees this shell's environment.
# ========================================================================

new_sandbox "every ship session carries the review kill switch"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
run bug >/dev/null
assert_has "$(grep 'ship-ticket 52' "$CALLS")" "skips-review=yes" "a print-mode ship session"
end_sandbox

new_sandbox "every background ship session carries it too"
reply <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
run bug --bg >/dev/null
assert_has "$(grep 'ship-ticket 52' "$CALLS")" "skips-review=yes" "a background ship session"
end_sandbox

new_sandbox "an unset key is not reported as cleared"
reply <<'R'
<!-- kit-startable: begin -->
bug:
<!-- kit-startable: end -->
R
out="$(unset $KIT_BILLING_NAMES; run bug)"
assert_lacks "$out" "cleared" "nothing is said when nothing was exported"
end_sandbox

# ------------------------------------------------------------------------
echo
echo "passed: $passed  failed: $failed"
[ "$failed" -eq 0 ]
