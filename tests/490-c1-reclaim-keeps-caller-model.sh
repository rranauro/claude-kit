#!/usr/bin/env bash
set -uo pipefail

# C1: when kit:start-ticket or kit:worktree-conventions reclaims a worktree
# partway through, everything after the reclaim runs on the model the caller
# was already on.
#
# A model or effort in a prompt file's frontmatter lasts for the rest of the
# turn it runs in. So every piece a reclaim reaches inline — through the Skill
# tool, or by being run — must name neither; a plugin subagent or a forked
# skill runs in its own turn and may. The pieces are found by following the
# handoffs the files themselves write, from the passages where each caller
# removes or reclaims a worktree, so no target is assumed here.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/plugins/kit"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

walk() { # caller-file
  python3 - "$ROOT" "$1" "$K/skills/start-ticket/SKILL.md" "$K/skills/worktree-conventions/SKILL.md" <<'PY'
import os, re, sys
root, start, *callers = sys.argv[1:]
K = os.path.join(root, "plugins", "kit")

HANDOFF = re.compile(r"\b(invok\w*|run|runs|running|launch\w*|hand(s|ed|ing)? (it |them )?off|Skill tool|Agent tool)\b", re.I)
NAME = re.compile(r"`/?kit:([a-z0-9-]+)")
RECLAIM = re.compile(r"\b(remov\w*|reclaim\w*|tear\w* down|garbage)\b", re.I)

def units(text):
    """(section-index, unit) for each paragraph or list item."""
    sec = 0
    out = []
    for para in re.split(r"\n\s*\n", text):
        if re.match(r"\s*#", para):
            sec += 1
        for u in re.split(r"\n(?=\s*(?:[-*>]|\d+\.) )", para):
            out.append((sec, " ".join(u.split())))
    return out

def sentences(u):
    return [s for s in re.split(r"(?<=[.;!?])\s+", u) if s]

def body(path):
    t = open(path).read()
    if t.startswith("---\n"):
        end = t.find("\n---", 4)
        if end != -1:
            return t[:end], t[end + 4:]
    return "", t

def resolve(name):
    for kind, p in (("command", os.path.join(K, "commands", name + ".md")),
                    ("skill", os.path.join(K, "skills", name, "SKILL.md")),
                    ("agent", os.path.join(K, "agents", name + ".md"))):
        if os.path.isfile(p):
            return kind, p
    return None, None

def handoffs(text):
    for u in [u for _, u in units(text)]:
        for s in sentences(u):
            if HANDOFF.search(s):
                for n in NAME.findall(s):
                    yield n

rel = lambda p: os.path.relpath(p, root)

# The reclaim handoffs of the caller: a sentence that hands off and names
# removing or reclaiming, inside a unit about a worktree — or any handoff in the
# unit answering a question put to the person about removing one.
_, text = body(start)
us = units(text)
seeds, direct = [], False
for i, (sec, u) in enumerate(us):
    if not re.search(r"worktree", u, re.I):
        continue
    if RECLAIM.search(u) and re.search(r"worktree-reclaim\.sh[^`]*--(act|target)", u):
        direct = True
    for s in sentences(u):
        if HANDOFF.search(s) and RECLAIM.search(s):
            seeds += NAME.findall(s)
    if u.startswith(">") and "?" in u and RECLAIM.search(u):
        for s2, w in us[i + 1:i + 3]:
            if s2 != sec or w.startswith(">"):
                break
            for s in sentences(w):
                if HANDOFF.search(s):
                    seeds += NAME.findall(s)
            break
seeds = list(dict.fromkeys(seeds))
print("SEEDS " + " ".join(seeds))
print("DIRECT " + ("yes" if direct else "no"))

# The callers' other passages are not the reclaim, so neither caller is entered
# again from inside it.
visited = {os.path.realpath(c) for c in callers}
queue = [(n, rel(start)) for n in seeds]
while queue:
    name, via = queue.pop(0)
    kind, path = resolve(name)
    if path is None:
        print(f"UNRESOLVED kit:{name} (handed off from {via})")
        continue
    if os.path.realpath(path) in visited:
        continue
    visited.add(os.path.realpath(path))
    fm, b = body(path)
    if kind == "agent" or re.search(r"^context:\s*fork\s*$", fm, re.M):
        print(f"ISOLATED {rel(path)}")
        continue
    for line in fm.splitlines():
        m = re.match(r"^(model|effort):\s*(.*)$", line)
        if m and not (m.group(1) == "model" and m.group(2).strip() == "inherit"):
            print(f"PIN {rel(path)} names {line.strip()} and runs inline (reached from {via})")
    print(f"INLINE {rel(path)}")
    for n in handoffs(b):
        queue.append((n, rel(path)))
PY
}

for caller in start-ticket worktree-conventions; do
  file="$K/skills/$caller/SKILL.md"
  echo "==> kit:$caller reclaiming a worktree"

  if [ ! -f "$file" ]; then
    bad "plugins/kit/skills/$caller/SKILL.md exists"
    continue
  fi

  out="$(walk "$file")"
  seeds="$(printf '%s\n' "$out" | sed -n 's/^SEEDS //p')"
  direct="$(printf '%s\n' "$out" | sed -n 's/^DIRECT //p')"

  if [ -n "$seeds" ] || [ "$direct" = yes ]; then
    ok "kit:$caller still reclaims a worktree (hands off to:${seeds:+ $seeds}${direct:+, script: $direct})"
  else
    bad "kit:$caller still reclaims a worktree — no passage removing one hands off to a kit piece or runs worktree-reclaim.sh"
  fi

  unresolved="$(printf '%s\n' "$out" | grep '^UNRESOLVED ' || true)"
  if [ -z "$unresolved" ]; then
    ok "every piece kit:$caller's reclaim hands off to resolves to a file the kit ships"
  else
    bad "every piece kit:$caller's reclaim hands off to resolves to a file the kit ships:
$(printf '%s\n' "$unresolved" | sed 's/^/    /')"
  fi

  pins="$(printf '%s\n' "$out" | grep '^PIN ' | sed 's/^PIN //' || true)"
  if [ -z "$pins" ]; then
    ok "nothing kit:$caller's reclaim runs inline names a model or effort, so the caller keeps its own"
  else
    bad "nothing kit:$caller's reclaim runs inline names a model or effort, so the caller keeps its own:
$(printf '%s\n' "$pins" | sed 's/^/    /')"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
