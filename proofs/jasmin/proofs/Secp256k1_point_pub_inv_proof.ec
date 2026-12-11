(* Layer B Verification (SafeGCD inversion & sign) for secp256k1_point_pub (x86-64 typing) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop IntMin.
from Jasmin require import JModel_x86.
require import Array4 Array5 Array6 Array8 Common Primes SafeGCDPoly SafeGCD SafeGCDWords SafeGCDVar.
require import Secp256k1_fp Secp256k1_fp_proof Secp256k1_fp_inv_proof.
require import Secp256k1_fn Secp256k1_fn_proof Secp256k1_fn_inv_proof.
require import EllipticCurve Secp256k1_curve Secp256k1_glv Secp256k1_point_pub Secp256k1_point_pub_field_proof.

import Ring.IntID IntOrder.

section K1PubM1c.

import SLH64.

local lemma array5_eq5_c (a b : W64.t Array5.t) :
  a.[0] = b.[0] => a.[1] = b.[1] => a.[2] = b.[2] => a.[3] = b.[3] => a.[4] = b.[4] =>
  a = b.
proof.
  move=> h0 h1 h2 h3 h4; apply Array5.ext_eq => i hi; smt().
qed.

(* ============================================================================ *)
(* Layer B1: SafeGCD arithmetic helpers matching Secp256k1_fp                   *)
(* ============================================================================ *)

local lemma sg_madd_sn_equiv :
  equiv [ Secp256k1_point_pub.M.sg_madd_sn ~ Secp256k1_fp.M.sg_madd_sn :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  by proc; wp; call (: ={m_rdx, x} ==> ={res}); [proc; wp; skip => /> | skip => />].
qed.

local lemma sg_madd_sn_ll : islossless Secp256k1_point_pub.M.sg_madd_sn.
proof.
  by proc; inline *; islossless.
qed.

local lemma sg_madd_sn_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.sg_madd_sn :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_uint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_uint b0
  ].
proof.
  by conseq sg_madd_sn_equiv (k1_fp_sg_madd_sn_hoare hi0 lo0 a0 b0) => //; smt().
qed.

local lemma sg_madd_ss_equiv :
  equiv [ Secp256k1_point_pub.M.sg_madd_ss ~ Secp256k1_fp.M.sg_madd_ss :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  by proc; wp; call (: ={m_rdx, x} ==> ={res}); [proc; wp; skip => /> | skip => />].
qed.

local lemma sg_madd_ss_ll : islossless Secp256k1_point_pub.M.sg_madd_ss.
proof.
  by proc; inline *; islossless.
qed.

local lemma sg_madd_ss_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.sg_madd_ss :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0
  ].
proof.
  by conseq sg_madd_ss_equiv (k1_fp_sg_madd_ss_hoare hi0 lo0 a0 b0) => //; smt().
qed.

local lemma sg_asr62_equiv :
  equiv [ Secp256k1_point_pub.M.sg_asr62 ~ Secp256k1_fp.M.sg_asr62 :
    ={hi, lo} ==> ={res} ].
proof. by proc; wp; skip => />. qed.

local lemma sg_asr62_ll : islossless Secp256k1_point_pub.M.sg_asr62.
proof. by proc; wp. qed.

local lemma sg_asr62_hoare (hi0 lo0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.sg_asr62 :
    hi = hi0 /\ lo = lo0 ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 %/ B62
  ].
proof.
  by conseq sg_asr62_equiv (k1_fp_sg_asr62_hoare hi0 lo0) => //; smt().
qed.

local lemma pub_sg62_update_fg_one_equiv :
  equiv [ Secp256k1_point_pub.M.pub_sg62_update_fg_one ~ Secp256k1_fp.M.sg62_update_fg_one :
    ={f, g, u, v} ==> ={res} ].
proof.
  proc.
  wp; call sg_asr62_equiv; wp; call sg_madd_ss_equiv; wp; call sg_madd_ss_equiv.
  do 4! (wp; call sg_asr62_equiv; wp; call sg_madd_sn_equiv; wp; call sg_madd_sn_equiv).
  by wp; skip => />.
qed.

local lemma pub_sg62_update_fg_one_ll : islossless Secp256k1_point_pub.M.pub_sg62_update_fg_one.
proof.
  proc; wp; call sg_asr62_ll; wp; call sg_madd_ss_ll; wp; call sg_madd_ss_ll.
  do 4! (wp; call sg_asr62_ll; wp; call sg_madd_sn_ll; wp; call sg_madd_sn_ll).
  by wp.
qed.

lemma pub_sg62_update_fg_one_spec (f0 g0 : W64.t Array5.t) (u0 v0 : W64.t) (target : int) :
  wf5s f0 => wf5s g0 =>
  `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 =>
  W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target =>
  `|target| <= P_K1 =>
  phoare [ Secp256k1_point_pub.M.pub_sg62_update_fg_one :
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 ==>
    wf5s res /\ val5s_arr res = target
  ] = 1%r.
proof.
  move=> hwff hwfg huv hlin htgt.
  have hhoare : hoare [ Secp256k1_point_pub.M.pub_sg62_update_fg_one :
      f = f0 /\ g = g0 /\ u = u0 /\ v = v0 ==>
      wf5s res /\ val5s_arr res = target ].
  - by conseq pub_sg62_update_fg_one_equiv (k1_fp_sg62_update_fg_one_hoare f0 g0 u0 v0 target hwff hwfg huv hlin htgt) => //; smt().
  by conseq (: true ==> true) hhoare => //; exact pub_sg62_update_fg_one_ll.
qed.

(* ============================================================================ *)
(* Layer B2: Parametric 5x62-bit (d, e) update modulo odd 0 < M < W4            *)
(* ============================================================================ *)

local lemma pub_sg62_update_de_one_ll : islossless Secp256k1_point_pub.M.pub_sg62_update_de_one.
proof.
  proc; wp; call sg_asr62_ll; wp; call sg_madd_sn_ll; wp; call sg_madd_ss_ll; wp; call sg_madd_ss_ll.
  do 3! (wp; call sg_asr62_ll; wp; call sg_madd_sn_ll; wp; call sg_madd_sn_ll; wp; call sg_madd_sn_ll).
  wp; call sg_asr62_ll; call sg_madd_sn_ll; wp; call sg_madd_sn_ll; wp; call sg_madd_sn_ll.
  by wp.
qed.

lemma pub_sg62_update_de_one_hoare
  (M : int) (mp0 : W64.t Array6.t) (d0 e0 : W64.t Array5.t) (u0 v0 : W64.t) :
  0 < M => M < W4 => M %% 2 <> 0 =>
  (forall k, 0 <= k < 4 => W64.to_uint mp0.[k] < B62) =>
  val5s mp0.[0] mp0.[1] mp0.[2] mp0.[3] mp0.[4] = M =>
  W64.to_uint mp0.[5] < B62 =>
  (M * W64.to_uint mp0.[5]) %% B62 = 1 =>
  wf5s d0 => wf5s e0 =>
  -2 * M < val5s_arr d0 < M =>
  -2 * M < val5s_arr e0 < M =>
  `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 =>
  hoare [ Secp256k1_point_pub.M.pub_sg62_update_de_one :
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 ==>
    wf5s res /\
    -2 * M < val5s_arr res < M /\
    (B62 * val5s_arr res) %% M =
      (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) %% M /\
    (val5s_arr d0 = 0 /\ W64.to_sint v0 = 0 => val5s_arr res = 0)
  ].
proof.
  move=> hM0 hMW hModd hmp_low hmp_val hinv_lt hinv62 hwfd hwfe hd_bd he_bd huv.
  have hMW_bd : 0 < M < W4 by smt().
  pose m0 := W64.to_uint mp0.[0]. pose m1 := W64.to_uint mp0.[1].
  pose m2 := W64.to_uint mp0.[2]. pose m3 := W64.to_uint mp0.[3].
  pose m4 := W64.to_sint mp0.[4].
  have hlow0 : W64.to_uint mp0.[0] < B62 by apply hmp_low.
  have hlow1 : W64.to_uint mp0.[1] < B62 by apply hmp_low.
  have hlow2 : W64.to_uint mp0.[2] < B62 by apply hmp_low.
  have hlow3 : W64.to_uint mp0.[3] < B62 by apply hmp_low.
  have hm0_bd : 0 <= m0 < B62 by rewrite /m0 hlow0; smt(to_uint_bound).
  have hm1_bd : 0 <= m1 < B62 by rewrite /m1 hlow1; smt(to_uint_bound).
  have hm2_bd : 0 <= m2 < B62 by rewrite /m2 hlow2; smt(to_uint_bound).
  have hm3_bd : 0 <= m3 < B62 by rewrite /m3 hlow3; smt(to_uint_bound).
  have hm4_le : -512 <= m4 <= 255.
  - apply (val5s_top_bound_le mp0.[0] mp0.[1] mp0.[2] mp0.[3] mp0.[4] M);
      [exact hlow0 | exact hlow1 | exact hlow2 | exact hlow3 |
       exact hM0 | exact hMW | by rewrite hmp_val; smt()].
  have hm4_bd : 0 <= m4 <= 255.
  - have hlow := val5s_low4_bounds mp0.[0] mp0.[1] mp0.[2] mp0.[3] hlow0 hlow1 hlow2 hlow3.
    have h4pos : 0 < B62_4 by rewrite /B62_4 /B62_3 /B62_2 /B62.
    move: hmp_val; rewrite /val5s -/m4; smt().
  have hm4_u : W64.to_uint mp0.[4] = m4 by rewrite /m4 eq_sym w64_to_sint_nneg; smt().
  pose M_inv62 := W64.to_uint mp0.[5].
  have hinv_bd : 0 <= M_inv62 < B62 by rewrite /M_inv62 hinv_lt; smt(to_uint_bound).
  have hmd_spec := wuille_md_word M M_inv62 (val5s_arr d0) (val5s_arr e0) d0 e0 u0 v0
                     hM0 hModd hinv62 hinv_bd hd_bd he_bd hwfd hwfe (eq_refl _) (eq_refl _) huv.
  have hwuille := wuille_de_update_spec M M_inv62 (val5s_arr d0) (val5s_arr e0)
                    (W64.to_sint u0) (W64.to_sint v0) hM0 hModd hinv62 hd_bd he_bd huv.
  move: hmd_spec => /=; move=> [hmd_eq [hmd_bd hdiv0]].
  move: hwuille => /=; move=> [_ [_ [_ [hd'_bd hd'_mod]]]].
  pose md_w := ((u0 `&` (d0.[4] `|>>` W8.of_int 63)) + (v0 `&` (e0.[4] `|>>` W8.of_int 63))) -
               (((u0 * d0.[0] + v0 * e0.[0]) * W64.of_int M_inv62 +
                 ((u0 `&` (d0.[4] `|>>` W8.of_int 63)) + (v0 `&` (e0.[4] `|>>` W8.of_int 63)))) `&` M62).
  have hmd_w_sint : W64.to_sint md_w = (if val5s_arr d0 < 0 then 1 else 0) * W64.to_sint u0 +
                                        (if val5s_arr e0 < 0 then 1 else 0) * W64.to_sint v0 -
                                        ((W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) * M_inv62 +
                                         ((if val5s_arr d0 < 0 then 1 else 0) * W64.to_sint u0 +
                                          (if val5s_arr e0 < 0 then 1 else 0) * W64.to_sint v0)) %% B62
    by exact hmd_eq.
  have hde_c : exists c0 c1, c0 = W64.to_sint u0 /\ c1 = W64.to_sint v0
    by exists (W64.to_sint u0) (W64.to_sint v0).
  case hde_c => c0 c1 [hc0 hc1].
  have huv' : `|c0| + `|c1| <= B62 by rewrite hc0 hc1; exact huv.
  have hdiv0' : (c0 * val5s_arr d0 + c1 * val5s_arr e0 + W64.to_sint md_w * M) %% B62 = 0
    by rewrite hc0 hc1; exact hdiv0.
  pose cm := W64.to_sint md_w.
  pose x0 := W64.to_uint d0.[0]. pose x1 := W64.to_uint d0.[1].
  pose x2 := W64.to_uint d0.[2]. pose x3 := W64.to_uint d0.[3].
  pose x4 := W64.to_sint d0.[4].
  pose y0 := W64.to_uint e0.[0]. pose y1 := W64.to_uint e0.[1].
  pose y2 := W64.to_uint e0.[2]. pose y3 := W64.to_uint e0.[3].
  pose y4 := W64.to_sint e0.[4].
  move: hwfd hwfe => [hdx hdx4] [hey hey4].
  have hx0_bd : 0 <= x0 < B62 by rewrite /x0 (hdx 0 _) 1://; smt(to_uint_bound).
  have hx1_bd : 0 <= x1 < B62 by rewrite /x1 (hdx 1 _) 1://; smt(to_uint_bound).
  have hx2_bd : 0 <= x2 < B62 by rewrite /x2 (hdx 2 _) 1://; smt(to_uint_bound).
  have hx3_bd : 0 <= x3 < B62 by rewrite /x3 (hdx 3 _) 1://; smt(to_uint_bound).
  have hy0_bd : 0 <= y0 < B62 by rewrite /y0 (hey 0 _) 1://; smt(to_uint_bound).
  have hy1_bd : 0 <= y1 < B62 by rewrite /y1 (hey 1 _) 1://; smt(to_uint_bound).
  have hy2_bd : 0 <= y2 < B62 by rewrite /y2 (hey 2 _) 1://; smt(to_uint_bound).
  have hy3_bd : 0 <= y3 < B62 by rewrite /y3 (hey 3 _) 1://; smt(to_uint_bound).
  have hbnds := lin5_limbs_bounds c0 c1 cm x0 x1 x2 x3 x4 y0 y1 y2 y3 y4 m0 m1 m2 m3 m4
                  huv' hmd_bd hx0_bd hx1_bd hx2_bd hx3_bd hdx4 hy0_bd hy1_bd hy2_bd hy3_bd hey4
                  hm0_bd hm1_bd hm2_bd hm3_bd hm4_bd.
  move: hbnds => /=; move=> [hb01 [hb02 [hb03 [hba0
                    [hb11 [hb12 [hb13 [hba1
                    [hb21 [hb22 [hb23 [hba2
                    [hb31 [hb32 [hb33 [hba3
                    [hb41 [hb42 [hb43 hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0 * x0 + c1 * y0 + cm * m0.
  pose s1 := c0 * x1 + c1 * y1 + cm * m1.
  pose s2 := c0 * x2 + c1 * y2 + cm * m2.
  pose s3 := c0 * x3 + c1 * y3 + cm * m3.
  pose s4 := c0 * x4 + c1 * y4 + cm * m4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have ->: a0 = c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * M
                  - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                         + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                         + cm * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4)).
    + rewrite /a0 /s0 /cm /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /m0 /m1 /m2 /m3 /m4.
      rewrite -hmp_val /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
    have ->: (c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * M
              - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                     + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                     + cm * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4)))
           = (c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * M)
             + (- (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                 + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                 + cm * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4))) * B62 by ring.
    by rewrite modzMDr hdiv0'.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0 by rewrite /W64.wdwords W64.to_uint0 /W64.to_sint /W64.smod /=.
  proc.
  seq 24 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\
    m62 = M62 /\ md = md_w /\ W64.wdwords c_hi c_lo = 0
  ).
  - wp; skip => />; rewrite /md_w /M_inv62 /M62 /M62_int W64.to_uintK.
    have ->: d0.[0] * u0 = u0 * d0.[0] by apply W64.to_uint_eq; rewrite !W64.to_uintM mulzC.
    by have ->: e0.[0] * v0 = v0 * e0.[0] by apply W64.to_uint_eq; rewrite !W64.to_uintM mulzC.
  seq 7 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a0 %/ B62
  ).
  - ecall (sg_asr62_hoare c_hi c_lo).
    ecall (sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => &hr [#] -> -> -> -> -> -> -> h00.
    split; [by move: hb01; rewrite /x0 h00 -hc0; smt() | move=> _ r1 hr1].
    split; [by move: hb02; rewrite /x0 /y0 hr1 h00 -hc0 -hc1; smt() | move=> _ r2 hr2].
    split; [by move: hb03; rewrite /cm /m0 /x0 /y0 hr2 hr1 h00 -hc0 -hc1; smt() | move=> _ r3 hr3 /= r4 hr4].
    by rewrite hr4 hr3 hr2 hr1 h00 -hc0 -hc1 /a0 /s0 /cm /m0 /x0 /y0; smt().
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a1 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62
  ).
  - ecall (sg_asr62_hoare c_hi c_lo).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => &hr [#] -> -> -> -> -> -> -> ha1_in.
    split; [by move: hb11; rewrite /cm /m0 /x0 /y0 /x1 ha1_in -hc0 /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb12; rewrite /cm /m0 /x0 /y0 /x1 /y1 hr1 ha1_in -hc0 -hc1 /a0 /s0; smt() | move=> _ r2 hr2].
    split; [by move: hb13; rewrite /cm /m0 /m1 /x0 /y0 /x1 /y1 hr2 hr1 ha1_in -hc0 -hc1 /a0 /s0; smt() | move=> _ r3 hr3 /= r4 hr4].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha1_in /a1 /s1 /a0 /s0 /cm /m0 /m1 /x0 /y0 /x1 /y1 -hc0 -hc1; smt().
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a2 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62 /\
    W64.to_uint nd.[1] = a2 %% B62
  ).
  - ecall (sg_asr62_hoare c_hi c_lo).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => &hr [#] -> -> -> -> -> -> -> ha2_in hnd0.
    split; [by move: hb21; rewrite /cm /m0 /m1 /x0 /y0 /x1 /y1 /x2 ha2_in -hc0 /a1 /a0 /s1 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb22; rewrite /cm /m0 /m1 /x0 /y0 /x1 /y1 /x2 /y2 hr1 ha2_in -hc0 -hc1 /a1 /a0 /s1 /s0; smt() | move=> _ r2 hr2].
    split; [by move: hb23; rewrite /cm /m0 /m1 /m2 /x0 /y0 /x1 /y1 /x2 /y2 hr2 hr1 ha2_in -hc0 -hc1 /a1 /a0 /s1 /s0; smt() | move=> _ r3 hr3 /= r4 hr4].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha2_in /a2 /s2 /a1 /a0 /s1 /s0 /cm /m0 /m1 /m2 /x0 /y0 /x1 /y1 /x2 /y2 -hc0 -hc1; smt().
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a3 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62 /\
    W64.to_uint nd.[1] = a2 %% B62 /\
    W64.to_uint nd.[2] = a3 %% B62
  ).
  - ecall (sg_asr62_hoare c_hi c_lo).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => &hr [#] -> -> -> -> -> -> -> ha3_in hnd0 hnd1.
    split; [by move: hb31; rewrite /cm /m0 /m1 /m2 /x0 /y0 /x1 /y1 /x2 /y2 /x3 ha3_in -hc0 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb32; rewrite /cm /m0 /m1 /m2 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 hr1 ha3_in -hc0 -hc1 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ r2 hr2].
    split; [by move: hb33; rewrite /cm /m0 /m1 /m2 /m3 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 hr2 hr1 ha3_in -hc0 -hc1 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ r3 hr3 /= r4 hr4].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha3_in /a3 /s3 /a2 /a1 /a0 /s2 /s1 /s0 /cm /m0 /m1 /m2 /m3 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 -hc0 -hc1; smt().
  wp; ecall (sg_asr62_hoare c_hi c_lo).
  wp; ecall (sg_madd_sn_hoare c_hi c_lo md mod_l).
  wp; ecall (sg_madd_ss_hoare c_hi c_lo v tmp).
  wp; ecall (sg_madd_ss_hoare c_hi c_lo u tmp).
  wp; skip => &hr [#] -> -> -> -> -> -> -> ha4_in hnd0 hnd1 hnd2.
  split; [by move: hb41; rewrite /cm /m0 /m1 /m2 /m3 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 ha4_in -hc0 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ r1 hr1].
  split; [by move: hb42; rewrite /cm /m0 /m1 /m2 /m3 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hr1 ha4_in -hc0 -hc1 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ r2 hr2].
  split; [by move: hb43; rewrite /cm /m0 /m1 /m2 /m3 /m4 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hr2 hr1 ha4_in -hc0 -hc1 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0 hm4_u; smt() | move=> _ r3 hr3 /= r4 hr4].
  have ha4_val : W64.wdwords r4.`1 r4.`2 = a4 %/ B62 by rewrite hr4 hr3 hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /cm /m0 /m1 /m2 /m3 /m4 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hm4_u; smt().
  have hlo_sint : W64.to_sint r4.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnd3 : W64.to_uint (r3.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /cm /m0 /m1 /m2 /m3 /m4 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hm4_u; smt().
  have hnd_lt0 : 0 <= W64.to_uint nd{hr}.[0] /\ W64.to_uint nd{hr}.[0] < B62 by rewrite hnd0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnd_lt1 : 0 <= W64.to_uint nd{hr}.[1] /\ W64.to_uint nd{hr}.[1] < B62 by rewrite hnd1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnd_lt2 : 0 <= W64.to_uint nd{hr}.[2] /\ W64.to_uint nd{hr}.[2] < B62 by rewrite hnd2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnd_lt3 : 0 <= W64.to_uint (r3.`2 `&` M62) /\ W64.to_uint (r3.`2 `&` M62) < B62 by rewrite hnd3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * M.
  - by rewrite /s0 /s1 /s2 /s3 /s4 /cm /m0 /m1 /m2 /m3 /m4 /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -hmp_val /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
  have hval_res :
    val5s_arr nd{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2] =
    (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0 + W64.to_sint md_w * M) %/ B62.
  - by rewrite /val5s_arr /val5s !get_setE //= hnd0 hnd1 hnd2 hnd3 hlo_sint hsum_eq hlin_comb hc0 hc1.
  have hval_res' :
    val5s nd{hr}.[0] nd{hr}.[1] nd{hr}.[2] (r3.`2 `&` M62) r4.`2 =
    val5s_arr nd{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2]
    by rewrite /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r4.`2 <= 255.
  - apply (val5s_top_bound nd{hr}.[0] nd{hr}.[1] nd{hr}.[2] (r3.`2 `&` M62) r4.`2 M);
      [smt() | smt() | smt() | smt() | exact hM0 | exact hMW |].
    by rewrite hval_res' hval_res hmd_w_sint; exact hd'_bd.
  split; [split; [move=> idx hi; rewrite !get_setE //; smt() | smt()] |].
  split; [by move: hd'_bd; rewrite -hmd_w_sint -hval_res; smt() |].
  split; [by rewrite hval_res hmd_w_sint; exact hd'_mod |].
  by move=> [hd0_z hv0_z]; move: hmd_w_sint; rewrite hval_res hd0_z hv0_z /= => -> /=.
qed.

lemma pub_sg62_update_de_one_spec
  (M : int) (mp0 : W64.t Array6.t) (d0 e0 : W64.t Array5.t) (u0 v0 : W64.t) :
  0 < M => M < W4 => M %% 2 <> 0 =>
  (forall k, 0 <= k < 4 => W64.to_uint mp0.[k] < B62) =>
  val5s mp0.[0] mp0.[1] mp0.[2] mp0.[3] mp0.[4] = M =>
  W64.to_uint mp0.[5] < B62 =>
  (M * W64.to_uint mp0.[5]) %% B62 = 1 =>
  wf5s d0 => wf5s e0 =>
  -2 * M < val5s_arr d0 < M =>
  -2 * M < val5s_arr e0 < M =>
  `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 =>
  phoare [ Secp256k1_point_pub.M.pub_sg62_update_de_one :
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 ==>
    wf5s res /\
    -2 * M < val5s_arr res < M /\
    (B62 * val5s_arr res) %% M =
      (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) %% M /\
    (val5s_arr d0 = 0 /\ W64.to_sint v0 = 0 => val5s_arr res = 0)
  ] = 1%r.
proof.
  move=> hM0 hMW hModd hmp_low hmp_val hinv_lt hinv62 hwfd hwfe hd_bd he_bd huv.
  conseq (: true ==> true)
    (pub_sg62_update_de_one_hoare M mp0 d0 e0 u0 v0 hM0 hMW hModd hmp_low hmp_val hinv_lt hinv62 hwfd hwfe hd_bd he_bd huv) => //;
  exact pub_sg62_update_de_one_ll.
qed.

end section K1PubM1c.

section K1PubM1d.

local lemma w64_of_int_neg1 : W64.of_int (-1) = W64.onew.
proof. by apply W64.to_uint_eq; rewrite W64.to_uint_onew W64.of_uintK /=. qed.

local lemma w64_of_int_zero_eq : W64.of_int 0 = W64.zero by done.

local lemma w64_to_uint_small (n : int) : 0 <= n < W => W64.to_uint (W64.of_int n) = n.
proof. by move=> hn; rewrite W64.of_uintK ?W64_mod modz_small //. qed.

local lemma w64_to_sint_small (n : int) : -(W %/ 2) <= n < W %/ 2 => W64.to_sint (W64.of_int n) = n.
proof. by move=> hn; apply (to_sint_modW n (W64.of_int n)); [smt() | done]. qed.

local lemma w64_to_sint_zero_eq : W64.to_sint W64.zero = 0.
proof. by rewrite -w64_of_int_zero_eq w64_to_sint_small // W_half_eq_2_B62; smt(SafeGCD.B62_pos). qed.

local lemma w64_sint_N (x : W64.t) :
  -(W %/ 2) < W64.to_sint x => W64.to_sint (-x) = -(W64.to_sint x).
proof.
  move=> hx; apply (to_sint_modW (-(W64.to_sint x)) (-x)).
  - have := W64.to_sint_cmp x; rewrite /= ?pow2_63_val /W; smt().
  - apply W64.to_uint_eq; rewrite W64.to_uintN W64.of_uintK ?W64_mod.
    by rewrite -(modzNm (W64.to_uint x) W) -w64_sint_mod_W modzNm.
qed.

local lemma mod_pow2_shrink (x y a b : int) :
  0 <= a <= b => x %% exp 2 b = y %% exp 2 b => x %% exp 2 a = y %% exp 2 a.
proof.
  move=> [ha hab] hmod.
  have hdvd : exp 2 a %| exp 2 b.
  - have ->: b = a + (b - a) by ring.
    by rewrite exprD_nneg 1:// 1:/#; apply dvdz_mulr; exact dvdzz.
  by rewrite -(modz_dvd x _ _ hdvd) hmod modz_dvd.
qed.

local pred var_loop_inv (M et_i f_i g_i : int) (eta_0 f g i u v q r : W64.t) =
  exists (pending : bool) (lim R0 et_s f_s g_s : int),
    0 <= W64.to_uint i <= 62 /\
    W64.to_sint eta_0 = et_s /\
    W64.to_uint f %% exp 2 (W64.to_uint i) = f_s %% exp 2 (W64.to_uint i) /\
    W64.to_uint g %% exp 2 (W64.to_uint i) = g_s %% exp 2 (W64.to_uint i) /\
    W64.to_sint u * f_i + W64.to_sint v * g_i = f_s * exp 2 (62 - W64.to_uint i) /\
    W64.to_sint q * f_i + W64.to_sint r * g_i = g_s * exp 2 (62 - W64.to_uint i) /\
    `|W64.to_sint u| + `|W64.to_sint v| <= exp 2 (62 - W64.to_uint i) /\
    `|W64.to_sint q| + `|W64.to_sint r| <= exp 2 (62 - W64.to_uint i + (if pending then lim else 0)) /\
    (pending =>
      1 <= lim <= W64.to_uint i /\
      R0 <= dettman_rank et_i f_i g_i /\
      dettman_pending M R0 lim et_s f_s g_s) /\
    (!pending =>
      dettman_inv M et_s f_s g_s /\
      (0 < W64.to_uint i => g_s <> 0) /\
      ((W64.to_uint i = 62 /\ et_s = et_i /\ f_s = f_i /\ g_s = g_i) \/
       dettman_rank et_s f_s g_s < dettman_rank et_i f_i g_i)).

local pred step_b_state
  (M f_i g_i et_i z_var : int) (eta_0 f g i u v q r : W64.t) =
  exists (R1 et1 f1 g1 old_z : int),
    1 <= W64.to_uint i <= 62 /\
    W64.to_sint eta_0 = et1 /\ 0 <= et1 <= 258 /\
    W64.to_uint f %% exp 2 (W64.to_uint i) = f1 %% exp 2 (W64.to_uint i) /\
    W64.to_uint g %% exp 2 (W64.to_uint i) = g1 %% exp 2 (W64.to_uint i) /\
    W64.to_sint u * f_i + W64.to_sint v * g_i = f1 * exp 2 (62 - W64.to_uint i) /\
    W64.to_sint q * f_i + W64.to_sint r * g_i = g1 * exp 2 (62 - W64.to_uint i) /\
    `|W64.to_sint u| + `|W64.to_sint v| <= exp 2 (62 - W64.to_uint i) /\
    `|W64.to_sint q| + `|W64.to_sint r| <= exp 2 (62 - W64.to_uint i) /\
    R1 <= dettman_rank et_i f_i g_i /\
    (forall lim w,
      1 <= lim <= min (et1 + 1) 6 => 0 <= w < exp 2 lim =>
      exp 2 lim %| (g1 + w * f1) =>
      dettman_pending M R1 lim et1 f1 (g1 + w * f1)) /\
    f1 %% 2 <> 0 /\
    (1 <= old_z \/ z_var = 2 * W64.to_uint i + 1) /\
    (1 <= old_z => 2 * W64.to_uint i + 2 <= z_var).

lemma pub_sg_divsteps_62_var_spec
  (M et_i f_i g_i : int) (eta_in f0_w g0_w : W64.t) :
  dettman_inv M et_i f_i g_i =>
  g_i <> 0 =>
  W64.to_sint eta_in = et_i =>
  W64.to_uint f0_w %% B62 = f_i %% B62 =>
  W64.to_uint g0_w %% B62 = g_i %% B62 =>
  phoare [ Secp256k1_point_pub.M.pub_sg_divsteps_62_var :
    eta_0 = eta_in /\ f0 = f0_w /\ g0 = g0_w ==>
    exists f_o g_o,
      dettman_inv M (W64.to_sint res.`1) f_o g_o /\
      dettman_rank (W64.to_sint res.`1) f_o g_o < dettman_rank et_i f_i g_i /\
      W64.to_sint res.`2 * f_i + W64.to_sint res.`3 * g_i = f_o * B62 /\
      W64.to_sint res.`4 * f_i + W64.to_sint res.`5 * g_i = g_o * B62 /\
      `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
      `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62
  ] = 1%r.
proof.
  move=> hinv_i hg_i_nz heta_in hf0_w hg0_w.
  have hRank_i_pos : 0 < dettman_rank et_i f_i g_i.
  - have heta := dettman_inv_eta_bounds M et_i f_i g_i hinv_i hg_i_nz.
    by rewrite /dettman_rank hg_i_nz /=; smt().
  proc.
  while (var_loop_inv M et_i f_i g_i eta_0 f g i u v q r)
        (2 * W64.to_uint i + W64.to_uint g %% 2).
  - move=> z_var.
    conseq (: true ==> true)
           (: (var_loop_inv M et_i f_i g_i eta_0 f g i u v q r /\ (W64.of_int 0 \ult i)) /\
              2 * W64.to_uint i + W64.to_uint g %% 2 = z_var ==>
              var_loop_inv M et_i f_i g_i eta_0 f g i u v q r /\
              2 * W64.to_uint i + W64.to_uint g %% 2 < z_var) => //;
      last by islossless.
    seq 7 : (
      exists (et_m f_m g_m old_z : int),
        0 <= W64.to_uint i <= 62 /\
        W64.to_sint eta_0 = et_m /\
        W64.to_uint f %% exp 2 (W64.to_uint i) = f_m %% exp 2 (W64.to_uint i) /\
        W64.to_uint g %% exp 2 (W64.to_uint i) = g_m %% exp 2 (W64.to_uint i) /\
        W64.to_sint u * f_i + W64.to_sint v * g_i = f_m * exp 2 (62 - W64.to_uint i) /\
        W64.to_sint q * f_i + W64.to_sint r * g_i = g_m * exp 2 (62 - W64.to_uint i) /\
        `|W64.to_sint u| + `|W64.to_sint v| <= exp 2 (62 - W64.to_uint i) /\
        `|W64.to_sint q| + `|W64.to_sint r| <= exp 2 (62 - W64.to_uint i) /\
        dettman_inv M et_m f_m g_m /\
        (0 < W64.to_uint i => g_m <> 0 /\ g_m %% 2 <> 0) /\
        ((W64.to_uint i = 62 /\ et_m = et_i /\ f_m = f_i /\ g_m = g_i) \/
         dettman_rank et_m f_m g_m < dettman_rank et_i f_i g_i) /\
        (1 <= old_z \/ (0 < W64.to_uint i /\ z_var = 2 * W64.to_uint i + 1)) /\
        (1 <= old_z => 2 * W64.to_uint i + 2 <= z_var)
    ).
    + seq 1 : (
        var_loop_inv M et_i f_i g_i eta_0 f g i u v q r /\
        (W64.of_int 0 \ult i) /\
        2 * W64.to_uint i + W64.to_uint g %% 2 = z_var /\
        W64.to_uint zeros =
          if g = W64.zero then W64.to_uint i
          else min (W64.to_uint (TZCNT_64 g).`6) (W64.to_uint i)
      ).
      * if; wp; skip => &hr [[[h1 h2] h3] h4] /=.
        - by split; [exact h1 | split; [exact h2 | split; [exact h3 | rewrite -w64_of_int_zero_eq h4 //]]].
        - rewrite -w64_of_int_zero_eq in h4; rewrite h4 /=.
          case (i{hr} \ult (TZCNT_64 g{hr}).`6) => hcmp /=.
          + by split; [exact h1 | split; [exact h2 | split; [exact h3 | move: hcmp; rewrite W64.ultE; smt()]]].
          + by split; [exact h1 | split; [exact h2 | split; [exact h3 | move: hcmp; rewrite W64.ultE; smt()]]].
      * wp; skip => &hr [hinv_w [hcond [hz_eq hz_def]]].
        move: hinv_w => [pending lim R0 et_s f_s g_s hinv_w].
        rewrite W64.ultE W64.to_uint0 in hcond.
        move: hinv_w => [hi_bd [heta_eq [hf_mod [hg_mod [huv_lin [hqr_lin [huv_bd [hqr_bd [hp_t hp_f]]]]]]]]].
        have hi_range : 1 <= W64.to_uint i{hr} <= 62 by smt().
        have htz := tzcnt64_clamped_spec g{hr} (W64.to_uint i{hr}) g_s hi_range hg_mod.
        move: htz => /=.
        rewrite -hz_def.
        pose z_int := W64.to_uint zeros{hr}.
        move=> [[hz0 hzi] [hg_dvd [hz_odd hg_shr_mod]]].
        have h2z_pos : 0 < exp 2 z_int by have := SafeGCD.pow2_ge1 z_int hz0; smt().
        have hzw_eq : zeros{hr} = W64.of_int z_int by rewrite /z_int W64.to_uintK.
        have hi_new : W64.to_uint (i{hr} - zeros{hr}) = W64.to_uint i{hr} - z_int.
        - by rewrite W64.to_uintB ?W64.uleE; smt().
        have heta_bds : -257 <= et_s <= 258.
        - case pending => [hp | hn].
          + by have [_ [_ hdp]] := hp_t hp; move: hdp; rewrite /dettman_pending; smt().
          + have [hdinv [hg_nz _]] := hp_f hn.
            exact (dettman_inv_eta_bounds M et_s f_s g_s hdinv (hg_nz hcond)).
        have heta_new : W64.to_sint (eta_0{hr} - zeros{hr}) = et_s - z_int.
        - apply (w64_sint_B eta_0{hr} zeros{hr} et_s z_int heta_eq).
          + apply w64_to_sint_uint_small; rewrite W_half_eq_2_B62 /B62; smt().
          + rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos).
        have hpow_i : exp 2 (62 - (W64.to_uint i{hr} - z_int)) = exp 2 (62 - W64.to_uint i{hr}) * exp 2 z_int.
        - have ->: 62 - (W64.to_uint i{hr} - z_int) = (62 - W64.to_uint i{hr}) + z_int by ring.
          by rewrite exprD_nneg 1:/# 1:/#.
        have hu_new : W64.to_sint (u{hr} `<<` (truncateu8 zeros{hr} `&` W8.of_int 63)) = W64.to_sint u{hr} * exp 2 z_int.
        - rewrite hzw_eq; apply w64_shl_sint; [smt() |].
          have h1 : `|W64.to_sint u{hr} * exp 2 z_int| <= exp 2 (62 - (W64.to_uint i{hr} - z_int)).
          + rewrite normrM (ger0_norm (exp 2 z_int)) 1:/# hpow_i; apply ler_wpmul2r; smt().
          have h2 : exp 2 (62 - (W64.to_uint i{hr} - z_int)) <= exp 2 62 by apply pow2_mono; smt().
          rewrite -B62_exp in h2; rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos).
        have hv_new : W64.to_sint (v{hr} `<<` (truncateu8 zeros{hr} `&` W8.of_int 63)) = W64.to_sint v{hr} * exp 2 z_int.
        - rewrite hzw_eq; apply w64_shl_sint; [smt() |].
          have h1 : `|W64.to_sint v{hr} * exp 2 z_int| <= exp 2 (62 - (W64.to_uint i{hr} - z_int)).
          + rewrite normrM (ger0_norm (exp 2 z_int)) 1:/# hpow_i; apply ler_wpmul2r; smt().
          have h2 : exp 2 (62 - (W64.to_uint i{hr} - z_int)) <= exp 2 62 by apply pow2_mono; smt().
          rewrite -B62_exp in h2; rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos).
        exists (et_s - z_int) f_s (g_s %/ exp 2 z_int) z_int.
        split; [by rewrite hi_new; smt() |].
        split; [exact heta_new |].
        split; [by rewrite hi_new; apply (mod_pow2_shrink (W64.to_uint f{hr}) f_s (W64.to_uint i{hr} - z_int) (W64.to_uint i{hr}) _ hf_mod); smt() |].
        split; [by rewrite hi_new hzw_eq; exact hg_shr_mod |].
        split.
        - rewrite hu_new hv_new hi_new hpow_i.
          by rewrite (_ : W64.to_sint u{hr} * exp 2 z_int * f_i + W64.to_sint v{hr} * exp 2 z_int * g_i = (W64.to_sint u{hr} * f_i + W64.to_sint v{hr} * g_i) * exp 2 z_int) 1:/# huv_lin; ring.
        split.
        - have hg_s_eq : g_s = (g_s %/ exp 2 z_int) * exp 2 z_int by rewrite divzK //.
          by rewrite hi_new hpow_i hqr_lin {1}hg_s_eq; ring.
        split.
        - rewrite hu_new hv_new !normrM (ger0_norm (exp 2 z_int)) 1:/# hi_new hpow_i.
          have ->: `|W64.to_sint u{hr}| * exp 2 z_int + `|W64.to_sint v{hr}| * exp 2 z_int = (`|W64.to_sint u{hr}| + `|W64.to_sint v{hr}|) * exp 2 z_int by ring.
          by apply ler_wpmul2r; [smt() | exact huv_bd].
        case pending => [hp | hn].
        - have [hl_bd [hR0 hdp]] := hp_t hp.
          have hg_dvd_l : exp 2 lim %| g_s by move: hdp; rewrite /dettman_pending; smt().
          have hforall : forall z, lim <= z => exp 2 z %| g_s =>
            dettman_inv M (et_s - z) f_s (g_s %/ exp 2 z) /\
            dettman_rank (et_s - z) f_s (g_s %/ exp 2 z) < R0 by move: hdp; rewrite /dettman_pending; smt().
          have hz_ge_lim : lim <= z_int.
          + case (lim <= z_int) => // hlt.
            have hz_lt_i : z_int < W64.to_uint i{hr} by smt().
            have hodd := hz_odd hz_lt_i.
            have hpow_dvd : exp 2 (lim - z_int) * exp 2 z_int = exp 2 lim.
            * rewrite -exprD_nneg 1:/# 1:/#; congr; ring.
            have hdvd_rem : 2 %| (g_s %/ exp 2 z_int).
            * move: hg_dvd_l => /dvdzP [k hk].
              have hd2 : 2 %| exp 2 (lim - z_int).
              -- have ->: lim - z_int = 1 + (lim - z_int - 1) by ring.
                 rewrite exprD_nneg 1:// 1:/# expr1; apply dvdz_mulr; exact dvdzz.
              have ->: g_s %/ exp 2 z_int = k * exp 2 (lim - z_int).
              -- have ->: g_s = (k * exp 2 (lim - z_int)) * exp 2 z_int by rewrite hk -hpow_dvd; ring.
                 by rewrite mulzK; smt().
              exact (dvdz_mull _ _ _ hd2).
            move: hdvd_rem; rewrite dvdzE; exact hodd.
          have [hdinv_n hrank_n] := hforall z_int hz_ge_lim hg_dvd.
          have hqr_new : `|W64.to_sint q{hr}| + `|W64.to_sint r{hr}| <= exp 2 (62 - W64.to_uint (i{hr} - zeros{hr})).
          + rewrite hi_new.
            have hle_exp : 0 <= 62 - W64.to_uint i{hr} + lim <= 62 - (W64.to_uint i{hr} - z_int) by smt().
            have h2 := pow2_mono (62 - W64.to_uint i{hr} + lim) (62 - (W64.to_uint i{hr} - z_int)) hle_exp; smt().
          split; [exact hqr_new |].
          split; [exact hdinv_n |].
          split.
          + move=> hi_m; rewrite hi_new in hi_m.
            have hz_lt_i : z_int < W64.to_uint i{hr} by smt().
            have hodd := hz_odd hz_lt_i.
            split; [by case (g_s %/ exp 2 z_int = 0) => [he0 | //]; move: he0 hodd => -> /= | exact hodd].
          split; [by right; smt() |].
          split; [by left; smt() | by move=> _; rewrite -hz_eq hi_new; smt()].
        - have [hdinv [hg_nz hprog]] := hp_f hn.
          have hg_s_nz : g_s <> 0 by exact (hg_nz hcond).
          have hqr_new : `|W64.to_sint q{hr}| + `|W64.to_sint r{hr}| <= exp 2 (62 - W64.to_uint (i{hr} - zeros{hr})).
          + rewrite hi_new.
            have hle_exp : 0 <= 62 - W64.to_uint i{hr} <= 62 - (W64.to_uint i{hr} - z_int) by smt().
            have h2 := pow2_mono (62 - W64.to_uint i{hr}) (62 - (W64.to_uint i{hr} - z_int)) hle_exp; smt().
          split; [exact hqr_new |].
          case (z_int = 0) => [hz_eq0 | hz1].
          + have h0i : z_int < W64.to_uint i{hr} by smt().
            have hodd0 := hz_odd h0i.
            have hg_odd : g_s %% 2 <> 0 by move: hodd0; rewrite hz_eq0 expr0 divz1.
            have h1_le_i : 0 <= 1 <= W64.to_uint i{hr} by smt().
            have hmod2 : W64.to_uint g{hr} %% 2 = 1.
            * have h1 := mod_pow2_shrink (W64.to_uint g{hr}) g_s 1 (W64.to_uint i{hr}) h1_le_i hg_mod.
              move: h1; rewrite expr1; smt().
            rewrite hz_eq0 expr0 divz1 subr0.
            split; [exact hdinv |].
            split; [by move=> _; split => // |].
            split; [by rewrite hi_new hz_eq0; case hprog => [[-> [-> [-> ->]]] | hlt]; [left; rewrite // | right; exact hlt] |].
            split; [by right; rewrite -hz_eq hi_new hz_eq0 hmod2 /=; smt() | by smt()].
          + have hz_pos : 1 <= z_int by smt().
            have [hdinv_n hrank_n] := dettman_shift_step M et_s f_s g_s z_int hdinv hg_s_nz hz_pos hg_dvd.
            have hrank_lt : dettman_rank (et_s - z_int) f_s (g_s %/ exp 2 z_int) < dettman_rank et_i f_i g_i by smt().
            split; [exact hdinv_n |].
            split.
            * move=> hi_m; rewrite hi_new in hi_m.
              have hz_lt_i : z_int < W64.to_uint i{hr} by smt().
              have hodd := hz_odd hz_lt_i.
              split; [by case (g_s %/ exp 2 z_int = 0) => [he0 | //]; move: he0 hodd => -> /= | exact hodd].
            split; [by right; exact hrank_lt |].
            split; [by left; exact hz_pos | by move=> _; rewrite -hz_eq hi_new; smt()].
    + if; last first.
      * wp; skip => &hr [hseq hle0].
        move: hseq => [et_m f_m g_m old_z [hi_bd [heta_m [hf_mod [hg_mod [huv_lin [hqr_lin [huv_bd [hqr_bd [hdinv_m [hg_m_imp [hprog [hz_disj hz_ge1]]]]]]]]]]]]].
        rewrite W64.ultE W64.to_uint0 in hle0.
        have hi0 : W64.to_uint i{hr} = 0 by smt().
        have hz1 : 1 <= old_z by smt().
        have hdrop := hz_ge1 hz1.
        split.
        + rewrite /var_loop_inv.
          exists false 0 0 et_m f_m g_m => /=.
          split; [exact hi_bd |].
          split; [exact heta_m |].
          split; [exact hf_mod |].
          split; [exact hg_mod |].
          split; [exact huv_lin |].
          split; [exact hqr_lin |].
          split; [exact huv_bd |].
          split; [exact hqr_bd |].
          split; [exact hdinv_m |].
          split; [by rewrite hi0; smt() | exact hprog].
        + have := to_uint_bound g{hr}; smt().
      * seq 1 : (step_b_state M f_i g_i et_i z_var eta_0 f g i u v q r).
        -- if; wp; skip => &hr [[hseq hcond] hslt].
           ++ rewrite /step_b_state.
              move: hseq => [et_m f_m g_m old_z [hi_bd [heta_m [hf_mod [hg_mod [huv_lin [hqr_lin [huv_bd [hqr_bd [hdinv_m [hg_m_imp [hprog [hz_disj hz_ge1]]]]]]]]]]]]].
              rewrite W64.ultE W64.to_uint0 in hcond.
              move: hslt; rewrite W64.sltE w64_to_sint_zero_eq heta_m => hslt.
              have hi_pos : 1 <= W64.to_uint i{hr} <= 62 by smt().
              have [hg_nz hg_odd] := hg_m_imp hcond.
              have heta_bds := dettman_inv_eta_bounds M et_m f_m g_m hdinv_m hg_nz.
              have h2i_small : exp 2 (62 - W64.to_uint i{hr}) <= B62.
              * rewrite B62_exp; apply pow2_mono; smt().
              have het1_eq : W64.to_sint (- eta_0{hr}) = -et_m.
              * rewrite w64_sint_N; [rewrite heta_m W_half_eq_2_B62; smt(SafeGCD.B62_pos) | rewrite heta_m //].
              have hu1_eq : W64.to_sint (- u{hr}) = -(W64.to_sint u{hr}).
              * rewrite w64_sint_N; [rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos) | done].
              have hv1_eq : W64.to_sint (- v{hr}) = -(W64.to_sint v{hr}).
              * rewrite w64_sint_N; [rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos) | done].
              exists (dettman_rank et_m f_m g_m) (-et_m) g_m (-f_m) old_z.
              split; [exact hi_pos |].
              split; [exact het1_eq |].
              split; [smt() |].
              have h064 : 0 <= W64.to_uint i{hr} <= 64 by smt().
              split; [exact hg_mod |].
              split; [exact (w64_mod_pow2_neg f{hr} f_m (W64.to_uint i{hr}) h064 hf_mod) |].
              split; [exact hqr_lin |].
              split; [by rewrite hu1_eq hv1_eq; smt() |].
              split; [exact hqr_bd |].
              split; [by rewrite hu1_eq hv1_eq !normrN; exact huv_bd |].
              split; [smt() |].
              split.
              * move=> lim w hlim hw hdvd.
                have hj := dettman_jump_enter M et_m f_m g_m lim w hdinv_m hg_nz hg_odd.
                move: hj => /=; rewrite hslt /= => hjj; exact (hjj hlim hw hdvd).
              split; [exact hg_odd | smt()].
           ++ rewrite /step_b_state.
              move: hseq => [et_m f_m g_m old_z [hi_bd [heta_m [hf_mod [hg_mod [huv_lin [hqr_lin [huv_bd [hqr_bd [hdinv_m [hg_m_imp [hprog [hz_disj hz_ge1]]]]]]]]]]]]].
              rewrite W64.ultE W64.to_uint0 in hcond.
              move: hslt; rewrite W64.sltE w64_to_sint_zero_eq heta_m => hslt.
              have heta_nneg : !(et_m < 0) by exact hslt.
              have hi_pos : 1 <= W64.to_uint i{hr} <= 62 by smt().
              have [hg_nz hg_odd] := hg_m_imp hcond.
              have heta_bds := dettman_inv_eta_bounds M et_m f_m g_m hdinv_m hg_nz.
              have [hM2 [hMW [hf_odd _]]] := hdinv_m.
              exists (dettman_rank et_m f_m g_m) et_m f_m g_m old_z.
              split; [exact hi_pos |].
              split; [done |].
              split; [smt() |].
              split; [exact hf_mod |].
              split; [exact hg_mod |].
              split; [exact huv_lin |].
              split; [exact hqr_lin |].
              split; [exact huv_bd |].
              split; [exact hqr_bd |].
              split; [smt() |].
              split.
              * move=> lim w hlim hw hdvd.
                have hj := dettman_jump_enter M et_m f_m g_m lim w hdinv_m hg_nz hg_odd.
                have heta_f : (et_m < 0) = false by smt().
                move: hj => /=; rewrite heta_f /= => hjj; exact (hjj hlim hw hdvd).
              split; [exact hf_odd | smt()].
        -- seq 2 : (step_b_state M f_i g_i et_i z_var eta_0 f g i u v q r /\
                    W64.to_uint lim = W64.to_sint eta_0 + 1).
           ++ wp; skip => &hr hsb; split; [exact hsb |].
              move: hsb => [R1 et1 f1 g1 old_z [? [heta1 [het1_bd _]]]].
              rewrite W64.to_uintD W64.to_uint1 ?W64_mod modz_small.
              * rewrite -w64_to_sint_nneg; [rewrite heta1; smt() | rewrite heta1 W_eq_4_B62; smt(SafeGCD.B62_pos)].
              by rewrite -w64_to_sint_nneg; [rewrite heta1; smt() | rewrite heta1].
           ++ seq 1 : (step_b_state M f_i g_i et_i z_var eta_0 f g i u v q r /\
                       W64.to_uint lim = min (W64.to_sint eta_0 + 1) (W64.to_uint i)).
              * by if; wp; skip => &hr [[hsb hlim] hcmp]; (split; [exact hsb | move: hcmp; rewrite W64.ultE; smt()]).
              * seq 1 : (step_b_state M f_i g_i et_i z_var eta_0 f g i u v q r /\
                           W64.to_uint lim = min (min (W64.to_sint eta_0 + 1) (W64.to_uint i)) 6).
                -- have h6u : W64.to_uint (W64.of_int 6) = 6 by rewrite w64_to_uint_small // W_eq_4_B62; smt(SafeGCD.B62_pos).
                   by if; wp; skip => &hr [[hsb hlim] hcmp]; (split; [exact hsb | move: hcmp; rewrite W64.ultE h6u; smt()]).
                -- wp; skip => &hr [hsb hlim_u].
                   move: hsb => [R1 et1 f1 g1 old_z [hi_pos [heta1 [het1_bd [hf1_mod [hg1_mod [huv1_lin [hqr1_lin [huv1_bd [hqr1_bd [hR1_le [hjump [hf1_odd [hz_disj hz_ge1]]]]]]]]]]]]]].
                   pose lim_int := min (min (et1 + 1) (W64.to_uint i{hr})) 6.
                   have hlim_eq : W64.to_uint lim{hr} = lim_int by rewrite hlim_u heta1 /lim_int.
                   have hlim3_bd : 1 <= lim_int /\ lim_int <= min (et1 + 1) 6 /\ lim_int <= W64.to_uint i{hr} /\ lim_int <= 6 by rewrite /lim_int; smt().
                   have hl1i : 1 <= lim_int <= W64.to_uint i{hr} by smt().
                   have hi62 : W64.to_uint i{hr} <= 62 by smt().
                   have hl6 : lim_int <= 6 by smt().
                   have hl_min : 1 <= lim_int <= min (et1 + 1) 6 by smt().
                   have hsh_eq : W64.of_int 64 - lim{hr} = W64.of_int (64 - lim_int).
                   * apply W64.to_uint_eq; rewrite W64.to_uintB;
                       [rewrite W64.uleE hlim_eq W64.of_uintK ?W64_mod /lim_int /W; smt() |
                        rewrite hlim_eq !W64.of_uintK ?W64_mod /lim_int /W; smt()].
                   pose w_w := ((f{hr} * f{hr} - W64.of_int 2) * f{hr} * g{hr}) `&`
                               (W64.of_int (-1) `>>` (truncateu8 (W64.of_int 64 - lim{hr}) `&` W8.of_int 63)).
                   have hw_spec := dettman_w_word f{hr} g{hr} f1 g1 lim_int (W64.to_uint i{hr})
                                     hl1i hi62 hl6 hf1_odd hf1_mod hg1_mod.
                   move: hw_spec => /=.
                   rewrite -w64_of_int_neg1 -hsh_eq.
                   have hw_fold : ((f{hr} * f{hr} - W64.of_int 2) * f{hr} * g{hr}) `&`
                                  (W64.of_int (-1) `>>` (truncateu8 (W64.of_int 64 - lim{hr}) `&` W8.of_int 63)) = w_w by done.
                   rewrite hw_fold => [[hw_bd [hw_eq hdvd_lim]]].
                   have hlim0 : 0 <= lim_int by smt().
                   have h2l_pos : 0 < exp 2 lim_int by have := SafeGCD.pow2_ge1 lim_int hlim0; smt().
                   have hpow_next : exp 2 (62 - W64.to_uint i{hr} + lim_int) = exp 2 (62 - W64.to_uint i{hr}) * exp 2 lim_int.
                   * rewrite exprD_nneg; smt().
                   have hpow_sum : exp 2 (62 - W64.to_uint i{hr}) + exp 2 (62 - W64.to_uint i{hr}) * (exp 2 lim_int - 1) = exp 2 (62 - W64.to_uint i{hr} + lim_int).
                   * rewrite hpow_next; ring.
                   have hpow_le_B62 : exp 2 (62 - W64.to_uint i{hr} + lim_int) <= B62.
                   * rewrite B62_exp; apply pow2_mono; smt().
                   have hmul_u_bd : `|W64.to_sint u{hr} * W64.to_uint w_w| <= `|W64.to_sint u{hr}| * (exp 2 lim_int - 1).
                   * rewrite normrM (ger0_norm (W64.to_uint w_w)) 1:/#; apply ler_wpmul2l; smt().
                   have hmul_v_bd : `|W64.to_sint v{hr} * W64.to_uint w_w| <= `|W64.to_sint v{hr}| * (exp 2 lim_int - 1).
                   * rewrite normrM (ger0_norm (W64.to_uint w_w)) 1:/#; apply ler_wpmul2l; smt().
                   have hmul_sum : (`|W64.to_sint u{hr}| + `|W64.to_sint v{hr}|) * (exp 2 lim_int - 1) <= exp 2 (62 - W64.to_uint i{hr}) * (exp 2 lim_int - 1).
                   * by apply ler_wpmul2r; smt().
                   have hq_new : W64.to_sint (q{hr} + u{hr} * w_w) = W64.to_sint q{hr} + W64.to_sint u{hr} * W64.to_uint w_w.
                   * apply (w64_add_mul_sint q{hr} u{hr} w_w (W64.to_sint q{hr}) (W64.to_sint u{hr}) (W64.to_uint w_w)) => //.
                     have h1 : `|W64.to_sint q{hr} + W64.to_sint u{hr} * W64.to_uint w_w| <= `|W64.to_sint q{hr}| + `|W64.to_sint u{hr}| * (exp 2 lim_int - 1) by have := ler_norm_add (W64.to_sint q{hr}) (W64.to_sint u{hr} * W64.to_uint w_w); smt().
                     have hu_l : `|W64.to_sint u{hr}| * (exp 2 lim_int - 1) <= (`|W64.to_sint u{hr}| + `|W64.to_sint v{hr}|) * (exp 2 lim_int - 1) by apply ler_wpmul2r; smt().
                     rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos).
                   have hr_new : W64.to_sint (r{hr} + v{hr} * w_w) = W64.to_sint r{hr} + W64.to_sint v{hr} * W64.to_uint w_w.
                   * apply (w64_add_mul_sint r{hr} v{hr} w_w (W64.to_sint r{hr}) (W64.to_sint v{hr}) (W64.to_uint w_w)) => //.
                     have h1 : `|W64.to_sint r{hr} + W64.to_sint v{hr} * W64.to_uint w_w| <= `|W64.to_sint r{hr}| + `|W64.to_sint v{hr}| * (exp 2 lim_int - 1) by have := ler_norm_add (W64.to_sint r{hr}) (W64.to_sint v{hr} * W64.to_uint w_w); smt().
                     have hv_l : `|W64.to_sint v{hr}| * (exp 2 lim_int - 1) <= (`|W64.to_sint u{hr}| + `|W64.to_sint v{hr}|) * (exp 2 lim_int - 1) by apply ler_wpmul2r; smt().
                     rewrite W_half_eq_2_B62; smt(SafeGCD.B62_pos).
                   have hi_range64 : 0 <= W64.to_uint i{hr} <= 64 by smt().
                   have hg_new_mod : W64.to_uint (g{hr} + f{hr} * w_w) %% exp 2 (W64.to_uint i{hr}) = (g1 + W64.to_uint w_w * f1) %% exp 2 (W64.to_uint i{hr}).
                   * by apply (w64_mod_pow2_add_mul g{hr} f{hr} w_w g1 f1 (W64.to_uint w_w) (W64.to_uint i{hr}) hi_range64 hg1_mod hf1_mod).
                   have hpend_new := hjump lim_int (W64.to_uint w_w) hl_min hw_bd hdvd_lim.
                   have h1_le_i : 0 <= 1 <= W64.to_uint i{hr} by smt().
                   have hg_mod2 : W64.to_uint (g{hr} + f{hr} * w_w) %% 2 = 0.
                   * have hmod1 := mod_pow2_shrink (W64.to_uint (g{hr} + f{hr} * w_w)) (g1 + W64.to_uint w_w * f1) 1 (W64.to_uint i{hr}) h1_le_i hg_new_mod.
                     have hd2 : 2 %| (g1 + W64.to_uint w_w * f1).
                     - have h2l_2 : 2 %| exp 2 lim_int.
                       + have ->: lim_int = 1 + (lim_int - 1) by ring.
                         rewrite exprD_nneg 1:// 1:/# expr1; apply dvdz_mulr; exact dvdzz.
                       exact (dvdz_trans (exp 2 lim_int) _ _ h2l_2 hdvd_lim).
                     move: hmod1 hd2; rewrite expr1 dvdzE => -> -> //.
                   split.
                   * rewrite /var_loop_inv.
                     exists true lim_int R1 et1 f1 (g1 + W64.to_uint w_w * f1) => /=.
                     split; [smt() |].
                     split; [exact heta1 |].
                     split; [exact hf1_mod |].
                     split; [exact hg_new_mod |].
                     split; [exact huv1_lin |].
                     split.
                     - rewrite hq_new hr_new.
                       have ->: (W64.to_sint q{hr} + W64.to_sint u{hr} * W64.to_uint w_w) * f_i +
                                (W64.to_sint r{hr} + W64.to_sint v{hr} * W64.to_uint w_w) * g_i =
                                (W64.to_sint q{hr} * f_i + W64.to_sint r{hr} * g_i) +
                                W64.to_uint w_w * (W64.to_sint u{hr} * f_i + W64.to_sint v{hr} * g_i) by ring.
                       by rewrite hqr1_lin huv1_lin; ring.
                     split; [exact huv1_bd |].
                     split.
                     - rewrite hq_new hr_new hpow_next.
                       have htri : `|W64.to_sint q{hr} + W64.to_sint u{hr} * W64.to_uint w_w| +
                                   `|W64.to_sint r{hr} + W64.to_sint v{hr} * W64.to_uint w_w| <=
                                   (`|W64.to_sint q{hr}| + `|W64.to_sint r{hr}|) +
                                   (`|W64.to_sint u{hr}| + `|W64.to_sint v{hr}|) * (exp 2 lim_int - 1) by have := ler_norm_add (W64.to_sint q{hr}) (W64.to_sint u{hr} * W64.to_uint w_w); have := ler_norm_add (W64.to_sint r{hr}) (W64.to_sint v{hr} * W64.to_uint w_w); smt().
                       have ->: exp 2 (62 - W64.to_uint i{hr}) * exp 2 lim_int =
                                exp 2 (62 - W64.to_uint i{hr}) + exp 2 (62 - W64.to_uint i{hr}) * (exp 2 lim_int - 1) by ring.
                       by smt().
                     - by split; [smt() | split; [exact hR1_le | exact hpend_new]].
                   * case hz_disj => [hz1 | hz_eq].
                     - have h22 := hz_ge1 hz1; have := to_uint_bound (g{hr} + f{hr} * w_w); smt().
                     - rewrite hg_mod2; smt().
  - wp; skip => &hr [# -> -> ->].
    split.
    + rewrite /var_loop_inv.
      exists false 0 0 et_i f_i g_i => /=.
      have h1s : W64.to_sint (W64.of_int 1) = 1 by rewrite w64_to_sint_small // W_half_eq_2_B62; smt(SafeGCD.B62_pos).
      have h0s : W64.to_sint (W64.of_int 0) = 0 by rewrite w64_to_sint_small // W_half_eq_2_B62; smt(SafeGCD.B62_pos).
      rewrite heta_in h1s h0s hinv_i hg_i_nz /=; rewrite /B62 in hf0_w; rewrite /B62 in hg0_w; smt().
    + move=> eta2 f2 g2 i2 q2 r2 u2 v2; split.
      * move=> _ hle0.
        have hi_b := to_uint_bound i2.
        have hg_b := to_uint_bound g2.
        rewrite W64.ultE W64.to_uint0; smt().
      * rewrite /var_loop_inv.
        move=> hdone [pending lim R0 et_s f_s g_s hinv_w].
        rewrite W64.ultE W64.to_uint0 in hdone.
        move: hinv_w => [hi_bd [heta_eq [_ [_ [huv_lin [hqr_lin [huv_bd [hqr_bd [hp_t hp_f]]]]]]]]].
        have hi0 : W64.to_uint i2 = 0 by smt().
        have hnp : !pending by case pending => // hp; have := hp_t hp; smt().
        have hpf : pending = false by smt().
        have [hdinv [_ hprog]] := hp_f hnp.
        have hrank : dettman_rank et_s f_s g_s < dettman_rank et_i f_i g_i by move: hprog; rewrite hi0; smt().
        exists f_s g_s => /=.
        rewrite heta_eq.
        split; [exact hdinv |].
        split; [exact hrank |].
        by move: huv_lin hqr_lin huv_bd hqr_bd; rewrite hpf /= hi0 B62_exp; smt().
qed.

end section K1PubM1d.

section K1PubM1e.

local lemma fp_canon_ll : islossless Secp256k1_point_pub.M.fp_canon.
proof. by proc; islossless. qed.

lemma prime_P_K1 : prime P_K1 by rewrite P_K1_eq; exact prime_P_K1_val.

local lemma dettman_rank_pos (M et f g : int) :
  dettman_inv M et f g => g <> 0 => 0 < dettman_rank et f g.
proof.
  move=> hinv hgz; have := dettman_inv_eta_bounds M et f g hinv hgz.
  by rewrite /dettman_rank hgz /=; case (`|f| = 1 /\ `|g| = 1) => [[hf1 hg1] /= | ? /=]; smt().
qed.

lemma N_K1_le_P_K1 : N_K1 <= P_K1.
proof. by rewrite /N_K1 /C_N_K1 /P_K1 /W4 /W3 /W2 /W. qed.

lemma pub_sg_divsteps_62_var_hoare
  (M et_i f_i g_i : int) (eta_in f0_w g0_w : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_sg_divsteps_62_var :
    eta_0 = eta_in /\ f0 = f0_w /\ g0 = g0_w /\
    dettman_inv M et_i f_i g_i /\
    g_i <> 0 /\
    W64.to_sint eta_in = et_i /\
    W64.to_uint f0_w %% B62 = f_i %% B62 /\
    W64.to_uint g0_w %% B62 = g_i %% B62 ==>
    exists f_o g_o,
      dettman_inv M (W64.to_sint res.`1) f_o g_o /\
      dettman_rank (W64.to_sint res.`1) f_o g_o < dettman_rank et_i f_i g_i /\
      W64.to_sint res.`2 * f_i + W64.to_sint res.`3 * g_i = f_o * B62 /\
      W64.to_sint res.`4 * f_i + W64.to_sint res.`5 * g_i = g_o * B62 /\
      `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
      `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62
  ].
proof.
  case (dettman_inv M et_i f_i g_i /\ g_i <> 0 /\
        W64.to_sint eta_in = et_i /\
        W64.to_uint f0_w %% B62 = f_i %% B62 /\
        W64.to_uint g0_w %% B62 = g_i %% B62) =>
       [[hinv [hg [h1 [h2 h3]]]] | hbad].
  - by conseq (pub_sg_divsteps_62_var_spec M et_i f_i g_i eta_in f0_w g0_w hinv hg h1 h2 h3) => />.
  - by bypr => &m [#]; smt().
qed.

local lemma pub_sg_divsteps_62_var_ll_pre
  (M et_i f_i g_i : int) (eta_in f0_w g0_w : W64.t) :
  phoare [ Secp256k1_point_pub.M.pub_sg_divsteps_62_var :
    eta_0 = eta_in /\ f0 = f0_w /\ g0 = g0_w /\
    dettman_inv M et_i f_i g_i /\
    g_i <> 0 /\
    W64.to_sint eta_in = et_i /\
    W64.to_uint f0_w %% B62 = f_i %% B62 /\
    W64.to_uint g0_w %% B62 = g_i %% B62 ==> true
  ] = 1%r.
proof.
  case (dettman_inv M et_i f_i g_i /\ g_i <> 0 /\
        W64.to_sint eta_in = et_i /\
        W64.to_uint f0_w %% B62 = f_i %% B62 /\
        W64.to_uint g0_w %% B62 = g_i %% B62) =>
       [[hinv [hg [h1 [h2 h3]]]] | hbad].
  - bypr => &m; split; [done | move=> [-> [-> [-> _]]]].
    have hq : Pr[Secp256k1_point_pub.M.pub_sg_divsteps_62_var(eta_in, f0_w, g0_w) @ &m :
                   exists f_o g_o,
                     dettman_inv M (W64.to_sint res.`1) f_o g_o /\
                     dettman_rank (W64.to_sint res.`1) f_o g_o < dettman_rank et_i f_i g_i /\
                     W64.to_sint res.`2 * f_i + W64.to_sint res.`3 * g_i = f_o * B62 /\
                     W64.to_sint res.`4 * f_i + W64.to_sint res.`5 * g_i = g_o * B62 /\
                     `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
                     `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62] = 1%r
      by byphoare (pub_sg_divsteps_62_var_spec M et_i f_i g_i eta_in f0_w g0_w hinv hg h1 h2 h3) => //=.
    have hsub : Pr[Secp256k1_point_pub.M.pub_sg_divsteps_62_var(eta_in, f0_w, g0_w) @ &m :
                     exists f_o g_o,
                       dettman_inv M (W64.to_sint res.`1) f_o g_o /\
                       dettman_rank (W64.to_sint res.`1) f_o g_o < dettman_rank et_i f_i g_i /\
                       W64.to_sint res.`2 * f_i + W64.to_sint res.`3 * g_i = f_o * B62 /\
                       W64.to_sint res.`4 * f_i + W64.to_sint res.`5 * g_i = g_o * B62 /\
                       `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
                       `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62] <=
                Pr[Secp256k1_point_pub.M.pub_sg_divsteps_62_var(eta_in, f0_w, g0_w) @ &m : true]
      by rewrite Pr[mu_sub].
    have hle : Pr[Secp256k1_point_pub.M.pub_sg_divsteps_62_var(eta_in, f0_w, g0_w) @ &m : true] <= 1%r
      by rewrite Pr[mu_le1].
    by smt().
  - by bypr => &m; split; [done | move=> [#]; smt()].
qed.

lemma pub_sg62_update_fg_one_hoare
  (f0 g0 : W64.t Array5.t) (u0 v0 : W64.t) (target : int) :
  hoare [ Secp256k1_point_pub.M.pub_sg62_update_fg_one :
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\
    wf5s f0 /\ wf5s g0 /\
    `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 /\
    W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target /\
    `|target| <= P_K1 ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  case (wf5s f0 /\ wf5s g0 /\
        `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 /\
        W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target /\
        `|target| <= P_K1) =>
       [[h1 [h2 [h3 [h4 h5]]]] | hbad].
  - by conseq (pub_sg62_update_fg_one_spec f0 g0 u0 v0 target h1 h2 h3 h4 h5) => />.
  - by bypr => &m [#]; smt().
qed.

lemma pub_sg62_update_de_one_hoare_pre
  (M : int) (mp0 : W64.t Array6.t) (d0 e0 : W64.t Array5.t) (u0 v0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_sg62_update_de_one :
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ mp = mp0 /\
    0 < M /\ M < W4 /\ M %% 2 <> 0 /\
    (forall k, 0 <= k < 4 => W64.to_uint mp0.[k] < B62) /\
    val5s mp0.[0] mp0.[1] mp0.[2] mp0.[3] mp0.[4] = M /\
    W64.to_uint mp0.[5] < B62 /\
    (M * W64.to_uint mp0.[5]) %% B62 = 1 /\
    wf5s d0 /\ wf5s e0 /\
    -2 * M < val5s_arr d0 < M /\
    -2 * M < val5s_arr e0 < M /\
    `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 ==>
    wf5s res /\
    -2 * M < val5s_arr res < M /\
    (B62 * val5s_arr res) %% M =
      (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) %% M /\
    (val5s_arr d0 = 0 /\ W64.to_sint v0 = 0 => val5s_arr res = 0)
  ].
proof.
  case (0 < M /\ M < W4 /\ M %% 2 <> 0 /\
        (forall k, 0 <= k < 4 => W64.to_uint mp0.[k] < B62) /\
        val5s mp0.[0] mp0.[1] mp0.[2] mp0.[3] mp0.[4] = M /\
        W64.to_uint mp0.[5] < B62 /\
        (M * W64.to_uint mp0.[5]) %% B62 = 1 /\
        wf5s d0 /\ wf5s e0 /\
        -2 * M < val5s_arr d0 < M /\
        -2 * M < val5s_arr e0 < M /\
        `|W64.to_sint u0| + `|W64.to_sint v0| <= B62) =>
       [[h1 [h2 [h3 [h4 [h5 [h6 [h7 [h8 [h9 [h10 [h11 h12]]]]]]]]]]] | hbad].
  - by conseq (pub_sg62_update_de_one_hoare M mp0 d0 e0 u0 v0 h1 h2 h3 h4 h5 h6 h7 h8 h9 h10 h11 h12) => />.
  - by bypr => &m [#]; smt().
qed.

local lemma pub_sg62_update_de_one_ll : islossless Secp256k1_point_pub.M.pub_sg62_update_de_one.
proof. by proc; inline *; islossless. qed.

local lemma pub_sg62_update_de_one_hoare_true :
  hoare [ Secp256k1_point_pub.M.pub_sg62_update_de_one : true ==> true ].
proof. by conseq pub_sg62_update_de_one_ll. qed.

local lemma pub_sg62_update_fg_one_ll : islossless Secp256k1_point_pub.M.pub_sg62_update_fg_one.
proof. by proc; inline *; islossless. qed.

local lemma or2_zero_iff (a b : W64.t) :
  (a `|` b = W64.zero) <=> (a = W64.zero /\ b = W64.zero).
proof.
  split => [h | [-> ->]].
  - split; apply W64.wordP => i hi; rewrite W64.zerowE //=;
      have := W64.wordP (a `|` b) W64.zero; move=> [h0 _];
      have := h0 h i hi; rewrite W64.orwE W64.zerowE //; smt().
  - by rewrite W64.or0w.
qed.

lemma or4_zero_iff (a b c d : W64.t) :
  ((((a `|` b) `|` c) `|` d) = W64.zero) <=>
  (a = W64.zero /\ b = W64.zero /\ c = W64.zero /\ d = W64.zero).
proof. by rewrite !or2_zero_iff; smt(). qed.

local lemma or5_zero_iff (a b c d e : W64.t) :
  (((((a `|` b) `|` c) `|` d) `|` e) = W64.zero) <=>
  (a = W64.zero /\ b = W64.zero /\ c = W64.zero /\ d = W64.zero /\ e = W64.zero).
proof. by rewrite !or2_zero_iff; smt(). qed.

lemma val4_zero_iff (x : W64.t Array4.t) :
  (x.[0] = W64.zero /\ x.[1] = W64.zero /\ x.[2] = W64.zero /\ x.[3] = W64.zero) <=>
  val4_arr x = 0.
proof.
  split => [[h0 [h1 [h2 h3]]] | hz].
  - by rewrite /val4_arr /val4 h0 h1 h2 h3 !W64.to_uint0.
  - have hbd0 := to_uint_bound x.[0].
    have hbd1 := to_uint_bound x.[1].
    have hbd2 := to_uint_bound x.[2].
    have hbd3 := to_uint_bound x.[3].
    move: hz; rewrite /val4_arr /val4 /W3 /W2 /W => hz.
    rewrite !W64.to_uint_eq !W64.to_uint0; smt().
qed.

lemma wf5s_zero_iff (a : W64.t Array5.t) :
  wf5s a =>
  (((((a.[0] `|` a.[1]) `|` a.[2]) `|` a.[3]) `|` a.[4]) = W64.zero <=>
   val5s_arr a = 0).
proof.
  move=> [hlow h4]; rewrite or5_zero_iff.
  have hlo := val5s_low4_bounds a.[0] a.[1] a.[2] a.[3]
                (hlow 0 _) (hlow 1 _) (hlow 2 _) (hlow 3 _) => //.
  split => [[h0 [h1 [h2 [h3 ha4]]]] | hz].
  - by rewrite /val5s_arr /val5s h0 h1 h2 h3 ha4 !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=.
  - have h4_0 : W64.to_sint a.[4] = 0.
    + move: hz; rewrite /val5s_arr /val5s; smt(B62_pos).
    have ha4_0 : a.[4] = W64.zero.
    + by apply W64.to_uint_eq; rewrite W64.to_uint0 -(w64_to_sint_nneg a.[4]) 1:h4_0 // h4_0.
    have hlow_sum :
      W64.to_uint a.[0] + B62 * W64.to_uint a.[1] +
      B62_2 * W64.to_uint a.[2] + B62_3 * W64.to_uint a.[3] = 0.
    + by move: hz; rewrite /val5s_arr /val5s h4_0 /=; smt().
    have h0b := to_uint_bound a.[0].
    have h1b := to_uint_bound a.[1].
    have h2b := to_uint_bound a.[2].
    have h3b := to_uint_bound a.[3].
    have hpos1 : 0 < B62 by exact B62_pos.
    have hpos2 : 0 < B62_2 by rewrite /B62_2 /B62.
    have hpos3 : 0 < B62_3 by rewrite /B62_3 /B62_2 /B62.
    rewrite !W64.to_uint_eq !W64.to_uint0 ha4_0 /=.
    smt().
qed.

pred modinv_mp_ok (M : int) (mp : W64.t Array6.t) =
  (forall k, 0 <= k < 4 => W64.to_uint mp.[k] < B62) /\
  0 <= W64.to_sint mp.[4] <= 255 /\
  val5s mp.[0] mp.[1] mp.[2] mp.[3] mp.[4] = M /\
  W64.to_uint mp.[5] < B62 /\
  (M * W64.to_uint mp.[5]) %% B62 = 1.

lemma pub_modinv62_fn_ll : islossless Secp256k1_point_pub.M.pub_modinv62_fn.
proof.
  proc.
  exists* in_p, is_fn; elim* => in0 is_fn0.
  pose M := if is_fn0 = W64.zero then P_K1 else N_K1.
  pose a_c := val4_arr in0 %% M.
  have hM_pr : prime M by rewrite /M; case (is_fn0 = W64.zero) => _; [exact prime_P_K1 | exact prime_N_K1].
  have hM_pos : 0 < M by move: hM_pr => [? _]; smt().
  have hM_2 : 2 < M by rewrite /M; case (is_fn0 = W64.zero) => _; [rewrite /P_K1 /W4 /W3 /W2 /W | rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W].
  have hM_W4 : M < W4 by rewrite /M; case (is_fn0 = W64.zero) => _; [exact P_K1_lt_W4 | exact N_K1_lt_W4].
  have hM_le_P : M <= P_K1 by rewrite /M; case (is_fn0 = W64.zero) => _; [smt() | exact N_K1_le_P_K1].
  have ha_bnd : 0 <= a_c < M by rewrite /a_c modz_cmp 1:/#.
  seq 22 : true 1%r 1%r 0%r _ (
    modinv_mp_ok M mp /\
    t0 = out_p.[0] /\ t1 = out_p.[1] /\ t2 = out_p.[2] /\ t3 = out_p.[3] /\
    val4_arr out_p = a_c /\
    g_or = (((t0 `|` t1) `|` t2) `|` t3) /\
    (g_or = W64.zero <=> a_c = 0)
  ) => //.
  - (* hoare setup *)
    seq 13 : (in_p = in0 /\ is_fn = is_fn0 /\ x0 = in0).
    + while (in_p = in0 /\ is_fn = is_fn0 /\ 0 <= j <= 4 /\ (forall k, 0 <= k < j => x0.[k] = in_p.[k])).
      * wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
        split; [exact h1 | split; [exact h2 | split; [smt() | move=> k hk; rewrite get_setE; smt()]]].
      * wp; skip => &hr [[h1 h2] _] /=; split; [smt() |].
        move=> j1 x0_1 hj1_ge [hin [his [hj1 hx0]]].
        split; [exact hin | split; [exact his | by apply Array4.ext_eq => k hk; rewrite hx0; smt()]].
    + seq 1 : (modinv_mp_ok M mp /\ val4_arr out_p = a_c).
      * if.
        -- while (0 <= j <= 4 /\ (forall k, 0 <= k < j => out_p.[k] = x1.[k]) /\ val4_arr x1 = val4_arr in0 %% P_K1 /\ modinv_mp_ok M mp).
           ++ wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
              split; [smt() | split; [move=> k hk; rewrite get_setE; smt() | split; [exact h3 | exact h4]]].
           ++ wp; call (fp_canon_hoare in0).
              wp; skip => &hr [[hin [his hx0]] hc] /=.
              split; [exact hx0 |].
              move=> _ r1 [hr1_bd hr1_val].
              have hM_P : M = P_K1 by rewrite /M -his hc.
              have hmp_bd0 : W64.to_uint (W64.of_int K1_P_L0) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp_bd1 : W64.to_uint (W64.of_int K1_P_L123) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp4_bd : 0 <= W64.to_sint (W64.of_int K1_P_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
              have hmp5_bd : W64.to_uint (W64.of_int K1_P_INV62) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              split.
              ** split; [smt() | split; [by rewrite hr1_val P_K1_eq |]].
                 rewrite /modinv_mp_ok hM_P.
                 split; [move=> k hk; rewrite !get_setE //; smt() |].
                 split; [by rewrite !get_setE //= hmp4_bd |].
                 split; [rewrite !get_setE //=; exact P_K1_5limbs |].
                 split; [by rewrite !get_setE //= hmp5_bd |].
                 rewrite !get_setE //= W64.of_uintK ?W64_mod (modz_small K1_P_INV62 W).
              ** move=> j2 out2 hj2_ge [hj2 [hout [hx1 hmp]]].
                 have hout_eq : out2 = r1 by apply Array4.ext_eq => k hk; rewrite hout; smt().
                 by rewrite hmp hout_eq /a_c hM_P hx1.
        -- while (0 <= j <= 4 /\ (forall k, 0 <= k < j => out_p.[k] = x1.[k]) /\ val4_arr x1 = val4_arr in0 %% N_K1 /\ modinv_mp_ok M mp).
           ++ wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
              split; [smt() | split; [move=> k hk; rewrite get_setE; smt() | split; [exact h3 | exact h4]]].
           ++ wp; call (fn_canon_hoare in0).
              wp; skip => &hr [[hin [his hx0]] hc] /=.
              split; [exact hx0 |].
              move=> _ r1 [hr1_bd hr1_val].
              have hM_N : M = N_K1 by rewrite /M -his hc.
              have hmp_bd0 : W64.to_uint (W64.of_int K1_N_L0) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp_bd1 : W64.to_uint (W64.of_int K1_N_L1) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp_bd2 : W64.to_uint (W64.of_int K1_N_L2) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp_bd3 : W64.to_uint (W64.of_int K1_N_L3) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              have hmp4_bd : 0 <= W64.to_sint (W64.of_int K1_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
              have hmp5_bd : W64.to_uint (W64.of_int K1_N_INV62) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
              split.
              ** split; [smt() | split; [by rewrite hr1_val N_K1_eq |]].
                 rewrite /modinv_mp_ok hM_N.
                 split; [move=> k hk; rewrite !get_setE //; smt() |].
                 split; [by rewrite !get_setE //= hmp4_bd |].
                 split; [rewrite !get_setE //=; exact N_K1_5limbs |].
                 split; [by rewrite !get_setE //= hmp5_bd |].
                 rewrite !get_setE //= W64.of_uintK ?W64_mod (modz_small K1_N_INV62 W).
              ** move=> j2 out2 hj2_ge [hj2 [hout [hx1 hmp]]].
                 have hout_eq : out2 = r1 by apply Array4.ext_eq => k hk; rewrite hout; smt().
                 by rewrite hmp hout_eq /a_c hM_N hx1.
      * wp; skip => &hr [hmp ha].
        split; [exact hmp |].
        split; [done | split; [done | split; [done | split; [done |]]]].
        split; [exact ha |].
        split; [done | by rewrite or4_zero_iff val4_zero_iff ha].
  - (* ll setup *)
    seq 13 : true 1%r 1%r 0%r _ (true) => //.
    + while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
    + wp; if.
      * while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; call fp_canon_ll; wp; skip => />; smt()].
      * while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; call fn_canon_ll; wp; skip => />; smt()].
  - (* ll main *)
    if; first by wp; skip.
    seq 42 : true 1%r 1%r 0%r _ (
      wf5s f /\ wf5s g /\
      dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
      (g_or = W64.zero <=> val5s_arr g = 0)
    ) => //.
    + (* hoare else setup *)
      wp; while (0 <= j <= 5 /\ (forall k, 0 <= k < j => f.[k] = mp.[k])).
      * wp; skip => &hr [[hj hcp] hlt]; split; [smt() | move=> k hk; rewrite get_setE; smt()].
      * wp; skip => &hr [[hmp [ht0 [ht1 [ht2 [ht3 [hval [hgor hgor0]]]]]]] hgnz] /=.
        have ha_pos : 0 < a_c < M by smt().
        have hup := unpack4to5_spec t0{hr} t1{hr} t2{hr} t3{hr}.
        move: hup => /=; rewrite /M62 /M62_int /= => [[hg0 [hg1 [hg2 [hg3 [hg4 hgval]]]]]].
        have hgval_ac : val5s
          (t0{hr} `&` W64.of_int 4611686018427387903)
          (((t0{hr} `>>` W8.of_int 62) `|` (t1{hr} `<<` W8.of_int 2)) `&` W64.of_int 4611686018427387903)
          (((t1{hr} `>>` W8.of_int 60) `|` (t2{hr} `<<` W8.of_int 4)) `&` W64.of_int 4611686018427387903)
          (((t2{hr} `>>` W8.of_int 58) `|` (t3{hr} `<<` W8.of_int 6)) `&` W64.of_int 4611686018427387903)
          (t3{hr} `>>` W8.of_int 56) = a_c.
        - rewrite hgval ht0 ht1 ht2 ht3; exact hval.
        split; [smt() |].
        move=> f1 j1 hj1_ge [hj1 hf_cp].
        have hf_cp5 : forall k, 0 <= k < 5 => f1.[k] = mp{hr}.[k] by move=> k hk; rewrite hf_cp; smt().
        have [hmp_lt [hmp4_bd [hmp_val _]]] := hmp.
        have hwff : wf5s f1 by rewrite /wf5s; split => [k hk |]; [rewrite hf_cp5 1:/#; exact (hmp_lt k hk) | rewrite hf_cp5 //; smt()].
        have hvf : val5s_arr f1 = M by rewrite /val5s_arr !hf_cp5 //; exact hmp_val.
        have hvg_eq :
          val5s_arr g{hr}.[0 <- t0{hr} `&` W64.of_int 4611686018427387903]
                          .[1 <- ((t0{hr} `>>` W8.of_int 62) `|` (t1{hr} `<<` W8.of_int 2)) `&` W64.of_int 4611686018427387903]
                          .[2 <- ((t1{hr} `>>` W8.of_int 60) `|` (t2{hr} `<<` W8.of_int 4)) `&` W64.of_int 4611686018427387903]
                          .[3 <- ((t2{hr} `>>` W8.of_int 58) `|` (t3{hr} `<<` W8.of_int 6)) `&` W64.of_int 4611686018427387903]
                          .[4 <- t3{hr} `>>` W8.of_int 56] = a_c
          by rewrite /val5s_arr !get_setE //= hgval_ac.
        have heta_m1 : W64.to_sint (W64.of_int (-1)) = -1
          by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
        split; [exact hwff |].
        split; [rewrite /wf5s; split => [k hk |]; rewrite !get_setE //; smt() |].
        split; [rewrite hvf hvg_eq heta_m1; exact (dettman_inv_init M a_c hM_pr hM_2 hM_W4 ha_pos) |].
        by rewrite hvg_eq; smt().
    + (* ll else setup *)
      wp; while true (5 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
    + (* ll outer while + wp straight-line normalization *)
      wp.
      while (
        wf5s f /\ wf5s g /\
        dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
        (g_or = W64.zero <=> val5s_arr g = 0)
      ) (dettman_rank (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g)).
      * move=> z_var.
        seq 4 : true 1%r 1%r 0%r _ (
          wf5s f /\ wf5s g /\
          exists f_o g_o,
            dettman_inv M (W64.to_sint eta_0) f_o g_o /\
            dettman_rank (W64.to_sint eta_0) f_o g_o < z_var /\
            W64.to_sint u * val5s_arr f + W64.to_sint v * val5s_arr g = f_o * B62 /\
            W64.to_sint q * val5s_arr f + W64.to_sint r * val5s_arr g = g_o * B62 /\
            `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
            `|W64.to_sint q| + `|W64.to_sint r| <= B62
        ) => //.
        -- (* hoare divsteps *)
           exists* s_eta, f, g; elim* => eta_w f_w g_w.
           call (pub_sg_divsteps_62_var_hoare M (W64.to_sint eta_w) (val5s_arr f_w) (val5s_arr g_w) eta_w f_w.[0] g_w.[0]).
           wp; skip => &hr [[-> [-> ->]] [[[hwff [hwfg [hdinv hgor]]] hgnz] hz_eq]] /=.
           have hg_nz : val5s_arr g{hr} <> 0 by smt().
           have [hf_lo _] := hwff; have hf0 : W64.to_uint f{hr}.[0] < B62 by apply hf_lo.
           have [hg_lo _] := hwfg; have hg0 : W64.to_uint g{hr}.[0] < B62 by apply hg_lo.
           have hmod_f : W64.to_uint f{hr}.[0] %% B62 = val5s_arr f{hr} %% B62
             by rewrite (val5s_mod_B62 f{hr} hwff) modz_small; smt(W64.to_uint_cmp).
           have hmod_g : W64.to_uint g{hr}.[0] %% B62 = val5s_arr g{hr} %% B62
             by rewrite (val5s_mod_B62 g{hr} hwfg) modz_small; smt(W64.to_uint_cmp).
           split; [by rewrite hdinv hg_nz hmod_f hmod_g |].
           move=> _ [eta' u' v' q' r'] [f_o g_o [hdinv' [hrank' [hlin1 [hlin2 [hbd1 hbd2]]]]]] /=.
           split; [exact hwff | split; [exact hwfg | exists f_o g_o]].
           by split; [exact hdinv' | split; [rewrite -hz_eq; exact hrank' | split; [exact hlin1 | split; [exact hlin2 | split; [exact hbd1 | exact hbd2]]]]].
        -- (* ll divsteps *)
           exists* s_eta, f, g; elim* => eta_w f_w g_w.
           call (pub_sg_divsteps_62_var_ll_pre M (W64.to_sint eta_w) (val5s_arr f_w) (val5s_arr g_w) eta_w f_w.[0] g_w.[0]).
           wp; skip => &hr [[-> [-> ->]] [[[hwff [hwfg [hdinv hgor]]] hgnz] _]] /=.
           have hg_nz : val5s_arr g{hr} <> 0 by smt().
           have [hf_lo _] := hwff; have hf0 : W64.to_uint f{hr}.[0] < B62 by apply hf_lo.
           have [hg_lo _] := hwfg; have hg0 : W64.to_uint g{hr}.[0] < B62 by apply hg_lo.
           have hmod_f : W64.to_uint f{hr}.[0] %% B62 = val5s_arr f{hr} %% B62
             by rewrite (val5s_mod_B62 f{hr} hwff) modz_small; smt(W64.to_uint_cmp).
           have hmod_g : W64.to_uint g{hr}.[0] %% B62 = val5s_arr g{hr} %% B62
             by rewrite (val5s_mod_B62 g{hr} hwfg) modz_small; smt(W64.to_uint_cmp).
           by rewrite hdinv hg_nz hmod_f hmod_g.
        -- (* stmts 5..16 *)
           seq 9 : true 1%r 1%r 0%r _ (
             wf5s nf /\ wf5s ng /\
             dettman_inv M (W64.to_sint s_eta) (val5s_arr nf) (val5s_arr ng) /\
             dettman_rank (W64.to_sint s_eta) (val5s_arr nf) (val5s_arr ng) < z_var
           ) => //.
           ++ (* hoare updates *)
              exists* f, g, u, v, q, r; elim* => f_w g_w u_w v_w q_w r_w.
              move=> f_o g_o.
              pose tg_f := (W64.to_sint u_w * val5s_arr f_w + W64.to_sint v_w * val5s_arr g_w) %/ B62.
              pose tg_g := (W64.to_sint q_w * val5s_arr f_w + W64.to_sint r_w * val5s_arr g_w) %/ B62.
              call (pub_sg62_update_fg_one_hoare f_w g_w q_w r_w tg_g).
              call pub_sg62_update_de_one_hoare_true.
              wp; call (pub_sg62_update_fg_one_hoare f_w g_w u_w v_w tg_f).
              call pub_sg62_update_de_one_hoare_true.
              wp; skip => &hr [[hf_eq [hg_eq [hu_eq [hv_eq [hq_eq hr_eq]]]]] [hwff [hwfg [hdinv' [hrank' [hlin1 [hlin2 [hbd1 hbd2]]]]]]]] /=.
              have hlin1' : W64.to_sint u{hr} * val5s_arr f{hr} + W64.to_sint v{hr} * val5s_arr g{hr} = B62 * f_o by rewrite hlin1 mulrC.
              have hlin2' : W64.to_sint q{hr} * val5s_arr f{hr} + W64.to_sint r{hr} * val5s_arr g{hr} = B62 * g_o by rewrite hlin2 mulrC.
              have htg_f : tg_f = f_o by rewrite /tg_f hf_eq hg_eq hu_eq hv_eq hlin1' (mulrC B62 f_o) mulzK; smt(B62_pos).
              have htg_g : tg_g = g_o by rewrite /tg_g hf_eq hg_eq hq_eq hr_eq hlin2' (mulrC B62 g_o) mulzK; smt(B62_pos).
              have hf_o_P : `|f_o| <= P_K1 by move: hdinv' => [_ [_ [_ [_ [? _]]]]]; smt().
              have hg_o_P : `|g_o| <= P_K1 by move: hdinv' => [_ [_ [_ [_ [_ [? _]]]]]]; smt().
              move: hf_eq hg_eq hu_eq hv_eq hq_eq hr_eq => -> -> -> -> -> ->.
              split; [by rewrite hwff hwfg hbd1 htg_f hlin1' hf_o_P | move=> _ nf' [hwf_nf hnf_v] /=].
              split; [by rewrite hwff hwfg hbd2 htg_g hlin2' hg_o_P | move=> _ ng' [hwf_ng hng_v] /=].
              rewrite htg_f in hnf_v; rewrite htg_g in hng_v.
              rewrite hnf_v hng_v.
              by split; [exact hwf_nf | split; [exact hwf_ng | split; [exact hdinv' | exact hrank']]].
           ++ (* ll updates *)
              call pub_sg62_update_fg_one_ll; call pub_sg62_update_de_one_ll; wp.
              call pub_sg62_update_fg_one_ll; call pub_sg62_update_de_one_ll; by wp; skip.
           ++ (* copy 5 + g_or *)
              conseq (: true ==> true)
                     (: wf5s nf /\ wf5s ng /\
                        dettman_inv M (W64.to_sint s_eta) (val5s_arr nf) (val5s_arr ng) /\
                        dettman_rank (W64.to_sint s_eta) (val5s_arr nf) (val5s_arr ng) < z_var ==>
                        (wf5s f /\ wf5s g /\
                         dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
                         (g_or = W64.zero <=> val5s_arr g = 0)) /\
                        dettman_rank (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) < z_var) => //;
                last by wp; while true (5 - j); [move=> zz; wp; skip => />; smt() | wp; skip => />; smt()].
              rcondt 3; [by wp; skip |].
              rcondt 13; [by wp; skip |].
              rcondt 23; [by wp; skip |].
              rcondt 33; [by wp; skip |].
              rcondt 43; [by wp; skip |].
              rcondf 53; [by wp; skip |].
              wp; skip => &hr [hwfnf [hwfng [hdinv hrank]]] /=.
              have heq_f : f{hr}.[0 <- nf{hr}.[0]].[1 <- nf{hr}.[1]].[2 <- nf{hr}.[2]].[3 <- nf{hr}.[3]].[4 <- nf{hr}.[4]] = nf{hr}
                by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
              have heq_g : g{hr}.[0 <- ng{hr}.[0]].[1 <- ng{hr}.[1]].[2 <- ng{hr}.[2]].[3 <- ng{hr}.[3]].[4 <- ng{hr}.[4]] = ng{hr}
                by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
              have hor0 : (((((W64.zero `|` ng{hr}.[0]) `|` ng{hr}.[1]) `|` ng{hr}.[2]) `|` ng{hr}.[3]) `|` ng{hr}.[4]) =
                          ((((ng{hr}.[0] `|` ng{hr}.[1]) `|` ng{hr}.[2]) `|` ng{hr}.[3]) `|` ng{hr}.[4])
                by rewrite W64.or0w.
              rewrite heq_f heq_g hor0 (wf5s_zero_iff ng{hr} hwfng).
              by split; [split; [exact hwfnf | split; [exact hwfng | split; [exact hdinv | done]]] | exact hrank].
      * skip => &hr Hpre; split; [exact Hpre |].
        by progress; smt(dettman_rank_pos).
qed.

end section K1PubM1e.

section K1PubM1f.

lemma pub_modinv62_fn_hoare (out0 in0 : W64.t Array4.t) (is_fn0 : W64.t) :
  let M = if is_fn0 = W64.zero then P_K1 else N_K1 in
  hoare [ Secp256k1_point_pub.M.pub_modinv62_fn :
    out_p = out0 /\ in_p = in0 /\ is_fn = is_fn0 ==>
    0 <= val4_arr res < M /\
    (let a_c = val4_arr in0 %% M in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% M = 1))
  ].
proof.
  move=> M /=.
  have hM_pr : prime M by rewrite /M; case (is_fn0 = W64.zero) => _; [exact prime_P_K1 | exact prime_N_K1].
  have hM_pos : 0 < M by move: hM_pr => [? _]; smt().
  have hM_2 : 2 < M by rewrite /M; case (is_fn0 = W64.zero) => _; [rewrite /P_K1 /W4 /W3 /W2 /W | rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W].
  have hM_odd : M %% 2 <> 0 by rewrite /M; case (is_fn0 = W64.zero) => _; [exact P_K1_odd | exact N_K1_odd].
  have hM_W4 : M < W4 by rewrite /M; case (is_fn0 = W64.zero) => _; [exact P_K1_lt_W4 | exact N_K1_lt_W4].
  have hM_le_P : M <= P_K1 by rewrite /M; case (is_fn0 = W64.zero) => _; [smt() | exact N_K1_le_P_K1].
  have ha_c_ex : exists a_c, a_c = val4_arr in0 %% M by exists (val4_arr in0 %% M).
  case ha_c_ex => a_c ha_c.
  have ha_bnd : 0 <= a_c < M by rewrite ha_c; have := modz_cmp (val4_arr in0) M hM_pos; smt().
  proc.
  seq 13 : (in_p = in0 /\ is_fn = is_fn0 /\ x0 = in0).
  - while (in_p = in0 /\ is_fn = is_fn0 /\ 0 <= j <= 4 /\ (forall k, 0 <= k < j => x0.[k] = in_p.[k])).
    + wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
      split; [exact h1 | split; [exact h2 | split; [smt() | move=> k hk; rewrite get_setE; smt()]]].
    + wp; skip => &hr [? [hin his]] /=; split; [smt() |].
      move=> j1 x0_1 hj1_ge [hin2 [his2 [hj1 hx0]]].
      split; [exact hin2 | split; [exact his2 | by apply Array4.ext_eq => k hk; rewrite hx0; smt()]].
  seq 9 : (
    modinv_mp_ok M mp /\
    t0 = out_p.[0] /\ t1 = out_p.[1] /\ t2 = out_p.[2] /\ t3 = out_p.[3] /\
    val4_arr out_p = a_c /\
    g_or = (((t0 `|` t1) `|` t2) `|` t3) /\
    (g_or = W64.zero <=> a_c = 0)
  ).
  - wp; seq 1 : (modinv_mp_ok M mp /\ val4_arr out_p = a_c).
    + if.
      * while (0 <= j <= 4 /\ (forall k, 0 <= k < j => out_p.[k] = x1.[k]) /\ val4_arr x1 = val4_arr in0 %% P_K1 /\ modinv_mp_ok M mp).
        -- wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
           split; [smt() | split; [move=> k hk; rewrite get_setE; smt() | split; [exact h3 | exact h4]]].
        -- wp; call (fp_canon_hoare in0).
           wp; skip => &hr [[hin [his hx0]] hc] /=.
           split; [exact hx0 |].
           move=> _ r1 [hr1_bd hr1_val].
           have hM_P : M = P_K1 by rewrite /M -his hc.
           have hmp_bd0 : W64.to_uint (W64.of_int K1_P_L0) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp_bd1 : W64.to_uint (W64.of_int K1_P_L123) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp4_bd : 0 <= W64.to_sint (W64.of_int K1_P_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
           have hmp5_bd : W64.to_uint (W64.of_int K1_P_INV62) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           split.
           ++ split; [smt() | split; [by rewrite hr1_val P_K1_eq |]].
              rewrite /modinv_mp_ok hM_P.
              split; [move=> k hk; rewrite !get_setE //; smt() |].
              split; [by rewrite !get_setE //= hmp4_bd |].
              split; [rewrite !get_setE //=; exact P_K1_5limbs |].
              split; [by rewrite !get_setE //= hmp5_bd |].
              rewrite !get_setE //= W64.of_uintK ?W64_mod (modz_small K1_P_INV62 W).
           ++ move=> j2 out2 hj2_ge [hj2 [hout [hx1 hmp]]].
              have hout_eq : out2 = r1 by apply Array4.ext_eq => k hk; rewrite hout; smt().
              by rewrite hmp hout_eq ha_c hM_P hx1.
      * while (0 <= j <= 4 /\ (forall k, 0 <= k < j => out_p.[k] = x1.[k]) /\ val4_arr x1 = val4_arr in0 %% N_K1 /\ modinv_mp_ok M mp).
        -- wp; skip => &hr [[h1 [h2 [h3 h4]]] h5].
           split; [smt() | split; [move=> k hk; rewrite get_setE; smt() | split; [exact h3 | exact h4]]].
        -- wp; call (fn_canon_hoare in0).
           wp; skip => &hr [[hin [his hx0]] hc] /=.
           split; [exact hx0 |].
           move=> _ r1 [hr1_bd hr1_val].
           have hM_N : M = N_K1 by rewrite /M -his hc.
           have hmp_bd0 : W64.to_uint (W64.of_int K1_N_L0) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp_bd1 : W64.to_uint (W64.of_int K1_N_L1) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp_bd2 : W64.to_uint (W64.of_int K1_N_L2) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp_bd3 : W64.to_uint (W64.of_int K1_N_L3) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           have hmp4_bd : 0 <= W64.to_sint (W64.of_int K1_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
           have hmp5_bd : W64.to_uint (W64.of_int K1_N_INV62) < B62 by rewrite W64.of_uintK ?W64_mod /W /B62.
           split.
           ++ split; [smt() | split; [by rewrite hr1_val N_K1_eq |]].
              rewrite /modinv_mp_ok hM_N.
              split; [move=> k hk; rewrite !get_setE //; smt() |].
              split; [by rewrite !get_setE //= hmp4_bd |].
              split; [rewrite !get_setE //=; exact N_K1_5limbs |].
              split; [by rewrite !get_setE //= hmp5_bd |].
              rewrite !get_setE //= W64.of_uintK ?W64_mod (modz_small K1_N_INV62 W).
           ++ move=> j2 out2 hj2_ge [hj2 [hout [hx1 hmp]]].
              have hout_eq : out2 = r1 by apply Array4.ext_eq => k hk; rewrite hout; smt().
              by rewrite hmp hout_eq ha_c hM_N hx1.
    + skip => &hr [hmp ha].
      split; [exact hmp |].
      split; [done | split; [done | split; [done | split; [done |]]]].
      split; [exact ha |].
      split; [done | by rewrite or4_zero_iff val4_zero_iff ha].
  - if.
    + wp; skip => &hr [[hmp [ht0 [ht1 [ht2 [ht3 [hval [hgor hgor0]]]]]]] hcmp] /=.
      have hac0 : a_c = 0 by smt().
      have hres0 : val4_arr out_p{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero] = 0
        by rewrite -val4_zero_iff !get_setE.
      by rewrite hres0 /= -ha_c hac0; smt().
    + seq 42 : (
        modinv_mp_ok M mp /\
        wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
        dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
        (g_or = W64.zero <=> val5s_arr g = 0) /\
        -2 * M < val5s_arr d < M /\
        -2 * M < val5s_arr e < M /\
        (val5s_arr d * a_c) %% M = val5s_arr f %% M /\
        (val5s_arr e * a_c) %% M = val5s_arr g %% M
      ).
      * wp; while (0 <= j <= 5 /\ (forall k, 0 <= k < j => f.[k] = mp.[k])).
        -- wp; skip => &hr [[hj hcp] hlt]; split; [smt() | move=> k hk; rewrite get_setE; smt()].
        -- wp; skip => &hr [[hmp [ht0 [ht1 [ht2 [ht3 [hval [hgor hgor0]]]]]]] hgnz] /=.
           have ha_pos : 0 < a_c < M by smt().
           have hup := unpack4to5_spec t0{hr} t1{hr} t2{hr} t3{hr}.
           move: hup => /=; rewrite /M62 /M62_int /= => [[hg0 [hg1 [hg2 [hg3 [hg4 hgval]]]]]].
           have hgval_ac : val5s
             (t0{hr} `&` W64.of_int 4611686018427387903)
             (((t0{hr} `>>` W8.of_int 62) `|` (t1{hr} `<<` W8.of_int 2)) `&` W64.of_int 4611686018427387903)
             (((t1{hr} `>>` W8.of_int 60) `|` (t2{hr} `<<` W8.of_int 4)) `&` W64.of_int 4611686018427387903)
             (((t2{hr} `>>` W8.of_int 58) `|` (t3{hr} `<<` W8.of_int 6)) `&` W64.of_int 4611686018427387903)
             (t3{hr} `>>` W8.of_int 56) = a_c.
           - rewrite hgval ht0 ht1 ht2 ht3; exact hval.
           split; [smt() |].
           move=> f1 j1 hj1_ge [hj1 hf_cp].
           have hf_cp5 : forall k, 0 <= k < 5 => f1.[k] = mp{hr}.[k] by move=> k hk; rewrite hf_cp; smt().
           have [hmp_lt [hmp4_bd [hmp_val _]]] := hmp.
           have hwff : wf5s f1 by rewrite /wf5s; split => [k hk |]; [rewrite hf_cp5 1:/#; exact (hmp_lt k hk) | rewrite hf_cp5 //; smt()].
           have hvf : val5s_arr f1 = M by rewrite /val5s_arr !hf_cp5 //; exact hmp_val.
           have hvg_eq :
             val5s_arr g{hr}.[0 <- t0{hr} `&` W64.of_int 4611686018427387903]
                             .[1 <- ((t0{hr} `>>` W8.of_int 62) `|` (t1{hr} `<<` W8.of_int 2)) `&` W64.of_int 4611686018427387903]
                             .[2 <- ((t1{hr} `>>` W8.of_int 60) `|` (t2{hr} `<<` W8.of_int 4)) `&` W64.of_int 4611686018427387903]
                             .[3 <- ((t2{hr} `>>` W8.of_int 58) `|` (t3{hr} `<<` W8.of_int 6)) `&` W64.of_int 4611686018427387903]
                             .[4 <- t3{hr} `>>` W8.of_int 56] = a_c
             by rewrite /val5s_arr !get_setE //= hgval_ac.
           have hvd_eq :
             val5s_arr d{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero].[4 <- W64.zero] = 0
             by rewrite /val5s_arr /val5s !get_setE //= ?W64.to_sintE ?W64.to_uint0 /=.
           have hve_eq :
             val5s_arr e{hr}.[0 <- W64.one].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero].[4 <- W64.zero] = 1
             by rewrite /val5s_arr /val5s !get_setE //= ?W64.to_uint1 ?W64.to_sintE ?W64.to_uint0 /=.
           have heta_m1 : W64.to_sint (W64.of_int (-1)) = -1
             by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
           split; [exact hmp |].
           split; [exact hwff |].
           split; [rewrite /wf5s; split => [k hk |]; rewrite !get_setE //; smt() |].
           split; [rewrite /wf5s; split => [k hk |]; rewrite !get_setE //; [smt(W64.to_uint0 B62_pos) | rewrite ?W64.to_sintE ?W64.to_uint0 /= //] |].
           split; [rewrite /wf5s; split => [k hk |]; rewrite !get_setE //; [smt(W64.to_uint1 W64.to_uint0 B62_pos) | rewrite ?W64.to_sintE ?W64.to_uint0 /= //] |].
           rewrite hvf hvg_eq hvd_eq hve_eq heta_m1.
           split; [exact (dettman_inv_init M a_c hM_pr hM_2 hM_W4 ha_pos) |].
           split; [smt() |].
           split; [smt() |].
           split; [smt() |].
           split; [by rewrite Ring.IntID.mul0r mod0z modzz |].
           by rewrite Ring.IntID.mul1r.
      * seq 1 : (
          modinv_mp_ok M mp /\
          wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
          dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
          val5s_arr g = 0 /\
          -2 * M < val5s_arr d < M /\
          -2 * M < val5s_arr e < M /\
          (val5s_arr d * a_c) %% M = val5s_arr f %% M /\
          (val5s_arr e * a_c) %% M = val5s_arr g %% M
        ).
        -- while (
             modinv_mp_ok M mp /\
             wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
             dettman_inv M (W64.to_sint s_eta) (val5s_arr f) (val5s_arr g) /\
             (g_or = W64.zero <=> val5s_arr g = 0) /\
             -2 * M < val5s_arr d < M /\
             -2 * M < val5s_arr e < M /\
             (val5s_arr d * a_c) %% M = val5s_arr f %% M /\
             (val5s_arr e * a_c) %% M = val5s_arr g %% M
           ).
           ++ seq 13 : (
                modinv_mp_ok M mp /\
                wf5s nf /\ wf5s ng /\ wf5s nd /\ wf5s ne /\
                dettman_inv M (W64.to_sint s_eta) (val5s_arr nf) (val5s_arr ng) /\
                -2 * M < val5s_arr nd < M /\
                -2 * M < val5s_arr ne < M /\
                (val5s_arr nd * a_c) %% M = val5s_arr nf %% M /\
                (val5s_arr ne * a_c) %% M = val5s_arr ng %% M
              ).
              ** seq 4 : (
                   modinv_mp_ok M mp /\
                   wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
                   -2 * M < val5s_arr d < M /\
                   -2 * M < val5s_arr e < M /\
                   (val5s_arr d * a_c) %% M = val5s_arr f %% M /\
                   (val5s_arr e * a_c) %% M = val5s_arr g %% M /\
                   exists f_o g_o,
                     dettman_inv M (W64.to_sint eta_0) f_o g_o /\
                     W64.to_sint u * val5s_arr f + W64.to_sint v * val5s_arr g = f_o * B62 /\
                     W64.to_sint q * val5s_arr f + W64.to_sint r * val5s_arr g = g_o * B62 /\
                     `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
                     `|W64.to_sint q| + `|W64.to_sint r| <= B62
                 ).
                 --- exists* s_eta, f, g; elim* => eta_w f_w g_w.
                     call (pub_sg_divsteps_62_var_hoare M (W64.to_sint eta_w) (val5s_arr f_w) (val5s_arr g_w) eta_w f_w.[0] g_w.[0]).
                     wp; skip => &hr [[-> [-> ->]] [hinv_l hgnz]] /=.
                     move: hinv_l => [hmp [hwff [hwfg [hwfd [hwfe [hdinv [hgor [hdbd [hebd [hdmod he_mod]]]]]]]]]].
                     have hg_nz : val5s_arr g{hr} <> 0 by smt().
                     have [hf_lo _] := hwff; have hf0 : W64.to_uint f{hr}.[0] < B62 by apply hf_lo.
                     have [hg_lo _] := hwfg; have hg0 : W64.to_uint g{hr}.[0] < B62 by apply hg_lo.
                     have hmod_f : W64.to_uint f{hr}.[0] %% B62 = val5s_arr f{hr} %% B62
                       by rewrite (val5s_mod_B62 f{hr} hwff) modz_small; smt(W64.to_uint_cmp).
                     have hmod_g : W64.to_uint g{hr}.[0] %% B62 = val5s_arr g{hr} %% B62
                       by rewrite (val5s_mod_B62 g{hr} hwfg) modz_small; smt(W64.to_uint_cmp).
                     split; [by rewrite hdinv hg_nz hmod_f hmod_g |].
                     move=> _ [eta' u' v' q' r'] [f_o g_o [hdinv' [_ [hlin1 [hlin2 [hbd1 hbd2]]]]]] /=.
                     split; [exact hmp | split; [exact hwff | split; [exact hwfg | split; [exact hwfd | split; [exact hwfe |]]]]].
                     split; [exact hdbd | split; [exact hebd | split; [exact hdmod | split; [exact he_mod |]]]].
                     by exists f_o g_o; split; [exact hdinv' | split; [exact hlin1 | split; [exact hlin2 | split; [exact hbd1 | exact hbd2]]]].
                 --- exists* f, g, d, e, mp, u, v, q, r; elim* => f_w g_w d_w e_w mp_w u_w v_w q_w r_w.
                     move=> f_o g_o.
                     pose tg_f := (W64.to_sint u_w * val5s_arr f_w + W64.to_sint v_w * val5s_arr g_w) %/ B62.
                     pose tg_g := (W64.to_sint q_w * val5s_arr f_w + W64.to_sint r_w * val5s_arr g_w) %/ B62.
                     call (pub_sg62_update_fg_one_hoare f_w g_w q_w r_w tg_g).
                     call (pub_sg62_update_de_one_hoare_pre M mp_w d_w e_w q_w r_w).
                     wp; call (pub_sg62_update_fg_one_hoare f_w g_w u_w v_w tg_f).
                     call (pub_sg62_update_de_one_hoare_pre M mp_w d_w e_w u_w v_w).
                     wp; skip => &hr [[hf_eq [hg_eq [hd_eq [he_eq [hmp_eq [hu_eq [hv_eq [hq_eq hr_eq]]]]]]]] [hmp [hwff [hwfg [hwfd [hwfe [hdbd [hebd [hdmod [he_mod [hdinv' [hlin1 [hlin2 [hbd1 hbd2]]]]]]]]]]]]]].
                     have [hmp_lt [hmp4_bd [hmp_val [hmp5_lt hmp5_inv]]]] := hmp.
                     have hlin1' : W64.to_sint u{hr} * val5s_arr f{hr} + W64.to_sint v{hr} * val5s_arr g{hr} = B62 * f_o by rewrite hlin1 mulrC.
                     have hlin2' : W64.to_sint q{hr} * val5s_arr f{hr} + W64.to_sint r{hr} * val5s_arr g{hr} = B62 * g_o by rewrite hlin2 mulrC.
                     have htg_f : tg_f = f_o by rewrite /tg_f hf_eq hg_eq hu_eq hv_eq hlin1' (mulrC B62 f_o) mulzK; smt(B62_pos).
                     have htg_g : tg_g = g_o by rewrite /tg_g hf_eq hg_eq hq_eq hr_eq hlin2' (mulrC B62 g_o) mulzK; smt(B62_pos).
                     have hf_o_P : `|f_o| <= P_K1 by move: hdinv' => [_ [_ [_ [_ [? _]]]]]; smt().
                     have hg_o_P : `|g_o| <= P_K1 by move: hdinv' => [_ [_ [_ [_ [_ [? _]]]]]]; smt().
                     move: hf_eq hg_eq hd_eq he_eq hmp_eq hu_eq hv_eq hq_eq hr_eq => -> -> -> -> -> -> -> -> ->.
                     split; [split; [done | split; [done | split; [done | split; [done | split; [done |
                       split; [exact hM_pos | split; [exact hM_W4 | split; [exact hM_odd | split; [exact hmp_lt |
                       split; [exact hmp_val | split; [exact hmp5_lt | split; [exact hmp5_inv | split; [exact hwfd |
                       split; [exact hwfe | split; [exact hdbd | split; [exact hebd | exact hbd1]]]]]]]]]]]]]]]] |].
                     move=> _ nd' [hwf_nd [hnd_bd [hnd_mod _]]].
                     split; [by rewrite hwff hwfg hbd1 htg_f hlin1' hf_o_P |].
                     move=> _ nf' [hwf_nf hnf_v].
                     split; [split; [done | split; [done | split; [done | split; [done | split; [done |
                       split; [exact hM_pos | split; [exact hM_W4 | split; [exact hM_odd | split; [exact hmp_lt |
                       split; [exact hmp_val | split; [exact hmp5_lt | split; [exact hmp5_inv | split; [exact hwfd |
                       split; [exact hwfe | split; [exact hdbd | split; [exact hebd | exact hbd2]]]]]]]]]]]]]]]] |].
                     move=> _ ne' [hwf_ne [hne_bd [hne_mod _]]].
                     split; [by rewrite hwff hwfg hbd2 htg_g hlin2' hg_o_P |].
                     move=> _ ng' [hwf_ng hng_v].
                     rewrite htg_f in hnf_v; rewrite htg_g in hng_v.
                     split; [exact hmp |].
                     split; [exact hwf_nf |].
                     split; [exact hwf_ng |].
                     split; [exact hwf_nd |].
                     split; [exact hwf_ne |].
                     split; [by rewrite hnf_v hng_v; exact hdinv' |].
                     split; [exact hnd_bd |].
                     split; [exact hne_bd |].
                     split.
                     *** have hmod_B : (B62 * (val5s_arr nd' * a_c)) %% M = (B62 * f_o) %% M.
                         ---- have ->: B62 * (val5s_arr nd' * a_c) = (B62 * val5s_arr nd') * a_c by ring.
                              rewrite -modzMml hnd_mod modzMml.
                              have ->: (W64.to_sint u{hr} * val5s_arr d{hr} + W64.to_sint v{hr} * val5s_arr e{hr}) * a_c =
                                       W64.to_sint u{hr} * (val5s_arr d{hr} * a_c) + W64.to_sint v{hr} * (val5s_arr e{hr} * a_c) by ring.
                              have h1 : (W64.to_sint u{hr} * (val5s_arr d{hr} * a_c) + W64.to_sint v{hr} * (val5s_arr e{hr} * a_c)) %% M =
                                        (W64.to_sint u{hr} * val5s_arr f{hr} + W64.to_sint v{hr} * val5s_arr g{hr}) %% M
                                by rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint u{hr}) _ M) hdmod -(modzMmr (W64.to_sint v{hr}) _ M) he_mod !modzMmr modzDml modzDmr.
                              by rewrite h1 hlin1'.
                         rewrite hnf_v; exact (cancel_B62_mod M (val5s_arr nd' * a_c) f_o hM_pos hM_odd hmod_B).
                     *** have hmod_B : (B62 * (val5s_arr ne' * a_c)) %% M = (B62 * g_o) %% M.
                         ---- have ->: B62 * (val5s_arr ne' * a_c) = (B62 * val5s_arr ne') * a_c by ring.
                              rewrite -modzMml hne_mod modzMml.
                              have ->: (W64.to_sint q{hr} * val5s_arr d{hr} + W64.to_sint r{hr} * val5s_arr e{hr}) * a_c =
                                       W64.to_sint q{hr} * (val5s_arr d{hr} * a_c) + W64.to_sint r{hr} * (val5s_arr e{hr} * a_c) by ring.
                              have h1 : (W64.to_sint q{hr} * (val5s_arr d{hr} * a_c) + W64.to_sint r{hr} * (val5s_arr e{hr} * a_c)) %% M =
                                        (W64.to_sint q{hr} * val5s_arr f{hr} + W64.to_sint r{hr} * val5s_arr g{hr}) %% M
                                by rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint q{hr}) _ M) hdmod -(modzMmr (W64.to_sint r{hr}) _ M) he_mod !modzMmr modzDml modzDmr.
                              by rewrite h1 hlin2'.
                         rewrite hng_v; exact (cancel_B62_mod M (val5s_arr ne' * a_c) g_o hM_pos hM_odd hmod_B).
              ** rcondt 3; [by wp; skip |].
                 rcondt 13; [by wp; skip |].
                 rcondt 23; [by wp; skip |].
                 rcondt 33; [by wp; skip |].
                 rcondt 43; [by wp; skip |].
                 rcondf 53; [by wp; skip |].
                 wp; skip => &hr [hmp [hwfnf [hwfng [hwfnd [hwfne [hdinv [hbdnd [hbdne [hmodnd hmodne]]]]]]]]] /=.
                 have heq_d : d{hr}.[0 <- nd{hr}.[0]].[1 <- nd{hr}.[1]].[2 <- nd{hr}.[2]].[3 <- nd{hr}.[3]].[4 <- nd{hr}.[4]] = nd{hr}
                   by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
                 have heq_e : e{hr}.[0 <- ne{hr}.[0]].[1 <- ne{hr}.[1]].[2 <- ne{hr}.[2]].[3 <- ne{hr}.[3]].[4 <- ne{hr}.[4]] = ne{hr}
                   by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
                 have heq_f : f{hr}.[0 <- nf{hr}.[0]].[1 <- nf{hr}.[1]].[2 <- nf{hr}.[2]].[3 <- nf{hr}.[3]].[4 <- nf{hr}.[4]] = nf{hr}
                   by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
                 have heq_g : g{hr}.[0 <- ng{hr}.[0]].[1 <- ng{hr}.[1]].[2 <- ng{hr}.[2]].[3 <- ng{hr}.[3]].[4 <- ng{hr}.[4]] = ng{hr}
                   by apply Secp256k1_fn_inv_proof.array5_eq5; rewrite !get_setE.
                 have hor0 : (((((W64.zero `|` ng{hr}.[0]) `|` ng{hr}.[1]) `|` ng{hr}.[2]) `|` ng{hr}.[3]) `|` ng{hr}.[4]) =
                             ((((ng{hr}.[0] `|` ng{hr}.[1]) `|` ng{hr}.[2]) `|` ng{hr}.[3]) `|` ng{hr}.[4])
                   by rewrite W64.or0w.
                 rewrite heq_d heq_e heq_f heq_g hor0 (wf5s_zero_iff ng{hr} hwfng).
                 split; [exact hmp | split; [exact hwfnf | split; [exact hwfng | split; [exact hwfnd | split; [exact hwfne |]]]]].
                 by split; [exact hdinv | split; [done | split; [exact hbdnd | split; [exact hbdne | split; [exact hmodnd | exact hmodne]]]]].
           ++ skip => &hr Hpre; split; [exact Hpre | by progress; smt()].
        -- (* Blocks A, B, C, D: final normalization and pack 5->4 *)
           seq 40 : (
             modinv_mp_ok M mp /\ wf5s f /\ m62 = M62 /\
             (val5s_arr f = 1 \/ val5s_arr f = -1) /\
             W64.to_uint l0 < B62 /\ W64.to_uint l1 < B62 /\ W64.to_uint l2 < B62 /\ W64.to_uint l3 < B62 /\
             -256 <= W64.to_sint l4 <= 255 /\
             -M < val5s l0 l1 l2 l3 l4 < M /\
             exists d_raw, -2 * M < d_raw < M /\
               (d_raw * a_c) %% M = val5s_arr f %% M /\
               val5s l0 l1 l2 l3 l4 = d_raw + (if d_raw < 0 then M else 0)
           ).
           ++ wp; skip => &hr [hmp [hwff [hwfg [hwfd [hwfe [hdinv [hg0 [hdbd [hebd [hdmod he_mod]]]]]]]]]] /=.
              have [hmp_lt [hmp4_bd [hmp_val [hmp5_lt hmp5_inv]]]] := hmp.
              have hcop : coprime_int (val5s_arr f{hr}) 0 by move: hdinv => [_ [_ [_ [h _]]]]; rewrite hg0 in h.
              have hf1 : val5s_arr f{hr} = 1 \/ val5s_arr f{hr} = -1 by exact (coprime_int_g0 (val5s_arr f{hr}) hcop).
              move: hwfd => [hd_low hd4].
              have hd0b : W64.to_uint d{hr}.[0] < B62 by apply hd_low.
              have hd1b : W64.to_uint d{hr}.[1] < B62 by apply hd_low.
              have hd2b : W64.to_uint d{hr}.[2] < B62 by apply hd_low.
              have hd3b : W64.to_uint d{hr}.[3] < B62 by apply hd_low.
              have hm0b : W64.to_uint mp{hr}.[0] < B62 by apply hmp_lt.
              have hm1b : W64.to_uint mp{hr}.[1] < B62 by apply hmp_lt.
              have hm2b : W64.to_uint mp{hr}.[2] < B62 by apply hmp_lt.
              have hm3b : W64.to_uint mp{hr}.[3] < B62 by apply hmp_lt.
              have hca := cond_add_mod5s_spec d{hr}.[0] d{hr}.[1] d{hr}.[2] d{hr}.[3] d{hr}.[4]
                            mp{hr}.[0] mp{hr}.[1] mp{hr}.[2] mp{hr}.[3] mp{hr}.[4]
                            _ hd0b hd1b hd2b hd3b hd4 hm0b hm1b hm2b hm3b hmp4_bd _.
              ** by rewrite hmp_val hM_pos hM_W4.
              ** by rewrite hmp_val -/(val5s_arr d{hr}); smt().
              rewrite hmp_val in hca; move: hca => /=.
              rewrite /M62 /M62_int /=.
              move=> [hl0 [hl1 [hl2 [hl3 [hl4 hval1]]]]].
              have hd1_bd : -M < val5s_arr d{hr} + (if val5s_arr d{hr} < 0 then M else 0) < M by smt().
              split; [exact hmp | split; [exact hwff | split; [exact hf1 |]]].
              split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
              split; [apply (val5s_top_bound_tight _ _ _ _ _ M hl0 hl1 hl2 hl3 hM_pos hM_W4); rewrite hval1; exact hd1_bd |].
              split; [by rewrite hval1 |].
              exists (val5s_arr d{hr}); split; [exact hdbd | split; [exact hdmod | exact hval1]].
           ++ seq 38 : (
                modinv_mp_ok M mp /\ m62 = M62 /\
                (val5s_arr f = 1 \/ val5s_arr f = -1) /\
                W64.to_uint l0 < B62 /\ W64.to_uint l1 < B62 /\ W64.to_uint l2 < B62 /\ W64.to_uint l3 < B62 /\
                -256 <= W64.to_sint l4 <= 255 /\
                -M < val5s l0 l1 l2 l3 l4 < M /\
                exists d_raw, -2 * M < d_raw < M /\
                  (d_raw * a_c) %% M = val5s_arr f %% M /\
                  val5s l0 l1 l2 l3 l4 = (if val5s_arr f < 0 then -(d_raw + (if d_raw < 0 then M else 0))
                                          else d_raw + (if d_raw < 0 then M else 0))
              ).
              ** wp; skip => &hr [hmp [hwff [hm62 [hf1 [hl0 [hl1 [hl2 [hl3 [hl4 [hd1_bd [d_raw [hdr_bd [hmd hd1_eq]]]]]]]]]]]]] /=.
                 have hcneg := cond_neg5s_spec l0{hr} l1{hr} l2{hr} l3{hr} l4{hr} hl0 hl1 hl2 hl3 hl4.
                 move: hcneg => /=; move=> [hng0 [hng1 [hng2 [hng3 [hng4 hngv]]]]].
                 have hmask : f{hr}.[4] `|>>` W8.of_int 63 = (if val5s_arr f{hr} < 0 then W64.onew else W64.zero)
                   by rewrite sar63_mask (val5s_sign f{hr} hwff).
                 have hms : f{hr}.[4] `|>>` W8.of_int 63 = W64.onew \/ f{hr}.[4] `|>>` W8.of_int 63 = W64.zero
                   by rewrite hmask; case (val5s_arr f{hr} < 0).
                 rewrite hm62 !(cselect_word_eq _ _ _ hms) hmask.
                 split; [exact hmp | split; [done | split; [exact hf1 |]]].
                 case (val5s_arr f{hr} < 0) => [hfneg /= | hfpos /=].
                 --- split; [exact hng0 | split; [exact hng1 | split; [exact hng2 | split; [exact hng3 |]]]].
                     split; [apply (val5s_top_bound_tight _ _ _ _ _ M hng0 hng1 hng2 hng3 hM_pos hM_W4); rewrite hngv; smt() |].
                     split; [rewrite hngv; smt() |].
                     by exists d_raw; split; [exact hdr_bd | split; [exact hmd | rewrite hngv hd1_eq]].
                 --- have hzo : (W64.zero = W64.onew) = false
                       by rewrite eq_iff; split => //; rewrite W64.wordP => h; have := h 0 _; [done | by rewrite W64.zerowE // W64.onewE].
                     rewrite hzo /=.
                     split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
                     split; [exact hl4 | split; [exact hd1_bd |]].
                     by exists d_raw; split; [exact hdr_bd | split; [exact hmd | exact hd1_eq]].
              ** wp; skip => &hr [hmp [hm62 [hf1 [hl0 [hl1 [hl2 [hl3 [hl4 [hd2_bd [d_raw [hdr_bd [hmd2 hd2_eq]]]]]]]]]]]] /=.
                 have [hmp_lt [hmp4_bd [hmp_val [hmp5_lt hmp5_inv]]]] := hmp.
                 have hm0b : W64.to_uint mp{hr}.[0] < B62 by apply hmp_lt.
                 have hm1b : W64.to_uint mp{hr}.[1] < B62 by apply hmp_lt.
                 have hm2b : W64.to_uint mp{hr}.[2] < B62 by apply hmp_lt.
                 have hm3b : W64.to_uint mp{hr}.[3] < B62 by apply hmp_lt.
                 have hl4_le : -512 <= W64.to_sint l4{hr} <= 255 by smt().
                 have hca2 := cond_add_mod5s_spec l0{hr} l1{hr} l2{hr} l3{hr} l4{hr}
                                mp{hr}.[0] mp{hr}.[1] mp{hr}.[2] mp{hr}.[3] mp{hr}.[4]
                                _ hl0 hl1 hl2 hl3 hl4_le hm0b hm1b hm2b hm3b hmp4_bd _.
                 --- by rewrite hmp_val hM_pos hM_W4.
                 --- by rewrite hmp_val; smt().
                 rewrite hmp_val in hca2; move: hca2 => /=; move=> [ho0 [ho1 [ho2 [ho3 [ho4 hvo]]]]].
                 have hf_nz : val5s_arr f{hr} <> 0 by smt().
                 have hnorm := safegcd_final_norm_spec M d_raw (val5s_arr f{hr}) hM_pos hdr_bd hf_nz.
                 move: hnorm => /=; move=> [hnorm_bd hnorm_mod].
                 pose mask3 := l4{hr} `|>>` W8.of_int 63.
                 pose c3_0 := l0{hr} + (mp{hr}.[0] `&` mask3).
                 pose r3_0 := c3_0 `&` M62.
                 pose c3_1 := (c3_0 `>>` W8.of_int 62) + l1{hr} + (mp{hr}.[1] `&` mask3).
                 pose r3_1 := c3_1 `&` M62.
                 pose c3_2 := (c3_1 `>>` W8.of_int 62) + l2{hr} + (mp{hr}.[2] `&` mask3).
                 pose r3_2 := c3_2 `&` M62.
                 pose c3_3 := (c3_2 `>>` W8.of_int 62) + l3{hr} + (mp{hr}.[3] `&` mask3).
                 pose r3_3 := c3_3 `&` M62.
                 pose r3_4 := l4{hr} + (c3_3 `>>` W8.of_int 62) + (mp{hr}.[4] `&` mask3).
                 have hv3_eq : val5s r3_0 r3_1 r3_2 r3_3 r3_4
                             = (let d1 = d_raw + (if d_raw < 0 then M else 0) in
                                let d2 = if val5s_arr f{hr} < 0 then -d1 else d1 in
                                d2 + (if d2 < 0 then M else 0))
                   by rewrite hvo hd2_eq.
                 have ho4_pos : 0 <= W64.to_sint r3_4 <= 255.
                 --- apply (val5s_top_bound_nneg r3_0 r3_1 r3_2 r3_3 r3_4 M ho0 ho1 ho2 ho3 hM_pos hM_W4).
                     by rewrite hv3_eq; exact hnorm_bd.
                 have hpack := pack5to4_spec r3_0 r3_1 r3_2 r3_3 r3_4 ho0 ho1 ho2 ho3 ho4_pos.
                 rewrite hm62.
                 pose w0 := (r3_1 `<<` W8.of_int 62) `|` r3_0.
                 pose w1 := (r3_1 `>>` W8.of_int 2) `|` (r3_2 `<<` W8.of_int 60).
                 pose w2 := (r3_2 `>>` W8.of_int 4) `|` (r3_3 `<<` W8.of_int 58).
                 pose w3 := (r3_3 `>>` W8.of_int 6) `|` (r3_4 `<<` W8.of_int 56).
                 have hw0_eq : w0 = r3_0 `|` (r3_1 `<<` W8.of_int 62) by exact W64.orwC.
                 have hval_res : val4_arr out_p{hr}.[0 <- w0].[1 <- w1].[2 <- w2].[3 <- w3] = val5s r3_0 r3_1 r3_2 r3_3 r3_4
                   by rewrite /val4_arr !get_setE //= hw0_eq; exact hpack.
                 have ha_nz : a_c <> 0.
                 --- case: (a_c = 0) => [ha0 | //]; move: hmd2; rewrite ha0 Ring.IntID.mulr0 mod0z /=; case: hf1 => ->.
                     +++ by rewrite modz_small 1:/#.
                     +++ by rewrite (_ : -1 = (M - 1) + (-1) * M) 1:/# modzMDr modz_small 1:/#; smt().
                 have ha_pos2 : 0 < a_c < M by smt().
                 rewrite -/mask3 -/c3_0 -/r3_0 -/c3_1 -/r3_1 -/c3_2 -/r3_2 -/c3_3 -/r3_3 -/r3_4 -/w0 -/w1 -/w2 -/w3 hval_res hv3_eq /= -ha_c.
                 split; [exact hnorm_bd |].
                 split; [by move=> ha0; move: ha_nz; rewrite ha0 |].
                 by move=> _; apply (safegcd_inv_conclude M a_c d_raw (val5s_arr f{hr}) _ hM_pr ha_pos2 hf1 hmd2 hnorm_bd hnorm_mod).
qed.

lemma pub_modinv62_fn_spec (out0 in0 : W64.t Array4.t) (is_fn0 : W64.t) :
  let M = if is_fn0 = W64.zero then P_K1 else N_K1 in
  phoare [ Secp256k1_point_pub.M.pub_modinv62_fn :
    out_p = out0 /\ in_p = in0 /\ is_fn = is_fn0 ==>
    0 <= val4_arr res < M /\
    (let a_c = val4_arr in0 %% M in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% M = 1))
  ] = 1%r.
proof.
  have hh := pub_modinv62_fn_hoare out0 in0 is_fn0; move: hh => /= hh /=.
  by conseq (: true ==> true) hh => //; exact pub_modinv62_fn_ll.
qed.

end section K1PubM1f.
