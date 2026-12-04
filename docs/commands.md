# Commands and skills

Everything the plugin ships is namespaced under `kit:` — `/kit:ship-ticket`,
`/kit:commit`, and so on. Plugin namespacing is unconditional in Claude Code;
the prefix comes from the `name` field in `plugins/kit/.claude-plugin/plugin.json`.

## Commands

### Deciding what to build

| Command | What it does |
|---|---|
| `/kit:architect` | The problem conversation. Explores an idea, questions the premise, looks at how others solve it — and files lean GitHub issues only if the conversation earns them. |
| `/kit:design` | The *how*, once the *what* is settled. Places the behavior, compares approaches, grills the choice, and stores the plan on the issue it belongs to — where an agent that never had your `plans/` directory can read it. |
| `/kit:triage` | The lane for work that arrived rather than work you started. Bins an issue (fixed, duplicate, parked, not-a-ticket), grills its *scope* before any approach exists — which adjacent decisions fold in now, and which are their own tickets — then runs `/kit:design`, settles any decision or check the ticket still defers while a person is present, and brings the body up to the bar an unattended agent can pick up from. |

### Building it

| Command | What it does |
|---|---|
| `/kit:list` | The open tickets a sweep would actually start, under the labels you name — number and title, and nothing else. Reads the same `kit:startable-tickets` rule `/kit:ship-ticket` sweeps on, so a ticket it names is one `/kit:ship-ticket <number>` will take. Creates nothing and touches no worktree. A label holding nothing startable reads differently from a label nobody created. |
| `/kit:ship-ticket` | Orchestrates the rest: a reclaim sweep, then worktree, plan, TDD, a simplify pass, PR. Opens by reclaiming dead worktrees in the `kit:reclaim-sweep` subagent — ahead of selection, and even when it goes on to take no ticket; what it reclaimed and held is the first line of the report, and a sweep that fails never stops a ticket starting. **Takes one ticket per invocation**: the issue number you name; or a label, which narrows the backlog sweep without replacing its rules; or nothing, and picks the next epic ticket whose blocking edges have all closed. More than one number is a usage error and there is no flag that takes a set — `/kit:list` is how you see what to work on, and running several in succession is the caller's job, one process each. `--dry-run` resolves the selection, reports the ticket and what was excluded, and creates nothing. A trailing `unattended` replaces every gate with a rule; where a rule cannot decide — the plan's anchors have moved, no plan exists, the work won't converge — it **parks**, which is the only way it stops and what makes `/loop` over it safe. Skips any ticket already carrying `kit-blocked`, reported by name with its reason, and any carrying `epic`, which is a container with no slice to implement. |
| `/kit:polish-ticket` | Runs a catch-all polish ticket. The user reports problems one at a time; each is triaged into an inline fix on the branch or its own filed ticket. |
| `/kit:commit` | Focused commit with a real message. Reads the test, lint, and security gates of each app a change touches, so a Rails app nested below the root counts, from `CLAUDE.md`/manifest/CI, and runs them from that app on what changed. |
| `/kit:new-pull-request` | Opens a PR whose body `kit:visual-pr` writes — the Gist-first sections `kit:visual-review` reads — wired to the issue. |
| `/kit:observe` | Records something that surfaced mid-work as a claim the repo can contradict, who it gives a wrong result, the command that tests it, that command's answer now, and whether it waits on a ticket or the owner — appended to a store outside version control at the main checkout, so it survives the worktree it was written in. A finding that affects nobody is dropped, not stored. `list` reports what has accumulated and how full the drawer is; `triage` re-runs every check and clears down what the repo has moved past. `file <slug>` is the runner's: it files one record that waits on a ticket as an issue, or declines one an unattended run would park. |

