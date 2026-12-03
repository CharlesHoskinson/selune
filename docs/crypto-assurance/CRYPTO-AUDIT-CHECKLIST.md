# Silverfire Cryptographic Algorithm Hard-Gate Assurance Checklist (`CAG-01`..`CAG-36`)

**Status:** Normative Release-Gate Audit Standard  
**Machine-Readable Twin:** [`crypto-hard-gate-checklist.json`](crypto-hard-gate-checklist.json) (1:1 parity across all 36 `CAG-xx` IDs)  
**Primary-Source Archive:** [`sources/MANIFEST.sha256`](sources/MANIFEST.sha256) (12 verified primary-source dossiers, `sha256sum -c` verified)  
**Captured:** `2026-12-01`

---

## 1. Hard-Gate Enforcement Rules & Evidence Lattice

- **Total Gates:** `36` across `8` assurance domains (`33` `HardBlock`, `3` `Required`), paired with Stage 4 structural gates (five-bone algebraic skeleton, diagram review, and Warden guards) and a tree-bound `bounded-audit` episode receipt.
- **HardBlock Rule:** Any single failing or unverified `HardBlock` gate halts release unconditionally. No prose rationale can waive a deterministic `proof`, `model_check`, `disassembly`, `measurement`, or `test` gate.
- **Non-Upgradable Evidence Lattice (`L0`–`L3`):** Evidence ranks (`L3` kernel-audited proof > `L2` implementation deductive / binary exhaustive > `L1` bounded formal > `L0` empirical tests and measurements) and verification methods (`proof` > `model_check` > `disassembly` > `measurement` > `test` > `inspection`) are strictly non-upgradable: unit/Wycheproof tests (`L0`) never upgrade to formal proofs (`L2`/`L3`), statistical timing measurements (`dudect`, `L0`) never erase microarchitectural trust boundaries (`A4`), native `bv_decide` refutations stay native/negative-control only (never L3), and post-sign `self_verify` never erases the constant-nonce boundary (`A5`).
- **Evidence Split & Receipt Presence:** Every gate in `crypto-hard-gate-checklist.json` separates `implementation_paths` (source, model, test, and proof files) from `receipt_paths` (non-empty machine-generated receipt, manifest, or corpus JSON files present on disk for every `HardBlock` gate) and declares an explicit `lattice_floor` (`L0`, `L1`, `L2`, or `L3`).
- **Bounded-Audit Terminal Episode Receipt:** Before tagging a cryptographic release, a `T3` `bounded-audit` episode (`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md`) MUST emit a tree-bound terminal receipt recording `AuditTerminationDecision::Accepted(deferred_ids)` with strictly disjoint `author_families`, `auditor_families`, and `arbiter_family` (when arbitration fires), zero unresolved `HardBlock` findings, and matching `git_tree` across every cited gate receipt.
- **Adversarial Audit Mandate:** Independent multi-family auditors MUST execute the concrete **Audit Attack Prompts** under every `CAG-xx` gate against Silverfire's real source tree, binaries, proofs, and receipts — attempting to synthesize concrete counterexamples, mutants, crashes, disassembly violations, or timing leaks.
- **Adversary Interface Threat Model:** Every untrusted boundary wire (multicore worker processes, custody journal filesystem, FFI caller and shared arena, browser/TS verifier host, and ideal functionality `F_SIG` trace refinement) is enumerated with its concrete defence, killed mutant ID, or MARS assumption row in [`THREAT-MODEL-INTERFACES.md`](THREAT-MODEL-INTERFACES.md).

### Explicit Cryptographic Trust Boundaries (`A1`–`A5`)

| ID | Assumption | Boundary Scope |
|---|---|---|
| `A1` | **ECDLP Hardness** | Elliptic Curve Discrete Logarithm Problem hardness on secp256k1 and NIST P-256. |
| `A2` | **SHA-256 Collision Resistance & Random Oracle** | SHA-256 collision resistance (A2) and random-oracle / preimage modeling (A2b) for digest binding. |
| `A3` | **HMAC-SHA256 PRF** | HMAC-SHA256 pseudorandomness underpinning RFC 6979 deterministic nonce derivation. |
| `A4` | **Hardware Microarchitectural Timing Boundary** | CPU execution adheres to ISA data-independent timing guarantees (ARM64 PSTATE.DIT / x86_64 DOITM) where advertised and enabled; residual transient/speculative/physical side channels outside ISA scope remain explicit trust boundaries. |
| `A5` | **Single-Fault Post-Sign Self-Verify Boundary** | Stored-Q post-sign self-verify detects single-bit faults in [k]G, d, r, or s, but cannot alone detect a valid signature produced under a forced constant or repeated nonce k. |

---

## 2. Verified Primary-Source Archive (`sources/`)

Every gate traces to primary standards, peer-reviewed security advisories, and audited cryptographic reference implementations archived cleanly under `docs/crypto-assurance/sources/` and verified via `cd docs/crypto-assurance/sources && sha256sum -c MANIFEST.sha256`:

| ID | Local Excerpt | Primary Authority | Upstream Reference(s) |
|---|---|---|---|
| `SRC-01` | [`sources/01-safecurves-criteria.md`](sources/01-safecurves-criteria.md) | SafeCurves Criteria (Completeness, Ladder, Twist, Indistinguishability, Rigidity) | `https://safecurves.cr.yp.to/` |
| `SRC-02` | [`sources/02-trail-of-bits-testing-handbook.md`](sources/02-trail-of-bits-testing-handbook.md) | Trail of Bits Testing Handbook (Wycheproof, CT Tooling, Dudect, Timecop, Zeroization) | `https://appsec.guide/docs/crypto/` |
| `SRC-03` | [`sources/03-wycheproof-ecdsa-and-bugs.md`](sources/03-wycheproof-ecdsa-and-bugs.md) | Google / C2SP Project Wycheproof (ECDSA, ECDH, Formats & Bug Catalog) | `https://github.com/C2SP/wycheproof` |
| `SRC-04` | [`sources/04-bearssl-constant-time.md`](sources/04-bearssl-constant-time.md) | Thomas Pornin / BearSSL Constant-Time Cryptography | `https://www.bearssl.org/constanttime.html` |
| `SRC-05` | [`sources/05-dudect-and-minerva-timing.md`](sources/05-dudect-and-minerva-timing.md) | dudect Statistical Timing Leakage & Minerva ECDSA Nonce Attack | `https://github.com/oreparaz/dudect`, `https://minerva.crocs.fi.muni.cz/` |
| `SRC-06` | [`sources/06-nist-fips-186-5-ecdsa.md`](sources/06-nist-fips-186-5-ecdsa.md) | NIST FIPS 186-5 Digital Signature Standard (Section 6: ECDSA) | `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf` |
| `SRC-07` | [`sources/07-nist-sp-800-186-curves.md`](sources/07-nist-sp-800-186-curves.md) | NIST SP 800-186 Elliptic Curve Domain Parameters & Validation | `https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-186.pdf` |
| `SRC-08` | [`sources/08-sec1-v2-encodings-and-validation.md`](sources/08-sec1-v2-encodings-and-validation.md) | SEC 1 v2.0 Point Encodings, Public-Key Validation & ECDSA | `https://www.secg.org/sec1-v2.pdf` |
| `SRC-09` | [`sources/09-rfc6979-deterministic-ecdsa.md`](sources/09-rfc6979-deterministic-ecdsa.md) | RFC 6979 Deterministic Usage of DSA and ECDSA (Sections 3.2–4) | `https://datatracker.ietf.org/doc/html/rfc6979` |
| `SRC-10` | [`sources/10-bip66-bip146-cip49-malleability.md`](sources/10-bip66-bip146-cip49-malleability.md) | BIP-66 Strict DER, BIP-146 Low-S & Cardano CIP-49 | `https://github.com/bitcoin/bips`, `https://github.com/cardano-foundation/CIPs` |
| `SRC-11` | [`sources/11-hacl-fiat-libsecp256k1-invariants.md`](sources/11-hacl-fiat-libsecp256k1-invariants.md) | HACL*, Fiat-Crypto & libsecp256k1 Verification Invariants | `https://github.com/hacl-star/hacl-star`, `https://github.com/mit-plv/fiat-crypto`, `https://github.com/bitcoin-core/secp256k1` |
| `SRC-12` | [`sources/12-hardware-ct-and-os-memory-isolation.md`](sources/12-hardware-ct-and-os-memory-isolation.md) | Intel DOITM, ARM64 HWCAP_DIT/PSTATE.DIT, Linux madvise/mlock/explicit_bzero | `https://www.intel.com/.../data-operand-independent-timing-isa-guidance.html`, `https://docs.kernel.org/arch/arm64/elf_hwcaps.html`, `https://man7.org/linux/man-pages/` |

---

## 3. Master Hard-Gate Summary Matrix (`CAG-01`..`CAG-36`)

