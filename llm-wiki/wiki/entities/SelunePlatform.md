---
title: Selune Platform
type: entity
tags: selune, platform, moonbit, architecture, overview
sources: CONTRACTS.md; docs/ARCHITECTURE-INFRASTRUCTURE.md; toolchain.lock; docs/DEVEX-ONBOARDING.md; THIRD_PARTY_NOTICES.md; docs/ECDSA-MODELING-WORKFLOW.md; docs/CARDANO-CONWAY-WORKFLOW.md; openspec/changes/selune-v030/verification/multicore/obligations.mars; docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md; skills/halmos/SKILL.md; skills/warden/SKILL.md; docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md; docs/CARDANO-LEDGER-V040-REQUIREMENTS.md
last_updated: 2026-12-01
---

## Overview

Selune is an agentic software engineering platform built on MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`). It combines compiler-resolved semantic code intelligence, content-addressed identity, isolated execution cells, speculative commit landing, formal obligation compilation, stateless MCP tooling, the [[SilverfireCrypto]] cryptographic and category-diagram stack, [[SilverfireMulticore]] process-isolated parallelism and multi-language FFI, [[FormalVerificationBridge]], [[CryptoAssuranceChecklist]], [[SeluneWarden]], the [[CardanoConwayLedger]] verification showcase, [[SkillsAndAuditGovernance]], and an optional compiled `llm-wiki` knowledge base.

## Core Architecture

- **44 MoonBit libraries (measured)**: Organized under `libs/` (`44` live `libs/*/moon.mod` packages, expanded from the 21 baseline libraries in [[architecture-infrastructure]] to include Silverfire cryptography, category diagrams, safe multicore, `formal_bridge`, `warden`, Cardano Conway ledger, Dreamscape X.509 multi-tenant runtime, and protocol vocabulary).
- **Pinned reproducible stack (measured)**: `toolchain.lock` binds MoonBit 1.0 RC1, `moonbitlang/x@0.5.9`, Quint `0.35.0`, Lean `4.35.0`, Veil `2.0`, Z3 `5.3.3`, cvc5 `1.4.2`, Node `26.13.1`, and three vendor repositories under `ToolchainDigest` `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (see [[toolchain-lock]] and [[toolchain-facts]]).
- **Tiered onboarding**: Tier 0 (core scripts and browser), Tier 1 (MoonBit + Node), and Tier 2 (Quint, Lean, Veil, Z3, cvc5), verified by `scripts/doctor.sh` with zero Python in Selune packages (see [[devex-onboarding]]).
- **Apache-2.0 release posture (measured)**: Root `LICENSE` matches canonical Apache-2.0 (`11,358` bytes) with documented third-party notices and pinned Apache-2.0 Wycheproof and Cardano Conway oracles in [[third-party-notices]].

## Key Subsystems

- Cryptography, category diagrams, multi-language FFI, and multicore via [[SilverfireCrypto]], [[SilverfireMulticore]], and [[ProcessIsolatedMulticore]].
- Formal assurance, implementation proofs, and continuous session governance via [[MarsObligationCompiler]], [[FormalVerificationBridge]], [[DirectProofEnabledKernels]], [[CryptoAssuranceChecklist]], [[SeluneWarden]], [[ThreeLevelAssurance]], [[SkillsAndAuditGovernance]], and [[BoundedAuditAndHalmosCraft]].
- Isolated execution and atomic landing via [[WorktreeCells]], [[SpeculativeCommitQueue]], and [[ReadSetSemanticReplay]].
- Agent integration via [[StatelessMcpServer]], [[CompiledWikiVsRag]], and [[SelfImprovementMemory]].
- End-to-end showcases in [[CardanoConwayLedger]], [[LedgerFlow]], and [[SeluneCraft]].

## Contracts and Principles

- All wire formats follow [[contracts]] (`moonbit-evidence.v1.schema.json`, OGS 1.1.0, Draft 2020-12 JSON Schema).
- Core Principle #5 guarantees that advisory knowledge layers (`llm-wiki/`, `libs/knowledge`) fail open and never gate the core commit path (see [[wiki-llm-workflow]]).
- UI surfaces follow [[design-system]] (162/162 WCAG AA/AAA passing pairs, measured).