`plugins/kit/scripts/ship-startable.sh <label>` is the runner that works a whole
label without a human re-invoking `/kit:ship-ticket` after every ticket — a
fresh `claude -p` per ticket, so none of them runs in a context that carried a
previous one, taken from `/kit:list`'s output rather than parsed from
ship-ticket's own report. With `--observations` it also drains the observation
store once the label runs dry, filing and shipping one record that waits on a
ticket at a time. Run it directly in a terminal and leave; see
`docs/shipping-on-a-runner.md`.

### Reviewing and merging

| Command | What it does |
|---|---|
| `/kit:review-copilot` | The unattended half. Takes automated review findings one at a time and verifies each against the code before acting, recording the reasoning for every one in the commit body. A CI gate calls it with `unattended` once a review has landed on a PR — see [tending on a CI runner](tending-on-a-runner.md). |
| `kit:visual-review` | A skill, listed here because it is the way to review a PR — the other side of the workflow: ask Claude to review PR `<n>`. Three independent votes give the advice; attended, it probes a code-only suspicion in a review worktree. On a colleague's PR it drafts questions for the author, and it posts nothing unasked on any PR; on your own, `/kit:review-copilot` is the fix loop. |
| `/kit:resolve-conflict` | Unsticks a PR stalled on a merge conflict, after its review round has closed. Merges the base in, puts any resolution that changes behavior in front of you, checks only what the conflict touched, pushes, then runs the ship gate once on the pushed head. A ship pass's `land` phase runs it too: attended through you, unattended resolving only mechanical conflicts and parking, with nothing pushed, where the two sides disagree about behavior. |
| `/kit:walkthrough` | Verifies a branch in-app one step at a time, against a checklist derived from the issue's acceptance criteria and the diff. The position lives in a file, so a bug found mid-walk detours into triage and returns to the same step. |

### Housekeeping

| Command | What it does |
|---|---|
| `/kit:worktree-gc [target]` | Reclaims worktrees by hand — one named target, or a sweep of all of them. The same sweep runs on its own at the top of every `/kit:ship-ticket`; this is how you ask for one in between. Removes a worktree when it is free, and deletes its branch only where GitHub accounts for the tip. Sweeps the untracked husks `git worktree remove` leaves behind. |

### A command another prompt hands off to needs a `description`

Claude Code merges commands into the same listing as skills, but a command with
no `description:` in its frontmatter is absent from that listing — and the Skill
tool accepts only names the listing carries. So a prompt telling the agent to
invoke an undescribed command produces a refusal and a hand-back asking the user
to run it themselves, which is the whole handoff lost. Nothing fails loudly: the
call site reads fine and the refusal comes at run time, with nobody watching — so
give the command a description in the same change as the handoff.

Reading the command file by path is not the fallback it looks like. `$ARGUMENTS`
stays unsubstituted and the frontmatter is ignored, so the agent imitates the
command instead of running it. A handoff reaches its target through the Skill
tool, under the name the tool takes — `kit:design`, with no leading slash — or it
does not reach it at all.

**The test is per call site, not a fixed list.** A command needs a description
when some prompt tells the agent to invoke it; `design`, `commit`,
`new-pull-request`, `review-copilot`, `resolve-conflict` and `worktree-gc` carry
one because that is true of them today. Adding a handoff is what adds a target,
so check the one you are writing rather than trusting this sentence to still be
exhaustive.

**Naming a command is not handing off to it.** A prompt that offers the user a
command, or cites one to say where a boundary falls, needs nothing from the
listing — the slash form is the right spelling there, because a person is who
reads it. Only an imperative aimed at the agent is a handoff.

A command nothing hands off to has no `description`, deliberately. Those are
entry points a person invokes by name, and an entry point that self-starts is the
failure the omission prevents. It is also why each description's "Use when" names
its callers rather than its topic: being listed is what would otherwise let the
model reach for the command on a subject nobody handed it.

`disable-model-invocation: true` would guarantee no command self-starts, but it
also blocks a scheduled task whose prompt *is* the command — which is how
`/loop 20m /kit:ship-ticket unattended` and `ship-startable.sh` run — so staying
unlisted is the weaker tool that costs nothing.

