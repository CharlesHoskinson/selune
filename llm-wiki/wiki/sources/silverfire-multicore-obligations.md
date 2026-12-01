---
title: Selune Safe Multicore MARS Obligations and Multi-Language FFI Spec
type: source
date: 2026-12-01
source_file: openspec/changes/selune-v030/verification/multicore/obligations.mars
source_url: local
tags: multicore, silverfire, mars, isolation, posix-spawn, madv-dontfork, ffi, quint
sources: openspec/changes/selune-v030/verification/multicore/obligations.mars; models/quint/silverfire_multicore.qnt
last_updated: 2026-12-01
---

## Summary

`openspec/changes/selune-v030/verification/multicore/obligations.mars` binds 29 MARS 1.0 obligations (`0` diagnostics, `0` stale sources, measured via `./bin/selune mars check`) governing Selune's safe multicore execution runtime (`libs/silverfire_mt/`, `libs/silverfire_mt_web/`), verified multi-language FFI (`ffi/c/`, `bindings/{cpp,ts,rust,haskell}/`), execution dispatch (`libs/crypto_execution/mt_dispatch.mbt`), Cardano Conway parallel verification (`libs/cardano_ledger/conway_multicore.mbt`), and native secret-arena protection (`libs/crypto_ffi/`).

## Key Claims

- **Unanimous 3-0 isolation decision (decided / measured)**: Persistent `posix_spawn` + `exec` verify-only worker processes (`selune-mcw`) enforce an `nm` zero-secret symbol gate, explicitly rejecting raw `fork()` and C pthreads over MoonBit's non-atomic reference-counted heap.
- **Measured multicore and dual-host throughput (measured)**: On `muninn` (ARMv9), `libs/silverfire_mt/` reaches `93.2k/s` `secp256k1`, `58.5k/s` `P-256`, and `3,572 tx/s` on Conway 4k-tx batches, while `libs/silverfire_mt_web/` reaches `99.4k/s` `secp256k1` in zero-`SharedArrayBuffer` `wasm-gc` workers; dual-host benchmarking on `huginn` (Intel `x86_64`) measures `74.3 us` single-core (`2.13x` faster than OpenSSL).
- **Verified multi-language FFI surface (tested)**: `ffi/c/` exports `18/18` `sf_*` C ABI symbols verified under ASan, UBSan, and TSan, powering language bindings under `bindings/{cpp,ts,rust,haskell}/` alongside `libs/crypto_ffi/` guarded page-aligned `mmap` arenas (`PROT_NONE` + `MADV_DONTFORK` + `MADV_DONTDUMP`, live `fork()` `SIGSEGV` canary).
- **Formal model and mutant coverage (model-checked)**: `models/quint/silverfire_multicore.qnt` discharges `6/6` safety invariants and kills `6/6` negative mutants, bound into the 29-row MARS ledger.

## Key Quotes

- Dedicated verify-only native worker executable (`selune-mcw`) runs with an isolated MoonBit heap and zero custody or secret-key symbols.

## Connections

- Primary source for [[SilverfireMulticore]], [[ProcessIsolatedMulticore]], [[CardanoConwayLedger]], and [[SelfImprovementMemory]] (`moonbit-nonatomic-rc-multicore`).
- Integrates with [[MarsObligationCompiler]], [[FormalVerificationBridge]], and [[WorkstreamStatus]].

## Contradictions

- None recorded; worker parallelism is strictly bounded to verify-only and deterministic merge workloads while custody signing stays single-process in the guarded secret arena.
