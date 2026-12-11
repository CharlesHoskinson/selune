(* Layer C Verification: Jacobian Doubling, Mixed Addition, and wNAF Encoding for p256_point_pub *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array12 Array257.
require import Common Primes EllipticCurve P256_fp_mont_proof P256_curve P256_pub_math P256_point_pub P256_point_pub_field_proof.

import SLH64 Ring.IntID IntOrder.

section P256PubJac.

import P256 P256.Fp P256.Fp.ZModpField.

(* ============================================================================ *)
(* Part 1: Canonical Representations, Array Helpers, and Fp Bridges             *)
(* ============================================================================ *)

lemma p256_r_mont_val4 :
  val4 (W64.of_int 1) (W64.of_int 18446744069414584320)
       (W64.of_int 18446744073709551615) (W64.of_int 4294967294) = W4 %% P_256.
proof. by rewrite /val4 !W64.of_uintK W64_mod /P_256 /W4 /W3 /W2 /W. qed.

op arr12_x (p : W64.t Array12.t) : int = val4 p.[0] p.[1] p.[2] p.[3].
op arr12_y (p : W64.t Array12.t) : int = val4 p.[4] p.[5] p.[6] p.[7].
op arr12_z (p : W64.t Array12.t) : int = val4 p.[8] p.[9] p.[10] p.[11].

op arr12_canon (p : W64.t Array12.t) : bool =
  arr12_x p < P_256 /\ arr12_y p < P_256 /\ arr12_z p < P_256.

op arr12_pt (p : W64.t Array12.t) : P256.pt =
  jac_to_pt (fp_mont_fp (arr12_x p)) (fp_mont_fp (arr12_y p)) (fp_mont_fp (arr12_z p)).

op arr12_valid (p : W64.t Array12.t) : bool =
  arr12_canon p /\ valid_jac (fp_mont_fp (arr12_x p)) (fp_mont_fp (arr12_y p)) (fp_mont_fp (arr12_z p)).

op arr8_x (q : W64.t Array8.t) : int = val4 q.[0] q.[1] q.[2] q.[3].
op arr8_y (q : W64.t Array8.t) : int = val4 q.[4] q.[5] q.[6] q.[7].

op arr8_canon (q : W64.t Array8.t) : bool =
  arr8_x q < P_256 /\ arr8_y q < P_256.

op arr8_pt (q : W64.t Array8.t) : P256.pt =
  P256.ECAff (fp_mont_fp (arr8_x q)) (fp_mont_fp (arr8_y q)).

op arr8_valid (q : W64.t Array8.t) : bool =
  arr8_canon q /\ P256.on_curve (arr8_pt q).

lemma arr4_set4_val (a : W64.t Array4.t) (r0 r1 r2 r3 : W64.t) :
  val4_arr a.[0 <- r0].[1 <- r1].[2 <- r2].[3 <- r3] = val4 r0 r1 r2 r3.
proof. by rewrite /val4_arr !Array4.get_setE //=. qed.

lemma fp_mont_fp_mul4 (x : P256.Fp.zmod) :
  P256.f2 * (P256.f2 * x) = P256.Fp.inzmod 4 * x.
proof.
  rewrite P256.Fp.ZModpRing.mulrA; congr.
  rewrite P256.f2_eq -P256.Fp.inzmodM.
  by apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq /P_256 /W3 /W2 /W /=.
qed.

lemma fp_mont_fp_mul8 (x : P256.Fp.zmod) :
  P256.f2 * (P256.f2 * (P256.f2 * x)) = P256.Fp.inzmod 8 * x.
proof.
  rewrite !P256.Fp.ZModpRing.mulrA; congr.
  rewrite P256.f2_eq -!P256.Fp.inzmodM.
  by apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq /P_256 /W3 /W2 /W /=.
qed.

lemma pub_fp_mul_fp_hoare (la_in lb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul_m :
    la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr la_in) * fp_mont_fp (val4_arr lb_in)
  ].
proof.
  proc*; call (pub_fp_mul_m_hoare la_in lb_in); skip => &hr [-> [-> [hla hlb]]] /=.
  by rewrite hla hlb /= => r [hbd hmod]; rewrite hbd hmod fp_mont_fp_mul.
qed.

local lemma pub_fp_sqr_fp_spec (la_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr la_in) * fp_mont_fp (val4_arr la_in)
  ] = 1%r.
proof.
  case (val4_arr la_in < P_256) => [hla | hbad]; last by bypr => &m [#]; smt().
  proc*; call (pub_fp_sqr_m_spec la_in hla); skip => &hr [-> _] /=.
  by move=> r [hbd hmod]; rewrite hbd hmod fp_mont_fp_mul.
qed.

lemma pub_fp_sqr_fp_hoare (la_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr la_in) * fp_mont_fp (val4_arr la_in)
  ].
proof. by conseq (pub_fp_sqr_fp_spec la_in). qed.

local lemma pub_fp_add_fp_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr sa_in) + fp_mont_fp (val4_arr sb_in)
  ] = 1%r.
proof.
  case (val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256) => [[ha hb] | hbad]; last by bypr => &m [#]; smt().
  proc*; call (pub_fp_add_m_spec sa_in sb_in ha hb); skip => &hr [-> [-> _]] /=.
  by move=> r [hbd hmod]; rewrite hbd hmod fp_mont_fp_add.
qed.

lemma pub_fp_add_fp_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr sa_in) + fp_mont_fp (val4_arr sb_in)
  ].
proof. by conseq (pub_fp_add_fp_spec sa_in sb_in). qed.

local lemma pub_fp_sub_fp_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr sa_in) - fp_mont_fp (val4_arr sb_in)
  ] = 1%r.
proof.
  case (val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256) => [[ha hb] | hbad]; last by bypr => &m [#]; smt().
  proc*; call (pub_fp_sub_m_spec sa_in sb_in ha hb); skip => &hr [-> [-> _]] /=.
  by move=> r [hbd hmod]; rewrite hbd hmod fp_mont_fp_sub.
qed.

lemma pub_fp_sub_fp_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = fp_mont_fp (val4_arr sa_in) - fp_mont_fp (val4_arr sb_in)
  ].
proof. by conseq (pub_fp_sub_fp_spec sa_in sb_in). qed.

local lemma pub_fp_mul2_fp_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.fp_mul2_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f2 * fp_mont_fp (val4_arr sa_in)
  ] = 1%r.
proof.
  case (val4_arr sa_in < P_256) => [ha | hbad]; last by bypr => &m [#]; smt().
  proc*; call (pub_fp_mul2_m_spec sa_in ha); skip => &hr [-> _] /=.
  by move=> r [hbd hmod]; rewrite hbd hmod fp_mont_fp_mul2.
qed.

lemma pub_fp_mul2_fp_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul2_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f2 * fp_mont_fp (val4_arr sa_in)
  ].
proof. by conseq (pub_fp_mul2_fp_spec sa_in). qed.

local lemma pub_fp_mul3_fp_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f3 * fp_mont_fp (val4_arr sa_in)
  ] = 1%r.
proof.
  case (val4_arr sa_in < P_256) => [ha | hbad]; last by bypr => &m [#]; smt().
  proc*; call (pub_fp_mul3_m_spec sa_in ha); skip => &hr [-> _] /=.
  by move=> r [hbd hmod]; rewrite hbd hmod fp_mont_fp_mul3.
qed.

lemma pub_fp_mul3_fp_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    fp_mont_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f3 * fp_mont_fp (val4_arr sa_in)
  ].
proof. by conseq (pub_fp_mul3_fp_spec sa_in). qed.

(* ============================================================================ *)
(* Part 2: Jacobian Doubling (p256_jac_dbl_pub)                                 *)
(* ============================================================================ *)

lemma pub_p256_jac_dbl_pub_ll : islossless P256_point_pub.M.p256_jac_dbl_pub.
proof. by proc; inline *; islossless. qed.

lemma pub_p256_jac_dbl_pub_hoare (p0 : W64.t Array12.t) :
  hoare [ P256_point_pub.M.p256_jac_dbl_pub :
    p = p0 /\ arr12_valid p0 ==>
    arr12_valid res /\ arr12_pt res = P256.ec_dbl (arr12_pt p0)
  ].
