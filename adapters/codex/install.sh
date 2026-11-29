#!/usr/bin/env bash
# Install or verify the Selûne OpenAI Codex CLI adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Usage: adapters/codex/install.sh [OPTIONS]

Options:
  --target <dir>   Target repository root (default: .)
  --dry-run        Print planned actions without writing files
  --check          Verify installed Codex adapter files in <dir>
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
    ".codex/config.toml"
    ".codex/hooks.json"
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
    if jq -e '.hooks.PreToolUse | length > 0' "${root}/.codex/hooks.json" >/dev/null 2>&1; then
      echo "[OK] .codex/hooks.json valid JSON with PreToolUse"
    else
      echo "[FAIL] .codex/hooks.json invalid or missing PreToolUse" >&2
      fail=1
    fi
  fi

  # Enforce Codex 0.134+ rule: NEVER use [profiles.*] tables in profile files
  for prof in selune-audit selune-impl selune-quick; do
    local pfile=""
    if [ -f "${root}/.codex/profiles/${prof}.config.toml" ]; then
      pfile="${root}/.codex/profiles/${prof}.config.toml"
    elif [ -f "${root}/adapters/codex/profiles/${prof}.config.toml" ]; then
      pfile="${root}/adapters/codex/profiles/${prof}.config.toml"
    else
      echo "[FAIL] missing profile: ${prof}.config.toml" >&2
      fail=1
      continue
    fi
    if grep -Eq '^\[profiles\.' "${pfile}"; then
      echo "[FAIL] legacy [profiles.*] table found in ${pfile}" >&2
      fail=1
    else
      echo "[OK] ${prof}.config.toml uses top-level keys (Codex 0.134+)"
    fi
  done

  if ! grep -Fq 'required = false' "${root}/.codex/config.toml"; then
    echo "[FAIL] missing required = false on [mcp_servers.selune]" >&2
    fail=1
  else
    echo "[OK] [mcp_servers.selune] sets required = false"
  fi

  if [ "${fail}" -ne 0 ]; then
    echo "Codex adapter check FAILED." >&2
    exit 1
  fi
  echo "Codex adapter check PASSED (${root})."
}

if [ "${CHECK_ONLY}" -eq 1 ]; then
  check_install "${TARGET}"
  exit 0
fi

if [ "${DRY_RUN}" -eq 0 ]; then
  mkdir -p "${TARGET}"
fi

copy_file "${SCRIPT_DIR}/config.toml" "${TARGET}/.codex/config.toml" 0644
copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.codex/hooks.json" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-audit.config.toml" "${TARGET}/.codex/profiles/selune-audit.config.toml" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-impl.config.toml" "${TARGET}/.codex/profiles/selune-impl.config.toml" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-quick.config.toml" "${TARGET}/.codex/profiles/selune-quick.config.toml" 0644
copy_file "${REPO_ROOT}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" 0755

cat <<'EOF'

Selûne OpenAI Codex CLI adapter ready.
Next steps:
  1. Register MCP server globally (optional — .codex/config.toml also configures it per-project):
       codex mcp add selune -- node libs/mcp/bin/agentic-mcp.mjs --transport stdio
  2. Copy top-level lane profiles into ~/.codex/ if desired (Codex 0.134+ reads ~/.codex/<NAME>.config.toml):
       cp .codex/profiles/selune-*.config.toml ~/.codex/
  3. Hook-hash trust: trust this repository in ~/.codex/config.toml and open `/hooks` in Codex
     to review and trust `.codex/hooks.json` (Codex skips non-managed hooks until their hash is trusted;
     for vetted CI runs you may pass `--dangerously-bypass-hook-trust`).
  4. Use `--ephemeral` for automated lanes so throwaway runs do not bloat ~/.codex/sessions/.
EOF
