---
name: worktree-conventions
description: Resolve where a project's git worktrees live and how they are created, provisioned, served, and removed — by delegating to the project's own command when it has one, and falling back to a built-in layout when it doesn't. Use whenever a command needs to make, find, or remove a worktree.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

# Worktree Conventions

Every command in this suite operates on a worktree, and none of them should
decide where worktrees go. Many projects already own that: a `just` recipe, a
`make` target, a setup script that creates the worktree *and* installs deps,
links a dev proxy, and writes a local config file.

When one exists, **delegate to it and detect what it did.** Never reimplement it,
and never place a worktree somewhere the project didn't choose.

## Step 1 — Read the convention

Look for a `## Worktrees` section in the project's rules, found as
`kit:project-rules` says:

```markdown
## Worktrees
- create: `just worktree <branch>`
- remove: `just del-worktree <branch>`
- provisions: yes
- server: `bin/dev`
- url: `http://<branch>.localhost`
- stop: `bin/dev-stop <path>`
```

- **create** — makes the worktree for a branch. May do far more than
  `git worktree add`.
- **remove** — tears one down. Often does more than `git worktree remove`; a
  recipe that also unlinks a dev proxy is the common case, and skipping it
  leaves a dangling link nothing will ever clean up. **The declared line is the
  call:** `<branch>` and `<path>` are replaced by the worktree's branch and
  absolute path, and nothing else is passed. A line naming neither placeholder
  gets the branch appended as its one argument. A project wanting the path
  writes `<path>`. Shell quotes group an argument, but the line is never run
  through a shell, so pipes, `&&` and variables are passed through as literal text.
- **provisions** — `yes` means create also installs dependencies and wires
  runtime files. Then `kit:start-ticket`'s `wire-worktree` must be **skipped
  entirely**, not merged with — re-symlinking on top of a real install is how
  you get a `node_modules` symlink pointing at a directory the project just
  populated for real.
- **server** — boots the app for one worktree. Called exactly as `remove` is —
  the same placeholders, the same quoting, never a shell — except that a line
  naming neither placeholder gets nothing appended, since it runs from inside
  the worktree. *The worktree's server* below says when it runs.
- **stop** — stops that server and leaves the worktree standing. Called exactly
  as `server` is. Only an unattended pass's own boot needs it — *The worktree's
  server* below.
- **url** — where that server answers, with `<branch>` and `<path>` substituted
  and nothing else. The kit never derives a port or a hostname, so a port per
  worktree and a subdomain proxy are both just a URL the project writes down.
- **url-command** — for an address the project computes rather than writes
  down, such as a port derived from the ticket number: a command of the
  project's own whose output gives where the server answers. Called exactly as
  `server` is, from inside the worktree; the first non-empty line it prints,
  trimmed, is the URL, taken as printed. It is the alternative to `url`, so the
  kit still derives nothing — the project's command does. **Where both are
  declared, `url` is the address and the command never runs.**

Wherever a section below says the URL, it means whichever of the two the
project declares — **the worktree's address**.

If there's no such section, check whether the project obviously has one anyway —
a `worktree` recipe in a `justfile`, a `make worktree` target, a script named for
it. If you find one, **ask** before using it, and offer to record the answer as
`kit:project-rules` *Recording a setting* allows, so the next session doesn't
re-derive it.

Absent both, use the fallback in Step 4.

## Step 2 — Create by delegating, then detect the path

Run the project's create command. Then ask git where the worktree landed —
**never assume, and never parse the command's output**:

```
git worktree list --porcelain
```

Entries are `worktree <abs-path>` / `HEAD <sha>` / `branch refs/heads/<name>`
blocks. Find the block whose branch matches and take its path. That absolute
path is what every later Read/Edit/Write targets.

The same lookup finds an *existing* worktree for a branch, which is how
`kit:worktree-reclaim`, `/kit:polish-ticket`, `/kit:walkthrough`, and `/kit:ship-ticket` locate
one without knowing the layout.

**Verify the base.** A project's create command commonly cuts the branch from
`HEAD` — whatever you happened to be sitting on — while this suite bases work on
`origin/<base>`, resolved as `kit:project-rules` *The base branch* says. After
delegating:

```
git fetch origin <base>
git -C <worktree> merge-base --is-ancestor origin/<base> HEAD || echo behind
```

If the branch is behind, say so and offer to rebase onto `origin/<base>`. Don't
rebase silently: the project may cut from `HEAD` deliberately for stacked work.

## Step 3 — Remove by delegating

If the convention names a **remove** command, use it, and do not follow it with a
raw `git worktree remove` — it already ran one. What it adds around that (proxy
links, generated config, registered subdomains) is precisely the part you cannot
reconstruct, which is why it exists.

**A non-zero exit is a refusal, and it stands.** The project's teardown is
checking something the kit cannot see — migrations still applied to a shared
database, a process still running. Leave the worktree and its branch in place,
even where the directory is already gone, and report the command's own output:
that output is the only record of why it refused.

If it names no remove command, `kit:worktree-reclaim` removes it.

**A project with a worktree server stops it here**, in its `remove`.

## Step 4 — Fallback layout

With no project convention, this suite owns the layout:

```
.claude/worktrees/<branch-name>/
```

Inside the repo, never as a sibling of the main checkout. Create with
`git worktree add .claude/worktrees/<branch> -b <branch> origin/<base>`, then run
`kit:start-ticket`'s `wire-worktree` to link the gitignored files the app needs to
boot.

## A review worktree

A pull request someone else opened is checked out on its own branch, beside your
work, so its head can run without disturbing yours:

```
git fetch origin pull/<n>/head:pr-<n>-review
```

Then create the worktree for `pr-<n>-review` as Step 2 says, falling back to
Step 4's layout with the existing branch rather than `-b`, and resolve its path
from `git worktree list --porcelain`.

**Skip Step 2's base check.** A review branch is the PR's head and is meant to
sit where its author left it; the offered rebase would review a commit the PR
does not have.

If the create command provisions, it is wired. Otherwise wire it as
`kit:start-ticket` `wire-worktree` does — a review worktree that cannot boot
verifies nothing. Then, if the project declares a server, make it answer as
*The worktree's server* says and give the URL it reports.

**Leave it standing.** The reviewer may want it as a sandbox across sessions, so
remove it only when they say to:

> "Review worktree `pr-<n>-review` is still on disk. Remove it, or keep it?"

On yes, invoke `kit:worktree-gc` through the Skill tool with `pr-<n>-review`.
Expect it to **keep** the branch and say so, as `kit:worktree-reclaim` *A branch
is deleted only where GitHub accounts for its tip* says; the reviewer deletes it
once finished with the review.

## The worktree's server

A project declaring `server` and an address has a server that lives as long as its
worktree: an attended pass that creates the worktree boots it, and any later pass
that needs it makes sure it answers. It stops when the project's `remove` runs.

**An attended pass boots a server that stays up; an unattended pass boots one
only to capture, and leaves none running.** A process nobody watches must never
outlive the pass on a machine nobody is at, so an unattended pass boots only
where `kit:visual-pr` needs the server for a screenshot, only where the project
declares `stop`, and stops it in the same step — *A pass's own server* below.
Every other unattended step boots nothing. A runner session is unattended
too, and its grant enforces the rule: it allows the script only in a call
carrying `--stop`, so only this boot and its stop. Whether a server boots turns
on the declaration and the mode. No label enters into it — `kit-hold`
included.

**No `remove`, no boot.** The kit never stops a server itself: the project's
`remove` owns teardown of a server that lives as long as its worktree, and
reclaim runs that and nothing else. The script
refuses a server with no `remove`, so pass the declared line, or `''` when
there is none, and let it say so.

A project declaring `server` with neither `url` nor `url-command` gets nothing
booted either, and is told it needs one: with no URL there is nothing to ask
whether it already answers. Declaring none of them changes nothing anywhere.

**A computed address is asked of the project's command on every boot.** Pass
`--url-command '<url-command line>'` in place of `--url` in each call below,
and the script runs the command in the worktree and asks and boots at the
address it gives. A pass's stop uses the address its own boot recorded, and
runs no command.

**Make it answer, after wiring.** Run this once the worktree's gitignored files
are linked, since an app missing its credentials boots into an error:

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/worktree-server.sh --server '<server line>' --url '<url line>' --remove '<remove line>' --branch <branch> --path <worktree>
```

