#!/usr/bin/env bash
set -uo pipefail

# Uploads every local image the PR's body references, through `gh pr edit
# --attach`, and rewrites each one that did not reach GitHub into a "Not
# captured" line naming its local path. It is the one way a captured image
# reaches a PR, attended or not, so no pass needs a browser to upload through.
#
# The body is read back after the upload rather than trusting the exit code:
# `gh` reports a partial failure only as a non-zero exit, without saying which
# file failed, and the body it leaves is the only per-image answer. An image
# that did not upload never stops the pass — it exits 0, and the reviewer reads
# why. Non-zero means the body itself could not be read or written.
#
# A script rather than prose for the reason `pr-body-left.sh` is one: the rest
# of the body must come back byte-for-byte, and `tests/pr-body-attach.sh` holds
# it to that.

if [ $# -ne 1 ]; then
  echo "usage: pr-body-attach.sh <pr>" >&2
  exit 2
fi
pr="$1"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

read_body() { # out-file
  gh pr view "$pr" --json body --jq .body > "$1" 2>/dev/null || {
    echo "pr-body-attach: could not read PR #$pr's body" >&2
    exit 1
  }
}

# Lists, one per line, each local image the body references that exists on
# disk — or, given a reason, rewrites those references into "Not captured".
scan() { # body-file out-file [reason]
  python3 - "$@" <<'PY'
import os, re, sys

body_path, out_path = sys.argv[1:3]
reason = sys.argv[3] if len(sys.argv) > 3 else None
# newline="" keeps a body written in GitHub's editor CRLF.
body = open(body_path, newline="").read()
# `--jq` adds one newline the body itself does not carry.
if body.endswith("\n"):
    body = body[:-1]

# An image on its own line, optionally a list item. Only that shape is a
# capture this pass wrote; an image inline in prose is the author's, and one
# indented four spaces or more is an indented code block. A destination in
# angle brackets is how Markdown spells a path with spaces.
IMAGE = re.compile(r'^(?P<lead> {0,3}(?:[-*+][ \t]+)?)!\[(?P<alt>[^\]]*)\]\((?:<(?P<bracketed>[^<>\n]+)>|(?P<bare>[^)\s<]+))(?:[ \t]+"[^"]*")?\)[ \t]*$')

def path_of(image):
    return image.group("bracketed") or image.group("bare")

def local(target):
    return not re.match(r"[a-zA-Z][a-zA-Z0-9+.-]*:", target) and os.path.isfile(target)

lines = body.splitlines(keepends=True)
found, fence = [], None
for i, line in enumerate(lines):
    text = line.rstrip("\r\n")
    m = re.match(r" {0,3}(`{3,}|~{3,})", text)
    if fence:
        if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) and not text.strip(m.group(1)[0] + " \t"):
            fence = None
        continue
    if m:
        fence = m.group(1)
        continue
    image = IMAGE.match(text)
    if image and local(path_of(image)):
        found.append((i, image))

with open(out_path, "w", newline="") as out:
    if reason is None:
        # One upload per file: `gh` refuses the same file attached twice, and
        # one upload rewrites every reference to it.
        out.write("".join(p + "\n" for p in dict.fromkeys(path_of(image) for _, image in found)))
    else:
        for i, image in found:
            ending = lines[i][len(lines[i].rstrip("\r\n")):]
            shown = image.group("alt").strip() or "what this image shows"
            lines[i] = (f"{image.group('lead')}Not captured — {reason}. "
                        f"Local image: {path_of(image)}. Would have shown: {shown}{ending}")
        out.write("".join(lines))
PY
}

read_body "$tmp/body"
scan "$tmp/body" "$tmp/images" || exit 1
if [ ! -s "$tmp/images" ]; then
  echo "attach: PR #$pr's body references no local image"
  exit 0
fi
count=$(wc -l < "$tmp/images" | tr -d ' ')

# The path is passed exactly as the body spells it, since that spelling is what
# `gh` matches when it rewrites the reference. A reference keeps the alt text
# already written there, so none is passed. A `gh` too old to attach fails here
# on the flag, and its own message becomes the reason.
args=()
while IFS= read -r image; do args+=(--attach "$image"); done < "$tmp/images"
gh pr edit "$pr" --body-file "$tmp/body" "${args[@]}" > /dev/null 2> "$tmp/err"
status=$?
if [ "$status" -eq 0 ]; then
  reason="gh attached it but left its reference pointing at the local file"
else
  why="$(grep -m1 '[^[:space:]]' "$tmp/err" | tr -d '\r')"
  reason="the upload did not go through (gh pr edit exited $status${why:+: $why})"
fi
read_body "$tmp/body"
scan "$tmp/body" "$tmp/images" || exit 1
if [ ! -s "$tmp/images" ]; then
  echo "attach: $count image(s) uploaded into PR #$pr's body"
  exit 0
fi

failed=$(wc -l < "$tmp/images" | tr -d ' ')
scan "$tmp/body" "$tmp/new" "$reason" || exit 1
gh pr edit "$pr" --body-file "$tmp/new" > /dev/null || {
  echo "pr-body-attach: could not write PR #$pr's body" >&2
  exit 1
}
echo "attach: $failed of $count image(s) did not reach PR #$pr; their lines now say Not captured — $reason"
