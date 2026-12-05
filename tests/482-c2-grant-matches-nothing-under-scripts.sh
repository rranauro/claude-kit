#!/usr/bin/env bash
set -uo pipefail

# C2: a grant rule that allows a kit script matches nothing under a directory
# named scripts/.
#
# The grants are every permission grant the plugin ships as a settings file and
# every grant the runner hands a session it starts. A rule "allows a kit script"
# when it matches a call to one at the place the prompt files name it from. Each
# such rule is then tried against a script of the same name in a directory
# named scripts/ — a consuming project's own, a vendored package's, or the old
# one inside the plugin — and must match none of them.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'PATH="$ORIG_PATH"; HOME="$ORIG_HOME"; rm -rf "$SANDBOX"' EXIT
mkdir -p "$SANDBOX/grants" "$SANDBOX/bin"

# --- the grants the plugin ships ------------------------------------------

while IFS= read -r f; do
  if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if isinstance(d,dict) and "allow" in d.get("permissions",{}) else 1)' "$f" 2>/dev/null; then
    n="$(ls "$SANDBOX/grants" | wc -l | tr -d ' ')"
    cp "$f" "$SANDBOX/grants/$n.json"
    printf '%s\n%s\n' "$K" "${f#"$ROOT"/}" >"$SANDBOX/grants/$n.meta"
  fi
done < <(find "$K" -name '*.json' -type f | sort)

# --- the grants the runner hands its sessions -----------------------------

RUNNER="$(find "$K" -name ship-startable.sh -type f | head -1)"
if [ -n "$RUNNER" ]; then
  MAIN="$SANDBOX/main"
  git init -q "$MAIN"
  git -C "$MAIN" symbolic-ref HEAD refs/heads/main
  git -C "$MAIN" config user.email test@example.com
  git -C "$MAIN" config user.name Test
  echo hello >"$MAIN/README.md"
  git -C "$MAIN" add -A
  git -C "$MAIN" commit -qm initial

  cat >"$SANDBOX/list-reply.txt" <<'R'
<!-- kit-startable: begin -->
bug: 52
<!-- kit-startable: end -->
R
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
if [ -n "$settings" ]; then
  cp "$settings" "$GRANTS/$n.json"
  printf '%s\nthe grant the runner hands "%s"\n' "$plugin" "$prompt" >"$GRANTS/$n.meta"
fi
case "$prompt" in
  */kit:list*) cat "$REPLY_FILE" ;;
  *) echo "ship-ticket stub ran" ;;
esac
exit 0
CLAUDE
  cat >"$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in *--json*) echo '[]' ;; *) : ;; esac
GH
  chmod +x "$SANDBOX/bin/claude" "$SANDBOX/bin/gh"
  export GRANTS="$SANDBOX/grants" REPLY_FILE="$SANDBOX/list-reply.txt"
  export SHIP_STARTABLE_MIN_SECONDS=0 SHIP_STARTABLE_BG_POLL=0
  export PATH="$SANDBOX/bin:$ORIG_PATH" HOME="$SANDBOX"
  "$RUNNER" bug --repo "$MAIN" --max 1 --poll-seconds 1 </dev/null >/dev/null 2>&1
  PATH="$ORIG_PATH"; HOME="$ORIG_HOME"
fi

# --- the kit's scripts, where the prompt files name them --------------------

# name<TAB>directory relative to the plugin root, for every kit script a prompt
# file runs from ${CLAUDE_PLUGIN_ROOT}
grep -rhoE --include='*.md' '\$\{CLAUDE_PLUGIN_ROOT\}/([A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\.sh' \
  "$K/commands" "$K/agents" "$K/skills" \
  | sed -E 's|^\$\{CLAUDE_PLUGIN_ROOT\}/||; s|^(.*/)?([^/]+)$|\2	\1|; s|/$||' \
  | sort -u >"$SANDBOX/named"

# every kit script name: the ones prompt files run, and every .sh the plugin holds
{ cut -f1 "$SANDBOX/named"; find "$K" -name '*.sh' -type f -exec basename {} \; ; } \
  | sort -u >"$SANDBOX/names"

echo "==> no grant rule that allows a kit script matches one under scripts/"

if ! ls "$SANDBOX/grants"/*.meta >/dev/null 2>&1; then
  bad "the plugin ships at least one permission grant"
fi

for meta in "$SANDBOX/grants"/*.meta; do
  [ -f "$meta" ] || continue
  grant="${meta%.meta}.json"
  plugin="$(sed -n 1p "$meta")"
  label="$(sed -n 2p "$meta")"
  out="$(python3 - "$grant" "$plugin" "$SANDBOX/named" "$SANDBOX/names" <<'PY'
import json, re, sys
grant = json.load(open(sys.argv[1])).get("permissions", {})
plugin = sys.argv[2]
named = [l.rstrip("\n").split("\t") for l in open(sys.argv[3]) if l.strip()]
names = [l.strip() for l in open(sys.argv[4]) if l.strip()]

ARGS = [
    "",
    " 123",
    " 123 --sources copilot",
    " origin/main CLAUDE.md",
    " http://localhost:3000/ /tmp/shots/out.png",
    " stop --url 'http://localhost:3001' --stop 'kill 42' --branch b --path /tmp/wt",
    " --server 'bin/dev' --url 'http://localhost:3001' --remove 'x' --stop 'kill 42' --branch b --path /tmp/wt",
    " 123 --kind ux --human ready-for-human",
]

def matches(rule, call):
    if not (rule.startswith("Bash(") and rule.endswith(")")):
        return False
    pat = rule[5:-1]
    if pat.endswith(":*"):
        return call.startswith(pat[:-2])
    rx = "".join(".*" if c == "*" else re.escape(c) for c in pat)
    return re.fullmatch(rx, call, re.S) is not None

kit_calls = []
for name, d in named:
    for root in (plugin, "${CLAUDE_PLUGIN_ROOT}"):
        path = f"{root}/{d}/{name}" if d else f"{root}/{name}"
        kit_calls += [path + a for a in ARGS]

under_scripts = []
for name in names:
    for prefix in (
        "/home/dev/project/scripts/",
        "/home/dev/project/vendor/tool/scripts/",
        "./scripts/",
        "scripts/",
        plugin + "/scripts/",
        "${CLAUDE_PLUGIN_ROOT}/scripts/",
    ):
        under_scripts += [prefix + name + a for a in ARGS]

kit_rules = 0
for rule in grant.get("allow", []):
    if not any(matches(rule, c) for c in kit_calls):
        continue
    kit_rules += 1
    hit = next((c for c in under_scripts if matches(rule, c)), None)
    if hit:
        print(f"BAD\t{rule} matches {hit}")
    else:
        print(f"OK\t{rule} matches nothing under scripts/")
print(f"COUNT\t{kit_rules}")
PY
)"
  while IFS=$'\t' read -r kind msg; do
    case "$kind" in
      OK)  ok "$label: $msg" ;;
      BAD) bad "$label: $msg" ;;
    esac
  done <<<"$out"
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
