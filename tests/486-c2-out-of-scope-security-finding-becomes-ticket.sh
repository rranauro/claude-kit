#!/usr/bin/env bash
set -uo pipefail

# C2: every finding the review round judges outside the ticket's acceptance
# criteria that has a security or privacy implication becomes a ticket in the
# project's tracker, marked `ready-for-agent`, unless an open issue already
# covers it. The ticket names who is exposed and to what.
#
# The round is the review-copilot command. What it says is read together with
# any kit script it names, so filing the ticket may live in either. Unattended,
# the round runs under the ship grant: where the round files with
# `gh issue create`, that grant must not deny it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
REVIEW="$K/commands/review-copilot.md"
SHIP_GRANT="$K/scripts/ship-settings.json"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Prints the units (paragraphs, list items, code-block lines) of review-copilot
# and of every kit script it names, one per line, each prefixed by its file.
corpus() {
  python3 - "$ROOT" "$REVIEW" <<'PY'
import os, re, sys
root, review = sys.argv[1], sys.argv[2]
if not os.path.isfile(review):
    sys.exit(0)
text = open(review).read()
paths = [review]
for name in sorted(set(re.findall(r"\$\{CLAUDE_PLUGIN_ROOT\}/scripts/([\w.-]+)", text))):
    p = os.path.join(root, "plugins/kit/scripts", name)
    if os.path.isfile(p):
        paths.append(p)
for p in paths:
    rel = os.path.relpath(p, root)
    for para in re.split(r"\n\s*\n", open(p).read()):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for u in parts:
            u = " ".join(u.split())
            if u:
                print(f"{rel}: {u}")
PY
}

OUT='outside the diff|out[- ]of[- ]scope|outside (the|this|its) (ticket|PR|pull request)|acceptance criteria|(does not|doesn.t|not) belong'

units="$(corpus)"

echo "==> an out-of-scope security or privacy finding becomes a ticket"

[ -f "$REVIEW" ] && ok "plugins/kit/commands/review-copilot.md exists" \
  || bad "plugins/kit/commands/review-copilot.md exists"

filing="$(printf '%s\n' "$units" | grep -iE 'security|privacy' | grep -iE "$OUT" \
  | grep -iE '\b(ticket|issue)s?\b' | grep -iE '\b(file[sd]?|filing|open(s|ed)?|creat(e|es|ed)|becomes?|raise[sd]?)\b')"
if [ -n "$filing" ]; then
  ok "the round files a ticket for an out-of-scope finding with a security or privacy implication"
else
  bad "the round files a ticket for an out-of-scope finding with a security or privacy implication"
fi

if printf '%s\n' "$units" | grep -iE 'privacy' | grep -iE '\b(ticket|issue)s?\b' | grep -qiE 'security'; then
  ok "the round names privacy alongside security as an implication that files a ticket"
else
  bad "the round names privacy alongside security as an implication that files a ticket"
fi

echo "==> the ticket is marked ready-for-agent"

if printf '%s\n' "$units" | grep -F 'ready-for-agent' | grep -qiE '\b(ticket|issue|label)s?\b'; then
  ok "the ticket the round files is marked ready-for-agent"
else
  bad "the ticket the round files is marked ready-for-agent"
fi

echo "==> unless an open issue already covers it"

dedupe="$(printf '%s\n' "$units" | grep -iE '\bopen\b' | grep -iE '\b(issue|ticket)s?\b' \
  | grep -iE 'already|existing|covers|covered|duplicate')"
if [ -n "$dedupe" ]; then
  ok "the round files no ticket where an open issue already covers the finding"
else
  bad "the round files no ticket where an open issue already covers the finding"
fi

echo "==> the ticket names who is exposed and to what"

exposed="$(printf '%s\n' "$units" | grep -iE '\bexposed\b' | grep -iE '\bwho(m)?\b' \
  | grep -iE '\b(ticket|issue|body)s?\b')"
if [ -n "$exposed" ]; then
  ok "the ticket's body names who is exposed and to what"
else
  bad "the ticket's body names who is exposed and to what"
fi

echo "==> the unattended round may file it"

if printf '%s\n' "$units" | grep -qF 'gh issue create'; then
  if python3 - "$SHIP_GRANT" <<'PY'
import json, sys
deny = json.load(open(sys.argv[1]))["permissions"].get("deny", [])
sys.exit(1 if any(d.startswith("Bash(gh issue create") for d in deny) else 0)
PY
  then
    ok "the ship grant the unattended round runs under does not deny the gh issue create it names"
  else
    bad "the ship grant the unattended round runs under does not deny the gh issue create it names"
  fi
else
  ok "the round names no gh issue create for the ship grant to deny"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
