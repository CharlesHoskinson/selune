# Selûne v0.3.1 ("Silverfire Crucible") & v0.3.2/v0.4.0 Foundation Architecture & Unified Ontology

This directory holds the canonical machine-readable typed platform ontology for **Selûne `v0.3.2-foundation`** anchored over the shipped **`v0.3.1` ("Silverfire Crucible")** Final RC (`14a7922`, execution commit `c4ebcfd`) and Silverfire Manual + `v0.3.2`/`v0.4.0` OpenSpec foundation (`b9f1905da7d2`) (`selune-ontology.json`, `ontology_version: 8`, `source_id: "selune://v0.3.2-foundation/platform-ontology"`), superseding `ontology_version: 7` (`selune://v0.3.1/platform-ontology`) and `v0.3.0` (`openspec/changes/selune-v030/selune-v030-kg-ontology.json`, `v5`).

## Validation Summary

| Metric | Value | Status |
| --- | ---: | --- |
| Ontology version | `8` (`selune://v0.3.2-foundation/platform-ontology`) | Verified |
| Typed classes | `16` | 100% unique |
| Typed relations (domain/range checked) | `26` | 100% sound |
| Typed nodes | `220` | 100% unique IDs |
| Typed edges | `672` | `0` dangling, `0` self-loops, `0` type mismatches |
| On-disk `file_path` entries verified | `220` / `220` | 100% exist on disk |
| Dreamscape KG ingest schema compatibility | Strict `allowed_root` & scalar `props` | Compliant |
| Attribution & zero-Python policy | `WD-PY-001 == 0`, `WD-ATTR-001/002 == 0` | Clean |

## Cross-Linked Knowledge Artifacts

| Artifact | Path | Coverage |
| --- | --- | --- |
| Full Codebase Knowledge Graph | [`graphify-out/graph.json`](../../graphify-out/graph.json) ([`GRAPH_REPORT.md`](../../graphify-out/GRAPH_REPORT.md), [`graph.html`](../../graphify-out/graph.html)) | `14,117` nodes, `21,947` edges, `730` communities, `676` files (`11.50 MiB <= 15 MiB`; `0` dangling, `0` self-loops, `0` collapsed) |
| Silverfire Audit & Diataxis Manual | [`docs/silverfire-manual/README.md`](../silverfire-manual/README.md) | `21` files: `8` component audits (`audit/01..08`), `20`-tool accounting (`tools/09`), `3` orthogonal pipelines + `3` SVGs (`pipelines/10..12`), `4`-quadrant Diataxis manual, and `v0.3.2+` formalism roadmap |
| Official Diataxis Corpus & Rubric | [`docs/diataxis-framework/README.md`](../diataxis-framework/README.md) ([`DIATAXIS-RUBRIC.md`](../diataxis-framework/DIATAXIS-RUBRIC.md)) | `18/18` official English pages (`18,086` words, `MANIFEST.sha256` pinned) + editorial rubric |
| Jasmin Crypto Sub-Ontology | [`docs/jasmin-crypto/jasmin-ontology.json`](../jasmin-crypto/jasmin-ontology.json) | `v1`: `12` classes, `24` relations, `109` nodes, `421` edges |
| Audit Governance Sub-Ontology | [`docs/audit-governance/audit-ontology.json`](../audit-governance/audit-ontology.json) | `v1`: `15` classes, `22` relations, `142` nodes, `406` edges |
| Superseded v0.3.0 Ontology | [`openspec/changes/selune-v030/selune-v030-kg-ontology.json`](../../openspec/changes/selune-v030/selune-v030-kg-ontology.json) | `v5`: `11` classes, `14` relations, `296` nodes, `624` edges |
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

## Key `v0.3.1` Final RC (`14a7922`) & `v0.3.2`/`v0.4.0` Foundation Additions Captured in `selune-ontology.json` (`v8`)

