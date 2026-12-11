Type: snapshot
Task: <task-id>
Step: <n>
Agent: <agent>
Date: <YYYY-MM-DD>
Strict: <yes|no>
Code-ref: <git sha of HEAD when written>
Files: <path/a.ts, path/b.ts>
Supersedes: none

## Cause
What triggered this step: the task, the failing test, or the question being answered.

## Reason
Why this approach was chosen over the alternatives.

## Way of thinking
How the problem was framed and the order in which it was worked through.

## Observed
- [source: <where>] <what was directly seen: file, test output, doc>

## Assumed
- <what was taken as true without checking> (verify: <how to check it>)

## Decision
What was decided or done, stated so the next agent can act on it.

## Next step needs
What the next step requires from this one, or "Nothing further".

## Uses
- <task-id>/<NN> — <what was used from that earlier snapshot>
- source-of-truth: <path> — <what was used from that document>

## Conflicts
Any disagreement between earlier snapshots, source-of-truth docs, and the code. Leave empty if none.
