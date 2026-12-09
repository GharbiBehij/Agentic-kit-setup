#!/usr/bin/env bash
# Reacause snapshots: wiring (settings, governance regex, skill) and one strict flow end to end.

SETTINGS="$REPO_DIR/skills/agentic-kit-setup/assets/settings.hooks.json"
ASSETS="$REPO_DIR/skills/agentic-kit-setup/assets"

# Commands wired for a hook event + matcher, one per line.
_cmds() { jq -r --arg e "$1" --arg m "$2" '.hooks[$e][] | select(.matcher == $m) | .hooks[].command' "$SETTINGS"; }

test_settings_wire_reacause_hooks() {
  local edit_m="Edit|Write|MultiEdit|NotebookEdit" cmd script
  assert_contains "$(_cmds PreToolUse "$edit_m")" "reacause-gate.sh"
  assert_contains "$(_cmds PreToolUse "$edit_m")" "gate-edits.sh"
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
  assert_contains "$report" "gate_bypass: 0"
  assert_contains "$report" "gate_coverage: 1/1 (100%)"
}

test_docs_state_strict_list_is_per_working_copy_and_human_only() {
  local r="$ASSETS/templates/docs/kit/rules.md" f
  for f in "$REPO_DIR/skills/reacause-snapshot/SKILL.md" "$REPO_DIR/README.md" "$REPO_DIR/skills/agentic-kit-setup/SKILL.md"; do
    assert_contains "$(cat "$f")" "per working copy"
  done
  assert_contains "$(grep '^| `strict add' "$r")" "kit.sh strict add"
  assert_contains "$(grep '^| `governance`' "$r")" "docs/kit/STRICT.md"
}
