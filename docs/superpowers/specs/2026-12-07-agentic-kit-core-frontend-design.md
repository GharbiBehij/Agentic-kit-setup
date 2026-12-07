# Agentic Kit v2: shared core, stack profiles, frontend capability, Reacause Framework

Date: 2026-12-07 · Owner: Behij (@GharbiBehij) · Status: Draft for approval

## 1. Intent

Behij is preparing a large agentic development phase at work. Agents (Claude Code and its subagents) will implement backend, frontend (web and mobile) and, later, Odoo work. Unconstrained agents drift: they invent architecture or design, skip tests, loop on failures, and override each other silently.

The existing kit (v1, backend-only, see §3) contains that for backend work through a source of truth, a TDD gate, hooks, CI and CODEOWNERS. This project:

1. Turns v1 into a **stack-agnostic core** whose rules live in one declarative file (`workflow.json`) instead of inside scripts.
2. Adds the **frontend capability** (web and mobile, any stack) with the same discipline, using the ui-ux-pro-max plugin and Claude's frontend-design skill as design references.
3. Adds the **Reacause Framework**: how agents record their reasoning (Cause → Reason → Way of thinking), challenge each other, defend, concede, and escalate real mismatches to the human.

The human (Behij, or whoever is configured as owner) stays the final authority. Automation applies human decisions; it never replaces them.

## 2. Goals, non-goals, anti-goals

**Goals**
- One rule set for every stack: the same states, transitions, budgets, escalations and human-only actions everywhere.
- Any stack can be supported by adding a **profile** (configuration only, no engine code).
- Frontend work cannot invent design: tokens, design snapshot and component inventory are protected; new surfaces need an approved mockup; visual baselines change only with human approval.
- Disagreements between agents are recorded, bounded (one defense round) and escalated to the human when unresolved.
- Every rule is enforced at three layers: instructions (skills, CLAUDE.md), local hooks, CI + CODEOWNERS + branch protection.

**Non-goals (this project)**
- Odoo support (relationship index, golden-set evals, consultant role, Odoo profile). It is a **separate later project** built on this core.
- Marketing skills from ui-ux-pro-max (brand, design, banner-design, slides).
- Figma integration, prototypes in the real stack for mockup approval (may come later).
- Windows support for the hook scripts (bash + jq on Linux/macOS only, see §16).

**Anti-goals (would make this a failure even if it works technically)**
- The human becomes a bottleneck approving trivial things.
- Agents agree with each other to avoid conflict (sycophancy) or argue indefinitely.
- Rules diverge between backend and frontend, or between scripts and documentation.
- Profiles can loosen the rules for one stack.
- Generated files (tokens per platform, indexes) get edited by hand and silently diverge from their source.

## 3. Current state: kit v1 (backend)

Location of the working copy: `/home/claude/kit/agentic-kit-setup/` (packaged as `agentic-kit-setup.skill`). Three companion skills exist as proposals: `feature-pipeline`, `architecture-change-pipeline`, `session-scorecard`.

v1 contents and behavior (all tested with simulated hook inputs in a sample repo; CI files never run on a real PR):

| File | Behavior |
|---|---|
| `.claude/tdd/config.sh` | `TEST_CMD`, `SRC_REGEX`, `TEST_REGEX`, `PROTECTED_REGEX`, `GOVERNANCE_REGEX`, `CODE_OWNERS`, `MAX_ATTEMPTS=3`, `ERROR_REGEX` |
| `.claude/tdd/lib.sh` | State helpers; state stored as files in `.claude/tdd/state/` (gitignored) |
| `.claude/tdd/run-tests.sh` | Runs tests, records `green` / `red` / `red-error`, counts attempts (an attempt = production edit followed by a red run), failure signature hash; emits `NO_PROGRESS` (same signature twice after a change) and `BUDGET_EXHAUSTED` |
| `.claude/tdd/kit.sh` | `status`, `task <id>`, `mode tdd|refactor`, `pipeline A|B`; human-only `approve-arch`, `clear-escalation` |
| `.claude/hooks/gate-edits.sh` (PreToolUse Edit/Write/MultiEdit/NotebookEdit) | Kit + governance files human-owned; ADRs: agent may write `Status: Proposed` only, Accepted ADRs read-only; escalation freeze; protected files locked in Pipeline A and until `approve-arch` in B; TDD gate on production code (needs `red`, or `red-error` mid-implementation; refactor only while green) |
| `.claude/hooks/guard-bash.sh` (PreToolUse Bash) | Blocks touching kit state/hooks/settings/governance, human-only commands, marking ADRs Accepted, running tests outside `run-tests.sh` |
| `.claude/hooks/require-green.sh` (Stop) | Cannot finish with production changes and a red full suite; `STUCK_RED` if trying to stop twice without a change |
| `ci/agentic-kit.yml` | PR: `npm ci`, `npm test`, `depcruise`, `arch-guard.sh` |
| `ci/arch-guard.sh` | Protected files may change only with a newly added ADR marked `Status: Accepted` |
| `ci/dependency-cruiser.cjs` | Example boundary rules: no cycles, contracts is a leaf, no cross-app imports, single state writer |
| `ci/CODEOWNERS.template` | `__CODE_OWNERS__` placeholder; covers architecture source of truth and the guardrails themselves |
| templates | `CLAUDE.md`, `docs/architecture/snapshot.md`, `docs/business-rules.md`, `docs/error-policy.md`, `docs/adr/000-template.md` |

