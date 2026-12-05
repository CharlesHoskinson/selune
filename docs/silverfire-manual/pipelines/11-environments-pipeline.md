# About the Silverfire Multi-Environment Execution Pipeline

> **Diátaxis Quadrant:** `Explanation` (Orthogonal Architectural Pipeline 2)
> **Release Baseline:** Selûne `v0.3.1` ("Silverfire Crucible") · Final RC Receipt Commit `c4ebcfd` (`c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`)
> **Evidence Ceiling:** `L2` for Jasmin x86-64 and the ARM64 hybrid (see [Silverfire ECDSA Technical Reference](../manual/reference.md) for the non-upgradable `L0`–`L3` lattice and receipt registry)

---

## 1. Three Orthogonal Axes: Backend, Deployment Interface, and Permitted Operation

Forking the math per platform risks silent curve, DER, or low-S divergence; shipping private-key code into garbage-collected runtimes forfeits zeroization, page locking, and timing control.

Silverfire addresses both risks by holding **one** MoonBit algebraic and protocol core (`libs/crypto_field/`, `libs/crypto_curve/`, `libs/crypto_ecdsa/`, `libs/crypto_codec/`) as the semantic anchor and organizing deployment across **three orthogonal axes** rather than treating every deployment lane as an identical peer runtime:

1. **Execution Backend** — where the cryptographic math runs:
   - **Linux x86-64 Native** (`Jasmin v2026.09.0` ADX/BMI2 + guarded C11 vault)
   - **Linux ARM64 Native** (linked C11 `__uint128_t` hot paths + live `PSTATE.DIT` + standalone stock ARMv8-A Jasmin leaves + guarded C11 vault)
   - **Pure Portable MoonBit** (`wasm-gc`, `wasm`, `js`, zero C/ASM)
   - **Opt-In Linear-Memory Wasm Signer** (`libs/crypto_wasm_signer/`, compiled strictly to `--target wasm` linear memory, separate from `libs/crypto_ecdsa/`)
2. **Deployment Interface** — how host software reaches a backend:
   - **Direct MoonBit Library Calls** (in-process on native or portable targets)
   - **Process-Isolated Multicore Worker Pool** (`silverfire_mt` / `selune_mcw` over `AF_UNIX` `SFMT-v1`, running the native verify-only closure)
   - **Frozen C11 ABI Fanout (`libsilverfire.so.1`)** for **C11, C++20, Rust, and Haskell** (`18` `sf_*` exports, delegating public verification to `selune_mcw` with zero MoonBit runtime in the host process)
   - **Separate TypeScript / Browser Worker Lane (`@silverfire/crypto`)** (`bindings/ts/index.mjs`, `ecdsa_worker_verifier.mjs` over portable `wasm-gc`/`js` via `libs/silverfire_mt_web` — does **not** link `libsilverfire.so.1`)
   - **Isolated Browser Dedicated Worker** (`bindings/wasm-signer/` with COOP/COEP isolation, `WeakMap` module provenance, OPFS A/B WAL, and WebCrypto P-256 framing)
3. **Permitted Operation** — which capabilities the build and link boundaries allow:
   - **Verify + Guarded Native Sign & Durable Custody** (Linux x86-64 and ARM64 native backends)
   - **Strictly Public Verify-Only** (`selune_mcw`, v1.0 public `libsilverfire.so.1` client, pure portable MoonBit targets, and the separate TypeScript worker lane)
   - **Opt-In Single-User Browser Sign** (separate linear-memory Wasm signer package + WebCrypto P-256)

![Silverfire Multi-Environment Execution Pipeline](diagrams/environments-pipeline.svg)

[Open full-size SVG diagram](diagrams/environments-pipeline.svg)

<details>
<summary>Text equivalent of the multi-environment execution pipeline diagram</summary>

- **Single Source Core (`MOONBIT CORE`)**
  - *Algebra & Curves:* `crypto_field`, `crypto_curve`, `Fe9 (9×29)`, `secp256k1`, `P-256`, GLV/Comb, RCB, SafeGCD; verify table `192 KiB` (vs `1 MiB`).
  - *Protocol & Profiles:* `crypto_ecdsa`, `crypto_codec`, CIP-49, Bitcoin DER, P-256, BIP-340 Schnorr, `ecrecover`; signing comb `22 KiB` (vs `86 KiB`).
  - *Build & Link Boundary Gates:* (1) `moon.pkg` target maps (`native` routes to guarded C11 vault; `wasm`/`wasm-gc`/`js` exclude the native vault at build time and return `Err(ForbiddenCapability)` at runtime on the public API), (2) linker `--gc-sections` + `nm -a` symbol audit, (3) C ABI version script (`18` `sf_*`), (4) SHA-256 artifact and table digest pins.
  - *Scoped Assurance Roots:* Lean 4 (`215 + 38`, `L3` model), dual-prelude `moon prove` (`L2`), CBMC (`2,536` C11 + `11,753` ARM64 properties), `dudect` (`L0`, `bf99c7a7`, `4/4`), `0` flagged findings across `114` CT symbols and `31` zero-branch CT kernels.
