import Std

/-!
  Selûne Silverfire Optimized Field, Solinas, Montgomery, and Bitvector Proofs
  (`spec/silverfire_field_bv_proofs.lean`).

  Pure Lean 4.35.0 kernel verification module (0 `sorry`, 0 custom axioms, 0 native
  `bv_decide` axioms — every declaration depends ONLY on Lean's standard logical
  axioms `{propext, Classical.choice, Quot.sound}`).

  **Scope & Honest Boundary (`D4-09`, `03 F6/F7/F9`):**
  This module proves the parametric mathematical, modular, overflow-bound,
  limb-level reduction, CIOS Montgomery, and 64-bit bitvector kernel theorems
  underlying `libs/crypto_field/{fe9,mont,params,secp256k1,p256}.mbt` and
  `libs/crypto_core/{limbs,ct}.mbt` (plus two explicitly marked mirror lemmas
  for `proofs/crypto/mont_fe9_kernels.mbt`).
  - Word-for-word Lean 4 models cover `mont_mul_u256` (`ciosMul`, `mont.mbt:64-188`,
    proving the loop invariant `t < 2 * m` and final carry `t8 ≤ 1` required by
    the branchless mask at `mont.mbt:180-181`), `fe9_secp_reduce_d17` +
    `fe9_secp_store_canon` (`fe9.mbt:837-987`), and `fe9_p256_reduce_d17`
    (`fe9.mbt:1588-1771`, including 18×29→16×32 unpack, Stage-4 carry bounds
    `k ∈ [-4, 4]`, `k2 ∈ {-1, 0, 1}`, Stage-5A `add_1` carry-fold, Stage-5B
    canonicalization, and 8×32→9×29 repack).
  - **CT scope note (`03 F9`):** `ct_select_*`, `sbb_borrow_bit_u64_exact`,
    `silverfire_adc_u64_exact`, and `fe9_is_zero_mask_u64_exact` prove **functional
    bitvector equality**, not hardware timing; constant-time execution rests on
    CAG-17/18/19 (LLVM-IR, disassembly, and dudect).
  - End-to-end MoonBit/C/LLVM codegen refinement is covered separately by
    4-target differential tests, Wycheproof, and native verification lanes.

  Audited theorems (pinned by exact statement in `spec/SilverfireFieldBVStatements.lean`
  and audited in both `spec/EcdsaProofAudit.lean` and `spec/ProofAudit.lean`):
  1. `secp256k1_2_261_mod_p`, `secp256k1_fold261_congruence`, `secp256k1_fe9_mul_no_u64_overflow`,
     `secp256k1_fe9_mul_bound_tight`, `secp256k1_fe9_mul_drop_30bit_overflow`,
     `secp256k1_fe9_fold261_stage2_no_u64_overflow`, `silverfire_fe9_limb29_no_overflow`,
     `fe9_secp_reduce_d17_sound`, `fe9_secp_reduce_d17_mutate_31264_fails`.
  2. `p256_solinas_word_identity`, `p256_solinas_16word_matrix_sound` (`fe9.mbt:1663-1692`),
     `p256_solinas_stage4_carry_fold` (`fe9.mbt:1694-1705`),
     `fe9_p256_unpack_18x29_to_16x32_exact` (`fe9.mbt:1645-1660`),
     `fe9_p256_repack_8x32_to_9x29_exact` (`fe9.mbt:1762-1770`),
     `fe9_p256_reduce_d17_sound` (`fe9.mbt:1588-1771`),
     `fe9_p256_reduce_d17_mutate_add1_fails` (`fe9.mbt:1710,1717`).
  3. `mont_p256_constants_valid`, `mont_n256_constants_valid`, `mont_nk1_constants_valid`,
     `mont_pk1_m0inv32_valid`, `mont_redc_sound`, `mont_redc_sound_p256_w64_witness`,
     `mont_cios_mac32_tight_bound` (`mont.mbt:56-63, 114-156`),
     `mont_reduce_u512_single_sub_exact` (`mont.mbt:214-225`),
     `ciosMul_sound` (`mont.mbt:64-188`), `ciosMul_p_k1_sound`, `ciosMul_n_k1_sound`,
     `ciosMul_p_256_sound`, `ciosMul_n_256_sound`, `ciosMul_drop_t8_fails`.
  4. `low_s_range_and_negation` & `pinned_curve_orders_half_exact`.
  5. Pure kernel-checked 64-bit bitvector lemmas (zero `bv_decide`):
     production: `ct_select_u64_xor`, `u64_add_carry_bv`, `u64_add_carry_iff_ge_pow64`,
     `sbb_borrow_bit_u64_exact` (`mont.mbt:12-14`), `silverfire_adc_u64_exact`
     (`libs/crypto_core/limbs.mbt:189-197`), `fe9_is_zero_mask_u64_exact`
     (`fe9.mbt:181-193`); mirror-only (`proofs/crypto/mont_fe9_kernels.mbt`):
     `ct_select_u64_and_or`, `ct_select_u64_forms_equiv`, `adc_carry_bit_u64_exact`.
-/

namespace SilverfireFieldBV

set_option exponentiation.threshold 512

/-! ==========================================================================
    Section 0: Exact Pinned Curve & Montgomery Constants (`libs/crypto_field/`)
    ========================================================================== -/

def R : Nat := 2 ^ 256
def W32 : Nat := 2 ^ 32
def W64 : Nat := 2 ^ 64

/-- Pinned `secp256k1` base prime `p_k1 = 2^256 - 2^32 - 977`. -/
def p_k1 : Nat := 2 ^ 256 - 2 ^ 32 - 977

/-- Pinned `secp256k1` subgroup order `n_k1`. -/
def n_k1 : Nat :=
  0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141

/-- Pinned `secp256k1` low-S threshold `floor(n_k1 / 2)`. -/
def half_n_k1 : Nat :=
  0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0

/-- Pinned `secp256k1` scalar reduction constant `2^256 mod n_k1`. -/
def n_k1_c : Nat :=
  0x000000000000000000000000000000014551231950B75FC4402DA1732FC9BEBF

/-- Pinned `secp256k1` scalar Montgomery `R^2 mod n_k1`. -/
def NK1_R2 : Nat :=
  0x9D671CD581C69BC5E697F5E45BCD07C6741496C20E7CF878896CF21467D7D140

/-- Pinned `secp256k1` scalar Montgomery `-n_k1^{-1} mod 2^64`. -/
def NK1_N0_INV : Nat := 0x4B0DFF665588B13F

/-- Pinned `secp256k1` scalar Montgomery `-n_k1^{-1} mod 2^32` (`secp256k1.mbt:390-402`). -/
def NK1_N0_INV32 : Nat := 0x5588B13F

/-- Pinned `secp256k1` base-prime Montgomery `-p_k1^{-1} mod 2^32` (`(PK1_N0_INV32 * p_k1 + 1) % 2^32 = 0`). -/
def PK1_N0_INV32 : Nat := 0xD2253531

/-- Pinned NIST `P-256` (`secp256r1`) base prime `p_256 = 2^256 - 2^224 + 2^192 + 2^96 - 1`. -/
def p_256 : Nat := 2 ^ 256 - 2 ^ 224 + 2 ^ 192 + 2 ^ 96 - 1

/-- Pinned `P-256` field Montgomery `R mod p_256`. -/
def P256_R : Nat :=
  0x00000000FFFFFFFEFFFFFFFFFFFFFFFFFFFFFFFF000000000000000000000001

/-- Pinned `P-256` field Montgomery `R^2 mod p_256`. -/
def P256_R2 : Nat :=
  0x00000004FFFFFFFDFFFFFFFFFFFFFFFEFFFFFFFBFFFFFFFF0000000000000003

/-- Pinned `P-256` field Montgomery `-p_256^{-1} mod 2^64`. -/
def P256_N0_INV : Nat := 0x0000000000000001

/-- Pinned `P-256` subgroup order `n_256`. -/
def n_256 : Nat :=
  0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551

/-- Pinned `P-256` low-S threshold `floor(n_256 / 2)`. -/
def half_n_256 : Nat :=
  0x7FFFFFFF800000007FFFFFFFFFFFFFFFDE737D56D38BCF4279DCE5617E3192A8

/-- Pinned `P-256` scalar Montgomery `R mod n_256`. -/
def N256_R : Nat :=
  0x00000000FFFFFFFF00000000000000004319055258E8617B0C46353D039CDAAF

/-- Pinned `P-256` scalar Montgomery `R^2 mod n_256`. -/
def N256_R2 : Nat :=
  0x66E12D94F3D956202845B2392B6BEC594699799C49BD6FA683244C95BE79EEA2

/-- Pinned `P-256` scalar Montgomery `-n_256^{-1} mod 2^64`. -/
def N256_N0_INV : Nat := 0xCCD1C8AAEE00BC4F

/-- Exact 4×64-bit (`params.mbt:13-50`) and 9×29-bit (`fe9.mbt:34-53`) limb unpacks match. -/
theorem pinned_primes_limb_representations_match :
    p_k1 = 0xFFFFFFFEFFFFFC2F + 0xFFFFFFFFFFFFFFFF * 2 ^ 64 +
        0xFFFFFFFFFFFFFFFF * 2 ^ 128 + 0xFFFFFFFFFFFFFFFF * 2 ^ 192 ∧
    p_k1 = 0x1FFFFC2F + 0x1FFFFFF7 * 2 ^ 29 + 0x1FFFFFFF * 2 ^ 58 +
        0x1FFFFFFF * 2 ^ 87 + 0x1FFFFFFF * 2 ^ 116 + 0x1FFFFFFF * 2 ^ 145 +
        0x1FFFFFFF * 2 ^ 174 + 0x1FFFFFFF * 2 ^ 203 + 0x00FFFFFF * 2 ^ 232 ∧
    p_256 = 0xFFFFFFFFFFFFFFFF + 0x00000000FFFFFFFF * 2 ^ 64 +
        0x0000000000000000 * 2 ^ 128 + 0xFFFFFFFF00000001 * 2 ^ 192 ∧
    p_256 = 0x1FFFFFFF + 0x1FFFFFFF * 2 ^ 29 + 0x1FFFFFFF * 2 ^ 58 +
        0x000001FF * 2 ^ 87 + 0x00000000 * 2 ^ 116 + 0x00000000 * 2 ^ 145 +
        0x00040000 * 2 ^ 174 + 0x1FE00000 * 2 ^ 203 + 0x00FFFFFF * 2 ^ 232 := by
  decide

/-! ==========================================================================
    Section 1: `secp256k1` `9×29`-bit Folding Identities & Carry Bounds
    ========================================================================== -/

/-- Exact `secp256k1` `9×29`-bit Stage-2 folding identity:
    `2^261 ≡ 256 * 2^29 + 31264 (mod p_k1)`, `256 * 2^29 + 31264 = 32 * (2^32 + 977)`,
    and Stage-4 `2^256 ≡ 8 * 2^29 + 977 (mod p_k1)`. -/
theorem secp256k1_2_261_mod_p :
    (2 ^ 261) % p_k1 = (256 * 2 ^ 29 + 31264) % p_k1 ∧
    256 * 2 ^ 29 + 31264 = 32 * (2 ^ 32 + 977) ∧
    (2 ^ 256) % p_k1 = 8 * 2 ^ 29 + 977 := by
  decide

/-- Parametric `secp256k1` `2^261` fold congruence used in `fe9_secp_reduce_d17` Stages 2 & 3. -/
theorem secp256k1_fold261_congruence (s h : Nat) :
    (s + h * 2 ^ 261) % p_k1 = (s + h * (256 * 2 ^ 29 + 31264)) % p_k1 := by
  have hfold : 2 ^ 261 = 32 * p_k1 + (256 * 2 ^ 29 + 31264) := by decide
  rw [hfold]
  have hrew : s + h * (32 * p_k1 + (256 * 2 ^ 29 + 31264)) =
      (s + h * (256 * 2 ^ 29 + 31264)) + (h * 32) * p_k1 := by grind
  rw [hrew, Nat.add_mul_mod_self_right]

/-- Exact tight worst-case `9×29`-bit schoolbook limb accumulator upper bound even for
    30-bit max input limbs (`0 ≤ a_i, b_i ≤ 2^30 - 1`):
    the peak 9-term sum `d8` satisfies `d8 ≤ 9 * (2^30 - 1)^2 = 10376293522134269961 < 2^64`,
    and this upper bound is attained identically at `a_i = b_i = 2^30 - 1`. -/
theorem secp256k1_fe9_mul_no_u64_overflow
    (a0 a1 a2 a3 a4 a5 a6 a7 a8 b0 b1 b2 b3 b4 b5 b6 b7 b8 : Nat)
    (ha0 : a0 ≤ 2 ^ 30 - 1) (ha1 : a1 ≤ 2 ^ 30 - 1) (ha2 : a2 ≤ 2 ^ 30 - 1)
    (ha3 : a3 ≤ 2 ^ 30 - 1) (ha4 : a4 ≤ 2 ^ 30 - 1) (ha5 : a5 ≤ 2 ^ 30 - 1)
    (ha6 : a6 ≤ 2 ^ 30 - 1) (ha7 : a7 ≤ 2 ^ 30 - 1) (ha8 : a8 ≤ 2 ^ 30 - 1)
    (hb0 : b0 ≤ 2 ^ 30 - 1) (hb1 : b1 ≤ 2 ^ 30 - 1) (hb2 : b2 ≤ 2 ^ 30 - 1)
    (hb3 : b3 ≤ 2 ^ 30 - 1) (hb4 : b4 ≤ 2 ^ 30 - 1) (hb5 : b5 ≤ 2 ^ 30 - 1)
    (hb6 : b6 ≤ 2 ^ 30 - 1) (hb7 : b7 ≤ 2 ^ 30 - 1) (hb8 : b8 ≤ 2 ^ 30 - 1) :
    let d8 := a0 * b8 + a1 * b7 + a2 * b6 + a3 * b5 + a4 * b4 +
              a5 * b3 + a6 * b2 + a7 * b1 + a8 * b0
    d8 ≤ 9 * (2 ^ 30 - 1) ^ 2 ∧
    9 * (2 ^ 30 - 1) ^ 2 = 10376293522134269961 ∧
    d8 < 2 ^ 64 := by
  intro d8
  have p0 : a0 * b8 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha0 hb8
  have p1 : a1 * b7 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha1 hb7
  have p2 : a2 * b6 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha2 hb6
  have p3 : a3 * b5 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha3 hb5
  have p4 : a4 * b4 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha4 hb4
  have p5 : a5 * b3 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha5 hb3
  have p6 : a6 * b2 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha6 hb2
  have p7 : a7 * b1 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha7 hb1
  have p8 : a8 * b0 ≤ (2 ^ 30 - 1) * (2 ^ 30 - 1) := Nat.mul_le_mul ha8 hb0
  have hsq : (2 ^ 30 - 1) ^ 2 = (2 ^ 30 - 1) * (2 ^ 30 - 1) := by decide
  have hval : 9 * (2 ^ 30 - 1) ^ 2 = 10376293522134269961 := by decide
  have hlt : 10376293522134269961 < 2 ^ 64 := by decide
  refine ⟨?_, hval, ?_⟩ <;> omega

/-- Tightness witness: all-max 30-bit limbs achieve exact `9 * (2^30 - 1)^2`. -/
theorem secp256k1_fe9_mul_bound_tight :
    let m := 2 ^ 30 - 1
    m * m + m * m + m * m + m * m + m * m + m * m + m * m + m * m + m * m =
      9 * (2 ^ 30 - 1) ^ 2 := by
  decide

/-- Stage-2 `fe9_secp_reduce_d17` fold accumulator never overflows `UInt64`. -/
theorem secp256k1_fe9_fold261_stage2_no_u64_overflow
    (s h h_prev carry_in : Nat)
    (hs : s < 2 ^ 29) (hh : h < 2 ^ 29) (hp : h_prev < 2 ^ 29) (hc : carry_in < 2 ^ 16) :
    s + h * 31264 + h_prev * 256 + carry_in ≤ 16922708051166 ∧
    s + h * 31264 + h_prev * 256 + carry_in < 2 ^ 64 := by
  omega

/-! ==========================================================================
    Section 2: `P-256` Zero-Mul FIPS 186-4 Solinas Reduction Identities
    ========================================================================== -/

/-- Exact FIPS 186-4 §D.2.3 `P-256` Solinas base identity (`2^256`) and all 7 higher
    32-bit word powers (`2^288 .. 2^480`) matching the column coefficients of `c8 .. c15`
    in `libs/crypto_field/fe9.mbt:1663-1692`. -/
theorem p256_solinas_word_identity :
    let p : Int := p_256
    let W : Int := 2 ^ 32
    -- 2^256 (c8)
    ((2 : Int) ^ 256) % p = (W ^ 7 - W ^ 6 - W ^ 3 + 1) % p ∧
    -- 2^288 (c9)
    ((2 : Int) ^ 288) % p = (-W ^ 6 - W ^ 4 - W ^ 3 + W + 1) % p ∧
    -- 2^320 (c10)
    ((2 : Int) ^ 320) % p = (-W ^ 7 - W ^ 5 - W ^ 4 + W ^ 2 + W) % p ∧
    -- 2^352 (c11)
    ((2 : Int) ^ 352) % p = (-W ^ 7 - W ^ 5 + 2 * W ^ 3 + W ^ 2 - 1) % p ∧
    -- 2^384 (c12)
    ((2 : Int) ^ 384) % p = (-W ^ 7 + 2 * W ^ 4 + 2 * W ^ 3 - W - 1) % p ∧
    -- 2^416 (c13)
    ((2 : Int) ^ 416) % p = (-W ^ 7 + W ^ 6 + 2 * W ^ 5 + 2 * W ^ 4 + W ^ 3 - W ^ 2 - W - 1) % p ∧
    -- 2^448 (c14)
    ((2 : Int) ^ 448) % p = (3 * W ^ 6 + 2 * W ^ 5 + W ^ 4 - W ^ 2 - W - 1) % p ∧
    -- 2^480 (c15)
    ((2 : Int) ^ 480) % p = (3 * W ^ 7 + 2 * W ^ 6 + W ^ 5 - W ^ 3 - W ^ 2 - W) % p := by
  decide

/-- Full 16-word linear-combination soundness of `libs/crypto_field/fe9.mbt:1663-1692`:
    for ANY 16 integers `c0 .. c15`, the 8 FIPS 186-4 zero-mul column sums `col0 .. col7`
    are identically congruent modulo `p_256` to `∑_{i=0}^{15} c_i * 2^(32*i)`. -/
theorem p256_solinas_16word_matrix_sound
    (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int) :
    let p : Int := p_256
    let W : Int := 2 ^ 32
    let raw := c0 + c1 * W + c2 * W ^ 2 + c3 * W ^ 3 + c4 * W ^ 4 + c5 * W ^ 5 +
               c6 * W ^ 6 + c7 * W ^ 7 + c8 * W ^ 8 + c9 * W ^ 9 + c10 * W ^ 10 +
               c11 * W ^ 11 + c12 * W ^ 12 + c13 * W ^ 13 + c14 * W ^ 14 + c15 * W ^ 15
    let col0 := c0 + c8 + c9 - c11 - c12 - c13 - c14
    let col1 := c1 + c9 + c10 - c12 - c13 - c14 - c15
    let col2 := c2 + c10 + c11 - c13 - c14 - c15
    let col3 := c3 + 2 * c11 + 2 * c12 + c13 - c15 - c8 - c9
    let col4 := c4 + 2 * c12 + 2 * c13 + c14 - c9 - c10
    let col5 := c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11
    let col6 := c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9
    let col7 := c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13
    let reduced := col0 + col1 * W + col2 * W ^ 2 + col3 * W ^ 3 +
                   col4 * W ^ 4 + col5 * W ^ 5 + col6 * W ^ 6 + col7 * W ^ 7
    raw % p = reduced % p := by
  intro p W raw col0 col1 col2 col3 col4 col5 col6 col7 reduced
  -- Exact integer quotients q_k = (W^k - poly_k) / p_256 for k = 8..15
  let q8 : Int := 1
  let q9 : Int := W + 1
  let q10 : Int := W ^ 2 + W
  let q11 : Int := W ^ 3 + W ^ 2 - 1
  let q12 : Int := W ^ 4 + W ^ 3 - W - 1
  let q13 : Int := W ^ 5 + W ^ 4 - W ^ 2 - W - 1
  let q14 : Int := W ^ 6 + W ^ 5 - W ^ 3 - W ^ 2 - W - 1
  let q15 : Int := W ^ 7 + W ^ 6 - W ^ 4 - W ^ 3 - W ^ 2 - W
  have h8 : W ^ 8 - (W ^ 7 - W ^ 6 - W ^ 3 + 1) = q8 * p := by decide
  have h9 : W ^ 9 - (-W ^ 6 - W ^ 4 - W ^ 3 + W + 1) = q9 * p := by decide
  have h10 : W ^ 10 - (-W ^ 7 - W ^ 5 - W ^ 4 + W ^ 2 + W) = q10 * p := by decide
  have h11 : W ^ 11 - (-W ^ 7 - W ^ 5 + 2 * W ^ 3 + W ^ 2 - 1) = q11 * p := by decide
  have h12 : W ^ 12 - (-W ^ 7 + 2 * W ^ 4 + 2 * W ^ 3 - W - 1) = q12 * p := by decide
  have h13 : W ^ 13 - (-W ^ 7 + W ^ 6 + 2 * W ^ 5 + 2 * W ^ 4 + W ^ 3 - W ^ 2 - W - 1) =
      q13 * p := by decide
  have h14 : W ^ 14 - (3 * W ^ 6 + 2 * W ^ 5 + W ^ 4 - W ^ 2 - W - 1) = q14 * p := by decide
  have h15 : W ^ 15 - (3 * W ^ 7 + 2 * W ^ 6 + W ^ 5 - W ^ 3 - W ^ 2 - W) = q15 * p := by decide
  have hdiff : raw = reduced +
      (c8 * q8 + c9 * q9 + c10 * q10 + c11 * q11 +
       c12 * q12 + c13 * q13 + c14 * q14 + c15 * q15) * p := by
    dsimp only [raw, reduced, col0, col1, col2, col3, col4, col5, col6, col7]
    grind
  rw [hdiff, Int.add_mul_emod_self_right]

/-- Stage-4 signed carry fold congruence (`libs/crypto_field/fe9.mbt:1694-1705`):
    `k * 2^256 ≡ k * (2^224 - 2^192 - 2^96 + 1) (mod p_256)`. -/
theorem p256_solinas_stage4_carry_fold (v k : Int) :
    let p : Int := p_256
    (v + k * (2 : Int) ^ 256) % p =
      (v + k * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1)) % p := by
  intro p
  have hbase : (2 : Int) ^ 256 = p + (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) := by decide
  have hrew : v + k * (2 : Int) ^ 256 =
      (v + k * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1)) + k * p := by grind
  rw [hrew, Int.add_mul_emod_self_right]

/-! ==========================================================================
    Section 3: Montgomery Constants & General REDC Soundness
    ========================================================================== -/

/-- Exact `P-256` base-field Montgomery constants matching `libs/crypto_field/params.mbt`. -/
theorem mont_p256_constants_valid :
    R % p_256 = P256_R ∧
    (R * R) % p_256 = P256_R2 ∧
    (P256_N0_INV * (p_256 % W64)) % W64 = W64 - 1 ∧
    ((P256_N0_INV % W32) * (p_256 % W32)) % W32 = W32 - 1 := by
  decide

/-- Exact `P-256` scalar-order Montgomery constants matching `libs/crypto_field/params.mbt`. -/
theorem mont_n256_constants_valid :
    R % n_256 = N256_R ∧
    (R * R) % n_256 = N256_R2 ∧
    (N256_N0_INV * (n_256 % W64)) % W64 = W64 - 1 ∧
    ((N256_N0_INV % W32) * (n_256 % W32)) % W32 = W32 - 1 := by
  decide

/-- Exact `secp256k1` scalar-order Montgomery constants matching
    `libs/crypto_field/params.mbt:21-42` and `libs/crypto_field/secp256k1.mbt:390-405`
    (`compute_secp_n_m0inv64` & `k_secp256k1_n_mont_r2`). -/
theorem mont_nk1_constants_valid :
    R % n_k1 = n_k1_c ∧
    (R * R) % n_k1 = NK1_R2 ∧
    (n_k1_c * n_k1_c) % n_k1 = NK1_R2 ∧
    (NK1_N0_INV * (n_k1 % W64)) % W64 = W64 - 1 ∧
    (NK1_N0_INV32 * (n_k1 % W32)) % W32 = W32 - 1 ∧
    NK1_N0_INV % W32 = NK1_N0_INV32 := by
  decide

/-- Exact `secp256k1` base-prime 32-bit CIOS constant `(PK1_N0_INV32 * p_k1 + 1) % 2^32 = 0`. -/
theorem mont_pk1_m0inv32_valid :
    PK1_N0_INV32 < W32 ∧ (PK1_N0_INV32 * p_k1 + 1) % W32 = 0 := by
  decide

/-- General Montgomery REDC operator: given `t`, modulus `p`, radix `R`, and
    `n0_inv = -p^{-1} mod R`, returns `u = (t + ((t mod R) * n0_inv mod R) * p) / R`. -/
def montRedc (p R n0_inv t : Nat) : Nat :=
  let m := ((t % R) * n0_inv) % R
  (t + m * p) / R

/-- Canonical Montgomery REDC with single branchless conditional subtraction of `p`. -/
def montRedcCanon (p R n0_inv t : Nat) : Nat :=
  let u := montRedc p R n0_inv t
  if u ≥ p then u - p else u

/-- General Montgomery REDC soundness theorem:
    for ANY `p > 0`, `R > 0`, `n0_inv` satisfying `(n0_inv * p + 1) % R = 0`,
    and ANY input `t < R * p`:
    1. `R` divides `t + m * p` with zero remainder;
    2. `montRedc p R n0_inv t * R ≡ t (mod p)`;
    3. `montRedc p R n0_inv t < 2 * p`;
    4. `montRedcCanon p R n0_inv t < p` AND `montRedcCanon p R n0_inv t * R ≡ t (mod p)`. -/
theorem mont_redc_sound (p R n0_inv t : Nat)
    (_hp : p > 0) (hR : R > 0)
    (hinv : (n0_inv * p + 1) % R = 0)
    (ht : t < R * p) :
    let m := ((t % R) * n0_inv) % R
    let u := montRedc p R n0_inv t
    let c := montRedcCanon p R n0_inv t
    (t + m * p) % R = 0 ∧
    (u * R) % p = t % p ∧
    u < 2 * p ∧
    c < p ∧
    (c * R) % p = t % p := by
  intro m u c
  -- Step 1: exact divisibility `(t + m * p) % R = 0`
  have hdiv_mod : (t + m * p) % R = 0 := by
    have hm_mod : (m * p) % R = (((t % R) * n0_inv) * p) % R := by
      dsimp only [m]
      rw [Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod]
    have hsum : (t + m * p) % R = (t % R + (t % R) * (n0_inv * p)) % R := by
      calc
        (t + m * p) % R = (t % R + (m * p) % R) % R := Nat.add_mod t (m * p) R
        _ = (t % R + ((t % R) * (n0_inv * p)) % R) % R := by rw [hm_mod, Nat.mul_assoc]
        _ = (t % R % R + ((t % R) * (n0_inv * p)) % R) % R := by rw [Nat.mod_mod]
        _ = (t % R + (t % R) * (n0_inv * p)) % R := (Nat.add_mod (t % R) ((t % R) * (n0_inv * p)) R).symm
    rw [hsum]
    have hfac : t % R + t % R * (n0_inv * p) = (t % R) * (n0_inv * p + 1) := by
      rw [Nat.mul_add, Nat.mul_one, Nat.add_comm]
    rw [hfac, Nat.mul_mod, hinv, Nat.mul_zero, Nat.zero_mod]
  -- Step 2: `u * R = t + m * p`, hence `(u * R) % p = t % p`
  have huR : u * R = t + m * p := by
    dsimp only [u, montRedc]
    have hdm := Nat.div_add_mod (t + m * p) R
    rw [hdiv_mod, Nat.add_zero, Nat.mul_comm] at hdm
    exact hdm
  have hcong : (u * R) % p = t % p := by
    rw [huR, Nat.add_mul_mod_self_right]
  -- Step 3: `u < 2 * p` since `t < R * p` and `m < R` so `m * p < R * p`
  have hm_lt : m < R := Nat.mod_lt _ hR
  have hmp_lt : m * p < R * p := Nat.mul_lt_mul_of_pos_right hm_lt _hp
  have hsum_lt : t + m * p < (2 * p) * R := by
    have : (2 * p) * R = R * p + R * p := by grind
    omega
  have hu_lt : u < 2 * p := by
    have : u * R < (2 * p) * R := by rw [huR]; exact hsum_lt
    exact Nat.lt_of_mul_lt_mul_right this
  -- Step 4: conditional subtraction yields canonical `c < p` preserving `c * R ≡ t (mod p)`
  have hc_lt : c < p := by
    dsimp only [c, montRedcCanon]
    split <;> omega
  have hc_cong : (c * R) % p = t % p := by
    dsimp only [c, montRedcCanon]
    split
    · rename_i hge
      have hsub_add : (u - p) * R + R * p = u * R := by
        calc
          (u - p) * R + R * p = (u - p) * R + p * R := by rw [Nat.mul_comm R p]
          _ = (u - p + p) * R := by rw [← Nat.add_mul]
          _ = u * R := by rw [Nat.sub_add_cancel hge]
      have h1 : ((u - p) * R) % p = ((u - p) * R + R * p) % p := by
        rw [Nat.add_mul_mod_self_right]
      rw [h1, hsub_add, hcong]
    · exact hcong
  exact ⟨hdiv_mod, hcong, hu_lt, hc_lt, hc_cong⟩

/-- Exact `8×32`-bit CIOS inner multiply-accumulate tight zero-overflow bound
    (`libs/crypto_field/mont.mbt:56-63`, loops at `libs/crypto_field/mont.mbt:114-156`):
    `t + a * b + carry ≤ (2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1) = 2^64 - 1`. -/
theorem mont_cios_mac32_tight_bound (t a b carry : Nat)
    (ht : t < W32) (ha : a < W32) (hb : b < W32) (hc : carry < W32) :
    t + a * b + carry ≤ W64 - 1 := by
  have hab : a * b ≤ (W32 - 1) * (W32 - 1) := Nat.mul_le_mul (by omega) (by omega)
  have hmax : (W32 - 1) + (W32 - 1) * (W32 - 1) + (W32 - 1) = W64 - 1 := by decide
  omega

/-- Single branchless conditional subtraction computes exact `x % m < m` for any
    `x < 2^256` whenever `2^255 < m < 2^256` (`p_256`, `n_256`, `n_k1`,
    `libs/crypto_field/mont.mbt:214-225`, `ct_sub_if_ge_pure` at `:25-47`). -/
theorem mont_reduce_u512_single_sub_exact (x m : Nat)
    (hx : x < R) (hm_lo : 2 ^ 255 < m) (hm_hi : m < R) :
    (if x ≥ m then x - m else x) = x % m ∧ (if x ≥ m then x - m else x) < m := by
  have h2m : R < 2 * m := by
    have : R = 2 * 2 ^ 255 := by decide
    omega
  split
  · rename_i hge
    have hlt : x - m < m := by omega
    refine ⟨?_, hlt⟩
    have hmod : x % m = (x - m) % m := by
      have : x = (x - m) + 1 * m := by omega
      conv => lhs; rw [this]
      rw [Nat.add_mul_mod_self_right]
    rw [hmod, Nat.mod_eq_of_lt hlt]
  · rename_i hlt
    have hxlt : x < m := by omega
    exact ⟨(Nat.mod_eq_of_lt hxlt).symm, hxlt⟩

/-! ==========================================================================
    Section 4: Low-S Canonical Range, Negation & Involution (`ECDSA-010`)
    ========================================================================== -/

/-- Canonical low-S normalization for any subgroup order `n`. -/
def lowSNorm (n s : Nat) : Nat :=
  if s ≤ n / 2 then s else n - s

/-- General low-S range, mutual exclusivity, modular negation cancellation,
    idempotence, and malleability-flip equivalence for ANY odd order `n ≥ 3`. -/
theorem low_s_range_and_negation (n s : Nat)
    (hn_odd : n % 2 = 1) (_hn_ge : n ≥ 3) (hs_lo : 1 ≤ s) (hs_hi : s < n) :
    (s ≤ n / 2 ∨ (1 ≤ n - s ∧ n - s ≤ n / 2)) ∧
    ¬ (s ≤ n / 2 ∧ n - s ≤ n / 2) ∧
    (s + (n - s)) % n = 0 ∧
    1 ≤ lowSNorm n s ∧
    lowSNorm n s ≤ n / 2 ∧
    lowSNorm n (lowSNorm n s) = lowSNorm n s ∧
    lowSNorm n (n - s) = lowSNorm n s := by
  have hadd : (s + (n - s)) % n = 0 := by
    have : s + (n - s) = n := by omega
    rw [this, Nat.mod_self]
  refine ⟨by omega, by omega, hadd, ?_, ?_, ?_, ?_⟩
  · dsimp only [lowSNorm]; split <;> omega
  · dsimp only [lowSNorm]; split <;> omega
  · dsimp only [lowSNorm]; split <;> (try split) <;> omega
  · dsimp only [lowSNorm]; split <;> (try split) <;> omega

