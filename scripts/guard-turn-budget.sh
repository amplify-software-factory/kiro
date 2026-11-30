#!/bin/bash
# Usage: guard-turn-budget.sh prompt|tool   (hook payload JSON on stdin; registered by
# .kiro/hooks/count-session-turns.json and guard-turn-tool-budget.json, not run by hand)
#   prompt  UserPromptSubmit: counts the session's turns, resets the turn's tool count, records this
#           turn's keywords (#long lifts the tool ceiling, #check permits verification runs, read by
#           check-verification-commands.sh; #four-pass grants both), and prints a one-line new-session nudge (stdout enters
#           context) at turn SESSION_NUDGE_TURN and every SESSION_NUDGE_EVERY turns after.
#   tool    PreToolUse: counts the turn's tool calls; past TURN_TOOL_CEILING refuses (exit 2) unless
#           the turn's prompt had #long or .kiro/long-turn-enabled holds a fresh reason.
# Fails open: missing jq, bad JSON or a state error lets the call through.

set -e

source "$(dirname "$0")/lib/task-marker.sh"
source "$(dirname "$0")/lib/turn-state.sh"

TURN_TOOL_CEILING=200
SESSION_NUDGE_TURN=40
SESSION_NUDGE_EVERY=10
MARKER_NAME="long-turn-enabled"
LONG_KEYWORD="#long"
CHECK_KEYWORD="#check"
FOUR_PASS_KEYWORD="#four-pass"

read_count() {
  local value
  value=$(cat "$1" 2>/dev/null || echo 0)
  case "$value" in
    '' | *[!0-9]*) echo 0 ;;
    *) echo "$value" ;;
  esac
}

set_flag() {
  local state_dir="$1" flag="$2" payload="$3" keyword="$4"
  if prompt_has_keyword "$payload" "$keyword"; then
    touch "$state_dir/$flag"
  else
    rm -f "$state_dir/$flag"
  fi
}

on_prompt() {
  local state_dir="$1" payload="$2"
  local turns
  turns=$(( $(read_count "$state_dir/turns") + 1 ))
  echo "$turns" > "$state_dir/turns"
  echo 0 > "$state_dir/tools"
  set_flag "$state_dir" long-turn "$payload" "$LONG_KEYWORD"
  set_flag "$state_dir" check-turn "$payload" "$CHECK_KEYWORD"
  # #four-pass grants both for this turn: the flow needs checks and a long turn. The keyword is
  # the user's own, in the prompt, so no agent can grant it to itself.
  if prompt_has_keyword "$payload" "$FOUR_PASS_KEYWORD"; then
    touch "$state_dir/long-turn" "$state_dir/check-turn"
  fi

  if [ "$turns" -ge "$SESSION_NUDGE_TURN" ] && [ $(( (turns - SESSION_NUDGE_TURN) % SESSION_NUDGE_EVERY )) -eq 0 ]; then
    echo "⚠️ Session turn $turns: every request re-sends this history. If this prompt starts a new task, tell the user in one line to open a new session for it."
  fi
}

on_tool() {
  local state_dir="$1"
  local tools
  tools=$(( $(read_count "$state_dir/tools") + 1 ))
  echo "$tools" > "$state_dir/tools"

  [ "$tools" -le "$TURN_TOOL_CEILING" ] && return 0
  [ -f "$state_dir/long-turn" ] && return 0
  marker_permits "$MARKER_NAME" && return 0

  {
    echo "❌ Refused: tool call $tools in this turn (ceiling $TURN_TOOL_CEILING)."
    echo "Stop and reply now: done, next, blocked; ask whether to continue (the user can resend with #long)."
    echo "Only if the user explicitly asked for a long unattended run:"
    emit_marker_instruction "$MARKER_NAME" "user asked for the full migration in one run"
  } >&2
  return 2
}

main() {
  local mode="$1"
  command -v jq > /dev/null 2>&1 || exit 0

  local payload state_dir
  payload=$(cat)
  printf '%s' "$payload" | jq -e . > /dev/null 2>&1 || exit 0
  state_dir=$(turn_state_dir "$payload") || exit 0

  case "$mode" in
    prompt) on_prompt "$state_dir" "$payload" ;;
    tool) on_tool "$state_dir" || exit $? ;;
    *) exit 0 ;;
  esac
}

main "$@"
