#!/usr/bin/env bash
set -uo pipefail

# C3: an operator following the docs runs the runner from plugins/kit/run/, and
# that directory holds nothing an agent runs.
#
# The docs are what an operator reads: the README, the glossary, docs/ (ADRs
# record decisions rather than instruct, so they are left out), and the prompt
# files that tell a person to start the runner. "Nothing an agent runs" is read
# from the agent's side: no prompt file runs a file there from the plugin root,
# no grant the plugin ships allows one, and no script or hook outside the
# directory calls or sources one.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
RUN="$K/run"
RUNNER="$RUN/ship-startable.sh"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> the runner is in plugins/kit/run/ and starts from there"

if [ -f "$RUNNER" ] && [ -x "$RUNNER" ]; then
  ok "plugins/kit/run/ship-startable.sh is an executable file"
  err="$(mktemp)"
  out="$("$RUNNER" </dev/null 2>"$err")"
  code=$?
  if [ "$code" -eq 2 ] && grep -q 'usage:' "$err"; then
    ok "run with no label, it prints its usage and exits 2"
  else
    bad "run with no label, it prints its usage and exits 2 (exit $code)"
  fi
  if grep -qiE 'no such file|not found|cannot open' "$err"; then
    bad "it starts without failing to find a file it loads: $(grep -iE 'no such file|not found|cannot open' "$err" | head -1)"
  else
    ok "it starts without failing to find a file it loads"
  fi
  rm -f "$err"
else
  bad "plugins/kit/run/ship-startable.sh is an executable file"
fi

echo "==> the docs send an operator to plugins/kit/run/"

docs="$( { ls "$ROOT"/README.md "$ROOT"/CONTEXT.md 2>/dev/null
           find "$ROOT/docs" -path "$ROOT/docs/adr" -prune -o -name '*.md' -type f -print
           find "$K/commands" "$K/agents" "$K/skills" -name '*.md' -type f; } | sort -u )"

refs="$(while IFS= read -r f; do
          grep -noE '[^[:space:]`"'"'"'(]*/ship-startable\.sh' "$f" | sed "s|^|${f#"$ROOT"/}:|"
        done <<<"$docs")"

right="$(printf '%s\n' "$refs" | grep -E ':[^:]*plugins/kit/run/ship-startable\.sh$' || true)"
wrong="$(printf '%s\n' "$refs" | grep . | grep -vE ':[^:]*plugins/kit/run/ship-startable\.sh$' || true)"

if [ -n "$right" ]; then
  ok "the docs name the runner as plugins/kit/run/ship-startable.sh"
else
  bad "the docs name the runner as plugins/kit/run/ship-startable.sh"
fi
if [ -z "$wrong" ]; then
  ok "the docs name the runner by no other path"
else
  while IFS= read -r w; do
    bad "the docs name the runner by no other path: $w"
  done <<<"$wrong"
fi

echo "==> plugins/kit/run/ holds nothing an agent runs"

if [ ! -d "$RUN" ]; then
  bad "plugins/kit/run/ exists"
else
  hits="$(grep -rnoE --include='*.md' '\$\{CLAUDE_PLUGIN_ROOT\}/run/[^[:space:]`]*' \
    "$K/commands" "$K/agents" "$K/skills" || true)"
  if [ -z "$hits" ]; then
    ok "no prompt file runs a file in run/ from the plugin root"
  else
    bad "no prompt file runs a file in run/ from the plugin root: $(printf '%s' "$hits" | head -1)"
  fi

  files="$(find "$RUN" -type f -exec basename {} \; | sort -u)"

  grants="$(find "$K" -name '*.json' -type f | sort)"
  allowed="$(python3 - "$K" "$files" $grants <<'PY'
import json, re, sys
plugin, files, paths = sys.argv[1], sys.argv[2].split(), sys.argv[3:]
def matches(rule, call):
    if not (rule.startswith("Bash(") and rule.endswith(")")):
        return False
    pat = rule[5:-1]
    if pat.endswith(":*"):
        return call.startswith(pat[:-2])
    rx = "".join(".*" if c == "*" else re.escape(c) for c in pat)
    return re.fullmatch(rx, call, re.S) is not None
for p in paths:
    try:
        allow = json.load(open(p)).get("permissions", {}).get("allow", [])
    except Exception:
        continue
    for f in files:
        for root in (plugin, "${CLAUDE_PLUGIN_ROOT}"):
            for args in ("", " bug", " bug --max 1", " 123"):
                call = f"{root}/run/{f}{args}"
                for rule in allow:
                    if matches(rule, call):
                        print(f"{p.split('/plugins/kit/',1)[-1]}: {rule} allows {call}")
PY
)"
  if [ -z "$allowed" ]; then
    ok "no grant the plugin ships allows a file in run/"
  else
    bad "no grant the plugin ships allows a file in run/: $(printf '%s\n' "$allowed" | head -1)"
  fi

  callers=""
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    while IFS= read -r s; do
      hit="$(grep -nF "$f" "$s" | grep -vE '^[0-9]+:[[:space:]]*#' | head -1)"
      [ -n "$hit" ] && callers="${callers}${s#"$ROOT"/}:${hit} (names $f)"$'\n'
    done < <(find "$K" -path "$RUN" -prune -o -type f -name '*.sh' -print)
  done <<<"$files"
  callers="$(printf '%s' "$callers" | sort -u)"
  if [ -z "$callers" ]; then
    ok "no script or hook outside run/ calls or sources a file in it"
  else
    while IFS= read -r c; do
      bad "no script or hook outside run/ calls or sources a file in it: $c"
    done <<<"$callers"
  fi
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
