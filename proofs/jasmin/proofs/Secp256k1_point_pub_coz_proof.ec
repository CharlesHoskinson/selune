(* secp256k1_point_pub Co-Z & precompute table proofs *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array28 Array32 Array68.
require import Common Primes EllipticCurve Secp256k1_curve Secp256k1_glv Secp256k1_point_pub.
require import Secp256k1_point_pub_field_proof Secp256k1_point_pub_jac_proof.

import Ring.IntID IntOrder Bigint K1 K1.Fp K1.Fp.ZModpField.

section K1PubM2c1.

import K1 K1.Fp K1.Fp.ZModpField.

op arr28_s (a : W64.t Array28.t) (k : int) : W64.t Array4.t =
  Array4.init (fun j => a.[4 * k + j]).

op arr28_fp (a : W64.t Array28.t) (k : int) : K1.Fp.zmod =
  arr4_fp (arr28_s a k).

lemma arr28_ext_slot (r : W64.t Array28.t) (k : int) (x : W64.t Array4.t) :
  0 <= k < 7 =>
  r.[4 * k] = x.[0] =>
  r.[4 * k + 1] = x.[1] =>
  r.[4 * k + 2] = x.[2] =>
  r.[4 * k + 3] = x.[3] =>
  arr28_s r k = x.
proof.
  move=> hk h0 h1 h2 h3; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //=; smt().
qed.

lemma arr28_s_eq_of_mem (r1 r2 : W64.t Array28.t) (k : int) :
  0 <= k < 7 =>
  (forall i, 4 * k <= i < 4 * k + 4 => r1.[i] = r2.[i]) =>
  arr28_s r1 k = arr28_s r2 k.
proof.
  move=> hk heq; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //=; apply heq; smt().
qed.

lemma arr28_fp_set_slot_idx (r : W64.t Array28.t) (k i0 i1 i2 i3 : int) (x : W64.t Array4.t) :
  0 <= k < 7 => i0 = 4 * k => i1 = 4 * k + 1 => i2 = 4 * k + 2 => i3 = 4 * k + 3 =>
  arr28_fp r.[i0 <- x.[0]].[i1 <- x.[1]].[i2 <- x.[2]].[i3 <- x.[3]] k = arr4_fp x.
proof.
  move=> hk -> -> -> ->; rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
qed.

lemma arr28_fp_other_slot_idx (r : W64.t Array28.t) (k k' i0 i1 i2 i3 : int) (x : W64.t Array4.t) :
  0 <= k < 7 => 0 <= k' < 7 => k' <> k =>
  i0 = 4 * k => i1 = 4 * k + 1 => i2 = 4 * k + 2 => i3 = 4 * k + 3 =>
  arr28_fp r.[i0 <- x.[0]].[i1 <- x.[1]].[i2 <- x.[2]].[i3 <- x.[3]] k' = arr28_fp r k'.
proof.
  move=> hk hk' hne -> -> -> ->; rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt().
qed.

lemma arr28_s_other_slot_idx (r : W64.t Array28.t) (k k' i0 i1 i2 i3 : int) (x : W64.t Array4.t) :
  0 <= k < 7 => 0 <= k' < 7 => k' <> k =>
  i0 = 4 * k => i1 = 4 * k + 1 => i2 = 4 * k + 2 => i3 = 4 * k + 3 =>
  arr28_s r.[i0 <- x.[0]].[i1 <- x.[1]].[i2 <- x.[2]].[i3 <- x.[3]] k' = arr28_s r k'.
proof.
  move=> hk hk' hne -> -> -> ->; apply arr28_s_eq_of_mem => // i hi; rewrite !Array28.get_setE //=; smt().
qed.

lemma arr28_fp_set2_14 (r : W64.t Array28.t) (a b : W64.t Array4.t)
  (i0 i1 i2 i3 j0 j1 j2 j3 : int) :
  i0 = 4 => i1 = 5 => i2 = 6 => i3 = 7 =>
  j0 = 16 => j1 = 17 => j2 = 18 => j3 = 19 =>
  let r' = r.[i0 <- a.[0]].[j0 <- b.[0]].[i1 <- a.[1]].[j1 <- b.[1]].[i2 <- a.[2]].[j2 <- b.[2]].[i3 <- a.[3]].[j3 <- b.[3]] in
  arr28_fp r' 1 = arr4_fp a /\
  arr28_fp r' 4 = arr4_fp b /\
  arr28_fp r' 0 = arr28_fp r 0 /\
  arr28_fp r' 5 = arr28_fp r 5 /\
  arr28_fp r' 6 = arr28_fp r 6.
proof.
  move=> -> -> -> -> -> -> -> -> /=.
  split; first by rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
  split; first by rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
  split; first by rewrite /arr28_fp; congr; apply arr28_s_eq_of_mem => // i hi; rewrite !Array28.get_setE //=; smt().
  split; first by rewrite /arr28_fp; congr; apply arr28_s_eq_of_mem => // i hi; rewrite !Array28.get_setE //=; smt().
  by rewrite /arr28_fp; congr; apply arr28_s_eq_of_mem => // i hi; rewrite !Array28.get_setE //=; smt().
qed.

lemma pub_coz_fwd_step_ll : islossless Secp256k1_point_pub.M.pub_coz_fwd_step.
proof.
  proc.
  seq 28 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_is_zero_ll; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    wp; call fp_sub_lazy_ll.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    by wp; skip => /#.
  - if; first by wp; skip.
    seq 33 : true 1%r 1%r 0%r _ (true) => //.
    + while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_mul_pub_fn_ll; wp.
      while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_mul_pub_fn_ll; wp.
      while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_mul_pub_fn_ll; wp.
      while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_sqr_n_pub_ll; wp.
      while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_sub_lazy_ll.
      while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      by wp; skip => /#.
    + seq 30 : true 1%r 1%r 0%r _ (true) => //.
      * wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_pub_fn_ll; wp.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll; call fp_dbl_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sqr_n_pub_ll; wp.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
      * wp; if; last by skip.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_pub_fn_ll; wp.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_add_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
qed.

lemma pub_coz_fwd_step_hoare (coz0 : W64.t Array28.t) (upd0 : W64.t) (z : K1.Fp.zmod) :
  let px = arr28_fp coz0 0 in
  let py = arr28_fp coz0 1 in
  let dx = arr28_fp coz0 2 in
  let dy = arr28_fp coz0 3 in
  z <> K1.Fp.zero =>
  K1.on_curve (k1_jac_to_pt px py z) =>
  K1.on_curve (k1_jac_to_pt dx dy z) =>
  hoare [ Secp256k1_point_pub.M.pub_coz_fwd_step :
    coz = coz0 /\ update_d = upd0 ==>
    (dx = px => res.`2 = W64.zero) /\
    (dx <> px =>
       res.`2 = W64.one /\
       arr28_fp res.`1 4 = dx - px /\
       dx - px <> K1.Fp.zero /\
       z * (dx - px) <> K1.Fp.zero /\
       k1_jac_to_pt (arr28_fp res.`1 5) (arr28_fp res.`1 6) (z * (dx - px)) = k1_jac_to_pt px py z /\
       k1_jac_to_pt (arr28_fp res.`1 0) (arr28_fp res.`1 1) (z * (dx - px)) =
         K1.ec_add (k1_jac_to_pt px py z) (k1_jac_to_pt dx dy z) /\
       (upd0 <> W64.zero =>
          k1_jac_to_pt (arr28_fp res.`1 2) (arr28_fp res.`1 3) (z * (dx - px)) = k1_jac_to_pt dx dy z))
  ].
proof.
  move=> /= hznz honP honD.
  proc.
  pose px := arr28_fp coz0 0; pose py := arr28_fp coz0 1.
  pose dx := arr28_fp coz0 2; pose dy := arr28_fp coz0 3.
  seq 22 : (coz = coz0 /\ s_upd = upd0 /\
            spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
            sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3).
  - rcondt 22; [by wp; skip |]; rcondt 27; [by wp; skip |];
    rcondt 32; [by wp; skip |]; rcondt 37; [by wp; skip |];
    rcondf 42; [by wp; skip |]; wp; skip => &hr /= [-> ->].
    split => //; split => //.
    split; [by apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array4.get_setE //=; smt() |].
    split; [by apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array4.get_setE //=; smt() |].
    split; by apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array4.get_setE //=; smt().
  seq 3 : (coz = coz0 /\ s_upd = upd0 /\
           spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
           sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
           arr4_fp a0 = dx - px).
  - ecall (fp_sub_lazy_fp_hoare a0 b0).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hspx hspy hsdx hsdy.
    rewrite !arr4_set4 hcoz hupd hspx hspy hsdx hsdy /=.
    move=> res0 ->.
    by rewrite /px /dx /arr28_fp.
  seq 3 : (coz = coz0 /\ s_upd = upd0 /\
           spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
           sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
           arr4_fp sh = dx - px /\
           (hz = W64.zero <=> dx - px = K1.Fp.zero)).
  - ecall (fp_is_zero_fp_hoare a0).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hspx hspy hsdx hsdy ha.
    by rewrite arr4_set4 hcoz hupd hspx hspy hsdx hsdy ha /=.
  if.
  - wp; skip => &hr [#] _ _ _ _ _ _ _ hhz hz0.
    have heq : dx = px by move: hhz; rewrite hz0 subr_eq0 /=.
    by smt().
  - pose h := dx - px; pose rr := dy - py; pose hh := h * h; pose hhh := h * hh.
    pose u1 := px * hh; pose s1 := py * hhh; pose px' := rr * rr - hhh - f2 * u1.
    pose py' := (u1 - px') * rr - s1.
    seq 3 : (coz = coz0 /\ s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp a1 = rr).
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hspx hspy hsdx hsdy hsh hhz hnz.
      have hne : dx <> px by move: hhz; rewrite hnz subr_eq0.
      rewrite !arr4_set4 hcoz hupd hne hspx hspy hsdx hsdy hsh.
      move=> res0 ->.
      by rewrite /rr /dy /py /arr28_fp.
    seq 2 : (coz = coz0 /\ s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr).
    + rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hne hspx hspy hsdx hsdy hsh ha.
      by rewrite arr4_set4 hcoz hupd hne hspx hspy hsdx hsdy hsh ha.
    seq 6 : (coz = coz0 /\ s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shh = hh).
    + wp; ecall (fp_sqr_n_pub_1_fp_hoare pa); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr.
      rewrite arr4_set4 hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr.
      by move=> res0 ->.
    seq 6 : (coz = coz0 /\ s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shh = hh /\ arr4_fp shhh = hhh).
    + wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshh.
      rewrite arr4_set4 hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshh.
      by move=> res0 -> /=; rewrite /hhh /hh; ring.
    seq 6 : (coz = coz0 /\ s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1).
    + wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshh hshhh.
      rewrite arr4_set4 hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshh hshhh.
      by move=> res0 ->; rewrite /u1 /px /arr28_fp.
    seq 2 : (s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr28_fp coz 5 = u1 /\
             arr28_s coz 0 = arr28_s coz0 0 /\ arr28_s coz 1 = arr28_s coz0 1).
    + rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshhh hsu1.
      rewrite hcoz hupd hne hspx hspy hsdx hsdy hsh hsrr hshhh hsu1.
      rewrite (arr28_fp_set_slot_idx coz0 5) //=.
      rewrite (arr28_s_other_slot_idx coz0 5 0) //=.
      by rewrite (arr28_s_other_slot_idx coz0 5 1) //=.
    seq 6 : (s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ spy = arr28_s coz0 1 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr28_fp coz 5 = u1 /\ arr4_fp ss1 = s1).
    + wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hspx hspy hsdx hsdy hsh hsrr hshhh hsu1 hc5 _ _.
      rewrite arr4_set4 hupd hne hspx hspy hsdx hsdy hsh hsrr hshhh hsu1 hc5.
      by move=> res0 ->; rewrite /s1 /py /arr28_fp.
    seq 2 : (s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\
             sdx = arr28_s coz0 2 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1).
    + rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hspx _ hsdx hsdy hsh hsrr hshhh hsu1 hc5 hss1.
      rewrite hupd hne hspx hsdx hsdy hsh hsrr hshhh hsu1 hss1.
      by rewrite (arr28_fp_set_slot_idx coz{hr} 6) //=.
    seq 6 : (s_upd = upd0 /\ dx <> px /\
             spx = arr28_s coz0 0 /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
             arr4_fp stmp = rr * rr).
    + wp; ecall (fp_sqr_n_pub_1_fp_hoare pa); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hspx _ hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6.
      rewrite arr4_set4 hupd hne hspx hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6.
      by move=> res0 ->.
    seq 3 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
             arr4_fp a1 = rr * rr - hhh).
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne _ hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 hstmp.
      rewrite !arr4_set4 hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 hstmp.
      by move=> res0 ->.
    seq 4 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
             arr4_fp a1 = px').
    + ecall (fp_sub_lazy_fp_hoare a1 b1); ecall (fp_dbl_lazy_fp_hoare b1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 ha1.
      rewrite arr4_set4 hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6.
      by move=> res1 -> res2 ->; rewrite ha1 /px'.
    seq 2 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
             arr4_fp spx = px' /\ arr28_fp coz 0 = px').
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 ha1.
      rewrite !arr4_set4 hupd hne hsdy hsh hsrr hshhh hsu1 hss1 ha1.
      by rewrite (arr28_fp_set_slot_idx coz{hr} 0) //=.
    seq 3 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp srr = rr /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\ arr28_fp coz 0 = px' /\
             arr4_fp a1 = u1 - px').
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 hspx hc0.
      rewrite !arr4_set4 hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 hc0 hspx.
      by move=> res0 ->.
    seq 6 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\ arr28_fp coz 0 = px' /\
             arr4_fp stmp = (u1 - px') * rr).
    + wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hsrr hshhh hsu1 hss1 hc5 hc6 hc0 ha1.
      rewrite arr4_set4 hupd hne hsdy hsh hshhh hsu1 hss1 hc5 hc6 hc0 ha1.
      by move=> res0 ->; rewrite hsrr.
    seq 3 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\ arr28_fp coz 0 = px' /\
             arr4_fp a1 = py').
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hshhh hsu1 hss1 hc5 hc6 hc0 hstmp.
      rewrite !arr4_set4 hupd hne hsdy hsh hshhh hsu1 hss1 hc5 hc6 hc0 hstmp /py'.
      by move=> res0 ->.
    seq 2 : (s_upd = upd0 /\ dx <> px /\
             sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp shhh = hhh /\
             arr4_fp su1 = u1 /\ arr4_fp ss1 = s1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\ arr28_fp coz 0 = px' /\
             arr28_fp coz 1 = py' /\ arr28_fp coz 4 = h).
    + rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hshhh hsu1 hss1 hc5 hc6 hc0 ha1.
      have [h1 [h4 [h0 [h5 h6]]]] := arr28_fp_set2_14 coz{hr} a1{hr} sh{hr} 4 5 6 7 16 17 18 19 _ _ _ _ _ _ _ _ => //.
    seq 1 : (upd = upd0 /\ dx <> px /\ sdy = arr28_s coz0 3 /\
             arr4_fp sh = h /\ arr4_fp shhh = hhh /\ arr4_fp su1 = u1 /\
             arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
             arr28_fp coz 0 = px' /\ arr28_fp coz 1 = py' /\ arr28_fp coz 4 = h).
    + by wp; skip => &hr [#] -> hne hsdy hsh hshhh hsu1 _ hc5 hc6 hc0 hc1 hc4; rewrite hne hsdy hsh hshhh hsu1 hc5 hc6 hc0 hc1 hc4.
    if.
    + seq 3 : (dx <> px /\ sdy = arr28_s coz0 3 /\
               arr4_fp sh = h /\ arr4_fp shhh = hhh /\
               arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
               arr28_fp coz 0 = px' /\ arr28_fp coz 1 = py' /\ arr28_fp coz 4 = h /\
               arr4_fp a2 = u1 + hhh /\ upd0 <> W64.zero).
      * ecall (fp_add_lazy_fp_hoare a2 b2).
        rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
          rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
          rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hupd hne hsdy hsh hshhh hsu1 hc5 hc6 hc0 hc1 hc4 hnz.
        have hupdnz : upd0 <> W64.zero by move: hnz; rewrite -hupd.
        rewrite !arr4_set4 hne hsdy hsh hshhh hsu1 hc5 hc6 hc0 hc1 hc4 hupdnz.
        by move=> res0 ->.
      seq 2 : (dx <> px /\ sdy = arr28_s coz0 3 /\
               arr4_fp shhh = hhh /\
               arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
               arr28_fp coz 0 = px' /\ arr28_fp coz 1 = py' /\ arr28_fp coz 4 = h /\
               arr28_fp coz 2 = u1 + hhh /\ upd0 <> W64.zero).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hne hsdy _ hshhh hc5 hc6 hc0 hc1 hc4 ha2 hupd.
        rewrite hne hsdy hshhh.
        rewrite (arr28_fp_set_slot_idx coz{hr} 2) //;
          rewrite ?(arr28_fp_other_slot_idx coz{hr} 2 5) //
                  ?(arr28_fp_other_slot_idx coz{hr} 2 6) //
                  ?(arr28_fp_other_slot_idx coz{hr} 2 0) //
                  ?(arr28_fp_other_slot_idx coz{hr} 2 1) //
                  ?(arr28_fp_other_slot_idx coz{hr} 2 4) //;
          by rewrite ?ha2 ?hupd ?hc5 ?hc6 ?hc0 ?hc1 ?hc4 //=.
      seq 6 : (dx <> px /\
               arr28_fp coz 5 = u1 /\ arr28_fp coz 6 = s1 /\
               arr28_fp coz 0 = px' /\ arr28_fp coz 1 = py' /\ arr28_fp coz 4 = h /\
               arr28_fp coz 2 = u1 + hhh /\ arr4_fp stmp = dy * hhh /\ upd0 <> W64.zero).
      * wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hne hsdy hshhh hc5 hc6 hc0 hc1 hc4 hc2 hupd.
        rewrite arr4_set4 hne hsdy hc5 hc6 hc0 hc1 hc4 hc2 hupd /dy /arr28_fp.
        by move=> res0 ->; rewrite hshhh.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hne hc5 hc6 hc0 hc1 hc4 hc2 hstmp hupd.
      have hm := k1_coz_fwd_fp_spec px py dx dy z hznz honP honD hne.
      move: hm; rewrite /= -/h -/rr -/hh -/hhh -/u1 -/s1 -/px' -/py' => [[hhnz [hzhnz [hP [hD hadd]]]]].
      split; [by smt() |].
      move=> _.
      rewrite (arr28_fp_set_slot_idx coz{hr} 3) //;
        rewrite ?(arr28_fp_other_slot_idx coz{hr} 3 4) //
                ?(arr28_fp_other_slot_idx coz{hr} 3 5) //
                ?(arr28_fp_other_slot_idx coz{hr} 3 6) //
                ?(arr28_fp_other_slot_idx coz{hr} 3 0) //
                ?(arr28_fp_other_slot_idx coz{hr} 3 1) //
                ?(arr28_fp_other_slot_idx coz{hr} 3 2) //;
        rewrite ?hstmp ?hc4 ?hc5 ?hc6 ?hc0 ?hc1 ?hc2 /=;
        by rewrite -/px -/py -/dx -/dy -/h hhnz hzhnz hP hadd hD.
    + wp; skip => &hr [#] hupd hne _ _ _ _ hc5 hc6 hc0 hc1 hc4 hzu.
      have hupdz : upd0 = W64.zero by move: hzu; rewrite -hupd.
      have hm := k1_coz_fwd_fp_spec px py dx dy z hznz honP honD hne.
      move: hm; rewrite /= -/h -/rr -/hh -/hhh -/u1 -/s1 -/px' -/py' => [[hhnz [hzhnz [hP [hD hadd]]]]].
      split; [by smt() |].
      move=> _; rewrite /= -/px -/py -/dx -/dy hc4 -/h hhnz hzhnz hc5 hc6 hP hc0 hc1 hadd /=.
      by smt().
qed.

lemma pub_coz_fwd_step_spec (coz0 : W64.t Array28.t) (upd0 : W64.t) (z : K1.Fp.zmod) :
  let px = arr28_fp coz0 0 in
  let py = arr28_fp coz0 1 in
  let dx = arr28_fp coz0 2 in
  let dy = arr28_fp coz0 3 in
  z <> K1.Fp.zero =>
  K1.on_curve (k1_jac_to_pt px py z) =>
  K1.on_curve (k1_jac_to_pt dx dy z) =>
  phoare [ Secp256k1_point_pub.M.pub_coz_fwd_step :
    coz = coz0 /\ update_d = upd0 ==>
    (dx = px => res.`2 = W64.zero) /\
    (dx <> px =>
       res.`2 = W64.one /\
       arr28_fp res.`1 4 = dx - px /\
       dx - px <> K1.Fp.zero /\
       z * (dx - px) <> K1.Fp.zero /\
       k1_jac_to_pt (arr28_fp res.`1 5) (arr28_fp res.`1 6) (z * (dx - px)) = k1_jac_to_pt px py z /\
       k1_jac_to_pt (arr28_fp res.`1 0) (arr28_fp res.`1 1) (z * (dx - px)) =
         K1.ec_add (k1_jac_to_pt px py z) (k1_jac_to_pt dx dy z) /\
       (upd0 <> W64.zero =>
          k1_jac_to_pt (arr28_fp res.`1 2) (arr28_fp res.`1 3) (z * (dx - px)) = k1_jac_to_pt dx dy z))
  ] = 1%r.
proof.
  move=> /= hznz honP honD.
  by conseq pub_coz_fwd_step_ll (pub_coz_fwd_step_hoare coz0 upd0 z hznz honP honD).
qed.

lemma pub_coz_fwd_step_fp_hoare (coz0 : W64.t Array28.t) (upd0 : W64.t) (z : K1.Fp.zmod) :
  let px = arr28_fp coz0 0 in
  let py = arr28_fp coz0 1 in
  let dx = arr28_fp coz0 2 in
  let dy = arr28_fp coz0 3 in
  hoare [ Secp256k1_point_pub.M.pub_coz_fwd_step :
    coz = coz0 /\ update_d = upd0 /\
    z <> K1.Fp.zero /\
    K1.on_curve (k1_jac_to_pt px py z) /\
    K1.on_curve (k1_jac_to_pt dx dy z) ==>
    (dx = px => res.`2 = W64.zero) /\
    (dx <> px =>
       res.`2 = W64.one /\
       arr28_fp res.`1 4 = dx - px /\
       dx - px <> K1.Fp.zero /\
       z * (dx - px) <> K1.Fp.zero /\
       k1_jac_to_pt (arr28_fp res.`1 5) (arr28_fp res.`1 6) (z * (dx - px)) = k1_jac_to_pt px py z /\
       k1_jac_to_pt (arr28_fp res.`1 0) (arr28_fp res.`1 1) (z * (dx - px)) =
         K1.ec_add (k1_jac_to_pt px py z) (k1_jac_to_pt dx dy z) /\
       (upd0 <> W64.zero =>
          k1_jac_to_pt (arr28_fp res.`1 2) (arr28_fp res.`1 3) (z * (dx - px)) = k1_jac_to_pt dx dy z))
  ].
proof.
  move=> /=.
  case (z <> K1.Fp.zero /\
        K1.on_curve (k1_jac_to_pt (arr28_fp coz0 0) (arr28_fp coz0 1) z) /\
        K1.on_curve (k1_jac_to_pt (arr28_fp coz0 2) (arr28_fp coz0 3) z)).
  - move=> [hznz [honP honD]].
    by conseq (pub_coz_fwd_step_hoare coz0 upd0 z hznz honP honD) => //.
  - move=> hneg.
    by conseq (_ : false ==> _) => //; smt().
qed.

end section K1PubM2c1.

section K1PubM2c2a.

(* ============================================================================ *)
(* 1. Word Shift Index & Array8 Input Helpers                                   *)
(* ============================================================================ *)

lemma w64_shl2_add (k j : int) :
  0 <= k < 8 => 0 <= j < 4 =>
  W64.to_uint (((W64.of_int k) `<<` (W8.of_int 2)) + W64.of_int j) = 4 * k + j.
proof.
  move=> hk hj.
  have hsh : ((W64.of_int k) `<<` (W8.of_int 2)) = W64.of_int (4 * k).
  - apply/W64.to_uint_eq; rewrite W64.to_uint_shl //= !W64.of_uintK; smt().
  rewrite hsh W64.to_uintD_small !W64.of_uintK; smt().
qed.

lemma w64_shl2_32_add (k j : int) :
  0 <= k < 8 => 0 <= j < 4 =>
  W64.to_uint (((W64.of_int 32) + ((W64.of_int k) `<<` (W8.of_int 2))) + W64.of_int j) =
  4 * (8 + k) + j.
proof.
  move=> hk hj.
  have hsh : ((W64.of_int k) `<<` (W8.of_int 2)) = W64.of_int (4 * k).
  - apply/W64.to_uint_eq; rewrite W64.to_uint_shl //= !W64.of_uintK; smt().
  rewrite hsh !W64.to_uintD_small !W64.of_uintK; smt().
qed.

lemma arr4_fp_arr8_lo (sqx : W64.t Array4.t) (q : W64.t Array8.t) :
  (forall j, 0 <= j < 4 => sqx.[j] = q.[j]) =>
  arr4_fp sqx = arr8_x q.
proof.
  move=> h; rewrite /arr8_x; congr; apply Array4.ext_eq => j hj.
  by rewrite /arr8_lo Array4.initiE //=; exact (h j hj).
qed.

lemma arr4_fp_arr8_hi (sqy : W64.t Array4.t) (q : W64.t Array8.t) :
  (forall j, 0 <= j < 4 => sqy.[j] = q.[4 + j]) =>
  arr4_fp sqy = arr8_y q.
proof.
  move=> h; rewrite /arr8_y; congr; apply Array4.ext_eq => j hj.
  by rewrite /arr8_hi Array4.initiE //=; exact (h j hj).
qed.

(* ============================================================================ *)
(* 2. SoA Table Slot Accessors (qtbl: Array68, rzr: Array32)                    *)
(* ============================================================================ *)

op qtbl_s (q : W64.t Array68.t) (i : int) : W64.t Array4.t =
  Array4.init (fun j => q.[4 * i + j]).

op qtbl_x (q : W64.t Array68.t) (k : int) : K1.Fp.zmod = arr4_fp (qtbl_s q k).
op qtbl_y (q : W64.t Array68.t) (k : int) : K1.Fp.zmod = arr4_fp (qtbl_s q (8 + k)).
op qtbl_zg (q : W64.t Array68.t) : K1.Fp.zmod = arr4_fp (qtbl_s q 16).

op rzr_s (r : W64.t Array32.t) (i : int) : W64.t Array4.t =
  Array4.init (fun j => r.[4 * i + j]).

op rzr_fp (r : W64.t Array32.t) (i : int) : K1.Fp.zmod = arr4_fp (rzr_s r i).

lemma qtbl_s_eq_of_mem (q1 q2 : W64.t Array68.t) (i : int) :
  (forall j, 0 <= j < 4 => q1.[4 * i + j] = q2.[4 * i + j]) =>
  qtbl_s q1 i = qtbl_s q2 i.
proof.
  move=> h; apply Array4.ext_eq => j hj.
  by rewrite /qtbl_s !Array4.initiE //=; exact (h j hj).
qed.

lemma qtbl_s_set_eq (q : W64.t Array68.t) (i : int) (v : W64.t Array4.t) :
  (forall j, 0 <= j < 4 => q.[4 * i + j] = v.[j]) =>
  arr4_fp (qtbl_s q i) = arr4_fp v.
proof.
  move=> h; congr; apply Array4.ext_eq => j hj.
  by rewrite /qtbl_s Array4.initiE //=; exact (h j hj).
qed.

lemma rzr_s_set_eq (r : W64.t Array32.t) (i : int) (v : W64.t Array4.t) :
  (forall j, 0 <= j < 4 => r.[4 * i + j] = v.[j]) =>
  rzr_fp r i = arr4_fp v.
proof.
  move=> h; rewrite /rzr_fp; congr; apply Array4.ext_eq => j hj.
  by rewrite /rzr_s Array4.initiE //=; exact (h j hj).
qed.

lemma qtbl_x_slot_eq (q1 q2 : W64.t Array68.t) (k : int) :
  (forall j, 0 <= j < 4 => q1.[4 * k + j] = q2.[4 * k + j]) =>
  qtbl_x q1 k = qtbl_x q2 k.
proof. by move=> h; rewrite /qtbl_x (qtbl_s_eq_of_mem q1 q2 k h). qed.

lemma qtbl_y_slot_eq (q1 q2 : W64.t Array68.t) (k : int) :
  (forall j, 0 <= j < 4 => q1.[4 * (8 + k) + j] = q2.[4 * (8 + k) + j]) =>
  qtbl_y q1 k = qtbl_y q2 k.
proof. by move=> h; rewrite /qtbl_y (qtbl_s_eq_of_mem q1 q2 (8 + k) h). qed.

lemma rzr_fp_slot_eq (r1 r2 : W64.t Array32.t) (i : int) :
  (forall j, 0 <= j < 4 => r1.[4 * i + j] = r2.[4 * i + j]) =>
  rzr_fp r1 i = rzr_fp r2 i.
proof.
  move=> h; rewrite /rzr_fp; congr; apply Array4.ext_eq => j hj.
  by rewrite /rzr_s !Array4.initiE //=; exact (h j hj).
qed.

(* ============================================================================ *)
(* 3. Cumulative RZR Product Algebra                                            *)
(* ============================================================================ *)

op prod_rzr (r : W64.t Array32.t) (lo hi : int) : K1.Fp.zmod =
  if hi < lo then K1.Fp.one
  else foldr (fun i acc => rzr_fp r i * acc) K1.Fp.one (iota_ lo (hi - lo + 1)).

lemma prod_rzr_empty (r : W64.t Array32.t) (lo hi : int) :
  hi < lo => prod_rzr r lo hi = K1.Fp.one.
proof. by move=> h; rewrite /prod_rzr h. qed.

lemma prod_rzr_sing (r : W64.t Array32.t) (lo : int) :
  prod_rzr r lo lo = rzr_fp r lo.
proof.
  rewrite /prod_rzr (_ : lo < lo = false) 1:/# /= iota1 /= mulr1 //.
qed.

lemma prod_rzr_cons (r : W64.t Array32.t) (lo hi : int) :
  lo <= hi => prod_rzr r lo hi = rzr_fp r lo * prod_rzr r (lo + 1) hi.
proof.
  move=> h; case: (lo = hi) => [-> | hlt].
  - by rewrite prod_rzr_sing prod_rzr_empty 1:/# mulr1.
  - have h1 : hi < lo = false by smt().
    have h2 : hi < lo + 1 = false by smt().
    by rewrite /prod_rzr h1 h2 /= (_ : hi - lo + 1 = (hi - (lo + 1) + 1) + 1) 1:/# iotaS 1:/#.
qed.

lemma prod_rzr_split (r : W64.t Array32.t) (lo m hi : int) :
  lo <= m <= hi =>
  prod_rzr r lo hi = prod_rzr r lo m * prod_rzr r (m + 1) hi.
proof.
  move=> [hlm hmh].
  have : forall n, 0 <= n => forall l, l <= m => m = l + n => m <= hi =>
    prod_rzr r l hi = prod_rzr r l m * prod_rzr r (m + 1) hi.
  - elim/natind => [n hn0 hn1 l hlm' heq h3 | n hn ih hn1 l hlm' heq h3].
    + have hn0' : n = 0 by smt().
      have hm : m = l by smt().
      subst m; rewrite prod_rzr_sing prod_rzr_cons //.
    + rewrite !(prod_rzr_cons r l) 1,2:/#.
      rewrite (ih _ (l + 1) _ _ _); 1,2,3,4:smt().
      by ring.
  move=> hgen; apply (hgen (m - lo)); smt().
qed.

lemma prod_rzr_rcons (r : W64.t Array32.t) (lo hi : int) :
  lo <= hi => prod_rzr r lo hi = prod_rzr r lo (hi - 1) * rzr_fp r hi.
proof.
  move=> h; case: (lo = hi) => [<- | hlt].
  - by rewrite prod_rzr_sing prod_rzr_empty 1:/# mul1r.
  - by rewrite {1}(_ : hi = (hi - 1) + 1) 1:/# (prod_rzr_split r lo (hi - 1) ((hi - 1) + 1)) 1:/# (_ : (hi - 1) + 1 = hi) 1:/# prod_rzr_sing.
qed.

lemma prod_rzr_eq (r1 r2 : W64.t Array32.t) (lo hi : int) :
  (forall i, lo <= i <= hi => rzr_fp r1 i = rzr_fp r2 i) =>
  prod_rzr r1 lo hi = prod_rzr r2 lo hi.
proof.
  move=> h; case: (hi < lo) => [he | hle]; first by rewrite !prod_rzr_empty.
  have : forall n, 0 <= n => forall b, b = lo + n =>
    (forall i, lo <= i <= b => rzr_fp r1 i = rzr_fp r2 i) =>
    prod_rzr r1 lo b = prod_rzr r2 lo b.
  - elim/natind => [n hn0 hn1 b heq heqv | n hn ih hn1 b heq heqv].
    + have hb : b = lo by clear h heqv; smt().
      by rewrite hb !prod_rzr_sing; apply heqv; rewrite hb lezz.
    + have hlob : lo <= b by clear h ih heqv; smt().
      have heqb : b - 1 = lo + n by rewrite heq; ring.
      have hbb : lo <= b <= b by split => //; exact hlob.
      have hrec : prod_rzr r1 lo (b - 1) = prod_rzr r2 lo (b - 1).
      - apply (ih hn (b - 1) heqb) => i [hil hir].
        apply heqv; split => //; clear h ih heqv heqb hlob hbb; smt().
      by rewrite (prod_rzr_rcons r1 lo b hlob) (prod_rzr_rcons r2 lo b hlob) (heqv b hbb) hrec.
  move=> hgen; apply (hgen (hi - lo)); [clear h; smt() | ring | exact h].
qed.

lemma prod_rzr_neq0 (r : W64.t Array32.t) (lo hi : int) :
  (forall i, lo <= i <= hi => rzr_fp r i <> K1.Fp.zero) =>
  prod_rzr r lo hi <> K1.Fp.zero.
proof.
  move=> h; case: (hi < lo) => [he | hle]; first by rewrite prod_rzr_empty // oner_neq0.
  have : forall n, 0 <= n => forall b, b = lo + n =>
    (forall i, lo <= i <= b => rzr_fp r i <> K1.Fp.zero) =>
    prod_rzr r lo b <> K1.Fp.zero.
  - elim/natind => [n hn0 hn1 b heq hnz | n hn ih hn1 b heq hnz].
    + have hb : b = lo by clear h hnz; smt().
      by rewrite hb prod_rzr_sing; apply hnz; rewrite hb lezz.
    + have hlob : lo <= b by clear h ih hnz; smt().
      have heqb : b - 1 = lo + n by rewrite heq; ring.
      have hbb : lo <= b <= b by split => //; exact hlob.
      rewrite (prod_rzr_rcons r lo b hlob) mulf_eq0 negb_or; split.
      - apply (ih hn (b - 1) heqb) => i [hil hir].
        apply hnz; split => //; clear h ih hnz heqb hlob hbb; smt().
      - exact (hnz b hbb).
  move=> hgen; apply (hgen (hi - lo)); [clear h; smt() | ring | exact h].
qed.

(* ============================================================================ *)
(* 4. Co-Z Forward & Backward Invariants                                      *)
(* ============================================================================ *)

op z_at (z0 : K1.Fp.zmod) (r : W64.t Array32.t) (m : int) : K1.Fp.zmod =
  z0 * prod_rzr r 1 m.

lemma z_at_0 (z0 : K1.Fp.zmod) (r : W64.t Array32.t) :
  z_at z0 r 0 = z0.
proof. by rewrite /z_at prod_rzr_empty 1:/# mulr1. qed.

lemma z_at_step (z0 : K1.Fp.zmod) (r : W64.t Array32.t) (m : int) :
  1 <= m => z_at z0 r m = z_at z0 r (m - 1) * rzr_fp r m.
proof. by move=> hm; rewrite /z_at (prod_rzr_rcons r 1 m hm); ring. qed.

lemma z_at_eq (z0 : K1.Fp.zmod) (r1 r2 : W64.t Array32.t) (m : int) :
  (forall i, 1 <= i <= m => rzr_fp r1 i = rzr_fp r2 i) =>
  z_at z0 r1 m = z_at z0 r2 m.
proof. by move=> h; rewrite /z_at (prod_rzr_eq r1 r2 1 m h). qed.

lemma z_at_neq0 (z0 : K1.Fp.zmod) (r : W64.t Array32.t) (m : int) :
  z0 <> K1.Fp.zero =>
  (forall i, 1 <= i <= m => rzr_fp r i <> K1.Fp.zero) =>
  z_at z0 r m <> K1.Fp.zero.
proof.
  move=> hz0 hr; rewrite /z_at mulf_eq0 negb_or; split; first exact hz0.
  exact (prod_rzr_neq0 r 1 m hr).
qed.

op coz_fwd_inv (Q : K1.pt) (z0 : K1.Fp.zmod) (i_next : int)
               (coz : W64.t Array28.t) (qtbl : W64.t Array68.t)
               (rzr : W64.t Array32.t) : bool =
  1 <= i_next <= 8 /\
  z0 <> K1.Fp.zero /\
  (forall k, 1 <= k < i_next => rzr_fp rzr k <> K1.Fp.zero) /\
  k1_jac_to_pt (arr28_fp coz 0) (arr28_fp coz 1) (z_at z0 rzr (i_next - 1)) =
    K1.ec_mul (2 * i_next - 1) Q /\
  (i_next < 8 =>
    k1_jac_to_pt (arr28_fp coz 2) (arr28_fp coz 3) (z_at z0 rzr (i_next - 1)) =
      K1.ec_mul 2 Q) /\
  (2 <= i_next =>
    k1_jac_to_pt (qtbl_x qtbl 0) (qtbl_y qtbl 0) (z_at z0 rzr 1) = Q) /\
  (forall k, 1 <= k < i_next =>
    k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (z_at z0 rzr k) =
      K1.ec_mul (2 * k + 1) Q).

lemma coz_fwd_dx_neq_px (Q : K1.pt) (z0 : K1.Fp.zmod) (ii : int)
                        (coz : W64.t Array28.t) (qtbl : W64.t Array68.t)
                        (rzr : W64.t Array32.t) :
  K1.on_curve Q => Q <> ECInf =>
  1 <= ii <= 7 => coz_fwd_inv Q z0 ii coz qtbl rzr =>
  arr28_fp coz 2 <> arr28_fp coz 0.
proof.
  move=> hQ hQnz hii [hbd [hz0 [hrnz [hP [hD _]]]]].
  have hzcur_nz : z_at z0 rzr (ii - 1) <> K1.Fp.zero
    by apply z_at_neq0 => // k hk; apply hrnz; move: hk; clear hrnz hP hD; smt().
  have ha : 0 < 2 * ii - 1 < N_K1_val by rewrite /N_K1_val; clear hQ hQnz hrnz hP hD; smt().
  have hb : 0 < 2 < N_K1_val by rewrite /N_K1_val; clear hQ hQnz hrnz hP hD; smt().
  have hne : 2 * ii - 1 <> 2 by clear hQ hQnz hrnz hP hD; smt().
  have hsum : (2 * ii - 1) + 2 <> N_K1_val by rewrite /N_K1_val; clear hQ hQnz hrnz hP hD; smt().
  have [x1 y1 x2 y2 [hm1 [hm2 hxdiff]]] :=
    k1_point_diff_x_small Q (2 * ii - 1) 2 hQ hQnz ha hb hne hsum.
  have hD_pt : k1_jac_to_pt (arr28_fp coz 2) (arr28_fp coz 3) (z_at z0 rzr (ii - 1)) = K1.ec_mul 2 Q
    by apply hD; clear hrnz hP hD; smt().
  have hD' : k1_jac_to_pt (arr28_fp coz 2) (arr28_fp coz 3) (z_at z0 rzr (ii - 1)) =
             ECAff x2 y2 by rewrite hD_pt hm2.
  have hP' : k1_jac_to_pt (arr28_fp coz 0) (arr28_fp coz 1) (z_at z0 rzr (ii - 1)) =
             ECAff x1 y1 by rewrite hP hm1.
  move: hP' hD'; rewrite /k1_jac_to_pt hzcur_nz /= => [] [hx1 _] [hx2 _].
  case: (arr28_fp coz 2 = arr28_fp coz 0) => [heq | //]; apply hxdiff.
  by rewrite -hx1 -hx2 heq.
qed.

lemma coz_fwd_step_inv (Q : K1.pt) (z0 : K1.Fp.zmod) (ii : int)
                       (coz0 coz1 : W64.t Array28.t)
                       (qtbl0 qtbl1 : W64.t Array68.t)
                       (rzr0 rzr1 : W64.t Array32.t) :
  K1.on_curve Q => Q <> ECInf => 1 <= ii <= 7 =>
  coz_fwd_inv Q z0 ii coz0 qtbl0 rzr0 =>
  let dx = arr28_fp coz0 2 in
  let px = arr28_fp coz0 0 in
  let zc = z_at z0 rzr0 (ii - 1) in
  let z1 = zc * (dx - px) in
  dx <> px =>
  arr28_fp coz1 4 = dx - px =>
  dx - px <> K1.Fp.zero =>
  k1_jac_to_pt (arr28_fp coz1 5) (arr28_fp coz1 6) z1 = K1.ec_mul (2 * ii - 1) Q =>
  k1_jac_to_pt (arr28_fp coz1 0) (arr28_fp coz1 1) z1 =
    K1.ec_add (K1.ec_mul (2 * ii - 1) Q) (K1.ec_mul 2 Q) =>
  (ii < 7 => k1_jac_to_pt (arr28_fp coz1 2) (arr28_fp coz1 3) z1 = K1.ec_mul 2 Q) =>
  (forall k, 1 <= k < ii => rzr_fp rzr1 k = rzr_fp rzr0 k) =>
  rzr_fp rzr1 ii = arr28_fp coz1 4 =>
  (forall k, 1 <= k < ii => qtbl_x qtbl1 k = qtbl_x qtbl0 k /\ qtbl_y qtbl1 k = qtbl_y qtbl0 k) =>
  qtbl_x qtbl1 ii = arr28_fp coz1 0 =>
  qtbl_y qtbl1 ii = arr28_fp coz1 1 =>
  (ii = 1 => qtbl_x qtbl1 0 = arr28_fp coz1 5 /\ qtbl_y qtbl1 0 = arr28_fp coz1 6) =>
  (ii <> 1 => qtbl_x qtbl1 0 = qtbl_x qtbl0 0 /\ qtbl_y qtbl1 0 = qtbl_y qtbl0 0) =>
  coz_fwd_inv Q z0 (ii + 1) coz1 qtbl1 rzr1.
proof.
  move=> hQ hQnz hii [hbd [hz0 [hrnz [hP0 [hD0 [hq0 hqk]]]]]] /=.
  move=> hne hrzr4 hrzr_nz h56 h01 h23 hrzr_old hrzr_ii hq_old hqx_ii hqy_ii hq0_1 hq0_gt.
  have hz_eq : forall k, 0 <= k < ii => z_at z0 rzr1 k = z_at z0 rzr0 k.
  - move=> k hk; apply z_at_eq => j hj; apply hrzr_old; clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz; smt().
  have hzi : 1 <= ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz; smt().
  have hzm1 : 0 <= ii - 1 < ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz; smt().
  have hz1 : z_at z0 rzr1 ii = z_at z0 rzr0 (ii - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0).
  - by rewrite (z_at_step z0 rzr1 ii hzi) (hz_eq (ii - 1) hzm1) hrzr_ii hrzr4.
  have hadd : K1.ec_add (K1.ec_mul (2 * ii - 1) Q) (K1.ec_mul 2 Q) = K1.ec_mul (2 * (ii + 1) - 1) Q.
  - rewrite -K1.ec_mul_add //; congr; ring.
  have hbd1 : 1 <= ii + 1 <= 8 by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
  split; [exact hbd1 | split; [exact hz0 | split; [| split; [| split; [| split]]]]].
  - move=> k hk; case: (k < ii) => [hlt | hge].
    + have hk' : 1 <= k < ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
      by rewrite (hrzr_old k hk'); exact (hrnz k hk').
    + have hkeq : k = ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
      by rewrite hkeq hrzr_ii hrzr4.
  - by rewrite (_ : ii + 1 - 1 = ii) 1:/# hz1 h01 hadd.
  - move=> hlt; have hlt' : ii < 7 by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
    by rewrite (_ : ii + 1 - 1 = ii) 1:/# hz1 (h23 hlt').
  - move=> _.
    case: (ii = 1) => [h1 | hgt].
    + have [hq0x hq0y] : qtbl_x qtbl1 0 = arr28_fp coz1 5 /\ qtbl_y qtbl1 0 = arr28_fp coz1 6
        by apply hq0_1; exact h1.
      have h2i1 : 2 * ii - 1 = 1 by rewrite h1.
      by rewrite hq0x hq0y -h1 hz1 h56 h2i1 K1.ec_mul_1.
    + have h2i : 2 <= ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
      have [-> ->] := hq0_gt hgt; rewrite (hz_eq 1 _); [clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt() | exact (hq0 h2i)].
  - move=> k hk; case: (k < ii) => [hlt | hge].
    + have hk' : 1 <= k < ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
      have [-> ->] := hq_old k hk'; rewrite (hz_eq k _); [clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt() | exact (hqk k hk')].
    + have hkeq : k = ii by clear hrzr_old hq_old hrnz hqk hq0 h01 h23 h56 hP0 hD0 hQ hQnz hz_eq; smt().
      rewrite hkeq hqx_ii hqy_ii hz1 h01 hadd; congr; ring.
qed.

op coz_bwd_inv (Q : K1.pt) (z0 : K1.Fp.zmod) (rem : int)
               (sh sz2 sz3 : W64.t Array4.t)
               (qtbl : W64.t Array68.t) (rzr : W64.t Array32.t) : bool =
  0 <= rem <= 6 /\
  z0 <> K1.Fp.zero /\
  (forall k, 1 <= k <= 7 => rzr_fp rzr k <> K1.Fp.zero) /\
  k1_jac_to_pt (qtbl_x qtbl 0) (qtbl_y qtbl 0) (z_at z0 rzr 1) = Q /\
  (forall k, 1 <= k <= rem =>
    k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (z_at z0 rzr k) =
      K1.ec_mul (2 * k + 1) Q) /\
  (forall k, rem < k <= 7 =>
    k1_jac_to_pt (qtbl_x qtbl k) (qtbl_y qtbl k) (z_at z0 rzr 7) =
      K1.ec_mul (2 * k + 1) Q) /\
  arr4_fp sh = prod_rzr rzr (max 2 (rem + 1)) 7 /\
  (rem = 0 => arr4_fp sz2 = arr4_fp sh * arr4_fp sh /\
             arr4_fp sz3 = arr4_fp sz2 * arr4_fp sh).

lemma coz_bwd_step_inv (Q : K1.pt) (z0 : K1.Fp.zmod) (kk : int)
                       (sh0 sz20 sz30 sh1 sz21 sz31 : W64.t Array4.t)
                       (qtbl0 qtbl1 : W64.t Array68.t) (rzr : W64.t Array32.t) :
  1 <= kk <= 6 =>
  coz_bwd_inv Q z0 kk sh0 sz20 sz30 qtbl0 rzr =>
  arr4_fp sz21 = arr4_fp sh0 * arr4_fp sh0 =>
  arr4_fp sz31 = arr4_fp sz21 * arr4_fp sh0 =>
  qtbl_x qtbl1 kk = qtbl_x qtbl0 kk * arr4_fp sz21 =>
  qtbl_y qtbl1 kk = qtbl_y qtbl0 kk * arr4_fp sz31 =>
  (forall k, 0 <= k < 8 => k <> kk => qtbl_x qtbl1 k = qtbl_x qtbl0 k /\ qtbl_y qtbl1 k = qtbl_y qtbl0 k) =>
  (1 < kk => arr4_fp sh1 = arr4_fp sh0 * rzr_fp rzr kk) =>
  (kk = 1 => sh1 = sh0) =>
  coz_bwd_inv Q z0 (kk - 1) sh1 sz21 sz31 qtbl1 rzr.
proof.
  move=> hkk [hbd [hz0 [hrnz [hq0 [hq_lo [hq_hi [hsh _]]]]]]] hsz2 hsz3 hqx hqy hq_oth hsh_gt hsh_eq1.
  have hsh_nz : arr4_fp sh0 <> K1.Fp.zero.
  - rewrite hsh; apply prod_rzr_neq0 => i hi; apply hrnz; clear hrnz hq_lo hq_hi hq_oth; smt().
  have hprod : arr4_fp sh0 = prod_rzr rzr (kk + 1) 7
    by rewrite hsh; congr; clear hrnz hq_lo hq_hi hq_oth; smt().
  have hzsplit : z_at z0 rzr kk * arr4_fp sh0 = z_at z0 rzr 7.
  - rewrite hprod /z_at -mulrA -(prod_rzr_split rzr 1 kk 7); [clear hrnz hq_lo hq_hi hq_oth; smt() | ring].
  have [h0x h0y] := hq_oth 0 _ _; [clear hrnz hq_lo hq_hi hq_oth; smt() | clear hrnz hq_lo hq_hi hq_oth; smt() |].
  have hbd1 : 0 <= kk - 1 <= 6 by clear hrnz hq_lo hq_hi hq_oth hq0 hsh_gt hsh_eq1; smt().
  split; [exact hbd1 | split; [exact hz0 | split; [exact hrnz | split; [| split; [| split; [| split]]]]]].
  - by rewrite h0x h0y.
  - move=> k hk; have [-> ->] := hq_oth k _ _; [clear hrnz hq_lo hq_hi hq_oth; smt() | clear hrnz hq_lo hq_hi hq_oth; smt() | apply hq_lo; clear hrnz hq_lo hq_hi hq_oth; smt()].
  - move=> k hk; case: (k = kk) => [-> | hne].
    + rewrite hqx hqy -hzsplit; have -> : arr4_fp sz21 = arr4_fp sh0 * arr4_fp sh0 by exact hsz2.
      have -> : arr4_fp sz31 = (arr4_fp sh0 * arr4_fp sh0) * arr4_fp sh0 by rewrite hsz3 hsz2.
      have hqkk : k1_jac_to_pt (qtbl_x qtbl0 kk) (qtbl_y qtbl0 kk) (z_at z0 rzr kk) =
                  K1.ec_mul (2 * kk + 1) Q by apply hq_lo; clear hrnz hq_lo hq_hi hq_oth; smt().
      by rewrite k1_jac_rescale // hqkk.
    + have [-> ->] := hq_oth k _ _; [clear hrnz hq_lo hq_hi hq_oth; smt() | exact hne | apply hq_hi; clear hrnz hq_lo hq_hi hq_oth; smt()].
  - case: (kk = 1) => [hk1 | hgt].
    + have hs1 : sh1 = sh0 by apply hsh_eq1; exact hk1.
      by rewrite hs1 hprod hk1; congr; clear hrnz hq_lo hq_hi hq_oth; smt().
    + have hshg : arr4_fp sh1 = arr4_fp sh0 * rzr_fp rzr kk by apply hsh_gt; clear hrnz hq_lo hq_hi hq_oth; smt().
      rewrite hshg hprod mulrC.
      rewrite -(prod_rzr_cons rzr kk 7); [clear hrnz hq_lo hq_hi hq_oth; smt() | congr; clear hrnz hq_lo hq_hi hq_oth; smt()].
  - move=> h0; have hk1 : kk = 1 by clear hrnz hq_lo hq_hi hq_oth; smt().
    have hs1 : sh1 = sh0 by apply hsh_eq1; exact hk1.
    by split; [rewrite hs1 hsz2 | rewrite hs1 hsz3].
qed.

lemma coz_bwd_finish_inv (Q : K1.pt) (z0 : K1.Fp.zmod)
                         (sh sz2 sz3 zgf : W64.t Array4.t)
                         (qtbl0 qtbl1 : W64.t Array68.t) (rzr : W64.t Array32.t) :
  coz_bwd_inv Q z0 0 sh sz2 sz3 qtbl0 rzr =>
  qtbl_x qtbl1 0 = qtbl_x qtbl0 0 * arr4_fp sz2 =>
  qtbl_y qtbl1 0 = qtbl_y qtbl0 0 * arr4_fp sz3 =>
  (forall k, 1 <= k < 8 => qtbl_x qtbl1 k = qtbl_x qtbl0 k /\ qtbl_y qtbl1 k = qtbl_y qtbl0 k) =>
  arr4_fp zgf = (arr4_fp sh * rzr_fp rzr 1) * z0 =>
  qtbl_zg qtbl1 = arr4_fp zgf =>
  qtbl_zg qtbl1 <> K1.Fp.zero /\
  (forall k, 0 <= k < 8 =>
    k1_jac_to_pt (qtbl_x qtbl1 k) (qtbl_y qtbl1 k) (qtbl_zg qtbl1) =
      K1.ec_mul (2 * k + 1) Q).
proof.
  move=> [_ [hz0 [hrnz [hq0 [_ [hq_hi [hsh hsz]]]]]]] h0x h0y hoth hzg hqzg.
  have [hsz2 hsz3] : arr4_fp sz2 = arr4_fp sh * arr4_fp sh /\ arr4_fp sz3 = arr4_fp sz2 * arr4_fp sh
    by apply hsz.
  have hsh2 : arr4_fp sh = prod_rzr rzr 2 7 by rewrite hsh; congr; clear hrnz hq_hi hoth; smt().
  have hsh_nz : arr4_fp sh <> K1.Fp.zero
    by rewrite hsh2; apply prod_rzr_neq0 => i hi; apply hrnz; clear hrnz hq_hi hoth; smt().
  have hzg7 : qtbl_zg qtbl1 = z_at z0 rzr 7.
  - have hmul : (prod_rzr rzr 2 7 * rzr_fp rzr 1) * z0 = z0 * (rzr_fp rzr 1 * prod_rzr rzr 2 7) by ring.
    rewrite hqzg hzg hsh2 /z_at hmul.
    by congr; rewrite -(prod_rzr_cons rzr 1 7) 1:/#.
  have hz7_nz : z_at z0 rzr 7 <> K1.Fp.zero by apply z_at_neq0 => // i hi; apply hrnz; clear hrnz hq_hi hoth; smt().
  have hz1_mul : z_at z0 rzr 1 * arr4_fp sh = z_at z0 rzr 7.
  - rewrite hsh2 /z_at -mulrA -(prod_rzr_split rzr 1 1 7) 1:/#; ring.
  split; first by rewrite hzg7.
  move=> k hk; case: (k = 0) => [-> | hgt].
  - by rewrite hzg7 h0x h0y hsz3 hsz2 -hz1_mul k1_jac_rescale // hq0 /= K1.ec_mul_1.
  - have hk18 : 1 <= k < 8 by clear hrnz hq_hi hoth; smt().
    have [-> ->] := hoth k hk18; rewrite hzg7; apply hq_hi; clear hrnz hq_hi hoth; smt().
qed.

end section K1PubM2c2a.

section K1PubM2c2.

(* ============================================================================ *)
(* 1. Refactored Equivalent Module RefCoZ (Single Copy of Peeled Step Bodies)   *)
(* ============================================================================ *)

module RefCoZ = {
  proc fwd_step (coz : W64.t Array28.t, s_ii : W64.t,
                 qtbl : W64.t Array68.t, rzr : W64.t Array32.t)
      : W64.t Array28.t * W64.t * W64.t Array68.t * W64.t Array32.t * W64.t * W64.t = {
    var pcoz : W64.t Array28.t;
    var ii, upd, ok, idx : W64.t;
    var j : int;
    pcoz <- coz;
    ii <- s_ii;
    if ((ii \ult (W64.of_int 7))) {
      upd <- (W64.of_int 1);
    } else {
      upd <- (W64.of_int 0);
    }
    (pcoz, ok) <@ Secp256k1_point_pub.M.pub_coz_fwd_step (pcoz, upd);
    coz <- pcoz;
    if ((ok <> (W64.of_int 0))) {
      ii <- s_ii;
      if ((ii = (W64.of_int 1))) {
        j <- 0;
        while ((j < 4)) {
          qtbl.[j] <- coz.[(20 + j)];
          qtbl.[(32 + j)] <- coz.[(24 + j)];
          j <- (j + 1);
        }
      } else {
      }
      idx <- ii;
      idx <- (idx `<<` (W8.of_int 2));
      j <- 0;
      while ((j < 4)) {
        qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[j];
        qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
        coz.[(4 + j)];
        rzr.[(W64.to_uint (idx + (W64.of_int j)))] <- coz.[(16 + j)];
        j <- (j + 1);
      }
      ii <- (ii + (W64.of_int 1));
      s_ii <- ii;
      if ((ii \ult (W64.of_int 8))) {
        upd <- (W64.of_int 1);
      } else {
        upd <- (W64.of_int 0);
      }
    } else {
      upd <- (W64.of_int 0);
    }
    return (coz, s_ii, qtbl, rzr, ok, upd);
  }

  proc bwd_step (sh sz2 sz3 stmp st6 : W64.t Array4.t, s_kk : W64.t,
                 qtbl : W64.t Array68.t, rzr : W64.t Array32.t)
      : W64.t Array4.t * W64.t Array4.t * W64.t Array4.t *
        W64.t Array4.t * W64.t Array4.t * W64.t * W64.t * W64.t Array68.t = {
    var j : int;
    var pa, pb : W64.t Array4.t;
    var one, kk, idx : W64.t;
    j <- 0;
    while ((j < 4)) {
      sz2.[j] <- sh.[j];
      j <- (j + 1);
    }
    pa <- sz2;
    one <- (W64.of_int 1);
    pa <@ Secp256k1_point_pub.M.fp_sqr_n_pub (pa, one);
    sz2 <- pa;
    j <- 0;
    while ((j < 4)) {
      sz3.[j] <- sz2.[j];
      j <- (j + 1);
    }
    pa <- sz3;
    pb <- sh;
    pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
    sz3 <- pa;
    kk <- s_kk;
    idx <- kk;
    idx <- (idx `<<` (W8.of_int 2));
    j <- 0;
    while ((j < 4)) {
      stmp.[j] <- qtbl.[(W64.to_uint (idx + (W64.of_int j)))];
      j <- (j + 1);
    }
    pa <- stmp;
    pb <- sz2;
    pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
    stmp <- pa;
    kk <- s_kk;
    idx <- kk;
    idx <- (idx `<<` (W8.of_int 2));
    j <- 0;
    while ((j < 4)) {
      qtbl.[(W64.to_uint (idx + (W64.of_int j)))] <- stmp.[j];
      stmp.[j] <-
      qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))];
      j <- (j + 1);
    }
    pa <- stmp;
    pb <- sz3;
    pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
    stmp <- pa;
    kk <- s_kk;
    idx <- kk;
    idx <- (idx `<<` (W8.of_int 2));
    j <- 0;
    while ((j < 4)) {
      qtbl.[(W64.to_uint (((W64.of_int 32) + idx) + (W64.of_int j)))] <-
      stmp.[j];
      j <- (j + 1);
    }
    if (((W64.of_int 1) \ult kk)) {
      j <- 0;
      while ((j < 4)) {
        st6.[j] <- rzr.[(W64.to_uint (idx + (W64.of_int j)))];
        j <- (j + 1);
      }
      pa <- sh;
      pb <- st6;
      pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
      sh <- pa;
    } else {
    }
    kk <- s_kk;
    kk <- (kk - (W64.of_int 1));
    s_kk <- kk;
    return (sh, sz2, sz3, stmp, st6, s_kk, kk, qtbl);
  }

  proc build (qtbl : W64.t Array68.t, q0 : W64.t Array8.t) : W64.t Array68.t * W64.t = {
    var ok:W64.t;
    var j:int;
    var sqx:W64.t Array4.t;
    var sqy:W64.t Array4.t;
    var a0:W64.t Array4.t;
    var hz:W64.t;
    var szg:W64.t Array4.t;
    var stmp:W64.t Array4.t;
    var pa:W64.t Array4.t;
    var one:W64.t;
    var a1:W64.t Array4.t;
    var b1:W64.t Array4.t;
    var sh:W64.t Array4.t;
    var srr:W64.t Array4.t;
    var sz2:W64.t Array4.t;
    var ss1:W64.t Array4.t;
    var coz:W64.t Array28.t;
    var st6:W64.t Array4.t;
    var pb:W64.t Array4.t;
    var ii:W64.t;
    var s_ii:W64.t;
    var upd:W64.t;
    var pcoz:W64.t Array28.t;
    var idx:W64.t;
    var rzr:W64.t Array32.t;
    var kk:W64.t;
    var s_kk:W64.t;
    var sz3:W64.t Array4.t;
    a0 <- witness;
    a1 <- witness;
    b1 <- witness;
    coz <- witness;
    pa <- witness;
    pb <- witness;
    pcoz <- witness;
    rzr <- witness;
    sh <- witness;
    sqx <- witness;
    sqy <- witness;
    srr <- witness;
    ss1 <- witness;
    st6 <- witness;
    stmp <- witness;
    sz2 <- witness;
    sz3 <- witness;
    szg <- witness;
    j <- 0;
    while ((j < 4)) {
      sqx.[j] <- q0.[j];
      sqy.[j] <- q0.[(4 + j)];
      a0.[j] <- sqy.[j];
      j <- (j + 1);
    }
    hz <@ Secp256k1_point_pub.M.fp_is_zero (a0);
    if ((hz = (W64.of_int 0))) {
      ok <- (W64.of_int 0);
    } else {
      j <- 0;
      while ((j < 4)) {
        szg.[j] <- sqy.[j];
        stmp.[j] <- sqx.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      one <- (W64.of_int 1);
      pa <@ Secp256k1_point_pub.M.fp_sqr_n_pub (pa, one);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- stmp.[j];
        j <- (j + 1);
      }
      b1 <@ Secp256k1_point_pub.M.fp_half_lazy (b1);
      a1 <@ Secp256k1_point_pub.M.fp_add_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        sh.[j] <- a1.[j];
        srr.[j] <- a1.[j];
        j <- (j + 1);
      }
      pa <- srr;
      one <- (W64.of_int 1);
      pa <@ Secp256k1_point_pub.M.fp_sqr_n_pub (pa, one);
      srr <- pa;
      j <- 0;
      while ((j < 4)) {
        sz2.[j] <- sqy.[j];
        j <- (j + 1);
      }
      pa <- sz2;
      one <- (W64.of_int 1);
      pa <@ Secp256k1_point_pub.M.fp_sqr_n_pub (pa, one);
      sz2 <- pa;
      j <- 0;
      while ((j < 4)) {
        ss1.[j] <- sz2.[j];
        j <- (j + 1);
      }
      pa <- ss1;
      one <- (W64.of_int 1);
      pa <@ Secp256k1_point_pub.M.fp_sqr_n_pub (pa, one);
      ss1 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[(4 + j)] <- ss1.[j];
        st6.[j] <- sqx.[j];
        j <- (j + 1);
      }
      pa <- st6;
      pb <- sz2;
      pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
      st6 <- pa;
      j <- 0;
      while ((j < 4)) {
        coz.[j] <- st6.[j];
        b1.[j] <- st6.[j];
        a1.[j] <- srr.[j];
        j <- (j + 1);
      }
      b1 <@ Secp256k1_point_pub.M.fp_dbl_lazy (b1);
      a1 <@ Secp256k1_point_pub.M.fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        coz.[(8 + j)] <- a1.[j];
        b1.[j] <- a1.[j];
        a1.[j] <- st6.[j];
        j <- (j + 1);
      }
      a1 <@ Secp256k1_point_pub.M.fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        stmp.[j] <- a1.[j];
        j <- (j + 1);
      }
      pa <- stmp;
      pb <- sh;
      pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
      stmp <- pa;
      j <- 0;
      while ((j < 4)) {
        a1.[j] <- stmp.[j];
        b1.[j] <- ss1.[j];
        j <- (j + 1);
      }
      a1 <@ Secp256k1_point_pub.M.fp_sub_lazy (a1, b1);
      j <- 0;
      while ((j < 4)) {
        coz.[(12 + j)] <- a1.[j];
        j <- (j + 1);
      }
      ii <- (W64.of_int 1);
      s_ii <- ii;
      (coz, s_ii, qtbl, rzr, ok, upd) <@ fwd_step (coz, s_ii, qtbl, rzr);
      while ((upd <> (W64.of_int 0))) {
        (coz, s_ii, qtbl, rzr, ok, upd) <@ fwd_step (coz, s_ii, qtbl, rzr);
      }
      if ((ok <> (W64.of_int 0))) {
        j <- 0;
        while ((j < 4)) {
          sh.[j] <- rzr.[(28 + j)];
          j <- (j + 1);
        }
        kk <- (W64.of_int 6);
        s_kk <- kk;
        (sh, sz2, sz3, stmp, st6, s_kk, kk, qtbl) <@
          bwd_step (sh, sz2, sz3, stmp, st6, s_kk, qtbl, rzr);
        while (((W64.of_int 0) \ult kk)) {
          (sh, sz2, sz3, stmp, st6, s_kk, kk, qtbl) <@
            bwd_step (sh, sz2, sz3, stmp, st6, s_kk, qtbl, rzr);
        }
        j <- 0;
        while ((j < 4)) {
          stmp.[j] <- qtbl.[j];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz2;
        pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[j] <- stmp.[j];
          stmp.[j] <- qtbl.[(32 + j)];
          j <- (j + 1);
        }
        pa <- stmp;
        pb <- sz3;
        pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
        stmp <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[(32 + j)] <- stmp.[j];
          st6.[j] <- rzr.[(4 + j)];
          j <- (j + 1);
        }
        pa <- sh;
        pb <- st6;
        pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
        pb <- szg;
        pa <@ Secp256k1_point_pub.M.fp_mul_pub_fn (pa, pb);
        sh <- pa;
        j <- 0;
        while ((j < 4)) {
          qtbl.[(64 + j)] <- sh.[j];
          j <- (j + 1);
        }
      } else {
      }
    }
    return (qtbl, ok);
  }
}.

lemma pub_build_q_globalz_8_equiv :
  equiv [ Secp256k1_point_pub.M.pub_build_q_globalz_8 ~ RefCoZ.build : ={arg} ==> ={res} ].
proof.
  by proc; inline RefCoZ.fwd_step RefCoZ.bwd_step; sim.
qed.

(* ============================================================================ *)
(* 2. Losslessness of RefCoZ & pub_build_q_globalz_8                            *)
(* ============================================================================ *)

lemma fwd_step_ll : islossless RefCoZ.fwd_step.
proof.
  proc; seq 5 : true => //; first by wp; call pub_coz_fwd_step_ll; wp; skip.
  if; [| by wp; skip].
  seq 2 : true => //.
  - seq 1 : true => //; first by wp; skip.
    if; [by wp; while true (4 - j); [move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()] | by wp; skip].
  - wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
qed.

lemma bwd_step_ll : islossless RefCoZ.bwd_step.
proof.
  proc; seq 35 : true => //.
  - while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    by wp; skip => />; smt().
  - wp; if; [| by wp; skip].
    by wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
qed.

local lemma coz_fwd_true : hoare [ Secp256k1_point_pub.M.pub_coz_fwd_step : true ==> true ].
proof. by conseq pub_coz_fwd_step_ll. qed.

local lemma fp_mul_true : hoare [ Secp256k1_point_pub.M.fp_mul_pub_fn : true ==> true ].
proof. by conseq fp_mul_pub_fn_ll. qed.

local lemma fp_sqr_true : hoare [ Secp256k1_point_pub.M.fp_sqr_n_pub : true ==> true ].
proof. by conseq fp_sqr_n_pub_ll. qed.

lemma fwd_step_term_hoare (ii0 : W64.t) :
  hoare [ RefCoZ.fwd_step :
    s_ii = ii0 /\ 1 <= W64.to_uint ii0 < 8 ==>
    W64.to_uint ii0 <= W64.to_uint res.`2 /\
    W64.to_uint res.`2 <= 8 /\
    (res.`6 <> W64.zero => W64.to_uint ii0 < W64.to_uint res.`2 /\ 1 <= W64.to_uint res.`2 < 8)
  ].
proof.
  proc; seq 5 : (s_ii = ii0 /\ 1 <= W64.to_uint ii0 < 8).
  - by wp; call coz_fwd_true; wp; skip.
  - if; [| by wp; skip => &hr [[-> hbd] _]; smt()].
    seq 2 : (s_ii = ii0 /\ ii = ii0 /\ 1 <= W64.to_uint ii0 < 8).
    + seq 1 : (s_ii = ii0 /\ ii = ii0 /\ 1 <= W64.to_uint ii0 < 8); first by wp; skip.
      by if; [while (s_ii = ii0 /\ ii = ii0 /\ 1 <= W64.to_uint ii0 < 8); [wp; skip | wp; skip => />] | skip].
    + wp; while (s_ii = ii0 /\ ii = ii0 /\ 1 <= W64.to_uint ii0 < 8); [by wp; skip |].
      wp; skip => &hr [hsii [-> hbd]]; split => // j0 qtbl0 rzr0 _ _.
      move=> /=; rewrite W64.ultE !W64.to_uintD_small ?W64.to_uint1 1:/# !W64.of_uintK; smt().
qed.

lemma fwd_step_term (ii0 : W64.t) :
  phoare [ RefCoZ.fwd_step :
    s_ii = ii0 /\ 1 <= W64.to_uint ii0 < 8 ==>
    W64.to_uint ii0 <= W64.to_uint res.`2 /\
    W64.to_uint res.`2 <= 8 /\
    (res.`6 <> W64.zero => W64.to_uint ii0 < W64.to_uint res.`2 /\ 1 <= W64.to_uint res.`2 < 8)
  ] = 1%r.
proof. by conseq fwd_step_ll (fwd_step_term_hoare ii0). qed.

lemma bwd_step_term_hoare (kk0 : W64.t) :
  hoare [ RefCoZ.bwd_step :
    s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6 ==>
    res.`7 = res.`6 /\ W64.to_uint res.`7 < W64.to_uint kk0 /\ W64.to_uint res.`7 <= 6
  ].
proof.
  proc; seq 35 : (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6).
  - while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
    wp; call fp_mul_true; wp;
    while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
    wp; call fp_mul_true; wp;
    while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
    wp; call fp_mul_true; wp;
    while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
    wp; call fp_sqr_true; wp;
    while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
    by wp; skip => />.
  - wp; if.
    + wp; call fp_mul_true; wp;
      while (s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6); [by wp; skip |].
      wp; skip => &hr [[hs [hgt hle]] _]; split => // j0 st6_0 _ _ result /=.
      rewrite hs W64.to_uintB; [by rewrite W64.uleE W64.to_uint1; move: hgt; rewrite W64.ultE W64.to_uint0; smt() |].
      by move: hgt; rewrite W64.ultE W64.to_uint0 W64.to_uint1; smt().
    + wp; skip => &hr [[hs [hgt hle]] _] /=.
      rewrite hs W64.to_uintB; [by rewrite W64.uleE W64.to_uint1; move: hgt; rewrite W64.ultE W64.to_uint0; smt() |].
      by move: hgt; rewrite W64.ultE W64.to_uint0 W64.to_uint1; smt().
qed.

lemma bwd_step_term (kk0 : W64.t) :
  phoare [ RefCoZ.bwd_step :
    s_kk = kk0 /\ W64.zero \ult kk0 /\ W64.to_uint kk0 <= 6 ==>
    res.`7 = res.`6 /\ W64.to_uint res.`7 < W64.to_uint kk0 /\ W64.to_uint res.`7 <= 6
  ] = 1%r.
proof. by conseq bwd_step_ll (bwd_step_term_hoare kk0). qed.

lemma build_ll : islossless RefCoZ.build.
proof.
  proc; seq 21 : true => //;
    first by call fp_is_zero_ll; wp;
    while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
  if; [by wp; skip |].
  seq 52 : true => //.
  - while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sub_lazy_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sub_lazy_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sub_lazy_ll; wp; call fp_dbl_lazy_ll; wp;
    while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_mul_pub_fn_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_add_lazy_ll; wp; call fp_half_lazy_ll; wp;
    while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
    by wp; skip => />; smt().
  seq 2 : true 1%r 1%r 0%r _ (s_ii = W64.one) => //; first 2 by wp; skip.
  seq 1 : true 1%r 1%r 0%r _ (upd <> W64.zero => 1 <= W64.to_uint s_ii < 8) => //.
  - by call (fwd_step_term_hoare W64.one); skip => &hr ->; rewrite !W64.to_uint1 //=; smt().
  - by call fwd_step_ll.
  seq 1 : true => //.
  - while (upd <> W64.zero => 1 <= W64.to_uint s_ii < 8)
          ((if upd <> W64.zero then 1 else 0) + (8 - W64.to_uint s_ii)).
    + by move=> z; exlim s_ii => ii0; call (fwd_step_term ii0); skip => /> &hr hinv hcond; smt().
    + by skip => />; smt().
  if; last by wp; skip.
  seq 4 : true 1%r 1%r 0%r _ (s_kk = W64.of_int 6) => //.
  - by wp; while (true); [wp; skip | wp; skip].
  - by wp; while true (4 - j); [move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
  seq 1 : true 1%r 1%r 0%r _ (s_kk = kk /\ W64.to_uint kk <= 6) => //.
  - by call (bwd_step_term_hoare (W64.of_int 6)); skip => &hr ->; rewrite W64.ultE !W64.of_uintK //=; smt().
  - by call bwd_step_ll.
  seq 1 : true => //.
  - while (s_kk = kk /\ W64.to_uint kk <= 6) (W64.to_uint kk).
    + by move=> z; exlim kk => kk0; call (bwd_step_term kk0); skip => /> &hr; smt(W64.ultE W64.to_uint0).
    + by skip => />; smt(W64.ultE W64.to_uint0 W64.to_uint_cmp).
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
  wp; call fp_mul_pub_fn_ll; wp; call fp_mul_pub_fn_ll; wp;
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
  wp; call fp_mul_pub_fn_ll; wp;
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
  wp; call fp_mul_pub_fn_ll; wp;
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |].
  by wp; skip => />; smt().
qed.

lemma pub_build_q_globalz_8_ll :
  islossless Secp256k1_point_pub.M.pub_build_q_globalz_8.
proof.
  bypr => &m _; have h1 : Pr[RefCoZ.build(qtbl{m}, q0{m}) @ &m : true] = 1%r by byphoare build_ll.
  have -> : Pr[Secp256k1_point_pub.M.pub_build_q_globalz_8(qtbl{m}, q0{m}) @ &m : true] =
             Pr[RefCoZ.build(qtbl{m}, q0{m}) @ &m : true]
    by byequiv pub_build_q_globalz_8_equiv.
  exact h1.
qed.

(* ============================================================================ *)
(* 3. Hoare Proofs for RefCoZ.fwd_step & RefCoZ.bwd_step                        *)
(* ============================================================================ *)

lemma qtbl_set4_eq (q : W64.t Array68.t) (off : int) (v : W64.t Array4.t) (i : int) :
  0 <= off <= 64 => 0 <= i < 68 =>
  q.[off <- v.[0]].[off + 1 <- v.[1]].[off + 2 <- v.[2]].[off + 3 <- v.[3]].[i] =
  if off <= i < off + 4 then v.[i - off] else q.[i].
proof. by move=> hoff hi; rewrite !Array68.get_setE //=; smt(). qed.

lemma fwd_step_hoare (Q : K1.pt) (z0 : K1.Fp.zmod) (ii0 : int)
                           (coz0 : W64.t Array28.t) (qtbl0 : W64.t Array68.t)
                           (rzr0 : W64.t Array32.t) :
  hoare [ RefCoZ.fwd_step :
    coz = coz0 /\ s_ii = W64.of_int ii0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
    K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
    coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0
    ==>
    res.`5 = W64.one /\
    res.`2 = W64.of_int (ii0 + 1) /\
    coz_fwd_inv Q z0 (ii0 + 1) res.`1 res.`3 res.`4 /\
    (res.`6 <> W64.zero <=> ii0 + 1 < 8)
  ].
proof.
  proc.
  seq 3 : (pcoz = coz0 /\ s_ii = W64.of_int ii0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
           upd = (if ii0 < 7 then W64.one else W64.zero) /\
           K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
           coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0).
  - wp; skip => &hr [-> [-> [-> [-> [hQ [hQnz [hii hinv]]]]]]].
    rewrite W64.ultE !W64.of_uintK; smt().
  pose upd0 := (if ii0 < 7 then W64.one else W64.zero).
  seq 1 : (s_ii = W64.of_int ii0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
           K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
           coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0 /\
           ok = W64.one /\
           arr28_fp coz0 2 <> arr28_fp coz0 0 /\
           arr28_fp pcoz 4 = arr28_fp coz0 2 - arr28_fp coz0 0 /\
           arr28_fp coz0 2 - arr28_fp coz0 0 <> K1.Fp.zero /\
           k1_jac_to_pt (arr28_fp pcoz 5) (arr28_fp pcoz 6)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_mul (2 * ii0 - 1) Q /\
           k1_jac_to_pt (arr28_fp pcoz 0) (arr28_fp pcoz 1)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_add (K1.ec_mul (2 * ii0 - 1) Q) (K1.ec_mul 2 Q) /\
           (ii0 < 7 =>
             k1_jac_to_pt (arr28_fp pcoz 2) (arr28_fp pcoz 3)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_mul 2 Q)).
  - call (pub_coz_fwd_step_fp_hoare coz0 upd0 (z_at z0 rzr0 (ii0 - 1))).
    skip => &hr [-> [-> [-> [-> [-> [hQ [hQnz [hii hinv]]]]]]]].
    have [hbd [hz0 [hrnz [hP [hD _]]]]] := hinv.
    have hzcur : z_at z0 rzr0 (ii0 - 1) <> K1.Fp.zero
      by apply z_at_neq0 => // k hk; apply hrnz; clear hrnz hP hD; smt().
    have hP_val : k1_jac_to_pt (arr28_fp coz0 0) (arr28_fp coz0 1) (z_at z0 rzr0 (ii0 - 1)) =
                  K1.ec_mul (2 * ii0 - 1) Q by exact hP.
    have hD_val : k1_jac_to_pt (arr28_fp coz0 2) (arr28_fp coz0 3) (z_at z0 rzr0 (ii0 - 1)) =
                  K1.ec_mul 2 Q by apply hD; clear hrnz hP hD; smt().
    have honP : K1.on_curve (k1_jac_to_pt (arr28_fp coz0 0) (arr28_fp coz0 1) (z_at z0 rzr0 (ii0 - 1)))
      by rewrite hP_val; exact (K1.ec_mul_on_curve _ Q hQ).
    have honD : K1.on_curve (k1_jac_to_pt (arr28_fp coz0 2) (arr28_fp coz0 3) (z_at z0 rzr0 (ii0 - 1)))
      by rewrite hD_val; exact (K1.ec_mul_on_curve _ Q hQ).
    have hne : arr28_fp coz0 2 <> arr28_fp coz0 0
      by exact (coz_fwd_dx_neq_px Q z0 ii0 coz0 qtbl0 rzr0 hQ hQnz hii hinv).
    split; [by do !split | move=> _ [pcoz1 ok1] [heq_none hok]].
    have [hok_eq [h4 [hdiff [hzh [h56 [h01 h23]]]]]] := hok hne.
    move: hok_eq h4 h56 h01 h23 => /= hok_eq h4 h56 h01 h23.
    rewrite hok_eq.
    split; [exact hQ | split; [exact hQnz | split; [exact hii | split; [exact hinv |
    split; [by [] | split; [exact hne | split; [exact h4 | split; [exact hdiff |
    split; [by rewrite h56 hP_val | split; [by rewrite h01 hP_val hD_val |]]]]]]]]]].
    move=> hlt; have hupd : upd0 <> W64.zero
      by rewrite /upd0 ifT 1:hlt W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    by rewrite (h23 hupd) hD_val.
  seq 1 : (coz = pcoz /\ s_ii = W64.of_int ii0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
           K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
           coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0 /\
           ok = W64.one /\
           arr28_fp coz0 2 <> arr28_fp coz0 0 /\
           arr28_fp coz 4 = arr28_fp coz0 2 - arr28_fp coz0 0 /\
           arr28_fp coz0 2 - arr28_fp coz0 0 <> K1.Fp.zero /\
           k1_jac_to_pt (arr28_fp coz 5) (arr28_fp coz 6)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_mul (2 * ii0 - 1) Q /\
           k1_jac_to_pt (arr28_fp coz 0) (arr28_fp coz 1)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_add (K1.ec_mul (2 * ii0 - 1) Q) (K1.ec_mul 2 Q) /\
           (ii0 < 7 =>
             k1_jac_to_pt (arr28_fp coz 2) (arr28_fp coz 3)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_mul 2 Q)); first by wp; skip => />.
  if; [| by wp; skip => &hr [[_ [_ [_ [_ [_ [_ [_ [_ [hok _]]]]]]]]] hneg]; move: hneg; rewrite hok W64.to_uint_eq W64.to_uint1 W64.to_uint0].
  exlim coz => coz1.
  seq 2 : (coz = coz1 /\ s_ii = W64.of_int ii0 /\ ii = W64.of_int ii0 /\
           rzr = rzr0 /\ ok = W64.one /\
           K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
           coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0 /\
           arr28_fp coz0 2 <> arr28_fp coz0 0 /\
           arr28_fp coz1 4 = arr28_fp coz0 2 - arr28_fp coz0 0 /\
           arr28_fp coz0 2 - arr28_fp coz0 0 <> K1.Fp.zero /\
           k1_jac_to_pt (arr28_fp coz1 5) (arr28_fp coz1 6)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_mul (2 * ii0 - 1) Q /\
           k1_jac_to_pt (arr28_fp coz1 0) (arr28_fp coz1 1)
             (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
             K1.ec_add (K1.ec_mul (2 * ii0 - 1) Q) (K1.ec_mul 2 Q) /\
           (ii0 < 7 =>
             k1_jac_to_pt (arr28_fp coz1 2) (arr28_fp coz1 3)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_mul 2 Q) /\
           (ii0 = 1 => qtbl_x qtbl 0 = arr28_fp coz1 5 /\ qtbl_y qtbl 0 = arr28_fp coz1 6) /\
           (ii0 <> 1 => qtbl = qtbl0)).
  - seq 1 : (coz = coz1 /\ s_ii = W64.of_int ii0 /\ ii = W64.of_int ii0 /\
             qtbl = qtbl0 /\ rzr = rzr0 /\ ok = W64.one /\
             K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
             coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0 /\
             arr28_fp coz0 2 <> arr28_fp coz0 0 /\
             arr28_fp coz1 4 = arr28_fp coz0 2 - arr28_fp coz0 0 /\
             arr28_fp coz0 2 - arr28_fp coz0 0 <> K1.Fp.zero /\
             k1_jac_to_pt (arr28_fp coz1 5) (arr28_fp coz1 6)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_mul (2 * ii0 - 1) Q /\
             k1_jac_to_pt (arr28_fp coz1 0) (arr28_fp coz1 1)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_add (K1.ec_mul (2 * ii0 - 1) Q) (K1.ec_mul 2 Q) /\
             (ii0 < 7 =>
               k1_jac_to_pt (arr28_fp coz1 2) (arr28_fp coz1 3)
                 (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
                 K1.ec_mul 2 Q)); first by wp; skip => />.
    if.
    + wp; rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [[-> [-> [-> [-> [-> [-> [hQ [hQnz [hii [hinv [hne [h4 [hdiff [h56 [h01 h23]]]]]]]]]]]]]]] heq1b].
      have hii1v : ii0 = 1 by have := congr1 W64.to_uint (W64.of_int ii0) W64.one heq1b; rewrite W64.of_uintK W64.to_uint1; smt().
      pose qtbl1 :=
        qtbl0.[0 <- coz1.[20]].[32 <- coz1.[24]]
             .[1 <- coz1.[21]].[33 <- coz1.[25]]
             .[2 <- coz1.[22]].[34 <- coz1.[26]]
             .[3 <- coz1.[23]].[35 <- coz1.[27]].
      have hxy0 : qtbl_x qtbl1 0 = arr28_fp coz1 5 /\ qtbl_y qtbl1 0 = arr28_fp coz1 6.
      - split;
          [rewrite /qtbl_x /arr28_fp | rewrite /qtbl_y /arr28_fp];
          congr; apply Array4.ext_eq => k hk;
          rewrite /qtbl_s /qtbl1 /arr28_s !Array4.initiE //= !Array68.get_setE //=; smt().
      have hqt_oth : ii0 <> 1 => qtbl1 = qtbl0 by move=> hne1; clear -hii1v hne1; smt().
      by do ?(split; first by []).
    + wp; skip => &hr [[-> [-> [-> [-> [-> [-> [hQ [hQnz [hii [hinv [hne [h4 [hdiff [h56 [h01 h23]]]]]]]]]]]]]]] hne1].
      have hnei : ii0 <> 1 by move: hne1; apply contra => ->; rewrite W64.to_uint_eq !W64.of_uintK ?W64.to_uint1.
      have hqt_1 : ii0 = 1 => qtbl_x qtbl0 0 = arr28_fp coz1 5 /\ qtbl_y qtbl0 0 = arr28_fp coz1 6
        by move=> heq1; clear -hnei heq1; smt().
      by do ?(split; first by []).
  - seq 2 : (coz = coz1 /\ s_ii = W64.of_int ii0 /\ ii = W64.of_int ii0 /\
             idx = ((W64.of_int ii0) `<<` (W8.of_int 2)) /\
             rzr = rzr0 /\ ok = W64.one /\
             K1.on_curve Q /\ Q <> ECInf /\ 1 <= ii0 <= 7 /\
             coz_fwd_inv Q z0 ii0 coz0 qtbl0 rzr0 /\
             arr28_fp coz0 2 <> arr28_fp coz0 0 /\
             arr28_fp coz1 4 = arr28_fp coz0 2 - arr28_fp coz0 0 /\
             arr28_fp coz0 2 - arr28_fp coz0 0 <> K1.Fp.zero /\
             k1_jac_to_pt (arr28_fp coz1 5) (arr28_fp coz1 6)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_mul (2 * ii0 - 1) Q /\
             k1_jac_to_pt (arr28_fp coz1 0) (arr28_fp coz1 1)
               (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
               K1.ec_add (K1.ec_mul (2 * ii0 - 1) Q) (K1.ec_mul 2 Q) /\
             (ii0 < 7 =>
               k1_jac_to_pt (arr28_fp coz1 2) (arr28_fp coz1 3)
                 (z_at z0 rzr0 (ii0 - 1) * (arr28_fp coz0 2 - arr28_fp coz0 0)) =
                 K1.ec_mul 2 Q) /\
             (ii0 = 1 => qtbl_x qtbl 0 = arr28_fp coz1 5 /\ qtbl_y qtbl 0 = arr28_fp coz1 6) /\
             (ii0 <> 1 => qtbl = qtbl0)); first by wp; skip => />.
    seq 2 : (coz = coz1 /\ s_ii = W64.of_int ii0 /\ ii = W64.of_int ii0 /\
             ok = W64.one /\ coz_fwd_inv Q z0 (ii0 + 1) coz1 qtbl rzr).
    + rcondt 2; [by wp; skip |]; rcondt 6; [by wp; skip |];
        rcondt 10; [by wp; skip |]; rcondt 14; [by wp; skip |];
        rcondf 18; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [-> [-> [hQ [hQnz [hii [hinv [hne [h4 [hdiff [h56 [h01 [h23 [hq1 hqn]]]]]]]]]]]]]]]]].
      have hiibd : 0 <= ii0 < 8 by smt().
      rewrite !(w64_shl2_add ii0 0) 1:hiibd //= !(w64_shl2_add ii0 1) 1:hiibd //=
              !(w64_shl2_add ii0 2) 1:hiibd //= !(w64_shl2_add ii0 3) 1:hiibd //=
              !(w64_shl2_32_add ii0 0) 1:hiibd //= !(w64_shl2_32_add ii0 1) 1:hiibd //=
              !(w64_shl2_32_add ii0 2) 1:hiibd //= !(w64_shl2_32_add ii0 3) 1:hiibd //=.
      pose qtbl1 :=
        qtbl{hr}.[4 * ii0 <- coz1.[0]].[4 * (8 + ii0) <- coz1.[4]]
                .[4 * ii0 + 1 <- coz1.[1]].[4 * (8 + ii0) + 1 <- coz1.[5]]
                .[4 * ii0 + 2 <- coz1.[2]].[4 * (8 + ii0) + 2 <- coz1.[6]]
                .[4 * ii0 + 3 <- coz1.[3]].[4 * (8 + ii0) + 3 <- coz1.[7]].
      pose rzr1 :=
        rzr0.[4 * ii0 <- coz1.[16]].[4 * ii0 + 1 <- coz1.[17]]
            .[4 * ii0 + 2 <- coz1.[18]].[4 * ii0 + 3 <- coz1.[19]].
      have hqold : forall t, (forall k, 0 <= k < 4 => t <> 4 * ii0 + k /\ t <> 4 * (8 + ii0) + k) => qtbl1.[t] = qtbl{hr}.[t]
        by move=> t ht; rewrite /qtbl1 !Array68.get_setE //=; clear -hiibd ht; smt().
      have hrold : forall t, (forall k, 0 <= k < 4 => t <> 4 * ii0 + k) => rzr1.[t] = rzr0.[t]
        by move=> t ht; rewrite /rzr1 !Array32.get_setE //=; clear -hiibd ht; smt().
      have hqxii : qtbl_x qtbl1 ii0 = arr28_fp coz1 0
        by rewrite /qtbl_x /arr28_fp; apply qtbl_s_set_eq => k hk; rewrite /qtbl1 /arr28_s Array4.initiE //= !Array68.get_setE //=; clear -hiibd hk; smt().
      have hqyii : qtbl_y qtbl1 ii0 = arr28_fp coz1 1
        by rewrite /qtbl_y /arr28_fp; apply qtbl_s_set_eq => k hk; rewrite /qtbl1 /arr28_s Array4.initiE //= !Array68.get_setE //=; clear -hiibd hk; smt().
      have hrii : rzr_fp rzr1 ii0 = arr28_fp coz1 4
        by rewrite /arr28_fp; apply rzr_s_set_eq => k hk; rewrite /rzr1 /arr28_s Array4.initiE //= !Array32.get_setE //=; clear -hiibd hk; smt().
      have hro : forall k, 1 <= k < ii0 => rzr_fp rzr1 k = rzr_fp rzr0 k
        by move=> k hk; rewrite /rzr_fp; congr; apply Array4.ext_eq => m hm; rewrite /rzr_s !Array4.initiE //=; apply hrold; clear -hiibd hk hm; smt().
      have hqo : forall k, 1 <= k < ii0 => qtbl_x qtbl1 k = qtbl_x qtbl0 k /\ qtbl_y qtbl1 k = qtbl_y qtbl0 k.
      - move=> k hk; have hne1 : ii0 <> 1 by clear -hk; smt().
        have hpre := hqn hne1; rewrite -!hpre; split; [apply qtbl_x_slot_eq | apply qtbl_y_slot_eq] => m hm; apply hqold; clear -hiibd hk hm; smt().
      have hq01 : ii0 = 1 => qtbl_x qtbl1 0 = arr28_fp coz1 5 /\ qtbl_y qtbl1 0 = arr28_fp coz1 6.
      - move=> heq1; have [hx0 hy0] := hq1 heq1; split; [rewrite -hx0; apply qtbl_x_slot_eq | rewrite -hy0; apply qtbl_y_slot_eq] => m hm; apply hqold; clear -heq1 hm; smt().
      have hq0gt : ii0 <> 1 => qtbl_x qtbl1 0 = qtbl_x qtbl0 0 /\ qtbl_y qtbl1 0 = qtbl_y qtbl0 0.
      - move=> hne1; have hpre := hqn hne1; rewrite -!hpre; split; [apply qtbl_x_slot_eq | apply qtbl_y_slot_eq] => m hm; apply hqold; clear -hiibd hii hm; smt().
      have hinv1 : coz_fwd_inv Q z0 (ii0 + 1) coz1 qtbl1 rzr1
        by exact (coz_fwd_step_inv Q z0 ii0 coz0 coz1 qtbl0 qtbl1 rzr0 rzr1 hQ hQnz hii hinv hne h4 hdiff h56 h01 h23 hro hrii hqo hqxii hqyii hq01 hq0gt).
      exact hinv1.
    + seq 2 : (coz = coz1 /\ ii = W64.of_int (ii0 + 1) /\ s_ii = W64.of_int (ii0 + 1) /\
               ok = W64.one /\ coz_fwd_inv Q z0 (ii0 + 1) coz1 qtbl rzr).
      * wp; skip => &hr /= [-> [_ [-> [-> hinv]]]].
        have hii_inc : W64.of_int ii0 + W64.one = W64.of_int (ii0 + 1)
          by rewrite W64.to_uint_eq W64.to_uintD_small ?W64.to_uint1 !W64.of_uintK W64_mod /W; clear -hinv; smt().
        by rewrite hii_inc; do ?(split; first by []); try exact hinv.
      * have h10 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
        by if; wp; skip => &hr /= [[-> [-> [-> [-> hinv]]]] hlt];
          have [hbd _] := hinv; rewrite W64.ultE !W64.of_uintK W64_mod /W in hlt;
          do ?(split; first by []); clear -hbd hlt h10; smt().
qed.

lemma bwd_step_hoare (Q : K1.pt) (z0 : K1.Fp.zmod) (kk0 : int)
                           (sh0 sz20 sz30 : W64.t Array4.t)
                           (qtbl0 : W64.t Array68.t) (rzr0 : W64.t Array32.t) :
  hoare [ RefCoZ.bwd_step :
    sh = sh0 /\ s_kk = W64.of_int kk0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
    1 <= kk0 <= 6 /\
    coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0
    ==>
    res.`6 = W64.of_int (kk0 - 1) /\
    res.`7 = res.`6 /\
    coz_bwd_inv Q z0 (kk0 - 1) res.`1 res.`2 res.`3 res.`8 rzr0
  ].
proof.
  proc.
  seq 6 : (sh = sh0 /\ s_kk = W64.of_int kk0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
           1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
           arr4_fp sz2 = arr4_fp sh0 * arr4_fp sh0).
  - wp; ecall (fp_sqr_n_pub_1_fp_hoare pa).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [hkk hinv]]]]].
    by rewrite !arr4_set4 => res0 ->; do ?(split; first by []).
  exlim sz2 => sz2_1.
  seq 6 : (sh = sh0 /\ sz2 = sz2_1 /\ s_kk = W64.of_int kk0 /\ qtbl = qtbl0 /\ rzr = rzr0 /\
           1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
           arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
           arr4_fp sz3 = arr4_fp sz2_1 * arr4_fp sh0).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [-> [hkk [hinv hsz2]]]]]]].
    by rewrite !arr4_set4 => res0 ->; do ?(split; first by []).
  exlim sz3 => sz3_1.
  seq 9 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\
           qtbl = qtbl0 /\ rzr = rzr0 /\
           1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
           arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
           arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0 /\
           arr4_fp stmp = qtbl_x qtbl0 kk0 * arr4_fp sz2_1).
  - seq 3 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\
             idx = ((W64.of_int kk0) `<<` (W8.of_int 2)) /\
             qtbl = qtbl0 /\ rzr = rzr0 /\
             1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
             arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
             arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0); first by wp; skip => />.
    wp; ecall (fp_mul_pub_fn_fp_hoare (qtbl_s qtbl0 kk0) sz2_1).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [-> [-> [-> [hkk [hinv [hsz2 hsz3]]]]]]]]]].
    have hkk8 : 0 <= kk0 < 8 by smt().
    rewrite !(w64_shl2_add kk0 0) 1:hkk8 //= !(w64_shl2_add kk0 1) 1:hkk8 //=
            !(w64_shl2_add kk0 2) 1:hkk8 //= !(w64_shl2_add kk0 3) 1:hkk8 //=.
    split; [by apply Array4.ext_eq => i hi; rewrite /qtbl_s Array4.initiE //= !Array4.get_setE //=; clear -hkk8 hi; smt() |].
    by move=> _ res0 ->; rewrite /qtbl_x; do ?(split; first by []).
  exlim stmp => stmp_x.
  seq 9 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\
           rzr = rzr0 /\
           1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
           arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
           arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0 /\
           qtbl_x qtbl kk0 = qtbl_x qtbl0 kk0 * arr4_fp sz2_1 /\
           arr4_fp stmp = qtbl_y qtbl0 kk0 * arr4_fp sz3_1 /\
           (forall t, 0 <= t < 68 => (t < 4 * kk0 \/ 4 * kk0 + 4 <= t) => qtbl.[t] = qtbl0.[t])).
  - seq 3 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\
             idx = ((W64.of_int kk0) `<<` (W8.of_int 2)) /\
             qtbl = qtbl0 /\ rzr = rzr0 /\
             1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
             arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
             arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0 /\
             stmp = stmp_x /\
             arr4_fp stmp_x = qtbl_x qtbl0 kk0 * arr4_fp sz2_1); first by wp; skip => />.
    wp; ecall (fp_mul_pub_fn_fp_hoare (qtbl_s qtbl0 (8 + kk0)) sz3_1).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [-> [-> [-> [hkk [hinv [hsz2 [hsz3 [-> hstx]]]]]]]]]]]].
    have hkk8 : 0 <= kk0 < 8 by smt().
    rewrite !(w64_shl2_add kk0 0) 1:hkk8 //= !(w64_shl2_add kk0 1) 1:hkk8 //=
            !(w64_shl2_add kk0 2) 1:hkk8 //= !(w64_shl2_add kk0 3) 1:hkk8 //=
            !(w64_shl2_32_add kk0 0) 1:hkk8 //= !(w64_shl2_32_add kk0 1) 1:hkk8 //=
            !(w64_shl2_32_add kk0 2) 1:hkk8 //= !(w64_shl2_32_add kk0 3) 1:hkk8 //=.
    split; [by apply Array4.ext_eq => i hi; rewrite /qtbl_s Array4.initiE //= !Array4.get_setE //= !Array68.get_setE //=; clear -hkk8 hi; smt() |].
    move=> _ res0 ->.
      have hqx1 : qtbl_x qtbl0.[4 * kk0 <- stmp_x.[0]].[4 * kk0 + 1 <- stmp_x.[1]].[4 * kk0 + 2 <- stmp_x.[2]].[4 * kk0 + 3 <- stmp_x.[3]] kk0 = qtbl_x qtbl0 kk0 * arr4_fp sz2_1
        by rewrite -hstx /qtbl_x; apply qtbl_s_set_eq => i hi; rewrite !Array68.get_setE //=; clear -hkk8 hi; smt().
      have hfrm1 : forall t, 0 <= t < 68 => (t < 4 * kk0 \/ 4 * kk0 + 4 <= t) =>
                   qtbl0.[4 * kk0 <- stmp_x.[0]].[4 * kk0 + 1 <- stmp_x.[1]].[4 * kk0 + 2 <- stmp_x.[2]].[4 * kk0 + 3 <- stmp_x.[3]].[t] = qtbl0.[t]
        by move=> t ht hout; rewrite !Array68.get_setE //=; clear -hkk8 ht hout; smt().
      by do ?(split; first by []).
  exlim stmp => stmp_y.
  seq 5 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\ kk = W64.of_int kk0 /\
           rzr = rzr0 /\ idx = ((W64.of_int kk0) `<<` (W8.of_int 2)) /\
           1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
           arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
           arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0 /\
           qtbl_x qtbl kk0 = qtbl_x qtbl0 kk0 * arr4_fp sz2_1 /\
           qtbl_y qtbl kk0 = qtbl_y qtbl0 kk0 * arr4_fp sz3_1 /\
           (forall k, 0 <= k < 8 => k <> kk0 => qtbl_x qtbl k = qtbl_x qtbl0 k /\ qtbl_y qtbl k = qtbl_y qtbl0 k)).
  - seq 3 : (sh = sh0 /\ sz2 = sz2_1 /\ sz3 = sz3_1 /\ s_kk = W64.of_int kk0 /\ kk = W64.of_int kk0 /\
             rzr = rzr0 /\ idx = ((W64.of_int kk0) `<<` (W8.of_int 2)) /\
             1 <= kk0 <= 6 /\ coz_bwd_inv Q z0 kk0 sh0 sz20 sz30 qtbl0 rzr0 /\
             arr4_fp sz2_1 = arr4_fp sh0 * arr4_fp sh0 /\
             arr4_fp sz3_1 = arr4_fp sz2_1 * arr4_fp sh0 /\
             qtbl_x qtbl kk0 = qtbl_x qtbl0 kk0 * arr4_fp sz2_1 /\
             arr4_fp stmp_y = qtbl_y qtbl0 kk0 * arr4_fp sz3_1 /\
             stmp = stmp_y /\
             (forall t, 0 <= t < 68 => (t < 4 * kk0 \/ 4 * kk0 + 4 <= t) => qtbl.[t] = qtbl0.[t])); first by wp; skip => />.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> [-> [-> [-> [-> [hkk [hinv [hsz2 [hsz3 [hqx [hsty [-> hqold]]]]]]]]]]]]]].
    have hkk8 : 0 <= kk0 < 8 by smt().
    have hoff : 0 <= 4 * (8 + kk0) <= 64 by smt().
    rewrite !(w64_shl2_32_add kk0 0) 1:hkk8 //= !(w64_shl2_32_add kk0 1) 1:hkk8 //=
            !(w64_shl2_32_add kk0 2) 1:hkk8 //= !(w64_shl2_32_add kk0 3) 1:hkk8 //=.
    pose q2 := qtbl{hr}.[4 * (8 + kk0) <- stmp_y.[0]].[4 * (8 + kk0) + 1 <- stmp_y.[1]]
                       .[4 * (8 + kk0) + 2 <- stmp_y.[2]].[4 * (8 + kk0) + 3 <- stmp_y.[3]].
    have hqx2 : qtbl_x q2 kk0 = qtbl_x qtbl0 kk0 * arr4_fp sz2_1.
    + rewrite -hqx; apply qtbl_x_slot_eq => i hi.
      by rewrite /q2 (qtbl_set4_eq qtbl{hr} (4 * (8 + kk0)) stmp_y (4 * kk0 + i)) //; [clear -hkk hi; smt() | rewrite ifF; clear -hkk hi; smt()].
    have hqy2 : qtbl_y q2 kk0 = qtbl_y qtbl0 kk0 * arr4_fp sz3_1.
    + rewrite -hsty /qtbl_y; apply qtbl_s_set_eq => i hi.
      by rewrite /q2 (qtbl_set4_eq qtbl{hr} (4 * (8 + kk0)) stmp_y (4 * (8 + kk0) + i)) //; [clear -hkk hi; smt() | rewrite ifT 1:/#; have -> : 4 * (8 + kk0) + i - 4 * (8 + kk0) = i by ring].
    have hoth2 : forall k, 0 <= k < 8 => k <> kk0 => qtbl_x q2 k = qtbl_x qtbl0 k /\ qtbl_y q2 k = qtbl_y qtbl0 k.
    + move=> k hk hne; split.
      * apply qtbl_x_slot_eq => m hm; rewrite /q2 (qtbl_set4_eq qtbl{hr} (4 * (8 + kk0)) stmp_y (4 * k + m)) //; [clear -hkk hk hm; smt() | rewrite ifF 1:/#; apply hqold; clear -hk hne hm; smt()].
      * apply qtbl_y_slot_eq => m hm; rewrite /q2 (qtbl_set4_eq qtbl{hr} (4 * (8 + kk0)) stmp_y (4 * (8 + k) + m)) //; [clear -hkk hk hm; smt() | rewrite ifF 1:/#; apply hqold; clear -hkk hk hne hm; smt()].
    by do ?(split; first by []); try (split; [exact hqx2 | split; [exact hqy2 | exact hoth2]]); try exact hoth2.
  - wp; if.
    + wp; ecall (fp_mul_pub_fn_fp_hoare sh0 (rzr_s rzr0 kk0)).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [[-> [-> [-> [-> [-> [-> [-> [hkk [hinv [hsz2 [hsz3 [hqx [hqy hoth]]]]]]]]]]]]] hcond].
      have hgt : 1 < kk0 by move: hcond; rewrite W64.ultE !W64.of_uintK W64_mod /W; smt().
      have hkk8 : 0 <= kk0 < 8 by clear -hkk; smt().
      rewrite !(w64_shl2_add kk0 0) 1:hkk8 //= !(w64_shl2_add kk0 1) 1:hkk8 //=
              !(w64_shl2_add kk0 2) 1:hkk8 //= !(w64_shl2_add kk0 3) 1:hkk8 //=.
      split; [by apply Array4.ext_eq => i hi; rewrite /rzr_s Array4.initiE //= !Array4.get_setE //=; clear -hkk8 hi; smt() |].
      move=> _ sh1 hsh1.
      apply (coz_bwd_step_inv Q z0 kk0 sh0 sz20 sz30 sh1 sz2_1 sz3_1 qtbl0 qtbl{hr} rzr0 hkk hinv hsz2 hsz3 hqx hqy hoth);
        [move=> _; by rewrite hsh1 /rzr_fp | move=> hbad; clear -hgt hbad; smt()].
    + wp; skip => &hr /= [[-> [-> [-> [-> [hkk_eq [_ [_ [hkk [hinv [hsz2 [hsz3 [hqx [hqy hoth]]]]]]]]]]]]] hcond].
      have hk1 : kk0 = 1 by move: hcond; rewrite hkk_eq W64.ultE W64.to_uint1 W64.of_uintK W64_mod /W; clear -hkk; smt().
      have heqkm1 : W64.of_int kk0 - W64.one = W64.of_int (kk0 - 1)
        by rewrite W64.to_uint_eq W64.to_uintB; [rewrite W64.uleE !W64.of_uintK W64_mod /W; clear -hkk; smt() | rewrite !W64.of_uintK W64_mod /W; clear -hkk; smt()].
      rewrite ?heqkm1; do ?(split; first by []).
      apply (coz_bwd_step_inv Q z0 kk0 sh0 sz20 sz30 sh0 sz2_1 sz3_1 qtbl0 qtbl{hr} rzr0 hkk hinv hsz2 hsz3 hqx hqy hoth);
        [move=> hbad; clear -hk1 hbad; smt() | by []].
qed.
end section K1PubM2c2.

section K1PubM2c2b.

local lemma build_hoare_let (qtbl0 : W64.t Array68.t) (q_in : W64.t Array8.t) :
  let Q = ECAff (arr8_x q_in) (arr8_y q_in) in
  hoare [ RefCoZ.build :
    qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q
    ==>
    res.`2 = W64.one /\
    qtbl_zg res.`1 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x res.`1 k) (qtbl_y res.`1 k) (qtbl_zg res.`1) = K1.ec_mul (2 * k + 1) Q)
  ].
proof.
  move=> Q.
  pose qx := arr8_x q_in; pose qy := arr8_y q_in.
  proc.
  seq 18 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q); first by wp; skip.
  seq 3 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\
           (hz = W64.zero <=> qy = K1.Fp.zero)).
  - ecall (fp_is_zero_fp_hoare a0).
    rcondt 2; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 10; [by wp; skip |]; rcondt 14; [by wp; skip |];
      rcondf 18; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ.
    have -> : a0{hr}.[0 <- q_in.[4]].[1 <- q_in.[5]].[2 <- q_in.[6]].[3 <- q_in.[7]] = arr8_hi q_in.
    + by apply Array4.ext_eq => i hi; rewrite /arr8_hi Array4.initiE //= !Array4.get_setE //=; smt().
    move=> res0 hres0.
    by do 5!(split; first by []); rewrite /qy /arr8_y; exact hres0.
  if.
  - wp; skip => &hr [#] _ _ hQ _ _ hiff hz0.
    have hy0 : qy = K1.Fp.zero by move: hiff => [h _]; exact (h hz0).
    by move: (K1.aff_y_neq0 qx qy hQ); rewrite hy0.
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           arr4_fp stmp = qx * qx).
  - wp; ecall (fp_sqr_n_pub_1_fp_hoare pa).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy _ _.
    by rewrite !arr4_set4 => res0 ->; rewrite hsqx hsqy; do ?(split; first by []).
  seq 3 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           arr4_fp a1 = qx * qx /\ K1.f2 * arr4_fp b1 = qx * qx).
  - ecall (fp_half_lazy_fp_hoare b1).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy hszg hstmp.
    by rewrite !arr4_set4 => res0 ->; rewrite hstmp; do ?(split; first by []).
  seq 1 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           K1.f2 * arr4_fp a1 = K1.f3 * qx * qx).
  - ecall (fp_add_lazy_fp_hoare a1 b1).
    skip => &hr /= [#] -> -> hQ hsqx hsqy hszg ha1 hb1 res0 ->.
    do ?(split; first by []).
    have h3 : K1.f3 = K1.f2 + K1.Fp.one by rewrite /K1.f3 /K1.f2 -k1_inzmod1 -K1.Fp.inzmodD.
    have hmul : K1.f2 * (arr4_fp a1{hr} + arr4_fp b1{hr}) = K1.f2 * arr4_fp a1{hr} + K1.f2 * arr4_fp b1{hr} by ring.
    by rewrite hmul ha1 hb1 h3; ring.
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp srr = arr4_fp sh * arr4_fp sh).
  - wp; ecall (fp_sqr_n_pub_1_fp_hoare pa).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy hszg hl.
    by rewrite !arr4_set4 => res0 ->; rewrite hl; do ?(split; first by []).
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp srr = arr4_fp sh * arr4_fp sh /\
           arr4_fp sz2 = qy * qy).
  - wp; ecall (fp_sqr_n_pub_1_fp_hoare pa).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy hszg hl hsrr.
    by rewrite !arr4_set4 => res0 ->; rewrite hsqy; do ?(split; first by []).
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp sqx = qx /\ arr4_fp sqy = qy /\ arr4_fp szg = qy /\
           K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp srr = arr4_fp sh * arr4_fp sh /\
           arr4_fp sz2 = qy * qy /\ arr4_fp ss1 = arr4_fp sz2 * arr4_fp sz2).
  - wp; ecall (fp_sqr_n_pub_1_fp_hoare pa).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy hszg hl hsrr hsz2.
    by rewrite !arr4_set4 => res0 ->; do ?(split; first by []).
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp srr = arr4_fp sh * arr4_fp sh /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr4_fp st6 = qx * (qy * qy)).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hsqx hsqy hszg hl hsrr hsz2 hss1.
    rewrite !arr4_set4 => res0 ->.
    by do ?split; try (by []); try (by rewrite hss1 hsz2); try (by rewrite hsqx hsz2);
       rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
  seq 3 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr4_fp a1 = arr4_fp sh * arr4_fp sh /\
           arr4_fp b1 = K1.f2 * arr4_fp st6).
  - ecall (fp_dbl_lazy_fp_hoare b1).
    rcondt 2; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 10; [by wp; skip |]; rcondt 14; [by wp; skip |];
      rcondf 18; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hszg hl hsrr hss1 hcz1 hst6.
    rewrite !arr4_set4 => res0 ->.
    by do ?split; try (by []); try (by rewrite hsrr);
       try (by rewrite -hcz1 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt());
       rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
  seq 1 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr4_fp a1 = arr4_fp sh * arr4_fp sh - K1.f2 * arr4_fp st6).
  - ecall (fp_sub_lazy_fp_hoare a1 b1).
    skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 ha1 hb1 res0 ->.
    by do ?(split; first by []); rewrite ha1 hb1.
  seq 2 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr28_fp coz 2 = arr4_fp sh * arr4_fp sh - K1.f2 * arr4_fp st6 /\
           arr4_fp b1 = arr28_fp coz 2 /\ arr4_fp a1 = arr4_fp st6).
  - rcondt 2; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 10; [by wp; skip |]; rcondt 14; [by wp; skip |];
      rcondf 18; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 ha1.
    rewrite !arr4_set4.
    have hcz2 : arr28_fp coz{hr}.[8 <- a1{hr}.[0]].[9 <- a1{hr}.[1]].[10 <- a1{hr}.[2]].[11 <- a1{hr}.[3]] 2 =
                arr4_fp a1{hr}
      by rewrite /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
    by do ?split; try (by []); try (by rewrite hcz2 ha1); try (by rewrite hcz2);
       try (by rewrite -hcz1 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt());
       rewrite -hcz0 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt().
  seq 1 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr28_fp coz 2 = arr4_fp sh * arr4_fp sh - K1.f2 * arr4_fp st6 /\
           arr4_fp a1 = arr4_fp st6 - arr28_fp coz 2).
  - ecall (fp_sub_lazy_fp_hoare a1 b1).
    skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 hcz2 hb1 ha1 res0 ->.
    by do ?(split; first by []); rewrite ha1 hb1.
  seq 6 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr28_fp coz 2 = arr4_fp sh * arr4_fp sh - K1.f2 * arr4_fp st6 /\
           arr4_fp stmp = arr4_fp sh * (arr4_fp st6 - arr28_fp coz 2)).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 hcz2 ha1.
    rewrite !arr4_set4 => res0 ->.
    by do ?(split; first by []); rewrite ha1; ring.
  seq 3 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\
           arr4_fp szg = qy /\ K1.f2 * arr4_fp sh = K1.f3 * qx * qx /\
           arr4_fp ss1 = (qy * qy) * (qy * qy) /\
           arr4_fp st6 = qx * (qy * qy) /\
           arr28_fp coz 1 = arr4_fp ss1 /\
           arr28_fp coz 0 = arr4_fp st6 /\
           arr28_fp coz 2 = arr4_fp sh * arr4_fp sh - K1.f2 * arr4_fp st6 /\
           arr4_fp a1 = arr4_fp sh * (arr4_fp st6 - arr28_fp coz 2) - arr4_fp ss1).
  - ecall (fp_sub_lazy_fp_hoare a1 b1).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 hcz2 hst.
    rewrite !arr4_set4 => res0 ->.
    by do ?(split; first by []); rewrite hst.
  seq 4 : (qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve Q /\ Q <> ECInf /\
           arr4_fp szg = qy /\ s_ii = W64.of_int 1 /\
           coz_fwd_inv Q qy 1 coz qtbl rzr).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> hQ hszg hl hss1 hst6 hcz1 hcz0 hcz2 ha1.
    have hQnz : Q <> ECInf by done.
    have [hqy [hq1 hdbl]] := k1_coz_init_fp_spec qx qy (arr4_fp sh{hr}) hQ hl.
    have h0e : arr28_fp coz{hr}.[12 <- a1{hr}.[0]].[13 <- a1{hr}.[1]].[14 <- a1{hr}.[2]].[15 <- a1{hr}.[3]] 0 = qx * (qy * qy).
    + rewrite -hst6 -hcz0 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt().
    have h1e : arr28_fp coz{hr}.[12 <- a1{hr}.[0]].[13 <- a1{hr}.[1]].[14 <- a1{hr}.[2]].[15 <- a1{hr}.[3]] 1 = (qy * qy) * (qy * qy).
    + rewrite -hss1 -hcz1 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt().
    have h2e : arr28_fp coz{hr}.[12 <- a1{hr}.[0]].[13 <- a1{hr}.[1]].[14 <- a1{hr}.[2]].[15 <- a1{hr}.[3]] 2 =
               arr4_fp sh{hr} * arr4_fp sh{hr} - K1.f2 * (qx * (qy * qy)).
    + rewrite -hst6 -hcz2 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s !Array4.initiE //= !Array28.get_setE //=; smt().
    have h3e : arr28_fp coz{hr}.[12 <- a1{hr}.[0]].[13 <- a1{hr}.[1]].[14 <- a1{hr}.[2]].[15 <- a1{hr}.[3]] 3 =
               arr4_fp sh{hr} * (qx * (qy * qy) - (arr4_fp sh{hr} * arr4_fp sh{hr} - K1.f2 * (qx * (qy * qy)))) - (qy * qy) * (qy * qy).
    + rewrite -hst6 -hcz2 -hss1 -ha1 /arr28_fp; congr; apply Array4.ext_eq => i hi; rewrite /arr28_s Array4.initiE //= !Array28.get_setE //=; smt().
    rewrite /coz_fwd_inv /= ?z_at_0 ?h0e ?h1e ?h2e ?h3e.
    by do ?split; try (by []); try (by rewrite K1.ec_mul_1 //; exact hq1);
       try (by rewrite K1.ec_mul_2 //; exact hdbl); move=> k hk; clear -hk; smt().
  seq 1 : (K1.on_curve Q /\ Q <> ECInf /\ arr4_fp szg = qy /\
           ok = W64.one /\ s_ii = W64.of_int 2 /\
           coz_fwd_inv Q qy 2 coz qtbl rzr /\
           (upd <> W64.zero <=> 2 < 8)).
  - ecall (fwd_step_hoare Q qy 1 coz qtbl rzr).
    wp; skip => &hr /= [#] -> _ hQ hQnz hszg -> hinv.
    split; [by rewrite /=; do ?(split; first by []) |].
    by move=> _ res0 [-> [-> [h1 h2]]] /=; do ?(split; first by []); exact h2.
  seq 1 : (K1.on_curve Q /\ Q <> ECInf /\ arr4_fp szg = qy /\
           ok = W64.one /\ s_ii = W64.of_int 8 /\
           coz_fwd_inv Q qy 8 coz qtbl rzr).
  - while (K1.on_curve Q /\ Q <> ECInf /\ arr4_fp szg = qy /\
           ok = W64.one /\ 2 <= W64.to_uint s_ii <= 8 /\
           coz_fwd_inv Q qy (W64.to_uint s_ii) coz qtbl rzr /\
           (upd <> W64.zero <=> W64.to_uint s_ii < 8)).
    + ecall (fwd_step_hoare Q qy (W64.to_uint s_ii) coz qtbl rzr).
      skip => &hr /= [[hQ [hQnz [hszg [hok [hbd [hinv [hiff1 hiff2]]]]]]] hupd].
      have hlt : W64.to_uint s_ii{hr} < 8 by exact (hiff1 hupd).
      split; [do ?(split; first by []); split; [clear -hbd hlt; smt() | exact hinv] |].
      move=> _ res0 [-> [-> [hinv1 hiff_r]]] /=.
      have heq : (W64.to_uint s_ii{hr} + 1) %% W64.modulus = W64.to_uint s_ii{hr} + 1
        by rewrite W64_mod /W; clear -hbd hlt; smt().
      by rewrite W64.of_uintK heq; do ?(split; first by []); split; [clear -hbd hlt; smt() | split; [exact hinv1 | clear -hiff_r; smt()]].
    + skip => &hr /= [hQ [hQnz [hszg [hok [hsii [hinv hupd]]]]]]; split.
      * by rewrite hsii !W64.of_uintK W64_mod /W /=; do ?(split; first by []).
      * move=> c1 o1 q1 r1 i1 u1 hdone [hQ1 [hQnz1 [hszg1 [hok1 [hbd1 [hinv1 hiff_r]]]]]].
        have hi8 : W64.to_uint i1 = 8 by clear -hdone hiff_r hbd1; smt().
        move: hinv1; rewrite hi8 => hinv1.
        by rewrite -(W64.to_uintK i1) hi8 hszg1 hok1; do ?(split; first by []).
  if; last by wp; skip => &hr [[hQ [hQnz [hszg [hok [hsii hinv]]]]] hneg]; move: hneg; rewrite hok W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  exlim rzr => rzr0.
  seq 4 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\
           s_kk = W64.of_int 6 /\ kk = W64.of_int 6 /\
           coz_bwd_inv Q qy 6 sh sz2 sz3 qtbl rzr0).
  - rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] <- hQ hQnz hszg hok hsii hinv _.
    have [hbd [hz0 [hrnz [hP [hD [hq0 hqk]]]]]] := hinv.
    have hsh7 : arr4_fp sh{hr}.[0 <- rzr0.[28]].[1 <- rzr0.[29]].[2 <- rzr0.[30]].[3 <- rzr0.[31]] = rzr_fp rzr0 7.
    + by rewrite /rzr_fp; congr; apply Array4.ext_eq => i hi; rewrite /rzr_s Array4.initiE //= !Array4.get_setE //=; smt().
    by rewrite /coz_bwd_inv /=; do ?split; try (by []); try (by apply hq0; smt());
       try (by move=> k hk; apply hrnz; clear -hk; smt());
       try (by move=> k hk; apply hqk; clear -hk; smt());
       try (by move=> k hk; rewrite (_ : 7 = k) 1:/#; apply hqk; clear -hk; smt());
       try (by rewrite hsh7 (_ : max 2 (6 + 1) = 7) 1:/# prod_rzr_sing); clear; smt().
  seq 1 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\ s_kk = kk /\ kk = W64.of_int 5 /\
           coz_bwd_inv Q qy 5 sh sz2 sz3 qtbl rzr0).
  - ecall (bwd_step_hoare Q qy 6 sh sz2 sz3 qtbl rzr).
    wp; skip => &hr /= [#] hok hszg -> -> _ hinv.
    split; [by rewrite /=; do ?(split; first by []) |].
    by move=> _ res0 [-> [-> h1]] /=; do ?(split; first by []).
  seq 1 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\
           coz_bwd_inv Q qy 0 sh sz2 sz3 qtbl rzr0).
  - while (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\ s_kk = kk /\
           0 <= W64.to_uint kk <= 5 /\
           coz_bwd_inv Q qy (W64.to_uint kk) sh sz2 sz3 qtbl rzr0).
    + ecall (bwd_step_hoare Q qy (W64.to_uint kk) sh sz2 sz3 qtbl rzr).
      skip => &hr /= [[hok [hszg [-> [-> [hbd hinv]]]]] hcond].
      have hkgt : 1 <= W64.to_uint kk{hr} by move: hcond; rewrite W64.ultE W64.to_uint0; smt().
      split; [do ?(split; first by []); split; [clear -hkgt hbd; smt() | exact hinv] |].
      move=> _ res0 [-> [-> hinv1]] /=.
      have heq : (W64.to_uint kk{hr} - 1) %% W64.modulus = W64.to_uint kk{hr} - 1
        by rewrite W64_mod /W; clear -hkgt hbd; smt().
      by rewrite !W64.of_uintK heq; do ?(split; first by []); split; [clear -hkgt hbd; smt() | exact hinv1].
    + skip => &hr /= [hok [hszg [-> [-> [-> hinv]]]]]; split.
      * by rewrite !W64.of_uintK W64_mod /W /=; do ?(split; first by []).
      * move=> k1 q1 sk1 s1 z21 z31 hdone [hok1 [hszg1 [_ [_ [hbd1 hinv1]]]]].
        have hk0 : W64.to_uint k1 = 0 by move: hdone; rewrite W64.ultE W64.to_uint0; clear -hbd1; smt().
        move: hinv1; rewrite hk0 => hinv1; by do ?(split; first by []).
  exlim qtbl, sh, sz2, sz3 => qtbl_b sh_b sz2_b sz3_b.
  seq 6 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\
           qtbl = qtbl_b /\ sz2 = sz2_b /\ sz3 = sz3_b /\ sh = sh_b /\
           coz_bwd_inv Q qy 0 sh_b sz2_b sz3_b qtbl_b rzr0 /\
           arr4_fp stmp = qtbl_x qtbl_b 0 * arr4_fp sz2_b).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
      rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
      rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] <- <- <- <- hok hszg -> hinv.
    have hstmp : stmp{hr}.[0 <- qtbl_b.[0]].[1 <- qtbl_b.[1]].[2 <- qtbl_b.[2]].[3 <- qtbl_b.[3]] = qtbl_s qtbl_b 0
      by apply Array4.ext_eq => i hi; rewrite /qtbl_s Array4.initiE //= !Array4.get_setE //=; smt().
    by move=> res0 ->; rewrite hstmp /qtbl_x; do ?(split; first by []).
  seq 6 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\ sh = sh_b /\
           coz_bwd_inv Q qy 0 sh_b sz2_b sz3_b qtbl_b rzr0 /\
           qtbl_x qtbl 0 = qtbl_x qtbl_b 0 * arr4_fp sz2_b /\
           arr4_fp stmp = qtbl_y qtbl_b 0 * arr4_fp sz3_b /\
           (forall t, 4 <= t < 68 => qtbl.[t] = qtbl_b.[t])).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hok hszg -> -> _ -> -> hinv hstx.
    have hqx : qtbl_x qtbl_b.[0 <- stmp{hr}.[0]].[1 <- stmp{hr}.[1]].[2 <- stmp{hr}.[2]].[3 <- stmp{hr}.[3]] 0 =
               qtbl_x qtbl_b 0 * arr4_fp sz2_b
      by rewrite -hstx /qtbl_x; congr; apply Array4.ext_eq => i hi; rewrite /qtbl_s Array4.initiE //= !Array68.get_setE //=; smt().
    move=> res0 ->; rewrite /qtbl_y; do ?(split; first by []);
      try (split; [by congr; congr; apply Array4.ext_eq => i hi; rewrite /qtbl_s Array4.initiE //= !Array4.get_setE //= ?Array68.get_setE //=; smt() |]);
      move=> t ht; rewrite !Array68.get_setE //=; smt().
  seq 2 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\ sh = sh_b /\
           coz_bwd_inv Q qy 0 sh_b sz2_b sz3_b qtbl_b rzr0 /\
           qtbl_x qtbl 0 = qtbl_x qtbl_b 0 * arr4_fp sz2_b /\
           qtbl_y qtbl 0 = qtbl_y qtbl_b 0 * arr4_fp sz3_b /\
           (forall k, 1 <= k < 8 => qtbl_x qtbl k = qtbl_x qtbl_b k /\ qtbl_y qtbl k = qtbl_y qtbl_b k) /\
           st6 = rzr_s rzr0 1).
  - rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
      rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
      rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hok hszg -> -> hinv hqx hsty hoth.
    have hqx1 : qtbl_x qtbl{hr}.[32 <- stmp{hr}.[0]].[33 <- stmp{hr}.[1]].[34 <- stmp{hr}.[2]].[35 <- stmp{hr}.[3]] 0 =
                qtbl_x qtbl_b 0 * arr4_fp sz2_b
      by rewrite -hqx; apply qtbl_x_slot_eq => i hi; rewrite (qtbl_set4_eq qtbl{hr} 32 stmp{hr} i) // 1:/# ifF 1:/#.
    have hqy1 : qtbl_y qtbl{hr}.[32 <- stmp{hr}.[0]].[33 <- stmp{hr}.[1]].[34 <- stmp{hr}.[2]].[35 <- stmp{hr}.[3]] 0 =
                qtbl_y qtbl_b 0 * arr4_fp sz3_b
      by rewrite -hsty /qtbl_y /qtbl_s; congr; apply Array4.ext_eq => i hi; rewrite Array4.initiE //= !Array68.get_setE //=; smt().
    have hqoth : forall k, 1 <= k < 8 =>
                 qtbl_x qtbl{hr}.[32 <- stmp{hr}.[0]].[33 <- stmp{hr}.[1]].[34 <- stmp{hr}.[2]].[35 <- stmp{hr}.[3]] k = qtbl_x qtbl_b k /\
                 qtbl_y qtbl{hr}.[32 <- stmp{hr}.[0]].[33 <- stmp{hr}.[1]].[34 <- stmp{hr}.[2]].[35 <- stmp{hr}.[3]] k = qtbl_y qtbl_b k.
    + move=> k hk; split.
      * apply qtbl_x_slot_eq => m hm; rewrite (qtbl_set4_eq qtbl{hr} 32 stmp{hr} (4 * k + m)) //; [clear -hk hm; smt() | rewrite ifF 1:/#; apply hoth; smt()].
      * apply qtbl_y_slot_eq => m hm; rewrite (qtbl_set4_eq qtbl{hr} 32 stmp{hr} (4 * (8 + k) + m)) //; [clear -hk hm; smt() | rewrite ifF 1:/#; apply hoth; smt()].
    have hst6 : st6{hr}.[0 <- rzr0.[4]].[1 <- rzr0.[5]].[2 <- rzr0.[6]].[3 <- rzr0.[7]] = rzr_s rzr0 1
      by apply Array4.ext_eq => i hi; rewrite /rzr_s Array4.initiE //= !Array4.get_setE //=; smt().
    by rewrite hqx1 hqy1 hst6; do ?(split; first by []).
  seq 3 : (ok = W64.one /\ arr4_fp szg = qy /\ rzr = rzr0 /\
           coz_bwd_inv Q qy 0 sh_b sz2_b sz3_b qtbl_b rzr0 /\
           qtbl_x qtbl 0 = qtbl_x qtbl_b 0 * arr4_fp sz2_b /\
           qtbl_y qtbl 0 = qtbl_y qtbl_b 0 * arr4_fp sz3_b /\
           (forall k, 1 <= k < 8 => qtbl_x qtbl k = qtbl_x qtbl_b k /\ qtbl_y qtbl k = qtbl_y qtbl_b k) /\
           arr4_fp pa = arr4_fp sh_b * rzr_fp rzr0 1).
  - ecall (fp_mul_pub_fn_fp_hoare pa pb).
    wp; skip => &hr /= [#] hok hszg -> -> hinv hqx hqy hoth -> res0 ->.
    by rewrite /rzr_fp; do ?(split; first by []).
  seq 3 : (ok = W64.one /\ coz_bwd_inv Q qy 0 sh_b sz2_b sz3_b qtbl_b rzr0 /\
           qtbl_x qtbl 0 = qtbl_x qtbl_b 0 * arr4_fp sz2_b /\
           qtbl_y qtbl 0 = qtbl_y qtbl_b 0 * arr4_fp sz3_b /\
           (forall k, 1 <= k < 8 => qtbl_x qtbl k = qtbl_x qtbl_b k /\ qtbl_y qtbl k = qtbl_y qtbl_b k) /\
           arr4_fp sh = (arr4_fp sh_b * rzr_fp rzr0 1) * qy).
  - wp; ecall (fp_mul_pub_fn_fp_hoare pa pb).
    wp; skip => &hr /= [#] hok hszg _ hinv hqx hqy hoth hpa res0 ->.
    by rewrite hpa hszg; do ?(split; first by []).
  rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
    rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
    rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> hinv hqx hqy hoth hsh.
  pose qtbl1 := qtbl{hr}.[64 <- sh{hr}.[0]].[65 <- sh{hr}.[1]].[66 <- sh{hr}.[2]].[67 <- sh{hr}.[3]].
  have hqx1 : qtbl_x qtbl1 0 = qtbl_x qtbl_b 0 * arr4_fp sz2_b
    by rewrite -hqx; apply qtbl_x_slot_eq => i hi; rewrite /qtbl1 (qtbl_set4_eq qtbl{hr} 64 sh{hr} i) // 1:/# ifF 1:/#.
  have hqy1 : qtbl_y qtbl1 0 = qtbl_y qtbl_b 0 * arr4_fp sz3_b
    by rewrite -hqy; apply qtbl_y_slot_eq => i hi; rewrite /qtbl1 (qtbl_set4_eq qtbl{hr} 64 sh{hr} (32 + i)) // 1:/# ifF 1:/#.
  have hoth1 : forall k, 1 <= k < 8 => qtbl_x qtbl1 k = qtbl_x qtbl_b k /\ qtbl_y qtbl1 k = qtbl_y qtbl_b k.
  + move=> k hk; have [hx hy] := hoth k hk; split.
    * rewrite -hx; apply qtbl_x_slot_eq => m hm.
      by rewrite /qtbl1 (qtbl_set4_eq qtbl{hr} 64 sh{hr} (4 * k + m)) //; [clear -hk hm; smt() | rewrite ifF 1:/#].
    * rewrite -hy; apply qtbl_y_slot_eq => m hm.
      by rewrite /qtbl1 (qtbl_set4_eq qtbl{hr} 64 sh{hr} (4 * (8 + k) + m)) //; [clear -hk hm; smt() | rewrite ifF 1:/#].
  have hzg1 : qtbl_zg qtbl1 = arr4_fp sh{hr}
    by rewrite /qtbl_zg /qtbl_s; congr; apply Array4.ext_eq => i hi; rewrite Array4.initiE //= /qtbl1 !Array68.get_setE //=; smt().
  by do ?(split; first by []); try exact (coz_bwd_finish_inv Q qy sh_b sz2_b sz3_b sh{hr} qtbl_b qtbl1 rzr0 hinv hqx1 hqy1 hoth1 hsh hzg1).
qed.

lemma build_hoare (qtbl0 : W64.t Array68.t) (q_in : W64.t Array8.t) :
  hoare [ RefCoZ.build :
    qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve (ECAff (arr8_x q_in) (arr8_y q_in))
    ==>
    res.`2 = W64.one /\
    qtbl_zg res.`1 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x res.`1 k) (qtbl_y res.`1 k) (qtbl_zg res.`1) = K1.ec_mul (2 * k + 1) (ECAff (arr8_x q_in) (arr8_y q_in)))
  ].
