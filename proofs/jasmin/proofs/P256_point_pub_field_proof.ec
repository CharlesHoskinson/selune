(* Layer A Verification: Field, Wire, and Montgomery Operations for p256_point_pub (x86-64 typing) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Common Primes EllipticCurve P256_curve.
require import P256_fp_mont P256_fp_mont_proof P256_fp_sqrt_proof.
require import P256_fn_mont P256_fn_mont_proof.
require import P256_pub_math P256_point_pub.

import Ring.IntID IntOrder.

section P256PubField.

import P256 P256.Fp P256.Fp.ZModpField.

(* ============================================================================ *)
(* Constants & Montgomery Representation Bridges                                *)
(* ============================================================================ *)

lemma P_256_eq : P_256 = P_256_val by rewrite /P_256 /P_256_val /W3 /W2 /W.
lemma N_256_eq : N_256 = N_256_val by rewrite /N_256 /N_256_val /W3 /W2 /W.
lemma R_INV_P256_eq : R_INV_P256 = R_INV_P256_val by rewrite /R_INV_P256 /R_INV_P256_val.
lemma P_256_pos_val : 0 < P_256_val by rewrite -P_256_eq; exact P_256_pos.
lemma N_256_pos_val : 0 < N_256_val by rewrite -N_256_eq; exact N_256_pos.

lemma p256_b_mont_val4 :
  val4 (W64.of_int 15608596021259845087) (W64.of_int 12461466548982526096)
       (W64.of_int 16546823903870267094) (W64.of_int 15866188208926050356) =
  (B_P256_val * W4) %% P_256.
proof.
  rewrite P_256_eq -p256_b_mont_spec /P256_B_MONT_val /val4 !W64.of_uintK W64_mod /W3 /W2 /W.
  done.
qed.

lemma p256_n_r2_val4 :
  val4 (W64.of_int 9449762124159643298) (W64.of_int 5087230966250696614)
       (W64.of_int 2901921493521525849) (W64.of_int 7413256579398063648) =
  W8 %% N_256.
proof. exact p256_n_r2_val. qed.

op fp_mont_fp (x : int) : P256.Fp.zmod =
  P256.Fp.inzmod (x * R_INV_P256).

lemma fp_mont_fp_mod (x : int) :
  fp_mont_fp (x %% P_256) = fp_mont_fp x.
proof.
  rewrite /fp_mont_fp; apply P256.Fp.asint_inj.
  by rewrite !P256.Fp.inzmodK -P_256_eq -modzMml modz_mod modzMml.
qed.

lemma fp_mont_fp_zero : fp_mont_fp 0 = P256.Fp.zero.
proof. by rewrite /fp_mont_fp /= P256_curve.p256_inzmod0. qed.

lemma fp_mont_fp_zero_iff (x : int) :
  0 <= x < P_256 => (fp_mont_fp x = P256.Fp.zero <=> x = 0).
proof.
  move=> [hx0 hxP]; rewrite /fp_mont_fp; split => [hz | ->]; last by rewrite P256_curve.p256_inzmod0.
  have hdv : (x * R_INV_P256) %% P_256 = 0
    by move: hz => /(congr1 P256.Fp.asint); rewrite P256.Fp.zeroE P256.Fp.inzmodK -P_256_eq.
  have : (x * R_INV_P256 * W4) %% P_256 = 0 by rewrite -modzMml hdv /=.
  have -> : x * R_INV_P256 * W4 = x * (W4 * R_INV_P256) by ring.
  rewrite -modzMmr p256_mont_inv /= modz_small; smt().
qed.

lemma fp_mont_fp_to_mont (x : int) :
  fp_mont_fp ((x * W4) %% P_256) = P256.Fp.inzmod x.
proof.
  rewrite fp_mont_fp_mod /fp_mont_fp.
  have -> : x * W4 * R_INV_P256 = x * (W4 * R_INV_P256) by ring.
  apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq.
  by rewrite -modzMmr p256_mont_inv mulr1.
qed.

lemma fp_mont_fp_one : fp_mont_fp (W4 %% P_256) = P256.Fp.one.
proof.
  have -> : W4 %% P_256 = (1 * W4) %% P_256 by rewrite mul1r.
  by rewrite fp_mont_fp_to_mont P256_curve.p256_inzmod1.
qed.

lemma fp_mont_fp_add (x y : int) :
  fp_mont_fp ((x + y) %% P_256) = fp_mont_fp x + fp_mont_fp y.
proof.
  rewrite fp_mont_fp_mod /fp_mont_fp mulrDl.
  by rewrite P256.Fp.inzmodD.
qed.

lemma fp_mont_fp_sub (x y : int) :
  fp_mont_fp ((x - y) %% P_256) = fp_mont_fp x - fp_mont_fp y.
proof.
  by rewrite fp_mont_fp_mod /fp_mont_fp mulrBl P256.Fp.inzmodB.
qed.

lemma fp_mont_fp_neg (x : int) :
  fp_mont_fp ((-x) %% P_256) = - fp_mont_fp x.
proof.
  by rewrite fp_mont_fp_mod /fp_mont_fp mulNr P256.Fp.inzmodN.
qed.

lemma fp_mont_fp_mul (x y : int) :
  fp_mont_fp ((x * y * R_INV_P256) %% P_256) = fp_mont_fp x * fp_mont_fp y.
proof.
  rewrite fp_mont_fp_mod /fp_mont_fp.
  have -> : x * y * R_INV_P256 * R_INV_P256 = (x * R_INV_P256) * (y * R_INV_P256) by ring.
  by rewrite P256.Fp.inzmodM.
qed.

lemma fp_mont_fp_mul2 (x : int) :
  fp_mont_fp ((2 * x) %% P_256) = P256.f2 * fp_mont_fp x.
proof.
  by rewrite fp_mont_fp_mod /fp_mont_fp P256.f2_eq -mulrA P256.Fp.inzmodM.
qed.

lemma fp_mont_fp_mul3 (x : int) :
  fp_mont_fp ((3 * x) %% P_256) = P256.f3 * fp_mont_fp x.
proof.
  by rewrite fp_mont_fp_mod /fp_mont_fp P256.f3_eq -mulrA P256.Fp.inzmodM.
qed.

lemma fp_mont_fp_from_mont (x : int) :
  0 <= x < P_256 =>
  (x * R_INV_P256) %% P_256 = P256.Fp.asint (fp_mont_fp x).
proof.
  move=> hx; rewrite /fp_mont_fp P256.Fp.inzmodK P_256_eq //.
qed.

lemma fp_mont_fp_eq_iff (x y : int) :
  0 <= x < P_256 => 0 <= y < P_256 =>
  (fp_mont_fp x = fp_mont_fp y <=> x = y).
proof.
  move=> hx hy; split => [heq | -> //].
  have h1 : ((x * R_INV_P256) %% P_256 * W4) %% P_256 = ((y * R_INV_P256) %% P_256 * W4) %% P_256
    by rewrite (fp_mont_fp_from_mont x hx) (fp_mont_fp_from_mont y hy) heq.
  move: h1; rewrite !modzMml.
  have -> : x * R_INV_P256 * W4 = x * (W4 * R_INV_P256) by ring.
  have -> : y * R_INV_P256 * W4 = y * (W4 * R_INV_P256) by ring.
  have hxw : (x * (W4 * R_INV_P256)) %% P_256 = (x * ((W4 * R_INV_P256) %% P_256)) %% P_256 by rewrite modzMmr.
  have hyw : (y * (W4 * R_INV_P256)) %% P_256 = (y * ((W4 * R_INV_P256) %% P_256)) %% P_256 by rewrite modzMmr.
  rewrite hxw hyw p256_mont_inv !mulr1 !modz_small //; smt().
qed.

lemma fp_mont_rep_of_val (y : int) :
  0 <= y < P_256 =>
  let x = (y * R_INV_P256) %% P_256 in
  0 <= x < P_256 /\ (x * W4) %% P_256 = y /\ mpm x 1 P_256 = y.
proof.
  move=> hy /=; split; first by rewrite modz_ge0 ?ltz_mod; exact P_256_pos.
  have hm : ((y * R_INV_P256) %% P_256 * W4) %% P_256 = y.
  - rewrite modzMml.
    have -> : y * R_INV_P256 * W4 = y * (W4 * R_INV_P256) by ring.
    by rewrite -modzMmr p256_mont_inv /= modz_small.
  by split; [exact hm | rewrite -mpm1 hm].
qed.

(* ============================================================================ *)
(* Part 1: Exact byequiv Transfers from P256_fp_mont and P256_fn_mont           *)
(* ============================================================================ *)

lemma pub_mulx_u64_equiv :
  equiv [ P256_point_pub.M.mulx_u64 ~ P256_fp_mont.M.mulx_u64 : ={a, b} ==> ={res} ].
proof. by proc; wp; skip => />. qed.

lemma pub_mulx_u64_ll : islossless P256_point_pub.M.mulx_u64.
proof. by proc; wp. qed.

lemma pub_mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ P256_point_pub.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [ha hb]].
  have -> :
    Pr[P256_point_pub.M.mulx_u64(a{m}, b{m}) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0] =
    Pr[P256_fp_mont.M.mulx_u64(m0, x0) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0]
    by byequiv pub_mulx_u64_equiv => //; rewrite ha hb.
  by byphoare (P256_fp_mont_proof.mulx_u64_spec m0 x0).
qed.

lemma pub_mulx_u64_hoare (m0 x0 : W64.t) :
  hoare [ P256_point_pub.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ].
proof. by conseq (pub_mulx_u64_spec m0 x0). qed.

lemma pub_fp_sub_p_if_ge_equiv :
  equiv [ P256_point_pub.M.fp_sub_p_if_ge ~ P256_fp_mont.M.fp_sub_p_if_ge :
    ={u0, u1, u2, u3, c4} ==> ={res} ].
proof. by proc; sim. qed.

lemma pub_fp_sub_p_if_ge_ll : islossless P256_point_pub.M.fp_sub_p_if_ge.
proof. by proc; islossless. qed.

lemma pub_fp_sub_p_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_point_pub.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 [h3 [h4 [hc4 hlt]]]]]]].
  have -> :
    Pr[P256_point_pub.M.fp_sub_p_if_ge(u0{m}, u1{m}, u2{m}, u3{m}, c4{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256] =
    Pr[P256_fp_mont.M.fp_sub_p_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256]
    by byequiv pub_fp_sub_p_if_ge_equiv => //; rewrite h0 h1 h2 h3 h4.
  by byphoare (P256_fp_mont_proof.fp_sub_p_if_ge_spec u0_in u1_in u2_in u3_in c4_in).
qed.

lemma pub_fp_sub_p_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_point_pub.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256
  ].
proof. by conseq (pub_fp_sub_p_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

lemma pub_fp_red_step_equiv :
  equiv [ P256_point_pub.M.fp_red_step ~ P256_fp_mont.M.fp_red_step :
    ={r0, r1, r2, r3, p3} ==> ={res} ].
proof.
  proc; wp; call pub_mulx_u64_equiv; by wp; skip => />.
qed.

lemma pub_fp_red_step_ll : islossless P256_point_pub.M.fp_red_step.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_red_step_spec (a0 a1 a2 a3 : W64.t) :
  phoare [ P256_point_pub.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int P256_P3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 [h3 hp3]]]]].
  have -> :
    Pr[P256_point_pub.M.fp_red_step(r0{m}, r1{m}, r2{m}, r3{m}, p3{m}) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256] =
    Pr[P256_fp_mont.M.fp_red_step(a0, a1, a2, a3, W64.of_int P256_P3) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256]
    by byequiv pub_fp_red_step_equiv => //; rewrite h0 h1 h2 h3 hp3.
  by byphoare (P256_fp_mont_proof.fp_red_step_spec a0 a1 a2 a3).
