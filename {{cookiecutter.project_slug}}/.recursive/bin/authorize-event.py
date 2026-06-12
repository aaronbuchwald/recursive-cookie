#!/usr/bin/env python3
"""Authorize recursive workflow triggers from GitHub event metadata."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path


DEFAULTS = {
    "workflow_dispatch_allowed_permissions": ["admin", "maintain", "write"],
    "create_issue_allowed_permissions": ["admin", "maintain", "write"],
    "auto_start_allowed_author_associations": ["OWNER", "MEMBER", "COLLABORATOR"],
    "manual_start_allowed_author_associations": ["OWNER", "MEMBER", "COLLABORATOR"],
    "review_allowed_author_associations": ["OWNER", "MEMBER", "COLLABORATOR"],
    "merge_allowed_author_associations": ["OWNER", "MEMBER"],
    "deploy_allowed_permissions": ["admin", "maintain"],
}


def load_config() -> dict:
    config_path = Path(os.environ.get("RECURSIVE_CONFIG", ".recursive/agents.json"))
    return json.load(open(config_path, encoding="utf-8"))


def association() -> str:
    return os.environ.get("RECURSIVE_TRIGGER_AUTHOR_ASSOCIATION", "").strip().upper()


def event_name() -> str:
    value = os.environ.get("RECURSIVE_TRIGGER_EVENT", "").strip()
    if value:
        return value
    if os.environ.get("RECURSIVE_AUTO_START") == "true":
        return "issues"
    return "workflow_dispatch"


def comment_command() -> str:
    body = os.environ.get("RECURSIVE_TRIGGER_COMMENT_BODY", "")
    in_code = False
    for raw_line in body.splitlines():
        line = raw_line.strip()
        if line.startswith("```"):
            in_code = not in_code
            continue
        if in_code or not line or line.startswith(">"):
            continue
        return line
    return ""


def actor_permission() -> str:
    return os.environ.get("RECURSIVE_TRIGGER_ACTOR_PERMISSION", "").strip().lower()


def is_allowed(config: dict, key: str) -> bool:
    allowed = config.get("policies", {}).get("gitops", {}).get(key, DEFAULTS[key])
    return association() in {item.upper() for item in allowed}


def permission_allowed(config: dict, key: str) -> bool:
    allowed = config.get("policies", {}).get("gitops", {}).get(key, DEFAULTS[key])
    return actor_permission() in {str(item).lower() for item in allowed}


def authorize_dispatch(mode: str, config: dict) -> str:
    specific_key = f"{mode}_allowed_permissions"
    gitops = config.get("policies", {}).get("gitops", {})
    key = specific_key if specific_key in gitops or specific_key in DEFAULTS else "workflow_dispatch_allowed_permissions"
    if not actor_permission():
        return "skip:missing-workflow-dispatch-actor-permission"
    if not permission_allowed(config, key):
        return f"skip:unauthorized-workflow-dispatch-permission:{actor_permission()}"
    return "authorized"


def decision(mode: str, config: dict) -> str:
    event = event_name()
    policies = config.get("policies", {})
    gitops = policies.get("gitops", {})

    if event == "workflow_dispatch":
        return authorize_dispatch(mode, config)

    if mode == "create_issue":
        return f"skip:unsupported-trigger:{event}"

    if mode == "start" and event == "issues":
        if policies.get("require_human_approval_before_work", True):
            return "skip:approval-required-before-work"
        if not gitops.get("auto_start_on_labeled_issue", False):
            return "skip:auto-start-disabled"
        if not is_allowed(config, "auto_start_allowed_author_associations"):
            return f"skip:unauthorized-issue-author-association:{association() or 'unknown'}"
        return "authorized"

    if mode == "start" and event == "issue_comment":
        if comment_command() != "/recursive start":
            return "skip:not-recursive-start-command"
        if not is_allowed(config, "manual_start_allowed_author_associations"):
            return f"skip:unauthorized-start-approver-association:{association() or 'unknown'}"
        return "authorized"

    if mode == "review" and event == "issue_comment":
        if comment_command() != "/recursive review":
            return "skip:not-recursive-review-command"
        if not is_allowed(config, "review_allowed_author_associations"):
            return f"skip:unauthorized-review-requester-association:{association() or 'unknown'}"
        return "authorized"

    if mode == "merge" and event == "issue_comment":
        if comment_command() != "/recursive merge":
            return "skip:not-recursive-merge-command"
        if not is_allowed(config, "merge_allowed_author_associations"):
            return f"skip:unauthorized-merge-requester-association:{association() or 'unknown'}"
        return "authorized"

    if mode == "deploy" and event == "push":
        return "authorized"

    return f"skip:unsupported-trigger:{event}"


def main(argv: list[str]) -> int:
    if len(argv) != 1 or argv[0] not in {"create_issue", "start", "review", "merge", "deploy"}:
        print("usage: authorize-event.py <create_issue|start|review|merge|deploy>", file=sys.stderr)
        return 2
    print(decision(argv[0], load_config()))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
