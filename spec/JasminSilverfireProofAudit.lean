import Lean

/-!
  Standalone Lean 4.35.0 Kernel Proofs & Axiom Audit for Silverfire Jasmin v2026.09.0
  (`spec/JasminSilverfireProofAudit.lean`, `openspec/changes/selune-jasmin-silverfire/`).

  Imports ONLY `Lean` core (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ZERO custom axioms,
  ZERO `native_decide`). Every theorem depends ONLY on Lean's standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`).

  Scope & Honesty Boundary (`JASMIN-SF-023`, `JASMIN-SF-024`, `JASMIN-SF-025`):
  - These theorems establish the **mathematical/model-level** algebraic, modular,
    step-count, ABI-layout, and fixed-window invariants underlying the Silverfire
    Jasmin x86-64 ADX/BMI2 and ARMv8-A hybrid C11 implementations.
  - They do **NOT** promote C11 or Jasmin assembly implementation rows above the `L2`
    ceiling (no end-to-end compiler refinement theorem binds machine code here), and
    they do **NOT** discharge permanently open non-upgradable boundaries (`JASMIN-SF-023`
    hardware DOIT/DIT `A4` and `JASMIN-SF-024` unlinked Coq CT preservation).

  Covers 6 MARS 1.0 model obligations with existential positive witnesses and
  premise-drop negative controls:
  1. `p_256 ≡ -1 (mod 2^64)` -> `n0' = 1` and parametric 64-bit Montgomery low-word cancellation
  2. `n_256` (`n0' = 0xccd1c8aaee00bc4f`) and `n_k1` (`n0' = 0x4b0dff665588b13f`)
     scalar Montgomery REDC step congruence
  3. `secp256k1` pseudo-Mersenne folding `2^256 ≡ 2^32 + 977 (mod p_k1)`
  4. Bernstein-Yang SafeGCD proven 256-bit step-count bounds (`10 * 59 ≥ 590`,
     `12 * 62 ≥ 741`, `20 * 30 ≥ 590`)
  5. Coarse native ABI struct layout arithmetic (`sfj_verify_v1` `168 / 40 / 104`,
     `sfj_attempt_v1` `40 / 8`)
  6. SF-01 RFC 6979 fixed-window nonce schedule `retry_idx + 5` (`5 ≤ w ≤ 21` for `retry_idx ≤ 16`)
-/

namespace JasminSilverfireProofAudit

set_option exponentiation.threshold 512

/-! ==========================================================================
    Section 0: Exact Pinned Cryptographic & ABI Constants
    ========================================================================== -/

/-- 64-bit machine word modulus `2^64`. -/
def W64 : Nat := 0x10000000000000000

/-- 256-bit radix `R = 2^256`. -/
def R256 : Nat := 0x10000000000000000000000000000000000000000000000000000000000000000

/-- Pinned NIST P-256 (`secp256r1`) base prime `p_256 = 2^256 - 2^224 + 2^192 + 2^96 - 1`. -/
def p_256 : Nat := 0xFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF

/-- Pinned P-256 base-field Montgomery constant `-p_256^{-1} mod 2^64 = 1`. -/
def p_256_n0_inv : Nat := 1

/-- Pinned NIST P-256 subgroup order `n_256`. -/
def n_256 : Nat :=
  0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551

/-- Low 64-bit limb `n_256[0] = n_256 mod 2^64`. -/
def n_256_l0 : Nat := 0xF3B9CAC2FC632551

/-- Pinned P-256 scalar Montgomery constant `-n_256^{-1} mod 2^64`. -/
def n_256_n0_inv : Nat := 0xCCD1C8AAEE00BC4F

/-- Pinned `secp256k1` base prime `p_k1 = 2^256 - 2^32 - 977`. -/
def p_k1 : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F

/-- Pinned `secp256k1` folding constant `2^256 mod p_k1 = 2^32 + 977 = 0x1000003d1`. -/
def k1_p_c : Nat := 0x1000003D1

/-- Exact closed-form algebraic identities binding hex constants to power-of-two definitions. -/
theorem pinned_constants_closed_form :
    W64 = 2 ^ 64 ∧
    R256 = 2 ^ 256 ∧
    p_256 = 2 ^ 256 - 2 ^ 224 + 2 ^ 192 + 2 ^ 96 - 1 ∧
    p_k1 = 2 ^ 256 - 2 ^ 32 - 977 ∧
    k1_p_c = 2 ^ 32 + 977 := by
  decide