proof.
  proc.
  seq 18 : (
    p = p0 /\ arr12_valid p0 /\
    r0 = p0.[8] /\ r1 = p0.[9] /\ r2 = p0.[10] /\ r3 = p0.[11] /\
    (nz = W64.zero <=> arr12_z p0 = 0)
  ).
  - ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp; skip => &hr [-> hval] /=.
    by rewrite /arr12_z => r ->.
  if; last first.
  - wp; skip => &hr [[-> [[[hxc [hyc hzc]] hvp] [_ [_ [_ [_ hz0]]]]]] hnz].
    have hz_eq : arr12_z p0 = 0 by smt().
    have hfpz : fp_mont_fp (arr12_z p0) = P256.Fp.zero by rewrite hz_eq fp_mont_fp_zero.
    have hpt : arr12_pt p0 = P256.ECInf by rewrite /arr12_pt /jac_to_pt hfpz.
    by rewrite hpt /P256.ec_dbl P256.ec_add_0l /= /arr12_valid /arr12_canon hxc hyc hzc.
  - pose X := fp_mont_fp (arr12_x p0).
    pose Y := fp_mont_fp (arr12_y p0).
    pose Z := fp_mont_fp (arr12_z p0).
    pose jd := Z * Z.
    pose jg := Y * Y.
    pose jb := X * jg.
    pose ja := P256.f3 * (X - jd) * (X + jd).
    seq 55 : (
      p = p0 /\ arr12_valid p0 /\ Z <> P256.Fp.zero /\
      val4_arr lx < P_256 /\ val4_arr ly < P_256 /\ val4_arr lz < P_256 /\
      val4_arr delta_0 < P_256 /\ val4_arr gamma < P_256 /\
      val4_arr beta_0 < P_256 /\ val4_arr alpha < P_256 /\
      fp_mont_fp (val4_arr lx) = X /\ fp_mont_fp (val4_arr ly) = Y /\ fp_mont_fp (val4_arr lz) = Z /\
      fp_mont_fp (val4_arr delta_0) = jd /\ fp_mont_fp (val4_arr gamma) = jg /\
      fp_mont_fp (val4_arr beta_0) = jb /\ fp_mont_fp (val4_arr alpha) = ja
    ).
    + wp; ecall (pub_fp_mul3_fp_hoare alpha); wp.
      ecall (pub_fp_mul_fp_hoare t1 t2); wp.
      ecall (pub_fp_add_fp_hoare lx delta_0); wp.
      ecall (pub_fp_sub_fp_hoare lx delta_0); wp.
      ecall (pub_fp_mul_fp_hoare lx gamma); wp.
      ecall (pub_fp_sqr_fp_hoare ly); wp.
      ecall (pub_fp_sqr_fp_hoare lz); wp; skip => &hr [[-> [hval [hr0 [hr1 [hr2 [hr3 hznz]]]]]] hnz].
      have [[hxc [hyc hzc]] _] := hval.
      have hz_nz0 : arr12_z p0 <> 0 by smt().
      have hZ_nz : Z <> P256.Fp.zero.
      * rewrite /Z fp_mont_fp_zero_iff //; have [? _] := val4_bounds p0.[8] p0.[9] p0.[10] p0.[11]; smt().
      rewrite /arr12_x in hxc; rewrite /arr12_y in hyc; rewrite /arr12_z in hzc.
      rewrite hr0 hr1 hr2 hr3 /= !arr4_set4_val ?hzc /= => rd [[_ hrd0] hrd1] /=.
      rewrite !arr4_set4_val ?hyc /= => rg [[_ hrg0] hrg1] /=.
      rewrite !arr4_set4_val ?hxc ?hrg0 /= => rb [[_ hrb0] hrb1] /=.
      rewrite !arr4_set4_val ?hxc ?hrd0 /= => rt1 [[_ hrt10] hrt11] /=.
      rewrite !arr4_set4_val ?hxc ?hrd0 /= => rt2 [[_ hrt20] hrt21] /=.
      rewrite !arr4_set4_val ?hrt10 ?hrt20 /= => ra0 [[_ hra00] hra01] /=.
      rewrite !arr4_set4_val ?hra00 /= => ra [[_ hra0] hra1] /=.
      rewrite hval hZ_nz !arr4_set4_val ?hxc ?hyc ?hzc ?hrd0 ?hrg0 ?hrb0 ?hra0 /=.
      rewrite hra1 hra01 hrt11 hrt21 hrb1 hrg1 hrd1 /ja /jb /jg /jd /X /Y /Z /arr12_x /arr12_y /arr12_z /=; ring.
    pose b4_f := P256.Fp.inzmod 4 * jb.
    pose b8_f := P256.Fp.inzmod 8 * jb.
    pose Z3 := (Y + Z) * (Y + Z) - jg - jd.
    seq 35 : (
      arr12_valid p0 /\ Z <> P256.Fp.zero /\
      arr12_z p < P_256 /\
      val4_arr ly < P_256 /\ val4_arr delta_0 < P_256 /\ val4_arr gamma < P_256 /\
      val4_arr alpha < P_256 /\ val4_arr b4 < P_256 /\ val4_arr b8 < P_256 /\
      fp_mont_fp (arr12_z p) = Z3 /\
      fp_mont_fp (val4_arr gamma) = jg /\
      fp_mont_fp (val4_arr alpha) = ja /\
      fp_mont_fp (val4_arr b4) = b4_f /\
      fp_mont_fp (val4_arr b8) = b8_f
    ).
    + wp; ecall (pub_fp_sub_fp_hoare t2 delta_0); wp.
      ecall (pub_fp_sub_fp_hoare t2 gamma); wp.
      ecall (pub_fp_sqr_fp_hoare t1); wp.
      ecall (pub_fp_add_fp_hoare ly lz); wp.
      ecall (pub_fp_mul2_fp_hoare b4); wp.
      ecall (pub_fp_mul2_fp_hoare b4); wp.
      ecall (pub_fp_mul2_fp_hoare beta_0); wp; skip => &hr [-> [hval [hZ_nz [hlx [hly [hlz [hdc [hgc [hbc [hac [hfx [hfy [hfz [hfd [hfg [hfb hfa]]]]]]]]]]]]]]]] /=.
      rewrite ?hbc /= => r1 [[_ hr10] hr11] /=.
      rewrite !arr4_set4_val ?hr10 /= => r2 [[_ hr20] hr21] /=.
      rewrite !arr4_set4_val ?hr20 /= => r3 [[_ hr30] hr31] /=.
      rewrite ?hly ?hlz /= => rt1 [[_ hrt10] hrt11] /=.
      rewrite !arr4_set4_val ?hrt10 /= => rt2 [[_ hrt20] hrt21] /=.
      rewrite !arr4_set4_val ?hrt20 ?hgc /= => rz1 [[_ hrz10] hrz11] /=.
      rewrite !arr4_set4_val ?hrz10 ?hdc /= => rz [[_ hrz0] hrz1] /=.
      rewrite /arr12_z !Array12.get_setE //= hval hZ_nz.
      rewrite ?hrz0 ?hly ?hdc ?hgc ?hac ?hr20 ?hr30 /=.
      rewrite hrz1 hrz11 hrt21 hrt11 hfy hfz hfg hfd.
      rewrite hr31 hr21 hr11 hfb fp_mont_fp_mul8 fp_mont_fp_mul4 /Z3 /b4_f /b8_f /=; done.
    pose X3 := ja * ja - b8_f.
    seq 14 : (
      arr12_valid p0 /\ Z <> P256.Fp.zero /\
      arr12_x p < P_256 /\ arr12_z p < P_256 /\
      val4_arr gamma < P_256 /\ val4_arr alpha < P_256 /\ val4_arr b4 < P_256 /\ val4_arr x3 < P_256 /\
      fp_mont_fp (arr12_x p) = X3 /\ fp_mont_fp (arr12_z p) = Z3 /\
      fp_mont_fp (val4_arr gamma) = jg /\ fp_mont_fp (val4_arr alpha) = ja /\
      fp_mont_fp (val4_arr b4) = b4_f /\ fp_mont_fp (val4_arr x3) = X3
    ).
    + wp; ecall (pub_fp_sub_fp_hoare t1 b8); wp.
      ecall (pub_fp_sqr_fp_hoare alpha); wp; skip => &hr [hval [hZ_nz [hzc [hly [hdc [hgc [hac [hb4c [hb8c [hfz [hfg [hfa [hfb4 hfb8]]]]]]]]]]]]] /=.
      rewrite ?hac /= => rt1 [[_ hrt10] hrt11] /=.
      rewrite !arr4_set4_val ?hrt10 ?hb8c /= => rx [[_ hrx0] hrx1] /=.
      have hpz : arr12_z p{hr}.[0 <- rx.`1].[1 <- rx.`2].[2 <- rx.`3].[3 <- rx.`4] = arr12_z p{hr}
        by rewrite /arr12_z !Array12.get_setE //=.
      rewrite !arr4_set4_val /arr12_x !Array12.get_setE //= hpz hval hZ_nz ?hrx0 ?hzc ?hgc ?hac ?hb4c /=.
      by rewrite hrx1 hrt11 hfb8 !hfa hfz hfg hfb4 /X3.
    pose Y3 := ja * (b4_f - X3) - P256.Fp.inzmod 8 * (jg * jg).
    wp; ecall (pub_fp_sub_fp_hoare t2 g2); wp.
    ecall (pub_fp_mul2_fp_hoare g2); wp.
    ecall (pub_fp_mul2_fp_hoare g2); wp.
    ecall (pub_fp_mul2_fp_hoare g2); wp.
    ecall (pub_fp_sqr_fp_hoare gamma); wp.
    ecall (pub_fp_mul_fp_hoare alpha t1); wp.
    ecall (pub_fp_sub_fp_hoare b4 x3); wp; skip => &hr [hval [hZ_nz [hxc [hzc [hgc [hac [hb4c [hx3c [hfx [hfz [hfg [hfa [hfb4 hfx3]]]]]]]]]]]]] /=.
    rewrite ?hb4c ?hx3c /= => rt1 [[_ hrt10] hrt11] /=.
    rewrite !arr4_set4_val ?hac ?hrt10 /= => rt2 [[_ hrt20] hrt21] /=.
    rewrite ?hgc /= => rg1 [[_ hrg10] hrg11] /=.
    rewrite !arr4_set4_val ?hrg10 /= => rg2 [[_ hrg20] hrg21] /=.
    rewrite !arr4_set4_val ?hrg20 /= => rg3 [[_ hrg30] hrg31] /=.
    rewrite !arr4_set4_val ?hrg30 /= => rg4 [[_ hrg40] hrg41] /=.
    rewrite !arr4_set4_val ?hrt20 ?hrg40 /= => ry [[_ hry0] hry1] /=.
    have hpx : arr12_x p{hr}.[4 <- ry.`1].[5 <- ry.`2].[6 <- ry.`3].[7 <- ry.`4] = arr12_x p{hr}
      by rewrite /arr12_x !Array12.get_setE //=.
    have hpz' : arr12_z p{hr}.[4 <- ry.`1].[5 <- ry.`2].[6 <- ry.`3].[7 <- ry.`4] = arr12_z p{hr}
      by rewrite /arr12_z !Array12.get_setE //=.
    have hpy : arr12_y p{hr}.[4 <- ry.`1].[5 <- ry.`2].[6 <- ry.`3].[7 <- ry.`4] = val4 ry.`1 ry.`2 ry.`3 ry.`4
      by rewrite /arr12_y !Array12.get_setE //=.
    have hon : P256.on_curve (jac_to_pt X Y Z).
    + have [_ hvj] := hval; rewrite /valid_jac -/X -/Y -/Z hZ_nz /= in hvj; exact hvj.
    have [_ [hv3 hdbl]] := p256_jac_dbl_alg X Y Z hZ_nz hon.
    have hy3_eq : fp_mont_fp (val4 ry.`1 ry.`2 ry.`3 ry.`4) = Y3.
    + by rewrite hry1 hrt21 hrg41 hrt11 hrg31 hrg21 hrg11 !hfa !hfb4 !hfx3 !hfg fp_mont_fp_mul8 /Y3.
    rewrite /arr12_valid /arr12_pt /arr12_canon hpx hpy hpz' ?hxc ?hry0 ?hzc hfx hfz hy3_eq /X3 /Z3 /b8_f /= hv3 hdbl /=; done.
qed.

lemma pub_p256_jac_dbl_pub_spec (p0 : W64.t Array12.t) :
  arr12_valid p0 =>
  phoare [ P256_point_pub.M.p256_jac_dbl_pub :
    p = p0 ==> arr12_valid res /\ arr12_pt res = P256.ec_dbl (arr12_pt p0)
  ] = 1%r.
proof.
  by move=> hv; conseq (: true ==> true) (pub_p256_jac_dbl_pub_hoare p0) => //; last exact pub_p256_jac_dbl_pub_ll.
qed.

(* ============================================================================ *)
(* Part 3: Jacobian Mixed Addition (p256_jac_madd_pub)                          *)
(* ============================================================================ *)

lemma pub_p256_jac_madd_pub_ll : islossless P256_point_pub.M.p256_jac_madd_pub.
proof. by proc; inline *; islossless. qed.

lemma pub_p256_jac_madd_pub_hoare (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  hoare [ P256_point_pub.M.p256_jac_madd_pub :
    p = p0 /\ q = q0 /\ arr12_valid p0 /\ arr8_valid q0 ==>
    arr12_valid res.`1 /\
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.zero => arr12_pt res.`1 = P256.ec_add (arr12_pt p0) (arr8_pt q0)) /\
    (res.`2 <> W64.zero =>
       arr12_pt res.`1 = arr12_pt p0 /\
       P256.ec_add (arr12_pt p0) (arr8_pt q0) = P256.ec_dbl (arr12_pt p0))
  ].
