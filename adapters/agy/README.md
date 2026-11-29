# Selûne Adapter for Google Antigravity CLI (`agy`)

Native Antigravity workspace plugin bundle (`.agents/plugins/selune/`) and root `GEMINI.md` rule pointer for **Google Antigravity CLI (`agy`)**.

## Native Plugin Layout

Antigravity automatically discovers workspace plugins under `.agents/plugins/<name>/` by walking upward from cwd to `.git`:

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

## Install & Verify

```bash
# Install into a target repository or fork
./adapters/agy/install.sh --target /path/to/repo

# Dry-run preview
./adapters/agy/install.sh --target /path/to/repo --dry-run

# Verify installation (checks plugin root hooks.json, JSON validity, frontmatter, and exec bits)
./adapters/agy/install.sh --target /path/to/repo --check
```

## Why `hooks.json` Lives Directly at Plugin Root

Antigravity's native plugin loader reads `<plugin_dir>/hooks.json` directly (only imported Gemini CLI or Claude Code extensions stage `hooks/hooks.json`). Placing `hooks.json` at `.agents/plugins/selune/hooks.json` ensures `selune-held-out-guard` registers immediately on discovery without staging.

## Antigravity camelCase Hook Payloads

Antigravity encodes `PreToolUse` stdin payloads in **camelCase** protojson (`hookEventName`, `toolCall.name`, `toolCall.args`, e.g., `Path`, `Target`, `Replacement`, `CommandLine`) and expects stdout JSON:

- Allow: `{"decision":"allow"}`
- Deny: `{"decision":"deny","reason":"..."}`

`guard-held-out.sh` delegates to `scripts/selune-guard-held-out.sh` (with a standalone zero-Python camelCase fallback), running with its working directory set to `PLUGIN_ROOT` and a 15-second timeout.

## MCP Wiring (`mcp_config.json`): Stdio and Streamable HTTP

By default, `.agents/plugins/selune/mcp_config.json` launches the local stdio MCP `2026-07-28` server:

```json
{
  "mcpServers": {
    "selune": {
      "command": "node",
      "args": ["libs/mcp/bin/agentic-mcp.mjs", "--transport", "stdio"]
    }
  }
}
```

To point Antigravity at a remote or shared Streamable HTTP deployment (legacy HTTP+SSE is unsupported in Antigravity), start the server with `--transport http --host 127.0.0.1 --port 8787` and configure `"url": "http://127.0.0.1:8787/mcp"` under `mcpServers.selune`.

## `GEMINI.md` and `AGENTS.md` Precedence

Antigravity loads hierarchical rules walking up from cwd to the repository root (`GEMINI.md`, `AGENTS.md`, `.agents/rules/*.md`) and merges active plugin rules from `.agents/plugins/selune/rules/AGENTS.md`. Precedence runs from highest to lowest:

1. Workspace project hierarchical rules (`GEMINI.md`, `AGENTS.md`, `.agents/plugins/selune/rules/AGENTS.md`)
2. Declared workspace JSON configs (`skills.json`, `plugins.json`)
3. Global discovery (`~/.gemini/config/`)
4. Built-in customizations

Resolved paths are deduplicated automatically so rules are never injected twice in a single turn.
