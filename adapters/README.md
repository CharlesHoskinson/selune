# Selûne Agent CLI Adapters

Native, standards-accurate adapters for **all five** supported coding-agent CLIs. Every adapter wires the stateless Selûne MCP `2026-07-28` server (`libs/mcp/bin/agentic-mcp.mjs`), attaches the shared zero-Python `PreToolUse` guard (`scripts/selune-guard-held-out.sh`) protecting `held_out_tests/` and `obligations.mars`, configures rules/skills discovery, and validates against [`schemas/selune-agent-adapter.v1.schema.json`](../schemas/selune-agent-adapter.v1.schema.json).

## Comparison Matrix

| Adapter | CLI & Vendor | Repo Auto-Discovery Config Paths | MCP Transport & Mode | Hook Format & Payload Casing | Sandbox Profiles | Privacy Defaults | Install Command |
|---|---|---|---|---|---|---|---|
| [`grok`](./grok/README.md) | `grok` (xAI) | `.grok/config.toml`, `.grok/personas/*.md`, `.grok/workflows/selune_verify.rhai` | `stdio` (and Streamable HTTP) via `[mcp_servers.selune]`, `max_output_bytes = 262144` | Compatible `.claude/settings.json` / `.grok/hooks/*.json` (`snake_case`, exit `2` / `permissionDecision: deny`) | `workspace`, `read-only`, `strict` (`--sandbox`) | `GROK_MEMORY=0` / `--no-memory` for automated lanes | `./adapters/grok/install.sh --target <repo>` |
| [`codex`](./codex/README.md) | `codex` (OpenAI) | `.codex/config.toml`, `.codex/hooks.json`, `AGENTS.md` (32 KiB cap) | `stdio` (and Streamable HTTP) via `[mcp_servers.selune]` with `required = false` | `.codex/hooks.json` (`snake_case`, `Bash\|apply_patch\|Write\|Edit`, hook-hash trust via `/hooks`) | Top-level 0.134+ profiles: `selune-audit` (`read-only`), `selune-impl` (`workspace-write`, `network_access = false`), `selune-quick` | `--ephemeral` to avoid session DB bloat | `./adapters/codex/install.sh --target <repo>` |
| [`claude-code`](./claude-code/README.md) | `claude` (Anthropic) | `CLAUDE.md`, `.claude/settings.json`, `.mcp.json`, `.lsp.json` | `stdio` (and Streamable HTTP) via `.mcp.json` or plugin marketplace | `.claude/settings.json` `PreToolUse` (`snake_case`, `Write\|Edit\|MultiEdit\|Bash`, exit `2` + `permissionDecision: deny`) | `default`, `plan` (read-only), `bypassPermissions` (deny rules + hooks stay active) | `--no-session-persistence`; `.env*` & `**/*.pem` denied | `./adapters/claude-code/install.sh --target <repo>` |
| [`muse`](./muse/README.md) | `muse` (Meta) | `.muse/hooks.json`, `AGENTS.md` (`.agents/memory/MEMORY.md` intentionally absent) | `stdio` (and Streamable HTTP) in `settings.json` (`schema_version: 1`, `mode: "optional"`) | `.muse/hooks.json` (`snake_case`, runs outside sandbox with cleared env) | `selune-ask` (extends `:ask-me`, denies `**/*.pem`, `.env*`, `held_out_tests/**`), `read-only`, `--sandbox-network restricted` | `contributor_mode_enabled: false`, `--contributor-mode off`, `--no-session-log` | `./adapters/muse/install.sh --target <repo>` |
| [`agy`](./agy/README.md) | `agy` (Google) | `GEMINI.md`, `.agents/plugins/selune/{plugin,mcp_config,hooks}.json`, `rules/AGENTS.md`, `skills/selune/SKILL.md` | `stdio` (and Streamable HTTP; no legacy SSE) via `.agents/plugins/selune/mcp_config.json` | Plugin-root `.agents/plugins/selune/hooks.json` (`camelCase` `toolCall.args`, stdout `{"decision":"allow"\|"deny"}`) | `workspace-default`, `readonly-audit` (`--approval-mode plan`) | Conversation-scoped transcripts; plugin hooks bounded to 15 s | `./adapters/agy/install.sh --target <repo>` |

## Quick Install & Verification

Every installer is idempotent and supports `--target <dir>`, `--dry-run`, and `--check`:

```bash
# Verify all 5 adapters in the current repository
for cli in grok codex claude-code muse agy; do
  "./adapters/${cli}/install.sh" --target . --check
done

# Install a single adapter into a downstream fork or project
./adapters/codex/install.sh --target /path/to/your-repo
./adapters/codex/install.sh --target /path/to/your-repo --check
```

For architecture, trust boundaries, hook payload contracts, and local testing procedures, see [`docs/AGENT-CLI-ADAPTERS.md`](../docs/AGENT-CLI-ADAPTERS.md).
