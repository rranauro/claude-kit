#!/usr/bin/env bash
set -uo pipefail

# C3: a review whose advice is trust automation, with nothing suspected, reads
# as it does today: no walkthrough steps above the Gist.
#
# Today the visual-review skill writes no walkthrough step when the advice is
# trust automation and nothing is suspected, and its advice says in one line
# what each agent judged. Both must still hold once steps can sit above the
# Gist.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> a trust-automation review with nothing suspected"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

# Some paragraph of the skill ties trust automation with nothing suspected to
# a page with no walkthrough steps.
if python3 - "$SKILL" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
paras = [" ".join(p.split()) for p in re.split(r"\n\s*\n", text)]
for p in paras:
    for s in re.split(r"(?<=[.!?])\s+(?=[A-Z\"*])", p):
        if (re.search(r"trust automation", s, re.I)
                and re.search(r"(nothing|no\b[^.]{0,30})\s*(is\s+)?suspect", s, re.I)
                and re.search(r"\bNone\b|\bno (walkthrough|steps?)\b|\bomit|\bdrop|\bskip|leave[sd]? out|without (a |any )?(walkthrough|steps?)", s, re.I)):
            sys.exit(0)
sys.exit(1)
PY
then
  ok "with trust automation and nothing suspected, the skill writes no walkthrough steps"
else
  bad "with trust automation and nothing suspected, the skill writes no walkthrough steps (no sentence ties the two together)"
fi

advice_line="$(grep -m1 -E '^\*\*Advice:\*\*' "$SKILL")"
if printf '%s' "$advice_line" | grep -q 'trust automation'; then
  ok "the page still opens on the advice, trust automation among its values"
else
  bad "the page still opens on the advice, trust automation among its values (got: $advice_line)"
fi

if tr '\n' ' ' < "$SKILL" | tr -s ' ' | grep -qiE 'trust automation[^.]{0,40}say in one line[^.]{0,20}what each agent judged|what each agent judged'; then
  ok "with trust automation the advice still says in one line what each agent judged"
else
  bad "with trust automation the advice still says in one line what each agent judged"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
