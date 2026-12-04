---
name: ticket-loop
description: Carry one named ticket from a wired worktree to an open PR — prepare, frozen acceptance tests, TDD, simplify, push — attended with gates you answer, or unattended with each gate replaced by a rule and a park where no rule decides. Use when a command has chosen a ticket and needs it implemented.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

# Ticket Loop

One ticket, from the issue to an open PR. `/kit:ship-ticket` invokes this after
it has decided which ticket; everything downstream of the open PR belongs to the
CI gate the consuming project runs on `workflow_run`.

**This is shared mechanism, not an entry point.** It takes a ticket someone else
selected and it stops at an open PR — strictly less than the command that invokes
it. Its phase ids (`prepare`, `freeze`, `tdd`, `simplify`, `open-pr`, `hand-off`) are the
handle other commands reference when they re-enter partway.

**Arguments:** an issue number, and a mode — `attended` or `unattended`.

## The mode is the whole difference

Attended and unattended run the same six phases in the same order. One
substitution separates them, and it is stated here once rather than in each
phase:

> **A gate is a question when attended. Unattended it is a rule, and where no
> rule decides, a `kit:park`.**

That is why there is one loop rather than two. A gate nobody can answer is a
hang; a gate answered by guessing is worse than either.

**Never infer `unattended`.** A quiet session is not an absent user. The caller
passes it because it knows nobody is watching.

Each phase below states its gate, then the rule that stands in for it. Where a
rule cannot decide, invoke `kit:park` — that skill owns the stopping shape, and
this one does not restate it.

## Mandatory constraints, both modes

- **Do not duplicate constituent skill bodies.** A phase saying "invoke
  `kit:commit`" means the Skill tool, under the name the tool takes — no leading
  slash — and not an inlined copy of its steps, nor a read of the command file.
  `docs/commands.md` says why the file read fails.
- **Worktree-prefixed paths.** Once `prepare` creates the worktree, every
  Read/Edit/Write targets the path `kit:start-ticket` resolved. The tool cwd
  stays at the main checkout.
