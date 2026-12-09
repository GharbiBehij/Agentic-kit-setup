#!/usr/bin/env bash
# kit.sh step / strict / suggest-strict, and the guard that keeps strict human-only.

test_step_requires_a_task()            { sandbox_new; assert_exit 1 kit step 2; }
test_step_updates_status()             { sandbox_new; kit task t1 >/dev/null; kit step 2 >/dev/null; assert_contains "$(kit status)" "step=2"; }
test_new_task_resets_step_to_1()       { sandbox_new; kit task t1 >/dev/null; kit step 3 >/dev/null; kit task t2 >/dev/null; assert_contains "$(kit status)" "step=1"; }
test_strict_add_marks_current_task()   { sandbox_new; kit task t1 >/dev/null; kit strict add t1 >/dev/null; assert_contains "$(kit status)" "strict=yes"; kit strict remove t1 >/dev/null; assert_contains "$(kit status)" "strict=no"; }
test_unsafe_task_ids_are_refused()     { sandbox_new; assert_exit 1 kit task "../x"; assert_exit 1 kit task "a b"; assert_exit 1 kit strict add ".."; }
test_agent_cannot_run_strict()         { sandbox_new; assert_eq 2 "$(hook_bash ".claude/tdd/kit.sh strict add t1")"; assert_contains "$(last_err)" "human"; }
test_suggest_strict_does_not_set_strict() { sandbox_new; kit task t1 >/dev/null; kit suggest-strict "touches the payment provider" >/dev/null; assert_contains "$(kit status)" "strict=no"; assert_contains "$(kit status)" "suggested-strict=yes"; }

test_step_sets_step_started_to_now() {
  sandbox_new; kit task t1 >/dev/null; kit step 2 >/dev/null
  local started now; started="$(cat "$SB/.claude/tdd/state/step_started")"; now="$(date +%s)"
  [[ "$started" =~ ^[0-9]+$ ]] || { echo "step_started not an epoch: [$started]"; return 1; }
  [ $((now - started)) -le 5 ] || { echo "step_started too old: $started vs $now"; return 1; }
}

test_new_task_sets_step_started() {
  sandbox_new; kit task t1 >/dev/null
  [[ "$(cat "$SB/.claude/tdd/state/step_started")" =~ ^[0-9]+$ ]]
}

test_step_rejects_non_positive_integers() {
  sandbox_new; kit task t1 >/dev/null
  assert_exit 1 kit step 0; assert_exit 1 kit step -1; assert_exit 1 kit step abc; assert_exit 1 kit step ""; assert_exit 1 kit step
  assert_contains "$(kit status)" "step=1"
}

test_strict_add_twice_keeps_one_exact_line() {
  sandbox_new; kit strict add t1 >/dev/null; kit strict add t1 >/dev/null; kit strict add t2 >/dev/null
  assert_eq "t1
t2" "$(cat "$SB/.claude/tdd/state/strict-tasks")"
  grep -qxF t1 "$SB/.claude/tdd/state/strict-tasks"
}

test_strict_remove_only_removes_exact_line() {
  sandbox_new; kit strict add t1 >/dev/null; kit strict add t10 >/dev/null; kit strict remove t1 >/dev/null
  assert_eq "t10" "$(cat "$SB/.claude/tdd/state/strict-tasks")"
}

test_strict_remove_of_absent_task_is_ok() {
  sandbox_new; assert_exit 0 kit strict remove t9; kit strict add t1 >/dev/null; assert_exit 0 kit strict remove t9
  assert_eq "t1" "$(cat "$SB/.claude/tdd/state/strict-tasks")"
}

test_strict_for_other_task_does_not_mark_current() {
  sandbox_new; kit task t1 >/dev/null; kit strict add t2 >/dev/null
  assert_contains "$(kit status)" "strict=no"
}

test_strict_usage_errors() {
  sandbox_new; assert_exit 1 kit strict; assert_exit 1 kit strict add; assert_exit 1 kit strict toggle t1
}

test_suggest_strict_requires_a_reason() {
  sandbox_new; kit task t1 >/dev/null; assert_exit 1 kit suggest-strict; assert_exit 1 kit suggest-strict ""
  assert_contains "$(kit status)" "suggested-strict=no"
}

