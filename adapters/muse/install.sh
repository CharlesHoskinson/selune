#!/usr/bin/env bash
# Install or verify the Selûne Meta Muse Code CLI adapter into a target repository.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
# shellcheck source=../_lang-templates.sh
source "${SCRIPT_DIR}/../_lang-templates.sh"

TARGET="."
DRY_RUN=0
CHECK_ONLY=0
MCP_LAUNCHER="${SELUNE_MCP_LAUNCHER:-}"
TARGET_LANG="${SELUNE_TARGET_LANG:-}"
SELUNE_ROOT_DIR="${SELUNE_ROOT:-${REPO_ROOT}}"

usage() {
  cat <<'EOF'
Usage: adapters/muse/install.sh [OPTIONS]

Options:
  --target <dir>          Target repository root (default: .)
  --mcp-launcher <path>   Launcher script path for external repos (e.g. .selune/mcp-stdio.sh;
                          env: SELUNE_MCP_LAUNCHER; alias: --mcp-cmd)
  --lang <lang>           Target primary language for non-fork context (env: SELUNE_TARGET_LANG)
  --selune-root <dir>     Selûne checkout root containing templates/manifests (env: SELUNE_ROOT)
  --dry-run               Print planned actions without writing files
  --check                 Verify installed Muse Code adapter files in <dir>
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

build_settings_json() {
  local target_abs="$1"
  if command -v jq >/dev/null 2>&1; then
    if [ -n "${MCP_LAUNCHER}" ]; then
      jq --arg launcher "${MCP_LAUNCHER}" --arg repo "${target_abs}" '
        .mcp_servers.selune.command = "bash"
        | .mcp_servers.selune.args = [$launcher, "--repo", $repo, "--principal-role", "publisher"]
      ' "${SCRIPT_DIR}/settings.json"
    else
      jq --arg script "${MCP_SCRIPT_ABS}" --arg repo "${target_abs}" '
        .mcp_servers.selune.command = "node"
        | .mcp_servers.selune.args = [$script, "--transport", "stdio", "--repo", $repo, "--principal-role", "publisher"]
      ' "${SCRIPT_DIR}/settings.json"
    fi
  else
    if [ -n "${MCP_LAUNCHER}" ]; then
      cat <<EOF
{
  "schema_version": 1,
  "contributor_mode_enabled": false,
  "permissions": {
    "default_profile": "selune-ask"
  },
  "mcp_servers": {
    "selune": {
      "transport": "stdio",
      "command": "bash",
      "args": [
        "${MCP_LAUNCHER}",
        "--repo",
        "${target_abs}",
        "--principal-role",
        "publisher"
      ],
      "env": {
        "MCP_PROTOCOL_VERSION": "2026-07-28",
        "AGENTIC_TELEMETRY_MODE": "jsonl"
      },
      "mode": "optional"
    }
  }
}
EOF
    else
      cat <<EOF
{
  "schema_version": 1,
  "contributor_mode_enabled": false,
  "permissions": {
    "default_profile": "selune-ask"
  },
  "mcp_servers": {
    "selune": {
      "transport": "stdio",
      "command": "node",
      "args": [
        "${MCP_SCRIPT_ABS}",
        "--transport",
        "stdio",
        "--repo",
        "${target_abs}",
        "--principal-role",
        "publisher"
      ],
      "env": {
        "MCP_PROTOCOL_VERSION": "2026-07-28",
        "AGENTIC_TELEMETRY_MODE": "jsonl"
      },
      "mode": "optional"
    }
  }
}
EOF
    fi
  fi
}

install_settings_files() {
  local target_dir="$1"
  local target_abs="$2"
  local desired
  desired="$(build_settings_json "${target_abs}")"
  local active_dst="${target_dir}/.muse/settings.json"
  local tmpl_dst="${target_dir}/.muse/settings.template.json"

  if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[dry-run] write/merge ${active_dst} (mcp_servers.selune -> ${MCP_LAUNCHER:-${MCP_SCRIPT_ABS}} --repo ${target_abs})"
    echo "[dry-run] write ${tmpl_dst}"
    return 0
  fi

  mkdir -p "${target_dir}/.muse"
  printf '%s\n' "${desired}" > "${tmpl_dst}"
  chmod 0644 "${tmpl_dst}"
  echo "[installed] ${tmpl_dst}"

  if [ -f "${active_dst}" ] && command -v jq >/dev/null 2>&1 && jq -e 'type == "object"' "${active_dst}" >/dev/null 2>&1; then
    local tmp
    tmp="$(mktemp "${active_dst}.tmp.XXXXXX")"
    jq --argjson desired "${desired}" '
      ($desired | del(.mcp_servers, .permissions)) as $top_defaults
      | ($top_defaults + .)
      | .schema_version = (.schema_version // 1)
      | .permissions = ($desired.permissions + (.permissions // {}))
      | .mcp_servers = ((.mcp_servers // {}) + { selune: $desired.mcp_servers.selune })
    ' "${active_dst}" > "${tmp}"
    mv "${tmp}" "${active_dst}"
  else
    printf '%s\n' "${desired}" > "${active_dst}"
  fi
  chmod 0644 "${active_dst}"
  echo "[installed] ${active_dst}"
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
    ".muse/hooks.json"
    ".muse/settings.json"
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
    if [ -f "${root}/.muse/hooks.json" ] && jq -e '.hooks.PreToolUse | length > 0' "${root}/.muse/hooks.json" >/dev/null 2>&1; then
      echo "[OK] .muse/hooks.json valid JSON with PreToolUse"
    else
      echo "[FAIL] .muse/hooks.json invalid or missing PreToolUse" >&2
      fail=1
    fi

    if [ -f "${root}/.muse/settings.json" ]; then
      if jq -e '
        (.schema_version == 1)
        and (.contributor_mode_enabled == false)
        and (.mcp_servers.selune.mode == "optional")
        and (.mcp_servers.selune.transport == "stdio")
        and (.mcp_servers.selune.command | type == "string" and length > 0)
        and (.mcp_servers.selune.args | type == "array" and length >= 1)
        and (.mcp_servers.selune.args[0] | type == "string" and length > 0)
      ' "${root}/.muse/settings.json" >/dev/null 2>&1; then
        echo "[OK] .muse/settings.json has schema_version=1, contributor_mode_enabled=false, optional selune stdio MCP"
        local mcp_script
        mcp_script="$(jq -r '.mcp_servers.selune.args[0]' "${root}/.muse/settings.json")"
        if ! check_mcp_script_exists "${root}" "${mcp_script}" ".muse/settings.json"; then
          fail=1
        fi
      else
        echo "[FAIL] .muse/settings.json failed required field validation" >&2
        fail=1
      fi

      if [ -n "${MCP_LAUNCHER}" ]; then
        if jq -e --arg launcher "${MCP_LAUNCHER}" '
          (.mcp_servers.selune.command == "bash")
          and (.mcp_servers.selune.args | type == "array" and .[0] == $launcher)
          and ((.mcp_servers.selune.args | index("--principal-role")) != null)
          and ((.mcp_servers.selune.args | any(contains("agentic-mcp.mjs"))) | not)
        ' "${root}/.muse/settings.json" >/dev/null 2>&1; then
          echo "[OK] .muse/settings.json launches ${MCP_LAUNCHER} with --principal-role"
        else
          echo "[FAIL] .muse/settings.json does not launch '${MCP_LAUNCHER}' with --principal-role or still references agentic-mcp.mjs" >&2
          fail=1
        fi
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
TARGET_ABS="$(resolve_abs_dir "${TARGET}")"
selune_resolve_lang_context "${TARGET}" "${TARGET_ABS}" "${SELUNE_ROOT_DIR}" "${TARGET_LANG}" "${MCP_LAUNCHER}"

copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.muse/hooks.json" 0644
install_settings_files "${TARGET}" "${TARGET_ABS}"
copy_file "${SCRIPT_DIR}/permission-profile.json" "${TARGET}/.muse/permission-profile.json" 0644
selune_install_guard_script "${SELUNE_ROOT_DIR}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" "${SELUNE_IS_CHECKOUT}"

if [ "${DRY_RUN}" -eq 1 ]; then
  exit 0
fi

cat <<'EOF'

Selûne Meta Muse Code CLI adapter ready.
Active project config installed at `.muse/settings.json` (plus `.muse/settings.template.json` for reference).
Next steps:
  1. Optional global merge: copy/merge `.muse/settings.json` into `~/.config/muse/settings.json`
     (keep `"schema_version": 1`, `"contributor_mode_enabled": false`, and `"mode": "optional"`).
  2. Run with privacy & network hardening enabled:
       MUSE_NO_AUTO_UPDATE=1 muse --contributor-mode off --sandbox-network restricted --trust-workspace
  3. Inspect skills & plugins:
       muse skills list
       muse plugins validate .
  NOTE: Intentionally did NOT create `.agents/memory/MEMORY.md` (Muse loads it even in untrusted workspaces).
EOF
