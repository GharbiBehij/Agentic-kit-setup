#!/usr/bin/env bash
# Stop hook: Claude cannot finish while production code changed and the full suite is red.
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"

input="$(cat)"
active="$(jq -r '.stop_hook_active // false' <<<"$input")"

[ -n "$(get escalated)" ] && exit 0      # stopping to report is the correct move
flag dirty || exit 0                      # nothing changed in production code

# Already blocked once and no code changed since: do not loop, escalate instead.
if [ "$active" = true ] && ! flag src_edited; then
  escalate STUCK_RED "Tried to finish twice with a red suite and no new code change." 2>/dev/null
  exit 0
fi

log="$(mktemp)"
if "$KIT/run-tests.sh" >"$log" 2>&1; then rm -f "$log"; exit 0; fi
{
  echo "[agentic-kit] Cannot finish: production code changed and the FULL suite is red."
  echo "Fix it within the attempt budget, or escalate. Last output:"
  tail -n 25 "$log"
} >&2
rm -f "$log"; exit 2
