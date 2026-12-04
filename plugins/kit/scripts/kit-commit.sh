#!/usr/bin/env bash
# Print the commit of the copy of the kit this script sits in, or `unknown`.
#
# The kit carries no version; its commit is its version (ADR 0006). A review
# stamps this so a page showing wording the kit has since removed can be told
# apart from wording the model invented — which is why it names the copy that
# was loaded, never what the checkout or marketplace says is current.
#
# Resolution, first that answers:
#   1. the harness's install record whose installPath is this root — an
#      installed copy has no .git, and the record carries its full commit;
#   2. the git work tree this root itself sits in (a local checkout or a
#      directory-source marketplace), marked `+uncommitted` when the plugin's
#      files differ from HEAD;
#   3. `unknown`.
# The trap in 2: a bare `git rev-parse` from a copy with no .git walks up into
# whatever repository encloses it and reports that one's commit. So the work
# tree must contain this root, and the root must be tracked in it.
#
# Always exits 0: a review is never withheld for want of a stamp.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd -P)"
[ -n "$ROOT" ] || { echo unknown; exit 0; }

from_install_record() {
  local record="${HOME}/.claude/plugins/installed_plugins.json"
  [ -f "$record" ] || return 1
  command -v python3 >/dev/null 2>&1 || return 1
  python3 -I - "$record" "$ROOT" <<'PY' 2>/dev/null
import json, os, re, sys
record, root = sys.argv[1], sys.argv[2]
try:
    plugins = json.load(open(record)).get("plugins", {})
except (OSError, ValueError, AttributeError):
    sys.exit(1)
for entries in plugins.values():
    for entry in entries if isinstance(entries, list) else [entries]:
        if not isinstance(entry, dict):
            continue
        path = entry.get("installPath") or ""
        sha = entry.get("gitCommitSha") or ""
        if path and os.path.realpath(path) == root and re.fullmatch(r"[0-9a-f]{7,40}", sha):
            print(sha)
            sys.exit(0)
sys.exit(1)
PY
}

from_work_tree() {
  local top sha
  top="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" || return 1
  top="$(cd "$top" 2>/dev/null && pwd -P)" || return 1
  case "$ROOT/" in "$top"/*) ;; *) return 1 ;; esac
  # A copy dropped inside an unrelated repository is untracked there.
  [ -n "$(git -C "$ROOT" ls-files -- . 2>/dev/null | head -1)" ] || return 1
  sha="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null)" || return 1
  if [ -n "$(git -C "$ROOT" status --porcelain -- . 2>/dev/null | head -1)" ]; then
    sha="${sha}+uncommitted"
  fi
  printf '%s\n' "$sha"
}

from_install_record || from_work_tree || echo unknown
exit 0
