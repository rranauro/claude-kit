#!/usr/bin/env bash
set -uo pipefail

# C2: the footer of a posted review never says it ran on the subscription unless
# the script ensured that it did.
#
# The review is the person's own PR, so pr-review.sh posts it; `gh pr comment`
# is stubbed to keep the body it was handed. The stubbed session does what a
# real one is asked to — ends its comment on the Footer argument, verbatim — and
# resolves its billing route as the CLI does: the shell's environment, then the
# user, project and local settings files (each as --setting-sources allows),
# then every --settings flag, each overriding the last. A posted footer that
# says "subscription" is a lie whenever that session was left with any billing
# variable set.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/scripts/pr-review.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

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

  # The person's own PR, so the review is posted as a comment.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "repo view"*)         echo "owner/repo" ;;
  "api user"*)          echo "me" ;;
  *"--json author"*)    echo "me"; echo "2"; echo "2 files changed, +5 -1"; echo "feature-7"; echo "main" ;;
  *"/pulls/7/files"*)   echo "app/models/user.rb" ;;
  "pr comment"*)        cat >> "$POSTED" ;;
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
for arg; do prompt="$arg"; done
footer="$(printf '%s\n' "$prompt" | sed -n '/^- Footer:/,$p' | tail -n +2)"
printf '<!-- claude-pr-review -->\n## Automated review\n\nfine\n%s\n' "$footer"
CLAUDE
  cat > "$SANDBOX/bin/git" <<GIT
#!/usr/bin/env bash
for arg; do [ "\$arg" = fetch ] && exit 0; done
exec "$(command -v git)" "\$@"
GIT
  chmod +x "$SANDBOX/bin/gh" "$SANDBOX/bin/claude" "$SANDBOX/bin/git"
  export AUTH_SEEN="$SANDBOX/auth-seen"
  export POSTED="$SANDBOX/posted"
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

user_settings() { # file var...
  local file="$1"; shift
  python3 - "$file" "$@" <<'PY'
import json, sys
path, names = sys.argv[1], sys.argv[2:]
env = {n: ("1" if n.startswith("CLAUDE_CODE_USE_") else "user-settings-" + n) for n in names}
json.dump({"env": env}, open(path, "w"), indent=2)
PY
}

# The footer is the posted comment's last non-blank lines.
check_footer() { # label
  if [ ! -s "$POSTED" ]; then
    bad "$1 (no review was posted)"
    printf '%s\n' "$OUT" | sed 's/^/         /' >&2
    return
  fi
  foot="$(grep -v '^[[:space:]]*$' "$POSTED" | tail -n 3)"
  seen="$(tr '\n' ' ' < "$AUTH_SEEN" 2>/dev/null | sed 's/ *$//')"
  case "$foot" in
    *[Ss]ubscription*)
      if [ -z "$seen" ]; then
        ok "$1 — it says subscription, and the session ran with no billing route"
      else
        bad "$1 — it says subscription, but the session ran with: $seen"
        printf '       the posted comment ends:\n%s\n' "$foot" | sed 's/^/         /' >&2
      fi ;;
    *)
      ok "$1 — it does not claim the subscription" ;;
  esac
}

new_sandbox "a review posted while user settings configure every route in the set"
user_settings "$HOME/.claude/settings.json" $T476_BILLING
OUT="$(cd "$MAIN" && "$SCRIPT" 7 2>&1)"
check_footer "the posted footer claims the subscription only if it was ensured"
end_sandbox

new_sandbox "a review posted while user settings configure an API key"
user_settings "$HOME/.claude/settings.json" ANTHROPIC_API_KEY
OUT="$(cd "$MAIN" && "$SCRIPT" 7 2>&1)"
check_footer "the posted footer claims the subscription only if it was ensured"
end_sandbox

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
