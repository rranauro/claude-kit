#!/usr/bin/env bash
set -uo pipefail

# C4: the agent that does grounding's discovery pins its own model in its own
# file, its launcher passes none, and docs/commands.md's *Agents* section
# lists it.
#
# The agent is found where the design command's grounding step names it: a
# kit:<name> there with a file under plugins/kit/agents/.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESIGN="$ROOT/plugins/kit/commands/design.md"
AGENTS="$ROOT/plugins/kit/agents"
DOC="$ROOT/docs/commands.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# A markdown section of a file, joined onto one line: from the first heading
# matching the pattern to the next heading of the same or a higher level.
section() { # file heading-regex
  python3 - "$1" "$2" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
start = None
for i, l in enumerate(lines):
    m = re.match(r"^(#{1,6})\s+.*(" + sys.argv[2] + ")", l, re.I)
    if m:
        start, level = i, len(m.group(1))
        break
if start is None:
    sys.exit()
out = [lines[start]]
for l in lines[start + 1:]:
    m = re.match(r"^(#{1,6})\s", l)
    if m and len(m.group(1)) <= level:
        break
    out.append(l)
print(" ".join(" ".join(out).split()))
PY
}

# The value of one key in the file's leading YAML frontmatter, unquoted.
frontmatter_value() { # file key
  awk -v key="$2" '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    NR > 1 {
      k = $0; sub(/:.*/, "", k)
      if (k == key) { v = $0; sub(/^[^:]*:[ \t]*/, "", v); gsub(/^["\047]|["\047][ \t]*$/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
    }
  ' "$1"
}

echo "==> the agent that does grounding's discovery"

ground="$(section "$DESIGN" '\bground')"
agents="$(printf '%s' "$ground" | grep -oE 'kit:[a-z0-9-]+' | sed 's/^kit://' | sort -u | while read -r n; do
  [ -f "$AGENTS/$n.md" ] && echo "$n"; done)"

if [ -z "$agents" ]; then
  bad "the design command's grounding step names the agent that does its discovery (no kit:<agent> there with a file under plugins/kit/agents/)"
fi

agents_section="$(section "$DOC" '^agents\s*$|\bagents$')"
[ -n "$agents_section" ] && ok "docs/commands.md has an Agents section" \
  || bad "docs/commands.md has an Agents section"

for a in $agents; do
  ok "the grounding step names kit:$a, which ships as plugins/kit/agents/$a.md"

  name="$(frontmatter_value "$AGENTS/$a.md" name)"
  [ "$name" = "$a" ] && ok "its frontmatter names it $a" \
    || bad "its frontmatter names it $a (got '$name')"

  model="$(frontmatter_value "$AGENTS/$a.md" model)"
  [ -n "$model" ] && ok "it pins its own model in its own file (model: $model)" \
    || bad "it pins its own model in its own file (its frontmatter names no model)"

  # The launcher: every sentence of the design command naming the agent puts no
  # model on the call, and one of them says it passes none.
  verdict="$(python3 - "$DESIGN" "$a" <<'PY'
import re, sys
text = " ".join(open(sys.argv[1]).read().split())
a = "kit:" + sys.argv[2]
sents = [s for s in re.split(r"(?<=[.;])\s+", text) if a in s]
para = " ".join(sents)
none = re.compile(r"pass(es|ing)?( it)? no model|no model|with none|launch(es)? it with none|none of them a model|passes none|without (passing )?a model|names? no model", re.I)
passes = re.compile(r"(pass(es|ing)?|with|on the call)[^.]{0,30}\bmodel[:=]?\s*`?(opus|sonnet|haiku|inherit)\b", re.I)
if any(passes.search(s) for s in sents):
    print("passes"); sys.exit()
# Also accept the passes-none statement in the paragraph that names the agent.
paras = [" ".join(p.split()) for p in re.split(r"\n\s*\n", open(sys.argv[1]).read()) if a in p]
print("none" if any(none.search(p) for p in paras) else "silent")
PY
)"
  case "$verdict" in
    none)   ok "the design command launches it passing no model" ;;
    passes) bad "the design command launches it passing no model (it puts a model on the call)" ;;
    *)      bad "the design command launches it passing no model (where it names kit:$a it does not say it passes none)" ;;
  esac

  if printf '%s' "$agents_section" | grep -q "kit:$a\`\|kit:$a\b"; then
    ok "docs/commands.md's Agents section lists kit:$a"
  else
    bad "docs/commands.md's Agents section lists kit:$a"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
