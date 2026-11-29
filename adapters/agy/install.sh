#!/usr/bin/env bash
# Install or verify the Selûne Google Antigravity CLI (agy) adapter into a target repository.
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
Usage: adapters/agy/install.sh [OPTIONS]

Options:
  --target <dir>          Target repository root (default: .)
  --mcp-launcher <path>   Launcher script path for external repos (e.g. .selune/mcp-stdio.sh;
                          env: SELUNE_MCP_LAUNCHER; alias: --mcp-cmd)
  --lang <lang>           Target primary language for non-fork templates (env: SELUNE_TARGET_LANG)
  --selune-root <dir>     Selûne checkout root containing templates/manifests (env: SELUNE_ROOT)
  --dry-run               Print planned actions without writing files
  --check                 Verify installed Antigravity (agy) adapter files in <dir>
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

build_mcp_config_json() {
  local target_abs="$1"
  if command -v jq >/dev/null 2>&1; then
    if [ -n "${MCP_LAUNCHER}" ]; then
      jq -n --arg launcher "${MCP_LAUNCHER}" --arg repo "${target_abs}" '{
        mcpServers: {
          selune: {
            command: "bash",
            args: [$launcher, "--repo", $repo, "--principal-role", "publisher"],
            env: {
              MCP_PROTOCOL_VERSION: "2026-07-28",
              AGENTIC_TELEMETRY_MODE: "jsonl"
            }
          }
        }
      }'
    else
      jq -n --arg script "${MCP_SCRIPT_ABS}" --arg repo "${target_abs}" '{
        mcpServers: {
          selune: {
            command: "node",
            args: [$script, "--transport", "stdio", "--repo", $repo, "--principal-role", "publisher"],
            env: {
              MCP_PROTOCOL_VERSION: "2026-07-28",
              AGENTIC_TELEMETRY_MODE: "jsonl"
            }
          }
        }
      }'
    fi
  else
    if [ -n "${MCP_LAUNCHER}" ]; then
      cat <<EOF
{
  "mcpServers": {
    "selune": {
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
      }
    }
  }
}
EOF
    else
      cat <<EOF
{
  "mcpServers": {
    "selune": {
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
      }
    }
  }
}
EOF
    fi
  fi
}

