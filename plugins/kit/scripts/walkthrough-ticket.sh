#!/usr/bin/env bash
set -uo pipefail

# Names the open walkthrough ticket of the set a slice belongs to, or nothing.
# Every place that would hold a slice's PR for a look asks this first: where the
# set has a walkthrough ticket, that ticket takes the look once, over the
# composed feature, and holding the slice as well deadlocks the set — the
# walkthrough ticket is blocked on the slice, and the held slice waits on a
# look.
#
#   walkthrough-ticket.sh <issue> [--kind <label>] [--human <label>]
#
# --kind and --human are the project's spellings of `user-experience` and
# `ready-for-human` (kit:project-rules *Labels*); the canonical names when
# omitted. An empty one is a project with no such label: no walkthrough ticket
# can carry it, so the script answers none without querying on it.
#
# A walkthrough ticket is the shape kit:to-tickets 3a cuts: an open issue
# carrying both labels whose `kit-blocked-by` marker names the slice. Both
# labels, not the marker alone — a user-experience slice blocked by this one is
# not its walkthrough. One script rather than the query written into each
# caller, so triage, design, new-pull-request and hand-off cannot drift on what
# a walkthrough ticket is.
#
# Prints the lowest matching number and exits 0; prints nothing and exits 0
# where there is none. Exits 1 when gh fails: a lookup that could not run is
# not an answer. The caller then holds as it would with no walkthrough ticket
# and says the lookup failed — a hold a person lifts costs less than a look
# nobody takes.

usage() {
  echo "usage: walkthrough-ticket.sh <issue> [--kind <label>] [--human <label>]" >&2
  exit 2
}

ISSUE=""
KIND="user-experience"
HUMAN="ready-for-human"
while [ $# -gt 0 ]; do
  case "$1" in
    --kind)  [ $# -ge 2 ] || usage; KIND="$2"; shift 2 ;;
    --human) [ $# -ge 2 ] || usage; HUMAN="$2"; shift 2 ;;
    -*) usage ;;
    *) [ -z "$ISSUE" ] || usage; ISSUE="${1#\#}"; shift ;;
  esac
done
case "$ISSUE" in ''|*[!0-9]*) usage ;; esac
{ [ -n "$KIND" ] && [ -n "$HUMAN" ]; } || exit 0

# The explicit --limit is load-bearing: gh's default of 30 drops the oldest
# issues silently, and a set's walkthrough ticket is never the newest one.
rows="$(gh issue list --state open --label "$KIND" --label "$HUMAN" \
  --limit 500 --json number,body)" || {
  echo "walkthrough-ticket: gh issue list failed; no answer for #$ISSUE" >&2
  exit 1
}

printf '%s' "$rows" | python3 -c '
import json, re, sys
issue = int(sys.argv[1])
hits = []
for row in json.load(sys.stdin):
    m = re.search(r"<!--\s*kit-blocked-by:([^>]*)-->", row.get("body") or "")
    if m and issue in {int(n) for n in re.findall(r"\d+", m.group(1))}:
        hits.append(row["number"])
if hits:
    print(min(hits))
' "$ISSUE" || {
  echo "walkthrough-ticket: could not read gh's answer for #$ISSUE" >&2
  exit 1
}
