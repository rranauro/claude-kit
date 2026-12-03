---
name: rails-load-bearing-specs
description: The axis for judging whether one RSpec example is load-bearing — the positive definition, the three categories that convict a deletion candidate and the evidence each needs, and what is not a finding. Use when pruning a spec suite, when judging whether one example earns its place, or when another skill needs the load-bearing vocabulary.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

# Rails Load-Bearing Specs

The axis for scoring **one example**. This is vocabulary and measurement, not a
procedure: it gives whatever step invoked it something to convict a deletion
candidate on, and something an adversarial pass can check rather than argue.

`kit:rails-codebase-design` scores the shape of a class. This scores whether the
suite would notice that class being wrong. Neither decides what to delete; the
invoking command owns that.

**The unit of a finding is a single `it`.** A spec file is rarely wholly dead,
and "prune `foo_spec.rb`" is a diff nobody can review — the reader has to
re-derive the judgement for every example in it. Name the example, hold the
evidence that convicts it, and let the file's other examples stand on their own.

## 1 — What a load-bearing example looks like

An example is **load-bearing** when breaking the code it covers breaks it.
Change the production line it exercises to something wrong, and this example is
what turns red.

That is the whole definition, and it is deliberately not coverage. Coverage says
the line ran. This says the suite *notices*. A line can run under a dozen
examples and still be free to return anything at all.

**Wrong means wrong by something other than the example.** A declaration — a
validation, a constant, a configuration value — has no wrong value except the one
an example repeating it disagrees with. Changing it reddens that example, and the
red is the repetition: nothing the application does was broken, so nothing was
noticed. §2 convicts such an example as a restated declaration.

Two consequences worth stating, because each is a place the definition gets
read too narrowly:

**A wrong value is one way to be wrong; so is a missing effect.** An example
asserting that the record was enqueued, that the callback fired, that the
association was touched, is load-bearing over behavior no return value carries.

**Load-bearing is a property of the pair, not the example.** The same assertion
is load-bearing over the code that produces the value and dead weight over the
code that merely passed it along. Name which production code an example holds up
before judging it; an example with nothing named on the other side has not been
assessed yet.

## 2 — The three categories

Ordered by descending convictability. Each carries its own evidence rule,
because they are not equally provable and a pass that convicts them all on
reading is wrong about two of them.

**No category convicts on absence.** An example with no evidence against it is
unassessed, not a candidate — and saying which of the two it is, every time, is
what keeps a pass from converting its own unfinished search into a deletion.

### Tautology — evidence is local and quotable

The assertion says nothing the setup or a declaration did not already say.
It never notices the application doing anything wrong.

The three shapes:

- **The assertion restates the setup.** A value is stubbed, computed nowhere,
  and asserted back. It passes whatever the production code does.
- **A mock asserts the mock.** The double is told to receive `foo` and then
  asserted to have received `foo`, with no production object between them.
- **The matcher restates a declaration.** `validates :name,
  presence: true` and `it { is_expected.to validate_presence_of(:name) }` are
  one line written twice in two notations. So are a constant and an example
  asserting its literal, and a configuration value and an example reading it
  back. Changing the declaration reddens the example, and §1 says why that red
  is not load-bearing.

**What convicts:** two lines quoted together, checkable without running
anything — which is why this category is first. For the first two shapes that is
the setup line and the assertion line, inside the same example. For a restated
declaration it is the declaration line and the assertion line, across the
production file and the spec file.

**Asserting what the application does with a declaration is not this shape.** A
record refusing to save without a name, the error a user is shown, a computation
using the constant — each is behavior derived from the declaration, and the
example holds it up. Where an example could be read either way, read it as
derived.

### Covers dead code — needs a runtime witness

The example holds up production code no live path reaches. If nothing calls it,
nothing notices it being wrong.

**Static call-site search cannot convict this in Rails.** `grep` finds direct
sends and nothing else, and the framework is built out of the other kind:

- callbacks registered by symbol — `before_save :normalize_phone`
- `send`, `public_send`, and `method(...)` with a computed name
- methods reached only from ERB, HAML, or a partial named by a variable
- `respond_to?`/`respond_to_missing?` dispatch
- serializer and presenter attribute lists, which name methods as data
- jobs and mailers enqueued by class name as a string
- STI subclasses instantiated from a `type` column
- controller actions reached only through `config/routes.rb`
- scopes and enums whose methods the framework generates

Convicting on a clean grep deletes the only example that would have caught a
live path, and the deletion is silent until the path runs in production.

**What convicts: a runtime witness.** An observation that the code did not
execute, admissible only when both hold:

- **It comes from production or CI**, not from a local run. A developer's
  machine exercises the paths that developer thought of.
