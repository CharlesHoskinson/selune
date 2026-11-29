#!/usr/bin/env bash
# Install or verify the Selûne Google Antigravity CLI (agy) adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Usage: adapters/agy/install.sh [OPTIONS]

Options:
  --target <dir>   Target repository root (default: .)
  --dry-run        Print planned actions without writing files
  --check          Verify installed Antigravity (agy) adapter files in <dir>
  -h, --help       Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "Error: --target requires a directory" >&2; exit 2; }
      TARGET="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --check)
      CHECK_ONLY=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

copy_file() {
  local src="$1"
  local dst="$2"
  local mode="${3:-0644}"
  if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[dry-run] install -m ${mode} ${src} -> ${dst}"
    return 0
  fi
  mkdir -p "$(dirname "${dst}")"
  cp "${src}" "${dst}"
  chmod "${mode}" "${dst}"
  echo "[installed] ${dst}"
}

check_install() {
  local root="$1"
  local fail=0
  local plugin_dir="${root}/.agents/plugins/selune"

  local required_files=(
    "GEMINI.md"
    ".agents/plugins/selune/plugin.json"
    ".agents/plugins/selune/mcp_config.json"
    ".agents/plugins/selune/hooks.json"
    ".agents/plugins/selune/guard-held-out.sh"
    ".agents/plugins/selune/rules/AGENTS.md"
    ".agents/plugins/selune/skills/selune/SKILL.md"
    "scripts/selune-guard-held-out.sh"
  )
  for rel in "${required_files[@]}"; do
    if [ ! -f "${root}/${rel}" ]; then
      echo "[FAIL] missing: ${root}/${rel}" >&2
      fail=1
    else
      echo "[OK] exists: ${rel}"
    fi
  done

  # Native agy plugins MUST keep hooks.json at plugin root, NOT hooks/hooks.json
  if [ -e "${plugin_dir}/hooks/hooks.json" ]; then
    echo "[FAIL] hooks.json must sit directly at plugin root, not ${plugin_dir}/hooks/hooks.json" >&2
    fail=1
  else
    echo "[OK] hooks.json is at plugin root (.agents/plugins/selune/hooks.json)"
  fi

  for exe in "${plugin_dir}/guard-held-out.sh" "${root}/scripts/selune-guard-held-out.sh"; do
    if [ ! -x "${exe}" ]; then
      echo "[FAIL] not executable: ${exe}" >&2
      fail=1
    else
      echo "[OK] executable: ${exe}"
    fi
  done

  if command -v jq >/dev/null 2>&1; then
    if jq -e '(.name == "selune") and (.homepage | type == "string") and (.repository != null)' "${plugin_dir}/plugin.json" >/dev/null 2>&1; then
      echo "[OK] plugin.json valid"
    else
      echo "[FAIL] plugin.json invalid" >&2
      fail=1
    fi

    if jq -e '(.mcpServers.selune.command == "node") and (.mcpServers.selune.args | length >= 3)' "${plugin_dir}/mcp_config.json" >/dev/null 2>&1; then
      echo "[OK] mcp_config.json valid"
    else
      echo "[FAIL] mcp_config.json invalid" >&2
      fail=1
    fi

    if jq -e '."selune-held-out-guard".PreToolUse[0].matcher == "write_file|edit_file|run_command" and ."selune-held-out-guard".PreToolUse[0].hooks[0].command == "./guard-held-out.sh"' "${plugin_dir}/hooks.json" >/dev/null 2>&1; then
      echo "[OK] hooks.json valid with selune-held-out-guard PreToolUse"
    else
      echo "[FAIL] hooks.json invalid" >&2
      fail=1
    fi
  fi

  # Verify SKILL.md YAML frontmatter has name & description
  if grep -Eq '^name:[[:space:]]+selune$' "${plugin_dir}/skills/selune/SKILL.md" \
     && grep -Eq '^description:[[:space:]]+' "${plugin_dir}/skills/selune/SKILL.md"; then
    echo "[OK] skills/selune/SKILL.md frontmatter valid"
  else
    echo "[FAIL] skills/selune/SKILL.md missing name or description frontmatter" >&2
    fail=1
  fi

  if [ "${fail}" -ne 0 ]; then
    echo "Antigravity (agy) adapter check FAILED." >&2
    exit 1
  fi
  echo "Antigravity (agy) adapter check PASSED (${root})."
}

if [ "${CHECK_ONLY}" -eq 1 ]; then
  check_install "${TARGET}"
  exit 0
fi

if [ "${DRY_RUN}" -eq 0 ]; then
  mkdir -p "${TARGET}"
fi

copy_file "${REPO_ROOT}/GEMINI.md" "${TARGET}/GEMINI.md" 0644
copy_file "${SCRIPT_DIR}/plugin.json" "${TARGET}/.agents/plugins/selune/plugin.json" 0644
copy_file "${SCRIPT_DIR}/mcp_config.json" "${TARGET}/.agents/plugins/selune/mcp_config.json" 0644
copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.agents/plugins/selune/hooks.json" 0644
copy_file "${REPO_ROOT}/.agents/plugins/selune/guard-held-out.sh" "${TARGET}/.agents/plugins/selune/guard-held-out.sh" 0755
copy_file "${REPO_ROOT}/.agents/plugins/selune/rules/AGENTS.md" "${TARGET}/.agents/plugins/selune/rules/AGENTS.md" 0644
copy_file "${REPO_ROOT}/.agents/plugins/selune/skills/selune/SKILL.md" "${TARGET}/.agents/plugins/selune/skills/selune/SKILL.md" 0644
copy_file "${REPO_ROOT}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" 0755

cat <<'EOF'

Selûne Google Antigravity CLI (agy) native plugin adapter ready.
Auto-discovered layout:
  GEMINI.md
  .agents/plugins/selune/
    ├── plugin.json
    ├── mcp_config.json
    ├── hooks.json           (must remain at plugin root!)
    ├── guard-held-out.sh
    ├── rules/AGENTS.md
    └── skills/selune/SKILL.md
Manage activation with: agy plugin list | agy plugin enable selune | agy plugin disable selune
EOF