install_mcp_config_json() {
  local dst="$1"
  local target_abs="$2"
  local desired
  desired="$(build_mcp_config_json "${target_abs}")"
  if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[dry-run] write ${dst} (mcpServers.selune -> ${MCP_LAUNCHER:-${MCP_SCRIPT_ABS}} --repo ${target_abs})"
    return 0
  fi
  mkdir -p "$(dirname "${dst}")"
  printf '%s\n' "${desired}" > "${dst}"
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
    if [ -f "${plugin_dir}/plugin.json" ] && jq -e '(.name == "selune") and (.homepage | type == "string") and (.repository != null)' "${plugin_dir}/plugin.json" >/dev/null 2>&1; then
      echo "[OK] plugin.json valid"
    else
      echo "[FAIL] plugin.json invalid" >&2
      fail=1
    fi

    if [ -f "${plugin_dir}/mcp_config.json" ]; then
      if jq -e '(.mcpServers.selune.command | type == "string" and length > 0) and (.mcpServers.selune.args | type == "array" and length >= 1) and (.mcpServers.selune.args[0] | type == "string" and length > 0)' "${plugin_dir}/mcp_config.json" >/dev/null 2>&1; then
        echo "[OK] mcp_config.json valid"
        local mcp_script
        mcp_script="$(jq -r '.mcpServers.selune.args[0]' "${plugin_dir}/mcp_config.json")"
        if ! check_mcp_script_exists "${root}" "${mcp_script}" ".agents/plugins/selune/mcp_config.json"; then
          fail=1
        fi
      else
        echo "[FAIL] mcp_config.json invalid or missing mcpServers.selune command/args" >&2
        fail=1
      fi

      if [ -n "${MCP_LAUNCHER}" ]; then
        if jq -e --arg launcher "${MCP_LAUNCHER}" '
          (.mcpServers.selune.command == "bash")
          and (.mcpServers.selune.args | type == "array" and .[0] == $launcher)
          and ((.mcpServers.selune.args | index("--principal-role")) != null)
          and ((.mcpServers.selune.args | any(contains("agentic-mcp.mjs"))) | not)
        ' "${plugin_dir}/mcp_config.json" >/dev/null 2>&1; then
          echo "[OK] mcp_config.json launches ${MCP_LAUNCHER} with --principal-role"
        else
          echo "[FAIL] mcp_config.json does not launch '${MCP_LAUNCHER}' with --principal-role or still references agentic-mcp.mjs" >&2
          fail=1
        fi
      fi
    fi

    if [ -f "${plugin_dir}/hooks.json" ] && jq -e '."selune-held-out-guard".PreToolUse[0].matcher == "write_file|edit_file|run_command" and ."selune-held-out-guard".PreToolUse[0].hooks[0].command == "./guard-held-out.sh"' "${plugin_dir}/hooks.json" >/dev/null 2>&1; then
      echo "[OK] hooks.json valid with selune-held-out-guard PreToolUse"
    else
      echo "[FAIL] hooks.json invalid" >&2
      fail=1
    fi
  fi

  # Verify SKILL.md YAML frontmatter has name & description
  if [ -f "${plugin_dir}/skills/selune/SKILL.md" ] \
     && grep -Eq '^name:[[:space:]]+selune$' "${plugin_dir}/skills/selune/SKILL.md" \
     && grep -Eq '^description:[[:space:]]+' "${plugin_dir}/skills/selune/SKILL.md"; then
    echo "[OK] skills/selune/SKILL.md frontmatter valid"
  else
    echo "[FAIL] skills/selune/SKILL.md missing name or description frontmatter" >&2
    fail=1
  fi

  if ! validate_adapter_manifest "${root}"; then
    fail=1
  fi

  local root_abs
  root_abs="$(resolve_abs_dir "${root}")"
  selune_resolve_lang_context "${root}" "${root_abs}" "${SELUNE_ROOT_DIR}" "${TARGET_LANG}" "${MCP_LAUNCHER}"
  if [ "${SELUNE_USE_LANG_TEMPLATE}" -eq 1 ]; then
    if ! selune_check_no_fork_leaks "${root}" \
      "GEMINI.md" \
      ".agents/plugins/selune/rules/AGENTS.md" \
      ".agents/plugins/selune/skills/selune/SKILL.md" \
      ".agents/plugins/selune/guard-held-out.sh" \
      "scripts/selune-guard-held-out.sh"; then
      fail=1
    else
      echo "[OK] generated Antigravity (agy) files free of repo-internal/MoonBit-only leaks (lang=${RESOLVED_LANG})"
    fi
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
TARGET_ABS="$(resolve_abs_dir "${TARGET}")"
selune_resolve_lang_context "${TARGET}" "${TARGET_ABS}" "${SELUNE_ROOT_DIR}" "${TARGET_LANG}" "${MCP_LAUNCHER}"

if [ "${SELUNE_USE_LANG_TEMPLATE}" -eq 1 ]; then
  selune_write_generated_file "${TARGET}/GEMINI.md" 0644 selune_render_gemini_md
else
  copy_file "${SELUNE_ROOT_DIR}/GEMINI.md" "${TARGET}/GEMINI.md" 0644
fi
copy_file "${SCRIPT_DIR}/plugin.json" "${TARGET}/.agents/plugins/selune/plugin.json" 0644
install_mcp_config_json "${TARGET}/.agents/plugins/selune/mcp_config.json" "${TARGET_ABS}"
copy_file "${SCRIPT_DIR}/hooks.json" "${TARGET}/.agents/plugins/selune/hooks.json" 0644
selune_install_agy_guard_wrapper "${SELUNE_ROOT_DIR}/.agents/plugins/selune/guard-held-out.sh" "${TARGET}/.agents/plugins/selune/guard-held-out.sh" "${SELUNE_IS_CHECKOUT}" "${RESOLVED_LANG}"
if [ "${SELUNE_USE_LANG_TEMPLATE}" -eq 1 ]; then
  selune_write_generated_file "${TARGET}/.agents/plugins/selune/rules/AGENTS.md" 0644 selune_render_agy_rules_md
  selune_write_generated_file "${TARGET}/.agents/plugins/selune/skills/selune/SKILL.md" 0644 selune_render_agy_skill_md
else
  copy_file "${SELUNE_ROOT_DIR}/.agents/plugins/selune/rules/AGENTS.md" "${TARGET}/.agents/plugins/selune/rules/AGENTS.md" 0644
  copy_file "${SELUNE_ROOT_DIR}/.agents/plugins/selune/skills/selune/SKILL.md" "${TARGET}/.agents/plugins/selune/skills/selune/SKILL.md" 0644
fi
selune_install_guard_script "${SELUNE_ROOT_DIR}/scripts/selune-guard-held-out.sh" "${TARGET}/scripts/selune-guard-held-out.sh" "${SELUNE_IS_CHECKOUT}"

if [ "${DRY_RUN}" -eq 1 ]; then
  exit 0
fi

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
