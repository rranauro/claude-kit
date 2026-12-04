# Worktree layout

By default worktrees go under `.claude/worktrees/<branch>` inside the repo, and
`kit:start-ticket` links the gitignored files the app needs to boot.

## Delegating to your project's own command

If your project already owns this — a `just` recipe, a `make` target, a setup
script that creates the worktree *and* installs deps and links a dev proxy —
declare it in `CLAUDE.md` and the commands delegate instead:

```markdown
## Worktrees
- create: `just worktree <branch>`
- remove: `just del-worktree <branch>`
- provisions: yes
```

`provisions: yes` means `kit:start-ticket` skips its own wiring rather than
symlinking on top of a real install. The path is never configured — it's read
back from `git worktree list --porcelain` after your command runs, so a layout
this suite has never seen still works.

Declaring `remove` matters more than it looks. A recipe that unlinks a dev proxy
or drops a registered subdomain is doing something no generic
`git worktree remove` can reconstruct, and skipping it leaks that resource on
every cleanup.

The `remove` line is the call: the example above receives the branch alone, and
`kit:worktree-conventions` Step 1 says how to ask for the path. Its non-zero exit
leaves the worktree where it is — Step 3 says why.

## A server per worktree

A project can declare how its app boots in a worktree and where it answers:

```markdown
## Worktrees
- remove: `just del-worktree <branch>`
- server: `bin/dev`
- url: `http://<branch>.localhost`
- stop: `bin/dev-stop <path>`
```

Declare `remove` too, and make it stop the server: it is the only teardown the
kit runs for a server that lives as long as its worktree, so a project without
one gets no such server at all. An attended pass boots one that stays up.

Where the address is computed rather than written down — a port derived from
the ticket number, say — declare `url-command` in place of `url`: a command of
your own, called as `server` is, from inside the worktree, that prints the
address on its first line:

```markdown
## Worktrees
- remove: `just del-worktree <branch>`
- server: `bin/dev`
- url-command: `bin/worktree-url <branch>`
- stop: `bin/dev-stop <path>`
```

The kit still derives no port or hostname; it asks your command, every time it
needs the address, and uses what it prints. A command that fails or prints
nothing boots nothing, and a PR it would have captured for says "Not captured",
naming the command. Declare one or the other — where both are there, `url`
wins.

An unattended pass boots the server only to take a screenshot, and leaves none
running, so it needs `stop` — a line that stops the server and leaves the
worktree standing. Without one, an unattended PR captures nothing that needs the
server. `kit:worktree-conventions` *The worktree's server* says when and how.

## Ownership while a pass is working

Passes run concurrently by design — `plugins/kit/scripts/ship-startable.sh` exists
to do exactly that — and every one of them sweeps before it selects. A worktree
another pass created moments ago holds no uncommitted work between commits, so
freeness alone would hand it to the sweep while its owner is still writing in it.

So a ship pass takes a **lease**: `kit:start-ticket` locks the worktree with the
reason `kit:ship #<issue> since <timestamp>`, and `kit:ticket-loop` unlocks it
when the pass ends, whether that is an open PR or a park. `/kit:resolve-conflict`
takes the same lease for the stretch between its push and its gate, where the
merge commit has left the worktree clean. Reclaim already holds a
locked worktree, so nothing coordinates and no operator has to serialise anything.

The timestamp is what keeps a killed pass from owning a worktree forever:
`worktree-reclaim.sh` treats a `kit:ship` lease older than twelve hours as
expired. That window is scoped to the kit's own wording — a lock you write by
hand still holds until you unlock it.

**Twelve hours of the machine being awake, though, not twelve hours on the
wall.** A pass's own waits are bounded in process time — `await-reviews.sh` caps
its review round at 1800 seconds — so a live pass is never more than minutes from
its next act. Wall-clock age therefore measures how long the machine slept,
which is not a fact about the pass at all, and a pass that waited out a night
would be reclaimed mid-round: no checkout to fix the review in, no signoff, and
a PR left in draft with nothing recorded.

So the lease carries a reading of a clock that stops when the machine does. A
sleeping pass spends none of its window; a pass that has burned twelve awake
hours without acting has stopped, whatever its lock says. Nothing is renewed and
no heartbeat is written, because a heartbeat would sleep alongside the pass it
was supposed to vouch for — which is exactly the case that has to work.

That reading is boot-relative, so one taken before a reboot reads as the future
rather than as the past. Such a lease is expired outright: a reboot kills every
pass, so it cannot still be live.

**A reading that cannot be time since boot is no reading at all.** A clock
counting from process start stamps every lease `awake 0` and measures it
against about 0, so every such lease would be live forever. A reading under a
minute, on either side, is therefore unreadable and the wall timestamp answers
instead. What that costs is the sleep protection above, and only for the lease
it happens to.

What this accepts is the pass whose session died while the machine stayed up. It
holds its lease for twelve awake hours, and `kit:ticket-loop` `hand-off` is what
makes that survivable, because a pass returning to a worktree that is gone says
so rather than carrying on.

The lease ends when `hand-off` unlocks, at the close of the review round. For a
PR that has to be walked the worktree is needed after that too —
`/kit:walkthrough` runs in it, and keeps its position on disk precisely so a
walk can be resumed days later. Two things cover that stretch. `kit-hold` covers
the pauses between sessions: reclaim holds the worktree of any open PR carrying
it, and the hold ends when the label or the PR does. The walk's own lease covers
the session itself, since a PR may never have carried the label and a person can
clear it mid-walk. The walk pushes each detour's commit as well, so a reclaim
the lease did not prevent costs the directory and nothing else.
`/kit:walkthrough` *The lease* says when it is taken and released.

## What this means for garbage collection

Declaring the layout also narrows what a reclaim pass will sweep — whether it was
asked for with `/kit:worktree-gc` or ran on its own at the top of
`/kit:ship-ticket`, which is where worktrees get reclaimed without anyone
remembering to. Under the built-in layout the directory holds nothing but
worktrees, so anything git no longer names is garbage. Under a sibling layout like `../<repo>-<branch>`, the
same diff would propose deleting unrelated repositories that happen to share the
parent — so gc falls back to sweeping only paths it removed in that run, and says
so.
