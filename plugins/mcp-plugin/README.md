# MoonBit Agentic Platform: stateless MCP plugin (`2026-07-28`)

This directory holds client manifests and configuration templates that connect Antigravity (`agy`), Claude Code, OpenAI Codex CLI, and VS Code to Selûne's thin 21-tool stateless MCP server (`libs/mcp/`, MoonBit 1.0 RC3 at `28fdeb4c`). For full per-CLI adapter bundles (including xAI Grok and Meta Muse Code), see [`adapters/README.md`](../../adapters/README.md); for one-call multi-cell workspace setup, see [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Protocol alignment (`MCP 2026-07-28`)

- The core is stateless. No `initialize`/`initialized` handshake is required, and `Mcp-Session-Id` is retired. Every request is self-describing and can land on any server replica behind a plain round-robin load balancer. The server still accepts legacy `initialize` calls from older clients.
- The optional `server/discover` RPC returns capabilities, extensions, and protocol version.
- HTTP `POST /mcp` accepts and echoes `MCP-Protocol-Version: 2026-07-28`, `Mcp-Method`, `Mcp-Name`, and W3C `traceparent`, so gateways, WAFs, and rate limiters can route requests without parsing JSON bodies.
- `tools/list` returns all 21 tools in deterministic sorted order with `ttlMs` and `cacheScope: "global"`, so prompt caches stay warm across reconnects.
- The tasks extension (`io.modelcontextprotocol/tasks`) gives long-running validations an explicit handle (`hnd:val:...`) that `agentic_status` or `tasks/get` can poll on any replica, reporting strict 10-value Sec 8 statuses aligned with `mars1 1.1.0` (`./bin/selune mars`).

## Files

| File | Target client |
|---|---|
| `mcp-manifest.json` | Canonical MCP 2026-07-28 stateless server manifest |
| `antigravity.mcp.json` | Antigravity CLI (`agy`) & IDE |
| `claude-code.mcp.json` | Claude Code `.mcp.json` |
| `codex.config.toml` | OpenAI Codex CLI `config.toml` snippet |
| `vscode.mcp.json` | VS Code `.vscode/mcp.json` |

## Quick start

```bash
# Stdio transport via unified CLI or direct Node entrypoint (single local agent)
./bin/selune mcp --transport stdio
node libs/mcp/bin/agentic-mcp.mjs --transport stdio --principal-role publisher --repo /path/to/repo

# Stateless HTTP transport (multi-tenant / horizontally scaled fleet)
node libs/mcp/bin/agentic-mcp.mjs --transport http --host 127.0.0.1 --port 8787 --repo /path/to/repo

# Run MCP integration suite
./bin/selune mcp test
```
