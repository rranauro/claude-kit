#!/usr/bin/env bash
set -uo pipefail

# C3: docs/commands.md no longer lists worktree-gc as an exception to the rule
# that a handoff target names no model.
#
# Read clause by clause, so a sentence that still enumerates worktree-gc beside
# a model pin fails, and one saying worktree-gc names no model does not.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$ROOT/docs/commands.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> docs/commands.md on handoff targets that name a model"

if [ ! -f "$DOC" ]; then
  bad "docs/commands.md exists"
  echo
  echo "$passed passed, $failed failed"
  exit 1
fi

# The rule itself still stands: a command another prompt hands off to may not
# name a model.
if grep -iE 'hand(s|ed)? off to' "$DOC" | grep -qE '\|[[:space:]]*No\b'; then
  ok "docs/commands.md still says a command another prompt hands off to names no model"
else
  bad "docs/commands.md still says a command another prompt hands off to names no model"
fi

found="$(python3 - "$DOC" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
PIN = re.compile(r"exception|model pin|beside a model|names? a model|`model:`", re.I)
NEG = re.compile(r"\b(no|not|never|nor|none|without|no longer)\b|n['’]t\b", re.I)
for para in re.split(r"\n\s*\n", text):
    for unit in re.split(r"\n(?=\s*(?:[-*|]|\d+\.) )", para):
        u = " ".join(unit.split())
        for clause in re.split(r"[.;:,—()]\s*|\s+(?:but|so|which|while|whereas)\s+", u):
            if "worktree-gc" in clause and PIN.search(clause) and not NEG.search(clause):
                print(clause.strip()[:240])
PY
)"

if [ -z "$found" ]; then
  ok "docs/commands.md lists worktree-gc as no exception to that rule"
else
  bad "docs/commands.md lists worktree-gc as no exception to that rule (found:
$(printf '%s\n' "$found" | sed 's/^/    /'))"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
