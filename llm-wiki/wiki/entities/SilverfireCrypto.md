---
title: Silverfire Cryptographic Library and Category Diagrams
type: entity
tags: silverfire, cryptography, ecdsa, secp256k1, p256, dudect, category-theory, svg, formal-bridge
sources: docs/ECDSA-MODELING-WORKFLOW.md; openspec/changes/selune-ecdsa/category-diagrams-spec.md; openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json; openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json; docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md
last_updated: 2026-12-01
---

## Overview

Silverfire is Selune's pure-MoonBit cryptographic building library spanning `libs/crypto_codec`, `libs/crypto_field`, `libs/crypto_curve`, `libs/crypto_ecdsa`, `libs/crypto_ffi`, `libs/silverfire_ct`, and `libs/silverfire_cat`. It combines opaque zero-allocation flat-limb field arithmetic, custody-confined signing, constant-time release receipts, machine-checked implementation proofs, verified multi-language FFI, and a category-theoretic diagram engine with universal 1:1 HTML/SVG rendering.

## Single-Core and Dual-Host Benchmarks

- **51x to 57x pure-MoonBit hillclimb (measured)**: Eliminating boxed-struct limb allocations (`~1.36M` `mi_malloc` calls per verify) in favor of opaque 9x29 zero-allocation field limbs (`Fe9`, zero performance regression after pre-audit P0 encapsulation) moved pure-MoonBit performance ahead of established C libraries:
  - `secp256k1_verify` on `muninn` (ARMv9): `94.17 us` native and `89.32 us` `wasm-gc`, beating OpenSSL (`157.48 us`) by `1.67x` to `1.76x` (measured).
  - `secp256k1_verify` on `huginn` (Intel `x86_64`): `74.3 us` single-core, beating OpenSSL by `2.13x` (measured).
  - `secp256k1_sign_ct`: `155.80 us` native including mandatory post-sign self-verify and custody journaling, beating OpenSSL (`172.72 us`) without self-verify (measured).
  - `p256_verify`: `160.67 us` native, beating libgcrypt (`387.69 us`) by `2.41x` (measured).
  - `sha256_32b`: `0.11 us` native, beating `node:crypto` by `5.7x` (measured).
- **Differential correctness (tested)**: Passes `1,938/1,938` pinned Wycheproof ECDSA test vectors (`secp256k1` and `P-256`) and 100% 8-engine Matt Corallo signature interoperability (see [[ecdsa-modeling-workflow]]).
- **Constant-time and formal-bridge evidence (measured / proved)**: Post-arbitration native `dudect` receipts (`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` `sha256:a3858b086e339bbbcbba4a704b26d6ed799b419440434ddf94dd919891623562` and saturated `ecdsa-native-ct-saturated-receipt.json` `sha256:f7ee3fe70bb7962a7a057d58c0315f46579bae4b59489e8eb07aad97ad131025`) record `verdict: Admitted` (`max |t|=3.253 < 4.5` idle, `max |t|=1.851 < 4.5` saturated, `0` flagged instructions, leaky positive control `|t|=2182.669`), guarded by cross-repo CT receipt symbol/registry sync (`SIM-9`) and Step-6 `FixThenGateRecheck` closures: sealed `DurableJournalSink` (`F-01`), sealed `GuardedSecretVault` with private fields and `open_native_strict()` (`F-02`) plus C11 RFC 6979 custody, `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` (`sha256:af960ff4b2a9acb648147d813b4debb303bc77b3620434387cb744db52e5dac8`, `14/14` positive proved + `6/6` negative controls refuted), `libs/formal_bridge/fixtures/release-manifest.json` (`sha256:8d6579cf8cbf10311d759de81a2fee0d665d90e268891baf6de4fa4f19cf82c1`), `spec/silverfire_field_bv_proofs.lean` (`25` Lean 4 theorems, `0 sorry`), and `proofs/crypto/mont_fe9_kernels.mbt` (`30/30` `moon prove`, see [[FormalVerificationBridge]]).

## Pre-Audit 36-Gate Assurance and Category Diagrams

- **Pre-audit CAG gate (measured)**: Applying `CAG-01` to `CAG-36` ahead of external 3-family audit caught 3 genuine P0 defects (`fe9` unsafe raw array boundary -> opaque `Fe9` with `0` perf regression, `inv_mod_odd_u256_public(0)` infinite loop, and `sign.mbt` epoch/journal fail-open; see [[CryptoAssuranceChecklist]]).
- **Category theory, Classic Algebraist standard, and 2x visual SVG verification (`libs/silverfire_cat/`, `site/silverfire-cat/`)**: Encodes substructural monoidal pipelines, state rails, projective refinement squares, non-commuting witnesses (`F_79 -> F_67`), canonical $C_2$ low-S quotients, bilinear pairings, and monotone assurance functors (`A1` to `A5`) in `silverfire.cat.v1` JSON, verified by `site/verify_mbt/` G1 to G6 Playwright visual geometry gates, `bounded-audit` episode `sf-cat-audit-01`, and 2x rendered Chromium visual inspection. Under the **Owner Permanent Design Ruling (Classic Algebraist `tikz-cd` / Mac Lane Diagram Standard)**, every `libs/silverfire_cat` diagram uses mathematical serif typography (`STIX Two Text`/`Cambria Math`/`Latin Modern Math`/Georgia), true Unicode math notation (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`), genuine SVG `↠`/`↪`/`⇒` arrowheads (zero bracketed ASCII tags `[»]`/`[↪]`/`[≅]`), open-canvas algebraic objects on commutative and functor diagrams (no heavy dark-blue UI boxes around algebraic objects), crisp Frobenius/comonoid spider dots placed strictly on the public wire they copy, and a standalone 2x Retina PNG download gallery (`site/silverfire-cat/gallery.html`; see [[silverfire-category-diagrams]] and [[DirectProofEnabledKernels]]).

## Related Pages

- Parallel execution and multi-language FFI: [[SilverfireMulticore]], [[ProcessIsolatedMulticore]].
- Formal bridge and checklist: [[FormalVerificationBridge]], [[CryptoAssuranceChecklist]], [[SeluneWarden]].
- Downstream consumer: [[CardanoConwayLedger]].
- Assurance and governance: [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[SkillsAndAuditGovernance]], [[SelunePlatform]].
