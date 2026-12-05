(* secp256k1_point_pub Layer B->C: multi-scalar linear combination & wNAF recoding *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array6 Array8 Array12 Array32 Array68 Array132.
require import Common Primes EllipticCurve Secp256k1_curve Secp256k1_glv Secp256k1_point_pub.
require import Secp256k1_point_pub_field_proof Secp256k1_point_pub_glv_proof Secp256k1_point_pub_jac_proof Secp256k1_point_pub_coz_proof.

import Ring.IntID IntOrder Bigint K1 K1.Fp K1.Fp.ZModpField.

section K1PubM3a1a.

(* ============================================================================ *)
(* 1. phiQ Array Slots, sbeta Constant, and z_global Scaling                    *)
(* ============================================================================ *)

op phiq_s (phiq : W64.t Array32.t) (k : int) : W64.t Array4.t =
  Array4.init (fun j => phiq.[4 * k + j]).

op phiq_x_fp (phiq : W64.t Array32.t) (k : int) : K1.Fp.zmod =
  arr4_fp (phiq_s phiq k).

lemma phiq_s_set_eq (p : W64.t Array32.t) (i : int) (v : W64.t Array4.t) :
  0 <= i < 8 =>
  phiq_s p.[4 * i <- v.[0]].[4 * i + 1 <- v.[1]].[4 * i + 2 <- v.[2]].[4 * i + 3 <- v.[3]] i = v.
proof.
  move=> hi; apply Array4.ext_eq => j hj.
  by rewrite /phiq_s Array4.initiE //= !Array32.get_setE //=; clear -hi hj; smt().
qed.

lemma phiq_set4_eq (p : W64.t Array32.t) (off : int) (v : W64.t Array4.t) (i : int) :
  0 <= off <= 28 => 0 <= i < 32 =>
  p.[off <- v.[0]].[off + 1 <- v.[1]].[off + 2 <- v.[2]].[off + 3 <- v.[3]].[i] =
  if off <= i < off + 4 then v.[i - off] else p.[i].
proof. by move=> hoff hi; rewrite !Array32.get_setE //=; clear -hoff hi; smt(). qed.

lemma phiq_x_slot_eq (p1 p2 : W64.t Array32.t) (k : int) :
  (forall m, 0 <= m < 4 => p1.[4 * k + m] = p2.[4 * k + m]) =>
  phiq_x_fp p1 k = phiq_x_fp p2 k.
proof.
  move=> h; rewrite /phiq_x_fp /arr4_fp; congr; congr.
  by apply Array4.ext_eq => m hm; rewrite /phiq_s !Array4.initiE //=; apply h; exact hm.
qed.

lemma sbeta_fp_eq (sbeta : W64.t Array4.t) :
  let sb = sbeta.[0 <- W64.of_int 13923278643952681454]
                .[1 <- W64.of_int 11308619431505398165]
                .[2 <- W64.of_int 7954561588662645993]
                .[3 <- W64.of_int 8856726876819556112] in
  arr4_fp sb = k1_beta.
proof.
  move=> /=; rewrite /arr4_fp /k1_beta /K1_BETA_val /val4_arr /val4.
  by rewrite !Array4.get_setE //= !W64.of_uintK W64_mod /W /W2 /W3 /=; smt().
qed.

lemma phiq_mul_pt (Q : K1.pt) (x y zg : K1.Fp.zmod) (m : int) :
  K1.on_curve Q => zg <> K1.Fp.zero =>
  k1_jac_to_pt x y zg = K1.ec_mul m Q =>
  k1_jac_to_pt (x * k1_beta) y zg = K1.ec_mul (m * K1_LAM_val) Q.
proof.
  move=> hQ hzg hpt.
  have hlam : K1.ec_mul (m * K1_LAM_val) Q = k1_phi (K1.ec_mul m Q).
  - rewrite k1_phi_eq_lam_mul; first exact (K1.ec_mul_on_curve _ _ hQ).
    by rewrite (IntID.mulrC m K1_LAM_val); exact (K1.ec_mul_mul K1_LAM_val m Q hQ).
  have h1inv : k1_jac_to_pt x y zg = k1_jac_zg x y K1.Fp.one zg by rewrite /k1_jac_zg mul1r.
  have h2inv : k1_jac_to_pt (x * k1_beta) y zg = k1_jac_zg (k1_beta * x) y K1.Fp.one zg
    by rewrite /k1_jac_zg mul1r (mulrC x k1_beta).
  by rewrite hlam -hpt h1inv h2inv k1_jac_phi.
qed.

lemma k1_jac_zg_one (x y z : K1.Fp.zmod) :
  k1_jac_zg x y z K1.Fp.one = k1_jac_to_pt x y z.
proof. by rewrite /k1_jac_zg mulr1. qed.

lemma k1_jac_zg_mul_z (x y z zg : K1.Fp.zmod) :
  z <> K1.Fp.zero => zg <> K1.Fp.zero =>
  z * zg <> K1.Fp.zero /\ k1_jac_to_pt x y (z * zg) = k1_jac_zg x y z zg.
proof.
  move=> hz hzg; split; [exact (mulf_neq0 z zg hz hzg) | by rewrite /k1_jac_zg].
qed.

(* ============================================================================ *)
(* 2. sigextu64, XOR Sign Flip, Bitwise OR, and g_tbl Memory Loads              *)
(* ============================================================================ *)

lemma to_sint_sigextu64 (w : W16.t) :
  W64.to_sint (W4u16.sigextu64 w) = W16.to_sint w.
proof.
  rewrite /W4u16.sigextu64 W64.to_sintK_small //.
  have := W16.to_sint_cmp w; rewrite /=; smt().
qed.

lemma sigextu64_zero_iff (w : W16.t) :
  (W4u16.sigextu64 w = W64.zero) <=> (W16.to_sint w = 0).
proof.
  split => [h | h].
  - by rewrite -(to_sint_sigextu64 w) h W64.to_sintE W64.to_uint0 /W64.smod /=.
  - by rewrite /W4u16.sigextu64 h.
qed.

lemma sigextu64_slt0_iff (w : W16.t) :
  (W4u16.sigextu64 w \slt W64.zero) <=> (W16.to_sint w < 0).
proof.
  by rewrite W64.sltE to_sint_sigextu64 W64.to_sintE W64.to_uint0 /W64.smod /=.
qed.

lemma sigextu64_abs_idx (w : W16.t) :
  -4095 <= W16.to_sint w <= 4095 =>
  W16.to_sint w <> 0 =>
  W16.to_sint w %% 2 <> 0 =>
  let d0 = W4u16.sigextu64 w in
  let d1 = if d0 \slt W64.zero then -d0 else d0 in
  let idx = (d1 - W64.one) `>>` W8.of_int 1 in
  W64.to_uint idx = (`|W16.to_sint w| - 1) %/ 2 /\
  0 <= W64.to_uint idx < 2048 /\
  2 * W64.to_uint idx + 1 = `|W16.to_sint w| /\
  d1 = W64.of_int (2 * W64.to_uint idx + 1) /\
  idx = ((W64.of_int (2 * W64.to_uint idx + 1) - W64.one) `>>` W8.of_int 1).
proof.
  move=> hbd hnz hodd /=.
  have hd1_eq : (if W4u16.sigextu64 w \slt W64.zero then - (W4u16.sigextu64 w) else W4u16.sigextu64 w) =
                W64.of_int `|W16.to_sint w|.
  - rewrite sigextu64_slt0_iff /W4u16.sigextu64; case: (W16.to_sint w < 0) => hlt /=.
    + apply W64.to_uint_eq; rewrite W64.to_uintN !W64.of_uintK W64_mod /W /=; clear -hbd hlt; smt().
    + by apply W64.to_uint_eq; rewrite !W64.of_uintK W64_mod /W /=; clear -hbd hlt; smt().
  have hsub : W64.of_int `|W16.to_sint w| - W64.one = W64.of_int (`|W16.to_sint w| - 1).
  - apply W64.to_uint_eq; rewrite W64.to_uintB;
      [rewrite W64.uleE !W64.of_uintK W64_mod /W /=; clear -hbd hnz; smt() |
       rewrite !W64.of_uintK W64_mod /W /=; clear -hbd hnz; smt()].
  have hidx_eq : ((W64.of_int (`|W16.to_sint w| - 1)) `>>` W8.of_int 1) =
                 W64.of_int ((`|W16.to_sint w| - 1) %/ 2).
  - by apply W64.to_uint_eq; rewrite W64.shr_div_le // expr1 !W64.of_uintK W64_mod /W /=; clear -hbd hnz; smt().
  have hidx_val : W64.to_uint ((W64.of_int (`|W16.to_sint w| - 1)) `>>` W8.of_int 1) =
                  (`|W16.to_sint w| - 1) %/ 2.
  - by rewrite hidx_eq W64.of_uintK W64_mod /W; clear -hbd hnz; smt().
  have hodd_abs : `|W16.to_sint w| %% 2 = 1 by clear -hodd; smt().
  rewrite hd1_eq hsub hidx_val.
  split; first by [].
  split; first by clear -hbd hnz hodd_abs; smt().
  split; first by clear -hbd hnz hodd_abs; smt().
  by split; [congr; clear -hbd hnz hodd_abs; smt() | rewrite (_ : 2 * ((`|W16.to_sint w| - 1) %/ 2) = `|W16.to_sint w| - 1) 1:/#].
qed.

lemma xor1_eff_neg (sneg d : W64.t) :
  (sneg = W64.zero \/ sneg = W64.one) =>
  let en = if d \slt W64.zero then sneg `^` W64.one else sneg in
  (en = W64.zero \/ en = W64.one) /\
  (forall (v : K1.Fp.zmod), (if en = W64.zero then v else -v) =
             (if d \slt W64.zero then - (if sneg = W64.zero then v else -v)
              else (if sneg = W64.zero then v else -v))).
proof.
  move=> hsneg /=.
  have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  case: (d \slt W64.zero) => hlt.
  - case: hsneg => ->.
    + by rewrite W64.xor0w; split; [right | move=> v; rewrite h10].
    + by rewrite W64.xorwK; split; [left | move=> v /=; rewrite h10 /=; ring].
  - by split; [exact hsneg | move=> v].
qed.

lemma xor1_eff_neg_fp (sneg d : W64.t) (v : K1.Fp.zmod) :
  (sneg = W64.zero \/ sneg = W64.one) =>
  let en = if d \slt W64.zero then sneg `^` W64.one else sneg in
  (en <> W64.zero <=>
   (if d \slt W64.zero then (sneg = W64.zero) else (sneg <> W64.zero))).
proof.
  move=> hsneg /=; have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  case: (d \slt W64.zero) => hlt /=; last by [].
  by case: hsneg => ->; [rewrite W64.xor0w h10 | rewrite W64.xorwK].
qed.

lemma orw2_zero_iff (a b : W64.t) :
  ((a `|` b) = W64.zero) <=> (a = W64.zero /\ b = W64.zero).
proof.
  split => [h | [-> ->]]; last by rewrite W64.or0w.
  split; apply W64.wordP => i hi; rewrite W64.zerowE //=;
    have := W64.wordP (a `|` b) W64.zero; move=> [h0 _];
    have := h0 h i hi; rewrite W64.orwE W64.zerowE //; smt().
qed.

lemma orw4_zero_iff (a b c d : W64.t) :
  (((((a `|` b) `|` c) `|` d) = W64.zero) <=>
   (a = W64.zero /\ b = W64.zero /\ c = W64.zero /\ d = W64.zero)).
proof. by rewrite !orw2_zero_iff; smt(). qed.

lemma ptr_add_valid32_base (g_tbl : W64.t) (t : int) :
  valid_ptr_gtbl g_tbl => 0 <= t < 2048 =>
  valid_ptr32 (g_tbl + W64.of_int (64 * t)) /\
  valid_ptr32 (g_tbl + W64.of_int (64 * t) + W64.of_int 32) /\
  valid_ptr32 (g_tbl + W64.of_int (131072 + 32 * t)) /\
  (g_tbl + W64.of_int (64 * t) + W64.of_int 32 = g_tbl + W64.of_int (64 * t + 32)).
proof.
  move=> hv ht.
  have hv' : W64.to_uint g_tbl + 196608 <= W by exact hv.
  have h64t : W64.to_uint (g_tbl + W64.of_int (64 * t)) = W64.to_uint g_tbl + 64 * t
    by apply ptr_add_small64; [clear -ht; smt() | clear -hv' ht; smt()].
  have h131t : W64.to_uint (g_tbl + W64.of_int (131072 + 32 * t)) = W64.to_uint g_tbl + (131072 + 32 * t)
    by apply ptr_add_small64; [clear -ht; smt() | clear -hv' ht; smt()].
  have h32eq : g_tbl + W64.of_int (64 * t) + W64.of_int 32 = g_tbl + W64.of_int (64 * t + 32).
  - apply W64.to_uint_eq; rewrite (ptr_add_small64 (g_tbl + W64.of_int (64 * t)) 32);
      [clear -ht; smt() | rewrite h64t; clear -hv' ht; smt() |].
    by rewrite h64t ptr_add_small64; [clear -ht; smt() | clear -hv' ht; smt() | ring].
  split; first by rewrite /valid_ptr32 h64t; clear -hv' ht; smt().
  split; first by rewrite /valid_ptr32 h32eq ptr_add_small64; [clear -ht; smt() | clear -hv' ht; smt() | clear -hv' ht; smt()].
  split; first by rewrite /valid_ptr32 h131t; clear -hv' ht; smt().
  exact h32eq.
qed.

lemma load4_val_of_limbs (m : global_mem_t) (p : W64.t) (a : W64.t Array4.t) :
  valid_ptr32 p =>
  (forall j, 0 <= j < 4 => a.[j] = loadW64 m (W64.to_uint (p + W64.of_int (8 * j)))) =>
  val4_arr a = load4_val m p.
proof.
  move=> hv ha; rewrite /val4_arr /load4_val /load4 /=.
  rewrite (ha 0 _) // (ha 1 _) // (ha 2 _) // (ha 3 _) //.
  have h0 : W64.to_uint (p + W64.of_int (8 * 0)) = W64.to_uint p by rewrite (_ : 8 * 0 = 0) // ptr_add_0.
  have h1 : W64.to_uint (p + W64.of_int (8 * 1)) = W64.to_uint p + 8 by rewrite (_ : 8 * 1 = 8) // ptr_add_small.
  have h2 : W64.to_uint (p + W64.of_int (8 * 2)) = W64.to_uint p + 16 by rewrite (_ : 8 * 2 = 16) // ptr_add_small.
  have h3 : W64.to_uint (p + W64.of_int (8 * 3)) = W64.to_uint p + 24 by rewrite (_ : 8 * 3 = 24) // ptr_add_small.
  by rewrite h0 h1 h2 h3.
qed.

lemma load4_gtbl_base (m : global_mem_t) (g_tbl : W64.t) (t : int) (ax ay : W64.t Array4.t) :
  valid_ptr_gtbl g_tbl => valid_k1_pub_gtbl m g_tbl => 0 <= t < 2048 =>
  let gp = g_tbl + (((W64.of_int (2 * t + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6) in
  (forall j, 0 <= j < 4 => ax.[j] = loadW64 m (W64.to_uint (gp + W64.of_int (8 * j)))) =>
  (forall j, 0 <= j < 4 => ay.[j] = loadW64 m (W64.to_uint ((gp + W64.of_int 32) + W64.of_int (8 * j)))) =>
  0 <= val4_arr ax < P_K1_val /\ 0 <= val4_arr ay < P_K1_val /\
  ECAff (arr4_fp ax) (arr4_fp ay) = K1.ec_mul (2 * t + 1) G_K1.
proof.
  move=> hptr htbl ht gp hax hay.
  have hgp : gp = g_tbl + W64.of_int (64 * t) by exact (gtbl_off_base g_tbl t hptr ht).
  have [hv1 [hv2 [_ heq32]]] := ptr_add_valid32_base g_tbl t hptr ht.
  have [hx_bd [hy_bd [_ [hG _]]]] := htbl t ht.
  have hax_val : val4_arr ax = load4_val m (g_tbl + W64.of_int (64 * t))
    by apply (load4_val_of_limbs m _ ax hv1) => j hj; rewrite -hgp; exact (hax j hj).
  have hay_val : val4_arr ay = load4_val m (g_tbl + W64.of_int (64 * t + 32))
    by rewrite -heq32; apply (load4_val_of_limbs m _ ay hv2) => j hj; rewrite -hgp; exact (hay j hj).
  split; first by rewrite hax_val.
  split; first by rewrite hay_val.
  by rewrite hG /arr4_fp hax_val hay_val.
qed.

lemma load4_gtbl_phix (m : global_mem_t) (g_tbl : W64.t) (t : int) (ax ay : W64.t Array4.t) :
  valid_ptr_gtbl g_tbl => valid_k1_pub_gtbl m g_tbl => 0 <= t < 2048 =>
  let gpx = ((((W64.of_int (2 * t + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 5) + W64.of_int 131072 + g_tbl) in
  let gpy = g_tbl + (((W64.of_int (2 * t + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6) in
  (forall j, 0 <= j < 4 => ax.[j] = loadW64 m (W64.to_uint (gpx + W64.of_int (8 * j)))) =>
  (forall j, 0 <= j < 4 => ay.[j] = loadW64 m (W64.to_uint ((gpy + W64.of_int 32) + W64.of_int (8 * j)))) =>
  0 <= val4_arr ax < P_K1_val /\ 0 <= val4_arr ay < P_K1_val /\
  ECAff (arr4_fp ax) (arr4_fp ay) = K1.ec_mul ((2 * t + 1) * K1_LAM_val) G_K1.
proof.
  move=> hptr htbl ht gpx gpy hax hay.
  have hgpx : gpx = g_tbl + W64.of_int (131072 + 32 * t) by exact (gtbl_off_phix g_tbl t hptr ht).
  have hgpy : gpy = g_tbl + W64.of_int (64 * t) by exact (gtbl_off_base g_tbl t hptr ht).
  have [_ [hv2 [hv3 heq32]]] := ptr_add_valid32_base g_tbl t hptr ht.
  have [_ [hy_bd [hpx_bd [hG hphi]]]] := htbl t ht.
  have hax_val : val4_arr ax = load4_val m (g_tbl + W64.of_int (131072 + 32 * t))
    by apply (load4_val_of_limbs m _ ax hv3) => j hj; rewrite -hgpx; exact (hax j hj).
  have hay_val : val4_arr ay = load4_val m (g_tbl + W64.of_int (64 * t + 32))
    by rewrite -heq32; apply (load4_val_of_limbs m _ ay hv2) => j hj; rewrite -hgpy; exact (hay j hj).
  split; first by rewrite hax_val.
  split; first by rewrite hay_val.
  rewrite /arr4_fp hax_val hay_val -hphi.
  rewrite k1_phi_eq_lam_mul; first exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  by rewrite (IntID.mulrC (2 * t + 1) K1_LAM_val) (K1.ec_mul_mul K1_LAM_val (2 * t + 1) G_K1 G_K1_on_curve).
qed.

(* ============================================================================ *)
(* 3. Partial Linear-Combination Points and Algebraic Step / Skip / Final       *)
(* ============================================================================ *)

op lc_signed (sneg : W64.t) (d : int) : int =
  if sneg = W64.zero then d else -d.

op lc_pt2 (s1 s2 : W64.t) (w1 w2 : W16.t Array132.t) (max_len bit : int) : K1.pt =
  K1.ec_add
    (K1.ec_mul (lc_signed s1 (wnaf_slice w1 bit (max_len - bit))) G_K1)
    (K1.ec_mul (lc_signed s2 (wnaf_slice w2 bit (max_len - bit)) * K1_LAM_val) G_K1).

op lc_pt4 (Q : K1.pt) (s1 s2 s3 s4 : W64.t)
          (w1 w2 w3 w4 : W16.t Array132.t) (max_len bit : int) : K1.pt =
  K1.ec_add
    (lc_pt2 s1 s2 w1 w2 max_len bit)
    (K1.ec_add
      (K1.ec_mul (lc_signed s3 (wnaf_slice w3 bit (max_len - bit))) Q)
      (K1.ec_mul (lc_signed s4 (wnaf_slice w4 bit (max_len - bit)) * K1_LAM_val) Q)).

lemma lc_pt2_on_curve s1 s2 w1 w2 max_len bit :
  K1.on_curve (lc_pt2 s1 s2 w1 w2 max_len bit).
proof.
  by apply K1.ec_add_on_curve; exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
qed.

lemma lc_pt4_on_curve Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit :
  K1.on_curve Q => K1.on_curve (lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit).
proof.
  move=> hQ; apply K1.ec_add_on_curve; first exact lc_pt2_on_curve.
  by apply K1.ec_add_on_curve; exact (K1.ec_mul_on_curve _ _ hQ).
qed.

lemma lc_pt2_empty s1 s2 w1 w2 max_len :
  lc_pt2 s1 s2 w1 w2 max_len max_len = ECInf.
proof.
  by rewrite /lc_pt2 /= !wnaf_slice0 // /lc_signed /= !K1.ec_mul_0 K1.ec_add_0l.
qed.

lemma lc_pt4_empty Q s1 s2 s3 s4 w1 w2 w3 w4 max_len :
  lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len max_len = ECInf.
proof.
  by rewrite /lc_pt4 lc_pt2_empty /= !wnaf_slice0 // /lc_signed /= !K1.ec_mul_0 !K1.ec_add_0l.
qed.

lemma lc_signed_add s a b :
  lc_signed s (a + 2 * b) = lc_signed s a + 2 * lc_signed s b.
proof. by rewrite /lc_signed; case: (s = W64.zero) => _; ring. qed.

lemma k1_ec_mul_add_pt (k : int) (P Q : K1.pt) :
  K1.on_curve P => K1.on_curve Q =>
  K1.ec_mul k (K1.ec_add P Q) = K1.ec_add (K1.ec_mul k P) (K1.ec_mul k Q).
proof.
  move=> hP hQ; have hPQ : K1.on_curve (K1.ec_add P Q) by exact (K1.ec_add_on_curve P Q hP hQ).
  have hnat : forall n, 0 <= n =>
    K1.ec_mul_nat n (K1.ec_add P Q) = K1.ec_add (K1.ec_mul_nat n P) (K1.ec_mul_nat n Q).
  - elim/natind => [n hle hn | n hn ih _].
    + have -> : n = 0 by smt().
      by rewrite /K1.ec_mul_nat !iter0 // K1.ec_add_0l.
    + rewrite /K1.ec_mul_nat !iterS // -/(K1.ec_mul_nat n P) -/(K1.ec_mul_nat n Q) -/(K1.ec_mul_nat n (K1.ec_add P Q)) (ih hn).
      have hnP := K1.ec_mul_nat_on_curve n P hP.
      have hnQ := K1.ec_mul_nat_on_curve n Q hQ.
      have hPQnQ := K1.ec_add_on_curve _ _ hQ hnQ.
      rewrite (K1.ec_add_assoc P Q _ hP hQ (K1.ec_add_on_curve _ _ hnP hnQ)).
      rewrite -(K1.ec_add_assoc Q _ _ hQ hnP hnQ) (K1.ec_add_comm Q _ hQ hnP).
      rewrite (K1.ec_add_assoc _ Q _ hnP hQ hnQ).
      by rewrite -(K1.ec_add_assoc P _ _ hP hnP hPQnQ).
  rewrite /K1.ec_mul; case: (0 <= k) => hk; first exact (hnat k hk).
  have hk_neg : 0 <= -k by smt().
  rewrite (hnat (-k) hk_neg) K1.ec_neg_add; try exact (K1.ec_mul_nat_on_curve _ _ hP); try exact (K1.ec_mul_nat_on_curve _ _ hQ); done.
qed.

lemma lc_pt2_step_combine s1 s2 w1 w2 max_len bit :
  0 <= bit < max_len =>
  let acc0 = K1.ec_mul 2 (lc_pt2 s1 s2 w1 w2 max_len (bit + 1)) in
  let t1 = K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1 in
  let t2 = K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1 in
  K1.ec_add (K1.ec_add acc0 t1) t2 = lc_pt2 s1 s2 w1 w2 max_len bit.
proof.
  move=> hbd /=.
  have h1on : K1.on_curve (K1.ec_mul (lc_signed s1 (wnaf_slice w1 (bit + 1) (max_len - (bit + 1)))) G_K1)
    by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have h2on : K1.on_curve (K1.ec_mul (lc_signed s2 (wnaf_slice w2 (bit + 1) (max_len - (bit + 1))) * K1_LAM_val) G_K1)
    by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht1 : K1.on_curve (K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1)
    by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht2 : K1.on_curve (K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1)
    by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  pose A1 := K1.ec_mul (2 * lc_signed s1 (wnaf_slice w1 (bit + 1) (max_len - (bit + 1)))) G_K1.
  pose A2 := K1.ec_mul (2 * (lc_signed s2 (wnaf_slice w2 (bit + 1) (max_len - (bit + 1))) * K1_LAM_val)) G_K1.
  have hA1 : K1.on_curve A1 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have hA2 : K1.on_curve A2 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have h2mul : K1.ec_mul 2 (lc_pt2 s1 s2 w1 w2 max_len (bit + 1)) = K1.ec_add A1 A2.
  - by rewrite /lc_pt2 k1_ec_mul_add_pt // -!K1.ec_mul_mul 1,2:G_K1_on_curve.
  have hassoc :
    K1.ec_add (K1.ec_add (K1.ec_add A1 A2) (K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1))
              (K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1) =
    K1.ec_add (K1.ec_add A1 (K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1))
              (K1.ec_add A2 (K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1)).
  - rewrite (K1.ec_add_assoc A1 A2 _ hA1 hA2 ht1) (K1.ec_add_comm A2 _ hA2 ht1).
    rewrite -(K1.ec_add_assoc A1 _ A2 hA1 ht1 hA2).
    by rewrite (K1.ec_add_assoc _ A2 _ _ hA2 ht2); first exact (K1.ec_add_on_curve _ _ hA1 ht1).
  rewrite h2mul hassoc /lc_pt2 /A1 /A2 -!K1.ec_mul_add /=; try exact G_K1_on_curve.
  have hs1 : wnaf_slice w1 bit (max_len - bit) = W16.to_sint w1.[bit] + 2 * wnaf_slice w1 (bit + 1) (max_len - (bit + 1))
    by rewrite (_ : max_len - bit = (max_len - (bit + 1)) + 1) 1:/# wnaf_slice_cons 1:/#.
  have hs2 : wnaf_slice w2 bit (max_len - bit) = W16.to_sint w2.[bit] + 2 * wnaf_slice w2 (bit + 1) (max_len - (bit + 1))
    by rewrite (_ : max_len - bit = (max_len - (bit + 1)) + 1) 1:/# wnaf_slice_cons 1:/#.
  by rewrite hs1 hs2 !lc_signed_add; congr; try ring.
qed.

lemma lc_pt4_step_combine Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit :
  K1.on_curve Q => 0 <= bit < max_len =>
  let acc0 = K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len (bit + 1)) in
  let t1 = K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1 in
  let t2 = K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1 in
  let t3 = K1.ec_mul (lc_signed s3 (W16.to_sint w3.[bit])) Q in
  let t4 = K1.ec_mul (lc_signed s4 (W16.to_sint w4.[bit]) * K1_LAM_val) Q in
  K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_add acc0 t1) t2) t3) t4 =
  lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit.
proof.
  move=> hQ hbd /=.
  pose P2 := lc_pt2 s1 s2 w1 w2 max_len (bit + 1).
  pose P3 := K1.ec_mul (lc_signed s3 (wnaf_slice w3 (bit + 1) (max_len - (bit + 1)))) Q.
  pose P4 := K1.ec_mul (lc_signed s4 (wnaf_slice w4 (bit + 1) (max_len - (bit + 1))) * K1_LAM_val) Q.
  pose t1 := K1.ec_mul (lc_signed s1 (W16.to_sint w1.[bit])) G_K1.
  pose t2 := K1.ec_mul (lc_signed s2 (W16.to_sint w2.[bit]) * K1_LAM_val) G_K1.
  pose t3 := K1.ec_mul (lc_signed s3 (W16.to_sint w3.[bit])) Q.
  pose t4 := K1.ec_mul (lc_signed s4 (W16.to_sint w4.[bit]) * K1_LAM_val) Q.
  have hP2 : K1.on_curve P2 by exact lc_pt2_on_curve.
  have hP3 : K1.on_curve P3 by exact (K1.ec_mul_on_curve _ _ hQ).
  have hP4 : K1.on_curve P4 by exact (K1.ec_mul_on_curve _ _ hQ).
  have ht1 : K1.on_curve t1 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht2 : K1.on_curve t2 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht3 : K1.on_curve t3 by exact (K1.ec_mul_on_curve _ _ hQ).
  have ht4 : K1.on_curve t4 by exact (K1.ec_mul_on_curve _ _ hQ).
  have h2mul : K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len (bit + 1)) =
               K1.ec_add (K1.ec_mul 2 P2) (K1.ec_add (K1.ec_mul 2 P3) (K1.ec_mul 2 P4)).
  - rewrite /lc_pt4 -/P2 -/P3 -/P4 (k1_ec_mul_add_pt 2 P2 _);
      [exact hP2 | exact (K1.ec_add_on_curve _ _ hP3 hP4) |].
    by rewrite (k1_ec_mul_add_pt 2 P3 P4 hP3 hP4).
  have h2P2 : K1.on_curve (K1.ec_mul 2 P2) by exact (K1.ec_mul_on_curve _ _ hP2).
  have h2P3 : K1.on_curve (K1.ec_mul 2 P3) by exact (K1.ec_mul_on_curve _ _ hP3).
  have h2P4 : K1.on_curve (K1.ec_mul 2 P4) by exact (K1.ec_mul_on_curve _ _ hP4).
  have h2P34 : K1.on_curve (K1.ec_add (K1.ec_mul 2 P3) (K1.ec_mul 2 P4)) by exact (K1.ec_add_on_curve _ _ h2P3 h2P4).
  have ht12 : K1.on_curve (K1.ec_add t1 t2) by exact (K1.ec_add_on_curve _ _ ht1 ht2).
  have hGpart : K1.ec_add (K1.ec_add (K1.ec_mul 2 P2) t1) t2 = lc_pt2 s1 s2 w1 w2 max_len bit
    by exact (lc_pt2_step_combine s1 s2 w1 w2 max_len bit hbd).
  have hre :
    K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_mul 2 P2) (K1.ec_add (K1.ec_mul 2 P3) (K1.ec_mul 2 P4))) t1) t2) t3) t4 =
    K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_mul 2 P2) t1) t2)
              (K1.ec_add (K1.ec_add (K1.ec_mul 2 P3) t3) (K1.ec_add (K1.ec_mul 2 P4) t4)).
  - rewrite (K1.ec_add_assoc (K1.ec_mul 2 P2) _ t1 h2P2 h2P34 ht1).
    rewrite (K1.ec_add_comm (K1.ec_add (K1.ec_mul 2 P3) (K1.ec_mul 2 P4)) t1 h2P34 ht1).
    rewrite -(K1.ec_add_assoc (K1.ec_mul 2 P2) t1 _ h2P2 ht1 h2P34).
    have h2P2t1 : K1.on_curve (K1.ec_add (K1.ec_mul 2 P2) t1) by exact (K1.ec_add_on_curve _ _ h2P2 ht1).
    rewrite (K1.ec_add_assoc _ _ t2 h2P2t1 h2P34 ht2) (K1.ec_add_comm _ t2 h2P34 ht2).
    rewrite -(K1.ec_add_assoc _ t2 _ h2P2t1 ht2 h2P34).
    have hGloc : K1.on_curve (K1.ec_add (K1.ec_add (K1.ec_mul 2 P2) t1) t2) by exact (K1.ec_add_on_curve _ _ h2P2t1 ht2).
    rewrite (K1.ec_add_assoc _ _ t3 hGloc h2P34 ht3).
    rewrite (K1.ec_add_assoc _ _ t4 hGloc _ ht4); first exact (K1.ec_add_on_curve _ _ h2P34 ht3).
    congr; rewrite (K1.ec_add_assoc (K1.ec_mul 2 P3) (K1.ec_mul 2 P4) t3 h2P3 h2P4 ht3).
    rewrite (K1.ec_add_comm (K1.ec_mul 2 P4) t3 h2P4 ht3).
    rewrite -(K1.ec_add_assoc (K1.ec_mul 2 P3) t3 (K1.ec_mul 2 P4) h2P3 ht3 h2P4).
    by rewrite (K1.ec_add_assoc _ (K1.ec_mul 2 P4) t4 _ h2P4 ht4); first exact (K1.ec_add_on_curve _ _ h2P3 ht3).
  rewrite h2mul hre hGpart /lc_pt4; congr.
  rewrite /P3 /P4 /t3 /t4 -!K1.ec_mul_mul 1,2:hQ -!K1.ec_mul_add; try exact hQ.
  have hs3 : wnaf_slice w3 bit (max_len - bit) = W16.to_sint w3.[bit] + 2 * wnaf_slice w3 (bit + 1) (max_len - (bit + 1))
    by rewrite (_ : max_len - bit = (max_len - (bit + 1)) + 1) 1:/# wnaf_slice_cons 1:/#.
  have hs4 : wnaf_slice w4 bit (max_len - bit) = W16.to_sint w4.[bit] + 2 * wnaf_slice w4 (bit + 1) (max_len - (bit + 1))
    by rewrite (_ : max_len - bit = (max_len - (bit + 1)) + 1) 1:/# wnaf_slice_cons 1:/#.
  by rewrite hs3 hs4 !lc_signed_add; congr; try ring.
qed.

lemma lc_pt2_zero_skip s1 s2 w1 w2 max_len bit1 bit0 :
  0 <= bit1 < bit0 < max_len =>
  (forall j, bit1 < j < bit0 => w1.[j] = W16.zero /\ w2.[j] = W16.zero) =>
  K1.ec_mul (exp 2 (bit0 - bit1)) (lc_pt2 s1 s2 w1 w2 max_len bit0) =
  K1.ec_mul 2 (lc_pt2 s1 s2 w1 w2 max_len (bit1 + 1)).
proof.
  move=> hbd hz; rewrite /lc_pt2 !k1_ec_mul_add_pt; try exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  rewrite -!K1.ec_mul_mul 1..4:G_K1_on_curve.
  have hs1 : exp 2 (bit0 - bit1) * wnaf_slice w1 bit0 (max_len - bit0) =
             2 * wnaf_slice w1 (bit1 + 1) (max_len - (bit1 + 1))
    by apply wnaf_slice_zero_skip; [clear -hbd; smt() | move=> j hj; have [h _] := hz j hj; exact h].
  have hs2 : exp 2 (bit0 - bit1) * wnaf_slice w2 bit0 (max_len - bit0) =
             2 * wnaf_slice w2 (bit1 + 1) (max_len - (bit1 + 1))
    by apply wnaf_slice_zero_skip; [clear -hbd; smt() | move=> j hj; have [_ h] := hz j hj; exact h].
  have -> : exp 2 (bit0 - bit1) * lc_signed s1 (wnaf_slice w1 bit0 (max_len - bit0)) =
            2 * lc_signed s1 (wnaf_slice w1 (bit1 + 1) (max_len - (bit1 + 1))).
  - by rewrite /lc_signed; case: (s1 = W64.zero) => _; smt().
  have -> : exp 2 (bit0 - bit1) * (lc_signed s2 (wnaf_slice w2 bit0 (max_len - bit0)) * K1_LAM_val) =
            2 * (lc_signed s2 (wnaf_slice w2 (bit1 + 1) (max_len - (bit1 + 1))) * K1_LAM_val).
  - by rewrite /lc_signed; case: (s2 = W64.zero) => _; smt().
  done.
qed.

lemma lc_pt4_zero_skip Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit1 bit0 :
  K1.on_curve Q => 0 <= bit1 < bit0 < max_len =>
  (forall j, bit1 < j < bit0 =>
    w1.[j] = W16.zero /\ w2.[j] = W16.zero /\ w3.[j] = W16.zero /\ w4.[j] = W16.zero) =>
  K1.ec_mul (exp 2 (bit0 - bit1)) (lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len bit0) =
  K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len (bit1 + 1)).
proof.
  move=> hQ hbd hz; rewrite /lc_pt4.
  rewrite (k1_ec_mul_add_pt (exp 2 (bit0 - bit1)) (lc_pt2 s1 s2 w1 w2 max_len bit0) _);
    [exact lc_pt2_on_curve | apply K1.ec_add_on_curve; exact (K1.ec_mul_on_curve _ _ hQ) |].
  rewrite (k1_ec_mul_add_pt 2 (lc_pt2 s1 s2 w1 w2 max_len (bit1 + 1)) _);
    [exact lc_pt2_on_curve | apply K1.ec_add_on_curve; exact (K1.ec_mul_on_curve _ _ hQ) |].
  rewrite (k1_ec_mul_add_pt (exp 2 (bit0 - bit1)) (K1.ec_mul _ Q) (K1.ec_mul _ Q));
    [exact (K1.ec_mul_on_curve _ _ hQ) | exact (K1.ec_mul_on_curve _ _ hQ) |].
  rewrite (k1_ec_mul_add_pt 2 (K1.ec_mul _ Q) (K1.ec_mul _ Q));
    [exact (K1.ec_mul_on_curve _ _ hQ) | exact (K1.ec_mul_on_curve _ _ hQ) |].
  have h2 : K1.ec_mul (exp 2 (bit0 - bit1)) (lc_pt2 s1 s2 w1 w2 max_len bit0) =
            K1.ec_mul 2 (lc_pt2 s1 s2 w1 w2 max_len (bit1 + 1)).
  - by apply lc_pt2_zero_skip; [exact hbd | move=> j hj; have [? [? _]] := hz j hj].
  rewrite h2 -!K1.ec_mul_mul 1..4:hQ; congr.
  have hs3 : exp 2 (bit0 - bit1) * wnaf_slice w3 bit0 (max_len - bit0) =
             2 * wnaf_slice w3 (bit1 + 1) (max_len - (bit1 + 1))
    by apply wnaf_slice_zero_skip; [clear -hbd; smt() | move=> j hj; have [_ [_ [? _]]] := hz j hj].
  have hs4 : exp 2 (bit0 - bit1) * wnaf_slice w4 bit0 (max_len - bit0) =
             2 * wnaf_slice w4 (bit1 + 1) (max_len - (bit1 + 1))
    by apply wnaf_slice_zero_skip; [clear -hbd; smt() | move=> j hj; have [_ [_ [_ ?]]] := hz j hj].
  congr.
  - by congr; rewrite /lc_signed; case: (s3 = W64.zero) => _; smt().
  - by congr; rewrite /lc_signed; case: (s4 = W64.zero) => _; smt().
qed.

lemma k1_on_curve_mul_mod (Q : K1.pt) (k : int) :
  K1.on_curve Q => K1.ec_mul (k %% N_K1_val) Q = K1.ec_mul k Q.
proof.
  move=> hQ; case: (k1_cofactor1 Q hQ) => d [_ ->].
  rewrite -!K1.ec_mul_mul 1,2:G_K1_on_curve G_K1_mul_mod (G_K1_mul_mod (k * d)).
  by congr; rewrite modzMml.
qed.

lemma lc_final_eq_target (Q : K1.pt) (u1 u2 : int)
                         (s1 s2 s3 s4 : W64.t) (l1 l2 l3 l4 max_len : int)
                         (w1 w2 w3 w4 : W16.t Array132.t) :
  K1.on_curve Q =>
  (lc_signed s1 (wnaf_slice w1 0 max_len) + lc_signed s2 (wnaf_slice w2 0 max_len) * K1_LAM_val) %% N_K1_val = u1 =>
  (lc_signed s3 (wnaf_slice w3 0 max_len) + lc_signed s4 (wnaf_slice w4 0 max_len) * K1_LAM_val) %% N_K1_val = u2 =>
  lc_pt4 Q s1 s2 s3 s4 w1 w2 w3 w4 max_len 0 =
  K1.ec_add (K1.ec_mul u1 G_K1) (K1.ec_mul u2 Q).
proof.
  move=> hQ hu1 hu2.
  rewrite /lc_pt4 /lc_pt2 -K1.ec_mul_add 1:G_K1_on_curve -K1.ec_mul_add 1:hQ !subr0.
  by rewrite -hu1 -hu2 -G_K1_mul_mod (k1_on_curve_mul_mod Q _ hQ).
qed.

lemma lc_final2_eq_target (Q : K1.pt) (u1 u2 : int)
                          (s1 s2 : W64.t) (max_len : int) (w1 w2 : W16.t Array132.t) :
  K1.on_curve Q =>
  (lc_signed s1 (wnaf_slice w1 0 max_len) + lc_signed s2 (wnaf_slice w2 0 max_len) * K1_LAM_val) %% N_K1_val = u1 =>
  u2 = 0 =>
  lc_pt2 s1 s2 w1 w2 max_len 0 =
  K1.ec_add (K1.ec_mul u1 G_K1) (K1.ec_mul u2 Q).
proof.
  move=> hQ hu1 ->; rewrite K1.ec_mul_0 K1.ec_add_0r.
  by rewrite /lc_pt2 -K1.ec_mul_add 1:G_K1_on_curve !subr0 -hu1 -G_K1_mul_mod.
qed.

end section K1PubM3a1a.

module RefLC = {
  proc phiq_step (phiq_x:W64.t Array32.t, qtbl:W64.t Array68.t,
                  sbeta:W64.t Array4.t, s_bit:W64.t, aphi:W64.t Array4.t)
    : W64.t Array32.t * W64.t * W64.t Array4.t = {
    var idx:W64.t;
    var j:int;
    idx <- s_bit;
    j <- 0;
    while ((j < 4)) {
      aphi.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
      j <- (j + 1);
    }
    aphi <@ Secp256k1_point_pub.M.fp_mul_s (aphi, sbeta);
    idx <- s_bit;
    j <- 0;
    while ((j < 4)) {
      phiq_x.[(W64.to_uint (idx + (W64.of_int j)))] <- aphi.[j];
      j <- (j + 1);
    }
    return (phiq_x, idx, aphi);
  }

  proc add_g1_plain (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                     w1:W16.t Array132.t, s_neg1:W64.t, s_gtbl:W64.t,
                     z_global:W64.t Array4.t, ag1:W64.t Array4.t,
                     pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var gp:W64.t;
    var j:int;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w1.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg1;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      idx <- (idx `<<` (W8.of_int 6));
      gp <- s_gtbl;
      gp <- (gp + idx);
      j <- 0;
      while ((j < 4)) {
        ag1.[j] <-
        (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
        pt_buf.[j] <- ag1.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        ag1.[j] <-
        (loadW64 Glob.mem
        (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
        j <- (j + 1);
      }
      ag1 <@ Secp256k1_point_pub.M.fp_cneg_canon (ag1, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- ag1.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, ag1, pt_buf);
  }

  proc add_g2_plain (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                     w2:W16.t Array132.t, s_neg2:W64.t, s_gtbl:W64.t,
                     z_global:W64.t Array4.t, ag2:W64.t Array4.t,
                     pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var gp:W64.t;
    var j:int;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w2.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg2;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      gp <- idx;
      gp <- (gp `<<` (W8.of_int 5));
      gp <- (gp + (W64.of_int 131072));
      gp <- (gp + s_gtbl);
      j <- 0;
      while ((j < 4)) {
        ag2.[j] <-
        (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
        pt_buf.[j] <- ag2.[j];
        j <- (j + 1);
      }
      gp <- idx;
      gp <- (gp `<<` (W8.of_int 6));
      gp <- (gp + s_gtbl);
      j <- 0;
      while ((j < 4)) {
        ag2.[j] <-
        (loadW64 Glob.mem
        (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
        j <- (j + 1);
      }
      ag2 <@ Secp256k1_point_pub.M.fp_cneg_canon (ag2, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- ag2.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, ag2, pt_buf);
  }

  proc skip_dbl2 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                  w1:W16.t Array132.t, w2:W16.t Array132.t)
    : W64.t Array12.t * W64.t * W64.t = {
    var bit:W64.t;
    var dbls:W64.t;
    var orw:W64.t;
    var l:W64.t;
    var inf:W64.t;
    bit <- s_bit;
    if (((W64.of_int 0) \ult bit)) {
      dbls <- (W64.of_int 0);
      bit <- (bit - (W64.of_int 1));
      dbls <- (dbls + (W64.of_int 1));
      orw <- (sigextu64 w1.[(W64.to_uint bit)]);
      l <- (sigextu64 w2.[(W64.to_uint bit)]);
      orw <- (orw `|` l);
      if ((orw = (W64.of_int 0))) {
        l <- bit;
      } else {
        l <- (W64.of_int 0);
      }
      while (((W64.of_int 0) \ult l)) {
        bit <- (bit - (W64.of_int 1));
        dbls <- (dbls + (W64.of_int 1));
        orw <- (sigextu64 w1.[(W64.to_uint bit)]);
        l <- (sigextu64 w2.[(W64.to_uint bit)]);
        orw <- (orw `|` l);
        if ((orw = (W64.of_int 0))) {
          l <- bit;
        } else {
          l <- (W64.of_int 0);
        }
      }
      s_bit <- bit;
      inf <- s_inf;
      if ((inf = (W64.of_int 0))) {
        res_0 <@ Secp256k1_point_pub.M.pub_jac_dbl_n (res_0, dbls);
      } else {
      }
      bit <- (W64.of_int 1);
    } else {
      bit <- (W64.of_int 0);
    }
    return (res_0, s_bit, bit);
  }

  proc iter2 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
              w1:W16.t Array132.t, w2:W16.t Array132.t,
              s_neg1:W64.t, s_neg2:W64.t, s_gtbl:W64.t, z_global:W64.t Array4.t,
              ag1:W64.t Array4.t, ag2:W64.t Array4.t, pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t * W64.t *
      W64.t Array4.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    (res_0, s_inf, ag1, pt_buf) <@ add_g1_plain (res_0, s_inf, s_bit, w1, s_neg1, s_gtbl, z_global, ag1, pt_buf);
    (res_0, s_inf, ag2, pt_buf) <@ add_g2_plain (res_0, s_inf, s_bit, w2, s_neg2, s_gtbl, z_global, ag2, pt_buf);
    (res_0, s_bit, bit) <@ skip_dbl2 (res_0, s_inf, s_bit, w1, w2);
    return (res_0, s_inf, s_bit, bit, ag1, ag2, pt_buf);
  }

  proc add_g1_zsc (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                   w1:W16.t Array132.t, s_neg1:W64.t, s_gtbl:W64.t,
                   z_global:W64.t Array4.t, ag3:W64.t Array4.t,
                   pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var gp:W64.t;
    var j:int;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w1.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg1;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      idx <- (idx `<<` (W8.of_int 6));
      gp <- s_gtbl;
      gp <- (gp + idx);
      j <- 0;
      while ((j < 4)) {
        ag3.[j] <-
        (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
        pt_buf.[j] <- ag3.[j];
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        ag3.[j] <-
        (loadW64 Glob.mem
        (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
        j <- (j + 1);
      }
      ag3 <@ Secp256k1_point_pub.M.fp_cneg_canon (ag3, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- ag3.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      inf <- (inf `|` (W64.of_int 2));
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, ag3, pt_buf);
  }

  proc add_g2_zsc (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                   w2:W16.t Array132.t, s_neg2:W64.t, s_gtbl:W64.t,
                   z_global:W64.t Array4.t, ag4:W64.t Array4.t,
                   pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var gp:W64.t;
    var j:int;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w2.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg2;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      gp <- idx;
      gp <- (gp `<<` (W8.of_int 5));
      gp <- (gp + (W64.of_int 131072));
      gp <- (gp + s_gtbl);
      j <- 0;
      while ((j < 4)) {
        ag4.[j] <-
        (loadW64 Glob.mem (W64.to_uint (gp + (W64.of_int (8 * j)))));
        pt_buf.[j] <- ag4.[j];
        j <- (j + 1);
      }
      gp <- idx;
      gp <- (gp `<<` (W8.of_int 6));
      gp <- (gp + s_gtbl);
      j <- 0;
      while ((j < 4)) {
        ag4.[j] <-
        (loadW64 Glob.mem
        (W64.to_uint ((gp + (W64.of_int 32)) + (W64.of_int (8 * j)))));
        j <- (j + 1);
      }
      ag4 <@ Secp256k1_point_pub.M.fp_cneg_canon (ag4, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- ag4.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      inf <- (inf `|` (W64.of_int 2));
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, ag4, pt_buf);
  }

  proc add_q3 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
               w3:W16.t Array132.t, s_neg3:W64.t, qtbl:W64.t Array68.t,
               z_global:W64.t Array4.t, aq1:W64.t Array4.t,
               pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var j:int;
    var l:W64.t;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w3.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg3;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      idx <- (idx `<<` (W8.of_int 2));
      j <- 0;
      while ((j < 4)) {
        l <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
        pt_buf.[j] <- l;
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        aq1.[j] <-
        qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
        j <- (j + 1);
      }
      aq1 <@ Secp256k1_point_pub.M.fp_cneg_lazy (aq1, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- aq1.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, aq1, pt_buf);
  }

  proc add_q4 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
               w4:W16.t Array132.t, s_neg4:W64.t, qtbl:W64.t Array68.t,
               phiq_x:W64.t Array32.t, z_global:W64.t Array4.t,
               aq2:W64.t Array4.t, pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    var d:W64.t;
    var eff_neg:W64.t;
    var idx:W64.t;
    var j:int;
    var l:W64.t;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var inf:W64.t;
    bit <- s_bit;
    d <- (sigextu64 w4.[(W64.to_uint bit)]);
    if ((d <> (W64.of_int 0))) {
      eff_neg <- s_neg4;
      if ((d \slt (W64.of_int 0))) {
        eff_neg <- (eff_neg `^` (W64.of_int 1));
        d <- (- d);
      } else {
      }
      idx <- d;
      idx <- (idx - (W64.of_int 1));
      idx <- (idx `>>` (W8.of_int 1));
      idx <- (idx `<<` (W8.of_int 2));
      j <- 0;
      while ((j < 4)) {
        l <- phiq_x.[(W64.to_uint (idx + (W64.of_int j)))];
        pt_buf.[j] <- l;
        j <- (j + 1);
      }
      j <- 0;
      while ((j < 4)) {
        aq2.[j] <-
        qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
        j <- (j + 1);
      }
      aq2 <@ Secp256k1_point_pub.M.fp_cneg_lazy (aq2, eff_neg);
      j <- 0;
      while ((j < 4)) {
        pt_buf.[(4 + j)] <- aq2.[j];
        j <- (j + 1);
      }
      ppt <- pt_buf;
      pzg <- z_global;
      inf <- s_inf;
      (res_0, inf) <@ Secp256k1_point_pub.M.pub_jac_add_mixed (res_0, inf, ppt, pzg);
      s_inf <- inf;
    } else {
    }
    return (res_0, s_inf, aq2, pt_buf);
  }

  proc skip_dbl4 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
                  w1:W16.t Array132.t, w2:W16.t Array132.t,
                  w3:W16.t Array132.t, w4:W16.t Array132.t)
    : W64.t Array12.t * W64.t * W64.t = {
    var bit:W64.t;
    var dbls:W64.t;
    var orw:W64.t;
    var l:W64.t;
    var inf:W64.t;
    bit <- s_bit;
    if (((W64.of_int 0) \ult bit)) {
      dbls <- (W64.of_int 0);
      bit <- (bit - (W64.of_int 1));
      dbls <- (dbls + (W64.of_int 1));
      orw <- (sigextu64 w1.[(W64.to_uint bit)]);
      l <- (sigextu64 w2.[(W64.to_uint bit)]);
      orw <- (orw `|` l);
      l <- (sigextu64 w3.[(W64.to_uint bit)]);
      orw <- (orw `|` l);
      l <- (sigextu64 w4.[(W64.to_uint bit)]);
      orw <- (orw `|` l);
      if ((orw = (W64.of_int 0))) {
        l <- bit;
      } else {
        l <- (W64.of_int 0);
      }
      while (((W64.of_int 0) \ult l)) {
        bit <- (bit - (W64.of_int 1));
        dbls <- (dbls + (W64.of_int 1));
        orw <- (sigextu64 w1.[(W64.to_uint bit)]);
        l <- (sigextu64 w2.[(W64.to_uint bit)]);
        orw <- (orw `|` l);
        l <- (sigextu64 w3.[(W64.to_uint bit)]);
        orw <- (orw `|` l);
        l <- (sigextu64 w4.[(W64.to_uint bit)]);
        orw <- (orw `|` l);
        if ((orw = (W64.of_int 0))) {
          l <- bit;
        } else {
          l <- (W64.of_int 0);
        }
      }
      s_bit <- bit;
      inf <- s_inf;
      if ((inf = (W64.of_int 0))) {
        res_0 <@ Secp256k1_point_pub.M.pub_jac_dbl_n (res_0, dbls);
      } else {
      }
      bit <- (W64.of_int 1);
    } else {
      bit <- (W64.of_int 0);
    }
    return (res_0, s_bit, bit);
  }

  proc iter4 (res_0:W64.t Array12.t, s_inf:W64.t, s_bit:W64.t,
              w1:W16.t Array132.t, w2:W16.t Array132.t,
              w3:W16.t Array132.t, w4:W16.t Array132.t,
              s_neg1:W64.t, s_neg2:W64.t, s_neg3:W64.t, s_neg4:W64.t,
              s_gtbl:W64.t, qtbl:W64.t Array68.t, phiq_x:W64.t Array32.t,
              z_global:W64.t Array4.t,
              ag3:W64.t Array4.t, ag4:W64.t Array4.t,
              aq1:W64.t Array4.t, aq2:W64.t Array4.t, pt_buf:W64.t Array8.t)
    : W64.t Array12.t * W64.t * W64.t * W64.t *
      W64.t Array4.t * W64.t Array4.t * W64.t Array4.t * W64.t Array4.t * W64.t Array8.t = {
    var bit:W64.t;
    (res_0, s_inf, ag3, pt_buf) <@ add_g1_zsc (res_0, s_inf, s_bit, w1, s_neg1, s_gtbl, z_global, ag3, pt_buf);
    (res_0, s_inf, ag4, pt_buf) <@ add_g2_zsc (res_0, s_inf, s_bit, w2, s_neg2, s_gtbl, z_global, ag4, pt_buf);
    (res_0, s_inf, aq1, pt_buf) <@ add_q3 (res_0, s_inf, s_bit, w3, s_neg3, qtbl, z_global, aq1, pt_buf);
    (res_0, s_inf, aq2, pt_buf) <@ add_q4 (res_0, s_inf, s_bit, w4, s_neg4, qtbl, phiq_x, z_global, aq2, pt_buf);
    (res_0, s_bit, bit) <@ skip_dbl4 (res_0, s_inf, s_bit, w1, w2, w3, w4);
    return (res_0, s_inf, s_bit, bit, ag3, ag4, aq1, aq2, pt_buf);
  }

  proc verify_lc (res_0:W64.t Array12.t, u1_p:W64.t Array4.t,
                  u2_p:W64.t Array4.t, q_p:W64.t Array8.t,
                  g_tbl:W64.t) : W64.t Array12.t * W64.t = {
    var inf:W64.t;
    var s_gtbl:W64.t;
    var j:int;
    var su2_loc:W64.t Array4.t;
    var sq_copy:W64.t Array8.t;
    var glv1:W64.t Array6.t;
    var pglv:W64.t Array6.t;
    var s_neg1:W64.t;
    var s_neg2:W64.t;
    var k0:W64.t;
    var k1:W64.t;
    var tw:W64.t;
    var w1:W16.t Array132.t;
    var pw:W16.t Array132.t;
    var l:W64.t;
    var s_l1:W64.t;
    var w2:W16.t Array132.t;
    var s_l2:W64.t;
    var glv2:W64.t Array6.t;
    var pu_tmp:W64.t Array4.t;
    var s_neg3:W64.t;
    var s_neg4:W64.t;
    var w3:W16.t Array132.t;
    var s_l3:W64.t;
    var w4:W16.t Array132.t;
    var s_l4:W64.t;
    var max_len:W64.t;
    var s_max:W64.t;
    var z16:W16.t;
    var z_global:W64.t Array4.t;
    var s_inf:W64.t;
    var qtbl:W64.t Array68.t;
    var pqtbl:W64.t Array68.t;
    var pq0:W64.t Array8.t;
    var ok:W64.t;
    var sbeta:W64.t Array4.t;
    var idx:W64.t;
    var s_bit:W64.t;
    var aphi:W64.t Array4.t;
    var phiq_x:W64.t Array32.t;
    var bit:W64.t;
    var ag3:W64.t Array4.t;
    var pt_buf:W64.t Array8.t;
    var ppt:W64.t Array8.t;
    var pzg:W64.t Array4.t;
    var ag4:W64.t Array4.t;
    var aq1:W64.t Array4.t;
    var aq2:W64.t Array4.t;
    var azf:W64.t Array4.t;
    var ag1:W64.t Array4.t;
    var ag2:W64.t Array4.t;
    ag1 <- witness;
    ag2 <- witness;
    ag3 <- witness;
    ag4 <- witness;
    aphi <- witness;
    aq1 <- witness;
    aq2 <- witness;
    azf <- witness;
    glv1 <- witness;
    glv2 <- witness;
    pglv <- witness;
    phiq_x <- witness;
    ppt <- witness;
    pq0 <- witness;
    pqtbl <- witness;
    pt_buf <- witness;
    pu_tmp <- witness;
    pw <- witness;
    pzg <- witness;
    qtbl <- witness;
    sbeta <- witness;
    sq_copy <- witness;
    su2_loc <- witness;
    w1 <- witness;
    w2 <- witness;
    w3 <- witness;
    w4 <- witness;
    z_global <- witness;
    s_gtbl <- g_tbl;
    j <- 0;
    while ((j < 4)) {
      su2_loc.[j] <- u2_p.[j];
      j <- (j + 1);
    }
    j <- 0;
    while ((j < 8)) {
      sq_copy.[j] <- q_p.[j];
      j <- (j + 1);
    }
    pglv <- glv1;
    pglv <@ Secp256k1_point_pub.M.pub_glv_split_fn (pglv, u1_p);
    s_neg1 <- pglv.[0];
    s_neg2 <- pglv.[3];
    k0 <- pglv.[1];
    k1 <- pglv.[2];
    tw <- (W64.of_int 8192);
    pw <- w1;
    (pw, l) <@ Secp256k1_point_pub.M.pub_wnaf_encode_128 (pw, k0, k1, tw);
    w1 <- pw;
    s_l1 <- l;
    k0 <- pglv.[4];
    k1 <- pglv.[5];
    tw <- (W64.of_int 8192);
    pw <- w2;
    (pw, l) <@ Secp256k1_point_pub.M.pub_wnaf_encode_128 (pw, k0, k1, tw);
    w2 <- pw;
    s_l2 <- l;
    pglv <- glv2;
    pu_tmp <- su2_loc;
    pglv <@ Secp256k1_point_pub.M.pub_glv_split_fn (pglv, pu_tmp);
    s_neg3 <- pglv.[0];
    s_neg4 <- pglv.[3];
    k0 <- pglv.[1];
    k1 <- pglv.[2];
    tw <- (W64.of_int 32);
    pw <- w3;
    (pw, l) <@ Secp256k1_point_pub.M.pub_wnaf_encode_128 (pw, k0, k1, tw);
    w3 <- pw;
    s_l3 <- l;
    k0 <- pglv.[4];
    k1 <- pglv.[5];
    tw <- (W64.of_int 32);
    pw <- w4;
    (pw, l) <@ Secp256k1_point_pub.M.pub_wnaf_encode_128 (pw, k0, k1, tw);
    w4 <- pw;
    s_l4 <- l;
    max_len <- s_l1;
    l <- s_l2;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
    }
    l <- s_l3;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
    }
    l <- s_l4;
    if ((max_len \ult l)) {
      max_len <- l;
    } else {
    }
    s_max <- max_len;
    z16 <- (W16.of_int 0);
    l <- s_l1;
    while ((l \ult max_len)) {
      w1.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l2;
    while ((l \ult max_len)) {
      w2.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l3;
    while ((l \ult max_len)) {
      w3.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    l <- s_l4;
    while ((l \ult max_len)) {
      w4.[(W64.to_uint l)] <- z16;
      l <- (l + (W64.of_int 1));
    }
    z_global.[0] <- (W64.of_int 1);
    z_global.[1] <- (W64.of_int 0);
    z_global.[2] <- (W64.of_int 0);
    z_global.[3] <- (W64.of_int 0);
    res_0.[0] <- (W64.of_int 0);
    res_0.[1] <- (W64.of_int 0);
    res_0.[2] <- (W64.of_int 0);
    res_0.[3] <- (W64.of_int 0);
    res_0.[4] <- (W64.of_int 1);
    res_0.[5] <- (W64.of_int 0);
    res_0.[6] <- (W64.of_int 0);
    res_0.[7] <- (W64.of_int 0);
    res_0.[8] <- (W64.of_int 0);
    res_0.[9] <- (W64.of_int 0);
    res_0.[10] <- (W64.of_int 0);
    res_0.[11] <- (W64.of_int 0);
    inf <- (W64.of_int 1);
    s_inf <- inf;
    if (((W64.of_int 0) \ult max_len)) {
      l <- s_l3;
      l <- (l `|` s_l4);
      if ((l = (W64.of_int 0))) {
        bit <- max_len;
        bit <- (bit - (W64.of_int 1));
        s_bit <- bit;
        (res_0, s_inf, s_bit, bit, ag1, ag2, pt_buf) <@ iter2 (res_0, s_inf, s_bit, w1, w2, s_neg1, s_neg2, s_gtbl, z_global, ag1, ag2, pt_buf);
        while ((bit <> (W64.of_int 0))) {
          (res_0, s_inf, s_bit, bit, ag1, ag2, pt_buf) <@ iter2 (res_0, s_inf, s_bit, w1, w2, s_neg1, s_neg2, s_gtbl, z_global, ag1, ag2, pt_buf);
        }
      } else {
        pqtbl <- qtbl;
        pq0 <- sq_copy;
        (pqtbl, ok) <@ Secp256k1_point_pub.M.pub_build_q_globalz_8 (pqtbl, pq0);
        qtbl <- pqtbl;
        if ((ok <> (W64.of_int 0))) {
          j <- 0;
          while ((j < 4)) {
            z_global.[j] <- qtbl.[(64 + j)];
            j <- (j + 1);
          }
          l <- s_l4;
          if ((l <> (W64.of_int 0))) {
            sbeta.[0] <- (W64.of_int 13923278643952681454);
            sbeta.[1] <- (W64.of_int 11308619431505398165);
            sbeta.[2] <- (W64.of_int 7954561588662645993);
            sbeta.[3] <- (W64.of_int 8856726876819556112);
            idx <- (W64.of_int 0);
            s_bit <- idx;
            (phiq_x, idx, aphi) <@ phiq_step (phiq_x, qtbl, sbeta, s_bit, aphi);
            idx <- (idx + (W64.of_int 4));
            s_bit <- idx;
            while ((idx \ult (W64.of_int 32))) {
              (phiq_x, idx, aphi) <@ phiq_step (phiq_x, qtbl, sbeta, s_bit, aphi);
              idx <- (idx + (W64.of_int 4));
              s_bit <- idx;
            }
          } else {
          }
          bit <- s_max;
          bit <- (bit - (W64.of_int 1));
          s_bit <- bit;
          (res_0, s_inf, s_bit, bit, ag3, ag4, aq1, aq2, pt_buf) <@ iter4 (res_0, s_inf, s_bit, w1, w2, w3, w4, s_neg1, s_neg2, s_neg3, s_neg4, s_gtbl, qtbl, phiq_x, z_global, ag3, ag4, aq1, aq2, pt_buf);
          while ((bit <> (W64.of_int 0))) {
            (res_0, s_inf, s_bit, bit, ag3, ag4, aq1, aq2, pt_buf) <@ iter4 (res_0, s_inf, s_bit, w1, w2, w3, w4, s_neg1, s_neg2, s_neg3, s_neg4, s_gtbl, qtbl, phiq_x, z_global, ag3, ag4, aq1, aq2, pt_buf);
          }
          inf <- s_inf;
          if ((inf = (W64.of_int 0))) {
            j <- 0;
            while ((j < 4)) {
              azf.[j] <- res_0.[(8 + j)];
              j <- (j + 1);
            }
            azf <@ Secp256k1_point_pub.M.fp_mul_s (azf, z_global);
            j <- 0;
            while ((j < 4)) {
              res_0.[(8 + j)] <- azf.[j];
              j <- (j + 1);
            }
          } else {
          }
        } else {
        }
      }
    } else {
    }
    inf <- s_inf;
    return (res_0, inf);
  }
}.

section K1PubM3a1b.

lemma pub_verify_linear_comb_fn_equiv :
  equiv [ Secp256k1_point_pub.M.pub_verify_linear_comb_fn ~ RefLC.verify_lc :
    ={arg, Glob.mem} ==> ={res}
  ].
proof.
  proc.
  inline RefLC.iter2 RefLC.iter4
         RefLC.add_g1_plain RefLC.add_g2_plain RefLC.skip_dbl2
         RefLC.add_g1_zsc RefLC.add_g2_zsc RefLC.add_q3 RefLC.add_q4 RefLC.skip_dbl4
         RefLC.phiq_step.
  sim.
qed.

(* ============================================================================ *)
(* 1. Invariants and Small Algebraic Bridges                                    *)
(* ============================================================================ *)

op [opaque] lc_acc_inv (r : W64.t Array12.t) (inf : W64.t) (zg : K1.Fp.zmod) (P : K1.pt) : bool =
  (inf = W64.zero \/ inf = W64.one) /\
  (inf = W64.one => P = ECInf) /\
  (inf = W64.zero => arr12_z r <> K1.Fp.zero /\ k1_jac_zg (arr12_x r) (arr12_y r) (arr12_z r) zg = P).

op valid_wnaf_arr (w : W16.t Array132.t) (max_len bound : int) : bool =
  forall j, 0 <= j < max_len =>
    w.[j] = W16.zero \/ (W16.to_sint w.[j] %% 2 <> 0 /\ `|W16.to_sint w.[j]| < bound).

op gtbl_load_pt (m0 : global_mem_t) (gp : W64.t) : K1.Fp.zmod =
  arr4_fp (Array4.init (fun m => loadW64 m0 (W64.to_uint (gp + W64.of_int (8 * m))))).

lemma pt_buf_x_eq (buf : W64.t Array8.t) (m0 : global_mem_t) (gp : W64.t) :
  (forall m, 0 <= m < 4 => buf.[m] = loadW64 m0 (W64.to_uint (gp + W64.of_int (8 * m)))) =>
  arr8_x buf = gtbl_load_pt m0 gp.
proof.
  move=> h; rewrite /arr8_x /gtbl_load_pt; congr; apply Array4.ext_eq => m hm.
  by rewrite /arr8_lo !Array4.initiE //= (h m hm).
qed.

lemma w16_to_sint_zero_iff (w : W16.t) :
  (W16.to_sint w = 0) <=> (w = W16.zero).
proof.
  rewrite W16.to_sintE /W16.smod /=; split => [h | ->].
  - apply W16.to_uint_eq; rewrite W16.to_uint0; have := W16.to_uint_cmp w; smt().
  - by rewrite W16.to_uint0.
qed.

lemma signed_ec_neg_mul (sneg : W64.t) (w : W16.t) (B P : K1.pt) :
  K1.on_curve B =>
  (sneg = W64.zero \/ sneg = W64.one) =>
  W16.to_sint w <> 0 =>
  P = K1.ec_mul `|W16.to_sint w| B =>
  (if (if W4u16.sigextu64 w \slt W64.zero then sneg `^` W64.one else sneg) <> W64.zero
   then K1.ec_neg P else P) = K1.ec_mul (lc_signed sneg (W16.to_sint w)) B.
proof.
  move=> hB hsneg hnz hP.
  pose en := if W4u16.sigextu64 w \slt W64.zero then sneg `^` W64.one else sneg.
  have hlt_iff := sigextu64_slt0_iff w.
  rewrite hP /lc_signed.
  have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  case: (W4u16.sigextu64 w \slt W64.zero) => hlt; [have hw_lt : W16.to_sint w < 0 by smt() | have hw_ge : 0 <= W16.to_sint w by smt()].
  - have -> : `|W16.to_sint w| = - W16.to_sint w by clear -hw_lt; smt().
    case: hsneg => hs; subst sneg; rewrite /en hlt.
    + by rewrite W64.xor0w h10 /= K1.ec_mul_neg K1.ec_neg_invol.
    + by rewrite W64.xorwK /=; smt().
  - have -> : `|W16.to_sint w| = W16.to_sint w by clear -hw_ge; smt().
    case: hsneg => hs; subst sneg; rewrite /en hlt /=.
    + by smt().
    + by rewrite h10 /= K1.ec_mul_neg.
qed.

lemma pub_jac_add_mixed_clean (r0 : W64.t Array12.t) (inf_flags0 : W64.t)
                                (q0 : W64.t Array8.t) (zg0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.pub_jac_add_mixed :
    r = r0 /\ inf_flags = inf_flags0 /\ q = q0 /\ zg = zg0 /\
    arr4_fp zg0 <> K1.Fp.zero /\
    (! (inf_flags0 `&` W64.one <> W64.zero) => arr12_z r0 <> K1.Fp.zero) /\
    K1.on_curve (if (inf_flags0 `&` W64.one <> W64.zero) then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) /\
    K1.on_curve (if (inf_flags0 `&` W64.of_int 2 <> W64.zero) then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one (arr4_fp zg0))
    ==>
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.one =>
      K1.ec_add
        (if (inf_flags0 `&` W64.one <> W64.zero) then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0))
        (if (inf_flags0 `&` W64.of_int 2 <> W64.zero) then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one (arr4_fp zg0)) = ECInf) /\
    (res.`2 = W64.zero =>
       arr12_z res.`1 <> K1.Fp.zero /\
       k1_jac_zg (arr12_x res.`1) (arr12_y res.`1) (arr12_z res.`1) (arr4_fp zg0) =
       K1.ec_add
         (if (inf_flags0 `&` W64.one <> W64.zero) then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0))
         (if (inf_flags0 `&` W64.of_int 2 <> W64.zero) then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one (arr4_fp zg0)))
  ].
proof. by exact (pub_jac_add_mixed_fp_hoare r0 inf_flags0 q0 zg0). qed.

lemma w64_and_1_2_zero :
  W64.one `&` W64.of_int 2 = W64.zero.
proof.
  apply W64.wordP => i hi; rewrite W64.andwE W64.zerowE // !W64.get_to_uint hi /=.
  case: (i = 0) => [-> | hi0]; first by rewrite expr0.
  have hpow : 2 <= 2 ^ i by rewrite -{1}expr1 ler_weexpn2l //; clear -hi hi0; smt().
  by rewrite (divz_small 1 (2 ^ i) _); smt().
qed.

lemma inf_flag_plain_bits (inf0 : W64.t) :
  (inf0 = W64.zero \/ inf0 = W64.one) =>
  ((inf0 `&` W64.one <> W64.zero) <=> (inf0 = W64.one)) /\
  ((inf0 `&` W64.of_int 2 <> W64.zero) = false).
proof.
  have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  move=> [-> | ->]; split; by rewrite ?W64.and0w ?W64.andwK ?w64_and_1_2_zero; smt().
qed.

lemma inf_flag_zsc_bits (inf0 : W64.t) :
  (inf0 = W64.zero \/ inf0 = W64.one) =>
  (((inf0 `|` W64.of_int 2) `&` W64.one <> W64.zero) <=> (inf0 = W64.one)) /\
  (((inf0 `|` W64.of_int 2) `&` W64.of_int 2 <> W64.zero) = true).
proof.
  have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  have h20 : W64.of_int 2 <> W64.zero by rewrite W64.to_uint_eq W64.to_uint0 W64.of_uintK W64_mod /W /=; smt().
  have h21 : W64.of_int 2 `&` W64.one = W64.zero by rewrite W64.andwC w64_and_1_2_zero.
  have ha : (W64.one `|` W64.of_int 2) `&` W64.one = W64.one
    by apply W64.wordP => i hi; rewrite W64.andwE W64.orwE; smt().
  have hb : (W64.one `|` W64.of_int 2) `&` W64.of_int 2 = W64.of_int 2
    by apply W64.wordP => i hi; rewrite W64.andwE W64.orwE; smt().
  move=> [-> | ->]; split.
  - by rewrite W64.or0w h21 /=; smt().
  - by rewrite W64.or0w W64.andwK /=; smt().
  - by rewrite ha /=; smt().
  - by rewrite hb /=; smt().
qed.

(* ============================================================================ *)
(* 2. phiq_step                                                                 *)
(* ============================================================================ *)

lemma phiq_step_ll : islossless RefLC.phiq_step.
proof.
  proc; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_mul_s_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma phiq_step_hoare (phiq0 : W64.t Array32.t) (qtbl0 : W64.t Array68.t)
                      (sbeta0 : W64.t Array4.t) (k0 : int) (Q : K1.pt) (aphi0 : W64.t Array4.t) :
  hoare [ RefLC.phiq_step :
    phiq_x = phiq0 /\ qtbl = qtbl0 /\ sbeta = sbeta0 /\ aphi = aphi0 /\
    s_bit = W64.of_int (4 * k0) /\ 0 <= k0 < 8 /\
    K1.on_curve Q /\ arr4_fp sbeta0 = k1_beta /\ qtbl_zg qtbl0 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
    (forall j, 0 <= j < k0 =>
      k1_jac_to_pt (phiq_x_fp phiq0 j) (qtbl_y qtbl0 j) (qtbl_zg qtbl0) =
      K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q)
    ==>
    res.`2 = W64.of_int (4 * k0) /\
    (forall j, 0 <= j < k0 + 1 =>
      k1_jac_to_pt (phiq_x_fp res.`1 j) (qtbl_y qtbl0 j) (qtbl_zg qtbl0) =
      K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q)
  ].
proof.
  proc.
  seq 3 : (phiq_x = phiq0 /\ qtbl = qtbl0 /\ sbeta = sbeta0 /\
           s_bit = W64.of_int (4 * k0) /\ 0 <= k0 < 8 /\
           K1.on_curve Q /\ arr4_fp sbeta0 = k1_beta /\ qtbl_zg qtbl0 <> K1.Fp.zero /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           (forall j, 0 <= j < k0 =>
             k1_jac_to_pt (phiq_x_fp phiq0 j) (qtbl_y qtbl0 j) (qtbl_zg qtbl0) =
             K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q) /\
           arr4_fp aphi = qtbl_x qtbl0 k0).
    + rcondt 3; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 7; [by wp; skip |];
      rcondt 9; [by wp; skip |]; rcondf 11; [by wp; skip |]; wp; skip => /> hk01 hk02 hQ hb hzg hqt hphi.
    rewrite eq_sym /qtbl_x; apply (qtbl_s_set_eq qtbl0 k0 _); move=> m hm.
    by rewrite !Array4.get_setE // !W64.of_uintK W64_mod /W /=; clear -hk01 hk02 hm; smt().
  seq 1 : (phiq_x = phiq0 /\ qtbl = qtbl0 /\ sbeta = sbeta0 /\
           s_bit = W64.of_int (4 * k0) /\ 0 <= k0 < 8 /\
           K1.on_curve Q /\ arr4_fp sbeta0 = k1_beta /\ qtbl_zg qtbl0 <> K1.Fp.zero /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           (forall j, 0 <= j < k0 =>
             k1_jac_to_pt (phiq_x_fp phiq0 j) (qtbl_y qtbl0 j) (qtbl_zg qtbl0) =
             K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q) /\
           arr4_fp aphi = K1.Fp.( * ) (qtbl_x qtbl0 k0) k1_beta).
  - ecall (fp_mul_s_fp_hoare aphi sbeta); skip => /> &hr hk01 hk02 hQ hb hzg hqt hphi haphi r hr.
    by rewrite hr haphi hb.
  rcondt 3; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 7; [by wp; skip |];
    rcondt 9; [by wp; skip |]; rcondf 11; [by wp; skip |]; wp; skip => /> &hr hk01 hk02 hQ hb hzg hqt hphi haphi.
  have hof : forall x, 0 <= x < 32 => W64.to_uint (W64.of_int x) = x
    by move=> x hx; rewrite W64.of_uintK W64_mod /W /=; clear -hx; smt().
  have -> : W64.to_uint (W64.of_int (4 * k0)) = 4 * k0 by apply hof; clear -hk01 hk02; smt().
  have -> : W64.to_uint (W64.of_int (4 * k0 + 1)) = 4 * k0 + 1 by apply hof; clear -hk01 hk02; smt().
  have -> : W64.to_uint (W64.of_int (4 * k0 + 2)) = 4 * k0 + 2 by apply hof; clear -hk01 hk02; smt().
  have -> : W64.to_uint (W64.of_int (4 * k0 + 3)) = 4 * k0 + 3 by apply hof; clear -hk01 hk02; smt().
  move=> j hj1 hj2.
  pose phiq1 := phiq0.[4 * k0 <- aphi{hr}.[0]].[4 * k0 + 1 <- aphi{hr}.[1]].[4 * k0 + 2 <- aphi{hr}.[2]].[4 * k0 + 3 <- aphi{hr}.[3]].
  case: (j < k0) => [hlt | hge].
  - rewrite -(hphi j _); first by split => //.
    congr; apply phiq_x_slot_eq => m hm; rewrite /phiq1 (phiq_set4_eq phiq0 (4 * k0) aphi{hr} (4 * j + m));
      [by clear -hk01 hk02; smt() | by clear -hk01 hk02 hj1 hlt hm; smt() | by rewrite ifF; [clear -hk01 hk02 hj1 hlt hm; smt() |]].
  - have -> : j = k0 by clear -hj1 hj2 hge; smt().
    have hk0 : 0 <= k0 < 8 by split.
    have hslot : phiq_x_fp phiq1 k0 = arr4_fp aphi{hr}.
    + rewrite /phiq_x_fp /phiq1; congr; exact (phiq_s_set_eq phiq0 k0 aphi{hr} hk0).
    rewrite hslot haphi.
    exact (phiq_mul_pt Q (qtbl_x qtbl0 k0) (qtbl_y qtbl0 k0) (qtbl_zg qtbl0) (2 * k0 + 1) hQ hzg (hqt k0 hk0)).
qed.

lemma w64_add32_8 (p : W64.t) (m : int) :
  0 <= m < 4 =>
  (p + W64.of_int 32) + W64.of_int (8 * m) = p + W64.of_int (32 + 8 * m).
proof.
  move=> hm; apply W64.to_uint_eq; rewrite !W64.to_uintD !W64.of_uintK !W64_mod /W /=.
  rewrite modzDml; smt(W64.to_uint_cmp).
qed.

lemma k1_jac_zg_aff (x y : K1.Fp.zmod) :
  k1_jac_zg x y K1.Fp.one K1.Fp.one = ECAff x y.
proof.
  have h1 : K1.Fp.one <> K1.Fp.zero by exact oner_neq0.
  have h1inv : K1.Fp.inv K1.Fp.one = K1.Fp.one
    by apply (mulfI K1.Fp.one h1); rewrite (mulfV K1.Fp.one h1) mulr1.
  rewrite /k1_jac_zg /k1_jac_to_pt !mulr1 ifF; first exact h1.
  by rewrite h1inv !mulr1.
qed.

(* ============================================================================ *)
(* 3. add_g1_plain and add_g2_plain                                             *)
(* ============================================================================ *)

lemma add_g1_plain_ll : islossless RefLC.add_g1_plain.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_canon_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_g1_plain_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                         (w1_0 : W16.t Array132.t) (s1 gtbl0 : W64.t) (zg0 : W64.t Array4.t)
                         (ag1_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                         (b0 max_len : int) (P0 : K1.pt) :
  hoare [ RefLC.add_g1_plain :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
    ag1 = ag1_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w1_0 max_len 4096 /\
    (s1 = W64.zero \/ s1 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 = K1.Fp.one /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add P0 (K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1))
  ].
proof.
  proc.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
           ag1 = ag1_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           d = W4u16.sigextu64 w1_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hzero.
    have h0 : W16.to_sint w1_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w1_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose eff_w := if W4u16.sigextu64 w1_0.[b0] \slt W64.zero then s1 `^` W64.one else s1.
  pose gp_w := gtbl0 + (((W64.of_int (2 * ((`|W16.to_sint w1_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6).
  seq 12 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
            w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
            0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
            valid_wnaf_arr w1_0 max_len 4096 /\
            (s1 = W64.zero \/ s1 = W64.one) /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            arr4_fp zg0 = K1.Fp.one /\
            K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
            W16.to_sint w1_0.[b0] <> 0 /\
            eff_neg = eff_w /\
            0 <= (`|W16.to_sint w1_0.[b0]| - 1) %/ 2 < 2048 /\
            (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))) /\
            ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag1) = K1.ec_mul `|W16.to_sint w1_0.[b0]| G_K1 /\
            0 <= val4_arr ag1 < P_K1_val).
  - seq 8 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w1_0 max_len 4096 /\
             (s1 = W64.zero \/ s1 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 = K1.Fp.one /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
             W16.to_sint w1_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w1_0.[b0]| - 1) %/ 2 < 2048 /\
             gp = gp_w).
    + wp; skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz.
      have hw_nz : W16.to_sint w1_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w1_0.[b0]).
      have hw_w16nz : w1_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
      have [hodd hlt4096] : W16.to_sint w1_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w1_0.[b0]| < 4096
        by case: (hwn b0 _); [split => // | done | done].
      have hbd : -4095 <= W16.to_sint w1_0.[b0] <= 4095 by clear -hlt4096; smt().
      have [ht0 [ht_bd [h2t [_ hidx_eq]]]] := sigextu64_abs_idx w1_0.[b0] hbd hw_nz hodd.
      have hidx2 : ((if W4u16.sigextu64 w1_0.[b0] \slt W64.zero then - W4u16.sigextu64 w1_0.[b0] else W4u16.sigextu64 w1_0.[b0]) - W64.one) `>>` W8.of_int 1 =
                   (W64.of_int (2 * ((`|W16.to_sint w1_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1
        by rewrite hidx_eq ht0.
      rewrite /eff_w /gp_w.
      case: (W4u16.sigextu64 w1_0.[b0] \slt W64.zero) hidx2 => /= hidx2;
        by split; [exact hw_nz | split; [clear -ht0 ht_bd; smt() | congr; congr; exact hidx2]].
    seq 2 : (#pre /\ forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))).
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> *.
      by rewrite !Array8.get_setE //=; smt(W64.addr0_s).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
    pose t := (`|W16.to_sint w1_0.[b0]| - 1) %/ 2.
    pose ag1_n := ag1{hr}.[0 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 32))]
                         .[1 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 40))]
                         .[2 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 48))]
                         .[3 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 56))].
    have ht_bd : 0 <= t < 2048 by rewrite /t; split.
    have [hax_bd [hay_bd hpt]] := load4_gtbl_base m0 gtbl0 t (arr8_lo pt_buf{hr}) ag1_n hptr htbl ht_bd _ _.
    - by move=> m hm; rewrite /arr8_lo Array4.initiE //=; exact (hpt0 m hm).
    - move=> m hm; rewrite /ag1_n /t -/gp_w (w64_add32_8 gp_w m hm) !Array4.get_setE //=.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    have hw_w16nz : w1_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w1_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w1_0.[b0]| < 4096
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w1_0.[b0]| by rewrite /t; clear -hodd; smt().
    have hpx_eq : arr4_fp (arr8_lo pt_buf{hr}) = gtbl_load_pt m0 gp_w
      by rewrite -/(arr8_x pt_buf{hr}) (pt_buf_x_eq pt_buf{hr} m0 gp_w hpt0).
    by rewrite -hpx_eq -h2t1; split; [exact hpt | case: hay_bd => h1 h2; split => //].
  seq 1 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))) /\
           ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag1) = K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1).
  - ecall (fp_cneg_canon_fp_hoare ag1 eff_neg); skip => /> &hr hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0 hpt_eq hag_bd1 hag_bd2.
    split; first by clear -hag_bd1 hag_bd2; smt().
    move=> _ r hres.
    have hstep : (if eff_w <> W64.zero then K1.ec_neg (ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag1{hr})) else ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag1{hr})) =
                 K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1
      by rewrite /eff_w; exact (signed_ec_neg_mul s1 w1_0.[b0] G_K1 (ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag1{hr})) G_K1_on_curve hs1 hnz hpt_eq).
    by rewrite hres; case: (eff_w <> W64.zero) hstep => //=; rewrite /K1.ec_neg.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           ECAff (arr8_x pt_buf) (arr8_y pt_buf) = K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg hP hacc hx heca.
    pose buf := pt_buf{hr}.[4 <- ag1{hr}.[0]].[5 <- ag1{hr}.[1]].[6 <- ag1{hr}.[2]].[7 <- ag1{hr}.[3]].
    have -> : arr8_x buf = gtbl_load_pt m0 gp_w.
    + by apply (pt_buf_x_eq buf m0 _) => m hm; rewrite /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp ag1{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    exact heca.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_plain_bits inf0 hinf_c.
  have hQ_eq : (if (inf0 `&` W64.of_int 2 <> W64.zero) then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1
    by rewrite hbit2 /= hzg k1_jac_zg_aff hT.
  have hP_eq : (if (inf0 `&` W64.one <> W64.zero) then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1 hzg; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq hzg; split; first exact oner_neq0.
    split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  rewrite hP_eq hQ_eq hzg => _ _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

lemma add_g2_plain_ll : islossless RefLC.add_g2_plain.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_canon_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_g2_plain_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                         (w2_0 : W16.t Array132.t) (s2 gtbl0 : W64.t) (zg0 : W64.t Array4.t)
                         (ag2_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                         (b0 max_len : int) (P0 : K1.pt) :
  hoare [ RefLC.add_g2_plain :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
    ag2 = ag2_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w2_0 max_len 4096 /\
    (s2 = W64.zero \/ s2 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 = K1.Fp.one /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add P0 (K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1))
  ].
proof.
  proc.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
           ag2 = ag2_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           d = W4u16.sigextu64 w2_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hzero.
    have h0 : W16.to_sint w2_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w2_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose gpx_w := ((((W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 5) + W64.of_int 131072 + gtbl0).
  pose eff_w := if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then s2 `^` W64.one else s2.
  pose gpy_w := gtbl0 + (((W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6).
  seq 16 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
            w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
            0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
            valid_wnaf_arr w2_0 max_len 4096 /\
            (s2 = W64.zero \/ s2 = W64.one) /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            arr4_fp zg0 = K1.Fp.one /\
            K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
            W16.to_sint w2_0.[b0] <> 0 /\
            eff_neg = eff_w /\
            (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
            ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag2) = K1.ec_mul (`|W16.to_sint w2_0.[b0]| * K1_LAM_val) G_K1 /\
            0 <= val4_arr ag2 < P_K1_val).
  - seq 9 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w2_0 max_len 4096 /\
             (s2 = W64.zero \/ s2 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 = K1.Fp.one /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
             W16.to_sint w2_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w2_0.[b0]| - 1) %/ 2 < 2048 /\
             idx = W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) /\
             gp = gpx_w).
    + wp; skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz.
      have hw_nz : W16.to_sint w2_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w2_0.[b0]).
      have hw_w16nz : w2_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
      have [hodd hlt4096] : W16.to_sint w2_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w2_0.[b0]| < 4096
        by case: (hwn b0 _); [split => // | done | done].
      have hbd : -4095 <= W16.to_sint w2_0.[b0] <= 4095 by clear -hlt4096; smt().
      have [ht0 [ht_bd [_ [_ hidx_eq]]]] := sigextu64_abs_idx w2_0.[b0] hbd hw_nz hodd.
      have hidx_w : ((if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then - W4u16.sigextu64 w2_0.[b0] else W4u16.sigextu64 w2_0.[b0]) - W64.one) `>>` W8.of_int 1 =
                    W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2)
        by apply W64.to_uint_eq; rewrite ht0 W64.of_uintK W64_mod /W /=; clear -ht0 ht_bd; smt().
      have hidx2 : W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) =
                   (W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1
        by rewrite -hidx_w hidx_eq ht0.
      rewrite /eff_w.
      case: (W4u16.sigextu64 w2_0.[b0] \slt W64.zero) hidx_w => /= hidx_w;
        by split; [exact hw_nz | split; [clear -ht0 ht_bd; smt() | split; [exact hidx_w | rewrite /gpx_w hidx_w hidx2]]].
    seq 2 : (#pre /\ forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))).
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> *.
      by rewrite !Array8.get_setE //=; smt(W64.addr0_s).
    seq 3 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w2_0 max_len 4096 /\
             (s2 = W64.zero \/ s2 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 = K1.Fp.one /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
             W16.to_sint w2_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w2_0.[b0]| - 1) %/ 2 < 2048 /\
             idx = W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) /\
             (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
             gp = gpy_w).
    + wp; skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
      have hsh : W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) =
                 (W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1.
      * apply W64.to_uint_eq; rewrite W64.shr_div_le // expr1 W64.to_uintB;
          [rewrite W64.uleE !W64.of_uintK W64_mod /W /=; clear -ht1 ht2; smt() |
           rewrite !W64.of_uintK W64_mod /W /=; clear -ht1 ht2; smt()].
      by rewrite /gpy_w W64.WRingA.addrC hsh.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
    pose t := (`|W16.to_sint w2_0.[b0]| - 1) %/ 2.
    pose ag2_n := ag2{hr}.[0 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 32))]
                         .[1 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 40))]
                         .[2 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 48))]
                         .[3 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 56))].
    have ht_bd : 0 <= t < 2048 by rewrite /t; split.
    have [hax_bd [hay_bd hpt]] := load4_gtbl_phix m0 gtbl0 t (arr8_lo pt_buf{hr}) ag2_n hptr htbl ht_bd _ _.
    - by move=> m hm; rewrite /arr8_lo Array4.initiE //= /t -/gpx_w; exact (hpt0 m hm).
    - move=> m hm; rewrite /ag2_n /t -/gpy_w (w64_add32_8 gpy_w m hm) !Array4.get_setE //=.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    have hw_w16nz : w2_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w2_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w2_0.[b0]| < 4096
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w2_0.[b0]| by rewrite /t; clear -hodd; smt().
    have hpx_eq : arr4_fp (arr8_lo pt_buf{hr}) = gtbl_load_pt m0 gpx_w
      by rewrite -/(arr8_x pt_buf{hr}) (pt_buf_x_eq pt_buf{hr} m0 gpx_w hpt0).
    by rewrite -hpx_eq -h2t1; split; [exact hpt | case: hay_bd => h1 h2; split => //].
  seq 1 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
           ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag2) = K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1).
  - ecall (fp_cneg_canon_fp_hoare ag2 eff_neg); skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz hpt0 hpt_eq hag_bd1 hag_bd2.
    split; first by clear -hag_bd1 hag_bd2; smt().
    move=> _ r hres.
    have hphiG : K1.on_curve (K1.ec_mul K1_LAM_val G_K1) by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
    have hpt_phi : ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag2{hr}) = K1.ec_mul `|W16.to_sint w2_0.[b0]| (K1.ec_mul K1_LAM_val G_K1)
      by rewrite hpt_eq (K1.ec_mul_mul `|W16.to_sint w2_0.[b0]| K1_LAM_val G_K1 G_K1_on_curve).
    have hstep := signed_ec_neg_mul s2 w2_0.[b0] (K1.ec_mul K1_LAM_val G_K1) (ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag2{hr})) hphiG hs2 hnz hpt_phi.
    by rewrite hres /eff_w (K1.ec_mul_mul (lc_signed s2 (W16.to_sint w2_0.[b0])) K1_LAM_val G_K1 G_K1_on_curve) -hstep; case: ((if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then s2 `^` W64.one else s2) <> W64.zero) => //=.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 = K1.Fp.one /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 K1.Fp.one P0 /\
           ECAff (arr8_x pt_buf) (arr8_y pt_buf) = K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg hP hacc hx heca.
    pose buf := pt_buf{hr}.[4 <- ag2{hr}.[0]].[5 <- ag2{hr}.[1]].[6 <- ag2{hr}.[2]].[7 <- ag2{hr}.[3]].
    have -> : arr8_x buf = gtbl_load_pt m0 gpx_w.
    + by apply (pt_buf_x_eq buf m0 _) => m hm; rewrite /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp ag2{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    exact heca.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_plain_bits inf0 hinf_c.
  have hQ_eq : (if (inf0 `&` W64.of_int 2 <> W64.zero) then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1
    by rewrite hbit2 /= hzg k1_jac_zg_aff hT.
  have hP_eq : (if (inf0 `&` W64.one <> W64.zero) then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1 hzg; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq hzg; split; first exact oner_neq0.
    split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  rewrite hP_eq hQ_eq hzg => _ _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

(* ============================================================================ *)
(* 4. skip_dbl2 and iter2                                                       *)
(* ============================================================================ *)

lemma skip_dbl2_ll : islossless RefLC.skip_dbl2.
proof.
  proc; seq 1 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by wp; skip.
  seq 8 : true 1%r 1%r 0%r _ (true) => //.
  - while (0 <= W64.to_uint bit /\ W64.to_uint l <= W64.to_uint bit /\ (W64.zero \ult l => l = bit))
          (W64.to_uint l).
    + move=> z; wp; skip => /> &hr _ hle hl_eq hlt.
      have hl_b : l{hr} = bit{hr} by exact (hl_eq hlt).
      have hb_pos : 0 < W64.to_uint bit{hr} by move: hlt; rewrite hl_b W64.ultE W64.to_uint0.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hb_pos; smt().
      split => hc; [by rewrite hl_b hb_sub; clear -hb_pos; smt() |
                    by rewrite hl_b ?W64.ultE ?W64.to_uint0 hb_sub /=; clear -hb_pos; smt()].
    + wp; skip => /> &hr hbit.
      have hb_pos : 0 < W64.to_uint bit{hr} by rewrite W64.ultE W64.to_uint0 in hbit.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hb_pos; smt().
      split => hc;
        [split; first by rewrite ?W64.ultE ?W64.to_uint0 ?hb_sub /=; clear -hb_pos; smt(W64.to_uint_cmp) |
         split; first by rewrite ?W64.ultE ?W64.to_uint0 /=; clear -hb_pos; smt(W64.to_uint_cmp)];
        by move=> *; smt(W64.ultE W64.to_uint0 W64.to_uint_cmp).
  wp; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  by if; [call pub_jac_dbl_n_ll; skip | skip].
qed.

lemma skip_dbl2_hoare (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                      (w1_0 w2_0 : W16.t Array132.t)
                      (s1 s2 : W64.t) (b0 max_len : int) :
  hoare [ RefLC.skip_dbl2 :
    res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\ w1 = w1_0 /\ w2 = w2_0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    lc_acc_inv r0 inf0 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len b0)
    ==>
    (res.`3 = W64.zero \/ res.`3 = W64.one) /\
    (if res.`3 = W64.zero then
       b0 = 0 /\ res.`2 = W64.zero /\
       lc_acc_inv res.`1 inf0 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len 0)
     else
       0 <= W64.to_uint res.`2 < b0 /\
       lc_acc_inv res.`1 inf0 K1.Fp.one
         (K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (W64.to_uint res.`2 + 1))))
  ].