proof.
  proc.
  seq 24 : (
    p = p0 /\ q = q0 /\ arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\
    (nz = W64.zero <=> arr12_z p0 = 0) /\
    r0 = p0.[8] /\ r1 = p0.[9] /\ r2 = p0.[10] /\ r3 = p0.[11]
  ).
  - ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp; skip => &hr [-> [-> [hp hq]]] /=.
    by rewrite /arr12_z => r ->.
  if.
  - wp; skip => &hr [#] -> -> hp hq -> hz0 _ _ _ _ hnz /=.
    have hZ0 : arr12_z p0 = 0 by rewrite -hz0 hnz.
    have hP_inf : arr12_pt p0 = P256.ECInf by rewrite /arr12_pt /jac_to_pt hZ0 fp_mont_fp_zero.
    have [[hx_bd hy_bd] hq_on] := hq.
    have hrz_bd : W4 %% P_256 < P_256 by smt(P_256_pos).
    have hx_eq : arr12_x p0.[0 <- q0.[0]].[1 <- q0.[1]].[2 <- q0.[2]].[3 <- q0.[3]]
                          .[4 <- q0.[4]].[5 <- q0.[5]].[6 <- q0.[6]].[7 <- q0.[7]]
                          .[8 <- W64.one].[9 <- W64.of_int 18446744069414584320]
                          .[10 <- W64.of_int 18446744073709551615].[11 <- W64.of_int 4294967294] = arr8_x q0
      by rewrite /arr12_x /arr8_x !Array12.get_setE //=.
    have hy_eq : arr12_y p0.[0 <- q0.[0]].[1 <- q0.[1]].[2 <- q0.[2]].[3 <- q0.[3]]
                          .[4 <- q0.[4]].[5 <- q0.[5]].[6 <- q0.[6]].[7 <- q0.[7]]
                          .[8 <- W64.one].[9 <- W64.of_int 18446744069414584320]
                          .[10 <- W64.of_int 18446744073709551615].[11 <- W64.of_int 4294967294] = arr8_y q0
      by rewrite /arr12_y /arr8_y !Array12.get_setE //=.
    have hz_eq : arr12_z p0.[0 <- q0.[0]].[1 <- q0.[1]].[2 <- q0.[2]].[3 <- q0.[3]]
                          .[4 <- q0.[4]].[5 <- q0.[5]].[6 <- q0.[6]].[7 <- q0.[7]]
                          .[8 <- W64.one].[9 <- W64.of_int 18446744069414584320]
                          .[10 <- W64.of_int 18446744073709551615].[11 <- W64.of_int 4294967294] = W4 %% P_256
      by rewrite /arr12_z !Array12.get_setE //= -p256_r_mont_val4 /W64.one.
    have hpt : arr12_pt p0.[0 <- q0.[0]].[1 <- q0.[1]].[2 <- q0.[2]].[3 <- q0.[3]]
                          .[4 <- q0.[4]].[5 <- q0.[5]].[6 <- q0.[6]].[7 <- q0.[7]]
                          .[8 <- W64.one].[9 <- W64.of_int 18446744069414584320]
                          .[10 <- W64.of_int 18446744073709551615].[11 <- W64.of_int 4294967294] = arr8_pt q0.
    + rewrite /arr12_pt hx_eq hy_eq hz_eq fp_mont_fp_one /jac_to_pt ifF 1:P256.Fp.ZModpField.oner_neq0 //.
      by rewrite !P256.Fp.ZModpField.mulr1 !P256.Fp.ZModpField.divr1 /arr8_pt.
    have hpt' := hpt; rewrite /arr12_pt in hpt'.
    rewrite /arr12_valid /arr12_canon /valid_jac hpt hpt' hx_eq hy_eq hz_eq.
    by rewrite hx_bd hy_bd hrz_bd hP_inf P256.ec_add_0l hq_on /=.
  - pose X1 := fp_mont_fp (arr12_x p0).
    pose Y1 := fp_mont_fp (arr12_y p0).
    pose Z1 := fp_mont_fp (arr12_z p0).
    pose qx_f := fp_mont_fp (arr8_x q0).
    pose qy_f := fp_mont_fp (arr8_y q0).
    pose z1z1_f := Z1 * Z1.
    pose u2_f := qx_f * z1z1_f.
    pose s2_f := qy_f * Z1 * z1z1_f.
    pose h_f := u2_f - X1.
    pose rr_f := s2_f - Y1.
    seq 36 : (
      p = p0 /\ q = q0 /\ arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\ Z1 <> P256.Fp.zero /\
      val4_arr lx < P_256 /\ val4_arr ly < P_256 /\ val4_arr lz < P_256 /\
      val4_arr qx < P_256 /\ val4_arr qy < P_256 /\
      fp_mont_fp (val4_arr lx) = X1 /\ fp_mont_fp (val4_arr ly) = Y1 /\ fp_mont_fp (val4_arr lz) = Z1 /\
      fp_mont_fp (val4_arr qx) = qx_f /\ fp_mont_fp (val4_arr qy) = qy_f
    ).
    + wp; skip => &hr [#] -> -> hp hq -> hz0 hr0 hr1 hr2 hr3 hnz /=.
      have [[hxc [hyc hzc]] _] := hp.
      have [[hqxc hqyc] _] := hq.
      rewrite /arr12_x in hxc; rewrite /arr12_y in hyc; rewrite /arr12_z in hzc.
      rewrite /arr8_x in hqxc; rewrite /arr8_y in hqyc.
      have hZ_nz : Z1 <> P256.Fp.zero.
      * rewrite /Z1 fp_mont_fp_zero_iff; [have [? _] := val4_bounds p0.[8] p0.[9] p0.[10] p0.[11]; smt() | smt()].
      by rewrite hr0 hr1 hr2 hr3 !arr4_set4_val hxc hyc hzc hqxc hqyc hp hq hZ_nz /X1 /Y1 /Z1 /qx_f /qy_f /arr12_x /arr12_y /arr12_z /arr8_x /arr8_y.
    seq 31 : (
      p = p0 /\ arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\ Z1 <> P256.Fp.zero /\
      val4_arr lx < P_256 /\ val4_arr ly < P_256 /\ val4_arr lz < P_256 /\
      val4_arr z1z1 < P_256 /\ val4_arr u2 < P_256 /\ val4_arr s2 < P_256 /\
      val4_arr h < P_256 /\ val4_arr rr < P_256 /\
      fp_mont_fp (val4_arr lx) = X1 /\ fp_mont_fp (val4_arr ly) = Y1 /\ fp_mont_fp (val4_arr lz) = Z1 /\
      fp_mont_fp (val4_arr z1z1) = z1z1_f /\ fp_mont_fp (val4_arr u2) = u2_f /\
      fp_mont_fp (val4_arr s2) = s2_f /\ fp_mont_fp (val4_arr h) = h_f /\ fp_mont_fp (val4_arr rr) = rr_f /\
      r0 = rr.[0] /\ r1 = rr.[1] /\ r2 = rr.[2] /\ r3 = rr.[3] /\
      (nz = W64.zero <=> h_f = P256.Fp.zero)
    ).
    + wp; ecall (pub_fp_sub_fp_hoare s2 ly); wp.
      ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp.
      ecall (pub_fp_sub_fp_hoare u2 lx); wp.
      ecall (pub_fp_mul_fp_hoare s2 z1z1); wp.
      ecall (pub_fp_mul_fp_hoare qy lz); wp.
      ecall (pub_fp_mul_fp_hoare qx z1z1); wp.
      ecall (pub_fp_sqr_fp_hoare lz); wp; skip => &hr [-> [_ [hp [hq [-> [hZ_nz [hlx [hly [hlz [hqx [hqy [hfx [hfy [hfz [hfqx hf_qy]]]]]]]]]]]]]]] /=.
      rewrite hlz /= => rz [[_ hrz0] hrz1] /=.
      rewrite arr4_set4_val hqx hrz0 /= => ru2 [[_ hru20] hru21] /=.
      rewrite !arr4_set4_val ?hqy ?hlz /= => rs2a [[_ hrs2a0] hrs2a1] /=.
      rewrite !arr4_set4_val ?hrs2a0 ?hrz0 /= => rs2 [[_ hrs20] hrs21] /=.
      rewrite !arr4_set4_val ?hru20 ?hlx /= => rh [[_ hrh0] hrh1] /=.
      rewrite !arr4_set4_val /= => rnz hrnz /=.
      rewrite ?hrs20 ?hly /= => rrr [[_ hrrr0] hrrr1] /=.
      rewrite !arr4_set4_val /= hp hq hZ_nz ?hlx ?hly ?hlz ?hrz0 ?hru20 ?hrs20 ?hrh0 ?hrrr0 /=.
      rewrite hrnz -(fp_mont_fp_zero_iff (val4 rh.`1 rh.`2 rh.`3 rh.`4) _); [smt(val4_bounds) | ].
      rewrite hrh1 hrrr1 hru21 hrs21 hrs2a1 hrz1 !hfx !hfy !hfz !hfqx !hf_qy.
      by rewrite /z1z1_f /u2_f /s2_f /h_f /rr_f /=; split => //; ring.
    if.
    + wp; ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); skip => &hr [[-> [hp [hq [-> [hZ_nz [hlx [hly [hlz [hz1c [hu2c [hs2c [hhc [hrrc [hfx [hfy [hfz [hfz1 [hfu2 [hfs2 [hfh [hfrr [hr0 [hr1 [hr2 [hr3 hh0]]]]]]]]]]]]]]]]]]]]]]]]] hnz0] /=.
      have [_ hvj] := hp.
      have [_ hq_on] := hq.
      have [hm1 [hm2 hm3]] := p256_jac_madd_alg X1 Y1 Z1 qx_f qy_f hZ_nz _ hq_on;
        first by (rewrite /valid_jac -/X1 -/Y1 -/Z1 hZ_nz /= in hvj; exact hvj).
      have hh_eq0 : h_f = P256.Fp.zero by rewrite -hh0 hnz0.
      move=> rnz2 hrnz2 /=.
      case (rnz2 = W64.zero) => [hrz /= | hrnz /=].
      * have hrr0 : rr_f = P256.Fp.zero.
        -- have : val4 r0{hr} r1{hr} r2{hr} r3{hr} = 0 by rewrite -hrnz2 hrz.
           rewrite hr0 hr1 hr2 hr3 -/(val4_arr rr{hr}) -(fp_mont_fp_zero_iff (val4_arr rr{hr}) _);
             [have := val4_arr_bounds rr{hr}; smt() | by rewrite hfrr].
        have hone_nz : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
        rewrite hp hone_nz /= /arr12_pt /arr8_pt; apply hm1; by split.
      * have hrr_nz : rr_f <> P256.Fp.zero.
        -- rewrite -hfrr fp_mont_fp_zero_iff; first by have := val4_arr_bounds rr{hr}; smt().
           by rewrite /val4_arr -hr0 -hr1 -hr2 -hr3 -hrnz2 hrnz.
        have hz_val : val4 W64.zero W64.zero W64.zero W64.zero = 0 by rewrite /val4 !W64.to_uint0.
        have hpz : arr12_pt (p0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                              .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                              .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero]) = P256.ECInf
          by rewrite /arr12_pt /arr12_z /jac_to_pt !Array12.get_setE //= /val4 !W64.to_uint0 fp_mont_fp_zero.
        rewrite /arr12_valid /arr12_canon /valid_jac hpz /arr12_x /arr12_y /arr12_z !Array12.get_setE //= hz_val P_256_pos fp_mont_fp_zero /= /arr12_pt /arr8_pt.
        by rewrite eq_sym (hm2 _); [split |].
    + pose hh_f := h_f * h_f.
      pose si_f := P256.Fp.inzmod 4 * hh_f.
      pose sj_f := h_f * si_f.
      pose sr_f := P256.f2 * rr_f.
      pose sv_f := X1 * si_f.
      pose X3_f := sr_f * sr_f - sj_f - P256.f2 * sv_f.
      pose Y3_f := sr_f * (sv_f - X3_f) - P256.f2 * (Y1 * sj_f).
      pose Z3_f := (Z1 + h_f) * (Z1 + h_f) - z1z1_f - hh_f.
      seq 30 : (
        arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\ Z1 <> P256.Fp.zero /\ h_f <> P256.Fp.zero /\
        val4_arr lx < P_256 /\ val4_arr ly < P_256 /\ val4_arr lz < P_256 /\
        val4_arr z1z1 < P_256 /\ val4_arr h < P_256 /\ val4_arr hh < P_256 /\
        val4_arr sj < P_256 /\ val4_arr sr < P_256 /\ val4_arr sv < P_256 /\
        fp_mont_fp (val4_arr lx) = X1 /\ fp_mont_fp (val4_arr ly) = Y1 /\ fp_mont_fp (val4_arr lz) = Z1 /\
        fp_mont_fp (val4_arr z1z1) = z1z1_f /\ fp_mont_fp (val4_arr h) = h_f /\
        fp_mont_fp (val4_arr hh) = hh_f /\ fp_mont_fp (val4_arr sj) = sj_f /\
        fp_mont_fp (val4_arr sr) = sr_f /\ fp_mont_fp (val4_arr sv) = sv_f
      ).
      * wp; ecall (pub_fp_mul_fp_hoare lx si); wp.
        ecall (pub_fp_mul2_fp_hoare rr); wp.
        ecall (pub_fp_mul_fp_hoare h si); wp.
        ecall (pub_fp_mul2_fp_hoare si); wp.
        ecall (pub_fp_mul2_fp_hoare hh); wp.
        ecall (pub_fp_sqr_fp_hoare h); wp; skip => &hr [[_ [hp [hq [-> [hZ_nz [hlx [hly [hlz [hz1c [hu2c [hs2c [hhc [hrrc [hfx [hfy [hfz [hfz1 [hfu2 [hfs2 [hfh [hfrr [_ [_ [_ [_ hh0]]]]]]]]]]]]]]]]]]]]]]]]] hnz_nz] /=.
        have hh_nz : h_f <> P256.Fp.zero by smt().
        rewrite ?hhc /= => rhh [[_ hrhh0] hrhh1] /=.
        rewrite !arr4_set4_val ?hrhh0 /= => rsi1 [[_ hrsi10] hrsi11] /=.
        rewrite !arr4_set4_val ?hrsi10 /= => rsi [[_ hrsi0] hrsi1] /=.
        rewrite !arr4_set4_val ?hhc ?hrsi0 /= => rsj [[_ hrsj0] hrsj1] /=.
        rewrite ?hrrc /= => rsr [[_ hrsr0] hrsr1] /=.
        rewrite ?hlx ?hrsi0 /= => rsv [[_ hrsv0] hrsv1] /=.
        rewrite !arr4_set4_val /= hp hq hZ_nz hh_nz ?hlx ?hly ?hlz ?hz1c ?hhc ?hrhh0 ?hrsj0 ?hrsr0 ?hrsv0 /=.
        rewrite hrsj1 hrsv1 hrsi1 hrsi11 hrhh1 fp_mont_fp_mul4 hrsr1 !hfx !hfy !hfz !hfz1 !hfh !hfrr.
        by rewrite /hh_f /sj_f /sr_f /sv_f /=.
      seq 24 : (
        arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\ Z1 <> P256.Fp.zero /\ h_f <> P256.Fp.zero /\
        arr12_x p < P_256 /\
        val4_arr ly < P_256 /\ val4_arr lz < P_256 /\ val4_arr z1z1 < P_256 /\ val4_arr h < P_256 /\
        val4_arr hh < P_256 /\ val4_arr sj < P_256 /\ val4_arr sr < P_256 /\ val4_arr sv < P_256 /\
        val4_arr x3 < P_256 /\
        fp_mont_fp (arr12_x p) = X3_f /\
        fp_mont_fp (val4_arr ly) = Y1 /\ fp_mont_fp (val4_arr lz) = Z1 /\
        fp_mont_fp (val4_arr z1z1) = z1z1_f /\ fp_mont_fp (val4_arr h) = h_f /\
        fp_mont_fp (val4_arr hh) = hh_f /\ fp_mont_fp (val4_arr sj) = sj_f /\
        fp_mont_fp (val4_arr sr) = sr_f /\ fp_mont_fp (val4_arr sv) = sv_f /\
        fp_mont_fp (val4_arr x3) = X3_f
      ).
      * wp; ecall (pub_fp_sub_fp_hoare t1 t2); wp.
        ecall (pub_fp_mul2_fp_hoare sv); wp.
        ecall (pub_fp_sub_fp_hoare t1 sj); wp.
        ecall (pub_fp_sqr_fp_hoare sr); wp; skip => &hr [hp [hq [-> [hZ_nz [hh_nz [hlx [hly [hlz [hz1c [hhc [hhhc [hsjc [hsrc [hsvc [hfx [hfy [hfz [hfz1 [hfh [hfhh [hfsj [hfsr hfsv]]]]]]]]]]]]]]]]]]]]]] /=.
        rewrite ?hsrc /= => r1 [[_ hr10] hr11] /=.
        rewrite !arr4_set4_val ?hr10 ?hsjc /= => r2 [[_ hr20] hr21] /=.
        rewrite ?hsvc /= => r3 [[_ hr30] hr31] /=.
        rewrite !arr4_set4_val ?hr20 ?hr30 /= => rx3 [[_ hrx30] hrx31] /=.
        rewrite /arr12_x !Array12.get_setE //= !arr4_set4_val hp hq hZ_nz hh_nz.
        rewrite ?hrx30 ?hly ?hlz ?hz1c ?hhc ?hhhc ?hsjc ?hsrc ?hsvc hfy hfz hfz1 hfh hfhh hfsj hfsr hfsv.
        by rewrite hrx31 hr21 hr11 hr31 !hfsr !hfsj !hfsv /X3_f.
      seq 25 : (
        arr12_valid p0 /\ arr8_valid q0 /\ need_dbl = W64.zero /\ Z1 <> P256.Fp.zero /\ h_f <> P256.Fp.zero /\
        arr12_x p < P_256 /\ arr12_y p < P_256 /\
        val4_arr lz < P_256 /\ val4_arr z1z1 < P_256 /\ val4_arr h < P_256 /\ val4_arr hh < P_256 /\
        fp_mont_fp (arr12_x p) = X3_f /\ fp_mont_fp (arr12_y p) = Y3_f /\
        fp_mont_fp (val4_arr lz) = Z1 /\ fp_mont_fp (val4_arr z1z1) = z1z1_f /\
        fp_mont_fp (val4_arr h) = h_f /\ fp_mont_fp (val4_arr hh) = hh_f
      ).
      * wp; ecall (pub_fp_sub_fp_hoare t2 t1); wp.
        ecall (pub_fp_mul2_fp_hoare t1); wp.
        ecall (pub_fp_mul_fp_hoare ly sj); wp.
        ecall (pub_fp_mul_fp_hoare sr t1); wp.
        ecall (pub_fp_sub_fp_hoare sv x3); wp; skip => &hr [hp [hq [-> [hZ_nz [hh_nz [hxc [hly [hlz [hz1c [hhc [hhhc [hsjc [hsrc [hsvc [hx3c [hfx [hfy [hfz [hfz1 [hfh [hfhh [hfsj [hfsr [hfsv hfx3]]]]]]]]]]]]]]]]]]]]]]]] /=.
        rewrite ?hsvc ?hx3c /= => r1 [[_ hr10] hr11] /=.
        rewrite !arr4_set4_val ?hsrc ?hr10 /= => r2 [[_ hr20] hr21] /=.
        rewrite ?hly ?hsjc /= => r3 [[_ hr30] hr31] /=.
        rewrite !arr4_set4_val ?hr30 /= => r4 [[_ hr40] hr41] /=.
        rewrite !arr4_set4_val ?hr20 ?hr40 /= => ry3 [[_ hry30] hry31] /=.
        have hpx : arr12_x p{hr}.[4 <- ry3.`1].[5 <- ry3.`2].[6 <- ry3.`3].[7 <- ry3.`4] = arr12_x p{hr}
          by rewrite /arr12_x !Array12.get_setE //=.
        rewrite /arr12_y !Array12.get_setE //= hpx hp hq hZ_nz hh_nz ?hxc ?hry30 ?hlz ?hz1c ?hhc ?hhhc.
        by rewrite hry31 hr21 hr41 hr11 hr31 !hfx !hfz !hfz1 !hfh !hfhh !hfsr !hfsv !hfx3 !hfy !hfsj /Y3_f.
      wp; ecall (pub_fp_sub_fp_hoare t2 hh); wp.
      ecall (pub_fp_sub_fp_hoare t2 z1z1); wp.
      ecall (pub_fp_sqr_fp_hoare t1); wp.
      ecall (pub_fp_add_fp_hoare lz h); wp; skip => &hr [hp [hq [-> [hZ_nz [hh_nz [hxc [hyc [hlz [hz1c [hhc [hhhc [hfx [hfy [hfz [hfz1 [hfh hfhh]]]]]]]]]]]]]]]] /=.
      rewrite ?hlz ?hhc /= => r1 [[_ hr10] hr11] /=.
      rewrite !arr4_set4_val ?hr10 /= => r2 [[_ hr20] hr21] /=.
      rewrite !arr4_set4_val ?hr20 ?hz1c /= => r3 [[_ hr30] hr31] /=.
      rewrite !arr4_set4_val ?hr30 ?hhhc /= => rz3 [[_ hrz30] hrz31] /=.
      have hpx : arr12_x p{hr}.[8 <- rz3.`1].[9 <- rz3.`2].[10 <- rz3.`3].[11 <- rz3.`4] = arr12_x p{hr}
        by rewrite /arr12_x !Array12.get_setE //=.
      have hpy : arr12_y p{hr}.[8 <- rz3.`1].[9 <- rz3.`2].[10 <- rz3.`3].[11 <- rz3.`4] = arr12_y p{hr}
        by rewrite /arr12_y !Array12.get_setE //=.
      have hpz : arr12_z p{hr}.[8 <- rz3.`1].[9 <- rz3.`2].[10 <- rz3.`3].[11 <- rz3.`4] = val4 rz3.`1 rz3.`2 rz3.`3 rz3.`4
        by rewrite /arr12_z !Array12.get_setE //=.
      have [_ hvj] := hp.
      have [_ hq_on] := hq.
      have hon_p0 : P256.on_curve (arr12_pt p0)
        by rewrite /valid_jac -/X1 -/Y1 -/Z1 hZ_nz /= in hvj; exact hvj.
      have [_ [_ hm3]] := p256_jac_madd_alg X1 Y1 Z1 qx_f qy_f hZ_nz hon_p0 hq_on.
      have [_ [hv3 hadd]] := hm3 hh_nz.
      have hfz3 : fp_mont_fp (val4 rz3.`1 rz3.`2 rz3.`3 rz3.`4) = Z3_f
        by rewrite hrz31 hr31 hr21 hr11 !hfz !hfh !hfz1 !hfhh /Z3_f.
      by rewrite /arr12_valid /arr12_canon /arr12_pt /arr8_pt hpx hpy hpz ?hxc ?hyc hrz30 hfx hfy hfz3 hv3 hadd /=.
