---
name: visual-review
description: "Assess someone's pull request for a reviewer in one page whose first line is the advice — trust automation, or requires investigation — taken from three independent votes by criteria-reviewer, stakes-reviewer and shape-reviewer, with each investigate reason naming the agent it came from and, on the page, the walkthrough step that settles it; below them, non-voting context — the gist, whether the description matches the code, graded evidence, and whether automated reviews were addressed — and, attended, a probe of a code-only suspicion in the PR's worktree. On a colleague's PR, findings are drafted as questions to the author. Use when asked to review, assess, or triage a PR, or to decide whether a PR needs a human to look before it is approved — and headless, when `pr-review.sh` runs the review a PR gets as it opens."
metadata:
  credits:
    - skill: pr
      author: Matt Pocock
      url: "https://github.com/mattpocock/skills/blob/a7d038f/skills/engineering/pr/SKILL.md"
license: MIT — Copyright (c) 2026 Matt Pocock (LICENSE); changes Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

The reviewer's side of `visual-pr`. It does not judge the PR itself: three agents do, each in
a fresh context and each blind to something this skill reads, and the **advice** is theirs.
Everything this skill reads that an author wrote — the body, the closed round, the
screenshots — is context for the reader.

**The human reviewer owns Approve and Merge; the PR's author owns its quality.** The advice is advice only. It approves nothing.

**You are not a fixer, and you do not post.** Every finding is a pointer for the reviewer to look at. Never edit the PR's code, push to its branch, comment, or submit a review. The one exception is the probe's screenshots, which *Post the probe* sends, and only after the reviewer says yes.

## Gather

**Launch the votes first** — *Vote* below — as soon as `gh pr view` names the linked issue,
and gather the rest while they run. Nothing gathered here reaches an agent, and it is read
for the non-voting context alone. Read all of it before writing anything:

- **The PR** — `gh pr view <n> --json number,title,author,headRefOid,baseRefName,additions,deletions,body,files,closingIssuesReferences`,
  then `gh pr diff <n>`, and `gh api user -q .login` beside it for *A colleague's PR*.
- **The linked issue's body**, not just its number — the Evidence grades read its acceptance
  criteria. If it has no AC section, use its stated requirements and say the criteria are
  implicit.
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
- **Which reviewers ran** — Copilot by the project's `## Review sources` section, found
  as `kit:project-rules` says: listed, or no section, it is expected; a section without
  it means **not run**. The Claude review by the PR alone, whatever the section says: a
  review that started stamps the PR with a comment opening on
  `<!-- claude-pr-review-started -->`, which the review replaces when it lands. In the
  comments that call returned, a standing stamp with no review means **missing**, and
  neither means **not run**. An expected source with no review is **missing**.
- **The author's closed review round** — from the comments that call returned, the latest
  opening on `<!-- kit-review-closed -->`, and the `<!-- kit-review-left -->` block at the top of the
  body if there is one. Its per-item lines are the author's decision on every automated
  finding, each tagged with its source and outcome. Read them as the record; do not
  re-triage the findings yourself.
- **Screenshots** — download each `user-attachments` image from the description into the
  scratchpad and look at it:
  `curl -sL -H "Authorization: token $(gh auth token)" -o shot1.jpg <url>`.
  Judge it against the criteria, not against the caption.

## Vote

Launch the three through the **Agent tool**, all in one message so they run at once, and
**wait for all three to return** before writing the page — the Agent tool returns when the
work is launched, not when it is done. **Pass none of them a model**; each pins its own.

| Agent | Give it |
|---|---|
| `kit:criteria-reviewer` | the PR number and its linked issue's number |
| `kit:stakes-reviewer` | **the PR number alone**, with the repository and remote below — anything more in its message voids its vote |
| `kit:shape-reviewer` | the PR number |

**Where the caller named the PR's repository and the remote that holds it, give both to
every agent as well**, as `repo <owner/name>, remote <name>` — headless always does.

Each agent states what it must never read; that blindness is the point of asking it.

Read each one's vote:

