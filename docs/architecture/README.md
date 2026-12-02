# Selûne v0.3.1 ("Silverfire Crucible") Platform Architecture & Unified Ontology

This directory holds the canonical machine-readable typed platform ontology for **Selûne `v0.3.1` ("Silverfire Crucible")** (`selune-ontology.json`, `ontology_version: 7`, `source_id: "selune://v0.3.1/platform-ontology"`, anchored at commit `5b90d0172312`), superseding the `v0.3.0` program ontology (`openspec/changes/selune-v030/selune-v030-kg-ontology.json`, `v5`).

## Validation Summary

| Metric | Value | Status |
| --- | ---: | --- |
| Ontology version | `7` (`selune://v0.3.1/platform-ontology`) | Verified |
| Typed classes | `16` | 100% unique |
| Typed relations (domain/range checked) | `26` | 100% sound |
| Typed nodes | `207` | 100% unique IDs |
| Typed edges | `620` | `0` dangling, `0` self-loops, `0` type mismatches |
| On-disk `file_path` entries verified | `207` / `207` | 100% exist on disk |
| Dreamscape KG ingest schema compatibility | Strict `allowed_root` & scalar `props` | Compliant |
| Attribution & zero-Python policy | `WD-PY-001 == 0`, `WD-ATTR-001/002 == 0` | Clean |

## Cross-Linked Knowledge Artifacts

| Artifact | Path | Coverage |
| --- | --- | --- |
| Full Codebase Knowledge Graph | [`graphify-out/graph.json`](../../graphify-out/graph.json) ([`GRAPH_REPORT.md`](../../graphify-out/GRAPH_REPORT.md), [`graph.html`](../../graphify-out/graph.html)) | `14,010` nodes, `21,738` edges, `679` communities (`0` dangling, `0` self-loops, `0` collapsed) |
| Official Diataxis Corpus & Rubric | [`docs/diataxis-framework/README.md`](../diataxis-framework/README.md) ([`DIATAXIS-RUBRIC.md`](../diataxis-framework/DIATAXIS-RUBRIC.md)) | `18/18` official English pages (`18,086` words, `MANIFEST.sha256` pinned) + editorial rubric |
| Jasmin Crypto Sub-Ontology | [`docs/jasmin-crypto/jasmin-ontology.json`](../jasmin-crypto/jasmin-ontology.json) | `v1` — `12` classes, `24` relations, `109` nodes, `421` edges |
| Audit Governance Sub-Ontology | [`docs/audit-governance/audit-ontology.json`](../audit-governance/audit-ontology.json) | `v1` — `15` classes, `22` relations, `142` nodes, `406` edges |
| Superseded v0.3.0 Ontology | [`openspec/changes/selune-v030/selune-v030-kg-ontology.json`](../../openspec/changes/selune-v030/selune-v030-kg-ontology.json) | `v5` — `11` classes, `14` relations, `296` nodes, `624` edges |
| Compiled Repository Wiki & SIM | [`llm-wiki/wiki/overview.md`](../../llm-wiki/wiki/overview.md) & [`llm-wiki/SIM.md`](../../llm-wiki/SIM.md) | Compiled interlinked architecture & root-cause self-improvement memory |

## Platform Architectural Planes (`10` Planes, `48` Libraries)

| Plane ID | Scope | Anchor |
| --- | --- | --- |
| `plane:agentic-core` | Agentic Core: Semantic Code Intelligence, Worktree Cells & Speculative Commit Queue | `docs/ARCHITECTURE-INFRASTRUCTURE.md` |
| `plane:dreamscape-authority` | Dreamscape X.509 Multi-Tenant Certificate Authority, Context & Knowledge Runtime | `libs/ramdisk/moon.mod` |
| `plane:silverfire-crypto` | Silverfire Algebraic Cryptographic Core, Curves, ECDSA, BIP-340 Schnorr & Category Diagrams | `docs/ALGEBRAIC-CRYPTO-SKELETON.md` |
| `plane:silverfire-jasmin` | Silverfire Jasmin v2026.09.0 x86-64 ADX/BMI2 & ARMv8-A Hybrid Verified Kernels | `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` |
| `plane:guarded-vault-custody` | Guarded C11 Vault (768B mlocked Workspace), SF-01 Hardening & O(1) Durable wal.v3 Custody Engine | `libs/crypto_ffi/csrc/mbcrypto.h` |
| `plane:silverfire-multicore` | Process-Isolated Multicore Verification (selune_mcw, 7U/8U BIP-340, Zero-SAB Web) & 5-Language FFI | `libs/silverfire_mt/moon.mod` |
| `plane:browser-wasm-signer` | Opt-In Browser Linear-Memory WASM Signer, WeakMap Provenance & OPFS A/B WAL Custody | `libs/crypto_wasm_signer/moon.mod` |
| `plane:cardano-conway` | Cardano Conway-Era Formal Ledger STS, Zero-Drift Kernels & Pure-MoonBit Plutus V3 CEK | `docs/CARDANO-CONWAY-WORKFLOW.md` |
| `plane:formal-assurance` | Multi-Layer Formal & Dynamic Assurance Stack (Lean 4, moon prove, Quint, CBMC, Tribble, dudect, MARS 1.0) | `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` |
| `plane:governance-showcases` | Selune Warden, Bounded-Audit Termination Governance, Jenevelle UI, LedgerFlow & SeluneCraft | `docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md` |