/-- Pinned `secp256k1` subgroup order `n_k1`. -/
def n_k1 : Nat :=
  0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141

/-- Low 64-bit limb `n_k1[0] = n_k1 mod 2^64`. -/
def n_k1_l0 : Nat := 0xBFD25E8CD0364141

/-- Pinned `secp256k1` scalar Montgomery constant `-n_k1^{-1} mod 2^64`. -/
def n_k1_n0_inv : Nat := 0x4B0DFF665588B13F

/-- Proven worst-case 256-bit SafeGCD (`delta = 1/2`) step floor (`590`, Wuille `safegcd-bounds`
    for `0 ≤ g < M < 2^256`, matching `libs/crypto_jasmin` `10 × 59` and `safegcd30.mbt` `20 × 30`). -/
def safegcd_half_delta_bound_256 : Nat := 590

/-- Bernstein-Yang 2019 Theorem 11.2 standard (`delta = 1`) proven 256-bit SafeGCD step floor (`741`). -/
def safegcd_standard_bound_256 : Nat := (49 * 256 + 57) / 17

/-- Single 64-bit Montgomery REDC quotient-cancellation low residue `(t + q * m) mod 2^64`. -/
def montLowCancel (m n0inv t : Nat) : Nat :=
  (t + ((t * n0inv) % W64) * m) % W64

/-- Single 64-bit Montgomery REDC division step `(t + ((t * n0inv) mod 2^64) * m) / 2^64`. -/
def montRedcStep64 (m n0inv t : Nat) : Nat :=
  (t + ((t * n0inv) % W64) * m) / W64

/-- `secp256k1` single-step 256-bit folding map `lo + hi * c`. -/
def k1Fold256 (lo hi c : Nat) : Nat := lo + hi * c

/-- Total SafeGCD divsteps across `batches` iterations of `batch_width` steps each. -/
def safegcdTotalSteps (batch_width batches : Nat) : Nat := batch_width * batches

/-- Byte offset of `public_xy_be` in `struct sfj_verify_v1` (`abi + suite + digest_or_challenge`). -/
def sfjVerifyPubOffset (wAbi wSuite wDigest : Nat) : Nat := wAbi + wSuite + wDigest

/-- Byte offset of `sig_rs_be` in `struct sfj_verify_v1`. -/
def sfjVerifySigOffset (wAbi wSuite wDigest wPub : Nat) : Nat :=
  wAbi + wSuite + wDigest + wPub

/-- Total byte size of `struct sfj_verify_v1`. -/
def sfjVerifyTotalSize (wAbi wSuite wDigest wPub wSig : Nat) : Nat :=
  wAbi + wSuite + wDigest + wPub + wSig

/-- Total byte size of `struct sfj_attempt_v1`. -/
def sfjAttemptTotalSize (wAbi wSuite wDigest : Nat) : Nat := wAbi + wSuite + wDigest

/-- SF-01 fixed-window RFC 6979 HMAC-DRBG step count `retry_idx + 1 + extra_rounds`. -/
def sf01FixedWindow (retry_idx extra_rounds : Nat) : Nat := retry_idx + 1 + extra_rounds

/-! ==========================================================================
    Section 1: `p_256 ≡ -1 (mod 2^64)` -> `n0' = 1` & Montgomery Low-Word Cancellation
    ========================================================================== -/

/-- Exact arithmetic check: `p_256 ≡ -1 (mod 2^64)`. -/
theorem p256_mod_w64_eq_neg_one : (p_256 + 1) % W64 = 0 := by
  decide

/-- Exact arithmetic check: `n0' = 1` satisfies `(1 * p_256 + 1) % 2^64 = 0`. -/
theorem p256_n0_inv_eq_one : (p_256_n0_inv * p_256 + 1) % W64 = 0 := by
  decide

/-- Parametric 64-bit Montgomery low-word cancellation: whenever `(n0inv * m + 1) % 2^64 = 0`,
    adding `q * m` with `q = (t * n0inv) % 2^64` zeroes the low 64 bits for every `t`. -/
theorem mars_mont_low_cancel (m n0inv t : Nat)
    (hInv : (n0inv * m + 1) % W64 = 0) :
    montLowCancel m n0inv t = 0 := by
  unfold montLowCancel
  have h1 : (t + ((t * n0inv) % W64) * m) % W64 = (t + (t * n0inv) * m) % W64 := by
    rw [Nat.add_mod, Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod, ← Nat.add_mod]
  have h2 : t + (t * n0inv) * m = t * (n0inv * m + 1) := by
    rw [Nat.mul_add, Nat.mul_one, Nat.add_comm, Nat.mul_assoc]
  rw [h1, h2, Nat.mul_mod, hInv, Nat.mul_zero, Nat.zero_mod]

