(* secp256k1_point_pub Jacobian arithmetic: point_dbl, point_add, point_mul_tiny_3bit *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array12 Common Primes.
require import Secp256k1_curve Secp256k1_glv Secp256k1_point_pub Secp256k1_point_pub_field_proof.

import Ring.IntID IntOrder.

(* ============================================================================ *)
(* Field Bridge and Array Slice Helpers                                         *)
(* ============================================================================ *)

op arr4_fp (a : W64.t Array4.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4_arr a).

op arr8_lo (q : W64.t Array8.t) : W64.t Array4.t =
  Array4.init (fun j => q.[j]).

op arr8_hi (q : W64.t Array8.t) : W64.t Array4.t =
  Array4.init (fun j => q.[4 + j]).

op arr8_x (q : W64.t Array8.t) : K1.Fp.zmod =
  arr4_fp (arr8_lo q).

op arr8_y (q : W64.t Array8.t) : K1.Fp.zmod =
  arr4_fp (arr8_hi q).

op arr12_lo (p : W64.t Array12.t) : W64.t Array4.t =
  Array4.init (fun j => p.[j]).

op arr12_mid (p : W64.t Array12.t) : W64.t Array4.t =
  Array4.init (fun j => p.[4 + j]).

op arr12_hi (p : W64.t Array12.t) : W64.t Array4.t =
  Array4.init (fun j => p.[8 + j]).

op arr12_x (p : W64.t Array12.t) : K1.Fp.zmod =
  arr4_fp (arr12_lo p).

op arr12_y (p : W64.t Array12.t) : K1.Fp.zmod =
  arr4_fp (arr12_mid p).

op arr12_z (p : W64.t Array12.t) : K1.Fp.zmod =
  arr4_fp (arr12_hi p).

lemma k1_inzmod_mod_eq (x y : int) :
  x %% P_K1_val = y %% P_K1_val => K1.Fp.inzmod x = K1.Fp.inzmod y.
proof. by move=> h; apply K1.Fp.asint_inj; rewrite !K1.Fp.inzmodK h. qed.

lemma arr4_set4 (w x : W64.t Array4.t) :
  w.[0 <- x.[0]].[1 <- x.[1]].[2 <- x.[2]].[3 <- x.[3]] = x.
proof. by apply Array4.ext_eq => j hj; rewrite !Array4.get_setE //=; smt(). qed.

lemma arr4_fp_eq (a b : W64.t Array4.t) :
  (forall j, 0 <= j < 4 => a.[j] = b.[j]) => arr4_fp a = arr4_fp b.
proof. by move=> h; have ->: a = b by apply Array4.ext_eq. qed.

lemma arr8_x_limbs (q : W64.t Array8.t) :
  arr8_x q = K1.Fp.inzmod (val4 q.[0] q.[1] q.[2] q.[3]).
proof.
  rewrite /arr8_x /arr8_lo /arr4_fp /val4_arr /=.
  done.
qed.

lemma arr8_y_limbs (q : W64.t Array8.t) :
  arr8_y q = K1.Fp.inzmod (val4 q.[4] q.[5] q.[6] q.[7]).
proof.
  rewrite /arr8_y /arr8_hi /arr4_fp /val4_arr /=.
  done.
qed.

lemma arr12_x_limbs (p : W64.t Array12.t) :
  arr12_x p = K1.Fp.inzmod (val4 p.[0] p.[1] p.[2] p.[3]).
proof.
  rewrite /arr12_x /arr12_lo /arr4_fp /val4_arr /=.
  done.
qed.

lemma arr12_y_limbs (p : W64.t Array12.t) :
  arr12_y p = K1.Fp.inzmod (val4 p.[4] p.[5] p.[6] p.[7]).
proof.
  rewrite /arr12_y /arr12_mid /arr4_fp /val4_arr /=.
  done.
qed.

lemma arr12_z_limbs (p : W64.t Array12.t) :
  arr12_z p = K1.Fp.inzmod (val4 p.[8] p.[9] p.[10] p.[11]).
proof.
  rewrite /arr12_z /arr12_hi /arr4_fp /val4_arr /=.
  done.
qed.

lemma arr4_fp_zero (a : W64.t Array4.t) :
  a.[0] = W64.zero => a.[1] = W64.zero => a.[2] = W64.zero => a.[3] = W64.zero =>
  arr4_fp a = K1.Fp.zero.
proof.
  move=> h0 h1 h2 h3.
  rewrite /arr4_fp /val4_arr /val4 h0 h1 h2 h3 !W64.to_uint0 /= k1_inzmod0 //.
qed.

lemma arr4_fp_one (a : W64.t Array4.t) :
  a.[0] = W64.one => a.[1] = W64.zero => a.[2] = W64.zero => a.[3] = W64.zero =>
  arr4_fp a = K1.Fp.one.
proof.
  move=> h0 h1 h2 h3.
  rewrite /arr4_fp /val4_arr /val4 h0 h1 h2 h3 W64.to_uint1 !W64.to_uint0 /= k1_inzmod1 //.
qed.

(* ============================================================================ *)
(* Field Bridge Wrappers for Secp256k1_point_pub_field_proof                              *)
(* ============================================================================ *)

section FpBridge.

import K1 K1.Fp K1.Fp.ZModpField.

lemma fp_add_lazy_ll : islossless Secp256k1_point_pub.M.fp_add_lazy.
proof. by proc*; ecall (fp_add_lazy_spec a b); skip => //. qed.

lemma fp_sub_lazy_ll : islossless Secp256k1_point_pub.M.fp_sub_lazy.
proof. by proc*; ecall (fp_sub_lazy_spec a b); skip => //. qed.

lemma fp_dbl_lazy_ll : islossless Secp256k1_point_pub.M.fp_dbl_lazy.
proof. by proc*; ecall (fp_dbl_lazy_spec a); skip => //. qed.

lemma fp_half_lazy_ll : islossless Secp256k1_point_pub.M.fp_half_lazy.
proof. by proc*; ecall (fp_half_lazy_spec a); skip => //. qed.

lemma fp_is_zero_ll : islossless Secp256k1_point_pub.M.fp_is_zero.
proof. by proc*; ecall (fp_is_zero_spec a); skip => //. qed.

lemma fp_canon_ll : islossless Secp256k1_point_pub.M.fp_canon.
proof. by proc*; ecall (fp_canon_spec a); skip => //. qed.

lemma u256_lt_ll : islossless Secp256k1_point_pub.M.u256_lt.
proof. by proc*; ecall (u256_lt_spec a b); skip => //. qed.

lemma u256_lt_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.u256_lt :
    a = a0 /\ b = b0 ==>
    res = if val4_arr a0 < val4_arr b0 then W64.one else W64.zero
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m :
               res = if val4_arr a0 < val4_arr b0 then W64.one else W64.zero] = 1%r
    by byphoare (u256_lt_spec a0 b0).
  have hle : Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m :
                      !(res = if val4_arr a0 < val4_arr b0 then W64.one else W64.zero)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m :
                 !(res = if val4_arr a0 < val4_arr b0 then W64.one else W64.zero)] =
              Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.u256_lt(a{m}, b{m}) @ &m :
                 res = if val4_arr a0 < val4_arr b0 then W64.one else W64.zero]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_add_lazy_fp_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0)
  ] = 1%r.
proof.
  proc*; call (fp_add_lazy_spec a0 b0); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodD -K1.Fp.eq_inzmod.
qed.

lemma fp_add_lazy_fp_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m :
               arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0)] = 1%r
    by byphoare (fp_add_lazy_fp_spec a0 b0).
  have hle : Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m :
                      !(arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m :
                 !(arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0))] =
              Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m :
                 arr4_fp res = K1.Fp.(+) (arr4_fp a0) (arr4_fp b0)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_sub_lazy_fp_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_sub_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0)
  ] = 1%r.
proof.
  proc*; call (fp_sub_lazy_spec a0 b0); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodB -K1.Fp.eq_inzmod.
qed.

lemma fp_sub_lazy_fp_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_sub_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m :
               arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0)] = 1%r
    by byphoare (fp_sub_lazy_fp_spec a0 b0).
  have hle : Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m :
                      !(arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m :
                 !(arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0))] =
              Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_sub_lazy(a{m}, b{m}) @ &m :
                 arr4_fp res = K1.Fp.(-) (arr4_fp a0) (arr4_fp b0)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_dbl_lazy_fp_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_dbl_lazy :
    a = a0 ==>
    arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0)
  ] = 1%r.
proof.
  proc*; call (fp_dbl_lazy_spec a0); skip => /> res0 *.
  rewrite /arr4_fp /K1.f2 -k1_inzmod1 -K1.Fp.inzmodD -K1.Fp.inzmodM -K1.Fp.eq_inzmod; smt().
qed.

lemma fp_dbl_lazy_fp_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_dbl_lazy :
    a = a0 ==>
    arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0)
  ].
proof.
  bypr => &m; split; [done | move=> ha].
  have h1 : Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m :
               arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0)] = 1%r
    by byphoare (fp_dbl_lazy_fp_spec a0).
  have hle : Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m :
                      !(arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m :
                 !(arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0))] =
              Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_dbl_lazy(a{m}) @ &m :
                 arr4_fp res = K1.Fp.( * ) K1.f2 (arr4_fp a0)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_half_lazy_fp_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_half_lazy :
    a = a0 ==>
    K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0
  ] = 1%r.
proof.
  proc*; call (fp_half_lazy_spec a0); skip => /> res0 *.
  rewrite /arr4_fp /K1.f2 -k1_inzmod1 -K1.Fp.inzmodD -K1.Fp.inzmodM -K1.Fp.eq_inzmod; smt().
qed.

lemma fp_half_lazy_fp_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_half_lazy :
    a = a0 ==>
    K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0
  ].
proof.
  bypr => &m; split; [done | move=> ha].
  have h1 : Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m :
               K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0] = 1%r
    by byphoare (fp_half_lazy_fp_spec a0).
  have hle : Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m :
                      !(K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m :
                 !(K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0)] =
              Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_half_lazy(a{m}) @ &m :
                 K1.Fp.( * ) K1.f2 (arr4_fp res) = arr4_fp a0]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_mul_s_fp_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_mul_s :
    a = aa /\ b = bb ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)
  ] = 1%r.
proof.
  proc*; call (fp_mul_s_spec aa bb); skip => /> res0 *.
  rewrite /arr4_fp -K1.Fp.inzmodM -K1.Fp.eq_inzmod; smt().
qed.

lemma fp_mul_s_fp_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_mul_s :
    a = aa /\ b = bb ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m :
               arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)] = 1%r
    by byphoare (fp_mul_s_fp_spec aa bb).
  have hle : Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m :
                      !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m :
                 !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb))] =
              Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m :
                 arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_sqr_lazy_fp_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_sqr_lazy :
    a = aa ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa)
  ] = 1%r.
