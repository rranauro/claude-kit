#!/usr/bin/env bash
set -uo pipefail

# How local images in a PR body reach GitHub, asserted with `gh` stubbed on PATH
# as one that attaches: it rewrites each attached reference to an uploaded URL
# unless the file is on the refusal list, and exits non-zero when any was
# refused, as the real one does. The trap is the rest of the body — only an
# image's own line may move.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="${PR_BODY_ATTACH_SCRIPT:-$ROOT/plugins/kit/scripts/pr-body-attach.sh}"
ORIG_PATH="$PATH"

passed=0
failed=0
current=""

ok()  { echo "  ok   $current — $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $current — $1" >&2; failed=$((failed + 1)); }

assert_eq() { # actual expected label
  if [ "$1" = "$2" ]; then ok "$3"
  else bad "$3"; diff <(printf '%s\n' "$2") <(printf '%s\n' "$1") | sed 's/^/       /' >&2; fi
}

assert_has() { # haystack needle label
  case "$1" in
    *"$2"*) ok "$3" ;;
    *)      bad "$3"; printf '       expected to find: %s\n' "$2" >&2 ;;
  esac
}

new_sandbox() {
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir -p "$SANDBOX/bin" "$SANDBOX/shots"
  export BODY="$SANDBOX/body.md" CALLS="$SANDBOX/calls" REFUSE=""
  : > "$CALLS"
  for shot in c1 c2 icon; do printf 'png' > "$SANDBOX/shots/$shot.png"; done

  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$1 $2" in
  "pr view") cat "$BODY"; echo; exit 0 ;;
  "pr edit")
    if [ "${3:-}" = "--help" ]; then echo "      --attach file   Attach an image or video file"; exit 0; fi
    printf '%s\n' "$*" >> "$CALLS"
    shift 3
    file="" attach=()
    while [ $# -gt 0 ]; do
      case "$1" in
        --body-file) file="$2"; shift ;;
        --attach) attach+=("$2"); shift ;;
      esac
      shift
    done
    new="$(cat "$file")" status=0
    for a in ${attach[@]+"${attach[@]}"}; do
      case " $REFUSE " in
        *" $a "*) status=1; echo "HTTP 413: $a is too large" >&2 ;;
        *) new="${new//"]($a)"/](https://github.com/user-attachments/assets/$(basename "$a"))}" ;;
      esac
    done
    printf '%s' "$new" > "$BODY"
    exit "$status" ;;
esac
exit 1
GH
  chmod +x "$SANDBOX/bin/gh"
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

body_with() { # c1-target c2-target
  printf '%s' "## Gist

Adds the badge. Shown in ![an inline icon](shots/icon.png) prose, which is the author's.

### Screenshots

![C1 — the filter panel]($1)
- ![C2 — the badge with the filter open]($2)

\`\`\`
![an example in a fence](shots/icon.png)
\`\`\`

## Reversibility

**Undo:** easy"
}

run() { out="$(cd "$SANDBOX" && "$SCRIPT" 7 2>&1)"; code=$?; }

new_sandbox "every image uploads"
body_with shots/c1.png shots/c2.png > "$BODY"
run
assert_eq "$code" 0 "exits 0"
assert_eq "$(cat "$BODY")" "$(body_with https://github.com/user-attachments/assets/c1.png https://github.com/user-attachments/assets/c2.png)" \
  "only the two capture lines changed, each to its uploaded URL"
assert_eq "$(grep -c 'icon.png' "$CALLS")" 0 "an image inline in prose, or in a fence, is not attached"
assert_eq "$(grep -c -- '--attach' "$CALLS")" 1 "uploads in one edit"
assert_has "$out" "2 image(s) uploaded" "says how many uploaded"

new_sandbox "one upload refused"
body_with shots/c1.png shots/c2.png > "$BODY"
export REFUSE="shots/c2.png"
run
assert_eq "$code" 0 "exits 0 so the pass does not stop"
body="$(cat "$BODY")"
assert_has "$body" "![C1 — the filter panel](https://github.com/user-attachments/assets/c1.png)" "the uploaded image keeps its URL"
assert_has "$body" "- Not captured — the upload did not go through (gh pr edit exited 1: HTTP 413: shots/c2.png is too large). Local image: shots/c2.png. Would have shown: C2 — the badge with the filter open" \
  "the refused one says why, names its path and what it showed, and keeps its list marker"

new_sandbox "nothing local to attach"
body_with https://example.com/c1.png shots/missing.png > "$BODY"
before="$(cat "$BODY")"
run
assert_eq "$code" 0 "exits 0"
assert_eq "$(cat "$CALLS")" "" "edits nothing"
assert_eq "$(cat "$BODY")" "$before" "the body is untouched"

new_sandbox "a CRLF body"
body_with shots/c1.png shots/c2.png | sed 's/$/\r/' > "$BODY"
crlf="$(grep -c $'\r$' "$BODY")"
export REFUSE="shots/c1.png shots/c2.png"
run
assert_eq "$code" 0 "exits 0"
assert_eq "$(grep -c $'\r$' "$BODY")" "$crlf" "every line keeps its CRLF"

new_sandbox "the body cannot be read"
cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
exit 1
GH
run
assert_eq "$code" 1 "exits 1"
assert_has "$out" "could not read PR #7's body" "says so"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
