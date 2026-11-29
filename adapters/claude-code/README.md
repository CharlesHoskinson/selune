# Selûne adapter for Anthropic Claude Code (`claude`)

Repository configuration and a portable installer bundle for Anthropic Claude Code.

## What gets installed

| Path | Role |
|---|---|
| `CLAUDE.md` | Short root entrypoint that points to `AGENTS.md`, `./bin/selune`, `./bin/selune mars`, the staged `agentic` workflow, the 10-value evidence vocabulary, and `held_out_tests/` immutability. |
| `.claude/settings.json` | Registers the `PreToolUse` guard (`Write\|Edit\|MultiEdit\|Bash` to `./scripts/selune-guard-held-out.sh`) plus secret deny rules for `.env*` and `**/*.pem`. |
| `.mcp.json` | Active stdio MCP `2026-07-28` server wiring (`node libs/mcp/bin/agentic-mcp.mjs --transport stdio --principal-role publisher`, or `bash <launcher> --principal-role publisher` when `--mcp-launcher` is passed; merges cleanly without clobbering unrelated servers). |
| `scripts/selune-guard-held-out.sh` | Portable zero-Python PreToolUse guard that protects `held_out_tests/` and `obligations.mars`. |

In a full Selûne checkout, Claude Code also discovers the repository's `.lsp.json` (MoonBit language server) alongside `.claude/settings.json` and `.mcp.json`.

## Install and verify

```bash
# Install into a target repository or fork
./adapters/claude-code/install.sh --target /path/to/repo

# Dry-run preview
./adapters/claude-code/install.sh --target /path/to/repo --dry-run

# Verify installation
./adapters/claude-code/install.sh --target /path/to/repo --check
```

## Plugin marketplace installation

To install the full Selûne Claude Code plugin (skills, MCP wiring, and workflows) from GitHub:

```text
/plugin marketplace add CharlesHoskinson/selune
/plugin install selune@selune
```

## Repository auto-discovery files

- `CLAUDE.md` is kept short, so Claude Code loads the Selûne invariants at once and leaves the full policy details to `AGENTS.md`.
- `.claude/settings.json` denies secret reads and writes (`Read/Write/Edit` on `.env*` and `**/*.pem`), denies direct edits to `held_out_tests/**`, and attaches `./scripts/selune-guard-held-out.sh` to `PreToolUse` on `Write|Edit|MultiEdit|Bash`.
- `.mcp.json` wires the local `selune` MCP server (`node libs/mcp/bin/agentic-mcp.mjs --transport stdio --principal-role publisher`, or `bash .selune/mcp-stdio.sh --principal-role publisher` outside a Selûne checkout).
- `.lsp.json` connects Claude Code's LSP tooling to MoonBit diagnostics and symbol navigation.

## Security and trust model

Claude Code requires explicit workspace trust before it runs project `.claude/settings.json` hooks or launches project `.mcp.json` / `.lsp.json` servers. Under `--permission-mode bypassPermissions`, the `permissions.deny` rules and `PreToolUse` exit-2 hard blocks in `.claude/settings.json` stay active.
