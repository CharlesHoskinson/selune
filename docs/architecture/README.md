# Selûne v0.3.2 Hardening Release & v0.4.0 Architecture & Unified Ontology

This directory holds the canonical machine-readable typed platform ontology for **Selûne `v0.3.2`** anchored over the frozen `v0.3.2` hardening code (`29dfe2d3e11f`, `rc-metrics-lock` admission commit `c9485ff9615d`) (`selune-ontology.json`, `ontology_version: 9`, `source_id: "selune://v0.3.2/platform-ontology"`, `source_rev: "v032-ontology-v9-29dfe2d3e11f"`), superseding `ontology_version: 8` (`selune://v0.3.2-foundation/platform-ontology`), `ontology_version: 7` (`selune://v0.3.1/platform-ontology`), and `v0.3.0` (`openspec/changes/selune-v030/selune-v030-kg-ontology.json`, `v5`).

## Validation Summary

| Metric | Value | Status |
| --- | ---: | --- |
| Ontology version | `9` (`selune://v0.3.2/platform-ontology`) | Verified |
| Source revision | `v032-ontology-v9-29dfe2d3e11f` | Verified |
| Typed classes | `16` | 100% unique |
| Typed relations (domain/range checked) | `26` | 100% sound |
| Typed nodes | `245` | 100% unique IDs |
| Typed edges | `733` | `0` dangling, `0` self-loops, `0` type mismatches |
| On-disk `file_path` entries verified | `245` / `245` | 100% exist on disk |
| Dreamscape KG ingest schema compatibility | Strict `allowed_root` & scalar `props` | Compliant |
| Attribution & zero-Python policy | `WD-PY-001 == 0`, `WD-ATTR-001/002 == 0` | Clean |

## Cross-Linked Knowledge Artifacts

| Artifact | Path | Coverage |
| --- | --- | --- |
| Full Codebase Knowledge Graph | [`graphify-out/graph.json`](../../graphify-out/graph.json) ([`GRAPH_REPORT.md`](../../graphify-out/GRAPH_REPORT.md), [`graph.html`](../../graphify-out/graph.html)) | `14,670` nodes, `23,105` edges, `716` communities, `724` files (`12.09 MiB <= 15 MiB`; built at `29dfe2d3e11f`; `0` dangling, `0` self-loops, `0` collapsed) |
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
| `plane:silverfire-jasmin` | Silverfire Jasmin v2026.09.0 x86-64 ADX/BMI2 & ARMv8-A Single-Outer DIT Verified Kernels | `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` |
| `plane:guarded-vault-custody` | Guarded C11 Vault (768B mlocked Workspace), Handle-Only BIP-340 Schnorr & Authenticated WAL Compaction | `libs/crypto_ffi/csrc/mbcrypto.h` |
| `plane:silverfire-multicore` | Process-Isolated Multicore Verification (selune_mcw, Linux pidfd_open, MT-001, 7U/8U BIP-340) & 5-Language FFI | `libs/silverfire_mt/moon.mod` |
| `plane:browser-wasm-signer` | Opt-In Browser Linear-Memory WASM Signer, Bitsliced AES-256-GCM Envelope v2, WeakMap Provenance & OPFS WAL | `libs/crypto_wasm_signer/moon.mod` |
| `plane:cardano-conway` | Cardano Conway-Era Formal Ledger STS, Zero-Drift Kernels, Plutus V3 CEK & 67/67 v0.4.0 Owner-Approved EARS | `docs/CARDANO-CONWAY-WORKFLOW.md` |
| `plane:formal-assurance` | Multi-Layer Formal & Dynamic Assurance Stack (ct-gate, Lean 4, moon prove, Quint, CBMC, Tribble, dudect, MARS 1.0) | `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` |
| `plane:governance-showcases` | Selune Warden (WD-BOUNDARY/QUINT/BENCH/KG/DOC/MANIFEST/DRIFT), Bounded-Audit Governance, Jenevelle UI, LedgerFlow & SeluneCraft | `docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md` |

## Key `v0.3.2` Hardening Capabilities & Live Receipts Captured in `selune-ontology.json` (`v9`)

