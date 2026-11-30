#!/bin/bash
# check-stale-write.sh — a PreToolUse guard that asks before a write to a file whose bytes changed
# since this session last read them.
#
# str_replace already refuses when the text it anchors on moved or vanished, and that covers the
# loud half of the problem. It cannot see a rewrite *around* the anchor: another agent replaces a
# function body while the one line being matched survives, the edit lands cleanly on top of logic
# its author never read, and nothing reports a thing. There is no merge, no conflict marker and no
# error — which is why this is a guard rather than a note in the standards.
#
# It asks rather than blocks. A file changing after a read is often legitimate — the developer
# edited it, or the agent is writing a second time — so the decision belongs to a human, not to an
# exit code. No record for this session means the file was never read here, and unknown is not
# evidence of a conflict: it passes. Every failure path passes too; a broken guard costs a missed
# warning, never a working session. Registered by .kiro/hooks/guard-stale-write.json.
set -e
source "$(dirname "$0")/lib/file-state.sh"

# Written to stdout as the permission decision Kiro reads on exit 0. The reason reaches a human in
# a confirmation prompt, so it says what changed and what to do about it, in that order.
emit_ask() {
  local path="$1"
  local reason
  reason="$path changed on disk since this session read it — another agent or the developer is \
editing it. Re-read before writing: a str_replace anchor can still match while the code around it \
has been rewritten. If you are both working the same lines, add a NOTE(agent-conflict) row rather \
than overwriting (universal §9.5), and never discard their uncommitted work (universal §13.7)."
  jq -nc --arg reason "$reason" \
    '{hookSpecificOutput: {permissionDecision: "ask", permissionDecisionReason: $reason}}'
}

main() {
  local payload raw_path call_cwd session path record recorded current
  payload=$(cat)
  # Same three shapes as the recorder, and for the same reason: the two halves must key on the
  # identical path or every comparison misses.
  raw_path=$(printf '%s' "$payload" | jq -r '.tool_input.path // .toolInput.path // .path // empty')
  [ -z "$raw_path" ] && exit 0
  call_cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty')
  session=$(session_key "$(printf '%s' "$payload" | jq -r '.session_id // .sessionId // empty')")
  path=$(resolve_path "$raw_path" "${call_cwd:-$PWD}")
  # A new file collides with nobody.
  [ ! -f "$path" ] && exit 0
  record=$(state_path_for "$path" "$session") || exit 0
  [ ! -f "$record" ] && exit 0
  recorded=$(head -1 "$record" 2>/dev/null | tr -dc 'a-f0-9')
  [ -z "$recorded" ] && exit 0
  current=$(content_hash "$path")
  [ -z "$current" ] && exit 0
  [ "$recorded" = "$current" ] && exit 0
  emit_ask "$path"
  exit 0
}
main "$@"
