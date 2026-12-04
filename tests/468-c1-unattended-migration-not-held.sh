#!/usr/bin/env bash
set -uo pipefail

# C1: a person reviewing a PR whose plan was designed unattended and whose
# change adds a migration, with no other reason to hold it, finds it not held,
# and its Gist gives no migration as a reason to hold.
#
# Whether a derived plan's PR is held is decided by the prose the hand-off
# phase follows, restated where the prepare phase and the design command's
# unattended mode describe that hold; the Gist is written by the visual-pr
# skill. None of them may still make a migration a reason the
# PR is held. A sentence that names a migration alongside a hold is read as a
# reason to hold unless a negation sits between the migration and its nearest
# hold word ("a migration does not hold it", "claims no hold").

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HANDOFF="$ROOT/plugins/kit/skills/ticket-loop/hand-off.md"
PREPARE="$ROOT/plugins/kit/skills/ticket-loop/prepare.md"
DESIGN="$ROOT/plugins/kit/commands/design.md"
VISUAL_PR="$ROOT/plugins/kit/skills/visual-pr/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Sentences of stdin that give a migration as a reason to hold.
migration_holds() {
  python3 -c '
import re, sys
HOLD = re.compile(r"\b(held|holds?|holding|kit-hold)\b", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|none|without)\b|n.t\b", re.I)
MIG = re.compile(r"\bmigrations?\b", re.I)
text = " ".join(sys.stdin.read().split())
for s in re.split(r"(?<=[.;:!?])\s+(?=[A-Z`*>\-(])", text):
    holds = list(HOLD.finditer(s))
    if not holds:
        continue
    for m in MIG.finditer(s):
        h = min(holds, key=lambda h: abs(h.start() - m.start()))
        a, b = (m.end(), h.start()) if h.start() > m.start() else (h.end(), m.start())
        if not NEG.search(s[a:b]):
            print("    " + s[:240])
            break
'
}

echo "==> a derived plan's PR that adds a migration, with no other reason to hold it"

for f in "$HANDOFF" "$PREPARE" "$DESIGN" "$VISUAL_PR"; do
  [ -f "$f" ] || bad "${f#$ROOT/} exists"
done

found="$(migration_holds < "$HANDOFF")"
if [ -z "$found" ]; then
  ok "the hand-off phase gives no migration as a reason to hold the PR"
else
  bad "the hand-off phase gives no migration as a reason to hold the PR (found:
$found)"
fi

held_lines="$(grep -iE '^[[:space:]>]*Held:.*migration' "$HANDOFF")"
if [ -z "$held_lines" ]; then
  ok "no hold comment the hand-off phase posts names a migration"
else
  bad "no hold comment the hand-off phase posts names a migration (found: $held_lines)"
fi

found="$(migration_holds < "$PREPARE")"
if [ -z "$found" ]; then
  ok "the prepare phase says a migration does not decide whether the PR is held"
else
  bad "the prepare phase says a migration does not decide whether the PR is held (found:
$found)"
fi

found="$(migration_holds < "$DESIGN")"
if [ -z "$found" ]; then
  ok "the design command's unattended mode sends no migration to a hold at the PR"
else
  bad "the design command's unattended mode sends no migration to a hold at the PR (found:
$found)"
fi

echo "==> its Gist"

found="$(migration_holds < "$VISUAL_PR")"
if [ -z "$found" ]; then
  ok "the visual-pr skill's Gist gives no migration as a reason to hold"
else
  bad "the visual-pr skill's Gist gives no migration as a reason to hold (found:
$found)"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