- **Execution Backends and Deployment Interfaces**
  1. **Linux x86-64 Native [Backend · Direct MoonBit]:** `Jasmin v2026.09.0` ADX/BMI2 + `768 B` `mlock`ed C11 vault; x86 DOITM is open/unattested (`SFJ_DIT_ASSUMED`). Verify wins: **16.13** vs `17.65 µs` (`secp256k1`), **29.09** vs `37.98 µs` (`P-256`). Guarded sign losses: `12.99` vs **12.40 µs** (`secp256k1`), `15.73` vs **14.81 µs** (`P-256`). Durable `wal.v3`: `71.99` / `89.40 µs`. Full Wycheproof `secp256k1`: `4.66` vs **3.18 ms**. Permitted: Verify + Guarded Sign (`dudect |t| <= 3.607`; open `v0.3.2`: `JasminSf018`, `JasminSf002`; permanent: `JasminSf023`, `JasminSf024`).
  2. **Linux ARM64 Native [Backend · Direct MoonBit]:** Linked C11 `__uint128_t` hot paths + live `PSTATE.DIT` bit-24 readback; standalone stock Jasmin ARM leaves (`43`-mnemonic compiler subset). Verify wins: **18.09** vs `18.60 µs` (`secp256k1`), **33.84** vs `38.10 µs` (`P-256`). Guarded sign losses: `19.24` vs **14.19 µs** (`secp256k1`), `21.54` vs **14.72 µs** (`P-256`). Durable `wal.v3`: `103.81` / `121.30 µs`. Full Wycheproof `secp256k1`: `5.08` vs **3.22 ms**. Permitted: Verify + Guarded Sign (`dudect |t| <= 4.284`; open `v0.3.2`: `JasminSf018`; permanent: `JasminSf023`, `JasminSf024`).
  3. **Multicore Isolated Pool [Interface · Native Verify]:** `posix_spawn+exec` `selune_mcw` over `AF_UNIX` `SFMT-v1`, zero shared mutable state, `--gc-sections`, `W`-invariant merge. Exact `3U` CIP-49: `516,649/s` (24w x86-64, `8.15×`), `518,153/s` (16w ARM64, `8.15×`). BIP-340 x86-64 grouped: `553,812/s` (`7U` exact), `1,671,495/s` (`8U` opt-in probabilistic). Conway 4,000-tx: `8,828 tx/s` x86-64, `3,715 tx/s` ARM64. Permitted: Verify-Only, `0` secret symbols (`nm -a`), `table_digest` `aa6136bd` (`x86-64 == ARM64`).
  4. **4A. Frozen C11 ABI Fanout [Interface · Native SDKs]:** C11, C++20, Rust, Haskell via `libsilverfire.so.1` (`18` `sf_*` exports), branching from `selune_mcw` with zero MoonBit runtime in host; ASan/UBSan/TSan clean; exact 3-way verify outcomes; `sizeof`/`alignof` layout checks; shared `ffi/conformance/vectors.json`. Permitted: Verify-Only client in `v1.0` (`sf_signer_*` returns `SF_ERR_UNSUPPORTED`); separate from the TypeScript/browser lane.
  5. **Pure Portable MoonBit [Backend · `wasm-gc`/`wasm`/`js`]:** 100% pure MoonBit, zero C/ASM; `moon.pkg` excludes the native vault at build time, and `vault_managed.mbt` returns `Err(ForbiddenCapability)` at runtime on the public API. Verify (`x86-64`/`ARM64`): `secp256k1` `55.50`/`63.06 µs` (`wasm-gc`), `62.79`/`77.43 µs` (`wasm`), `2,640`/`1,904 µs` (`js`); `P-256` `109.27`/`130.17 µs` (`wasm-gc`), `115.50`/`144.01 µs` (`wasm`), `6,069`/`4,481 µs` (`js`). Permitted: Verify-Only by policy (`ECDSA-015`).
  6. **4B. TypeScript Worker Lane [Interface · Web/Node]:** `@silverfire/crypto` (`ecdsa_worker_verifier.mjs`, `mt_web`), branching from Pure Portable MoonBit (`wasm-gc`/`js`) and **not** linking `libsilverfire.so.1`. Zero `SharedArrayBuffer` / COOP-COEP requirement; transferable buffers; strict `opKind`/`profileCode` check; shared `ffi/conformance/vectors.json`. Permitted: Verify-Only Web SDK (`SF_CAP_CUSTODY_SIGN` bit unset, no signing API; web-pool scaling unpinned in `c4ebcfd` Final RC).
  7. **6. Linear-Memory Browser Signer [Separate Opt-In]:** `231,718 B` linear-memory `wasm` (`f487f959`), immutable Worker (`9555b74d`), `COI Y/Y`, zero-GC inside the Wasm module, OPFS A/B WAL, WebCrypto `P-256`. `6/6` BrowserStack targets (4 desktop browsers, 2 real phones), `90/90` Check F local oracle pass; kernel `0.20–0.26 ms` Safari, `0.28–0.44 ms` iPhone 16 Pro Max; `4 MiB` observed linear-memory wipe `OR = 0` (tail `0x40`). Permitted: Opt-In Browser Sign (permanent: `WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049`; open empirical: `WasmSign051`).
- **Scoped Parity Evidence Map (4 Anchors)**
  1. *Workload Sanity `1305428567` `[1, 2, 5]`*: 4 MoonBit targets + 5 reference runtimes on supported operations; headline Wycheproof suites `464 + 484 = 948` strict vectors; separately pinned 4-target oracle corpus `1,938/1,938`.
  2. *Public-Table Identity `aa6136bd` `[3, 4A]`*: `x86-64 == ARM64` `selune_mcw` `table_digest`, verified on C11 ABI worker handshake (artifact identity, not fixture replay).
  3. *Batch & FFI Conformance `[3, 4A, 4B]`*: `parity_all_w = true` (`W = 1..24` x86-64, `W = 1..16` ARM64), exact `3U`/`5U`/`7U` vs opt-in probabilistic `8U` receipts; `ffi/conformance/vectors.json` across C11 ABI and TypeScript SDK.
  4. *Independent Oracle Check F `[6]`*: `90/90` PASS (`6` BrowserStack targets × `15` cases) via `verify_oracle.mjs` (OpenSSL + pure BIP-340). Separate from output parity: `8/9` `.s` build reproducibility (`JasminSf002`) and `L0` `dudect` (`bf99c7a7`).

</details>

<details>
<summary>Mermaid architectural source equivalent</summary>

