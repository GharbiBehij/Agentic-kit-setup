#!/usr/bin/env bash
# PreToolUse (Edit|Write|MultiEdit|NotebookEdit): Reacause strict-task gate.
# Writing Reacause records (docs/reacause/) is always allowed: that is how the gate is satisfied.
# Every other edit runs gate-check.sh with the current task and step.
# Fails closed: any gate-check outcome other than exit 0 blocks (exit 2).
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"

input="$(cat)"
file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input" 2>/dev/null)"
[ -z "$file" ] && exit 0
# Paths with newlines or other control characters can hide a different target from the exemption check.
[[ "$file" == *[[:cntrl:]]* ]] && block "refusing a file path that contains a control character (newline, tab, ...)."
rel="$(normpath "$(relpath "$file")")"

case "$rel" in
  docs/reacause/*) exit 0 ;;
esac

check="$KIT/reacause/gate-check.sh"
[ -f "$check" ] || block "Reacause gate script missing ($check). Reinstall the kit."
bash "$check" "$(get task -)" "$(get step 1)"; rc=$?
[ "$rc" -eq 0 ] && exit 0
[ "$rc" -eq 2 ] && exit 2
block "Reacause gate check failed unexpectedly (exit $rc); refusing the edit to $rel."
