# Hooks

The kit's one hook lives in `plugins/kit/hooks/`. Register it in a **project's**
`.claude/settings.json` rather than the global one, so it fires only for the
repos you want it in.

`pr-review-on-create.sh` — a `PostToolUse` hook that fires when `gh pr create`
succeeds and delegates to `scripts/pr-review.sh`, which runs the review headless
and posts it as a comment. Registered, it still reviews only a project that opts
in — [pr-review.md](pr-review.md) says how. Kill switch: `export SKIP_PR_REVIEW=1`.

## Registering it

Add to the project's `.claude/settings.json`:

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
    ]
  }
}
```

Use an absolute path. `${CLAUDE_PLUGIN_ROOT}` only resolves for hooks a plugin
registers itself, not for ones you wire up in your own settings. Where the
script sits depends on how the kit reached you: a marketplace install puts it
under `~/.claude/plugins/marketplaces/claude-kit/plugins/kit/hooks/`, while the
claude-kit checkout resolves the plugin from its own tree, so there it is
`plugins/kit/hooks/` under the checkout root.

The script filters its own trigger, acting only on `gh pr create`, so the broad
`Bash` matcher costs a fast no-op on every other command.

## Why it isn't auto-registered

A plugin can ship a `hooks/hooks.json` that turns its hooks on for every repo the
plugin is enabled in. This one should not work that way: it spends tokens on a
headless review. Opting in per project is the point.

## Why `pr-review-on-create` fires reliably here

A hook only fires in the session that registered it — see
[ADR 0004](adr/0004-restore-the-pr-review-hook.md) for why that isn't a
coverage gap here.

## Why a commit gate is a hook and not a command

A gate is binary — did it pass? — and a hook can't be talked out of it the way a
command can when the code looks fine. Remediation is the opposite: triaging a
security scanner's finding into a real hole or a false positive is judgment, and
a shell script has none. So a project's hook enforces and `/kit:commit` fixes,
which keeps `/kit:commit` stack-neutral. Tests stay in the command for the same
reason — choosing which tests cover a change is judgment, and a full suite would
blow the hook timeout.
