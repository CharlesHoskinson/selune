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
- **MARS 1.0 obligations**: `openspec/changes/selune-v030/obligations.mars` binds all 79 source statements into 150 rows (including 3 Quint models, 3 historical evidence records, and 3 clean-tree measured receipts) with 62 open model obligations and 79 open implementation obligations (`0` diagnostics, `0` stale sources, measured via `./bin/selune mars check --fresh`). All 3 Quint models (`BoundedLedger`, `BoundedSigning`, `DreamscapeMultitenant`) and all 9 negative controls pass (modeled/bounded).
- **Authority separation**: Dreamscape X.509 leaves authorize tenant effects and publication through an isolated daemon, while cryptographic providers independently enforce key-use policy, physical nonce identity, and durable request recovery.
- **Algebraic protocol vocabulary (`ALG-001` to `ALG-010`)**: Checked `Seq` and `Tensor` composition, explicit copy/discard/one-use policies, resolved-effect parallel admission, bounded role projection, revision-bound EARS/Quint projections, operational interpretations, current-view admission, rooted trace conformance, claim-scoped observations, and contextual replacement draw on `categorical-crypto`, Midnight ContractDSL/Passport, and Linear Leios.
- **15-cell disjoint delivery & multi-round two-family review gates**: All 15 non-overlapping cells (`cell-01` through `cell-15`), `libs/ramdisk/v030_integration/` (`Tasks 6.1-6.2`), and Wave R4 remediation of all Round-3 findings from **Codex Sol (`GPT-6.2-Sol high`)** (`SOL-V030-01`..`03`) and **Claude Fable 5.2 (`claude-fable-5-2` high)** (`RB-01`, `RB-02`, `RB-09`, `RB-17`, `RB-22`, `RB-30`, `N-1`) landed cleanly on `master` (`d05d599`, tree `2f334ea4`) with clean-tree measured receipts (`v030-multitarget-tests`, `v030-moon-prove`, `v030-quint-mars-exercise`), 4 positive-leaf JSON `ProofReceipt` + independently derived exact-leaf `ProofGatePolicy` pairs verified via `./bin/selune mars verify-proof-receipt` (`33/33` default + `63/63` machine-int on `libs/ramdisk/proofs`, `15/15` on `proofs/crypto`, rejecting `cut33`, `extra`, and cross-prelude), Dreamscape KG `ws-selune-v030` Gen 6, and RAM-staged plan checkpoint `ckpt-000006`. Per owner ruling (2026-11-30), the `v0.3.0` tag is held until Dogfood #1 (ECDSA `secp256k1` + `P-256` with C example oracles and Opus-authored demo pages) and Dogfood #2 (Conway-era Cardano ledger with Haskell example oracles and Opus-authored demo pages) complete inside this repository.

## Key Quotes

- Keep model and implementation claims in distinct MARS rows and bind native artifact, compiler, tool, and fixture evidence to the exact release candidate.
- The finite ledger and signing results cover their respective fixtures; production transport, native secret handling, crash durability, and cross-UID effects require production-path evidence.

## Connections

- Extends [[SelunePlatform]], [[MarsObligationCompiler]], [[WorktreeCells]], and [[ThreeLevelAssurance]].
- Enforces [[NonUpgradableEvidence]] and [[ContentAddressedIdentity]] across all 79 v0.3.0 requirements.
- Tracked in [[WorkstreamStatus]], [[overview]], and `llm-wiki/SIM.md`.

## Contradictions

- None recorded; all 62 model and 79 implementation MARS obligations remain explicitly `open` until production-path implementation evidence and formal proofs land.
