---
name: make-recursive
description: Convert an existing repository into a Recursive Cookie repository by installing the .recursive control plane, GitHub Actions workflows, issue templates, PR template, local act config, and default agent skills. Use when Codex needs to make a repo autonomously improvable, refresh recursive scaffolding in an existing repo, or bootstrap issue-to-PR recursive workflows without starting from a new cookiecutter project.
---

# Make Recursive

## Overview

Install the Recursive Cookie v0 scaffolding into an existing repository while preserving existing project files by default.

## Workflow

1. Inspect the target repo first: check git status, existing `.github/workflows`, existing issue templates, existing PR template, and whether `.recursive/agents.json` already exists.
2. Run `scripts/install_recursive.py` from this skill. Use `--repo <path>` for the target repo and `--template-root <path>` when the Recursive Cookie template root is not discoverable from the skill location.
3. Review `.recursive/install-report.md` after installation. Conflicting files are skipped unless `--overwrite` is passed.
4. Run the generated repo checks: `.recursive/bin/assert-config.sh`, Bash syntax checks for `.recursive/bin/*.sh`, `actionlint`, and `act pull_request -W .github/workflows/ci.yml`.
5. Summarize installed files, skipped conflicts, and any repo-specific follow-up needed.

## Installer

Use:

```bash
python3 scripts/install_recursive.py --repo /path/to/repo
```

Useful options:

- `--dry-run`: show what would change without writing files.
- `--overwrite`: replace conflicting recursive scaffold files.
- `--project-name`, `--project-slug`, `--default-branch`, `--github-owner`: override inferred config values.
- `--agent-command`: set the default recursive agent command.
- `--deployment-enabled yes --deployment-command "<command>"`: enable deployment hooks during install.

The installer preserves existing repository CI. If `.github/workflows/ci.yml` already exists, it installs Recursive Cookie's standard validation workflow as `.github/workflows/recursive-ci.yml` instead.

## Defaults

- Keep GitHub as the project-management surface.
- Keep the default agent command as `bash .recursive/bin/noop-agent.sh` unless the target repo already has an agreed agent runner.
- Require human approval before work and merge.
- Do not overwrite existing files unless the user explicitly requests it.
