#!/usr/bin/env bash
set -uo pipefail

# C3: a reader of the shipping guide still learns what the ship grant allows and
# why, without being referred to a grant that no longer exists.
#
# The shipping guide is docs/shipping-on-a-runner.md; the ship grant is
# plugins/kit/scripts/ship-settings.json. The guide must not send the reader to
# the tending grant — by its file name, or by a sentence that measures the ship
# grant against tending's. It must still name the ship grant, the acts it
# allows that a shipped PR depends on, and why: the PR is armed for auto-merge
# by the pass, and the project's own file adds its test and lint commands.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GUIDE="$ROOT/docs/shipping-on-a-runner.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

has() { # fixed-string description
  if grep -qiF -- "$1" "$GUIDE" 2>/dev/null; then ok "$2"; else bad "$2 (no \"$1\" in docs/shipping-on-a-runner.md)"; fi
}

echo "==> the shipping guide refers to no tending grant"

if [ -f "$GUIDE" ]; then ok "the shipping guide exists"; else bad "the shipping guide exists"; fi

report "$(grep -nF 'tending-settings' "$GUIDE" 2>/dev/null | cut -c1-200)" \
  "the guide names no tending grant file"

report "$(python3 - "$GUIDE" <<'PY'
import re, sys
try:
    text = open(sys.argv[1]).read()
except OSError:
    sys.exit()
for para in re.split(r"\n\s*\n", text):
    u = " ".join(para.split())
    for s in re.split(r"(?<=[.;!?])\s+", u):
        if re.search(r"\bgrant", s, re.I) and re.search(r"\btend", s, re.I):
            print(s[:240])
PY
)" "no sentence in the guide measures the ship grant against tending's"

echo "==> what the ship grant allows, and why"

has 'ship-settings.json' "the guide names the ship grant"
has 'gh pr create' "the guide says the grant allows opening the PR"
has 'gh pr merge' "the guide says the grant allows arming the merge"
has 'gh pr edit' "the guide says the grant allows writing labels"
has 'gh pr ready' "the guide says the grant allows taking the PR out of draft"
has 'worktree-reclaim.sh' "the guide says worktree cleanup is granted through its script"
has 'auto-merge' "the guide says why the merge is granted"
has 'test and lint' "the guide says what the project's own settings add"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