```mermaid
flowchart LR
  subgraph CORE["Single MoonBit Core (libs/crypto_field · crypto_curve · crypto_ecdsa · crypto_codec)"]
    ALG["Algebra & Protocol<br/>Fe9 (9x29) · secp256k1 · P-256<br/>CIP-49 · Bitcoin DER · BIP-340"]
    GATE["Build & Link Boundary Gates<br/>moon.pkg target maps · --gc-sections + nm -a<br/>C ABI version script · SHA-256 pins"]
    ALG --> GATE
  end

  E1["1. Linux x86-64 Native [Backend]<br/>Jasmin v2026.09.0 ADX/BMI2 + 768 B mlock vault<br/>x86 DOITM: open/unattested (SFJ_DIT_ASSUMED)<br/>Verify win: 16.13/29.09 us · Sign loss: 12.99 vs 12.40 / 15.73 vs 14.81 us"]
  E2["2. Linux ARM64 Native [Backend]<br/>Linked C11 __uint128_t + live PSTATE.DIT + standalone ARM Jasmin leaves<br/>Verify win: 18.09/33.84 us · Sign loss: 19.24 vs 14.19 / 21.54 vs 14.72 us"]
  E3["3. Multicore Isolated Pool [Interface: Native Verify]<br/>posix_spawn+exec selune_mcw · 0 secret symbols (nm -a)<br/>3U CIP-49: 516,649/s x64 · 518,153/s ARM64 (8.15x)<br/>BIP-340 x64 grouped: 553,812/s 7U exact · 1,671,495/s 8U opt-in prob."]
  E4A["4A. Frozen C11 ABI Fanout [Interface: Native SDKs]<br/>C11 · C++20 · Rust · Haskell -> libsilverfire.so.1 (18 sf_*)<br/>v1.0 public client: verify-only (sf_signer_* -> SF_ERR_UNSUPPORTED)"]
  E5["5. Pure Portable MoonBit [Backend: wasm-gc, wasm, js]<br/>Verify-only: 55.50/63.06 us (gc) · 62.79/77.43 us (wasm) · 2,640/1,904 us (js)<br/>Build excludes native vault; public API returns Err(ForbiddenCapability) at runtime"]
  E4B["4B. Separate TypeScript Worker Lane [Interface: Web/Node]<br/>@silverfire/crypto (ecdsa_worker_verifier.mjs over portable wasm-gc/js)<br/>Does NOT link libsilverfire.so.1 · CUSTODY_SIGN bit unset · no sign API"]
  E6["6. Opt-In Linear-Memory Browser Signer [Separate Package]<br/>231,718 B linear wasm (f487f959) · Worker 9555b74d · COI Y/Y · OPFS WAL<br/>6/6 BrowserStack (4 desktop, 2 real phones) · 4 MiB observed linear-memory wipe OR=0"]

  P1["Parity 1: Workload Sanity 1305428567<br/>4 MoonBit + 5 refs on supported ops<br/>Headline WP 464+484=948 · 4-target corpus 1,938/1,938"]
  P2["Parity 2: Public-Table Identity aa6136bd<br/>x86-64 == ARM64 selune_mcw table_digest<br/>Verified on C11 ABI handshake"]
  P3["Parity 3: Batch & FFI Conformance<br/>parity_all_w=true (exact 3U/5U/7U vs opt-in prob. 8U)<br/>ffi/conformance/vectors.json (C11 ABI + TS)"]
  P4["Parity 4: Check F Independent Oracle<br/>90/90 PASS (6 BrowserStack targets x 15 cases)<br/>verify_oracle.mjs (OpenSSL + pure BIP-340)"]

  GATE -->|"native + guarded vault"| E1
  GATE -->|"native + DIT readback"| E2
  GATE -->|"--gc-sections + nm -a"| E3
  E3 -->|"AF_UNIX SFMT-v1"| E4A
  GATE -->|"exclude vault -> vault_managed.mbt"| E5
  E5 -->|"portable wasm-gc/js"| E4B
  CORE -.->|"separate opt-in linear wasm pkg"| E6

  E1 --> P1
  E2 --> P1
  E5 --> P1
  E3 --> P2
  E4A --> P2
  E3 --> P3
  E4A --> P3
  E4B --> P3
  E6 --> P4
```

</details>

---

## 2. Capability and Trust Trade-Offs Across the Six Environments

Each environment serves a distinct combination of execution backend, deployment interface, and permitted operation, trading portability, throughput, and host-boundary controls explicitly. The summary table below maps those three axes; see [About the Silverfire Performance Engineering Pipeline](12-performance-pipeline.md) for complete benchmark tables and [Silverfire ECDSA Technical Reference](../manual/reference.md) for exact package lists, ABI signatures, and receipt digests.

| Env | Execution Backend | Deployment Interface | Permitted Operation | Open (`v0.3.2`) & Permanent Limits |
| :-: | :--- | :--- | :--- | :--- |
| **1** | Linux x86-64 Native (`Jasmin v2026.09.0` ADX/BMI2 + C11 vault) | Direct MoonBit library | Verify + Guarded Sign & Durable Custody | Open `v0.3.2`: `JasminSf018`, `JasminSf002` · Permanent (`upgradable = false`): `JasminSf023` (`A4`, x86 DOITM unattested), `JasminSf024` (unlinked Coq CT) |
| **2** | Linux ARM64 Native (linked C11 `__uint128_t` + standalone ARM Jasmin leaves) | Direct MoonBit library (DIT-gated) | Verify + Guarded Sign & Durable Custody | Open `v0.3.2`: `JasminSf018` · Permanent (`upgradable = false`): `JasminSf023` (`A4` `PSTATE.DIT`), `JasminSf024` (unlinked Coq CT) |
| **3** | Linux x86-64 / ARM64 Native (verify-only closure) | Process-isolated `selune_mcw` pool (`AF_UNIX` `SFMT-v1`) | Strictly Public Verify-Only (`0` secret symbols via `nm -a`) | By design: no signing/custody · Operational: POSIX `AF_UNIX`/`posix_spawn`, opt-in probabilistic `8U` |
| **4A** | Linux Native (`selune_mcw` via `SFMT-v1`) | Frozen C11 ABI (`libsilverfire.so.1`: C11, C++20, Rust, Haskell) | Verify-Only client in `v1.0` (`sf_signer_*` → `SF_ERR_UNSUPPORTED`) | `v1.0` client delegates verify to `selune_mcw`; guarded custody signing stays on native MoonBit vault |
| **4B** | Pure Portable MoonBit (`wasm-gc`, `js`) | Separate TypeScript Worker SDK (`@silverfire/crypto`, no `libsilverfire.so.1`) | Strictly Public Verify-Only (`CUSTODY_SIGN` bit unset, no sign API) | Runs over managed runtimes; web-pool scaling unpinned in `c4ebcfd` Final RC |
| **5** | Pure Portable MoonBit (`wasm-gc`, `wasm`, `js`) | Direct MoonBit library | Universal Verify-Only (runtime `Err(ForbiddenCapability)` on sign/vault) | Policy (`ECDSA-015`): no managed-GC signing; `js` arithmetic overhead vs `wasm-gc` |
| **6** | Opt-In Linear-Memory Wasm (`libs/crypto_wasm_signer/`, `231,718 B`) | Isolated Browser Dedicated Worker + OPFS A/B WAL + WebCrypto `P-256` | Opt-In Single-User Browser Sign (`secp256k1`/`BIP-340` Wasm; `P-256` WebCrypto) | Permanent (`upgradable = false`): `WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049` · Open empirical: `WasmSign051` |

