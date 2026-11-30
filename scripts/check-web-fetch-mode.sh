#!/bin/bash
# check-web-fetch-mode.sh — a PreToolUse guard that refuses `web_fetch` with `mode: "full"` unless a
# reason has been stated. Every other mode passes untouched.
#
# Why only that mode. A page's size cannot be known before it is fetched, so `full` is a bet with an
# unbounded downside — the documented ceiling is 10MB, roughly 2.9 million tokens. `truncated`, the
# default, caps the loss at 8,192 characters and can be escalated afterwards; `selective` returns only
# the sections matching a search phrase. Both bound the risk; `full` does not.
#
# Measured on this workspace before the guard existed: 90 `web_fetch` calls with a median of 1,794
# characters, and one call at 817,267 — about 227,000 tokens, and 65% of all `web_fetch` consumption
# in the entire history. Low frequency, extreme tail. This turns that bet into a stated decision.
#
# Reads the hook payload as JSON on stdin. Refuses with exit code 2, the only blocking mechanism Kiro
# offers; every other exit code lets the fetch run, so a broken guard costs tokens rather than breaking
# a session. Registered by .kiro/hooks/guard-web-fetch-mode.json, not run by hand.

set -e

source "$(dirname "$0")/lib/task-marker.sh"

MARKER_NAME="full-fetch-enabled"

emit_block_message() {
  local url="$1"
  {
    echo "❌ Refused: web_fetch mode \"full\" needs a stated reason."
    echo "   $url"
    echo "Use mode \"truncated\" (first 8,192 chars) or \"selective\" + searchPhrase; no marker needed."
    echo "\"full\" only when the whole document is the answer."
    emit_marker_instruction "$MARKER_NAME" "reading the full plugin source, structure matters"
  } >&2
}

main() {
  local payload mode url
  payload=$(cat)

  mode=$(printf '%s' "$payload" | jq -r '.tool_input.mode // empty')
  # Anything other than an explicit full read is already bounded.
  [ "$mode" = "full" ] || exit 0

  marker_permits "$MARKER_NAME" && exit 0

  url=$(printf '%s' "$payload" | jq -r '.tool_input.url // "(no url in payload)"')
  emit_block_message "$url"
  exit 2
}

main "$@"
