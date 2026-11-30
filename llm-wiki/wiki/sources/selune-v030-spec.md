---
title: Selune v0.3.0 Specification and 15-Cell Plan
type: source
date: 2026-11-30
source_file: openspec/changes/selune-v030/proposal.md
source_url: local
tags: selune-v030, crypto, dreamscape, x509, protocol-vocabulary, mars, cells
sources: openspec/changes/selune-v030/proposal.md; openspec/changes/selune-v030/PLAN-15-CELLS.md
last_updated: 2026-11-30
---

## Summary

`openspec/changes/selune-v030/proposal.md` and `openspec/changes/selune-v030/PLAN-15-CELLS.md` specify Selune v0.3.0 across three coupled domains: a shared cryptographic foundation and ordered execution stack, a multi-tenant X.509 certificate authority and isolated runtime for Dreamscape, and a checked algebraic protocol vocabulary in MoonBit. All 15 disjoint implementation cells share this wiki, `llm-wiki/SIM.md`, and the unified Dreamscape knowledge graph (`ws-selune-v030`, 11 classes, 14 relations, 292 nodes, 612 edges, 0 isolated, measured on RAM tmpfs projection).

## Key Claims

- **OpenSpec scope**: Six capability specs preserve 79 requirements and 86 scenarios (29 `SCR` cryptographic/execution clauses, 31 `DMT` Dreamscape X.509/tenant clauses, 10 `ALG` protocol vocabulary clauses, 4 `seal`/`sign` profile clauses, and 5 bounded `pilot` fixture clauses; measured from OpenSpec 2.2.0 validation).
- **MARS 1.0 obligations**: `openspec/changes/selune-v030/obligations.mars` binds all 79 source statements into 146 rows with 62 open model obligations and 79 open implementation obligations (`0` diagnostics, `0` stale sources, measured via `./bin/selune mars check --fresh`). Both bounded Quint fixtures (`BoundedLedger`, `BoundedSigning`) and all 4 negative controls pass (modeled/bounded).
- **Authority separation**: Dreamscape X.509 leaves authorize tenant effects and publication through an isolated daemon, while cryptographic providers independently enforce key-use policy, physical nonce identity, and durable request recovery.
- **Algebraic protocol vocabulary (`ALG-001` to `ALG-010`)**: Checked `Seq` and `Tensor` composition, explicit copy/discard/one-use policies, resolved-effect parallel admission, bounded role projection, revision-bound EARS/Quint projections, operational interpretations, current-view admission, rooted trace conformance, claim-scoped observations, and contextual replacement draw on `categorical-crypto`, Midnight ContractDSL/Passport, and Linear Leios.
- **15-cell disjoint delivery & Sol audits**: Execution is partitioned across 15 non-overlapping cell write sets (`cell-01` through `cell-15`) coordinated through frozen Phase-0 interfaces, `tokenoptimizer` discipline, Dreamscape staged/checkpointed plan storage, and independent Codex Sol (`GPT-6.2-Sol high`) wave and release audits.

## Key Quotes

- Keep model and implementation claims in distinct MARS rows and bind native artifact, compiler, tool, and fixture evidence to the exact release candidate.
- The finite ledger and signing results cover their respective fixtures; production transport, native secret handling, crash durability, and cross-UID effects require production-path evidence.

## Connections

- Extends [[SelunePlatform]], [[MarsObligationCompiler]], [[WorktreeCells]], and [[ThreeLevelAssurance]].
- Enforces [[NonUpgradableEvidence]] and [[ContentAddressedIdentity]] across all 79 v0.3.0 requirements.
- Tracked in [[WorkstreamStatus]], [[overview]], and `llm-wiki/SIM.md`.

## Contradictions

- None recorded; all 62 model and 79 implementation MARS obligations remain explicitly `open` until production-path implementation evidence and formal proofs land.
