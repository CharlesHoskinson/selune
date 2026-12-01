---
title: Closing the Implementation-Verification Gap and Formal Bridge
type: source
date: 2026-12-01
source_file: docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md
source_url: local
tags: formal-bridge, mars, lean4, bv-decide, llvm-ct, moon-prove, verification
sources: docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json; spec/silverfire_field_bv_proofs.lean; proofs/crypto/mont_fe9_kernels.mbt
last_updated: 2026-12-01
---

## Summary

`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` defines Selune's implementation-verification bridge (`libs/formal_bridge/`, invoked via `./bin/selune formal <probe|dogfood|verify>`), integrating six MARS 1.0 implementation-proof lanes (`lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, `saw`) and direct `proof_enabled = true` MoonBit kernel subpackages so optimized production code is machine-checked directly rather than only mirrored.

## Key Claims

- **Live L3 bridge receipt and negative controls (proved / refuted)**: `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` records `12/12` `L3` proved obligations and `6/6` adversarial negative controls refuted across Lean 4 `bv_decide` and Clang LLVM-IR relational constant-time SMT checks (Z3 `5.3.3` and cvc5 `1.4.2`).
- **Bitvector and Montgomery field proofs (proved)**: `spec/silverfire_field_bv_proofs.lean` proves `25` Lean 4 bitvector theorems with `0 sorry`, paired with `proofs/crypto/mont_fe9_kernels.mbt` discharging `30/30` `moon prove` goals.
- **Zero-drift direct proof kernels (proved)**: `libs/cardano_ledger/kernels/` compiles with `proof_enabled = true` under MoonBit `moon.work` and discharges `14/14` `moon prove` contracts directly on production kernel code, eliminating model-versus-implementation mirror drift.
- **MARS 1.0 six impl-proof lanes (measured)**: `libs/mars/` natively supports `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, and `saw` lanes with `0` diagnostics across all 4 active `.mars` ledgers.

## Key Quotes

- Negative controls and tool availability probes sit at `L2` and are non-upgradable to `L3` proof receipts.

## Connections

- Primary source for [[FormalVerificationBridge]], [[DirectProofEnabledKernels]], [[SilverfireCrypto]], [[CardanoConwayLedger]], and [[MarsObligationCompiler]].
- Closes [[SelfImprovementMemory]] entries `formal-to-impl-verification-gap` and `proof-mirror-implementation-drift`.

## Contradictions

- None recorded; external binary-level tools (`cbmc`, `binsec_rel`, `cryptoline`, `saw`) are probed honestly and never forged when absent on a host per [[NonUpgradableEvidence]].
