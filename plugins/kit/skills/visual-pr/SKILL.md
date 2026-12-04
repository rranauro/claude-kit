---
name: visual-pr
description: "Write or rewrite a pull request body a reviewer can stop reading after the first section — Gist, acceptance criteria, evidence and screenshots, reviewer instructions, reversibility. Use when writing a PR body, or when asked for the gist of a PR, its core data structure or migration, its blast radius, or whether it can be reversed in production."
metadata:
  credits:
    - skill: pr
      author: Matt Pocock
      url: "https://github.com/mattpocock/skills/blob/a7d038f/skills/engineering/pr/SKILL.md"
    - skill: show-me
      author: Dex Horthy
      organisation: Humanlayer
      url: "https://github.com/humanlayer/skills/blob/ca7c808/plugins/show-me/skills/show-me/SKILL.md"
license: MIT — Copyright (c) 2026 Matt Pocock (LICENSE), Copyright (c) 2026 HumanLayer (LICENSE-humanlayer); changes Copyright (c) 2026 Ron Ranauro, https://github.com/rranauro/claude-kit
---

**Arguments:** an issue number, and optionally `unattended` and `walkthrough <w>`
or `walkthrough none` — the answer `kit:new-pull-request` already looked up.

A caller that knows nobody is watching passes `unattended`; never infer it. Each place
below that would ask a person says what stands in for them, so the body is written without
stopping.

In a repo other than the session's, the PR body follows `kit:writing-tickets`
*Writing into another repo*.

Use this template for the PR body:

```markdown
Closes #<issue_number>   (or `Part of #<issue_number>`)

## Gist

<2–4 sentences>

<optional: one diagram, diff-sketch, or tree>

## Acceptance Criteria

<each criterion: met / partial / not addressed; clear or ambiguous>

## Evidence

- **Before:** <output/failing test run>
  **After:** <output/passing test run>

### Screenshots

<each image captioned with the acceptance criterion it proves, "Not captured — <why>", or "None — no visual change">

## Instructions

1. <steps for a reviewer to validate it themselves>

## Reversibility

**Undo:** <easy | costly | one-way>

<what undoing it takes once it is in production>

**Blast Radius:** <one word>

<who or what is hit if it is wrong, and how a failure shows up>
```

## Sections

Skip all preambles and keep prose brief. Most PR descriptions are too long for a human reviewer; write for one who reads only the Gist. Use the domain's nouns from
`CONTEXT.md`.

Each section answers one question:

| Section | Question |
|---|---|
| Gist | What is this, and what is the core data structure or migration, if any? If it is mostly UX, which objective does it serve? |
| Acceptance Criteria | Are the linked issue's criteria clear or ambiguous, and which does this diff meet? |
| Evidence | Is there solid proof that it works — and for UX, that the objective was achieved? |
| Instructions | How does a reviewer validate it independently? |
| Reversibility | What does undoing it take once deployed to production, and what is the blast radius? |

### Issue reference

Use `Closes #N` when the diff satisfies the issue's acceptance criteria. When it doesn't, use `Part of #N` and say in the Gist what is left, so the issue stays open
for the rest. Never a bare `#N`: it links the issue but says nothing about whether it is
done.

### Gist

Name the core data structure or migration, or say there is none.

When the issue's `plan` comment opens with `Designed unattended`, say so here in one line,
and point at that comment for the alternatives it beat. The reviewer
who reads only the Gist is the one who has to know they are reviewing a derived design.
Where the branch carries a freeze state, the frozen-test line follows it — *Frozen
acceptance tests* below.

When that line is there and the diff adds the migration this section names, the same
line says an unattended design added a migration, and says the PR is held for a look
because of it only where the hold is certain: this skill was passed `unattended`, so
`kit:ticket-loop` `hand-off` step 3 applies the hold after the body is written, or
the PR already carries `kit-hold`. Anywhere else the hold is a person's to grant or
decline, so the Gist names the migration and claims no hold.

