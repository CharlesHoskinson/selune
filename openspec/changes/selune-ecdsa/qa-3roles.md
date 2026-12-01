# Selûne ECDSA Gate G0–G2 Three-Role Specialist Interrogation & Resolution Transcript

> Preserved verbatim from blinded pre-implementation Gate G0–G2 specialist interrogation conducted on `2026-11-30` BEFORE drafting production MoonBit ECDSA code:
> - **Formal Methods Engineer & Algebraist Seat (Seat A):** Independent Formal-Methods Specialist
> - **Cryptographer & Algebraist Seat (Seat B):** Independent Cryptographic Specialist
> - **Resolution & Implementation Lead:** Selûne Coordinator (decisions locked below prior to Gate G1–G3 coding)

---

## Part 1 — Formal Methods Engineer Questions (Seat A: `FM-Q1` to `FM-Q5`)

### FM-Q1 — Which shipped symbols carry the arithmetic proof?
- **Question:** Which exact shipped symbols bridge `adc_u64`, `sbb_u64` and `mac_u64` to the `U256` multiplication and reduction callers? What contract makes each proof tractable under `--machine-int`?
- **Why it matters:** An unbounded theorem can miss machine wraparound. A sibling with the right arithmetic does not constrain a production caller that invokes a different function.
- **Resolution locked before G3:** `libs/crypto_proof_kernels/` carries in-place `--machine-int` contracts directly imported by production packages (`der_uint256_bounds_ok`, `rfc6979_retry_allowed`, `rfc6979_retry_exhausted`), while `proofs/crypto/` carries 31/31 dual-prelude shift-and-mask limb and guard kernels (zero `/` or `%` on secret paths) bridged by generated-mirror parity and differential refinement to shipped production code (`fe9_secp_reduce_d17`, `fe9_p256_reduce_d17`): 32-bit half-word carry/borrow/MAC recombination (`ecdsa_shift_adc_u32_in_u64`, `ecdsa_shift_sbb_u32_in_u64`, `ecdsa_shift_mac_u32_in_u64`), secp256k1 33-bit fold carry bound (`ecdsa_secp256k1_fold_carry_bound`), low-S selection (`ecdsa_low_s_select_bound`, `low_s_canonical_involution_bound`), strict DER cursor length guard (`der_uint256_bounds_ok`, `ecdsa_der_length_cursor_guard`), `ct_lookup` index bound (`ecdsa_ct_lookup_window_bound`), and `retry_idx` ceiling fence (`rfc6979_retry_allowed`, `ecdsa_retry_idx_fence_guard`). Every contract is independently derived and verified under BOTH `default` and `--machine-int` preludes via `./bin/selune prove` (`toolchain.lock`-pinned `--why3-config`) and `mars1 derive-proof-policy` + `prove-receipt`.

### FM-Q2 — Which evidence owns each claim?
- **Question:** Can each ECDSA clause identify one assurance method that can close each atomic claim, with its hypotheses and a control that fails for the intended reason?
- **Why it matters:** The same requirement can receive several green receipts without evidence for its actual postcondition. A timing pass, bounded custody witness or arithmetic lemma can also be misreported as an unforgeability proof.
- **Resolution locked before G3:** `openspec/changes/selune-ecdsa/obligations.mars` enforces strictly ONE primary evidence lane per atomic row (`NonUpgradableEvidence`, `ct-receipt`, `model-check` Quint + mutant, `moon-prove` dual prelude, `lean4` `Std` kernel-verified proofs with zero external axioms, or `oracle-replay` 4-target corpus), splitting canonical arithmetic, native timing leakage, native zeroization (honestly marked `unsupported` until C-scoped wipe exists), and durable custody into separate rows.