proof.
  proc; seq 1 : (#pre /\ bit = s_bit); first by wp; skip.
  if; last first.
  - wp; skip => /> hb01 hb02 hmax hacc hnlt.
    have hb0_0 : b0 = 0 by rewrite W64.ultE W64.to_uint0 W64.of_uintK W64_mod /W /= in hnlt; clear -hb01 hb02 hmax hnlt; smt().
    by subst b0; smt(W64.of_uintK W64.to_uint_eq W64.to_uint0).
  seq 8 : (res_0 = r0 /\ s_inf = inf0 /\ w1 = w1_0 /\ w2 = w2_0 /\
           0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
           lc_acc_inv r0 inf0 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len b0) /\
           0 <= W64.to_uint bit < b0 /\
           W64.to_uint dbls = b0 - W64.to_uint bit /\
           forall j, W64.to_uint bit < j < b0 => w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero).
  - while (res_0 = r0 /\ s_inf = inf0 /\ w1 = w1_0 /\ w2 = w2_0 /\
           0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
           lc_acc_inv r0 inf0 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len b0) /\
           0 <= W64.to_uint bit < b0 /\
           W64.to_uint dbls = b0 - W64.to_uint bit /\
           (forall j, W64.to_uint bit < j < b0 => w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero) /\
           l = (if (w1_0.[W64.to_uint bit] = W16.zero /\ w2_0.[W64.to_uint bit] = W16.zero) then bit else W64.zero) /\
           (W64.zero \ult l => 0 < W64.to_uint bit)).
    + wp; skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz hl_pos hlt_l.
      have hbit_pos : 0 < W64.to_uint bit{hr} by exact (hl_pos hlt_l).
      have hcur_z : w1_0.[W64.to_uint bit{hr}] = W16.zero /\ w2_0.[W64.to_uint bit{hr}] = W16.zero.
      * case: (w1_0.[W64.to_uint bit{hr}] = W16.zero /\ w2_0.[W64.to_uint bit{hr}] = W16.zero) => // hneg.
        by move: hlt_l; rewrite hneg /=.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hbit_pos; smt().
      have hd_add : W64.to_uint (dbls{hr} + W64.one) = W64.to_uint dbls{hr} + 1
        by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hb02 hmax hbit_pos hbit2 hdbls; smt().
      have hor_iff : ((sigextu64 w1_0.[W64.to_uint (bit{hr} - W64.one)] `|` sigextu64 w2_0.[W64.to_uint (bit{hr} - W64.one)]) = W64.zero) <=>
                     (w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero)
        by rewrite orw2_zero_iff !sigextu64_zero_iff !w16_to_sint_zero_iff.
      have hg1 : 0 <= W64.to_uint (bit{hr} - W64.one) < b0 by clear -hbit_pos hbit2 hb_sub; smt().
      have hg2 : W64.to_uint (dbls{hr} + W64.one) = b0 - W64.to_uint (bit{hr} - W64.one) by clear -hb_sub hd_add hbit_pos hdbls; smt().
      have hg3 : forall j, W64.to_uint (bit{hr} - W64.one) < j < b0 => w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero.
      * move=> j [hj1 hj2]; case: (j = W64.to_uint bit{hr}) => [-> | hne]; first exact hcur_z.
        by apply hz; clear -hb_sub hj1 hj2 hne; smt().
      split => hc; [have hc' : w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero by rewrite -hor_iff hc
                  | have hc' : !(w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero) by rewrite -hor_iff hc];
        by rewrite hc' /= ?W64.ultE ?W64.to_uint0 /=; clear -hb_pos hb02 hmax hacc hg1 hg2 hg3; smt().
    + wp; skip => /> hb01 hb02 hmax hacc hlt0.
      have hb_pos : 0 < b0 by rewrite W64.ultE W64.to_uint0 W64.of_uintK W64_mod /W /= in hlt0; clear -hb01 hb02 hmax hlt0; smt().
      have hb1 : W64.to_uint (W64.of_int (b0 - 1)) = b0 - 1
        by rewrite W64.of_uintK W64_mod /W /=; clear -hb_pos hb02 hmax; smt().
      have hor_iff : ((sigextu64 w1_0.[b0 - 1] `|` sigextu64 w2_0.[b0 - 1]) = W64.zero) <=>
                     (w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero)
        by rewrite orw2_zero_iff !sigextu64_zero_iff !w16_to_sint_zero_iff.
      rewrite hb1; split => hc;
        [have hc' : w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero by rewrite -hor_iff hc
        | have hc' : !(w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero) by rewrite -hor_iff hc];
        by rewrite hc' /= ?W64.ultE ?W64.to_uint0 ?hb1 /=; clear -hb01 hb02 hmax hacc hb_pos; smt().
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ inf = inf0 /\ w1 = w1_0 /\ w2 = w2_0 /\
           0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
           lc_acc_inv r0 inf0 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len b0) /\
           0 <= W64.to_uint s_bit < b0 /\
           W64.to_uint dbls = b0 - W64.to_uint s_bit /\
           forall j, W64.to_uint s_bit < j < b0 => w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero);
    first by wp; skip.
  wp; if.
  - ecall (pub_jac_dbl_n_fp_hoare res_0 dbls K1.Fp.one oner_neq0); skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz.
    have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    rewrite /lc_acc_inv in hacc; have [_ [_ hacc0]] := hacc.
    have [hz_ne heq_acc] := hacc0 _; first done.
    have hskip : K1.ec_mul (exp 2 (b0 - W64.to_uint s_bit{hr})) (lc_pt2 s1 s2 w1_0 w2_0 max_len b0) =
                 K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (W64.to_uint s_bit{hr} + 1))
      by apply lc_pt2_zero_skip; [clear -hbit1 hbit2 hb02; smt() | exact hz].
    split; first by rewrite hdbls heq_acc; split; [clear -hbit2 hdbls; smt() | split; [exact hz_ne | exact lc_pt2_on_curve]].
    move=> _ _ _ r1 hz1 hpt1; rewrite h10 /= /lc_acc_inv.
    split; first by left.
    split; first by smt().
    by move=> _; split; [exact hz1 | rewrite hpt1 hdbls heq_acc hskip].
  - skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz hinf_ne.
    have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 _]] := hacc.
    have hinf_eq : inf0 = W64.one by clear -hinf_c hinf_ne; smt().
    have hinf_pt : lc_pt2 s1 s2 w1_0 w2_0 max_len b0 = ECInf by exact (hinf1 hinf_eq).
    have hskip : K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (W64.to_uint s_bit{hr} + 1)) = ECInf.
    + rewrite -(lc_pt2_zero_skip s1 s2 w1_0 w2_0 max_len (W64.to_uint s_bit{hr}) b0 _ hz);
        first by clear -hbit1 hbit2 hb02; smt().
      by rewrite hinf_pt K1.ec_mul_inf.
    rewrite h10 /= /lc_acc_inv hinf_eq.
    split; first by right.
    split; first by rewrite hskip.
    by move=> h0; rewrite h10 in h0.
