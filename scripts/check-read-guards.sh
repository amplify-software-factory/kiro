#!/bin/bash
# check-read-guards.sh — exercises the two PreToolUse read guards against crafted hook payloads and
# checks each one's exit code, where 2 means refused and 0 means allowed. It exists because both
# guards fail open by design: if one breaks it stops saving tokens and nothing anywhere reports it,
# so the only way a regression surfaces is a test that asserts a refusal still happens. Needs jq and
# no Kiro session. Run from the workspace root:
# ./.kiro/scripts/check-read-guards.sh

set -e

GUARD_DIR="$(cd "$(dirname "$0")" && pwd)"
READ_GUARD="$GUARD_DIR/check-read-size.sh"
BASH_GUARD="$GUARD_DIR/check-bash-read.sh"
WORK_DIR="$(mktemp -d)"
BIG_FILE="$WORK_DIR/big.ts"
SMALL_FILE="$WORK_DIR/small.ts"
IMAGE_FILE="$WORK_DIR/shot.png"
FAILURES=0
CHECKS=0

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

build_fixtures() {
  # 900 lines and 12 lines, so the pass/fail sides of the default 400 threshold are unambiguous.
  awk 'BEGIN { for (i = 1; i <= 900; i++) print "const line" i " = " i }' > "$BIG_FILE"
  awk 'BEGIN { for (i = 1; i <= 12; i++) print "const line" i " = " i }' > "$SMALL_FILE"
  printf 'not really a png' > "$IMAGE_FILE"
}

# expect_code <wanted> <guard> <payload> <label>
expect_code() {
  local wanted="$1"
  local guard="$2"
  local payload="$3"
  local label="$4"
  local actual=0

  CHECKS=$((CHECKS + 1))
  printf '%s' "$payload" | "$guard" > /dev/null 2>&1 || actual=$?

  if [ "$actual" = "$wanted" ]; then
    printf '   ✅ %s\n' "$label"
  else
    printf '   ❌ %s — wanted exit %s, got %s\n' "$label" "$wanted" "$actual"
    FAILURES=$((FAILURES + 1))
  fi
}

read_payload() {
  local path="$1"
  local offset="$2"
  local limit="$3"
  printf '{"cwd":"%s","tool_name":"read_file","tool_input":{"path":"%s","offset":%s,"limit":%s}}' \
    "$WORK_DIR" "$path" "$offset" "$limit"
}

bash_payload() {
  local command="$1"
  printf '{"cwd":"%s","tool_name":"execute_bash","tool_input":{"command":"%s","cwd":null}}' \
    "$WORK_DIR" "$command"
}

check_read_guard() {
  echo "🔀 read_file guard"
  expect_code 2 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "whole read of a 900-line file is refused"
  expect_code 0 "$READ_GUARD" "$(read_payload "$SMALL_FILE" null null)" "whole read of a 12-line file passes"
  expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" 100 null)" "offset makes a large read targeted"
  expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" null 40)" "limit makes a large read targeted"
  expect_code 0 "$READ_GUARD" "$(read_payload "$WORK_DIR/absent.ts" null null)" "a missing file is read_file's error to raise"
  expect_code 0 "$READ_GUARD" "$(read_payload "$IMAGE_FILE" null null)" "an image's line count is meaningless"
  expect_code 0 "$READ_GUARD" '{"cwd":"/tmp","tool_name":"read_file","tool_input":{}}' "an empty payload passes"
  echo
}

check_bash_guard() {
  echo "🔀 execute_bash guard"
  expect_code 2 "$BASH_GUARD" "$(bash_payload "cat $BIG_FILE")" "cat on a large file is refused"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "cat $SMALL_FILE")" "cat on a small file passes"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "cat $BIG_FILE | grep line5")" "a pipe is a filter, not a read"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "cat $BIG_FILE > $WORK_DIR/out")" "a redirection never enters context"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "head -50 $BIG_FILE")" "head -50 is targeted"
  expect_code 2 "$BASH_GUARD" "$(bash_payload "head -n 900 $BIG_FILE")" "head -n 900 is a whole read in disguise"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "head $BIG_FILE")" "bare head reads ten lines"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "tail -5 $BIG_FILE")" "tail -5 is targeted"
  expect_code 2 "$BASH_GUARD" "$(bash_payload "less $BIG_FILE")" "less on a large file is refused"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "git status")" "a non-read command passes"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "grep -rn thing $BIG_FILE")" "grep is already targeted"
  expect_code 0 "$BASH_GUARD" "$(bash_payload "cat $BIG_FILE && git status")" "a chain is orchestration"
  echo
}