**When the issue's set has a walkthrough ticket, the Gist names it in one line**:
this slice is not held for a look, because walkthrough ticket #<w> is where it will
be looked at, over the composed feature, once every slice has merged. Take the
answer from the `walkthrough` argument; without one, run
`${CLAUDE_PLUGIN_ROOT}/scripts/walkthrough-ticket.sh <issue> --kind
<user-experience> --human <ready-for-human>`, both labels in the project's
spelling (`kit:project-rules` *Labels*), empty for one it has none of, and write
no line where it prints nothing or fails. The line claims nothing about any other hold.

Add a visual only when it makes the point faster than prose. Pick the smallest view that
makes the key point clear.

- Show logic or an algorithm as pseudocode:

```text
on(save)
  if content is unchanged
    return cached result
  write new content
  return fresh result
```

- Show runtime control flow as a call tree:

```text
submitForm
  createSession
    persistPrompt
    launchAgent
  navigateToSession
```

- Show UI structure as a component tree, including state and module boundaries that matter:

```text
<SessionPage> (apps/example/src/routes/session.tsx)
  useSessionEvents()
  <SessionToolbar>
    <RunSkillButton> (packages/ui)
```

- Show file responsibility or a broad refactor as a shallow file tree:

```text
src/
├── commands/       # parses user actions
├── sessions/       # owns session state
└── transport/      # sends API requests
```

- Show component interaction, control flow, or data flow with Mermaid:

```mermaid
sequenceDiagram
    participant User
    participant UI
    participant Daemon
    User->>UI: choose command
    UI->>Daemon: send expanded prompt
    Daemon-->>UI: stream result
```

- Use `diff` when the point is what changes and the surrounding shape already exists. Match
  the diff shape to the topic.

For a component change:

```diff
 <SessionPage>
   useSessionEvents()
   <SessionToolbar>
+    <RunSkillButton />
   <SessionTimeline>
+    <SkillResultCard />
```

For a file-layout change:

```diff
 src/
 ├── commands/
+│   └── show-me.ts       # expands the slash command
 ├── sessions/
-└── transport.ts
+└── transport/
+    ├── client.ts
+    └── stream.ts
```

For a call-tree or call-stack change:

```diff
 submitForm
   createSession
     persistPrompt
+    expandSkillMention
     launchAgent
-  navigateToSession
+  navigateToSession
+    subscribeToEvents
```

For a state or control-flow change:

```diff
 on(save)
-  write content
+  if content is unchanged
+    return cached result
+  write new content
+  invalidate cache
```

- Show the whole block when most of it is new, when omitted context would hide ownership or
  order, or when the user needs a copyable target shape:

```ts
function expandSkill(command: string): string {
  const skillName = command.slice(1);
  return `use the ${skillName} skill`;
}
```

Place each visual next to the short text it supports. Keep only the calls, files, props,
states, and boundaries needed to make the point. You may use one of these or several; it is
unlikely you will use all of them. Don't overwhelm the reviewer.

### Acceptance Criteria

Read the linked issue's body and comments, not just its number — the comments carry its
`plan`. Mark each criterion met, partial, or not addressed. Say plainly whether the criteria were clear or ambiguous, and how an ambiguity
was resolved. Where the branch carries a freeze state, each line also carries its frozen
test, as the next section says.

### Frozen acceptance tests

`kit:ticket-loop` `freeze` step 5 leaves `kit-freeze.json` in the worktree's git dir, and
beside it `kit-freeze-red.log`, every run that proved the frozen files red. Read both from
the worktree you are writing in. **No `kit-freeze.json`, and none of this applies** — write the body exactly as the
rest of this skill says, and ignore a red log found without it.

Match each criterion in the body to its `C<n>` in the state by the `text` recorded there,
and by body order where the state carries no text. Then each Acceptance Criteria line names
its frozen file and one of five states, beside its met / partial / not addressed — the
first row that matches:

