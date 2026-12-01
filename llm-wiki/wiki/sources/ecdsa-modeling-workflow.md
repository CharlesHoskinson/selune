---
title: Silverfire ECDSA Modeling Workflow and Benchmark Receipts
type: source
date: 2026-11-30
source_file: docs/ECDSA-MODELING-WORKFLOW.md
source_url: local
tags: silverfire, ecdsa, secp256k1, p256, cryptography, dudect, benchmarks
sources: docs/ECDSA-MODELING-WORKFLOW.md; openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json; openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json
last_updated: 2026-11-30
---

## Summary

`docs/ECDSA-MODELING-WORKFLOW.md` defines the six-gate modeling workflow (`G0 Pin` through `G5 Release`) for Silverfire's pure-MoonBit ECDSA stack (`secp256k1` and `P-256`) across `libs/crypto_codec`, `libs/crypto_field`, `libs/crypto_curve`, `libs/crypto_ecdsa`, `libs/crypto_ffi`, and `libs/silverfire_ct`. Paired receipts in `openspec/changes/selune-ecdsa/receipts/` record the 51x to 57x single-core hillclimb and the `N=20,000` constant-time `dudect` admission verdict.

## Key Claims

- **Single-core pure-MoonBit hillclimb (measured)**: Replacing boxed-struct limb allocations with flat zero-allocation 9x29 field limbs delivered a 51x to 57x speedup: `secp256k1_verify` runs in 94.17 us native and 89.32 us `wasm-gc` (beating OpenSSL at 157.48 us by 1.67x to 1.76x), `secp256k1_sign_ct` runs in 155.80 us native (beating OpenSSL at 172.72 us even with mandatory post-sign self-verify and custody journaling), `p256_verify` runs in 160.67 us (beating libgcrypt at 387.69 us by 2.41x), and `sha256_32b` runs in 0.11 us (beating `node:crypto` by 5.7x).
- **Differential vector and interop coverage (tested)**: Exact pass on `1,938/1,938` pinned Wycheproof ECDSA test vectors (`secp256k1` and `P-256`) and 100% 8-engine Matt Corallo signature interoperability.
- **Constant-time release receipt (measured)**: Official `N=20,000` post-hillclimb `dudect` receipt (`ecdsa-native-ct-receipt.json`) records `verdict: Admitted`, `max |t|=3.525 < 4.5` (`crypto_field.FpSecp256k1::inv_ct`), `0 udiv/sdiv` instructions across 56 audited native symbols, and leaky positive control detected at `|t|=2223.464` (ceil `2223.465`).
- **Explicit proof-to-implementation boundary (assumption / open)**: Reference kernels are machine-checked while optimized flat-limb production code currently relies on differential testing and CT receipts until `moonc prove #1384` and planned `libs/formal_bridge/` close the equivalence gap.

## Key Quotes

- Silverfire native `secp256k1_sign_ct` and `p256_sign_ct` measure full custody-confined signing including RFC 6979 constant-time signing, mandatory stored-Q post-sign self-verify, and durable custody journal recording.

## Connections

- Primary source for [[SilverfireCrypto]], [[WorkstreamStatus]], and [[SelfImprovementMemory]] (`native-boxed-struct-alloc-storm` and `formal-to-impl-verification-gap`).
- Shares the six-gate modeling template with [[cardano-conway-workflow]] and [[silverfire-category-diagrams]].

## Contradictions

- None recorded; hardware-level PSTATE.DIT=0 observations and missing dynamic `ctgrind` remain explicitly disclosed in `ecdsa-native-ct-receipt.json` per [[NonUpgradableEvidence]].