/-- Exact pinned `secp256k1` and `P-256` odd subgroup orders and `floor(n / 2)` thresholds. -/
theorem pinned_curve_orders_half_exact :
    n_k1 % 2 = 1 ∧ n_k1 ≥ 3 ∧ n_k1 / 2 = half_n_k1 ∧
    n_256 % 2 = 1 ∧ n_256 ≥ 3 ∧ n_256 / 2 = half_n_256 := by
  decide

/-! ==========================================================================
    Section 5: Pure Kernel-Checked 64-bit CT & Carry Primitives (Zero `bv_decide`)
    ========================================================================== -/

/-- Pure kernel helper: bit 63 of a 64-bit bitvector is `true` iff `v.toNat ≥ 2^63`. -/
private theorem u64_getLsbD_63_iff (v : BitVec 64) :
    v.getLsbD 63 = true ↔ v.toNat ≥ 2 ^ 63 := by
  have hv : v.toNat < 2 ^ 64 := v.isLt
  change v.toNat.testBit 63 = true ↔ v.toNat ≥ 2 ^ 63
  rw [Nat.testBit_eq_decide_div_mod_eq, decide_eq_true_eq]
  omega

/-- Pure kernel helper: shifting a 64-bit bitvector right by 63 extracts bit 63 as `0#64` or `1#64`. -/
private theorem u64_shr63_eq_ite (v : BitVec 64) :
    (v >>> 63) = if v.getLsbD 63 then 1#64 else 0#64 := by
  have hv : v.toNat < 2 ^ 64 := v.isLt
  have hiff := u64_getLsbD_63_iff v
  apply BitVec.eq_of_toNat_eq
  rw [BitVec.toNat_ushiftRight]
  cases hb : v.getLsbD 63
  · have hlt : ¬ (v.toNat ≥ 2 ^ 63) := fun h => by rw [hb] at hiff; exact Bool.noConfusion (hiff.mpr h)
    simp only [Bool.false_eq_true, ↓reduceIte, BitVec.toNat_ofNat]
    omega
  · have hge : v.toNat ≥ 2 ^ 63 := hiff.mp hb
    simp only [↓reduceIte, BitVec.toNat_ofNat]
    omega

/-- Mirror-only lemma (`proofs/crypto/mont_fe9_kernels.mbt`, not production `libs/`):
    64-bit branchless conditional select (AND/OR mask form):
    for `mask ∈ {0, 0xFFFFFFFFFFFFFFFF}`, `(a & mask) | (b & ~mask)` selects `a` or `b`.
    (Functional equality only; constant-time execution rests on CAG-17/18/19.) -/
