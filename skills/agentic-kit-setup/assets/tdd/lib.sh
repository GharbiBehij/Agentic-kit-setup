#!/usr/bin/env bash
# Shared helpers for the agentic kit. Human-owned.
set -uo pipefail

ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
KIT="$ROOT/.claude/tdd"
STATE_DIR="$KIT/state"
mkdir -p "$STATE_DIR"
# shellcheck source=/dev/null
source "$KIT/config.sh"

get()  { if [ -f "$STATE_DIR/$1" ]; then cat "$STATE_DIR/$1"; else printf '%s' "${2:-}"; fi; }
put()  { printf '%s' "$2" > "$STATE_DIR/$1"; }
flag() { [ -f "$STATE_DIR/$1" ]; }
setf() { : > "$STATE_DIR/$1"; }
clr()  { rm -f "$STATE_DIR/$1"; }

# Block a tool call: message goes to Claude, exit 2 stops the action.
block() { printf '[agentic-kit] BLOCKED: %s\n' "$1" >&2; exit 2; }

escalate() {
  put escalated "$1"
  cat >&2 <<EOF
[agentic-kit] ESCALATE: $1
$2
Stop editing code now. Write the escalation report (see the feature-pipeline skill) and hand back to the human.
Production edits stay frozen until the human runs: .claude/tdd/kit.sh clear-escalation
EOF
}

relpath() { local f="$1"; f="${f#"$ROOT"/}"; printf '%s' "${f#./}"; }

# Lexically normalise a path: drop empty and "." segments, resolve "..". No filesystem access,
# so symlinks are not followed. Used where a path prefix decides a rule (docs/reacause/).
normpath() {
  local lead="" p; local -a parts=() out=()
  [[ "$1" == /* ]] && lead=/
  # Split on "/" without `read`, which would stop at the first newline.
  local rest="$1"
  while :; do
    case "$rest" in
      */*) parts+=("${rest%%/*}"); rest="${rest#*/}" ;;
      *)   parts+=("$rest"); break ;;
    esac
  done
  for p in ${parts[@]+"${parts[@]}"}; do
    case "$p" in
      ''|.) ;;
      ..) if [ "${#out[@]}" -gt 0 ] && [ "${out[${#out[@]}-1]}" != .. ]; then out=("${out[@]:0:${#out[@]}-1}")
          elif [ -z "$lead" ]; then out+=(..); fi ;;
      *) out+=("$p") ;;
    esac
  done
  local IFS=/; printf '%s%s' "$lead" "${out[*]+"${out[*]}"}"
}
