#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${OPENAI_API_KEY:-}" && ! -d "${CODEX_HOME:-$HOME/.codex}" ]]; then
  echo "OPENAI_API_KEY is required unless Codex auth is already configured in CODEX_HOME." >&2
  exit 1
fi

if ! command -v codex >/dev/null 2>&1; then
  if ! command -v npm >/dev/null 2>&1; then
    echo "Codex CLI is not installed and npm is unavailable." >&2
    exit 1
  fi
  npm install -g "${CODEX_NPM_PACKAGE:-@openai/codex@0.139.0}"
fi

mkdir -p "${RECURSIVE_OUTPUT_DIR:?}"
PROMPT_FILE="$RECURSIVE_OUTPUT_DIR/prompt.md"
OUTPUT_FILE="$RECURSIVE_OUTPUT_DIR/output.md"

cat > "$PROMPT_FILE" <<EOF
You are running as the recursive agent '${RECURSIVE_AGENT_ID:-unknown}'.

Use the skill at:
${RECURSIVE_SKILL_PATH:-unknown}

Repository root:
$(pwd)

Context directory:
${RECURSIVE_CONTEXT_DIR:-none}

Issue number:
${RECURSIVE_ISSUE_NUMBER:-none}

Pull request number:
${RECURSIVE_PR_NUMBER:-none}

Issue type:
${RECURSIVE_ISSUE_TYPE:-none}

Follow the skill instructions exactly. Keep changes scoped to the requested issue or PR. Write the primary result to:
$OUTPUT_FILE
EOF

codex_args=(
  --ask-for-approval "${CODEX_APPROVAL_POLICY:-never}"
)

if [[ -n "${CODEX_MODEL:-}" ]]; then
  codex_args+=(--model "$CODEX_MODEL")
fi

codex "${codex_args[@]}" exec \
  --cd "$(pwd)" \
  --sandbox "${CODEX_SANDBOX:-workspace-write}" \
  --output-last-message "$OUTPUT_FILE" \
  - < "$PROMPT_FILE"

if [[ ! -s "$OUTPUT_FILE" ]]; then
  echo "Codex completed without writing $OUTPUT_FILE" >&2
  exit 1
fi
