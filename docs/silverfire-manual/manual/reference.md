# Silverfire ECDSA Technical Reference (`v0.3.1` "Silverfire Crucible")

> **Diátaxis Quadrant:** Reference (Information-Oriented — Cognition + Work)
> **Release Baseline:** Selûne `v0.3.1` — execution commit `c4ebcfdcd08260b26dbcddd4b959fcc9707af88f` (bound by all six Final RC receipts); publication tag `v0.3.1` at `14a79220d36aee0f6cde6942e8048d939806a0b5` (differs from `c4ebcfd` only in published receipts, `.mars` pin syncs, repository documentation, and site assets, with zero source changes under `libs/`, `ffi/`, or `bindings/*/src/`).
> **Current `master` RC3 status (`28fdeb4c`, `2026-12-23`):** The latest tagged releases are platform `v0.7.0` (`2026-12-12`) and Silverfire `silverfire-v1.1.0` (`2026-12-22`). `master` (`28fdeb4c`) is ahead of both tags and pins **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`), `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules; `21/21` EARS reader conformance vectors on Linux x86-64), `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1`, `cbmc 6.11.0`, `lean 4.36.0`, `veil 2.0`, `quint 0.35.0`, `jasmin 2026.09.0`, `easycrypt 2026.10`, `binsec 0.11.3`, and `clang 23.1.3` in [`toolchain.lock`](../../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`; some arch-specific binary pins remain `NEEDS-RUN`). All receipt digests and paired benchmark tables in Sections 4.2–4.5 remain the preserved `v0.3.1` (`c4ebcfd` / `14a7922`) baseline. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. Proposed commands in the separate roadmap ([`formalism-pipeline-recommendations.md`](formalism-pipeline-recommendations.md)), including `./bin/selune docs sync-receipts` and `./bin/selune formal quint-gate`, remain `[proposed: ...]` proposals and are not shipped commands.
> **Related Documents:** For architectural rationale and trust-boundary trade-offs, consult [`explanation.md`](explanation.md). For artifact-producing build, benchmark, and audit workflows, consult [`how-to-guides.md`](how-to-guides.md). For current host build dependencies, consult [`SILVERFIRE-DEPENDENCIES.md`](../../SILVERFIRE-DEPENDENCIES.md).

This document lists the Silverfire package structure, target matrices, public interfaces, wire formats, error and return codes, CLI contracts, evidence lattice and MARS status vocabularies, receipt digests, and cross-layer composition interfaces.

---

## 1. Component and Package Map

Target abbreviations: `native` (MoonBit native C backend), `wasm-gc` (WebAssembly GC), `wasm` (WebAssembly linear memory, denoted `wasm-linear` where linear-memory confinement is mandatory), `js` (JavaScript). A dash (`—`) denotes an unsupported target; `compile-fail` denotes a compile-time rejection enforced by target-gated source lists.

### 1.1 Core Cryptographic and Visualization Libraries (`libs/`)

| Package | Directory | Module / Build System | Target Matrix (`native` / `wasm-gc` / `wasm` / `js` / `wasm-linear`) | Primary Public Entrypoints |
| --- | --- | --- | --- | --- |
| `crypto_types` | `libs/crypto_types` | `hoskinson/agentic_crypto_types` (`moon.mod`) | `native`, `wasm-gc`, `wasm`, `js` | `Digest32`, `ProtocolErrorCode`, `TargetArch`, `KeyOperation`, `KeyPolicy`, `NonceIdentity`, `RequestIdentity`, `ProviderOutcome`, `ResourceCeiling`, `ProofReceipt`, `GoalVerdictRecord`, `TranscriptHeader` |
| `crypto_core` | `libs/crypto_core` | `hoskinson/agentic_crypto_core` (`moon.mod`) | `native`, `wasm-gc`, `wasm`, `js` | `U256`, `Choice`, `adc_u32`, `adc_u64`, `ct_eq_*`, `ct_lt_*`, `ct_ge_*`, `ct_is_zero_*`, `ct_select_*`, `ct_swap_*`, `ct_cswap_*`, `ct_lookup_u256`, `core_primitive_catalog`, `ConstantTimeGatePolicy`, `ConstantTimeEvidenceReceipt` |
| `crypto_field` | `libs/crypto_field` | `hoskinson/agentic_crypto_field` (`moon.mod`) | `native`, `wasm-gc`, `wasm`, `js` | `FpSecp256k1`, `FnSecp256k1`, `NonZeroScalarSecp256k1`, `LowSScalarSecp256k1`, `SecretScalarSecp256k1`, `FpP256`, `FnP256`, `NonZeroScalarP256`, `LowSScalarP256`, `SecretScalarP256`, `Fe9Secp256k1`, `Fe9P256`, `fe9_secp_*`, `fe9_p256_*`, `bits2int_mod_n_secp256k1`, `bits2int_mod_n_p256` |
| `crypto_codec` | `libs/crypto_codec` | `hoskinson/agentic_crypto_codec` (`moon.mod`; `sha256_hw_stub.c` on `native`) | `native`, `wasm-gc`, `wasm`, `js` | `encode_canonical`, `decode_canonical`, `canonical_digest`, `Transcript`, `decode_transcript`, `decode_ecdsa_der_strict`, `decode_ecdsa_p1363_exact`, `decode_sec1_pubkey_strict`, `classify_sec1_pubkey_strict`, `sha256_*`, `hmac_sha256_*`, `bytes_to_hex` |
| `crypto_curve` | `libs/crypto_curve` | `hoskinson/agentic_crypto_curve` (`moon.mod`; public `sfj_pub_*` stubs on `native`) | `native` (Jasmin/ARM64 accelerated), `wasm-gc`, `wasm`, `js` (portable `Fe9`) | `AffinePointSecp256k1`, `ProjectivePointSecp256k1`, `AffinePointP256`, `ProjectivePointP256`, `generator_secp256k1`, `generator_p256`, `scalar_mul_base_ct_*`, `scalar_mul_base_public_*`, `verify_linear_comb_*`, `verify_x_matches_r_*`, `verify_schnorr_r_secp256k1`, `batch_verify_ecdsa_*`, `batch_verify_schnorr_secp256k1` |
| `crypto_ecdsa` | `libs/crypto_ecdsa` | `hoskinson/agentic_crypto_ecdsa` (`moon.mod`; guarded CT vault stubs on `native`) | `native` (verify + guarded sign); `wasm-gc`, `wasm`, `js` (verify-only; signing returns `Err(ForbiddenCapability)` at runtime via target-gated `vault_managed.mbt`) | `verify_profile`, `verify_profile_typed`, `verify_profile_hex_json`, `verify_secp256k1_cip49`, `verify_secp256k1_cip49_typed`, `verify_secp256k1_bitcoin_der`, `verify_secp256k1_der`, `verify_secp256k1_p1363`, `verify_p256_der`, `verify_p256_p1363`, `verify_p256_fips_custody`, `verify_schnorr_secp256k1`, `verify_schnorr_secp256k1_bip340`, `verify_secp256k1_schnorr_cip49`, `ecrecover_secp256k1`, `ecrecover_ethereum`, `ecrecover_ethereum_65`, `GuardedSecretVault`, `EcdsaCustodySigner`, `DurableSigner`, `VolatileVerifierSigner`, `derive_nonce_lease_*`, `sign_schnorr_secp256k1_typed` |
| `crypto_ffi` | `libs/crypto_ffi` (+ `libs/crypto_ffi/ecdsa_vault`) | `hoskinson/agentic_crypto_ffi` (`moon.mod`, `preferred_target = "native"`; `csrc/mbcrypto.c`, `sfj_ct_*` stubs) | `native` only (`—` on `wasm-gc`, `wasm`, `js`) | `HmacKeyHandle`, `BorrowedByteSlice`, `with_borrowed_byte_slice`, `ScopedSecretBuffer` (`read_bytes` deleted), `with_scoped_secret`, `with_scoped_secret_strict`, `VaultHandleSecp256k1`, `VaultHandleP256`, `wipe_byte_array`, `wipe_u64_array`, `secret_arena_policy`, `key_arena_policy`, `verify_mbcrypto_source_sha256`; `ecdsa_vault::{new_strict_guarded_vault, new_durable_signer, recover_durable_signer}` |
| `crypto_jasmin` | `libs/crypto_jasmin` | `Makefile` + Jasmin `v2026.09.0` + C11 (`csrc/sf_jasmin_abi.h`, `jazz/{x86_64,aarch64}`, `gen/{x86_64,aarch64}`, `csrc/aarch64`) | `native` (`x86-64` ADX/BMI2 Jasmin + `aarch64` hybrid C11 + stock Jasmin leaves) | Public bridge: `sfj_verify_v1`, `sfj_decompress_v1`, `sfj_pub_verify_ecdsa_k1_chunk`, `sfj_pub_verify_ecdsa_p256_chunk`, `sfj_pub_verify_bip340_chunk`, `sfj_k1_pub_verify_bip340_limbs`. Vault CT bridge: `sfj_vault_ct_available`, `sfj_vault_sign_core_ct`, `sfj_sign_attempt_v1`, `sfj_vault_last_dit_posture`. Runtime probes: `sfj_cpu_has_adx_bmi2`, `sfj_cpu_has_arm_dit`, `sfj_arm_dit_enter`, `sfj_arm_dit_leave`, `sfj_dit_posture` |
| `crypto_custody` | `libs/crypto_custody` | `hoskinson/agentic_crypto_custody` (`moon.mod`; `custody_fs_stub.c` on `native`) | `native` (`FileJournalSink` + `MemoryJournalSink`); `wasm-gc`, `wasm`, `js` (`MemoryJournalSink`; POSIX sink returns `ForbiddenCapability`) | `CustodyJournal`, `DurableJournalSink`, `FileJournalSink`, `MemoryJournalSink`, `KeyProvider`, `CustodyError`, `admit_colocation`, `compute_key_material_fingerprint`, `compute_operation_intent_digest`, `canonicalize_nonce_hex` |
| `crypto_execution` | `libs/crypto_execution` | `hoskinson/agentic_crypto_execution` (`moon.mod`) | `native`, `wasm-gc`, `wasm`, `js` | `Coordinator`, `SnapshotHost`, `WorkerTicket`, `WorkerReply`, `PrecheckChunkExecutor`, `build_precheck_chunk_leases`, `public_precheck_multicore`, `advance_monotonic_counter_checked`, `canonical_slot_digest`, `compute_block_id`, `compute_receipt_root`, `compare_observables` |
| `crypto_wasm_signer` | `libs/crypto_wasm_signer` (+ `prove_kernels`, `wasm_export`) | `hoskinson/agentic_crypto_wasm_signer` (`moon.mod`, `v0.3.1`) | `wasm-linear` (`--target wasm`) and `native`; `compile-fail` on `wasm-gc` and `js` for all secret signing modules (`types.mbt` only on all 4) | Linear-memory exports (`wasm_export`): `ws_abi_version`, `ws_expected_memory_bytes`, `ws_secret_base`, `ws_secret_len`, `ws_state`, `ws_begin`, `ws_sign_once`, `ws_verify_candidate`, `ws_derive_pubkey`, `ws_keygen_secp256k1`, `ws_last_sig_len`, `ws_last_pubkey_len`, `ws_clear`. Core modules: `SigningProfile`, `wipe_bytes`, `ct_or_reduce_slice` |
| `silverfire_ct` | `libs/silverfire_ct` | `hoskinson/silverfire_ct` (`moon.mod`) | `native` (cycle timer + `objdump` gate); portable Welch math on `wasm-gc`, `wasm`, `js` | `compute_welch_t`, `crop_p95`, `crop_percentile_cutoff`, `build_interleaved_schedule`, `classify_welch_outcome`, `evaluate_measurement_outcome`, `parse_objdump_disassembly`, `verify_objdump_scan_gate`, `verify_ecdsa_objdump_scan_gate`, `verify_shipped_signer_objdump_scan_gate`, `build_ct_receipt`, `suite_report_to_json` |
| `silverfire_cat` | `libs/silverfire_cat` | `hoskinson/silverfire_cat` (`moon.mod`) | `native`, `wasm-gc`, `wasm`, `js` | `all_atlas_presets`, `find_atlas_preset`, `export_atlas_presets_json`, `layout_diagram`, `encode_diagram_json`, `encode_svg_id_injective`, `build_svg_root_id`, `build_schnorr_forking_pullback`, `mint_pinned_repo_receipt`, `build_reading_order_outline` |
| `silverfire_mt` | `libs/silverfire_mt` (+ `cmd/selune_mcw`, `cmd/sfmt_bench`) | `hoskinson/silverfire_mt` (`moon.mod`; `csrc/sfmt_pool.c` on `native`) | `native` (`MtPool` + `selune_mcw` `posix_spawn` workers); `wasm-gc`, `wasm`, `js` (serial fallback + wire codec) | `MtPool` (`open`, `open_pinned`, `run_batch`, `cancel`, `close`, `set_verify_ok_policy`), `MtBatchConfig`, `MtOpKind`, `MtBatchReceipt`, `MtSlotVerdict`, `MtBatchError`, `WorkerOkVerifyPolicy`, `run_batch_serial`, `eval_op_chunk`, `eval_op_chunk_probabilistic_bip340`, `compute_canonical_digest`, `verify_public_tables_and_digest`, `sfmt_table_digest` |
| `silverfire_mt_web` | `libs/silverfire_mt_web` | `hoskinson/silverfire_mt_web` (`moon.mod`) | `wasm-gc`, `js`, `wasm`, `native` (zero `SharedArrayBuffer`) | `encode_chunk_request_frame`, `decode_chunk_request_frame`, `encode_chunk_response_frame`, `decode_chunk_response_frame`, `encode_batch_receipt_bytes`, `decode_batch_receipt_bytes`, `compute_canonical_digest`, `compute_first_error_slot`, `KERNEL_BUILD_TAG`, `KERNEL_TABLE_TAG` |

### 1.2 Foreign Function Interface and Language Bindings (`ffi/`, `bindings/`)

| Component | Directory | Language / Runtime | Target Scope | Primary Public Entrypoints |
| --- | --- | --- | --- | --- |
| C ABI v1 | `ffi/c` (`include/silverfire.h`, `silverfire.map`) | C11 (`libsilverfire`) | `native` (`x86_64`, `aarch64`) | 18 exported `SF_API` symbols: `sf_abi_version`, `sf_abi_layout_check`, `sf_capabilities`, `sf_context_open`, `sf_context_close`, `sf_get_build_info`, `sf_sha256`, `sf_hmac_sha256`, `sf_ecdsa_verify`, `sf_ecdsa_verify_cip49`, `sf_mt_pool_open`, `sf_mt_verify_batch`, `sf_mt_pool_cancel`, `sf_mt_pool_close`, `sf_signer_open`, `sf_signer_sign_transcript`, `sf_signer_close`, `sf_receipt_read` |
| C++20 Wrapper | `bindings/cpp` (`silverfire.hpp`) | Header-only C++20 over `silverfire.h` | `native` | `sf::Status`, `sf::VerifyOutcome`, `sf::Context`, `sf::MtPool` (move-only RAII handles, `std::span` views) |
| Rust Crate | `bindings/rust` (`silverfire`, `silverfire-sys`) | Rust FFI over `libsilverfire` | `native` | `runtime_abi_version`, `verify_abi_layout`, `Context`, `ContextConfig`, `Capabilities`, `BuildInfo`, `MtPool`, `MtPoolLimits`, `MtVerifyItem`, `MtBatchReceipt`, `Profile`, `VerifyOutcome`, `Error` |
| Haskell Package | `bindings/haskell` (`silverfire-cardano.cabal`, `src/Silverfire/Cardano/Cip49.hs`) | GHC Haskell (`ccall safe` FFI) | `native` (`+RTS -N`) | `Silverfire.Cardano.Cip49`: `sfAbiVersion`, `sfOk`, `sfErr*`, `withContext`, `withMtPool`, `SfError`, `Cip49Valid` / `Cip49InvalidSignature` / `Cip49MalformedInput` |
| TypeScript / JS Verify | `bindings/ts` (`index.mjs`, `index.d.ts`, `ecdsa_worker_verifier.mjs`) | ESM / TypeScript over `wasm-gc` Web Workers (zero SAB) | Browser / Node.js (`wasm-gc`, `js`) | `getAbiVersion`, `getWebCapabilities`, `sha256`, `sha256Hex`, `verifyEcdsa`, `verifyEcdsaCip49`, `verifyEcdsaBitcoinDer`, `verifyEcdsaSecp256k1Der`, `verifyEcdsaP256Der`, `encodeEcdsaBatchItem`, `openMtPool`, `SfStatus`, `SfVerifyOutcome`, `SfProfile`, `SilverfireError` |
| TypeScript / Browser WASM Signer | `bindings/wasm-signer` (`index.mjs`, `index.d.ts`, `src/*.mjs`) | ESM / TypeScript + Dedicated Worker + `wasm-linear` (`231,718 B`) | Browser (`wasm-linear` + WebCrypto P-256 + OPFS A/B WAL) & Node conformance | `types.mjs` (`ErrorCode`, `CustodyMode`, `IsolationPosture`), `posture.mjs`, `framing.mjs`, `channel.mjs`, `argon2id.mjs`, `envelope.mjs`, `webauthn_prf.mjs`, `opfs_wal.mjs`, `p256_custody.mjs`, `wasm_loader.mjs`, `signing_core.mjs`, `signing_worker.mjs`, `worker_controller.mjs` |

---

## 2. ABI, Wire Tags, Capability, and Error Codes

### 2.1 `silverfire_mt` (`SFMT-v1`) Framing and Opcode Wire Tags

Defined in `libs/silverfire_mt/types.mbt` and mirrored in `libs/silverfire_mt_web`.

- **Frame Header:** `SFMT_HEADER_BYTES = 32`, `SFMT_MAGIC = 0x53464D54` (`"SFMT"`), `SFMT_VERSION = 1`, `SFMT_READY_PAYLOAD_BYTES = 72`.
- **Bounds:** `MAX_FRAME_BYTES = 4,194,304` (4 MiB), `MAX_WORKERS = 32`, `MAX_CHUNK_SIZE = 256`, `DEFAULT_DEADLINE_MS = 30,000`.
- **Frame Message Types:** `MSG_READY = 1`, `MSG_CHUNK_REQ = 2`, `MSG_CHUNK_RESP = 3`, `MSG_SHUTDOWN = 4`, `MSG_ERROR = 5`.
- **Slot Verdicts:** `VERDICT_OK = 0`, `VERDICT_INVALID_SIG = 1`, `VERDICT_MALFORMED_CRYPTO = 2`, `VERDICT_NOT_LINKED_YET = 250`, `VERDICT_INVALID_ITEM = 251`.

| `MtOpKind` Variant | Wire Tag (`UInt32`) | Default Chunk Size | Verification Semantics |
| --- | ---: | ---: | --- |
| `Sha256` | `1U` | `16` (`DEFAULT_CHUNK_SIZE`) | SHA-256 digest evaluation |
| `Ed25519Verify` | `2U` | `16` | Exact Ed25519 signature verification |
| `EcdsaSecp256k1Cip49` | `3U` | `64` (`DEFAULT_ECDSA_CHUNK_SIZE`) | Exact secp256k1 CIP-49 verification (33-byte SEC 1 key, 32-byte digest, 64-byte low-S signature; chunked Montgomery batch inversion) |
| `EcdsaSecp256k1Der` | `4U` | `64` | Exact secp256k1 strict DER verification |
| `EcdsaP256Der` | `5U` | `64` | Exact NIST P-256 strict DER verification (chunked Montgomery batch inversion) |
| `ConwayUtxoPrecheck` | `6U` | `16` | Cardano Conway UTxO witness and script precheck (parallel phase 1; serial SMT commit phase 2) |
| `Bip340SchnorrVerify` | `7U` | `128` (`DEFAULT_SCHNORR_CHUNK_SIZE`) | **Default** exact BIP-340 Schnorr verification (deterministic per-item exact result) |
| `Bip340SchnorrBatchProbabilistic` | `8U` | `128` | **Opt-in** probabilistic 128-bit CSPRNG-randomized GLV multi-scalar multiplication batch verification (uniform nonzero 128-bit weights with support `2^128 - 1`, per-chunk false-accept bound `1 / (2^128 - 1)` under independent uniform weights) with automatic exact per-index serial fallback on batch rejection |

### 2.2 `sf_jasmin_abi.h` v1 Native Accelerator Contract

Defined in `libs/crypto_jasmin/csrc/sf_jasmin_abi.h` and `libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c`.

- **Fixed Struct Layouts (`_Static_assert` enforced):**
  - `struct sfj_verify_v1`: `168 B` (`abi` @ 0, `suite` @ 4, `digest_or_challenge[32]` @ 8, `public_xy_be[64]` @ 40, `sig_rs_be[64]` @ 104).
  - `struct sfj_attempt_v1`: `40 B` (`abi` @ 0, `suite` @ 4, `digest[32]` @ 8).
- **Suite IDs:** `SFJ_K1_ECDSA = 1`, `SFJ_P256_ECDSA = 2`, `SFJ_K1_BIP340 = 3`.
- **Single-Call Status Codes:** `SFJ_OK = 0`, `SFJ_INVALID = 1`, `SFJ_RETRY = 2`, `SFJ_ERROR = 3` (and `-1` from `sfj_vault_sign_core_ct` when CPU lacks required ADX/BMI2 or `HWCAP_DIT`).
- **Hardware DIT Posture Enum (`sfj_dit_posture_e`):**
  - `SFJ_DIT_UNAVAILABLE = 0`: Non-x86/non-ARM64 targets, or ARM64 when `HWCAP_DIT == 0` or live `MRS s3_3_c4_c2_5` bit-24 readback is `0`.
  - `SFJ_DIT_ASSUMED = 1`: x86-64 hosts (`sfj_dit_posture()` never reports `ENFORCED` on x86-64 because userspace lacks platform `DOITM` attestation).
  - `SFJ_DIT_ENFORCED = 2`: ARM64 hosts strictly when `HWCAP_DIT` is set and live `MRS s3_3_c4_c2_5` bit-24 readback equals `1`.
- **Chunked Batch Codes:** `SFJ_BATCH_OK = 0`, `SFJ_BATCH_INVALID_SIG = 1`, `SFJ_BATCH_MALFORMED = 2`, `SFJ_BATCH_INVALID_ITEM = 251`, `SFJ_BATCH_FALLBACK_SERIAL = 254`.

### 2.3 Guarded C11 Vault (`mbcrypto.h`) Arena, `RLIMIT_MEMLOCK` Budget, and Status Codes

Defined in `libs/crypto_ffi/csrc/mbcrypto.h`, `libs/crypto_ffi/csrc/mbcrypto.c`, and `libs/crypto_ecdsa/sign.mbt`.

#### `64 KiB` `RLIMIT_MEMLOCK` Deployment Budget and `768 B` Workspace Constraints

On 4 KiB-page hosts with default arena lock settings, all three guarded `mmap` regions pack inside a `64 KiB` `RLIMIT_MEMLOCK` deployment budget (`ulimit -l 64`, matching the legacy pre-5.16 Linux unprivileged floor; newer Linux kernels commonly default higher) regardless of initialization order:

| Guarded Region | Domain Constant | Slot Geometry | Locked Size (4 KiB Pages) | Arena Policy Flags (required mask `VAULT_REQUIRED_POLICY_FLAGS = 0x1E`; `PAGE_ALIGNED 0x01` reported, not required) |
| --- | --- | --- | ---: | --- |
| HMAC key arena | — | `256` slots × `64 B` (`MBCRYPTO_MAX_SLOTS = 256U`) | `16 KiB` | `PAGE_ALIGNED (0x01)`, `GUARD_PAGES (0x02)`, `DONTFORK (0x04)`, `DONTDUMP (0x08)`, `MLOCK_ACTIVE (0x10)` |
| General secret arena | `MBCRYPTO_DOMAIN_GENERAL = 1U` | `64` slots × `256 B` (`MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS = 64U`) | `16 KiB` | Same (`PROT_NONE` leading/trailing guard pages, `MADV_DONTFORK`, `MADV_DONTDUMP`, `mlock`) |
| ECDSA vault + signing scratch | `MBCRYPTO_DOMAIN_ECDSA_VAULT = 2U` | `64` key slots × `256 B` (`16 KiB`) + `16` scratch slots × `768 B` (`12 KiB`) | `28 KiB` | Same; `sf_sign_workspace_t` size statically asserted `== 768 B` (`MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES = 768U`) |
| **Total `mlock`ed footprint** | — | `128` total secret slots (`MBCRYPTO_SECRET_ARENA_MAX_SLOTS`) + `16` scratch slots | **`60 KiB`** | **`60 KiB <= 64 KiB` `RLIMIT_MEMLOCK` deployment budget** |

- **`sf_sign_workspace_t` (`768 B`):** Holds `d[4]`, `k[4]`, `tmp[4]` plus a 2-phase union:
  - *Phase 1 (`drbg`):* `x_be[32]`, `h1[32]`, `K[32]`, `V[32]`, `k_be[32]`, `sf_hmac_k32_scratch_t hmac` (`240 B`), software SHA-256 message schedule `uint32_t sha_w[64]` (`256 B`, zero thread-stack `alloca [64 x i32]`), `found_mask`, `accepted`. Wiped completely before Phase 2.
  - *Phase 2 (`sign`):* `k_inv[4]`, `r_m[4]`, `z_m[4]`, `acc[4]`, `s_out[4]`, `r_y[4]`, `r_calc_be[32]`, `pad_sign[448]`.
- **Scratch Slot Quarantine:** States are `MBCRYPTO_SCRATCH_FREE = 0U`, `MBCRYPTO_SCRATCH_IN_USE = 1U`, `MBCRYPTO_SCRATCH_QUARANTINED = 2U`. Any slot whose post-wipe volatile readback fails enters state `2U`, is never reissued, and returns `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED`.
- **RFC 6979 Constant-Time Retry Constants (`SF-01`):** `MBCRYPTO_RFC6979_MAX_RETRIES = 16U`, `MBCRYPTO_RFC6979_MAX_RETRY_IDX = 16U` (aliased to `MBCRYPTO_RFC6979_MAX_RETRIES`; `crypto_ecdsa::MAX_RFC6979_RETRIES = 16`). Valid retry indices span the inclusive range `0 <= retry_idx <= 16` (`17` attempts indexed `0..16`; values `> 16` return `MBCRYPTO_ERR_OUT_OF_BOUNDS` / `RETRY_LIMIT`). With `MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS = 4U`, each call executes `fixed_steps = retry_idx + 1 + 4 = retry_idx + 5` DRBG iterations (`5..21` steps). `MBCRYPTO_RFC6979_MAX_DRBG_STEPS = 128U` is the static compile-time upper bound checked via `_Static_assert((MAX_RETRY_IDX + 1U + FIXED_EXTRA_ROUNDS) <= MBCRYPTO_RFC6979_MAX_DRBG_STEPS)` in `mbcrypto.c`.
- **Allocation Policy Flags:** `MBCRYPTO_ALLOC_BEST_EFFORT = 0U`, `MBCRYPTO_ALLOC_REQUIRE_MLOCK = 1U`, `MBCRYPTO_ALLOC_STRICT_GUARDED = 3U`.
- **Secret-Read & Scrubbing Surface:** No `Bytes`-returning reader exists on `ScopedSecretBuffer` or `VaultHandle*`; `ScopedSecretBuffer::read_bytes` is deleted and Warden `WD-API-001` rejects reintroduction. `wipe_byte_array` (`mbcrypto_mbt_wipe_byte_array`) and `wipe_u64_array` (`mbcrypto_mbt_wipe_u64_array`) zero caller-held mutable scratch arrays with volatile readback.

#### Vault Status and Detail Codes (`mbcrypto_status_t { uint32_t code; uint32_t detail; }`)

| Code Constant | Value | Meaning | Key Detail Constants (`MBCRYPTO_DETAIL_*`) |
| --- | ---: | --- | --- |
| `MBCRYPTO_OK` | `0U` | Operation succeeded | `NONE = 0`, `WAITED_IN_FLIGHT = 1` |
| `MBCRYPTO_ERR_NULL_ARG` | `1U` | Null required pointer | `NULL_KEY = 2`, `NULL_OUT = 3`, `NULL_MSG = 4` |
| `MBCRYPTO_ERR_INVALID_HANDLE` | `2U` | Handle `0`, unknown token, domain mismatch, or curve mismatch | `SLOT_RANGE = 5`, `DOMAIN_MISMATCH = 28`, `INVALID_CURVE = 31` |
| `MBCRYPTO_ERR_STALE_HANDLE` | `3U` | Retired, freeing, or generation-mismatched handle | `GEN_MISMATCH = 6`, `SLOT_RETIRING = 7`, `SLOT_FREE = 8` |
| `MBCRYPTO_ERR_CAPACITY` | `4U` | Arena slots or active scopes exhausted | `SLOT_EXHAUSTED = 11`, `SCOPE_CAPACITY = 18` |
| `MBCRYPTO_ERR_INVALID_LEN` | `5U` | Buffer length violates min/max or exact-width contract | `LEN_LIMIT = 9`, `SECRET_LEN_MISMATCH = 19` |
| `MBCRYPTO_ERR_INTERNAL` | `6U` | Hard internal security, wipe, fork, mlock, entropy, or stamp failure | **`WIPE_VERIFY_FAILED = 20`**, `ARENA_INIT_FAILED = 21`, `FORKED_CHILD = 22`, `MLOCK_REQUIRED = 23`, `POLICY_REQUIRED = 24`, `INVALID_ORDER = 26`, `INVALID_SECRET = 27`, `ENTROPY_FAILED = 29`, `SHUTTING_DOWN = 30`, `ZERO_SCALAR = 32`, `SOURCE_STAMP_MISMATCH = 33`, `BACKEND_UNAVAILABLE = 34` |
| `MBCRYPTO_ERR_PANIC_CONTAINED` | `7U` | Contained FFI trap | `TRAP_CAUGHT = 10` |
| `MBCRYPTO_ERR_OUT_OF_BOUNDS` | `8U` | Slice bounds or retry bound exceeded | `NEG_OFFSET = 12`, `NEG_LEN = 13`, `OOB_SLICE = 14`, `RETRY_LIMIT = 25` |
| `MBCRYPTO_ERR_REENTRANT_CALL` | `9U` | Reentrant callback inside active scope | `REENTRY_DENIED = 15` |
| `MBCRYPTO_ERR_ESCAPED_VIEW` | `10U` | Borrowed view used after exit or on wrong thread | `VIEW_EXPIRED = 16`, `VIEW_THREAD_MISMATCH = 17` |

- **Precedence Rule for `WIPE_VERIFY_FAILED` (`20`):** `ScopedSecretBuffer::wipe_free` and `with_scoped_secret*` retain `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED` without discarding it. When both a callback error and `WIPE_VERIFY_FAILED` occur, `WIPE_VERIFY_FAILED` takes precedence and `ScopedSecretBuffer.live` reflects unverified backing erasure.

### 2.4 Custody Return Codes and `ProtocolErrorCode` Contracts

Defined in `libs/crypto_custody/custody_fs_stub.c`, `libs/crypto_custody/file_sink_native.mbt`, and `libs/crypto_types/contracts.mbt`.

#### C-Stub Return Codes; `-2` Meaning per Entrypoint (`custody_fs_stub.c`)

| C Stub Entrypoint (`custody_fs_stub.c`) | Return `0` / `>= 0` | Return `-1` | Return `-2` | Return `-3` | MoonBit `FileJournalSink` Action on `-2` |
| --- | --- | --- | --- | --- | --- |
| `custody_fs_atomic_write` | Atomic temp-write, `fsync`, `rename`, and parent dir `fsync` succeeded | Definite pre-rename failure (`tmp` unlinked) | Post-rename parent directory `fsync` failed (media visibility ambiguous) | — | Raises `CustodyError::sink_failure("ambiguous_post_rename_sync_failure:...")` and **fences the sink** |
| `custody_fs_wal_append` (via `wal_rollback_or_fence`) | `pwrite` + `fdatasync(wal_fd)` + `fstat` fingerprint succeeded | Definite pre-commit failure (0 bytes written OR `ftruncate` + `fdatasync` + `fstat` verified rollback) | Ambiguous `fdatasync`/`fstat` failure OR rollback `ftruncate`/`fdatasync`/`fstat` verification failed | — | Raises ambiguous commit failure and **fences the sink** (further signing refused until explicit reconciliation/recovery) |
| `custody_fs_acquire_flock` | Lock FD (`>= 0`) acquired via `flock(LOCK_EX \| LOCK_NB)` | Path/directory/symlink/inode error | Lock contention (`EWOULDBLOCK` / `EAGAIN`) | — | Rejects open (`ConflictDetected` / busy lock) |
| `custody_fs_check_lock_owner` / `custody_fs_verify_cache_stat` | `0`: lock owner + stat fingerprint valid (`> 0`: cache stale, reload) | FD/stat error | Forked child PID mismatch (`getpid() != owner_pid`) | Lock or directory inode mismatch | Raises `CustodyRejected(code=ForbiddenCapability, reason="file_journal_sink_forked_child_rejected")` |
| `custody_fs_file_size` | File size (`>= 0`) | Symlink, non-regular file, or I/O error | File size exceeds `CUSTODY_FS_MAX_FILE` (`16 MiB`) | `ENOENT` | Raises fail-closed sink size error |
| `custody_fs_read_file` | Bytes read (`>= 0`) | Null buffer, negative `cap`, symlink, non-regular file, short read, or I/O error | File size exceeds caller-supplied buffer capacity `cap` (separate from `CUSTODY_FS_MAX_FILE`) | `ENOENT` | Raises fail-closed sink read error |

#### `ProtocolErrorCode` Numeric Mapping (`libs/crypto_types/contracts.mbt`)

| Range | Variant | Code | Primary Enforcement Surface |
| --- | --- | ---: | --- |
| Success | `Ok` | `0` | Canonical success |
| Encoding (`1001..1006`) | `InvalidEncoding`, `TrailingBytes`, `NonMinimalLength`, `InvalidFieldOrder`, `DepthLimitExceeded`, `SizeLimitExceeded` | `1001..1006` | `crypto_codec`, `crypto_ecdsa` profile parsers |
| Custody (`2001..2006`) | `UnauthorizedOperation`, `ExportForbidden`, `StaleKeyHandle`, `RevokedKey`, `NonceAlreadyReserved`, `UnresolvedProviderOutcome` | `2001..2006` | `crypto_custody`, `EcdsaCustodySigner`, `DurableSigner` |
| Capability & Limits (`3001..3006`) | `OutOfGas`, `MemoryLimitExceeded`, `StackLimitExceeded`, `HostCallLimitExceeded`, `OutputLimitExceeded`, **`ForbiddenCapability`** | `3001..3006` | `ForbiddenCapability` (`3006`): non-native signing attempt, vault policy flags lacking the required mask (`(flags & VAULT_REQUIRED_POLICY_FLAGS) != VAULT_REQUIRED_POLICY_FLAGS`, mask `0x1E`), forked custody child, unseeded/unauthorized import, prehash escalation |
| Execution (`4001..4003`) | `StaleParent`, `StaleTicket`, `InvalidProof` | `4001..4003` | `crypto_execution`, `Coordinator`, `WorkerTicket` |
| Boundary (`5001..5002`) | `BoundaryMismatch`, `ConflictDetected` | `5001..5002` | Lock/inode mismatch (`chk == -3`), cross-boundary mismatch |

### 2.5 Linear-Memory WASM Signer ABI v1 (`crypto_wasm_signer` + `bindings/wasm-signer`)

Defined in `libs/crypto_wasm_signer/prove_kernels/kernels.mbt`, `libs/crypto_wasm_signer/types.mbt`, `libs/crypto_wasm_signer/dist/artifact_manifest.json`, `bindings/wasm-signer/src/types.mjs`, and `bindings/wasm-signer/src/signing_core.mjs`.

- **Fixed Linear Memory Geometry (`WS_EXPECTED_MEMORY_BYTES = 4,194,304`, 64 pages `min=max=64`, `shared=false`):**
  - `[0 .. 4,095]`: Reserved null guard (`ABI_NULL_GUARD_END = 4096`).
  - `[4,096 .. 12,287]`: Secret arena (`WS_SECRET_BASE = 4096`, `WS_SECRET_LEN = 8192`): secret key at `4096` (`32 B`), hedged entropy at `4128` (`256 B`), wipe sentinel at `4608` (`64 B`).
  - `[12,288 .. 16,383]`: Public I/O (`4,096 B`): `pubkey_in` @ `12288` (`65 B`), `digest_in` @ `12416` (`32 B`), `raw_sig_in` @ `12544` (`64 B`), `sig_out` @ `12672` (`128 B`), `pubkey_out` @ `12800` (`65 B`).
  - `[16,384 .. 1,064,959]`: Transcript input buffer (`1,048,576 B`).
  - `[1,064,960 .. 1,310,719]`: Reserved unused padding gap (`245,760 B`, kept strictly below `WS_HEAP_START = 1,310,720`).
  - `[1,310,720 .. 4,194,303]`: Static data segments and runtime heap (`WS_HEAP_START = 1310720`; `user_function_memory_grow_count = 0`; `runtime_growth_structurally_impossible = true`).
- **Two-Stage Wipe & Readback Contract (`signing_core.mjs`):**
  1. In-module `ws_clear()` executes WebAssembly `memory.fill(4096, 0, 8192)` over `[4,096 .. 12,287]`. Before host fallback, the host scans `[4,096 .. 12,287]` (`preFallbackSecretOr`) and raises `ERR_OMITTED_WIPE_DETECTED` if non-zero.
  2. Next, `forceHostFullMemoryClear()` locks out Wasm re-entry, overwrites all `4,194,304` bytes (`[0 .. 4,194,303]`) with zero (`fullView.fill(0)`), checks `orReduceRange(fullView, 0, 4194304) === 0` (`fullMemoryOr`, raising `ERR_CLEANUP_VERIFICATION_FAILED` if non-zero), and zeroes all tracked JS bridge buffers. (The `tail 0x40` conformance check in `bindings/wasm-signer/test/conformance.mjs` injects `0x40` at tail offsets across the `4 MiB` buffer to verify `orReduceRange` alignment/head/tail coverage.)
- **Lifecycle States:** `WS_STATE_IDLE = 0`, `WS_STATE_BEGUN = 1`, `WS_STATE_SIGNED_VERIFIED = 2`, `WS_STATE_CLEARED = 3`, `WS_STATE_FAILED = 4`.
- **Closed `SigningProfile` IDs:** `1 = P256TranscriptP1363`, `2 = P256TranscriptStrictDer`, `3 = Secp256k1TranscriptP1363`, `4 = Secp256k1TranscriptStrictDer`, `5 = Secp256k1Cip49Digest` (requires `WS_FLAG_PREHASH_CAP = 1`), `6 = Bip340Message32`.
- **Kernel Numeric Error Codes:** `WS_OK = 0`, `ERR_SINGLE_ATTEMPT_VIOLATION = -10`, `ERR_INVALID_STATE = -11`, `ERR_UNSUPPORTED_PROFILE = -12`, `ERR_INVALID_REQUEST = -13`, `ERR_KEY_MISMATCH = -14`, `ERR_UNAUTHORIZED_PREHASH = -15`, `ERR_ENTROPY_INVALID = -16`, `ERR_ZERO_COMPONENT = -17`, `ERR_VERIFY_FAILED = -18`, `ERR_ENCODING_FAILED = -19`.
- **Critical Host `ErrorCode` Strings (`bindings/wasm-signer/src/types.mjs`):**
  - `ERR_WASM_MANIFEST_MISMATCH`: Raised by `wasm_loader.mjs`, `signing_worker.mjs`, and `signing_core.mjs` on SHA-256 mismatch, unexpected WASM import/export surface, wrong `ws_abi_version`, non-fixed memory limits, or cleanup receipt digest mismatch.
  - `ERR_WASM_MEMORY_INVARIANT`: Linear-memory buffer identity or size invariant violation.
  - `ERR_OMITTED_WIPE_DETECTED` / `ERR_CLEANUP_VERIFICATION_FAILED`: Non-zero secret-arena readback after `ws_clear()` or non-zero post-clear full-memory readback.
  - `ERR_WAL_CORRUPT` / `ERR_WAL_DIVERGENT` / `ERR_WAL_REGRESSION` / `ERR_WAL_COUNTER_WRAP` / `ERR_VAULT_FENCED`: OPFS A/B WAL integrity, monotonicity, or vault fencing violations.
  - `ERR_P256_EXTRACTABLE_KEY`: WebCrypto P-256 `CryptoKey` reported `extractable === true` (rejected fail-closed).

---

## 3. CLI and Verification Gate Reference

All `./bin/selune` subcommands resolve `REPO_ROOT` automatically, set `LC_ALL=C` and `TZ=UTC`, and wrap heavy builds/proofs in a memory-capped `systemd-run --user --scope` on Linux unless `SELUNE_NO_SCOPE=1`. Unknown `./bin/selune` subcommands exit `2`. For step-by-step artifact-producing workflows (regenerating assemblies, writing benchmark receipts, and collecting CT receipts), see [`how-to-guides.md`](how-to-guides.md).

### 3.1 `./bin/selune mars check`

- **Backing Binary:** Native MoonBit MARS compiler (`libs/mars`, `mars1`; `v0.3.1` baseline ran `mars1 1.0.0` for `mars 1.0`, while `master` RC3 `28fdeb4c` ships `mars1 1.1.0` accepting both `mars 1.0` and `mars 1.1` modules, with `21/21` EARS reader conformance vectors on Linux x86-64).
- **Synopsis:**
  ```text
  ./bin/selune mars check <file.mars> [--fresh] [--exercise] [--moonprove] [--adapter NAME=PATH] [--gates DIR] [--format json]
  ```
- **Inputs & Flags:**
  - `<file.mars>`: Required single `.mars` ledger path.
  - `--fresh`: Ignore cached pin/gate artifacts and recompute from disk.
  - `--exercise`: Emit diagnostic exercise JSON output.
  - `--moonprove`: Also verify `moonprove` blocks when `--fresh` is not set.
  - `--adapter NAME=PATH`: Bind external adapter path.
  - `--gates DIR`: Override gate receipt search directory.
  - `--format json`: Emit machine-readable diagnostics JSON.
- **Exit Semantics:** `0` = zero error diagnostics (all pins, policies, and schemas valid); `1` = one or more MARS diagnostic errors; `2` = CLI usage error, missing file, or invalid arguments.

### 3.2 `./bin/selune formal verify`

- **Backing Binary:** Pure-MoonBit formal verification bridge (`libs/formal_bridge`, `selune_formal`).
- **Synopsis:**
  ```text
  ./bin/selune formal verify --manifest <manifest.json> [--replay] [--repo-root DIR] [--work-dir DIR] \
    [--lean-bin BIN] [--cbmc-bin BIN] [--clang-bin BIN] [--z3-bin BIN] [--cvc5-bin BIN] <receipt.json>
  ```
- **Inputs & Flags:**
  - `--manifest <path>`: Mandatory release manifest; receipt-only verification is rejected fail-closed.
  - `<receipt.json>`: Required formal-bridge receipt bundle (`selune.formal-bridge.v1`).
  - `--replay`: Re-execute pinned Lean 4, LLVM-IR CT, and CBMC obligations live against disk sources rather than checking hashes alone.
  - `--repo-root DIR` / `--work-dir DIR` / `--*-bin BIN`: Explicit repository root, scratch work directory, and verifier binary overrides.
- **Exit Semantics:** `0` = manifest SHA-256 matches, all production/disk hashes match, positive obligations proved, negative controls refuted (and replayed if `--replay`); `1` = rejected (missing `--manifest`, SHA-256 mismatch, failed obligation, or unrefuted negative control); `2` = invalid CLI syntax or missing flag argument.

### 3.3 `./bin/selune check-ct-digest`

- **Backing Implementation:** `cmd_check_ct_digest` / `cmd_check_ct_digest_single` in `bin/selune` (`v0.3.1` lines `1656-1810`; `cmd_check_ct_digest` on `master` `28fdeb4c`) + `libs/crypto_ffi/csrc/check_ct_asm.sh`.
- **RC3 Qualification Boundary:** Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.
- **Synopsis:**
  ```text
  ./bin/selune check-ct-digest [--root DIR] [RECEIPT_JSON ...]
  ```
- **Inputs & Exact Validation Contract:**
  - Defaults to checking all 4 dual-host CT receipts when no `RECEIPT_JSON` is supplied: `ecdsa-native-ct-receipt.json`, `ecdsa-native-ct-saturated-receipt.json`, `ecdsa-native-ct-huginn-receipt.json`, and `ecdsa-native-ct-huginn-saturated-receipt.json` under `openspec/changes/selune-ecdsa/receipts/`.
  - Always requires: (a) non-empty `tuple.source_digest` matching `^sha256:[0-9a-f]{64}$`, (b) non-empty `digest_provenance.canonical_source_files` containing `libs/crypto_ffi/csrc/mbcrypto.c` with every listed file present on disk, and (c) exact equality between the recomputed canonical SHA-256 manifest digest and `tuple.source_digest`.
  - Conditional field checks (checked only when extracted as non-empty):
    - If `digest_provenance.source_digest` is present (non-empty), it must equal `tuple.source_digest`.
    - When `jq` is available and `gate_validation.verdict` is non-empty, it must equal `"Admitted"`.
    - When `jq` is available and `objdump_scan.branch_leak_count` is non-empty, it must equal `"0"`.
    - Absent `digest_provenance.source_digest`, `gate_validation.verdict`, or `objdump_scan.branch_leak_count` fields (and the non-`jq` `awk` fallback path, which does not parse `verdict` or `objdump_leaks`) do **not** fail closed on those fields.
  - After validating all receipt digests, runs `libs/crypto_ffi/csrc/check_ct_asm.sh --source <root>/libs/crypto_ffi/csrc/mbcrypto.c`.
- **Exit Semantics:** `0` = all checked receipts pass the digest and conditional field checks and `check_ct_asm.sh` passes; `1` = missing file, malformed/mismatched `tuple.source_digest`, missing `mbcrypto.c` entry, non-empty invalid provenance/verdict/leak value, or `check_ct_asm.sh` failure.

### 3.4 `./bin/selune warden gate`

- **Backing Binary:** Pure-MoonBit process watcher (`libs/warden`, `selune_warden`).
- **Synopsis:**
  ```text
  ./bin/selune warden gate [--root DIR] [--scope all|crypto] [--strict]
  ```
- **Inputs & Verification Scope:**
  - Defaults: `--root <repo_root>`, `--scope all`.
  - Executes a live read-only audit tick covering `WD-CAG-001`..`WD-CAG-006`, negative-invariant gates (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, `WD-DRIFT-001` across the 4-pair default mirror registry in `libs/warden/checks.mbt`), MARS 64-hex pin verification across repository `.mars` ledgers, zero-Python rules, and receipt integrity; prints the Markdown gate table.
- **Exit Semantics (`gate_exit_code` in `libs/warden/report.mbt`):**
  - `0`: `critical_count == 0` and `high_count == 0` (and `medium_count == 0` when `--strict` is set).
  - `1`: `critical_count > 0`, `high_count > 0`, or (`--strict` and `medium_count > 0`).
  - `2`: Unknown subcommand, unknown flag, or invalid `--scope` value.

### 3.5 `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh`

- **Purpose:** Deterministic zero-Python 3-lane translation-unit verifier for ARMv8-A constant-time C11 units (`GCC .s`, `Clang .s`, `Clang LLVM-IR .ll`) compiled with `-std=c11 -O2 -Wall -Wextra -Werror -fno-lto -mgeneral-regs-only`.
- **Synopsis:**
  ```text
  libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh --field <c_src> <gcc_s> <clang_s> <clang_ll>
  libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh --point <c_src> <gcc_s> <clang_s> <clang_ll>
  libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh --point-c <c_src> | --point-asm <asm_file> | --point-ll <ll_file>
  libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh --neg-control <work_dir> <gcc> <clang> <cflags>
  ```
- **Verification Rules (Translation-Unit Scope Only; Grants Zero Credit Toward Linked `JasminSf018`):**
  - `--field`: Requires `mul` and `umulh` in both `.s` files; rejects conditional/indirect branches (`cbz`, `cbnz`, `tbz`, `tbnz`, `b.<cond>`, `bc.*`, `br`), integer divisions (`udiv`, `sdiv`), and LLVM-IR `br i1`/`condbr i1`/`switch`/`indirectbr`/`udiv`/`sdiv`/`urem`/`srem`.
  - `--point`: Rejects `if`, `switch`, `goto`, non-`do{}while(0)` `while`, and non-constant `for` bounds in C; rejects `cbz`/`cbnz`/`tbz`/`tbnz`/`udiv`/`sdiv`/`br` in assembly; allows only `bne`/`b.ne` forward branches targeting `bl __stack_chk_fail` guarded by `__stack_chk_guard`, and backward branches matched as constant-bound loop backedges; verifies every LLVM-IR `br i1` carries `!llvm.loop` with a constant-stepped 2-incoming `phi` induction variable compared against a compile-time constant.
  - `--neg-control`: Compiles an injected `if (k[0] & 1ULL)` fixture and asserts exit `1` independently across C, GCC `.s`, Clang `.s`, and Clang `.ll`.
- **Exit Semantics:** `0` = all lanes pass; `1` = missing/empty input, forbidden instruction/branch, unverified loop backedge, grep error, or negative-control miss.

### 3.6 `examples/oracles/ecdsa/bench/run_bench.sh` (Artifact-Producing Interface)

- **Purpose:** Zero-Python 9-engine single-core benchmark and cross-verification driver (`Silverfire` across `native`, `wasm-gc`, `wasm`, `js` vs Bitcoin Core `libsecp256k1 v0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4`, `Nettle 4.0`, and Node.js `node:crypto`; versions pinned in RC benchmark receipts). For runnable reproduction steps and output handling, see [`how-to-guides.md`](how-to-guides.md).
- **Synopsis:**
  ```text
  examples/oracles/ecdsa/bench/run_bench.sh
  ```
- **Environment Inputs & Side Effects:**
  - `BENCH_BUILD_DIR`: Build output directory (script default is host-local; set explicitly).
  - `BENCH_RECEIPT_PATH`: Output JSON receipt path (default writes repository-relative `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json`).
  - `BENCH_TABLE_MD_PATH`: Generated Markdown table path (default `$BENCH_BUILD_DIR/benchmark-table.md`).
  - Mutates generated fixture headers and build outputs; runs `25` timed batches (`6 ms` target in `c_bench.c`, `min_batch_duration_ms: 5` metadata field), Wycheproof v1 parity, and 9-engine cross-verification (`1305428567`).
- **Exit Semantics:** `0` = all builds, cross-checks, Wycheproof parity checks, and receipt writes succeed; non-zero (`set -euo pipefail`) on any build, oracle mismatch, or runtime error.

### 3.7 `sfmt_bench` (`libs/silverfire_mt/cmd/sfmt_bench`)

- **Purpose:** Native `--release` multicore scaling, cross-worker parity, and binary isolation benchmark driver for `silverfire_mt` (`selune_mcw`). For build and audit steps, see [`how-to-guides.md`](how-to-guides.md).
- **Synopsis:**
  ```text
  sfmt_bench.exe [--worker-bin <abs_path>] [--runs N] [--max-w W] [--skip-conway]
  ```
- **Inputs & Pre-Benchmark Fail-Closed Checks:**
  - `--worker-bin <abs_path>` (or env `SELUNE_MCW_BIN`): Required path to compiled `selune_mcw` executable.
  - `--runs N`: Timed runs per worker count (default `10`, median reported).
  - `--max-w W`: Maximum worker count override (default sweeps `{serial, 1, 2, 4, 8, 16[, cpu_cores]}`).
  - `--skip-conway`: Omit the 4,000-tx Cardano Conway UTxO precheck + 4-epoch SMT parity workload.
  - Before timing, `sfmt_bench` hashes `worker_bin` (SHA-256), runs KAT verification on public tables (`table_digest`), and executes `/usr/bin/nm --defined-only` (the invocation recorded in both `silverfire-mt-*-scaling.json` receipts; standalone release audits additionally check `nm -a` via `make nm-check`) asserting `forbidden_secret_matches == 0` and `literal_sign_matches == 0`.
- **Output & Exit Semantics:** Emits `schema_version: 2` JSON to stdout on exit `0`; aborts non-zero on missing binary, KAT failure, `nm` isolation failure, or any `W`-to-serial digest or Conway `final_root` mismatch.

---

## 4. Evidence Lattice (`L0`–`L3`), MARS Vocabulary, and Receipt Registry

Silverfire uses two distinct, non-upgradable classification vocabularies: the **Cryptographic Assurance Evidence Lattice (`L0`–`L3`)** (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`, `libs/formal_bridge`) and the **MARS 1.0 Checker Grades & Emitted Row Statuses** (`libs/mars/src/checker/lattice.mbt:223`, `libs/mars/src/emit/schema_check.mbt:423`). Both vocabularies are listed separately below.

### 4.1a Cryptographic Assurance Evidence Lattice (`L0`–`L3`)

| Rank | Classification | Qualifying Class | Held at `c4ebcfd` (Bound Receipts / Pins) | Non-Upgrade Constraint |
| --- | --- | --- | --- | --- |
| **`L0`** | Empirical | Unit/property tests, KATs, Wycheproof replay, multi-oracle interop, ASan/UBSan/TSan, `dudect` Welch t-tests, `objdump` disassembly scans, fuzzing, browser E2E | Wycheproof v1 strict `464/464` secp256k1 & `484/484` P-256 (`ecdsa-benchmarks*.json`); 4-target pinned oracle corpus (`1,938/1,938` Wycheproof vectors, `EvOracleReplayFourTarget` in `openspec/changes/selune-ecdsa/obligations.mars`) & `16,000/16,000` 4-oracle interop (`cag31-multi-oracle-receipt.json`, `d119ef83...09fc`); 9-engine checksum `1305428567`; `4/4` dual-host `dudect` (`bf99c7a7`) & `objdump` scan (`114` CT symbols / `31` zero-branch kernels, `0` leaks); Playwright E2E (`268fc610...b410`) & BrowserStack `6/6` (`0070bc69...8b55`); ephemeral Tribble & sanitizer runs | Empirical runs never upgrade to `L1`, `L2`, or `L3`. |
| **`L1`** | Bounded Formal | Finite-horizon protocol simulation/model checking and mutant kills, bounded `CBMC(k)`, bounded binary path exploration | Quint `0.35.0` bounded simulation & mutant kills (`ecdsa-quint-mutants-receipt.json` `4542f7d4...2803`, `CustodyWalAnchor.qnt`, `VaultSplitFfiProtocol.qnt`, `wasm_signing_custody.qnt`, `silverfire_multicore.qnt`); C11 TCB CBMC harnesses (`tools/cbmc/run_cbmc.sh`, checked to each harness's declared unwind bounds); bounded BINSEC: none held | Finite bounds never discharge unbounded safety (`L2`/`L3`). |
| **`L2`** | Implementation Deductive / Binary Exhaustive | `jasminc` Coq ITree compilation preservation (`0 Admitted`), `jasmin-ct --doit --sct`, `jasmin-checksafety`, CryptoLine, exhaustive BINSEC/Rel, total CBMC with passing unwinding assertions, LLVM-IR relational CT (`formal_bridge`), `moon prove` dual-prelude (`default` + `machine-int`) | x86-64 `jasmin-ct --doit --sct` & `jasmin-checksafety` (source level, `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`, `94603f84...1276`); ARM64 stock leaves `jasmin-ct --arch=armv8a --doit` only (`--sct` and `jasmin-checksafety` absent on ARMv8-A in `v2026.09.0`); total CBMC + Bitwuzla on the 4 ARM64 field/point harnesses (`11,753` properties in `JASMIN-MANIFEST.json`, `94603f84...1276`); LLVM-IR relational CT (`10/10` positive, `4/4` negative refuted in `formal-bridge-impl-receipt.json`, `c228a663...6818`); `moon prove` dual-prelude (`48/48` `proofs/crypto` in `proofs-crypto.{default,machine-int}.proof-receipt.json` `6f1c107a...c2e9` / `83bd1da8...e16d`, `15/15` `libs/crypto_proof_kernels` in `crypto-proof-kernels.{default,machine-int}.proof-receipt.json` `ce6e23a1...0367` / `22654829...44cf`, `14/14` `libs/cardano_ledger/kernels` in `cardano-kernels.{default,machine-int}.proof-receipt.json` `7d194e67...3caa` / `23d82fdb...60e4`); CryptoLine & exhaustive BINSEC/Rel: **none held** (`JasminSf018` open) | **x86-64 Jasmin and the ARM64 hybrid implementation rows cap at `L2` (`JasminSf025`).** Assembly-level constant-time evidence is `L0` (`objdump`, `dudect`); TU-level static checks grant zero credit toward `JasminSf018`; `JasminSf024` grants zero release credit. |
| **`L3`** | Kernel-Audited Proof | Lean `4.35.0` (`v0.3.1` baseline; `master` RC3 `28fdeb4c` pins Lean `4.36.0`) kernel-checked proofs (`0 sorry`, standard axioms `[propext, Classical.choice, Quot.sound]` only; native `bv_decide` restricted to negative-control refutations at `L2`, never `L3`) | `215` audited platform/ECDSA/WASM/Cardano model theorems (`openspec/changes/selune-ecdsa/receipts/lean-build-receipt.json` `0554ffcd...fbd1`; `spec/receipts/lean-build-receipt.json` `96ef8592...6eb5`); `4` kernel-checked `formal_bridge` bitvector theorems (`formal-bridge-impl-receipt.json`, `c228a663...6818`); `38` standalone model-level algebraic theorems (`spec/JasminSilverfireProofAudit.lean`, `bff46f99...fbd7`; model-level only, zero credit to shipped assembly) | Model proofs cover only their stated mathematical domain; hardware (`A4`) and host/browser boundaries never close at any rank. |

### 4.1b MARS 1.0 Checker Grades and Literal Emitted Status Classes

Defined in `libs/mars/src/emit/schema_check.mbt:423` and `libs/mars/src/checker/lattice.mbt:223`.

- **Literal Emitted `status` Enum (`schema_check.mbt:423`):** `open`, `owed`, `blocked`, `stale-source`, `model-proved`, `implementation-proved`, `evidence`, `assumed`, `refuted`, `recorded`.
- **Row Grade Mapping (`compute_row_evidence_level`, `lattice.mbt:223`):**

| MARS Checker Grade | Literal Emitted `status` / Lane Trigger | Scope in `mars1` |
| --- | --- | --- |
| **`L3`** | `model-proved`, `implementation-proved` | Assigned **only** to kernel-audited proof closures. |
| **`L2`** | `evidence` / proof lanes (`is_impl_proof_lane`, `lean`, `veil`, `*.moon-prove`, `*.proof-receipt`) | Covers SMT, **`moon prove`**, solver-checked, and unaudited formal-proof rows (`moon prove` is `L2` in the MARS checker). |
| **`L1`** | `evidence` (backed by `conformance`, `test`, `model-check`, `counterexample`, `simulation`, `differential`, `benchmark`, `measurement`, `ct-receipt`, `dudect`, `c-asan`, `c11-asan-canary`, `adt-compile-fail`, `architecture-diagram`, `runtime-gate`, `dual-host-scaling`) or `quint`-modeled rows | Groups empirical test, oracle replay, Quint simulation/model-check, and CT/ASan measurements inside MARS (distinct from the crypto assurance lattice, which keeps empirical evidence at `L0` and bounded formal at `L1`). |
| **`L0`** | `open`, `owed`, `blocked`, `stale-source`, `assumed`, `refuted`, `recorded` (unbacked), or any `assumption` / `NonUpgradableEvidence` row | Unbacked declarations, open gaps, and permanently open non-upgradable boundaries. |

### 4.2 Precomputed Table Geometry and Digests (`libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`)

| Table Symbol | Source File | Isolation Class | Exact Geometry and Raw Size | Reference Comparison Size | Binary SHA-256 |
| --- | --- | --- | --- | --- | --- |
| `sfj_k1_pub_g_table` | `csrc/sf_precomp_secp_pub.c` | `public_verify_only` | `w=13` odd multiples of `G` (`128 KiB`) + `phi(G).x` (`64 KiB`) = **`192 KiB`** | `1 MiB` (`libsecp256k1 v0.8.0` window 15) | `0dc32255c9394baa332887b76a323ed852e9ece576913bb53995bbc2c39b0f3c` |
| `sfj_k1_ct_comb_table` | `csrc/sf_precomp_secp_ct.c` | `secret_vault_ct` | `B=11, t=6, d=4` signed Booth comb (`352` affine points) = **`22 KiB`** | `86 KiB` (`libsecp256k1 v0.8.0` signing comb) | `3a9c17206a2795c5e0fddc0f17d1b6b6797571b4adc24b176db824ebb3a7e02d` |
| `sfj_p256_precomp_pub_table` | `csrc/sf_precomp_p256_pub.c` | `public_verify_only` | `w=13` wNAF odd multiples of `G` in Montgomery `4x64` (`2,048` points) = **`128 KiB`** | — | `797a34f26122debaad1e44632367343b23978afc117783bf3c2e78f316ee5e5e` |
| `sfj_p256_precomp_ct_table` | `csrc/sf_precomp_p256_ct.c` | `secret_vault_ct` | 2-phase `w=6` signed Booth comb (`22` rows × `32` affine Montgomery points) = **`44 KiB`** | — | `b98a1c97ba0a6a3c27ac36006e38ae872febda636da32cdb08bda5ccc7c1a6a0` |

### 4.3 Active MARS 1.0 Obligation Ledgers (7 Ledgers)

> **Current `master` RC3 status (`28fdeb4c`):** The repository tracks `34` `.mars` files (`21` starting with `mars 1.0` and `13` starting with `mars 1.1`), checked by `mars1 1.1.0`. The 7-ledger table below records the frozen `v0.3.1` Silverfire baseline.

| Ledger ID | File Path | Domain Scope | Gate Status |
| --- | --- | --- | --- |
| `mars:selune-core` | `spec/SELUNE.mars` | Platform core, worktree cells, speculative commit queue, SelûneCraft | `PASS (0 diagnostics)` |
| `mars:selune-v030` | `openspec/changes/selune-v030/obligations.mars` | Crypto execution, protocol vocabulary, Dreamscape authority | `PASS (0 diagnostics)` |
| `mars:selune-multicore` | `openspec/changes/selune-v030/verification/multicore/obligations.mars` | Safe multicore (`silverfire_mt`, `selune_mcw`) and guarded arena | `PASS (0 diagnostics)` |
| `mars:selune-ecdsa` | `openspec/changes/selune-ecdsa/obligations.mars` | Silverfire ECDSA, BIP-340 Schnorr, `SF-01`, custody, `4/4` CT receipts | `PASS (0 diagnostics)` |
| `mars:selune-cardano` | `openspec/changes/selune-cardano-ledger/obligations.mars` | Cardano Conway ledger STS and zero-drift `kernels/` | `PASS (0 diagnostics)` |
| `mars:selune-wasm-signing` | `openspec/changes/selune-wasm-signing/obligations.mars` | Linear-memory browser WASM signer, `WasmSign051`, and 4 non-upgradable host boundaries | `PASS (0 diagnostics)` |
| `mars:selune-jasmin` | `openspec/changes/selune-jasmin-silverfire/obligations.mars` | 35 EARS requirements (`JASMIN-SF-001`..`035`), `L2` cap, `A4` & Coq CT boundaries | `PASS (0 diagnostics)` |

### 4.4 Final RC `v0.3.1` Receipt Registry (Execution Source `c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`, Published at `14a7922`)

#### 6 Final RC Execution Receipts

All six file SHA-256 digests below are verified on disk in the published `v0.3.1` (`14a7922`) tree (execution source `c4ebcfd`):

| # | Receipt Path | File SHA-256 (Committed Tree) | Timestamp (UTC) | Key Bound Artifact Digests / Measurements |
| ---: | --- | --- | --- | --- |
| 1 | `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json` | `c1b61acf3453c1b3026904ab0eed553cf511f3a31f0ba971966f56465322a442` | `2026-12-02T15:30:32.556Z` | x86-64 9-engine suite; cross-engine checksum `1305428567` |
| 2 | `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` | `6d5dc6ce21f252b4b6ed86509d59584f07902ebc85304ca4926d07a91a8f522c` | `2026-12-02T15:28:28.200Z` | ARM64 9-engine suite; cross-engine checksum `1305428567` |
| 3 | `openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json` | `d97fb2e2d0498881cd5ba649e014e3354e3b3af06fc6b6e8ef364256f0f2561a` | `2026-12-02` | x86-64 `W=24`; `selune_mcw` `0c0cc2708a00c78c8cd7a501705baa6e2afff9ad0d4caf15ab159af827cdd75a`; `table_digest` `aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974`; `nm --defined-only` `0` secret symbols |
| 4 | `openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json` | `645a140c619004b65423e51e6077f3ef744481d5fede6852a3943293252f1715` | `2026-12-02` | ARM64 `W=16`; `selune_mcw` `b53d5e0504412b737fcde4c8bab54475fac8cc591252797c34874a0d12b398ac`; bit-identical `table_digest` `aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974`; `nm --defined-only` `0` secret symbols |
| 5 | `bindings/wasm-signer/dist/playwright_e2e_receipt.json` | `268fc6104288a781b9bc49a6b61e0037c8294b19f0100207bdbad2d37932b410` | `2026-12-02T15:37:40.536Z` | Local Linux Chromium `159.0.8154.6` Playwright E2E `6/6 PASS`, Node conformance `16/16 PASS` |
| 6 | `openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json` | `0070bc69d3ddbeffae9df8c505c17f9272ef69180112b2da035e22bac35b8b55` | `2026-12-02T15:35:00.776Z` | `6/6` BrowserStack desktop & mobile PASS (`90/90` locally oracle-verified); WASM (`231,718 B`) `f487f9590a2e9937022cd06f5ead7331c9a6128c829462abcf6236633d3bc1c4`; Worker bundle `9555b74d3dbec5e3a5635f4d022e34280769c4cf70e12d47c00deb003dd3a093` |

#### Final RC Measured Single-Core Head-to-Head Summary (Lower Median Bolded in Every Pair)

Ratio = `reference µs / Silverfire µs` (`> 1.00×` = Silverfire faster). Silverfire parses 33-byte SEC 1 public keys and strict DER signatures on every verify call; `libsecp256k1 v0.8.0` and OpenSSL `3.6.5` reuse pre-parsed public keys while parsing DER signatures per call, and both C signing references execute deterministic RFC 6979 in the timed path.

| Workload | x86-64 Jasmin / Ref (µs) | x86-64 Ratio | ARM64 Hybrid / Ref (µs) | ARM64 Ratio | Reference Engine |
| --- | ---: | ---: | ---: | ---: | --- |
| `secp256k1` verify | **16.13** / 17.65 | **1.09×** | **18.09** / 18.60 | **1.03×** | `libsecp256k1 v0.8.0` |
| `P-256` verify | **29.09** / 37.98 | **1.31×** | **33.84** / 38.10 | **1.13×** | OpenSSL `3.6.5` |
| `secp256k1` guarded sign | 12.99 / **12.40** | 0.95× | 19.24 / **14.19** | 0.74× | `libsecp256k1 v0.8.0` |
| `P-256` guarded sign | 15.73 / **14.81** | 0.94× | 21.54 / **14.72** | 0.68× | OpenSSL `3.6.5` |
| Durable custody (`wal.v3` + anchor + `Q` self-verify) `secp256k1` | `71.99` (`12.99 + 59.00` aggregate delta) | — | `103.81` (`19.24 + 84.57` aggregate delta) | — | Silverfire durable custody |
| Durable custody (`wal.v3` + anchor + `Q` self-verify) `P-256` | `89.40` (`15.73 + 73.67` aggregate delta) | — | `121.30` (`21.54 + 99.76` aggregate delta) | — | Silverfire durable custody |
| `BIP-340` Schnorr verify | `16.58` (`60,328/s`) | — | `18.71` (`53,458/s`) | — | Silverfire native |

#### Additional Single-Core Reference Rows (x86-64 / ARM64)

| Workload / Target | x86-64 Median (µs) | ARM64 Median (µs) | Comparator / Notes |
| --- | ---: | ---: | --- |
| `secp256k1` verify vs OpenSSL `3.6.5` | **16.13** / `157.95` (`9.79×`) | **18.09** / `158.53` (`8.76×`) | vs `libgcrypt 1.12.4`: `366.36` / `461.48`; vs `node:crypto`: `159.58` / `156.28` |
| `secp256k1` guarded sign vs OpenSSL `3.6.5` | **12.99** / `164.71` (`12.68×`) | **19.24** / `172.43` (`8.96×`) | vs `libgcrypt 1.12.4`: `225.57` / `283.26`; vs `node:crypto`: `172.25` / `191.99` |
| `P-256` verify vs `node:crypto` | **29.09** / `39.21` | **33.84** / `39.93` | vs `libgcrypt 1.12.4`: `318.28` / `387.14`; vs `Nettle 4.0`: `90.64` / `126.56` |
| `P-256` guarded sign vs `node:crypto` | `15.73` / **15.10** | `21.54` / **14.80** | vs `libgcrypt 1.12.4`: `196.86` / `243.13`; vs `Nettle 4.0`: `26.27` / `31.11` |
| Portable `secp256k1` verify (`wasm-gc` / `wasm` / `js`) | `55.50` / `62.79` / `2,640.35` | `63.06` / `77.43` / `1,903.72` | Pure MoonBit portable `Fe9` |
| Portable `P-256` verify (`wasm-gc` / `wasm` / `js`) | `109.27` / `115.50` / `6,069.00` | `130.17` / `144.01` / `4,481.12` | Pure MoonBit portable `Fe9` |
| Hash primitives (`sha256_32b` / `sha256_1kib` / `hmac_sha256_32b`) | `0.04` / `0.24` / `0.11` | `0.05` / `0.54` / `0.16` | Native hardware-accelerated SHA-256 |

#### Wycheproof v1 Strict Parity (x86-64 / ARM64; Lower Median Bolded in Every Pair)

| Suite & Subset | Silverfire x86-64 / ARM64 (ms) | Primary Comparator x86-64 / ARM64 (ms) | Secondary Comparator |
| --- | ---: | ---: | --- |
| `secp256k1` valid (`162/162` strict) | **2.69** / **2.90** | `libsecp256k1 v0.8.0`: `2.87` / `2.92` | OpenSSL `3.6.5`: `24.94` / `25.01 ms` |
| `secp256k1` full (`464/464` strict) | `4.66` / `5.08` | `libsecp256k1 v0.8.0`: **3.18** / **3.22** | OpenSSL `3.6.5`: `27.97` / `28.16 ms` (`462/464`) |
| `P-256` valid (`174/174` strict) | **5.30** / **5.83** | OpenSSL `3.6.5`: `6.61` / `6.63` | — |
| `P-256` full (`484/484` strict) | `9.47` / `10.99` | OpenSSL `3.6.5`: **7.64** / **7.69** | — |

#### Multicore `silverfire_mt` Scaling (`parity_all_w = true`, `selune_mcw` `0` Secret Symbols)

| Workload | Wire Tag | x86-64 (`W=24`) | ARM64 (`W=16`) |
| --- | ---: | --- | --- |
| Exact `secp256k1` CIP-49 (4,096 items; 1,000 items) | `3U` | **516,649/s** (`8.15×` vs `63,367/s` serial); `385,802/s` (`6.08×`) | **518,153/s** (`8.15×`); `340,599/s` (`5.36×`) |
| Exact `P-256` DER (4,096 items; 1,000 items) | `5U` | **286,854/s** (`10.41×` vs `27,538/s` serial); `208,029/s` (`7.63×`) | **268,942/s** (`9.51×`); `215,100/s` (`7.62×`) |
| Exact `BIP-340` Schnorr (default; grouped `8,192` / distinct `4,096`) | `7U` | **553,812/s** (`9.60×`) / **401,332/s** (`7.83×`) | **485,020/s** (`9.11×`) / **327,182/s** (`6.95×`) |
| Opt-in probabilistic 128-bit `BIP-340` (grouped `8,192` / distinct `4,096`) | `8U` | **1,671,495/s** (`8.91×`) / **721,126/s** (`8.02×`) | **1,239,709/s** (`7.26×`) / **645,445/s** (`7.84×`) |
| Cardano Conway 4,000-tx block | `6U` | **8,828 tx/s** (`20.24×` total / `21.11×` precheck) | **3,715 tx/s** (`10.82×` total / `11.31×` precheck) |

#### Browser Linear-Memory Wasm Signer (`231,718 B`, `6/6` BrowserStack PASS, `90/90` Oracle-Verified)

All 6 targets report COI `Y/Y`, full `4 MiB` post-clear zero readback (`OR = 0`), and `1` immutable worker fetch. CIP-49 span across all 6 targets: kernel `0.24–0.80 ms`, standby-warm E2E `9.5–21.9 ms` (`9.2–21.9 ms` across both profiles), cold E2E `16.6–48.9 ms`, persistent OPFS WAL `18.7–100.3 ms`. Local Linux Chromium `159.0.8154.6`: Playwright E2E `6/6 PASS`, Node conformance `16/16 PASS`.

| Target Environment | Kernel Span (ms) | Warm E2E (ms) | Cold E2E (ms) | Persistent OPFS WAL (ms) |
| --- | --- | --- | --- | --- |
| macOS Safari 27.0 | `0.20–0.26` (CIP-49 `0.24`, StrictDER/P1363 `0.20` = **5,000/s**) | `15.3–15.7` | `19.4–19.6` | `27.4` |
| Real iPhone 16 Pro Max (iOS 27 Safari) | `0.28–0.44` (CIP-49 `0.34`, StrictDER/P1363 `0.28` = **3,571/s**) | `21.9` | `28.1–28.4` | `32.6` |
| Real Samsung Galaxy S24 (Android Chrome) | `0.39–0.52` (CIP-49 `0.51`, StrictDER `0.39`) | `13.6–14.2` | `45.4–48.9` | `100.3` |
| Windows 11 Chrome 158 | `0.48–0.56` (CIP-49 `0.56`) | `12.5–13.0` | `44.8–66.9` | `83.1` |
| Windows 11 Edge 158 | `0.47–0.57` (CIP-49 `0.57`) | `10.8–13.2` | `31.0–34.6` | `55.8` |
| macOS Firefox 161 | `0.58–0.82` (CIP-49 `0.80`) | `9.2–9.5` | `16.6–17.0` | `18.7` |

#### 4/4 Dual-Host Constant-Time Receipts (`bf99c7a7`)

All 4 receipts on disk bind the identical `46`-file canonical `source_digest` `sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285` (`canonical_source_file_count: 46` in each receipt), scan `114` CT `objdump` symbols (`31` zero-branch kernels, `0` leaks), catch leaky controls at `|t| = 89–2,105`, and carry verdict `Admitted` (`max |t| < 4.5`) for the `v0.3.1` baseline. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

| # | Receipt Path | File SHA-256 (Committed Tree) | Host / Load Profile | `max \|t\|` | Verdict |
| ---: | --- | --- | --- | ---: | --- |
| 1 | `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json` | `0d6489dd17c9d8e599622ece93d82df8d6563a782ce4cdec5dae4e319abaaa9e` | `aarch64` (`muninn`) — Idle | `3.194` | `Admitted` |
| 2 | `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json` | `06eaf8f6787d2ff17faf5c600c4019c74a273913dbd352e20da6c36961a199f8` | `aarch64` (`muninn`) — 16-Worker Saturated | `4.284` | `Admitted` |
| 3 | `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json` | `0a2992560957dac747afc11ebd53eb6c77a7131eb5876ec74342739564f5dbfa` | `x86-64` (`huginn`) — Idle | `3.607` | `Admitted` |
| 4 | `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json` | `7b58805c4a81204cffc89f035e6962621f3076c811f65ac1bcd200f2494a9bf0` | `x86-64` (`huginn`) — 16-Worker Saturated | `3.430` | `Admitted` |

### 4.5 Open Implementation / Empirical Rows vs. Permanently Open `NonUpgradableEvidence` Rows

#### Open `v0.3.2` Implementation and Empirical Follow-Up Rows (Zero Release-Proof Credit Claimed)

| MARS Row ID | Release Req | Ledger | Lane | Current Gap State |
| --- | --- | --- | --- | --- |
| `JasminSf002` | `JASMIN-SF-002` | `openspec/changes/selune-jasmin-silverfire/obligations.mars` | `native-test` | `8/9` Jasmin assembly artifacts are dual-host bit-identical; `1/9` public verify artifact (`p256_point_pub_x86_64`) is host-pinned (`e5f48125...28c2` on `aarch64`, `356e5a0f...9908` on `x86-64`). Open for `v0.3.2` until `9/9` cross-host byte parity is reached. |
| `JasminSf018` | `JASMIN-SF-018` | `openspec/changes/selune-jasmin-silverfire/obligations.mars` | `binsec` | Linked relational binary constant-time, address-independence, and erasure verification (`BINSEC/Rel`) on final release linked objects remains open for `v0.3.2` (`L2` cap; TU-level static assembly checks grant zero release credit toward `JasminSf018`). |
| `WasmSign051ScopedBrowserTiming` | `WASM-SIGN-051` | `openspec/changes/selune-wasm-signing/obligations.mars` | `ct-receipt` | Open empirical implementation follow-up row (`promotesToConstantTimeProof = false`): binds browser/Wasm timing receipts to exact artifact, runtime, and workload with a detectable leaky control (`scoped_timing.mjs`, `L0`). |

#### Permanently Open `NonUpgradableEvidence` Rows (`x-evidence.upgradable = "false"`, 6 Rows)

| MARS Row ID | Release Req | Ledger | Boundary Scope |
| --- | --- | --- | --- |
| `JasminSf023` | `JASMIN-SF-023` | `openspec/changes/selune-jasmin-silverfire/obligations.mars` | `A4` hardware operand-independent timing boundary (`Intel DOITM` / `ARMv8.4 PSTATE.DIT`); no software timing or disassembly check can close silicon timing contracts. |
| `JasminSf024` | `JASMIN-SF-024` | `openspec/changes/selune-jasmin-silverfire/obligations.mars` | Unlinked Coq constant-time preservation cone in Jasmin `v2026.09.0`; remains permanently open for its declared scope and receives zero artifact proof credit. |
| `WasmSign030BrowserTrustBoundaries` | `WASM-SIGN-030` | `openspec/changes/selune-wasm-signing/obligations.mars` | Browser/OS integrity, signer asset delivery, WebCrypto internals, WebAuthn authenticator/PRF semantics, RNG quality, storage/rollback, process placement, and fault/leakage limits. |
| `WasmSign047ProcessPlacementBoundary` | `WASM-SIGN-047` | `openspec/changes/selune-wasm-signing/obligations.mars` | Origin/COI checks do not establish OS process placement or exclude speculative cross-context leakage. |
| `WasmSign048ErasureBoundary` | `WASM-SIGN-048` | `openspec/changes/selune-wasm-signing/obligations.mars` | All-zero readback constrains observed linear memory and verified buffers only; JS/Wasm engine copies, discarded backing pages, native spills, swap, and dumps remain outside the claim. |
| `WasmSign049WholeStoreFreshnessBoundary` | `WASM-SIGN-049` | `openspec/changes/selune-wasm-signing/obligations.mars` | Whole-store snapshot restoration can roll back all local tags, generations, and keys together; freshness requires a separate external trusted authority. |

---

## 5. Component Composition Matrix

| Upstream Layer | Downstream Layer | Binding / Transport | Exact Interface Entrypoints | Isolation & Failure Contract |
| --- | --- | --- | --- | --- |
| `crypto_curve` | `crypto_jasmin` (public verify) | Native C stub (`libs/crypto_curve/sfj_pub_stub.c`, `#define SFJ_PUB_ONLY 1`) | `sfj_mbt_pub_backend_ready` → `sfj_pub_backend_ready`; `sfj_mbt_k1_pub_decompress` → `sfj_decompress_v1`; `sfj_verify_v1`, `sfj_pub_verify_ecdsa_k1_chunk`, `sfj_pub_verify_ecdsa_p256_chunk`, `sfj_pub_verify_bip340_chunk` | Links `sf_jasmin_pub_bridge.c` and public tables only (`0` secret, CT, comb, vault, or DIT symbols; checked by `nm`). Falls back to portable `Fe9` on non-native targets. |
| `crypto_ecdsa` | `crypto_ffi` → `crypto_jasmin` (CT vault sign) | Native C FFI (`libs/crypto_ecdsa/vault_native.mbt` → `ecdsa_vault_stub.c` / `libs/crypto_ffi/csrc/mbcrypto.c` → `sf_jasmin_ct_bridge.c`) | `GuardedSecretVault::open_native_strict` (`moonbit_ecdsa_vault_policy_flags`); `moonbit_ecdsa_vault_handle_alloc_strict` → `mbcrypto_vault_handle_alloc_from_bytes`; `moonbit_ecdsa_vault_handle_sign_attempt_rfc6979_ct` → `sf_ecdsa_vault_sign_attempt_rfc6979_ct` → `sfj_vault_sign_core_ct`; `sfj_k1_sign_core_ct_{x86,arm}`, `sfj_p256_sign_core_ct_{x86,arm}` | `d` and `k` stay inside `MBCRYPTO_DOMAIN_ECDSA_VAULT` (`60 KiB <= 64 KiB` deployment budget on 4 KiB-page hosts, `768 B` `sf_sign_workspace_t`). Non-native targets compile `vault_managed.mbt` and return `Err(ForbiddenCapability)`. Missing ARM64 `HWCAP_DIT` returns `-1` and falls back to guarded C11 baseline. |
| `crypto_ecdsa` | `crypto_custody` | MoonBit library import (`&DurableJournalSink`) | `EcdsaCustodySigner::new_durable` / `DurableSigner::new_durable` → `FileJournalSink` + `CustodyJournal` (`flush_to_sink`, `lookup_request`, `reconcile_unresolved`, `compact`); `custody_fs_wal_append`, `custody_fs_atomic_write`, `custody_fs_acquire_flock`, `custody_fs_verify_cache_stat` | Pre-dispatch reservation + post-dispatch keyed hash-chained `wal.v3` + monotonic `.anchor` rollback guard + `CRYPTO-Q4` stored-`Q` self-verify. Ambiguous POSIX `-2` fences sink; forked child `-2` raises `ForbiddenCapability`. |
| `crypto_execution` | `silverfire_mt` → `selune_mcw` | `PrecheckChunkExecutor::from_wire_batch_fn` → `MtPool::run_batch` → `AF_UNIX` `SOCK_STREAM` (`SFMT-v1`, FD 3) | `public_precheck_multicore`, `build_precheck_chunk_leases`, `advance_monotonic_counter_checked` → `MtPool::open_pinned` (`posix_spawn` + `exec` `selune_mcw --sfmt-fd 3 --worker-id N --parent-pid P`) → `MSG_READY` (`build_digest`, `table_digest`) → `MSG_CHUNK_REQ` / `MSG_CHUNK_RESP` | Separate address space per worker (`RLIMIT_CORE=0`, `SIGPIPE=IGN`, `SOCK_CLOEXEC`, `nm` `0` secret symbols). Slot-order canonical digest matches serial execution identically across `W=1..24`. |
| `cardano_ledger` | `silverfire_mt` → `selune_mcw` | MoonBit import (`apply_bbody_multicore`) → `MtOpKind::ConwayUtxoPrecheck` (`6U`) | Phase 1 parallel UTxO/witness precheck in `selune_mcw` (`6U`), Phase 2 serial SMT commit in host (`libs/cardano_ledger/kernels/`) | Bit-identical 4-epoch SMT `final_root` across `W=1..16` (ARM64) and `W=1..24` (x86-64). |
| `ffi/c` | `bindings/{cpp,rust,haskell}` | Shared/static C ABI v1 (`libsilverfire`, `silverfire.h`) | `sf_abi_version`, `sf_abi_layout_check`, `sf_context_open`, `sf_ecdsa_verify_cip49`, `sf_mt_pool_open`, `sf_mt_verify_batch`, `sf_signer_open`, `sf_signer_sign_transcript` | Zero MoonBit runtime state leaked to caller; opaque pointers; Haskell uses `ccall safe` + `bracket`; Rust/C++ wrap RAII handles over `sf_status_t`. |
| `silverfire_mt_web` | `bindings/ts` | ESM + `wasm-gc` Web Workers (`postMessage` transferable buffers) | `openMtPool`, `verifyEcdsa*`, `encodeEcdsaBatchItem`, `ecdsa_worker_verifier.mjs` (`try/catch` guarded `JSON.parse`) | Zero `SharedArrayBuffer`; verify-only (`SF_WEB_CAPABILITIES` excludes signing). |
| `bindings/wasm-signer` | `crypto_wasm_signer` (`wasm_export`) | Dedicated Web Worker + fixed 4 MiB `WebAssembly.Memory` (`min=max=64`) | `wasm_loader.mjs` (`assertExactWasmSurface`, SHA-256 manifest pin) → `ws_begin`, `ws_sign_once`, `ws_verify_candidate`, `ws_derive_pubkey`, `ws_keygen_secp256k1`, `ws_clear`; P-256 uses non-extractable WebCrypto + Wasm framing; OPFS A/B WAL (`opfs_wal.mjs`) | Single-attempt state machine (`0..4`), `ERR_WASM_MANIFEST_MISMATCH` on surface/hash drift, in-module `memory.fill(4096, 0, 8192)` + pre-fallback `[4,096..12,287]` check + host post-lockout full `4 MiB` zero-fill and readback (`OR = 0`). |
