#!/usr/bin/env bash
set -uo pipefail

# C4: attended, the Claude review's advice is still shown to the person before
# they are asked whether to enable auto-merge.
#
# The question is asked at the review-copilot command's Step 8; the advice it
# shows is the one Step 5's summary quotes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REVIEW="$ROOT/plugins/kit/commands/review-copilot.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Step 8 of the command, one unit (paragraph, list item, quoted line) per line,
# in order.
step8="$(python3 - "$REVIEW" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(r"^\*\*Step 8\b", text, re.M)
if not m:
    sys.exit(0)
rest = text[m.start():]
n = re.search(r"^## |^\*\*Step 9\b", rest[1:], re.M)
step = rest[: n.start() + 1] if n else rest
for para in re.split(r"\n\s*\n", step):
    for u in re.split(r"\n(?=\s*(?:[-*>]|\d+\.) )", para):
        print(" ".join(u.split()))
PY
)"

echo "==> attended, the auto-merge question"

[ -n "$step8" ] && ok "review-copilot has a Step 8" || bad "review-copilot has a Step 8"

question_at="$(printf '%s\n' "$step8" | grep -niE 'Enable auto-merge.*\?' | head -1 | cut -d: -f1)"
if [ -n "$question_at" ]; then
  ok "Step 8 asks the person whether to enable auto-merge"
else
  bad "Step 8 asks the person whether to enable auto-merge"
fi

show="$(printf '%s\n' "$step8" | grep -iE 'advice' | grep -iE '\bshow|quote|present|print' \
  | grep -iE 'above the question|before (asking|the question|you ask|it asks)|ahead of the question')"
if [ -n "$show" ]; then
  ok "Step 8 shows the Claude review's advice above the question"
else
  bad "Step 8 shows the Claude review's advice above the question"
fi

if printf '%s\n' "$show" | grep -qiE 'requires investigation|investigat|Step 5'; then
  ok "what it shows is the requires-investigation advice Step 5 quoted"
else
  bad "what it shows is the requires-investigation advice Step 5 quoted (got: $show)"
fi

if printf '%s\n' "$show" | grep -qiE 'unattended only|only unattended|only when unattended|only (when )?held'; then
  bad "the advice is shown attended, to the person (got: $show)"
else
  ok "the advice is shown attended, to the person"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
