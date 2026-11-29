---
title: Stateless MCP Server
type: entity
tags: mcp, server, sep-2549, security, wiki, tools
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md; CONTRACTS.md; docs/WIKI-LLM-WORKFLOW.md
last_updated: 2026-11-28
---

## Overview

Selune's Stateless MCP Server (`libs/mcp`, runtime entrypoint `libs/mcp/bin/agentic-mcp.mjs` paired with pure MoonBit protocol definitions in `libs/mcp/mcp.mbt`) implements the MCP `2026-07-28` specification with zero shared in-memory session state across horizontal replicas.

## Protocol and Security Properties

- **Horizontal statelessness (measured)**: Verified across two live replicas handling concurrent repository lookup and polling without sticky session state.
- **SEP-2549 deterministic catalog**: Every exposed tool in `TOOLS` is sorted lexicographically by name so prompt prefixes remain cache-stable across agent turns and restarts.
- **Strict transport hardening**: Following Round-1 remediation (P0-13, P1-09), HTTP handlers validate `Origin`, authenticate callers, enforce per-repository allowlists, bound request sizes, reject missing required headers, and isolate writable scratch directories.
- **Budgeted, redacted context**: Integrates `libs/context` disclosure filtering and hard token budgets so expanded dependencies never leak redacted or held-out content (P0-14, P1-10).

## Read-Only Wiki Tool Surface

Exposes three strictly read-only, allowlist-confined `llm-wiki` tools that fail open when `llm-wiki/` is absent (see [[wiki-llm-workflow]]):

- `agentic_wiki_index`: Returns the parsed `llm-wiki/wiki/index.md` catalog, page counts, and SIM summary.
- `agentic_wiki_lint`: Invokes `python3 llm-wiki/tools/lint.py --json` read-only inside the allowlisted repository root.
- `agentic_wiki_query`: Runs deterministic index-first snippet search across `llm-wiki/wiki/` and `llm-wiki/SIM.md` with wikilink citations and strict path confinement rejecting `..` traversal.

## Related Pages

- Platform and wiki docs: [[SelunePlatform]], [[architecture-infrastructure]], [[wiki-llm-workflow]], [[CompiledWikiVsRag]].
- Security contracts: [[contracts]], [[WikiLlmBestPractices]].
