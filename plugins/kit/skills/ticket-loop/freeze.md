# Phase 2 · `freeze` — Failing acceptance tests from the criteria alone

**Only for a derived plan.** This phase runs when the plan `prepare` resolved
opens with `/kit:design`'s `Designed unattended` line. On any other plan it does
nothing: hand back `done`, saying it did not run. A plan a person settled already had a second reading of
the criteria before any code existed; a derived one did not, and an implementer
writing its own acceptance tests only describes what it already means to build.

**A resumed run checks for a freeze first.** Read the freeze state (step 5). If
it exists and its base is an ancestor of HEAD — `git -C <worktree> merge-base
--is-ancestor <base> HEAD` — the frozen files are already committed. With no
`park` in it, hand back its file list and write nothing: writing them again
would freeze a second reading over the first. With a `park`, the run is resuming
after a person's ruling — go to *Resuming after a ruling* below.

**1 · Launch the test writer.** Launch the `kit:test-writer` subagent through
the **Agent tool**, passing no model, and give it exactly these:

- the worktree path and its HEAD **SHA**, since the subagent does not stand in
  the worktree;
- the issue number, which it uses only to name files;
- the issue's acceptance criteria, numbered `C1…Cn` in body order — the
  criterion lines alone, copied from the body `prepare` fetched.

Never the problem section, the direction, the out-of-scope list, the plan or any
comment, and say in the prompt that it must not fetch the issue. The writer's
value is that the plan never reached it. **Wait for its hand-back**: the launch
call comes back before the writer finishes, and the hand-back is the input to
every step below.

**2 · Set an untestable criterion aside.** A line of the hand-back reading
*untestable* leaves that criterion without a file. Freeze the rest through
steps 3 to 5 as usual, so a ruling on one criterion never costs the others
their files, then rule on the untestable ones at step 6.

A criterion handed back *already green* has no file to freeze either, and the
state records it as such; it is not a stop. **If no criterion left a file** —
every one came back already green or untestable — confirm the worktree is clean,
skip steps 3 and 4, and write the state with the current HEAD as its base and an
empty file list.

**3 · Re-run the frozen files by path, once.** The hand-back is a summary; this
run is the check. Run every file the hand-back names, by path in one command, and
confirm all of:

- `git -C <worktree> status --porcelain --untracked-files=all` lists only those
  files, each untracked — `all`, or a new directory shows as one entry
  — the writer created files and changed nothing else;
- every example executed — none skipped or pending, and at least one per file;
- nothing errored outside an example;
- each change criterion's file has at least one failing example, and each keep
  criterion's file has none.

A file that fails a check makes its criterion untestable: delete the file and
set the criterion aside as step 2 does, with the check that failed as the
reason.

**4 · Commit them** through `kit:commit`, the frozen files and nothing else,
before `tdd` begins, and hold the commit's SHA. Tell it that this is one
tests-only commit by design and that the change criteria's files are red on
purpose: its test gate's red on them is the expected result, never a thing to
fix, and its rule that code lands with its tests does not split or hold this
commit. **A commit-time gate hook that refuses the red files is a stop, never a
thing to route around** — attended, surface it; unattended, park, naming the
hook, since whether the project's gate admits a frozen red commit is its
owner's call.

**5 · Write the freeze state** at that commit, as
`<git-dir>/kit-freeze.json`, where `<git-dir>` is `git -C <worktree> rev-parse
--absolute-git-dir` — the worktree's own git dir, so the state survives with the
worktree and is never committed:

```json
{
  "base": "<the commit's SHA>",
  "files": ["<path>", "…"],
  "criteria": {
    "C1": { "tag": "change", "text": "<the criterion line>", "file": "<path>" },
    "C2": { "tag": "keep", "text": "…", "file": "<path>", "ruling": "<comment URL>" },
    "C3": { "tag": "change", "text": "…", "state": "already green" },
    "C4": { "tag": "change", "text": "…" },
    "C5": { "tag": "change", "text": "…", "state": "no frozen test", "ruling": "<comment URL>" }
  },
  "park": { "criteria": ["C4"], "reason": "untestable", "comment": "<comment URL>" },
  "removed": "<the removal commit's SHA>"
}
```

`text` is each criterion's line exactly as the body had it at the freeze — a
ruling is read by comparing the body against it. `files` is every criterion's
`file`. `park` is the one open question on the freeze, present only until a
ruling resolves it; `ruling` links the comment a ruling answered, on the
criterion it changed. `removed` is absent until *Leaving with the merge* below
writes it.