- **`criteria-reviewer`, `stakes-reviewer`** — their `**Vote:**` line, and for investigate,
  the reasons and where they point.
- **`shape-reviewer`** — it hands back a review, not a vote, because `kit:ticket-loop` posts
  that review as written. **Investigate where `kit:shape-review` says the comment holds
  the PR**, and nowhere else — it states the rule once, so the pass before the PR and
  this vote reach the same decision on the same head. Where a strong candidate is the
  reason, quote its `**Strong candidate:**` line, so the person at the hold reads which
  move it is and what settles it. Anything else votes trust automation, a contested
  finding with no strong candidate, `**Not judged:**` lines and questions for the
  author included.
- **An agent that failed, or handed back nothing a vote can be read from, votes
  investigate**, its reason that the pass failed and why. A missing judgment is never a
  silent pass.

**The advice is requires investigation when any one vote is investigate, and trust
automation otherwise.** Nothing else moves it — not CI, not Copilot, not the evidence, not
the probe.

## Verify cheaply

Where a claim can be checked by reading code — a comment saying input is sanitized, a guard
said to cover a path — read it and say it holds or doesn't. Where it can only be settled by
running the app, tag it `[suspected-from-code]` and give it a walkthrough step. Cite
`file:line` at the PR's HEAD, not at `main`.

## Probe

Settle a suspicion by running the app — attended only, since an unattended pass boots
the worktree's server for `kit:visual-pr` capture alone (`kit:worktree-conventions` *The
worktree's server*). Unattended, every suspicion keeps its walkthrough step.

**Probe only what is still suspected:** each `[suspected-from-code]` finding — the
`criteria-reviewer`'s and *Verify cheaply*'s — that the author's screenshots don't already
settle. If none are left, skip this section.

**Boot the PR's head once**, for every suspicion. Make its worktree as `kit:worktree-conventions`
*A review worktree* says, and make its server answer as *The worktree's server* says. Reuse a
worktree already on disk only when its HEAD is the PR's `headRefOid` and `git status` is
clean; otherwise the probe is unavailable, naming which, because screenshots of an older
revision are evidence about a PR that no longer exists.

**If it answers**, exercise each suspicion against it and capture what the page shows,
**locally only** — nothing reaches GitHub before *Post the probe*'s yes. Capture with the
project's `## Screenshot capture` `capture` line, else `capture-page.sh`, each as
`kit:visual-pr` *Screenshots* says, and read each image as it says. A `pr-screenshots` skill
may upload as it captures, so the probe does not use one. Each suspicion is then:

- **Reproduced** — a Probe row, its screenshot named, with a drafted author comment.
- **Cleared** — a Probe row as cleared, its screenshot named.
- **Inconclusive** — the capture cannot show it. It keeps its walkthrough step.

**The probe reports; it does not vote.** A reproduction is the strongest thing on the page,
so write it where the reader cannot miss it.

**If it does not answer**, decide once whose failure it is, because only one the PR causes
is the author's:

- **Try the base** for any boot failure — `not-answering`, `not-started`, a migration, build
  or seed error — even in a file the diff changes, since an existing step can fail for want
  of the reviewer's credentials. Make a `pr-<n>-base` worktree from `origin/<baseRefName>`,
  the PR's own target, as `kit:start-ticket` `create-worktree` and `wire-worktree` do, and
  make its server answer the same way — never in the main checkout, which is the reviewer's
  own work.
- **The PR's** — the base boots where the PR did not. One Probe row, quoting the failing
  step, with a drafted author comment.
- **Probe unavailable** — the base fails too, or the record is `no-remove`, or there is no
  server or capture path. A line for the reviewer only: no row, no author comment, and
  every suspicion keeps its walkthrough step.

**Author comments are drafts**, each framed as *A colleague's PR* frames a question, under
**Author comments** on the page. The reviewer pastes them if they choose.

**Leave the worktrees standing.** Removing them is the reviewer's call: ask about
`pr-<n>-review`, and `pr-<n>-base` if one was made, as *A review worktree* asks.

