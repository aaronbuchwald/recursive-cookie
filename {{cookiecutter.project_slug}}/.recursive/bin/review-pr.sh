#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
PR_NUMBER="${PR_NUMBER:-${1:-}}"
if [[ -z "$PR_NUMBER" ]]; then
  echo "PR_NUMBER is required" >&2
  exit 2
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI 'gh' is required" >&2
  exit 1
fi

RUN_ID="${RECURSIVE_RUN_ID:-pr-${PR_NUMBER}-review-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_DIR=".recursive/runs/$RUN_ID"
mkdir -p "$RUN_DIR"

gh pr view "$PR_NUMBER" --json number,title,body,author,baseRefName,headRefName,url > "$RUN_DIR/pr.json"
gh pr diff "$PR_NUMBER" > "$RUN_DIR/pr.diff"

export RECURSIVE_RUN_ID="$RUN_ID"
export RECURSIVE_PR_NUMBER="$PR_NUMBER"
export RECURSIVE_CONTEXT_DIR="$RUN_DIR"
.recursive/bin/run-agent.sh review_pr

OUTPUT=".recursive/runs/$RUN_ID/review_pr/output.md"
if [[ ! -f "$OUTPUT" ]]; then
  echo "Review agent did not produce $OUTPUT" >&2
  exit 1
fi

REVIEW_DECISION="$(python3 - "$OUTPUT" <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"^review_decision:\s*(approve|request_changes|comment)\s*$", text, re.I | re.M)
print(match.group(1).lower() if match else "comment")
PY
)"

ALLOW_AGENT_REVIEWS="$(python3 - "$CONFIG" <<'PY'
import json
import sys
config = json.load(open(sys.argv[1], encoding="utf-8"))
print("true" if config.get("policies", {}).get("gitops", {}).get("allow_agent_pr_reviews", False) else "false")
PY
)"

if [[ "$ALLOW_AGENT_REVIEWS" != "true" ]]; then
  gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
  exit 0
fi

case "$REVIEW_DECISION" in
  approve)
    gh pr review "$PR_NUMBER" --approve --body-file "$OUTPUT" || gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
    ;;
  request_changes)
    gh pr review "$PR_NUMBER" --request-changes --body-file "$OUTPUT" || gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
    ;;
  *)
    gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
    ;;
esac
