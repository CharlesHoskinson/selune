#!/usr/bin/env bash
# Install or verify the Selûne Meta Muse Code CLI adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Usage: adapters/muse/install.sh [OPTIONS]

Options:
  --target <dir>   Target repository root (default: .)
  --dry-run        Print planned actions without writing files
  --check          Verify installed Muse Code adapter files in <dir>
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
    ".muse/hooks.json"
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

  # Security invariant: .agents/memory/MEMORY.md must NOT exist (Muse loads it in untrusted workspaces)
  if [ -e "${root}/.agents/memory/MEMORY.md" ]; then
    echo "[FAIL] security violation: ${root}/.agents/memory/MEMORY.md must not be committed (Muse loads it even in untrusted workspaces)" >&2
    fail=1
  else
    echo "[OK] .agents/memory/MEMORY.md absent (untrusted workspace protection)"
  fi

  local settings_file=""
  if [ -f "${root}/.muse/settings.template.json" ]; then
    settings_file="${root}/.muse/settings.template.json"
  elif [ -f "${root}/adapters/muse/settings.json" ]; then
    settings_file="${root}/adapters/muse/settings.json"
  else
    echo "[FAIL] missing Muse settings template (.muse/settings.template.json or adapters/muse/settings.json)" >&2
    fail=1
  fi

  local profile_file=""
  if [ -f "${root}/.muse/permission-profile.json" ]; then
    profile_file="${root}/.muse/permission-profile.json"
  elif [ -f "${root}/adapters/muse/permission-profile.json" ]; then
    profile_file="${root}/adapters/muse/permission-profile.json"
  else
    echo "[FAIL] missing Muse permission profile (.muse/permission-profile.json or adapters/muse/permission-profile.json)" >&2
    fail=1
  fi

  if command -v jq >/dev/null 2>&1; then
    if jq -e '.hooks.PreToolUse | length > 0' "${root}/.muse/hooks.json" >/dev/null 2>&1; then
      echo "[OK] .muse/hooks.json valid JSON with PreToolUse"
    else
      echo "[FAIL] .muse/hooks.json invalid or missing PreToolUse" >&2
      fail=1
    fi

    if [ -n "${settings_file}" ]; then
      if jq -e '(.schema_version == 1) and (.contributor_mode_enabled == false) and (.mcp_servers.selune.mode == "optional") and (.mcp_servers.selune.transport == "stdio")' "${settings_file}" >/dev/null 2>&1; then
        echo "[OK] Muse settings template has schema_version=1, contributor_mode_enabled=false, optional selune stdio MCP"
      else
        echo "[FAIL] Muse settings template failed required field validation: ${settings_file}" >&2
        fail=1
      fi
    fi

    if [ -n "${profile_file}" ]; then
      if jq -e '(.extends == ":ask-me") and (.filesystem.deny | index("**/*.pem") != null) and (.filesystem.deny | index(".env*") != null)' "${profile_file}" >/dev/null 2>&1; then
        echo "[OK] Muse permission profile extends :ask-me with secret and held_out_tests denies"
      else
        echo "[FAIL] Muse permission profile invalid: ${profile_file}" >&2
        fail=1
      fi
    fi
  fi

  if [ "${fail}" -ne 0 ]; then
    echo "Muse adapter check FAILED." >&2
    exit 1
  fi
  echo "Muse adapter check PASSED (${root})."
}

if [ "${CHECK_ONLY}" -eq 1 ]; then
  check_install "${TARGET}"
  exit 0
fi

if [ "${DRY_RUN}" -eq 0 ]; then
  mkdir -p "${TARGET}"
fi

copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.muse/hooks.json" 0644
copy_file "${SCRIPT_DIR}/settings.json" "${TARGET}/.muse/settings.template.json" 0644
copy_file "${SCRIPT_DIR}/permission-profile.json" "${TARGET}/.muse/permission-profile.json" 0644
copy_file "${REPO_ROOT}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" 0755

cat <<'EOF'

Selûne Meta Muse Code CLI adapter ready.
Next steps:
  1. Merge `.muse/settings.template.json` into `~/.config/muse/settings.json`
     (keep `"schema_version": 1`, `"contributor_mode_enabled": false`, and `"mode": "optional"`).
  2. Run with privacy & network hardening enabled:
       MUSE_NO_AUTO_UPDATE=1 muse --contributor-mode off --sandbox-network restricted --trust-workspace
  3. Inspect skills & plugins:
       muse skills list
       muse plugins validate .
  NOTE: Intentionally did NOT create `.agents/memory/MEMORY.md` (Muse loads it even in untrusted workspaces).
EOF
