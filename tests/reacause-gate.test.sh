#!/usr/bin/env bash
# Strict-task gate (reacause-gate.sh -> gate-check.sh) and append-only Reacause records (gate-edits.sh).

_log()   { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
_snap()  { echo "docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }
_sed()   { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }
_strict() { sandbox_new; sandbox_commit; kit task t1 >/dev/null; kit strict add t1 >/dev/null; }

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
