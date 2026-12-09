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
# The commit a step starts from: the Reacause gate judges the previous snapshot's staleness against it.
mark_step_head() {
  local h; if h="$(git -C "$ROOT" rev-parse --verify -q HEAD 2>/dev/null)"; then put step_head "$h"; else clr step_head; fi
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
      rc=1; [ -e "$STATE_DIR/strict-tasks" ] && { grep -qxF -- "$2" "$STATE_DIR/strict-tasks" 2>/dev/null; rc=$?; }
      if [ "$rc" -ne 1 ]; then
        echo "[agentic-kit] Task '$2' is strict and already running; restarting it would reset its step. Continue it, or ask the human to reset it."; exit 1
      fi
    fi
    put task "$2"; put state none; put attempts 0; put mode tdd
    put step 1; put step_started "$(date +%s)"; mark_step_head; clr suggested-strict
    clr last_sig; clr src_edited; clr cycle_impl
    echo "[agentic-kit] Task '$2' started. Write a failing test first." ;;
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
