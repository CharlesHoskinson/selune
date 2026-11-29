#!/usr/bin/env bash
# Install or verify the Selûne xAI Grok CLI adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Usage: adapters/grok/install.sh [OPTIONS]

Options:
  --target <dir>   Target repository root (default: .)
  --dry-run        Print planned actions without writing files
  --check          Verify installed Grok adapter files in <dir>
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
    ".grok/config.toml"
    ".grok/personas/selune-builder.md"
    ".grok/personas/selune-auditor.md"
    ".grok/workflows/selune_verify.rhai"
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

  # Verify project .grok/config.toml only uses Grok project-allowlisted tables
  if grep -Eq '^\[(models|memory|cli|subagents|compat)\b' "${root}/.grok/config.toml"; then
    echo "[FAIL] non-allowlisted top-level table found in ${root}/.grok/config.toml" >&2
    fail=1
  else
    echo "[OK] .grok/config.toml uses project-allowlisted keys only"
  fi

  if ! grep -Fq '[mcp_servers.selune]' "${root}/.grok/config.toml"; then
    echo "[FAIL] missing [mcp_servers.selune] in ${root}/.grok/config.toml" >&2
    fail=1
  else
    echo "[OK] [mcp_servers.selune] present"
  fi

  # Verify Rhai workflow meta.name matches filename
  if ! grep -Fq 'name: "selune_verify"' "${root}/.grok/workflows/selune_verify.rhai"; then
    echo "[FAIL] meta.name != \"selune_verify\" in ${root}/.grok/workflows/selune_verify.rhai" >&2
    fail=1
  else
    echo "[OK] selune_verify.rhai meta.name matches filename"
  fi

  if [ "${fail}" -ne 0 ]; then
    echo "Grok adapter check FAILED." >&2
    exit 1
  fi
  echo "Grok adapter check PASSED (${root})."
}

if [ "${CHECK_ONLY}" -eq 1 ]; then
  check_install "${TARGET}"
  exit 0
fi

if [ "${DRY_RUN}" -eq 0 ]; then
  mkdir -p "${TARGET}"
fi

copy_file "${SCRIPT_DIR}/config.toml" "${TARGET}/.grok/config.toml" 0644
copy_file "${REPO_ROOT}/.grok/personas/selune-builder.md" "${TARGET}/.grok/personas/selune-builder.md" 0644
copy_file "${REPO_ROOT}/.grok/personas/selune-auditor.md" "${TARGET}/.grok/personas/selune-auditor.md" 0644
copy_file "${SCRIPT_DIR}/selune_verify.rhai" "${TARGET}/.grok/workflows/selune_verify.rhai" 0644
copy_file "${REPO_ROOT}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" 0755

cat <<'EOF'

Selûne xAI Grok CLI adapter ready.
Recommended lane defaults:
  export GROK_MEMORY=0
  grok inspect
  grok mcp
  grok --sandbox workspace --no-memory
  # Read-only verification lane:
  grok --sandbox read-only --no-memory
  # In the TUI, launch the bundled verification workflow:
  /workflow selune_verify
EOF