- **Never merge locally, and never bring the base into the branch at all.** The
  PR merges on GitHub, through the auto-merge `hand-off` arms. Integrating
  the base *into* the branch is a different act and equally not a pass's: `git
  merge`, `git rebase` and `gh pr update-branch` are one operation under three
  names, and a PR that has fallen behind its base is the operator's to carry
  forward — one stalled on a conflict through `/kit:resolve-conflict`. A pass
  that integrates has moved the head its review round was
  decided against.
- **A denied operation stays denied however it is spelled.** The grant denies
  operations rather than commands, so a command the deny list never named that
  produces a denied command's effect is denied too — `gh api` alone can merge a
  branch. This holds in **every permission mode**, and the mode it is written
  for is auto: a session whose launcher never pinned the mode prompts for
  nothing, so a deny entry is the only thing left refusing anything. Do not read
  a command that went through as a command that was allowed. Reaching a denied
  operation is a `kit:park`, never a thing to accomplish another way. A
  refused screenshot capture is the one exception: it does not park, and
  `kit:visual-pr` writes "Not captured" instead.
- **Never run a test directory or the full suite.** Named files and examples
  only. Attended, widening needs an ask; unattended it is not yours to take.
  No phase is exempt: CI is the merge gate, so nothing here runs the suite to
  decide whether a PR may leave draft either. The one carve-out is the
  project's declared ship gate, `hand-off` step 4.
- **Only `freeze` writes or removes a frozen file.** Every other phase treats
  them as read-only — not `tdd`, not a `/simplify` or shape finding, not a fix
  in the review round may edit, move or delete one.
- **Apply the project's own rules.** Invoke `kit:project-rules` once, in
  `prepare`, and take every section a phase below reads from that one read. This
  skill does not restate them.
- **Every label below is in the project's spelling** (`kit:project-rules` *Labels*).
  Where a missing `kit-hold` changes what a step does, the step says so.

---

## Phase 1 · `prepare` — Worktree and plan

Invoke `kit:start-ticket <number>` via the Skill tool, adding `unattended` in that
mode so it leaves the plan cache unlinked. Its mechanical half — the
clean-main check, the worktree off the base branch, the branch name, the gitignored
runtime wiring — asks nothing and runs identically in both modes.

Its `plan-implementation` step is the gate. Attended, answer its questions as written: is the plan
still fresh, its anchor-verification pass when it is not, then the summary and
"proceed or adjust". Do not improvise a plan, do not require a stored plan when
the issue already says what a plan would, and do not read the plan cache directly — a
missing file is not a missing plan; `kit:ticket-artifacts` resolves it.

Unattended, each of those becomes a rule:

| Its gate | Unattended |
|---|---|
| "Is this still fresh?" | Don't ask — it documents how to date the plan (the later of the label's application and the last substantive edit). Derive it. |
| Skip the anchor pass when fresh | Run it **always**. A handful of lookups, cheaper than a wrong implementation. |
| "Present a summary and ask whether to proceed" | The plan is the authorization. Anchors verify and no drift contradicts them → proceed. |
| An anchor moved, or drift contradicts an assumption | **Park.** Its own text calls this a design decision, and it is right. |
| `kit-blocked` present → confirm before coding | Park. The selection step should have filtered it. |
| Criteria or out-of-scope missing → "say which and stop" | **Park**, naming which, in those words — a stop nobody reads records nothing. With no plan, don't stop here at all: `/kit:design` checks the same precondition and parks on it. |
| No plan present → invoke `kit:design` | See below. |

`kit:start-ticket` `placement-check` skips itself when this skill is the caller,
and its `handoff` is a no-op here — `tdd` owns the placement check.

**Gate:** attended, do not start `tdd` until the user has accepted the plan.

### Unattended with no plan: design it, or park

**What makes the unattended path safe is the plan, not this file.** A ticket
reaching `tdd` has one — either a human wrote it and `/kit:triage` published it,
or `/kit:design` derived it against the ticket's acceptance criteria. Neither
form is manufactured here. Where neither is available, park.

**Only a ticket with no resolvable plan reaches this question, and it has one
answer whatever the kind:** invoke `kit:design` through the Skill tool with
`<number> unattended`, and continue with the plan it stores. That mode owns what
changes when nobody is watching and the preconditions it parks on; do not
reproduce either here.

**The kind and the migration decide whether the PR is held, never whether the
ticket runs** — `hand-off` step 3. A plan a human settled is held for neither,
because the eye both exist to protect was present when it mattered.

**Skip the anchor pass for a plan produced by this run.** The table says run it
always, and that is right for a plan that has aged in a queue. A plan written
minutes ago from the tree you are about to change has nothing to have drifted
from. Anchor-verify a stored plan, never a fresh one.

**What the reviewer is for.** A stored plan was argued with a human before any
code existed. A plan this phase derived was not, and the acceptance criteria plus
the PR review stand in its place — which is why `open-pr` says so on the PR. That
trade is only fair while the reviewer can see which kind of plan they are
reading.

---

## Phase 2 · `freeze` — Failing acceptance tests from the criteria alone

**Only for a derived plan.** This phase runs when the plan `prepare` resolved
opens with `/kit:design`'s `Designed unattended` line. On any other plan it does
nothing: go to `tdd`. A plan a person settled already had a second reading of
the criteria before any code existed; a derived one did not, and an implementer
writing its own acceptance tests only describes what it already means to build.

**A resumed run checks for a freeze first.** Read the freeze state (step 5). If
it exists and its base is an ancestor of HEAD — `git -C <worktree> merge-base
--is-ancestor <base> HEAD` — the frozen files are already committed. With no
`park` in it, carry its file list to `tdd` and write nothing: writing them again
would freeze a second reading over the first. With a `park`, the run is resuming
after a person's ruling — go to *Resuming after a ruling* below.

**1 · Launch the test writer.** Launch the `kit:test-writer` subagent through
the **Agent tool**, passing no model, and give it exactly these:

- the worktree path and its HEAD **SHA**, since the subagent does not stand in
  the worktree;
- the issue number, which it uses only to name files;
- the issue's acceptance criteria, numbered `C1…Cn` in body order — the
  criterion lines alone, copied from the body `prepare` fetched.

Never the problem section, the direction, the out-of-scope list, the plan or any
comment, and say in the prompt that it must not fetch the issue. The writer's
value is that the plan never reached it. **Wait for its hand-back**: the launch
call comes back before the writer finishes, and the hand-back is the input to
every step below.

**2 · Set an untestable criterion aside.** A line of the hand-back reading
*untestable* leaves that criterion without a file. Freeze the rest through
steps 3 to 5 as usual, so a ruling on one criterion never costs the others
their files, then rule on the untestable ones at step 6.

A criterion handed back *already green* has no file to freeze either, and the
state records it as such; it is not a stop. **If no criterion left a file** —
every one came back already green or untestable — confirm the worktree is clean,
skip steps 3 and 4, and write the state with the current HEAD as its base and an
empty file list.

**3 · Re-run the frozen files by path, once.** The hand-back is a summary; this
run is the check. Run every file the hand-back names, by path in one command, and
confirm all of:

- `git -C <worktree> status --porcelain --untracked-files=all` lists only those
  files, each untracked — `all`, or a new directory shows as one entry
  — the writer created files and changed nothing else;
- every example executed — none skipped or pending, and at least one per file;
- nothing errored outside an example;
- each change criterion's file has at least one failing example, and each keep
  criterion's file has none.

A file that fails a check makes its criterion untestable: delete the file and
set the criterion aside as step 2 does, with the check that failed as the
reason.

**4 · Commit them** through `kit:commit`, the frozen files and nothing else,
before `tdd` begins, and hold the commit's SHA. Tell it that this is one
tests-only commit by design and that the change criteria's files are red on
purpose: its test gate's red on them is the expected result, never a thing to
fix, and its rule that code lands with its tests does not split or hold this
commit. **A commit-time gate hook that refuses the red files is a stop, never a
thing to route around** — attended, surface it; unattended, park, naming the
hook, since whether the project's gate admits a frozen red commit is its
owner's call.

**5 · Write the freeze state** at that commit, as
`<git-dir>/kit-freeze.json`, where `<git-dir>` is `git -C <worktree> rev-parse
--absolute-git-dir` — the worktree's own git dir, so the state survives with the
worktree and is never committed:

```json
{
  "base": "<the commit's SHA>",
  "files": ["<path>", "…"],
  "criteria": {
    "C1": { "tag": "change", "text": "<the criterion line>", "file": "<path>" },
    "C2": { "tag": "keep", "text": "…", "file": "<path>", "ruling": "<comment URL>" },
    "C3": { "tag": "change", "text": "…", "state": "already green" },
    "C4": { "tag": "change", "text": "…" },
    "C5": { "tag": "change", "text": "…", "state": "no frozen test", "ruling": "<comment URL>" }
  },
  "park": { "criteria": ["C4"], "reason": "untestable", "comment": "<comment URL>" }
}
```

`text` is each criterion's line exactly as the body had it at the freeze — a
ruling is read by comparing the body against it. `files` is every criterion's
`file`. `park` is the one open question on the freeze, present only until a
ruling resolves it; `ruling` links the comment a ruling answered, on the
criterion it changed.

**Beside it, keep step 3's run.** Append that run's output, as it printed, to
`<git-dir>/kit-freeze-red.log`, headed by the commit's SHA and the files it ran.
`kit:visual-pr` pastes every block as the PR's **Before**, and `open-pr` can
come in a later firing than this run, so the output exists nowhere else by
then. **Append, never replace:** a regeneration after a ruling adds its own
block, and replacing would delete the red run of every criterion it did not
touch. An empty file list ran nothing and appends nothing.

**6 · Ask for a ruling on each untestable criterion.** None set aside, and this
phase is done. Otherwise ask as *Asking for a ruling* below says, reason
`untestable`: one comment naming every untestable criterion, quoted, with its
reason, and for each its two exits in these words: "reword criterion N to name
where its consumer sees the outcome, or clear this to go on without a test for
it".

### Asking for a ruling

Step 6 and `tdd`'s dispute both end here, and differ only in the comment and
its reason. Post the comment — unattended, as the comment of a `kit:park`, whose
bin is **waiting on an answer** — and record its URL as the freeze state's
`park`, with the reason and the criteria it names. Posting attended too is what
gives the state a ruling to link in both modes. Attended, the person then rules
in the session — an edit to the body, or a word to let it stand — and you apply
it as *Resuming after a ruling* does.

### Resuming after a ruling

Match the acceptance criteria in the body `prepare` fetched — attended, read it
again once the person says they have edited it — to the state **by text, never
by position**: a person splitting the criterion they reworded shifts every
number after it.

- **A criterion outside the park whose text is gone, a new one where the
  parked criterion's text still stands, or the parked criterion's text gone
  with nothing in its place** — the body changed somewhere no ruling covers.
  Attended, stop and name it. Unattended, `kit:park`, naming it, and leave the
  state as it is. Regenerating it would rewrite a test nobody ruled on.
- **The parked criterion's text is gone, and the lines that match no recorded
  text stand where it stood** — the person **reworded** it, and those lines are
  its replacement: one or more criteria, each getting its own file. Prove the
  replacement against the code it was frozen against, never the resumed
  implementation, which a reworded criterion can already pass: check `base` out
  detached into a fresh temporary directory (`git -C <worktree> worktree add
  --detach <scratch> <base>`), launch the test writer there as step 1 does,
  with those criteria alone, numbered as the body numbers them now, and run
  steps 2 and 3 there. Copy each file that passed into `<worktree>` at the same
  path, then `git -C <worktree> worktree remove --force <scratch>`. Step 4
  commits those files and, for a dispute, `git rm`s the criterion's old file in
  the same commit — **that commit is made even when no replacement left a
  file**, since the old test was ruled against either way. Every other frozen
  file, and the implementation, stays untouched.
- **The parked criterion's text is unchanged** — the person cleared the park
  without rewording. After a dispute that rules **for the test**: rewrite
  nothing. After an untestable park it rules to **go on without a test**:
  record each parked criterion's `state` as `no frozen test`.

Then update the state rather than rewriting it: renumber `criteria` to the
body's order, with `text` as it reads now and each replacement's `file` or
`state`; set `ruling` to the park's comment on each criterion the ruling
touched; drop `park`; and where step 4 committed, make that commit `base`
and append the step 3 run made in the scratch to the red log, as step 5 says,
headed by that commit.
A replacement that came back untestable goes to step 6; otherwise go on to
`tdd`.

---

## Phase 3 · `tdd` — Test-first implementation

Not delegated — this is the work itself. Identical in both modes; there is no
gate here, only the convergence rule at the end.

Use the project's own test framework and layout — read them from the project's
rules, the manifest, or CI config rather than assuming. The Rails/RSpec form below is the
worked example; substitute the equivalent for your stack.

**Frozen tests are not yours to edit.** Where `freeze` froze files, the
implementation has to make them pass as written: never edit, move or delete one.
Your own specs go beside them. For a bug, the frozen failing-case file is the
test that would have caught it — write no second one. A frozen test that will
not go green is the convergence rule at the end of this phase, not a test to fix.

**Test placement — extend before adding.** For each requirement in the plan, find
the existing test covering the surface you are touching:

- Modifying an existing method → extend its existing test file. A new group, not
  a new file. *(Rails: `spec/<type>/<name>_spec.rb`, a new `describe`/`context`.)*
- Adding a public method to an existing class → same; a new group for that method
  in the existing file.
- Adding a brand-new unit (class, module, component) → a matching new test file.
  The new file is justified by the new production unit, not by new behavior.
- Cross-cutting, with no obvious owner → attended, ask where the test belongs.
  Unattended, put it with the surface the plan names first.
- A frozen file is never the one to extend, even where it covers the surface —
  add beside it.

Then, per requirement:

1. Write the test in the file selected above.
2. Run that single example and confirm it fails as expected. Targeted runs need
   no permission. *(Rails: `bundle exec rspec <path>:<line>`.)*
3. Implement the minimal change. Re-run the example; confirm green.
4. Run the broader test file for regressions. Naming another *file* is fine;
   widening to its directory is not.
5. At sensible checkpoints, invoke `kit:commit` via the Skill tool. Do not push
   from inside it.

**When the change adds or moves a class, run `kit:behavior-placement` first** —
model, domain object, or service, and whether the app already derives the answer.
If it lands somewhere the plan did not anticipate, that is not automatically a
stop: the plan records direction, and placement is what that skill decides. Stop
only when the answer contradicts something the plan actually argued.

**If the project registers a commit-time gate hook, expect `/kit:commit` to be
blocked and to fix what it reports** — that is the gate working. A gate you
cannot satisfy after a genuine attempt is a stop, not a thing to route around;
the hook is a boundary somebody set on purpose.

**When the work will not converge** — a spec that will not go green after a real
attempt, a requirement the code cannot support, a migration needing production
reconciled — attended, surface it and stop. Unattended, park: an implementation
fighting the plan is telling you the plan was wrong, and that is a human's to
settle.

**When the test that will not go green is a frozen one**, the question is
whether the test or your reading of the criterion is wrong, and only a person
rules on that. **A frozen test that errors** — on load, in a factory, in setup —
is not that question: `freeze` step 3 proved it red for the right reason, so the
error is something your change broke, and yours to cure. It never grounds a
claim against the test.

A claim cites the **criterion, never the plan** — the plan is the reading the
writer was kept from, so it cannot settle what the criterion asks. It shows:

- the criterion, quoted;
- the frozen test at `path:line`, the reading of the criterion it encodes, and
  its failure's first line;
- your reading, carried by a green spec of your own at `path:line` — a reading
  no test of yours passes is not yet a reading;
- the reach: the criterion's observable surface, and that nothing is opened or
  merged for this ticket until the claim is answered;
- its exits, in these words: "reword criterion N to rule against the test, or
  clear this to keep the test".

Every disputed test goes in **one comment**, the same in both modes. Ask as
`freeze` *Asking for a ruling* says, reason `disputed`.

---

## Phase 4 · `simplify` — Before the PR exists

Specs are green; the PR is not open yet. Invoke `/simplify` via the Skill tool on
the working diff and commit what it applies.

It runs **here, not later**, because cleanups landing now become part of the
original commits rather than review-response commits — and because the automated
reviewers that fire when the PR opens hunt bugs, not duplication. Reuse,
over-abstraction, and altitude problems are exactly what they under-report.

Do **not** run `/code-review`. Opening the PR reviews this diff twice already
(Copilot plus the Claude headless hook); a third bug-hunt over the same lines
buys nothing. `/simplify` is quality-only, which is why it does not overlap.

**If `/simplify` proposes something that contradicts the plan**, attended,
surface it rather than applying it. Unattended, don't apply it and don't park —
note it in the PR body and move on. This pass tidies an implementation; it does
not relitigate a design, and a tidy-up is not worth a human interrupt.

### Then judge the shape, and apply what the axis already chose

Launch the `kit:shape-reviewer` subagent through the **Agent tool** with two
refs — `origin/<base>` and the worktree's head **SHA** (`git -C <worktree>
rev-parse HEAD`), never `HEAD` itself, since the subagent does not stand in the
worktree — and **wait for it to return**. Its final message is the comment,
opening on `<!-- kit-shape-review -->`.

It runs before the PR for the reason `/simplify` does: a fix applied now lands
in the original commits, while one found after the round can only be posted,
and taking it then pushes past a head the ship gate already attested.

- **`**No shape findings.**`**, or no marked comment — apply nothing.
- **Findings, attended** — show them, saying which are contested, and ask which
  to apply, as `/simplify`'s are shown. A contested one is the person's to pick
  an After for, or to leave.
- **Findings, unattended** — apply each uncontested finding that carries an
  After. Leave every contested finding unapplied, since applying one makes a
  choice the axis could not. Leave every accreted interface finding unapplied
  too: it writes no After, and its reshape is a person's to design.

Apply each chosen After, in either mode, by re-running the test files covering
what it touched, as `tdd` step 4 does, then committing through `kit:commit`.
**An After that will not go green, or that contradicts the plan, is restored and
not applied, and never parks** — the same treatment `/simplify` gets. It stays a
finding, and the re-judge below carries it.

**If anything was applied, re-judge once** over the same two refs at the new
head, and carry that comment; otherwise carry the first one. Apply nothing from
the re-judge; its findings are carried as written. It catches any shape a fix
introduced.

**Record the head SHA the carried comment judged.** `hand-off` step 3 judges
everything after it — a walkthrough's commits at the `open-pr` gate as well as
the round's — so nothing lands between the two passes unjudged.

**Post nothing yet.** Hold the carried comment and that SHA in this session for
`hand-off` step 3, which posts the comment and decides the hold from it.

---

## Phase 5 · `open-pr` — Push and open the PR

**The gate is the push.** Attended, ask:

> "Ready to push and open the PR, or do you want to boot the worktree and
> exercise the change in-app first?"

If they want to test first, offer `/kit:walkthrough <issue>`, which derives a
checklist from the AC and the diff and keeps its position on disk. If they would
rather drive unaided, pause. If they approve, continue.

**Unattended there is no push gate**, because the question is already answered —
at triage, as `kit-hold`, which `/kit:new-pull-request` transcribes onto the PR,
or by the plan and the kind, which `hand-off` step 3 reads. A held PR gets its
reviews and waits for the walkthrough; an unheld one was decided not to need one.

Invoke `kit:new-pull-request` via the Skill tool with `draft`, adding `unattended`
when this pass is. The `draft` token is what makes `hand-off` possible: a draft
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
the PR it was written on* says, using the slugs their appends printed. None
written, nothing pinned.
---

## Phase 6 · `hand-off` — Close the review round, then leave the PR to CI

The PR is open as a draft. Both automated reviews are addressed here, in the
worktree that already holds the plan and the implementing context, so the PR
leaves draft already reviewed, and CI carries it to merge from there.

**Do not release the lease yet.** This phase writes fixes in the worktree; a
sweep reclaiming it mid-write is exactly what the lease prevents. The unlock is
the last step below.

**1 · Wait for the reviews the project runs.** Look for a `## Review sources`
section in the project's rules:

```markdown
## Review sources
- copilot
```

The names are `copilot` and `claude-review`. Pass what it lists, comma-joined;
absent, pass nothing and both are expected.

```
${CLAUDE_PLUGIN_ROOT}/scripts/await-reviews.sh <pr-number> [--sources <listed>]
```

It waits for CI to complete, requests the Copilot review, then blocks until
every declared source — that review, the `<!-- claude-pr-review -->` marker —
has landed or its ceiling expires. The ordering is the platform's, not a
preference — the script's header says why, and it is not reproducible by hand.

Its last two lines name any declared source that did not arrive (`missing:`)
and any the project does not run (`not run:`). **Carry on with what landed, and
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

**2 · Collate and address them.** Invoke `kit:review-copilot` via the Skill tool
with the PR number, against the local branch, adding `unattended` when this pass
is. It triages both sources and pushes what it fixes; that push is its own and
this phase is built around it, not against it. Without the token, the Claude
review's requires-investigation advice cannot hold the PR.

**Where it reports a hold it meant to write and could not, the PR stays in
draft.** Skip to step 6 and say the hold is not in place. Step 5 reads the
label, and a missing label would release and arm a PR the round decided a person
must answer first.

**3 · Judge what the round added, then post the shape.** `simplify` judged
everything up to the SHA it recorded. Compare the branch's head now with that
SHA:

- **Unchanged** — nothing landed since, so there is no second pass.
- **Moved** — launch the `kit:shape-reviewer` subagent through the **Agent
  tool** with two refs, the recorded SHA and the new head SHA, and **wait for it
  to return** — the Agent tool returns when the work is launched, so reading its
  answer early takes the failed branch below and arms a PR the review would have
  held. The never-integrate rule keeps the recorded SHA an ancestor of the head,
  so its three-dot diff is exactly the commits no shape pass has seen.
- **No carried comment or SHA** — a pass resumed after `simplify` ran in an
  earlier session. Launch the subagent with the PR number instead and use its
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
section is left. One comment, because `/kit:review-copilot` Step 2,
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
  otherwise* does. The third is the first followed by invoking
  `kit:reshape <pr-number>` through the Skill tool, here, before step 4 — it
  pushes, and step 4 has to attest the head it leaves.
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

  Never `kit-pinned` here: that label says a store record was added
  (`CONTEXT.md` **kit-pinned**), and this writes none.
  **Record no observation.** The posted review and `kit-shape-lead` are the
  whole record: `kit:improve-codebase-architecture` takes each finding from the
  labelled PR as a lead and re-checks it against the code, and a copy in the
  store would have no reader but triage, which could only delete it.
  A failed write follows `docs/labels.md`: report it and carry on to the derived-plan hold below,
  since nothing here was a hold.

