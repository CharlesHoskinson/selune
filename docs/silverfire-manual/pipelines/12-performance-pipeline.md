# About the Silverfire Performance Engineering Pipeline

> **Diátaxis Quadrant:** `Explanation` (Understanding-oriented architecture and trade-off analysis · Deliverable 12 · Orthogonal Pipeline 3 of the `v0.3.1` *"Silverfire Crucible"* Developer Manual)
> **Release Baseline:** Final RC receipts executed on frozen commit `c4ebcfd` (`c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`); release tag `v0.3.1` at publication commit `14a7922`; dual-host constant-time source digest `bf99c7a7`
> **Scope:** Explains *why* Silverfire scales across pure portable MoonBit, native Jasmin and ARM64 hybrid kernels (`L2` cap), process-isolated multicore verification, and dedicated linear-memory browser signing—and accounts for each measured workload difference where security hardening, durable custody, malformed-input handling, or browser erasure adds latency. Full API signatures, CLI recipes, complete scaling/browser matrices, and receipt SHA-256 catalogs live in [`manual/reference.md`](../manual/reference.md) and [`manual/how-to-guides.md`](../manual/how-to-guides.md).

---

## 1. Two-Track Overview: Execution Speed and Hardening Cost Accounting

Silverfire treats execution speed and security-hardening cost as two orthogonal tracks measured on the same frozen execution commit (`c4ebcfd`).

The first track covers how one typed algebraic core (`libs/crypto_field/`, `libs/crypto_curve/`, `libs/crypto_ecdsa/`) lowers across independent execution environments—preserving bit-identical arithmetic (cross-engine self-check checksum `1305428567` across all nine benchmarked engines, `L0`) while recording **4-for-4** lower single-core verification medians than `libsecp256k1 v0.8.0` and OpenSSL `3.6.5` across both x86-64 and ARM64 on the tested harness calls. The second track accounts for **four** observed hardening costs paid in production:

1. **Cost A — Guarded native `mlock`ed vault constant-time signing** (vs `libsecp256k1 v0.8.0`, OpenSSL `3.6.5`, and `node:crypto`);
2. **Cost B — Durable native custody signing** (`wal.v3` journal, immediate external rollback anchor, and `CRYPTO-Q4` stored-`Q` self-verification);
3. **Cost C — Full-corpus Wycheproof v1 verification** (per-call SEC 1 key decode ordering, invalid-vector mix, strict DER/low-S policy, and portable error-coproduct fallback);
4. **Cost D — Browser linear-memory hardening** (`4 MiB` zero-wipe OR-readback, synchronous OPFS A/B WAL persistence, and cold-start worker isolation).

In every comparison pair throughout this chapter, **the lower median is bolded**—including every signing and full-corpus comparison where a reference library finishes faster.

![Silverfire Performance and Security Cost Accounting Small Multiples](diagrams/performance-pipeline.svg)

[Open full-size SVG diagram](diagrams/performance-pipeline.svg)

<details>
<summary>Text-renderable architecture equivalent (Mermaid small-multiple overview)</summary>

```mermaid
flowchart TB
  subgraph B1["Band 1: Independent Execution Layers (No Sequential Chain)"]
    direction LR
    P1A["1A. Single-Core Verify (Log10, 10–10,000 us)\nNative Kernels (L2 cap) vs Ref:\nx86 Jasmin k1: 16.13 vs 17.65 libsecp (1.09x)\nARM hybrid k1: 18.09 vs 18.60 libsecp (1.03x)\nx86 Jasmin P-256: 29.09 vs 37.98 OSSL (1.31x)\nARM hybrid P-256: 33.84 vs 38.10 OSSL (1.13x)\nPortable wasm-gc: 55.50/63.06 k1 · 109.27/130.17 P-256\nPortable js: 2,640/1,904 k1 · 6,069/4,481 P-256"]
    P1B["1B. Native Multicore (posix_spawn+exec)\nExact Per-Index (x86 24w / ARM 16w):\n3U k1 CIP-49 (4,096): 516,649/s / 518,153/s\n5U P-256 DER (4,096): 286,854/s / 268,942/s\n7U Schnorr grouped (8,192): 553,812/s / 485,020/s\n7U Schnorr distinct (4,096): 401,332/s / 327,182/s\nOpt-In Probabilistic 128-bit 8U Schnorr:\n8U grouped (8,192): 1,671,495/s / 1,239,709/s\n8U distinct (4,096): 721,126/s / 645,445/s\nConway 4k-tx: 8,828 / 3,715 tx/s · nm --defined-only = 0 secrets"]
    P1C["1C. Browser Linear-Memory Wasm (231,718 B)\nIndependent runtime (no multicore dependency)\nSelected k1/Schnorr kernel gain: 2.00–3.81x (6/6)\nStrictDER: 0.20 Safari / 0.28 iPhone / 0.39 S24 ms\nCIP-49: 0.24 Safari / 0.34 iPhone / 0.51 S24 ms (0.24–0.80)\nSafari P-256 WebCrypto: 0.22 -> 0.22 ms (1.00x, ~equal)\nWarm E2E (CIP-49 & BIP-340): 9.2–21.9 ms (16.9–32.6x)\nCold E2E: 16.6–48.9 ms CIP-49 (<=66.9 ms BIP-340)"]
  end

  subgraph B2["Band 2: Observed Hardening Costs (Uninstrumented Stage Splits Omitted)"]
    direction LR
    C1["2A. Guarded Native Sign vs Ref\nx86 k1: 12.99 vs 12.40 libsecp (ref faster, +0.59)\nx86 P-256: 15.73 vs 14.81 OSSL (ref faster, +0.92)\nARM k1: 19.24 vs 14.19 libsecp (ref faster, +5.05)\nARM P-256: 21.54 vs 14.72 OSSL (ref faster, +6.82)\nP-256 vs node:crypto: 15.73/21.54 vs 15.10/14.80 (ref faster)\n4/4 dudect (L0): max |t| = 4.284 < 4.5 (bf99c7a7)"]
    C2["2B. Durable Custody vs Guarded Sign\nObserved workload diffs (not stacked splits):\nx86 k1: 12.99 vs 71.99 us (+59.00, 13,891/s)\nx86 P-256: 15.73 vs 89.40 us (+73.67, 11,185/s)\nARM k1: 19.24 vs 103.81 us (+84.57, 9,633/s)\nARM P-256: 21.54 vs 121.30 us (+99.76, 8,244/s)\nOrder: reserve WAL+anchor -> sign -> stored-Q -> resolve WAL+anchor"]
    C3["2C. Wycheproof v1 Strict Suites\nk1 valid (162): 2.69/2.90 vs 2.87/2.92 libsecp (SF faster)\nk1 full (464): 4.66/5.08 vs 3.18/3.22 libsecp (ref faster)\nP-256 valid (174): 5.30/5.83 vs 6.61/6.63 OSSL (SF faster)\nP-256 full (484): 9.47/10.99 vs 7.64/7.69 OSSL (ref faster)\nlibsecp also 464/464 low-S; OSSL 462/464 on k1"]
    C4["2D. Browser Wipe & OPFS WAL\n4 MiB wipe OR-readback: 0.18–8.60 ms (8.60 iPhone, 6.46 Safari)\nOPFS A/B WAL (P256TranscriptP1363): 18.7–100.3 ms\n4 MiB OR = 0, tail tamper 0x40 rejected"]
  end

  subgraph LIM["Evidence Ceiling & Open Boundaries"]
    direction LR
    L1["Evidence ceiling: L2 (Jasmin x86-64 & ARM64 hybrid)\nOpen v0.3.2: JasminSf002 (8/9 parity), JasminSf018 (linked BINSEC/Rel)"]
    L2["Permanent NonUpgradableEvidence (6, upgradable=false):\nJasminSf023 (A4 DOIT/DIT), JasminSf024 (unlinked Coq CT),\nWasmSign030/047/048/049 (browser/OS host & erasure limits)"]
  end
```

