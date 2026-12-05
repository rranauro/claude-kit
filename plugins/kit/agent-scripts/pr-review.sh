#!/usr/bin/env bash
# Review a GitHub PR with a headless `claude -p` session.
#
# The session runs kit:visual-review's headless form, which takes the advice from
# three independent votes and owns the comment's shape — the one copy. Two
# entry points:
#   1. /kit:new-pull-request, right after `gh pr create` — your own PRs, posts a
#                                             PR comment
#   2. a manual run                         — a second pass on your own PR's
#                                             updated HEAD
#
# It reviews only your own PRs, and refuses a colleague's: the comment is the one
# the author's review round consumes. Review a colleague's PR with
# kit:visual-review in a Claude session.
#
# Inside a Claude session the path is "${CLAUDE_PLUGIN_ROOT}/agent-scripts/pr-review.sh".
#
# Usage: pr-review.sh [options] <pr-url-or-number>
#
#   --repo <owner/name>   default: inferred from cwd by gh
#   --detach              run in background; log to ~/.claude/logs/pr-review
#   --post                post the review as a PR comment (the default)
#   --no-post             write to a local file instead
#   --out-dir <path>      where --no-post writes; default the project's declared
#                         review Location, else <project>/tmp/reviews/pr-<n>
#   --source <label>      provenance label for the footer (default: manual)
#   --model <id>          model to run the review on
#
# A review that will post first stamps the PR with a placeholder comment, which
# the review replaces when it lands. The stamp is how the review round knows a
# review was started and is worth waiting for (await-reviews.sh).
#
# Kill switch: SKIP_PR_REVIEW=1 starts nothing and stamps nothing. The unattended
# runner sets it, so its PRs get no review and no round waits on one.
#
# Everything is detected at runtime. There is no config file to write.

set -uo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/../lib/default-model.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../lib/subscription-auth.sh"
MODEL="$KIT_DEFAULT_MODEL"
SOURCE="manual"
REPO=""
OUT_DIR=""
DETACH=0
POST="yes"
PR_ARG=""

while [ $# -gt 0 ]; do
  case "$1" in
    --repo)    REPO="$2"; shift 2 ;;
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --detach)  DETACH=1; shift ;;
    --post)    POST="yes"; shift ;;
    --no-post) POST="no"; shift ;;
    --source)  SOURCE="$2"; shift 2 ;;
    --model)   MODEL="$2"; shift 2 ;;
    -h|--help) sed -n '2,/^$/p' "$0"; exit 0 ;;
    *)         PR_ARG="$1"; shift ;;
  esac
done

[ -n "$PR_ARG" ] || { echo "error: no PR given" >&2; exit 1; }

# --- Resolve PR ---------------------------------------------------------------
if [ -z "$REPO" ]; then
  case "$PR_ARG" in
    https://github.com/*)
      REPO="$(printf '%s' "$PR_ARG" | sed -E 's#https://github.com/([^/]+/[^/]+)/pull/.*#\1#')" ;;
    *)
      REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)" ;;
  esac
fi
[ -n "$REPO" ] || { echo "error: could not resolve repo" >&2; exit 1; }

PR_NUM="$(printf '%s' "$PR_ARG" | grep -Eo '[0-9]+$')"
[ -n "$PR_NUM" ] || { echo "error: could not parse PR number from '$PR_ARG'" >&2; exit 1; }
PR_URL="https://github.com/${REPO}/pull/${PR_NUM}"

if [ -n "${SKIP_PR_REVIEW:-}" ]; then
  echo "not reviewed: SKIP_PR_REVIEW is set; no review of PR #${PR_NUM}"
  exit 0
fi

# --- Whose checkout -----------------------------------------------------------
# Everything below reads the project from this folder, and /kit:new-pull-request
# runs this from the session's, which need not be the PR's repository. docs/pr-review.md has
# the rule; any remote counts, so a fork whose upstream is the PR's repository does.
# The remote that matched is the one the votes fetch from — origin where it names
# the repository, so a direct checkout fetches exactly as it always did.
REMOTE="$(git remote -v 2>/dev/null | awk -v repo="$REPO" '
  $3 != "(fetch)" { next }
  { url = $2; sub(/^.*github\.com[:\/]/, "", url); sub(/\/$/, "", url); sub(/\.git$/, "", url) }
  tolower(url) != tolower(repo) { next }
  $1 == "origin" { r = $1; exit }
  !r             { r = $1 }
  END            { if (r) print r }')"
