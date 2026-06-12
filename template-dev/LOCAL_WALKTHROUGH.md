# Local Walkthrough

Use this guide after cloning the Recursive Cookie template locally. It is intended for human review and smoke testing, and is not copied into generated repositories.

## 1. Prerequisites

Install and authenticate the core tools:

```bash
gh auth login
gh auth status

cookiecutter --version
docker --version
act --version
actionlint -version
```

If a tool is missing:

```bash
# macOS
brew install cookiecutter gh docker act actionlint

# Ubuntu examples
sudo apt-get update
sudo apt-get install -y cookiecutter gh docker.io
go install github.com/rhysd/actionlint/cmd/actionlint@v1.7.12
curl -s https://raw.githubusercontent.com/nektos/act/master/install.sh | sudo bash
```

Start Docker before running `act`.

Set your OpenAI API key only in the shell environment or GitHub secrets, not in tracked files:

```bash
export OPENAI_API_KEY="sk-..."
```

## 2. Clone And Validate The Template

```bash
git clone <YOUR_TEMPLATE_REPO_URL> recursive-cookie
cd recursive-cookie

git status --short
cookiecutter . --no-input -o /tmp \
  project_name="Hello Recursive" \
  project_slug="hello-recursive" \
  github_owner="YOUR_GITHUB_OWNER" \
  codeowners_owner="@YOUR_GITHUB_OWNER/maintainers"
```

Validate the rendered project locally:

```bash
cd /tmp/hello-recursive
git init -b main
git add .
git commit -m "Validate recursive template"

.recursive/bin/assert-config.sh
actionlint
find .recursive/bin -name '*.sh' -print0 | xargs -0 -n1 bash -n
find .recursive/bin -name '*.py' -print0 | xargs -0 python3 -m py_compile

act pull_request -W .github/workflows/ci.yml
act push -W .github/workflows/recursive-deploy.yml
```

Expected result: all checks pass. The deploy workflow should be a clean no-op because deployment is disabled by default.

## 3. Create A Hello World Repo

Create a small app in the rendered repo:

```bash
cd /tmp/hello-recursive

cat > index.html <<'HTML'
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Hello Recursive</title>
  </head>
  <body>
    <main>
      <h1 id="message">Hello world</h1>
    </main>
  </body>
</html>
HTML

git add index.html
git commit -m "Add hello world page"
```

Create and push the GitHub repo:

```bash
OWNER="YOUR_GITHUB_OWNER"
REPO="hello-recursive"

gh repo create "$REPO" --private --source=. --remote=origin --push
```

## 4. Configure GitHub For The Hello World Repo

Run a dry run first:

```bash
OPENAI_API_KEY="$OPENAI_API_KEY" \
python3 /path/to/recursive-cookie/skills/make-recursive/scripts/configure_github.py \
  --repo "$PWD" \
  --github-repo "$OWNER/$REPO" \
  --dry-run \
  --enable-actions-write \
  --protect-default-branch
```

If the output looks right, apply it:

```bash
OPENAI_API_KEY="$OPENAI_API_KEY" \
python3 /path/to/recursive-cookie/skills/make-recursive/scripts/configure_github.py \
  --repo "$PWD" \
  --github-repo "$OWNER/$REPO" \
  --enable-actions-write \
  --protect-default-branch
```

This configures labels, secrets, Codex variables, Actions write-token settings, and branch protection. Branch protection may require the first CI run to exist before GitHub accepts all required checks.

## 5. Trigger The Hello World Feature Flow

Create the issue:

```bash
ISSUE_URL="$(gh issue create \
  --title "Add language dropdown" \
  --label "type:feature,recursive" \
  --body "Add a dropdown to index.html that switches the greeting between English and Spanish. English must be the default. Hardcode the strings as 'Hello world' and 'Hola mundo'.")"

ISSUE_NUMBER="${ISSUE_URL##*/}"
```

Start work:

```bash
gh issue comment "$ISSUE_NUMBER" --body "/recursive start"
gh run list --workflow "Recursive Start Work" --limit 5
gh run watch
```

Find and inspect the PR:

```bash
PR_NUMBER="$(gh pr list --search "Issue #$ISSUE_NUMBER" --json number --jq '.[0].number')"
gh pr view "$PR_NUMBER" --web
```

