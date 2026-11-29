# Selûne Adapter for Anthropic Claude Code (`claude`)

Native repository configuration and portable installer bundle for **Anthropic Claude Code**.

## What Gets Installed

| Path | Role |
|---|---|
| `CLAUDE.md` | Concise root entrypoint pointing to `AGENTS.md`, `./bin/selune`, `./bin/selune mars`, the staged `agentic` workflow, the 10-value evidence vocabulary, and `held_out_tests/` immutability. |
| `.claude/settings.json` | Registers the `PreToolUse` guard (`Write\|Edit\|MultiEdit\|Bash` -> `./scripts/selune-guard-held-out.sh`) plus secret deny rules for `.env*` and `**/*.pem`. |
| `scripts/selune-guard-held-out.sh` | Portable zero-Python PreToolUse guard protecting `held_out_tests/` and `obligations.mars`. |

In a full Selûne checkout, Claude Code also automatically discovers the repository's `.mcp.json` (stateless MCP `2026-07-28` server) and `.lsp.json` (MoonBit language server) alongside `.claude/settings.json`.

## Install & Verify

```bash
# Install into a target repository or fork
./adapters/claude-code/install.sh --target /path/to/repo

# Dry-run preview
./adapters/claude-code/install.sh --target /path/to/repo --dry-run

# Verify installation
./adapters/claude-code/install.sh --target /path/to/repo --check
```

## Plugin Marketplace Installation

To install the full Selûne Claude Code plugin (skills, MCP wiring, and workflows) from GitHub:

```text
/plugin marketplace add CharlesHoskinson/selune
/plugin install selune@selune
```

## Repository Auto-Discovery Files

- **`CLAUDE.md`**: Kept deliberately compact so Claude Code loads Selûne invariants immediately while deferring full policy details to `AGENTS.md`.
- **`.claude/settings.json`**: Denies secret reads/writes (`Read/Write/Edit` on `.env*` and `**/*.pem`), denies direct edits to `held_out_tests/**`, and attaches `./scripts/selune-guard-held-out.sh` to `PreToolUse` on `Write|Edit|MultiEdit|Bash`.
- **`.mcp.json`**: Wires the local `selune` MCP server (`node libs/mcp/bin/agentic-mcp.mjs --transport stdio`).
- **`.lsp.json`**: Connects Claude Code's native LSP tooling to MoonBit diagnostics and symbol navigation.

## Security & Trust Model

Claude Code requires explicit workspace trust before running project `.claude/settings.json` hooks or launching project `.mcp.json` / `.lsp.json` servers. Even under `--permission-mode bypassPermissions`, the `permissions.deny` rules and `PreToolUse` exit-2 hard blocks in `.claude/settings.json` remain active.
