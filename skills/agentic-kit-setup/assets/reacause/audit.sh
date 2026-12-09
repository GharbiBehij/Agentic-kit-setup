#!/usr/bin/env bash
# Reacause audit log. Source after lib.sh (needs STATE_DIR).
#   audit_event <event> <task> <step> [path]
# Appends one JSON line to $STATE_DIR/reacause-audit.jsonl:
#   {"ts":<epoch seconds>,"task":..,"step":..,"event":..,"path":..}
# Events: read, gate_pass, gate_block, snapshot_written, snapshot_invalid, step_start (kit.sh step).
# Lines are built with jq so every value is escaped. Logging never fails the caller.

AUDIT_LOG="${STATE_DIR:?audit.sh needs lib.sh sourced first}/reacause-audit.jsonl"

audit_event() {
  local event="$1" task="$2" step="$3" path="${4:-}"
  jq -nc --argjson ts "$(date +%s)" --arg task "$task" --arg step "$step" \
         --arg event "$event" --arg path "$path" \
    '{ts:$ts, task:$task, step:($step | tonumber? // $step), event:$event, path:$path}' \
    >> "$AUDIT_LOG" 2>/dev/null || true
  return 0
}