## A colleague's PR

Attended only — *Headless* drafts no questions. **Whose PR is it?** Compare its author with
the login *Gather* read. A login that cannot be resolved counts as a colleague's, because the
wrong answer on that side is a question left undrafted rather than a comment on someone
else's work.

On a colleague's PR the pass is unchanged; only the addressee differs — the author, who is
the subject-matter expert.

- **Every finding the reviewer may raise with the author is drafted as a question** under
  **Author comments** — each investigate reason, each `[suspected-from-code]` finding the
  probe did not clear, and each the probe reproduced. A question leaves the author room to
  acknowledge it, defer it as out of scope, or ignore it; state a defect plainly only where
  it is a degenerate case they genuinely should fix. One or two sentences each, no tables
  or heavy markup, so the reviewer can paste one straight into the review box.
- **Hold to the PR's intent** — its description and the criteria of the issue it closes. A
  concern outside it is at most a one-line question: a mature codebase has latent problems,
  and raising them here drowns the ones that matter.
- **Never fact-check the author's setup** or invent a click path beside theirs. An error in
  their setup is the reviewer's to work around quietly, not to pin on them.
- **Never hand its automated comments to `kit:review-copilot`**, which applies what it
  verifies and pushes the branch — the rule at the top of this skill still holds.

## Template

```markdown
**Advice:** <trust automation | requires investigation> — #<pr> <title>
<one line: what each agent judged and why none asked for a look | <n> reasons, in the votes below>

| Agent | Vote | Why | Where to look |
|---|---|---|---|
| criteria-reviewer | trust automation / investigate | <its reason, or —> | <`path:line`, criterion, or —> |
| stakes-reviewer | … | … | <`path:line`, the trigger quoted, the migration, or —> |
| shape-reviewer | … | … | <the finding's `path:line`, or —> |

**To settle it:**

1. <where: the page and URL in the running app, else the `path:line` or criterion> — <what to do> — <what you see if it is unfounded> → settles <reason or finding>

<author> · <+adds/−dels> · HEAD `<sha>` · CI <green | red | pending> · Fixes #<issue>
<only if a probe was unavailable: "Probe unavailable — <reason>">

## Criteria — criteria-reviewer

<its comment, as handed back, without the marker line>

## Stakes — stakes-reviewer

<its report, as handed back>

## Shape — shape-reviewer

<its review, as handed back, without the marker line>

## Probe

| # | Suspicion | Outcome | Screenshot |
|---|---|---|---|
| 1 | <the suspicion, and whose> | reproduced / cleared / inconclusive / the PR's boot failure | <path, or —> |

---

**Non-voting context** — informs the reader; never changes the advice.

## Gist

<2–4 sentences>

<optional: one diff-sketch, call tree, or file tree>

## Description Check

- **Unstated:** <behaviour the code changes that the description does not mention>
- **Unsupported:** <a description claim the code or evidence does not back>
- **Out of scope:** <changes the issue did not ask for>
- **Checked, holds:** <a claim you verified>

## Evidence — <Strong | Adequate | Weak | None>

**Screenshots: <grade>** · <n> images
<one line per gap>

**Specs: <grade>** · <passing at HEAD | failing | not run>
<one line per criterion with no load-bearing spec>

## Automated Reviews

| Reviewer | Latest review | Findings | Round outcomes | At HEAD? |
|---|---|---|---|---|
| <each expected source> | `<sha>`, or missing | <n> | <n fixed / n left for the person / n dropped / n false positive> | yes / no |

<one line per finding left for the person, or with no line in the round>
<each source that did not run: "<source>: not run">
<"HEAD moved since the closed round", when it has>

## Author comments

<one drafted question per reproduced suspicion or boot failure the probe found to be the PR's — and on a colleague's PR, per finding *A colleague's PR* names>

---

<sub>kit commit `<the kit commit, as *Output* resolves it>` (unconfirmed)</sub>
```

## Sections