theorem ct_select_u64_and_or (mask a b : BitVec 64)
    (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    ((a &&& mask) ||| (b &&& ~~~mask)) = if mask = 0#64 then b else a := by
  rcases hm with rfl | rfl
  · have hnot0 : (~~~(0#64 : BitVec 64)) = BitVec.allOnes 64 := by decide
    simp only [↓reduceIte]
    rw [hnot0]
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    simp only [BitVec.getLsbD_or, BitVec.getLsbD_and, BitVec.getLsbD_zero,
      BitVec.getLsbD_allOnes, hi, decide_true, Bool.and_false, Bool.and_true, Bool.false_or]
  · have hne : (0xFFFFFFFFFFFFFFFF#64 : BitVec 64) ≠ 0#64 := by decide
    have hall : (0xFFFFFFFFFFFFFFFF#64 : BitVec 64) = BitVec.allOnes 64 := by decide
    have hnot1 : (~~~(BitVec.allOnes 64)) = 0#64 := by decide
    simp only [hne, ↓reduceIte]
    rw [hall, hnot1]
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    simp only [BitVec.getLsbD_or, BitVec.getLsbD_and, BitVec.getLsbD_zero,
      BitVec.getLsbD_allOnes, hi, decide_true, Bool.and_false, Bool.and_true, Bool.or_false]

/-- Production 64-bit branchless conditional select (XOR form shipped in
    `libs/crypto_core/ct.mbt:176-185`, `libs/crypto_field/fe9.mbt:214-226, 702, 810`,
    and `libs/crypto_field/mont.mbt:41-46, 182-187`): `b ^ (mask & (a ^ b))`.
    (Functional equality only; constant-time execution rests on CAG-17/18/19.) -/
theorem ct_select_u64_xor (mask a b : BitVec 64)
    (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    (b ^^^ (mask &&& (a ^^^ b))) = if mask = 0#64 then b else a := by
  rcases hm with rfl | rfl
  · simp only [↓reduceIte]
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    simp only [BitVec.getLsbD_xor, BitVec.getLsbD_and, BitVec.getLsbD_zero,
      Bool.false_and, Bool.xor_false]
  · have hne : (0xFFFFFFFFFFFFFFFF#64 : BitVec 64) ≠ 0#64 := by decide
    have hall : (0xFFFFFFFFFFFFFFFF#64 : BitVec 64) = BitVec.allOnes 64 := by decide
    simp only [hne, ↓reduceIte]
    rw [hall]
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    simp only [BitVec.getLsbD_xor, BitVec.getLsbD_and, BitVec.getLsbD_allOnes, hi,
      decide_true, Bool.true_and]
    cases b.getLsbD i <;> cases a.getLsbD i <;> rfl

/-- Exact bitvector equivalence between XOR and AND/OR 64-bit CT select forms. -/
theorem ct_select_u64_forms_equiv (mask a b : BitVec 64)
    (hm : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) :
    (b ^^^ (mask &&& (a ^^^ b))) = ((a &&& mask) ||| (b &&& ~~~mask)) := by
  rw [ct_select_u64_xor mask a b hm, ct_select_u64_and_or mask a b hm]

/-- Exact bridge from 64-bit hardware wrap-around `(x + y) < x` to natural-number
    carry-out `x.toNat + y.toNat ≥ 2^64`. -/
theorem u64_add_carry_iff_ge_pow64 (x y : BitVec 64) :
    (x + y < x) ↔ (x.toNat + y.toNat ≥ 2 ^ 64) := by
  rw [BitVec.lt_def, BitVec.toNat_add]
  have hx : x.toNat < 2 ^ 64 := x.isLt
  have hy : y.toNat < 2 ^ 64 := y.isLt
  omega

/-- Hardware-level 64-bit unsigned addition carry extraction (`(x + y) < x`)
    equals bit 64 of the exact 65-bit widening sum (pure kernel proof). -/
theorem u64_add_carry_bv (x y : BitVec 64) :
    (x + y < x) ↔ ((x.zeroExtend 65 + y.zeroExtend 65).getLsbD 64 = true) := by
  rw [u64_add_carry_iff_ge_pow64]
  have hx : x.toNat < 2 ^ 64 := x.isLt
  have hy : y.toNat < 2 ^ 64 := y.isLt
  change x.toNat + y.toNat ≥ 2 ^ 64 ↔
    (x.setWidth 65 + y.setWidth 65).toNat.testBit 64 = true
  rw [BitVec.toNat_add, BitVec.toNat_setWidth, BitVec.toNat_setWidth,
    Nat.testBit_eq_decide_div_mod_eq, decide_eq_true_eq]
  have hx65 : x.toNat % 2 ^ 65 = x.toNat := Nat.mod_eq_of_lt (by omega)
  have hy65 : y.toNat % 2 ^ 65 = y.toNat := Nat.mod_eq_of_lt (by omega)
  have hxy65 : (x.toNat + y.toNat) % 2 ^ 65 = x.toNat + y.toNat := Nat.mod_eq_of_lt (by omega)
  rw [hx65, hy65, hxy65]
  omega

/-- Exact bitvector verification of `libs/crypto_field/mont.mbt:12-14` (`sbb_borrow_bit`):
    `(((~a & b) | ((~a | b) & (a - b))) >> 63)` equals `1` iff `a < b`, else `0`. -/
theorem sbb_borrow_bit_u64_exact (a b : BitVec 64) :
    (((~~~a &&& b) ||| ((~~~a ||| b) &&& (a - b))) >>> 63) =
      if a < b then 1#64 else 0#64 := by
  rw [u64_shr63_eq_ite]
  have hiff : (((~~~a &&& b) ||| ((~~~a ||| b) &&& (a - b))).getLsbD 63 = true) ↔ (a < b) := by
    simp only [BitVec.getLsbD_or, BitVec.getLsbD_and, BitVec.getLsbD_not,
      show (63 : Nat) < 64 by decide, decide_true, Bool.true_and,
      Bool.or_eq_true, Bool.and_eq_true, Bool.not_eq_true']
    have ha : a.toNat < 2 ^ 64 := a.isLt
    have hb : b.toNat < 2 ^ 64 := b.isLt
    have hA := u64_getLsbD_63_iff a
    have hB := u64_getLsbD_63_iff b
    have hD := u64_getLsbD_63_iff (a - b)
    have hsub : (a - b).toNat = (2 ^ 64 - b.toNat + a.toNat) % 2 ^ 64 := BitVec.toNat_sub a b
    have hsub_val : (a - b).toNat =
        if a.toNat < b.toNat then 2 ^ 64 + a.toNat - b.toNat else a.toNat - b.toNat := by
      rw [hsub]
      by_cases hlt : a.toNat < b.toNat
      · simp only [hlt, ↓reduceIte]
        have heq : 2 ^ 64 - b.toNat + a.toNat = 2 ^ 64 + a.toNat - b.toNat := by omega
        rw [heq, Nat.mod_eq_of_lt (by omega)]
      · simp only [hlt, ↓reduceIte]
        have heq : 2 ^ 64 - b.toNat + a.toNat = (a.toNat - b.toNat) + 2 ^ 64 := by omega
        rw [heq, Nat.add_mod_right, Nat.mod_eq_of_lt (by omega)]
    rw [BitVec.lt_def]
    by_cases hlt : a.toNat < b.toNat
    · simp only [hlt, ↓reduceIte] at hsub_val
      cases h1 : a.getLsbD 63 <;> cases h2 : b.getLsbD 63 <;> cases h3 : (a - b).getLsbD 63 <;>
        simp_all <;> omega
    · simp only [hlt, ↓reduceIte] at hsub_val
      cases h1 : a.getLsbD 63 <;> cases h2 : b.getLsbD 63 <;> cases h3 : (a - b).getLsbD 63 <;>
        simp_all <;> omega
  by_cases h : a < b
  · rw [hiff.mpr h]
    simp only [h, ↓reduceIte]
  · have hfalse : ((~~~a &&& b) ||| ((~~~a ||| b) &&& (a - b))).getLsbD 63 = false := by
      cases hval : ((~~~a &&& b) ||| ((~~~a ||| b) &&& (a - b))).getLsbD 63
      · rfl
      · exact absurd (hiff.mp hval) h
    rw [hfalse]
    simp only [h, Bool.false_eq_true, ↓reduceIte]

/-- Mirror-only lemma (`proofs/crypto/mont_fe9_kernels.mbt`, `spec_adc_carry_bit`;
    production `libs/crypto_core/limbs.mbt:189-197` uses the split-32 `adc_u64` proved
    in `silverfire_adc_u64_exact` below):
    `(((a & b) | ((a | b) & ~(a + b))) >> 63)` equals `1` iff `(a + b) < a`, else `0`. -/
theorem adc_carry_bit_u64_exact (a b : BitVec 64) :
    (((a &&& b) ||| ((a ||| b) &&& ~~~(a + b))) >>> 63) =
      if (a + b) < a then 1#64 else 0#64 := by
  rw [u64_shr63_eq_ite]
  have hiff : (((a &&& b) ||| ((a ||| b) &&& ~~~(a + b))).getLsbD 63 = true) ↔ ((a + b) < a) := by
    simp only [BitVec.getLsbD_or, BitVec.getLsbD_and, BitVec.getLsbD_not,
      show (63 : Nat) < 64 by decide, decide_true, Bool.true_and,
      Bool.or_eq_true, Bool.and_eq_true, Bool.not_eq_true']
    have ha : a.toNat < 2 ^ 64 := a.isLt
    have hb : b.toNat < 2 ^ 64 := b.isLt
    have hA := u64_getLsbD_63_iff a
    have hB := u64_getLsbD_63_iff b
    have hS := u64_getLsbD_63_iff (a + b)
    have hadd : (a + b).toNat = (a.toNat + b.toNat) % 2 ^ 64 := BitVec.toNat_add a b
    rw [u64_add_carry_iff_ge_pow64]
    by_cases hge : a.toNat + b.toNat ≥ 2 ^ 64
    · have hadd_val : (a + b).toNat = a.toNat + b.toNat - 2 ^ 64 := by omega
      clear hadd
      cases h1 : a.getLsbD 63 <;> cases h2 : b.getLsbD 63 <;> cases h3 : (a + b).getLsbD 63 <;>
        simp_all <;> omega
    · have hadd_val : (a + b).toNat = a.toNat + b.toNat := by omega
      clear hadd
      cases h1 : a.getLsbD 63 <;> cases h2 : b.getLsbD 63 <;> cases h3 : (a + b).getLsbD 63 <;>
        simp_all <;> omega
  by_cases h : (a + b) < a
  · rw [hiff.mpr h]
    simp only [h, ↓reduceIte]
  · have hfalse : ((a &&& b) ||| ((a ||| b) &&& ~~~(a + b))).getLsbD 63 = false := by
      cases hval : ((a &&& b) ||| ((a ||| b) &&& ~~~(a + b))).getLsbD 63
      · rfl
      · exact absurd (hiff.mp hval) h
    rw [hfalse]
    simp only [h, Bool.false_eq_true, ↓reduceIte]

/-- Exact bitvector verification of `libs/crypto_field/fe9.mbt:181-193` (`fe9_limbs_is_zero_mask`,
    wrapped by `fe9_secp_is_zero_mask` at `:679` and `fe9_p256_is_zero_mask` at `:787`):
    `0 - (1 ^ ((d | (0 - d)) >> 63))` equals `0xFFFFFFFFFFFFFFFF` iff `d = 0`, else `0`. -/
theorem fe9_is_zero_mask_u64_exact (d : BitVec 64) :
    (0#64 - (1#64 ^^^ ((d ||| (0#64 - d)) >>> 63))) =
      if d = 0#64 then 0xFFFFFFFFFFFFFFFF#64 else 0#64 := by
  by_cases hd : d = 0#64
  · subst hd
    decide
  · simp only [hd, ↓reduceIte]
    rw [u64_shr63_eq_ite]
    have hbit : (d ||| (0#64 - d)).getLsbD 63 = true := by
      simp only [BitVec.getLsbD_or, Bool.or_eq_true]
      have hd_lt : d.toNat < 2 ^ 64 := d.isLt
      have hd_pos : 0 < d.toNat := by
        cases h0 : d.toNat with
        | zero =>
          exfalso
          apply hd
          apply BitVec.eq_of_toNat_eq
          exact h0
        | succ k => omega
      have hneg : (0#64 - d).toNat = 2 ^ 64 - d.toNat := by
        rw [BitVec.toNat_sub]
        simp only [BitVec.toNat_ofNat, Nat.zero_mod, Nat.add_zero]
        exact Nat.mod_eq_of_lt (by omega)
      rw [u64_getLsbD_63_iff d, u64_getLsbD_63_iff (0#64 - d)]
      omega
    rw [hbit]
    decide

/-! ==========================================================================
    Section 5b: Production `adc_u64` (`libs/crypto_core/limbs.mbt:189-197`),
    29-Bit Limb Overflow Proof, and Non-Vacuity Witnesses (`03 F5/F7/F8`)
    ========================================================================== -/

private theorem nat_shl_or_eq_add (x y k : Nat) (hy : y < 2 ^ k) :
    (x <<< k) ||| y = (x <<< k) + y := by
  induction k generalizing y with
  | zero =>
    have hy0 : y = 0 := by omega
    simp [hy0]
  | succ k ih =>
    have hy' : y / 2 < 2 ^ k := by omega
    have hstep := ih (y / 2) hy'
    have hdiv : ((x <<< (k + 1)) ||| y) / 2 = (x <<< k) ||| (y / 2) := by
      apply Nat.eq_of_testBit_eq
      intro i
      simp only [Nat.testBit_div_two, Nat.testBit_or, Nat.testBit_shiftLeft]
      by_cases h : k ≤ i
      · have h1 : k + 1 ≤ i + 1 := by omega
        have h2 : i + 1 - (k + 1) = i - k := by omega
        simp [h, h1, h2]
      · have h1 : ¬ (k + 1 ≤ i + 1) := by omega
        simp [h, h1]
    have hmod : ((x <<< (k + 1)) ||| y) % 2 = y % 2 := by
      have h0 : ((x <<< (k + 1)) ||| y).testBit 0 = y.testBit 0 := by simp
      simp only [Nat.testBit_zero, decide_eq_decide] at h0
      omega
    have hsh : x <<< (k + 1) = 2 * (x <<< k) := by
      rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.pow_succ]
      rw [Nat.mul_comm (2 ^ k) 2, ← Nat.mul_assoc, Nat.mul_comm x 2, Nat.mul_assoc]
    omega

/-- Exact kernel proof of production split-32 64-bit add-with-carry (`adc_u64` at
    `libs/crypto_core/limbs.mbt:189-197`), brought directly into `SilverfireFieldBV`
    and audited in `ProofAudit` / `EcdsaProofAudit`. -/
theorem silverfire_adc_u64_exact
    (a b carry_in : BitVec 64) :
    let cin : BitVec 64 := carry_in &&& 1#64
    let mask32 : BitVec 64 := 0xFFFFFFFF#64
    let lo_sum : BitVec 64 := (a &&& mask32) + (b &&& mask32) + cin
    let hi_sum : BitVec 64 := (a >>> 32) + (b >>> 32) + (lo_sum >>> 32)
    let value : BitVec 64 := ((hi_sum &&& mask32) <<< 32) ||| (lo_sum &&& mask32)
    let carry : BitVec 64 := hi_sum >>> 32
    ((0#64 ++ a) + (0#64 ++ b) + (0#64 ++ cin) =
      (0#64 ++ value) + ((0#64 ++ carry) <<< 64)) ∧
    (carry = 0#64 ∨ carry = 1#64) := by
  intro cin mask32 lo_sum hi_sum value carry
  have ha := a.isLt
  have hb := b.isLt
  have hc := carry_in.isLt
  have hcin : cin.toNat = carry_in.toNat % 2 := by
    simp [cin, BitVec.toNat_and]
  have ham : (a &&& mask32).toNat = a.toNat % 2 ^ 32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod a.toNat 32
  have hbm : (b &&& mask32).toNat = b.toNat % 2 ^ 32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod b.toNat 32
  have hlo : lo_sum.toNat = a.toNat % 2 ^ 32 + b.toNat % 2 ^ 32 + carry_in.toNat % 2 := by
    have h1 : lo_sum.toNat = ((a &&& mask32).toNat + (b &&& mask32).toNat + cin.toNat) % 2 ^ 64 := by
      simp [lo_sum, BitVec.toNat_add]
    rw [h1, ham, hbm, hcin]; omega
  have hlom : (lo_sum &&& mask32).toNat = lo_sum.toNat % 2 ^ 32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod lo_sum.toNat 32
  have hhi : hi_sum.toNat = a.toNat / 2 ^ 32 + b.toNat / 2 ^ 32 + lo_sum.toNat / 2 ^ 32 := by
    have h1 : hi_sum.toNat = ((a >>> 32).toNat + (b >>> 32).toNat + (lo_sum >>> 32).toNat) % 2 ^ 64 := by
      simp [hi_sum, BitVec.toNat_add]
    simp only [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] at h1
    rw [h1]; omega
  have hhim : (hi_sum &&& mask32).toNat = hi_sum.toNat % 2 ^ 32 := by
    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod hi_sum.toNat 32
  have hval : value.toNat = (hi_sum.toNat % 2 ^ 32) * 2 ^ 32 + lo_sum.toNat % 2 ^ 32 := by
    have hsh : ((hi_sum &&& mask32) <<< 32).toNat = (hi_sum.toNat % 2 ^ 32) <<< 32 := by
      rw [BitVec.toNat_shiftLeft, hhim, Nat.shiftLeft_eq]
      have : (hi_sum.toNat % 2 ^ 32) * 2 ^ 32 < 2 ^ 64 := by omega
      exact Nat.mod_eq_of_lt this
    have hor : value.toNat = ((hi_sum &&& mask32) <<< 32).toNat ||| (lo_sum &&& mask32).toNat :=
      BitVec.toNat_or _ _
    rw [hor, hsh, hlom, nat_shl_or_eq_add _ _ 32 (Nat.mod_lt _ (by decide)), Nat.shiftLeft_eq]
  have hcar : carry.toNat = hi_sum.toNat / 2 ^ 32 := by
    simp [carry, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
  have hz : ∀ x : BitVec 64, (0#64 ++ x).toNat = x.toNat := by
    intro x
    rw [BitVec.toNat_append]
    simp
  constructor
  · apply BitVec.eq_of_toNat_eq
    simp only [BitVec.toNat_add, BitVec.toNat_shiftLeft, hz, Nat.shiftLeft_eq]
    rw [hcin, hval, hcar]
    omega
  · by_cases h : carry.toNat = 0
    · left; exact BitVec.eq_of_toNat_eq (by simpa using h)
    · right; exact BitVec.eq_of_toNat_eq (by simp; omega)

/-- Exact 9×29-bit limb product and 9-term sum overflow freedom matching `libs/crypto_field/fe9.mbt`
    (brought directly from `libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean`). -/
theorem silverfire_fe9_limb29_no_overflow
    (a b : BitVec 64)
    (ha : a < (1#64 <<< 29))
    (hb : b < (1#64 <<< 29)) :
    let prod : BitVec 64 := a * b
    let sum9 : BitVec 66 := 9#66 * (0#2 ++ prod)
    (prod.toNat = a.toNat * b.toNat) ∧
    (prod < (1#64 <<< 58)) ∧
    (sum9 < (1#66 <<< 64)) := by
  intro prod sum9
  have ha' : a.toNat < 2 ^ 29 := by simpa [BitVec.lt_def] using ha
  have hb' : b.toNat < 2 ^ 29 := by simpa [BitVec.lt_def] using hb
  have hmul : a.toNat * b.toNat < 2 ^ 58 := by
    have h1 := Nat.mul_lt_mul_of_lt_of_lt ha' hb'
    simpa using h1
  have hprod : prod.toNat = a.toNat * b.toNat := by
    rw [show prod = a * b from rfl, BitVec.toNat_mul]
    exact Nat.mod_eq_of_lt (by omega)
  have hz : (0#2 ++ prod).toNat = a.toNat * b.toNat := by
    rw [BitVec.toNat_append]
    simp [hprod]
  have hsum9 : sum9.toNat = 9 * (a.toNat * b.toNat) := by
    rw [show sum9 = 9#66 * (0#2 ++ prod) from rfl, BitVec.toNat_mul, hz]
    have hlt : 9 * (a.toNat * b.toNat) < 2 ^ 66 := by omega
    simpa using Nat.mod_eq_of_lt hlt
  refine ⟨hprod, ?_, ?_⟩
  · rw [BitVec.lt_def, hprod]; simp; omega
  · rw [BitVec.lt_def, hsum9]; simp; omega

/-- Non-vacuity witness instantiating `mont_redc_sound` at `p_256`, `R = 2^64`, `P256_N0_INV = 1`. -/
theorem mont_redc_sound_p256_w64_witness :
    let t := p_256 + 1
    let c := montRedcCanon p_256 W64 P256_N0_INV t
    c < p_256 ∧ (c * W64) % p_256 = t % p_256 := by
  have h := mont_redc_sound p_256 W64 P256_N0_INV (p_256 + 1)
    (by decide) (by decide) (by decide) (by decide)
  exact ⟨h.2.2.2.1, h.2.2.2.2⟩

/-- Premise-drop negative control for `secp256k1_fe9_mul_no_u64_overflow`:
    relaxing limb inputs from 30 bits to 31 bits (`2^31 - 1`) overflows `UInt64` (`≥ 2^64`). -/
theorem secp256k1_fe9_mul_drop_30bit_overflow :
    let m := 2 ^ 31 - 1
    ¬ (9 * (m * m) < 2 ^ 64) := by
  decide

/-! ==========================================================================
    Section 6: Word-for-Word 8-Pass 32-Bit CIOS Montgomery Multiplication
    (`libs/crypto_field/mont.mbt:64-188`, `C12`)
    ========================================================================== -/

/-- Exact 9-word CIOS accumulator `(t0..t7, t8)` matching `libs/crypto_field/mont.mbt:91-99`. -/
structure CiosState where
  t0 : Nat
  t1 : Nat
  t2 : Nat
  t3 : Nat
  t4 : Nat
  t5 : Nat
  t6 : Nat
  t7 : Nat
  t8 : Nat
  deriving DecidableEq, Repr

def CiosState.zero : CiosState := ⟨0, 0, 0, 0, 0, 0, 0, 0, 0⟩

/-- Low 256-bit value `l0 + l1·2^64 + l2·2^128 + l3·2^192` (`mont.mbt:159-162`). -/
def CiosState.loVal (s : CiosState) : Nat :=
  s.t0 + s.t1 * W32 + s.t2 * W32 ^ 2 + s.t3 * W32 ^ 3 +
  s.t4 * W32 ^ 4 + s.t5 * W32 ^ 5 + s.t6 * W32 ^ 6 + s.t7 * W32 ^ 7

/-- Full 257-bit+ accumulator value `t8 * 2^256 + loVal` (`mont.mbt:164`). -/
def CiosState.val (s : CiosState) : Nat :=
  s.loVal + s.t8 * R

/-- Per-pass limb width invariant (`t0..t7 < 2^32`, `t8 ≤ 1`). -/
def CiosState.limbsBounded (s : CiosState) : Prop :=
  s.t0 < W32 ∧ s.t1 < W32 ∧ s.t2 < W32 ∧ s.t3 < W32 ∧
  s.t4 < W32 ∧ s.t5 < W32 ∧ s.t6 < W32 ∧ s.t7 < W32 ∧ s.t8 ≤ 1

/-- Extract 32-bit word `j` of a 256-bit natural (`mont.mbt:73-89, 103-112`). -/
def word32 (x j : Nat) : Nat := (x / W32 ^ j) % W32

private theorem decomp_8x32 (x : Nat) (hx : x < R) :
    x = word32 x 0 + word32 x 1 * W32 + word32 x 2 * W32 ^ 2 + word32 x 3 * W32 ^ 3 +
        word32 x 4 * W32 ^ 4 + word32 x 5 * W32 ^ 5 + word32 x 6 * W32 ^ 6 +
        word32 x 7 * W32 ^ 7 := by
  unfold word32 W32 R at *
  omega

/-- Word-for-word single pass of `mont_mul_u256` (`libs/crypto_field/mont.mbt:114-156`). -/
def ciosPass (ai b m m0inv32 : Nat) (st : CiosState) : CiosState :=
  let b0 := word32 b 0; let b1 := word32 b 1; let b2 := word32 b 2; let b3 := word32 b 3
  let b4 := word32 b 4; let b5 := word32 b 5; let b6 := word32 b 6; let b7 := word32 b 7
  let m0 := word32 m 0; let m1 := word32 m 1; let m2 := word32 m 2; let m3 := word32 m 3
  let m4 := word32 m 4; let m5 := word32 m 5; let m6 := word32 m 6; let m7 := word32 m 7
  -- Multiply-accumulate pass: t += ai * b (`mont.mbt:115-134`)
  let p0 := st.t0 + ai * b0
  let p1 := st.t1 + ai * b1 + p0 / W32
  let p2 := st.t2 + ai * b2 + p1 / W32
  let p3 := st.t3 + ai * b3 + p2 / W32
  let p4 := st.t4 + ai * b4 + p3 / W32
  let p5 := st.t5 + ai * b5 + p4 / W32
  let p6 := st.t6 + ai * b6 + p5 / W32
  let p7 := st.t7 + ai * b7 + p6 / W32
  let p8 := st.t8 + p7 / W32
  let u0 := p0 % W32; let u1 := p1 % W32; let u2 := p2 % W32; let u3 := p3 % W32
  let u4 := p4 % W32; let u5 := p5 % W32; let u6 := p6 % W32; let u7 := p7 % W32
  let u8 := p8 % W32; let u9 := p8 / W32
  -- Montgomery reduction pass: (u + q * m) / 2^32 (`mont.mbt:137-156`)
  let q := (u0 * m0inv32) % W32
  let r0 := u0 + q * m0
  let r1 := u1 + q * m1 + r0 / W32
  let r2 := u2 + q * m2 + r1 / W32
  let r3 := u3 + q * m3 + r2 / W32
  let r4 := u4 + q * m4 + r3 / W32
  let r5 := u5 + q * m5 + r4 / W32
  let r6 := u6 + q * m6 + r5 / W32
  let r7 := u7 + q * m7 + r6 / W32
  let r8 := u8 + r7 / W32
  ⟨r1 % W32, r2 % W32, r3 % W32, r4 % W32, r5 % W32, r6 % W32, r7 % W32, r8 % W32, u9 + r8 / W32⟩

/-- Explicit zero-`UInt64`-overflow predicate for every intermediate of `ciosPass`. -/
def ciosPassNoOverflow (ai b m m0inv32 : Nat) (st : CiosState) : Prop :=
  let b0 := word32 b 0; let b1 := word32 b 1; let b2 := word32 b 2; let b3 := word32 b 3
  let b4 := word32 b 4; let b5 := word32 b 5; let b6 := word32 b 6; let b7 := word32 b 7
  let m0 := word32 m 0; let m1 := word32 m 1; let m2 := word32 m 2; let m3 := word32 m 3
  let m4 := word32 m 4; let m5 := word32 m 5; let m6 := word32 m 6; let m7 := word32 m 7
  let p0 := st.t0 + ai * b0
  let p1 := st.t1 + ai * b1 + p0 / W32
  let p2 := st.t2 + ai * b2 + p1 / W32
  let p3 := st.t3 + ai * b3 + p2 / W32
  let p4 := st.t4 + ai * b4 + p3 / W32
  let p5 := st.t5 + ai * b5 + p4 / W32
  let p6 := st.t6 + ai * b6 + p5 / W32
  let p7 := st.t7 + ai * b7 + p6 / W32
  let p8 := st.t8 + p7 / W32
  let u0 := p0 % W32; let u1 := p1 % W32; let u2 := p2 % W32; let u3 := p3 % W32
  let u4 := p4 % W32; let u5 := p5 % W32; let u6 := p6 % W32; let u7 := p7 % W32
  let u8 := p8 % W32
  let q := (u0 * m0inv32) % W32
  let r0 := u0 + q * m0
  let r1 := u1 + q * m1 + r0 / W32
  let r2 := u2 + q * m2 + r1 / W32
  let r3 := u3 + q * m3 + r2 / W32
  let r4 := u4 + q * m4 + r3 / W32
  let r5 := u5 + q * m5 + r4 / W32
  let r6 := u6 + q * m6 + r5 / W32
  let r7 := u7 + q * m7 + r6 / W32
  let r8 := u8 + r7 / W32
  p0 < W64 ∧ p1 < W64 ∧ p2 < W64 ∧ p3 < W64 ∧ p4 < W64 ∧ p5 < W64 ∧ p6 < W64 ∧ p7 < W64 ∧
  p8 ≤ W32 ∧
  r0 < W64 ∧ r1 < W64 ∧ r2 < W64 ∧ r3 < W64 ∧ r4 < W64 ∧ r5 < W64 ∧ r6 < W64 ∧ r7 < W64 ∧
  r8 < 2 * W32

/-- Exact 8-pass unrolled CIOS loop (`libs/crypto_field/mont.mbt:102-157`). -/
def ciosLoop (a b m m0inv32 : Nat) : CiosState :=
  let s0 := CiosState.zero
  let s1 := ciosPass (word32 a 0) b m m0inv32 s0
  let s2 := ciosPass (word32 a 1) b m m0inv32 s1
  let s3 := ciosPass (word32 a 2) b m m0inv32 s2
  let s4 := ciosPass (word32 a 3) b m m0inv32 s3
  let s5 := ciosPass (word32 a 4) b m m0inv32 s4
  let s6 := ciosPass (word32 a 5) b m m0inv32 s5
  let s7 := ciosPass (word32 a 6) b m m0inv32 s6
  ciosPass (word32 a 7) b m m0inv32 s7

/-- Exact branchless final conditional subtraction (`libs/crypto_field/mont.mbt:159-187`),
    modeling `do_sub = t8 | (1 ^ borrow)`, `mask = 0 - do_sub`, and 256-bit wrapping `l - m`. -/
def ciosFinalSub (st : CiosState) (m : Nat) : Nat :=
  let l := st.loVal
  let borrow := if l < m then 1 else 0
  let do_sub := st.t8 ||| (1 ^^^ borrow)
  let mask : BitVec 64 := 0#64 - BitVec.ofNat 64 do_sub
  if mask = 0#64 then l else (l + R - m) % R

/-- Full word-for-word Lean 4 model of `libs/crypto_field/mont.mbt:64-188` (`mont_mul_u256`). -/
def ciosMul (a b m m0inv32 : Nat) : Nat :=
  ciosFinalSub (ciosLoop a b m m0inv32) m

/-- Seeded mutant omitting `t8 |` from `do_sub` (`mont.mbt:180`: `do_sub = 1 ^ borrow`). -/
def ciosMulDropT8 (a b m m0inv32 : Nat) : Nat :=
  let st := ciosLoop a b m m0inv32
  let l := st.loVal
  let borrow := if l < m then 1 else 0
  let do_sub := 1 ^^^ borrow
  let mask : BitVec 64 := 0#64 - BitVec.ofNat 64 do_sub
  if mask = 0#64 then l else (l + R - m) % R

private theorem cios_telescope_pass1
    (w t0 t1 t2 t3 t4 t5 t6 t7 t8 a b0 b1 b2 b3 b4 b5 b6 b7
     q0 q1 q2 q3 q4 q5 q6 q7 q8 r0 r1 r2 r3 r4 r5 r6 r7 r8 : Nat)
    (hd0 : r0 + w * q0 = t0 + a * b0)
    (hd1 : r1 + w * q1 = t1 + a * b1 + q0)
    (hd2 : r2 + w * q2 = t2 + a * b2 + q1)
    (hd3 : r3 + w * q3 = t3 + a * b3 + q2)
    (hd4 : r4 + w * q4 = t4 + a * b4 + q3)
    (hd5 : r5 + w * q5 = t5 + a * b5 + q4)
    (hd6 : r6 + w * q6 = t6 + a * b6 + q5)
    (hd7 : r7 + w * q7 = t7 + a * b7 + q6)
    (hd8 : r8 + w * q8 = t8 + q7) :
    r0 + r1 * w + r2 * w ^ 2 + r3 * w ^ 3 + r4 * w ^ 4 +
    r5 * w ^ 5 + r6 * w ^ 6 + r7 * w ^ 7 + r8 * w ^ 8 + q8 * w ^ 9 =
    (t0 + t1 * w + t2 * w ^ 2 + t3 * w ^ 3 + t4 * w ^ 4 +
     t5 * w ^ 5 + t6 * w ^ 6 + t7 * w ^ 7 + t8 * w ^ 8) +
    a * (b0 + b1 * w + b2 * w ^ 2 + b3 * w ^ 3 + b4 * w ^ 4 +
         b5 * w ^ 5 + b6 * w ^ 6 + b7 * w ^ 7) := by
  apply Int.ofNat.inj
  have i0 : (r0 : Int) = (t0 : Int) + (a : Int) * (b0 : Int) - (w : Int) * (q0 : Int) := by
    have h : (r0 : Int) + (w : Int) * (q0 : Int) = (t0 : Int) + (a : Int) * (b0 : Int) := by exact_mod_cast hd0
    omega
  have i1 : (r1 : Int) = (t1 : Int) + (a : Int) * (b1 : Int) + (q0 : Int) - (w : Int) * (q1 : Int) := by
    have h : (r1 : Int) + (w : Int) * (q1 : Int) = (t1 : Int) + (a : Int) * (b1 : Int) + (q0 : Int) := by exact_mod_cast hd1
    omega
  have i2 : (r2 : Int) = (t2 : Int) + (a : Int) * (b2 : Int) + (q1 : Int) - (w : Int) * (q2 : Int) := by
    have h : (r2 : Int) + (w : Int) * (q2 : Int) = (t2 : Int) + (a : Int) * (b2 : Int) + (q1 : Int) := by exact_mod_cast hd2
    omega
  have i3 : (r3 : Int) = (t3 : Int) + (a : Int) * (b3 : Int) + (q2 : Int) - (w : Int) * (q3 : Int) := by
    have h : (r3 : Int) + (w : Int) * (q3 : Int) = (t3 : Int) + (a : Int) * (b3 : Int) + (q2 : Int) := by exact_mod_cast hd3
    omega
  have i4 : (r4 : Int) = (t4 : Int) + (a : Int) * (b4 : Int) + (q3 : Int) - (w : Int) * (q4 : Int) := by
    have h : (r4 : Int) + (w : Int) * (q4 : Int) = (t4 : Int) + (a : Int) * (b4 : Int) + (q3 : Int) := by exact_mod_cast hd4
    omega
  have i5 : (r5 : Int) = (t5 : Int) + (a : Int) * (b5 : Int) + (q4 : Int) - (w : Int) * (q5 : Int) := by
    have h : (r5 : Int) + (w : Int) * (q5 : Int) = (t5 : Int) + (a : Int) * (b5 : Int) + (q4 : Int) := by exact_mod_cast hd5
    omega
  have i6 : (r6 : Int) = (t6 : Int) + (a : Int) * (b6 : Int) + (q5 : Int) - (w : Int) * (q6 : Int) := by
    have h : (r6 : Int) + (w : Int) * (q6 : Int) = (t6 : Int) + (a : Int) * (b6 : Int) + (q5 : Int) := by exact_mod_cast hd6
    omega
  have i7 : (r7 : Int) = (t7 : Int) + (a : Int) * (b7 : Int) + (q6 : Int) - (w : Int) * (q7 : Int) := by
    have h : (r7 : Int) + (w : Int) * (q7 : Int) = (t7 : Int) + (a : Int) * (b7 : Int) + (q6 : Int) := by exact_mod_cast hd7
    omega
  have i8 : (r8 : Int) = (t8 : Int) + (q7 : Int) - (w : Int) * (q8 : Int) := by
    have h : (r8 : Int) + (w : Int) * (q8 : Int) = (t8 : Int) + (q7 : Int) := by exact_mod_cast hd8
    omega
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
  rw [i0, i1, i2, i3, i4, i5, i6, i7, i8]
  grind

private theorem cios_telescope_pass2
    (w u0 u1 u2 u3 u4 u5 u6 u7 u8 u9 q m0 m1 m2 m3 m4 m5 m6 m7
     c0 c1 c2 c3 c4 c5 c6 c7 c8 d1 d2 d3 d4 d5 d6 d7 d8 : Nat)
    (hd0 : w * c0 = u0 + q * m0)
    (hd1 : d1 + w * c1 = u1 + q * m1 + c0)
    (hd2 : d2 + w * c2 = u2 + q * m2 + c1)
    (hd3 : d3 + w * c3 = u3 + q * m3 + c2)
    (hd4 : d4 + w * c4 = u4 + q * m4 + c3)
    (hd5 : d5 + w * c5 = u5 + q * m5 + c4)
    (hd6 : d6 + w * c6 = u6 + q * m6 + c5)
    (hd7 : d7 + w * c7 = u7 + q * m7 + c6)
    (hd8 : d8 + w * c8 = u8 + c7) :
    (d1 + d2 * w + d3 * w ^ 2 + d4 * w ^ 3 + d5 * w ^ 4 + d6 * w ^ 5 +
     d7 * w ^ 6 + d8 * w ^ 7 + (u9 + c8) * w ^ 8) * w =
    (u0 + u1 * w + u2 * w ^ 2 + u3 * w ^ 3 + u4 * w ^ 4 +
     u5 * w ^ 5 + u6 * w ^ 6 + u7 * w ^ 7 + u8 * w ^ 8 + u9 * w ^ 9) +
    q * (m0 + m1 * w + m2 * w ^ 2 + m3 * w ^ 3 + m4 * w ^ 4 +
         m5 * w ^ 5 + m6 * w ^ 6 + m7 * w ^ 7) := by
  apply Int.ofNat.inj
  have i0 : (u0 : Int) = (w : Int) * (c0 : Int) - (q : Int) * (m0 : Int) := by
    have h : (w : Int) * (c0 : Int) = (u0 : Int) + (q : Int) * (m0 : Int) := by exact_mod_cast hd0
    omega
  have i1 : (d1 : Int) = (u1 : Int) + (q : Int) * (m1 : Int) + (c0 : Int) - (w : Int) * (c1 : Int) := by
    have h : (d1 : Int) + (w : Int) * (c1 : Int) = (u1 : Int) + (q : Int) * (m1 : Int) + (c0 : Int) := by exact_mod_cast hd1
    omega
  have i2 : (d2 : Int) = (u2 : Int) + (q : Int) * (m2 : Int) + (c1 : Int) - (w : Int) * (c2 : Int) := by
    have h : (d2 : Int) + (w : Int) * (c2 : Int) = (u2 : Int) + (q : Int) * (m2 : Int) + (c1 : Int) := by exact_mod_cast hd2
    omega
  have i3 : (d3 : Int) = (u3 : Int) + (q : Int) * (m3 : Int) + (c2 : Int) - (w : Int) * (c3 : Int) := by
    have h : (d3 : Int) + (w : Int) * (c3 : Int) = (u3 : Int) + (q : Int) * (m3 : Int) + (c2 : Int) := by exact_mod_cast hd3
    omega
  have i4 : (d4 : Int) = (u4 : Int) + (q : Int) * (m4 : Int) + (c3 : Int) - (w : Int) * (c4 : Int) := by
    have h : (d4 : Int) + (w : Int) * (c4 : Int) = (u4 : Int) + (q : Int) * (m4 : Int) + (c3 : Int) := by exact_mod_cast hd4
    omega
  have i5 : (d5 : Int) = (u5 : Int) + (q : Int) * (m5 : Int) + (c4 : Int) - (w : Int) * (c5 : Int) := by
    have h : (d5 : Int) + (w : Int) * (c5 : Int) = (u5 : Int) + (q : Int) * (m5 : Int) + (c4 : Int) := by exact_mod_cast hd5
    omega
  have i6 : (d6 : Int) = (u6 : Int) + (q : Int) * (m6 : Int) + (c5 : Int) - (w : Int) * (c6 : Int) := by
    have h : (d6 : Int) + (w : Int) * (c6 : Int) = (u6 : Int) + (q : Int) * (m6 : Int) + (c5 : Int) := by exact_mod_cast hd6
    omega
  have i7 : (d7 : Int) = (u7 : Int) + (q : Int) * (m7 : Int) + (c6 : Int) - (w : Int) * (c7 : Int) := by
    have h : (d7 : Int) + (w : Int) * (c7 : Int) = (u7 : Int) + (q : Int) * (m7 : Int) + (c6 : Int) := by exact_mod_cast hd7
    omega
  have i8 : (d8 : Int) = (u8 : Int) + (c7 : Int) - (w : Int) * (c8 : Int) := by
    have h : (d8 : Int) + (w : Int) * (c8 : Int) = (u8 : Int) + (c7 : Int) := by exact_mod_cast hd8
    omega
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
  rw [i0, i1, i2, i3, i4, i5, i6, i7, i8]
  grind

/-- Single-pass CIOS soundness & invariant theorem: proves exact arithmetic identity
    `st'.val * 2^32 = st.val + ai * b + q * m`, zero `UInt64` overflow in every limb,
    loop invariant `st'.val < 2 * m`, and final carry **`st'.t8 ≤ 1`**. -/
theorem ciosPass_spec (ai b m m0inv32 : Nat) (st : CiosState)
    (hai : ai < W32) (hb : b < m) (hm_pos : 0 < m) (hm_lt : m < R)
    (hinv : (m0inv32 * m + 1) % W32 = 0)
    (hst_b : st.limbsBounded) (hst_v : st.val < 2 * m) :
    let st' := ciosPass ai b m m0inv32 st
    let u0 := (st.t0 + ai * word32 b 0) % W32
    let q := (u0 * m0inv32) % W32
    st'.val * W32 = st.val + ai * b + q * m ∧
    st'.val < 2 * m ∧
    st'.limbsBounded ∧
    ciosPassNoOverflow ai b m m0inv32 st := by
  intro st' u0 q
  have hW32pos : 0 < W32 := by decide
  have hW64_eq : W64 = W32 * W32 := by decide
  have hb_lt : b < R := by omega
  have hb_dec := decomp_8x32 b hb_lt
  have hm_dec := decomp_8x32 m hm_lt
  have hword_lt : ∀ x j, word32 x j < W32 := fun x j => Nat.mod_lt _ hW32pos
  have hb0 := hword_lt b 0; have hb1 := hword_lt b 1; have hb2 := hword_lt b 2; have hb3 := hword_lt b 3
  have hb4 := hword_lt b 4; have hb5 := hword_lt b 5; have hb6 := hword_lt b 6; have hb7 := hword_lt b 7
  have hm0 := hword_lt m 0; have hm1 := hword_lt m 1; have hm2 := hword_lt m 2; have hm3 := hword_lt m 3
  have hm4 := hword_lt m 4; have hm5 := hword_lt m 5; have hm6 := hword_lt m 6; have hm7 := hword_lt m 7
  rcases hst_b with ⟨ht0, ht1, ht2, ht3, ht4, ht5, ht6, ht7, ht8⟩
  have div_lt_W32 : ∀ x : Nat, x ≤ W64 - 1 → x / W32 < W32 := fun x hx =>
    Nat.div_lt_of_lt_mul (by unfold W32 W64 at *; omega)
  let p0 := st.t0 + ai * word32 b 0
  let p1 := st.t1 + ai * word32 b 1 + p0 / W32
  let p2 := st.t2 + ai * word32 b 2 + p1 / W32
  let p3 := st.t3 + ai * word32 b 3 + p2 / W32
  let p4 := st.t4 + ai * word32 b 4 + p3 / W32
  let p5 := st.t5 + ai * word32 b 5 + p4 / W32
  let p6 := st.t6 + ai * word32 b 6 + p5 / W32
  let p7 := st.t7 + ai * word32 b 7 + p6 / W32
  let p8 := st.t8 + p7 / W32
  have hp0 : p0 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t0 ai (word32 b 0) 0 ht0 hai hb0 hW32pos
  have hp1 : p1 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t1 ai (word32 b 1) (p0 / W32) ht1 hai hb1 (div_lt_W32 p0 hp0)
  have hp2 : p2 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t2 ai (word32 b 2) (p1 / W32) ht2 hai hb2 (div_lt_W32 p1 hp1)
  have hp3 : p3 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t3 ai (word32 b 3) (p2 / W32) ht3 hai hb3 (div_lt_W32 p2 hp2)
  have hp4 : p4 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t4 ai (word32 b 4) (p3 / W32) ht4 hai hb4 (div_lt_W32 p3 hp3)
  have hp5 : p5 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t5 ai (word32 b 5) (p4 / W32) ht5 hai hb5 (div_lt_W32 p4 hp4)
  have hp6 : p6 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t6 ai (word32 b 6) (p5 / W32) ht6 hai hb6 (div_lt_W32 p5 hp5)
  have hp7 : p7 ≤ W64 - 1 := mont_cios_mac32_tight_bound st.t7 ai (word32 b 7) (p6 / W32) ht7 hai hb7 (div_lt_W32 p6 hp6)
  have hp7_div : p7 / W32 < W32 := div_lt_W32 p7 hp7
  have hp8 : p8 ≤ W32 := by dsimp only [p8]; omega
  let u1 := p1 % W32; let u2 := p2 % W32; let u3 := p3 % W32; let u4 := p4 % W32
  let u5 := p5 % W32; let u6 := p6 % W32; let u7 := p7 % W32; let u8 := p8 % W32; let u9 := p8 / W32
  have hq_lt : q < W32 := Nat.mod_lt _ hW32pos
  let r0 := u0 + q * word32 m 0
  let r1 := u1 + q * word32 m 1 + r0 / W32
  let r2 := u2 + q * word32 m 2 + r1 / W32
  let r3 := u3 + q * word32 m 3 + r2 / W32
  let r4 := u4 + q * word32 m 4 + r3 / W32
  let r5 := u5 + q * word32 m 5 + r4 / W32
  let r6 := u6 + q * word32 m 6 + r5 / W32
  let r7 := u7 + q * word32 m 7 + r6 / W32
  let r8 := u8 + r7 / W32
  have hr0 : r0 ≤ W64 - 1 := mont_cios_mac32_tight_bound u0 q (word32 m 0) 0 (Nat.mod_lt _ hW32pos) hq_lt hm0 hW32pos
  have hr1 : r1 ≤ W64 - 1 := mont_cios_mac32_tight_bound u1 q (word32 m 1) (r0 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm1 (div_lt_W32 r0 hr0)
  have hr2 : r2 ≤ W64 - 1 := mont_cios_mac32_tight_bound u2 q (word32 m 2) (r1 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm2 (div_lt_W32 r1 hr1)
  have hr3 : r3 ≤ W64 - 1 := mont_cios_mac32_tight_bound u3 q (word32 m 3) (r2 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm3 (div_lt_W32 r2 hr2)
  have hr4 : r4 ≤ W64 - 1 := mont_cios_mac32_tight_bound u4 q (word32 m 4) (r3 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm4 (div_lt_W32 r3 hr3)
  have hr5 : r5 ≤ W64 - 1 := mont_cios_mac32_tight_bound u5 q (word32 m 5) (r4 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm5 (div_lt_W32 r4 hr4)
  have hr6 : r6 ≤ W64 - 1 := mont_cios_mac32_tight_bound u6 q (word32 m 6) (r5 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm6 (div_lt_W32 r5 hr5)
  have hr7 : r7 ≤ W64 - 1 := mont_cios_mac32_tight_bound u7 q (word32 m 7) (r6 / W32) (Nat.mod_lt _ hW32pos) hq_lt hm7 (div_lt_W32 r6 hr6)
  have hr7_div : r7 / W32 < W32 := div_lt_W32 r7 hr7
  have hr8 : r8 < 2 * W32 := by
    have hu8 : u8 < W32 := Nat.mod_lt _ hW32pos
    dsimp only [r8]; omega
  -- Exact divisibility: r0 % W32 = 0
  have hr0_mod : r0 % W32 = 0 := by
    have hm0_eq : word32 m 0 = m % W32 := by unfold word32; simp
    have hinv0 : (m0inv32 * word32 m 0 + 1) % W32 = 0 := by
      rw [hm0_eq, Nat.add_mod, Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod, ← Nat.add_mod]
      exact hinv
    have hqm : (q * word32 m 0) % W32 = (u0 * (m0inv32 * word32 m 0)) % W32 := by
      dsimp only [q]
      rw [Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod, Nat.mul_assoc]
    have hr0_step : r0 % W32 = (u0 + u0 * (m0inv32 * word32 m 0)) % W32 := by
      dsimp only [r0]
      rw [Nat.add_mod, hqm, ← Nat.add_mod]
    rw [hr0_step]
    have hfac : u0 + u0 * (m0inv32 * word32 m 0) = u0 * (m0inv32 * word32 m 0 + 1) := by
      rw [Nat.mul_add, Nat.mul_one, Nat.add_comm]
    rw [hfac, Nat.mul_mod, hinv0, Nat.mul_zero, Nat.zero_mod]
  have hR8 : R = W32 ^ 8 := by unfold R W32; rw [← Nat.pow_mul]
  -- Telescoping pass 1: ∑ u_j W32^j = st.val + ai * b
  have hu_sum :
      u0 + u1 * W32 + u2 * W32 ^ 2 + u3 * W32 ^ 3 + u4 * W32 ^ 4 +
      u5 * W32 ^ 5 + u6 * W32 ^ 6 + u7 * W32 ^ 7 + u8 * W32 ^ 8 + u9 * W32 ^ 9 =
      st.val + ai * b := by
    unfold CiosState.val CiosState.loVal
    rw [hR8, hb_dec]
    exact cios_telescope_pass1 W32 st.t0 st.t1 st.t2 st.t3 st.t4 st.t5 st.t6 st.t7 st.t8
      ai (word32 b 0) (word32 b 1) (word32 b 2) (word32 b 3) (word32 b 4) (word32 b 5) (word32 b 6) (word32 b 7)
      (p0 / W32) (p1 / W32) (p2 / W32) (p3 / W32) (p4 / W32) (p5 / W32) (p6 / W32) (p7 / W32) (p8 / W32)
      (p0 % W32) (p1 % W32) (p2 % W32) (p3 % W32) (p4 % W32) (p5 % W32) (p6 % W32) (p7 % W32) (p8 % W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p0 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p1 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p2 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p3 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p4 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p5 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p6 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p7 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod p8 W32)
  -- Telescoping pass 2: st'.val * W32 = (∑ u_j W32^j) + q * m
  have hval_eq : st'.val * W32 = st.val + ai * b + q * m := by
    rw [← hu_sum]
    change (r1 % W32 + (r2 % W32) * W32 + (r3 % W32) * W32 ^ 2 + (r4 % W32) * W32 ^ 3 +
            (r5 % W32) * W32 ^ 4 + (r6 % W32) * W32 ^ 5 + (r7 % W32) * W32 ^ 6 +
            (r8 % W32) * W32 ^ 7 + (u9 + r8 / W32) * R) * W32 = _
    rw [hR8, hm_dec]
    have hd0 : W32 * (r0 / W32) = r0 := by
      have h := Nat.div_add_mod r0 W32
      rw [hr0_mod, Nat.add_zero] at h; exact h
    exact cios_telescope_pass2 W32 u0 u1 u2 u3 u4 u5 u6 u7 u8 u9
      q (word32 m 0) (word32 m 1) (word32 m 2) (word32 m 3) (word32 m 4) (word32 m 5) (word32 m 6) (word32 m 7)
      (r0 / W32) (r1 / W32) (r2 / W32) (r3 / W32) (r4 / W32) (r5 / W32) (r6 / W32) (r7 / W32) (r8 / W32)
      (r1 % W32) (r2 % W32) (r3 % W32) (r4 % W32) (r5 % W32) (r6 % W32) (r7 % W32) (r8 % W32)
      hd0
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r1 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r2 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r3 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r4 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r5 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r6 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r7 W32)
      (by rw [Nat.add_comm]; exact Nat.div_add_mod r8 W32)
  -- Invariant preservation: st'.val < 2 * m, hence st'.t8 ≤ 1!
  have hlt_2m : st'.val < 2 * m := by
    have haib : ai * b ≤ (W32 - 1) * (m - 1) := Nat.mul_le_mul (by omega) (by omega)
    have hqm : q * m ≤ (W32 - 1) * m := Nat.mul_le_mul (by omega) (Nat.le_refl m)
    have hsum_lt : st.val + ai * b + q * m < (2 * m) * W32 := by
      have h1 : (W32 - 1) * (m - 1) + (W32 - 1) * m + (2 * m - 1) + W32 = (2 * m) * W32 := by
        apply Int.ofNat.inj
        have hW : (1 : Nat) ≤ W32 := by decide
        have hm1 : (1 : Nat) ≤ m := by omega
        have h2m1 : (1 : Nat) ≤ 2 * m := by omega
        simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul,
          Int.natCast_sub hW, Int.natCast_sub hm1, Int.natCast_sub h2m1]
        grind
      omega
    have htot : st'.val * W32 < (2 * m) * W32 := by rw [hval_eq]; exact hsum_lt
    exact Nat.lt_of_mul_lt_mul_right htot
  have ht8' : st'.t8 ≤ 1 := by
    have : st'.t8 * R ≤ st'.val := by unfold CiosState.val; omega
    have : st'.t8 * R < 2 * R := by omega
    have hRpos : 0 < R := by decide
    have : st'.t8 < 2 := Nat.lt_of_mul_lt_mul_right this
    omega
  have hst'_b : st'.limbsBounded := by
    refine ⟨Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos,
            Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos, Nat.mod_lt _ hW32pos,
            ht8'⟩
  have hnoov : ciosPassNoOverflow ai b m m0inv32 st := by
    unfold ciosPassNoOverflow
    have hW64 : W64 - 1 < W64 := by decide
    exact ⟨Nat.lt_of_le_of_lt hp0 hW64, Nat.lt_of_le_of_lt hp1 hW64, Nat.lt_of_le_of_lt hp2 hW64,
           Nat.lt_of_le_of_lt hp3 hW64, Nat.lt_of_le_of_lt hp4 hW64, Nat.lt_of_le_of_lt hp5 hW64,
           Nat.lt_of_le_of_lt hp6 hW64, Nat.lt_of_le_of_lt hp7 hW64, hp8,
           Nat.lt_of_le_of_lt hr0 hW64, Nat.lt_of_le_of_lt hr1 hW64, Nat.lt_of_le_of_lt hr2 hW64,
           Nat.lt_of_le_of_lt hr3 hW64, Nat.lt_of_le_of_lt hr4 hW64, Nat.lt_of_le_of_lt hr5 hW64,
           Nat.lt_of_le_of_lt hr6 hW64, Nat.lt_of_le_of_lt hr7 hW64, hr8⟩
  exact ⟨hval_eq, hlt_2m, hst'_b, hnoov⟩

private theorem ciosPass_cong (ai b m m0inv32 : Nat) (st : CiosState)
    (hai : ai < W32) (hb : b < m) (hm_pos : 0 < m) (hm_lt : m < R)
    (hinv : (m0inv32 * m + 1) % W32 = 0)
    (hst_b : st.limbsBounded) (hst_v : st.val < 2 * m) :
    ((ciosPass ai b m m0inv32 st).val * W32) % m = (st.val + ai * b) % m := by
  have h := (ciosPass_spec ai b m m0inv32 st hai hb hm_pos hm_lt hinv hst_b hst_v).1
  rw [h, Nat.add_mul_mod_self_right]

private theorem cios_mod_step (m W k s_next s_prev term tail : Nat)
    (h : (s_next * W) % m = (s_prev + term) % m) :
    (s_next * W ^ (k + 1) + tail) % m = (s_prev * W ^ k + (term * W ^ k + tail)) % m := by
  have h1 : s_next * W ^ (k + 1) = (s_next * W) * W ^ k := by
    rw [Nat.pow_succ, Nat.mul_comm (W ^ k) W, Nat.mul_assoc]
  rw [h1, Nat.add_mod, Nat.mul_mod (s_next * W), h, ← Nat.mul_mod, ← Nat.add_mod,
      Nat.add_mul, Nat.add_assoc]

private theorem cios_telescope_mod (W m b a0 a1 a2 a3 a4 a5 a6 a7 s0 s1 s2 s3 s4 s5 s6 s7 s8 : Nat)
    (hs0 : s0 = 0)
    (h1 : (s1 * W) % m = (s0 + a0 * b) % m)
    (h2 : (s2 * W) % m = (s1 + a1 * b) % m)
    (h3 : (s3 * W) % m = (s2 + a2 * b) % m)
    (h4 : (s4 * W) % m = (s3 + a3 * b) % m)
    (h5 : (s5 * W) % m = (s4 + a4 * b) % m)
    (h6 : (s6 * W) % m = (s5 + a5 * b) % m)
    (h7 : (s7 * W) % m = (s6 + a6 * b) % m)
    (h8 : (s8 * W) % m = (s7 + a7 * b) % m) :
    (s8 * W ^ 8) % m =
      ((a0 + a1 * W + a2 * W ^ 2 + a3 * W ^ 3 + a4 * W ^ 4 +
        a5 * W ^ 5 + a6 * W ^ 6 + a7 * W ^ 7) * b) % m := by
  have g :=
    (show (s8 * W ^ 8) % m = (s8 * W ^ 8 + 0) % m by rw [Nat.add_zero]).trans
    ((cios_mod_step m W 7 s8 s7 (a7 * b) 0 h8).trans
    ((cios_mod_step m W 6 s7 s6 (a6 * b) _ h7).trans
    ((cios_mod_step m W 5 s6 s5 (a5 * b) _ h6).trans
    ((cios_mod_step m W 4 s5 s4 (a4 * b) _ h5).trans
    ((cios_mod_step m W 3 s4 s3 (a3 * b) _ h4).trans
    ((cios_mod_step m W 2 s3 s2 (a2 * b) _ h3).trans
    ((cios_mod_step m W 1 s2 s1 (a1 * b) _ h2).trans
    (cios_mod_step m W 0 s1 s0 (a0 * b) _ h1))))))))
  rw [g, hs0, Nat.zero_mul, Nat.zero_add]
  congr 1
  apply Int.ofNat.inj
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow, Int.natCast_zero]
  grind

/-- **C12 Main CIOS Soundness Theorem (`ciosMul_sound`):**
    For ANY odd modulus `0 < m < 2^256`, any `m0inv32 < 2^32` satisfying
    `(m0inv32 * m + 1) % 2^32 = 0`, and any canonical inputs `a < m`, `b < m`:
    1. After all 8 passes of `ciosLoop`, `st.val < 2 * m` and **`st.t8 ≤ 1`**;
    2. The branchless conditional-subtraction mask at `mont.mbt:180-181`,
       `mask = 0 - (t8 | (1 ^ borrow))`, is GUARANTEED to lie in `{0#64, 0xFFFFFFFFFFFFFFFF#64}`
       (discharging `ct_select_u64_xor`'s mask precondition!);
    3. `ciosMul a b m m0inv32 < m`;
    4. `(ciosMul a b m m0inv32 * 2^256) % m = (a * b) % m`. -/
theorem ciosMul_sound (a b m m0inv32 : Nat)
    (ha : a < m) (hb : b < m) (hm_pos : 0 < m) (hm_lt : m < R)
    (hinv : (m0inv32 * m + 1) % W32 = 0) :
    let st := ciosLoop a b m m0inv32
    let borrow := if st.loVal < m then 1 else 0
    let mask : BitVec 64 := 0#64 - BitVec.ofNat 64 (st.t8 ||| (1 ^^^ borrow))
    st.val < 2 * m ∧
    st.t8 ≤ 1 ∧
    (mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64) ∧
    ciosMul a b m m0inv32 < m ∧
    (ciosMul a b m m0inv32 * R) % m = (a * b) % m := by
  intro st borrow mask
  have hW32pos : 0 < W32 := by decide
  have hw : ∀ j, word32 a j < W32 := fun j => Nat.mod_lt _ hW32pos
  have ha_dec := decomp_8x32 a (by omega)
  let s0 := CiosState.zero
  have hs0_b : s0.limbsBounded := by
    refine ⟨hW32pos, hW32pos, hW32pos, hW32pos, hW32pos, hW32pos, hW32pos, hW32pos, by change 0 ≤ 1; omega⟩
  have hs0_v : s0.val < 2 * m := by
    have h0 : s0.val = 0 := by decide
    omega
  let s1 := ciosPass (word32 a 0) b m m0inv32 s0
  have h1 := ciosPass_spec (word32 a 0) b m m0inv32 s0 (hw 0) hb hm_pos hm_lt hinv hs0_b hs0_v
  let s2 := ciosPass (word32 a 1) b m m0inv32 s1
  have h2 := ciosPass_spec (word32 a 1) b m m0inv32 s1 (hw 1) hb hm_pos hm_lt hinv h1.2.2.1 h1.2.1
  let s3 := ciosPass (word32 a 2) b m m0inv32 s2
  have h3 := ciosPass_spec (word32 a 2) b m m0inv32 s2 (hw 2) hb hm_pos hm_lt hinv h2.2.2.1 h2.2.1
  let s4 := ciosPass (word32 a 3) b m m0inv32 s3
  have h4 := ciosPass_spec (word32 a 3) b m m0inv32 s3 (hw 3) hb hm_pos hm_lt hinv h3.2.2.1 h3.2.1
  let s5 := ciosPass (word32 a 4) b m m0inv32 s4
  have h5 := ciosPass_spec (word32 a 4) b m m0inv32 s4 (hw 4) hb hm_pos hm_lt hinv h4.2.2.1 h4.2.1
  let s6 := ciosPass (word32 a 5) b m m0inv32 s5
  have h6 := ciosPass_spec (word32 a 5) b m m0inv32 s5 (hw 5) hb hm_pos hm_lt hinv h5.2.2.1 h5.2.1
  let s7 := ciosPass (word32 a 6) b m m0inv32 s6
  have h7 := ciosPass_spec (word32 a 6) b m m0inv32 s6 (hw 6) hb hm_pos hm_lt hinv h6.2.2.1 h6.2.1
  have h8 := ciosPass_spec (word32 a 7) b m m0inv32 s7 (hw 7) hb hm_pos hm_lt hinv h7.2.2.1 h7.2.1
  have hst_lt : st.val < 2 * m := h8.2.1
  have hst_b : st.limbsBounded := h8.2.2.1
  have ht8 : st.t8 ≤ 1 := hst_b.2.2.2.2.2.2.2.2
  have hlo_lt : st.loVal < R := by
    rcases hst_b with ⟨c0, c1, c2, c3, c4, c5, c6, c7, _⟩
    unfold CiosState.loVal W32 R at *; omega
  -- Chain modular congruences across all 8 passes: st.val * 2^256 ≡ a * b (mod m)
  have hcong8 : (st.val * R) % m = (a * b) % m := by
    have hR8 : R = W32 ^ 8 := by unfold R W32; rw [← Nat.pow_mul]
    have hc1 := ciosPass_cong (word32 a 0) b m m0inv32 s0 (hw 0) hb hm_pos hm_lt hinv hs0_b hs0_v
    have hc2 := ciosPass_cong (word32 a 1) b m m0inv32 s1 (hw 1) hb hm_pos hm_lt hinv h1.2.2.1 h1.2.1
    have hc3 := ciosPass_cong (word32 a 2) b m m0inv32 s2 (hw 2) hb hm_pos hm_lt hinv h2.2.2.1 h2.2.1
    have hc4 := ciosPass_cong (word32 a 3) b m m0inv32 s3 (hw 3) hb hm_pos hm_lt hinv h3.2.2.1 h3.2.1
    have hc5 := ciosPass_cong (word32 a 4) b m m0inv32 s4 (hw 4) hb hm_pos hm_lt hinv h4.2.2.1 h4.2.1
    have hc6 := ciosPass_cong (word32 a 5) b m m0inv32 s5 (hw 5) hb hm_pos hm_lt hinv h5.2.2.1 h5.2.1
    have hc7 := ciosPass_cong (word32 a 6) b m m0inv32 s6 (hw 6) hb hm_pos hm_lt hinv h6.2.2.1 h6.2.1
    have hc8 := ciosPass_cong (word32 a 7) b m m0inv32 s7 (hw 7) hb hm_pos hm_lt hinv h7.2.2.1 h7.2.1
    have hs0z : s0.val = 0 := by decide
    have htel := cios_telescope_mod W32 m b
      (word32 a 0) (word32 a 1) (word32 a 2) (word32 a 3)
      (word32 a 4) (word32 a 5) (word32 a 6) (word32 a 7)
      s0.val s1.val s2.val s3.val s4.val s5.val s6.val s7.val st.val
      hs0z hc1 hc2 hc3 hc4 hc5 hc6 hc7 hc8
    rw [hR8, htel, ← ha_dec]
  -- Analyze final conditional subtraction (`mont.mbt:164-187`) using t8 ≤ 1!
  have hmask_valid : mask = 0#64 ∨ mask = 0xFFFFFFFFFFFFFFFF#64 := by
    dsimp only [mask, borrow]
    have ht8_cases : st.t8 = 0 ∨ st.t8 = 1 := by omega
    by_cases hlt : st.loVal < m
    · simp only [hlt, ↓reduceIte]
      rcases ht8_cases with h0 | h1
      · left; rw [h0]; decide
      · right; rw [h1]; decide
    · simp only [hlt, ↓reduceIte]
      rcases ht8_cases with h0 | h1
      · right; rw [h0]; decide
      · right; rw [h1]; decide
  have hfinal_eq : ciosMul a b m m0inv32 = if st.val ≥ m then st.val - m else st.val := by
    change ciosFinalSub st m = if st.val ≥ m then st.val - m else st.val
    unfold ciosFinalSub
    dsimp only
    have ht8_cases : st.t8 = 0 ∨ st.t8 = 1 := by omega
    by_cases hlt : st.loVal < m
    · simp only [hlt, ↓reduceIte]
      rcases ht8_cases with h0 | h1
      · have hval_eq : st.val = st.loVal := by unfold CiosState.val; rw [h0]; omega
        have hval_lt : ¬ (st.val ≥ m) := by omega
        have hm0 : (0#64 - BitVec.ofNat 64 (0 ||| (1 ^^^ 1))) = 0#64 := by decide
        rw [h0, hm0]
        simp only [↓reduceIte, hval_lt]
        exact hval_eq.symm
      · have hval_eq : st.val = st.loVal + R := by unfold CiosState.val; rw [h1]; omega
        have hval_ge : st.val ≥ m := by omega
        have hm1 : (0#64 - BitVec.ofNat 64 (1 ||| (1 ^^^ 1))) ≠ 0#64 := by decide
        rw [h1]
        simp only [hm1, ↓reduceIte, hval_ge]
        have hsub : st.loVal + R - m < R := by omega
        rw [Nat.mod_eq_of_lt hsub, hval_eq]
    · simp only [hlt, ↓reduceIte]
      have ht8_zero : st.t8 = 0 := by
        rcases ht8_cases with h0 | h1
        · exact h0
        · exfalso; have hval_eq : st.val = st.loVal + R := by unfold CiosState.val; rw [h1]; omega
          omega
      have hval_eq : st.val = st.loVal := by unfold CiosState.val; rw [ht8_zero]; omega
      have hval_ge : st.val ≥ m := by omega
      have hm1 : (0#64 - BitVec.ofNat 64 (0 ||| (1 ^^^ 0))) ≠ 0#64 := by decide
      rw [ht8_zero]
      simp only [hm1, ↓reduceIte, hval_ge]
      have heq : st.loVal + R - m = (st.loVal - m) + R := by omega
      rw [heq, Nat.add_mod_right, Nat.mod_eq_of_lt (by omega), hval_eq]
  have hres_lt : ciosMul a b m m0inv32 < m := by
    rw [hfinal_eq]; split <;> omega
  have hres_cong : (ciosMul a b m m0inv32 * R) % m = (a * b) % m := by
    rw [hfinal_eq]
    split
    · rename_i hge
      have hsub_add : (st.val - m) * R + R * m = st.val * R := by
        calc (st.val - m) * R + R * m = (st.val - m) * R + m * R := by rw [Nat.mul_comm R m]
          _ = (st.val - m + m) * R := by rw [← Nat.add_mul]
          _ = st.val * R := by rw [Nat.sub_add_cancel hge]
      rw [← hcong8, ← hsub_add, Nat.add_mul_mod_self_right]
    · exact hcong8
  exact ⟨hst_lt, ht8, hmask_valid, hres_lt, hres_cong⟩

/-- **C12 Corollary (`ciosMul_p_k1_sound`):** 8×32 CIOS soundness at `secp256k1` base prime `p_k1`. -/
theorem ciosMul_p_k1_sound (a b : Nat) (ha : a < p_k1) (hb : b < p_k1) :
    (ciosLoop a b p_k1 PK1_N0_INV32).val < 2 * p_k1 ∧
    (ciosLoop a b p_k1 PK1_N0_INV32).t8 ≤ 1 ∧
    ciosMul a b p_k1 PK1_N0_INV32 < p_k1 ∧
    (ciosMul a b p_k1 PK1_N0_INV32 * R) % p_k1 = (a * b) % p_k1 := by
  have h := ciosMul_sound a b p_k1 PK1_N0_INV32 ha hb (by decide) (by decide) (by decide)
  exact ⟨h.1, h.2.1, h.2.2.2.1, h.2.2.2.2⟩

/-- **C12 Corollary (`ciosMul_n_k1_sound`):** 8×32 CIOS soundness at `secp256k1` scalar order `n_k1`. -/
theorem ciosMul_n_k1_sound (a b : Nat) (ha : a < n_k1) (hb : b < n_k1) :
    (ciosLoop a b n_k1 NK1_N0_INV32).val < 2 * n_k1 ∧
    (ciosLoop a b n_k1 NK1_N0_INV32).t8 ≤ 1 ∧
    ciosMul a b n_k1 NK1_N0_INV32 < n_k1 ∧
    (ciosMul a b n_k1 NK1_N0_INV32 * R) % n_k1 = (a * b) % n_k1 := by
  have h := ciosMul_sound a b n_k1 NK1_N0_INV32 ha hb (by decide) (by decide) (by decide)
  exact ⟨h.1, h.2.1, h.2.2.2.1, h.2.2.2.2⟩

/-- **C12 Corollary (`ciosMul_p_256_sound`):** 8×32 CIOS soundness at `NIST P-256` base prime `p_256`. -/
theorem ciosMul_p_256_sound (a b : Nat) (ha : a < p_256) (hb : b < p_256) :
    (ciosLoop a b p_256 (P256_N0_INV % W32)).val < 2 * p_256 ∧
    (ciosLoop a b p_256 (P256_N0_INV % W32)).t8 ≤ 1 ∧
    ciosMul a b p_256 (P256_N0_INV % W32) < p_256 ∧
    (ciosMul a b p_256 (P256_N0_INV % W32) * R) % p_256 = (a * b) % p_256 := by
  have h := ciosMul_sound a b p_256 (P256_N0_INV % W32) ha hb (by decide) (by decide) (by decide)
  exact ⟨h.1, h.2.1, h.2.2.2.1, h.2.2.2.2⟩

/-- **C12 Corollary (`ciosMul_n_256_sound`):** 8×32 CIOS soundness at `NIST P-256` scalar order `n_256`. -/
theorem ciosMul_n_256_sound (a b : Nat) (ha : a < n_256) (hb : b < n_256) :
    (ciosLoop a b n_256 (N256_N0_INV % W32)).val < 2 * n_256 ∧
    (ciosLoop a b n_256 (N256_N0_INV % W32)).t8 ≤ 1 ∧
    ciosMul a b n_256 (N256_N0_INV % W32) < n_256 ∧
    (ciosMul a b n_256 (N256_N0_INV % W32) * R) % n_256 = (a * b) % n_256 := by
  have h := ciosMul_sound a b n_256 (N256_N0_INV % W32) ha hb (by decide) (by decide) (by decide)
  exact ⟨h.1, h.2.1, h.2.2.2.1, h.2.2.2.2⟩

/-- **C12 Negative Control (`ciosMul_drop_t8_fails`):**
    Dropping `t8` from `do_sub` (`mont.mbt:180`) FAILS at real `p_256` on `(p_256 - 1, p_256 - 2)`:
    `ciosLoop` produces `t8 = 1` with `loVal < p_256`, `ciosMul` computes the exact Montgomery
    product, and `ciosMulDropT8` produces the WRONG residue mod `p_256`! -/
theorem ciosMul_drop_t8_fails :
    let a := p_256 - 1
    let b := p_256 - 2
    let inv32 := P256_N0_INV % W32
    a < p_256 ∧ b < p_256 ∧
    (ciosLoop a b p_256 inv32).t8 = 1 ∧
    (ciosMul a b p_256 inv32 * R) % p_256 = (a * b) % p_256 ∧
    (ciosMulDropT8 a b p_256 inv32 * R) % p_256 ≠ (a * b) % p_256 := by
  decide

/-! ==========================================================================
    Section 7: Word-for-Word `fe9_secp_reduce_d17` (`fe9.mbt:837-987`) and
    `fe9_p256_reduce_d17` (`fe9.mbt:1588-1771`) Limb-Level Reduction Proofs (`C12`)
    ========================================================================== -/

def B29 : Nat := 2 ^ 29
def B24 : Nat := 2 ^ 24

/-- Value of a 9-limb `9×29`-bit `Fe9` representation (`libs/crypto_field/fe9.mbt`). -/
def fe9TupleVal (l : Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat) : Nat :=
  let (l0, l1, l2, l3, l4, l5, l6, l7, l8) := l
  l0 + l1 * B29 + l2 * B29 ^ 2 + l3 * B29 ^ 3 + l4 * B29 ^ 4 +
  l5 * B29 ^ 5 + l6 * B29 ^ 6 + l7 * B29 ^ 7 + l8 * B29 ^ 8

/-- Canonical limb-width invariant for `Fe9` (`l0..l7 < 2^29`, `l8 < 2^24`). -/
def fe9CanonLimbs (l : Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat) : Prop :=
  let (l0, l1, l2, l3, l4, l5, l6, l7, l8) := l
  l0 < B29 ∧ l1 < B29 ∧ l2 < B29 ∧ l3 < B29 ∧ l4 < B29 ∧ l5 < B29 ∧ l6 < B29 ∧ l7 < B29 ∧
  l8 < B24

/-- Exact 17-column schoolbook value `∑_{i=0}^{16} d_i * (2^29)^i`. -/
def d17Val (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat) : Nat :=
  d0 + d1 * B29 + d2 * B29 ^ 2 + d3 * B29 ^ 3 + d4 * B29 ^ 4 +
  d5 * B29 ^ 5 + d6 * B29 ^ 6 + d7 * B29 ^ 7 + d8 * B29 ^ 8 +
  d9 * B29 ^ 9 + d10 * B29 ^ 10 + d11 * B29 ^ 11 + d12 * B29 ^ 12 +
  d13 * B29 ^ 13 + d14 * B29 ^ 14 + d15 * B29 ^ 15 + d16 * B29 ^ 16

/-- Single 29-bit limb split `(x & 0x1FFFFFFF, x >> 29)`. -/
def carry29 (x : Nat) : Nat × Nat := (x % B29, x / B29)

/-- Single 24-bit top-limb split `(x & 0xFFFFFF, x >> 24)`. -/
def carry24 (x : Nat) : Nat × Nat := (x % B24, x / B24)

private theorem carry29_spec {x r c : Nat} (h : carry29 x = (r, c)) :
    r < B29 ∧ r + B29 * c = x := by
  have hr : r = x % B29 := (Prod.mk.inj h).1.symm
  have hc : c = x / B29 := (Prod.mk.inj h).2.symm
  rw [hr, hc, Nat.add_comm]
  exact ⟨Nat.mod_lt x (by decide), Nat.div_add_mod x B29⟩

private theorem carry24_spec {x r c : Nat} (h : carry24 x = (r, c)) :
    r < B24 ∧ r + B24 * c = x := by
  have hr : r = x % B24 := (Prod.mk.inj h).1.symm
  have hc : c = x / B24 := (Prod.mk.inj h).2.symm
  rw [hr, hc, Nat.add_comm]
  exact ⟨Nat.mod_lt x (by decide), Nat.div_add_mod x B24⟩

private theorem int_eq_sub_of_add_eq {a b c : Int} (h : a + b = c) : a = c - b := by omega

/-- Stage 1 carry propagation shared by `fe9_secp_reduce_d17` (`fe9.mbt:905-938`)
    and `fe9_p256_reduce_d17` (`fe9.mbt:1609-1642`): normalizes 17 schoolbook limbs
    into 18 base-`2^29` limbs `(s0..s8, h0..h8)`. -/
def fe9D17Stage1
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat ×
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (s0, c0) := carry29 d0
  let (s1, c1) := carry29 (d1 + c0)
  let (s2, c2) := carry29 (d2 + c1)
  let (s3, c3) := carry29 (d3 + c2)
  let (s4, c4) := carry29 (d4 + c3)
  let (s5, c5) := carry29 (d5 + c4)
  let (s6, c6) := carry29 (d6 + c5)
  let (s7, c7) := carry29 (d7 + c6)
  let (s8, c8) := carry29 (d8 + c7)
  let (h0, c9) := carry29 (d9 + c8)
  let (h1, c10) := carry29 (d10 + c9)
  let (h2, c11) := carry29 (d11 + c10)
  let (h3, c12) := carry29 (d12 + c11)
  let (h4, c13) := carry29 (d13 + c12)
  let (h5, c14) := carry29 (d14 + c13)
  let (h6, c15) := carry29 (d15 + c14)
  let (h7, h8) := carry29 (d16 + c15)
  (s0, s1, s2, s3, s4, s5, s6, s7, s8, h0, h1, h2, h3, h4, h5, h6, h7, h8)

/-- Word-for-word Lean 4 model of `fe9_secp_store_canon` (`libs/crypto_field/fe9.mbt:837-879`). -/
def fe9SecpStoreCanon (r0 r1 r2 r3 r4 r5 r6 r7 r8 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (s0, c0) := carry29 (r0 + 977)
  let (s1, c1) := carry29 (r1 + 8 + c0)
  let (s2, c2) := carry29 (r2 + c1)
  let (s3, c3) := carry29 (r3 + c2)
  let (s4, c4) := carry29 (r4 + c3)
  let (s5, c5) := carry29 (r5 + c4)
  let (s6, c6) := carry29 (r6 + c5)
  let (s7, c7) := carry29 (r7 + c6)
  let (s8, ge) := carry24 (r8 + c7)
  if ge ≠ 0 then (s0, s1, s2, s3, s4, s5, s6, s7, s8)
  else (r0, r1, r2, r3, r4, r5, r6, r7, r8)

/-- Stage 2 of `fe9_secp_reduce_d17` (`libs/crypto_field/fe9.mbt:941-950`): folds `h * 2^261`
    using `2^261 ≡ 256 * 2^29 + c31264 (mod p_k1)`. -/
def secpStage2 (c31264 s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (t0, tc0) := carry29 (s0 + h0 * c31264)
  let (t1, tc1) := carry29 (s1 + h1 * c31264 + h0 * 256 + tc0)
  let (t2, tc2) := carry29 (s2 + h2 * c31264 + h1 * 256 + tc1)
  let (t3, tc3) := carry29 (s3 + h3 * c31264 + h2 * 256 + tc2)
  let (t4, tc4) := carry29 (s4 + h4 * c31264 + h3 * 256 + tc3)
  let (t5, tc5) := carry29 (s5 + h5 * c31264 + h4 * 256 + tc4)
  let (t6, tc6) := carry29 (s6 + h6 * c31264 + h5 * 256 + tc5)
  let (t7, tc7) := carry29 (s7 + h7 * c31264 + h6 * 256 + tc6)
  let (t8, tc8) := carry29 (s8 + h8 * c31264 + h7 * 256 + tc7)
  (t0, t1, t2, t3, t4, t5, t6, t7, t8, h8 * 256 + tc8)

/-- Stage 3 of `fe9_secp_reduce_d17` (`libs/crypto_field/fe9.mbt:953-961`): folds `top * 2^261`. -/
def secpStage3 (c31264 t0 t1 t2 t3 t4 t5 t6 t7 t8 top : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (v0, vc0) := carry29 (t0 + top * c31264)
  let (v1, vc1) := carry29 (t1 + top * 256 + vc0)
  let (v2, vc2) := carry29 (t2 + vc1)
  let (v3, vc3) := carry29 (t3 + vc2)
  let (v4, vc4) := carry29 (t4 + vc3)
  let (v5, vc5) := carry29 (t5 + vc4)
  let (v6, vc6) := carry29 (t6 + vc5)
  let (v7, vc7) := carry29 (t7 + vc6)
  (v0, v1, v2, v3, v4, v5, v6, v7, t8 + vc7)

/-- Stage 4 of `fe9_secp_reduce_d17` (`libs/crypto_field/fe9.mbt:964-973`): folds `ov * 2^256`. -/
def secpStage4 (v0 v1 v2 v3 v4 v5 v6 v7 v8 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (v8m, ov) := carry24 v8
  let (w0, wc0) := carry29 (v0 + ov * 977)
  let (w1, wc1) := carry29 (v1 + ov * 8 + wc0)
  let (w2, wc2) := carry29 (v2 + wc1)
  let (w3, wc3) := carry29 (v3 + wc2)
  let (w4, wc4) := carry29 (v4 + wc3)
  let (w5, wc5) := carry29 (v5 + wc4)
  let (w6, wc6) := carry29 (v6 + wc5)
  let (w7, wc7) := carry29 (v7 + wc6)
  (w0, w1, w2, w3, w4, w5, w6, w7, v8m + wc7)

/-- Word-for-word Lean 4 model of `fe9_secp_reduce_d17` (`libs/crypto_field/fe9.mbt:884-987`),
    parameterized by `c31264` (`31264` in production) so mutating `31264` is directly testable. -/
def fe9SecpReduceD17WithC (c31264 : Nat)
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let (s0, s1, s2, s3, s4, s5, s6, s7, s8, h0, h1, h2, h3, h4, h5, h6, h7, h8) :=
    fe9D17Stage1 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
  let (t0, t1, t2, t3, t4, t5, t6, t7, t8, top) :=
    secpStage2 c31264 s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8
  let (v0, v1, v2, v3, v4, v5, v6, v7, v8) :=
    secpStage3 c31264 t0 t1 t2 t3 t4 t5 t6 t7 t8 top
  let (w0, w1, w2, w3, w4, w5, w6, w7, w8) :=
    secpStage4 v0 v1 v2 v3 v4 v5 v6 v7 v8
  fe9SecpStoreCanon w0 w1 w2 w3 w4 w5 w6 w7 w8

/-- Shipped `fe9_secp_reduce_d17` (`c31264 = 31264`, `libs/crypto_field/fe9.mbt:884-987`). -/
def fe9SecpReduceD17 := fe9SecpReduceD17WithC 31264

/-- General 8-step carry-chain telescoping identity in base `B` over `Nat`. -/
private theorem carry_chain_8_nat (B : Nat)
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 c0 c1 c2 c3 c4 c5 c6 c7 r0 r1 r2 r3 r4 r5 r6 r7 : Nat)
    (h0 : r0 + B * c0 = d0)
    (h1 : r1 + B * c1 = d1 + c0)
    (h2 : r2 + B * c2 = d2 + c1)
    (h3 : r3 + B * c3 = d3 + c2)
    (h4 : r4 + B * c4 = d4 + c3)
    (h5 : r5 + B * c5 = d5 + c4)
    (h6 : r6 + B * c6 = d6 + c5)
    (h7 : r7 + B * c7 = d7 + c6) :
    r0 + r1 * B + r2 * B ^ 2 + r3 * B ^ 3 + r4 * B ^ 4 + r5 * B ^ 5 + r6 * B ^ 6 +
      r7 * B ^ 7 + (d8 + c7) * B ^ 8 =
    d0 + d1 * B + d2 * B ^ 2 + d3 * B ^ 3 + d4 * B ^ 4 + d5 * B ^ 5 + d6 * B ^ 6 +
      d7 * B ^ 7 + d8 * B ^ 8 := by
  apply Int.ofNat.inj
  have i0 : (r0 : Int) + B * c0 = d0 := by exact_mod_cast h0
  have i1 : (r1 : Int) + B * c1 = d1 + c0 := by exact_mod_cast h1
  have i2 : (r2 : Int) + B * c2 = d2 + c1 := by exact_mod_cast h2
  have i3 : (r3 : Int) + B * c3 = d3 + c2 := by exact_mod_cast h3
  have i4 : (r4 : Int) + B * c4 = d4 + c3 := by exact_mod_cast h4
  have i5 : (r5 : Int) + B * c5 = d5 + c4 := by exact_mod_cast h5
  have i6 : (r6 : Int) + B * c6 = d6 + c5 := by exact_mod_cast h6
  have i7 : (r7 : Int) + B * c7 = d7 + c6 := by exact_mod_cast h7
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
  grind

/-- General 9-step carry-chain telescoping identity in base `B` over `Nat`. -/
private theorem carry_chain_9_nat (B : Nat)
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 c0 c1 c2 c3 c4 c5 c6 c7 c8 r0 r1 r2 r3 r4 r5 r6 r7 r8 : Nat)
    (h0 : r0 + B * c0 = d0)
    (h1 : r1 + B * c1 = d1 + c0)
    (h2 : r2 + B * c2 = d2 + c1)
    (h3 : r3 + B * c3 = d3 + c2)
    (h4 : r4 + B * c4 = d4 + c3)
    (h5 : r5 + B * c5 = d5 + c4)
    (h6 : r6 + B * c6 = d6 + c5)
    (h7 : r7 + B * c7 = d7 + c6)
    (h8 : r8 + B * c8 = d8 + c7) :
    r0 + r1 * B + r2 * B ^ 2 + r3 * B ^ 3 + r4 * B ^ 4 + r5 * B ^ 5 + r6 * B ^ 6 +
      r7 * B ^ 7 + r8 * B ^ 8 + c8 * B ^ 9 =
    d0 + d1 * B + d2 * B ^ 2 + d3 * B ^ 3 + d4 * B ^ 4 + d5 * B ^ 5 + d6 * B ^ 6 +
      d7 * B ^ 7 + d8 * B ^ 8 := by
  apply Int.ofNat.inj
  have i0 : (r0 : Int) + B * c0 = d0 := by exact_mod_cast h0
  have i1 : (r1 : Int) + B * c1 = d1 + c0 := by exact_mod_cast h1
  have i2 : (r2 : Int) + B * c2 = d2 + c1 := by exact_mod_cast h2
  have i3 : (r3 : Int) + B * c3 = d3 + c2 := by exact_mod_cast h3
  have i4 : (r4 : Int) + B * c4 = d4 + c3 := by exact_mod_cast h4
  have i5 : (r5 : Int) + B * c5 = d5 + c4 := by exact_mod_cast h5
  have i6 : (r6 : Int) + B * c6 = d6 + c5 := by exact_mod_cast h6
  have i7 : (r7 : Int) + B * c7 = d7 + c6 := by exact_mod_cast h7
  have i8 : (r8 : Int) + B * c8 = d8 + c7 := by exact_mod_cast h8
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
  grind

private theorem fe9_canon_val_lt_R (l0 l1 l2 l3 l4 l5 l6 l7 l8 : Nat)
    (h0 : l0 < B29) (h1 : l1 < B29) (h2 : l2 < B29) (h3 : l3 < B29)
    (h4 : l4 < B29) (h5 : l5 < B29) (h6 : l6 < B29) (h7 : l7 < B29) (h8 : l8 < B24) :
    fe9TupleVal (l0, l1, l2, l3, l4, l5, l6, l7, l8) < R := by
  have m1 : l1 * B29 ≤ (B29 - 1) * B29 := Nat.mul_le_mul_right _ (by omega)
  have m2 : l2 * B29 ^ 2 ≤ (B29 - 1) * B29 ^ 2 := Nat.mul_le_mul_right _ (by omega)
  have m3 : l3 * B29 ^ 3 ≤ (B29 - 1) * B29 ^ 3 := Nat.mul_le_mul_right _ (by omega)
  have m4 : l4 * B29 ^ 4 ≤ (B29 - 1) * B29 ^ 4 := Nat.mul_le_mul_right _ (by omega)
  have m5 : l5 * B29 ^ 5 ≤ (B29 - 1) * B29 ^ 5 := Nat.mul_le_mul_right _ (by omega)
  have m6 : l6 * B29 ^ 6 ≤ (B29 - 1) * B29 ^ 6 := Nat.mul_le_mul_right _ (by omega)
  have m7 : l7 * B29 ^ 7 ≤ (B29 - 1) * B29 ^ 7 := Nat.mul_le_mul_right _ (by omega)
  have m8 : l8 * B29 ^ 8 ≤ (B24 - 1) * B29 ^ 8 := Nat.mul_le_mul_right _ (by omega)
  have hmax : fe9TupleVal (B29 - 1, B29 - 1, B29 - 1, B29 - 1, B29 - 1, B29 - 1, B29 - 1, B29 - 1, B24 - 1) < R := by
    decide
  dsimp only [fe9TupleVal] at hmax ⊢
  omega

private theorem fe9SecpStoreCanon_sound (r0 r1 r2 r3 r4 r5 r6 r7 r8 : Nat)
    (hr0 : r0 < B29) (hr1 : r1 < B29) (hr2 : r2 < B29) (hr3 : r3 < B29)
    (hr4 : r4 < B29) (hr5 : r5 < B29) (hr6 : r6 < B29) (hr7 : r7 < B29)
    (hval : fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) < 2 * p_k1) :
    let out := fe9SecpStoreCanon r0 r1 r2 r3 r4 r5 r6 r7 r8
    fe9CanonLimbs out ∧
    fe9TupleVal out < p_k1 ∧
    fe9TupleVal out = fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) % p_k1 := by
  dsimp only [fe9SecpStoreCanon]
  rcases h0 : carry29 (r0 + 977) with ⟨s0, c0⟩; dsimp only
  rcases h1 : carry29 (r1 + 8 + c0) with ⟨s1, c1⟩; dsimp only
  rcases h2 : carry29 (r2 + c1) with ⟨s2, c2⟩; dsimp only
  rcases h3 : carry29 (r3 + c2) with ⟨s3, c3⟩; dsimp only
  rcases h4 : carry29 (r4 + c3) with ⟨s4, c4⟩; dsimp only
  rcases h5 : carry29 (r5 + c4) with ⟨s5, c5⟩; dsimp only
  rcases h6 : carry29 (r6 + c5) with ⟨s6, c6⟩; dsimp only
  rcases h7 : carry29 (r7 + c6) with ⟨s7, c7⟩; dsimp only
  rcases h8 : carry24 (r8 + c7) with ⟨s8, ge⟩; dsimp only
  have ⟨hs0, he0⟩ := carry29_spec h0
  have ⟨hs1, he1⟩ := carry29_spec h1
  have ⟨hs2, he2⟩ := carry29_spec h2
  have ⟨hs3, he3⟩ := carry29_spec h3
  have ⟨hs4, he4⟩ := carry29_spec h4
  have ⟨hs5, he5⟩ := carry29_spec h5
  have ⟨hs6, he6⟩ := carry29_spec h6
  have ⟨hs7, he7⟩ := carry29_spec h7
  have ⟨hs8, he8⟩ := carry24_spec h8
  have hB24B29 : B24 * B29 ^ 8 = R := by decide
  have h8c : 8 * B29 + 977 = 2 ^ 32 + 977 := by decide
  have hsum : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) + ge * R =
      fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) + (2 ^ 32 + 977) := by
    have hc := carry_chain_8_nat B29 (r0 + 977) (r1 + 8) r2 r3 r4 r5 r6 r7 r8
      c0 c1 c2 c3 c4 c5 c6 c7 s0 s1 s2 s3 s4 s5 s6 s7
      he0 he1 he2 he3 he4 he5 he6 he7
    have hsplit : s8 * B29 ^ 8 + ge * R = (r8 + c7) * B29 ^ 8 := by
      rw [← hB24B29, ← he8, Nat.add_mul, Nat.mul_assoc, Nat.mul_left_comm ge B24]
    dsimp only [fe9TupleVal]
    rw [← h8c]
    have hlin : (r0 + 977) + (r1 + 8) * B29 + r2 * B29 ^ 2 + r3 * B29 ^ 3 + r4 * B29 ^ 4 +
        r5 * B29 ^ 5 + r6 * B29 ^ 6 + r7 * B29 ^ 7 + r8 * B29 ^ 8 =
        (r0 + r1 * B29 + r2 * B29 ^ 2 + r3 * B29 ^ 3 + r4 * B29 ^ 4 + r5 * B29 ^ 5 +
         r6 * B29 ^ 6 + r7 * B29 ^ 7 + r8 * B29 ^ 8) + (8 * B29 + 977) := by
      have hm : (r1 + 8) * B29 = r1 * B29 + 8 * B29 := Nat.add_mul r1 8 B29
      omega
    omega
  have hp_eq : p_k1 + (2 ^ 32 + 977) = R := by decide
  have hp_pos : 0 < p_k1 := by decide
  have hs_lt_R : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) < R :=
    fe9_canon_val_lt_R s0 s1 s2 s3 s4 s5 s6 s7 s8 hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8
  split
  · rename_i hge
    have hge1 : ge = 1 := by
      have htot : fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) + (2 ^ 32 + 977) < 2 * R := by
        omega
      have hmul : ge * R < 2 * R := by omega
      have hlt2 : ge < 2 := Nat.lt_of_mul_lt_mul_right hmul
      omega
    have hcanon : fe9CanonLimbs (s0, s1, s2, s3, s4, s5, s6, s7, s8) :=
      ⟨hs0, hs1, hs2, hs3, hs4, hs5, hs6, hs7, hs8⟩
    have hsum1 : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) + R =
        fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) + (2 ^ 32 + 977) := by
      rw [← hsum, hge1, Nat.one_mul]
    have hsub : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) =
        fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) - p_k1 := by omega
    have hlt : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) < p_k1 := by omega
    have hmod : fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) % p_k1 =
        fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) - p_k1 := by
      have hsplit : fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) =
          (fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) - p_k1) + 1 * p_k1 := by omega
      conv => lhs; rw [hsplit]
      rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt (by omega)]
    exact ⟨hcanon, hlt, by rw [hsub, hmod]⟩
  · rename_i hge
    have hge0 : ge = 0 := by omega
    have hsum0 : fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) =
        fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) + (2 ^ 32 + 977) := by
      rw [← hsum, hge0, Nat.zero_mul, Nat.add_zero]
    have hlt : fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) < p_k1 := by omega
    have hr8_lt : r8 < B24 := by
      have h1 : r8 * B29 ^ 8 ≤ fe9TupleVal (r0, r1, r2, r3, r4, r5, r6, r7, r8) := by
        dsimp only [fe9TupleVal]; exact Nat.le_add_left _ _
      have h2 : r8 * B29 ^ 8 < B24 * B29 ^ 8 := by rw [hB24B29]; omega
      exact Nat.lt_of_mul_lt_mul_right h2
    have hcanon : fe9CanonLimbs (r0, r1, r2, r3, r4, r5, r6, r7, r8) :=
      ⟨hr0, hr1, hr2, hr3, hr4, hr5, hr6, hr7, hr8_lt⟩
    exact ⟨hcanon, hlt, (Nat.mod_eq_of_lt hlt).symm⟩

private theorem d17_combine_nat (B : Nat)
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (s0 s1 s2 s3 s4 s5 s6 s7 s8 c8 h0 h1 h2 h3 h4 h5 h6 h7 h8 : Nat)
    (hL : s0 + s1 * B + s2 * B ^ 2 + s3 * B ^ 3 + s4 * B ^ 4 +
          s5 * B ^ 5 + s6 * B ^ 6 + s7 * B ^ 7 + s8 * B ^ 8 + c8 * B ^ 9 =
          d0 + d1 * B + d2 * B ^ 2 + d3 * B ^ 3 + d4 * B ^ 4 +
          d5 * B ^ 5 + d6 * B ^ 6 + d7 * B ^ 7 + d8 * B ^ 8)
    (hH : h0 + h1 * B + h2 * B ^ 2 + h3 * B ^ 3 + h4 * B ^ 4 +
          h5 * B ^ 5 + h6 * B ^ 6 + h7 * B ^ 7 + h8 * B ^ 8 =
          (d9 + c8) + d10 * B + d11 * B ^ 2 + d12 * B ^ 3 + d13 * B ^ 4 +
          d14 * B ^ 5 + d15 * B ^ 6 + d16 * B ^ 7) :
    d0 + d1 * B + d2 * B ^ 2 + d3 * B ^ 3 + d4 * B ^ 4 + d5 * B ^ 5 +
    d6 * B ^ 6 + d7 * B ^ 7 + d8 * B ^ 8 + d9 * B ^ 9 + d10 * B ^ 10 +
    d11 * B ^ 11 + d12 * B ^ 12 + d13 * B ^ 13 + d14 * B ^ 14 + d15 * B ^ 15 +
    d16 * B ^ 16 =
    (s0 + s1 * B + s2 * B ^ 2 + s3 * B ^ 3 + s4 * B ^ 4 +
     s5 * B ^ 5 + s6 * B ^ 6 + s7 * B ^ 7 + s8 * B ^ 8) +
    (h0 + h1 * B + h2 * B ^ 2 + h3 * B ^ 3 + h4 * B ^ 4 +
     h5 * B ^ 5 + h6 * B ^ 6 + h7 * B ^ 7 + h8 * B ^ 8) * B ^ 9 := by
  apply Int.ofNat.inj
  have iL := congrArg Int.ofNat hL
  have iH := congrArg Int.ofNat hH
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow] at iL iH ⊢
  have hL' := int_eq_sub_of_add_eq iL
  rw [hL', iH]; grind

private theorem secp_stage2_nat (B : Nat)
    (s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8 t0 t1 t2 t3 t4 t5 t6 t7 t8 tc8 : Nat)
    (hC : t0 + t1 * B + t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 +
          t5 * B ^ 5 + t6 * B ^ 6 + t7 * B ^ 7 + t8 * B ^ 8 + tc8 * B ^ 9 =
          (s0 + h0 * 31264) + (s1 + h1 * 31264 + h0 * 256) * B +
          (s2 + h2 * 31264 + h1 * 256) * B ^ 2 + (s3 + h3 * 31264 + h2 * 256) * B ^ 3 +
          (s4 + h4 * 31264 + h3 * 256) * B ^ 4 + (s5 + h5 * 31264 + h4 * 256) * B ^ 5 +
          (s6 + h6 * 31264 + h5 * 256) * B ^ 6 + (s7 + h7 * 31264 + h6 * 256) * B ^ 7 +
          (s8 + h8 * 31264 + h7 * 256) * B ^ 8) :
    (t0 + t1 * B + t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 +
     t5 * B ^ 5 + t6 * B ^ 6 + t7 * B ^ 7 + t8 * B ^ 8) + (h8 * 256 + tc8) * B ^ 9 =
    (s0 + s1 * B + s2 * B ^ 2 + s3 * B ^ 3 + s4 * B ^ 4 +
     s5 * B ^ 5 + s6 * B ^ 6 + s7 * B ^ 7 + s8 * B ^ 8) +
    (h0 + h1 * B + h2 * B ^ 2 + h3 * B ^ 3 + h4 * B ^ 4 +
     h5 * B ^ 5 + h6 * B ^ 6 + h7 * B ^ 7 + h8 * B ^ 8) * (256 * B + 31264) := by
  apply Int.ofNat.inj
  have iC := congrArg Int.ofNat hC
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow] at iC ⊢
  have hC' := int_eq_sub_of_add_eq iC
  rw [hC']; grind

private theorem secp_stage3_nat (B : Nat)
    (t0 t1 t2 t3 t4 t5 t6 t7 t8 top v0 v1 v2 v3 v4 v5 v6 v7 vc7 : Nat)
    (hC : v0 + v1 * B + v2 * B ^ 2 + v3 * B ^ 3 + v4 * B ^ 4 +
          v5 * B ^ 5 + v6 * B ^ 6 + v7 * B ^ 7 + (t8 + vc7) * B ^ 8 =
          (t0 + top * 31264) + (t1 + top * 256) * B +
          t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 + t5 * B ^ 5 + t6 * B ^ 6 +
          t7 * B ^ 7 + t8 * B ^ 8) :
    v0 + v1 * B + v2 * B ^ 2 + v3 * B ^ 3 + v4 * B ^ 4 +
    v5 * B ^ 5 + v6 * B ^ 6 + v7 * B ^ 7 + (t8 + vc7) * B ^ 8 =
    (t0 + t1 * B + t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 +
     t5 * B ^ 5 + t6 * B ^ 6 + t7 * B ^ 7 + t8 * B ^ 8) + top * (256 * B + 31264) := by
  apply Int.ofNat.inj
  have iC := congrArg Int.ofNat hC
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow] at iC ⊢
  rw [iC]; grind

private theorem secp_stage4_nat (B : Nat)
    (v0 v1 v2 v3 v4 v5 v6 v7 v8m ov w0 w1 w2 w3 w4 w5 w6 w7 wc7 : Nat)
    (hC : w0 + w1 * B + w2 * B ^ 2 + w3 * B ^ 3 + w4 * B ^ 4 +
          w5 * B ^ 5 + w6 * B ^ 6 + w7 * B ^ 7 + (v8m + wc7) * B ^ 8 =
          (v0 + ov * 977) + (v1 + ov * 8) * B +
          v2 * B ^ 2 + v3 * B ^ 3 + v4 * B ^ 4 + v5 * B ^ 5 + v6 * B ^ 6 +
          v7 * B ^ 7 + v8m * B ^ 8) :
    w0 + w1 * B + w2 * B ^ 2 + w3 * B ^ 3 + w4 * B ^ 4 +
    w5 * B ^ 5 + w6 * B ^ 6 + w7 * B ^ 7 + (v8m + wc7) * B ^ 8 =
    (v0 + v1 * B + v2 * B ^ 2 + v3 * B ^ 3 + v4 * B ^ 4 +
     v5 * B ^ 5 + v6 * B ^ 6 + v7 * B ^ 7 + v8m * B ^ 8) + ov * (8 * B + 977) := by
  apply Int.ofNat.inj
  have iC := congrArg Int.ofNat hC
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow] at iC ⊢
  rw [iC]; grind

private theorem d17_stage1_exact
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let (s0, s1, s2, s3, s4, s5, s6, s7, s8, h0, h1, h2, h3, h4, h5, h6, h7, h8) :=
      fe9D17Stage1 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    (s0 < B29 ∧ s1 < B29 ∧ s2 < B29 ∧ s3 < B29 ∧ s4 < B29 ∧ s5 < B29 ∧ s6 < B29 ∧ s7 < B29 ∧ s8 < B29 ∧
     h0 < B29 ∧ h1 < B29 ∧ h2 < B29 ∧ h3 < B29 ∧ h4 < B29 ∧ h5 < B29 ∧ h6 < B29 ∧ h7 < B29 ∧ h8 < 2 ^ 19) ∧
    d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 =
      fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) +
      fe9TupleVal (h0, h1, h2, h3, h4, h5, h6, h7, h8) * 2 ^ 261 := by
  dsimp only [fe9D17Stage1]
  rcases r0 : carry29 d0 with ⟨s0, c0⟩; dsimp only
  rcases r1 : carry29 (d1 + c0) with ⟨s1, c1⟩; dsimp only
  rcases r2 : carry29 (d2 + c1) with ⟨s2, c2⟩; dsimp only
  rcases r3 : carry29 (d3 + c2) with ⟨s3, c3⟩; dsimp only
  rcases r4 : carry29 (d4 + c3) with ⟨s4, c4⟩; dsimp only
  rcases r5 : carry29 (d5 + c4) with ⟨s5, c5⟩; dsimp only
  rcases r6 : carry29 (d6 + c5) with ⟨s6, c6⟩; dsimp only
  rcases r7 : carry29 (d7 + c6) with ⟨s7, c7⟩; dsimp only
  rcases r8 : carry29 (d8 + c7) with ⟨s8, c8⟩; dsimp only
  rcases r9 : carry29 (d9 + c8) with ⟨h0, c9⟩; dsimp only
  rcases r10 : carry29 (d10 + c9) with ⟨h1, c10⟩; dsimp only
  rcases r11 : carry29 (d11 + c10) with ⟨h2, c11⟩; dsimp only
  rcases r12 : carry29 (d12 + c11) with ⟨h3, c12⟩; dsimp only
  rcases r13 : carry29 (d13 + c12) with ⟨h4, c13⟩; dsimp only
  rcases r14 : carry29 (d14 + c13) with ⟨h5, c14⟩; dsimp only
  rcases r15 : carry29 (d15 + c14) with ⟨h6, c15⟩; dsimp only
  rcases r16 : carry29 (d16 + c15) with ⟨h7, h8⟩; dsimp only
  have ⟨hs0, he0⟩ := carry29_spec r0
  have ⟨hs1, he1⟩ := carry29_spec r1
  have ⟨hs2, he2⟩ := carry29_spec r2
  have ⟨hs3, he3⟩ := carry29_spec r3
  have ⟨hs4, he4⟩ := carry29_spec r4
  have ⟨hs5, he5⟩ := carry29_spec r5
  have ⟨hs6, he6⟩ := carry29_spec r6
  have ⟨hs7, he7⟩ := carry29_spec r7
  have ⟨hs8, he8⟩ := carry29_spec r8
  have ⟨hh0, he9⟩ := carry29_spec r9
  have ⟨hh1, he10⟩ := carry29_spec r10
  have ⟨hh2, he11⟩ := carry29_spec r11
  have ⟨hh3, he12⟩ := carry29_spec r12
  have ⟨hh4, he13⟩ := carry29_spec r13
  have ⟨hh5, he14⟩ := carry29_spec r14
  have ⟨hh6, he15⟩ := carry29_spec r15
  have ⟨hh7, he16⟩ := carry29_spec r16
  have hlow := carry_chain_9_nat B29 d0 d1 d2 d3 d4 d5 d6 d7 d8
    c0 c1 c2 c3 c4 c5 c6 c7 c8 s0 s1 s2 s3 s4 s5 s6 s7 s8
    he0 he1 he2 he3 he4 he5 he6 he7 he8
  have hhi := carry_chain_8_nat B29 (d9 + c8) d10 d11 d12 d13 d14 d15 d16 0
    c9 c10 c11 c12 c13 c14 c15 h8 h0 h1 h2 h3 h4 h5 h6 h7
    he9 he10 he11 he12 he13 he14 he15 he16
  have h261 : 2 ^ 261 = B29 ^ 9 := by unfold B29; rw [← Nat.pow_mul]
  have hval_eq : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 =
      fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) +
      fe9TupleVal (h0, h1, h2, h3, h4, h5, h6, h7, h8) * 2 ^ 261 := by
    dsimp only [d17Val, fe9TupleVal]
    rw [h261]
    rw [Nat.zero_add, Nat.zero_mul, Nat.add_zero] at hhi
    exact d17_combine_nat B29 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
      s0 s1 s2 s3 s4 s5 s6 s7 s8 c8 h0 h1 h2 h3 h4 h5 h6 h7 h8 hlow hhi
  have hh8 : h8 < 2 ^ 19 := by
    have h1 : h8 * B29 ^ 8 ≤ fe9TupleVal (h0, h1, h2, h3, h4, h5, h6, h7, h8) := by
      dsimp only [fe9TupleVal]; exact Nat.le_add_left _ _
    have h2 : h8 * B29 ^ 8 * 2 ^ 261 ≤ d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 := by
      rw [hval_eq]
      exact Nat.le_trans (Nat.mul_le_mul_right _ h1) (Nat.le_add_left _ _)
    have hpow : B29 ^ 8 * 2 ^ 261 = 2 ^ 493 := by
      unfold B29; rw [← Nat.pow_mul, ← Nat.pow_add]
    have h3 : h8 * 2 ^ 493 < 2 ^ 19 * 2 ^ 493 := by
      have h512 : (2 ^ 19 : Nat) * 2 ^ 493 = 2 ^ 512 := by rw [← Nat.pow_add]
      rw [Nat.mul_assoc, hpow] at h2
      rw [h512]
      exact Nat.lt_of_le_of_lt h2 hval_lt
    exact Nat.lt_of_mul_lt_mul_right h3
  exact ⟨⟨hs0, hs1, hs2, hs3, hs4, hs5, hs6, hs7, hs8, hh0, hh1, hh2, hh3, hh4, hh5, hh6, hh7, hh8⟩, hval_eq⟩

private theorem secpStage2_sound (s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8 : Nat)
    (hs0 : s0 < B29) (hs1 : s1 < B29) (hs2 : s2 < B29) (hs3 : s3 < B29) (hs4 : s4 < B29)
    (hs5 : s5 < B29) (hs6 : s6 < B29) (hs7 : s7 < B29) (hs8 : s8 < B29)
    (hh0 : h0 < B29) (hh1 : h1 < B29) (hh2 : h2 < B29) (hh3 : h3 < B29) (hh4 : h4 < B29)
    (hh5 : h5 < B29) (hh6 : h6 < B29) (hh7 : h7 < B29) (hh8 : h8 < 2 ^ 19) :
    let (t0, t1, t2, t3, t4, t5, t6, t7, t8, top) :=
      secpStage2 31264 s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8
    (t0 < B29 ∧ t1 < B29 ∧ t2 < B29 ∧ t3 < B29 ∧ t4 < B29 ∧ t5 < B29 ∧ t6 < B29 ∧ t7 < B29 ∧ t8 < B29 ∧ top < 2 ^ 28) ∧
    fe9TupleVal (t0, t1, t2, t3, t4, t5, t6, t7, t8) + top * 2 ^ 261 =
      fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) +
      fe9TupleVal (h0, h1, h2, h3, h4, h5, h6, h7, h8) * (256 * 2 ^ 29 + 31264) := by
  dsimp only [secpStage2]
  rcases rt0 : carry29 (s0 + h0 * 31264) with ⟨t0, tc0⟩; dsimp only
  rcases rt1 : carry29 (s1 + h1 * 31264 + h0 * 256 + tc0) with ⟨t1, tc1⟩; dsimp only
  rcases rt2 : carry29 (s2 + h2 * 31264 + h1 * 256 + tc1) with ⟨t2, tc2⟩; dsimp only
  rcases rt3 : carry29 (s3 + h3 * 31264 + h2 * 256 + tc2) with ⟨t3, tc3⟩; dsimp only
  rcases rt4 : carry29 (s4 + h4 * 31264 + h3 * 256 + tc3) with ⟨t4, tc4⟩; dsimp only
  rcases rt5 : carry29 (s5 + h5 * 31264 + h4 * 256 + tc4) with ⟨t5, tc5⟩; dsimp only
  rcases rt6 : carry29 (s6 + h6 * 31264 + h5 * 256 + tc5) with ⟨t6, tc6⟩; dsimp only
  rcases rt7 : carry29 (s7 + h7 * 31264 + h6 * 256 + tc6) with ⟨t7, tc7⟩; dsimp only
  rcases rt8 : carry29 (s8 + h8 * 31264 + h7 * 256 + tc7) with ⟨t8, tc8⟩; dsimp only
  have ⟨ht0_lt, hte0⟩ := carry29_spec rt0
  have ⟨ht1_lt, hte1⟩ := carry29_spec rt1
  have ⟨ht2_lt, hte2⟩ := carry29_spec rt2
  have ⟨ht3_lt, hte3⟩ := carry29_spec rt3
  have ⟨ht4_lt, hte4⟩ := carry29_spec rt4
  have ⟨ht5_lt, hte5⟩ := carry29_spec rt5
  have ⟨ht6_lt, hte6⟩ := carry29_spec rt6
  have ⟨ht7_lt, hte7⟩ := carry29_spec rt7
  have ⟨ht8_lt, hte8⟩ := carry29_spec rt8
  have htc_step : ∀ s h hp c t tc : Nat, s < B29 → h < B29 → hp < B29 → c < 32000 →
      t + B29 * tc = s + h * 31264 + hp * 256 + c → tc < 32000 := by
    intro s h hp c t tc _ _ _ _ _; unfold B29 at *; omega
  have htc0 : tc0 < 32000 := by
    have : t0 + B29 * tc0 = s0 + h0 * 31264 + 0 * 256 + 0 := by
      rw [Nat.zero_mul, Nat.add_zero]; exact hte0
    exact htc_step s0 h0 0 0 t0 tc0 hs0 hh0 (by decide) (by decide) this
  have htc1 : tc1 < 32000 := htc_step s1 h1 h0 tc0 t1 tc1 hs1 hh1 hh0 htc0 hte1
  have htc2 : tc2 < 32000 := htc_step s2 h2 h1 tc1 t2 tc2 hs2 hh2 hh1 htc1 hte2
  have htc3 : tc3 < 32000 := htc_step s3 h3 h2 tc2 t3 tc3 hs3 hh3 hh2 htc2 hte3
  have htc4 : tc4 < 32000 := htc_step s4 h4 h3 tc3 t4 tc4 hs4 hh4 hh3 htc3 hte4
  have htc5 : tc5 < 32000 := htc_step s5 h5 h4 tc4 t5 tc5 hs5 hh5 hh4 htc4 hte5
  have htc6 : tc6 < 32000 := htc_step s6 h6 h5 tc5 t6 tc6 hs6 hh6 hh5 htc5 hte6
  have htc7 : tc7 < 32000 := htc_step s7 h7 h6 tc6 t7 tc7 hs7 hh7 hh6 htc6 hte7
  have htc8 : tc8 < 32000 := htc_step s8 h8 h7 tc7 t8 tc8 hs8 (Nat.lt_trans hh8 (by decide)) hh7 htc7 hte8
  have htop_lem : ∀ a b : Nat, a < 2 ^ 19 → b < 32000 → a * 256 + b < 2 ^ 28 := by intro a b _ _; omega
  have htop : h8 * 256 + tc8 < 2 ^ 28 := htop_lem h8 tc8 hh8 htc8
  have h261 : 2 ^ 261 = B29 ^ 9 := by unfold B29; rw [← Nat.pow_mul]
  have h2_val : fe9TupleVal (t0, t1, t2, t3, t4, t5, t6, t7, t8) + (h8 * 256 + tc8) * 2 ^ 261 =
      fe9TupleVal (s0, s1, s2, s3, s4, s5, s6, s7, s8) +
      fe9TupleVal (h0, h1, h2, h3, h4, h5, h6, h7, h8) * (256 * 2 ^ 29 + 31264) := by
    have hc := carry_chain_9_nat B29
      (s0 + h0 * 31264) (s1 + h1 * 31264 + h0 * 256) (s2 + h2 * 31264 + h1 * 256)
      (s3 + h3 * 31264 + h2 * 256) (s4 + h4 * 31264 + h3 * 256) (s5 + h5 * 31264 + h4 * 256)
      (s6 + h6 * 31264 + h5 * 256) (s7 + h7 * 31264 + h6 * 256) (s8 + h8 * 31264 + h7 * 256)
      tc0 tc1 tc2 tc3 tc4 tc5 tc6 tc7 tc8 t0 t1 t2 t3 t4 t5 t6 t7 t8
      hte0 hte1 hte2 hte3 hte4 hte5 hte6 hte7 hte8
    dsimp only [fe9TupleVal]
    have hB29eq : (2 ^ 29 : Nat) = B29 := rfl
    rw [h261, hB29eq]
    exact secp_stage2_nat B29 s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8
      t0 t1 t2 t3 t4 t5 t6 t7 t8 tc8 hc
  exact ⟨⟨ht0_lt, ht1_lt, ht2_lt, ht3_lt, ht4_lt, ht5_lt, ht6_lt, ht7_lt, ht8_lt, htop⟩, h2_val⟩

private theorem secpStage3_sound (t0 t1 t2 t3 t4 t5 t6 t7 t8 top : Nat)
    (ht0 : t0 < B29) (ht1 : t1 < B29) (ht2 : t2 < B29) (ht3 : t3 < B29) (ht4 : t4 < B29)
    (ht5 : t5 < B29) (ht6 : t6 < B29) (ht7 : t7 < B29) (ht8 : t8 < B29) (htop : top < 2 ^ 28) :
    let (v0, v1, v2, v3, v4, v5, v6, v7, v8) :=
      secpStage3 31264 t0 t1 t2 t3 t4 t5 t6 t7 t8 top
    (v0 < B29 ∧ v1 < B29 ∧ v2 < B29 ∧ v3 < B29 ∧ v4 < B29 ∧ v5 < B29 ∧ v6 < B29 ∧ v7 < B29 ∧ v8 ≤ B29) ∧
    fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8) =
      fe9TupleVal (t0, t1, t2, t3, t4, t5, t6, t7, t8) + top * (256 * 2 ^ 29 + 31264) := by
  dsimp only [secpStage3]
  rcases rv0 : carry29 (t0 + top * 31264) with ⟨v0, vc0⟩; dsimp only
  rcases rv1 : carry29 (t1 + top * 256 + vc0) with ⟨v1, vc1⟩; dsimp only
  rcases rv2 : carry29 (t2 + vc1) with ⟨v2, vc2⟩; dsimp only
  rcases rv3 : carry29 (t3 + vc2) with ⟨v3, vc3⟩; dsimp only
  rcases rv4 : carry29 (t4 + vc3) with ⟨v4, vc4⟩; dsimp only
  rcases rv5 : carry29 (t5 + vc4) with ⟨v5, vc5⟩; dsimp only
  rcases rv6 : carry29 (t6 + vc5) with ⟨v6, vc6⟩; dsimp only
  rcases rv7 : carry29 (t7 + vc6) with ⟨v7, vc7⟩; dsimp only
  have ⟨hv0_lt, hve0⟩ := carry29_spec rv0
  have ⟨hv1_lt, hve1⟩ := carry29_spec rv1
  have ⟨hv2_lt, hve2⟩ := carry29_spec rv2
  have ⟨hv3_lt, hve3⟩ := carry29_spec rv3
  have ⟨hv4_lt, hve4⟩ := carry29_spec rv4
  have ⟨hv5_lt, hve5⟩ := carry29_spec rv5
  have ⟨hv6_lt, hve6⟩ := carry29_spec rv6
  have ⟨hv7_lt, hve7⟩ := carry29_spec rv7
  have hvc0_lem : ∀ t top v vc : Nat, t < B29 → top < 2 ^ 28 → v + B29 * vc = t + top * 31264 → vc < 2 ^ 15 := by
    intro t top v vc _ _ _; unfold B29 at *; omega
  have hvc1_lem : ∀ t top c v vc : Nat, t < B29 → top < 2 ^ 28 → c < 2 ^ 15 →
      v + B29 * vc = t + top * 256 + c → vc < 2 ^ 8 := by
    intro t top c v vc _ _ _ _; unfold B29 at *; omega
  have hvc_le1 : ∀ t c v vc : Nat, t < B29 → c < 2 ^ 8 → v + B29 * vc = t + c → vc ≤ 1 := by
    intro t c v vc _ _ _; unfold B29 at *; omega
  have hvc0 : vc0 < 2 ^ 15 := hvc0_lem t0 top v0 vc0 ht0 htop hve0
  have hvc1 : vc1 < 2 ^ 8 := hvc1_lem t1 top vc0 v1 vc1 ht1 htop hvc0 hve1
  have hvc2 : vc2 ≤ 1 := hvc_le1 t2 vc1 v2 vc2 ht2 hvc1 hve2
  have hvc3 : vc3 ≤ 1 := hvc_le1 t3 vc2 v3 vc3 ht3 (Nat.lt_of_le_of_lt hvc2 (by decide)) hve3
  have hvc4 : vc4 ≤ 1 := hvc_le1 t4 vc3 v4 vc4 ht4 (Nat.lt_of_le_of_lt hvc3 (by decide)) hve4
  have hvc5 : vc5 ≤ 1 := hvc_le1 t5 vc4 v5 vc5 ht5 (Nat.lt_of_le_of_lt hvc4 (by decide)) hve5
  have hvc6 : vc6 ≤ 1 := hvc_le1 t6 vc5 v6 vc6 ht6 (Nat.lt_of_le_of_lt hvc5 (by decide)) hve6
  have hvc7 : vc7 ≤ 1 := hvc_le1 t7 vc6 v7 vc7 ht7 (Nat.lt_of_le_of_lt hvc6 (by decide)) hve7
  have hv8_le : t8 + vc7 ≤ B29 := by omega
  have h3_val : fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, t8 + vc7) =
      fe9TupleVal (t0, t1, t2, t3, t4, t5, t6, t7, t8) + top * (256 * 2 ^ 29 + 31264) := by
    have hc := carry_chain_8_nat B29 (t0 + top * 31264) (t1 + top * 256)
      t2 t3 t4 t5 t6 t7 t8 vc0 vc1 vc2 vc3 vc4 vc5 vc6 vc7 v0 v1 v2 v3 v4 v5 v6 v7
      hve0 hve1 hve2 hve3 hve4 hve5 hve6 hve7
    dsimp only [fe9TupleVal]
    have hB29eq : (2 ^ 29 : Nat) = B29 := rfl
    rw [hB29eq]
    exact secp_stage3_nat B29 t0 t1 t2 t3 t4 t5 t6 t7 t8 top
      v0 v1 v2 v3 v4 v5 v6 v7 vc7 hc
  exact ⟨⟨hv0_lt, hv1_lt, hv2_lt, hv3_lt, hv4_lt, hv5_lt, hv6_lt, hv7_lt, hv8_le⟩, h3_val⟩

private theorem secpStage4_sound (v0 v1 v2 v3 v4 v5 v6 v7 v8 : Nat)
    (hv0 : v0 < B29) (hv1 : v1 < B29) (hv2 : v2 < B29) (hv3 : v3 < B29) (hv4 : v4 < B29)
    (hv5 : v5 < B29) (hv6 : v6 < B29) (hv7 : v7 < B29) (hv8 : v8 ≤ B29) :
    let (w0, w1, w2, w3, w4, w5, w6, w7, w8) :=
      secpStage4 v0 v1 v2 v3 v4 v5 v6 v7 v8
    (w0 < B29 ∧ w1 < B29 ∧ w2 < B29 ∧ w3 < B29 ∧ w4 < B29 ∧ w5 < B29 ∧ w6 < B29 ∧ w7 < B29) ∧
    fe9TupleVal (w0, w1, w2, w3, w4, w5, w6, w7, w8) < 2 * p_k1 ∧
    fe9TupleVal (w0, w1, w2, w3, w4, w5, w6, w7, w8) % p_k1 =
      fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8) % p_k1 := by
  dsimp only [secpStage4]
  rcases rv8 : carry24 v8 with ⟨v8m, ov⟩; dsimp only
  have ⟨hv8m_lt, hve8⟩ := carry24_spec rv8
  rcases rw0 : carry29 (v0 + ov * 977) with ⟨w0, wc0⟩; dsimp only
  rcases rw1 : carry29 (v1 + ov * 8 + wc0) with ⟨w1, wc1⟩; dsimp only
  rcases rw2 : carry29 (v2 + wc1) with ⟨w2, wc2⟩; dsimp only
  rcases rw3 : carry29 (v3 + wc2) with ⟨w3, wc3⟩; dsimp only
  rcases rw4 : carry29 (v4 + wc3) with ⟨w4, wc4⟩; dsimp only
  rcases rw5 : carry29 (v5 + wc4) with ⟨w5, wc5⟩; dsimp only
  rcases rw6 : carry29 (v6 + wc5) with ⟨w6, wc6⟩; dsimp only
  rcases rw7 : carry29 (v7 + wc6) with ⟨w7, wc7⟩; dsimp only
  have ⟨hw0_lt, hwe0⟩ := carry29_spec rw0
  have ⟨hw1_lt, hwe1⟩ := carry29_spec rw1
  have ⟨hw2_lt, hwe2⟩ := carry29_spec rw2
  have ⟨hw3_lt, hwe3⟩ := carry29_spec rw3
  have ⟨hw4_lt, hwe4⟩ := carry29_spec rw4
  have ⟨hw5_lt, hwe5⟩ := carry29_spec rw5
  have ⟨hw6_lt, hwe6⟩ := carry29_spec rw6
  have ⟨hw7_lt, hwe7⟩ := carry29_spec rw7
  have hov_lem : ∀ v r q : Nat, v ≤ B29 → r + B24 * q = v → q ≤ 32 := by
    intro v r q _ _; unfold B29 B24 at *; omega
  have hov : ov ≤ 32 := hov_lem v8 v8m ov hv8 hve8
  have hB24B29 : B24 * B29 ^ 8 = R := by decide
  have h4_eq : fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8) =
      fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8m) + ov * R := by
    have h8 : v8 * B29 ^ 8 = v8m * B29 ^ 8 + ov * R := by
      rw [← hB24B29, ← hve8, Nat.add_mul, Nat.mul_assoc, Nat.mul_left_comm B24 ov]
    dsimp only [fe9TupleVal]; rw [h8, ← Nat.add_assoc]
  have h4_w : fe9TupleVal (w0, w1, w2, w3, w4, w5, w6, w7, v8m + wc7) =
      fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8m) + ov * (8 * 2 ^ 29 + 977) := by
    have hc := carry_chain_8_nat B29 (v0 + ov * 977) (v1 + ov * 8)
      v2 v3 v4 v5 v6 v7 v8m wc0 wc1 wc2 wc3 wc4 wc5 wc6 wc7 w0 w1 w2 w3 w4 w5 w6 w7
      hwe0 hwe1 hwe2 hwe3 hwe4 hwe5 hwe6 hwe7
    dsimp only [fe9TupleVal]
    have hB29eq : (2 ^ 29 : Nat) = B29 := rfl
    rw [hB29eq]
    exact secp_stage4_nat B29 v0 v1 v2 v3 v4 v5 v6 v7 v8m ov
      w0 w1 w2 w3 w4 w5 w6 w7 wc7 hc
  have hw_lt : fe9TupleVal (w0, w1, w2, w3, w4, w5, w6, w7, v8m + wc7) < 2 * p_k1 := by
    have hbase : fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8m) < R :=
      fe9_canon_val_lt_R v0 v1 v2 v3 v4 v5 v6 v7 v8m
        hv0 hv1 hv2 hv3 hv4 hv5 hv6 hv7 hv8m_lt
    have hmargin : R + 32 * (8 * 2 ^ 29 + 977) ≤ 2 * p_k1 := by decide
    have hov_mul : ov * (8 * 2 ^ 29 + 977) ≤ 32 * (8 * 2 ^ 29 + 977) :=
      Nat.mul_le_mul_right _ hov
    rw [h4_w]
    exact Nat.lt_of_lt_of_le (Nat.add_lt_add_of_lt_of_le hbase hov_mul) hmargin
  have hmod : fe9TupleVal (w0, w1, w2, w3, w4, w5, w6, w7, v8m + wc7) % p_k1 =
      fe9TupleVal (v0, v1, v2, v3, v4, v5, v6, v7, v8) % p_k1 := by
    have h256 : R = p_k1 + (8 * 2 ^ 29 + 977) := by decide
    rw [h4_eq, h4_w]
    conv => rhs; rw [h256, Nat.mul_add, Nat.add_comm (ov * p_k1), ← Nat.add_assoc, Nat.add_mul_mod_self_right]
  exact ⟨⟨hw0_lt, hw1_lt, hw2_lt, hw3_lt, hw4_lt, hw5_lt, hw6_lt, hw7_lt⟩, hw_lt, hmod⟩

/-- **C12 (`fe9_secp_reduce_d17_sound`):**
    End-to-end limb-level proof of `fe9_secp_reduce_d17` (`libs/crypto_field/fe9.mbt:884-987`):
    for ANY 17 schoolbook limbs whose weighted sum is `< 2^512` (which holds automatically for
    every canonical 9×29-bit product `a * b` with `a, b < 2^256`, while
    `secp256k1_fe9_mul_no_u64_overflow` separately proves zero `UInt64` overflow in Stage 1),
    Stages 1–5 satisfy `h8 < 2^19`, `top < 2^28`, `ov ≤ 32`, `val(w) < 2 * p_k1`, and the
    canonical output satisfies `fe9CanonLimbs out`, `fe9TupleVal out < p_k1`, and
    `fe9TupleVal out = d17Val d0..d16 % p_k1`. -/
theorem fe9_secp_reduce_d17_sound
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let out := fe9SecpReduceD17 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    fe9CanonLimbs out ∧
    fe9TupleVal out < p_k1 ∧
    fe9TupleVal out = d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 % p_k1 := by
  have hst1 := d17_stage1_exact d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 hval_lt
  dsimp only [fe9SecpReduceD17, fe9SecpReduceD17WithC]
  rcases h1_def : fe9D17Stage1 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 with
    ⟨s0, s1, s2, s3, s4, s5, s6, s7, s8, h0, h1, h2, h3, h4, h5, h6, h7, h8⟩
  dsimp only; rw [h1_def] at hst1; dsimp only at hst1
  rcases hst1 with ⟨⟨hs0, hs1, hs2, hs3, hs4, hs5, hs6, hs7, hs8,
                     hh0, hh1, hh2, hh3, hh4, hh5, hh6, hh7, hh8⟩, h1_val⟩
  have hst2 := secpStage2_sound s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8
    hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8 hh0 hh1 hh2 hh3 hh4 hh5 hh6 hh7 hh8
  rcases h2_def : secpStage2 31264 s0 s1 s2 s3 s4 s5 s6 s7 s8 h0 h1 h2 h3 h4 h5 h6 h7 h8 with
    ⟨t0, t1, t2, t3, t4, t5, t6, t7, t8, top⟩
  dsimp only; rw [h2_def] at hst2; dsimp only at hst2
  rcases hst2 with ⟨⟨ht0, ht1, ht2, ht3, ht4, ht5, ht6, ht7, ht8, htop⟩, h2_val⟩
  have hst3 := secpStage3_sound t0 t1 t2 t3 t4 t5 t6 t7 t8 top
    ht0 ht1 ht2 ht3 ht4 ht5 ht6 ht7 ht8 htop
  rcases h3_def : secpStage3 31264 t0 t1 t2 t3 t4 t5 t6 t7 t8 top with
    ⟨v0, v1, v2, v3, v4, v5, v6, v7, v8⟩
  dsimp only; rw [h3_def] at hst3; dsimp only at hst3
  rcases hst3 with ⟨⟨hv0, hv1, hv2, hv3, hv4, hv5, hv6, hv7, hv8⟩, h3_val⟩
  have hst4 := secpStage4_sound v0 v1 v2 v3 v4 v5 v6 v7 v8
    hv0 hv1 hv2 hv3 hv4 hv5 hv6 hv7 hv8
  rcases h4_def : secpStage4 v0 v1 v2 v3 v4 v5 v6 v7 v8 with
    ⟨w0, w1, w2, w3, w4, w5, w6, w7, w8⟩
  dsimp only; rw [h4_def] at hst4; dsimp only at hst4
  rcases hst4 with ⟨⟨hw0, hw1, hw2, hw3, hw4, hw5, hw6, hw7⟩, hw_lt, h4_mod⟩
  have hcanon := fe9SecpStoreCanon_sound w0 w1 w2 w3 w4 w5 w6 w7 w8
    hw0 hw1 hw2 hw3 hw4 hw5 hw6 hw7 hw_lt
  refine ⟨hcanon.1, hcanon.2.1, hcanon.2.2.trans ?_⟩
  rw [h4_mod, h3_val, ← secp256k1_fold261_congruence, h2_val,
      ← secp256k1_fold261_congruence, ← h1_val]

/-- **C12 Negative Control (`fe9_secp_reduce_d17_mutate_31264_fails`):**
    Mutating `31264` to `31265` in `fe9_secp_reduce_d17` (`fe9.mbt:941`) FAILS modular
    congruence on a canonical bounded input (`d9 = 1`, all other `d_i = 0`). -/
theorem fe9_secp_reduce_d17_mutate_31264_fails :
    let v := d17Val 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0
    fe9TupleVal (fe9SecpReduceD17 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0) = v % p_k1 ∧
    fe9TupleVal (fe9SecpReduceD17WithC 31265 0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0) ≠ v % p_k1 := by
  decide

/-! ### Word-for-Word `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1588-1771`) -/

/-- Exact `18×29-bit` → `16×32-bit` unpack matching `libs/crypto_field/fe9.mbt:1645-1660`. -/
def fe9P256Unpack18x29To16x32
    (t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat ×
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let m32 := W32 - 1
  let c0 := (t0 ||| (t1 <<< 29)) &&& m32
  let c1 := ((t1 >>> 3) ||| (t2 <<< 26)) &&& m32
  let c2 := ((t2 >>> 6) ||| (t3 <<< 23)) &&& m32
  let c3 := ((t3 >>> 9) ||| (t4 <<< 20)) &&& m32
  let c4 := ((t4 >>> 12) ||| (t5 <<< 17)) &&& m32
  let c5 := ((t5 >>> 15) ||| (t6 <<< 14)) &&& m32
  let c6 := ((t6 >>> 18) ||| (t7 <<< 11)) &&& m32
  let c7 := ((t7 >>> 21) ||| (t8 <<< 8)) &&& m32
  let c8 := ((t8 >>> 24) ||| (t9 <<< 5)) &&& m32
  let c9 := ((t9 >>> 27) ||| (t10 <<< 2) ||| (t11 <<< 31)) &&& m32
  let c10 := ((t11 >>> 1) ||| (t12 <<< 28)) &&& m32
  let c11 := ((t12 >>> 4) ||| (t13 <<< 25)) &&& m32
  let c12 := ((t13 >>> 7) ||| (t14 <<< 22)) &&& m32
  let c13 := ((t14 >>> 10) ||| (t15 <<< 19)) &&& m32
  let c14 := ((t15 >>> 13) ||| (t16 <<< 16)) &&& m32
  let c15 := ((t16 >>> 16) ||| (t17 <<< 13)) &&& m32
  (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15)

/-- Exact `8×32-bit` → `9×29-bit` repack matching `libs/crypto_field/fe9.mbt:1762-1770`. -/
def fe9P256Repack8x32To9x29 (u0 u1 u2 u3 u4 u5 u6 u7 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  let m29 := B29 - 1
  (u0 &&& m29,
   ((u0 >>> 29) ||| (u1 <<< 3)) &&& m29,
   ((u1 >>> 26) ||| (u2 <<< 6)) &&& m29,
   ((u2 >>> 23) ||| (u3 <<< 9)) &&& m29,
   ((u3 >>> 20) ||| (u4 <<< 12)) &&& m29,
   ((u4 >>> 17) ||| (u5 <<< 15)) &&& m29,
   ((u5 >>> 14) ||| (u6 <<< 18)) &&& m29,
   ((u6 >>> 11) ||| (u7 <<< 21)) &&& m29,
   u7 >>> 8)

private theorem nat_pack2_mod (lo hi k m : Nat) (hlo : lo < 2 ^ k) (hkm : k ≤ m) :
    ((lo ||| (hi <<< k)) &&& (2 ^ m - 1)) = lo + (hi % 2 ^ (m - k)) * 2 ^ k := by
  have hor : lo ||| (hi <<< k) = (hi <<< k) + lo := by
    rw [Nat.or_comm]; exact nat_shl_or_eq_add hi lo k hlo
  rw [hor, Nat.and_two_pow_sub_one_eq_mod, Nat.shiftLeft_eq]
  have hpow : 2 ^ m = 2 ^ (m - k) * 2 ^ k := by rw [← Nat.pow_add]; congr 1; omega
  have hdiv := Nat.mod_add_div hi (2 ^ (m - k))
  have hrew : hi * 2 ^ k + lo = (lo + (hi % 2 ^ (m - k)) * 2 ^ k) + (hi / 2 ^ (m - k)) * 2 ^ m := by
    rw [hpow]
    have h1 : hi * 2 ^ k = (hi % 2 ^ (m - k) + 2 ^ (m - k) * (hi / 2 ^ (m - k))) * 2 ^ k := by
      rw [hdiv]
    rw [h1]; grind
  rw [hrew, Nat.add_mul_mod_self_right]
  have hlt : lo + (hi % 2 ^ (m - k)) * 2 ^ k < 2 ^ m := by
    have hmod_lt : hi % 2 ^ (m - k) < 2 ^ (m - k) := Nat.mod_lt _ (Nat.two_pow_pos _)
    have hle : (hi % 2 ^ (m - k)) * 2 ^ k + 2 ^ k ≤ 2 ^ (m - k) * 2 ^ k := by
      have : hi % 2 ^ (m - k) + 1 ≤ 2 ^ (m - k) := by omega
      have := Nat.mul_le_mul_right (2 ^ k) this
      simpa [Nat.add_mul] using this
    rw [hpow]; omega
  exact Nat.mod_eq_of_lt hlt

private theorem nat_pack3_c9 (a b c : Nat) (ha : a < 4) (hb : b < 2 ^ 29) :
    ((a ||| (b <<< 2) ||| (c <<< 31)) &&& (2 ^ 32 - 1)) = a + b * 4 + (c % 2) * 2 ^ 31 := by
  have h1 : a ||| (b <<< 2) = (b <<< 2) + a := by
    rw [Nat.or_comm]; exact nat_shl_or_eq_add b a 2 ha
  have h1_lt : (b <<< 2) + a < 2 ^ 31 := by rw [Nat.shiftLeft_eq]; omega
  rw [h1]
  have h2 := nat_pack2_mod ((b <<< 2) + a) c 31 32 h1_lt (by omega)
  rw [h2, Nat.shiftLeft_eq]
  omega

/-- **C12 (`fe9_p256_unpack_18x29_to_16x32_exact`):**
    Exact 512-bit value preservation of Stage 2 (`libs/crypto_field/fe9.mbt:1645-1660`):
    for all `t0..t16 < 2^29` and `t17 < 2^19`, the unpacked `c0..c15` satisfy `c_j < 2^32`
    and `∑ c_j * 2^(32*j) = ∑ t_i * 2^(29*i)`. -/
theorem fe9_p256_unpack_18x29_to_16x32_exact
    (t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17 : Nat)
    (ht0 : t0 < B29) (ht1 : t1 < B29) (ht2 : t2 < B29) (ht3 : t3 < B29)
    (ht4 : t4 < B29) (ht5 : t5 < B29) (ht6 : t6 < B29) (ht7 : t7 < B29)
    (ht8 : t8 < B29) (ht9 : t9 < B29) (ht10 : t10 < B29) (ht11 : t11 < B29)
    (ht12 : t12 < B29) (ht13 : t13 < B29) (ht14 : t14 < B29) (ht15 : t15 < B29)
    (ht16 : t16 < B29) (ht17 : t17 < 2 ^ 19) :
    let (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15) :=
      fe9P256Unpack18x29To16x32 t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
    (c0 < W32 ∧ c1 < W32 ∧ c2 < W32 ∧ c3 < W32 ∧ c4 < W32 ∧ c5 < W32 ∧ c6 < W32 ∧ c7 < W32 ∧
     c8 < W32 ∧ c9 < W32 ∧ c10 < W32 ∧ c11 < W32 ∧ c12 < W32 ∧ c13 < W32 ∧ c14 < W32 ∧ c15 < W32) ∧
    (c0 + c1 * W32 + c2 * W32 ^ 2 + c3 * W32 ^ 3 + c4 * W32 ^ 4 + c5 * W32 ^ 5 +
     c6 * W32 ^ 6 + c7 * W32 ^ 7 + c8 * W32 ^ 8 + c9 * W32 ^ 9 + c10 * W32 ^ 10 +
     c11 * W32 ^ 11 + c12 * W32 ^ 12 + c13 * W32 ^ 13 + c14 * W32 ^ 14 + c15 * W32 ^ 15 =
     t0 + t1 * B29 + t2 * B29 ^ 2 + t3 * B29 ^ 3 + t4 * B29 ^ 4 + t5 * B29 ^ 5 +
     t6 * B29 ^ 6 + t7 * B29 ^ 7 + t8 * B29 ^ 8 + t9 * B29 ^ 9 + t10 * B29 ^ 10 +
     t11 * B29 ^ 11 + t12 * B29 ^ 12 + t13 * B29 ^ 13 + t14 * B29 ^ 14 + t15 * B29 ^ 15 +
     t16 * B29 ^ 16 + t17 * B29 ^ 17) := by
  unfold fe9P256Unpack18x29To16x32
  dsimp only
  simp only [Nat.shiftRight_eq_div_pow, W32]
  have e0 := nat_pack2_mod t0 t1 29 32 (by unfold B29 at ht0; exact ht0) (by omega)
  have e1 := nat_pack2_mod (t1 / 2 ^ 3) t2 26 32 (by unfold B29 at ht1; omega) (by omega)
  have e2 := nat_pack2_mod (t2 / 2 ^ 6) t3 23 32 (by unfold B29 at ht2; omega) (by omega)
  have e3 := nat_pack2_mod (t3 / 2 ^ 9) t4 20 32 (by unfold B29 at ht3; omega) (by omega)
  have e4 := nat_pack2_mod (t4 / 2 ^ 12) t5 17 32 (by unfold B29 at ht4; omega) (by omega)
  have e5 := nat_pack2_mod (t5 / 2 ^ 15) t6 14 32 (by unfold B29 at ht5; omega) (by omega)
  have e6 := nat_pack2_mod (t6 / 2 ^ 18) t7 11 32 (by unfold B29 at ht6; omega) (by omega)
  have e7 := nat_pack2_mod (t7 / 2 ^ 21) t8 8 32 (by unfold B29 at ht7; omega) (by omega)
  have e8 := nat_pack2_mod (t8 / 2 ^ 24) t9 5 32 (by unfold B29 at ht8; omega) (by omega)
  have e9 := nat_pack3_c9 (t9 / 2 ^ 27) t10 t11 (by unfold B29 at ht9; omega) (by unfold B29 at ht10; exact ht10)
  have e10 := nat_pack2_mod (t11 / 2 ^ 1) t12 28 32 (by unfold B29 at ht11; omega) (by omega)
  have e11 := nat_pack2_mod (t12 / 2 ^ 4) t13 25 32 (by unfold B29 at ht12; omega) (by omega)
  have e12 := nat_pack2_mod (t13 / 2 ^ 7) t14 22 32 (by unfold B29 at ht13; omega) (by omega)
  have e13 := nat_pack2_mod (t14 / 2 ^ 10) t15 19 32 (by unfold B29 at ht14; omega) (by omega)
  have e14 := nat_pack2_mod (t15 / 2 ^ 13) t16 16 32 (by unfold B29 at ht15; omega) (by omega)
  have e15 := nat_pack2_mod (t16 / 2 ^ 16) t17 13 32 (by unfold B29 at ht16; omega) (by omega)
  rw [e0, e1, e2, e3, e4, e5, e6, e7, e8, e9, e10, e11, e12, e13, e14, e15]
  unfold B29 at *
  refine ⟨⟨by omega, by omega, by omega, by omega, by omega, by omega, by omega, by omega,
           by omega, by omega, by omega, by omega, by omega, by omega, by omega, by omega⟩, by omega⟩

/-- **C12 (`fe9_p256_repack_8x32_to_9x29_exact`):**
    Exact 256-bit value preservation of Stage 6 (`libs/crypto_field/fe9.mbt:1762-1770`):
    for all `u0..u7 < 2^32`, the repacked 9×29-bit limbs satisfy `fe9CanonLimbs` and
    exact equality `fe9TupleVal out = ∑ u_j * 2^(32*j)`. -/
theorem fe9_p256_repack_8x32_to_9x29_exact (u0 u1 u2 u3 u4 u5 u6 u7 : Nat)
    (hu0 : u0 < W32) (hu1 : u1 < W32) (hu2 : u2 < W32) (hu3 : u3 < W32)
    (hu4 : u4 < W32) (hu5 : u5 < W32) (hu6 : u6 < W32) (hu7 : u7 < W32) :
    let out := fe9P256Repack8x32To9x29 u0 u1 u2 u3 u4 u5 u6 u7
    fe9CanonLimbs out ∧
    fe9TupleVal out = u0 + u1 * W32 + u2 * W32 ^ 2 + u3 * W32 ^ 3 +
      u4 * W32 ^ 4 + u5 * W32 ^ 5 + u6 * W32 ^ 6 + u7 * W32 ^ 7 := by
  unfold fe9P256Repack8x32To9x29 fe9CanonLimbs fe9TupleVal
  dsimp only
  simp only [Nat.shiftRight_eq_div_pow, B29, B24, W32]
  have e0 : u0 &&& (2 ^ 29 - 1) = u0 % 2 ^ 29 := Nat.and_two_pow_sub_one_eq_mod u0 29
  have e1 := nat_pack2_mod (u0 / 2 ^ 29) u1 3 29 (by unfold W32 at hu0; omega) (by omega)
  have e2 := nat_pack2_mod (u1 / 2 ^ 26) u2 6 29 (by unfold W32 at hu1; omega) (by omega)
  have e3 := nat_pack2_mod (u2 / 2 ^ 23) u3 9 29 (by unfold W32 at hu2; omega) (by omega)
  have e4 := nat_pack2_mod (u3 / 2 ^ 20) u4 12 29 (by unfold W32 at hu3; omega) (by omega)
  have e5 := nat_pack2_mod (u4 / 2 ^ 17) u5 15 29 (by unfold W32 at hu4; omega) (by omega)
  have e6 := nat_pack2_mod (u5 / 2 ^ 14) u6 18 29 (by unfold W32 at hu5; omega) (by omega)
  have e7 := nat_pack2_mod (u6 / 2 ^ 11) u7 21 29 (by unfold W32 at hu6; omega) (by omega)
  rw [e0, e1, e2, e3, e4, e5, e6, e7]
  unfold W32 at *
  refine ⟨⟨by omega, by omega, by omega, by omega, by omega, by omega, by omega, by omega, by omega⟩, by omega⟩

/-- Signed Euclidean 32-bit split `(x % W, x / W)` matching arithmetic right shift `>> 32`
    and unsigned low-32-bit mask `& 0xFFFFFFFF` (`fe9.mbt:1663-1759`). -/
def edivModW (W x : Int) : Int × Int := (x % W, x / W)

private theorem edivModW_spec {W x r q : Int} (hW : 0 < W) (h : edivModW W x = (r, q)) :
    (0 ≤ r ∧ r < W) ∧ r + W * q = x := by
  have hr : r = x % W := (Prod.mk.inj h).1.symm
  have hq : q = x / W := (Prod.mk.inj h).2.symm
  rw [hr, hq]
  exact ⟨⟨Int.emod_nonneg x (by omega), Int.emod_lt_of_pos x hW⟩, Int.emod_add_mul_ediv x W⟩

/-- Stage 3 of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1663-1692`):
    signed NIST P-256 Solinas 16→8 word matrix fold with carry propagation. -/
def p256Stage3 (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int) :
    Int × Int × Int × Int × Int × Int × Int × Int × Int :=
  let W : Int := W32
  let (a0, q0) := edivModW W (c0 + c8 + c9 - c11 - c12 - c13 - c14)
  let (a1, q1) := edivModW W (c1 + c9 + c10 - c12 - c13 - c14 - c15 + q0)
  let (a2, q2) := edivModW W (c2 + c10 + c11 - c13 - c14 - c15 + q1)
  let (a3, q3) := edivModW W (c3 + 2 * c11 + 2 * c12 + c13 - c15 - c8 - c9 + q2)
  let (a4, q4) := edivModW W (c4 + 2 * c12 + 2 * c13 + c14 - c9 - c10 + q3)
  let (a5, q5) := edivModW W (c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11 + q4)
  let (a6, q6) := edivModW W (c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9 + q5)
  let (a7, k)  := edivModW W (c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13 + q6)
  (a0, a1, a2, a3, a4, a5, a6, a7, k)

/-- Stage 4 of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1695-1705`):
    folds top carry `k * 2^256 ≡ k * (2^224 - 2^192 - 2^96 + 1) (mod p_256)`. -/
def p256Stage4 (a0 a1 a2 a3 a4 a5 a6 a7 k : Int) :
    Int × Int × Int × Int × Int × Int × Int × Int × Int :=
  let W : Int := W32
  let (b0, qb0) := edivModW W (a0 + k)
  let (b1, qb1) := edivModW W (a1 + qb0)
  let (b2, qb2) := edivModW W (a2 + qb1)
  let (b3, qb3) := edivModW W (a3 - k + qb2)
  let (b4, qb4) := edivModW W (a4 + qb3)
  let (b5, qb5) := edivModW W (a5 + qb4)
  let (b6, qb6) := edivModW W (a6 - k + qb5)
  let (b7, k2)  := edivModW W (a7 + k + qb6)
  (b0, b1, b2, b3, b4, b5, b6, b7, k2)

/-- Stage 5A of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1708-1729`):
    conditionally adds `p_256` when `k2 < 0` (`includeAdd1 = true` is the shipped code). -/
def p256Stage5a (includeAdd1 : Bool) (b0 b1 b2 b3 b4 b5 b6 b7 k2 : Int) :
    Int × Int × Int × Int × Int × Int × Int × Int × Int :=
  let W : Int := W32
  let add_f : Int := if k2 < 0 then W - 1 else 0
  let add_1 : Int := if includeAdd1 then (if k2 < 0 then 1 else 0) else 0
  let (v0, qn0) := edivModW W (b0 + add_f)
  let (v1, qn1) := edivModW W (b1 + add_f + qn0)
  let (v2, qn2) := edivModW W (b2 + add_f + qn1)
  let (v3, qn3) := edivModW W (b3 + qn2)
  let (v4, qn4) := edivModW W (b4 + qn3)
  let (v5, qn5) := edivModW W (b5 + qn4)
  let (v6, qn6) := edivModW W (b6 + add_1 + qn5)
  let (v7, qn7) := edivModW W (b7 + add_f + qn6)
  (v0, v1, v2, v3, v4, v5, v6, v7, (k2 + qn7) % 2)

/-- Stage 5B of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1732-1759`):
    conditionally subtracts `p_256` when `V5a ≥ p_256`. -/
def p256Stage5b (v0 v1 v2 v3 v4 v5 v6 v7 top_carry : Int) :
    Int × Int × Int × Int × Int × Int × Int × Int :=
  let W : Int := W32
  let (s0, qs0) := edivModW W (v0 - (W - 1))
  let (s1, qs1) := edivModW W (v1 - (W - 1) + qs0)
  let (s2, qs2) := edivModW W (v2 - (W - 1) + qs1)
  let (s3, qs3) := edivModW W (v3 + qs2)
  let (s4, qs4) := edivModW W (v4 + qs3)
  let (s5, qs5) := edivModW W (v5 + qs4)
  let (s6, qs6) := edivModW W (v6 - 1 + qs5)
  let (s7, qs7) := edivModW W (v7 - (W - 1) + qs6)
  if top_carry + qs7 < 0 then (v0, v1, v2, v3, v4, v5, v6, v7)
  else (s0, s1, s2, s3, s4, s5, s6, s7)

/-- Stages 3–5 of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1663-1759`),
    returning `(u0, u1, u2, u3, u4, u5, u6, u7, k, k2)` over `Int` so both the
    carry bounds `k ∈ [-4, 4]`, `k2 ∈ {-1, 0, 1}` and canonical output words are
    directly verified. -/
def fe9P256SolinasStages345WithCarries (includeAdd1 : Bool)
    (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int) :
    Int × Int × Int × Int × Int × Int × Int × Int × Int × Int :=
  let (a0, a1, a2, a3, a4, a5, a6, a7, k) :=
    p256Stage3 c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
  let (b0, b1, b2, b3, b4, b5, b6, b7, k2) :=
    p256Stage4 a0 a1 a2 a3 a4 a5 a6 a7 k
  let (v0, v1, v2, v3, v4, v5, v6, v7, top_carry) :=
    p256Stage5a includeAdd1 b0 b1 b2 b3 b4 b5 b6 b7 k2
  let (u0, u1, u2, u3, u4, u5, u6, u7) :=
    p256Stage5b v0 v1 v2 v3 v4 v5 v6 v7 top_carry
  (u0, u1, u2, u3, u4, u5, u6, u7, k, k2)

/-- Word-for-word Lean 4 model of `fe9_p256_reduce_d17` (`libs/crypto_field/fe9.mbt:1588-1771`).
    `includeAdd1 = true` is the shipped code (`n6 = (b6 & M32) + add_1 + (n5 >> 32)` at `:1710, :1717`);
    `includeAdd1 = false` is the seeded mutant omitting `+ add_1` at `fe9.mbt:1717`. -/
def fe9P256ReduceD17WithAdd1 (includeAdd1 : Bool)
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat) :
    Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat × Nat :=
  -- Stage 1 (`fe9.mbt:1609-1642`)
  let (t0, t1, t2, t3, t4, t5, t6, t7, t8, t9, t10, t11, t12, t13, t14, t15, t16, t17) :=
    fe9D17Stage1 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
  -- Stage 2 (`fe9.mbt:1645-1660`)
  let (c0n, c1n, c2n, c3n, c4n, c5n, c6n, c7n, c8n, c9n, c10n, c11n, c12n, c13n, c14n, c15n) :=
    fe9P256Unpack18x29To16x32 t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
  -- Stages 3–5 (`fe9.mbt:1663-1759`)
  let (u0, u1, u2, u3, u4, u5, u6, u7, _, _) :=
    fe9P256SolinasStages345WithCarries includeAdd1
      c0n c1n c2n c3n c4n c5n c6n c7n c8n c9n c10n c11n c12n c13n c14n c15n
  -- Stage 6 (`fe9.mbt:1762-1770`)
  fe9P256Repack8x32To9x29 u0.toNat u1.toNat u2.toNat u3.toNat u4.toNat u5.toNat u6.toNat u7.toNat

/-- Shipped `fe9_p256_reduce_d17` (`includeAdd1 = true`, `libs/crypto_field/fe9.mbt:1588-1771`). -/
def fe9P256ReduceD17 := fe9P256ReduceD17WithAdd1 true

private theorem carry_chain_8_int (W : Int)
    (d0 d1 d2 d3 d4 d5 d6 d7 c0 c1 c2 c3 c4 c5 c6 c7 r0 r1 r2 r3 r4 r5 r6 r7 : Int)
    (h0 : r0 + W * c0 = d0)
    (h1 : r1 + W * c1 = d1 + c0)
    (h2 : r2 + W * c2 = d2 + c1)
    (h3 : r3 + W * c3 = d3 + c2)
    (h4 : r4 + W * c4 = d4 + c3)
    (h5 : r5 + W * c5 = d5 + c4)
    (h6 : r6 + W * c6 = d6 + c5)
    (h7 : r7 + W * c7 = d7 + c6) :
    r0 + r1 * W + r2 * W ^ 2 + r3 * W ^ 3 + r4 * W ^ 4 + r5 * W ^ 5 + r6 * W ^ 6 + r7 * W ^ 7 +
      c7 * W ^ 8 =
    d0 + d1 * W + d2 * W ^ 2 + d3 * W ^ 3 + d4 * W ^ 4 + d5 * W ^ 5 + d6 * W ^ 6 + d7 * W ^ 7 := by
  grind

private theorem int_quot_bounds (x r q lo hi W : Int) (hW : 0 < W)
    (hr : 0 ≤ r ∧ r < W) (heq : r + W * q = x)
    (hlo : lo * W ≤ x) (hhi : x < (hi + 1) * W) : lo ≤ q ∧ q ≤ hi := by
  constructor
  · by_cases hlt : q < lo
    · have hle : q ≤ lo - 1 := by omega
      have hmul : W * q ≤ W * (lo - 1) := Int.mul_le_mul_of_nonneg_left hle (by omega)
      have hrew : W * (lo - 1) = lo * W - W := by grind
      omega
    · omega
  · by_cases hgt : hi < q
    · have hge : hi + 1 ≤ q := by omega
      have hmul : W * (hi + 1) ≤ W * q := Int.mul_le_mul_of_nonneg_left hge (by omega)
      have hrew : W * (hi + 1) = (hi + 1) * W := by grind
      omega
    · omega

private theorem int_words8_range (W : Int) (hW : 0 < W)
    (w0 w1 w2 w3 w4 w5 w6 w7 : Int)
    (h0 : 0 ≤ w0 ∧ w0 < W) (h1 : 0 ≤ w1 ∧ w1 < W) (h2 : 0 ≤ w2 ∧ w2 < W) (h3 : 0 ≤ w3 ∧ w3 < W)
    (h4 : 0 ≤ w4 ∧ w4 < W) (h5 : 0 ≤ w5 ∧ w5 < W) (h6 : 0 ≤ w6 ∧ w6 < W) (h7 : 0 ≤ w7 ∧ w7 < W) :
    0 ≤ w0 + w1 * W + w2 * W ^ 2 + w3 * W ^ 3 + w4 * W ^ 4 + w5 * W ^ 5 + w6 * W ^ 6 + w7 * W ^ 7 ∧
    w0 + w1 * W + w2 * W ^ 2 + w3 * W ^ 3 + w4 * W ^ 4 + w5 * W ^ 5 + w6 * W ^ 6 + w7 * W ^ 7 < W ^ 8 := by
  have step : ∀ a b : Int, 0 ≤ a → a < W → ∀ K : Int, 0 ≤ K → 0 ≤ b → b < K →
      0 ≤ a + b * W ∧ a + b * W < K * W := by
    intro a b ha1 ha2 K hK hb1 hb2
    have hm1 : 0 ≤ b * W := Int.mul_nonneg hb1 (by omega)
    have hm2 : (b + 1) * W ≤ K * W := Int.mul_le_mul_of_nonneg_right (by omega) (by omega)
    have hrew : (b + 1) * W = b * W + W := by grind
    omega
  have h1w : ∀ n : Nat, (0 : Int) ≤ W ^ n := fun n => by
    induction n with
    | zero => simp
    | succ k ih => rw [Int.pow_succ]; exact Int.mul_nonneg ih (by omega)
  have s6 := step w6 w7 h6.1 h6.2 W (by omega) h7.1 h7.2
  have p6 : 0 ≤ w6 + w7 * W ∧ w6 + w7 * W < W ^ 2 := by
    simpa [show W ^ 2 = W * W by grind] using s6
  have p5 : 0 ≤ w5 + (w6 + w7 * W) * W ∧ w5 + (w6 + w7 * W) * W < W ^ 3 := by
    have := step w5 (w6 + w7 * W) h5.1 h5.2 (W ^ 2) (h1w 2) p6.1 p6.2
    simpa [show W ^ 3 = W ^ 2 * W by grind] using this
  have p4 := step w4 (w5 + (w6 + w7 * W) * W) h4.1 h4.2 (W ^ 3) (h1w 3) p5.1 p5.2
  have p4' : 0 ≤ w4 + (w5 + (w6 + w7 * W) * W) * W ∧ w4 + (w5 + (w6 + w7 * W) * W) * W < W ^ 4 := by
    simpa [show W ^ 4 = W ^ 3 * W by grind] using p4
  have p3 := step w3 _ h3.1 h3.2 (W ^ 4) (h1w 4) p4'.1 p4'.2
  have p3' : 0 ≤ w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W ∧
      w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W < W ^ 5 := by
    simpa [show W ^ 5 = W ^ 4 * W by grind] using p3
  have p2 := step w2 _ h2.1 h2.2 (W ^ 5) (h1w 5) p3'.1 p3'.2
  have p2' : 0 ≤ w2 + (w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W) * W ∧
      w2 + (w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W) * W < W ^ 6 := by
    simpa [show W ^ 6 = W ^ 5 * W by grind] using p2
  have p1 := step w1 _ h1.1 h1.2 (W ^ 6) (h1w 6) p2'.1 p2'.2
  have p1' : 0 ≤ w1 + (w2 + (w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W) * W) * W ∧
      w1 + (w2 + (w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W) * W) * W < W ^ 7 := by
    simpa [show W ^ 7 = W ^ 6 * W by grind] using p1
  have p0 := step w0 _ h0.1 h0.2 (W ^ 7) (h1w 7) p1'.1 p1'.2
  have hhorner : w0 + (w1 + (w2 + (w3 + (w4 + (w5 + (w6 + w7 * W) * W) * W) * W) * W) * W) * W =
      w0 + w1 * W + w2 * W ^ 2 + w3 * W ^ 3 + w4 * W ^ 4 + w5 * W ^ 5 + w6 * W ^ 6 + w7 * W ^ 7 := by
    grind
  have hpow8 : W ^ 7 * W = W ^ 8 := by grind
  rw [hhorner, hpow8] at p0
  exact p0

private theorem p256Stage3_sound
    (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int)
    (hc0 : 0 ≤ c0 ∧ c0 < W32) (hc1 : 0 ≤ c1 ∧ c1 < W32)
    (hc2 : 0 ≤ c2 ∧ c2 < W32) (hc3 : 0 ≤ c3 ∧ c3 < W32)
    (hc4 : 0 ≤ c4 ∧ c4 < W32) (hc5 : 0 ≤ c5 ∧ c5 < W32)
    (hc6 : 0 ≤ c6 ∧ c6 < W32) (hc7 : 0 ≤ c7 ∧ c7 < W32)
    (hc8 : 0 ≤ c8 ∧ c8 < W32) (hc9 : 0 ≤ c9 ∧ c9 < W32)
    (hc10 : 0 ≤ c10 ∧ c10 < W32) (hc11 : 0 ≤ c11 ∧ c11 < W32)
    (hc12 : 0 ≤ c12 ∧ c12 < W32) (hc13 : 0 ≤ c13 ∧ c13 < W32)
    (hc14 : 0 ≤ c14 ∧ c14 < W32) (hc15 : 0 ≤ c15 ∧ c15 < W32) :
    let W : Int := W32
    let p : Int := p_256
    let raw := c0 + c1 * W + c2 * W ^ 2 + c3 * W ^ 3 + c4 * W ^ 4 + c5 * W ^ 5 +
               c6 * W ^ 6 + c7 * W ^ 7 + c8 * W ^ 8 + c9 * W ^ 9 + c10 * W ^ 10 +
               c11 * W ^ 11 + c12 * W ^ 12 + c13 * W ^ 13 + c14 * W ^ 14 + c15 * W ^ 15
    let (a0, a1, a2, a3, a4, a5, a6, a7, k) :=
      p256Stage3 c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    (0 ≤ a0 ∧ a0 < W ∧ 0 ≤ a1 ∧ a1 < W ∧ 0 ≤ a2 ∧ a2 < W ∧ 0 ≤ a3 ∧ a3 < W ∧
     0 ≤ a4 ∧ a4 < W ∧ 0 ≤ a5 ∧ a5 < W ∧ 0 ≤ a6 ∧ a6 < W ∧ 0 ≤ a7 ∧ a7 < W) ∧
    (-4 ≤ k ∧ k ≤ 4) ∧
    (a0 + a1 * W + a2 * W ^ 2 + a3 * W ^ 3 + a4 * W ^ 4 + a5 * W ^ 5 + a6 * W ^ 6 + a7 * W ^ 7 +
      k * W ^ 8) % p = raw % p := by
  have hWpos : (0 : Int) < W32 := by decide
  have hb3_lo4_hi2 : ∀ x0 x1 x2 y0 y1 y2 y3 : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) → (0 ≤ y2 ∧ y2 < W32) → (0 ≤ y3 ∧ y3 < W32) →
      (-4 : Int) * W32 ≤ x0 + x1 + x2 - y0 - y1 - y2 - y3 ∧
      x0 + x1 + x2 - y0 - y1 - y2 - y3 < (2 + 1 : Int) * W32 := by
    intros; omega
  have hb3_q1 : ∀ x0 x1 x2 y0 y1 y2 y3 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) → (0 ≤ y2 ∧ y2 < W32) → (0 ≤ y3 ∧ y3 < W32) →
      (-4 ≤ q ∧ q ≤ 2) →
      (-4 : Int) * W32 ≤ x0 + x1 + x2 - y0 - y1 - y2 - y3 + q ∧
      x0 + x1 + x2 - y0 - y1 - y2 - y3 + q < (2 + 1 : Int) * W32 := by
    intros; omega
  have hb3_q2 : ∀ x0 x1 x2 y0 y1 y2 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) → (0 ≤ y2 ∧ y2 < W32) →
      (-4 ≤ q ∧ q ≤ 2) →
      (-4 : Int) * W32 ≤ x0 + x1 + x2 - y0 - y1 - y2 + q ∧
      x0 + x1 + x2 - y0 - y1 - y2 + q < (2 + 1 : Int) * W32 := by
    intros; omega
  have hb3_q3 : ∀ x0 x1 x2 x3 y0 y1 y2 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) → (0 ≤ x3 ∧ x3 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) → (0 ≤ y2 ∧ y2 < W32) →
      (-4 ≤ q ∧ q ≤ 2) →
      (-4 : Int) * W32 ≤ x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 - y2 + q ∧
      x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 - y2 + q < (5 + 1 : Int) * W32 := by
    intros; omega
  have hb3_q4 : ∀ x0 x1 x2 x3 y0 y1 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) → (0 ≤ x3 ∧ x3 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) →
      (-4 ≤ q ∧ q ≤ 5) →
      (-3 : Int) * W32 ≤ x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 + q ∧
      x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 + q < (5 + 1 : Int) * W32 := by
    intros; unfold W32 at *; omega
  have hb3_q5 : ∀ x0 x1 x2 x3 y0 y1 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) → (0 ≤ x3 ∧ x3 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) →
      (-3 ≤ q ∧ q ≤ 5) →
      (-3 : Int) * W32 ≤ x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 + q ∧
      x0 + 2 * x1 + 2 * x2 + x3 - y0 - y1 + q < (5 + 1 : Int) * W32 := by
    intros; unfold W32 at *; omega
  have hb3_q6 : ∀ x0 x1 x2 x3 y0 y1 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) → (0 ≤ x3 ∧ x3 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) →
      (-3 ≤ q ∧ q ≤ 5) →
      (-3 : Int) * W32 ≤ x0 + x1 + 3 * x2 + 2 * x3 - y0 - y1 + q ∧
      x0 + x1 + 3 * x2 + 2 * x3 - y0 - y1 + q < (6 + 1 : Int) * W32 := by
    intros; unfold W32 at *; omega
  have hb3_k_lo : ∀ x0 x1 x2 y0 y1 y2 y3 q : Int,
      (0 ≤ x0 ∧ x0 < W32) → (0 ≤ x1 ∧ x1 < W32) → (0 ≤ x2 ∧ x2 < W32) →
      (0 ≤ y0 ∧ y0 < W32) → (0 ≤ y1 ∧ y1 < W32) → (0 ≤ y2 ∧ y2 < W32) → (0 ≤ y3 ∧ y3 < W32) →
      (-3 ≤ q ∧ q ≤ 6) →
      (-4 : Int) * W32 ≤ x0 + x1 + 3 * x2 - y0 - y1 - y2 - y3 + q := by
    intros; unfold W32 at *; omega
  have hb3_k_hi : ∀ c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 a5 q4 q5 a6 q6 : Int,
      (0 ≤ c5 ∧ c5 < W32) → (0 ≤ c6 ∧ c6 < W32) → (0 ≤ c7 ∧ c7 < W32) → (0 ≤ c8 ∧ c8 < W32) →
      (0 ≤ c9 ∧ c9 < W32) → (0 ≤ c10 ∧ c10 < W32) → (0 ≤ c11 ∧ c11 < W32) → (0 ≤ c12 ∧ c12 < W32) →
      (0 ≤ c13 ∧ c13 < W32) → (0 ≤ c14 ∧ c14 < W32) → (0 ≤ c15 ∧ c15 < W32) →
      (0 ≤ a5 ∧ a5 < W32) → (0 ≤ a6 ∧ a6 < W32) →
      (-3 ≤ q4 ∧ q4 ≤ 5) → (-3 ≤ q5 ∧ q5 ≤ 5) → (-3 ≤ q6 ∧ q6 ≤ 6) →
      a5 + (W32 : Int) * q5 = c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11 + q4 →
      a6 + (W32 : Int) * q6 = c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9 + q5 →
      c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13 + q6 < (4 + 1 : Int) * W32 := by
    intro c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 a5 q4 q5 a6 q6
      hc5 hc6 hc7 hc8 hc9 hc10 hc11 hc12 hc13 hc14 hc15 ha5 ha6 hq4 hq5 hq6 he5 he6
    unfold W32 at *
    by_cases h5 : q5 = 5
    · rw [h5] at he5; clear he6; omega
    · by_cases h6le4 : q6 ≤ 4
      · clear he5 he6; omega
      · by_cases h6eq5 : q6 = 5
        · rw [h6eq5] at he6; clear he5; omega
        · have h6eq6 : q6 = 6 := by clear he5 he6; omega
          rw [h6eq6] at he6; clear he5; omega
  dsimp only [p256Stage3]
  rcases ra0 : edivModW W32 (c0 + c8 + c9 - c11 - c12 - c13 - c14) with ⟨a0, q0⟩; dsimp only
  rcases ra1 : edivModW W32 (c1 + c9 + c10 - c12 - c13 - c14 - c15 + q0) with ⟨a1, q1⟩; dsimp only
  rcases ra2 : edivModW W32 (c2 + c10 + c11 - c13 - c14 - c15 + q1) with ⟨a2, q2⟩; dsimp only
  rcases ra3 : edivModW W32 (c3 + 2 * c11 + 2 * c12 + c13 - c15 - c8 - c9 + q2) with ⟨a3, q3⟩; dsimp only
  rcases ra4 : edivModW W32 (c4 + 2 * c12 + 2 * c13 + c14 - c9 - c10 + q3) with ⟨a4, q4⟩; dsimp only
  rcases ra5 : edivModW W32 (c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11 + q4) with ⟨a5, q5⟩; dsimp only
  rcases ra6 : edivModW W32 (c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9 + q5) with ⟨a6, q6⟩; dsimp only
  rcases ra7 : edivModW W32 (c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13 + q6) with ⟨a7, k⟩; dsimp only
  have ⟨ha0_r, ha0_e⟩ := edivModW_spec hWpos ra0
  have ⟨ha1_r, ha1_e⟩ := edivModW_spec hWpos ra1
  have ⟨ha2_r, ha2_e⟩ := edivModW_spec hWpos ra2
  have ⟨ha3_r, ha3_e⟩ := edivModW_spec hWpos ra3
  have ⟨ha4_r, ha4_e⟩ := edivModW_spec hWpos ra4
  have ⟨ha5_r, ha5_e⟩ := edivModW_spec hWpos ra5
  have ⟨ha6_r, ha6_e⟩ := edivModW_spec hWpos ra6
  have ⟨ha7_r, ha7_e⟩ := edivModW_spec hWpos ra7
  have hcol_eq :
      a0 + a1 * (W32 : Int) + a2 * (W32 : Int) ^ 2 + a3 * (W32 : Int) ^ 3 +
      a4 * (W32 : Int) ^ 4 + a5 * (W32 : Int) ^ 5 + a6 * (W32 : Int) ^ 6 + a7 * (W32 : Int) ^ 7 +
      k * (W32 : Int) ^ 8 =
      (c0 + c8 + c9 - c11 - c12 - c13 - c14) +
      (c1 + c9 + c10 - c12 - c13 - c14 - c15) * W32 +
      (c2 + c10 + c11 - c13 - c14 - c15) * (W32 : Int) ^ 2 +
      (c3 + 2 * c11 + 2 * c12 + c13 - c15 - c8 - c9) * (W32 : Int) ^ 3 +
      (c4 + 2 * c12 + 2 * c13 + c14 - c9 - c10) * (W32 : Int) ^ 4 +
      (c5 + 2 * c13 + 2 * c14 + c15 - c10 - c11) * (W32 : Int) ^ 5 +
      (c6 + c13 + 3 * c14 + 2 * c15 - c8 - c9) * (W32 : Int) ^ 6 +
      (c7 + c8 + 3 * c15 - c10 - c11 - c12 - c13) * (W32 : Int) ^ 7 :=
    carry_chain_8_int W32 _ _ _ _ _ _ _ _
      q0 q1 q2 q3 q4 q5 q6 k a0 a1 a2 a3 a4 a5 a6 a7
      ha0_e ha1_e ha2_e ha3_e ha4_e ha5_e ha6_e ha7_e
  have h0b := hb3_lo4_hi2 c0 c8 c9 c11 c12 c13 c14 hc0 hc8 hc9 hc11 hc12 hc13 hc14
  have hq0 : -4 ≤ q0 ∧ q0 ≤ 2 := int_quot_bounds _ a0 q0 (-4) 2 W32 hWpos ha0_r ha0_e h0b.1 h0b.2
  have h1b := hb3_q1 c1 c9 c10 c12 c13 c14 c15 q0 hc1 hc9 hc10 hc12 hc13 hc14 hc15 hq0
  have hq1 : -4 ≤ q1 ∧ q1 ≤ 2 := int_quot_bounds _ a1 q1 (-4) 2 W32 hWpos ha1_r ha1_e h1b.1 h1b.2
  have h2b := hb3_q2 c2 c10 c11 c13 c14 c15 q1 hc2 hc10 hc11 hc13 hc14 hc15 hq1
  have hq2 : -4 ≤ q2 ∧ q2 ≤ 2 := int_quot_bounds _ a2 q2 (-4) 2 W32 hWpos ha2_r ha2_e h2b.1 h2b.2
  have h3b := hb3_q3 c3 c11 c12 c13 c15 c8 c9 q2 hc3 hc11 hc12 hc13 hc15 hc8 hc9 hq2
  have hq3 : -4 ≤ q3 ∧ q3 ≤ 5 := int_quot_bounds _ a3 q3 (-4) 5 W32 hWpos ha3_r ha3_e h3b.1 h3b.2
  have h4b := hb3_q4 c4 c12 c13 c14 c9 c10 q3 hc4 hc12 hc13 hc14 hc9 hc10 hq3
  have hq4 : -3 ≤ q4 ∧ q4 ≤ 5 := int_quot_bounds _ a4 q4 (-3) 5 W32 hWpos ha4_r ha4_e h4b.1 h4b.2
  have h5b := hb3_q5 c5 c13 c14 c15 c10 c11 q4 hc5 hc13 hc14 hc15 hc10 hc11 hq4
  have hq5 : -3 ≤ q5 ∧ q5 ≤ 5 := int_quot_bounds _ a5 q5 (-3) 5 W32 hWpos ha5_r ha5_e h5b.1 h5b.2
  have h6b := hb3_q6 c6 c13 c14 c15 c8 c9 q5 hc6 hc13 hc14 hc15 hc8 hc9 hq5
  have hq6 : -3 ≤ q6 ∧ q6 ≤ 6 := int_quot_bounds _ a6 q6 (-3) 6 W32 hWpos ha6_r ha6_e h6b.1 h6b.2
  have hk_bounds : -4 ≤ k ∧ k ≤ 4 :=
    int_quot_bounds _ a7 k (-4) 4 W32 hWpos ha7_r ha7_e
      (hb3_k_lo c7 c8 c15 c10 c11 c12 c13 q6 hc7 hc8 hc15 hc10 hc11 hc12 hc13 hq6)
      (hb3_k_hi c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 a5 q4 q5 a6 q6
        hc5 hc6 hc7 hc8 hc9 hc10 hc11 hc12 hc13 hc14 hc15 ha5_r ha6_r hq4 hq5 hq6 ha5_e ha6_e)
  have hmod : (a0 + a1 * (W32 : Int) + a2 * (W32 : Int) ^ 2 + a3 * (W32 : Int) ^ 3 +
      a4 * (W32 : Int) ^ 4 + a5 * (W32 : Int) ^ 5 + a6 * (W32 : Int) ^ 6 + a7 * (W32 : Int) ^ 7 +
      k * (W32 : Int) ^ 8) % (p_256 : Int) =
      (c0 + c1 * (W32 : Int) + c2 * (W32 : Int) ^ 2 + c3 * (W32 : Int) ^ 3 +
       c4 * (W32 : Int) ^ 4 + c5 * (W32 : Int) ^ 5 + c6 * (W32 : Int) ^ 6 + c7 * (W32 : Int) ^ 7 +
       c8 * (W32 : Int) ^ 8 + c9 * (W32 : Int) ^ 9 + c10 * (W32 : Int) ^ 10 + c11 * (W32 : Int) ^ 11 +
       c12 * (W32 : Int) ^ 12 + c13 * (W32 : Int) ^ 13 + c14 * (W32 : Int) ^ 14 + c15 * (W32 : Int) ^ 15) % (p_256 : Int) := by
    rw [hcol_eq]
    exact (p256_solinas_16word_matrix_sound c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15).symm
  exact ⟨⟨ha0_r.1, ha0_r.2, ha1_r.1, ha1_r.2, ha2_r.1, ha2_r.2, ha3_r.1, ha3_r.2,
          ha4_r.1, ha4_r.2, ha5_r.1, ha5_r.2, ha6_r.1, ha6_r.2, ha7_r.1, ha7_r.2⟩,
         hk_bounds, hmod⟩

private theorem p256_stage4_poly (W a0 a1 a2 a3 a4 a5 a6 a7 b0 b1 b2 b3 b4 b5 b6 b7 k k2 : Int)
    (hC : b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8 =
          (a0 + k) + a1 * W + a2 * W ^ 2 + (a3 - k) * W ^ 3 + a4 * W ^ 4 + a5 * W ^ 5 + (a6 - k) * W ^ 6 + (a7 + k) * W ^ 7) :
    b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8 =
    (a0 + a1 * W + a2 * W ^ 2 + a3 * W ^ 3 + a4 * W ^ 4 + a5 * W ^ 5 + a6 * W ^ 6 + a7 * W ^ 7) +
    k * (W ^ 7 - W ^ 6 - W ^ 3 + 1) := by
  rw [hC]; grind

private theorem p256_stage5a_neg_poly (W b0 b1 b2 b3 b4 b5 b6 b7 v0 v1 v2 v3 v4 v5 v6 v7 qn7 k2 : Int)
    (hC : v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + qn7 * W ^ 8 =
          (b0 + (W - 1)) + (b1 + (W - 1)) * W + (b2 + (W - 1)) * W ^ 2 + b3 * W ^ 3 +
          b4 * W ^ 4 + b5 * W ^ 5 + (b6 + 1) * W ^ 6 + (b7 + (W - 1)) * W ^ 7) :
    v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + (k2 + qn7) * W ^ 8 =
    (b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8) +
    ((W - 1) + (W - 1) * W + (W - 1) * W ^ 2 + 1 * W ^ 6 + (W - 1) * W ^ 7) := by
  grind

private theorem p256_stage5a_nonneg_poly (W b0 b1 b2 b3 b4 b5 b6 b7 v0 v1 v2 v3 v4 v5 v6 v7 qn7 k2 : Int)
    (hC : v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + qn7 * W ^ 8 =
          (b0 + 0) + (b1 + 0) * W + (b2 + 0) * W ^ 2 + b3 * W ^ 3 +
          b4 * W ^ 4 + b5 * W ^ 5 + (b6 + 0) * W ^ 6 + (b7 + 0) * W ^ 7) :
    v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + (k2 + qn7) * W ^ 8 =
    (b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8) + 0 := by
  grind

private theorem p256_stage5b_poly (W v0 v1 v2 v3 v4 v5 v6 v7 s0 s1 s2 s3 s4 s5 s6 s7 qs7 top_carry : Int)
    (hC : s0 + s1 * W + s2 * W ^ 2 + s3 * W ^ 3 + s4 * W ^ 4 + s5 * W ^ 5 + s6 * W ^ 6 + s7 * W ^ 7 + qs7 * W ^ 8 =
          (v0 - (W - 1)) + (v1 - (W - 1)) * W + (v2 - (W - 1)) * W ^ 2 + v3 * W ^ 3 +
          v4 * W ^ 4 + v5 * W ^ 5 + (v6 - 1) * W ^ 6 + (v7 - (W - 1)) * W ^ 7) :
    s0 + s1 * W + s2 * W ^ 2 + s3 * W ^ 3 + s4 * W ^ 4 + s5 * W ^ 5 + s6 * W ^ 6 + s7 * W ^ 7 + (top_carry + qs7) * W ^ 8 =
    (v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + top_carry * W ^ 8) -
    ((W - 1) + (W - 1) * W + (W - 1) * W ^ 2 + 1 * W ^ 6 + (W - 1) * W ^ 7) := by
  grind

private theorem p256_unpack_combine_nat (B t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17 : Nat) :
    (t0 + t1 * B + t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 + t5 * B ^ 5 + t6 * B ^ 6 + t7 * B ^ 7 + t8 * B ^ 8) +
    (t9 + t10 * B + t11 * B ^ 2 + t12 * B ^ 3 + t13 * B ^ 4 + t14 * B ^ 5 + t15 * B ^ 6 + t16 * B ^ 7 + t17 * B ^ 8) * B ^ 9 =
    t0 + t1 * B + t2 * B ^ 2 + t3 * B ^ 3 + t4 * B ^ 4 + t5 * B ^ 5 + t6 * B ^ 6 + t7 * B ^ 7 +
    t8 * B ^ 8 + t9 * B ^ 9 + t10 * B ^ 10 + t11 * B ^ 11 + t12 * B ^ 12 + t13 * B ^ 13 +
    t14 * B ^ 14 + t15 * B ^ 15 + t16 * B ^ 16 + t17 * B ^ 17 := by
  apply Int.ofNat.inj
  simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
  grind

private theorem p256Stage4_sound (a0 a1 a2 a3 a4 a5 a6 a7 k : Int)
    (ha0 : 0 ≤ a0 ∧ a0 < W32) (ha1 : 0 ≤ a1 ∧ a1 < W32)
    (ha2 : 0 ≤ a2 ∧ a2 < W32) (ha3 : 0 ≤ a3 ∧ a3 < W32)
    (ha4 : 0 ≤ a4 ∧ a4 < W32) (ha5 : 0 ≤ a5 ∧ a5 < W32)
    (ha6 : 0 ≤ a6 ∧ a6 < W32) (ha7 : 0 ≤ a7 ∧ a7 < W32)
    (hk : -4 ≤ k ∧ k ≤ 4) :
    let W : Int := W32
    let p : Int := p_256
    let (b0, b1, b2, b3, b4, b5, b6, b7, k2) := p256Stage4 a0 a1 a2 a3 a4 a5 a6 a7 k
    let V4 := b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8
    (0 ≤ b0 ∧ b0 < W ∧ 0 ≤ b1 ∧ b1 < W ∧ 0 ≤ b2 ∧ b2 < W ∧ 0 ≤ b3 ∧ b3 < W ∧
     0 ≤ b4 ∧ b4 < W ∧ 0 ≤ b5 ∧ b5 < W ∧ 0 ≤ b6 ∧ b6 < W ∧ 0 ≤ b7 ∧ b7 < W) ∧
    (-1 ≤ k2 ∧ k2 ≤ 1) ∧
    (-p < V4 ∧ V4 < 2 * p) ∧
    V4 % p = (a0 + a1 * W + a2 * W ^ 2 + a3 * W ^ 3 + a4 * W ^ 4 + a5 * W ^ 5 + a6 * W ^ 6 + a7 * W ^ 7 + k * W ^ 8) % p := by
  have hWpos : (0 : Int) < W32 := by decide
  dsimp only [p256Stage4]
  rcases rb0 : edivModW W32 (a0 + k) with ⟨b0, qb0⟩; dsimp only
  rcases rb1 : edivModW W32 (a1 + qb0) with ⟨b1, qb1⟩; dsimp only
  rcases rb2 : edivModW W32 (a2 + qb1) with ⟨b2, qb2⟩; dsimp only
  rcases rb3 : edivModW W32 (a3 - k + qb2) with ⟨b3, qb3⟩; dsimp only
  rcases rb4 : edivModW W32 (a4 + qb3) with ⟨b4, qb4⟩; dsimp only
  rcases rb5 : edivModW W32 (a5 + qb4) with ⟨b5, qb5⟩; dsimp only
  rcases rb6 : edivModW W32 (a6 - k + qb5) with ⟨b6, qb6⟩; dsimp only
  rcases rb7 : edivModW W32 (a7 + k + qb6) with ⟨b7, k2⟩; dsimp only
  have ⟨hb0_r, hb0_e⟩ := edivModW_spec hWpos rb0
  have ⟨hb1_r, hb1_e⟩ := edivModW_spec hWpos rb1
  have ⟨hb2_r, hb2_e⟩ := edivModW_spec hWpos rb2
  have ⟨hb3_r, hb3_e⟩ := edivModW_spec hWpos rb3
  have ⟨hb4_r, hb4_e⟩ := edivModW_spec hWpos rb4
  have ⟨hb5_r, hb5_e⟩ := edivModW_spec hWpos rb5
  have ⟨hb6_r, hb6_e⟩ := edivModW_spec hWpos rb6
  have ⟨hb7_r, hb7_e⟩ := edivModW_spec hWpos rb7
  let V4 := b0 + b1 * (W32 : Int) + b2 * (W32 : Int) ^ 2 + b3 * (W32 : Int) ^ 3 +
            b4 * (W32 : Int) ^ 4 + b5 * (W32 : Int) ^ 5 + b6 * (W32 : Int) ^ 6 + b7 * (W32 : Int) ^ 7 +
            k2 * (W32 : Int) ^ 8
  have hfold_const : (2 : Int) ^ 224 - 2 ^ 192 - 2 ^ 96 + 1 =
      (W32 : Int) ^ 7 - (W32 : Int) ^ 6 - (W32 : Int) ^ 3 + 1 := by decide
  have hV4_eq : V4 =
      (a0 + a1 * (W32 : Int) + a2 * (W32 : Int) ^ 2 + a3 * (W32 : Int) ^ 3 +
       a4 * (W32 : Int) ^ 4 + a5 * (W32 : Int) ^ 5 + a6 * (W32 : Int) ^ 6 + a7 * (W32 : Int) ^ 7) +
      k * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) := by
    have hc4 := carry_chain_8_int W32
      (a0 + k) a1 a2 (a3 - k) a4 a5 (a6 - k) (a7 + k)
      qb0 qb1 qb2 qb3 qb4 qb5 qb6 k2 b0 b1 b2 b3 b4 b5 b6 b7
      hb0_e hb1_e hb2_e hb3_e hb4_e hb5_e hb6_e hb7_e
    dsimp only [V4]; rw [hfold_const]
    exact p256_stage4_poly (W32 : Int) a0 a1 a2 a3 a4 a5 a6 a7 b0 b1 b2 b3 b4 b5 b6 b7 k k2 hc4
  have ha_rng := int_words8_range W32 hWpos a0 a1 a2 a3 a4 a5 a6 a7 ha0 ha1 ha2 ha3 ha4 ha5 ha6 ha7
  have hb_rng := int_words8_range W32 hWpos b0 b1 b2 b3 b4 b5 b6 b7 hb0_r hb1_r hb2_r hb3_r hb4_r hb5_r hb6_r hb7_r
  have hmod : V4 % (p_256 : Int) =
      (a0 + a1 * (W32 : Int) + a2 * (W32 : Int) ^ 2 + a3 * (W32 : Int) ^ 3 +
       a4 * (W32 : Int) ^ 4 + a5 * (W32 : Int) ^ 5 + a6 * (W32 : Int) ^ 6 + a7 * (W32 : Int) ^ 7 +
       k * (W32 : Int) ^ 8) % (p_256 : Int) := by
    have h2 := p256_solinas_stage4_carry_fold
      (a0 + a1 * (W32 : Int) + a2 * (W32 : Int) ^ 2 + a3 * (W32 : Int) ^ 3 +
       a4 * (W32 : Int) ^ 4 + a5 * (W32 : Int) ^ 5 + a6 * (W32 : Int) ^ 6 + a7 * (W32 : Int) ^ 7) k
    have hW8 : (2 : Int) ^ 256 = (W32 : Int) ^ 8 := by decide
    rw [hV4_eq, ← h2, hW8]
  clear hb0_e hb1_e hb2_e hb3_e hb4_e hb5_e hb6_e hb7_e rb0 rb1 rb2 rb3 rb4 rb5 rb6 rb7 hfold_const
  have hF_pos : (0 : Int) < 2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1 := by decide
  have hF_small : 4 * ((2 : Int) ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) < (p_256 : Int) := by decide
  have hF_hi : (W32 : Int) ^ 8 + 4 * ((2 : Int) ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) ≤ 2 * (p_256 : Int) := by decide
  have hp_lt_W8 : (p_256 : Int) < (W32 : Int) ^ 8 := by decide
  have hW8pos : (0 : Int) < (W32 : Int) ^ 8 := by decide
  have hV4_bounds : -(p_256 : Int) < V4 ∧ V4 < 2 * (p_256 : Int) := by
    have hk_lo : -4 * ((2 : Int) ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) ≤ k * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) :=
      Int.mul_le_mul_of_nonneg_right hk.1 (by omega)
    have hk_hi : k * ((2 : Int) ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) ≤ 4 * (2 ^ 224 - 2 ^ 192 - 2 ^ 96 + 1) :=
      Int.mul_le_mul_of_nonneg_right hk.2 (by omega)
    rw [hV4_eq]; omega
  have hk2_bounds : -1 ≤ k2 ∧ k2 ≤ 1 := by
    constructor
    · by_cases hlt : k2 < -1
      · have hle : k2 ≤ -2 := by omega
        have hmul : k2 * (W32 : Int) ^ 8 ≤ (-2) * (W32 : Int) ^ 8 := Int.mul_le_mul_of_nonneg_right hle (by omega)
        dsimp only [V4] at hV4_bounds; omega
      · omega
    · by_cases hgt : 1 < k2
      · have hge : 2 ≤ k2 := by omega
        have hmul : 2 * (W32 : Int) ^ 8 ≤ k2 * (W32 : Int) ^ 8 := Int.mul_le_mul_of_nonneg_right hge (by omega)
        dsimp only [V4] at hV4_bounds; omega
      · omega
  exact ⟨⟨hb0_r.1, hb0_r.2, hb1_r.1, hb1_r.2, hb2_r.1, hb2_r.2, hb3_r.1, hb3_r.2,
          hb4_r.1, hb4_r.2, hb5_r.1, hb5_r.2, hb6_r.1, hb6_r.2, hb7_r.1, hb7_r.2⟩,
         hk2_bounds, hV4_bounds, hmod⟩

private theorem p256Stage5a_sound (b0 b1 b2 b3 b4 b5 b6 b7 k2 : Int)
    (hb0 : 0 ≤ b0 ∧ b0 < W32) (hb1 : 0 ≤ b1 ∧ b1 < W32)
    (hb2 : 0 ≤ b2 ∧ b2 < W32) (hb3 : 0 ≤ b3 ∧ b3 < W32)
    (hb4 : 0 ≤ b4 ∧ b4 < W32) (hb5 : 0 ≤ b5 ∧ b5 < W32)
    (hb6 : 0 ≤ b6 ∧ b6 < W32) (hb7 : 0 ≤ b7 ∧ b7 < W32)
    (hk2 : -1 ≤ k2 ∧ k2 ≤ 1)
    (hV4_bnd : -(p_256 : Int) <
      b0 + b1 * (W32 : Int) + b2 * (W32 : Int) ^ 2 + b3 * (W32 : Int) ^ 3 +
      b4 * (W32 : Int) ^ 4 + b5 * (W32 : Int) ^ 5 + b6 * (W32 : Int) ^ 6 + b7 * (W32 : Int) ^ 7 +
      k2 * (W32 : Int) ^ 8 ∧
      b0 + b1 * (W32 : Int) + b2 * (W32 : Int) ^ 2 + b3 * (W32 : Int) ^ 3 +
      b4 * (W32 : Int) ^ 4 + b5 * (W32 : Int) ^ 5 + b6 * (W32 : Int) ^ 6 + b7 * (W32 : Int) ^ 7 +
      k2 * (W32 : Int) ^ 8 < 2 * (p_256 : Int)) :
    let W : Int := W32
    let p : Int := p_256
    let V4 := b0 + b1 * W + b2 * W ^ 2 + b3 * W ^ 3 + b4 * W ^ 4 + b5 * W ^ 5 + b6 * W ^ 6 + b7 * W ^ 7 + k2 * W ^ 8
    let (v0, v1, v2, v3, v4, v5, v6, v7, top_carry) := p256Stage5a true b0 b1 b2 b3 b4 b5 b6 b7 k2
    let V5a := v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + top_carry * W ^ 8
    (0 ≤ v0 ∧ v0 < W ∧ 0 ≤ v1 ∧ v1 < W ∧ 0 ≤ v2 ∧ v2 < W ∧ 0 ≤ v3 ∧ v3 < W ∧
     0 ≤ v4 ∧ v4 < W ∧ 0 ≤ v5 ∧ v5 < W ∧ 0 ≤ v6 ∧ v6 < W ∧ 0 ≤ v7 ∧ v7 < W) ∧
    (0 ≤ top_carry ∧ top_carry ≤ 1) ∧
    (0 ≤ V5a ∧ V5a < 2 * p) ∧
    V5a % p = V4 % p := by
  have hWpos : (0 : Int) < W32 := by decide
  have hW8pos : (0 : Int) < (W32 : Int) ^ 8 := by decide
  have hp_lt_W8 : (p_256 : Int) < (W32 : Int) ^ 8 := by decide
  dsimp only [p256Stage5a]
  simp only [↓reduceIte]
  let add_f : Int := if k2 < 0 then (W32 : Int) - 1 else 0
  let add_1 : Int := if k2 < 0 then 1 else 0
  rcases rn0 : edivModW W32 (b0 + add_f) with ⟨v0, qn0⟩; dsimp only
  rcases rn1 : edivModW W32 (b1 + add_f + qn0) with ⟨v1, qn1⟩; dsimp only
  rcases rn2 : edivModW W32 (b2 + add_f + qn1) with ⟨v2, qn2⟩; dsimp only
  rcases rn3 : edivModW W32 (b3 + qn2) with ⟨v3, qn3⟩; dsimp only
  rcases rn4 : edivModW W32 (b4 + qn3) with ⟨v4, qn4⟩; dsimp only
  rcases rn5 : edivModW W32 (b5 + qn4) with ⟨v5, qn5⟩; dsimp only
  rcases rn6 : edivModW W32 (b6 + add_1 + qn5) with ⟨v6, qn6⟩; dsimp only
  rcases rn7 : edivModW W32 (b7 + add_f + qn6) with ⟨v7, qn7⟩; dsimp only
  have ⟨hv0_r, hv0_e⟩ := edivModW_spec hWpos rn0
  have ⟨hv1_r, hv1_e⟩ := edivModW_spec hWpos rn1
  have ⟨hv2_r, hv2_e⟩ := edivModW_spec hWpos rn2
  have ⟨hv3_r, hv3_e⟩ := edivModW_spec hWpos rn3
  have ⟨hv4_r, hv4_e⟩ := edivModW_spec hWpos rn4
  have ⟨hv5_r, hv5_e⟩ := edivModW_spec hWpos rn5
  have ⟨hv6_r, hv6_e⟩ := edivModW_spec hWpos rn6
  have ⟨hv7_r, hv7_e⟩ := edivModW_spec hWpos rn7
  let V4 := b0 + b1 * (W32 : Int) + b2 * (W32 : Int) ^ 2 + b3 * (W32 : Int) ^ 3 +
            b4 * (W32 : Int) ^ 4 + b5 * (W32 : Int) ^ 5 + b6 * (W32 : Int) ^ 6 + b7 * (W32 : Int) ^ 7 +
            k2 * (W32 : Int) ^ 8
  have hp_words : ((W32 : Int) - 1) + ((W32 : Int) - 1) * (W32 : Int) +
      ((W32 : Int) - 1) * (W32 : Int) ^ 2 + 1 * (W32 : Int) ^ 6 +
      ((W32 : Int) - 1) * (W32 : Int) ^ 7 = (p_256 : Int) := by decide
  have h5a_tele :
      v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
      v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 +
      (k2 + qn7) * (W32 : Int) ^ 8 =
      V4 + (if k2 < 0 then (p_256 : Int) else 0) := by
    have hc5a := carry_chain_8_int W32
      (b0 + add_f) (b1 + add_f) (b2 + add_f) b3 b4 b5 (b6 + add_1) (b7 + add_f)
      qn0 qn1 qn2 qn3 qn4 qn5 qn6 qn7 v0 v1 v2 v3 v4 v5 v6 v7
      hv0_e hv1_e hv2_e hv3_e hv4_e hv5_e hv6_e hv7_e
    by_cases hk2n : k2 < 0
    · have haf : add_f = (W32 : Int) - 1 := by dsimp only [add_f]; simp [hk2n]
      have ha1 : add_1 = 1 := by dsimp only [add_1]; simp [hk2n]
      rw [haf, ha1] at hc5a
      simp only [hk2n, ↓reduceIte]; rw [← hp_words]; dsimp only [V4]
      exact p256_stage5a_neg_poly (W32 : Int) b0 b1 b2 b3 b4 b5 b6 b7 v0 v1 v2 v3 v4 v5 v6 v7 qn7 k2 hc5a
    · have haf : add_f = 0 := by dsimp only [add_f]; simp [hk2n]
      have ha1 : add_1 = 0 := by dsimp only [add_1]; simp [hk2n]
      rw [haf, ha1] at hc5a
      simp only [hk2n, ↓reduceIte]; dsimp only [V4]
      exact p256_stage5a_nonneg_poly (W32 : Int) b0 b1 b2 b3 b4 b5 b6 b7 v0 v1 v2 v3 v4 v5 v6 v7 qn7 k2 hc5a
  have hb_rng := int_words8_range W32 hWpos b0 b1 b2 b3 b4 b5 b6 b7 hb0 hb1 hb2 hb3 hb4 hb5 hb6 hb7
  have hv_rng := int_words8_range W32 hWpos v0 v1 v2 v3 v4 v5 v6 v7 hv0_r hv1_r hv2_r hv3_r hv4_r hv5_r hv6_r hv7_r
  clear hv0_e hv1_e hv2_e hv3_e hv4_e hv5_e hv6_e hv7_e rn0 rn1 rn2 rn3 rn4 rn5 rn6 rn7 hp_words
  have hV4_sign : (k2 < 0 → V4 < 0) ∧ (¬ k2 < 0 → 0 ≤ V4) := by
    constructor
    · intro hk2n
      have hk2m1 : k2 = -1 := by omega
      dsimp only [V4]; rw [hk2m1]; omega
    · intro hk2nn
      have hmul : 0 ≤ k2 * (W32 : Int) ^ 8 := Int.mul_nonneg (by omega) (by omega)
      dsimp only [V4]; omega
  have hkn_bounds : 0 ≤ k2 + qn7 ∧ k2 + qn7 ≤ 1 := by
    have h5a_lo : 0 ≤ V4 + (if k2 < 0 then (p_256 : Int) else 0) := by
      by_cases hk2n : k2 < 0
      · simp only [hk2n, ↓reduceIte]; exact by dsimp only [V4] at hV4_bnd ⊢; omega
      · simp only [hk2n, ↓reduceIte]; have := hV4_sign.2 hk2n; omega
    have h5a_hi : V4 + (if k2 < 0 then (p_256 : Int) else 0) < 2 * (W32 : Int) ^ 8 := by
      by_cases hk2n : k2 < 0
      · simp only [hk2n, ↓reduceIte]; have := hV4_sign.1 hk2n; omega
      · simp only [hk2n, ↓reduceIte]; dsimp only [V4] at hV4_bnd ⊢; omega
    constructor
    · by_cases hlt : k2 + qn7 < 0
      · have hle : k2 + qn7 ≤ -1 := by omega
        have hmul : (k2 + qn7) * (W32 : Int) ^ 8 ≤ (-1) * (W32 : Int) ^ 8 :=
          Int.mul_le_mul_of_nonneg_right hle (by omega)
        omega
      · omega
    · by_cases hgt : 1 < k2 + qn7
      · have hge : 2 ≤ k2 + qn7 := by omega
        have hmul : 2 * (W32 : Int) ^ 8 ≤ (k2 + qn7) * (W32 : Int) ^ 8 :=
          Int.mul_le_mul_of_nonneg_right hge (by omega)
        omega
      · omega
  have htop_exact : (k2 + qn7) % 2 = k2 + qn7 := by omega
  have hV5a_eq : v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
      v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 +
      ((k2 + qn7) % 2) * (W32 : Int) ^ 8 = V4 + (if k2 < 0 then (p_256 : Int) else 0) := by
    rw [htop_exact]; exact h5a_tele
  refine ⟨⟨hv0_r.1, hv0_r.2, hv1_r.1, hv1_r.2, hv2_r.1, hv2_r.2, hv3_r.1, hv3_r.2,
           hv4_r.1, hv4_r.2, hv5_r.1, hv5_r.2, hv6_r.1, hv6_r.2, hv7_r.1, hv7_r.2⟩,
          by omega, ?_, ?_⟩
  · rw [hV5a_eq]
    by_cases hk2n : k2 < 0
    · simp only [hk2n, ↓reduceIte]; have := hV4_sign.1 hk2n; dsimp only [V4] at hV4_bnd ⊢; omega
    · simp only [hk2n, ↓reduceIte]; have := hV4_sign.2 hk2n; dsimp only [V4] at hV4_bnd ⊢; omega
  · rw [hV5a_eq]
    by_cases hk2n : k2 < 0
    · simp only [hk2n, ↓reduceIte]
      rw [show V4 + (p_256 : Int) = V4 + 1 * (p_256 : Int) by omega, Int.add_mul_emod_self_right]
    · simp only [hk2n, ↓reduceIte, Int.add_zero]; rfl

private theorem p256Stage5b_sound (v0 v1 v2 v3 v4 v5 v6 v7 top_carry : Int)
    (hv0 : 0 ≤ v0 ∧ v0 < W32) (hv1 : 0 ≤ v1 ∧ v1 < W32)
    (hv2 : 0 ≤ v2 ∧ v2 < W32) (hv3 : 0 ≤ v3 ∧ v3 < W32)
    (hv4 : 0 ≤ v4 ∧ v4 < W32) (hv5 : 0 ≤ v5 ∧ v5 < W32)
    (hv6 : 0 ≤ v6 ∧ v6 < W32) (hv7 : 0 ≤ v7 ∧ v7 < W32)
    (htc : 0 ≤ top_carry ∧ top_carry ≤ 1)
    (hV5a_bnd : 0 ≤
      v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
      v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 +
      top_carry * (W32 : Int) ^ 8 ∧
      v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
      v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 +
      top_carry * (W32 : Int) ^ 8 < 2 * (p_256 : Int)) :
    let W : Int := W32
    let p : Int := p_256
    let V5a := v0 + v1 * W + v2 * W ^ 2 + v3 * W ^ 3 + v4 * W ^ 4 + v5 * W ^ 5 + v6 * W ^ 6 + v7 * W ^ 7 + top_carry * W ^ 8
    let (u0, u1, u2, u3, u4, u5, u6, u7) := p256Stage5b v0 v1 v2 v3 v4 v5 v6 v7 top_carry
    let uVal := u0 + u1 * W + u2 * W ^ 2 + u3 * W ^ 3 + u4 * W ^ 4 + u5 * W ^ 5 + u6 * W ^ 6 + u7 * W ^ 7
    (0 ≤ u0 ∧ u0 < W ∧ 0 ≤ u1 ∧ u1 < W ∧ 0 ≤ u2 ∧ u2 < W ∧ 0 ≤ u3 ∧ u3 < W ∧
     0 ≤ u4 ∧ u4 < W ∧ 0 ≤ u5 ∧ u5 < W ∧ 0 ≤ u6 ∧ u6 < W ∧ 0 ≤ u7 ∧ u7 < W) ∧
    (0 ≤ uVal ∧ uVal < p ∧ uVal = V5a % p) := by
  have hWpos : (0 : Int) < W32 := by decide
  have hW8pos : (0 : Int) < (W32 : Int) ^ 8 := by decide
  have hp_lt_W8 : (p_256 : Int) < (W32 : Int) ^ 8 := by decide
  dsimp only [p256Stage5b]
  rcases rs0 : edivModW W32 (v0 - ((W32 : Int) - 1)) with ⟨s0, qs0⟩; dsimp only
  rcases rs1 : edivModW W32 (v1 - ((W32 : Int) - 1) + qs0) with ⟨s1, qs1⟩; dsimp only
  rcases rs2 : edivModW W32 (v2 - ((W32 : Int) - 1) + qs1) with ⟨s2, qs2⟩; dsimp only
  rcases rs3 : edivModW W32 (v3 + qs2) with ⟨s3, qs3⟩; dsimp only
  rcases rs4 : edivModW W32 (v4 + qs3) with ⟨s4, qs4⟩; dsimp only
  rcases rs5 : edivModW W32 (v5 + qs4) with ⟨s5, qs5⟩; dsimp only
  rcases rs6 : edivModW W32 (v6 - 1 + qs5) with ⟨s6, qs6⟩; dsimp only
  rcases rs7 : edivModW W32 (v7 - ((W32 : Int) - 1) + qs6) with ⟨s7, qs7⟩; dsimp only
  have ⟨hs0_r, hs0_e⟩ := edivModW_spec hWpos rs0
  have ⟨hs1_r, hs1_e⟩ := edivModW_spec hWpos rs1
  have ⟨hs2_r, hs2_e⟩ := edivModW_spec hWpos rs2
  have ⟨hs3_r, hs3_e⟩ := edivModW_spec hWpos rs3
  have ⟨hs4_r, hs4_e⟩ := edivModW_spec hWpos rs4
  have ⟨hs5_r, hs5_e⟩ := edivModW_spec hWpos rs5
  have ⟨hs6_r, hs6_e⟩ := edivModW_spec hWpos rs6
  have ⟨hs7_r, hs7_e⟩ := edivModW_spec hWpos rs7
  let V5a : Int := v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
    v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 +
    top_carry * (W32 : Int) ^ 8
  have hp_words : ((W32 : Int) - 1) + ((W32 : Int) - 1) * (W32 : Int) +
      ((W32 : Int) - 1) * (W32 : Int) ^ 2 + 1 * (W32 : Int) ^ 6 +
      ((W32 : Int) - 1) * (W32 : Int) ^ 7 = (p_256 : Int) := by decide
  have h5b_tele :
      s0 + s1 * (W32 : Int) + s2 * (W32 : Int) ^ 2 + s3 * (W32 : Int) ^ 3 +
      s4 * (W32 : Int) ^ 4 + s5 * (W32 : Int) ^ 5 + s6 * (W32 : Int) ^ 6 + s7 * (W32 : Int) ^ 7 +
      (top_carry + qs7) * (W32 : Int) ^ 8 = V5a - (p_256 : Int) := by
    have hc5b := carry_chain_8_int W32
      (v0 - ((W32 : Int) - 1)) (v1 - ((W32 : Int) - 1)) (v2 - ((W32 : Int) - 1))
      v3 v4 v5 (v6 - 1) (v7 - ((W32 : Int) - 1))
      qs0 qs1 qs2 qs3 qs4 qs5 qs6 qs7 s0 s1 s2 s3 s4 s5 s6 s7
      hs0_e hs1_e hs2_e hs3_e hs4_e hs5_e hs6_e hs7_e
    dsimp only [V5a]; rw [← hp_words]
    exact p256_stage5b_poly (W32 : Int) v0 v1 v2 v3 v4 v5 v6 v7 s0 s1 s2 s3 s4 s5 s6 s7 qs7 top_carry hc5b
  have hv_rng := int_words8_range W32 hWpos v0 v1 v2 v3 v4 v5 v6 v7 hv0 hv1 hv2 hv3 hv4 hv5 hv6 hv7
  have hs_rng := int_words8_range W32 hWpos s0 s1 s2 s3 s4 s5 s6 s7 hs0_r hs1_r hs2_r hs3_r hs4_r hs5_r hs6_r hs7_r
  clear hs0_e hs1_e hs2_e hs3_e hs4_e hs5_e hs6_e hs7_e rs0 rs1 rs2 rs3 rs4 rs5 rs6 rs7 hp_words
  by_cases hst : top_carry + qs7 < 0
  · simp only [hst, ↓reduceIte]
    have hV5a_lt : V5a < (p_256 : Int) := by
      have hle : top_carry + qs7 ≤ -1 := by omega
      have hmul : (top_carry + qs7) * (W32 : Int) ^ 8 ≤ (-1) * (W32 : Int) ^ 8 :=
        Int.mul_le_mul_of_nonneg_right hle (by omega)
      omega
    have htc0 : top_carry = 0 := by
      by_cases hne : top_carry ≠ 0
      · have hge : 1 ≤ top_carry := by omega
        have hmul : 1 * (W32 : Int) ^ 8 ≤ top_carry * (W32 : Int) ^ 8 :=
          Int.mul_le_mul_of_nonneg_right hge (by omega)
        dsimp only [V5a] at hV5a_lt; omega
      · omega
    have hv_eq : v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
        v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 + v7 * (W32 : Int) ^ 7 = V5a := by
      dsimp only [V5a]; rw [htc0]; omega
    have hV5a_ge0 : 0 ≤ V5a := hV5a_bnd.1
    refine ⟨⟨hv0.1, hv0.2, hv1.1, hv1.2, hv2.1, hv2.2, hv3.1, hv3.2,
             hv4.1, hv4.2, hv5.1, hv5.2, hv6.1, hv6.2, hv7.1, hv7.2⟩, ?_, ?_, ?_⟩
    · rw [hv_eq]; exact hV5a_ge0
    · rw [hv_eq]; exact hV5a_lt
    · change (v0 + v1 * (W32 : Int) + v2 * (W32 : Int) ^ 2 + v3 * (W32 : Int) ^ 3 +
              v4 * (W32 : Int) ^ 4 + v5 * (W32 : Int) ^ 5 + v6 * (W32 : Int) ^ 6 +
              v7 * (W32 : Int) ^ 7) = V5a % (p_256 : Int)
      rw [hv_eq]
      exact (Int.emod_eq_of_lt hV5a_ge0 hV5a_lt).symm
  · simp only [hst, ↓reduceIte]
    have hV5a_ge : (p_256 : Int) ≤ V5a := by
      have hmul : 0 ≤ (top_carry + qs7) * (W32 : Int) ^ 8 := Int.mul_nonneg (by omega) (by omega)
      omega
    have hst0 : top_carry + qs7 = 0 := by
      by_cases hne : top_carry + qs7 ≠ 0
      · have hge : 1 ≤ top_carry + qs7 := by omega
        have hmul : 1 * (W32 : Int) ^ 8 ≤ (top_carry + qs7) * (W32 : Int) ^ 8 :=
          Int.mul_le_mul_of_nonneg_right hge (by omega)
        dsimp only [V5a] at hV5a_bnd h5b_tele; omega
      · omega
    have hs_eq : s0 + s1 * (W32 : Int) + s2 * (W32 : Int) ^ 2 + s3 * (W32 : Int) ^ 3 +
        s4 * (W32 : Int) ^ 4 + s5 * (W32 : Int) ^ 5 + s6 * (W32 : Int) ^ 6 + s7 * (W32 : Int) ^ 7 =
        V5a - (p_256 : Int) := by
      rw [← h5b_tele, hst0]; omega
    have hlt : V5a - (p_256 : Int) < (p_256 : Int) := by dsimp only [V5a] at hV5a_bnd ⊢; omega
    have hge0 : 0 ≤ V5a - (p_256 : Int) := by omega
    have hmod : (V5a - (p_256 : Int)) % (p_256 : Int) = V5a % (p_256 : Int) := by
      have hrew : V5a = (V5a - (p_256 : Int)) + 1 * (p_256 : Int) := by omega
      conv => rhs; rw [hrew]
      rw [Int.add_mul_emod_self_right]
    refine ⟨⟨hs0_r.1, hs0_r.2, hs1_r.1, hs1_r.2, hs2_r.1, hs2_r.2, hs3_r.1, hs3_r.2,
             hs4_r.1, hs4_r.2, hs5_r.1, hs5_r.2, hs6_r.1, hs6_r.2, hs7_r.1, hs7_r.2⟩, ?_⟩
    rw [hs_eq]
    exact ⟨hge0, hlt, (Int.emod_eq_of_lt hge0 hlt).symm.trans hmod⟩

/-- Stages 3–5B core soundness on any 16 unsigned 32-bit words `c0..c15 ∈ [0, 2^32 - 1]`:
    proves exact Stage-4 carry bounds `k ∈ [-4, 4]`, `k2 ∈ {-1, 0, 1}`, `-p_256 < V_stage4 < 2*p_256`,
    Stage-5A `add_1` carry-fold exactness `0 ≤ V_5a < 2*p_256`, and Stage-5B canonicalization
    `0 ≤ V_5b < p_256` with `V_5b = raw % p_256`. -/
theorem fe9_p256_solinas_stages345_sound
    (c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 : Int)
    (hc0 : 0 ≤ c0 ∧ c0 < W32) (hc1 : 0 ≤ c1 ∧ c1 < W32)
    (hc2 : 0 ≤ c2 ∧ c2 < W32) (hc3 : 0 ≤ c3 ∧ c3 < W32)
    (hc4 : 0 ≤ c4 ∧ c4 < W32) (hc5 : 0 ≤ c5 ∧ c5 < W32)
    (hc6 : 0 ≤ c6 ∧ c6 < W32) (hc7 : 0 ≤ c7 ∧ c7 < W32)
    (hc8 : 0 ≤ c8 ∧ c8 < W32) (hc9 : 0 ≤ c9 ∧ c9 < W32)
    (hc10 : 0 ≤ c10 ∧ c10 < W32) (hc11 : 0 ≤ c11 ∧ c11 < W32)
    (hc12 : 0 ≤ c12 ∧ c12 < W32) (hc13 : 0 ≤ c13 ∧ c13 < W32)
    (hc14 : 0 ≤ c14 ∧ c14 < W32) (hc15 : 0 ≤ c15 ∧ c15 < W32) :
    let W : Int := W32
    let p : Int := p_256
    let raw := c0 + c1 * W + c2 * W ^ 2 + c3 * W ^ 3 + c4 * W ^ 4 + c5 * W ^ 5 +
               c6 * W ^ 6 + c7 * W ^ 7 + c8 * W ^ 8 + c9 * W ^ 9 + c10 * W ^ 10 +
               c11 * W ^ 11 + c12 * W ^ 12 + c13 * W ^ 13 + c14 * W ^ 14 + c15 * W ^ 15
    let (u0, u1, u2, u3, u4, u5, u6, u7, k, k2) :=
      fe9P256SolinasStages345WithCarries true
        c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    let uVal := u0 + u1 * W + u2 * W ^ 2 + u3 * W ^ 3 + u4 * W ^ 4 + u5 * W ^ 5 + u6 * W ^ 6 + u7 * W ^ 7
    (-4 ≤ k ∧ k ≤ 4) ∧
    (-1 ≤ k2 ∧ k2 ≤ 1) ∧
    (0 ≤ u0 ∧ u0 < W ∧ 0 ≤ u1 ∧ u1 < W ∧ 0 ≤ u2 ∧ u2 < W ∧ 0 ≤ u3 ∧ u3 < W ∧
     0 ≤ u4 ∧ u4 < W ∧ 0 ≤ u5 ∧ u5 < W ∧ 0 ≤ u6 ∧ u6 < W ∧ 0 ≤ u7 ∧ u7 < W) ∧
    (0 ≤ uVal ∧ uVal < p ∧ uVal = raw % p) := by
  have hs3 := p256Stage3_sound c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15
    hc0 hc1 hc2 hc3 hc4 hc5 hc6 hc7 hc8 hc9 hc10 hc11 hc12 hc13 hc14 hc15
  dsimp only [fe9P256SolinasStages345WithCarries]
  rcases h3_def : p256Stage3 c0 c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11 c12 c13 c14 c15 with
    ⟨a0, a1, a2, a3, a4, a5, a6, a7, k⟩
  dsimp only; rw [h3_def] at hs3; dsimp only at hs3
  rcases hs3 with ⟨⟨ha0l, ha0h, ha1l, ha1h, ha2l, ha2h, ha3l, ha3h,
                    ha4l, ha4h, ha5l, ha5h, ha6l, ha6h, ha7l, ha7h⟩, hk_bnd, h3_mod⟩
  have hs4 := p256Stage4_sound a0 a1 a2 a3 a4 a5 a6 a7 k
    ⟨ha0l, ha0h⟩ ⟨ha1l, ha1h⟩ ⟨ha2l, ha2h⟩ ⟨ha3l, ha3h⟩
    ⟨ha4l, ha4h⟩ ⟨ha5l, ha5h⟩ ⟨ha6l, ha6h⟩ ⟨ha7l, ha7h⟩ hk_bnd
  rcases h4_def : p256Stage4 a0 a1 a2 a3 a4 a5 a6 a7 k with
    ⟨b0, b1, b2, b3, b4, b5, b6, b7, k2⟩
  dsimp only; rw [h4_def] at hs4; dsimp only at hs4
  rcases hs4 with ⟨⟨hb0l, hb0h, hb1l, hb1h, hb2l, hb2h, hb3l, hb3h,
                    hb4l, hb4h, hb5l, hb5h, hb6l, hb6h, hb7l, hb7h⟩, hk2_bnd, hV4_bnd, h4_mod⟩
  have hs5a := p256Stage5a_sound b0 b1 b2 b3 b4 b5 b6 b7 k2
    ⟨hb0l, hb0h⟩ ⟨hb1l, hb1h⟩ ⟨hb2l, hb2h⟩ ⟨hb3l, hb3h⟩
    ⟨hb4l, hb4h⟩ ⟨hb5l, hb5h⟩ ⟨hb6l, hb6h⟩ ⟨hb7l, hb7h⟩ hk2_bnd hV4_bnd
  rcases h5a_def : p256Stage5a true b0 b1 b2 b3 b4 b5 b6 b7 k2 with
    ⟨v0, v1, v2, v3, v4, v5, v6, v7, top_carry⟩
  dsimp only; rw [h5a_def] at hs5a; dsimp only at hs5a
  rcases hs5a with ⟨⟨hv0l, hv0h, hv1l, hv1h, hv2l, hv2h, hv3l, hv3h,
                     hv4l, hv4h, hv5l, hv5h, hv6l, hv6h, hv7l, hv7h⟩, htc_bnd, hV5a_bnd, h5a_mod⟩
  have hs5b := p256Stage5b_sound v0 v1 v2 v3 v4 v5 v6 v7 top_carry
    ⟨hv0l, hv0h⟩ ⟨hv1l, hv1h⟩ ⟨hv2l, hv2h⟩ ⟨hv3l, hv3h⟩
    ⟨hv4l, hv4h⟩ ⟨hv5l, hv5h⟩ ⟨hv6l, hv6h⟩ ⟨hv7l, hv7h⟩ htc_bnd hV5a_bnd
  rcases h5b_def : p256Stage5b v0 v1 v2 v3 v4 v5 v6 v7 top_carry with
    ⟨u0, u1, u2, u3, u4, u5, u6, u7⟩
  dsimp only; rw [h5b_def] at hs5b; dsimp only at hs5b
  rcases hs5b with ⟨hu_bnd, hu_lo, hu_hi, hu_mod⟩
  exact ⟨hk_bnd, hk2_bnd, hu_bnd, hu_lo, hu_hi, hu_mod.trans (h5a_mod.trans (h4_mod.trans h3_mod))⟩

/-- **C12 (`fe9_p256_reduce_d17_sound`):**
    Complete end-to-end limb-level soundness of `fe9_p256_reduce_d17`
    (`libs/crypto_field/fe9.mbt:1588-1771`): for ANY 17 schoolbook limbs whose weighted sum is
    `< 2^512` (which holds automatically for every canonical 9×29-bit product `a * b` with
    `a, b < 2^256`), Stages 1–6 produce canonical 9×29-bit limbs
    (`l0..l7 < 2^29`, `l8 < 2^24`) with exact value `d17Val d0..d16 % p_256 < p_256`. -/
theorem fe9_p256_reduce_d17_sound
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 : Nat)
    (hval_lt : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 < 2 ^ 512) :
    let out := fe9P256ReduceD17 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16
    fe9CanonLimbs out ∧
    fe9TupleVal out < p_256 ∧
    fe9TupleVal out = d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 % p_256 := by
  have hst1 := d17_stage1_exact d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 hval_lt
  dsimp only [fe9P256ReduceD17, fe9P256ReduceD17WithAdd1]
  rcases hst1_def : fe9D17Stage1 d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 with
    ⟨t0, t1, t2, t3, t4, t5, t6, t7, t8, t9, t10, t11, t12, t13, t14, t15, t16, t17⟩
  dsimp only
  rw [hst1_def] at hst1
  dsimp only at hst1
  rcases hst1 with ⟨⟨ht0, ht1, ht2, ht3, ht4, ht5, ht6, ht7, ht8,
                     ht9, ht10, ht11, ht12, ht13, ht14, ht15, ht16, ht17⟩, hst1_val⟩
  have h1_val : d17Val d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16 =
      t0 + t1 * B29 + t2 * B29 ^ 2 + t3 * B29 ^ 3 + t4 * B29 ^ 4 + t5 * B29 ^ 5 +
      t6 * B29 ^ 6 + t7 * B29 ^ 7 + t8 * B29 ^ 8 + t9 * B29 ^ 9 + t10 * B29 ^ 10 +
      t11 * B29 ^ 11 + t12 * B29 ^ 12 + t13 * B29 ^ 13 + t14 * B29 ^ 14 + t15 * B29 ^ 15 +
      t16 * B29 ^ 16 + t17 * B29 ^ 17 := by
    have h261 : 2 ^ 261 = B29 ^ 9 := by unfold B29; rw [← Nat.pow_mul]
    rw [hst1_val, h261]
    dsimp only [fe9TupleVal]
    exact p256_unpack_combine_nat B29 t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
  have hunpack := fe9_p256_unpack_18x29_to_16x32_exact
    t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17
    ht0 ht1 ht2 ht3 ht4 ht5 ht6 ht7 ht8 ht9 ht10 ht11 ht12 ht13 ht14 ht15 ht16 ht17
  rcases hup_def : fe9P256Unpack18x29To16x32 t0 t1 t2 t3 t4 t5 t6 t7 t8 t9 t10 t11 t12 t13 t14 t15 t16 t17 with
    ⟨c0n, c1n, c2n, c3n, c4n, c5n, c6n, c7n, c8n, c9n, c10n, c11n, c12n, c13n, c14n, c15n⟩
  dsimp only
  rw [hup_def] at hunpack
  dsimp only at hunpack
  rcases hunpack with ⟨⟨hc0, hc1, hc2, hc3, hc4, hc5, hc6, hc7, hc8, hc9, hc10, hc11, hc12, hc13, hc14, hc15⟩, hup_val⟩
  have hnat_bnd : ∀ n : Nat, n < W32 → (0 : Int) ≤ (n : Int) ∧ (n : Int) < (W32 : Int) := by
    intro n hn; exact ⟨Int.natCast_nonneg n, Int.ofNat_lt.mpr hn⟩
  have h345 := fe9_p256_solinas_stages345_sound
    c0n c1n c2n c3n c4n c5n c6n c7n c8n c9n c10n c11n c12n c13n c14n c15n
    (hnat_bnd _ hc0) (hnat_bnd _ hc1) (hnat_bnd _ hc2) (hnat_bnd _ hc3)
    (hnat_bnd _ hc4) (hnat_bnd _ hc5) (hnat_bnd _ hc6) (hnat_bnd _ hc7)
    (hnat_bnd _ hc8) (hnat_bnd _ hc9) (hnat_bnd _ hc10) (hnat_bnd _ hc11)
    (hnat_bnd _ hc12) (hnat_bnd _ hc13) (hnat_bnd _ hc14) (hnat_bnd _ hc15)
  rcases h345_def : fe9P256SolinasStages345WithCarries true
      c0n c1n c2n c3n c4n c5n c6n c7n c8n c9n c10n c11n c12n c13n c14n c15n with
    ⟨u0, u1, u2, u3, u4, u5, u6, u7, k, k2⟩
  dsimp only
  rw [h345_def] at h345
  dsimp only at h345
  rcases h345.2.2 with ⟨⟨hu0lo, hu0hi, hu1lo, hu1hi, hu2lo, hu2hi, hu3lo, hu3hi,
      hu4lo, hu4hi, hu5lo, hu5hi, hu6lo, hu6hi, hu7lo, hu7hi⟩, ⟨_, huVal_hi, huVal_mod⟩⟩
  have htoNat_lt : ∀ z : Int, 0 ≤ z → z < (W32 : Int) → z.toNat < W32 := by intro z h1 h2; omega
  have htoNat_eq : ∀ z : Int, 0 ≤ z → (z.toNat : Int) = z := fun z hz => Int.toNat_of_nonneg hz
  have hrepack := fe9_p256_repack_8x32_to_9x29_exact
    u0.toNat u1.toNat u2.toNat u3.toNat u4.toNat u5.toNat u6.toNat u7.toNat
    (htoNat_lt _ hu0lo hu0hi) (htoNat_lt _ hu1lo hu1hi) (htoNat_lt _ hu2lo hu2hi) (htoNat_lt _ hu3lo hu3hi)
    (htoNat_lt _ hu4lo hu4hi) (htoNat_lt _ hu5lo hu5hi) (htoNat_lt _ hu6lo hu6hi) (htoNat_lt _ hu7lo hu7hi)
  refine ⟨hrepack.1, ?_, ?_⟩
  · rw [hrepack.2]
    apply Int.ofNat_lt.mp
    simp only [Int.natCast_add, Int.natCast_mul, Int.natCast_pow]
    rw [htoNat_eq _ hu0lo, htoNat_eq _ hu1lo, htoNat_eq _ hu2lo, htoNat_eq _ hu3lo,
        htoNat_eq _ hu4lo, htoNat_eq _ hu5lo, htoNat_eq _ hu6lo, htoNat_eq _ hu7lo]
    exact huVal_hi
  · rw [hrepack.2, h1_val, ← hup_val]
    apply Int.ofNat.inj
    simp only [Int.ofNat_eq_natCast, Int.natCast_add, Int.natCast_mul, Int.natCast_pow, Int.natCast_emod]
    rw [htoNat_eq _ hu0lo, htoNat_eq _ hu1lo, htoNat_eq _ hu2lo, htoNat_eq _ hu3lo,
        htoNat_eq _ hu4lo, htoNat_eq _ hu5lo, htoNat_eq _ hu6lo, htoNat_eq _ hu7lo]
    exact huVal_mod

/-- **C12 Negative Control (`fe9_p256_reduce_d17_mutate_add1_fails`):**
    Omitting `+ add_1` at `n6` (`libs/crypto_field/fe9.mbt:1710, 1717`) FAILS modular
    congruence on a concrete canonical bounded input triggering `k2 = -1`! -/
theorem fe9_p256_reduce_d17_mutate_add1_fails :
    let v := d17Val 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0
    fe9TupleVal (fe9P256ReduceD17 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0) =
      v % p_256 ∧
    fe9TupleVal (fe9P256ReduceD17WithAdd1 false 0 0 0 0 0 0 536608768 2097151 0 0 0 536870910 31 0 0 0 0) ≠
      v % p_256 := by
  decide

end SilverfireFieldBV

/-! ==========================================================================
    Section 8: Complete `#print axioms` Audit Over Every Theorem
    ========================================================================== -/

#print axioms SilverfireFieldBV.pinned_primes_limb_representations_match
#print axioms SilverfireFieldBV.secp256k1_2_261_mod_p
#print axioms SilverfireFieldBV.secp256k1_fold261_congruence
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_no_u64_overflow
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_bound_tight
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_drop_30bit_overflow
#print axioms SilverfireFieldBV.secp256k1_fe9_fold261_stage2_no_u64_overflow
#print axioms SilverfireFieldBV.p256_solinas_word_identity
#print axioms SilverfireFieldBV.p256_solinas_16word_matrix_sound
#print axioms SilverfireFieldBV.p256_solinas_stage4_carry_fold
#print axioms SilverfireFieldBV.mont_p256_constants_valid
#print axioms SilverfireFieldBV.mont_n256_constants_valid
#print axioms SilverfireFieldBV.mont_nk1_constants_valid
#print axioms SilverfireFieldBV.mont_pk1_m0inv32_valid
#print axioms SilverfireFieldBV.mont_redc_sound
#print axioms SilverfireFieldBV.mont_redc_sound_p256_w64_witness
#print axioms SilverfireFieldBV.mont_cios_mac32_tight_bound
#print axioms SilverfireFieldBV.mont_reduce_u512_single_sub_exact
#print axioms SilverfireFieldBV.low_s_range_and_negation
#print axioms SilverfireFieldBV.pinned_curve_orders_half_exact
#print axioms SilverfireFieldBV.ct_select_u64_and_or
#print axioms SilverfireFieldBV.ct_select_u64_xor
#print axioms SilverfireFieldBV.ct_select_u64_forms_equiv
#print axioms SilverfireFieldBV.u64_add_carry_bv
#print axioms SilverfireFieldBV.u64_add_carry_iff_ge_pow64
#print axioms SilverfireFieldBV.sbb_borrow_bit_u64_exact
#print axioms SilverfireFieldBV.adc_carry_bit_u64_exact
#print axioms SilverfireFieldBV.fe9_is_zero_mask_u64_exact
#print axioms SilverfireFieldBV.silverfire_adc_u64_exact
#print axioms SilverfireFieldBV.silverfire_fe9_limb29_no_overflow
#print axioms SilverfireFieldBV.ciosPass_spec
#print axioms SilverfireFieldBV.ciosMul_sound
#print axioms SilverfireFieldBV.ciosMul_p_k1_sound
#print axioms SilverfireFieldBV.ciosMul_n_k1_sound
#print axioms SilverfireFieldBV.ciosMul_p_256_sound
#print axioms SilverfireFieldBV.ciosMul_n_256_sound
#print axioms SilverfireFieldBV.ciosMul_drop_t8_fails
#print axioms SilverfireFieldBV.fe9_secp_reduce_d17_sound
#print axioms SilverfireFieldBV.fe9_secp_reduce_d17_mutate_31264_fails
#print axioms SilverfireFieldBV.fe9_p256_unpack_18x29_to_16x32_exact
#print axioms SilverfireFieldBV.fe9_p256_repack_8x32_to_9x29_exact
#print axioms SilverfireFieldBV.fe9_p256_solinas_stages345_sound
#print axioms SilverfireFieldBV.fe9_p256_reduce_d17_sound
#print axioms SilverfireFieldBV.fe9_p256_reduce_d17_mutate_add1_fails
