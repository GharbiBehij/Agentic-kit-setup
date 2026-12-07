#!/usr/bin/env bash
# Agentic kit control.
#   Agent + human:  status | task <id> | mode tdd|refactor | pipeline A|B
#   HUMAN ONLY:     approve-arch | clear-escalation   (blocked for the agent by guard-bash.sh)
source "$(dirname "$0")/lib.sh"

cmd="${1:-status}"
case "$cmd" in
  status)
    printf 'pipeline=%s task=%s mode=%s state=%s attempts=%s/%s arch-approved=%s escalated=%s dirty=%s\n' \
      "$(get pipeline A)" "$(get task -)" "$(get mode tdd)" "$(get state none)" \
      "$(get attempts 0)" "$MAX_ATTEMPTS" "$(flag arch-approved && echo yes || echo no)" \
      "$(get escalated no)" "$(flag dirty && echo yes || echo no)" ;;
  task)
    [ -n "${2:-}" ] || { echo "usage: kit.sh task <id>"; exit 1; }
    if [ "$2" = "$(get task)" ] && [ "$(get attempts 0)" -gt 0 ]; then
      echo "[agentic-kit] Task '$2' is already running with attempts used; restarting it would reset the budget. Continue it, or escalate."; exit 1
    fi
    put task "$2"; put state none; put attempts 0; put mode tdd
    clr last_sig; clr src_edited; clr cycle_impl
    echo "[agentic-kit] Task '$2' started. Write a failing test first." ;;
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
