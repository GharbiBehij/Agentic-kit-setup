#!/usr/bin/env bash
# Reacause snapshots: wiring (settings, governance regex, skill) and one strict flow end to end.

SETTINGS="$REPO_DIR/skills/agentic-kit-setup/assets/settings.hooks.json"
ASSETS="$REPO_DIR/skills/agentic-kit-setup/assets"

# Commands wired for a hook event + matcher, one per line.
_cmds() { jq -r --arg e "$1" --arg m "$2" '.hooks[$e][] | select(.matcher == $m) | .hooks[].command' "$SETTINGS"; }

test_settings_wire_reacause_hooks() {
  local edit_m="Edit|Write|MultiEdit|NotebookEdit" cmd script
  # The Reacause gate runs inside gate-edits.sh (once, before any TDD flag), not as a parallel hook:
  # gate-edits.sh is wired exactly once and calls reacause-gate.sh; reacause-gate.sh is not wired again.
  assert_eq 1 "$(_cmds PreToolUse "$edit_m" | grep -c 'gate-edits\.sh')"
  assert_not_contains "$(jq -r '.. | .command? // empty' "$SETTINGS")" "reacause-gate.sh"
  assert_contains "$(grep -v '^[[:space:]]*#' "$ASSETS/hooks/gate-edits.sh")" "reacause-gate.sh"
  assert_contains "$(_cmds PostToolUse Read)" "log-reads.sh"
  assert_contains "$(_cmds PostToolUse Write)" "check-snapshot.sh"
  # every wired script exists in assets/hooks
  while IFS= read -r cmd; do
    script="${cmd##*/}"
    assert_file "$ASSETS/hooks/$script"
  done < <(jq -r '.. | .command? // empty' "$SETTINGS")
}

test_governance_covers_strict_md() {
  # shellcheck source=/dev/null
  source "$ASSETS/tdd/config.sh"
  [[ "docs/kit/STRICT.md" =~ $GOVERNANCE_REGEX ]]
  [[ ".github/CODEOWNERS" =~ $GOVERNANCE_REGEX ]]
}

test_governance_covers_rules_md() {
  # shellcheck source=/dev/null
  source "$ASSETS/tdd/config.sh"
  [[ "docs/kit/rules.md" =~ $GOVERNANCE_REGEX ]]
  ! [[ "docs/kit/rules.md.bak" =~ $GOVERNANCE_REGEX ]]
  sandbox_new
  assert_eq 2 "$(hook_edit docs/kit/rules.md)"
  assert_contains "$(last_err)" "governance"
}

test_reacause_skill_documents_protocol() {
  local f="$REPO_DIR/skills/reacause-snapshot/SKILL.md" w
  assert_file "$f"
  for w in "Observed" "Assumed" "Uses" "memory: project" "200 lines" "Handoff test" "INDEX.md" "kit.sh step"; do
    assert_contains "$(cat "$f")" "$w"
  done
}

test_strict_flow_end_to_end() {
  sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit
  kit task t1 >/dev/null; kit strict add t1 >/dev/null
  make_snapshot t1 01 1; kit step 2 >/dev/null
  # blocked until the previous snapshot is read
  assert_eq 2 "$(hook_gate src/a.ts)"
  hook_read docs/reacause/t1/01-snapshot-backend.md >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
  # the step-2 snapshot is validated on write; step 3 is then gated on it
  make_snapshot t1 02 2
  assert_eq 0 "$(hook_post_write docs/reacause/t1/02-snapshot-backend.md)"
  kit step 3 >/dev/null
  assert_eq 2 "$(hook_gate src/a.ts)"
  hook_read docs/reacause/t1/02-snapshot-backend.md >/dev/null
  assert_eq 0 "$(hook_gate src/a.ts)"
  local report; report="$(bash "$SB/.claude/tdd/reacause/audit-report.sh" t1)"
  assert_eq "gate_bypass: 0" "$(grep '^gate_bypass:' <<<"$report")"
  assert_eq "gate_coverage: 2/2 (100%) no_action=0" "$(grep '^gate_coverage:' <<<"$report")"
}