**Beside it, keep step 3's run.** Append that run's output, as it printed, to
`<git-dir>/kit-freeze-red.log`, headed by the commit's SHA and the files it ran.
`kit:visual-pr` pastes every block as the PR's **Before**, and `open-pr` can
come in a later firing than this run, so the output exists nowhere else by
then. **Append, never replace:** a regeneration after a ruling adds its own
block, and replacing would delete the red run of every criterion it did not
touch. An empty file list ran nothing and appends nothing.

**6 · Ask for a ruling on each untestable criterion.** None set aside, and this
phase is done. Otherwise ask as *Asking for a ruling* below says, reason
`untestable`: one comment naming every untestable criterion, quoted, with its
reason, and for each its two exits in these words: "reword criterion N to name
where its consumer sees the outcome, or clear this to go on without a test for
it".

## Asking for a ruling

Step 6 and `tdd`'s dispute both end here, and differ only in the comment and
its reason. Post the comment — unattended, as the comment of a `kit:park`, whose
bin is **waiting on an answer** — and record its URL as the freeze state's
`park`, with the reason and the criteria it names. Posting attended too is what
gives the state a ruling to link in both modes. Attended, the person then rules
in the session — an edit to the body, or a word to let it stand — and you apply
it as *Resuming after a ruling* does.

## Resuming after a ruling

Match the acceptance criteria in the body `prepare` fetched — attended, read it
again once the person says they have edited it — to the state **by text, never
by position**: a person splitting the criterion they reworded shifts every
number after it.

- **A criterion outside the park whose text is gone, a new one where the
  parked criterion's text still stands, or the parked criterion's text gone
  with nothing in its place** — the body changed somewhere no ruling covers.
  Attended, stop and name it. Unattended, `kit:park`, naming it, and leave the
  state as it is. Regenerating it would rewrite a test nobody ruled on.
- **The parked criterion's text is gone, and the lines that match no recorded
  text stand where it stood** — the person **reworded** it, and those lines are
  its replacement: one or more criteria, each getting its own file. Prove the
  replacement against the code it was frozen against, never the resumed
  implementation, which a reworded criterion can already pass: check `base` out
  detached into a fresh temporary directory (`git -C <worktree> worktree add
  --detach <scratch> <base>`), launch the test writer there as step 1 does,
  with those criteria alone, numbered as the body numbers them now, and run
  steps 2 and 3 there. Copy each file that passed into `<worktree>` at the same
  path, then `git -C <worktree> worktree remove --force <scratch>`. Step 4
  commits those files and, for a dispute, `git rm`s the criterion's old file in
  the same commit — **that commit is made even when no replacement left a
  file**, since the old test was ruled against either way. Every other frozen
  file, and the implementation, stays untouched.
- **The parked criterion's text is unchanged** — the person cleared the park
  without rewording. After a dispute that rules **for the test**: rewrite
  nothing. After an untestable park it rules to **go on without a test**:
  record each parked criterion's `state` as `no frozen test`.

Then update the state rather than rewriting it: renumber `criteria` to the
body's order, with `text` as it reads now and each replacement's `file` or
`state`; set `ruling` to the park's comment on each criterion the ruling
touched; drop `park`; and where step 4 committed, make that commit `base`
and append the step 3 run made in the scratch to the red log, as step 5 says,
headed by that commit.
A replacement that came back untestable goes to step 6; otherwise hand back
`done`.

## Leaving with the merge

`hand-off` follows this section, as `tdd` follows *Asking for a ruling*, where
the project's rules set `## Frozen tests` to `- leave`. It is the one removal of
a frozen file no ruling asked for, and it is still this phase's act. **Only
after the hand-off check passed** — `hand-off` step 3's three checks, on the
head as it stands — since a file removed before that check reads as changed,
and a file that failed it is the evidence the hold's comment points at.

1. **Already left** — the freeze state records `removed`, and that commit is an
   ancestor of HEAD: remove nothing and commit nothing. A resumed `hand-off`
   finds it so, and reads its check as passed.
2. `git -C <worktree> rm` every path in the state's `files`, and nothing else.
   An empty list removes nothing and commits nothing.
3. **Commit them** through `kit:commit`, the removals and nothing else, telling
   it this is one tests-only removal by design: the files proved the ticket at
   hand-off, and its rule that code lands with its tests does not hold or split
   this commit. A gate hook that refuses it is a stop, as step 4's is.
4. **Push it** to the PR's branch, then record the commit's SHA as the state's
   `removed`.

The PR keeps both commits, so the files and the runs the body carries stay
where a reviewer reads them, and the base's tree gets none of them at the merge.

## Hand back

`done`, with the frozen files and the freeze commit's SHA, or that it did not
run.