Skip preambles and keep prose brief. Write for a reviewer who reads only the advice and the
votes table. Use the domain's nouns from `docs/Dictionary-of-Nomenclature.md`. Drop a bullet,
row or section that has nothing in it rather than writing "none" in each — the Probe section
included, when nothing was probed.

### Advice

**The first line is the advice** — no title above it, and the PR's details below the
votes — and every investigate reason sits in the votes table with the agent it came from,
followed by the walkthrough steps that settle it. With trust automation, say in one line
what each agent judged, so a reviewer who reads only that line knows what the automation was
trusted on. "Looks fine" is not a why.

### Walkthrough steps

They sit in the advice, under **To settle it:**, because a reviewer who stops at the votes
is the one who needs them, and every step exists to settle a vote or a suspicion. Write:

- **One step for each investigate reason** in the votes table, naming it, and one for each
  `[suspected-from-code]` finding the probe did not settle.
- **Each step as specific as the review can make it** — where to go (the page and URL in
  the running app, the worktree's address where the project declares one, else the
  `path:line` or criterion the reason points at), what to do there, and what the reviewer
  sees if the reason is unfounded. A reason the running app cannot settle — a shape
  candidate, a failed agent — gets a step saying what to read and which answer settles it.

When the advice is trust automation and nothing is suspected, write no walkthrough steps
and no **To settle it:** line; the votes table runs straight into the details line.

To walk the steps, the user runs `/kit:walkthrough <issue>` on their own PR that closes one.
On a colleague's PR, or one that closes no issue, they walk the steps directly in the review
worktree, since `/kit:walkthrough` needs an issue and writes to it. Name the way and
pause, never invoke.

### The agents' sections

Each as it was handed back, under its own heading, marker line dropped. Do not summarise,
re-rate, or reconcile them: three judgments reached apart are the point, and an edit here
puts back the single judge the votes replaced. Where two disagree, both stand.

### Gist

Name the core data structure, payload, or migration — or say there is none. If the change is
mostly UX, name the objective. A visual only when it makes the point faster than prose: a
`diff` sketch of the methods that changed, or a call tree.

### Description Check

Compare the description and code comments with what the diff does. The unstated change is
the most valuable finding here: a behaviour change the description never mentions is the one
a reviewer cannot know to look for.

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

### Automated Reviews

Take each finding's outcome from its line in the closed round rather than judging it
again: a `false positive` or `dropped` outcome stays as the round recorded it. A `fixed` line
is a claim — confirm it in the diff, and say so where a fix is not there.
A finding with no line in the round arrived after it closed, and is open. Say whether each
expected reviewer's latest review saw HEAD.

**HEAD moved since the closed round** when the head commit's `committedDate` is later than
the round comment's `updatedAt` — not its creation, since an attended re-run edits it in
place. Say so here.

## Output

Read the `## Visual PR and review output` section of the project's rules, found as
`kit:project-rules` says:

```markdown
## Visual PR and review output
- Format: html (the .md is always kept)
- Location: docs/reviews/pr-<n>/
```

- **Format** — `markdown` or `html`, `markdown` when the section does not say. Always write
  `visual-review.md`. With `html`, also render a preview beside it:
  `python3 -I <this skill's base directory>/scripts/render_html.py <location>/visual-review.md --pr <n>`.
  On macOS that command opens the preview itself, so do not open it again; elsewhere, open
  the path it prints. `--pr` leads the browser tab's title with the PR number, so several
  open reviews tell apart.
- **Location** — the review output `kit:working-files` resolves, with `<n>` the PR number.
  It must resolve inside a project directory, never the monorepo root.

A missing section is not a question, attended or not: ask nothing.

**The page always ends on the kit commit**, the one line that names which copy of the kit
wrote it. Take it from `git -C "${CLAUDE_PLUGIN_ROOT}" rev-parse HEAD` — the commit the kit
was merged at — and write it verbatim, or `unknown` where git cannot answer; the page is
written anyway, stamp and all. The stamp is unconfirmed, and says so: a copy with no `.git`
of its own reports whatever repository encloses it, so the developer reading the page
confirms it. The HTML preview renders from the Markdown, so it ends on the same line.