check_threshold_env() {
  echo "🔀 SHUNT_MIN_LINES"
  SHUNT_MIN_LINES=2000 expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "a raised threshold allows the same read"
  SHUNT_MIN_LINES=10 expect_code 2 "$READ_GUARD" "$(read_payload "$SMALL_FILE" null null)" "a lowered threshold refuses a small file"
  SHUNT_MIN_LINES=nonsense expect_code 2 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "a malformed threshold falls back to the default"
  echo
}

# The override file is the lever that works mid-task, so it needs the most coverage: it has to win
# over the variable, survive junk, and leave no trace when removed.
check_threshold_file() {
  echo "🔀 .kiro/read-guard-threshold"
  local threshold_file="$GUARD_DIR/../read-guard-threshold"
  local backup=""
  if [ -f "$threshold_file" ]; then
    backup="$WORK_DIR/threshold.backup"
    cp -p "$threshold_file" "$backup"
  fi

  echo 2000 > "$threshold_file"
  expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "the file raises the threshold"

  echo 10 > "$threshold_file"
  expect_code 2 "$READ_GUARD" "$(read_payload "$SMALL_FILE" null null)" "the file lowers the threshold"

  echo 2000 > "$threshold_file"
  SHUNT_MIN_LINES=10 expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "the file outranks SHUNT_MIN_LINES"

  printf 'nonsense\n' > "$threshold_file"
  expect_code 2 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "junk in the file falls back to the default"

  printf '  2000  # raised for the backend refactor\n' > "$threshold_file"
  expect_code 0 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "a value with whitespace and a trailing note still parses"

  rm -f "$threshold_file"
  expect_code 2 "$READ_GUARD" "$(read_payload "$BIG_FILE" null null)" "removing the file restores the default"

  [ -n "$backup" ] && cp -p "$backup" "$threshold_file"
  echo
}

# The verification gate, which refuses lint/typecheck/test unless the turn's prompt has #check. Same
# fail-open design as the read guards, so the same argument applies: only a test asserting that a
# refusal still happens will notice when it stops working.
check_verification_guard() {
  echo "🔀 verification-command guard"
  local guard="$GUARD_DIR/check-verification-commands.sh"
  local prompt_hook="$GUARD_DIR/guard-turn-budget.sh"
  export TURN_BUDGET_STATE_ROOT="$WORK_DIR/turn-state"
  printf '{"prompt":"fix the bug"}' | "$prompt_hook" prompt > /dev/null

  expect_code 2 "$guard" "$(bash_payload 'pnpm run lint')" "pnpm run lint is refused"
  expect_code 2 "$guard" "$(bash_payload 'pnpm run typecheck')" "pnpm run typecheck is refused"
  expect_code 2 "$guard" "$(bash_payload 'pnpm run test')" "pnpm run test is refused"
  expect_code 2 "$guard" "$(bash_payload 'npm run typecheck 2>&1 | tail -60')" "a piped check is still a check"
  expect_code 2 "$guard" "$(bash_payload 'cd backend && pnpm run test')" "a chained check is still a check"
  expect_code 2 "$guard" "$(bash_payload 'npx biome check .')" "npx biome check is refused"
  expect_code 2 "$guard" "$(bash_payload 'tsc -p . --noEmit')" "a bare tsc --noEmit is refused"
  expect_code 2 "$guard" "$(bash_payload 'astro check')" "astro check is refused"
  expect_code 2 "$guard" "$(bash_payload 'pnpm run synth:check')" "synth:check is refused"

  expect_code 0 "$guard" "$(bash_payload 'git status')" "an unrelated command passes"
  expect_code 0 "$guard" "$(bash_payload 'grep -rn test src/')" "grep for the word test is not a check"
  expect_code 0 "$guard" "$(bash_payload 'cat package.json')" "reading a manifest is not a check"
  expect_code 0 "$guard" "$(bash_payload './.kiro/scripts/check-read-guards.sh')" "the guard test is exempt"
  expect_code 0 "$guard" "$(bash_payload 'pnpm run design:check')" "a cheap unrelated script passes"

  printf '{"prompt":"run the tests #check"}' | "$prompt_hook" prompt > /dev/null
  expect_code 0 "$guard" "$(bash_payload 'pnpm run lint')" "#check in the prompt permits a check"

  printf '{"prompt":"next step"}' | "$prompt_hook" prompt > /dev/null
  expect_code 2 "$guard" "$(bash_payload 'pnpm run lint')" "the next prompt without #check re-arms the gate"

  printf '{"prompt":"see #checklist"}' | "$prompt_hook" prompt > /dev/null
  expect_code 2 "$guard" "$(bash_payload 'pnpm run lint')" "#checklist is not the keyword"

  unset TURN_BUDGET_STATE_ROOT
  echo
}

