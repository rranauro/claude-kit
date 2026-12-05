#!/usr/bin/env bash
set -uo pipefail

# C1: every attended command and every unattended run runs each kit script it
# ran before, and no unattended session is denied a script call its grant
# allowed before.
#
# "Before" is the base this ticket started from: the prompt files below each
# ran the scripts listed beside them, and the ship grant allowed every script in
# GRANTED with a call shaped like its sample. Where each script lives now is read
# from how the prompt files name it, never assumed.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# prompt file (relative to plugins/kit) and a kit script it ran at the base
RAN_BEFORE='
agents/stakes-reviewer.md base-show.sh
agents/stakes-reviewer.md worktree-reclaim.sh
commands/design.md walkthrough-ticket.sh
commands/new-pull-request.md pr-body-attach.sh
commands/new-pull-request.md pr-review.sh
commands/new-pull-request.md walkthrough-ticket.sh
commands/review-copilot.md base-show.sh
commands/review-copilot.md pr-body-left.sh
commands/review-copilot.md pr-review.sh
commands/triage.md walkthrough-ticket.sh
skills/project-rules/SKILL.md base-show.sh
skills/start-ticket/SKILL.md worktree-reclaim.sh
skills/ticket-loop/hand-off.md await-reviews.sh
skills/ticket-loop/hand-off.md walkthrough-ticket.sh
skills/ticket-loop/land.md await-merge.sh
skills/visual-pr/SKILL.md base-show.sh
skills/visual-pr/SKILL.md capture-page.sh
skills/visual-pr/SKILL.md pr-body-attach.sh
skills/visual-pr/SKILL.md walkthrough-ticket.sh
skills/working-files/SKILL.md pr-review.sh
skills/worktree-conventions/SKILL.md worktree-server.sh
skills/worktree-reclaim/SKILL.md worktree-reclaim.sh
'

# script name, then the arguments of a call the base ship grant allowed
GRANTED="
await-reviews.sh|123 --sources copilot
await-merge.sh|123
worktree-reclaim.sh|123
pr-review.sh|123
pr-body-left.sh|123
pr-body-attach.sh|123
capture-page.sh|http://localhost:3000/ /tmp/shots/out.png
worktree-server.sh|stop --url 'http://localhost:3001' --stop 'kill 42' --branch b --path /tmp/wt
base-show.sh|origin/main CLAUDE.md
walkthrough-ticket.sh|123 --kind ux --human ready-for-human
"

# The directory, relative to the plugin root, every prompt file names a script
# from. Empty when no prompt file names it; several lines when they disagree.
dirs_named_for() { # script-name
  grep -rhoE --include='*.md' "\\\$\\{CLAUDE_PLUGIN_ROOT\\}/([A-Za-z0-9_.-]+/)*$1" \
    "$K/commands" "$K/agents" "$K/skills" 2>/dev/null \
    | sed -E "s|^\\\$\\{CLAUDE_PLUGIN_ROOT\\}/||; s|/?$1\$||" | sort -u
}

echo "==> every attended command names each script it ran before, at a file that exists"

while read -r prompt name; do
  [ -n "$prompt" ] || continue
  f="$K/$prompt"
  if [ ! -f "$f" ]; then
    bad "plugins/kit/$prompt still exists to run $name"
    continue
  fi
  paths="$(grep -oE "\\\$\\{CLAUDE_PLUGIN_ROOT\\}/([A-Za-z0-9_.-]+/)*$name" "$f" | sort -u)"
  if [ -z "$paths" ]; then
    bad "plugins/kit/$prompt runs $name from \${CLAUDE_PLUGIN_ROOT}"
    continue
  fi
  good=yes
  while IFS= read -r p; do
    rel="${p#\$\{CLAUDE_PLUGIN_ROOT\}/}"
    [ -f "$K/$rel" ] && [ -x "$K/$rel" ] || { good=no; bad "plugins/kit/$prompt names $p, which is no executable file in the plugin"; }
  done <<<"$paths"
  [ "$good" = yes ] && ok "plugins/kit/$prompt runs $name at a file that exists"
done <<<"$RAN_BEFORE"

echo "==> every helper a kit script sources is where it looks for it"

while IFS= read -r script; do
  dir="$(dirname "$script")"
  while IFS= read -r target; do
    [ -n "$target" ] || continue
    rel_script="${script#"$ROOT"/}"
    if [ -f "$dir/$target" ]; then
      ok "$rel_script sources $target, which exists"
    else
      bad "$rel_script sources $target beside itself, which does not exist"
    fi
  done < <(sed -nE 's/^[[:space:]]*(\.|source)[[:space:]]+"\$\(dirname "\$\{BASH_SOURCE\[0\]\}"\)\/([^"]+)".*/\2/p' "$script")
done < <(find "$K" -name '*.sh' -type f | sort)

echo "==> no unattended session is denied a script call its grant allowed before"

