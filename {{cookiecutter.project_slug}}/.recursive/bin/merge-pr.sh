#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
PR_NUMBER="${PR_NUMBER:-${1:-}}"
MERGE_MODE="${MERGE_MODE:-dry_run}"

if [[ -z "$PR_NUMBER" ]]; then
  echo "PR_NUMBER is required" >&2
  exit 2
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI 'gh' is required" >&2
  exit 1
fi

RUN_ID="${RECURSIVE_RUN_ID:-pr-${PR_NUMBER}-merge-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_DIR=".recursive/runs/$RUN_ID"
mkdir -p "$RUN_DIR"

gh pr view "$PR_NUMBER" --json number,title,body,author,baseRefName,headRefName,mergeStateStatus,reviewDecision,url > "$RUN_DIR/pr.json"
gh pr checks "$PR_NUMBER" > "$RUN_DIR/checks.txt" || true

export RECURSIVE_RUN_ID="$RUN_ID"
export RECURSIVE_PR_NUMBER="$PR_NUMBER"
export RECURSIVE_CONTEXT_DIR="$RUN_DIR"
.recursive/bin/run-agent.sh merge_decision

OUTPUT=".recursive/runs/$RUN_ID/merge_decision/output.md"
if [[ ! -f "$OUTPUT" ]]; then
  echo "Merge decision agent did not produce $OUTPUT" >&2
  exit 1
fi

if ! grep -qi '^decision:[[:space:]]*merge[[:space:]]*$' "$OUTPUT"; then
  gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
  echo "Merge decision did not approve merge."
  exit 0
fi

if [[ "$MERGE_MODE" != "merge_when_green" ]]; then
  gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
  echo "Merge decision approved, but MERGE_MODE=$MERGE_MODE. Leaving PR unmerged."
  exit 0
fi

STRATEGY="$(python3 - "$CONFIG" <<'PY'
import json
import sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["policies"].get("merge_strategy", "squash"))
PY
)"

case "$STRATEGY" in
  squash) strategy_flag="--squash" ;;
  merge) strategy_flag="--merge" ;;
  rebase) strategy_flag="--rebase" ;;
  *)
    echo "Unsupported merge strategy: $STRATEGY" >&2
    exit 1
    ;;
esac

gh pr merge "$PR_NUMBER" "$strategy_flag" --delete-branch
