#!/bin/bash
# Usage: ./.kiro/scripts/check-turn-budget-guard.sh
# Regression test for guard-turn-budget.sh. The guard fails open, so a break shows only here.

set -e

GUARD="$(cd "$(dirname "$0")" && pwd)/guard-turn-budget.sh"
KIRO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MARKER="$KIRO_DIR/long-turn-enabled"
STATE_DIR=$(mktemp -d)
export TURN_BUDGET_STATE_ROOT="$STATE_DIR"
PAYLOAD='{"session_id":"s1","tool_name":"read_file","tool_input":{}}'
FAILURES=0
CEIL=$(grep -m1 '^TURN_TOOL_CEILING=' "$GUARD" | cut -d= -f2)
VERIFY="$(cd "$(dirname "$0")" && pwd)/check-verification-commands.sh"

cleanup() {
  rm -rf "$STATE_DIR"
  [ -n "$MARKER_CREATED" ] && rm -f "$MARKER"
  return 0
}
trap cleanup EXIT

expect() {
  local want="$1" got="$2" label="$3"
  if [ "$want" = "$got" ]; then
    echo "✅ $label"
  else
    echo "❌ $label (want $want, got $got)"
    FAILURES=$((FAILURES + 1))
  fi
}

run() {
  local mode="$1" payload="$2"
  printf '%s' "$payload" | "$GUARD" "$mode" > /dev/null 2>&1 && echo 0 || echo $?
}

[ -e "$MARKER" ] && { echo "⚠️ $MARKER exists; remove it before testing"; exit 1; }

run prompt "$PAYLOAD" > /dev/null
for _ in $(seq 1 $((CEIL - 1))); do run tool "$PAYLOAD" > /dev/null; done
expect 0 "$(run tool "$PAYLOAD")" "the last call under the ceiling passes"
expect 2 "$(run tool "$PAYLOAD")" "the next call is refused"
expect 0 "$(run tool '{"session_id":"s2"}')" "another session has its own count"
run prompt "$PAYLOAD" > /dev/null
expect 0 "$(run tool "$PAYLOAD")" "a new prompt resets the turn"
expect 0 "$(run tool '{not json')" "malformed JSON fails open"

for _ in $(seq 1 $((CEIL + 1))); do run tool "$PAYLOAD" > /dev/null; done
echo "test: user asked for a long run" > "$MARKER"
MARKER_CREATED=1
expect 0 "$(run tool "$PAYLOAD")" "a fresh marker lifts the ceiling"
rm -f "$MARKER"
MARKER_CREATED=

run prompt '{"session_id":"s3","prompt":"migrate every model #long please"}' > /dev/null
for _ in $(seq 1 $CEIL); do run tool '{"session_id":"s3"}' > /dev/null; done
expect 0 "$(run tool '{"session_id":"s3"}')" "#long in the prompt lifts the ceiling"
run prompt '{"session_id":"s3","prompt":"next step"}' > /dev/null
for _ in $(seq 1 $CEIL); do run tool '{"session_id":"s3"}' > /dev/null; done
expect 2 "$(run tool '{"session_id":"s3"}')" "the next prompt without #long restores it"
run prompt '{"session_id":"s4","prompt":"see #longer notes"}' > /dev/null
for _ in $(seq 1 $CEIL); do run tool '{"session_id":"s4"}' > /dev/null; done
expect 2 "$(run tool '{"session_id":"s4"}')" "#longer is not the keyword"

run prompt '{"session_id":"s5","prompt":"#four-pass: add a thing"}' > /dev/null
for _ in $(seq 1 $CEIL); do run tool '{"session_id":"s5"}' > /dev/null; done
expect 0 "$(run tool '{"session_id":"s5"}')" "#four-pass lifts the ceiling"
LINT='"tool_name":"execute_bash","tool_input":{"command":"pnpm run lint"}'
expect 0 "$(printf '{"session_id":"s5",%s}' "$LINT" | "$VERIFY" > /dev/null 2>&1 && echo 0 || echo $?)" "#four-pass permits a verification run"
run prompt '{"session_id":"s5","prompt":"next"}' > /dev/null
expect 2 "$(printf '{"session_id":"s5",%s}' "$LINT" | "$VERIFY" > /dev/null 2>&1 && echo 0 || echo $?)" "the next prompt without it restores the checks gate"
run prompt '{"session_id":"s6","prompt":"the #four-passes doc"}' > /dev/null
expect 2 "$(printf '{"session_id":"s6",%s}' "$LINT" | "$VERIFY" > /dev/null 2>&1 && echo 0 || echo $?)" "#four-passes is not the keyword"

for _ in $(seq 3 39); do run prompt "$PAYLOAD" > /dev/null; done
expect 1 "$(printf '%s' "$PAYLOAD" | "$GUARD" prompt | grep -c 'Session turn 40')" "turn 40 prints the nudge"
expect 0 "$(printf '%s' "$PAYLOAD" | "$GUARD" prompt | grep -c 'Session turn' || true)" "turn 41 is silent"

[ "$FAILURES" -eq 0 ] && echo "✅ all passed" || { echo "❌ $FAILURES failed"; exit 1; }
