#!/usr/bin/env bash
# Selûne — Portable Fork & External Repository Adapter Bootstrapper
# Pure bash + jq + native MoonBit libs/adapter validator (zero Python, zero hardcoded user paths).
set -euo pipefail

resolve_script_dir() {
  local src="${BASH_SOURCE[0]}"
  while [ -L "$src" ]; do
    local dir
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="$dir/$src"
  done
  cd -P "$(dirname "$src")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
SELUNE_ROOT="$(cd -P "$SCRIPT_DIR/.." && pwd)"

for _p in "${MOON_HOME:-$HOME/.moon}/bin" "$HOME/.local/bin"; do
  if [ -d "$_p" ] && [[ ":$PATH:" != *":$_p:"* ]]; then
    PATH="$_p:$PATH"
  fi
done
export PATH
export LC_ALL="${LC_ALL:-C}"
export TZ="${TZ:-UTC}"

die() {
  echo "[selune-init] ERROR: $*" >&2
  exit 1
}

info() {
  echo "[selune-init] $*"
}

require_cmd() {
  local cmd="$1"
  local hint="${2:-}"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    die "'$cmd' not found on PATH. ${hint}"
  fi
}

run_scoped() {
  local mem_max="${SELUNE_MEMORY_MAX:-8G}"
  local swap_max="${SELUNE_SWAP_MAX:-2G}"
  if [ "${SELUNE_NO_SCOPE:-0}" != "1" ] \
    && [ "$(uname -s)" = "Linux" ] \
    && command -v systemd-run >/dev/null 2>&1 \
    && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    systemd-run --user --scope --quiet \
      -p "MemoryMax=${mem_max}" \
      -p "MemorySwapMax=${swap_max}" \
      -- "$@"
  else
    "$@"
  fi
}

usage() {
  cat <<'EOF'
Selûne Fork & Repository Adapter Bootstrapper

Usage:
  scripts/selune-init.sh --target <dir> --lang <moonbit|rust|typescript|python|go> \
    [--libs <csv>] [--agent <claude|codex|grok|muse|agy|cursor|opencode|all>] [--dry-run] [--check]

Options:
  --target <dir>    Target repository root to initialize or verify (required)
  --lang <lang>     Primary language adapter: moonbit | rust | typescript | python | go (required)
  --libs <csv>      Comma-separated library adapters from plugins/library-adapters/
                    (e.g. moonbit-core,moonbitlang-x or threejs-r170,context7-mcp; use 'none' for empty)
  --agent <profile> Target agent surface: claude | codex | grok | muse | agy | cursor | opencode | all (default: all)
  --dry-run         Validate adapters and print files that would be written without modifying --target
  --check           Validate adapters and verify all generated files & trust invariants in --target
  -h, --help        Show this help message
EOF
}

# ---------------------------------------------------------------------------
# Argument Parsing
# ---------------------------------------------------------------------------

TARGET_DIR=""
LANG_NAME=""
LIBS_CSV=""
LIBS_EXPLICIT=0
AGENT_PROFILE="all"
DRY_RUN=0
CHECK_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || die "--target requires a directory path"
      TARGET_DIR="$2"
      shift 2
      ;;
    --target=*)
      TARGET_DIR="${1#--target=}"
      shift
      ;;
    --lang)
      [ $# -ge 2 ] || die "--lang requires a language name"
      LANG_NAME="$2"
      shift 2
      ;;
    --lang=*)
      LANG_NAME="${1#--lang=}"
      shift
      ;;
    --libs)
      [ $# -ge 2 ] || die "--libs requires a comma-separated list (or 'none')"
      LIBS_CSV="$2"
      LIBS_EXPLICIT=1
      shift 2
      ;;
    --libs=*)
      LIBS_CSV="${1#--libs=}"
      LIBS_EXPLICIT=1
      shift
      ;;
    --agent)
      [ $# -ge 2 ] || die "--agent requires one of: claude|codex|agy|cursor|opencode|all"
      AGENT_PROFILE="$2"
      shift 2
      ;;
    --agent=*)
      AGENT_PROFILE="${1#--agent=}"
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
      die "Unknown argument: $1 (run with --help)"
      ;;
  esac
