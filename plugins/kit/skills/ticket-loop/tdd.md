# Phase 3 · `tdd` — Test-first implementation

Identical in both modes; there is no gate here, only the convergence rule at
the end.

Use the project's own test framework and layout — read them from the project's
rules, the manifest, or CI config rather than assuming. The Rails/RSpec form below is the
worked example; substitute the equivalent for your stack.

**Frozen tests are not yours to edit.** Where `freeze` froze files, the
implementation has to make them pass as written: never edit, move or delete one.
Your own specs go beside them. For a bug, the frozen failing-case file is the
test that would have caught it — write no second one. A frozen test that will
not go green is the convergence rule at the end of this phase, not a test to fix.

**Test placement — extend before adding.** For each requirement in the plan, find
the existing test covering the surface you are touching:

- Modifying an existing method → extend its existing test file. A new group, not
  a new file. *(Rails: `spec/<type>/<name>_spec.rb`, a new `describe`/`context`.)*
- Adding a public method to an existing class → same; a new group for that method
  in the existing file.
- Adding a brand-new unit (class, module, component) → a matching new test file.
  The new file is justified by the new production unit, not by new behavior.
- Cross-cutting, with no obvious owner → attended, ask where the test belongs.
  Unattended, put it with the surface the plan names first.
- A frozen file is never the one to extend, even where it covers the surface —
  add beside it.

Then, per requirement:

1. Write the test in the file selected above.
2. Run that single example and confirm it fails as expected. Targeted runs need
   no permission. *(Rails: `bundle exec rspec <path>:<line>`.)*
3. Implement the minimal change. Re-run the example; confirm green.
4. Run the broader test file for regressions. Naming another *file* is fine;
   widening to its directory is not.
5. At sensible checkpoints, invoke `kit:commit` via the Skill tool. Do not push
   from inside it.

**When the change adds or moves a class, run `kit:behavior-placement` first** —
model, domain object, or service, and whether the app already derives the answer.
If it lands somewhere the plan did not anticipate, that is not automatically a
stop: the plan records direction, and placement is what that skill decides. Stop
only when the answer contradicts something the plan actually argued.

**If the project registers a commit-time gate hook, expect `/kit:commit` to be
blocked and to fix what it reports** — that is the gate working. A gate you
cannot satisfy after a genuine attempt is a stop, not a thing to route around;
the hook is a boundary somebody set on purpose.

**When the work will not converge** — a spec that will not go green after a real
attempt, a requirement the code cannot support, a migration needing production
reconciled — attended, surface it and stop. Unattended, park: an implementation
fighting the plan is telling you the plan was wrong, and that is a human's to
settle.

**When the test that will not go green is a frozen one**, the question is
whether the test or your reading of the criterion is wrong, and only a person
rules on that. **A frozen test that errors** — on load, in a factory, in setup —
is not that question: `freeze` step 3 proved it red for the right reason, so the
error is something your change broke, and yours to cure. It never grounds a
claim against the test.

A claim cites the **criterion, never the plan** — the plan is the reading the
writer was kept from, so it cannot settle what the criterion asks. It shows:

- the criterion, quoted;
- the frozen test at `path:line`, the reading of the criterion it encodes, and
  its failure's first line;
- your reading, carried by a green spec of your own at `path:line` — a reading
  no test of yours passes is not yet a reading;
- the reach: the criterion's observable surface, and that nothing is opened or
  merged for this ticket until the claim is answered;
- its exits, in these words: "reword criterion N to rule against the test, or
  clear this to keep the test".

Every disputed test goes in **one comment**, the same in both modes. Ask as
`freeze` *Asking for a ruling* says, reason `disputed`. Applying the ruling is
`freeze`'s, never this phase's: attended, the claim goes back as a `gate`, and
the orchestrator runs `freeze` with the answer before it relaunches `tdd`.

## Hand back

`done`, with the commits this phase made, one line each.