qed.

lemma pub_fp_red_step_hoare (a0 a1 a2 a3 : W64.t) :
  hoare [ P256_point_pub.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int P256_P3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256
  ].
proof. by conseq (pub_fp_red_step_spec a0 a1 a2 a3). qed.

lemma pub_fp_mont_reduce512_equiv :
  equiv [ P256_point_pub.M.fp_mont_reduce512 ~ P256_fp_mont.M.fp_mont_reduce512 :
    ={t0, t1, t2, t3, t4, t5, t6, t7} ==> ={res} ].
proof.
  proc; call pub_fp_sub_p_if_ge_equiv; wp.
  do 4! call pub_fp_red_step_equiv.
  by wp; skip => />.
qed.

lemma pub_fp_mont_reduce512_ll : islossless P256_point_pub.M.fp_mont_reduce512.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_point_pub.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 [h3 [h4 [h5 [h6 [h7 hlt]]]]]]]]].
  have -> :
    Pr[P256_point_pub.M.fp_mont_reduce512(t0{m}, t1{m}, t2{m}, t3{m}, t4{m}, t5{m}, t6{m}, t7{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256] =
    Pr[P256_fp_mont.M.fp_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256]
    by byequiv pub_fp_mont_reduce512_equiv => //; rewrite h0 h1 h2 h3 h4 h5 h6 h7.
  by byphoare (P256_fp_mont_proof.fp_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7).
qed.

lemma pub_fp_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_point_pub.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256
  ].
proof. by conseq (pub_fp_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7). qed.

lemma pub_sqr_4x4_stack_equiv :
  equiv [ P256_point_pub.M.sqr_4x4_stack ~ P256_fp_mont.M.sqr_4x4_stack :
    ={sa} ==> ={res} ].
proof.
  proc; inline P256_point_pub.M.mulx_u64 P256_fp_mont.M.mulx_u64; wp; skip => />.
qed.

lemma pub_sqr_4x4_stack_ll : islossless P256_point_pub.M.sqr_4x4_stack.
proof. by proc; inline *; islossless. qed.

lemma pub_sqr_4x4_stack_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> ha].
  have -> :
    Pr[P256_point_pub.M.sqr_4x4_stack(sa{m}) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
         val4_arr sa_in * val4_arr sa_in] =
    Pr[P256_fp_mont.M.sqr_4x4_stack(sa_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
         val4_arr sa_in * val4_arr sa_in]
    by byequiv pub_sqr_4x4_stack_equiv => //; rewrite ha.
  by byphoare (P256_fp_mont_proof.sqr_4x4_stack_spec sa_in).
qed.

lemma pub_sqr_4x4_stack_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ].
proof. by conseq (pub_sqr_4x4_stack_spec sa_in). qed.

(* Fn transfers from P256_fn_mont *)
lemma pub_mulx_u64_fn_equiv :
  equiv [ P256_point_pub.M.mulx_u64 ~ P256_fn_mont.M.mulx_u64 : ={a, b} ==> ={res} ].
proof. by proc; wp; skip => />. qed.

lemma pub_fn_sub_n_if_ge_equiv :
  equiv [ P256_point_pub.M.fn_sub_n_if_ge ~ P256_fn_mont.M.fn_sub_n_if_ge :
    ={u0, u1, u2, u3, c4} ==> ={res} ].
proof. by proc; sim. qed.

lemma pub_fn_sub_n_if_ge_ll : islossless P256_point_pub.M.fn_sub_n_if_ge.
proof. by proc; islossless. qed.

lemma pub_fn_sub_n_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_point_pub.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 [h3 [h4 [hc4 hlt]]]]]]].
  have -> :
    Pr[P256_point_pub.M.fn_sub_n_if_ge(u0{m}, u1{m}, u2{m}, u3{m}, c4{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256] =
    Pr[P256_fn_mont.M.fn_sub_n_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256]
    by byequiv pub_fn_sub_n_if_ge_equiv => //; rewrite h0 h1 h2 h3 h4.
  by byphoare (P256_fn_mont_proof.fn_sub_n_if_ge_spec u0_in u1_in u2_in u3_in c4_in).
qed.

lemma pub_mul_4x4_stack_equiv :
  equiv [ P256_point_pub.M.mul_4x4_stack ~ P256_fn_mont.M.mul_4x4_stack :
    ={sa, sb} ==> ={res} ].
proof.
  proc; inline P256_point_pub.M.mulx_u64 P256_fn_mont.M.mulx_u64; wp; skip => />.
qed.

lemma pub_mul_4x4_stack_ll : islossless P256_point_pub.M.mul_4x4_stack.
proof. by proc; inline *; islossless. qed.

lemma pub_mul_4x4_stack_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_pub.M.mul_4x4_stack :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [ha hb]].
  have -> :
    Pr[P256_point_pub.M.mul_4x4_stack(sa{m}, sb{m}) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
         val4_arr sa_in * val4_arr sb_in] =
    Pr[P256_fn_mont.M.mul_4x4_stack(sa_in, sb_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
         val4_arr sa_in * val4_arr sb_in]
    by byequiv pub_mul_4x4_stack_equiv => //; rewrite ha hb.
  by byphoare (P256_fn_mont_proof.mul_4x4_stack_spec sa_in sb_in).
qed.

lemma pub_mul_4x4_stack_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.mul_4x4_stack :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ].
proof. by conseq (pub_mul_4x4_stack_spec sa_in sb_in). qed.

lemma pub_fn_red_step_equiv :
  equiv [ P256_point_pub.M.fn_red_step ~ P256_fn_mont.M.fn_red_step :
    ={r0, r1, r2, r3} ==> ={res} ].
proof.
  proc; inline P256_point_pub.M.mulx_u64 P256_fn_mont.M.mulx_u64; wp; skip => />.
qed.

lemma pub_fn_red_step_ll : islossless P256_point_pub.M.fn_red_step.
proof. by proc; inline *; islossless. qed.

lemma pub_fn_red_step_spec (a0 a1 a2 a3 : W64.t) :
  phoare [ P256_point_pub.M.fn_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 =
      val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 h3]]]].
  have -> :
    Pr[P256_point_pub.M.fn_red_step(r0{m}, r1{m}, r2{m}, r3{m}) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 =
         val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256] =
    Pr[P256_fn_mont.M.fn_red_step(a0, a1, a2, a3) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 =
         val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256]
    by byequiv pub_fn_red_step_equiv => //; rewrite h0 h1 h2 h3.
  by byphoare (P256_fn_mont_proof.fn_red_step_spec a0 a1 a2 a3).
qed.

lemma pub_fn_mont_reduce512_equiv :
  equiv [ P256_point_pub.M.fn_mont_reduce512 ~ P256_fn_mont.M.fn_mont_reduce512 :
    ={t0, t1, t2, t3, t4, t5, t6, t7} ==> ={res} ].
proof.
  proc; call pub_fn_sub_n_if_ge_equiv; wp.
  do 4! call pub_fn_red_step_equiv.
  by wp; skip => />.
qed.

lemma pub_fn_mont_reduce512_ll : islossless P256_point_pub.M.fn_mont_reduce512.
proof. by proc; inline *; islossless. qed.

lemma pub_fn_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_point_pub.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256
  ] = 1%r.
proof.
  bypr => &m; split; [by [] | move=> [h0 [h1 [h2 [h3 [h4 [h5 [h6 [h7 hlt]]]]]]]]].
  have -> :
    Pr[P256_point_pub.M.fn_mont_reduce512(t0{m}, t1{m}, t2{m}, t3{m}, t4{m}, t5{m}, t6{m}, t7{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256] =
    Pr[P256_fn_mont.M.fn_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256]
    by byequiv pub_fn_mont_reduce512_equiv => //; rewrite h0 h1 h2 h3 h4 h5 h6 h7.
  by byphoare (P256_fn_mont_proof.fn_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7).
qed.

lemma pub_fn_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_point_pub.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256
  ].
proof. by conseq (pub_fn_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7). qed.

(* ============================================================================ *)
(* Part 2: Big-Endian Wire Load/Store and Comparison Primitives                 *)
(* ============================================================================ *)

lemma pub_u256_load_be_ll : islossless P256_point_pub.M.u256_load_be.
proof. by proc; islossless. qed.

lemma pub_u256_load_be_spec (m0 : global_mem_t) (base_in : W64.t) (off_in : int) :
  valid_ptr32 (base_in + W64.of_int off_in) =>
  phoare [ P256_point_pub.M.u256_load_be :
    Glob.mem = m0 /\ base = base_in /\ off = off_in ==>
    Glob.mem = m0 /\
    val4 res.`1 res.`2 res.`3 res.`4 = load_be32 m0 (base_in + W64.of_int off_in) /\
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < W4
  ] = 1%r.
proof.
  move=> hptr; proc; wp; skip => />.
  have h24 : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 24) =
             W64.to_uint (base_in + W64.of_int off_in) + 24
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h16 : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 16) =
             W64.to_uint (base_in + W64.of_int off_in) + 16
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h8  : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 8) =
             W64.to_uint (base_in + W64.of_int off_in) + 8
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h0  : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 0) =
             W64.to_uint (base_in + W64.of_int off_in)
    by rewrite ptr_add_0.
  have [hlo hhi] := load_be32_bounds m0 (base_in + W64.of_int off_in).
  by rewrite h24 h16 h8 h0 load_be32_eq_bswap.
qed.

lemma pub_u256_load_be_hoare (m0 : global_mem_t) (base_in : W64.t) (off_in : int) :
  valid_ptr32 (base_in + W64.of_int off_in) =>
  hoare [ P256_point_pub.M.u256_load_be :
    Glob.mem = m0 /\ base = base_in /\ off = off_in ==>
    Glob.mem = m0 /\
    val4 res.`1 res.`2 res.`3 res.`4 = load_be32 m0 (base_in + W64.of_int off_in) /\
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < W4
  ].
proof. by move=> hptr; conseq (pub_u256_load_be_spec m0 base_in off_in hptr). qed.

lemma pub_u256_store_be_ll : islossless P256_point_pub.M.u256_store_be.
proof. by proc; islossless. qed.

lemma pub_u256_store_be_spec (m0 : global_mem_t) (base_in : W64.t) (off_in : int)
                             (x0 x1 x2 x3 : W64.t) :
  valid_ptr32 (base_in + W64.of_int off_in) =>
  phoare [ P256_point_pub.M.u256_store_be :
    Glob.mem = m0 /\ base = base_in /\ off = off_in /\
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    let p = base_in + W64.of_int off_in in
    load_be32 Glob.mem p = val4 x0 x1 x2 x3 /\
    forall j, !(W64.to_uint p <= j < W64.to_uint p + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hptr; proc; wp; skip => />.
  have h24 : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 24) =
             W64.to_uint (base_in + W64.of_int off_in) + 24
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h16 : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 16) =
             W64.to_uint (base_in + W64.of_int off_in) + 16
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h8  : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 8) =
             W64.to_uint (base_in + W64.of_int off_in) + 8
    by apply ptr_add_small64 => //; move: hptr; rewrite /valid_ptr32; smt().
  have h0  : W64.to_uint ((base_in + W64.of_int off_in) + W64.of_int 0) =
             W64.to_uint (base_in + W64.of_int off_in)
    by rewrite ptr_add_0.
  rewrite h24 h16 h8 h0.
  exact (store_be32_spec m0 (base_in + W64.of_int off_in) x0 x1 x2 x3).
