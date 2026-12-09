#!/usr/bin/env bash
# Reacause audit report (audit-report.sh): gate coverage, bypass, snapshot use, evidence, unverified.

_alog() { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
_ev() { # _ev <event> <task> <step>
  mkdir -p "$SB/.claude/tdd/state"
  jq -nc --arg e "$1" --arg t "$2" --argjson s "$3" '{ts:1,task:$t,step:$s,event:$e,path:""}' >> "$(_alog)"
}
_report() { (cd "$SB" && bash .claude/tdd/reacause/audit-report.sh "$@"); }
_line() { echo "$1" | grep "^$2:"; }
_rec() { echo "$SB/docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }
# _sedi <file> <sed args...>
_sedi() { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }

test_coverage_and_bypass() {
  sandbox_new
  _ev snapshot_written t1 2
  out="$(_report)"
  assert_contains "$out" "gate_coverage: 0/1 (0%)"
  assert_contains "$out" "gate_bypass: 1"
  _ev gate_pass t1 2
  out="$(_report)"
  assert_contains "$out" "gate_coverage: 1/1 (100%)"
  assert_contains "$out" "gate_bypass: 0"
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
  sandbox_new
  _ev snapshot_written t1 2; _ev gate_pass t1 2
  echo "not json" >> "$(_alog)"
  printf '{"ts":1,"task":"t1","step":' >> "$(_alog)"
  echo >> "$(_alog)"
  printf '{"ts":1,"task":"t1","step":"abc","event":"snapshot_written"}\n{"ts":1,"task":"t1","step":1e999,"event":"snapshot_written"}\n{"ts":1,"task":"../x","step":2,"event":"snapshot_written"}\n' >> "$(_alog)"
  code=0; out="$(_report)" || code=$?
  assert_eq 0 "$code"
  assert_eq 5 "$(echo "$out" | wc -l | tr -d ' ')"
  assert_contains "$out" "gate_coverage: 1/2 (50%)"
  assert_contains "$out" "gate_bypass: 1"
  assert_contains "$out" "snapshot_use: none"
  assert_contains "$out" "evidence: observed=0 assumed=0"
  assert_contains "$out" "unverified: none"
}

test_report_filters_by_task() {
  sandbox_new
  _ev snapshot_written t1 2; _ev snapshot_written t2 2; _ev gate_pass t2 2; _ev snapshot_written t2 3
  out="$(_report t2)"
  assert_contains "$out" "gate_coverage: 1/2 (50%)"
  assert_contains "$out" "gate_bypass: 1"
  out="$(_report t1)"
  assert_contains "$out" "gate_coverage: 0/1 (0%)"
  assert_contains "$out" "gate_bypass: 1"
}
