#!/usr/bin/env bash
# Agentic kit control.
#   Agent + human:  status | task <id> | step <n> | mode tdd|refactor | pipeline A|B | suggest-strict "<reason>"
#   HUMAN ONLY:     approve-arch | clear-escalation | strict add|remove <task-id>   (blocked for the agent by guard-bash.sh)
source "$(dirname "$0")/lib.sh"
# Reacause audit log (step_start events feed the audit report). Logging never fails the command.
if [ -f "$(dirname "$0")/reacause/audit.sh" ]; then source "$(dirname "$0")/reacause/audit.sh"; else audit_event() { :; }; fi

# Task ids become directory names and list entries: letters, digits, dot, underscore, hyphen; never . or ..
valid_id() { [[ "${1:-}" =~ ^[A-Za-z0-9._-]+$ ]] && [ "$1" != "." ] && [ "$1" != ".." ]; }
# Whole-line membership in the strict-tasks list.
is_strict() { [ -f "$STATE_DIR/strict-tasks" ] && grep -qxF -- "$1" "$STATE_DIR/strict-tasks"; }
# strict_rc <id>: 0 strict, 1 not strict (or no list), 2 the list exists but cannot be read (treat as doubt).
# A FIFO or other non-regular file is "cannot be read": grep would block on it.
strict_rc() {
  local l="$STATE_DIR/strict-tasks" rc
  [ -e "$l" ] || [ -L "$l" ] || return 1
  [ -f "$l" ] && [ -r "$l" ] || return 2
  grep -qxF -- "$1" "$l" 2>/dev/null; rc=$?
  [ "$rc" -le 1 ] && return "$rc"; return 2
}
# The commit a step starts from: the Reacause gate judges the previous snapshot's staleness against it.
mark_step_head() {
  local h; if h="$(git -C "$ROOT" rev-parse --verify -q HEAD 2>/dev/null)"; then put step_head "$h"; else clr step_head; fi
}

# Step header of a record on stdin: first "Step:" line before the first "## " line, trimmed (as gate-check.sh reads it).
step_header() {
  awk '/^## / { exit } { sub(/\r$/, "") }
       index($0, "Step:") == 1 { v = substr($0, 6); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v); print v; exit }'
}
# A step value we can compare safely: no leading zero, at most 9 digits (as kit.sh step).
STEP_RE='^[1-9][0-9]{0,8}$'
REC_RE='^[0-9]+-snapshot-[A-Za-z0-9._-]+\.md$'
AUDIT_LOG="${AUDIT_LOG:-$STATE_DIR/reacause-audit.jsonl}"

