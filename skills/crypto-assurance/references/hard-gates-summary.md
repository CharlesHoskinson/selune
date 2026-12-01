# Hard-Gate Cryptographic Assurance Summary (`CAG-01`..`CAG-36`)

This quick reference summarizes all 36 cryptographic hard gates, the non-upgradable evidence lattice (`L0`–`L3`), the explicit trust boundaries (`A1`–`A5`), and the primary repository artifacts. Every gate entry matches `docs/crypto-assurance/crypto-hard-gate-checklist.json` one-to-one.

---

## 1. Compact 36-Gate Matrix (8 Domains)

Of the 36 gates below, 33 carry `HardBlock` severity (release-halting, non-waivable by prose) and 3 carry `Required` severity (`CAG-15`, `CAG-25`, `CAG-32`).

| ID | Domain | Hard-Gate Criterion | Severity | Primary Method | Lattice Floor |
|---|---|---|---|---|---|
| `CAG-01` | D1 Algebraic & Curve | Pinned curve domain parameters (`p, a, b, G, n, h=1`, GLV constants) and rigidity | `HardBlock` | `test` | `L0` + `L3` |
| `CAG-02` | D1 Algebraic & Curve | Bounded limb overflow and carry-chain no-overflow invariants (`fe9`, `U256`, Solinas fold) | `HardBlock` | `proof` | `L2` / `L3` |
| `CAG-03` | D1 Algebraic & Curve | Canonical field reduction `[0, p-1]` / `[0, n-1]` and total `U512` reduction | `HardBlock` | `test` | `L2` |
| `CAG-04` | D1 Algebraic & Curve | Projective completeness and exceptional-case immunity (`P+O`, `P+P`, `P+(-P)`, `[0]P`) | `HardBlock` | `proof` | `L3` |
| `CAG-05` | D1 Algebraic & Curve | Twist, subgroup, and full SEC 1 §3.2.2.1 on-curve public-key validation | `HardBlock` | `test` | `L0` |
| `CAG-06` | D1 Algebraic & Curve | GLV Babai lattice bounds (`|k1|,|k2| < 2^128`), `r+n < p` verify check, `L1` field separation | `HardBlock` | `proof` | `L2` / `L3` |
| `CAG-07` | D2 Encoding & Parsing | Strict ASN.1 DER / BIP-66 decoding (reject BER, non-minimal lengths, negative/padded ints) | `HardBlock` | `test` | `L0` + `L2` |
| `CAG-08` | D2 Encoding & Parsing | Profile-exact low-S non-malleability (BIP-146, CIP-49, signing normalization, P1363 rules) | `HardBlock` | `test` | `L0` + `L3` |
| `CAG-09` | D2 Encoding & Parsing | SEC 1 v2.0 public-key encoding strictness (reject `0x00` infinity, `0x06`/`0x07` hybrid, `x >= p`) | `HardBlock` | `test` | `L0` |
| `CAG-10` | D2 Encoding & Parsing | Reject trailing bytes, zero-length/oversized frames; exact FIPS 186-5 `bits2int` truncation | `HardBlock` | `test` | `L0` |
| `CAG-11` | D2 Encoding & Parsing | Project Wycheproof v1 full ECDSA/ECDH corpus pass with `CRYPTO-Q5` `acceptable` adjudication | `HardBlock` | `test` | `L0` |
| `CAG-12` | D3 Nonce & Fault | RFC 6979 HMAC-SHA256 deterministic `k`, KAT parity, and clean zero-`r`/zero-`s` DRBG retry | `HardBlock` | `test` | `L0` + `L2` |
| `CAG-13` | D3 Nonce & Fault | One-use durable custody nonce journal, single-curve binding, alias & crash-unresolved fence | `HardBlock` | `model_check` | `L1` + `L0` |
| `CAG-14` | D3 Nonce & Fault | Mandatory stored-`Q` post-sign `self_verify` (`CRYPTO-Q4`) catching single-bit `[k]G`/`d` faults | `HardBlock` | `test` | `L1` + `L0` |
| `CAG-15` | D3 Nonce & Fault | Unforgeable `PrehashedSignCap` capability gating and valid `digest >= n` reduction | `Required` | `test` | `L1` + `L0` |
| `CAG-16` | D3 Nonce & Fault | Biased-nonce, Hidden Number Problem lattice, and Minerva bit-length timing immunity | `HardBlock` | `measurement` | `L2` + `L0` |
| `CAG-17` | D4 Constant-Time | Zero secret-dependent branches and zero secret-indexed table lookups (full-table CT scan) | `HardBlock` | `inspection` | `L2` |
| `CAG-18` | D4 Constant-Time | Zero `udiv`/`sdiv`/`div`/`idiv` instructions in shipped native disassembly of secret routines | `HardBlock` | `disassembly` | `L2` |
| `CAG-19` | D4 Constant-Time | Compiler-barrier resistance preventing `-O2`/`-O3` branch reintroduction in emitted assembly | `HardBlock` | `disassembly` | `L2` |
| `CAG-20` | D4 Constant-Time | Statistical `dudect` Welch's `|t| < 4.5` idle AND under 16-worker saturation + leaky control `|t| > 10` | `HardBlock` | `measurement` | `L0` |
| `CAG-21` | D4 Constant-Time | Honest ARM64 `PSTATE.DIT` / x86_64 `DOITM` probing and non-native signing `Unsupported` status | `HardBlock` | `measurement` | `L0` (`A4`) |
| `CAG-22` | D5 Custody & Memory | Opaque secret types with zero `Show`, `Debug`, `Eq`, `Hash`, or JSON/log serialization | `HardBlock` | `inspection` | `L0` |
| `CAG-23` | D5 Custody & Memory | Native `ScopedSecretBuffer` (`mmap`, `PROT_NONE` guards, `mlock`, `MADV_DONTFORK`, `MADV_DONTDUMP`) | `HardBlock` | `test` | `L2` + `L0` |
| `CAG-24` | D5 Custody & Memory | Compiler-safe `explicit_bzero` + memory barrier + volatile all-zero readback verification | `HardBlock` | `disassembly` | `L2` |
| `CAG-25` | D5 Custody & Memory | Honest managed-GC heap and non-native memory zeroization boundary disclosure | `Required` | `inspection` | `L0` |
| `CAG-26` | D6 Multicore & Isolation | Verify-only `selune_mcw` launched via `posix_spawn`+`exec`, `nm`-audited free of secret/sign symbols | `HardBlock` | `disassembly` | `L2` + `L0` |
| `CAG-27` | D6 Multicore & Isolation | Zero raw `fork()` without `exec` and zero C pthreads sharing non-atomic RC heap | `HardBlock` | `inspection` | `L0` |
| `CAG-28` | D6 Multicore & Isolation | Confirmed `waitpid` worker quiescence and fail-closed `WorkerLost`/`Timeout`/`Cancelled` | `HardBlock` | `model_check` | `L1` + `L0` |
| `CAG-29` | D6 Multicore & Isolation | Schedule-invariant `W`-invariant canonical slot-order merge (`W=1..16`, native & Web/Wasm) | `HardBlock` | `test` | `L1` + `L0` |
| `CAG-30` | D7 Cross-Target Interop | Four-target bit-identical determinism (`native == wasm-gc == wasm == js`) | `HardBlock` | `test` | `L0` |
| `CAG-31` | D7 Cross-Target Interop | Multi-oracle cross-sign and N-by-M cross-verify vs OpenSSL, `libgcrypt`, Nettle, `node:crypto` | `HardBlock` | `test` | `L0` |
| `CAG-32` | D7 Cross-Target Interop | Dual-architecture native verification on ARM64 (`aarch64`) and Intel `x86_64` | `Required` | `measurement` | `L0` + `L2` |
| `CAG-33` | D8 Formal Traceability | Dual-prelude `moon prove` contracts with signed receipts and zero mirror drift | `HardBlock` | `proof` | `L2` |
| `CAG-34` | D8 Formal Traceability | Lean 4 zero-`sorry`, standard-axiom `#print axioms`, plus witness and drop counterexamples | `HardBlock` | `proof` | `L3` |
| `CAG-35` | D8 Formal Traceability | Quint safety models passing clean + 100% killed single-fault mutants (`m1..m10`, `MTM1..MTM6`) | `HardBlock` | `model_check` | `L1` |
| `CAG-36` | D8 Formal Traceability | MARS 1.0 `code_pin` verification (0 diagnostics) and non-upgradable `L0`–`L3` / `A1`–`A5` lattice | `HardBlock` | `inspection` | `L3` |

