#!/usr/bin/env bash
set -uo pipefail

# C4: scripts/lint.sh fails on a prompt file that runs a kit script by any path
# other than ${CLAUDE_PLUGIN_ROOT}/agent-scripts/, and passes on the changed
# tree.
#
# Each case runs lint over a copy of this tree with one line added to one prompt
# file, so the tree itself is never touched and a failure is the added line's.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

COPY="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$COPY"' EXIT
# Tracked and untracked files alike, less any tracked path already moved away.
(cd "$ROOT" && git ls-files -co --exclude-standard -z |
  while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done |
  tar --null -T - -cf -) | tar -xf - -C "$COPY"

lint() { (cd "$COPY" && ./scripts/lint.sh >/dev/null 2>&1); }

echo "==> lint passes on the tree"

if lint; then
  ok "scripts/lint.sh passes on the tree as it stands"
else
  bad "scripts/lint.sh passes on the tree as it stands"
  (cd "$COPY" && ./scripts/lint.sh 2>&1 | grep -E 'FAIL' | head -10 | sed 's/^/       /' >&2)
fi

# A kit script an agent runs: one that already sits in agent-scripts/, or the
# review wait the ticket loop has always run.
NAME="$(cd "$ROOT/plugins/kit/agent-scripts" 2>/dev/null && ls await-reviews.sh 2>/dev/null || ls *.sh 2>/dev/null | head -1)"
NAME="${NAME:-await-reviews.sh}"

PROMPTS="plugins/kit/commands/review-copilot.md plugins/kit/agents/stakes-reviewer.md plugins/kit/skills/ticket-loop/hand-off.md"

with_line() { # prompt-file path -> exit status of lint with that path run from it
  local f="$COPY/$1" keep rc
  keep="$(mktemp)"
  cp "$f" "$keep"
  printf '\nThen run `%s 123` and wait for it.\n' "$2" >>"$f"
  lint
  rc=$?
  cp "$keep" "$f"
  rm -f "$keep"
  return "$rc"
}

echo "==> lint passes on a prompt file that runs a kit script from \${CLAUDE_PLUGIN_ROOT}/agent-scripts/"

for p in $PROMPTS; do
  path="\${CLAUDE_PLUGIN_ROOT}/agent-scripts/$NAME"
  if with_line "$p" "$path"; then
    ok "$p running $path passes"
  else
    bad "$p running $path passes"
  fi
done

echo "==> lint fails on a prompt file that runs a kit script by any other path"

for p in $PROMPTS; do
  for path in \
    "\${CLAUDE_PLUGIN_ROOT}/scripts/$NAME" \
    "\${CLAUDE_PLUGIN_ROOT}/run/$NAME" \
    "plugins/kit/agent-scripts/$NAME" \
    "plugins/kit/scripts/$NAME" \
    "scripts/$NAME" \
    "/opt/claude-kit/plugins/kit/agent-scripts/$NAME"; do
    if with_line "$p" "$path"; then
      bad "$p running $path fails lint"
    else
      ok "$p running $path fails lint"
    fi
  done
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
