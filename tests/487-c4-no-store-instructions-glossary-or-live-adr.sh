#!/usr/bin/env bash
set -uo pipefail

# C4: an agent reading the glossary, the docs or any prompt file finds no
# instruction to read or write the observation store. The glossary no longer
# defines **observation** or **kit-pinned**. The ADR that placed the store reads
# as superseded or is gone.
#
# "Any prompt file" is everything shipped under plugins/kit — commands, skills,
# agents, hooks and the scripts and grants they call. "The docs" are docs/*.md,
# the README, the glossary and the project instructions. ADRs are records of
# decisions, not instructions, so only the one that placed the store is read,
# and only for whether it still stands.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
GLOSSARY="$ROOT/CONTEXT.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | head -n 15 | sed 's/^/    /'))"; fi
}

docs() {
  for f in "$ROOT"/docs/*.md "$ROOT/README.md" "$GLOSSARY" "$ROOT/CLAUDE.md"; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
}

echo "==> no prompt file or doc sends an agent to the store"

[ -d "$K" ] && ok "plugins/kit exists" || bad "plugins/kit exists"

found="$(grep -rnE 'observe\.sh|kit:observations\b|/kit:observe\b' "$K" $(docs) 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "nothing names the store's script, skill or command"

# Each sentence that speaks of the store and is not saying the kit leaves it
# alone: a doc may still say an old store file is left in place, unread.
found="$(python3 - "$ROOT" "$K" $(docs) <<'PY'
import os, re, sys
root, k, docs = sys.argv[1], sys.argv[2], sys.argv[3:]
STORE = re.compile(r"observation[- ]store|observations\.jsonl|observation records?\b|\brecords? (in|from|to) the store\b", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|none|nothing|without|instead of|rather than|cannot|unread|untouched|ignored|ignores|left in place|leaves it|leave it)\b|n['’]t\b", re.I)

def units(text):
    for para in re.split(r"\n\s*\n", text):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*|]|\d+\.) )", para)
        for u in parts:
            yield " ".join(u.split())

paths = list(docs)
for dirpath, _, files in os.walk(k):
    paths += [os.path.join(dirpath, f) for f in sorted(files)]
for path in paths:
    try:
        text = open(path).read()
    except (UnicodeDecodeError, OSError):
        continue
    for u in units(text):
        for s in re.split(r"(?<=[.;!?])\s+", u):
            if STORE.search(s) and not NEG.search(s):
                print(f"{os.path.relpath(path, root)}: {s[:240]}")
PY
)"
report "$found" "no sentence tells an agent to read or write the observation store"

echo "==> the glossary defines neither term"

if [ -f "$GLOSSARY" ]; then
  ok "CONTEXT.md exists"
  found="$(grep -niE '^\*\*(observations?|observation store|kit-pinned)\*\*' "$GLOSSARY")"
  report "$found" "CONTEXT.md has no entry for observation or kit-pinned"
else
  bad "CONTEXT.md exists"
fi

echo "==> the ADR that placed the store is superseded or gone"

adr="$(ls "$ROOT"/docs/adr/0005-*.md 2>/dev/null | head -n 1)"
if [ -z "$adr" ]; then
  ok "ADR 0005 is gone"
else
  # The status sits under the title, as the other superseded ADRs carry it; a
  # "partially superseded" status says the decision still stands in part.
  head="$(sed -n '2,10p' "$adr")"
  if printf '%s\n' "$head" | grep -i 'superseded' | grep -qiv 'partially'; then
    ok "ADR 0005 reads as superseded"
  else
    bad "ADR 0005 reads as superseded (no superseded status under the title of ${adr#"$ROOT/"})"
  fi
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
