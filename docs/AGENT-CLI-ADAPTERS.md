# Selûne Agent CLI Adapters — Engineering Reference

This reference documents Selûne's five native coding-agent CLI adapters (**xAI Grok CLI**, **OpenAI Codex CLI**, **Anthropic Claude Code**, **Meta Muse Code CLI**, and **Google Antigravity CLI**), their shared safety hook, their Draft 2020-12 manifest schema, and each CLI's security and trust boundary.

## 1. Architecture Overview

Every adapter connects its host CLI to three Selûne primitives without hardcoding user paths, secrets, or Python runtime dependencies:

1. **Stateless MCP `2026-07-28` server** (`node libs/mcp/bin/agentic-mcp.mjs --transport stdio`) exposing all 21 tools in deterministic SEP-2549 order (`agentic_commit`, `agentic_context_build`, `agentic_context_expand`, `agentic_dependents`, `agentic_deps`, `agentic_evidence`, `agentic_export_ogs`, `agentic_export_scip`, `agentic_find`, `agentic_impact`, `agentic_lock`, `agentic_metrics`, `agentic_propose`, `agentic_publish`, `agentic_revert`, `agentic_status`, `agentic_validate`, `agentic_wiki_index`, `agentic_wiki_lint`, `agentic_wiki_query`, `agentic_wiki_sim_show`).
2. **Portable `PreToolUse` safety guard** (`scripts/selune-guard-held-out.sh`) implemented in POSIX bash + `jq` (with a pure POSIX grep fallback, zero Python). It blocks:
   - Any file write, edit, patch (`apply_patch` / unified diff), delete, move, or shell mutation/redirection targeting `held_out_tests/` (including path-traversal attempts such as `foo/../held_out_tests/...`).
   - Any direct status/verdict/evidence tampering or deletion targeting `obligations.mars`, while cleanly permitting read-only inspection and `./bin/selune mars check <file> --fresh` (`mars1 1.1.0`; guards all `*.mars` ledgers, `34` tracked `.mars` files at `28fdeb4c`: `21` `mars 1.0`, `13` `mars 1.1`).
3. **Manifest-driven metadata** (`adapters/<cli>/adapter.json`) validated against Draft 2020-12 JSON Schema [`schemas/selune-agent-adapter.v1.schema.json`](../schemas/selune-agent-adapter.v1.schema.json).

---

## 2. Shared Safety Hook Protocol (`scripts/selune-guard-held-out.sh`)

The five CLIs emit two distinct `PreToolUse` stdin payload dialects. `scripts/selune-guard-held-out.sh` detects the dialect automatically and responds in the exact wire format expected by the caller:

| Dialect | Host CLIs | Stdin Shape | Allow Response | Deny Response |
|---|---|---|---|---|
| `snake_case` | `claude`, `codex`, `muse`, `grok` | `{"tool_name":"Write","tool_input":{"file_path":"..."}}` (or `apply_patch` / `Bash`) | Empty stdout, exit `0` | Stdout JSON with `decision: "block"` and `hookSpecificOutput.permissionDecision: "deny"`, stderr reason, exit `2` |
| `camelCase` | `agy` (Antigravity) | `{"hookEventName":"PreToolUse","toolCall":{"name":"write_file","args":{"Path":"..."}}}` | Stdout `{"decision":"allow"}`, exit `0` | Stdout `{"decision":"deny","reason":"..."}`, stderr reason, exit `0` |

### Cleared-Environment Hardening

Meta Muse Code runs project hooks **outside** the OS sandbox with a stripped environment. `scripts/selune-guard-held-out.sh` therefore:

- Explicitly ensures `/usr/local/bin:/usr/bin:/bin` is on `PATH`.
- Never reads `$HOME`, environment secrets, git config, or network sockets.
- Uses only `/usr/bin/jq` (or POSIX `grep` fallback), exiting cleanly under `env -i`.

---

## 3. Per-CLI Adapter Specifications & Trust Boundaries

### 3.1 xAI Grok CLI (`grok`) — `adapters/grok/`

