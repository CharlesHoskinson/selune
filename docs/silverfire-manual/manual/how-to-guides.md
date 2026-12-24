# Silverfire How-To Guides

Goal-oriented directions for working with Silverfire (`v0.3.1`, `"Silverfire Crucible"`, release tag `14a7922`, Final RC receipts executed on source `c4ebcfd`). Each guide assumes baseline familiarity with MoonBit, POSIX build tools, and the target host language. For guided introductory lessons, see [tutorials.md](tutorials.md). For complete API signatures, wire tags, status codes, and receipt digests, see [reference.md](reference.md).

> **Current `master` RC3 status (`28fdeb4c`, `2026-12-23`):** All `v0.3.1` reproduction baselines, receipt digests, and paired Final RC medians below remain intact for the `v0.3.1` (`c4ebcfd` / `14a7922`) tag. On current `master` (`28fdeb4c`, ahead of `v0.7.0` `2026-12-12` and `silverfire-v1.1.0` `2026-12-22`), live builds pin **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`), `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules; `21/21` EARS reader conformance vectors on Linux x86-64), `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1`, `cbmc 6.11.0`, `lean 4.36.0`, `veil 2.0`, `quint 0.35.0`, `jasmin 2026.09.0`, `easycrypt 2026.10`, `binsec 0.11.3`, and `clang 23.1.3` in [`toolchain.lock`](../../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`; some architecture-specific binary pins remain `NEEDS-RUN`). See the [Silverfire dependency guide](../../SILVERFIRE-DEPENDENCIES.md) for current profile checks (`scripts/silverfire-doctor.sh`). Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. Proposed commands in the separate roadmap ([`formalism-pipeline-recommendations.md`](formalism-pipeline-recommendations.md)), such as `./bin/selune docs sync-receipts` and `./bin/selune formal quint-gate`, remain unshipped proposals.

---

## How to verify `secp256k1`, `P-256`, and `BIP-340` Schnorr across Native, `wasm-gc`, `wasm`, and `js`

This guide shows you how to verify `secp256k1` (DER and Cardano CIP-49), `P-256`, and `BIP-340` Schnorr signatures from MoonBit and confirm the public verification suites pass across `native`, `wasm-gc`, `wasm`, and `js`.

**Prerequisites:** Pinned MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, `moonbitlang/x@0.5.10` per [`toolchain.lock`](../../../toolchain.lock); `v0.3.1` tag reproduction used MoonBit 1.0 RC1) on `PATH` and Node.js `>= 22` (for executing `wasm-gc`, `wasm`, and `js` test targets).

### 1. Select the verification function for your curve and wire format

All public verification entrypoints live in `hoskinson/agentic_crypto_ecdsa` ([libs/crypto_ecdsa/pkg.generated.mbti](../../../libs/crypto_ecdsa/pkg.generated.mbti)) and have zero custody or I/O dependencies:

- **If you need Cardano Plutus V3 CIP-49 (`secp256k1`, 33-byte compressed key, caller-provided 32-byte digest, 64-byte compact `r || s`, low-S enforced):** call `verify_secp256k1_cip49_typed(pub33, digest32, sig64)` (or `verify_secp256k1_cip49`) and handle all three variants:
  - `Valid` -> Plutus `True`.
  - `InvalidSignature(reason)` -> Plutus `False` (`HighSRejected`, `ZeroComponent`, `OutOfRangeComponent`, `InfinityResult`, `VerifyEquationFailed`).
  - `MalformedInputError(detail)` -> Plutus builtin evaluation error (bad key/digest/signature length, non-compressed or off-curve key, `r >= n`, or `s >= n`).
- **If you need Bitcoin BIP-66 DER with BIP-146 low-S on `secp256k1`:** call `verify_secp256k1_bitcoin_der(pubkey, digest32, der_sig)` or `verify_profile_typed(EcdsaProfile::BitcoinDerSecp256k1, pubkey, digest32, der_sig)`.
- **If you need strict SEC 1 DER or raw P1363 without low-S rejection on `P-256` (FIPS 186-5 / ACVP):** call `verify_p256_fips_custody(pubkey, digest32, der_sig)`, `verify_p256_der(pubkey, digest32, der_sig)`, or `verify_p256_p1363(pubkey, digest32, sig64)`.
- **If you need `BIP-340` Schnorr verification (32-byte x-only public key, message bytes, 64-byte signature):** call `verify_schnorr_secp256k1(xonly_pub32, msg, sig64)` for `SchnorrVerifyOutcome`, or `verify_schnorr_secp256k1_bip340(xonly_pub32, msg, sig64)` (or `verify_secp256k1_schnorr_cip49`) when you need the 3-way `Cip49VerifyOutcome` split.

`verify_secp256k1_cip49_typed` receives the caller-provided 32-byte `digest32` verbatim without imposing a hash algorithm — hashing and preimage policy belong to the calling protocol (for Cardano Plutus V3 CIP-49, pass the script's 32-byte message hash directly; for application protocols signing raw payloads, compute the protocol-mandated 32-byte digest before calling verify):

```moonbit
fn check_cip49(
  pub33 : Bytes,
  digest32 : Bytes,
  sig64 : Bytes,
) -> Result[Bool, @agentic_crypto_ecdsa.MalformedInputDetail] {
  match @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(pub33, digest32, sig64) {
    Valid => Ok(true)
    InvalidSignature(_reason) => Ok(false)
    MalformedInputError(detail) => Err(detail)
  }
}

fn check_p256_der(
  p256_pub : Bytes,
  digest32 : Bytes,
  p256_der : Bytes,
) -> Result[Bool, @agentic_crypto_ecdsa.MalformedInputDetail] {
  match @agentic_crypto_ecdsa.verify_p256_der(p256_pub, digest32, p256_der).as_typed() {
    Valid => Ok(true)
    InvalidSignature(_reason) => Ok(false)
    MalformedInputError(detail) => Err(detail)
  }
}

fn check_schnorr_bip340(
  xonly_pub32 : Bytes,
  msg : Bytes,
  sig64 : Bytes,
) -> Result[Bool, @agentic_crypto_ecdsa.SchnorrMalformedDetail] {
  match @agentic_crypto_ecdsa.verify_schnorr_secp256k1(xonly_pub32, msg, sig64) {
    Valid => Ok(true)
    InvalidSignature(_reason) => Ok(false)
    MalformedInputError(detail) => Err(detail)
  }
}
```

### 2. Run verification tests across all four targets

Run the portable verification suites across `native`, `wasm-gc`, `wasm`, and `js` from `libs/crypto_ecdsa`:

```bash
export PATH="$HOME/.moon/bin:$PATH"
cd libs/crypto_ecdsa
for target in native wasm-gc wasm js; do
  moon test --target "$target" --deny-warn crypto_ecdsa_test.mbt
  moon test --target "$target" --deny-warn schnorr_ecrecover_wbtest.mbt
done
```

**Expected output & exit criteria:** Each target exits `0` with `failed: 0`. Outputs are written only to MoonBit's local `_build/` cache.

To run the workspace wrapper across `native`, `wasm-gc`, and `js` for `crypto_ecdsa`, run `./bin/selune test --all-targets crypto_ecdsa` from the repository root. To verify cross-target checksum parity (`1305428567`) across all four targets and five external engines, follow [How to build, verify, and benchmark Jasmin kernels, 9-engine benchmarks, and dual-host `dudect` receipts](#how-to-build-verify-and-benchmark-jasmin-kernels-9-engine-benchmarks-and-dual-host-dudect-receipts). Refer to [reference.md](reference.md#11-core-cryptographic-and-visualization-libraries-libs), [profile-matrix.md](../../../openspec/changes/selune-ecdsa/profile-matrix.md), and [libs/crypto_ecdsa/pkg.generated.mbti](../../../libs/crypto_ecdsa/pkg.generated.mbti) for the complete profile matrix and error enum variants.

---

## How to perform guarded `mlock`ed signing and durable `wal.v3` custody signing safely

This guide shows you how to open a strict `mlock`ed signing vault, perform durable `wal.v3` + monotonic rollback-anchor custody signing on native targets, separate routine handle close from permanent revocation, and handle pre-commit errors, `WIPE_VERIFY_FAILED`, and `-2` ambiguous-commit fencing.

**Prerequisites:** Linux native target (`current_target_capability().sign_supported == true`), a persistent writable directory for the custody journal, and a deployment `RLIMIT_MEMLOCK` budget of at least `64 KiB` (`ulimit -l`) so the `60 KiB` guarded arena (on 4 KiB pages) and `768 B` `mlock`ed `sf_sign_workspace_t` can lock cleanly.

### 1. Open the strict guarded vault

Production signing runs only on `native`; `wasm`, `wasm-gc`, and `js` fail closed with `ForbiddenCapability`. Open the sealed vault via `GuardedSecretVault::open_native_strict()`:

```moonbit
let vault = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
```

If `open_native_strict()` returns `Err(ForbiddenCapability)`, inspect `secret_arena_policy()` in `hoskinson/agentic_crypto_ffi`; all four mandatory flags (`VAULT_FLAG_GUARD_PAGES | VAULT_FLAG_DONTFORK | VAULT_FLAG_DONTDUMP | VAULT_FLAG_MLOCK = 0x1EU`) must be active. Never bypass the strict constructor in production.

### 2. Open a durable `wal.v3` custody signer with rollback anchoring

- **If the rollback anchor lives in the default path inside the journal directory:** construct `DurableSigner` (or `EcdsaCustodySigner`) via `DurableSigner::new_durable(journal_dir, auth_seed32, vault~)`.
- **If you keep the external rollback anchor on a separate filesystem or mount point:** open `FileJournalSink::open_with_anchor_path(journal_dir, anchor_path)` from `hoskinson/agentic_crypto_custody` and pass it to `DurableSigner::with_journal_sink(TargetArch::Native, auth_seed32, sink, vault~)`.
- **If you must sign prehashed 32-byte digests (for example `Secp256k1Cip49`):** use `DurableSigner::new_durable_with_prehash_authority(journal_dir, auth_seed32, authority_id, vault~)`, import the key with `EcdsaKeyImportPolicy::with_prehashed()`, and mint a single-use `PrehashedSignCap` via `authorize_prehashed_cap(auth, key_handle, request_id)` for each call. Otherwise sign structured transcripts via `sign_transcript` / `sign_transcript_typed`.

```moonbit
let signer = @agentic_crypto_ecdsa.DurableSigner::new_durable(
  "/var/lib/silverfire/custody-journal",
  auth_seed32,
  vault~,
).unwrap()

let key = signer.import_secp256k1_key("node-k1", "phys-k1-01", 1L, secret_be32).unwrap()
let signed = signer.sign_transcript_typed(
  key,
  @agentic_crypto_ecdsa.EcdsaProfile::BitcoinDerSecp256k1,
  transcript,
).unwrap()
// Normal shutdown: wipe live vault slots and release flock WITHOUT revoking keys on disk.
signer.close()
```

**Separate handle close from key revocation:**

- **Routine process shutdown (`signer.close()`):** frees live guarded-vault slots in memory, clears the in-memory key table, and releases the exclusive POSIX `flock` so keys can be reloaded after restart (`libs/crypto_ecdsa/sign.mbt:2156`). `close()` discards per-slot free return codes and does **not** revoke keys in the journal.
- **Permanent key retirement or compromise (`signer.revoke_key(key)`):** durably commits `REVKEY` and key-material fingerprint revocations to disk, wipes and frees every live vault slot holding that material, and removes the key from memory so it can never be re-imported or reloaded (`libs/crypto_ecdsa/sign.mbt:3185`). Call `revoke_key(key)` only when permanently retiring or rotating out compromised material — never as part of routine shutdown.

Never share an open `DurableSigner`, `FileJournalSink`, or `GuardedSecretVault` across `fork()`; child calls fail closed with `-2` / `file_journal_sink_forked_child_rejected` and `MBCRYPTO_DETAIL_FORKED_CHILD` (`22U`).

### 3. Handle pre-commit failures, `WIPE_VERIFY_FAILED`, and `-2` ambiguous-commit fencing

Distinguish recoverable pre-commit rejections from hard-stop fencing events:

- **Definite pre-commit persistence failure** (for example `atomic_write_pre_rename_failed:*`, `file_journal_sink_closed`, `file_journal_sink_forked_child_rejected`, pre-rename rollback/divergence checks, or `IntentDigestMismatch`): `handle_flush_failure` verifies that the on-disk anchor still matches the pre-operation snapshot, restores the in-memory journal snapshot without fencing (`is_fenced() == false`), and returns the `ProtocolErrorCode` error. Inspect the returned error and fix the caller or host condition before retrying.
- **Ambiguous-commit fencing** (POSIX `-2` from `custody_fs_stub.c` on post-rename directory `fsync`, `wal.v3` `fdatasync` or rollback failure, anchor update failure after WAL/journal commit, or an unverifiable/diverged anchor readback):
  1. `FileJournalSink::is_fenced()` and `EcdsaCustodySigner::is_fenced()` immediately become `true`, and every subsequent mutation fails closed with `Err(UnresolvedProviderOutcome)`. Read `signer.fenced_reason()` (for example `wal_fdatasync_ambiguous_failure`, `anchor_commit_failed_after_wal_append`, or `journal_post_rename_sync_failed`).
  2. Do **not** overwrite or truncate `journal.v3`, `wal.v3`, or `.anchor` from stale in-memory state.
  3. Close the fenced instance (`signer.close()`), check filesystem and block-device error logs (`dmesg | grep -iE 'ext4|btrfs|xfs|nvme|i/o error'`), and reopen cleanly with `EcdsaCustodySigner::recover_from_journal(journal_dir, auth_seed32, vault~)`.
  4. Re-attach each recovered key via `reload_recovered_secp256k1_key` / `reload_recovered_p256_key` (or the `*_vault_handle` variants), which verify the persisted curve, public key, and prehash policy against disk.
  5. For any reservation promoted to `EcdsaReservationState::Unresolved(_)`, look up the reservation's `request_id` in your downstream broadcast or release log to determine whether a signature left the boundary, then issue a reconciliation credential (`issue_reconciliation_credential(operator_id)`) and call `reconcile_unresolved(reservation_key, decision, authority)`.
- **Low-level wipe verification failure (`StatusError(code=MBCRYPTO_ERR_INTERNAL, detail=MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED)`, `code = 6U`, `detail = 20U`):**
  1. Treat the host memory or arena state as compromised; do not retry signing in the same process.
  2. Confirm caller output buffers are zeroed, fence and terminate the signing worker, check kernel memory error logs (`dmesg | grep -iE 'mce|edac|memory'`), and restart in a fresh process only after clearing hardware/OS faults.
  3. Never swallow `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED` inside cleanup callbacks.
- **`CRYPTO-Q4` stored-`Q` self-verification fault (`Err(InvalidProof)`):** the signer releases zero signature bytes and latches `is_fenced() == true` (`Some("self-verify-failed")`). Follow the close-and-recover procedure above in a fresh process.

**Exit criteria:** Every signed call returns `Ok(signed)` only after `wal.v3`, `.anchor`, and stored-`Q` checks pass; recovery leaves zero `Pending` reservations and reconciles all `Unresolved(_)` entries explicitly. Refer to [reference.md](reference.md#23-guarded-c11-vault-mbcryptoh-arena-rlimit_memlock-budget-and-status-codes), [reference.md](reference.md#24-custody-return-codes-and-protocolerrorcode-contracts), [libs/crypto_ffi/pkg.generated.mbti](../../../libs/crypto_ffi/pkg.generated.mbti), and [libs/crypto_custody/pkg.generated.mbti](../../../libs/crypto_custody/pkg.generated.mbti) for full status codes and fencing contracts.

---

## How to run process-isolated multicore batch verification and audit `selune_mcw` for zero secret symbols

This guide shows you how to build and SHA-256-pin the verify-only `selune_mcw` worker binary, dispatch parallel batches choosing exact `7U` versus opt-in probabilistic `8U` `BIP-340` semantics, run the scaling benchmark, and audit the shipped worker binary for zero secret symbols.

**Prerequisites:** Linux native target, Linux UAPI headers defining `CLONE_AUTOREAP` (`scripts/silverfire-doctor.sh worker`), pinned MoonBit 1.0 RC3 ([`toolchain.lock`](../../../toolchain.lock); `v0.3.1` tag reproduction used MoonBit 1.0 RC1) on `PATH`, GNU `nm`, and `sha256sum`.

### 1. Build and SHA-256-pin the `selune_mcw` worker binary

Build the release verify-only worker binary and compute its exact SHA-256 digest:

```bash
export PATH="$HOME/.moon/bin:$PATH"
cd libs/silverfire_mt
moon build --release --target native --deny-warn cmd/selune_mcw
WORKER_BIN="$(pwd)/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
sha256sum "$WORKER_BIN"
```

Always pass an absolute path for `worker_bin`. Open the pool with `MtPool::open_pinned(cfg, expected_worker_sha256_bytes)` rather than unpinned `MtPool::open` so the parent hashes the opened executable file descriptor before spawning and rejects wrapper spoofing.

### 2. Choose exact `7U` vs explicit opt-in probabilistic `8U` and run a batch

Select `MtOpKind` according to your soundness requirement (refer to [reference.md](reference.md#21-silverfire_mt-sfmt-v1-framing-and-opcode-wire-tags) for the complete wire-tag and default chunk-size catalog):

- **For consensus-critical or zero-error-budget verification (default):** use `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, `EcdsaP256Der`, or `Bip340SchnorrVerify` (`7U`, which unconditionally sets `SFJ_BATCH_FLAG_EXACT_ONLY` so every signature is verified individually).
- **For high-throughput `BIP-340` batches when your caller explicitly accepts a `1 / (2^128 - 1)` per-chunk probability (under independent uniform nonzero 128-bit OS-CSPRNG weights) that a chunk containing an invalid signature passes:** opt in to `Bip340SchnorrBatchProbabilistic` (`8U`), which falls back to exact per-index verification on any failing chunk or CSPRNG failure.

Encode each item with `encode_verify_triple_item(pubkey, input_or_digest, signature)` and submit the batch through `MtPool`:

```moonbit
let cfg = @silverfire_mt.MtBatchConfig::default(
  workers=16,
  chunk_size=128,
  deadline_ms=30000,
  worker_bin=worker_bin_abs_path,
)
let pool = @silverfire_mt.MtPool::open_pinned(cfg, expected_sha256_bytes).unwrap()

// Exact BIP-340 (7U) — default
let exact_receipt = pool.run_batch(
  @silverfire_mt.MtOpKind::Bip340SchnorrVerify,
  items,
).unwrap()

// Opt-in probabilistic 128-bit BIP-340 (8U) — explicit caller opt-in only
let prob_receipt = pool.run_batch(
  @silverfire_mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
  items,
).unwrap()

pool.close()
```

If you need defense-in-depth against a compromised worker returning forged `VERDICT_OK` replies, pass `verify_ok_policy=SpotCheckEvery(N)` or `verify_ok_policy=FullReverify` to `run_batch` (or `set_verify_ok_policy`). Every batch merges in canonical slot order, yielding `W`-invariant `canonical_digest` and `first_error_slot`.

### 3. Run the scaling benchmark and audit `selune_mcw` for zero secret symbols

Build and run `sfmt_bench` against the exact `selune_mcw.exe` binary (`W=24` on x86-64 and `W=16` on ARM64 to match the Final RC scaling receipts):

```bash
moon build --release --target native --deny-warn cmd/sfmt_bench
./_build/native/release/build/hoskinson/silverfire_mt/cmd/sfmt_bench/sfmt_bench.exe \
  --worker-bin "$WORKER_BIN" \
  --runs 10 \
  --max-w 16
```

Replace `--max-w 16` with `--max-w 24` on x86-64 hosts. Confirm `parity_all_w` is `true` and `table_digest` equals `aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974` (bit-identical across x86-64 and ARM64). Canonical Final RC throughputs in `silverfire-mt-huginn-scaling.json` (`d97fb2e2...`, x86-64 `W=24`) / `silverfire-mt-muninn-scaling.json` (`645a140c...`, ARM64 `W=16`): exact `secp256k1` CIP-49 at 4,096 items **516,649/s** / **518,153/s**; exact `P-256` DER at 4,096 items **286,854/s** / **268,942/s**; exact `BIP-340` (`7U`) grouped 8,192 **553,812/s** / **485,020/s**; opt-in `8U` grouped 8,192 **1,671,495/s** / **1,239,709/s**.

`sfmt_bench` runs `/usr/bin/nm --defined-only` automatically before timing. To audit the complete symbol table independently (including local and debug symbols via `nm -a`) without failing open on a missing binary or `nm` error, run this guarded subshell check:

```bash
(
  set -euo pipefail
  test -x "${WORKER_BIN:?}"
  SYMS="$(nm -a "${WORKER_BIN:?}")"
  test -n "$SYMS"
  set +e
  grep -iE "ecdsacustodysigner|secretscalar|sign_prehashed|sign_raw_|sfj_sign|sign_core|sign_schnorr|mbcrypto_secret|derive__k|ed25519__sign|rfc6979|custody|comb_table|ct_comb|vault|arm_dit|dit_enter|dit_leave|dit_posture|scalar_mul_base_ct" <<<"$SYMS"
  rc=$?
  set -e
  if [ "$rc" -eq 1 ]; then
    echo "PASS: 0 forbidden secret symbols in selune_mcw"
  elif [ "$rc" -eq 0 ]; then
    echo "FAIL: forbidden secret symbol found in selune_mcw" >&2
    exit 1
  else
    echo "FAIL: grep exited with error code $rc" >&2
    exit "$rc"
  fi
)
```

**Exit criteria:** The subshell exits `0` and prints `PASS: 0 forbidden secret symbols in selune_mcw`. If any symbol matches, check link flags (`-ffunction-sections -fdata-sections -Wl,--gc-sections`) and remove any transitive import of signing or vault modules from `libs/silverfire_mt/cmd/selune_mcw/moon.pkg`. Refer to [reference.md](reference.md#37-sfmt_bench-libssilverfire_mtcmdsfmt_bench) and [libs/silverfire_mt/pkg.generated.mbti](../../../libs/silverfire_mt/pkg.generated.mbti) for all CLI flags, wire tags, and error types.

---

## How to call Silverfire from C11, C++20, Rust, TypeScript, and Haskell over the frozen FFI ABI

This guide shows you how to build `libsilverfire.so.1` / `libsilverfire.a` and call Silverfire's frozen v1.0 ABI (`SF_ABI_VERSION = 0x00010000`) from C11, C++20, Rust, and Haskell, plus how to call the separate portable TypeScript/ESM verification package (`bindings/ts/`).

**Prerequisites:** MoonBit, C11/C++20 compiler (`clang` / `clang++`), `make`, plus the target host toolchain (`cargo` for Rust, `node` and `tsc` for TypeScript, `cabal` and `ghc` for Haskell).

### 1. Build `libsilverfire` and verify its exported symbol allowlist

Build the C11 static and shared libraries (`ffi/c/build/libsilverfire.a` and `ffi/c/build/libsilverfire.so.1`) and verify that only the 18 `sf_*` ABI symbols are exported:

```bash
make -C ffi/c all check-exports
```

Build the crypto worker for the C ABI. It verifies both sets of known-answer tests and returns the crypto digest when the client requests `--crypto-ready`.

```bash
(cd libs/silverfire_mt_crypto && moon build --target native --release --frozen --deny-warn cmd/selune_mcw_crypto)
export SELUNE_MCW_BIN="$PWD/libs/silverfire_mt_crypto/_build/native/release/build/hoskinson/silverfire_mt_crypto/cmd/selune_mcw_crypto/selune_mcw_crypto.exe"
```

Run the full C11 conformance, fork-reap, ASan/UBSan, and TSan suites:

```bash
make -C ffi/c test test-asan test-tsan
```

### 2. Call from C11 (`ffi/c/include/silverfire.h`)

Check the runtime ABI layout first, populate explicit `expected_build_digest` / `expected_table_digest` pins (leaving them all-zero skips operator build pinning and uses the opened worker FD hash plus built-in table digest), and check and return on **every** `sf_status_t` error before touching `ctx` or reading `out`:

```c
#include "silverfire.h"
#include <stdint.h>
#include <string.h>

sf_status_t verify_cip49_c11(
    const char *worker_bin_path,
    const uint8_t expected_build_sha256[32],
    const uint8_t expected_table_sha256[32],
    const uint8_t pub33[33],
    const uint8_t digest32[32],
    const uint8_t sig64[64],
    sf_verify_outcome_t *out_outcome) {
  if (!worker_bin_path || !expected_build_sha256 || !expected_table_sha256 ||
      !out_outcome) {
    return SF_ERR_BAD_ARG;
  }
  *out_outcome = SF_VERIFY_MALFORMED_INPUT;

  sf_abi_layout_info_t local = sf_abi_layout_local();
  sf_status_t st = sf_abi_layout_check(&local);
  if (st != SF_OK) {
    return st;
  }

  sf_context_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.struct_size = (uint32_t)sizeof(cfg);
  cfg.abi_version = SF_ABI_VERSION;
  cfg.default_deadline_ms = SF_DEFAULT_DEADLINE_MS;
  cfg.max_frame_bytes = SF_MAX_FRAME_BYTES;
  cfg.worker_bin_path = worker_bin_path;
  memcpy(cfg.expected_build_digest, expected_build_sha256, 32U);
  memcpy(cfg.expected_table_digest, expected_table_sha256, 32U);

  sf_context_t *ctx = NULL;
  st = sf_context_open(&cfg, &ctx);
  if (st != SF_OK) {
    return st;
  }

  sf_verify_outcome_t outcome = SF_VERIFY_MALFORMED_INPUT;
  st = sf_ecdsa_verify_cip49(ctx, pub33, digest32, sig64, &outcome);
  sf_status_t close_st = sf_context_close(ctx);
  if (st != SF_OK) {
    return st;
  }
  if (close_st != SF_OK) {
    return close_st;
  }
  *out_outcome = outcome;
  return SF_OK;
}
```

If you also open an `sf_mt_pool_t` on `ctx` (`sf_mt_pool_open`), close it with `sf_mt_pool_close(pool)` before calling `sf_context_close(ctx)`. Every `sf_*` verify call pre-initializes `*out_outcome` to `SF_VERIFY_MALFORMED_INPUT` on entry and fails closed with `SF_ERR_FORKED` (`-11`) if an inherited handle is touched in a forked child.

### 3. Call from C++20 (`bindings/cpp/silverfire.hpp`)

Include the header-only RAII wrapper (`bindings/cpp/silverfire.hpp`) and link against `libsilverfire`:

```cpp
#include "silverfire.hpp"
#include <span>

sf::Context ctx = sf::Context::open(worker_bin_path);
sf::VerifyOutcome out = ctx.ecdsa_verify_cip49(pub33_span, digest32_span, sig64_span);
```

Compile and run the C++20 conformance suite using a temporary output binary:

```bash
TMP_BIN="$(mktemp)"
clang++ -std=c++20 -O2 -Wall -Wextra -Werror -Iffi/c/include -Ibindings/cpp \
  bindings/cpp/test_silverfire_cpp.cpp -Lffi/c/build -Wl,-rpath,"$(pwd)/ffi/c/build" -lsilverfire -pthread \
  -o "${TMP_BIN:?}"
"${TMP_BIN:?}"
rm -f "${TMP_BIN:?}"
```

`sf::MtPool` retains a shared control block to `sf::Context`, guaranteeing `sf_mt_pool_close` runs before `sf_context_close` even if the parent `sf::Context` is moved or destroyed first.

### 4. Call from Rust (`bindings/rust/`)

The [Rust adapter](../../../bindings/rust/README.md) builds the C library automatically. Open the crypto worker once and reuse the handle.

```rust
use silverfire::{Silverfire, Profile, VerifyOutcome};

let sf = Silverfire::open(worker_bin_path)?;
let digest = sf.sha256(message)?;
let outcome: VerifyOutcome = sf.verify(Profile::Secp256k1Cip49, &pub33, &digest, &sig64)?;
sf.close()?;
```

From the repository root, run the unit tests and live verification corpus with jq installed.

```bash
cargo test --manifest-path bindings/rust/Cargo.toml --workspace --locked --offline
bindings/rust/conformance.sh "$SELUNE_MCW_BIN"
```

### 5. Call from TypeScript / ESM (`bindings/ts/`)

Import `@silverfire/crypto` (`bindings/ts/index.mjs`). Unlike the four native bindings above, `@silverfire/crypto` does **not** link `libsilverfire.so.1`; it bundles the pure portable verification runtime and zero-`SharedArrayBuffer` worker pool (`libs/silverfire_mt_web`). It exports the shared ABI bitmask constants (including `SF_CAP_CUSTODY_SIGN = 1n << 3n` at `bindings/ts/index.mjs:28`) while leaving the `SF_CAP_CUSTODY_SIGN` bit unset in `SF_WEB_CAPABILITIES` (`SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL`) and exposing no custody signing entrypoint:

```ts
import { verifyEcdsaCip49, verifyEcdsaP256Der, openMtPool, MtOpKind } from "./bindings/ts/index.mjs";

const cip49 = verifyEcdsaCip49(pub33Hex, digest32Hex, sig64Hex);
const p256 = verifyEcdsaP256Der(p256PubHex, digest32Hex, p256DerHex);
```

Run the TypeScript conformance and strict type checks from the repository root:

```bash
node bindings/ts/test/conformance.mjs
tsc --noEmit --strict --module nodenext --moduleResolution nodenext --target es2022 bindings/ts/test/typecheck.ts
```

### 6. Call from Haskell (`bindings/haskell/`)

Import `Silverfire.Cardano.Cip49` ([bindings/haskell/src/Silverfire/Cardano/Cip49.hs](../../../bindings/haskell/src/Silverfire/Cardano/Cip49.hs)). Every foreign import uses `ccall safe` so GHC (`+RTS -N`) releases its Capability during worker IPC, and `withContext` / `withMtPool` enforce masked `bracket` cleanup:

```haskell
import Control.Monad (join)
import Data.ByteString (ByteString)
import Silverfire.Cardano.Cip49

verifyTx :: FilePath -> ByteString -> ByteString -> ByteString -> IO (Either SfError Cip49Outcome)
verifyTx workerPath pub33 dig32 sig64 =
  fmap join $
    withContext (defaultContextConfig workerPath) $ \ctx ->
      verifyEcdsaCip49 ctx pub33 dig32 sig64
```

Build the Haskell library with Cabal pointing at `ffi/c/include` and `ffi/c/build` (`silverfire-cardano.cabal` defines a `library` stanza only):

```bash
cd bindings/haskell
cabal build --extra-include-dirs=../../ffi/c/include --extra-lib-dirs=../../ffi/c/build
```

**Exit criteria:** `check-exports` reports 18 `sf_*` symbols only; C, C++, Rust, and TypeScript conformance/typecheck commands exit `0`; Cabal builds `silverfire-cardano` cleanly. Refer to [ffi/c/include/silverfire.h](../../../ffi/c/include/silverfire.h) and [reference.md](reference.md#12-foreign-function-interface-and-language-bindings-ffi-bindings) for the complete ABI specification and status codes.

---

## How to deploy the hardened linear-memory WASM signer with COOP/COEP, OPFS A/B WAL, and WebCrypto P-256

This guide shows you how to verify, serve, configure, and validate the opt-in `231,718`-byte zero-GC linear-memory browser signer (`bindings/wasm-signer`) with strict isolation headers, content-hashed immutable worker URLs, OPFS A/B WAL persistence, and WebCrypto P-256 framing.

**Prerequisites:** Node.js `>= 22`, `npm`, `tsc`, Playwright with headless Chromium for local validation, and HTTPS origin hosting with full control over HTTP response headers.

### 1. Sync and verify the pinned `231,718`-byte linear-memory WASM module

Verify the embedded production module from `bindings/wasm-signer`:

```bash
cd bindings/wasm-signer
npm run check-wasm
```

If you changed `libs/crypto_wasm_signer`, run `npm run sync-wasm` to regenerate `dist/crypto_wasm_signer.wasm`, `dist/wasm_bytes.mjs`, and `dist/wasm_manifest.json`, then re-run `npm run check-wasm` and confirm `artifactKind === "moonbit_production_wasm"`, `mutant_in_dist=false`, and exact size (`231,718 B` on `v0.3.1`, SHA-256 `f487f9590a2e9937022cd06f5ead7331c9a6128c829462abcf6236633d3bc1c4`).

### 2. Configure strict HTTP isolation headers and immutable hashed worker URLs

Serve the signer on its own dedicated origin using the exact header sets implemented in [bindings/wasm-signer/server/signer_server.mjs](../../../bindings/wasm-signer/server/signer_server.mjs):

- **Top-level signer window (`/web/signer.html`, `IsolationPosture.StrictTopLevelSigner` — required by default for approval and signing):**
  - `Cross-Origin-Opener-Policy: same-origin`
  - `Cross-Origin-Embedder-Policy: require-corp`
  - `Cross-Origin-Resource-Policy: same-origin`
  - `Origin-Agent-Cluster: ?1`
  - `Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'`
  - `Cache-Control: no-store`
- **Embedded cross-origin isolated dApp frame (`/web/frame.html`, `IsolationPosture.CrossOriginIsolatedFrame` — public handoff only by default):**
  - Keep `Cross-Origin-Embedder-Policy: require-corp`, `Origin-Agent-Cluster: ?1`, and `Cache-Control: no-store`.
  - Set `Cross-Origin-Resource-Policy: cross-origin`.
  - Replace `frame-ancestors 'none'` with an exact space-separated allowlist of trusted parent origins (never `*` or bare schemes).
- **Worker closure scripts and `.wasm` assets under `/v/<sha256_prefix>/(src|dist)/*.{mjs,wasm}`:**
  - Verify `<sha256_prefix>` matches either the file SHA-256 or the 12-asset bundle hash from `computeWorkerAssetBundleSha256()` (`9555b74d...` on `v0.3.1`); reject mismatched prefixes with HTTP `404` and reject non-canonical paths (`//`, `..`, `%2e`, `%2f`).
  - Respond with `Cross-Origin-Embedder-Policy: require-corp`, `Cross-Origin-Resource-Policy: same-origin`, `connect-src 'none'`, and `Cache-Control: public, max-age=31536000, immutable` so each worker spawn incurs at most one immutable cached fetch and uses zero `blob:` URLs.
  - For unversioned `/src/*` or `/dist/*` paths, return `Cache-Control: no-store`.

At runtime, `BrowserHardenedWasmSignerController` probes both document and worker `crossOriginIsolated`. `assertIsolatedSigningAdmitted(posture, options)` (`bindings/wasm-signer/src/posture.mjs:333`) enforces two fail-closed defaults:

1. **Default top-level signing policy:** approval and signing require `IsolationPosture.StrictTopLevelSigner` (`/web/signer.html`); `CrossOriginIsolatedFrame` is refused unless `allowFramedPublicOnly: true` is passed for framed public handoff, and `StaticPublicClient` / `Unavailable` always fail closed with `ERR_POSTURE_UNAVAILABLE`.
2. **Default custody policy:** `CustodyMode.PersistentOpfs` is the default and refuses silent downgrade to ephemeral mode (`ERR_STORAGE_FAILURE`) when OPFS `SyncAccessHandle` or Web Locks are unavailable.

### 3. Configure OPFS A/B WAL custody and WebCrypto P-256 framing

- **For persistent `secp256k1` / `BIP-340` signing across page reloads (`CustodyMode.PersistentOpfs`):**
  - Wire `OpfsDualSlotWal` over `OpfsSyncSlotBackend` inside the dedicated signing worker, backed by an `IndexedDbJournalKeyStore` HMAC key (`generateJournalMacKey`) and exclusive Web Locks serialization.
  - Ensure `signing_core.mjs` commits the `Completed` WAL record only after `ws_clear()` leaves `preFallbackSecretOr === 0` across `[0x1000..0x3000)` and host full-memory readback confirms `fullMemoryOr === 0` across all `4,194,304` bytes.
  - On restart recovery, fail closed on `ERR_WAL_CORRUPT`, `ERR_WAL_DIVERGENT`, or any `Reserved` record left by a killed worker; do not auto-retry without operator or user reconciliation.
- **For ephemeral session signing with zero OPFS writes:** pass `custodyMode: CustodyMode.EphemeralSessionMode` (`EphemeralSessionCustody`).
- **For browser `P-256` signing:**
  - Enroll keys through `enrollPersistentP256Identity` (backed by `IndexedDbP256HandleStore`), which generates a non-extractable WebCrypto `CryptoKey` (`extractable: false`, exact usages `['sign']`), verifies `exportKey`/`wrapKey` both throw, and runs a fresh-worker reopen challenge before activation.
  - Sign canonical message preimages only via `signP256PreimageWithWebCrypto` (rejecting raw-digest / prehash requests with `ERR_UNAUTHORIZED_PREHASH`) with Wasm canonical transcript framing, and revoke via `revokePersistentP256Identity` before deleting the IndexedDB handle.

### 4. Validate local suites and deployed HTTP headers before shipping

Run the local TypeScript typecheck, Node conformance, and headless Chromium E2E suites from `bindings/wasm-signer`:

```bash
npm run typecheck
npm run test:conformance
npm run test:e2e
```

Note that `npm run test:e2e` overwrites `bindings/wasm-signer/dist/playwright_e2e_receipt.json` (which is SHA-256-pinned in MARS); if you are running against a release checkout, restore the tracked copy afterward (`git checkout -- dist/playwright_e2e_receipt.json`). These local suites cover headless Chromium only; the six-environment desktop and real-phone results (macOS Safari 27.0, iPhone 16 Pro Max iOS 27 Safari, Samsung Galaxy S24 Android Chrome, Windows 11 Chrome 158 / Edge 158, macOS Firefox 161) are recorded in `openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json`.

After deploying to your origin, verify the live HTTP response headers directly:

```bash
curl -sI https://<signer-origin>/web/signer.html \
  | grep -iE '^(cross-origin-(opener|embedder|resource)-policy|origin-agent-cluster|content-security-policy|cache-control):'
```

**Exit criteria:** Local suites report `16/16` Node conformance PASS and `6/6` Chromium E2E PASS; `curl -sI` returns all six headers matching the `StrictTopLevelSigner` policy above. Document the permanently open host trust boundaries (`WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049` — process placement, erasure beyond observed linear memory, whole-store OS rollback, and browser/OS integrity, all `upgradable = false`) in your deployment security notice. Refer to [reference.md](reference.md#25-linear-memory-wasm-signer-abi-v1-crypto_wasm_signer--bindingswasm-signer), [bindings/wasm-signer/index.d.ts](../../../bindings/wasm-signer/index.d.ts), and [openspec/changes/selune-wasm-signing/obligations.mars](../../../openspec/changes/selune-wasm-signing/obligations.mars) for the complete API types and trust-boundary rows.

---

## How to build, verify, and benchmark Jasmin kernels, 9-engine benchmarks, and dual-host `dudect` receipts

This guide shows you how to regenerate and check the Jasmin `v2026.09.0` x86-64 ADX/BMI2 kernels and the ARMv8-A hybrid C kernels (with standalone stock Jasmin ARMv8-A reference leaves), reproduce the 9-engine cross-verification benchmark suite, and regenerate and verify idle and 16-worker saturated `dudect` constant-time receipts.

**Evidence levels:** Both native kernel families cap at `L2`. `JasminSf002` (cross-host byte reproducibility for `p256_point_pub.s`) and `JasminSf018` (linked relational binary CT) remain open and deferred to `v0.3.2`. `JasminSf023` and `JasminSf024` remain permanently `NonUpgradableEvidence` (`upgradable = false`). Passing every check below does not upgrade any of these rows (see [reference.md](reference.md#45-open-implementation--empirical-rows-vs-permanently-open-nonupgradableevidence-rows)).

**Prerequisites:** `jasminc` / `jasmin-ct` / `jasmin-checksafety` (`v2026.09.0`), `gcc`, `clang` (`23.1.3`), `cbmc` (`6.11.0`), `bitwuzla` (`0.11.1` on `master` RC3; `0.11.0` on `v0.3.1`), GNU `nm` and `objdump`, pinned MoonBit 1.0 RC3 ([`toolchain.lock`](../../../toolchain.lock); `v0.3.1` tag reproduction used MoonBit 1.0 RC1), Node.js `>= 22`, and C development libraries for Bitcoin Core `libsecp256k1 v0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4`, and Nettle `4.0`. On memory-constrained Linux hosts, run heavy build, benchmark, or CBMC targets under a memory cap.

### 1. Build, verify, and check reproducibility of Jasmin x86-64 and ARM64 CT kernels

Run the verification targets in [libs/crypto_jasmin/Makefile](../../../libs/crypto_jasmin/Makefile):

```bash
cd libs/crypto_jasmin

# 1. Verify local inputs and stage fresh assembly in a separate directory.
make check-local
make gen
# The strict comparison writes a fresh receipt, including on parity failure.
make repro

# 2. Verify DOIT constant-time, speculative CT (--sct), and memory safety (jasmin-checksafety)
make check-jasmin

# 3. On ARM64 hosts, run the 3-lane GCC/Clang ASM + LLVM-IR verifier + negative control
make check-ct-asm-arm64

# 4. Run CBMC + Bitwuzla over all 4 C11 field/point harnesses
make check-cbmc

# 5. Run differential field/point checks, link-isolation nm-check, and non-executable stack check
make test
```

The [Jasmin build guide](../../JASMIN-BUILD.md) describes the active inventory and how to interpret each receipt. Strict parity requires every target to match both host records and the committed assembly. The gate still reports differences.

- **To run `jasmin-ct` or `jasmin-checksafety` on a single x86-64 slice directly** (for example `sfj_k1_fp_mul`):
  ```bash
  jasmin-ct --arch=x86-64 --doit --slice=sfj_k1_fp_mul jazz/x86_64/secp256k1_fp.jazz
  jasmin-ct --arch=x86-64 --sct  --slice=sfj_k1_fp_mul jazz/x86_64/secp256k1_fp.jazz
  jasmin-checksafety --arch=x86-64 --param="sfj_k1_fp_mul>rp,ap,bp;" jazz/x86_64/secp256k1_fp.jazz
  ```
- **To run [verify_arm64_ct_asm.sh](../../../libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh) standalone on one ARM64 C translation unit:**
  ```bash
  ARM_TMP="$(mktemp -d)"
  clang -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -mgeneral-regs-only -S csrc/aarch64/secp256k1_field_ct.c -o "$ARM_TMP/k1_clang.s"
  clang -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -mgeneral-regs-only -S -emit-llvm csrc/aarch64/secp256k1_field_ct.c -o "$ARM_TMP/k1_clang.ll"
  gcc   -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -mgeneral-regs-only -S csrc/aarch64/secp256k1_field_ct.c -o "$ARM_TMP/k1_gcc.s"
  bash csrc/verify_arm64_ct_asm.sh --field \
    csrc/aarch64/secp256k1_field_ct.c \
    "$ARM_TMP/k1_gcc.s" "$ARM_TMP/k1_clang.s" "$ARM_TMP/k1_clang.ll"
  rm -rf "${ARM_TMP:?}"
  ```
  Use `--point` for `secp256k1_point_ct.c` / `p256_point_ct.c`, and `--neg-control` to confirm the verifier rejects a leaky branch mutant.

### 2. Reproduce all 9-engine benchmarks and cross-verification

**Output-location disclosure:** Setting `BENCH_BUILD_DIR` does **not** isolate all writes by itself. By default, `run_bench.mjs` writes its receipt to the tracked repo-relative path `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` (`run_bench.mjs:21-26,1017`), and `gen_wycheproof_fixtures.mjs` always regenerates two repo-relative fixture files in place (`examples/oracles/ecdsa/bench/mbt/wycheproof_corpus.mbt` and `examples/oracles/ecdsa/bench/wycheproof_corpus.h`, `gen_wycheproof_fixtures.mjs:238,307`). Override `BENCH_RECEIPT_PATH` and `BENCH_TABLE_MD_PATH` to keep the receipt and table inside a temporary build directory:

```bash
BENCH_BUILD_DIR="$(mktemp -d)"
BENCH_BUILD_DIR="$BENCH_BUILD_DIR" \
  BENCH_RECEIPT_PATH="$BENCH_BUILD_DIR/ecdsa-benchmarks.json" \
  BENCH_TABLE_MD_PATH="$BENCH_BUILD_DIR/benchmark-table.md" \
  bash examples/oracles/ecdsa/bench/run_bench.sh
```

The script regenerates the Wycheproof v1 shared fixtures, builds the C `-O3` reference harness (Bitcoin Core `libsecp256k1 v0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4` per `.toolchains.libgcrypt` in the receipt, and Nettle `4.0`), builds Silverfire across `native`, `wasm`, `wasm-gc`, and `js`, and executes `run_bench.mjs` across all **9** engines (the four Silverfire targets, the four C reference libraries, and Node.js `node:crypto`).

**Acceptance criteria:** The cross-engine self-check checksum must equal `1305428567` identically; timings vary by host. Canonical Final RC medians (Silverfire / reference in µs, lower median bolded in every pair):

- **x86-64 (`ecdsa-benchmarks-huginn.json`, `c1b61acf...`):** `secp256k1` verify **16.13** / 17.65, `P-256` verify **29.09** / 37.98, `secp256k1` guarded sign 12.99 / **12.40**, `P-256` guarded sign 15.73 / **14.81**.
- **ARM64 (`ecdsa-benchmarks.json`, `6d5dc6ce...`):** `secp256k1` verify **18.09** / 18.60, `P-256` verify **33.84** / 38.10, `secp256k1` guarded sign 19.24 / **14.19**, `P-256` guarded sign 21.54 / **14.72** (references: `libsecp256k1 v0.8.0`, OpenSSL `3.6.5`).

Clean up the temporary directory and check whether `gen_wycheproof_fixtures.mjs` modified the tracked fixture files:

```bash
rm -rf "${BENCH_BUILD_DIR:?}"
git status --short examples/oracles/ecdsa/bench/
```

### 3. Reproduce and verify dual-host idle and 16-worker saturated `dudect` receipts

1. Build the release constant-time harness in `examples/oracles/ecdsa/ct`:
   ```bash
   export PATH="$HOME/.moon/bin:$PATH"
   cd examples/oracles/ecdsa/ct
   moon build --release --target native --deny-warn
   CT_BIN="$(pwd)/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe"
   CT_OUT_DIR="$(mktemp -d)"
   ```
2. Run an **idle** receipt pinned to a quiet CPU core (do not run heavy builds or other CPU-heavy jobs concurrently):
   ```bash
   "$CT_BIN" --samples 20000 --warmup 1000 --pin-cpu 2 \
     --out "$CT_OUT_DIR/ecdsa-ct-idle.json"
   ```
   The harness refuses manual `--source-digest`, `--binary-digest`, or `--branch-*` overrides, executes `objdump -d` directly on its own executable, requires `>= 10,000` cropped samples, enforces `|t| < 4.5` on every shipped CT workload, and requires the primary leaky positive control to reach `|t| >= 10` (`POSITIVE_CONTROL_MIN_T_MILLI = 10000` in `examples/oracles/ecdsa/ct/receipt.mbt:6,230`, alongside the variable-time inversion control exceeding `|t| > 4.5`).
3. To produce a **16-worker saturated** receipt using the exact same `$CT_BIN`, run 16 live `selune_mcw` verification workers concurrently via `sfmt_bench.exe` while measuring `$CT_BIN` on a pinned core, stop the load generator cleanly, confirm zero orphan workers remain, and compare `source_digest` and `binary_digest`:
   ```bash
   WORKER_BIN="$(cd ../../../.. && pwd)/libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
   SFMT_BENCH="$(cd ../../../.. && pwd)/libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/sfmt_bench/sfmt_bench.exe"
   (
     while true; do
       "$SFMT_BENCH" --worker-bin "$WORKER_BIN" --runs 10 --max-w 16 --skip-conway >/dev/null
     done
   ) &
   SAT_PID=$!
   "$CT_BIN" --samples 20000 --warmup 1000 --pin-cpu 2 \
     --out "$CT_OUT_DIR/ecdsa-ct-saturated.json"
   kill "$SAT_PID" 2>/dev/null || true
   wait "$SAT_PID" 2>/dev/null || true
   pgrep -xc selune_mcw || true
   jq -s '.[0].tuple.source_digest == .[1].tuple.source_digest and .[0].tuple.binary_digest == .[1].tuple.binary_digest' \
     "$CT_OUT_DIR/ecdsa-ct-idle.json" "$CT_OUT_DIR/ecdsa-ct-saturated.json"
   rm -rf "${CT_OUT_DIR:?}"
   ```
   Confirm `pgrep -xc selune_mcw || true` outputs `0` and `jq` prints `true`. Canonical Final RC `max |t|` values across the four checked-in receipts (all binding `sha256:bf99c7a7...`, `0` objdump leaks across `114` CT symbols / `31` zero-branch kernels, leaky controls caught at `|t| = 89–2,105`): ARM64 idle `3.194`, ARM64 16-worker saturated `4.284`, x86-64 idle `3.607`, x86-64 16-worker saturated `3.430`.
4. Return to the repository root and validate all four checked-in dual-host receipts plus C11 assembly hygiene:
   ```bash
   cd ../../../..
   ./bin/selune check-ct-digest
   ```
   **Exit criteria:** All four `CT_DIGEST PASS` lines match `sha256:bf99c7a7...` and `CT_ASM PASS` succeeds on the `v0.3.1` baseline. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. Refer to [reference.md](reference.md#33-binselune-check-ct-digest), [reference.md](reference.md#36-examplesoraclesecdsabenchrun_benchsh-artifact-producing-interface), and [openspec/changes/selune-jasmin-silverfire/obligations.mars](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars) for exact CLI flags, receipt digests, and open rows.

---

## How to add a new cryptographic primitive to Selûne using Silverfire's 11-stage workflow

This guide shows you how to bring a new cryptographic primitive (such as `Ed25519`, `BLS12-381`, or `ML-DSA`) into Selûne using the 11-stage assurance workflow established by Silverfire. Do not open implementation code (Stage 6) until Stages 1 through 3 freeze the specification, obligation ledger, and protocol model.

**Prerequisites:** Clean repository checkout with pinned MoonBit 1.0 RC3 ([`toolchain.lock`](../../../toolchain.lock)), Lean `4.36.0`, Quint `0.35.0`, Z3 `5.5.0`, cvc5 `1.5.0`, Clang `23.1.3`, CBMC `6.11.0` + Bitwuzla `0.11.1`, and `./bin/selune` (`mars1 1.1.0`) operational (`v0.3.1` tag reproduction used MoonBit 1.0 RC1, Lean `4.35.0`, Z3 `5.3.3`, cvc5 `1.4.2`, and Bitwuzla `0.11.0`).

### Stage 1: Author the OpenSpec proposal, pinned constants, and EARS requirements

1. Create `openspec/changes/selune-<primitive>/` containing `proposal.md`, `requirements.json` (EARS rows with stable IDs), a pinned domain-parameter file (`params.json`), an explicit out-of-scope ledger (`OOS-01..`), and a multi-oracle frozen vector corpus under `examples/oracles/<primitive>/`.
2. Record the adversarial three-role design review (formal methods, cryptography, algebra) in `openspec/changes/selune-<primitive>/qa-3roles.md` before writing production code.

### Stage 2: Write the MARS 1.0 obligation ledger

(`mars1 1.1.0` on `master` RC3 `28fdeb4c` accepts both `mars 1.0` and `mars 1.1` modules; `v0.3.1` ledgers used `mars 1.0`.)

Create `openspec/changes/selune-<primitive>/obligations.mars` assigning strictly **one primary evidence lane** per atomic requirement row (`NonUpgradableEvidence`, `lean4`, `moon-prove`, `quint`, `oracle-replay`, `ct-receipt`, `lean_bv_decide`, `llvm_ct_smt`, `cbmc`):

- Record each row's evidence level (`L0`–`L3`): empirical tests, Wycheproof, fuzzing, `dudect`, and browser E2E stay `L0`; bounded Quint/CBMC models stay `L1`; Jasmin, assembly, LLVM-IR, `moon prove`, and total CBMC lanes cap at `L2`; only kernel-audited Lean 4 theorems over their stated domain reach `L3`. `NonUpgradableEvidence` rows stay `upgradable = false`; prose never raises an evidence level (see [reference.md](reference.md#41a-cryptographic-assurance-evidence-lattice-l0l3)).
- Pin every production source symbol with `code_pin "<path>" sha256 "<hex>" symbol "<sym>"`.
- Attach both a positive witness and a negative premise-drop control (`drop <hyp> <neg_id>`) to every proof row.
- Verify zero diagnostics:
  ```bash
  ./bin/selune mars check --fresh openspec/changes/selune-<primitive>/obligations.mars
  ```

### Stage 3: Build adversarial Quint protocol and POSIX/FFI glue models

Write the custody/state-machine model under `models/quint/<primitive>_custody.qnt` plus any POSIX persistence or FFI split-boundary models under `spec/` (modeled after [spec/CustodyWalAnchor.qnt](../../../spec/CustodyWalAnchor.qnt) and [spec/VaultSplitFfiProtocol.qnt](../../../spec/VaultSplitFfiProtocol.qnt)). Add one deliberate mutant per invariant and verify that every mutant violates its named invariant with a reachable counterexample trace.

### Stage 4: Prove algebraic and bitvector invariants in Lean 4

1. Add unbounded algebraic identities and non-vacuity drop checks under `spec/<primitive>_algebra_proofs.lean`, and kernel-checked `BitVec` limb/carry theorems under `libs/formal_bridge/fixtures/lean/`.
2. Register every exported theorem in [spec/ProofAudit.lean](../../../spec/ProofAudit.lean) (standard axioms `[propext, Classical.choice, Quot.sound]` only, `0 sorryAx`).
3. Pin fixture SHA-256 digests, exact Lean theorem types, and `production_sources` SHA-256 digests in [libs/formal_bridge/fixtures/release-manifest.json](../../../libs/formal_bridge/fixtures/release-manifest.json).
4. Verify with:
   ```bash
   ./bin/selune verify-lean
   ./bin/selune formal verify --manifest libs/formal_bridge/fixtures/release-manifest.json --replay openspec/changes/selune-<primitive>/receipts/formal-bridge-impl-receipt.json
   ```

### Stage 5: Add dual-prelude `moon prove` contracts

Prefer a direct `proof_enabled = true` kernel subpackage (`libs/<primitive>/kernels/`) to eliminate mirror drift. If a mirror under `proofs/crypto/` is unavoidable, register it in [scripts/gen-crypto-mirrors.sh](../../../scripts/gen-crypto-mirrors.sh) so Warden's `WD-DRIFT-001` checks parity. Prove every limb, range, length-guard, and saturation goal under both preludes:

```bash
./bin/selune prove --jobs 4 --timeout 15 <pkg>
./bin/selune prove --machine-int --jobs 4 --timeout 15 <pkg>
```

### Stage 6: Implement type-separated MoonBit packages and constant-time Jasmin/C11 kernels

1. Enforce nominal type separation (opaque secret types without `Debug`/`Eq`/hex serialization, strict target capability gating on managed runtimes, and strict `mlock`ed vault handles on native).
2. Keep public verification objects strictly separate from secret signing objects so `selune_mcw` never links signing routines or secret tables.
3. Verify x86-64 Jasmin slices with `jasmin-ct --doit --sct` and `jasmin-checksafety`, ARM64 CT translation units with [verify_arm64_ct_asm.sh](../../../libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh), and C11 vault code with [libs/crypto_ffi/csrc/check_ct_asm.sh](../../../libs/crypto_ffi/csrc/check_ct_asm.sh).

### Stage 7: Run CBMC + Bitwuzla on every C11 TCB harness

Add bounded/total C11 harnesses covering pointer safety, bounds, signed overflow, division by zero, shifts, and unwinding assertions, and run:

```bash
make -C libs/crypto_jasmin check-cbmc
./bin/selune formal cbmc
```

### Stage 8: Run Tribble fuzzing and multi-oracle / Wycheproof replay

1. Add fuzzing targets covering parser boundaries, malformed inputs, and stateful custody transitions, and run `./bin/selune tribble`.
2. Replay the frozen multi-oracle corpus and Wycheproof/standard test vectors across all four MoonBit targets (`native`, `wasm-gc`, `wasm`, `js`) and assert identical verdict digests.

### Stage 9: Collect dual-host idle and 16-worker saturated `dudect` receipts

Register all shipped secret-dependent kernels (including accelerated and fallback routes plus rejection-sampling boundaries) in `ecdsa_ct_harness` (`examples/oracles/ecdsa/ct/` or a primitive-specific CT harness), collect both idle and 16-worker saturated receipts on x86-64 and ARM64 (`|t| < 4.5` on every shipped CT workload, primary leaky positive control caught at `|t| >= 10` per `examples/oracles/ecdsa/ct/receipt.mbt:230`), and verify digests with `./bin/selune check-ct-digest`. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

### Stage 10: Run shipped-binary `objdump -d` and `nm -a` symbol audits

1. Run the built-in `objdump -d` disassembly audit on your compiled CT harness binary (confirming `objdump_ran=true` and `objdump_leaks=0`; on `v0.3.1`, `0` leaks across `114` scanned CT symbols and `31` zero-branch kernels) and inspect any newly added CT symbol directly:
   ```bash
   examples/oracles/ecdsa/ct/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe --probe-only
   objdump -d --disassemble=<ct_symbol> <target_binary>
   ```
2. Audit `selune_mcw.exe` via the guarded `nm -a` check in [How to run process-isolated multicore batch verification and audit `selune_mcw` for zero secret symbols](#how-to-run-process-isolated-multicore-batch-verification-and-audit-selune_mcw-for-zero-secret-symbols) to confirm zero secret, signing, vault, or comb symbols are linked.
3. If the primitive adds a browser linear-memory WASM path, also verify exact export allowlist equality, `WeakMap` module provenance, and `4 MiB` `OR = 0` wipe readback.

### Stage 11: Enforce permanent Warden negative-invariant and `CAG-01`..`CAG-36` gates

1. Bind every applicable gate from [CRYPTO-AUDIT-CHECKLIST.md](../../../docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md) (`CAG-01`..`CAG-36`) into `obligations.mars` (`x-cag.gate`) and register any new secret-boundary or proof-mirror checks with Warden (`WD-CAG-*`, `WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, `WD-DRIFT-001`).
2. Refresh package interfaces and run the hygiene and Warden gates before freezing:
   ```bash
   ./bin/selune mbti-refresh --check
   ./bin/selune warden tick --json
   ./bin/selune warden gate
   ./bin/selune warden gate --strict
   ./bin/selune hygiene --full
   ```
   Use `./bin/selune warden gate` (non-strict) during active development when host-only `MEDIUM` advisories (such as `/tmp` usage) are present; **`./bin/selune warden gate --strict`** is the release-freeze gate and requires `critical=0`, `high=0`, and `medium=0`.

**Exit criteria:** Every stage's artifact is SHA-256-pinned in `obligations.mars`, `./bin/selune mars check --fresh` reports `diagnostics=0 stale_sources=0`, `./bin/selune warden gate --strict` passes, and `./bin/selune hygiene --full` exits `0`. Refer to [reference.md](reference.md#4-evidence-lattice-l0l3-mars-vocabulary-and-receipt-registry), [explanation.md](explanation.md), and [CRYPTO-AUDIT-CHECKLIST.md](../../../docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md) for the complete evidence lattice, architectural rationale, and 36-gate checklist.
