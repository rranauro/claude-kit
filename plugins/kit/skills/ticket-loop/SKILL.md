---
name: ticket-loop
description: Carry one named ticket from a wired worktree to a merged PR — prepare, frozen acceptance tests, TDD, simplify, push, review, then stay until it merges — each phase in its own agent, attended with gates you answer, or unattended with each gate replaced by a rule and a park where no rule decides. Use when a command has chosen a ticket and needs it implemented.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

# Ticket Loop

One ticket, from the issue to a merged PR. `/kit:ship-ticket` invokes this after
it has decided which ticket. CI decides whether the PR merges, and the pass
stays with it until it does, carrying it through a conflict a peer's merge
leaves.

**This is shared mechanism, not an entry point.** It takes a ticket someone else
selected and it stops once its PR has merged or its wait has run out — strictly
less than the command that invokes it. Its phase ids (`prepare`, `freeze`,
`tdd`, `simplify`, `open-pr`, `hand-off`, `land`) are the
handle other commands reference when they re-enter partway.

**Arguments:** an issue number, a mode — `attended` or `unattended` — and
optionally the phase to start at, for a caller re-entering partway. Absent, it
starts at `prepare`.

## This file is the orchestrator, and only that

Each phase's steps live in a file of their own beside this one — `prepare.md`,
`freeze.md`, `tdd.md`, `simplify.md`, `open-pr.md`, `hand-off.md`, `land.md` — and each runs
in its own `kit:ticket-phase` agent. **Never read a phase file here, and never
run a phase's steps in this session.** A phase that starts late in a long
context follows its instructions less reliably than one that starts fresh, and
the unattended runs where that drift happens are the ones nobody corrects. So
this session holds the flow, the gates, the parks and the report; a phase's
instructions and its tool output stay in its agent, and what comes back is its
**phase hand-back** (`CONTEXT.md`).

The phases already hand state to one another through durable records — the plan
comment, the freeze state and red log in the worktree's git dir, the commits, the
PR — which is what lets each one start fresh and what lets a later firing resume
one.

## The mode is the whole difference

Attended and unattended run the same phases in the same order. One
substitution separates them:

> **A gate is a question when attended. Unattended it is a rule, and where no
> rule decides, a `kit:park`.**

That is why there is one loop rather than two. A gate nobody can answer is a
hang; a gate answered by guessing is worse than either.

**Never infer `unattended`.** A quiet session is not an absent user. The caller
passes it because it knows nobody is watching.

Each phase file states its gates and the rule that stands in for each. The phase
applies them; this session only carries the answer.

---

## Run the phases

In order: `prepare` → `freeze` → `tdd` → `simplify` → `open-pr` → `hand-off`
→ `land`, from the starting phase.

**Starting past `prepare`**, resolve the worktree and its branch from `git
worktree list --porcelain` — the branch carrying the `<issue>-` prefix — since no
`prepare` hand-back names them. The caller re-entering holds its lease.

For each phase, launch the `kit:ticket-phase` subagent through the **Agent tool**,
passing no model. Its own `model: inherit` runs it on this session's model,
ahead of a project's `CLAUDE_CODE_SUBAGENT_MODEL`. The operator's levers over a
phase are this session's model — `/kit:ship-ticket`'s pin, or `ship-startable.sh --model` — and
`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` (`docs/commands.md` *Only work that starts its
own turn names a model*). Give it:

- the phase id, and the absolute path of its file in this skill's directory;
- the plugin root — two levels above this skill's directory;
- the issue number and the mode;
- the worktree path and branch, from `prepare`'s hand-back, for every later
  phase;
- the inputs the table below names, copied from the hand-backs that carried them.

| Phase | Consumes |
|---|---|
| `open-pr` | from `prepare`, the store-record slugs; from `simplify`, the suggestions it left unapplied; from a caller re-entering partway, what it asked of the body — its scope, and `Part of` where its issue lives on |
| `hand-off` | from `simplify`, the carried comment's path and the SHA it judged |
| `land` | from `hand-off`, the PR number; from a `land` gate, the resolutions run so far |

What each phase hands back when `done` is its file's to say.

**Skip `freeze` when `prepare` hands back a plan settled by a person** — it runs
only for a derived plan, so launching it would buy one "did not run". Starting
past `prepare`, with no kind in hand, launch it and let it decide.

