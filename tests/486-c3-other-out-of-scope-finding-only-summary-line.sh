#!/usr/bin/env bash
set -uo pipefail

# C3: every out-of-scope finding without a security or privacy implication
# produces nothing beyond a line in the round's summary.
#
# The round is the review-copilot command. Such a finding is listed in the
# summary, and the round takes no other action for it: no fix, no question left
# for the person at the top of the PR body, no hold, no label, no record. A
# sentence naming an out-of-scope finding alongside one of those outcomes is
# read as producing it unless the sentence negates or drops it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REVIEW="$ROOT/plugins/kit/commands/review-copilot.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

# Prints each sentence of review-copilot that matches the given mode:
#   acted  — names an out-of-scope finding and an outcome beyond the summary
#            line, with no negation
#   listed — names an out-of-scope finding and the summary that lists it
#   bare   — names an out-of-scope finding and says it gets no label, record or write
sentences() { # mode
  python3 - "$REVIEW" "$1" <<'PY'
import os, re, sys
path, mode = sys.argv[1], sys.argv[2]
if not os.path.isfile(path):
    sys.exit(0)
OUT = re.compile(r"outside the diff|out[- ]of[- ]scope|outside (the|this|its) (ticket|PR|pull request)|outside (the|its|this) (ticket'?s? )?acceptance criteria|design signal", re.I)
SEC = re.compile(r"security|privacy", re.I)
ACT = re.compile(r"treat(ed|s)? (it|them)? ?as \**Belongs|`fixed`|apply (the|a) fix|\bfix(es|ed)? it\b|left for the person|kit-hold|holds? the PR|withholds? the merge|--add-label", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|none|nothing|without|instead of|rather than|cannot|dropped)\b|n['’]t\b", re.I)
SUMMARY = re.compile(r"\bsummary\b", re.I)
BARE = re.compile(r"\bno (label|record|write)s?\b|takes no write|\bnothing\b|that is all", re.I)

def units(text):
    for para in re.split(r"\n\s*\n", text):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for u in parts:
            yield " ".join(u.split())

def split(u):
    return [s for s in re.split(r"(?<=[.;!?])\s+|(?<=:)\s+(?=[A-Z`*])", u) if s]

for u in units(open(path).read()):
    for s in split(u):
        if not OUT.search(s) or SEC.search(s):
            continue
        if mode == "acted" and ACT.search(s) and not NEG.search(s):
            print(s[:260])
        elif mode == "listed" and SUMMARY.search(s):
            print(s[:260])
        elif mode == "bare" and BARE.search(s):
            print(s[:260])
PY
}

echo "==> an out-of-scope finding is a line in the round's summary"

[ -f "$REVIEW" ] && ok "plugins/kit/commands/review-copilot.md exists" \
  || bad "plugins/kit/commands/review-copilot.md exists"

if [ -n "$(sentences listed)" ]; then
  ok "the round's summary lists an out-of-scope finding"
else
  bad "the round's summary lists an out-of-scope finding"
fi

if [ -n "$(sentences bare)" ]; then
  ok "the round says an out-of-scope finding takes no label, record or write"
else
  bad "the round says an out-of-scope finding takes no label, record or write"
fi

echo "==> and nothing beyond it"

report "$(sentences acted)" \
  "no out-of-scope finding is fixed, left for the person, or holds the PR"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
