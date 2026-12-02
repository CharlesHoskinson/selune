# Audit 05 — Silverfire Jasmin `v2026.09.0` x86-64 ADX/BMI2 & ARMv8-A Hybrid Engine

- **Diátaxis Quadrant:** `Reference` (Technical Assurance Audit)
- **Release & Commit Pins:** Selûne `v0.3.1` ("Silverfire Crucible"), publication commit `14a79220d36aee0f6cde6942e8048d939806a0b5` (tag `v0.3.1`); Final RC benchmark/receipt execution source `c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`; dual-host `dudect` CT source digest `bf99c7a7`
- **Audited Scope:** `libs/crypto_jasmin/` (`50` files), `openspec/changes/selune-jasmin-silverfire/` (`6` files), `spec/JasminSilverfireProofAudit.lean` (`552` lines), and native integration boundaries in `libs/crypto_curve/`, `libs/crypto_ecdsa/`, and `libs/crypto_ffi/`.
- **Evidence Lattice Ceiling:** `L2` (scoped implementation/compiled checks and bounded verification; `L0` for empirical timing/oracles/benchmarks; `38` standalone Lean 4 theorems strictly at `scope model` with zero promotion of implementation rows; `2` permanently open `NonUpgradableEvidence` trust boundaries).

---

## Executive Audit Summary

| Audit Pillar | Status | Verified Scope & Binding Evidence |
| --- | --- | --- |
| **Dual-Curve Jasmin `v2026.09.0` x86-64 Engine** | **PASS (`L2`)** | Production dual-curve (`secp256k1` + `NIST P-256`) Jasmin `v2026.09.0` ECDSA/BIP-340 engine — the only dual-curve ECDSA implementation among the surveyed Formosa/public Jasmin publications (`8` x86-64 `.jazz` -> `8` `.s`, `0` `.jinc`, `3,772` `mulx`, `7,299` `adcx`, `2,360` `adox`, `0` `div`/`idiv`, `9/9` `.note.GNU-stack`). `30/30` x86-64 `jasmin-ct --doit --sct`, `26/26` field `jasmin-checksafety`, `-stack-zero loopSCT` on all `6` secret/shared x86-64 units. |
| **ARMv8-A Hybrid Architecture & CT Gate** | **PASS (`L2`)** | Linked production ARM64 path uses single-TU C11 `__uint128_t` (`-O2 -fno-lto -mgeneral-regs-only`), `11,753/11,753` CBMC/Bitwuzla properties, `HWCAP_DIT` dispatch + live `MRS s3_3_c4_c2_5` bit-24 readback (`SFJ_DIT_ENFORCED` strictly from readback), and `verify_arm64_ct_asm.sh` (`3`-lane field TUs, `4`-lane point TUs + `4`-lane secret-branch negative control `exit 1`). `3/3` stock ARMv8-A Jasmin `--doit` leaves (`sfj_arm_leaves.jazz`) are standalone differential test artifacts not linked into production binaries (zero evidence credit for shipped ARM64 code). `Makefile` fail-closed (`4/4` negative controls) + `nm -a` zero-secret isolation. |
| **Cross-Host Reproducibility & Performance** | **PASS WITH PINNED EXCEPTION** | `8/9` generated `.s` artifacts dual-host bit-identical (`muninn` `aarch64` vs `huginn` `x86_64`); `1/9` (`p256_point_pub.s`) deterministically host-pinned (`e5f48125...` `aarch64` / `356e5a0f...` `x86_64`). Final RC (`c4ebcfd`) verify is faster in 4 of 4 pairs (**16.13** vs 17.65, **18.09** vs 18.60 µs `k1`; **29.09** vs 37.98, **33.84** vs 38.10 µs `P-256`). Guarded sign is slower in 4 of 4 pairs (12.99 vs **12.40**, 15.73 vs **14.81** µs x86-64; 19.24 vs **14.19**, 21.54 vs **14.72** µs ARM64); §3.2 records code-level workload differences, none individually timed. |
| **Formal Ledger, `L2` Ceiling & Open Rows** | **PASS WITH 7 AUDIT FINDINGS** | `38/38` standalone Lean 4.35.0 model theorems (`0 sorry`, standard axioms only) covering `7` `scope model` MARS rows; all `35` implementation/boundary rows honestly open (`L2` cap); `v0.3.2` deferrals (`JasminSf002`, `JasminSf018`, full-loop `jasmin-checksafety`) and permanent `NonUpgradableEvidence` (`JasminSf023`, `JasminSf024`) preserved. Live disk inspection identified `1` medium manifest-pin drift (`Makefile` SHA-256), `4` low findings, and `2` informational items (§5). |

---

## 1. Dual-Curve Jasmin `v2026.09.0` ECDSA Engine

### 1.1 Comparison Against Surveyed Formosa & Public Jasmin Publications

Primary-source cataloging of `formosa-crypto` and public Jasmin publications recorded in `docs/jasmin-crypto/sources/06-formosa-libjade-and-ecc-implementations.md:5-12` and `docs/jasmin-crypto/jasmin-ontology.json:239-249` identifies no published upstream `secp256k1` or `NIST P-256` ECDSA Jasmin library in that surveyed set. Silverfire (`libs/crypto_jasmin/`) is a production dual-curve ECDSA and BIP-340 Schnorr engine targeting Jasmin `v2026.09.0`.

| Dimension | `formosa-crypto/formosa-25519` | `formosa-crypto/formosa-libjade` | `formosa-crypto/libjbn` | Silverfire `libs/crypto_jasmin/` (`v0.3.1`) |
| --- | --- | --- | --- | --- |
| **Cryptographic Scope** | Curve25519 (`2^255 - 19`) X25519 scalar multiplication only (`docs/jasmin-crypto/sources/06-formosa-libjade-and-ecc-implementations.md:8,12`). | Post-quantum KEM/signatures & hashing: ML-KEM (FIPS 203), ML-DSA (FIPS 204), SHA-3/SHAKE (FIPS 202) (`06-...md:7`). | Generic parameterized BigNum & prime-field templates (`fp_mont@fp.jinc`, `fp_pm@fp.jinc`) + example Schnorr ZK (`06-...md:9`). | Dual-curve production ECDSA (`secp256k1` + `NIST P-256`), `secp256k1` BIP-340 Schnorr verify, compressed SEC 1 decompression, and guarded vault CT signing (`JASMIN-MANIFEST.json:4`). |
| **Source Topology** | Multi-file `.jazz` + `.jinc` includes (`mul4.jinc`, `reduce4.jinc`, `sqr4.jinc`, `invert4.jinc`, `add4.jinc`). | Multi-file `.jazz` + `.jinc` + generated `asm/*/*_sct.s`. | Parameterized namespace `.jinc` templates (`bn_mulxr@n.jinc`, `fp_mont@fp.jinc`). | `9` self-contained `.jazz` translation units, **`0` `.jinc` files** — eliminates transitive include-path drift and isolates verify-only (`*_point_pub.jazz`) from secret signing (`*_point_ct.jazz`). |
| **x86-64 Limb Arithmetic** | `4×64` ADX/BMI2 (`MULX`/`ADCX`/`ADOX`) pseudo-Mersenne fold (`_38`). | SIMD/AVX2 lattice & Keccak permutations. | Generic `nlimbs`-limb `MULX`/`ADCX`/`ADOX` operand scanning (`<= 6` limbs register-resident). | `4×64` ADX/BMI2 via single reviewed `mulx_u64` wrapper (`RDX` pin) in x86-64 units: `secp256k1` pseudo-Mersenne fold (`2^32 + 977`) + `n_k1` fold; `P-256` sparse Montgomery (`n0' = 1`) + general `n_256` Montgomery (`n0' = 0xccd1c8aaee00bc4f`). |
| **Constant-Time Inversion** | Fermat `a^(p-2)` addition chain (`invert4.jinc`). | N/A (symmetric / lattice). | Template field operations. | Fixed-step Bernstein-Yang SafeGCD (`10×59 = 590` divsteps `k1`; `10×62 = 620` divsteps `P-256`, `delta_0 = 1/2`, `inv(0) = 0`) in CT units; variable-time TZCNT/CTZ SafeGCD62 isolated in public units. |
| **Stack & Speculative Hygiene** | `jasmin-ct`, EasyCrypt functional/CT proofs. | `jasmin-ct --doit --sct`, `-stack-zero`, `docs/assurance.md` TCB disclosure (`06-...md:7,117-118`). | EasyCrypt field proofs + safety annotations (`requires`/`ensures`). | `-stack-zero loopSCT` + `#init_msf`/`#protect`/`#update_msf` SLH on x86-64 (`30/30` `--doit --sct`, `26/26` `jasmin-checksafety`); `3`-lane (field TUs) / `4`-lane (point TUs) C11/ASM/IR verifier + `11,753` CBMC/Bitwuzla properties on ARMv8-A; `MARS 1.0` SHA-256 pins + dual-host `dudect` (`L0`). |
| **Public/Secret Link Isolation** | Single X25519 scalar-mul library. | Per-primitive static objects. | Template library. | Strict compile- and link-time partition (`SFJ_PUB_ONLY=1`, `SFJ_SECP_PUB_ONLY=1`, `SFJ_P256_PUB_ONLY=1`) gated by `nm -a` on verify objects and `selune_mcw` (`Makefile:357-383,433-459`). |

### 1.2 Complete File-by-File Inventory (`libs/crypto_jasmin/` & OpenSpec)

`libs/crypto_jasmin/` contains exactly **50 files** (`9` `.jazz`, `0` `.jinc`, `9` generated `.s`, `1` manifest, `1` Makefile, `1` CT verification script, `10` ARMv8-A C11 headers/sources, and `19` shared C11 ABI/bridge/precomp/batch/test/CBMC files). `openspec/changes/selune-jasmin-silverfire/` contains **6 files**.