proof.
  proc*; call (fp_sqr_lazy_spec aa); skip => /> res0 *.
  rewrite /arr4_fp -K1.Fp.inzmodM -K1.Fp.eq_inzmod; smt().
qed.

lemma fp_sqr_lazy_fp_hoare (aa : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_sqr_lazy :
    a = aa ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa)
  ].
proof.
  bypr => &m; split; [done | move=> ha].
  have h1 : Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m :
               arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa)] = 1%r
    by byphoare (fp_sqr_lazy_fp_spec aa).
  have hle : Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m :
                      !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m :
                 !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa))] =
              Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m :
                 arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp aa)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_mul_pub_fn_fp_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_mul_pub_fn :
    ap = aa /\ bp = bb ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)
  ] = 1%r.
proof.
  proc*; call (fp_mul_pub_fn_spec aa bb); skip => /> res0 *.
  rewrite /arr4_fp -K1.Fp.inzmodM -K1.Fp.eq_inzmod; smt().
qed.

lemma fp_mul_pub_fn_fp_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_mul_pub_fn :
    ap = aa /\ bp = bb ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m :
               arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)] = 1%r
    by byphoare (fp_mul_pub_fn_fp_spec aa bb).
  have hle : Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m :
                      !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m :
                 !(arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb))] =
              Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_mul_pub_fn(ap{m}, bp{m}) @ &m :
                 arr4_fp res = K1.Fp.( * ) (arr4_fp aa) (arr4_fp bb)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_sqr_n_pub_1_fp_spec (ap0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    ap = ap0 /\ n = W64.one ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0)
  ] = 1%r.
proof.
  proc*; call (fp_sqr_n_pub_spec ap0 1 _ _).
  skip => /> res0 *.
  rewrite /arr4_fp -K1.Fp.inzmodM -K1.Fp.eq_inzmod.
  have ->: val4_arr ap0 * val4_arr ap0 = exp (val4_arr ap0) (exp 2 1)
    by rewrite expr1 (_ : 2 = 1 + 1) // exprS // expr1.
  smt().
qed.

lemma fp_sqr_n_pub_1_fp_hoare (ap0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    ap = ap0 /\ n = W64.one ==>
    arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hn]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m :
               arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0)] = 1%r
    by byphoare (fp_sqr_n_pub_1_fp_spec ap0).
  have hle : Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m :
                      !(arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m :
                 !(arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0))] =
              Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m :
                 arr4_fp res = K1.Fp.( * ) (arr4_fp ap0) (arr4_fp ap0)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_is_zero_fp_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_is_zero :
    a = a0 ==>
    (res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)
  ] = 1%r.
proof.
  proc*; call (fp_is_zero_spec a0); skip => /> res0 heq.
  rewrite heq /arr4_fp -k1_inzmod0 -K1.Fp.eq_inzmod; smt(P_K1_eq mod0z).
qed.

lemma fp_is_zero_fp_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_is_zero :
    a = a0 ==>
    (res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)
  ].
proof.
  bypr => &m; split; [done | move=> ha].
  have h1 : Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m :
               (res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)] = 1%r
    by byphoare (fp_is_zero_fp_spec a0).
  have hle : Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m :
                      !(res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m :
                 !(res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)] =
              Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_is_zero(a{m}) @ &m :
                 (res = W64.zero <=> arr4_fp a0 = K1.Fp.zero)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_eq_fp_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_eq :
    a = a0 /\ b = b0 ==>
    (res = W64.zero <=> arr4_fp a0 = arr4_fp b0)
  ] = 1%r.
proof.
  proc*; call (fp_eq_spec a0 b0); skip => /> res0 heq.
  rewrite heq /arr4_fp K1.Fp.eq_inzmod; smt(P_K1_eq).
qed.

lemma fp_eq_fp_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_eq :
    a = a0 /\ b = b0 ==>
    (res = W64.zero <=> arr4_fp a0 = arr4_fp b0)
  ].
proof.
  bypr => &m; split; [done | move=> [ha hb]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m :
               (res = W64.zero <=> arr4_fp a0 = arr4_fp b0)] = 1%r
    by byphoare (fp_eq_fp_spec a0 b0).
  have hle : Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m :
                      !(res = W64.zero <=> arr4_fp a0 = arr4_fp b0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m :
                 !(res = W64.zero <=> arr4_fp a0 = arr4_fp b0)] =
              Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_eq(a{m}, b{m}) @ &m :
                 (res = W64.zero <=> arr4_fp a0 = arr4_fp b0)]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_cneg_lazy_fp_spec (a0 : W64.t Array4.t) (ng0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.fp_cneg_lazy :
    a = a0 /\ neg = ng0 ==>
    arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0
  ] = 1%r.
proof.
  proc*; call (fp_cneg_lazy_spec a0 ng0); skip => &hr [-> ->] res0 [_ heq].
  rewrite /arr4_fp heq; case (ng0 = W64.zero) => /= _.
  - by apply k1_inzmod_mod_eq; rewrite modz_mod.
  - by rewrite -K1.Fp.inzmodN; apply k1_inzmod_mod_eq; rewrite modz_mod.
qed.

lemma fp_cneg_lazy_fp_hoare (a0 : W64.t Array4.t) (ng0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.fp_cneg_lazy :
    a = a0 /\ neg = ng0 ==>
    arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0
  ].
proof.
  bypr => &m; split; [done | move=> [ha hng]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m :
               arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0] = 1%r
    by byphoare (fp_cneg_lazy_fp_spec a0 ng0).
  have hle : Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m :
                      !(arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m :
                 !(arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0)] =
              Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_cneg_lazy(a{m}, neg{m}) @ &m :
                 arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma fp_cneg_canon_fp_spec (a0 : W64.t Array4.t) (ng0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.fp_cneg_canon :
    0 <= val4_arr a0 <= P_K1_val /\ a = a0 /\ neg = ng0 ==>
    arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0
  ] = 1%r.
proof.
  proc*; call (fp_cneg_canon_spec a0 ng0); skip => /> _ _ res0 _ _ heq.
  rewrite /arr4_fp heq; case (ng0 = W64.zero) => /=.
  - by done.
  - by move=> _; rewrite -K1.Fp.inzmodN; apply k1_inzmod_mod_eq; rewrite (_ : P_K1_val - val4_arr a0 = - val4_arr a0 + 1 * P_K1_val) 1:/# modzMDr.
qed.

lemma fp_cneg_canon_fp_hoare (a0 : W64.t Array4.t) (ng0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.fp_cneg_canon :
    0 <= val4_arr a0 <= P_K1_val /\ a = a0 /\ neg = ng0 ==>
    arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0
  ].
proof.
  bypr => &m; split; [done | move=> [hval [ha hng]]].
  have h1 : Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m :
               arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0] = 1%r
    by byphoare (fp_cneg_canon_fp_spec a0 ng0).
  have hle : Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m :
                      !(arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m :
                 !(arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0)] =
              Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m : true] -
              Pr[Secp256k1_point_pub.M.fp_cneg_canon(a{m}, neg{m}) @ &m :
                 arr4_fp res = if ng0 <> W64.zero then K1.Fp.([-]) (arr4_fp a0) else arr4_fp a0]
    by rewrite Pr[mu_not].
  smt().
qed.

end section FpBridge.

(* ============================================================================ *)
(* Point Doubling and Curve Validation                                          *)
(* ============================================================================ *)

section PointDblValid.

import K1 K1.Fp K1.Fp.ZModpField.

lemma pub_jac_dbl_body_ll : islossless Secp256k1_point_pub.M.pub_jac_dbl_body.
proof.
  proc.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sub_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_mul_s_ll; call fp_sub_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sub_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_dbl_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_mul_s_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_mul_s_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sqr_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sqr_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sqr_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_add_lazy_ll; call fp_half_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp; call fp_sqr_lazy_ll.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  by wp; skip => /#.
qed.

lemma pub_jac_dbl_body_hoare (sx0 sy0 sz0 : W64.t Array4.t) (zg : K1.Fp.zmod) :
  arr4_fp sz0 <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  K1.on_curve (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg) =>
  hoare [ Secp256k1_point_pub.M.pub_jac_dbl_body :
    sx = sx0 /\ sy = sy0 /\ sz = sz0 ==>
    arr4_fp res.`3 <> K1.Fp.zero /\
    k1_jac_zg (arr4_fp res.`1) (arr4_fp res.`2) (arr4_fp res.`3) zg =
    K1.ec_dbl (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg)
  ].
