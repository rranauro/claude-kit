#!/usr/bin/env bash
set -uo pipefail

# Where a review lands, asserted against throwaway repositories with `gh` and
# `claude` stubbed on PATH. What the review says is not under test.
#
# Every case runs from the main checkout, as a manual run does. That is the
# trap: the local diff there is empty, so a script that places the review from it
# puts every monorepo review at the root — and only a run from main shows it.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="${PR_REVIEW_SCRIPT:-$ROOT/plugins/kit/scripts/pr-review.sh}"
ORIG_PATH="$PATH"
ORIG_HOME="$HOME"

# The billing set comes from the guard, so a variable added there is exported
# at the review here without this file changing.
# shellcheck source=/dev/null
. "$ROOT/plugins/kit/scripts/subscription-auth.sh"

passed=0
failed=0
current=""

# --- assertions ---------------------------------------------------------

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
  esac
}

assert_lacks() { # haystack needle label
  case "$1" in
    *"$2"*) bad "$3"; printf '       expected NOT to find: %s\n' "$2" >&2
            printf '       in:\n%s\n' "$1" | sed 's/^/         /' >&2 ;;
    *)      ok "$3" ;;
  esac
}

assert_eq() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; printf '       expected: %s\n       actual:   %s\n' "$2" "$1" >&2; fi
}

assert_file() { # path label
  if [ -f "$1" ]; then ok "$2"
  else bad "$2"; printf '       no file at %s\n' "$1" >&2; fi
}

# --- sandbox ------------------------------------------------------------

new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  MAIN="$SANDBOX/repo"
  mkdir -p "$SANDBOX/bin" "$SANDBOX/home" "$MAIN"

  # The PR's file list is the fixture the placement is decided from. The PR is the
  # runner's own unless a case names another author, or leaves the login unresolved.
  # A comment is recorded, so a case can assert that nothing was posted.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
  "repo view"*)         echo "owner/repo" ;;
  "api user"*)          [ -n "${GH_LOGIN_FAIL:-}" ] || echo "me" ;;
  "pr comment"*)        printf '%s\n' "$*" >> "$COMMENT_SEEN" ;;
  *"--json author"*)    echo "${PR_AUTHOR:-me}"; echo "${PR_CHANGED:-2}"; echo "${PR_CHANGED:-2} files changed, +5 -1"; echo "feature-7"; echo "main" ;;
  # The REST endpoint pages; `gh pr view --json files` would stop at 100.
  *"/pulls/7/files"*)   [ -n "${PR_FILES_FAIL:-}" ] && exit 1; cat "$PR_FILES" ;;
esac
exit 0
GH
  # The prompt is the last argument; kept so a case can read what the session was told.
  cat > "$SANDBOX/bin/claude" <<'CLAUDE'
#!/usr/bin/env bash
for arg; do prompt="$arg"; done
printf '%s' "$prompt" > "$PROMPT_SEEN"
while [ $# -gt 0 ]; do
  [ "$1" = --max-turns ] && echo "$2" > "$TURNS_SEEN"
  [ "$1" = --settings ] && cat "$2" > "$SETTINGS_SEEN"
  shift
done
for v in $KIT_BILLING_NAMES; do [ -n "${!v-}" ] && printf '%s\n' "$v"; done > "$AUTH_SEEN"
printf '<!-- claude-pr-review -->\n## Automated review\nfine\n'
CLAUDE
  # A fetch reaches no network here: it records the remote it was sent to, and
  # fails when the case says the PR cannot be fetched. Everything else is git.
  cat > "$SANDBOX/bin/git" <<GIT
#!/usr/bin/env bash
for arg; do
  [ "\$arg" = fetch ] || continue
  printf '%s\n' "\$*" >> "\$FETCH_SEEN"
  [ -n "\${GIT_FETCH_FAIL:-}" ] && exit 128
  exit 0
done
exec "$(command -v git)" "\$@"
GIT
  chmod +x "$SANDBOX/bin/gh" "$SANDBOX/bin/claude" "$SANDBOX/bin/git"
  export FETCH_SEEN="$SANDBOX/fetch-seen"
  export PR_FILES="$SANDBOX/pr-files"
  export PROMPT_SEEN="$SANDBOX/prompt-seen"
  export TURNS_SEEN="$SANDBOX/turns-seen"
  export AUTH_SEEN="$SANDBOX/auth-seen"
  export SETTINGS_SEEN="$SANDBOX/settings-seen"
  export COMMENT_SEEN="$SANDBOX/comment-seen"
  export PATH="$SANDBOX/bin:$ORIG_PATH"
  export HOME="$SANDBOX/home"

  git -C "$MAIN" init -q -b main
  git -C "$MAIN" config user.email t@example.com
  git -C "$MAIN" config user.name test
  # The PR is owner/repo's, and this is its checkout.
  git -C "$MAIN" remote add origin https://github.com/owner/repo.git
}