| The state records | The line reads |
|---|---|
| a `file` and a `ruling` | **regenerated after a ruling**, linking the ruling |
| a `file`, tag `change` | **green, red before** |
| a `file`, tag `keep` | **green on arrival** |
| `no frozen test` and a `ruling` | **no frozen test**, linking the ruling to go on without one |
| `already green` | **already met, no frozen test** |

"Green" is what the **After** run below shows. A frozen file it shows failing, or not run,
is written as it ran, never as green.

**Evidence** for those criteria is the frozen files, and the implementer's own specs are
not listed separately. **Before** is every block of the red log, pasted as recorded.
**After** is one by-path run of every file in the state's `files`, which you make now, at
the head you are writing against; nothing stores it. Put long output in a collapsed
`<details>` block.

**The Gist** carries one line directly after the `Designed unattended` line:
"Acceptance tests were written from the criteria alone, before implementation: N of N
green." Both N count frozen files, not criteria, and the first is the files the After run
showed green.

**An empty `files` list** — every criterion came back already met, or was ruled on
without a test, so `freeze` ran nothing — drops the Gist line and the frozen Before and
After runs, since a count of nothing reads as a claim of coverage. Evidence is written as
it is without a freeze, and each criterion line still reads as the table gives it: an
already-met criterion as **already met, no frozen test**, a ruled one as **no frozen
test** with its ruling.

**Write it once.** Nothing rewrites the body when a review round moves the head;
`kit:ticket-loop` `hand-off` checks the frozen files against the head that merges.

### Evidence

Concrete proof, from the author, that the change works. Show a before and after.

Screenshots are S-tier, and a visual change gets them by default.

Execution-based evidence is A-tier: test results, console output. Name the guarding spec
examples and show the run.

Paste only output you saw. A "before" needs a run you actually made; if the old behaviour
has no failing run, describe it in words. A freeze state changes what Before and After
are — *Frozen acceptance tests* above.

#### Screenshots

The author's visual claim that the change is ready. Caption each image with the acceptance
criterion it proves; an image that proves no criterion does not belong. Show before and
after when the change alters something that already existed. Write "None — no visual
change" only when nothing visual changed — a UX change without screenshots is weak
evidence, and a reviewer will grade it that way.

When the diff changes something visual, it is captured. **Capturing is the default** in
both modes, and a pass does not ask first. How it is captured is the project's to say,
because every project boots, signs in and seeds differently, and a kit rule cannot hold
that. Look for the project's answer in this order, each read **from the base branch** as
`kit:project-rules` says and never from the worktree's copy: a rule read from the pass's
own branch is one the pass could have written to authorize itself.

**First, make the worktree's server answer**, if the project declares one. Read
`## Worktrees` from the base branch too — its `server`, `stop` and `url-command` lines are
commands this pass runs. With `server` and an address — `url`, or `url-command` for one the
project computes — declared, run `kit:worktree-conventions` *The
worktree's server* against the worktree — attended as that section's first call, and
unattended as *A pass's own server*, passing the `stop` line. `answering` or `booted`
gives the URL of a running server, which is **the worktree's server URL** below. Any other record is a "Not captured"
line for every page that needed the server, naming why:

- `not-answering` — "Not captured — the worktree's server did not answer at <url>; its log
  is <log>"
- `not-started` — "Not captured — the worktree's server did not start: <reason>"
- `no-remove` — "Not captured — the project declares a worktree server but no remove, so
  the kit boots none"
- `no-stop` — "Not captured — the project declares a worktree server but no `stop` in
  `## Worktrees`, so an unattended pass boots none"
- `no-url` — "Not captured — the worktree's address command gave no address: <reason>",
  the reason as the record gives it, which names the command

**A boot the permission grant refuses**, as a runner session's is, is no record at all:
take the declared `url`, with its placeholders replaced, as the worktree's server URL as it
stands, and capture finds out whether anything answers there. A `url-command` has nothing
to take as it stands, since only the refused script runs it: every page that needed the
server is "Not captured — the worktree's address comes from `<url-command line>`, which this
session does not run".

