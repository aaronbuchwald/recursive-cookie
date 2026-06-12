# Review PR

Review a pull request for correctness and merge readiness.

## Behavior

- Prioritize bugs, regressions, missing tests, security issues, and deployment risks.
- Ground findings in file and line references when available.
- Keep stylistic feedback secondary unless it blocks maintainability.
- Treat generated recursive changes as normal code: verify behavior, not intent.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- exactly one `review_decision: approve`, `review_decision: request_changes`, or `review_decision: comment` line
- blocking findings
- non-blocking findings
- missing tests or verification
- merge-readiness summary

Use `request_changes` when there are blocking findings. Use `approve` only when the PR is ready and repository policy allows agent reviews; otherwise use `comment`.