It asks the URL first and boots only when nothing is listening there, so calling it on a
worktree whose server is up is free and never starts a second one — which is why
a pass that needs the server calls it every time rather than remembering what
was running. It prints one record:

- `answering` / `booted` — the server is up at the URL it names. Say which.
- `not-answering` — it booted, or found a server that took the connection,
  but nothing answered in time. Say so with the
  log path it names; the worktree is still usable, and the server may only be
  slow.
- `not-started` — the line did not parse or the command did not run. Quote the
  reason.
- `no-remove` — nothing was booted. Tell the person to add a `remove` line to
  `## Worktrees` that stops the server and removes the worktree.
- `no-url` — the `url-command` gave no address, so nothing was asked or
  booted. Quote the reason; it names the command.

None of these stops the pass. A server that does not come up is the person's to
look at, and the work in the worktree does not depend on it.

### A pass's own server

An unattended pass that boots for capture passes the project's `stop` line too,
`''` when there is none:

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/worktree-server.sh --server '<server line>' --url '<url line>' --remove '<remove line>' --stop '<stop line>' --branch <branch> --path <worktree>
```

`--stop` is what makes the boot the pass's. Keep every value single-quoted, as
written: a runner grants this call only where `--stop` follows a closing quote
(`docs/shipping-on-a-runner.md`). `stop` stands in for `remove`, and
the records are the ones above, with one more:

- `no-stop` — nothing was booted, since nothing could stop it. The project
  needs a `stop` line in `## Worktrees`.

