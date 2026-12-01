---
model: opus
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

Review someone else's pull request — or your own before anyone sees it — in a dedicated worktree, so the branch can be exercised in a running app without disturbing your own work.

**Arguments:** `$ARGUMENTS` — a PR number or URL. Required.

Each step below carries a stable id in backticks (`read-pr`, `fire-review`, …).
Those ids are the handle other commands reference. Renumber freely; **never
rename an id** without updating the references.

---

## What this is

`/kit:review-copilot` addresses findings on a PR you are already shipping. This is
the other direction: a PR arrives, and you have to form a judgment about it.

Two flows run off the same steps, forked on authorship:

- **Colleague's PR** — the author is the subject-matter expert. The goal is to
  confirm the PR does what it intends and surface genuine concerns as questions.
  Not to fix their code.
- **Your own PR** — the same pass, used as self-review: catch what a colleague
  would flag, then fix or discard it before they spend attention on it.

---

## Never

Each step below says how it works. What it must not do is here, once, so no step
can be read as permission another one withholds.

- **Never post to a colleague's PR without the user's explicit word.** That
  covers comments, inline comments and a review. Inline comments stay in a
  pending review until the user says submit. Writing on someone else's work is
  the user's call, not the tool's.
- **Never change a colleague's PR.** Do not hand its Copilot comments to
  `kit:review-copilot`. That command has no non-mutating mode: it applies the
  findings it verifies, commits them and pushes the branch.
- **Never hardcode a login.** Authorship decides posting, so a wrong login
  publishes uninvited. A comparison that cannot be resolved counts as a
  colleague's PR.
- **Never run a second review while one is in flight.** It duplicates the work
  and the token spend.
- **Never read a silent detached run as a success.** A detached run that dies
  writes nothing, so the log is the only place its failure shows.
- **Never re-expand the review into the conversation.**
- **Never fact-check the author's setup, or invent a click path beside theirs.**
  An error in their setup is yours to work around quietly, not to pin on them.
- **Never treat a `suspected-from-code` finding as a verdict until the running
  app confirms it.**
- **Never tear the review worktree down unasked.** The user may want it as a
  sandbox across sessions.

---

## Step 1 · `read-pr` — Read the PR and establish the lens

Fetch with `gh pr view <n> --json number,title,author,baseRefName,headRefName,body,files`.

Read **the PR's intent**: the author's description *and* the acceptance criteria
of any ticket it closes. That intent is the lens for every later finding — a
concern outside it is at most a one-line question, because any mature codebase
has latent problems and surfacing them here drowns the ones that matter.

Present a short summary including the intent.

**Whose PR is this?** Compare the author to `gh api user -q .login`.

**Has Copilot already reviewed it?** Check
`gh api repos/{owner}/{repo}/pulls/<n>/reviews` and `.../pulls/<n>/comments`,
filtering for a `user.login` containing `copilot` **case-insensitively** — the
inline bot is `Copilot` and the review bot is
`copilot-pull-request-reviewer[bot]`, and a case-sensitive match silently misses
the inline half.

On your own PR, note that the hook-posted review almost always *predates*
Copilot: it fires at `gh pr create`, and Copilot takes 2–5 minutes. So the
existing review usually has no Copilot reconciliation in it. If Copilot has
since posted, offer a second pass — don't force one.

**On a colleague's PR, is the author's review round current at HEAD?** Take the
latest comment opening on `<!-- kit-review-closed -->` — `/kit:review-copilot`
writes it when the author closes a round, carrying their decision on every
automated finding. It is **current** when HEAD has not moved since it, by the
test `kit:visual-review` names *HEAD moved since the closed round*: the head
commit's `committedDate` no later than the comment's `updatedAt`:

```
gh api graphql -f query='query{repository(owner:"<owner>",name:"<repo>"){pullRequest(number:<n>){
  comments(last:100){nodes{body updatedAt url}}
  commits(last:1){nodes{commit{oid committedDate}}}}}}'
```