qed.

lemma pub_u256_store_be_hoare (m0 : global_mem_t) (base_in : W64.t) (off_in : int)
                              (x0 x1 x2 x3 : W64.t) :
  valid_ptr32 (base_in + W64.of_int off_in) =>
  hoare [ P256_point_pub.M.u256_store_be :
    Glob.mem = m0 /\ base = base_in /\ off = off_in /\
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    let p = base_in + W64.of_int off_in in
    load_be32 Glob.mem p = val4 x0 x1 x2 x3 /\
    forall j, !(W64.to_uint p <= j < W64.to_uint p + 32) => Glob.mem.[j] = m0.[j]
  ].
proof. by move=> hptr; conseq (pub_u256_store_be_spec m0 base_in off_in x0 x1 x2 x3 hptr). qed.

lemma pub_u256_is_zero_ll : islossless P256_point_pub.M.u256_is_zero.
proof. by proc; islossless. qed.

lemma pub_u256_is_zero_spec (x0 x1 x2 x3 : W64.t) :
  phoare [ P256_point_pub.M.u256_is_zero :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    (res = W64.zero <=> val4 x0 x1 x2 x3 = 0)
  ] = 1%r.
proof.
  by proc; wp; skip => />; rewrite or4_zero val4_eq0.
qed.

lemma pub_u256_is_zero_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_pub.M.u256_is_zero :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    (res = W64.zero <=> val4 x0 x1 x2 x3 = 0)
  ].
proof. by conseq (pub_u256_is_zero_spec x0 x1 x2 x3). qed.

lemma pub_u256_lt_p_ll : islossless P256_point_pub.M.u256_lt_p.
proof. by proc; islossless. qed.

lemma pub_u256_lt_p_spec (x0 x1 x2 x3 : W64.t) :
  phoare [ P256_point_pub.M.u256_lt_p :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    res = (if val4 x0 x1 x2 x3 < P_256 then W64.onew else W64.zero) /\
    ((res <> W64.zero) <=> val4 x0 x1 x2 x3 < P_256)
  ] = 1%r.
proof.
  proc; wp; skip => />.
  have hsub := sub4_chain x0 x1 x2 x3
                 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) false.
  move: hsub;
  case (sbb_64 x0 (W64.of_int P256_P0) false) => c1 d0 /=;
  case (sbb_64 x1 (W64.of_int P256_P1) c1) => c2 d1 /=;
  case (sbb_64 x2 W64.zero c2) => c3 d2 /=;
  case (sbb_64 x3 (W64.of_int P256_P3) c3) => cf d3 /= heq.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256
    by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have hm : (W64.subc W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
  - rewrite W64.subcE /=; case cf => /=;
      by rewrite W64.to_uint_eq ?W64.to_uint0 ?W64.to_uint_onew ?b2i1 ?b2i0 ?W64.of_uintK W64_mod /W //=.
  have ? := val4_bounds x0 x1 x2 x3; have ? := val4_bounds d0 d1 d2 d3.
  have hcf_iff : cf <=> val4 x0 x1 x2 x3 < P_256.
  - move: heq; rewrite hP b2i0 /=; case cf => /= h; [move: h; rewrite b2i1 /W4 /=; smt() | move: h; rewrite b2i0 /=; smt()].
  have honew_nz : W64.onew <> W64.zero
    by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0 W64_mod /W.
  rewrite ?sbb_mask ?hm hcf_iff; split; [done | case (val4 x0 x1 x2 x3 < P_256); smt()].
qed.

lemma pub_u256_lt_p_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_pub.M.u256_lt_p :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    res = (if val4 x0 x1 x2 x3 < P_256 then W64.onew else W64.zero) /\
    ((res <> W64.zero) <=> val4 x0 x1 x2 x3 < P_256)
  ].
proof. by conseq (pub_u256_lt_p_spec x0 x1 x2 x3). qed.

lemma pub_u256_lt_n_ll : islossless P256_point_pub.M.u256_lt_n.
proof. by proc; islossless. qed.

lemma pub_u256_lt_n_spec (x0 x1 x2 x3 : W64.t) :
  phoare [ P256_point_pub.M.u256_lt_n :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    res = (if val4 x0 x1 x2 x3 < N_256 then W64.onew else W64.zero) /\
    ((res <> W64.zero) <=> val4 x0 x1 x2 x3 < N_256)
  ] = 1%r.
proof.
  proc; wp; skip => />.
  have hsub := sub4_chain x0 x1 x2 x3
                 (W64.of_int P256_N0) (W64.of_int P256_N1) (W64.of_int P256_N2) (W64.of_int P256_N3) false.
  move: hsub;
  case (sbb_64 x0 (W64.of_int P256_N0) false) => c1 d0 /=;
  case (sbb_64 x1 (W64.of_int P256_N1) c1) => c2 d1 /=;
  case (sbb_64 x2 (W64.of_int P256_N2) c2) => c3 d2 /=;
  case (sbb_64 x3 (W64.of_int P256_N3) c3) => cf d3 /= heq.
  have hN : val4 (W64.of_int P256_N0) (W64.of_int P256_N1) (W64.of_int P256_N2) (W64.of_int P256_N3) = N_256
    by rewrite /val4 !W64.of_uintK /N_256 W64_mod /W.
  have hm : (W64.subc W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
  - rewrite W64.subcE /=; case cf => /=;
      by rewrite W64.to_uint_eq ?W64.to_uint0 ?W64.to_uint_onew ?b2i1 ?b2i0 ?W64.of_uintK W64_mod /W //=.
  have ? := val4_bounds x0 x1 x2 x3; have ? := val4_bounds d0 d1 d2 d3.
  have hcf_iff : cf <=> val4 x0 x1 x2 x3 < N_256.
  - move: heq; rewrite hN b2i0 /=; case cf => /= h; [move: h; rewrite b2i1 /W4 /=; smt() | move: h; rewrite b2i0 /=; smt()].
  have honew_nz : W64.onew <> W64.zero
    by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0 W64_mod /W.
  rewrite ?sbb_mask ?hm hcf_iff; split; [done | case (val4 x0 x1 x2 x3 < N_256); smt()].
qed.

lemma pub_u256_lt_n_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_pub.M.u256_lt_n :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    res = (if val4 x0 x1 x2 x3 < N_256 then W64.onew else W64.zero) /\
    ((res <> W64.zero) <=> val4 x0 x1 x2 x3 < N_256)
  ].
proof. by conseq (pub_u256_lt_n_spec x0 x1 x2 x3). qed.

(* ============================================================================ *)
(* Part 3: Stack-Array Fp & Fn Arithmetic Operations                            *)
(* ============================================================================ *)

local lemma row_madd5_eq (acc0 acc1 acc2 acc3 acc4 m b0 b1 b2 b3 : W64.t) :
  let (hi0, lo0) = MULX_64 m b0 in
  let (cf0, s0)  = ADCX_64 acc0 lo0 false in
  let (of0, y1)  = ADOX_64 acc1 hi0 false in
  let (hi1, lo1) = MULX_64 m b1 in
  let (cf1, s1)  = ADCX_64 y1 lo1 cf0 in
  let (of1, y2)  = ADOX_64 acc2 hi1 of0 in
  let (hi2, lo2) = MULX_64 m b2 in
  let (cf2, s2)  = ADCX_64 y2 lo2 cf1 in
  let (of2, y3)  = ADOX_64 acc3 hi2 of1 in
  let (hi3, lo3) = MULX_64 m b3 in
  let (cf3, s3)  = ADCX_64 y3 lo3 cf2 in
  let (of3, y4)  = ADOX_64 acc4 hi3 of2 in
  let (cf4, s4)  = ADCX_64 y4 W64.zero cf3 in
  val5 s0 s1 s2 s3 s4 + W5 * (b2i of3 + b2i cf4) =
  val5 acc0 acc1 acc2 acc3 acc4 + W64.to_uint m * val4 b0 b1 b2 b3.
proof.
  rewrite /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64.
  have hm0 := mulx_eq m b0; move: hm0; case (MULX_64 m b0) => hi0 lo0 /= em0.
  have hc0 := addc_eq acc0 lo0 false; move: hc0; case (W64.addc acc0 lo0 false) => cf0 s0 /= ec0.
  have ho0 := addc_eq acc1 hi0 false; move: ho0; case (W64.addc acc1 hi0 false) => of0 y1 /= eo0.
  have hm1 := mulx_eq m b1; move: hm1; case (MULX_64 m b1) => hi1 lo1 /= em1.
  have hc1 := addc_eq y1 lo1 cf0; move: hc1; case (W64.addc y1 lo1 cf0) => cf1 s1 /= ec1.
  have ho1 := addc_eq acc2 hi1 of0; move: ho1; case (W64.addc acc2 hi1 of0) => of1 y2 /= eo1.
  have hm2 := mulx_eq m b2; move: hm2; case (MULX_64 m b2) => hi2 lo2 /= em2.
  have hc2 := addc_eq y2 lo2 cf1; move: hc2; case (W64.addc y2 lo2 cf1) => cf2 s2 /= ec2.
  have ho2 := addc_eq acc3 hi2 of1; move: ho2; case (W64.addc acc3 hi2 of1) => of2 y3 /= eo2.
  have hm3 := mulx_eq m b3; move: hm3; case (MULX_64 m b3) => hi3 lo3 /= em3.
  have hc3 := addc_eq y3 lo3 cf2; move: hc3; case (W64.addc y3 lo3 cf2) => cf3 s3 /= ec3.
  have ho3 := addc_eq acc4 hi3 of2; move: ho3; case (W64.addc acc4 hi3 of2) => of3 y4 /= eo3.
  have hc4 := addc_eq y4 W64.zero cf3; move: hc4; case (W64.addc y4 W64.zero cf3) => cf4 s4 /= ec4.
  move: em0 ec0 eo0 em1 ec1 eo1 em2 ec2 eo2 em3 ec3 eo3 ec4.
  rewrite ?W64.to_uint0 ?b2i0 /val5 /val4 /W5 /W4 /W3 /W2 /W /b2i; smt().
qed.

lemma pub_fp_cios_row_hoare (i0 i1 i2 i3 i4 : W64.t) (la_in : W64.t Array4.t) (m_in : W64.t) :
  hoare [ P256_point_pub.M.fp_cios_row :
    t0 = i0 /\ t1 = i1 /\ t2 = i2 /\ t3 = i3 /\ t4 = i4 /\
    la = la_in /\ m = m_in /\
    val5 i0 i1 i2 i3 i4 < 2 * P_256 /\ val4_arr la_in < P_256 ==>
    exists k, 0 <= k < W /\
      W * val5 res.`1 res.`2 res.`3 res.`4 res.`5 =
        val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in + k * P_256 /\
      val5 res.`1 res.`2 res.`3 res.`4 res.`5 < 2 * P_256
  ].
