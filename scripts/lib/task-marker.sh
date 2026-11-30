#!/bin/bash
# task-marker.sh — the rules for a marker file that permits a normally-refused action, and says why.
#
# Two guards need the same escape and it has to behave identically in both, so the definition of a
# valid marker lives here rather than being copied: it must exist, it must carry a reason, and it must
# not have gone stale. Sourced, never executed — a sourced lib signals failure with return and leaves
# the exit code to its caller.
#
# Why a file with a reason in it rather than a flag or an environment variable. A flag can be set
# reflexively; writing a sentence is a deliberate act. The reason lands somewhere the developer can
# read, so the justification is visible to them rather than only to the agent that invented it. And
# expiry matters more than it looks: a marker left behind would silently restore the exact behaviour
# the guard exists to prevent, which is the worst failure available — the guard appears installed and
# guards nothing.
#
# Source it as:
#   source "$(dirname "$0")/lib/task-marker.sh"

DEFAULT_MARKER_MINUTES=30

marker_path() {
  local name="$1"
  echo "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/$name"
}

# Minutes a marker stays valid, from TASK_MARKER_MINUTES when it is a plain positive integer. A
# malformed value falls back rather than failing the guard.
resolve_marker_minutes() {
  local configured="${TASK_MARKER_MINUTES:-}"
  case "$configured" in
    '' | *[!0-9]* | 0) echo "$DEFAULT_MARKER_MINUTES" ;;
    *) echo "$configured" ;;
  esac
}

# Epoch seconds of a file's last modification, portable across BSD and GNU stat.
modified_at() {
  local path="$1"
  stat -f %m "$path" 2>/dev/null || stat -c %Y "$path" 2>/dev/null || echo 0
}

# True only when the marker exists, is non-empty, and is younger than the validity window.
marker_permits() {
  local file
  file=$(marker_path "$1")

  [ -f "$file" ] || return 1
  [ -s "$file" ] || return 1

  local age_seconds
  age_seconds=$(( $(date +%s) - $(modified_at "$file") ))
  [ "$age_seconds" -le $(( $(resolve_marker_minutes) * 60 )) ]
}

# The closing half of a refusal message: how to state a reason, and what expiry means. Written to
# stderr, which Kiro hands to the model verbatim on exit 2.
emit_marker_instruction() {
  local name="$1"
  local example_reason="$2"

  {
    echo "Override (reason required, expires in $(resolve_marker_minutes) min; tell the user):"
    echo "    echo \"$example_reason\" > .kiro/$name"
  } >&2
}
