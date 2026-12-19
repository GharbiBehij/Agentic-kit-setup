# CLAUDE.md

## How we work here (agentic kit)
- Feature, bugfix or refactor inside the current architecture → use the `feature-pipeline` skill.
- Anything that changes architecture, module boundaries, `packages/contracts`, business rules or the error policy → use the `architecture-change-pipeline` skill.
- TDD skill: `superpowers:test-driven-development` only (do not use other TDD skills).
- Bugs: `superpowers:systematic-debugging` first, then a failing test that reproduces the bug.
- Run tests ONLY through `.claude/tdd/run-tests.sh` (add a spec path to run one file). This is how red/green is recorded.
- Implementation tasks run one at a time: the TDD gate state is shared, so no parallel implementation agents.
- Never edit `.claude/tdd/`, `.claude/hooks/` or `.claude/settings.json`. Never run `kit.sh approve-arch` or `kit.sh clear-escalation`: those are human-only.
- Strict tasks (the human runs `kit.sh strict add <task-id>`; you may only run `kit.sh suggest-strict "<reason>"`): run `kit.sh step <n>` at each step, write a Reacause snapshot at the end of each step, and read the previous snapshot before acting. See the `reacause-snapshot` skill. Never run `kit.sh strict`: it is human-only.
- If a hook blocks you, do not work around it. Follow its message, or escalate.

## Source of truth (read before brainstorming or planning)
@docs/architecture/snapshot.md
@docs/business-rules.md
@docs/error-policy.md
- Decisions live in `docs/adr/`. Never contradict an Accepted ADR without a new ADR.

## Hard rules
- No production code without a failing test first, and the failure must be an assertion, not an error.
- Three test layers: invariant tests (business rules, hard-coded), conformance tests (derived from contracts), scenario tests (real-life flows with fakes).
- Fake only external boundaries (LLM, payments, third-party APIs). Never call real ones in tests.
- Schemas come only from `packages/contracts`. State changes only through the state manager.
- On escalation: stop, write the escalation report, hand back to the human.

## Commands
- Tests: `.claude/tdd/run-tests.sh` (full) · `.claude/tdd/run-tests.sh path/to/file.spec.ts` (one file)
- Kit: `.claude/tdd/kit.sh status | task <id> | step <n> | mode tdd|refactor | pipeline A|B | suggest-strict "<reason>"`
- Architecture check: `npx depcruise --config .dependency-cruiser.cjs src`
