#!/usr/bin/env bash
set -uo pipefail

# C3: a person typing `/kit:review-copilot <PR>`, attended or unattended, gets
# the same round they get today.
#
# The round a person gets is what the command's prompt tells the agent to do.
# These are the parts of it a person sees: it resolves as a command they can
# type, takes a PR number and `unattended`, collates the three sources, closes
# the round with its marker, re-reviews attended over a closed round, and ends
# by arming auto-merge — asking first attended, deciding itself unattended, and
# recording a decline as kit-hold. Where the command hands its body to an agent
# or skill it names, that file's text counts as the round's too.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

check() { # pattern description
  if [ -n "$(grep -iE -- "$1" <<<"$ROUND")" ]; then ok "$2"; else bad "$2"; fi
}

ENTRY=""
for p in "$K/commands/review-copilot.md" "$K/skills/review-copilot/SKILL.md"; do
  [ -f "$p" ] && { ENTRY="$p"; break; }
done

echo "==> /kit:review-copilot is a command a person can type"

if [ -n "$ENTRY" ]; then
  ok "review-copilot resolves to a command or skill in the kit"
else
  bad "review-copilot resolves to a command or skill in the kit"
fi

if [ -n "$ENTRY" ] && sed -n '1,/^---$/{p;}' "$ENTRY" | sed -n '2,/^---$/p' | grep -iE '^user-invocable:[[:space:]]*false' >/dev/null; then
  bad "review-copilot is not hidden from the person typing it"
else
  ok "review-copilot is not hidden from the person typing it"
fi

# The round's text: the entry file, plus any agent or skill it names.
ROUND="$(python3 - "$K" "$ENTRY" <<'PY'
import os, re, sys
k, entry = sys.argv[1], sys.argv[2]
if not entry or not os.path.isfile(entry):
    sys.exit()
text = open(entry).read()
parts = [text]
for name in sorted(set(re.findall(r"`/?kit:([\w-]+)", text))):
    for p in (f"{k}/agents/{name}.md", f"{k}/skills/{name}/SKILL.md"):
        if os.path.isfile(p):
            parts.append(open(p).read())
print("\n\n".join(" ".join(t.split()) for t in parts))
PY
)"

echo "==> it takes what a person types"

check '\$ARGUMENTS' "it reads the arguments typed after it"
check 'PR number' "a PR number picks the PR"
check '`unattended`' "\`unattended\` says nobody is watching"

echo "==> it collates and closes the round"

check 'copilot' "it collates Copilot's review"
check '<!-- claude-pr-review -->|Claude review' "it collates the Claude review"
check '<!-- kit-shape-review -->' "it collates the shape review"
check '<!-- kit-review-closed -->' "it closes the round with its marker"
check 'Attended, a present marker does not stop' "attended, a closed round is re-reviewed"
check 'Unattended, a present marker means stop' "unattended, a closed round stops"

echo "==> it ends by arming auto-merge"

check 'gh pr merge [^ ]+ --auto' "it arms auto-merge with gh pr merge --auto"
check 'ask the user before enabling' "attended, it asks before arming"
check 'Enable auto-merge \(<method>\) for PR' "attended, the question names the method and the PR"
check 'If the user declines, record it as `kit-hold`' "attended, a decline is recorded as kit-hold"
check 'decide the merge yourself' "unattended, it decides the merge itself"
check 'Escalate instead' "unattended, it escalates instead of arming when the gates fail"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
