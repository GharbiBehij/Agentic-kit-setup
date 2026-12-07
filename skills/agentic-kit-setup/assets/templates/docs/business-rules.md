# Business rules

> The plain-language version of the invariant tests. Each rule has an ID and a hard-coded test.
> Changing a rule is a deliberate two-place edit: this file AND its test (Pipeline B).

| ID | Rule | Invariant test |
|---|---|---|
| BR-001 | A run in a terminal state (`delivered`, `failed`) can never change state. | `contracts/states/transitions.invariants.spec.ts` |
| BR-002 | Output is never delivered unless it was validated first. | `contracts/states/transitions.invariants.spec.ts` |
| BR-003 | Terminal and escalate errors are never retried; every retryable error has a finite limit. | `contracts/errors.invariants.spec.ts` |
| BR-0xx | | |