#### A. Jasmin Source (`.jazz`) & Generated Assembly (`.s`) Artifacts (`18` files; `0` `.jinc` files)

| Source Path (`.jazz`) | Lines | Generated Path (`.s`) | Lines | Target & Stack-Zero | Isolation Class | Exported Symbols (`count`) | Manifest SHA-256 Match (Live Disk) | Dual-Host Parity |
| --- | ---: | --- | ---: | --- | --- | --- | --- | --- |
| `libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz` | 1,032 | `libs/crypto_jasmin/gen/x86_64/secp256k1_fp.s` | 5,279 | `x86-64` / `loopSCT` | `field_shared` | `sfj_k1_fp_{mul,sqr,add,sub,neg,cselect,inv_ct,sqrt_pub}` (`8`) | **EXACT** (`9fb50ff4` / `a58c2a77`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/secp256k1_fn.jazz` | 695 | `libs/crypto_jasmin/gen/x86_64/secp256k1_fn.s` | 1,442 | `x86-64` / `loopSCT` | `field_shared` | `sfj_k1_fn_{mul,add,sub,inv_ct}` (`4`) | **EXACT** (`ea5f0b2b` / `30851ca7`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/p256_fp_mont.jazz` | 967 | `libs/crypto_jasmin/gen/x86_64/p256_fp_mont.s` | 2,709 | `x86-64` / `loopSCT` | `field_shared` | `sfj_p256_fp_{to_mont,from_mont,mul_mont,sqr_mont,add,sub,neg,cselect,inv_ct,sqrt_pub}` (`10`) | **EXACT** (`d19f8b32` / `9a1f11d0`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/p256_fn_mont.jazz` | 640 | `libs/crypto_jasmin/gen/x86_64/p256_fn_mont.s` | 1,762 | `x86-64` / `loopSCT` | `field_shared` | `sfj_p256_fn_{mul,add,sub,inv_ct}` (`4`) | **EXACT** (`6ef511b2` / `81b28905`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/secp256k1_point_pub.jazz` | 2,155 | `libs/crypto_jasmin/gen/x86_64/secp256k1_point_pub.s` | 8,427 | `x86-64` / none | `public_verify_only` | `sfj_k1_{verify_ecdsa,verify_bip340,pub_decompress}_x86` (`3`) | **EXACT** (`355b4a24` / `c4599dac`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/secp256k1_point_ct.jazz` | 1,353 | `libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s` | 7,298 | `x86-64` / `loopSCT` | `secret_vault_ct` | `sfj_k1_{scalar_mul_base_ct,sign_core_ct}_x86` (`2`) | **EXACT** (`13438abb` / `645c4df9`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/x86_64/p256_point_pub.jazz` | 1,698 | `libs/crypto_jasmin/gen/x86_64/p256_point_pub.s` | 12,361 | `x86-64` / none | `public_verify_only` | `sfj_p256_{verify,pub_decompress}_x86` (`2`) | **EXACT** (`47a6149e` / `e5f48125`) | **Host-pinned exception** (`356e5a0f` on `x86_64`) |
| `libs/crypto_jasmin/jazz/x86_64/p256_point_ct.jazz` | 1,397 | `libs/crypto_jasmin/gen/x86_64/p256_point_ct.s` | 10,185 | `x86-64` / `loopSCT` | `secret_vault_ct` | `sfj_p256_{scalar_mul_base_ct,sign_core_ct}_x86` (`2`) | **EXACT** (`abda0539` / `561a17f9`) | **Bit-identical** |
| `libs/crypto_jasmin/jazz/aarch64/sfj_arm_leaves.jazz` | 129 | `libs/crypto_jasmin/gen/aarch64/sfj_arm_leaves.s` | 101 | `armv8a` / `loop` | `arm_leaves_ct` (standalone test only) | `sfj_arm_{add256_ct,cselect256_ct,table_select_ct}` (`3`) | **EXACT** (`721e2e2d` / `a23445d3`) | **Bit-identical** |

*Include-File Audit:* `find libs/crypto_jasmin -name '*.jinc'` returns **0 files**. Each of the `8` x86-64 `.jazz` sources inlines its own constants, `mulx_u64` wrapper, and field helpers inside a single translation unit. The `1` ARMv8-A source (`libs/crypto_jasmin/jazz/aarch64/sfj_arm_leaves.jazz:1-129`) is likewise self-contained (`0` `.jinc` includes) and uses only stock scalar add-with-carry (`adds`/`adcs`/`adc`), shifts, and bitwise masks (no `mulx_u64` wrapper or multiply instructions).

#### B. Manifest, Build System, CT Verifier & C11 Translation Units (`32` files)

| File Path | Lines | Role / Isolation Class | Live Disk vs `JASMIN-MANIFEST.json` SHA-256 |
| --- | ---: | --- | --- |
| `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` | 511 | `silverfire.jasmin.manifest.v1` toolchain, artifact, table, and gate pin registry | Matches `obligations.mars:777` (`94603f84...`) |
| `libs/crypto_jasmin/Makefile` | 492 | Fail-closed build, repro, Jasmin CT/safety, ARM64 3/4-lane CT, CBMC, `nm-check`, `check-elf` | **DRIFT (`F-J01`)**: live `307b2b30...` vs manifest:362 `5c558483...` |
| `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` | 605 | Deterministic bash/awk ARM64 CT verifier (`--field` 3-lane, `--point` 4-lane, `--neg-control` 4-lane) | **EXACT** (`f5023672...`) |
| `libs/crypto_jasmin/csrc/sf_jasmin_abi.h` | 231 | Versioned internal ABI v1 (`sfj_verify_v1` 168 B, `sfj_attempt_v1` 40 B, `_Static_assert` lines 68-79) | **EXACT** (`7501bb0d...`) |
| `libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c` | 261 | Runtime CPUID ADX/BMI2 (`-mno-adx -mno-bmi2`) + ARM64 `HWCAP_DIT` / `PSTATE.DIT` readback | **EXACT** (`52bf33d5...`) |
| `libs/crypto_jasmin/csrc/sf_jasmin_pub_bridge.c` | 318 | Public verify-only bridge (`SFJ_PUB_ONLY=1`); zero secret symbols | **EXACT** (`501cbd25...`) |
| `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c` | 298 | Guarded vault CT signing bridge (`sfj_vault_sign_core_ct`, `sfj_vault_scalar_mul_base_ct`, `sfj_sign_attempt_v1`) | **EXACT** (`667e122c...`) |
| `libs/crypto_jasmin/csrc/sf_schnorr_batch_pub.c` | 3,483 | Public verify-only ECDSA Montgomery batch-`s^-1` + BIP-340 128-bit GLV Pippenger XYZZ MSM | **EXACT** (`acf980b3...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_secp.h` | 127 | `secp256k1` table geometry & `SFJ_SECP_PUB_ONLY` / `SFJ_SECP_CT_ONLY` guards | **EXACT** (`900cba9b...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_secp_pub.c` | 6,168 | Public `w=13` `G` (128 KiB) + `phi(G).x` (64 KiB) = `192 KiB` verify table | **EXACT** (`965ea5bf...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_secp_ct.c` | 728 | Secret `B=11, t=6, d=4` signed Booth comb (`352` affine points = `22.0 KiB`) | **EXACT** (`dc7cd812...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_p256.h` | 115 | `P-256` Montgomery table metadata & `SFJ_P256_PUB_ONLY` guard | **EXACT** (`4079ce57...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_p256_pub.c` | 4,123 | Public `w=13` wNAF Montgomery `G` table (`2,048` points = `128 KiB`) | **EXACT** (`0c4127d5...`) |
| `libs/crypto_jasmin/csrc/sf_precomp_p256_ct.c` | 1,435 | Secret 2-phase `w=6` signed Booth comb (`22×32` affine Montgomery points = `44.0 KiB`) | **EXACT** (`e88e6cd0...`) |
| `libs/crypto_jasmin/csrc/aarch64/secp256k1_field.h` | 509 | Single-TU `static inline` unsigned `__uint128_t` `k1` `Fp`/`Fn` + value barriers | **EXACT** (`9e8dd75b...`) |
| `libs/crypto_jasmin/csrc/aarch64/secp256k1_field_ct.c` | 376 | ARM64 CT `k1` field + straight-line `10×59 = 590` SafeGCD (`-mgeneral-regs-only`) | **EXACT** (`c80930f5...`) |
| `libs/crypto_jasmin/csrc/aarch64/secp256k1_field_pub.c` | 95 | ARM64 public `k1` `sfj_k1_fp_sqrt_pub` (`253` sqr + `13` mul) | **EXACT** (`9e19ae79...`) |
| `libs/crypto_jasmin/csrc/aarch64/secp256k1_point_ct.c` | 987 | ARM64 CT `k1` `22 KiB` Booth comb + complete RCB + `10×59` SafeGCD + DIT guard | **EXACT** (`fd98915f...`) |
| `libs/crypto_jasmin/csrc/aarch64/secp256k1_point_pub.c` | 1,445 | ARM64 public `k1` 4-way GLV + `w=13` `G`/`phi(G)` + zero-inv Global-Z `w=5` `Q` + ECDSA/BIP-340 verify | **EXACT** (`f960533a...`) |
| `libs/crypto_jasmin/csrc/aarch64/p256_field.h` | 542 | Single-TU `static inline` unsigned `__uint128_t` `P-256` Montgomery `Fp`/`Fn` + barriers | **EXACT** (`1a07deb2...`) |
| `libs/crypto_jasmin/csrc/aarch64/p256_field_ct.c` | 419 | ARM64 CT `P-256` Montgomery field + `10×62 = 620` SafeGCD62 (`-mgeneral-regs-only`) | **EXACT** (`bd721003...`) |
| `libs/crypto_jasmin/csrc/aarch64/p256_field_pub.c` | 69 | ARM64 public `P-256` `sfj_p256_fp_sqrt_pub` (`253` sqr + `7` mul) | **EXACT** (`0d3efc85...`) |
| `libs/crypto_jasmin/csrc/aarch64/p256_point_ct.c` | 903 | ARM64 CT `P-256` `44 KiB` 2-phase Booth comb + RCB `a=-3` + `10×62` SafeGCD62 + DIT guard | **EXACT** (`21195601...`) |
| `libs/crypto_jasmin/csrc/aarch64/p256_point_pub.c` | 950 | ARM64 public `P-256` CIOS Montgomery + Co-Z `w_Q=5` + Straus-Shamir `w_G=13` + projective check | **EXACT** (`88d0800a...`) |
| `libs/crypto_jasmin/csrc/test_secp256k1_field.c` | 831 | `50,000`-vector OpenSSL BIGNUM field diff + standalone ARM64 `sfj_arm_*` leaf parity (lines 420-496) | **EXACT** (`55e0a373...`) |
| `libs/crypto_jasmin/csrc/test_p256_field.c` | 635 | `50,000`-vector OpenSSL BIGNUM Montgomery `Fp`/`Fn` diff + carry boundary tests | **EXACT** (`21e684d8...`) |
| `libs/crypto_jasmin/csrc/test_secp256k1_point.c` | 1,081 | `50,000`-vector `libsecp256k1 v0.8.0` diff + DIT & `HWCAP_DIT=0` fallback (lines 905-964) + XYZZ batch tests | **EXACT** (`11504c11...`) |
| `libs/crypto_jasmin/csrc/test_p256_point.c` | 821 | `10,000+`-vector OpenSSL `3.6.5` diff + `531` `[k]G` edges + `r+n<p` + DIT/`HWCAP_DIT=0` (lines 735-803) | **EXACT** (`ee72eaa0...`) |
| `libs/crypto_jasmin/csrc/cbmc_harness_k1_field.c` | 166 | CBMC + Bitwuzla symbolic harness for `secp256k1_field_ct.c` (`2,540/2,540` passed) | **EXACT** (`108b536a...`) |
| `libs/crypto_jasmin/csrc/cbmc_harness_p256_field.c` | 228 | CBMC + Bitwuzla symbolic harness for `p256_field_ct.c` (`2,836/2,836` passed) | **EXACT** (`23bdc7f6...`) |
| `libs/crypto_jasmin/csrc/cbmc_harness_k1_point.c` | 246 | CBMC + Bitwuzla symbolic harness for `secp256k1_point_ct.c` (`5,602/5,602` passed) | **EXACT** (`831df13e...`) |
| `libs/crypto_jasmin/csrc/cbmc_harness_p256_point.c` | 255 | CBMC + Bitwuzla symbolic harness for `p256_point_ct.c` (`775/775` passed) | **EXACT** (`3d5e3481...`) |

#### C. OpenSpec Change Directory (`openspec/changes/selune-jasmin-silverfire/`, `6` files)

| File Path | Lines | Contents |
| --- | ---: | --- |
| `openspec/changes/selune-jasmin-silverfire/proposal.md` | 32 | Change scope, target matrix, `L2` ceiling & non-goals. |
| `openspec/changes/selune-jasmin-silverfire/design.md` | 141 | Native kernel split, ABI v1 layout, dispatch/erasure, build topology, assurance controls, and 7 hardening refinements (lines 132-141). |
| `openspec/changes/selune-jasmin-silverfire/specs/jasmin-silverfire/spec.md` | 353 | Normative EARS scenarios for `JASMIN-SF-001` through `JASMIN-SF-035`. |
| `openspec/changes/selune-jasmin-silverfire/requirements.json` | 250 | Machine-readable DrWatt source binding `35` UUIDs & `sha256-ears-utf8-v1` digests. |
| `openspec/changes/selune-jasmin-silverfire/obligations.mars` | 798 | MARS 1.0 ledger: `35` implementation/trust rows (`46-606`), `7` Lean 4 model rows (`613-767`), `1` assembly evidence block (`773-798`). |
| `openspec/changes/selune-jasmin-silverfire/tasks.md` | 139 | 10-round hillclimb checklist (`R1..R8` checked `[x]`, `R9..R10` unchecked `[ ]`; see `F-J06`). |

### 1.3 x86-64 `4×64` ADX/BMI2 Kernels, `-stack-zero loopSCT`, `30/30` CT/SCT & `26/26` Safety Slices

1. **Single Reviewed `#MULX` Wrapper (`RDX` Pinning Discipline):** Because x86-64 `#MULX(op_rdx, op_rm)` implicitly fixes its first operand to `RDX` (SysV arg 3, `docs/jasmin-crypto/sources/05-jasmin-2026-09-compiler-and-armv8a.md:125`), every x86-64 `.jazz` unit routes all `64×64 -> 128` multiplications through a single reviewed `inline fn mulx_u64` returning `(hi, lo)`:
   - `libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz:26-31`
   - `libs/crypto_jasmin/jazz/x86_64/secp256k1_fn.jazz:30-35`
   - `libs/crypto_jasmin/jazz/x86_64/p256_fp_mont.jazz:36-41`
   - `libs/crypto_jasmin/jazz/x86_64/p256_fn_mont.jazz:41-46`
   - `libs/crypto_jasmin/jazz/x86_64/secp256k1_point_ct.jazz:45-50`
   - `libs/crypto_jasmin/jazz/x86_64/p256_point_ct.jazz:70-75`
   - `libs/crypto_jasmin/jazz/x86_64/p256_point_pub.jazz:89-94`
   - `libs/crypto_jasmin/jazz/x86_64/secp256k1_point_pub.jazz:90-95`
2. **Verified ADX/BMI2 Instruction & Hygiene Inventory (Live Assembly Inspection):** Direct counts over all 8 committed x86-64 `.s` files match `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` and confirm zero `div`/`idiv` instructions and 100% `.note.GNU-stack` non-executable stack markers (`9/9` including `sfj_arm_leaves.s`):

| Assembly File | `mulx` | `adcx` | `adox` | `cmov*` | `lfence` | `div`/`idiv` | `.note.GNU-stack` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `libs/crypto_jasmin/gen/x86_64/secp256k1_fp.s` | 599 | 956 | 445 | 213 | 16 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/secp256k1_fn.s` | 80 | 86 | 31 | 32 | 8 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/p256_fp_mont.s` | 96 | 247 | 40 | 52 | 19 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/p256_fn_mont.s` | 64 | 97 | 56 | 18 | 8 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/secp256k1_point_pub.s` | 633 | 1,046 | 464 | 254 | 0 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s` | 640 | 942 | 408 | 394 | 4 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/p256_point_pub.s` | 942 | 2,323 | 474 | 328 | 0 | 0 | Yes |
| `libs/crypto_jasmin/gen/x86_64/p256_point_ct.s` | 718 | 1,602 | 442 | 308 | 4 | 0 | Yes |
| **Total (x86-64)** | **3,772** | **7,299** | **2,360** | **1,599** | **59** | **0** | **8/8** |

*`p256_fp_mont.s` `lfence` Reconciliation (`19` across `10` exports):* Nine exports (`sfj_p256_fp_{to_mont,from_mont,mul_mont,sqr_mont,add,sub,cselect,inv_ct,sqrt_pub}`) allocate a stack frame and emit `2` `lfence` instructions each (`1` entry `#init_msf()` + `1` trailing `-stack-zero loopSCT` epilogue = `18`). The tenth export, `sfj_p256_fp_neg` (`libs/crypto_jasmin/gen/x86_64/p256_fp_mont.s:1512-1545`), is a register-only leaf with a `0 B` stack frame, so `-stack-zero loopSCT` emits no stack-wipe loop or trailing `lfence`, leaving only the `1` entry `#init_msf()` `lfence` at line 1513 (`9 × 2 + 1 = 19`). All other five CT/shared x86-64 units allocate stack frames on every export (`2 × exports`).

3. **Selective SLH & `-stack-zero loopSCT` Epilogues:**
   - All `6` secret/shared x86-64 `.jazz` units compile with `jasminc -arch x86-64 -stack-zero loopSCT -wall` (`libs/crypto_jasmin/Makefile:98,103,108,113,123,133`), while the `2` verify-only public units (`secp256k1_point_pub.s`, `p256_point_pub.s`) compile without `-stack-zero` (`Makefile:118,128`, `0` `lfence`).
   - All `30/30` x86-64 CT/SCT exported slices issue `#init_msf()` at entry (`secp256k1_fp.jazz:313..923`, `secp256k1_fn.jazz:182..563`, `p256_fp_mont.jazz:281..879`, `p256_fn_mont.jazz:217..502`, `secp256k1_point_ct.jazz:1196,1262`, `p256_point_ct.jazz:1247,1289`), lowering to entry `lfence` + `orq %msf, ptr` pointer protection and loop `#update_msf`.
   - On stack-allocating exports, `-stack-zero loopSCT` restores callee-saved registers, re-aligns `RSP`, zeroes the full frame in 8-byte reverse strides, restores `RSP`, and executes a trailing `lfence` before `ret` (zero-stack leaves such as `sfj_p256_fp_neg` omit the epilogue wipe loop and trailing `lfence`):
     - `sfj_k1_sign_core_ct_x86`: zeroes `888 B` (`libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s:1113-1123`).
     - `sfj_k1_scalar_mul_base_ct_x86`: zeroes frame and terminates with `lfence; ret` (`secp256k1_point_ct.s:1726-1729`).
     - `sfj_p256_sign_core_ct_x86`: zeroes `960 B` (`libs/crypto_jasmin/gen/x86_64/p256_point_ct.s:2198-2208`).
     - `sfj_p256_scalar_mul_base_ct_x86`: zeroes frame and terminates with `lfence; ret` (`p256_point_ct.s:3206-3209`).
4. **`30/30` `jasmin-ct --doit --sct` & `26/26` `jasmin-checksafety` Accounting (`Makefile:68-79, 200-242`):**
   - **`jasmin-ct --arch=x86-64 --doit` and `--sct` (`30/30` slices, both hosts):** `8` (`K1_FP_ALL_SLICES`, `Makefile:68,202-205`) + `4` (`K1_FN_CT_SLICES`, `Makefile:69,208-211`) + `10` (`P256_FP_ALL_SLICES`, `Makefile:70,214-217`) + `4` (`P256_FN_CT_SLICES`, `Makefile:71,220-223`) + `2` (`K1_PT_CT_SLICES`, `Makefile:72,226-229`) + `2` (`P256_PT_CT_SLICES`, `Makefile:73,231-234`) = **`30/30`**. (Note `F-J07`: `secp256k1_{fp,fn,point_ct}.jazz` annotate explicit `#[ct = ..., sct = ...]`, whereas `p256_{fp_mont,fn_mont,point_ct}.jazz` declare `#[ct = ...]` and rely on `jasmin-ct --sct` default transient inference.)
   - **`jasmin-ct --arch=armv8a --doit` (`3/3` standalone leaf slices, both hosts):** `ARM_LEAF_SLICES` (`sfj_arm_add256_ct`, `sfj_arm_cselect256_ct`, `sfj_arm_table_select_ct`, `Makefile:74,237-242`). `--sct` is unavailable on `armv8a` in `v2026.09.0`. These leaves are standalone test artifacts not linked into production binaries (§2.2).
   - **`jasmin-checksafety --arch=x86-64` (`26/26` field slices automated + `2` RCB sub-slices):** `Makefile:76-79,206,212,218,224` verifies memory/init/bounds safety across all `8 + 4 + 10 + 4 = 26` field/scalar exports (`mem_rp/ap/bp` or `outp/ap/bp` in `[0; 32]`). `JASMIN-MANIFEST.json:323` additionally records `jasmin-checksafety` passing on `rcb_dbl_ct` (`p256_point_ct.jazz:872`) and `rcb_madd_ct` (`p256_point_ct.jazz:803`), though those 2 sub-slices are not wired into `Makefile:check-jasmin-x86` (`F-J04`). Full point-loop exports (`sfj_{k1,p256}_{scalar_mul_base,sign_core}_ct_x86`) remain deferred to `v0.3.2` for full-loop `jasmin-checksafety` (`obligations.mars:126`).

---

## 2. ARMv8-A Hybrid Architecture & 3/4-Lane CT Gate

### 2.1 Jasmin `v2026.09.0` ARMv8-A ISA Constraints

Source-level verification of `jasmin-lang/jasmin@v2026.09.0` (`docs/jasmin-crypto/sources/05-jasmin-2026-09-compiler-and-armv8a.md:32-55`, `docs/jasmin-crypto/jasmin-ontology.json:457-537`) established five hard limits in stock `-arch armv8a`:
1. **No `UMULH` / `SMULH`:** `armv8a_instr_decl.v` defines exactly `43` scalar integer mnemonics (`MUL`/`MADD`/`MSUB` low-64 only); `armv8a_lowering.v:526-532` omits `Omulu`, failing on `64×64 -> 128` widening multiply (`unexpected operator mulu_64`, `05-...md:123`).
2. **No `SBC` / `SBCS`:** Only add-with-carry (`ADDS`/`ADC`/`ADCS`) is lowered (`Oaddcarry U64`); multi-limb subtraction requires `MVN` + `ADDS`/`ADCS` two's-complement emulation (`05-...md:43,126`).
3. **No Selective SLH (`--sct` / `-stack-zero loopSCT`):** `armv8a_params.v:274` sets `shp_lower := fun _ _ _ => None` (`05-...md:40`).
4. **No `jasmin-checksafety`:** `compiler/safetylib/safetyMain.ml:68-70` raises a hard error on `armv8a` (`05-...md:41`).
5. **No AdvSIMD Vector Support:** `armv8a_arch_full.ml` defines `type xreg = Arch_utils.empty` (`05-...md:44`).

For architectural rationale on why ARM64 keeps a single-TU C11 hot path rather than forking the Jasmin compiler, see [Architecture Explanation](../manual/explanation.md).

### 2.2 Linked C11 `__uint128_t` Hot Path vs. Standalone ARMv8-A Jasmin Leaves

ARMv8-A separates the linked production kernels from the standalone stock Jasmin leaves into two non-overlapping layers:

1. **Linked Production Path — Single-TU C11 `__uint128_t` Kernels (`libs/crypto_jasmin/csrc/aarch64/`):**
   - `secp256k1_field.h:41-73` and `p256_field.h:106-130` define pure unsigned `__uint128_t` (`sfj_u128_t`) `static inline` arithmetic with inline-asm value barriers (`sfj_ct_barrier_u64`, `sfj_p256_ct_barrier_u64`) to block compiler conversion of branchless masks into conditional jumps, plus `#if defined(__CPROVER)` / `#if defined(__CPROVER__)` fallbacks for CBMC.
   - All four CT translation units (`secp256k1_field_ct.c`, `p256_field_ct.c`, `secp256k1_point_ct.c`, `p256_point_ct.c`) compile with pinned flags `CFLAGS_ARM_CT := -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -Icsrc -mgeneral-regs-only` (`Makefile:27,30`), and the MoonBit native stubs apply `#pragma clang attribute push (__attribute__((target("+nofp,+nosimd"))), apply_to = function)` (`libs/crypto_ffi/sfj_ct_arm_k1.c:4`) with `-O2 -fno-lto` (`libs/crypto_ffi/moon.pkg:24`, `libs/crypto_ecdsa/moon.pkg:45`), keeping secrets off AdvSIMD/FP registers and blocking cross-TU LTO across dispatch boundaries.
   - `check-elf` verifies native `mul` and `umulh` emission in all `4/4` ARM64 CT objects (`Makefile:483-488`).
   - Bounded model checking (`CBMC 6.11.0` + `Bitwuzla 0.11.0`, `Makefile:277-296`, `JASMIN-MANIFEST.json:454-479`) checks **`11,753/11,753`** ARM64 C11 properties (`2,540` `k1_field` + `2,836` `p256_field` + `5,602` `k1_point` + `775` `p256_point`; combined with `2,536` properties across `tools/cbmc/harness_{mbcrypto_sf01,mbcrypto_arena,sfmt_pool}.c` to yield the platform-wide `14,289/14,289` CBMC total). Note finding `F-J02` (stale counts in `selune-ontology.json:1181,1203`) and `F-J04` (`--pointer-overflow-check` and `--undefined-shift-check` omitted on `cbmc_harness_p256_point.c` at `Makefile:293-296`).
2. **Standalone Non-Linked Artifact — Stock ARMv8-A Jasmin Leaves (`libs/crypto_jasmin/jazz/aarch64/sfj_arm_leaves.jazz` -> `gen/aarch64/sfj_arm_leaves.s`):**
   - Adheres strictly to the 43 stock scalar mnemonics (`sfj_arm_leaves.jazz:5-6`) and exports `sfj_arm_add256_ct` (`adds`/`adcs`/`adc`, lines 13-45; `.s:78-99`), `sfj_arm_cselect256_ct` (lines 48-81; `.s:45-75`), and `sfj_arm_table_select_ct` (full-table linear scan, lines 86-129; `.s:6-42`), compiled with `-arch armv8a -stack-zero loop -wall` (`Makefile:138`) and checked `3/3` via `jasmin-ct --arch=armv8a --doit` (`Makefile:237-242`).
   - **Link-Closure Audit:** `sfj_arm_leaves.s` (`sfj_arm_leaves.o`) is **not** in any production link closure. Inspection of `libs/crypto_curve/moon.pkg:18-24`, `libs/crypto_curve/sfj_pub_deps/`, `libs/crypto_ffi/moon.pkg:11-20`, `libs/crypto_ffi/sfj_ct_deps/`, `libs/crypto_ecdsa/moon.pkg:32-41`, and `ffi/c/Makefile` confirms zero references to `sfj_arm_leaves.s` or any `sfj_arm_*` symbol; production MoonBit native builds link only the single-TU C11 ARM64 point kernels (`secp256k1_point_{pub,ct}.c`, `p256_point_{pub,ct}.c`). `libs/crypto_jasmin/Makefile:391-393` compiles `sfj_arm_leaves.o` solely into the standalone `test_secp256k1_field` differential harness (`test_secp256k1_field.c:420-496`, `50,000` random vectors) and checks its `.note.GNU-stack` section (`Makefile:480-481`); `nm-check` on verify-only objects and `selune_mcw` (`JASMIN-MANIFEST.json:493-494`) contains zero `sfj_arm_*` symbols. Accordingly, `sfj_arm_leaves.s` supplies standalone reviewed add/select differential evidence only and **carries no evidence credit for shipped ARM64 signing or verification code** (matches `design.md:134`; see `F-J05` regarding departure from `spec.md:37`).

### 2.3 `HWCAP_DIT` Runtime Gate & Live `PSTATE.DIT` Bit-24 Readback

Runtime hardware timing posture is audited on ARMv8-A (`libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c:125-201`, `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c:88-97, 144-179, 222-260`):

1. **Public Capability Gate Before Secret Access (`JASMIN-SF-011`):**
   - `sfj_cpu_has_arm_dit()` (`sf_jasmin_dispatch.c:125-145`) queries `getauxval(AT_HWCAP) & HWCAP_DIT` (`1UL << 24`, line 20) once and atomically caches the result.
   - `sfj_vault_ct_available()` (`sf_jasmin_ct_bridge.c:88-97`) returns `sfj_cpu_has_arm_dit() ? 1 : 0` on `aarch64` (and `sfj_cpu_has_adx_bmi2() ? 1 : 0` via CPUID leaf 7 EBX bits 8 & 19 on `x86_64`, `sf_jasmin_dispatch.c:46-67`).
   - **Exact Behavior When `HWCAP_DIT == 0` (or ADX/BMI2 Absent):** `libs/crypto_ffi/csrc/mbcrypto.c:5298-5300` invokes `sfj_vault_ct_available()` **before** locking `g_secret_mu` or resolving any secret slot; when unavailable, the accelerated vault attempt fails closed with `MBCRYPTO_ERR_INTERNAL` (`code = 6`) / `MBCRYPTO_DETAIL_BACKEND_UNAVAILABLE` (`detail = 34`). `libs/crypto_ecdsa/vault_native.mbt:338-339` maps `(6, 34)` to `Ok(VaultAttemptUnsupported)`, after which `libs/crypto_ecdsa/sign.mbt:4139-4165` (`secp256k1`) and `sign.mbt:4398-4420` (`P-256`) fall back to the non-accelerated split-FFI signing path (`vault.derive_k_rfc6979` + `GuardedVaultNonceLease` + MoonBit scalar-mul / C11 scalar recomputation). Accelerated native ARM64 signing does **not** run without `HWCAP_DIT`; higher-level signing still proceeds on the non-accelerated fallback without ARM `PSTATE.DIT` enforcement.
2. **Live `MRS s3_3_c4_c2_5` Bit-24 Readback & Restore:**
   - `sfj_arm_dit_is_active()` (`sf_jasmin_dispatch.c:151-160`) reads `mrs %0, s3_3_c4_c2_5` and checks bit 24 (`(val & (1ULL << 24)) != 0ULL`).
   - `sfj_arm_dit_enter()` (`sf_jasmin_dispatch.c:168-183`) saves `prev`, executes `msr s3_3_c4_c2_5, (1ULL << 24); isb`, immediately reads back `sfj_arm_dit_is_active()`, and restores `prev` + returns `0ULL` if readback fails.
   - `sfj_arm_dit_leave()` (`sf_jasmin_dispatch.c:185-192`) restores `saved_dit & ~1ULL` with `msr s3_3_c4_c2_5; isb`.
   - `sfj_dit_posture()` (`sf_jasmin_dispatch.c:194-201`) reports `SFJ_DIT_ENFORCED` **strictly from live readback** on ARM64, and never claims `enforced` on x86-64 (`SFJ_DIT_ASSUMED`, lines 99-103).
   - Inside `sfj_vault_sign_core_ct` (`sf_jasmin_ct_bridge.c:144-179`) and `sfj_vault_scalar_mul_base_ct` (lines 222-260), the bridge checks `dit_before` before invoking the kernel and `dit_after` after returning; if `dit_after == 0`, it scrubs `out_r`/`out_s` (or `out_x`/`out_y`) via `sfj_ct_bridge_scrub_u64` and returns `SFJ_ERROR`.
   - **Test-Only Override Isolation (`sfj_test_set_arm_dit_override`):** Both `test_secp256k1_point.c:912-960` and `test_p256_point.c:741-799` test live `PSTATE.DIT` activation/restoration and simulated `HWCAP_DIT = 0` fallback via `sfj_test_set_arm_dit_override(0)` (returns `-1`, posture `SFJ_DIT_UNAVAILABLE`). In `sf_jasmin_dispatch.c:91,115,127,233`, `sfj_test_set_arm_dit_override` and its override branch are strictly enclosed in `#ifdef SFJ_TEST_HOOKS`; `-DSFJ_TEST_HOOKS=1` is passed exclusively in standalone test rules (`libs/crypto_jasmin/Makefile:329-354,405-430`) and is absent from `libs/crypto_ffi/moon.pkg`, `libs/crypto_ecdsa/moon.pkg`, `libs/crypto_curve/moon.pkg`, `ffi/c/Makefile`, and all production release objects.
   - *Audit Observation (`F-J03`):* Because both `sf_jasmin_ct_bridge.c:144,172` and the inner ARM64 point entrypoints (`secp256k1_point_ct.c:930,985`, `p256_point_ct.c:825,901`) invoke `sfj_arm_dit_enter`/`leave`, each vault sign call executes nested DIT brackets (`4` `isb` barriers, `6` `mrs`, `4` `msr`). Restoration remains sound because the inner `enter` captures `prev` with bit 24 set, adding two `isb` barriers per sign call (not separately timed). Conversely, standalone test inversions in `p256_field_ct.c` omit DIT brackets (present in `secp256k1_field_ct.c:315,358`).

### 2.4 `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` — 3-Lane (Field) / 4-Lane (Point) Verifier & Negative Control

`libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` (605 lines, zero Python dependencies, `set -euo pipefail` at line 13) implements deterministic constant-time static checks across **3 compiler-output lanes** for `--field` (`audit_field`, lines 58-79: GCC `.s`, Clang `.s`, Clang `.ll`) and **4 independent lanes** for `--point` (`audit_point`, lines 508-516) and `--neg-control` (`run_neg_control`, lines 518-574):

| Lane | Mode Scope | Function & Lines | Enforced Mechanical Invariant |
| --- | --- | --- | --- |
| **Lane 1 — C11 Source** | `--point`, `--neg-control` | `audit_point_c` (`81-140`) | Strips comments/strings/preprocessor; rejects `if`, `switch`, `goto`, and non-`do{...}while(0)` `while`; requires every `for` loop bound to be a compile-time integer constant or fixed scrub size `n` (line 129). |
| **Lane 2 — GCC `.s` (`-O2 -mgeneral-regs-only`)** | `--field`, `--point`, `--neg-control` | `audit_field` (`58-79`) / `audit_point_asm` (`142-317`) | Requires `mul` + `umulh`; rejects `udiv`/`sdiv`/`br`/`cbz`/`cbnz`/`tbz`/`tbnz`. Field TUs: **0** conditional branches. Point TUs: only `bne`/`b.ne` allowed; forward branches must be exclusively `__stack_chk_guard` -> `bl __stack_chk_fail` (lines 194-220); backward branches must match Form 1 (`subs r, r, #1`), Form 2 (`cmp r, #imm`), or Form 3 (constant-stepped pointer induction vs constant-offset spilled stack bound, lines 221-311). |
| **Lane 3 — Clang `.s` (`-O2 -mgeneral-regs-only`)** | `--field`, `--point`, `--neg-control` | `audit_field` (`58-79`) / `audit_point_asm` (`142-317`) | Identical instruction, forward stack-protector, and backward induction-bound checks on Clang assembly. |
| **Lane 4 — Clang LLVM-IR `.ll` (`-emit-llvm`)** | `--field`, `--point`, `--neg-control` | `audit_field` (`58-79`) / `audit_point_ll` (`319-506`) | Rejects `condbr i1`/`switch`/`indirectbr`/`udiv`/`sdiv`/`urem`/`srem`. Field TUs: **0** `br i1`. Point TUs: every `br i1` must carry `!llvm.loop` (line 347), trace its condition to an `icmp (eq\|ne\|ult\|ule\|slt\|sle) i(32\|64)` against a compile-time integer constant (lines 368-389), and trace its induction variable to a constant-stepped `add`/`sub` and 2-incoming constant-initialized `phi` targeting the loop header (lines 397-456). |

**Verified Branch Inventory Across All 4 ARM64 CT TUs (`JASMIN-MANIFEST.json:414-450`):**

| ARM64 CT Translation Unit | Mode (Lanes) | C Public `for` Loops | GCC `.s` Backedges / Stack Guards | Clang `.s` Backedges / Stack Guards | Clang `.ll` Verified Loop `br i1` (Bounds) | Secret Branches / `div` Ops |
| --- | --- | ---: | :---: | :---: | :---: | :---: |
| `csrc/aarch64/secp256k1_field_ct.c` | `--field` (`3`) | 0 | `0 / 0` | `0 / 0` | `0` | **`0 / 0`** |
| `csrc/aarch64/p256_field_ct.c` | `--field` (`3`) | 0 | `0 / 0` | `0 / 0` | `0` | **`0 / 0`** |
| `csrc/aarch64/secp256k1_point_ct.c` | `--point` (`4`) | 4 | `3 / 4` | `0 / 3` | `0` (fully unrolled) | **`0 / 0`** |
| `csrc/aarch64/p256_point_ct.c` | `--point` (`4`) | 6 | `29 / 3` | `4 / 3` | `4` (`[21, 22, 9, 32]`) | **`0 / 0`** |

**4-Lane Secret-Branch Negative Control (`verify_arm64_ct_asm.sh:518-574`):** Invoked automatically at the end of `make check-ct-asm-arm64` (`Makefile:275`), `run_neg_control` compiles a synthetic secret-dependent branch `if (k[0] & 1ULL)` (`lines 533-542`) with GCC `.s`, Clang `.s`, and Clang `.ll`, and enforces exact **`exit 1`** independently on all four lanes: C source (`line 558`), GCC `.s` (`line 562`), Clang `.s` (`line 566`), and Clang `.ll` (`line 570`).

### 2.5 Fail-Closed `Makefile` & Public/Secret Link Isolation

`libs/crypto_jasmin/Makefile` enforces strict fail-closed shell execution and link-closure isolation:
- **Global Shell Hardening (`Makefile:8-9`):** `SHELL := /usr/bin/env bash` and `.SHELLFLAGS := -euo pipefail -c`, reinforced with explicit `@set -euo pipefail;` and `test -n "$(BUILD_DIR)" || exit 1; test "$(BUILD_DIR)" != "/" || exit 1;` guards inside `repro`, `check-ct-asm-arm64`, `nm-check`, and `check-elf` (`lines 142-144, 245-247, 358-360, 434-436, 463`).
- **Stale-Artifact & Grep-Error Protection:** Every generation/check step deletes prior temporary outputs (`rm -f "$${out:?}"`, `lines 159, 173, 256, 268`), asserts non-empty output (`test -s`, `lines 161-162, 176, 260, 272, 372, 448, 465, 471, 480, 484`), and distinguishes `grep` match (`rc=0`), clean no-match (`rc=1`), and I/O/regex failure (`rc>=2`, `lines 376-382, 452-458`; mirrored in `verify_arm64_ct_asm.sh:24-56`).
- **Verified `4/4` Makefile Fail-Closed Negative Controls (`JASMIN-MANIFEST.json:503`):**
  1. Failing `jasmin-ct --doit` aborts `check-jasmin-{x86,arm}` (`Makefile:201-241`).
  2. Failing `jasminc` cannot pass against a stale `.s` because `repro` wipes `"$${out:?}"` before invoking `jasminc` and checks `test -s "$$out"` (`Makefile:159-161`).
  3. Missing or empty Clang `.ll` aborts `check-ct-asm-arm64` before verifier invocation (`Makefile:256-260, 268-272`) and inside `verify_arm64_ct_asm.sh:63,321`.
  4. Mutated committed `gen/x86_64/p256_point_pub.s` fails `repro` immediately on **both** `aarch64` and `x86_64` hosts via unconditional SHA-256 comparison against `P256_PT_PUB_SHA256_AARCH64` (`Makefile:166-170`).
- **Public/Secret Link Isolation (`JASMIN-SF-022` / `CAG-26`):** `nm-check` (`Makefile:357-383` x86-64, `433-459` aarch64) compiles all verify-only objects with `-DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1` and asserts zero matches in `nm -a` against `(sfj_.*_ct|sfj_.*_sign|sfj_vault|sfj_dit|sfj_arm_dit|sfj_k1_comb|sfj_p256_precomp_ct|booth|rcb_add|mbcrypto|rfc6979)`. The same audit passes on the shipped `selune_mcw` worker binary (`JASMIN-MANIFEST.json:493-494`; note `F-J06` on the minor `JASMIN-SF-020` label typo at `JASMIN-MANIFEST.json:492` for `JASMIN-SF-022`).

---

## 3. Cross-Host Reproducibility & Performance

### 3.1 `8/9` Dual-Host Bit-Identical `.s` Artifacts & Host-Pinned `p256_point_pub.s`

The pinned `v2026.09.0` Jasmin compiler is installed independently on two distinct host architectures (`libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:7-56`, `docs/jasmin-crypto/sources/05-jasmin-2026-09-compiler-and-armv8a.md:108-118`):
- **`muninn` (`aarch64`, 20 cores; `JASMIN-MANIFEST.json:10` records `Cortex-X925 / Cortex-A725`, benchmark receipt `ecdsa-benchmarks.json:8` records `cpu_model: "unknown (20 cores, arm64)"`):** Native OCaml source build from pre-extracted tarball `jasmin-compiler-v2026.09.0.tar.bz2` (`11fec571...`), `jasminc` SHA-256 `b4ad4649...`.
- **`huginn` (`x86_64`, receipt `host: "hoskinson"`, Intel Core Ultra 9 290HX Plus, 24 cores):** Unpacked official Debian Trixie `amd64` `.deb` (`b88a3de8...`), `jasminc` SHA-256 `4f4fadf7...`.

**Exact Reproducibility Status (`Makefile:141-196`, `JASMIN-MANIFEST.json:395-404`):**
- **`8/9` Dual-Host Bit-Identical Artifacts:** `secp256k1_fp.s`, `secp256k1_fn.s`, `p256_fp_mont.s`, `p256_fn_mont.s`, `secp256k1_point_pub.s`, `secp256k1_point_ct.s`, `p256_point_ct.s`, and `sfj_arm_leaves.s` produce byte-for-byte identical assembly on both `aarch64` and `x86_64` hosts (`cmp -s`, `Makefile:148-165`).
- **`1/9` Explicit Host-Pinned Exception (`libs/crypto_jasmin/gen/x86_64/p256_point_pub.s`):**
  - **Committed (`aarch64` host pin):** `e5f48125ff05ce7344972a3fc4f7838bee402fc4a3b81b55d346f1eee702b8c2` (`Makefile:81`, `JASMIN-MANIFEST.json:283,400`).
  - **Regenerated (`x86_64` host pin):** `356e5a0fbaca830dc2afe23ed365b90e49f86d287a4956b8002aca2f69819908` (`Makefile:82`, `JASMIN-MANIFEST.json:284,401`).
  - **Root Cause & Gate Posture:** Deterministic per host (checked by two consecutive regenerations + `cmp -s` in `Makefile:174-177`); cross-host divergence stems from OCaml `Hashtbl` UID tie-breaking during variable renaming on branchy public verification control flow (`JASMIN-MANIFEST.json:286`). Because `p256_point_pub.s` is strictly public (`public_verify_only`, zero secrets), both host outputs are differential-tested across `10,000+` OpenSSL `3.6.5` vectors (`JASMIN-MANIFEST.json:286,508`), `Makefile:166-195` pins both hashes fail-closed (rejecting any unrecognized host arch or mutated committed `.s`), and `JasminSf002` stays open for `v0.3.2` until `9/9` cross-host byte parity is closed (`obligations.mars:71`).

### 3.2 Final RC (`c4ebcfd`) Single-Core Medians

All numbers below come strictly from the frozen Final RC (`c4ebcfd`) receipts (`openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json` SHA-256 `c1b61acf...`, `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` SHA-256 `6d5dc6ce...`, cross-engine checksum `1305428567`, 25 batches, nearest-rank `p95_us` at index 23 of 25; C harness calibrates to a 6 ms batch target at `examples/oracles/ecdsa/bench/c_bench.c:34`, receipt metadata `min_batch_duration_ms: 5`). Ratios are `reference µs ÷ Silverfire µs` (`> 1.00×` = Silverfire faster); in every paired row, the lower median is **bold** (unpaired rows are unbolded). Every median and `p95` maps to `engines.<engine>.ops.<op_key>.{median_us,p95_us}` in both receipts.

| Workload (`ops.<op_key>`) | x86-64 Jasmin / Ref Median (`p95`) µs | x86-64 Ratio | ARM64 Hybrid / Ref Median (`p95`) µs | ARM64 Ratio | Reference Engine & Tested Scope |
| --- | :---: | ---: | :---: | ---: | --- |
| **`secp256k1` verify** (`secp256k1_verify`) | **16.13** (`16.17`) / 17.65 (`17.83`) | **1.09×** | **18.09** (`18.11`) / 18.60 (`18.62`) | **1.03×** | `libsecp256k1 v0.8.0` (ref reuses pre-parsed key + randomized context, parses DER per call; Silverfire decompresses 33-byte SEC 1 key and validates DER every call) |
| **`P-256` verify** (`p256_verify`) | **29.09** (`29.52`) / 37.98 (`38.09`) | **1.31×** | **33.84** (`33.91`) / 38.10 (`38.16`) | **1.13×** | OpenSSL `3.6.5` (`EVP_PKEY_verify_init` + `EVP_PKEY_verify`, `c_bench.c:328-343`; ref reuses imported `EVP_PKEY`, parses DER per call; Silverfire decompresses 33-byte SEC 1 key and validates DER every call) |
| **`secp256k1` guarded sign** (`secp256k1_sign_ct`) | 12.99 (`13.01`) / **12.40** (`12.52`) | 0.95× | 19.24 (`19.27`) / **14.19** (`14.22`) | 0.74× | `libsecp256k1 v0.8.0` (deterministic RFC 6979 signing + DER serialization; raw signing kernel, no durable WAL/self-verify) |
| **`P-256` guarded sign** (`p256_sign_ct`) | 15.73 (`15.76`) / **14.81** (`14.87`) | 0.94× | 21.54 (`21.55`) / **14.72** (`14.77`) | 0.68× | OpenSSL `3.6.5` (`EVP_PKEY_sign_init_ex` with `OSSL_SIGNATURE_PARAM_NONCE_TYPE=1` deterministic RFC 6979 + `SHA256`, `c_bench.c:350-366`; reuses imported `EVP_PKEY`, no durable WAL/self-verify) |
| `BIP-340` Schnorr verify (`bip340_verify`) | 16.58 (`16.69`) (`60,328/s`) | — | 18.71 (`18.72`) (`53,458/s`) | — | Single-core verify (x-only lift + tagged challenge; unpaired) |
| Durable custody sign (`{secp256k1,p256}_sign_ct_custody_durable`) | 71.99 (`72.28`) / 89.40 (`89.82`) | — | 103.81 (`105.21`) / 121.30 (`122.11`) | — | Includes `wal.v3` + monotonic anchor + `CRYPTO-Q4` stored-`Q` self-verify (absent in references); native runner writes to a RAM-backed `tmpfs` journal directory (`examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt:182-188`), so receipts exclude physical-media flush latency and do not isolate per-stage costs |

*Raw Precomputed Table Footprints:* `secp256k1` verify table `192 KiB` (`sf_precomp_secp.h:30-32`) vs `1 MiB` (`libsecp256k1 v0.8.0` `w=15`); `secp256k1` signing comb `22 KiB` (`sf_precomp_secp.h:36-41`) vs `86 KiB` (`libsecp256k1`); `P-256` verify table `128 KiB` (`sf_precomp_p256.h:44-47`); `P-256` signing comb `44.0 KiB` (`sf_precomp_p256.h:49-53`).

*Code-Level Structural Differences on the Tested Paths (None Individually Timed):*
- **Public Verification Paths:** `secp256k1_point_pub.{jazz,c}:8-17` use 4-way GLV splitting (`lambda`, `beta`), the `192 KiB` `w=13` `G`/`phi(G)` table, a zero-inversion Global-Z `w=5` `Q`-table, variable-time SafeGCD62 `s^-1 mod n`, and projective final comparison (`X == r*Z^2`, plus `(r+n)*Z^2` when `r < p - n`). `p256_point_pub.{jazz,c}:9-19` use `p_256 ≡ -1 (mod 2^64)` (`n0' = 1`) CIOS Montgomery reduction, Co-Z `w_Q=5` `Q`-table construction with one SafeGCD62 `Z_global^-1`, Straus-Shamir `w_G=13` (`128 KiB`), and projective final comparison.
- **Guarded Vault Signing Paths:** Four code-identified costs apply on the guarded vault path (costs 1 and 4 apply on both architectures; costs 2 and 3 are ARM64-only; none is individually timed in the receipts):
  1. *SF-01 fixed-window HMAC-SHA256 schedule (`mbcrypto.c:5367-5412, 2831-2832`):* At `retry_idx = 0`, Silverfire executes `4` DRBG init HMAC calls + `5` loop iterations × `3` HMACs = `19` HMAC-SHA256 calls, scrubbing `sf_hmac_k32_scratch_t` (`240 B`) + `sha_w[64]` (`256 B`) after each call inside the `768 B` `mlock`ed `sf_sign_workspace_t` (`mbcrypto.c:2696-2727`) under `g_secret_mu` with exit wipe verification (`mbcrypto.c:2751-2779, 5480`). Standalone `hmac_sha256_32b` medians in the receipts are `0.16 µs` on ARM64 (`ecdsa-benchmarks.json:96`) vs **`0.11 µs`** on x86-64 (`ecdsa-benchmarks-huginn.json:92`).
  2. *Nested ARM64 `PSTATE.DIT` brackets (`sf_jasmin_ct_bridge.c:144-172` + `{secp256k1,p256}_point_ct.c`):* `4` `isb`, `6` `mrs`, and `4` `msr` per sign call on ARM64 (`0` on x86-64; see `F-J03`).
  3. *ARM64 compiler-scheduled C11 vs x86-64 Jasmin assembly:* ARM64 CT signing compiles C11 `__uint128_t` with `-mgeneral-regs-only`, inline-asm value barriers (`secp256k1_field.h:43-54`, `p256_field.h:106-113`), `CT_NOINLINE` point helpers, and explicit volatile stack wipes, whereas x86-64 compiles via Jasmin ADX/BMI2 (`MULX`/`ADCX`/`ADOX`).
  4. *Compact combs + complete RCB + dual fixed-step SafeGCD:* `22 KiB` (`k1`) / `44.0 KiB` (`P-256`) signed Booth combs with unconditional 32-entry full-row linear scans, complete Renes-Costello-Batina projective addition, and two fixed-step CT SafeGCD inversions per sign (`Z^-1 mod p` and `k^-1 mod n`: `10×59 = 590` divsteps `k1`, `10×62 = 620` divsteps `P-256`).

For cross-engine trade-off explanation and security-cost analysis, see [Architecture Explanation](../manual/explanation.md), [Performance Pipeline](../pipelines/12-performance-pipeline.md), and [Audit 06 — Custody WAL v3](./06-custody-wal-v3-rollback-anchor.md).

---

## 4. Honest `L2` Ceiling, 38 Lean 4 Theorems & Open / Non-Upgradable Rows

### 4.1 Accounting of the `38` Standalone Lean 4.35.0 Theorems (`spec/JasminSilverfireProofAudit.lean`)

`spec/JasminSilverfireProofAudit.lean` (552 lines, SHA-256 `bff46f99...`, matching `obligations.mars:4`) imports **only** Lean 4 core (`import Lean`, line 1; zero `Quint`, zero `Veil`, zero `sorry`, zero custom axioms, zero `native_decide`). Its elaboration-time `#eval` auditor (`lines 493-550`) checks all **`38`** declarations in `jasminAuditedTheorems` (`lines 497-536`) against `allowedAxioms = [propext, Classical.choice, Quot.sound]`.

| MARS Model Obligation (`obligations.mars`) | Lines | Main Theorem | Positive Witness | Premise-Drop Controls | Supporting / Corollary Theorems | Total Theorems |
| --- | --- | --- | --- | --- | --- | ---: |
| *Shared Pinned Constants* | — | — | — | — | `pinned_constants_closed_form` (`L70`) | **1** |
| `JasminSfModelMontP256N0Inv` (`status stubbed`, `scope model`) | `613-632` | `mars_mont_low_cancel` (`L140`) | `mars_mont_p256_witness` (`L151`) | `mars_mont_p256_drop_n0inv_valid` (`L157`) | `p256_mod_w64_eq_neg_one` (`L131`), `p256_n0_inv_eq_one` (`L135`) | **5** |
| `JasminSfModelMontN256N0Inv` (`status stubbed`, `scope model`) | `634-653` | `mars_mont_redc_step64_exact` (`L189`) | `mars_mont_n256_witness` (`L218`) | `mars_mont_n256_drop_n0inv_mod_w64` (`L224`) | `n256_limb0_eq` (`L170`), `n256_n0_inv_valid` (`L174`), `n256_n0_inv_full_valid` (`L178`), `nk1_n0_inv_valid` (`L182`), `mars_mont_redc_step64_congruent` (`L206`) | **8** |
| `JasminSfModelSecp256k1Fold` (`status stubbed`, `scope model`) | `655-674` | `mars_secp256k1_fold256` (`L248`) | `mars_secp256k1_fold256_witness` (`L263`) | `mars_secp256k1_fold256_drop_fold_const` (`L269`) | `secp256k1_p_plus_c` (`L239`), `secp256k1_pow256_mod_p` (`L243`), `secp256k1_fold256_mod_eq` (`L257`) | **6** |
| `JasminSfModelSafeGcd59Bounds` (`status stubbed`, `scope model`) | `676-697` | `mars_safegcd59_bound` (`L296`) | `mars_safegcd59_witness` (`L304`) | `mars_safegcd59_drop_schedule` (`L311`), `mars_safegcd59_drop_floor` (`L321`) | `safegcd_shipped_step_counts` (`L285`) | **5** |
| `JasminSfModelSafeGcd62Bounds` (`status stubbed`, `scope model`) | `699-720` | `mars_safegcd62_bound` (`L332`) | `mars_safegcd62_witness` (`L340`) | `mars_safegcd62_drop_schedule` (`L347`), `mars_safegcd62_drop_floor` (`L357`) | *(shares `safegcd_shipped_step_counts`)* | **4** |
| `JasminSfModelAbiV1Layout` (`status stubbed`, `scope model`) | `722-745` | `mars_abi_v1_layout` (`L372`) | `mars_abi_v1_layout_witness` (`L385`) | `mars_abi_v1_layout_drop_header` (`L392`), `mars_abi_v1_layout_drop_payload` (`L405`) | — | **4** |
| `JasminSfModelSf01RetryWindow` (`status stubbed`, `scope model`) | `747-767` | `mars_sf01_retry_window` (`L434`) | `mars_sf01_retry_window_witness` (`L458`) | `mars_sf01_retry_window_drop_retry` (`L465`), `mars_sf01_retry_window_drop_extra` (`L478`) | `sf01_fixed_window_exact` (`L422`) | **5** |
| **Total** | **7 rows** | **7 main** | **7 witnesses** | **11 premise-drops** | **13 direct/corollary** | **38** |

*MARS `status stubbed` semantics (`docs/MARS.md:141,223`, `mars-next/spec/MARS-1.0-SPEC.md:61,95`):* Source `status stubbed` with bound `proof lean`, `witness`, and `drop` entries emits computed class `model-proved` during `./bin/selune mars audit` while keeping scope strictly **`model`** — it never promotes `scope implementation` rows above `L2`.

### 4.2 Honest `L2` Ceiling (`JASMIN-SF-025`)

Both `openspec/changes/selune-jasmin-silverfire/obligations.mars:6-10, 432-445` and `spec/JasminSilverfireProofAudit.lean:11-18` enforce a strict **`L2` ceiling** on every Jasmin and ARMv8-A implementation claim across two distinct, non-conflated bases (`design.md:140`), keeping empirical `L0` evidence separate from scoped `L2` static/bounded checks:
1. **x86-64 Scoped `L2` Basis:** `30/30` `jasmin-ct --doit --sct` + `26/26` field `jasmin-checksafety` (+ `2` unautomated RCB sub-slices) + `-stack-zero loopSCT` + `nm`/`objdump`/`readelf` checks. Upstream Coq ITree semantic preservation (`it_compile_prog_to_asmP`, `0 Admitted`) is background compiler design context only (upstream theorem; not tied to the installed `muninn`/`huginn` `jasminc` binaries; no MARS row credit; see `JasminSf024`).
2. **ARMv8-A Linked Scoped `L2`/Bounded Basis:** Single-TU C11 (`-O2 -fno-lto -mgeneral-regs-only`) + `11,753/11,753` CBMC/Bitwuzla properties + `verify_arm64_ct_asm.sh` (`3`-lane field TUs, `4`-lane point TUs & negative control) + live readback-verified `PSTATE.DIT` + `nm`/`readelf` checks. Standalone `sfj_arm_leaves.s` (`3/3` stock ARMv8-A `--doit`) is not linked into production binaries and receives zero evidence credit for shipped ARM64 code (§2.2).
3. **Shared `L0` Empirical Evidence (Both Architectures):** Dual-host `dudect` (CT source digest `bf99c7a7`, `max |t|`: ARM64 idle `3.194`, ARM64 16w sat `4.284`, x86-64 idle `3.607`, x86-64 16w sat `3.430`; `0` objdump leaks across `114` CT symbols / `31` zero-branch kernels; leaky controls caught at `|t| = 89–2,105`) + differential oracle suites (`50,000` field/`k1` vectors, `10,000+` `P-256` vectors).

Promotion to **`L3` (`implementation-proved`)** is prohibited until an independent kernel-checked functional equivalence proof binds the exact shipped `code_pin` source and assembly/ELF bytes (`obligations.mars:441`, `design.md:94`). See [Assurance Tool Accounting](../tools/09-silverfire-assurance-tools-accounting.md) and [Assurance Pipeline](../pipelines/10-assurance-pipeline.md) for the full `L0`–`L3` evidence lattice.

### 4.3 Open Implementation Rows, `v0.3.2` Deferrals & Permanently Open `NonUpgradableEvidence`

`openspec/changes/selune-jasmin-silverfire/obligations.mars` tracks `42` total requirement rows (`33` `scope implementation` open rows, `2` `scope model` permanently open trust boundaries, and `7` `scope model` Lean 4 rows) plus `1` pinned assembly evidence block (`EvJasminManifestAndAssembly`, lines 773-798, backing `JasminSf001/002/005/006` without discharging proof credit).

| Category | MARS Row IDs & Lines | Status / Upgradable | Exact Scope & Release Honesty Posture |
| --- | --- | --- | --- |
| **`v0.3.2` Deferral — Linked-ELF `BINSEC/Rel`** | `JasminSf018` (`obligations.mars:325-338`) | `open` (`L2` gap) | Linked relational control-flow, address-trace, and secret-erasure checks over shipped release ELFs remain open for `v0.3.2` under the `L2` cap; `JASMIN-MANIFEST.json:451` claims zero release credit from TU-level static checks alone. |
| **`v0.3.2` Deferral — `9/9` Cross-Host Parity** | `JasminSf002` (`obligations.mars:61-74`) | `open` (`L2` gap) | `8/9` dual-host bit-identical `.s` achieved; stays open for `v0.3.2` under the `L2` cap until `p256_point_pub.s` eliminates the OCaml `Hashtbl` UID cross-host split (`e5f48125` vs `356e5a0f`). |
| **`v0.3.2` Deferral — Full-Loop `jasmin-checksafety`** | `JasminSf005` (`obligations.mars:114-129`) | `open` (`L2` gap) | `30/30` DOIT+SCT and `26/26` field safety + `2` P-256 RCB sub-slices checked; full point-loop exports (`sfj_{k1,p256}_{scalar_mul_base,sign_core}_ct_x86`) deferred to `v0.3.2` for full-loop Apron+PPL discharge. |
| **Other Shipped `L2`-Capped Implementation Rows** | `JasminSf001`, `003..004`, `006..017`, `019..022`, `025..035` (`obligations.mars:46-606`) | `open` (`L2` cap) | Code and empirical/bounded checks shipped (`code_pin`s bound on `003..006`, `009..010`, `014..017`, `027..028`, `031`, `035`); held honestly open pending CryptoLine field proofs (`003`, `027`, `035`), open `R10` release-closure items (`tasks.md:66-73`), and `L3` refinement (`025`). |
| **Permanently Open — Silicon `DOITM`/`DIT` (`A4`)** | `JasminSf023` (`obligations.mars:400-414`) | `open` / **`NonUpgradableEvidence`** (`upgradable = false`) | Hardware microarchitectural constant-time execution (Intel `DOITM` / ARM `PSTATE.DIT` silicon compliance) cannot be discharged by software, static instruction whitelists, or `dudect` (`spec.md:225-234`, `selune-ontology.json:991-999`). |
| **Permanently Open — Unlinked Coq CT Preservation** | `JasminSf024` (`obligations.mars:416-430`) | `open` / **`NonUpgradableEvidence`** (`upgradable = false`) | Upstream Jasmin `v2026.09.0` Coq theorem `it_compile_prog_to_asmP` proves functional ITree preservation (`0 Admitted`), not constant-time preservation; CT preservation is outside the live extraction cone (`05-...md:38`, `spec.md:235-244`, `selune-ontology.json:1001-1009`) and receives zero compiler artifact credit. |

---

## 5. Audit Findings

Direct verification of all 56 files on disk against `JASMIN-MANIFEST.json`, `obligations.mars`, and `selune-ontology.json` identified seven concrete discrepancies (`1` Medium, `4` Low, `2` Info). Follow-up roadmap items and `v0.3.2` implementation plans are tracked in [Formalism Pipeline Recommendations](../manual/formalism-pipeline-recommendations.md).

| Finding ID | Severity | Exact Location | Verified Discrepancy | Target Release & Tracking |
| --- | --- | --- | --- | --- |
| **`F-J01`** | **Medium** | `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:362` vs `libs/crypto_jasmin/Makefile` | **Manifest Pin Drift on `Makefile`:** Live `libs/crypto_jasmin/Makefile` SHA-256 is `307b2b305621f86e33c5768c453f4f9d8bfaeb4f5d18fec33ab8fe686ba59781`, whereas `JASMIN-MANIFEST.json:362` pins pre-hardening `5c558483c48dfad9b48d8d72773b84230305d95bc62afdbbc5d3c27eb60c665a` (changed in commit `4c109afd` when splitting `BUILD_DIR` checks into explicit `\|\| exit 1` guards at lines 143-144, 246-247, 359-360, 435-436). All other `48/48` manifest-pinned files (`9` `.jazz` + `9` `.s` + `30` other `c11_sources`) match live SHA-256s exactly. | Target: `v0.3.2`; `c4ebcfd` artifacts unchanged (`JASMIN-MANIFEST.json`, `obligations.mars:777`). |
| **`F-J02`** | **Low** | `docs/architecture/selune-ontology.json:1181,1203` vs `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:454-479` | **Stale CBMC Property Counts in Platform Ontology:** `selune-ontology.json` labels `jk:arm64_p256_field_ct` as `1,936/1,936` and `jk:arm64_p256_point_ct` as `1,105/1,105` (sum `11,183`), whereas live `JASMIN-MANIFEST.json:463,475` and `obligations.mars:126` record `2,836` and `775` (sum `11,753`, summing with `tools/cbmc/`'s `2,536` to `14,289/14,289`). | Target: `v0.3.2` ontology synchronization. |
| **`F-J03`** | **Low** | `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c:144-172`, `csrc/aarch64/{secp256k1,p256}_point_ct.c`, `csrc/aarch64/p256_field_ct.c` | **Nested Double `PSTATE.DIT` Bracketing & Field-Test Asymmetry:** Every ARM64 vault sign call runs nested `sfj_arm_dit_enter`/`leave` pairs (bridge + inner point kernel), executing `4` `isb` barriers (`2` extra `isb` per sign, not separately timed). Conversely, `p256_field_ct.c` omits DIT brackets on standalone `sfj_p256_{fp,fn}_inv_ct` (unlike `secp256k1_field_ct.c:315,358`). | Target: `v0.3.2` ARM64 DIT cleanup. |
| **`F-J04`** | **Low** | `libs/crypto_jasmin/Makefile:200-235, 293-296` | **Unautomated P-256 RCB Safety Sub-Slices & CBMC Flag Omission:** `Makefile:293-296` omits `--pointer-overflow-check` and `--undefined-shift-check` on `cbmc_harness_p256_point.c` (enabled on the other 3 harnesses at lines 280-291). `Makefile:check-jasmin-x86` checks `26/26` field safety slices but omits the `2` P-256 RCB sub-slice safety checks (`rcb_dbl_ct`, `rcb_madd_ct`) recorded in `JASMIN-MANIFEST.json:323`. | Target: `v0.3.2` (`JasminSf005` / CI automation). |
| **`F-J05`** | **Low** | `openspec/changes/selune-jasmin-silverfire/specs/jasmin-silverfire/spec.md:37` vs `design.md:134` and production `moon.pkg` link closures | **Normative `JASMIN-SF-004` Link-Closure Departure:** `spec.md:37` (`JASMIN-SF-004`) specifies that ARMv8-A "SHALL use stock Jasmin addition and table selection with C11 4×64 wide arithmetic," whereas the shipped ARM64 native path links only the single-TU C11 kernels and restricts `sfj_arm_leaves.s` to standalone differential tests (`design.md:134`, §2.2). | Target: `v0.3.2` — amend `JASMIN-SF-004` requirement or link closure. |
| **`F-J06`** | **Info** | `openspec/changes/selune-jasmin-silverfire/tasks.md:58-64`, `spec/JasminSilverfireProofAudit.lean:20`, `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:492` | **OpenSpec Checklist, Comment & Label Drift:** `tasks.md:58-64` leaves `R9` checkboxes `[ ]` and references unshipped `schnorr_msm.{jazz,c}` (replaced by `csrc/sf_schnorr_batch_pub.c`), whereas `R10` (`tasks.md:66-73`) remains legitimately open alongside the open `L2`-capped rows in §4.3. `JasminSilverfireProofAudit.lean:20` comment states "6 MARS 1.0 model obligations" where `obligations.mars:613-767` defines `7` rows. `JASMIN-MANIFEST.json:492` labels `public_secret_link_isolation` as `JASMIN-SF-020` instead of `JASMIN-SF-022` (`spec.md:215`). | Target: `v0.3.2` documentation and manifest hygiene. |
| **`F-J07`** | **Info** | `libs/crypto_jasmin/jazz/x86_64/p256_{fp_mont,fn_mont,point_ct}.jazz` | **SCT Annotation Style Asymmetry:** `secp256k1_{fp,fn,point_ct}.jazz` declare explicit `#[ct = ..., sct = "transient * ..."]` on exports, whereas `p256_{fp_mont,fn_mont,point_ct}.jazz` declare `#[ct = ...]` only and rely on `jasmin-ct --sct` default transient inference. | Target: `v0.3.2` explicit `sct` export contracts. |