</details>

---

## 2. Track 1 — Why Each Execution Layer Scales (and Where Each Stops)

> **Provenance:** Headline single-core, multicore, and browser numbers below come from the six Final RC receipts executed on frozen commit `c4ebcfd` (`openspec/changes/selune-ecdsa/receipts/`, `openspec/changes/selune-wasm-signing/receipts/`, and `bindings/wasm-signer/dist/playwright_e2e_receipt.json`). Constant-time (`bf99c7a7`), web-worker scaling (`2026-12-01`), and historical failure-mode figures cite their own receipts and are marked where they predate `c4ebcfd`. Ratios follow `reference µs ÷ Silverfire µs` (computed from unrounded receipt medians), so values above `1.00×` mean Silverfire is faster.

### 2.1 Pure Portable MoonBit and the Fixed Algebraic Skeleton

Silverfire enforces a structural boundary documented in `docs/ALGEBRAIC-CRYPTO-SKELETON.md`: optimization may change internal limb layouts, coordinate systems, precomputed tables, and native backends, never the algebraic interfaces between packages. Base-field residues (`FpSecp256k1`, `FpP256`) and scalar-field residues (`FnSecp256k1`, `FnP256`) remain distinct opaque types (`libs/crypto_field/`); affine points enforce the curve equation (`libs/crypto_curve/`); verification returns an exhaustive rejection coproduct (`EcdsaVerifyOutcome` and `MalformedInputDetail` in `libs/crypto_ecdsa/verify.mbt`).

Compiling that pure MoonBit engine with zero C and zero assembly establishes the portable `c4ebcfd` verification baseline (`ecdsa-benchmarks-huginn.json` on x86-64 / `ecdsa-benchmarks.json` on ARM64, `L0`):

- **`wasm-gc`:** `55.50` / `63.06 µs` (`secp256k1`), `109.27` / `130.17 µs` (`P-256`); x86-64 `SHA-256` `0.12 µs` (`32 B`) / `2.11 µs` (`1 KiB`).
- **`wasm`:** `62.79` / `77.43 µs` (`secp256k1`), `115.50` / `144.01 µs` (`P-256`); x86-64 `SHA-256` `0.13 µs` (`32 B`) / `2.15 µs` (`1 KiB`).
- **`js`:** `2,640.35` / `1,903.72 µs` (`secp256k1`), `6,069.00` / `4,481.12 µs` (`P-256`); x86-64 `SHA-256` `0.15 µs` (`32 B`) / `2.58 µs` (`1 KiB`).

Two architectural points explain these measurements:

1. **Why `wasm-gc` outperforms `js` by `47.6×` on `secp256k1` (`55.50` vs `2,640.35 µs`) and `55.5×` on `P-256` (`109.27` vs `6,069.00 µs`) on x86-64:** Once the hot loop operates on flat `9×29-bit` `UInt64` arrays, WebAssembly exposes hardware 64-bit integer instructions (`i64.mul`, `i64.add`, `i64.shr_u`) through V8's optimizing compiler, whereas JavaScript emulates 64-bit multiply-accumulate over 32-bit pairs. That allows pure portable `wasm-gc` to beat OpenSSL `3.6.5` (`157.95` / `158.53 µs`) on `secp256k1` verification by `2.51×–2.85×`, while still trailing `libsecp256k1 v0.8.0` (**17.65** / **18.60 µs**) and, on `P-256`, OpenSSL `3.6.5` (**37.98** / **38.10 µs**).
2. **Why managed targets reject signing:** Garbage-collected heaps (`wasm-gc`, `js`) cannot guarantee that secret scalars or nonces are neither copied during compaction nor retained in freed memory. `libs/crypto_ecdsa/vault_managed.mbt` and `target_posture_managed.mbt` therefore return `Err(ForbiddenCapability)` at runtime on managed targets, and browser signing moves to the separate opt-in linear-memory Wasm runtime described in Section 2.5.

---

### 2.2 Algorithmic Core, Flat Limbs, and Precomputed Table Geometry

Before native kernels were added, an early historical regression recorded in the failure-mode register (*historical, pre-`c4ebcfd` commit `d7f5d8f`*) showed how severely runtime allocation dominates elliptic-curve arithmetic: boxed-struct field limbs triggered roughly `1.36M mi_malloc` allocations per verification, slowing that historical native build by `51×–57×`. Replacing boxed wrappers with flat, mutable, workspace-reused **`Fe9` (`9×29-bit`) limbs** (`libs/crypto_field/fe9.mbt`, `libs/crypto_curve/fast_secp256k1.mbt`, `libs/crypto_curve/fast_p256.mbt`) brought that historical ARM64 build down to `94.17 µs` (`secp256k1`) and `160.67 µs` (`P-256`) before native kernels existed. Those numbers are historical context from commit `d7f5d8f`, not `c4ebcfd` RC metrics, and do not claim an RC-wide allocation count.

