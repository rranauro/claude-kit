#!/usr/bin/env bash
# PostToolUse hook: when `gh pr create` succeeds in a Claude Code Bash call,
# fire a headless three-vote review of the new PR and post it as a GitHub PR
# comment. Non-blocking; exits 0 immediately.
#
# Detects and delegates only — auth handling, delivery rules, and the
# provenance footer live in scripts/pr-review.sh, and the review itself in
# kit:visual-review's headless form, so this hook, /kit:start-review, and
# manual re-runs all produce the same review.
#
# Not auto-registered: register it in a project's .claude/settings.json, per
# docs/hooks.md. Registered, it still reviews only where the project names
# claude-review under ## Review sources — pr-review.sh checks, on --if-opted-in —
# and only when the session's folder is a checkout of the PR's repository. A project that ships its own PR-review hook keeps it — this one
# never competes with it. The posting rule in pr-review.sh is what keeps a review
# off other people's work: it posts only when the PR author is you.
# Kill switch: export SKIP_PR_REVIEW=1.
#
# Removed once (docs/adr/0003), restored once (docs/adr/0004).

set -u

[[ -n "${SKIP_PR_REVIEW:-}" ]] && exit 0

# Resolved relative to this file, so it works from the marketplace cache or a
# local clone. ${CLAUDE_PLUGIN_ROOT} is not set for hooks you register yourself.
REVIEWER="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/pr-review.sh"
[ -x "$REVIEWER" ] || exit 0

INPUT=$(cat)

RESULT=$(INPUT="$INPUT" python3 - 2>/dev/null <<'PY'
import json, os, re, sys
try:
    d = json.loads(os.environ.get("INPUT") or "{}")
except ValueError:
    sys.exit(0)
if d.get("tool_name") != "Bash":
    sys.exit(0)
cmd = (d.get("tool_input") or {}).get("command", "") or ""
if not re.search(r"\bgh\s+pr\s+create\b", cmd):
    sys.exit(0)
resp = d.get("tool_response") or {}
out = (resp.get("stdout") or "") + (resp.get("stderr") or "")
if isinstance(resp, str):
    out += resp
m = re.search(r"https://github\.com/[^/\s]+/[^/\s]+/pull/\d+", out)
if not m:
    sys.exit(0)
print(m.group(0))
print(d.get("cwd") or "")
PY
)

PR_URL=$(printf '%s\n' "$RESULT" | sed -n '1p')
CWD=$(printf '%s\n' "$RESULT" | sed -n '2p')

[ -n "$PR_URL" ] || exit 0
[ -n "$CWD" ] || CWD=$(pwd)

(
  cd "$CWD" 2>/dev/null || true
  "$REVIEWER" --detach --if-opted-in --source "pr-review-on-create hook" "$PR_URL" >/dev/null 2>&1
) &

exit 0