### FM-Q3 — What gets a durable nonce reservation across retries and crashes?
- **Question:** What constitutes one signing attempt across aliases, retries and restart? Can Quint distinguish durable reservation identity from the fact that RFC 6979 deterministically repeats an input's nonce sequence?
- **Why it matters:** A retry can dispatch unresolved work again if the model treats a new handle or restart as a new key. A model that treats all digest bytes as distinct scalar inputs can also claim numeric nonce uniqueness beyond what the derivation supplies.
- **Resolution locked before G3:** Reservation key is `(curve_id, profile_id, physical_key_id, key_epoch, digest_mod_n, retry_idx)`. Two handle aliases map to one `physical_key_id`. `retry_idx` counts accepted RFC 6979 candidates that produced `r = 0` or `s = 0` (distinct from internal out-of-range DRBG rejection loops). A crash between `sign_core` and `record` leaves the reservation `Unresolved` (NEVER auto-cleared on restart; requires explicit reconciliation or fresh epoch). `models/quint/ecdsa_custody.qnt` models 1 physical key, 2 handle aliases, 2 curves, 2 digests, 2 epochs, 2 retry slots, ordinary + prehashed admission, and all 3 crash boundaries, paired with 8+ failing mutants (`M1`–`M8` + cross-curve & digest-TOCTOU).

### FM-Q4 — Where do the Lean theorems end?
- **Question:** What exact hypotheses and conclusions do L1–L3 carry, and which implementation or cryptographic claims require their own evidence?
- **Why it matters:** L1 can become vacuous if its hypotheses imply verification. L2 can confuse validity of the signature equation with admission under a strict low-S profile. L3 can prove a formula family over a domain that the shipped coordinates never inhabit.
- **Resolution locked before G3:** In `spec/Selune/Ecdsa/`:
  - **L1:** Group-level signing correctness over any prime-order field/group (`Fact (Nat.Prime n)`): given `d, k, r, s ≠ 0` with `s = k⁻¹(z + r·d)` and `R = k·G`, then `(z·s⁻¹)·G + (r·s⁻¹)·(d·G) = k·G` (with inhabited concrete witness on `n = 67` and premise-drop control when `s = 0`).
  - **L2:** Algebraic malleability equivalence of the verification equation under `s ↦ -s (mod n)` (`(r, s)` satisfies the group equation iff `(r, -s)` does), kept strictly separate from the `StrictLowS` admission predicate `1 ≤ s ≤ n/2` (proved mutually exclusive for odd `n`!).
  - **L3:** Complete homogeneous projective addition equivalence (`Y²Z = X³ + aXZ² + bZ³`, identity `(0:1:0)`) for Renes–Costello–Batina Alg 7 (`a = 0` full add), Alg 9 (`a = 0` doubling), Alg 4 (`a = -3` full add), and Alg 6 (`a = -3` doubling) on ALL valid projective representatives (including `P = Q`, `P = -Q`, `𝒪`), plus explicit finite-`Q` (`Z₂ = 1`) domain statement for mixed addition Alg 8 / Alg 5. Byte parsing, timing, and hardness stay out of Lean.

### FM-Q5 — What invalidates the portable verification corpus?
- **Question:** Which input bytes, profile rules and oracle versions define the frozen corpus, and which changes force its regeneration and the four-target rerun?
- **Why it matters:** Four targets can agree on stale expectations. A lenient provider can also overwrite a deliberate Selûne encoding rejection or blur a parse error into a failed verification.
- **Resolution locked before G3:** `examples/oracles/ecdsa/frozen-corpus.json` pins OpenSSL 3.6.5, `libgcrypt 1.12.4`, and Nettle/Hogweed 4.0 versions alongside all 16 deterministic vectors and high-S divergence counts; `openspec/changes/selune-ecdsa/curve-params.json` pins SHA-256 digests of all 5 Wycheproof v1 files (`1,938` tests). All 4 targets (`native`, `wasm`, `wasm-gc`, `js`) replay the exact frozen corpus + Wycheproof adjudication rule and compare canonical result digests byte-for-byte.

---

## Part 2 — Cryptographer Questions (Seat B: `CRYPTO-Q1` to `CRYPTO-Q5`)

