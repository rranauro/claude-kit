---
name: visual-review
description: "Assess someone's pull request for a reviewer in one Gist-first page: the gist, the issue's acceptance criteria rated met/partial/missed, graded evidence, code-shape flags, whether automated reviews were addressed, whether the description matches the code, reversibility, and advice that starts at no human needed and names each trigger that says one must look — and, attended, probes a code-only suspicion in the PR's worktree. Use when asked to review, assess, or triage a PR, or to decide whether a PR needs a human to look before it is approved."
metadata:
  credits:
    - skill: pr
      author: Matt Pocock
      url: "https://github.com/mattpocock/skills/blob/a7d038f/skills/engineering/pr/SKILL.md"
license: MIT — Copyright (c) 2026 Matt Pocock (LICENSE); changes Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

The reviewer's side of `visual-pr`. Builds the same read from the diff and the linked issue, whatever the description says — and ends in **advice**: no human needs to look further, unless a trigger below says why one must.

**The human reviewer owns Approve and Merge; the PR's author owns its quality.** The advice is advice only. It approves nothing, and an automated reviewer recommending "Approve" is not a reason either way.

**You are not a fixer, and you do not post.** Every finding is a pointer for the reviewer to look at. Never edit the PR's code, push to its branch, comment, or submit a review. The one exception is the probe's screenshots, which *Post the probe* sends, and only after the reviewer says yes.

## Gather

Read everything before writing anything:

- **The PR** — `gh pr view <n> --json number,title,author,headRefOid,baseRefName,additions,deletions,body,files,closingIssuesReferences`,
  then `gh pr diff <n>`.
- **The linked issue's body**, not just its number. Its acceptance criteria are the lens. If
  it has no AC section, use its stated requirements and say the criteria are implicit.
- **CI at HEAD** — `gh pr checks <n>`.
- **Automated reviews** — the reviews, their commit, every review thread with its resolved
  state and replies, the PR's comments, and its head commit, in one GraphQL call:

  ```bash
  gh api graphql -f query='query{repository(owner:"<owner>",name:"<repo>"){pullRequest(number:<n>){
    reviews(first:30){nodes{author{login} state submittedAt commit{oid}}}
    reviewThreads(first:100){nodes{isResolved isOutdated path line
      comments(first:10){nodes{author{login} body createdAt}}}}
    comments(last:50){nodes{body updatedAt}}
    commits(last:1){nodes{commit{oid committedDate}}}}}}'
  ```

  A Claude review is the PR comment carrying `<!-- claude-pr-review -->`. **Only each
  reviewer's latest review counts** — one a later review from the same reviewer superseded
  says nothing about HEAD. Compare that latest review's commit with HEAD: a review of an
  earlier commit did not see the fixes after it.
- **Which reviewers the project runs** — its `## Review sources` section, found as
  `kit:project-rules` says: `copilot`, `claude-review`; absent, both. A source it does not
  declare is **not run**, and its absence is no trigger. A declared source with no review
  is **missing**.
- **The project's own triggers**: its `## Review triggers` section, found as
  `kit:project-rules` says. Read it **from the branch the PR targets**, never the PR's head,
  so a PR cannot change the triggers it is judged against. That branch is the PR's
  `baseRefName`, not the project's default: `git fetch origin <baseRefName>`, then read
  each tracked rules file through
  `${CLAUDE_PLUGIN_ROOT}/scripts/base-show.sh origin/<baseRefName> <path>`. Each bullet is
  one trigger in the project's words, and may end `— cleared by: <spec>`. A base that was
  read and has no such section means there are no project triggers. A base that could not
  be fetched or read is a different case, and it is not the same as an absent section.
- **The author's closed review round** — from the comments that call returned, the latest
  opening on `<!-- kit-review-closed -->`, and the `<!-- kit-review-left -->` block at the top of the
  body if there is one. Its per-item lines are the author's decision on every automated
  finding, each tagged with its source and outcome. Read them as the record; do not
  re-triage the findings yourself.
- **Screenshots** — download each `user-attachments` image from the description into the
  scratchpad and look at it:
  `curl -sL -H "Authorization: token $(gh auth token)" -o shot1.jpg <url>`.
  Judge it against the criteria, not against the caption.