/-- Positive non-vacuity witness for `mars_mont_low_cancel` on real `p_256` with `n0' = 1`. -/
theorem mars_mont_p256_witness :
    ∃ (m n0inv _t : Nat), (n0inv * m + 1) % W64 = 0 :=
  ⟨p_256, p_256_n0_inv, 0xDEADBEEF12345678, p256_n0_inv_eq_one⟩

/-- Premise-drop negative control (`n0inv_valid`): mutating `n0'` from `1` to `2` on `p_256`
    violates `(n0inv * m + 1) % 2^64 = 0` AND breaks low-word cancellation at `t = 1`. -/
theorem mars_mont_p256_drop_n0inv_valid :
    ∃ (m n0inv t : Nat),
      ¬ ((n0inv * m + 1) % W64 = 0) ∧
      ¬ (montLowCancel m n0inv t = 0) := by
  refine ⟨p_256, 2, 1, ?_, ?_⟩
  · decide
  · unfold montLowCancel; decide

/-! ==========================================================================
    Section 2: `n_256` (`0xccd1c8aaee00bc4f`) & `n_k1` Montgomery REDC Congruence
    ========================================================================== -/

/-- Exact low-limb identity `n_256 % 2^64 = n_256_l0`. -/
theorem n256_limb0_eq : n_256 % W64 = n_256_l0 := by
  decide

/-- Exact Montgomery inverse identity `0xccd1c8aaee00bc4f * n_256[0] ≡ -1 (mod 2^64)`. -/
theorem n256_n0_inv_valid : (n_256_n0_inv * n_256_l0 + 1) % W64 = 0 := by
  decide

/-- Exact full-modulus Montgomery inverse identity for `n_256`. -/
theorem n256_n0_inv_full_valid : (n_256_n0_inv * (n_256 % W64) + 1) % W64 = 0 := by
  decide

/-- Exact low-limb & Montgomery inverse identities for `secp256k1` scalar order `n_k1`. -/
theorem nk1_n0_inv_valid :
    n_k1 % W64 = n_k1_l0 ∧ (n_k1_n0_inv * n_k1_l0 + 1) % W64 = 0 := by
  decide

/-- Exact Montgomery REDC quotient-divisibility & congruence witness:
    whenever `(n0inv * (m % 2^64) + 1) % 2^64 = 0`, there exists `u` (`= montRedcStep64 m n0inv t`)
    such that `2^64 * u = t + ((t * n0inv) % 2^64) * m` (hence `u * 2^64 ≡ t (mod m)`). -/
theorem mars_mont_redc_step64_exact (m n0inv t : Nat)
    (hInv : (n0inv * (m % W64) + 1) % W64 = 0) :
    ∃ u : Nat, W64 * u = t + ((t * n0inv) % W64) * m := by
  have hInvFull : (n0inv * m + 1) % W64 = 0 := by
    have hEq : (n0inv * m + 1) % W64 = (n0inv * (m % W64) + 1) % W64 := by
      simp only [Nat.add_mod, Nat.mul_mod, Nat.mod_mod]
    rw [hEq]
    exact hInv
  have hCancel : (t + ((t * n0inv) % W64) * m) % W64 = 0 :=
    mars_mont_low_cancel m n0inv t hInvFull
  refine ⟨montRedcStep64 m n0inv t, ?_⟩
  unfold montRedcStep64
  have hdm := Nat.div_add_mod (t + ((t * n0inv) % W64) * m) W64
  rw [hCancel, Nat.add_zero] at hdm
  exact hdm

/-- Parametric single-step 64-bit Montgomery REDC modular congruence corollary. -/
theorem mars_mont_redc_step64_congruent (m n0inv t : Nat)
    (hInv : (n0inv * (m % W64) + 1) % W64 = 0) :
    (montRedcStep64 m n0inv t * W64) % m = t % m := by
  rcases mars_mont_redc_step64_exact m n0inv t hInv with ⟨u, hu⟩
  have hDiv : montRedcStep64 m n0inv t = u := by
    unfold montRedcStep64
    rw [← hu]
    exact Nat.mul_div_right u (by decide : 0 < W64)
  rw [hDiv, Nat.mul_comm u W64, hu, Nat.add_mul_mod_self_right]

