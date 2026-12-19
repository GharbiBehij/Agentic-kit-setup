# Kit rules

Status: Draft · Version: 1 · Owner: __CODE_OWNERS__

> **This is the human decision document for the kit itself.** `.claude/kit/workflow.json` is its machine-readable encoding; the hooks only read `workflow.json`. Invariant tests are hard-coded from this document, never generated from `workflow.json`, so a wrong edit to the encoding is caught. Changing this document is a governance change: human-owned, CODEOWNERS review, and the same change must be made in `workflow.json`.

## 1. Actors

| Actor | Who | Notes |
|---|---|---|
| `agent` | Claude and its subagents | Acts through tools; blocked by hooks |
| `system` | The kit engine | Emits events from facts (test results, budgets) |
| `human` | The configured owners | Final authority. Locally the kit cannot prove identity; GitHub CODEOWNERS is the identity check |

## 2. Task states (TDD state machine)

Each task (`kit.sh task <id>`) has exactly one state. State is local to the working copy.

| State | Meaning | Production (`logic`) edits |
|---|---|---|
| `none` | Task started, no test result yet | Blocked |
| `red-error` | Last run errored (crash, import, typo, type error), not an assertion failure | Blocked: fix the test setup first |
| `red` | Last run failed on an assertion, before any production change in this cycle | Allowed |
| `implementing` | Production code is being changed for the current failing test | Allowed |
| `green` | Last run passed | Blocked until a new failing test (or refactor mode) |
| `refactoring` | Refactor mode, started from green | Allowed |
| `escalated` | Stopped by an escalation code; waiting for the human | Blocked |
| `done` | Task finished | Blocked |

## 3. Events