commit() { git -C "$MAIN" add -A && git -C "$MAIN" commit -qm fixture; }
pr_files() { printf '%s\n' "$@" > "$PR_FILES"; }
review() { OUT="$(cd "${RUN_FROM:-$MAIN}" && "$SCRIPT" "$@" 7 2>&1)"; }

end_sandbox() {
  PATH="$ORIG_PATH"
  HOME="$ORIG_HOME"
  unset RUN_FROM PR_CHANGED PR_REVIEW_MAX_TURNS PR_FILES_FAIL GIT_FETCH_FAIL PR_AUTHOR GH_LOGIN_FAIL
  rm -rf "$SANDBOX"
}

# --- single app ---------------------------------------------------------

new_sandbox "a single app lands at its root"
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"; commit
pr_files app/models/user.rb
review --no-post
assert_file "$MAIN/tmp/reviews/pr-7/claude-review.md" "written under the root's tmp/reviews"
assert_has "$OUT" "$MAIN/tmp/reviews/pr-7/claude-review.md" "prints the path it wrote"
end_sandbox

# --- monorepo -----------------------------------------------------------

new_sandbox "a monorepo review lands under the project the PR changes"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"; echo "tmp/" > "$MAIN/.gitignore"; commit
pr_files web/app/models/user.rb web/app/views/users/show.html.erb
review --no-post
assert_file "$MAIN/web/tmp/reviews/pr-7/claude-review.md" "written under web/, though main's diff is empty"
end_sandbox

new_sandbox "a PR past 100 files is placed from all of them"
mkdir -p "$MAIN/web" "$MAIN/admin"; touch "$MAIN/web/Gemfile" "$MAIN/admin/package.json"; echo "tmp/" > "$MAIN/.gitignore"; commit
pr_files $(for i in $(seq 1 120); do echo "web/app/models/m$i.rb"; done) admin/src/index.ts
review --no-post
assert_file "$MAIN/tmp/reviews/pr-7/claude-review.md" "a PR spanning two projects lands at the root"
end_sandbox

new_sandbox "a review run from a linked worktree still lands in the main checkout"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"; echo "tmp/" > "$MAIN/.gitignore"; commit
git -C "$MAIN" worktree add -q "$SANDBOX/wt" -b review-7
pr_files web/app/models/user.rb
RUN_FROM="$SANDBOX/wt" review --no-post
assert_file "$MAIN/web/tmp/reviews/pr-7/claude-review.md" "written in the main checkout"
end_sandbox

# --- declared Location --------------------------------------------------

new_sandbox "a declared Location is honoured"
touch "$MAIN/Gemfile"
printf '## Visual PR and review output\n- Format: markdown\n- Location: reviews/pr-<n>/\n' > "$MAIN/CLAUDE.md"
commit
pr_files app/models/user.rb
review --no-post
assert_file "$MAIN/reviews/pr-7/claude-review.md" "written to the declared Location with <n> filled"
end_sandbox

new_sandbox "a declared Location resolves inside the monorepo project"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"
printf '## Visual PR and review output\n- Location: tmp/reviews/pr-<n>/\n' > "$MAIN/CLAUDE.md"
commit
pr_files web/app/models/user.rb
review --no-post
assert_file "$MAIN/web/tmp/reviews/pr-7/claude-review.md" "relative to the project, not the root"
end_sandbox

new_sandbox "the nearer rules file wins, and CLAUDE.local.md wins beside it"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"
printf '## Visual PR and review output\n- Location: root-wide/pr-<n>/\n' > "$MAIN/CLAUDE.md"
printf '## Visual PR and review output\n- Location: project-wide/pr-<n>/\n' > "$MAIN/web/CLAUDE.md"
commit
printf '## Visual PR and review output\n- Location: mine/pr-<n>/\n' > "$MAIN/web/CLAUDE.local.md"
pr_files web/app/models/user.rb
review --no-post
assert_file "$MAIN/web/mine/pr-7/claude-review.md" "the sub-project's CLAUDE.local.md decided it"
end_sandbox

