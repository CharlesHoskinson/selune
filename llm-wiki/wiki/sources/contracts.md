---
title: Contracts Specification
type: source
date: 2026-11-28
source_file: CONTRACTS.md
source_url: local
tags: contracts, schemas, identity, evidence, security
sources: CONTRACTS.md
last_updated: 2026-11-28
---

## Summary

`CONTRACTS.md` defines the frozen cross-module data contracts, wire schemas, and security invariants shared across Selune's MoonBit libraries, native bridges, and CLI/MCP surfaces. It establishes canonical formats for content-addressed identity (`DefId`, `BodyHash`, `ApiHash`, `ToolchainDigest`), non-upgradable verification evidence, sandboxed execution receipts, and Draft 2020-12 JSON schemas.

## Key Claims

- **Content-addressed identity**: Every definition carries a canonical `DefId`, alpha-normalized `BodyHash`, and signature-level `ApiHash`, allowing semantic change detection independent of formatting or parameter renaming.
- **Evidence immutability**: Evidence records are addressed by content digest (`moonbit-evidence.v1.schema.json`) and cannot have their subject mutated after landing; landing and supersession are distinct events.
- **Non-upgradable evidence lattice**: Machine-checked proofs, bounded model checks, passing tests, and unverified estimates occupy distinct assurance states and must never be silently promoted.
- **Draft 2020-12 wire compliance**: CLI and MCP outputs must serialize through shared schema serializers validated against the four canonical v1 schemas (`moonbit-evidence`, source shards, context packs, and manifests) plus OGS 1.1.0 (`ogs-1.1.0.schema.json`).
- **Fail-open auxiliary layers (Core Principle #5)**: Optional knowledge, graph, and wiki layers never block or gate the core commit path.

## Key Quotes

- Evidence IDs remain stable across landings because landing and supersession are recorded as separate immutable events rather than mutating prior evidence payloads.
- Core Principle #5 isolates optional advisory knowledge layers from sandbox validation, speculative commit queues, and worktree cell publication.

## Connections

- Governs [[SelunePlatform]], [[ContentAddressedIdentity]], and [[NonUpgradableEvidence]].
- Implemented across [[WorktreeCells]], [[SpeculativeCommitQueue]], and [[StatelessMcpServer]].
- Audited during round-1 remediation in [[WorkstreamStatus]] and linked to [[toolchain-lock]].

## Contradictions

- Round-1 Astra audit (P0-05, P0-07) found early CLI outputs violated evidence ID stability and Draft 2020-12 wire contracts; remediation aligned serialization with `CONTRACTS.md`.
