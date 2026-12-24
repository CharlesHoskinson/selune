# Silverfire Tutorials

For current builds see the [Silverfire dependency guide](../../SILVERFIRE-DEPENDENCIES.md). Building the worker requires Linux headers with `CLONE_AUTOREAP`. Check them with `scripts/silverfire-doctor.sh worker` from the repository root.

These four hands-on lessons walk through Silverfire on `v0.3.1` (`"Silverfire Crucible"`, release tag at commit `14a7922`, with Final RC benchmark and browser receipts executed on source `c4ebcfd`) from a clean checkout of the repository. Follow them in order from the repository root. Every step uses concrete commands and files already in the workspace. Tutorials 1 and 4 write MoonBit build output under `_build/`, and Tutorial 2 overwrites one tracked receipt under `bindings/wasm-signer/dist/` before restoring it so later checks stay clean.

> **Current `master` RC3 status (`28fdeb4c`, `2026-12-23`):** The step-by-step transcripts, expected `selune 0.3.1` banner (`ea963b82...`), test indices, and receipt digests below reproduce the frozen `v0.3.1` tag (`14a7922`). On current `master` (`28fdeb4c`, ahead of `v0.7.0` `2026-12-12` and `silverfire-v1.1.0` `2026-12-22`), live setup pins **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`), `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules; `21/21` EARS reader conformance vectors on Linux x86-64), Lean `4.36.0`, Z3 `5.5.0`, cvc5 `1.5.0`, Bitwuzla `0.11.1`, CBMC `6.11.0`, Quint `0.35.0`, and Clang `23.1.3` in [`toolchain.lock`](../../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`; some arch-specific binary pins remain `NEEDS-RUN`). On `master` RC3, `./bin/selune --version` reports the current lock digest rather than `selune 0.3.1`, and source line numbers or `-i` test indices can differ from `v0.3.1`. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

Before starting Tutorial 1, confirm your host has these `v0.3.1` tag reproduction prerequisites (for live `master` RC3 checkouts, use the pinned versions in [`toolchain.lock`](../../../toolchain.lock) listed above):

- A Linux POSIX environment with at least `64 KiB` of `RLIMIT_MEMLOCK` (`ulimit -l`), Clang `23.1.3` (or a C11 compiler), GNU `nm`, `sha256sum`, and `jq`.
- For `v0.3.1` tag reproduction: the pinned MoonBit 1.0 RC1 toolchain (`moon 0.1.20261126`, `moonc v1.0.0-rc1+3c0520448`) installed under `$HOME/.moon/bin` (on `master` RC3 `28fdeb4c`: MoonBit 1.0 RC3 — `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonbitlang/x@0.5.10`).
- Node.js `>= 22` (tested on `v26.13.1`), `npm`, Playwright, and headless Chromium (tested on `159.0.8154.6`) for Tutorial 2.
- For `v0.3.1` tag reproduction: Lean `4.35.0`, Clang `23.1.3`, Z3 `5.3.3`, and cvc5 `1.4.2` on `PATH` for live solver replay in Tutorial 3 (on `master` RC3 `28fdeb4c`: Lean `4.36.0`, Clang `23.1.3`, Z3 `5.5.0`, cvc5 `1.5.0`).

Open a terminal at the repository root, put MoonBit on your `PATH`, and check the CLI version and checkout commit:

```bash
export PATH="$HOME/.moon/bin:$PATH"
./bin/selune --version
git rev-parse --short HEAD
```

You will see two lines starting with `selune 0.3.1` and the short commit hash (`14a7922` at the `v0.3.1` tag):

```text
selune 0.3.1 (pure-moonbit, repo=/path/to/moonbit-agentic-platform, lock=tc:sha256:ea963b821b50400d8baae74c56e76d0e992f46effd2a5faea9885e04ac8730b7)
14a7922
```

If the shell prints `moon: command not found` later in any lesson, re-run `export PATH="$HOME/.moon/bin:$PATH"` in that terminal.

---

## Tutorial 1: Your First Verified ECDSA Sign and Verify in Silverfire

In this tutorial, we will build and run `libs/crypto_ecdsa`, execute a guarded native vault signature, verify strict DER and Cardano CIP-49 signatures, and run the fault-injection test in which `CRYPTO-Q4` stored-public-key self-verification rejects a 1-bit signing fault.

### Step 1: Verify strict CIP-49 outcomes and vault posture

Move into `libs/crypto_ecdsa` and run the public-API verification test with verbose output:

```bash
cd libs/crypto_ecdsa
moon test --target native --deny-warn -v crypto_ecdsa_test.mbt
```

You will see the test binary execute and print:

```text
[hoskinson/agentic_crypto_ecdsa] test crypto_ecdsa_test.mbt:10 ("public_api_ecdsa_verify_and_sealed_vault_posture_4targets") ok
Total tests: 1, passed: 1, failed: 0.
```

Now let's inspect lines 10 to 45 of [crypto_ecdsa_test.mbt](../../../libs/crypto_ecdsa/crypto_ecdsa_test.mbt) to see what we just verified:

```bash
sed -n '10,45p' crypto_ecdsa_test.mbt
```

Notice three distinct responses from `verify_profile_hex_json("Secp256k1Cip49", ...)` in those lines:

- A valid low-S signature returns `{"outcome":"Valid","code":0,"reason":"Valid"}`.
- The high-S twin of the same signature returns `"outcome":"InvalidSignature"`, `"code":4003`, and `"reason":"HighSRejected"`.
- A truncated `"00"` public key returns `"outcome":"MalformedInputError"`, `"code":1001`, and `"reason":"MalformedPubkey33"`.

We separate `InvalidSignature` from `MalformedInputError` because Cardano Plutus V3 maps them to `False` versus a script evaluation error (see [profile-matrix.md](../../../openspec/changes/selune-ecdsa/profile-matrix.md)).

### Step 2: Run guarded native vault signing on `secp256k1` and `P-256`

Next, run the native C11 guarded-vault signing test inside `libs/crypto_ecdsa`:

```bash
moon test --target native --deny-warn -v sign_native_wbtest.mbt -i 12
```

You will see:

```text
[hoskinson/agentic_crypto_ecdsa] test sign_native_wbtest.mbt:2735 ("c11 guarded arena scalar signing (#7/#32): zero d exports during native secp256k1 and P-256 signing") ok
Total tests: 1, passed: 1, failed: 0.
```

Let's inspect lines 152 to 165 of [vault_native.mbt](../../../libs/crypto_ecdsa/vault_native.mbt) to see how `GuardedSecretVault::open_native_strict()` gates this signing path:

```bash
sed -n '152,165p' vault_native.mbt
```

Notice that `open_native_strict()` probes the live C11 arena flags and refuses to open unless `GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK` (`0x1EU`) are all active (see [explanation.md](explanation.md#rlimit_memlock-budgets-and-guarded-vault-geometry) and [reference.md](reference.md#23-guarded-c11-vault-mbcryptoh-arena-rlimit_memlock-budget-and-status-codes)).

### Step 3: Run the `CRYPTO-Q4` stored-`Q` fault-injection test

Now run the `CRYPTO-Q4` fault-injection test, which flips a single bit in `r` or `s` returned by the native constant-time signer on both `secp256k1` and `P-256`:

```bash
moon test --target native --deny-warn -v sign_native_wbtest.mbt -i 16
```

You will see:

```text
[hoskinson/agentic_crypto_ecdsa] test sign_native_wbtest.mbt:3150 ("R1-H7b (F-02) CRYPTO-Q4: accelerated sign_attempt_rfc6979_ct bit-flip in r or s caught by stored-Q self_verify and fences signer") ok
Total tests: 1, passed: 1, failed: 0.
```

Let's inspect the assertions in lines 3236 to 3252 of [sign_native_wbtest.mbt](../../../libs/crypto_ecdsa/sign_native_wbtest.mbt):

```bash
sed -n '3236,3252p' sign_native_wbtest.mbt
```

Notice two outcomes asserted when the 1-bit flip hits:

- `signer.sign_prehashed(...)` returns `Err(InvalidProof)` and releases no faulted signature bytes.
- `signer.is_fenced()` flips to `true` (`Some("self-verify-failed")`) so later calls fail closed with `Err(UnresolvedProviderOutcome)`.

We verify against the stored public key `Q` rather than recomputing `Q` from the secret scalar because a fault in `d` would otherwise verify against a corrupted public key (see [explanation.md](explanation.md#1-about-splitting-verification-vault-signing-durable-custody-and-linear-memory-webassembly)).

### Step 4: Run the full `libs/crypto_ecdsa` verification and signing suite

Return to the repository root and run the full `crypto_ecdsa` test package through the platform CLI:

```bash
cd ../..
./bin/selune test crypto_ecdsa
```

This runs both blackbox and whitebox tests across strict DER, CIP-49, `P-256`, `BIP-340` Schnorr, and guarded custody signing, finishing with `failed: 0` (and leaving MoonBit build cache under `libs/crypto_ecdsa/_build/`).

You have built and run `libs/crypto_ecdsa`, exercised `mlock`ed native vault signing, checked strict CIP-49 and DER rules on live vectors, and run the test in which `CRYPTO-Q4` stored-`Q` self-verification rejects a 1-bit signing fault before release.

---

## Tutorial 2: Signing Inside a Zero-GC Browser Worker

In this tutorial, we will verify the pinned `231,718`-byte linear-memory WebAssembly signer in `bindings/wasm-signer`, run its Node conformance suite and local Playwright Chromium end-to-end suite, inspect the `WeakMap` module provenance check and full `4 MiB` wipe readback (`OR = 0`), and restore the tracked receipt cleanly.

### Step 1: Verify the pinned `231,718`-byte WebAssembly signer artifact

Move into `bindings/wasm-signer` and verify that the embedded production WebAssembly bytes match the checked-in manifest pin:

```bash
cd bindings/wasm-signer
npm run check-wasm
```

You will see:

```text
OK: pinned Wasm matches (moonbit_production_wasm, sha256=f487f9590a2e9937022cd06f5ead7331c9a6128c829462abcf6236633d3bc1c4, mutant_in_dist=false)
```

Notice `mutant_in_dist=false`: the check confirms that no negative-control mutant binary is present in `dist/`. Let's check the exact byte length of the artifact:

```bash
wc -c dist/crypto_wasm_signer.wasm
```

You will see `231718 dist/crypto_wasm_signer.wasm`.

### Step 2: Run the 16-check Node conformance suite

Run the Node conformance suite from `bindings/wasm-signer`:

```bash
npm run test:conformance
```

The suite prints 16 `PASS` lines ending with:

```text
  PASS r7_orReduceRange_biguint64: exact alignment/head/tail handling across all offsets & 4 MiB wipe
  PASS r7_precompiled_module_and_immutable_asset_headers: module transfer isolation & exact cache-control policy
  PASS r1_m2_compiled_module_provenance_and_worker_byte_binding: reject same-surface foreign modules, missing/null/mismatched/spoofed hashes, and external worker compiledModule
==> ALL 16 Node conformance checks PASSED (0 failures)!
```

Notice those final three checks exercise the `4 MiB` wipe readback, immutable hashed worker headers, and `WeakMap` compiled-module provenance before any browser launches.

### Step 3: Inspect `WeakMap` module provenance and `4 MiB` wipe readback in source

Let's inspect lines 79 to 134 of [wasm_loader.mjs](../../../bindings/wasm-signer/src/wasm_loader.mjs):

```bash
sed -n '79,134p' src/wasm_loader.mjs
```

Notice `const VERIFIED_PINNED_MODULES = new WeakMap()` on line 84: only a `WebAssembly.Module` compiled in this realm after its cloned bytes match `WASM_SHA256` enters that registry (see [explanation.md](explanation.md#browser-origin-isolation-and-linear-memory-webassembly)).

Now inspect lines 400 to 452 of [signing_core.mjs](../../../bindings/wasm-signer/src/signing_core.mjs):

```bash
sed -n '400,452p' src/signing_core.mjs
```

Notice three checks in order: `wasm.exports.ws_clear()`, `preFallbackSecretOr` across `[0x1000..0x3000)`, then `fullMemoryOr === 0` across all `4,194,304` bytes. We check the declared secret arena before host cleanup so a broken module wipe fails closed with `ERR_OMITTED_WIPE_DETECTED` instead of being masked (see [how-to-guides.md](how-to-guides.md#how-to-deploy-the-hardened-linear-memory-wasm-signer-with-coopcoep-opfs-ab-wal-and-webcrypto-p-256)).

### Step 4: Run the local headless Chromium Playwright E2E suite and restore the receipt

Warning: `npm run test:e2e` starts four local HTTP origins, launches headless Chromium, and **overwrites the tracked receipt `bindings/wasm-signer/dist/playwright_e2e_receipt.json`**, which is pinned by SHA-256 in the MARS ledger. We will inspect the fresh receipt and then restore the pinned copy so Tutorials 3 and 4 pass all pin checks.

Run the browser end-to-end suite:

```bash
npm run test:e2e
```

When it finishes, inspect the summary and mutant-detection fields in the freshly written [playwright_e2e_receipt.json](../../../bindings/wasm-signer/dist/playwright_e2e_receipt.json):

```bash
jq '{result: .summary.result, passed: .summary.passedChecks, total: .summary.totalChecks, omitted_wipe: (.checks[] | select(.id=="live_chromium_mutants_omitted_wipe_worker_death_reuse") | .details.omittedWipeCaughtPreFallback), standby_zero_secret: (.checks[] | select(.id=="r7_standby_worker_cold_warm_cancel_and_4mib_wipe") | .details.warmStandbyZeroSecretVerified)}' dist/playwright_e2e_receipt.json
```

You will see:

```json
{
  "result": "PASS",
  "passed": 6,
  "total": 6,
  "omitted_wipe": "ERR_OMITTED_WIPE_DETECTED",
  "standby_zero_secret": true
}
```

If Playwright reports a missing module or Chromium binary, install Playwright and Chromium (`npx playwright install chromium`, or install `/usr/bin/chromium` and export `PLAYWRIGHT_MODULE` pointing to your `playwright/index.mjs`; the canonical receipt ran on Chromium `159.0.8154.6`) and re-run `npm run test:e2e`.

Now restore the pinned receipt, verify its canonical SHA-256 digest, and return to the repository root:

```bash
git checkout -- dist/playwright_e2e_receipt.json
sha256sum dist/playwright_e2e_receipt.json
cd ../..
```

You will see:

```text
268fc6104288a781b9bc49a6b61e0037c8294b19f0100207bdbad2d37932b410  dist/playwright_e2e_receipt.json
```

You have verified the `231,718`-byte linear-memory WebAssembly signer, run its 16 Node conformance checks and 6 headless Chromium E2E checks, traced `WeakMap` module provenance and `4 MiB` `OR = 0` wipe readback, and restored the pinned receipt cleanly.

---

## Tutorial 3: Following One Proof Obligation From MARS Row to Warden Gate

In this tutorial, we will follow one real Silverfire obligation — `Ecdsa003SilverfireFieldBvProof` (`SF-BV-FE9-LIMB29-BOUND`) — across the MARS 1.0 compiler, live Lean 4 proof replay, the 46-file constant-time source digest check, and the non-strict Warden gate. This obligation covers the portable MoonBit `9x29`-bit field-arithmetic model (`libs/crypto_field/fe9.mbt`) and remains `status stubbed` pending direct compiler extraction (`shipped_symbols_covered: []`); the x86-64 Jasmin and ARM64 hybrid kernels carry separate evidence capped at `L2` (see [explanation.md](explanation.md#4-about-why-l0l3-evidence-must-never-upgrade-by-rhetoric)).

### Step 1: Read the pinned MARS obligation for `libs/crypto_field/fe9.mbt`

From the repository root, print requirement `Ecdsa003SilverfireFieldBvProof` in [obligations.mars](../../../openspec/changes/selune-ecdsa/obligations.mars):

```bash
sed -n '1563,1585p' openspec/changes/selune-ecdsa/obligations.mars
```

Notice five fields in that block: `status stubbed`, `code_pin` (pinning `libs/crypto_field/fe9.mbt` and the fast curve files), `proof lean_bv_decide` (binding `SF-BV-FE9-LIMB29-BOUND` to `formal-bridge-impl-receipt.json`), `drop` (binding the negative control `SF-BV-NEG-FE9-LIMB31-OVERFLOW`), and `covers` (binding the EARS requirement digest).

### Step 2: Check the MARS 1.0 ledger against live files on disk

Run the native MoonBit MARS 1.0 compiler in fresh mode on `openspec/changes/selune-ecdsa/obligations.mars`:

```bash
./bin/selune mars check --fresh openspec/changes/selune-ecdsa/obligations.mars
```

You will see:

```text
OK module=SeluneEcdsa rows=97 diagnostics=0 stale_sources=0
```

Notice `diagnostics=0` and `stale_sources=0`: every `code_pin` SHA-256 and receipt SHA-256 in the `v0.3.1` 97-row ledger matches the `v0.3.1` working tree (see [reference.md](reference.md#31-binselune-mars-check)). On `master` RC3 (`28fdeb4c`), `./bin/selune mars` runs `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules across `34` tracked `.mars` files).

