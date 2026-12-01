---
name: park
description: Stop an unattended pass at a question only a person can answer — the comment, the kit-blocked label, the worktree left in place, and the report line. Use whenever a command running without a user reaches a decision it may not make.
license: MIT — Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

# Park

An unattended pass reaching a point where a human is genuinely needed. Nobody is
there. **Parking is what you do instead of asking** — the sanctioned refusal:
visible, reasoned, and resumable.

Every command that runs without a user reaches this. `/kit:ship-ticket
unattended` parks a ticket; `/kit:design unattended` parks a design;
`/kit:review-copilot unattended` parks a finding it may not decide. One stopping
shape, described once here, so the reports read alike and a reader never has to
work out which command invented which variant.

Parking is not a failure state, and it is not an error. It is the interrupt this
whole scheme exists to make rare and to make legible when it happens.

## The protocol

1. **Comment on the issue with the decision it needs**, opening on
   `<!-- kit-park -->` on its own first line. Run
   `kit:asking-a-human` over the question first and write what it passes. That
   skill is the whole test for whether a question is fit to ask; a park's
   comment is held to it. On an issue in a repo other than the session's, it
   also follows `kit:writing-tickets` *Writing into another repo*. What one
   looks like:

   > The plan put the design-token table on the asset record; it has since moved
   > to a model of its own. Does the approach still hold there, or does the
   > placement change with it?
   >
   > Reach: the theme editor's token panel and the nightly CSS export both read
   > it; nothing else in the repo declares a path to it.
2. **`gh issue edit <n> --add-label kit-blocked`**, with the reason written into
   the body's `## Blocked by` section. A park is the one occasion any command
   writes that label, and it is doing exactly what the label means: a human must
   clear it.

   **In that order, and the second may fail loudly.** Step 1's comment is the
   question; this label is what keeps a sweep off the ticket until someone
   answers it. Label a comment that never posted and the ticket is parked
   against a question nobody can read — so a failed comment means no label, and
   a park reported as unrecorded. Where the repo has no `kit-blocked` label the
   write is refused rather than ignored: say so, because a sweep picks the
   ticket straight back up. `docs/labels.md` is the rule for both, and the repo
   owner's one-line fix.

   The label is in the project's spelling (`kit:project-rules` *Labels*).
   **A project that says it has none gets the comment alone**, and that is a
   recorded park, not a failed one: `kit:startable-tickets` reads the marker in
   the label's place, so a sweep stays off the ticket until a person replies.
3. **Leave the worktree and any commits in place.** The next attempt resumes
   rather than rebuilds, and a parked ticket with its work-so-far on disk is
   worth more than a clean tree.
4. **Report it and stop working that ticket.** A park on one ticket does not stop
   a queue — the next one starts.

**Never remove `kit-blocked`.** Removing it is the human's statement that the
thing is actually cleared, and no command can verify what it was waiting on.

## The two failures

**Never guess to avoid parking.** A decision made silently to keep the run going
is the failure the gates existed to prevent, arriving faster and with a plausible
diff attached to it.

**Never park to avoid thinking.** A ticket parked over something the plan, the
acceptance criteria, or the project's own rules already answer wastes the
interrupt. The absence of a preference is not a park. A passing remark about
future work is not a park. "The user might want to weigh in" is not a test —
they might, always.

Most assertions resolve against the plan, the criteria, and the code. That is
the normal outcome, and it is the same outcome attended.

## Park once

**A park inside a command you invoked is your park.** If `/kit:design unattended`
parks, it has already commented and labelled. Carry its reason into your own
report and stop working the ticket — do not park it again. A second comment says
the same thing twice and leaves a reader dating two copies of one reason.

## It is already durable

Parking writes to GitHub. Nothing needs to remember it, no scheduled pass has to
re-derive it, and the label survives every session boundary. That is why a
`/loop` over an unattended command is safe: the queue's refusals accumulate
somewhere a person will see them.

## Reporting: split by what would clear it

Parks are the useful half of any unattended report — they are the operator's
queue. Listed as one block they read as one problem, and the cheapest of them
hides among the others. Split them by the act that clears each:

- **Waiting on an answer** — a decision inside the design, a constraint the
  criteria do not bound. Someone reads the comment and replies.
- **Waiting on the world** — a credential, a vendor account, a change in another
  repo, a migration whose production reconcile is unwritten. Nothing about the
  ticket changes; something outside it has to.
- **Waiting on a label** — a missing marker. Seconds of work, and it should not
  be reported next to a decision that needs an afternoon.
- **Waiting on the brief** — the `/kit:design` precondition the park names.
  Whoever writes it into the body clears the park, and nothing else about the
  ticket needs to change.