/-- Positive non-vacuity witness for `mars_mont_redc_step64_exact` on real `n_256`
    with `n0' = 0xccd1c8aaee00bc4f`. -/
theorem mars_mont_n256_witness :
    ∃ (m n0inv _t : Nat), (n0inv * (m % W64) + 1) % W64 = 0 :=
  ⟨n_256, n_256_n0_inv, 0x123456789ABCDEF1, n256_n0_inv_full_valid⟩

/-- Premise-drop negative control (`n0inv_mod_w64`): corrupting the LSB of `n_256_n0_inv`
    (`0xccd1c8aaee00bc4e`) breaks both the inverse identity and exact `2^64` divisibility. -/
theorem mars_mont_n256_drop_n0inv_mod_w64 :
    ∃ (m n0inv t : Nat),
      ¬ ((n0inv * (m % W64) + 1) % W64 = 0) ∧
      ¬ (∃ u : Nat, W64 * u = t + ((t * n0inv) % W64) * m) := by
  refine ⟨n_256, 0xCCD1C8AAEE00BC4E, 1, by decide, ?_⟩
  intro ⟨u, hu⟩
  have hmod := congrArg (· % W64) hu
  rw [Nat.mul_mod_right] at hmod
  exact (by decide : 0 ≠ (1 + (1 * 0xCCD1C8AAEE00BC4E % W64) * n_256) % W64) hmod

/-! ==========================================================================
    Section 3: `secp256k1` Pseudo-Mersenne Folding `2^256 ≡ 2^32 + 977 (mod p_k1)`
    ========================================================================== -/

/-- Exact prime identity `p_k1 + (2^32 + 977) = 2^256`. -/
theorem secp256k1_p_plus_c : p_k1 + k1_p_c = R256 := by
  decide

/-- Exact modular identity `2^256 mod p_k1 = 2^32 + 977`. -/
theorem secp256k1_pow256_mod_p : R256 % p_k1 = k1_p_c := by
  decide

/-- Parametric `secp256k1` exact 512->256 folding identity: given `c = 2^32 + 977`,
    `lo + 2^256 * hi = (lo + hi * c) + p_k1 * hi` for all `lo, hi : Nat`. -/
theorem mars_secp256k1_fold256 (lo hi c : Nat)
    (hFold : c = k1_p_c) :
    lo + R256 * hi = k1Fold256 lo hi c + p_k1 * hi := by
  subst hFold
  unfold k1Fold256
  rw [← secp256k1_p_plus_c, Nat.add_mul, Nat.add_comm (p_k1 * hi) (k1_p_c * hi),
      Nat.mul_comm k1_p_c hi, ← Nat.add_assoc]

/-- Modular folding corollary `(lo + 2^256 * hi) % p_k1 = (lo + hi * c) % p_k1`. -/
theorem secp256k1_fold256_mod_eq (lo hi c : Nat)
    (hFold : c = k1_p_c) :
    (lo + R256 * hi) % p_k1 = (k1Fold256 lo hi c) % p_k1 := by
  rw [mars_secp256k1_fold256 lo hi c hFold, Nat.add_mul_mod_self_left]

/-- Positive non-vacuity witness for `mars_secp256k1_fold256`. -/
theorem mars_secp256k1_fold256_witness :
    ∃ (_lo _hi c : Nat), c = k1_p_c :=
  ⟨7, 19, k1_p_c, rfl⟩

/-- Premise-drop negative control (`fold_const`): mutating `977 -> 976` (`c = 2^32 + 976`)
    refutes the `secp256k1` folding equation at `(lo, hi) = (0, 1)`. -/
theorem mars_secp256k1_fold256_drop_fold_const :
    ∃ (lo hi c : Nat),
      ¬ (c = k1_p_c) ∧
      ¬ (lo + R256 * hi = k1Fold256 lo hi c + p_k1 * hi) := by
  refine ⟨0, 1, 0x1000003D0, ?_, ?_⟩
  · decide
  · unfold k1Fold256; decide

/-! ==========================================================================
    Section 4: Bernstein-Yang SafeGCD Step-Count Completeness Bounds
    ========================================================================== -/

/-- Exact step-count bounds for all three shipped Silverfire SafeGCD engines:
    - Jasmin x86-64 (`10 * 59 = 590 ≥ 590`),
    - Guarded C11 vault SafeGCD62 (`12 * 62 = 744 ≥ 741`),
    - Portable MoonBit SafeGCD30 (`20 * 30 = 600 ≥ 590`). -/