# resume_point <strict-task-id>: where a strict task picks up when an agent switches back to it.
# Sets RESUME (the step), or RESUME_ERR and returns 1.
#   snap  = highest Step among docs/reacause/<id>/NN-snapshot-*.md, working tree and HEAD together, plus 1
#           (deleting a committed record does not lower it); no records: 1.
#   audit = highest step of the task's step_start events in the audit log; none: no cross-check.
#   Consistent when there are no events, or audit is snap-1 (snapshot written, next step not started yet),
#   snap, or snap+1 (died before writing the snapshot). Resume at max(snap, audit); anything else refuses.
# Fails closed: anything unreadable or unparseable is an error, never a default to step 1.
resume_point() {
  local id="$1" rel="docs/reacause/$1" dir="$ROOT/docs/reacause/$1" f name v out line meta type obj
  local snap_max=0 audit_max=0 snap
  RESUME=""; RESUME_ERR=""
  # Working tree.
  if [ -e "$dir" ] || [ -L "$dir" ]; then
    if ! [ -d "$dir" ] || ! [ -r "$dir" ] || ! [ -x "$dir" ]; then RESUME_ERR="cannot read the records directory $rel"; return 1; fi
    for f in "$dir"/*; do
      name="${f##*/}"
      [[ "$name" =~ $REC_RE ]] || continue
      if ! [ -f "$f" ] || ! [ -r "$f" ]; then RESUME_ERR="cannot read record $rel/$name"; return 1; fi
      v="$(step_header < "$f")" || { RESUME_ERR="cannot read record $rel/$name"; return 1; }
      [[ "$v" =~ $STEP_RE ]] || { RESUME_ERR="record $rel/$name has Step '$v', not a positive integer of at most 9 digits"; return 1; }
      [ "$v" -gt "$snap_max" ] && snap_max="$v"
    done
  fi
  # HEAD (committed records count even if deleted or edited in the working tree). With -C, the path and the
  # output are relative to ROOT, which also works when ROOT is a subdirectory of the repository.
  if git -C "$ROOT" rev-parse --verify -q 'HEAD^{commit}' >/dev/null 2>&1; then
    out="$(git -C "$ROOT" ls-tree HEAD -- "$rel/" 2>/dev/null)" || { RESUME_ERR="git could not list $rel at HEAD"; return 1; }
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      meta="${line%%$'\t'*}"; name="${line#*$'\t'}"; name="${name##*/}"
      [[ "$name" =~ $REC_RE ]] || continue
      read -r _ type obj _ <<<"$meta"
      [ "$type" = blob ] || { RESUME_ERR="$rel/$name at HEAD is not a file"; return 1; }
      out="$(git -C "$ROOT" cat-file blob "$obj" 2>/dev/null)" || { RESUME_ERR="git could not read $rel/$name at HEAD"; return 1; }
      v="$(printf '%s\n' "$out" | step_header)"
      [[ "$v" =~ $STEP_RE ]] || { RESUME_ERR="record $rel/$name at HEAD has Step '$v', not a positive integer of at most 9 digits"; return 1; }
      [ "$v" -gt "$snap_max" ] && snap_max="$v"
    done <<<"$out"
  else
    # No HEAD is fine only in a repository without any commit yet.
    git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 \
      && out="$(git -C "$ROOT" rev-list -n 1 --all 2>/dev/null)" && [ -z "$out" ] \
      || { RESUME_ERR="git could not read HEAD"; return 1; }
  fi
  # Audit log: step_start events of this task.
  if [ -e "$AUDIT_LOG" ] || [ -L "$AUDIT_LOG" ]; then
    if ! [ -f "$AUDIT_LOG" ] || ! [ -r "$AUDIT_LOG" ]; then RESUME_ERR="cannot read the audit log $(relpath "$AUDIT_LOG")"; return 1; fi
    out="$(jq -R -r --arg t "$id" \
      'fromjson? | select(type == "object" and .event == "step_start" and .task == $t) | "s:" + (.step | tostring)' \
      "$AUDIT_LOG" 2>/dev/null)" || { RESUME_ERR="cannot parse the audit log $(relpath "$AUDIT_LOG")"; return 1; }
    # Every matching event yields one "s:<step>" line, so an empty or missing step cannot pass as "no events".
    while IFS= read -r v; do
      [ -n "$out" ] || break
      v="${v#s:}"
      [[ "$v" =~ $STEP_RE ]] || { RESUME_ERR="the audit log has a step_start event for '$id' with step '$v', not a positive integer of at most 9 digits"; return 1; }
      [ "$v" -gt "$audit_max" ] && audit_max="$v"
    done <<<"$out"
  fi
  snap=$((snap_max + 1))
  [ "$snap" -le 999999999 ] || { RESUME_ERR="the snapshots put the next step at $snap, beyond 9 digits"; return 1; }
  if [ "$audit_max" -eq 0 ] || { [ "$audit_max" -ge $((snap - 1)) ] && [ "$audit_max" -le $((snap + 1)) ]; }; then
    RESUME=$(( audit_max > snap ? audit_max : snap )); return 0
  fi
  RESUME_ERR="snapshots say step $snap (highest Step in $rel/ is $snap_max), audit says step $audit_max (highest step_start in the audit log)"
  return 1
}