proof.
  move=> hz0 hzg hon.
  proc.
  pose x := arr4_fp sx0; pose y := arr4_fp sy0; pose z := arr4_fp sz0.
  (* 1..9: copy sx0 -> a *)
  seq 9 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ a = sx0).
  - rcondt 9; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondt 13; [by wp; skip => /> |]; rcondt 15; [by wp; skip => /> |];
    rcondf 17; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> ->; by rewrite arr4_set4.
  (* 10: a <- x^2 *)
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ arr4_fp a = x * x).
  - ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [-> [-> [-> ha]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite ha].
  (* 11..12: copy a -> b *)
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ arr4_fp a = x * x /\ b = a).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> ->; by rewrite arr4_set4.
  (* 13..16: b <- half b; a <- a + b; copy a -> sl *)
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ arr4_fp a = x * x /\ f2 * arr4_fp b = x * x).
  - sp; ecall (fp_half_lazy_fp_hoare b); skip => &hr [-> [-> [-> [ha ->]]]].
    by split; [rewrite /= | move=> _ res0 ->].
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp a = f3 * x * x).
  - ecall (fp_add_lazy_fp_hoare a b); skip => &hr [-> [-> [-> [ha hb]]]].
    split; [by rewrite /= | move=> _ res0 ->].
    do 3!split => //.
    by rewrite mulrDr ha hb /K1.f2 /K1.f3; ring.
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp a = f3 * x * x /\ sl = a).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> ->; by rewrite arr4_set4.
  (* 17..19: a <- sl^2; copy a -> sl2 *)
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp a = arr4_fp sl * arr4_fp sl).
  - ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [-> [-> [-> [hsl ->]]]].
    by split; [rewrite /= | move=> _ res0 ->].
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl ha; by rewrite arr4_set4 hsl -ha.
  (* 20..21: copy sy0 -> a *)
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ a = sy0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl hsl2; by rewrite arr4_set4.
  (* 22..24: a <- y^2; copy a -> ss *)
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp a = y * y).
  - ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [-> [-> [-> [hsl [hsl2 ->]]]]].
    by split; [rewrite /= | move=> _ res0 ->].
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ a = ss /\ arr4_fp ss = y * y).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl hsl2 ->; rewrite arr4_set4 //.
  (* 25..27: a <- ss^2; copy a -> ss2 *)
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss = y * y /\ arr4_fp a = (y * y) * (y * y)).
  - ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [-> [-> [-> [hsl [hsl2 [-> hss]]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite hss].
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss = y * y /\ arr4_fp ss2 = (y * y) * (y * y)).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl hsl2 hss ha.
    rewrite arr4_set4 ha //.
  (* 28..32: a <- sx0; a <- a * ss; copy a -> st *)
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss = y * y /\ arr4_fp ss2 = (y * y) * (y * y) /\ a = sx0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl hsl2 hss hss2; by rewrite arr4_set4.
  seq 1 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp a = x * (y * y)).
  - ecall (fp_mul_s_fp_hoare a ss); skip => &hr [-> [-> [-> [hsl [hsl2 [hss [hss2 ->]]]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite hss].
  seq 2 : (sx = sx0 /\ sy = sy0 /\ sz = sz0 /\ f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y)).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> -> -> hsl hsl2 hss2 ha; by rewrite arr4_set4 ha.
  (* 33..37: a <- sy0; a <- a * sz0; copy a -> sz *)
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ a = sy0 /\ sz = sz0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] _ -> -> hsl hsl2 hss2 hst; by rewrite arr4_set4.
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp a = y * z).
  - ecall (fp_mul_s_fp_hoare a sz); skip => &hr [hsl [hsl2 [hss2 [hst [-> ->]]]]].
    by split; [rewrite /= | move=> _ res0 ->].
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hsl2 hss2 hst ha; by rewrite arr4_set4 ha.
  (* 38..40: b <- st; b <- 2 * b *)
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z /\ b = st).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hsl2 hss2 hst hsz; by rewrite arr4_set4.
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp b = f2 * (x * (y * y))).
  - ecall (fp_dbl_lazy_fp_hoare b); skip => &hr [hsl [hsl2 [hss2 [hst [hsz ->]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite hst].
  (* 41..45: a <- sl2; a <- a - b; copy a -> sx *)
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sl2 = arr4_fp sl * arr4_fp sl /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp b = f2 * (x * (y * y)) /\ a = sl2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hsl2 hss2 hst hsz hb; by rewrite arr4_set4.
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp a = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y))).
  - ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [hsl [hsl2 [hss2 [hst [hsz [hb ->]]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite hsl2 hb].
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp st = x * (y * y) /\ arr4_fp sz = y * z /\ a = sx /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y))).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hss2 hst hsz ha; by rewrite arr4_set4 ha.
  (* 46..54: b <- a; a <- st; a <- (a - b) * sl - ss2; sy <- a *)
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y)) /\ arr4_fp b = arr4_fp sx /\ arr4_fp a = x * (y * y)).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hss2 hst hsz -> hsx.
    have hb_eq : b{hr}.[0 <- sx{hr}.[0]].[1 <- sx{hr}.[0 <- st{hr}.[0]].[1]].[2 <- sx{hr}.[0 <- st{hr}.[0]].[1 <- st{hr}.[1]].[2]].[3 <- sx{hr}.[0 <- st{hr}.[0]].[1 <- st{hr}.[1]].[2 <- st{hr}.[2]].[3]] = sx{hr}
      by apply Array4.ext_eq => i hi; rewrite !Array4.get_setE //=; smt().
    by rewrite hb_eq arr4_set4 hst hsx.
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y)) /\ arr4_fp a = x * (y * y) - arr4_fp sx).
  - ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [hsl [hss2 [hsz [hsx [hb ha]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite ha hb].
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y)) /\ arr4_fp a = arr4_fp sl * (x * (y * y) - arr4_fp sx)).
  - ecall (fp_mul_s_fp_hoare a sl); skip => &hr [hsl [hss2 [hsz [hsx ha]]]].
    by split; [rewrite /= | move=> _ res0 ->; do 4!(split => //); rewrite ha; ring].
  seq 2 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp ss2 = (y * y) * (y * y) /\ arr4_fp sz = y * z /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y)) /\ arr4_fp a = arr4_fp sl * (x * (y * y) - arr4_fp sx) /\ b = ss2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hss2 hsz hsx ha; by rewrite arr4_set4.
  seq 1 : (f2 * arr4_fp sl = f3 * x * x /\ arr4_fp sz = y * z /\ arr4_fp sx = arr4_fp sl * arr4_fp sl - f2 * (x * (y * y)) /\ arr4_fp a = arr4_fp sl * (x * (y * y) - arr4_fp sx) - (y * y) * (y * y)).
  - ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [hsl [hss2 [hsz [hsx [ha ->]]]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite ha hss2].
  rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsl hsz hsx ha.
  rewrite arr4_set4.
  have [hz3 hdbl] := k1_jac_dbl_fp_spec x y z zg (arr4_fp sl{hr}) hz0 hzg hon hsl.
  by rewrite /= hsz ha hsx; split; [exact hz3 | exact hdbl].
qed.

lemma pub_jac_dbl_body_spec (sx0 sy0 sz0 : W64.t Array4.t) (zg : K1.Fp.zmod) :
  arr4_fp sz0 <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  K1.on_curve (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg) =>
  phoare [ Secp256k1_point_pub.M.pub_jac_dbl_body :
    sx = sx0 /\ sy = sy0 /\ sz = sz0 ==>
    arr4_fp res.`3 <> K1.Fp.zero /\
    k1_jac_zg (arr4_fp res.`1) (arr4_fp res.`2) (arr4_fp res.`3) zg =
    K1.ec_dbl (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg)
  ] = 1%r.
proof.
  move=> hz0 hzg hon.
  by conseq pub_jac_dbl_body_ll (pub_jac_dbl_body_hoare sx0 sy0 sz0 zg hz0 hzg hon).
qed.

lemma pub_jac_dbl_body_fp_hoare (sx0 sy0 sz0 : W64.t Array4.t) (zg : K1.Fp.zmod) :
  zg <> K1.Fp.zero =>
  hoare [ Secp256k1_point_pub.M.pub_jac_dbl_body :
    sx = sx0 /\ sy = sy0 /\ sz = sz0 /\
    arr4_fp sz0 <> K1.Fp.zero /\
    K1.on_curve (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg) ==>
    arr4_fp res.`3 <> K1.Fp.zero /\
    k1_jac_zg (arr4_fp res.`1) (arr4_fp res.`2) (arr4_fp res.`3) zg =
    K1.ec_dbl (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg)
  ].
proof.
  move=> hzg.
  case (arr4_fp sz0 <> K1.Fp.zero /\
        K1.on_curve (k1_jac_zg (arr4_fp sx0) (arr4_fp sy0) (arr4_fp sz0) zg)).
  - move=> [hz0 hon].
    by conseq (pub_jac_dbl_body_hoare sx0 sy0 sz0 zg hz0 hzg hon) => //.
  - move=> hneg.
    by conseq (_ : false ==> _) => //; smt().
qed.

lemma pub_jac_dbl_n_ll : islossless Secp256k1_point_pub.M.pub_jac_dbl_n.
proof.
  proc.
  while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  wp.
  while (s_n = n) (W64.to_uint n).
  - move=> z; wp; call pub_jac_dbl_body_ll; skip => &hr [[hsn hnlt]] /=.
    have hn1 : 1 <= W64.to_uint n{hr} by move: hnlt; rewrite W64.ultE W64.to_uint0; smt().
    rewrite hsn W64.to_uintB ?W64.uleE ?W64.to_uint1 //=; smt().
  wp; call pub_jac_dbl_body_ll.
  wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
  by wp; skip => &hr _ /=; smt(W64.to_uint_cmp).
qed.

lemma pub_jac_dbl_n_hoare (r0 : W64.t Array12.t) (n0 : W64.t) (zg : K1.Fp.zmod) :
  1 <= W64.to_uint n0 =>
  arr12_z r0 <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  K1.on_curve (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg) =>
  hoare [ Secp256k1_point_pub.M.pub_jac_dbl_n :
    r = r0 /\ n = n0 ==>
    arr12_z res <> K1.Fp.zero /\
    k1_jac_zg (arr12_x res) (arr12_y res) (arr12_z res) zg =
    K1.ec_mul (exp 2 (W64.to_uint n0)) (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg)
  ].