### CRYPTO-Q1 — Is the profile × operation × policy matrix total, and does every cell cite a sentence?
- **Question:** For each profile (`Secp256k1Cip49`, `Secp256k1StrictDer`, `P256StrictDer`, `P256FipsStrict`, RFC 6979 raw teaching), what exactly happens on sign and on verify for: high-S, `r=0`/`s=0`, digest ≥ n, and malformed encodings? In particular: (a) does a profile named `Fips` ever reject a FIPS-valid high-S signature; (b) what is the FIPS 186-5 §6.4.1 basis for `FipsFailClosed`; (c) does CIP-49 separate malformed inputs (builtin error) from invalid/high-S signatures (`False`)?
- **Why it matters:** Consensus split in Cardano Plutus or FIPS ACVP sigVer failure; BIP-146 low-S is relay policy, not Bitcoin consensus.
- **Resolution locked before G3:** Published total `openspec/changes/selune-ecdsa/profile-matrix.md` separating `Secp256k1Cip49` (typed `Cip49VerifyOutcome`: `Valid` vs `InvalidSignature(reason)` -> Plutus `False`, vs `MalformedInputError(code)` -> Plutus builtin error), `Secp256k1BitcoinDer` (explicitly labeled BIP-146 relay low-S), `Secp256k1Der` (allow high-S), `Secp256k1P1363` (allow high-S), `P256Der`/`P256P1363` (allow high-S), `P256FipsCustody` (verify accepts high-S for ACVP; `FipsFailClosed` on `r=0`/`s=0` explicitly documents permanent unsignability of that deterministic digest under that key), and `Rfc6979RawTeaching`.

### CRYPTO-Q2 — Which values are secret, and can MoonBit native wipe them at all?
- **Question:** `U256` is `pub(all)` with `Debug`, `to_hex_be` and non-CT `Eq`; `Bytes` and `Sha256Hasher` are heap values with no wipe API. Where do `d`, `k`, `k⁻¹`, HMAC `K`/`V` live, what wipes them, and which symbols enter the CT receipt?
- **Why it matters:** Nonce bit leakage feeds hidden-number-problem key recovery; `Choice::to_bool` silently declassifies; claiming zeroization without a verified wipe violates honest evidence.
- **Resolution locked before G3:**
  1. Introduce opaque `SecretScalarSecp256k1` and `SecretScalarP256` (`priv` limbs, NO `Debug`, NO `Eq`, NO `to_hex_be`!).
  2. Dogfooding discovery recorded honestly: MoonBit native `Bytes`/GC values have no compiler-guaranteed stack/heap wipe primitive yet; therefore **memory zeroization of pure-MoonBit native buffers is explicitly labeled `unsupported` in `obligations.mars`** (and flagged as a concrete `v0.3.0` core follow-up for scoped C `explicit_bzero` buffers in `crypto_ffi`!), NEVER falsely marked `passed`!
  3. Native CT receipt (`crypto_core::ConstantTimeEvidenceReceipt`) covers shipped `ct_lookup_u256`, Fermat inversion, `normalize_s`, `k < n` compare, and `U512` reductions on `muninn` (`aarch64`, noting DIT/compiler limitations honestly in `tool_limitations`) paired with a deliberately leaky branch-based positive control that MUST trigger `|t| > 4.5`!

### CRYPTO-Q3 — What does the nonce reservation key actually protect, and is it missing the curve?
- **Question:** With RFC 6979, `k` is a function of `(d, z mod n)`. What does `(key_id, key_epoch, digest, retry_idx)` exclude, does it bind curve and profile, and what prevents cross-curve key reuse or prehashed confusion?
- **Why it matters:** Reusing one scalar `d` across `secp256k1` and `P-256` feeds identical HMAC inputs whenever `h1 < min(n₁, n₂)`, leaking `k` across two moduli (`n₁`, `n₂`) and enabling lattice key recovery! Prehashed verify with attacker-chosen `z` is trivially forgeable without the key.
- **Resolution locked before G3:** Every key handle is bound to ONE curve (`CryptoSuite::Secp256k1` or `CryptoSuite::P256`); reservation key binds `(curve_id, profile_id, physical_key_id, key_epoch, digest_mod_n, retry_idx)`. Quint adds invariants `invKeyBoundToSingleCurve` and `invSingleDigestPerNonce` with cross-curve and digest-TOCTOU mutants. The interactive demo lab (`site/ecdsa-lab/`) includes a live prehashed-forgery warning for CIP-49 script authors!