proof. by exact (build_hoare_let qtbl0 q_in). qed.

lemma pub_build_q_globalz_8_hoare (qtbl0 : W64.t Array68.t) (q_in : W64.t Array8.t) :
  K1.on_curve (ECAff (arr8_x q_in) (arr8_y q_in)) =>
  hoare [ Secp256k1_point_pub.M.pub_build_q_globalz_8 :
    qtbl = qtbl0 /\ q0 = q_in
    ==>
    res.`2 = W64.one /\
    qtbl_zg res.`1 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x res.`1 k) (qtbl_y res.`1 k) (qtbl_zg res.`1) = K1.ec_mul (2 * k + 1) (ECAff (arr8_x q_in) (arr8_y q_in)))
  ].
proof.
  move=> hQ.
  conseq (pub_build_q_globalz_8_equiv) (build_hoare qtbl0 q_in); smt().
qed.

lemma pub_build_q_globalz_8_fp_hoare (qtbl0 : W64.t Array68.t) (q_in : W64.t Array8.t) :
  hoare [ Secp256k1_point_pub.M.pub_build_q_globalz_8 :
    qtbl = qtbl0 /\ q0 = q_in /\ K1.on_curve (ECAff (arr8_x q_in) (arr8_y q_in))
    ==>
    res.`2 = W64.one /\
    qtbl_zg res.`1 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x res.`1 k) (qtbl_y res.`1 k) (qtbl_zg res.`1) = K1.ec_mul (2 * k + 1) (ECAff (arr8_x q_in) (arr8_y q_in)))
  ].