**Then hold it if its plan was derived and its frozen tests, its kind or its
migration need a look.** The plan `prepare` resolved opens with `/kit:design`'s
`Designed unattended` line — or nothing below applies. It is the plan's line
that decides, not whether this run designed it: a firing that resumes a stored
derived plan owes the same hold.

**Check the freeze first, where `freeze` left its state** (step 5). Take its
base, file list and criteria from the file, never from this session — a long
run is compacted, and the file is what survives it. No file, no check: go
straight to the reasons below. Against the head as it stands now, after the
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

Three reasons then hold it, each on its own:

- **Its frozen tests failed that check.** Nothing is reverted: that would push
  red tests onto a head the round already pushed. Attended, this one is not
  asked — show its line and skip to step 6, so the PR stays in draft.
- **Its kind.** The issue carries no label the project spells for `bug`,
  `enhancement`, `improve-codebase` or `technical-debt`, so nobody has looked
  at a result whose acceptance is someone looking. `prepare` already has the
  labels; do not look them up again. **Frozen tests that passed the check are
  that look, done mechanically**: where every criterion in the freeze state
  names a file, this reason does not apply. Where any names none — one
  recorded *already green* — it applies, and its line names each such
  criterion.
- **A migration.** The PR's diff against the base adds a schema migration —
  the one its Gist names. Whatever the kind: a migration is the change that
  costs most to take back, and whether a column is needed at all turns on
  reading what the existing rows already answer, which is where a derived
  design is weakest. An edit to an existing migration is not this reason.