qed.

lemma pub_p256_jac_madd_pub_spec (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  arr12_valid p0 =>
  arr8_valid q0 =>
  phoare [ P256_point_pub.M.p256_jac_madd_pub :
    p = p0 /\ q = q0 ==>
    arr12_valid res.`1 /\
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.zero => arr12_pt res.`1 = P256.ec_add (arr12_pt p0) (arr8_pt q0)) /\
    (res.`2 <> W64.zero =>
       arr12_pt res.`1 = arr12_pt p0 /\
       P256.ec_add (arr12_pt p0) (arr8_pt q0) = P256.ec_dbl (arr12_pt p0))
  ] = 1%r.
proof.
  by move=> hp hq; conseq (: true ==> true) (pub_p256_jac_madd_pub_hoare p0 q0) => //; last exact pub_p256_jac_madd_pub_ll.
qed.

end section P256PubJac.

section P256PubWnaf.

(* ============================================================================ *)
(* Part 4: Public wNAF Encoder (p256_wnaf_encode_pub)                           *)
(* ============================================================================ *)

op val5u (t0 t1 t2 t3 t4 : W64.t) : int = val4 t0 t1 t2 t3 + W4 * W64.to_uint t4.

lemma val5u_bounds (t0 t1 t2 t3 t4 : W64.t) :
  0 <= val5u t0 t1 t2 t3 t4 < W5.
proof.
  have ? := val4_bounds t0 t1 t2 t3; have ? := to_uint_bound t4.
  rewrite /val5u /W5 /W4 /W3 /W2 /W; smt().
qed.

local lemma or2_zero_iff (a b : W64.t) :
  (a `|` b = W64.zero) <=> (a = W64.zero /\ b = W64.zero).
proof.
  split => [h | [-> ->]]; last by rewrite W64.orw0.
  rewrite W64.wordP in h.
  split; apply W64.wordP => i hi; have := h i hi; rewrite W64.orwE W64.zerowE //; smt().
qed.

local lemma or5_zero_iff (t0 t1 t2 t3 t4 : W64.t) :
  ((((t0 `|` t1) `|` t2) `|` t3) `|` t4 = W64.zero) <=> val5u t0 t1 t2 t3 t4 = 0.
proof.
  rewrite or2_zero_iff or4_zero -val4_eq0.
  have ? := val4_bounds t0 t1 t2 t3; have ? := to_uint_bound t4.
  rewrite /val5u W64.to_uint_eq W64.to_uint0 /W4 /W3 /W2 /W; smt().
qed.

local lemma trunc8_mask63_small (w : W64.t) :
  0 <= W64.to_uint w < 64 =>
  truncateu8 w `&` W8.of_int 63 = W8.of_int (W64.to_uint w).
proof.
  move=> hw; rewrite /truncateu8; apply W8.to_uint_eq.
  have -> : W8.of_int 63 = W8.of_int (2 ^ 6 - 1) by done.
  rewrite (W8.to_uint_and_mod 6 _ _) 1://.
  by rewrite !W8.of_uintK (_ : W8.modulus = 256) //=; smt().
qed.

local lemma pow2_le_exp2 (a b : int) :
  0 <= a => 0 <= b => exp 2 a <= exp 2 b => a <= b.
proof.
  move=> ha hb hle; case: (a <= b) => // hgt.
  have h1 : exp 2 (b + 1) <= exp 2 a by apply ler_weexpn2l => //; smt().
  have h2 : exp 2 b < exp 2 (b + 1) by rewrite exprS //; smt(pow2_ge0).
  smt().
qed.

local lemma pow2_15_val : exp 2 15 = 32768.
proof.
  have -> : 15 = 8 + 4 + 2 + 1 by ring.
  by rewrite !exprD_nneg // p256_exp2_8 p256_exp2_4 p256_exp2_2 p256_exp2_1.
qed.

local lemma truncateu16_of_small (x : int) :
  -32768 <= x <= 32767 =>
  W16.to_sint (truncateu16 (W64.of_int x)) = x.
proof.
  move=> hx.
  rewrite /truncateu16 W16.to_sintE W16.of_uintK W64.of_uintK /W16.smod /=.
  smt(modzMDr modz_small).
qed.

local lemma shr1_val_m2 (hi lo : W64.t) :
  W64.to_uint ((lo `>>` W8.of_int 1) `|` (hi `<<` W8.of_int 63)) =
  W64.to_uint lo %/ 2 + (W64.to_uint hi %% 2) * (W %/ 2).