### 2.1 Linux x86-64 Native

The x86-64 native backend uses assembly emitted by Jasmin `v2026.09.0`—whose semantic preservation is proved in Coq—with ADX/BMI2 (`MULX`/`ADCX`/`ADOX`) arithmetic over a `192 KiB` verification table (against `1 MiB` for `libsecp256k1 v0.8.0` window 15) and a `22 KiB` signing comb (against `86 KiB`), decompressing 33-byte SEC 1 public keys on every verification call.

- **Measured wins and losses (lower median bolded in every pair):** On single-core verification, Silverfire leads `libsecp256k1 v0.8.0` on `secp256k1` (**16.13** vs `17.65 µs`, **1.09×**) and OpenSSL `3.6.5` on `P-256` (**29.09** vs `37.98 µs`, **1.31×**). On guarded `mlock`ed signing, Silverfire trails both references: `secp256k1` `12.99` vs **12.40 µs** (`0.95×`) and `P-256` `15.73` vs **14.81 µs** (`0.94×`), while durable custody (`wal.v3` + immediate rollback anchor + `CRYPTO-Q4` stored-`Q` self-verify) takes `71.99 µs` (`secp256k1`) and `89.40 µs` (`P-256`). Across the Wycheproof v1 strict suites, Silverfire leads on valid subsets (`secp256k1` valid `162/162` **2.69** vs `2.87 ms`; `P-256` valid `174/174` **5.30** vs `6.61 ms`) and trails on full suites (`secp256k1` full `464/464` `4.66` vs **3.18 ms**; `P-256` full `484/484` `9.47` vs **7.64 ms**).
- **Capability and timing posture:** Supports full verification, guarded signing, and durable custody. Inside the guarded C11 signing path tested by the arena suite, the DRBG/HMAC/SHA-256 message schedule (`sha_w[64]`) and signing scalars sit in a single `768 B` `mlock`ed `sf_sign_workspace_t` bordered by `PROT_NONE` guard pages with `MADV_DONTFORK`, `MADV_DONTDUMP`, and volatile-checked `explicit_bzero` (unaccelerated portable fallback signing uses separate scratch). Runtime `CPUID` leaf 7 EBX gates ADX/BMI2 dispatch. Crucially, x86-64 hardware DOITM is **open and unattested** (`sfj_dit_posture()` returns `SFJ_DIT_ASSUMED`), while `L0` dual-host `dudect` stays within `|t| <= 3.607` (idle) and `|t| <= 3.430` (16-worker saturated) with `0` flagged findings across `114` scanned CT symbols and `31` zero-branch kernels.
- **Open, permanent, and operational limits:** **Open, deferred to `v0.3.2`:** `JasminSf018` (linked relational binary control-flow, address, and erasure verification on release objects) and `JasminSf002` (`1/9` host-pinned `.s` reproducibility exception on public `gen/x86_64/p256_point_pub.s`). **Permanent (`JasminSf023`, `JasminSf024`, `upgradable = false`):** silicon timing contract `A4` (including unattested x86 DOITM) and Linux/host TCB; Coq constant-time preservation is not machine-linked into Jasmin `v2026.09.0` and earns zero artifact credit (alongside standard cryptographic assumptions `A1`–`A3`). **Operational:** the `60 KiB` combined arena footprint (HMAC, general, and vault arenas) assumes a `64 KiB` `RLIMIT_MEMLOCK` deployment budget.

### 2.2 Linux ARM64 Native

On ARM64, stock Jasmin `v2026.09.0`'s ARMv8-A compiler backend exposes only `43` scalar mnemonics (omitting `UMULH`/`SMULH`, `SBC`/`SBCS`, SIMD/vector instructions, selective `SLH`, and `jasmin-checksafety`). Because that restriction belongs to the compiler backend rather than the ARMv8-A ISA, Silverfire cleanly separates two ARM64 artifacts: **linked C11 `__uint128_t` hot paths** (`libs/crypto_jasmin/csrc/aarch64/`, checked by the 3-lane GCC `.s` / Clang `.s` / Clang `.ll` verifier `verify_arm64_ct_asm.sh` and `11,753` CBMC/Bitwuzla field and point properties) execute production field and point operations, while **standalone stock ARMv8-A Jasmin CT leaves** (`libs/crypto_jasmin/jazz/aarch64/sfj_arm_leaves.jazz`: `sfj_arm_add256_ct`, `sfj_arm_cselect256_ct`, `sfj_arm_table_select_ct`) supply standalone reviewed add/select differential evidence.

