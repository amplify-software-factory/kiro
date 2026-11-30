#!/bin/bash
# guard-agent-loop-budget.sh — reserve a bounded sub-agent slot before invocation. Per session and
# explicit task marker it permits three sub-agent calls total and one semantic/model review. A slot
# is written before the tool runs, so a failed, refused or cancelled call still costs one. Usage:
# Kiro PreToolUse only; reads the hook JSON payload on stdin.

set -e

KIRO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MARKER_FILE="${AGENT_LOOP_MARKER_FILE:-$KIRO_DIR/task-loop-budget}"
# State lives OUTSIDE the workspace (same root as lib/file-state.sh), so no agent tool can list or
# grep it into context. Keyed by workspace name + a short hash of its path.
WORKSPACE_DIR="$(cd "$KIRO_DIR/.." && pwd)"
HOOK_STATE_ROOT="${KIRO_HOOK_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/kiro-hooks/$(basename "$WORKSPACE_DIR")-$(printf '%s' "$WORKSPACE_DIR" | shasum -a 256 2>/dev/null | cut -c1-8)}"
STATE_ROOT="${AGENT_LOOP_STATE_ROOT:-$HOOK_STATE_ROOT/.loop-budget}"
LOCK_ATTEMPTS=3
LOCK_STALE_SECONDS=30
MAX_SEMANTIC_REVIEWS=1
MAX_SUBAGENT_INVOCATIONS=3

emit_block() {
  local reason="$1"
  local task_id="$2"
  local attempt="$3"
  local total="$4"
  local reviews="$5"
  {
    echo "❌ Refused: $reason"
    echo ""
    echo "Bounded-loop budget: task=$task_id · attempt=$attempt/3 · sub-agents=$total/3 · reviews=$reviews/1."
    echo "Changing the agent, prompt or tool does not reset the counter. Stop and report the unmet"
    echo "criterion, attempts used and last exact error. Only a new user goal or explicit user"
    echo "instruction after that report permits a new task id."
  } >&2
}

read_count() {
  local file="$1"
  local value="0"
  [ -f "$file" ] && value=$(head -1 "$file" 2>/dev/null || true)
  case "$value" in
    '' | *[!0-9]*) echo 0 ;;
    *) echo "$value" ;;
  esac
}

write_count() {
  local file="$1"
  local value="$2"
  local temporary="${file}.$$"
  printf '%s\n' "$value" > "$temporary"
  mv "$temporary" "$file"
}

read_marker_value() {
  local key="$1"
  [ -f "$MARKER_FILE" ] || return 0
  awk -F= -v wanted="$key" '$1 == wanted { sub(/^[^=]*=/, ""); print; exit }' "$MARKER_FILE"
}

is_semantic_review() {
  local agent_name="$1"
  local description="$2"
  case "$agent_name" in
    semantic_reviewer | semantic-reviewer) return 0 ;;
  esac
  printf '%s' "$description" \
    | grep -qiE 'semantic[ _-]?review|behavio(u)?ral review|review (the )?(current|final|local) (diff|changes)'
}

get_directory_modified_at() {
  local directory="$1"
  stat -f '%m' "$directory" 2>/dev/null || stat -c '%Y' "$directory" 2>/dev/null || return 1
}

is_stale_lock() {
  local lock_dir="$1"
  local modified_at now
  modified_at=$(get_directory_modified_at "$lock_dir") || return 1
  now=$(date +%s)
  [ $((now - modified_at)) -gt "$LOCK_STALE_SECONDS" ]
}

acquire_lock() {
  local lock_dir="$1"
  local number=1
  while [ "$number" -le "$LOCK_ATTEMPTS" ]; do
    mkdir "$lock_dir" 2>/dev/null && return 0
    if is_stale_lock "$lock_dir"; then
      rmdir "$lock_dir" 2>/dev/null || true
      mkdir "$lock_dir" 2>/dev/null && return 0
    fi
    number=$((number + 1))
    sleep 0.05
  done
  return 1
}

main() {
  command -v jq > /dev/null 2>&1 || exit 0

  local payload tool_name session_id agent_name description task_id attempt state_key state_dir
  local lock_dir total reviews latest_attempt next_total
  payload=$(cat)
  printf '%s' "$payload" | jq -e . > /dev/null 2>&1 || exit 0

  tool_name=$(printf '%s' "$payload" | jq -r '.tool_name // empty')
  [ "$tool_name" = "invoke_sub_agent" ] || exit 0
  session_id=$(printf '%s' "$payload" | jq -r '.session_id // empty')
  agent_name=$(printf '%s' "$payload" | jq -r '.tool_input.name // empty')
  description=$(printf '%s' "$payload" | jq -r '[(.tool_input.explanation // ""), (.tool_input.prompt // "")] | join(" ")')
  [ -n "$session_id" ] && [ -n "$agent_name" ] || exit 0

  task_id=$(read_marker_value task)
  attempt=$(read_marker_value attempt)
  if [ -z "$task_id" ] && [ -z "$attempt" ]; then
    task_id="session-default"
    attempt=1
  elif ! printf '%s' "$task_id" | grep -qE '^[a-z0-9][a-z0-9._-]*$' \
    || ! printf '%s' "$attempt" | grep -qE '^[1-3]$'; then
    emit_block "the task-loop-budget marker is malformed" "${task_id:-missing}" "${attempt:-missing}" 0 0
    exit 2
  fi

  state_key=$(printf '%s' "$session_id:$task_id" | shasum -a 256 | awk '{print $1}')
  mkdir -p "$STATE_ROOT"
  state_dir="$STATE_ROOT/$state_key"
  lock_dir="$STATE_ROOT/$state_key.lock"
  if ! acquire_lock "$lock_dir"; then
    emit_block "the loop-budget counter is busy; refusing rather than overspending" "$task_id" "$attempt" "?" "?"
    exit 2
  fi
  trap "rmdir \"$lock_dir\" 2>/dev/null || true" EXIT
  mkdir -p "$state_dir"

  total=$(read_count "$state_dir/subagent-invocations")
  reviews=$(read_count "$state_dir/semantic-reviews")
  latest_attempt=$(read_count "$state_dir/latest-attempt")
  if [ "$latest_attempt" -gt 0 ] && [ "$attempt" -lt "$latest_attempt" ]; then
    emit_block "the task attempt cannot move backwards" "$task_id" "$attempt" "$total" "$reviews"
    exit 2
  fi
  if [ "$total" -ge "$MAX_SUBAGENT_INVOCATIONS" ]; then
    emit_block "the three-sub-agent ceiling is reached" "$task_id" "$attempt" "$total" "$reviews"
    exit 2
  fi

  next_total=$((total + 1))
  write_count "$state_dir/subagent-invocations" "$next_total"
  printf '%s\n' "$task_id" > "$state_dir/task"
  printf '%s\n' "$attempt" > "$state_dir/latest-attempt"

  if is_semantic_review "$agent_name" "$description"; then
    if [ "$reviews" -ge "$MAX_SEMANTIC_REVIEWS" ]; then
      emit_block "the one-review ceiling is reached" "$task_id" "$attempt" "$next_total" "$reviews"
      exit 2
    fi
    reviews=$((reviews + 1))
    write_count "$state_dir/semantic-reviews" "$reviews"
  fi
}

main "$@"
