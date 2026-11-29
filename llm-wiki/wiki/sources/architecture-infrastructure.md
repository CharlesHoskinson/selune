---
title: Architecture and Infrastructure Reference
type: source
date: 2026-11-28
source_file: docs/ARCHITECTURE-INFRASTRUCTURE.md
source_url: local
tags: architecture, libraries, runtime, cells, queue, mcp
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md
last_updated: 2026-11-28
---

## Summary

`docs/ARCHITECTURE-INFRASTRUCTURE.md` provides the canonical map of Selune's 21 MoonBit libraries under `libs/`, host bridges, runtime primitives, speculative commit queue, worktree cell supervisor, stateless MCP server, and the 7-package `beta-app/ledgerflow` reference workload.

## Key Claims

- **21-library MoonBit core (measured)**: Includes `toolchain`, `syntax`, `identity`, `facts`, `context`, `edit`, `validate`, `queue`, `cells`, `runtime`, `policy`, `knowledge`, `mars`, `mcp`, `cli`, `export`, `sim`, and supporting storage/schema crates.
- **Deterministic structured concurrency**: `libs/runtime` provides `Cause`, `Scope`, `Deferred`, `Latch`, `MultiSemaphore`, and transactional STM primitives tested with deterministic simulation testing (1,000,000 virtual schedules matching checksum `5500458998222363781`, measured).
- **Isolated execution and landing**: Candidate edits execute inside isolated [[WorktreeCells]] (`libs/cells`) and land atomically via compare-and-swap through [[SpeculativeCommitQueue]] (`libs/queue`) backed by [[ReadSetSemanticReplay]].
- **Stateless MCP 2026-07-28 transport**: [[StatelessMcpServer]] (`libs/mcp`) serves horizontal replicas without shared in-memory session state, using SEP-2549 sorted tool catalogs and strict repo allowlists.
- **Beta validation application**: [[LedgerFlow]] (`beta-app/ledgerflow`, 7 packages) exercises the end-to-end editing, proof, and held-out acceptance pipeline.

## Key Quotes

- Selune separates compiler-resolved semantic truth (`libs/facts`, `libs/syntax`, `libs/identity`) from optional advisory knowledge (`libs/knowledge`, `llm-wiki/`) so the commit path remains small, deterministic, and auditable.

## Connections

- Central blueprint for [[SelunePlatform]], [[WorktreeCells]], [[SpeculativeCommitQueue]], [[StatelessMcpServer]], and [[LedgerFlow]].
- Cross-checked against [[contracts]], [[mars-guide]], and [[wiki-llm-workflow]].

## Contradictions

- Round-1 audit P2-02 and P2-04 noted missing manifest dependency edges and unlabeled benchmark figures in an early draft; the architecture reference was updated to derive dependency edges from manifests and label modeled versus measured figures explicitly.
