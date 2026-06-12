# Merge Decision

Decide whether a PR should merge.

## Behavior

- Review PR metadata, review output, and check results from `RECURSIVE_CONTEXT_DIR`.
- Merge only when the PR satisfies the issue, required checks are acceptable, and blocking review findings are resolved.
- Prefer holding when evidence is incomplete.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` and include exactly one decision line:

```text
decision: merge
```

or:

```text
decision: hold
```

Also include a short rationale.

Repository policy may prevent the workflow from merging even when the decision is `merge`; in that case the workflow leaves the decision as a PR comment for a human maintainer.