web_payload() {
  local mode="$1"
  printf '{"cwd":"%s","tool_name":"web_fetch","tool_input":{"url":"https://example.com/page","mode":%s}}' \
    "$WORK_DIR" "$mode"
}

# The web-fetch gate, which refuses only `mode: "full"`. Every bounded mode passes, because the risk
# being guarded is an unknown page size rather than fetching as such.
check_web_fetch_guard() {
  echo "🔀 web-fetch mode guard"
  local guard="$GUARD_DIR/check-web-fetch-mode.sh"
  local marker="$GUARD_DIR/../full-fetch-enabled"
  local backup=""
  if [ -f "$marker" ]; then
    backup="$WORK_DIR/full-fetch.backup"
    cp -p "$marker" "$backup"
    rm -f "$marker"
  fi

  expect_code 2 "$guard" "$(web_payload '"full"')" "mode full is refused"
  expect_code 0 "$guard" "$(web_payload '"truncated"')" "mode truncated passes"
  expect_code 0 "$guard" "$(web_payload '"selective"')" "mode selective passes"
  expect_code 0 "$guard" "$(web_payload 'null')" "an absent mode defaults to truncated, so it passes"
  expect_code 0 "$guard" '{"tool_name":"web_fetch","tool_input":{}}' "an empty payload passes"
  expect_code 0 "$guard" '{"tool_name":"web_fetch","tool_input":{"mode":"FULL"}}' "only the exact documented value is gated"

  printf 'reading the plugin source end to end\n' > "$marker"
  expect_code 0 "$guard" "$(web_payload '"full"')" "a marker with a reason permits mode full"

  : > "$marker"
  expect_code 2 "$guard" "$(web_payload '"full"')" "an empty marker states no reason"

  printf 'stale\n' > "$marker"
  touch -t "$(date -v-1H '+%Y%m%d%H%M' 2>/dev/null || date -d '1 hour ago' '+%Y%m%d%H%M')" "$marker"
  expect_code 2 "$guard" "$(web_payload '"full"')" "a stale marker has expired"

  rm -f "$marker"
  expect_code 2 "$guard" "$(web_payload '"full"')" "removing the marker re-arms the gate"

  [ -n "$backup" ] && cp -p "$backup" "$marker"
  echo
}

main() {
  if ! command -v jq > /dev/null 2>&1 ; then
    echo "❌ jq is required — brew install jq"
    exit 1
  fi

  build_fixtures
  check_read_guard
  check_bash_guard
  check_threshold_env
  check_threshold_file
  check_verification_guard
  check_web_fetch_guard

  if [ "$FAILURES" -eq 0 ]; then
    echo "✅ $CHECKS checks passed"
    exit 0
  fi

  echo "❌ $FAILURES of $CHECKS checks failed"
  exit 1
}

main "$@"