| Gate | Domain | Title | Severity | Primary Method | Secondary Methods |
|---|---|---|---|---|---|
| [`CAG-01`](#cag-01) | D1: Algebraic & Curve Soundness | Pinned Curve Domain Parameters & Rigidity | **HardBlock** | `test` | `proof`, `inspection` |
| [`CAG-02`](#cag-02) | D1: Algebraic & Curve Soundness | Limb Overflow & Carry-Chain No-Overflow Bounds | **HardBlock** | `proof` | `test`, `inspection` |
| [`CAG-03`](#cag-03) | D1: Algebraic & Curve Soundness | Canonical Field Reduction & Total U512 Reduction | **HardBlock** | `test` | `proof`, `inspection` |
| [`CAG-04`](#cag-04) | D1: Algebraic & Curve Soundness | Projective Completeness & Exceptional-Case Immunity | **HardBlock** | `proof` | `test` |
| [`CAG-05`](#cag-05) | D1: Algebraic & Curve Soundness | Twist, Subgroup & Public-Key On-Curve Validation | **HardBlock** | `test` | `inspection` |
| [`CAG-06`](#cag-06) | D1: Algebraic & Curve Soundness | GLV Babai Lattice Bounds, r+n < p Verification Check & L1 Non-Homomorphism | **HardBlock** | `proof` | `test`, `inspection` |
| [`CAG-07`](#cag-07) | D2: Encoding, Parsing & Malleability | Strict ASN.1 DER / BIP-66 Signature Decoding | **HardBlock** | `test` | `proof`, `inspection` |
| [`CAG-08`](#cag-08) | D2: Encoding, Parsing & Malleability | Profile-Exact Low-S Non-Malleability (BIP-146 / CIP-49 / P1363) | **HardBlock** | `test` | `proof` |
| [`CAG-09`](#cag-09) | D2: Encoding, Parsing & Malleability | SEC 1 Public-Key Point Encoding Strictness | **HardBlock** | `test` | `inspection` |
| [`CAG-10`](#cag-10) | D2: Encoding, Parsing & Malleability | Trailing Bytes, Zero-Length/Oversized Inputs & Hash Truncation | **HardBlock** | `test` | `inspection` |
| [`CAG-11`](#cag-11) | D2: Encoding, Parsing & Malleability | Project Wycheproof v1 Full Corpus Adjudication | **HardBlock** | `test` | `inspection` |
| [`CAG-12`](#cag-12) | D3: Nonce, Signing & Fault Resistance | RFC 6979 Deterministic Nonce Derivation & Zero-r/Zero-s Retry | **HardBlock** | `test` | `proof` |
| [`CAG-13`](#cag-13) | D3: Nonce, Signing & Fault Resistance | One-Use Custody Nonce Discipline & Crash-Unresolved Fence | **HardBlock** | `model_check` | `test`, `inspection` |
| [`CAG-14`](#cag-14) | D3: Nonce, Signing & Fault Resistance | Mandatory Stored-Q Post-Sign Self-Verify & Fault-Injection Resistance (CRYPTO-Q4) | **HardBlock** | `test` | `model_check`, `inspection` |
| [`CAG-15`](#cag-15) | D3: Nonce, Signing & Fault Resistance | Prehashed Signing Capability Gating & Digest-Range Discipline | **Required** | `test` | `model_check`, `inspection` |
| [`CAG-16`](#cag-16) | D3: Nonce, Signing & Fault Resistance | Biased-Nonce, Lattice (HNP) & Minerva Immunity | **HardBlock** | `measurement` | `inspection`, `test` |
| [`CAG-17`](#cag-17) | D4: Constant-Time & Microarchitectural Side Channels | Secret-Branch-Free & Secret-Memory-Index-Free Execution | **HardBlock** | `inspection` | `disassembly`, `proof`, `measurement` |
| [`CAG-18`](#cag-18) | D4: Constant-Time & Microarchitectural Side Channels | Zero Variable-Time Division/Modulo Instructions in Shipped Disassembly | **HardBlock** | `disassembly` | `inspection` |
| [`CAG-19`](#cag-19) | D4: Constant-Time & Microarchitectural Side Channels | Compiler-Barrier & Optimization Leakage Resistance | **HardBlock** | `disassembly` | `measurement`, `inspection` |
| [`CAG-20`](#cag-20) | D4: Constant-Time & Microarchitectural Side Channels | Statistical Timing Verification (dudect |t| < 4.5) Idle & Under 16-Worker Saturation | **HardBlock** | `measurement` | `test` |
| [`CAG-21`](#cag-21) | D4: Constant-Time & Microarchitectural Side Channels | Explicit Hardware Timing Caveats (PSTATE.DIT / x86 DOITM) & Target Capability Honesty | **HardBlock** | `measurement` | `inspection`, `test` |
| [`CAG-22`](#cag-22) | D5: Secret Custody & Memory Hygiene | Opaque Secret Types (Zero Debug/Show/Eq/Serialization Leakage) | **HardBlock** | `inspection` | `test` |
| [`CAG-23`](#cag-23) | D5: Secret Custody & Memory Hygiene | Native ScopedSecretBuffer Guarded Arena (mmap + PROT_NONE + mlock + MADV_DONTFORK/DONTDUMP) | **HardBlock** | `test` | `inspection` |
| [`CAG-24`](#cag-24) | D5: Secret Custody & Memory Hygiene | Compiler-Safe Zeroization (explicit_bzero + Volatile Readback Verification) | **HardBlock** | `disassembly` | `test`, `inspection` |
| [`CAG-25`](#cag-25) | D5: Secret Custody & Memory Hygiene | Honest Managed-GC Heap & Non-Native Memory Hygiene Disclosure | **Required** | `inspection` | `test` |
| [`CAG-26`](#cag-26) | D6: Safe Multicore & Isolation | Verify-Only Worker Binary Free of Secret & Signing Symbols (`clone3` + `execveat` + `pidfd` + `nm` Audit) | **HardBlock** | `disassembly` | `inspection`, `test` |
| [`CAG-27`](#cag-27) | D6: Safe Multicore & Isolation | Zero Raw fork() Without exec & Zero C Pthreads on Non-Atomic RC Heap | **HardBlock** | `inspection` | `disassembly` |
| [`CAG-28`](#cag-28) | D6: Safe Multicore & Isolation | Confirmed waitpid Quiescence & Fail-Closed WorkerLost Handling | **HardBlock** | `model_check` | `test`, `inspection` |
| [`CAG-29`](#cag-29) | D6: Safe Multicore & Isolation | Schedule-Invariant W-Invariant Canonical Slot-Order Merge (W=1..16 & Multi-Runtime) | **HardBlock** | `test` | `model_check` |
| [`CAG-30`](#cag-30) | D7: Cross-Target Determinism & Differential Interop | Four-Target Bit-Identical Determinism (native == wasm-gc == wasm == js) | **HardBlock** | `test` | `inspection` |
| [`CAG-31`](#cag-31) | D7: Cross-Target Determinism & Differential Interop | Multi-Oracle Cross-Sign & N x M Cross-Verify Differential Interop | **HardBlock** | `test` | `inspection` |
| [`CAG-32`](#cag-32) | D7: Cross-Target Determinism & Differential Interop | Dual-Architecture Hardware Verification (ARM64 + x86_64) | **Required** | `measurement` | `test`, `disassembly` |
| [`CAG-33`](#cag-33) | D8: Formal & Mechanical Assurance Traceability | moon prove Dual-Prelude Machine-Checked Contracts | **HardBlock** | `proof` | `inspection` |
| [`CAG-34`](#cag-34) | D8: Formal & Mechanical Assurance Traceability | Lean 4 Zero-sorry Algebraic Soundness & Witness/Drop Non-Vacuity | **HardBlock** | `proof` | `inspection` |
| [`CAG-35`](#cag-35) | D8: Formal & Mechanical Assurance Traceability | Quint Model Checking & 100% Killed Single-Fault Mutants | **HardBlock** | `model_check` | `inspection` |
| [`CAG-36`](#cag-36) | D8: Formal & Mechanical Assurance Traceability | MARS 1.0 code_pin Integrity & Non-Upgradable Evidence Lattice (A1-A5) | **HardBlock** | `inspection` | `proof`, `test` |

---

## 4. Detailed Domain Hard-Gate Specifications

### Domain 1: Algebraic & Curve Soundness (`CAG-01`..`CAG-06`)

Mathematical and algebraic correctness of field arithmetic, scalar arithmetic, curve domain parameters, group law completeness, twist/subgroup exclusion, secp256k1 GLV Babai lattice decomposition, and inversion-free `r + n < p` verification.

<a id="cag-01"></a>
#### `CAG-01` — Pinned Curve Domain Parameters & Rigidity

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `proof`, `inspection`)
- **Requirement:** All secp256k1 and NIST P-256 domain constants (p, a, b, G_x, G_y, n, h=1, GLV lambda/beta) MUST be pinned verbatim against NIST SP 800-186 / SEC 2, satisfy 4a^3 + 27b^2 != 0 (mod p), G on curve, [n]G = O, and disallow runtime caller-supplied arbitrary curve parameters.
- **Primary Sources:**
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-186.pdf`
  - `https://safecurves.cr.yp.to/rigid.html`
  - `https://www.secg.org/sec1-v2.pdf`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/01-safecurves-criteria.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/07-nist-sp-800-186-curves.md`, `docs/crypto-assurance/sources/08-sec1-v2-encodings-and-validation.md`
- **Silverfire Evidence Paths:**
  - `openspec/changes/selune-ecdsa/curve-params.json`
  - `libs/crypto_field/params.mbt`
  - `libs/crypto_field/secp256k1.mbt`
  - `libs/crypto_field/p256.mbt`
  - `libs/crypto_curve/secp256k1.mbt`
  - `libs/crypto_curve/p256.mbt`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Cross-check every hex constant in libs/crypto_field/params.mbt, libs/crypto_field/secp256k1.mbt, libs/crypto_field/p256.mbt, libs/crypto_curve/fast_secp256k1.mbt (lambda, beta, g1, g2, a1, b1, a2, b2), and openspec/changes/selune-ecdsa/curve-params.json byte-for-byte against NIST SP 800-186 and SEC 2; test whether a single flipped bit in any precomputed comb/wNAF table entry escapes startup validation.
  2. Attempt to invoke verification or signing with custom curve parameters or mismatched curve enum tags (e.g., secp256k1 key passed into P-256 profile); confirm no backdoor or dynamic parameter injection path exists.

<a id="cag-02"></a>
#### `CAG-02` — Limb Overflow & Carry-Chain No-Overflow Bounds

- **Severity:** `HardBlock`
- **Verification Method:** `proof` (secondary: `test`, `inspection`)
- **Requirement:** Every multi-limb field and scalar representation (fe9 9x29-bit limbs, U256 4x64/8x32 limbs, Montgomery and Solinas/secp256k1 2^256-2^32-977 folding) MUST prove explicit worst-case limb magnitude bounds so intermediate sums, products, and carry chains never silently wrap UInt64/Int64 accumulators.
- **Primary Sources:**
  - `https://github.com/mit-plv/fiat-crypto/blob/master/README.md`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/field_5x52.h`
  - `https://github.com/hacl-star/hacl-star/blob/main/doc/Overview.rst`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_core/limbs.mbt`
  - `libs/crypto_core/u256.mbt`
  - `libs/crypto_field/fe9.mbt`
  - `libs/crypto_field/mont.mbt`
  - `libs/crypto_field/crypto_field_wbtest.mbt`
  - `proofs/crypto/ecdsa_kernels.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Feed maximal unnormalized limb patterns (all limbs at upper bound 2^29-1 or max lazy magnitude) through chained fe9_secp_add, fe9_secp_sub, fe9_secp_neg, fe9_secp_mul_small, fe9_secp_mul, fe9_secp_sqr, and fe9_p256_* operations; hunt for any missing carry-propagation or underflow-bias addend that wraps UInt64.
  2. Audit fe9_p256_mul and fe9_secp_mul reduction folds against BigInt unbounded reference arithmetic on boundary values p-1, p-2, 2^256-1, 2^128-1, and limbs with 0x1fffffff repeated across all 9 limbs.

<a id="cag-03"></a>
#### `CAG-03` — Canonical Field Reduction & Total U512 Reduction

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `proof`, `inspection`)
- **Requirement:** Field and scalar elements MUST reduce canonically into [0, p-1] and [0, n-1] prior to equality tests, zero checks, comparisons, and byte serialization (eliminating redundant representations of 0 such as p or 2p), and wide 512-bit reductions MUST be total across all [0, 2^512-1] inputs.
- **Primary Sources:**
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/field_5x52.h`
  - `https://github.com/mit-plv/fiat-crypto/blob/master/README.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_field/fe9.mbt`
  - `libs/crypto_field/secp256k1.mbt`
  - `libs/crypto_field/p256.mbt`
  - `libs/crypto_field/mont.mbt`
  - `libs/crypto_field/crypto_field_wbtest.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Construct unreduced representations congruent to 0 (e.g., exact p, 2p, or top-limb carry producing p) and pass them into fe9_is_zero, fe9_eq, fe9_secp_to_fp, fe9_p256_to_fp, and fe9_secp_inv_ct; verify none treat p as non-zero or fail canonicalization.
  2. Test U512-to-scalar and U512-to-field reduction on extreme inputs 2^512-1, n*2^256, (n-1)^2, and p^2-1 against unbounded reference arithmetic; check for off-by-one conditional subtraction (missing final -p or -n).

<a id="cag-04"></a>
#### `CAG-04` — Projective Completeness & Exceptional-Case Immunity

- **Severity:** `HardBlock`
- **Verification Method:** `proof` (secondary: `test`)
- **Requirement:** Elliptic-curve point addition, mixed addition, and doubling MUST handle all exceptional cases (P + O, O + Q, P + P, P + (-P) = O, O + O = O, and [0]P = O) without division by zero, incorrect infinity flags, or silent Z=0 corruption, proven algebraically and exhaustively verified on small prime curves.
- **Primary Sources:**
  - `https://safecurves.cr.yp.to/complete.html`
  - `https://safecurves.cr.yp.to/ladder.html`
  - `https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-186.pdf`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/01-safecurves-criteria.md`, `docs/crypto-assurance/sources/07-nist-sp-800-186-curves.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_curve/secp256k1.mbt`
  - `libs/crypto_curve/p256.mbt`
  - `libs/crypto_curve/fast_secp256k1.mbt`
  - `libs/crypto_curve/fast_p256.mbt`
  - `libs/crypto_curve/crypto_curve_wbtest.mbt`
  - `libs/crypto_field/toy79.mbt`
  - `spec/ecdsa_algebra_proofs.lean`
- **Adversarial Audit Attack Prompts:**
  1. Force Jacobian mixed-add and general-add paths inside fast_secp256k1.mbt and fast_p256.mbt to hit P == Q (H == 0, R == 0 -> must double, NOT return O!), P == -Q (H == 0, R != 0 -> must return O!), P == O, and Q == O during online wNAF table building and Strauss/GLV multi-scalar accumulation.
  2. Craft an ECDSA verification input where u1*G + u2*Q hits intermediate cancellation P + (-P) = O or P + P at a mid-loop step (e.g., Q = G, Q = -G, Q = [2]G, Q = [2^k]G, or Q = lambda*G on secp256k1) and verify exact agreement with the slow complete projective reference.

<a id="cag-05"></a>
#### `CAG-05` — Twist, Subgroup & Public-Key On-Curve Validation

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** Every externally supplied public key Q MUST pass full SEC 1 v2.0 Section 3.2.2.1 validation before entering curve arithmetic: Q != O, strict coordinate range 0 <= x_Q, y_Q < p, curve equation y_Q^2 == x_Q^3 + a*x_Q + b (mod p), and order/cofactor check (h=1 implies [n]Q = O once on-curve, whereas cofactor > 1 curves MUST reject small-subgroup/torsion points).
- **Primary Sources:**
  - `https://www.secg.org/sec1-v2.pdf`
  - `https://safecurves.cr.yp.to/twist.html`
  - `https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-186.pdf`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdh.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/01-safecurves-criteria.md`, `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/07-nist-sp-800-186-curves.md`, `docs/crypto-assurance/sources/08-sec1-v2-encodings-and-validation.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_curve/secp256k1.mbt`
  - `libs/crypto_curve/p256.mbt`
  - `libs/crypto_ecdsa/verify.mbt`
  - `libs/crypto_ecdsa/wycheproof_native/wycheproof_native_wbtest.mbt`
  - `libs/crypto_execution/ed25519.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Supply invalid-curve points (y^2 = x^3 + ax + b' for b' != b), quadratic-twist points (x where x^3+ax+b is a non-residue), points with x >= p or y >= p that reduce onto the curve mod p, and (0, 0) / O to every verify and key-import entry point; verify immediate rejection.
  2. Check libs/crypto_execution/ed25519.mbt for small-order torsion points (order 1, 2, 4, 8), non-canonical y >= 2^255-19 encodings, and cofactor-verification semantics.

<a id="cag-06"></a>
#### `CAG-06` — GLV Babai Lattice Bounds, r+n < p Verification Check & L1 Non-Homomorphism

- **Severity:** `HardBlock`
- **Verification Method:** `proof` (secondary: `test`, `inspection`)
- **Requirement:** (1) secp256k1 GLV decomposition MUST satisfy k === k1 + k2*lambda (mod n) with exact |k1|, |k2| < 2^128 across all boundary scalars and signs; (2) inversion-free Jacobian ECDSA verification MUST check BOTH r == X/Z^2 (mod p) AND (r + n < p && r + n == X/Z^2 (mod p)); (3) F_p and F_n types MUST remain strictly disjoint to forbid L1 field-crossing non-homomorphic casts.
- **Primary Sources:**
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/scalar_impl.h`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/ecdsa_impl.h`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_curve/fast_secp256k1.mbt`
  - `libs/crypto_curve/fast_p256.mbt`
  - `libs/crypto_field/secp256k1.mbt`
  - `libs/crypto_field/p256.mbt`
  - `libs/crypto_ecdsa/verify.mbt`
  - `spec/ecdsa_algebra_proofs.lean`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Attack secp256k1 GLV split on adversarial scalars: 0, 1, n-1, (n-1)/2, (n+1)/2, lambda, lambda^2, n - lambda, rounding-boundary values near g1/g2 half-way points, and k where k1=0 or k2=0 or k1=-2^128; check whether wNAF bit-length exceeds 129 bits or flips sign wrongly.
  2. Construct valid ECDSA signatures where x_R lies in [n, p-1] (so r = x_R - n < p - n, requiring the r + n < p branch in verify_x_matches_r_p256 and fast_secp256k1), AND forge an invalid signature where r + n >= p wraps mod p to match X/Z^2; confirm the valid one PASSES and the wrapped forgery FAILS.

### Domain 2: Encoding, Parsing & Malleability (`CAG-07`..`CAG-11`)

Strict canonical parsing, encoding, and non-malleability across ASN.1 DER (BIP-66), low-S profiles (BIP-146 / CIP-49), IEEE P1363, SEC 1 public keys, trailing/oversized input rejection, hash truncation, and full Project Wycheproof v1 adjudication.

<a id="cag-07"></a>
#### `CAG-07` — Strict ASN.1 DER / BIP-66 Signature Decoding

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `proof`, `inspection`)
- **Requirement:** DER ECDSA signature decoding MUST enforce strict BIP-66 / X.690 DER rules: exact SEQUENCE tag 0x30, exact minimal length encoding (no indefinite 0x80, no long-form length for < 128 bytes), INTEGER tag 0x02, no superfluous leading 0x00 bytes, no negative integers (MSB set without leading 0x00), no zero-length integers, and strict scalar range 1 <= r, s < n.
- **Primary Sources:**
  - `https://github.com/bitcoin/bips/blob/master/bip-0066.mediawiki`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/formats.md`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/ecdsa_impl.h`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/10-bip66-bip146-cip49-malleability.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_codec/ecdsa_sig.mbt`
  - `libs/crypto_codec/ecdsa_sig_wbtest.mbt`
  - `libs/crypto_ecdsa/verify.mbt`
  - `libs/crypto_ecdsa/wycheproof_native/wycheproof_native_wbtest.mbt`
  - `proofs/crypto/ecdsa_kernels.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Mutate valid DER signatures with BER indefinite length (0x30 0x80 ... 0x00 0x00), 2-byte length 0x81 0x44, extra leading 0x00 before an integer with MSB=0, missing 0x00 before an integer with MSB=1 (negative integer), 0x00 0x00 integer, and r=n or s=n; verify EVERY mutation is rejected with structured decode error.
  2. Fuzz DER cursor arithmetic in libs/crypto_codec/ecdsa_sig.mbt with 0-byte, 1-byte, 7-byte, and truncated length-prefix slices (e.g., 0x30 0x7f followed by 2 bytes) to hunt for out-of-bounds panics or integer wraparound.

<a id="cag-08"></a>
#### `CAG-08` — Profile-Exact Low-S Non-Malleability (BIP-146 / CIP-49 / P1363)

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `proof`)
- **Requirement:** Low-S non-malleability (1 <= s <= floor(n/2)) MUST be enforced unconditionally on signing outputs and on strict-low-S verification profiles (secp256k1 Bitcoin-DER per BIP-146 and Cardano CIP-49 per Plutus Core), while standard DER / P1363 / FIPS profiles follow their exact documented acceptance rules in profile-matrix.md with zero implicit cross-profile leniency.
- **Primary Sources:**
  - `https://github.com/bitcoin/bips/blob/master/bip-0146.mediawiki`
  - `https://github.com/cardano-foundation/CIPs/blob/master/CIP-0049/README.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/10-bip66-bip146-cip49-malleability.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/verify.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `libs/crypto_codec/ecdsa_sig.mbt`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
  - `proofs/crypto/ecdsa_kernels.mbt`
  - `spec/ecdsa_algebra_proofs.lean`
- **Adversarial Audit Attack Prompts:**
  1. Take a valid signature (r, s) and submit its negated twin (r, n - s) to verify_secp256k1_bitcoin_der and verify_secp256k1_cip49; verify BOTH strictly reject (r, n - s), AND test the exact boundary s = floor(n/2) (accept) vs s = floor(n/2) + 1 (reject) on both secp256k1 and P-256.
  2. Check whether high-S rejection happens BEFORE or AFTER curve arithmetic and verify no profile enum dispatch accidentally routes CIP-49 or Bitcoin-DER to permissive standard-DER verification.

<a id="cag-09"></a>
#### `CAG-09` — SEC 1 Public-Key Point Encoding Strictness

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** SEC 1 v2.0 Section 2.3.4 public-key decoding MUST accept only valid 33-byte compressed (0x02/0x03) and 65-byte uncompressed (0x04) non-infinity encodings (per profile constraints; e.g., CIP-49 compressed-only 33-byte keys), strictly rejecting 0x00 infinity, 0x06/0x07 hybrid encodings, non-canonical coordinates >= p, and compressed x values whose x^3+ax+b has no square root mod p.
- **Primary Sources:**
  - `https://www.secg.org/sec1-v2.pdf`
  - `https://github.com/cardano-foundation/CIPs/blob/master/CIP-0049/README.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdh.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/08-sec1-v2-encodings-and-validation.md`, `docs/crypto-assurance/sources/10-bip66-bip146-cip49-malleability.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_curve/secp256k1.mbt`
  - `libs/crypto_curve/p256.mbt`
  - `libs/crypto_ecdsa/verify.mbt`
  - `libs/crypto_codec/codec.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Submit SEC 1 hybrid encodings (0x06 and 0x07 with both matching and inverted y-parity), 1-byte 0x00 infinity, 65-byte uncompressed key to CIP-49 (which mandates 33-byte compressed keys), 33-byte compressed key with x = p (mod p = 0), and 33-byte compressed key whose RHS is a quadratic non-residue mod p; assert 100% rejection.
  2. Test compressed decoding for a point with y == 0 (if any on a test curve) or smallest/largest valid y with both 0x02 and 0x03 prefixes to confirm parity bit selection uses canonical y mod 2 after full reduction mod p.

<a id="cag-10"></a>
#### `CAG-10` — Trailing Bytes, Zero-Length/Oversized Inputs & Hash Truncation

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** Every parser and verifier MUST reject trailing bytes after DER/P1363/SEC1 objects, zero-length or oversized buffers, invalid strict UTF-8 where specified, and truncated/overlong hash inputs according to FIPS 186-5 Section 6.4.1 leftmost-bit truncation (`bits2int`) without dropping valid digests in [n, 2^256-1].
- **Primary Sources:**
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/formats.md`
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://datatracker.ietf.org/doc/html/rfc6979`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_codec/ecdsa_sig.mbt`
  - `libs/crypto_codec/codec.mbt`
  - `libs/crypto_codec/utf8_strict.mbt`
  - `libs/crypto_codec/varint.mbt`
  - `libs/crypto_ecdsa/verify.mbt`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
- **Adversarial Audit Attack Prompts:**
  1. Append 1 trailing byte (0x00, 0x01, 0x30) to a valid DER signature, a 64-byte P1363 signature (making 65 bytes), a 33-byte compressed pubkey (34 bytes), and a 65-byte uncompressed pubkey (66 bytes); assert every verifier rejects.
  2. Test ECDSA signing and verification with a crafted 32-byte digest strictly in [n, 2^256 - 1] (e.g., 0xffffffff...ffff) on both secp256k1 and P-256; verify it reduces cleanly mod n rather than rejecting valid hashes or miscomputing z.

<a id="cag-11"></a>
#### `CAG-11` — Project Wycheproof v1 Full Corpus Adjudication

- **Severity:** `HardBlock`
- **Lattice Floor:** `L0`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** All applicable C2SP/Google Project Wycheproof ECDSA v1 test suites (secp256k1 and P-256, ASN.1 DER and IEEE P1363) MUST execute automatically in CI with 0 unexpected failures, explicit documented adjudication of every `acceptable` vector per CRYPTO-Q5, and zero unlogged vector skips. For every profile with typed failure semantics (including `Secp256k1Cip49`), tests MUST assert the exact outcome class (`MalformedInputError` vs `InvalidSignature`) on every invalid vector rather than scoring mere accept/reject booleans.
- **Primary Sources:**
  - `https://github.com/C2SP/wycheproof/blob/main/README.md`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
  - `https://appsec.guide/docs/crypto/wycheproof/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/wycheproof_native/lib.mbt`
  - `libs/crypto_ecdsa/wycheproof_native/wycheproof_native_wbtest.mbt`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Inspect libs/crypto_ecdsa/wycheproof_native/lib.mbt to verify that `acceptable` vectors are NOT blanket-passed regardless of verdict, that `InvalidSignature` / `BER` / `Legacy` / `ArithmeticError` flags map strictly to profile-matrix.md CRYPTO-Q5 rules, and that the total executed tcId count matches the upstream Wycheproof JSON file.
  2. Inject a 1-line mutant that silently accepts one Wycheproof `invalid` DER vector (e.g., modified r=0 or BER padding) and confirm wycheproof_native_wbtest fails immediately.

### Domain 3: Nonce, Signing & Fault Resistance (`CAG-12`..`CAG-16`)

Deterministic nonce safety (RFC 6979), one-use custody nonce journaling and crash-unresolved fencing, mandatory stored-`Q` post-sign `self_verify` fault resistance (`CRYPTO-Q4`), prehashed signing capability gating, and Minerva/HNP lattice immunity.

<a id="cag-12"></a>
#### `CAG-12` — RFC 6979 Deterministic Nonce Derivation & Zero-r/Zero-s Retry

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `proof`)
- **Requirement:** Deterministic ECDSA nonce derivation MUST implement RFC 6979 Section 3.2 (HMAC-SHA256 DRBG) bit-for-bit, pass RFC 6979 Appendix A KATs, reject k == 0 or k >= n, and advance the DRBG state (K = HMAC(K, V || 0x00); V = HMAC(K, V)) cleanly when k is out of range OR resulting r == 0 OR s == 0.
- **Primary Sources:**
  - `https://datatracker.ietf.org/doc/html/rfc6979`
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/rfc6979.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `libs/crypto_ecdsa/crypto_ecdsa_wbtest.mbt`
  - `libs/crypto_codec/hmac.mbt`
  - `proofs/crypto/ecdsa_kernels.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Check RFC 6979 Section 3.2 step (h)(3) in libs/crypto_ecdsa/rfc6979.mbt: verify that when r == 0 or s == 0 forces a retry, the code updates K = HMAC(K, V || 0x00) and V = HMAC(K, V) rather than reusing V or aborting with an unhandled panic, AND verify retry_idx advances strictly monotonically.
  2. Test RFC 6979 bits2octets(h1) when h1 >= n (must subtract n before feeding into step d/f HMAC) and verify exact match against OpenSSL/libgcrypt/RFC 6979 Appendix A test vectors.

<a id="cag-13"></a>
#### `CAG-13` — One-Use Custody Nonce Discipline & Crash-Unresolved Fence

- **Severity:** `HardBlock`
- **Verification Method:** `model_check` (secondary: `test`, `inspection`)
- **Requirement:** Custody signing MUST record a durable 6-tuple nonce reservation before any signature release, bind every physical key to exactly one curve (CRYPTO-Q3), resolve aliases to the canonical physical key, bind digest immutably without TOCTOU, enforce monotonic key-generation fences, and retain crash-before-record reservations as Unresolved across restarts (never clearing or reusing them).
- **Primary Sources:**
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://datatracker.ietf.org/doc/html/rfc6979`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_custody/journal.mbt`
  - `libs/crypto_custody/provider.mbt`
  - `libs/crypto_custody/file_sink_native.mbt`
  - `libs/crypto_custody/custody_fs_stub.c`
  - `libs/crypto_ecdsa/sign.mbt`
  - `models/quint/ecdsa_custody_core.qnt`
  - `models/quint/ecdsa_custody_mutants/`
- **Adversarial Audit Attack Prompts:**
  1. Attempt every attack modeled in ecdsa_custody_mutants/m1..m10 directly against libs/crypto_ecdsa/sign.mbt and libs/crypto_custody/journal.mbt: simulate crash before journal flush and restart, register an alias pointing to the same physical key and attempt double-use, attempt cross-curve signing with the same key material, and mutate digest bytes between reservation and sign.
  2. Inspect libs/crypto_custody/custody_fs_stub.c and file_sink_native.mbt to verify fsync/fdatasync durability ordering on BOTH the journal file and parent directory before releasing any signed bytes.

<a id="cag-14"></a>
#### `CAG-14` — Mandatory Stored-Q Post-Sign Self-Verify & Fault-Injection Resistance (CRYPTO-Q4)

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `model_check`, `inspection`)
- **Requirement:** Every produced signature MUST pass mandatory post-sign verification against the authenticated public key Q stored at key import (NEVER recomputed from live private key d!) over an independent digest copy before release, withholding any signature corrupted by single-bit faults in [k]G, d, r, or s while explicitly documenting the A5 constant-k scope boundary.
- **Primary Sources:**
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://datatracker.ietf.org/doc/html/rfc6979`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/SECURITY.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/sign.mbt`
  - `libs/crypto_ecdsa/crypto_ecdsa_wbtest.mbt`
  - `models/quint/ecdsa_custody_core.qnt`
  - `models/quint/ecdsa_custody_mutants/m6_bypass_self_verify_or_recompute_q.qnt`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Inspect libs/crypto_ecdsa/sign.mbt to verify there is NO public API bypass around stored-Q self_verify, that the fault-injection mode cannot be enabled accidentally in production APIs, and that stored_public_key Q is never overwritten or re-derived from d during signing.
  2. Run all 4 CRYPTO-Q4 fault controls (faulted [k]G -> withheld; faulted d vs stored Q -> withheld; negative control recomputing Q'=[d']G -> leaks, proving stored Q is load-bearing; constant-k=1 -> releases valid sig, confirming A5 boundary is honestly documented).

<a id="cag-15"></a>
#### `CAG-15` — Prehashed Signing Capability Gating & Digest-Range Discipline

- **Severity:** `Required`
- **Verification Method:** `test` (secondary: `model_check`, `inspection`)
- **Requirement:** Signing caller-supplied prehashed 32-byte digests MUST be gated by an explicit, unforgeable PrehashedSignCap capability token (default sign APIs MUST hash the message internally with SHA-256) to prevent chosen-digest / cross-protocol forgery, while reducing valid digests >= n cleanly mod n.
- **Primary Sources:**
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/sign.mbt`
  - `models/quint/ecdsa_custody_mutants/m8_prehashed_without_cap.qnt`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Inspect PrehashedSignCap in libs/crypto_ecdsa/sign.mbt and pkg.generated.mbti to verify external packages cannot forge or deserialize a PrehashedSignCap without going through the audited issuance gate, and check whether a 31-byte or 33-byte prehashed slice is rejected.
  2. Attempt to pass a digest == 0 or digest == n (reduces to z = 0) into prehashed signing and verify exact FIPS 186-5 / RFC 6979 behavior without panicking or leaking k.

<a id="cag-16"></a>
#### `CAG-16` — Biased-Nonce, Lattice (HNP) & Minerva Immunity

- **Severity:** `HardBlock`
- **Verification Method:** `measurement` (secondary: `inspection`, `test`)
- **Requirement:** Nonce generation MUST be statistically unbiased across [1, n-1] (rejection sampling / RFC 6979, never raw 256-bit mod n without rejection), and secret scalar multiplication [k]G MUST execute fixed-iteration, constant-length loops with zero bit-length early-exit so Minerva / TPM-Fail / Bleichenbacher lattice key-recovery attacks gain zero leading-zero-bit timing signal.
- **Primary Sources:**
  - `https://minerva.crocs.fi.muni.cz/`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://datatracker.ietf.org/doc/html/rfc6979`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/05-dudect-and-minerva-timing.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ecdsa/rfc6979.mbt`
  - `libs/crypto_curve/fast_secp256k1.mbt`
  - `libs/crypto_curve/fast_p256.mbt`
  - `libs/silverfire_ct/native_runner/runner.mbt`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`
- **Adversarial Audit Attack Prompts:**
  1. Run a Minerva-style fixed-vs-random timing test comparing nonces with >= 16 leading zero bits (e.g., k < 2^240) against full 256-bit random nonces (k >= 2^255) on both secp256k1 and P-256 signing paths; assert Welch |t| < 4.5 with zero loop-count or window-skip divergence.
  2. Inspect libs/crypto_curve/fast_secp256k1.mbt and fast_p256.mbt to confirm NO secret scalar multiplication uses variable-length wNAF or leading-zero bit-skipping (wNAF is strictly confined to public-key verification!).

### Domain 4: Constant-Time & Microarchitectural Side Channels (`CAG-17`..`CAG-21`)

Branch-free and secret-index-free execution, zero variable-time hardware division instructions in shipped disassembly, compiler-barrier resistance against optimization leakage, statistical timing verification (`dudect` Welch's `|t| < 4.5` both idle and under 16-worker saturation with a leaky positive control), and honest `PSTATE.DIT` / x86 `DOITM` disclosure.

<a id="cag-17"></a>
#### `CAG-17` — Secret-Branch-Free & Secret-Memory-Index-Free Execution

- **Severity:** `HardBlock`
- **Verification Method:** `inspection` (secondary: `disassembly`, `proof`, `measurement`)
- **Requirement:** All secret-dependent routines (signing, CT scalar mul [k]G, RFC 6979 scalar handling, low-S normalization on signing, Fermat inversion, CT equality/select) MUST execute zero secret-dependent conditional branches and zero secret-dependent memory-index lookups, using linear full-table scans with constant-time bitmask selection. Rejection-sampling and DRBG candidate loops (RFC 6979, hedged RFC 6979, BIP-340) MUST NEVER early-break on candidate validity (`if (valid)` or `if is_nonzero.bit_and(is_lt_order).to_bool()`); they MUST execute a fixed constant-iteration window (leaving `<= 2^-128` completeness-tail probability via `FIXED_EXTRA_ROUNDS`) with branchless masked selection (`mbcrypto_rfc6979_select_candidate_ct` / `@core.ct_select_u256`), and secret-handle APIs MUST ban arbitrary caller-supplied group orders or comparison thresholds by validating every order parameter in constant time against the supported curve allowlist (`CURVE_ORDER_SECP256K1`, `CURVE_ORDER_P256`) to close chosen-order binary-search oracles.
- **Primary Sources:**
  - `https://www.bearssl.org/constanttime.html`
  - `https://safecurves.cr.yp.to/ladder.html`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/ecmult_gen_impl.h`
  - `https://github.com/hacl-star/hacl-star/blob/main/doc/Overview.rst`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/01-safecurves-criteria.md`, `docs/crypto-assurance/sources/04-bearssl-constant-time.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_core/ct.mbt`
  - `libs/crypto_core/ct_evidence.mbt`
  - `libs/crypto_field/fe9.mbt`
  - `libs/crypto_field/secret_rfc6979.mbt`
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/crypto_wasm_signer/hedged_nonce.mbt`
  - `libs/crypto_curve/fast_secp256k1.mbt`
  - `libs/crypto_curve/fast_p256.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `libs/warden/checks.mbt`
  - `proofs/crypto/ecdsa_kernels.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Inspect every line of p256_scalar_mul_base_comb_ct, secp256k1 CT scalar mul, fe9_secp_inv_ct, fe9_p256_inv_ct, and signing low-S selection for hidden branches (`if`, `match`, `&&`, `||`, early `return`, bounds-check panics) or array indexing `arr[secret_digit]` instead of full-table linear masked scan.
  2. Check whether MoonBit array bounds checks or `unsafe_get` indices in comb tables ever depend on a secret nibble/digit; verify that zero-digit handling uses constant-time point/mask blending rather than `if digit != 0`.
  3. Inspect RFC 6979, hedged RFC 6979, and BIP-340 candidate loops across C11 (`libs/crypto_ffi/csrc/mbcrypto.c`), MoonBit (`libs/crypto_field/secret_rfc6979.mbt`), and WASM (`libs/crypto_wasm_signer/hedged_nonce.mbt`) for early-break `if (valid)` branches or missing fixed-iteration windows (`<= 2^-128` tail); attempt to pass arbitrary synthetic group orders (`0x8000...0001`, `0xffff...ffff`, `p256_n - 1`) to secret-handle nonce-derivation APIs and confirm fail-closed allowlist rejection (`WD-CAG-006`).

<a id="cag-18"></a>
#### `CAG-18` — Zero Variable-Time Division/Modulo Instructions in Shipped Disassembly

- **Severity:** `HardBlock`
- **Verification Method:** `disassembly` (secondary: `inspection`)
- **Requirement:** Disassembly (`objdump -d`) of all shipped secret-handling native binaries and object files MUST contain ZERO variable-time integer division/remainder instructions (`udiv`/`sdiv` on ARM64; `div`/`idiv` on x86_64) in signing, scalar-mul, field-arithmetic, RFC 6979, and CT primitive symbols; modular inversion MUST use fixed Fermat addition chains or proven CT SafeGCD.
- **Primary Sources:**
  - `https://www.bearssl.org/constanttime.html`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/doc/safegcd_implementation.md`
  - `https://appsec.guide/docs/crypto/constant_time_tool/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/04-bearssl-constant-time.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_core/ct_evidence.mbt`
  - `libs/crypto_field/fe9.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`
- **Adversarial Audit Attack Prompts:**
  1. Compile the release native signing/CT binary and run `objdump -d` scoped to every symbol reachable from `EcdsaCustodySigner` signing, `derive_k_*`, `fe9_*_inv_ct`, and `*_comb_ct`; grep for `udiv`, `sdiv`, `div`, `idiv`, and verify count == 0.
  2. Verify that `fe9_secp_inv_public` / `fe9_p256_inv_public` (or any Euclidean/variable-time helper) is NEVER called on any secret nonce k, private key d, or intermediate signing state.

<a id="cag-19"></a>
#### `CAG-19` — Compiler-Barrier & Optimization Leakage Resistance

- **Severity:** `HardBlock`
- **Verification Method:** `disassembly` (secondary: `measurement`, `inspection`)
- **Requirement:** Constant-time masks, zero-checks, and selections MUST resist compiler branch-reintroduction under release optimization (`-O2`/`-O3`) via explicit optimization barriers, verified by inspecting generated C and native assembly for compiler-synthesized conditional branches (`cbz`/`cbnz`/`tbz`/`tbnz`/`b.eq`/`beq`/`je`/`jne`) on secret masks. Non-inlined `*_ct` C helpers — specifically `mbcrypto_rfc6979_select_candidate_ct` — MUST pass automated multi-compiler `-O2 -S` assembly checks under BOTH `gcc -std=c11 -O2 -S` AND `clang -std=c11 -O2 -S` plus optimized LLVM IR inspection (`clang -std=c11 -O2 -S -emit-llvm`) via `libs/crypto_ffi/csrc/check_ct_asm.sh`, failing closed if the symbol is absent or emits ANY conditional branch, variable-time division opcode, or LLVM IR `br i1`/`switch`/`udiv`/`sdiv`/`urem`/`srem`.
- **Primary Sources:**
  - `https://www.bearssl.org/constanttime.html`
  - `https://appsec.guide/docs/crypto/constant_time_tool/`
  - `https://appsec.guide/docs/crypto/constant_time_tool/timecop/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/04-bearssl-constant-time.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_core/ct.mbt`
  - `libs/crypto_field/fe9.mbt`
  - `libs/silverfire_ct/native_runner/ct_timer.c`
  - `libs/silverfire_ct/objdump_audit.mbt`
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/crypto_ffi/csrc/check_ct_asm.sh`
- **Adversarial Audit Attack Prompts:**
  1. Inspect the MoonBit-emitted C (`_build/native/release/.../*.c`) and compiled machine code (`objdump -d`) for `ct_eq_u64`, `ct_lt_u256`, `fe9_ct_select`, and `comb_ct` lookup loops on both Clang/ARM64 and GCC/x86_64; search specifically for LLVM/GCC turning `mask & (a ^ b)` or `0 - bit` back into `cmp + b.ne` / `test + jz` branches.
  2. Run Valgrind/Timecop taint analysis (secret bytes marked UNDEFINED via `VALGRIND_MAKE_MEM_UNDEFINED`) on a native C harness calling signing/CT primitives to catch any compiler-introduced secret-dependent jump or address calculation.
  3. Execute `libs/crypto_ffi/csrc/check_ct_asm.sh` against `libs/crypto_ffi/csrc/mbcrypto.c` under BOTH `gcc -std=c11 -O2 -S` and `clang -std=c11 -O2 -S` plus `clang -std=c11 -O2 -S -emit-llvm`, confirming `mbcrypto_rfc6979_select_candidate_ct` is non-inlined and contains zero conditional branches (`cbz`/`cbnz`/`tbz`/`tbnz`/`b.*`/`b<cc>`/`jcc`), zero division opcodes, and zero LLVM IR `br i1`/`switch`/`udiv`/`sdiv`/`urem`/`srem`; validate fail-closed detection against a leaky `if (valid)` control.

<a id="cag-20"></a>
#### `CAG-20` — Statistical Timing Verification (dudect |t| < 4.5) Idle & Under 16-Worker Saturation

- **Severity:** `HardBlock`
- **Lattice Floor:** `L0`
- **Verification Method:** `measurement` (secondary: `test`)
- **Requirement:** Statistical timing analysis (`libs/silverfire_ct` implementing dudect Welch's t-test with randomized interleaved fixed-vs-random classes and percentile cropping) MUST achieve |t| < 4.5 on native signing, CT scalar mul, and Fermat inversion BOTH idle AND under 16-worker multicore saturation, accompanied by a leaky positive-control benchmark that reliably triggers |t| > 10. Random `dudect` suites MUST be paired with pre-mined rare-event boundary-path rejection fixtures (e.g. natural P-256 first-candidate rejection `d = 1`, `digest = 0000000000000000000000000000000000000000000000000000000094695db3` where `T_0 >= n`, contrasted against an accepted first-candidate fixture) so `~2^-32` rejection-sampling branches are tested deterministically rather than hidden behind uniform random sampling. `ConstantTimeGatePolicy` MUST enforce three mandatory preconditions before admitting any receipt: (1) a verified timer-resolution floor showing counter granularity resolves the timed operation without quantization collapse, (2) a post-crop per-class sample floor of `>= 100` samples per class after every percentile crop, and (3) explicit zero-variance handling that fails closed rather than reporting `t = 0` as a pass.
- **Primary Sources:**
  - `https://github.com/oreparaz/dudect/blob/master/README.md`
  - `https://github.com/oreparaz/dudect/blob/master/src/dudect.h`
  - `https://eprint.iacr.org/2016/1123`
  - `https://appsec.guide/docs/crypto/constant_time_tool/dudect/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/05-dudect-and-minerva-timing.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_ct/stats.mbt`
  - `libs/silverfire_ct/receipt.mbt`
  - `libs/silverfire_ct/ct_stats_test.mbt`
  - `libs/silverfire_ct/native_runner/ct_timer.c`
  - `libs/silverfire_ct/native_runner/runner.mbt`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`
- **Adversarial Audit Attack Prompts:**
  1. Audit `libs/silverfire_ct/native_runner/runner.mbt` and `stats.mbt` for statistical gaming: verify sample count N is sufficiently large (not artificially tiny), cropping does not discard genuine bimodal leaks (check BOTH uncropped and p95/multi-percentile cropped Welch |t|), classes are freshly interleaved per trial, and the leaky positive control breaks |t| > 10 under the exact same timer and saturation load.
  2. Re-run the dudect suite while saturating 16 background worker processes (`selune_mcw` / verify pool) to check whether cache contention or frequency scaling reveals a secret-dependent cache-line footprint in `k_p256_tables` / `comb_x`.
  3. Execute the pre-mined natural P-256 first-candidate rejection `dudect` fixture (`d = 1`, `digest = 0000000000000000000000000000000000000000000000000000000094695db3` where `T_0 >= n`, vs. accepted first-candidate `d = 1`, `digest = ...0002`, `retry_idx = 0`) in `libs/silverfire_ct/native_runner/runner.mbt` and confirm Welch's `|t| < 4.5` both uncropped and cropped so `2^-32` rejection-loop branches are verified deterministically.

<a id="cag-21"></a>
#### `CAG-21` — Explicit Hardware Timing Caveats (PSTATE.DIT / x86 DOITM) & Target Capability Honesty

- **Severity:** `HardBlock`
- **Verification Method:** `measurement` (secondary: `inspection`, `test`)
- **Requirement:** CT measurement receipts MUST honestly probe and record hardware ISA timing posture (ARM64 `AT_HWCAP` `HWCAP_DIT` + live `PSTATE.DIT` bit via `mrs S3_3_C4_C2_5`; x86_64 `DOITM` / `IA32_UARCH_MISC_CTL` caveat), NEVER claim hardware CT where DIT/DOITM is absent or unenabled, and explicitly mark non-native (`wasm`/`wasm-gc`/`js`) signing as `Unsupported` for CT assurance (`A4` boundary).
- **Primary Sources:**
  - `https://www.intel.com/content/www/us/en/developer/articles/technical/software-security-guidance/best-practices/data-operand-independent-timing-isa-guidance.html`
  - `https://docs.kernel.org/arch/arm64/elf_hwcaps.html`
  - `https://www.bearssl.org/constanttime.html`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/04-bearssl-constant-time.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_ct/native_runner/ct_timer.c`
  - `libs/silverfire_ct/receipt.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Inspect `libs/silverfire_ct/native_runner/ct_timer.c` and `ecdsa-native-ct-receipt.json`: verify `PSTATE.DIT` is read live (not hardcoded to 1), verify whether `msr dit, #1` is enabled or honestly reported as `dit_enabled=false`, and verify x86_64 DOITM privilege requirements (ring-0 MSR `IA32_UARCH_MISC_CTL`) are explicitly disclosed rather than fabricated.
  2. Call `target_ecdsa_capability` on `wasm`, `wasm-gc`, and `js` targets and confirm signing refuses or marks CT posture explicitly `Unsupported` with zero silent downgrade.

### Domain 5: Secret Custody & Memory Hygiene (`CAG-22`..`CAG-25`)

Opaque secret types preventing accidental leakage, native `ScopedSecretBuffer` guarded `mmap` arenas (`PROT_NONE` guard pages + `mlock` + `MADV_DONTFORK` + `MADV_DONTDUMP`), compiler-safe `explicit_bzero` + volatile readback verification, and honest managed-GC heap boundary disclosure.

<a id="cag-22"></a>
#### `CAG-22` — Opaque Secret Types (Zero Debug/Show/Eq/Serialization Leakage)

- **Severity:** `HardBlock`
- **Verification Method:** `inspection` (secondary: `test`)
- **Requirement:** Private keys, nonces, HMAC keys, seeds, and `ScopedSecretBuffer` handles MUST be opaque types that do NOT implement `Show`, `Debug`, `ToJson`, `Hash`, or non-CT `Eq`, and error values MUST NEVER interpolate secret material or intermediate scalar bytes into messages, logs, or JSON telemetry.
- **Primary Sources:**
  - `https://appsec.guide/docs/languages/rust/memory-zeroization/`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/SECURITY.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_custody/types.mbt`
  - `libs/crypto_custody/isolation.mbt`
  - `libs/crypto_ffi/secret_arena.mbt`
  - `libs/crypto_ffi/scoped_view.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Audit every `pkg.generated.mbti` across `libs/crypto_custody`, `libs/crypto_ffi`, and `libs/crypto_ecdsa` for any exported `Show`, `Debug`, `Eq`, `Hash`, `to_json`, or `raw_bytes` accessor on private key or secret buffer types.
  2. Trigger every error path in `EcdsaCustodySigner` (bad curve, invalid digest, revoked key, journal write failure, self_verify fault) and assert no secret scalar hex, nonce hex, or raw key bytes appear in any error message or journal file.

<a id="cag-23"></a>
#### `CAG-23` — Native ScopedSecretBuffer Guarded Arena (mmap + PROT_NONE + mlock + MADV_DONTFORK/DONTDUMP)

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** Native secret storage MUST allocate page-aligned anonymous `mmap` buffers bracketed by `PROT_NONE` guard pages, enforce `MADV_DONTFORK` and `MADV_DONTDUMP`, attempt `mlock` with honest status reporting (never fabricating `is_mlocked == true` on `ENOMEM`/`EPERM`), and guarantee deterministic RAII wipe-and-free (`with_scoped_secret`) even when callbacks raise errors.
- **Primary Sources:**
  - `https://man7.org/linux/man-pages/man2/madvise.2.html`
  - `https://man7.org/linux/man-pages/man2/mlock.2.html`
  - `https://appsec.guide/docs/languages/rust/memory-zeroization/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/crypto_ffi/csrc/mbcrypto.h`
  - `libs/crypto_ffi/csrc/test_mbcrypto.c`
  - `libs/crypto_ffi/mbcrypto_stub.c`
  - `libs/crypto_ffi/secret_arena.mbt`
  - `libs/crypto_ffi/secret_arena_test.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Audit `libs/crypto_ffi/csrc/mbcrypto.c` around `mmap`/`mprotect`/`madvise`/`mlock`: verify guard pages immediately precede AND follow the writable data pages, verify `MADV_DONTFORK` and `MADV_DONTDUMP` failure is NOT silently ignored, test use-after-free / double-free handle rejection, and test `with_scoped_secret` when the closure raises an exception.
  2. Run a subprocess test probing `/proc/self/smaps` on the arena address to confirm `VmFlags` actually contains `dd` (`MADV_DONTDUMP`), `wi` (`MADV_DONTFORK`), and `lo` (`mlock` when permitted), and confirm reading 1 byte before/after the guard page raises SIGSEGV.

<a id="cag-24"></a>
#### `CAG-24` — Compiler-Safe Zeroization (explicit_bzero + Volatile Readback Verification)

- **Severity:** `HardBlock`
- **Verification Method:** `disassembly` (secondary: `test`, `inspection`)
- **Requirement:** Every secret wipe in native C and FFI arenas MUST use `explicit_bzero` (plus volatile byte-store fallback and compiler memory barrier `__asm__ __volatile__("" : : "r"(ptr) : "memory")`) followed by an independent volatile all-zero readback check (`is_backing_wiped`), and disassembly MUST prove the wipe call is never eliminated by dead-store optimization.
- **Primary Sources:**
  - `https://man7.org/linux/man-pages/man3/bzero.3.html`
  - `https://appsec.guide/docs/languages/rust/memory-zeroization/`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/src/ecmult_gen_impl.h`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/crypto_ffi/secret_arena.mbt`
  - `libs/crypto_ffi/secret_arena_test.mbt`
  - `libs/crypto_ffi/scoped_view.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Disassemble `mbcrypto.o` compiled at `-O3` (`objdump -d`) and verify `explicit_bzero` / volatile wipe loop and `mbcrypto_volatile_is_all_zero` are NOT elided by dead-store elimination on either GCC or Clang.
  2. Check every stack buffer inside `libs/crypto_ffi/csrc/mbcrypto.c` and `libs/crypto_ecdsa/sign.mbt` (e.g., temporary HMAC state, RFC 6979 `V`/`K`, scalar limbs `k`, `k_inv`, `d`) to ensure no unzeroized secret copy remains live on the C stack or scratch workspace after signing returns.

<a id="cag-25"></a>
#### `CAG-25` — Honest Managed-GC Heap & Non-Native Memory Hygiene Disclosure

- **Severity:** `Required`
- **Verification Method:** `inspection` (secondary: `test`)
- **Requirement:** Where MoonBit managed/RC heap or `wasm-gc`/`js` runtimes cannot prevent GC relocation, paging, or core-dump retention, documentation, capability APIs, and MARS obligations MUST honestly disclose managed-heap limits, perform best-effort explicit zeroing of mutable byte/limb scratch arrays before drop, and prohibit claiming native-arena isolation guarantees on managed heaps.
- **Primary Sources:**
  - `https://appsec.guide/docs/languages/rust/memory-zeroization/`
  - `https://www.bearssl.org/constanttime.html`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/04-bearssl-constant-time.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_custody/isolation.mbt`
  - `libs/crypto_ecdsa/sign.mbt`
  - `libs/crypto_ffi/secret_arena.mbt`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Inspect `libs/crypto_ecdsa/sign.mbt` and `libs/crypto_ffi/secret_arena.mbt`: check whether `ScopedSecretBuffer::read_bytes` creates an immutable MoonBit `Bytes` copy on the managed heap that outlives `wipe_free`, and verify whether that transient heap boundary is either eliminated or honestly disclosed in `Ecdsa015PureMoonBitMemoryZeroization`.
  2. Search all docs and receipts for over-claims asserting physical RAM zeroization on `js` or `wasm-gc` targets.

### Domain 6: Safe Multicore & Isolation (`CAG-26`..`CAG-29`)

Process-level isolation for multicore batch verification via atomic Linux `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)` + immediate `execveat` of a verify-only `selune_mcw` binary (`nm`-verified free of signing/secret symbols; `sfmt_pool.o` verified free of `kill`/`killpg`/`waitpid`/`posix_spawn`/`pidfd_spawn`), zero raw `fork` without `exec`, zero C pthreads on MoonBit's non-atomic RC heap, exclusive `pidfd_send_signal` + confirmed `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)` / `PIDFD_GET_INFO` exit ownership, typed `ENOSYS`/`EPERM`/`EINVAL` unavailability reporting with explicit `route=serial` opt-in, fail-closed `WorkerLost` handling, and `W`-invariant canonical slot-order merge across `W=1..16` and Web/Wasm runtimes.

<a id="cag-26"></a>
#### `CAG-26` — Verify-Only Worker Binary Free of Secret & Signing Symbols (`clone3` + `execveat` + `pidfd` + `nm` Audit)

- **Severity:** `HardBlock`
- **Lattice Floor:** `L2`
- **Verification Method:** `disassembly` (secondary: `inspection`, `test`)
- **Requirement:** Native Linux multicore batch verification workers MUST be launched strictly via atomic raw `syscall(SYS_clone3, ...)` with `flags = CLONE_PIDFD | CLONE_AUTOREAP` and `exit_signal = 0` in a separate address space (honoring `MADV_DONTFORK`) followed immediately by `execveat(exec_fd, "", argv, envp, AT_EMPTY_PATH)` on the parent-hashed dedicated verify-only binary (`selune_mcw`) with an empty child signal mask, default child signal dispositions, sanitized stdio (`/dev/null`), `O_CLOEXEC` / `close_range(CLOSE_RANGE_CLOEXEC)` fd closure above FD 3, and no `PR_SET_PDEATHSIG`. Two-step `posix_spawn` + `pidfd_open`, glibc 2.43 `pidfd_spawn` (`exit_signal = SIGCHLD`), and non-autoreap `clone3(CLONE_PIDFD, exit_signal = 0)` (whose `exit_signal` is reset to `SIGCHLD` by Linux `fs/exec.c:begin_new_exec()` on `execve`/`execveat`) are prohibited on this route. Worker signaling MUST use `pidfd_send_signal` exclusively; `nm -u` and `objdump -dr` on compiled `sfmt_pool.o` MUST show ZERO references to `kill`, `killpg`, `waitpid`, `posix_spawn`, `pidfd_spawn`, `fork`, `vfork`, or `pthread_create`. If `clone3` returns `ENOSYS`, `EPERM`, or `EINVAL`, the pool MUST fail closed with a distinct typed route-unavailability error and MUST NOT silently downgrade to unisolated spawn or automatic serial execution (serial execution requires explicit caller configuration and emits `route=serial`). Furthermore, `nm` / ELF symbol-table inspection MUST prove ZERO signing, key-custody, RFC 6979, or secret-arena symbols are linked into `selune_mcw`. The audit receipt MUST record the explicit inspected symbol list (not merely a zero hit count) AND the exact SHA-256 digest of the audited shipped `selune_mcw` worker binary.
- **Primary Sources:**
  - `https://man7.org/linux/man-pages/man2/clone.2.html`
  - `https://man7.org/linux/man-pages/man2/pidfd_send_signal.2.html`
  - `https://man7.org/linux/man-pages/man2/madvise.2.html`
  - `https://github.com/bitcoin-core/secp256k1/blob/master/SECURITY.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_mt/cmd/selune_mcw/main.mbt`
  - `libs/silverfire_mt/cmd/selune_mcw/moon.pkg`
  - `libs/silverfire_mt/csrc/sfmt_pool.h`
  - `libs/silverfire_mt/csrc/sfmt_pool.c`
  - `libs/silverfire_mt/test/test_sfmt_clone3_isolation.c`
  - `libs/silverfire_mt/test/check_sfmt_symbols.sh`
  - `libs/silverfire_mt/mt_native.mbt`
- **Adversarial Audit Attack Prompts:**
  1. Run `nm` and `strings` against the compiled `selune_mcw` binary and grep for `sign`, `rfc6979`, `custody`, `secret_arena`, `mbcrypto_mbt_secret`, `derive_k`, and `EcdsaCustodySigner`; assert ZERO matches.
  2. Run `libs/silverfire_mt/test/check_sfmt_symbols.sh --neg-control` against compiled `sfmt_pool.o` (both GCC and Clang) and confirm ZERO `kill`, `killpg`, `waitpid`, `posix_spawn`, `pidfd_spawn`, `fork`, `vfork`, or `pthread_create` references while confirming positive detection of `syscall`, `waitid`, and `ioctl` and rejection of the seeded negative control.
  3. Run `libs/silverfire_mt/test/test_sfmt_clone3_isolation.c` live on the pinned kernel to verify: `execveat` preserves exclusive non-SIGCHLD exit ownership, competing `waitpid(-1, 0)` and `waitpid(-1, __WALL)` return `ECHILD`, `SIGCHLD = SIG_IGN` and `SA_NOCLDWAIT` do not defeat `PIDFD_INFO_EXIT` ownership, `pidfd_send_signal` terminates hung workers cleanly, and live `seccomp` `ENOSYS`/`EPERM`/`EINVAL` filters yield distinct typed refusals with zero fallback.

<a id="cag-27"></a>
#### `CAG-27` — Zero Raw fork() Without exec & Zero C Pthreads on Non-Atomic RC Heap

- **Severity:** `HardBlock`
- **Verification Method:** `inspection` (secondary: `disassembly`)
- **Requirement:** The native multicore pool and FFI C layer MUST contain ZERO raw `fork()`/`vfork()` calls without `exec` (preventing parent secret/journal/lock inheritance) and ZERO C `pthread_create` threads executing concurrently against MoonBit's non-atomic reference-counted heap.
- **Primary Sources:**
  - `https://man7.org/linux/man-pages/man2/madvise.2.html`
  - `https://appsec.guide/docs/languages/rust/memory-zeroization/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_mt/csrc/sfmt_pool.c`
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/crypto_custody/custody_fs_stub.c`
  - `libs/silverfire_ct/native_runner/ct_timer.c`
- **Adversarial Audit Attack Prompts:**
  1. Scan every `.c` and `.mbt` file under `libs/silverfire_mt/`, `libs/crypto_ffi/`, `libs/crypto_custody/`, and `libs/crypto_execution/` AND check `nm -u` of shipped binaries for `fork`, `vfork`, `clone`, and `pthread_create`; reject any unapproved occurrence.
  2. Verify whether `posix_spawn` on glibc/musl could fall back to `clone`/`vfork` while secret pages are mapped without `MADV_DONTFORK`, confirming `CAG-23` + `CAG-26` defense-in-depth holds together.

<a id="cag-28"></a>
#### `CAG-28` — Confirmed waitpid Quiescence & Fail-Closed WorkerLost Handling

- **Severity:** `HardBlock`
- **Verification Method:** `model_check` (secondary: `test`, `inspection`)
- **Requirement:** On normal shutdown, cancellation, timeout, worker crash (SIGKILL/SIGSEGV), unexpected EOF, or malformed wire frame, the multicore coordinator MUST terminate all workers, reap every PID via confirmed `waitpid` (zero zombies/orphans), and fail closed with typed `WorkerLost`/`Timeout`/`Cancelled` errors — never returning partial unverified pass verdicts.
- **Primary Sources:**
  - `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_mt/csrc/sfmt_pool.c`
  - `libs/silverfire_mt/csrc/test_sfmt_pool.c`
  - `libs/silverfire_mt/mt_native.mbt`
  - `libs/silverfire_mt/mt_native_wbtest.mbt`
  - `libs/silverfire_mt/wire.mbt`
  - `models/quint/silverfire_multicore.qnt`
- **Adversarial Audit Attack Prompts:**
  1. Send `SIGKILL` to one worker mid-batch while 7 sibling workers return `Valid` verdicts, and inject a truncated/corrupted `SfmtFrame` with bogus length header; confirm the coordinator fails closed (`WorkerLost`), reaps all 8 PIDs via `waitpid`, and leaves zero zombie processes in `/proc`.
  2. Inject a slow/hung worker exceeding batch deadline, trigger `MtPool::cancel()`, and check `sfmt_pool.c` for PID-reuse race hazards (killing process group before waitpid, never signaling an already-reaped PID).

<a id="cag-29"></a>
#### `CAG-29` — Schedule-Invariant W-Invariant Canonical Slot-Order Merge (W=1..16 & Multi-Runtime)

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `model_check`)
- **Requirement:** Batch cryptographic verification across worker counts `W in {1, 2, 4, 8, 16}` and across native `MtPool`, Node `worker_threads`, Browser Web Workers, and sequential portable execution MUST merge outputs strictly in canonical input slot order `[0..N-1]`, producing bit-identical verdict arrays and batch digest transcripts regardless of worker scheduling order.
- **Primary Sources:**
  - `https://github.com/C2SP/wycheproof/blob/main/README.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_mt/mt_native.mbt`
  - `libs/silverfire_mt/mt_portable.mbt`
  - `libs/silverfire_mt/silverfire_mt_wbtest.mbt`
  - `libs/silverfire_mt_web/merge.mbt`
  - `libs/silverfire_mt_web/host/mt_pool.mjs`
  - `libs/crypto_execution/mt_dispatch.mbt`
  - `libs/crypto_execution/mt_dispatch_wbtest.mbt`
  - `models/quint/silverfire_multicore.qnt`
- **Adversarial Audit Attack Prompts:**
  1. Submit a mixed batch of 256 valid, invalid, high-S, malformed-DER, and cross-curve ECDSA/Ed25519 items across `W = 1, 2, 4, 8, 16` native workers AND `mt_worker_node.mjs`, injecting artificial jitter so later slots finish first; verify bit-identical slot verdicts, error codes, and transcript SHA-256 across all runs.
  2. Test duplicate slot-ID frames and out-of-range slot indices (`slot_id >= batch_len` or negative) returned by a compromised worker stub; assert the merge layer rejects immediately with fail-closed framing error.

### Domain 7: Cross-Target Determinism & Differential Interop (`CAG-30`..`CAG-32`)

Bit-identical determinism across all four MoonBit compilation targets (`native == wasm-gc == wasm == js`), multi-oracle bidirectional cross-sign and N x M cross-verify differential interop (OpenSSL, `libgcrypt`, Nettle, `node:crypto`), and dual-architecture hardware verification on ARM64 (`muninn`) and x86_64 (`huginn`).

<a id="cag-30"></a>
#### `CAG-30` — Four-Target Bit-Identical Determinism (native == wasm-gc == wasm == js)

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** All pure cryptographic algorithms (SHA-256, HMAC-SHA256, RFC 6979 KATs, field/curve arithmetic, DER/P1363/SEC1 codecs, ECDSA & Ed25519 verification, canonical batch transcripts) MUST execute cleanly and produce bit-identical outputs across all four MoonBit targets (`native`, `wasm-gc`, `wasm`, `js`) with zero integer-width, signed-shift, or JS Number/BigInt precision divergence.
- **Primary Sources:**
  - `https://datatracker.ietf.org/doc/html/rfc6979`
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`, `docs/crypto-assurance/sources/09-rfc6979-deterministic-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_core/crypto_core_test.mbt`
  - `libs/crypto_field/crypto_field_test.mbt`
  - `libs/crypto_curve/crypto_curve_test.mbt`
  - `libs/crypto_codec/crypto_codec_test.mbt`
  - `libs/crypto_ecdsa/crypto_ecdsa_test.mbt`
  - `libs/crypto_ecdsa/web_export/export.mbt`
  - `libs/silverfire_mt_web/mt_web_wbtest.mbt`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Run the deterministic corpus (including MSB-set UInt64 limbs, 64-bit right shifts `>>`, `0xffffffffffffffffUL`, RFC 6979 edge KATs, and Wycheproof edge cases) on all 4 MoonBit targets (`native`, `wasm-gc`, `wasm`, `js`) and diff exact JSON/SHA-256 transcript digests byte-for-byte.
  2. Hunt for any `Int` vs `UInt` signed right-shift (`>>`), JS 32-bit bitwise truncation, or Wasm endianness assumption in `libs/crypto_core/limbs.mbt`, `libs/crypto_field/fe9.mbt`, and `libs/crypto_codec/sha256.mbt`.

<a id="cag-31"></a>
#### `CAG-31` — Multi-Oracle Cross-Sign & N x M Cross-Verify Differential Interop

- **Severity:** `HardBlock`
- **Verification Method:** `test` (secondary: `inspection`)
- **Requirement:** Silverfire MUST pass bidirectional cross-sign and N x M cross-verify differential suites against at least three independent production cryptographic implementations (OpenSSL/`libcrypto`, `libgcrypt`, Nettle, and `node:crypto`) across secp256k1, P-256, Ed25519, SHA-256, and HMAC-SHA256, with every intentional strictness divergence (e.g., BIP-146 low-S or BIP-66 DER) explicitly documented and justified.
- **Primary Sources:**
  - `https://github.com/C2SP/wycheproof/blob/main/README.md`
  - `https://appsec.guide/docs/crypto/wycheproof/`
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `libs/crypto_ffi/differential_test.mbt`
  - `libs/crypto_ecdsa/crypto_ecdsa_wbtest.mbt`
  - `libs/crypto_execution/replay.mbt`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
  - `openspec/changes/selune-ecdsa/obligations.mars`
- **Adversarial Audit Attack Prompts:**
  1. Generate 1,000 random keys/messages across secp256k1 and P-256 (including extreme digests `>= n`, low-S/high-S twins, compressed/uncompressed keys), sign with Silverfire and verify with OpenSSL, `libgcrypt`, Nettle, and `node:crypto`, AND sign with each oracle and verify with Silverfire; investigate ANY unexplained mismatch as a HardBlock.
  2. Check `profile-matrix.md` Section 4 (Oracle Divergence Policy) to verify that whenever Silverfire is stricter than an oracle (e.g., rejecting BER or high-S), the reverse (Silverfire accepting what an oracle rejects as invalid) NEVER occurs.

<a id="cag-32"></a>
#### `CAG-32` — Dual-Architecture Hardware Verification (ARM64 + x86_64)

- **Severity:** `Required`
- **Verification Method:** `measurement` (secondary: `test`, `disassembly`)
- **Requirement:** All native cryptographic test suites, Wycheproof vectors, FFI secret-arena tests, multicore pool tests, zero-division disassembly audits, and `dudect` CT timing receipts MUST be executed and archived independently on BOTH ARM64 (`aarch64` / `muninn`) AND Intel x86_64 (`huginn`) hosts to detect architecture-specific ABI, alignment, compiler-codegen, or microarchitectural regressions.
- **Primary Sources:**
  - `https://www.intel.com/content/www/us/en/developer/articles/technical/software-security-guidance/best-practices/data-operand-independent-timing-isa-guidance.html`
  - `https://docs.kernel.org/arch/arm64/elf_hwcaps.html`
  - `https://www.bearssl.org/constanttime.html`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/04-bearssl-constant-time.md`, `docs/crypto-assurance/sources/12-hardware-ct-and-os-memory-isolation.md`
- **Silverfire Evidence Paths:**
  - `libs/silverfire_ct/native_runner/ct_timer.c`
  - `libs/crypto_ffi/csrc/mbcrypto.c`
  - `libs/silverfire_mt/csrc/sfmt_pool.c`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json`
- **Adversarial Audit Attack Prompts:**
  1. Compare `objdump -d` of the native CT/signing binaries and `ecdsa-native-ct-receipt.json` across ARM64 (`cntvct_el0`, `HWCAP_DIT`) and x86_64 (`lfence; rdtsc; lfence`, `DOITM` disclosure); confirm neither backend emits `udiv`/`sdiv`/`div`/`idiv` or secret branches and both pass `|t| < 4.5` with positive control `|t| > 10`.
  2. Check `mbcrypto.c` and `sfmt_pool.c` for page-size assumptions (e.g., 4 KiB on x86_64 vs 4 KiB/16 KiB/64 KiB on ARM64 — must query `sysconf(_SC_PAGESIZE)` dynamically, never hardcode 4096).

### Domain 8: Formal & Mechanical Assurance Traceability (`CAG-33`..`CAG-36`)

End-to-end mechanical traceability tying `moon prove` dual-prelude contracts, Lean 4 zero-`sorry` algebraic proofs (with witness and hypothesis-drop non-vacuity checks), Quint protocol models with 100% killed single-fault mutants, and MARS 1.0 `code_pin` verification onto a strictly non-upgradable `A1`–`A5` evidence lattice.

<a id="cag-33"></a>
#### `CAG-33` — moon prove Dual-Prelude Machine-Checked Contracts

- **Severity:** `HardBlock`
- **Lattice Floor:** `L2`
- **Verification Method:** `proof` (secondary: `inspection`)
- **Requirement:** Every low-level arithmetic, carry-bound, low-S selection, DER cursor-guard, CT table-lookup bound, and retry-fence contract MUST pass `./bin/selune prove` cleanly under BOTH `default` and `--machine-int` preludes with a pinned solver configuration (`toolchain.lock` via `--why3-config`), producing fresh receipt JSON pinned to the exact source tree with zero unproved obligations or bypassed preconditions. Contracts MUST sit directly on imported production symbols (`libs/crypto_proof_kernels/`) OR carry a generated-mirror content-digest diff plus a differential refinement receipt binding every mirrored kernel in `proofs/crypto/` to its exact shipped production symbol.
- **Primary Sources:**
  - `https://github.com/hacl-star/hacl-star/blob/main/README.md`
  - `https://github.com/mit-plv/fiat-crypto/blob/master/README.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `proofs/crypto/crypto_kernels.mbt`
  - `proofs/crypto/ecdsa_kernels.mbt`
  - `proofs/crypto/crypto_kernels_wbtest.mbt`
  - `openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json`
  - `openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json`
  - `openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.policy.json`
  - `openspec/changes/selune-ecdsa/receipts/proofs-crypto.machine-int.proof-receipt.json`
  - `specs/crypto/proof_receipts.json`
- **Adversarial Audit Attack Prompts:**
  1. Verify that production code imports `libs/crypto_proof_kernels/` directly for every kernel supported by `moonc prove`, and for any remaining mirror kernel in `proofs/crypto/`, check its generated-mirror content-digest diff and differential refinement receipt against `libs/crypto_field/`, `libs/crypto_codec/`, `libs/crypto_curve/`, and `libs/crypto_ecdsa/`.
  2. Check both `proofs-crypto.default.proof-receipt.json` and `proofs-crypto.machine-int.proof-receipt.json` hashes and pinned solver versions against current source files and inspect every `where { ... }` precondition for vacuous contradictions (e.g., unsatisfiable `requires` clauses).

<a id="cag-34"></a>
#### `CAG-34` — Lean 4 Zero-sorry Algebraic Soundness & Witness/Drop Non-Vacuity

- **Severity:** `HardBlock`
- **Lattice Floor:** `L3`
- **Verification Method:** `proof` (secondary: `inspection`)
- **Requirement:** `spec/ecdsa_algebra_proofs.lean`, `spec/silverfire_field_bv_proofs.lean`, and statement-bound `ProofAudit` (`spec/ProofAudit.lean` and standalone `spec/EcdsaProofAudit.lean`) MUST compile with `lake build` producing ZERO `sorry`, ZERO custom or native trust axioms (only standard Lean core axioms `propext`, `Classical.choice`, `Quot.sound` via `#print axioms`; `bv_decide` is permitted only in native/negative-control files, never in L3 positive proofs), and explicit witness plus hypothesis-drop counterexample theorems demonstrating every algebraic theorem is non-vacuous. Main theorems MUST be instantiated at the real primes (`p_secp256k1`, `p_256`, and curve orders `n`) or proved generically over a field structure whose concrete instances for `secp256k1` and `P-256` are constructed in Lean, AND each audited theorem MUST name the production symbol it models (with correspondence recorded in a MARS fidelity record and statement-bound type equality verified by `ProofAudit`).
- **Primary Sources:**
  - `https://github.com/mit-plv/fiat-crypto/blob/master/README.md`
  - `https://safecurves.cr.yp.to/complete.html`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/01-safecurves-criteria.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `spec/ecdsa_algebra_proofs.lean`
  - `spec/ProofAudit.lean`
  - `spec/verify_lean.sh`
  - `spec/receipts/lean-build-receipt.json`
- **Adversarial Audit Attack Prompts:**
  1. Run `spec/verify_lean.sh` and inspect `#print axioms` and statement-bound type checks in `spec/ProofAudit.lean` for EVERY exported theorem in `spec/ecdsa_algebra_proofs.lean` and `spec/silverfire_field_bv_proofs.lean`; reject any occurrence of `sorryAx`, custom `axiom`, `native_decide` on unverified code, `Lean.ofReduceBool` / `Lean.trustCompiler`, or a theorem body weakened to `True := trivial`.
  2. Check that main curve completeness and primality theorems instantiate real `secp256k1` and `P-256` primes (not only toy `ZMod 67`/`ZMod 79`), name their modeled production symbols, and pair every hypothesis with concrete witness and hypothesis-drop counterparts to verify zero vacuity.

<a id="cag-35"></a>
#### `CAG-35` — Quint Model Checking & 100% Killed Single-Fault Mutants

- **Severity:** `HardBlock`
- **Lattice Floor:** `L1`
- **Verification Method:** `model_check` (secondary: `inspection`)
- **Requirement:** Every Quint protocol model (`models/quint/ecdsa_custody.qnt`, `models/quint/silverfire_multicore.qnt`, and ideal functionality `models/quint/custody_ideal.qnt`) MUST explicitly enumerate the production state it abstracts and its abstraction soundness argument, pass all safety invariants with zero violations on the clean model, AND kill 100% of single-fault mutants (including every production custody or multicore defect discovered in security audits) under Quint simulation / Apalache model checking. Each mutant MUST run under its own per-mutant `main` module, and a kill counts ONLY on exit code `1` with a `[violation]` line naming the expected invariant (any `error: [QNT` diagnostic classifies as `tool-error`, never a kill).
- **Primary Sources:**
  - `https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf`
  - `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/03-wycheproof-ecdsa-and-bugs.md`, `docs/crypto-assurance/sources/06-nist-fips-186-5-ecdsa.md`
- **Silverfire Evidence Paths:**
  - `models/quint/ecdsa_custody.qnt`
  - `models/quint/ecdsa_custody_core.qnt`
  - `models/quint/ecdsa_custody_mutants/`
  - `models/quint/silverfire_multicore.qnt`
  - `openspec/changes/selune-ecdsa/obligations.mars`
  - `openspec/changes/selune-ecdsa/receipts/ecdsa-quint-mutants-receipt.json`
- **Adversarial Audit Attack Prompts:**
  1. Check every mutant in `models/quint/ecdsa_custody_mutants/` and every multicore mutant (`MTM1..MTM8`) to confirm each runs via its own per-mutant `main` module and exits `1` with a `[violation]` line on a REAL safety invariant (not a `[QNT` parse/type error or deadlock), and verify every custody/multicore defect discovered in audit has a corresponding killed mutant.
  2. Verify each model explicitly lists the production state it abstracts (`libs/crypto_custody/`, `libs/crypto_ecdsa/sign.mbt`, `libs/silverfire_mt/`) and test whether removing a production guard (such as stored-`Q` verification, directory `fsync`, or parent re-verification of worker verdicts) yields a concrete counterexample.

<a id="cag-36"></a>
#### `CAG-36` — MARS 1.0 code_pin Integrity & Non-Upgradable Evidence Lattice (A1-A5)

- **Severity:** `HardBlock`
- **Lattice Floor:** `L3`
- **Verification Method:** `inspection` (secondary: `proof`, `test`)
- **Requirement:** `openspec/changes/selune-ecdsa/obligations.mars` (and sibling `openspec/changes/selune-v030/verification/multicore/obligations.mars`) MUST pass `mars1 check --fresh` and `mars1 audit` with 0 errors and 0 warnings, bind every implementation obligation via declaration-aware live SHA-256 `code_pin`s (matching real code declarations, never comments, and bound to cited receipt source digests), and enforce a strictly non-upgradable `L0`–`L3` evidence lattice (`A1`–`A5` assumptions never downgraded to proved theorems; empirical tests/measurements never misrepresented as formal proofs). As a status-based release criterion, EVERY `HardBlock` gate (`CAG-01`..`CAG-36`) MUST map to at least one MARS row whose computed closure rank (`L0`/`L1`/`L2`/`L3`) meets or exceeds that gate's `lattice_floor`; a ledger consisting of `open` drafts fails `CAG-36`.
- **Primary Sources:**
  - `https://github.com/hacl-star/hacl-star/blob/main/doc/Overview.rst`
  - `https://appsec.guide/docs/crypto/constant_time_tool/`
- **Local Provenance Excerpts:** `docs/crypto-assurance/sources/02-trail-of-bits-testing-handbook.md`, `docs/crypto-assurance/sources/11-hacl-fiat-libsecp256k1-invariants.md`
- **Silverfire Evidence Paths:**
  - `openspec/changes/selune-ecdsa/obligations.mars`
  - `openspec/changes/selune-ecdsa/qa-3roles.md`
  - `openspec/changes/selune-ecdsa/profile-matrix.md`
  - `specs/crypto/v030-contracts.json`
  - `specs/crypto/proof_receipts.json`
  - `spec/SELUNE.mars`
- **Adversarial Audit Attack Prompts:**
  1. Run `mars1 check --fresh` and `mars1 status --fresh --audit --json` on `openspec/changes/selune-ecdsa/obligations.mars`; verify 0 `MARS-E0xx` errors and 0 `MARS-W0xx` warnings, confirm EVERY `HardBlock` gate maps to a row whose computed closure meets or exceeds its `lattice_floor`, and verify a 1-byte edit or comment-only `code_pin` symbol triggers a diagnostic.
  2. Audit every row in `obligations.mars` and `qa-3roles.md` for evidence-lattice inflation: reject any claim that upgrades `L0` -> `L1`/`L2`/`L3`, accepts unverified `open` drafts as satisfying `CAG-36`, or hides `A1`–`A5` trust boundaries (especially `A4` hardware DIT/DOITM and `A5` constant-k self-verify limit).

---

## 5. Stage 4 Structural Gates & Bounded-Audit Episode Receipt

Alongside `CAG-01`..`CAG-36`, every cryptographic release satisfies three Stage 4 structural gates and one terminal `bounded-audit` episode receipt (mirrored in `crypto-hard-gate-checklist.json` under `stage_4_structural_gates` and `bounded_audit_episode_requirement`):

1. **Five-Bone Algebraic Skeleton Gate (`docs/ALGEBRAIC-CRYPTO-SKELETON.md`):** Execute automated vector checks covering all five bones (`Fp != Fn` domain separation, affine equalizer plus projective RCB commuting square paired with shipped order-13 subgroup tests distinct from the toy `E(F_79)` BigInt oracle, fail-closed `struct`/`enum` verification outcomes, split low-S quotient section `q o j = id_Q`, and substructural linear nonce rails treated honestly as a typed architecture check, not a security proof).
2. **Classical Diagram & Exposition Gate (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` + diagram lints):** Confirm every universal diagram names exact hypotheses, exact `(beta)`/`(eta)`/`(Eq)`/`(Univ)` law tags, exact repo types versus schematic shorthand, and zero cropped labels across desktop (`960px`) and narrow (`420px`) renders.
3. **Permanent Warden Cryptographic Guards (`WD-CAG-001`..`WD-CAG-005`, `WD-RCPT-001`, `WD-ABI-001`):** Verify `./bin/selune warden gate` reports 36/36 intact `CAG-01`..`CAG-36` gates, zero public raw-`FixedArray` / unchecked `.unsafe_get`/`.unsafe_set` crypto API leaks (`WD-CAG-004`), all cited checklist receipt paths present on disk as non-empty JSON (`WD-CAG-005`), zero broken receipts (`WD-RCPT-001`), and 6-surface Silverfire ABI parity (`WD-ABI-001`).
4. **Bounded-Audit Terminal Episode Receipt (`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md`):** Record a tree-bound `T3` audit-episode receipt exhibiting `AuditTerminationDecision::Accepted(deferred_ids)`, strictly disjoint `author_families`, `auditor_families`, and `arbiter_family` (when external arbitration triggers), zero open `HardBlock` findings, and `git_tree` matching every cited gate receipt.

---

## 6. Mechanical Verification Commands

Run from `/home/hoskinson/moonbit-agentic-platform`:

```bash
# 1. Verify primary-source archive integrity
(cd docs/crypto-assurance/sources && sha256sum -c MANIFEST.sha256)

# 2. Validate machine-readable checklist schema, 36 gates, lattice_floor, and non-empty HardBlock receipt_paths
jq -e '
  (.gates | length) == 36
  and (.domains | length) == 8
  and ([.gates[] | select(.severity == "HardBlock" and ((.receipt_paths // []) | length) == 0)] | length) == 0
  and ([.gates[] | select((.lattice_floor // "") | test("^L[0-3]$") | not)] | length) == 0
  and (.stage_4_structural_gates.five_bone_gate.id == "S4-FIVE-BONE")
  and (.bounded_audit_episode_requirement.required_decision == "Accepted")
' docs/crypto-assurance/crypto-hard-gate-checklist.json

# 3. Verify every listed receipt_paths file exists on disk and is valid non-empty JSON
jq -r '.gates[].receipt_paths[]' docs/crypto-assurance/crypto-hard-gate-checklist.json | sort -u | while read -r p; do
  test -s "$p" && jq -e 'type == "object" and (keys | length) > 0' "$p" >/dev/null
done

# 4. Verify zero Python scripts inside docs/crypto-assurance
test "$(find docs/crypto-assurance -name '*.py' | wc -l)" -eq 0
```
