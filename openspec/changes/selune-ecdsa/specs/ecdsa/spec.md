# Capability Specification: Selûne ECDSA (`secp256k1` + `P-256`)

## ADDED Requirements

<!-- 1. Domain Parameters & Algebraic Type Separation -->

### Requirement: ECDSA-001 Pinned Curve Domain Parameters
The ECDSA domain registry SHALL pin exact constants $(p, n, \lfloor n/2 \rfloor, a, b, G_x, G_y, h=1)$ for `secp256k1`, `secp256r1`, and pedagogical toy curve `toy_f79_b7` matching `curve-params.json` by SHA-256 digest.

### Requirement: ECDSA-002 Distinct Field and Scalar Types
The arithmetic layer SHALL expose distinct nominal types for base-field elements (`Fp`), scalar-field elements (`Fn`), and non-zero scalars (`NonZeroScalar`) so callers cannot interchange base-field and scalar-field arithmetic or divide by zero.

### Requirement: ECDSA-003 Exact Canonical Modular Arithmetic
Every public `Fp` and `Fn` operation (`add`, `sub`, `neg`, `mul`, `sqr`, `inv`) SHALL maintain canonical reduction ($0 \le x < p$ or $0 \le x < n$) and match the unbounded-integer MoonBit reference evaluator across boundary, carry-stress, and oracle inputs.

### Requirement: ECDSA-004 Branchless Fermat Modular Inversion
Scalar and field inversion on secret-capable paths SHALL compute $x^{m-2} \bmod m$ via fixed-sequence addition chains (zero secret-dependent branches and zero `/` or `%` instructions), returning `0` on `0` in constant time and rejecting zero before `NonZeroScalar` construction.

<!-- 2. Elliptic Curve Group Law & Public-Key Validation -->

### Requirement: ECDSA-005 Complete Projective Group Law
Curve addition and doubling SHALL use complete Renes–Costello–Batina projective formulas (Algorithms 7–9 for $a = 0$ on `secp256k1` and `toy_f79_b7`; Algorithms 4–6 for $a = -3$ on `P-256`) with zero exceptional cases for $P = Q$, $P = -Q$, or $P, Q = \mathcal{O}$.

### Requirement: ECDSA-006 Validated Public Key Construction
Every `AffinePoint` / `PublicKey` decoder (SEC 1 v2.0 §2.3.4 compressed 33-byte `0x02`/`0x03` and uncompressed 65-byte `0x04`) SHALL reject the point at infinity (`0x00`), coordinates $\ge p$, points not satisfying $y^2 \equiv x^3 + ax + b \pmod p$ (including quadratic-twist points), wrong lengths, and trailing bytes. Because $h = 1$ for both curves, on-curve non-infinity validation guarantees membership in the prime-order subgroup $\langle G \rangle$.

### Requirement: ECDSA-007 Constant-Time Fixed-Window Base-Point Multiplication
Secret scalar multiplication $[k]G$ SHALL use fixed-window constant-time table lookup (`ct_lookup` scanning every entry unconditionally with `Choice` masks) and complete projective addition with zero secret-dependent branches or memory-index leaks.

<!-- 3. Codecs, Hash Framing & Malleability Policy -->

### Requirement: ECDSA-008 Strict BIP-66 ASN.1 DER Signature Codec
When a profile selects DER encoding, the signature decoder SHALL enforce BIP-66 strict DER (exact `0x30` sequence tag, short-form exact length, exact `0x02` integer tags for $r$ and $s$, positive minimal big-endian encoding rejecting negative MSB or unnecessary `0x00` padding, zero trailing bytes, and $1 \le r, s < n$).

### Requirement: ECDSA-009 Fixed 64-Byte P1363 / CIP-49 Signature Codec
When a profile selects P1363/CIP-49 encoding, the signature decoder SHALL require exact 64-byte big-endian `r || s` with $1 \le r, s < n$ and reject any other length or out-of-range component.