theorem safegcd_shipped_step_counts :
    safegcd_half_delta_bound_256 = 590 ∧
    safegcd_standard_bound_256 = 741 ∧
    10 * 59 ≥ safegcd_half_delta_bound_256 ∧
    12 * 62 ≥ safegcd_standard_bound_256 ∧
    20 * 30 ≥ safegcd_half_delta_bound_256 := by
  decide

/-- Parametric SafeGCD half-delta (`delta = 1/2`) step-count completeness obligation:
    any schedule with `min_steps ≤ batch_width * batches` and `590 ≤ min_steps` executes
    at least `590` divsteps (discharging `10 * 59 = 590` and `20 * 30 = 600`). -/
theorem mars_safegcd59_bound (batch_width batches min_steps : Nat)
    (hSchedule : min_steps ≤ batch_width * batches)
    (hFloor : safegcd_half_delta_bound_256 ≤ min_steps) :
    safegcd_half_delta_bound_256 ≤ safegcdTotalSteps batch_width batches := by
  unfold safegcdTotalSteps
  exact Nat.le_trans hFloor hSchedule

/-- Positive witness for `mars_safegcd59_bound` using shipped x86-64 Jasmin `10 × 59 = 590`. -/
theorem mars_safegcd59_witness :
    ∃ (batch_width batches min_steps : Nat),
      min_steps ≤ batch_width * batches ∧
      safegcd_half_delta_bound_256 ≤ min_steps :=
  ⟨59, 10, 590, by decide, by decide⟩

/-- Premise-drop control (`schedule_covers_min`): `9 × 59 = 531 < 590` violates the bound. -/
theorem mars_safegcd59_drop_schedule :
    ∃ (batch_width batches min_steps : Nat),
      safegcd_half_delta_bound_256 ≤ min_steps ∧
      ¬ (min_steps ≤ batch_width * batches) ∧
      ¬ (safegcd_half_delta_bound_256 ≤ safegcdTotalSteps batch_width batches) := by
  refine ⟨59, 9, 590, by decide, by decide, ?_⟩
  unfold safegcdTotalSteps; decide

/-- Premise-drop control (`min_ge_590`): lowering the required floor to `531` lets `9 × 59`
    satisfy the schedule while violating the proven `590`-step bound. -/
theorem mars_safegcd59_drop_floor :
    ∃ (batch_width batches min_steps : Nat),
      min_steps ≤ batch_width * batches ∧
      ¬ (safegcd_half_delta_bound_256 ≤ min_steps) ∧
      ¬ (safegcd_half_delta_bound_256 ≤ safegcdTotalSteps batch_width batches) := by
  refine ⟨59, 9, 531, by decide, by decide, ?_⟩
  unfold safegcdTotalSteps; decide

/-- Parametric SafeGCD standard (`delta = 1`) 62-bit step-count completeness obligation:
    any schedule with `min_steps ≤ batch_width * batches` and `741 ≤ min_steps` executes
    at least `741` divsteps (discharging C11 vault SafeGCD62 `12 * 62 = 744 ≥ 741`). -/
theorem mars_safegcd62_bound (batch_width batches min_steps : Nat)
    (hSchedule : min_steps ≤ batch_width * batches)
    (hFloor : safegcd_standard_bound_256 ≤ min_steps) :
    safegcd_standard_bound_256 ≤ safegcdTotalSteps batch_width batches := by
  unfold safegcdTotalSteps
  exact Nat.le_trans hFloor hSchedule

/-- Positive witness for `mars_safegcd62_bound` using shipped C11 vault `12 × 62 = 744 ≥ 741`. -/
theorem mars_safegcd62_witness :
    ∃ (batch_width batches min_steps : Nat),
      min_steps ≤ batch_width * batches ∧
      safegcd_standard_bound_256 ≤ min_steps :=
  ⟨62, 12, 741, by decide, by decide⟩

/-- Premise-drop control (`schedule_covers_min`): `11 × 62 = 682 < 741` violates the bound. -/
theorem mars_safegcd62_drop_schedule :
    ∃ (batch_width batches min_steps : Nat),
      safegcd_standard_bound_256 ≤ min_steps ∧
      ¬ (min_steps ≤ batch_width * batches) ∧
      ¬ (safegcd_standard_bound_256 ≤ safegcdTotalSteps batch_width batches) := by
  refine ⟨62, 11, 741, by decide, by decide, ?_⟩
  unfold safegcdTotalSteps; decide