Known v1 limits (keep in mind, some are addressed below): rules are spread across scripts; shell writes can bypass edit hooks (CI is the backstop); `ERROR_REGEX` can misclassify a legitimate test named after an error type; failure signature assumes Jest-like output; gate state is per working copy, so implementation is sequential unless separate worktrees are used.

## 4. Approaches considered

| Approach | Trade-off | Decision |
|---|---|---|
| **A. Shared core + stack profiles + roles** | One engine and one state machine for every stack; new stacks are configuration. Costs a refactor of v1 before frontend work starts. | **Chosen** by Behij. |
| B. Separate frontend kit copied from v1 | Fastest start, but two engines and two state machines that drift; fixes made twice; conflicting hooks in full-stack repos. | Rejected: recreates the drift the kit exists to prevent. |
| C. Frontend add-on to v1 | No refactor now, but rules would be declarative for frontend and buried in scripts for backend. | Rejected: inconsistent, adds debt. |

Delivery is staged (§15); each stage is usable on its own.

## 5. Three layers

| Layer | Answers | Changes how | Owned by |
|---|---|---|---|
| **Rules** (`workflow.json` + human docs) | What is allowed, what needs whom | Only via ADR + human approval | Human (CODEOWNERS) |
| **Profiles** | How a given stack builds, tests and checks | Human adds/edits; validated | Human (CODEOWNERS) |
| **Roles** (subagent definitions) | Who does which kind of work, with which tools | Human adds/edits | Human (CODEOWNERS) |

A profile or role can never change a rule. Rules apply identically to every profile and role.

### Source-of-truth layering (applies to everything in the kit)
1. **Decision** (human, Markdown): business rules, UX rules, ADRs, `docs/kit/rules.md` for the kit's own rules.
2. **Encoding** (declarative data): `workflow.json`, profiles, design tokens, contracts.
3. **Enforcer** (code): hooks and CI scripts. They hold no rules of their own; they read the encoding.

Checks at both boundaries: **invariant tests** hard-coded from the decision docs check the encoding (never generated from the encoding itself); **engine tests** check the enforcer obeys the encoding.

## 6. Target layout in a repo

```
CLAUDE.md
.claude/
  kit/
    workflow.json            # rules: states, events, transitions, actors, budgets
    profiles/
      backend-node.json
      web-react.json
      mobile-react-native.json
      custom.template.json
    roles/                   # documentation of role contracts (agent files live in .claude/agents/)
    engine/                  # lib.sh, run-tests.sh, kit.sh, profile resolver, reacause validator
    state/                   # runtime state, gitignored, per working copy
  hooks/                     # gate-edits.sh, guard-bash.sh, require-green.sh (thin, read kit/)
  agents/                    # subagent definitions (roles)
  settings.json
docs/
  kit/rules.md               # human-readable rules of the kit (decision layer for workflow.json)
  architecture/snapshot.md
  design/snapshot.md         # design direction + component inventory
  design/ux-rules.md
  design/mockups/<task-id>/index.html
  business-rules.md
  error-policy.md
  adr/
  reacause/<task-id>/
packages/
  contracts/
  design-tokens/
    tokens/*.json            # DTCG source of truth
    build/                   # Style Dictionary config
ci/
  agentic-kit.yml (installed to .github/workflows/)
  arch-guard.sh, design-guard.sh, reacause-check.sh, tokens-check.sh, profile-check.sh
  dependency-cruiser.cjs, CODEOWNERS.template
```