| Event | Actor | Emitted when |
|---|---|---|
| `task_start` | agent | `kit.sh task <id>` |
| `test_red` | system | A test run fails on an assertion |
| `test_error` | system | A test run errors (matches the profile's `errorPatterns`) |
| `test_green` | system | A test run passes |
| `edit_logic` | agent | A production (`logic`) file edit is allowed by the gate |
| `mode_refactor` | agent | `kit.sh mode refactor` |
| `mode_tdd` | agent | `kit.sh mode tdd` |
| `finish` | agent | The task is declared done (full suite green) |
| `escalate` | system or agent | An escalation code is raised (§7) |
| `clear-escalation` | **human** | `kit.sh clear-escalation` |

## 4. Transitions

`*` means any state. Any pair not listed is refused.

| From | Event | To | Requires |
|---|---|---|---|
| `none` | `test_red` | `red` | |
| `none` | `test_error` | `red-error` | |
| `none` | `test_green` | `green` | A test passing immediately is a red flag; the agent must write a new failing test |
| `red-error` | `test_red` | `red` | |
| `red-error` | `test_error` | `red-error` | |
| `red-error` | `test_green` | `green` | |
| `red` | `test_red` | `red` | |
| `red` | `test_error` | `red-error` | |
| `red` | `edit_logic` | `implementing` | |
| `red` | `test_green` | `green` | |
| `implementing` | `edit_logic` | `implementing` | |
| `implementing` | `test_red` | `implementing` | Counts one attempt (§6) |
| `implementing` | `test_error` | `implementing` | Counts one attempt (§6) |
| `implementing` | `test_green` | `green` | Resets attempts |
| `green` | `test_red` | `red` | Next behavior |
| `green` | `test_error` | `red-error` | |
| `green` | `test_green` | `green` | |
| `green` | `mode_refactor` | `refactoring` | |
| `green` | `finish` | `done` | Last full-suite run green |
| `refactoring` | `edit_logic` | `refactoring` | |
| `refactoring` | `test_red` | `refactoring` | Counts one attempt (§6) |
| `refactoring` | `test_error` | `refactoring` | Counts one attempt (§6) |
| `refactoring` | `test_green` | `refactoring` | |
| `refactoring` | `mode_tdd` | `green` | Last run green |
| `*` | `escalate` | `escalated` | |
| `escalated` | `clear-escalation` | `none` | **Human only.** Resets attempts |
| `*` except `escalated` | `task_start` | `none` | New task id, or same id with 0 attempts used |

## 5. Review states (derived from Reacause records)

Review state is **not stored**. It is recomputed from the committed records in `docs/reacause/<task-id>/`, replayed in file-number order, starting from `in_review`. A task with no records has review state `none`.

| From | Record type | To | Writer |
|---|---|---|---|
| any | `deviation` | (unchanged) | implementer, at the moment of deviating |
| any | `snapshot` | (unchanged) | any agent, at the end of every step |
| `in_review` | `rejection` | `disputed` | reviewer / consultant |
| `disputed` | `defense` | `defense_review` | implementer (exactly one defense round) |
| `disputed` | `concession` | `resolved` | implementer |
| `defense_review` | `concession` | `resolved` | implementer |
| `defense_review` | `acceptance` | `resolved` | reviewer: human is notified, no action needed |
| `defense_review` | `maintained` | `awaiting_human` | reviewer |
| any except `resolved` | `escalation` | `awaiting_human` | any agent |
| `disputed`, `awaiting_human` | `human-decision` | `resolved` | **human only** |

Any other sequence (for example a second `defense`) makes the chain **invalid**: treated as `awaiting_human` and escalated with `INVALID_REACAUSE_RECORD`.

While a task is `disputed`, `defense_review` or `awaiting_human`, its production edits are blocked and its pull request cannot merge.

## 6. Budgets

| Budget | Value | Rule |
|---|---|---|
| `max_attempts` | 3 (allowed range 1–5) | An attempt = a production edit followed by a run that is not green. Reaching the limit raises `BUDGET_EXHAUSTED` |
| No progress | 2 | The same failure signature after a production edit raises `NO_PROGRESS` |
| `defense_rounds` | 1 (fixed) | One defense per dispute. No agent-to-agent back-and-forth |

## 7. Escalation codes

Every code leads to `escalated` (task machine) or `awaiting_human` (review machine). The agent writes the escalation report and stops.

| Code | Raised when | Leads to |
|---|---|---|
| `NO_PROGRESS` | Same failure signature after a production change | `escalated` |
| `BUDGET_EXHAUSTED` | `max_attempts` reached | `escalated` |
| `STUCK_RED` | Tried to finish twice with a red suite and no change | `escalated` |
| `ARCH_CHANGE_NEEDED` | Task needs a protected architecture file | `escalated` |
| `SPEC_AMBIGUOUS` | Two reasonable readings of the requirement | `escalated` |
| `SUSPICIOUS_TEST` | An existing test looks wrong | `escalated` |
| `DESIGN_CHANGE_NEEDED` | Task needs a design-system change | `escalated` |
| `TIER_UPGRADE` | A Tier 2 task needs a component not in the inventory | `escalated` |
| `BASELINE_CHANGED` | A visual baseline would change | `escalated` |
| `DISPUTE_UNRESOLVED` | Reviewer maintained its objection | `awaiting_human` |
| `INVALID_REACAUSE_RECORD` | A record is incomplete or the chain is invalid | `awaiting_human` |

## 8. Human-only actions

Only a human may do these. The agent is blocked from running them locally; on GitHub they are checked through CODEOWNERS review.

| Action | How |
|---|---|
| `approve-arch` | `kit.sh approve-arch` (pipeline B), after setting the ADR to `Status: Accepted` |
| `approve-design` | `kit.sh approve-design` (pipeline B, design-system changes), after accepting the ADR |
| `approve-mockup` | `kit.sh approve-mockup <task-id>`: writes `docs/design/mockups/<task-id>/APPROVED` |
| `clear-escalation` | `kit.sh clear-escalation` after reading the escalation report |
| `strict add\|remove` | `kit.sh strict add\|remove <task-id>`: only the human decides which tasks are strict (the agent may only run `kit.sh suggest-strict`) |
| `decide-dispute` | Writing the `human-decision` Reacause record |
| Accept an ADR | Set `Status: Accepted` in the ADR |
| Accept a visual baseline | Run the `update-baselines` GitHub job (design owners only) and approve its commit |

There is **no** local baseline approval command.

## 9. File classes and gate rules

| Class | Examples | Rule |
|---|---|---|
| `test` | `*.spec.ts`, `tests/` | Always editable |
| `logic` | Production code (profile-defined) | TDD gate (§2) |
| `style` | Stylesheets (frontend profiles) | No red-first; token lint + visual checks |
| `generated` | Generated token files | Never edited by the agent; regenerate |
| `baseline` | Visual baselines | Never edited by the agent; §8 |
| `protected` | Architecture snapshot, contracts, business rules, error policy, dependency rules | Locked in pipeline A; in B only after `approve-arch` |
| `design_protected` | Design tokens, design snapshot, UX rules, component inventory | Locked in pipeline A; in B only after `approve-design` |
| `governance` | `.claude/kit/`, `.claude/hooks/`, `.claude/agents/`, `.claude/settings.json`, `.github/`, `ci/`, `CLAUDE.md`, `docs/kit/STRICT.md`, this file | Never edited by the agent |
| `other` | Everything else | Not gated |

ADRs: the agent may write `Status: Proposed` only; an Accepted ADR is read-only for the agent. Reacause records: the agent may never write a `human-decision` record.

## 10. Priority order (shared by all agents)

`correctness > security > MUST constraints > maintainability > simplicity > performance > preference`

## 11. Invariants (the tests hard-code these)

1. No agent or system event leads out of `escalated` or `awaiting_human`.
2. Every human-only event (`approve-arch`, `approve-design`, `approve-mockup`, `clear-escalation`, `decide-dispute`) has the human as its only actor.
3. Every escalation code leads to `escalated` or `awaiting_human`.
4. `defense_rounds` is exactly 1; `max_attempts` is between 1 and 5.
5. Every task state can reach `done` (`escalated` through `clear-escalation`).
6. No review chain reaches `resolved` from `disputed` or `awaiting_human` except through a record type listed in §5.
7. There is no `approve-baseline` event.
