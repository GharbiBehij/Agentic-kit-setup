---
name: reacause-snapshot
description: Write, read and audit Reacause snapshots, the per-step reasoning records (Cause, Reason, Way of thinking, Observed, Assumed) that the next agent reads before acting. Use at the end of every step of a strict task, and for any lookup of earlier reasoning.
---

# Reacause snapshots

A snapshot saves one step's reasoning chain so the next agent (or the same one in a new session) knows what was needed and what actually happened, instead of guessing. Requires the kit (`.claude/tdd/kit.sh`). Records live in `docs/reacause/<task-id>/<NN>-snapshot-<agent>.md`, are append-only, and are committed.

## Who decides what is strict
Only the human. They run `.claude/tdd/kit.sh strict add <task-id>`; categories are listed in `docs/kit/STRICT.md` (e.g. payment provider changes, service extraction). You may only raise a suggestion: `kit.sh suggest-strict "<reason>"` when a task touches an external system. Never run `kit.sh strict` (blocked) and never decide a task is not strict.

## When to write a snapshot
At the end of **every step**, strict or not. Procedure:
1. Finish the step's code and commit it (the snapshot's `Code-ref` is the current HEAD and every file in `Files` must exist there).
2. Copy `docs/reacause/snapshot.template.md` to `docs/reacause/<task-id>/<NN>-snapshot-<agent>.md`. `NN` is the next record number in that folder (shared with other Reacause records); `Step` is the step you just finished.
3. Write it in one `Write` call. A hook validates it immediately and prints `INVALID: ...` lines if a header or section is wrong; fix by writing a new record, never by editing the old one.
4. Append one line to `docs/reacause/INDEX.md`: `<task>/<NN> | <agent> | step <n> | <one-line summary>`. Keep it short enough to read in full.
5. Start the next step: `kit.sh step <n+1>`.

A correction is a **new** snapshot for the same step with `Supersedes: <NN>`; the highest `NN` for a step is the current one. Status is derived, never stored: a snapshot is stale when its `Code-ref` is unknown, its `Files` list is empty, a listed file does not exist at `Code-ref`, or a listed file changed between `Code-ref` and the commit the next step started from (recorded by `kit.sh step`; commits made during that step do not count). So even an investigation step must list at least one real, committed file it read in `Files`. A record the validator rejects never satisfies the gate, and the gate does not fall back to an older record for the same step.

## What goes in it
- **Cause / Reason / Way of thinking**: why the step exists, why this approach over the alternatives, how it was worked through.
- **Observed**: only what you directly saw, each as `- [source: <file:line, command, doc>] <fact>`. Quote output verbatim where possible.
- **Assumed**: everything not observed, each as `- <claim> (verify: <how>)`. Never mix assumptions into Observed. A later record can close one with an Observed bullet ending `(verifies: <task>/<NN>)`.
- **Decision** and **Next step needs**: stated so the next agent can act on them.
- **Uses**: one bullet per snapshot or source-of-truth document the reasoning relied on, with what was used: `- <task>/<NN> — <what>` or `- source-of-truth: <path> — <what>`.
- **Conflicts**: any disagreement between snapshots, source of truth and code.

## Reading rule
- **Strict task, step >= 2**: you cannot edit anything outside `docs/reacause/` until you have `Read` the previous step's snapshot in this step (the Read tool; the hook logs the receipt) and it is not stale. If blocked, follow the message: write the missing snapshot, re-read, or write a superseding one.
- **Any other task**: no gate. Read `docs/reacause/INDEX.md` at task start and open the snapshots that apply. Treat every snapshot as a claim to check against current code.

## Conflict rules
1. The source of truth (`docs/architecture/`, `docs/business-rules.md`, `docs/error-policy.md`, Accepted ADRs) beats everything.
2. Live evidence (current code, real output) beats a snapshot or a lesson. Write a superseding snapshot.
3. Strict tasks, and disagreements that stay unresolved after one defense, go to the human with both reasoning chains written out. Other disagreements the agents settle and record in **Conflicts**.

## Agent memory (`memory: project`)
An agent may enable `memory: project`. It holds **general lessons only**: task-independent, each linking the snapshot ids that support it. Never copy per-step chains into memory (the ledger is the single copy). Lessons are hypotheses: check them against current code and the source of truth before use. Keep `MEMORY.md` under 200 lines or 25KB (only that much loads at startup); curate it when it grows.

## Benchmarks and audit
- `.claude/tdd/reacause/audit-report.sh [task-id]` prints gate coverage, gate bypass, snapshot use, Observed vs Assumed counts, and unverified assumptions. It counts steps of tasks on the strict list from `kit.sh step` events: a step whose edits passed the gate is covered, one whose edits were only blocked is a bypass, and one with no gated edit (e.g. it only wrote its snapshot) is `no_action`. Targets: coverage 100%, bypass 0. Blind spot: steps are agent-declared, so a strict task left with `kit.sh task <other>` shows `n/a`, and shell edits look like `no_action`.
- **Handoff test**: give a fresh agent only the previous snapshot and ask for the next step. Record pass or fail in the task notes; the pass rate per task type shows whether snapshots are good enough.
- **Human spot-check**: periodically open a cited snapshot and confirm it really supports the decision that cites it.

## Resetting a strict task (human only)
When `kit.sh task <id>` says a strict task must not be restarted and the human decides to start it over at step 1, the human runs, in the working copy where the agent works: `.claude/tdd/kit.sh strict remove <id>`, then `.claude/tdd/kit.sh task <id>`, then `.claude/tdd/kit.sh strict add <id>`. If the task has attempts used, run `.claude/tdd/kit.sh clear-escalation` first. Its records in `docs/reacause/<id>/` and its audit events stay, so a later switch away and back resumes from them again; moving or deleting the records only in the working tree does not help, because `HEAD` is read too. To truly start over, the human must commit the removal of the task's records and delete the task's lines from the gitignored `.claude/tdd/state/reacause-audit.jsonl`. The simpler option is to start over under a new task id.

## Honest limits
- The gate trusts agent-declared state. `kit.sh step` refuses to go backwards and `kit.sh task <id>` refuses to restart a running strict task. Switching away from a strict task and back does not reset it: `kit.sh task <id>` resumes it at the step after the highest `Step:` among its records (working tree and committed `HEAD` together, so deleting a record does not lower it), cross-checked against the `step_start` events in the audit log; if the two disagree, or anything cannot be read, it refuses and the agent must stop and ask the human. A second agent can therefore pick a strict task up where the previous one left off. But an agent can still switch to a non-strict task id with `kit.sh task other`. The strict list is human-only, but task and step are not.
- The resume cross-check can be weakened: deleting or replacing the audit log removes it (the snapshot floor still applies), and a committed deletion of a record lowers the floor, because only the working tree and `HEAD` are read, not older history.
- Reusing a task id that already has `step_start` events or records (e.g. an earlier non-strict run of the same id) can make `kit.sh task <id>` refuse until the human cleans up its records or audit events.
- The strict list is per working copy (it lives in the gitignored `.claude/tdd/state/`): the human must run `kit.sh strict add <task-id>` in the working copy or worktree where the agent works. Added in another checkout, it is invisible there and the gate silently passes.
- Hooks see the Edit/Write/Read tools, not shell writes (redirections, `sed -i`, ...). The Bash guard that refuses `kit.sh strict` for the agent is pattern-based too: quoting the word can evade it. CI and review are the backstop.
- The audit report and the `Uses` field measure **claimed** use, not proof that the reasoning depended on it. That is why the handoff test and the human spot-check exist.