Only a server this boot started is marked as the pass's; one already there is
used and left alone, answering or not. A server that takes the connection but
is slow to reply is already there, so nothing is launched. One not yet
listening cannot be told from no server by its address, so the line is
launched — and where it exits non-zero before anything answers, it started
nothing and is not marked. A start command that exits 0 on a server already
running is the one case left: from outside it looks like one that started a
server, so the pass's stop would stop it. Once capture is done, stop it with the same call and a
leading `stop`:

```
${CLAUDE_PLUGIN_ROOT}/agent-scripts/worktree-server.sh stop --url '<url line>' --stop '<stop line>' --branch <branch> --path <worktree>
```

It runs the `stop` line only where the pass's mark is — the mark carries the
worktree's lease, so a later pass never stops a server an earlier one left. It prints `stopped`, or
`none` where the pass started nothing, and reports a failure as
`still-answering` with the log, or as `stop-failed` with its reason. A failure
keeps the mark, so a later stop by the same pass tries again. Calling it twice
costs nothing, which is why `kit:ticket-loop` calls it again however the pass
ends. **A call the grant refuses** booted nothing and has nothing to stop: read it
as `none`, never as a failure.

## The sweep rule

`git worktree remove` deletes tracked files only. Untracked paths — caches,
logs, build output — survive it, and `git worktree prune` never touches a
directory. So husks accumulate, and something has to delete them.

**What makes deleting one safe depends entirely on the layout, and the two cases
are not interchangeable:**

- **Fallback layout (`.claude/worktrees/`)** — the directory holds nothing but
  worktrees, and this suite created all of them. A directory there that
  `git worktree list` doesn't name is garbage by construction. Listing the
  directory and deleting the difference is safe.

- **A project-defined layout** — assume nothing. Sibling layouts like
  `../<repo>-<branch>` put worktrees in the same parent as unrelated checkouts,
  and a directory diff there proposes deleting other people's repositories.
  **Never list a directory you did not place.** Only ever remove a path that
  `git worktree list` named *before* the removal, captured up front. If the
  project has a remove command, this doesn't arise — let it clean up.

Either way, `chmod -R u+rwX <path>` before `rm -rf`: an app booted in the worktree
leaves cache files whose writer marked them read-only, and `rm -rf` aborts
partway on those, replacing a big husk with a smaller one. `u+rwX` rather than
`u+w` — a directory left non-traversable cannot be descended into to delete what
is under it, so the sweep fails on the directory itself. `X` adds execute to
directories only, never to files.