## Verify cheaply

Where a claim can be checked by reading code — a comment saying input is sanitized, a guard
said to cover a path — read it and say it holds or doesn't. Where it can only be settled by
running the app, tag it `[suspected-from-code]` and give it a Walkthrough step. Cite
`file:line` at the PR's HEAD, not at `main`.

## Probe

Settle a suspicion by running the app — attended only, since `kit:worktree-conventions`
*The worktree's server* boots only for a person who is there. Unattended, every suspicion
keeps its Walkthrough step.

**Probe only what is still suspected:** each `[suspected-from-code]` finding the author's
screenshots don't already settle. If none are left, skip this section.

**Boot the PR's head once**, for every suspicion. Make its worktree as `/kit:start-review`
`create-worktree` does, and make its server answer as *The worktree's server* says. Reuse a
worktree already on disk only when its HEAD is the PR's `headRefOid` and `git status` is
clean; otherwise the probe is unavailable, naming which, because screenshots of an older
revision are evidence about a PR that no longer exists.

**If it answers**, exercise each suspicion against it and capture what the page shows,
**locally only** — nothing reaches GitHub before *Post the probe*'s yes. Capture with the
project's `## Screenshot capture` `capture` line, else `capture-page.sh`, each as
`kit:visual-pr` *Screenshots* says, and read each image as it says. A `pr-screenshots` skill
uploads as it captures, so the probe does not use one. Each suspicion is then:

- **Reproduced** — a Probe findings trigger, its screenshot named in **Found at**, with a
  drafted author comment.
- **Cleared** — kept in the Triggers table as cleared, the screenshot named in **Cleared by**.
- **Inconclusive** — the capture cannot show it. It keeps its Walkthrough step.

**If it does not answer**, decide once whose failure it is, because only one the PR causes
is the author's:

- **Try the base** for any boot failure — `not-answering`, `not-started`, a migration, build
  or seed error — even in a file the diff changes, since an existing step can fail for want
  of the reviewer's credentials. Make a `pr-<n>-base` worktree from `origin/<baseRefName>`,
  the PR's own target, as `kit:start-ticket` `create-worktree` and `wire-worktree` do, and
  make its server answer the same way — never in the main checkout, which is the reviewer's
  own work.
- **The PR's** — the base boots where the PR did not. One Probe findings trigger, quoting
  the failing step, with a drafted author comment.
- **Probe unavailable** — the base fails too, or the record is `no-remove`, or there is no
  server or capture path. A line for the reviewer only: no trigger, no author comment, and
  every suspicion keeps its Walkthrough step.

**Author comments are drafts**, each framed as `/kit:start-review` `assess-only` frames a
question, under **Author comments** on the page. The reviewer pastes them if they choose.

**Leave the worktrees standing.** Removing them is the reviewer's call: ask about
`pr-<n>-review`, and `pr-<n>-base` if one was made, as `/kit:start-review` `teardown` asks.

## Template

```markdown
# Visual Review — #<pr> <title>

**Advice:** HITL required to approve: <No | Yes> · Author's evidence supports the review: <Yes | No>
<one line: why no further look is needed | <n> triggers, listed under Triggers>
<only if a probe was unavailable: "Probe unavailable — <reason>">
<author> · <+adds/−dels> · HEAD `<sha>` · CI <green | red | pending> · Fixes #<issue>

## Triggers

| # | Trigger | Found at | Flips | Cleared by |
|---|---|---|---|---|
| 1 | <what it is> | <`file:line`, check, review item, or section> | HITL / evidence / both | <outcome from *Proving a clearing spec*, probe screenshot, or —> |

## Gist

<2–4 sentences>

<optional: one diff-sketch, call tree, or file tree>

## Acceptance Criteria

**<n> met · <n> partial · <n> missed** — criteria are <explicit | implicit>; <clear | ambiguous: which, and how the PR read it>

| # | Criterion | Status | Proven by |
|---|---|---|---|
| 1 | <criterion, in the issue's words> | met / partial / missed | <screenshot n, spec name, or "nothing"> |

## Evidence — <Strong | Adequate | Weak | None>

**Screenshots: <grade>** · <n> images
<one line per gap>

**Specs: <grade>** · <passing at HEAD | failing | not run>
<one line per criterion with no load-bearing spec>

## Code Shape

| Kind | New or changed | Closest analogue | Consistent? |
|---|---|---|---|
| <model / service / action / controller / serializer / job> | `<Class#method>` | `<existing class>` | yes / no: <how> |