### Requirement: ECDSA-010 Explicit Malleability (Low-S) Policy
Every ECDSA profile SHALL declare an explicit `MalleabilityPolicy` (`StrictLowS` enforcing $1 \le s \le \lfloor n/2 \rfloor$, or `AllowHighS` permitting $1 \le s < n$). Signing under `StrictLowS` SHALL normalize $s > \lfloor n/2 \rfloor$ to $n - s$; verification under `StrictLowS` (including `Secp256k1Cip49` and `Secp256k1StrictDer`) SHALL reject $s > \lfloor n/2 \rfloor$ with a stable error code.

### Requirement: ECDSA-011 RFC 6979 HMAC-SHA-256 Deterministic Nonce Derivation
The nonce deriver `derive_k(curve, d, h1, retry_idx)` SHALL implement RFC 6979 §3.2 using `crypto_codec` HMAC-SHA-256 (`bits2int`, `int2octets`, `bits2octets`, deterministic DRBG update loop), producing bit-identical `k` to RFC 6979 Appendix A.2.5 and dual C oracles.

### Requirement: ECDSA-012 Typed Zero-Component Policy (`r = 0` or `s = 0`)
When signing produces $r = 0$ or $s = 0$, the signer SHALL obey its profile's explicit `ZeroComponentPolicy`: `Rfc6979Retry` advances the DRBG state monotonically up to a bounded retry ceiling (`MAX_RFC6979_RETRIES`); `FipsFailClosed` aborts the attempt without releasing a signature or reusing the nonce.

<!-- 4. Verification, Signing Custody & Protocol Vocabulary -->

### Requirement: ECDSA-013 Pure Deterministic Cross-Target Verification
`verify_core` and profile verification functions SHALL be pure functions with zero I/O, zero mutable global state, and zero custody dependency, checking $r, s \in [1, n-1]$, $R = [u_1]G + [u_2]Q \ne \mathcal{O}$, and $x_R \bmod n = r$ (explicitly covering $x_R \ge n$).

### Requirement: ECDSA-014 Cross-Target Determinism Across 4 Targets
For identical inputs across the frozen Wycheproof and dual/triple oracle corpus, verification SHALL produce bit-identical results and stable error codes on `native`, `wasm`, `wasm-gc`, and `js` (`SCR-008`).

### Requirement: ECDSA-015 Custody-Confined Signing & Opaque Key Handles
Production ECDSA signing SHALL execute only on `native` through `crypto_custody` opaque key handles; private key bytes SHALL NOT cross the node boundary or appear in errors, logs, or transcripts.

### Requirement: ECDSA-016 Checked Protocol Vocabulary Signing Pipeline
ECDSA signing SHALL be declared in `libs/protocol_vocab` as the checked sequential composition `authorize ; bind_transcript ; reserve ; derive_k ; sign_core ; self_verify ; record ; release` with one-use nonce policy keyed by `(key_id, key_epoch, digest, retry_idx)` and explicit crash-unresolved reservation retention.

### Requirement: ECDSA-017 Mandatory Post-Sign Self-Verification
Before releasing any signature from `sign_core`, the signer SHALL run `verify_core` against the derived public key and message digest and fail closed (without releasing bytes) if self-verification fails.

### Requirement: ECDSA-018 Explicit Domain Separation & Prehashed Capability Gate
Default signing (`sign_transcript`) SHALL hash a domain-separated `crypto_codec::Transcript` via SHA-256. Prehashed signing (`sign_prehashed`) SHALL require a distinct typed capability and policy flag so callers cannot accidentally substitute a raw 32-byte digest for a transcript-bound message.

### Requirement: ECDSA-019 Native-Only Signing Posture & Target Honesty
The target capability manifest SHALL advertise verification as `Supported` on all 4 targets and signing as `Supported` on `native` only (marking `wasm`, `wasm-gc`, and `js` signing `unsupported` per `SCR-002`).