/-- Premise-drop control (`min_ge_741`): lowering the floor to `682` admits `11 × 62` while
    violating the proven `741`-step bound. -/
theorem mars_safegcd62_drop_floor :
    ∃ (batch_width batches min_steps : Nat),
      min_steps ≤ batch_width * batches ∧
      ¬ (safegcd_standard_bound_256 ≤ min_steps) ∧
      ¬ (safegcd_standard_bound_256 ≤ safegcdTotalSteps batch_width batches) := by
  refine ⟨62, 11, 682, by decide, by decide, ?_⟩
  unfold safegcdTotalSteps; decide

/-! ==========================================================================
    Section 5: `sfj_verify_v1` / `sfj_attempt_v1` Coarse Native ABI Layout (`168/40/104`)
    ========================================================================== -/

/-- Parametric ABI v1 struct offset & size arithmetic matching `sf_jasmin_abi.h:52-79`:
    `offsetof(sfj_verify_v1, public_xy_be) = 40`, `offsetof(sfj_verify_v1, sig_rs_be) = 104`,
    `sizeof(sfj_verify_v1) = 168`, `sizeof(sfj_attempt_v1) = 40`. -/
theorem mars_abi_v1_layout (wAbi wSuite wDigest wPub wSig : Nat)
    (hHeader : wAbi = 4 ∧ wSuite = 4 ∧ wDigest = 32)
    (hPayload : wPub = 64 ∧ wSig = 64) :
    sfjVerifyPubOffset wAbi wSuite wDigest = 40 ∧
    sfjVerifySigOffset wAbi wSuite wDigest wPub = 104 ∧
    sfjVerifyTotalSize wAbi wSuite wDigest wPub wSig = 168 ∧
    sfjAttemptTotalSize wAbi wSuite wDigest = 40 := by
  rcases hHeader with ⟨h1, h2, h3⟩
  rcases hPayload with ⟨h4, h5⟩
  subst h1; subst h2; subst h3; subst h4; subst h5
  decide

/-- Positive witness for `mars_abi_v1_layout` using exact C11 `sfj_verify_v1` field widths. -/
theorem mars_abi_v1_layout_witness :
    ∃ (wAbi wSuite wDigest wPub wSig : Nat),
      (wAbi = 4 ∧ wSuite = 4 ∧ wDigest = 32) ∧
      (wPub = 64 ∧ wSig = 64) :=
  ⟨4, 4, 32, 64, 64, ⟨rfl, rfl, rfl⟩, ⟨rfl, rfl⟩⟩

/-- Premise-drop control (`header_widths`): mutating digest width `32 -> 33` breaks `pubOffset = 40`. -/
theorem mars_abi_v1_layout_drop_header :
    ∃ (wAbi wSuite wDigest wPub wSig : Nat),
      (wPub = 64 ∧ wSig = 64) ∧
      ¬ (wAbi = 4 ∧ wSuite = 4 ∧ wDigest = 32) ∧
      ¬ (sfjVerifyPubOffset wAbi wSuite wDigest = 40 ∧
         sfjVerifySigOffset wAbi wSuite wDigest wPub = 104 ∧
         sfjVerifyTotalSize wAbi wSuite wDigest wPub wSig = 168 ∧
         sfjAttemptTotalSize wAbi wSuite wDigest = 40) := by
  refine ⟨4, 4, 33, 64, 64, ⟨rfl, rfl⟩, by decide, ?_⟩
  unfold sfjVerifyPubOffset sfjVerifySigOffset sfjVerifyTotalSize sfjAttemptTotalSize
  decide

/-- Premise-drop control (`payload_widths`): mutating `public_xy_be` width `64 -> 65` breaks `sigOffset = 104`. -/
theorem mars_abi_v1_layout_drop_payload :
    ∃ (wAbi wSuite wDigest wPub wSig : Nat),
      (wAbi = 4 ∧ wSuite = 4 ∧ wDigest = 32) ∧
      ¬ (wPub = 64 ∧ wSig = 64) ∧
      ¬ (sfjVerifyPubOffset wAbi wSuite wDigest = 40 ∧
         sfjVerifySigOffset wAbi wSuite wDigest wPub = 104 ∧
         sfjVerifyTotalSize wAbi wSuite wDigest wPub wSig = 168 ∧
         sfjAttemptTotalSize wAbi wSuite wDigest = 40) := by
  refine ⟨4, 4, 32, 65, 64, ⟨rfl, rfl, rfl⟩, by decide, ?_⟩
  unfold sfjVerifyPubOffset sfjVerifySigOffset sfjVerifyTotalSize sfjAttemptTotalSize
  decide

