#!/usr/bin/env bash
set -euo pipefail

mkdir -p "${RECURSIVE_OUTPUT_DIR:?}"

{
  echo "# Recursive Agent Output"
  echo
  echo "agent: ${RECURSIVE_AGENT_ID:-unknown}"
  echo "skill: ${RECURSIVE_SKILL_PATH:-unknown}"
  echo "status: noop"
  echo
  echo "The default adapter is configured. Replace agent_defaults.command in .recursive/agents.json with a real agent runner."
  echo
  if [[ "${RECURSIVE_AGENT_ID:-}" == "merge_decision" ]]; then
    echo "decision: hold"
  fi
} > "${RECURSIVE_OUTPUT_DIR}/output.md"

cat "${RECURSIVE_OUTPUT_DIR}/output.md"
