---
title: Silverfire Safe Multicore Runtime and Multi-Language FFI
type: entity
tags: multicore, silverfire, posix-spawn, madv-dontfork, mmap, ffi, bindings, workers, quint, mars
sources: openspec/changes/selune-v030/verification/multicore/obligations.mars; models/quint/silverfire_multicore.qnt
last_updated: 2026-12-01
---

## Overview

Silverfire Safe Multicore (`libs/silverfire_mt/`, `libs/silverfire_mt_web/`, `libs/crypto_execution/mt_dispatch.mbt`, `libs/cardano_ledger/conway_multicore.mbt`, `libs/crypto_ffi/`, `ffi/c/`, and `bindings/{cpp,ts,rust,haskell}/`) delivers deterministic parallel verification, batch execution, and verified multi-language FFI without risking MoonBit's non-atomic reference-counted heap or leaking native secret key material into worker processes.

## Unanimous 3-0 Isolation Architecture and Verified Multi-Language FFI

- **Persistent `posix_spawn` + `exec` verify-only helper (`selune-mcw`)**: Native parallel batches dispatch over pipes to persistent isolated-heap `selune-mcw` executables (`libs/silverfire_mt/cmd/selune_mcw/`, `moon.pkg` `sha256:873f70406c899b7a525d1493c08b0446d9bec9c8b5d02c5a12b581ac12d2fa62`) gated by an `nm` zero-secret symbol check, dynamic worker binary SHA-256 pinning (`R2-01`), replacement-generation startup quiescence, and a build-digest handshake, explicitly rejecting raw `fork()` and C pthreads over MoonBit's non-atomic RC heap (see [[ProcessIsolatedMulticore]]).
- **Guarded native secret arena (`libs/crypto_ffi/`)**: Secret custody buffers live in a strict guarded page-aligned `mmap` arena vault bracketed by `PROT_NONE` guard pages with `MADV_DONTFORK`, `MADV_DONTDUMP`, mandatory durable custody sink, and C11 RFC 6979 signing, verified by a live `fork()` child `SIGSEGV` canary and guard-page `SIGSEGV` tests (tested).
- **Verified C ABI and 4 language bindings (tested)**: `ffi/c/` exports `18/18` `sf_*` C ABI symbols verified under ASan, UBSan, and TSan, powering ergonomic bindings in `bindings/cpp/`, `bindings/ts/`, `bindings/rust/`, and `bindings/haskell/`.
- **Zero `SharedArrayBuffer` Web and Node workers (`libs/silverfire_mt_web/`)**: Browser and Node worker pools communicate solely through structured message framing (`framing.mbt`) and deterministic ordered merging (`merge.mbt`), avoiding `SharedArrayBuffer` and COOP/COEP side-channel surfaces (tested).

## Dual-Host Throughput, Formal Verification, and Ledger Parity

- **Measured multicore throughput (`muninn` ARMv9, measured)**: `libs/silverfire_mt/` reaches `93.2k/s` `secp256k1`, `58.5k/s` `P-256`, and `3,572 tx/s` on Conway 4k-tx ledger batches; `libs/silverfire_mt_web/` reaches `99.4k/s` `secp256k1` in zero-`SharedArrayBuffer` `wasm-gc` workers.
- **Dual-host parity (`huginn` Intel `x86_64`, measured)**: Single-core `secp256k1_verify` measures `74.3 us` on `huginn`, `2.13x` faster than OpenSSL.
- **Quint model and MARS 1.0 obligations (model-checked / measured)**: `models/quint/silverfire_multicore.qnt` verifies `6/6` safety invariants and kills `6/6` negative mutants; `openspec/changes/selune-v030/verification/multicore/obligations.mars` passes `./bin/selune mars check` with `29` rows, `0` diagnostics, and `0` stale sources (see [[silverfire-multicore-obligations]]).
- **Deterministic ledger roots (measured)**: `libs/cardano_ledger/conway_multicore.mbt` and `libs/crypto_execution/mt_dispatch.mbt` preserve bit-identical 4-epoch Sparse Merkle Tree `final_root` digests across `W=1..16` workers.

## Related Pages

- Architecture rationale: [[ProcessIsolatedMulticore]], [[SelfImprovementMemory]] (`moonbit-nonatomic-rc-multicore`).
- Consumers and sibling systems: [[SilverfireCrypto]], [[CardanoConwayLedger]], [[FormalVerificationBridge]], [[CryptoAssuranceChecklist]], [[MarsObligationCompiler]], [[SelunePlatform]].
