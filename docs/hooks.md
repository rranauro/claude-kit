# Hooks

The kit registers no hook. `plugins/kit/hooks/pr-review-on-create.sh` is the
retired `PostToolUse` hook that once started the Claude review on `gh pr create`;
`/kit:new-pull-request` starts it now, in every project, so the file reads its
input and exits 0. It stays because projects that registered it point their
`.claude/settings.json` at the copy inside the installed kit: a deleted file would
fail each of those registrations on every Bash call, and a working one would
review each PR twice. A registration can be removed at leisure; until then it
does nothing. [ADR 0011](adr/0011-the-kit-starts-the-claude-review.md) says why
the review moved, and [pr-review.md](pr-review.md) how it runs now.

## Why a commit gate is a hook and not a command

A gate is binary — did it pass? — and a hook can't be talked out of it the way a
command can when the code looks fine. Remediation is the opposite: triaging a
security scanner's finding into a real hole or a false positive is judgment, and
a shell script has none. So a project's hook enforces and `/kit:commit` fixes,
which keeps `/kit:commit` stack-neutral. Tests stay in the command for the same
reason — choosing which tests cover a change is judgment, and a full suite would
blow the hook timeout.
