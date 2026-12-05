# The reviewer script

`plugins/kit/agent-scripts/pr-review.sh` runs `kit:visual-review` headless, and two
entry points share it: `/kit:new-pull-request`, right after `gh pr create`, and
a manual re-run on your own PR after you push fixes. Both review your own PRs
only; a colleague's is `kit:visual-review`'s, in a session. The review is the
skill's — three independent votes and the advice taken from them — and keeping
one copy is what makes a second pass comparable to the first.

The script's prompt only names the skill's *Headless* section. The facts only
the script knows at run time — the PR, its number, the repo, the footer —
follow it as a `## Arguments` block, which that section refers to by
name. A fact the section starts naming has to be added to that block in the
script, or the session is told to use a value nobody gave it.

**Nothing re-runs the votes automatically.** The review starts when the PR opens
and not again, so the advice describes the head the PR opened with. A fix pushed by the
review round moves the head without a second review: `/kit:review-copilot`
verifies each fix against the code and records it. A re-run is the manual entry
point, and it runs
all three agents — the advice is only ever taken from three votes on one head, so
re-running one of them would put two heads under one advice line.

**Every PR the kit opens pays for three agents**, where the single prompt this
replaced was one session, in every project with nothing to set up — see
[ADR 0012](adr/0012-the-kit-starts-the-claude-review.md). Nothing narrows it per
project: a review that ran on some PRs and not others would leave a missing one
meaning either skipped or failed. The one exception is the kill switch,
`SKIP_PR_REVIEW=1`, which the unattended runner sets for its own sessions.

**The stamp is what the review round waits on.** Once its checks pass, and only
where the review will post, the script comments on the PR with a placeholder
opening on `<!-- claude-pr-review-started -->` before it detaches; the finished
review replaces that comment in place, so a PR carries one Claude comment. The
round — `await-reviews.sh`, `/kit:review-copilot`, `kit:visual-review` — expects
the Claude review exactly where one of the two markers is on the PR: a review
there is collated, a stamp alone at the ceiling is **missing**, and neither is
**not run**, with no wait. `## Review sources` decides Copilot alone. A rule
read from settings or mode could only guess whether a review started; the stamp
records that it did, so a kill switch or a failed check never leaves a round
waiting thirty minutes for nothing.

Every run first checks that the folder it runs in is a checkout
of the PR's repository: one of its git remotes names that repository, so a fork
whose `upstream` does is one. Elsewhere it reviews nothing and says why. The
rules, where a review lands and the CLAUDE.md the session loads are all read
from that folder. `/kit:new-pull-request` runs it from the session's folder,
which need not be the PR's repository, and there every one of them would answer
for the wrong project.

The remote that matched is the one the votes read the PR from — `origin` where it
names the repository, else the first remote that does — and the script fetches
the PR's base and head from it before any session starts. A fork's `origin` is
the fork, so a vote left on `origin` would judge another repository's refs. A
PR that remote cannot serve gets a `not reviewed:` line — in the log, for a
detached run — and no session: a vote on refs it could not fetch would be
advice taken on other refs.

The turn budget grows with the PR's changed-file count, between a floor and a
cap the script sets. `PR_REVIEW_MAX_TURNS` overrides it, and the log line
records the budget used.

It reviews only your own PR. The review is the comment your own review round
consumes, and on a colleague's PR you are its reviewer, not its author:
`kit:visual-review` forbids handing a colleague's automated findings to that
round, so a review written for them has no reader. A colleague's PR also needs
what a headless run lacks — findings drafted as questions to the author, and the
probe — and the run skips every permission over a diff you did not write. So on
a PR whose author is not your login the script prints a `not reviewed:` line
naming `kit:visual-review`, exits 0, and fetches, runs, posts and writes
nothing; `--post` grants no exemption. A login it cannot resolve refuses the same
way, saying whose PR it is could not be determined. The check sits after the
checkout and opt-in checks, so those keep their own reasons.

Your own PR gets the review posted as a comment. `--no-post` writes it to a file
instead, and `--out-dir` says where.

Everything is detected at runtime — repo via `gh`, your login via `gh api user`,
the main checkout via `git rev-parse --git-common-dir` so artifacts survive the
worktree they were produced in. There is no config file to write. Run it by hand
with `pr-review.sh --help`.

A `--no-post` file lands in the main checkout, under the project the PR changes — found
from the PR's own file list, not the local diff, because a manual run starts
from the main checkout where that diff is empty. A project that declares
a `Location:` under `## Visual PR and review output`, in the files and order
`kit:project-rules` gives, gets it there — the setting `kit:visual-pr` and
`kit:visual-review` read, though a relative one resolves inside the project
the review is filed under, so in a monorepo it need not sit beside what they
write; otherwise it goes to
`tmp/reviews/pr-<n>/` where that is gitignored, and inside `.git` where it is
not, so a review never shows up as untracked work. The script prints the path,
which is the only copy of it a caller should read.