### Requirement: ECDSA-020 Cardano CIP-49 Interoperability Profile
The `Secp256k1Cip49` verification profile SHALL accept a 33-byte SEC 1 compressed `secp256k1` public key, a 32-byte prehashed message digest, and a 64-byte raw `r || s` signature, enforcing strict on-curve validation and low-$S$ normalization matching Cardano Plutus CIP-49 semantics.

<!-- 5. Formal Proofs, Model Checking, Oracles & CT Evidence -->

### Requirement: ECDSA-021 Dual-Prelude `moon prove` Arithmetic Kernels (`default` + `--machine-int`)
Bounded arithmetic, range predicates ($x < p$, $1 \le x < n$), low-$S$ normalization, strict DER length checks (`der_uint256_bounds_ok`), `ct_lookup` bounds, and retry-index fence guards (`rfc6979_retry_allowed`) SHALL carry `moon prove` contracts directly on imported production kernels in `libs/crypto_proof_kernels/` and on the `31/31` dual-prelude arithmetic kernels in `proofs/crypto` (`proofs/crypto/ecdsa_kernels.mbt`, `proofs/crypto/crypto_kernels.mbt`, `proofs/crypto/mont_fe9_kernels.mbt`)—bridged to the shipped constant-time bitwise/widened implementations in `libs/crypto_*` (`fe9_secp_reduce_d17`, `fe9_p256_reduce_d17`) by generated-mirror parity checks and 4-target differential refinement tests—verified under BOTH `default` and `--machine-int` preludes via `./bin/selune prove` with pinned `toolchain.lock` solver configuration and independently derived `ProofGatePolicy` receipts, pending upstream `moonbitlang/moonbit-docs#1384` for unsigned bitwise operators in `moonc prove`.

### Requirement: ECDSA-022 Quint Custody Model & Negative Mutants
`models/quint/ecdsa_custody.qnt` (with ideal functionality `models/quint/custody_ideal.qnt`) SHALL model single-digest nonce binding, key-material lifecycle, split commit crash-unresolved reservation retention, record-before-release, generation fencing, monotonic retry index, self-verify before release, alias exclusion, and prehashed capability gating, paired with per-mutant `main` negative mutants (`m1`–`m16`, including every custody defect found in audit) each exiting `1` with `[violation]` on its target invariant.

### Requirement: ECDSA-023 Lean 4 Algebraic Soundness (`Std`, Kernel-Verified Lean 4.35.0)
`spec/ecdsa_algebra_proofs.lean`, `spec/silverfire_field_bv_proofs.lean`, and statement-bound `ProofAudit` (`spec/ProofAudit.lean` and standalone `spec/EcdsaProofAudit.lean`) SHALL discharge group-level ECDSA signing correctness (`L1`), low-$S$ validity equivalence (`L2`), and complete Renes–Costello–Batina projective addition and doubling equivalence across $P=Q$, $P=-Q$, and $\mathcal{O}$ (`L3`, instantiated at the real `secp256k1` and `P-256` primes) using `Std` (kernel-verified Lean 4.35.0 with zero `sorry` and zero external axioms beyond `propext`, `Classical.choice`, `Quot.sound`), with inhabited witnesses and premise-drop checks.

### Requirement: ECDSA-024 Multi-Oracle Differential Testing, CT Receipt & Non-Upgradable Assumptions
Native verification and signing SHALL be tested differentially against OpenSSL 3.6.5 (`nonce-type=1`), `libgcrypt 1.12.4` (`rfc6979`), Nettle/Hogweed 4.0 (P-256), and all 1,938 pinned Wycheproof v1 vectors, producing a digest-pinned frozen corpus + oracle divergence table; native signing SHALL carry a `crypto_core` `ConstantTimeEvidenceReceipt` with a detected leaky positive control; and hardness assumptions `A1`–`A5` SHALL remain `NonUpgradableEvidence` in `openspec/changes/selune-ecdsa/obligations.mars`.