qed.

lemma iter2_ll : islossless RefLC.iter2.
proof.
  by proc; call skip_dbl2_ll; call add_g2_plain_ll; call add_g1_plain_ll.
qed.

lemma iter2_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                  (w1_0 w2_0 : W16.t Array132.t) (s1 s2 gtbl0 : W64.t)
                  (zg0 : W64.t Array4.t) (ag1_0 ag2_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                  (b0 max_len : int) :
  hoare [ RefLC.iter2 :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w1 = w1_0 /\ w2 = w2_0 /\ s_neg1 = s1 /\ s_neg2 = s2 /\
    s_gtbl = gtbl0 /\ z_global = zg0 /\
    ag1 = ag1_0 /\ ag2 = ag2_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w1_0 max_len 4096 /\
    valid_wnaf_arr w2_0 max_len 4096 /\
    (s1 = W64.zero \/ s1 = W64.one) /\
    (s2 = W64.zero \/ s2 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 = K1.Fp.one /\
    lc_acc_inv r0 inf0 K1.Fp.one (K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (b0 + 1)))
    ==>
    Glob.mem = m0 /\
    (res.`4 = W64.zero \/ res.`4 = W64.one) /\
    (if res.`4 = W64.zero then
       b0 = 0 /\ res.`3 = W64.zero /\
       lc_acc_inv res.`1 res.`2 K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len 0)
     else
       0 <= W64.to_uint res.`3 < b0 /\
       lc_acc_inv res.`1 res.`2 K1.Fp.one
         (K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (W64.to_uint res.`3 + 1))))
  ].
