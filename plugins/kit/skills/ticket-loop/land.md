# Phase 7 · `land` — Stay with the PR until it merges

`hand-off` armed auto-merge and ended. GitHub merges the PR once CI is green.
But passes run in parallel off one base. If a peer merges in the minutes
between this PR's ship gate and its own merge, this PR can turn conflicting.
GitHub tells nobody about that, `pull_request` CI does not start, and the armed
PR never merges. This phase stays with the PR until it has merged, within a
bounded wait. It carries the PR through each conflict it meets, up to a cap.

**It runs only where `hand-off` armed auto-merge.** A PR held, or left for a
person because the project or the repository has auto-merge off, ends at
`hand-off`, and the orchestrator does not launch this phase for it.

**It reaches the PR:** `hand-off`'s hand-back names it. Resumed with no
hand-back, read it with `gh pr list --head <branch> --state all --json number`.

**The round is closed, and nothing here reopens it.** This phase launches no
review, no shape pass and no freeze check. Those ran in `hand-off`, before it
armed, against the commits the round decided. Base commits brought in here
come after them, so nothing in the round judges a base commit as the PR's
change. GitHub's own reviews diff from the merge base, which leaves the
merged-in base commits out.

**Nothing here arms, re-arms or disarms the PR.** `hand-off`'s rule holds for
the rest of the pass. An operator's disable stands, and this phase ends on it
rather than working around it (#196).

**Count resolutions from the inputs.** A relaunch after a gate finds the count
so far among its inputs. A resumed run with none starts at zero.

## 1 · Wait

```
${CLAUDE_PLUGIN_ROOT}/scripts/await-merge.sh <pr-number>
```

It blocks until the PR has merged, has closed, has turned conflicting, has had
auto-merge turned off, or its ceiling has passed. Its last lines name the
`outcome:` and the PR's `merge state:`. It never writes to the PR. Its header
says why a disable is read before a conflict.

## 2 · Act on the outcome

- **`merged`** — go to step 3.
- **`closed`** — someone closed it. Go to step 3. Reopening it is not this
  pass's decision.
- **`auto-merge off`** — the operator's disable stands. Integrate nothing,
  re-arm nothing, and go to step 3. GitHub may disarm a PR that turns
  conflicting, but the pass cannot tell that from a person's disable. Read
  either way, the PR is left for a person, and that is the safe reading.
- **`timeout`** — the PR is still open and armed but did not merge within the
  wait. Go to step 3. A slow CI is not a stall, and the pass does not extend
  its own wait.
- **`conflicting`** — step 2a.

### 2a · A conflict

**Three resolutions is the cap.** If this pass has already run three, the
base keeps moving faster than this PR can land. Stop and go to step 3, saying
so. Unattended, first `kit:park` on it, naming the PR and its merge state, in
the bin **waiting on the world**. A stalled PR nobody parks is the silent stall
this phase exists to end.

**Attended, ask before the base comes in.** Hand back a `gate`:

- `question:` PR #<N> turned conflicting with `<base>` after it was armed. A
  peer's merge moved the base. Show its merge state and the resolutions
  run so far.
- `options:` bring the base in now through `/kit:resolve-conflict`, where you
  choose wherever the two sides disagree about behaviour / leave it
  conflicting, and the pass ends saying so.
- `conversation: kit:resolve-conflict <N>`.

Told it ran, add one to the count and go back to step 1. Told to leave it, go
to step 3.

**Unattended, invoke `kit:resolve-conflict` via the Skill tool** with
`<pr-number> unattended`. It brings the base in by a merge commit, never a
rebase, and pushes without force. It resolves mechanical conflicts itself, and
parks with nothing pushed where the two sides disagree about behaviour. It
runs the ship gate on the pushed head, and arms nothing. Then:

- **It pushed a resolution** — add one to the count and go back to step 1.
  The PR merges once CI passes on the resolution, and the ship gate passes
  where the project declares one.
- **It found nothing to resolve** — GitHub had not recomputed, or someone
  resolved it first. Add one to the count all the same, and go back to step 1.
  A PR that GitHub keeps reporting as conflicting, with nothing to resolve,
  would otherwise loop here without end.
- **It parked** — it already parked through `kit:park`. Hand back `parked`
  with its bin and comment. Do not park again.

**A test failure after a clean merge is not this ticket's to repair.** It means
two tickets that should have had a blocking edge did not.
`/kit:resolve-conflict` parks on it, and this phase carries the park.

## 3 · Report the PR as you find it

Read the PR once:

```
gh pr view <pr-number> --json state,mergeStateStatus,autoMergeRequest,statusCheckRollup
```

Write the pass's closing line from that read, not from the outcome alone. It
replaces `hand-off`'s line, which said the PR was armed:

> "PR #<N> merged<, after <k> resolutions of a conflict with the base>."

> "PR #<N> was closed without merging."

> "PR #<N> is open, but auto-merge reads off. This pass armed it and did not
> re-arm it, so nothing here will merge the PR. Merge state: <state>."

> "PR #<N> is still unmerged after the wait ran out. Auto-merge reads on, and
> its merge state is <state>.< Any failing check the rollup named.>"

> "PR #<N> is conflicting with its base and was left for you. `/kit:resolve-conflict
> <N>` carries it. Merge state: <state>."

> "PR #<N> turned conflicting again after three resolutions, so this pass
> stopped. Merge state: <state>."

**Never report a conflicting PR as handed off,** and never as ready to merge. A
conflicting PR's line says it is conflicting.

## Hand back

`done`, with the closing line above, the outcome, and the resolutions run.
Attended, a `gate` as step 2a says.
