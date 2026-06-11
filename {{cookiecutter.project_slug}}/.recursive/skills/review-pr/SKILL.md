# Review PR

Review a pull request for correctness and merge readiness.

## Behavior

- Prioritize bugs, regressions, missing tests, security issues, and deployment risks.
- Ground findings in file and line references when available.
- Keep stylistic feedback secondary unless it blocks maintainability.
- Treat generated recursive changes as normal code: verify behavior, not intent.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- blocking findings
- non-blocking findings
- missing tests or verification
- merge-readiness summary
