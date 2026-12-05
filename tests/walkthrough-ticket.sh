#!/usr/bin/env bash
set -uo pipefail

# Which issue walkthrough-ticket.sh names as a slice's walkthrough ticket,
# asserted with `gh` stubbed on PATH. The traps are a blocked-by marker that
# names the slice on an issue that is not a walkthrough ticket — the labels are
# the query's, so the stub records them — and a failed lookup read as "none".

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/plugins/kit/agent-scripts/walkthrough-ticket.sh"

passed=0
failed=0
ok()  { echo "  ok   $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL $1" >&2; failed=$((failed + 1)); }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$GH_ARGS"
[ -n "${GH_FAIL:-}" ] && { echo "gh: boom" >&2; exit 1; }
cat "$GH_ROWS"
SH
chmod +x "$tmp/bin/gh"
export GH_ARGS="$tmp/args" GH_ROWS="$tmp/rows"

cat > "$tmp/rows" <<'JSON'
[
  {"number": 90, "body": "walk it\n<!-- kit-blocked-by: 10, 11,12 -->"},
  {"number": 80, "body": "<!-- kit-blocked-by: 11 -->"},
  {"number": 70, "body": "no marker, mentions 11"}
]
JSON

run() { PATH="$tmp/bin:$PATH" "$SCRIPT" "$@"; }

echo "==> walkthrough-ticket.sh"

out="$(run 12)"; code=$?
[ "$code" -eq 0 ] && [ "$out" = "90" ] && ok "names the ticket whose marker names the slice" \
  || bad "names the ticket whose marker names the slice (exit $code, got '$out')"

out="$(run 11)"
[ "$out" = "80" ] && ok "names the lowest of two" || bad "names the lowest of two (got '$out')"

out="$(run 1)"; code=$?
[ "$code" -eq 0 ] && [ -z "$out" ] && ok "a slice no marker names gets nothing, exit 0" \
  || bad "a slice no marker names gets nothing, exit 0 (exit $code, got '$out')"

run 10 >/dev/null
args="$(cat "$tmp/args")"
case "$args" in
  *"--state open"*"--label user-experience --label ready-for-human"*"--limit"*) ok "queries open issues with both canonical labels and a limit" ;;
  *) bad "queries open issues with both canonical labels and a limit (got: $args)" ;;
esac

run 10 --kind "Type: UX" --human human >/dev/null
args="$(cat "$tmp/args")"
case "$args" in
  *"--label Type: UX --label human"*) ok "takes the project's spellings" ;;
  *) bad "takes the project's spellings (got: $args)" ;;
esac

rm -f "$tmp/args"
out="$(run 12 --kind "")"; code=$?
[ "$code" -eq 0 ] && [ -z "$out" ] && [ ! -e "$tmp/args" ] && ok "a project with no such label gets nothing, without a query" \
  || bad "a project with no such label gets nothing, without a query (exit $code, got '$out')"

out="$(GH_FAIL=1 run 12 2>/dev/null)"; code=$?
[ "$code" -eq 1 ] && [ -z "$out" ] && ok "a failed lookup exits 1 and names nothing" \
  || bad "a failed lookup exits 1 and names nothing (exit $code, got '$out')"

run 2>/dev/null; code=$?
[ "$code" -eq 2 ] && ok "no issue is a usage error" || bad "no issue is a usage error (exit $code)"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
