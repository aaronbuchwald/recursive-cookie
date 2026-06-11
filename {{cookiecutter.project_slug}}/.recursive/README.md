# Recursive Control Plane

This directory contains the repo's autonomous workflow configuration.

- `agents.json` is the single source of truth for agents, skills, policy gates, project-management adapters, and deployment hooks.
- `bin/` contains the GitHub Actions entrypoint scripts.
- `skills/` contains repeatable skill contracts invoked by the configured agent command.
- `schemas/` documents the shape of the control-plane config.

The v0 design keeps orchestration inside GitHub Actions. The next runtime can keep the same `agents.json` and skill files while replacing Actions with webhooks, queues, or a hosted scheduler.
