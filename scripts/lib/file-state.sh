#!/bin/bash
# file-state.sh — the knowledge shared by the stale-write guard and its recorder: where a session's
# view of a file is kept, how a path becomes a key, and how a file's bytes become a hash. It lives
# here so the two halves cannot disagree about any of the three. A recorder writing one location
# while the guard reads another yields a guard that never fires and reports nothing — the silent
# failure a cost-free guard is most prone to.
#
# The store is scoped per session, and that is the mechanism rather than an implementation detail.
# One shared store cannot see the collision at all: agent B's write updates the single record, so
# when agent A writes next, the stale view it should have been compared against has already been
# overwritten and the comparison passes. Scoped per session, A still holds the hash it actually
# read and sees that the bytes moved under it.
#
# Content hash rather than mtime, because a formatter that rewrites a file to identical bytes has
# changed nothing an agent needs to know about, and `touch` is not evidence of an edit.
#
# Sourced, never executed — a sourced lib reports failure with return and leaves the exit code to
# its caller. Source it as:
#   source "$(dirname "$0")/lib/file-state.sh"

# Kept OUTSIDE the workspace, so no agent tool (list_directory, a bash `grep -r`) can stumble into
# ~2,000 hash files and pay for them in context. Keyed by workspace name + a short hash of its path,
# so two checkouts never share a store. KIRO_HOOK_STATE_ROOT overrides the root (tests).
_FILE_STATE_WORKSPACE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
_FILE_STATE_ROOT="${KIRO_HOOK_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/kiro-hooks/$(basename "$_FILE_STATE_WORKSPACE")-$(printf '%s' "$_FILE_STATE_WORKSPACE" | shasum -a 256 2>/dev/null | cut -c1-8)}"
STATE_DIR="$_FILE_STATE_ROOT/.file-state"
# A session that ended left a view of files nobody will compare against again. Swept on the next
# record rather than on a schedule, because a hook is the only thing that runs here.
STATE_TTL_DAYS=7

# NOTE: resolve_path is also defined in read-guard.sh. Six duplicated lines beat coupling a write
# guard to the read guards' lib, whose threshold and wording exist for a different reason; extract
# a shared hook-payload lib if a third guard needs it.
resolve_path() {
  local raw="$1"
  local base="$2"
  case "$raw" in
    /*) echo "$raw" ;;
    *) echo "${base%/}/$raw" ;;
  esac
}

# A session id becomes a directory name, so anything that is not one is stripped. An absent id is
# not fatal: every session then shares one bucket, which degrades detection to nothing rather than
# breaking the write.
session_key() {
  local raw="$1"
  local key
  key=$(printf '%s' "$raw" | tr -dc 'A-Za-z0-9._-')
  [ -n "$key" ] && echo "$key" || echo "unknown-session"
}

# The absolute path is hashed rather than mirrored as a directory tree: one flat file per path per
# session, no nesting to create and no name to escape.
state_path_for() {
  local path="$1"
  local session="$2"
  local key
  key=$(printf '%s' "$path" | shasum -a 256 2>/dev/null | awk '{print $1}')
  [ -z "$key" ] && return 1
  echo "$STATE_DIR/$session/$key"
}

content_hash() {
  local path="$1"
  shasum -a 256 "$path" 2>/dev/null | awk '{print $1}'
}

sweep_stale_sessions() {
  # WARNING: this deletes, so it refuses to run anywhere but the state directory. A lib moved two
  # levels up would otherwise resolve STATE_DIR to .kiro itself and sweep the steering folder.
  case "$STATE_DIR" in
    */.file-state) ;;
    *) return 0 ;;
  esac
  [ -d "$STATE_DIR" ] || return 0
  # Only files are deleted, and only empty directories are removed — with rmdir, which refuses a
  # non-empty one. The worst a mislocated sweep can cost is a hash, never a source tree.
  find "$STATE_DIR" -type f -mtime "+$STATE_TTL_DAYS" -delete 2>/dev/null || true
  find "$STATE_DIR" -mindepth 1 -maxdepth 1 -type d -empty -exec rmdir {} + 2>/dev/null || true
  return 0
}