new_sandbox "the rules come from the nearest CLAUDE.md, wherever the build marker is"
mkdir -p "$MAIN/web/engines/billing"; touch "$MAIN/web/engines/billing/Gemfile"
printf '## Visual PR and review output\n- Location: from-web/pr-<n>/\n' > "$MAIN/web/CLAUDE.md"
commit
pr_files web/engines/billing/lib/invoice.rb
review --no-post
assert_file "$MAIN/web/engines/billing/from-web/pr-7/claude-review.md" "web/CLAUDE.md applied above the engine"
end_sandbox

new_sandbox "the logged size is the PR's, not the empty local diff"
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"; commit
pr_files app/models/user.rb
review --no-post
assert_has "$(cat "$HOME"/.claude/logs/pr-review/*.log)" "changed=[2 files changed, +5 -1]" "the log carries the PR's size"
end_sandbox

# --- detached -----------------------------------------------------------

new_sandbox "a detached launch names the file it will write"
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"; commit
pr_files app/models/user.rb
review --no-post --detach
assert_has "$OUT" "writing to: $MAIN/tmp/reviews/pr-7/claude-review.md" "the launch line carries the path"
end_sandbox

# --- the prompt ---------------------------------------------------------

# The session is told to run kit:visual-review headless, and the facts only the
# shell knows follow as an arguments block. The review's prose is the skill's;
# nothing beside the script carries a second copy of it.

new_sandbox "the session runs kit:visual-review headless, then the arguments block"
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"; commit
pr_files app/models/user.rb
review --model m
seen="$(cat "$PROMPT_SEEN" 2>/dev/null)"
assert_has "$seen" 'kit:visual-review' "names the skill that orchestrates the votes"
assert_has "$seen" 'Headless' "asks for its headless form"
assert_has "$seen" '## Arguments' "the arguments block reaches the session"
assert_has "$seen" '- PR: https://github.com/owner/repo/pull/7' "names the PR"
assert_has "$seen" '- PR number: 7' "names its number"
assert_has "$seen" '- Repo: owner/repo' "names the repo"
assert_has "$seen" '<sub>Generated by `pr-review.sh` via `manual`' "carries the footer"
assert_lacks "$seen" '- Scope:' "no authorship scope — no vote reads one"
assert_lacks "$seen" '{{' "no template placeholder"
end_sandbox

