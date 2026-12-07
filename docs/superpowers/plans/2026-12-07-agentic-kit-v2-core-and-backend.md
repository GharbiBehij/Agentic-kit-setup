# Agentic Kit v2 — Stages 1–2 (Core + Backend Port) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the v1 backend kit with a stack-agnostic core whose rules live in `workflow.json`, port v1 as the `backend-node` profile, and add the Reacause Framework, all installable through the `agentic-kit-setup` skill.

**Architecture:** Bash + jq engine. Hooks are thin: they resolve the profile for a path, classify the file, read `workflow.json` and the per-task state, and decide. Rules live in data (`workflow.json`, `config.json`, profiles) whose human decision doc is `docs/kit/rules.md`. Reacause dispute state is derived from committed records, never stored.

**Tech Stack:** bash 5, jq 1.6+, git, GitHub Actions; target repos: Node (npm) for the `backend-node` profile.

**Spec:** `docs/superpowers/specs/2026-12-07-agentic-kit-core-frontend-design.md` (sections 1–9, 12–20; sections 10–11 and the frontend parts of 14–16 are Stage 3, planned separately).

## Amendment (2026-12-07, approved by Behij): plugin layout

The repo root is the Claude Code plugin `agentic-kit` (`.claude-plugin/plugin.json` + `marketplace.json`), published at `GharbiBehij/Agentic-kit-setup`. The installer skill moved from `agentic-kit-setup/` to `skills/agentic-kit-setup/`; every path in this plan written as `agentic-kit-setup/...` or `assets/...` means `skills/agentic-kit-setup/...`. Hooks stay installed per repo by the installer, never declared at plugin level. Task 15 validates the plugin (`tests/plugin.test.sh`, `claude plugin validate .` when available) instead of zipping `.skill` files. Work lands through a branch + pull request into `main`.

## Global Constraints

- Runtime dependencies in target repos: bash + jq only (spec §20). No Node/Python helper for the engine.
- Linux/macOS only (spec §17).
- `max_attempts` default 3, allowed 1–5; `defense_rounds` exactly 1 (spec §7).
- Priority order, verbatim: `correctness > security > MUST constraints > maintainability > simplicity > performance > preference` (spec §13.3).
- Human-only events: `approve-arch`, `approve-design`, `approve-mockup`, `clear-escalation`, `decide-dispute` (spec §7, with `approve-baseline` removed per §19.1).
- Escalation codes: `NO_PROGRESS`, `BUDGET_EXHAUSTED`, `STUCK_RED`, `ARCH_CHANGE_NEEDED`, `SPEC_AMBIGUOUS`, `SUSPICIOUS_TEST`, `DESIGN_CHANGE_NEEDED`, `TIER_UPGRADE`, `BASELINE_CHANGED`, `DISPUTE_UNRESOLVED`, `INVALID_REACAUSE_RECORD` (spec §12).
- Reacause record types: `deviation`, `rejection`, `defense`, `concession`, `acceptance`, `maintained`, `escalation`, `human-decision` (spec §13.1).
- Hooks block with exit code 2 and a message on stderr starting `[agentic-kit] BLOCKED:`.
- Default `CODE_OWNERS` is asked at setup; shipped example value `@GharbiBehij` (never kept silently for another repo).
- Only TDD skill referenced: `superpowers:test-driven-development`.

## Review Focus

1. **Broken or missing kit config** (`workflow.json`, `config.json`, a profile with invalid JSON): hooks must **fail closed** (block production/protected edits with a clear message), never allow everything. Test in Task 5.
2. **`jq` not installed**: hooks must block with "jq is required" instead of crashing into an allow. Test in Task 5.
3. **Test output where no failure pattern matches**: the failure signature must fall back to the normalized last 40 lines, otherwise every red hashes to the same empty value and triggers a false `NO_PROGRESS`. Test in Task 6.
4. **A legitimate test named after an error type** (e.g. "throws TypeError on null input"): must be classified as an assertion failure, not an error. `errorPatterns` match error lines at line start (`^\s*(TypeError|ReferenceError|SyntaxError):`), not anywhere. Test in Task 6.
5. **Paths outside the repo and paths with spaces**: a file outside `CLAUDE_PROJECT_DIR` classifies as `other`; `src/my file.ts` classifies as `logic`. Test in Task 4.

---

## File Structure

Everything lives in `/home/claude/kit` (git repo). The installable kit is the skill folder; its `assets/` mirror the target repo layout.