### Only work that starts its own turn names a model

A `model:` or `effort:` in a prompt file's frontmatter does not stay with that
file. It applies for the rest of the current turn, so it lands on whatever runs
after it in the same turn — the caller included. An unattended
`/kit:ship-ticket` is one turn from selection to hand-off, so a cheap model
pinned on `kit:commit` would carry the rest of the ticket after the first commit,
and an effort pinned on an axis skill would drag down the pass that consulted it.

So the override belongs only where the turn it governs is the file's own:

| Prompt file | May name a model or effort |
|---|---|
| A plugin subagent | Yes — it runs isolated, and its turn ends when it hands back. |
| A skill with `context: fork` | Yes — the same isolation. |
| A command a person invokes | Yes — the invocation starts its turn. |
| A skill that runs inline | No — run it isolated instead, as either of the first two. |
| A command another prompt hands off to | No — the Skill tool runs it inside its caller's turn, which makes it inline. |

**A subagent's pin is a default, not a lock.** Claude Code runs a subagent on
the first of these that names a model: a model passed on the Agent call, then
the `model` in the agent's own frontmatter, then the
`CLAUDE_CODE_SUBAGENT_MODEL` environment variable, then the model of the session
that launched it. A frontmatter `model: inherit` counts as naming one — the
launching session's — and outranks the variable. So a prompt that launches a
pinned subagent passes no model — the pin is the kit's choice, and a model
written into the call puts whatever the caller happened to run in its place.

The operator's lever sits outside that order. With
`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` set to `1`, Claude Code ignores every agent's
`model` field and refuses a model on the call, and runs each subagent on
`CLAUDE_CODE_SUBAGENT_MODEL`. The variable set alone reaches only an agent that
pins nothing.

`scripts/lint.sh` fails on the fourth row and names the file. It does not hold
the fifth: a `description` is the frontmatter sign of a handoff target, but
`design`, `review-copilot`, `resolve-conflict` and `worktree-gc` carry one
beside a model pin today, so a check would fail the kit as it stands. Those four
are an open exception to this row, and until they are settled the row is this
section's to carry when a handoff is added.

## Skills

