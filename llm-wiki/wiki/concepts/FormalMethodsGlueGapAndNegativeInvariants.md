---
title: Formal Methods Glue Gap and Negative Invariants
type: concept
tags: formal-methods, glue-gap, negative-invariants, secret-residency, quint, warden, constant-time, silverfire
sources: docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md; skills/crypto-assurance/SKILL.md; skills/warden/SKILL.md; docs/ECDSA-MODELING-WORKFLOW.md
last_updated: 2026-12-02
---

## Definition

The **Formal Methods Glue Gap** is the recurring asymmetry where mathematical verification layers (Lean 4, `moon prove`, Quint, CBMC + Bitwuzla, and MARS 1.0) discharge the core algebraic and cryptographic laws cleanly (zero signature forgery, zero RFC 6979 nonce reuse, and zero elliptic-curve field or point arithmetic breaks, proved) while real defects survive in the surrounding FFI wrappers, error-handling glue, POSIX durability boundaries, and compiler-lowered machine code.

Closing this gap requires pairing **positive safety proofs** (proving that required invariants hold on modeled paths) with **negative invariants** (mechanically proving or checking the universal absence of secret escape hatches, discarded errors, stack-resident secret schedules, unwired mirrors, and conditional branches in shipped binaries).

## Forensic Post-Mortem: Four Structural Root Causes

External cryptographic code review and multi-round hardening through commits `f7922a5` and `4c109af` exposed four structural blind spots in positive-only formal assurance:

1. **Unwired Proof Mirrors (Misuse and Tooling Limit):** `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` proved `Int64.max_value` saturation safety under `moon prove` (`48/48` dual-prelude contracts, proved), yet production `libs/crypto_execution/coordinator.mbt` still executed raw `+ 1L` increments on `next_ticket_id`, `next_snapshot_id`, `attempt_id`, and restart-fencing `epoch`. Because `WD-DRIFT-001` originally checked only 3 mirror pairs and production code did not import or mirror the proved saturation guard, the proof checked a shadow function instead of the shipped counter path.
2. **Missing Negative API-Surface and Secret-Residency Formalism:** MARS 1.0 `code_pin` rows check symbol existence and file SHA-256 freshness (`604/604` pins across 14 ledgers, measured), not the universal absence of escape hatches across public `.mbti` interfaces or type derives. As a result, `ScopedSecretBuffer::read_bytes` exposed a public path that copied guarded arena secrets into immutable unzeroizable GC `Bytes`, `#derive(Debug)` remained on scalar types (`FnSecp256k1`, `NonZeroScalarSecp256k1`, `FnP256`, `NonZeroScalarP256`), and `pub(all) struct AdditionChain` exposed a mutable cached `Array[ChainOp]`. At the C11 layer, CBMC `6.11.0` + Bitwuzla `0.11.0` proved memory safety across `14,289/14,289` properties (proved) but did not track secret-residency taint flow, allowing thread-stack copies (`x`, `K`, `V`, `k_out`) and the software SHA-256 message schedule `w[64]` to live outside the `mlock`ed vault arena until `f7922a5` and `4c109af` relocated them into a `768 B` `mlock`ed `sf_sign_workspace_t` (zero `alloca [64 x i32]` in Clang `-O2 -emit-llvm` IR, measured).
3. **Unmodeled Glue and Error-Discard Boundaries:** Abstract Quint custody specifications omitted the two-file POSIX layout (`wal.v3` plus separate `.anchor` rollback file) and partial-write or `ftruncate` failure paths, allowing a lagging anchor rollback (`S:F-01`) to evade model checking until fixed in `f7922a5`. Similarly, Lean 4 modeled pure single-step ECDSA signing rather than the two-step stateful C FFI `derive_k` to `sign_scalar` protocol (`F:F-03` key-extraction risk if a derived nonce handle is unbound or replayable). Meanwhile, no static gate rejected silent discards such as `let _ = ffi_secret_wipe_free`, `let _ = tbl.load_into`, ignored `ftruncate` return values in `libs/crypto_custody/custody_fs_stub.c`, unguarded `JSON.parse` in `bindings/ts/ecdsa_worker_verifier.mjs`, or unchecked Makefile `for` loops in `libs/crypto_jasmin/Makefile`.
4. **Compiler Codegen and Binary-Measurement Frontier (`L2` to `L3`):** Source-level proofs and C11 AST checks cannot observe LLVM/Clang lowering branchless `neg_mask` selects into conditional `jne` instructions. That class of regression was caught only by live `x86-64` `dudect` timing measurement and `objdump` disassembly directly on the shipped CT binary. Closing this boundary motivates both shipped-route `4/4` dual-host `dudect` receipts (`4c109af`, idle and 16-worker saturated on ARMv9 and `x86-64`, `0` `objdump` leaks across `111` CT symbols, measured) and keeping linked relational binary verification (`JasminSf018`) explicitly tracked as an open `L2` to `L3` boundary per [[NonUpgradableEvidence]].

## Five Permanent Architectural Upgrades

Selune encodes the lessons from this post-mortem into five permanent engineering and verification upgrades across commits `f7922a5`, `4c109af`, and the 5-cell formalism-hardening wave:

