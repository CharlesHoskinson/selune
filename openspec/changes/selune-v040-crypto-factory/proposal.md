# Crypto factory and assurance for Selûne v0.4.0

## Why

A qualified ECDSA release supplies reusable checks for native custody, constant-time code and cross-target conformance. Ed25519, BLS12-381, ML-DSA and ML-KEM need different arithmetic, wire profiles and failure cases. Each enabled profile needs its own requirements and evidence on the shipped artifact.

The current ECDSA benchmark uses different blinding postures in the native and reference runs. Record both postures and the measured boundary. An OpenSSL comparison also needs the loaded library and observed dispatch of the compared process.

## What changes

- Preserve the nine reserved SCR statements and their priorities covering native secret storage, fixed limb layout, SIMD parity, machine arithmetic and parser conditions, pinned Lean refinement, bounded proof verification, threshold nonce use and authenticated suite negotiation.
- Implement the REC-P1-04 eight-stage primitive factory and qualify an Ed25519 pilot and the BLS12-381 profiles needed by Cardano. Define ML-DSA and ML-KEM family packs with explicit activation gates.
- Implement REC-P1-03 with two comparable ECDSA benchmark modes and artifact-bound reference dispatch. Qualify the blinded native profile before publishing hardened comparisons.
- Track supplementary point-loop safety, functional equivalence, compiler preservation and linear-Wasm evidence for v0.4.0 and later.
- Carry forward the queue, journal, LedgerFlow, live fleet and sandbox/client gaps with their measured scope and pending decisions.

## Scope and dependencies

v0.3.2 supplies the manifest-driven Warden checks, receipt and documentation gates, and the unified native constant-time gate. That change owns closure criteria for JasminSf002 and JasminSf018. This change owns reusable primitive evidence and profile interfaces. The [Cardano change](../selune-cardano-ledger-v040/proposal.md) owns consensus profiles, Plutus activation, exact ledger error semantics and node replay.

Native implementation evidence remains capped at L2 for this release. A separately admitted, kernel-audited proposition can earn L3 for its exact binding and assumptions. JasminSf023, JasminSf024, WasmSign030, WasmSign047, WasmSign048, WasmSign049 and A1–A5 preserve their declared permanent boundaries.

## Impact

This change affects the compiler assurance contracts, Silverfire native custody and verification, benchmark measurement and receipts, Warden, MARS and the formal bridge. Supported public interfaces retain their profile semantics. A new profile remains disabled while any applicable mandatory qualification result is missing.
