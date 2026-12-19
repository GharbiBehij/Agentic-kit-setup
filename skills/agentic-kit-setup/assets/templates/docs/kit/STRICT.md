# Strict categories

Owner: __CODE_OWNERS__

> **Human-owned.** Agents cannot edit this file (it is covered by `GOVERNANCE_REGEX` in `.claude/tdd/config.sh`). It lists the kinds of work that must run one step at a time, with a Reacause snapshot written at the end of each step and read before the next step starts.
>
> Only the human makes a task strict: `.claude/tdd/kit.sh strict add <task-id>` (and `strict remove`). An agent that thinks a task matches a category here may only raise a suggestion with `kit.sh suggest-strict "<reason>"`.

## When a category applies
A task is strict when it touches an external system or an irreversible boundary, so that a wrong guess costs more than the extra steps. Decide at planning time, before the first step.

## Categories
- Payment provider changes: adapting to a provider's API, webhook or behaviour change.
- Service extraction: moving a module out into its own service or microservice.

## How to add a category
Add one line `- <category>: <one-line description>`, in a pull request reviewed by the owner above.