### CRYPTO-Q4 — What does `self_verify` verify against, and which faults pass through it?
- **Question:** Is `Q` the stored authenticated public key bound at key creation, or recomputed from `d`? Is the digest an independent copy? Which faults pass through `self_verify`?
- **Why it matters:** Recomputing `Q` from a faulted `d'` lets a faulty signature verify and leak bit `i` of `d`. Wrong-but-valid nonce faults, verdict oracles, and double faults are NOT stopped by `self_verify`.
- **Resolution locked before G3:** `self_verify` ALWAYS verifies against the **stored authenticated `PublicKey` `Q` bound at key import/creation** and an **independent copy of `digest`** (never recomputing `Q` from `d`!). Our fault-injection test suite exercises all 4 requested mutants (flip limb of `[k]G` -> withheld; flip bit of `d` with stored `Q` -> withheld; flip bit of `d` with buggy recomputed `Q` -> released, demonstrating the bug; forced constant `k` -> released, demonstrating the honest scope of Assumption A5, which explicitly names wrong-but-valid nonces, verdict oracles, and dual faults!).

### CRYPTO-Q5 — How are lenient oracles and Wycheproof results adjudicated per profile?
- **Question:** At commit `c0cfeee0` all 5 Wycheproof files have 0 `acceptable` tests (`valid`/`invalid` only). What deterministic rule maps each Wycheproof file and lenient C oracle to each Selûne profile?
- **Why it matters:** Treating lenient oracle acceptance as truth imports high-S and BER malleability bugs.
- **Resolution locked before G3:** Pure-MoonBit deterministic adjudication rule in `libs/crypto_ecdsa` tests all 5 Wycheproof files (`1,938` tests, pinned counts verified against `curve-params.json`), flips high-S valid P1363 vectors to `InvalidSignature(HighSRejected)` under `Secp256k1Cip49`, and includes a positive control where a deliberately lenient decoder fails the corpus.

---

## Part 3 — Algebraist Questions (Seat A `ALG-Q1..Q5` & Seat B `ALG-F1..F5`)

### ALG-Q1 & ALG-F5 — Domain Parameter Certification & Exact Toy Curve Adversarial Vectors
- **Resolution locked before G3:** Pin all derived constants (`b3 = 21` for `secp256k1`/`toy_f79_b7`, `3b mod p` for `P-256`, `2^256 mod p`, `2^256 mod n`, Montgomery `R^2 mod p`, `R^2 mod n`, `n0_inv`, `qlen = 7`, `rlen = 1` for toy curve) in `curve-params.json`. Label `4489` explicitly as `67 × 67` ordered group-point pairs including `𝒪` (and `67 × 66 = 4422` for finite-operand mixed add). Pin `toy-vectors.json` including BOTH Seat A's and Seat B's exact computed vectors on `E(F_79): y² = x³ + 7`, `n = 67`, `G = (1, 18)`:
  - `[17]G = (75, 41)` (`x_R = 75 ≥ 67`, `r = 8`), `[19]G = (68, y)` (`r = 1 = G_x`),
  - `Q = G, (z, r, s) = (0, 8, 32)` -> verifies with `u_1 = 0, x_R = 75`,
  - `Q = -G, (z, r, s) = (8, 8, 32)` -> rejected (`R = 𝒪`),
  - `Q = [23]G = (35, 71)`: nonce reuse `k = 10, r = 26, (z₁=7, s₁=27), (z₂=41, s₂=17)` -> exact recovery `k = 10, d = 23` + low-S trap `z = 6, s = 47 → 20` requiring `±s`,
  - Reachable `s = 0` (`d = 23, k = 10, z = 5` -> `r = 26, s = 0`); `r = 0` documented unreachable on `E(F_79)` (covered via deterministic HMAC seam test!).

