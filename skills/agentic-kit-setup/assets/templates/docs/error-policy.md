# Error policy

> Source of truth for how failures are handled, both for agents building the code (development)
> and for the product's own agent loops (runtime, see `packages/contracts/errors.ts`).

## Classes

| Class | Meaning | Policy |
|---|---|---|
| Transient | The outside world failed (rate limit, network, 5xx) | Retry the same call with exponential backoff + jitter, bounded |
| Correctable | The output or code was wrong (invalid schema, red test, type error) | Retry immediately with the error as feedback, small budget |
| Escalate | Needs a human decision | Stop and report |
| Terminal | Cannot succeed | Stop with a final error |

## Development (agents building the product)

| Code | Class | Trigger | Policy |
|---|---|---|---|
| API_RATE_LIMIT / NETWORK | Transient | Claude API errors | Handled by Claude Code's own retries |
| TESTS_RED / TYPE_ERROR / LINT | Correctable | Red run after a code change | Fix with the error as feedback. Max `MAX_ATTEMPTS` (default 3) per task |
| NO_PROGRESS | Escalate | Same failure signature twice after a code change | Stop, report |
| ARCH_CHANGE_NEEDED | Escalate | Task needs a change to protected files | Stop, propose Pipeline B |
| SPEC_AMBIGUOUS | Escalate | Two reasonable readings of the requirement | Stop, ask |
| SUSPICIOUS_TEST | Escalate | An existing test looks wrong | Stop, never weaken the test |
| BUDGET_EXHAUSTED | Terminal | `MAX_ATTEMPTS` reached | Stop with a final report |
| STUCK_RED | Terminal | Tried to finish twice with a red suite and no change | Stop with a final report |

## Escalation report (what the agent hands back)
1. Code and one-line summary
2. Task and plan step
3. What was tried (attempts, with the failure each time)
4. Evidence (last test output, the blocked file, the conflicting rule or ADR)
5. Options with trade-offs, and a recommendation
6. Exactly what the human needs to decide