Paths in profiles and `PROTECTED`/`GOVERNANCE` patterns are configurable; the above is the default.

## 7. `workflow.json` (rules encoding)

Declares, as data:
- **States** per task: `none`, `red`, `red-error`, `implementing`, `green`, `refactoring`, `awaiting_mockup_approval`, `in_review`, `disputed`, `defense_review`, `awaiting_human`, `escalated`, `resolved`, `done`.
- **Flags** per branch: `pipeline` (A/B), `arch_approved`, `design_approved`, `mockup_approved[task]`.
- **Events** and their **actor**: `agent`, `human`, or `system` (emitted by the engine, e.g. test results, budget exhausted). Human-only events: `approve-arch`, `approve-design`, `approve-mockup`, `approve-baseline`, `clear-escalation`, `decide-dispute`.
- **Transitions**: `from` state, `event`, `to` state, required actor, required artifacts (e.g. `defense` requires a valid Reacause defense record).
- **Budgets**: `max_attempts` (default 3), `defense_rounds` (exactly 1).
- **Escalation codes** (§12) and the state each leads to (always `escalated` or `awaiting_human`).
- **File classes** the gate understands: `logic`, `test`, `style`, `generated`, `protected`, `design_protected`, `governance`, `baseline`, `other`.

Invariant tests (from `docs/kit/rules.md`, hard-coded) at minimum:
1. No transition triggered by an `agent` actor leads out of `escalated` or `awaiting_human`.
2. Every human-only event appears only with actor `human`.
3. Every escalation code leads to `escalated` or `awaiting_human`.
4. `defense_rounds` is exactly 1; `max_attempts` is between 1 and 5.
5. Every non-terminal state can reach `done` (no dead ends).
6. No path reaches `done` from `disputed`/`awaiting_human` without passing `resolved`.