proof.
  proc.
  pose acc0 := K1.ec_mul 2 (lc_pt2 s1 s2 w1_0 w2_0 max_len (b0 + 1)).
  pose t1 := K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1.
  pose t2 := K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1.
  have hacc0_on : K1.on_curve acc0 by exact (K1.ec_mul_on_curve _ _ (lc_pt2_on_curve s1 s2 w1_0 w2_0 max_len (b0 + 1))).
  have ht1_on : K1.on_curve t1 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have hpt1_on : K1.on_curve (K1.ec_add acc0 t1) by exact (K1.ec_add_on_curve _ _ hacc0_on ht1_on).
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ s_neg1 = s1 /\ s_neg2 = s2 /\
           s_gtbl = gtbl0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = K1.Fp.one /\
           lc_acc_inv res_0 s_inf K1.Fp.one (K1.ec_add acc0 t1)).
  - by ecall (add_g1_plain_hoare m0 res_0 s_inf s_bit w1 s_neg1 s_gtbl z_global ag1 pt_buf b0 max_len acc0); skip => />; try rewrite /acc0 /t1; smt().
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ s_neg1 = s1 /\ s_neg2 = s2 /\
           s_gtbl = gtbl0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = K1.Fp.one /\
           lc_acc_inv res_0 s_inf K1.Fp.one (lc_pt2 s1 s2 w1_0 w2_0 max_len b0)).
  - ecall (add_g2_plain_hoare m0 res_0 s_inf s_bit w2 s_neg2 s_gtbl z_global ag2 pt_buf b0 max_len (K1.ec_add acc0 t1)).
    skip => /> &hr hb01 hb02 hmax hwn1 hwn2 hs1 hs2 hptr htbl hzg hacc.
    have hb0 : 0 <= b0 < max_len by split.
    have hcomb : lc_pt2 s1 s2 w1_0 w2_0 max_len b0 = K1.ec_add (K1.ec_add acc0 t1) t2
      by rewrite /acc0 /t1 /t2; apply eq_sym; exact (lc_pt2_step_combine s1 s2 w1_0 w2_0 max_len b0 hb0).
    by rewrite hcomb /t2; smt().
  wp; ecall (skip_dbl2_hoare res_0 s_inf s_bit w1 w2 s1 s2 b0 max_len).
  by skip => /> &hr *.
qed.

end section K1PubM3a1b.

section K1PubM3a1c.

(* ============================================================================ *)
(* 1. Helpers                                                                   *)
(* ============================================================================ *)

lemma k1_jac_to_pt_neg_y (x y z : K1.Fp.zmod) :
  k1_jac_to_pt x (- y) z = K1.ec_neg (k1_jac_to_pt x y z).
proof.
  by rewrite /k1_jac_to_pt; case: (z = K1.Fp.zero) => hz //; rewrite mulNr.
qed.

(* ============================================================================ *)
(* 2. add_g1_zsc and add_g2_zsc                                                 *)
(* ============================================================================ *)

