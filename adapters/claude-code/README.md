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

## Warden & pre-commit hygiene gates

Keep `PreToolUse` in `.claude/settings.json` focused on the fast `< 15s` held-out and MARS guard (`./scripts/selune-guard-held-out.sh`), and run Selûne's native Warden and unified hygiene gates before committing or freezing a wave:

```bash
./bin/selune warden init --session "<wave-name>"   # Session-start Warden setup
./bin/selune mbti-refresh --dry-run                # Preview stale pkg.generated.mbti packages
./bin/selune warden gate                           # Fail-closed gate (0 CRITICAL/HIGH)
./bin/selune hygiene                               # Unified Warden + MARS + Wiki/SIM gate (--full adds Halmos lint)
```

For dedicated single-lane release worktrees (outside multi-cell parallel waves where sibling cells may leave dirty files mid-turn), you can also attach an opt-in `Stop` hook in `.claude/settings.json` using `[ -x ./bin/selune ] && ./bin/selune warden gate` without altering the `PreToolUse` schema.
