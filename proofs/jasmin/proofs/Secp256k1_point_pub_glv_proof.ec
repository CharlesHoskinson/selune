(* secp256k1_point_pub Layer B2/GLV: split scalar & scalar_neg *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array6 Array8 Array132 Common Primes.
require import EllipticCurve Secp256k1_curve Secp256k1_glv Secp256k1_point_pub Secp256k1_point_pub_field_proof.

import Ring.IntID IntOrder Bigint.

section K1PubM2a1a.

op val2 (a0 a1 : W64.t) : int = W64.to_uint a0 + W * W64.to_uint a1.
op val3 (a0 a1 a2 : W64.t) : int = val2 a0 a1 + W2 * W64.to_uint a2.

lemma val2_bounds (a0 a1 : W64.t) : 0 <= val2 a0 a1 < W2.
proof.
  have ? := to_uint_bound a0; have ? := to_uint_bound a1.
  rewrite /val2 /W2 /W; smt().
qed.

lemma val3_bounds (a0 a1 a2 : W64.t) : 0 <= val3 a0 a1 a2 < W3.
proof.
  have ? := val2_bounds a0 a1; have ? := to_uint_bound a2.
  rewrite /val3 /W3 /W2 /W; smt().
qed.

lemma or3_zero_iff (a b c : W64.t) :
  (((a `|` b) `|` c) = W64.zero) <=> (a = W64.zero /\ b = W64.zero /\ c = W64.zero).
proof.
  have h2 : forall (x y : W64.t), (x `|` y = W64.zero) <=> (x = W64.zero /\ y = W64.zero).
  - move=> x y; split => [h | [-> ->]]; last by rewrite W64.or0w.
    split; apply W64.wordP => i hi; rewrite W64.zerowE //=;
      have := W64.wordP (x `|` y) W64.zero; move=> [h0 _];
      have := h0 h i hi; rewrite W64.orwE W64.zerowE //; smt().
  by rewrite !h2; smt().
qed.

lemma val3_zero_iff (a0 a1 a2 : W64.t) :
  val3 a0 a1 a2 = 0 <=> (a0 = W64.zero /\ a1 = W64.zero /\ a2 = W64.zero).
proof.
  have ? := to_uint_bound a0; have ? := to_uint_bound a1; have ? := to_uint_bound a2.
  rewrite /val3 /val2 /W2 /W !W64.to_uint_eq !W64.to_uint0; smt().
qed.

lemma val4_split22 (x : W64.t Array4.t) :
  val4_arr x = val2 x.[0] x.[1] + W2 * val2 x.[2] x.[3].
proof.
  by rewrite /val4_arr /val4 /val2 /W3 /W2 /W; ring.
qed.

lemma val4_lt_W2_top0 (x : W64.t Array4.t) :
  val4_arr x < W2 =>
  val2 x.[0] x.[1] = val4_arr x /\ x.[2] = W64.zero /\ x.[3] = W64.zero.
proof.
  move=> hlt.
  have ? := val2_bounds x.[0] x.[1]; have ? := to_uint_bound x.[2]; have ? := to_uint_bound x.[3].
  have hup : val2 x.[2] x.[3] = 0 by move: hlt; rewrite val4_split22; smt().
  have h20 : x.[2] = W64.zero /\ x.[3] = W64.zero
    by move: hup; rewrite /val2 !W64.to_uint_eq !W64.to_uint0 /W; smt().
  by rewrite val4_split22 hup /= h20.
qed.

lemma u256_lt_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.u256_lt :
    a = a0 /\ b = b0 ==>
    res = (if val4_arr a0 < val4_arr b0 then W64.one else W64.zero)
  ].
proof. by conseq (u256_lt_spec a0 b0). qed.

lemma u256_lt_ll : islossless Secp256k1_point_pub.M.u256_lt.
proof. by proc; islossless. qed.

lemma array4_copy_val (dst src : W64.t Array4.t) :
  (forall i, 0 <= i < 4 => dst.[i] = src.[i]) => val4_arr dst = val4_arr src.
proof. by move=> h; rewrite /val4_arr /val4 (h 0 _) // (h 1 _) // (h 2 _) // (h 3 _) //. qed.

lemma shrd1_eq_or_m2 (hi lo : W64.t) :
  (SHRD_64 lo hi (W8.of_int 1)).`6 = (lo `>>` W8.of_int 1) `|` (hi `<<` W8.of_int 63).
proof.
  have hdisj : (lo `>>>` 1) `&` (hi `<<<` 63) = W64.zero by apply W64.shrw_shlw_disjoint => //.
  have h1s : W8.to_uint (W8.of_int 1) = 1 by rewrite W8.of_uintK /=.
  have h1 : (SHRD_64 lo hi (W8.of_int 1)).`6 = (lo `>>>` 1) +^ (hi `<<<` 63)
    by rewrite /SHRD_64 /W64.SHIFT.rflags_OF /W64.shift_mask h1s /=.
  rewrite h1 -(W64.shr_shrw 1 lo _) 1:// -(W64.shl_shlw 63 hi _) 1:// W64.orw_xorw.
  have hdisj' : (lo `>>` W8.of_int 1) `&` (hi `<<` W8.of_int 63) = W64.zero
    by rewrite (W64.shr_shrw 1 lo _) 1:// (W64.shl_shlw 63 hi _) 1:// hdisj.
  by rewrite hdisj' W64.xorw0.
qed.