**Flags to look at** — pointers for the reviewer, not fixes:
- **<count name>** `<file:line>` — <what was seen> · <the caller it costs, or the change it makes harder>

## Automated Reviews

| Reviewer | Latest review | Findings | Round outcomes | At HEAD? |
|---|---|---|---|---|
| <each declared source> | `<sha>`, or missing | <n> | <n fixed / n left for the person / n dropped / n false positive> | yes / no |

<one line per finding left for the person, or with no line in the round>
<each source the project does not run: "<source>: not run">

## Description Check

Does the PR description match what the code does?

- **Unstated:** <behaviour the code changes that the description does not mention>
- **Unsupported:** <a description claim the code or evidence does not back>
- **Out of scope:** <changes the issue did not ask for>
- **Checked, holds:** <a claim you verified>

## Reversibility

**Undo:** <easy | costly | one-way> — <confirmed | generated | disputed: author said X>
<what undoing it takes in production>

**Blast Radius:** <one word> — <who is hit if it is wrong, and how it shows up>

## Walkthrough

1. <step> → settles <finding>

## Author comments

<one drafted question per Probe findings trigger>
```

## Sections

Skip preambles and keep prose brief. Write for a reviewer who reads only the advice and the
Gist. Use the domain's nouns from `docs/Dictionary-of-Nomenclature.md`. Drop a bullet or row
that has nothing in it rather than writing "none" in each.

### Advice

Two questions, each with a fixed starting answer:

- **Is HITL required to approve?** Starts at **No**.
- **Does the author's evidence support the review?** Starts at **Yes**.

Any uncleared trigger flips the question its family names, and the advice lists every
trigger found — not the worst, every one.

With no uncleared triggers, say no further look is needed, and why in one line: the inputs
that were present at HEAD and what each showed. "Looks fine" is not a why. A reviewer who
reads only this line should know what the automation was trusted on.

### Triggers

Each trigger names what it is and where it was found. Its family decides what it flips:
evidence gaps flip evidence, every other family flips HITL.

**Missing inputs.** A missing input is never a silent pass — the absence of the thing that
would have raised a trigger is a trigger, and no spec clears it.

- No linked issue, or one with no acceptance criteria — criteria read as implicit still
  trip it.
- A declared review source is missing, its latest review is not at HEAD, or it errored. No
  `<!-- kit-review-closed -->` round at all is one.
- CI red or pending at HEAD.
- The PR's base branch could not be fetched or read, so the project's own triggers are
  unknown.
- HEAD moved since the closed round — the head commit's `committedDate` later than the
  round comment's `updatedAt`, not its creation, since an attended re-run edits it in
  place.

**Evidence gaps.**

- A criterion with no load-bearing spec and no screenshot.
- A criterion rated **partial** or **missed** — this one flips HITL as well.
- A visible change without screenshots that match it.
- A spec deleted or skipped by the diff.
- A description claim nothing backs — Description Check's **Unsupported**.

**Shape questions.**

- A new member with a single caller.
- A new object where an existing analogue exists — Code Shape's **Consistent? no**.

**Risk surfaces.**

- An irreversible change — Reversibility's **costly** or **one-way**.
- Security-shaped code: authorization, authentication, input reaching a query, a shell,
  or a template, secrets, or a widened exposure.

**Disagreement.**

- A `left for the person` line in the author's closed round, written to the body or not.
  One tagged with two sources is the **stronger signal**. The round's other outcomes,
  as `/kit:review-copilot` Step 3 names them, trip nothing — they are decisions the round
  already recorded.

**Probe findings.**

- A suspicion the probe reproduced.
- A boot failure the probe found to be the PR's.

**Project rules.** Each `## Review triggers` bullet the diff meets, judged by reading the
diff as the kit's triggers are. In **Trigger**, quote the rule and name the file it came
from. Each one flips HITL.

