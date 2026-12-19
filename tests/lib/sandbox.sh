#!/usr/bin/env bash
# Sandbox: a throwaway git repo with the kit installed, plus helpers that feed hooks
# the same JSON payloads Claude Code sends.
#
# Until Task 13 ships install.sh, sandbox_new copies assets/.claude directly.

KIT_SKILL_DIR="${REPO_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/skills/agentic-kit-setup"
_SANDBOXES=()

sandbox_new() {
  local profiles="${1:-backend-node}"
  SB="$(mktemp -d /tmp/kit-sb.XXXXXX)"
  _SANDBOXES+=("$SB")
  export SB CLAUDE_PROJECT_DIR="$SB"
  git -C "$SB" init -q -b main
  git -C "$SB" config user.email t@example.com
  git -C "$SB" config user.name tester

  if [ -x "$KIT_SKILL_DIR/scripts/install.sh" ]; then
    bash "$KIT_SKILL_DIR/scripts/install.sh" --target "$SB" --profiles "$profiles" \
      --code-owners "@owner" --yes >/dev/null
  elif [ -d "$KIT_SKILL_DIR/assets/.claude" ]; then
    cp -R "$KIT_SKILL_DIR/assets/.claude" "$SB/.claude"
  else
    # v1 kit layout: assets/tdd + assets/hooks (+ assets/reacause when present)
    mkdir -p "$SB/.claude" "$SB/src"
    cp -R "$KIT_SKILL_DIR/assets/tdd" "$SB/.claude/tdd"
    cp -R "$KIT_SKILL_DIR/assets/hooks" "$SB/.claude/hooks"
    [ -d "$KIT_SKILL_DIR/assets/reacause" ] && cp -R "$KIT_SKILL_DIR/assets/reacause" "$SB/.claude/tdd/reacause"
    find "$SB/.claude" -name '*.sh' -exec chmod +x {} +
  fi
  mkdir -p "$SB/src"
  export TEST_CMD="$SB/fake-tests.sh"

  cat > "$SB/fake-tests.sh" <<'EOF'
#!/usr/bin/env bash
case "$(cat "$(dirname "$0")/.fake-result" 2>/dev/null)" in
  pass)            echo "PASS src/a.spec.ts"; exit 0 ;;
  fail1)           echo "✕ rejects expired plan (5 ms)"; echo "Expected: false Received: true"; exit 1 ;;
  fail2)           echo "✕ activates plan (7 ms)"; echo "Expected: active Received: pending"; exit 1 ;;
  error)           echo "TypeError: Cannot read properties of undefined"; exit 1 ;;
  named-typeerror) echo "✕ throws TypeError on null input (3 ms)"; echo "Expected: TypeError Received: undefined"; exit 1 ;;
  silent1)         echo "oops one"; exit 1 ;;
  silent2)         echo "oops two"; exit 1 ;;
  *)               echo "no fake result set"; exit 1 ;;
esac
EOF
  chmod +x "$SB/fake-tests.sh"
  echo pass > "$SB/.fake-result"
}

sandbox_cleanup() {
  local d
  for d in "${_SANDBOXES[@]:-}"; do
    case "$d" in /tmp/kit-sb.*) rm -rf "$d" ;; esac
  done
  return 0
}

fake_tests() { echo "$1" > "$SB/.fake-result"; }

# Last hook stderr is kept in $SB/.last-err; read it with last_err.
last_err() { cat "$SB/.last-err" 2>/dev/null; }

# hook_edit <relpath> [content]  -> prints the hook's exit code
hook_edit() {
  local code=0
  jq -n --arg f "$SB/$1" --arg c "${2:-x}" '{tool_name:"Write",tool_input:{file_path:$f,content:$c}}' \
    | bash "$SB/.claude/hooks/gate-edits.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_edit_replace <relpath> <old> <new>
hook_edit_replace() {
  local code=0
  jq -n --arg f "$SB/$1" --arg o "$2" --arg n "$3" '{tool_name:"Edit",tool_input:{file_path:$f,old_string:$o,new_string:$n}}' \
    | bash "$SB/.claude/hooks/gate-edits.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_read <relpath>  -> prints the PostToolUse(Read) hook's exit code
hook_read() {
  local code=0
  jq -n --arg f "$SB/$1" '{tool_name:"Read",tool_input:{file_path:$f}}' \
    | bash "$SB/.claude/hooks/log-reads.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_post_write <relpath>  -> prints the PostToolUse(Write) hook's exit code
hook_post_write() {
  local code=0
  jq -n --arg f "$SB/$1" '{tool_name:"Write",tool_input:{file_path:$f}}' \
    | bash "$SB/.claude/hooks/check-snapshot.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_gate <relpath>  -> prints the PreToolUse(Write) strict-task gate hook's exit code
hook_gate() {
  local code=0
  jq -n --arg f "$SB/$1" '{tool_name:"Write",tool_input:{file_path:$f,content:"x"}}' \
    | bash "$SB/.claude/hooks/reacause-gate.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_bash <command>
hook_bash() {
  local code=0
  jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}' \
    | bash "$SB/.claude/hooks/guard-bash.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# hook_stop <true|false>
hook_stop() {
  local code=0
  jq -n --argjson a "${1:-false}" '{stop_hook_active:$a}' \
    | bash "$SB/.claude/hooks/require-green.sh" >/dev/null 2>"$SB/.last-err" || code=$?
  echo "$code"
}

# Use the v2 engine when installed, else the v1 .claude/tdd scripts.
_engine_dir() { if [ -d "$SB/.claude/kit/engine" ]; then echo "$SB/.claude/kit/engine"; else echo "$SB/.claude/tdd"; fi; }
kit()       { (cd "$SB" && bash "$(_engine_dir)/kit.sh" "$@"); }
run_tests() { (cd "$SB" && bash "$(_engine_dir)/run-tests.sh" "$@"); }

# sandbox_commit: stage everything in the sandbox and commit it (gives HEAD a sha).
sandbox_commit() {
  git -C "$SB" add -A
  git -C "$SB" commit -q --allow-empty -m "${1:-sandbox commit}"
}

# make_snapshot <task-id> <NN> <step> [agent=backend] [files=src/a.ts]
# Writes a valid Reacause snapshot at $SB/docs/reacause/<task-id>/<NN>-snapshot-<agent>.md.
# Code-ref is the sandbox's current HEAD (commit first).
make_snapshot() {
  local task="$1" nn="$2" step="$3" agent="${4:-backend}" files="${5:-src/a.ts}"
  local dir="$SB/docs/reacause/$task"
  mkdir -p "$dir"
  cat > "$dir/$nn-snapshot-$agent.md" <<EOT
Type: snapshot
Task: $task
Step: $step
Agent: $agent
Date: 2026-01-01
Strict: no
Code-ref: $(git -C "$SB" rev-parse HEAD)
Files: $files
Supersedes: none

## Cause
Why this step exists.

## Reason
Why the chosen approach.

## Way of thinking
How the problem was approached.

## Observed
- [source: $files] the function returns early

## Assumed
- the caller validates input (verify: read the caller)

## Decision
Keep the early return.

## Next step needs
Nothing further.

## Uses

## Conflicts
EOT
}
