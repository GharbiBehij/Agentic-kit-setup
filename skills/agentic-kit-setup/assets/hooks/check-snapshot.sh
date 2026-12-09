#!/usr/bin/env bash
# PostToolUse (Write): validate a Reacause snapshot as soon as it is written.
# docs/reacause/<task>/<NN>-snapshot-<agent>.md -> run the validator, log the outcome,
# and exit 2 with the validator's lines on stderr if it is invalid.
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"
source "$KIT/reacause/audit.sh"

file="$(jq -r '.tool_input.file_path // empty' <<<"$(cat)" 2>/dev/null)"
[ -z "$file" ] && exit 0
rel="$(relpath "$file")"

re='^docs/reacause/([A-Za-z0-9._-]+)/[0-9]+-snapshot-[A-Za-z0-9._-]+\.md$'
[[ "$rel" =~ $re ]] || exit 0
path_task="${BASH_REMATCH[1]}"
[ "$path_task" = "." ] || [ "$path_task" = ".." ] && exit 0

# Header value (first match), trimmed.
header() { sed -n "s/^$1:[[:space:]]*//p" "$ROOT/$rel" 2>/dev/null | head -n 1 | sed 's/[[:space:]]*$//'; }
task="$(header Task)"; [ -n "$task" ] || task="$path_task"
step="$(header Step)"; [[ "$step" =~ ^[0-9]+$ ]] || step="$(get step 1)"

if out="$(bash "$KIT/reacause/validate-snapshot.sh" "$ROOT/$rel" 2>&1)"; then
  audit_event snapshot_written "$task" "$step" "$rel"
  exit 0
fi
audit_event snapshot_invalid "$task" "$step" "$rel"
printf '%s\n' "$out" >&2
exit 2
