#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"

python3 - "$CONFIG" <<'PY'
import json
import pathlib
import sys

config_path = pathlib.Path(sys.argv[1])
config = json.load(open(config_path, encoding="utf-8"))

required_agents = {
    "create_issue",
    "research_bug",
    "plan_issue",
    "implement_issue",
    "review_pr",
    "merge_decision",
    "deploy",
}

missing = sorted(required_agents - set(config.get("agents", {})))
if missing:
    raise SystemExit(f"Missing required agents: {', '.join(missing)}")

for agent_id, agent in sorted(config["agents"].items()):
    skill = agent.get("skill")
    if not skill:
        raise SystemExit(f"Agent {agent_id} is missing skill")
    if not pathlib.Path(skill).exists():
        raise SystemExit(f"Agent {agent_id} references missing skill: {skill}")

default_command = config.get("agent_defaults", {}).get("command")
for agent_id, agent in sorted(config["agents"].items()):
    if not agent.get("command") and not default_command:
        raise SystemExit(f"Agent {agent_id} has no command and no default command is configured")

surface = config.get("project_management", {}).get("surface")
if surface not in {"github", "linear", "jira"}:
    raise SystemExit(f"Unsupported project management surface: {surface}")

strategy = config.get("policies", {}).get("merge_strategy")
if strategy not in {"squash", "merge", "rebase"}:
    raise SystemExit(f"Unsupported merge strategy: {strategy}")

gitops = config.get("policies", {}).get("gitops", {})
required_gitops = {
    "workflow_dispatch_allowed_permissions",
    "create_issue_allowed_permissions",
    "auto_start_on_labeled_issue",
    "auto_start_allowed_author_associations",
    "manual_start_allowed_author_associations",
    "review_allowed_author_associations",
    "merge_allowed_author_associations",
    "deploy_allowed_permissions",
    "allow_agent_pr_reviews",
    "allow_agent_merge",
}
missing_gitops = sorted(required_gitops - set(gitops))
if missing_gitops:
    raise SystemExit(f"Missing GitOps policy keys: {', '.join(missing_gitops)}")

safe_associations = {"COLLABORATOR", "MEMBER", "OWNER"}
for key in (
    "auto_start_allowed_author_associations",
    "manual_start_allowed_author_associations",
    "review_allowed_author_associations",
    "merge_allowed_author_associations",
):
    values = gitops.get(key)
    if not isinstance(values, list) or not values:
        raise SystemExit(f"GitOps policy {key} must be a non-empty list")
    invalid = sorted({str(value).upper() for value in values} - safe_associations)
    if invalid:
        raise SystemExit(f"GitOps policy {key} has unsafe associations: {', '.join(invalid)}")

safe_permissions = {"admin", "maintain", "write"}
for key in (
    "workflow_dispatch_allowed_permissions",
    "create_issue_allowed_permissions",
    "deploy_allowed_permissions",
):
    values = gitops.get(key)
    if not isinstance(values, list) or not values:
        raise SystemExit(f"GitOps policy {key} must be a non-empty list")
    invalid = sorted({str(value).lower() for value in values} - safe_permissions)
    if invalid:
        raise SystemExit(f"GitOps policy {key} has unsafe permissions: {', '.join(invalid)}")

for key in ("auto_start_on_labeled_issue", "allow_agent_pr_reviews", "allow_agent_merge"):
    if not isinstance(gitops.get(key), bool):
        raise SystemExit(f"GitOps policy {key} must be boolean")

print(f"Recursive config OK: {config_path}")
PY
