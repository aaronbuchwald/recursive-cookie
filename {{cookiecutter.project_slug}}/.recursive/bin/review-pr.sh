#!/usr/bin/env bash
set -euo pipefail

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

gh pr comment "$PR_NUMBER" --body-file "$OUTPUT"
