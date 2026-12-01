# Hooks

Both live in `plugins/kit/hooks/`. Register them in a **project's**
`.claude/settings.json` rather than the global one, so each fires only for the
repos you want it in.

`pr-review-on-create.sh` — a `PostToolUse` hook that fires when `gh pr create`
succeeds and delegates to `scripts/pr-review.sh`, which runs the review headless
and posts it as a comment. Registering it is not enough on its own: the script
reviews only where the project's `## Review sources` names `claude-review`
([commands.md](commands.md)). Without that, it logs a skip and starts no
session. Kill switch: `export SKIP_PR_REVIEW=1`.

`rails-quality-gates.sh` — a `PreToolUse` hook that holds `git commit` to RuboCop
and Brakeman on the staged Ruby files, blocking the commit with the tool output
so Claude fixes it and retries. Each file is gated by the nearest `Gemfile` above
it that carries both tools, with the tools run from that app's directory. A Rails
app nested below the repository root is therefore gated like one at the root.
Kill switch: `export SKIP_RAILS_GATES=1`.

A skipped gate looks exactly like a passing one, so where a commit stages Ruby in
a Rails app and nothing gated it, the hook prints one line saying which app was
skipped and why. That covers a `Gemfile` without both tools and the kill switch
being set. A commit with no Ruby staged, or none inside a Rails app, prints
nothing.

## Registering them

Add to the project's `.claude/settings.json` — both match on `Bash`, and they
differ only in the event they hang off:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash /ABSOLUTE/PATH/TO/claude-kit/plugins/kit/hooks/pr-review-on-create.sh"
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash /ABSOLUTE/PATH/TO/claude-kit/plugins/kit/hooks/rails-quality-gates.sh",
            "timeout": 120
          }
        ]
      }
    ]
  }
}
```

Use an absolute path. `${CLAUDE_PLUGIN_ROOT}` only resolves for hooks a plugin
registers itself, not for ones you wire up in your own settings. Where the
scripts sit depends on how the kit reached you: a marketplace install puts them
under `~/.claude/plugins/marketplaces/claude-kit/plugins/kit/hooks/`, while the
claude-kit checkout resolves the plugin from its own tree, so there they are
`plugins/kit/hooks/` under the checkout root.

The `timeout` on the Rails gate is worth keeping: Brakeman scans the whole app
and the default timeout is not generous enough for a large one. Each script
filters its own trigger — `pr-review-on-create` acts only on `gh pr create`,
`rails-quality-gates` only on `git commit` — so the broad `Bash` matcher costs a
fast no-op on every other command.

## Why they aren't auto-registered

A plugin can ship a `hooks/hooks.json` that turns its hooks on for every repo the
plugin is enabled in. Neither of these should work that way: one spends tokens on
a headless review, the other blocks your commits. Opting in per project is the
point.

## Why `pr-review-on-create` fires reliably here

A hook only fires in the session that registered it — see
[ADR 0004](adr/0004-restore-the-pr-review-hook.md) for why that isn't a
coverage gap here.

## Why the Rails opinion is a hook and not a command

A gate is binary — did it pass? — and a hook can't be talked out of it the way a
command can when the code looks fine. Remediation is the opposite: triaging a
Brakeman finding into a real XSS or a false positive is judgment, and a shell
script has none. So the hook enforces and `/kit:commit` fixes, which keeps
`/kit:commit` stack-neutral and lets non-Rails users simply not register the hook.
Tests stay in the command for the same reason — choosing which tests cover a
change is judgment, and a full suite would blow the hook timeout.
