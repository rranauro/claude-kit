#!/usr/bin/env bash
set -uo pipefail

# A captured image that cannot reach the PR — the upload refused, or a `gh`
# that cannot attach — is written into the body as "Not captured — <why>"
# naming the local image path, and the script still exits 0, asserted with
# `gh` stubbed on PATH. Every `gh` call other than reading and editing the
# body fails, so whatever the script tries in order to attach is refused.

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

new_sandbox() { # name refusal-message
  current="$1"
  echo "==> $current"
  SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir -p "$SANDBOX/bin" "$SANDBOX/shots"
  export BODY="$SANDBOX/body.md" OUT="$SANDBOX/out.md" CALLS="$SANDBOX/calls" REFUSAL="$2"
  : > "$OUT"
  : > "$CALLS"

  # A real PNG on disk, outside any checkout, as a capture leaves it.
  IMG="$SANDBOX/shots/c2-badge.png"
  printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\0\1\0\0\0\1\b\6\0\0\0\x1f\x15\xc4\x89\0\0\0\rIDATx\x9cc\xf8\xff\xff?\0\5\xfe\2\xfe\xa7\x35\x81\x84\0\0\0\0IEND\xaeB`\x82' > "$IMG"

  # Reading the body prints it with one newline added, as the real `gh` does;
  # editing it records the new body. Anything else is refused.
  cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "pr view")
    case " $* " in
      *" --jq "*|*" -q "*) cat "$BODY"; echo ;;
      *" --json "*) jq -Rs '{body: .}' < "$BODY" ;;
      *) cat "$BODY"; echo ;;
    esac
    exit 0 ;;
  "pr edit")
    while [ $# -gt 0 ]; do
      case "$1" in
        --body-file|-F) cp "$2" "$OUT" ;;
        --body|-b) printf '%s' "$2" > "$OUT" ;;
      esac
      shift
    done
    exit 0 ;;
esac
echo "$REFUSAL" >&2
exit 1
GH
  chmod +x "$SANDBOX/bin/gh"
  export PATH="$SANDBOX/bin:$ORIG_PATH"
}

held_body() { # local-image-path
  printf '%s' "## Gist

Adds the badge.

## Acceptance Criteria

- C2 met

## Evidence

- **Before:** red
  **After:** green

### Screenshots

![C1 — the filter panel](https://github.com/user-attachments/assets/0b7c1d2e-aaaa-bbbb-cccc-000000000001)
![C2 — the badge on /blog with the filter open]($1)

## Instructions

1. Open /blog.

## Reversibility

**Undo:** easy"
}

check_rewrite() {
  held_body "$IMG" > "$BODY"
  local before body total k n line rest
  out="$(cd "$SANDBOX" && "$SCRIPT" 7 2>&1)"; code=$?
  assert_eq "$code" 0 "exits 0 so the pass does not stop"

  body="$(cat "$OUT")"
  if [ -n "$body" ]; then ok "writes the body"; else bad "writes the body"; printf '       script said: %s\n' "$out" >&2; return; fi

  if printf '%s\n' "$body" | grep -qF "]($IMG)"; then
    bad "the local image is no longer linked as an image"
  else ok "the local image is no longer linked as an image"; fi

  line="$(printf '%s\n' "$body" | grep -F "Not captured — " | grep -F "$IMG" | head -n1)"
  if [ -n "$line" ]; then ok "a Not captured line names the local image path"
  else bad "a Not captured line names the local image path"; printf '%s\n' "$body" | sed 's/^/       /' >&2; fi

  rest="${line#*Not captured — }"
  rest="${rest//$IMG/}"
  case "$rest" in
    *[[:alnum:]]*) ok "says why" ;;
    *) bad "says why"; printf '       line: %s\n' "$line" >&2 ;;
  esac

  # The image's line is the only one rewritten: every line above it and every
  # line below it is as the author wrote it.
  before="$(held_body "$IMG")"
  total="$(printf '%s\n' "$before" | wc -l | tr -d ' ')"
  k="$(printf '%s\n' "$before" | grep -nF "]($IMG)" | cut -d: -f1)"
  n=$((total - k))
  assert_eq "$(printf '%s\n' "$body" | head -n $((k - 1)))" \
            "$(printf '%s\n' "$before" | head -n $((k - 1)))" "every line above the image's is unchanged"
  assert_eq "$(printf '%s\n' "$body" | tail -n "$n")" \
            "$(printf '%s\n' "$before" | tail -n "$n")" "every line below the image's is unchanged"
}

# --- cases --------------------------------------------------------------

new_sandbox "a gh that cannot attach" 'unknown command "attach" for "gh"'
check_rewrite

new_sandbox "an upload the server refuses" 'HTTP 403: Upload refused (https://api.github.com/)'
check_rewrite

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
