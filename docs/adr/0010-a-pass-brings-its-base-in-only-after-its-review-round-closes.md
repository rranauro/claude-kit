# A pass brings its base in only after its review round closes

Ship passes run in parallel off one base. A pass arms auto-merge, and in the
minutes before its PR merges a peer can merge to the base and leave it
conflicting. GitHub tells nobody, `pull_request` CI does not start, and the
armed PR never merges. Nothing notices the stall, and the only way out is a
person opening a session to run `/kit:resolve-conflict`.

So a pass stays with its armed PR until it merges, within a bounded wait
(`kit:ticket-loop` `land`). When the PR turns conflicting, the pass brings the
base in by a merge commit through `/kit:resolve-conflict`, up to a cap. An
attended pass asks the person first, and the person chooses wherever the two
sides disagree about behaviour. An unattended pass resolves mechanical
conflicts and parks, with nothing pushed, where the sides disagree. It only
ever does this after the review round has closed. Before then, the round would
judge the base's commits as the PR's. After it, the merge moves nothing the
round decided. `git merge` leaves the unattended grant's deny list, and
`git rebase`, force-push and `gh pr update-branch` stay on it.

## Considered Options

**Never integrate.** The rule this replaces. Rejected: the stall it leaves
needs a person who never comes, and running passes in parallel makes it the
normal case rather than a rare one.

**Rebase and force-push.** Keeps a linear branch. Rejected: it rewrites the
commits the review round decided, and the force-push is the one write to a PR a
pass must never make.

**Have the sweep re-enter a conflicted PR.** Leaves the pass as it was and puts
the carrying on the runner. Rejected: it covers only sweep runs, and an attended
pass still ends on a stall.

**Integrate only through a checked script.** A script that refuses to merge
before the round closes, allowed while `git merge` stays denied, would enforce
the ordering mechanically. Rejected: it costs a new script, an allow entry and
a second exception to "denied however spelled". The narrowed prose rule already
holds it, and an early merge would show, because the shape pass and the freeze
check would judge base commits as the PR's.

## Consequences

ADR 0006's "a pass may not resolve a conflict by bringing `main` into its
branch" now holds only before the round closes. A test that fails after a
clean merge is not the pass's to repair. It means two tickets that should have
had a blocking edge did not, and the pass parks on it. A pass now runs until its
PR merges or its wait runs out, so a sweep's next ticket is cut from a base
that already holds this one.
