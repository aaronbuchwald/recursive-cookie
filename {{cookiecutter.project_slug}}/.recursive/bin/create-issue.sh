#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
ISSUE_TYPE="${ISSUE_TYPE:-${1:-}}"
TITLE="${TITLE:-${2:-}}"
BODY="${BODY:-${3:-}}"
PARTS="${PARTS:-${4:-}}"

if [[ -z "$ISSUE_TYPE" || -z "$TITLE" ]]; then
  echo "ISSUE_TYPE and TITLE are required" >&2
  exit 2
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI 'gh' is required" >&2
  exit 1
fi

if [[ "$ISSUE_TYPE" != "feature" && "$ISSUE_TYPE" != "bug" && "$ISSUE_TYPE" != "multipart" ]]; then
  echo "ISSUE_TYPE must be one of: feature, bug, multipart" >&2
  exit 2
fi

RUN_ID="${RECURSIVE_RUN_ID:-create-issue-$(date -u +%Y%m%dT%H%M%SZ)}"
export RECURSIVE_RUN_ID="$RUN_ID"
export RECURSIVE_ISSUE_TYPE="$ISSUE_TYPE"
.recursive/bin/run-agent.sh create_issue

LABELS="$(python3 - "$CONFIG" "$ISSUE_TYPE" <<'PY'
import json
import sys

config, issue_type = sys.argv[1:]
labels = json.load(open(config, encoding="utf-8"))["project_management"]["github"]["labels"].get(issue_type, [])
print(",".join(labels))
PY
)"

BODY_FILE="$(mktemp)"
{
  echo "## Type"
  echo
  echo "$ISSUE_TYPE"
  echo
  echo "## Request"
  echo
  if [[ -n "$BODY" ]]; then
    echo "$BODY"
  else
    echo "_No body provided._"
  fi
  if [[ "$ISSUE_TYPE" == "multipart" ]]; then
    echo
    echo "## Parts"
    echo
    if [[ -n "$PARTS" ]]; then
      while IFS= read -r part; do
        [[ -z "$part" ]] && continue
        echo "- [ ] $part"
      done <<< "$PARTS"
    else
      echo "- [ ] Define the first part"
    fi
  fi
  echo
  echo "## Recursive Metadata"
  echo
  echo "- created_by: recursive-create-issue"
  echo "- issue_type: $ISSUE_TYPE"
} > "$BODY_FILE"

label_args=()
if [[ -n "$LABELS" ]]; then
  label_args+=(--label "$LABELS")
fi

gh issue create --title "$TITLE" --body-file "$BODY_FILE" "${label_args[@]}"
