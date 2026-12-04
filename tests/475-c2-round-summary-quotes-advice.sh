#!/usr/bin/env bash
set -uo pipefail

# C2: the summary an unattended review round leaves on the PR, on a PR whose
# Claude review advises requires investigation, still quotes the advice and
# each investigate reason, with the agent it came from.
#
# The round is the review-copilot command. Its Step 5 summary is what Step 7.5
# posts on the PR as the round's closing comment; Step 2 is where the advice
# and its reasons are read off the Claude review and carried to Step 5.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REVIEW="$ROOT/plugins/kit/commands/review-copilot.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The units (paragraphs, list items) of one step of the command, one per line.
step_units() { # start-regex stop-regex
  python3 - "$REVIEW" "$1" "$2" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(sys.argv[2], text, re.M)
if not m:
    sys.exit(0)
rest = text[m.start():]
n = re.search(sys.argv[3], rest[1:], re.M)
step = rest[: n.start() + 1] if n else rest
for para in re.split(r"\n\s*\n", step):
    parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
    for u in parts:
        print(" ".join(u.split()))
PY
}

echo "==> the advice is read off the Claude review and carried to the summary"

[ -f "$REVIEW" ] && ok "plugins/kit/commands/review-copilot.md exists" \
  || bad "plugins/kit/commands/review-copilot.md exists"

step2="$(step_units '^\*\*Step 2\b' '^\*\*Step 3\b')"
if printf '%s\n' "$step2" | grep -iE 'advice' | grep -iE 'investigate reasons?|reasons?' \
   | grep -iE '\bagent' | grep -qiE 'Step 5'; then
  ok "Step 2 carries the advice and its investigate reasons, each with its agent, to Step 5"
else
  bad "Step 2 carries the advice and its investigate reasons, each with its agent, to Step 5"
fi

echo "==> the summary quotes them"

step5="$(step_units '^\*\*Step 5\b' '^\*\*Step 6\b')"
quote="$(printf '%s\n' "$step5" | grep -iE 'quot' | grep -iE 'advice')"
if [ -n "$quote" ]; then
  ok "Step 5's summary quotes the Claude review's advice"
else
  bad "Step 5's summary quotes the Claude review's advice"
fi

if printf '%s\n' "$quote" | grep -iE 'requires investigation|investigate' | grep -iE '\breasons?\b' \
   | grep -qiE 'agent'; then
  ok "the quote gives each investigate reason with the agent it came from"
else
  bad "the quote gives each investigate reason with the agent it came from (got: $quote)"
fi

if printf '%s\n' "$quote" | grep -qiE '\battended only\b|only (when|where) attended|not unattended|except unattended'; then
  bad "the quote is written unattended too (got: $quote)"
else
  ok "the quote is written unattended too"
fi

echo "==> the summary is what the round leaves on the PR"

step75="$(step_units '^\*\*Step 7\.5\b' '^\*\*Step 7\.6\b|^\*\*Step 8\b')"
if printf '%s\n' "$step75" | grep -qF '<!-- kit-review-closed -->' \
   && printf '%s\n' "$step75" | grep -qiE 'Step 5 summary'; then
  ok "Step 7.5 posts the Step 5 summary as the round's closing comment"
else
  bad "Step 7.5 posts the Step 5 summary as the round's closing comment"
fi

if printf '%s\n' "$step75" | grep -qiE 'whatever the outcome, and in both modes|in both modes'; then
  ok "Step 7.5 posts it in both modes, whatever the outcome"
else
  bad "Step 7.5 posts it in both modes, whatever the outcome"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
