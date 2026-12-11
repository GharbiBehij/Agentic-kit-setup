#!/usr/bin/env bash
# Reacause audit report (audit-report.sh): gate coverage, bypass, snapshot use, evidence, unverified.

_alog() { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
_ev() { # _ev <event> <task> <step>
  mkdir -p "$SB/.claude/tdd/state"
  jq -nc --arg e "$1" --arg t "$2" --argjson s "$3" '{ts:1,task:$t,step:$s,event:$e,path:""}' >> "$(_alog)"
}
_strictl() { mkdir -p "$SB/.claude/tdd/state"; printf '%s\n' "$@" >> "$SB/.claude/tdd/state/strict-tasks"; }
_report() { (cd "$SB" && bash .claude/tdd/reacause/audit-report.sh "$@"); }
_line() { echo "$1" | grep "^$2:"; }
_rec() { echo "$SB/docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }
# _sedi <file> <sed args...>
_sedi() { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }

test_coverage_and_bypass() {
  sandbox_new; _strictl t1
  _ev step_start t1 2
  out="$(_report)"
  assert_eq "gate_coverage: 0/0 (n/a) no_action=1" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 0" "$(_line "$out" gate_bypass)"
  _ev gate_block t1 2
  out="$(_report)"
  assert_eq "gate_coverage: 0/1 (0%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 1" "$(_line "$out" gate_bypass)"
  _ev gate_pass t1 2
  out="$(_report)"
  assert_eq "gate_coverage: 1/1 (100%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 0" "$(_line "$out" gate_bypass)"
}

# I6: only tasks on the strict list are measured.
test_non_strict_task_is_not_counted() {
  sandbox_new; _strictl t9
  _ev step_start t2 2; _ev snapshot_written t2 2; _ev gate_block t2 2
  out="$(_report)"
  assert_eq "gate_coverage: 0/0 (n/a) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 0" "$(_line "$out" gate_bypass)"
  assert_eq "gate_coverage: 0/0 (n/a) no_action=0" "$(_line "$(_report t2)" gate_coverage)"
}

# I6: a strict step that only writes its snapshot (docs/reacause/ is not gated) is not a bypass.
test_step_without_gated_edit_is_no_action() {
  sandbox_new; _strictl t1
  _ev step_start t1 2; _ev snapshot_written t1 2
  _ev step_start t1 3; _ev gate_pass t1 3
  out="$(_report t1)"
  assert_eq "gate_coverage: 1/1 (100%) no_action=1" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 0" "$(_line "$out" gate_bypass)"
}

# I6: a strict task with no step events (never stepped, or left with kit.sh task <other>) is n/a, not 100%.
test_strict_task_without_step_events_is_not_reported_as_full_coverage() {
  sandbox_new; _strictl t1
  _ev snapshot_written t1 2; _ev gate_pass t1 2   # gate events without a step_start are not steps
  out="$(_report t1)"
  assert_eq "gate_coverage: 0/0 (n/a) no_action=0" "$(_line "$out" gate_coverage)"
  assert_not_contains "$out" "100%"
}

test_unreadable_strict_list_fails_closed() {
  sandbox_new; _ev step_start t1 2; _ev gate_pass t1 2
  mkdir -p "$SB/.claude/tdd/state/strict-tasks"
  code=0; out="$(_report 2>"$SB/.rep-err")" || code=$?
  assert_eq 1 "$code"
  assert_not_contains "$out" "gate_coverage"
  assert_contains "$(cat "$SB/.rep-err")" "strict"
}

test_snapshot_use_counts() {
  sandbox_new; sandbox_commit
  make_snapshot t1 01 1; make_snapshot t1 02 2; make_snapshot t1 03 3
  for nn in 02 03; do
    _sedi "$(_rec t1 $nn)" 's|^## Uses$|## Uses\n- t1/01 — x|'
  done
  assert_contains "$(_report)" "snapshot_use: t1/01=2"
}

test_evidence_counts() {
  sandbox_new; sandbox_commit
  make_snapshot t1 01 1 backend src/a.ts
  make_snapshot t1 02 2 backend src/b.ts
  _sedi "$(_rec t1 02)" 's|^## Assumed$|- [source: src/b.ts] second observed\n\n## Assumed|'
  assert_contains "$(_report)" "evidence: observed=3 assumed=2"
}

test_unverified_lists_snapshots() {
  sandbox_new; sandbox_commit
  make_snapshot t1 01 1; make_snapshot t1 02 2
  assert_contains "$(_report)" "unverified: t1/01 t1/02"
  _sedi "$(_rec t1 02)" 's|^## Assumed$|- [source: src/a.ts] confirmed (verifies: t1/01)\n\n## Assumed|'
  assert_contains "$(_report)" "unverified: t1/02"
  _sedi "$(_rec t1 02)" 's|^- the caller validates input.*$||'
  assert_contains "$(_report)" "unverified: none"
}

test_corrupt_log_lines_are_skipped() {
  sandbox_new; _strictl t1
  _ev step_start t1 2; _ev gate_pass t1 2; _ev step_start t1 3; _ev gate_block t1 3
  echo "not json" >> "$(_alog)"
  printf '{"ts":1,"task":"t1","step":' >> "$(_alog)"
  echo >> "$(_alog)"
  printf '{"ts":1,"task":"t1","step":"abc","event":"step_start"}\n{"ts":1,"task":"t1","step":1e999,"event":"step_start"}\n{"ts":1,"task":"../x","step":2,"event":"step_start"}\n{"ts":1,"task":"t1","step":4.5,"event":"step_start"}\n' >> "$(_alog)"
  code=0; out="$(_report)" || code=$?
  assert_eq 0 "$code"
  assert_eq 5 "$(echo "$out" | wc -l | tr -d ' ')"
  assert_eq "gate_coverage: 1/2 (50%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 1" "$(_line "$out" gate_bypass)"
  assert_contains "$out" "snapshot_use: none"
  assert_contains "$out" "evidence: observed=0 assumed=0"
  assert_contains "$out" "unverified: none"
}

test_report_filters_by_task() {
  sandbox_new; _strictl t1 t2
  _ev step_start t1 2; _ev gate_block t1 2
  _ev step_start t2 2; _ev gate_pass t2 2; _ev step_start t2 3; _ev gate_block t2 3
  out="$(_report t2)"
  assert_eq "gate_coverage: 1/2 (50%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 1" "$(_line "$out" gate_bypass)"
  out="$(_report t1)"
  assert_eq "gate_coverage: 0/1 (0%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 1" "$(_line "$out" gate_bypass)"
  out="$(_report)"
  assert_eq "gate_coverage: 1/3 (33%) no_action=0" "$(_line "$out" gate_coverage)"
  assert_eq "gate_bypass: 2" "$(_line "$out" gate_bypass)"
}

# --- Fail closed: a broken environment must never look like a clean audit. ---

test_missing_jq_fails_closed() {
  sandbox_new; _strictl t1
  _ev step_start t1 2; _ev gate_pass t1 2
  bin="$(mktemp -d "$SB/nojq.XXXXXX")"
  for tool in bash dirname mkdir cat git awk sort printf date rm; do
    p="$(command -v "$tool" 2>/dev/null)" && [ -x "$p" ] && ln -s "$p" "$bin/$tool"
  done
  code=0; out="$(cd "$SB" && PATH="$bin" "$bin/bash" .claude/tdd/reacause/audit-report.sh 2>"$SB/.rep-err")" || code=$?
  [ "$code" -ne 0 ] || { echo "expected non-zero exit without jq, got 0"; return 1; }
  assert_not_contains "$out" "(100%)"
  assert_not_contains "$out" "gate_coverage"
  assert_contains "$(cat "$SB/.rep-err")" "jq"
}

test_unreadable_log_fails_closed() {
  sandbox_new; _strictl t1
  _ev step_start t1 2; _ev gate_pass t1 2
  chmod 000 "$(_alog)"
  # As root, chmod 000 does not stop reads: skip the permission case there (the directory case below still runs).
  if [ ! -r "$(_alog)" ]; then
    code=0; out="$(_report 2>/dev/null)" || code=$?
    [ "$code" -ne 0 ] || { echo "expected non-zero exit for an unreadable log, got 0"; return 1; }
    assert_not_contains "$out" "(100%)"
  fi
  chmod 600 "$(_alog)"; rm -f "$(_alog)"
  # An existing log that is not a readable regular file (here a directory) fails regardless of privileges.
  mkdir "$(_alog)"
  code=0; out="$(_report 2>"$SB/.rep-err")" || code=$?
  [ "$code" -ne 0 ] || { echo "expected non-zero exit when the log is a directory, got 0"; return 1; }
  assert_not_contains "$out" "(100%)"
  assert_contains "$(cat "$SB/.rep-err")" "cannot be read"
}

test_missing_log_is_no_events() {
  sandbox_new
  code=0; out="$(_report)" || code=$?
  assert_eq 0 "$code"
  assert_eq "gate_coverage: 0/0 (n/a) no_action=0" "$(_line "$out" gate_coverage)"
}

# --- Hostile and odd records. ---

test_hostile_records_are_counted_safely() {
  sandbox_new; sandbox_commit
  big=99999999999999999999999
  make_snapshot t1 01 1
  make_snapshot t1 02 2
  # 02 has neither "## Observed" nor "## Assumed": it must count as zero, not crash.
  printf 'Type: snapshot\nTask: t1\nStep: 2\n\n## Cause\nonly a cause\n\n## Uses\n' > "$(_rec t1 02)"
  make_snapshot t1 $big 3
  make_snapshot t1 03 3
  # 03 verifies itself (excluded) and a snapshot of ANOTHER task (ignored).
  _sedi "$(_rec t1 03)" 's|^## Assumed$|- [source: src/a.ts] self (verifies: t1/03) other (verifies: t2/01)\n\n## Assumed|'
  make_snapshot t2 01 1
  code=0; out="$(_report)" || code=$?
  assert_eq 0 "$code"
  assert_eq 5 "$(echo "$out" | wc -l | tr -d ' ')"
  assert_eq "snapshot_use: none" "$(_line "$out" snapshot_use)"
  # observed: t1/01 1 + t1/02 0 + t1/big 1 + t1/03 2 + t2/01 1; assumed: t1/01, t1/big, t1/03, t2/01 (02 has none)
  assert_eq "evidence: observed=5 assumed=4" "$(_line "$out" evidence)"
  assert_eq "unverified: t1/01 t1/03 t1/$big t2/01" "$(_line "$out" unverified)"
}

test_records_filter_by_task() {
  sandbox_new; sandbox_commit
  make_snapshot t1 01 1; make_snapshot t1 02 2
  make_snapshot t2 01 1; make_snapshot t2 02 2
  _sedi "$(_rec t1 02)" 's|^## Uses$|## Uses\n- t1/01 — x|'
  _sedi "$(_rec t2 02)" 's|^## Uses$|## Uses\n- t2/01 — y|'
  _sedi "$(_rec t2 02)" 's|^## Assumed$|- [source: src/a.ts] confirmed (verifies: t2/01)\n\n## Assumed|'
  out="$(_report t2)"
  assert_eq "snapshot_use: t2/01=1" "$(_line "$out" snapshot_use)"
  assert_eq "evidence: observed=3 assumed=2" "$(_line "$out" evidence)"
  assert_eq "unverified: t2/02" "$(_line "$out" unverified)"
  out="$(_report t1)"
  assert_eq "snapshot_use: t1/01=1" "$(_line "$out" snapshot_use)"
  assert_eq "evidence: observed=2 assumed=2" "$(_line "$out" evidence)"
  assert_eq "unverified: t1/01 t1/02" "$(_line "$out" unverified)"
  out="$(_report)"
  assert_eq "snapshot_use: t1/01=1 t2/01=1" "$(_line "$out" snapshot_use)"
  assert_eq "evidence: observed=5 assumed=4" "$(_line "$out" evidence)"
  assert_eq "unverified: t1/01 t1/02 t2/02" "$(_line "$out" unverified)"
}
