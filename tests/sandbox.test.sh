#!/usr/bin/env bash
test_sandbox_installs_v1_kit() { sandbox_new; assert_file "$SB/.claude/tdd/kit.sh"; assert_contains "$(kit status)" "pipeline=A"; }
test_tdd_gate_blocks_src_edit_until_red() {
  sandbox_new; kit task t1 >/dev/null
  assert_eq 2 "$(hook_edit src/a.ts)"
  fake_tests fail1; run_tests src/a.spec.ts >/dev/null || true
  assert_eq 0 "$(hook_edit src/a.ts)"
}
