#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
ENVIRONMENT="${ENVIRONMENT:-${1:-production}}"

read -r ENABLED COMMAND < <(python3 - "$CONFIG" "$ENVIRONMENT" <<'PY'
import json
import sys

config_path, environment = sys.argv[1:]
deployment = json.load(open(config_path, encoding="utf-8")).get("deployment", {})
enabled = "true" if deployment.get("enabled") else "false"
command = deployment.get(f"{environment}_command") or deployment.get("command", "")
print(enabled, command)
PY
)

if [[ "$ENABLED" != "true" ]]; then
  echo "Deployment is disabled in .recursive/agents.json"
  exit 0
fi

if [[ -z "$COMMAND" ]]; then
  echo "Deployment is enabled, but no command is configured" >&2
  exit 1
fi

RUN_ID="${RECURSIVE_RUN_ID:-deploy-${ENVIRONMENT}-$(date -u +%Y%m%dT%H%M%SZ)}"
export RECURSIVE_RUN_ID="$RUN_ID"
export RECURSIVE_DEPLOY_ENVIRONMENT="$ENVIRONMENT"
.recursive/bin/run-agent.sh deploy

echo "Running deployment command for $ENVIRONMENT"
bash -lc "$COMMAND"
