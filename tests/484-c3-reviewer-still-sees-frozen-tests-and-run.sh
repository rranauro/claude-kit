#!/usr/bin/env bash
set -uo pipefail

# C3: a person reviewing a ticket's PR still sees each criterion's frozen test
# and its run at hand-off, as they do today.
#
# What the reviewer sees is what the kit's prompts tell the PR body and the
# hand-off to carry, so the kit's prompt files are read paragraph by paragraph
# (a list item is its own unit), wherever the instruction lives.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

units() {
  python3 - "$ROOT" "$K" <<'PY'
import os, re, sys
root, k = sys.argv[1], sys.argv[2]
for d, _, fs in os.walk(k):
    for f in sorted(fs):
        if not f.endswith(".md"):
            continue
        p = os.path.join(d, f)
        for para in re.split(r"\n\s*\n", open(p).read()):
            for unit in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para):
                print(os.path.relpath(p, root) + ": " + " ".join(unit.split()))
PY
}

all_units="$(units)"

echo "==> what a reviewer of the PR sees of the frozen tests"

if printf '%s\n' "$all_units" | grep -iE 'criteri' | grep -iE 'frozen (file|test)' | grep -qiE '\bnames?\b|carries'; then
  ok "each criterion's line in the PR names its frozen test"
else
  bad "each criterion's line in the PR names its frozen test"
fi

if printf '%s\n' "$all_units" | grep -E '\*\*After\*\*' | grep -qiE 'run of every (frozen )?file|run of (the|every) frozen'; then
  ok "the PR shows an After run of every frozen file"
else
  bad "the PR shows an After run of every frozen file"
fi

if printf '%s\n' "$all_units" | grep -E '\*\*Before\*\*' | grep -qiE 'red log'; then
  ok "the PR shows the Before runs that proved the frozen files red"
else
  bad "the PR shows the Before runs that proved the frozen files red"
fi

if printf '%s\n' "$all_units" | grep -iE 'hand-off' | grep -iE 'frozen' | grep -qiE '\bran\b|\brun\b'; then
  ok "hand-off runs the frozen files against the head that merges"
else
  bad "hand-off runs the frozen files against the head that merges"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