| Skill | What it does |
|---|---|
| `kit:behavior-placement` | Where behavior belongs — model, domain object, or service — and whether the app already derives the answer. |
| `kit:rails-codebase-design` | The axis `/kit:design` scores approaches on: the six properties of a well-shaped object, the counts that fire when one is missing, and an explicit list of what is *not* a finding — so a pass doesn't manufacture dependency-injection friction a Rails codebase never had. |
| `kit:rails-load-bearing-specs` | The axis for judging one RSpec example: whether breaking the code it covers would break it. Three categories that convict a deletion candidate, each with the evidence it needs, and a not-a-finding list that is the load-bearing half. The unit of a finding is a single `it`, never a file. |
| `kit:asking-a-human` | The axis for a question a pass puts to a person, in the role `kit:rails-codebase-design` plays for object shape. The register belongs to the reader, and the evidence is the **reach** — the entry points that get to the thing being decided, enumerated from source and never weighted, because whether a path is travelled is the reader's to say. "I searched and nothing declares a path to this" is a valid answer and usually names the defect. `kit:park` holds a park's comment to it, and the attended turns in `/kit:design`, `/kit:triage` and `kit:grilling` hold their questions to it. |
| `kit:improve-codebase-architecture` | The scan `/kit:architect` opens with when the topic is "this area feels wrong". Walks an area for the counts in `kit:rails-codebase-design`, takes in, as leads, the findings of shape reviews on PRs that merged labelled `kit-shape-lead` since its last epic over the same scope, discards everything on its not-a-finding list, and publishes an HTML report to `plans/` ranked strongest to weakest. Adopted from mattpocock/skills; the local fork swaps upstream's module/depth/seam vocabulary for the one `kit:rails-codebase-design` defines, makes "name the caller it costs" a gate rather than a nicety and pairs it with the **reach** a chooser ranks on — the entry points that get to the candidate, stated but never weighted, and reported as searched-and-not-found rather than discarding the candidate — writes the report into the repo instead of `$TMPDIR` where it is unrecoverable, and **files its `Strong` band as tickets under an `epic`** — the children carry the empty blocking marker and the `improve-codebase` kind, and the run walks them through `/kit:triage` strongest first, so `/kit:list improve-codebase` names the settled ones and `/kit:ship-ticket <number>` takes them one at a time. Everything below that badge stays on the page as an offer. |
| `kit:domain-modeling` | Writing the project's glossary and its ADRs, at the three points where the model actually changes: a term argued in `/kit:architect`, a concept named or an alternative rejected in `/kit:design`, and the two artifacts a `kit:improve-codebase-architecture` scan leaves behind. Owns both formats: `CONTEXT-FORMAT` for a glossary entry, `ADR-FORMAT` for a decision. Adopted from mattpocock/skills; the local fork names where it's reached from and adds two rules upstream lacks — **an ADR must not restate a mechanism a doc already owns**, which is the way these directories actually rot, and **an entry is written only in the checkout of the ticket that lands it**, recorded into the caller's plan or ticket anywhere else, so a settled term never sits uncommitted on the default branch. |
| `kit:grilling` | The confirmation pass over a converged direction or a ticket's boundary. Adopted from mattpocock/skills; the local fork diverges hard. It fences the pass to what the change actually builds and parks everything adjacent, and it **asserts rather than interrogates** — stating what it takes to be true with the evidence, so the user corrects rather than answers. A question is earned only where choosing differently changes performance, testability, or maintainability, and then it carries one alternative rather than a menu. An edge case that cannot name the input and the path reaching it is not raised at all. |
| `kit:to-tickets` | Cuts an epic into tracer-bullet tickets, each declaring which tickets must merge before it can start. Adopted from mattpocock/skills; the local fork adds a machine-readable edge marker so `/kit:ship-ticket` can pick them up on its own, an out-of-scope section so each ticket stands as its own brief, and a final **walkthrough ticket** for the sets whose composed result only a person can judge — blocked by every slice, routed to a human, its acceptance the walk itself, and continuing as a `/kit:polish-ticket` when the walk finds something. |
| `kit:show-me` | Explains the current topic visually — pseudocode, a call or component tree, a Mermaid diagram, a shape-matched `diff`, or one focused HTML page — picking the smallest view that makes the point. User-invoked only (`/kit:show-me`). Adopted unchanged from humanlayer/skills. |
| `kit:writing-tickets` | Lean issues that state the problem and the decision without freezing an implementation. |
| `kit:ticket-artifacts` | Where a plan, brief, or walkthrough is stored and how it's found again. One marked comment per kind on the issue is the store — updated in place, so an issue never accumulates superseded copies — and `plans/<n>-<kind>.md`, kept out of git, is a cache of it. Collapses three storage rules and three recovery paths into one, and gives the walkthrough a life beyond the worktree it was written in. |
| `kit:shape-review` | Judges the object shape one pull request's diff introduces, placement included, on `kit:rails-codebase-design` — the reviewer for a PR whose author was an unattended agent, and, through `shape-reviewer`, one of the three votes `kit:visual-review` takes its advice from. Names the changed front-end components and templates that axis does not reach, rather than passing them as clean. Asks the author, as a question rather than a finding, about a migration column the model already derives. Prints one marked comment for a person to post or edit, and changes nothing; `/kit:review-copilot` addresses a posted one on the PR's own branch. Run it as `/kit:shape-review <pr>`, or `/kit:shape-review <base> <head>` for a diff with no PR yet; `kit:ticket-loop` runs it too, in `simplify` before the PR opens, applying each uncontested finding there, and in `hand-off` over only what the review round added. |
| `kit:reshape` | The in-flight reshape a shape hold offers. Ranks moves across the namespaces the held PR touched, each with the call sites outside the diff it would reach, and commits the one the person picks on the held branch, with no ticket — or files it as a ticket blocked on the issues the held PR closes. `kit-hold` stays. |
| `kit:startable-tickets` | What makes a ticket one an agent may pick up unbidden — the `ready-for-agent` candidate query, the five conditions, and what `epic`, `kit-blocked`, and the `kit-blocked-by` marker each mean. One home for a rule more than one command reads, and it owns the batched lookups too — the candidate query's explicit `--limit` matters, because `gh issue list` truncates at 30 newest-first and the tickets it drops are the lowest-numbered ones a sweep is defined to take. |
| `kit:start-ticket` | Reads an issue, creates an isolated git worktree off the project's base branch — or delegates to your project's own worktree command — wires up gitignored runtime files, and applies the qualification test that decides whether the approach is settled: a **plan** must exist, as the marked comment or written inline in the body. A body that merely reads as settled does not qualify. Shared mechanism rather than an entry point — `kit:ticket-loop` invokes it as its first phase and goes further. |
| `kit:ticket-loop` | The seven phases between a chosen ticket and a merged PR — `prepare`, `freeze`, `tdd`, `simplify`, `open-pr`, `hand-off`, `land` — and the one substitution that separates attended from unattended: a gate is a question when someone is there, a rule when nobody is, and a `kit:park` where no rule decides. Its `SKILL.md` is the orchestrator — flow, gates, parks, report — and each phase is a file beside it, run in its own `kit:ticket-phase` agent. Shared mechanism rather than an entry point; `/kit:ship-ticket` picks the ticket and invokes this. Its phase ids are the handle `/kit:polish-ticket` and `/kit:walkthrough` re-enter at. |
| `kit:park` | The stopping shape every unattended command uses: comment the *decision* the issue needs rather than the symptom, apply `kit-blocked` with the reason in the body, leave the worktree and its commits in place, report it. Owns the two failures either side of it — guessing to avoid a park, and parking to avoid thinking — and the rule that a park inside a nested command is not parked twice. Because it writes to GitHub it needs no memory, which is what makes `/loop` over an unattended pass safe. |
| `kit:worktree-reclaim` | The other end: reclaiming a worktree, one named target or a sweep, attended or not. Splits the directory from the branch — a checkout is restorable in one command, so freeing one costs nothing, while a branch is deleted **only where GitHub accounts for its tip**. That test is why the skill exists: a squash-merge and work that was never pushed produce an identical `git branch -d` refusal, and every previous copy read it as the first and force-deleted the second. Its mechanical half is `scripts/worktree-reclaim.sh`, pinned by `tests/worktree-reclaim.sh` against throwaway repositories. |
| `kit:worktree-conventions` | Where worktrees live and who creates them — delegates to the project's own command when it has one, and detects the resulting path from git rather than assuming it. See [worktrees](worktrees.md). |
| `kit:project-rules` | One lookup for every kit section — the toplevel and sub-project `CLAUDE.md` and the `CLAUDE.local.md` beside either, read once per pass. **Per section, the nearer file wins, and at the same level `CLAUDE.local.md` beats `CLAUDE.md`**; sections are never merged. It is also the one translation from a canonical label name to the project's own, or to none. It exists so a rule a developer wrote somewhere reasonable is not honoured by one reader and missed by the next, and so a setting the kit remembers lands in `CLAUDE.local.md` rather than a file the project tracks. |
| `kit:working-files` | Where the kit keeps a project's working files — the plan cache, the PR scratch notes, the glossary, the ADR directory and the pages `kit:visual-pr` and `kit:visual-review` write — read from `## Working files`, or `## Visual PR and review output` for the pages, each with a default. Every reader asks it rather than building the path, so a project that moves one moves it for all of them. It also keeps a local one out of git through the clone's `info/exclude`, **never a tracked `.gitignore`**: these writes run from the main checkout, where an added line is a change no ticket owns. |

