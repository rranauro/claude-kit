# Phase 6 · `hand-off` — Close the review round, then leave the PR to CI

The PR is open as a draft. Both automated reviews are addressed here, in the
worktree that already holds the plan and the implementing context, so the PR
leaves draft already reviewed, and CI carries it to merge from there.

**Do not release the lease yet.** This phase writes fixes in the worktree; a
sweep reclaiming it mid-write is exactly what the lease prevents. The unlock is
the last step below.

**1 · Wait for the reviews that run.** Look for a `## Review sources`
section in the project's rules:

```markdown
## Review sources
- copilot
```

It decides Copilot alone. Pass what it lists, comma-joined; absent, pass
nothing and Copilot is expected. The Claude review is expected exactly when the PR carries the stamp
`/kit:new-pull-request` left as it started one, and the script reads that
itself.

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/await-reviews.sh <pr-number> [--sources <listed>]
```

It waits for CI to complete, requests the Copilot review, then blocks until
every expected source — that review, the `<!-- claude-pr-review -->` marker —
has landed or its ceiling expires. The ordering is the platform's, not a
preference — the script's header says why, and it is not reproducible by hand.

Its last two lines name any expected source that did not arrive (`missing:`)
and any that never ran (`not run:`) — Copilot undeclared, or a Claude review
nobody started. **Carry on with what landed, and
say which was missing and which was not run** wherever this phase reports. A
silent partial collation is worse than a slow one, and a timed-out source is not
an escalation.

**When the wait returns, check `<worktree>` is still on disk, and stop if it is
not.** This is the one step with real time on both sides of it, so it is where a
sweep elsewhere can have reclaimed the checkout — and every step below writes in
it. A pass that carries on regardless fixes nothing, signs off nothing, and
leaves the PR in draft with no record of why. Attended, say the worktree is gone
and stop. Unattended, `kit:park` on it, naming the PR number so the round can be
resumed: the bin is **waiting on the world**, since nothing about the ticket
changed and what has to happen is a later pass rebuilding the checkout. Either
way the lease went with the directory, so there is nothing to unlock.

Pass `--no-request` where the project still has automatic Copilot review
enabled; asking as well yields two reviews, the second landing after this round
has closed.

**2 · Collate and address them.** Launch the `kit:review-rounder` subagent
through the **Agent tool** with the PR number, `<worktree>` and this pass's
mode, passing no model, and **wait for it to return**. It runs the round in its
own turn on its own model, so nothing it pins reaches the steps below, and it
ends at the close of the round by its own definition — readiness and arming
stay this phase's, after the shape, the freeze and the ship gate. The round
triages every source and pushes what it fixes; that push is its own and this
phase is built around it, not against it.

Its hand-back is all that reaches this phase of the round. Act on it:

- **A park in the round** — `park:` names a bin and comment. The PR stays in
  draft: skip to step 6, then hand back `parked` with the round's bin and
  comment, and park nothing again.
- **A hold the round meant to write and could not** — `hold: meant but not
  written` — the PR stays in draft. Skip to step 6 and say the hold is not in
  place. Step 5 reads the label, and a missing label would release and arm a PR
  the round decided a person must answer first.
- **No hand-back, or none in its form** — the round's outcome is unknown, so
  the PR stays in draft: skip to step 6 and say the round did not report.
  Attended, say so and stop; unattended, `kit:park` on it, bin **waiting on the
  world**, naming the PR.
- **Otherwise** — carry `head:` to step 3, and `missing:`, `not run:` and the
  round's left-for-the-person and filed lines to wherever this phase reports. A
  written hold needs nothing carried: step 5 reads it from the `kit-hold` label.

**3 · Judge what the round added, then post the shape.** `simplify` judged
everything up to the SHA it handed back, and its comment is in the file it named.
Compare the branch's head now with that
SHA:

- **Unchanged** — nothing landed since, so there is no second pass.
- **Moved** — launch the `kit:shape-reviewer` subagent through the **Agent
  tool** with two refs, the recorded SHA and the new head SHA, and **wait for it
  to return** — the Agent tool returns when the work is launched, so reading its
  answer early takes the failed branch below and arms a PR the review would have
  held. Nothing brings the base in before the round closes
  (`kit:ticket-phase`), which keeps the recorded SHA an ancestor of the head,
  so its three-dot diff is exactly the commits no shape pass has seen.
- **No carried comment or SHA** — none reached this phase's launch: a pass
  resumed after `simplify` ran in an earlier session. Launch the subagent with the PR number instead and use its
  comment alone, since nothing records where the earlier pass stopped.

**Where the head moved and the carried comment would hold the PR** — it carries
a finding `kit:shape-review` says holds — launch the subagent with the PR number
instead of the two SHAs, and use its comment alone. The carried comment judged
an older head, and a fix in the round may have settled that finding or moved
the callers its strong candidate was counted from. A hold has to rest on the
head that will merge, as the vote at PR open would read it.

**Post them as one comment**: the `<!-- kit-shape-review -->` marker line, then
each section kept without its own marker — the carried comment's, then this
pass's — each keeping its heading and count line. A section carrying nothing
but its heading, count line and inventory is dropped; the marker stays whichever
section is left. One comment, because `kit:review-round` Step 2,
`kit:reshape` and `kit:improve-codebase-architecture` each read only the latest
marked comment as the review, and a second post would hide the first one's
contested findings from all three. The branches below read the comment posted —
a contested finding in either section is a contested finding.

It decides here because the round's fixes are pushed, so it judges the head that
will merge (it pushes nothing itself), and auto-merge is not yet armed, so a hold
cannot lose a race with a green CI.

- **`**No shape findings.**`** — post nothing and carry on to the derived-plan hold below. Where it
  carries any other line `kit:shape-review` §5 places under that one —
  `**Not judged:**`, a column question — post it with `gh pr comment`, no
  label: it is the only record that changed code went unreviewed, or that a
  column was questioned.
- **A pass returned no marked comment** — it failed. Say so wherever this phase
  reports, and read the other pass's comment alone, or carry on as if clean
  where there is none: a hold with no review to give its reason is worse than
  leaving the shape unjudged.
- **Findings, attended** — show them, saying which are contested, and ask
  whether to post the review and hold the PR, or post it and let it merge
  unheld, or post it, hold it, and reshape now. Never hold without saying so,
  and hold as *Holding the PR* below says, with the review as its comment.
  Say which an unattended run would do, by the two unattended cases below. The
  second answer posts it and adds `kit-shape-lead`, as *Findings, unattended,
  otherwise* does. The third is the first followed by
  `kit:reshape <pr-number>`, before step 4 — it pushes, and step 4 has to attest
  the head it leaves. Post and hold, then hand back a `gate` naming it as its
  conversation; told it ran, go on at step 4. A relaunch told so finds the
  posted comment and the hold already in place, and posts neither again.
- **Findings, unattended, holding** — where `kit:shape-review` says the
  comment holds the PR, hold as *Holding the PR* below says, with the review as
  its comment, then label it `kit-shape-lead` as the case below does. A
  contested finding's alternatives are a lead whether or not they hold the PR,
  and `kit:improve-codebase-architecture` decides whether any is worth
  pursuing. `kit:visual-review`'s shape vote
  reads the same rule, so the pass here and the one at PR open reach the same
  hold decision on the same head.
- **Findings, unattended, otherwise** — they do not hold the PR, for the reason
  `kit:shape-review` gives. Post the review, label it `kit-shape-lead`, and let it
  merge:

  ```
  gh pr comment <pr-number> --body-file <the comment>
  gh pr edit <pr-number> --add-label kit-shape-lead   # only if the comment posted
  ```

  The posted review and `kit-shape-lead` are the whole record:
  `kit:improve-codebase-architecture` takes each finding from the labelled PR
  as a lead and re-checks it against the code.
  A failed write follows `docs/labels.md`: report it and carry on to the derived-plan hold below,
  since nothing here was a hold.

**Then hold it if its plan was derived and its frozen tests or its kind need a
look.** The plan `prepare` resolved opens with `/kit:design`'s
`Designed unattended` line — or nothing below applies. It is the plan's line
that decides, not whether this run designed it: a firing that resumes a stored
derived plan owes the same hold.

**Check the freeze first, where `freeze` left its state** (step 5). Take its
base, file list and criteria from the file, never from this session — a long
run is compacted, and the file is what survives it. No file, no check: go
straight to the reasons below. Where the files are **already left**, as `freeze`
*Leaving with the merge* step 1 defines it, they left after passing this check:
it reads as passed. Otherwise, against the head as it stands now, after the
round's push and any reshape:

- **The base is still an ancestor** — `git -C <worktree> merge-base
  --is-ancestor <base> HEAD`. Rewritten history makes the other two checks
  meaningless, so a failure here skips them. **An empty file list skips them
  too** — every criterion came back already green — since a diff with no
  paths compares the whole tree, and the run has nothing to name.
- **No frozen file changed since it** — `git -C <worktree> diff --name-only
  <base> HEAD -- <files>` prints nothing. A deleted or renamed file is changed.
- **Every frozen file ran, and is green** — one by-path run of the files, read
  per file: every example executed, none skipped or pending, at least one per
  file, nothing errored outside an example, and — change and keep alike —
  every example passing. These are `freeze` step 3's run checks, not its
  untracked-file check: the files are committed now. A pending or skipped
  example is a file not run. The diff cannot see a test switched off from
  outside its file — an exclusion filter, a runner option, CI config — and the
  run can.

Two reasons then hold it, each on its own:

- **Its frozen tests failed that check.** Nothing is reverted: that would push
  red tests onto a head the round already pushed. Attended, this one is not
  asked — show its line and skip to step 6, so the PR stays in draft.
- **Its kind.** The issue carries no label the project spells for `bug`,
  `enhancement`, `improve-codebase` or `technical-debt`, so nobody has looked
  at a result whose acceptance is someone looking. Take the labels from the
  issue once. **Frozen tests that passed the check are
  that look, done mechanically**: where every criterion in the freeze state
  names a file, this reason does not apply. Where any names none — one
  recorded *already green* — it applies, and its line names each such
  criterion. **Nor does it apply to a slice whose set has a walkthrough
  ticket** — not held unattended, not asked attended. Only where the reason
  otherwise applies, ask once, both labels in the project's spelling, empty for
  one it has none of: `${CLAUDE_PLUGIN_ROOT}/agent-scripts/walkthrough-ticket.sh <issue> --kind
  <user-experience> --human <ready-for-human>`. A number is that ticket, which
  takes the look over the composed feature once every slice merges. Where the
  lookup fails, this reason applies and the report says the lookup failed.

Attended, ask about the kind, as the shape hold is asked.
Unattended, hold it. Either way the comment is the line for each reason that
applies, in one comment, in this order — one of the two frozen-test lines at
most:

```
Held: the frozen acceptance tests did not pass the hand-off check — <file> (changed | not run | failing), ….
Held: the frozen acceptance tests did not pass the hand-off check — the freeze base is no longer an ancestor of the head.
Held: the plan was designed unattended and this ticket's kind (<kind, or none>) needs someone to look at the result before it merges.< C2, C3: no frozen test.>
```

The kind line's trailing clause is dropped when every criterion names a file.

Where a shape hold already applied `kit-hold`, post the comment and skip the
label write.

**Holding the PR** — record first:

```
gh pr comment <pr-number> --body-file <the comment>
gh pr edit <pr-number> --add-label kit-hold     # only if the comment posted
```

`docs/labels.md` is the rule. A held PR still runs steps 4
and 5, and step 5's `## Hold check` decides whether it is armed. **A project
with no `kit-hold` label** gets the comment alone, and the hold is still this
pass's decision: carry it to step 5, which leaves the PR unarmed.

