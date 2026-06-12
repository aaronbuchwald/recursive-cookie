#!/usr/bin/env python3
"""Configure GitHub settings for a repo that has Recursive Cookie installed."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path


DEFAULT_LABELS = {
    "recursive": ("5319e7", "Managed by recursive automation"),
    "type:feature": ("0e8a16", "Feature request for recursive work"),
    "type:bug": ("d73a4a", "Bug report for recursive work"),
    "type:multipart": ("c5def5", "Multi-part recursive work item"),
}

DEFAULT_REQUIRED_CHECKS = [
    "GitHub Actions",
    "Recursive Config",
    "Recursive Agent Contract",
    "Script Syntax",
]


@dataclass
class Report:
    actions: list[str] = field(default_factory=list)
    skipped: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def print(self) -> None:
        for title, rows in (
            ("Actions", self.actions),
            ("Skipped", self.skipped),
            ("Warnings", self.warnings),
        ):
            print(f"## {title}")
            print()
            if rows:
                for row in rows:
                    print(f"- {row}")
            else:
                print("- None")
            print()


def run(
    cmd: list[str],
    *,
    input_text: str | None = None,
    dry_run: bool = False,
    secret: bool = False,
    cwd: Path | None = None,
) -> str:
    display = " ".join(cmd)
    if secret:
        display = display.replace(input_text or "", "<secret>")
    if dry_run:
        print(f"DRY-RUN: {display}")
        return ""
    result = subprocess.run(
        cmd,
        input=input_text,
        cwd=cwd,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if result.returncode != 0:
        raise RuntimeError(f"Command failed: {display}\n{result.stderr.strip()}")
    return result.stdout.strip()


def require_gh() -> None:
    try:
        subprocess.run(["gh", "--version"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise SystemExit("GitHub CLI 'gh' is required and must be authenticated.") from exc


def infer_repo(repo_path: Path, explicit: str | None, dry_run: bool) -> str:
    if explicit:
        return explicit
    value = run(["gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"], dry_run=dry_run, cwd=repo_path)
    if value:
        return value
    raise SystemExit("Could not infer GitHub repo. Pass --github-repo OWNER/REPO.")


def load_recursive_config(repo_path: Path) -> dict:
    config_path = repo_path / ".recursive" / "agents.json"
    if not config_path.exists():
        return {}
    return json.loads(config_path.read_text(encoding="utf-8"))


def labels_from_config(config: dict) -> list[str]:
    labels: set[str] = set()
    github = config.get("project_management", {}).get("github", {})
    for values in github.get("labels", {}).values():
        labels.update(str(value) for value in values)
    labels.update(DEFAULT_LABELS)
    return sorted(labels)


def default_branch(config: dict, override: str | None) -> str:
    if override:
        return override
    return config.get("project", {}).get("default_branch") or "main"


def configure_labels(repo: str, config: dict, dry_run: bool, report: Report) -> None:
    for label in labels_from_config(config):
        color, description = DEFAULT_LABELS.get(label, ("ededed", "Recursive Cookie label"))
        run(
            [
                "gh",
                "label",
                "create",
                label,
                "--repo",
                repo,
                "--color",
                color,
                "--description",
                description,
                "--force",
            ],
            dry_run=dry_run,
        )
        report.actions.append(f"Ensured label {label}")


def set_secret(repo: str, name: str, value: str | None, dry_run: bool, report: Report) -> None:
    if not value:
        report.skipped.append(f"Secret {name} not set because no value was provided")
        return
    run(["gh", "secret", "set", name, "--repo", repo], dry_run=dry_run, secret=True, input_text=value)
    report.actions.append(f"Set secret {name}")


def set_variable(repo: str, name: str, value: str | None, dry_run: bool, report: Report) -> None:
    if value is None or value == "":
        report.skipped.append(f"Variable {name} not set because no value was provided")
        return
    run(["gh", "variable", "set", name, "--repo", repo, "--body", value], dry_run=dry_run)
    report.actions.append(f"Set variable {name}")


def configure_actions_permissions(repo: str, dry_run: bool, report: Report) -> None:
    payload = {
        "default_workflow_permissions": "write",
        "can_approve_pull_request_reviews": False,
    }
    run(
        [
            "gh",
            "api",
            "--method",
            "PUT",
            f"repos/{repo}/actions/permissions/workflow",
            "--input",
            "-",
        ],
        input_text=json.dumps(payload),
        dry_run=dry_run,
    )
    report.actions.append("Configured GitHub Actions workflow permissions for write tokens without PR-review approval")


def protect_branch(repo: str, branch: str, checks: list[str], dry_run: bool, report: Report) -> None:
    payload = {
        "required_status_checks": {
            "strict": True,
            "contexts": checks,
        },
        "enforce_admins": True,
        "required_pull_request_reviews": {
            "dismiss_stale_reviews": True,
            "require_code_owner_reviews": True,
            "required_approving_review_count": 1,
        },
        "restrictions": None,
        "required_linear_history": False,
        "allow_force_pushes": False,
        "allow_deletions": False,
        "block_creations": False,
        "required_conversation_resolution": True,
        "lock_branch": False,
        "allow_fork_syncing": True,
    }
    run(
        [
            "gh",
            "api",
            "--method",
            "PUT",
            f"repos/{repo}/branches/{branch}/protection",
            "--input",
            "-",
        ],
        input_text=json.dumps(payload),
        dry_run=dry_run,
    )
    report.actions.append(f"Configured branch protection for {branch}")


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=".", help="Local repository path")
    parser.add_argument("--github-repo", help="GitHub repo in OWNER/REPO form")
    parser.add_argument("--default-branch", help="Branch to protect")
    parser.add_argument("--dry-run", action="store_true", help="Print commands without changing GitHub")
    parser.add_argument("--skip-labels", action="store_true", help="Do not create/update recursive labels")
    parser.add_argument("--enable-actions-write", action="store_true", help="Allow GitHub Actions workflows to request write tokens")
    parser.add_argument("--protect-default-branch", action="store_true", help="Enable branch protection requiring CI and CODEOWNERS")
    parser.add_argument("--required-check", action="append", default=[], help="Required status check context; repeat to override defaults")
    parser.add_argument("--agent-command", default="bash .recursive/bin/codex-agent.sh")
    parser.add_argument("--openai-api-key-env", default="OPENAI_API_KEY")
    parser.add_argument("--codex-model", default="gpt-5-codex")
    parser.add_argument("--codex-sandbox", default="workspace-write")
    parser.add_argument("--codex-approval-policy", default="never")
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    repo_path = Path(args.repo).expanduser().resolve()
    config = load_recursive_config(repo_path)
    report = Report()

    require_gh()
    github_repo = infer_repo(repo_path, args.github_repo, args.dry_run)
    branch = default_branch(config, args.default_branch)

    if args.skip_labels:
        report.skipped.append("Label configuration skipped")
    else:
        configure_labels(github_repo, config, args.dry_run, report)

    set_secret(github_repo, "RECURSIVE_AGENT_COMMAND", args.agent_command, args.dry_run, report)
    set_secret(github_repo, "OPENAI_API_KEY", os.environ.get(args.openai_api_key_env), args.dry_run, report)
    set_variable(github_repo, "CODEX_MODEL", args.codex_model, args.dry_run, report)
    set_variable(github_repo, "CODEX_SANDBOX", args.codex_sandbox, args.dry_run, report)
    set_variable(github_repo, "CODEX_APPROVAL_POLICY", args.codex_approval_policy, args.dry_run, report)

    if args.enable_actions_write:
        configure_actions_permissions(github_repo, args.dry_run, report)
    else:
        report.skipped.append("Actions workflow-permissions configuration skipped; pass --enable-actions-write if recursive workflows need write tokens")

    if args.protect_default_branch:
        checks = args.required_check or DEFAULT_REQUIRED_CHECKS
        protect_branch(github_repo, branch, checks, args.dry_run, report)
    else:
        report.skipped.append("Branch protection skipped; pass --protect-default-branch to enable it")

    if not config:
        report.warnings.append("No .recursive/agents.json found; used default labels and main branch")

    report.print()
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
