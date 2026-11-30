#!/bin/bash
# read-guard.sh — the knowledge shared by the two PreToolUse read guards: the line threshold above
# which a whole-file read is refused, which files a line count is meaningless for, and the single
# redirect message both guards emit. It lives here so the threshold and the wording cannot drift
# apart between the two guards, which would hand the agent contradictory advice depending on
# whether it reached for the read tool or for cat. Sourced, never executed — a sourced lib reports
# failure with return and leaves the exit code to its caller. Source it as:
#   source "$(dirname "$0")/lib/read-guard.sh"

MIN_LINES_FALLBACK=400

# A one-line file holding the threshold, read fresh on every tool call. It exists because Kiro has
# no env block for hooks: a hook command inherits the environment of whatever launched the IDE, so
# SHUNT_MIN_LINES only takes effect after a restart and cannot be changed part-way through a task.
# A file can, and a refactor is exactly when the threshold needs to move. Gitignored — a committed
# override would silently disable the guard for everyone.
THRESHOLD_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/read-guard-threshold"

# Extensions whose line count carries no meaning. A 4,000-"line" PNG is not a large read, and
# refusing it with a message about offsets would be nonsense. Lockfiles are deliberately absent:
# pnpm-lock.yaml is text, enormous, and worth refusing.
UNMEASURABLE_EXTENSIONS="apk bmp gif gz ico ipa jks jpeg jpg keystore mov mp4 otf pdf png tgz ttf webp woff woff2 zip"

is_positive_integer() {
  case "$1" in
    '' | *[!0-9]*) return 1 ;;
    0) return 1 ;;
    *) return 0 ;;
  esac
}

# The threshold: the override file first, then SHUNT_MIN_LINES, then the fallback. The file outranks
# the variable because it is the more deliberate and more recent act — somebody wrote it during this
# task, while the variable was set once at launch. A malformed value in either is ignored rather than
# fatal: a cost optimisation must never be the reason a read breaks.
resolve_min_lines() {
  local from_file=""
  if [ -f "$THRESHOLD_FILE" ]; then
    from_file=$(head -1 "$THRESHOLD_FILE" 2>/dev/null | tr -dc '0-9')
    is_positive_integer "$from_file" && { echo "$from_file"; return 0; }
  fi

  is_positive_integer "${SHUNT_MIN_LINES:-}" && { echo "$SHUNT_MIN_LINES"; return 0; }

  echo "$MIN_LINES_FALLBACK"
}

# Resolve a possibly-relative path against the working directory the tool call will use.
resolve_path() {
  local raw="$1"
  local base="$2"
  case "$raw" in
    /*) echo "$raw" ;;
    *) echo "${base%/}/$raw" ;;
  esac
}

is_unmeasurable_file() {
  local path="$1"
  local extension="${path##*.}"
  local candidate
  # Lowercase without ${x,,}, which needs bash 4 — macOS ships bash 3.2 at /bin/bash.
  extension=$(printf '%s' "$extension" | tr '[:upper:]' '[:lower:]')
  for candidate in $UNMEASURABLE_EXTENSIONS ; do
    [ "$extension" = "$candidate" ] && return 0
  done
  return 1
}

# WARNING: the orchestrator and its workers must count and address lines identically, or every
# `path:line` a worker reports is wrong in a way neither of them can detect. The worker reads a
# file, finds something at line 7 and says so; the orchestrator opens line 7 and acts on whatever
# is there. Nothing compares the two views, so a divergence is silent — and it is silent in the
# direction that edits the wrong code.
#
# (Orchestrator and worker are the terms from Anthropic's "Building Effective Agents", where
# orchestrator-workers is one of the five named patterns. Kiro's own docs say "main agent" and
# "sub-agent" for the same two roles; Claude Code says "subagent". One pair of words, whichever
# platform you are on.)
#
# In Kiro this holds for free: both roles call the same read tool, in the same process, against
# the same bytes, and this guard's `wc -l` agrees with it — checked against sed, awk and
# `head | tail` on the same file. Do not assume it survives a port. Mixing vendors — one model
# orchestrating, another vendor's worker reading, each through its own file tool — is exactly
# where it breaks, because a read tool is free to *present* a file rather than return it. All of
# these ship in some agent tool today, and each one shifts every number below it: stripping blank
# lines or comments before numbering, wrapping a long line into several, normalizing CRLF,
# inventing or dropping a trailing line, counting from 0 rather than 1, and returning a condensed
# or signature-only view of a large file.
#
# Two defences. The second is the one that survives a divergence nobody predicted:
#   1. Route both roles through one read tool, and have it return raw bytes, not a rendering.
#   2. Require the worker to quote the deciding line verbatim, then edit by matching that text
#      rather than by seeking to a number. A line that moved still matches; a line that changed
#      fails loudly. A number cannot fail — it just points somewhere else.
count_lines() {
  local path="$1"
  wc -l < "$path" 2>/dev/null | tr -d ' '
}

# Written to stderr, which Kiro hands to the model verbatim on exit 2. Three escapes rather than
# one, because the cheapest of them depends on what the agent is about to do: understand the file,
# edit a known part of it, or answer a question spanning several files.
emit_block_message() {
  local path="$1"
  local lines="$2"
  local threshold="$3"

  {
    echo "❌ Refused: $path is $lines lines (threshold: $threshold)."
    echo ""
    echo "A whole-file read of this size stays in context and is re-sent on every later turn — as a"
    echo "cache read, so about a tenth of fresh input, but paid for every turn that follows."
    echo "Take whichever of these matches the intent:"
    echo ""
    echo "  1. Understanding the file      → read_code on the same path. Over 10k chars it"
    echo "                                   returns signatures only, or pass a selector for"
    echo "                                   one symbol's implementation."
    echo "  2. Editing a known section     → read_file again with offset and limit. Locate the"
    echo "                                   lines with grep_search first."
    echo "  3. A question spanning files   → delegate to the bulk-reader sub-agent, which reads"
    echo "                                   in its own context and returns only the answer."
    echo ""
    echo "Mid-refactor, when whole files legitimately have to be in context, raise the bar for"
    echo "the rest of the task — it takes effect on the next read, no restart:"
    echo "    echo 2000 > .kiro/read-guard-threshold      # and rm it when done"
  } >&2
}