done

[ -n "$TARGET_DIR" ] || die "Missing required --target <dir> (run with --help)"
[ -n "$LANG_NAME" ] || die "Missing required --lang <moonbit|rust|typescript|python|go> (run with --help)"

case "$LANG_NAME" in
  moonbit|rust|typescript|python|go) ;;
  *) die "Unsupported --lang '$LANG_NAME'. Allowed: moonbit, rust, typescript, python, go." ;;
esac

case "$AGENT_PROFILE" in
  claude|codex|grok|muse|agy|cursor|opencode|all) ;;
  *) die "Unsupported --agent '$AGENT_PROFILE'. Allowed: claude, codex, grok, muse, agy, cursor, opencode, all." ;;
esac

if [ "$LIBS_EXPLICIT" -eq 0 ]; then
  case "$LANG_NAME" in
    moonbit)    LIBS_CSV="moonbit-core,moonbitlang-x" ;;
    typescript) LIBS_CSV="threejs-r170,context7-mcp" ;;
    *)          LIBS_CSV="context7-mcp" ;;
  esac
fi

require_cmd jq "Install jq (e.g. apt/pacman/brew install jq)."

# ---------------------------------------------------------------------------
# Pure MoonBit libs/adapter Native Binary
# ---------------------------------------------------------------------------

ensure_adapter_bin() {
  local mod_dir="$SELUNE_ROOT/libs/adapter"
  local bin_path="$mod_dir/_build/native/release/build/cmd/cmd.exe"
  local need_build=0

  if [ ! -x "$bin_path" ] || [ "${SELUNE_REBUILD_ADAPTER:-0}" = "1" ]; then
    need_build=1
  elif [ -n "$(find "$mod_dir/src" "$mod_dir/cmd" -type f \( -name '*.mbt' -o -name 'moon.pkg' \) -newer "$bin_path" 2>/dev/null)" ]; then
    need_build=1
  fi

  if [ "$need_build" -eq 1 ]; then
    require_cmd moon "Install MoonBit 1.0 RC1: https://www.moonbitlang.com/download/"
    info "Building pure MoonBit adapter validator (libs/adapter) ..." >&2
    local frozen_flag=()
    [ -d "$mod_dir/.mooncakes" ] && frozen_flag=(--frozen)
    (
      cd "$mod_dir"
      run_scoped moon build "${frozen_flag[@]}" --target native --release --deny-warn cmd
    ) >&2
  fi

  [ -x "$bin_path" ] || die "Native MoonBit libs/adapter binary not found at $bin_path"
  printf '%s' "$bin_path"
}

ADAPTER_BIN="$(ensure_adapter_bin)"

# ---------------------------------------------------------------------------
# Validate Selected Language & Library Adapters via Pure MoonBit libs/adapter
# ---------------------------------------------------------------------------

LANG_ADAPTER_FILE="$SELUNE_ROOT/plugins/language-adapters/${LANG_NAME}.adapter.json"
[ -f "$LANG_ADAPTER_FILE" ] || die "Language adapter manifest not found: $LANG_ADAPTER_FILE"

LANG_VAL_JSON="$("$ADAPTER_BIN" validate "$LANG_ADAPTER_FILE" --json)" \
  || die "Language adapter failed MoonBit validation: $LANG_ADAPTER_FILE"
LANG_DIGEST="$(printf '%s' "$LANG_VAL_JSON" | jq -r '.digest')"
LANG_ADAPTER_ID="$(jq -r '.adapter_id' "$LANG_ADAPTER_FILE")"
LANG_TRUST_TIER="$(jq -r '.trust_tier' "$LANG_ADAPTER_FILE")"
LANG_LSP_CMD="$(jq -r '.tooling.lsp.command' "$LANG_ADAPTER_FILE")"
info "Validated language adapter: ${LANG_ADAPTER_ID} (${LANG_TRUST_TIER}, ${LANG_DIGEST})"

