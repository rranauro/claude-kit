#!/usr/bin/env bash
set -uo pipefail

# C2: a person typing `/kit:worktree-gc [target]` gets the same reclaim as
# today — one named target (a branch, a worktree path, or a PR number) or, with
# none, a sweep of every worktree — stopping after the verdicts and asking
# before removing anything.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
CMD="$K/commands/worktree-gc.md"
RECLAIM="$K/skills/worktree-reclaim/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

check() { # description regex text
  if printf '%s' "$3" | grep -qiE "$2"; then ok "$1"; else bad "$1"; fi
}

echo "==> /kit:worktree-gc is a command a person can type"

if [ ! -f "$CMD" ]; then
  bad "plugins/kit/commands/worktree-gc.md exists"
  echo
  echo "$passed passed, $failed failed"
  exit 1
fi
ok "plugins/kit/commands/worktree-gc.md exists"

# The body, flattened, with the frontmatter left out.
body="$(awk 'NR==1 && /^---$/{fm=1; next} fm && /^---$/{fm=0; next} !fm' "$CMD" | tr '\n' ' ' | tr -s ' ')"

check "it reads the typed target from \$ARGUMENTS" '\$ARGUMENTS' "$body"
check "a target may be a branch name" 'branch' "$body"
check "a target may be a worktree path" 'worktree path|path' "$body"
check "a target may be a PR number, resolved to its branch" 'PR number|pull request number' "$body"
check "with no target it sweeps every worktree" 'sweep' "$body"

echo
echo "==> it runs the reclaim attended: verdicts first, then a question"

if printf '%s' "$body" | grep -qE 'kit:worktree-reclaim|worktree-reclaim\.sh'; then
  ok "it runs the kit's reclaim (kit:worktree-reclaim or worktree-reclaim.sh)"
else
  bad "it runs the kit's reclaim (kit:worktree-reclaim or worktree-reclaim.sh)"
fi

if printf '%s' "$body" | grep -qiE '(^|[^n])attended'; then
  ok "it runs the reclaim attended"
else
  bad "it runs the reclaim attended"
fi

check "it stops after the verdicts" 'stop[a-z]* (here |right )?after the verdicts' "$body"
check "it asks before removing anything" 'ask[a-z]* before remov' "$body"

if printf '%s' "$body" | grep -qE -- '--act\b'; then
  bad "it never passes --act, which removes without asking"
else
  ok "it never passes --act, which removes without asking"
fi

if printf '%s' "$body" | grep -qE 'kit:worktree-reclaim'; then
  if [ -f "$RECLAIM" ]; then
    flat="$(tr '\n' ' ' <"$RECLAIM" | tr -s ' ')"
    check "kit:worktree-reclaim, attended, still stops at the verdicts and asks" \
      '\*\*Attended,? stop here and ask\.?\*\*|attended[^.]*stop[^.]*ask' "$flat"
  else
    bad "plugins/kit/skills/worktree-reclaim/SKILL.md, which it runs, exists"
  fi
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
