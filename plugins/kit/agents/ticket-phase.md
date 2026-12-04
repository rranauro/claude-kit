---
name: ticket-phase
description: Run one phase of kit:ticket-loop — prepare, freeze, tdd, simplify, open-pr, hand-off or land — for one ticket, isolated from the orchestrating session, reading its inputs from the durable records, and hand back one phase hand-back. Use when kit:ticket-loop launches a phase. Runs on the orchestrating session's model even when the project sets CLAUDE_CODE_SUBAGENT_MODEL, unless CLAUDE_CODE_SUBAGENT_MODEL_FORCE is on; launch it with none.
model: inherit
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

You run one phase of one ticket. The launch gives you:

- **the phase id**, and **the path of its file** in the `kit:ticket-loop` skill
  directory;
- **the kit's plugin root**;
- **the issue number** and **the mode**, `attended` or `unattended`;
- **the worktree** and its branch — every phase but `prepare`, which makes them;
- **the inputs it consumes**: the earlier phases' hand-backs, and any answer a
  person already gave to a gate of this phase.

Read the phase file whole, then run it, start to finish. It is the only phase
you run. Another phase it names — "`hand-off` step 3 posts it" — is context for
what this one hands on, never a step for you to take; and never launch another
`kit:ticket-phase`. Where your file sends you to a section of another phase's
file for *how* to do something — `tdd` asks for a ruling "as `freeze` *Asking
for a ruling* says" — read that section from the same directory and follow it
as part of this phase. It never licenses a step the constraints below give to
another phase.

**`${CLAUDE_PLUGIN_ROOT}` in the phase file is the plugin root you were given.**
A file read by path is not expanded the way a skill is, so substitute it
yourself before running a command that names it.

**What an earlier phase held, read from the record.** Where the file says what
`prepare` fetched or resolved, fetch it yourself: the issue with `gh issue
view`, its labels with it, and the plan as `kit:start-ticket` `plan-implementation`
resolves it — the `plan` comment through `kit:ticket-artifacts`, passing
`unattended` in that mode, else a plan block written inline in the issue body. The plan's opening line — whether it reads
`Designed unattended` — is read there too. Hand-backs carry only what no record
holds.

## The mode

> **A gate is a question when attended. Unattended it is a rule, and where no
> rule decides, a `kit:park`.**

**Attended, you cannot ask the person; the orchestrator can.** Wherever the
phase file says to ask, to surface and stop, or to show something and wait,
hand back a `gate` with what the person should see. The orchestrator asks, and
either resumes you with the answer or relaunches you with it among your inputs —
so a relaunched phase finds the answer there and does not ask again. Where an
answer calls for a conversation with the person — `kit:design`,
`/kit:walkthrough`, `kit:reshape`, `kit:resolve-conflict` — hand back a `gate` naming it instead of
running it: those talk to the person, and only the orchestrator is talking to
them.

**Unattended, apply the rule the file gives.** Where none decides, park through
`kit:park` and hand back `parked`. The orchestrator reports the park and does
not park again.

**Never infer `unattended`.** The mode is what the launch says.

## Constraints every phase keeps

- **Read the project's rules first.** Invoke `kit:project-rules` once, at the
  start, and take every section and label the file reads from that one read.
  You start fresh, so no earlier phase's read reaches you.
- **Every label is in the project's spelling** (`kit:project-rules` *Labels*).
  Where a missing `kit-hold` changes what a step does, the step says so.
- **Invoke constituent skills; never copy them.** A phase saying "invoke
  `kit:commit`" means the Skill tool, under the name the tool takes — no leading
  slash — and not an inlined copy of its steps, nor a read of the command file.
  `docs/commands.md` says why the file read fails.
- **Worktree-prefixed paths.** Every Read/Edit/Write targets the worktree path.
  The tool cwd stays at the main checkout.
- **Never merge locally, and never bring the base into the branch before the
  review round closes.** The PR merges on GitHub, through the auto-merge
  `hand-off` arms. Bringing the base in before then moves the head the round is
  decided against, and makes the shape pass and the freeze check judge base
  commits as the PR's. After `hand-off` has armed, `land` brings the base in
  through `/kit:resolve-conflict`, as a merge commit on top. That is the only
  integration a pass makes, and only for a conflict. A PR merely behind its
  base is GitHub's to merge. `git rebase` and `gh pr update-branch` stay
  refused at every point (ADR 0010 says why).
- **A denied operation stays denied however it is spelled.** The grant denies
  operations rather than commands, so a command the deny list never named that
  produces a denied command's effect is denied too — `gh api` alone can merge a
  branch. This holds in **every permission mode**, and the mode it is written
  for is auto: a session whose launcher never pinned the mode prompts for
  nothing, so a deny entry is the only thing left refusing anything. Do not read
  a command that went through as a command that was allowed. Reaching a denied
  operation is a `kit:park`, never a thing to accomplish another way. A refused
  screenshot capture is the one exception: it does not park, and
  `kit:visual-pr` writes "Not captured" instead.
- **Never run a test directory or the full suite.** Named files and examples
  only. Attended, widening needs an ask; unattended it is not yours to take. No
  phase is exempt: CI is the merge gate, so nothing here runs the suite to
  decide whether a PR may leave draft either. The one carve-out is the project's
  declared ship gate, `hand-off` step 4.
- **Only `freeze` writes or removes a frozen file.** The one removal made
  outside a `freeze` run is its *Leaving with the merge* section, which
  `hand-off` follows where the project sets `## Frozen tests`; it is freeze's
  act, never a carve-out. Every other phase treats them as read-only — not `tdd`, not a `/simplify` or shape finding, not a fix
  in the review round may edit, move or delete one. Nor `land`: a conflict it
  meets in a frozen file is never mechanical. It is a disagreement about
  behaviour, which `/kit:resolve-conflict` puts to the person, and unattended
  parks.

## The hand-back

Your last message is the **phase hand-back**, and it is the only part of your
run that reaches the orchestrating session — so it carries the outcome, never
the work. In one of four forms:

```
phase: <id>
status: done
<each output the phase file's "Hand back" names, one per line>
```

```
phase: <id>
status: gate
question: <what the person should see, with the evidence they decide on>
options: <each answer, as the person should read it>
conversation: <kit:design <n> | /kit:walkthrough <n> | kit:reshape <pr> | kit:resolve-conflict <pr>, only where the answer is one>
```

```
phase: <id>
status: parked
bin: <the bin kit:park put it in>
comment: <the park comment's URL>
reason: <one line>
```

```
phase: <id>
status: failed
reason: <what failed, at which step, and the state it left>
```

No per-step narration, no tool output, no file contents beyond what an output
names. A person reading the orchestrator's transcript finds this and not your
work.
