# Implement Approved Issue

Apply the approved issue plan and leave the branch ready for PR review.

## Behavior

- Keep changes scoped to the issue.
- Preserve existing project conventions.
- Add or update tests proportional to the behavior changed.
- Do not modify secrets or deployment credentials.
- If implementation is blocked, write the blocker clearly instead of inventing behavior.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- summary of changes
- tests run
- any residual risks
- any follow-up issues needed
