# Architecture snapshot

Status: Approved · Version: 1 · Last ADR: none

> Source of truth for the system's structure. Agents treat this file as read-only in Pipeline A.
> It changes only through an Accepted ADR (Pipeline B). Section 3 is enforced by `.dependency-cruiser.cjs`,
> and CI (`ci/arch-guard.sh`) rejects changes to this file without an Accepted ADR.

## 1. System context
Who uses the system and which external systems it talks to (LLM provider, payment provider, partner APIs, auth).

| Actor / external system | Interaction | Owner |
|---|---|---|
| | | |

## 2. Apps / containers
| App | Tech | Responsibility | Owns data? |
|---|---|---|---|
| | | | |

## 3. Modules and allowed dependencies
Every row must have a matching rule in `.dependency-cruiser.cjs`.

| Module | Responsibility | May depend on | Must not depend on |
|---|---|---|---|
| packages/contracts | Schemas, state registry, error policy | nothing | everything |
| | | | |

## 4. Data and state
- Where runtime state lives:
- Single writer for state: (e.g. `StateManager.transition()` only)
- State registry: `packages/contracts/...`

## 5. Contracts
List of shared schemas and who produces / consumes each.

| Contract | Producer | Consumers |
|---|---|---|
| | | |

## 6. Cross-cutting rules
Auth, error handling (see `docs/error-policy.md`), logging, configuration, secrets.

## 7. Known, tolerated deviations
Tech debt we accept for now. Agents must not "fix" these unless a task says so.
