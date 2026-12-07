# agentic-kit

Guardrails for agentic software development with Claude Code: agents work test-first, cannot invent architecture, stop instead of looping, and hand real decisions to a human.

> **Status: v0.1.** The installer currently sets up the **v1 backend kit**. v2 (shared core with `workflow.json`, stack profiles for any backend/web/mobile stack, frontend design source of truth, Reacause Framework) is being built: see `docs/superpowers/specs/` and `docs/superpowers/plans/`. Repos set up with v1 will need a migration to v2; prefer waiting for v2 for new repos.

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

The plugin carries the tools; **the hooks are installed per repo** by `agentic-kit-setup`, so the guardrails only apply in repos that chose them.

Requirements in target repos: bash, jq, git, GitHub (for CI and CODEOWNERS). Linux/macOS.

## Develop the kit

```
bash tests/run.sh          # all tests
bash tests/run.sh tests/plugin.test.sh
```

Every change goes through a branch and a pull request into `main`.
