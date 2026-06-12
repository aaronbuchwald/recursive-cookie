---
name: make-recursive
description: Convert and auto-configure an existing repository as a Recursive Cookie repository by installing the .recursive control plane, GitHub Actions workflows, CODEOWNERS convention, issue templates, PR template, local act config, default agent skills, GitHub labels, secrets, variables, Actions permissions, and optional branch protection. Use when Codex needs to make a repo autonomously improvable, refresh recursive scaffolding in an existing repo, or bootstrap issue-to-PR recursive workflows without starting from a new cookiecutter project.
---

# Make Recursive

## Overview

Install Recursive Cookie v0 scaffolding into an existing repository and optionally configure the GitHub repo around it.

## Workflow

1. Inspect the target repo first: check git status, existing `.github/CODEOWNERS`, existing `.github/workflows`, existing issue templates, existing PR template, and whether `.recursive/agents.json` already exists.
2. Run `scripts/install_recursive.py` from this skill. Use `--repo <path>` for the target repo and `--template-root <path>` when the Recursive Cookie template root is not discoverable from the skill location.
3. Review `.recursive/install-report.md` after installation. Conflicting files are skipped unless `--overwrite` is passed.
4. Run `scripts/configure_github.py --repo <path> --github-repo OWNER/REPO --dry-run` to preview GitHub labels, secrets, variables, Actions permissions, and optional branch protection.
5. If the dry run looks correct, rerun without `--dry-run`. Pass `--protect-default-branch` only when the repo is ready for code-owner branch protection.
6. Run the generated repo checks: `.recursive/bin/assert-config.sh`, Bash syntax checks for `.recursive/bin/*.sh`, `actionlint`, and `act pull_request -W .github/workflows/ci.yml`.
7. Summarize installed files, GitHub settings applied, skipped conflicts, and any repo-specific follow-up needed.

## Installer

Use:

```bash
python3 scripts/install_recursive.py --repo /path/to/repo
```

Useful options:

- `--dry-run`: show what would change without writing files.
- `--overwrite`: replace conflicting recursive scaffold files.
- `--project-name`, `--project-slug`, `--default-branch`, `--github-owner`, `--codeowners-owner`: override inferred config values.
- `--agent-command`: set the default recursive agent command.
- `--deployment-enabled yes --deployment-command "<command>"`: enable deployment hooks during install.

The installer preserves existing repository CI. If `.github/workflows/ci.yml` already exists, it installs Recursive Cookie's standard validation workflow as `.github/workflows/recursive-ci.yml` instead.
The installer also preserves existing `.github/CODEOWNERS` unless `--overwrite` is passed.

## GitHub Configuration

Use:

```bash
OPENAI_API_KEY="sk-..." python3 scripts/configure_github.py \
  --repo /path/to/repo \
  --github-repo OWNER/REPO \
  --protect-default-branch
```

Useful options:

- `--dry-run`: print planned `gh` operations without changing GitHub.
- `--skip-labels`: do not create/update recursive labels.
- `--enable-actions-write`: allow GitHub Actions workflows to request write tokens. Use this only when recursive start/review/merge workflows should run in this repo.
- `--protect-default-branch`: require CI and code-owner review on the default branch.
- `--required-check <name>`: override required status checks; repeat for multiple checks.
- `--openai-api-key-env <name>`: read the OpenAI API key from a different environment variable.
- `--agent-command`, `--codex-model`, `--codex-sandbox`, `--codex-approval-policy`: configure the generated Codex runner.

Do not pass raw API keys as command-line arguments. Put them in the environment so shell history does not capture them.

## Defaults

- Keep GitHub as the project-management surface.
- Keep the default agent command as `bash .recursive/bin/noop-agent.sh` unless the target repo already has an agreed agent runner.
- Require human approval before work and merge.
- Do not overwrite existing files unless the user explicitly requests it.