If either write fails, the PR **stays in draft** — skip to step 6, report which
write failed, and say this pass's hold is not in place — a `kit-hold`
transcribed from triage is still there if it was. A draft cannot merge, and it
is the one hold left when the label is not there to carry it.

**Then let the frozen files leave, where the project says they do.** Look for a
`## Frozen tests` section in the project's rules:

```markdown
## Frozen tests
- leave
```

`leave` says the frozen files prove the ticket at hand-off and never reach the
base branch. Where it is set and the check above passed, follow `freeze`
*Leaving with the merge* now, before step 4, which has to attest the head it
leaves. Where the check failed, the files stay. Absent, or any other value, the
files merge with the PR.

**4 · Run the project's ship gate, if it declares one.** Look for a `## Ship
gate` section in the project's rules:

```markdown
## Ship gate
- run: `bin/ci`
```

Absent, skip to step 5. Present, run that command once, from `<worktree>`, after
step 2's push and any removal of the frozen files — a gate that posts a status
attests the SHA it ran on, so a run before the round's last push signs off a
head the PR no longer has. Do not commit or push between this run and step 5
for the same reason.

**Non-zero keeps the PR in draft.** Skip step 5 and go to step 6. Attended, surface the failing output and stop.
Unattended, park on the failing step; a denied permission is a failure too, and
names the grant the operator's project settings lack.

**5 · Mark it ready, then arm auto-merge once the transition's run has
registered.**

**Decide first whether this PR is armed at all.** Look for an `## Auto-merge`
section in the project's rules:

```markdown
## Auto-merge
- off
```

or `- method: merge` (`squash`, `merge` or `rebase`). `off` says the kit never
arms auto-merge here: the PR gets `gh pr ready <pr-number>` alone, held or not,
and is left for a person to merge. `method:` is the flag every `gh pr merge
--auto` below runs with. Absent, the method is the one the project's rules state
in their own words (`kit:project-rules`), else `squash`.

**Unless the section says `off`, ask the repository once:** `gh api
repos/{owner}/{repo} --jq .allow_auto_merge`. `false` is the same outcome as
`off` — ready alone, left for a person, reported with step 6's line rather than
as a failure. A token that cannot see the setting gets nothing back: arm as
below, and treat a refusal saying auto-merge is not allowed the same way.

**Then decide whether a held PR is armed.** **A project with no `kit-hold`
label** skips `## Hold check` and both label reads below, since none of them has
a label to see: step 3's decision alone says whether the PR is held, and a held
one gets `gh pr ready <pr-number>` alone. Otherwise, look for a `## Hold check`
section in the project's rules:

```markdown
## Hold check
- required
```

`required` says the project runs a required check that fails while `kit-hold` is
on the PR, so a held PR cannot merge however auto-merge is set. Run this step
as written whoever set the hold — step 3 or triage — and removing the label is
then the whole release; withholding auto-merge would only leave a released PR
green and unmerged until someone arms it by hand.