Engine tests replay scripted hook payloads (as v1's sample-repo tests did) against the engine and assert allow/block outcomes.

**Human vs agent identity locally:** the engine cannot authenticate. Human-only commands are blocked for the agent by `guard-bash.sh` (best effort) and are authoritative only through CI + CODEOWNERS on GitHub (identity-based). This limit stays documented.

## 8. Profiles

A profile is JSON validated against a schema (`.claude/kit/profiles/schema.json`). Required fields:

| Field | Meaning |
|---|---|
| `name` | Unique id |
| `kind` | `backend` / `web` / `mobile` / `other` |
| `appliesTo` | Glob list of repo paths (path-scoped; one monorepo may have several profiles) |
| `testCommand` | Full suite for the profile's paths; extra args = subset |
| `fileClasses` | Regex per class: `logic`, `test`, `style`, `generated`, `baseline` (profile-local; `protected`/`governance` are global) |
| `errorPatterns` | Output patterns meaning "test errored, not assertion failure" (replaces v1 global `ERROR_REGEX`; profile-specific) |
| `failurePatterns` | Lines used to compute the failure signature |
| `checks` | Commands: `boundaries`, `tokenLint`, `accessibility`, `visual` (frontend), `tokensBuild` (frontend); a check may be `null` only if the schema allows it for that `kind` (frontend kinds require all four frontend checks) |
| `baselineUpdateCommand` | Frontend only: command that rewrites visual baselines (agent is blocked from running it) |
| `componentPaths` | Frontend only: where components live (used for tier enforcement) |
| `tokensOutput` | Frontend only: generated token file(s) for this stack |
| `uiGuidance` | Frontend only: stack name passed to ui-ux-pro-max (`--stack`) |

Profile resolution: for each edited file, the engine picks the profile whose `appliesTo` matches; no match → class `other` (not gated except global protected/governance rules); several matches → the most specific glob wins; ties are a validation error.

`profile-check.sh` (setup + CI): schema valid, commands exist and exit cleanly on a trivial run, no overlapping `appliesTo` ties, frontend profiles have all required checks. Profiles are governance files (human-owned, CODEOWNERS).

Reference profiles shipped (examples, adapted at setup):
- `backend-node`: v1 behavior (Jest/Vitest, dependency-cruiser).
- `web-react`: Testing Library + Vitest/Jest for behavior, Playwright for flows and screenshots, axe via Playwright, stylelint/eslint for token lint, Style Dictionary CSS output.
- `mobile-react-native`: Jest + React Native Testing Library for behavior, Maestro for flows and screenshots, eslint token rule, Style Dictionary JS theme output; accessibility via RN Testing Library a11y queries plus the ui-ux-pro-max checklist (automated mobile a11y tooling is weaker; documented).
- `custom.template.json`: commented template for any other stack (Vue, Svelte, Angular, Flutter, SwiftUI, Compose, ...).

The choice of these two frontend reference profiles is a builder-side call (mature tooling, both covered by ui-ux-pro-max), not a statement about the user's stack.

## 9. Engine and hooks (generalized v1)

Same hook entry points as v1 (`gate-edits.sh`, `guard-bash.sh`, `require-green.sh`), now thin: they resolve the profile, classify the file, read `workflow.json`, and decide. State remains per working copy in `.claude/kit/state/` with per-task subfolders; parallel implementers must use separate worktrees (unchanged rule).

Gate behavior by file class:
| Class | Rule |
|---|---|
| `test` | Always editable (unless escalation freeze rules say otherwise for the task) |
| `logic` | v1 TDD gate (red on assertion first; refactor only while green) |
| `style` | No red-first; must pass `tokenLint` before the task can finish; covered by visual check |
| `generated` | Never editable by the agent; regenerate via `tokensBuild` |
| `baseline` | Never editable by the agent; only `approve-baseline` (human) updates |
| `protected` / `design_protected` | Locked in Pipeline A; in B only after `approve-arch` / `approve-design` |
| `governance` | Never editable by the agent |

Stop hook: runs every applicable profile's `testCommand` for profiles touched in the task; for frontend profiles also `tokenLint` and `accessibility`; `visual` runs in CI (too slow/flaky locally), unless the profile opts in.

`guard-bash.sh` additionally blocks each profile's `baselineUpdateCommand` and direct writes to generated/baseline paths (best effort).

## 10. Frontend source of truth

**Design tokens** (`packages/design-tokens/tokens/*.json`, W3C DTCG format), three layers: primitive → semantic → component (ui-ux-pro-max design-system conventions). Style Dictionary builds each profile's `tokensOutput`. Tokens are `design_protected`.

**Design snapshot** (`docs/design/snapshot.md`, `design_protected`): visual direction, typography, color roles, spacing scale, motion rules, platform notes, and the **component inventory** (name, purpose, variants, states, path per profile). Status/version line like the architecture snapshot.

**UX rules** (`docs/design/ux-rules.md`, `design_protected`): rule id, rule, automated check (or "review checklist"). Seeded from the ui-ux-pro-max priority table (accessibility, touch & interaction, performance, layout, typography & color, animation, forms, navigation, charts) and confirmed by the human.

**Creation at setup:**
- Existing UI → extract tokens and inventory from code; human approves.
- No UI → generate direction with ui-ux-pro-max (`--design-system`, with `--stack` per profile) and frontend-design for the aesthetic; present as an HTML preview; human approves. ui-ux-pro-max output is a recommendation and must be checked for fit (observed during evaluation: keyword matching can return mismatched patterns).

**Design references and their roles:**
- ui-ux-pro-max (core skill + `design-system` + `ui-styling` only): rules, data, stack guidance, token architecture, validators.
- frontend-design: aesthetic direction, avoiding generic output.
- Marketing skills of the plugin are not referenced by the kit.

## 11. Frontend feature work: tiers

Every frontend plan task carries a tier, proposed by the agent with a one-line reason and confirmed by the human at plan approval. When in doubt, the higher tier applies.

| Tier | Examples | Gate |
|---|---|---|
| 1 New surface | New screen/page, new flow, component not in inventory, navigation change, high-stakes screens (onboarding, checkout/payment, landing) | HTML mockup in `docs/design/mockups/<task-id>/index.html` built from real tokens → `awaiting_mockup_approval` → human `approve-mockup <task-id>` → new component files for that task unlock |
| 2 Composition | Built only from inventory components/patterns | Build directly; screenshots approved at review |
| 3 Design-system change | New/changed token, component variant, typography/spacing scale | Pipeline B: ADR + `approve-design` |
| Fix | Visual bug, small adjustment | Build directly; any baseline change goes through the baseline job (§19.1) |

Enforcement: creating a file under a profile's `componentPaths` whose component is not in the inventory (or not covered by an approved mockup for the task) is blocked with `TIER_UPGRADE`. Mockup HTML files are editable by the agent until approved, then read-only.

Verification layers per frontend task: behavior tests (red-first), token lint, accessibility, visual snapshots (baselines human-approved), token build check in CI.

## 12. Escalation codes

Existing: `NO_PROGRESS`, `BUDGET_EXHAUSTED`, `STUCK_RED`, `ARCH_CHANGE_NEEDED`, `SPEC_AMBIGUOUS`, `SUSPICIOUS_TEST`.
New: `DESIGN_CHANGE_NEEDED` (needs Pipeline B design change), `TIER_UPGRADE`, `BASELINE_CHANGED` (visual diff awaiting human), `DISPUTE_UNRESOLVED` (Reacause maintained objection), `INVALID_REACAUSE_RECORD`.
All escalations produce the escalation report (v1 format) and freeze per §7.

## 13. Reacause Framework

### 13.1 Record
Stored in `docs/reacause/<task-id>/NN-<role>-<type>.md`, committed. `type` ∈ `deviation`, `rejection`, `defense`, `concession`, `acceptance`, `maintained`, `escalation`, `human-decision`.

Required sections (validator enforces presence and non-empty content):
```
Task: <id> · Role: <role> · Type: <type> · Responds-to: <record file or none>
## Restatement        (required when Responds-to is set: the other side's Cause and Reason in own words)
## Cause              (what triggered this: ticket constraint id, observation)
## Reason             (the decision and its evidence: links to tests, outputs, references)
## Way of thinking    (principles and trade-offs, priority order applied, alternatives rejected)
## What would change my mind
## Criterion          (required for concession / acceptance / maintained: which rule of §13.4/13.5 applied)
## Evidence           (list of reproducible references: test names, commands + output excerpts, file paths)
```
`human-decision` records are written by the human only (governance-class path pattern for that type; CODEOWNERS).

### 13.2 When records are required
Deviation from any ticket constraint (written at the moment of deviating), every rejection, defense, concession, acceptance, maintained objection, and escalation. Not for routine steps.

### 13.3 Tickets
Every ticket constraint is labeled `MUST` (business rules, ADRs, protected areas, security, explicit scope) or `PREFER` (approach, structure, naming). Shared priority order, written in `docs/kit/rules.md`:
`correctness > security > MUST constraints > maintainability > simplicity > performance > preference`.
MUST constraints cannot be won by defense; changing one goes through its gate (ADR / design approval / mockup) and the human.

### 13.4 Defending agent concedes if any is true
1. A MUST constraint is violated.
2. The other side's evidence refutes its claim.
3. Its own previously declared "What would change my mind" condition is met.
4. It cannot back the claimed benefit with evidence.
Reaction: `concession` record, then return to the ticket approach within the attempt budget.

### 13.5 Checking agent accepts the defense only if all are true (or its own declared condition is met)
1. The defense addresses its actual objection.
2. All MUST constraints still hold, verified by re-running checks itself.
3. Evidence is reproducible.
4. The benefit ranks above the PREFER constraint overridden, on the shared priority order.
Reaction: `acceptance` record, ticket amended (amendment noted in the record), task `resolved`, human notified (non-blocking). Otherwise `maintained` record naming the failed criterion → `awaiting_human` with both records.

### 13.6 Flow and bounds
`in_review → (reject) disputed → (defense) defense_review → resolved | awaiting_human → (human decide-dispute) resolved`. Exactly one defense round. While `disputed`/`defense_review`/`awaiting_human`, code edits for the task and merge are blocked.

### 13.7 Invalid moves
Appeal to authority, repetition without new evidence, changing the subject, editing tests or checks to win, conceding or accepting without a cited criterion. A record exhibiting a structurally detectable invalid move (missing Restatement, missing Criterion, no Evidence entries) is rejected by the validator (`INVALID_REACAUSE_RECORD`) and the dispute goes to the human. Semantic invalid moves (authority, subject change) are caught by the human at review; the validator does not attempt to judge them.

### 13.8 Notification on acceptance
Accepted defenses are listed in the session's final report and in the PR description (generated section "Reacause decisions") so the human sees them without acting.

## 14. Roles in this project

Role = subagent file in `.claude/agents/` (frontmatter: name, description, tools, model) plus a role contract in `.claude/kit/roles/` (responsibilities, skills it uses, definition of done, which Reacause record types it may write).

Roles delivered here: `backend-implementer`, `frontend-implementer`, `reviewer` (spec compliance then quality; uses superpowers requesting-code-review + kit checks; may write `rejection`, `acceptance`, `maintained`), `design-reviewer` (frontend: checks against design snapshot, UX rules, tiers; read-only). Orchestration stays in the main session running the pipeline skills. AI-features and Odoo roles are out of scope (later projects). Reviewers are read-only (tools restricted).

## 15. Delivery stages

1. **Core**: `workflow.json`, schema, `docs/kit/rules.md`, engine, invariant tests, engine tests, Reacause validator and dispute states.
2. **Backend port**: v1 as `backend-node` profile; v1 behaviors reproduced by engine tests (all v1 sample-repo cases must pass).
3. **Frontend**: design-token package + Style Dictionary, design snapshot + inventory + UX rules templates, tiers and mockup gate, baseline gate, `web-react`, `mobile-react-native`, `custom` profiles, `design-reviewer` + `frontend-implementer` roles, CI additions.

Pipelines and skills updated along the way: `agentic-kit-setup` (installs core + chosen profiles; asks `CODE_OWNERS`, `DESIGN_OWNERS`), `feature-pipeline` (tiers, Reacause, roles), `architecture-change-pipeline` generalized to also cover design-system changes, `session-scorecard` (add Reacause criteria).

## 16. CI additions

Single workflow, jobs per profile present in the repo:
- tests per profile; `boundaries`; frontend: `tokenLint`, `accessibility`, `visual` against committed baselines, `tokensBuild` + diff (generated files must match source).
- `arch-guard.sh` (v1) + `design-guard.sh` (same logic for `design_protected` paths and baselines, requiring an Accepted ADR for design-system changes and DESIGN_OWNERS review for baseline changes).
- `reacause-check.sh`: validates records changed in the PR; fails if any task in the PR has a dispute state other than `resolved`, determined from the records (last record of a dispute chain must be `acceptance`, `concession` or `human-decision`).
- `profile-check.sh`.
- CODEOWNERS: `CODE_OWNERS` for architecture/governance, `DESIGN_OWNERS` for tokens, design docs, mockups, baselines; `human-decision` records require an owner's review.
Branch protection (human action, documented in setup): require PR, code-owner review, required status checks, no bypass.

## 17. Constraints
- Claude Code hooks: PreToolUse (Edit/Write/MultiEdit/NotebookEdit, Bash), Stop; exit 2 blocks with stderr to Claude. Hooks load at session start.
- Bash + jq; Linux/macOS. Windows is out of scope for now (WSL works).
- GitHub for CI/CODEOWNERS.
- Superpowers skills remain the process base (brainstorming, writing-plans, subagent-driven-development, test-driven-development, verification-before-completion, requesting-code-review, finishing-a-development-branch). Only one TDD skill: `superpowers:test-driven-development`.
- Nothing from external plugins is added to the kit without the human's acceptance (ui-ux-pro-max accepted for: core skill, design-system, ui-styling).

## 18. Known limits (documented, not solved here)
- Local identity cannot be proven; GitHub CODEOWNERS is the identity check.
- Shell writes can bypass edit hooks; CI is the backstop.
- Visual tests can be flaky across environments; baselines should be generated in CI's environment (or a pinned container).
- Mobile visual/a11y automation is weaker than web.
- The Reacause validator checks structure, not argument quality.

## 19. Decisions after the builder check (2026-12-07)

These override any earlier text that conflicts with them.

### Behij's decisions
**19.1 Visual baselines: targeted GitHub job, human-approved.** No local baseline approval. A dedicated workflow `update-baselines.yml` (`workflow_dispatch`) takes inputs `branch`, `profile`, `targets` (the specific screenshot/test ids to rebuild) and `reason`. It regenerates **only those targets** in CI's environment and commits them to the PR branch. It runs in a GitHub Environment whose required reviewer is a DESIGN_OWNER, so only an owner can let it run; baseline paths are covered by CODEOWNERS (DESIGN_OWNERS), so the commit still needs owner review. Agents never trigger it: on a visual diff they escalate `BASELINE_CHANGED` with a baseline request (targets + reason + Reacause record). The job is a deterministic script; "agent" here means a narrowly described job definition, not an AI. The `kit.sh approve-baseline` command is removed; the `baseline` file class stays agent-read-only.

**19.2 Mobile visual and flow tests: nightly + before release.** Web `visual` stays required on every PR. Mobile `visual`/flow jobs run on a nightly schedule and on release branches/tags; a failure opens or updates an issue and blocks the release workflow, not individual PRs. Mobile behavior tests, token lint and accessibility checks still run on every PR.

**19.3 Definition of done per stage:** simulated tests (scripted hook payloads, CI scripts run locally) for every stage, **plus one real PR on a sandbox GitHub repo at the end of stages 2 and 3** proving required checks, CODEOWNERS review requests, branch protection blocking, and (stage 3) the baseline job. Behij provides or authorizes the sandbox repo before stage 2 ends.

### Builder-side calls (Claude), for Behij to check
**19.4 Reviewers stay read-only.** Reviewer and design-reviewer subagents have no write tools. They return their Reacause record text; the orchestrating main session writes it verbatim to `docs/reacause/` with the reviewer's role in the header.

**19.5 Role enforcement is not done by hooks.** The engine does not try to identify which subagent is acting. Record-type permissions per role are checked by the Reacause validator (header vs allowed types) and by review. The one hard rule in hooks: an agent can never write a record whose `Type` is `human-decision` (gate-edits checks the content, like ADR `Status: Accepted`); CODEOWNERS covers those records too.

**19.6 Committed records are the source of truth for disputes.** The engine derives a task's review/dispute state from its records in `docs/reacause/<task-id>/` (last record of the chain), locally and in CI alike. Local `state/` holds only the TDD/attempt state of the working copy. So `workflow.json` describes one task state machine, but review/dispute states are computed from records, not stored.

**19.7 Machine-readable component inventory.** `docs/design/inventory.json` is the encoding (component id, purpose, variants, states, and per-profile path globs); `docs/design/snapshot.md` keeps the prose and references it. A new file under a profile's `componentPaths` must match an inventory path glob or be listed in an approved mockup's `components.json` (`docs/design/mockups/<task-id>/components.json`); otherwise `TIER_UPGRADE`. `inventory.json` is `design_protected`.

**19.8 Mockup approval is committed.** `approve-mockup <task-id>` (human) writes `docs/design/mockups/<task-id>/APPROVED` (approver, date, mockup hash). The path is CODEOWNERS-covered (DESIGN_OWNERS), so the approval is identity-checked on GitHub; CI `design-guard.sh` verifies that new components are covered by inventory or an `APPROVED` mockup whose hash matches the mockup files.

**19.9 Transition table approved first.** Stage 1 starts with the builder drafting the full transition table in `docs/kit/rules.md` (states, events, actors, guards); Behij approves it before engine work starts. Invariants 5 and 6 apply to the TDD state machine plus the record-derived review states.

**19.10 v1 behaviors become a committed engine test suite.** The v1 sample-repo checks were ad hoc and are not stored. They are rebuilt as committed tests covering: src edit blocked without red; test files editable; `red-error` does not unlock; assertion red unlocks; green relocks; refactor only while green; budget exhaustion at 3 attempts; production edits frozen after escalation; `NO_PROGRESS` on same signature; same-task restart refused mid-budget; protected files locked in A and until approval in B; kit/governance files blocked; bash guard (direct test commands, kit state, human-only commands, CODEOWNERS, ADR acceptance); Stop hook blocks red, stuck-red escalation; ADR Proposed allowed / Accepted blocked / Accepted ADR read-only.

**19.11 Companion skills are part of this project.** The current drafts of `feature-pipeline`, `architecture-change-pipeline` and `session-scorecard` (shown to Behij as proposals, not stored in the workspace) are written into `/home/claude/kit/skills/` at the start of stage 1 and updated in stages 1 and 3.

**19.12 Fresh install only.** v1 has not been installed in any real repo, so no migration path is needed; setup installs v2 directly.

## 20. Left to the builder
- Exact JSON schema syntax, file naming inside `engine/`, and whether the engine is bash-only or bash + a small Node/Python helper for JSON-heavy logic (must not add runtime deps to user repos beyond jq unless the profile's stack already has them).
- Style Dictionary configuration details per reference profile.
- Exact stylelint/eslint rules for token lint.
- Wording of skills and templates, following v1 tone.
- How Maestro/Playwright screenshots are organized, as long as baselines live under a path covered by the `baseline` class.
