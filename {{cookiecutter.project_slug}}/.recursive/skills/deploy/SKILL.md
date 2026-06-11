# Deploy

Run or supervise the configured deployment step.

## Behavior

- Read `RECURSIVE_DEPLOY_ENVIRONMENT`.
- Confirm the deployment command and target environment.
- Surface any known risk before the command runs.
- Report deployment success or failure in actionable terms.

## Output

Write `${RECURSIVE_OUTPUT_DIR}/output.md` with:

- target environment
- command summary
- preflight notes
- result or failure details
