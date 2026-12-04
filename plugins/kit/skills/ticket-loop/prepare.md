# Phase 1 · `prepare` — Worktree and plan

Invoke `kit:start-ticket <number>` via the Skill tool, adding `unattended` in that
mode so it leaves the plan cache unlinked. Its mechanical half — the
clean-main check, the worktree off the base branch, the branch name, the gitignored
runtime wiring — asks nothing and runs identically in both modes.

Its `plan-implementation` step is the gate. Attended, its questions go to the
person as written, each as a `gate` hand-back: is the plan still fresh, its
anchor-verification pass when it is not, then the summary and "proceed or
adjust". Do not improvise a plan, do not require a stored plan when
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

**Gate:** attended, do not hand back `done` until the user has accepted the plan.

**Attended with no plan**, `kit:start-ticket` would invoke `kit:design`, which is
a conversation with the person. Do not invoke it: hand back a `gate` naming
`kit:design <number>` as its conversation, and stop. The orchestrator runs it
with the person; resumed or relaunched afterwards, read the plan it stored and
carry on from the "If the plan is present" branch.

## Unattended with no plan: design it, or park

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

## Hand back

`done`, with:

- the worktree's absolute path and its branch;
- the plan's kind — settled by a person, derived by this run, or derived in an
  earlier one (its opening line reads `Designed unattended`);
- the slug of each store record `kit:design` appended in this phase, as its
  append printed it, for `open-pr` to pin. None, say none.