- **Measured wins and losses (lower median bolded in every pair):** On single-core verification, Silverfire leads `libsecp256k1 v0.8.0` on `secp256k1` (**18.09** vs `18.60 µs`, **1.03×**) and OpenSSL `3.6.5` on `P-256` (**33.84** vs `38.10 µs`, **1.13×**). On guarded signing, Silverfire trails both references: `secp256k1` `19.24` vs **14.19 µs** (`0.74×`) and `P-256` `21.54` vs **14.72 µs** (`0.68×`); durable custody runs in `103.81 µs` (`secp256k1`) and `121.30 µs` (`P-256`). On Wycheproof v1 strict suites, Silverfire leads on valid subsets (`secp256k1` valid `162/162` **2.90** vs `2.92 ms`; `P-256` valid `174/174` **5.83** vs `6.63 ms`) and trails on full suites (`secp256k1` full `464/464` `5.08` vs **3.22 ms**; `P-256` full `484/484` `10.99` vs **7.69 ms**).
- **Capability and timing posture:** Matches x86-64's guarded C11 vault discipline and adds mandatory runtime `HWCAP_DIT` gating: `sfj_vault_ct_available()` falls back to the baseline path if `HWCAP_DIT` is absent, and constant-time signing brackets execution with `sfj_arm_dit_enter`/`sfj_arm_dit_leave` verified by live `MRS s3_3_c4_c2_5` bit-24 readback (`sfj_arm_dit_is_active()`). Empirical `L0` `dudect` stays within `|t| <= 3.194` (idle) and `|t| <= 4.284` (16-worker saturated).
- **Open, permanent, and operational limits:** **Open, deferred to `v0.3.2`:** `JasminSf018` (linked relational binary CT/address/erasure check on release objects, recorded in `JASMIN-MANIFEST.json` and `openspec/changes/selune-jasmin-silverfire/obligations.mars`). **Permanent (`JasminSf023`, `JasminSf024`, `upgradable = false`):** silicon timing contract `A4` (`PSTATE.DIT` microarchitectural contract), OS TCB, and unlinked Coq constant-time preservation earning zero artifact credit. **Operational:** `60 KiB` total across arenas under a `64 KiB` `RLIMIT_MEMLOCK` budget.

### 2.3 Multicore Process-Isolated Pool (`silverfire_mt` / `selune_mcw`)

MoonBit's native heap uses single-threaded, non-atomic reference counting. Rather than sharing mutable objects across threads, `libs/silverfire_mt/` scales public verification across cores with zero shared mutable state by spawning persistent `selune_mcw` worker processes (`posix_spawn` + `exec`) over nonblocking `SOCK_CLOEXEC` `AF_UNIX` `SFMT-v1` sockets.

- **Measured throughput (Final RC `c4ebcfd`):**
  - Exact `3U` `secp256k1` CIP-49 (`4,096` items): **516,649/s** (`8.15×` vs serial on 24w x86-64) and **518,153/s** (`8.15×` on 16w ARM64).
  - Exact `5U` `P-256` DER (`4,096` items): **286,854/s** (`10.41×` on 24w x86-64) and **268,942/s** (`9.51×` on 16w ARM64).
  - Exact `7U` `BIP-340` Schnorr (default): **553,812/s** grouped (`8,192`) / **401,332/s** distinct (`4,096`) on 24w x86-64; **485,020/s** grouped / **327,182/s** distinct on 16w ARM64.
  - Opt-in probabilistic 128-bit `8U` `BIP-340` Schnorr: **1,671,495/s** grouped (`8,192`) / **721,126/s** distinct (`4,096`) on 24w x86-64; **1,239,709/s** grouped / **645,445/s** distinct on 16w ARM64.
  - Cardano Conway 4,000-tx block: **8,828 tx/s** (`20.24×`, x86-64) and **3,715 tx/s** (`10.82×`, ARM64).
- **Capability boundary and limits:** Strictly public verify-only. Link-time dead-code stripping (`-Wl,--gc-sections`) removes unused vault code, and `nm -a` confirms `0` secret/CT/sign/comb/vault/DIT symbols (`0` forbidden secret or sign matches across `1,571` x86-64 and `1,476` ARM64 defined symbols in the scaling receipts — a link-closure symbol audit rather than a runtime memory-isolation proof). `W`-invariant merge outcomes (`canonical_digest`, `first_error_slot`) are modeled in `silverfire_multicore.qnt` with `8/8` multicore mutants (`MTM1`–`MTM8`) killed. **Operational limits:** requires POSIX/Linux `AF_UNIX` + `posix_spawn`; IPC framing adds latency on tiny batches (`< 64` items); `8U` is explicitly opt-in probabilistic 128-bit linear-combination batching (falling back deterministically to exact checks when per-index attribution is needed on invalid batches).

### 2.4 Host Language Deployment Interfaces: Frozen C11 ABI (4A) vs. Separate TypeScript Worker Lane (4B)

Silverfire exposes two distinct deployment interfaces for host languages—one native ABI fanout over `selune_mcw` and one separate web/Node worker lane over portable MoonBit—so callers never embed a conflicting runtime or blur native and managed capabilities:

- **4A. Four Native FFI SDKs on One Frozen C11 ABI (`libsilverfire.so.1`):** C11, C++20 (`sf::Context`, `sf::MtPool`), Rust (`#![no_std]` `silverfire-sys` and safe `silverfire`), and Haskell (`silverfire-cardano` using `ccall safe` for GHC `+RTS -N` Plutus V3 CIP-49) link `libsilverfire.so.1` (`ffi/c/include/silverfire.h`, `18` version-script `sf_*` exports) with **zero MoonBit runtime linked into the caller process**. The v1.0 public client delegates verification over `SFMT-v1` to `selune_mcw` (verifying `build_digest` and `table_digest` during handshake), separates transport status from exact 3-way verification outcomes, validates struct `sizeof`/`alignof` alignment across C, Rust, and Haskell (`sf_abi_layout_check`), traps unsafe host `fork()`, and passes ASan, UBSan, and TSan checks. In the `v1.0` public client, active capabilities cover SHA-256, public ECDSA verification, and the multicore pool; the reserved custody entry points (`sf_signer_open`, `sf_signer_sign_transcript`, `sf_signer_close`) return `SF_ERR_UNSUPPORTED`, keeping guarded custody signing on the native Linux x86-64 / ARM64 MoonBit vault.
- **4B. Separate TypeScript / Browser Worker Lane (`@silverfire/crypto`):** `bindings/ts/index.mjs` and `ecdsa_worker_verifier.mjs` wrap `libs/silverfire_mt_web` over **portable MoonBit (`wasm-gc`/`js`)** and do **not** link `libsilverfire.so.1`. They transfer byte buffers across Web Workers with zero `SharedArrayBuffer` and zero COOP/COEP header requirements, enforcing strict operation/profile agreement. For constant compatibility with the C header, `bindings/ts/index.mjs` defines the `SF_CAP_CUSTODY_SIGN` bitmask constant while `SF_WEB_CAPABILITIES` leaves that bit unset, and `bindings/ts/` exports no signing APIs. *(Web-pool throughput figures are excluded here because no web-pool scaling receipt is part of the six `c4ebcfd` Final RC receipts.)*

