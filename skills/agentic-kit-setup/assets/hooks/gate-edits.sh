#!/usr/bin/env bash
# PreToolUse (Edit|Write|MultiEdit|NotebookEdit): TDD gate + architecture protection + escalation freeze
# + Reacause strict-task gate (reacause-gate.sh, run from here so it is evaluated once, before any TDD flag).
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"

input="$(cat)"
file="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")"
[ -z "$file" ] && exit 0
# Paths with newlines or other control characters can hide a different target from the path rules.
[[ "$file" == *[[:cntrl:]]* ]] && block "refusing a file path that contains a control character (newline, tab, ...)."
# Every rule below matches the canonical path: "a//b", "a/./b" and "x/../a" are the same file as "a/b",
# and "$ROOT/../<root>/a" is "$ROOT/a". Normalised (lexically) before the root prefix is stripped.
rel="$(relpath "$(normpath "$file")")"

# 1. Kit internals and governance files are human-owned.
if [[ "$rel" =~ ^\.claude/(tdd|hooks)/ || "$rel" == ".claude/settings.json" || "$rel" =~ $GOVERNANCE_REGEX ]]; then
  block "$rel is part of the agentic kit governance and is human-owned."
fi

# 1a. Reacause records are append-only: an existing docs/reacause/<task>/<NN>-* file (NN = one or more
#     digits, the same NN that gate-check.sh and check-snapshot.sh accept) is never rewritten.
#     Supersede it with a new record (next NN) instead.
if [[ "$rel" =~ ^docs/reacause/[^/]+/[0-9]+-[^/]*$ ]] && [ -e "$ROOT/$rel" ]; then
  block "$rel is an existing Reacause record and records are append-only. Write a new record with the next NN that supersedes it instead."
fi

# 1b. ADRs: the agent drafts (Status: Proposed), only the human accepts.
if [[ "$rel" =~ ^docs/adr/ ]]; then
  if [ -f "$ROOT/$rel" ] && grep -Eq '^Status:[[:space:]]*Accepted' "$ROOT/$rel"; then
    block "$rel is an Accepted ADR and is now human-owned. Propose a new ADR that supersedes it instead."
  fi
  new_text="$(jq -r '[.tool_input.content, .tool_input.new_string, (.tool_input.edits // [] | .[].new_string)] | map(select(. != null)) | join("\n")' <<<"$input")"
  if grep -Eq '^Status:[[:space:]]*Accepted' <<<"$new_text"; then
    block "Only the human can set 'Status: Accepted' on an ADR. Keep it 'Status: Proposed' and ask for approval."
  fi
fi

is_src=0; is_test=0; is_protected=0
[[ "$rel" =~ $SRC_REGEX ]] && is_src=1
[[ "$rel" =~ $TEST_REGEX ]] && is_test=1
[[ "$rel" =~ $PROTECTED_REGEX ]] && is_protected=1

# 2. Escalation freeze: no production or architecture edits until the human clears it.
esc="$(get escalated)"
if [ -n "$esc" ] && { [ "$is_protected" = 1 ] || { [ "$is_src" = 1 ] && [ "$is_test" = 0 ]; }; }; then
  block "Escalated ($esc). Write the escalation report and stop. Human clears with: .claude/tdd/kit.sh clear-escalation"
fi

# 3. Architecture source of truth.
if [ "$is_protected" = 1 ]; then
  if [ "$(get pipeline A)" != B ]; then
    block "$rel is architecture source of truth (read-only in Pipeline A). Escalate ARCH_CHANGE_NEEDED or use the architecture-change-pipeline skill."
  fi
  if ! flag arch-approved; then
    block "Pipeline B: write the ADR in docs/adr/ first. $rel unlocks only after the human approves (kit.sh approve-arch)."
  fi
fi

# 4. TDD gate on production code (blocks only; its flags are set below, once every gate has passed).
if [ "$is_src" = 1 ] && [ "$is_test" = 0 ]; then
  mode="$(get mode tdd)"; state="$(get state none)"
  if [ "$mode" = refactor ]; then
    if [ "$state" != green ] && ! flag cycle_impl; then
      block "Refactor mode: refactor only while the suite is green. Run .claude/tdd/run-tests.sh first."
    fi
  else
    if [ "$state" != red ] && ! { [ "$state" = red-error ] && flag cycle_impl; }; then
      case "$state" in
        red-error) why="the last run ERRORED instead of failing on an assertion. Fix the test setup first." ;;
        green)     why="the suite is green: write a new failing test for the next behavior first." ;;
        *)         why="no failing test has been recorded for this task." ;;
      esac
      block "TDD gate for $rel: $why Run tests with .claude/tdd/run-tests.sh."
    fi
  fi
fi

# 5. Reacause strict-task gate: last check, before any flag is set. A blocked edit then never counts as a
#    production edit, and gate_pass is logged once, only for an edit no other check here blocks.
rgate="$(dirname "$0")/reacause-gate.sh"
[ -f "$rgate" ] || block "Reacause gate hook missing ($rgate). Reinstall the kit."
bash "$rgate" <<<"$input"; rc=$?
[ "$rc" -eq 2 ] && exit 2
[ "$rc" -eq 0 ] || block "Reacause gate failed unexpectedly (exit $rc); refusing the edit to $rel."

if [ "$is_src" = 1 ] && [ "$is_test" = 0 ]; then
  setf src_edited; setf cycle_impl; setf dirty
fi
exit 0
