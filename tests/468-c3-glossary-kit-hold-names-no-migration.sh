#!/usr/bin/env bash
set -uo pipefail

# C3: a reader of the glossary's `kit-hold` entry finds no migration among its
# reasons.
#
# The entry runs from its **kit-hold**: line to the next blank line. A migration
# may be mentioned only to say it is not a reason: a negation within four words
# of it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> the glossary's kit-hold entry"

entry="$(python3 - "$GLOSSARY" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
start = next((i for i, l in enumerate(lines) if re.match(r"^\*\*kit-hold\*\*:", l)), None)
if start is None:
    sys.exit()
out = []
for l in lines[start:]:
    if not l.strip():
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
)"

if [ -n "$entry" ]; then
  ok "CONTEXT.md has a kit-hold entry"
else
  bad "CONTEXT.md has a kit-hold entry"
fi

found="$(printf '%s' "$entry" | python3 -c '
import re, sys
words = sys.stdin.read().split()
NEG = re.compile(r"^(not|no|never|nor|neither|none|without|isn.t|is.?n.t|doesn.t|does.?n.t)$", re.I)
for i, w in enumerate(words):
    if re.search(r"migration", w, re.I):
        window = words[max(0, i - 4):i + 5]
        if not any(NEG.match(re.sub(r"[^\w\x27’]", "", x)) for x in window):
            print(" ".join(words[max(0, i - 10):i + 4]))
')"
if [ -n "$entry" ] && [ -z "$found" ]; then
  ok "the kit-hold entry gives no migration among its reasons"
else
  bad "the kit-hold entry gives no migration among its reasons (found: ...$found)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
