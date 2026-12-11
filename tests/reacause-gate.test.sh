#!/usr/bin/env bash
# Strict-task gate (reacause-gate.sh -> gate-check.sh) and append-only Reacause records (gate-edits.sh).

_log()   { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
_snap()  { echo "docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }
_sed()   { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }
# Strict task t1 at step 1, with src/a.ts committed (snapshot Files must exist at Code-ref).
_strict() { sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit; kit task t1 >/dev/null; kit strict add t1 >/dev/null; }

test_non_strict_task_passes_without_snapshots() {
  sandbox_new; sandbox_commit; kit task t1 >/dev/null; kit step 2 >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
}

test_strict_step1_passes_without_snapshot() {
  _strict
  assert_eq 0 "$(hook_gate src/a.ts)"
}

test_strict_step2_blocks_without_previous_snapshot() {
  _strict; kit step 2 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "no snapshot for step 1"
  assert_eq gate_block "$(tail -n 1 "$(_log)" | jq -r .event)"
}

test_strict_step2_blocks_until_snapshot_is_read() {
  _strict; make_snapshot t1 01 1; kit step 2 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "Read docs/reacause/t1/01-snapshot-backend.md before acting on step 2"
  assert_contains "$(last_err)" "audit log has no matching read event"
  hook_read docs/reacause/t1/01-snapshot-backend.md >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
  assert_eq gate_pass "$(tail -n 1 "$(_log)" | jq -r .event)"
}

test_read_before_step_start_does_not_count() {
  _strict; make_snapshot t1 01 1
  hook_read "$(_snap t1 01)" >/dev/null
  sleep 1; kit step 2 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "Read $(_snap t1 01) before acting on step 2"
}

test_superseding_snapshot_wins() {
  _strict; make_snapshot t1 01 1; make_snapshot t1 02 1; kit step 2 >/dev/null
  hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "02-snapshot-backend.md"
  hook_read "$(_snap t1 02)" >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
}

test_stale_snapshot_blocks() {
  _strict; make_snapshot t1 01 1 backend src/a.ts
  echo "changed" > "$SB/src/a.ts"; sandbox_commit
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "stale"
}

test_unknown_code_ref_is_stale_not_crash() {
  _strict; make_snapshot t1 01 1
  _sed "$SB/$(_snap t1 01)" 's/^Code-ref: .*/Code-ref: 0000000000000000000000000000000000000000/'
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "stale"
  assert_not_contains "$(last_err)" "aborted"
}

test_gate_exempts_reacause_records() {
  _strict; kit step 2 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)" "precondition: gate is blocking"
  assert_eq 0 "$(hook_gate docs/reacause/t1/02-snapshot-backend.md)"
}

test_gate_exemption_cannot_be_escaped_with_dotdot() {
  _strict; kit step 2 >/dev/null
  assert_eq 2 "$(hook_gate docs/reacause/../src/a.ts)"
}

test_existing_record_is_append_only() {
  _strict; make_snapshot t1 01 1
  assert_eq 2 "$(hook_edit docs/reacause/t1/01-snapshot-backend.md)"
  assert_contains "$(last_err)" "append-only"
  assert_eq 0 "$(hook_edit docs/reacause/t1/02-snapshot-backend.md)"
}

# Raw hook call with an arbitrary file_path string (may contain newlines).
_raw_hook() {
  local hook="$1" path="$2" code=0
  jq -n --arg f "$path" '{tool_name:"Write",tool_input:{file_path:$f,content:"x"}}' \
    | bash "$SB/.claude/hooks/$hook" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

test_newline_path_cannot_claim_gate_exemption() {
  _strict; kit step 2 >/dev/null
  assert_eq 2 "$(_raw_hook reacause-gate.sh "$SB/docs/reacause/t1/x"$'\n'"/../../../../src/a.ts")"
  assert_contains "$(last_err)" "control character"
}

test_newline_path_cannot_escape_append_only() {
  _strict; make_snapshot t1 01 1
  assert_eq 2 "$(_raw_hook gate-edits.sh "$SB/src/x"$'\n'"/../../docs/reacause/t1/01-snapshot-backend.md")"
  assert_contains "$(last_err)" "control character"
}

test_single_digit_record_is_append_only() {
  _strict; make_snapshot t1 5 1
  assert_eq 2 "$(hook_edit docs/reacause/t1/5-snapshot-backend.md)"
  assert_contains "$(last_err)" "append-only"
}

test_files_missing_at_code_ref_is_stale() {
  _strict; make_snapshot t1 01 1 backend nope/missing.ts
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "stale"
  assert_contains "$(last_err)" "nope/missing.ts"
}

_state() { printf '%s' "$2" > "$SB/.claude/tdd/state/$1"; }

test_overflowing_step_in_state_blocks_strict_task() {
  _strict; kit step 3 >/dev/null
  _state step 18446744073709551617
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "invalid step"
}

test_non_numeric_step_in_state_blocks_strict_task() {
  _strict; _state step abc
  assert_eq 2 "$(hook_gate src/a.ts)"
  _state step 02
  assert_eq 2 "$(hook_gate src/a.ts)"
}

test_overflowing_step_started_blocks() {
  _strict; make_snapshot t1 01 1; kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)" "precondition: gate passes"
  _state step_started 99999999999999999999999
  assert_eq 2 "$(hook_gate src/a.ts)"
  _state step_started abc
  assert_eq 2 "$(hook_gate src/a.ts)"
}

test_overflowing_record_number_blocks() {
  _strict; make_snapshot t1 01 1; make_snapshot t1 18446744073709551617 1; kit step 2 >/dev/null
  hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
}

test_dash_task_id_is_checked_when_strict() {
  sandbox_new; echo a > "$SB/src/a.ts"; sandbox_commit; kit strict add - >/dev/null
  _state step 2
  assert_eq 2 "$(hook_gate src/a.ts)" "no task set (task '-') but '-' is strict"
}

# I2: governance and path rules must apply to the canonical path, not the raw string.
test_non_canonical_governance_paths_are_blocked() {
  sandbox_new; local p
  for p in ".claude//tdd/state/strict-tasks" "docs/../.claude/tdd/state/strict-tasks" "docs/../docs/kit/STRICT.md" \
           ".claude/./settings.json" ".claude/./hooks/gate-edits.sh" "./.claude/tdd/kit.sh" "x/../.github/CODEOWNERS" \
           "docs//kit/rules.md"; do
    assert_eq 2 "$(hook_edit "$p")" "$p"
  done
  # an absolute path that leaves the root and comes back in
  assert_eq 2 "$(_raw_hook gate-edits.sh "$SB/../${SB##*/}/.claude/settings.json")" "root/../root"
}

test_non_canonical_protected_and_adr_paths_are_checked() {
  sandbox_new; kit task t1 >/dev/null
  assert_eq 2 "$(hook_edit docs/./architecture/snapshot.md)"
  assert_eq 2 "$(hook_edit x/../docs/business-rules.md)"
  assert_eq 2 "$(hook_edit "docs//adr/001-x.md" "Status: Accepted")"
  mkdir -p "$SB/docs/adr"; printf 'Status: Accepted\n' > "$SB/docs/adr/002-y.md"
  assert_eq 2 "$(hook_edit "docs/./adr/002-y.md" "Status: Proposed")"
}

# I3: the gate must not accept a record the validator rejects, nor fall back to an older valid one.
test_invalid_snapshot_blocks_even_after_read() {
  _strict
  mkdir -p "$SB/docs/reacause/t1"
  printf 'Step: 1\nCode-ref: %s\nFiles: src/a.ts\n' "$(git -C "$SB" rev-parse HEAD)" > "$SB/$(_snap t1 01)"
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "not a valid snapshot"
}

test_invalid_newest_snapshot_does_not_fall_back_to_older_valid_one() {
  _strict; make_snapshot t1 01 1
  printf 'Step: 1\nCode-ref: %s\nFiles: src/a.ts\n' "$(git -C "$SB" rev-parse HEAD)" > "$SB/$(_snap t1 02)"
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null; hook_read "$(_snap t1 02)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "02-snapshot-backend.md"
}

# I4 / R10: staleness is judged at the step's start commit, so a commit during the step does not lock it out.
test_mid_step_commit_does_not_make_snapshot_stale() {
  _strict; make_snapshot t1 01 1; sandbox_commit
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)" "precondition"
  echo "changed" > "$SB/src/a.ts"; sandbox_commit
  assert_eq 0 "$(hook_gate src/b.ts)"
}

test_commit_before_step_start_still_makes_snapshot_stale() {
  _strict; make_snapshot t1 01 1; sandbox_commit
  echo "changed" > "$SB/src/a.ts"; sandbox_commit
  kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "stale"
}

test_step_records_step_head() {
  _strict; kit step 2 >/dev/null
  assert_eq "$(git -C "$SB" rev-parse HEAD)" "$(cat "$SB/.claude/tdd/state/step_head")"
  assert_eq "$(git -C "$SB" rev-parse HEAD)" "$(kit task t2 >/dev/null; cat "$SB/.claude/tdd/state/step_head")" "task records it too"
}

test_missing_or_unknown_step_head_blocks() {
  _strict; make_snapshot t1 01 1; kit step 2 >/dev/null; hook_read "$(_snap t1 01)" >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)" "precondition"
  rm -f "$SB/.claude/tdd/state/step_head"
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "kit.sh step 2"
  _state step_head 0000000000000000000000000000000000000000
  assert_eq 2 "$(hook_gate src/a.ts)"
  _state step_head "not a sha"
  assert_eq 2 "$(hook_gate src/a.ts)"
}

test_snapshot_newer_than_step_start_passes_after_restating_the_step() {
  _strict; make_snapshot t1 01 1; sandbox_commit; kit step 2 >/dev/null
  echo "changed" > "$SB/src/a.ts"; sandbox_commit
  make_snapshot t1 02 1; hook_read "$(_snap t1 02)" >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  assert_contains "$(last_err)" "kit.sh step 2 again"
  kit step 2 >/dev/null; hook_read "$(_snap t1 02)" >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
}