proof.
  proc.
  seq 18 : (la = la_in /\
            val5 t0 t1 t2 t3 t4 = val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in /\
            val5 t0 t1 t2 t3 t4 < 2 * P_256 + (W - 1) * P_256).
  - inline P256_point_pub.M.mulx_u64; wp; skip => /> hT hla.
    rewrite !set0_64E /=.
    have hm := row_madd5_eq i0 i1 i2 i3 i4 m_in la_in.[0] la_in.[1] la_in.[2] la_in.[3].
    move: hm;
    case (MULX_64 m_in la_in.[0]) => hi0 lo0 /=;
    case (ADCX_64 i0 lo0 false) => cf0 s0 /=;
    case (ADOX_64 i1 hi0 false) => of0 y1 /=;
    case (MULX_64 m_in la_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 y1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 i2 hi1 of0) => of1 y2 /=;
    case (MULX_64 m_in la_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 y2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 i3 hi2 of1) => of2 y3 /=;
    case (MULX_64 m_in la_in.[3]) => hi3 lo3 /=;
    case (ADCX_64 y3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 i4 hi3 of2) => of3 y4 /=;
    case (ADCX_64 y4 W64.zero cf3) => cf4 s4 /= heq.
    have ? := to_uint_bound m_in; have ? := val4_arr_bounds la_in;
    have ? := to_uint_bound s0; have ? := to_uint_bound s1;
    have ? := to_uint_bound s2; have ? := to_uint_bound s3; have ? := to_uint_bound s4.
    have hnc : b2i of3 + b2i cf4 = 0.
    + move: heq hT hla; rewrite /val5 /val4_arr /P_256 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hsum : val5 s0 s1 s2 s3 s4 = val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in
      by move: heq hnc; rewrite /val4_arr; smt().
    split; [exact hsum |].
    have : W64.to_uint m_in * val4_arr la_in <= (W - 1) * P_256 by smt().
    smt().
  - inline P256_point_pub.M.mulx_u64; wp; skip => /> &hr hsum hbd.
    rewrite !set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hp3 : W64.to_uint (W64.of_int P256_P3) = P256_P3 by rewrite W64.of_uintK W64_mod /W.
    have hm := mulx_eq t0{hr} (W64.of_int P256_P3); move: hm;
      case (MULX_64 t0{hr} (W64.of_int P256_P3)) => p3_hi p3_lo /= emp3.
    have ha1 := addc_eq t1{hr} (t0{hr} `<<` W8.of_int 32) false; move: ha1;
      case (W64.addc t1{hr} (t0{hr} `<<` W8.of_int 32) false) => cf1 s1 /= eq1.
    have ha2 := addc_eq t2{hr} (t0{hr} `>>` W8.of_int 32) cf1; move: ha2;
      case (W64.addc t2{hr} (t0{hr} `>>` W8.of_int 32) cf1) => cf2 s2 /= eq2.
    have ha3 := addc_eq t3{hr} p3_lo cf2; move: ha3;
      case (W64.addc t3{hr} p3_lo cf2) => cf3 s3 /= eq3.
    have ha4 := addc_eq t4{hr} p3_hi cf3; move: ha4;
      case (W64.addc t4{hr} p3_hi cf3) => cf4 s4 /= eq4.
    have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
      case (W64.addc W64.zero W64.zero cf4) => cf5 s0 /= eq5.
    have hdecomp := p256_shift32_decomp t0{hr}.
    have ? := to_uint_bound t0{hr}; have ? := to_uint_bound t1{hr};
    have ? := to_uint_bound t2{hr}; have ? := to_uint_bound t3{hr}; have ? := to_uint_bound t4{hr}.
    have ? := to_uint_bound s1; have ? := to_uint_bound s2;
    have ? := to_uint_bound s3; have ? := to_uint_bound s4; have ? := to_uint_bound s0.
    have hP : P_256 = (W - 1) + W * 4294967295 + W3 * P256_P3 by rewrite /P_256 /W3 /W2 /W.
    have hbig :
      W * (val5 s1 s2 s3 s4 s0 + W5 * b2i cf5) =
      val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + W64.to_uint t0{hr} * P_256.
    + move: emp3 eq1 eq2 eq3 eq4 eq5 hdecomp;
      rewrite ?hp3 hP ?W64.to_uint0 ?b2i0 /val5 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : !cf5.
    + move: hbig hbd; rewrite /P_256 /W5 /W4 /W3 /W2 /W /b2i; smt().
    exists (W64.to_uint t0{hr}).
    split; first by smt().
    split; [move: hbig; rewrite hnc b2i0 hsum; smt() |].
    move: hbig hbd; rewrite hnc b2i0 /P_256 /W5 /W4 /W3 /W2 /W; smt().
qed.

lemma pub_fp_cios_row_ll : islossless P256_point_pub.M.fp_cios_row.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_cios_row_spec (i0 i1 i2 i3 i4 : W64.t) (la_in : W64.t Array4.t) (m_in : W64.t) :
  val5 i0 i1 i2 i3 i4 < 2 * P_256 => val4_arr la_in < P_256 =>
  phoare [ P256_point_pub.M.fp_cios_row :
    t0 = i0 /\ t1 = i1 /\ t2 = i2 /\ t3 = i3 /\ t4 = i4 /\
    la = la_in /\ m = m_in ==>
    exists k, 0 <= k < W /\
      W * val5 res.`1 res.`2 res.`3 res.`4 res.`5 =
        val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in + k * P_256 /\
      val5 res.`1 res.`2 res.`3 res.`4 res.`5 < 2 * P_256
  ] = 1%r.
proof.
  move=> hT hla; conseq (: true ==> true) (pub_fp_cios_row_hoare i0 i1 i2 i3 i4 la_in m_in) => //;
    [smt() | exact pub_fp_cios_row_ll].
qed.

lemma pub_fp_mul_m_hoare (la_in lb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul_m :
    la = la_in /\ lb = lb_in /\
    val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr lb_in * R_INV_P256) %% P_256
  ].
