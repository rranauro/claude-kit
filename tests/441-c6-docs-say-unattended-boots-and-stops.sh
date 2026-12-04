#!/usr/bin/env bash
set -uo pipefail

# C6: a person reading the kit's documentation on the worktree's server can
# tell when an unattended pass boots one, and that it leaves none running.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Paragraphs of the kit's documentation, one per line, prefixed with their file.
paragraphs() {
  python3 -c '
import glob, os, re, sys
root = sys.argv[1]
for f in sorted(glob.glob(os.path.join(root, "docs", "*.md"))):
    text = open(f).read()
    for para in re.split(r"\n\s*\n", text):
        print(os.path.relpath(f, root) + ": " + " ".join(para.split()))
' "$ROOT"
}

server_paras="$(paragraphs | grep -i 'server')"

echo "==> the kit's documentation on the worktree's server"

if printf '%s\n' "$server_paras" | grep -i 'unattended' | grep -qiE 'boot'; then
  ok "a page on the server says when an unattended pass boots one"
else
  bad "no page on the server says when an unattended pass boots one"
fi

if printf '%s\n' "$server_paras" | grep -i 'unattended' \
     | grep -qiE "stop|leaves? (none|no server|nothing)|none (is |left )?(still )?running|no server (is )?(still )?running|kill|shut"; then
  ok "a page on the server says an unattended pass leaves none running"
else
  bad "no page on the server says an unattended pass leaves none running"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