- **A bullet that names a spec is cleared only by that spec**, and only when the spec is
  present at HEAD and load-bearing for the case the rule describes. Another spec does
  not clear it, however load-bearing. A bullet that names no spec is cleared as the
  kit's triggers are.
- **A project trigger only adds.** A bullet that would remove, soften or override one of
  the kit's triggers is not applied. Name it under the table as skipped, and say why.

**A trigger is cleared only by an example `kit:rails-load-bearing-specs` calls load-bearing
for the case the happy path doesn't need** — the forbidden actor, the hostile input, the
second run of a backfill. Reading picks the candidate; *Proving a clearing spec* below
decides it. Write the spec and its outcome in **Cleared by**; a cleared trigger stays in the
table, so the reviewer sees what was trusted and what was not. A suspicion the probe cleared
stays in the table the same way, naming its screenshot.

### Proving a clearing spec

A spec that the base branch's code also passes was never testing the change, however well it
reads. So run each example offered in **Cleared by** against the code the PR changed. None
offered, nothing is built.

**Only with CI green at HEAD.** That green is the half of the proof that says the example
passes with the change; red or pending is already a missing-input trigger, so run nothing.

**Never in the PR's branch, its review worktree, or the reviewer's checkout.** The run gets
a throwaway checkout of its own. `<base>` is the PR's `baseRefName` and `<head>` its
`headRefOid`, both from Gather:

1. `git fetch origin <base> pull/<n>/head` — one fetch, and the second refspec reaches a
   fork's head too. Then `git merge-base origin/<base> <head>`: the base the PR's diff is
   taken against. Not the base's tip — a change landed there since could fail the example
   and pass for proof.
2. `git worktree add --detach <proof> <merge-base>`, where `<proof>` is
   `.claude/worktrees/pr-<n>-base-proof-<random suffix>` — a path no other review of the
   same PR holds. Detached, so no branch is created. Lease it at once,
   `git worktree lock --reason "$(${CLAUDE_PLUGIN_ROOT}/scripts/worktree-reclaim.sh --lease <n>)" <proof>`:
   a clean checkout being wired looks free to a concurrent reclaim sweep, and the stamp is
   what lets a lease left by a dead run expire. Then wire it as `kit:start-ticket`
   `wire-worktree` says, or the runner cannot start.
3. Lay the PR's test changes over it, deletions and renames included:
   `git -C <proof> diff --binary <merge-base> <head> -- <test dirs> | git -C <proof> apply`,
   with `<test dirs>` the project's test directories. The example and its support files are
   the PR's; everything else is the base's.
4. Run the offered examples by name, with the test command `/kit:commit` Step 3 resolves.
   Never a directory, never the suite.
5. Always, and before diagnosing any error — but only for a `<proof>` step 2 created, never
   a path it failed to add: `git worktree unlock <proof>`,
   `git worktree remove --force <proof>`, then clear anything still at the path as
   `kit:worktree-conventions` *The sweep rule* says.

Read each example's result:

| At the base | **Cleared by** | The trigger |
|---|---|---|
| Fails on an expectation, over the base's behaviour | **proven** — `<spec>` | cleared |
| Passes | **not load-bearing** — `<spec>` passes against the base | stands |
| Errors on a constant, file, factory or migration only the PR adds — outside an expectation, or wrapped by a matcher such as `not_to raise_error` | **cannot run against the base** — `<spec>`: `<the error>` | stands |
| The runner never started — wiring, database, a missing tool | **not proven, runner unavailable** — `<spec>`: `<why>` | stands |
| Not run — CI not green at HEAD | **not proven, CI not green at HEAD** — `<spec>` | stands |

Read the failure's cause, not only its kind: an expectation that failed because PR-only code
is missing never exercised the base's behaviour — it cannot run against the base, and is
never proven.

### Gist

Name the core data structure, payload, or migration — or say there is none. If the change is
mostly UX, name the objective. A visual only when it makes the point faster than prose: a
`diff` sketch of the methods that changed, or a call tree.

### Evidence

Grade screenshots and specs separately; the heading takes the lower.

- **Strong** — every criterion proven: a screenshot for each visible one, a load-bearing spec
  for each behavioural one, passing at HEAD.
- **Adequate** — the key criteria proven; each gap named and low-risk.
- **Weak** — a key criterion unproven, screenshots that don't match the criteria, or specs
  that only pass: nothing would fail if the criterion broke.
