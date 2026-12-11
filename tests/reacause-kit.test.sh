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

# --- R6: switching away from a strict task and back resumes it from its snapshots (never back to step 1). ---
_st()   { cat "$SB/.claude/tdd/state/$1" 2>/dev/null; }
_alog() { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
# Strict task t1 at step 1 with src/a.ts committed (snapshot Files must exist at Code-ref).
_rstrict() { sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit; kit task t1 >/dev/null; kit strict add t1 >/dev/null; }
# t1 at step 3 with committed snapshots 01 (Step 1) and 02 (Step 2); audit has step_start 2 and 3.
_rstrict_at3() { _rstrict; make_snapshot t1 01 1; kit step 2 >/dev/null; make_snapshot t1 02 2; kit step 3 >/dev/null; sandbox_commit; }

test_strict_task_switch_away_and_back_resumes_at_next_step() {
  _rstrict_at3
  kit task other >/dev/null
  assert_contains "$(kit status)" "step=1"
  local out; out="$(kit task t1)"
  assert_contains "$out" "resumed at step 3"
  assert_contains "$(kit status)" "task=t1"
  assert_contains "$(kit status)" "step=3"
  assert_eq none "$(_st state)"; assert_eq 0 "$(_st attempts)"; assert_eq tdd "$(_st mode)"
}

test_strict_task_without_history_starts_at_step_1() {
  _rstrict; kit strict add t2 >/dev/null
  assert_exit 0 kit task t2
  assert_contains "$(kit status)" "task=t2"
  assert_contains "$(kit status)" "step=1"
  assert_eq "" "$(jq -r 'select(.task == "t2") | .event' "$(_alog)" 2>/dev/null || true)"
}

test_resume_floor_survives_deleting_a_record_from_the_working_tree() {
  _rstrict_at3
  rm "$SB/docs/reacause/t1/02-snapshot-backend.md"; rm -f "$(_alog)"   # only HEAD can give step 3
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
}

test_resume_uses_uncommitted_records_too() {
  _rstrict; make_snapshot t1 01 1; kit step 2 >/dev/null; make_snapshot t1 02 2; kit step 3 >/dev/null   # nothing committed
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
}

# Normal end-of-step hand-off: step-2 snapshot written, kit.sh step 3 not run yet (snap 3, audit 2 = snap-1).
test_resume_after_snapshot_written_but_next_step_not_started() {
  _rstrict; make_snapshot t1 01 1; kit step 2 >/dev/null; make_snapshot t1 02 2; sandbox_commit
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
}

test_resume_when_audit_is_one_step_behind_snapshots_resumes_at_snapshot_floor() {
  _rstrict; kit step 3 >/dev/null; make_snapshot t1 01 1; make_snapshot t1 02 2; make_snapshot t1 03 3; sandbox_commit   # snap 4, audit 3
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=4"
}

test_resume_refused_when_audit_is_two_steps_behind_snapshots() {
  _rstrict; kit step 2 >/dev/null; make_snapshot t1 01 1; make_snapshot t1 02 2; make_snapshot t1 03 3; sandbox_commit   # snap 4, audit 2
  kit task other >/dev/null
  local out; out="$(kit task t1)" && { echo "expected refusal"; return 1; }
  assert_contains "$out" "snapshots say step 4"; assert_contains "$out" "audit says step 2"
  assert_contains "$out" "ask the human"
  assert_contains "$(kit status)" "task=other"
}

test_resume_after_explicit_step_1_and_step_1_snapshot() {
  _rstrict; kit step 1 >/dev/null; make_snapshot t1 01 1; sandbox_commit   # snap 2, audit 1
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=2"
}

test_resume_when_audit_is_one_step_ahead_of_snapshots() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit; kit step 2 >/dev/null; kit step 3 >/dev/null   # died before 02
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
  # the gate then demands the missing step-2 snapshot
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "no snapshot for step 2"
}

test_resume_refused_when_audit_is_far_ahead_of_snapshots() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit; kit step 5 >/dev/null
  kit task other >/dev/null
  assert_exit 1 kit task t1
  local out; out="$(kit task t1)" || true
  assert_contains "$out" "ask the human"
  assert_contains "$out" "snapshots say step 2"; assert_contains "$out" "audit says step 5"
  assert_contains "$(kit status)" "task=other"
}

test_resume_without_audit_events_uses_snapshot_floor() {
  _rstrict; make_snapshot t1 01 1; make_snapshot t1 02 2; sandbox_commit
  rm -f "$(_alog)"
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
}

test_resume_refused_when_audit_log_is_unreadable() {
  _rstrict_at3
  kit task other >/dev/null
  rm -f "$(_alog)"; mkdir "$(_alog)"
  assert_exit 1 kit task t1
  assert_contains "$(kit task t1)" "ask the human"
  assert_contains "$(kit status)" "task=other"
}

test_resume_refused_on_garbage_step_in_audit_event() {
  _rstrict_at3
  kit task other >/dev/null
  printf '%s\n' '{"ts":1,"task":"t1","step":"3x","event":"step_start","path":""}' >> "$(_alog)"
  assert_exit 1 kit task t1
}