```
kit/
  agentic-kit-setup/
    SKILL.md
    scripts/install.sh                      # Task 13
    assets/
      .claude/kit/workflow.json             # Task 3
      .claude/kit/config.json               # Task 4
      .claude/kit/profiles/schema.json      # Task 4
      .claude/kit/profiles/backend-node.json
      .claude/kit/profiles/custom.template.json
      .claude/kit/engine/lib.sh             # Task 5
      .claude/kit/engine/profile.sh         # Task 4
      .claude/kit/engine/run-tests.sh       # Task 6
      .claude/kit/engine/kit.sh             # Task 7
      .claude/kit/engine/reacause.sh        # Task 11
      .claude/hooks/gate-edits.sh           # Task 8
      .claude/hooks/guard-bash.sh           # Task 9
      .claude/hooks/require-green.sh        # Task 10
      .claude/settings.hooks.json           # Task 13
      .claude/agents/backend-implementer.md # Task 14
      .claude/agents/reviewer.md            # Task 14
      ci/agentic-kit.yml  ci/arch-guard.sh  ci/reacause-check.sh  ci/profile-check.sh
      ci/dependency-cruiser.cjs  ci/CODEOWNERS.template            # Task 12 (profile-check: Task 4)
      templates/CLAUDE.md  templates/docs/...                       # Task 13
      templates/docs/kit/rules.md                                   # Task 2
      templates/docs/reacause/RECORD.template.md  templates/docs/tickets/TICKET.template.md  # Task 11
  skills/feature-pipeline/SKILL.md  skills/architecture-change-pipeline/SKILL.md  skills/session-scorecard/SKILL.md  # Tasks 1, 14
  tests/run.sh  tests/lib/assert.sh  tests/lib/sandbox.sh                         # Task 1
  tests/invariants/workflow.test.sh                                              # Task 3
  tests/engine/*.test.sh  tests/ci/*.test.sh  tests/e2e/install.test.sh          # Tasks 4–13
```

v1 files in `agentic-kit-setup/assets/{tdd,hooks,ci,templates,examples}` are moved or deleted by the tasks that replace them; `assets/examples/` (errors.ts + spec) is kept as-is.

---

### Task 1: Repo, test harness, sandbox, companion skill drafts

**Files:**
- Create: `tests/run.sh`, `tests/lib/assert.sh`, `tests/lib/sandbox.sh`, `tests/selftest.test.sh`
- Create: `skills/feature-pipeline/SKILL.md`, `skills/architecture-change-pipeline/SKILL.md`, `skills/session-scorecard/SKILL.md` (verbatim from the proposals shown to Behij on 2026-12-06; the orchestrator supplies the text)
- Create: `.gitignore` (`*.skill`, `tmp/`)

**Interfaces:**
- Produces:
  - `tests/run.sh [file...]` — sources each `*.test.sh` (default: all under `tests/`), runs every function named `test_*` in a subshell, prints `PASS name` / `FAIL name: msg`, exits non-zero if any fail.
  - `assert.sh`: `assert_eq <expected> <actual> [msg]`, `assert_exit <code> <cmd...>`, `assert_contains <haystack> <needle> [msg]`, `assert_file <path>`, `assert_no_file <path>`.
  - `sandbox.sh`: `sandbox_new [profiles]` → creates a temp git repo, runs `install.sh --target "$SB" --profiles "${1:-backend-node}" --code-owners @owner --yes` (stubbed until Task 13: copies assets directly), sets `SB` and `CLAUDE_PROJECT_DIR`, installs a fake test runner `$SB/fake-tests.sh` reading `$SB/.fake-result`; `fake_tests <pass|fail1|fail2|error|silent|named-typeerror>`; `hook_edit <relpath> [content]` (JSON on stdin to gate-edits, echoes exit code); `hook_edit_replace <relpath> <old> <new>`; `hook_bash <cmd>`; `hook_stop <true|false>`; `kit <args>`; `run_tests [args]`.
  - Fake runner outputs: `fail1` → `✕ rejects expired plan (5 ms)` + `Expected: false Received: true`; `fail2` → `✕ activates plan (7 ms)` + `Expected: active Received: pending`; `error` → `TypeError: Cannot read properties of undefined`; `silent` → `exit 1` with output `oops`; `named-typeerror` → `✕ throws TypeError on null input` + `Expected: TypeError Received: undefined`.

- [ ] **Step 1:** `git init` in `/home/claude/kit`, add `.gitignore`, commit existing v1 files as baseline (`chore: v1 baseline`).
- [ ] **Step 2: Write the failing test** `tests/selftest.test.sh`: `test_assert_eq_passes`, `test_assert_exit_checks_code` (`assert_exit 2 bash -c 'exit 2'`), `test_sandbox_creates_git_repo` (`sandbox_new; assert_file "$SB/.git/HEAD"`).
- [ ] **Step 3:** Run `bash tests/run.sh tests/selftest.test.sh` → FAIL (files missing).
- [ ] **Step 4:** Implement `run.sh`, `assert.sh`, `sandbox.sh` (sandbox_new copies `agentic-kit-setup/assets/.claude` into `$SB/.claude` until Task 13 replaces it with `install.sh`).
- [ ] **Step 5:** Run → PASS.
- [ ] **Step 6:** Write the three companion skill drafts verbatim; commit `chore: test harness, sandbox, companion skill drafts`.

