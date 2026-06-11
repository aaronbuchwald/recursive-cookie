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

print(f"Recursive config OK: {config_path}")
PY