proof.
  move=> hn0 hz0 hzg hon.
  proc.
  pose P0 := k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg.
  seq 6 : (r = r0 /\ s_n = n0 /\ sx = arr12_lo r0 /\ sy = arr12_mid r0 /\ sz = arr12_hi r0).
  - rcondt 5; [by wp; skip |]; rcondt 9; [by wp; skip |];
    rcondt 13; [by wp; skip |]; rcondt 17; [by wp; skip |];
    rcondf 21; [by wp; skip |]; wp; skip => &hr /= [-> ->].
    split => //; split => //.
    split; [by apply Array4.ext_eq => i hi; rewrite /arr12_lo Array4.initiE // !Array4.get_setE //=; smt() |].
    split; [by apply Array4.ext_eq => i hi; rewrite /arr12_mid Array4.initiE // !Array4.get_setE //=; smt() |].
    by apply Array4.ext_eq => i hi; rewrite /arr12_hi Array4.initiE // !Array4.get_setE //=; smt().
  seq 4 : (s_n = n /\ 0 <= W64.to_uint n < W64.to_uint n0 /\
           arr4_fp sz <> K1.Fp.zero /\
           k1_jac_zg (arr4_fp sx) (arr4_fp sy) (arr4_fp sz) zg =
           K1.ec_mul (exp 2 (W64.to_uint n0 - W64.to_uint n)) P0 /\
           K1.on_curve (k1_jac_zg (arr4_fp sx) (arr4_fp sy) (arr4_fp sz) zg)).
  - wp; ecall (pub_jac_dbl_body_fp_hoare sx sy sz zg hzg).
    skip => &hr [_ [-> [hsx [hsy hsz]]]].
    have hz0' : arr4_fp (arr12_hi r0) <> K1.Fp.zero by exact hz0.
    have hon' : K1.on_curve (k1_jac_zg (arr4_fp (arr12_lo r0)) (arr4_fp (arr12_mid r0)) (arr4_fp (arr12_hi r0)) zg) by exact hon.
    split; [by rewrite /= hsx hsy hsz hz0' hon' |].
    move=> _ [sx1 sy1 sz1] /= [hz1 hdbl1].
    have hsub : W64.to_uint (n0 - W64.one) = W64.to_uint n0 - 1
      by rewrite W64.to_uintB ?W64.uleE W64.to_uint1; smt().
    have ? := to_uint_bound n0.
    split; [rewrite hsub; smt() | split; [exact hz1 |]].
    rewrite hsub (_ : W64.to_uint n0 - (W64.to_uint n0 - 1) = 1) 1:/# expr1 K1.ec_mul_2 // hdbl1 /P0 /=.
    split; [by rewrite hsx hsy hsz /arr12_x /arr12_y /arr12_z | by rewrite hsx hsy hsz; apply K1.ec_dbl_on_curve; exact hon'].
  seq 1 : (W64.to_uint n = 0 /\ arr4_fp sz <> K1.Fp.zero /\
           k1_jac_zg (arr4_fp sx) (arr4_fp sy) (arr4_fp sz) zg =
           K1.ec_mul (exp 2 (W64.to_uint n0)) P0).
  - while (s_n = n /\ 0 <= W64.to_uint n < W64.to_uint n0 /\
           arr4_fp sz <> K1.Fp.zero /\
           k1_jac_zg (arr4_fp sx) (arr4_fp sy) (arr4_fp sz) zg =
           K1.ec_mul (exp 2 (W64.to_uint n0 - W64.to_uint n)) P0 /\
           K1.on_curve (k1_jac_zg (arr4_fp sx) (arr4_fp sy) (arr4_fp sz) zg)).
    + wp; ecall (pub_jac_dbl_body_fp_hoare sx sy sz zg hzg).
      skip => &hr [[hsn [hn [hzi [hpt hon_i]]]] hlt].
      split; [by rewrite /= hzi hon_i | move=> _ [sx1 sy1 sz1] /= [hz1 hdbl1]].
      have hn1 : 1 <= W64.to_uint n{hr} by move: hlt; rewrite W64.ultE W64.to_uint0; smt().
      have hsub : W64.to_uint (s_n{hr} - W64.one) = W64.to_uint n{hr} - 1
        by rewrite hsn W64.to_uintB ?W64.uleE W64.to_uint1; smt().
      have hk_pos : 0 <= W64.to_uint n0 - W64.to_uint n{hr} by smt().
      have hstep_exp : W64.to_uint n0 - (W64.to_uint n{hr} - 1) = (W64.to_uint n0 - W64.to_uint n{hr}) + 1 by ring.
      split; [rewrite hsub; smt() | split; [exact hz1 |]].
      rewrite hsub hstep_exp exprS 1:hk_pos hdbl1 hpt -K1.ec_mul_2; first by apply K1.ec_mul_on_curve; exact hon.
      rewrite -K1.ec_mul_mul 1:hon; split; [done | by apply K1.ec_mul_on_curve; exact hon].
    + skip => &hr [hsn [hn [hz [hpt honi]]]]; split; first by done.
      move=> n1 s_n1 sx1 sy1 sz1 hn_notlt [hsn1 [_ [hz1 [hpt1 _]]]].
      have hn_0 : W64.to_uint n1 = 0 by move: hn_notlt; rewrite W64.ultE W64.to_uint0; smt(W64.to_uint_cmp).
      by move: hpt1; rewrite hn_0 subr0 => ->; rewrite hz1.
  rcondt 2; [by wp; skip => /> |]; rcondt 6; [by wp; skip => /> |];
    rcondt 10; [by wp; skip => /> |]; rcondt 14; [by wp; skip => /> |];
    rcondf 18; [by wp; skip => /> |]; wp; skip => &hr /= [_ [hz hpt]].
  have h12x : arr12_lo r{hr}.[0 <- sx{hr}.[0]].[4 <- sy{hr}.[0]].[8 <- sz{hr}.[0]].[1 <- sx{hr}.[1]].[5 <- sy{hr}.[1]].[9 <- sz{hr}.[1]].[2 <- sx{hr}.[2]].[6 <- sy{hr}.[2]].[10 <- sz{hr}.[2]].[3 <- sx{hr}.[3]].[7 <- sy{hr}.[3]].[11 <- sz{hr}.[3]] = sx{hr}
    by apply Array4.ext_eq => i hi; rewrite /arr12_lo Array4.initiE //= !Array12.get_setE //=; smt().
  have h12y : arr12_mid r{hr}.[0 <- sx{hr}.[0]].[4 <- sy{hr}.[0]].[8 <- sz{hr}.[0]].[1 <- sx{hr}.[1]].[5 <- sy{hr}.[1]].[9 <- sz{hr}.[1]].[2 <- sx{hr}.[2]].[6 <- sy{hr}.[2]].[10 <- sz{hr}.[2]].[3 <- sx{hr}.[3]].[7 <- sy{hr}.[3]].[11 <- sz{hr}.[3]] = sy{hr}
    by apply Array4.ext_eq => i hi; rewrite /arr12_mid Array4.initiE //= !Array12.get_setE //=; smt().
  have h12z : arr12_hi r{hr}.[0 <- sx{hr}.[0]].[4 <- sy{hr}.[0]].[8 <- sz{hr}.[0]].[1 <- sx{hr}.[1]].[5 <- sy{hr}.[1]].[9 <- sz{hr}.[1]].[2 <- sx{hr}.[2]].[6 <- sy{hr}.[2]].[10 <- sz{hr}.[2]].[3 <- sx{hr}.[3]].[7 <- sy{hr}.[3]].[11 <- sz{hr}.[3]] = sz{hr}
    by apply Array4.ext_eq => i hi; rewrite /arr12_hi Array4.initiE //= !Array12.get_setE //=; smt().
  by rewrite /arr12_x /arr12_y /arr12_z h12x h12y h12z hz hpt.
qed.

lemma pub_jac_dbl_n_spec (r0 : W64.t Array12.t) (n0 : W64.t) (zg : K1.Fp.zmod) :
  1 <= W64.to_uint n0 =>
  arr12_z r0 <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  K1.on_curve (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg) =>
  phoare [ Secp256k1_point_pub.M.pub_jac_dbl_n :
    r = r0 /\ n = n0 ==>
    arr12_z res <> K1.Fp.zero /\
    k1_jac_zg (arr12_x res) (arr12_y res) (arr12_z res) zg =
    K1.ec_mul (exp 2 (W64.to_uint n0)) (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg)
  ] = 1%r.
proof.
  move=> hn0 hz0 hzg hon.
  by conseq pub_jac_dbl_n_ll (pub_jac_dbl_n_hoare r0 n0 zg hn0 hz0 hzg hon).
qed.

lemma pub_jac_dbl_n_fp_hoare (r0 : W64.t Array12.t) (n0 : W64.t) (zg : K1.Fp.zmod) :
  zg <> K1.Fp.zero =>
  hoare [ Secp256k1_point_pub.M.pub_jac_dbl_n :
    r = r0 /\ n = n0 /\
    1 <= W64.to_uint n0 /\
    arr12_z r0 <> K1.Fp.zero /\
    K1.on_curve (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg) ==>
    arr12_z res <> K1.Fp.zero /\
    k1_jac_zg (arr12_x res) (arr12_y res) (arr12_z res) zg =
    K1.ec_mul (exp 2 (W64.to_uint n0)) (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg)
  ].
proof.
  move=> hzg.
  case (1 <= W64.to_uint n0 /\ arr12_z r0 <> K1.Fp.zero /\
        K1.on_curve (k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg)).
  - move=> [hn0 [hz0 hon]].
    by conseq (pub_jac_dbl_n_hoare r0 n0 zg hn0 hz0 hzg hon) => //.
  - move=> hneg.
    by conseq (_ : false ==> _) => //; smt().
qed.

local lemma plim_val :
  val4 (W64.of_int Secp256k1_fp_proof.K1_P0) (W64.of_int Secp256k1_fp_proof.K1_P123)
       (W64.of_int Secp256k1_fp_proof.K1_P123) (W64.of_int Secp256k1_fp_proof.K1_P123) = P_K1_val.
proof.
  by rewrite Secp256k1_fp_proof.P_K1_limbs P_K1_eq.
qed.

lemma pub_point_is_valid_fn_ll : islossless Secp256k1_point_pub.M.pub_point_is_valid_fn.
proof.
  proc.
  seq 22 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call u256_lt_ll; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    wp; call u256_lt_ll; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    by wp; skip => /#.
  - if; last by skip.
    seq 20 : true 1%r 1%r 0%r _ (true) => //.
    + wp; call fp_eq_ll; call fp_add_lazy_ll; wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      wp; call fp_mul_pub_fn_ll; wp; call fp_sqr_n_pub_ll; wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
      by wp; call fp_sqr_n_pub_ll; wp; skip => /#.
    + by if; wp; skip.
qed.

lemma pub_point_is_valid_fn_hoare (qxy0 : W64.t Array8.t) :
  hoare [ Secp256k1_point_pub.M.pub_point_is_valid_fn :
    qxy = qxy0 ==>
    res = if 0 <= val4_arr (arr8_lo qxy0) < P_K1_val /\
             0 <= val4_arr (arr8_hi qxy0) < P_K1_val /\
             K1.on_curve (ECAff (arr8_x qxy0) (arr8_y qxy0))
          then W64.one else W64.zero
  ].
proof.
  proc.
  seq 16 : (qxy = qxy0 /\ val4_arr p_lim = P_K1_val /\ a0 = arr8_lo qxy0 /\ sqx = arr8_lo qxy0).
  - rcondt 16; [by wp; skip => /> |]; rcondt 19; [by wp; skip => /> |];
    rcondt 22; [by wp; skip => /> |]; rcondt 25; [by wp; skip => /> |];
    rcondf 28; [by wp; skip => /> |]; wp; skip => &hr /= ->.
    split; [done | split; [by rewrite /val4_arr !Array4.get_setE //= plim_val |]].
    split; apply Array4.ext_eq => i hi; rewrite /arr8_lo Array4.initiE //= !Array4.get_setE //=; smt().
  seq 1 : (qxy = qxy0 /\ val4_arr p_lim = P_K1_val /\ sqx = arr8_lo qxy0 /\
           lt1 = (if val4_arr (arr8_lo qxy0) < P_K1_val then W64.one else W64.zero)).
  - ecall (u256_lt_hoare a0 p_lim); skip => &hr [-> [hp [-> ->]]].
    by split; [rewrite /= | move=> _ res0 ->; rewrite hp].
  seq 2 : (qxy = qxy0 /\ val4_arr p_lim = P_K1_val /\ sqx = arr8_lo qxy0 /\
           lt1 = (if val4_arr (arr8_lo qxy0) < P_K1_val then W64.one else W64.zero) /\
           a0 = arr8_hi qxy0 /\ sqy = arr8_hi qxy0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> hp hsqx hlt1.
    do 4!(split => //); split; apply Array4.ext_eq => i hi; rewrite /arr8_hi Array4.initiE //= !Array4.get_setE //=; smt().
  seq 3 : (qxy = qxy0 /\ sqx = arr8_lo qxy0 /\ sqy = arr8_hi qxy0 /\
           ok = (if val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val
                 then W64.one else W64.zero)).
  - wp; ecall (u256_lt_hoare a0 p_lim); skip => &hr [-> [hp [-> [hlt1 [-> ->]]]]].
    split; [by rewrite /= | move=> _ res0 ->].
    rewrite hp; case: (val4_arr (arr8_lo qxy0) < P_K1_val) hlt1 => ->;
      case: (val4_arr (arr8_hi qxy0) < P_K1_val) => //=;
      by apply W64.wordP => i hi; rewrite W64.andwE //=.
  if; last first.
  - skip => &hr [#] _ _ _ hok h0.
    have hne : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    have hbad : !(0 <= val4_arr (arr8_lo qxy0) < P_K1_val /\
                  0 <= val4_arr (arr8_hi qxy0) < P_K1_val /\
                  K1.on_curve (ECAff (arr8_x qxy0) (arr8_y qxy0)))
      by move: h0; rewrite hok; smt().
    by rewrite ifF 1:hbad //; move: h0; rewrite hok; smt().
  - seq 4 : (sqx = arr8_lo qxy0 /\ arr4_fp sqy = arr8_y qxy0 * arr8_y qxy0 /\
             val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val).
    + wp; ecall (fp_sqr_n_pub_1_fp_hoare pa); wp; skip => &hr [[_ [-> [-> hok]]] hnz].
      have hne : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
      split; [by rewrite /= | move=> _ res0 ->; rewrite /arr8_y].
      by move: hnz; rewrite hok; smt().
    seq 2 : (sqx = arr8_lo qxy0 /\ arr4_fp sqy = arr8_y qxy0 * arr8_y qxy0 /\
             val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val /\
             stmp = arr8_lo qxy0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |]; wp; skip => &hr /= [#] -> hsqy hx hy; by rewrite arr4_set4.
    seq 6 : (arr4_fp sqy = arr8_y qxy0 * arr8_y qxy0 /\
             arr4_fp stmp = arr8_x qxy0 * arr8_x qxy0 * arr8_x qxy0 /\
             val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val).
    + wp; ecall (fp_mul_pub_fn_fp_hoare pa pb); wp.
      ecall (fp_sqr_n_pub_1_fp_hoare pa); wp; skip => &hr [-> [hsqy [hx [hy ->]]]].
      split; [by rewrite /= | move=> _ res1 h1 /=].
      by move=> res2 ->; rewrite h1 /arr8_x.
    seq 2 : (arr4_fp sqy = arr8_y qxy0 * arr8_y qxy0 /\
             arr4_fp stmp = arr8_x qxy0 * arr8_x qxy0 * arr8_x qxy0 /\
             val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val /\
             a1 = stmp /\ b = sqy).
    + rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
      rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
      rcondf 14; [by wp; skip => /> |]; wp; skip => &hr /= [#] hsqy hst hx hy; by rewrite !arr4_set4.
    seq 6 : ((diff = W64.zero <=> K1.on_curve (ECAff (arr8_x qxy0) (arr8_y qxy0))) /\
             val4_arr (arr8_lo qxy0) < P_K1_val /\ val4_arr (arr8_hi qxy0) < P_K1_val).
    + wp; ecall (fp_eq_fp_hoare a1 b); ecall (fp_add_lazy_fp_hoare a1 seven); wp.
      skip => &hr [hsqy [hst [hx [hy [-> ->]]]]].
      split; [by rewrite /= | move=> _ res1 hres1 /= res2 hdiff].
      have h7 : arr4_fp seven{hr}.[0 <- W64.of_int 7].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero] = K1.Fp.inzmod 7.
      * by rewrite /arr4_fp /val4_arr /val4 !Array4.get_setE //= W64.of_uintK W64_mod /W !W64.to_uint0 //=.
      have hc_iff : arr4_fp res1 = arr4_fp sqy{hr} <=> K1.on_curve (ECAff (arr8_x qxy0) (arr8_y qxy0)).
      * by rewrite hres1 K1_on_curve_iff hsqy hst h7 eq_sym.
      by rewrite hdiff hc_iff hx hy.
    + have [hx_pos _] := val4_arr_bounds (arr8_lo qxy0).
      have [hy_pos _] := val4_arr_bounds (arr8_hi qxy0).
      have hne : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
      if; wp; skip => &hr [[hdiff [hx hy]] hcond]; smt().
qed.

lemma pub_point_is_valid_fn_spec (qxy0 : W64.t Array8.t) :
  phoare [ Secp256k1_point_pub.M.pub_point_is_valid_fn :
    qxy = qxy0 ==>
    res = if 0 <= val4_arr (arr8_lo qxy0) < P_K1_val /\
             0 <= val4_arr (arr8_hi qxy0) < P_K1_val /\
             K1.on_curve (ECAff (arr8_x qxy0) (arr8_y qxy0))
          then W64.one else W64.zero
  ] = 1%r.
proof. by conseq pub_point_is_valid_fn_ll (pub_point_is_valid_fn_hoare qxy0). qed.

end section PointDblValid.

section K1PubM2b2.

import K1 K1.Fp K1.Fp.ZModpField.

local lemma arr12_set_lo (r : W64.t Array12.t) (a : W64.t Array4.t) :
  let r' = r.[0 <- a.[0]].[1 <- a.[1]].[2 <- a.[2]].[3 <- a.[3]] in
  arr12_lo r' = a /\ arr12_mid r' = arr12_mid r /\ arr12_hi r' = arr12_hi r.
proof.
  move=> /=; split; [by apply Array4.ext_eq => j hj; rewrite /arr12_lo Array4.initiE //= !Array12.get_setE //=; smt() |].
  split; [by apply Array4.ext_eq => j hj; rewrite /arr12_mid !Array4.initiE //= !Array12.get_setE //=; smt() |].
  by apply Array4.ext_eq => j hj; rewrite /arr12_hi !Array4.initiE //= !Array12.get_setE //=; smt().
qed.

local lemma arr12_set_mid (r : W64.t Array12.t) (a : W64.t Array4.t) :
  let r' = r.[4 <- a.[0]].[5 <- a.[1]].[6 <- a.[2]].[7 <- a.[3]] in
  arr12_lo r' = arr12_lo r /\ arr12_mid r' = a /\ arr12_hi r' = arr12_hi r.
proof.
  move=> /=; split; [by apply Array4.ext_eq => j hj; rewrite /arr12_lo !Array4.initiE //= !Array12.get_setE //=; smt() |].
  split; [by apply Array4.ext_eq => j hj; rewrite /arr12_mid Array4.initiE //= !Array12.get_setE //=; smt() |].
  by apply Array4.ext_eq => j hj; rewrite /arr12_hi !Array4.initiE //= !Array12.get_setE //=; smt().
qed.

local lemma arr12_set_hi (r : W64.t Array12.t) (a : W64.t Array4.t) :
  let r' = r.[8 <- a.[0]].[9 <- a.[1]].[10 <- a.[2]].[11 <- a.[3]] in
  arr12_lo r' = arr12_lo r /\ arr12_mid r' = arr12_mid r /\ arr12_hi r' = a.
proof.
  move=> /=; split; [by apply Array4.ext_eq => j hj; rewrite /arr12_lo !Array4.initiE //= !Array12.get_setE //=; smt() |].
  split; [by apply Array4.ext_eq => j hj; rewrite /arr12_mid !Array4.initiE //= !Array12.get_setE //=; smt() |].
  by apply Array4.ext_eq => j hj; rewrite /arr12_hi Array4.initiE //= !Array12.get_setE //=; smt().
qed.

local lemma arr12_copy_inf_tail (r : W64.t Array12.t) :
  let r' = r.[8 <- W64.one].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] in
  arr12_lo r' = arr12_lo r /\ arr12_mid r' = arr12_mid r /\ arr12_z r' = K1.Fp.one.
proof.
  move=> /=; split; [by apply Array4.ext_eq => j hj; rewrite /arr12_lo !Array4.initiE //= !Array12.get_setE //=; smt() |].
  split; [by apply Array4.ext_eq => j hj; rewrite /arr12_mid !Array4.initiE //= !Array12.get_setE //=; smt() |].
  by rewrite /arr12_z /arr12_hi; apply arr4_fp_one; rewrite Array4.initiE //= !Array12.get_setE //=.
qed.

lemma pub_jac_add_mixed_ll : islossless Secp256k1_point_pub.M.pub_jac_add_mixed.
proof.
  proc.
  seq 26 : true 1%r 1%r 0%r _ (true) => //.
  - wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
    by wp; skip => /#.
  - if.
    + wp; if.
      * while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sqr_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
      * while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
    + seq 2 : true 1%r 1%r 0%r _ (true) => //.
      * while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
      seq 1 : true 1%r 1%r 0%r _ (true) => //.
      * if.
        -- while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
           wp; call fp_mul_s_ll.
           while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
           by wp; skip => /#.
        -- while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
           by wp; skip => /#.
      seq 22 : true 1%r 1%r 0%r _ (true) => //.
      * call fp_is_zero_ll; wp.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_is_zero_ll; wp.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sqr_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
      if.
      * if.
        -- by call pub_jac_dbl_n_ll; wp; skip.
        -- by wp; skip.
      * while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll; call fp_dbl_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sub_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sqr_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_mul_s_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        wp; call fp_sqr_lazy_ll.
        while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip => /#.
        by wp; skip => /#.
qed.

lemma pub_jac_add_mixed_hoare (r0 : W64.t Array12.t) (inf_flags0 : W64.t)
                              (q0 : W64.t Array8.t) (zg0 : W64.t Array4.t) :
  let zgv = arr4_fp zg0 in
  let inf_b = (inf_flags0 `&` W64.one <> W64.zero) in
  let zsc = (inf_flags0 `&` W64.of_int 2 <> W64.zero) in
  let P = if inf_b then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zgv in
  let Q = if zsc then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one zgv in
  zgv <> K1.Fp.zero =>
  (!inf_b => arr12_z r0 <> K1.Fp.zero) =>
  K1.on_curve P =>
  K1.on_curve Q =>
  hoare [ Secp256k1_point_pub.M.pub_jac_add_mixed :
    r = r0 /\ inf_flags = inf_flags0 /\ q = q0 /\ zg = zg0 ==>
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.one => K1.ec_add P Q = ECInf) /\
    (res.`2 = W64.zero =>
       arr12_z res.`1 <> K1.Fp.zero /\
       k1_jac_zg (arr12_x res.`1) (arr12_y res.`1) (arr12_z res.`1) (arr4_fp zg0) = K1.ec_add P Q)
  ].
proof.
  move=> /= hzg hz_ne honP honQ.
  proc.
  pose zg_v := arr4_fp zg0.
  pose inf_b := (inf_flags0 `&` W64.one <> W64.zero).
  pose zsc_b := (inf_flags0 `&` W64.of_int 2 <> W64.zero).
  pose P := if inf_b then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zg_v.
  pose Q := if zsc_b then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one zg_v.
  pose qx := arr8_x q0; pose qy := arr8_y q0.
  seq 26 : (r = r0 /\ sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\
            inf = (inf_flags0 `&` W64.one) /\ zsc = (inf_flags0 `&` W64.of_int 2)).
  - rcondt 22; [by wp; skip |]; rcondt 26; [by wp; skip |];
    rcondt 30; [by wp; skip |]; rcondt 34; [by wp; skip |];
    rcondf 38; [by wp; skip |]; wp; skip => &hr /= [-> [-> [-> ->]]].
    split => //; split; [by apply Array4.ext_eq => i hi; rewrite /arr8_lo Array4.initiE //= !Array4.get_setE //=; smt() |].
    split; [by apply Array4.ext_eq => i hi; rewrite /arr8_hi Array4.initiE //= !Array4.get_setE //=; smt() |].
    by rewrite arr4_set4.
  if.
  - (* inf_b = true *)
    if.
    + (* zsc_b = true *)
      seq 2 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\ a0 = zg0 /\ inf_b /\ zsc_b).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] _ hsqx hsqy hszg hinf hzsc hi_nz hz_nz.
        by rewrite /inf_b /zsc_b arr4_set4 hsqx hsqy hszg -hinf -hzsc hi_nz hz_nz.
      seq 1 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\ arr4_fp a0 = zg_v * zg_v /\ inf_b /\ zsc_b).
      * ecall (fp_sqr_lazy_fp_hoare a0); skip => &hr [-> [-> [-> [-> [hinf hzsc]]]]].
        by split; [rewrite /= | move=> _ res0 ->].
      seq 2 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\ saz2 = a0 /\ arr4_fp saz2 = zg_v * zg_v /\ inf_b /\ zsc_b).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> -> ha hinf hzsc.
        by rewrite arr4_set4 ha.
      seq 1 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\ arr4_fp saz2 = zg_v * zg_v /\
               arr4_fp a0 = zg_v * zg_v * qx /\ inf_b /\ zsc_b).
      * ecall (fp_mul_s_fp_hoare a0 sqx); skip => &hr [-> [-> [-> [-> [ha [hinf hzsc]]]]]].
        by split; [rewrite /= | move=> _ res1 ->; do 4!(split => //); split; [rewrite ha /qx /arr8_x; ring | by split]].
      seq 2 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\ arr4_fp saz2 = zg_v * zg_v /\
               arr12_x r = qx * (zg_v * zg_v) /\ inf_b /\ zsc_b).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> -> ha ha0 hinf hzsc.
        have [hlo _] := arr12_set_lo r{hr} a0{hr}.
        do 4!(split => //); split; [by rewrite /arr12_x hlo ha0; ring | by split].
      seq 2 : (sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\
               arr12_x r = qx * (zg_v * zg_v) /\ a0 = saz2 /\ arr4_fp saz2 = zg_v * zg_v /\ inf_b /\ zsc_b).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] -> -> -> ha hx hinf hzsc.
        by rewrite arr4_set4 ha.
      seq 2 : (arr12_x r = qx * (zg_v * zg_v) /\ arr4_fp a0 = qy * (zg_v * zg_v * zg_v) /\ inf_b /\ zsc_b).
      * ecall (fp_mul_s_fp_hoare a0 sqy); ecall (fp_mul_s_fp_hoare a0 szg).
        skip => &hr [_ [-> [-> [hx [-> [hsaz [hinf hzsc]]]]]]].
        split; [by rewrite /= | move=> _ res1 -> /= res2 ->].
        split => //; split; [by rewrite hsaz /qy /arr8_y /zg_v; ring | by split].
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hx hy hinf hzsc.
      have [hlo [hmid _]] := arr12_set_mid r{hr} a0{hr}.
      pose rm := r{hr}.[4 <- a0{hr}.[0]].[5 <- a0{hr}.[1]].[6 <- a0{hr}.[2]].[7 <- a0{hr}.[3]].
      have [hlo2 [hmid2 hz2]] := arr12_copy_inf_tail rm.
      have h1t : inf_flags0 `&` W64.one <> W64.zero by exact hinf.
      have h2t : inf_flags0 `&` W64.of_int 2 <> W64.zero by exact hzsc.
      have hx' : arr4_fp (arr12_lo r{hr}) = qx * (zg_v * zg_v) by move: hx; rewrite /arr12_x.
      rewrite hz2 /arr12_x /arr12_y hlo2 hmid2 /rm hlo hmid hx' hy.
      split; [by smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0) |].
      split; [by exact oner_neq0 |].
      rewrite ifT 1:h1t // ifT 1:h2t // K1.ec_add_0l /= /k1_jac_zg mul1r -/zg_v.
      have hres := k1_jac_rescale qx qy K1.Fp.one zg_v hzg.
      move: hres; rewrite mul1r => hres.
      by rewrite hres /k1_jac_to_pt ifF 1:oner_neq0 // !mulr1 !divr1.
    + (* zsc_b = false *)
      rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
        rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
        rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] _ hsqx hsqy _ hinf hzsc hi_nz hz_z.
      have h12x : arr12_lo r{hr}.[0 <- sqx{hr}.[0]].[4 <- sqy{hr}.[0]].[1 <- sqx{hr}.[1]].[5 <- sqy{hr}.[1]].[2 <- sqx{hr}.[2]].[6 <- sqy{hr}.[2]].[3 <- sqx{hr}.[3]].[7 <- sqy{hr}.[3]] = arr8_lo q0
        by rewrite hsqx; apply Array4.ext_eq => i hi; rewrite /arr12_lo Array4.initiE //= !Array12.get_setE //=; smt().
      have h12y : arr12_mid r{hr}.[0 <- sqx{hr}.[0]].[4 <- sqy{hr}.[0]].[1 <- sqx{hr}.[1]].[5 <- sqy{hr}.[1]].[2 <- sqx{hr}.[2]].[6 <- sqy{hr}.[2]].[3 <- sqx{hr}.[3]].[7 <- sqy{hr}.[3]] = arr8_hi q0
        by rewrite hsqy; apply Array4.ext_eq => i hi; rewrite /arr12_mid Array4.initiE //= !Array12.get_setE //=; smt().
      pose rm := r{hr}.[0 <- sqx{hr}.[0]].[4 <- sqy{hr}.[0]].[1 <- sqx{hr}.[1]].[5 <- sqy{hr}.[1]].[2 <- sqx{hr}.[2]].[6 <- sqy{hr}.[2]].[3 <- sqx{hr}.[3]].[7 <- sqy{hr}.[3]].
      have [hlo [hmid hz2]] := arr12_copy_inf_tail rm.
      have h1t : inf_flags0 `&` W64.one <> W64.zero by rewrite -hinf hi_nz.
      have h2f : !(inf_flags0 `&` W64.of_int 2 <> W64.zero) by rewrite -hzsc hz_z.
      rewrite hz2 /arr12_x /arr12_y hlo hmid /rm h12x h12y.
      split; [by smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0) |].
      split; [by exact oner_neq0 |].
      by rewrite ifT 1:h1t // ifF 1:h2f // K1.ec_add_0l /= /arr8_x /arr8_y.
  - (* inf_b = false *)
    seq 2 : (r = r0 /\ sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ szg = zg0 /\
             inf = W64.zero /\ !inf_b /\ zsc_b = (inf_flags0 `&` W64.of_int 2 <> W64.zero) /\
             zsc = (inf_flags0 `&` W64.of_int 2) /\
             sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0).
    + rcondt 2; [by wp; skip |]; rcondt 6; [by wp; skip |];
      rcondt 10; [by wp; skip |]; rcondt 14; [by wp; skip |];
      rcondf 18; [by wp; skip |]; wp; skip => &hr /= [#] -> -> -> -> hinf hzsc hni.
      have hni' : inf_flags0 `&` W64.one = W64.zero by move: hni; rewrite hinf.
      have hinf_f : !inf_b by rewrite /inf_b hni'.
      rewrite hni hzsc hinf_f /zsc_b /=.
      split; [by apply Array4.ext_eq => i hi; rewrite /arr12_lo Array4.initiE //= !Array4.get_setE //=; smt() |].
      split; [by apply Array4.ext_eq => i hi; rewrite /arr12_mid Array4.initiE //= !Array4.get_setE //=; smt() |].
      by apply Array4.ext_eq => i hi; rewrite /arr12_hi Array4.initiE //= !Array4.get_setE //=; smt().
    seq 1 : (r = r0 /\ sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\
             sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp saz = (if zsc_b then arr12_z r0 * zg_v else arr12_z r0)).
    + if.
      * seq 2 : (r = r0 /\ sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\
                 sz1 = arr12_hi r0 /\ szg = zg0 /\ inf = W64.zero /\ !inf_b /\ a3 = sz1 /\ zsc_b).
        -- rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
           rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
           rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsqx hsqy hszg hinf hinf_f hz_eq hz_val hsx1 hsy1 hsz1 hzsc.
           by rewrite arr4_set4 hr0 hsqx hsqy hszg hinf hinf_f hsx1 hsy1 hsz1 /=; move: hzsc; rewrite hz_val -hz_eq.
        seq 1 : (r = r0 /\ sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\
                 sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\ arr4_fp a3 = arr12_z r0 * zg_v /\ zsc_b).
        -- ecall (fp_mul_s_fp_hoare a3 szg); skip => &hr [hr0 [hsqx [hsqy [hsx1 [hsy1 [hsz1 [hszg [hinf [hinf_f [ha3 hzsc]]]]]]]]]].
           by split; [rewrite /= | move=> _ res0 ->; rewrite hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f ha3 hsz1 hszg hzsc /arr12_z /zg_v].
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f ha hzsc.
        by rewrite arr4_set4 hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f hzsc /= ha.
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsqx hsqy hszg hinf hinf_f hz_eq hz_val hsx1 hsy1 hsz1 hz_f.
        have hzf : !zsc_b by rewrite /zsc_b -hz_val hz_f.
        by rewrite hzf /= arr4_set4 hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f /arr12_z.
    pose x1 := arr12_x r0; pose y1 := arr12_y r0; pose z1 := arr12_z r0.
    pose az := if zsc_b then z1 * zg_v else z1.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp saz = az /\ arr4_fp a1 = az * az).
    + ecall (fp_sqr_lazy_fp_hoare a1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f hsaz.
      rewrite arr4_set4 hr0 hsqx hsqy hsx1 hsy1 hsz1 hinf hinf_f hsaz.
      by move=> res1 ->.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp saz = az /\ arr4_fp saz2 = az * az /\ arr4_fp a1 = qx * (az * az)).
    + ecall (fp_mul_s_fp_hoare a1 sqx).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz ha.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz ha.
      by move=> res1 ->; do 10!(split => //); rewrite /qx /arr8_x; ring.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp saz = az /\ arr4_fp saz2 = az * az /\ arr4_fp a1 = qx * (az * az) - x1).
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 ha.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 ha /x1.
      by move=> res1 ->; rewrite /arr12_x.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ sqy = arr8_hi q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp saz = az /\ arr4_fp saz2 = az * az /\
             arr4_fp sh = qx * (az * az) - x1 /\
             (hz = W64.zero <=> qx * (az * az) - x1 = K1.Fp.zero)).
    + ecall (fp_is_zero_fp_hoare a1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 ha.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 ha.
      by move=> res1 hhz; rewrite hhz.
    seq 4 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp sh = qx * (az * az) - x1 /\
             (hz = W64.zero <=> qx * (az * az) - x1 = K1.Fp.zero) /\
             arr4_fp a1 = qy * az * (az * az)).
    + ecall (fp_mul_s_fp_hoare a1 sqy); ecall (fp_mul_s_fp_hoare a1 saz2).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 hsh hhz.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hsqy hinf hinf_f hsaz hsaz2 hsh hhz.
      by move=> res1 -> /= res2 ->; rewrite /qy /arr8_y; ring.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp sh = qx * (az * az) - x1 /\
             (hz = W64.zero <=> qx * (az * az) - x1 = K1.Fp.zero) /\
             arr4_fp a1 = qy * az * (az * az) - y1).
    + ecall (fp_sub_lazy_fp_hoare a1 b1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hinf hinf_f hsh hhz ha.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hinf hinf_f hsh hhz ha /y1.
      by move=> res1 ->; rewrite /arr12_y.
    seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\
             sqx = arr8_lo q0 /\ inf = W64.zero /\ !inf_b /\
             arr4_fp sh = qx * (az * az) - x1 /\
             (hz = W64.zero <=> qx * (az * az) - x1 = K1.Fp.zero) /\
             arr4_fp srr = qy * az * (az * az) - y1 /\
             (rz = W64.zero <=> qy * az * (az * az) - y1 = K1.Fp.zero)).
    + ecall (fp_is_zero_fp_hoare a1).
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hsqx hinf hinf_f hsh hhz ha.
      rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hsqx hinf hinf_f hsh hhz ha.
      by move=> res1 hrz; rewrite hrz.
    if.
    + (* hz = 0 -> h = 0 *)
      if.
      * (* rz = 0 -> ec_dbl *)
        ecall (pub_jac_dbl_n_fp_hoare r one zg_v hzg); wp.
        skip => &hr [#] -> _ _ _ _ -> hinf_f hsh hhz hsrr hrz hhz0 hrz0.
        have hz1 : arr12_z r0 <> K1.Fp.zero by apply hz_ne; move: hinf_f; rewrite /inf_b; smt().
        have h1f : !(inf_flags0 `&` W64.one <> W64.zero) by exact hinf_f.
        have honP' : K1.on_curve (k1_jac_zg x1 y1 z1 zg_v)
          by move: honP; rewrite ifF 1:h1f // /x1 /y1 /z1 /zg_v.
        have honQ' : K1.on_curve (if zsc_b then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg_v)
          by move: honQ; rewrite /zsc_b /qx /qy /zg_v.
        split; [by rewrite /= hz1 honP'; smt(W64.to_uint1) | move=> /= _ res1 [hz_res hpt_res]].
        have hm := k1_jac_madd_fp_spec x1 y1 z1 qx qy zg_v zsc_b hz1 hzg honP' honQ'.
        move: hm; rewrite /= -/az => [[hm1 _]].
        have hhe : qx * (az * az) - x1 = K1.Fp.zero by rewrite -hhz.
        have hre : qy * az * (az * az) - y1 = K1.Fp.zero by rewrite -hrz.
        have hm_eq : K1.ec_add (k1_jac_zg x1 y1 z1 zg_v) (if zsc_b then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg_v) = K1.ec_dbl (k1_jac_zg x1 y1 z1 zg_v)
          by apply hm1; rewrite hhe hre.
        split; [by smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0) | split; [exact hz_res |]].
        by rewrite ifF 1:h1f // -/x1 -/y1 -/z1 -/zg_v -/zsc_b -/qx -/qy hm_eq hpt_res -/x1 -/y1 -/z1 K1.ec_mul_2 //.
      * (* rz <> 0 -> ECInf *)
        wp; skip => &hr [#] _ _ _ _ _ _ hinf_f _ hhz _ hrz hhz0 hrz0.
        have hz1 : arr12_z r0 <> K1.Fp.zero by apply hz_ne; move: hinf_f; rewrite /inf_b; smt().
        have h1f : !(inf_flags0 `&` W64.one <> W64.zero) by exact hinf_f.
        have honP' : K1.on_curve (k1_jac_zg x1 y1 z1 zg_v)
          by move: honP; rewrite ifF 1:h1f // /x1 /y1 /z1 /zg_v.
        have honQ' : K1.on_curve (if zsc_b then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg_v)
          by move: honQ; rewrite /zsc_b /qx /qy /zg_v.
        have hm := k1_jac_madd_fp_spec x1 y1 z1 qx qy zg_v zsc_b hz1 hzg honP' honQ'.
        move: hm; rewrite /= -/az => [[_ [hm2 _]]].
        have hhe : qx * (az * az) - x1 = K1.Fp.zero by rewrite -hhz.
        have hre : qy * az * (az * az) - y1 <> K1.Fp.zero by rewrite -hrz.
        have hme : K1.ec_add (k1_jac_zg x1 y1 z1 zg_v) (if zsc_b then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg_v) = ECInf
          by apply hm2; rewrite hhe hre.
        split; [rewrite ifF 1:h1f // -/x1 -/y1 -/z1 -/zg_v -/zsc_b -/qx -/qy; exact hme | by smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0)].
    + (* hz <> 0 -> h <> 0 *)
      seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp a2 = arr4_fp sh * arr4_fp sh).
      * ecall (fp_sqr_lazy_fp_hoare a2).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 _ hinf_w hinf_f hsh hhz hsrr _ hnz1.
        have hhnz : qx * (az * az) - x1 <> K1.Fp.zero by rewrite -hhz hnz1.
        rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hhnz hsh hsrr.
        by move=> res1 ->.
      seq 3 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp shh = arr4_fp sh * arr4_fp sh /\
               arr4_fp a2 = arr4_fp sh * (arr4_fp sh * arr4_fp sh)).
      * ecall (fp_mul_s_fp_hoare a2 sh).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hsh hsrr hhnz ha.
        rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hinf_w hinf_f ha hsh hsrr hhnz.
        by move=> res1 -> /=; ring.
      seq 2 : (r = r0 /\ sx1 = arr12_lo r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp shh = arr4_fp sh * arr4_fp sh /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh)).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hsh hsrr hhnz hshh ha.
        by rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hshh ha hsh hsrr hhnz.
      seq 3 : (r = r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp shh = arr4_fp sh * arr4_fp sh /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp a2 = x1 * (arr4_fp sh * arr4_fp sh)).
      * ecall (fp_mul_s_fp_hoare a2 shh).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hsh hsrr hhnz hshh hshhh.
        rewrite arr4_set4 hr0 hsx1 hsy1 hsz1 hinf_w hinf_f hshhh hshh hsh hsrr hhnz.
        by move=> res1 ->; rewrite /x1 /arr12_x.
      seq 2 : (r = r0 /\ sy1 = arr12_mid r0 /\ sz1 = arr12_hi r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh)).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsy1 hsz1 hinf_w hinf_f hsh hsrr hhnz _ hshhh ha.
        by rewrite arr4_set4 hr0 hsy1 hsz1 hinf_w hinf_f hshhh ha hsh hsrr hhnz.
      seq 3 : (r = r0 /\ sy1 = arr12_mid r0 /\ inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp a2 = z1 * arr4_fp sh).
      * ecall (fp_mul_s_fp_hoare a2 sh).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsy1 hsz1 hinf_w hinf_f hsh hsrr hhnz hshhh hsv.
        rewrite arr4_set4 hr0 hsy1 hsz1 hinf_w hinf_f hshhh hsv hsh hsrr hhnz /z1.
        by move=> res1 ->; rewrite /arr12_z.
      seq 2 : (inf = W64.zero /\ !inf_b /\
               arr4_fp sh = qx * (az * az) - x1 /\ arr4_fp srr = qy * az * (az * az) - y1 /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               arr12_z r = z1 * arr4_fp sh).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hr0 hsy1 hinf_w hinf_f hsh hsrr hhnz hshhh hsv ha.
        have [hlo [hmid hhi]] := arr12_set_hi r0 a2{hr}.
        by rewrite hr0 hinf_w hinf_f hshhh hsv /arr12_z hhi ha hsh hsrr hhnz hsy1 /y1 /arr12_y.
      seq 3 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp srr = qy * az * (az * az) - y1 /\ arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr4_fp a2 = arr4_fp srr * arr4_fp srr).
      * ecall (fp_sqr_lazy_fp_hoare a2).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hsh hsrr hhnz hy1 hshhh hsv hz.
        rewrite arr4_set4 hinf_w hinf_f hz hy1 hshhh hsrr hsv hhnz hsh.
        by move=> res1 ->.
      seq 3 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp srr = qy * az * (az * az) - y1 /\ arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr4_fp a2 = arr4_fp srr * arr4_fp srr - arr4_fp shhh).
      * ecall (fp_sub_lazy_fp_hoare a2 b2).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsrr hsv hhnz hsh ha.
        rewrite !arr4_set4 hinf_w hinf_f ha hz hy1 hshhh hsrr hsv hhnz hsh.
        by move=> res1 ->.
      seq 4 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp srr = qy * az * (az * az) - y1 /\ arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr4_fp a2 = arr4_fp srr * arr4_fp srr - arr4_fp shhh - f2 * arr4_fp sv).
      * ecall (fp_sub_lazy_fp_hoare a2 b2); ecall (fp_dbl_lazy_fp_hoare b2).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsrr hsv hhnz hsh ha.
        rewrite arr4_set4 ha hinf_w hinf_f hz hy1 hsv hshhh hsrr hhnz hsh.
        by move=> res1 -> res2 ->.
      seq 2 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp srr = qy * az * (az * az) - y1 /\ arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr4_fp stmp = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh - f2 * arr4_fp sv /\
               arr12_x r = arr4_fp stmp).
      * rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
          rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
          rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsrr hsv hhnz hsh ha.
        have [hlo [hmid hhi]] := arr12_set_lo r{hr} a2{hr}.
        have hz' : arr4_fp (arr12_hi r{hr}) = z1 * arr4_fp sh{hr} by move: hz; rewrite /arr12_z.
        by rewrite arr4_set4 /arr12_z /arr12_x hhi hlo ha hinf_w hinf_f hz' hy1 hshhh hsv hhnz hsh hsrr.
      seq 4 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr12_x r = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh - f2 * arr4_fp sv /\
               arr4_fp a2 = (arr4_fp sv - arr12_x r) * (qy * az * (az * az) - y1)).
      * ecall (fp_mul_s_fp_hoare a2 srr); ecall (fp_sub_lazy_fp_hoare a2 b2).
        rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
          rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
          rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsrr hsv hhnz hsh hstmp hx_i.
        rewrite !arr4_set4 hx_i hstmp hinf_w hinf_f hz hy1 hshhh hsv hhnz hsh.
        by move=> res1 -> /= res2 ->; rewrite hsrr.
      seq 2 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sy1 = y1 /\ arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr12_x r = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh - f2 * arr4_fp sv /\
               arr4_fp stmp = (arr4_fp sv - arr12_x r) * (qy * az * (az * az) - y1)).
      * rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsv hhnz hsh hx_i ha.
        by rewrite arr4_set4 ha hx_i hinf_w hinf_f hz hy1 hshhh hsv hhnz hsh.
      seq 3 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp stmp = (arr4_fp sv - arr12_x r) * (qy * az * (az * az) - y1) /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr12_x r = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh - f2 * arr4_fp sv /\
               arr4_fp a2 = y1 * arr4_fp shhh).
      * ecall (fp_mul_s_fp_hoare a2 shhh).
        rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
          rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
          rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hy1 hshhh hsv hhnz hsh hx_i hstmp.
        rewrite arr4_set4 hstmp hx_i hinf_w hinf_f hz hshhh hsv hhnz hsh hy1.
        by move=> res1 ->.
      seq 3 : (inf = W64.zero /\ !inf_b /\ arr12_z r = z1 * arr4_fp sh /\
               arr4_fp sv = x1 * (arr4_fp sh * arr4_fp sh) /\
               (qx * (az * az) - x1 <> K1.Fp.zero) /\ arr4_fp sh = qx * (az * az) - x1 /\
               arr4_fp shhh = arr4_fp sh * (arr4_fp sh * arr4_fp sh) /\
               arr12_x r = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh - f2 * arr4_fp sv /\
               arr4_fp a2 = (arr4_fp sv - arr12_x r) * (qy * az * (az * az) - y1) - y1 * arr4_fp shhh).
      * ecall (fp_sub_lazy_fp_hoare a2 b2).
        rcondt 2; [by wp; skip |]; rcondt 5; [by wp; skip |];
          rcondt 8; [by wp; skip |]; rcondt 11; [by wp; skip |];
          rcondf 14; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hstmp hshhh hsv hhnz hsh hx_i ha.
        have hb2_eq : b2{hr}.[0 <- a2{hr}.[0]].[1 <- a2{hr}.[0 <- stmp{hr}.[0]].[1]].[2 <- a2{hr}.[0 <- stmp{hr}.[0]].[1 <- stmp{hr}.[1]].[2]].[3 <- a2{hr}.[0 <- stmp{hr}.[0]].[1 <- stmp{hr}.[1]].[2 <- stmp{hr}.[2]].[3]] = a2{hr}
          by apply Array4.ext_eq => i hi; rewrite !Array4.get_setE //=; smt().
        rewrite hb2_eq arr4_set4 ha hstmp hx_i hinf_w hinf_f hz hsv hshhh hhnz hsh.
        by move=> res1 ->.
      rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |];
        rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |];
        rcondf 10; [by wp; skip |]; wp; skip => &hr /= [#] hinf_w hinf_f hz hsv hhnz hsh hshhh hx_i hy_i.
      have [hlo [hmid hhi]] := arr12_set_mid r{hr} a2{hr}.
      have hz1 : arr12_z r0 <> K1.Fp.zero by apply hz_ne; move: hinf_f; rewrite /inf_b; smt().
      have h1f : !(inf_flags0 `&` W64.one <> W64.zero) by exact hinf_f.
      have honP' : K1.on_curve (k1_jac_zg x1 y1 z1 zg_v)
        by move: honP; rewrite ifF 1:h1f // /x1 /y1 /z1 /zg_v.
      have honQ' : K1.on_curve (if zsc_b then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg_v)
        by move: honQ; rewrite /zsc_b /qx /qy /zg_v.
      have hm := k1_jac_madd_fp_spec x1 y1 z1 qx qy zg_v zsc_b hz1 hzg honP' honQ'.
      move: hm; rewrite /= -/az => [[_ [_ hm3]]].
      have [hz3 hpt3] := hm3 hhnz.
      have hx_i' : arr4_fp (arr12_lo r{hr}) = (qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) - arr4_fp shhh{hr} - f2 * arr4_fp sv{hr}
        by move: hx_i; rewrite /arr12_x.
      have hz' : arr4_fp (arr12_hi r{hr}) = z1 * arr4_fp sh{hr}
        by move: hz; rewrite /arr12_z.
      rewrite /arr12_x /arr12_y /arr12_z hlo hmid hhi hy_i hx_i hx_i' hz' hinf_w hshhh hsv hsh /=.
      split; [by move=> hbad; smt(W64.to_uint_eq W64.to_uint1 W64.to_uint0) |].
      split; first by rewrite /z1 /x1 /qx; exact hz3.
      rewrite ifF 1:h1f // -/x1 -/y1 -/z1 -/zg_v -/zsc_b -/qx -/qy.
      have ->: (x1 * ((qx * (az * az) - x1) * (qx * (az * az) - x1)) -
                ((qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) -
                 (qx * (az * az) - x1) * ((qx * (az * az) - x1) * (qx * (az * az) - x1)) -
                 f2 * (x1 * ((qx * (az * az) - x1) * (qx * (az * az) - x1))))) *
               (qy * az * (az * az) - y1) -
               y1 * ((qx * (az * az) - x1) * ((qx * (az * az) - x1) * (qx * (az * az) - x1))) =
               (qy * az * (az * az) - y1) *
               (x1 * ((qx * (az * az) - x1) * (qx * (az * az) - x1)) -
                ((qy * az * (az * az) - y1) * (qy * az * (az * az) - y1) -
                 (qx * (az * az) - x1) * ((qx * (az * az) - x1) * (qx * (az * az) - x1)) -
                 f2 * (x1 * ((qx * (az * az) - x1) * (qx * (az * az) - x1))))) -
               y1 * ((qx * (az * az) - x1) * ((qx * (az * az) - x1) * (qx * (az * az) - x1))) by ring.
      exact hpt3.
qed.

lemma pub_jac_add_mixed_spec (r0 : W64.t Array12.t) (inf_flags0 : W64.t)
                             (q0 : W64.t Array8.t) (zg0 : W64.t Array4.t) :
  let zgv = arr4_fp zg0 in
  let inf_b = (inf_flags0 `&` W64.one <> W64.zero) in
  let zsc = (inf_flags0 `&` W64.of_int 2 <> W64.zero) in
  let P = if inf_b then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zgv in
  let Q = if zsc then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one zgv in
  zgv <> K1.Fp.zero =>
  (!inf_b => arr12_z r0 <> K1.Fp.zero) =>
  K1.on_curve P =>
  K1.on_curve Q =>
  phoare [ Secp256k1_point_pub.M.pub_jac_add_mixed :
    r = r0 /\ inf_flags = inf_flags0 /\ q = q0 /\ zg = zg0 ==>
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.one => K1.ec_add P Q = ECInf) /\
    (res.`2 = W64.zero =>
       arr12_z res.`1 <> K1.Fp.zero /\
       k1_jac_zg (arr12_x res.`1) (arr12_y res.`1) (arr12_z res.`1) (arr4_fp zg0) = K1.ec_add P Q)
  ] = 1%r.
proof.
  move=> /= hzg hz_ne honP honQ.
  by conseq pub_jac_add_mixed_ll (pub_jac_add_mixed_hoare r0 inf_flags0 q0 zg0 hzg hz_ne honP honQ).
qed.

lemma pub_jac_add_mixed_fp_hoare (r0 : W64.t Array12.t) (inf_flags0 : W64.t)
                                 (q0 : W64.t Array8.t) (zg0 : W64.t Array4.t) :
  let zgv = arr4_fp zg0 in
  let inf_b = (inf_flags0 `&` W64.one <> W64.zero) in
  let zsc = (inf_flags0 `&` W64.of_int 2 <> W64.zero) in
  let P = if inf_b then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) zgv in
  let Q = if zsc then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one zgv in
  hoare [ Secp256k1_point_pub.M.pub_jac_add_mixed :
    r = r0 /\ inf_flags = inf_flags0 /\ q = q0 /\ zg = zg0 /\
    zgv <> K1.Fp.zero /\
    (!inf_b => arr12_z r0 <> K1.Fp.zero) /\
    K1.on_curve P /\
    K1.on_curve Q ==>
    (res.`2 = W64.zero \/ res.`2 = W64.one) /\
    (res.`2 = W64.one => K1.ec_add P Q = ECInf) /\
    (res.`2 = W64.zero =>
       arr12_z res.`1 <> K1.Fp.zero /\
       k1_jac_zg (arr12_x res.`1) (arr12_y res.`1) (arr12_z res.`1) (arr4_fp zg0) = K1.ec_add P Q)
  ].
proof.
  move=> /=.
  case (arr4_fp zg0 <> K1.Fp.zero /\
        (!(inf_flags0 `&` W64.one <> W64.zero) => arr12_z r0 <> K1.Fp.zero) /\
        K1.on_curve (if inf_flags0 `&` W64.one <> W64.zero then ECInf else k1_jac_zg (arr12_x r0) (arr12_y r0) (arr12_z r0) (arr4_fp zg0)) /\
        K1.on_curve (if inf_flags0 `&` W64.of_int 2 <> W64.zero then ECAff (arr8_x q0) (arr8_y q0) else k1_jac_zg (arr8_x q0) (arr8_y q0) K1.Fp.one (arr4_fp zg0))).
  - move=> [hzg [hz_ne [honP honQ]]].
    by conseq (pub_jac_add_mixed_hoare r0 inf_flags0 q0 zg0 hzg hz_ne honP honQ) => //.
  - move=> hneg.
    by conseq (_ : false ==> _) => //; smt().
qed.

end section K1PubM2b2.
