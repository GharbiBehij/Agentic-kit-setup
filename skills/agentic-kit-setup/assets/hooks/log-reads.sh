#!/usr/bin/env bash
# PostToolUse (Read): log a "read" receipt when a Reacause record is read.
# Never blocks; the strict-task gate (Task 4) checks these receipts.
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"
source "$KIT/reacause/audit.sh"

file="$(jq -r '.tool_input.file_path // empty' <<<"$(cat)" 2>/dev/null)"
[ -z "$file" ] && exit 0
rel="$(relpath "$file")"

case "$rel" in
  docs/reacause/*) audit_event read "$(get task -)" "$(get step 1)" "$rel" ;;
esac
exit 0
