#!/usr/bin/env bash
set -uo pipefail

# C3: a review round that escalates, or leaves a finding for a person, still
# holds the PR as it does today.
#
# Today the review-copilot command's Step 7.5 writes `kit-hold` for either
# reason, Step 5 reports a finding left for the person as holding the PR,
# `## Unattended` carries an escalation by that label, and the glossary's
# kit-hold entry names both.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REVIEW="$ROOT/plugins/kit/commands/review-copilot.md"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The units (paragraphs, list items) of a span of the command, one per line.
span_units() { # start-regex stop-regex
  python3 - "$REVIEW" "$1" "$2" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(sys.argv[2], text, re.M)
if not m:
    sys.exit(0)
rest = text[m.start():]
n = re.search(sys.argv[3], rest[1:], re.M)
span = rest[: n.start() + 1] if n else rest
for para in re.split(r"\n\s*\n", span):
    parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
    for u in parts:
        print(" ".join(u.split()))
PY
}

echo "==> the round's hold, at Step 7.5"

step75="$(span_units '^\*\*Step 7\.5\b' '^\*\*Step 7\.6\b|^\*\*Step 8\b')"

if printf '%s\n' "$step75" | grep -iE 'escalat' | grep -iE 'finding for the person|left .{0,40}for (the|a) person' \
   | grep -qiE '\bhold'; then
  ok "Step 7.5 holds a round that escalated, or that left a finding for the person"
else
  bad "Step 7.5 holds a round that escalated, or that left a finding for the person"
fi

if printf '%s\n' "$step75" | grep -qE '^gh pr edit <N> --add-label kit-hold'; then
  ok "Step 7.5 still writes kit-hold on the PR"
else
  bad "Step 7.5 still writes kit-hold on the PR"
fi

if printf '%s\n' "$step75" | grep -qiE 'hold is written first'; then
  ok "the hold is still written before kit-review-closed"
else
  bad "the hold is still written before kit-review-closed"
fi

echo "==> what the round reports, and how it decides the merge unattended"

step5="$(span_units '^\*\*Step 5\b' '^\*\*Step 6\b')"
if printf '%s\n' "$step5" | grep -iE 'left for the person' | grep -qiE 'holds the PR'; then
  ok "Step 5 reports a finding left for the person as holding the PR"
else
  bad "Step 5 reports a finding left for the person as holding the PR"
fi

unattended="$(span_units '^## Unattended\b' '^## ')"
if printf '%s\n' "$unattended" | grep -iE 'escalat' | grep -qiE 'kit-hold'; then
  ok "## Unattended still carries an escalation by kit-hold"
else
  bad "## Unattended still carries an escalation by kit-hold"
fi

if printf '%s\n' "$unattended" | grep -iE 'Escalate instead' | grep -qiE 'leave auto-merge off'; then
  ok "## Unattended still leaves auto-merge off on an escalation"
else
  bad "## Unattended still leaves auto-merge off on an escalation"
fi

echo "==> the glossary's kit-hold entry"

entry="$(python3 - "$GLOSSARY" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
out, inside = [], False
for l in lines:
    if re.match(r"^\*\*`?kit-hold`?\*\*:", l):
        inside = True
    elif inside and (re.match(r"^\*\*[^*]+\*\*:", l) or re.match(r"^#", l) or not l.strip()):
        break
    if inside:
        out.append(l)
print(" ".join(" ".join(out).split()))
PY
)"

if printf '%s' "$entry" | grep -qiE 'escalated a finding'; then
  ok "the glossary still names the review pass escalating a finding"
else
  bad "the glossary still names the review pass escalating a finding (got: $entry)"
fi

if printf '%s' "$entry" | grep -qiE 'left (one|a finding) for the person'; then
  ok "the glossary still names a finding left for the person"
else
  bad "the glossary still names a finding left for the person (got: $entry)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