## Key `v0.3.1` ("Silverfire Crucible") Additions Captured in `selune-ontology.json`

1. **Silverfire Jasmin `v2026.09.0` & ARMv8-A Hybrid Kernels (`libs/crypto_jasmin/`)**: x86-64 ADX/BMI2 (`L2`) field and point kernels (`secp256k1` `16.18 us` verify / `11.61 us` CT sign; `P-256` `29.12 us` / `14.07 us`), ARMv8-A hybrid C11 + readback-verified `PSTATE.DIT` + stock ARMv8-A Jasmin leaves (`verify_arm64_ct_asm.sh`), and `JASMIN-MANIFEST.json` (`8/9` dual-host bit-identical + pinned `p256_point_pub_x86_64` exception).
2. **Guarded C11 Vault, `wipe_byte_array` & SF-01 Hardening (`libs/crypto_ffi/`)**: `768 B` `mlock`ed `sf_sign_workspace_t` (including in-workspace software SHA-256 schedule `sha_w[64]`, packed within `60 KiB <= 64 KiB` `RLIMIT_MEMLOCK`), fixed-window SF-01 RFC 6979 (`retry_idx + 5`), bound single-use `sign_scalar_ct`, deleted `ScopedSecretBuffer::read_bytes`, C FFI `mbcrypto_mbt_wipe_byte_array` paired with MoonBit `wipe_byte_array` and fail-closed `live` + `WIPE_VERIFY_FAILED` propagation, 3-lane `check_ct_asm.sh`, and permanent Warden guards `WD-CAG-006` and `WD-ARENA-001`.
3. **Durable Custody Engine & Adversarial Glue Quint Models (`libs/crypto_custody/`, `spec/`)**: `O(1)` authenticated binary `wal.v3`, immediate monotonic `ExternalRollbackAnchor` persistence with verified rollback fencing, mandatory `CRYPTO-Q4` stored-`Q` `self_verify`, plus adversarial POSIX/FFI glue models `spec/CustodyWalAnchor.qnt` (`5/5` tests; safe PASS + lagging-anchor & truncate counterexamples) and `spec/VaultSplitFfiProtocol.qnt` (`4/4` tests; bound-handle safe PASS + 2-3 step unbound-nonce key-extraction refutation).
4. **Coordinator Saturation Guard & Permanent Warden Formalism Gates (`libs/crypto_execution/`, `libs/warden/`)**: `advance_monotonic_counter_checked` in `libs/crypto_execution/coordinator.mbt` mirrored statement-for-statement against `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` under expanded `4/4` `WD-DRIFT-001` mirrors, plus permanent negative-invariant Warden gates `WD-API-001` (blocks secret-to-`Bytes` escapes, scalar `Debug` derives & mutable `AdditionChain`), `WD-ERR-001` (blocks error discards & unchecked Makefile loops), and `WD-ARENA-001` (`>=768 B` workspace & zero stack secret arrays).
5. **Process-Isolated Multicore & 5-Language FFI (`libs/silverfire_mt/`, `libs/silverfire_mt_web/`, `ffi/c/`, `bindings/`)**: verify-only `posix_spawn` `selune_mcw` workers (`nm -a` `0` secret symbols on both hosts), exact per-index `Bip340SchnorrVerify` (`7U`), opt-in probabilistic 128-bit GLV Pippenger MSM (`8U`, `<= 2^-128` error bound + exact serial fallback), chunked ECDSA Montgomery batch inversion (`chunk=64`), zero-SAB `wasm-gc` web workers (`119.4k/s`), and ABI-checked C/C++20/Rust/TypeScript/Haskell bindings (`libsilverfire.so.1`).
6. **Browser Linear-Memory WASM Signer (`libs/crypto_wasm_signer/`, `bindings/wasm-signer/`)**: CT 384-bit `6x64` comb with 128-bit scalar blinding, complete RCB Alg 8/9 projective randomization, SafeGCD30 (`20x30 = 600` steps), worker-owned byte-bound `WeakMap` module provenance (`VERIFIED_PINNED_MODULES`), OPFS A/B WAL + 4 MiB `BigUint64Array` wipe `OR == 0`, 6-device BrowserStack desktop/mobile matrix (`6/6` PASS, `90/90` locally oracle-verified), and permanent non-upgradable trust boundaries `WasmSign030`, `WasmSign047`, `WasmSign048`, and `WasmSign049`.
7. **Cardano Conway Ledger & Plutus V3 CEK (`libs/cardano_ledger/`, `libs/cardano_cek/`)**: Conway STS with zero-drift `libs/cardano_ledger/kernels/` (`14/14` `moon prove`), pure-MoonBit Plutus V3 UPLC CEK machine, BIP-340 Schnorr & `ecrecover` UTxO wiring, and `8,997 tx/s` multicore Conway replay.
8. **Formal, Dynamic & Documentation Assurance Stack**: `1,174/1,174` native tests, Lean 4.35.0 (`215` audited + `38` standalone Jasmin theorems, `0 sorry`), `proofs/crypto` (`48/48` dual-prelude `moon prove`), CBMC 6.11.0 + Bitwuzla 0.11.0 (`14,289/14,289` properties), Tribble (`2,797,493` executions, `0` crashes), `4/4` dual-host `dudect` CT receipts pinned at `bf99c7a7` (`Admitted`, `max |t| <= 4.284 < 4.5`, `114` `objdump` CT symbols / `31` zero-branch kernels, `0` leaks), `7/7` MARS 1.0 ledgers (`606/606` Warden-verified pins), `36/36` CAG hard gates, Selûne Warden (`4/4` mirrors), Lyapunov-proved `bounded-audit` termination governance (`14/14` `moon prove`), and the SHA-256 pinned Diataxis documentation corpus (`docs/diataxis-framework/`, `18/18` official pages + `DIATAXIS-RUBRIC.md`).