1. **Unified 4-Stage Constant-Time Gate (`./bin/selune ct-gate`, `docs/crypto-assurance/ct-gate-manifest.json`, `libs/silverfire_ct/`)**: `4/4` CT stages verified on both ARM64 and x86-64 with `17/17` negative controls and `0` leaks, paired with the unrolled `mont_mul_u256` CT kernel (`libs/crypto_field/mont.mbt`) eliminating GCC x86-64 jump-table lowering and ARM64 variable-index branches, plus fresh `4/4` dual-host `Admitted` `dudect` CT receipts pinned at `sha256:7916034ff7f81d5931d12bbc6c11e5d078605f217620d5ec24f1f1e89b087a63` (`46` CT-scope files; `max |t| <= 4.347 < 4.5`: ARM64 idle `3.549`, ARM64 16W saturated `3.309`, x86-64 idle `4.019`, x86-64 16W saturated `4.347`; `125` ARM64 / `120` x86-64 `objdump` CT symbols, `35` zero-branch kernels, `0` leaks).
2. **Native Handle-Only BIP-340 Schnorr Vault & SF-02 / `C04-R01` Closure (`libs/crypto_ffi/`, `libs/crypto_ecdsa/`)**: Handle-only BIP-340 Schnorr signing inside the `768 B` `mlock`ed C11 vault (`sf_sign_workspace_t`), complete SF-02 / `C04-R01` closure with `2,252/2,252` C/ASan unit assertions passing (`libs/crypto_ffi/evidence-binding.json`), deleted `ScopedSecretBuffer::read_bytes`, and `wipe_byte_array` FFI with fail-closed `WIPE_VERIFY_FAILED` propagation.
3. **Single-Outer ARM64 DIT Hoisting & `24,014/24,014` CBMC+Bitwuzla Properties (`libs/crypto_jasmin/`, `tools/cbmc/`)**: Single-outer ARM64 DIT ownership (`2` ISB per sign vs `4` nested baseline, `receipts/arm64-dit-attribution-v032.json`), explicit 64-byte aligned `1,408 B` locked `sfj_arm64_sign_ws_t` workspace with `0` `__stack_chk` guards, pathwise dataflow CFG verifier (`9/9` defects x2 compilers + `3/3` linked-ELF negative controls), and `24,014/24,014` CBMC 6.11.0 + Bitwuzla 0.11.0 properties cleanly separated across two populations: `21,017` `crypto_jasmin` (`2,540` `k1_field` + `2,839` `p256_field` + `5,839` `k1_point` + `1,786` `p256_point` + `8,013` `schnorr_batch`) and `2,997` `tools/cbmc` FFI/pool properties. `JasminSf002` (`receipts/jasmin-sf002-repro-v032.json`) and `JasminSf018` (`receipts/jasmin-sf018-probe-v032.json`) remain honestly open with fail-closed receipts.
4. **Wycheproof 65-Row Precedence Matrix & Fast-Reject (`libs/crypto_ecdsa/`, `receipts/verification-precedence-v032.json`, `receipts/wycheproof-fast-reject-v032.json`)**: Frozen 65-row precedence matrix verified across `4/4` targets (`native`, `wasm-gc`, `wasm`, `js`) preserving v0.3.1 typed and C ABI error codes verbatim, delivering `1.55x-2.64x` invalid-slice speedup (`1.18x-1.33x` full-corpus speedup) with `100%` identical per-vector transcripts across all `16` slices.
5. **Custody Authenticated WAL Compaction, Multicore `pidfd_open` + `MT-001` & Browser Envelope v2 (`libs/crypto_custody/`, `libs/silverfire_mt/`, `bindings/wasm-signer/`)**:
   - Custody `>31`-WAL authenticated compaction (`AuthenticatedCompactionProof`, sealed `RollbackToken`, unified `custody_fs_rc_t`, `0` production test-hook symbols, `receipts/custody-crash-replay-v032.json`, `receipts/custody-storage-bench-v032.json`).
   - Process-isolated multicore Linux `pidfd_open` non-blocking reap and `MT-001` synchronization verified by `cbmc_sfmt_pool.c`.
   - Browser WASM bitsliced AES-256-GCM envelope v2 with v1->v2 migration and `bindings/wasm-signer/test/timing_worker.mjs` `L0` timing telemetry (`receipts/wasm-sign051-timing-v032.json`, `promotesToConstantTimeProof=false`, all 4 permanent trust boundaries preserved).
