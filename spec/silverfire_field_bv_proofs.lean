import Std

/-!
  Selûne Silverfire Optimized Field, Solinas, Montgomery, and Bitvector Proofs
  (`spec/silverfire_field_bv_proofs.lean`).

  Pure Lean 4.35.0 kernel verification module (0 `sorry`, 0 custom axioms, 0 native
  `bv_decide` axioms — every declaration depends ONLY on Lean's standard logical
  axioms `{propext, Classical.choice, Quot.sound}`).

  **Scope & Honest Boundary (`D4-09`):**
  This module proves the parametric mathematical, modular, overflow-bound, and
  64-bit bitvector kernel identities underlying `libs/crypto_field/{fe9,mont,params,secp256k1,p256}.mbt`
  and mirrored in `proofs/crypto/mont_fe9_kernels.mbt`. It does **not** prove
  end-to-end refinement of the compiled MoonBit/C/LLVM codegen for `fe9_secp_reduce_d17`,
  `fe9_p256_reduce_d17`, `mont_mul_u256`, or `store_canon` (covered separately by
  4-target differential tests, Wycheproof, and implementation verification lanes).

  Theorems audited in `spec/ProofAudit.lean` (25 theorems):
  1. `secp256k1_2_261_mod_p` + `secp256k1_fold261_congruence`:
     exact `9×29`-bit folding identities `2^261 ≡ 256 * 2^29 + 31264 (mod p_k1)`
     and `256 * 2^29 + 31264 = 32 * (2^32 + 977)`.
  2. `secp256k1_fe9_mul_no_u64_overflow`:
     exact tight worst-case `9×29`-bit schoolbook accumulator upper bound even for
     30-bit unreduced limbs (`9 * (2^30 - 1)^2 = 10376293522134269961 < 2^64`),
     plus canonical 29-bit and Stage-2 fold `UInt64` overflow-freedom bounds.
  3. `p256_solinas_word_identity` + `p256_solinas_16word_matrix_sound`:
     exact FIPS 186-4 `2^256 ≡ 2^224 - 2^192 - 2^96 + 1 (mod p_256)`, all 7 higher
     word-power foldings `2^288 .. 2^480 (mod p_256)`, and the full 16-word linear
     column-sum matrix congruence matching `libs/crypto_field/fe9.mbt:1660-1689`.
  4. `mont_p256_constants_valid`, `mont_redc_sound`, `mont_cios_mac32_tight_bound`:
     exact `P-256` field Montgomery constants (`R mod p`, `R^2 mod p`, `-p^{-1} mod 2^64`)
     and general Montgomery REDC soundness (`mont_redc(t) * R ≡ t (mod p)`,
     `mont_redc(t) < 2*p`, conditional subtract yields `< p`).
  5. `mont_n256_constants_valid` & `mont_nk1_constants_valid`:
     exact scalar-order Montgomery constants matching `libs/crypto_field/{params,secp256k1}.mbt`.
  6. `low_s_range_and_negation`:
     general odd-order low-S range, mutual exclusivity, negation cancellation,
     idempotence, and malleability-flip equivalence, plus exact `n_k1` and `n_256` halves.
  7. Pure kernel-checked 64-bit CT & arithmetic bitvector lemmas (zero `bv_decide`):
     `ct_select_u64_and_or`, `ct_select_u64_xor`, `ct_select_u64_forms_equiv`,
     `u64_add_carry_bv`, `u64_add_carry_iff_ge_pow64`, `sbb_borrow_bit_u64_exact`,
     `adc_carry_bit_u64_exact`, and `fe9_is_zero_mask_u64_exact`.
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

/-- Pinned `secp256k1` scalar Montgomery `-n_k1^{-1} mod 2^32` (`compute_secp_n_m0inv32`). -/
def NK1_N0_INV32 : Nat := 0x5588B13F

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

/-- Exact 4×64-bit and 9×29-bit limb unpacks match `libs/crypto_field/{params,fe9}.mbt`. -/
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
    in `libs/crypto_field/fe9.mbt:1660-1689`. -/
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

/-- Full 16-word linear-combination soundness of `libs/crypto_field/fe9.mbt:1660-1689`:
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

/-- Stage-4 signed carry fold congruence (`libs/crypto_field/fe9.mbt:1692-1700`):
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
    `libs/crypto_field/{params,secp256k1}.mbt` (`compute_secp_n_m0inv32` & `k_secp256k1_n_mont_r2`). -/
theorem mont_nk1_constants_valid :
    R % n_k1 = n_k1_c ∧
    (R * R) % n_k1 = NK1_R2 ∧
    (n_k1_c * n_k1_c) % n_k1 = NK1_R2 ∧
    (NK1_N0_INV * (n_k1 % W64)) % W64 = W64 - 1 ∧
    (NK1_N0_INV32 * (n_k1 % W32)) % W32 = W32 - 1 ∧
    NK1_N0_INV % W32 = NK1_N0_INV32 := by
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
    (`mont.mbt:56-63`, loops at `mont.mbt:115-146`):
    `t + a * b + carry ≤ (2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1) = 2^64 - 1`. -/
theorem mont_cios_mac32_tight_bound (t a b carry : Nat)
    (ht : t < W32) (ha : a < W32) (hb : b < W32) (hc : carry < W32) :
    t + a * b + carry ≤ W64 - 1 := by
  have hab : a * b ≤ (W32 - 1) * (W32 - 1) := Nat.mul_le_mul (by omega) (by omega)
  have hmax : (W32 - 1) + (W32 - 1) * (W32 - 1) + (W32 - 1) = W64 - 1 := by decide
  omega

/-- Single branchless conditional subtraction computes exact `x % m < m` for any
    `x < 2^256` whenever `2^255 < m < 2^256` (`p_256`, `n_256`, `n_k1`, `mont.mbt:220-221`). -/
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

/-- Hardware-level 64-bit constant-time conditional select (AND/OR mask form):
    for `mask ∈ {0, 0xFFFFFFFFFFFFFFFF}`, `(a & mask) | (b & ~mask)` selects `a` or `b`. -/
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

/-- Hardware-level 64-bit constant-time conditional select (XOR form shipped in
    `libs/crypto_field/{fe9.mbt,mont.mbt}`): `b ^ (mask & (a ^ b))`. -/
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

/-- Exact bitvector verification of branchless 64-bit addition carry bit (`spec_adc_carry_bit`):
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

end SilverfireFieldBV

/-! ==========================================================================
    Section 6: Complete `#print axioms` Audit Over Every Theorem
    ========================================================================== -/

#print axioms SilverfireFieldBV.pinned_primes_limb_representations_match
#print axioms SilverfireFieldBV.secp256k1_2_261_mod_p
#print axioms SilverfireFieldBV.secp256k1_fold261_congruence
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_no_u64_overflow
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_bound_tight
#print axioms SilverfireFieldBV.secp256k1_fe9_fold261_stage2_no_u64_overflow
#print axioms SilverfireFieldBV.p256_solinas_word_identity
#print axioms SilverfireFieldBV.p256_solinas_16word_matrix_sound
#print axioms SilverfireFieldBV.p256_solinas_stage4_carry_fold
#print axioms SilverfireFieldBV.mont_p256_constants_valid
#print axioms SilverfireFieldBV.mont_n256_constants_valid
#print axioms SilverfireFieldBV.mont_nk1_constants_valid
#print axioms SilverfireFieldBV.mont_redc_sound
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