**Unattended, stop it as soon as capture is done** — after the last screenshot, before
the body is written, and whether capture succeeded or not — with *A pass's own server*'s
`stop` call. A `still-answering` or `stop-failed` record goes in the body under the
screenshots as one line, with the log or reason, so the reviewer knows a process may
still be running. Neither stops the pass.

With no address declared, there is no worktree's server URL, and capture runs as if this
step were not here.

1. **A `pr-screenshots` skill.** When `.claude/skills/pr-screenshots/SKILL.md` exists on
   the base branch (`${CLAUDE_PLUGIN_ROOT}/scripts/base-show.sh origin/<base> .claude/skills/pr-screenshots/SKILL.md`,
   which follows a tracked symlink), it owns capture. A project writes one when its policy needs more than three lines:
   booting a server, a sign-in it does for itself, state a criterion needs before it can
   be shown.

   **Follow it from the base branch as `kit:project-rules` says — the `base-show.sh`
   output, never the Skill tool, and its scripts never from the worktree.** A file it
   names that the base branch lacks is a failed capture.

   Follow it with the worktree path, the acceptance criteria, and the worktree's server URL
   when there is one, telling the skill to boot none of its own. Say the server is running
   there only after `answering` or `booted`; a URL taken as it stands is unchecked, so say so, and
   that nothing answering there is a "Not captured". It owns reading its
   own images. It returns one entry per criterion it has something to show for, in one
   of three forms:

   ```
   <caption naming the criterion>: <local image path>
   <caption naming the criterion>: <uploaded URL>
   Not captured — <why>. Would have shown: <what>
   ```

   A local path needs no upload of its own: write it as a reference like any other
   capture, and *Getting the images into the PR* below attaches it. Write the other two
   as returned. An entry in none of these forms is "Not captured — the pr-screenshots
   skill returned no usable entry", with what the criterion would have shown.
2. **A `## Screenshot capture` section** in the project's rules:

   ```markdown
   ## Screenshot capture
   - capture: `bin/screenshot <url> <out.png>`
   - sign in: the seeded test user from `db/seeds.rb`
   ```

   - **capture**: what takes the screenshots. A command of the project's, a separate
     browser the pass launches, or `person's browser` (new tabs in their Chrome).
   - **sign in**: how the capture gets into the app. Only `person's session` lets it use
     the person's own signed-in session. Anything else names the user it signs in as,
     and a capture that cannot sign in that way does not fall back to theirs.

   A line that is missing allows nothing. There is no upload line: how an image
   reaches the PR is the kit's, and the same in every project.
3. **Neither: the kit's default.** Capture each page that needs no sign-in with
   `${CLAUDE_PLUGIN_ROOT}/scripts/capture-page.sh <url> <out.png>`, run from the
   worktree, writing to a fresh temporary directory outside it — not the output
   location below, which can sit inside the worktree. It drives
   headless Chrome and prints the image path, or a `Not captured — <why>` line to write
   as given, followed by what the page would have shown. It boots nothing, and refuses
   any page it cannot trace to this worktree. Take the URL from the worktree's server URL,
   else the project's own dev-server config, or a `file://` path to a page in the worktree;
   with none of those, "Not captured — no server URL for this project". A page behind a
   sign-in is "Not captured — no sign-in rule".

   Attended, also show the person the `## Screenshot capture` lines, or point them at a `pr-screenshots` skill,
   for the base branch in a PR of its own. Something written on this branch would not
   count for this run.

Read each image before putting it in the body. A 404, an error page or a sign-in form
proves nothing; retake it or write "Not captured".

**Getting the images into the PR.** Write each captured image into the body on a line of
its own, as a local reference captioned with its criterion:

```
![C2 — the badge on /blog with the filter open](<local image path>)
```

