#!/bin/bash
# check-read-size.sh — a PreToolUse guard that refuses a whole-file read_file on a file above the
# line threshold, so a large file is summarised in a sub-agent's context instead of parked in this
# session's. Targeted reads pass, because an agent that already knows the offset it wants is not
# the problem this solves. Reads the hook payload as JSON on stdin and signals a refusal with exit
# code 2, the only blocking mechanism Kiro offers; every other exit code lets the read through, so
# a broken guard costs tokens rather than breaking the session. Registered by
# .kiro/hooks/shunt-large-read.json, not run by hand.

set -e

source "$(dirname "$0")/lib/read-guard.sh"

MIN_LINES=$(resolve_min_lines)

main() {
  local payload
  payload=$(cat)

  local raw_path offset limit call_cwd path lines
  raw_path=$(printf '%s' "$payload" | jq -r '.tool_input.path // empty')
  offset=$(printf '%s' "$payload" | jq -r '.tool_input.offset // empty')
  limit=$(printf '%s' "$payload" | jq -r '.tool_input.limit // empty')
  call_cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty')

  # A targeted read is already the cheap path — the agent named the range it needs.
  [ -n "$offset" ] && exit 0
  [ -n "$limit" ] && exit 0

  [ -z "$raw_path" ] && exit 0

  path=$(resolve_path "$raw_path" "${call_cwd:-$PWD}")

  # Let read_file own the not-found error; a guard should not invent one.
  [ ! -f "$path" ] && exit 0

  is_unmeasurable_file "$path" && exit 0

  lines=$(count_lines "$path")
  case "$lines" in '' | *[!0-9]*) exit 0 ;; esac

  [ "$lines" -le "$MIN_LINES" ] && exit 0

  emit_block_message "$path" "$lines" "$MIN_LINES"
  exit 2
}

main "$@"
