#!/usr/bin/env bash
set -uo pipefail

# C1: in an unattended /kit:ship-ticket, the hand-off phase's steps after the
# review round run on the model the phase was launched on, whatever model the
# round runs on.
#
# docs/commands.md states the mechanism: a `model:` or `effort:` in a prompt
# file's frontmatter applies for the rest of the current turn, so a command or
# skill run inline — through the Skill tool — carries its pin onto everything
# its caller does after it. A subagent, or a skill with `context: fork`, runs in
# its own turn and carries nothing back.
#
# So every command or skill the hand-off phase runs inline, and everything those
# run inline in turn, must name no model or effort unless it forks. What the
# phase launches through the Agent tool may pin whatever it likes.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"
HANDOFF="$K/skills/ticket-loop/hand-off.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

echo "==> the hand-off phase"

if [ -f "$HANDOFF" ]; then
  ok "plugins/kit/skills/ticket-loop/hand-off.md exists"
else
  bad "plugins/kit/skills/ticket-loop/hand-off.md exists"
fi

# The phase still closes a review round: it names /kit:review-copilot, or an
# agent or skill it reaches that does.
reaches_round="$(python3 - "$K" "$HANDOFF" <<'PY'
import os, re, sys
k, handoff = sys.argv[1], sys.argv[2]
text = open(handoff).read() if os.path.isfile(handoff) else ""
if "review-copilot" in text:
    print("direct"); sys.exit()
for name in set(re.findall(r"`/?kit:([\w-]+)", text)):
    for p in (f"{k}/agents/{name}.md", f"{k}/skills/{name}/SKILL.md", f"{k}/commands/{name}.md"):
        if os.path.isfile(p) and "review-copilot" in open(p).read():
            print(name); sys.exit()
PY
)"
if [ -n "$reaches_round" ]; then
  ok "hand-off still runs the review round"
else
  bad "hand-off still runs the review round (it names neither review-copilot nor anything that runs it)"
fi

echo "==> nothing hand-off runs inline carries a model or effort into its turn"

# Each inline target reached from hand-off, transitively, with the pin it
# carries. A unit (paragraph or list item) runs a target inline when it says
# "Skill tool", or tells the reader to invoke a backticked kit name, and does
# not launch it as a subagent.
pinned="$(python3 - "$K" "$HANDOFF" <<'PY'
import os, re, sys
k, handoff = sys.argv[1], sys.argv[2]

def units(text):
    for para in re.split(r"\n\s*\n", text):
        for u in re.split(r"\n(?=\s*(?:[-*]|\d+\.) )", para):
            yield " ".join(u.split())

def frontmatter(text):
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    return m.group(1) if m else ""

def resolve(name):
    for p in (f"{k}/commands/{name}.md", f"{k}/skills/{name}/SKILL.md"):
        if os.path.isfile(p):
            return p
    return None

INLINE = [
    re.compile(r"\b[Ii]nvoke\s+`/?kit:([\w-]+)`"),
    re.compile(r"`/?kit:([\w-]+)`[^.`]{0,60}\b(?:via|through) the \*{0,2}Skill tool"),
    re.compile(r"\b(?:via|through) the \*{0,2}Skill tool\*{0,2}[^.`]{0,30}`/?kit:([\w-]+)`"),
]
ISOLATED = re.compile(r"Agent tool|\bsubagent\b|\bagent\b", re.I)

def inline_targets(path):
    out = []
    for u in units(open(path).read()):
        for s in re.split(r"(?<=[.;!?])\s+", u):
            if ISOLATED.search(s):
                continue
            for rx in INLINE:
                out += [(n, u) for n in rx.findall(s)]
    return out

seen = set()
todo = [(handoff, [])]
while todo:
    path, chain = todo.pop()
    for name, unit in inline_targets(path):
        target = resolve(name)
        if not target or target in seen:
            continue
        seen.add(target)
        fm = frontmatter(open(target).read())
        forks = re.search(r"^context:\s*fork\s*$", fm, re.M)
        pins = re.findall(r"^((?:model|effort):.*)$", fm, re.M)
        via = " -> ".join(chain + [f"kit:{name}"])
        if pins and not forks:
            print(f"hand-off -> {via} ({os.path.relpath(target, k)}) pins {', '.join(p.strip() for p in pins)}")
            print(f"    run inline by: {unit[:220]}")
        todo.append((target, chain + [f"kit:{name}"]))
PY
)"
if [ -z "$pinned" ]; then
  ok "every command or skill hand-off runs inline leaves its model alone"
else
  bad "every command or skill hand-off runs inline leaves its model alone — these carry a pin onto hand-off's later steps:
$(printf '%s\n' "$pinned" | sed 's/^/    /')"
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