1. **Secret-Arena Escape Removal and Surface Hardening:** Delete `ScopedSecretBuffer::read_bytes`, add C FFI `mbcrypto_mbt_wipe_byte_array` paired with MoonBit `wipe_byte_array`, preserve `ScopedSecretBuffer.live` on non-terminal wipe errors, and propagate `WIPE_VERIFY_FAILED` without silent discards (`libs/crypto_ffi/secret_arena.mbt`); pack all signing scratch including software SHA-256 `sha_w[64]` inside the `768 B` `mlock`ed `sf_sign_workspace_t` (`4c109af`, measured); make `AdditionChain` immutable and replace scalar `#derive(Debug)` with redacted `"<redacted>"` formatting (`libs/crypto_field/`); replace unchecked `unsafe_set` and discarded `load_into` calls with bounds-checked fail-closed guards (`libs/crypto_curve/`); and wrap `JSON.parse(ecdsa_verify_profile(...))` in `try`/`catch` inside `bindings/ts/ecdsa_worker_verifier.mjs`.
2. **Proved Saturation Guard Wiring and Proof-Mirror Scope Honesty:** Wire `advance_monotonic_counter_checked` matching `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` statement-for-statement into `libs/crypto_execution/coordinator.mbt` (`next_ticket_id`, `next_snapshot_id`, `attempt_id`, and restart `epoch`) with saturation tests, expand `WD-DRIFT-001` mirror parity to lock the pair mechanically, and state the exact arithmetic versus full-protocol proof boundaries in `proofs/crypto/{crypto_kernels,ecdsa_kernels}.mbt`.
3. **Permanent Mechanical Warden Negative Gates:** Upgrade `libs/warden/` (`./bin/selune warden tick` and `gate`) with three new HIGH negative-invariant gates plus expanded mirror enforcement:
   - `WD-API-001`: Scans `libs/crypto_ffi/pkg.generated.mbti` for any public `ScopedSecretBuffer` or `VaultHandle` function returning `Bytes`, flags scalar `#derive(...Debug...)` in `libs/crypto_field/{secp256k1,p256}.mbt`, and blocks mutable `pub(all) struct AdditionChain` in `libs/crypto_field/params.mbt`.
   - `WD-ERR-001`: Blocks `let _ = ffi_secret_wipe`, `let _ = *.load_into(`, ignored `ftruncate` returns in `libs/crypto_custody/custody_fs_stub.c`, and unchecked `for` loops in `libs/crypto_jasmin/Makefile` `check-*` targets.
   - `WD-ARENA-001`: Checks `libs/crypto_ffi/csrc/mbcrypto.c` for `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U` and absence of thread-stack secret arrays (`x[32]`, `K[32]`, `V[32]`, `k_out[32]`, `w[64]`) inside guarded workspace functions.
   - Expanded `WD-DRIFT-001`: Locks `libs/crypto_execution/coordinator.mbt` against `proofs/crypto/crypto_kernels.mbt` alongside existing verified mirror pairs.
4. **Adversarial Glue Quint Models with Positive and Negative Controls:** Add `spec/CustodyWalAnchor.qnt` (modeling POSIX two-file `wal.v3` plus `.anchor`, partial-write/truncate faults, `SIGKILL`, and journal-only rollback with `CustodyWalAnchorSafe` PASS and `CustodyWalAnchorBuggyLag` concrete counterexample witness for `S:F-01`) and `spec/VaultSplitFfiProtocol.qnt` (modeling two-step `derive_k` to `sign_scalar` handle binding with `VaultSplitFfiSafe` PASS and `VaultSplitFfiBuggyUnbound` concrete counterexample witness for `F:F-03`).
5. **Full-Codebase Structural Graph and Unified v0.3.1 Ontology:** Build the repository-wide `graphify-out/` knowledge graph and unified `v0.3.1` ontology (`docs/architecture/selune-ontology.json`, planned/in-progress) to index MoonBit packages, C11/Jasmin kernels, Quint/Lean proofs, MARS ledgers, and Warden gates in one queryable architectural map so cross-layer glue gaps surface before release.

## SIM Memory Links

Both structural failure classes are tracked in [[SelfImprovementMemory]] (`llm-wiki/SIM.md`):

- `negative-api-and-secret-residency-gates`: Tracks negative `.mbti` escape hatches, scalar debug redaction, fail-closed error propagation, `768 B` `mlock`ed `sha_w[64]` workspace residency, and `WD-API-001` / `WD-ERR-001` / `WD-ARENA-001`.
- `adversarial-glue-quint-and-mirror-wiring`: Tracks `coordinator.mbt` saturation-guard wiring under expanded `WD-DRIFT-001` plus executable positive/negative Quint glue models (`spec/CustodyWalAnchor.qnt`, `spec/VaultSplitFfiProtocol.qnt`).

## Related Pages

- Verification and governance subsystems: [[FormalVerificationBridge]], [[SeluneWarden]], [[CryptoAssuranceChecklist]], [[SilverfireCrypto]].
- Assurance foundations: [[ThreeLevelAssurance]], [[DirectProofEnabledKernels]], [[NonUpgradableEvidence]], [[SelfImprovementMemory]].
- Program status: [[WorkstreamStatus]], [[overview]].
