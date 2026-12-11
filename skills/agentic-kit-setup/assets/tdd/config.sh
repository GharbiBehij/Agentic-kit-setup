# Agentic kit configuration — edit per repo. Human-owned: agents cannot edit this file.
# Sourced by the hooks, run-tests.sh, kit.sh and ci/arch-guard.sh (single source of truth for paths).

# Full test suite command. Extra args passed to run-tests.sh are appended (e.g. one spec file).
TEST_CMD="${TEST_CMD:-npm test --}"

# Production code (TDD-gated). Paths are relative to the repo root.
SRC_REGEX='(^|/)src/'

# Test files (always editable).
TEST_REGEX='(\.(spec|test)\.[cm]?[jt]sx?$)|(^|/)(test|tests|__tests__|e2e)/'

# Architecture source of truth: read-only in Pipeline A, editable in Pipeline B only after human approval.
PROTECTED_REGEX='(^|/)(docs/architecture/|packages/contracts/|\.dependency-cruiser\.c?js$|docs/business-rules\.md$|docs/error-policy\.md$)'

# Who must approve architecture changes on GitHub (CODEOWNERS). Space-separated GitHub users or teams.
# Set during setup for each repo, e.g. "@GharbiBehij" or "@my-org/architects @alice".
CODE_OWNERS="@GharbiBehij"

# Human-owned governance files: the agent can never edit these (who approves, and how CI checks it).
GOVERNANCE_REGEX='^(\.github/CODEOWNERS|\.github/workflows/agentic-kit\.yml|ci/arch-guard\.sh|docs/kit/STRICT\.md|docs/kit/rules\.md)$'

# Correctable failures allowed per task (an attempt = a production-code edit followed by a red run).
MAX_ATTEMPTS=3

# Output patterns that mean "the test ERRORED" (setup problem) rather than "an assertion FAILED".
ERROR_REGEX='SyntaxError|Cannot find module|is not a function|ReferenceError|TypeError|is not defined|Unexpected token|TS[0-9]{4}:'