1. **Silverfire Jasmin `v2026.09.0` & ARMv8-A Hybrid Kernels (`libs/crypto_jasmin/`)**: Final RC `v0.3.1` (`14a7922`, execution `c4ebcfd`) single-core medians: x86-64 ADX/BMI2 `secp256k1` `16.13 us` verify (`1.09x` vs `libsecp256k1 v0.8.0` `17.65 us`) / `12.99 us` guarded CT sign (`12.40 us` ref) and `P-256` `29.09 us` verify (`1.31x` vs OpenSSL `3.6.5` `37.98 us`) / `15.73 us` guarded CT sign (`14.81 us` ref); ARMv8-A hybrid C11 + readback-verified `PSTATE.DIT` `secp256k1` `18.09 us` verify (`1.03x` vs `18.60 us`) / `19.24 us` guarded CT sign (`14.19 us` ref) and `P-256` `33.84 us` verify (`1.13x` vs `38.10 us`) / `21.54 us` guarded CT sign (`14.72 us` ref). `F-J02` CBMC breakdown synchronized with `JASMIN-MANIFEST.json:454-479` and `docs/silverfire-manual/audit/05-jasmin-x86-arm64-hybrid.md`: `14,289/14,289` total properties = `11,753` ARM64 `crypto_jasmin` (`2,540` `k1_field` + `2,836` `p256_field` + `5,602` `k1_point` + `775` `p256_point`) + `2,536` C11 TCB `tools/cbmc` (`1,811` `mbcrypto.c` + `725` `sfmt_pool`).
2. **Guarded C11 Vault, `wipe_byte_array` & SF-01 Hardening (`libs/crypto_ffi/`)**: `768 B` `mlock`ed `sf_sign_workspace_t` (including in-workspace software SHA-256 schedule `sha_w[64]`, packed within `60 KiB <= 64 KiB` `RLIMIT_MEMLOCK`), fixed-window SF-01 RFC 6979 (`retry_idx + 5`), bound single-use `sign_scalar_ct`, deleted `ScopedSecretBuffer::read_bytes`, C FFI `mbcrypto_mbt_wipe_byte_array` paired with MoonBit `wipe_byte_array` and fail-closed `live` + `WIPE_VERIFY_FAILED` propagation, 3-lane `check_ct_asm.sh`, and permanent Warden guards `WD-CAG-006` and `WD-ARENA-001`.
3. **Durable Custody Engine & Adversarial Glue Quint Models (`libs/crypto_custody/`, `spec/`)**: `O(1)` authenticated binary `wal.v3` (`71.99`/`89.40 us` x86-64 and `103.81`/`121.30 us` ARM64 durable custody), immediate monotonic `ExternalRollbackAnchor` persistence with verified rollback fencing, mandatory `CRYPTO-Q4` stored-`Q` `self_verify`, plus adversarial POSIX/FFI glue models `spec/CustodyWalAnchor.qnt` (`5/5` tests) and `spec/VaultSplitFfiProtocol.qnt` (`4/4` tests).
4. **Process-Isolated Multicore & 5-Language FFI (`libs/silverfire_mt/`, `libs/silverfire_mt_web/`, `ffi/c/`, `bindings/`)**: verify-only `posix_spawn` `selune_mcw` workers (`nm -a` `0` secret symbols on both hosts), Final RC throughput: `516,649/s` x86-64 `W=24` and `518,153/s` ARM64 `W=16` exact `secp256k1`, `286,854/s` and `268,942/s` exact `P-256`, `553,812/s` and `485,020/s` exact `7U` `BIP-340`, `1,671,495/s` and `1,239,709/s` opt-in `8U` `BIP-340`, `8,828 tx/s` x86-64 and `3,715 tx/s` ARM64 Conway 4k-tx (`table_digest` `aa6136bd`), zero-SAB `wasm-gc` web workers (`99,372/s` `secp256k1`, `48,032/s` `P-256`), and ABI-checked C/C++20/Rust/TypeScript/Haskell bindings (`libsilverfire.so.1`).
5. **Browser Linear-Memory WASM Signer (`libs/crypto_wasm_signer/`, `bindings/wasm-signer/`)**: CT 384-bit `6x64` comb with 128-bit scalar blinding, complete RCB Alg 8/9 projective randomization, SafeGCD30 (`20x30 = 600` steps), worker-owned byte-bound `WeakMap` module provenance (`VERIFIED_PINNED_MODULES`), OPFS A/B WAL + 4 MiB `BigUint64Array` wipe `OR == 0`, 6-device BrowserStack desktop/mobile matrix (`6/6` PASS, `90/90` locally oracle-verified), and permanent non-upgradable trust boundaries `WasmSign030`, `WasmSign047`, `WasmSign048`, and `WasmSign049`.
6. **Silverfire Audited 15-Cell Diataxis Manual & 3 Orthogonal Pipelines (`docs/silverfire-manual/`)**: Complete 21-file handbook indexing `8` deep component audits (`audit/01..08`), `20`-tool accounting (`tools/09`), `3` orthogonal pipelines with companion SVGs (`pipelines/10..12`), strict four-quadrant Diataxis manual (`manual/{tutorials,how-to-guides,reference,explanation}.md`), and the prioritized `v0.3.2+` formalism & primitive-factory roadmap (`manual/formalism-pipeline-recommendations.md`).
7. **Three New `v0.3.2`/`v0.4.0` OpenSpec Change Trees, MARS 1.0 Ledgers (`10` Total) & Lean 4 Model Proof Suites (`20` Total)**:
   - `openspec/changes/selune-v032-hardening/` (`mars:selune-v032-hardening`, `SeluneV032Hardening 0.3.2`, `52` rows, `0` diagnostics) + `spec/V032HardeningProofs.lean` (`proof:lean-v032-hardening`, `11` audited Lean 4.35.0 theorems, `0 sorry`).
   - `openspec/changes/selune-v040-crypto-factory/` (`mars:selune-v040-crypto-factory`, `SeluneCryptoFactory 0.4.0`, `38` rows, `0` diagnostics) + `spec/V040CryptoFactoryProofs.lean` (`proof:lean-v040-crypto-factory`, `9` audited Lean 4.35.0 theorems, `0 sorry`).
   - `openspec/changes/selune-cardano-ledger-v040/` (`mars:selune-cardano-ledger-v040`, `SeluneCardanoLedgerV040 0.4.0`, `64` rows, `0` diagnostics) + `spec/CardanoLedgerV040Proofs.lean` (`proof:lean-cardano-ledger-v040`, `5` audited Lean 4.35.0 theorems, `0 sorry`).
