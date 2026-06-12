# {{ cookiecutter.project_name }}

{{ cookiecutter.description }}

This repo is wired for recursive improvement. GitHub Actions provide the v0 orchestration, while `.recursive/agents.json` defines the agents, skills, policy gates, project-management surface, and deployment hooks.

## Quick Start

1. Create a GitHub repo and push this generated project.
2. Review `.recursive/agents.json`.
3. Review `.github/CODEOWNERS` and replace the default owner with the responsible user or team.
4. Replace `agent_defaults.command` with the agent runner you want to use, or set the `RECURSIVE_AGENT_COMMAND` repository secret for Actions-only override.
5. Add any required repository or environment secrets for that runner.
6. Configure branch protection or a ruleset for the default branch requiring PRs, passing CI, and code-owner review.
7. Run **CI** from the Actions tab.

The default agent command is a no-op adapter. It writes deterministic output and does not edit code. Real autonomous behavior starts when you replace that command with a CLI or service bridge that can read `RECURSIVE_SKILL_PATH` and write `${RECURSIVE_OUTPUT_DIR}/output.md`.

## Codex Runner Setup

For a Codex-backed runner, set repository secrets and variables with `gh`:

```bash
export OPENAI_API_KEY="sk-..."

gh secret set OPENAI_API_KEY --body "$OPENAI_API_KEY"
gh secret set RECURSIVE_AGENT_COMMAND --body "bash .recursive/bin/codex-agent.sh"

gh variable set CODEX_MODEL --body "gpt-5-codex"
gh variable set CODEX_SANDBOX --body "workspace-write"
gh variable set CODEX_APPROVAL_POLICY --body "never"
```

The Codex adapter installs `@openai/codex` on the runner if `codex` is not already available.

## Local Verification

This repo includes an `.actrc` for local GitHub Actions smoke checks with `act`:

```bash
act pull_request -W .github/workflows/ci.yml
```

## Entrypoints

- **Recursive Create Issue** creates feature, bug, or multi-part issues through `workflow_dispatch`.
- **Recursive Start Work** starts from a GitHub Issue, invokes research/planning/implementation agents, pushes a branch, and opens a PR.
- **Recursive Review PR** invokes the PR review agent and comments with its output.
- **Recursive Merge Decision** invokes the merge-decision agent and can merge when configured to do so.
- **Recursive Deploy** invokes the configured deployment hook on default-branch pushes or manual dispatch.
- **CI** runs standard validation on every PR and default-branch push, including `actionlint`, recursive config validation, default agent contract validation, and shell syntax checks.

Maintainers can also comment `/recursive start` on an issue, `/recursive review` on a PR, or `/recursive merge` on a PR to trigger the relevant workflows.

If `policies.require_human_approval_before_work` is `false`, newly opened or newly labeled issues with the `recursive` label can start automatically.

## Agent Contract

Each agent receives these environment variables:

- `RECURSIVE_AGENT_ID`
- `RECURSIVE_SKILL_PATH`
- `RECURSIVE_OUTPUT_DIR`
- `RECURSIVE_CONFIG`
- `RECURSIVE_ISSUE_NUMBER` when issue-scoped
- `RECURSIVE_PR_NUMBER` when PR-scoped
- `RECURSIVE_ISSUE_TYPE` when known

Agents should write their primary result to:

```bash
${RECURSIVE_OUTPUT_DIR}/output.md
```

The merge-decision agent must include one of these lines:

```text
decision: merge
decision: hold
```

## Project Management

GitHub Issues are the v0 source of truth. `.recursive/agents.json` already reserves configuration sections for Linear and Jira adapters so the orchestration surface can move later without changing the agent skill contracts.

## GitOps Security

Use `.github/CODEOWNERS` for file ownership and required human review. Use `.recursive/agents.json` for agent-trigger policy and agent capabilities. By default, agents can create PRs and leave comments, but cannot submit formal PR approvals or merge PRs.

## Deployment

Deployment is controlled in `.recursive/agents.json`:

```json
{
  "deployment": {
    "enabled": false,
    "command": "echo 'Configure deployment.command in .recursive/agents.json'"
  }
}
```

Set `enabled` to `true` and replace `command`, `preview_command`, or `production_command` with the deployment command for your project.
