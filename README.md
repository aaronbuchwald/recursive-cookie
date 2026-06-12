# Recursive Cookie

A cookiecutter template for repositories that can improve themselves through repeatable agent workflows.

The generated repository uses GitHub Actions for v0 orchestration and keeps its autonomous behavior in one control-plane file: `.recursive/agents.json`. Workflows call small local scripts, and those scripts invoke named skills through a configurable agent command.

## Generate A Repo

```bash
cookiecutter .
```

Template-maintainer and operator walkthroughs live in `template-dev/`. That directory is outside the rendered project template and is not copied into generated repositories.

The generated repo includes entrypoints for:

- creating feature, bug, and multi-part issues
- starting work on an issue and opening a PR
- reviewing a PR
- making a merge decision
- running configurable deployment hooks
- protecting recursive controls with CODEOWNERS and GitOps policy defaults

## V0 Architecture

GitHub remains the default project-management surface in v0:

- GitHub Issues are the source of requested work.
- GitHub Actions are the orchestrator.
- GitHub Pull Requests are the review and merge boundary.
- `.recursive/agents.json` defines the agent roster, skill paths, policy defaults, project-management surface, and deployment commands.
- `.github/CODEOWNERS` is the canonical ownership file for human review and branch protection.
- Standard CI is separate from recursive flows and runs on every PR and default-branch push.

Agent execution is intentionally adapter-shaped. The template ships with a no-op adapter so the workflows are safe by default. Replace the default command in `.recursive/agents.json` with your preferred agent runner, such as Codex, another CLI, or a hosted webhook bridge.

## Tradeoffs

- **GitHub Actions first:** fastest v0 and easiest to audit, but tied to GitHub event semantics and runner limits.
- **Config as JSON:** less pleasant than YAML, but parseable with Python stdlib in every GitHub runner without adding dependencies.
- **Skills as files:** simple, reviewable, repeatable prompts/contracts; future iterations can package these as Codex skills or external agent modules.
- **No-op default agent:** generated repos are safe immediately, but real autonomy requires configuring an agent command and credentials.
- **PR as the required output:** creates a clear human or automated control point before recursive changes affect the default branch.

## Next Iterations

1. Use `skills/make-recursive` to convert an existing repo into a recursive one.
2. Add a webhook runner that can receive GitHub/Linear/Jira events and schedule agents outside GitHub Actions.
3. Add project-management adapters for Linear and Jira while keeping GitHub Issues as the default.

## Convert An Existing Repo

Use the included skill:

```bash
python3 skills/make-recursive/scripts/install_recursive.py --repo /path/to/existing/repo
```

The installer preserves existing files by default, writes `.recursive/install-report.md`, and installs Recursive Cookie's validation workflow as `recursive-ci.yml` if the target repo already has `.github/workflows/ci.yml`.