Attended, ask about the kind and the migration, as the shape hold is asked.
Unattended, hold it. Either way the comment is the line for each reason that
applies, in one comment, in this order — one of the two frozen-test lines at
most:

```
Held: the frozen acceptance tests did not pass the hand-off check — <file> (changed | not run | failing), ….
Held: the frozen acceptance tests did not pass the hand-off check — the freeze base is no longer an ancestor of the head.
Held: the plan was designed unattended and this ticket's kind (<kind, or none>) needs someone to look at the result before it merges.< C2, C3: no frozen test.>
Held: the plan was designed unattended and its change adds a migration, which needs someone to look at it before it merges.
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

**4 · Run the project's ship gate, if it declares one.** Look for a `## Ship
gate` section in the project's rules:

```markdown
## Ship gate
- run: `bin/ci`
```

Absent, skip to step 5. Present, run that command once, from `<worktree>`, after
step 2's push — a gate that posts a status attests the SHA it ran on, so a run
before the round's last push signs off a head the PR no longer has. Do not commit
or push between this run and step 5 for the same reason.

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

**The snapshot is what makes the poll unambiguous.** `/kit:review-copilot` pushed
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

**Arming is this pass's last act on the PR, in both modes.** Step 6 releases the
lease and reports, and nothing between here and the end of the pass writes to the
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
`docs/tending-on-a-runner.md` says the same of the runner, for the same reason.

**6 · Stop the pass's server, release the lease, then report the PR as you find
it.** Unattended, where the project declares a worktree server, run
`kit:worktree-conventions` *A pass's own server*'s `stop` call first: `kit:visual-pr`
already stopped what it booted, so this is `none` unless capture was cut short, and
a server left running by a pass nobody watches is what that section exists to
prevent. Then `git worktree unlock <worktree>`. The pass is over, so the worktree is an ordinary sweep
candidate again and the next `/kit:ship-ticket` reclaims it once the PR merges.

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

Attended, tell the user:

> "PR #<N> is open, reviewed, and ready, and auto-merge reads on — <the
> transition's run registered, so the merge waits on it | nothing new registered
> within 120s, so the merge waits on the checks already on the commit | the
> project declares draft checks full, so it armed without waiting>. <Any
> failing check the rollup named.> <Which declared review source, if any, did
> not arrive, and which the project does not run.>"

or, where it reads off:

> "PR #<N> is open, reviewed, and ready, but auto-merge reads off — this pass
> armed it and did not re-arm it, so nothing here will merge the PR. <Any failing
> check the rollup named.> <Which declared review source, if any, did not
> arrive, and which the project does not run.>"

or, where step 5 did not arm it:

> "PR #<N> is open, reviewed, and ready, and left for a person to merge — <the
> project declares auto-merge off | the repository does not allow auto-merge>.
> <Any failing check the rollup named.> <Which declared review source, if any,
> did not arrive, and which the project does not run.>"

or, when it carries `kit-hold`:

> "PR #<N> is open, reviewed, ready and held (`kit-hold`) — <the shape review
> posted on it is the reason, and `/kit:reshape <N>` offers an in-flight reshape
> on this branch, or a ticket blocked on it | the freeze, kind or migration comment posted
> on it is the reason | the review round left a question for you, at the top of the
> body | triage set it>. <Auto-merge reads on, and the project's hold
> check keeps it from merging until the label comes off | auto-merge is not
> armed, since the project declares no hold check, so it merges only by hand
> once the label comes off>. <Any failing check the rollup named.>"

Where a held PR takes the reads-off line or the left-for-a-person line, use
that line with the hold's reason added.

Unattended, the same line goes in the report `/kit:ship-ticket` Step 3 writes.
Drop the `/kit:reshape` clause where the third answer already ran it.

Then stop. Nothing local picks it up from here.

---

## Failure and interrupt handling

- **A phase fails** — the spec will not go green, a gate will not pass, the push
  is rejected. Stop at that phase and surface the state attended, park
  unattended. Never skip ahead.
- **However the pass ends, stop the pass's server and release the lease** —
  unattended, the `stop` call step 6 names, then `git worktree unlock
  <worktree>` — including on a park. A park or a failure between capture's boot
  and its stop is the one way an unattended pass could leave a server running. `kit:park` leaves the worktree and its
  commits in place, and the commits are what survive a later reclaim; holding the
  directory as well would leave a worktree no sweep can ever take. A resumed pass
  takes the lease again in `prepare`.
- **The session is interrupted mid-phase.** The commits and the worktree leave
  the workspace recoverable. Resume by re-invoking the phase's own skill —
  `/kit:new-pull-request` picks up at `open-pr`.
- **Idempotent at phase boundaries.** Re-running the same issue after partial
  progress is safe: it detects the existing worktree and PR.
