#!/usr/bin/env bash
# Install or verify the Selûne Anthropic Claude Code adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Usage: adapters/claude-code/install.sh [OPTIONS]

Options:
  --target <dir>   Target repository root (default: .)
  --dry-run        Print planned actions without writing files
  --check          Verify installed Claude Code adapter files in <dir>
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
  local required_files=(
    "CLAUDE.md"
    ".claude/settings.json"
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

  if [ ! -x "${root}/scripts/selune-guard-held-out.sh" ]; then
    echo "[FAIL] not executable: ${root}/scripts/selune-guard-held-out.sh" >&2
    fail=1
  else
    echo "[OK] executable: scripts/selune-guard-held-out.sh"
  fi

  if command -v jq >/dev/null 2>&1; then
    if jq -e '(.hooks.PreToolUse | length > 0) and (.permissions.deny | index("Read(.env*)") != null) and (.permissions.deny | index("Read(**/*.pem)") != null)' "${root}/.claude/settings.json" >/dev/null 2>&1; then
      echo "[OK] .claude/settings.json valid JSON with PreToolUse and secret deny rules"
    else
      echo "[FAIL] .claude/settings.json invalid or missing required hook/deny rules" >&2
      fail=1
    fi
  fi

  if [ "${fail}" -ne 0 ]; then
    echo "Claude Code adapter check FAILED." >&2
    exit 1
  fi
  echo "Claude Code adapter check PASSED (${root})."
}

if [ "${CHECK_ONLY}" -eq 1 ]; then
  check_install "${TARGET}"
  exit 0
fi

if [ "${DRY_RUN}" -eq 0 ]; then
  mkdir -p "${TARGET}"
fi

copy_file "${SCRIPT_DIR}/CLAUDE.template.md" "${TARGET}/CLAUDE.md" 0644
copy_file "${SCRIPT_DIR}/settings.json" "${TARGET}/.claude/settings.json" 0644
copy_file "${REPO_ROOT}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" 0755

cat <<'EOF'

Selûne Anthropic Claude Code adapter ready.
Recommended Claude Code plugin setup:
  /plugin marketplace add CharlesHoskinson/selune
  /plugin install selune@selune
Project auto-discovery files in Selûne:
  CLAUDE.md, .claude/settings.json, .mcp.json, .lsp.json
EOF