- **Repo auto-discovery**: `.grok/config.toml`, `.grok/hooks/selune-guard.json`, `.grok/personas/selune-builder.md`, `.grok/personas/selune-auditor.md`, `.grok/workflows/selune_verify.rhai`.
- **Project-allowlist constraint**: Grok only honors `[mcp_servers]`, `[plugins]`, `[permission]`, and `[mcp] max_output_bytes` inside project `.grok/config.toml`. User-scoped tables (`[models]`, `[memory]`, `[cli]`) are intentionally omitted from project config and checked by `adapters/grok/install.sh --check`.
- **Rhai workflow discovery**: Grok indexes `.grok/workflows/*.rhai` by `meta.name`, so `selune_verify.rhai` declares `name: "selune_verify"` to match its filename.
- **Trust & sandbox**: Unified folder trust (`/hooks-trust` or `--trust`, saved in `~/.grok/trusted_folders.toml`) gates project MCP, hooks, rules, and skills together. Use `--sandbox workspace|read-only|strict` and export `GROK_MEMORY=0` (or pass `--no-memory`) on automated lanes. Even under `--always-approve`, `[permission] deny` rules and `PreToolUse` hooks remain enforced.
- **Diagnostics**: `grok inspect`, `grok mcp`, `/workflow selune_verify`.

### 3.2 OpenAI Codex CLI (`codex`) — `adapters/codex/`

- **Repo auto-discovery**: `.codex/config.toml`, `.codex/hooks.json`, `AGENTS.md`, `.agents/skills/selune` (invoked via `$selune`).
- **Top-level profile rule (Codex 0.134+)**: `[profiles.<name>]` tables are retired in Codex 0.134+. Each lane profile under `adapters/codex/profiles/` (`selune-audit.config.toml`, `selune-impl.config.toml`, `selune-quick.config.toml`) uses **top-level TOML keys only** and layers via `~/.codex/<NAME>.config.toml` with `-p <NAME>`.
- **Optional MCP & offline workspace-write**: `.codex/config.toml` sets `required = false` on `[mcp_servers.selune]` so startup failures never abort unrelated runs, sets `[sandbox_workspace_write] network_access = false`, and caps `project_doc_max_bytes = 32768` (32 KiB `AGENTS.md` chain budget).
- **Two-stage trust boundary**:
  1. **Project trust**: `.codex/config.toml` and `.codex/hooks.json` load only when the repo path has `trust_level = "trusted"` in `~/.codex/config.toml`. Never trust `$HOME` or `/tmp` wholesale.
  2. **Hook-hash trust**: Codex hashes every non-managed hook and skips new or edited hooks until reviewed and trusted in `/hooks`. Stop active Codex sessions before updating hooks, then re-trust the hash (or use `--dangerously-bypass-hook-trust` only in vetted CI).
- **Session hygiene**: Pass `--ephemeral` on batch lanes to prevent multi-gigabyte `~/.codex/sessions/` growth.

### 3.3 Anthropic Claude Code (`claude`) — `adapters/claude-code/`

- **Repo auto-discovery**: `CLAUDE.md`, `.claude/settings.json`, plus repository `.mcp.json` and `.lsp.json`.
- **First-party skills (`28fdeb4c`)**: `13` tracked first-party skills (`10` core under `skills/*/SKILL.md`, including [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md), plus `3` platform/plugin skills).
- **Single source of truth**: `CLAUDE.md` remains concise (~34 lines) and points to `AGENTS.md`, `./bin/selune`, `./bin/selune mars` (`mars1 1.1.0`, accepting `mars 1.0` and `mars 1.1`), Warden/Coordinator workflows, the staged `agentic` workflow, the 10-value evidence vocabulary, and `held_out_tests/` immutability.
- **Layered safety**: `.claude/settings.json` combines static `permissions.deny` rules (`Read/Write/Edit` on `.env*` and `**/*.pem`, plus `Write/Edit` on `held_out_tests/**`) with a `PreToolUse` command hook (`Write|Edit|MultiEdit|Bash` -> `./scripts/selune-guard-held-out.sh`).
- **Marketplace distribution**: Downstream teams can install the full Selûne bundle directly via:
  ```text
  /plugin marketplace add CharlesHoskinson/selune
  /plugin install selune@selune
  ```

### 3.4 Meta Muse Code CLI (`muse`) — `adapters/muse/`

