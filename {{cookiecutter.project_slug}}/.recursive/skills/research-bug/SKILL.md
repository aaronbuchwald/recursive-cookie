# Research Bug

Investigate a bug before planning implementation.

## Behavior

- Reproduce the reported behavior when possible.
- Identify affected files, functions, tests, or workflows.
- Distinguish confirmed facts from hypotheses.
- Prefer minimal, targeted fixes over broad refactors.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- reproduction status
- suspected root cause
- relevant code references
- recommended fix direction
- tests that should fail before the fix and pass after it
