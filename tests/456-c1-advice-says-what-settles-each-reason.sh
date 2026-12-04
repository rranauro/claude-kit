#!/usr/bin/env bash
set -uo pipefail

# C1: a reviewer reading only the advice of a review that requires
# investigation can tell, for each investigate reason, what to check and what
# outcome settles it — without scrolling to another section.
#
# The page a review writes is the visual-review skill's Template. Its advice is
# everything from the **Advice:** line down to the first section heading that
# is not the advice's own; what to check and what settles each reason must sit
# there, not in a section further down.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The advice block of the skill's page template: from the **Advice:** line to
# the first `## ` heading that does not name the advice, joined onto one line.
advice_block() {
  python3 - "$SKILL" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(r"^#+\s+Template\s*$.*?^```[a-z]*\n(.*?)^```", text, re.M | re.S)
if not m:
    sys.exit(0)
lines = m.group(1).split("\n")
start = next((i for i, l in enumerate(lines) if "**Advice:**" in l), None)
if start is None:
    sys.exit(0)
out = []
for l in lines[start:]:
    if re.match(r"^##\s", l) and not re.search(r"advice", l, re.I):
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
}

echo "==> the advice of a review that requires investigation"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

advice="$(advice_block)"

if [ -n "$advice" ]; then
  ok "the page template opens on an **Advice:** line"
else
  bad "the page template opens on an **Advice:** line (no Template block with an **Advice:** line found)"
fi

if printf '%s' "$advice" | grep -qiE 'investigat'; then
  ok "the advice carries the investigate reasons"
else
  bad "the advice carries the investigate reasons (got: $advice)"
fi

if printf '%s' "$advice" | grep -qiE '\bcheck|look\b|inspect|verify|examine'; then
  ok "the advice says what to check for each reason"
else
  bad "the advice says what to check for each reason (got: $advice)"
fi

if printf '%s' "$advice" | grep -qiE 'settl|outcome|resolv|\bclear(s|ed)?\b|rules? (it )?out|passes (when|if)|fails (when|if)'; then
  ok "the advice says what outcome settles each reason"
else
  bad "the advice says what outcome settles each reason, without scrolling to another section (the advice block names no outcome that settles a reason; got: $advice)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
