#!/bin/bash
# record-file-state.sh — a PostToolUse recorder that stores this session's view of a file after
# every read and after every write, so check-stale-write.sh can tell whether the bytes moved under
# it before the next write lands. Half of a pair: this half is the only reason the other half can
# decide anything, and it is deliberately dumb — it records, it never judges.
#
# It records after a *partial* read too. A file changed anywhere is evidence that somebody else is
# working in it, which is the question the guard answers; the offset an agent happened to read is
# not the boundary of the risk.
#
# Every failure path exits 0. A recorder that blocked a write would be a worse bug than the
# collision it exists to catch. Registered by .kiro/hooks/record-file-state.json, not run by hand.
set -e
source "$(dirname "$0")/lib/file-state.sh"

main() {
  local payload raw_path call_cwd session path hash record
  payload=$(cat)
  # Three shapes tried, because this runs on PostToolUse and only the PreToolUse payload has been
  # observed first-hand. A wrong field name here is invisible — nothing records, so nothing ever
  # compares, and the guard reports clean forever. If ~/.cache/kiro-hooks/*/.file-state/ stays empty across a
  # session of edits, this line is why.
  raw_path=$(printf '%s' "$payload" | jq -r '.tool_input.path // .toolInput.path // .path // empty')
  [ -z "$raw_path" ] && exit 0
  call_cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty')
  session=$(session_key "$(printf '%s' "$payload" | jq -r '.session_id // .sessionId // empty')")
  path=$(resolve_path "$raw_path" "${call_cwd:-$PWD}")
  # A directory read, or a write whose file does not exist yet, has no state worth holding.
  [ ! -f "$path" ] && exit 0
  hash=$(content_hash "$path")
  [ -z "$hash" ] && exit 0
  record=$(state_path_for "$path" "$session") || exit 0
  mkdir -p "$(dirname "$record")" 2>/dev/null || exit 0
  printf '%s\n' "$hash" > "$record" 2>/dev/null || exit 0
  sweep_stale_sessions || true
  exit 0
}
main "$@"
