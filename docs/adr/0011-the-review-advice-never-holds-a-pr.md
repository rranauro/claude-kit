# The review's advice never holds a PR

The Claude review's advice — trust automation or requires investigation — never
holds a PR by itself, in either mode. It is advisory: the review round's summary
quotes it, with each investigate reason and the agent it came from, and the
person who owns the PR reads it and decides whether to hold. A round still holds
for its own two reasons, an escalation or a finding left for the person. This
supersedes #407's criterion that an unattended round holds on that advice.

## Considered Options

**An unattended round holds on requires-investigation advice, because nobody
else will read the votes before the merge.** The reasoning #407 used. Rejected:
it makes an advisory verdict a gate, so every PR an unattended round tends can be
stopped by three votes nobody has read yet, and the holds pile up. The person who
owns the PR reads the review; a pass does not decide the hold for them.

**Mark the advice with a separate, non-blocking label.** Rejected: new
vocabulary nobody asked for, when the round's summary already carries the advice
to whoever reads the PR.

## Consequences

A PR whose review advises investigation can merge unattended if the round
escalated nothing and left nothing for a person. The advice reaches its owner
only through the summary and the review comment, so a review that lands after
the round's wait is not quoted at all.
