#!/usr/bin/env bash
# Retired PostToolUse hook. /kit:new-pull-request starts the Claude review itself
# (docs/adr/0012-the-kit-starts-the-claude-review.md), so this does nothing.
#
# Kept rather than deleted: every project that registered it points at this file
# inside the installed kit. A missing file would fail each of those registrations
# on every Bash call, and a working one would review each PR twice. A no-op here
# silences them all at the next update, with nothing for a project to change.

cat >/dev/null
exit 0