---

### Task 2: Kit rules decision doc — **human approval checkpoint**

**Files:**
- Create: `agentic-kit-setup/assets/templates/docs/kit/rules.md`

**Interfaces:**
- Produces the decision layer that Task 3's invariants are hard-coded from. Must contain these exact sections: `## States`, `## Events and actors`, `## Transitions` (one table row per transition: from | event | actor | to | requires), `## Review states (derived from Reacause records)`, `## Human-only events`, `## Budgets`, `## Escalation codes`, `## Priority order`, `## Invariants` (spec §7 items 1–6).

Content to encode (from spec §7, §13, §19.6):
- TDD task machine: `none`, `red`, `red-error`, `implementing`, `green`, `refactoring`, `escalated`, `done`. Events (actor): `test_red` (system), `test_error` (system), `test_green` (system), `edit_logic` (agent), `mode_refactor` (agent), `mode_tdd` (agent), `finish` (agent), `escalate` (system|agent), `clear-escalation` (human), `task_start` (agent).
- Transitions: none→red (test_red); none→red-error (test_error); red-error→red (test_red); red-error→red-error (test_error); red→implementing (edit_logic); implementing→implementing (test_red, test_error, edit_logic); implementing→green (test_green); red→green (test_green); green→red (test_red); green→refactoring (mode_refactor); refactoring→refactoring (edit_logic, test_red, test_error); refactoring→green (test_green); green→done (finish); *→escalated (escalate); escalated→none (clear-escalation, human); done→none and *→none (task_start, agent, only when attempts = 0 or new task id).
- Review machine (derived): `in_review`, `disputed`, `defense_review`, `awaiting_human`, `resolved`; record types as events: rejection: in_review→disputed; defense: disputed→defense_review; concession: disputed→resolved, defense_review→resolved; acceptance: defense_review→resolved; maintained: defense_review→awaiting_human; escalation: *→awaiting_human; human-decision (human): awaiting_human→resolved, disputed→resolved. `deviation` does not change state.

- [ ] **Step 1:** Write `rules.md` with the sections and tables above, in plain language plus tables.
- [ ] **Step 2:** Commit `docs: kit rules decision doc (draft)`.
- [ ] **Step 3: STOP — send `rules.md` to Behij and wait for approval.** Apply requested changes, recommit. Do not start Task 3 before explicit approval (spec §19.9).

---

### Task 3: `workflow.json` + invariant tests

**Files:**
- Create: `agentic-kit-setup/assets/.claude/kit/workflow.json`
- Test: `tests/invariants/workflow.test.sh`

**Interfaces:**
- Consumes: approved `rules.md` (Task 2).
- Produces `workflow.json` with keys: `version` (1), `budgets` {`max_attempts`: 3, `defense_rounds`: 1}, `states` [..], `events` {name: {actors: [..]}}, `transitions` [{from, event, to}] (`from: "*"` allowed), `review` {`states` [..], `transitions` [{from, record, to}]}, `human_only_events` [..], `escalation_codes` {CODE: target_state}, `file_classes` [..], `class_rules` {class: "open"|"tdd"|"style"|"locked"|"protected"|"design_protected"|"governance"|"other"}.

- [ ] **Step 1: Write the failing tests** — hard-coded from `rules.md`, never derived from `workflow.json`:
  - `test_agent_cannot_leave_escalated`: every transition with `from` ∈ {`escalated`} has an event whose actors equal `["human"]`.
  - `test_human_only_events_have_only_human_actor`: for each of `approve-arch approve-design approve-mockup clear-escalation decide-dispute` (literal list in the test), `.events[e].actors == ["human"]`.
  - `test_every_escalation_code_leads_to_waiting_state`: for each of the 11 literal codes, target ∈ {`escalated`, `awaiting_human`}.
  - `test_budgets`: `defense_rounds == 1`; `1 <= max_attempts <= 5`.
  - `test_every_state_reaches_done`: BFS over transitions (jq) from each TDD state reaches `done` (`escalated` via `clear-escalation`).
  - `test_review_waiting_states_exit_only_via_resolved`: from `disputed` and `awaiting_human`, no review transition targets anything but `defense_review`, `resolved`, `awaiting_human`; `awaiting_human` exits only via `human-decision`.
  - `test_no_approve_baseline_event`: `.events | has("approve-baseline") == false` (spec §19.1).
