# Tending on a CI runner

**A ship pass closes its own review round.** `kit:ticket-loop` `hand-off` opens
the PR as a draft, addresses both automated reviews in the worktree it is already
sitting in, and marks the PR ready with auto-merge on — so a PR that pass opened
arrives already reviewed and needs nothing from a runner.

This is the fallback, for every PR nobody's ship pass opened: one raised by hand,
one whose pass parked before the round closed, one whose round timed out. There
the PR opens with auto-merge off, Copilot reviews it, CI goes green, and a
`workflow_run` job in the consuming project decides what happens next — a bash
gate answers the cheap questions, and where a judgement is genuinely needed it
calls `/kit:review-copilot <N> unattended`. Nothing runs on your laptop, and
there is nothing to start.

What follows is what that setup gets wrong when it is built the obvious way.

## Call `/kit:review-copilot <N> unattended`

A workflow already knows which PR woke it and has that branch checked out, so
there is no sweep to run and no worktree to survey. Point the runner at the one
command that does the judging, in unattended mode, where it writes the triage
marker and applies the merge decision itself.

What the runner gives up is the repair of a red check. That is deliberate:
repairing a check is not review triage, and a red PR is visible without anything
saying so.

## The gate must read `kit-hold` before it merges, not before it triages

A PR labelled `kit-hold` is one a person is in charge of, and the label is
usually on the PR before CI ever finishes — `/kit:new-pull-request` transcribes
it from the issue at creation time. It can also arrive later:
`/kit:review-copilot` writes it when someone declines auto-merge at its prompt,
which is the only record that the decline happened, and `kit:ticket-loop`
writes it when a derived plan needs a look before it merges, or when a person at an
attended hand-off holds on the shape review. Without the gate
honouring it, the next firing re-enables the thing they just declined. A gate that does not check it
merges the one PR a human deliberately asked to see first, and does so within
minutes.

The hold only ever withholds the merge. An unreviewed round on a held PR still
gets closed — `/kit:review-copilot <N> unattended` runs the same as it would on
any other PR, verifies the findings, pushes what it fixes, and closes the round
at Step 7.5 — so a held PR does not sit unread until the person watching it
opens it themselves. What the hold changes is Step 8: finding `kit-hold` on the
PR, the pass reports the round as closed and stops there, and never calls
`gh pr merge`. The gate has the same rule on its own later firings — a
closed-round PR with auto-merge still off is the one place it would otherwise
call `gh pr merge` itself, and `kit-hold` is what tells it not to. Never remove the
label; clearing it is a human's to do.

**The gate also reads `## Auto-merge` before that call, and the repository's
`allow_auto_merge`.** A PR the kit left for a person under `- off`, or in a
repository that does not allow auto-merge, is exactly a closed-round, green,
unheld PR with auto-merge off — no `kit-hold` is written for it, because the
rule is the project's and not a decision about one PR. A gate that arms on that
shape alone overrides the project's `off` on the next firing. Read the section
from the base branch's tracked `CLAUDE.md`, since a runner has no
`CLAUDE.local.md`; where it says `off` or the repository answers `false`, the
gate never calls `gh pr merge`, and where it names a method, that is the flag.

## The round is closed by a marker, not by the run that closed it

`/kit:review-copilot` posts `<!-- kit-review-closed -->` as a PR comment carrying
its summary, and adds a `kit-review-closed` label alongside it. Where the round
escalated, the summary says why and the pass adds `kit-hold` as well — the same
label a person's own veto uses. So does a round that left a finding for the
person, since its question is about the diff that would merge.

A round that dropped a finding outside the diff as a design signal did not
escalate, and it adds no other label: the gates ran and the round closed, so
nothing about the change is unestablished, and the summary comment, which lives
on the PR and so survives a runner that discards its checkout, is where the
signal is kept.
`workflow_run` fires again on every subsequent push, so a gate that does not look
for the record first re-runs a round already answered — paying for a model to
reach the same conclusion, and stacking a second summary comment on the PR saying
so.

**Read the label, not the comment.** The comment is authoritative and carries the
reasoning, but finding it costs a call per PR, and that cost is paid on every
firing whether or not there is work — which is the one cost that scales with the
polling interval rather than with the amount of work. The label is in the PR list
the gate already fetches. A PR with the comment and no label wakes a model that
finds the round closed and stops, which is the direction to fail in.

Skip an escalated PR on the same label. An escalation carries
`kit-review-closed` too, because what it needs is a person rather than another
model pass.

