#!/usr/bin/env bash
set -uo pipefail

# C5: a person reading the kit's documentation on shipping with the runner can
# tell when a runner pass boots a server, and that it leaves none running.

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

# A paragraph about a runner pass booting a server.
runner_boot_paras="$(paragraphs | grep -i 'runner' | grep -i 'server' | grep -iE 'boot')"

echo "==> the kit's documentation on shipping with the runner"

if printf '%s\n' "$runner_boot_paras" | grep -iE 'captur|screenshot' | grep -qE '(^|[^-[:alnum:]_])stop([^[:alnum:]_]|$)'; then
  ok "a page says a runner pass boots a server to capture, where the project declares stop"
else
  bad "no page says a runner pass boots a server to capture, where the project declares stop"
fi

if printf '%s\n' "$runner_boot_paras" \
     | grep -qiE "leaves? (none|no server|nothing)( [[:alnum:]]+)? running|none (is |left )?(still )?running|no server (is |left )?(still )?running|nothing (is |left )?(still )?running|stops? (it|the server|every server|any server|what it (booted|started))"; then
  ok "a page says a runner pass leaves no server running"
else
  bad "no page says a runner pass leaves no server running"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