A companion entry in the failure-mode register demonstrated that API encapsulation need not sacrifice speed: cryptographic assurance gate `CAG-02` (opaque field encapsulation) flagged `35` public `fe9_*` functions accepting raw `FixedArray[UInt64]` with unchecked element access. Wrapping those buffers inside opaque `Fe9Secp256k1` and `Fe9P256` types—and enforcing the ban statically in Warden—closed the boundary with no measured performance regression, while `secp256k1_fe9_mul_no_u64_overflow` in `spec/ecdsa_algebra_proofs.lean` (`L3` model proof) establishes that nine-limb column sums remain strictly below $2^{64}$.

Four algorithmic mechanisms build on flat limbs:

1. **Zero-division `SafeGCD30` (`libs/crypto_field/safegcd30.mbt`):** Portable targets and the browser Wasm signer execute 30-bit signed Bernstein-Yang `divsteps_30` with no `/` or `%` instructions. Constant-time paths run a fixed `20 × 30 = 600` divsteps (above the 590-step worst-case bound for 256-bit moduli); public verification uses variable-time jump-ahead and active-limb shrinking.
2. **`GLV` endomorphism on `secp256k1` (`libs/crypto_curve/fast_secp256k1.mbt`):** Decomposing 256-bit scalars via $(\lambda, \beta)$ splits $u_1 G + u_2 Q$ into four 128-bit half-scalars evaluated by 4-way Joint Straus wNAF (`<= 129` doublings) with an inversion-free effective-affine `w=5` online table for $Q$ and $\phi(Q)$.
3. **Complete Renes–Costello–Batina (`RCB`) formulas for CT signing vs Jacobian arithmetic for public verify:** Public verification uses Jacobian doubling/mixed addition and avoids final field inversion through the projective check $X \equiv r \cdot Z^2 \pmod p$ (and $(r + n) \cdot Z^2$ when $r + n < p$). Constant-time signing uses complete homogeneous `RCB` Alg 8/9 (`secp256k1`) and `RCB` Theorem 1 (`P-256`, $a = -3$) so point-at-infinity and doubling branches disappear; the projective `RCB` laws are proved in `spec/ecdsa_algebra_proofs.lean` (`L3` model proof).
4. **Zero-multiplication Solinas reduction and Co-Z `w=5` on `P-256`:** Portable `P-256` folds `9×29 -> 16×32` limbs using FIPS 186-4 zero-mul Solinas identities and constructs an online Co-Z effective-affine `w=5` table for $Q$ with one `SafeGCD30` inversion.