lemma shrd1_val_m2 (hi lo : W64.t) :
  W64.to_uint (SHRD_64 lo hi (W8.of_int 1)).`6 =
  W64.to_uint lo %/ 2 + (W64.to_uint hi %% 2) * (W %/ 2).
proof.
  rewrite shrd1_eq_or_m2.
  have hdisj : (lo `>>` W8.of_int 1) `&` (hi `<<` W8.of_int 63) = W64.zero
    by rewrite (W64.shr_shrw 1 lo _) 1:// (W64.shl_shlw 63 hi _) 1://; apply W64.shrw_shlw_disjoint.
  rewrite (W64.to_uint_orw_disjoint _ _ hdisj) W64.shr_div_le // expr1.
  rewrite (W64.shl_shlw 63 hi _) 1:// W64.to_uint_shl // W64_mod.
  have h2_63 : 2 ^ 63 = W %/ 2 by rewrite /W.
  rewrite h2_63; have := divz_eq (W64.to_uint hi) 2; have := to_uint_bound hi; rewrite /W; smt(modzMDr).
qed.

(* ============================================================================ *)
(* 1. pub_mul_shift_384                                                         *)
(* ============================================================================ *)

lemma pub_mul_shift_384_ll : islossless Secp256k1_point_pub.M.pub_mul_shift_384.
proof. by proc; inline *; islossless. qed.

lemma pub_mul_shift_384_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.pub_mul_shift_384 :
    a = a0 /\ b = b0 ==>
    val2 res.`1 res.`2 = ((val4_arr a0 * val4_arr b0 + pow2_383) %/ pow2_384) %% W2
  ].
proof.
  proc.
  seq 35 : (a1 = a0.[1] /\ a2 = a0.[2] /\ a3 = a0.[3] /\ b = b0 /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint a0.[0] * val4_arr b0).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /=.
    have hm := row0_mul_eq a0.[0] b0.[0] b0.[1] b0.[2] b0.[3].
    move: hm;
    case (MULX_64 a0.[0] b0.[0]) => hi0 r0 /=;
    case (MULX_64 a0.[0] b0.[1]) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 r1 /=;
    case (MULX_64 a0.[0] b0.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 a0.[0] b0.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ heq].
    by rewrite /val4_arr heq.
  seq 38 : (a2 = a0.[2] /\ a3 = a0.[3] /\ b = b0 /\
            W64.to_uint r.[0] + W * val5 r.[1] r.[2] r.[3] r.[4] r.[5] =
            (W64.to_uint a0.[0] + W * W64.to_uint a0.[1]) * val4_arr b0).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] a0.[1]
                 b0.[0] b0.[1] b0.[2] b0.[3].
    move: hm;
    case (MULX_64 a0.[1] b0.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[1] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[2] hi0 false) => of0 t1 /=;
    case (MULX_64 a0.[1] b0.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[3] hi1 of0) => of1 t2 /=;
    case (MULX_64 a0.[1] b0.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[4] hi2 of1) => of2 t3 /=;
    case (MULX_64 a0.[1] b0.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (a3 = a0.[3] /\ b = b0 /\
            W64.to_uint r.[0] + W * W64.to_uint r.[1] + W2 * val5 r.[2] r.[3] r.[4] r.[5] r.[6] =
            (W64.to_uint a0.[0] + W * W64.to_uint a0.[1] + W2 * W64.to_uint a0.[2]) * val4_arr b0).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[2] r{hr}.[3] r{hr}.[4] r{hr}.[5] a0.[2]
                 b0.[0] b0.[1] b0.[2] b0.[3].
    move: hm;
    case (MULX_64 a0.[2] b0.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[2] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[3] hi0 false) => of0 t1 /=;
    case (MULX_64 a0.[2] b0.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[4] hi1 of0) => of1 t2 /=;
    case (MULX_64 a0.[2] b0.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[5] hi2 of1) => of2 t3 /=;
    case (MULX_64 a0.[2] b0.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _13 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (zero = W64.zero /\ val8_arr r = val4_arr a0 * val4_arr b0).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow2.
    rewrite !set0_64E /= /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[3] r{hr}.[4] r{hr}.[5] r{hr}.[6] a0.[3]
                 b0.[0] b0.[1] b0.[2] b0.[3].
    move: hm;
    case (MULX_64 a0.[3] b0.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[3] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[4] hi0 false) => of0 t1 /=;
    case (MULX_64 a0.[3] b0.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[5] hi1 of0) => of1 t2 /=;
    case (MULX_64 a0.[3] b0.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[6] hi2 of1) => of2 t3 /=;
    case (MULX_64 a0.[3] b0.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _18 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
    move: heq hrow2; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  wp; skip => &hr [hz0 hprod] /=.
  rewrite hz0.
  pose rnd_bit := r{hr}.[5] `>>` W8.of_int 63.
  have hrnd : W64.to_uint rnd_bit = W64.to_uint r{hr}.[5] %/ (W %/ 2)
    by rewrite /rnd_bit W64.shr_div_le // /W /=.
  have hrb5 := to_uint_bound r{hr}.[5].
  have ha0 := addc_eq r{hr}.[6] rnd_bit false.
  move: ha0; case (W64.addc r{hr}.[6] rnd_bit false) => cf0 o0 /= ha0'.
  have ha1 := addc_eq r{hr}.[7] W64.zero cf0.
  move: ha1; case (W64.addc r{hr}.[7] W64.zero cf0) => cf1 o1 /= ha1'.
  have hsum_out : val2 o0 o1 + W2 * b2i cf1 = val2 r{hr}.[6] r{hr}.[7] + W64.to_uint rnd_bit.
  - move: ha0' ha1'; rewrite /val2 ?W64.to_uint0 ?b2i0 /W2 /W /=; smt().
  have hv5_bd : 0 <= val5 r{hr}.[0] r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] < W5.
  - have ? := val4_bounds r{hr}.[0] r{hr}.[1] r{hr}.[2] r{hr}.[3]; have ? := to_uint_bound r{hr}.[4].
    rewrite /val5 /W5 /W4 /W3 /W2 /W; smt().
  have hsplit_r : val8_arr r{hr} =
                  val5 r{hr}.[0] r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] +
                  W5 * W64.to_uint r{hr}.[5] +
                  pow2_384 * val2 r{hr}.[6] r{hr}.[7].
  - rewrite /val8_arr /val8 /val5 /val4 /val2 /pow2_384 /W5 /W4 /W3 /W2 /W; ring.
  have h384_e : pow2_384 = W5 * W by rewrite /pow2_384 /W5 /W4 /W3 /W2 /W.
  have h383_e : pow2_383 = W5 * (W %/ 2) by rewrite /pow2_383 /pow2_384 /W5 /W4 /W3 /W2 /W.
  have hdiv : (val4_arr a0 * val4_arr b0 + pow2_383) %/ pow2_384 =
              val2 r{hr}.[6] r{hr}.[7] + W64.to_uint rnd_bit.
  - have hnum : val4_arr a0 * val4_arr b0 + pow2_383 =
                pow2_384 * (val2 r{hr}.[6] r{hr}.[7] + W64.to_uint rnd_bit) +
                (val5 r{hr}.[0] r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] +
                 W5 * (W64.to_uint r{hr}.[5] + W %/ 2 - W * W64.to_uint rnd_bit)).
    + rewrite -hprod hsplit_r h383_e h384_e; ring.
    have hrem_bd : 0 <= val5 r{hr}.[0] r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] +
                        W5 * (W64.to_uint r{hr}.[5] + W %/ 2 - W * W64.to_uint rnd_bit) < pow2_384.
    + move: hv5_bd hrb5 hrnd; rewrite h384_e /W5 /W4 /W3 /W2 /W; smt().
    rewrite hnum (mulrC pow2_384) divzMDl; first smt(pow2_384_pos).
    by rewrite divz_small; [smt(pow2_384_pos) | ring].
  have hval_out : val2 o0 o1 = (val2 o0 o1) %% W2 by rewrite modz_small; smt(val2_bounds).
  rewrite hdiv.
  have ->: val2 r{hr}.[6] r{hr}.[7] + W64.to_uint rnd_bit = val2 o0 o1 + b2i cf1 * W2 by smt().
  by rewrite modzMDr -hval_out.
qed.

lemma pub_mul_shift_384_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.pub_mul_shift_384 :
    a = a0 /\ b = b0 ==>
    val2 res.`1 res.`2 = ((val4_arr a0 * val4_arr b0 + pow2_383) %/ pow2_384) %% W2
  ] = 1%r.
proof.
  by conseq (: true ==> true) (pub_mul_shift_384_hoare a0 b0) => //; exact pub_mul_shift_384_ll.
qed.

(* ============================================================================ *)
(* 2. pub_mul_128x128                                                           *)
(* ============================================================================ *)

lemma pub_mul_128x128_ll : islossless Secp256k1_point_pub.M.pub_mul_128x128.
proof. by proc; inline *; islossless. qed.

lemma pub_mul_128x128_hoare (x0 x1 y0 y1 : W64.t) :
  hoare [ Secp256k1_point_pub.M.pub_mul_128x128 :
    a0 = x0 /\ a1 = x1 /\ b0 = y0 /\ b1 = y1 ==>
    val4_arr res = val2 x0 x1 * val2 y0 y1
  ].
proof.
  proc; inline Secp256k1_point_pub.M.mulx_u64; wp; skip => />.
  rewrite !set0_64E /= /val4_arr /val4 !get_setE //=.
  have hm00 := mulx_eq x0 y0; move: hm00; case (MULX_64 x0 y0) => hi00 lo00 /= e00.
  have hm01 := mulx_eq x0 y1; move: hm01; case (MULX_64 x0 y1) => hi01 lo01 /= e01.
  have hm10 := mulx_eq x1 y0; move: hm10; case (MULX_64 x1 y0) => hi10 lo10 /= e10.
  have hm11 := mulx_eq x1 y1; move: hm11; case (MULX_64 x1 y1) => hi11 lo11 /= e11.
  rewrite /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
  have ha1 := addc_eq hi00 lo01 false; move: ha1; case (W64.addc hi00 lo01 false) => c1 u1 /= ea1.
  have ha2 := addc_eq hi01 W64.zero c1; move: ha2; case (W64.addc hi01 W64.zero c1) => c2 u2 /= ea2.
  have ha3 := addc_eq u1 lo10 false; move: ha3; case (W64.addc u1 lo10 false) => c3 o1 /= ea3.
  have ho1 := addc_eq u2 hi10 false; move: ho1; case (W64.addc u2 hi10 false) => ocf1 t2 /= eo1.
  have ha4 := addc_eq t2 lo11 c3; move: ha4; case (W64.addc t2 lo11 c3) => c4 o2 /= ea4.
  have ho2 := addc_eq W64.zero hi11 ocf1; move: ho2; case (W64.addc W64.zero hi11 ocf1) => ocf2 t3 /= eo2.
  have ha5 := addc_eq t3 W64.zero c4; move: ha5; case (W64.addc t3 W64.zero c4) => c5 o3 /= ea5.
  have hrow0 : W64.to_uint lo00 + W * W64.to_uint u1 + W2 * W64.to_uint u2 + W3 * b2i c2 =
               W64.to_uint x0 * (W64.to_uint y0 + W * W64.to_uint y1)
    by move: e00 e01 ea1 ea2; rewrite ?W64.to_uint0 ?b2i0 /W3 /W2 /W /=; smt().
  have hc2 : !c2.
  - have ? := to_uint_bound x0; have ? := to_uint_bound y0; have ? := to_uint_bound y1.
    have ? := to_uint_bound lo00; have ? := to_uint_bound u1; have ? := to_uint_bound u2.
    move: hrow0; rewrite /W3 /W2 /W /b2i; smt().
  have hrow0' : W64.to_uint lo00 + W * W64.to_uint u1 + W2 * W64.to_uint u2 =
                W64.to_uint x0 * (W64.to_uint y0 + W * W64.to_uint y1)
    by move: hrow0; rewrite hc2 b2i0 /=.
  have hsum :
    W64.to_uint lo00 + W * W64.to_uint o1 + W2 * W64.to_uint o2 + W3 * W64.to_uint o3 +
    W4 * (b2i ocf2 + b2i c5) =
    val2 x0 x1 * val2 y0 y1.
  - move: hrow0' e10 e11 ea3 eo1 ea4 eo2 ea5.
    rewrite /val2 ?W64.to_uint0 ?b2i0 /W4 /W3 /W2 /W /=; smt().
  have hprod_lt : val2 x0 x1 * val2 y0 y1 < W4.
  - have ? := val2_bounds x0 x1; have ? := val2_bounds y0 y1; rewrite /W4; smt().
  have hres_ge : 0 <= W64.to_uint lo00 + W * W64.to_uint o1 + W2 * W64.to_uint o2 + W3 * W64.to_uint o3.
  - have ? := to_uint_bound lo00; have ? := to_uint_bound o1; have ? := to_uint_bound o2; have ? := to_uint_bound o3.
    rewrite /W3 /W2 /W; smt().
  have hcarries : b2i ocf2 + b2i c5 = 0.
  - move: hsum hprod_lt hres_ge; rewrite /b2i /W4 /W3 /W2 /W; smt().
  move: hsum; rewrite hcarries /=; smt().
qed.

lemma pub_mul_128x128_spec (x0 x1 y0 y1 : W64.t) :
  phoare [ Secp256k1_point_pub.M.pub_mul_128x128 :
    a0 = x0 /\ a1 = x1 /\ b0 = y0 /\ b1 = y1 ==>
    val4_arr res = val2 x0 x1 * val2 y0 y1
  ] = 1%r.
proof.
  by conseq (: true ==> true) (pub_mul_128x128_hoare x0 x1 y0 y1) => //; exact pub_mul_128x128_ll.
qed.

(* ============================================================================ *)
end section K1PubM2a1a.

section K1PubM2a1b.

(* 3. pub_glv_split_fn                                                          *)
(* ============================================================================ *)

lemma pub_glv_split_fn_ll : islossless Secp256k1_point_pub.M.pub_glv_split_fn.
proof.
  proc.
  seq 65 : true 1%r 1%r 0%r _ (true) => //.
  - seq 58 : true 1%r 1%r 0%r _ (true) => //.
    + seq 41 : true 1%r 1%r 0%r _ (true) => //.
      * seq 29 : true 1%r 1%r 0%r _ (true) => //.
        -- while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |
             wp; call pub_mul_128x128_ll; wp; call pub_mul_shift_384_ll;
             wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | by wp; skip => />; smt()]].
        -- while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() |
             wp; call pub_mul_128x128_ll; wp; call pub_mul_shift_384_ll;
             wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | by wp; skip => />; smt()]].
      * seq 15 : true 1%r 1%r 0%r _ (true) => //.
        -- seq 7 : true 1%r 1%r 0%r _ (true) => //.
           ++ wp; call u256_lt_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | by wp; skip => />; smt()].
           ++ seq 1 : true 1%r 1%r 0%r _ (true) => //.
              ** if; [by wp; skip => // | by wp; skip => //].
              ** while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; call fn_mul_pub_fn_ll; by wp; skip => />; smt()].
        -- seq 1 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
           if.
           ++ while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; call fn_add_inner_ll; by wp; skip => />; smt()].
           ++ while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; call fn_sub_inner_ll; by wp; skip => />; smt()].
    + wp; call u256_lt_ll; wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | by wp; skip => />; smt()].
  - wp; if; [wp; call fn_sub_inner_ll; by wp; skip => />; smt() | by wp; skip => //].
qed.

local op glv_c1 (kv : int) = (kv * K1_G1_val + pow2_383) %/ pow2_384.
local op glv_c2 (kv : int) = (kv * K1_G2_val + pow2_383) %/ pow2_384.
local op glv_p1 (kv : int) = glv_c1 kv * K1_MB1_val.
local op glv_p2 (kv : int) = glv_c2 kv * K1_B2_val.
local op glv_neg2 (kv : int) = glv_p1 kv < glv_p2 kv.
local op glv_abs2 (kv : int) = if glv_neg2 kv then glv_p2 kv - glv_p1 kv else glv_p1 kv - glv_p2 kv.
local op glv_r2lam (kv : int) = (glv_abs2 kv * K1_LAM_val) %% N_K1_val.
local op glv_r1mod (kv : int) = (if glv_neg2 kv then kv + glv_r2lam kv else kv - glv_r2lam kv) %% N_K1_val.
local op glv_neg1 (kv : int) = K1_HN_val < glv_r1mod kv.
local op glv_abs1 (kv : int) = if glv_neg1 kv then (0 - glv_r1mod kv) %% N_K1_val else glv_r1mod kv.

local lemma glv_split_summary (kv : int) :
  0 <= kv < N_K1_val =>
  0 <= glv_c1 kv < W2 /\
  0 <= glv_c2 kv < W2 /\
  0 <= glv_abs2 kv < W2 /\
  0 <= glv_abs1 kv < W2 /\
  ((if glv_neg1 kv then -(glv_abs1 kv) else glv_abs1 kv) +
   (if glv_neg2 kv then -(glv_abs2 kv) else glv_abs2 kv) * K1_LAM_val) %% N_K1_val = kv.
proof.
  move=> hkv.
  have h := k1_glv_split_math kv hkv.
  move: h.
  have <- : glv_c1 kv = (kv * K1_G1_val + pow2_383) %/ pow2_384 by done.
  have <- : glv_c2 kv = (kv * K1_G2_val + pow2_383) %/ pow2_384 by done.
  rewrite /= -/(glv_p1 kv) -/(glv_p2 kv) -/(glv_neg2 kv) -/(glv_abs2 kv) -/(glv_r2lam kv) -/(glv_r1mod kv) -/(glv_neg1 kv) -/(glv_abs1 kv).
  move=> [h1 [h2 [_ [_ [hr2 [hr1 [_ [ha2 [ha1 [_ [_ [_ [_ hcong]]]]]]]]]]]]].
  smt().
qed.

lemma pub_glv_split_fn_hoare (out0 : W64.t Array6.t) (kp0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.pub_glv_split_fn :
    out = out0 /\ kp = kp0 /\ val4_arr kp0 < N_K1_val ==>
    (res.[0] = W64.zero \/ res.[0] = W64.one) /\
    (res.[3] = W64.zero \/ res.[3] = W64.one) /\
    (let k1 = val2 res.[1] res.[2] in
     let k2 = val2 res.[4] res.[5] in
     let s1 = if res.[0] <> W64.zero then -k1 else k1 in
     let s2 = if res.[3] <> W64.zero then -k2 else k2 in
     (s1 + s2 * K1_LAM_val) %% N_K1_val = val4_arr kp0)
  ].
proof.
  proc.
  pose kv := val4_arr kp0.
  seq 41 : (sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_p1 kv /\ val4_arr p2 = glv_p2 kv).
  - seq 29 : (sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_p1 kv).
    + while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr p1 = glv_p1 kv /\
             (forall i, 0 <= i < j => sp1.[i] = p1.[i])).
      * wp; skip => &hr [[hj [hsk [hkv [hp1 hcp]]]] hlt];
          split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hp1 | move=> i hi; rewrite Array4.get_setE; smt()]]]].
      * wp; ecall (pub_mul_128x128_hoare c0 c1 b0 b1).
        wp; ecall (pub_mul_shift_384_hoare k sg).
        wp; while (0 <= j <= 4 /\ kp = kp0 /\ val4_arr kp0 < N_K1_val /\
                   (forall i, 0 <= i < j => k.[i] = kp0.[i] /\ sk.[i] = kp0.[i])).
        -- wp; skip => &hr [[hj [hkp [hkv hcp]]] hlt];
             split; [smt() | split; [exact hkp | split; [exact hkv | move=> i hi; rewrite hkp !Array4.get_setE; smt()]]].
        -- wp; skip => &hr [_ [-> hkv]] /=.
           have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
           have [hc1_bd _] := glv_split_summary kv hkv_bd.
           split; [smt() |].
           move=> j1 k1 sk1 hj1_ge [hj1 [hkv1 hcp1]].
           have hk1 : k1 = kp0 by apply Array4.ext_eq => i hi; have [? _] := hcp1 i _; smt().
           have hsk1 : sk1 = kp0 by apply Array4.ext_eq => i hi; have [_ ?] := hcp1 i _; smt().
           have hsg1 :
             val4_arr sg{hr}.[0 <- W64.of_int 16758774485344825393]
                             .[1 <- W64.of_int 4443515802769476223]
                             .[2 <- W64.of_int 16747920425669159701]
                             .[3 <- W64.of_int 3496713202691238861] = K1_G1_val
             by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.of_uintK !W64_mod /W /W3 /W2 /K1_G1_val.
           have hb1 : val2 (W64.of_int 8022177200260244675) (W64.of_int 16448129721693014056) = K1_MB1_val
             by rewrite /val2 !W64.of_uintK !W64_mod /W /K1_MB1_val.
           move=> res_c hrc1 /=.
           move=> rp1 hp1_eq /=.
           have hres_c1 : val2 res_c.`1 res_c.`2 = glv_c1 kv.
           -- rewrite hrc1 hsg1 hk1 -/kv; move: hc1_bd; rewrite /glv_c1 => hc1_bd; by rewrite modz_small.
           have hrp1_v : val4_arr rp1 = glv_p1 kv by rewrite hp1_eq hres_c1 hb1 /glv_p1.
           split; [rewrite hsk1 hkv1 hrp1_v /=; smt() |].
           move=> j2 sp1_1 hj2_ge [hj2 [hsk2 [hkv2 [hrp1 hsp1]]]].
           have hsp1_eq : val4_arr sp1_1 = val4_arr rp1
             by apply array4_copy_val => i hi; apply (hsp1 i _); smt().
           by rewrite hsp1_eq hrp1 hsk2 hkv2.
    + while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_p1 kv /\
             val4_arr p2 = glv_p2 kv /\ (forall i, 0 <= i < j => sp2.[i] = p2.[i])).
      * wp; skip => &hr [[hj [hsk [hkv [hsp1 [hp2 hcp]]]]] hlt];
          split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hsp1 | split; [exact hp2 | move=> i hi; rewrite Array4.get_setE; smt()]]]]].
      * wp; ecall (pub_mul_128x128_hoare c0 c1 b0 b1).
        wp; ecall (pub_mul_shift_384_hoare k sg).
        wp; while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_p1 kv /\
                   (forall i, 0 <= i < j => k.[i] = sk.[i])).
        -- wp; skip => &hr [[hj [hsk [hkv [hsp1 hcp]]]] hlt];
             split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hsp1 | move=> i hi; rewrite Array4.get_setE; smt()]]]].
        -- wp; skip => &hr [hsk [hkv hsp1]] /=.
           have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
           have [_ [hc2_bd _]] := glv_split_summary kv hkv_bd.
           split; [smt() |].
           move=> j1 k1 hj1_ge [hj1 [hsk1 [hkv1 [hsp1_1 hk1]]]].
           have hk1_eq : k1 = kp0 by apply Array4.ext_eq => i hi; rewrite hk1 ?hsk1; smt().
           have hsg2 :
             val4_arr sg{hr}.[0 <- W64.of_int 1545214808910233457]
                             .[1 <- W64.of_int 2455034284347819718]
                             .[2 <- W64.of_int 8022177200260244676]
                             .[3 <- W64.of_int 16448129721693014056] = K1_G2_val
             by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.of_uintK !W64_mod /W /W3 /W2 /K1_G2_val.
           have hb2 : val2 (W64.of_int 16747920425669159701) (W64.of_int 3496713202691238861) = K1_B2_val
             by rewrite /val2 !W64.of_uintK !W64_mod /W /K1_B2_val.
           move=> res_c hrc2 /=.
           move=> rp2 hp2_eq /=.
           have hres_c2 : val2 res_c.`1 res_c.`2 = glv_c2 kv.
           -- rewrite hrc2 hsg2 hk1_eq -/kv; move: hc2_bd; rewrite /glv_c2 => hc2_bd; by rewrite modz_small.
           have hrp2_v : val4_arr rp2 = glv_p2 kv by rewrite hp2_eq hres_c2 hb2 /glv_p2.
           split; [rewrite hsk1 hkv1 hsp1_1 hrp2_v /=; smt() |].
           move=> j2 sp2_1 hj2_ge [hj2 [hsk2 [hkv2 [hsp1_2 [hrp2 hsp2]]]]].
           have hsp2_eq : val4_arr sp2_1 = val4_arr rp2
             by apply array4_copy_val => i hi; apply (hsp2 i _); smt().
           by rewrite hrp2 hsk2 hkv2 hsp1_2.
  - seq 17 : (
      sk = kp0 /\ val4_arr kp0 < N_K1_val /\
      val4_arr sp1 = glv_r1mod kv /\
      out.[3] = (if glv_neg2 kv then W64.one else W64.zero) /\
      val2 out.[4] out.[5] = glv_abs2 kv
    ).
    + seq 15 : (
        sk = kp0 /\ val4_arr kp0 < N_K1_val /\
        s_neg2 = (if glv_neg2 kv then W64.one else W64.zero) /\
        out.[3] = s_neg2 /\
        val2 out.[4] out.[5] = glv_abs2 kv /\
        k = kp0 /\ val4_arr r2 = glv_r2lam kv
      ).
      * while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\
               s_neg2 = (if glv_neg2 kv then W64.one else W64.zero) /\
               out.[3] = s_neg2 /\ val2 out.[4] out.[5] = glv_abs2 kv /\
               val4_arr sr2out = glv_r2lam kv /\ (forall i, 0 <= i < j => k.[i] = sk.[i] /\ r2.[i] = sr2out.[i])).
        -- wp; skip => &hr [[hj [hsk [hkv [hsn2 [ho3 [ho45 [hsr hcp]]]]]]] hlt];
             split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hsn2 | split; [exact ho3 | split; [exact ho45 | split; [exact hsr | move=> i hi; rewrite !Array4.get_setE; smt()]]]]]]].
        -- wp; ecall (fn_mul_pub_fn_hoare pr2o pr2 plam).
           seq 8 : (
             sk = kp0 /\ val4_arr kp0 < N_K1_val /\
             s_neg2 = (if glv_neg2 kv then W64.one else W64.zero) /\
             out.[3] = s_neg2 /\ val2 out.[4] out.[5] = glv_abs2 kv /\
             val4_arr sr2 = glv_abs2 kv /\
             val4_arr slam = K1_LAM_val
           ).
           ++ seq 7 : (
                sk = kp0 /\ val4_arr kp0 < N_K1_val /\
                val4_arr p1 = glv_p1 kv /\ val4_arr p2 = glv_p2 kv /\
                val4_arr slam = K1_LAM_val /\
                lt = (if glv_neg2 kv then W64.one else W64.zero)
              ).
              ** wp; ecall (u256_lt_hoare p1 p2).
                 while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_p1 kv /\
                        val4_arr p2 = glv_p2 kv /\ (forall i, 0 <= i < j => p1.[i] = sp1.[i])).
                 --- wp; skip => &hr [[hj [hsk [hkv [hsp1 [hp2 hcp]]]]] hlt];
                       split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hsp1 | split; [exact hp2 | move=> i hi; rewrite Array4.get_setE; smt()]]]]].
                 --- wp; skip => &hr [hsk [hkv [hsp1 hp2]]] /=.
                     split; [smt() |].
                     move=> j1 p1_1 hj1_ge [hj1 [hsk1 [hkv1 [hsp1_1 [hp2_1 hp1_1]]]]].
                     have hp1_eq : val4_arr p1_1 = glv_p1 kv
                       by rewrite -hsp1_1; apply array4_copy_val => i hi; apply (hp1_1 i _); smt().
                     move=> rlt ->.
                     have hslam :
                       val4_arr slam{hr}.[0 <- W64.of_int 16069571880186789234]
                                        .[1 <- W64.of_int 1310022930574435960]
                                        .[2 <- W64.of_int 11900229862571533402]
                                        .[3 <- W64.of_int 6008836872998760672] = K1_LAM_val
                       by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.of_uintK !W64_mod /W /W3 /W2 /K1_LAM_val.
                     by rewrite hsk1 hkv1 hp1_eq hp2_1 hslam /glv_neg2.
              ** if.
                 --- wp; skip => &hr [[hsk [hkv [hp1 [hp2 [hslam hlt]]]]] hc] /=.
                     have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
                     have [_ [_ [habs2_lt _]]] := glv_split_summary kv hkv_bd.
                     have hneg2 : glv_neg2 kv by move: hlt hc; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
                     have hc1 := subc_eq p2{hr}.[0] p1{hr}.[0] false.
                     move: hc1; case (W64.subc p2{hr}.[0] p1{hr}.[0] false) => cf0 c0 /= hc1'.
                     have hc2 := subc_eq p2{hr}.[1] p1{hr}.[1] cf0.
                     move: hc2; case (W64.subc p2{hr}.[1] p1{hr}.[1] cf0) => cf1 c1 /= hc2'.
                     have hdiff2 : val2 c0 c1 - W2 * b2i cf1 = val2 p2{hr}.[0] p2{hr}.[1] - val2 p1{hr}.[0] p1{hr}.[1]
                       by move: hc1' hc2'; rewrite /val2 ?b2i0 /W2 /W /=; smt().
                     have hdiff4 : glv_abs2 kv = val4_arr p2{hr} - val4_arr p1{hr}
                       by rewrite /glv_abs2 hneg2 /= hp1 hp2.
                     have hmod2 : val2 c0 c1 = glv_abs2 kv.
                     +++ have hdif : val2 c0 c1 - glv_abs2 kv = W2 * (b2i cf1 - (val2 p2{hr}.[2] p2{hr}.[3] - val2 p1{hr}.[2] p1{hr}.[3]))
                           by move: hdiff2 hdiff4; rewrite !val4_split22; smt().
                         have := val2_bounds c0 c1; move: hdif habs2_lt; smt().
                     have hsr2_val : val4_arr sr2{hr}.[0 <- c0].[1 <- c1].[2 <- W64.zero].[3 <- W64.zero] = glv_abs2 kv
                       by rewrite val4_split22 ?Array4.get_setE //= hmod2 /val2 !W64.to_uint0 /=; ring.
                     by rewrite hneg2 /= ?Array6.get_setE // ?hsk ?hkv ?hmod2 ?hsr2_val ?hslam.
                 --- wp; skip => &hr [[hsk [hkv [hp1 [hp2 [hslam hlt]]]]] hc] /=.
                     have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
                     have [_ [_ [habs2_lt _]]] := glv_split_summary kv hkv_bd.
                     have hneg2f : glv_neg2 kv = false by move: hlt hc; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
                     have hc1 := subc_eq p1{hr}.[0] p2{hr}.[0] false.
                     move: hc1; case (W64.subc p1{hr}.[0] p2{hr}.[0] false) => cf0 c0 /= hc1'.
                     have hc2 := subc_eq p1{hr}.[1] p2{hr}.[1] cf0.
                     move: hc2; case (W64.subc p1{hr}.[1] p2{hr}.[1] cf0) => cf1 c1 /= hc2'.
                     have hdiff2 : val2 c0 c1 - W2 * b2i cf1 = val2 p1{hr}.[0] p1{hr}.[1] - val2 p2{hr}.[0] p2{hr}.[1]
                       by move: hc1' hc2'; rewrite /val2 ?b2i0 /W2 /W /=; smt().
                     have hdiff4 : glv_abs2 kv = val4_arr p1{hr} - val4_arr p2{hr}
                       by rewrite /glv_abs2 hneg2f /= hp1 hp2.
                     have hmod2 : val2 c0 c1 = glv_abs2 kv.
                     +++ have hdif : val2 c0 c1 - glv_abs2 kv = W2 * (b2i cf1 - (val2 p1{hr}.[2] p1{hr}.[3] - val2 p2{hr}.[2] p2{hr}.[3]))
                           by move: hdiff2 hdiff4; rewrite !val4_split22; smt().
                         have := val2_bounds c0 c1; move: hdif habs2_lt; smt().
                     have hsr2_val : val4_arr sr2{hr}.[0 <- c0].[1 <- c1].[2 <- W64.zero].[3 <- W64.zero] = glv_abs2 kv
                       by rewrite val4_split22 ?Array4.get_setE //= hmod2 /val2 !W64.to_uint0 /=; ring.
                     by rewrite hneg2f /= ?Array6.get_setE // ?hsk ?hkv ?hmod2 ?hsr2_val ?hslam.
           ++ wp; skip => &hr [hsk [hkv [hsn2 [ho3 [ho45 [hsr2 hslam]]]]]] /=.
              move=> sr2out1 [hbd_out hval_out] /=.
              have hsr2out_v : val4_arr sr2out1 = glv_r2lam kv by rewrite /glv_r2lam hval_out hsr2 hslam.
              split; [by rewrite hsk hkv hsn2 ho3 ho45 hsr2out_v /=; smt() |].
              move=> j1 k1 r2_1 hj1_ge [hj1 [hsk1 [hkv1 [hsn2_1 [ho3_1 [ho45_1 [hsr1 hcp1]]]]]]].
              have hk1_eq : k1 = kp0 by apply Array4.ext_eq => i hi; have [? _] := hcp1 i _; smt().
              have hr2_eq : val4_arr r2_1 = glv_r2lam kv.
              --- have ->: val4_arr r2_1 = val4_arr sr2out1
                    by apply array4_copy_val => i hi; have [_ ?] := hcp1 i _; smt().
                  exact hsr1.
              by rewrite hk1_eq hkv1 hsn2_1 ho3_1 ho45_1 hr2_eq.
      * seq 1 : (
          sk = kp0 /\ val4_arr kp0 < N_K1_val /\
          s_neg2 = (if glv_neg2 kv then W64.one else W64.zero) /\
          neg2 = s_neg2 /\
          out.[3] = s_neg2 /\
          val2 out.[4] out.[5] = glv_abs2 kv /\
          k = kp0 /\ val4_arr r2 = glv_r2lam kv
        ); first by wp; skip => &hr [#].
        if.
        -- while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\
                  out.[3] = (if glv_neg2 kv then W64.one else W64.zero) /\
                  val2 out.[4] out.[5] = glv_abs2 kv /\ val4_arr r1 = glv_r1mod kv /\
                  (forall i, 0 <= i < j => sp1.[i] = r1.[i])).
           ++ wp; skip => &hr [[hj [hsk [hkv [ho3 [ho45 [hr1 hcp]]]]]] hlt];
                split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact ho3 | split; [exact ho45 | split; [exact hr1 | move=> i hi; rewrite Array4.get_setE; smt()]]]]]].
           ++ wp; ecall (fn_add_inner_hoare k r2).
              skip => &hr [[hsk [hkv [hsn2 [hneg2eq [ho3 [ho45 [hk hr2]]]]]]] hnz] /=.
              have hsum_bd : val4_arr k{hr} + val4_arr r2{hr} < W4 + N_K1_val
                by rewrite hk hr2 /glv_r2lam /N_K1_val /W4 /W3 /W2 /W; smt(modz_cmp).
              split; first by rewrite hsum_bd.
              move=> _ r1_1 [hr1_bd hr1_val] /=.
              have hneg2 : glv_neg2 kv by move: hnz hneg2eq hsn2; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
              split; first by rewrite ?hsk ?hkv ?ho3 ?hsn2 ?ho45 /glv_r1mod hneg2 /= hr1_val hk hr2 /kv; smt(modzDmr modzNm modzDm).
              move=> j1 sp1_1 hj1_ge [hj1 [hsk1 [hkv1 [ho3_1 [ho45_1 [hr1_1 hsp1_1]]]]]].
              have hsp1_eq : val4_arr sp1_1 = glv_r1mod kv
                by rewrite -hr1_1; apply array4_copy_val => i hi; apply (hsp1_1 i _); smt().
              by rewrite hsk1 hkv1 hsp1_eq ho3_1 ho45_1.
        -- while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\
                  out.[3] = (if glv_neg2 kv then W64.one else W64.zero) /\
                  val2 out.[4] out.[5] = glv_abs2 kv /\ val4_arr r1 = glv_r1mod kv /\
                  (forall i, 0 <= i < j => sp1.[i] = r1.[i])).
           ++ wp; skip => &hr [[hj [hsk [hkv [ho3 [ho45 [hr1 hcp]]]]]] hlt];
                split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact ho3 | split; [exact ho45 | split; [exact hr1 | move=> i hi; rewrite Array4.get_setE; smt()]]]]]].
           ++ wp; ecall (fn_sub_inner_hoare k r2).
              skip => &hr [[hsk [hkv [hsn2 [hneg2eq [ho3 [ho45 [hk hr2]]]]]]] hz] /=.
              have hsub_bd : val4_arr r2{hr} <= val4_arr k{hr} + N_K1_val
                by have := val4_arr_bounds kp0; rewrite hk hr2 /glv_r2lam /N_K1_val /W4 /W3 /W2 /W; smt(modz_cmp).
              split; first by rewrite hsub_bd.
              move=> _ r1_1 [hr1_bd hr1_val] /=.
              have hneg2f : glv_neg2 kv = false by move: hz hneg2eq hsn2; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
              split; first by rewrite ?hsk ?hkv ?ho3 ?hsn2 ?ho45 /glv_r1mod hneg2f /= hr1_val hk hr2 /kv; smt(modzDmr modzNm modzDm).
              move=> j1 sp1_1 hj1_ge [hj1 [hsk1 [hkv1 [ho3_1 [ho45_1 [hr1_1 hsp1_1]]]]]].
              have hsp1_eq : val4_arr sp1_1 = glv_r1mod kv
                by rewrite -hr1_1; apply array4_copy_val => i hi; apply (hsp1_1 i _); smt().
              by rewrite hsk1 hkv1 hsp1_eq ho3_1 ho45_1.
    + seq 7 : (
        sk = kp0 /\ val4_arr kp0 < N_K1_val /\
        val4_arr p1 = glv_r1mod kv /\ val4_arr hn = K1_HN_val /\
        out.[3] = (if glv_neg2 kv then W64.one else W64.zero) /\
        val2 out.[4] out.[5] = glv_abs2 kv /\
        lt = (if glv_neg1 kv then W64.one else W64.zero)
      ).
      * ecall (u256_lt_hoare hn p1).
        wp; while (0 <= j <= 4 /\ sk = kp0 /\ val4_arr kp0 < N_K1_val /\ val4_arr sp1 = glv_r1mod kv /\
                   out.[3] = (if glv_neg2 kv then W64.one else W64.zero) /\
                   val2 out.[4] out.[5] = glv_abs2 kv /\ (forall i, 0 <= i < j => p1.[i] = sp1.[i])).
        -- wp; skip => &hr [[hj [hsk [hkv [hsp1 [ho3 [ho45 hcp]]]]]] hlt];
             split; [smt() | split; [exact hsk | split; [exact hkv | split; [exact hsp1 | split; [exact ho3 | split; [exact ho45 | move=> i hi; rewrite Array4.get_setE; smt()]]]]]].
        -- wp; skip => &hr [hsk [hkv [hsp1 [ho3 ho45]]]] /=.
           have hhn_eq :
             val4_arr hn{hr}.[0 <- W64.of_int 16134479119472337056]
                             .[1 <- W64.of_int 6725966010171805725]
                             .[2 <- W64.of_int 18446744073709551615]
                             .[3 <- W64.of_int 9223372036854775807] = K1_HN_val
             by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.of_uintK !W64_mod /W /W3 /W2 /K1_HN_val /N_K1_val.
           split; [smt() |].
           move=> j1 p1_1 hj1_ge [hj1 [hsk1 [hkv1 [hsp1_1 [ho3_1 [ho45_1 hp1_1]]]]]].
           have hp1_eq : val4_arr p1_1 = glv_r1mod kv
             by rewrite -hsp1_1; apply array4_copy_val => i hi; apply (hp1_1 i _); smt().
           move=> rlt ->.
           by rewrite hsk1 hkv1 hp1_eq hhn_eq ho3_1 ho45_1 /glv_neg1.
      * if.
        -- wp; ecall (fn_sub_inner_hoare zero4 p1).
           wp; skip => &hr [[hsk [hkv [hp1 [hhn [ho3 [ho45 hlt]]]]]] hc] /=.
           have hzero4 : val4_arr zero4{hr}.[0 <- W64.of_int 0].[1 <- W64.of_int 0].[2 <- W64.of_int 0].[3 <- W64.of_int 0] = 0
             by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.of_uintK.
           have hbd : val4_arr p1{hr} <= val4_arr zero4{hr}.[0 <- W64.of_int 0].[1 <- W64.of_int 0].[2 <- W64.of_int 0].[3 <- W64.of_int 0] + N_K1_val
             by rewrite hzero4 hp1 /glv_r1mod /N_K1_val; smt(modz_cmp).
           split; first by rewrite hbd.
           move=> _ p2_1 [hp2_bd hp2_val] /=.
           have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
           have [_ [_ [_ [habs1_bd hcong]]]] := glv_split_summary kv hkv_bd.
           have hn1 : glv_neg1 kv by move: hlt hc; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
           have habs1_eq : (0 - glv_r1mod kv) %% N_K1_val = glv_abs1 kv by rewrite /glv_abs1 hn1.
           have hp2_w2 : val4_arr p2_1 < W2 by rewrite hp2_val hzero4 hp1 habs1_eq; smt().
           have [hp2_12 _] := val4_lt_W2_top0 p2_1 hp2_w2.
           have ha1 : val2 p2_1.[0] p2_1.[1] = glv_abs1 kv by rewrite hp2_12 hp2_val hzero4 hp1 habs1_eq.
           rewrite ?Array6.get_setE /= ha1 ho3 ho45.
           have h1ne0 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
           have [hn2 | hn2f] : (glv_neg2 kv = true) \/ (glv_neg2 kv = false) by case (glv_neg2 kv).
           +++ by rewrite hn2 /= ?h1ne0 /=; move: hcong; rewrite hn1 hn2 /= /kv.
           +++ by rewrite hn2f /= ?h1ne0 /=; move: hcong; rewrite hn1 hn2f /= /kv.
        -- wp; skip => &hr [[hsk [hkv [hp1 [hhn [ho3 [ho45 hlt]]]]]] hc] /=.
           have hkv_bd : 0 <= kv < N_K1_val by rewrite /kv; have := val4_arr_bounds kp0; smt().
           have [_ [_ [_ [habs1_bd hcong]]]] := glv_split_summary kv hkv_bd.
           have hn1bf : glv_neg1 kv = false by move: hlt hc; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
           have habs1_eq : glv_r1mod kv = glv_abs1 kv by rewrite /glv_abs1 hn1bf.
           have hp1_w2 : val4_arr p1{hr} < W2 by rewrite hp1 habs1_eq; smt().
           have [hp1_12 _] := val4_lt_W2_top0 p1{hr} hp1_w2.
           have ha1 : val2 p1{hr}.[0] p1{hr}.[1] = glv_abs1 kv by rewrite hp1_12 hp1 habs1_eq.
           rewrite ?Array6.get_setE /= ha1 ho3 ho45.
           have h1ne0 : W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
           have [hn2 | hn2f] : (glv_neg2 kv = true) \/ (glv_neg2 kv = false) by case (glv_neg2 kv).
           +++ by rewrite hn2 /= ?h1ne0 /=; move: hcong; rewrite hn1bf hn2 /= /kv.
           +++ by rewrite hn2f /= ?h1ne0 /=; move: hcong; rewrite hn1bf hn2f /= /kv.
qed.

lemma pub_glv_split_fn_spec (out0 : W64.t Array6.t) (kp0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.pub_glv_split_fn :
    out = out0 /\ kp = kp0 /\ val4_arr kp0 < N_K1_val ==>
    (res.[0] = W64.zero \/ res.[0] = W64.one) /\
    (res.[3] = W64.zero \/ res.[3] = W64.one) /\
    (let k1 = val2 res.[1] res.[2] in
     let k2 = val2 res.[4] res.[5] in
     let s1 = if res.[0] <> W64.zero then -k1 else k1 in
     let s2 = if res.[3] <> W64.zero then -k2 else k2 in
     (s1 + s2 * K1_LAM_val) %% N_K1_val = val4_arr kp0)
  ] = 1%r.
proof.
  by conseq (: true ==> true) (pub_glv_split_fn_hoare out0 kp0) => //; exact pub_glv_split_fn_ll.
qed.


end section K1PubM2a1b.

section K1PubM2a2.

(* ============================================================================ *)
(* 4. pub_wnaf_encode_128                                                       *)
(* ============================================================================ *)

local lemma truncateu16_of_small (x : int) :
  -(32768) <= x <= 32767 =>
  W16.to_sint (truncateu16 (W64.of_int x)) = x.
proof.
  move=> hx.
  rewrite /truncateu16 W16.to_sintE W16.of_uintK W64.of_uintK /W16.smod /=.
  smt(modzMDr modz_small).
qed.

local lemma pow2_128_eq_W2 : exp 2 128 = W2.
proof. by rewrite (_ : 128 = 64 * 2) // exprM pow2_64 /W2 /W; ring. qed.

local pred wnaf_inv (k0_in k1_in tw0 i k0 k1 k2 half mask_w zero orv : W64.t) (out : W16.t Array132.t) =
  let w = if tw0 = W64.of_int 8192 then 13 else 5 in
  0 <= W64.to_uint i <= 129 /\
  zero = W64.zero /\
  half = W64.of_int (exp 2 (w - 1)) /\
  mask_w = W64.of_int (exp 2 w - 1) /\
  (W64.to_uint i <= 128 => val3 k0 k1 k2 <= exp 2 (128 - W64.to_uint i)) /\
  (W64.to_uint i = 129 => val3 k0 k1 k2 = 0) /\
  orv = ((k0 `|` k1) `|` k2) /\
  val3 k0 k1 k2 * exp 2 (W64.to_uint i) + wnaf_slice out 0 (W64.to_uint i) = val2 k0_in k1_in /\
  (forall j, 0 <= j < W64.to_uint i =>
     out.[j] = W16.zero \/ (W16.to_sint out.[j] %% 2 <> 0 /\ `|W16.to_sint out.[j]| < exp 2 (w - 1))).

