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

- **Live formal bridge receipt and independent release replay (proved / refuted)**: `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`sha256:af960ff4b2a9acb648147d813b4debb303bc77b3620434387cb744db52e5dac8`) records `14/14` positive proved obligations (`4` Lean `L3` + `10` LLVM-CT `L2`) and `6/6` adversarial negative controls refuted (`all_gates_passed: true`), pinned by `libs/formal_bridge/fixtures/release-manifest.json` (`sha256:8d6579cf8cbf10311d759de81a2fee0d665d90e268891baf6de4fa4f19cf82c1`) with Step-6 `FixThenGateRecheck` closures enforcing per-obligation `expected_target_sha256` and `expected_theorem_type`, mandatory `--manifest` replay (`F-03`), exact-type `#mars_audit_impl` on receipt-backed `L3` Lean targets (`F-04`), unconditional MARS `witness`/`drop` checks, and explicit evidence levels.
- **Six MARS 1.0 implementation-proof lanes (measured)**: `libs/mars/` supports `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, and `saw`; all 4 active `.mars` ledgers pass `./bin/selune mars check` with `0` diagnostics.
- **Field arithmetic and Montgomery proofs (proved)**: `spec/silverfire_field_bv_proofs.lean` proves `25` Lean 4 bitvector theorems with `0 sorry`, paired with `proofs/crypto/mont_fe9_kernels.mbt` discharging `30/30` `moon prove` goals.
- **Zero-drift direct proof kernels (proved)**: `libs/cardano_ledger/kernels/` runs with `proof_enabled = true` under MoonBit `moon.work` and discharges `14/14` `moon prove` contracts directly on production kernel code (see [[DirectProofEnabledKernels]]).

## Related Pages

- Primary source: [[closing-implementation-gap]].
- Concepts and peers: [[DirectProofEnabledKernels]], [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[MarsObligationCompiler]], [[SilverfireCrypto]], [[CardanoConwayLedger]], [[CryptoAssuranceChecklist]], [[SeluneWarden]].