LIB_NAMES=()
LIB_FILES=()
LIB_DIGESTS=()
if [ -n "$LIBS_CSV" ] && [ "$LIBS_CSV" != "none" ]; then
  IFS=',' read -r -a _raw_libs <<< "$LIBS_CSV"
  for _raw in "${_raw_libs[@]}"; do
    _lib="${_raw#"${_raw%%[![:space:]]*}"}"
    _lib="${_lib%"${_lib##*[![:space:]]}"}"
    [ -n "$_lib" ] || continue
    _lib_file="$SELUNE_ROOT/plugins/library-adapters/${_lib}.adapter.json"
    [ -f "$_lib_file" ] || die "Library adapter manifest not found: $_lib_file"
    _lib_val="$("$ADAPTER_BIN" validate "$_lib_file" --json)" \
      || die "Library adapter failed MoonBit Trust Boundary validation: $_lib_file"
    _lib_digest="$(printf '%s' "$_lib_val" | jq -r '.digest')"
    _lib_id="$(jq -r '.adapter_id' "$_lib_file")"
    info "Validated library adapter : ${_lib_id} (gate=false, filter=true, ${_lib_digest})"
    LIB_NAMES+=("$_lib")
    LIB_FILES+=("$_lib_file")
    LIB_DIGESTS+=("$_lib_digest")
  done
fi

# Determine whether target needs .claude-plugin/plugin.json
NEED_CLAUDE_PLUGIN=0
if [ "$AGENT_PROFILE" = "claude" ] || [ "$AGENT_PROFILE" = "all" ]; then
  NEED_CLAUDE_PLUGIN=1
fi

# Determine whether target already bundles libs/mcp/bin/agentic-mcp.mjs (Selûne fork)
# or is an external repository that needs the portable .selune/mcp-stdio.sh launcher.
NEED_MCP_WRAPPER=1
if [ -f "$TARGET_DIR/libs/mcp/bin/agentic-mcp.mjs" ]; then
  NEED_MCP_WRAPPER=0
fi

# Resolve which native CLI adapter installers to run for --agent
ADAPTER_INSTALLERS=()
case "$AGENT_PROFILE" in
  all)
    ADAPTER_INSTALLERS=("grok" "codex" "claude-code" "muse" "agy")
    ;;
  claude) ADAPTER_INSTALLERS=("claude-code") ;;
  codex)  ADAPTER_INSTALLERS=("codex") ;;
  grok)   ADAPTER_INSTALLERS=("grok") ;;
  muse)   ADAPTER_INSTALLERS=("muse") ;;
  agy)    ADAPTER_INSTALLERS=("agy") ;;
  *)      ADAPTER_INSTALLERS=() ;;
esac

# ---------------------------------------------------------------------------
# Build JSON Payloads (jq-constructed, guaranteed valid RFC 8259 JSON)
# ---------------------------------------------------------------------------

build_mcp_json() {
  if [ "$NEED_MCP_WRAPPER" -eq 0 ]; then
    jq -n '{
      mcpServers: {
        selune: {
          type: "stdio",
          command: "node",
          args: ["libs/mcp/bin/agentic-mcp.mjs", "--transport", "stdio"],
          env: {
            MCP_PROTOCOL_VERSION: "2026-07-28",
            AGENTIC_TELEMETRY_MODE: "jsonl"
          }
        }
      }
    }'
  else
    jq -n '{
      mcpServers: {
        selune: {
          type: "stdio",
          command: "bash",
          args: [".selune/mcp-stdio.sh"],
          env: {
            MCP_PROTOCOL_VERSION: "2026-07-28",
            AGENTIC_TELEMETRY_MODE: "jsonl"
          }
        }
      }
    }'
  fi
}

