(* Layer D Verification (Part 1): Compressed Public Key Decompression for p256_point_pub *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4.
require import Common Primes EllipticCurve P256_curve P256_fp_mont_proof P256_fp_sqrt_proof
               P256_pub_math P256_point_pub P256_point_pub_field_proof.

import Ring.IntID IntOrder.

(* ============================================================================ *)
(* Part 1: Pure Bitwise / Integer / Pointer Helpers (without ZModpField)        *)
(* ============================================================================ *)

section P256DecompressHelpers.

op valid_comp_prefix (b : W8.t) : bool =
  b = W8.of_int 2 \/ b = W8.of_int 3.

lemma prefix_ule1_iff (b : W8.t) :
  ((zeroextu64 b - W64.of_int 2) \ule W64.of_int 1) <=> valid_comp_prefix b.
proof.
  have hbi := W8.to_uint_cmp b.
  have hz : W64.to_uint (zeroextu64 b) = W8.to_uint b by exact W8u8.to_uint_zeroextu64.
  have h2 : W64.to_uint (W64.of_int 2) = 2 by rewrite W64.of_uintK W64_mod /W.
  have h1 : W64.to_uint (W64.of_int 1) = 1 by rewrite W64.of_uintK W64_mod /W.
  rewrite /valid_comp_prefix W64.uleE h1.
  case (2 <= W8.to_uint b) => hge.
  - have hsub : W64.to_uint (zeroextu64 b - W64.of_int 2) = W8.to_uint b - 2.
    + rewrite W64.to_uintB; [rewrite W64.uleE hz h2; exact hge | by rewrite hz h2].
    rewrite hsub; split => [hle | [-> | ->]].
    + case (W8.to_uint b = 2) => [he2 | hne2].
      * by left; apply W8.to_uint_eq; rewrite he2 W8.of_uintK.
      * by right; apply W8.to_uint_eq; rewrite W8.of_uintK; smt().
    + by rewrite W8.of_uintK.
    + by rewrite W8.of_uintK.
  - have hsub : W64.to_uint (zeroextu64 b - W64.of_int 2) = W - 2 + W8.to_uint b.
    + rewrite W64.to_uintD W64.to_uintN ?W64_mod hz h2 /W /=; smt().
    rewrite hsub /W; split => [/# | [hb | hb]];
      by move: hge; rewrite hb W8.of_uintK /=.
qed.

lemma prefix_sub2_mod2 (b : W8.t) :
  valid_comp_prefix b =>
  zeroextu64 b - W64.of_int 2 = W64.of_int (W8.to_uint b %% 2).
proof.
  have h2 : W64.to_uint (W64.of_int 2) = 2 by rewrite W64.of_uintK W64_mod /W.
  move=> [-> | ->]; apply W64.to_uint_eq;
    (rewrite W64.to_uintB;
      [ by rewrite W64.uleE W8u8.to_uint_zeroextu64 h2 W8.of_uintK
      | by rewrite W8u8.to_uint_zeroextu64 h2 W8.of_uintK W64.of_uintK W64_mod /W ]).
qed.

lemma xor_or4_eq_iff (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  ((((a0 `^` b0) `|` (a1 `^` b1)) `|` (a2 `^` b2)) `|` (a3 `^` b3) = W64.zero) <=>
  val4 a0 a1 a2 a3 = val4 b0 b1 b2 b3.
proof.
  have hor2 : forall (x y : W64.t), (x `|` y = W64.zero) <=> (x = W64.zero /\ y = W64.zero).
  - move=> x y; split => [h | [-> ->]]; [| by rewrite W64.or0w].
    split; apply W64.wordP => i hi; rewrite W64.zerowE //;
      have [h0 _] := W64.wordP (x `|` y) W64.zero;
      have := h0 h i hi; rewrite W64.orwE W64.zerowE //; smt().
  have hxor : forall (x y : W64.t), (x `^` y = W64.zero) <=> (x = y).
  - by move=> x y; rewrite W64.WRing.addr_eq0; split => [-> | ->]; smt(W64.xorwK).
  rewrite !hor2 !hxor.
  split => [[[[-> ->] ->] ->] // | hinj].
  have := val4_inj _ _ _ _ _ _ _ _ hinj; smt().
qed.

lemma parity_lsb_eq (a0 a1 a2 a3 : W64.t) :
  W64.to_uint (a0 `&` W64.of_int 1) = val4 a0 a1 a2 a3 %% 2.
proof.
  have hand : a0 `&` W64.of_int 1 = W64.of_int (W64.to_uint a0 %% 2).
  - apply W64.wordP => i hi; rewrite W64.andwE !W64.get_to_uint hi /= !W64.of_uintK W64_mod /W /=.
    case (i = 0) => [-> /= | hi0]; first by smt().
    have hpow2 : 2 <= exp 2 i.
    + have -> : i = (i - 1) + 1 by ring.
      rewrite exprS 1:/#; have hge := pow2_ge0 (i - 1) _; smt().
    have hdiv0 : (W64.to_uint a0 %% 2) %/ exp 2 i = 0 by rewrite divz_small; smt().
    have hdiv1 : 1 %/ exp 2 i = 0 by rewrite divz_small; smt().
    have hmod : (W64.to_uint a0 %% 2) %% 18446744073709551616 = W64.to_uint a0 %% 2
      by rewrite modz_small; smt().
    by rewrite hmod hdiv0 hdiv1.
  have hmod2 : val4 a0 a1 a2 a3 %% 2 = W64.to_uint a0 %% 2.
  - rewrite /val4.
    have hdivW : W = 2 * (W %/ 2) by rewrite /W.
    have hdivW2 : W2 = 2 * (W2 %/ 2) by rewrite /W2 /W.
    have hdivW3 : W3 = 2 * (W3 %/ 2) by rewrite /W3 /W2 /W.
    rewrite {1}hdivW hdivW2 hdivW3; smt(modzMDr).
  have hto : W64.to_uint (W64.of_int (W64.to_uint a0 %% 2)) = W64.to_uint a0 %% 2
    by rewrite W64.of_uintK W64_mod /W modz_small; smt().
  by rewrite hand hto hmod2.
qed.

lemma parity_lsb_w64 (a0 a1 a2 a3 : W64.t) :
  (a0 `&` W64.of_int 1) = W64.of_int (val4 a0 a1 a2 a3 %% 2).
proof.
  apply W64.to_uint_eq; rewrite (parity_lsb_eq a0 a1 a2 a3) W64.of_uintK W64_mod /W.
  have [h0 h1] : 0 <= val4 a0 a1 a2 a3 %% 2 < 2 by apply modz_cmp.
  by case: (val4 a0 a1 a2 a3 %% 2 = 0) => [-> // | hne]; have -> : val4 a0 a1 a2 a3 %% 2 = 1 by smt().
qed.

lemma p256_neg_parity (y : int) :
  0 < y < P_256 =>
  (P_256 - y) %% 2 <> y %% 2.
proof.
  have hp2 : P_256 %% 2 = 1 by rewrite /P_256 /W3 /W2 /W.
  smt().
qed.

lemma decomp_comp_ptr_add0 (p : W64.t) :
  W64.to_uint (p + W64.of_int 0) = W64.to_uint p.
proof. by rewrite W64.addr0_s. qed.

lemma decomp_comp_ptr_add1 (p : W64.t) :
  valid_ptr_comp33 p =>
  valid_ptr32 (p + W64.of_int 1) /\
  W64.to_uint (p + W64.of_int 1) = W64.to_uint p + 1.
proof.
  move=> [hpos hbound].
  have hadd : W64.to_uint (p + W64.of_int 1) = W64.to_uint p + 1
    by rewrite W64.to_uintD_small; [rewrite W64.of_uintK W64_mod /W; smt() | rewrite W64.of_uintK W64_mod /W].
  by rewrite /valid_ptr32 hadd; split; smt().
qed.

lemma decomp_out_ptrs (p : W64.t) :
  valid_ptr64_nz p =>
  valid_ptr32 (p + W64.of_int 0) /\
  valid_ptr32 (p + W64.of_int 32) /\
  W64.to_uint (p + W64.of_int 0) = W64.to_uint p /\
  W64.to_uint (p + W64.of_int 32) = W64.to_uint p + 32.
proof.
  move=> [hpos hbound].
  have h0 : W64.to_uint (p + W64.of_int 0) = W64.to_uint p by rewrite W64.addr0_s.
  have h32 : W64.to_uint (p + W64.of_int 32) = W64.to_uint p + 32
    by rewrite W64.to_uintD_small; [rewrite W64.of_uintK W64_mod /W; smt() | rewrite W64.of_uintK W64_mod /W].
  by rewrite /valid_ptr32 h0 h32; smt().
qed.

lemma decomp_w64_em (x y : W64.t) :
  x = y \/ x <> y.
proof. by smt(). qed.

lemma decomp_w64_pos_nz (p : W64.t) :
  0 < W64.to_uint p => p <> W64.zero.
proof.
  move=> hpos; case: (p = W64.zero) => [heq | //].
  by move: hpos; rewrite heq W64.to_uint0.
qed.

lemma decomp_w64_one_eq_zero_absurd :
  W64.one = W64.zero => false.
proof. by move=> /(congr1 W64.to_uint); rewrite W64.to_uint1 W64.to_uint0. qed.

lemma decomp_w64_zero_eq_one_absurd :
  W64.zero = W64.one => false.
proof. by move=> /(congr1 W64.to_uint); rewrite W64.to_uint0 W64.to_uint1. qed.

lemma decomp_ge_p_false (prefix : W8.t) (x0 : int) :
  !(x0 < P_256) =>
  !(valid_comp_prefix prefix /\ p256_decompress_has_point x0).
proof. by rewrite /p256_decompress_has_point P_256_eq_val; smt(). qed.

lemma decomp_mont_roundtrip (x0 : int) :
  0 <= x0 < P_256 =>
  (x0 * W4 * R_INV_P256) %% P_256 = x0.
proof.
  move=> hx0.
  have -> : x0 * W4 * R_INV_P256 = x0 * (W4 * R_INV_P256) by ring.
  by rewrite -modzMmr p256_mont_inv /= modz_small; smt().
qed.

lemma decomp_mul_p2_ge0 (a k : int) :
  0 <= a => 0 <= k => 0 <= a * p2 k.
proof. by move=> ha hk; have := p2_ge0 k hk; smt(). qed.

lemma decomp_1_mul_exp2_1_ge0 :
  0 <= 1 * exp 2 1.
proof. by rewrite expr1. qed.

lemma decomp_exp64_ge0 :
  0 <= p2 64 - p2 32 + 1.
proof.
  have h32 : 0 < p2 32 by apply p2_ge0.
  by rewrite (_ : 64 = 32 + 32) // p2_mul //; smt().
qed.

lemma decomp_exp96_mul_ge0 :
  0 <= (p2 64 - p2 32 + 1) * p2 96.
proof.
  have h64 := decomp_exp64_ge0.
  have h96 : 0 < p2 96 by apply p2_ge0.
  by smt().
qed.

lemma decomp_exp96_add1_ge0 :
  0 <= (p2 64 - p2 32 + 1) * p2 96 + 1.
proof. by have := decomp_exp96_mul_ge0; smt(). qed.

lemma decomp_sqrt_exp_ge0 :
  0 <= (P_256 + 1) %/ 4.
proof. by have := P_256_pos; smt(). qed.

lemma decomp_mul2_add (n : int) :
  n * 2 = n + n.
proof. by ring. qed.

lemma decomp_mod_p_small (x : int) :
  0 <= x < P_256 => x %% P_256 = x.
proof. by have := P_256_pos; smt(modz_small). qed.

lemma decomp_gt0_of_ge0_ne0 (y : int) :
  0 <= y => y <> 0 => 0 < y.
proof. by smt(). qed.

lemma decomp_neg_mod_p (y : int) :
  0 < y < P_256 => (- y) %% P_256 = P_256 - y.
proof.
  move=> hy; have -> : - y = (P_256 - y) + (-1) * P_256 by ring.
  by rewrite modzMDr modz_small; smt(P_256_pos).
qed.

lemma decomp_p_sub_mod_p (y : int) :
  0 < y < P_256 => (P_256 - y) %% P_256 = P_256 - y.
proof. by smt(modz_small P_256_pos). qed.

lemma decomp_neg_parity_eq (y : int) (b : W8.t) :
  0 < y < P_256 =>
  W64.of_int (y %% 2) <> W64.of_int (W8.to_uint b %% 2) =>
  (P_256 - y) %% 2 = W8.to_uint b %% 2.
proof.
  move=> hy hneq.
  have hpar_ne : y %% 2 <> W8.to_uint b %% 2.
  - case: (y %% 2 = W8.to_uint b %% 2) => [heq | //]; move: hneq; by rewrite heq.
  have hnp := p256_neg_parity y hy.
  have ? := W8.to_uint_cmp b; smt().
qed.

lemma decomp_same_parity_eq (y : int) (b : W8.t) :
  !(W64.of_int (y %% 2) <> W64.of_int (W8.to_uint b %% 2)) =>
  y %% 2 = W8.to_uint b %% 2.
proof.
  move=> hnot.
  have hwa : W64.of_int (y %% 2) = W64.of_int (W8.to_uint b %% 2) by smt().
  have hy : 0 <= y %% 2 < 2 by apply modz_cmp.
  have hb : 0 <= W8.to_uint b %% 2 < 2 by apply modz_cmp.
  move: hwa => /(congr1 W64.to_uint); rewrite !W64.of_uintK W64_mod /W.
  (case: (y %% 2 = 0) => [-> | hy1]); (case: (W8.to_uint b %% 2 = 0) => [-> // | hb1]).
  - by have -> : W8.to_uint b %% 2 = 1 by smt().
  - by have -> : y %% 2 = 1 by smt().
  - have -> : y %% 2 = 1 by smt().
    by have -> : W8.to_uint b %% 2 = 1 by smt().
qed.

lemma decomp_frame_lo_hi (base j : int) :
  base + 32 <= j < base + 32 + 32 => !(base <= j < base + 32).
proof. by smt(). qed.

lemma decomp_frame_out32_lo (base j : int) :
  !(base <= j < base + 64) => !(base <= j < base + 32).
proof. by smt(). qed.

lemma decomp_frame_out32_hi (base j : int) :
  !(base <= j < base + 64) => !(base + 32 <= j < base + 32 + 32).
proof. by smt(). qed.

lemma decomp_arr4_set4_val (a : W64.t Array4.t) (r0 r1 r2 r3 : W64.t) :
  val4_arr a.[0 <- r0].[1 <- r1].[2 <- r2].[3 <- r3] = val4 r0 r1 r2 r3.
proof. by rewrite /val4_arr !Array4.get_setE //=. qed.

lemma decomp_exp2_w64_96 (k : int) :
  0 <= k <= 96 =>
  exp 2 (W64.to_uint (W64.of_int k)) = p2 k.
proof.
  move=> hk; rewrite W64.of_uintK W64_mod /W pmod_small; [smt() | by rewrite /p2].
qed.

lemma decomp_mp_mod_base (a e p : int) :
  0 <= e =>
  mp (a %% p) e p = mp a e p.
proof.
  move=> he; rewrite /mp; move: he; elim/natind: e => [n hn hge | n hn ih _].
  - have -> : n = 0 by smt().
    by rewrite !expr0.
  - by rewrite !exprS // -modzMmr (ih hn) modzMml modzMmr.
qed.

lemma decomp_on_curve_iff (x y : int) :
  (y * y) %% P_256 = (x * x * x - 3 * x + B_P256_val) %% P_256 =>
  P256.on_curve (P256.ECAff (P256.Fp.inzmod x) (P256.Fp.inzmod y)).
proof.
  move=> hy.
  rewrite P256_on_curve_iff P256.f3_eq P256_b_eq.
  apply P256.Fp.asint_inj.
  rewrite !P256.Fp.addE !P256.Fp.oppE !P256.Fp.mulE !P256.Fp.inzmodK -P_256_eq_val.
  by smt(modzMml modzMmr modzDml modzDmr modzN modz_mod).
qed.

end section P256DecompressHelpers.

(* ============================================================================ *)
(* Part 2: Verification of sfj_p256_pub_decompress_x86                          *)
(* ============================================================================ *)

section P256DecompressProof.

import P256 P256.Fp P256.Fp.ZModpField.

lemma pub_sfj_p256_pub_decompress_x86_ll :
  islossless P256_point_pub.M.sfj_p256_pub_decompress_x86.
proof.
  proc; wp.
  seq 11 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip => />.
  if; last by skip.
  if; last by skip.
  seq 6 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip => />.
  if; last by skip.
  seq 7 : true 1%r 1%r 0%r _ (true) => //;
    first by wp; call pub_u256_lt_p_ll; wp; call pub_u256_load_be_ll; wp; skip => />.
  if; last by skip.
  seq 86 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call pub_fp_sqr_n_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    call pub_fp_mul_cold_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp.
    by call pub_p256_curve_rhs_pub_ll; call pub_fp_to_mont_cold_pub_ll; skip => />.
  - if; last by skip.
    wp; call pub_u256_store_be_ll; wp; call pub_u256_store_be_ll; wp.
    seq 8 : true 1%r 1%r 0%r _ (true) => //; first by wp; call pub_fp_from_mont_m_ll; skip => />.
    by if; [wp; call pub_fp_neg_regs_ll; wp; skip | skip].
qed.

lemma pub_sfj_p256_pub_decompress_x86_null_spec
  (m0 : global_mem_t) (out_xy_be0 comp330 : W64.t) :
  out_xy_be0 = W64.zero \/ comp330 = W64.zero =>
  phoare [ P256_point_pub.M.sfj_p256_pub_decompress_x86 :
    Glob.mem = m0 /\ out_xy_be = out_xy_be0 /\ comp33 = comp330 ==>
    Glob.mem = m0 /\ res = W64.of_int 3
  ] = 1%r.
proof.
  move=> hnull; proc; wp.
  have [ho0 | ho_nz] := decomp_w64_em out_xy_be0 W64.zero.
  - rcondf 12; first by wp; skip => /> *; rewrite ho0.
    by wp; skip => /> *.
  - have hc0 : comp330 = W64.zero by case: hnull => [hc | //]; move: ho_nz; rewrite hc.
    rcondt 12; first by wp; skip => /> *; rewrite ho_nz.
    rcondf 12; first by wp; skip => /> *; rewrite hc0.
    by wp; skip => /> *.
qed.

local lemma dec_fp_to_mont_cold_hoare (out_in sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 h2 hla; byphoare (pub_fp_to_mont_cold_pub_spec out_in sa_in hla) => //.
  by conseq hspec.
qed.

local lemma dec_p256_curve_rhs_hoare (out_in sx_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in /\ val4_arr sx_in < P_256 ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in /\ val4_arr sx_in < P_256 ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 h2 hx; byphoare (pub_p256_curve_rhs_pub_spec out_in sx_in hx) => //.
  by conseq hspec.
qed.

local lemma dec_fp_sqr_n_hoare (sa_in : W64.t Array4.t) (cnt_in : W64.t) (x e : int) :
  hoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = cnt_in /\ 0 <= e /\ val4_arr sa_in = mpm x e P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = cnt_in /\ 0 <= e /\ val4_arr sa_in = mpm x e P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 h2 he hsa; byphoare (pub_fp_sqr_n_pub_mpm sa_in cnt_in x e he hsa) => //.
  by conseq hspec.
qed.

local lemma dec_fp_sqr_n_p2_hoare (sa_in : W64.t Array4.t) (k x e : int) :
  hoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = W64.of_int k /\ 0 <= e /\ 0 <= k <= 96 /\ val4_arr sa_in = mpm x e P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * p2 k) P_256
  ].
proof.
  conseq (dec_fp_sqr_n_hoare sa_in (W64.of_int k) x e).
  - by move=> &hr [-> [-> [he [hk ->]]]].
  - by move=> &hr [_ [_ [_ [hk _]]]] r [hbd heq]; rewrite hbd heq (decomp_exp2_w64_96 k hk).
qed.

local lemma dec_fp_mul_cold_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 h2 hla hlb; byphoare (pub_fp_mul_cold_pub_spec sa_in sb_in hla hlb) => //.
  by conseq hspec.
qed.

local lemma dec_fp_from_mont_m_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 hla; byphoare (pub_fp_from_mont_m_spec sa_in hla) => //.
  by conseq hspec.
qed.

local lemma dec_fp_neg_regs_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [#] h1 h2 h3 h4 hlt; byphoare (pub_fp_neg_regs_spec x0 x1 x2 x3 hlt) => //.
  by conseq hspec.
qed.

lemma pub_sfj_p256_pub_decompress_x86_hoare
  (m0 : global_mem_t) (out_xy_be0 comp330 : W64.t) :
  valid_ptr64_nz out_xy_be0 =>
  valid_ptr_comp33 comp330 =>
  hoare [ P256_point_pub.M.sfj_p256_pub_decompress_x86 :
    Glob.mem = m0 /\ out_xy_be = out_xy_be0 /\ comp33 = comp330 ==>
    let prefix = loadW8 m0 (W64.to_uint comp330) in
    let x0 = load_be32 m0 (comp330 + W64.of_int 1) in
    (res = W64.zero \/ res = W64.one) /\
    (res = W64.zero <=> valid_comp_prefix prefix /\ p256_decompress_has_point x0) /\
    (res = W64.zero =>
      load_be32 Glob.mem out_xy_be0 = x0 /\
      0 <= load_be32 Glob.mem (out_xy_be0 + W64.of_int 32) < P_256_val /\
      P256.on_curve (ECAff (P256.Fp.inzmod (load_be32 Glob.mem out_xy_be0))
                           (P256.Fp.inzmod (load_be32 Glob.mem (out_xy_be0 + W64.of_int 32)))) /\
      load_be32 Glob.mem (out_xy_be0 + W64.of_int 32) %% 2 = W8.to_uint prefix %% 2 /\
      (forall j, !(W64.to_uint out_xy_be0 <= j < W64.to_uint out_xy_be0 + 64) => Glob.mem.[j] = m0.[j])) /\
    (res = W64.one => Glob.mem = m0)
  ].
proof.
  move=> houtp hcomp.
  proc.
  pose prefix := loadW8 m0 (W64.to_uint comp330).
  pose x0 := load_be32 m0 (comp330 + W64.of_int 1).
  have [hout_pos hout_bd] := houtp.
  have [hcomp_pos hcomp_bd] := hcomp.
  have [hcomp1_v hcomp1_u] := decomp_comp_ptr_add1 comp330 hcomp.
  have [hout0_v [hout32_v [hout0_u hout32_u]]] := decomp_out_ptrs out_xy_be0 houtp.
  seq 11 : (
    Glob.mem = m0 /\ out_xy_be = out_xy_be0 /\ comp33 = comp330 /\
    status = W64.of_int 3 /\ s_status = W64.of_int 3
  ); first by wp; skip => />.
  rcondt 1; first by skip => /> *; exact (decomp_w64_pos_nz out_xy_be0 hout_pos).
  rcondt 1; first by skip => /> *; exact (decomp_w64_pos_nz comp330 hcomp_pos).
  seq 6 : (
    Glob.mem = m0 /\ comp33 = comp330 /\ s_out = out_xy_be0 /\
    s_status = W64.one /\
    (t \ule W64.of_int 1 <=> valid_comp_prefix prefix) /\
    t = zeroextu64 prefix - W64.of_int 2
  ).
  - wp; skip => &hr [-> [-> [-> _]]] /=.
    by rewrite -/prefix prefix_ule1_iff.
  if; last first.
  - wp; skip => &hr [[-> [_ [_ [-> [hpref _]]]]] hnot] /=.
    split;
      [ by rewrite -/prefix; split => [hc | [hpv _]];
          [have // := decomp_w64_one_eq_zero_absurd hc | move: hnot; rewrite hpref hpv]
      | by move=> hc; have // := decomp_w64_one_eq_zero_absurd hc ].
  seq 7 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\
    s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ r0 = sx.[0] /\ r1 = sx.[1] /\ r2 = sx.[2] /\ r3 = sx.[3] /\
    0 <= x0 < W4 /\
    lt_ok = (if x0 < P_256 then W64.onew else W64.zero) /\
    (lt_ok <> W64.zero <=> x0 < P_256)
  ).
  - ecall (pub_u256_lt_p_hoare r0 r1 r2 r3); wp.
    ecall (pub_u256_load_be_hoare m0 comp330 1 hcomp1_v); wp;
      skip => &hr [[hm0 [-> [hsout [hss [hpref hteq]]]]] hule] /=.
    have hpv : valid_comp_prefix prefix by rewrite -hpref.
    rewrite hm0 /= => rx [hrx [hrx_lo hrx_lt]].
    have hrx' : val4 rx.`1 rx.`2 rx.`3 rx.`4 = x0 by exact hrx.
    rewrite hrx' /val4_arr !Array4.get_setE //= hrx' /= => rlt [-> ->] /=.
    by rewrite hteq hpv prefix_sub2_mod2 // -hrx' hrx_lo hrx_lt.
  if; last first.
  - wp; skip => &hr [[hm0 [_ [-> [_ [_ [_ [_ [_ [_ [_ [_ [_ hlt_iff]]]]]]]]]]]] hnot] /=.
    have hx_ge : !(x0 < P_256) by move: hnot; rewrite hlt_iff.
    rewrite hm0 -/prefix -/x0 /=.
    split;
      [ by rewrite (decomp_ge_p_false prefix x0 hx_ge); split => [hc | //]; have // := decomp_w64_one_eq_zero_absurd hc
      | by move=> hc; have // := decomp_w64_one_eq_zero_absurd hc ].

  (* Valid prefix and x0 < P_256: compute curve rhs and addition chain *)
  pose rhs := (x0 * x0 * x0 - 3 * x0 + B_P256_val) %% P_256.
  have hrhs_bd0 : 0 <= rhs < P_256 by rewrite /rhs; apply modz_cmp; exact P_256_pos.
  seq 2 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\
    s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\
    0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256
  ).
  - ecall (dec_p256_curve_rhs_hoare srhs sxm).
    ecall (dec_fp_to_mont_cold_hoare sxm sx); skip => &hr [[hm0 [hsout [hss [hpv [hsp [hsx [_ [_ [_ [_ [[hx0 hx4] [_ hlt_iff]]]]]]]]]]]] hlt_nz] /=.
    have hx_lt : x0 < P_256 by rewrite -hlt_iff.
    have hx_bd0 : 0 <= x0 < P_256 by rewrite hx0 hx_lt.
    rewrite hsx hx_lt /= => rxm [[hrxm_lo hrxm_p] [hrxm_m [hrxm_mpm _]]].
    rewrite hrxm_p /= => rrhs [[hrrhs_lo hrrhs_p] [_ [_ hrrhs_mpm]]].
    have hmod_x : (val4_arr rxm * R_INV_P256) %% P_256 = x0
      by rewrite hrxm_m modzMml (decomp_mont_roundtrip x0 hx_bd0).
    move: hrrhs_mpm; rewrite hmod_x -/rhs => ->.
    by rewrite hm0 hsout hss hpv hsp hx0 hrhs_bd0.

  (* 1. st1 = rhs^(2^2 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr st1 = mpm rhs (p2 2 - 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare st1 srhs); wp.
    ecall (dec_fp_sqr_n_hoare st1 cnt rhs 1); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd hsrhs]]]]]]]] /=.
    rewrite !decomp_arr4_set4_val -/(val4_arr srhs{hr}) hsrhs /=.
    move=> r1 [[hr1_lo hr1_p] hr1_eq].
    have [hm10 hm1p] := mpm_bounds rhs 2.
    have [hm20 hm2p] := mpm_bounds rhs 1.
    rewrite hr1_eq hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    by rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hr2_val mpm_mul // /p2 pow2_2.

  (* 2. st2 = rhs^(2^4 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr st1 = mpm rhs (p2 2 - 1) P_256 /\
    val4_arr st2 = mpm rhs (p2 4 - 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare st2 st1); wp.
    ecall (dec_fp_sqr_n_p2_hoare st2 2 rhs (p2 2 - 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs hst1]]]]]]]]] /=.
    have hge1 : 0 <= p2 2 - 1 by apply p2_sub1_ge0.
    rewrite !decomp_arr4_set4_val -/(val4_arr st1{hr}) hge1 hst1 /=.
    move=> r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 2 - 1) * p2 2 by apply decomp_mul_p2_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 2 - 1) * p2 2).
    have [hm20 hm2p] := mpm_bounds rhs (p2 2 - 1).
    rewrite hr1_eq hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hsrhs hr2_val mpm_mul //.
    by have [_ ->] := mpm_ones 2 2 _ _.

  (* 3. st3 = rhs^(2^8 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr st2 = mpm rhs (p2 4 - 1) P_256 /\
    val4_arr st3 = mpm rhs (p2 8 - 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare st3 st2); wp.
    ecall (dec_fp_sqr_n_p2_hoare st3 4 rhs (p2 4 - 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs [hst1 hst2]]]]]]]]]] /=.
    have hge1 : 0 <= p2 4 - 1 by apply p2_sub1_ge0.
    rewrite !decomp_arr4_set4_val -/(val4_arr st2{hr}) hge1 hst2 /=.
    move=> r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 4 - 1) * p2 4 by apply decomp_mul_p2_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 4 - 1) * p2 4).
    have [hm20 hm2p] := mpm_bounds rhs (p2 4 - 1).
    rewrite hr1_eq hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hsrhs hr2_val mpm_mul //.
    by have [_ ->] := mpm_ones 4 4 _ _.

  (* 4. st4 = rhs^(2^16 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr st3 = mpm rhs (p2 8 - 1) P_256 /\
    val4_arr st4 = mpm rhs (p2 16 - 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare st4 st3); wp.
    ecall (dec_fp_sqr_n_p2_hoare st4 8 rhs (p2 8 - 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs [hst2 hst3]]]]]]]]]] /=.
    have hge1 : 0 <= p2 8 - 1 by apply p2_sub1_ge0.
    rewrite !decomp_arr4_set4_val -/(val4_arr st3{hr}) hge1 hst3 /=.
    move=> r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 8 - 1) * p2 8 by apply decomp_mul_p2_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 8 - 1) * p2 8).
    have [hm20 hm2p] := mpm_bounds rhs (p2 8 - 1).
    rewrite hr1_eq hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hsrhs hr2_val mpm_mul //.
    by have [_ ->] := mpm_ones 8 8 _ _.

  (* 5. sy = rhs^(2^32 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr sy = mpm rhs (p2 32 - 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare sy st4); wp.
    ecall (dec_fp_sqr_n_p2_hoare sy 16 rhs (p2 16 - 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs [hst3 hst4]]]]]]]]]] /=.
    have hge1 : 0 <= p2 16 - 1 by apply p2_sub1_ge0.
    rewrite !decomp_arr4_set4_val -/(val4_arr st4{hr}) hge1 hst4 /=.
    move=> r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 16 - 1) * p2 16 by apply decomp_mul_p2_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 16 - 1) * p2 16).
    have [hm20 hm2p] := mpm_bounds rhs (p2 16 - 1).
    rewrite hr1_eq hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hsrhs hr2_val mpm_mul //.
    by have [_ ->] := mpm_ones 16 16 _ _.

  (* 6. sy = rhs^(2^64 - 2^32 + 1) *)
  seq 3 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr sy = mpm rhs (p2 64 - p2 32 + 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare sy srhs).
    ecall (dec_fp_sqr_n_p2_hoare sy 32 rhs (p2 32 - 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs hsy]]]]]]]]] /=.
    have hge1 : 0 <= p2 32 - 1 by apply p2_sub1_ge0.
    rewrite hge1 hsy /= => r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 32 - 1) * p2 32 by apply decomp_mul_p2_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 32 - 1) * p2 32).
    have [hm20 hm2p] := mpm_bounds rhs 1.
    rewrite hr1_eq hsrhs hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hr2_val mpm_mul // /=.
    by rewrite (_ : 64 = 32 + 32) // p2_mul //; congr; ring.

  (* 7. sy = rhs^((2^64 - 2^32 + 1) * 2^96 + 1) *)
  have hge_64 : 0 <= p2 64 - p2 32 + 1 by exact decomp_exp64_ge0.
  seq 3 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr sy = mpm rhs ((p2 64 - p2 32 + 1) * p2 96 + 1) P_256
  ).
  - ecall (dec_fp_mul_cold_hoare sy srhs).
    ecall (dec_fp_sqr_n_p2_hoare sy 96 rhs (p2 64 - p2 32 + 1)); wp; skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs hsy]]]]]]]]] /=.
    rewrite hge_64 hsy /= => r1 [[hr1_lo hr1_p] hr1_eq].
    have hge2 : 0 <= (p2 64 - p2 32 + 1) * p2 96 by exact decomp_exp96_mul_ge0.
    have [hm10 hm1p] := mpm_bounds rhs ((p2 64 - p2 32 + 1) * p2 96).
    have [hm20 hm2p] := mpm_bounds rhs 1.
    rewrite hr1_eq hsrhs hm1p hm2p /= => r2 [[hr2_lo hr2_p] [hr2_val _]].
    by rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hr2_val mpm_mul //.

  (* 8. sy = rhs^((P_256 + 1) / 4) *)
  have hge_96 : 0 <= (p2 64 - p2 32 + 1) * p2 96 + 1 by exact decomp_exp96_add1_ge0.
  seq 2 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr srhs = mpm rhs 1 P_256 /\
    val4_arr sy = mpm rhs ((P_256 + 1) %/ 4) P_256
  ).
  - ecall (dec_fp_sqr_n_p2_hoare sy 94 rhs ((p2 64 - p2 32 + 1) * p2 96 + 1)); wp;
      skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs hsy]]]]]]]]] /=.
    rewrite hge_96 hsy /= => r1 [[hr1_lo hr1_p] hr1_eq].
    by rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd hsrhs hr1_eq P_256_sqrt_exp.

  (* 9. Square sy and check against srhs *)
  seq 21 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\ 0 <= rhs < P_256 /\
    val4_arr sy = mpm rhs ((P_256 + 1) %/ 4) P_256 /\
    (t = W64.zero <=> p256_decompress_has_point x0) /\
    (t = W64.zero => (mp rhs ((P_256 + 1) %/ 4) P_256 * mp rhs ((P_256 + 1) %/ 4) P_256) %% P_256 = rhs)
  ).
  - wp; ecall (dec_fp_sqr_n_hoare sy2 cnt rhs ((P_256 + 1) %/ 4)); wp;
      skip => &hr [hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsrhs hsy]]]]]]]]] /=.
    have he_ge0 : 0 <= (P_256 + 1) %/ 4 by exact decomp_sqrt_exp_ge0.
    rewrite !decomp_arr4_set4_val -/(val4_arr sy{hr}) he_ge0 hsy /= => r1 [[hr1_lo hr1_p] hr1_eq].
    have hmul : val4_arr r1 =
                (mpm rhs ((P_256 + 1) %/ 4) P_256 * mpm rhs ((P_256 + 1) %/ 4) P_256 * R_INV_P256) %% P_256.
    + by rewrite hr1_eq decomp_mul2_add -(mpm_mul rhs ((P_256 + 1) %/ 4) ((P_256 + 1) %/ 4) he_ge0 he_ge0).
    have hdiff0 :
      ((((r1.[0] `^` srhs{hr}.[0]) `|` (r1.[1] `^` srhs{hr}.[1])) `|` (r1.[2] `^` srhs{hr}.[2])) `|` (r1.[3] `^` srhs{hr}.[3]) = W64.zero) <=>
      (mp rhs ((P_256 + 1) %/ 4) P_256 * mp rhs ((P_256 + 1) %/ 4) P_256) %% P_256 = rhs.
    + rewrite xor_or4_eq_iff -/(val4_arr r1) -/(val4_arr srhs{hr}) hsrhs.
      have hrm : rhs %% P_256 = rhs by exact (decomp_mod_p_small rhs hrhs_bd).
      by rewrite hmul (mpm_sqr_eq_iff rhs ((P_256 + 1) %/ 4) he_ge0) hrm.
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hrhs_bd /=.
    have hx_val : 0 <= x0 < P_256_val by rewrite -P_256_eq_val; exact hx_bd.
    have hqr := p256_decompress_qr_iff x0 hx_val.
    have hiff_qr :
      ((mp rhs ((P_256 + 1) %/ 4) P_256 * mp rhs ((P_256 + 1) %/ 4) P_256) %% P_256 = rhs) <=>
      p256_decompress_has_point x0.
    + rewrite hqr; split => [hsq | [y hy]].
      * by exists (mp rhs ((P_256 + 1) %/ 4) P_256); rewrite -P_256_eq_val hsq /rhs.
      * have hex : exists y0, (y0 * y0) %% P_256 = (x0 * x0 * x0 - 3 * x0 + B_P256_val) %% P_256
          by exists y; rewrite P_256_eq_val; exact hy.
        have h34 := sqrt_mod_3mod4_mp P_256 (x0 * x0 * x0 - 3 * x0 + B_P256_val) prime_P_256 P_256_mod4 hex.
        have hmp : mp rhs ((P_256 + 1) %/ 4) P_256 = mp (x0 * x0 * x0 - 3 * x0 + B_P256_val) ((P_256 + 1) %/ 4) P_256
          by rewrite /rhs (decomp_mp_mod_base _ _ _ he_ge0).
        by rewrite hmp h34 -/rhs.
    by split; [rewrite hdiff0 hiff_qr | move=> ht; rewrite -hdiff0 ht].

  if; last first.
  - wp; skip => &hr [[hm0 [_ [hss [hpv [_ [_ [_ [_ [_ [hiff _]]]]]]]]]] ht_nz] /=.
    rewrite hm0 hss -/prefix -/x0 /=.
    split;
      [ by split => [hc | [_ hpt]];
          [have // := decomp_w64_one_eq_zero_absurd hc | move: ht_nz; rewrite hiff hpt]
      | by move=> hc; have // := decomp_w64_one_eq_zero_absurd hc ].

  (* 10. Valid square root: un-Montgomery, conditionally negate for parity, store (x, y) *)
  seq 8 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\ s_parity = W64.of_int (W8.to_uint prefix %% 2) /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\
    p256_decompress_has_point x0 /\
    0 <= val4_arr sy < P_256 /\
    (val4_arr sy * val4_arr sy) %% P_256 = rhs /\
    t = W64.of_int (val4_arr sy %% 2) /\
    nz = W64.of_int (W8.to_uint prefix %% 2)
  ).
  - wp; ecall (dec_fp_from_mont_m_hoare sy); skip => &hr [[hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hrhs_bd [hsy [hiff hsq]]]]]]]]]] ht0] /=.
    have he_ge0 : 0 <= (P_256 + 1) %/ 4 by exact decomp_sqrt_exp_ge0.
    have [hm_lo hm_p] := mpm_bounds rhs ((P_256 + 1) %/ 4).
    rewrite hsy hm_p /= => ry [[hry_lo hry_p] hry_eq].
    have hy_val : val4 ry.`1 ry.`2 ry.`3 ry.`4 = mp rhs ((P_256 + 1) %/ 4) P_256
      by rewrite hry_eq mpm_from_mont.
    have hpt : p256_decompress_has_point x0 by rewrite -hiff.
    rewrite hm0 hsout hss hpv hsp hsx hx_bd hpt !decomp_arr4_set4_val hry_lo hry_p hy_val (hsq ht0) /=.
    by rewrite (parity_lsb_w64 ry.`1 ry.`2 ry.`3 ry.`4) hy_val.

  seq 1 : (
    Glob.mem = m0 /\ s_out = out_xy_be0 /\ s_status = W64.one /\
    valid_comp_prefix prefix /\
    val4_arr sx = x0 /\ 0 <= x0 < P_256 /\
    p256_decompress_has_point x0 /\
    0 <= val4_arr sy < P_256 /\
    P256.on_curve (ECAff (P256.Fp.inzmod x0) (P256.Fp.inzmod (val4_arr sy))) /\
    val4_arr sy %% 2 = W8.to_uint prefix %% 2
  ).
  - if.
    + wp; ecall (dec_fp_neg_regs_hoare r0 r1 r2 r3); wp; skip => &hr [[hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hpt [hsy_bd [hsq [-> ->]]]]]]]]]]] hneq] /=.
      have [hsy_lo hsy_p] := hsy_bd.
      rewrite /val4_arr in hsy_p; rewrite hsy_p /= => rneg [[hneg_lo hneg_p] hneg_eq].
      pose y0 := val4_arr sy{hr}.
      have hsq0 : (y0 * y0) %% P_256 = (x0 * x0 * x0 - 3 * x0 + B_P256_val) %% P_256
        by exact hsq.
      have hon0 : P256.on_curve (ECAff (P256.Fp.inzmod x0) (P256.Fp.inzmod y0))
        by exact (decomp_on_curve_iff x0 y0 hsq0).
      have hynz : P256.Fp.inzmod y0 <> P256.Fp.zero
        by exact (P256.aff_y_neq0 (P256.Fp.inzmod x0) (P256.Fp.inzmod y0) hon0).
      have hy0_ne0 : y0 <> 0.
      * case: (y0 = 0) => [hz0 | //]; move: hynz; by rewrite hz0 p256_inzmod0.
      have hy0_gt0 : 0 < y0 by exact (decomp_gt0_of_ge0_ne0 y0 hsy_lo hy0_ne0).
      have hy_b : 0 < y0 < P_256 by rewrite hy0_gt0 /y0 /val4_arr hsy_p.
      have hval_neg : val4 rneg.`1 rneg.`2 rneg.`3 rneg.`4 = P_256 - y0
        by rewrite hneg_eq -/(val4_arr sy{hr}) -/y0 (decomp_neg_mod_p y0 hy_b).
      have hon_neg : P256.on_curve (ECAff (P256.Fp.inzmod x0) (P256.Fp.inzmod (P_256 - y0))).
      * move: hon0; rewrite !P256_on_curve_iff => <-.
        have -> : P256.Fp.inzmod (P_256 - y0) = - P256.Fp.inzmod y0.
        - apply P256.Fp.asint_inj; rewrite P256.Fp.oppE !P256.Fp.inzmodK -P_256_eq_val.
          by rewrite (decomp_p_sub_mod_p y0 hy_b) (decomp_mod_p_small y0 hsy_bd) (decomp_neg_mod_p y0 hy_b).
        by ring.
      have hpar_neg : (P_256 - y0) %% 2 = W8.to_uint prefix %% 2
        by exact (decomp_neg_parity_eq y0 prefix hy_b hneq).
      by rewrite hm0 hsout hss hpv hsx hx_bd hpt !decomp_arr4_set4_val hneg_lo hneg_p hval_neg hon_neg hpar_neg.
    + wp; skip => &hr [[hm0 [hsout [hss [hpv [hsp [hsx [hx_bd [hpt [hsy_bd [hsq [-> ->]]]]]]]]]]] hnot] /=.
      have hsq0 : (val4_arr sy{hr} * val4_arr sy{hr}) %% P_256 = (x0 * x0 * x0 - 3 * x0 + B_P256_val) %% P_256
        by exact hsq.
      have hon0 : P256.on_curve (ECAff (P256.Fp.inzmod x0) (P256.Fp.inzmod (val4_arr sy{hr})))
        by exact (decomp_on_curve_iff x0 (val4_arr sy{hr}) hsq0).
      have hpar : val4_arr sy{hr} %% 2 = W8.to_uint prefix %% 2
        by exact (decomp_same_parity_eq (val4_arr sy{hr}) prefix hnot).
      by rewrite hm0 hsout hss hpv hsx hx_bd hpt hsy_bd hon0 hpar.

  (* Store y at +32, then x at +0 *)
  wp; ecall (pub_u256_store_be_hoare Glob.mem out_xy_be0 0 r0 r1 r2 r3 hout0_v); wp.
  ecall (pub_u256_store_be_hoare m0 out_xy_be0 32 r0 r1 r2 r3 hout32_v); wp;
    skip => &hr [hm0 [hsout [hss [hpv [hsx [hx_bd [hpt [hsy_bd [hon hpar]]]]]]]]] /=.
  rewrite hm0 hsout /= => m1 [hload32 hframe32] /= m2 [hload0 hframe0] /=.
  have hsy_eq : val4 sy{hr}.[0] sy{hr}.[1] sy{hr}.[2] sy{hr}.[3] = val4_arr sy{hr} by rewrite /val4_arr.
  have hsx_eq : val4 sx{hr}.[0] sx{hr}.[1] sx{hr}.[2] sx{hr}.[3] = x0 by rewrite -hsx.
  have hkeep32 : load_be32 m2 (out_xy_be0 + W64.of_int 32) = val4_arr sy{hr}.
  - rewrite -hsy_eq -hload32; apply load_be32_frame => j hj.
    apply hframe0; rewrite hout32_u in hj.
    by exact (decomp_frame_lo_hi (W64.to_uint out_xy_be0) j hj).
  have hkeep0 : load_be32 m2 out_xy_be0 = x0 by rewrite hload0 hsx_eq.
  rewrite -/prefix -/x0 /=.
  split; first by rewrite hpv hpt.
  split; last by move=> hc; have // := decomp_w64_zero_eq_one_absurd hc.
  rewrite hkeep0 hkeep32; split; first by done.
  split; first by rewrite -P_256_eq_val; exact hsy_bd.
  split; first by move: hon; rewrite /=.
  split; first by exact hpar.
  move=> j hj; rewrite hframe0;
    [ by exact (decomp_frame_out32_lo (W64.to_uint out_xy_be0) j hj)
    | by rewrite hframe32 // hout32_u; exact (decomp_frame_out32_hi (W64.to_uint out_xy_be0) j hj) ].
qed.

lemma pub_sfj_p256_pub_decompress_x86_spec
  (m0 : global_mem_t) (out_xy_be0 comp330 : W64.t) :
  valid_ptr64_nz out_xy_be0 =>
  valid_ptr_comp33 comp330 =>
  phoare [ P256_point_pub.M.sfj_p256_pub_decompress_x86 :
    Glob.mem = m0 /\ out_xy_be = out_xy_be0 /\ comp33 = comp330 ==>
    let prefix = loadW8 m0 (W64.to_uint comp330) in
    let x0 = load_be32 m0 (comp330 + W64.of_int 1) in
    (res = W64.zero \/ res = W64.one) /\
    (res = W64.zero <=> valid_comp_prefix prefix /\ p256_decompress_has_point x0) /\
    (res = W64.zero =>
      load_be32 Glob.mem out_xy_be0 = x0 /\
      0 <= load_be32 Glob.mem (out_xy_be0 + W64.of_int 32) < P_256_val /\
      P256.on_curve (ECAff (P256.Fp.inzmod (load_be32 Glob.mem out_xy_be0))
                           (P256.Fp.inzmod (load_be32 Glob.mem (out_xy_be0 + W64.of_int 32)))) /\
      load_be32 Glob.mem (out_xy_be0 + W64.of_int 32) %% 2 = W8.to_uint prefix %% 2 /\
      (forall j, !(W64.to_uint out_xy_be0 <= j < W64.to_uint out_xy_be0 + 64) => Glob.mem.[j] = m0.[j])) /\
    (res = W64.one => Glob.mem = m0)
  ] = 1%r.
proof.
  move=> houtp hcomp.
  conseq (: true ==> true) (pub_sfj_p256_pub_decompress_x86_hoare m0 out_xy_be0 comp330 houtp hcomp) => //;
    exact pub_sfj_p256_pub_decompress_x86_ll.
qed.

end section P256DecompressProof.
