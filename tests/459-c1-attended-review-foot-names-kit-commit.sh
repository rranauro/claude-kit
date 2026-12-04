#!/usr/bin/env bash
set -uo pipefail

# C1: a person reading an attended review page, in Markdown or HTML, finds at
# its foot the commit of the kit that wrote it.
#
# The attended page is written by a session following kit:visual-review — its
# *Template* is the page's shape and its *Output* says how the page is written
# and rendered. So the page's foot carries the kit's commit when the template
# ends on it, or the output step has the page end on it. The HTML is rendered
# from the Markdown, so the stamp the Markdown ends on must survive into it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$ROOT/plugins/kit/skills/visual-review/SKILL.md"
RENDER="$ROOT/plugins/kit/skills/visual-review/scripts/render_html.py"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The last non-blank lines of the page template: the first fenced block under
# the `## Template` heading.
template_tail() {
  python3 - "$SKILL" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
i = next((n for n, l in enumerate(lines) if re.match(r"^##\s+Template\s*$", l)), None)
if i is None:
    sys.exit()
while i < len(lines) and not lines[i].startswith("```"):
    i += 1
body = []
for l in lines[i + 1:]:
    if re.match(r"^```\s*$", l):
        break
    body.append(l)
tail = [l for l in body if l.strip()][-4:]
print("\n".join(tail))
PY
}

# The sentences of a `## <name>` section, one per line.
section_sentences() { # heading-regex
  python3 - "$SKILL" "$1" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
start = None
for n, l in enumerate(lines):
    m = re.match(r"^(#{1,6})\s+(" + sys.argv[2] + r")\s*$", l)
    if m:
        start, level = n, len(m.group(1))
        break
if start is None:
    sys.exit()
out = []
for l in lines[start + 1:]:
    m = re.match(r"^(#{1,6})\s", l)
    if m and len(m.group(1)) <= level:
        break
    out.append(l)
text = " ".join(" ".join(out).split())
for s in re.split(r"(?<=[.;])\s+", text):
    print(s)
PY
}

echo "==> the attended review page's foot"

[ -f "$SKILL" ] && ok "plugins/kit/skills/visual-review/SKILL.md exists" \
  || bad "plugins/kit/skills/visual-review/SKILL.md exists"

tail="$(template_tail)"
[ -n "$tail" ] && ok "the skill has a page template" || bad "the skill has a page template"

stamp_in_template=""
if printf '%s\n' "$tail" | grep -iE '\bkit\b' | grep -qiE 'commit|\bsha\b'; then
  stamp_in_template=1
fi
stamp_in_output=""
if section_sentences 'Output' | grep -iE '\b(foot|footer|ends?|last|closes?|bottom)\b' \
     | grep -iE '\bkit\b' | grep -qiE 'commit'; then
  stamp_in_output=1
fi

if [ -n "$stamp_in_template" ] || [ -n "$stamp_in_output" ]; then
  ok "the page ends on the commit of the kit that wrote it"
else
  bad "the page ends on the commit of the kit that wrote it (the template's last lines name no kit commit, and *Output* does not have the page end on one)"
  printf '       the template ends:\n%s\n' "$tail" | sed 's/^/         /' >&2
fi

# The HTML form is rendered from the Markdown; a stamp the Markdown ends on
# reaches the HTML intact and still after the page's body.
SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
cat > "$SANDBOX/visual-review.md" <<'MD'
**Advice:** trust automation — #7 a title

## Gist

The body of the page.

---

<sub>kit commit `0123456789abcdef0123456789abcdef01234567`</sub>
MD
if python3 -I "$RENDER" "$SANDBOX/visual-review.md" --no-open >/dev/null 2>&1 \
   && [ -f "$SANDBOX/visual-review.html" ]; then
  html="$(cat "$SANDBOX/visual-review.html")"
  body_at="$(printf '%s' "$html" | grep -n 'The body of the page' | head -1 | cut -d: -f1)"
  stamp_at="$(printf '%s' "$html" | grep -n '0123456789abcdef0123456789abcdef01234567' | tail -1 | cut -d: -f1)"
  if [ -n "$stamp_at" ] && [ -n "$body_at" ] && [ "$stamp_at" -ge "$body_at" ]; then
    ok "the HTML preview keeps the Markdown's closing stamp, after the body"
  else
    bad "the HTML preview keeps the Markdown's closing stamp, after the body"
  fi
else
  bad "the HTML preview renders from the Markdown page"
fi
rm -rf "$SANDBOX"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