Nothing here uploads, and no browser is opened for it, attended or not.
`${CLAUDE_PLUGIN_ROOT}/scripts/pr-body-attach.sh <pr>` runs once the PR exists —
`/kit:new-pull-request` runs it after creating the PR, and *Writing to an existing PR*
after its edit. It uploads each reference through `gh` and rewrites any that did not
arrive to "Not captured — <why>", naming the local path and what it would have shown. So
keep each image at its path until the PR is open: one deleted first cannot upload.

Every "Not captured" names what each screenshot would have shown, so the reviewer knows
what to look at themselves.

**A capture that fails never parks.** No browser to drive, a capture command or project
skill that fails, a sign-in that does not take, a tool the permission
grant does not include: write "Not captured — <why>" and carry on writing the body. Do not
reach for a browser or session the project's answer does not name to get one.

### Instructions

How the reviewer validates it for themselves, independent of the Evidence. Numbered steps and what they should see when it works. When setup takes more than a minute of data entry, point to a paste-able console block in a PR comment rather than listing UI steps.

### Reversibility

Say what undoing the change takes once it is in production, as one of three values:

- **easy** — a revert, a feature flag, or a small follow-up fixes it. A notification added for
  users who later want fewer is easy: change or disable the audience.
- **costly** — it can be undone, but deploying it is hard and backing it out is harder. A
  migration adding an index to a large table is costly: it needs a concurrent build going
  in, and another coming out.
- **one-way** — it cannot be undone: a migration that drops or rewrites data, a backfill,
  an email or inbox item already sent, an external system already notified. With a
  migration, treat it as one-way unless its `down` restores the data.

Name the value's cause in a sentence; a reviewer should not have to infer why.

The blast radius is the potential impact or scope of the change. Consider all
possibilities — who or what is hit if this is wrong, and how a failure would show up. List every deliberate behaviour change here, so a reviewer does not have to find it.

## Output

Read the `## Visual PR and review output` section of the project's rules, found as
`kit:project-rules` says:

```markdown
## Visual PR and review output
- Format: html (the .md is always kept)
- Location: docs/reviews/pr-<n>/
```

- **Format** — `markdown` or `html`, `markdown` when the section does not say. Always write `visual-pr-body.md`; it is what goes to GitHub. With `html`, also render a preview beside it: `python3 -I <this skill's base directory>/scripts/render_html.py <location>/visual-pr-body.md --pr <n>`. On macOS that command opens the preview itself, so do not open it again; elsewhere, open the path it prints. `--pr` leads the browser tab's title with the PR number, so several open previews tell apart; before the PR exists, drop it rather than pass the branch name, and the tab is titled as the file is.
- **Location** — the review output `kit:working-files` resolves, with `<n>` the PR number. Before a PR exists, use the branch name for `<n>`.

A missing section is not a question, attended or not: ask nothing.

Unattended, declared or not, skip that resolution and write to a fresh temporary directory
outside the worktree, in the format the section names: the PR is the copy anyone will read,
and an unattended pass is isolated in its worktree, where a write into the main checkout is
refused or held at a prompt nobody answers. With `html`, render with `--no-open` — there is
nobody to look at the preview.

## Writing to an existing PR

When a person asks for a PR's body to be rewritten, write it to the output location first
and show them. Start from the PR's current body (`gh pr view <n> --json body`), never a
body file written before the PR opened: that copy still points at local images that may
be gone, and the attach script would turn screenshots already uploaded into "Not
captured". Run `gh pr edit <n> --body-file …` only on approval, then
`${CLAUDE_PLUGIN_ROOT}/scripts/pr-body-attach.sh <n>` for any new screenshot it
references locally. Carry any
`<!-- kit-review-left -->` block over unchanged as the first thing in the body, above the
issue reference and the Gist: it holds the questions the review round left for the person
holding the PR, and `/kit:review-copilot` is the only writer of it.

When a command invokes this skill to open a PR, return the body file's path. Creating the
PR is the command's step, and invoking it was the approval.