test_resume_refused_on_bad_step_header() {
  local bad
  for bad in abc 0 03 1234567890 ""; do
    _rstrict; make_snapshot t1 01 1; make_snapshot t1 02 "$bad"
    kit task other >/dev/null
    assert_exit 1 kit task t1
    assert_contains "$(kit task t1)" "ask the human"
    assert_contains "$(kit status)" "task=other"
  done
}

test_resume_refused_on_bad_step_header_in_head_only() {
  _rstrict; make_snapshot t1 01 1; make_snapshot t1 02 x; sandbox_commit
  rm "$SB/docs/reacause/t1/02-snapshot-backend.md"
  kit task other >/dev/null
  assert_exit 1 kit task t1
}

test_resume_refused_when_records_dir_is_unreadable() {
  _rstrict; mkdir -p "$SB/docs/reacause"; echo x > "$SB/docs/reacause/t1"
  kit task other >/dev/null
  assert_exit 1 kit task t1
  assert_contains "$(kit task t1)" "ask the human"
}

test_resume_refused_when_git_cannot_read_head() {
  _rstrict_at3
  kit task other >/dev/null
  local bin; bin="$(mktemp -d "$SB/badgit.XXXXXX")"; local real; real="$(command -v git)"
  printf '#!/bin/sh\nfor a in "$@"; do case "$a" in ls-tree|cat-file) echo "fatal: bad object" >&2; exit 128;; esac; done\nexec %s "$@"\n' "$real" > "$bin/git"
  chmod +x "$bin/git"
  local code=0 out; out="$(cd "$SB" && PATH="$bin:$PATH" bash .claude/tdd/kit.sh task t1 2>&1)" || code=$?
  assert_eq 1 "$code"
  assert_contains "$out" "ask the human"
  assert_contains "$(kit status)" "task=other"
}

test_task_switch_refused_when_strict_list_is_unreadable() {
  _rstrict_at3; kit task other >/dev/null
  rm "$SB/.claude/tdd/state/strict-tasks"; mkdir "$SB/.claude/tdd/state/strict-tasks"
  assert_exit 1 kit task t1
  assert_contains "$(kit status)" "task=other"
}

test_non_strict_task_switch_back_still_starts_at_step_1() {
  sandbox_new; echo a > "$SB/src/a.ts"; sandbox_commit; kit task t1 >/dev/null
  make_snapshot t1 01 1; kit step 2 >/dev/null; make_snapshot t1 02 2; kit step 3 >/dev/null; sandbox_commit
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=1"
}

test_resumed_task_cannot_go_below_its_floor() {
  _rstrict_at3; kit task other >/dev/null; kit task t1 >/dev/null
  assert_exit 1 kit step 2
  assert_exit 1 kit step 1
  assert_contains "$(kit status)" "step=3"
}

test_resume_records_step_head_and_logs_step_start() {
  _rstrict_at3; kit task other >/dev/null
  local before; before="$(jq -s 'length' "$(_alog)")"
  kit task t1 >/dev/null
  assert_eq "$(git -C "$SB" rev-parse HEAD)" "$(_st step_head)"
  assert_eq "step_start t1 3" "$(tail -n 1 "$(_alog)" | jq -r '"\(.event) \(.task) \(.step)"')"
  assert_eq $((before + 1)) "$(jq -s 'length' "$(_alog)")"
  local started now; started="$(_st step_started)"; now="$(date +%s)"
  [ $((now - started)) -le 5 ] || { echo "step_started too old"; return 1; }
}

test_resume_clears_per_task_flags() {
  _rstrict_at3; kit suggest-strict "why" >/dev/null
  local s="$SB/.claude/tdd/state"; echo sig > "$s/last_sig"; : > "$s/src_edited"; : > "$s/cycle_impl"; echo 2 > "$s/attempts"
  kit task other >/dev/null; echo 2 > "$s/attempts"; kit suggest-strict "why" >/dev/null; echo sig > "$s/last_sig"; : > "$s/src_edited"; : > "$s/cycle_impl"
  kit task t1 >/dev/null 2>&1 || true   # 'other' has attempts: switching to another id is still allowed
  assert_contains "$(kit status)" "task=t1"
  assert_eq 0 "$(_st attempts)"
  assert_no_file "$s/suggested-strict"; assert_no_file "$s/last_sig"; assert_no_file "$s/src_edited"; assert_no_file "$s/cycle_impl"
}

test_resume_at_step_2_logs_step_start_but_step_1_does_not() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit; rm -f "$(_alog)"
  kit task other >/dev/null; kit task t1 >/dev/null
  assert_contains "$(kit status)" "step=2"
  assert_eq "step_start t1 2" "$(tail -n 1 "$(_alog)" | jq -r '"\(.event) \(.task) \(.step)"')"
}