- [ ] **Step 2:** Run `bash tests/run.sh tests/invariants` → FAIL (file missing).
- [ ] **Step 3:** Write `workflow.json` encoding `rules.md`.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): workflow.json with invariant tests`.

---

### Task 4: Global config, profile schema, `backend-node` profile, profile resolution, `profile-check.sh`

**Files:**
- Create: `assets/.claude/kit/config.json`, `assets/.claude/kit/profiles/{schema.json,backend-node.json,custom.template.json}`, `assets/.claude/kit/engine/profile.sh`, `assets/ci/profile-check.sh`
- Test: `tests/engine/profile.test.sh`, `tests/ci/profile-check.test.sh`

**Interfaces:**
- `config.json`: `code_owners` ("@GharbiBehij"), `design_owners` ("@GharbiBehij"), `protected` (regex, v1 `PROTECTED_REGEX` value), `design_protected` (regex, `(^|/)(packages/design-tokens/tokens/|docs/design/(snapshot\.md|ux-rules\.md|inventory\.json))`), `governance` (regex covering `^\.claude/(kit|hooks|agents)/`, `^\.claude/settings\.json$`, `^\.github/`, `^ci/`, `^CLAUDE\.md$`, `^docs/kit/rules\.md$`), `kit_internal` (`^\.claude/kit/state/`).
- Profile fields per spec §8. `backend-node.json`: `appliesTo` `["**"]`, `testCommand` `"npm test --"`, `fileClasses.logic` `"(^|/)src/"`, `fileClasses.test` = v1 `TEST_REGEX`, `style`/`generated`/`baseline` `null`, `errorPatterns` `["^\\s*(TypeError|ReferenceError|SyntaxError|RangeError):", "Cannot find module", "^\\s*TS[0-9]{4}:", "is not a function$"]`, `failurePatterns` `["✕|✗|×", "^\\s*(Expected|Received)", "FAIL "]`, `checks.boundaries` `"npx depcruise --config .dependency-cruiser.cjs src"`.
- `profile.sh` functions:
  - `profile_for_path <relpath>` → prints profile name, or nothing if no match; most specific glob wins (longest literal prefix); exits 3 on a tie.
  - `classify <relpath>` → prints one class. Order: kit_internal/governance → `governance`; `protected` → `protected`; `design_protected` → `design_protected`; then the profile's `test`, `generated`, `baseline`, `style`, `logic`; else `other`. Path outside repo → `other`.
  - `profile_get <name> <jq-path>` → prints value (raw).
- `profile-check.sh [dir]` → validates every `*.json` in `.claude/kit/profiles/` except `*.template.json` against required fields (jq-based, no external validator), checks no `appliesTo` tie for sample paths, exits 1 with a list of errors.

- [ ] **Step 1: Write failing tests**: `test_src_is_logic` (`classify src/plan.ts` = `logic`); `test_spec_is_test` (`src/plan.spec.ts` = `test`); `test_space_in_path` (`src/my file.ts` = `logic`); `test_outside_repo_is_other` (`/etc/passwd` = `other`); `test_contracts_protected`; `test_settings_governance`; `test_codeowners_governance` (`.github/CODEOWNERS`); `test_unknown_dir_other` (`README.md` = `other`); `test_profile_tie_exits_3` (two profiles both `apps/**` → `profile_for_path apps/x.ts` exit 3); `test_profile_check_missing_field_fails` (profile without `testCommand` → exit 1, message names the field); `test_profile_check_valid_passes`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement files above.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): config, profiles, classification`.

---

### Task 5: Engine library (state, workflow queries, fail-closed loading)

**Files:**
- Create: `assets/.claude/kit/engine/lib.sh` (replaces v1 `assets/tdd/lib.sh`, deleted in Task 13)
- Test: `tests/engine/lib.test.sh`

**Interfaces:**
- Produces (all sourced via `source "$CLAUDE_PROJECT_DIR/.claude/kit/engine/lib.sh"`):
  - Variables: `ROOT`, `KIT` (`$ROOT/.claude/kit`), `STATE` (`$KIT/state`).
  - `kit_load` — checks `jq` on PATH and that `workflow.json`, `config.json` and all profiles parse; on failure prints `[agentic-kit] BLOCKED: kit configuration unavailable: <reason>` to stderr and returns 2. Hooks call `kit_load || exit 2` (fail closed).
  - `task_id` → current task id or `-`. Per-task state dir: `$STATE/tasks/<id>/`.
  - `tstate_get <key> [default]`, `tstate_set <key> <value>` (current task); `bstate_get/bstate_set` (branch-level: `pipeline`, `arch_approved`, `design_approved`, `escalated`).
  - `wf_next <state> <event>` → next state or empty if not allowed (handles `from: "*"`).
  - `wf_event_actors <event>` → space-separated actors.
  - `cfg <jq-path>` → raw value from `config.json`.
  - `block <msg>` → stderr `[agentic-kit] BLOCKED: <msg>`, exit 2.
  - `escalate <CODE> <detail>` → sets branch `escalated=<CODE>`, sets task state via `wf_next <state> escalate`, prints the v1 escalation message (code, detail, "write the escalation report", human clears with `.claude/kit/engine/kit.sh clear-escalation`).
  - `relpath <abs-or-rel>` → repo-relative path, or the input unchanged if outside `ROOT`.

- [ ] **Step 1: Write failing tests**: `test_wf_next_red_to_implementing` (`wf_next red edit_logic` = `implementing`); `test_wf_next_disallowed_empty` (`wf_next none edit_logic` = ``); `test_wf_star_escalate` (`wf_next green escalate` = `escalated`); `test_kit_load_fails_on_corrupt_workflow` (write `{` into workflow.json → `kit_load` returns 2, stderr contains `kit configuration unavailable`); `test_kit_load_fails_without_jq` (`PATH=/nonexistent kit_load` → 2, stderr contains `jq is required`); `test_kit_load_fails_on_corrupt_profile`; `test_relpath_outside`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat(core): engine library with fail-closed loading`.

---

### Task 6: `run-tests.sh` (results → transitions, attempts, signatures, escalations)

**Files:**
- Create: `assets/.claude/kit/engine/run-tests.sh` (replaces v1 `assets/tdd/run-tests.sh`)
- Test: `tests/engine/run-tests.test.sh`

**Interfaces:**
- `run-tests.sh [--profile <name>] [args...]`: no `--profile` → all profiles that have at least one tracked file, run in order; `args` → partial run (never clears `dirty`). Classifies each run: exit 0 → `test_green`; output matches any profile `errorPatterns` line → `test_error`; else `test_red`. Applies `wf_next`. Attempt = a run after a `logic` edit (task flag `src_edited`) that is not green; `attempts >= max_attempts` → `escalate BUDGET_EXHAUSTED`; same signature as previous attempt → `escalate NO_PROGRESS`. Signature = sha1 (first 12 chars) of normalized lines matching `failurePatterns` (digits → `N`, timings stripped); if none match, normalized last 40 lines. Prints `[agentic-kit] GREEN|RED|RED (error)…` lines as v1. Exit code = test command's exit code.

- [ ] **Step 1: Write failing tests** (sandbox): `test_green_records_green`; `test_assertion_red`; `test_error_red` (`error` → state `red-error`); `test_named_typeerror_is_assertion` (`named-typeerror` → `red`, not `red-error`); `test_budget_exhausted_after_3_attempts` (fail1/fail2 alternating after `hook_edit src/a.ts` each time → third attempt escalates `BUDGET_EXHAUSTED`); `test_no_progress_same_signature` (fail1, edit, fail2, edit, fail2 → `NO_PROGRESS`); `test_silent_failures_not_false_no_progress` (silent output changes `oops1`/`oops2` between attempts → no `NO_PROGRESS` after 2 attempts); `test_partial_green_keeps_dirty`.
- [ ] **Step 2–4:** Run → FAIL; implement; run → PASS.
- [ ] **Step 5:** Commit `feat(core): run-tests with transitions and escalations`.

---

### Task 7: `kit.sh` control CLI

**Files:**
- Create: `assets/.claude/kit/engine/kit.sh` (replaces v1 `assets/tdd/kit.sh`)
- Test: `tests/engine/kit.test.sh`

**Interfaces:**
- Commands: `status` (one line: pipeline, task, state, mode, attempts/max, arch-approved, design-approved, escalated, dirty, review state of task via Task 11's `reacause_task_state` when available, else `-`); `task <id>` (event `task_start`; refused with exit 1 if `<id>` equals current task and attempts > 0); `mode tdd|refactor` (events `mode_tdd`/`mode_refactor`, refused if `wf_next` is empty); `pipeline A|B` (A clears `arch_approved` and `design_approved`); human-only: `approve-arch`, `approve-design` (require pipeline B), `clear-escalation` (clears branch `escalated`, task → `none`, attempts 0).

- [ ] **Step 1: Write failing tests**: `test_task_start_resets`; `test_same_task_restart_refused_mid_budget`; `test_refactor_only_from_green` (`mode refactor` from `none` → exit 1); `test_pipeline_a_clears_approvals`; `test_approve_arch_requires_pipeline_b`; `test_clear_escalation_resets`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Commit `feat(core): kit control CLI`.

---

### Task 8: `gate-edits.sh`

**Files:**
- Create: `assets/.claude/hooks/gate-edits.sh` (replaces v1 version)
- Test: `tests/engine/gate-edits.test.sh`

**Interfaces:**
- PreToolUse for Edit|Write|MultiEdit|NotebookEdit. Order of checks: `kit_load || exit 2`; class `governance` → block; ADR rules (v1: agent may write `Status: Proposed` only; existing Accepted ADR read-only); Reacause rule: new content containing `^Type:\s*human-decision` under `docs/reacause/` → block; escalation freeze (branch `escalated` set) blocks `logic`, `protected`, `design_protected`; dispute freeze: if `reacause_task_state <task>` ∈ {`disputed`,`defense_review`,`awaiting_human`} → block `logic`; `protected` → v1 pipeline/approval rule (`arch_approved`); `design_protected` → same with `design_approved`; `generated`/`baseline` → always block (frontend; no files in backend profile yet); `logic` → allowed iff task state ∈ {`red`,`implementing`,`refactoring`} (from `green` with mode refactor the state is `refactoring`); on allow fire `edit_logic` (state transition) and set flags `src_edited`, `dirty`. Messages reuse v1 wording.
- Consumes: Task 5 lib, Task 4 `classify`, Task 11 `reacause_task_state` (source if present; treat as `none` if the file is missing so Task 8 can land before Task 11).

- [ ] **Step 1: Write failing tests** (port of v1 cases, spec §19.10): `test_src_blocked_without_red`; `test_test_file_always_editable`; `test_red_error_does_not_unlock`; `test_assertion_red_unlocks`; `test_green_relocks`; `test_refactor_allowed_from_green`; `test_frozen_after_escalation`; `test_protected_locked_in_A`; `test_protected_locked_in_B_until_approved`; `test_protected_open_after_approve_arch`; `test_governance_blocked` (settings.json, CODEOWNERS, `.claude/kit/workflow.json`); `test_adr_proposed_allowed`; `test_adr_accepted_blocked_write`; `test_adr_accepted_blocked_edit` (old Proposed → new Accepted); `test_accepted_adr_readonly`; `test_human_decision_record_blocked`; `test_dispute_freezes_logic` (records making the task `disputed` → src edit blocked).
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Commit `feat(core): edit gate on workflow.json`.

---

### Task 9: `guard-bash.sh`

**Files:**
- Create: `assets/.claude/hooks/guard-bash.sh` (replaces v1)
- Test: `tests/engine/guard-bash.test.sh`

**Interfaces:**
- Blocks (best effort, as v1): commands referencing `.claude/kit/(state|workflow.json|config.json|profiles)`, `.claude/hooks`, `.claude/settings.json`, `.github/CODEOWNERS`, kit CI files (except running `bash ci/<script>.sh`); human-only commands (`kit.sh` + any of the human-only events); commands containing `docs/adr` and `Accepted`; commands containing `docs/reacause` and `human-decision`; direct test runner commands (any profile's `testCommand` first word or v1 patterns: jest, vitest, npm/pnpm/yarn test) unless the command contains `run-tests.sh`.

- [ ] **Step 1: Write failing tests**: `test_npm_test_blocked`; `test_run_tests_allowed`; `test_kit_state_write_blocked`; `test_human_only_blocked` (each of the 5 human-only commands); `test_adr_accept_via_sed_blocked`; `test_codeowners_write_blocked`; `test_human_decision_via_shell_blocked`; `test_git_status_allowed`; `test_ci_script_run_allowed`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Commit `feat(core): bash guard`.

---

### Task 10: `require-green.sh` (Stop hook)

**Files:**
- Create: `assets/.claude/hooks/require-green.sh` (replaces v1)
- Test: `tests/engine/require-green.test.sh`

**Interfaces:**
- v1 behavior on the new engine: `kit_load || exit 0` (a broken kit must not trap the session at Stop; edits are already fail-closed) — exit 0 and print the load error; escalated → exit 0; not `dirty` → exit 0; `stop_hook_active == true` and no `src_edited` → `escalate STUCK_RED`, exit 0; else run `run-tests.sh` (full) → green exit 0, red exit 2 with last 25 lines.

- [ ] **Step 1: Write failing tests**: `test_clean_stop`; `test_red_blocks_stop`; `test_stuck_red_escalates`; `test_fixed_stop_passes`; `test_broken_kit_does_not_trap_stop`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Commit `feat(core): stop hook`.

---

### Task 11: Reacause validator, derived review state, templates

**Files:**
- Create: `assets/.claude/kit/engine/reacause.sh`, `assets/templates/docs/reacause/RECORD.template.md`, `assets/templates/docs/tickets/TICKET.template.md`
- Test: `tests/engine/reacause.test.sh`

**Interfaces:**
- Record file name: `docs/reacause/<task-id>/<NN>-<role>-<type>.md`, `NN` two digits. Header line: `Task: <id> · Role: <role> · Type: <type> · Responds-to: <file|none>`.
- `reacause_validate <file>` → exit 0, or exit 1 printing one error per line. Rules: header present and fields match file name; type ∈ the 8 types; sections `## Cause`, `## Reason`, `## Way of thinking`, `## What would change my mind`, `## Evidence` present and non-empty (CRLF tolerated); `## Restatement` required when Responds-to ≠ none; `## Criterion` required for `concession`/`acceptance`/`maintained` and must cite a criterion id: `C1`–`C4` for concession (spec §13.4 items 1–4), `A1`–`A5` for acceptance and maintained (spec §13.5 items 1–4 plus the declared-condition clause as `A5`); the ids and their wording are listed in the record template; `## Evidence` must have at least one `- ` list item.
- `reacause_task_state <task-id>` → `none` if no records, else replays records in `NN` order through `workflow.json` `review.transitions` starting from `in_review`; prints the state; prints `invalid` if a record is invalid or a transition is not allowed (callers treat `invalid` like `awaiting_human` and escalate `INVALID_REACAUSE_RECORD`).
- Ticket template: constraints table with columns `ID | Constraint | MUST/PREFER | Source`.

- [ ] **Step 1: Write failing tests**: `test_valid_record_passes`; `test_missing_restatement_fails`; `test_missing_criterion_on_acceptance_fails`; `test_bad_criterion_id_fails`; `test_empty_evidence_fails`; `test_crlf_record_valid`; `test_state_rejection_disputed`; `test_state_defense_then_acceptance_resolved`; `test_state_maintained_awaiting_human`; `test_state_human_decision_resolves`; `test_state_two_defenses_invalid` (second defense after defense_review → `invalid`, enforcing one round); `test_state_no_records_none`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Run the full suite `bash tests/run.sh` (Task 8's dispute test now uses the real function) → PASS.
- [ ] **Step 6:** Commit `feat(core): Reacause validator and derived review state`.

---

### Task 12: CI scripts and workflow

**Files:**
- Modify→move: `assets/ci/arch-guard.sh` (read `protected` from `.claude/kit/config.json` via jq instead of sourcing `config.sh`)
- Create: `assets/ci/reacause-check.sh`, update `assets/ci/agentic-kit.yml`, keep `assets/ci/dependency-cruiser.cjs`, update `assets/ci/CODEOWNERS.template` (add `__DESIGN_OWNERS__` lines for `/packages/design-tokens/`, `/docs/design/`, and `__CODE_OWNERS__` for `/docs/reacause/**/*-human-decision.md`)
- Test: `tests/ci/arch-guard.test.sh`, `tests/ci/reacause-check.test.sh`

**Interfaces:**
- `reacause-check.sh <base>`: validates every record changed in `<base>...HEAD`; for every task dir touched, `reacause_task_state` must be `none` or `resolved`; exits 1 listing failures. Also generates `tmp/reacause-summary.md` listing accepted defenses (for the PR description, spec §13.8).
- `agentic-kit.yml`: jobs `checks` (npm ci; `bash .claude/kit/engine/run-tests.sh` is NOT used in CI — CI runs each profile's `testCommand` via `jq` loop; boundaries check per profile; `bash ci/arch-guard.sh`; `bash ci/reacause-check.sh`; `bash ci/profile-check.sh`), `fetch-depth: 0`.

- [ ] **Step 1: Write failing tests** (temp git repos with a `main` branch and a feature branch): `test_arch_guard_no_protected_change_passes`; `test_arch_guard_protected_without_adr_fails`; `test_arch_guard_proposed_adr_fails`; `test_arch_guard_accepted_adr_passes`; `test_arch_guard_reads_config_json`; `test_reacause_check_open_dispute_fails`; `test_reacause_check_resolved_passes`; `test_reacause_check_invalid_record_fails`; `test_reacause_summary_lists_acceptance`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** `bash -n` and `yq`-free YAML sanity: `grep -q "fetch-depth: 0" assets/ci/agentic-kit.yml`.
- [ ] **Step 6:** Commit `feat(ci): config-driven arch guard, Reacause check`.

---

### Task 13: Installer, setup skill, templates, end-to-end install test

**Files:**
- Create: `agentic-kit-setup/scripts/install.sh`, `assets/.claude/settings.hooks.json` (hook commands point to `.claude/hooks/*.sh`)
- Modify: `agentic-kit-setup/SKILL.md` (v2 layout, profiles, `config.json`, asks `CODE_OWNERS` and `DESIGN_OWNERS`, branch protection step, Reacause + tickets, links to `docs/kit/rules.md`); `assets/templates/CLAUDE.md` (v2 commands: `.claude/kit/engine/run-tests.sh`, `.claude/kit/engine/kit.sh`; Reacause rules; roles)
- Delete: `assets/tdd/`, old `assets/hooks/`, `assets/settings.hooks.json` (v1 location)
- Modify: `tests/lib/sandbox.sh` to use `install.sh`
- Test: `tests/e2e/install.test.sh`

**Interfaces:**
- `install.sh --target <dir> --profiles <p1[,p2]> --code-owners "<handles>" [--design-owners "<handles>"] [--yes]`: refuses if `<dir>` is not a git repo or is on the default branch without `--yes`; copies `assets/.claude/kit/{workflow.json,config.json,engine}`, chosen profiles, hooks, agents; merges `settings.hooks.json` into `.claude/settings.json` with jq (appending to existing hook arrays); writes `config.json` owners; generates `.github/CODEOWNERS` from the template (merging with an existing file); copies CI files and templates without overwriting existing files; appends `.claude/kit/state/` to `.gitignore`; `chmod +x` scripts; prints a summary.

- [ ] **Step 1: Write failing tests**: `test_install_creates_layout`; `test_install_merges_existing_settings` (pre-existing `settings.json` with another hook keeps it); `test_install_codeowners_generated` (contains `@owner`, no `__CODE_OWNERS__`); `test_install_does_not_overwrite_claude_md`; `test_install_refuses_non_git`; `test_e2e_v1_behaviors` (after install: src blocked → red → edit allowed → green → relocked → snapshot locked in A).
- [ ] **Step 2–4:** FAIL → implement → PASS; switch sandbox to `install.sh`; run full suite → PASS.
- [ ] **Step 5:** Commit `feat(setup): installer and v2 setup skill`.

---

### Task 14: Roles and companion skill updates

**Files:**
- Create: `assets/.claude/agents/backend-implementer.md`, `assets/.claude/agents/reviewer.md`, `assets/.claude/kit/roles/{backend-implementer,reviewer}.md`
- Modify: `skills/feature-pipeline/SKILL.md`, `skills/architecture-change-pipeline/SKILL.md`, `skills/session-scorecard/SKILL.md`
- Test: `tests/e2e/agents.test.sh`

**Interfaces:**
- Agent frontmatter: `name`, `description`, `tools`, `model`. `backend-implementer`: tools `Read, Grep, Glob, Edit, Write, Bash`; body: one task only, `kit.sh task <id>`, TDD skill, tests via `run-tests.sh`, Reacause `deviation` record text returned to the orchestrator at the moment of deviating, `defense`/`concession` per spec §13.4, escalation report on any `ESCALATE`. `reviewer`: tools `Read, Grep, Glob, Bash` (no Edit/Write, spec §19.4); body: spec compliance then quality (superpowers:requesting-code-review), runs checks itself, returns `rejection`/`acceptance`/`maintained` record text with criterion ids.
- Role contracts list allowed record types per role (implementer: deviation, defense, concession, escalation; reviewer: rejection, acceptance, maintained, escalation).
- Skill updates: paths `.claude/tdd/` → `.claude/kit/engine/`; feature-pipeline gains steps "orchestrator writes subagent Reacause records verbatim", ticket MUST/PREFER, dispute flow and one defense round, notification of accepted defenses in final report and PR; architecture-change-pipeline mentions `approve-design` for design-system changes (Stage 3 completes it); scorecard adds criterion "6. Reacause records complete; disputes resolved within one round or escalated".

- [ ] **Step 1: Write failing tests**: `test_reviewer_has_no_write_tools` (frontmatter `tools` line lacks `Edit` and `Write`); `test_agents_reference_v2_paths` (no `.claude/tdd/` string in agents or skills); `test_skills_mention_reacause`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Commit `feat(roles): implementer and reviewer agents; skills updated`.

---

### Task 15: Package, full verification, sandbox PR (stage 2 done criterion)

**Files:**
- Create: `scripts/package.sh` (zips `agentic-kit-setup/` → `agentic-kit-setup.skill`, each `skills/*` → `<name>.skill`)

- [ ] **Step 1:** Run `bash tests/run.sh` → all PASS; record the count.
- [ ] **Step 2:** `bash scripts/package.sh` → `.skill` files exist; `unzip -l` shows `SKILL.md` at the folder root.
- [ ] **Step 3: STOP — ask Behij for the sandbox GitHub repo** (spec §19.3). Then: install with `install.sh`, push, enable branch protection (human), open PRs that (a) change `docs/architecture/snapshot.md` without an ADR → `agentic-kit / checks` fails; (b) add an Accepted ADR → passes and requests `@GharbiBehij` review; (c) add an open-dispute Reacause chain → fails. Record results in `docs/superpowers/plans/2026-12-07-stage2-sandbox-results.md`.
- [ ] **Step 4:** Commit `chore: package v2 and record sandbox verification`; deliver `.skill` files to Behij.
