---
description: Push the current branch and open its pull request, with a Gist-first body wired to the issue. Use when `kit:ticket-loop` hands off an implemented branch to open its PR.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

Create a GitHub pull request for the current branch.

Invoke `kit:commit` through the Skill tool first, and confirm the branch is ready
for a pull request.

**Step 1 — Push the branch:**
- If the branch has not been pushed or is behind, push it with `git push -u origin <branch>`.

**Step 2 — Analyze all changes:**
- Resolve `<base>` as `kit:project-rules` *The base branch* says. `gh pr create`
  below takes `--base <base>`, since the PR's default target is the repository's
  default branch and a stated base may differ from it.
- Read the full diff with `git diff origin/<base>...HEAD` to understand every change.
- Review ALL commits (not just the latest) to build a complete picture.
- If the branch name starts with a number (e.g., `218-...`), that's the issue number.
- **Ask once whether the issue's set has a walkthrough ticket**, both labels in
  the project's spelling (`kit:project-rules` *Labels*), empty for one the
  project has none of — skip it, as *none*, where there is no issue:

  ```
  ${CLAUDE_PLUGIN_ROOT}/agent-scripts/walkthrough-ticket.sh <issue-number> --kind <user-experience> --human <ready-for-human>
  ```

  A number is the walkthrough ticket; nothing is *none*; a failure is *none*,
  and the confirmation says the lookup failed. Steps 3 and 3b both read this
  one answer.

**Step 3 — Write the body with `kit:visual-pr`, then create the PR:**

Invoke `kit:visual-pr` via the Skill tool for the body, passing the issue number,
`unattended` if the arguments carry it, and `walkthrough <w>` or `walkthrough
none` from step 2's lookup. It is the only body this command
writes: `kit:visual-review` reads exactly its sections, and a second format is
a PR the review skill cannot rely on. It also writes the issue reference.

- Title: short, imperative, under 72 characters. Captures the primary change.
- **If the arguments carry a `draft` token, add `--draft`.** A caller asks for
  that when it intends to close the review round itself before the PR is ready
  to merge; without the token nothing here changes.

A rule the project states about PR bodies (`kit:project-rules`) governs this
body over the defaults here.

```
gh pr create --base <base> --title "the pr title" --body-file <the visual-pr-body.md it wrote, plus the footer>
```

**The footer is the one the host's attribution instruction prescribes for PR
descriptions**, or none if it prescribes none. Never a `Co-Authored-By` line:
that is a commit trailer (`kit:commit` writes it), inert in a PR body and at odds
with the host's footer.

**Step 3a — Attach the screenshots, then start the Claude review:**

Right after the PR exists, attended or not, run from the worktree:

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/pr-body-attach.sh <pr-number>
```

A non-zero exit means the body could not be read or written: report it and
carry on, since the PR stands.

Then start the Claude review, attended or not, from the same folder:

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/pr-review.sh --detach --source /kit:new-pull-request <pr-url>
```

Every PR this command opens gets it, in any project; nothing the project
declares turns it on or off. It returns at once, having stamped the PR with a
placeholder comment that the review replaces when it lands — the stamp is what
tells the review round to wait for it. Report the line it prints and carry on:
a `not reviewed:` line (the kill switch `SKIP_PR_REVIEW` set, or a folder that
is not a checkout of the PR's repository) means no review and no stamp, so no
round waits on one. Run it once; a re-run posts a second review.

**Step 3b — Carry a hold forward, if the issue asked for one:**

If this PR names an issue — `Closes` or `Part of` — check whether that issue
carries `kit-hold`, in the project's spelling (`kit:project-rules` *Labels*). A
project with no hold label has no hold to carry; skip this step.

```
gh issue view <issue-number> --json labels -q '.labels[].name'
```

If it does not, there is no hold to carry; skip the rest of this step.

**Where it does and step 2 found a walkthrough ticket, do not transcribe it**, and say in
the confirmation that the issue's `kit-hold` was not carried onto the PR because
walkthrough ticket #<w> takes this slice's look, after every slice merges.
Leave the label on the issue: nothing unattended clears it, and a person who
still wants this PR held adds the label to the PR. A walkthrough ticket stands
in only for a look — never for a hold a later pass writes for doubt.

Where it does and step 2 found none, apply the same label to the new PR immediately, before printing the
URL:

```
gh pr edit <pr-number> --add-label kit-hold
```

**If that write is refused, say so and do not print the URL as if the PR were
held.** The repo may not have the label, and the grant denies `gh label`. A hold
the gate cannot see is a PR that merges — the exact outcome the human's answer
ruled out — so report which label failed and that the PR is *not* held until
someone applies it. `docs/labels.md` carries the fix; never create the label
yourself.

This is not the automation deciding to hold something. A human answered that
question when the ticket was settled, and this step transcribes the answer onto
the artifact it was about. Holds a pass decides for itself are written later, by
`kit:ticket-loop` `hand-off`, with their reason posted first. Nothing unattended
ever clears this label, which is the rule that matters: a pass cannot clear a
hold it is subject to.

**Only if that edit succeeded**, say in the confirmation that the PR is held and
how to release it, since a held PR looks identical to an ignored one:

> PR #<N> is open and **held** (`kit-hold`) — the CI gate will skip it entirely.
> Remove the label when you're done verifying, and it picks up from there.

Where it was refused, say the opposite in its place: the PR is open and **not**
held, it will merge when checks pass, and `gh label create kit-hold` followed by
this same edit is what holds it.

**Step 4 — Confirm:**
Print the PR URL so the user can review it.

**Step 5 — Save ticket context to the scratch notes:**
After the PR is created, write a summary file to `<tickets>/<pr-number>-<branch>.md`, taking `<tickets>` from `kit:working-files`. It records why the change was made for whoever debugs it later — `/target-debug` reads these if you have it installed, and they stand on their own if you don't. These are local working notes, not repo content, and that skill keeps them out of git.

Format:
```markdown
# PR #<number>: <title>

## Branch
<branch-name>

## Why
<One paragraph: the problem being solved or the root cause addressed — the Gist, in prose>

## Key Decisions
<Bullet list of non-obvious choices made — trade-offs, alternatives rejected, architectural constraints>

## Files Touched
<`git diff --stat origin/<base>...HEAD`, grouped by concern>
```

Tell the user the file has been saved.

**Arguments:** $ARGUMENTS
Bare `draft` and `unattended` tokens are read by Step 3 and are not guidance.
`unattended` is passed by a caller that knows nobody is watching; never infer it.
Anything else is
guidance for the PR title, scope, or target branch (e.g.,
`/kit:new-pull-request ready for review` → mention readiness in the description).
