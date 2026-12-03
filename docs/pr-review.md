# The reviewer script

`plugins/kit/scripts/pr-review.sh` runs the review prompt kept beside it in
`pr-review-prompt.md`, and three entry points share it: the
[`pr-review-on-create` hook](hooks.md), `/kit:start-review`, and a manual re-run
after you push fixes. Keeping one copy is what makes a second pass comparable to
the first.

The prompt file is static prose, passed as written. The facts only the script
knows at run time — the PR, its number, the repo, the author, the scope, the
model, the footer — follow it as a `## Arguments` block, which the prose refers
to by name. A fact the prose starts naming has to be added to that block in the
script, or the session is told to use a value nobody gave it. A missing prompt
file stops the script before any session starts.

A PR gets Copilot's review always, and a second, independent Claude review
wherever a project has registered the hook and named `claude-review` among its
review sources — see
[ADR 0004](adr/0004-restore-the-pr-review-hook.md).

The on-create hook passes `--if-opted-in`, and with it the script starts no
session unless `## Review sources` names `claude-review`. It reads that section
from the same files, in the same order, that it reads `Location:` from below.
`/kit:start-review` and a manual run pass no such flag. A person asked for those
reviews, so the opt-in does not gate them.

Every run, gated or not, first checks that the folder it runs in is a checkout
of the PR's repository: one of its git remotes names that repository, so a fork
whose `upstream` does is one. Elsewhere it reviews nothing and says why. The
opt-in, the rules, where a review lands and the CLAUDE.md the session loads are
all read from that folder. The hook runs from the session's folder, which need
not be the PR's repository, and there every one of them would answer for the
wrong project.

The turn budget grows with the PR's changed-file count, between a floor and a
cap the script sets. `PR_REVIEW_MAX_TURNS` overrides it, and the log line
records the budget used.

It decides delivery by authorship. Your own PR gets the review posted as a
comment; a colleague's gets a file, and posting to it requires an explicit
`--post`. An unresolved login falls to the
file side — the failure mode should be a review you have to go read, not an
uninvited comment on someone else's work. Scope narrows the same way: full
categories on your own PRs, bugs and security only on everyone else's.

Everything is detected at runtime — repo via `gh`, your login via `gh api user`,
the main checkout via `git rev-parse --git-common-dir` so artifacts survive the
worktree they were produced in. There is no config file to write. Run it by hand
with `pr-review.sh --help`.

The file lands in the main checkout, under the project the PR changes — found
from the PR's own file list, not the local diff, because `/kit:start-review`
runs it from the main checkout where that diff is empty. A project that declares
a `Location:` under `## Visual PR and review output`, in the files and order
`kit:project-rules` gives, gets it there — the setting `kit:visual-pr` and
`kit:visual-review` read, though a relative one resolves inside the project
the review is filed under, so in a monorepo it need not sit beside what they
write; otherwise it goes to
`tmp/reviews/pr-<n>/` where that is gitignored, and inside `.git` where it is
not, so a review never shows up as untracked work. The script prints the path,
which is the only copy of it a caller should read.