runners="$(find "$K" -name ship-startable.sh -type f)"
if [ "$(printf '%s\n' "$runners" | grep -c .)" -ne 1 ]; then
  bad "the plugin ships exactly one runner (found: $(printf '%s ' $runners))"
  echo
  echo "$passed passed, $failed failed"
  exit 1
fi
RUNNER="$runners"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'PATH="$ORIG_PATH"; HOME="$ORIG_HOME"; rm -rf "$SANDBOX"' EXIT
MAIN="$SANDBOX/main"
git init -q "$MAIN"
git -C "$MAIN" symbolic-ref HEAD refs/heads/main
git -C "$MAIN" config user.email test@example.com
git -C "$MAIN" config user.name Test
echo hello >"$MAIN/README.md"
git -C "$MAIN" add -A
git -C "$MAIN" commit -qm initial
mkdir -p "$SANDBOX/bin" "$SANDBOX/grants"

cat >"$SANDBOX/list-reply.txt" <<'R'
ready-for-agent + bug
  #52  Reconcile the webhook retry window

<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R

# Keeps a copy of the grant and the plugin root each session was handed.
cat >"$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
[ "${1-}" = agents ] && { echo '[]'; exit 0; }
[ "${1-}" = stop ] && exit 0
prompt="" settings="" plugin=""
while [ $# -gt 0 ]; do
  case "$1" in
    -p) prompt="$2"; shift 2 ;;
    --settings) settings="$2"; shift 2 ;;
    --plugin-dir) plugin="$2"; shift 2 ;;
    --bg) shift ;;
    --model|--append-system-prompt|--permission-mode|--name) shift 2 ;;
    *) prompt="$1"; shift ;;
  esac
done
n="$(ls "$GRANTS" | wc -l | tr -d ' ')"
[ -n "$settings" ] && cp "$settings" "$GRANTS/$n.json"
printf '%s\n%s\n' "$plugin" "$prompt" >"$GRANTS/$n.meta"
case "$prompt" in
  */kit:list*) cat "$REPLY_FILE" ;;
  *) echo "ship-ticket stub ran" ;;
esac
exit 0
CLAUDE
cat >"$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  *--json*) echo '[]' ;;
  *) : ;;
esac
GH
chmod +x "$SANDBOX/bin/claude" "$SANDBOX/bin/gh"

export GRANTS="$SANDBOX/grants" REPLY_FILE="$SANDBOX/list-reply.txt"
export SHIP_STARTABLE_MIN_SECONDS=0 SHIP_STARTABLE_BG_POLL=0
export PATH="$SANDBOX/bin:$ORIG_PATH" HOME="$SANDBOX"
"$RUNNER" bug --repo "$MAIN" --max 1 --poll-seconds 1 </dev/null >"$SANDBOX/run.log" 2>&1
PATH="$ORIG_PATH"; HOME="$ORIG_HOME"

sessions="$(ls "$SANDBOX/grants"/*.meta 2>/dev/null | sort)"
if ! grep -l 'kit:ship-ticket' $sessions >/dev/null 2>&1; then
  bad "the runner starts a shipping session for an offered ticket"
  sed 's/^/       /' "$SANDBOX/run.log" | tail -n 20 >&2
fi

for meta in $sessions; do
  grant="${meta%.meta}.json"
  plugin="$(sed -n 1p "$meta")"
  what="$(sed -n 2p "$meta")"
  if [ ! -f "$grant" ]; then
    bad "the session for \"$what\" is handed a grant"
    continue
  fi
  while IFS='|' read -r name args; do
    [ -n "$name" ] || continue
    dirs="$(dirs_named_for "$name")"
    if [ "$(printf '%s\n' "$dirs" | grep -c .)" -ne 1 ]; then
      bad "the prompt files name $name from one directory of the plugin (found: $(printf '%s ' $dirs))"
      continue
    fi
    for root in "$plugin" '${CLAUDE_PLUGIN_ROOT}'; do
      call="$root/$dirs/$name $args"
      verdict="$(python3 - "$grant" "$call" <<'PY'
import json, re, sys
grant = json.load(open(sys.argv[1])).get("permissions", {})
call = sys.argv[2]
def matches(rule):
    if not (rule.startswith("Bash(") and rule.endswith(")")):
        return False
    pat = rule[5:-1]
    if pat.endswith(":*"):
        return call.startswith(pat[:-2])
    rx = "".join(".*" if c == "*" else re.escape(c) for c in pat)
    return re.fullmatch(rx, call, re.S) is not None
if any(matches(r) for r in grant.get("deny", [])):
    print("denied")
elif any(matches(r) for r in grant.get("allow", [])):
    print("allowed")
else:
    print("not allowed")
PY
)"
      if [ "$verdict" = allowed ]; then
        ok "the \"$what\" session may run: $call"
      else
        bad "the \"$what\" session may run: $call ($verdict)"
      fi
    done
  done <<<"$GRANTED"
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