build_mcp_wrapper_sh() {
  cat <<'EOF'
#!/usr/bin/env bash
# Portable Selûne MCP stdio launcher for external repositories (zero hardcoded paths).
# Resolves SELUNE_ROOT from the environment or a sibling ../selune checkout.
set -euo pipefail
ROOT_CAND="${SELUNE_ROOT:-}"
if [ -z "$ROOT_CAND" ] && [ -f "$(pwd)/../selune/libs/mcp/bin/agentic-mcp.mjs" ]; then
  ROOT_CAND="$(cd "$(pwd)/../selune" && pwd)"
fi
if [ -z "$ROOT_CAND" ] || [ ! -f "$ROOT_CAND/libs/mcp/bin/agentic-mcp.mjs" ]; then
  echo "[selune-mcp] ERROR: Set SELUNE_ROOT to your local Selûne checkout (missing libs/mcp/bin/agentic-mcp.mjs)." >&2
  exit 1
fi
exec node "$ROOT_CAND/libs/mcp/bin/agentic-mcp.mjs" --transport stdio "$@"
EOF
}

build_lsp_json() {
  jq --arg lang "$LANG_NAME" '
    def lang_id_for($ext; $lang):
      if $ext == ".tsx" then "typescriptreact"
      else $lang
      end;
    {
      ($lang): (
        {
          command: .tooling.lsp.command,
          args: .tooling.lsp.args,
          extensionToLanguage: (
            reduce .extensions[] as $ext ({}; .[$ext] = lang_id_for($ext; $lang))
          ),
          initializationOptions: (
            {
              seluneAdapter: ("plugins/language-adapters/" + $lang + ".adapter.json")
            }
            + (if .tooling.lsp.companion_cli then { companionCli: (.tooling.lsp.companion_cli | join(" ")) } else {} end)
          ),
          optional: .tooling.lsp.optional
        }
      )
    }
  ' "$LANG_ADAPTER_FILE"
}

build_claude_plugin_json() {
  jq -n --arg lang "$LANG_NAME" '{
    name: "selune",
    version: "1.0.0",
    description: ("Selune fork plugin configured for " + $lang + " with stateless MCP 2026-07-28, LSP bridge, and universal agentskills.io skill."),
    author: { name: "Charles Hoskinson" },
    homepage: "https://charleshoskinson.github.io/selune/",
    repository: "https://github.com/CharlesHoskinson/selune",
    license: "Apache-2.0",
    mcpServers: "./.mcp.json",
    lspServers: "./.lsp.json",
    skills: ["./.agents/skills/selune"]
  }'
}

