#!/bin/bash
# check-verification-commands.sh — PreToolUse guard: refuses lint, typecheck, test and other
# verification runs unless the user's prompt for this turn contains #check (flag written by
# guard-turn-budget.sh prompt, read via lib/turn-state.sh). lefthook runs them at commit/push anyway.
# Exit 2 refuses; any other outcome lets the command run (fails open).
# Registered by .kiro/hooks/guard-verification-commands.json, not run by hand.

set -e

source "$(dirname "$0")/lib/turn-state.sh"

# A package script whose whole job is verification. Enumerated rather than matched loosely, because
# `check` as a fragment catches cheap things like `design:check` that nobody is waiting on.
VERIFICATION_SCRIPTS='lint|lint:fix|typecheck|type-check|test|test:unit|test:watch|synth:check'
PACKAGE_RUNNERS='pnpm|npm|yarn|bun'

# Guards and reference checks that read Markdown or shell and finish in under a second. The steering
# rule carves these out by name, so the gate does too.
EXEMPT_SCRIPTS='check-read-guards\.sh|check-verification-commands\.sh'

is_verification_command() {
  local command="$1"

  # Anything naming an exempt script is allowed outright, even chained with something else — those
  # scripts are the two the rule already exempts and neither compiles anything.
  printf '%s' "$command" | grep -qE "$EXEMPT_SCRIPTS" && return 1

  printf '%s' "$command" \
    | grep -qE "(^|[^[:alnum:]-])($PACKAGE_RUNNERS)[[:space:]]+(run[[:space:]]+)?($VERIFICATION_SCRIPTS)([[:space:]]|$)" \
    && return 0
  printf '%s' "$command" \
    | grep -qE "(^|[^[:alnum:]-])(npx|pnpm[[:space:]]+exec|yarn[[:space:]]+exec)[[:space:]]+(biome|vitest|jest|tsc)([[:space:]]|$)" \
    && return 0
  printf '%s' "$command" | grep -qE '(^|[^[:alnum:]-])tsc([[:space:]].*)?[[:space:]]--noEmit' && return 0
  printf '%s' "$command" | grep -qE '(^|[^[:alnum:]-])astro[[:space:]]+check([[:space:]]|$)' && return 0
  printf '%s' "$command" | grep -qE '(^|[^[:alnum:]-])biome[[:space:]]+(check|lint|ci)([[:space:]]|$)' && return 0
  printf '%s' "$command" | grep -qE '(^|[^[:alnum:]-])vitest([[:space:]]|$)' && return 0

  return 1
}

emit_block_message() {
  local command="$1"
  {
    echo "❌ Refused: verification run without #check."
    echo "   $command"
    echo "Checks run only in a turn whose user prompt contains #check; lefthook runs them at commit/push."
    echo "If a check is needed (e.g. to locate a bug), stop and ask the user to resend with #check."
  } >&2
}

main() {
  local payload command
  payload=$(cat)
  command=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')

  [ -z "$command" ] && exit 0
  is_verification_command "$command" || exit 0
  local state_dir
  state_dir=$(turn_state_dir "$payload") || exit 0
  [ -f "$state_dir/check-turn" ] && exit 0

  emit_block_message "$command"
  exit 2
}

main "$@"
