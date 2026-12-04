# Phase 4 · `simplify` — Before the PR exists

Specs are green; the PR is not open yet. Invoke `/simplify` via the Skill tool on
the working diff and commit what it applies.

It runs **here, not later**, because cleanups landing now become part of the
original commits rather than review-response commits — and because the automated
reviewers that fire when the PR opens hunt bugs, not duplication. Reuse,
over-abstraction, and altitude problems are exactly what they under-report.

Do **not** run `/code-review`. Opening the PR reviews this diff twice already
(Copilot plus the Claude headless hook); a third bug-hunt over the same lines
buys nothing. `/simplify` is quality-only, which is why it does not overlap.

**If `/simplify` proposes something that contradicts the plan**, attended,
surface it rather than applying it. Unattended, don't apply it and don't park —
hand it back for `open-pr` to note in the PR body, and move on. This pass tidies an implementation; it does
not relitigate a design, and a tidy-up is not worth a human interrupt.

## Then judge the shape, and apply what the axis already chose

Launch the `kit:shape-reviewer` subagent through the **Agent tool** with two
refs — `origin/<base>` and the worktree's head **SHA** (`git -C <worktree>
rev-parse HEAD`), never `HEAD` itself, since the subagent does not stand in the
worktree — and **wait for it to return**. Its final message is the comment,
opening on `<!-- kit-shape-review -->`.

It runs before the PR for the reason `/simplify` does: a fix applied now lands
in the original commits, while one found after the round can only be posted,
and taking it then pushes past a head the ship gate already attested.

- **`**No shape findings.**`**, or no marked comment — apply nothing.
- **Findings, attended** — show them, saying which are contested, and ask which
  to apply, as `/simplify`'s are shown. A contested one is the person's to pick
  an After for, or to leave.
- **Findings, unattended** — apply each uncontested finding that carries an
  After. Leave every contested finding unapplied, since applying one makes a
  choice the axis could not. Leave every accreted interface finding unapplied
  too: it writes no After, and its reshape is a person's to design.

Apply each chosen After, in either mode, by re-running the test files covering
what it touched, as `tdd` step 4 does, then committing through `kit:commit`.
**An After that will not go green, or that contradicts the plan, is restored and
not applied, and never parks** — the same treatment `/simplify` gets. It stays a
finding, and the re-judge below carries it.

**If anything was applied, re-judge once** over the same two refs at the new
head, and carry that comment; otherwise carry the first one. Apply nothing from
the re-judge; its findings are carried as written. It catches any shape a fix
introduced.

**Record the head SHA the carried comment judged.** `hand-off` step 3 judges
everything after it — a walkthrough's commits at the `open-pr` gate as well as
the round's — so nothing lands between the two passes unjudged.

**Post nothing yet.** Write the carried comment to `<git-dir>/kit-shape-carried.md`,
where `<git-dir>` is `git -C <worktree> rev-parse --absolute-git-dir`, and hand
back its path and that SHA for `hand-off` step 3, which posts the comment and
decides the hold from it. The file keeps the comment out of the hand-back, which
is read by a session that has no use for the review's text until it is posted.

## Hand back

`done`, with:

- the carried comment's path and the head SHA it judged — or that the shape pass
  returned no marked comment;
- each `/simplify` suggestion left unapplied for contradicting the plan, one line
  each, for the PR body. None, say none.

