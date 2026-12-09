#!/usr/bin/env bash
# PreToolUse (Bash): keep the agent away from kit state and human-only commands.
# Best effort: shell commands can still write files in ways this cannot see. CI is the real backstop.
source "${CLAUDE_PROJECT_DIR:-.}/.claude/tdd/lib.sh"

cmd="$(jq -r '.tool_input.command // empty' <<<"$(cat)")"
[ -z "$cmd" ] && exit 0

if grep -Eq '\.claude/tdd/(state|config\.sh|lib\.sh)|\.claude/hooks|\.claude/settings\.json' <<<"$cmd"; then
  block "Kit state, config and hooks are human-owned."
fi
if grep -Eq '\.github/CODEOWNERS|\.github/workflows/agentic-kit\.yml|ci/arch-guard\.sh' <<<"$cmd" && ! grep -Eq '^[[:space:]]*(bash[[:space:]]+)?ci/arch-guard\.sh' <<<"$cmd"; then
  block "CODEOWNERS and the kit's CI files are human-owned."
fi
if grep -q 'docs/adr' <<<"$cmd" && grep -q 'Accepted' <<<"$cmd"; then
  block "Only the human can mark an ADR as Accepted."
fi
if grep -Eq 'kit\.sh[[:space:]]+(approve-arch|clear-escalation|strict)' <<<"$cmd"; then
  block "approve-arch, clear-escalation and strict are human-only. Ask the human (agents may only run kit.sh suggest-strict)."
fi
# Tests must go through the kit so red/green is recorded.
if grep -Eq '(^|[;&|[:space:]])(npx[[:space:]]+)?(jest|vitest|npm[[:space:]]+(run[[:space:]]+)?test|pnpm[[:space:]]+(run[[:space:]]+)?test|yarn[[:space:]]+test)([[:space:]]|$)' <<<"$cmd" \
   && ! grep -q 'run-tests\.sh' <<<"$cmd"; then
  block "Run tests through .claude/tdd/run-tests.sh [optional spec path] so the TDD gate records the result."
fi
exit 0