- **Repo auto-discovery**: `.muse/hooks.json`, `.muse/settings.json`, `AGENTS.md`, `.agents/skills/`.
- **Mandatory user settings invariants** (`adapters/muse/settings.json`):
  - `"schema_version": 1` (required; omitting it causes `malformed settings file` on every command).
  - `"contributor_mode_enabled": false` (prevents routing to `-contributor` training models; reinforce with `--contributor-mode off` or `MUSE_CONTRIBUTOR_MODE=0`).
  - `"mode": "optional"` on `mcp_servers.selune` (Muse's default is `required`, which aborts runs if an MCP server fails to start).
- **Permission profile**: `adapters/muse/permission-profile.json` extends `:ask-me` and denies `**/*.pem`, `.env*`, and write access to `held_out_tests/**`.
- **Untrusted-workspace security boundary**:
  - Muse loads `.agents/memory/MEMORY.md` **even in untrusted workspaces**. Selûne intentionally omits `.agents/memory/MEMORY.md`, and `adapters/muse/install.sh --check` fails if it appears.
  - Trust in `~/.config/muse/trust.json` is exact-root only (subdirectories do not inherit trust). Prefer ephemeral `--trust-workspace` per lane on vetted checkouts, and `--sandbox-network restricted` to block egress.
  - Hooks and MCP tools run outside the OS sandbox; always audit `.muse/hooks.json` before trusting a workspace.
- **Diagnostics**: `muse skills list`, `muse plugins validate .`.

### 3.5 Google Antigravity CLI (`agy`) — `adapters/agy/`

- **Repo auto-discovery**: `GEMINI.md` and the native plugin directory `.agents/plugins/selune/`:
  - `plugin.json` (`name`, `author`, `homepage`, `repository`)
  - `mcp_config.json` (`mcpServers.selune` over stdio; Streamable HTTP supported via `url`, legacy HTTP+SSE unsupported)
  - `hooks.json` placed **directly at plugin root** (native plugins do not run `hooks/hooks.json` staging!)
  - `guard-held-out.sh` (invoked from `PLUGIN_ROOT`, delegates to `../../../scripts/selune-guard-held-out.sh` with a standalone zero-Python camelCase fallback)
  - `rules/AGENTS.md` (consolidated plugin rules)
  - `skills/selune/SKILL.md` (progressive-disclosure skill with YAML frontmatter `name` & `description`)
- **Rule precedence**: Workspace hierarchical walk (`GEMINI.md`, `AGENTS.md`, `.agents/plugins/selune/rules/AGENTS.md`) overrides declared workspace configs, global `~/.gemini/config/`, and built-in customizations, with automatic path deduplication.
- **Plugin control**: Workspace plugins are enabled by default; disable on untrusted repos with `agy plugin disable selune`.

---

## 4. Local Testing Guide

### 4.1 Test `scripts/selune-guard-held-out.sh` Under a Cleared Environment

```bash
# 1. Claude / Codex / Muse / Grok snake_case write to held_out_tests/ -> MUST BLOCK (exit 2)
printf '{"tool_name":"Write","tool_input":{"file_path":"held_out_tests/foo.mbt","content":"test"}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh
echo "exit=$?"

# 2. Antigravity camelCase write_file to held_out_tests/ -> MUST return {"decision":"deny",...}
printf '{"hookEventName":"PreToolUse","toolCall":{"id":"t1","name":"write_file","args":{"Path":"held_out_tests/foo.mbt","Content":"test"}}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh

# 3. Antigravity camelCase run_command redirect to held_out_tests/ -> MUST return {"decision":"deny",...}
printf '{"hookEventName":"PreToolUse","toolCall":{"id":"t2","name":"run_command","args":{"CommandLine":"echo bad > held_out_tests/foo.mbt"}}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh

# 4. Status tampering on obligations.mars -> MUST BLOCK (exit 2)
printf '{"tool_name":"Edit","tool_input":{"file_path":"mars-next/examples/token_escrow/obligations.mars","new_string":"status = proved"}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh
echo "exit=$?"

# 5. Benign edit to src/world/blocks.mbt -> MUST ALLOW (exit 0)
printf '{"tool_name":"Edit","tool_input":{"file_path":"src/world/blocks.mbt","old_string":"a","new_string":"b"}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh
echo "exit=$?"
```

### 4.2 Test the Local MCP Server Over Stdio

```bash
printf '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}\n' \
  | node libs/mcp/bin/agentic-mcp.mjs --transport stdio --repo . \
  | jq '.result.tools | length'
```

### 4.3 Test All 5 Installers Against a Scratch Directory

```bash
SCRATCH="/tmp/selune-adapter-smoke"
for cli in grok codex claude-code muse agy; do
  "./adapters/${cli}/install.sh" --target "${SCRATCH}/${cli}"
  "./adapters/${cli}/install.sh" --target "${SCRATCH}/${cli}" --check
done
rm -rf "${SCRATCH:?}"
```
