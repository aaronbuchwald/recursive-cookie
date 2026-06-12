#!/usr/bin/env bash
set -euo pipefail

CONFIG="${RECURSIVE_CONFIG:-.recursive/agents.json}"
ISSUE_NUMBER="${ISSUE_NUMBER:-${1:-}}"

if [[ -z "$ISSUE_NUMBER" ]]; then
  echo "ISSUE_NUMBER is required" >&2
  exit 2
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI 'gh' is required" >&2
  exit 1
fi

BASE_BRANCH="$(python3 - "$CONFIG" <<'PY'
import json
import sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["project"].get("default_branch", "main"))
PY
)"

BRANCH_PREFIX="$(python3 - "$CONFIG" <<'PY'
import json
import sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["policies"].get("branch_prefix", "recursive/issue-"))
PY
)"

RUN_ID="${RECURSIVE_RUN_ID:-issue-${ISSUE_NUMBER}-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_DIR=".recursive/runs/$RUN_ID"
mkdir -p "$RUN_DIR"

ISSUE_JSON="$RUN_DIR/issue.json"
gh issue view "$ISSUE_NUMBER" --json number,title,body,labels,url,author > "$ISSUE_JSON"

ISSUE_TYPE="$(python3 - "$ISSUE_JSON" <<'PY'
import json
import sys

issue = json.load(open(sys.argv[1], encoding="utf-8"))
labels = {label["name"] for label in issue.get("labels", [])}
if "type:bug" in labels:
    print("bug")
elif "type:multipart" in labels:
    print("multipart")
else:
    print("feature")
PY
)"

if [[ "${RECURSIVE_AUTO_START:-false}" == "true" ]]; then
  AUTH_DECISION="$(.recursive/bin/authorize-event.py start)"
  if [[ "$AUTH_DECISION" != "authorized" ]]; then
    echo "Skipping automatic recursive work: $AUTH_DECISION"
    exit 0
  fi

  AUTO_DECISION="$(python3 - "$CONFIG" "$ISSUE_JSON" <<'PY'
import json
import sys

config = json.load(open(sys.argv[1], encoding="utf-8"))
issue = json.load(open(sys.argv[2], encoding="utf-8"))
policies = config.get("policies", {})
gitops = policies.get("gitops", {})
requires_approval = policies.get("require_human_approval_before_work", True)
labels = {label["name"] for label in issue.get("labels", [])}
if requires_approval:
    print("skip:approval-required")
elif not gitops.get("auto_start_on_labeled_issue", False):
    print("skip:auto-start-disabled")
elif "recursive" not in labels:
    print("skip:missing-recursive-label")
else:
    print("start")
PY
)"
  if [[ "$AUTO_DECISION" != "start" ]]; then
    echo "Skipping automatic recursive work: $AUTO_DECISION"
    exit 0
  fi
fi

TITLE_SLUG="$(python3 - "$ISSUE_JSON" <<'PY'
import json
import re
import sys

title = json.load(open(sys.argv[1], encoding="utf-8")).get("title", "")
slug = re.sub(r"[^a-zA-Z0-9]+", "-", title.lower()).strip("-")
print((slug or "work")[:48])
PY
)"

BRANCH="${BRANCH_PREFIX}${ISSUE_NUMBER}-${TITLE_SLUG}"

git fetch origin "$BASE_BRANCH"
git checkout -B "$BRANCH" "origin/$BASE_BRANCH"

export RECURSIVE_RUN_ID="$RUN_ID"
export RECURSIVE_ISSUE_NUMBER="$ISSUE_NUMBER"
export RECURSIVE_ISSUE_TYPE="$ISSUE_TYPE"
export RECURSIVE_CONTEXT_DIR="$RUN_DIR"

if [[ "$ISSUE_TYPE" == "bug" ]]; then
  .recursive/bin/run-agent.sh research_bug
fi

.recursive/bin/run-agent.sh plan_issue
.recursive/bin/run-agent.sh implement_issue

git add -A
if git diff --cached --quiet; then
  git commit --allow-empty -m "chore(recursive): run issue #${ISSUE_NUMBER}"
else
  git commit -m "chore(recursive): address issue #${ISSUE_NUMBER}"
fi

git push --set-upstream origin "$BRANCH"

PR_BODY="$RUN_DIR/pr-body.md"
cat > "$PR_BODY" <<EOF
Closes #$ISSUE_NUMBER

## Recursive Run

- issue_type: $ISSUE_TYPE
- branch: $BRANCH
- agents: plan_issue, implement_issue
EOF

if [[ "$ISSUE_TYPE" == "bug" ]]; then
  printf '%s\n' "- bug_research: research_bug" >> "$PR_BODY"
fi

if gh pr view "$BRANCH" --json number >/dev/null 2>&1; then
  gh pr comment "$BRANCH" --body "Recursive work run completed for issue #$ISSUE_NUMBER."
else
  ISSUE_TITLE="$(python3 - "$ISSUE_JSON" <<'PY'
import json
import sys
print(json.load(open(sys.argv[1], encoding="utf-8")).get("title", "Recursive work"))
PY
)"
  gh pr create --base "$BASE_BRANCH" --head "$BRANCH" --title "Issue #${ISSUE_NUMBER}: ${ISSUE_TITLE}" --body-file "$PR_BODY"
fi