---

## 2. Non-Upgradable Evidence Lattice (`L0`–`L3`)

The MARS checker (`mars1 check --fresh` and `mars1 audit`) and `libs/formal_bridge/` (`FormalGatePolicy::verify`) enforce strict separation between four closure ranks. Lower ranks never satisfy obligations pinned to higher ranks.

| Lattice Rank | `mars1` Closure Tag | Qualifying Evidence or Proof Backends | Hard Prohibitions |
|---|---|---|---|
| **L0 — Empirical** | `open` (`evidence`) | Unit tests, Wycheproof v1, multi-oracle differentials, ASan/UBSan, `MADV_DONTFORK` canary, statistical `dudect` | Never satisfies `proof binsec_rel`, `proof cryptoline`, `proof cbmc`, `proof moon_prove`, or `proof lean`. |
| **L1 — Bounded Formal** | `bounded-verified` | Quint simulation/BMC, `CbmcBounded(k)` with finite unwind `k`, bounded `BINSEC` traces | Never promotes to `L2` unless unwinding assertions pass with zero truncated loops or `explore all` exhausts all paths. |
| **L2 — Implementation Verified** | `implementation-verified(<lane>)` | Direct `moon prove` (dual prelude), `CryptoLine` (`Singular` + `Bitwuzla`), `BINSEC/Rel` (`explore all` CT & secret erasure), `CBMC` (total unwind), `Frama-C` WP, Galois `SAW` | Requires live SHA-256 `code_pin`, passing `PositiveControlRecord` (`control_detected == true`), explicit `assumptions[]`, and matching `host_arch`. |
| **L3 — Kernel-Audited Proof** | `model-proved` / `implementation-proved` | Lean 4 kernel (`lake build`, `ProofAudit.lean`, `bv_decide`, `grind`, zero `sorry`, core axioms only) and Veil | Highest rank; independent of external SMT/CAS TCBs. |

