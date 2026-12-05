#!/usr/bin/env bash
set -uo pipefail

# Every acceptance criterion on #73 is asserted here against a throwaway
# repository built from scratch, with `gh` stubbed on PATH so GitHub's answers
# are fixtures rather than network calls.
#
# The stub is the point rather than a convenience. The defect this ticket fixes
# is that a squash-merge and unpushed work produce an identical local refusal,
# so the only test that separates them asks the side that received the push —
# and a fixture is the only way to hold that answer still while asserting both.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/agent-scripts/worktree-reclaim.sh"
ORIG_PATH="$PATH"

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

assert_missing_path() { # path label
  if [ -e "$1" ]; then bad "$2"; printf '       still on disk: %s\n' "$1" >&2
  else ok "$2"; fi
}

assert_present_path() { # path label
  if [ -e "$1" ]; then ok "$2"
  else bad "$2"; printf '       gone from disk: %s\n' "$1" >&2; fi
}

assert_branch_gone() { # branch label
  if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$1"
  then bad "$2"; printf '       branch still exists: %s\n' "$1" >&2
  else ok "$2"; fi
}

assert_branch_kept() { # branch label
  if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$1"
  then ok "$2"
  else bad "$2"; printf '       branch was deleted: %s\n' "$1" >&2; fi
}

# --- sandbox ------------------------------------------------------------

