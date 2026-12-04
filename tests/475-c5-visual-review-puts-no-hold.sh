#!/usr/bin/env bash
set -uo pipefail

# C5: `kit:visual-review`, run in a session, puts no hold on a PR; the person
# decides after reading it.
#
# The skill is plugins/kit/skills/visual-review/SKILL.md, and docs/commands.md
# lists it. Neither may have it write `kit-hold` or say its advice holds the PR,
# and the skill must still leave the decision to the person reading it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"
COMMANDS="$ROOT/docs/commands.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Sentences that give the review's advice as a reason to hold the PR: the
# advice named beside a hold word, none of whose hold words is negated.
advice_holds() { # file, or - for stdin
  python3 -c "$ADVICE_HOLDS_PY" "$1"
}
ADVICE_HOLDS_PY="$(cat <<'PY'
import re, sys
NEG = re.compile(r"^(not|no|never|nor|neither|none|nothing|without|cannot|nobody)$|n[’']t$", re.I)
HOLD = re.compile(r"^(held|hold|holds|holding|kit-hold)$", re.I)
ADV = re.compile(r"\badvice\b|requires[- ]investigation|\binvestigate (advice|votes?)\b", re.I)
def words(s):
    return [re.sub(r"[^\w’'-]", "", w) for w in s.split()]
def negated(ws, i):
    if any(w and NEG.search(w) for w in ws[max(0, i - 5):i]):
        return True
    return i + 1 < len(ws) and ws[i + 1].lower() in ("nothing", "no", "none", "nobody")
text = sys.stdin.read() if sys.argv[1] == "-" else open(sys.argv[1]).read()
for para in re.split(r"\n\s*\n", text):
    for u in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para):
        u = " ".join(u.split())
        for s in re.split(r"(?<=[.;!?])\s+", u):
            ws = words(s)
            hs = [i for i, w in enumerate(ws) if HOLD.match(w)]
            if ADV.search(s) and hs and not any(negated(ws, i) for i in hs):
                print("    " + s[:260])
PY
)"

echo "==> kit:visual-review run in a session"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

writes="$(grep -nE 'kit-hold' "$SKILL")"
if [ -z "$writes" ]; then
  ok "the skill writes no kit-hold on the PR"
else
  bad "the skill writes no kit-hold on the PR (found: $writes)"
fi

found="$(advice_holds "$SKILL")"
if [ -z "$found" ]; then
  ok "the skill does not say its advice holds the PR"
else
  bad "the skill does not say its advice holds the PR (found:
$found)"
fi

if grep -qiE 'you do not post|post(s)? nothing' "$SKILL"; then
  ok "the skill posts nothing on the PR unasked"
else
  bad "the skill posts nothing on the PR unasked"
fi

if grep -qiE 'reviewer owns Approve and Merge|advice is advice only|person decides|reviewer decides' "$SKILL"; then
  ok "the skill leaves the decision to the person who reads it"
else
  bad "the skill leaves the decision to the person who reads it"
fi

echo "==> the commands list"

row="$(grep -E '^\| `kit:visual-review` \|' "$COMMANDS")"
if [ -n "$row" ] && ! printf '%s' "$row" | grep -qiE 'kit-hold'; then
  ok "docs/commands.md lists the skill without a hold"
else
  bad "docs/commands.md lists the skill without a hold (got: $row)"
fi

found="$(printf '%s\n' "$row" | advice_holds -)"
if [ -z "$found" ]; then
  ok "docs/commands.md does not say the skill's advice holds the PR"
else
  bad "docs/commands.md does not say the skill's advice holds the PR (found:
$found)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