Absent, or any other value, read the PR's labels (`gh pr view <pr-number> --json
labels`) — not step 3's outcome, since a hold transcribed from triage is on it
too. A held PR gets `gh pr ready <pr-number>` alone: no
auto-merge, and so no snapshot and no poll, which exist only to time the arming.
Only the label stands between it and the merge, so arming there merges it on
green. For the same reason, read the labels once more just before `gh pr merge`,
and leave the PR unarmed if `kit-hold` has appeared since: a person can add it
during the poll.

```
sha=$(gh pr view <pr-number> --json headRefOid -q .headRefOid)
gh api repos/{owner}/{repo}/commits/$sha/check-runs --jq '.check_runs[].id'
gh pr ready <pr-number>
# poll that same call until an id appears the first one did not report, to 120s
gh pr merge <pr-number> --auto --<method>
```

**Arming before the run registers merges the PR against the draft's checks.**
Marking ready leaves a context already green on the head SHA green, so where a
project reports the same required contexts for a draft that it does for a ready
PR — the common shape, since skipping the expensive steps on a draft leaves the
context's *name* intact — auto-merge evaluates as satisfied the moment it is
armed, and GitHub merges in the seconds before the `ready_for_review` run creates
its first check run.

**The wait is for the run to register, never for it to finish.** One queued check
run is enough to leave the required contexts unsatisfied, and auto-merge holds
the PR from there — so this costs the seconds GitHub takes to schedule a run,
not a CI round.

**The snapshot is what makes the poll unambiguous.** The review round pushed
its fixes at step 2 and started a run of its own, so a poll asking merely whether
anything is pending can be answered by that run and arm against one the
transition never triggered.

**Arm anyway when 120s passes with no new id**, and say so wherever this phase
reports. A project that reports nothing on the transition is describing its own
CI rather than failing here.

**Skip the snapshot and the poll where the project declares that drafts run the
full checks.** Look for a `## Draft checks` section in the project's
rules:

```markdown
## Draft checks
- full
```

