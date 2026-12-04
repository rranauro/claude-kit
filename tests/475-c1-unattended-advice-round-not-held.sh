#!/usr/bin/env bash
set -uo pipefail

# C1: on a PR whose Claude review advises requires investigation, an unattended
# review round that escalated nothing and left no finding for a person closes
# without putting `kit-hold` on the PR.
#
# The round is the review-copilot command, run unattended by the ticket loop's
# hand-off phase; the glossary and the reviewer-script doc describe what that
# round does. None of them may still give the review's advice as a reason the
# round holds the PR. A sentence that names the advice alongside a hold is read
# as a reason to hold unless one of its hold words is negated ("holds nothing",
# "never holds", "is not a hold reason"). A sentence that refers back to the
# advice ("Unattended it is a hold reason") is read the same way, and so is one
# that says the advice can hold only once the round runs unattended.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
REVIEW="$K/commands/review-copilot.md"
HANDOFF="$K/skills/ticket-loop/hand-off.md"
LOOP="$K/skills/ticket-loop/SKILL.md"
SHIP="$K/commands/ship-ticket.md"
PR_REVIEW_DOC="$ROOT/docs/pr-review.md"
LABELS_DOC="$ROOT/docs/labels.md"
RUNNER_DOC="$ROOT/docs/shipping-on-a-runner.md"
TENDING_DOC="$ROOT/docs/tending-on-a-runner.md"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Prints each sentence of the given files that gives the review's advice as a
# reason to hold the PR. Mode `review` adds the review-copilot-only readings:
# a sentence referring back to the advice inside a unit that names it, and a
# sentence in Step 7.5's hold paragraph naming the advice with no negation.
advice_holds() { # mode file...
  python3 - "$ROOT" "$@" <<'PY'
import os, re, sys
root, mode, paths = sys.argv[1], sys.argv[2], sys.argv[3:]
NEG = re.compile(r"^(not|no|never|nor|neither|none|nothing|without|cannot|nobody)$|n[’']t$", re.I)
HOLD = re.compile(r"^(held|hold|holds|holding|kit-hold)$", re.I)
ADV = re.compile(r"\badvice\b|requires[- ]investigation|\binvestigate (advice|votes?)\b", re.I)
ANA = re.compile(r"^(unattended,? |attended,? )?(it|this|that)\b", re.I)

def words(s):
    return [re.sub(r"[^\w’'-]", "", w) for w in s.split()]

def holds_at(ws):
    return [i for i, w in enumerate(ws) if HOLD.match(w)]

def negated(ws, i):
    if any(w and NEG.search(w) for w in ws[max(0, i - 5):i]):
        return True
    return i + 1 < len(ws) and ws[i + 1].lower() in ("nothing", "no", "none", "nobody")

def any_neg(ws):
    return any(w and NEG.search(w) for w in ws)

def units(text):
    for para in re.split(r"\n\s*\n", text):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for u in parts:
            yield " ".join(u.split())

def sentences(u):
    return [s for s in re.split(r"(?<=[.;!?])\s+|(?<=:)\s+(?=[A-Z`*])", u) if s]

def section(text, start, stop):
    m = re.search(start, text, re.M)
    if not m:
        return text
    rest = text[m.start():]
    n = re.search(stop, rest[1:], re.M)
    return rest[: n.start() + 1] if n else rest

for path in paths:
    rel = os.path.relpath(path, root)
    if not os.path.isfile(path):
        print(f"{rel}: (file missing)")
        continue
    text = open(path).read()
    for u in units(text):
        unit_names_advice = bool(ADV.search(u))
        for s in sentences(u):
            ws = words(s)
            hs = holds_at(ws)
            positive = hs and not any(negated(ws, i) for i in hs)
            if ADV.search(s) and positive:
                print(f"{rel}: {s[:260]}")
            elif ADV.search(s) and re.search(r"without the (`?unattended`? )?token\b.*\bcannot hold", s, re.I):
                print(f"{rel}: {s[:260]}")
            elif mode == "review" and unit_names_advice and positive \
                    and ANA.match(re.sub(r"^[-*\s]+", "", s.replace("**", ""))):
                print(f"{rel}: {s[:260]}")
    if mode == "review":
        step = section(text, r"^\*\*Step 7\.5\b", r"^\*\*Step 7\.6\b|^\*\*Step 8\b|^## ")
        for u in units(step):
            uws = words(u)
            if not any(not negated(uws, i) for i in holds_at(uws)):
                continue
            for s in sentences(u):
                if ADV.search(s) and not any_neg(words(s)):
                    print(f"{rel} (Step 7.5): {s[:260]}")
PY
}

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

echo "==> the review round, unattended, on a PR whose review advises investigation"

report "$(advice_holds review "$REVIEW")" \
  "review-copilot gives the Claude review's advice as no reason to hold the PR"

has_closed="$(python3 - "$REVIEW" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
m = re.search(r"^\*\*Step 7\.5\b", text, re.M)
rest = text[m.start():] if m else ""
n = re.search(r"^\*\*Step 7\.6\b|^\*\*Step 8\b", rest[1:], re.M)
step = rest[: n.start() + 1] if n else rest
print("yes" if re.search(r"--add-label kit-review-closed", step) else "")
PY
)"
if [ -n "$has_closed" ]; then
  ok "the round still closes, marking the PR kit-review-closed at Step 7.5"
else
  bad "the round still closes, marking the PR kit-review-closed at Step 7.5"
fi

echo "==> the phase that runs it unattended"

report "$(advice_holds plain "$HANDOFF" "$LOOP" "$SHIP")" \
  "the ticket loop and ship-ticket do not say the unattended round's advice holds the PR"

echo "==> what the docs and glossary say the round does"

report "$(advice_holds plain "$PR_REVIEW_DOC" "$LABELS_DOC" "$RUNNER_DOC" "$TENDING_DOC")" \
  "the docs do not say the review's advice holds the PR"

report "$(advice_holds plain "$GLOSSARY")" \
  "the glossary gives the review's advice as no reason a PR is held"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
