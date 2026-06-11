#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: $0 <agent-id> [agent args...]" >&2
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi

AGENT_ID="$1"
shift || true

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
if [[ ! -f "$CONFIG" ]]; then
  echo "Recursive config not found: $CONFIG" >&2
  exit 1
fi

RUN_ROOT="${RECURSIVE_RUN_ROOT:-.recursive/runs}"
RUN_ID="${RECURSIVE_RUN_ID:-${GITHUB_RUN_ID:-local}-$(date -u +%Y%m%dT%H%M%SZ)}"
OUTPUT_DIR="${RECURSIVE_OUTPUT_DIR:-$RUN_ROOT/$RUN_ID/$AGENT_ID}"
mkdir -p "$OUTPUT_DIR"

ENV_FILE="$OUTPUT_DIR/agent.env"
python3 - "$CONFIG" "$AGENT_ID" "$OUTPUT_DIR" <<'PY' > "$ENV_FILE"
import json
import os
import pathlib
import shlex
import sys

config_path, agent_id, output_dir = sys.argv[1:]
config = json.load(open(config_path, encoding="utf-8"))
agents = config.get("agents", {})
if agent_id not in agents:
    known = ", ".join(sorted(agents))
    raise SystemExit(f"Unknown recursive agent '{agent_id}'. Known agents: {known}")

agent = agents[agent_id]
defaults = config.get("agent_defaults", {})
command = os.environ.get("RECURSIVE_AGENT_COMMAND") or agent.get("command") or defaults.get("command")
if not command:
    raise SystemExit(f"No command configured for agent '{agent_id}'")

skill = agent.get("skill", "")
if skill and not pathlib.Path(skill).exists():
    raise SystemExit(f"Skill path for agent '{agent_id}' does not exist: {skill}")

project = config.get("project", {})
pm = config.get("project_management", {})

def emit(key, value):
    print(f"{key}={shlex.quote(str(value))}")

emit("RECURSIVE_AGENT_EXEC", command)
emit("RECURSIVE_AGENT_ID", agent_id)
emit("RECURSIVE_SKILL_PATH", skill)
emit("RECURSIVE_OUTPUT_DIR", output_dir)
emit("RECURSIVE_PROJECT_SLUG", project.get("slug", ""))
emit("RECURSIVE_DEFAULT_BRANCH", project.get("default_branch", "main"))
emit("RECURSIVE_PROJECT_MANAGEMENT", pm.get("surface", "github"))
PY

# shellcheck disable=SC1090
source "$ENV_FILE"

export RECURSIVE_AGENT_ID
export RECURSIVE_SKILL_PATH
export RECURSIVE_OUTPUT_DIR
export RECURSIVE_CONFIG="$CONFIG"
export RECURSIVE_PROJECT_SLUG
export RECURSIVE_DEFAULT_BRANCH
export RECURSIVE_PROJECT_MANAGEMENT

echo "Running recursive agent: $RECURSIVE_AGENT_ID"
echo "Skill: $RECURSIVE_SKILL_PATH"
echo "Output: $RECURSIVE_OUTPUT_DIR"

bash -lc "$RECURSIVE_AGENT_EXEC" -- "$@"
