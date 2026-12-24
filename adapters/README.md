# Selûne agent CLI adapters

Adapters for the five supported coding-agent CLIs on Selûne (MoonBit 1.0 RC3, `28fdeb4c`). Every adapter wires the stateless 21-tool Selûne MCP `2026-07-28` server (`libs/mcp/bin/agentic-mcp.mjs` inside a Selûne checkout, or `.selune/mcp-stdio.sh` via `--mcp-launcher` in external repositories, with explicit `--principal-role publisher`), attaches the shared zero-Python `PreToolUse` guard (`scripts/selune-guard-held-out.sh`) that protects `held_out_tests/` and MARS obligation ledgers, configures rules and skills discovery (including [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) for one-call multi-cell setup), and validates against [`schemas/selune-agent-adapter.v1.schema.json`](../schemas/selune-agent-adapter.v1.schema.json).

## Comparison matrix

| Adapter | CLI and vendor | Repo auto-discovery config paths | MCP transport and mode | Hook format and payload casing | Sandbox profiles | Privacy defaults | Install command |
|---|---|---|---|---|---|---|---|
| [`grok`](./grok/README.md) | `grok` (xAI) | `.grok/config.toml`, `.grok/hooks/selune-guard.json`, `.grok/personas/*.md`, `.grok/workflows/selune_verify.rhai` | `stdio` (and Streamable HTTP) via `[mcp_servers.selune]`, `max_output_bytes = 262144` | `.grok/hooks/selune-guard.json` (`snake_case`, exit `2` / `permissionDecision: deny`) | `workspace`, `read-only`, `strict` (`--sandbox`) | `GROK_MEMORY=0` / `--no-memory` for automated lanes | `./adapters/grok/install.sh --target <repo>` |
| [`codex`](./codex/README.md) | `codex` (OpenAI) | `.codex/config.toml`, `.codex/hooks.json`, `.codex/profiles/selune-*.config.toml`, `AGENTS.md` (32 KiB cap) | `stdio` (and Streamable HTTP) via `[mcp_servers.selune]` with `required = false` | `.codex/hooks.json` (`snake_case`, `Bash\|apply_patch\|Write\|Edit`, hook-hash trust via `/hooks`) | Top-level 0.134+ profiles (`--install-profiles` writes `~/.codex/`): `selune-audit` (`read-only`), `selune-impl` (`workspace-write`, `network_access = false`), `selune-quick` | `--ephemeral` to avoid session DB bloat | `./adapters/codex/install.sh --target <repo>` |
| [`claude-code`](./claude-code/README.md) | `claude` (Anthropic) | `CLAUDE.md`, `.claude/settings.json`, `.mcp.json`, `.lsp.json` | `stdio` (and Streamable HTTP) via active `.mcp.json` (written by `install.sh`) or plugin marketplace | `.claude/settings.json` `PreToolUse` (`snake_case`, `Write\|Edit\|MultiEdit\|Bash`, exit `2` + `permissionDecision: deny`) | `default`, `plan` (read-only), `bypassPermissions` (deny rules + hooks stay active) | `--no-session-persistence`; `.env*` & `**/*.pem` denied | `./adapters/claude-code/install.sh --target <repo>` |
| [`muse`](./muse/README.md) | `muse` (Meta) | `.muse/settings.json`, `.muse/hooks.json`, `AGENTS.md` (`.agents/memory/MEMORY.md` intentionally absent) | `stdio` (and Streamable HTTP) in active `.muse/settings.json` (`schema_version: 1`, `mode: "optional"`) | `.muse/hooks.json` (`snake_case`, runs outside sandbox with cleared env) | `selune-ask` (extends `:ask-me`, denies `**/*.pem`, `.env*`, `held_out_tests/**`), `read-only`, `--sandbox-network restricted` | `contributor_mode_enabled: false`, `--contributor-mode off`, `--no-session-log` | `./adapters/muse/install.sh --target <repo>` |
| [`agy`](./agy/README.md) | `agy` (Google) | `GEMINI.md`, `.agents/plugins/selune/{plugin,mcp_config,hooks}.json`, `rules/AGENTS.md`, `.agents/skills/selune/SKILL.md` (this repository; an installed target gets its own skill copy) | `stdio` (and Streamable HTTP; no legacy SSE) via `.agents/plugins/selune/mcp_config.json` | Plugin-root `.agents/plugins/selune/hooks.json` (`camelCase` `toolCall.args`, stdout `{"decision":"allow"\|"deny"}`) | `workspace-default`, `readonly-audit` (`--approval-mode plan`) | Conversation-scoped transcripts; plugin hooks bounded to 15 s | `./adapters/agy/install.sh --target <repo>` |

## Install and verify

Every installer is idempotent and supports `--target <dir>`, `--mcp-launcher <path>` (or `SELUNE_MCP_LAUNCHER=<path>` for external repositories using `.selune/mcp-stdio.sh`), `--lang <lang>` (or `SELUNE_TARGET_LANG=<lang>`), `--selune-root <dir>` (or `SELUNE_ROOT=<dir>`), `--dry-run`, and `--check` (plus `--install-profiles` on Codex):

```bash
# Verify all 5 adapters in the current repository
for cli in grok codex claude-code muse agy; do
  "./adapters/${cli}/install.sh" --target . --check
done

# Install a single adapter into a downstream fork or project
./adapters/codex/install.sh --target /path/to/your-repo --mcp-launcher .selune/mcp-stdio.sh
./adapters/codex/install.sh --target /path/to/your-repo --mcp-launcher .selune/mcp-stdio.sh --check
```

## Bootstrap, Warden, and Pre-Commit Hygiene Gates

`PreToolUse` hooks remain lightweight (`scripts/selune-guard-held-out.sh`, `< 15s`) so every tool call stays fast and external forks without `./bin/selune` never fail. Inside a Selûne checkout (MoonBit 1.0 RC3, `mars1 1.1.0`), use [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) for multi-cell session setup and run the native Warden, MARS, coordinator, and hygiene gates before cutting any commit, PR, or release freeze:

```bash
# One-call multi-cell preflight (read-only plan mode) and RC3 Tier 0/1 check
selune-bootstrap plan --target . --cells 10 --ramdisk-gib 16
./bin/selune doctor --strict-tier 1 --json

# Session start: initialize docs/warden/WARDEN-LOG.md and print canonical Warden brief
./bin/selune warden init --session "<wave-name>"

# Check MARS 1.0/1.1 self-test (mars1 1.1.0) and refresh stale pkg.generated.mbti interfaces
./bin/selune mars self-test
./bin/selune mbti-refresh --dry-run
./bin/selune mbti-refresh

# Enforce Warden gate (0 CRITICAL/HIGH; add --strict to block MEDIUM too)
./bin/selune warden gate

# Unified SIM-1 pre-commit/pre-freeze gate (Warden + MARS fresh pins + Wiki/SIM + optional --full Halmos lint)
./bin/selune hygiene
```

See [`docs/AGENT-CLI-ADAPTERS.md`](../docs/AGENT-CLI-ADAPTERS.md) for architecture, trust boundaries, hook payload contracts, and local testing procedures.