proof.
  have hdisj : (lo `>>` W8.of_int 1) `&` (hi `<<` W8.of_int 63) = W64.zero
    by rewrite (W64.shr_shrw 1 lo _) 1:// (W64.shl_shlw 63 hi _) 1://; apply W64.shrw_shlw_disjoint.
  rewrite (W64.to_uint_orw_disjoint _ _ hdisj) (W64.shr_div_le lo 1 _) 1:// expr1.
  rewrite (W64.shl_shlw 63 hi _) 1:// W64.to_uint_shl // W64_mod.
  have h2_63 : 2 ^ 63 = W %/ 2 by rewrite /W.
  rewrite h2_63; have := divz_eq (W64.to_uint hi) 2; have := to_uint_bound hi; rewrite /W; smt(modzMDr).
qed.

local lemma shr1_val5u (t0 t1 t2 t3 t4 : W64.t) :
  let t0' = (t0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63) in
  let t1' = (t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63) in
  let t2' = (t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63) in
  let t3' = (t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63) in
  let t4' = t4 `>>` W8.of_int 1 in
  2 * val5u t0' t1' t2' t3' t4' + (val5u t0 t1 t2 t3 t4 %% 2) = val5u t0 t1 t2 t3 t4.
proof.
  move=> /=.
  have ht0m : val5u t0 t1 t2 t3 t4 %% 2 = W64.to_uint t0 %% 2.
  - have hWe : W = (W %/ 2) * 2 by rewrite /W.
    rewrite /val5u /val4 /W4 /W3 /W2 {1}hWe.
    have -> : W64.to_uint t0 + W %/ 2 * 2 * W64.to_uint t1 + (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t2 +
              (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t3 +
              (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t4 =
              W64.to_uint t0 + (W %/ 2 * W64.to_uint t1 + (W %/ 2 * (W %/ 2 * 2)) * W64.to_uint t2 +
              (W %/ 2 * (W %/ 2 * 2) * (W %/ 2 * 2)) * W64.to_uint t3 +
              (W %/ 2 * (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2)) * W64.to_uint t4) * 2 by ring.
    by rewrite modzMDr.
  rewrite ht0m /val5u /val4 !shr1_val_m2 (W64.shr_div_le t4 1 _) 1:// expr1.
  have ? := divz_eq (W64.to_uint t0) 2; have ? := divz_eq (W64.to_uint t1) 2;
  have ? := divz_eq (W64.to_uint t2) 2; have ? := divz_eq (W64.to_uint t3) 2;
  have ? := divz_eq (W64.to_uint t4) 2;
  have ? := to_uint_bound t0; have ? := to_uint_bound t1; have ? := to_uint_bound t2;
  have ? := to_uint_bound t3; have ? := to_uint_bound t4.
  rewrite /W4 /W3 /W2 /W; smt().
qed.

local lemma add5_u64_carry (t0 t1 t2 t3 t4 add : W64.t) :
  let (c0, r0) = W64.addc t0 add false in
  let (c1, r1) = W64.addc t1 W64.zero c0 in
  let (c2, r2) = W64.addc t2 W64.zero c1 in
  let (c3, r3) = W64.addc t3 W64.zero c2 in
  let (c4, r4) = W64.addc t4 W64.zero c3 in
  val5u r0 r1 r2 r3 r4 + W5 * b2i c4 = val5u t0 t1 t2 t3 t4 + W64.to_uint add.
proof.
  have e0 := addc_eq t0 add false.
  have e1 := addc_eq t1 W64.zero (W64.addc t0 add false).`1 .
  have e2 := addc_eq t2 W64.zero (W64.addc t1 W64.zero (W64.addc t0 add false).`1).`1 .
  have e3 := addc_eq t3 W64.zero (W64.addc t2 W64.zero (W64.addc t1 W64.zero (W64.addc t0 add false).`1).`1).`1 .
  have e4 := addc_eq t4 W64.zero (W64.addc t3 W64.zero (W64.addc t2 W64.zero (W64.addc t1 W64.zero (W64.addc t0 add false).`1).`1).`1).`1 .
  move: e0 e1 e2 e3 e4;
  case (W64.addc t0 add false) => c0 r0 /=;
  case (W64.addc t1 W64.zero c0) => c1 r1 /=;
  case (W64.addc t2 W64.zero c1) => c2 r2 /=;
  case (W64.addc t3 W64.zero c2) => c3 r3 /=;
  case (W64.addc t4 W64.zero c3) => c4 r4 /=.
  rewrite /val5u /val4 ?W64.to_uint0 ?b2i0 /W5 /W4 /W3 /W2 /W; smt(W64.to_uint0 b2i0).
qed.

local lemma p256_wnaf_step_math
  (t0 t1 t2 t3 t4 modw mask half : W64.t) (wi ii : int) :
  2 <= wi <= 15 =>
  0 <= ii <= 256 =>
  modw = W64.of_int (exp 2 wi) =>
  mask = W64.of_int (exp 2 wi - 1) =>
  half = W64.of_int (exp 2 (wi - 1)) =>
  val5u t0 t1 t2 t3 t4 <> 0 =>
  val5u t0 t1 t2 t3 t4 * exp 2 ii <= W4 =>
  let T = val5u t0 t1 t2 t3 t4 in
  if (t0 `&` W64.one <> W64.zero) then
    let d0 = t0 `&` mask in
    if (half \ule d0) then
      let add = modw - d0 in
      let d1 = d0 - modw in
      let (c0, r0) = W64.addc t0 add false in
      let (c1, r1) = W64.addc t1 W64.zero c0 in
      let (c2, r2) = W64.addc t2 W64.zero c1 in
      let (c3, r3) = W64.addc t3 W64.zero c2 in
      let (_0, r4) = W64.addc t4 W64.zero c3 in
      let t0' = (r0 `>>` W8.of_int 1) `|` (r1 `<<` W8.of_int 63) in
      let t1' = (r1 `>>` W8.of_int 1) `|` (r2 `<<` W8.of_int 63) in
      let t2' = (r2 `>>` W8.of_int 1) `|` (r3 `<<` W8.of_int 63) in
      let t3' = (r3 `>>` W8.of_int 1) `|` (r4 `<<` W8.of_int 63) in
      let t4' = r4 `>>` W8.of_int 1 in
      let d16 = truncateu16 d1 in
      val5u t0' t1' t2' t3' t4' * exp 2 (ii + 1) <= W4 /\
      2 * val5u t0' t1' t2' t3' t4' + W16.to_sint d16 = T /\
      W16.to_sint d16 %% 2 <> 0 /\ -exp 2 (wi - 1) < W16.to_sint d16 < exp 2 (wi - 1)
    else
      let r0 = t0 - d0 in
      let t0' = (r0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63) in
      let t1' = (t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63) in
      let t2' = (t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63) in
      let t3' = (t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63) in
      let t4' = t4 `>>` W8.of_int 1 in
      let d16 = truncateu16 d0 in
      val5u t0' t1' t2' t3' t4' * exp 2 (ii + 1) <= W4 /\
      2 * val5u t0' t1' t2' t3' t4' + W16.to_sint d16 = T /\
      W16.to_sint d16 %% 2 <> 0 /\ -exp 2 (wi - 1) < W16.to_sint d16 < exp 2 (wi - 1)
  else
    let t0' = (t0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63) in
    let t1' = (t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63) in
    let t2' = (t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63) in
    let t3' = (t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63) in
    let t4' = t4 `>>` W8.of_int 1 in
    val5u t0' t1' t2' t3' t4' * exp 2 (ii + 1) <= W4 /\
    2 * val5u t0' t1' t2' t3' t4' = T.
proof.
  move=> hw_bd hii_bd hmw hms hhf hTnz hpow_le /=.
  have h2w_lo : 4 <= exp 2 wi by rewrite -p256_exp2_2; apply (ler_weexpn2l 2 _ 2 wi) => //; smt().
  have h2w_hi : exp 2 wi <= 32768 by rewrite -pow2_15_val; apply (ler_weexpn2l 2 _ wi 15) => //; smt().
  have h2w_bd : 4 <= exp 2 wi <= 32768 by smt().
  have hhalf_bd : 2 <= exp 2 (wi - 1) <= 16384.
  - have h2w_split : exp 2 wi = 2 * exp 2 (wi - 1) by rewrite (_ : wi = (wi - 1) + 1) 1:/# exprS 1:/#.
    smt().
  pose T := val5u t0 t1 t2 t3 t4.
  have hT_bd : 0 < T < W5 by have ? := val5u_bounds t0 t1 t2 t3 t4; smt().
  have [hii0 hii256] := hii_bd.
  have h2i_pos : 0 < exp 2 ii by exact (pow2_ge0 ii hii0).
  have hpow_step : exp 2 (ii + 1) = 2 * exp 2 ii by rewrite exprS 1:hii0; ring.
  have h256_eq : W4 = exp 2 ii * exp 2 (256 - ii).
  - rewrite -p256_exp2_256 -exprD_nneg; [smt() | smt() | congr; ring].
  have hT_rem : T <= exp 2 (256 - ii) by move: hpow_le; rewrite h256_eq; smt(pow2_ge0).
  have ht0_lsb : W64.to_uint (t0 `&` W64.one) = T %% 2.
  - have -> : W64.one = W64.of_int (2 ^ 1 - 1) by done.
    rewrite W64.to_uint_and_mod // expr1.
    have hWe : W = (W %/ 2) * 2 by rewrite /W.
    rewrite /T /val5u /val4 /W4 /W3 /W2 {1}hWe.
    have -> : W64.to_uint t0 + W %/ 2 * 2 * W64.to_uint t1 +
              (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t2 +
              (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t3 +
              (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2) * W64.to_uint t4 =
              W64.to_uint t0 + (W %/ 2 * W64.to_uint t1 + (W %/ 2 * (W %/ 2 * 2)) * W64.to_uint t2 +
              (W %/ 2 * (W %/ 2 * 2) * (W %/ 2 * 2)) * W64.to_uint t3 +
              (W %/ 2 * (W %/ 2 * 2) * (W %/ 2 * 2) * (W %/ 2 * 2)) * W64.to_uint t4) * 2 by ring.
    by rewrite modzMDr.
  have hmod_step : W64.to_uint (t0 `&` mask) = T %% exp 2 wi.
  - rewrite hms (W64.to_uint_and_mod wi t0 _) 1:/#.
    have hWw : W = (W %/ exp 2 wi) * exp 2 wi.
    + have hmod0 : W %% exp 2 wi = 0
        by rewrite -p256_exp2_64 (_ : 64 = (64 - wi) + wi) 1:/# exprD_nneg 1:/# 1:/# modzMl.
      by rewrite {1}(divz_eq W (exp 2 wi)) hmod0 addr0.
    have hstep_sum : T =
      W64.to_uint t0 + ((W64.to_uint t1 + W * W64.to_uint t2 +
      W * W * W64.to_uint t3 + W * W * W * W64.to_uint t4) * (W %/ exp 2 wi)) * exp 2 wi.
    + have -> : ((W64.to_uint t1 + W * W64.to_uint t2 +
                  W * W * W64.to_uint t3 + W * W * W * W64.to_uint t4) * (W %/ exp 2 wi)) * exp 2 wi =
                (W64.to_uint t1 + W * W64.to_uint t2 +
                 W * W * W64.to_uint t3 + W * W * W * W64.to_uint t4) * ((W %/ exp 2 wi) * exp 2 wi) by ring.
      by rewrite -hWw /T /val5u /val4 /W4 /W3 /W2; ring.
    by rewrite hstep_sum modzMDr.
  have h2w_even : exp 2 wi = exp 2 (wi - 1) * 2
    by rewrite (_ : wi = (wi - 1) + 1) 1:/# exprS 1:/# mulrC.
  case ((t0 `&` W64.one) <> W64.zero) => [hodd /= | heven /=].
  - have hT_odd : T %% 2 = 1
      by move: hodd; rewrite W64.to_uint_eq W64.to_uint0 ht0_lsb; smt(modz_cmp).
    pose d_u := t0 `&` mask.
    have hdu_eq : W64.to_uint d_u = T %% exp 2 wi by exact hmod_step.
    have hdu_bd : 0 <= W64.to_uint d_u < exp 2 wi by rewrite hdu_eq; smt(modz_cmp).
    have hhalf_even : exp 2 (wi - 1) %% 2 = 0
      by rewrite (_ : wi - 1 = (wi - 2) + 1) 1:/# exprS 1:/# mulrC modzMl.
    have hdu_odd : W64.to_uint d_u %% 2 = 1.
    + rewrite hdu_eq.
      have hdiv := divz_eq T (exp 2 wi); rewrite h2w_even in hdiv.
      have -> : T %% exp 2 wi = T + (-(T %/ exp 2 wi) * exp 2 (wi - 1)) * 2 by smt().
      by rewrite modzMDr; exact hT_odd.
    case (half \ule d_u) => [hge /= | hlt /=].
    + have hdu_ge : exp 2 (wi - 1) + 1 <= W64.to_uint d_u
        by move: hge hhalf_even hdu_odd; rewrite hhf W64.uleE W64.of_uintK W64_mod /W modz_small 1:/#; smt().
      have hT_gt_half : exp 2 (wi - 1) < T.
      * have hdiv := divz_eq T (exp 2 wi).
        have hq0 : 0 <= T %/ exp 2 wi by apply divz_ge0; smt().
        have hqm0 : 0 <= (T %/ exp 2 wi) * exp 2 wi by apply mulr_ge0; smt().
        smt().
      have hii_rem_gt : wi <= 256 - ii.
      * have h1 : exp 2 (wi - 1) < exp 2 (256 - ii) by smt().
        case (wi <= 256 - ii) => // hbad.
        have hle_rem : exp 2 (256 - ii) <= exp 2 (wi - 1) by apply ler_weexpn2l => //; smt().
        smt().
      have hT_lt_rem : T < exp 2 (256 - ii).
      * case (T = exp 2 (256 - ii)) => [hTeq |]; last by smt().
        have h2rem_even : exp 2 (256 - ii) %% 2 = 0
          by rewrite (_ : 256 - ii = (256 - ii - 1) + 1) 1:/# exprS 1:/# mulrC modzMl.
        smt().
      have hd_eq : d_u - modw = W64.of_int (W64.to_uint d_u - exp 2 wi).
      * have hmod_2w : exp 2 wi %% W = exp 2 wi by apply modz_small; rewrite /W; smt().
        apply W64.to_uint_eq; rewrite hmw W64.to_uintD W64.to_uintN !W64.of_uintK ?W64_mod.
        by rewrite hmod_2w modzDmr.
      have hd16_v : W16.to_sint (truncateu16 (d_u - modw)) = W64.to_uint d_u - exp 2 wi
        by rewrite hd_eq truncateu16_of_small; smt().
      have hule_du : d_u \ule modw
        by rewrite hmw W64.uleE W64.of_uintK W64_mod /W modz_small 1:/#; smt().
      have hadd_u : W64.to_uint (modw - d_u) = exp 2 wi - W64.to_uint d_u
        by rewrite W64.to_uintB; [exact hule_du | rewrite hmw W64.of_uintK W64_mod /W modz_small 1:/#; smt()].
      have hadd_step := add5_u64_carry t0 t1 t2 t3 t4 (modw - d_u).
      move: hadd_step;
      case (W64.addc t0 (modw - d_u) false) => cf0 nt0 /=;
      case (W64.addc t1 W64.zero cf0) => cf1 nt1 /=;
      case (W64.addc t2 W64.zero cf1) => cf2 nt2 /=;
      case (W64.addc t3 W64.zero cf2) => cf3 nt3 /=;
      case (W64.addc t4 W64.zero cf3) => cf4 nt4 /= heq_sum.
      have hTmid_le : T + (exp 2 wi - W64.to_uint d_u) <= exp 2 (256 - ii).
      * pose qm := exp 2 (256 - ii - wi).
        have hqm : exp 2 (256 - ii) = qm * exp 2 wi by rewrite /qm -exprD_nneg 1:/# 1:/#; congr; ring.
        have hT_div := divz_eq T (exp 2 wi).
        have hsum_eq : T + (exp 2 wi - W64.to_uint d_u) = (T %/ exp 2 wi + 1) * exp 2 wi
          by rewrite hdu_eq; smt().
        have hq_lt : (T %/ exp 2 wi) * exp 2 wi < qm * exp 2 wi
          by move: hT_lt_rem hqm hT_div hdu_eq hdu_bd; smt().
        have hq_le : T %/ exp 2 wi + 1 <= qm.
        -- case: (T %/ exp 2 wi + 1 <= qm) => // hbad.
           have : qm * exp 2 wi <= (T %/ exp 2 wi) * exp 2 wi by apply ler_wpmul2r; smt().
           smt().
        by rewrite hsum_eq hqm; apply ler_wpmul2r; smt().
      have hTmid_W4 : T + (exp 2 wi - W64.to_uint d_u) <= W4.
      * have hle_256 : exp 2 (256 - ii) <= exp 2 256 by apply ler_weexpn2l => //; smt().
        rewrite -p256_exp2_256; smt().
      have hcf4 : !cf4
        by have ? := val5u_bounds nt0 nt1 nt2 nt3 nt4; move: heq_sum hTmid_W4 hadd_u; rewrite -/T /W5 /W4 /W3 /W2 /W /b2i; smt().
      have hTmid_val : val5u nt0 nt1 nt2 nt3 nt4 = T + exp 2 wi - W64.to_uint d_u
        by move: heq_sum hcf4 hadd_u; rewrite -/T /b2i; smt().
      have hTmid_even : val5u nt0 nt1 nt2 nt3 nt4 %% 2 = 0
        by rewrite hTmid_val h2w_even; move: hT_odd hdu_odd; smt().
      have hd_sub_eq : W64.to_uint d_u - exp 2 wi = W64.to_uint d_u + (- exp 2 (wi - 1)) * 2
        by rewrite h2w_even; ring.
      have hd_odd_sub : (W64.to_uint d_u - exp 2 wi) %% 2 = 1
        by rewrite hd_sub_eq modzMDr hdu_odd.
      have hshr := shr1_val5u nt0 nt1 nt2 nt3 nt4; rewrite hTmid_even /= in hshr.
      have hle_rem_mul : val5u nt0 nt1 nt2 nt3 nt4 * exp 2 ii <= exp 2 (256 - ii) * exp 2 ii
        by apply ler_wpmul2r; smt().
      have hle_w4 : val5u ((nt0 `>>` W8.of_int 1) `|` (nt1 `<<` W8.of_int 63))
                          ((nt1 `>>` W8.of_int 1) `|` (nt2 `<<` W8.of_int 63))
                          ((nt2 `>>` W8.of_int 1) `|` (nt3 `<<` W8.of_int 63))
                          ((nt3 `>>` W8.of_int 1) `|` (nt4 `<<` W8.of_int 63)) (nt4 `>>` W8.of_int 1) *
                    exp 2 (ii + 1) <= W4.
      * have -> : val5u ((nt0 `>>` W8.of_int 1) `|` (nt1 `<<` W8.of_int 63))
                          ((nt1 `>>` W8.of_int 1) `|` (nt2 `<<` W8.of_int 63))
                          ((nt2 `>>` W8.of_int 1) `|` (nt3 `<<` W8.of_int 63))
                          ((nt3 `>>` W8.of_int 1) `|` (nt4 `<<` W8.of_int 63)) (nt4 `>>` W8.of_int 1) *
                    exp 2 (ii + 1) =
                  (2 * val5u ((nt0 `>>` W8.of_int 1) `|` (nt1 `<<` W8.of_int 63))
                             ((nt1 `>>` W8.of_int 1) `|` (nt2 `<<` W8.of_int 63))
                             ((nt2 `>>` W8.of_int 1) `|` (nt3 `<<` W8.of_int 63))
                             ((nt3 `>>` W8.of_int 1) `|` (nt4 `<<` W8.of_int 63)) (nt4 `>>` W8.of_int 1)) * exp 2 ii
          by rewrite hpow_step; ring.
        by rewrite hshr h256_eq (mulrC (exp 2 ii)); exact hle_rem_mul.
      rewrite hd16_v; move: hle_w4 hshr hTmid_val hpow_step h2i_pos hd_odd_sub; smt().
    + have hdu_lt : 1 <= W64.to_uint d_u < exp 2 (wi - 1)
        by move: hlt hdu_odd; rewrite hhf W64.uleE W64.of_uintK W64_mod /W modz_small 1:/#; smt().
      have ht0_ge : W64.to_uint d_u <= W64.to_uint t0.
      * rewrite /d_u hms (W64.to_uint_and_mod wi t0 _) 1:/#.
        have ? := divz_eq (W64.to_uint t0) (exp 2 wi); have ? := to_uint_bound t0.
        have hq0 : 0 <= W64.to_uint t0 %/ exp 2 wi by apply divz_ge0; smt().
        have hqm0 : 0 <= (W64.to_uint t0 %/ exp 2 wi) * exp 2 wi by apply mulr_ge0; smt().
        smt(modz_cmp).
      have hule_du : d_u \ule t0 by rewrite W64.uleE.
      have ht0_sub : W64.to_uint (t0 - d_u) = W64.to_uint t0 - W64.to_uint d_u
        by rewrite W64.to_uintB; [exact hule_du | done].
      have hd16_v : W16.to_sint (truncateu16 d_u) = W64.to_uint d_u.
      * have -> : d_u = W64.of_int (W64.to_uint d_u) by rewrite W64.to_uintK.
        by apply truncateu16_of_small; smt().
      have hTmid_val : val5u (t0 - d_u) t1 t2 t3 t4 = T - W64.to_uint d_u
        by rewrite /val5u /val4 ht0_sub /T /val5u /val4; ring.
      have hTmid_even : val5u (t0 - d_u) t1 t2 t3 t4 %% 2 = 0
        by rewrite hTmid_val; move: hT_odd hdu_odd; smt().
      have hshr := shr1_val5u (t0 - d_u) t1 t2 t3 t4; rewrite hTmid_even /= in hshr.
      have hle_T_mul : val5u (t0 - d_u) t1 t2 t3 t4 * exp 2 ii <= T * exp 2 ii
        by apply ler_wpmul2r; smt().
      have hle_w4 : val5u (((t0 - d_u) `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                          ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                          ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                          ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1) *
                    exp 2 (ii + 1) <= W4.
      * have -> : val5u (((t0 - d_u) `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                          ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                          ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                          ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1) *
                    exp 2 (ii + 1) =
                  (2 * val5u (((t0 - d_u) `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                             ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                             ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                             ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1)) * exp 2 ii
          by rewrite hpow_step; ring.
        by rewrite hshr; smt().
      rewrite hd16_v; move: hle_w4 hshr hTmid_val; smt().
  - have hT_even : T %% 2 = 0 by move: heven; rewrite W64.to_uint_eq W64.to_uint0 ht0_lsb; smt(modz_cmp).
    have hshr := shr1_val5u t0 t1 t2 t3 t4; rewrite hT_even /= in hshr.
    have hle_w4 : val5u ((t0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                        ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                        ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                        ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1) *
                  exp 2 (ii + 1) <= W4.
    + have -> : val5u ((t0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                        ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                        ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                        ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1) *
                  exp 2 (ii + 1) =
                (2 * val5u ((t0 `>>` W8.of_int 1) `|` (t1 `<<` W8.of_int 63))
                           ((t1 `>>` W8.of_int 1) `|` (t2 `<<` W8.of_int 63))
                           ((t2 `>>` W8.of_int 1) `|` (t3 `<<` W8.of_int 63))
                           ((t3 `>>` W8.of_int 1) `|` (t4 `<<` W8.of_int 63)) (t4 `>>` W8.of_int 1)) * exp 2 ii
        by rewrite hpow_step; ring.
      by rewrite hshr; smt().
    move: hle_w4 hshr; smt().
qed.

local lemma p256_wi_pow2_bounds (wi : int) :
  2 <= wi <= 15 =>
  4 <= exp 2 wi /\ exp 2 wi <= 32768 /\ 2 <= exp 2 (wi - 1) /\ exp 2 (wi - 1) <= 16384.
proof.
  move=> hw_bd.
  have h2w_lo : 4 <= exp 2 wi.
  - have -> : 4 = exp 2 2 by rewrite p256_exp2_2.
    by apply ler_weexpn2l => //; smt().
  have h2w_hi : exp 2 wi <= 32768.
  - have -> : 32768 = exp 2 15 by rewrite pow2_15_val.
    by apply ler_weexpn2l => //; smt().
  have h2w_split : exp 2 wi = 2 * exp 2 (wi - 1) by rewrite (_ : wi = (wi - 1) + 1) 1:/# exprS 1:/#.
  smt().
qed.

lemma pub_p256_wnaf_encode_pub_hoare (out0 : W16.t Array257.t) (su0 : W64.t Array4.t) (w0 : W64.t) :
  2 <= W64.to_uint w0 <= 15 =>
  hoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    out = out0 /\ su = su0 /\ w = w0 ==>
    0 <= W64.to_uint res.`2 <= 256 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2 + 1) = val4_arr su0 /\
    (forall j, W64.to_uint res.`2 < j < 257 => res.`1.[j] = W16.zero) /\
    (forall j, 0 <= j < 257 =>
       let dj = W16.to_sint res.`1.[j] in
       dj = 0 \/ (dj %% 2 <> 0 /\ -exp 2 (W64.to_uint w0 - 1) < dj < exp 2 (W64.to_uint w0 - 1)))
  ].
proof.
  move=> hw_bd.
  proc.
  pose wi := W64.to_uint w0.
  seq 2 : (
    su = su0 /\ w = w0 /\ i = W64.zero /\ tmp = W64.zero
  ); first by wp; skip => &hr [-> [-> ->]].
  seq 1 : (
    su = su0 /\ w = w0 /\ tmp = W64.zero /\
    forall j, 0 <= j < 257 => out.[j] = W16.zero
  ).
  - while (
      su = su0 /\ w = w0 /\ tmp = W64.zero /\
      0 <= W64.to_uint i <= 257 /\
      forall j, 0 <= j < W64.to_uint i => out.[j] = W16.zero
    ).
    + wp; skip => &hr [[-> [-> [-> [hi_bd hz]]]] hult] /=.
      have hi_lt : W64.to_uint i{hr} < 257 by move: hult; rewrite W64.ultE W64.of_uintK W64_mod /W /=; smt().
      have hi_inc : W64.to_uint (i{hr} + W64.one) = W64.to_uint i{hr} + 1
        by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
      have ht16 : truncateu16 W64.zero = W16.zero
        by rewrite /truncateu16; apply W16.to_uint_eq; rewrite W64.to_uint0 !W16.of_uintK.
      rewrite hi_inc ht16; split; [smt() | move=> j hj; rewrite Array257.get_setE 1:/#; smt()].
    + skip => &hr [-> [-> [-> ->]]] /=.
      rewrite ?W64.to_uint0 /=; split; [smt() |].
      move=> i_end out_end hdone [hi_bd hz].
      have hi257 : W64.to_uint i_end = 257
        by move: hdone; rewrite W64.ultE W64.of_uintK W64_mod /W /=; smt().
      by move=> j hj; apply hz; rewrite hi257.
  seq 19 : (
    su = su0 /\
    modw = W64.of_int (exp 2 wi) /\
    mask = W64.of_int (exp 2 wi - 1) /\
    half = W64.of_int (exp 2 (wi - 1)) /\
    top = W64.zero /\
    i = W64.zero /\
    (nz <> W64.zero <=> val5u t0 t1 t2 t3 t4 <> 0) /\
    val5u t0 t1 t2 t3 t4 = val4_arr su0 /\
    forall j, 0 <= j < 257 => out.[j] = W16.zero
  ).
  - wp; skip => &hr [-> [-> [_ hz]]] /=.
    have [h2w_lo [h2w_hi [hhalf_lo hhalf_hi]]] := p256_wi_pow2_bounds (W64.to_uint w0) hw_bd.
    have h2w_bd : 4 <= exp 2 wi <= 32768 by smt().
    have hhalf_bd : 2 <= exp 2 (wi - 1) <= 16384 by smt().
    have hsh_eq : truncateu8 w0 `&` W8.of_int 63 = W8.of_int wi by apply trunc8_mask63_small; smt().
    have hmodw_val : W64.to_uint (W64.one `<<` (truncateu8 w0 `&` W8.of_int 63)) = exp 2 wi.
    + rewrite hsh_eq (W64.shl_shlw wi W64.one _) 1:/# W64.to_uint_shl 1:/# ?W64.to_uint1 ?mul1r W64_mod /W modz_small; smt().
    have hmodw : (W64.one `<<` (truncateu8 w0 `&` W8.of_int 63)) = W64.of_int (exp 2 wi)
      by apply W64.to_uint_eq; rewrite hmodw_val W64.of_uintK W64_mod /W modz_small 1:/#.
    have hule_1 : W64.one \ule W64.of_int (exp 2 wi)
      by rewrite W64.uleE ?W64.to_uint1 W64.of_uintK W64_mod /W modz_small 1:/#; smt().
    have hmask : W64.of_int (exp 2 wi) - W64.one = W64.of_int (exp 2 wi - 1)
      by apply W64.to_uint_eq; rewrite W64.to_uintB; [exact hule_1 | rewrite ?W64.to_uint1 !W64.of_uintK W64_mod /W !modz_small; smt()].
    have hhalf : (W64.of_int (exp 2 wi) `>>` W8.of_int 1) = W64.of_int (exp 2 (wi - 1)).
    + apply W64.to_uint_eq; rewrite (W64.shr_div_le _ 1 _) 1:// expr1 !W64.of_uintK W64_mod /W.
      have -> : exp 2 wi = 2 * exp 2 (wi - 1) by rewrite (_ : wi = (wi - 1) + 1) 1:/# exprS 1:/#.
      by rewrite (modz_small (2 * exp 2 (wi - 1))) 1:/# (modz_small (exp 2 (wi - 1))) 1:/#; smt().
    have hv5 : val5u su0.[0] su0.[1] su0.[2] su0.[3] W64.zero = val4_arr su0
      by rewrite /val5u W64.to_uint0 /val4_arr.
    have hnz_eq : ((((su0.[0] `|` su0.[1]) `|` su0.[2]) `|` su0.[3]) = W64.zero) <=> (val4_arr su0 = 0)
      by rewrite or4_zero -val4_eq0 /val4_arr.
    by rewrite hmodw hmask hhalf hnz_eq hv5 /=.
  while (
    modw = W64.of_int (exp 2 wi) /\
    mask = W64.of_int (exp 2 wi - 1) /\
    half = W64.of_int (exp 2 (wi - 1)) /\
    0 <= W64.to_uint i <= 257 /\
    0 <= W64.to_uint top <= 256 /\
    (W64.to_uint i = 0 => W64.to_uint top = 0) /\
    (0 < W64.to_uint i => W64.to_uint top < W64.to_uint i) /\
    (nz <> W64.zero <=> val5u t0 t1 t2 t3 t4 <> 0) /\
    val5u t0 t1 t2 t3 t4 * exp 2 (W64.to_uint i) <= W4 /\
    wnaf_slice out 0 (W64.to_uint i) + exp 2 (W64.to_uint i) * val5u t0 t1 t2 t3 t4 = val4_arr su0 /\
    (forall j, W64.to_uint i <= j < 257 => out.[j] = W16.zero) /\
    (forall j, W64.to_uint top < j < 257 => out.[j] = W16.zero) /\
    (forall j, 0 <= j < 257 =>
       let dj = W16.to_sint out.[j] in
       dj = 0 \/ (dj %% 2 <> 0 /\ -exp 2 (wi - 1) < dj < exp 2 (wi - 1)))
  ).
  - wp; skip => &hr [[hmw [hms [hhf [hi_bd [htop_bd [htop0 [htop_lt [hnz_iff [hpow_le [hsum [hzero_hi [hzero_top hdig]]]]]]]]]]]] hnz] /=.
    pose T := val5u t0{hr} t1{hr} t2{hr} t3{hr} t4{hr}.
    pose ii := W64.to_uint i{hr}.
    have [hi0 hi257] := hi_bd.
    have hTnz : T <> 0 by rewrite -hnz_iff.
    have hi_le256 : ii <= 256.
    + have hTge1 : 1 <= T by have := val5u_bounds t0{hr} t1{hr} t2{hr} t3{hr} t4{hr}; smt().
      have h2i_pos : 0 < exp 2 ii by exact (pow2_ge0 ii hi0).
      have h1 : exp 2 ii <= exp 2 256.
      -- rewrite p256_exp2_256.
         have h1m : 1 * exp 2 ii <= T * exp 2 ii by apply ler_wpmul2r; smt().
         smt().
      by apply (pow2_le_exp2 ii 256 hi0 _ h1).
    have hii_bd : 0 <= ii <= 256 by smt().
    have hmath := p256_wnaf_step_math t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} modw{hr} mask{hr} half{hr}
                    wi ii hw_bd hii_bd hmw hms hhf hTnz hpow_le.
    have hi_inc : W64.to_uint (i{hr} + W64.one) = ii + 1
      by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
    have hpow_step : exp 2 (ii + 1) = 2 * exp 2 ii by rewrite exprS 1:hi0; ring.
    rewrite -/T in hmath.
    have hsumT : wnaf_slice out{hr} 0 ii + exp 2 ii * T = val4_arr su0 by exact hsum.
    case (t0{hr} `&` W64.one <> W64.zero) => [hodd /= | heven /=].
    + move: hmath; rewrite /= hodd /=.
      case (half{hr} \ule (t0{hr} `&` mask{hr})) => [hge /= | hlt /=].
      * case (W64.addc t0{hr} (modw{hr} - (t0{hr} `&` mask{hr})) false) => c0 r0 /=.
        case (W64.addc t1{hr} W64.zero c0) => c1 r1 /=.
        case (W64.addc t2{hr} W64.zero c1) => c2 r2 /=.
        case (W64.addc t3{hr} W64.zero c2) => c3 r3 /=.
        case (W64.addc t4{hr} W64.zero c3) => _0 r4 /= [hle_n [hrec [hd_odd hd_bd]]].
        pose d16 := truncateu16 ((t0{hr} `&` mask{hr}) - modw{hr}).
        pose nout := out{hr}.[ii <- d16].
        have hslice_n : wnaf_slice nout 0 (ii + 1) = wnaf_slice out{hr} 0 ii + W16.to_sint d16 * exp 2 ii.
        -- have hweq : wnaf_slice nout 0 ii = wnaf_slice out{hr} 0 ii
             by apply wnaf_slice_eq => j hj; rewrite /nout Array257.get_setE 1:/#; smt().
           by rewrite {1}/nout wnaf_slice_rcons 1:hi0 Array257.get_setE 1:/# /= -/nout hweq.
        rewrite hmw hms hhf hi_inc /=.
        split; [smt() | split; [smt() | split; [smt() | split; [smt() |]]]].
        split; [by rewrite or5_zero_iff |].
        split; [exact hle_n |].
        split; [by rewrite hslice_n hpow_step -hsumT -hrec /d16; ring |].
        split; [by move=> j hj; rewrite /nout Array257.get_setE 1:/#; smt() |].
        split; [by move=> j hj; rewrite /nout Array257.get_setE 1:/#; smt() |].
        move=> j hj; rewrite /nout Array257.get_setE 1:/#.
        case (j = ii) => [_ /= | hne /=]; [right; rewrite /d16; smt() | exact (hdig j hj)].
      * move=> [hle_n [hrec [hd_odd hd_bd]]].
        pose d16 := truncateu16 (t0{hr} `&` mask{hr}).
        pose nout := out{hr}.[ii <- d16].
        have hslice_n : wnaf_slice nout 0 (ii + 1) = wnaf_slice out{hr} 0 ii + W16.to_sint d16 * exp 2 ii.
        -- have hweq : wnaf_slice nout 0 ii = wnaf_slice out{hr} 0 ii
             by apply wnaf_slice_eq => j hj; rewrite /nout Array257.get_setE 1:/#; smt().
           by rewrite {1}/nout wnaf_slice_rcons 1:hi0 Array257.get_setE 1:/# /= -/nout hweq.
        split; [exact hmw | split; [exact hms | split; [exact hhf |]]].
        rewrite hi_inc /=.
        split; [smt() | split; [smt() | split; [smt() | split; [smt() |]]]].
        split; [by rewrite or5_zero_iff |].
        split; [exact hle_n |].
        split; [by rewrite hslice_n hpow_step -hsumT -hrec /d16; ring |].
        split; [by move=> j hj; rewrite /nout Array257.get_setE 1:/#; smt() |].
        split; [by move=> j hj; rewrite /nout Array257.get_setE 1:/#; smt() |].
        move=> j hj; rewrite /nout Array257.get_setE 1:/#.
        case (j = ii) => [_ /= | hne /=]; [right; rewrite /d16; smt() | exact (hdig j hj)].
    + move: hmath; rewrite /= heven /= => -[hle_n hrec].
      have hslice_n : wnaf_slice out{hr} 0 (ii + 1) = wnaf_slice out{hr} 0 ii.
      * rewrite wnaf_slice_rcons 1:hi0 (hzero_hi ii _); [smt() | by rewrite w16_to_sint0 /=].
      rewrite hmw hms hhf hi_inc /=.
      split; [smt() | split; [smt() | split; [smt() | split; [smt() |]]]].
      split; [by rewrite or5_zero_iff |].
      split; [exact hle_n |].
      split; [by rewrite -/ii hslice_n hpow_step -hsumT -hrec; ring |].
      split; [by move=> j hj; apply hzero_hi; smt() |].
      split; [by move=> j hj; apply hzero_top; smt() | exact hdig].
  - skip => &hr [_ [hmw [hms [hhf [-> [-> [hnz_iff [hv5 hz_init]]]]]]]] /=.
    have hi0 : W64.to_uint W64.zero = 0 by exact W64.to_uint0.
    split.
    + rewrite ?hi0 ?expr0 ?mulr1 wnaf_slice0 1:// hv5 /=.
      have ? := val4_arr_bounds su0.
      have hz0 : forall j, 0 <= j < 257 => W16.to_sint out{hr}.[j] = 0
        by move=> j hj; rewrite (hz_init j hj) w16_to_sint0.
      smt().
    + move=> i_end nz_end out_end t0_e t1_e t2_e t3_e t4_e top_e hdone
        [hmw' [hms' [hhf' [hi_bd [htop_bd [htop0 [htop_lt [hnz_iff' [hpow' [hsum' [hz_hi [hz_top hdig']]]]]]]]]]]].
      have hTe0 : val5u t0_e t1_e t2_e t3_e t4_e = 0 by move: hdone; rewrite -hnz_iff'; smt().
      have hsum_i : wnaf_slice out_end 0 (W64.to_uint i_end) = val4_arr su0 by move: hsum'; rewrite hTe0 /=; smt().
      have hpad : wnaf_slice out_end 0 (W64.to_uint i_end) = wnaf_slice out_end 0 (W64.to_uint top_e + 1).
      * case (W64.to_uint i_end = 0) => [hi_z | hi_pos].
        -- have ht_z : W64.to_uint top_e = 0 by exact (htop0 hi_z).
           have hz0 : out_end.[0] = W16.zero by apply hz_hi; smt().
           rewrite hi_z ht_z wnaf_slice0 // wnaf_slice_rcons // wnaf_slice0 // hz0 w16_to_sint0 //=.
        -- apply (wnaf_slice_pad0 out_end 0 (W64.to_uint top_e + 1) (W64.to_uint i_end));
             [smt() | move=> j hj; apply hz_top; smt()].
      rewrite /= htop_bd -hpad hsum_i /=; split; [exact hz_top | exact hdig'].
qed.

local lemma pub_p256_wnaf_encode_pub_ll_pre (w0 : W64.t) :
  2 <= W64.to_uint w0 <= 15 =>
  phoare [ P256_point_pub.M.p256_wnaf_encode_pub : w = w0 ==> true ] = 1%r.
proof.
  move=> hw_bd.
  proc.
  pose wi := W64.to_uint w0.
  seq 2 : true 1%r 1%r 0%r _ (w = w0) => //; [by wp; skip | by wp; skip |].
  seq 1 : true 1%r 1%r 0%r _ (w = w0) => //.
  - by while (w = w0); [wp; skip | skip].
  - while true (257 - W64.to_uint i).
    + move=> z; wp; skip => &hr [hult hz] /=.
      have ? := to_uint_bound i{hr}.
      have hi_lt : W64.to_uint i{hr} < 257 by move: hult; rewrite W64.ultE W64.of_uintK W64_mod /W /=; smt().
      have hi_inc : W64.to_uint (i{hr} + W64.one) = W64.to_uint i{hr} + 1
        by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
      rewrite hi_inc; smt().
    + by skip => />; smt(W64.ultE W64.of_uintK W64_mod to_uint_bound).
  seq 19 : true 1%r 1%r 0%r _ (
    modw = W64.of_int (exp 2 wi) /\
    mask = W64.of_int (exp 2 wi - 1) /\
    half = W64.of_int (exp 2 (wi - 1)) /\
    i = W64.zero /\
    (nz <> W64.zero <=> val5u t0 t1 t2 t3 t4 <> 0) /\
    val5u t0 t1 t2 t3 t4 = val4_arr su
  ) => //.
  - wp; skip => &hr -> /=.
    have [h2w_lo [h2w_hi [hhalf_lo hhalf_hi]]] := p256_wi_pow2_bounds (W64.to_uint w0) hw_bd.
    have h2w_bd : 4 <= exp 2 wi <= 32768 by smt().
    have hhalf_bd : 2 <= exp 2 (wi - 1) <= 16384 by smt().
    have hsh_eq : truncateu8 w0 `&` W8.of_int 63 = W8.of_int wi by apply trunc8_mask63_small; smt().
    have hmodw_val : W64.to_uint (W64.one `<<` (truncateu8 w0 `&` W8.of_int 63)) = exp 2 wi.
    + rewrite hsh_eq (W64.shl_shlw wi W64.one _) 1:/# W64.to_uint_shl 1:/# ?W64.to_uint1 ?mul1r W64_mod /W modz_small; smt().
    have hmodw : (W64.one `<<` (truncateu8 w0 `&` W8.of_int 63)) = W64.of_int (exp 2 wi)
      by apply W64.to_uint_eq; rewrite hmodw_val W64.of_uintK W64_mod /W modz_small 1:/#.
    have hule_1 : W64.one \ule W64.of_int (exp 2 wi)
      by rewrite W64.uleE ?W64.to_uint1 W64.of_uintK W64_mod /W modz_small 1:/#; smt().
    have hmask : W64.of_int (exp 2 wi) - W64.one = W64.of_int (exp 2 wi - 1)
      by apply W64.to_uint_eq; rewrite W64.to_uintB; [exact hule_1 | rewrite ?W64.to_uint1 !W64.of_uintK W64_mod /W !modz_small; smt()].
    have hhalf : (W64.of_int (exp 2 wi) `>>` W8.of_int 1) = W64.of_int (exp 2 (wi - 1)).
    + apply W64.to_uint_eq; rewrite (W64.shr_div_le _ 1 _) 1:// expr1 !W64.of_uintK W64_mod /W.
      have -> : exp 2 wi = 2 * exp 2 (wi - 1) by rewrite (_ : wi = (wi - 1) + 1) 1:/# exprS 1:/#.
      by rewrite (modz_small (2 * exp 2 (wi - 1))) 1:/# (modz_small (exp 2 (wi - 1))) 1:/#; smt().
    have hv5 : val5u su{hr}.[0] su{hr}.[1] su{hr}.[2] su{hr}.[3] W64.zero = val4_arr su{hr}
      by rewrite /val5u W64.to_uint0 /val4_arr.
    have hnz_eq : ((((su{hr}.[0] `|` su{hr}.[1]) `|` su{hr}.[2]) `|` su{hr}.[3]) = W64.zero) <=> (val4_arr su{hr} = 0)
      by rewrite or4_zero -val4_eq0 /val4_arr.
    by rewrite hmodw hmask hhalf hnz_eq hv5 /=.
  - by wp; skip.
  while (
    modw = W64.of_int (exp 2 wi) /\
    mask = W64.of_int (exp 2 wi - 1) /\
    half = W64.of_int (exp 2 (wi - 1)) /\
    0 <= W64.to_uint i <= 257 /\
    (nz <> W64.zero <=> val5u t0 t1 t2 t3 t4 <> 0) /\
    val5u t0 t1 t2 t3 t4 * exp 2 (W64.to_uint i) <= W4
  ) (257 - W64.to_uint i).
  - move=> z; wp; skip => &hr [[[hmw [hms [hhf [hi_bd [hnz_iff hpow_le]]]]] hnz] hz] /=.
    pose T := val5u t0{hr} t1{hr} t2{hr} t3{hr} t4{hr}.
    pose ii := W64.to_uint i{hr}.
    have [hi0 hi257] := hi_bd.
    have hTnz : T <> 0 by rewrite -hnz_iff.
    have hi_le256 : ii <= 256.
    + have hTge1 : 1 <= T by have := val5u_bounds t0{hr} t1{hr} t2{hr} t3{hr} t4{hr}; smt().
      have h2i_pos : 0 < exp 2 ii by exact (pow2_ge0 ii hi0).
      have h1 : exp 2 ii <= exp 2 256.
      -- rewrite p256_exp2_256.
         have h1m : 1 * exp 2 ii <= T * exp 2 ii by apply ler_wpmul2r; smt().
         smt().
      by apply (pow2_le_exp2 ii 256 hi0 _ h1).
    have hii_bd : 0 <= ii <= 256 by smt().
    have hmath := p256_wnaf_step_math t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} modw{hr} mask{hr} half{hr}
                    wi ii hw_bd hii_bd hmw hms hhf hTnz hpow_le.
    have hi_inc : W64.to_uint (i{hr} + W64.one) = ii + 1
      by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
    rewrite -/T in hmath.
    case (t0{hr} `&` W64.one <> W64.zero) => [hodd /= | heven /=].
    + move: hmath; rewrite /= hodd /=.
      case (half{hr} \ule (t0{hr} `&` mask{hr})) => [hge /= | hlt /=].
      * case (W64.addc t0{hr} (modw{hr} - (t0{hr} `&` mask{hr})) false) => c0 r0 /=.
        case (W64.addc t1{hr} W64.zero c0) => c1 r1 /=.
        case (W64.addc t2{hr} W64.zero c1) => c2 r2 /=.
        case (W64.addc t3{hr} W64.zero c2) => c3 r3 /=.
        case (W64.addc t4{hr} W64.zero c3) => _0 r4 /= [hle_n _].
        rewrite hmw hms hhf hi_inc /=; split; [split; [smt() | split; [by rewrite or5_zero_iff | exact hle_n]] | smt()].
      * move=> [hle_n _].
        rewrite hi_inc /=; split; [split; [exact hmw | split; [exact hms | split; [exact hhf | split; [smt() | split; [by rewrite or5_zero_iff | exact hle_n]]]]] | smt()].
    + move: hmath; rewrite /= heven /= => -[hle_n _].
      rewrite hmw hms hhf hi_inc /=; split; [split; [smt() | split; [by rewrite or5_zero_iff | exact hle_n]] | smt()].
  - skip => &hr [hmw [hms [hhf [hi0 [hnz_iff hv5]]]]] /=.
    split.
    + rewrite hmw hms hhf hi0 ?W64.to_uint0 ?expr0 ?mulr1 hv5 /=.
      have ? := val4_arr_bounds su{hr}; smt().
    + move=> i_e nz_e t0_e t1_e t2_e t3_e t4_e [_ [_ [_ [hi_bd [hnz_e hpow_e]]]]] hv_le.
      have hi257 : W64.to_uint i_e = 257 by smt().
      move: hpow_e; rewrite hi257 (_ : 257 = 256 + 1) 1:// exprS 1:// p256_exp2_256 => hpow_e.
      have hW4_pos : 0 < W4 by rewrite /W4 /W.
      have hTz : val5u t0_e t1_e t2_e t3_e t4_e = 0 by have := val5u_bounds t0_e t1_e t2_e t3_e t4_e; smt().
      by move: hnz_e; rewrite hTz /=; smt().
qed.

lemma pub_p256_wnaf_encode_pub_spec (out0 : W16.t Array257.t) (su0 : W64.t Array4.t) (w0 : W64.t) :
  2 <= W64.to_uint w0 <= 15 =>
  phoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    out = out0 /\ su = su0 /\ w = w0 ==>
    0 <= W64.to_uint res.`2 <= 256 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2 + 1) = val4_arr su0 /\
    (forall j, W64.to_uint res.`2 < j < 257 => res.`1.[j] = W16.zero) /\
    (forall j, 0 <= j < 257 =>
       let dj = W16.to_sint res.`1.[j] in
       dj = 0 \/ (dj %% 2 <> 0 /\ -exp 2 (W64.to_uint w0 - 1) < dj < exp 2 (W64.to_uint w0 - 1)))
  ] = 1%r.
proof.
  move=> hw.
  conseq (pub_p256_wnaf_encode_pub_ll_pre w0 hw) (pub_p256_wnaf_encode_pub_hoare out0 su0 w0 hw) => // &hr [#] -> -> -> //.
qed.

lemma pub_p256_wnaf_encode_pub_term (w0 : W64.t) :
  2 <= W64.to_uint w0 <= 15 =>
  phoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    w = w0 ==> 0 <= W64.to_uint res.`2 <= 256
  ] = 1%r.
proof.
  move=> hw; proc*; exlim out, su => out0 su0.
  by call (pub_p256_wnaf_encode_pub_spec out0 su0 w0 hw); skip => />.
qed.

end section P256PubWnaf.