proof.
  case (K1.on_curve (ECAff (arr8_x q_in) (arr8_y q_in))) => [hQ | hnot].
  - by conseq (pub_build_q_globalz_8_hoare qtbl0 q_in hQ) => //#.
  - by conseq (_ : false ==> _) => //#.
qed.

lemma pub_build_q_globalz_8_spec (qtbl0 : W64.t Array68.t) (q_in : W64.t Array8.t) :
  K1.on_curve (ECAff (arr8_x q_in) (arr8_y q_in)) =>
  phoare [ Secp256k1_point_pub.M.pub_build_q_globalz_8 :
    qtbl = qtbl0 /\ q0 = q_in
    ==>
    res.`2 = W64.one /\
    qtbl_zg res.`1 <> K1.Fp.zero /\
    (forall k, 0 <= k < 8 =>
      k1_jac_to_pt (qtbl_x res.`1 k) (qtbl_y res.`1 k) (qtbl_zg res.`1) = K1.ec_mul (2 * k + 1) (ECAff (arr8_x q_in) (arr8_y q_in)))
  ] = 1%r.
proof.
  by move=> hQ; conseq pub_build_q_globalz_8_ll (pub_build_q_globalz_8_hoare qtbl0 q_in hQ).
qed.

end section K1PubM2c2b.
