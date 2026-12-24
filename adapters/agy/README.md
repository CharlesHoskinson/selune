# Selûne adapter for Google Antigravity CLI (`agy`)

Antigravity workspace plugin bundle (`.agents/plugins/selune/`) and root `GEMINI.md` rule pointer for Google Antigravity CLI (`agy`) on Selûne (MoonBit 1.0 RC3, `28fdeb4c`, `mars1 1.1.0`). For one-call multi-cell workspace setup, run [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Native plugin layout

Antigravity discovers workspace plugins under `.agents/plugins/<name>/` by walking upward from cwd to `.git`:

```text
GEMINI.md
.agents/plugins/selune/
├── plugin.json               # Plugin manifest (name, author, homepage, repository)
├── mcp_config.json           # Stdio MCP server wiring for `selune`
├── hooks.json                # MUST sit directly at plugin root for native plugins
├── guard-held-out.sh         # Wrapper invoking ../../../scripts/selune-guard-held-out.sh
├── rules/
│   └── AGENTS.md             # Consolidated plugin rules
└── skills/
    └── selune/
        └── SKILL.md          # Progressive-disclosure skill (YAML frontmatter)
```

## Install and verify

```bash
# Install into a target repository or fork
./adapters/agy/install.sh --target /path/to/repo

# Dry-run preview
./adapters/agy/install.sh --target /path/to/repo --dry-run

# Verify installation (checks plugin root hooks.json, JSON validity, frontmatter, and exec bits)
./adapters/agy/install.sh --target /path/to/repo --check
```

## Why `hooks.json` lives directly at plugin root

Antigravity's native plugin loader reads `<plugin_dir>/hooks.json` directly. Only imported Gemini CLI or Claude Code extensions stage `hooks/hooks.json`. With `hooks.json` at `.agents/plugins/selune/hooks.json`, `selune-held-out-guard` registers on discovery without staging.

## Antigravity camelCase hook payloads

Antigravity encodes `PreToolUse` stdin payloads in camelCase protojson (`hookEventName`, `toolCall.name`, `toolCall.args`, e.g., `Path`, `Target`, `Replacement`, `CommandLine`) and expects stdout JSON:

- Allow: `{"decision":"allow"}`
- Deny: `{"decision":"deny","reason":"..."}`

`guard-held-out.sh` delegates to `scripts/selune-guard-held-out.sh` (with a standalone zero-Python camelCase fallback). It runs with its working directory set to `PLUGIN_ROOT` and a 15-second timeout.

## MCP wiring (`mcp_config.json`): stdio and Streamable HTTP

By default, `.agents/plugins/selune/mcp_config.json` launches the local stdio MCP `2026-07-28` server:

```json
{
  "mcpServers": {
    "selune": {
      "command": "node",
      "args": ["libs/mcp/bin/agentic-mcp.mjs", "--transport", "stdio", "--principal-role", "publisher"]
    }
  }
}
```

To point Antigravity at a remote or shared Streamable HTTP deployment, start the server with `--transport http --host 127.0.0.1 --port 8787` and configure `"url": "http://127.0.0.1:8787/mcp"` under `mcpServers.selune`. Antigravity does not support legacy HTTP+SSE.

## `GEMINI.md` and `AGENTS.md` Precedence

Antigravity loads hierarchical rules walking up from cwd to the repository root (`GEMINI.md`, `AGENTS.md`, `.agents/rules/*.md`) and merges active plugin rules from `.agents/plugins/selune/rules/AGENTS.md`. Precedence runs from highest to lowest:

1. Workspace project hierarchical rules (`GEMINI.md`, `AGENTS.md`, `.agents/plugins/selune/rules/AGENTS.md`)
2. Declared workspace JSON configs (`skills.json`, `plugins.json`)
3. Global discovery (`~/.gemini/config/`)
4. Built-in customizations

Antigravity deduplicates resolved paths, so a rule is never injected twice in a single turn.

## Bootstrap, Warden, and Pre-Commit Hygiene Gates

Keep plugin-root `.agents/plugins/selune/hooks.json` focused on `selune-held-out-guard` (`PreToolUse` on `write_file|edit_file|run_command` with `cwd = PLUGIN_ROOT` and camelCase `{"decision":"allow"|"deny"}` output). For multi-cell sessions, start with [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md). Before committing or closing a wave inside a Selûne checkout, run Selûne's native RC3 gates from the repository root (also wired into `.agents/plugins/selune/rules/AGENTS.md` and `.agents/plugins/selune/skills/selune/SKILL.md`):

```bash
./bin/selune doctor --strict-tier 1 --json         # Verify RC3 Tier 0/1 toolchain pins
./bin/selune warden init --session "<wave-name>"   # Session-start Warden setup
./bin/selune mars self-test                        # Verify mars1 1.1.0 (mars 1.0 and mars 1.1)
./bin/selune mbti-refresh --dry-run                # Preview stale pkg.generated.mbti packages
./bin/selune warden gate                           # Fail-closed Warden gate (0 CRITICAL/HIGH)
./bin/selune hygiene                               # Unified Warden + MARS + Wiki/SIM gate (--full adds Halmos lint)
```