The round is closed by whoever closed it, not by the runner. A round handled in
someone's session writes the same record, so a gate that fires afterwards sees it
and stays quiet.

## Two automated reviewers, on every PR a session opens

Copilot fires on every PR regardless. Every PR `/kit:new-pull-request` opens
from a person's session also gets a headless Claude review, posted as a comment
carrying the `<!-- claude-pr-review -->` marker — `/kit:review-copilot` reads
both and treats agreement on the same line as a stronger signal. The runner's
own PRs do not: `ship-startable.sh` sets `SKIP_PR_REVIEW` for every session it
starts, so they get no Claude review and their round waits on none.
`kit:visual-review` still reviews a PR on demand either way. Why the review was
removed, restored, and then taken off per-project opt-in, and what each trade
cost, is [ADR 0003](adr/0003-one-automated-reviewer.md),
[ADR 0004](adr/0004-restore-the-pr-review-hook.md) and
[ADR 0011](adr/0011-the-kit-starts-the-claude-review.md).

## Every act GitHub attributes needs a user credential

`GITHUB_TOKEN` identifies the Actions bot, and a bot is not a person GitHub will
let drive a repository. Three separate acts each carry an identity, each takes
the credential from somewhere different, and each fails quietly on its own:

| Act | Where the identity comes from | What a bot identity costs |
|---|---|---|
| The commit | `bot_name` / `bot_id` on the action | A ruleset demanding attributed changes refuses it |
| The push | `token:` on `actions/checkout`, which persists it for git | CI returns `action_required` and waits for a click |
| The merge | Whoever enabled auto-merge | The PR's `Closes #N` never fires; the ticket stays open |

The third is the quietest. The link is registered, the keyword is in the body,
GitHub simply does not act on it for a merge performed as a bot — so the work
lands, the PR closes, and the ticket sits open with nothing reporting it.

Use a fine-grained personal access token for all three. Setting one and not the
others produces a pass that looks correct and is not.

## `check_suite` never arrives

GitHub refuses to trigger a workflow on a check suite that Actions created,
which is every check suite in a repository whose CI is Actions. A workflow
waiting on it never fires, and the failure is silent — there is no run to look
at, so the setup reads as working until someone notices every pass was started by
hand.

Use `workflow_run` on the CI workflow instead. It has one guard of its own: a run
whose push authenticated as `GITHUB_TOKEN` does not fire it. That guard is the
same rule as the table above, arriving a third way — a pass that pushes as the
bot never sees its own round return.

`workflow_run` only fires from the default branch's copy of the workflow file, so
a change to the trigger cannot test itself on its own PR.

## Let the gate do everything that is not a judgement

A model pass costs money and minutes; a bash job costs seconds. Only one thing on
a PR needs judgement — a review round nobody has closed, where each finding is
verified against the code. Enabling auto-merge on a green PR whose round is
already closed is not a judgement: the decision was made and recorded, and
starting a model to agree with it pays for a second copy of an answer already on
the PR.

Answer the cheap questions in bash, and start a model for the one that is left.

## The pass runs under a grant that ships with the kit

Nothing on a runner is interactive, so a permission the pass does not hold is not
a prompt — it is a denial at the moment it acts. `/kit:review-copilot` spends its
model turns first and hits the wall last, which reads as a pass that ran, agreed
with itself, and changed nothing.

`scripts/tending-settings.json` is that grant, and a consuming project's workflow
merges its own gate commands over it. The split is what makes it reviewable: this
file says what a tending pass may do in any repo, the project's file adds the test
and lint commands it runs before pushing, and neither can quietly become the
other. Deny beats allow in the merged result, so a project can widen the grant and
cannot unlock what this one refuses.

The grant is easy to mistake for laptop leftovers, because it was written when a
runner script consumed it and no doc named it. It is not: the workflow reads it by
path out of the plugin checkout, from a repo that cannot be seen from here. Deleting
it fails the consuming project's workflow at `jq`, before the pass starts, and the
error names a file that exists in no repo you are looking at.

`gh pr edit` is allowed rather than denied, because the triage marker and the
`kit-hold` write above are both labels on the PR. That is the one act in the grant
that widens over time — every new label this kit writes needs it — so it is the
line to check when a pass reports a decision it could not record.

## A plugin is not installed by copying it

Copying a plugin's files into the workspace registers no commands. A pass whose
command does not resolve runs zero turns, exits in milliseconds, and reports
success — a false green is the failure this setup is least able to see. Assert on
the turn count.

Point `plugin_marketplaces` at the checkout already in the workspace, so the
plugin and the hooks that reference it are one commit.
