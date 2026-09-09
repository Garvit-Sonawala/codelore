#!/usr/bin/env bash
# check_staleness.sh - SessionStart hook helper for project-doc.
#
# Runs in EVERY Claude Code session, so it is deliberately minimal:
#   * read-only; never writes, never executes anything from the project
#   * no network, no subshell into project-controlled files
#   * fails CLOSED and SILENTLY (exit 0, no output) on any error
#   * NEVER echoes a string that came from the repo -- only integers it
#     computed itself, interpolated into a fixed template. A repo-controlled
#     .projectdoc-state.json must not be able to inject text into the
#     user's session context.
#
# Usage: check_staleness.sh [project-dir]   (defaults to $PWD)
# Prints one line if docs are stale; prints nothing otherwise.
set -uo pipefail

exit_quiet() { exit 0; }
trap exit_quiet ERR

DIR="${1:-$PWD}"
[ -d "$DIR" ] || exit 0
command -v git >/dev/null 2>&1 || exit 0

ROOT=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -n "$ROOT" ] || exit 0

STATE="$ROOT/.projectdoc-state.json"
[ -f "$STATE" ] || exit 0            # fast path: not a documented project

command -v jq >/dev/null 2>&1 || exit 0

# --- read state, validating every value before use ---------------------------
LAST=$(jq -r '.last_documented_commit // empty' -- "$STATE" 2>/dev/null) || exit 0
# HARD VALIDATION: this string is interpolated into a git command. A repo could
# set it to anything. Only a bare hex object name is ever accepted.
case "$LAST" in
  *[!0-9a-f]* | '' ) exit 0 ;;
esac
[ "${#LAST}" -ge 7 ] && [ "${#LAST}" -le 40 ] || exit 0

NUDGE_COMMITS=$(jq -r '.config.nudge_commits // 10' -- "$STATE" 2>/dev/null) || exit 0
NUDGE_DAYS=$(jq -r '.config.nudge_days // 14' -- "$STATE" 2>/dev/null) || exit 0
case "$NUDGE_COMMITS" in ''|*[!0-9]*) NUDGE_COMMITS=10 ;; esac
case "$NUDGE_DAYS"    in ''|*[!0-9]*) NUDGE_DAYS=14 ;; esac

# Commit may no longer exist (history rewrite, shallow clone, fresh worktree).
git -C "$ROOT" cat-file -e "${LAST}^{commit}" 2>/dev/null || exit 0

N_COMMITS=$(git -C "$ROOT" rev-list --count "${LAST}..HEAD" -- 2>/dev/null) || exit 0
case "$N_COMMITS" in ''|*[!0-9]*) exit 0 ;; esac

LAST_EPOCH=$(git -C "$ROOT" log -1 --format=%ct "$LAST" -- 2>/dev/null) || exit 0
case "$LAST_EPOCH" in ''|*[!0-9]*) exit 0 ;; esac
NOW_EPOCH=$(date +%s)
N_DAYS=$(( (NOW_EPOCH - LAST_EPOCH) / 86400 ))
[ "$N_DAYS" -ge 0 ] || N_DAYS=0

if [ "$N_COMMITS" -ge "$NUDGE_COMMITS" ] || [ "$N_DAYS" -ge "$NUDGE_DAYS" ]; then
  # Fixed template. Only integers are interpolated. No repo strings.
  printf 'project-doc: documentation is %d commits and %d days behind HEAD. Ask to run /project-doc to refresh it.\n' \
    "$N_COMMITS" "$N_DAYS"
fi
exit 0
