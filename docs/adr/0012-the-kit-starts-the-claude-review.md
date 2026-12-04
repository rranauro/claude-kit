# The kit starts the Claude review on every PR it opens

ADR 0004 restored the `pr-review-on-create` hook on the premise that every PR
the kit produces is opened by `/kit:new-pull-request` from a Claude Code
session, which made coverage certain by construction. It kept registration
opt-in per project, and the review itself came to need a second switch —
`claude-review` named under `## Review sources`. A project that set neither got
no Claude review and no word that it was missing, so coverage was conditional
again. `## Review sources` also told the review round whether to wait, and a
declaration can only guess whether a review started: a kill switch or a failed
check left the round waiting out its ceiling for a review nobody began.

So `/kit:new-pull-request` runs `pr-review.sh` itself, right after
`gh pr create`, in every project, with nothing to set up. Once its checks pass,
and only where the review will post, the script stamps the PR with a placeholder
comment, which the finished review replaces. The stamp, not `## Review sources`,
decides whether the round waits for the Claude review: a stamp with a review is
collated, a stamp alone at the ceiling is missing, and no stamp is not run, with
no wait. `## Review sources` decides Copilot alone. The hook stays as a no-op.

## Considered Options

**Keep the opt-in.** Rejected: it is the gap this closes. A second review before
a human looks is worth having on every PR, and a switch per project means the
projects that never heard of it never get one.

**Register the hook from the plugin's own `hooks.json`.** Rejected: it fires on
every `gh pr create` Claude runs, kit or not; it double-fires beside a project's
existing registration, and the script has no dedup; and whether it fires under
the runner's `claude -p --plugin-dir` is undocumented, so runner coverage would be
an accident of the harness. It would still need a started signal for the round.

**Run the review in CI.** Rejected: a workflow needs a file and an API secret in
every consuming project — the per-project setup this removes — and bills an API
key where the session's review bills the person's subscription.

## Consequences

No project sets anything up, and every PR `/kit:new-pull-request` opens pays for
three agents.

The round's missing and not run mean what they say, because the stamp records
that a review started rather than inferring it. A comment rather than a label
carries it: a label must exist in the repo first, and an unattended pass may not
create one.

The unattended runner sets `SKIP_PR_REVIEW` for every session it starts, so its
PRs keep their earlier behaviour — no review, no stamp, no wait — until the
runner's own discussion settles whether they should get one. The kill switch
targets the runner alone; keying on the `unattended` token would also drop the
review from an unattended pass a person starts in their own session.

The hook is a no-op rather than deleted. Every registration points at the copy
inside the installed kit, so the update silences them all, and a project that
registered it gets one review per PR with no dedup logic.

A PR Claude opens outside `/kit:new-pull-request` gets no Claude review, even in
a project that had registered the hook.