- **Its window covers the path's known cadence.** A request path needs days; a
  monthly rake task needs a month. A window shorter than the cadence witnesses
  nothing, and reporting one as evidence is the failure this rule exists to
  prevent.

How a witness is produced is out of scope here — coverage in CI, a call-site
tracer, an APM trace, an instrumented deploy all serve; the two rules above are
what admit whatever it produced.

### Contradicts a stated requirement — the narrow one

The example asserts behavior that a live requirement artifact says is wrong: an
acceptance criterion, a `CONTEXT.md` definition, an ADR, a specification the
project actually keeps.

**Contradiction is the whole category.** Most repositories hold no artifact
stating their requirements, so "no requirement was found for this example"
convicts exactly the examples whose reason nobody remembers — which are the ones
worth keeping.

**What convicts:** the artifact and the assertion, side by side, saying opposite
things.

**The finding is that two live statements disagree.** Which one is wrong is a
person's call, and the code may be the half that changes. Say what disagrees and
stop there.

The cost, accepted deliberately: this category yields almost no deletion
candidates. That is the category working, not a gap to widen.

## 3 — What is not a finding

Raising any of these is the failure this axis exists to prevent. An example
resting only on one of them is not a weaker candidate; it is not a candidate.

- **A named unit's interface is its own requirement.** A model, controller,
  view, concern, or service with an example per public method and per hydration
  path needs no further justification for them: the public method *is* the
  requirement. This refuses the second and third categories for those examples,
  and only those two — an example asserting the double it just set up is a
  tautology wherever it lives, and exempting whole layers would exempt exactly
  the files where tautologies collect.
- **A spec named for a bug or an issue number.** `it "does not double-charge
  (#4417)"` *is* the requirement artifact. It is the strongest evidence in the
  repository that someone once needed this, and the third category above reads
  it as such.
- **A characterization spec pinning behavior nobody remembers choosing.** It is
  the record of what the system does, held for the change about to alter it, and
  the third category above is written the way it is because of these.
- **A boundary, nil, or empty case that reads as trivial.** Triviality is not
  tautology. `nil` handling asserts a real branch, and the assertion does not
  restate the setup — the setup is an absence.
- **A request or system spec that walks a whole path.** Its assertions are thin
  relative to the setup by construction; the path is what it holds up. One of
  its assertions checking what a lower layer computes is a different claim — a
  misplaced assertion, which only running the suite against that layer
  proves, never this axis.
- **Slow, verbose, or duplicative.** Those are true of load-bearing examples too.
  A cost claim is a different axis with different evidence and a different
  disposition — a tag and a runner flag, not a deletion — and it belongs to
  whether the example is excludable from the default run, never here. And
  "another example already catches this" is a claim reading cannot settle: it
  is subsumption, which only running both proves, never this axis.
- **Heavy stubbing around a real subject.** Some isolation is legitimate, and
  reading cannot tell which. Only a mock asserting the mock is a tautology here;
  anything wider is over-stubbed, which only running proves, never this axis.

The check that settles a candidate: **name the production code the example
holds up, and say what could go wrong there that only this example would catch.**
Name both and the example is load-bearing, whatever else is unlovely about it.
Name the code but nothing only this catches, and one of the three categories
above has to say which and produce its evidence. Fail to name the code at all,
and nobody has assessed it yet — which is not the same as it having no value,
and reporting it as a candidate is how a suite loses the examples it needed.

## 4 — What a pass reports

The sections above decide what may be claimed. This one says what is said,
because a pass that convicts correctly and then narrates its reasoning has
buried the two lines the reader came for.

**The output is one line per convicted example, and nothing else.** Each line
carries the example's `file:line`, the category that fired, and the evidence in
a clause. A restated declaration is reported as `restated` rather than
`tautology`, its evidence naming the declaration's `file:line` — the one
tautology whose proof spans two files:

```
spec/models/order_spec.rb:412   tautology   stubs #total, asserts #total back
spec/models/order_spec.rb:518   restated    order.rb:31 presence validation
```

Enough to check the call without reading an argument for it. The full evidence
the category required still exists and is produced on request — this is what a
pass volunteers, not what it had to establish.

Two things join that list, and nothing else does:

- **An example a category reached and could not convict**, one line, marked
  unassessed. Away from a runtime witness that is the dead-code category's
  ordinary outcome, and it is worth saying: the axis declining to convict is
  what the reader needs to know. An example no category reached is not this —
  it earns no line.
- **The sentence "nothing convicted"**, where that is the whole result.

```
spec/models/order_spec.rb:96    unassessed  no witness for Order#recalculate!, monthly cadence
```

Keeping an example is the normal case and produces no output. Most examples in
most files are load-bearing, and section 3 lists the ones that are emphatically
not candidates — reading that list aloud is the reasoning leaking out.
