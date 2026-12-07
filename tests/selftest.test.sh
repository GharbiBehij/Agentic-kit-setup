#!/usr/bin/env bash
# Self-test of the test harness itself: if these fail, no other result can be trusted.

test_assert_eq_passes() {
  assert_eq "a" "a"
}

test_assert_eq_detects_mismatch() {
  assert_exit 1 assert_eq "a" "b"
}

test_assert_exit_checks_code() {
  assert_exit 2 bash -c 'exit 2'
}

test_assert_contains() {
  assert_contains "hello world" "world"
  assert_exit 1 assert_contains "hello" "nope"
}

test_sandbox_creates_git_repo() {
  sandbox_new
  assert_file "$SB/.git/HEAD"
  assert_eq "$SB" "$CLAUDE_PROJECT_DIR"
}

test_fake_runner_outputs() {
  sandbox_new
  fake_tests fail1
  local out code=0
  out="$(cd "$SB" && ./fake-tests.sh 2>&1)" || code=$?
  assert_eq 1 "$code"
  assert_contains "$out" "Expected: false Received: true"
  fake_tests pass
  assert_exit 0 bash -c "cd '$SB' && ./fake-tests.sh"
}
