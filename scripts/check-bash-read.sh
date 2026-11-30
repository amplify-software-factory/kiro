#!/bin/bash
# check-bash-read.sh — the same refusal as check-read-size.sh, for the route around it: cat, head,
# tail, less and more through execute_bash, which the read_file guard never sees. What it weighs is
# how many lines the command actually pulls into context, not how long the file is — `head -50` on
# a 4,000-line file is a targeted read and passes, while `cat` on the same file does not. A pipe or
# a redirection passes too, because `cat file | grep` is a filter and `cat file > out` never enters
# context at all. Reads the hook payload as JSON on stdin, refuses with exit code 2, and lets the
# command through on any other code, so a broken guard costs tokens rather than breaking the
# session. Registered by .kiro/hooks/shunt-large-read.json, not run by hand.

set -e

source "$(dirname "$0")/lib/read-guard.sh"

MIN_LINES=$(resolve_min_lines)
WHOLE_FILE_COMMANDS='cat|less|more'
HEAD_TAIL_DEFAULT_LINES=10

# The first argument that is neither a flag nor a flag's value, or nothing when there is none.
# `-n` and `-c` take a separate value, so a bare number after either is a count and not the path —
# without that step `head -n 900 file` reads 900 as its target and the guard silently passes.
extract_target() {
  local arguments="$1"
  local argument
  local expecting_value=""

  for argument in $arguments ; do
    if [ -n "$expecting_value" ]; then
      expecting_value=""
      continue
    fi
    case "$argument" in
      -n | -c) expecting_value="yes" ;;
      -*) continue ;;
      *)
        printf '%s' "$argument" | tr -d "\"'"
        return 0
        ;;
    esac
  done
  return 1
}

# How many lines `head`/`tail` will emit: the -n value, the -N shorthand, or the default 10. A -c
# byte count reads no whole lines worth guarding, so it reports the default.
extract_line_flag() {
  local arguments="$1"
  local flag_value

  flag_value=$(printf '%s' "$arguments" | grep -oE '(^| )-n[[:space:]]*[0-9]+' | grep -oE '[0-9]+' | head -1)
  [ -n "$flag_value" ] && { printf '%s' "$flag_value"; return 0; }

  flag_value=$(printf '%s' "$arguments" | grep -oE '(^| )-[0-9]+' | grep -oE '[0-9]+' | head -1)
  [ -n "$flag_value" ] && { printf '%s' "$flag_value"; return 0; }

  printf '%s' "$HEAD_TAIL_DEFAULT_LINES"
}

main() {
  local payload
  payload=$(cat)

  local command call_cwd tool_cwd
  command=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty')
  [ -z "$command" ] && exit 0

  # A pipe is a filter and a redirection is a write; neither loads the file into context.
  printf '%s' "$command" | grep -qE '\||>' && exit 0

  # Several commands chained is orchestration, not a read. Let it run.
  printf '%s' "$command" | grep -qE '&&|;' && exit 0

  local command_name arguments
  command_name=$(printf '%s' "$command" | grep -oE "^[[:space:]]*($WHOLE_FILE_COMMANDS|head|tail)[[:space:]]" | tr -d ' ') || exit 0
  [ -z "$command_name" ] && exit 0
  arguments=$(printf '%s' "$command" | sed -E "s/^[[:space:]]*$command_name[[:space:]]+//")

  local raw_path path file_lines read_lines
  raw_path=$(extract_target "$arguments") || exit 0
  [ -z "$raw_path" ] && exit 0

  tool_cwd=$(printf '%s' "$payload" | jq -r '.tool_input.cwd // empty')
  call_cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty')
  path=$(resolve_path "$raw_path" "${tool_cwd:-${call_cwd:-$PWD}}")

  [ ! -f "$path" ] && exit 0
  is_unmeasurable_file "$path" && exit 0

  file_lines=$(count_lines "$path")
  case "$file_lines" in '' | *[!0-9]*) exit 0 ;; esac

  # What the command pulls into context, which for head and tail is capped by its line flag.
  case "$command_name" in
    head | tail)
      read_lines=$(extract_line_flag "$arguments")
      [ "$read_lines" -gt "$file_lines" ] && read_lines="$file_lines"
      ;;
    *) read_lines="$file_lines" ;;
  esac

  [ "$read_lines" -le "$MIN_LINES" ] && exit 0

  emit_block_message "$path" "$read_lines" "$MIN_LINES"
  exit 2
}

main "$@"
