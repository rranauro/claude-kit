#!/usr/bin/env bash
set -uo pipefail

# C3: a PR the kit opens carries no section copied from an observation record.
#
# A PR body is what the kit's prompts and scripts write into it, so this reads
# everything shipped under plugins/kit: no script that copies store records into
# a body, no grant that lets a pass run one, no marked block for such records,
# and no sentence telling a pass to put an observation record in a PR body.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | head -n 15 | sed 's/^/    /'))"; fi
}

echo "==> nothing the kit ships writes an observation record into a PR body"

[ -d "$K" ] && ok "plugins/kit exists" || bad "plugins/kit exists"

found="$(grep -rnE 'pr-body-pinned' "$K" 2>/dev/null | sed "s|$ROOT/||")"
if [ -e "$K/scripts/pr-body-pinned.sh" ]; then
  found="plugins/kit/scripts/pr-body-pinned.sh exists${found:+
$found}"
fi
report "$found" "no shipped script copies store records into a PR body, and nothing runs or grants one"

found="$(grep -rnE '<!-- */?kit-pinned' "$K" 2>/dev/null | sed "s|$ROOT/||")"
report "$found" "no shipped file writes a marked block of pinned records"

# Each sentence of a prompt file that puts an observation record into a PR's
# body or description, with no negation anywhere in the sentence.
found="$(python3 - "$ROOT" "$K" <<'PY'
import os, re, sys
root, k = sys.argv[1], sys.argv[2]
PR = re.compile(r"\b(PR|pull request)('s)? (body|description)\b|\bthe (PR )?body\b|\bthe description\b", re.I)
OBS = re.compile(r"observation (record|store)|observe\.sh|kit:observations|/kit:observe|store record|\bthe record'?s? (claim|check|witness)", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|none|nothing|without|instead of|rather than|cannot)\b|n['’]t\b", re.I)

def units(text):
    for para in re.split(r"\n\s*\n", text):
        parts = para.split("\n") if "```" in para else re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para)
        for u in parts:
            yield " ".join(u.split())

for dirpath, _, files in os.walk(k):
    for f in sorted(files):
        if not f.endswith(".md"):
            continue
        path = os.path.join(dirpath, f)
        for u in units(open(path).read()):
            for s in re.split(r"(?<=[.;!?])\s+", u):
                if PR.search(s) and OBS.search(s) and not NEG.search(s):
                    print(f"{os.path.relpath(path, root)}: {s[:240]}")
PY
)"
report "$found" "no prompt file tells a pass to put an observation record in a PR body"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
