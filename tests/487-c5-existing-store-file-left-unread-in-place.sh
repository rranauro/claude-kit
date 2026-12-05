#!/usr/bin/env bash
set -uo pipefail

# C5: a project's existing store file is left in place. The kit neither reads it
# nor deletes it.
#
# The store file is `.claude/observations.jsonl` at a project's main checkout.
# What the kit executes is its scripts and hooks, so no line of code in them may
# name the file or run the script that read it; what the kit's prompts tell an
# agent to do may not include removing it. The runner, the one script that ran
# against the store unattended, is run beside one and must leave it byte for
# byte as it was.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
SCRIPT="$K/scripts/ship-startable.sh"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | head -n 15 | sed 's/^/    /'))"; fi
}

RECORD='{"v": 3, "id": "readme-says-hello-where-it-should-say-goodbye", "at": "2026-12-05", "by": "kit:grilling", "ctx": {"repo": null, "issue": null, "branch": "main", "pr": null}, "claim": "README says hello where it should say goodbye", "who": "agent", "affected": "an agent reads the wrong thing", "check": "grep -c hello README.md", "witness": "1", "surfaced": "a pass saw it", "action": "a ticket that changes the README greeting", "waiting": "ticket", "decision": "change it to goodbye"}'

echo "==> no code the kit runs reads or deletes the store file"

[ -d "$K/scripts" ] && ok "plugins/kit/scripts exists" || bad "plugins/kit/scripts exists"

# Code lines only: a comment may say the file is left alone.
found="$(for f in "$K"/scripts/* "$K"/hooks/*; do
  [ -f "$f" ] || continue
  grep -nE 'observations\.jsonl|observations\b.*\.jsonl|observe\.sh' "$f" \
    | grep -vE '^[0-9]+:[[:space:]]*#' \
    | grep -vE '"_comment"' \
    | sed "s|^|${f#"$ROOT/"}:|"
done)"
report "$found" "no shipped script, hook or grant names the store file or the script that read it"

echo "==> no prompt tells an agent to remove it"

found="$(python3 - "$ROOT" "$K" <<'PY'
import os, re, sys
root, k = sys.argv[1], sys.argv[2]
STORE = re.compile(r"observations\.jsonl|observation[- ]store|the store file", re.I)
GONE = re.compile(r"\b(rm|delete|deletes|deleting|remove|removes|removing|clean up|clear|clears|truncate|unlink)\b", re.I)
NEG = re.compile(r"\b(not|no|never|nor|neither|without|cannot)\b|n['’]t\b", re.I)
for dirpath, _, files in os.walk(k):
    for f in sorted(files):
        path = os.path.join(dirpath, f)
        try:
            text = open(path).read()
        except (UnicodeDecodeError, OSError):
            continue
        for para in re.split(r"\n\s*\n", text):
            for s in re.split(r"(?<=[.;!?])\s+", " ".join(para.split())):
                if STORE.search(s) and GONE.search(s) and not NEG.search(s):
                    print(f"{os.path.relpath(path, root)}: {s[:240]}")
PY
)"
report "$found" "no prompt file tells an agent to delete the store file"

echo "==> the runner leaves a project's store file as it was"

run_beside_store() { # args... -> status of the comparison, 0 when untouched
  local sandbox main
  sandbox="$(cd "$(mktemp -d)" && pwd -P)"
  main="$sandbox/main"
  git init -q "$main"
  git -C "$main" symbolic-ref HEAD refs/heads/main
  git -C "$main" config user.email test@example.com
  git -C "$main" config user.name "Test"
  echo hello > "$main/README.md"
  git -C "$main" add -A
  git -C "$main" commit -qm initial
  mkdir -p "$main/.claude" "$sandbox/bin"
  printf '%s\n' "$RECORD" > "$main/.claude/observations.jsonl"
  echo ".claude/observations.jsonl" >> "$main/.git/info/exclude"
  cp "$main/.claude/observations.jsonl" "$sandbox/before.jsonl"

  cat > "$sandbox/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
if [ "${1-}" = agents ]; then echo '[]'; exit 0; fi
[ "${1-}" = stop ] && exit 0
for a in "$@"; do
  case "$a" in
    */kit:list*) printf '<!-- kit-startable: begin -->\nbug:\n<!-- kit-startable: end -->\n'; exit 0 ;;
  esac
done
exit 0
CLAUDE
  printf '#!/usr/bin/env bash\ncase "$*" in *--json*) echo "[]" ;; esac\n' > "$sandbox/bin/gh"
  chmod +x "$sandbox/bin/claude" "$sandbox/bin/gh"

  PATH="$sandbox/bin:$ORIG_PATH" HOME="$sandbox" \
    SHIP_STARTABLE_MIN_SECONDS=0 SHIP_STARTABLE_BG_POLL=0 \
    "$SCRIPT" bug "$@" --repo "$main" --max 1 --poll-seconds 1 </dev/null >/dev/null 2>&1

  local status=1
  if [ -f "$main/.claude/observations.jsonl" ] \
     && cmp -s "$sandbox/before.jsonl" "$main/.claude/observations.jsonl"; then
    status=0
  fi
  rm -rf "$sandbox"
  return "$status"
}

if run_beside_store; then ok "a run leaves the store file in place, unchanged"
else bad "a run leaves the store file in place, unchanged"; fi

if run_beside_store --bg; then ok "a background run leaves the store file in place, unchanged"
else bad "a background run leaves the store file in place, unchanged"; fi

PATH="$ORIG_PATH"; HOME="$ORIG_HOME"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
