#!/usr/bin/env bash
# Install or verify the Selûne OpenAI Codex CLI adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
# shellcheck source=../_lang-templates.sh
source "${SCRIPT_DIR}/../_lang-templates.sh"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0
INSTALL_PROFILES=0
MCP_LAUNCHER="${SELUNE_MCP_LAUNCHER:-}"
TARGET_LANG="${SELUNE_TARGET_LANG:-}"
SELUNE_ROOT_DIR="${SELUNE_ROOT:-${REPO_ROOT}}"

usage() {
  cat <<'EOF'
Usage: adapters/codex/install.sh [OPTIONS]

Options:
  --target <dir>          Target repository root (default: .)
  --mcp-launcher <path>   Launcher script path for external repos (e.g. .selune/mcp-stdio.sh;
                          env: SELUNE_MCP_LAUNCHER; alias: --mcp-cmd)
  --lang <lang>           Target primary language for non-fork context (env: SELUNE_TARGET_LANG)
  --selune-root <dir>     Selûne checkout root containing templates/manifests (env: SELUNE_ROOT)
  --install-profiles      Also copy the 3 Codex 0.134+ lane profiles into ~/.codex/
                          (or $CODEX_HOME if set); $HOME is never modified without this flag
  --dry-run               Print planned actions without writing files
  --check                 Verify installed Codex adapter files in <dir>
  -h, --help              Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "Error: --target requires a directory" >&2; exit 2; }
      TARGET="$2"
      shift 2
      ;;
    --target=*)
      TARGET="${1#--target=}"
      shift
      ;;
    --mcp-launcher|--mcp-cmd)
      [ $# -ge 2 ] || { echo "Error: $1 requires a launcher path" >&2; exit 2; }
      MCP_LAUNCHER="$2"
      shift 2
      ;;
    --mcp-launcher=*)
      MCP_LAUNCHER="${1#--mcp-launcher=}"
      shift
      ;;
    --mcp-cmd=*)
      MCP_LAUNCHER="${1#--mcp-cmd=}"
      shift
      ;;
    --lang)
      [ $# -ge 2 ] || { echo "Error: --lang requires a language name" >&2; exit 2; }
      TARGET_LANG="$2"
      shift 2
      ;;
    --lang=*)
      TARGET_LANG="${1#--lang=}"
      shift
      ;;
    --selune-root)
      [ $# -ge 2 ] || { echo "Error: --selune-root requires a directory" >&2; exit 2; }
      SELUNE_ROOT_DIR="$2"
      shift 2
      ;;
    --selune-root=*)
      SELUNE_ROOT_DIR="${1#--selune-root=}"
      shift
      ;;
    --install-profiles)
      INSTALL_PROFILES=1
      shift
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

MCP_SCRIPT_ABS="${SELUNE_ROOT_DIR}/libs/mcp/bin/agentic-mcp.mjs"

resolve_abs_dir() {
  local d="$1"
  if [ -d "${d}" ]; then
    (cd -P "${d}" && pwd)
  else
    local parent base
    parent="$(dirname "${d}")"
    base="$(basename "${d}")"
    if [ -d "${parent}" ]; then
      printf '%s/%s' "$(cd -P "${parent}" && pwd)" "${base}"
    else
      printf '%s' "${d}"
    fi
  fi
}

copy_file() {
  local src="$1"
  local dst="$2"
  local mode="${3:-0644}"
  if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[dry-run] install -m ${mode} ${src} -> ${dst}"
    return 0
  fi
  mkdir -p "$(dirname "${dst}")"
  if [ ! "${src}" -ef "${dst}" ]; then
    cp "${src}" "${dst}"
  fi
  chmod "${mode}" "${dst}"
  echo "[installed] ${dst}"
}

toml_quote() {
  local s="$1"
  if command -v jq >/dev/null 2>&1; then
    jq -Rn --arg s "${s}" '$s'
  else
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "${s}"
  fi
}

