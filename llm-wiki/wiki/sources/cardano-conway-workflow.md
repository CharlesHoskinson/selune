---
title: Cardano Conway Ledger Modeling Workflow
type: source
date: 2026-11-30
source_file: docs/CARDANO-CONWAY-WORKFLOW.md
source_url: local
tags: cardano, conway, ledger, cip-1694, cip-49, quint, lean, multicore
sources: docs/CARDANO-CONWAY-WORKFLOW.md; models/quint/cardano_conway.qnt; spec/cardano_conway_proofs.lean
last_updated: 2026-11-30
---

## Summary

`docs/CARDANO-CONWAY-WORKFLOW.md` documents Selune's six-gate formal engineering workflow (`G0 Pin` through `G5 Release`) for modeling, proving, implementing, and verifying the Cardano Conway-era ledger rules (`CLG-001` to `CLG-024`) across `libs/cardano_ledger/`, `proofs/cardano/`, `models/quint/cardano_conway.qnt`, `spec/cardano_conway_proofs.lean`, and the browser lab at `site/cardano-lab/`.

## Key Claims

- **Pinned upstream oracle rules (measured)**: Pins `IntersectMBO/cardano-ledger` at commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0` under Apache-2.0 (`examples/oracles/cardano-ledger/conway/`, 23 files verified by `MANIFEST.sha256` digest `f26a3c31c41a52b132c303fa2fcac2f720ed6e67223c4f1a999610a38a7c7bd3`), covering 14 Conway rule modules and 7 Imp test modules.
- **Three-level formal assurance (model-checked / proved)**: `models/quint/cardano_conway.qnt` checks 8 governance, deposit, Ada-conservation, and Phase-2 invariants (`invAll`), paired with `proofs/cardano/conway_kernels.mbt` (`moon prove` kernels) and unbounded Lean 4 theorems in `spec/cardano_conway_proofs.lean`.
- **Deterministic multicore parity (measured)**: `libs/cardano_ledger/conway_multicore.mbt` integrates with [[SilverfireMulticore]] to produce bit-identical 4-epoch Sparse Merkle Tree `final_root` digests across worker counts `W=1..16`.
- **Explicit out-of-scope boundary (assumption / disclosed)**: `OOS-01` (Ouroboros consensus/networking), `OOS-02` (full UPLC interpreter), `OOS-03` (Byron/pre-Conway replay), and `OOS-04` (wallets/mempool) remain explicitly outside the build.

## Key Quotes

- Selune treats a ledger as a set of transition rules, and every rule makes claims that need their own evidence.

## Connections

- Primary source for [[CardanoConwayLedger]], [[SilverfireCrypto]] (CIP-49 signature builtin and canonical encodings), [[SilverfireMulticore]], and [[ThreeLevelAssurance]].
- Shares the six-gate methodology with [[ecdsa-modeling-workflow]] and [[WorkstreamStatus]].

## Contradictions

- None recorded; out-of-scope boundaries `OOS-01` to `OOS-04` are pinned at `G0` per [[NonUpgradableEvidence]].