test_docs_state_strict_list_is_per_working_copy_and_human_only() {
  local r="$ASSETS/templates/docs/kit/rules.md" f
  for f in "$REPO_DIR/skills/reacause-snapshot/SKILL.md" "$REPO_DIR/README.md" "$REPO_DIR/skills/agentic-kit-setup/SKILL.md"; do
    assert_contains "$(cat "$f")" "per working copy"
    assert_contains "$(grep 'per working copy' "$f")" "human must run \`kit.sh strict add"
  done
  assert_contains "$(grep '^| `strict add' "$r")" "kit.sh strict add"
  assert_contains "$(grep '^| `governance`' "$r")" "docs/kit/STRICT.md"
}

# Run every PreToolUse command wired for edits in settings.hooks.json, as Claude Code does (all of them run,
# whatever the others return). Prints 2 if any blocked, else the highest other exit code.
_settings_edit() {
  local payload cmd code worst=0
  payload="$(jq -n --arg f "$SB/$1" '{tool_name:"Write",tool_input:{file_path:$f,content:"x"}}')"
  : > "$SB/.last-err"
  while IFS= read -r cmd; do
    code=0
    printf '%s' "$payload" | CLAUDE_PROJECT_DIR="$SB" bash -c "$cmd" >/dev/null 2>>"$SB/.last-err" || code=$?
    if [ "$code" -eq 2 ]; then worst=2; elif [ "$worst" -ne 2 ] && [ "$code" -gt "$worst" ]; then worst=$code; fi
  done < <(_cmds PreToolUse "Edit|Write|MultiEdit|NotebookEdit")
  echo "$worst"
}

test_settings_wiring_runs_the_reacause_gate_on_edits() {
  sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit
  kit task t1 >/dev/null; kit strict add t1 >/dev/null; kit step 2 >/dev/null
  # README.md is not production code: only the Reacause gate can block it.
  assert_eq 2 "$(_settings_edit README.md)"
  assert_contains "$(last_err)" "no snapshot for step 1"
}

# I5: a blocked edit must not count as a production edit for the TDD gate.
test_blocked_edit_sets_no_tdd_flags_through_settings_wiring() {
  sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit
  kit task t1 >/dev/null; kit strict add t1 >/dev/null; kit step 2 >/dev/null
  fake_tests fail1; run_tests >/dev/null || true
  assert_eq 2 "$(_settings_edit src/a.ts)"
  assert_contains "$(last_err)" "no snapshot for step 1"
  local out; out="$(run_tests 2>&1)" || true
  assert_not_contains "$out" "ESCALATE"
  assert_contains "$(kit status)" "escalated=no"
  assert_contains "$(kit status)" "dirty=no"
  assert_eq 0 "$(hook_stop false)"
}

test_passing_edit_logs_one_gate_pass_and_counts_as_production_edit() {
  sandbox_new; echo "a" > "$SB/src/a.ts"; sandbox_commit
  kit task t1 >/dev/null; kit strict add t1 >/dev/null
  make_snapshot t1 01 1; kit step 2 >/dev/null
  hook_read docs/reacause/t1/01-snapshot-backend.md >/dev/null
  fake_tests fail1; run_tests >/dev/null || true
  assert_eq 0 "$(_settings_edit src/a.ts)"
  assert_eq 1 "$(jq -r 'select(.event == "gate_pass")' -c "$SB/.claude/tdd/state/reacause-audit.jsonl" | wc -l | tr -d ' ')"
  assert_contains "$(kit status)" "dirty=yes"
}

test_setup_self_test_uses_a_non_source_file_for_the_reacause_check() {
  local line; line="$(grep 'no snapshot for step 1' "$REPO_DIR/skills/agentic-kit-setup/SKILL.md")"
  assert_contains "$line" "README.md"
  assert_not_contains "$line" "source edit"
}
