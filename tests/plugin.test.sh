#!/usr/bin/env bash
# Plugin structure: the repo root must be a valid Claude Code plugin + marketplace.

test_plugin_manifest_valid() {
  local f="$REPO_DIR/.claude-plugin/plugin.json"
  assert_file "$f"
  assert_eq "agentic-kit" "$(jq -r .name "$f")"
  assert_contains "$(jq -r .version "$f")" "."
}

test_marketplace_lists_plugin() {
  local f="$REPO_DIR/.claude-plugin/marketplace.json"
  assert_file "$f"
  assert_eq "agentic-kit" "$(jq -r '.plugins[0].name' "$f")"
  assert_eq "./" "$(jq -r '.plugins[0].source' "$f")"
  assert_eq "GharbiBehij" "$(jq -r '.owner.name' "$f")"
}

test_versions_match() {
  assert_eq "$(jq -r .version "$REPO_DIR/.claude-plugin/plugin.json")" \
            "$(jq -r '.plugins[0].version' "$REPO_DIR/.claude-plugin/marketplace.json")"
}

test_every_skill_name_matches_folder() {
  local d name
  for d in "$REPO_DIR"/skills/*/; do
    name="$(basename "$d")"
    assert_file "$d/SKILL.md"
    assert_eq "name: $name" "$(grep -m1 '^name:' "$d/SKILL.md")" "skill $name"
  done
}

test_expected_skills_present() {
  local s
  for s in agentic-kit-setup feature-pipeline architecture-change-pipeline session-scorecard reacause-snapshot; do
    assert_file "$REPO_DIR/skills/$s/SKILL.md"
  done
}

test_installer_assets_moved() {
  assert_file "$REPO_DIR/skills/agentic-kit-setup/assets/tdd/kit.sh"
  assert_no_file "$REPO_DIR/agentic-kit-setup"
}