test_suggest_strict_is_allowed_for_the_agent() {
  sandbox_new; assert_eq 0 "$(hook_bash ".claude/tdd/kit.sh suggest-strict \"reason\"")"
}

test_existing_human_only_commands_still_blocked() {
  sandbox_new
  assert_eq 2 "$(hook_bash ".claude/tdd/kit.sh approve-arch")"
  assert_eq 2 "$(hook_bash ".claude/tdd/kit.sh clear-escalation")"
}

test_task_restart_with_attempts_still_refused() {
  sandbox_new; kit task t1 >/dev/null; echo 2 > "$SB/.claude/tdd/state/attempts"
  assert_exit 1 kit task t1
}

test_step_cannot_go_backwards() {
  sandbox_new; kit task t1 >/dev/null; kit step 3 >/dev/null
  assert_exit 1 kit step 1
  assert_exit 1 kit step 2
  assert_contains "$(kit step 1)" "cannot go back"
  assert_contains "$(kit status)" "step=3"
  assert_exit 0 kit step 3
  assert_exit 0 kit step 4
  assert_contains "$(kit status)" "step=4"
}

test_step_refuses_overflowing_numbers() {
  sandbox_new; kit task t1 >/dev/null; kit step 3 >/dev/null
  assert_exit 1 kit step 18446744073709551617
  assert_exit 1 kit step 9223372036854775808
  assert_exit 1 kit step 1000000000
  assert_contains "$(kit status)" "step=3"
  assert_exit 0 kit step 999999999
}

test_step_refuses_when_current_step_is_corrupt() {
  sandbox_new; kit task t1 >/dev/null
  printf '18446744073709551617' > "$SB/.claude/tdd/state/step"
  assert_exit 1 kit step 2
}

# I1: a green run resets attempts to 0; restarting the same strict task must still not reset the step.
test_strict_task_restart_with_same_id_is_refused() {
  sandbox_new; kit task t1 >/dev/null; kit strict add t1 >/dev/null; kit step 3 >/dev/null
  run_tests >/dev/null   # green: attempts back to 0
  assert_exit 1 kit task t1
  assert_contains "$(kit task t1)" "ask the human"
  assert_contains "$(kit status)" "step=3"
}

test_non_strict_task_restart_with_same_id_still_allowed() {
  sandbox_new; kit task t1 >/dev/null; kit step 3 >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=1"
}

test_corrupt_step_message_asks_the_human() {
  sandbox_new; kit task t1 >/dev/null
  printf 'abc' > "$SB/.claude/tdd/state/step"
  local out; out="$(kit step 2)" || true
  assert_contains "$out" "ask the human"
  assert_not_contains "$out" "kit.sh task"
}

# M2: a read error while removing must not empty the list (every task would silently stop being strict).
test_strict_remove_read_error_keeps_the_list() {
  sandbox_new; kit strict add t1 >/dev/null; kit strict add t2 >/dev/null
  local bin; bin="$(mktemp -d "$SB/badgrep.XXXXXX")"
  printf '#!/bin/sh\necho "grep: read error" >&2\nexit 2\n' > "$bin/grep"; chmod +x "$bin/grep"
  local code=0; (cd "$SB" && PATH="$bin:$PATH" bash .claude/tdd/kit.sh strict remove t1) >/dev/null 2>&1 || code=$?
  assert_eq 1 "$code"
  assert_eq "t1
t2" "$(cat "$SB/.claude/tdd/state/strict-tasks")"
  assert_no_file "$SB/.claude/tdd/state/strict-tasks.tmp"
}

test_restart_refused_when_strict_list_is_unreadable() {
  sandbox_new; kit task t1 >/dev/null; kit step 2 >/dev/null
  mkdir "$SB/.claude/tdd/state/strict-tasks"
  assert_exit 1 kit task t1
  assert_contains "$(kit status)" "step=2"
}

test_step_logs_step_start_event() {
  sandbox_new; kit task t1 >/dev/null; kit step 2 >/dev/null
  assert_eq "t1 2" "$(jq -r 'select(.event == "step_start" and .step == 2) | "\(.task) \(.step)"' "$SB/.claude/tdd/state/reacause-audit.jsonl")"
}