local lemma w64_32_eqF :
  (W64.of_int 32 = W64.of_int 8192) = false.
proof.
  case: (W64.of_int 32 = W64.of_int 8192) => // h.
  have heq : W64.to_uint (W64.of_int 32) = W64.to_uint (W64.of_int 8192) by rewrite h.
  by move: heq; rewrite !W64.of_uintK /=.
qed.

local lemma wnaf_step_math (k0 k1 k2 i_w tw0 : W64.t) (out : W16.t Array132.t) :
  (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) =>
  let w = if tw0 = W64.of_int 8192 then 13 else 5 in
  0 <= W64.to_uint i_w <= 128 =>
  val3 k0 k1 k2 <> 0 =>
  val3 k0 k1 k2 <= exp 2 (128 - W64.to_uint i_w) =>
  let half = W64.of_int (exp 2 (w - 1)) in
  let mask_w = W64.of_int (exp 2 w - 1) in
  let d_u0 = k0 `&` W64.one in
  let step =
    if d_u0 <> W64.zero then
      let d_u = k0 `&` mask_w in
      if half \ule d_u then
        let d = d_u - tw0 in
        let d16 = truncateu16 d in
        let add_v = -d in
        let (cf1, k0') = adc_64 k0 add_v false in
        let (cf2, k1') = adc_64 k1 W64.zero cf1 in
        let (_, k2') = adc_64 k2 W64.zero cf2 in
        (d16, k0', k1', k2')
      else
        let d16 = truncateu16 d_u in
        (d16, k0 - d_u, k1, k2)
    else
      (W16.zero, k0, k1, k2) in
  let k0'' = (SHRD_64 step.`2 step.`3 (W8.of_int 1)).`6 in
  let k1'' = (SHRD_64 step.`3 step.`4 (W8.of_int 1)).`6 in
  let k2'' = step.`4 `>>` W8.of_int 1 in
  val3 k0'' k1'' k2'' < val3 k0 k1 k2 /\
  (W64.to_uint i_w + 1 <= 128 => val3 k0'' k1'' k2'' <= exp 2 (128 - (W64.to_uint i_w + 1))) /\
  (W64.to_uint i_w + 1 = 129 => val3 k0'' k1'' k2'' = 0) /\
  2 * val3 k0'' k1'' k2'' + W16.to_sint step.`1 = val3 k0 k1 k2 /\
  (step.`1 = W16.zero \/ (W16.to_sint step.`1 %% 2 <> 0 /\ `|W16.to_sint step.`1| < exp 2 (w - 1))).
proof.
  move=> htw /= hi hknz hkbd.
  pose w := if tw0 = W64.of_int 8192 then 13 else 5.
  rewrite -/w.
  have hw_val : (w = 13 \/ w = 5) by rewrite /w; case (tw0 = W64.of_int 8192).
  have htw_eq : tw0 = W64.of_int (exp 2 w)
    by rewrite /w; move: htw => [-> | ->]; rewrite ?w64_32_eqF //=.
  have h2w_bd : exp 2 w = 8192 \/ exp 2 w = 32 by case: hw_val => ->; [left | right].
  have hhalf_bd : exp 2 (w - 1) = 4096 \/ exp 2 (w - 1) = 16 by case: hw_val => ->; [left | right].
  have h2w_twice : exp 2 w = 2 * exp 2 (w - 1) by case: hw_val => ->.
  have h2w_div_W : W %% exp 2 w = 0 by rewrite /W; case: h2w_bd => ->.
  have hd_u0_val : W64.to_uint (k0 `&` W64.one) = W64.to_uint k0 %% 2.
  - have ->: W64.one = W64.of_int (2 ^ 1 - 1) by done.
    by rewrite W64.to_uint_and_mod // expr1.
  have hk0_mod2 : W64.to_uint k0 %% 2 = val3 k0 k1 k2 %% 2.
  - have ->: val3 k0 k1 k2 = W64.to_uint k0 + (W64.to_uint k1 + W * W64.to_uint k2) * W by rewrite /val3 /val2 /W2; ring.
    have hW2 : W = (W %/ 2) * 2 by rewrite /W.
    by rewrite {2}hW2 mulrA modzMDr.
  have hhalf_w : W64.to_uint (W64.of_int (exp 2 (w - 1))) = exp 2 (w - 1)
    by rewrite W64.of_uintK W64_mod /W; case: hhalf_bd => ->.
  have hmask_w : W64.to_uint (W64.of_int (exp 2 w - 1)) = exp 2 w - 1
    by rewrite W64.of_uintK W64_mod /W; case: h2w_bd => ->.
  have hk_step_mod : W64.to_uint (k0 `&` W64.of_int (exp 2 w - 1)) = val3 k0 k1 k2 %% exp 2 w.
  - have ->: exp 2 w - 1 = 2 ^ w - 1 by done.
    rewrite W64.to_uint_and_mod; first by move: hw_val => [-> | ->].
    have ->: val3 k0 k1 k2 = W64.to_uint k0 + (W64.to_uint k1 + W * W64.to_uint k2) * W by rewrite /val3 /val2 /W2; ring.
    have hWw : W = (W %/ exp 2 w) * exp 2 w by move: h2w_bd => [-> | ->]; rewrite /W.
    by rewrite {2}hWw mulrA modzMDr.
  have hdiv2 : forall (a0 a1 a2 : W64.t),
    val3 a0 a1 a2 %% 2 = 0 =>
    let a0' = (SHRD_64 a0 a1 (W8.of_int 1)).`6 in
    let a1' = (SHRD_64 a1 a2 (W8.of_int 1)).`6 in
    let a2' = a2 `>>` W8.of_int 1 in
    2 * val3 a0' a1' a2' = val3 a0 a1 a2.
  - move=> a0 a1 a2 heven /=.
    have h0 := shrd1_val_m2 a1 a0; have h1 := shrd1_val_m2 a2 a1.
    have h2 : W64.to_uint (a2 `>>` W8.of_int 1) = W64.to_uint a2 %/ 2 by rewrite W64.shr_div_le // expr1.
    have ha0_m2 : W64.to_uint a0 %% 2 = 0.
    + have hW_2 : W = (W %/ 2) * 2 by rewrite /W.
      have hW2_2 : W2 = (W2 %/ 2) * 2 by rewrite /W2 /W.
      move: heven; rewrite /val3 /val2 {1}hW_2 {1}hW2_2.
      have ->: W64.to_uint a0 + (W %/ 2 * 2) * W64.to_uint a1 + (W2 %/ 2 * 2) * W64.to_uint a2 =
               W64.to_uint a0 + (W %/ 2 * W64.to_uint a1 + W2 %/ 2 * W64.to_uint a2) * 2 by ring.
      by rewrite modzMDr.
    have ? := divz_eq (W64.to_uint a0) 2; have ? := divz_eq (W64.to_uint a1) 2; have ? := divz_eq (W64.to_uint a2) 2.
    rewrite /val3 /val2 h0 h1 h2 /W2 /W; smt().
  case (k0 `&` W64.one <> W64.zero) => [hodd /= | heven /=].
  - have hodd_k : val3 k0 k1 k2 %% 2 = 1.
    + by rewrite -hk0_mod2; move: hodd; rewrite W64.to_uint_eq W64.to_uint0 hd_u0_val; smt(modz_cmp).
    pose d_u := k0 `&` W64.of_int (exp 2 w - 1).
    have hdu_bd : 0 <= W64.to_uint d_u < exp 2 w by rewrite /d_u hk_step_mod; smt(modz_cmp).
    have hdu_odd : W64.to_uint d_u %% 2 = 1.
    + have hdiv := divz_eq (val3 k0 k1 k2) (exp 2 w).
      have [m hm] : exists m, exp 2 w = m * 2 by case: h2w_bd => ->; [exists 4096 | exists 16].
      have hval : val3 k0 k1 k2 = val3 k0 k1 k2 %% exp 2 w + ((val3 k0 k1 k2 %/ exp 2 w) * m) * 2
        by rewrite {1}hdiv hm; ring.
      by move: hodd_k; rewrite /d_u hk_step_mod {1}hval modzMDr.
    case (W64.of_int (exp 2 (w - 1)) \ule d_u) => [hge /= | hlt /=].
    + have hdu_ge : exp 2 (w - 1) + 1 <= W64.to_uint d_u.
      * move: hge; rewrite W64.uleE hhalf_w => ?; smt().
      have hk_ge : exp 2 (w - 1) + 1 <= val3 k0 k1 k2.
      * have ? := modz_cmp (val3 k0 k1 k2) (exp 2 w).
        have := divz_eq (val3 k0 k1 k2) (exp 2 w).
        rewrite -hk_step_mod -/d_u; smt(val3_bounds).
      have hsub_bd : W64.to_uint i_w <= 128 - w.
      * have hlt_exp : exp 2 (w - 1) < exp 2 (128 - W64.to_uint i_w) by smt().
        move: hw_val hlt_exp => [hw13 | hw5] hlt_exp; [rewrite hw13 /= in hlt_exp; rewrite hw13 | rewrite hw5 /= in hlt_exp; rewrite hw5].
        -- case (128 - W64.to_uint i_w < 13) => [hltw | /#].
           have hle12 : exp 2 (128 - W64.to_uint i_w) <= exp 2 12 by apply ler_weexpn2l => //; smt().
           move: hle12 => /=; smt().
        -- case (128 - W64.to_uint i_w < 5) => [hltw | /#].
           have hle4 : exp 2 (128 - W64.to_uint i_w) <= exp 2 4 by apply ler_weexpn2l => //; smt().
           move: hle4 => /=; smt().
      have htw_lt_W : exp 2 w < W by rewrite /W; smt().
      have hsub_u : W64.to_uint (tw0 - d_u) = exp 2 w - W64.to_uint d_u.
      * rewrite W64.to_uintB ?W64.uleE htw_eq ?W64.of_uintK ?W64_mod; smt().
      have hd_eq : d_u - tw0 = W64.of_int (W64.to_uint d_u - exp 2 w).
      * apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN htw_eq !W64.of_uintK !W64_mod.
        rewrite (modz_small (exp 2 w) W); first by rewrite /W; smt().
        by rewrite modzDmr.
      have hd16_v : W16.to_sint (truncateu16 (d_u - tw0)) = W64.to_uint d_u - exp 2 w.
      * by rewrite hd_eq truncateu16_of_small; smt().
      have haddv_eq : W64.to_uint (- (d_u - tw0)) = exp 2 w - W64.to_uint d_u.
      * rewrite hd_eq W64.to_uintN W64.of_uintK W64_mod modzNm.
        have ->: - (W64.to_uint d_u - exp 2 w) = exp 2 w - W64.to_uint d_u by ring.
        by rewrite modz_small // /W; smt().
      have hk_bd_W2 : val3 k0 k1 k2 <= W2.
      * rewrite -pow2_128_eq_W2.
        have hle128 : exp 2 (128 - W64.to_uint i_w) <= exp 2 128 by apply ler_weexpn2l => //; smt().
        exact (lez_trans _ _ _ hkbd hle128).
      have ha0 := addc_eq k0 (- (d_u - tw0)) false; move: ha0; case (W64.addc k0 (- (d_u - tw0)) false) => cf1 k0' /= ea0.
      have ha1 := addc_eq k1 W64.zero cf1; move: ha1; case (W64.addc k1 W64.zero cf1) => cf2 k1' /= ea1.
      have ha2 := addc_eq k2 W64.zero cf2; move: ha2; case (W64.addc k2 W64.zero cf2) => cf3 k2' /= ea2.
      have hk_mid_eq : val3 k0' k1' k2' + W3 * b2i cf3 = val3 k0 k1 k2 + (exp 2 w - W64.to_uint d_u).
      * move: ea0 ea1 ea2; rewrite haddv_eq /val3 /val2 ?W64.to_uint0 ?b2i0 /W3 /W2 /W /=; smt().
      have hcf3 : !cf3 by have := val3_bounds k0' k1' k2'; move: hk_mid_eq hk_bd_W2 hdu_bd; rewrite /W3 /W2 /W /b2i; smt().
      have hk_mid_v : val3 k0' k1' k2' = val3 k0 k1 k2 + (exp 2 w - W64.to_uint d_u)
        by move: hk_mid_eq hcf3; rewrite /b2i; smt().
      have hk_mid_div : val3 k0' k1' k2' %% exp 2 w = 0.
      * have hddiv := divz_eq (val3 k0 k1 k2) (exp 2 w).
        have ->: val3 k0' k1' k2' = (val3 k0 k1 k2 %/ exp 2 w + 1) * exp 2 w
          by move: hk_mid_v hddiv; rewrite /d_u hk_step_mod; smt().
        by rewrite modzMl.
      have hk_mid_even : val3 k0' k1' k2' %% 2 = 0 by move: hk_mid_v hodd_k hdu_odd h2w_twice; smt().
      have hshift := hdiv2 k0' k1' k2' hk_mid_even; move: hshift => /= hshift.
      have hpow_div : exp 2 w %| exp 2 (128 - W64.to_uint i_w).
      * have ->: 128 - W64.to_uint i_w = w + (128 - W64.to_uint i_w - w) by ring.
        by rewrite exprD_nneg; [smt() | smt() | apply dvdz_mulr; apply dvdzz].
      have hmid_le : val3 k0' k1' k2' <= exp 2 (128 - W64.to_uint i_w).
      * have hdiv_e : val3 k0' k1' k2' = (val3 k0' k1' k2' %/ exp 2 w) * exp 2 w
          by have := divz_eq (val3 k0' k1' k2') (exp 2 w); rewrite hk_mid_div /=; smt().
        case/dvdzP: hpow_div => qm hqm.
        have hlt : (val3 k0' k1' k2' %/ exp 2 w) * exp 2 w < (qm + 1) * exp 2 w.
        -- rewrite -hdiv_e mulrDl mul1r -hqm; move: hkbd hk_mid_v hdu_ge h2w_twice; smt().
        have hq_le : val3 k0' k1' k2' %/ exp 2 w <= qm.
        -- case: (val3 k0' k1' k2' %/ exp 2 w <= qm) => // hbad.
           have hge_m : (qm + 1) * exp 2 w <= (val3 k0' k1' k2' %/ exp 2 w) * exp 2 w
             by apply ler_wpmul2r; smt().
           smt().
        rewrite hdiv_e hqm ler_wpmul2r; smt().
      have hnext_le : val3 (SHRD_64 k0' k1' (W8.of_int 1)).`6 (SHRD_64 k1' k2' (W8.of_int 1)).`6 (k2' `>>` W8.of_int 1) <= exp 2 (128 - (W64.to_uint i_w + 1)).
      * have hpow_s : exp 2 (128 - W64.to_uint i_w) = 2 * exp 2 (128 - (W64.to_uint i_w + 1))
          by rewrite (_ : 128 - W64.to_uint i_w = (128 - (W64.to_uint i_w + 1)) + 1) 1:/# exprS 1:/# //.
        smt().
      split; [smt() | split; [move=> _; exact hnext_le | split; [smt() | split; [smt() |]]]].
      by right; split; [smt() | smt()].
    + have hdu_lt : 1 <= W64.to_uint d_u < exp 2 (w - 1).
      * move: hlt; rewrite W64.uleE hhalf_w => ?; smt().
      have hk0_ge : W64.to_uint d_u <= W64.to_uint k0.
      * have ? := to_uint_bound k0.
        have hd0 : W64.to_uint d_u = W64.to_uint k0 %% exp 2 w.
        -- by rewrite /d_u (_ : exp 2 w - 1 = 2 ^ w - 1) 1:/# W64.to_uint_and_mod; [move: hw_val => [-> | ->] |].
        rewrite hd0; have := divz_eq (W64.to_uint k0) (exp 2 w); smt(modz_cmp).
      have hk0_sub : W64.to_uint (k0 - d_u) = W64.to_uint k0 - W64.to_uint d_u
        by rewrite W64.to_uintB ?W64.uleE.
      have hd16_v : W16.to_sint (truncateu16 d_u) = W64.to_uint d_u.
      * have ->: d_u = W64.of_int (W64.to_uint d_u) by rewrite W64.to_uintK.
        by apply truncateu16_of_small; smt().
      have hk_mid_v : val3 (k0 - d_u) k1 k2 = val3 k0 k1 k2 - W64.to_uint d_u
        by rewrite /val3 /val2 hk0_sub; ring.
      have hk_mid_even : val3 (k0 - d_u) k1 k2 %% 2 = 0 by smt().
      have hshift := hdiv2 (k0 - d_u) k1 k2 hk_mid_even; move: hshift => /= hshift.
      split; [smt(val3_bounds) |].
      split.
      * move=> hi1.
        have hpow_s : exp 2 (128 - W64.to_uint i_w) = 2 * exp 2 (128 - (W64.to_uint i_w + 1))
          by rewrite (_ : 128 - W64.to_uint i_w = (128 - (W64.to_uint i_w + 1)) + 1) 1:/# exprS 1:/# //.
        smt().
      split.
      * move=> hi1; move: hkbd; have ->: W64.to_uint i_w = 128 by smt().
        rewrite subrr expr0 /= => hk1.
        have hk_1 : val3 k0 k1 k2 = 1 by smt(val3_bounds).
        have hd_1 : W64.to_uint d_u = 1 by rewrite /d_u hk_step_mod hk_1 modz_small; smt().
        smt().
      split; [smt() | by right; smt()].
  - have heven_k : val3 k0 k1 k2 %% 2 = 0.
    + by move: heven; rewrite W64.to_uint_eq W64.to_uint0 hd_u0_val hk0_mod2.
    have hk_ne1 : W64.to_uint i_w < 128.
    + case (W64.to_uint i_w = 128) => [hi128 |]; last by smt().
      have hk1 : val3 k0 k1 k2 <= 1 by move: hkbd; rewrite hi128 /=; smt().
      smt(val3_bounds).
    have hshift := hdiv2 k0 k1 k2 heven_k; move: hshift => /= hshift.
    split; [smt(val3_bounds) |].
    split.
    + move=> _.
      have hpow_s : exp 2 (128 - W64.to_uint i_w) = 2 * exp 2 (128 - (W64.to_uint i_w + 1))
        by rewrite (_ : 128 - W64.to_uint i_w = (128 - (W64.to_uint i_w + 1)) + 1) 1:/# exprS 1:/# //.
      smt().
    + split; [smt() | rewrite w16_to_sint0; smt()].
qed.

lemma pub_wnaf_encode_128_ll_pre (tw0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.pub_wnaf_encode_128 :
    two_w = tw0 /\ (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) ==> true
  ] = 1%r.
proof.
  case (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) => [htw | hbad]; last first.
  - by bypr => &m; split; [done | move=> [#]; smt()].
  pose w := if tw0 = W64.of_int 8192 then 13 else 5.
  proc; wp.
  while (
    0 <= W64.to_uint i <= 129 /\
    zero = W64.zero /\
    two_w = tw0 /\
    half = W64.of_int (exp 2 (w - 1)) /\
    mask_w = W64.of_int (exp 2 w - 1) /\
    (W64.to_uint i <= 128 => val3 k0 k1 k2 <= exp 2 (128 - W64.to_uint i)) /\
    (W64.to_uint i = 129 => val3 k0 k1 k2 = 0) /\
    orv = ((k0 `|` k1) `|` k2)
  ) (val3 k0 k1 k2).
  - move=> z; wp; skip => &hr [[[hi [hz [htw_eq [hhalf [hmask [hle [h129 hor]]]]]]] hnz] hzv] /=.
    have hknz : val3 k0{hr} k1{hr} k2{hr} <> 0 by rewrite val3_zero_iff -or3_zero_iff -hor.
    have hi128 : 0 <= W64.to_uint i{hr} <= 128 by smt().
    have hi128_u : W64.to_uint i{hr} <= 128 by smt().
    have hm := wnaf_step_math k0{hr} k1{hr} k2{hr} i{hr} tw0 out{hr} htw hi128 hknz (hle hi128_u).
    have hi_inc : W64.to_uint (i{hr} + W64.one) = W64.to_uint i{hr} + 1
      by rewrite W64.to_uintD_small // W64.to_uint1; smt().
    rewrite htw_eq hhalf hmask hz.
    case: (k0{hr} `&` W64.one <> W64.zero) => [h1 | h1].
    + case: (W64.of_int (exp 2 (w - 1)) \ule (k0{hr} `&` W64.of_int (exp 2 w - 1))) => [h2 | h2];
        move: hm; rewrite /= -/w h1 h2 /= hi_inc; smt(val3_bounds).
    + move: hm; rewrite /= -/w h1 /= hi_inc; smt(val3_bounds).
  - wp; skip => &hr [-> _] /=.
    have hpow0 : val3 k0{hr} k1{hr} W64.zero <= exp 2 128
      by rewrite pow2_128_eq_W2 /val3 W64.to_uint0 /=; smt(val2_bounds).
    have hw_val : (w = 13 \/ w = 5) by rewrite /w; case (tw0 = W64.of_int 8192).
    have hhalf_eq : tw0 `>>` W8.of_int 1 = W64.of_int (exp 2 (w - 1))
      by rewrite /w; case: htw => ->; rewrite ?w64_32_eqF //= W64.to_uint_eq W64.shr_div_le // expr1 !W64.of_uintK /=.
    have hmask_eq : tw0 - W64.one = W64.of_int (exp 2 w - 1)
      by rewrite /w; case: htw => ->; rewrite ?w64_32_eqF //= W64.to_uint_eq W64.to_uintB ?W64.uleE W64.to_uint1 !W64.of_uintK //=.
    split.
    + split; [exact hhalf_eq | split; [exact hmask_eq | move: hpow0; rewrite /=; smt()]].
    + move=> i0 k0_0 k1_0 k2_0 orv0 [hi0 [hhalf0 [hmask0 [hle0 [h1290 hor0]]]]] hle_z.
      have hk0 : val3 k0_0 k1_0 k2_0 = 0 by have := val3_bounds k0_0 k1_0 k2_0; smt().
      by rewrite hor0 or3_zero_iff -val3_zero_iff hk0.
qed.

lemma pub_wnaf_encode_128_hoare (out0 : W16.t Array132.t) (k0_in k1_in tw0 : W64.t) :
  let w = if tw0 = W64.of_int 8192 then 13 else 5 in
  hoare [ Secp256k1_point_pub.M.pub_wnaf_encode_128 :
    out = out0 /\ k0 = k0_in /\ k1 = k1_in /\ two_w = tw0 /\
    (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) ==>
    0 <= W64.to_uint res.`2 <= 129 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2) = val2 k0_in k1_in /\
    (forall j, 0 <= j < W64.to_uint res.`2 =>
       res.`1.[j] = W16.zero \/ (W16.to_sint res.`1.[j] %% 2 <> 0 /\ `|W16.to_sint res.`1.[j]| < exp 2 (w - 1)))
  ].
proof.
  move=> /=.
  proc; wp.
  pose w := if tw0 = W64.of_int 8192 then 13 else 5.
  while (
    two_w = tw0 /\
    (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) /\
    0 <= W64.to_uint i <= 129 /\
    zero = W64.zero /\
    half = W64.of_int (exp 2 (w - 1)) /\
    mask_w = W64.of_int (exp 2 w - 1) /\
    (W64.to_uint i <= 128 => val3 k0 k1 k2 <= exp 2 (128 - W64.to_uint i)) /\
    (W64.to_uint i = 129 => val3 k0 k1 k2 = 0) /\
    orv = ((k0 `|` k1) `|` k2) /\
    val3 k0 k1 k2 * exp 2 (W64.to_uint i) + wnaf_slice out 0 (W64.to_uint i) = val2 k0_in k1_in /\
    (forall j, 0 <= j < W64.to_uint i =>
       out.[j] = W16.zero \/ (W16.to_sint out.[j] %% 2 <> 0 /\ `|W16.to_sint out.[j]| < exp 2 (w - 1)))
  ).
  - wp; skip => &hr [[htw_eq [htw [hi [hz [hhalf [hmask [hle [h129 [hor [hrec hdig]]]]]]]]]] hnz] /=.
    have hknz : val3 k0{hr} k1{hr} k2{hr} <> 0 by rewrite val3_zero_iff -or3_zero_iff -hor.
    have hi128 : 0 <= W64.to_uint i{hr} <= 128 by smt().
    have hi128_u : W64.to_uint i{hr} <= 128 by smt().
    have hm := wnaf_step_math k0{hr} k1{hr} k2{hr} i{hr} tw0 out{hr} htw hi128 hknz (hle hi128_u).
    have hi_inc : W64.to_uint (i{hr} + W64.one) = W64.to_uint i{hr} + 1
      by rewrite W64.to_uintD_small // W64.to_uint1; smt().
    have hset_eq : forall (d16 : W16.t),
      wnaf_slice out{hr}.[W64.to_uint i{hr} <- d16] 0 (W64.to_uint i{hr} + 1) =
      wnaf_slice out{hr} 0 (W64.to_uint i{hr}) + W16.to_sint d16 * exp 2 (W64.to_uint i{hr}).
    + move=> d16; rewrite wnaf_slice_rcons 1:/# Array132.get_setE 1:/# /=.
      congr; apply wnaf_slice_eq => j hj; rewrite Array132.get_setE 1:/#; smt().
    have hdig_upd : forall (d16 : W16.t),
      (d16 = W16.zero \/ (W16.to_sint d16 %% 2 <> 0 /\ `|W16.to_sint d16| < exp 2 (w - 1))) =>
      (forall j, 0 <= j < W64.to_uint (i{hr} + W64.one) =>
         out{hr}.[W64.to_uint i{hr} <- d16].[j] = W16.zero \/
         (W16.to_sint out{hr}.[W64.to_uint i{hr} <- d16].[j] %% 2 <> 0 /\
          `|W16.to_sint out{hr}.[W64.to_uint i{hr} <- d16].[j]| < exp 2 (w - 1))).
    + move=> d16 hd16 j hj; rewrite Array132.get_setE 1:/#; smt().
    have hrec_upd : forall k' (d16 : W16.t),
      2 * k' + W16.to_sint d16 = val3 k0{hr} k1{hr} k2{hr} =>
      k' * exp 2 (W64.to_uint (i{hr} + W64.one)) +
      wnaf_slice out{hr}.[W64.to_uint i{hr} <- d16] 0 (W64.to_uint (i{hr} + W64.one)) =
      val2 k0_in k1_in.
    + move=> k' d16 hk'; rewrite hi_inc hset_eq exprS 1:/#.
      have ->: k' * (2 * exp 2 (W64.to_uint i{hr})) + (wnaf_slice out{hr} 0 (W64.to_uint i{hr}) + W16.to_sint d16 * exp 2 (W64.to_uint i{hr})) =
               (2 * k' + W16.to_sint d16) * exp 2 (W64.to_uint i{hr}) + wnaf_slice out{hr} 0 (W64.to_uint i{hr}) by ring.
      by rewrite hk' hrec.
    rewrite htw_eq hhalf hmask hz.
    case (k0{hr} `&` W64.one <> W64.zero) => h1 /=; last first.
    + move: hm; rewrite /= h1 /= -/w hi_inc => [[hlt_step [hnxt [h129' h2k]]]].
      split; [exact htw | split; [smt() | split; [exact hnxt | split; [exact h129' |]]]].
      by rewrite -hi_inc; split; [apply hrec_upd; exact h2k | apply hdig_upd; left].
    + case (W64.of_int (exp 2 (w - 1)) \ule (k0{hr} `&` W64.of_int (exp 2 w - 1))) => h2 /=.
      * rewrite /addc /=.
        move: hm; rewrite /= h1 h2 /= -/w hi_inc /addc /= => [[hlt_step [hnxt [h129' [h2k hdig_new]]]]].
        split; [exact htw | split; [smt() | split; [exact hnxt | split; [exact h129' |]]]].
        by rewrite -hi_inc; split; [apply hrec_upd; exact h2k | apply hdig_upd; exact hdig_new].
      * move: hm; rewrite /= h1 h2 /= -/w hi_inc /= => [[hlt_step [hnxt [h129' [h2k hdig_new]]]]].
        split; [exact htw | split; [smt() | split; [exact hnxt | split; [exact h129' |]]]].
        by rewrite -hi_inc; split; [apply hrec_upd; exact h2k | apply hdig_upd; exact hdig_new].
  - wp; skip => &hr [-> [-> [-> [-> htw]]]] /=.
    have hpow0 : val3 k0_in k1_in W64.zero <= exp 2 128
      by rewrite pow2_128_eq_W2 /val3 W64.to_uint0 /=; smt(val2_bounds).
    have hhalf_eq : tw0 `>>` W8.of_int 1 = W64.of_int (exp 2 (w - 1))
      by rewrite /w; case: htw => ->; rewrite ?w64_32_eqF //= W64.to_uint_eq W64.shr_div_le // expr1 !W64.of_uintK /=.
    have hmask_eq : tw0 - W64.one = W64.of_int (exp 2 w - 1)
      by rewrite /w; case: htw => ->; rewrite ?w64_32_eqF //= W64.to_uint_eq W64.to_uintB ?W64.uleE W64.to_uint1 !W64.of_uintK //=.
    split.
    + split; [exact htw | split; [exact hhalf_eq | split; [exact hmask_eq |]]].
      split; [by rewrite (_ : 340282366920938463463374607431768211456 = W128.modulus) 1:/#; exact hpow0 |].
      by split; [rewrite /val3 W64.to_uint0 /= wnaf_slice0 | smt()].
    + move=> i1 k0_1 k1_1 k2_1 orv1 out1 hdone [htw1 [hi [hhalf [hmask [hle [h129 [hor [hrec hdig]]]]]]]].
      have hor0 : orv1 = W64.zero by smt().
      have hk0 : val3 k0_1 k1_1 k2_1 = 0 by rewrite val3_zero_iff -or3_zero_iff -hor hor0.
      by move: hrec; rewrite hk0 /= => ->; rewrite hi -/w; exact hdig.
qed.

lemma pub_wnaf_encode_128_spec (out0 : W16.t Array132.t) (k0_in k1_in tw0 : W64.t) :
  let w = if tw0 = W64.of_int 8192 then 13 else 5 in
  phoare [ Secp256k1_point_pub.M.pub_wnaf_encode_128 :
    out = out0 /\ k0 = k0_in /\ k1 = k1_in /\ two_w = tw0 /\
    (tw0 = W64.of_int 8192 \/ tw0 = W64.of_int 32) ==>
    0 <= W64.to_uint res.`2 <= 129 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2) = val2 k0_in k1_in /\
    (forall j, 0 <= j < W64.to_uint res.`2 =>
       res.`1.[j] = W16.zero \/ (W16.to_sint res.`1.[j] %% 2 <> 0 /\ `|W16.to_sint res.`1.[j]| < exp 2 (w - 1)))
  ] = 1%r.
proof.
  move=> /=; have hh := pub_wnaf_encode_128_hoare out0 k0_in k1_in tw0; move: hh => /= hh.
  by conseq (pub_wnaf_encode_128_ll_pre tw0) hh => //=.
qed.

end section K1PubM2a2.