extract_toml_mcp_cmd() {
  local file="$1"
  awk '
    /^\[/ {
      in_sec = ($0 ~ /^\[mcp_servers\.selune\][[:space:]]*(#.*)?$/)
      next
    }
    in_sec && /^[[:space:]]*command[[:space:]]*=/ {
      sub(/^[[:space:]]*command[[:space:]]*=[[:space:]]*/, "")
      if (match($0, /"([^"\\]|\\.)*"/)) {
        s = substr($0, RSTART + 1, RLENGTH - 2)
        gsub(/\\"/, "\"", s)
        gsub(/\\\\/, "\\", s)
        print s
        exit
      }
    }
  ' "${file}"
}

extract_toml_mcp_script() {
  local file="$1"
  awk '
    /^\[/ {
      in_sec = ($0 ~ /^\[mcp_servers\.selune\][[:space:]]*(#.*)?$/)
      in_args = 0
      next
    }
    in_sec && /^[[:space:]]*args[[:space:]]*=/ {
      in_args = 1
      sub(/^[[:space:]]*args[[:space:]]*=[[:space:]]*/, "")
    }
    in_args {
      if (match($0, /"([^"\\]|\\.)*"/)) {
        s = substr($0, RSTART + 1, RLENGTH - 2)
        gsub(/\\"/, "\"", s)
        gsub(/\\\\/, "\\", s)
        print s
        exit
      }
      if ($0 ~ /\]/) {
        in_args = 0
      }
    }
  ' "${file}"
}

install_config_toml() {
  local dst="$1"
  local target_abs="$2"
  local q_repo
  q_repo="$(toml_quote "${target_abs}")"
  local mcp_cmd mcp_args_line
  if [ -n "${MCP_LAUNCHER}" ]; then
    local q_launcher
    q_launcher="$(toml_quote "${MCP_LAUNCHER}")"
    mcp_cmd="bash"
    mcp_args_line="[${q_launcher}, \"--repo\", ${q_repo}, \"--principal-role\", \"publisher\"]"
  else
    local q_script
    q_script="$(toml_quote "${MCP_SCRIPT_ABS}")"
    mcp_cmd="node"
    mcp_args_line="[${q_script}, \"--transport\", \"stdio\", \"--repo\", ${q_repo}, \"--principal-role\", \"publisher\"]"
  fi

  if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[dry-run] write ${dst} (mcp_servers.selune -> ${mcp_cmd} ${MCP_LAUNCHER:-${MCP_SCRIPT_ABS}} --repo ${target_abs})"
    return 0
  fi

  mkdir -p "$(dirname "${dst}")"
  cat > "${dst}" <<EOF
# Selûne project configuration for OpenAI Codex CLI
# Loaded automatically once this project directory is trusted in ~/.codex/config.toml.
# Top-level keys MUST appear before any [table] header.

project_doc_max_bytes = 32768
project_root_markers = [".git"]

[sandbox_workspace_write]
network_access = false

[mcp_servers.selune]
command = "${mcp_cmd}"
args = ${mcp_args_line}
required = false

[mcp_servers.selune.env]
MCP_PROTOCOL_VERSION = "2026-07-28"
AGENTIC_TELEMETRY_MODE = "jsonl"
EOF
  chmod 0644 "${dst}"
  echo "[installed] ${dst}"
}

validate_adapter_manifest() {
  local root="$1"
  local manifest="${SCRIPT_DIR}/adapter.json"
  if [ ! -f "${manifest}" ]; then
    echo "[FAIL] missing adapter manifest: ${manifest}" >&2
    return 1
  fi
  if command -v jq >/dev/null 2>&1; then
    if ! jq -e '.schema == "selune-agent-adapter/1"' "${manifest}" >/dev/null 2>&1; then
      echo "[FAIL] ${manifest} missing schema selune-agent-adapter/1" >&2
      return 1
    fi
  fi
  if [ -x "${root}/bin/selune" ]; then
    local val_out=""
    if val_out="$("${root}/bin/selune" adapter validate "${manifest}" 2>&1)"; then
      echo "[OK] adapter.json validated by ${root}/bin/selune adapter validate"
    elif printf '%s' "${val_out}" | grep -Fq "unsupported adapter schema 'selune-agent-adapter/1'"; then
      echo "[OK] adapter.json schema check deferred (libs/adapter does not yet enable selune-agent-adapter/1)"
    else
      echo "[FAIL] ${root}/bin/selune adapter validate failed for ${manifest}:" >&2
      printf '%s\n' "${val_out}" >&2
      return 1
    fi
  else
    echo "[OK] adapter.json validation via ./bin/selune skipped (outside Selûne checkout)"
  fi
  return 0
}

check_mcp_script_exists() {
  local root="$1"
  local script_path="$2"
  local label="$3"
  if [ -z "${script_path}" ]; then
    echo "[FAIL] ${label}: missing MCP script/launcher argument" >&2
    return 1
  fi
  local resolved="${script_path}"
  if [[ "${script_path}" != /* ]]; then
    resolved="${root}/${script_path}"
  fi
  if [ ! -f "${resolved}" ]; then
    echo "[FAIL] ${label}: configured MCP script/launcher does not exist on disk: ${resolved}" >&2
    return 1
  fi
  echo "[OK] ${label}: MCP script/launcher exists (${resolved})"
  return 0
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
    if [ -f "${root}/.codex/hooks.json" ] && jq -e '.hooks.PreToolUse | length > 0' "${root}/.codex/hooks.json" >/dev/null 2>&1; then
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

  if [ -f "${root}/.codex/config.toml" ]; then
    if ! grep -Fq '[mcp_servers.selune]' "${root}/.codex/config.toml"; then
      echo "[FAIL] missing [mcp_servers.selune] in ${root}/.codex/config.toml" >&2
      fail=1
    else
      echo "[OK] [mcp_servers.selune] present"
      local mcp_cmd mcp_script
      mcp_cmd="$(extract_toml_mcp_cmd "${root}/.codex/config.toml")"
      mcp_script="$(extract_toml_mcp_script "${root}/.codex/config.toml")"
      if [ -z "${mcp_cmd}" ]; then
        echo "[FAIL] .codex/config.toml missing command under [mcp_servers.selune]" >&2
        fail=1
      fi
      if ! check_mcp_script_exists "${root}" "${mcp_script}" ".codex/config.toml"; then
        fail=1
      fi

      if [ -n "${MCP_LAUNCHER}" ]; then
        if [ "${mcp_cmd}" = "bash" ] \
          && [ "${mcp_script}" = "${MCP_LAUNCHER}" ] \
          && grep -Fq '"--principal-role"' "${root}/.codex/config.toml" \
          && ! grep -Fq 'agentic-mcp.mjs' "${root}/.codex/config.toml"; then
          echo "[OK] .codex/config.toml launches ${MCP_LAUNCHER} with --principal-role"
        else
          echo "[FAIL] .codex/config.toml does not launch '${MCP_LAUNCHER}' with --principal-role or still references agentic-mcp.mjs" >&2
          fail=1
        fi
      fi
    fi

    if ! grep -Fq 'required = false' "${root}/.codex/config.toml"; then
      echo "[FAIL] missing required = false on [mcp_servers.selune]" >&2
      fail=1
    else
      echo "[OK] [mcp_servers.selune] sets required = false"
    fi
  fi

  if ! validate_adapter_manifest "${root}"; then
    fail=1
  fi

  local root_abs
  root_abs="$(resolve_abs_dir "${root}")"
  selune_resolve_lang_context "${root}" "${root_abs}" "${SELUNE_ROOT_DIR}" "${TARGET_LANG}" "${MCP_LAUNCHER}"
  if [ "${SELUNE_USE_LANG_TEMPLATE}" -eq 1 ]; then
    if ! selune_check_no_fork_leaks "${root}" "scripts/selune-guard-held-out.sh"; then
      fail=1
    fi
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
TARGET_ABS="$(resolve_abs_dir "${TARGET}")"
selune_resolve_lang_context "${TARGET}" "${TARGET_ABS}" "${SELUNE_ROOT_DIR}" "${TARGET_LANG}" "${MCP_LAUNCHER}"

install_config_toml "${TARGET}/.codex/config.toml" "${TARGET_ABS}"
copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.codex/hooks.json" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-audit.config.toml" "${TARGET}/.codex/profiles/selune-audit.config.toml" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-impl.config.toml" "${TARGET}/.codex/profiles/selune-impl.config.toml" 0644
copy_file "${SCRIPT_DIR}/profiles/selune-quick.config.toml" "${TARGET}/.codex/profiles/selune-quick.config.toml" 0644
selune_install_guard_script "${SELUNE_ROOT_DIR}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" "${SELUNE_IS_CHECKOUT}"

if [ "${INSTALL_PROFILES}" -eq 1 ]; then
  CODEX_PROFILE_DIR="${CODEX_HOME:-${HOME}/.codex}"
  copy_file "${SCRIPT_DIR}/profiles/selune-audit.config.toml" "${CODEX_PROFILE_DIR}/selune-audit.config.toml" 0644
  copy_file "${SCRIPT_DIR}/profiles/selune-impl.config.toml" "${CODEX_PROFILE_DIR}/selune-impl.config.toml" 0644
  copy_file "${SCRIPT_DIR}/profiles/selune-quick.config.toml" "${CODEX_PROFILE_DIR}/selune-quick.config.toml" 0644
fi

if [ "${DRY_RUN}" -eq 1 ]; then
  exit 0
fi

if [ -n "${MCP_LAUNCHER}" ]; then
  MCP_ADD_HINT="codex mcp add selune -- bash ${MCP_LAUNCHER} --repo ${TARGET_ABS} --principal-role publisher"
else
  MCP_ADD_HINT="codex mcp add selune -- node ${MCP_SCRIPT_ABS} --transport stdio --repo ${TARGET_ABS} --principal-role publisher"
fi

cat <<EOF

Selûne OpenAI Codex CLI adapter ready.
Next steps:
  1. Register MCP server globally (optional — .codex/config.toml also configures it per-project):
       ${MCP_ADD_HINT}
  2. Install top-level lane profiles into ~/.codex/ (Codex 0.134+ reads ~/.codex/<NAME>.config.toml):
       cp .codex/profiles/selune-*.config.toml ~/.codex/
     (Or re-run this installer with --install-profiles to copy them automatically.)
  3. Hook-hash trust: trust this repository in ~/.codex/config.toml and open \`/hooks\` in Codex
     to review and trust \`.codex/hooks.json\` (Codex skips non-managed hooks until their hash is trusted;
     for vetted CI runs you may pass \`--dangerously-bypass-hook-trust\`).
  4. Use \`--ephemeral\` for automated lanes so throwaway runs do not bloat ~/.codex/sessions/.
EOF