---

## 3. Explicit Trust Boundaries (`A1`–`A5`)

Every release receipt must declare these five non-discharged boundaries verbatim rather than pretending formal proofs eliminate them:

- **Assumption `A1` (ECDLP Hardness):** Discrete logarithm hardness on secp256k1 and NIST P-256 (or the target protocol's underlying group or pairing assumption).
- **Assumptions `A2` and `A2b` (SHA-256 Collision Resistance & Random Oracle):** Collision resistance and preimage or random-oracle properties of the hash primitive binding messages to scalar digests.
- **Assumption `A3` (HMAC-SHA256 PRF):** Pseudorandomness of HMAC-SHA256 underlying RFC 6979 deterministic nonce generation.
- **Assumption `A4` (Hardware Microarchitectural Timing Boundary):** ISA constant-time guarantees hold only where ARM64 `PSTATE.DIT` or Intel `DOITM` is supported and active; transient execution, electromagnetic, and power side channels outside the ISA model remain explicit trust assumptions.
- **Assumption `A5` (Single-Fault Post-Sign Self-Verify Boundary):** Stored-`Q` post-sign `self_verify` catches single-bit faults in `[k]G`, `d`, `r`, or `s`, but cannot detect a valid signature produced under a forced constant or repeated nonce `k`.

---

## 4. Algebraic Skeleton, Classical Diagram & Warden Release Check

Pair the 36 `CAG-01`..`CAG-36` gates with three structural release gates before publishing cryptographic documentation or diagrams:

1. **Five-Bone Algebraic Skeleton Gate (`docs/ALGEBRAIC-CRYPTO-SKELETON.md`):** Execute concrete test vectors covering disjoint prime fields (`𝔽ₚ ≠ 𝔽ₙ`), the affine curve equalizer `E_aff(𝔽ₚ)`, and the projective commuting square (`π ∘ RCB_add = (+) ∘ (π × π)`). Exercise fail-closed `struct`/`enum` products and coproducts, the split low-$S$ quotient section (`q ∘ j = id_Q`, `j ∘ q = norm_s`), and substructural linear nonce rails forbidding `Δ` on `k`.
2. **Classical `tikz-cd` / Mac Lane Pre-PNG Gate (`skills/halmos/SKILL.md`):** Pass an algebraist review of every universal property's hypotheses, `(β)`/`(η)`/`(Eq)`/`(Univ)` law tags, exact repo types versus schematic shorthand, object versus element separation, and single-source SVG/MathML/reading-guide parity. Visually inspect Vellum and Midnight 2× screenshots at `960px` and `420px` widths (`0` cropped or ellipsized labels) before exporting PNGs.
3. **Permanent Warden Guards (`libs/warden/`, `WD-CAG-001`..`WD-CAG-004`, `WD-RCPT-001`, `WD-ABI-001`):** Verify `./bin/selune warden gate` and `./bin/selune hygiene` report zero missing or truncated gates across `CAG-01`..`CAG-36`, zero raw-`FixedArray` / unchecked `.unsafe_get`/`.unsafe_set` public crypto APIs, zero broken receipt JSONs, and 100% 6-surface Silverfire ABI parity, alongside `libs/formal_bridge/` proof receipts.

---

## 5. Authoritative Repository Pointers

- **Algebraic Cryptographic Skeleton:** `docs/ALGEBRAIC-CRYPTO-SKELETON.md`
- **Classical `tikz-cd` / Mac Lane Exposition Standard:** `skills/halmos/SKILL.md` and `skills/halmos/references/diagram-exposition-patterns.md`
- **Full Normative Checklist:** `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`
- **Machine-Readable Gates + 72 Adversarial Attack Prompts:** `docs/crypto-assurance/crypto-hard-gate-checklist.json`
- **Verified Primary-Source Archive (12 Dossiers):** `docs/crypto-assurance/sources/MANIFEST.sha256`
- **Implementation-Verification Blueprint (`libs/formal_bridge/` + `mars1`):** `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`
- **Formal Tools Primary-Source Archive (37 Dossiers):** `docs/formal-methods/sources/MANIFEST.sha256`
- **Selûne ECDSA Obligations & Profile Matrix:** `openspec/changes/selune-ecdsa/obligations.mars` and `openspec/changes/selune-ecdsa/profile-matrix.md`