new_sandbox() {
  current="$1"
  echo "==> $current"
  # -P: mktemp hands back /var/... on macOS while git reports /private/var/...,
  # and every path assertion below compares the two.
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  MAIN="$SANDBOX/main"

  # `git init -b` is 2.28+; this repo has to build its sandbox on whatever git
  # the runner ships, so the default branch is named the long way round.
  git init -q --bare "$SANDBOX/remote.git"
  git -C "$SANDBOX/remote.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$SANDBOX/remote.git" "$MAIN" 2>/dev/null
  git -C "$MAIN" symbolic-ref HEAD refs/heads/main
  git -C "$MAIN" config user.email test@example.com
  git -C "$MAIN" config user.name "Test"

  mkdir -p "$MAIN/storage"
  echo x > "$MAIN/storage/.keep"
  echo hello > "$MAIN/README.md"
  git -C "$MAIN" add -A
  git -C "$MAIN" commit -qm initial
  git -C "$MAIN" push -q origin main
  mkdir -p "$MAIN/.claude/worktrees"

  GH_FIXTURES="$SANDBOX/fixtures"
  mkdir -p "$GH_FIXTURES" "$SANDBOX/bin"
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
# Answers `gh api repos/{owner}/{repo}/commits/<sha>/pulls` from a fixture
# keyed by the queried sha — that is what the real endpoint is keyed on,
# regardless of any branch name or headRefOid the fixture also carries.
if [ "$1" = "api" ]; then
  path="$2"
  sha="${path#*/commits/}"; sha="${sha%/pulls}"
  f="$GH_FIXTURES/$sha.json"
  if [ -f "$f" ]; then cat "$f"; exit 0; fi
  printf '{"message":"No commit found for SHA: %s","status":"422"}' "$sha"
  exit 1
fi
echo '[]'
GH
  chmod +x "$SANDBOX/bin/gh"
  export GH_FIXTURES
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

end_sandbox() {
  PATH="$ORIG_PATH"
  [ -n "${SANDBOX:-}" ] && chmod -R u+rwX "$SANDBOX" 2>/dev/null
  rm -rf "$SANDBOX"
}

# --- fixtures -----------------------------------------------------------

add_worktree() { # branch -> creates a worktree with one commit on top of main
  local branch="$1" wt="$MAIN/.claude/worktrees/$1"
  git -C "$MAIN" worktree add -q "$wt" -b "$branch" main
  echo "$branch" > "$wt/file.txt"
  git -C "$wt" add -A
  git -C "$wt" commit -qm "work on $branch"
}

push_branch() { git -C "$MAIN" push -q origin "$1"; }

# A PR fixture, keyed on the sha it answers for — the real endpoint is keyed on
# the commit, not the branch name. state is "open"/"closed" (the REST API's own
# spelling); merged_at is a quoted ISO timestamp or the literal null. An
# optional 5th arg sets headRefOid to something other than the queried sha, to
# prove the new accounting never reads it, and a 6th carries the PR's labels as
# a comma-separated list.
pr_fixture() { # sha number state merged_at [unrelated_head_ref_oid] [labels]
  local head="${5:-$1}" labels="" name
  local OLDIFS="$IFS"; IFS=','
  for name in ${6:-}; do labels="${labels:+$labels,}{\"name\":\"$name\"}"; done
  IFS="$OLDIFS"
  cat > "$GH_FIXTURES/$1.json" <<EOF
[{"number":$2,"state":"$3","merged_at":$4,"headRefOid":"$head","labels":[$labels],"url":"https://example.test/pull/$2"}]
EOF
}

tip() { git -C "$MAIN" rev-parse "refs/heads/$1"; }

# The two leftovers `kit:start-ticket` wire-worktree creates, and the deletion
# the second one causes for the worktree's whole life.
wire_setup_artifacts() { # branch
  local wt="$MAIN/.claude/worktrees/$1"
  ln -s "$MAIN/README.md" "$wt/credentials.local"   # untracked symlink
  rm -rf "$wt/storage"
  ln -s "$MAIN/storage" "$wt/storage"               # symlink over a tracked dir
}

# A cache directory whose writer left it non-traversable, which is what defeats
# a bare `rm -rf` and leaves the husk the sweep existed to remove.
leave_unreadable_husk() { # branch
  local wt="$MAIN/.claude/worktrees/$1"
  mkdir -p "$wt/tmp/cache/bootsnap"
  echo junk > "$wt/tmp/cache/bootsnap/data"
  chmod 000 "$wt/tmp/cache/bootsnap"
}

run() { # args... -> runs the script against $MAIN with stdin closed
  "$SCRIPT" --repo "$MAIN" \
            --worktree-root "$MAIN/.claude/worktrees" "$@" </dev/null 2>&1
}

# ========================================================================
# AC1 · A named target and a sweep reclaim by the same rules, with the same
#       treatment of setup-artifact leftovers and non-traversable husks.
# ========================================================================

new_sandbox "AC1 target and sweep agree"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
wire_setup_artifacts alpha
add_worktree beta
push_branch beta
pr_fixture "$(tip beta)" 12 closed '"2024-01-01T00:00:00Z"'
wire_setup_artifacts beta

# The same worktree, reached both ways. Identical lines is the assertion — a
# weaker one would not catch the two paths drifting apart, which is the defect.
sweep_verdict="$(run | grep '^verdict	beta	')"
target_verdict="$(run --target beta | grep '^verdict	beta	')"
if [ "$sweep_verdict" = "$target_verdict" ]; then ok "same verdict from a sweep and a named target"
else bad "same verdict from a sweep and a named target"
     printf '       sweep:  %s\n       target: %s\n' "$sweep_verdict" "$target_verdict" >&2; fi

assert_has "$sweep_verdict" "reclaim" "setup-artifact leftovers do not read as work"
assert_lacks "$sweep_verdict" "hold" "a symlink over a tracked dir is not uncommitted work"

# A named target touches only its target.
run --target beta --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/beta" "a named target is reclaimed"
assert_present_path "$MAIN/.claude/worktrees/alpha" "a named target leaves every other worktree alone"
end_sandbox

new_sandbox "AC1 husk sweep"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
leave_unreadable_husk alpha
# A husk git no longer names, left non-traversable by whatever wrote it. This is
# the case a bare `rm -rf` fails on — it cannot descend into the directory to
# delete what is under it, so it aborts on the directory itself and leaves the
# husk the sweep existed to remove.
mkdir -p "$MAIN/.claude/worktrees/999-husk/tmp/cache"
echo junk > "$MAIN/.claude/worktrees/999-husk/tmp/cache/data"
chmod 000 "$MAIN/.claude/worktrees/999-husk/tmp/cache"
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "a non-traversable cache does not survive removal"
assert_missing_path "$MAIN/.claude/worktrees/999-husk" "nor does a non-traversable husk survive the sweep"
assert_has "$out" "swept	$MAIN/.claude/worktrees/999-husk" "the sweep is reported"
end_sandbox

# ========================================================================
# AC2 · A branch is deleted only where GitHub accounts for its tip,
#       established by asking rather than inferred from a refusal.
# ========================================================================

new_sandbox "AC2 squash-merge, tip accounted"
add_worktree alpha
# Deliberately NOT pushed to any remote ref, and main has moved on with an
# unrelated commit — exactly the shape a squash-merge leaves behind. Every
# local test (`git branch -d`, `rev-list --not --remotes`) reads this as
# unmerged. The fixture is keyed on the branch's own tip — what the new code
# actually queries — and carries a headRefOid that DIFFERS from it (#98): the
# accounting must reach the right answer without ever reading that field.
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"' \
  "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"
out="$(run --act)"
assert_branch_gone alpha "a squash-merged branch is deleted on GitHub's answer"
assert_has "$out" "branch-deleted	alpha" "the deletion is reported"
end_sandbox

new_sandbox "AC2 closed PR counts"
add_worktree alpha
pr_fixture "$(tip alpha)" 11 closed null
run --act >/dev/null
assert_branch_gone alpha "a closed, unmerged PR whose commit GitHub has still accounts for it"
end_sandbox

new_sandbox "AC2 open PR does not count"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
run --act >/dev/null
assert_branch_kept alpha "an open PR is not a terminal state, so the branch stays"
end_sandbox

# ========================================================================
# AC3 · A branch holding commits the remote has never received is never
#       deleted, whatever its PR state, and is reported.
# ========================================================================

new_sandbox "AC3 unpushed commits above a merged PR"
add_worktree alpha
received="$(tip alpha)"
echo more > "$MAIN/.claude/worktrees/alpha/extra.txt"
git -C "$MAIN/.claude/worktrees/alpha" add -A
git -C "$MAIN/.claude/worktrees/alpha" commit -qm "committed but never pushed"
# GitHub received the earlier tip, not this one — the fixture is keyed on
# $received, so a lookup by the current (moved-on) tip finds nothing. Locally
# this is the identical refusal a squash-merge produces; the two are now
# separated by asking about the exact commit at HEAD, not by comparing oids.
pr_fixture "$received" 11 closed '"2024-01-01T00:00:00Z"'
out="$(run --act)"
assert_branch_kept alpha "commits GitHub never received are not destroyed"
assert_has "$out" "branch-kept	alpha" "the kept branch is reported so it cannot accumulate unseen"
assert_lacks "$out" "ahead of" "the reason never claims an ahead/behind relationship the run did not test"
end_sandbox

new_sandbox "AC3 unpushed commits with no PR at all"
add_worktree alpha
out="$(run --act)"
assert_branch_kept alpha "a never-pushed branch with no PR keeps its commits"
assert_has "$out" "branch-kept	alpha" "and is reported"
end_sandbox

new_sandbox "AC3 GitHub unreachable fails safe"
add_worktree alpha
cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "error connecting to api.github.com" >&2
exit 1
GH
chmod +x "$SANDBOX/bin/gh"
out="$(run --act)"
assert_branch_kept alpha "an unanswered question is not an accounted tip"
assert_has "$out" "branch-kept	alpha" "and the reason is reported"
end_sandbox

# ========================================================================
# AC4 · A worktree whose branch never had a pull request is reclaimed.
# ========================================================================

new_sandbox "AC4 no PR ever"
add_worktree alpha
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "the directory is reclaimed without a PR"
assert_branch_kept alpha "while its unaccounted branch survives"
assert_has "$out" "removed	" "the removal is reported"
end_sandbox

new_sandbox "AC4 no PR but the tip is on a remote ref"
add_worktree alpha
push_branch alpha
run --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" "the directory is reclaimed"
assert_branch_gone alpha "a tip present on a remote ref accounts for the branch"
end_sandbox

# ========================================================================
# AC5 · A worktree someone is working in is never removed, and the skip is
#       reported with its reason.
# ========================================================================

new_sandbox "AC5 uncommitted work is never eaten"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
echo "half-finished" >> "$MAIN/.claude/worktrees/alpha/file.txt"
echo "scratch" > "$MAIN/.claude/worktrees/alpha/notes.md"
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" "a dirty worktree is left alone"
assert_branch_kept alpha "and its branch is left alone with it"
assert_has "$out" "held	" "the skip is reported"
assert_has "$out" "uncommitted" "the skip carries its reason"
end_sandbox

new_sandbox "AC5 a locked worktree is busy"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
git -C "$MAIN" worktree lock --reason "running the app" "$MAIN/.claude/worktrees/alpha"
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" "a locked worktree is left alone"
assert_has "$out" "held	" "the skip is reported"
end_sandbox

# ========================================================================
# AC8 · A ship pass owns the worktree it is working in, and that ownership
#       expires so a killed pass leaves nothing permanently unreclaimable.
# ========================================================================

# The lock a ship pass takes, aged by hand. Hours back from now, in the reason
# format `kit:start-ticket` writes.
#
# The two ages are independent on purpose, because that is what machine sleep
# does: the wall clock runs through it and the awake clock does not. A lease 13
# hours old on the wall and 6 minutes old awake is a pass that slept the night.
# A *negative* awake age reads as the future, which is what a lease taken before
# a reboot looks like once the monotonic clock has restarted.
#
# Omit the awake age to get the reason an older kit wrote, with no clause at all.
#
# The awake reading is aged from KIT_AWAKE_NOW, the clock the script reads under
# test, rather than from the runner's own uptime: a runner booted minutes ago
# cannot hold a reading thirteen hours old, and the script reads one aged past
# boot as unreadable rather than as old.
KIT_AWAKE_NOW=500000
export KIT_AWAKE_NOW

wall_hours_ago() { # hours -> the lease's timestamp, that long ago
  python3 -c '
import datetime, sys
t = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(hours=float(sys.argv[1]))
print(t.strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"
}

lock_reason() { # branch reason
  git -C "$MAIN" worktree lock --reason "$2" "$MAIN/.claude/worktrees/$1"
}

ship_lock() { # branch wall-hours-ago [awake-hours-ago]
  local reason="kit:ship #119 since $(wall_hours_ago "$2")"
  [ $# -gt 2 ] && reason="$reason awake $(python3 -c '
import sys
print("%.0f" % (float(sys.argv[1]) - float(sys.argv[2]) * 3600))' "$KIT_AWAKE_NOW" "$3")"
  lock_reason "$1" "$reason"
}

# The lease an older kit wrote, whose clock read process time: `awake 0`.
stale_lock() { # branch wall-hours-ago
  lock_reason "$1" "kit:ship #119 since $(wall_hours_ago "$2") awake 0"
}

new_sandbox "AC8 a pass in flight keeps its worktree"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
ship_lock alpha 0
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a worktree a live pass owns survives a concurrent sweep"
assert_branch_kept alpha "and so does its branch"
assert_has "$out" "held	" "the skip is reported"
assert_has "$out" "kit:ship #119" "with the owner named in the reason"
end_sandbox

new_sandbox "AC8 a killed pass does not hold its worktree forever"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
ship_lock alpha 13
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "an expired lease makes the worktree an ordinary candidate again"
assert_has "$out" "lease expired" "and the report says why it was taken"
end_sandbox

new_sandbox "AC8 only the kit's own lock expires"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
git -C "$MAIN" worktree lock --reason "running the app" \
  "$MAIN/.claude/worktrees/alpha"
# Age the lock well past the lease window; a hand-written reason has no window.
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a hand-written lock is held however old it is"
end_sandbox

new_sandbox "AC8 an unreadable timestamp holds rather than reclaims"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
git -C "$MAIN" worktree lock --reason "kit:ship #119 since yesterday" \
  "$MAIN/.claude/worktrees/alpha"
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a lease nothing can date is not treated as expired"
end_sandbox

# ========================================================================
# The lease window is twelve hours of the machine being awake, not twelve
# hours on the wall. A pass blocked in a 1800s review wait while the machine
# sleeps is alive, and the wall clock is the only thing that says otherwise.
# ========================================================================

new_sandbox "a pass that slept the night keeps its worktree"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
# The lease was taken thirteen hours ago by the wall and six minutes ago by the
# only clock that was running. The pass is inside a 1800s review wait.
ship_lock alpha 13 0.1
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a lease past the window on the wall but young awake is still live"
assert_branch_kept alpha "and so is its branch"
assert_has "$out" "held	" "the skip is reported"
assert_lacks "$out" "lease expired" "and nothing claims the lease ran out"
end_sandbox

new_sandbox "a killed pass still loses its lease"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
# Thirteen hours on both clocks: the machine was up throughout and the pass did
# nothing with it, which is the definition of dead this window commits to.
ship_lock alpha 13 13
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "twelve awake hours expires the lease with no PR state and no hand unlocking it"
assert_has "$out" "lease expired" "and the report says why it was taken"
end_sandbox

new_sandbox "a reading from before a reboot is dead, not young"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
# A reboot restarts the monotonic clock, so a lease taken before one reads as
# the future. A reboot also kills every pass, so it cannot still be live.
ship_lock alpha 0.1 -1
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "a reading this clock has fallen behind does not hold the worktree"
assert_has "$out" "lease expired" "and the report says why it was taken"
end_sandbox

new_sandbox "an unreadable awake clause falls back to the wall timestamp"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
git -C "$MAIN" worktree lock \
  --reason "kit:ship #119 since $(date -u +%Y-%m-%dT%H:%M:%SZ) awake soon" \
  "$MAIN/.claude/worktrees/alpha"
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a clause nothing can read leaves the wall timestamp to answer"
assert_has "$out" "awake soon" "and the malformed clause is visible in the report"
end_sandbox

# ========================================================================
# A clock that counts from process start rather than boot reads about 0 for
# every pass, so a lease stamped `awake 0` and a sweep whose own reading is
# about 0 measure nothing against each other. The wall stamp has to answer.
# ========================================================================

new_sandbox "a killed pass's awake-0 lease expires on its wall stamp"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
stale_lock alpha 13
out="$(KIT_AWAKE_NOW=0.003 run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "thirteen wall hours expires a lease whose clock and the sweep's both read 0"
assert_has "$out" "lease expired" "and the report says why it was taken"
end_sandbox

new_sandbox "an awake-0 lease is read on its wall stamp by a sweep whose clock works"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
stale_lock alpha 13
run --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "a reading no machine could have since boot does not hold the worktree"
end_sandbox

new_sandbox "a running pass's awake-0 lease is still held"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
stale_lock alpha 0
out="$(KIT_AWAKE_NOW=0.003 run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a lease taken minutes ago on the wall is live whatever its clock read"
assert_lacks "$out" "lease expired" "and nothing claims the lease ran out"
end_sandbox

new_sandbox "a sweep whose clock reads 0 falls back to the wall for a good reading"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
ship_lock alpha 13 13
KIT_AWAKE_NOW=0.003 run --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "a clock this sweep cannot read leaves the wall stamp to answer"
end_sandbox

# The lease's reason is written by the script that reads it, so the clock the
# writer stamps and the clock the reader measures against are one choice.
new_sandbox "the script writes the lease it reads"
out="$("$SCRIPT" --lease 42 2>&1)"
assert_has "$out" "kit:ship #42 since " "the reason is in the lease format"
assert_has "$out" " awake 500000" "and stamps the awake clock the reader uses"
# A process clock reads milliseconds and stamps 0. Not the 60s floor: a CI
# runner can be under a minute past boot when this runs.
reading="$(env -u KIT_AWAKE_NOW "$SCRIPT" --lease 42 2>&1 | sed -n 's/.* awake //p')"
if [ -n "$reading" ] && [ "$reading" -ge 1 ] 2>/dev/null
then ok "an unseamed reading counts from boot, not from the process"
else bad "an unseamed reading counts from boot, not from the process"
     printf '       read: %s\n' "$reading" >&2; fi
end_sandbox

new_sandbox "a lease the script wrote is held by the script"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
lock_reason alpha "$("$SCRIPT" --lease 119)"
run --act >/dev/null
assert_present_path "$MAIN/.claude/worktrees/alpha" "a fresh lease holds its worktree"
end_sandbox

# ========================================================================
# A branch whose worktree went some other way is still a sweep candidate,
# decided by the same accounting as a worktree's branch.
# ========================================================================

add_branch() { # branch -> a local branch one commit past main, with no worktree
  add_worktree "$1"
  git -C "$MAIN" worktree remove --force "$MAIN/.claude/worktrees/$1"
}

new_sandbox "a worktree-less branch GitHub accounts for is deleted"
add_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
add_branch beta
out="$(run --act)"
assert_branch_gone alpha "a merged branch with no worktree is deleted"
assert_has "$out" "branch-deleted	alpha" "and the deletion is reported"
assert_branch_kept beta "a branch GitHub never received is kept"
assert_has "$out" "branch-kept	beta	no PR and tip" "and reported with its reason"
assert_branch_kept main "the checked-out branch is never a candidate"
end_sandbox

new_sandbox "worktree-less branches appear in the verdicts without --act"
add_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
add_branch beta
out="$(run)"
assert_has "$out" "verdict	alpha		reclaim	no worktree	PR #11" \
  "an accounted branch reads as reclaim with no path"
assert_has "$out" "verdict	beta		reclaim-keep-branch	no worktree	no PR" \
  "an unaccounted one reads as reclaim-keep-branch"
assert_branch_kept alpha "and nothing is deleted without --act"
end_sandbox

new_sandbox "the remote's default branch is never a candidate"
git -C "$MAIN" remote set-head origin main
git -C "$MAIN" checkout -q -b other
pr_fixture "$(tip main)" 1 closed '"2024-01-01T00:00:00Z"'
out="$(run --act)"
assert_branch_kept main "a default branch whose tip a merged PR carries is kept"
assert_lacks "$out" "	main	" "and is not even considered"
end_sandbox

new_sandbox "a clone with no origin/HEAD asks the remote for its default"
git -C "$MAIN" remote set-head origin -d 2>/dev/null
git -C "$MAIN" checkout -q -b other
pr_fixture "$(tip main)" 1 closed '"2024-01-01T00:00:00Z"'
out="$(run --act)"
assert_branch_kept main "the default branch is found without a local origin/HEAD"
assert_lacks "$out" "	main	" "and is not considered"
end_sandbox

new_sandbox "a default nothing can name sweeps no bare branch"
git -C "$MAIN" remote set-url origin "$SANDBOX/nowhere.git"
git -C "$MAIN" checkout -q -b other
pr_fixture "$(tip main)" 1 closed '"2024-01-01T00:00:00Z"'
add_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
out="$(run --act)"
assert_branch_kept main "a branch that may be the default is never deleted"
assert_branch_kept alpha "so the bare-branch sweep does not run at all"
end_sandbox

new_sandbox "the branch pass leaves worktree branches and named targets alone"
add_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
add_worktree beta
echo dirty > "$MAIN/.claude/worktrees/beta/dirty.txt"
pr_fixture "$(tip beta)" 12 closed '"2024-01-01T00:00:00Z"'
add_worktree gamma
push_branch gamma
pr_fixture "$(tip gamma)" 13 closed '"2024-01-01T00:00:00Z"'
run --target gamma --act >/dev/null
assert_branch_kept alpha "a named target sweeps no other branch"
out="$(run --act)"
assert_branch_kept beta "a held worktree keeps its branch"
assert_lacks "$out" "branch-deleted	beta" "and the branch pass does not reach it"
assert_branch_gone alpha "while the sweep takes the worktree-less one"
end_sandbox

new_sandbox "a worktree-less branch on a held PR reads as held"
add_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
out="$(run --act)"
assert_branch_kept alpha "a branch whose PR carries kit-hold is kept"
assert_has "$out" "verdict	alpha		hold	PR #11 is open and carries kit-hold" \
  "and its verdict is the hold, as a worktree's would be"
assert_lacks "$out" "held		" "with no directory reported held"
end_sandbox

new_sandbox "a branch its worktree's removal kept is reported once"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null
out="$(run --act)"
if [ "$(printf '%s\n' "$out" | grep -c '^branch-kept	alpha	')" -eq 1 ]
then ok "the branch pass does not ask again about a branch the loop decided"
else bad "the branch pass does not ask again about a branch the loop decided"
     printf '%s\n' "$out" | sed 's/^/         /' >&2; fi
end_sandbox

# ========================================================================
# AC9 · A walkthrough in flight holds the worktree it runs in. The signal is
#       `kit-hold` on the branch's open PR, and it lapses on its own.
# ========================================================================

new_sandbox "AC9 a held PR keeps its worktree"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "the checkout a walkthrough runs in survives the sweep"
assert_branch_kept alpha "and so does its branch"
assert_has "$out" "held	$MAIN/.claude/worktrees/alpha" "the hold is reported"
assert_has "$out" "kit-hold" "with the label that caused it"
assert_has "$out" "#11" "and the PR it is waiting on"
end_sandbox

new_sandbox "AC9 a named target is judged by the same rule"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
sweep_verdict="$(run | grep '^verdict	alpha	')"
target_verdict="$(run --target alpha | grep '^verdict	alpha	')"
if [ "$sweep_verdict" = "$target_verdict" ]; then ok "naming a held worktree reaches the same verdict"
else bad "naming a held worktree reaches the same verdict"
     printf '       sweep:  %s\n       target: %s\n' "$sweep_verdict" "$target_verdict" >&2; fi
run --target alpha --act >/dev/null
assert_present_path "$MAIN/.claude/worktrees/alpha" "and naming it does not override the hold"
end_sandbox

new_sandbox "AC9 the hold lapses when the label comes off"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
run --act >/dev/null
assert_present_path "$MAIN/.claude/worktrees/alpha" "held while the label is on"
# The only thing that changed is the label — no operator step, no unlock.
pr_fixture "$(tip alpha)" 11 open null
run --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" "and reclaimed once it comes off"
assert_branch_kept alpha "with the branch still kept, the PR being open"
end_sandbox

new_sandbox "AC9 the hold lapses when the PR merges"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
run --act >/dev/null
assert_present_path "$MAIN/.claude/worktrees/alpha" "held while the PR is open"
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"' "" kit-hold
run --act >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "a label left on a merged PR describes a walkthrough that is over"
assert_branch_gone alpha "and the merged branch is deleted as usual"
end_sandbox

new_sandbox "AC9 an unlabelled open PR is reclaimed as before"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" needs-review
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "another label is not a hold"
assert_has "$out" "branch-kept	alpha" "and the open PR still keeps its branch"
end_sandbox

new_sandbox "AC9 a project's own hold label holds the worktree"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" "Status: On Hold"
out="$(run --act --hold-label "Status: On Hold")"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "the project's spelling of kit-hold holds the checkout"
assert_has "$out" "Status: On Hold" "and the hold names the label that caused it"
end_sandbox

new_sandbox "AC9 with a project hold label, kit-hold is just another label"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
run --act --hold-label "Status: On Hold" >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "the canonical name means nothing where the project spells it otherwise"
end_sandbox

new_sandbox "AC9 a project with no hold label holds nothing on a label"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 open null "" kit-hold
run --act --hold-label "" >/dev/null
assert_missing_path "$MAIN/.claude/worktrees/alpha" \
  "an empty hold label skips the hold check"
end_sandbox

new_sandbox "AC9 a question GitHub cannot answer holds the directory"
add_worktree alpha
push_branch alpha
cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "error connecting to api.github.com" >&2
exit 1
GH
chmod +x "$SANDBOX/bin/gh"
out="$(run --act)"
assert_present_path "$MAIN/.claude/worktrees/alpha" \
  "a kit-hold that could not be ruled out is not reclaimed against"
assert_branch_kept alpha "and the branch is kept as it already was"
end_sandbox

# ========================================================================
# AC6 · Running unattended asks nothing and still reports every removal and
#       every skip.
# ========================================================================

new_sandbox "AC6 unattended reports everything"
add_worktree alpha; push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
add_worktree beta;  push_branch beta
pr_fixture "$(tip beta)" 12 open null
add_worktree gamma
echo dirty > "$MAIN/.claude/worktrees/gamma/dirty.txt"
# stdin is closed by `run`, so a prompt would fail rather than hang.
out="$(run --act)"
assert_has "$out" "removed	$MAIN/.claude/worktrees/alpha" "the reclaimed worktree is reported"
assert_has "$out" "branch-deleted	alpha" "the deleted branch is reported"
assert_has "$out" "removed	$MAIN/.claude/worktrees/beta" "an open PR still frees its directory"
assert_has "$out" "branch-kept	beta" "and its branch is reported as kept"
assert_has "$out" "held	$MAIN/.claude/worktrees/gamma" "the dirty worktree is reported as held"
end_sandbox

new_sandbox "AC6 orphan husks are swept"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
# A husk from a previous run: a directory git no longer names.
mkdir -p "$MAIN/.claude/worktrees/999-orphan/tmp"
echo junk > "$MAIN/.claude/worktrees/999-orphan/tmp/x"
out="$(run --act)"
assert_missing_path "$MAIN/.claude/worktrees/999-orphan" "a husk git does not name is swept"
assert_has "$out" "orphan	$MAIN/.claude/worktrees/999-orphan" "the orphan is reported"
end_sandbox

new_sandbox "AC6 without a declared root, no directory is ever listed"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
mkdir -p "$MAIN/.claude/worktrees/someone-elses-repo"
echo precious > "$MAIN/.claude/worktrees/someone-elses-repo/data"
out="$("$SCRIPT" --repo "$MAIN" --act </dev/null 2>&1)"
assert_present_path "$MAIN/.claude/worktrees/someone-elses-repo" \
  "an undeclared root leaves unlisted directories untouched"
assert_lacks "$out" "orphan	" "and proposes no orphans it cannot vouch for"
end_sandbox

# ========================================================================
# AC7 · Where a project owns worktree teardown, its own remove command runs
#       instead of a raw `git worktree remove`.
# ========================================================================

new_sandbox "AC7 the project's remove command is used"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<GH
#!/usr/bin/env bash
echo "\$@" > "$SANDBOX/remove-was-called"
git -C "$MAIN" worktree remove --force "\$2"
GH
chmod +x "$SANDBOX/bin/project-remove"
"$SCRIPT" --repo "$MAIN" --remove-cmd 'project-remove <branch> <path>' --act \
  </dev/null >/dev/null 2>&1
assert_present_path "$SANDBOX/remove-was-called" "the project's remove command ran"
assert_has "$(cat "$SANDBOX/remove-was-called" 2>/dev/null || echo)" \
  "alpha $MAIN/.claude/worktrees/alpha" "and was handed the branch and path it named"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "the worktree is gone"
end_sandbox

# The documented example declares one argument, and a recipe written to it
# rejects a second — so the declared line has to be the call, not a prefix.
new_sandbox "AC7 a command written to the documented example receives its one argument"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<GH
#!/usr/bin/env bash
[ \$# -eq 1 ] || { echo "expected 1 argument, got \$#" >&2; exit 1; }
echo "\$@" > "$SANDBOX/remove-was-called"
git -C "$MAIN" worktree remove --force "$MAIN/.claude/worktrees/\$1"
GH
chmod +x "$SANDBOX/bin/project-remove"
out="$("$SCRIPT" --repo "$MAIN" --remove-cmd 'project-remove <branch>' --act </dev/null 2>&1)"
assert_has "$(cat "$SANDBOX/remove-was-called" 2>/dev/null || echo)" "alpha" \
  "the command ran with the branch alone"
assert_has "$out" "removed	$MAIN/.claude/worktrees/alpha" "and the worktree is reclaimed"
assert_branch_gone alpha "and its accounted branch is deleted"
end_sandbox

new_sandbox "AC7 a remove command with no placeholder is handed the branch"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<GH
#!/usr/bin/env bash
echo "\$#:\$@" > "$SANDBOX/remove-was-called"
git -C "$MAIN" worktree remove --force "$MAIN/.claude/worktrees/\$1"
GH
chmod +x "$SANDBOX/bin/project-remove"
"$SCRIPT" --repo "$MAIN" --remove-cmd project-remove --act </dev/null >/dev/null 2>&1
assert_has "$(cat "$SANDBOX/remove-was-called" 2>/dev/null || echo)" "1:alpha" \
  "the branch is its one argument"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "the worktree is gone"
end_sandbox

# A project's teardown refuses for a reason the kit cannot see — unapplied
# migrations on a shared database, a process still running. Sweeping the path
# anyway overrides that check and discards why it refused.
new_sandbox "AC7 a remove command that refuses is honoured"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<'GH'
#!/usr/bin/env bash
echo "rolling back alpha"
echo "refusing: migrations still applied on the shared database" >&2
exit 3
GH
chmod +x "$SANDBOX/bin/project-remove"
out="$("$SCRIPT" --repo "$MAIN" --remove-cmd 'project-remove <branch>' --act </dev/null 2>&1)"
assert_present_path "$MAIN/.claude/worktrees/alpha/file.txt" "the worktree is left in place"
assert_branch_kept alpha "and its branch is kept"
assert_has "$out" "held	$MAIN/.claude/worktrees/alpha	remove command exited 3" \
  "and it is reported held with the exit status"
assert_has "$out" "refusing: migrations still applied on the shared database" \
  "with the command's own error output"
assert_lacks "$out" "removed	" "and nothing reports it removed"
end_sandbox

# A teardown that unregisters the worktree and then refuses leaves a directory
# git no longer names — exactly what the husk sweep looks for.
new_sandbox "AC7 a refusal is not swept as a husk in the same run"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<GH
#!/usr/bin/env bash
git -C "$MAIN" worktree remove --force "\$2"
mkdir -p "\$2" && echo kept > "\$2/rollback.log"
echo "rollback failed" >&2
exit 1
GH
chmod +x "$SANDBOX/bin/project-remove"
out="$("$SCRIPT" --repo "$MAIN" --remove-cmd 'project-remove <branch> <path>' \
  --worktree-root "$MAIN/.claude/worktrees" --act </dev/null 2>&1)"
assert_present_path "$MAIN/.claude/worktrees/alpha/rollback.log" \
  "the refused directory survives the husk sweep"
assert_lacks "$out" "swept	" "and nothing reports it swept"
assert_branch_kept alpha "and its branch is kept"
end_sandbox

new_sandbox "AC7 a quoted argument in the declaration stays one argument"
add_worktree alpha
push_branch alpha
pr_fixture "$(tip alpha)" 11 closed '"2024-01-01T00:00:00Z"'
cat > "$SANDBOX/bin/project-remove" <<GH
#!/usr/bin/env bash
printf '%s|' "\$@" > "$SANDBOX/remove-was-called"
git -C "$MAIN" worktree remove --force "\$3"
GH
chmod +x "$SANDBOX/bin/project-remove"
"$SCRIPT" --repo "$MAIN" --remove-cmd \
  'project-remove --reason "finished work" "<path>"' --act </dev/null >/dev/null 2>&1
assert_has "$(cat "$SANDBOX/remove-was-called" 2>/dev/null || echo)" \
  "--reason|finished work|$MAIN/.claude/worktrees/alpha|" \
  "quotes group an argument and are not passed through"
assert_missing_path "$MAIN/.claude/worktrees/alpha" "the worktree is gone"
end_sandbox

# ========================================================================
# AC2/AC3 · The same test, reachable by any other caller that deletes a
#           branch, so no caller carries its own copy of the escalation.
# ========================================================================

new_sandbox "the accounting seam other callers use"
add_worktree alpha
received="$(tip alpha)"
pr_fixture "$received" 11 closed '"2024-01-01T00:00:00Z"'
if "$SCRIPT" --repo "$MAIN" --account alpha >/dev/null 2>&1
then ok "--account exits 0 when GitHub has the tip"
else bad "--account exits 0 when GitHub has the tip"; fi

echo more > "$MAIN/.claude/worktrees/alpha/extra.txt"
git -C "$MAIN/.claude/worktrees/alpha" add -A
git -C "$MAIN/.claude/worktrees/alpha" commit -qm "never pushed"
out="$("$SCRIPT" --repo "$MAIN" --account alpha 2>&1)"
if [ $? -eq 0 ]
then bad "--account exits non-zero once the tip moves past the PR"
else ok "--account exits non-zero once the tip moves past the PR"; fi
assert_has "$out" "unaccounted	alpha" "and says so on stdout"
end_sandbox

# --- summary ------------------------------------------------------------

echo
echo "worktree-reclaim: $passed passed, $failed failed"
[ "$failed" -eq 0 ] || exit 1
