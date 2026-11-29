# MoonBit Agentic Platform: stateless MCP plugin (`2026-07-28`)

This directory holds client manifests and configuration templates that connect Antigravity (`agy`), Claude Code, OpenAI Codex CLI, and VS Code to the platform's thin stateless MCP server (`libs/mcp/`).

## Protocol alignment (`MCP 2026-07-28`)

- The core is stateless. No `initialize`/`initialized` handshake is required, and `Mcp-Session-Id` is retired. Every request is self-describing and can land on any server replica behind a plain round-robin load balancer. The server still accepts legacy `initialize` calls from older clients.
- The optional `server/discover` RPC returns capabilities, extensions, and protocol version.
- HTTP `POST /mcp` accepts and echoes `MCP-Protocol-Version: 2026-07-28`, `Mcp-Method`, `Mcp-Name`, and W3C `traceparent`, so gateways, WAFs, and rate limiters can route requests without parsing JSON bodies.
- `tools/list` returns tools in deterministic sorted order with `ttlMs` and `cacheScope: "global"`, so prompt caches stay warm across reconnects.
- The tasks extension (`io.modelcontextprotocol/tasks`) gives long-running validations an explicit handle (`hnd:val:...`) that `agentic_status` or `tasks/get` can poll on any replica.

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
# Stdio transport (single local agent)
node libs/mcp/bin/agentic-mcp.mjs --transport stdio --repo /path/to/repo

# Stateless HTTP transport (multi-tenant / horizontally scaled fleet)
node libs/mcp/bin/agentic-mcp.mjs --transport http --host 127.0.0.1 --port 8787 --repo /path/to/repo
```