`full` says every required check a draft passes is the same check a ready PR
would run, so the head's green is already the verdict and there is no
transition run to wait for. Mark ready and arm in the same breath. Absent, or
any other value, poll as above: the wait is cheap, and arming early on a project
that skips steps on drafts merges a PR its full CI never saw.

**Arming is this phase's last act on the PR, in both modes.** Step 6 releases the
lease and reports, and nothing between here and the end of the phase writes to the
PR again — no second `gh pr merge`, no `gh pr edit`, no comment, no push. The
operator owns the PR from this line onward.

**So a disable stands.** An operator who runs `gh pr merge <N> --disable-auto`
while this pass is still running has made the decision that holds, and it holds
because nothing here re-arms rather than because something here recognises it.
The pass runs `gh` as the operator, so the PR's timeline cannot attribute the
disable to anyone — which means a pass finding auto-merge off can never tell its
own branch update from a person's deliberate hold, and must not guess. Treating
one as the other is how a pass merges a PR over the hold an operator had just
placed on it.

**And a check that goes red after arming is not this pass's to repair.** Step 4's
gate ran before the PR left draft; a failure after that is a red PR, which is
visible to the operator without anything here acting on it.

**6 · Stop the pass's server, release the lease, then report the PR as you find
it.** Unattended, where the project declares a worktree server, run
`kit:worktree-conventions` *A pass's own server*'s `stop` call first. Then `git
worktree unlock <worktree>`. The phase is over, so the worktree is an ordinary
sweep candidate again and the next `/kit:ship-ticket` reclaims it once the PR
merges.

**Then read the PR once.** Having armed auto-merge is not evidence that it is on:

```
gh pr view <pr-number> --json state,autoMergeRequest,statusCheckRollup
```

**Report both as found wherever this phase reports** — the auto-merge state, and
any failing check the rollup names — attended in the line below, unattended in
the report `/kit:ship-ticket` Step 3 writes. Where auto-merge comes back off
after step 5 armed it — and the PR is not already merged, which also reads as
off when the checks were green at arming — say so and say the pass did not re-arm: that line is the
only record an operator has that their disable survived the rest of the pass,
and a pass asserting "auto-merge on" from its own arming reports a state the PR
may not be in.

Attended, hand back the line for the person:

> "PR #<N> is open, reviewed, and ready, and auto-merge reads on — <the
> transition's run registered, so the merge waits on it | nothing new registered
> within 120s, so the merge waits on the checks already on the commit | the
> project declares draft checks full, so it armed without waiting>. <Any
> failing check the rollup named.> <Which expected review source, if any, did
> not arrive, and which did not run.>"

or, where it reads off:

> "PR #<N> is open, reviewed, and ready, but auto-merge reads off — this pass
> armed it and did not re-arm it, so nothing here will merge the PR. <Any failing
> check the rollup named.> <Which expected review source, if any, did not
> arrive, and which did not run.>"

or, where step 5 did not arm it:

> "PR #<N> is open, reviewed, and ready, and left for a person to merge — <the
> project declares auto-merge off | the repository does not allow auto-merge>.
> <Any failing check the rollup named.> <Which expected review source, if any,
> did not arrive, and which did not run.>"

or, when it carries `kit-hold`:

> "PR #<N> is open, reviewed, ready and held (`kit-hold`) — <the shape review
> posted on it is the reason, and `/kit:reshape <N>` offers an in-flight reshape
> on this branch, or a ticket blocked on it | the freeze or kind comment posted
> on it is the reason | the review round left a question for you, at the top of the
> body | triage set it>. <Auto-merge reads on, and the project's hold
> check keeps it from merging until the label comes off | auto-merge is not
> armed, since the project declares no hold check, so it merges only by hand
> once the label comes off>. <Any failing check the rollup named.>"

Where a held PR takes the reads-off line or the left-for-a-person line, use
that line with the hold's reason added.

Unattended, hand back the same line. Drop the `/kit:reshape` clause where the third answer already ran it.

## Hand back

`done`, with the PR number, `armed: yes` or `armed: no` — whether step 5 ran
`gh pr merge --auto`, which decides whether `land` runs — the closing line
above, and any expected review source that did not arrive and any that did
not run.

