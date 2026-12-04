#!/usr/bin/env bash
set -uo pipefail

# C4: a reader of the glossary's `kit-hold` entry learns that a set's
# walkthrough ticket stands in for a slice's look.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The kit-hold entry, on one line: from its **kit-hold**: term to the next term.
entry="$(python3 - "$GLOSSARY" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
out, inside = [], False
for l in lines:
    if re.match(r"^\*\*`?kit-hold`?\*\*:", l):
        inside = True
    elif inside and (re.match(r"^\*\*[^*]+\*\*:", l) or re.match(r"^#", l)):
        break
    if inside:
        out.append(l)
print(" ".join(" ".join(out).split()))
PY
)"

echo "==> the glossary's kit-hold entry"

[ -n "$entry" ] && ok "CONTEXT.md has a kit-hold entry" || bad "CONTEXT.md has a kit-hold entry"

sentences="$(printf '%s' "$entry" | python3 -c 'import re,sys; print("\n".join(re.split(r"(?<=[.;])\s+", sys.stdin.read())))')"

if printf '%s\n' "$sentences" | grep -iE 'walkthrough (ticket|issue)' | grep -iE '\bslices?\b|\bset\b|set.s' \
   | grep -qiE "look|walk|instead|stands? in|in place of|not held|no hold|rather than|takes? the place"; then
  ok "the entry says a set's walkthrough ticket stands in for a slice's look"
else
  bad "the entry says a set's walkthrough ticket stands in for a slice's look (got: $entry)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
