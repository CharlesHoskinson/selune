---
title: Process-Isolated Multicore over Non-Atomic RC Heaps
type: concept
tags: multicore, isolation, rc-heap, posix-spawn, madv-dontfork, determinism
sources: openspec/changes/selune-v030/verification/multicore/obligations.mars; models/quint/silverfire_multicore.qnt
last_updated: 2026-12-01
---

## Definition

Process-Isolated Multicore is Selune's concurrency discipline for MoonBit 1.0 RC1: parallel native execution runs inside persistent `posix_spawn` + `exec` verify-only helper processes (`selune-mcw`, verified across 29 MARS rows and `ffi/c/` `18/18` `sf_*` symbols) rather than sharing MoonBit's non-atomic reference-counted heap across C pthreads or raw `fork()` children.

## Why It Matters

- **Non-atomic RC heap hazard**: MoonBit native RC operations are single-threaded; mutating shared MoonBit objects across C pthreads causes data races, use-after-free, or leaked reference counts.
- **Secret-memory isolation**: Raw `fork()` duplicates parent address space unless every secret page is excluded. Pairing `posix_spawn` + `exec` (`selune-mcw` verified by an `nm` zero-secret symbol gate) with `libs/crypto_ffi/` page-aligned `mmap` arenas (`PROT_NONE` guard pages, `MADV_DONTFORK`, `MADV_DONTDUMP`, live `fork()` `SIGSEGV` canary) prevents worker processes from ever mapping custody secrets (tested).
- **Browser and Node parity**: On JS and Wasm targets (`libs/silverfire_mt_web/`), structured message framing and deterministic result merging avoid `SharedArrayBuffer` entirely while preserving bit-identical output across worker counts `W=1..16` (measured).

## Related Pages

- Implementation and obligations: [[SilverfireMulticore]], [[silverfire-multicore-obligations]].
- Ledger verification consumer: [[CardanoConwayLedger]].
- Recorded root cause: [[SelfImprovementMemory]] (`moonbit-nonatomic-rc-multicore`).