Trigger the review agent:

```bash
gh pr comment "$PR_NUMBER" --body "/recursive review"
gh run watch
```

Trigger a merge decision in safe mode:

```bash
gh workflow run "Recursive Merge Decision" \
  -f pr_number="$PR_NUMBER" \
  -f merge_mode=dry_run
gh run watch
```

In the default policy, agents leave comments and do not submit formal approvals or merge. Keep this mode for production review.

For a trusted sandbox-only auto-merge demo, update `.recursive/agents.json` to set:

```json
{
  "policies": {
    "require_human_approval_before_merge": false,
    "gitops": {
      "allow_agent_merge": true
    }
  }
}
```

Commit and push that policy change, then run:

```bash
gh workflow run "Recursive Merge Decision" \
  -f pr_number="$PR_NUMBER" \
  -f merge_mode=merge_when_green
```

GitHub branch protection can still block the merge if required checks or code-owner reviews are missing.

## 6. Convert A Slightly More Complex Existing Repo

Pick a repo with real CI but a small, isolated feature surface for the first test.

Run the installer dry run:

```bash
TARGET_REPO="/path/to/existing-repo"
OWNER="YOUR_GITHUB_OWNER"
REPO="existing-repo"

python3 /path/to/recursive-cookie/skills/make-recursive/scripts/install_recursive.py \
  --repo "$TARGET_REPO" \
  --template-root /path/to/recursive-cookie \
  --github-owner "$OWNER" \
  --codeowners-owner "@$OWNER/maintainers" \
  --dry-run
```

Apply the scaffold:

```bash
python3 /path/to/recursive-cookie/skills/make-recursive/scripts/install_recursive.py \
  --repo "$TARGET_REPO" \
  --template-root /path/to/recursive-cookie \
  --github-owner "$OWNER" \
  --codeowners-owner "@$OWNER/maintainers"
```

Review and validate:

```bash
cd "$TARGET_REPO"

git diff
cat .recursive/install-report.md

.recursive/bin/assert-config.sh
actionlint
find .recursive/bin -name '*.sh' -print0 | xargs -0 -n1 bash -n
find .recursive/bin -name '*.py' -print0 | xargs -0 python3 -m py_compile
```

If the repo already had `.github/workflows/ci.yml`, the installer writes Recursive Cookie CI as `.github/workflows/recursive-ci.yml`:

```bash
act pull_request -W .github/workflows/recursive-ci.yml
```

If not, run:

```bash
act pull_request -W .github/workflows/ci.yml
```

Configure GitHub after reviewing the diff:

```bash
OPENAI_API_KEY="$OPENAI_API_KEY" \
python3 /path/to/recursive-cookie/skills/make-recursive/scripts/configure_github.py \
  --repo "$TARGET_REPO" \
  --github-repo "$OWNER/$REPO" \
  --dry-run \
  --enable-actions-write \
  --protect-default-branch
```

Apply without `--dry-run` when ready.

Push the scaffold on a normal branch and let human review happen first:

```bash
git checkout -b add-recursive-cookie
git add .
git commit -m "Add recursive automation scaffold"
git push -u origin add-recursive-cookie
gh pr create --fill
```

After that PR merges, create a narrow issue in the existing repo and test:

```bash
gh issue create \
  --title "Small recursive smoke test" \
  --label "type:feature,recursive" \
  --body "Make one small isolated change with clear acceptance criteria."
```

Use `/recursive start`, inspect the PR, then use `/recursive review`. Keep merge decisions in `dry_run` until maintainers are comfortable with policy and branch protection behavior.

## 7. Feedback To Capture

When testing, paste feedback back into the working thread with:

- the command that failed
- the workflow run URL, if applicable
- the issue or PR URL
- the unexpected behavior
- whether this happened in the generated hello-world repo or an existing repo
- any local edits made while debugging

High-value review areas:

- whether the setup surface is too large for v0
- whether GitOps policy names are clear
- whether CODEOWNERS defaults match your organization
- whether the no-op, Codex, and future webhook runner boundaries feel clean
- whether the existing-repo installer preserves enough local conventions
