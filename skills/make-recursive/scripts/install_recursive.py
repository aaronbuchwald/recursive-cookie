#!/usr/bin/env python3
"""Install Recursive Cookie scaffolding into an existing repository."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path


TEMPLATE_DIR_TOKEN = "{{cookiecutter.project_slug}}"
SKIP_PARTS = {".git", "__pycache__"}
SKIP_SUFFIXES = {".pyc", ".pyo"}


@dataclass
class Report:
    copied: list[str] = field(default_factory=list)
    updated: list[str] = field(default_factory=list)
    unchanged: list[str] = field(default_factory=list)
    skipped: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    failures: list[str] = field(default_factory=list)

    def lines(self) -> list[str]:
        rows = ["# Recursive Install Report", ""]
        for title, values in (
            ("Copied", self.copied),
            ("Updated", self.updated),
            ("Unchanged", self.unchanged),
            ("Skipped", self.skipped),
            ("Notes", self.notes),
            ("Failures", self.failures),
        ):
            rows.append(f"## {title}")
            rows.append("")
            if values:
                rows.extend(f"- {value}" for value in values)
            else:
                rows.append("- None")
            rows.append("")
        return rows


def slugify(value: str) -> str:
    slug = re.sub(r"[^a-zA-Z0-9]+", "-", value.strip().lower()).strip("-")
    return re.sub(r"-{2,}", "-", slug) or "recursive-repo"


def run_git(repo: Path, *args: str) -> str:
    try:
        result = subprocess.run(
            ["git", *args],
            cwd=repo,
            check=True,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
    except (FileNotFoundError, subprocess.CalledProcessError):
        return ""
    return result.stdout.strip()


def infer_default_branch(repo: Path) -> str:
    origin_head = run_git(repo, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    if origin_head.startswith("origin/"):
        return origin_head.removeprefix("origin/")
    for branch in ("main", "master"):
        if run_git(repo, "show-ref", "--verify", f"refs/heads/{branch}"):
            return branch
    current = run_git(repo, "branch", "--show-current")
    return current or "main"


def discover_template_root(script_path: Path, explicit: str | None) -> Path:
    candidates: list[Path] = []
    if explicit:
        candidates.append(Path(explicit).expanduser())
    env_value = os.environ.get("RECURSIVE_COOKIE_TEMPLATE_ROOT")
    if env_value:
        candidates.append(Path(env_value).expanduser())
    candidates.extend(script_path.parents)

    for candidate in candidates:
        candidate = candidate.resolve()
        if (candidate / "cookiecutter.json").exists() and (candidate / TEMPLATE_DIR_TOKEN).is_dir():
            return candidate
    raise SystemExit(
        "Could not find Recursive Cookie template root. Pass --template-root or set "
        "RECURSIVE_COOKIE_TEMPLATE_ROOT."
    )


def render_text(text: str, context: dict[str, str]) -> str:
    text = re.sub(r"\{% raw %\}(.*?)\{% endraw %\}", r"\1", text, flags=re.DOTALL)
    conditionals = {
        '{{ "true" if cookiecutter.require_human_approval_before_work == "yes" else "false" }}':
            "true" if context["require_human_approval_before_work"] == "yes" else "false",
        '{{ "true" if cookiecutter.require_human_approval_before_merge == "yes" else "false" }}':
            "true" if context["require_human_approval_before_merge"] == "yes" else "false",
        '{{ "true" if cookiecutter.deployment_enabled == "yes" else "false" }}':
            "true" if context["deployment_enabled"] == "yes" else "false",
    }
    for needle, replacement in conditionals.items():
        text = text.replace(needle, replacement)

    def replace_tojson(match: re.Match[str]) -> str:
        key = match.group(1)
        return json.dumps(context.get(key, match.group(0)))

    text = re.sub(r"\{\{\s*cookiecutter\.([a-zA-Z0-9_]+)\s*\|\s*tojson\s*\}\}", replace_tojson, text)

    def replace_var(match: re.Match[str]) -> str:
        key = match.group(1)
        return context.get(key, match.group(0))

    return re.sub(r"\{\{\s*cookiecutter\.([a-zA-Z0-9_]+)\s*\}\}", replace_var, text)


def render_path(path: Path, context: dict[str, str]) -> Path:
    rendered_parts = []
    for part in path.parts:
        if part == TEMPLATE_DIR_TOKEN:
            rendered_parts.append(context["project_slug"])
        else:
            rendered_parts.append(render_text(part, context))
    return Path(*rendered_parts)


def render_template(template_root: Path, context: dict[str, str], output_root: Path) -> Path:
    source_root = template_root / TEMPLATE_DIR_TOKEN
    rendered_root = output_root / context["project_slug"]
    for source in source_root.rglob("*"):
        if any(part in SKIP_PARTS for part in source.relative_to(source_root).parts):
            continue
        if source.suffix in SKIP_SUFFIXES:
            continue
        rel = source.relative_to(source_root)
        dest = rendered_root / render_path(rel, context)
        if source.is_dir():
            dest.mkdir(parents=True, exist_ok=True)
            continue
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(render_text(source.read_text(encoding="utf-8"), context), encoding="utf-8")
        if source.stat().st_mode & stat.S_IXUSR:
            dest.chmod(dest.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return rendered_root


def wanted_files(rendered_root: Path) -> list[Path]:
    files: list[Path] = []
    for root in (
        rendered_root / ".recursive",
        rendered_root / ".github" / "ISSUE_TEMPLATE",
        rendered_root / ".github" / "workflows",
    ):
        if root.exists():
            files.extend(path for path in root.rglob("*") if path.is_file())
    for rel in (".github/CODEOWNERS", ".github/PULL_REQUEST_TEMPLATE.md", ".actrc"):
        path = rendered_root / rel
        if path.exists():
            files.append(path)
    return sorted(set(files))


def copy_file(src: Path, dest: Path, rel: Path, overwrite: bool, dry_run: bool, report: Report) -> None:
    rel_text = rel.as_posix()
    if dest.exists():
        if dest.read_bytes() == src.read_bytes():
            report.unchanged.append(rel_text)
            return
        if not overwrite:
            report.skipped.append(f"{rel_text} exists; preserved existing file")
            return
        if dry_run:
            report.updated.append(f"{rel_text} would be overwritten")
            return
        shutil.copy2(src, dest)
        report.updated.append(rel_text)
        return

    if dry_run:
        report.copied.append(f"{rel_text} would be created")
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dest)
    report.copied.append(rel_text)


def ensure_gitignore(repo: Path, dry_run: bool, report: Report) -> None:
    path = repo / ".gitignore"
    entry = ".recursive/runs/"
    lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
    if entry in lines:
        report.unchanged.append(".gitignore contains .recursive/runs/")
        return
    if dry_run:
        report.updated.append(".gitignore would add .recursive/runs/")
        return
    with path.open("a", encoding="utf-8") as handle:
        if lines and lines[-1] != "":
            handle.write("\n")
        handle.write(f"{entry}\n")
    report.updated.append(".gitignore added .recursive/runs/")


def run_post_install_checks(repo: Path, dry_run: bool, report: Report) -> None:
    if dry_run:
        report.notes.append("Skipped post-install checks during dry run")
        return
    checks = [
        ([".recursive/bin/assert-config.sh"], "recursive config validation"),
        (["bash", "-lc", "find .recursive/bin -name '*.sh' -print0 | xargs -0 -n1 bash -n"], "shell syntax"),
        (["bash", "-lc", "find .recursive/bin -name '*.py' -print0 | xargs -0 python3 -m py_compile"], "Python syntax"),
    ]
    if shutil.which("actionlint"):
        checks.append((["actionlint"], "GitHub Actions workflow lint"))
    else:
        report.notes.append("Skipped actionlint post-install check because actionlint is not installed")

    for command, label in checks:
        result = subprocess.run(command, cwd=repo, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if result.returncode == 0:
            report.notes.append(f"Passed {label}")
        else:
            report.failures.append(f"Failed {label}: {result.stdout.strip()}")


def install(args: argparse.Namespace) -> Report:
    repo = Path(args.repo).expanduser().resolve()
    if not repo.exists() or not repo.is_dir():
        raise SystemExit(f"Target repo does not exist or is not a directory: {repo}")

    template_root = discover_template_root(Path(__file__).resolve(), args.template_root)
    project_name = args.project_name or repo.name.replace("-", " ").replace("_", " ").title()
    context = {
        "project_name": project_name,
        "project_slug": args.project_slug or slugify(project_name),
        "description": args.description,
        "github_owner": args.github_owner,
        "codeowners_owner": args.codeowners_owner,
        "default_branch": args.default_branch or infer_default_branch(repo),
        "project_management_surface": "github",
        "agent_command": args.agent_command,
        "deployment_enabled": args.deployment_enabled,
        "deployment_command": args.deployment_command,
        "merge_strategy": args.merge_strategy,
        "require_human_approval_before_work": args.require_human_approval_before_work,
        "require_human_approval_before_merge": args.require_human_approval_before_merge,
    }

    report = Report()
    report.notes.append(f"Template root: {template_root}")
    report.notes.append(f"Target repo: {repo}")

    with tempfile.TemporaryDirectory(prefix="recursive-cookie-render-") as tmp:
        rendered_root = render_template(template_root, context, Path(tmp))
        for src in wanted_files(rendered_root):
            rel = src.relative_to(rendered_root)
            dest_rel = rel
            if rel.as_posix() == ".github/workflows/ci.yml" and (repo / rel).exists() and not args.overwrite:
                dest_rel = Path(".github/workflows/recursive-ci.yml")
                report.notes.append("Existing .github/workflows/ci.yml found; installing recursive CI as recursive-ci.yml")
            copy_file(src, repo / dest_rel, dest_rel, args.overwrite, args.dry_run, report)

    ensure_gitignore(repo, args.dry_run, report)
    run_post_install_checks(repo, args.dry_run, report)

    if not args.dry_run:
        report_path = repo / ".recursive" / "install-report.md"
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text("\n".join(report.lines()), encoding="utf-8")
        report.notes.append(f"Wrote {report_path.relative_to(repo)}")
    return report


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=".", help="Existing repository to convert")
    parser.add_argument("--template-root", help="Recursive Cookie template root")
    parser.add_argument("--dry-run", action="store_true", help="Show changes without writing")
    parser.add_argument("--overwrite", action="store_true", help="Overwrite conflicting scaffold files")
    parser.add_argument("--project-name")
    parser.add_argument("--project-slug")
    parser.add_argument("--description", default="A repository wired for autonomous issue-to-PR workflows.")
    parser.add_argument("--github-owner", default="your-org")
    parser.add_argument("--codeowners-owner", default="@your-org/maintainers")
    parser.add_argument("--default-branch")
    parser.add_argument("--agent-command", default="bash .recursive/bin/noop-agent.sh")
    parser.add_argument("--deployment-enabled", choices=["yes", "no"], default="no")
    parser.add_argument("--deployment-command", default="echo 'Configure deployment.command in .recursive/agents.json'")
    parser.add_argument("--merge-strategy", choices=["squash", "merge", "rebase"], default="squash")
    parser.add_argument("--require-human-approval-before-work", choices=["yes", "no"], default="yes")
    parser.add_argument("--require-human-approval-before-merge", choices=["yes", "no"], default="yes")
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    report = install(parse_args(argv))
    print("\n".join(report.lines()))
    return 1 if report.failures else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