Precomputed native tables (`libs/crypto_jasmin/csrc/sf_precomp_secp_*.c`, `sf_precomp_p256_*.c`; SHA-256 digests in [`manual/reference.md`](../manual/reference.md#42-precomputed-table-geometry-and-digests-libscrypto_jasmingenjasmin-manifestjson)) are sized conservatively relative to reference defaults:

| Table Role | Silverfire Raw Size & Geometry | Reference Raw Size | Footprint Note |
| --- | --- | --- | --- |
| `secp256k1` public verify (`G` + `φ(G)`) | **`192 KiB`** (`w=13`: `2,048` affine `4×64` `G` = `128 KiB` + `2,048` `φ(G).x` = `64 KiB`) | `1 MiB` (`libsecp256k1 v0.8.0` `window=15`) | Smaller than typical private L2 capacity; hardware cache residency not measured by performance counters |
| `secp256k1` CT signing comb | **`22 KiB`** (`22,528 B`: signed Booth comb `B=11, t=6, d=4`, `352` affine `4×64` points) | `86 KiB` (`libsecp256k1 v0.8.0` default comb) | Smaller than typical L1d capacity; also trades comb size against signing speed (residency not measured) |
| `P-256` public verify (`G`) | **`128 KiB`** (`w=13` wNAF, `2,048` affine `4×64` Montgomery points) | Not measured | Separated into verify-only translation units (`SFJ_P256_PUB_ONLY`) |
| `P-256` CT signing comb | **`44 KiB`** (2-phase `w=6` Booth comb, `22 × 32` affine `4×64` points) | Not measured | Smaller than nominal 48–64 KiB L1d capacity; hardware residency not measured |

---

### 2.3 Native Kernels — Jasmin x86-64 and ARM64 C11 Hybrid (`L2` Cap)

Pure MoonBit `9×29-bit` limbs leave roughly half of hardware 64-bit multiplier width unused because 29-bit radix avoids `64×64 -> 128` widening arithmetic. Moving native `4×64-bit` field and curve hot paths into architecture-specific kernels (`libs/crypto_jasmin/`) produces the Final RC single-core medians on `c4ebcfd` (`L0`):

#### Headline Single-Core Table (`HEAD = c4ebcfd`, Lower Median Bolded in Every Pair)

| Workload | x86-64 Jasmin / Ref (µs) | x86-64 Ratio | ARM64 Hybrid / Ref (µs) | ARM64 Ratio | Reference Engine |
| --- | ---: | ---: | ---: | ---: | --- |
| `secp256k1` verify | **16.13** / 17.65 | **1.09×** | **18.09** / 18.60 | **1.03×** | `libsecp256k1 v0.8.0` |
| `P-256` verify | **29.09** / 37.98 | **1.31×** | **33.84** / 38.10 | **1.13×** | OpenSSL `3.6.5` |
| `secp256k1` guarded sign\* | 12.99 / **12.40** | 0.95× | 19.24 / **14.19** | 0.74× | `libsecp256k1 v0.8.0` |
| `P-256` guarded sign | 15.73 / **14.81** | 0.94× | 21.54 / **14.72** | 0.68× | OpenSSL `3.6.5` |

> **Methodology & API Boundaries (`ecdsa-benchmarks-huginn.json`, `ecdsa-benchmarks.json`, `examples/oracles/ecdsa/bench/c_bench.c`):** Medians of `25` warmed sequential batch means (the C reference harness targets `6 ms` per batch, while the receipt metadata records `min_batch_duration_ms = 5` for the MoonBit harness), compiled with Clang `23.1.3` on a 24-core Intel Core Ultra 9 290HX Plus (`huginn`, x86-64 with `avx2` and `sha_ni`) and a 20-core `aarch64` host (`muninn`; the signed receipt records `cpu_model` as `unknown (20 cores, arm64)` with `aes`, `pmull`, `sha2`, `dit`, `sve2` flags).
> - **Verify API boundaries:** Every Silverfire verify call parses a 33-byte SEC 1 public key *and* validates strict DER. `libsecp256k1 v0.8.0` reuses a parsed public key and randomized context while parsing DER on each call. OpenSSL `3.6.5` reuses imported `EVP_PKEY` handles and executes `EVP_PKEY_verify_init` + `EVP_PKEY_verify` (including DER parsing) per call. The 4-for-4 lower verify medians are scoped to these tested calls.
> - **Signing API boundaries (\*):** Guarded sign measures the native `mlock`ed vault kernel without journaling or post-sign self-verification (durable custody is reported separately in Section 3.2). Both C signing references run deterministic RFC 6979 SHA-256 inside the timed path: `libsecp256k1 v0.8.0` signs with `secp256k1_nonce_function_rfc6979` and serializes DER under a randomized context; OpenSSL `3.6.5` runs `EVP_PKEY_sign_init_ex` + `EVP_PKEY_sign` with `nonce_type = 1` and `SHA256`. Silverfire's native signing comb runs without scalar blinding (128-bit scalar blinding is enabled in the browser 384-bit Wasm comb).
> - **Additional single-core `c4ebcfd` context (`L0`):** On `secp256k1` verify, Silverfire also leads OpenSSL `3.6.5` (`157.95` / `158.53 µs`, `9.79×` / `8.76×`), `node:crypto` (`159.58` / `156.28 µs`), and `libgcrypt 1.12.4` (`366.36` / `461.48 µs`); on `P-256` verify, Silverfire leads `node:crypto` (`39.21` / `39.93 µs`), Nettle `4.0` (`90.64` / `126.56 µs`), and `libgcrypt 1.12.4` (`318.28` / `387.14 µs`). Standalone `BIP-340` Schnorr verify runs in `16.58 µs` (`60,328/s`, x86-64) and `18.71 µs` (`53,458/s`, ARM64). Runtime-detected hardware SHA-2 (`SHA-NI` / ARMv8 `sha2`) executes `sha256_32b` in `0.04` / `0.05 µs`, `sha256_1kib` in `0.24` / `0.54 µs`, and `hmac_sha256_32b` in `0.11` / `0.16 µs`.

#### Why x86-64 and ARMv8-A Use Different Kernel Splits

The architecture split follows the documented instruction coverage of `Jasmin v2026.09.0` (`docs/jasmin-crypto/jasmin-ontology.json`, `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`):

- **x86-64 (Jasmin `v2026.09.0` Curve Assembly, Zero LLVM on Curve Hot Paths, `L2` cap):** `jasminc v2026.09.0` compiles the eight x86-64 `.jazz` files directly to dual-carry `MULX`/`ADCX`/`ADOX` assembly (`0` divisions) outside LLVM, passing `30/30` `jasmin-ct` (`DOIT`+`SCT`) and `26/26` field `jasmin-checksafety` (`L2`), with runtime `CPUID` dispatch (`libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c`) falling back to portable MoonBit when ADX/BMI2 is absent. Unlinked Coq constant-time preservation over the live compiler remains permanently open (`JasminSf024`).
- **ARMv8-A (Hybrid C11 `__uint128_t` + Stock ARMv8-A Jasmin Leaves, `L2` cap):** Stock `Jasmin v2026.09.0` lacks `UMULH`/`SMULH`, `SBC`/`SBCS`, `jasmin-checksafety`, and selective SLH on ARMv8-A. Implementing 256-bit field multiplication without `UMULH` would forfeit widening `4×64` throughput, while a forked compiler would fall outside the upstream correctness proof. Silverfire therefore pairs single-TU C11 `__uint128_t` field and point kernels (`libs/crypto_jasmin/csrc/aarch64/`) with standalone stock ARMv8-A Jasmin leaves (`libs/crypto_jasmin/jazz/aarch64/sfj_arm_leaves.jazz`, DOIT-checked add/select evidence), runtime `PSTATE.DIT` bit-24 bracketing, and 3-lane GCC/Clang assembly + LLVM-IR verification (`libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh`, `L2`).

---

### 2.4 Process-Isolated Multicore & Batch Verification (`silverfire_mt`)

Scaling single-core verification across 16–24 cores hits a runtime safety constraint recorded in the failure-mode register: MoonBit's native heap uses **non-atomic reference counting**, so sharing heap objects across C `pthreads` risks use-after-free corruption, while raw `fork()` risks carrying custody secrets into child address spaces.

Silverfire addresses both constraints through verify-only process isolation (`libs/silverfire_mt/csrc/sfmt_pool.c`, `libs/silverfire_mt/ops.mbt`):

1. **Verify-only `posix_spawn + exec` workers (`selune_mcw`):** Each worker starts from a fresh `exec` of a SHA-256-pinned verify-only binary linked strictly with public verify tables (`SFJ_SECP_PUB_ONLY`, `SFJ_P256_PUB_ONLY`). Both Final RC scaling receipts (`silverfire-mt-huginn-scaling.json`, `silverfire-mt-muninn-scaling.json`, `L0`) audit `selune_mcw` with `/usr/bin/nm --defined-only` (`1,571` x86-64 / `1,476` ARM64 defined symbols; **`0` secret symbols and `0` sign symbols**). Workers communicate over `AF_UNIX SOCK_STREAM` sockets using a 32-byte `SFMT-v1` header, so no heap object or signing secret is shared with a worker.
2. **Exact chunked Montgomery batch inversion (`3U`, `5U`) and exact default `BIP-340` (`7U`):** Inside each 64-item ECDSA chunk, active non-zero denominators $s_i$ share one `SafeGCD` inversion via Montgomery's product tree while preserving **`exact_per_index`** semantics (`parity_all_w = true` and bit-identical cross-architecture `table_digest` `aa6136bd...`):
   - Exact `secp256k1` CIP-49 (`3U`, 4,096 items): **516,649/s** (`8.15×`, x86-64 `W=24`) / **518,153/s** (`8.15×`, ARM64 `W=16`).
   - Exact `P-256` DER (`5U`, 4,096 items): **286,854/s** (`10.41×`, x86-64 `W=24`) / **268,942/s** (`9.51×`, ARM64 `W=16`).
   - Exact `BIP-340` Schnorr default (`7U`, 128-item chunks): **553,812/s** (`9.60×`) / **485,020/s** (`9.11×`) grouped (`8,192` items), and **401,332/s** (`7.83×`) / **327,182/s** (`6.95×`) distinct (`4,096` items).
3. **Opt-in probabilistic 128-bit `BIP-340` batch verification (`8U`):** Callers opting into `8U` (`eval_op_chunk_probabilistic_bip340`) draw uniform non-zero 128-bit OS-CSPRNG weights per 128-item chunk after fixing the chunk inputs and evaluate a GLV-split signed-window Pippenger XYZZ multi-scalar multiplication (false-accept probability `1/(2^128 - 1)` per chunk under independent uniform nonzero weights, with automatic fallback to exact per-index verification on batch failure): **1,671,495/s** (`8.91×`, x86-64 `W=24`) / **1,239,709/s** (`7.26×`, ARM64 `W=16`) grouped (`8,192` items), and **721,126/s** (`8.02×`) / **645,445/s** (`7.84×`) distinct (`4,096` items).

Two behaviors in the scaling receipts explain the shape of the multicore curves:

- **Chunk granularity on 1,000-item batches:** Dividing `1,000` items by `chunk_size = 64` produces `16` chunks (`15 × 64 + 40`). At `W = 24` on x86-64, eight workers stay idle while the dispatcher pays extra poll/IPC overhead (`385,802/s` at `W=24` vs `393,391/s` at `W=16` on `k1`; `208,029/s` vs `222,717/s` on `P-256`). At `4,096` items (`64` chunks), all 24 workers remain utilized (`516,649/s` and `286,854/s`).
- **Amdahl's law in Cardano Conway 4,000-tx block validation:** On x86-64, parallel witness/precheck drops `21.11×` from `9,152.6 ms` (`W=1`) to `433.5 ms` (`W=24`), while deterministic serial state-transition commit stays flat (`19.3 ms` to `19.5 ms`, shifting from `0.21%` to `4.30%` of the `453.1 ms` total), reaching **8,828 tx/s** (`20.24×` total, x86-64 `W=24`) and **3,715 tx/s** (`10.82×` total / `11.31×` precheck, ARM64 `W=16`) with bit-identical 4-epoch SMT `four_epoch_final_root` (`4e774b04...`).

Separately from the `c4ebcfd` native receipts, `silverfire-mt-web-scaling.json` (`2026-12-01`, ARM64 `node:worker_threads`, zero `SharedArrayBuffer`, `96,381 B` `sfmt_kernel.wasm`) scales pure `wasm-gc` `secp256k1` DER verification from `10,982/s` (`W=1`) to `99,372/s` (`W=16`, `9.05×`). For the full worker-by-worker scaling matrix, see [`audit/07-multicore-silverfire-mt-schnorr-msm.md`](../audit/07-multicore-silverfire-mt-schnorr-msm.md) and [`manual/reference.md`](../manual/reference.md).

---

### 2.5 Independent Browser & Mobile Linear-Memory Wasm Signer

Browser signing (`libs/crypto_wasm_signer/`, `bindings/wasm-signer/`) is an independent execution path—not built on native multicore—designed for environments without `mlock`, `PROT_NONE`, or native assembly. Selûne compiles a dedicated `--target wasm` module (`crypto_wasm_signer.wasm`, **`231,718 B`**, SHA-256 `f487f959...`) inside a fixed 64-page (`4 MiB`) unshared linear memory (`L0` verification: `6/6` BrowserStack desktop and real phones PASS with `90/90` locally oracle-verified signatures in `browserstack-wasm-signing-benchmarks.json`, plus local Linux Chromium Playwright `6/6 PASS` and Node conformance `16/16 PASS` in `playwright_e2e_receipt.json`).

Two interventions in the browser acceleration revision (`R7`) drive the measured gains relative to the pre-R7 baseline recorded in the same receipt:

1. **Selected `secp256k1` / `BIP-340` kernel acceleration (`2.00×–3.81×` across `6/6` targets):** `libs/crypto_wasm_signer/blinding.mbt` replaces scalar-loop signing with a constant-time 384-bit `6×64` signed all-bits blinded comb (`128-bit` scalar blinding, `16 KiB` static table), complete homogeneous `RCB` Alg 8/9 projective randomization, fixed-step `SafeGCD30` (`600` steps), multiplicative inversion blinding, and additive key sharing. Observed post-R7 kernel medians by profile:
   - **`StrictDER` / `P1363`:** macOS Safari 27.0 **`0.20 ms`** (`5,000/s`), real iPhone 16 Pro Max (iOS 27 Safari) **`0.28 ms`** (`3,571/s`), real Samsung Galaxy S24 (Android Chrome) **`0.39 ms`** (`StrictDER`, `2,564/s`).
   - **`CIP-49` (`Secp256k1Cip49Digest`):** macOS Safari 27.0 **`0.24 ms`**, real iPhone 16 Pro Max **`0.34 ms`**, real Galaxy S24 **`0.51 ms`**, spanning **`0.24–0.80 ms`** across all 6 targets.
   - **Scope limit for `P-256`:** Browser `P-256` (`P256TranscriptP1363`) uses non-extractable WebCrypto handles with Wasm framing (`0.22–0.76 ms` post-R7) and lies **outside** the `2.00×–3.81×` k1/Schnorr comb speedup range: on macOS Safari 27.0 it is **`0.22 ms` vs `0.22 ms` (`1.00×`, approximately equal)**, and `1.13×–1.28×` on the other five targets.
2. **Zero-secret COOP/COEP standby worker (`16.93×–32.60×` warm E2E speedup):** Serving an immutable hashed worker bundle (`9555b74d...`, verified as `1` network fetch across repeated spawns) pre-verifies the WASM digest and compiles the module before any secret enters linear memory. Across the **two measured standby-warm end-to-end profiles**—`Secp256k1Cip49Digest` (`9.5–21.9 ms`) and `Bip340Message32` (`9.2–21.9 ms`)—warm E2E drops from `178.0–461.9 ms` to **`9.2–21.9 ms`** (ratios computed from unrounded medians in the receipt). A **cold start** without a standby worker costs **`16.6–48.9 ms`** on `CIP-49` and up to **`66.9 ms`** on Windows 11 Chrome 158 (`BIP-340`).

For the full 6-device BrowserStack matrix, see [`audit/08-wasm-linear-memory-signer-browserstack.md`](../audit/08-wasm-linear-memory-signer-browserstack.md) and [`manual/reference.md`](../manual/reference.md).

---

## 3. Track 2 — Honest Security-Hardening Cost Accounting

Among native engines, Silverfire trails a reference on guarded signing and on full-corpus Wycheproof verification. The portable `wasm-gc`, `wasm`, and `js` targets trail `libsecp256k1 v0.8.0` and, on `P-256`, OpenSSL `3.6.5`. Durable custody and browser linear-memory wipe plus OPFS persistence add within-engine costs.

### 3.1 Cost A: Guarded `mlock`ed Native Signing (Observed Difference vs Reference)

| Signing Workload (32-Byte Digest In) | Silverfire Guarded Kernel (µs) | Reference (µs) | Observed Difference vs Reference | Ratio (`ref ÷ SF`) | Reference Engine |
| --- | ---: | ---: | ---: | ---: | --- |
| x86-64 `secp256k1` guarded sign\* | 12.99 | **12.40** | `+0.59 µs` (`+4.8%`) | `0.95×` | `libsecp256k1 v0.8.0` |
| x86-64 `P-256` guarded sign | 15.73 | **14.81** | `+0.92 µs` (`+6.2%`) | `0.94×` | OpenSSL `3.6.5` |
| ARM64 `secp256k1` guarded sign\* | 19.24 | **14.19** | `+5.05 µs` (`+35.6%`) | `0.74×` | `libsecp256k1 v0.8.0` |
| ARM64 `P-256` guarded sign | 21.54 | **14.72** | `+6.82 µs` (`+46.3%`) | `0.68×` | OpenSSL `3.6.5` |

On `P-256`, Silverfire guarded signing also trails `node:crypto` on both hosts (`15.73` / `21.54 µs` vs **15.10** / **14.80 µs**). Across wider comparators on `c4ebcfd`, Silverfire guarded signing still leads OpenSSL `3.6.5` on `secp256k1` (`164.71` / `172.43 µs`, `12.68×` / `8.96×`), `node:crypto` on `secp256k1` (`172.25` / `191.99 µs`), `libgcrypt 1.12.4` (`225.57` / `283.26 µs` on `k1`; `196.86` / `243.13 µs` on `P-256`), and Nettle `4.0` on `P-256` (`26.27` / `31.11 µs`).

Cross-engine medians compare different call boundaries and implementations; the receipts do not include an ablation run isolating individual subsystem costs. Five hardening controls in `libs/crypto_ffi/csrc/mbcrypto.c` and `libs/crypto_jasmin/csrc/` contribute alongside the separate `22 KiB` vs `86 KiB` `secp256k1` comb size-for-speed trade:

1. **Locked `768 B` signing workspace (`sf_sign_workspace_t`):** Each signing call acquires a `768 B` scratch slot inside a `PROT_NONE` guard-paged, `MADV_DONTFORK`, `MADV_DONTDUMP`, `mlock`ed arena (`60 KiB <= 64 KiB` `RLIMIT_MEMLOCK` at 4 KiB pages). Phase 1 holds the C11 DRBG buffers (`x_be`, `h1`, `K`, `V`, `k_be`, HMAC scratch) and software `sha_w[64]` inside the locked arena rather than on the C thread stack (checked as zero `alloca [64 x i32]` in Clang `-O2` IR for that translation unit), wipes Phase 1 with read-back verification before Phase 2, and quarantines slots on read-back failure. This bounds the covered C11 DRBG workspace and does not by itself establish zero compiler spills across unmodeled call frames or the portable fallback path.
2. **Fixed-window branchless RFC 6979 (`SF-01`):** Rather than breaking on the first valid candidate (`if (valid)`), Silverfire validates curve orders against a constant-time allowlist (`secp256k1`, `P-256`), executes a fixed public schedule (`retry_idx + 5` rounds), and selects candidates through non-inlined `mbcrypto_rfc6979_select_candidate_ct`.
3. **Clang `23.1.3` compiler value barriers (`mbcrypto_ct_value_barrier_u64`, `sfj_ct_barrier_u64`):** Inline-assembly value barriers prevent LLVM from lowering branchless masks back into secret-dependent conditional branches (checked by 3-lane GCC/Clang assembly + LLVM-IR gates, `L2`), constraining register scheduling and common-subexpression folding.
4. **Bound single-use `k` slot and mutex-scoped handle validation (`libs/crypto_ffi/csrc/mbcrypto.c`):** Every vault operation validates opaque handles under `g_secret_mu`, checks `(d_token, d_gen, curve_id, digest32)` nonce binding, marks the nonce slot consumed before scalar multiplication, and verifies wipe before release.
5. **Likely factor behind the wider ARM64 difference (not isolated by ablation):** On x86-64, point multiplication and inversion compile through `Jasmin v2026.09.0` outside LLVM, confining Clang barriers to outer C11 framing (`+0.59` / `+0.92 µs`). On ARM64, the hybrid C11 `__uint128_t` CT point kernels execute compiler value barriers inside inner comb scans and SafeGCD loops alongside live `PSTATE.DIT` bit-24 bracketing, which is consistent with the observed `5.05–6.82 µs` workload difference.

**Associated assurance evidence:** All 4 dual-host `dudect` receipts (`bf99c7a7`, idle and under 16-worker saturation) detect no leak at the `|t| < 4.5` threshold (worst case `4.284`, ARM64 under 16-worker saturation; leaky controls caught at `|t| = 89–2,105`)—**empirical `L0` evidence that does not raise the `L2` cap**. Static `objdump` scanning reports `0` flagged findings across `114` CT symbols (`31` zero-branch kernels, `L2`), and CBMC + Bitwuzla checks `2,536` C11 vault/core properties and `11,753` ARM64 manifest properties within their declared bounds (`L2`).

---

### 3.2 Cost B: Durable Custody (`wal.v3` + External Rollback Anchor + `CRYPTO-Q4`)

`EcdsaCustodySigner::sign_prehashed` (`libs/crypto_ecdsa/sign.mbt`, `libs/crypto_custody/file_sink_native.mbt`) refuses to release a durable signature until four ordered steps complete:

1. **Reserve WAL + external rollback anchor before derivation:** Record `Pending` in the authenticated binary `wal.v3` journal under exclusive POSIX `flock` (`fdatasync`), then atomically persist the external monotonic rollback anchor before deriving `k`.
2. **Candidate signature calculation:** Execute the guarded vault signing attempt for `(key, digest, retry_idx)`.
3. **Mandatory `CRYPTO-Q4` stored-`Q` self-verification:** Verify the candidate `(r, s)` against the stored public key `Q` captured at key import (never recomputed from `d`). On mismatch, the signer withholds the candidate, attempts to record and flush `Unresolved`, and fences itself (`fence_self_verify_failure`). This control is designed to block fault-injection key leakage.
4. **Resolution WAL + external rollback anchor before release:** Mark the reservation `Resolved`, append to `wal.v3` (`fdatasync`), and atomically update the external rollback anchor before releasing the signature.

If an external anchor write fails after a WAL append, or if a WAL sync fails ambiguously, `FileJournalSink` fences itself and rejects further signing until explicit recovery/reconciliation. Steady-state journal appends perform `O(1)` work, whereas checkpointing (such as key revocation or compaction) and crash-recovery replay can exceed `O(1)` work. At the model level (`L1`) of `spec/CustodyWalAnchor.qnt`, immediate external anchor updates close the modeled two-file torn-crash and silent-rollback windows.

| Durable Custody Workload (`*_sign_ct_custody_durable`) | Host | Guarded Kernel (µs) | Durable Total (µs) | Observed Workload Difference\* | Durable Throughput\* |
| --- | --- | ---: | ---: | ---: | ---: |
| `secp256k1` durable custody | x86-64 | **12.99** | 71.99 | `+59.00 µs` | `13,891/s` |
| `P-256` durable custody | x86-64 | **15.73** | 89.40 | `+73.67 µs` | `11,185/s` |
| `secp256k1` durable custody | ARM64 | **19.24** | 103.81 | `+84.57 µs` | `9,633/s` |
| `P-256` durable custody | ARM64 | **21.54** | 121.30 | `+99.76 µs` | `8,244/s` |

*\*Each delta is the difference between two independently timed Silverfire workload medians (guarded signing kernel vs full durable custody signer). Without per-stage instrumentation, these medians do not isolate individual `CRYPTO-Q4`, `wal.v3`, or external-anchor latencies. Throughputs are reported from unrounded receipt medians (e.g., `89.403 µs` → `11,185/s`). Neither `libsecp256k1 v0.8.0` nor OpenSSL `3.6.5` includes custody journaling, external rollback anchoring, or stored-`Q` self-verification.*

---

### 3.3 Cost C: Strict Full-Corpus Wycheproof v1 Verification

Comparing Wycheproof v1 **valid-only** subsets against **full valid + invalid** corpora (`ecdsa-benchmarks-huginn.json`, `ecdsa-benchmarks.json`, `L0`) shows a consistent reversal between valid-only wins and full-corpus losses:

| Wycheproof v1 Suite (Strict Parity) | Host | Silverfire Native | Silverfire `wasm-gc` | `libsecp256k1 v0.8.0` | OpenSSL `3.6.5` | Faster Native Engine |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `secp256k1` valid (`162/162`) | x86-64 | **2.69 ms** | 8.72 ms | 2.87 ms | 24.94 ms | **Silverfire (`1.07×`)** |
| `secp256k1` valid (`162/162`) | ARM64 | **2.90 ms** | 9.88 ms | 2.92 ms | 25.01 ms | **Silverfire (`1.01×`)** |
| `secp256k1` full (`464/464`) | x86-64 | 4.66 ms | 11.28 ms | **3.18 ms** | 27.97 ms (`462/464`) | **`libsecp256k1` (`+1.48 ms` Silverfire slower)** |
| `secp256k1` full (`464/464`) | ARM64 | 5.08 ms | 12.72 ms | **3.22 ms** | 28.16 ms (`462/464`) | **`libsecp256k1` (`+1.86 ms` Silverfire slower)** |
| `P-256` valid (`174/174`) | x86-64 | **5.30 ms** | 18.76 ms | — | 6.61 ms | **Silverfire (`1.25×`)** |
| `P-256` valid (`174/174`) | ARM64 | **5.83 ms** | 22.25 ms | — | 6.63 ms | **Silverfire (`1.14×`)** |
| `P-256` full (`484/484`) | x86-64 | 9.47 ms | 23.13 ms | — | **7.64 ms** | **OpenSSL `3.6.5` (`+1.83 ms` Silverfire slower)** |
| `P-256` full (`484/484`) | ARM64 | 10.99 ms | 27.40 ms | — | **7.69 ms** | **OpenSSL `3.6.5` (`+3.30 ms` Silverfire slower)** |

The full-corpus difference combines several unisolated factors rather than measuring a single DER-parsing cost (`libs/crypto_ecdsa/verify.mbt`, `libs/crypto_ecdsa/verify_native.mbt`):

1. **SEC 1 decode ordered before DER parsing:** Both `verify_secp256k1_bitcoin_der_typed` (Bitcoin `secp256k1`) and `verify_p256_der_typed` (`P-256`) decode and validate the 33-byte SEC 1 public key *before* decoding the DER signature. Malformed DER vectors therefore pay public-key decompression and on-curve validation on every call, whereas `libsecp256k1 v0.8.0` and OpenSSL `3.6.5` reuse pre-parsed key handles and reject malformed DER before any curve arithmetic.
2. **Valid/invalid corpus mix and strict policy parity:** The full corpora include `302` (`secp256k1`) and `310` (`P-256`) invalid or malformed vectors. Both Silverfire and `libsecp256k1 v0.8.0` enforce strict BIP-66 DER and low-S on Bitcoin `secp256k1` (`464/464`), whereas OpenSSL `3.6.5` (and `node:crypto`, which wraps OpenSSL) accept 2 malleable vectors (`462/464`). On `P-256`, where strict low-S is not part of the Wycheproof corpus expectations, both Silverfire and OpenSSL match `484/484`.
3. **Portable re-verification on native equation failure (`libs/crypto_ecdsa/verify_native.mbt`):** When the native fast path returns non-zero on a syntactically valid signature that fails the curve equation, Silverfire re-runs the portable verifier so the return type preserves the exact `InfinityResult` vs `VerifyEquationFailed` distinction across all four targets. Valid signatures never take this fallback.

---

### 3.4 Cost D: Browser-Side `4 MiB` Wipe, OPFS A/B WAL, and Cold Start

The browser linear-memory signer pays its own explicit hardening costs (`browserstack-wasm-signing-benchmarks.json`, `L0`):

- **`4 MiB` linear-memory wipe check (`0.18–8.60 ms` p50 `orReduceOnly`, `OR = 0`, tail tamper `0x40` rejected):** After zeroing the `8 KiB` secret arena, the host scans all `4 MiB` of linear memory via an unrolled `BigUint64Array` OR-reduction before releasing a signature. On iOS 27 Safari (iPhone 16 Pro Max, `8.60 ms`) and macOS Safari 27.0 (`6.46 ms`), that check runs roughly `20×–30×` longer than the `0.20–0.44 ms` signing kernel itself, compared with `2.39 ms` on Galaxy S24 Chrome and `0.18–0.59 ms` on desktop Firefox, Chrome, and Edge.
- **Persistent OPFS A/B WAL (`18.7–100.3 ms` on `P256TranscriptP1363`):** Synchronous flash flushing dominates persistent signing latency (`100.3 ms` Galaxy S24 Chrome, `83.1 ms` Windows 11 Chrome, `55.8 ms` Windows 11 Edge, `32.6 ms` iPhone 16 Pro Max, `27.4 ms` macOS Safari, `18.7 ms` macOS Firefox).
- **Cold-start single-attempt isolation (`16.6–66.9 ms`):** Signing without a pre-warmed zero-secret standby worker pays worker creation, hash verification, and Wasm instantiation (`16.6–48.9 ms` on `CIP-49`, up to `66.9 ms` on Windows 11 Chrome 158 `BIP-340`).

---

## 4. Engineering Lessons From the Failure-Mode Register

Six recorded regressions in the project's failure-mode register permanently shaped Silverfire's performance-security architecture:

- **Boxed-struct allocator pathology (historical, commit `d7f5d8f`):** Eliminated per-operation heap allocation in field math by standardizing on flat `9×29-bit` mutable `Fe9` workspaces before native kernels were built.
- **Unchecked raw-buffer encapsulation (`CAG-02`):** Replaced raw `FixedArray[UInt64]` public `fe9_*` entry points with opaque `Fe9Secp256k1`/`Fe9P256` wrappers enforced by Warden with no measured slowdown.
- **Non-atomic reference counting under multicore:** Ruled out `pthreads`, raw `fork()`, and browser `SharedArrayBuffer`, producing verify-only `posix_spawn+exec` `selune_mcw` workers (`0` secret symbols) and transferable-buffer Web Workers.
- **Pin drift during optimization passes:** Coupled every edit on MARS-pinned crypto files to proof-mirror synchronization (`WD-DRIFT-001`) and `code_pin` SHA-256 verification.
- **Thread-stack secret schedules and secret-escape APIs:** Moved C11 DRBG/SHA-256 scratch into the `768 B` locked `sf_sign_workspace_t`, deleted `ScopedSecretBuffer::read_bytes`, and added permanent negative static gates (`WD-API-001`, `WD-ARENA-001`).
- **RFC 6979 early-break timing and arbitrary-order oracles:** Replaced early-break candidate loops with the fixed-window `SF-01` schedule, curve-order allowlist, and 3-lane Clang/GCC/LLVM-IR checks (`WD-CAG-006`).

---

## 5. Evidence Ceiling, Open Boundaries, and Reference Links

### 5.1 Scope Limits, `v0.3.2` Deferred Work, and Permanent Trust Boundaries

- **Out-of-scope external engines:** AWS-LC, BoringSSL, AVX-512 IFMA multi-buffer implementations, and GPU batch verifiers were not measured in this harness.
- **Evidence ceiling (`L2`):** Both the x86-64 Jasmin kernels and the ARM64 C11 hybrid are capped at `L2`; no empirical timing or benchmark measurement in this chapter raises that level.
- **Deferred to `v0.3.2` (ordinary open implementation rows, zero release-proof credit):**
  - `JasminSf002` (*Deterministic Code Generation*): `8/9` Jasmin assembly outputs are dual-host bit-identical; `1/9` public verify artifact (`p256_point_pub_x86_64`) remains host-pinned until `9/9` cross-host byte parity is achieved.
  - `JasminSf018` (*Machine-Code Constant-Time Scope*): linked binary relational checking (`BINSEC/Rel`) of control flow, addresses, and erasure across final linked release objects remains open under the `L2` ceiling.
- **Permanently `NonUpgradableEvidence` (`upgradable = false`, 6 rows):**
  - `JasminSf023`: silicon operand-independent timing contracts (`A4`: Intel `DOITM`, ARM `PSTATE.DIT`).
  - `JasminSf024`: unlinked Coq constant-time preservation over the live `v2026.09.0` compiler cone.
  - `WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049`: browser/OS integrity, OS process placement, host/OS erasure beneath the `4 MiB` Wasm linear memory, and whole-store rollback freshness.

### 5.2 Where to Look Up Full Telemetry, Digests, and Runbooks

- **Receipt SHA-256 registry, table digests, evidence lattice, and boundary catalog:** [`manual/reference.md`](../manual/reference.md)
- **Benchmark execution, `dudect`, and Jasmin verification recipes:** [`manual/how-to-guides.md`](../manual/how-to-guides.md)
- **Full 17-row multicore scaling & 6-device BrowserStack matrices:** [`audit/07-multicore-silverfire-mt-schnorr-msm.md`](../audit/07-multicore-silverfire-mt-schnorr-msm.md) · [`audit/08-wasm-linear-memory-signer-browserstack.md`](../audit/08-wasm-linear-memory-signer-browserstack.md)
- **Pinned Final RC JSON receipts (`c4ebcfd`):** `openspec/changes/selune-ecdsa/receipts/`, `openspec/changes/selune-wasm-signing/receipts/`, and `bindings/wasm-signer/dist/playwright_e2e_receipt.json`
