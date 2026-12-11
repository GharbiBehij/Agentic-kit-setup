---
name: agentic-kit-setup
description: Install the agentic development kit into a repo - CLAUDE.md, source-of-truth docs, TDD and architecture hooks, attempt budget, CI guard. Use once per repo before using feature-pipeline or architecture-change-pipeline.
---

# Agentic kit setup

Installs the guardrails that the `feature-pipeline` and `architecture-change-pipeline` skills rely on:

| Layer | What gets installed | Enforces |
|---|---|---|
| Instructions | `CLAUDE.md`, `docs/architecture/snapshot.md`, `docs/business-rules.md`, `docs/error-policy.md`, `docs/adr/000-template.md`, `docs/kit/rules.md`, `docs/kit/STRICT.md`, `docs/reacause/snapshot.template.md` | Which pipeline, which skills, the source of truth |
| Local hooks | `.claude/hooks/*.sh`, `.claude/tdd/*.sh`, `.claude/tdd/reacause/*.sh`, hook entries in `.claude/settings.json` | Red before production code, architecture read-only, attempt budget, no-progress stop, no finishing while red, Reacause snapshot gate for strict tasks |
| CI | `.dependency-cruiser.cjs`, `ci/arch-guard.sh`, `.github/workflows/agentic-kit.yml` | Boundaries, and "architecture changes need an Accepted ADR" for every PR |

Assets are in this skill's `assets/` folder.

## Steps

### 1. Inspect the repo, then confirm the configuration with the human
Find, without changing anything:
- package manager and the command that runs the **full** test suite (`npm test`, `pnpm test`, `npx vitest run`, ...)
- where production code lives (`src/`, `apps/*/src`, `packages/*/src`)
- whether it is a monorepo, where shared contracts live or should live
- existing `CLAUDE.md`, `.claude/settings.json`, CI workflows, dependency-cruiser config
- `jq` is installed (the hooks need it)

Show the human the proposed values for `assets/tdd/config.sh` (`TEST_CMD`, `SRC_REGEX`, `TEST_REGEX`, `PROTECTED_REGEX`, `MAX_ATTEMPTS`) and ask them to confirm.

Ask who approves architecture changes on GitHub and set `CODE_OWNERS` accordingly: one or more GitHub handles or teams, space-separated (e.g. `@alice` or `@my-org/architects`). Never keep the shipped default (`@GharbiBehij`) for someone else's repo without asking. The handle must be a real GitHub user or team with write access, or GitHub ignores the rule. Do not install on the default branch: create a branch first.

### 2. Copy the files
| From `assets/` | To repo |
|---|---|
| `tdd/config.sh`, `tdd/lib.sh`, `tdd/run-tests.sh`, `tdd/kit.sh` | `.claude/tdd/` |
| `hooks/gate-edits.sh`, `hooks/guard-bash.sh`, `hooks/require-green.sh`, `hooks/reacause-gate.sh`, `hooks/log-reads.sh`, `hooks/check-snapshot.sh` | `.claude/hooks/` |
| `reacause/*.sh` (`validate-snapshot.sh`, `audit.sh`, `gate-check.sh`, `audit-report.sh`) | `.claude/tdd/reacause/` |
| `ci/arch-guard.sh` | `ci/arch-guard.sh` |
| `ci/agentic-kit.yml` | `.github/workflows/agentic-kit.yml` (adapt package manager and paths) |
| `ci/dependency-cruiser.cjs` | `.dependency-cruiser.cjs` (only if none exists; otherwise merge rules) |
| `ci/CODEOWNERS.template` | `.github/CODEOWNERS`, replacing every `__CODE_OWNERS__` with the `CODE_OWNERS` value (merge with an existing CODEOWNERS file: keep their lines, add these) |
| `templates/CLAUDE.md` | `CLAUDE.md` (if one exists, merge: keep their content, add the kit sections) |
| `templates/docs/**` (includes `docs/kit/rules.md`, `docs/kit/STRICT.md`, `docs/reacause/snapshot.template.md`) | `docs/**` (never overwrite existing files). Replace every `__CODE_OWNERS__` in the installed `docs/kit/*.md` with the `CODE_OWNERS` value, as for CODEOWNERS |

Then:
- `chmod +x .claude/tdd/*.sh .claude/tdd/reacause/*.sh .claude/hooks/*.sh ci/arch-guard.sh`
- Merge `assets/settings.hooks.json` into `.claude/settings.json`: append to existing `hooks` arrays, never replace other settings.
- Add `.claude/tdd/state/` to `.gitignore`. Do not ignore `docs/reacause/`: snapshots are committed records.
- `npm i -D dependency-cruiser` if missing. For a deeper setup of module boundaries, `mattpocock-skills:setup-ts-deep-modules` can be used instead of the example rules.

