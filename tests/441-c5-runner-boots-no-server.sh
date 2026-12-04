#!/usr/bin/env bash
set -uo pipefail

# C5: a runner pass still boots no server. A runner session can run only what
# its grant allows, so the grant is where "boots no server" holds mechanically:
# nothing in it may let the session run the kit's server boot or a project's
# declared server line.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GRANT="$ROOT/plugins/kit/scripts/ship-settings.json"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Every Bash(...) allow entry, as a bash glob: a trailing ":*" is a prefix match.
allow_globs() {
  python3 -c '
import json, sys
for e in json.load(open(sys.argv[1]))["permissions"].get("allow", []):
    if e.startswith("Bash(") and e.endswith(")"):
        p = e[5:-1]
        if p.endswith(":*"):
            p = p[:-2] + "*"
        print(p)
' "$GRANT"
}

granted() { # command → 0 when some allow entry matches it
  local cmd="$1" glob
  while IFS= read -r glob; do
    # shellcheck disable=SC2053
    [[ "$cmd" == $glob ]] && { echo "$glob"; return 0; }
  done < <(allow_globs)
  return 1
}

echo "==> the runner's grant allows no server boot"

[ -f "$GRANT" ] && ok "the runner's grant exists" || bad "the runner's grant exists at $GRANT"

for cmd in \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev' --url 'http://localhost:3000/' --remove 'just del-worktree <branch>' --branch 441-x --path /tmp/wt" \
  "bin/dev" \
  "bin/rails server" \
  "just worktree-server 441-x"
do
  if hit="$(granted "$cmd")"; then
    bad "a runner pass may run: $cmd (allowed by Bash($hit))"
  else
    ok "a runner pass may not run: $cmd"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
