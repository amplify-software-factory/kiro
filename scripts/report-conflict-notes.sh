#!/bin/bash
# report-conflict-notes.sh — a SessionStart reporter that lists NOTE(agent-conflict) blocks with no
# resolution row, so an agent joining a working tree learns what is already contested before it
# edits anything. A note that nobody reads is a note that did not work.
#
# SessionStart because its stdout reaches the model. A Stop hook's does not — which is why the
# reply-budget hook beside it writes to a file instead — so the same report on Stop would go into
# the void. Once per session rather than per turn: an open conflict is a fact about the tree, not
# about the turn, and UserPromptSubmit would charge for it repeatedly.
#
# Silent when nothing is open, which is the common case. Registered by
# .kiro/hooks/report-conflict-notes.json.
set -e

TAG='NOTE(agent-conflict)'
# Lines below the tag searched for a resolution row. Generous enough for a block with several agent
# rows, and narrow enough that an unrelated "resolved" further down the file is not mistaken for
# one — the row form, not the bare word, is what matches.
WINDOW=30
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

# .kiro is skipped because the specification and the standards quote the tag by definition, and the
# example in universal §9.5 would report itself forever. .worktrees is skipped because a note in
# another worktree belongs to another branch, where merge resolves the conflict instead.
find_notes() {
  grep -rn --binary-files=without-match \
    --exclude-dir=.git --exclude-dir=.kiro --exclude-dir=.worktrees \
    --exclude-dir=node_modules --exclude-dir=Pods --exclude-dir=build --exclude-dir=dist \
    --exclude-dir=coverage --exclude-dir=.next --exclude-dir=.expo \
    -F "$TAG" "$ROOT" 2>/dev/null || true
}

is_resolved() {
  local file="$1"
  local line="$2"
  sed -n "${line},$((line + WINDOW))p" "$file" 2>/dev/null | grep -qE '\| *resolved *\|'
}

main() {
  local hit file line open=""
  while IFS= read -r hit ; do
    [ -z "$hit" ] && continue
    file=${hit%%:*}
    line=${hit#*:}
    line=${line%%:*}
    case "$line" in '' | *[!0-9]*) continue ;; esac
    is_resolved "$file" "$line" && continue
    open="$open   ${file#"$ROOT"/}:$line
"
  done <<< "$(find_notes)"
  [ -z "$open" ] && exit 0
  echo "⚠ Open agent-conflict notes in this tree — no resolution row yet (universal §9.5):"
  printf '%s' "$open"
  echo "Read the note before touching that code. Add a row; do not overwrite another agent's work."
  exit 0
}
main "$@"