## Agents

Each runs isolated and hands back one answer, so its survey never enters the
session that launched it. Its launcher passes no model, and each pins its own.
`kit:ticket-phase` pins `inherit`, so a phase runs on the orchestrating session's
model even where a project sets `CLAUDE_CODE_SUBAGENT_MODEL`, which is for its
discovery agents rather than the implementer. The operator's levers
over a phase are the session's model — `/kit:ship-ticket`'s pin, or
`ship-startable.sh --model` on the runner — and
`CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, which overrides it as it overrides every kit
agent.

| Agent | What it does |
|---|---|
| `kit:ticket-phase` | Runs one `kit:ticket-loop` phase from its file, in a context holding only the flow, what it reads from the durable records and the earlier phases' hand-backs, and returns one phase hand-back. The loop launches one per phase, so a long run follows every phase's instructions as reliably as a short one. Pins `inherit`: it runs on the session's model — `/kit:ship-ticket`'s pin, or `ship-startable.sh --model` — unless `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on. |
| `kit:reclaim-sweep` | Runs `kit:worktree-reclaim` as an unattended sweep and hands back what it reclaimed and held. `/kit:ship-ticket` launches it before selection. |
| `kit:test-writer` | Writes a ticket's failing acceptance tests from its acceptance criteria alone, one new spec file per criterion. `kit:ticket-loop` launches it in `freeze`, only for a plan designed unattended, and commits what it wrote before `tdd`, which may not edit it. |
| `kit:shape-reviewer` | Runs `kit:shape-review` on a PR or a pair of refs and hands back its marked comment. `kit:ticket-loop` launches it in `simplify` and `hand-off`. |
| `kit:reshape-inventory` | Gathers the scope, shapes and ranked candidates `kit:reshape` decides on. |
| `kit:design-grounding` | Reads the code a ticket will change and the conventions that bear on it, and hands back the facts it established, each cited `file:line`, without the text it read. `/kit:design` launches it in step 1. |
| `kit:criteria-reviewer` | One of `kit:visual-review`'s three votes: the diff judged against the ticket's acceptance criteria, blind to the plan, the PR body and every review. |
| `kit:stakes-reviewer` | One of `kit:visual-review`'s three votes: what being wrong would cost and whether the change can be undone, judged blind to the PR's intent. |

