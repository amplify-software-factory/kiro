#!/bin/bash
# turn-state.sh — per-session state shared by the UserPromptSubmit hook and the PreToolUse guards.
# Sourced, never executed. The prompt hook writes flag files here; guards read them.
#   turn_state_dir <payload>            prints the session's state dir (created), or fails
#   prompt_has_keyword <payload> <kw>   true when the raw payload contains kw as a whole word
# The raw payload is searched, not a named field: the prompt's field name is not documented.

TURN_STATE_WORKSPACE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
TURN_STATE_ROOT="${TURN_BUDGET_STATE_ROOT:-${KIRO_HOOK_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/kiro-hooks/$(basename "$TURN_STATE_WORKSPACE")-$(printf '%s' "$TURN_STATE_WORKSPACE" | shasum -a 256 2>/dev/null | cut -c1-8)}/.turn-budget}"

turn_state_dir() {
  local session_id dir
  session_id=$(printf '%s' "$1" | jq -r '.session_id // .sessionId // "no-session"' 2>/dev/null) || return 1
  dir="$TURN_STATE_ROOT/$(printf '%s' "$session_id" | shasum -a 256 | cut -c1-16)"
  mkdir -p "$dir" 2>/dev/null || return 1
  echo "$dir"
}

prompt_has_keyword() {
  printf '%s' "$1" | grep -qE "(^|[^[:alnum:]_])$2([^[:alnum:]_-]|$)"
}
