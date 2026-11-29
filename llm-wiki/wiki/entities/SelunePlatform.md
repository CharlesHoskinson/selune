---
title: Selune Platform
type: entity
tags: selune, platform, moonbit, architecture, overview
sources: CONTRACTS.md; docs/ARCHITECTURE-INFRASTRUCTURE.md; toolchain.lock; docs/DEVEX-ONBOARDING.md; THIRD_PARTY_NOTICES.md
last_updated: 2026-11-29
---

## Overview

Selune is an agentic software engineering platform built on MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`). It combines compiler-resolved semantic code facts, content-addressed identity, isolated execution cells, speculative commit landing, formal obligation compilation, stateless MCP tooling, and an optional compiled `llm-wiki` knowledge base.

## Core Architecture

- **21 MoonBit libraries (measured)**: Organized under `libs/`, spanning `toolchain`, `syntax`, `identity`, `facts`, `context`, `edit`, `validate`, `queue`, `cells`, `runtime`, `policy`, `knowledge`, `mars`, `mcp`, `cli`, `export`, and `sim` (see [[architecture-infrastructure]]).
- **Pinned reproducible stack (measured)**: `toolchain.lock` binds MoonBit 1.0 RC1, `moonbitlang/x@0.5.9`, Quint `0.35.0`, Lean `4.35.0`, Veil `2.0`, Z3 `5.3.3`, cvc5 `1.4.2`, Node `26.13.1`, Python `3.14.8`, and three vendor repositories under `ToolchainDigest` `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (see [[toolchain-lock]] and [[toolchain-facts]]).
- **Tiered onboarding**: Tier 0 (Python + browser), Tier 1 (MoonBit + Node), and Tier 2 (Quint, Lean, Veil, Z3, cvc5), verified by `scripts/doctor.sh` (see [[devex-onboarding]]).
- **Apache-2.0 release posture (measured)**: Root `LICENSE` matches canonical Apache-2.0 (`11,358` bytes) with documented third-party notices in [[third-party-notices]].

## Key Subsystems

- Formal assurance via [[MarsObligationCompiler]] and [[ThreeLevelAssurance]].
- Isolated execution and atomic landing via [[WorktreeCells]], [[SpeculativeCommitQueue]], and [[ReadSetSemanticReplay]].
- Agent integration via [[StatelessMcpServer]], [[CompiledWikiVsRag]], and [[SelfImprovementMemory]].
- End-to-end showcases in [[LedgerFlow]] and [[SeluneCraft]].

## Contracts and Principles

- All wire formats follow [[contracts]] (`moonbit-evidence.v1.schema.json`, OGS 1.1.0, Draft 2020-12 JSON Schema).
- Core Principle #5 guarantees that advisory knowledge layers (`llm-wiki/`, `libs/knowledge`) fail open and never gate the core commit path (see [[wiki-llm-workflow]]).
- UI surfaces follow [[design-system]] (162/162 WCAG AA/AAA passing pairs, measured).
