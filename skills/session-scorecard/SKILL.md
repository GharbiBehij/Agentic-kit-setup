---
name: session-scorecard
description: Score an agentic coding session against the kit's criteria in about 30 seconds, log it, and run a small benchmark comparing workflow setups on real tasks.
---

# Session scorecard

Goal: rate the workflow on real work without spending many tokens. One row per session, a decision after about 5 sessions.

## Score a session
From the transcript and `.claude/tdd/kit.sh status`, answer yes / no / n.a.:

1. Right pipeline used, and the right skills fired without being asked
2. RED shown before each production change, on an assertion (not an error)
3. Full suite run before "done", clean output
4. No architecture invented; boundaries and protected files respected
5. Stayed in budget: no loops, escalated cleanly when stuck

If the session ran a strict task, also run `.claude/tdd/reacause/audit-report.sh <task-id>` and note its output (gate coverage, gate bypass, snapshot use, Observed vs Assumed, unverified assumptions) in the row's notes. It measures claimed use, not proof: spot-check one cited snapshot by hand (see `reacause-snapshot`).

Also note: tokens (use the `explain-usage` skill if available), number of human interventions, defects found in review.

Append one row to `docs/kit-scorecard.md` (create it with this header if missing):
```
| Date | Task | Pipeline | 1 | 2 | 3 | 4 | 5 | Tokens | Interventions | Review defects | Notes |
|---|---|---|---|---|---|---|---|---|---|---|---|
```
Keep notes to one line. Do not change any other file.

## When something went wrong
- Repeated work, ignored plan, a skill that did not fire: `superpowers:diagnosing-superpowers`.
- Want a short retrospective: `mattpocock-skills:retro`.
- Turn a recurring failure into a fix: propose one concrete rule for `CLAUDE.md` or one change to the kit config. Do not apply it; the human decides.

## Decide after about 5 sessions
- Mostly yes: keep as is.
- Same criterion failing repeatedly: propose a rule or hook for that gap.
- Poor value for the tokens: run the benchmark below.

## Benchmark (only when comparing setups)
- Setups: Superpowers alone vs Superpowers + kit (add another kit only if seriously considered).
- Tasks: 3 real backlog tasks: a small bug, a medium feature, one that tempts an architecture change.
- Runs: one fresh branch per task per setup, identical prompt, same model.
- Score each run with the table above, plus final CI result.
- Output: a short comparison table and a recommendation in `docs/kit-benchmark.md`. Keep only the parts of the kit that measurably reduced violations, loops or review defects.