Then relay the advice line and each investigate reason in chat, one line each with the agent it came from, and the file path. Don't repeat the page. Put no hold on the PR, whatever the advice: the person decides whether to hold it after reading the page.

### Post the probe

If the probe reproduced or cleared anything, ask once:

> "Post the probe's screenshots on #<n>?"

The default is no. On yes, post one comment whose first line is `<!-- kit-probe -->`, each
image referenced by its local path on a line of its own and captioned with the suspicion it
reproduced or cleared, and attach every image with the post — `gh` uploads each one and
rewrites its reference. In a repo other than the session's, the comment follows
`kit:writing-tickets` *Writing into another repo*.

```
gh pr comment <n> --body-file <the comment> --attach <image> [--attach <image> …]
```

Leave out unavailable probes and author comments. If the post fails, or an image's
reference comes back unrewritten, give the person the local paths.

## Headless

`pr-review.sh` runs this skill in a session with nobody in it — the review that fires
when a PR opens, and every other run of that script — and hands it an `## Arguments`
block naming the PR, its repository, the remote it fetched the PR's base and head from, and
a footer. That session's whole output is one
comment, which the script posts or saves; `kit:review-copilot` then reads it as the
round's Claude review. What changes:

- **Gather only what the votes need**: `gh pr view <n> --repo <repo> --json number,title,headRefOid,closingIssuesReferences`,
  for the title, the head the votes judge, and the issue `criteria-reviewer` is given.
  The non-voting context is not written — at PR open no automated review or closed round
  exists to report on, and none of it moves the advice.
- **Vote exactly as *Vote* says.** A headless session that ends before all three return
  posts no review at all.
- **Then read `headRefOid` again.** Each agent resolves the head for itself, so a push
  while they ran can leave the votes judging different revisions. If it moved since
  Gather, the advice is requires investigation, its reason that the head moved from
  `<gathered sha>` to `<new sha>` while the votes ran. The heading names the gathered SHA
  either way.
- **No probe, no file, no post, and no question.** Do not write the page, render it, or
  ask about screenshots. The script delivers.
- **A contested finding goes out as a lead too, held or not.** Where the shape vote's
  review carries a heading ending `— contested`, open the final message with that review
  exactly as handed back, its `<!-- kit-shape-review -->` marker line included, then the
  comment below. The script posts the block as its own marked comment and labels the PR
  `kit-shape-lead`, so `kit:improve-codebase-architecture` finds the alternatives
  whichever way the vote went and decides whether any is worth pursuing. Without a
  contested finding, emit no block.
- **Your final message is the comment**, and nothing else — no preamble, no closing
  remark, no surrounding fence — except that block ahead of it. It is *Template* from the **Advice** line through the
  Shape section, without the walkthrough steps, the details line under the table and the
  Probe section, framed and extended like this:

```markdown
<!-- claude-pr-review -->
## Automated review — three votes on `<head sha>`

<Template's Advice line, its one line, and the votes table>

### Inline findings
- **`<path>:<line>`** — (<agent>) <`[confirmed]` | `[suspected-from-code]` | `investigate`> — <the finding or reason>

### General notes
- (<agent>) <a finding or investigate reason that names no line>

<Template's three agent sections>

<the Footer argument, verbatim, from its `---` line to its last>
```

**The footer's `kit commit` is the stamp** — the launcher's copy, unconfirmed, as *Output*
says of the attended one. Add no line of your own.

**`### Inline findings` is what the author's round addresses.** Put there every finding and
every investigate reason, from all three agents, that names a `path:line` at the head —
`kit:review-copilot` keys its buckets on exactly that bullet shape, and a finding written
any other way reaches nobody. One with no line goes under `### General notes`. Drop
either heading when nothing is under it.

**The marker line comes first, and no other marker follows it.** Drop every agent's own
marker line, `<!-- kit-shape-review -->` especially: a second marker in this comment would
read as a shape review posted on its own.
