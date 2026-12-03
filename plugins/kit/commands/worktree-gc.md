---
model: sonnet
description: Remove a git worktree and delete its branch where GitHub accounts for the tip. Use when `kit:worktree-conventions` *A review worktree*, `kit:start-ticket` or `/kit:polish-ticket` hands off a worktree to reclaim.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

Reclaim this repo's worktrees — one named target, or a sweep of all of them.

**Arguments:** `$ARGUMENTS` — optionally a branch name, a worktree path, or a PR
number. With none, sweep every linked worktree.

Run it from the main checkout.

If the argument is a PR number, resolve it to a branch first:
`gh pr view <num> --json headRefName`.

Then run the `kit:worktree-reclaim` skill, attended: it stops after the verdicts
and asks before removing anything. It owns the phases, the two tests, and what
the report has to name.
