#!/bin/bash
# report-after-compaction.sh — a PostCompact reporter that restates the per-task guard state a
# compaction summary tends to drop: the loop-budget task marker and any escape marker that is
# still live. The guards keep working from the files regardless; what is lost is the agent's
# awareness of them, which is what makes it retry a blocked call or rename the task marker.
#
# PostCompact because its stdout is added to the conversation after the summary replaces older
# history. Silent when no marker exists, which is the common case, so it costs nothing then.
# Registered by .kiro/hooks/report-after-compaction.json.
set -e

KIRO="$(cd "$(dirname "$0")/.." && pwd)"
out=""

# Each marker holds a reason or a task name; print it on one line, capped, so a stray large
# file cannot turn this reporter into a cost of its own.
describe() {
  local file="$1" label="$2"
  [ -s "$file" ] || return 0
  out="$out- $label: $(head -c 200 "$file" | tr '\n' ' ')
"
}

describe "$KIRO/task-loop-budget" "bounded-loop task and attempt (do not rename or delete)"
# These two expire (lib/task-marker.sh, 30 minutes by default); an expired one is not in force, so
# reporting it would tell the agent a guard is lifted when it is not.
MINUTES="${TASK_MARKER_MINUTES:-30}"
case "$MINUTES" in '' | *[!0-9]* | 0) MINUTES=30 ;; esac
describe_if_fresh() {
  [ -n "$(find "$1" -mmin "-$MINUTES" 2>/dev/null)" ] && describe "$1" "$2"
  return 0
}
describe_if_fresh "$KIRO/long-turn-enabled" "tool-call ceiling lifted, reason"
describe_if_fresh "$KIRO/full-fetch-enabled" "unbounded web_fetch permitted, reason"
describe "$KIRO/read-guard-threshold" "large-read guard threshold override (lines)"

[ -z "$out" ] && exit 0
echo "Guard state that survived compaction (read from .kiro/, still enforced):"
printf '%s' "$out"
exit 0