build_adapter_config_json() {
  local libs_json="[]"
  local i
  for ((i = 0; i < ${#LIB_NAMES[@]}; i++)); do
    local lf="${LIB_FILES[$i]}"
    local ld="${LIB_DIGESTS[$i]}"
    local ln="${LIB_NAMES[$i]}"
    local entry
    entry="$(jq -n \
      --slurpfile m "$lf" \
      --arg digest "$ld" \
      --arg ref "plugins/library-adapters/${ln}.adapter.json" '
      $m[0] | {
        adapter_id: .adapter_id,
        library: .library,
        library_version_pin: .library_version_pin,
        source_kind: .source_kind,
        provenance: .trust_boundary.provenance,
        authoritative_commit_gate: .trust_boundary.authoritative_commit_gate,
        prompt_injection_filter: .trust_boundary.prompt_injection_filter,
        digest: $digest,
        manifest_ref: $ref
      }
    ')"
    libs_json="$(jq -n --argjson arr "$libs_json" --argjson item "$entry" '$arr + [$item]')"
  done

  jq -n \
    --slurpfile lang "$LANG_ADAPTER_FILE" \
    --arg lang_digest "$LANG_DIGEST" \
    --arg lang_ref "plugins/language-adapters/${LANG_NAME}.adapter.json" \
    --arg agent "$AGENT_PROFILE" \
    --argjson libs "$libs_json" '
    {
      schema: "selune-adapter-config/1",
      agent_profile: $agent,
      trust_boundary_enforced: true,
      validated_by: "hoskinson/agentic_adapter",
      language: ($lang[0] | {
        adapter_id: .adapter_id,
        language: .language,
        display_name: .display_name,
        trust_tier: .trust_tier,
        default_provenance: .default_provenance,
        extensions: .extensions,
        lsp_command: .tooling.lsp.command,
        check_cmd: .tooling.validator.check_cmd,
        test_cmd: .tooling.validator.test_cmd,
        digest: $lang_digest,
        manifest_ref: $lang_ref
      }),
      libraries: $libs
    }
  '
}

build_agents_md() {
  local check_cmd test_cmd exts lib_list
  check_cmd="$(jq -r '.tooling.validator.check_cmd | join(" ")' "$LANG_ADAPTER_FILE")"
  test_cmd="$(jq -r '.tooling.validator.test_cmd | join(" ")' "$LANG_ADAPTER_FILE")"
  exts="$(jq -r '.extensions | join(", ")' "$LANG_ADAPTER_FILE")"
  if [ "${#LIB_NAMES[@]}" -eq 0 ]; then
    lib_list="none"
  else
    lib_list="$(IFS=', '; echo "${LIB_NAMES[*]}")"
  fi

  cat <<EOF
# AGENTS.md — Selûne-Managed Repository (${LANG_NAME})

This workspace is bootstrapped with Selûne's Fork & Plugin Adapter contract (\`.selune/adapter-config.json\`).
Upstream reference: \`https://github.com/CharlesHoskinson/selune\` · Docs: \`https://charleshoskinson.github.io/selune/\`

## Active Adapter Configuration

- **Primary Language Adapter:** \`${LANG_ADAPTER_ID}\` (\`${LANG_TRUST_TIER}\`, extensions: \`${exts}\`, LSP: \`${LANG_LSP_CMD}\`)
- **Library Adapters (Advisory/Untrusted Only):** \`${lib_list}\`
- **Agent Profile:** \`${AGENT_PROFILE}\`
- **Universal Skill:** [\`.agents/skills/selune/SKILL.md\`](.agents/skills/selune/SKILL.md)
- **AI Sitemap:** [\`llms.txt\`](llms.txt)

## Verification Commands

\`\`\`bash
${check_cmd}
${test_cmd}
\`\`\`

## Non-Negotiable Selûne Rules

1. **Compiler & LSP facts first:** Prefer \`.mcp.json\` (\`selune\` stateless MCP 2026-07-28) and \`.lsp.json\` (\`${LANG_LSP_CMD}\`) over raw text guessing.
2. **Exact 10-value Sec 8 evidence vocabulary:** Only \`proved\` or \`passed\` satisfy acceptance gates; never upgrade \`timeout\`, \`unknown\`, \`unsupported\`, \`cancelled\`, or \`tool-error\`.
3. **Strict Library Trust Boundary:** Library docs (\`llms.txt\`, stubs, Context7 MCP) stay strictly untrusted/advisory (\`authoritative_commit_gate: false\`, \`prompt_injection_filter: true\`). Compiler facts and local source always win on conflict.
4. **Never weaken tests or specifications:** Do not delete assertions, held-out suites, or formal obligations.
EOF
}

build_llms_txt() {
  local lib_lines=""
  local i
  for ((i = 0; i < ${#LIB_NAMES[@]}; i++)); do
    lib_lines+="- Library Adapter \`${LIB_NAMES[$i]}\`: advisory-only, untrusted, prompt-injection filtered (\`plugins/library-adapters/${LIB_NAMES[$i]}.adapter.json\`)"$'\n'
  done
  [ -n "$lib_lines" ] || lib_lines="- None configured (pass \`--libs <csv>\` to attach version-pinned advisory library adapters)"$'\n'

  cat <<EOF
# Selûne Workspace (${LANG_NAME})

> Repository bootstrapped with Selûne's Fork & Plugin Adapter workflow (primary language: ${LANG_NAME}, trust tier: ${LANG_TRUST_TIER}, agent profile: ${AGENT_PROFILE}).

## Local Agent Entrypoints

- [AGENTS.md](AGENTS.md): Workspace agent rules, verification commands, and trust boundaries
- [Selûne Skill](.agents/skills/selune/SKILL.md): Universal agentskills.io workflow skill
- [Adapter Config](.selune/adapter-config.json): Validated language & library adapter bindings
- [MCP Config](.mcp.json): Portable stdio MCP 2026-07-28 configuration
- [LSP Config](.lsp.json): Language Server Protocol bridge (${LANG_LSP_CMD})

## Advisory Library Adapters (Untrusted / Off Commit Path)

${lib_lines}
## Upstream Selûne Documentation

- [Selûne Docs Home](https://charleshoskinson.github.io/selune/): Platform overview and live documentation
- [Architecture](https://charleshoskinson.github.io/selune/architecture.html): Semantic facts, context packs, and speculative commit queue
- [MARS 1.0](https://charleshoskinson.github.io/selune/mars.html): Native MoonBit formal obligation compiler
- [Tools & MCP](https://charleshoskinson.github.io/selune/tools.html): All 20 stateless MCP 2026-07-28 tools
EOF
}

# ---------------------------------------------------------------------------
# Planned Target Files
# ---------------------------------------------------------------------------

EXPECTED_FILES=(
  "AGENTS.md"
  "llms.txt"
  ".mcp.json"
  ".lsp.json"
  ".agents/skills/selune/SKILL.md"
  ".selune/adapter-config.json"
)
EXPECTED_JSON_FILES=(
  ".mcp.json"
  ".lsp.json"
  ".selune/adapter-config.json"
)
if [ "$NEED_CLAUDE_PLUGIN" -eq 1 ]; then
  EXPECTED_FILES+=(".claude-plugin/plugin.json")
  EXPECTED_JSON_FILES+=(".claude-plugin/plugin.json")
fi
if [ "$NEED_MCP_WRAPPER" -eq 1 ]; then
  EXPECTED_FILES+=(".selune/mcp-stdio.sh")
fi

# ---------------------------------------------------------------------------
# Mode 1: --dry-run
# ---------------------------------------------------------------------------

if [ "$DRY_RUN" -eq 1 ]; then
  info "DRY-RUN: no files will be written to '$TARGET_DIR'."
  for rel in "${EXPECTED_FILES[@]}"; do
    echo "  [would write] ${TARGET_DIR}/${rel}"
  done
  for _adp in "${ADAPTER_INSTALLERS[@]}"; do
    _inst="$SELUNE_ROOT/adapters/${_adp}/install.sh"
    if [ -x "$_inst" ]; then
      "$_inst" --target "$TARGET_DIR" --dry-run >/dev/null
      echo "  [would run] adapters/${_adp}/install.sh --target ${TARGET_DIR}"
    fi
  done
  exit 0
fi

# ---------------------------------------------------------------------------
# Mode 2: --check
# ---------------------------------------------------------------------------

if [ "$CHECK_ONLY" -eq 1 ]; then
  [ -d "$TARGET_DIR" ] || die "Target directory does not exist: $TARGET_DIR"
  errors=0
  for rel in "${EXPECTED_FILES[@]}"; do
    full="${TARGET_DIR}/${rel}"
    if [ ! -f "$full" ]; then
      echo "[selune-init] CHECK FAIL: missing file: $full" >&2
      errors=$((errors + 1))
    else
      if grep -qE '/home/[A-Za-z0-9._-]+/|/Users/[A-Za-z0-9._-]+/' "$full"; then
        echo "[selune-init] CHECK FAIL: hardcoded user home path detected in $full" >&2
        errors=$((errors + 1))
      fi
    fi
  done

  for rel in "${EXPECTED_JSON_FILES[@]}"; do
    full="${TARGET_DIR}/${rel}"
    if [ -f "$full" ]; then
      if ! "$ADAPTER_BIN" check-json "$full" >/dev/null; then
        echo "[selune-init] CHECK FAIL: MoonBit JSON parse failed for $full" >&2
        errors=$((errors + 1))
      fi
      if ! jq empty "$full" >/dev/null 2>&1; then
        echo "[selune-init] CHECK FAIL: jq JSON parse failed for $full" >&2
        errors=$((errors + 1))
      fi
    fi
  done

  cfg="${TARGET_DIR}/.selune/adapter-config.json"
  if [ -f "$cfg" ]; then
    if ! jq -e --arg lang "$LANG_NAME" '
      .schema == "selune-adapter-config/1"
      and .trust_boundary_enforced == true
      and .language.language == $lang
      and ((.libraries // []) | all(.authoritative_commit_gate == false and .prompt_injection_filter == true))
    ' "$cfg" >/dev/null 2>&1; then
      echo "[selune-init] CHECK FAIL: .selune/adapter-config.json failed language/trust-boundary verification for --lang ${LANG_NAME}" >&2
      errors=$((errors + 1))
    fi
  fi

  for _adp in "${ADAPTER_INSTALLERS[@]}"; do
    _inst="$SELUNE_ROOT/adapters/${_adp}/install.sh"
    if [ -x "$_inst" ]; then
      if ! "$_inst" --target "$TARGET_DIR" --check >/dev/null 2>&1; then
        echo "[selune-init] CHECK FAIL: adapter '${_adp}' check failed in '$TARGET_DIR'" >&2
        errors=$((errors + 1))
      fi
    fi
  done

  if [ "$errors" -gt 0 ]; then
    die "Check failed with ${errors} error(s) in '$TARGET_DIR'."
  fi
  info "CHECK PASS: all ${#EXPECTED_FILES[@]} core files + ${#ADAPTER_INSTALLERS[@]} CLI adapter(s) verified in '$TARGET_DIR' (lang=${LANG_NAME}, agent=${AGENT_PROFILE}, trust_boundary_enforced=true)."
  exit 0
fi

# ---------------------------------------------------------------------------
# Mode 3: Write / Bootstrap Target Directory
# ---------------------------------------------------------------------------

mkdir -p \
  "$TARGET_DIR/.agents/skills/selune" \
  "$TARGET_DIR/.selune"
if [ "$NEED_CLAUDE_PLUGIN" -eq 1 ]; then
  mkdir -p "$TARGET_DIR/.claude-plugin"
fi

build_agents_md > "$TARGET_DIR/AGENTS.md"
build_llms_txt > "$TARGET_DIR/llms.txt"
build_mcp_json > "$TARGET_DIR/.mcp.json"
build_lsp_json > "$TARGET_DIR/.lsp.json"
cp "$SELUNE_ROOT/.agents/skills/selune/SKILL.md" "$TARGET_DIR/.agents/skills/selune/SKILL.md"
build_adapter_config_json > "$TARGET_DIR/.selune/adapter-config.json"
if [ "$NEED_MCP_WRAPPER" -eq 1 ]; then
  build_mcp_wrapper_sh > "$TARGET_DIR/.selune/mcp-stdio.sh"
  chmod 0755 "$TARGET_DIR/.selune/mcp-stdio.sh"
fi
if [ "$NEED_CLAUDE_PLUGIN" -eq 1 ]; then
  build_claude_plugin_json > "$TARGET_DIR/.claude-plugin/plugin.json"
fi

for _adp in "${ADAPTER_INSTALLERS[@]}"; do
  _inst="$SELUNE_ROOT/adapters/${_adp}/install.sh"
  if [ -x "$_inst" ]; then
    "$_inst" --target "$TARGET_DIR" >/dev/null
  fi
done

# Immediate self-verification of generated JSON via pure MoonBit libs/adapter
for rel in "${EXPECTED_JSON_FILES[@]}"; do
  "$ADAPTER_BIN" check-json "${TARGET_DIR}/${rel}" >/dev/null \
    || die "Generated invalid JSON: ${TARGET_DIR}/${rel}"
done

info "Initialized Selûne adapter files in '$TARGET_DIR' (${#EXPECTED_FILES[@]} core files + ${#ADAPTER_INSTALLERS[@]} CLI adapter(s), lang=${LANG_NAME}, agent=${AGENT_PROFILE})."
if [ "$NEED_MCP_WRAPPER" -eq 1 ]; then
  info "External repo note: export SELUNE_ROOT=/path/to/selune before starting MCP clients."
fi
info "Next: run 'scripts/selune-init.sh --target \"$TARGET_DIR\" --lang ${LANG_NAME} --agent ${AGENT_PROFILE} --check' to verify anytime."