The latest node whose body opens on the marker is the round. GraphQL, because
`gh pr view --json comments` carries no edit time — an attended re-run of the
round edits its comment in place — and its `commits` stops at the first 100, so
its last entry is not HEAD on a longer PR. `commits(last:1)` is.

Hold the answer — **current**, **moved**, or **none** — for `fire-review`,
`collect-review` and `assess-only`. A current round means the review has
already been done on exactly this code, and running it again re-derives
decisions the author recorded. Moved or none, the review runs as it always has.
Your own PR does not ask this; `self-review` is unchanged.

---

## Step 2 · `create-worktree` — Check the branch out beside your work

```
git fetch origin pull/<n>/head:pr-<n>-review
```

Then create the worktree for `pr-<n>-review` per the `kit:worktree-conventions`
skill: delegate to the project's create command if it has one, otherwise
`git worktree add .claude/worktrees/pr-<n>-review pr-<n>-review`. Resolve the
resulting path from `git worktree list --porcelain` — a review worktree in the
wrong place can't boot the app, and booting it is the entire point.

Skip the base check the skill describes. A review branch is the PR's head; it is
supposed to sit where the author left it, not on `origin/main`.

If the project's create command already provisions, you are done — it installed
what the app needs. Otherwise wire it up exactly as `kit:start-ticket`'s
`wire-worktree` step describes: symlink the gitignored files the app needs to
boot — secrets and their keys, `.claude/settings.local.json`, `node_modules` —
from the main checkout. Don't re-derive that list here; a review worktree that
can't boot verifies nothing.

Once it is wired, if the project declares a worktree server, make it answer as
`kit:worktree-conventions` *The worktree's server* says, and give the URL it
reports.

---

## Step 3 · `fire-review` — Start the headless review before provisioning

**Skip this step on a colleague's PR whose round is current** — `read-pr` says
why. `collect-review` relays the round instead.

Wiring dependencies takes minutes and the review has no reason to wait for it.
Unless `collect-review` below finds one already posted, start it detached first:

```
${CLAUDE_PLUGIN_ROOT}/scripts/pr-review.sh --detach --source start-review <n>
```

Run it from the **main checkout**, not the review worktree — the script writes
into the main checkout, which is what keeps the artifact alive after the worktree
is gone.

`--detach` returns immediately with one line naming the file it will write — or,
on your own PR, saying it will post a comment instead — and the log under
`~/.claude/logs/pr-review/`. **Hold that file path** — the script
owns where a review lands, and `collect-review` reads the path it printed rather
than one written down here. Tell the user it's running and where the log is,
then go finish wiring the worktree.

---

## Step 4 · `collect-review` — Get the review

**A colleague's PR with a current round: relay the round.** Its per-item lines
are the author's decision on each finding, tagged with source and outcome, and a
`<!-- kit-review-left -->` block at the top of the body is what it left to
settle. Relay those, with the round comment's URL, under the same TL;DR limit
below — counts by outcome, anything left for the person, anything dropped as a
design signal. Read them as the record; do not re-triage the findings they
cover, and name any automated comment they do not, which `assess-only` takes. A
`<!-- claude-pr-review -->` comment already on the PR is still used, as below;
none is not a gap, and nothing is fired to make one.

**First check whether one already exists.** A previous run of this command posts
its review on your own PRs as a comment marked `<!-- claude-pr-review -->`:

```
gh pr view <n> --json comments \
  -q '.comments[] | select(.body | contains("<!-- claude-pr-review -->")) | .body'
```

If that returns a review, use it — don't re-run. It's the persistent copy and it
already lives where colleagues can see it.

**Otherwise collect the detached run** from `fire-review`, by what its launch
line said: a file it is `writing to:`, or — on your own PR — the marked comment
above once it is `posting as a PR comment`. A comment check that ran before the
detached review finished says nothing, so poll the same query rather than read
an empty result as no review.

Wait for the file or the comment. If it never arrives, read the tail of the log
for the failure and report it.