8. **Formal, Dynamic & Documentation Assurance Stack**: `1,174/1,174` native tests, Lean 4.35.0 (`215` audited + `38` standalone Jasmin + `25` `v0.3.2`/`v0.4.0` foundation = `278` theorems, `0 sorry`), `proofs/crypto` (`48/48` dual-prelude `moon prove`), CBMC 6.11.0 + Bitwuzla 0.11.0 (`14,289/14,289` properties: `11,753` ARM64 `crypto_jasmin` + `2,536` C11 TCB `tools/cbmc`), Tribble (`2,797,493` executions, `0` crashes), `4/4` dual-host `dudect` CT receipts pinned at `bf99c7a7` (`Admitted`, `max |t| <= 4.284 < 4.5`, `114` `objdump` CT symbols / `31` zero-branch kernels, `0` leaks), `10/10` active MARS 1.0 ledgers (`609/609` Warden-verified pins), `36/36` CAG hard gates, Selûne Warden (`4/4` mirrors), Lyapunov-proved `bounded-audit` termination governance (`14/14` `moon prove`), and the SHA-256 pinned Diataxis documentation corpus (`docs/diataxis-framework/`, `18/18` official pages + `DIATAXIS-RUBRIC.md`).

## Ontology Class Breakdown

| Class ID | Count | Description |
| --- | ---: | --- |
| `ReleaseProgram` | 1 | Selune Platform Release Program |
| `PlatformPlane` | 10 | Core Architectural Plane of the Selune Platform |
| `Subsystem` | 19 | Functional Subsystem, Kernel Architecture, or Security Hardening Capability |
| `Package` | 63 | First-Party MoonBit Library, C/FFI Binding, Proof Package, or Reference App |
| `JasminKernel` | 13 | Jasmin v2026.09.0 Assembly Artifact or ARMv8-A Hybrid C11 CT Kernel |
| `SecurityControl` | 18 | Cryptographic, Memory-Safety, Custody, or Runtime Hardening Control |
| `FormalProofSuite` | 20 | Lean 4, MoonBit moon prove, or Quint Formal Verification Suite |
| `VerificationTool` | 8 | Static, Bounded, Constant-Time, Fuzzing, or Assurance Verification Engine |
| `MarsLedger` | 10 | MARS 1.0 Requirements-to-Proof Obligation Ledger |
| `AssuranceReceipt` | 16 | Committed Machine-Readable Benchmark, CT, Proof, or E2E Receipt |
| `EvidenceRank` | 4 | Non-Upgradable Implementation-Verification Evidence Lattice Rank (L0-L3) |
| `TrustBoundary` | 7 | Permanent Non-Upgradable Cryptographic, Hardware, or Browser Trust Boundary |
| `GovernanceGate` | 3 | Hard-Gate Checklist, Warden Guard, or Bounded-Audit Termination Policy |
| `ExecutionHost` | 3 | Verified Build, Benchmark, Constant-Time, or BrowserStack Execution Host |
| `KnowledgeArtifact` | 7 | Cross-Linked Knowledge Graph, Sub-Ontology, Manual, or Compiled Wiki Artifact |
| `ArchitectureDoc` | 18 | Canonical Specification, OpenSpec Change Package, Assurance Checklist, or Architecture Guide |