/-! ==========================================================================
    Section 6: SF-01 RFC 6979 Fixed-Window Nonce Schedule (`retry_idx + 5`)
    ========================================================================== -/

/-- Exact identity & injectivity of the shipped SF-01 fixed-window formula (`extra_rounds = 4`). -/
theorem sf01_fixed_window_exact (r1 r2 : Nat) :
    sf01FixedWindow r1 4 = r1 + 5 ∧
    (sf01FixedWindow r1 4 = sf01FixedWindow r2 4 → r1 = r2) := by
  unfold sf01FixedWindow
  refine ⟨Nat.add_assoc r1 1 4, ?_⟩
  intro h
  rw [Nat.add_assoc r1 1 4, Nat.add_assoc r2 1 4] at h
  exact Nat.add_right_cancel h

/-- Parametric SF-01 fixed-window invariant: for `retry_idx ≤ 16` (`MBCRYPTO_RFC6979_MAX_RETRIES`)
    and `4 ≤ extra_rounds` (`MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS`), the window satisfies
    `5 ≤ window`, `0 < window`, `retry_idx < window`, and `sf01FixedWindow retry_idx 4 ≤ 21`. -/
theorem mars_sf01_retry_window (retry_idx extra_rounds : Nat)
    (hRetry : retry_idx ≤ 16)
    (hExtra : 4 ≤ extra_rounds) :
    5 ≤ sf01FixedWindow retry_idx extra_rounds ∧
    0 < sf01FixedWindow retry_idx extra_rounds ∧
    retry_idx < sf01FixedWindow retry_idx extra_rounds ∧
    sf01FixedWindow retry_idx 4 ≤ 21 := by
  unfold sf01FixedWindow
  have h5 : 5 ≤ retry_idx + 1 + extra_rounds := by
    have h1 : 1 + 4 ≤ 1 + extra_rounds := Nat.add_le_add_left hExtra 1
    have h2 : 1 + extra_rounds ≤ retry_idx + (1 + extra_rounds) := Nat.le_add_left _ _
    rw [Nat.add_assoc]
    exact Nat.le_trans h1 h2
  have hpos : 0 < retry_idx + 1 + extra_rounds :=
    Nat.lt_of_lt_of_le (by decide : 0 < 5) h5
  have hgt : retry_idx < retry_idx + 1 + extra_rounds :=
    Nat.lt_of_lt_of_le (Nat.lt_succ_self retry_idx) (Nat.le_add_right _ _)
  have hub : retry_idx + 1 + 4 ≤ 21 := by
    rw [Nat.add_assoc]
    exact Nat.add_le_add_right hRetry 5
  exact ⟨h5, hpos, hgt, hub⟩

/-- Positive non-vacuity witness for `mars_sf01_retry_window` at `retry_idx = 0, extra_rounds = 4`
    (window = `5`, non-zero). -/
theorem mars_sf01_retry_window_witness :
    ∃ (retry_idx extra_rounds : Nat),
      retry_idx ≤ 16 ∧ 4 ≤ extra_rounds :=
  ⟨0, 4, by decide, by decide⟩

/-- Premise-drop control (`retry_in_bounds`): `retry_idx = 17` exceeds the max-retry envelope
    (`window = 22 > 21`). -/
theorem mars_sf01_retry_window_drop_retry :
    ∃ (retry_idx extra_rounds : Nat),
      4 ≤ extra_rounds ∧
      ¬ (retry_idx ≤ 16) ∧
      ¬ (5 ≤ sf01FixedWindow retry_idx extra_rounds ∧
         0 < sf01FixedWindow retry_idx extra_rounds ∧
         retry_idx < sf01FixedWindow retry_idx extra_rounds ∧
         sf01FixedWindow retry_idx 4 ≤ 21) := by
  refine ⟨17, 4, by decide, by decide, ?_⟩
  unfold sf01FixedWindow; decide

/-- Premise-drop control (`extra_ge_four`): dropping the 4 extra rounds (`extra_rounds = 0`)
    collapses `retry_idx = 0` to `window = 1 < 5`, breaking the SF-01 fixed-window floor. -/
