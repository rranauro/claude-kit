# Why I built this

**Better designs, not faster typing.** `/kit:architect` and `/kit:design` are the
foundation — an argument with the model about the problem, and then about the
shape of the answer, before any code exists. What comes out is a design that's
easier to debug and needs less hand-holding, which is what makes it reasonable to
hand the coding to the model.

They're deliberately separate. A conversation that has somewhere to be stops
being a conversation: if every session ends in tickets, the model starts
narrowing options in turn two so a decision can be reached. `/kit:architect` is
allowed to end unresolved. `/kit:design` is where rigor is unconditional, and you
only enter it once you know what you're building.

`/kit:triage` is the same rigor applied to work that arrived instead of work you
started. It exists because of a specific failure: an issue can reach an agent
having never been grilled, and the decisions nobody asked about come back as
follow-up tickets. More than one follow-up per ticket doesn't converge. So triage
grills the *boundary* — which adjacent decisions this ticket forces but doesn't
settle — before `/kit:design` prices an approach against a scope that was never
examined. Once an approach exists, widening means re-pricing, so the question has
to be asked first or it doesn't get asked at all.

None of the three is the final word on scope. **The pass closest to
implementation wins:** architect draws the boundary with no code open, triage
grills it still with no code open, and `/kit:design` is the first one actually
reading what has to change — so if design finds the boundary in the wrong place,
it moves it. The price is that a widening is raised as its own question and
written back to the issue's acceptance criteria, so the PR still matches the
ticket it closes.

**Reviewing became the bottleneck.** Once construction got cheap, review was what
ate my time. GitHub is the substrate here, so the workflow automates that phase
where it can: Copilot reviews the PR the moment it opens, a headless Claude
review does too on every PR the kit opens from a person's session, and a ship
pass triages whatever landed through `/kit:review-copilot` before it takes its
own PR out of draft — with nobody watching.

**A bot review before a human one changes what humans do.** Findings verified
against the code land while the PR is still warm, so reviewers stop requesting
changes for things a bot would have caught and spend their attention on in-app
testing instead. `pr-review.sh` runs the same review by hand on a PR the kit did
not open, or when a second pass over an updated HEAD is worth it.

## What the orchestration adds

Techniques are the easy part. Everything between them is where the workflow lives:

- **Sequence and gates.** `kit:ticket-loop` is an orchestrator, not a technique. It
  knows the simplify pass runs *before* the PR exists, that auto-merge stays off
  until the first review round is answered, and that pushing waits for you. The
  ordering is the content — it's what stops you skipping the uncomfortable step
  because the code looks fine.
- **Detection, not prevention, for how a feature turns out.** A ticket's
  acceptance criteria are asserted on that ticket. Nothing asserts how the
  slices *compose* — whether the finished feature reads well — because that is
  not knowable until they exist. The tempting answer is a gate: hold the slices
  until someone looks. It costs the whole feature's unattended path to buy one
  verification, and a gate needs a spec, which this class of finding has none of
  until the feature exists. So `kit:to-tickets` cuts a walkthrough ticket instead
  — blocked by every slice, routed to a human, its acceptance the walk itself. The
  slices merge before anyone looks and a bad result is found afterward. That is
  the trade, taken deliberately: the finding arrives late, and in exchange it
  arrives at all, on a ticket that continues as a `/kit:polish-ticket` when the
  walk turns something up. So no slice of such a set is held for a look either
  — not by triage's or design's hold question, nor by a derived plan's kind: the
  walkthrough ticket is blocked on every slice, and a slice held for the look
  only that ticket takes would never merge. A hold for doubt is not a look, and
  still applies.
- **Frozen tests guard one handoff, not the codebase.** A derived plan's
  acceptance tests are written from the criteria alone so the implementer
  cannot grade its own work. That job ends when the PR merges. Kept on the base
  branch, they mostly protect wording, grow with every ticket, and either fail a
  later change that rewords a prompt or go stale with nothing running them. So a
  project can declare `## Frozen tests` `- leave`, and its regression net is the
  suites it keeps on purpose. The files leave from the PR's branch after the
  hand-off check, never from the base after the merge: a cleanup on the base
  commits to it, and leaves the tests there between the merge and the cleanup.
- **Handoff across a context boundary.** `/kit:design` stores a plan on the issue
  it belongs to, mirrored into an untracked local cache — `plans/` unless the
  project names another — that `kit:start-ticket` links into every worktree when
  it sits inside the repository, so the intended move is to converge, drop the
  plan, clear context, and run `kit:start-ticket` on it immediately — a clean
  window to implement in, against the repo the plan was written for. Storing it
  on the issue is what makes the boundary crossable by someone other than you:
  another machine, a second developer, a CI runner, a worktree that has since been
  deleted. The store crosses that boundary rather than banking decisions: `kit:start-ticket` asks whether the plan is still fresh and, when
  it isn't, verifies the plan's anchors against the repo before proceeding. A plan
  that sat a week is a prescription written against code that has moved — the same
  argument that keeps solutions out of tickets.
- **Worktree plumbing.** `git worktree add` gives you a checkout missing every
  gitignored file the app needs to boot. `kit:start-ticket` wires those back up, and
  enforces one worktree per issue — two is a trap that hides your own changes.
- **Nothing to adopt.** No label vocabulary, no triage states, no `docs/agents/`
  config, nothing written into a file you track. Where the kit offers to remember
  a setting it is your `CLAUDE.local.md` or nowhere, and a rule you state in your
  own words about labels, merging or PR bodies beats the kit's default. These
  commands read issues and open PRs; how you triage, label, and run your process
  stays yours.
- **A review loop that distrusts reviewers.** `/kit:review-copilot` merges findings
  from multiple bots into one bucket per line and checks each claim against the
  actual code before acting on it — a "missing nil check" on a provably non-nil
  path gets classified and dropped, not applied. Every decision, including the
  rejections, lands in the commit body so the reasoning is durable in git rather
  than lost in a chat log. Verification is what makes a finding actionable — the
  agreement signal on top of it is a bonus, not the load-bearing part: two
  reviewers landing on the same line independently makes a finding more likely
  to be real, never certain.

## The ideas behind it

Three opinions do most of the work here.

**Tickets should state the problem, not the solution.** `kit:writing-tickets` pushes
the outcome into vocabulary the app already has — not "output `data-field` names
are a superset of the input's," which sends someone off to write a parser, but
"the redesigned component must still declare every field the original declared,"
which sends them to the schema.

**Behavior decisions belong with the human, not the model.** Model, domain object,
or service is a structural call you live with, so `kit:behavior-placement` hands you
the priority order and the smells that mean you got it wrong — the loudest being
a `Service.call(model:, …)` whose body mostly reads from `model`.

**Converging isn't the same as being right.** A design conversation converges on
whatever it drifted toward. `/kit:design` ends with an adversarial pass over the
agreed direction before the plan gets written, on the theory that the decision
nobody argued about is the one most likely to be wrong.
