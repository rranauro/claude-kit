#!/usr/bin/env bash
set -uo pipefail

# C3: the preview still opens on its own after an attended run, without the
# person having to find the file — for an attended kit:visual-review and an
# attended kit:visual-pr run with HTML output alike.
#
# The skills are prose an agent follows, so "it opens on its own" is read off
# their instructions for an attended HTML run: every command they name, run as
# written with `open` and `xdg-open` stubbed to count what they launch, plus
# every sentence that tells the agent itself to open the preview. At least one
# of those must open it, and the HTML preview must exist beside the Markdown.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# Follows one skill's output instructions for one form of run — attended, the
# section that reads the project's `## Visual PR and review output` minus what
# it says of an unattended run; headless, its *Headless* section — in WORK, with
# OPEN_LOG collecting every launch. Prints key=value lines.
follow() { # skill mode work
  python3 -I - "$1" "$2" "$3" "$ROOT/plugins/kit" <<'PY'
import os, re, subprocess, sys

skill, mode, work, plugin_root = sys.argv[1:5]
skill_dir = os.path.dirname(skill)
log = os.environ["OPEN_LOG"]
lines = open(skill, encoding="utf-8").read().split("\n")

# drop the frontmatter
if lines and lines[0] == "---":
    end = lines.index("---", 1)
    lines = lines[end + 1:]

# headings outside fences
fence = False
heads = []
for i, l in enumerate(lines):
    if re.match(r"^\s*(```|~~~)", l):
        fence = not fence
        continue
    m = None if fence else re.match(r"^(#{1,6})\s+(.*)", l)
    if m:
        heads.append((i, len(m.group(1)), m.group(2)))

def section(pred):
    for n, (i, lvl, text) in enumerate(heads):
        if lvl > 2:
            continue
        stop = next((j for j, l2, _ in heads[n + 1:] if l2 <= 2), len(lines))
        body = lines[i + 1:stop]
        if pred(text, body):
            return body
    return None

if mode == "attended":
    scope = section(lambda t, b: any("Visual PR and review output" in l for l in b))
else:
    scope = section(lambda t, b: "headless" in t.lower())
if scope is None:
    print("found=0")
    sys.exit(0)

# blocks: paragraphs and list items, each a prose string plus the fenced lines after it
blocks = []
cur = {"prose": [], "fenced": []}
def flush():
    global cur
    if cur["prose"] or cur["fenced"]:
        blocks.append(cur)
    cur = {"prose": [], "fenced": []}
fence = False
for l in scope:
    if re.match(r"^\s*(```|~~~)", l):
        fence = not fence
        if not fence:
            flush()
        continue
    if fence:
        cur["fenced"].append(l.strip())
        continue
    if not l.strip() or re.match(r"^#{1,6}\s", l):
        flush()
        continue
    if re.match(r"^\s*([-*+]|\d+\.)\s", l) and cur["prose"]:
        flush()
    cur["prose"].append(l.strip())
flush()

if mode == "attended":
    blocks = [b for b in blocks
              if not re.match(r"^[-*+\s]*(unattended|headless)\b", " ".join(b["prose"]), re.I)]

RUNNABLE_HINTS = ("base directory>", "${CLAUDE_PLUGIN_ROOT}", "scripts/")
def first_word(cmd):
    words = [w for w in cmd.split() if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w)]
    return os.path.basename(words[0]) if words else ""
def runnable(cmd):
    return any(h in cmd for h in RUNNABLE_HINTS) or first_word(cmd) in ("open", "xdg-open")
def concrete(cmd):
    cmd = re.sub(r"<[^<>]*base director[^<>]*>", skill_dir, cmd)
    cmd = cmd.replace("${CLAUDE_PLUGIN_ROOT}", plugin_root)
    cmd = cmd.replace("<n>", "7")
    return re.sub(r"<[^<>]+>", work, cmd)
def launches():
    try:
        return len(open(log).read().splitlines())
    except FileNotFoundError:
        return 0