If `fire-review` was skipped for any reason but a current round (resuming an old session, worktree already there),
run it in the foreground instead — same command without `--detach`. It prints the
path it wrote on completion.

**Relay a ≤120-word TL;DR.** A verdict line, AC
alignment, finding counts, the top concern (say so if it's tagged
`suspected-from-code`), whether Copilot has weighed in, and the comment URL or
file path. Then stop. The user reads the summary and asks for whatever detail
they want, at which point you pull only that section. Everything else is pull,
not push.

---

## Step 5 · `walk-the-app` — Verify it running

Static analysis tells you *what to look at*, never *what to conclude*. Before
treating any finding as real, exercise the flow it lives in.

Hand this to `/kit:walkthrough` — it derives observable steps from the acceptance
criteria and the diff, persists the position to disk, and presents one step at a
time so a bug found mid-walk doesn't lose your place. Don't re-derive that here.

Two things this command adds on top:

- **Seed the walk with the author's own instructions.** If the PR body carries
  test steps, those are the list. A `<!-- kit-review-left -->` block at the
  top of the body is not the author's: it is what the review round left to
  settle, so each item is a step whose outcome you record.
- **Add a step for every `suspected-from-code` finding**, so exercising the
  feature confirms or refutes it. That is the only thing that promotes one to a
  verdict.

If the PR closes no issue, `/kit:walkthrough` has no acceptance criteria to derive
from — say so and walk the author's instructions directly.

---

## Colleague's PR — `assess-only`

**Assess Copilot; don't act on it.** If the author received a Copilot review,
form your own read on each comment and note whether the author addressed it.
**Where `read-pr` found the round current, the round is that read** — the
author's decision on every comment it has a line for, recorded on this code. Do
not triage those again; raise one only where you disagree with the decision it
records. A comment with no line in the round arrived after it closed — a
reviewer can post without HEAD moving — so it is open: assess it as above, as
`kit:visual-review` treats it.

Do that here, yourself. Triaging the comments is the whole of what is wanted.

**Drafting comments.** Frame findings as questions that leave the author latitude to
acknowledge, defer as out of scope, or ignore — unless it's a degenerate case
they genuinely should fix. One or two sentences each, no tables or heavy markup,
so the user can paste straight into the review box.

---

## Your own PR — `self-review`

**Triage every finding** into fix / discard (with a one-line reason) / defer
(tracked as a follow-up ticket). Keep a running note in the PR description under
a `## Self-review notes` heading, so reviewers can see the thinking already done
and skip re-raising it:

```markdown
## Self-review notes
- Addressed: N+1 in the panel query, missing index on the join column
- Discarded: suggested rename of `matches?` — existing callers rely on the name
- Deferred to #1187: extract the scopes presenter
```

**Then act on Copilot** — if the review flagged any of its comments as worth
acting on, invoke `kit:review-copilot` through the Skill tool with the PR number,
which verifies each against the code,
applies the valid ones, runs the affected tests, and records every decision
including the rejections. Skip it if reconciliation already disagreed with all
of them.

**Fix, then push.** Apply edits in the review worktree or your feature worktree
— your call — run the project's tests and linter on what changed, and exercise
the feature in the running app. If the fix set was non-trivial, re-run
`/kit:start-review <n>` on the updated HEAD for a second pass.

---

## Step 6 · `teardown` — Ask, don't assume

Ask:

> "Review worktree `pr-<n>-review` is still on disk. Remove it, or keep it?"

On explicit approval, invoke `kit:worktree-gc` through the Skill tool with
`pr-<n>-review`. It removes the
worktree with the project's own command where there is one, sweeps the runtime
files git leaves behind, and prunes.

Expect it to **keep** the branch and say so. A review branch was never pushed and
has no PR, so nothing accounts for its tip — which is the correct answer for a
branch whose commits exist nowhere else. Delete it yourself once you are finished
with the review.

The review file `fire-review` named lives in the main checkout, so it is **not**
touched by worktree removal. That's the point of writing it there. Remove its
directory only if the user asks to clear the artifacts too.
