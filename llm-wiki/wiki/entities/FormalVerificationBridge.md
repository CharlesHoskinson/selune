---
title: Implementation-Verification Bridge and MARS Proof Lanes
type: entity
tags: formal-bridge, mars, lean4, bv-decide, llvm-ct, moon-prove, kernels
sources: docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json; spec/silverfire_field_bv_proofs.lean; proofs/crypto/mont_fe9_kernels.mbt
last_updated: 2026-12-01
---

## Overview

`libs/formal_bridge/` (CLI `./bin/selune formal <probe|dogfood|verify>`) closes the formal-to-implementation gap by linking optimized production MoonBit and C kernels directly to machine-checked bitvector, SMT constant-time, and direct `moon prove` receipts, integrated into `libs/mars/` through six native implementation-proof lanes.

## Verified Proof Artifacts and MARS Lanes

- **Live formal bridge receipt and independent release replay (proved / refuted)**: `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`sha256:aad161911114b7d67103b3d4906ff2616f5817584f5118d2ee9bc0b86af8691c`) records `12/12` `L3` proved obligations and `6/6` adversarial negative controls refuted across Z3 `5.3.3` and cvc5 `1.4.2`, reinforced in Round 2 by an independent release manifest with live proof replay, unconditional MARS `witness`/`drop` checks, explicit evidence levels, and Lean `#mars_audit_impl`.
- **Six MARS 1.0 implementation-proof lanes (measured)**: `libs/mars/` supports `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, and `saw`; all 4 active `.mars` ledgers pass `./bin/selune mars check` with `0` diagnostics.
- **Field arithmetic and Montgomery proofs (proved)**: `spec/silverfire_field_bv_proofs.lean` proves `25` Lean 4 bitvector theorems with `0 sorry`, paired with `proofs/crypto/mont_fe9_kernels.mbt` discharging `30/30` `moon prove` goals.
- **Zero-drift direct proof kernels (proved)**: `libs/cardano_ledger/kernels/` runs with `proof_enabled = true` under MoonBit `moon.work` and discharges `14/14` `moon prove` contracts directly on production kernel code (see [[DirectProofEnabledKernels]]).

## Related Pages

- Primary source: [[closing-implementation-gap]].
- Concepts and peers: [[DirectProofEnabledKernels]], [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[MarsObligationCompiler]], [[SilverfireCrypto]], [[CardanoConwayLedger]], [[CryptoAssuranceChecklist]], [[SeluneWarden]].