proof.
  proc.
  seq 28 : (la = la_in /\ lb = lb_in /\
            val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 /\
            val5 t1 t2 t3 t4 t0 < 2 * P_256 /\
            exists k0, 0 <= k0 < W /\
              W * val5 t1 t2 t3 t4 t0 = W64.to_uint lb_in.[0] * val4_arr la_in + k0 * P_256).
  - inline P256_point_pub.M.mulx_u64; wp; skip => /> hla hlb.
    rewrite !set0_64E /=.
    have hrow := row0_mul_eq lb_in.[0] la_in.[0] la_in.[1] la_in.[2] la_in.[3].
    move: hrow;
    case (MULX_64 lb_in.[0] la_in.[0]) => r1 r0 /=;
    case (MULX_64 lb_in.[0] la_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 r1 lo1 false) => cf1 r1' /=;
    case (MULX_64 lb_in.[0] la_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 lb_in.[0] la_in.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ hr0].
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hp3 : W64.to_uint (W64.of_int P256_P3) = P256_P3 by rewrite W64.of_uintK W64_mod /W.
    have hm := mulx_eq r0 (W64.of_int P256_P3); move: hm;
      case (MULX_64 r0 (W64.of_int P256_P3)) => p3_hi p3_lo /= emp3.
    have ha1 := addc_eq r1' (r0 `<<` W8.of_int 32) false; move: ha1;
      case (W64.addc r1' (r0 `<<` W8.of_int 32) false) => dcf1 s1 /= eq1.
    have ha2 := addc_eq r2 (r0 `>>` W8.of_int 32) dcf1; move: ha2;
      case (W64.addc r2 (r0 `>>` W8.of_int 32) dcf1) => dcf2 s2 /= eq2.
    have ha3 := addc_eq r3 p3_lo dcf2; move: ha3;
      case (W64.addc r3 p3_lo dcf2) => dcf3 s3 /= eq3.
    have ha4 := addc_eq r4 p3_hi dcf3; move: ha4;
      case (W64.addc r4 p3_hi dcf3) => dcf4 s4 /= eq4.
    have ha5 := addc_eq W64.zero W64.zero dcf4; move: ha5;
      case (W64.addc W64.zero W64.zero dcf4) => dcf5 s0 /= eq5.
    have hdecomp := p256_shift32_decomp r0.
    have ? := to_uint_bound r0; have ? := to_uint_bound r1'; have ? := to_uint_bound r2;
    have ? := to_uint_bound r3; have ? := to_uint_bound r4;
    have ? := to_uint_bound s1; have ? := to_uint_bound s2; have ? := to_uint_bound s3;
    have ? := to_uint_bound s4; have ? := to_uint_bound s0;
    have ? := to_uint_bound lb_in.[0]; have ? := val4_arr_bounds la_in.
    have hP : P_256 = (W - 1) + W * 4294967295 + W3 * P256_P3 by rewrite /P_256 /W3 /W2 /W.
    have hmul_bd : W64.to_uint lb_in.[0] * val4_arr la_in < W * P_256.
    + have : W64.to_uint lb_in.[0] * val4_arr la_in <= (W - 1) * P_256 by smt().
      smt(P_256_pos).
    have hbig :
      W * (val5 s1 s2 s3 s4 s0 + W5 * b2i dcf5) =
      W64.to_uint lb_in.[0] * val4_arr la_in + W64.to_uint r0 * P_256.
    + move: emp3 eq1 eq2 eq3 eq4 eq5 hdecomp hr0.
      rewrite ?hp3 hP ?W64.to_uint0 ?b2i0 /val5 /val4_arr /val4 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : !dcf5.
    + move: hbig hmul_bd; rewrite /P_256 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hres : W * val5 s1 s2 s3 s4 s0 = W64.to_uint lb_in.[0] * val4_arr la_in + W64.to_uint r0 * P_256
      by move: hbig; rewrite hnc b2i0; smt().
    split; first by move: hres hmul_bd; rewrite /P_256 /W; smt().
    exists (W64.to_uint r0); smt().
  seq 2 : (la = la_in /\ lb = lb_in /\
           val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 /\
           val5 t0 t1 t2 t3 t4 < 2 * P_256 /\
           exists k1, 0 <= k1 < W2 /\
             W2 * val5 t0 t1 t2 t3 t4 =
               (W64.to_uint lb_in.[0] + W * W64.to_uint lb_in.[1]) * val4_arr la_in + k1 * P_256).
  - ecall (pub_fp_cios_row_hoare t1 t2 t3 t4 t0 la m); wp; skip => /> &hr hla hlb hbd k0 hk0_lo hk0_hi hrow0 r1 k1 hk1_lo hk1_hi hrow1 hbd1.
    exists (k0 + W * k1); split; first by rewrite /W2; smt().
    have -> : W2 * val5 r1.`1 r1.`2 r1.`3 r1.`4 r1.`5 = W * (W * val5 r1.`1 r1.`2 r1.`3 r1.`4 r1.`5) by rewrite /W2; ring.
    rewrite hrow1.
    have -> : W * (val5 t1{hr} t2{hr} t3{hr} t4{hr} t0{hr} + W64.to_uint lb_in.[1] * val4_arr la_in + k1 * P_256) =
              W * val5 t1{hr} t2{hr} t3{hr} t4{hr} t0{hr} + (W * W64.to_uint lb_in.[1]) * val4_arr la_in + (W * k1) * P_256 by ring.
    rewrite hrow0; ring.
  seq 2 : (la = la_in /\ lb = lb_in /\
           val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 /\
           val5 t0 t1 t2 t3 t4 < 2 * P_256 /\
           exists k2, 0 <= k2 < W3 /\
             W3 * val5 t0 t1 t2 t3 t4 =
               (W64.to_uint lb_in.[0] + W * W64.to_uint lb_in.[1] + W2 * W64.to_uint lb_in.[2]) * val4_arr la_in + k2 * P_256).
  - ecall (pub_fp_cios_row_hoare t0 t1 t2 t3 t4 la m); wp; skip => /> &hr hla hlb hbd k1 hk1_lo hk1_hi hrow1 r2 k2 hk2_lo hk2_hi hrow2 hbd2.
    exists (k1 + W2 * k2); split; first by rewrite /W3 /W2; smt().
    have -> : W3 * val5 r2.`1 r2.`2 r2.`3 r2.`4 r2.`5 = W2 * (W * val5 r2.`1 r2.`2 r2.`3 r2.`4 r2.`5) by rewrite /W3 /W2; ring.
    rewrite hrow2.
    have -> : W2 * (val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + W64.to_uint lb_in.[2] * val4_arr la_in + k2 * P_256) =
              W2 * val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + (W2 * W64.to_uint lb_in.[2]) * val4_arr la_in + (W2 * k2) * P_256 by ring.
    rewrite hrow1; ring.
  seq 2 : (val4_arr la_in < P_256 /\ val4_arr lb_in < P_256 /\
           (t4 = W64.zero \/ t4 = W64.one) /\
           val4 t0 t1 t2 t3 + W4 * W64.to_uint t4 < 2 * P_256 /\
           exists k3, 0 <= k3 < W4 /\
             W4 * (val4 t0 t1 t2 t3 + W4 * W64.to_uint t4) = val4_arr la_in * val4_arr lb_in + k3 * P_256).
  - ecall (pub_fp_cios_row_hoare t0 t1 t2 t3 t4 la m); wp; skip => /> &hr hla hlb hbd k2 hk2_lo hk2_hi hrow2 r3 k3 hk3_lo hk3_hi hrow3 hbd3.
    have hval_eq : val5 r3.`1 r3.`2 r3.`3 r3.`4 r3.`5 = val4 r3.`1 r3.`2 r3.`3 r3.`4 + W4 * W64.to_uint r3.`5
      by rewrite /val5 /val4; ring.
    have hr3_5 : r3.`5 = W64.zero \/ r3.`5 = W64.one.
    + have ? := to_uint_bound r3.`5; have ? := val4_bounds r3.`1 r3.`2 r3.`3 r3.`4.
      have hbd' : W4 * W64.to_uint r3.`5 < 2 * W4 by move: hbd3 hval_eq; rewrite /P_256 /W4 /W3 /W2 /W; smt().
      have ? : W64.to_uint r3.`5 = 0 \/ W64.to_uint r3.`5 = 1 by move: hbd'; rewrite /W4; smt().
      by case (W64.to_uint r3.`5 = 0) => h;
        [left; rewrite W64.to_uint_eq W64.to_uint0 h | right; rewrite W64.to_uint_eq W64.to_uint1; smt()].
    split; [exact hr3_5 |].
    exists (k2 + W3 * k3); split; first by rewrite /W4 /W3; smt().
    have -> : W4 * (val4 r3.`1 r3.`2 r3.`3 r3.`4 + W4 * W64.to_uint r3.`5) =
              W3 * (W * val5 r3.`1 r3.`2 r3.`3 r3.`4 r3.`5) by rewrite -hval_eq /W4 /W3; ring.
    rewrite hrow3.
    have -> : W3 * (val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + W64.to_uint lb_in.[3] * val4_arr la_in + k3 * P_256) =
              W3 * val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + (W3 * W64.to_uint lb_in.[3]) * val4_arr la_in + (W3 * k3) * P_256 by ring.
    rewrite hrow2 /val4_arr /val4; ring.
  ecall (pub_fp_sub_p_if_ge_hoare t0 t1 t2 t3 t4); skip => /> &hr hla hlb hc4 hbd k3 hk3_lo hk3_hi htot res_fp hres_lo hres_hi hres_mod.
  apply (mont_unique (val4 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4)
                     (val4_arr la_in * val4_arr lb_in) W4 R_INV_P256 P_256).
  - exact P_256_pos.
  - exact p256_mont_inv.
  - by smt().
  - rewrite hres_mod -modzDml -modzMml modz_mod modzMml modzDml.
    have -> : (val4 t0{hr} t1{hr} t2{hr} t3{hr} + W4 * W64.to_uint t4{hr}) * W4 - val4_arr la_in * val4_arr lb_in =
              k3 * P_256 by smt().
    by rewrite modzMl.
qed.

lemma pub_fp_mul_m_ll : islossless P256_point_pub.M.fp_mul_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_mul_m_spec (la_in lb_in : W64.t Array4.t) :
  val4_arr la_in < P_256 => val4_arr lb_in < P_256 =>
  phoare [ P256_point_pub.M.fp_mul_m :
    la = la_in /\ lb = lb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr lb_in * R_INV_P256) %% P_256
  ] = 1%r.
proof.
  by move=> hla hlb; conseq (: true ==> true) (pub_fp_mul_m_hoare la_in lb_in) => //;
    exact pub_fp_mul_m_ll.
qed.

lemma pub_fp_sqr_m_ll : islossless P256_point_pub.M.fp_sqr_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_sqr_m_spec (la_in : W64.t Array4.t) :
  val4_arr la_in < P_256 =>
  phoare [ P256_point_pub.M.fp_sqr_m :
    la = la_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr la_in * R_INV_P256) %% P_256
  ] = 1%r.
proof.
  move=> hla; conseq (: true ==> true) (_ : la = la_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr la_in * R_INV_P256) %% P_256) => //;
    last exact pub_fp_sqr_m_ll.
  proc; seq 1 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 = val4_arr la_in * val4_arr la_in).
  - by ecall (pub_sqr_4x4_stack_hoare la); skip => /> r_s ->.
  ecall (pub_fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr ->.
  have ? := val4_arr_bounds la_in; rewrite /W4; smt(P_256_pos).
qed.

lemma pub_fp_sqr_m_hoare (la_in : W64.t Array4.t) :
  val4_arr la_in < P_256 =>
  hoare [ P256_point_pub.M.fp_sqr_m :
    la = la_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr la_in * R_INV_P256) %% P_256
  ].
proof. by move=> hla; conseq (pub_fp_sqr_m_spec la_in hla). qed.

lemma pub_fp_add_m_ll : islossless P256_point_pub.M.fp_add_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_add_m_spec (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  phoare [ P256_point_pub.M.fp_add_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in + val4_arr sb_in) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt hb_lt; proc.
  wp; ecall (pub_fp_sub_p_if_ge_spec a0 a1 a2 a3 c4); wp; skip => />.
  rewrite !set0_64E /=.
  have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3]
                        sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3] false.
  move: hc;
  case (ADCX_64 sa_in.[0] sb_in.[0] false) => c1 s0 /=;
  case (ADCX_64 sa_in.[1] sb_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 sa_in.[2] sb_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 sa_in.[3] sb_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
    case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4.
  - have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = val4_arr sa_in + val4_arr sb_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; [split; [exact hc4_bit | smt()] | move=> _ _ r hlo hhi hmod; rewrite hmod hsum; smt()].
qed.

lemma pub_fp_add_m_hoare (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  hoare [ P256_point_pub.M.fp_add_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in + val4_arr sb_in) %% P_256
  ].
proof. by move=> ha hb; conseq (pub_fp_add_m_spec sa_in sb_in ha hb). qed.

lemma pub_fp_mul2_m_ll : islossless P256_point_pub.M.fp_mul2_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_mul2_m_spec (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_mul2_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (2 * val4_arr sa_in) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt; proc.
  wp; ecall (pub_fp_sub_p_if_ge_spec a0 a1 a2 a3 c4); wp; skip => />.
  rewrite !set0_64E /=.
  have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3]
                        sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
  move: hc;
  case (ADCX_64 sa_in.[0] sa_in.[0] false) => c1 s0 /=;
  case (ADCX_64 sa_in.[1] sa_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 sa_in.[2] sa_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 sa_in.[3] sa_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
    case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4.
  - have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = 2 * val4_arr sa_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; [split; [exact hc4_bit | smt()] | move=> _ _ r hlo hhi hmod; rewrite hmod hsum; smt()].
qed.

lemma pub_fp_mul2_m_hoare (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  hoare [ P256_point_pub.M.fp_mul2_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (2 * val4_arr sa_in) %% P_256
  ].
proof. by move=> ha; conseq (pub_fp_mul2_m_spec sa_in ha). qed.

lemma pub_fp_mul3_m_ll : islossless P256_point_pub.M.fp_mul3_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_mul3_m_spec (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_mul3_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt; conseq (: true ==> true) (_ :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256
  ) => //; last exact pub_fp_mul3_m_ll.
  proc.
  seq 12 : (sa = sa_in /\ 0 <= val4 a0 a1 a2 a3 < P_256 /\
            val4 a0 a1 a2 a3 = (2 * val4_arr sa_in) %% P_256).
  - ecall (pub_fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => &hr ->.
    rewrite !set0_64E /=.
    have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3]
                          sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
    move: hc;
    case (ADCX_64 sa_in.[0] sa_in.[0] false) => c1 s0 /=;
    case (ADCX_64 sa_in.[1] sa_in.[1] c1) => c2 s1 /=;
    case (ADCX_64 sa_in.[2] sa_in.[2] c2) => c3 s2 /=;
    case (ADCX_64 sa_in.[3] sa_in.[3] c3) => cf4 s3 /= heq4.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
      case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
    have hc4_eq : W64.to_uint c4_out = b2i cf4.
    + have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
    have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
    + by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
    have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = 2 * val4_arr sa_in
      by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
    by split; [split; [exact hc4_bit | smt()] | move=> _ r [hbd hmod]; rewrite hmod hsum; smt()].
  wp; ecall (pub_fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => &hr [-> [h2_bd h2_mod]].
  rewrite !set0_64E /=.
  have hc := add4_chain a0{hr} a1{hr} a2{hr} a3{hr}
                        sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
  move: hc;
  case (ADCX_64 a0{hr} sa_in.[0] false) => c1 s0 /=;
  case (ADCX_64 a1{hr} sa_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 a2{hr} sa_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 a3{hr} sa_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
    case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4.
  - have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = val4 a0{hr} a1{hr} a2{hr} a3{hr} + val4_arr sa_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; [split; [exact hc4_bit | smt()] |].
  move=> _ r [hbd hmod]; split; [exact hbd |].
  rewrite hmod hsum h2_mod -modzDml modz_mod modzDml.
  have -> : 2 * val4_arr sa_in + val4_arr sa_in = 3 * val4_arr sa_in by ring.
  done.
qed.

lemma pub_fp_mul3_m_hoare (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  hoare [ P256_point_pub.M.fp_mul3_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256
  ].
proof. by move=> ha; conseq (pub_fp_mul3_m_spec sa_in ha). qed.

lemma pub_fp_sub_m_ll : islossless P256_point_pub.M.fp_sub_m.
proof. by proc; islossless. qed.

lemma pub_fp_sub_m_spec (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  phoare [ P256_point_pub.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in - val4_arr sb_in) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt hb_lt; proc; wp; skip => />.
  rewrite !set0_64E /=.
  have hsub := sub4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3]
                          sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3] false.
  move: hsub;
  case (sbb_64 sa_in.[0] sb_in.[0] false) => c1 d0 /=;
  case (sbb_64 sa_in.[1] sb_in.[1] c1) => c2 d1 /=;
  case (sbb_64 sa_in.[2] sb_in.[2] c2) => c3 d2 /=;
  case (sbb_64 sa_in.[3] sb_in.[3] c3) => cf d3 /= heq_sub.
  have hm : (W64.subc W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
  - rewrite W64.subcE /=; case cf => /=;
      by rewrite W64.to_uint_eq ?W64.to_uint0 ?W64.to_uint_onew ?b2i1 ?b2i0 ?W64.of_uintK W64_mod /W //=.
  rewrite ?sbb_mask ?hm /=.
  have hmk0 : (W64.of_int P256_P0 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P0 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk1 : (W64.of_int P256_P1 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P1 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk2 : (W64.zero `&` (if cf then W64.onew else W64.zero)) = W64.zero by rewrite W64.and0w.
  have hmk3 : (W64.of_int P256_P3 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P3 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  rewrite hmk0 hmk1 ?hmk2 hmk3 /=.
  have ha := add4_chain d0 d1 d2 d3
               (if cf then W64.of_int P256_P0 else W64.zero)
               (if cf then W64.of_int P256_P1 else W64.zero)
               W64.zero
               (if cf then W64.of_int P256_P3 else W64.zero) false.
  move: ha;
  case (ADCX_64 d0 (if cf then W64.of_int P256_P0 else W64.zero) false) => ac1 r0 /=;
  case (ADCX_64 d1 (if cf then W64.of_int P256_P1 else W64.zero) ac1) => ac2 r1 /=;
  case (ADCX_64 d2 W64.zero ac2) => ac3 r2 /=;
  case (ADCX_64 d3 (if cf then W64.of_int P256_P3 else W64.zero) ac3) => ac4 r3 /= heq_add.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256
    by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have hm_val :
    val4 (if cf then W64.of_int P256_P0 else W64.zero)
         (if cf then W64.of_int P256_P1 else W64.zero) W64.zero
         (if cf then W64.of_int P256_P3 else W64.zero) = b2i cf * P_256
    by case cf; [rewrite b2i1 hP | rewrite b2i0 /val4 ?W64.to_uint0].
  have ? := val4_arr_bounds sa_in; have ? := val4_arr_bounds sb_in;
  have ? := val4_bounds d0 d1 d2 d3; have ? := val4_bounds r0 r1 r2 r3.
  have hval : val4 r0 r1 r2 r3 + W4 * b2i ac4 =
              val4_arr sa_in - val4_arr sb_in + b2i cf * (P_256 + W4)
    by move: heq_sub heq_add hm_val; rewrite ?b2i0 /= /val4_arr /W4 /b2i; smt().
  have hc_match : ac4 = cf.
  - case cf => hcf; move: hval; rewrite hcf ?b2i0 ?b2i1 /b2i; [rewrite /P_256 /W4 /W3 /W2 /W; smt() | smt()].
  have hfinal : val4 r0 r1 r2 r3 = val4_arr sa_in - val4_arr sb_in + b2i cf * P_256
    by move: hval; rewrite hc_match /b2i /W4; smt().
  split; first by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
  apply (mod_cong_shift (val4 r0 r1 r2 r3) (val4_arr sa_in - val4_arr sb_in) (b2i cf) P_256);
    [move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt() | exact hfinal].
qed.

lemma pub_fp_sub_m_hoare (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  hoare [ P256_point_pub.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in - val4_arr sb_in) %% P_256
  ].
proof. by move=> ha hb; conseq (pub_fp_sub_m_spec sa_in sb_in ha hb). qed.

lemma pub_fp_neg_regs_ll : islossless P256_point_pub.M.fp_neg_regs.
proof. by proc; islossless. qed.

lemma pub_fp_neg_regs_spec (x0 x1 x2 x3 : W64.t) :
  val4 x0 x1 x2 x3 < P_256 =>
  phoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt; proc; wp; skip => />.
  rewrite nz_mask_neg /= or4_zero.
  have hsub := sub4_chain (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3)
                          x0 x1 x2 x3 false.
  move: hsub;
  case (sbb_64 (W64.of_int P256_P0) x0 false) => c1 d0 /=;
  case (sbb_64 (W64.of_int P256_P1) x1 c1) => c2 d1 /=;
  case (sbb_64 W64.zero x2 c2) => c3 d2 /=;
  case (sbb_64 (W64.of_int P256_P3) x3 c3) => cf d3 /= heq.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256
    by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have ? := val4_bounds x0 x1 x2 x3; have ? := val4_bounds d0 d1 d2 d3.
  have hbf : !cf by move: heq; rewrite hP b2i0 /= /P_256 /W4 /W3 /W2 /W /b2i; smt().
  have hd_val : val4 d0 d1 d2 d3 = P_256 - val4 x0 x1 x2 x3
    by move: heq; rewrite hP hbf b2i0 /=; smt().
  case (x0 = W64.zero /\ x1 = W64.zero /\ x2 = W64.zero /\ x3 = W64.zero) => [[h0 [h1 [h2 h3]]] | hnz].
  - rewrite /= ?andw_zero_r.
    have hzero : val4 x0 x1 x2 x3 = 0 by rewrite h0 h1 h2 h3 /val4 ?W64.to_uint0.
    rewrite hzero /= /val4 ?W64.to_uint0 /= ?mod0z; smt(P_256_pos).
  - rewrite /= ?andw_onew_r.
    have hgt0 : 0 < val4 x0 x1 x2 x3 by move: hnz; rewrite -val4_eq0; smt().
    split; first by smt().
    apply (mod_cong_shift (val4 d0 d1 d2 d3) (- val4 x0 x1 x2 x3) 1 P_256);
      [smt() | rewrite hd_val; smt()].
qed.

lemma pub_fp_neg_regs_hoare (x0 x1 x2 x3 : W64.t) :
  val4 x0 x1 x2 x3 < P_256 =>
  hoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ].
proof. by move=> ha; conseq (pub_fp_neg_regs_spec x0 x1 x2 x3 ha). qed.

lemma pub_fp_to_mont_m_ll : islossless P256_point_pub.M.fp_to_mont_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_to_mont_m_spec (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_to_mont_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * W4) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt; conseq (: true ==> true) (_ :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * W4) %% P_256
  ) => //; last exact pub_fp_to_mont_m_ll.
  proc.
  ecall (pub_fp_mul_m_hoare sa sr2); wp; skip => &hr -> /=.
  have hr2 : val4_arr witness.[0 <- W64.of_int 3].[1 <- W64.of_int R2_P256_1]
                      .[2 <- W64.of_int R2_P256_2].[3 <- W64.of_int R2_P256_3] = W8 %% P_256
    by rewrite /val4_arr !Array4.get_setE //= p256_r2_val.
  split; [split; [exact ha_lt | by rewrite hr2 ltz_mod; exact P_256_pos] |].
  move=> _ r [hbd hmod]; split; [exact hbd | rewrite hmod hr2].
  have h1 : val4_arr sa_in * (W8 %% P_256) %% P_256 = (val4_arr sa_in * W8) %% P_256
    by rewrite -modzMmr modz_mod modzMmr.
  rewrite -modzMml h1 modzMml.
  have -> : val4_arr sa_in * W8 * R_INV_P256 = val4_arr sa_in * W4 * (W4 * R_INV_P256)
    by rewrite /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; ring.
  by rewrite -modzMmr p256_mont_inv mulr1.
qed.

lemma pub_fp_to_mont_m_hoare (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  hoare [ P256_point_pub.M.fp_to_mont_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * W4) %% P_256
  ].
proof. by move=> ha; conseq (pub_fp_to_mont_m_spec sa_in ha). qed.

lemma pub_fp_from_mont_m_ll : islossless P256_point_pub.M.fp_from_mont_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fp_from_mont_m_spec (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ] = 1%r.
proof.
  move=> ha_lt; conseq (: true ==> true) (_ :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ) => //; last exact pub_fp_from_mont_m_ll.
  proc.
  ecall (pub_fp_sub_p_if_ge_hoare r0 r1 r2 r3 z); wp.
  do 4! ecall (pub_fp_red_step_hoare r0 r1 r2 r3).
  wp; skip => &hr -> /=.
  move=> r1 e1 r2 e2 r3 e3 r4 e4.
  have ? := val4_arr_bounds sa_in; have ? := to_uint_bound sa_in.[0];
  have ? := to_uint_bound r1.`1; have ? := to_uint_bound r2.`1; have ? := to_uint_bound r3.`1.
  pose k := W64.to_uint sa_in.[0] + W * W64.to_uint r1.`1 + W2 * W64.to_uint r2.`1 + W3 * W64.to_uint r3.`1.
  have hk_bd : 0 <= k < W4 by rewrite /k /W4 /W3 /W2 /W; smt().
  have hbig : W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4 = val4_arr sa_in + k * P_256.
  - move: e1 e2 e3 e4; rewrite /k /val4_arr /W4 /W3 /W2 /W; smt().
  have hlt : val4 r4.`1 r4.`2 r4.`3 r4.`4 + W4 * W64.to_uint W64.zero < 2 * P_256.
  - rewrite W64.to_uint0 /=; move: hbig hk_bd ha_lt; rewrite /W4 /P_256; smt().
  split; [by move: hlt; rewrite W64.to_uint0 /= |].
  move=> _ r_fin [hbd hmod]; split; [exact hbd |].
  apply (mont_unique (val4 r_fin.`1 r_fin.`2 r_fin.`3 r_fin.`4) (val4_arr sa_in) W4 R_INV_P256 P_256).
  - exact P_256_pos.
  - exact p256_mont_inv.
  - by smt().
  - rewrite hmod -modzDml -modzMml modz_mod modzMml modzDml.
    have -> : val4 r4.`1 r4.`2 r4.`3 r4.`4 * W4 - val4_arr sa_in = k * P_256 by smt().
    by rewrite modzMl.
qed.

lemma pub_fp_from_mont_m_hoare (sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  hoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ].
proof. by move=> ha; conseq (pub_fp_from_mont_m_spec sa_in ha). qed.

lemma pub_fn_mul_m_ll : islossless P256_point_pub.M.fn_mul_m.
proof. by proc; inline *; islossless. qed.

lemma pub_fn_mul_m_spec (sa_in sb_in : W64.t Array4.t) :
  (val4_arr sa_in < N_256 \/ val4_arr sb_in < N_256) =>
  phoare [ P256_point_pub.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * val4_arr sb_in) %% N_256
  ] = 1%r.
proof.
  move=> hlt; conseq (: true ==> true) (_ :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * val4_arr sb_in) %% N_256
  ) => //; last exact pub_fn_mul_m_ll.
  proc.
  seq 4 : (0 <= val4 t0 t1 t2 t3 < N_256 /\
           val4 t0 t1 t2 t3 = (val4_arr sa_in * val4_arr sb_in * R_INV_N256) %% N_256).
  - ecall (pub_fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7).
    ecall (pub_mul_4x4_stack_hoare sa sb); wp; skip => &hr /= [-> ->] /= rm -> /=.
    have ? := val4_arr_bounds sa_in; have ? := val4_arr_bounds sb_in.
    by rewrite /W4 /N_256 /W3 /W2 /W; smt().
  ecall (pub_fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7).
  ecall (pub_mul_4x4_stack_hoare smid sr2); wp; skip => &hr [ht_bd ht_mod] /= r1 -> /=.
  have hmid : val4_arr smid{hr}.[0 <- t0{hr}].[1 <- t1{hr}].[2 <- t2{hr}].[3 <- t3{hr}] =
              (val4_arr sa_in * val4_arr sb_in * R_INV_N256) %% N_256
    by rewrite /val4_arr !Array4.get_setE //= ht_mod /val4.
  have hsr2 : val4_arr sr2{hr}.[0 <- W64.of_int 9449762124159643298]
                       .[1 <- W64.of_int 5087230966250696614].[2 <- W64.of_int 2901921493521525849]
                       .[3 <- W64.of_int 7413256579398063648] = W8 %% N_256
    by rewrite /val4_arr !Array4.get_setE //= p256_n_r2_val4.
  have hlt2 : W8 %% N_256 < N_256 /\ 0 <= W8 %% N_256 by rewrite modz_ge0 ?ltz_mod; exact N_256_pos.
  have hmid_bd : val4_arr smid{hr}.[0 <- t0{hr}].[1 <- t1{hr}].[2 <- t2{hr}].[3 <- t3{hr}] < N_256
    by rewrite hmid ltz_mod; exact N_256_pos.
  rewrite hmid hsr2.
  split; first by rewrite /W4 /N_256 /W3 /W2 /W; smt().
  move=> _ r2 [hbd2 hmod2].
  split; [exact hbd2 | rewrite hmod2].
  have h1 : (val4_arr sa_in * val4_arr sb_in * R_INV_N256) %% N_256 * (W8 %% N_256) %% N_256 =
            (val4_arr sa_in * val4_arr sb_in * R_INV_N256 * W8) %% N_256
    by rewrite modzMml modzMmr.
  rewrite -modzMml h1 modzMml.
  have -> : val4_arr sa_in * val4_arr sb_in * R_INV_N256 * W8 * R_INV_N256 =
            val4_arr sa_in * val4_arr sb_in * (W4 * R_INV_N256) * (W4 * R_INV_N256)
    by rewrite /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; ring.
  by rewrite -modzMmr p256_n_mont_inv mulr1 -modzMmr p256_n_mont_inv mulr1.
qed.

lemma pub_fn_mul_m_hoare (sa_in sb_in : W64.t Array4.t) :
  (val4_arr sa_in < N_256 \/ val4_arr sb_in < N_256) =>
  hoare [ P256_point_pub.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * val4_arr sb_in) %% N_256
  ].
proof. by move=> hlt; conseq (pub_fn_mul_m_spec sa_in sb_in hlt). qed.

(* ============================================================================ *)
(* Part 4: Cold / Public Verification Field Helpers                             *)
(* ============================================================================ *)

local lemma pub_fp_sqr_m_call (la_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr la_in * val4_arr la_in * R_INV_P256) %% P_256
  ].
proof.
  case (val4_arr la_in < P_256) => [hla | hbad];
    [by conseq (pub_fp_sqr_m_hoare la_in hla) => /> | by bypr => &m [#]; smt()].
qed.

local lemma pub_fp_mul3_m_call (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256
  ].
proof.
  case (val4_arr sa_in < P_256) => [ha | hbad];
    [by conseq (pub_fp_mul3_m_hoare sa_in ha) => /> | by bypr => &m [#]; smt()].
qed.

local lemma pub_fp_sub_m_call (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in - val4_arr sb_in) %% P_256
  ].
proof.
  case (val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256) => [[ha hb] | hbad];
    [by conseq (pub_fp_sub_m_hoare sa_in sb_in ha hb) => /> | by bypr => &m [#]; smt()].
qed.

local lemma pub_fp_add_m_call (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in + val4_arr sb_in) %% P_256
  ].
proof.
  case (val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256) => [[ha hb] | hbad];
    [by conseq (pub_fp_add_m_hoare sa_in sb_in ha hb) => /> | by bypr => &m [#]; smt()].
qed.

local lemma pub_fp_to_mont_m_call (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_to_mont_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * W4) %% P_256
  ].
proof.
  case (val4_arr sa_in < P_256) => [ha | hbad];
    [by conseq (pub_fp_to_mont_m_hoare sa_in ha) => /> | by bypr => &m [#]; smt()].
qed.

lemma pub_fp_sqr_n_pub_ll : islossless P256_point_pub.M.fp_sqr_n_pub.
proof.
  proc; wp; while true (W64.to_uint cnt).
  - move=> z; wp; call pub_fp_sqr_m_ll; skip => &hr [hult <-] /=.
    have hpos : 0 < W64.to_uint cnt{hr}
      by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
    by rewrite W64.to_uintB; [rewrite W64.uleE ?W64.to_uint1 ?W64.of_uintK /=; smt() | rewrite ?W64.to_uint1 ?W64.of_uintK /=; smt()].
  - by wp; skip => />; smt(W64.ultE W64.to_uint0 W64.of_uintK to_uint_bound).
qed.

lemma pub_fp_sqr_n_pub_mpm (sa_in : W64.t Array4.t) (cnt_in : W64.t) (x e : int) :
  0 <= e =>
  val4_arr sa_in = mpm x e P_256 =>
  phoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = cnt_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256
  ] = 1%r.
proof.
  move=> he hsa; conseq (: true ==> true) (_ :
    sa = sa_in /\ cnt = cnt_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256
  ) => //; last exact pub_fp_sqr_n_pub_ll.
  proc.
  seq 9 : (0 <= val4_arr lx < P_256 /\
           val4_arr lx = mpm x e P_256 /\
           cnt = cnt_in).
  - wp; skip => &hr [-> ->] /=.
    have hlx : val4_arr witness.[0 <- sa_in.[0]].[1 <- sa_in.[1]]
                        .[2 <- sa_in.[2]].[3 <- sa_in.[3]] = val4_arr sa_in
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite hlx hsa mpm_bounds.
  seq 1 : (0 <= val4_arr lx < P_256 /\
           val4_arr lx = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256).
  - while (W64.to_uint cnt <= W64.to_uint cnt_in /\
           0 <= val4_arr lx < P_256 /\
           val4_arr lx = mpm x (e * exp 2 (W64.to_uint cnt_in - W64.to_uint cnt)) P_256).
    + wp; ecall (pub_fp_sqr_m_call lx); skip => &hr [[hcnt_le [hbd heq]] hult] /=.
      have hpos : 0 < W64.to_uint cnt{hr} by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
      split; [smt() | move=> _ r [hbd' rmod]].
      have hdec : W64.to_uint (cnt{hr} - W64.one) = W64.to_uint cnt{hr} - 1
        by rewrite W64.to_uintB; [rewrite W64.uleE ?W64.to_uint1 ?W64.of_uintK /=; smt() | rewrite ?W64.to_uint1 ?W64.of_uintK /=].
      have hnew : val4_arr lx{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
        by rewrite /val4_arr !Array4.get_setE //=.
      have hstep_pos : 0 <= W64.to_uint cnt_in - W64.to_uint cnt{hr} by smt().
      have he_nonneg : 0 <= e * exp 2 (W64.to_uint cnt_in - W64.to_uint cnt{hr}).
      * apply mulr_ge0; [exact he | exact (ltrW _ _ (pow2_ge0 _ hstep_pos))].
      have he_eq : e * exp 2 (W64.to_uint cnt_in - W64.to_uint cnt{hr}) * 2 =
                   e * exp 2 (W64.to_uint cnt_in - (W64.to_uint cnt{hr} - 1)).
      * by rewrite (_ : W64.to_uint cnt_in - (W64.to_uint cnt{hr} - 1) = (W64.to_uint cnt_in - W64.to_uint cnt{hr}) + 1) 1:/# exprS 1:hstep_pos; ring.
      rewrite hnew hdec rmod heq (mpm_sqr x _ he_nonneg) he_eq; smt(to_uint_bound).
    + skip => &hr [hbd [heq ->]].
      split; [by rewrite subrr expr0 ?mulr1 /= hbd heq |].
      move=> cnt_end lx_end hdone [hce [hxbd hxmod]].
      have hcz : W64.to_uint cnt_end = 0 by move: hdone; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt(to_uint_bound).
      by rewrite hxbd hxmod hcz /=.
  wp; skip => &hr [hbd heq] /=.
  have hres : val4_arr sa{hr}.[0 <- lx{hr}.[0]].[1 <- lx{hr}.[1]].[2 <- lx{hr}.[2]].[3 <- lx{hr}.[3]] = val4_arr lx{hr}
    by rewrite /val4_arr !Array4.get_setE //=.
  by rewrite hres.
qed.

lemma pub_fp_sqr_n_pub_hoare (sa_in : W64.t Array4.t) (cnt_in : W64.t) (x e : int) :
  0 <= e =>
  val4_arr sa_in = mpm x e P_256 =>
  hoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = cnt_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = mpm x (e * exp 2 (W64.to_uint cnt_in)) P_256
  ].
proof. by move=> he hsa; conseq (pub_fp_sqr_n_pub_mpm sa_in cnt_in x e he hsa). qed.

lemma pub_fp_sqr_n_pub_pow2_spec (sa_in : W64.t Array4.t) (cnt_in : W64.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = cnt_in ==>
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.ZModpRing.exp (fp_mont_fp (val4_arr sa_in)) (exp 2 (W64.to_uint cnt_in))
  ] = 1%r.
proof.
  move=> hla; conseq (: true ==> true) (_ :
    sa = sa_in /\ cnt = cnt_in ==>
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.ZModpRing.exp (fp_mont_fp (val4_arr sa_in)) (exp 2 (W64.to_uint cnt_in))
  ) => //; last exact pub_fp_sqr_n_pub_ll.
  proc.
  seq 9 : (0 <= val4_arr lx < P_256 /\
           fp_mont_fp (val4_arr lx) = fp_mont_fp (val4_arr sa_in) /\
           cnt = cnt_in).
  - wp; skip => &hr [-> ->] /=.
    have hlx : val4_arr witness.[0 <- sa_in.[0]].[1 <- sa_in.[1]]
                        .[2 <- sa_in.[2]].[3 <- sa_in.[3]] = val4_arr sa_in
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite hlx hla; have [? _] := val4_arr_bounds sa_in.
  seq 1 : (0 <= val4_arr lx < P_256 /\
           fp_mont_fp (val4_arr lx) = P256.Fp.ZModpRing.exp (fp_mont_fp (val4_arr sa_in)) (exp 2 (W64.to_uint cnt_in))).
  - while (W64.to_uint cnt <= W64.to_uint cnt_in /\
           0 <= val4_arr lx < P_256 /\
           fp_mont_fp (val4_arr lx) = P256.Fp.ZModpRing.exp (fp_mont_fp (val4_arr sa_in)) (exp 2 (W64.to_uint cnt_in - W64.to_uint cnt))).
    + wp; ecall (pub_fp_sqr_m_call lx); skip => &hr [[hcnt_le [hbd heq]] hult] /=.
      have hpos : 0 < W64.to_uint cnt{hr} by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
      split; [smt() | move=> _ r [hbd' rmod]].
      have hdec : W64.to_uint (cnt{hr} - W64.one) = W64.to_uint cnt{hr} - 1
        by rewrite W64.to_uintB; [rewrite W64.uleE ?W64.to_uint1 ?W64.of_uintK /=; smt() | rewrite ?W64.to_uint1 ?W64.of_uintK /=].
      have hnew : val4_arr lx{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
        by rewrite /val4_arr !Array4.get_setE //=.
      have hstep_pos : 0 <= W64.to_uint cnt_in - W64.to_uint cnt{hr} by smt().
      rewrite hnew hdec rmod fp_mont_fp_mul heq -P256.Fp.ZModpRing.expr2 -P256.Fp.ZModpRing.exprM.
      have he_eq : exp 2 (W64.to_uint cnt_in - W64.to_uint cnt{hr}) * 2 =
                   exp 2 (W64.to_uint cnt_in - (W64.to_uint cnt{hr} - 1)).
      * by rewrite (_ : W64.to_uint cnt_in - (W64.to_uint cnt{hr} - 1) = (W64.to_uint cnt_in - W64.to_uint cnt{hr}) + 1) 1:/# exprS //; ring.
      by rewrite he_eq; smt(to_uint_bound).
    + skip => &hr [hbd [heq ->]].
      split; [by rewrite subrr expr0 P256.Fp.ZModpRing.expr1 hbd heq |].
      move=> cnt_end lx_end hdone [hce [hxbd hxmod]].
      have hcz : W64.to_uint cnt_end = 0 by move: hdone; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt(to_uint_bound).
      by rewrite hxbd hxmod hcz /=.
  wp; skip => &hr [hbd heq] /=.
  have hres : val4_arr sa{hr}.[0 <- lx{hr}.[0]].[1 <- lx{hr}.[1]].[2 <- lx{hr}.[2]].[3 <- lx{hr}.[3]] = val4_arr lx{hr}
    by rewrite /val4_arr !Array4.get_setE //=.
  by rewrite hres.
qed.

lemma pub_fp_mul_cold_pub_ll : islossless P256_point_pub.M.fp_mul_cold_pub.
proof. by proc; wp; call pub_fp_mul_m_ll; wp. qed.

lemma pub_fp_mul_cold_pub_spec (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  phoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ] = 1%r.
proof.
  move=> hla hlb; conseq (: true ==> true) (_ :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ) => //; last exact pub_fp_mul_cold_pub_ll.
  proc; wp; ecall (pub_fp_mul_m_hoare la lb); wp; skip => &hr [-> ->] /=.
  have ha : val4_arr witness.[0 <- sa_in.[0]].[1 <- sa_in.[1]]
                     .[2 <- sa_in.[2]].[3 <- sa_in.[3]] = val4_arr sa_in
    by rewrite /val4_arr !Array4.get_setE //=.
  have hb : val4_arr witness.[0 <- sb_in.[0]].[1 <- sb_in.[1]]
                     .[2 <- sb_in.[2]].[3 <- sb_in.[3]] = val4_arr sb_in
    by rewrite /val4_arr !Array4.get_setE //=.
  rewrite ha hb; split; [by split; [exact hla | exact hlb] |].
  move=> _ r [hbd hmod].
  have hres : val4_arr sa_in.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
    by rewrite /val4_arr !Array4.get_setE //=.
  by rewrite hres hbd hmod /= fp_mont_fp_mul.
qed.

lemma pub_fp_mul_cold_pub_hoare (sa_in sb_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 => val4_arr sb_in < P_256 =>
  hoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ].
proof. by move=> hla hlb; conseq (pub_fp_mul_cold_pub_spec sa_in sb_in hla hlb). qed.

lemma pub_fp_to_mont_cold_pub_ll : islossless P256_point_pub.M.fp_to_mont_cold_pub.
proof. by proc; wp; call pub_fp_to_mont_m_ll; wp. qed.

lemma pub_fp_to_mont_cold_pub_spec (out_in sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  phoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ] = 1%r.
proof.
  move=> hla; conseq (: true ==> true) (_ :
    out_p = out_in /\ sa = sa_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ) => //; last exact pub_fp_to_mont_cold_pub_ll.
  proc; wp; ecall (pub_fp_to_mont_m_call la); wp; skip => &hr [-> ->] /=.
  have ha : val4_arr witness.[0 <- sa_in.[0]].[1 <- sa_in.[1]]
                     .[2 <- sa_in.[2]].[3 <- sa_in.[3]] = val4_arr sa_in
    by rewrite /val4_arr !Array4.get_setE //=.
  rewrite ha; split; [exact hla |].
  move=> _ r [hbd hmod].
  have hres : val4_arr out_in.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
    by rewrite /val4_arr !Array4.get_setE //=.
  by rewrite hres hbd hmod /= -mpm1 /= fp_mont_fp_to_mont.
qed.

lemma pub_fp_to_mont_cold_pub_hoare (out_in sa_in : W64.t Array4.t) :
  val4_arr sa_in < P_256 =>
  hoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ].
proof. by move=> hla; conseq (pub_fp_to_mont_cold_pub_spec out_in sa_in hla). qed.

lemma pub_p256_curve_rhs_pub_ll : islossless P256_point_pub.M.p256_curve_rhs_pub.
proof.
  proc; wp; call pub_fp_add_m_ll; wp; call pub_fp_sub_m_ll; wp;
    call pub_fp_mul3_m_ll; wp; call pub_fp_mul_m_ll; wp; call pub_fp_sqr_m_ll; wp; skip => />.
qed.

lemma pub_p256_curve_rhs_pub_spec (out_in sx_in : W64.t Array4.t) :
  val4_arr sx_in < P_256 =>
  phoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ] = 1%r.
proof.
  move=> hx_lt; conseq (: true ==> true) (_ :
    out_rhs = out_in /\ sx_m = sx_in ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ) => //; last exact pub_p256_curve_rhs_pub_ll.
  proc.
  seq 17 : (val4_arr lx = val4_arr sx_in /\ val4_arr lx < P_256 /\
            val4_arr ltmp < P_256 /\
            val4_arr ltmp = (val4_arr sx_in * val4_arr sx_in * R_INV_P256) %% P_256).
  - wp; ecall (pub_fp_sqr_m_call lx); wp; skip => &hr [-> ->] /=.
    have hlx : val4_arr witness.[0 <- sx_in.[0]].[1 <- sx_in.[1]]
                        .[2 <- sx_in.[2]].[3 <- sx_in.[3]] = val4_arr sx_in
      by rewrite /val4_arr !Array4.get_setE //=.
    rewrite hlx; split; [exact hx_lt |].
    move=> _ r [hbd hmod].
    have hhi : val4 r.`1 r.`2 r.`3 r.`4 < P_256 by smt().
    have htmp : val4_arr witness.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite htmp hhi hmod hx_lt.
  seq 5 : (val4_arr lx = val4_arr sx_in /\ val4_arr lx < P_256 /\
           val4_arr lrhs < P_256 /\
           fp_mont_fp (val4_arr lrhs) = fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in)).
  - wp; ecall (pub_fp_mul_m_hoare ltmp lx); skip => &hr [-> [hlx [htmp_lt htmp_eq]]] /=.
    split; [by split; [exact htmp_lt | exact hlx] |].
    move=> _ r [hbd hmod].
    have hhi : val4 r.`1 r.`2 r.`3 r.`4 < P_256 by smt().
    have hrhs : val4_arr lrhs{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite hrhs; split; [exact hlx | split; [exact hhi | rewrite hmod htmp_eq !fp_mont_fp_mul; ring]].
  seq 5 : (val4_arr lx = val4_arr sx_in /\ val4_arr lx < P_256 /\
           val4_arr lrhs < P_256 /\ val4_arr ltmp < P_256 /\
           fp_mont_fp (val4_arr lrhs) = fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) /\
           fp_mont_fp (val4_arr ltmp) = P256.f3 * fp_mont_fp (val4_arr sx_in)).
  - wp; ecall (pub_fp_mul3_m_call lx); skip => &hr [-> [hlx [hrhs_lt hfp3]]] /=.
    split; [exact hlx |].
    move=> _ r [hbd hmod].
    have hhi : val4 r.`1 r.`2 r.`3 r.`4 < P_256 by smt().
    have htmp : val4_arr ltmp{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite htmp; split; [exact hlx | split; [exact hrhs_lt | split; [exact hhi | split; [exact hfp3 | rewrite hmod fp_mont_fp_mul3]]]].
  seq 5 : (val4_arr lrhs < P_256 /\
           fp_mont_fp (val4_arr lrhs) =
             fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
             P256.f3 * fp_mont_fp (val4_arr sx_in)).
  - wp; ecall (pub_fp_sub_m_call lrhs ltmp); skip => &hr [hlx_eq [hlx [hrhs_lt [htmp_lt [hfp_x3 hfp_3x]]]]] /=.
    split; [by split; [exact hrhs_lt | exact htmp_lt] |].
    move=> _ r [hbd hmod].
    have hhi : val4 r.`1 r.`2 r.`3 r.`4 < P_256 by smt().
    have hrhs : val4_arr lrhs{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
      by rewrite /val4_arr !Array4.get_setE //=.
    by rewrite hrhs; split; [exact hhi | rewrite hmod fp_mont_fp_sub hfp_x3 hfp_3x].
  wp; ecall (pub_fp_add_m_call lrhs sbm); wp; skip => &hr [hrhs_lt hfp_sub] /=.
  have hsbm : val4_arr sbm{hr}.[0 <- W64.of_int 15608596021259845087].[1 <- W64.of_int 12461466548982526096]
                               .[2 <- W64.of_int 16546823903870267094].[3 <- W64.of_int 15866188208926050356] =
              (B_P256_val * W4) %% P_256
    by rewrite /val4_arr !Array4.get_setE //= p256_b_mont_val4.
  have hsbm_lt : (B_P256_val * W4) %% P_256 < P_256 by rewrite ltz_mod; exact P_256_pos.
  rewrite hsbm; split; [by split; [exact hrhs_lt | exact hsbm_lt] |].
  move=> _ r [hbd hmod].
  have hres : val4_arr out_rhs{hr}.[0 <- r.`1].[1 <- r.`2].[2 <- r.`3].[3 <- r.`4] = val4 r.`1 r.`2 r.`3 r.`4
    by rewrite /val4_arr !Array4.get_setE //=.
  have hb_fp : fp_mont_fp ((B_P256_val * W4) %% P_256) = P256.b
    by rewrite fp_mont_fp_to_mont P256_b_eq.
  have hfp_final :
    fp_mont_fp (val4 r.`1 r.`2 r.`3 r.`4) =
    fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
    P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b.
  - by rewrite hmod fp_mont_fp_add hfp_sub hb_fp.
  rewrite hres; split; first by exact hbd.
  split; first by exact hfp_final.
  pose x_std := (val4_arr sx_in * R_INV_P256) %% P_256.
  pose rhs_std := (x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256.
  have hrhs_bd : 0 <= rhs_std < P_256 by rewrite modz_ge0 ?ltz_mod; exact P_256_pos.
  have hrhs_fp : fp_mont_fp ((rhs_std * W4) %% P_256) = fp_mont_fp (val4 r.`1 r.`2 r.`3 r.`4).
  - rewrite fp_mont_fp_to_mont hfp_final.
    have hx_fp : fp_mont_fp (val4_arr sx_in) = P256.Fp.inzmod x_std
      by rewrite /fp_mont_fp /x_std; apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq modz_mod.
    have hmod_in : P256.Fp.inzmod rhs_std = P256.Fp.inzmod (x_std * x_std * x_std - 3 * x_std + B_P256_val)
      by rewrite /rhs_std; apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq modz_mod.
    by rewrite hx_fp hmod_in P256.Fp.inzmodD P256.Fp.inzmodB !P256.Fp.inzmodM P256.f3_eq P256_b_eq.
  have hval_eq : val4 r.`1 r.`2 r.`3 r.`4 = (rhs_std * W4) %% P_256.
  - rewrite eq_sym -fp_mont_fp_eq_iff; [rewrite modz_ge0 ?ltz_mod; exact P_256_pos | smt() | exact hrhs_fp].
  have hmod_rhs : (rhs_std * W4) %% P_256 =
                  ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256 * W4) %% P_256
    by rewrite /rhs_std.
  by split; [exact hval_eq | rewrite -mpm1 hval_eq /rhs_std].
qed.

lemma pub_p256_curve_rhs_pub_hoare (out_in sx_in : W64.t Array4.t) :
  val4_arr sx_in < P_256 =>
  hoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ].
proof. by move=> hx; conseq (pub_p256_curve_rhs_pub_spec out_in sx_in hx). qed.

end section P256PubField.
