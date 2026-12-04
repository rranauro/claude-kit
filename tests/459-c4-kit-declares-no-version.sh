#!/usr/bin/env bash
set -uo pipefail

# C4: the kit still declares no version in its manifests — neither its plugin
# manifest nor its marketplace entry, at any depth.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> the kit's manifests"

for f in plugins/kit/.claude-plugin/plugin.json .claude-plugin/marketplace.json; do
  found="$(python3 - "$ROOT/$f" <<'PY'
import json, sys
def walk(node, path):
    if isinstance(node, dict):
        for k, v in node.items():
            if k.lower() == "version":
                print(path + "." + k)
            walk(v, path + "." + k)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            walk(v, "%s[%d]" % (path, i))
try:
    walk(json.load(open(sys.argv[1])), "$")
except (OSError, ValueError) as e:
    print("unreadable: %s" % e)
PY
)"
  if [ -z "$found" ]; then
    ok "$f declares no version"
  else
    bad "$f declares no version (found: $found)"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