### Step 3: Inspect the Lean 4 theorem and replay the formal-bridge receipt live

Print the Lean 4 kernel proof pinned for `SF-BV-FE9-LIMB29-BOUND`:

```bash
cat libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean
```

Notice the final line `#print axioms silverfire_fe9_limb29_no_overflow`, which prints the axioms the theorem depends on; the audited list must contain only standard Lean axioms (`[propext, Quot.sound]` here) and never `sorryAx`.

Now run `./bin/selune formal verify` with `--manifest` and `--replay`. Passing `--manifest` checks the receipt hash, 25 fixture disk hashes, pinned theorem types, and 5 production source file digests on disk (`replayed=0` without `--replay`), while adding `--replay` re-executes all 20 core obligations live (`4` Lean 4 `L3` model theorems, `10` Z3/cvc5 LLVM-IR `L2` relational checks, and `6` negative controls) and checks axiom output:

```bash
./bin/selune formal verify --manifest libs/formal_bridge/fixtures/release-manifest.json --replay openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json
```

You will see a single verification line:

```text
VERIFIED openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json sha256=c228a663765d2f9d8c7e6751f34f6cab2eb4df4267350011528ed48eda2d6818 all_gates_passed=false positive=14/14 (lean_L3=4, llvm_ct_L2=10) negative_refuted=6/6 external_unavailable=3/5 disk_hashes_verified=25 manifest_verified=25 production_sources_verified=5 replayed=20
```