## Ontology Class Breakdown

| Class ID | Count | Description |
| --- | ---: | --- |
| `ReleaseProgram` | 1 | Selune Platform Release Program |
| `PlatformPlane` | 10 | Core Architectural Plane of the Selune Platform |
| `Subsystem` | 19 | Functional Subsystem, Kernel Architecture, or Security Hardening Capability |
| `Package` | 63 | First-Party MoonBit Library, C/FFI Binding, Proof Package, or Reference App |
| `JasminKernel` | 13 | Jasmin v2026.09.0 Assembly Artifact or ARMv8-A Hybrid C11 CT Kernel |
| `SecurityControl` | 18 | Cryptographic, Memory-Safety, Custody, or Runtime Hardening Control |
| `FormalProofSuite` | 17 | Lean 4, MoonBit moon prove, or Quint Formal Verification Suite |
| `VerificationTool` | 8 | Static, Bounded, Constant-Time, Fuzzing, or Assurance Verification Engine |
| `MarsLedger` | 7 | MARS 1.0 Requirements-to-Proof Obligation Ledger |
| `AssuranceReceipt` | 16 | Committed Machine-Readable Benchmark, CT, Proof, or E2E Receipt |
| `EvidenceRank` | 4 | Non-Upgradable Implementation-Verification Evidence Lattice Rank (L0-L3) |
| `TrustBoundary` | 7 | Permanent Non-Upgradable Cryptographic, Hardware, or Browser Trust Boundary |
| `GovernanceGate` | 3 | Hard-Gate Checklist, Warden Guard, or Bounded-Audit Termination Policy |
| `ExecutionHost` | 3 | Verified Build, Benchmark, Constant-Time, or BrowserStack Execution Host |
| `KnowledgeArtifact` | 6 | Cross-Linked Knowledge Graph, Sub-Ontology, or Compiled Wiki Artifact |
| `ArchitectureDoc` | 12 | Canonical Specification, Assurance Checklist, or Architecture Guide |