### ALG-Q2 & ALG-F1 — Complete Homogeneous Projective Formulas & Digit-0 Strategy
- **Resolution locked before G3:** Ship homogeneous projective coordinates `Y²Z = X³ + aXZ² + bZ³` with identity `(0 : 1 : 0)` and affine recovery `(X · Z⁻¹, Y · Z⁻¹)` strictly gated by `Z ≠ 0` (rejecting `(0, 0, 0)` and never allowing `inv0(0) = 0` to masquerade as `(0, 0)`!). Fixed-window CT scalar multiplication uses a projective precomputed table `[0·G, 1·G, ..., 15·G]` (with `0·G = (0:1:0)`) and **full complete RCB addition** (Alg 7 for `a=0`, Alg 4 for `a=-3`) so window digit `0` executes identical constant-work arithmetic. Mixed addition (Alg 8 / Alg 5) accepts ONLY a validated finite `AffinePoint` (`Q ≠ 𝒪`). Verify converts `R` to canonical affine (`Z ≠ 0` checked first), then reduces `x_R mod n` via explicit named conversion `Fp → Fn` (`x_R < n ? x_R : x_R - n`) and compares with `r`.

### ALG-Q3 & ALG-F2 — Total `U512` Reduction Bounds & P-256 Montgomery Isolation
- **Resolution locked before G3:** Every reducer (`reduce_u512_mod_p_secp256k1`, `reduce_u512_mod_n_secp256k1`, `reduce_u512_mod_p_p256`, `reduce_u512_mod_n_p256`) is **total on all `U512` up to `2^512 - 1`**:
  - `secp256k1 Fp`: 3-fold reduction (`c = 0x1000003D1`, 33-bit; fold 2 carry `<= 1`; fold 3 `< 2^256`) + 1 CT conditional subtraction of `p`.
  - `secp256k1 Fn`: 3-fold reduction (`n_c = 0x14551231950B75FC4402DA1732FC9BEBF`, 129-bit) + 2 CT conditional subtractions of `n`.
  - `P-256 Fp` & `Fn`: CIOS Montgomery representation encapsulated inside private `FpP256`/`FnP256` types (`-p⁻¹ mod 2⁶⁴ = 1` for `FpP256`), converting to/from canonical normal form ONLY at explicit constructors and serialization boundaries, plus total `reduce_u512` via Montgomery multiplication by `R³ mod m` / `R² mod m`! Tested on `0`, `m - 1`, `m`, `m + 1`, `(m - 1)²`, `m² - 1`, and `2⁵¹² - 1`, with fold-drop negative controls!

### ALG-Q4 — Exact Fixed-Chain Fermat Inversion Bound to Pinned Exponents
- **Resolution locked before G3:** Every fixed-sequence addition chain for `p - 2` and `n - 2` (`secp256k1` and `P-256`) is driven by an explicit schedule that is also replayed through an unbounded exponent interpreter in tests to verify exact equality with the pinned `p_minus_2_hex` / `n_minus_2_hex` constants. Zero inversion returns `0` in constant time, and `NonZeroScalar::from_fn` / `ProjectivePoint::to_affine` reject zero strictly before any inverse is consumed.

### ALG-Q5, ALG-F3 & ALG-F4 — Key Decompression, `bits2int`, and Corner Verification Cases
- **Resolution locked before G3:**
  - SEC 1 decoding rejects `x ≥ p` (never reduces), recomputes `y² == α` after `α^((p+1)/4)` (killing twist points & non-residues), rejects `0x00` infinity and hybrid `0x06`/`0x07` prefixes, and checks parity via CT conditional negation.
  - Exhaustive toy decompression tests all `(prefix ∈ {0x02, 0x03}, x ∈ 0..78)`: exactly 33 `x` values valid (66 points), remaining 46 rejected (incl. non-residues `x = 0, 2, 3, 4, 5`).
  - `bits2int` / `bits2octets` tested on `0`, `n - 1`, `n`, `n + 1`, `2²⁵⁶ - 1`; RFC 6979 candidate-rejection loop exercised exhaustively on the toy curve (where 62/128 7-bit candidates reject) plus injected HMAC seam for `r = 0`!
