#!/bin/bash
# check-agent-loop-budget-guard.sh — exercise the bounded-loop PreToolUse guard with isolated state.
# Verifies reservation, cross-agent counting, task/attempt boundaries, stale-lock recovery and
# fail-open payload handling. Run from the workspace root: ./.kiro/scripts/check-agent-loop-budget-guard.sh

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GUARD="$SCRIPT_DIR/guard-agent-loop-budget.sh"
WORK_DIR="$(mktemp -d)"
MARKER="$WORK_DIR/task-loop-budget"
STATE_ROOT="$WORK_DIR/state"
CHECKS=0
FAILURES=0

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

payload() {
  local session_id="$1"
  local agent_name="$2"
  local prompt="${3:-ordinary delegated work}"
  jq -nc \
    --arg session_id "$session_id" \
    --arg agent_name "$agent_name" \
    --arg prompt "$prompt" \
    '{session_id:$session_id,tool_name:"invoke_sub_agent",tool_input:{name:$agent_name,prompt:$prompt}}'
}

run_guard() {
  local input="$1"
  local actual=0
  printf '%s' "$input" \
    | AGENT_LOOP_MARKER_FILE="$MARKER" AGENT_LOOP_STATE_ROOT="$STATE_ROOT" "$GUARD" \
      > /dev/null 2>&1 || actual=$?
  echo "$actual"
}

expect_code() {
  local wanted="$1"
  local input="$2"
  local label="$3"
  local actual
  CHECKS=$((CHECKS + 1))
  actual=$(run_guard "$input")
  if [ "$actual" = "$wanted" ]; then
    printf '   ✅ %s\n' "$label"
  else
    printf '   ❌ %s — wanted exit %s, got %s\n' "$label" "$wanted" "$actual"
    FAILURES=$((FAILURES + 1))
  fi
}

write_marker() {
  local task_id="$1"
  local attempt="$2"
  printf 'task=%s\nattempt=%s\n' "$task_id" "$attempt" > "$MARKER"
}

reset_state() {
  rm -rf "$STATE_ROOT"
  mkdir -p "$STATE_ROOT"
}

check_review_and_total_limits() {
  echo "🔀 review and total ceilings"
  reset_state
  write_marker live-tour 1
  expect_code 0 "$(payload s1 semantic_reviewer 'Review the current diff')" "the first semantic review passes"
  expect_code 2 "$(payload s1 semantic_reviewer 'Review the review')" "the second semantic review is refused"
  expect_code 0 "$(payload s1 general-task-execution)" "a third total sub-agent slot still passes"
  expect_code 2 "$(payload s1 context-gatherer)" "the fourth total sub-agent call is refused"
  echo
}

check_changed_agent_review() {
  echo "🔀 review intent across agent names"
  reset_state
  write_marker review-task 1
  expect_code 0 "$(payload s2 general-task-execution 'Perform a semantic review of the final changes')" "review intent through another agent consumes the review"
  expect_code 2 "$(payload s2 semantic_reviewer 'Review the current diff')" "changing agent name does not reset the review"
  echo
}

check_task_and_session_boundaries() {
  echo "🔀 task and session boundaries"
  reset_state
  write_marker first-task 1
  expect_code 0 "$(payload s3 semantic_reviewer 'Semantic review')" "first task review passes"
  write_marker second-task 1
  expect_code 0 "$(payload s3 semantic_reviewer 'Semantic review')" "a new explicit task id gets its own budget"
  rm -f "$MARKER"
  expect_code 0 "$(payload s4 semantic_reviewer 'Semantic review')" "marker-free session fallback passes once"
  expect_code 2 "$(payload s4 semantic_reviewer 'Semantic review')" "marker-free session fallback still enforces one review"
  expect_code 0 "$(payload s5 semantic_reviewer 'Semantic review')" "a separate session has separate fallback state"
  echo
}

check_marker_and_lock() {
  echo "🔀 marker and atomic lock"
  reset_state
  write_marker live-tour 3
  expect_code 0 "$(payload s6 general-task-execution)" "attempt three is valid"
  write_marker live-tour 2
  expect_code 2 "$(payload s6 general-task-execution)" "an attempt cannot move backwards"
  write_marker live-tour 4
  expect_code 2 "$(payload s6 general-task-execution)" "attempt four is refused"
  printf 'task=Not Valid\nattempt=1\n' > "$MARKER"
  expect_code 2 "$(payload s7 general-task-execution)" "a malformed explicit marker is refused"

  reset_state
  write_marker locked-task 1
  local key lock_dir
  key=$(printf '%s' 's8:locked-task' | shasum -a 256 | awk '{print $1}')
  lock_dir="$STATE_ROOT/$key.lock"
  mkdir -p "$lock_dir"
  expect_code 2 "$(payload s8 general-task-execution)" "fresh lock contention refuses rather than overspending"
  touch -t "$(date -v-1M '+%Y%m%d%H%M' 2>/dev/null || date -d '1 minute ago' '+%Y%m%d%H%M')" "$lock_dir"
  expect_code 0 "$(payload s8 general-task-execution)" "a stale lock from a dead guard is recovered"
  echo
}

check_fail_open_payloads() {
  echo "🔀 irrelevant and malformed payloads"
  reset_state
  expect_code 0 '{not-json' "malformed hook JSON fails open"
  expect_code 0 '{"session_id":"s9","tool_name":"read_file","tool_input":{}}' "an unrelated tool passes"
  expect_code 0 '{"tool_name":"invoke_sub_agent","tool_input":{"name":"semantic_reviewer"}}' "missing session identity fails open"
  echo
}

main() {
  if ! command -v jq > /dev/null 2>&1; then
    echo "❌ jq is required — brew install jq"
    exit 1
  fi

  check_review_and_total_limits
  check_changed_agent_review
  check_task_and_session_boundaries
  check_marker_and_lock
  check_fail_open_payloads

  if [ "$FAILURES" -eq 0 ]; then
    echo "✅ $CHECKS checks passed"
    exit 0
  fi
  echo "❌ $FAILURES of $CHECKS checks failed"
  exit 1
}

main "$@"
