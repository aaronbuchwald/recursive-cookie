# Plan Issue

Create a decision-complete implementation plan for the issue.

## Behavior

- Read issue context from `RECURSIVE_CONTEXT_DIR` when available.
- For feature work, specify expected behavior and acceptance criteria.
- For bug work, incorporate bug research output when available.
- For multi-part issues, keep each part independently testable.
- Avoid unrelated refactors.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- scope
- implementation approach
- files or subsystems likely affected
- test plan
- risks or assumptions