NEGATORS = {"not", "never", "don't", "dont", "doesn't", "won't", "to", "nor", "or", "no"}
OPEN_RE = re.compile(r"(?i)(?<![a-z'])open\s+(it|them|this|that|the\s+(preview|page|html|file|rendered|result|output)|CODE|a\s+browser)\b")
def tells_agent_to_open(prose):
    for m in OPEN_RE.finditer(prose):
        before = re.findall(r"[A-Za-z']+", prose[:m.start()].lower())
        if before and before[-1] in NEGATORS:
            continue
        return True
    return False

total = script_opens = told_opens = ran = 0
ran_fail = []
details = []
for b in blocks:
    text = " ".join(b["prose"])
    spans = []
    def keep(m):
        spans.append(m.group(1))
        return "\x00%d\x00" % (len(spans) - 1)
    guarded = re.sub(r"`([^`]+)`", keep, text)
    sentences = [s for s in re.split(r"(?<=[.!?])\s+(?=[A-Z*_\x00(\"])", guarded) if s.strip()] or [""]
    for k, s in enumerate(sentences):
        codes = [spans[int(n)] for n in re.findall(r"\x00(\d+)\x00", s)]
        if k == len(sentences) - 1:
            codes += b["fenced"]
        prose = re.sub(r"\x00\d+\x00", "CODE", s)
        direct = False
        for c in codes:
            if not runnable(c):
                continue
            before = launches()
            r = subprocess.run(["bash", "-c", concrete(c)], cwd=work,
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
            ran += 1
            if r.returncode != 0:
                ran_fail.append("%s (exit %d: %s)" % (c, r.returncode, r.stderr.strip()[:200]))
            n = launches() - before
            if first_word(c) in ("open", "xdg-open"):
                direct = True
                told_opens += n
            else:
                script_opens += n
            if n:
                details.append("`%s` launched %d" % (c, n))
        if not direct and tells_agent_to_open(prose):
            told_opens += 1
            details.append("told to open: %s" % prose.strip()[:160])

print("found=1")
print("ran=%d" % ran)
print("ran_fail=%s" % " | ".join(ran_fail))
print("script_opens=%d" % script_opens)
print("told_opens=%d" % told_opens)
print("opens=%d" % (script_opens + told_opens))
print("details=%s" % " ; ".join(details))
PY
}

field() { printf '%s\n' "$1" | sed -n "s/^$2=//p"; }

check() { # skill-name markdown-name
  local skill="$ROOT/plugins/kit/skills/$1/SKILL.md" work stubs out opens b
  echo "==> an attended kit:$1 run with HTML output"
  work="$(cd "$(mktemp -d)" && pwd -P)"
  stubs="$work/.stubs"
  mkdir -p "$stubs"
  export OPEN_LOG="$work/.opened"
  for b in open xdg-open; do
    printf '#!/usr/bin/env bash\nprintf "%%s %%s\\n" "%s" "$*" >> "$OPEN_LOG"\n' "$b" > "$stubs/$b"
    chmod +x "$stubs/$b"
  done
  printf '# Sample\n\nA sample page.\n' > "$work/$2.md"

  if [ ! -f "$skill" ]; then
    bad "the $1 skill exists at $skill"
    rm -rf "$work"; return
  fi
  out="$(PATH="$stubs:$PATH" follow "$skill" attended "$work")"
  if [ "$(field "$out" found)" != 1 ]; then
    bad "the $1 skill says how its output is written for a project's \`## Visual PR and review output\` section"
    rm -rf "$work"; return
  fi
  opens="$(field "$out" opens)"
  if [ "${opens:-0}" -ge 1 ]; then
    ok "following its attended HTML instructions opens the preview ($opens)"
  else
    bad "following its attended HTML instructions opens the preview — it opened nothing, so the person has to find the file (commands run: $(field "$out" ran))"
  fi
  if [ -f "$work/$2.html" ]; then
    ok "the HTML preview is written beside $2.md"
  else
    bad "the HTML preview is written beside $2.md — no $2.html in the output location"
  fi
  rm -rf "$work"
}

check visual-review visual-review
check visual-pr visual-pr-body

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