cmd="${1:-status}"
case "$cmd" in
  status)
    printf 'pipeline=%s task=%s mode=%s state=%s attempts=%s/%s arch-approved=%s escalated=%s dirty=%s step=%s strict=%s suggested-strict=%s\n' \
      "$(get pipeline A)" "$(get task -)" "$(get mode tdd)" "$(get state none)" \
      "$(get attempts 0)" "$MAX_ATTEMPTS" "$(flag arch-approved && echo yes || echo no)" \
      "$(get escalated no)" "$(flag dirty && echo yes || echo no)" \
      "$(get step 1)" "$(is_strict "$(get task)" && echo yes || echo no)" \
      "$([ -n "$(get suggested-strict)" ] && echo yes || echo no)" ;;
  task)
    [ -n "${2:-}" ] || { echo "usage: kit.sh task <id>"; exit 1; }
    valid_id "$2" || { echo "[agentic-kit] Invalid task id '$2': use letters, digits, '.', '_' or '-' (not '.' or '..')."; exit 1; }
    if [ "$2" = "$(get task)" ]; then
      if [ "$(get attempts 0)" -gt 0 ]; then
        echo "[agentic-kit] Task '$2' is already running with attempts used; restarting it would reset the budget. Continue it, or escalate."; exit 1
      fi
      # Restarting a strict task would put it back at step 1, where the Reacause gate never fires.
      # Any doubt about the list (unreadable) is treated as strict.
      strict_rc "$2"; rc=$?
      if [ "$rc" -ne 1 ]; then
        echo "[agentic-kit] Task '$2' is strict and already running; restarting it would reset its step. Continue it, or ask the human to reset it."; exit 1
      fi
    fi
    start=1
    if [ "$2" != "$(get task)" ]; then
      # Switching to a strict task resumes it where its snapshots (cross-checked with the audit log) left it:
      # resetting it to step 1 would put it where the Reacause gate never fires.
      strict_rc "$2"; rc=$?
      if [ "$rc" -gt 1 ]; then
        echo "[agentic-kit] Could not read the strict-tasks list, so cannot tell whether '$2' must resume. Stop and ask the human to fix it."; exit 1
      fi
      if [ "$rc" -eq 0 ]; then
        resume_point "$2" || { echo "[agentic-kit] Task '$2' is strict and cannot be resumed safely: $RESUME_ERR. Stop and ask the human to check docs/reacause/$2/ and the audit log."; exit 1; }
        start="$RESUME"
      fi
    fi
    put task "$2"; put state none; put attempts 0; put mode tdd
    put step "$start"; put step_started "$(date +%s)"; mark_step_head; clr suggested-strict
    clr last_sig; clr src_edited; clr cycle_impl
    if [ "$start" -ge 2 ]; then
      audit_event step_start "$2" "$start"
      echo "[agentic-kit] Task '$2' resumed at step $start from its snapshots in docs/reacause/$2/. Read the step $((start - 1)) snapshot before acting."
    else
      echo "[agentic-kit] Task '$2' started. Write a failing test first."
    fi ;;
  step)
    [ -n "$(get task)" ] || { echo "[agentic-kit] No task started. Run: kit.sh task <id>"; exit 1; }
    # At most 9 digits: shell integer comparisons never overflow, and any comparison error refuses.
    [[ "${2:-}" =~ ^[1-9][0-9]{0,8}$ ]] || { echo "usage: kit.sh step <n>   (n is a positive integer, at most 9 digits)"; exit 1; }
    cur="$(get step 1)"
    [[ "$cur" =~ ^[1-9][0-9]{0,8}$ ]] || { echo "[agentic-kit] Current step '$cur' is corrupt; refusing to change it. Stop and ask the human to repair the kit state."; exit 1; }
    if ! [ "$2" -ge "$cur" ] 2>/dev/null; then
      echo "[agentic-kit] Step $2 refused: steps cannot go back (current step is $cur). Continue at step $cur or higher; a new task starts at step 1."; exit 1
    fi
    put step "$2"; put step_started "$(date +%s)"; mark_step_head
    audit_event step_start "$(get task)" "$2"
    echo "[agentic-kit] Step $2 started." ;;
  strict)
    # HUMAN ONLY. The agent may only raise a suggestion (suggest-strict).
    valid_id "${3:-}" || { echo "usage: kit.sh strict add|remove <task-id>"; exit 1; }
    case "${2:-}" in
      add)
        is_strict "$3" || printf '%s\n' "$3" >> "$STATE_DIR/strict-tasks"
        echo "[agentic-kit] Task '$3' is now strict." ;;
      remove)
        if [ -f "$STATE_DIR/strict-tasks" ]; then
          # grep exits 1 when no line is left (fine); anything above 1 is a read error: keep the list untouched.
          grep -vxF -- "$3" "$STATE_DIR/strict-tasks" > "$STATE_DIR/strict-tasks.tmp"; rc=$?
          if [ "$rc" -gt 1 ]; then
            rm -f "$STATE_DIR/strict-tasks.tmp"
            echo "[agentic-kit] Could not read $STATE_DIR/strict-tasks; the list is unchanged."; exit 1
          fi
          mv "$STATE_DIR/strict-tasks.tmp" "$STATE_DIR/strict-tasks"
        fi
        echo "[agentic-kit] Task '$3' is no longer strict." ;;
      *) echo "usage: kit.sh strict add|remove <task-id>"; exit 1 ;;
    esac ;;
  suggest-strict)
    [ -n "${2:-}" ] || { echo "usage: kit.sh suggest-strict \"<reason>\""; exit 1; }
    put suggested-strict "$2"
    echo "[agentic-kit] Suggestion recorded. Only the human can make a task strict (kit.sh strict add <task-id>)." ;;
  mode)
    case "${2:-}" in
      tdd|refactor) put mode "$2"; echo "[agentic-kit] mode=$2" ;;
      *) echo "usage: kit.sh mode tdd|refactor"; exit 1 ;;
    esac ;;
  pipeline)
    case "${2:-}" in
      A) put pipeline A; clr arch-approved; echo "[agentic-kit] Pipeline A: architecture is read-only." ;;
      B) put pipeline B; echo "[agentic-kit] Pipeline B: draft the ADR; protected files unlock only after human approval." ;;
      *) echo "usage: kit.sh pipeline A|B"; exit 1 ;;
    esac ;;
  approve-arch)
    [ "$(get pipeline A)" = B ] || { echo "Switch to pipeline B first."; exit 1; }
    setf arch-approved; echo "[agentic-kit] Architecture change approved for this branch." ;;
  clear-escalation)
    clr escalated; put attempts 0; clr last_sig; echo "[agentic-kit] Escalation cleared." ;;
  *) echo "unknown command: $cmd"; exit 1 ;;
esac