## Assumptions

These commands assume **GitHub** (via `gh`) and **git worktrees**. `/kit:ship-ticket`
additionally assumes a test suite it can run per-file.

**On stacks.** The workflow was developed on Rails, but the commands are the
generic path and I keep it honest: `/kit:commit` reads your test, lint, and security
commands from `CLAUDE.md`, the manifest, or CI rather than assuming them, and
`kit:ticket-loop` `tdd` uses your project's test framework with the RSpec form
shown as a worked example. The Rails opinions live in a hook you opt into, not in
the commands. What's left is labeled — the encrypted-credentials wiring in
`kit:start-ticket` is marked as an example to adapt. If you hit an assumption that
isn't marked, that's a bug.

`kit:start-ticket` resolves paths with `git rev-parse --show-toplevel`, so there's
nothing machine-specific to edit before use.

**A ship gate is opt-in.** A project whose merge needs a locally posted status — a
signoff its CI cannot produce — names the command that posts it under
`## Ship gate` in `CLAUDE.md` (`- run: bin/ci`). `kit:ticket-loop` `hand-off` runs
it once, after the review round's last push, and a non-zero exit keeps the PR in
draft. A project without the section never runs its full suite from the loop.
The gate attests the SHA it ran on, so a run before a push never counts. Every
caller, `/kit:resolve-conflict` included, runs it once after the last push, and
the status being required is what makes pushing first safe: a head that breaks
something can be pushed, but it can't merge.