theorem mars_sf01_retry_window_drop_extra :
    ∃ (retry_idx extra_rounds : Nat),
      retry_idx ≤ 16 ∧
      ¬ (4 ≤ extra_rounds) ∧
      ¬ (5 ≤ sf01FixedWindow retry_idx extra_rounds ∧
         0 < sf01FixedWindow retry_idx extra_rounds ∧
         retry_idx < sf01FixedWindow retry_idx extra_rounds ∧
         sf01FixedWindow retry_idx 4 ≤ 21) := by
  refine ⟨0, 0, by decide, by decide, ?_⟩
  unfold sf01FixedWindow; decide

/-! ==========================================================================
    Section 7: Elaboration-Time Lean 4.35.0 Kernel Axiom & Completeness Audit
    ========================================================================== -/

open Lean in
def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

open Lean in
def jasminAuditedTheorems : List Name := [
  `JasminSilverfireProofAudit.pinned_constants_closed_form,
  `JasminSilverfireProofAudit.p256_mod_w64_eq_neg_one,
  `JasminSilverfireProofAudit.p256_n0_inv_eq_one,
  `JasminSilverfireProofAudit.mars_mont_low_cancel,
  `JasminSilverfireProofAudit.mars_mont_p256_witness,
  `JasminSilverfireProofAudit.mars_mont_p256_drop_n0inv_valid,
  `JasminSilverfireProofAudit.n256_limb0_eq,
  `JasminSilverfireProofAudit.n256_n0_inv_valid,
  `JasminSilverfireProofAudit.n256_n0_inv_full_valid,
  `JasminSilverfireProofAudit.nk1_n0_inv_valid,
  `JasminSilverfireProofAudit.mars_mont_redc_step64_exact,
  `JasminSilverfireProofAudit.mars_mont_redc_step64_congruent,
  `JasminSilverfireProofAudit.mars_mont_n256_witness,
  `JasminSilverfireProofAudit.mars_mont_n256_drop_n0inv_mod_w64,
  `JasminSilverfireProofAudit.secp256k1_p_plus_c,
  `JasminSilverfireProofAudit.secp256k1_pow256_mod_p,
  `JasminSilverfireProofAudit.mars_secp256k1_fold256,
  `JasminSilverfireProofAudit.secp256k1_fold256_mod_eq,
  `JasminSilverfireProofAudit.mars_secp256k1_fold256_witness,
  `JasminSilverfireProofAudit.mars_secp256k1_fold256_drop_fold_const,
  `JasminSilverfireProofAudit.safegcd_shipped_step_counts,
  `JasminSilverfireProofAudit.mars_safegcd59_bound,
  `JasminSilverfireProofAudit.mars_safegcd59_witness,
  `JasminSilverfireProofAudit.mars_safegcd59_drop_schedule,
  `JasminSilverfireProofAudit.mars_safegcd59_drop_floor,
  `JasminSilverfireProofAudit.mars_safegcd62_bound,
  `JasminSilverfireProofAudit.mars_safegcd62_witness,
  `JasminSilverfireProofAudit.mars_safegcd62_drop_schedule,
  `JasminSilverfireProofAudit.mars_safegcd62_drop_floor,
  `JasminSilverfireProofAudit.mars_abi_v1_layout,
  `JasminSilverfireProofAudit.mars_abi_v1_layout_witness,
  `JasminSilverfireProofAudit.mars_abi_v1_layout_drop_header,
  `JasminSilverfireProofAudit.mars_abi_v1_layout_drop_payload,
  `JasminSilverfireProofAudit.sf01_fixed_window_exact,
  `JasminSilverfireProofAudit.mars_sf01_retry_window,
  `JasminSilverfireProofAudit.mars_sf01_retry_window_witness,
  `JasminSilverfireProofAudit.mars_sf01_retry_window_drop_retry,
  `JasminSilverfireProofAudit.mars_sf01_retry_window_drop_extra
]

open Lean in
#eval show MetaM Unit from do
  let env ← getEnv
  for decl in jasminAuditedTheorems do
    if !env.contains decl then
      throwError "JasminSilverfireProofAudit: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "JasminSilverfireProofAudit: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "JasminSilverfireProofAudit: non-standard axiom {ax} found in {decl}"
  IO.println s!"JASMIN_SILVERFIRE_PROOF_AUDIT_OK: {jasminAuditedTheorems.length}/{jasminAuditedTheorems.length} theorems verified; axioms subset [propext, Classical.choice, Quot.sound]; 0 sorry"

end JasminSilverfireProofAudit
