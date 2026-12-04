---
model: opus
description: Bring a pull request's base into its branch by a merge commit, resolve the conflict, push, and run the ship gate on the pushed head. Use when `kit:ticket-loop` `land` hands off an armed PR that turned conflicting after its review round closed.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

Unstick a pull request that has stalled on a merge conflict: bring the base into
its branch, resolve the conflict, check what the conflict touched, push, and run
the project's ship gate once, on the pushed resolution.

**Arguments:** `$ARGUMENTS` — a PR number or URL, required, then optionally
`unattended`.

Run it from the main checkout.

**Only after the PR's review round has closed.** A pass may not bring the base
in before then (`kit:ticket-phase`'s constraint): the round would judge the
base's commits as the PR's. Two callers run it after the round. One is a person
carrying a stalled PR, and their invoking it is the authorization. The other is
`kit:ticket-loop` `land`, for a PR its own pass armed that has since turned
conflicting.

**Unattended, nobody answers.** Where a step below says to ask, the step says
what an unattended run does instead. Where it says to stop, unattended parks
through `kit:park`, naming the PR, in the bin the step gives — **waiting on an
answer** where none is given. An unattended run never pushes past a question.
It pushes a resolution only when every conflict was mechanical and the check
before the push passed or could not run. It never arms a PR.

**Check cheaply before the push, and gate once after it.** A gate run before the
push tests a head the PR doesn't have yet, so its status can never count
(`docs/commands.md` *A ship gate is opt-in*). The check before the push is
there to catch a resolution that breaks the code it touched.

---

## Step 1 · `locate` — A checkout of the PR's branch

`gh pr view <n> --json state,isCrossRepository,headRefName,baseRefName,closingIssuesReferences`.
If it isn't open, say so and stop. Unattended too, that is a report and not a
park. **If `isCrossRepository` is true, stop too.**
The head lives in a fork, so fetching and pushing `headRefName` on `origin` would
reach a different branch, or none. The fork's owner resolves it.

`<base>` is the PR's `baseRefName`. The PR already names the branch it merges
into, and that wins over `kit:project-rules` *The base branch*.

`git fetch origin <headRefName> <base>` once, then find the worktree on
`headRefName` with `git worktree list --porcelain`. If there is none, create one
as `kit:worktree-conventions` *A review worktree* does from its create step on,
on `headRefName` itself rather than a `pr-<n>-review` branch — so without the
base check, whose offered rebase is the operation Step 2 rules out. Hold the absolute path as
`<worktree>`. Every Read/Edit/Write from here targets it, and the tool cwd
stays at the main checkout.

**Take the lease before touching anything**, in the shape `kit:start-ticket`
`create-worktree` writes. Key it on the issue the PR closes, or on the PR number
where it closes none. Once the merge commit exists the worktree is clean again,
and a sweep running elsewhere would otherwise reclaim it between the push and
the gate. **A lock refused because the worktree is already locked** belongs to
another pass or to someone's hand. Leave it alone, say who holds it, and stop:
another owner is working there. Unattended, park in **waiting on the world**. Let `git worktree lock` itself answer. This
command holds the lease only once its lock succeeds, and it releases with `git
worktree unlock <worktree>` only a lease it holds, however the command ends.

**A worktree with uncommitted changes stops here.** Say what is dirty and let the
person deal with it. A merge started over someone's work in progress mixes the
two.

**Then make it current.** If the local branch is behind `origin/<headRefName>`,
fast-forward it. If the two have diverged, ask before doing anything.
Unattended, park. A
resolution merged onto a stale local tip pushes as a rejected non-fast-forward,
or worse, a forced one.

## Step 2 · `merge` — Bring the base in, and resolve

`git -C <worktree> merge --no-commit --no-ff origin/<base>` — a merge, never a
rebase. A rebase rewrites the commits the PR's review round was decided against
and needs a forced push. A merge commit adds one commit on top, and a squash
merge folds it away. `--no-commit --no-ff` keeps a merge that turns out clean
from advancing the branch before this command has decided anything.

**A merge with no conflicts means there was nothing to resolve.** GitHub had not
recomputed, or someone resolved it already. Say so and stop. If `MERGE_HEAD`
exists, `git -C <worktree> merge --abort` first. An already-up-to-date result
started no merge and needs none. A PR that is merely behind is GitHub's to
update. Unattended, this stop is not a park. Report that there was nothing to
resolve, and the caller waits again.

Record the conflicted paths before touching anything:
`git -C <worktree> diff --name-only --diff-filter=U`. Step 3 checks exactly these.

Resolve each one. Where a resolution is mechanical, such as both sides adding
neighbouring lines or a rename on one side, resolve it and say how. **Where the
two sides disagree about behavior, show the person both and ask.** Choosing
between two intents is the decision this command exists to put in front of
someone.

**Unattended, a disagreement about behavior parks, and pushes nothing.** Run
`git -C <worktree> merge --abort`, then park naming the PR and the conflicted
paths, and saying which of them the sides disagree on and how. The mechanical
ones are not resolved for a person to inherit. The abort leaves the branch as
the PR has it.

## Step 3 · `check` — What the conflict touched, before the push

Take the project's gates as `/kit:commit` Step 3 identifies them, and run them as
its Step 4 does, on **the conflicted paths from Step 2 only**, not the branch's
whole diff against the base. Named files and examples only, never a directory
and never the whole suite, whether or not the project declares a ship gate.

**That overrides `/kit:commit`'s whole-app fallback here.** A gate that only runs
whole, such as a wrapper like `bin/ci` or a tool that takes no file list, is not
run. Ask the person for a targeted alternative. If there is none, say that
nothing checked the resolution before the push and let them decide whether to
push it. Unattended, do not ask. Push it, and let the merge commit say that
nothing checked it before the push. The ship gate after the push is then the
check, and a required status keeps a failing head from merging.

**A failure is a broken resolution.** Attended, fix it and run again. A failure
that won't clear after a genuine attempt is the person's to decide, so surface
it and stop before anything is pushed: `git -C <worktree> merge --abort` is
theirs to run if they want to start over.

**Unattended, fix nothing: abort the merge on the first failure, then park.**
The round has closed, so a repair here would be a behaviour change no review
saw. The check fails on a merge whose conflicts were all mechanical, so the two
tickets' changes break each other. That is a missing blocking edge, never a fix
for this command to make. Name it so in the park.

Then conclude the merge: `git -C <worktree> commit --no-edit`, adding a line on
each resolution that was not mechanical. Not `/kit:commit`, since it splits by
concern and a merge commit is one commit.

## Step 4 · `push` — Put the resolution on the PR

`git -C <worktree> push origin HEAD:<headRefName>`. Never `--force`. A rejection
means the remote moved since Step 1, so go back to Step 1's *make it current*
rather than overriding it.

Then read the PR once: `gh pr view <n> --json isDraft,autoMergeRequest,labels`.
Step 5 decides from this read.

## Step 5 · `arm` — Leave the PR armed for the gate to release

Settle auto-merge **before** the gate runs. GitHub keeps auto-merge on across a
push from someone with write access, so a PR armed at hand-off is still armed.

- **Armed** → leave it.
- **Not armed** → decide whether it may be armed, as `kit:ticket-loop` `hand-off`
  step 5 decides it for an open PR (`## Auto-merge`, the repository setting, a
  hold and `## Hold check`, and the method), leaving out its draft transition,
  snapshot and poll. If it may not be armed, leave it and say why. If it may,
  **ask before arming**. An operator's disable stands, and nothing on the PR says
  whether this one was deliberate. A draft stays unarmed. Marking it ready is
  the person's call. **Unattended, never arm it**. Leave it, and say it reads
  off.

## Step 6 · `gate` — Run the ship gate once, on the pushed head

Run the project's `## Ship gate` as `kit:ticket-loop` `hand-off` step 4 runs it:
once, from `<worktree>`, with nothing committed or pushed after it. **Absent →
skip this step.** CI is the gate.

**First confirm the head, read fresh.** `git -C <worktree> rev-parse HEAD`
must equal `gh pr view <n> --json headRefOid` read immediately before the gate.
Step 5 can wait on a person's answer, and a push during that wait is what this
catches. If they differ, someone pushed in between, and a gate run now would
attest the wrong commit. Say so and stop. Unattended, park in **waiting on the
world**.

- **Zero** → the status is posted, and an armed PR merges on it.
- **Non-zero** → show the person the failing output and leave auto-merge as
  Step 5 left it. The required status keeps the PR unmerged. A fix is an
  ordinary commit through `/kit:commit`, checked on the paths the fix changed.
  Then continue from Step 4, which gives one more gate run. **Unattended, park
  on the failing output and repair nothing.** The resolution was pushed and
  stays, and the failing status keeps the PR from merging. A gate that fails
  after the conflicts were all resolved mechanically is a missing blocking edge
  between this ticket and the peer's, so name it so in the park.

## Step 7 · `report` — Say what happened

Release the lease, then read the PR once, as `kit:ticket-loop` `hand-off` step 6
reads it, and report what you find, not what you did:

> "PR #<N>: resolved <k> conflicted files (<which were decided by you>), checked
> <what ran>, and pushed <short SHA>. <Ship gate passed | Ship gate failed — the
> output is above, and the PR stays unmerged | No ship gate, so CI decides>.
> Auto-merge <reads on | reads off — <why>>. <Any failing check the rollup names.>"

Unattended, hand that line back to the caller, or the park's bin and comment
where the command parked. Name the outcome as one of: pushed a resolution,
nothing to resolve, or parked.

Leave the worktree in place. Once the PR merges, the next `/kit:ship-ticket` or
`/kit:worktree-gc` reclaims it.
