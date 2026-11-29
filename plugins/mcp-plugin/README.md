# MoonBit Agentic Platform — Stateless MCP Plugin (`2026-07-28`)

This directory packages client manifests and configuration templates for connecting **Antigravity (`agy`)**, **Claude Code**, **OpenAI Codex CLI**, and **VS Code** to the platform's thin stateless MCP server (`libs/mcp/`).

## Protocol Alignment (`MCP 2026-07-28`)

- **Stateless Core**: No `initialize`/`initialized` handshake is required and `Mcp-Session-Id` is retired. Every request is self-describing and can land on any server replica behind a plain round-robin load balancer. Legacy `initialize` calls remain accepted for older clients.
- **Discovery**: Optional `server/discover` RPC returns capabilities, extensions, and protocol version.
- **Header-Based Routing**: HTTP `POST /mcp` accepts and echoes `MCP-Protocol-Version: 2026-07-28`, `Mcp-Method`, `Mcp-Name`, and W3C `traceparent` so gateways, WAFs, and rate limiters can route without parsing JSON bodies.
- **Cacheable Lists**: `tools/list` returns tools in deterministic sorted order with `ttlMs` and `cacheScope: "global"` so prompt caches remain warm across reconnects.
- **Tasks Extension (`io.modelcontextprotocol/tasks`)**: Long-running validations return an explicit handle (`hnd:val:...`) pollable via `agentic_status` or `tasks/get` on any replica.

## Files

| File | Target Client |
|---|---|
| `mcp-manifest.json` | Canonical MCP 2026-07-28 stateless server manifest |
| `antigravity.mcp.json` | Antigravity CLI (`agy`) & IDE |
| `claude-code.mcp.json` | Claude Code `.mcp.json` |
| `codex.config.toml` | OpenAI Codex CLI `config.toml` snippet |
| `vscode.mcp.json` | VS Code `.vscode/mcp.json` |

## Quick Start

```bash
# Stdio transport (single local agent)
node libs/mcp/bin/agentic-mcp.mjs --transport stdio --repo /path/to/repo

# Stateless HTTP transport (multi-tenant / horizontally scaled fleet)
node libs/mcp/bin/agentic-mcp.mjs --transport http --host 127.0.0.1 --port 8787 --repo /path/to/repo
```