### 2.5 Pure Portable MoonBit (`wasm-gc`, `wasm`, `js`)

The portable MoonBit targets run 100% pure MoonBit with zero C, zero assembly, and zero native dependencies across browsers, serverless isolates, Node.js, and Wasm runtimes. Single-core verification medians (x86-64 / ARM64 host): `secp256k1` takes `55.50` / `63.06 µs` on `wasm-gc`, `62.79` / `77.43 µs` on `wasm`, and `2,640.35` / `1,903.72 µs` on `js`; `P-256` takes `109.27` / `130.17 µs` on `wasm-gc`, `115.50` / `144.01 µs` on `wasm`, and `6,069.00` / `4,481.12 µs` on `js`.

- **Capability boundary and policy:** At build time, `libs/crypto_ecdsa/moon.pkg`'s `targets` map removes the native vault and C/ASM implementation on `["wasm", "wasm-gc", "js"]`, compiling `target_posture_managed.mbt` (`compile_time_signing_allowed() == false`) and `vault_managed.mbt` instead. At runtime, calling the managed public entry point `GuardedSecretVault::open_native_strict()` or any custody signing constructor/operation returns `Err(ProtocolErrorCode::ForbiddenCapability)`. Excluding production signing on managed-GC targets is an explicit architecture policy (`ECDSA-015`).

### 2.6 Dedicated Linear-Memory Browser/Mobile Wasm Signer (`libs/crypto_wasm_signer/`, `bindings/wasm-signer/`)

To support opt-in, single-user client-side signing on desktop and mobile browsers without placing signing scalars inside garbage-collected `wasm-gc` or JS heaps, Silverfire isolates browser signing into a separate package compiled strictly to linear-memory `--target wasm`: `231,718 B` (`f487f959`) executed inside an immutable Dedicated Worker (`9555b74d`, `1` fetch).

- **Measured behavior (Final RC `c4ebcfd`):** Passes `6/6` BrowserStack targets (**4 desktop browsers and 2 real phones**), with `secp256k1`/`BIP-340` kernel timings of `0.20–0.26 ms` on macOS Safari, `0.28–0.44 ms` on a real iPhone 16 Pro Max, `0.39–0.52 ms` on a real Samsung Galaxy S24, and a `0.24–0.80 ms` CIP-49 kernel span across all six targets (`9.2–21.9 ms` standby-warm E2E, `18.7–100.3 ms` persistent OPFS A/B WAL). Local Linux Chromium Playwright E2E passes `6/6` and Node conformance passes `16/16`. See [Performance Pipeline](12-performance-pipeline.md) for the full six-target table.
- **Scoped controls and boundaries:** The Wasm core imports one fixed 64-page (`4,194,304 B`) unshared `WebAssembly.Memory`, applies `128`-bit scalar blinding (`WasmSign031`, Lean 4 proved), Renes-Costello-Batina Alg 8/9 projective randomization, and SafeGCD30 (`20×30 = 600` steps), and runs an `8×`-unrolled `BigUint64Array` readback across the observed `4 MiB` linear memory (`OR = 0`, tamper tail probe `0x40` caught). The Dedicated Worker enforces live `crossOriginIsolated` (`COI Y/Y`), module-private `WeakMap` provenance (`VERIFIED_PINNED_MODULES`), exclusive `navigator.locks` around an HMAC-SHA256 authenticated OPFS A/B WAL, and non-extractable WebCrypto IndexedDB keys for browser `P-256` with Wasm framing. **Zero-GC and wipe claims apply strictly to the designated linear-memory Wasm module and verified application-owned buffers**—they never claim erasure of browser engine copies, JIT register spills, native host stacks, WebCrypto internals, swap, or crash dumps.
- **Permanent and open limits:** **Permanent (`upgradable = false`):** `WasmSign030` (host OS, browser binary, WebCrypto, authenticator/PRF, RNG, and served asset integrity), `WasmSign047` (OS process placement and speculative/JIT microarchitectural timing), `WasmSign048` (erasure beyond observed `4 MiB` linear memory and owned buffers), and `WasmSign049` (whole-origin-store snapshot rollback freshness). **Open empirical follow-up:** `WasmSign051` (`WasmSign051ScopedBrowserTiming`, scoped browser Welch t-test with `promotesToConstantTimeProof = false`).

---

## 3. Why Verification Is Universal While Managed-GC Targets Block Signing

The asymmetry between universal public verification and gated private-key signing follows directly from the memory and timing semantics of public versus secret cryptography.

### 3.1 Why Public Verification Travels Across Every Target

Signature verification takes strictly public inputs: a 33-byte SEC 1 compressed public key (or 32-byte x-only key for BIP-340), a message or 32-byte digest, and a DER, P1363, or 64-byte compact signature. Because no private key scalar enters the computation:

1. **No private-key memory-hygiene obligation:** Copies of intermediate `Fe9` (`9×29`-bit) field elements or Jacobian/XYZZ coordinates in a garbage-collected heap reveal no secret key material. (Any application-level confidentiality of the message itself remains outside the signature verifier.)
2. **Variable-time algebraic acceleration is sound:** Public verification can freely use wNAF (`w = 13`), GLV endomorphism decomposition (`192 KiB` verify table vs `1 MiB` in `libsecp256k1 v0.8.0` window 15), simultaneous multi-scalar multiplication, and early rejection on malformed DER or high-S signatures without creating a secret-key side channel.
3. **One semantic fallback contract across native and portable paths:** On `native` targets, `libs/crypto_ecdsa/moon.pkg` routes `verify_core_secp256k1_fast` and `verify_core_p256_fast` to `verify_native.mbt` (calling strictly public `sfj_mbt_*_verify_ecdsa` stubs in `libs/crypto_curve/sfj_pub_stub.c`), and to `verify_portable.mbt` on `["wasm", "wasm-gc", "js"]`. On native builds, any non-zero fast-path status falls back to `verify_core_secp256k1_portable` or `verify_core_p256_portable`, preserving the exact `InfinityResult` vs `VerifyEquationFailed` classification and non-ADX fallback across all four MoonBit backends.

