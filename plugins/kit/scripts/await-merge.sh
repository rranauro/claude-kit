#!/usr/bin/env bash
# Wait on an armed PR until it merges, closes, turns conflicting, has its
# auto-merge turned off, or a ceiling passes — and say which.
#
#   await-merge.sh <pr> [--repo owner/name] [--ceiling-seconds N]
#                       [--poll-seconds N]
#
# Called from kit:ticket-loop land, after hand-off armed auto-merge. The trap it
# exists for: a peer PR merging to the base leaves this one conflicting, GitHub
# tells nobody, `pull_request` CI does not start, and the armed PR never merges.
# Nothing notices a stall unless something is still watching the PR.
#
# Read-only. It never arms, merges, edits or updates the branch: what to do
# about a conflict is the caller's, and an operator's disable is theirs.
#
# Auto-merge off is read before a conflict, so a PR somebody disarmed while the
# pass ran ends the wait as theirs rather than as a conflict to integrate (#196).
# UNKNOWN mergeability is GitHub still computing — reading the PR is what makes
# it compute — so it keeps the wait going rather than counting as either side.
#
# A prose poll loop would cost one round-trip per poll, each re-sending the
# caller's whole conversation; blocking here is one call, and it makes the
# ceiling a literal rather than something a model under load re-derives.
set -uo pipefail

# Thirty minutes covers a CI cycle on the head and the merge queue's latency,
# and stays far inside the twelve-hour lease expiry. The flags exist so tests/
# can drive the timeout path without sleeping that long — not for tuning.
CEILING=1800
POLL=20
REPO=""
PR=""

while [ $# -gt 0 ]; do
  case "$1" in
    --repo)             REPO="$2"; shift 2 ;;
    --ceiling-seconds)  CEILING="$2"; shift 2 ;;
    --poll-seconds)     POLL="$2"; shift 2 ;;
    -h|--help)          sed -n '5,6p' "$0"; exit 0 ;;
    *)                  PR="$1"; shift ;;
  esac
done

[ -n "$PR" ] || { echo "error: no PR number given" >&2; exit 1; }

if [ -z "$REPO" ]; then
  REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)"
fi
[ -n "$REPO" ] || { echo "error: could not resolve repo" >&2; exit 1; }

read_pr() {
  gh pr view "$PR" --repo "$REPO" \
    --json state,mergeable,mergeStateStatus,autoMergeRequest \
    --jq '"\(.state) \(.mergeable) \(.mergeStateStatus) \(.autoMergeRequest != null)"' \
    2>/dev/null
}

SECONDS=0
outcome=""
merge_state="UNKNOWN"

while :; do
  if read -r state mergeable merge_state armed <<<"$(read_pr)"; then
    case "$state" in
      MERGED) outcome="merged" ;;
      CLOSED) outcome="closed" ;;
      OPEN)
        if [ "$armed" != "true" ]; then
          outcome="auto-merge off"
        elif [ "$mergeable" = "CONFLICTING" ]; then
          outcome="conflicting"
        fi
        ;;
    esac
  fi
  merge_state="${merge_state:-UNKNOWN}"

  [ -n "$outcome" ] && break
  if [ "$SECONDS" -ge "$CEILING" ]; then outcome="timeout"; break; fi
  sleep "$POLL"
done

# The caller branches on these two lines. Always 0: an outcome is reported on
# stdout, never in $?, so a timeout does not read as a failure to `set -e` or
# to a model.
printf 'outcome: %s\n' "$outcome"
printf 'merge state: %s\n' "$merge_state"
printf 'waited: %ss\n' "$SECONDS"
exit 0
