# Create Issue

Turn rough user input into a clear issue suitable for autonomous work.

## Inputs

- `RECURSIVE_ISSUE_TYPE`: `feature`, `bug`, or `multipart`
- User-provided title, body, and optional parts from the entrypoint script

## Behavior

- Preserve the user's intent.
- Add missing acceptance criteria when they are obvious from the request.
- For bugs, capture expected behavior, actual behavior, and reproduction clues.
- For multi-part work, express the parts as a checklist with independently reviewable outcomes.

## Output

Write a concise issue-ready summary to `${RECURSIVE_OUTPUT_DIR}/output.md`.