lemma add_g1_zsc_ll : islossless RefLC.add_g1_zsc.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_canon_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_g1_zsc_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                       (w1_0 : W16.t Array132.t) (s1 gtbl0 : W64.t) (zg0 : W64.t Array4.t)
                       (ag3_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                       (b0 max_len : int) (P0 : K1.pt) :
  hoare [ RefLC.add_g1_zsc :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
    ag3 = ag3_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w1_0 max_len 4096 /\
    (s1 = W64.zero \/ s1 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 <> K1.Fp.zero /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 (arr4_fp zg0)
      (K1.ec_add P0 (K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1))
  ].
proof.
  proc.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
           ag3 = ag3_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           d = W4u16.sigextu64 w1_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hzero.
    have h0 : W16.to_sint w1_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w1_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose gp_w := gtbl0 + (((W64.of_int (2 * ((`|W16.to_sint w1_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6).
  pose eff_w := if W4u16.sigextu64 w1_0.[b0] \slt W64.zero then s1 `^` W64.one else s1.
  seq 12 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
            w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
            0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
            valid_wnaf_arr w1_0 max_len 4096 /\
            (s1 = W64.zero \/ s1 = W64.one) /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            arr4_fp zg0 <> K1.Fp.zero /\
            K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
            W16.to_sint w1_0.[b0] <> 0 /\
            eff_neg = eff_w /\
            0 <= (`|W16.to_sint w1_0.[b0]| - 1) %/ 2 < 2048 /\
            (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))) /\
            ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag3) = K1.ec_mul `|W16.to_sint w1_0.[b0]| G_K1 /\
            0 <= val4_arr ag3 < P_K1_val).
  - seq 8 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w1 = w1_0 /\ s_neg1 = s1 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w1_0 max_len 4096 /\
             (s1 = W64.zero \/ s1 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 <> K1.Fp.zero /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
             W16.to_sint w1_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w1_0.[b0]| - 1) %/ 2 < 2048 /\
             gp = gp_w).
    + wp; skip => /> hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz.
      have hw_nz : W16.to_sint w1_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w1_0.[b0]).
      have hw_w16nz : w1_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
      have [hodd hlt4096] : W16.to_sint w1_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w1_0.[b0]| < 4096
        by case: (hwn b0 _); [split => // | done | done].
      have hbd : -4095 <= W16.to_sint w1_0.[b0] <= 4095 by clear -hlt4096; smt().
      have [ht0 [ht_bd [h2t [_ hidx_eq]]]] := sigextu64_abs_idx w1_0.[b0] hbd hw_nz hodd.
      have hidx2 : ((if W4u16.sigextu64 w1_0.[b0] \slt W64.zero then - W4u16.sigextu64 w1_0.[b0] else W4u16.sigextu64 w1_0.[b0]) - W64.one) `>>` W8.of_int 1 =
                   (W64.of_int (2 * ((`|W16.to_sint w1_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1
        by rewrite hidx_eq ht0.
      rewrite /eff_w /gp_w.
      case: (W4u16.sigextu64 w1_0.[b0] \slt W64.zero) hidx2 => /= hidx2;
        by split; [exact hw_nz | split; [clear -ht0 ht_bd; smt() | congr; congr; exact hidx2]].
    seq 2 : (#pre /\ forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))).
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> *.
      by rewrite !Array8.get_setE //=; smt(W64.addr0_s).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
    pose t := (`|W16.to_sint w1_0.[b0]| - 1) %/ 2.
    pose ag3_n := ag3{hr}.[0 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 32))]
                         .[1 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 40))]
                         .[2 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 48))]
                         .[3 <- loadW64 m0 (W64.to_uint (gp_w + W64.of_int 56))].
    have ht_bd : 0 <= t < 2048 by rewrite /t; split.
    have [hax_bd [hay_bd hpt]] := load4_gtbl_base m0 gtbl0 t (arr8_lo pt_buf{hr}) ag3_n hptr htbl ht_bd _ _.
    - by move=> m hm; rewrite /arr8_lo Array4.initiE //=; exact (hpt0 m hm).
    - move=> m hm; rewrite /ag3_n /t -/gp_w (w64_add32_8 gp_w m hm) !Array4.get_setE //=.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    have hw_w16nz : w1_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w1_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w1_0.[b0]| < 4096
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w1_0.[b0]| by rewrite /t; clear -hodd; smt().
    have hpx_eq : arr4_fp (arr8_lo pt_buf{hr}) = gtbl_load_pt m0 gp_w
      by rewrite -/(arr8_x pt_buf{hr}) (pt_buf_x_eq pt_buf{hr} m0 gp_w hpt0).
    by rewrite -hpx_eq -h2t1; split; [exact hpt | case: hay_bd => h1 h2; split => //].
  seq 1 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gp_w + W64.of_int (8 * m)))) /\
           ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag3) = K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1).
  - ecall (fp_cneg_canon_fp_hoare ag3 eff_neg); skip => /> &hr hb01 hb02 hmax hwn hs1 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0 hpt_eq hag_bd1 hag_bd2.
    split; first by clear -hag_bd1 hag_bd2; smt().
    move=> _ r hres.
    have hstep : (if eff_w <> W64.zero then K1.ec_neg (ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag3{hr})) else ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag3{hr})) =
                 K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1
      by rewrite /eff_w; exact (signed_ec_neg_mul s1 w1_0.[b0] G_K1 (ECAff (gtbl_load_pt m0 gp_w) (arr4_fp ag3{hr})) G_K1_on_curve hs1 hnz hpt_eq).
    by rewrite hres; case: (eff_w <> W64.zero) hstep => //=; rewrite /K1.ec_neg.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           ECAff (arr8_x pt_buf) (arr8_y pt_buf) = K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg hP hacc hx heca.
    pose buf := pt_buf{hr}.[4 <- ag3{hr}.[0]].[5 <- ag3{hr}.[1]].[6 <- ag3{hr}.[2]].[7 <- ag3{hr}.[3]].
    have -> : arr8_x buf = gtbl_load_pt m0 gp_w.
    + by apply (pt_buf_x_eq buf m0 _) => m hm; rewrite /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp ag3{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    exact heca.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_zsc_bits inf0 hinf_c.
  have hQ_eq : (if ((inf0 `|` W64.of_int 2) `&` W64.of_int 2 <> W64.zero)
                then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr})
                else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1
    by rewrite hbit2 /= hT.
  have hP_eq : (if ((inf0 `|` W64.of_int 2) `&` W64.one <> W64.zero)
                then ECInf
                else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq; split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  rewrite hP_eq hQ_eq => _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

lemma add_g2_zsc_ll : islossless RefLC.add_g2_zsc.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_canon_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_g2_zsc_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                       (w2_0 : W16.t Array132.t) (s2 gtbl0 : W64.t) (zg0 : W64.t Array4.t)
                       (ag4_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                       (b0 max_len : int) (P0 : K1.pt) :
  hoare [ RefLC.add_g2_zsc :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
    ag4 = ag4_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w2_0 max_len 4096 /\
    (s2 = W64.zero \/ s2 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 <> K1.Fp.zero /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 (arr4_fp zg0)
      (K1.ec_add P0 (K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1))
  ].
proof.
  proc.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
           ag4 = ag4_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           d = W4u16.sigextu64 w2_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hzero.
    have h0 : W16.to_sint w2_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w2_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose gpx_w := ((((W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 5) + W64.of_int 131072 + gtbl0).
  pose eff_w := if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then s2 `^` W64.one else s2.
  pose gpy_w := gtbl0 + (((W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6).
  seq 16 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
            w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
            0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
            valid_wnaf_arr w2_0 max_len 4096 /\
            (s2 = W64.zero \/ s2 = W64.one) /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            arr4_fp zg0 <> K1.Fp.zero /\
            K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
            W16.to_sint w2_0.[b0] <> 0 /\
            eff_neg = eff_w /\
            (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
            ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag4) = K1.ec_mul (`|W16.to_sint w2_0.[b0]| * K1_LAM_val) G_K1 /\
            0 <= val4_arr ag4 < P_K1_val).
  - seq 9 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w2_0 max_len 4096 /\
             (s2 = W64.zero \/ s2 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 <> K1.Fp.zero /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
             W16.to_sint w2_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w2_0.[b0]| - 1) %/ 2 < 2048 /\
             idx = W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) /\
             gp = gpx_w).
    + wp; skip => /> hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz.
      have hw_nz : W16.to_sint w2_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w2_0.[b0]).
      have hw_w16nz : w2_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
      have [hodd hlt4096] : W16.to_sint w2_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w2_0.[b0]| < 4096
        by case: (hwn b0 _); [split => // | done | done].
      have hbd : -4095 <= W16.to_sint w2_0.[b0] <= 4095 by clear -hlt4096; smt().
      have [ht0 [ht_bd [_ [_ hidx_eq]]]] := sigextu64_abs_idx w2_0.[b0] hbd hw_nz hodd.
      have hidx_w : ((if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then - W4u16.sigextu64 w2_0.[b0] else W4u16.sigextu64 w2_0.[b0]) - W64.one) `>>` W8.of_int 1 =
                    W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2)
        by apply W64.to_uint_eq; rewrite ht0 W64.of_uintK W64_mod /W /=; clear -ht0 ht_bd; smt().
      have hidx2 : W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) =
                   (W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1
        by rewrite -hidx_w hidx_eq ht0.
      rewrite /eff_w.
      case: (W4u16.sigextu64 w2_0.[b0] \slt W64.zero) hidx_w => /= hidx_w;
        by split; [exact hw_nz | split; [clear -ht0 ht_bd; smt() | split; [exact hidx_w | rewrite /gpx_w hidx_w hidx2]]].
    seq 2 : (#pre /\ forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))).
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> *.
      by rewrite !Array8.get_setE //=; smt(W64.addr0_s).
    seq 3 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
             w2 = w2_0 /\ s_neg2 = s2 /\ s_gtbl = gtbl0 /\ z_global = zg0 /\
             0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
             valid_wnaf_arr w2_0 max_len 4096 /\
             (s2 = W64.zero \/ s2 = W64.one) /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             arr4_fp zg0 <> K1.Fp.zero /\
             K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
             W16.to_sint w2_0.[b0] <> 0 /\
             eff_neg = eff_w /\
             0 <= (`|W16.to_sint w2_0.[b0]| - 1) %/ 2 < 2048 /\
             idx = W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) /\
             (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
             gp = gpy_w).
    + wp; skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
      have hsh : W64.of_int ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) =
                 (W64.of_int (2 * ((`|W16.to_sint w2_0.[b0]| - 1) %/ 2) + 1) - W64.one) `>>` W8.of_int 1.
      * apply W64.to_uint_eq; rewrite W64.shr_div_le // expr1 W64.to_uintB;
          [rewrite W64.uleE !W64.of_uintK W64_mod /W /=; clear -ht1 ht2; smt() |
           rewrite !W64.of_uintK W64_mod /W /=; clear -ht1 ht2; smt()].
      by rewrite /gpy_w W64.WRingA.addrC hsh.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz ht1 ht2 hpt0.
    pose t := (`|W16.to_sint w2_0.[b0]| - 1) %/ 2.
    pose ag4_n := ag4{hr}.[0 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 32))]
                         .[1 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 40))]
                         .[2 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 48))]
                         .[3 <- loadW64 m0 (W64.to_uint (gpy_w + W64.of_int 56))].
    have ht_bd : 0 <= t < 2048 by rewrite /t; split.
    have [hax_bd [hay_bd hpt]] := load4_gtbl_phix m0 gtbl0 t (arr8_lo pt_buf{hr}) ag4_n hptr htbl ht_bd _ _.
    - by move=> m hm; rewrite /arr8_lo Array4.initiE //= /t -/gpx_w; exact (hpt0 m hm).
    - move=> m hm; rewrite /ag4_n /t -/gpy_w (w64_add32_8 gpy_w m hm) !Array4.get_setE //=.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    have hw_w16nz : w2_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w2_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w2_0.[b0]| < 4096
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w2_0.[b0]| by rewrite /t; clear -hodd; smt().
    have hpx_eq : arr4_fp (arr8_lo pt_buf{hr}) = gtbl_load_pt m0 gpx_w
      by rewrite -/(arr8_x pt_buf{hr}) (pt_buf_x_eq pt_buf{hr} m0 gpx_w hpt0).
    by rewrite -hpx_eq -h2t1; split; [exact hpt | case: hay_bd => h1 h2; split => //].
  seq 1 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = loadW64 m0 (W64.to_uint (gpx_w + W64.of_int (8 * m)))) /\
           ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag4) = K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1).
  - ecall (fp_cneg_canon_fp_hoare ag4 eff_neg); skip => /> &hr hb01 hb02 hmax hwn hs2 hptr htbl hzg hP hacc hnz hpt0 hpt_eq hag_bd1 hag_bd2.
    split; first by clear -hag_bd1 hag_bd2; smt().
    move=> _ r hres.
    have hphiG : K1.on_curve (K1.ec_mul K1_LAM_val G_K1) by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
    have hpt_phi : ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag4{hr}) = K1.ec_mul `|W16.to_sint w2_0.[b0]| (K1.ec_mul K1_LAM_val G_K1)
      by rewrite hpt_eq (K1.ec_mul_mul `|W16.to_sint w2_0.[b0]| K1_LAM_val G_K1 G_K1_on_curve).
    have hstep := signed_ec_neg_mul s2 w2_0.[b0] (K1.ec_mul K1_LAM_val G_K1) (ECAff (gtbl_load_pt m0 gpx_w) (arr4_fp ag4{hr})) hphiG hs2 hnz hpt_phi.
    by rewrite hres /eff_w (K1.ec_mul_mul (lc_signed s2 (W16.to_sint w2_0.[b0])) K1_LAM_val G_K1 G_K1_on_curve) -hstep; case: ((if W4u16.sigextu64 w2_0.[b0] \slt W64.zero then s2 `^` W64.one else s2) <> W64.zero) => //=.
  seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\
           z_global = zg0 /\ arr4_fp zg0 <> K1.Fp.zero /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           ECAff (arr8_x pt_buf) (arr8_y pt_buf) = K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg hP hacc hx heca.
    pose buf := pt_buf{hr}.[4 <- ag4{hr}.[0]].[5 <- ag4{hr}.[1]].[6 <- ag4{hr}.[2]].[7 <- ag4{hr}.[3]].
    have -> : arr8_x buf = gtbl_load_pt m0 gpx_w.
    + by apply (pt_buf_x_eq buf m0 _) => m hm; rewrite /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp ag4{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    exact heca.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_zsc_bits inf0 hinf_c.
  have hQ_eq : (if ((inf0 `|` W64.of_int 2) `&` W64.of_int 2 <> W64.zero)
                then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr})
                else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1
    by rewrite hbit2 /= hT.
  have hP_eq : (if ((inf0 `|` W64.of_int 2) `&` W64.one <> W64.zero)
                then ECInf
                else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq; split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  rewrite hP_eq hQ_eq => _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

(* ============================================================================ *)
(* 3. add_q3 and add_q4                                                         *)
(* ============================================================================ *)

local lemma fp_cneg_lazy_ll_loc : islossless Secp256k1_point_pub.M.fp_cneg_lazy.
proof.
  proc*; exists* a, neg; elim* => a0 ng0.
  by call (fp_cneg_lazy_fp_spec a0 ng0); skip => />.
qed.

lemma add_q3_ll : islossless RefLC.add_q3.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_lazy_ll_loc; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_q3_hoare (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                   (w3_0 : W16.t Array132.t) (s3 : W64.t)
                   (qtbl0 : W64.t Array68.t) (zg0 : W64.t Array4.t)
                   (aq1_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                   (b0 max_len : int) (P0 Q : K1.pt) :
  hoare [ RefLC.add_q3 :
    res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w3 = w3_0 /\ s_neg3 = s3 /\ qtbl = qtbl0 /\ z_global = zg0 /\
    aq1 = aq1_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w3_0 max_len 16 /\
    (s3 = W64.zero \/ s3 = W64.one) /\
    K1.on_curve Q /\
    qtbl_zg qtbl0 <> K1.Fp.zero /\
    arr4_fp zg0 = qtbl_zg qtbl0 /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0
    ==>
    lc_acc_inv res.`1 res.`2 (arr4_fp zg0)
      (K1.ec_add P0 (K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q))
  ].
proof.
  proc.
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w3 = w3_0 /\ s_neg3 = s3 /\ qtbl = qtbl0 /\ z_global = zg0 /\
           aq1 = aq1_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           d = W4u16.sigextu64 w3_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs3 hQ hzg_ne hzg hqt hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs3 hQ hzg_ne hzg hqt hP hacc hzero.
    have h0 : W16.to_sint w3_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w3_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose t := (`|W16.to_sint w3_0.[b0]| - 1) %/ 2.
  pose eff_w := if W4u16.sigextu64 w3_0.[b0] \slt W64.zero then s3 `^` W64.one else s3.
  seq 6 : (res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w3 = w3_0 /\ s_neg3 = s3 /\ qtbl = qtbl0 /\ z_global = zg0 /\
           aq1 = aq1_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w3_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           idx = (W64.of_int t `<<` W8.of_int 2)).
  - wp; skip => /> hb01 hb02 hmax hwn hs3 hQ hzg_ne hzg hqt hP hacc hnz.
    have hw_nz : W16.to_sint w3_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w3_0.[b0]).
    have hw_w16nz : w3_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd hlt16] : W16.to_sint w3_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w3_0.[b0]| < 16
      by case: (hwn b0 _); [split => // | done | done].
    have hbd : -4095 <= W16.to_sint w3_0.[b0] <= 4095 by clear -hlt16; smt().
    have [ht0 [ht_bd [_ [_ hidx_eq]]]] := sigextu64_abs_idx w3_0.[b0] hbd hw_nz hodd.
    have hidx_w : (((if W4u16.sigextu64 w3_0.[b0] \slt W64.zero then - W4u16.sigextu64 w3_0.[b0] else W4u16.sigextu64 w3_0.[b0]) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 2 =
                  (W64.of_int t `<<` W8.of_int 2).
    + congr; rewrite /t; apply W64.to_uint_eq; rewrite ht0 W64.of_uintK W64_mod /W /=; clear -ht0 ht_bd; smt().
    rewrite /eff_w.
    case: (W4u16.sigextu64 w3_0.[b0] \slt W64.zero) hidx_w => /= hidx_w;
      by split; [exact hw_nz | split; [rewrite /t; clear -hlt16 hodd; smt() | exact hidx_w]].
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\
           qtbl = qtbl0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\
           valid_wnaf_arr w3_0 max_len 16 /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w3_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           idx = (W64.of_int t `<<` W8.of_int 2) /\
           forall m, 0 <= m < 4 => pt_buf.[m] = qtbl0.[4 * t + m]).
  - rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> hb01 hb02 hmax hwn hs3 hQ hzg_ne hzg hqt hP hacc hnz ht1 ht2 m hm hm2.
    have ht_bd : 0 <= t < 8 by split.
    have hidx0 : W64.to_uint (W64.of_int t `<<` W8.of_int 2) = 4 * t
      by have := w64_shl2_add t 0 ht_bd _; [done | by rewrite W64.addr0_s].
    rewrite !Array8.get_setE //= hidx0 (w64_shl2_add t 1 ht_bd _) // (w64_shl2_add t 2 ht_bd _) // (w64_shl2_add t 3 ht_bd _) //.
    by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\
           qtbl = qtbl0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\
           valid_wnaf_arr w3_0 max_len 16 /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w3_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = qtbl0.[4 * t + m]) /\
           arr4_fp aq1 = qtbl_y qtbl0 t).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hwn hs3 hQ hzg_ne hzg hqt hP hacc hnz ht1 ht2 hpt0.
    pose aq1_n := aq1{hr}.[0 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.zero)]]
                         .[1 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.one)]]
                         .[2 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int 2)]]
                         .[3 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int 3)]].
    have haq_y : arr4_fp aq1_n = qtbl_y qtbl0 t.
    + rewrite /qtbl_y; apply eq_sym; apply qtbl_s_set_eq => m hm.
      have hidx_r : forall k0, 0 <= k0 < 4 => W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int k0) = 4 * (8 + t) + k0
        by move=> k0 hk0; apply w64_shl2_32_add => //; split => //.
      rewrite /aq1_n !Array4.get_setE //= (hidx_r 0 _) // (hidx_r 1 _) // (hidx_r 2 _) // (hidx_r 3 _) //.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    by rewrite -haq_y; congr; apply Array4.ext_eq => m hm; rewrite /aq1_n !Array4.get_setE //= ?W64.addr0_s.
  seq 1 : (res_0 = r0 /\ s_inf = inf0 /\ z_global = zg0 /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\ arr4_fp zg0 = qtbl_zg qtbl0 /\
           K1.on_curve Q /\ K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           0 <= t < 8 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = qtbl0.[4 * t + m]) /\
           k1_jac_to_pt (qtbl_x qtbl0 t) (arr4_fp aq1) (qtbl_zg qtbl0) =
           K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q).
  - ecall (fp_cneg_lazy_fp_hoare aq1 eff_neg); skip => /> &hr hb01 hb02 hwn hs3 hQ hzg_ne hzg hqt hP hacc hnz ht1 ht2 hpt0 haq_y r hres.
    have hw_w16nz : w3_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w3_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w3_0.[b0]| < 16
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w3_0.[b0]| by rewrite /t; clear -hodd; smt().
    have hqt_t : k1_jac_to_pt (qtbl_x qtbl0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0) = K1.ec_mul `|W16.to_sint w3_0.[b0]| Q
      by rewrite -h2t1; apply hqt; split => //.
    have hstep : (if eff_w <> W64.zero
                  then K1.ec_neg (k1_jac_to_pt (qtbl_x qtbl0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0))
                  else k1_jac_to_pt (qtbl_x qtbl0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0)) =
                 K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q
      by rewrite /eff_w; exact (signed_ec_neg_mul s3 w3_0.[b0] Q (k1_jac_to_pt (qtbl_x qtbl0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0)) hQ hs3 hnz hqt_t).
    by case: (eff_w <> W64.zero) => heff; move: hstep; rewrite heff /= => <-; rewrite hres heff /= haq_y ?k1_jac_to_pt_neg_y.
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ z_global = zg0 /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\ arr4_fp zg0 = qtbl_zg qtbl0 /\
           K1.on_curve Q /\ K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           k1_jac_to_pt (arr8_x pt_buf) (arr8_y pt_buf) (arr4_fp zg0) =
           K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg_ne hzg hQ hP hacc ht1 ht2 hpt0 hpt_eq.
    pose buf := pt_buf{hr}.[4 <- aq1{hr}.[0]].[5 <- aq1{hr}.[1]].[6 <- aq1{hr}.[2]].[7 <- aq1{hr}.[3]].
    have -> : arr8_x buf = qtbl_x qtbl0 t.
    + rewrite /arr8_x /qtbl_x; apply eq_sym; apply qtbl_s_set_eq => m hm.
      by rewrite /arr8_lo Array4.initiE //= /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp aq1{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    by rewrite hzg hpt_eq.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg_ne hzg hQ hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_plain_bits inf0 hinf_c.
  have hQ_eq : (if (inf0 `&` W64.of_int 2 <> W64.zero)
                then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr})
                else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q
    by rewrite hbit2 /= /k1_jac_zg mul1r hT.
  have hP_eq : (if (inf0 `&` W64.one <> W64.zero)
                then ECInf
                else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq hzg; split; first exact hzg_ne.
    split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ hQ).
  rewrite hP_eq hQ_eq => _ _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

lemma add_q4_ll : islossless RefLC.add_q4.
proof.
  proc; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by skip.
  wp; call pub_jac_add_mixed_ll; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; call fp_cneg_lazy_ll_loc; wp.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
  by wp; skip; smt().
qed.

lemma add_q4_hoare (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                   (w4_0 : W16.t Array132.t) (s4 : W64.t)
                   (qtbl0 : W64.t Array68.t) (phiq0 : W64.t Array32.t) (zg0 : W64.t Array4.t)
                   (aq2_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                   (b0 max_len : int) (P0 Q : K1.pt) :
  hoare [ RefLC.add_q4 :
    res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w4 = w4_0 /\ s_neg4 = s4 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
    aq2 = aq2_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w4_0 max_len 16 /\
    (s4 = W64.zero \/ s4 = W64.one) /\
    K1.on_curve Q /\
    qtbl_zg qtbl0 <> K1.Fp.zero /\
    arr4_fp zg0 = qtbl_zg qtbl0 /\
    (w4_0.[b0] <> W16.zero =>
      forall k, 0 <= k < 8 =>
        k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
        K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
    K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0
    ==>
    lc_acc_inv res.`1 res.`2 (arr4_fp zg0)
      (K1.ec_add P0 (K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0]) * K1_LAM_val) Q))
  ].
proof.
  proc.
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w4 = w4_0 /\ s_neg4 = s4 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           aq2 = aq2_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (w4_0.[b0] <> W16.zero =>
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
               K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           d = W4u16.sigextu64 w4_0.[b0]).
  - wp; skip => /> hb01 hb02 hmax hwn hs4 hQ hzg_ne hzg hphi hP hacc.
    have -> : W64.to_uint (W64.of_int b0) = b0
      by rewrite W64.of_uintK W64_mod /W /=; clear -hb01 hb02 hmax; smt().
    done.
  if; last first.
  - skip => /> hb01 hb02 hmax hwn hs4 hQ hzg_ne hzg hphi hP hacc hzero.
    have h0 : W16.to_sint w4_0.[b0] = 0 by rewrite -(sigextu64_zero_iff w4_0.[b0]).
    by rewrite h0 /lc_signed /= !K1.ec_mul_0 K1.ec_add_0r.
  pose t := (`|W16.to_sint w4_0.[b0]| - 1) %/ 2.
  pose eff_w := if W4u16.sigextu64 w4_0.[b0] \slt W64.zero then s4 `^` W64.one else s4.
  seq 6 : (res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
           w4 = w4_0 /\ s_neg4 = s4 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           aq2 = aq2_0 /\ pt_buf = pt_buf0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
             K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w4_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           idx = (W64.of_int t `<<` W8.of_int 2)).
  - wp; skip => /> hb01 hb02 hmax hwn hs4 hQ hzg_ne hzg hphi hP hacc hnz.
    have hw_nz : W16.to_sint w4_0.[b0] <> 0 by rewrite -(sigextu64_zero_iff w4_0.[b0]).
    have hw_w16nz : w4_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd hlt16] : W16.to_sint w4_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w4_0.[b0]| < 16
      by case: (hwn b0 _); [split => // | done | done].
    have hbd : -4095 <= W16.to_sint w4_0.[b0] <= 4095 by clear -hlt16; smt().
    have [ht0 [ht_bd [_ [_ hidx_eq]]]] := sigextu64_abs_idx w4_0.[b0] hbd hw_nz hodd.
    have hidx_w : (((if W4u16.sigextu64 w4_0.[b0] \slt W64.zero then - W4u16.sigextu64 w4_0.[b0] else W4u16.sigextu64 w4_0.[b0]) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 2 =
                  (W64.of_int t `<<` W8.of_int 2).
    + congr; rewrite /t; apply W64.to_uint_eq; rewrite ht0 W64.of_uintK W64_mod /W /=; clear -ht0 ht_bd; smt().
    rewrite /eff_w.
    case: (W4u16.sigextu64 w4_0.[b0] \slt W64.zero) hidx_w => /= hidx_w;
      by split; [move=> k hk1 hk2; apply (hphi hw_w16nz k _); split => // | split; [exact hw_nz | split; [rewrite /t; clear -hlt16 hodd; smt() | exact hidx_w]]].
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\
           qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
             K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w4_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           idx = (W64.of_int t `<<` W8.of_int 2) /\
           forall m, 0 <= m < 4 => pt_buf.[m] = phiq0.[4 * t + m]).
  - rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondt 11; [by wp; skip |]; rcondf 14; [by wp; skip |]; wp; skip => /> hb01 hb02 hmax hwn hs4 hQ hzg_ne hzg hphi hP hacc hnz ht1 ht2 m hm hm2.
    have ht_bd : 0 <= t < 8 by split.
    have hidx0 : W64.to_uint (W64.of_int t `<<` W8.of_int 2) = 4 * t
      by have := w64_shl2_add t 0 ht_bd _; [done | by rewrite W64.addr0_s].
    rewrite !Array8.get_setE //= hidx0 (w64_shl2_add t 1 ht_bd _) // (w64_shl2_add t 2 ht_bd _) // (w64_shl2_add t 3 ht_bd _) //.
    by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\
           qtbl = qtbl0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           K1.on_curve Q /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
             K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           W16.to_sint w4_0.[b0] <> 0 /\
           0 <= t < 8 /\
           eff_neg = eff_w /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = phiq0.[4 * t + m]) /\
           arr4_fp aq2 = qtbl_y qtbl0 t).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hb01 hb02 hwn hs4 hQ hzg_ne hzg hphi hP hacc hnz ht1 ht2 hpt0.
    pose aq2_n := aq2{hr}.[0 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.zero)]]
                         .[1 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.one)]]
                         .[2 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int 2)]]
                         .[3 <- qtbl0.[W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int 3)]].
    have haq_y : arr4_fp aq2_n = qtbl_y qtbl0 t.
    + rewrite /qtbl_y; apply eq_sym; apply qtbl_s_set_eq => m hm.
      have hidx_r : forall k0, 0 <= k0 < 4 => W64.to_uint ((W64.of_int 32 + (W64.of_int t `<<` W8.of_int 2)) + W64.of_int k0) = 4 * (8 + t) + k0
        by move=> k0 hk0; apply w64_shl2_32_add => //; split => //.
      rewrite /aq2_n !Array4.get_setE //= (hidx_r 0 _) // (hidx_r 1 _) // (hidx_r 2 _) // (hidx_r 3 _) //.
      by case: (m = 3) => [-> | ?] //=; case: (m = 2) => [-> | ?] //=; case: (m = 1) => [-> | ?] //=; have -> : m = 0 by smt().
    by rewrite -haq_y; congr; apply Array4.ext_eq => m hm; rewrite /aq2_n !Array4.get_setE //= ?W64.addr0_s.
  seq 1 : (res_0 = r0 /\ s_inf = inf0 /\ z_global = zg0 /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\ arr4_fp zg0 = qtbl_zg qtbl0 /\
           K1.on_curve Q /\ K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           0 <= t < 8 /\
           (forall m, 0 <= m < 4 => pt_buf.[m] = phiq0.[4 * t + m]) /\
           k1_jac_to_pt (phiq_x_fp phiq0 t) (arr4_fp aq2) (qtbl_zg qtbl0) =
           K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0]) * K1_LAM_val) Q).
  - ecall (fp_cneg_lazy_fp_hoare aq2 eff_neg); skip => /> &hr hb01 hb02 hwn hs4 hQ hzg_ne hzg hphi hP hacc hnz ht1 ht2 hpt0 haq_y r hres.
    have hw_w16nz : w4_0.[b0] <> W16.zero by rewrite -w16_to_sint_zero_iff.
    have [hodd _] : W16.to_sint w4_0.[b0] %% 2 <> 0 /\ `|W16.to_sint w4_0.[b0]| < 16
      by case: (hwn b0 _); [split => // | done | done].
    have h2t1 : 2 * t + 1 = `|W16.to_sint w4_0.[b0]| by rewrite /t; clear -hodd; smt().
    pose Q1 := K1.ec_mul K1_LAM_val Q.
    have hQ1 : K1.on_curve Q1 by exact (K1.ec_mul_on_curve _ _ hQ).
    have hqt_t : k1_jac_to_pt (phiq_x_fp phiq0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0) = K1.ec_mul `|W16.to_sint w4_0.[b0]| Q1
      by rewrite -h2t1 /Q1 -(K1.ec_mul_mul (2 * t + 1) K1_LAM_val Q hQ); apply hphi; split => //.
    have hstep : (if eff_w <> W64.zero
                  then K1.ec_neg (k1_jac_to_pt (phiq_x_fp phiq0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0))
                  else k1_jac_to_pt (phiq_x_fp phiq0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0)) =
                 K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0])) Q1
      by rewrite /eff_w; exact (signed_ec_neg_mul s4 w4_0.[b0] Q1 (k1_jac_to_pt (phiq_x_fp phiq0 t) (qtbl_y qtbl0 t) (qtbl_zg qtbl0)) hQ1 hs4 hnz hqt_t).
    rewrite /Q1 -(K1.ec_mul_mul (lc_signed s4 (W16.to_sint w4_0.[b0])) K1_LAM_val Q hQ) in hstep.
    by case: (eff_w <> W64.zero) => heff; move: hstep; rewrite heff /= => <-; rewrite hres heff /= haq_y ?k1_jac_to_pt_neg_y.
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ z_global = zg0 /\
           qtbl_zg qtbl0 <> K1.Fp.zero /\ arr4_fp zg0 = qtbl_zg qtbl0 /\
           K1.on_curve Q /\ K1.on_curve P0 /\ lc_acc_inv r0 inf0 (arr4_fp zg0) P0 /\
           k1_jac_to_pt (arr8_x pt_buf) (arr8_y pt_buf) (arr4_fp zg0) =
           K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0]) * K1_LAM_val) Q).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr hzg_ne hzg hQ hP hacc ht1 ht2 hpt0 hpt_eq.
    pose buf := pt_buf{hr}.[4 <- aq2{hr}.[0]].[5 <- aq2{hr}.[1]].[6 <- aq2{hr}.[2]].[7 <- aq2{hr}.[3]].
    have -> : arr8_x buf = phiq_x_fp phiq0 t.
    + rewrite /arr8_x /phiq_x_fp; congr; apply Array4.ext_eq => m hm.
      by rewrite /arr8_lo /phiq_s !Array4.initiE //= /buf !Array8.get_setE //=; smt().
    have -> : arr8_y buf = arr4_fp aq2{hr}
      by rewrite /arr8_y; congr; apply Array4.ext_eq => m hm; rewrite /arr8_hi Array4.initiE //= /buf !Array8.get_setE //=; smt().
    by rewrite hzg hpt_eq.
  wp; ecall (pub_jac_add_mixed_clean res_0 inf ppt pzg); wp; skip => /> &hr hzg_ne hzg hQ hP hacc hT.
  rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 hinf0]] := hacc.
  have [hbit1 hbit2] := inf_flag_plain_bits inf0 hinf_c.
  have hQ_eq : (if (inf0 `&` W64.of_int 2 <> W64.zero)
                then ECAff (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr})
                else k1_jac_zg (arr8_x pt_buf{hr}) (arr8_y pt_buf{hr}) K1.Fp.one (arr4_fp zg0)) =
               K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0]) * K1_LAM_val) Q
    by rewrite hbit2 /= /k1_jac_zg mul1r hT.
  have hP_eq : (if (inf0 `&` W64.one <> W64.zero)
                then ECInf
                else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) = P0.
  - rewrite hbit1; case: (inf0 = W64.one) => heq.
    + by rewrite eq_sym; exact (hinf1 heq).
    + have h0 : inf0 = W64.zero by clear -hinf_c heq; smt().
      by have [_ ->] := hinf0 h0.
  split.
  - rewrite hP_eq hQ_eq hzg; split; first exact hzg_ne.
    split.
    + move=> hne; have h0 : inf0 = W64.zero by clear -hinf_c hne hbit1; smt().
      by have [hz _] := hinf0 h0; exact hz.
    split; first exact hP.
    exact (K1.ec_mul_on_curve _ _ hQ).
  rewrite hP_eq hQ_eq => _ _ _ _ r1 hr_inf h1 h0.
  by rewrite /lc_acc_inv; split; [exact hr_inf | split; [exact h1 | exact h0]].
qed.

(* ============================================================================ *)
(* 4. skip_dbl4 and iter4                                                       *)
(* ============================================================================ *)

lemma skip_dbl4_ll : islossless RefLC.skip_dbl4.
proof.
  proc; seq 1 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if; last by wp; skip.
  seq 12 : true 1%r 1%r 0%r _ (true) => //.
  - while (0 <= W64.to_uint bit /\ W64.to_uint l <= W64.to_uint bit /\ (W64.zero \ult l => l = bit))
          (W64.to_uint l).
    + move=> z; wp; skip => /> &hr _ hle hl_eq hlt.
      have hl_b : l{hr} = bit{hr} by exact (hl_eq hlt).
      have hb_pos : 0 < W64.to_uint bit{hr} by move: hlt; rewrite hl_b W64.ultE W64.to_uint0.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hb_pos; smt().
      split => hc; [by rewrite hl_b hb_sub; clear -hb_pos; smt() |
                    by rewrite hl_b ?W64.ultE ?W64.to_uint0 hb_sub /=; clear -hb_pos; smt()].
    + wp; skip => /> &hr hbit.
      have hb_pos : 0 < W64.to_uint bit{hr} by rewrite W64.ultE W64.to_uint0 in hbit.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hb_pos; smt().
      split => hc;
        [split; first by rewrite ?W64.ultE ?W64.to_uint0 ?hb_sub /=; clear -hb_pos; smt(W64.to_uint_cmp) |
         split; first by rewrite ?W64.ultE ?W64.to_uint0 /=; clear -hb_pos; smt(W64.to_uint_cmp)];
        by move=> *; smt(W64.ultE W64.to_uint0 W64.to_uint_cmp).
  wp; seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  by if; [call pub_jac_dbl_n_ll; skip | skip].
qed.

lemma skip_dbl4_hoare (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                      (w1_0 w2_0 w3_0 w4_0 : W16.t Array132.t)
                      (s1 s2 s3 s4 : W64.t) (zg0 : K1.Fp.zmod)
                      (b0 max_len : int) (Q : K1.pt) :
  K1.on_curve Q =>
  zg0 <> K1.Fp.zero =>
  hoare [ RefLC.skip_dbl4 :
    res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    lc_acc_inv r0 inf0 zg0 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0)
    ==>
    (res.`3 = W64.zero \/ res.`3 = W64.one) /\
    (if res.`3 = W64.zero then
       b0 = 0 /\ res.`2 = W64.zero /\
       lc_acc_inv res.`1 inf0 zg0 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len 0)
     else
       0 <= W64.to_uint res.`2 < b0 /\
       lc_acc_inv res.`1 inf0 zg0
         (K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (W64.to_uint res.`2 + 1))))
  ].
proof.
  move=> hQ hzg.
  proc; seq 1 : (#pre /\ bit = s_bit); first by wp; skip.
  if; last first.
  - wp; skip => /> hb01 hb02 hmax hacc hnlt.
    have hb0_0 : b0 = 0 by rewrite W64.ultE W64.to_uint0 W64.of_uintK W64_mod /W /= in hnlt; clear -hb01 hb02 hmax hnlt; smt().
    by subst b0; smt(W64.of_uintK W64.to_uint_eq W64.to_uint0).
  seq 12 : (res_0 = r0 /\ s_inf = inf0 /\ w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
            0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
            lc_acc_inv r0 inf0 zg0 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0) /\
            0 <= W64.to_uint bit < b0 /\
            W64.to_uint dbls = b0 - W64.to_uint bit /\
            forall j, W64.to_uint bit < j < b0 =>
              w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero /\ w3_0.[j] = W16.zero /\ w4_0.[j] = W16.zero).
  - while (res_0 = r0 /\ s_inf = inf0 /\ w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
           lc_acc_inv r0 inf0 zg0 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0) /\
           0 <= W64.to_uint bit < b0 /\
           W64.to_uint dbls = b0 - W64.to_uint bit /\
           (forall j, W64.to_uint bit < j < b0 =>
             w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero /\ w3_0.[j] = W16.zero /\ w4_0.[j] = W16.zero) /\
           l = (if (w1_0.[W64.to_uint bit] = W16.zero /\ w2_0.[W64.to_uint bit] = W16.zero /\
                    w3_0.[W64.to_uint bit] = W16.zero /\ w4_0.[W64.to_uint bit] = W16.zero) then bit else W64.zero) /\
           (W64.zero \ult l => 0 < W64.to_uint bit)).
    + wp; skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz hl_pos hlt_l.
      have hbit_pos : 0 < W64.to_uint bit{hr} by exact (hl_pos hlt_l).
      have hcur_z : w1_0.[W64.to_uint bit{hr}] = W16.zero /\ w2_0.[W64.to_uint bit{hr}] = W16.zero /\
                    w3_0.[W64.to_uint bit{hr}] = W16.zero /\ w4_0.[W64.to_uint bit{hr}] = W16.zero.
      * case: (w1_0.[W64.to_uint bit{hr}] = W16.zero /\ w2_0.[W64.to_uint bit{hr}] = W16.zero /\
               w3_0.[W64.to_uint bit{hr}] = W16.zero /\ w4_0.[W64.to_uint bit{hr}] = W16.zero) => // hneg.
        by move: hlt_l; rewrite hneg /=.
      have hb_sub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hbit_pos; smt().
      have hd_add : W64.to_uint (dbls{hr} + W64.one) = W64.to_uint dbls{hr} + 1
        by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hb02 hmax hbit_pos hbit2 hdbls; smt().
      have hor_iff : (((sigextu64 w1_0.[W64.to_uint (bit{hr} - W64.one)] `|` sigextu64 w2_0.[W64.to_uint (bit{hr} - W64.one)]) `|`
                        sigextu64 w3_0.[W64.to_uint (bit{hr} - W64.one)]) `|`
                       sigextu64 w4_0.[W64.to_uint (bit{hr} - W64.one)] = W64.zero) <=>
                     (w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\
                      w3_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w4_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero)
        by rewrite orw4_zero_iff !sigextu64_zero_iff !w16_to_sint_zero_iff.
      have hg1 : 0 <= W64.to_uint (bit{hr} - W64.one) < b0 by clear -hbit_pos hbit2 hb_sub; smt().
      have hg2 : W64.to_uint (dbls{hr} + W64.one) = b0 - W64.to_uint (bit{hr} - W64.one) by clear -hb_sub hd_add hbit_pos hdbls; smt().
      have hg3 : forall j, W64.to_uint (bit{hr} - W64.one) < j < b0 =>
                   w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero /\ w3_0.[j] = W16.zero /\ w4_0.[j] = W16.zero.
      * move=> j [hj1 hj2]; case: (j = W64.to_uint bit{hr}) => [-> | hne]; first exact hcur_z.
        by apply hz; clear -hb_sub hj1 hj2 hne; smt().
      split => hc; [have hc' : w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\
                                w3_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w4_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero by rewrite -hor_iff hc
                  | have hc' : !(w1_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w2_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\
                                 w3_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero /\ w4_0.[W64.to_uint (bit{hr} - W64.one)] = W16.zero) by rewrite -hor_iff hc];
        by rewrite hc' /= ?W64.ultE ?W64.to_uint0 /=; clear -hb_pos hb02 hmax hacc hg1 hg2 hg3; smt().
    + wp; skip => /> hb01 hb02 hmax hacc hlt0.
      have hb_pos : 0 < b0 by rewrite W64.ultE W64.to_uint0 W64.of_uintK W64_mod /W /= in hlt0; clear -hb01 hb02 hmax hlt0; smt().
      have hb1 : W64.to_uint (W64.of_int (b0 - 1)) = b0 - 1
        by rewrite W64.of_uintK W64_mod /W /=; clear -hb_pos hb02 hmax; smt().
      have hor_iff : (((sigextu64 w1_0.[b0 - 1] `|` sigextu64 w2_0.[b0 - 1]) `|` sigextu64 w3_0.[b0 - 1]) `|` sigextu64 w4_0.[b0 - 1] = W64.zero) <=>
                     (w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero /\ w3_0.[b0 - 1] = W16.zero /\ w4_0.[b0 - 1] = W16.zero)
        by rewrite orw4_zero_iff !sigextu64_zero_iff !w16_to_sint_zero_iff.
      rewrite hb1; split => hc;
        [have hc' : w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero /\ w3_0.[b0 - 1] = W16.zero /\ w4_0.[b0 - 1] = W16.zero by rewrite -hor_iff hc
        | have hc' : !(w1_0.[b0 - 1] = W16.zero /\ w2_0.[b0 - 1] = W16.zero /\ w3_0.[b0 - 1] = W16.zero /\ w4_0.[b0 - 1] = W16.zero) by rewrite -hor_iff hc];
        by rewrite hc' /= ?W64.ultE ?W64.to_uint0 ?hb1 /=; clear -hb01 hb02 hmax hacc hb_pos; smt().
  seq 2 : (res_0 = r0 /\ s_inf = inf0 /\ inf = inf0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           0 < b0 /\ b0 < max_len /\ max_len <= 129 /\
           lc_acc_inv r0 inf0 zg0 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0) /\
           0 <= W64.to_uint s_bit < b0 /\
           W64.to_uint dbls = b0 - W64.to_uint s_bit /\
           forall j, W64.to_uint s_bit < j < b0 =>
             w1_0.[j] = W16.zero /\ w2_0.[j] = W16.zero /\ w3_0.[j] = W16.zero /\ w4_0.[j] = W16.zero);
    first by wp; skip.
  wp; if.
  - ecall (pub_jac_dbl_n_fp_hoare res_0 dbls zg0 hzg); skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz.
    have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    rewrite /lc_acc_inv in hacc; have [_ [_ hacc0]] := hacc.
    have [hz_ne heq_acc] := hacc0 _; first done.
    have hskip : K1.ec_mul (exp 2 (b0 - W64.to_uint s_bit{hr})) (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0) =
                 K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (W64.to_uint s_bit{hr} + 1))
      by apply lc_pt4_zero_skip; [exact hQ | clear -hbit1 hbit2 hb02; smt() | exact hz].
    split; first by rewrite hdbls heq_acc; split; [clear -hbit2 hdbls; smt() | split; [exact hz_ne | exact (lc_pt4_on_curve _ _ _ _ _ _ _ _ _ _ _ hQ)]].
    move=> _ _ _ r1 hz1 hpt1; rewrite h10 /= /lc_acc_inv.
    split; first by left.
    split; first by smt().
    by move=> _; split; [exact hz1 | rewrite hpt1 hdbls heq_acc hskip].
  - skip => /> &hr hb_pos hb02 hmax hacc hbit1 hbit2 hdbls hz hinf_ne.
    have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 _]] := hacc.
    have hinf_eq : inf0 = W64.one by clear -hinf_c hinf_ne; smt().
    have hinf_pt : lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0 = ECInf by exact (hinf1 hinf_eq).
    have hskip : K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (W64.to_uint s_bit{hr} + 1)) = ECInf.
    + rewrite -(lc_pt4_zero_skip Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (W64.to_uint s_bit{hr}) b0 hQ _ hz);
        first by clear -hbit1 hbit2 hb02; smt().
      by rewrite hinf_pt K1.ec_mul_inf.
    rewrite h10 /= /lc_acc_inv hinf_eq.
    split; first by right.
    split; first by rewrite hskip.
    by move=> h0; rewrite h10 in h0.
qed.

lemma iter4_ll : islossless RefLC.iter4.
proof.
  by proc; call skip_dbl4_ll; call add_q4_ll; call add_q3_ll; call add_g2_zsc_ll; call add_g1_zsc_ll.
qed.

lemma iter4_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t) (inf0 bit0 : W64.t)
                  (w1_0 w2_0 w3_0 w4_0 : W16.t Array132.t)
                  (s1 s2 s3 s4 gtbl0 : W64.t)
                  (qtbl0 : W64.t Array68.t) (phiq0 : W64.t Array32.t)
                  (zg0 ag3_0 ag4_0 aq1_0 aq2_0 : W64.t Array4.t) (pt_buf0 : W64.t Array8.t)
                  (b0 max_len : int) (Q : K1.pt) :
  K1.on_curve Q =>
  qtbl_zg qtbl0 <> K1.Fp.zero =>
  hoare [ RefLC.iter4 :
    Glob.mem = m0 /\ res_0 = r0 /\ s_inf = inf0 /\ s_bit = bit0 /\
    w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
    s_neg1 = s1 /\ s_neg2 = s2 /\ s_neg3 = s3 /\ s_neg4 = s4 /\
    s_gtbl = gtbl0 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
    ag3 = ag3_0 /\ ag4 = ag4_0 /\ aq1 = aq1_0 /\ aq2 = aq2_0 /\ pt_buf = pt_buf0 /\
    0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
    valid_wnaf_arr w1_0 max_len 4096 /\
    valid_wnaf_arr w2_0 max_len 4096 /\
    valid_wnaf_arr w3_0 max_len 16 /\
    valid_wnaf_arr w4_0 max_len 16 /\
    (s1 = W64.zero \/ s1 = W64.one) /\
    (s2 = W64.zero \/ s2 = W64.one) /\
    (s3 = W64.zero \/ s3 = W64.one) /\
    (s4 = W64.zero \/ s4 = W64.one) /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    arr4_fp zg0 = qtbl_zg qtbl0 /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
    ((exists j, 0 <= j < max_len /\ w4_0.[j] <> W16.zero) =>
      forall k, 0 <= k < 8 =>
        k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
        K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
    lc_acc_inv r0 inf0 (arr4_fp zg0) (K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (b0 + 1)))
    ==>
    Glob.mem = m0 /\
    (res.`4 = W64.zero \/ res.`4 = W64.one) /\
    (if res.`4 = W64.zero then
       b0 = 0 /\ res.`3 = W64.zero /\
       lc_acc_inv res.`1 res.`2 (arr4_fp zg0) (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len 0)
     else
       0 <= W64.to_uint res.`3 < b0 /\
       lc_acc_inv res.`1 res.`2 (arr4_fp zg0)
         (K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (W64.to_uint res.`3 + 1))))
  ].
proof.
  move=> hQ hzg_ne.
  proc.
  pose acc0 := K1.ec_mul 2 (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (b0 + 1)).
  pose t1 := K1.ec_mul (lc_signed s1 (W16.to_sint w1_0.[b0])) G_K1.
  pose t2 := K1.ec_mul (lc_signed s2 (W16.to_sint w2_0.[b0]) * K1_LAM_val) G_K1.
  pose t3 := K1.ec_mul (lc_signed s3 (W16.to_sint w3_0.[b0])) Q.
  pose t4 := K1.ec_mul (lc_signed s4 (W16.to_sint w4_0.[b0]) * K1_LAM_val) Q.
  have hacc0_on : K1.on_curve acc0 by exact (K1.ec_mul_on_curve _ _ (lc_pt4_on_curve Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len (b0 + 1) hQ)).
  have ht1_on : K1.on_curve t1 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht2_on : K1.on_curve t2 by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
  have ht3_on : K1.on_curve t3 by exact (K1.ec_mul_on_curve _ _ hQ).
  have hpt1_on : K1.on_curve (K1.ec_add acc0 t1) by exact (K1.ec_add_on_curve _ _ hacc0_on ht1_on).
  have hpt2_on : K1.on_curve (K1.ec_add (K1.ec_add acc0 t1) t2) by exact (K1.ec_add_on_curve _ _ hpt1_on ht2_on).
  have hpt3_on : K1.on_curve (K1.ec_add (K1.ec_add (K1.ec_add acc0 t1) t2) t3) by exact (K1.ec_add_on_curve _ _ hpt2_on ht3_on).
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           s_neg1 = s1 /\ s_neg2 = s2 /\ s_neg3 = s3 /\ s_neg4 = s4 /\
           s_gtbl = gtbl0 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           ((exists j, 0 <= j < max_len /\ w4_0.[j] <> W16.zero) =>
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
               K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           lc_acc_inv res_0 s_inf (arr4_fp zg0) (K1.ec_add acc0 t1)).
  - by ecall (add_g1_zsc_hoare m0 res_0 s_inf s_bit w1 s_neg1 s_gtbl z_global ag3 pt_buf b0 max_len acc0);
       skip => />; smt().
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           s_neg1 = s1 /\ s_neg2 = s2 /\ s_neg3 = s3 /\ s_neg4 = s4 /\
           s_gtbl = gtbl0 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           ((exists j, 0 <= j < max_len /\ w4_0.[j] <> W16.zero) =>
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
               K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           lc_acc_inv res_0 s_inf (arr4_fp zg0) (K1.ec_add (K1.ec_add acc0 t1) t2)).
  - by ecall (add_g2_zsc_hoare m0 res_0 s_inf s_bit w2 s_neg2 s_gtbl z_global ag4 pt_buf b0 max_len (K1.ec_add acc0 t1));
       skip => />; smt().
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           s_neg1 = s1 /\ s_neg2 = s2 /\ s_neg3 = s3 /\ s_neg4 = s4 /\
           s_gtbl = gtbl0 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           ((exists j, 0 <= j < max_len /\ w4_0.[j] <> W16.zero) =>
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
               K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           lc_acc_inv res_0 s_inf (arr4_fp zg0) (K1.ec_add (K1.ec_add (K1.ec_add acc0 t1) t2) t3)).
  - by ecall (add_q3_hoare res_0 s_inf s_bit w3 s_neg3 qtbl z_global aq1 pt_buf b0 max_len (K1.ec_add (K1.ec_add acc0 t1) t2) Q);
       skip => />; try rewrite /t3; smt().
  seq 1 : (Glob.mem = m0 /\ s_bit = bit0 /\
           w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
           s_neg1 = s1 /\ s_neg2 = s2 /\ s_neg3 = s3 /\ s_neg4 = s4 /\
           s_gtbl = gtbl0 /\ qtbl = qtbl0 /\ phiq_x = phiq0 /\ z_global = zg0 /\
           0 <= b0 < max_len /\ bit0 = W64.of_int b0 /\ max_len <= 129 /\
           valid_wnaf_arr w1_0 max_len 4096 /\
           valid_wnaf_arr w2_0 max_len 4096 /\
           valid_wnaf_arr w3_0 max_len 16 /\
           valid_wnaf_arr w4_0 max_len 16 /\
           (s1 = W64.zero \/ s1 = W64.one) /\
           (s2 = W64.zero \/ s2 = W64.one) /\
           (s3 = W64.zero \/ s3 = W64.one) /\
           (s4 = W64.zero \/ s4 = W64.one) /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           arr4_fp zg0 = qtbl_zg qtbl0 /\
           (forall k, 0 <= k < 8 =>
             k1_jac_to_pt (qtbl_x qtbl0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) = K1.ec_mul (2 * k + 1) Q) /\
           ((exists j, 0 <= j < max_len /\ w4_0.[j] <> W16.zero) =>
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
               K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
           lc_acc_inv res_0 s_inf (arr4_fp zg0) (lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0)).
  - ecall (add_q4_hoare res_0 s_inf s_bit w4 s_neg4 qtbl phiq_x z_global aq2 pt_buf b0 max_len (K1.ec_add (K1.ec_add (K1.ec_add acc0 t1) t2) t3) Q).
    skip => /> &hr hb01 hb02 hmax hwn1 hwn2 hwn3 hwn4 hs1 hs2 hs3 hs4 hptr htbl hzg hqt hphi hacc.
    have hb0 : 0 <= b0 < max_len by split.
    have hphi_b0 : w4_0.[b0] <> W16.zero =>
                   forall k, 0 <= k < 8 =>
                     k1_jac_to_pt (phiq_x_fp phiq0 k) (qtbl_y qtbl0 k) (qtbl_zg qtbl0) =
                     K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q
      by move=> hne; apply hphi; exists b0; split => //#.
    have hcomb : lc_pt4 Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0 =
                 K1.ec_add (K1.ec_add (K1.ec_add (K1.ec_add acc0 t1) t2) t3) t4
      by rewrite /acc0 /t1 /t2 /t3 /t4; apply eq_sym; exact (lc_pt4_step_combine Q s1 s2 s3 s4 w1_0 w2_0 w3_0 w4_0 max_len b0 hQ hb0).
    by rewrite hcomb /t4; smt().
  wp; ecall (skip_dbl4_hoare res_0 s_inf s_bit w1 w2 w3 w4 s1 s2 s3 s4 (qtbl_zg qtbl0) b0 max_len Q hQ hzg_ne).
  by skip => /> &hr *; smt().
qed.

end section K1PubM3a1c.

section K1PubM3a2.

(* ============================================================================ *)
(* 1. Pure Helpers                                                              *)
(* ============================================================================ *)

lemma wnaf_zero_pad_props (w_pad w : W16.t Array132.t) (l max_len bound : int) :
  0 <= l <= max_len =>
  valid_wnaf_arr w l bound =>
  (forall j, 0 <= j < l => w_pad.[j] = w.[j]) =>
  (forall j, l <= j < max_len => w_pad.[j] = W16.zero) =>
  wnaf_slice w_pad 0 max_len = wnaf_slice w 0 l /\
  valid_wnaf_arr w_pad max_len bound /\
  (l = 0 => forall j, 0 <= j < max_len => w_pad.[j] = W16.zero).
proof.
  move=> [hl hlm] hval heq hz.
  split.
  - rewrite (wnaf_slice_pad0 w_pad 0 l max_len _) /=; first by split.
    + by move=> j hj; apply hz; smt().
    + by apply wnaf_slice_eq => j hj; apply heq; smt().
  split.
  - move=> j [hj1 hj2].
    case: (j < l) => hlt.
    + by rewrite heq 1:/#; apply hval; smt().
    + by left; apply hz; smt().
  - by move=> hl0 j [hj1 hj2]; apply hz; smt().
qed.

local lemma lc_signed_iff (s : W64.t) (k : int) :
  (s = W64.zero \/ s = W64.one) =>
  lc_signed s k = (if s <> W64.zero then -k else k).
proof.
  have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  by move=> [-> | ->]; rewrite /lc_signed /= ?h10.
qed.

local lemma qtbl_zg_of_slice (q : W64.t Array68.t) (z : W64.t Array4.t) :
  (forall m, 0 <= m < 4 => z.[m] = q.[64 + m]) =>
  arr4_fp z = qtbl_zg q.
proof.
  move=> h; rewrite /qtbl_zg; congr; apply Array4.ext_eq => m hm.
  by rewrite /qtbl_s Array4.initiE //= (h m hm).
qed.

local lemma arr12_hi_set4 (r r0 : W64.t Array12.t) (v : W64.t Array4.t) :
  (forall m, 0 <= m < 8 => r.[m] = r0.[m]) =>
  (forall m, 0 <= m < 4 => r.[8 + m] = v.[m]) =>
  arr12_x r = arr12_x r0 /\ arr12_y r = arr12_y r0 /\ arr12_z r = arr4_fp v.
proof.
  move=> hlo hhi.
  split; [rewrite /arr12_x; apply arr4_fp_eq => m hm; rewrite /arr12_lo !Array4.initiE //=; apply hlo; smt() |].
  split; [rewrite /arr12_y; apply arr4_fp_eq => m hm; rewrite /arr12_mid !Array4.initiE //=; apply hlo; smt() |].
  by rewrite /arr12_z; apply arr4_fp_eq => m hm; rewrite /arr12_hi !Array4.initiE //=; apply hhi; smt().
qed.

(* ============================================================================ *)
(* 2. Losslessness of verify_lc                                                 *)
(* ============================================================================ *)

local lemma pub_jac_dbl_n_true : hoare [ Secp256k1_point_pub.M.pub_jac_dbl_n : true ==> true ].
proof. by conseq pub_jac_dbl_n_ll. qed.

local lemma fp_mul_s_true : hoare [ Secp256k1_point_pub.M.fp_mul_s : true ==> true ].
proof. by conseq fp_mul_s_ll. qed.

local lemma add_g1_plain_true : hoare [ RefLC.add_g1_plain : true ==> true ].
proof. by conseq add_g1_plain_ll. qed.

local lemma add_g2_plain_true : hoare [ RefLC.add_g2_plain : true ==> true ].
proof. by conseq add_g2_plain_ll. qed.

local lemma add_g1_zsc_true : hoare [ RefLC.add_g1_zsc : true ==> true ].
proof. by conseq add_g1_zsc_ll. qed.

local lemma add_g2_zsc_true : hoare [ RefLC.add_g2_zsc : true ==> true ].
proof. by conseq add_g2_zsc_ll. qed.

local lemma add_q3_true : hoare [ RefLC.add_q3 : true ==> true ].
proof. by conseq add_q3_ll. qed.

local lemma add_q4_true : hoare [ RefLC.add_q4 : true ==> true ].
proof. by conseq add_q4_ll. qed.

lemma skip_dbl2_dec_hoare (bit0 : W64.t) :
  hoare [ RefLC.skip_dbl2 :
    s_bit = bit0 ==> res.`3 = W64.zero \/ W64.to_uint res.`2 < W64.to_uint bit0
  ].
proof.
  proc; seq 1 : (#pre /\ bit = bit0); first by wp; skip.
  if; last by wp; skip.
  seq 8 : (W64.to_uint bit < W64.to_uint bit0).
  - while (W64.to_uint bit < W64.to_uint bit0 /\ (W64.zero \ult l => l = bit)).
    + wp; skip => /> &hr hlt hle hc.
      have hlb : l{hr} = bit{hr} by exact (hle hc).
      have hpos : 0 < W64.to_uint bit{hr} by move: hc; rewrite hlb W64.ultE W64.to_uint0.
      have hsub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hpos; smt().
      by rewrite hsub; smt(W64.ultE W64.to_uint0).
    + wp; skip => &hr [[_ ->] h0b] /=.
      have hpos : 0 < W64.to_uint bit0 by rewrite W64.ultE W64.to_uint0 in h0b.
      have hsub : W64.to_uint (bit0 - W64.one) = W64.to_uint bit0 - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hpos; smt().
      by smt(W64.ultE W64.to_uint0).
  wp; seq 2 : (W64.to_uint s_bit < W64.to_uint bit0); first by wp; skip.
  by if; [call pub_jac_dbl_n_true; skip => /> | skip => />].
qed.

lemma skip_dbl4_dec_hoare (bit0 : W64.t) :
  hoare [ RefLC.skip_dbl4 :
    s_bit = bit0 ==> res.`3 = W64.zero \/ W64.to_uint res.`2 < W64.to_uint bit0
  ].
proof.
  proc; seq 1 : (#pre /\ bit = bit0); first by wp; skip.
  if; last by wp; skip.
  seq 12 : (W64.to_uint bit < W64.to_uint bit0).
  - while (W64.to_uint bit < W64.to_uint bit0 /\ (W64.zero \ult l => l = bit)).
    + wp; skip => /> &hr hlt hle hc.
      have hlb : l{hr} = bit{hr} by exact (hle hc).
      have hpos : 0 < W64.to_uint bit{hr} by move: hc; rewrite hlb W64.ultE W64.to_uint0.
      have hsub : W64.to_uint (bit{hr} - W64.one) = W64.to_uint bit{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hpos; smt().
      by rewrite hsub; smt(W64.ultE W64.to_uint0).
    + wp; skip => &hr [[_ ->] h0b] /=.
      have hpos : 0 < W64.to_uint bit0 by rewrite W64.ultE W64.to_uint0 in h0b.
      have hsub : W64.to_uint (bit0 - W64.one) = W64.to_uint bit0 - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hpos; smt().
      by smt(W64.ultE W64.to_uint0).
  wp; seq 2 : (W64.to_uint s_bit < W64.to_uint bit0); first by wp; skip.
  by if; [call pub_jac_dbl_n_true; skip => /> | skip => />].
qed.

lemma iter2_dec_hoare (bit0 : W64.t) :
  hoare [ RefLC.iter2 :
    s_bit = bit0 ==> res.`4 = W64.zero \/ W64.to_uint res.`3 < W64.to_uint bit0
  ].
proof.
  by proc; call (skip_dbl2_dec_hoare bit0); call add_g2_plain_true; call add_g1_plain_true; skip => />.
qed.

lemma iter4_dec_hoare (bit0 : W64.t) :
  hoare [ RefLC.iter4 :
    s_bit = bit0 ==> res.`4 = W64.zero \/ W64.to_uint res.`3 < W64.to_uint bit0
  ].
proof.
  by proc; call (skip_dbl4_dec_hoare bit0); call add_q4_true; call add_q3_true; call add_g2_zsc_true; call add_g1_zsc_true; skip => />.
qed.

lemma iter2_dec_phoare (bit0 : W64.t) :
  phoare [ RefLC.iter2 :
    s_bit = bit0 ==> res.`4 = W64.zero \/ W64.to_uint res.`3 < W64.to_uint bit0
  ] = 1%r.
proof. by conseq iter2_ll (iter2_dec_hoare bit0) => //. qed.

lemma iter4_dec_phoare (bit0 : W64.t) :
  phoare [ RefLC.iter4 :
    s_bit = bit0 ==> res.`4 = W64.zero \/ W64.to_uint res.`3 < W64.to_uint bit0
  ] = 1%r.
proof. by conseq iter4_ll (iter4_dec_hoare bit0) => //. qed.

local lemma phiq_step_idx_hoare (i0 : W64.t) :
  hoare [ RefLC.phiq_step : s_bit = i0 ==> res.`2 = i0 ].
proof.
  proc; wp; while (idx = i0); first by wp; skip.
  wp; call fp_mul_s_true; wp; while (s_bit = i0); [by wp; skip | by wp; skip].
qed.

local lemma phiq_step_idx_phoare (i0 : W64.t) :
  phoare [ RefLC.phiq_step : s_bit = i0 ==> res.`2 = i0 ] = 1%r.
proof. by conseq phiq_step_ll (phiq_step_idx_hoare i0) => //. qed.

local lemma pub_glv_split_fn_true :
  hoare [ Secp256k1_point_pub.M.pub_glv_split_fn : true ==> true ].
proof. by conseq pub_glv_split_fn_ll. qed.

local lemma pub_wnaf_true (tw0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_wnaf_encode_128 :
    two_w = tw0 /\ (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) ==> true ].
proof. by conseq (pub_wnaf_encode_128_ll_pre tw0). qed.

lemma verify_lc_ll : islossless RefLC.verify_lc.
proof.
  proc; wp.
  seq 79 : true 1%r 1%r 0%r _ (
    W64.to_uint s_l1 <= W64.to_uint max_len /\
    W64.to_uint s_l2 <= W64.to_uint max_len /\
    W64.to_uint s_l3 <= W64.to_uint max_len /\
    W64.to_uint s_l4 <= W64.to_uint max_len
  ) => //.
  - seq 70 : true.
    + wp.
      call (pub_wnaf_true (W64.of_int 32)); wp.
      call (pub_wnaf_true (W64.of_int 32)); wp.
      call pub_glv_split_fn_true; wp.
      call (pub_wnaf_true (W64.of_int 8192)); wp.
      call (pub_wnaf_true (W64.of_int 8192)); wp.
      call pub_glv_split_fn_true; wp.
      while true; first by wp; skip.
      wp; while true; first by wp; skip.
      by wp; skip.
    + by wp; skip => />; smt(W64.ultE W64.to_uint_cmp).
  - wp.
    call (pub_wnaf_encode_128_ll_pre (W64.of_int 32)); wp.
    call (pub_wnaf_encode_128_ll_pre (W64.of_int 32)); wp.
    call pub_glv_split_fn_ll; wp.
    call (pub_wnaf_encode_128_ll_pre (W64.of_int 8192)); wp.
    call (pub_wnaf_encode_128_ll_pre (W64.of_int 8192)); wp.
    call pub_glv_split_fn_ll; wp.
    while (0 <= j <= 8) (8 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  seq 26 : true 1%r 1%r 0%r _ (true) => //.
  - wp.
    while (W64.to_uint l <= W64.to_uint max_len) (W64.to_uint max_len - W64.to_uint l);
      first by move=> z; wp; skip => /> &hr *; smt(W64.ultE W64.to_uintD_small W64.to_uint1 W64.to_uint_cmp).
    wp; while (W64.to_uint l <= W64.to_uint max_len /\ W64.to_uint s_l4 <= W64.to_uint max_len) (W64.to_uint max_len - W64.to_uint l);
      first by move=> z; wp; skip => /> &hr *; smt(W64.ultE W64.to_uintD_small W64.to_uint1 W64.to_uint_cmp).
    wp; while (W64.to_uint l <= W64.to_uint max_len /\ W64.to_uint s_l3 <= W64.to_uint max_len /\ W64.to_uint s_l4 <= W64.to_uint max_len) (W64.to_uint max_len - W64.to_uint l);
      first by move=> z; wp; skip => /> &hr *; smt(W64.ultE W64.to_uintD_small W64.to_uint1 W64.to_uint_cmp).
    wp; while (W64.to_uint l <= W64.to_uint max_len /\ W64.to_uint s_l2 <= W64.to_uint max_len /\ W64.to_uint s_l3 <= W64.to_uint max_len /\ W64.to_uint s_l4 <= W64.to_uint max_len) (W64.to_uint max_len - W64.to_uint l);
      first by move=> z; wp; skip => /> &hr *; smt(W64.ultE W64.to_uintD_small W64.to_uint1 W64.to_uint_cmp).
    by wp; skip => />; smt(W64.ultE).
  if; last by skip.
  seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
  if.
  - while true (if bit = W64.zero then 0 else W64.to_uint s_bit + 1).
    + move=> z; exists* s_bit; elim* => b0; call (iter2_dec_phoare b0); skip => /> &hr hnz.
      move=> r [-> | hdec]; [smt(W64.to_uint_cmp) | smt(W64.to_uint_cmp)].
    by call iter2_ll; wp; skip => />; smt(W64.to_uint_cmp).
  - seq 4 : true 1%r 1%r 0%r _ (true) => //; first by wp; call pub_build_q_globalz_8_ll; wp; skip.
    if; last by skip.
    seq 2 : true 1%r 1%r 0%r _ (true) => //;
      first by while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() | by wp; skip; smt()].
    seq 2 : true 1%r 1%r 0%r _ (true) => //.
    + seq 1 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
      if; last by skip.
      while (s_bit = idx /\ W64.to_uint idx <= 32 /\ W64.to_uint idx %% 4 = 0) (32 - W64.to_uint idx).
      * move=> z; wp; exists* s_bit; elim* => i0; call (phiq_step_idx_phoare i0); skip => /> hle hmod hlt res1 ->.
        have hlt32 : W64.to_uint i0 < 32 by move: hlt; rewrite W64.ultE W64.of_uintK W64_mod /W.
        have hadd : W64.to_uint (i0 + W64.of_int 4) = W64.to_uint i0 + 4
          by rewrite W64.to_uintD_small W64.of_uintK W64_mod /W /=; clear -hlt32; smt(W64.to_uint_cmp).
        by rewrite hadd; smt(W64.ultE W64.to_uint_cmp).
      seq 6 : true 1%r 1%r 0%r _ (s_bit = W64.zero) => //; [by wp; skip | by wp; skip |].
      wp; call (phiq_step_idx_phoare W64.zero).
      have h4 : W64.to_uint (W64.zero + W64.of_int 4) = 4
        by rewrite W64.to_uintD_small; [rewrite W64.to_uint0 W64.of_uintK W64_mod /W | rewrite W64.to_uint0 W64.of_uintK W64_mod /W].
      have h32 : W64.to_uint (W64.of_int 32) = 32 by rewrite W64.of_uintK W64_mod /W.
      by skip => />; smt(W64.to_uint_cmp W64.ultE).
    seq 5 : true 1%r 1%r 0%r _ (true) => //.
    + while true (if bit = W64.zero then 0 else W64.to_uint s_bit + 1).
      * move=> z; exists* s_bit; elim* => b0; call (iter4_dec_phoare b0); skip => /> &hr hnz.
        move=> r [-> | hdec]; [smt(W64.to_uint_cmp) | smt(W64.to_uint_cmp)].
      by call iter4_ll; wp; skip => />; smt(W64.to_uint_cmp).
    seq 1 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
    if; last by skip.
    seq 2 : true 1%r 1%r 0%r _ (true) => //;
      first by while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() | by wp; skip; smt()].
    seq 1 : true 1%r 1%r 0%r _ (true) => //; first by call fp_mul_s_ll.
    by while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() | by wp; skip; smt()].
qed.

(* ============================================================================ *)
(* 3. Full Functional Correctness of verify_lc                                  *)
(* ============================================================================ *)

lemma verify_lc_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t)
                      (u1_0 u2_0 : W64.t Array4.t) (q_0 : W64.t Array8.t) (gtbl0 : W64.t) :
  hoare [ RefLC.verify_lc :
    Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ u2_p = u2_0 /\ q_p = q_0 /\ g_tbl = gtbl0 /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
    K1.on_curve (ECAff (arr8_x q_0) (arr8_y q_0))
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1)
                 (K1.ec_mul (val4_arr u2_0) (ECAff (arr8_x q_0) (arr8_y q_0))))
  ].
proof.
  proc.
  pose Q := ECAff (arr8_x q_0) (arr8_y q_0).
  (* Stage A: copy inputs, GLV splits, and 4 wNAF encodings *)
  seq 70 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
            K1.on_curve Q /\
            0 <= W64.to_uint s_l1 <= 129 /\ valid_wnaf_arr w1 (W64.to_uint s_l1) 4096 /\
            0 <= W64.to_uint s_l2 <= 129 /\ valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
            0 <= W64.to_uint s_l3 <= 129 /\ valid_wnaf_arr w3 (W64.to_uint s_l3) 16 /\
            0 <= W64.to_uint s_l4 <= 129 /\ valid_wnaf_arr w4 (W64.to_uint s_l4) 16 /\
            (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
            (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
            (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
            (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
            (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint s_l1)) +
             lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
            (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint s_l3)) +
             lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint s_l4)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
  - seq 33 : (Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ su2_loc = u2_0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
              valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
              0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
              K1.on_curve Q).
    + seq 31 : (Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ su2_loc = u2_0 /\ q_p = q_0 /\ s_gtbl = gtbl0 /\
                valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
                0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
                K1.on_curve Q).
      * while (0 <= j <= 4 /\ Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ u2_p = u2_0 /\ q_p = q_0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\ K1.on_curve Q /\
               (forall k, 0 <= k < j => su2_loc.[k] = u2_0.[k])).
        -- wp; skip => /> &hr hj0 hj4 hptr htbl hu1l hu1h hu2l hu2h hQ hcp hlt.
           by split; [smt() | move=> k hk1 hk2; rewrite Array4.get_setE; smt()].
        -- wp; skip => /> *; split; [by smt() | move=> j1 su1 hj1 [#] *; have -> : su1 = u2_0 by apply Array4.ext_eq => k hk; smt()]; by smt().
      * wp; while (0 <= j <= 8 /\ Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ su2_loc = u2_0 /\ q_p = q_0 /\ s_gtbl = gtbl0 /\
                   valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
                   0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\ K1.on_curve Q /\
                   (forall k, 0 <= k < j => sq_copy.[k] = q_0.[k])).
        -- wp; skip => /> &hr hj0 hj8 hptr htbl hu1l hu1h hu2l hu2h hQ hcp hlt.
           by split; [smt() | move=> k hk1 hk2; rewrite Array8.get_setE; smt()].
        -- wp; skip => /> *; split; [by smt() | move=> j1 sq1 hj1 [#] *; have -> : sq1 = q_0 by apply Array8.ext_eq => k hk; smt()]; by smt().
    seq 18 : (Glob.mem = m0 /\ res_0 = r0 /\ su2_loc = u2_0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
              valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
              0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
              K1.on_curve Q /\
              0 <= W64.to_uint s_l1 <= 129 /\ valid_wnaf_arr w1 (W64.to_uint s_l1) 4096 /\
              0 <= W64.to_uint s_l2 <= 129 /\ valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
              (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
              (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
              (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint s_l1)) +
               lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0).
    + seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ su2_loc = u2_0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
               K1.on_curve Q /\
               (pglv.[0] = W64.zero \/ pglv.[0] = W64.one) /\
               (pglv.[3] = W64.zero \/ pglv.[3] = W64.one) /\
               ((if pglv.[0] <> W64.zero then -val2 pglv.[1] pglv.[2] else val2 pglv.[1] pglv.[2]) +
                (if pglv.[3] <> W64.zero then -val2 pglv.[4] pglv.[5] else val2 pglv.[4] pglv.[5]) * K1_LAM_val) %% N_K1_val = val4_arr u1_0).
      * by wp; ecall (pub_glv_split_fn_hoare pglv u1_p); wp; skip => /> *.
      seq 7 : (Glob.mem = m0 /\ res_0 = r0 /\ su2_loc = u2_0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
               K1.on_curve Q /\
               (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
               (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
               0 <= W64.to_uint l <= 129 /\ valid_wnaf_arr pw (W64.to_uint l) 4096 /\
               ((if s_neg1 <> W64.zero then -(wnaf_slice pw 0 (W64.to_uint l)) else wnaf_slice pw 0 (W64.to_uint l)) +
                (if s_neg2 <> W64.zero then -val2 pglv.[4] pglv.[5] else val2 pglv.[4] pglv.[5]) * K1_LAM_val) %% N_K1_val = val4_arr u1_0).
      * ecall (pub_wnaf_encode_128_hoare pw k0 k1 tw); wp; skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hs1 hs2 hcong res1 [#] hl1 hl2 hw1 hwn1.
        have h4096 : exp 2 ((if W64.of_int 8192 = W64.of_int 8192 then 13 else 5) - 1) = 4096
          by have -> : (W64.of_int 8192 = W64.of_int 8192) = true by done; rewrite /= (_ : 12 = 4 + (4 + 4)) // !exprD_nneg // pow2_4.
        rewrite hw1; do ?split; try done; by move=> j hj; move: (hwn1 j hj); rewrite h4096.
      wp; ecall (pub_wnaf_encode_128_hoare pw k0 k1 tw); wp; skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hs1 hs2 hl1 hl2 hwn1 hcong res1 [#] hl3 hl4 hw2 hwn2.
      have h4096 : exp 2 ((if W64.of_int 8192 = W64.of_int 8192 then 13 else 5) - 1) = 4096
        by have -> : (W64.of_int 8192 = W64.of_int 8192) = true by done; rewrite /= (_ : 12 = 4 + (4 + 4)) // !exprD_nneg // pow2_4.
      rewrite (lc_signed_iff _ _ hs1) (lc_signed_iff _ _ hs2) hw2;
        do ?split; try done; by move=> j hj; move: (hwn2 j hj); rewrite h4096.
    seq 3 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             0 <= W64.to_uint s_l1 <= 129 /\ valid_wnaf_arr w1 (W64.to_uint s_l1) 4096 /\
             0 <= W64.to_uint s_l2 <= 129 /\ valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint s_l1)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (pglv.[0] = W64.zero \/ pglv.[0] = W64.one) /\
             (pglv.[3] = W64.zero \/ pglv.[3] = W64.one) /\
             ((if pglv.[0] <> W64.zero then -val2 pglv.[1] pglv.[2] else val2 pglv.[1] pglv.[2]) +
              (if pglv.[3] <> W64.zero then -val2 pglv.[4] pglv.[5] else val2 pglv.[4] pglv.[5]) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
    + by wp; ecall (pub_glv_split_fn_hoare pglv pu_tmp); wp; skip => /> *.
    seq 7 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             0 <= W64.to_uint s_l1 <= 129 /\ valid_wnaf_arr w1 (W64.to_uint s_l1) 4096 /\
             0 <= W64.to_uint s_l2 <= 129 /\ valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint s_l1)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             0 <= W64.to_uint l <= 129 /\ valid_wnaf_arr pw (W64.to_uint l) 16 /\
             ((if s_neg3 <> W64.zero then -(wnaf_slice pw 0 (W64.to_uint l)) else wnaf_slice pw 0 (W64.to_uint l)) +
              (if s_neg4 <> W64.zero then -val2 pglv.[4] pglv.[5] else val2 pglv.[4] pglv.[5]) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
    + ecall (pub_wnaf_encode_128_hoare pw k0 k1 tw); wp; skip => /> &hr *.
      have h32ne : (W64.of_int 32 = W64.of_int 8192) = false
        by rewrite W64.to_uint_eq !W64.of_uintK W64_mod /W.
      have h16 : exp 2 ((if W64.of_int 32 = W64.of_int 8192 then 13 else 5) - 1) = 16
        by rewrite h32ne /=; smt(pow2_4).
      split; [by rewrite /valid_wnaf_arr -h16 | by smt()].
    wp; ecall (pub_wnaf_encode_128_hoare pw k0 k1 tw); wp; skip => /> &hr *.
    have h32ne : (W64.of_int 32 = W64.of_int 8192) = false
      by rewrite W64.to_uint_eq !W64.of_uintK W64_mod /W.
    have h16 : exp 2 ((if W64.of_int 32 = W64.of_int 8192 then 13 else 5) - 1) = 16
      by rewrite h32ne /=; smt(pow2_4).
    do ?split; try done.
    - by rewrite /valid_wnaf_arr -h16.
    by rewrite ?(lc_signed_iff s_neg3{hr} _ _) // ?(lc_signed_iff s_neg4{hr} _ _) //;
      smt(lc_signed_iff).
  (* Stage B: max_len, 4 zero-padding loops, init z_global/res_0/s_inf *)
  seq 9 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
           K1.on_curve Q /\
           0 <= W64.to_uint s_l1 <= W64.to_uint max_len /\
           0 <= W64.to_uint s_l2 <= W64.to_uint max_len /\
           0 <= W64.to_uint s_l3 <= W64.to_uint max_len /\
           0 <= W64.to_uint s_l4 <= W64.to_uint max_len /\
           0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\ z16 = W16.zero /\
           (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
           valid_wnaf_arr w1 (W64.to_uint s_l1) 4096 /\
           valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
           valid_wnaf_arr w3 (W64.to_uint s_l3) 16 /\
           valid_wnaf_arr w4 (W64.to_uint s_l4) 16 /\
           (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
           (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
           (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
           (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
           (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint s_l1)) +
            lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
           (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint s_l3)) +
            lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint s_l4)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
  - by wp; skip => /> &hr *; smt(W64.ultE W64.to_uint_eq W64.to_uint0).
  seq 8 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
           K1.on_curve Q /\
           0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
           (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
           valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
           valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
           valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
           valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
           (s_l3 = W64.zero => wnaf_slice w3 0 (W64.to_uint max_len) = 0) /\
           (s_l4 = W64.zero => forall j, 0 <= j < W64.to_uint max_len => w4.[j] = W16.zero) /\
           (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
           (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
           (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
           (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
           (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
            lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
           (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
            lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
  - seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             0 <= W64.to_uint s_l2 <= W64.to_uint max_len /\
             0 <= W64.to_uint s_l3 <= W64.to_uint max_len /\
             0 <= W64.to_uint s_l4 <= W64.to_uint max_len /\
             0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\ z16 = W16.zero /\
             (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint s_l2) 4096 /\
             valid_wnaf_arr w3 (W64.to_uint s_l3) 16 /\
             valid_wnaf_arr w4 (W64.to_uint s_l4) 16 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint s_l2)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint s_l3)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint s_l4)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
    + exists* w1; elim* => w1_pre.
      while (W64.to_uint s_l1 <= W64.to_uint l /\ W64.to_uint l <= W64.to_uint max_len /\
             W64.to_uint max_len <= 129 /\ z16 = W16.zero /\
             (forall j, 0 <= j < W64.to_uint s_l1 => w1.[j] = w1_pre.[j]) /\
             (forall j, W64.to_uint s_l1 <= j < W64.to_uint l => w1.[j] = W16.zero) /\
             valid_wnaf_arr w1_pre (W64.to_uint s_l1) 4096).
      * wp; skip => /> &hr h1 h2 hmax h0pre hz hwn hlt.
        have hlt_u : W64.to_uint l{hr} < W64.to_uint max_len{hr} by rewrite -W64.ultE.
        have hadd : W64.to_uint (l{hr} + W64.one) = W64.to_uint l{hr} + 1
          by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hlt_u hmax; smt(W64.to_uint_cmp).
        rewrite hadd; split; first by clear -h1 hlt_u; smt().
        split; first by clear -hlt_u; smt().
        by split; [move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp) | move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp)].
      * wp; skip => /> &hr *.
        split; first by do ?(split => //); move=> j hj1 hj2; clear -hj1 hj2; smt().
        move=> l_f w1_f hdone hf1 hf2 hfeq hfz.
        have hlmax : W64.to_uint l_f = W64.to_uint max_len{hr} by move: hdone; rewrite W64.ultE; clear -hf2; smt().
        have hfz' : forall j, W64.to_uint s_l1{hr} <= j < W64.to_uint max_len{hr} => w1_f.[j] = W16.zero
          by move=> j hj; apply hfz; rewrite hlmax.
        have [hslice [hvalid _]] :
          wnaf_slice w1_f 0 (W64.to_uint max_len{hr}) = wnaf_slice w1_pre 0 (W64.to_uint s_l1{hr}) /\
          valid_wnaf_arr w1_f (W64.to_uint max_len{hr}) 4096 /\
          (W64.to_uint s_l1{hr} = 0 => forall j, 0 <= j < W64.to_uint max_len{hr} => w1_f.[j] = W16.zero)
          by apply (wnaf_zero_pad_props w1_f w1_pre (W64.to_uint s_l1{hr}) (W64.to_uint max_len{hr}) 4096); [split => // | done | exact hfeq | exact hfz'].
        by rewrite hslice; split; [exact hvalid | done].
    seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             0 <= W64.to_uint s_l3 <= W64.to_uint max_len /\
             0 <= W64.to_uint s_l4 <= W64.to_uint max_len /\
             0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\ z16 = W16.zero /\
             (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w3 (W64.to_uint s_l3) 16 /\
             valid_wnaf_arr w4 (W64.to_uint s_l4) 16 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint s_l3)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint s_l4)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
    + exists* w2; elim* => w2_pre.
      while (W64.to_uint s_l2 <= W64.to_uint l /\ W64.to_uint l <= W64.to_uint max_len /\
             W64.to_uint max_len <= 129 /\ z16 = W16.zero /\
             (forall j, 0 <= j < W64.to_uint s_l2 => w2.[j] = w2_pre.[j]) /\
             (forall j, W64.to_uint s_l2 <= j < W64.to_uint l => w2.[j] = W16.zero) /\
             valid_wnaf_arr w2_pre (W64.to_uint s_l2) 4096).
      * wp; skip => /> &hr h1 h2 hmax h0pre hz hwn hlt.
        have hlt_u : W64.to_uint l{hr} < W64.to_uint max_len{hr} by rewrite -W64.ultE.
        have hadd : W64.to_uint (l{hr} + W64.one) = W64.to_uint l{hr} + 1
          by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hlt_u hmax; smt(W64.to_uint_cmp).
        rewrite hadd; split; first by clear -h1 hlt_u; smt().
        split; first by clear -hlt_u; smt().
        by split; [move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp) | move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp)].
      * wp; skip => /> &hr *.
        split; first by do ?(split => //); move=> j hj1 hj2; clear -hj1 hj2; smt().
        move=> l_f w2_f hdone hf1 hf2 hfeq hfz.
        have hlmax : W64.to_uint l_f = W64.to_uint max_len{hr} by move: hdone; rewrite W64.ultE; clear -hf2; smt().
        have hfz' : forall j, W64.to_uint s_l2{hr} <= j < W64.to_uint max_len{hr} => w2_f.[j] = W16.zero
          by move=> j hj; apply hfz; rewrite hlmax.
        have [hslice [hvalid _]] :
          wnaf_slice w2_f 0 (W64.to_uint max_len{hr}) = wnaf_slice w2_pre 0 (W64.to_uint s_l2{hr}) /\
          valid_wnaf_arr w2_f (W64.to_uint max_len{hr}) 4096 /\
          (W64.to_uint s_l2{hr} = 0 => forall j, 0 <= j < W64.to_uint max_len{hr} => w2_f.[j] = W16.zero)
          by apply (wnaf_zero_pad_props w2_f w2_pre (W64.to_uint s_l2{hr}) (W64.to_uint max_len{hr}) 4096); [split => // | done | exact hfeq | exact hfz'].
        by rewrite hslice; split; [exact hvalid | done].
    seq 2 : (Glob.mem = m0 /\ res_0 = r0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             0 <= W64.to_uint s_l4 <= W64.to_uint max_len /\
             0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\ z16 = W16.zero /\
             (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
             valid_wnaf_arr w4 (W64.to_uint s_l4) 16 /\
             (s_l3 = W64.zero => wnaf_slice w3 0 (W64.to_uint max_len) = 0) /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint s_l4)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0).
    + exists* w3; elim* => w3_pre.
      while (W64.to_uint s_l3 <= W64.to_uint l /\ W64.to_uint l <= W64.to_uint max_len /\
             W64.to_uint max_len <= 129 /\ z16 = W16.zero /\
             (forall j, 0 <= j < W64.to_uint s_l3 => w3.[j] = w3_pre.[j]) /\
             (forall j, W64.to_uint s_l3 <= j < W64.to_uint l => w3.[j] = W16.zero) /\
             valid_wnaf_arr w3_pre (W64.to_uint s_l3) 16).
      * wp; skip => /> &hr h1 h2 hmax h0pre hz hwn hlt.
        have hlt_u : W64.to_uint l{hr} < W64.to_uint max_len{hr} by rewrite -W64.ultE.
        have hadd : W64.to_uint (l{hr} + W64.one) = W64.to_uint l{hr} + 1
          by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hlt_u hmax; smt(W64.to_uint_cmp).
        rewrite hadd; split; first by clear -h1 hlt_u; smt().
        split; first by clear -hlt_u; smt().
        by split; [move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp) | move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp)].
      * wp; skip => /> &hr *.
        split; first by do ?(split => //); move=> j hj1 hj2; clear -hj1 hj2; smt().
        move=> l_f w3_f hdone hf1 hf2 hfeq hfz.
        have hlmax : W64.to_uint l_f = W64.to_uint max_len{hr} by move: hdone; rewrite W64.ultE; clear -hf2; smt().
        have hfz' : forall j, W64.to_uint s_l3{hr} <= j < W64.to_uint max_len{hr} => w3_f.[j] = W16.zero
          by move=> j hj; apply hfz; rewrite hlmax.
        have [hslice [hvalid _]] :
          wnaf_slice w3_f 0 (W64.to_uint max_len{hr}) = wnaf_slice w3_pre 0 (W64.to_uint s_l3{hr}) /\
          valid_wnaf_arr w3_f (W64.to_uint max_len{hr}) 16 /\
          (W64.to_uint s_l3{hr} = 0 => forall j, 0 <= j < W64.to_uint max_len{hr} => w3_f.[j] = W16.zero)
          by apply (wnaf_zero_pad_props w3_f w3_pre (W64.to_uint s_l3{hr}) (W64.to_uint max_len{hr}) 16); [split => // | done | exact hfeq | exact hfz'].
        have hz0 : s_l3{hr} = W64.zero => wnaf_slice w3_f 0 (W64.to_uint max_len{hr}) = 0
          by move=> h0; rewrite hslice h0 W64.to_uint0 wnaf_slice0.
        by do ?split; try done; rewrite hslice.
    + exists* w4; elim* => w4_pre.
      while (W64.to_uint s_l4 <= W64.to_uint l /\ W64.to_uint l <= W64.to_uint max_len /\
             W64.to_uint max_len <= 129 /\ z16 = W16.zero /\
             (forall j, 0 <= j < W64.to_uint s_l4 => w4.[j] = w4_pre.[j]) /\
             (forall j, W64.to_uint s_l4 <= j < W64.to_uint l => w4.[j] = W16.zero) /\
             valid_wnaf_arr w4_pre (W64.to_uint s_l4) 16).
      * wp; skip => /> &hr h1 h2 hmax h0pre hz hwn hlt.
        have hlt_u : W64.to_uint l{hr} < W64.to_uint max_len{hr} by rewrite -W64.ultE.
        have hadd : W64.to_uint (l{hr} + W64.one) = W64.to_uint l{hr} + 1
          by rewrite W64.to_uintD_small W64.to_uint1 /=; clear -hlt_u hmax; smt(W64.to_uint_cmp).
        rewrite hadd; split; first by clear -h1 hlt_u; smt().
        split; first by clear -hlt_u; smt().
        by split; [move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp) | move=> j hj1 hj2; rewrite Array132.get_setE; smt(W64.to_uint_cmp)].
      * wp; skip => /> &hr *.
        split; first by do ?(split => //); move=> j hj1 hj2; clear -hj1 hj2; smt().
        move=> l_f w4_f hdone hf1 hf2 hfeq hfz.
        have hlmax : W64.to_uint l_f = W64.to_uint max_len{hr} by move: hdone; rewrite W64.ultE; clear -hf2; smt().
        have hfz' : forall j, W64.to_uint s_l4{hr} <= j < W64.to_uint max_len{hr} => w4_f.[j] = W16.zero
          by move=> j hj; apply hfz; rewrite hlmax.
        have [hslice [hvalid hzer]] :
          wnaf_slice w4_f 0 (W64.to_uint max_len{hr}) = wnaf_slice w4_pre 0 (W64.to_uint s_l4{hr}) /\
          valid_wnaf_arr w4_f (W64.to_uint max_len{hr}) 16 /\
          (W64.to_uint s_l4{hr} = 0 => forall j, 0 <= j < W64.to_uint max_len{hr} => w4_f.[j] = W16.zero)
          by apply (wnaf_zero_pad_props w4_f w4_pre (W64.to_uint s_l4{hr}) (W64.to_uint max_len{hr}) 16); [split => // | done | exact hfeq | exact hfz'].
        split; first exact hvalid.
        split; first by move=> h0 j hj1 hj2; apply hzer; [rewrite h0 W64.to_uint0 | split].
        by rewrite hslice.
  seq 18 : (Glob.mem = m0 /\ sq_copy = q_0 /\ s_gtbl = gtbl0 /\
            valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
            0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
            K1.on_curve Q /\
            0 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
            (W64.to_uint max_len = 0 => s_l1 = W64.zero /\ s_l2 = W64.zero /\ s_l3 = W64.zero /\ s_l4 = W64.zero) /\
            valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
            valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
            valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
            valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
            (s_l3 = W64.zero => wnaf_slice w3 0 (W64.to_uint max_len) = 0) /\
            (s_l4 = W64.zero => forall j, 0 <= j < W64.to_uint max_len => w4.[j] = W16.zero) /\
            (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
            (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
            (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
            (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
            (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
             lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
            (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
             lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
            arr4_fp z_global = K1.Fp.one /\ s_inf = W64.one /\
            lc_acc_inv res_0 s_inf K1.Fp.one ECInf).
  - wp; skip => /> &hr *.
    have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    by rewrite /lc_acc_inv h10 /=; smt().
  (* Stage C: main dispatch max_len = 0 vs 2-stream vs 4-stream *)
  seq 1 : (Glob.mem = m0 /\
           lc_acc_inv res_0 s_inf K1.Fp.one
             (K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1)
                        (K1.ec_mul (val4_arr u2_0) Q))); last by wp; skip.
  if; last first.
  - skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hmax1 hmax2 hm0 hwn1 hwn2 hwn3 hwn4 hz3 hz4 hs1 hs2 hs3 hs4 hc1 hc2 hzg hacc hnlt.
    have hml0 : W64.to_uint max_len{hr} = 0 by move: hnlt; rewrite W64.ultE W64.to_uint0; clear -hmax1; smt().
    have [hsl1 [hsl2 [hsl3 hsl4]]] := hm0 hml0.
    have -> : val4_arr u1_0 = 0
      by rewrite -hc1 hml0 !wnaf_slice0 // /lc_signed /=; smt(mod0z).
    have -> : val4_arr u2_0 = 0
      by rewrite -hc2 hml0 !wnaf_slice0 // /lc_signed /=; smt(mod0z).
    by rewrite !K1.ec_mul_0 K1.ec_add_0l.
  seq 2 : (#pre /\ l = (s_l3 `|` s_l4)); first by wp; skip.
  if.
  - (* 2-stream branch *)
    seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             1 <= W64.to_uint max_len <= 129 /\
             0 <= W64.to_uint s_bit < W64.to_uint max_len /\
             s_bit = W64.of_int (W64.to_uint max_len - 1) /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             val4_arr u2_0 = 0 /\
             arr4_fp z_global = K1.Fp.one /\
             lc_acc_inv res_0 s_inf K1.Fp.one
               (K1.ec_mul 2 (lc_pt2 s_neg1 s_neg2 w1 w2 (W64.to_uint max_len) (W64.to_uint s_bit + 1)))).
    + wp; skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hmax1 hmax2 hm0 hwn1 hwn2 hwn3 hwn4 hz3 hz4 hs1 hs2 hs3 hs4 hc1 hc2 hzg hacc hlt0 hor0.
      have hml_pos : 1 <= W64.to_uint max_len{hr} by move: hlt0; rewrite W64.ultE W64.to_uint0; smt().
      have [hl3_0 hl4_0] : s_l3{hr} = W64.zero /\ s_l4{hr} = W64.zero by rewrite -orw2_zero_iff.
      have hw3_0 : wnaf_slice w3{hr} 0 (W64.to_uint max_len{hr}) = 0 by exact (hz3 hl3_0).
      have hw4_pz : forall j, 0 + 0 <= j < 0 + W64.to_uint max_len{hr} => w4{hr}.[j] = W16.zero
        by clear -hz4 hl4_0; smt().
      have hlen_bd : 0 <= 0 <= W64.to_uint max_len{hr}
        by clear -hml_pos; smt().
      have hw4_0 : wnaf_slice w4{hr} 0 (W64.to_uint max_len{hr}) = 0
        by rewrite (wnaf_slice_pad0 w4{hr} 0 0 (W64.to_uint max_len{hr}) hlen_bd hw4_pz) wnaf_slice0.
      have hu2_0 : val4_arr u2_0 = 0 by rewrite -hc2 hw3_0 hw4_0 /lc_signed /=; smt(mod0z).
      have hbm1 : W64.to_uint (max_len{hr} - W64.one) = W64.to_uint max_len{hr} - 1
        by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hml_pos; smt().
      have hof : max_len{hr} - W64.one = W64.of_int (W64.to_uint max_len{hr} - 1)
        by apply W64.to_uint_eq; rewrite hbm1 W64.of_uintK W64_mod /W /=; clear -hml_pos hmax2; smt().
      rewrite hbm1 (_ : W64.to_uint max_len{hr} - 1 + 1 = W64.to_uint max_len{hr}) 1:/# lc_pt2_empty K1.ec_mul_inf.
      by do ?(split => //); smt().
    exists* s_neg1, s_neg2, w1, w2, max_len, z_global; elim* => s1_0 s2_0 w1_0 w2_0 ml_w zg_0.
    pose ml := W64.to_uint ml_w.
    while (Glob.mem = m0 /\ w1 = w1_0 /\ w2 = w2_0 /\
           s_neg1 = s1_0 /\ s_neg2 = s2_0 /\ s_gtbl = gtbl0 /\ z_global = zg_0 /\
           valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
           0 <= val4_arr u1_0 < N_K1_val /\ val4_arr u2_0 = 0 /\ K1.on_curve Q /\
           1 <= ml <= 129 /\
           valid_wnaf_arr w1_0 ml 4096 /\ valid_wnaf_arr w2_0 ml 4096 /\
           (s1_0 = W64.zero \/ s1_0 = W64.one) /\ (s2_0 = W64.zero \/ s2_0 = W64.one) /\
           (lc_signed s1_0 (wnaf_slice w1_0 0 ml) + lc_signed s2_0 (wnaf_slice w2_0 0 ml) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
           arr4_fp zg_0 = K1.Fp.one /\
           (bit = W64.zero \/ bit = W64.one) /\
           (if bit = W64.zero then
              lc_acc_inv res_0 s_inf K1.Fp.one (lc_pt2 s1_0 s2_0 w1_0 w2_0 ml 0)
            else
              0 <= W64.to_uint s_bit < ml /\
              lc_acc_inv res_0 s_inf K1.Fp.one
                (K1.ec_mul 2 (lc_pt2 s1_0 s2_0 w1_0 w2_0 ml (W64.to_uint s_bit + 1))))).
    + exists* res_0, s_inf, s_bit, ag1, ag2, pt_buf; elim* => rr ii bb a1 a2 pb.
      ecall (iter2_hoare m0 rr ii bb w1_0 w2_0 s1_0 s2_0 gtbl0 zg_0 a1 a2 pb (W64.to_uint bb) ml).
      skip => /> &hr hptr htbl hu1l hu1h hu2 hQ hml1 hml2 hwn1 hwn2 hs1 hs2 hc1 hzg hbit_c hinv hnz.
      have hbit1 : bit{hr} = W64.one by clear -hbit_c hnz; smt().
      have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
      move: hinv; rewrite hbit1 h10 /= => hinv'.
      have hw_eq : bb = W64.of_int (W64.to_uint bb) by rewrite W64.to_uintK.
      split; first by move: hinv' => [#] *; do ?(split => //).
      by move=> *; rewrite -/ml; smt().
    + exists* res_0, s_inf, s_bit, ag1, ag2, pt_buf; elim* => rr ii bb a1 a2 pb.
      ecall (iter2_hoare m0 rr ii bb w1_0 w2_0 s1_0 s2_0 gtbl0 zg_0 a1 a2 pb (W64.to_uint bb) ml).
      skip => /> &hr *.
      have hfin : lc_pt2 s1_0 s2_0 w1_0 w2_0 ml 0 =
        K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1) (K1.ec_mul (val4_arr u2_0) Q)
        by apply (lc_final2_eq_target Q (val4_arr u1_0) (val4_arr u2_0) s1_0 s2_0 ml w1_0 w2_0); smt().
      split; first by smt().
      by move=> *; rewrite -hfin -/ml; smt().
  - (* 4-stream branch *)
    seq 4 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
             valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
             (s_l4 = W64.zero => forall j, 0 <= j < W64.to_uint max_len => w4.[j] = W16.zero) /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
             s_inf = W64.one /\ lc_acc_inv res_0 s_inf K1.Fp.one ECInf /\
             ok = W64.one /\ qtbl_zg qtbl <> K1.Fp.zero /\
             forall k, 0 <= k < 8 =>
               k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q).
    + wp; ecall (pub_build_q_globalz_8_fp_hoare pqtbl pq0); wp; skip => /> &hr *.
      have hml_pos : 1 <= W64.to_uint max_len{hr} by smt(W64.ultE W64.to_uint0).
      by rewrite -/Q; smt().
    if; last by skip => /> &hr *; smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0).
    seq 4 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
             K1.on_curve Q /\
             1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
             valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
             valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
             valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
             s_inf = W64.one /\ lc_acc_inv res_0 s_inf (arr4_fp z_global) ECInf /\
             qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
             (forall k, 0 <= k < 8 =>
               k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q) /\
             ((exists j, 0 <= j < W64.to_uint max_len /\ w4.[j] <> W16.zero) =>
              forall k, 0 <= k < 8 =>
                k1_jac_to_pt (phiq_x_fp phiq_x k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q)).
    + seq 2 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
               K1.on_curve Q /\
               1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
               valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
               valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
               (s_l4 = W64.zero => forall j, 0 <= j < W64.to_uint max_len => w4.[j] = W16.zero) /\
               (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
               (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
               (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
               (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
               (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
                lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
               (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
                lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
               s_inf = W64.one /\ lc_acc_inv res_0 s_inf (arr4_fp z_global) ECInf /\
               qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
               forall k, 0 <= k < 8 =>
                 k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q).
      * while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
               K1.on_curve Q /\
               1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
               valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
               valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
               (s_l4 = W64.zero => forall m, 0 <= m < W64.to_uint max_len => w4.[m] = W16.zero) /\
               (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
               (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
               (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
               (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
               (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
                lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
               (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
                lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
               s_inf = W64.one /\ qtbl_zg qtbl <> K1.Fp.zero /\
               (forall k, 0 <= k < 8 =>
                 k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q) /\
               forall m, 0 <= m < j => z_global.[m] = qtbl.[64 + m]).
        -- wp; skip => /> &hr *.
           by split; [smt() | move=> m hm1 hm2; rewrite Array4.get_setE; smt()].
        -- wp; skip => /> &hr *; split; [by smt() |].
           move=> j1 zg1 hdone *.
           have hzg_eq : arr4_fp zg1 = qtbl_zg qtbl{hr} by apply qtbl_zg_of_slice => m hm; smt().
           have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
           by rewrite hzg_eq /lc_acc_inv h10 /=; smt().
      * seq 1 : (#pre /\ l = s_l4); first by wp; skip.
        if; last first.
        -- skip => /> &hr *.
           by smt().
        -- seq 9 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
                    0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
                    K1.on_curve Q /\
                    1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
                    valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
                    valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
                    valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
                    valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
                    (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
                    (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
                    (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
                    (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
                    (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
                     lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
                    (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
                     lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
                    s_inf = W64.one /\ lc_acc_inv res_0 s_inf (arr4_fp z_global) ECInf /\
                    qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
                    (forall k, 0 <= k < 8 =>
                      k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q) /\
                    arr4_fp sbeta = k1_beta /\ idx = W64.of_int 4 /\ s_bit = idx /\
                    forall j, 0 <= j < 1 =>
                      k1_jac_to_pt (phiq_x_fp phiq_x j) (qtbl_y qtbl j) (qtbl_zg qtbl) = K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q).
           ++ wp; ecall (phiq_step_hoare phiq_x qtbl sbeta 0 Q aphi); wp; skip => /> &hr *.
              have /= hsbeta := sbeta_fp_eq sbeta{hr}.
              have h4eq : W64.of_int 0 + W64.of_int 4 = W64.of_int 4
                by apply W64.to_uint_eq; rewrite W64.to_uintD_small !W64.of_uintK !W64_mod /W /=.
              by rewrite hsbeta ?h4eq; smt().
           ++ while (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                     valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
                     0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
                     K1.on_curve Q /\
                     1 <= W64.to_uint max_len <= 129 /\ s_max = max_len /\
                     valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
                     valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
                     valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
                     valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
                     (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
                     (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
                     (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
                     (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
                     (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
                      lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
                     (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
                      lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
                     s_inf = W64.one /\ lc_acc_inv res_0 s_inf (arr4_fp z_global) ECInf /\
                     qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
                     (forall k, 0 <= k < 8 =>
                       k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q) /\
                     arr4_fp sbeta = k1_beta /\ 4 <= W64.to_uint idx <= 32 /\ W64.to_uint idx %% 4 = 0 /\ s_bit = idx /\
                     forall j, 0 <= j < W64.to_uint idx %/ 4 =>
                       k1_jac_to_pt (phiq_x_fp phiq_x j) (qtbl_y qtbl j) (qtbl_zg qtbl) = K1.ec_mul ((2 * j + 1) * K1_LAM_val) Q).
              ** wp; ecall (phiq_step_hoare phiq_x qtbl sbeta (W64.to_uint idx %/ 4) Q aphi); skip => /> &hr *.
                 have h32u : W64.to_uint (W64.of_int 32) = 32 by rewrite W64.of_uintK W64_mod /W.
                 have hidx_lt : W64.to_uint idx{hr} < 32 by smt(W64.ultE).
                 have hk_bd : 0 <= W64.to_uint idx{hr} %/ 4 < 8 by smt().
                 have h4k : idx{hr} = W64.of_int (4 * (W64.to_uint idx{hr} %/ 4))
                   by apply W64.to_uint_eq; rewrite W64.of_uintK W64_mod /W /=; smt().
                 have hadd4 : W64.to_uint (W64.of_int (4 * (W64.to_uint idx{hr} %/ 4)) + W64.of_int 4) = W64.to_uint idx{hr} + 4
                   by rewrite -h4k W64.to_uintD_small W64.of_uintK W64_mod /W /=; smt(W64.to_uint_cmp).
                 split; [by rewrite -h4k; smt() | move=> *; smt()].
              ** skip => /> &hr *.
                 have h32u : W64.to_uint (W64.of_int 32) = 32 by rewrite W64.of_uintK W64_mod /W.
                 by smt(W64.ultE).
    seq 5 : (Glob.mem = m0 /\ K1.on_curve Q /\
             (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
             (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
             (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
             (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
             (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
              lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
              lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
             qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
             lc_acc_inv res_0 s_inf (arr4_fp z_global)
               (lc_pt4 Q s_neg1 s_neg2 s_neg3 s_neg4 w1 w2 w3 w4 (W64.to_uint max_len) 0)).
    + seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
               valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
               0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
               K1.on_curve Q /\
               1 <= W64.to_uint max_len <= 129 /\
               0 <= W64.to_uint s_bit < W64.to_uint max_len /\
               s_bit = W64.of_int (W64.to_uint max_len - 1) /\
               valid_wnaf_arr w1 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w2 (W64.to_uint max_len) 4096 /\
               valid_wnaf_arr w3 (W64.to_uint max_len) 16 /\
               valid_wnaf_arr w4 (W64.to_uint max_len) 16 /\
               (s_neg1 = W64.zero \/ s_neg1 = W64.one) /\
               (s_neg2 = W64.zero \/ s_neg2 = W64.one) /\
               (s_neg3 = W64.zero \/ s_neg3 = W64.one) /\
               (s_neg4 = W64.zero \/ s_neg4 = W64.one) /\
               (lc_signed s_neg1 (wnaf_slice w1 0 (W64.to_uint max_len)) +
                lc_signed s_neg2 (wnaf_slice w2 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
               (lc_signed s_neg3 (wnaf_slice w3 0 (W64.to_uint max_len)) +
                lc_signed s_neg4 (wnaf_slice w4 0 (W64.to_uint max_len)) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
               qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
               (forall k, 0 <= k < 8 =>
                 k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul (2 * k + 1) Q) /\
               ((exists j, 0 <= j < W64.to_uint max_len /\ w4.[j] <> W16.zero) =>
                forall k, 0 <= k < 8 =>
                  k1_jac_to_pt (phiq_x_fp phiq_x k) (qtbl_y qtbl k) (qtbl_zg qtbl) = K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
               lc_acc_inv res_0 s_inf (arr4_fp z_global)
                 (K1.ec_mul 2 (lc_pt4 Q s_neg1 s_neg2 s_neg3 s_neg4 w1 w2 w3 w4 (W64.to_uint max_len) (W64.to_uint s_bit + 1)))).
      * wp; skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hml1 hml2 hwn1 hwn2 hwn3 hwn4 hs1 hs2 hs3 hs4 hc1 hc2 hacc hzg_ne hzg hqt hphi.
        have hbm1 : W64.to_uint (max_len{hr} - W64.one) = W64.to_uint max_len{hr} - 1
          by rewrite W64.to_uintB // W64.uleE W64.to_uint1; clear -hml1; smt().
        have hof : max_len{hr} - W64.one = W64.of_int (W64.to_uint max_len{hr} - 1)
          by apply W64.to_uint_eq; rewrite hbm1 W64.of_uintK W64_mod /W /=; clear -hml1 hml2; smt().
        rewrite hbm1 (_ : W64.to_uint max_len{hr} - 1 + 1 = W64.to_uint max_len{hr}) 1:/# lc_pt4_empty K1.ec_mul_inf.
        by do ?(split => //); smt().
      exists* s_neg1, s_neg2, s_neg3, s_neg4, w1, w2, w3, w4, qtbl, phiq_x, max_len, z_global;
        elim* => s1_0 s2_0 s3_0 s4_0 w1_0 w2_0 w3_0 w4_0 qt_0 pq_0 ml_w zg_0.
      pose ml := W64.to_uint ml_w.
      have [hQ_a | hQ_na] : K1.on_curve Q \/ !K1.on_curve Q;
        [by smt() | | by conseq (_ : false ==> _) => //; smt()].
      have [hzg_a | hzg_na] : qtbl_zg qt_0 <> K1.Fp.zero \/ !(qtbl_zg qt_0 <> K1.Fp.zero);
        [by smt() | | by conseq (_ : false ==> _) => //; smt()].
      while (Glob.mem = m0 /\ w1 = w1_0 /\ w2 = w2_0 /\ w3 = w3_0 /\ w4 = w4_0 /\
             s_neg1 = s1_0 /\ s_neg2 = s2_0 /\ s_neg3 = s3_0 /\ s_neg4 = s4_0 /\
             s_gtbl = gtbl0 /\ qtbl = qt_0 /\ phiq_x = pq_0 /\ z_global = zg_0 /\
             valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
             0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\ K1.on_curve Q /\
             1 <= ml <= 129 /\
             valid_wnaf_arr w1_0 ml 4096 /\ valid_wnaf_arr w2_0 ml 4096 /\
             valid_wnaf_arr w3_0 ml 16 /\ valid_wnaf_arr w4_0 ml 16 /\
             (s1_0 = W64.zero \/ s1_0 = W64.one) /\ (s2_0 = W64.zero \/ s2_0 = W64.one) /\
             (s3_0 = W64.zero \/ s3_0 = W64.one) /\ (s4_0 = W64.zero \/ s4_0 = W64.one) /\
             (lc_signed s1_0 (wnaf_slice w1_0 0 ml) + lc_signed s2_0 (wnaf_slice w2_0 0 ml) * K1_LAM_val) %% N_K1_val = val4_arr u1_0 /\
             (lc_signed s3_0 (wnaf_slice w3_0 0 ml) + lc_signed s4_0 (wnaf_slice w4_0 0 ml) * K1_LAM_val) %% N_K1_val = val4_arr u2_0 /\
             qtbl_zg qt_0 <> K1.Fp.zero /\ arr4_fp zg_0 = qtbl_zg qt_0 /\
             (forall k, 0 <= k < 8 =>
               k1_jac_to_pt (qtbl_x qt_0 k) (qtbl_y qt_0 k) (qtbl_zg qt_0) = K1.ec_mul (2 * k + 1) Q) /\
             ((exists j, 0 <= j < ml /\ w4_0.[j] <> W16.zero) =>
              forall k, 0 <= k < 8 =>
                k1_jac_to_pt (phiq_x_fp pq_0 k) (qtbl_y qt_0 k) (qtbl_zg qt_0) = K1.ec_mul ((2 * k + 1) * K1_LAM_val) Q) /\
             (bit = W64.zero \/ bit = W64.one) /\
             (if bit = W64.zero then
                lc_acc_inv res_0 s_inf (arr4_fp zg_0) (lc_pt4 Q s1_0 s2_0 s3_0 s4_0 w1_0 w2_0 w3_0 w4_0 ml 0)
              else
                0 <= W64.to_uint s_bit < ml /\
                lc_acc_inv res_0 s_inf (arr4_fp zg_0)
                  (K1.ec_mul 2 (lc_pt4 Q s1_0 s2_0 s3_0 s4_0 w1_0 w2_0 w3_0 w4_0 ml (W64.to_uint s_bit + 1))))).
      * exists* res_0, s_inf, s_bit, ag3, ag4, aq1, aq2, pt_buf; elim* => rr ii bb a3 a4 q1 q2 pb.
        ecall (iter4_hoare m0 rr ii bb w1_0 w2_0 w3_0 w4_0 s1_0 s2_0 s3_0 s4_0 gtbl0 qt_0 pq_0 zg_0 a3 a4 q1 q2 pb (W64.to_uint bb) ml Q hQ_a hzg_a).
        skip => /> &hr hptr htbl hu1l hu1h hu2l hu2h hQ hml1 hml2 hwn1 hwn2 hwn3 hwn4 hs1 hs2 hs3 hs4 hc1 hc2 hzg_ne hzg hqt hphi hbit_c hinv hnz.
        have hbit1 : bit{hr} = W64.one by clear -hbit_c hnz; smt().
        have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
        move: hinv; rewrite hbit1 h10 /= => hinv'.
        have hw_eq : bb = W64.of_int (W64.to_uint bb) by rewrite W64.to_uintK.
        split; first by move: hinv' => [#] *; do ?(split => //).
        by move=> *; rewrite -/ml; smt().
      * exists* res_0, s_inf, s_bit, ag3, ag4, aq1, aq2, pt_buf; elim* => rr ii bb a3 a4 q1 q2 pb.
        ecall (iter4_hoare m0 rr ii bb w1_0 w2_0 w3_0 w4_0 s1_0 s2_0 s3_0 s4_0 gtbl0 qt_0 pq_0 zg_0 a3 a4 q1 q2 pb (W64.to_uint bb) ml Q hQ_a hzg_a).
        skip => /> &hr *.
        split; first by smt().
        by move=> *; rewrite -/ml; smt().
    (* Final z_global multiplication when inf = 0 *)
    seq 1 : (#pre /\ inf = s_inf); first by wp; skip.
    if; last first.
    + skip => /> &hr hQ hs1 hs2 hs3 hs4 hc1 hc2 hzg_ne hzg hacc hinf_ne.
      rewrite /lc_acc_inv in hacc; have [hinf_c [hinf1 _]] := hacc.
      have -> : s_inf{hr} = W64.one by clear -hinf_c hinf_ne; smt().
      have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
      have hpt : lc_pt4 Q s_neg1{hr} s_neg2{hr} s_neg3{hr} s_neg4{hr} w1{hr} w2{hr} w3{hr} w4{hr} (W64.to_uint max_len{hr}) 0 = ECInf by apply hinf1; smt().
      have hfin := lc_final_eq_target Q (val4_arr u1_0) (val4_arr u2_0) s_neg1{hr} s_neg2{hr} s_neg3{hr} s_neg4{hr}
                     (W64.to_uint s_l1{hr}) (W64.to_uint s_l2{hr}) (W64.to_uint s_l3{hr}) (W64.to_uint s_l4{hr})
                     (W64.to_uint max_len{hr}) w1{hr} w2{hr} w3{hr} w4{hr} hQ hc1 hc2.
      by rewrite /lc_acc_inv h10 /= -hfin hpt.
    exists* res_0; elim* => r_pre.
    seq 3 : (Glob.mem = m0 /\ s_inf = W64.zero /\
             qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
             res_0 = r_pre /\
             arr12_z r_pre <> K1.Fp.zero /\
             k1_jac_zg (arr12_x r_pre) (arr12_y r_pre) (arr12_z r_pre) (arr4_fp z_global) =
               K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1) (K1.ec_mul (val4_arr u2_0) Q) /\
             arr4_fp azf = arr12_z r_pre * arr4_fp z_global).
    + ecall (fp_mul_s_fp_hoare (arr12_hi r_pre) z_global); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ res_0 = r_pre /\ s_inf = W64.zero /\
             arr12_z r_pre <> K1.Fp.zero /\
             k1_jac_zg (arr12_x r_pre) (arr12_y r_pre) (arr12_z r_pre) (arr4_fp z_global) =
               K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1) (K1.ec_mul (val4_arr u2_0) Q) /\
             qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
             forall m, 0 <= m < j => azf.[m] = r_pre.[8 + m]).
      * wp; skip => /> &hr hj0 hj4 hznz hjac hzg_ne hzg hcp hlt.
        by split; [smt() | move=> m hm1 hm2; rewrite Array4.get_setE; smt()].
      * wp; skip => /> &hr hQ hs1 hs2 hs3 hs4 hc1 hc2 hzg_ne hzg hacc.
        rewrite /lc_acc_inv in hacc; have [_ [_ hacc0]] := hacc.
        have [hznz hjac] := hacc0 _; first done.
        have hfin := lc_final_eq_target Q (val4_arr u1_0) (val4_arr u2_0) s_neg1{hr} s_neg2{hr} s_neg3{hr} s_neg4{hr}
                       (W64.to_uint s_l1{hr}) (W64.to_uint s_l2{hr}) (W64.to_uint s_l3{hr}) (W64.to_uint s_l4{hr})
                       (W64.to_uint max_len{hr}) w1{hr} w2{hr} w3{hr} w4{hr} hQ hc1 hc2.
        split; first by rewrite -hfin; do ?(split => //); smt().
        move=> a1 j1 hdone *.
        have -> : a1 = arr12_hi r_pre by apply Array4.ext_eq => m hm; rewrite /arr12_hi Array4.initiE //=; smt().
        by rewrite /=; smt().
    wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_inf = W64.zero /\
               qtbl_zg qtbl <> K1.Fp.zero /\ arr4_fp z_global = qtbl_zg qtbl /\
               arr12_z r_pre <> K1.Fp.zero /\
               k1_jac_zg (arr12_x r_pre) (arr12_y r_pre) (arr12_z r_pre) (arr4_fp z_global) =
                 K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1) (K1.ec_mul (val4_arr u2_0) Q) /\
               arr4_fp azf = arr12_z r_pre * arr4_fp z_global /\
               (forall m, 0 <= m < 8 => res_0.[m] = r_pre.[m]) /\
               (forall m, 0 <= m < j => res_0.[8 + m] = azf.[m])).
    + wp; skip => /> &hr hj0 hj4 hzg_ne hzg hznz hjac hazf hlo hhi hlt.
      by split; [smt() | split; [move=> m hm1 hm2; rewrite Array12.get_setE; smt() | move=> m hm1 hm2; rewrite Array12.get_setE; smt()]].
    + wp; skip => /> &hr hzg_ne hzg hznz hjac hazf.
      split; first by smt().
      move=> j1 r1 hdone *.
      have hlo' : forall m, 0 <= m < 8 => r1.[m] = r_pre.[m] by smt().
      have hhi' : forall m, 0 <= m < 4 => r1.[8 + m] = azf{hr}.[m] by smt().
      have [hx1 [hy1 hz1]] := arr12_hi_set4 r1 r_pre azf{hr} hlo' hhi'.
      have [hz1_ne hj1_eq] := k1_jac_zg_mul_z (arr12_x r_pre) (arr12_y r_pre) (arr12_z r_pre) (arr4_fp z_global{hr}) hznz _.
      - by rewrite hzg.
      have h01 : (W64.zero = W64.one) = false by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint1.
      rewrite /lc_acc_inv h01 /= hx1 hy1 hz1 hazf; split; first exact hz1_ne.
      by rewrite k1_jac_zg_one hj1_eq hjac.
qed.

(* ============================================================================ *)
(* 4. Transfer to Secp256k1_point_pub.M.pub_verify_linear_comb_fn               *)
(* ============================================================================ *)

lemma pub_verify_linear_comb_fn_ll :
  islossless Secp256k1_point_pub.M.pub_verify_linear_comb_fn.
proof.
  bypr => &m _.
  have -> : Pr[Secp256k1_point_pub.M.pub_verify_linear_comb_fn(res_0{m}, u1_p{m}, u2_p{m}, q_p{m}, g_tbl{m}) @ &m : true] =
             Pr[RefLC.verify_lc(res_0{m}, u1_p{m}, u2_p{m}, q_p{m}, g_tbl{m}) @ &m : true]
    by byequiv pub_verify_linear_comb_fn_equiv.
  by byphoare verify_lc_ll.
qed.

local lemma pub_verify_linear_comb_fn_lc_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t)
                                               (u1_0 u2_0 : W64.t Array4.t) (q_0 : W64.t Array8.t) (gtbl0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_verify_linear_comb_fn :
    Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ u2_p = u2_0 /\ q_p = q_0 /\ g_tbl = gtbl0 /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
    K1.on_curve (ECAff (arr8_x q_0) (arr8_y q_0))
    ==>
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1)
                 (K1.ec_mul (val4_arr u2_0) (ECAff (arr8_x q_0) (arr8_y q_0))))
  ].
proof.
  by conseq pub_verify_linear_comb_fn_equiv (verify_lc_hoare m0 r0 u1_0 u2_0 q_0 gtbl0) => //; smt().
qed.

lemma pub_verify_linear_comb_fn_hoare (m0 : global_mem_t) (r0 : W64.t Array12.t)
                                      (u1_0 u2_0 : W64.t Array4.t) (q_0 : W64.t Array8.t) (gtbl0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_verify_linear_comb_fn :
    Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ u2_p = u2_0 /\ q_p = q_0 /\ g_tbl = gtbl0 /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
    K1.on_curve (ECAff (arr8_x q_0) (arr8_y q_0))
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1)
                 (K1.ec_mul (val4_arr u2_0) (ECAff (arr8_x q_0) (arr8_y q_0))))
  ].
proof.
  by proc*; call (pub_verify_linear_comb_fn_lc_hoare m0 r0 u1_0 u2_0 q_0 gtbl0); skip => />.
qed.

lemma pub_verify_linear_comb_fn_spec (m0 : global_mem_t) (r0 : W64.t Array12.t)
                                     (u1_0 u2_0 : W64.t Array4.t) (q_0 : W64.t Array8.t) (gtbl0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.pub_verify_linear_comb_fn :
    Glob.mem = m0 /\ res_0 = r0 /\ u1_p = u1_0 /\ u2_p = u2_0 /\ q_p = q_0 /\ g_tbl = gtbl0 /\
    valid_ptr_gtbl gtbl0 /\ valid_k1_pub_gtbl m0 gtbl0 /\
    0 <= val4_arr u1_0 < N_K1_val /\ 0 <= val4_arr u2_0 < N_K1_val /\
    K1.on_curve (ECAff (arr8_x q_0) (arr8_y q_0))
    ==>
    Glob.mem = m0 /\
    lc_acc_inv res.`1 res.`2 K1.Fp.one
      (K1.ec_add (K1.ec_mul (val4_arr u1_0) G_K1)
                 (K1.ec_mul (val4_arr u2_0) (ECAff (arr8_x q_0) (arr8_y q_0))))
  ] = 1%r.
proof.
  by conseq pub_verify_linear_comb_fn_ll (pub_verify_linear_comb_fn_hoare m0 r0 u1_0 u2_0 q_0 gtbl0).
qed.

end section K1PubM3a2.