Look closely at three fields on that line:

- `positive=14/14 (lean_L3=4, llvm_ct_L2=10)` and `negative_refuted=6/6` confirm the core Lean model proofs, LLVM-IR relational checks, and negative controls.
- `disk_hashes_verified=25`, `manifest_verified=25`, and `production_sources_verified=5` confirm fixture hashes, theorem types, and five pinned source files on disk (including `libs/crypto_field/fe9.mbt`), without proving shipped compiled assembly (`shipped_symbols_covered: []`).
- `replayed=20` confirms live solver re-execution; `all_gates_passed=false` is expected here because `external_unavailable=3/5` records three uninstalled external probes (`binsec`, `cv`/CryptoLine, `saw`) alongside two probe-harness failures (`cbmc` and `bitwuzla`, whose C11 harnesses run separately), so this line attests the 14 positive and 6 negative core bridge checks plus the manifest pins only (see [reference.md](reference.md#32-binselune-formal-verify)).

### Step 4: Verify the 46-file constant-time source digest and C11 CT assembly

Next, verify that `libs/crypto_field/fe9.mbt` and all 45 other CT-scope files still match the four dual-host `dudect` receipts (`ARM64` idle, `ARM64` 16-worker saturated, `x86-64` idle, `x86-64` 16-worker saturated) and that the C11 RFC 6979 selector remains branch- and division-free:

```bash
./bin/selune check-ct-digest
```

You will see five `PASS` lines:

```text
[selune] CT_DIGEST PASS: sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285 (46 CT-scope files including libs/crypto_ffi/csrc/mbcrypto.c; ecdsa-native-ct-receipt.json)
[selune] CT_DIGEST PASS: sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285 (46 CT-scope files including libs/crypto_ffi/csrc/mbcrypto.c; ecdsa-native-ct-saturated-receipt.json)
[selune] CT_DIGEST PASS: sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285 (46 CT-scope files including libs/crypto_ffi/csrc/mbcrypto.c; ecdsa-native-ct-huginn-receipt.json)
[selune] CT_DIGEST PASS: sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285 (46 CT-scope files including libs/crypto_ffi/csrc/mbcrypto.c; ecdsa-native-ct-huginn-saturated-receipt.json)
[selune] CT_ASM PASS: mbcrypto_rfc6979_select_candidate_ct branch/div-free (OK: CT assembly and LLVM-IR gate passed (2 compiler(s), 3 lane(s) checked) for /path/to/moonbit-agentic-platform/libs/crypto_ffi/csrc/mbcrypto.c)
```

Notice that all four `v0.3.1` receipts bind the identical canonical source digest `sha256:bf99c7a7...`.

> **Current `master` RC3 status (`28fdeb4c`):** Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

### Step 5: Run the Warden gate (non-strict)

Finish the chain by running the built-in Warden gate in non-strict mode across the repository:

```bash
./bin/selune warden gate
```

On a clean host you will see:

```text
WARDEN GATE PASS (strict=false, scope=all) — critical=0 high=0 medium=0 improvement=0 [cag_ids=36/36(id-only) cag_receipts=31/31 mars_pins=606/606 mirrors=4/4]
```

If `/tmp` exceeds 1 GiB on your host, `medium=1` appears with a `[MEDIUM] WD-HOST-TMP` advisory line, which still passes non-strict mode (release freezes use `--strict`, see [reference.md](reference.md#34-binselune-warden-gate)). Notice `cag_ids=36/36(id-only)` confirms all 36 `CAG-01`..`CAG-36` identifiers exist in the checklist (identifier presence only, not proof status), while `cag_receipts=31/31` confirms all 31 distinct receipt files referenced by that checklist exist and validate on disk alongside `mars_pins=606/606` and `mirrors=4/4`.

You have followed one Silverfire arithmetic obligation from its `status stubbed` MARS 1.0 row and Lean 4 model theorem through live formal-bridge replay, 46-file CT digest verification, and the repository-wide Warden gate (non-strict).

---

## Tutorial 4: Composing Custody, Multicore Verification, and Formal Gates Together

In this tutorial, we will walk an end-to-end sample workflow from durable `wal.v3` custody journal close-and-reopen recovery, through process-isolated exact batch verification in `libs/silverfire_mt`, to a guarded `nm -a` zero-secret symbol audit of the `selune_mcw` worker binary and the final Warden gate (non-strict).

### Step 1: Exercise durable `wal.v3` journal close and reopen recovery

Move into `libs/crypto_ecdsa` and run the durable POSIX `FileJournalSink` restart-recovery test (which exercises real on-disk `wal.v3`, `.anchor`, and `flock` persistence with in-process `MockGuardedVault` instances; we exercised the live C11 `mlock`ed vault in Tutorial 1 Step 2):

```bash
cd libs/crypto_ecdsa
moon test --target native --deny-warn -v sign_native_wbtest.mbt -i 2
```

You will see:

```text
[hoskinson/agentic_crypto_ecdsa] test sign_native_wbtest.mbt:1338 ("SOL-02 & SOL-03: durable FileJournalSink + GuardedSecretVault restart recovery across secp256k1 and P-256") ok
Total tests: 1, passed: 1, failed: 0.
```

Let's inspect lines 1402 to 1428 of [sign_native_wbtest.mbt](../../../libs/crypto_ecdsa/sign_native_wbtest.mbt) to see the close-and-reopen sequence we just ran:

```bash
sed -n '1402,1428p' sign_native_wbtest.mbt
```

Notice that inside this single test process, signer `s1` (backed by `mv1 = MockGuardedVault::new()`) signs over `secp256k1` (`Secp256k1Cip49`) and `P-256` (`P256FipsCustody`), records two simulated crash-pending reservations to disk, calls `s1.close()` (freeing `mv1` slots and releasing `flock`), and then a fresh signer `s2` (backed by `mv2 = MockGuardedVault::new()`) reopens the same journal directory via `EcdsaCustodySigner::recover_from_journal_with_prehash_authority(...)` and immediately sees both interrupted reservations promoted to `Unresolved(_)`.

### Step 2: Build the isolated verify-only worker binary `selune_mcw.exe`

Now move to `libs/silverfire_mt` and build the release verify-only worker binary (writing build output under `libs/silverfire_mt/_build/`):

```bash
cd ../silverfire_mt
moon build --release --target native --deny-warn cmd/selune_mcw
```

Verify that the compiled worker binary exists and record its SHA-256 digest:

```bash
sha256sum _build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe
```

You will see a 64-hex-character SHA-256 digest next to `selune_mcw.exe`. Compare it with the `selune_mcw` digest in the Final RC scaling receipt for your architecture (x86-64 `0c0cc270...` in `silverfire-mt-huginn-scaling.json`, ARM64 `b53d5e05...` in `silverfire-mt-muninn-scaling.json`); because MoonBit native builds can vary across checkout paths or host compilers, your local digest may differ, and you should pin your own built digest in production.

### Step 3: Run exact process-isolated multicore batch verification

Run the native multicore verification test suite across `W = 1, 2, 4, 8, 16` worker processes for both `ECDSA` and `BIP-340` Schnorr:

```bash
moon test --target native --deny-warn -v mt_native_wbtest.mbt -i 14
```

You will see:

```text
[hoskinson/silverfire_mt] test mt_native_wbtest.mbt:925 ("native R9: BIP-340 Schnorr & ECDSA W-invariance (W=1,2,4,8,16), exact localization, buffer reuse & worker-loss") ok
Total tests: 1, passed: 1, failed: 0.
```

Notice that the pool spawns `selune_mcw.exe` over `AF_UNIX` sockets using `posix_spawn` and `exec`, checks that every worker count returns the exact same canonical batch digest and `first_error_slot`, and fails closed with `WorkerLost` when a worker is killed with `SIGKILL` (see [how-to-guides.md](how-to-guides.md#how-to-run-process-isolated-multicore-batch-verification-and-audit-selune_mcw-for-zero-secret-symbols)).

### Step 4: Audit `selune_mcw.exe` with a guarded `nm -a` check for zero secret symbols

Still inside `libs/silverfire_mt`, verify that `selune_mcw.exe` exists and is unstripped, print its total symbol count, and count matches against the forbidden signing, vault, nonce, and custody symbol patterns inside a `set -euo pipefail` subshell so any missing binary or `nm` error fails closed instead of printing `0`:

```bash
(
  set -euo pipefail
  WORKER_BIN="_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
  test -x "$WORKER_BIN"
  nm -a "$WORKER_BIN" > mcw.syms
  test -s mcw.syms
  wc -l < mcw.syms
  set +e
  grep -ciE "ecdsacustodysigner|secretscalar|sign_prehashed|sign_raw_|sfj_sign|sign_core|sign_schnorr|mbcrypto_secret|derive__k|ed25519__sign|rfc6979|custody|comb_table|ct_comb|vault|arm_dit|dit_enter|dit_leave|dit_posture|scalar_mul_base_ct" mcw.syms
  rc=$?
  rm -f mcw.syms
  test "$rc" -eq 1
)
```

You will see a non-zero total symbol count on the first line (for example `1602`), followed by `0` on the second line, with subshell exit status `0`.

We check `nm -a` on the shipped worker executable because static link-time garbage collection must exclude every signing and secret-arena routine from the public verification process (see [explanation.md](explanation.md#zero-secret-multicore-verification-pools)).

### Step 5: Close the composed workflow with the Warden gate (non-strict)

Return to the repository root and run the Warden gate:

```bash
cd ../..
./bin/selune warden gate
```

You will see `WARDEN GATE PASS (strict=false, scope=all)` with `critical=0 high=0`, `cag_ids=36/36(id-only)`, `cag_receipts=31/31`, `mars_pins=606/606`, and `mirrors=4/4`. If you want to clear the MoonBit build caches written during Tutorials 1 and 4 afterward, run `rm -rf libs/crypto_ecdsa/_build libs/silverfire_mt/_build`.

You have walked a complete Silverfire workflow from durable `wal.v3` custody journal close-and-reopen recovery, through process-isolated exact multicore batch verification and a guarded `nm -a` zero-secret worker binary audit, to a passing repository-wide Warden gate (non-strict). To apply these subsystems to production tasks and multi-language integrations, continue to [how-to-guides.md](how-to-guides.md).
