# agentic-kit

Guardrails for agentic software development with Claude Code: agents work test-first, cannot invent architecture, stop instead of looping, and hand real decisions to a human.

> **Status: v0.1.** The installer currently sets up the **v1 backend kit**. v2 (shared core with `workflow.json`, stack profiles for any backend/web/mobile stack, frontend design source of truth, Reacause Framework) is being built. Repos set up with v1 will need a migration to v2; prefer waiting for v2 for new repos.

## Install the plugin

In Claude Code:
```
/plugin marketplace add GharbiBehij/Agentic-kit-setup
/plugin install agentic-kit@agentic-kit-marketplace
```

## Skills

| Skill | Use it to |
|---|---|
| `agentic-kit:agentic-kit-setup` | Install the kit's rules into a repo (hooks, source-of-truth docs, CI, CODEOWNERS). Run once per repo. |
| `agentic-kit:feature-pipeline` | Pipeline A: feature, bugfix or refactor inside the approved architecture. |
| `agentic-kit:architecture-change-pipeline` | Pipeline B: changes to architecture, contracts, business rules: ADR + human approval first. |
| `agentic-kit:session-scorecard` | Score a session in 30 seconds; benchmark setups. |
| `agentic-kit:reacause-snapshot` | Write and read per-step reasoning snapshots; hook-gated for human-chosen strict tasks, with an audit report. |

The plugin carries the tools; **the hooks are installed per repo** by `agentic-kit-setup`, so the guardrails only apply in repos that chose them.

### Reacause snapshots (strict tasks)
For work the human marks strict (`kit.sh strict add <task-id>`, categories in `docs/kit/STRICT.md`), each step ends with a committed snapshot in `docs/reacause/<task-id>/` and the next step's edits are blocked until the agent has read it. `audit-report.sh` reports gate coverage and snapshot use.

Limits: the strict list is per working copy, so the human must run `kit.sh strict add` in the checkout or worktree where the agent works (elsewhere the gate silently passes); the gate trusts agent-declared task and step state (restarting a running strict task and going back a step are refused; switching back to a strict task resumes it at the step recovered from its snapshots (working tree and HEAD), cross-checked against the audit log, and any disagreement stops for the human; but an agent can switch to a non-strict task id); deleting the audit log removes that cross-check; a committed record deletion lowers the resume floor; a reused task id with history can be refused until the human cleans up; hooks do not see shell writes; the report and the `Uses` field show claimed use, not proof, so spot-check cited snapshots by hand. See the `reacause-snapshot` skill.

Requirements in target repos: bash, jq, git, GitHub (for CI and CODEOWNERS). Linux/macOS.

## Develop the kit

```
bash tests/run.sh          # all tests
bash tests/run.sh tests/plugin.test.sh
```

Every change goes through a branch and a pull request into `main`.
