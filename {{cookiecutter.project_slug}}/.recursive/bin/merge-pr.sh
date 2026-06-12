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

gh pr view "$PR_NUMBER" --json number,title,body,author,baseRefName,headRefName,headRefOid,isCrossRepository,mergeStateStatus,reviewDecision,url > "$RUN_DIR/pr.json"
gh pr checks "$PR_NUMBER" > "$RUN_DIR/checks.txt" || true
if gh pr checks "$PR_NUMBER" --required --json name,bucket > "$RUN_DIR/required-checks.json"; then
  printf 'ok\n' > "$RUN_DIR/required-checks.status"
else
  printf 'failed\n' > "$RUN_DIR/required-checks.status"
  printf '[]\n' > "$RUN_DIR/required-checks.json"
fi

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

ALLOW_AGENT_MERGE="$(python3 - "$CONFIG" <<'PY'
import json
import sys
config = json.load(open(sys.argv[1], encoding="utf-8"))
policies = config.get("policies", {})
gitops = policies.get("gitops", {})
allowed = gitops.get("allow_agent_merge", False) and not policies.get("require_human_approval_before_merge", True)
print("true" if allowed else "false")
PY
)"

if [[ "$ALLOW_AGENT_MERGE" != "true" ]]; then
  COMMENT_FILE="$RUN_DIR/merge-comment.md"
  {
    cat "$OUTPUT"
    echo
    echo "policy: agent merge disabled; human merge approval is required"
  } > "$COMMENT_FILE"
  gh pr comment "$PR_NUMBER" --body-file "$COMMENT_FILE"
  echo "Merge decision approved, but GitOps policy requires human merge."
  exit 0
fi

MERGE_GUARD_DECISION="$(python3 - "$CONFIG" "$RUN_DIR/pr.json" "$RUN_DIR/required-checks.json" "$RUN_DIR/required-checks.status" <<'PY'
import json
import sys

config_path, pr_path, checks_path, checks_status_path = sys.argv[1:]
config = json.load(open(config_path, encoding="utf-8"))
pr = json.load(open(pr_path, encoding="utf-8"))
checks = json.load(open(checks_path, encoding="utf-8"))
checks_status = open(checks_status_path, encoding="utf-8").read().strip()

default_branch = config["project"].get("default_branch", "main")
branch_prefix = config.get("policies", {}).get("branch_prefix", "recursive/issue-")
errors = []

if pr.get("baseRefName") != default_branch:
    errors.append(f"base branch {pr.get('baseRefName')} is not {default_branch}")
if not str(pr.get("headRefName", "")).startswith(branch_prefix):
    errors.append(f"head branch {pr.get('headRefName')} does not start with {branch_prefix}")
if pr.get("isCrossRepository"):
    errors.append("cross-repository PRs cannot be merged by the recursive agent")
if checks_status != "ok":
    errors.append("required checks could not be read")

bad_checks = [check for check in checks if check.get("bucket") not in {"pass", "skipping"}]
if bad_checks:
    names = ", ".join(check.get("name", "unknown") for check in bad_checks)
    errors.append(f"required checks not passing: {names}")

if errors:
    print("hold:" + "; ".join(errors))
else:
    print("merge")
PY
)"

if [[ "$MERGE_GUARD_DECISION" != "merge" ]]; then
  COMMENT_FILE="$RUN_DIR/merge-guard-comment.md"
  {
    cat "$OUTPUT"
    echo
    echo "policy: $MERGE_GUARD_DECISION"
  } > "$COMMENT_FILE"
  gh pr comment "$PR_NUMBER" --body-file "$COMMENT_FILE"
  echo "Merge blocked by GitOps guard: $MERGE_GUARD_DECISION"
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

HEAD_SHA="$(python3 - "$RUN_DIR/pr.json" <<'PY'
import json
import sys
print(json.load(open(sys.argv[1], encoding="utf-8")).get("headRefOid", ""))
PY
)"

gh pr merge "$PR_NUMBER" "$strategy_flag" --delete-branch --match-head-commit "$HEAD_SHA"
