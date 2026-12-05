#!/usr/bin/env bash
set -uo pipefail

# C4: docs/commands.md no longer lists `review-copilot` as an exception to the
# rule that a handoff target names no model.
#
# The rule is the table row saying a command another prompt hands off to may
# not name a model or effort. The exception is wherever the doc names a
# handoff target that carries a model pin anyway — today the paragraph under
# that table naming the commands that carry a description beside a model pin.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$ROOT/docs/commands.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

units() {
  python3 - "$DOC" <<'PY'
import os, re, sys
p = sys.argv[1]
if os.path.isfile(p):
    for para in re.split(r"\n\s*\n", open(p).read()):
        for u in re.split(r"\n(?=\s*(?:[-*|]|\d+\.) )", para):
            print(" ".join(u.split()))
PY
}

if [ -f "$DOC" ]; then ok "docs/commands.md exists"; else bad "docs/commands.md exists"; fi

U="$(units)"

echo "==> the rule still stands"

if [ -n "$(grep -iE 'hands? off to' <<<"$U" | grep -E '\|[[:space:]]*No\b')" ]; then
  ok "the doc still says a command another prompt hands off to names no model"
else
  bad "the doc still says a command another prompt hands off to names no model"
fi

echo "==> review-copilot is not an exception to it"

# Sentence by sentence, so a passage saying review-copilot is not an exception
# does not read as one saying it is.
found="$(python3 - "$DOC" <<'PY'
import os, re, sys
p = sys.argv[1]
if not os.path.isfile(p):
    sys.exit()
EXC = re.compile(r"exception|beside a model|model pin|pins? a model|names? a model|carr(y|ies) (a|one) (model|pin)", re.I)
NEG = re.compile(r"\b(not|no longer|never|neither|nor|none)\b|n['’]t\b", re.I)
for para in re.split(r"\n\s*\n", open(p).read()):
    for unit in re.split(r"\n(?=\s*(?:[-*|]|\d+\.) )", para):
        unit = " ".join(unit.split())
        for s in re.split(r"(?<=[.;:!?])\s+", unit):
            if "review-copilot" in s and EXC.search(s) and not NEG.search(s):
                print(s[:400])
PY
)"
if [ -z "$found" ]; then
  ok "no passage names review-copilot as a handoff target that keeps a model pin"
else
  bad "no passage names review-copilot as a handoff target that keeps a model pin (found:
$(printf '%s\n' "$found" | cut -c1-400 | sed 's/^/    /'))"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