if [ -z "$REMOTE" ]; then
  echo "not reviewed: this folder is not a checkout of ${REPO}, so its rules would decide for the wrong project; no review of PR #${PR_NUM}"
  exit 0
fi


# The deepest directory holding every file the PR changes. Paginated through the REST
# endpoint because `gh pr view --json files` stops at 100, and a large PR whose first
# hundred files share a project would be filed under it.
common_dir() {
  printf '%s\n' "$PR_FILES" | awk -F/ '
    NR==1 { n = NF - 1; for (i = 1; i <= n; i++) p[i] = $i; next }
    { for (i = 1; i <= n; i++) if ($i != p[i]) { n = i - 1; break } }
    END { for (i = 1; i <= n; i++) printf "%s%s", (i > 1 ? "/" : ""), p[i] }'
}

# The nearest directory at or above that one, short of the root, holding any of the
# given files. Build markers find the project a review is filed under — detected from
# an artifact rather than a directory name, so a single-project repo and a PR spanning
# two projects both resolve to the root. CLAUDE.md finds the sub-project whose rules
# apply, as kit:project-rules defines it; the two can sit at different depths.
nearest_with() {
  local root="$1" dir name; shift
  dir="$(common_dir)"
  while [ -n "$dir" ]; do
    for name in "$@"; do
      [ -e "${root}/${dir}/${name}" ] && { printf '%s' "$dir"; return 0; }
    done
    case "$dir" in */*) dir="${dir%/*}" ;; *) dir="" ;; esac
  done
}

# The lines of a `## <heading>` section in the project's rules. Files are taken
# nearest first, in kit:project-rules order, and the first one carrying the section
# is the rule whole — a line it lacks falls to the default rather than to a farther
# file's line.
rules_section() {
  local heading="$1" file
  for file in "${RULES_FILES[@]}"; do
    [ -f "$file" ] || continue
    awk -v h="## ${heading}" '
      /^## / { sub(/[[:space:]]*$/, ""); in_section = ($0 == h); found = found || in_section; next }
      in_section { print }
      END { exit !found }
    ' "$file" && return 0
  done
  return 0
}

# The main checkout, the PR's files, and the rules files that govern them. Read
# from the main checkout, never the current worktree — CLAUDE.local.md is
# gitignored, so a worktree lacks it, and a review outlives the branch it was
# written against. `--git-common-dir` resolves to the main checkout's .git from
# inside any linked worktree, which is why it is used instead of `--show-toplevel`.
resolve_project() {
  [ -n "${MAIN_CHECKOUT:-}" ] && return 0
  # --path-format=absolute needs git >=2.31; older git echoes it back as a
  # literal unrecognized flag, so resolve to absolute via cd/pwd instead.
  COMMON_DIR="$(git rev-parse --git-common-dir 2>/dev/null)"
  if [ -n "$COMMON_DIR" ]; then
    COMMON_DIR="$(cd "$COMMON_DIR" 2>/dev/null && pwd)"
  fi
  if [ -n "$COMMON_DIR" ]; then
    MAIN_CHECKOUT="$(dirname "$COMMON_DIR")"
  else
    MAIN_CHECKOUT="$(git rev-parse --show-toplevel)"
  fi
  PR_FILES="$(gh api --paginate "repos/${REPO}/pulls/${PR_NUM}/files" --jq '.[].filename' 2>/dev/null)"
  PROJECT_DIR="$(nearest_with "$MAIN_CHECKOUT" Gemfile package.json pyproject.toml go.mod Cargo.toml pom.xml mix.exs composer.json)"
  PROJECT_ROOT="${MAIN_CHECKOUT}${PROJECT_DIR:+/${PROJECT_DIR}}"
  RULES_DIR="$(nearest_with "$MAIN_CHECKOUT" CLAUDE.md)"
  RULES_FILES=(${RULES_DIR:+"${MAIN_CHECKOUT}/${RULES_DIR}/CLAUDE.local.md" "${MAIN_CHECKOUT}/${RULES_DIR}/CLAUDE.md"}
    "${MAIN_CHECKOUT}/CLAUDE.local.md" "${MAIN_CHECKOUT}/CLAUDE.md")
}

# Facts about the PR come from GitHub, never the checkout this runs in —
# a manual run starts from the main checkout, whose local diff is empty.
PR_INFO="$(gh pr view "$PR_NUM" --repo "$REPO" --json author,additions,deletions,changedFiles,headRefName,baseRefName \
  -q '.author.login, .changedFiles, "\(.changedFiles) files changed, +\(.additions) -\(.deletions)", .headRefName, .baseRefName' 2>/dev/null)"
AUTHOR="$(printf '%s\n' "$PR_INFO" | sed -n 1p)"
FILES_CHANGED="$(printf '%s\n' "$PR_INFO" | sed -n 2p)"
CHANGED="$(printf '%s\n' "$PR_INFO" | sed -n 3p)"
BRANCH="$(printf '%s\n' "$PR_INFO" | sed -n 4p)"
BASE="$(printf '%s\n' "$PR_INFO" | sed -n 5p)"
[ -n "$AUTHOR" ] || { echo "error: could not fetch PR #${PR_NUM} in ${REPO}" >&2; exit 1; }

# --- Whose PR -----------------------------------------------------------------
# Refused before the PR's refs are fetched or a session runs, and --post grants
# no exemption; docs/pr-review.md says why. An unresolved login cannot show the
# PR is the runner's, so it refuses too.
ME="$(gh api user -q .login 2>/dev/null)"
WHY=""
if [ -z "$ME" ]; then
  WHY="whose PR it is could not be determined, since your GitHub login could not be resolved"
elif [ "$AUTHOR" != "$ME" ]; then
  WHY="it is ${AUTHOR}'s, not yours"
fi
if [ -n "$WHY" ]; then
  echo "not reviewed: PR #${PR_NUM}: ${WHY}; this script reviews only your own PRs, so review a colleague's with kit:visual-review in a Claude session"
  exit 0
fi

# --- Force subscription auth --------------------------------------------------
# Hooks and shells inherit whatever is exported, and a key or a provider switch
# from ~/.zshrc would bill the headless `claude -p` below to another account.
# Clearing the set leaves the CLI on the OAuth login in ~/.claude/.
#
# A route set in Claude Code's own settings — an `env` entry or an
# `apiKeyHelper` — never passes through the shell, so clearing it is not enough.
# Settings handed over with --settings outrank the user, project and local files,
# so the session gets one that blanks the set and the helper, as the runner's do.
#
# The footer claims "subscription" only once that file exists to be passed; a
# review that could not build it still runs, and says the rail is unverified.
# The footer is public: what was exported, and why the file is missing, go to
# the log only.
kit_clear_billing_env
AUTH_NOTE="${KIT_BILLING_CLEARED:+ (cleared ${KIT_BILLING_CLEARED})}"
SETTINGS_FILE="$(mktemp "${TMPDIR:-/tmp}/pr-review-settings.XXXXXX" 2>/dev/null)"
if [ -n "$SETTINGS_FILE" ] &&
   printf '{"apiKeyHelper": ""}' | kit_blank_billing_settings >"$SETTINGS_FILE" 2>/dev/null; then
  AUTH="subscription"
  SETTINGS_ARGS=(--settings "$SETTINGS_FILE")
else
  [ -n "$SETTINGS_FILE" ] && rm -f "$SETTINGS_FILE"
  SETTINGS_FILE=""
  AUTH="unverified"
  AUTH_NOTE="${AUTH_NOTE} (no billing-blank settings file could be built)"
  SETTINGS_ARGS=()
fi

# --- Provenance footer --------------------------------------------------------
# Computed here because the shell knows the invocation context and the headless
# session does not. Appended verbatim so every review self-reports where it came
# from, on what, and — critically — which billing rail it used. It names the PR's
# branch, not this folder's, and no local path or host: it is posted where anyone
# who can read the PR reads it.
#
# The kit commit is the git HEAD of this script's own copy — the commit it was
# merged at. It is unconfirmed: the session may load another copy, and a copy
# with no .git of its own reports whatever repository encloses it. The reader
# confirms it; the footer says so rather than pretending otherwise.
KIT_COMMIT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse HEAD 2>/dev/null || echo unknown)"

FOOTER="

---
<sub>Generated by \`pr-review.sh\` via \`${SOURCE}\` · branch \`${BRANCH:-unknown}\` · model \`${MODEL}\` · auth **${AUTH}** · kit commit \`${KIT_COMMIT:-unknown}\` (unconfirmed) · $(date -u +%FT%TZ)</sub>"


# --- Delivery -----------------------------------------------------------------
# Artifacts land in the main checkout, never the current worktree — a worktree's
# working files die with it. A `Location:` under `## Visual PR and review output`
# is the setting kit:visual-pr and kit:visual-review also read; a relative one
# resolves inside the project the review is filed under.
if [ "$POST" = "no" ] && [ -z "$OUT_DIR" ]; then
  resolve_project
  LOCATION="$(rules_section "Visual PR and review output" |
    sed -n 's/^- Location:[[:space:]]*//p' | sed 's/[[:space:]]*$//' | head -1)"
  LOCATION="${LOCATION//<n>/${PR_NUM}}"
  LOCATION="${LOCATION%/}"
  CANDIDATE="${PROJECT_DIR:+${PROJECT_DIR}/}tmp/reviews/pr-${PR_NUM}"
  if [ -n "$LOCATION" ]; then
    # Declared, so the project chose it; whether it is ignored is the project's call.
    case "$LOCATION" in
      /*) OUT_DIR="$LOCATION" ;;
      *)  OUT_DIR="${PROJECT_ROOT}/${LOCATION}" ;;
    esac
  elif git -C "$MAIN_CHECKOUT" check-ignore -q "${CANDIDATE}/claude-review.md" 2>/dev/null; then
    OUT_DIR="${MAIN_CHECKOUT}/${CANDIDATE}"
  else
    # nothing ignores the candidate, so creating it would add an untracked entry to a
    # repo that never asked for one. .git is never tracked and needs no ignore rule.
    OUT_DIR="${COMMON_DIR:-${MAIN_CHECKOUT}/.git}/kit-reviews/pr-${PR_NUM}"
  fi
fi
OUT_FILE="${OUT_DIR}/claude-review.md"

# The agent delivers nothing. It runs inside the sandbox of whatever launched it,
# where a Write or an mkdir outside the working directory is refused — and a refusal
# arriving after the review is written costs the entire run. Emitting to stdout
# always works, so the prompt's Delivery line says so; the shell below is what
# posts or saves it.

# --- Prompt -------------------------------------------------------------------
# The review's prose is kit:visual-review's, and its *Headless* section says what
# changes when nobody is there — so the prompt only names it. A second copy of
# the orchestration here is the drift that skill exists to end. The facts only
# this shell knows follow as an arguments block, which that section names; the
# footer comes last because the session copies it verbatim, to the end.
PROMPT="Invoke the kit:visual-review skill through the Skill tool on the pull request named below, in the form its *Headless* section describes, and follow that section exactly.

## Arguments

- PR: ${PR_URL}
- PR number: ${PR_NUM}
- Repo: ${REPO}
- Remote: ${REMOTE}
- Footer:
${FOOTER}"

# --- Run ----------------------------------------------------------------------
LOGDIR="$HOME/.claude/logs/pr-review"
mkdir -p "$LOGDIR"
LOG="$LOGDIR/$(date +%Y%m%d-%H%M%S)-pr${PR_NUM}.log"

CLAUDE_BIN="$(command -v claude || true)"
[ -n "$CLAUDE_BIN" ] || CLAUDE_BIN="$HOME/.local/bin/claude"

# A run out of turns dies before its comment and writes no artifact, and reading
# each changed file is what the votes spend — the diff arrives in one call however
# long it is. So the budget grows with the file count from a floor no PR gets less
# than, to a cap that bounds what one review can cost. An explicit
# PR_REVIEW_MAX_TURNS wins.
case "$FILES_CHANGED" in ''|*[!0-9]*) FILES_CHANGED=0 ;; esac
MAX_TURNS=$((60 + 2 * FILES_CHANGED))
[ "$MAX_TURNS" -gt 150 ] && MAX_TURNS=150
MAX_TURNS="${PR_REVIEW_MAX_TURNS:-$MAX_TURNS}"

# The PR's size is logged so an unexpectedly expensive run is visible after the fact.
echo "$(date -u +%FT%TZ) pr=${PR_URL} author=${AUTHOR} source=${SOURCE} model=${MODEL} auth=${AUTH}${AUTH_NOTE} post=${POST} changed=[${CHANGED}] turns=${MAX_TURNS}" >>"$LOG"

# Capture, then deliver. A review that reaches stdout and fails to land is still
# in the log; one the agent failed to write is not — the agent's own report of the
# failure becomes the only trace, and nothing reads it.
# The votes read the PR's base and head from $REMOTE. One that cannot reach them
# would judge whatever refs the checkout does hold, and advice taken on other refs
# is worse than none — so an unfetchable PR stops before a session is spent. It runs
# here rather than up front so a detached launch, /kit:new-pull-request's, never holds
# the caller's session on a network round trip. The base goes to an explicit
# $REMOTE/$BASE, the ref the stakes vote reads the project's triggers from: a
# remote whose fetch refspec tracks other branches would otherwise leave it stale.
NOT_FETCHED="not reviewed: PR #${PR_NUM}'s base and head could not be fetched from the ${REMOTE} remote, so no vote could judge them; no review of PR #${PR_NUM}"

run_review() {
  local body status
  # An interrupted review would otherwise leave its settings file behind. The
  # trap is set in whichever process runs the review, never the detached
  # launcher, whose immediate exit would delete the file its worker still needs.
  trap '[ -n "$SETTINGS_FILE" ] && rm -f "$SETTINGS_FILE"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  if ! git fetch --quiet "$REMOTE" "+refs/heads/${BASE}:refs/remotes/${REMOTE}/${BASE}" \
       "pull/${PR_NUM}/head" >>"$LOG" 2>&1; then
    echo "$NOT_FETCHED" | tee -a "$LOG"
    [ -n "$SETTINGS_FILE" ] && rm -f "$SETTINGS_FILE"
    return 2
  fi
  body="$("$CLAUDE_BIN" -p --model "$MODEL" --max-turns "$MAX_TURNS" \
    ${SETTINGS_ARGS[@]+"${SETTINGS_ARGS[@]}"} \
    --dangerously-skip-permissions "$PROMPT" 2>>"$LOG" </dev/null)"
  status=$?
  [ -n "$SETTINGS_FILE" ] && rm -f "$SETTINGS_FILE"
  printf '%s\n' "$body" >>"$LOG"
  if [ "$status" -ne 0 ] || [ -z "$body" ]; then
    echo "FAILED: claude exited ${status} with ${#body} bytes of review" >>"$LOG"
    return 1
  fi

  # A headless agent still editorializes: it will preface the review, or fence the
  # whole thing to show it is quoting the required first lines. Both break the
  # marker contract /kit:review-copilot reads, and a fenced body posts as literal
  # code. Cut to the last marker — the real body is always the final one — and drop
  # a fence closing at EOF. The log above keeps the unedited output.
  # A contested shape finding rides ahead of the review as its own marked block, so
  # the alternatives reach the architecture scan as a lead whichever way the vote
  # went. Take the last such block before the review's marker; the cut below drops it
  # from the review itself.
  local shape
  shape="$(printf '%s\n' "$body" | awk '
    /^<!-- kit-shape-review -->/ { buf = ""; on = 1 }
    /<!-- claude-pr-review -->/  { if (on) keep = buf; on = 0 }
    on { buf = buf $0 "\n" }
    END { printf "%s", keep }')"

  local start
  start="$(printf '%s\n' "$body" | grep -n '<!-- claude-pr-review -->' | tail -1 | cut -d: -f1)"
  if [ -z "$start" ]; then
    echo "FAILED: review carries no <!-- claude-pr-review --> marker" >>"$LOG"
    return 1
  fi
  body="$(printf '%s\n' "$body" | tail -n "+${start}" |
    awk 'NR > 1 { print prev } { prev = $0 } END { if (prev != "```") print prev }')"
  if [ "$POST" = "yes" ]; then
    # Into the stamp, so the PR carries one Claude comment; a stamp that never
    # posted, or will not take the edit, leaves the review a comment of its own.
    if ! { [ -n "$STAMP_ID" ] && printf '%s\n' "$body" | gh api --method PATCH \
         "repos/${REPO}/issues/comments/${STAMP_ID}" -F body=@- >>"$LOG" 2>&1; }; then
      printf '%s\n' "$body" | gh pr comment "$PR_URL" --body-file - >>"$LOG" 2>&1 || {
        echo "FAILED: review produced but gh pr comment rejected it" >>"$LOG"; return 1; }
    fi
  else
    mkdir -p "$OUT_DIR" || { echo "FAILED: cannot create ${OUT_DIR}" >>"$LOG"; return 1; }
    printf '%s\n' "$body" >"$OUT_FILE" || return 1
  fi
  deliver_shape_lead "$shape"
}

# The review has landed, so a lead that fails to post is logged rather than failing
# the run. The label follows the comment only when the comment landed: a label with
# no marked review behind it is a lead the scan finds nothing in.
deliver_shape_lead() {
  [ -n "$1" ] || return 0
  if [ "$POST" = "yes" ]; then
    printf '%s' "$1" | gh pr comment "$PR_URL" --body-file - >>"$LOG" 2>&1 &&
      gh pr edit "$PR_URL" --add-label kit-shape-lead >>"$LOG" 2>&1 ||
      echo "FAILED: shape lead not posted or not labelled kit-shape-lead" >>"$LOG"
  else
    printf '%s' "$1" >"${OUT_DIR}/shape-review.md" ||
      echo "FAILED: cannot write ${OUT_DIR}/shape-review.md" >>"$LOG"
  fi
}

# --- Stamp --------------------------------------------------------------------
# Posted here, after every gate has passed and before the run detaches, so it is
# on the PR by the time the caller returns: the review round reads it once, as it
# starts, to decide whether to wait for this review. It goes only where the review
# will post — a colleague's PR is never commented on unasked. A review that later
# fails leaves the stamp behind, and the round reports the review missing, which
# is what happened.
STAMP_ID=""
if [ "$POST" = "yes" ]; then
  STAMP_ID="$(gh api --method POST "repos/${REPO}/issues/${PR_NUM}/comments" \
    -f body="<!-- claude-pr-review-started -->
The Claude review of this PR is running. This comment is replaced by the review when it lands." \
    --jq .id 2>>"$LOG")" || STAMP_ID=""
  [ -n "$STAMP_ID" ] || echo "stamp not posted; the review will post as a comment of its own" >>"$LOG"
fi

if [ "$DETACH" = "1" ]; then
  ( trap '' HUP; run_review ) >/dev/null 2>&1 &
  disown 2>/dev/null || true
  if [ "$POST" = "no" ]; then DEST="writing to: $OUT_FILE"; else DEST="posting as a PR comment"; fi
  echo "review of PR #${PR_NUM} running in background; ${DEST}; log: $LOG"
  exit 0
fi

run_review
case $? in
  0) [ "$POST" = "no" ] && echo "review written to: $OUT_FILE"; exit 0 ;;
  2) exit 0 ;;
esac

# The one thing the old version could not do: say that it failed.
echo "error: review of PR #${PR_NUM} failed; see $LOG" >&2
exit 1
