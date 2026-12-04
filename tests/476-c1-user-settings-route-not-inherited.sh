#!/usr/bin/env bash
set -uo pipefail

# C1: a review started by pr-review.sh runs on the subscription login even when
# the person's Claude Code user settings, not the shell, configure another
# billing route.
#
# The route lives in the `env` block of the user settings file the CLI loads —
# ~/.claude/settings.json, or $CLAUDE_CONFIG_DIR/settings.json — and nothing is
# exported in the shell. `claude` is stubbed on PATH with the CLI's own settings
# resolution: the shell's environment, then the user, project and local settings
# files (each as --setting-sources allows), then every --settings flag, each
# overriding the last. The stub records every billing variable left non-empty
# once that resolution is done; a session on the subscription login has none.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/pr-review.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

# The billing set is the guard's, so a member added there is configured here too.
# shellcheck source=/dev/null
. "$ROOT/plugins/kit/scripts/subscription-auth.sh"
export T476_BILLING="${KIT_BILLING_VARS[*]}"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

new_sandbox() {
  echo "==> $1"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  MAIN="$SANDBOX/repo"
  mkdir -p "$SANDBOX/bin" "$SANDBOX/home/.claude" "$MAIN"

  # Somebody else's PR, so the review is written to a file.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "repo view"*)         echo "owner/repo" ;;
  "api user"*)          echo "me" ;;
  *"--json author"*)    echo "colleague"; echo "2"; echo "2 files changed, +5 -1"; echo "feature-7"; echo "main" ;;
  *"/pulls/7/files"*)   echo "app/models/user.rb" ;;
esac
exit 0
GH
  cat > "$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
python3 - "$@" > "$AUTH_SEEN" <<'PY'
import json, os, sys

args = sys.argv[1:]
sources = ["user", "project", "local"]
flag_settings = []
i = 0
while i < len(args):
    a = args[i]
    if a.startswith("--setting-sources"):
        v = a.split("=", 1)[1] if "=" in a else args[i + 1]
        sources = [s.strip() for s in v.split(",") if s.strip()]
        i += 1 if "=" in a else 2
        continue
    if a.startswith("--settings"):
        v = a.split("=", 1)[1] if "=" in a else args[i + 1]
        flag_settings.append(v)
        i += 1 if "=" in a else 2
        continue
    i += 1

def load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}

env = dict(os.environ)
config_dir = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.environ["HOME"], ".claude")
layers = []
if "user" in sources:
    layers.append(load(os.path.join(config_dir, "settings.json")))
if "project" in sources:
    layers.append(load(os.path.join(os.getcwd(), ".claude", "settings.json")))
if "local" in sources:
    layers.append(load(os.path.join(os.getcwd(), ".claude", "settings.local.json")))
for v in flag_settings:
    if os.path.isfile(v):
        layers.append(load(v))
    else:
        try:
            layers.append(json.loads(v))
        except ValueError:
            pass
for layer in layers:
    block = layer.get("env") if isinstance(layer, dict) else None
    if isinstance(block, dict):
        env.update({k: str(val) for k, val in block.items()})

for name in os.environ["T476_BILLING"].split():
    if env.get(name):
        print(name)
PY
printf '<!-- claude-pr-review -->\n## Automated review\nfine\n'
CLAUDE
  cat > "$SANDBOX/bin/git" <<GIT
#!/usr/bin/env bash
for arg; do [ "\$arg" = fetch ] && exit 0; done
exec "$(command -v git)" "\$@"
GIT
  chmod +x "$SANDBOX/bin/gh" "$SANDBOX/bin/claude" "$SANDBOX/bin/git"
  export AUTH_SEEN="$SANDBOX/auth-seen"
  export PATH="$SANDBOX/bin:$ORIG_PATH"
  export HOME="$SANDBOX/home"
  unset CLAUDE_CONFIG_DIR
  for v in $T476_BILLING; do unset "$v"; done

  git -C "$MAIN" init -q -b main
  git -C "$MAIN" config user.email t@example.com
  git -C "$MAIN" config user.name test
  git -C "$MAIN" remote add origin https://github.com/owner/repo.git
  touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"
  git -C "$MAIN" add -A && git -C "$MAIN" commit -qm fixture
}

end_sandbox() {
  PATH="$ORIG_PATH"
  HOME="$ORIG_HOME"
  rm -rf "$SANDBOX"
}

# Writes user settings whose env block sets each named variable.
user_settings() { # file var...
  local file="$1"; shift
  python3 - "$file" "$@" <<'PY'
import json, sys
path, names = sys.argv[1], sys.argv[2:]
env = {"KEEP_ME": "1"}
env.update({n: ("1" if n.startswith("CLAUDE_CODE_USE_") else "user-settings-" + n) for n in names})
json.dump({"env": env, "permissions": {"allow": []}}, open(path, "w"), indent=2)
PY
}

check_subscription() { # label
  if [ ! -f "$AUTH_SEEN" ]; then
    bad "$1 (no session ran)"
    printf '%s\n' "$OUT" | sed 's/^/         /' >&2
    return
  fi
  seen="$(tr '\n' ' ' < "$AUTH_SEEN" | sed 's/ *$//')"
  if [ -z "$seen" ]; then
    ok "$1"
  else
    bad "$1 — the session inherited from user settings: $seen"
  fi
}

new_sandbox "every route in the set, configured in ~/.claude/settings.json"
user_settings "$HOME/.claude/settings.json" $T476_BILLING
OUT="$(cd "$MAIN" && "$SCRIPT" 7 2>&1)"
check_subscription "the review session runs with no billing route set"
end_sandbox

new_sandbox "an API key alone, configured in ~/.claude/settings.json"
user_settings "$HOME/.claude/settings.json" ANTHROPIC_API_KEY
OUT="$(cd "$MAIN" && "$SCRIPT" 7 2>&1)"
check_subscription "the review session does not bill to the API key"
end_sandbox

new_sandbox "a Bedrock switch alone, configured in ~/.claude/settings.json"
user_settings "$HOME/.claude/settings.json" CLAUDE_CODE_USE_BEDROCK
OUT="$(cd "$MAIN" && "$SCRIPT" 7 2>&1)"
check_subscription "the review session does not run on Bedrock"
end_sandbox

new_sandbox "a route in the user settings of a relocated config dir"
mkdir -p "$SANDBOX/config"
user_settings "$SANDBOX/config/settings.json" ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL
OUT="$(cd "$MAIN" && CLAUDE_CONFIG_DIR="$SANDBOX/config" "$SCRIPT" 7 2>&1)"
check_subscription "the review session takes no route from \$CLAUDE_CONFIG_DIR/settings.json"
end_sandbox

new_sandbox "a detached review, route in ~/.claude/settings.json"
user_settings "$HOME/.claude/settings.json" $T476_BILLING
OUT="$(cd "$MAIN" && "$SCRIPT" --detach 7 2>&1)"
for _ in $(seq 1 100); do [ -f "$AUTH_SEEN" ] && [ -f "$MAIN/tmp/reviews/pr-7/claude-review.md" ] && break; sleep 0.1; done
check_subscription "the detached review session runs with no billing route set"
end_sandbox

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