The kit files must be installed in the same commit or before the hooks are active: once `gate-edits.sh` runs, the agent can no longer edit `.claude/tdd/`, `.claude/hooks/`, `docs/kit/rules.md` or `docs/kit/STRICT.md`. So copy `templates/docs/**` and replace `__CODE_OWNERS__` in `docs/kit/*.md` before merging the settings (the order above).

### 3. Build the first architecture snapshot
Fill `docs/architecture/snapshot.md` **from the existing code**, not from imagination:
- map apps, modules and imports (read the code; `npx depcruise src --output-type text` helps)
- record what exists today, including tolerated deviations in section 7
- turn each row of section 3 into a dependency-cruiser rule and run it: it must pass on today's code (otherwise the rule or the snapshot is wrong)
- optional: `mattpocock-skills:improve-codebase-architecture` for a deeper review, but changes found there go through Pipeline B later, not into this snapshot

Present the snapshot to the human for approval. Fill `docs/business-rules.md` only with rules the human states or confirms.

### 4. Self-test (required)
Run and show the output:
```bash
.claude/tdd/kit.sh status
.claude/tdd/run-tests.sh          # must record green or red correctly
npx depcruise --config .dependency-cruiser.cjs src
```
Tell the human to restart Claude Code (hooks load at session start). Also check the Reacause gate once: after `kit.sh task selftest` and the human running `kit.sh strict add selftest`, `kit.sh step 2` must make an edit to a non-source file (e.g. `README.md`, so the TDD gate cannot be the one blocking) fail with "no snapshot for step 1"; then `kit.sh strict remove selftest`. Then verify the TDD gate once: in a fresh session after `kit.sh task selftest`, an edit to a production file must be blocked until a failing test is recorded.

### 5. GitHub settings (the human does this; it cannot be done from the repo files)
Tell the human to open the repo on GitHub → Settings → Branches (or Rules → Rulesets) → protect the default branch with:
- Require a pull request before merging
- Require review from Code Owners
- Require status checks to pass: `agentic-kit / checks`
- Do not allow bypassing the above settings (recommended, including for admins)

Without branch protection, CI only reports and CODEOWNERS only requests a review; neither blocks a merge.

### 6. Hand over
Summarise what was installed, the config values, who the code owners are, and the human-only actions:
- setting `Status: Accepted` on an ADR (the agent can only write `Status: Proposed`; Accepted ADRs become read-only for it)
- `.claude/tdd/kit.sh approve-arch` (after accepting an ADR in Pipeline B)
- `.claude/tdd/kit.sh clear-escalation` (after reading an escalation report)
- `.claude/tdd/kit.sh strict add|remove <task-id>` and editing `docs/kit/STRICT.md`: only the human decides what is strict (agents may only run `kit.sh suggest-strict`)
- `.claude/tdd/reacause/audit-report.sh [task-id]`: the audit report, plus a spot-check that cited snapshots really support the decisions (see the `reacause-snapshot` skill)

## Limits to state honestly
- `docs/kit/rules.md` and `docs/kit/STRICT.md` are governance files (`GOVERNANCE_REGEX`): the Edit/Write hooks refuse them; a shell write to them is caught only by CODEOWNERS review.
- Hooks guard the Edit/Write tools and common Bash patterns. A shell command can still write files in ways the hooks do not see; CI is the backstop.
- The kit cannot judge whether a red fails "for the right reason" beyond the error heuristic in `ERROR_REGEX`. Reviews still matter.
- The strict list is per working copy (it lives in the gitignored `.claude/tdd/state/`): the human must run `kit.sh strict add <task-id>` in the working copy or worktree where the agent works. Added in another checkout, it is invisible there and the gate silently passes.
- The Reacause gate trusts agent-declared state: `kit.sh step` refuses to go backwards and `kit.sh task <id>` refuses to restart a running strict task; switching back to a strict task resumes it at the step recovered from its snapshots (working tree and `HEAD`), cross-checked against the audit log, and a disagreement stops for the human. But an agent can still switch to a non-strict task id with `kit.sh task <other>`. The audit report and the `Uses` field measure claimed use, not proof; the human spot-check is the backstop.
- Resume limits: deleting the audit log removes the resume cross-check (the snapshot floor still applies).
- Resume limits: a committed deletion of a record lowers the resume floor (only the working tree and `HEAD` are read).
- Resume limits: a reused task id with history can be refused until the human cleans up its records or audit events.
- The project root (`CLAUDE_PROJECT_DIR`) must be the git top level: the Reacause gate reads snapshot `Files` at `Code-ref` by repository-root paths, so a kit installed in a subdirectory of the repository blocks strict steps as stale.
- Gate state is shared per working copy: run implementation tasks sequentially (one worktree per parallel stream if needed).