**Review sources are declared too.** `## Review sources` in `CLAUDE.md` lists the
automated reviews a project runs (`- copilot`, `- claude-review`); absent, both
are expected. `hand-off` waits only on what it lists, and the round reports an
unlisted source as not run rather than missing. Naming `claude-review` is also
what opts a project into the on-create review, and an absent section is not an
opt-in — so a project running the hook names both sources, or `hand-off` waits
for a review nobody posts.

**So are a project's own review triggers.** `## Review triggers` holds one bullet
per case where the project wants a person to look, in its own words. A bullet may
end `— cleared by: <spec>`. `stakes-reviewer` judges each one the diff meets
alongside the kit's own stakes, reading the section from the PR's base branch so
a PR cannot change what it is judged against, and votes investigate on any that
stands; `kit:visual-review` carries that vote into its advice. A project trigger
only adds: it never removes or softens one of the kit's. Absent, the stakes vote
rests on the kit's set alone.

**So is whether drafts run the full checks.** `## Draft checks` with `- full`
tells `hand-off` that a draft's green is the ready PR's verdict, so it arms
auto-merge the moment it marks the PR ready instead of first waiting for the
transition's run to register. Absent, it waits — the safe reading for a project
that skips steps on drafts under the same check names.

**So is whether frozen tests outlive their ticket.** `## Frozen tests` with
`- leave` tells `hand-off` to remove a ticket's frozen acceptance tests from its
branch once they pass the hand-off check, before the ship gate and arming, so
the merge brings none of them to the base branch. The PR's commits and body
still carry each file and its runs for the reviewer. Absent, they merge with the
PR. `freeze` *Leaving with the merge* owns the removal.

**And whether a hold is enforced.** `## Hold check` with `- required` says the
project runs a required check that fails while `kit-hold` is on a PR. `hand-off`
then arms auto-merge on a held PR as on any other, so removing the label is all
a person does to let it merge. Absent, a held PR is marked ready and left
unarmed.

**And whether the kit arms auto-merge at all.** `## Auto-merge` with `- off`
leaves every PR the kit opens for a person to merge, held or not; `- method:
merge` (or `rebase`, `squash`) is the method every arm uses. A repository that
does not allow auto-merge reads as `off` without a declaration. `kit:ticket-loop`
`hand-off` owns the default and the report.

**So is how a pass takes screenshots.** A visual PR is captured by default. A
project whose policy needs more than three lines (signing in for itself,
seeding what a criterion shows) writes it as a `pr-screenshots` skill in
`.claude/skills/`, and the kit hands capture to it. A server the project
declares in `## Worktrees` is the kit's to boot, so a skill is handed its URL
rather than booting one. A
smaller policy fits `## Screenshot capture`, which names what captures and how it
signs in to the app. `kit:visual-pr` owns the format, the
order the two are looked for in, and the default when a project has neither.
**A project declares capture, never upload.** The kit uploads every captured
image itself, through `gh --attach`, the same way attended and unattended and
with no browser — so a `pr-screenshots` skill may hand back a local image path,
and an unattended pass needs nothing declared to attach. `kit:visual-pr`
*Screenshots* owns how.
Both are read from the PR's base branch, never the branch being shipped, so no
pass can write its own capture policy, and none uses the person's own signed-in
session for the app unless a merged policy says it may.

**So is where the kit's working files live.** `## Working files` is what
`kit:working-files` reads; the skill owns its format.

**External commands these call.** Beyond the [companion skills](companion-skills.md),
the workflow invokes `/simplify` (`kit:ticket-loop` `simplify`), `/loop` (drives
`/kit:ship-ticket` over the backlog), and optionally `/target-debug` (reads the `tickets/` notes
`/kit:new-pull-request` writes). Each degrades to a skipped step if you don't have
it, rather than failing.