6. **Permanent Warden Automation & Schema 3 Dual-Host Benchmarks (`libs/warden/`, `docs/crypto-assurance/primitive-manifests/`)**:
   - `WD-BOUNDARY-001` (compiled baseline + 18-ID permanent boundary set + allowlist inversion, native `<= L2` ceiling, `docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json`).
   - `WD-DRIFT-001` (`4/4` formal proof-mirror parity), `WD-QUINT-001` (`11/11 <= 5` transitions bounded protocol Quint negative controls, `receipts/quint-controls-v032.json`), `WD-MANIFEST-001`, `WD-KG-001`, and `WD-DOC-001`.
   - `WD-BENCH-001` Schema 3 Merkle-ancestor candidate admission (`docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json`, bound to frozen code `29dfe2d3e11f`): x86-64 (`receipts/v032-rc-bench-huginn.json`, `d570db18`) `16.10 us` `secp256k1` verify (`1.11x` vs `libsecp256k1 v0.8.0` `17.84 us`), `29.16 us` `P-256` verify (`1.29x` vs OpenSSL `3.6.5` `37.55 us`), `13.25 us` / `15.75 us` guarded CT sign, `75.04` / `92.00 us` durable custody; ARM64 (`receipts/v032-rc-bench-muninn.json`, `93efe75b`) `18.04 us` `secp256k1` verify (`1.03x` vs `18.57 us`), `33.75 us` `P-256` verify (`1.13x` vs `38.09 us`), `19.30 us` / `21.94 us` guarded CT sign, `110.42` / `127.99 us` durable custody.
7. **MARS 1.0 Full-Repo Pin Parity & Cardano `v0.4.0` Owner-Approved EARS**: `17/17` MARS ledgers passing `./bin/selune mars check --fresh` (`609/609` Warden-verified pins, `0` diagnostics), `278` audited Lean 4.35.0 theorems (`0 sorry`), `48/48` dual-prelude `proofs/crypto` `moon prove` goals, and `67/67` owner-approved Cardano `v0.4.0` EARS statements (`docs/CARDANO-LEDGER-V040-REQUIREMENTS.md`).

## Ontology Class Breakdown

| Class ID | Count | Description |
| --- | ---: | --- |
| `ReleaseProgram` | 1 | Selune Platform Release Program |
| `PlatformPlane` | 10 | Core Architectural Plane of the Selune Platform |
| `Subsystem` | 19 | Functional Subsystem, Kernel Architecture, or Security Hardening Capability |
| `Package` | 63 | First-Party MoonBit Library, C/FFI Binding, Proof Package, or Reference App |
| `JasminKernel` | 13 | Jasmin v2026.09.0 Assembly Artifact or ARMv8-A Hybrid C11 CT Kernel |
| `SecurityControl` | 28 | Cryptographic, Memory-Safety, Custody, or Runtime Hardening Control |
| `FormalProofSuite` | 20 | Lean 4, MoonBit moon prove, or Quint Formal Verification Suite |
| `VerificationTool` | 9 | Static, Bounded, Constant-Time, Fuzzing, or Assurance Verification Engine |
| `MarsLedger` | 10 | MARS 1.0 Requirements-to-Proof Obligation Ledger |
| `AssuranceReceipt` | 27 | Committed Machine-Readable Benchmark, CT, Proof, or E2E Receipt |
| `EvidenceRank` | 4 | Non-Upgradable Implementation-Verification Evidence Lattice Rank (L0-L3) |
| `TrustBoundary` | 7 | Permanent Non-Upgradable Cryptographic, Hardware, or Browser Trust Boundary |
| `GovernanceGate` | 3 | Hard-Gate Checklist, Warden Guard, or Bounded-Audit Termination Policy |
| `ExecutionHost` | 3 | Verified Build, Benchmark, Constant-Time, or BrowserStack Execution Host |
| `KnowledgeArtifact` | 7 | Cross-Linked Knowledge Graph, Sub-Ontology, Manual, or Compiled Wiki Artifact |
| `ArchitectureDoc` | 21 | Canonical Specification, OpenSpec Change Package, Assurance Checklist, or Architecture Guide |
