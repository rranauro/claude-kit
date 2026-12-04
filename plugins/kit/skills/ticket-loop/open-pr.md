# Phase 5 · `open-pr` — Push and open the PR

**The gate is the push.** Attended, ask:

> "Ready to push and open the PR, or do you want to boot the worktree and
> exercise the change in-app first?"

If they want to test first, offer `/kit:walkthrough <issue>`, which derives a
checklist from the AC and the diff and keeps its position on disk — the `gate`
names it as its conversation. When it has run, ask again. If they would
rather drive unaided, pause. If they approve, continue.

**Unattended there is no push gate**, because the question is already answered —
at triage, as `kit-hold`, which `/kit:new-pull-request` transcribes onto the PR,
or by the plan and the kind, which `hand-off` step 3 reads. A held PR gets its
reviews and waits for the walkthrough; an unheld one was decided not to need one.

Invoke `kit:new-pull-request` via the Skill tool with `draft`, adding `unattended`
when this pass is, and give it any `/simplify` suggestion `simplify` handed back
unapplied, for the body to note. The `draft` token is what makes `hand-off` possible: a draft
PR still runs CI and still gets both reviews, but cannot merge out from under the
round this pass is about to close. `unattended` is what lets the body be written
without stopping for a question nobody is there to answer.

**If the plan was written by this run, the PR body says so in its Gist.**
`kit:visual-pr` writes that line when the issue's `plan` comment opens with
`/kit:design`'s unattended line; confirm it is there. The reviewer is the first
human to see that reasoning, and a review that does not know it is reviewing a
derived design reviews only the diff.

**Verify the body names the issue with `Closes` or `Part of`.**
`/kit:new-pull-request` writes `Closes #<issue>` when the diff satisfies it; the
closing keyword in the *body* is what closes the ticket, and the title prefix does not count. A missing keyword
strands every ticket whose `kit-blocked-by` marker names this one, because a
blocker reads as cleared only when its issue closes. `gh pr edit <n> --body` to
add `Closes` if it carries neither. Leave a `Part of` in place — a `Closes`
written over it closes an unfinished issue.

**Pin the PR with every store record this pass wrote before it existed** — a
claim parked by `kit:design`'s grilling, say — as `kit:observations` *Pinning
the PR it was written on* says, using the slugs `prepare` handed back. None
written, nothing pinned.

## Hand back

`done`, with the PR number and whether it carries `kit-hold`.
