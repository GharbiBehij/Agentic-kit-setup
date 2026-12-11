---
name: feature-pipeline
description: Pipeline A for a feature, bugfix or refactor that stays inside the approved architecture: brainstorm, plan, TDD per task under the kit's gates, verify, review, merge.
---

# Feature pipeline (Pipeline A)

Use for any feature, bugfix or refactor that does NOT change the architecture, module boundaries, `packages/contracts`, business rules or the error policy. If it does, stop and use `architecture-change-pipeline`.

Requires the kit (`.claude/tdd/kit.sh` exists). If it is missing, say so and suggest the `agentic-kit-setup` skill. Do not continue without it.

## 0. Load the source of truth
- `.claude/tdd/kit.sh pipeline A` then `.claude/tdd/kit.sh status`
- Read `docs/architecture/snapshot.md`, `docs/business-rules.md`, `docs/error-policy.md`, and the ADRs relevant to the area.
- If the status shows an open escalation, stop: the human must read the report and run `kit.sh clear-escalation`.

## 1. Brainstorm
- `superpowers:brainstorming` (for a bug: `superpowers:systematic-debugging` first).
- Optional, for unclear or high-stakes scope: `mattpocock-skills:grill-with-docs`.
- The design must fit the snapshot. If it needs a new module, a new dependency between modules, a schema or transition change, or a new business rule: escalate `ARCH_CHANGE_NEEDED` (see report below) and propose `architecture-change-pipeline`. Never invent architecture.

## 2. Plan
`superpowers:writing-plans`. Every task in the plan must state:
- the behaviors to test, one per line (happy path, invalid input, edge cases, dependency failure, state change, side effect)
- the test layer for each: invariant / conformance / scenario
- the files it touches. No task may touch protected paths (`PROTECTED_REGEX` in `.claude/tdd/config.sh`).

Show the plan to the human before implementing when the work spans more than a few tasks.

## 3. Isolate
`superpowers:using-git-worktrees` (or a branch). Never work on the default branch.

## 4. Implement, one task at a time
Use `superpowers:subagent-driven-development` (or `superpowers:executing-plans` when working inline). Tasks run sequentially: the TDD gate state is shared, so never dispatch parallel implementation agents in one working copy.

For each task:
1. `.claude/tdd/kit.sh task <task-id>`. If the task touches an external system (payment provider, third-party API, service extraction), run `.claude/tdd/kit.sh suggest-strict "<reason>"` and tell the human; only they can make it strict (`kit.sh strict add`). Never decide a task is not strict yourself.
2. Follow `superpowers:test-driven-development` for each behavior:
   - write one test, run `.claude/tdd/run-tests.sh <spec>`, confirm RED on an assertion (the kit locks production files until it sees one)
   - minimal production code, run again until GREEN
   - run the FULL suite with `.claude/tdd/run-tests.sh` (no args)
   - refactor: `kit.sh mode refactor`, change, full suite green, `kit.sh mode tdd`
3. Strict task: run `kit.sh step <n>` when each step starts. On step 2 and later, `Read` the previous step's snapshot first or the gate blocks edits. At the end of every step (strict or not), commit, then write a snapshot (`reacause-snapshot` skill) before starting the next step.
4. Task done = full suite green with clean output, `npx depcruise --config .dependency-cruiser.cjs src` passing, then `superpowers:verification-before-completion` and a review of the task.

## 5. Errors and limits (from docs/error-policy.md)
| Situation | Do |
|---|---|
| Red after a code change | Fix using the failure as feedback. The kit allows `MAX_ATTEMPTS` (default 3) per task |
| Kit prints `ESCALATE: NO_PROGRESS`, `BUDGET_EXHAUSTED` or `STUCK_RED` | Stop immediately and write the report |
| A hook blocks an edit | Read its message. Do not work around it (no shell writes, no renaming files, no weakening tests) |
| Ambiguous requirement | Escalate `SPEC_AMBIGUOUS` rather than guessing |
| An existing test looks wrong | Escalate `SUSPICIOUS_TEST`. Never edit a test just to make it pass |
| Needs a protected file | Escalate `ARCH_CHANGE_NEEDED` |

## 6. Finish
- Final full run: `.claude/tdd/run-tests.sh` and the depcruise check.
- `superpowers:requesting-code-review`. Optional second opinion: `mattpocock-skills:code-review` (standards + spec).
- `superpowers:finishing-a-development-branch`.
- Suggest a quick `session-scorecard` entry.

## Escalation report (hand this to the human, then stop)
```
ESCALATION: <CODE> - <one line>
Task: <id> (plan step N)
Tried: <attempt 1: change -> failure>, <attempt 2: ...>
Evidence: <last test output, blocked file, conflicting rule / ADR>
Options: A) ... (trade-off)  B) ... (trade-off)
Recommendation: <option and why>
Decision needed: <the exact question for the human>
```
The human clears it with `.claude/tdd/kit.sh clear-escalation`. Never run that command yourself.
