#!/usr/bin/env bash
set -uo pipefail

# A runner pass boots a server only to capture, and leaves none running. A
# runner session can run only what its grant allows, so the grant is where that
# holds mechanically: it may run the kit's server script only in a call carrying
# `--stop` — the unattended boot and its stop — never the attended boot, which
# leaves a server up, nor a project's declared server line directly. No deny
# entry may name the script, since a deny would refuse the capture boot too.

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

echo "==> the runner's grant allows only a boot that stops"

[ -f "$GRANT" ] && ok "the runner's grant exists" || bad "the runner's grant exists at $GRANT"

for cmd in \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev' --url 'http://localhost:3000/' --remove 'just del-worktree <branch>' --stop 'just stop <branch>' --branch 441-x --path /tmp/wt" \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev' --url 'http://localhost:3000/' --remove '' --stop '' --branch 441-x --path /tmp/wt" \
  "$ROOT/plugins/kit/scripts/worktree-server.sh stop --url 'http://localhost:3000/' --stop 'just stop <branch>' --branch 441-x --path /tmp/wt"
do
  if granted "$cmd" >/dev/null; then
    ok "a runner pass may run: $cmd"
  else
    bad "a runner pass may not run: $cmd"
  fi
done

if python3 -c '
import json, sys
deny = json.load(open(sys.argv[1]))["permissions"].get("deny", [])
sys.exit(0 if any("worktree-server.sh" in e for e in deny) else 1)
' "$GRANT"; then
  bad "a deny entry names worktree-server.sh"
else
  ok "no deny entry names worktree-server.sh"
fi

for cmd in \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev' --url 'http://localhost:3000/' --remove 'just del-worktree <branch>' --branch 441-x --path /tmp/wt" \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev' --url 'http://localhost:3000/' --remove 'just remove --stop <branch>' --branch 441-x --path /tmp/wt" \
  "$ROOT/plugins/kit/scripts/worktree-server.sh --server 'bin/dev --stop x' --url 'http://localhost:3000/' --remove 'just del-worktree <branch>' --branch 441-x --path /tmp/wt" \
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