**Launch `land` only where `hand-off` armed auto-merge** — its hand-back says
whether it did. A PR held, or left for a person because the project or the
repository has auto-merge off, ends at `hand-off`. Starting at `land` with no
hand-back, launch it and let it read the PR.

**Wait for each hand-back before launching the next phase.** The Agent tool
returns when the agent is *launched*; the hand-back arrives when it finishes, and
the next phase reads records this one is still writing.

**A missing input is not a stop.** Every phase has a path for a run resumed in a
later firing, where no hand-back exists — `hand-off` judges by PR number when no
carried comment reaches it. Pass what you hold and let the phase take that path
for the rest.

## Act on each hand-back

- **`done`** — hold its outputs and launch the next phase. After `land`, or
  after a `hand-off` that did not arm, go to *Report*.
- **`parked`** — unattended only. The phase already parked through `kit:park`;
  do not park again. Go to *However the pass ends*, then *Report* the bin, the
  comment and the reason.
- **`failed`** — never skip ahead. Attended, show the reason and stop;
  unattended, park on it through `kit:park`, naming the phase. Then *However the
  pass ends*.
- **`gate`** — attended only; an unattended phase that hands one back has broken
  its mode, so park on it as `failed` does. Ask the person the question with its
  options, as written. Then:
  - **It names a conversation** — `kit:design`, `/kit:walkthrough`,
    `kit:reshape`, `kit:resolve-conflict` — and the person takes it: run it here through the Skill tool,
    with the person, since it talks to them and a phase agent cannot —
    except `/kit:walkthrough`, which is the person's to type, since the Skill
    tool cannot reach a command with no description (`docs/commands.md`): offer
    it and wait until they say the walk is done. Its finishing is then the
    answer — "`kit:reshape` ran", say — carried as below.
  - **Carry the answer** to the same agent through `SendMessage`, so the phase
    keeps its working context. Where the resume is unavailable or fails,
    relaunch the phase with every answer given so far among its inputs; it picks
    up from the durable records, as a later firing would.
  - **A `tdd` claim against a frozen test** is ruled on by the person, then
    applied by `freeze`, the only phase that writes a frozen file: launch
    `freeze` with the ruling among its inputs, then relaunch `tdd`.

  Either way, wait for its next hand-back and act on it here.

## However the pass ends

Stop the pass's server and release the lease — including on a park or a failure.
Where no hand-back named the worktree — `prepare` parked or failed after taking
the lease — resolve it from `git worktree list --porcelain` by the `<issue>-`
branch prefix.
Unattended, where the project declares a worktree server, run
`kit:worktree-conventions` *A pass's own server*'s `stop` call; then `git
worktree unlock <worktree>`. `hand-off` does both itself as its step 6, and both
are safe to run again. **Once `hand-off` has handed back, skip the unlock**: the
pass holds no lease from there. `land` writes in the worktree only through
`/kit:resolve-conflict`, which takes the lease again and releases only one it
took. A lock found on the worktree after `hand-off` belongs to whoever took it
since — another resolver, or a person — and unlocking it here would release
their lease mid-write.

A park or a failure between capture's boot and its stop is the one way an
unattended pass could leave a server running, and a park keeps the worktree
(`kit:park`) but must not keep the lease, or no sweep could ever take it. A
resumed pass takes the lease again in `prepare`.

**Interrupted mid-phase**, the commits and the worktree leave the workspace
recoverable: re-run this loop for the issue. Each phase is idempotent at its
boundary — `prepare` resumes the existing worktree, `freeze` finds its state,
`open-pr` finds the PR.

## Report

What `/kit:ship-ticket` Step 3 writes, from the hand-backs alone: the PR number;
whether the plan was settled by a person or derived by this run; whether the PR
carries `kit-hold` and why; the closing line — `land`'s where it ran, else
`hand-off`'s; any review source missing or not run; and, for a park, the
decision it waits on and its bin. Attended, tell the person that closing line as
it was written. It says which way the pass ended — merged, parked on a
conflict, or still unmerged with the PR's merge state — and never reports a
conflicting PR as handed off.

Then stop. Nothing local picks it up from here.