test_resumed_strict_task_needs_a_fresh_read_receipt_at_the_gate() {
  _rstrict_at3
  hook_read docs/reacause/t1/02-snapshot-backend.md >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
  kit task other >/dev/null
  sleep 1
  kit task t1 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "Read docs/reacause/t1/02-snapshot-backend.md before acting on step 3"
  hook_read docs/reacause/t1/02-snapshot-backend.md >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
}

test_strict_same_id_restart_still_refused_after_resume() {
  _rstrict_at3; kit task other >/dev/null; kit task t1 >/dev/null
  assert_exit 1 kit task t1
  assert_contains "$(kit status)" "step=3"
}

# Band upper edge: audit = snap+2 refuses.
test_resume_refused_when_audit_is_two_steps_ahead_of_snapshots() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit; kit step 4 >/dev/null   # snap 2, audit 4
  kit task other >/dev/null
  local out; out="$(kit task t1)" && { echo "expected refusal"; return 1; }
  assert_contains "$out" "snapshots say step 2"; assert_contains "$out" "audit says step 4"
  assert_contains "$(kit status)" "task=other"
}

test_resume_at_the_largest_step_and_refuses_beyond_it() {
  _rstrict; make_snapshot t1 01 999999998; sandbox_commit; rm -f "$(_alog)"
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=999999999"
  _rstrict; make_snapshot t1 01 999999999; sandbox_commit; rm -f "$(_alog)"
  kit task other >/dev/null
  assert_exit 1 kit task t1
  assert_contains "$(kit status)" "task=other"
}

test_resume_takes_the_highest_step_not_the_last_record() {
  _rstrict; make_snapshot t1 01 3; make_snapshot t1 02 2; sandbox_commit; rm -f "$(_alog)"
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=4"
}

test_resume_refused_on_empty_step_in_sole_audit_event() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit
  printf '%s\n' '{"ts":1,"task":"t1","step":"","event":"step_start","path":""}' > "$(_alog)"
  kit task other >/dev/null
  assert_exit 1 kit task t1
  assert_contains "$(kit status)" "task=other"
}

test_resume_refused_on_missing_step_in_audit_event() {
  _rstrict; make_snapshot t1 01 1; sandbox_commit
  printf '%s\n' '{"ts":1,"task":"t1","event":"step_start","path":""}' > "$(_alog)"
  kit task other >/dev/null
  assert_exit 1 kit task t1
}

test_task_switch_refused_when_strict_list_is_a_fifo() {
  _rstrict_at3; kit task other >/dev/null
  rm "$SB/.claude/tdd/state/strict-tasks"; mkfifo "$SB/.claude/tdd/state/strict-tasks"
  local code=0; (cd "$SB" && timeout 5 bash .claude/tdd/kit.sh task t1) >/dev/null 2>&1 || code=$?
  assert_eq 1 "$code"
  code=0; (cd "$SB" && timeout 5 bash .claude/tdd/kit.sh task other) >/dev/null 2>&1 || code=$?
  assert_eq 1 "$code"
  rm "$SB/.claude/tdd/state/strict-tasks"
  assert_contains "$(kit status)" "task=other"
}

# Kit installed in a subdirectory of the git repository: HEAD records are still read.
test_resume_reads_head_records_when_kit_is_in_a_subdirectory() {
  sandbox_new
  local top="$SB" f; mkdir "$top/sub"
  for f in .claude src fake-tests.sh .fake-result; do mv "$top/$f" "$top/sub/$f"; done
  SB="$top/sub"; export SB CLAUDE_PROJECT_DIR="$SB" TEST_CMD="$SB/fake-tests.sh"
  echo a > "$SB/src/a.ts"; sandbox_commit
  kit task t1 >/dev/null; kit strict add t1 >/dev/null
  make_snapshot t1 01 1; make_snapshot t1 02 2; sandbox_commit
  rm -r "$SB/docs/reacause/t1"; rm -f "$(_alog)"
  kit task other >/dev/null
  assert_exit 0 kit task t1
  assert_contains "$(kit status)" "step=3"
}

# Documented human reset of a strict task: strict remove, task, strict add.
test_human_reset_procedure_restarts_a_strict_task_at_step_1() {
  _rstrict_at3
  assert_exit 1 kit task t1
  assert_contains "$(kit task t1)" "ask the human to reset it"
  kit strict remove t1 >/dev/null
  assert_exit 0 kit task t1
  kit strict add t1 >/dev/null
  assert_contains "$(kit status)" "task=t1"
  assert_contains "$(kit status)" "step=1"
  assert_contains "$(kit status)" "strict=yes"
}

test_human_reset_procedure_with_attempts_used_needs_clear_escalation_first() {
  _rstrict_at3; echo 2 > "$SB/.claude/tdd/state/attempts"
  kit strict remove t1 >/dev/null
  assert_exit 1 kit task t1
  kit clear-escalation >/dev/null
  assert_exit 0 kit task t1
  kit strict add t1 >/dev/null
  assert_contains "$(kit status)" "step=1"
  assert_contains "$(kit status)" "strict=yes"
}
