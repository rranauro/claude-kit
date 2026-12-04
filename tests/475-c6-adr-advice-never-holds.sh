#!/usr/bin/env bash
set -uo pipefail

# C6: the repo's decision records say the review's advice never holds a PR by
# itself, and name the rejected alternative — an unattended round holds because
# nobody else will read the votes — superseding #407's criterion on that point.
#
# The decision records are docs/adr/*.md. One of them must carry all three:
# the decision, the alternative marked rejected, and the supersession of #407.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADR_DIR="$ROOT/docs/adr"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# For each decision record, one line: the file, then which of the three it
# carries — decision, rejected, supersedes — as 1 or 0.
judge() {
  python3 - "$ADR_DIR" <<'PY'
import glob, os, re, sys
NEG = re.compile(r"^(not|no|never|nor|neither|none|nothing|cannot)$|n[’']t$", re.I)
HOLD = re.compile(r"^(held|hold|holds|holding|kit-hold)$", re.I)
ADV = re.compile(r"\badvice\b|requires[- ]investigation", re.I)

def words(s):
    return [re.sub(r"[^\w’'#-]", "", w) for w in s.split()]

def negated(ws, i):
    if any(w and NEG.search(w) for w in ws[max(0, i - 5):i]):
        return True
    return i + 1 < len(ws) and ws[i + 1].lower() in ("nothing", "no", "none")

for path in sorted(glob.glob(os.path.join(sys.argv[1], "*.md"))):
    text = open(path).read()
    flat = " ".join(text.split())
    sents = re.split(r"(?<=[.;!?])\s+", flat)
    decision = any(
        ADV.search(s) and any(HOLD.match(w) and negated(words(s), i) for i, w in enumerate(words(s)))
        for s in sents
    )
    units = []
    for para in re.split(r"\n\s*\n", text):
        units += [" ".join(u.split()) for u in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)]
    rejected = any(
        re.search(r"unattended", u, re.I)
        and re.search(r"\bhold", u, re.I)
        and re.search(r"\bvotes?\b|\badvice\b", u, re.I)
        and re.search(r"nobody|no one|no person|no-one|nobody else|no other", u, re.I)
        and re.search(r"reject", u, re.I)
        for u in units
    )
    supersedes = any(
        re.search(r"#407\b", s) and re.search(r"supersed", s, re.I) for s in sents
    )
    print(f"{os.path.basename(path)} {int(bool(decision))} {int(rejected)} {int(supersedes)}")
PY
}

echo "==> the decision records"

[ -d "$ADR_DIR" ] && ok "docs/adr exists" || bad "docs/adr exists"

verdicts="$(judge)"

if printf '%s\n' "$verdicts" | awk '$2 == 1' | grep -q .; then
  ok "a decision record says the review's advice never holds a PR by itself"
else
  bad "a decision record says the review's advice never holds a PR by itself (no record in docs/adr names the advice beside a negated hold)"
fi

if printf '%s\n' "$verdicts" | awk '$3 == 1' | grep -q .; then
  ok "a decision record names, as rejected, an unattended round holding because nobody else will read the votes"
else
  bad "a decision record names, as rejected, an unattended round holding because nobody else will read the votes"
fi

if printf '%s\n' "$verdicts" | awk '$4 == 1' | grep -q .; then
  ok "a decision record says it supersedes #407's criterion"
else
  bad "a decision record says it supersedes #407's criterion (no record names #407 beside a supersession)"
fi

if printf '%s\n' "$verdicts" | awk '$2 == 1 && $3 == 1 && $4 == 1' | grep -q .; then
  ok "one record carries the decision, the rejected alternative and the supersession"
else
  bad "one record carries the decision, the rejected alternative and the supersession"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