### 3.2 Why Managed-GC Targets Exclude the Native Vault and Fail Closed at Runtime

Signing reverses every assumption above. Lattice attacks can recover a private key `d` if even small per-signature biases or partial bits of nonces `k` leak across repeated signatures, and unzeroed copies of `d`, RFC 6979 `K`/`V`, or SHA-256 message schedule state `sha_w[64]` left in swap, core dumps, forked children, or relocated heap nurseries create durable secret-exposure surfaces that application code cannot reliably locate or scrub. Managed runtimes (`wasm-gc`, GC-hosted `wasm`, and `js`) fail four custody requirements simultaneously:

- **Uncontrollable object relocation:** Compacting and generational collectors duplicate live objects across heap regions invisibly; application code cannot enumerate or zero old backing pages.
- **No OS memory-protection primitives:** `wasm-gc` and JavaScript runtimes expose neither `PROT_NONE` guard pages, nor `mlock`, nor `MADV_DONTFORK`, nor `MADV_DONTDUMP`, nor volatile-checked `explicit_bzero`.
- **Dynamic JIT recompilation and register spilling:** V8 Liftoff/TurboFan/Turboshaft, SpiderMonkey Ion, and JavaScriptCore FTL recompile hot loops, spill registers onto engine-managed native stacks, and transform branches dynamically.
- **No process-wide secret erasure:** Zeroing a JavaScript `TypedArray` only clears that view and cannot account for engine-internal copies or native stack frames.

Accordingly, `libs/crypto_ecdsa/` enforces signing exclusion in **two distinct steps** (never conflating build-time exclusion with a compile-time error on the public API):

1. **Build-time target exclusion:** `libs/crypto_ecdsa/moon.pkg`'s `targets` map compiles `target_posture_native.mbt` and `vault_native.mbt` (binding to the C11 `mbcrypto.c` guarded vault) **only** on `native`. On `["wasm", "wasm-gc", "js"]`, the build omits the native vault and C/ASM stubs completely and compiles `target_posture_managed.mbt` (`compile_time_signing_allowed() == false`) and `vault_managed.mbt` instead.
2. **Runtime fail-closed public API:** Because the public MoonBit entry point `GuardedSecretVault::open_native_strict()` remains callable across targets, invoking it—or invoking any managed custody signing constructor or operation—returns `Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)` at **runtime**, regardless of caller-supplied arguments (`target_posture_managed_wbtest.mbt`).

### 3.3 Why Environment 6 Exists as a Separate Opt-In Linear-Memory Package

Client-side browser and mobile wallets still need local signing without sending private keys to a remote server. Rather than weakening the `ForbiddenCapability` wall inside `libs/crypto_ecdsa/`, Silverfire isolates browser signing into a separate opt-in package (`libs/crypto_wasm_signer/` + `bindings/wasm-signer/`):

1. **Zero GC inside the designated Wasm module:** `libs/crypto_wasm_signer/` compiles strictly to linear-memory `--target wasm` (never `wasm-gc` or `js` for `wipe.mbt`, `entropy.mbt`, `hedged_nonce.mbt`, `blinding.mbt`, `signing.mbt`, or `engine.mbt`), keeping its `231,718 B` core inside one fixed 64-page unshared linear memory (`4,194,304 B`) with an explicit `4 MiB` wipe readback (`OR = 0`).
2. **Layered defense under an untrusted JIT host:** Because browser JITs cannot close hardware constant-time or host-erasure proofs (`WasmSign047`, `WasmSign048`), the linear-memory core combines `128`-bit scalar blinding (`WasmSign031`), projective randomization, constant-time comb multiplication, and SafeGCD30, while browser `P-256` delegates private-key custody to non-extractable WebCrypto IndexedDB handles with Wasm canonical framing.
3. **Explicit host containment and non-upgradable limits:** Dedicated Worker isolation (`COI Y/Y`, `WeakMap` module provenance, hashed immutable worker URLs, and OPFS A/B WAL) hardens the browser wrapper while keeping `WasmSign030`, `WasmSign047`, `WasmSign048`, and `WasmSign049` permanently open (`upgradable = false`) and `WasmSign051` open as empirical timing follow-up.

---

## 4. How Parity Evidence Covers the Environments

No single checksum covers every environment or operation. Instead, **four scoped parity anchors**—each tied to its declared fixture, algorithm, operation, and target subset—bind the verified outputs on frozen receipt commit `c4ebcfd`:

| Parity Anchor | What It Establishes | Fixture, Algorithm & Operation Scope | Covered Environments / Interfaces |
| :--- | :--- | :--- | :--- |
| **1. Workload Sanity Checksum (`1305428567`) + Wycheproof / Oracle Corpus** | Identical runtime XOR-accumulated outputs on supported ops; strict edge-case vector agreement | Supported operations across 4 MoonBit targets + 5 reference runtimes (`libsecp256k1 0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4`, `Nettle/Hogweed 4.0`, Node `node:crypto` wrapping OpenSSL); headline Wycheproof strict suites (`464 + 484 = 948` vectors); separately pinned 4-target oracle corpus (`1,938/1,938` Wycheproof vectors, digest `e65dc387...`) | **1** (x86-64 Native), **2** (ARM64 Native), **5** (Portable `wasm-gc`/`wasm`/`js`) |
| **2. Tested Public-Table Identity (`aa6136bd`)** | Bit-identical precomputed verification tables across CPU architectures | `table_digest` `aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974` across independently compiled x86-64 (`0c0cc270`) and ARM64 (`b53d5e05`) `selune_mcw` workers, verified during C11 ABI handshake (artifact identity, distinct from fixture verification) | **3** (`selune_mcw` x86-64 & ARM64), **4A** (`libsilverfire.so.1` handshake) |
| **3. Multicore Batch Receipts (`parity_all_w = true`) & FFI Conformance (`vectors.json`)** | `W`-invariant batch digests and error slots; uniform ABI wire profiles and 3-way outcomes | Multicore receipts across `W = 1..24` (x86-64) and `W = 1..16` (ARM64), explicitly separating **exact per-index** ops (`3U` CIP-49, `5U` P-256 DER, default `7U` BIP-340) from **opt-in probabilistic 128-bit** batching (`8U` BIP-340), plus Conway 4-epoch SMT `final_root`; separately, `ffi/conformance/vectors.json` for SHA-256 and public ECDSA verify | **3** (`silverfire_mt`), **4A** (C11/C++20/Rust/Haskell ABI), **4B** (TypeScript SDK `vectors.json`) |
| **4. Independent Local Oracle (`Check F`, `90/90` PASS)** | Cross-implementation verification of remote browser/mobile signatures | `15` profile/mode signing cases × `6` BrowserStack targets (4 desktop browsers, 2 real phones) on WASM `f487f959` / Worker `9555b74d`, verified locally by `bindings/wasm-signer/test/verify_oracle.mjs` (Node OpenSSL ECDSA + pure BIP-340 Schnorr), alongside local Chromium Playwright E2E (`6/6`) and Node conformance (`16/16`) | **6** (Opt-In Linear-Memory Browser/Mobile Wasm Signer) |