new_sandbox "no prompt file ships beside the script"
if ls "$(dirname "$SCRIPT")"/*prompt*.md >/dev/null 2>&1; then
  bad "the single-prompt review still ships"
else
  ok "the single-prompt review is retired"
fi
end_sandbox

# --- opting in ---------------------------------------------------------

# The on-create hook passes --if-opted-in. A project opts in by naming
# claude-review under ## Review sources; nothing else starts a session there.
sources() { printf '## Review sources\n'; printf -- '- %s\n' "$@"; }
# A single app at the root, with its review sources declared when any are given.
rails_project() {
  touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"
  [ $# -gt 0 ] && sources "$@" > "$MAIN/CLAUDE.md"
  commit; pr_files app/models/user.rb
}

new_sandbox "a project that declares no review sources is not reviewed on create"
rails_project
review --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "a session ran" || ok "no session ran"
assert_has "$OUT" "not opted in" "says why it did nothing"
end_sandbox

new_sandbox "a project naming only copilot is not reviewed on create"
rails_project copilot
review --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "a session ran" || ok "no session ran"
end_sandbox

new_sandbox "a project naming claude-review is reviewed on create"
rails_project copilot claude-review
review --if-opted-in
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
end_sandbox

new_sandbox "the sub-project's section decides the opt-in, whole"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"; echo "tmp/" > "$MAIN/.gitignore"
sources copilot claude-review > "$MAIN/CLAUDE.md"
sources copilot > "$MAIN/web/CLAUDE.md"
commit
pr_files web/app/models/user.rb
review --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "the root's opt-in leaked past web's section" || ok "web's section kept it off"
end_sandbox

new_sandbox "an unreadable file list decides nothing, even where the root opts in"
mkdir -p "$MAIN/web"; touch "$MAIN/web/Gemfile"; echo "tmp/" > "$MAIN/.gitignore"
sources copilot claude-review > "$MAIN/CLAUDE.md"
sources copilot > "$MAIN/web/CLAUDE.md"
commit
pr_files web/app/models/user.rb
PR_FILES_FAIL=1 review --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "a session ran on the root's opt-in" || ok "no session ran"
assert_has "$OUT" "file list" "says the file list could not be read"
end_sandbox

new_sandbox "CLAUDE.local.md in the main checkout opts a developer in"
touch "$MAIN/Gemfile"; echo "/tmp" > "$MAIN/.gitignore"; sources copilot > "$MAIN/CLAUDE.md"; commit
sources claude-review > "$MAIN/CLAUDE.local.md"
git -C "$MAIN" worktree add -q "$SANDBOX/wt" -b review-7
pr_files app/models/user.rb
RUN_FROM="$SANDBOX/wt" review --if-opted-in
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
end_sandbox

new_sandbox "a review asked for by hand is never gated on the opt-in"
rails_project
review
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
end_sandbox

new_sandbox "the on-create hook asks for the opt-in check"
HOOKKIT="$SANDBOX/hookkit"
mkdir -p "$HOOKKIT/hooks" "$HOOKKIT/scripts"
cp "$ROOT/plugins/kit/hooks/pr-review-on-create.sh" "$HOOKKIT/hooks/"
printf '#!/usr/bin/env bash\necho "$*" > "%s"\n' "$SANDBOX/reviewer-args" > "$HOOKKIT/scripts/pr-review.sh"
chmod +x "$HOOKKIT/scripts/pr-review.sh"
printf '{"tool_name":"Bash","tool_input":{"command":"gh pr create --draft"},"tool_response":{"stdout":"https://github.com/owner/repo/pull/7\\n"},"cwd":"%s"}' "$MAIN" |
  (unset SKIP_PR_REVIEW; bash "$HOOKKIT/hooks/pr-review-on-create.sh")
for _ in $(seq 1 50); do [ -s "$SANDBOX/reviewer-args" ] && break; sleep 0.1; done
assert_has "$(cat "$SANDBOX/reviewer-args" 2>/dev/null)" "--if-opted-in" "the hook passes --if-opted-in"
end_sandbox

# --- whose checkout -----------------------------------------------------

# The project is read from the folder the review runs in, so a folder that is
# not the PR's repository's checkout answers for the wrong project: its opt-in,
# its rules, its CLAUDE.md. The hook runs the review from the session's folder,
# which need not be the PR's repository.

new_sandbox "a PR in another repository is not reviewed from this folder"
rails_project copilot claude-review
review --repo other/elsewhere --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "a session ran on this folder's opt-in" || ok "no session ran"
assert_has "$OUT" "not reviewed" "says it did not review"
assert_has "$OUT" "other/elsewhere" "names the PR's repository"
end_sandbox

new_sandbox "a review asked for by hand is refused from another repository's folder too"
rails_project
review --repo other/elsewhere
[ -e "$PROMPT_SEEN" ] && bad "a session ran" || ok "no session ran"
end_sandbox

new_sandbox "a fork whose upstream is the PR's repository is its checkout"
rails_project copilot claude-review
git -C "$MAIN" remote set-url origin https://github.com/me/repo.git
git -C "$MAIN" remote add upstream https://github.com/owner/repo.git
review --repo owner/repo --if-opted-in
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
end_sandbox

new_sandbox "a fork's votes are fetched from its upstream, never its origin"
rails_project
git -C "$MAIN" remote set-url origin https://github.com/me/repo.git
git -C "$MAIN" remote add upstream https://github.com/owner/repo.git
review --repo owner/repo
fetched="$(cat "$FETCH_SEEN" 2>/dev/null)"
assert_has "$fetched" "upstream +refs/heads/main:refs/remotes/upstream/main pull/7/head" "the base and the PR's head come from upstream"
assert_lacks "$fetched" "origin" "nothing is fetched from the fork"
assert_has "$(cat "$PROMPT_SEEN" 2>/dev/null)" '- Remote: upstream' "the session is told which remote holds the PR"
end_sandbox

new_sandbox "a direct checkout fetches from origin, as before"
rails_project
git -C "$MAIN" remote add mirror https://github.com/owner/repo.git
review
assert_has "$(cat "$FETCH_SEEN" 2>/dev/null)" "origin +refs/heads/main:refs/remotes/origin/main pull/7/head" "origin wins where it names the repository"
assert_has "$(cat "$PROMPT_SEEN" 2>/dev/null)" '- Remote: origin' "the session is told origin"
end_sandbox

new_sandbox "a PR the checkout cannot fetch gets a reason, not advice"
rails_project
GIT_FETCH_FAIL=1 review
[ -e "$PROMPT_SEEN" ] && bad "a session voted on refs it could not fetch" || ok "no session ran"
assert_has "$OUT" "not reviewed" "says it did not review"
assert_has "$OUT" "origin" "names the remote it tried"
assert_lacks "$(ls "$MAIN"/tmp/reviews/pr-7 2>/dev/null)" "claude-review.md" "no review was written"
end_sandbox

new_sandbox "an ssh remote matches whatever its case"
rails_project copilot claude-review
git -C "$MAIN" remote set-url origin git@github.com:Owner/Repo.git
review --repo owner/repo --if-opted-in
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
end_sandbox

new_sandbox "a folder that is no repository reviews nothing"
rails_project copilot claude-review
RUN_FROM="$SANDBOX/home" review --repo owner/repo --if-opted-in
[ -e "$PROMPT_SEEN" ] && bad "a session ran" || ok "no session ran"
assert_has "$OUT" "not reviewed" "says it did not review"
end_sandbox

# --- whose PR -----------------------------------------------------------

# The review is the comment the author's own review round consumes, so it runs
# only on the runner's own PR. A colleague's is kit:visual-review's, in a session.

refused_cleanly() { # label prefix
  [ -e "$PROMPT_SEEN" ] && bad "$1: a session ran" || ok "$1: no session ran"
  [ -e "$FETCH_SEEN" ] && bad "$1: the PR was fetched" || ok "$1: nothing fetched"
  [ -e "$COMMENT_SEEN" ] && bad "$1: a comment was posted" || ok "$1: nothing posted"
  assert_eq "$(find "$MAIN/tmp" "$MAIN/.git/kit-reviews" -name claude-review.md 2>/dev/null)" "" "$1: no review written"
  assert_has "$OUT" "not reviewed" "$1: says it did not review"
  assert_has "$OUT" "kit:visual-review" "$1: points to kit:visual-review"
}

new_sandbox "a colleague's PR is refused, with or without --post"
rails_project
PR_AUTHOR=colleague review
refused_cleanly "by default"
assert_has "$OUT" "colleague" "names whose PR it is"
PR_AUTHOR=colleague review --post
refused_cleanly "with --post"
PR_AUTHOR=colleague review --no-post
refused_cleanly "with --no-post"
end_sandbox

new_sandbox "a colleague's PR is refused on create, even where the project opts in"
rails_project copilot claude-review
PR_AUTHOR=colleague review --if-opted-in --detach
refused_cleanly "on create"
end_sandbox

new_sandbox "a PR whose author cannot be told from the runner is refused, saying why"
rails_project
GH_LOGIN_FAIL=1 review --post
refused_cleanly "login unresolved"
assert_has "$OUT" "could not" "says whose PR it is could not be determined"
end_sandbox

new_sandbox "your own PR is reviewed and posted by default"
rails_project
review
[ -e "$PROMPT_SEEN" ] && ok "the session ran" || bad "no session ran"
assert_has "$(cat "$COMMENT_SEEN" 2>/dev/null)" "pr comment https://github.com/owner/repo/pull/7" "the review is posted on the PR"
end_sandbox

new_sandbox "your own PR with --no-post is written to a file, not posted"
rails_project
review --no-post
assert_file "$MAIN/tmp/reviews/pr-7/claude-review.md" "written to the file"
[ -e "$COMMENT_SEEN" ] && bad "a comment was posted" || ok "nothing posted"
end_sandbox

# --- footer -------------------------------------------------------------

new_sandbox "the footer names the PR's branch, and no local path or host"
rails_project
review
footer="$(sed -n '/^- Footer:/,$p' "$PROMPT_SEEN" 2>/dev/null)"
assert_has "$footer" "feature-7" "names the PR's head branch"
assert_lacks "$footer" "$SANDBOX" "carries no local path"
assert_lacks "$footer" "$(hostname -s)" "carries no hostname"
end_sandbox

new_sandbox "the session inherits no billing variable, and only the log names one"
rails_project
(for v in $KIT_BILLING_NAMES; do export "$v=billing-test-$v"; done; review)
assert_file "$AUTH_SEEN" "the session ran"
assert_eq "$(cat "$AUTH_SEEN" 2>/dev/null)" "" "no variable from the set reached it"
log="$(cat "$HOME"/.claude/logs/pr-review/*.log)"
assert_has "$log" "CLAUDE_CODE_USE_VERTEX" "the log names what it cleared"
assert_lacks "$log" "billing-test-" "and no value"
footer="$(sed -n '/^- Footer:/,$p' "$PROMPT_SEEN" 2>/dev/null)"
assert_has "$footer" "auth **subscription**" "the footer reads plain subscription"
assert_lacks "$footer" "CLAUDE_CODE_USE_VERTEX" "and names no cleared variable"
end_sandbox

# A route in Claude Code's own settings never passes through the shell, so the
# session is handed settings that outrank them. The stub reads what it was handed;
# whether the CLI honours the blank is Claude Code's, not this repo's, to test.
new_sandbox "the session is handed settings that blank every billing route"
rails_project
mkdir -p "$SANDBOX/tmp"
(export TMPDIR="$SANDBOX/tmp"; review)
blanked="$(python3 -c '
import json, os, sys
s = json.load(open(sys.argv[1]))
env = s.get("env", {})
print("helper" if s.get("apiKeyHelper", None) == "" else "")
print(" ".join(v for v in os.environ["KIT_BILLING_NAMES"].split() if env.get(v, None) == ""))
' "$SETTINGS_SEEN" 2>/dev/null)"
assert_eq "$(printf '%s\n' "$blanked" | sed -n 1p)" "helper" "apiKeyHelper is blanked"
assert_eq "$(printf '%s\n' "$blanked" | sed -n 2p)" "$KIT_BILLING_NAMES" "every variable in the set is blanked in env"
assert_eq "$(ls "$SANDBOX"/tmp/pr-review-settings.* 2>/dev/null)" "" "no settings file is left behind"
end_sandbox

new_sandbox "without the settings file, the footer does not claim the subscription"
rails_project
(export TMPDIR="$SANDBOX/no-such-dir"; review)
assert_file "$PROMPT_SEEN" "the review still runs"
footer="$(sed -n '/^- Footer:/,$p' "$PROMPT_SEEN" 2>/dev/null)"
assert_lacks "$footer" "subscription" "the footer claims no subscription"
assert_has "$footer" "auth **unverified**" "it says the auth is unverified"
assert_has "$(cat "$HOME"/.claude/logs/pr-review/*.log)" "no billing-blank settings file" "the log says why"
end_sandbox

# --- turn budget --------------------------------------------------------

new_sandbox "a larger PR gets a larger turn budget, up to a cap"
rails_project
PR_CHANGED=2 review; small="$(cat "$TURNS_SEEN")"
[ "$small" -ge 60 ] && ok "a small PR keeps today's 60 ($small)" || bad "a small PR fell below 60 ($small)"
PR_CHANGED=30 review; mid="$(cat "$TURNS_SEEN")"
PR_CHANGED=500 review; huge="$(cat "$TURNS_SEEN")"
PR_CHANGED=5000 review; huger="$(cat "$TURNS_SEEN")"
[ "$mid" -gt "$small" ] && ok "30 files ($mid) beat 2 ($small)" || bad "30 files ($mid) did not beat 2 ($small)"
[ "$huge" -gt "$mid" ] && ok "500 files ($huge) beat 30 ($mid)" || bad "500 files ($huge) did not beat 30 ($mid)"
[ "$huge" = "$huger" ] && ok "capped at $huge" || bad "no cap: $huge then $huger"
assert_has "$(cat "$HOME"/.claude/logs/pr-review/*.log)" "turns=$huge" "the log records the budget"
end_sandbox

new_sandbox "an explicit turn budget wins"
rails_project
PR_CHANGED=500 PR_REVIEW_MAX_TURNS=17 review
assert_has "$(cat "$TURNS_SEEN" 2>/dev/null)" "17" "PR_REVIEW_MAX_TURNS is used as given"
end_sandbox

# --- summary ------------------------------------------------------------

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ] || exit 1