- **None** — no screenshots on a UX change, or no specs on a behaviour change.

A non-visual change grades Screenshots `n/a`, not None. A spec is load-bearing when it would
fail if the criterion broke — see `kit:rails-load-bearing-specs` when the call is close.

### Code Shape

List each new or changed model, service, action, controller, serializer, job, and helper.
Name its closest existing analogue, and say whether it is built the same way. Placement is
the author's call; inconsistency with the analogue is what to report.

Then flag what will be hard to maintain. These are `kit:rails-codebase-design`'s §2 counts
and one §1 property, under the axis's own names:

- **First-parameter receiver** — a class method whose first argument is the record it
  operates on: an instance method that never moved onto the instance. Worst with one caller.
- **Hidden instance** — a class method that builds an instance and calls it once, while that
  instance exposes something its callers now cannot reach.
- **Method names are declarative** (§1), broken — a long name narrating what the method does instead of what it
  returns: `build_preview_string`, not `preview`.
- **Fixed-key hash** — a method returning a hash whose keys are literal: a domain object that
  was never named, and cannot be tested as a type.
- **Keyed lookup handed out raw** — a caller digging into a returned hash by a key it builds or
  knows.
- **Duplicated answer** — a rule the app already defines, restated.
- **Unheld namespace** — behaviour filed under the data it reads rather than the caller it
  serves.

Not a flag: a serializer's or presenter's output hash (it is the format), framework
conventions, a length limit on its own. Every flag must name the caller it costs or the
change it makes harder; one that can name neither is dropped.

### Automated Reviews

Take each finding's outcome from its line in the closed round rather than judging it
again: a `false positive` or `dropped` outcome stays as the round recorded it. A `fixed` line
is a claim — confirm it in the diff, and a fix that is not there is a Disagreement trigger.
A finding with no line in the round arrived after it closed, and is open. Say whether each
declared reviewer's latest review saw HEAD.

### Description Check

Compare the description and code comments with what the diff does. The unstated change is
the most valuable finding here: a behaviour change the description never mentions is the one
a reviewer cannot know to look for.

### Reversibility

`easy` (a revert, a flag, or a small follow-up fixes it), `costly` (undoable but hard to
deploy and harder to back out — an index on a large table), or `one-way` (dropped or
rewritten data, a backfill, a notification already sent, an external system told). With a
migration, one-way unless its `down` restores the data. Mark it `confirmed` when the
description said the same, `generated` when it said nothing, `disputed` when you disagree.

### Walkthrough

Only steps that settle an uncleared trigger or a finding above, each naming it — a
`[suspected-from-code]` finding always gets one, unless the probe settled it. "None — automation covers it." when the
advice has no uncleared triggers. To walk
the steps, the user runs `/start-review` or `/walkthrough`; name them and pause, never invoke.

## Output

Read the `## Visual PR and review output` section of the project's rules, found as
`kit:project-rules` says:

```markdown
## Visual PR and review output
- Format: html (the .md is always kept)
- Location: docs/reviews/pr-<n>/
```

- **Format** — `markdown` or `html`, `markdown` when the section does not say. Always write
  `visual-review.md`. With `html`, also render a preview beside it and open it:
  `python3 -I <this skill's base directory>/scripts/render_html.py <location>/visual-review.md`.
- **Location** — the review output `kit:working-files` resolves, with `<n>` the PR number.
  It must resolve inside a project directory, never the monorepo root.

A missing section is not a question, attended or not: ask nothing.

Then relay the advice line and each uncleared trigger in chat, one line each, with the file path. Don't repeat the page.

### Post the probe

If the probe reproduced or cleared anything, ask once:

> "Post the probe's screenshots on #<n>?"

The default is no. On yes, upload the images as `kit:visual-pr` *Screenshots* says, then
post one comment whose first line is `<!-- kit-probe -->`, each image captioned with the
suspicion it reproduced or cleared — on a PR in a repo other than the session's, worded as
`kit:writing-tickets` *Writing into another repo* says:

```
gh pr comment <n> --body-file <the comment>
```

Leave out unavailable probes and author comments. With nothing to upload through, post
nothing and give the local paths, as that section says.