Two details in Anchor 1 and Anchor 3 deserve explicit separation:

- **Two distinct Wycheproof totals:** The two headline Wycheproof v1 strict benchmark replays contain **`464 + 484 = 948`** vectors per complete replay (`464/464` `secp256k1` strict DER + low-S, matching `libsecp256k1` where OpenSSL accepts 2 malleable vectors at `462/464`; `484/484` `P-256` strict DER). The **`1,938/1,938`** figure belongs to the separately pinned four-target frozen oracle corpus (`examples/oracles/ecdsa/frozen-corpus.json`, MARS evidence `EvOracleReplayFourTarget`, 4-target digest `e65dc387...`).
- **Exact vs. opt-in probabilistic multicore semantics:** Multicore receipts record `parity_all_w = true` separately for exact per-index verification (`3U`, `5U`, `7U`) and for opt-in probabilistic 128-bit BIP-340 batching (`8U`, which falls back deterministically to exact per-index verification when locating invalid items).

### 4.1 Separate from Output Parity: Build Reproducibility and `L0` Timing Evidence

Build reproducibility and timing measurements are important cross-host checks, but neither is output parity:

- **Assembly build reproducibility (`JasminSf002`, open for `v0.3.2`):** `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` records `8/9` generated `.s` artifacts as dual-host bit-identical across x86-64 and ARM64 build hosts. The single exception (`gen/x86_64/p256_point_pub.s`, public branchy verification assembly affected by OCaml `Hashtbl` renaming order) is explicitly host-pinned (`e5f48125...` committed ARM64 pin, `356e5a0f...` x86-64 regenerated pin) and checked against reference oracles (`50,000` random vectors/op in the field and `secp256k1` point suites; `531` `[k]G` edge cases plus randomized OpenSSL `3.6.5` differential vectors in the `P-256` point suite).
- **Empirical `L0` constant-time timing (`bf99c7a7`):** Four dual-host `dudect` receipts (`idle` and `16`-worker saturated load on x86-64 and ARM64) record `max |t| <= 4.284 < 4.5` while deliberate leaky negative controls fail loudly at `|t| = 89–2,105`, paired with `0` flagged findings across `114` scanned CT symbols and `31` zero-branch kernels.

---

## 5. How Build and Packaging Mechanics Enforce These Boundaries

Silverfire enforces capability separation structurally through four build and packaging mechanisms rather than runtime conventions:

1. **Compiler target maps (`moon.pkg`):** Route `libs/crypto_ecdsa/` builds to native guarded C/ASM vault files only on `native`, excluding them from `wasm`, `wasm-gc`, and `js` builds and wiring managed targets to `vault_managed.mbt` so public vault and signing calls return `Err(ForbiddenCapability)` at runtime.
2. **Linker section stripping and symbol audits (`--gc-sections` and `nm -a`):** Eliminate unreachable signing and vault code from `selune_mcw` and public verify-only objects, failing verification if any secret/CT/sign/comb/vault/DIT symbol appears (`0` secret symbols under `nm -a`; `0` forbidden matches across `1,571` x86-64 and `1,476` ARM64 defined symbols in the scaling receipts).
3. **Frozen C11 ABI version scripts and layout gates (`silverfire.map`, `sf_abi_layout_check`):** Hide internal symbols behind an allowlist of `18` `sf_*` exports for C11, C++20, Rust, and Haskell, check struct `sizeof`/`alignof` consistency across languages, fail closed with `SF_ERR_UNSUPPORTED` on `v1.0` public `sf_signer_*` calls, and keep the TypeScript worker SDK (`@silverfire/crypto`) entirely decoupled from `libsilverfire.so.1`.
4. **Cryptographic digest pins and isolation policies (`JASMIN-MANIFEST.json`, `wasm_manifest.json`, `table_digest`):** Bind generated assembly files, `selune_mcw` worker binaries and `table_digest` (`aa6136bd`), the `231,718 B` linear-memory Wasm binary (`f487f959`), and the immutable hashed Worker bundle (`9555b74d`) under strict COOP/COEP/CORP/OAC headers and `WeakMap` module provenance checks.

---

## 6. Where to Go Next

- **Detailed single-core, Wycheproof, multicore, and per-target BrowserStack benchmark tables and cost accounting:** [About the Silverfire Performance Engineering Pipeline](12-performance-pipeline.md)
- **The 11-stage assurance model, glue-gap taxonomy, and open/permanent boundary ledger:** [The 11-Stage Formal Assurance Pipeline](10-assurance-pipeline.md)
- **Component package map, ABI export signatures, error codes, manifests, and Final RC receipt SHA-256 registry:** [Silverfire ECDSA Technical Reference](../manual/reference.md)
- **Runnable build, test, symbol-audit, FFI, and deployment procedures:** [Silverfire How-To Guides](../manual/how-to-guides.md)
