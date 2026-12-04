#!/usr/bin/env bash
set -uo pipefail

# C4: no prompt file or doc still says the phase pins no model or that its
# model is the subagent-model variable's to set — kit:ticket-loop's launch
# instruction and docs/commands.md's *Agents* section and kit:ticket-phase row
# included — and each names the operator's levers.
#
# The operator's levers over a phase are the session's model — /kit:ship-ticket's
# pin, `ship-startable.sh --model` — and CLAUDE_CODE_SUBAGENT_MODEL_FORCE.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$ROOT/docs/commands.md"
LOOP="$ROOT/plugins/kit/skills/ticket-loop/SKILL.md"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

# The loop's instruction for launching a phase agent: the paragraph that names
# kit:ticket-phase and the Agent tool, and the prose paragraph after it.
launch_instruction() {
  awk 'BEGIN { RS = "" }
       found { if ($0 !~ /^[ \t]*([-|#*]|[0-9]+\.)/ || $0 ~ /^\*\*/) { gsub(/\n/, " "); print }; exit }
       /kit:ticket-phase/ && /Agent tool/ { gsub(/\n/, " "); print; found = 1 }' "$LOOP"
}

# docs/commands.md's ## Agents section, up to the next ## heading.
agents_section() {
  awk '/^## / { if (on) exit; if ($0 ~ /^## Agents[ \t]*$/) on = 1 } on' "$DOC" | tr '\n' ' '
}

# The kit:ticket-phase row of the Agents table.
phase_row() {
  agents_section_raw | grep -E '^\| *`?kit:ticket-phase`? *\|' | head -1
}
agents_section_raw() {
  awk '/^## / { if (on) exit; if ($0 ~ /^## Agents[ \t]*$/) on = 1 } on' "$DOC"
}

# Does one passage name every lever?
check_levers() { # label text
  local label="$1" text="$2"
  if [ -z "$text" ]; then
    bad "$label exists"
    return
  fi
  printf '%s' "$text" | grep -qiE "session's|model of the (orchestrating |launching )?session" \
    && ok "$label names the session's model as a lever" \
    || bad "$label names the session's model as a lever"
  printf '%s' "$text" | grep -qE 'ship-ticket' \
    && ok "$label names /kit:ship-ticket's pin" \
    || bad "$label names /kit:ship-ticket's pin"
  printf '%s' "$text" | grep -qE 'ship-startable(\.sh)?`? `?--model' \
    && ok "$label names ship-startable.sh --model" \
    || bad "$label names ship-startable.sh --model"
  printf '%s' "$text" | grep -qE 'CLAUDE_CODE_SUBAGENT_MODEL_FORCE' \
    && ok "$label names CLAUDE_CODE_SUBAGENT_MODEL_FORCE" \
    || bad "$label names CLAUDE_CODE_SUBAGENT_MODEL_FORCE"
}

echo "==> the three named places name the operator's levers"

check_levers "kit:ticket-loop's launch instruction" "$(launch_instruction)"
check_levers "docs/commands.md's Agents section" "$(agents_section)"
check_levers "docs/commands.md's kit:ticket-phase row" "$(phase_row)"

echo
echo "==> no prompt file or doc says the phase pins no model, or hands its model to the variable"

stale="$(python3 - "$ROOT" <<'PY'
import os, re, sys
root = sys.argv[1]
files = []
for top in ("plugins", "docs"):
    for d, dirs, fs in os.walk(os.path.join(root, top)):
        files += [os.path.join(d, f) for f in fs if f.endswith(".md")]
for f in ("CONTEXT.md", "README.md"):
    p = os.path.join(root, f)
    if os.path.exists(p):
        files.append(p)

phase_file = re.compile(r"agents/ticket-phase\.md$|skills/ticket-loop/")
says_no_pin = re.compile(r"\bpins? (no model|nothing)\b|\bnames no model\b|\bno model of its own\b|but `?kit:ticket-phase`? pins\b", re.I)
var_decides = re.compile(
    r"pin would outrank the operator's lever"
    r"|CLAUDE_CODE_SUBAGENT_MODEL(?!_FORCE)`?[^.;]{0,80}\b(sets|decides|chooses|sizes|picks)\b"
    r"|\b(set|decided|chosen|sized|picked) by `?CLAUDE_CODE_SUBAGENT_MODEL(?!_FORCE)"
    r"|CLAUDE_CODE_SUBAGENT_MODEL(?!_FORCE)`?'s to (set|size|choose)", re.I)

for path in sorted(files):
    rel = os.path.relpath(path, root)
    raw = open(path).read()
    rows = [l for l in raw.splitlines() if l.lstrip().startswith("|")]
    prose = "\n".join(l for l in raw.splitlines() if not l.lstrip().startswith("|"))
    text = " ".join(prose.split())
    whole_file = bool(phase_file.search(rel))
    for s in rows + re.split(r"(?<=[.;:])\s+", text):
        about_phase = whole_file or "ticket-phase" in s
        if not about_phase:
            continue
        # In the phase's own files a "no model" sentence is about the phase
        # only where it does not name another agent it launches.
        if whole_file and "ticket-phase" not in s and re.search(r"test-writer|shape-reviewer|reclaim-sweep|criteria-reviewer|stakes-reviewer|reshape-inventory", s):
            continue
        if says_no_pin.search(s) or var_decides.search(s):
            print(f"{rel}: {s[:200]}")
PY
)"
if [ -z "$stale" ]; then
  ok "no prompt file or doc says the phase pins no model or that the variable sets its model"
else
  bad "no prompt file or doc says the phase pins no model or that the variable sets its model; found:"
  printf '%s\n' "$stale" | sed 's/^/       /' >&2
fi

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
