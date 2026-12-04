#!/usr/bin/env bash
set -uo pipefail

# C1: a reader of the README and docs/ finds no instructions for setting up a CI
# tending pass, and the kit ships no permission grant for one.
#
# The setup is a workflow in a consuming project that wakes on CI finishing and
# calls `/kit:review-copilot <N> unattended` on a PR. Its instructions are known
# by what they tell a reader to build: the trigger (`workflow_run`, not
# `check_suite`), the credential (a personal access token, `bot_name`), the
# workflow (`tend-prs`), the grant file the workflow merges, a sentence saying
# a CI gate calls review-copilot, and a link inviting the reader to the doc
# about tending on a CI runner. A sentence that only says the kit has no such
# gate is negated and not read as an instruction. ADRs record decisions as
# they were taken, so docs/adr is not read as instructions.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

report() { # found description
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (found:
$(printf '%s\n' "$1" | sed 's/^/    /'))"; fi
}

reader_docs() {
  echo "$ROOT/README.md"
  find "$ROOT/docs" -path "$ROOT/docs/adr" -prune -o -type f -name '*.md' -print | sort
}

echo "==> the kit ships no grant for a tending pass"

report "$(cd "$ROOT" && find plugins .claude-plugin -iname '*tending*' -print 2>/dev/null)" \
  "no file the kit ships is named for tending"

report "$(cd "$ROOT" && python3 - <<'PY'
import json, os, re
for base in ("plugins", ".claude-plugin"):
    for d, _, fs in os.walk(base):
        for f in fs:
            if not f.endswith(".json"):
                continue
            p = os.path.join(d, f)
            try:
                data = json.load(open(p))
            except Exception:
                continue
            if not isinstance(data, dict) or "permissions" not in data:
                continue
            note = str(data.get("_comment", ""))
            first = re.split(r"(?<=\.)\s", note, maxsplit=1)[0]
            if re.search(r"\btend|\bCI\b|\bworkflow|review-copilot", first, re.I):
                print(f"{p}: {first[:200]}")
PY
)" "no permission grant the kit ships describes itself as a CI or tending pass's"

echo "==> README and docs/ give no instructions for setting one up"

report "$(reader_docs | xargs grep -nF 'tending-settings.json' 2>/dev/null | sed "s|$ROOT/||")" \
  "README and docs/ name no tending grant file"

report "$(reader_docs | xargs grep -niE 'workflow_run|check_suite|tend-prs|bot_name|personal access token' 2>/dev/null | sed "s|$ROOT/||" | cut -c1-220)" \
  "README and docs/ describe no CI trigger, credential or workflow for tending"

report "$(reader_docs | python3 -c '
import os, re, sys
root = sys.argv[1]
NEG = re.compile(r"\b(no|not|never|nothing|none|without|nor|neither)\b|n[’\x27]t\b", re.I)
CI = re.compile(r"\bCI\b[^.;]*?\b(gate|runner|workflow|job)s?\b|\b(gate|workflow|job)\b[^.;]*?\bon (a |the )?CI\b", re.I)
VERB = re.compile(r"\b(call|calls|calling|run|runs|invoke|invokes|triage|triages|start|starts)\b", re.I)
for path in sys.stdin.read().split():
    text = open(path).read()
    rel = os.path.relpath(path, root)
    for para in re.split(r"\n\s*\n", text):
        for unit in re.split(r"\n(?=\s*(?:[-*|]|\d+\.) )", para):
            u = " ".join(unit.split())
            if "review-copilot" not in u:
                continue
            for s in re.split(r"(?<=[.;!?])\s+", u):
                if CI.search(s) and VERB.search(s) and not NEG.search(s):
                    print(f"{rel}: {s[:240]}")
' "$ROOT")" \
  "README and docs/ do not say a CI gate calls /kit:review-copilot"

report "$(reader_docs | xargs grep -noiE '\[[^]]*tending[^]]*\]\([^)]*\)' 2>/dev/null | sed "s|$ROOT/||")" \
  "README and docs/ link no reader to a guide on tending"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
