require import AllCore IntDiv CoreMap List Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array5 Array8 Array12 WArray32 WArray40 WArray64 WArray96.
require import Common Primes EllipticCurve P256_curve.
require P256_fp_mont P256_fp_mont_proof P256_fn_mont P256_fn_mont_proof.
require P256_fp_inv_proof P256_fn_inv_proof P256_point_ct.

import Ring.IntID IntOrder Bigint SLH64 P256 P256.Fp P256.Fp.ZModpField.

section P256_M1.

(* ============================================================================ *)
(* Constant Bridges & Representation Helpers                                    *)
(* ============================================================================ *)

lemma P_256_eq : P256_fp_mont_proof.P_256 = P_256_val.
proof. by rewrite /P256_fp_mont_proof.P_256 /P_256_val /W3 /W2 /W. qed.

lemma N_256_eq : P256_fn_mont_proof.N_256 = N_256_val.
proof. by rewrite /P256_fn_mont_proof.N_256 /N_256_val /W3 /W2 /W. qed.

lemma R_INV_P256_eq : P256_fp_mont_proof.R_INV_P256 = R_INV_P256_val.
proof. by rewrite /P256_fp_mont_proof.R_INV_P256 /R_INV_P256_val. qed.

lemma P_256_cios_decomp :
  P_256_val = -1 + 4294967296 * W + 18446744069414584321 * W3.
proof. by rewrite /P_256_val /W3 /W2 /W. qed.

lemma p256_r_mont_val4 :
  val4 (W64.of_int 1) (W64.of_int 18446744069414584320)
       (W64.of_int 18446744073709551615) (W64.of_int 4294967294) =
  P256_R_MONT_val.
proof. by rewrite /val4 !W64.of_uintK /P256_R_MONT_val /W3 /W2 W64_mod /W. qed.

lemma p256_b_mont_val4 :
  val4 (W64.of_int 15608596021259845087) (W64.of_int 12461466548982526096)
       (W64.of_int 16546823903870267094) (W64.of_int 15866188208926050356) =
  P256_B_MONT_val.
proof. by rewrite /val4 !W64.of_uintK /P256_B_MONT_val /W3 /W2 W64_mod /W. qed.

lemma p256_n_r2_val4 :
  val4 (W64.of_int 9449762124159643298) (W64.of_int 5087230966250696614)
       (W64.of_int 2901921493521525849) (W64.of_int 7413256579398063648) =
  W8 %% N_256_val.
proof. by rewrite /val4 !W64.of_uintK /N_256_val /W8 /W3 /W2 W64_mod /W. qed.

op arr4_mont_ok (a : W64.t Array4.t) (v : P256.Fp.zmod) : bool =
  val4_arr a < P_256_val /\ mont_to_fp (val4_arr a) = v.

lemma arr4_of4 (x0 x1 x2 x3 : W64.t) :
  val4_arr (witness.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3]) = val4 x0 x1 x2 x3.
proof. by rewrite /val4_arr !Array4.get_setE //=. qed.

lemma arr4_set4_val (a : W64.t Array4.t) (x0 x1 x2 x3 : W64.t) :
  val4_arr (a.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3]) = val4 x0 x1 x2 x3.
proof. by rewrite /val4_arr !Array4.get_setE //=. qed.

lemma p256_inzmod_mod_eq (x y : int) :
  x %% P_256_val = y %% P_256_val => P256.Fp.inzmod x = P256.Fp.inzmod y.
proof. by move=> h; apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK h. qed.

lemma nz_mask_neg (w : W64.t) :
  (((-w) `|` w) `|>>` W8.of_int 63) =
  (if w = W64.zero then W64.zero else W64.onew).
proof. exact P256_fp_mont_proof.nz_mask_neg. qed.

local lemma store4_load_off (m : global_mem_t) (p : W64.t) (x0 x1 x2 x3 : W64.t) :
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p) = x0 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 8) = x1 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 16) = x2 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 24) = x3.
proof. by move: (store4_load4 m p x0 x1 x2 x3); rewrite /load4 /=. qed.

local lemma store4_raw_load_off (m : global_mem_t) (a0 : int) (x0 x1 x2 x3 : W64.t) :
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) a0 = x0 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 8) = x1 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 16) = x2 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 24) = x3.
proof.
  have h0 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) a0 = x0
    by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
  have h1 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 8) = x1
    by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
  have h2 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 16) = x2
    by rewrite store_load64_neq 1:/# store_load64_eq.
  have h3 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m a0 x0) (a0 + 8) x1) (a0 + 16) x2) (a0 + 24) x3) (a0 + 24) = x3
    by rewrite store_load64_eq.
  by rewrite h0 h1 h2 h3.
qed.

local lemma store4_raw64_load_off (m : global_mem_t) (x0 x1 x2 x3 : W64.t) :
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m 64 x0) 72 x1) 80 x2) 88 x3) 64 = x0 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m 64 x0) 72 x1) 80 x2) 88 x3) 72 = x1 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m 64 x0) 72 x1) 80 x2) 88 x3) 80 = x2 /\
  loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m 64 x0) 72 x1) 80 x2) 88 x3) 88 = x3.
proof. by have := store4_raw_load_off m 64 x0 x1 x2 x3; rewrite /=. qed.

local lemma add_64_off_uint :
  W64.to_uint (W64.of_int 64 + W64.zero) = 64 /\
  W64.to_uint (W64.of_int 64 + W64.of_int 8) = 72 /\
  W64.to_uint (W64.of_int 64 + W64.of_int 16) = 80 /\
  W64.to_uint (W64.of_int 64 + W64.of_int 24) = 88.
proof. by rewrite W64.WRingA.addr0 !W64.to_uintD !W64.of_uintK !W64_mod /W /=. qed.

lemma val4_and_zero (a0 a1 a2 a3 : W64.t) :
  val4 (a0 `&` W64.zero) (a1 `&` W64.zero) (a2 `&` W64.zero) (a3 `&` W64.zero) = 0.
proof. by rewrite !andw_zero_r /val4 !W64.to_uint0. qed.

lemma val4_and_onew (a0 a1 a2 a3 : W64.t) :
  val4 (a0 `&` W64.onew) (a1 `&` W64.onew) (a2 `&` W64.onew) (a3 `&` W64.onew) = val4 a0 a1 a2 a3.
proof. by rewrite !andw_onew_r. qed.

(* ============================================================================ *)
(* Layer A1: byequiv Transfers from P256_fp_mont and P256_fn_mont               *)
(* ============================================================================ *)

local lemma mulx_u64_equiv :
  equiv [ P256_point_ct.M.mulx_u64 ~ P256_fp_mont.M.mulx_u64 :
    ={a, b} ==> ={res} ].
proof. by proc; sim. qed.

lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ P256_point_ct.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have -> :
    Pr[P256_point_ct.M.mulx_u64(a{m}, b{m}) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0] =
    Pr[P256_fp_mont.M.mulx_u64(m0, x0) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0].
  - by byequiv mulx_u64_equiv => //; rewrite ha hb.
  by byphoare (P256_fp_mont_proof.mulx_u64_spec m0 x0).
qed.

lemma mulx_u64_hoare (m0 x0 : W64.t) :
  hoare [ P256_point_ct.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ].
proof. by conseq (mulx_u64_spec m0 x0). qed.

local lemma fp_sub_p_if_ge_equiv :
  equiv [ P256_point_ct.M.fp_sub_p_if_ge ~ P256_fp_mont.M.fp_sub_p_if_ge :
    ={u0, u1, u2, u3, c4} ==> ={res} ].
proof. by proc; sim. qed.

lemma fp_sub_p_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_point_ct.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256_val
  ] = 1%r.
proof.
  rewrite -P_256_eq; bypr => &m; split; first by done.
  move=> [-> [-> [-> [-> [-> [hc4 hlt]]]]]].
  have -> :
    Pr[P256_point_ct.M.fp_sub_p_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fp_mont_proof.P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P256_fp_mont_proof.P_256] =
    Pr[P256_fp_mont.M.fp_sub_p_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fp_mont_proof.P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P256_fp_mont_proof.P_256].
  - by byequiv fp_sub_p_if_ge_equiv.
  by byphoare (P256_fp_mont_proof.fp_sub_p_if_ge_spec u0_in u1_in u2_in u3_in c4_in).
qed.

lemma fp_sub_p_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_point_ct.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256_val
  ].
proof. by conseq (fp_sub_p_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

local lemma fp_red_step_equiv :
  equiv [ P256_point_ct.M.fp_red_step ~ P256_fp_mont.M.fp_red_step :
    ={r0, r1, r2, r3, p3} ==> ={res} ].
proof.
  proc; wp; call mulx_u64_equiv; by wp; skip => />.
qed.

lemma fp_red_step_spec (a0 a1 a2 a3 : W64.t) :
  phoare [ P256_point_ct.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int 18446744069414584321 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256_val
  ] = 1%r.
proof.
  rewrite -P_256_eq; bypr => &m; split; first by done.
  move=> [-> [-> [-> [-> ->]]]].
  have -> :
    Pr[P256_point_ct.M.fp_red_step(a0, a1, a2, a3, W64.of_int 18446744069414584321) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P256_fp_mont_proof.P_256] =
    Pr[P256_fp_mont.M.fp_red_step(a0, a1, a2, a3, W64.of_int 18446744069414584321) @ &m :
       W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P256_fp_mont_proof.P_256].
  - by byequiv fp_red_step_equiv.
  by byphoare (P256_fp_mont_proof.fp_red_step_spec a0 a1 a2 a3).
qed.

lemma fp_red_step_hoare (a0 a1 a2 a3 : W64.t) :
  hoare [ P256_point_ct.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int 18446744069414584321 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256_val
  ].
proof. by conseq (fp_red_step_spec a0 a1 a2 a3). qed.

local lemma fp_mont_reduce512_equiv :
  equiv [ P256_point_ct.M.fp_mont_reduce512 ~ P256_fp_mont.M.fp_mont_reduce512 :
    ={t0, t1, t2, t3, t4, t5, t6, t7} ==> ={res} ].
proof.
  proc; call fp_sub_p_if_ge_equiv; wp; do 4! (call fp_red_step_equiv); by wp; skip => />.
qed.

lemma fp_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_point_ct.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256_val) %% P_256_val
  ] = 1%r.
proof.
  rewrite -P_256_eq -R_INV_P256_eq; bypr => &m; split; first by done.
  move=> [-> [-> [-> [-> [-> [-> [-> [-> hlt]]]]]]]].
  have -> :
    Pr[P256_point_ct.M.fp_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fp_mont_proof.P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fp_mont_proof.R_INV_P256) %% P256_fp_mont_proof.P_256] =
    Pr[P256_fp_mont.M.fp_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fp_mont_proof.P_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fp_mont_proof.R_INV_P256) %% P256_fp_mont_proof.P_256].
  - by byequiv fp_mont_reduce512_equiv.
  by byphoare (P256_fp_mont_proof.fp_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7).
qed.

lemma fp_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_point_ct.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256_val) %% P_256_val
  ].
proof. by conseq (fp_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7). qed.

local lemma mul_4x4_ptr_equiv :
  equiv [ P256_point_ct.M.mul_4x4_ptr ~ P256_fp_mont.M.mul_4x4_stack :
    ={sa, sb} ==> ={res} ].
proof.
  proc; inline P256_point_ct.M.mulx_u64 P256_fp_mont.M.mulx_u64; by sim.
qed.

lemma mul_4x4_ptr_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.mul_4x4_ptr :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ] = 1%r.
proof.
  bypr => &m; split; first by done.
  move=> [-> ->].
  have -> :
    Pr[P256_point_ct.M.mul_4x4_ptr(sa_in, sb_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 = val4_arr sa_in * val4_arr sb_in] =
    Pr[P256_fp_mont.M.mul_4x4_stack(sa_in, sb_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 = val4_arr sa_in * val4_arr sb_in].
  - by byequiv mul_4x4_ptr_equiv.
  by byphoare (P256_fp_mont_proof.mul_4x4_stack_spec sa_in sb_in).
qed.

lemma mul_4x4_ptr_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.mul_4x4_ptr :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ].
proof. by conseq (mul_4x4_ptr_spec sa_in sb_in). qed.

local lemma sqr_4x4_stack_equiv :
  equiv [ P256_point_ct.M.sqr_4x4_stack ~ P256_fp_mont.M.sqr_4x4_stack :
    ={sa} ==> ={res} ].
proof.
  proc; inline P256_point_ct.M.mulx_u64 P256_fp_mont.M.mulx_u64; by sim.
qed.

lemma sqr_4x4_stack_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ] = 1%r.
proof.
  bypr => &m; split; first by done.
  move=> ->.
  have -> :
    Pr[P256_point_ct.M.sqr_4x4_stack(sa_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 = val4_arr sa_in * val4_arr sa_in] =
    Pr[P256_fp_mont.M.sqr_4x4_stack(sa_in) @ &m :
       val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 = val4_arr sa_in * val4_arr sa_in].
  - by byequiv sqr_4x4_stack_equiv.
  by byphoare (P256_fp_mont_proof.sqr_4x4_stack_spec sa_in).
qed.

lemma sqr_4x4_stack_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ].
proof. by conseq (sqr_4x4_stack_spec sa_in). qed.

local lemma fn_sub_n_if_ge_equiv :
  equiv [ P256_point_ct.M.fn_sub_n_if_ge ~ P256_fn_mont.M.fn_sub_n_if_ge :
    ={u0, u1, u2, u3, c4} ==> ={res} ].
proof. by proc; sim. qed.

lemma fn_sub_n_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_point_ct.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256_val
  ] = 1%r.
proof.
  rewrite -N_256_eq; bypr => &m; split; first by done.
  move=> [-> [-> [-> [-> [-> [hc4 hlt]]]]]].
  have -> :
    Pr[P256_point_ct.M.fn_sub_n_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fn_mont_proof.N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P256_fn_mont_proof.N_256] =
    Pr[P256_fn_mont.M.fn_sub_n_if_ge(u0_in, u1_in, u2_in, u3_in, c4_in) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fn_mont_proof.N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P256_fn_mont_proof.N_256].
  - by byequiv fn_sub_n_if_ge_equiv.
  by byphoare (P256_fn_mont_proof.fn_sub_n_if_ge_spec u0_in u1_in u2_in u3_in c4_in).
qed.

lemma fn_sub_n_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_point_ct.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256_val
  ].
proof. by conseq (fn_sub_n_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

local lemma mulx_u64_fn_equiv :
  equiv [ P256_point_ct.M.mulx_u64 ~ P256_fn_mont.M.mulx_u64 :
    ={a, b} ==> ={res} ].
proof. by proc; sim. qed.

local lemma fn_red_step_equiv :
  equiv [ P256_point_ct.M.fn_red_step ~ P256_fn_mont.M.fn_red_step :
    ={r0, r1, r2, r3} ==> ={res} ].
proof.
  proc; inline P256_point_ct.M.mulx_u64 P256_fn_mont.M.mulx_u64; by sim.
qed.

local lemma fn_mont_reduce512_equiv :
  equiv [ P256_point_ct.M.fn_mont_reduce512 ~ P256_fn_mont.M.fn_mont_reduce512 :
    ={t0, t1, t2, t3, t4, t5, t6, t7} ==> ={res} ].
proof.
  proc; call fn_sub_n_if_ge_equiv; wp; do 4! (call fn_red_step_equiv); by wp; skip => />.
qed.

lemma fn_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_point_ct.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fn_mont_proof.R_INV_N256) %% N_256_val
  ] = 1%r.
proof.
  rewrite -N_256_eq; bypr => &m; split; first by done.
  move=> [-> [-> [-> [-> [-> [-> [-> [-> hlt]]]]]]]].
  have -> :
    Pr[P256_point_ct.M.fn_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fn_mont_proof.N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fn_mont_proof.R_INV_N256) %% P256_fn_mont_proof.N_256] =
    Pr[P256_fn_mont.M.fn_mont_reduce512(a0, a1, a2, a3, a4, a5, a6, a7) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P256_fn_mont_proof.N_256 /\
       val4 res.`1 res.`2 res.`3 res.`4 =
         (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fn_mont_proof.R_INV_N256) %% P256_fn_mont_proof.N_256].
  - by byequiv fn_mont_reduce512_equiv.
  by byphoare (P256_fn_mont_proof.fn_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7).
qed.

lemma fn_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_point_ct.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * P256_fn_mont_proof.R_INV_N256) %% N_256_val
  ].
proof. by conseq (fn_mont_reduce512_spec a0 a1 a2 a3 a4 a5 a6 a7). qed.

(* ============================================================================ *)
(* Layer A2: P256_point_ct-Specific Field & Scalar Arithmetic                   *)
(* ============================================================================ *)

local lemma row_madd5_eq (acc0 acc1 acc2 acc3 acc4 m b0 b1 b2 b3 : W64.t) :
  val5 acc0 acc1 acc2 acc3 acc4 + W64.to_uint m * val4 b0 b1 b2 b3 < W5 =>
  let (hi0, lo0) = MULX_64 m b0 in
  let (cf1, s0)  = ADCX_64 acc0 lo0 false in
  let (of1, t1)  = ADOX_64 acc1 hi0 false in
  let (hi1, lo1) = MULX_64 m b1 in
  let (cf2, s1)  = ADCX_64 t1 lo1 cf1 in
  let (of2, t2)  = ADOX_64 acc2 hi1 of1 in
  let (hi2, lo2) = MULX_64 m b2 in
  let (cf3, s2)  = ADCX_64 t2 lo2 cf2 in
  let (of3, t3)  = ADOX_64 acc3 hi2 of2 in
  let (hi3, lo3) = MULX_64 m b3 in
  let (cf4, s3)  = ADCX_64 t3 lo3 cf3 in
  let (of4, t4)  = ADOX_64 acc4 hi3 of3 in
  let (cf5, s4)  = ADCX_64 t4 W64.zero cf4 in
  !of4 /\ !cf5 /\
  val5 s0 s1 s2 s3 s4 = val5 acc0 acc1 acc2 acc3 acc4 + W64.to_uint m * val4 b0 b1 b2 b3.
proof.
  move=> hmax.
  have hm0 := mulx_eq m b0; have hm1 := mulx_eq m b1.
  have hm2 := mulx_eq m b2; have hm3 := mulx_eq m b3.
  move: hm0 hm1 hm2 hm3.
  case (MULX_64 m b0) => hi0 lo0 /= em0.
  case (MULX_64 m b1) => hi1 lo1 /= em1.
  case (MULX_64 m b2) => hi2 lo2 /= em2.
  case (MULX_64 m b3) => hi3 lo3 /= em3.
  rewrite /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
  have ha1 := addc_eq acc0 lo0 false; move: ha1; case (W64.addc acc0 lo0 false) => cf1 s0 /= ec1.
  have ho1 := addc_eq acc1 hi0 false; move: ho1; case (W64.addc acc1 hi0 false) => of1 t1 /= eo1.
  have ha2 := addc_eq t1 lo1 cf1; move: ha2; case (W64.addc t1 lo1 cf1) => cf2 s1 /= ec2.
  have ho2 := addc_eq acc2 hi1 of1; move: ho2; case (W64.addc acc2 hi1 of1) => of2 t2 /= eo2.
  have ha3 := addc_eq t2 lo2 cf2; move: ha3; case (W64.addc t2 lo2 cf2) => cf3 s2 /= ec3.
  have ho3 := addc_eq acc3 hi2 of2; move: ho3; case (W64.addc acc3 hi2 of2) => of3 t3 /= eo3.
  have ha4 := addc_eq t3 lo3 cf3; move: ha4; case (W64.addc t3 lo3 cf3) => cf4 s3 /= ec4.
  have ho4 := addc_eq acc4 hi3 of3; move: ho4; case (W64.addc acc4 hi3 of3) => of4 t4 /= eo4.
  have ha5 := addc_eq t4 W64.zero cf4; move: ha5; case (W64.addc t4 W64.zero cf4) => cf5 s4 /= ec5.
  have hsum :
    val5 s0 s1 s2 s3 s4 + W5 * (b2i of4 + b2i cf5) =
    val5 acc0 acc1 acc2 acc3 acc4 + W64.to_uint m * val4 b0 b1 b2 b3.
  - rewrite /val5 /val4 /W5 /W4 /W3 /W2; smt(W64.to_uint0).
  have hpos : 0 <= val5 s0 s1 s2 s3 s4.
  - have ? := to_uint_bound s4; have ? := val4_bounds s0 s1 s2 s3.
    rewrite /val5 /W4 /W3 /W2 /W; smt().
  have [hof hcf] : !of4 /\ !cf5 by move: hsum hmax hpos; rewrite /b2i /W5 /W4 /W3 /W2 /W; smt().
  split => //; split => //; move: hsum; rewrite hof hcf /= /b2i /=; smt().
qed.

local lemma p256_cios_bound (T a b c : int) :
  T < 2 * P_256_val =>
  0 <= a < W =>
  0 <= b < P_256_val =>
  0 <= c < W =>
  T + a * b + c * P_256_val < W * (2 * P_256_val).
proof.
  move=> hT [ha0 ha1] [hb0 hb1] [hc0 hc1].
  have h1 : a * b <= (W - 1) * (P_256_val - 1)
    by apply ler_pmul; smt().
  have h2 : c * P_256_val <= (W - 1) * P_256_val
    by apply ler_wpmul2r; smt(P_256_gt1000).
  have h3 : (W - 1) * (P_256_val - 1) + (W - 1) * P_256_val = W * (2 * P_256_val) - 2 * P_256_val - W + 1 by ring.
  have : 0 < W by rewrite /W.
  smt(P_256_gt1000).
qed.

local lemma mul_W_lt_cancel (x y : int) :
  W * x < W * y => x < y.
proof.
  move=> hlt; case (x < y) => // hge.
  have : W * y <= W * x by apply ler_wpmul2l; [rewrite /W | smt()].
  smt().
qed.

lemma fp_cios_row_hoare (i0 i1 i2 i3 i4 : W64.t) (la_in : W64.t Array4.t) (m_in : W64.t) :
  hoare [ P256_point_ct.M.fp_cios_row :
    t0 = i0 /\ t1 = i1 /\ t2 = i2 /\ t3 = i3 /\ t4 = i4 /\ la = la_in /\ m = m_in /\
    val5 i0 i1 i2 i3 i4 < 2 * P_256_val /\ val4_arr la_in < P_256_val ==>
    val5 res.`1 res.`2 res.`3 res.`4 res.`5 < 2 * P_256_val /\
    W * val5 res.`1 res.`2 res.`3 res.`4 res.`5 =
      val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in +
      ((val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in) %% W) * P_256_val
  ].
proof.
  proc; inline P256_point_ct.M.mulx_u64; wp; skip => /> hT hA.
  rewrite !set0_64E /=.
  have hm_bd := to_uint_bound m_in.
  have hT_bd : 0 <= val5 i0 i1 i2 i3 i4 by have ? := val4_bounds i0 i1 i2 i3; have ? := to_uint_bound i4; rewrite /val5; smt().
  have hA_bd : 0 <= val4_arr la_in by have ? := val4_arr_bounds la_in; smt().
  have hsum_lt_w5 : val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in < W5.
  - have : (W + 1) * P_256_val < W5 by rewrite /P_256_val /W5 /W4 /W3 /W2 /W; smt().
    smt().
  have hrow := row_madd5_eq i0 i1 i2 i3 i4 m_in la_in.[0] la_in.[1] la_in.[2] la_in.[3] hsum_lt_w5.
  move: hrow; rewrite -/val4_arr;
  case (MULX_64 m_in la_in.[0]) => hi0 lo0 /=;
  case (ADCX_64 i0 lo0 false) => cf1 s0 /=;
  case (ADOX_64 i1 hi0 false) => of1 u1 /=;
  case (MULX_64 m_in la_in.[1]) => hi1 lo1 /=;
  case (ADCX_64 u1 lo1 cf1) => cf2 s1 /=;
  case (ADOX_64 i2 hi1 of1) => of2 u2 /=;
  case (MULX_64 m_in la_in.[2]) => hi2 lo2 /=;
  case (ADCX_64 u2 lo2 cf2) => cf3 s2 /=;
  case (ADOX_64 i3 hi2 of2) => of3 u3 /=;
  case (MULX_64 m_in la_in.[3]) => hi3 lo3 /=;
  case (ADCX_64 u3 lo3 cf3) => cf4 s3 /=;
  case (ADOX_64 i4 hi3 of3) => _of4 u4 /=;
  case (ADCX_64 u4 W64.zero cf4) => _cf5 s4 /= [_ [_ hma]].
  have hs0_mod : W64.to_uint s0 = (val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in) %% W.
  - have hval5 : W64.to_uint s0 + val4 s1 s2 s3 s4 * W = val5 s0 s1 s2 s3 s4 by rewrite /val5 /val4 /W4 /W3 /W2 /W; smt().
    have hs0_small : W64.to_uint s0 %% W = W64.to_uint s0 by rewrite modz_small //; smt(to_uint_bound).
    by rewrite -hs0_small -(modzMDl (val4 s1 s2 s3 s4) (W64.to_uint s0) W) addzC hval5 hma.
  have ? : W64.to_uint (W64.of_int 18446744069414584321) = 18446744069414584321 by rewrite W64.of_uintK W64_mod /W.
  have hmul3 := mulx_eq s0 (W64.of_int 18446744069414584321).
  move: hmul3; case (MULX_64 s0 (W64.of_int 18446744069414584321)) => p3_hi p3_lo /= ep3.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha1 := addc_eq s1 (s0 `<<` W8.of_int 32) false; move: ha1; case (W64.addc s1 (s0 `<<` W8.of_int 32) false) => rcf1 r1 /= er1.
  have ha2 := addc_eq s2 (s0 `>>` W8.of_int 32) rcf1; move: ha2; case (W64.addc s2 (s0 `>>` W8.of_int 32) rcf1) => rcf2 r2 /= er2.
  have ha3 := addc_eq s3 p3_lo rcf2; move: ha3; case (W64.addc s3 p3_lo rcf2) => rcf3 r3 /= er3.
  have ha4 := addc_eq s4 p3_hi rcf3; move: ha4; case (W64.addc s4 p3_hi rcf3) => rcf4 r4 /= er4.
  have ha5 := addc_eq W64.zero W64.zero rcf4; move: ha5; case (W64.addc W64.zero W64.zero rcf4) => rcf5 r0 /= er0.
  have hr0_eq : W64.to_uint r0 = b2i rcf4 by have ? := to_uint_bound r0; move: er0; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hdecomp := P256_fp_mont_proof.p256_shift32_decomp s0.
  have ? := to_uint_bound s0; have ? := to_uint_bound p3_hi; have ? := to_uint_bound p3_lo.
  have ? := val4_bounds s1 s2 s3 s4; have ? := val4_bounds r1 r2 r3 r4.
  have hbig :
    W * val5 r1 r2 r3 r4 r0 =
    val5 s0 s1 s2 s3 s4 + W64.to_uint s0 * P_256_val.
  - move: ep3 er1 er2 er3 er4 hdecomp hr0_eq.
    rewrite P_256_cios_decomp /val5 /val4 /W4 /W3 /W2 /W; smt().
  have hlt2p : val5 r1 r2 r3 r4 r0 < 2 * P_256_val.
  - apply (mul_W_lt_cancel (val5 r1 r2 r3 r4 r0) (2 * P_256_val)).
    rewrite hbig hma; apply p256_cios_bound => //; smt().
  by rewrite hbig hma hs0_mod.
qed.

lemma fp_cios_row_ll : islossless P256_point_ct.M.fp_cios_row.
proof. by proc; inline *; islossless. qed.

lemma fp_cios_row_spec (i0 i1 i2 i3 i4 : W64.t) (la_in : W64.t Array4.t) (m_in : W64.t) :
  phoare [ P256_point_ct.M.fp_cios_row :
    t0 = i0 /\ t1 = i1 /\ t2 = i2 /\ t3 = i3 /\ t4 = i4 /\ la = la_in /\ m = m_in /\
    val5 i0 i1 i2 i3 i4 < 2 * P_256_val /\ val4_arr la_in < P_256_val ==>
    val5 res.`1 res.`2 res.`3 res.`4 res.`5 < 2 * P_256_val /\
    W * val5 res.`1 res.`2 res.`3 res.`4 res.`5 =
      val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in +
      ((val5 i0 i1 i2 i3 i4 + W64.to_uint m_in * val4_arr la_in) %% W) * P_256_val
  ] = 1%r.
proof. by conseq fp_cios_row_ll (fp_cios_row_hoare i0 i1 i2 i3 i4 la_in m_in). qed.

lemma fp_mul_m_hoare (la_in lb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul_m :
    la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr la_in * val4_arr lb_in * R_INV_P256_val) %% P_256_val
  ].
proof.
  proc.
  seq 28 : (la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val /\
            val5 t1 t2 t3 t4 t0 < 2 * P_256_val /\
            exists k0, 0 <= k0 /\
            W * val5 t1 t2 t3 t4 t0 = W64.to_uint lb_in.[0] * val4_arr la_in + k0 * P_256_val).
  - inline P256_point_ct.M.mulx_u64; wp; skip => /> hA.
    rewrite !set0_64E /=.
    have hrow0 := row0_mul_eq lb_in.[0] la_in.[0] la_in.[1] la_in.[2] la_in.[3].
    move: hrow0;
    case (MULX_64 lb_in.[0] la_in.[0]) => hi0 s0 /=;
    case (MULX_64 lb_in.[0] la_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 s1 /=;
    case (MULX_64 lb_in.[0] la_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 s2 /=;
    case (MULX_64 lb_in.[0] la_in.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 s3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 s4 /= [_ hmul0].
    have ? : W64.to_uint (W64.of_int 18446744069414584321) = 18446744069414584321 by rewrite W64.of_uintK W64_mod /W.
    have hmul3 := mulx_eq s0 (W64.of_int 18446744069414584321).
    move: hmul3; case (MULX_64 s0 (W64.of_int 18446744069414584321)) => p3_hi p3_lo /= ep3.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha1 := addc_eq s1 (s0 `<<` W8.of_int 32) false; move: ha1; case (W64.addc s1 (s0 `<<` W8.of_int 32) false) => rcf1 r1 /= er1.
    have ha2 := addc_eq s2 (s0 `>>` W8.of_int 32) rcf1; move: ha2; case (W64.addc s2 (s0 `>>` W8.of_int 32) rcf1) => rcf2 r2 /= er2.
    have ha3 := addc_eq s3 p3_lo rcf2; move: ha3; case (W64.addc s3 p3_lo rcf2) => rcf3 r3 /= er3.
    have ha4 := addc_eq s4 p3_hi rcf3; move: ha4; case (W64.addc s4 p3_hi rcf3) => rcf4 r4 /= er4.
    have ha5 := addc_eq W64.zero W64.zero rcf4; move: ha5; case (W64.addc W64.zero W64.zero rcf4) => rcf5 r0 /= er0.
    have hr0_eq : W64.to_uint r0 = b2i rcf4 by have ? := to_uint_bound r0; move: er0; rewrite ?W64.to_uint0 /W /b2i; smt().
    have hdecomp := P256_fp_mont_proof.p256_shift32_decomp s0.
    have ? := to_uint_bound lb_in.[0]; have ? := val4_arr_bounds la_in.
    have ? := to_uint_bound s0; have ? := to_uint_bound p3_hi; have ? := to_uint_bound p3_lo.
    have ? := val4_bounds s1 s2 s3 s4; have ? := val4_bounds r1 r2 r3 r4.
    have hbig : W * val5 r1 r2 r3 r4 r0 = val5 s0 s1 s2 s3 s4 + W64.to_uint s0 * P_256_val.
    - move: ep3 er1 er2 er3 er4 hdecomp hr0_eq.
      rewrite P_256_cios_decomp /val5 /val4 /W4 /W3 /W2 /W; smt().
    have hbig' : W * val5 r1 r2 r3 r4 r0 = W64.to_uint lb_in.[0] * val4_arr la_in + W64.to_uint s0 * P_256_val
      by rewrite hbig hmul0 /val4_arr.
    split.
    + apply (mul_W_lt_cancel (val5 r1 r2 r3 r4 r0) (2 * P_256_val)).
      rewrite hbig' (_ : W64.to_uint lb_in.[0] * val4_arr la_in + W64.to_uint s0 * P_256_val = 0 + W64.to_uint lb_in.[0] * val4_arr la_in + W64.to_uint s0 * P_256_val) 1:/#.
      apply p256_cios_bound => //; smt(P_256_gt1000).
    by exists (W64.to_uint s0); smt().
  seq 2 : (la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val /\
           val5 t0 t1 t2 t3 t4 < 2 * P_256_val /\
           exists k1, 0 <= k1 /\
           W2 * val5 t0 t1 t2 t3 t4 = (W64.to_uint lb_in.[0] + W * W64.to_uint lb_in.[1]) * val4_arr la_in + k1 * P_256_val).
  - ecall (fp_cios_row_hoare t1 t2 t3 t4 t0 la lb.[1]); wp; skip => /> &hr hA hlt k0 hk0 hsum0 res1 hlt1 heq1.
    exists (k0 + W * ((val5 t1{hr} t2{hr} t3{hr} t4{hr} t0{hr} + W64.to_uint lb_in.[1] * val4_arr la_in) %% W)).
    split; first by rewrite /W; smt(modz_ge0).
    have -> : W2 * val5 res1.`1 res1.`2 res1.`3 res1.`4 res1.`5 = W * (W * val5 res1.`1 res1.`2 res1.`3 res1.`4 res1.`5) by rewrite /W2; ring.
    rewrite heq1 mulrDr mulrDr hsum0; ring.
  seq 2 : (la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val /\
           val5 t0 t1 t2 t3 t4 < 2 * P_256_val /\
           exists k2, 0 <= k2 /\
           W3 * val5 t0 t1 t2 t3 t4 = (W64.to_uint lb_in.[0] + W * W64.to_uint lb_in.[1] + W2 * W64.to_uint lb_in.[2]) * val4_arr la_in + k2 * P_256_val).
  - ecall (fp_cios_row_hoare t0 t1 t2 t3 t4 la lb.[2]); wp; skip => /> &hr hA hlt k1 hk1 hsum1 res2 hlt2 heq2.
    exists (k1 + W2 * ((val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + W64.to_uint lb_in.[2] * val4_arr la_in) %% W)).
    split; first by rewrite /W2 /W; smt(modz_ge0).
    have -> : W3 * val5 res2.`1 res2.`2 res2.`3 res2.`4 res2.`5 = W2 * (W * val5 res2.`1 res2.`2 res2.`3 res2.`4 res2.`5) by rewrite /W3 /W2; ring.
    rewrite heq2 mulrDr mulrDr hsum1; ring.
  seq 2 : (val4 t0 t1 t2 t3 + W4 * W64.to_uint t4 < 2 * P_256_val /\
           (t4 = W64.zero \/ t4 = W64.one) /\
           exists k3, 0 <= k3 /\
           W4 * (val4 t0 t1 t2 t3 + W4 * W64.to_uint t4) = val4_arr lb_in * val4_arr la_in + k3 * P_256_val).
  - ecall (fp_cios_row_hoare t0 t1 t2 t3 t4 la lb.[3]); wp; skip => /> &hr hA hlt k2 hk2 hsum2 res3 hlt3 heq3.
    split.
    + have ? := val4_bounds res3.`1 res3.`2 res3.`3 res3.`4; have ? := to_uint_bound res3.`5.
      have hP_lt_W4 : P_256_val < W4 by rewrite /P_256_val /W4 /W3 /W2 /W.
      have hlt2w : val5 res3.`1 res3.`2 res3.`3 res3.`4 res3.`5 < 2 * W4 by smt().
      have ht4_bd : W64.to_uint res3.`5 < 2 by move: hlt2w; rewrite /val5 /W4 /W3 /W2 /W; smt().
      by case (W64.to_uint res3.`5 = 0) => [h0 | h1];
        [left; rewrite W64.to_uint_eq W64.to_uint0 h0 | right; rewrite W64.to_uint_eq W64.to_uint1; smt()].
    + exists (k2 + W3 * ((val5 t0{hr} t1{hr} t2{hr} t3{hr} t4{hr} + W64.to_uint lb_in.[3] * val4_arr la_in) %% W)).
      split; first by rewrite /W3 /W2 /W; smt(modz_ge0).
      have -> : W4 * (val4 res3.`1 res3.`2 res3.`3 res3.`4 + W4 * W64.to_uint res3.`5) =
                W3 * (W * val5 res3.`1 res3.`2 res3.`3 res3.`4 res3.`5) by rewrite /val5 /W4 /W3 /W2; ring.
      rewrite heq3 mulrDr mulrDr hsum2 /val4_arr /val4; ring.
  ecall (fp_sub_p_if_ge_hoare t0 t1 t2 t3 t4); skip => /> &hr hlt2 hc4 k3 hk3 hsum res4 hb_lo hb_hi hmod.
  apply (mont_unique (val4 res4.`1 res4.`2 res4.`3 res4.`4) (val4_arr la_in * val4_arr lb_in) W4 R_INV_P256_val P_256_val).
  - smt(P_256_gt1000).
  - exact p256_r_inv_spec.
  - by smt().
  - rewrite hmod -modzDml modzMml modzDml.
    have -> : (val4 t0{hr} t1{hr} t2{hr} t3{hr} + W4 * W64.to_uint t4{hr}) * W4 - val4_arr la_in * val4_arr lb_in = k3 * P_256_val by rewrite mulrC hsum; ring.
    by rewrite modzMl.
qed.

lemma fp_mul_m_ll : islossless P256_point_ct.M.fp_mul_m.
proof. by proc; inline *; islossless. qed.

lemma fp_mul_m_spec (la_in lb_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_mul_m :
    la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr la_in * val4_arr lb_in * R_INV_P256_val) %% P_256_val
  ] = 1%r.
proof. by conseq fp_mul_m_ll (fp_mul_m_hoare la_in lb_in). qed.

lemma fp_mul_m_mont_hoare (la_in lb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul_m :
    la = la_in /\ lb = lb_in /\ val4_arr la_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      mont_to_fp (val4_arr la_in) * mont_to_fp (val4_arr lb_in)
  ].
proof.
  conseq (fp_mul_m_hoare la_in lb_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mul_mont].
qed.

(* 2. fp_sqr_m *)
lemma fp_sqr_m_hoare (la_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr la_in * val4_arr la_in * R_INV_P256_val) %% P_256_val
  ].
proof.
  proc.
  seq 1 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 = val4_arr la_in * val4_arr la_in /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * P_256_val).
  - ecall (sqr_4x4_stack_hoare la); skip => /> hlt res_sq ->.
    have ? := val4_arr_bounds la_in.
    case (val4_arr la_in = 0) => [-> | hnz]; first by rewrite /P_256_val /W4 /W3 /W2 /W.
    apply (ltr_trans (val4_arr la_in * P_256_val)).
    + by apply ltr_pmul2l; [smt() | exact hlt].
    + by apply ltr_pmul2r; smt(P_256_gt1000).
  ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hsq hlt res_r hb_lo hb_hi hmod.
  by rewrite hmod hsq.
qed.

lemma fp_sqr_m_ll : islossless P256_point_ct.M.fp_sqr_m.
proof. by proc; inline *; islossless. qed.

lemma fp_sqr_m_spec (la_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr la_in * val4_arr la_in * R_INV_P256_val) %% P_256_val
  ] = 1%r.
proof. by conseq fp_sqr_m_ll (fp_sqr_m_hoare la_in). qed.

lemma fp_sqr_m_mont_hoare (la_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_sqr_m :
    la = la_in /\ val4_arr la_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      mont_to_fp (val4_arr la_in) * mont_to_fp (val4_arr la_in)
  ].
proof.
  conseq (fp_sqr_m_hoare la_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mul_mont].
qed.

(* 3. fp_add_m *)
lemma fp_add_m_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in + val4_arr sb_in) %% P_256_val
  ].
proof.
  proc; ecall (fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => /> ha_lt hb_lt.
  rewrite !set0_64E /=.
  have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3] false.
  move: hc;
  case (ADCX_64 sa_in.[0] sb_in.[0] false) => c1 s0 /=;
  case (ADCX_64 sa_in.[1] sb_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 sa_in.[2] sb_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 sa_in.[3] sb_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5; case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4 by have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have ? := val4_arr_bounds sa_in; have ? := val4_arr_bounds sb_in.
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = val4_arr sa_in + val4_arr sb_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; first by split; [exact hc4_bit | smt()].
  by move=> _ _ r _ _ hmod; rewrite hmod hsum.
qed.

lemma fp_add_m_ll : islossless P256_point_ct.M.fp_add_m.
proof. by proc; inline *; islossless. qed.

lemma fp_add_m_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in + val4_arr sb_in) %% P_256_val
  ] = 1%r.
proof. by conseq fp_add_m_ll (fp_add_m_hoare sa_in sb_in). qed.

lemma fp_add_m_mont_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_add_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      mont_to_fp (val4_arr sa_in) + mont_to_fp (val4_arr sb_in)
  ].
proof.
  conseq (fp_add_m_hoare sa_in sb_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mod mont_to_fp_add].
qed.

(* 4. fp_mul2_m *)
lemma fp_mul2_m_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul2_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (2 * val4_arr sa_in) %% P_256_val
  ].
proof.
  proc; ecall (fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => /> ha_lt.
  rewrite !set0_64E /=.
  have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
  move: hc;
  case (ADCX_64 sa_in.[0] sa_in.[0] false) => c1 s0 /=;
  case (ADCX_64 sa_in.[1] sa_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 sa_in.[2] sa_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 sa_in.[3] sa_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5; case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4 by have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have ? := val4_arr_bounds sa_in.
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = 2 * val4_arr sa_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; first by split; [exact hc4_bit | smt()].
  by move=> _ _ r _ _ hmod; rewrite hmod hsum.
qed.

lemma fp_mul2_m_ll : islossless P256_point_ct.M.fp_mul2_m.
proof. by proc; inline *; islossless. qed.

lemma fp_mul2_m_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_mul2_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (2 * val4_arr sa_in) %% P_256_val
  ] = 1%r.
proof. by conseq fp_mul2_m_ll (fp_mul2_m_hoare sa_in). qed.

lemma fp_mul2_m_mont_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul2_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      P256.f2 * mont_to_fp (val4_arr sa_in)
  ].
proof.
  conseq (fp_mul2_m_hoare sa_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mod mont_to_fp_mul2].
qed.

(* 5. fp_mul3_m *)
lemma fp_mul3_m_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256_val
  ].
proof.
  proc.
  seq 12 : (sa = sa_in /\ val4_arr sa_in < P_256_val /\
            0 <= val4 a0 a1 a2 a3 < P_256_val /\
            val4 a0 a1 a2 a3 = (2 * val4_arr sa_in) %% P_256_val).
  - ecall (fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => /> ha_lt.
    rewrite !set0_64E /=.
    have hc := add4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
    move: hc;
    case (ADCX_64 sa_in.[0] sa_in.[0] false) => c1 s0 /=;
    case (ADCX_64 sa_in.[1] sa_in.[1] c1) => c2 s1 /=;
    case (ADCX_64 sa_in.[2] sa_in.[2] c2) => c3 s2 /=;
    case (ADCX_64 sa_in.[3] sa_in.[3] c3) => cf4 s3 /= heq4.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5; case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
    have hc4_eq : W64.to_uint c4_out = b2i cf4 by have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
    have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
    + by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
    have ? := val4_arr_bounds sa_in.
    have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = 2 * val4_arr sa_in
      by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
    split; first by split; [exact hc4_bit | smt()].
    by move=> _ _ r _ _ hmod; rewrite hmod hsum.
  ecall (fp_sub_p_if_ge_hoare a0 a1 a2 a3 c4); wp; skip => /> &hr ha_lt h2_lo h2_hi h2_eq.
  rewrite !set0_64E /=.
  have hc := add4_chain a0{hr} a1{hr} a2{hr} a3{hr} sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] false.
  move: hc;
  case (ADCX_64 a0{hr} sa_in.[0] false) => c1 s0 /=;
  case (ADCX_64 a1{hr} sa_in.[1] c1) => c2 s1 /=;
  case (ADCX_64 a2{hr} sa_in.[2] c2) => c3 s2 /=;
  case (ADCX_64 a3{hr} sa_in.[3] c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5; case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4 by have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = val4 a0{hr} a1{hr} a2{hr} a3{hr} + val4_arr sa_in
    by move: heq4 hc4_eq; rewrite /val4_arr ?b2i0 /W4; smt().
  split; first by split; [exact hc4_bit | smt()].
  move=> _ _ r _ _ hmod; rewrite hmod hsum h2_eq modzDml.
  by have -> : 2 * val4_arr sa_in + val4_arr sa_in = 3 * val4_arr sa_in by ring.
qed.

lemma fp_mul3_m_ll : islossless P256_point_ct.M.fp_mul3_m.
proof. by proc; inline *; islossless. qed.

lemma fp_mul3_m_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (3 * val4_arr sa_in) %% P_256_val
  ] = 1%r.
proof. by conseq fp_mul3_m_ll (fp_mul3_m_hoare sa_in). qed.

lemma fp_mul3_m_mont_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_mul3_m :
    sa = sa_in /\ val4_arr sa_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      P256.f3 * mont_to_fp (val4_arr sa_in)
  ].
proof.
  conseq (fp_mul3_m_hoare sa_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mod mont_to_fp_mul3].
qed.

(* 6. fp_sub_m *)
lemma fp_sub_m_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in - val4_arr sb_in) %% P_256_val
  ].
proof.
  proc; wp; skip => /> ha_lt hb_lt.
  rewrite !set0_64E /=.
  have hsub := sub4_chain sa_in.[0] sa_in.[1] sa_in.[2] sa_in.[3] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3] false.
  move: hsub;
  case (sbb_64 sa_in.[0] sb_in.[0] false) => c1 d0 /=;
  case (sbb_64 sa_in.[1] sb_in.[1] c1) => c2 d1 /=;
  case (sbb_64 sa_in.[2] sb_in.[2] c2) => c3 d2 /=;
  case (sbb_64 sa_in.[3] sb_in.[3] c3) => cf d3 /= heq_sub.
  have hm : (W64.subc W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
  - rewrite W64.subcE /=; case cf => /=;
      by rewrite W64.to_uint_eq ?W64.to_uint0 ?W64.to_uint_onew ?b2i1 ?b2i0 ?W64.of_uintK W64_mod /W //=.
  rewrite !hm /=.
  have hmk0 : (W64.of_int 18446744073709551615 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int 18446744073709551615 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk1 : (W64.of_int 4294967295 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int 4294967295 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk2 : (W64.zero `&` (if cf then W64.onew else W64.zero)) = W64.zero by rewrite W64.and0w.
  have hmk3 : (W64.of_int 18446744069414584321 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int 18446744069414584321 else W64.zero)
    by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  rewrite hmk0 hmk1 ?hmk2 hmk3 /=.
  have ha := add4_chain d0 d1 d2 d3
               (if cf then W64.of_int 18446744073709551615 else W64.zero)
               (if cf then W64.of_int 4294967295 else W64.zero)
               W64.zero
               (if cf then W64.of_int 18446744069414584321 else W64.zero) false.
  move: ha;
  case (ADCX_64 d0 (if cf then W64.of_int 18446744073709551615 else W64.zero) false) => ac1 r0 /=;
  case (ADCX_64 d1 (if cf then W64.of_int 4294967295 else W64.zero) ac1) => ac2 r1 /=;
  case (ADCX_64 d2 W64.zero ac2) => ac3 r2 /=;
  case (ADCX_64 d3 (if cf then W64.of_int 18446744069414584321 else W64.zero) ac3) => ac4 r3 /= heq_add.
  have hP : val4 (W64.of_int 18446744073709551615) (W64.of_int 4294967295) W64.zero (W64.of_int 18446744069414584321) = P_256_val
    by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256_val W64_mod /W.
  have hm_val :
    val4 (if cf then W64.of_int 18446744073709551615 else W64.zero)
         (if cf then W64.of_int 4294967295 else W64.zero) W64.zero
         (if cf then W64.of_int 18446744069414584321 else W64.zero) = b2i cf * P_256_val
    by case cf; [rewrite b2i1 hP | rewrite b2i0 /val4 ?W64.to_uint0].
  have ? := val4_arr_bounds sa_in; have ? := val4_arr_bounds sb_in.
  have ? := val4_bounds d0 d1 d2 d3; have ? := val4_bounds r0 r1 r2 r3.
  have hval : val4 r0 r1 r2 r3 + W4 * b2i ac4 =
              val4_arr sa_in - val4_arr sb_in + b2i cf * (P_256_val + W4)
    by move: heq_sub heq_add hm_val; rewrite ?b2i0 /= /val4_arr /W4 /b2i; smt().
  have hc_match : ac4 = cf
    by case cf => hcf; move: hval; rewrite hcf ?b2i0 ?b2i1 /b2i; [rewrite /P_256_val /W4 /W3 /W2 /W; smt() | smt()].
  have hfinal : val4 r0 r1 r2 r3 = val4_arr sa_in - val4_arr sb_in + b2i cf * P_256_val
    by move: hval; rewrite hc_match /b2i /W4; smt().
  split; first by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
  apply (mod_cong_shift (val4 r0 r1 r2 r3) (val4_arr sa_in - val4_arr sb_in) (b2i cf) P_256_val).
  - by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
  - by exact hfinal.
qed.

lemma fp_sub_m_ll : islossless P256_point_ct.M.fp_sub_m.
proof. by proc; islossless. qed.

lemma fp_sub_m_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in - val4_arr sb_in) %% P_256_val
  ] = 1%r.
proof. by conseq fp_sub_m_ll (fp_sub_m_hoare sa_in sb_in). qed.

lemma fp_sub_m_mont_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fp_sub_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256_val /\ val4_arr sb_in < P_256_val ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) =
      mont_to_fp (val4_arr sa_in) - mont_to_fp (val4_arr sb_in)
  ].
proof.
  conseq (fp_sub_m_hoare sa_in sb_in) => &hr hpre res1 [[hr_lo hr_hi] hr_mod].
  by split; [exact hr_hi | rewrite hr_mod mont_to_fp_mod mont_to_fp_sub].
qed.

(* 7. fp_neg_regs *)
lemma fp_neg_regs_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_ct.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256_val
  ].
proof.
  proc; wp; skip => /> ha_lt.
  rewrite nz_mask_neg /= or4_zero.
  have hsub := sub4_chain (W64.of_int 18446744073709551615) (W64.of_int 4294967295) W64.zero (W64.of_int 18446744069414584321)
                          x0 x1 x2 x3 false.
  move: hsub;
  case (sbb_64 (W64.of_int 18446744073709551615) x0 false) => c1 d0 /=;
  case (sbb_64 (W64.of_int 4294967295) x1 c1) => c2 d1 /=;
  case (sbb_64 W64.zero x2 c2) => c3 d2 /=;
  case (sbb_64 (W64.of_int 18446744069414584321) x3 c3) => cf d3 /= heq.
  have hP : val4 (W64.of_int 18446744073709551615) (W64.of_int 4294967295) W64.zero (W64.of_int 18446744069414584321) = P_256_val
    by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256_val W64_mod /W.
  have ? := val4_bounds x0 x1 x2 x3; have ? := val4_bounds d0 d1 d2 d3.
  have hbf : !cf by move: heq; rewrite hP b2i0 /= /P_256_val /W4 /W3 /W2 /W /b2i; smt().
  have hd_val : val4 d0 d1 d2 d3 = P_256_val - val4 x0 x1 x2 x3
    by move: heq; rewrite hP hbf b2i0 /=; smt().
  case (x0 = W64.zero /\ x1 = W64.zero /\ x2 = W64.zero /\ x3 = W64.zero) => [[-> [-> [-> ->]]] | hanz].
  - rewrite /= ?andw_zero_r /val4 ?W64.to_uint0 /=; smt(P_256_gt1000 mod0z).
  - rewrite /= ?andw_onew_r.
    have hnz : 0 < val4 x0 x1 x2 x3 by move: hanz; rewrite -val4_eq0; smt().
    split; first by smt().
    apply (mod_cong_shift (val4 d0 d1 d2 d3) (- val4 x0 x1 x2 x3) 1 P_256_val).
    + by smt().
    + by rewrite hd_val; smt().
qed.

lemma fp_neg_regs_ll : islossless P256_point_ct.M.fp_neg_regs.
proof. by proc; islossless. qed.

lemma fp_neg_regs_spec (x0 x1 x2 x3 : W64.t) :
  phoare [ P256_point_ct.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256_val
  ] = 1%r.
proof. by conseq fp_neg_regs_ll (fp_neg_regs_hoare x0 x1 x2 x3). qed.

(* 8. fn_mul_m *)
lemma fn_mul_m_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_ct.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < N_256_val /\ val4_arr sb_in < N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in * val4_arr sb_in) %% N_256_val
  ].
proof.
  proc.
  seq 3 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 = val4_arr sa_in * val4_arr sb_in /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * N_256_val).
  - ecall (mul_4x4_ptr_hoare sa sb); wp; skip => /> ha_lt hb_lt res_m ->.
    have ? := val4_arr_bounds sa_in; have ? := val4_arr_bounds sb_in.
    case (val4_arr sa_in = 0) => [-> | hnz]; first by rewrite /N_256_val /W4 /W3 /W2 /W.
    apply (ltr_trans (val4_arr sa_in * N_256_val)).
    + by apply ltr_pmul2l; [smt() | exact hb_lt].
    + by apply ltr_pmul2r; smt(N_256_gt1000).
  seq 1 : (0 <= val4 t0 t1 t2 t3 < N_256_val /\
           val4 t0 t1 t2 t3 = (val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256) %% N_256_val).
  - ecall (fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
    by rewrite hmod hprod.
  seq 12 : (val4_arr smid = (val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256) %% N_256_val /\
            val4_arr smid < N_256_val /\
            val4_arr sr2 = W8 %% N_256_val).
  - wp; skip => /> &hr hb_lo hb_hi ->.
  seq 1 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 =
             ((val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256) %% N_256_val) * (W8 %% N_256_val) /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * N_256_val).
  - ecall (mul_4x4_ptr_hoare smid sr2); skip => /> &hr hm_eq hm_lt hr2 res_m ->.
    split; first by rewrite hm_eq hr2.
    have ? := val4_arr_bounds smid{hr}; have ? := val4_arr_bounds sr2{hr}.
    have hr2_lt : val4_arr sr2{hr} < N_256_val by rewrite hr2 ltz_mod; smt(N_256_gt1000).
    case (val4_arr smid{hr} = 0) => [-> | hnz]; first by rewrite /N_256_val /W4 /W3 /W2 /W.
    apply (ltr_trans (val4_arr smid{hr} * N_256_val)).
    + by apply ltr_pmul2l; [smt() | exact hr2_lt].
    + by apply ltr_pmul2r; smt(N_256_gt1000).
  ecall (fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
  rewrite hmod hprod.
  have h1 :
    (val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256) %% N_256_val * (W8 %% N_256_val) %% N_256_val =
    (val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256 * W8) %% N_256_val
    by rewrite modzMml modzMmr.
  rewrite -modzMml h1 modzMml.
  have -> :
    val4_arr sa_in * val4_arr sb_in * P256_fn_mont_proof.R_INV_N256 * W8 * P256_fn_mont_proof.R_INV_N256 =
    val4_arr sa_in * val4_arr sb_in * (W4 * P256_fn_mont_proof.R_INV_N256) * (W4 * P256_fn_mont_proof.R_INV_N256)
    by rewrite /W8 /W7 /W6 /W5 /W4 /W3 /W2; ring.
  have hn_inv : (W4 * P256_fn_mont_proof.R_INV_N256) %% N_256_val = 1
    by rewrite -N_256_eq; exact P256_fn_mont_proof.p256_n_mont_inv.
  by rewrite -modzMmr hn_inv /= -modzMml -modzMmr hn_inv /= modz_mod.
qed.

lemma fn_mul_m_ll : islossless P256_point_ct.M.fn_mul_m.
proof. by proc; inline *; islossless. qed.

lemma fn_mul_m_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_point_ct.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < N_256_val /\ val4_arr sb_in < N_256_val ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4_arr sa_in * val4_arr sb_in) %% N_256_val
  ] = 1%r.
proof. by conseq fn_mul_m_ll (fn_mul_m_hoare sa_in sb_in). qed.

(* ============================================================================ *)
(* Layer B: SafeGCD Constant-Time Inversions Mod P_256 and N_256                *)
(* ============================================================================ *)

local module MemBridge = {
  proc fp_inv_from_arr (aa : W64.t Array4.t) : W64.t Array4.t = {
    var out : W64.t Array4.t;
    out <- witness;
    Glob.mem <- store4 Glob.mem (W64.of_int 0) aa.[0] aa.[1] aa.[2] aa.[3];
    P256_fp_mont.M.sfj_p256_fp_inv_ct (W64.of_int 64, W64.of_int 0);
    out.[0] <- loadW64 Glob.mem 64;
    out.[1] <- loadW64 Glob.mem 72;
    out.[2] <- loadW64 Glob.mem 80;
    out.[3] <- loadW64 Glob.mem 88;
    return out;
  }
  proc fn_inv_from_arr (aa : W64.t Array4.t) : W64.t Array4.t = {
    var out : W64.t Array4.t;
    out <- witness;
    Glob.mem <- store4 Glob.mem (W64.of_int 0) aa.[0] aa.[1] aa.[2] aa.[3];
    P256_fn_mont.M.sfj_p256_fn_inv_ct (W64.of_int 64, W64.of_int 0);
    out.[0] <- loadW64 Glob.mem 64;
    out.[1] <- loadW64 Glob.mem 72;
    out.[2] <- loadW64 Glob.mem 80;
    out.[3] <- loadW64 Glob.mem 88;
    return out;
  }
}.

local lemma hvp0 : valid_ptr32 (W64.of_int 0) by rewrite /valid_ptr32 W64.of_uintK W64_mod /W.
local lemma hvp64 : valid_ptr32 (W64.of_int 64) by rewrite /valid_ptr32 W64.of_uintK W64_mod /W.

local lemma fp_inv_from_arr_spec (m0 : global_mem_t) (aa0 : W64.t Array4.t) :
  val4_arr aa0 < P_256_val =>
  phoare [ MemBridge.fp_inv_from_arr :
    Glob.mem = m0 /\ aa = aa0 ==>
    0 <= val4_arr res < P_256_val /\
    (let a_c = val4_arr aa0 in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% P_256_val = 1))
  ] = 1%r.
proof.
  rewrite -P_256_eq => halt; proc.
  wp; call (P256_fp_inv_proof.sfj_p256_fp_inv_ct_spec
              (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
              (W64.of_int 64) (W64.of_int 0) hvp64 hvp0 _).
  - by rewrite store4_val.
  wp; skip => /> m1 hm0 hm1 hz hnz hfr.
  have -> :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m1 64].[1 <- loadW64 m1 72].[2 <- loadW64 m1 80].[3 <- loadW64 m1 88]) =
    load4_val m1 (W64.of_int 64) by rewrite /val4_arr /load4_val /load4 W64.of_uintK W64_mod /W /=.
  move: hm0 hm1 hz hnz; rewrite store4_val /val4_arr; smt().
qed.

local lemma fn_inv_from_arr_spec (m0 : global_mem_t) (aa0 : W64.t Array4.t) :
  val4_arr aa0 < N_256_val =>
  phoare [ MemBridge.fn_inv_from_arr :
    Glob.mem = m0 /\ aa = aa0 ==>
    0 <= val4_arr res < N_256_val /\
    (let a_c = val4_arr aa0 in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% N_256_val = 1))
  ] = 1%r.
proof.
  rewrite -N_256_eq => halt; proc.
  wp; call (P256_fn_inv_proof.sfj_p256_fn_inv_ct_spec
              (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
              (W64.of_int 64) (W64.of_int 0) hvp64 hvp0 _).
  - by rewrite store4_val.
  wp; skip => /> m1 hm0 hm1 hz hnz hfr.
  have -> :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m1 64].[1 <- loadW64 m1 72].[2 <- loadW64 m1 80].[3 <- loadW64 m1 88]) =
    load4_val m1 (W64.of_int 64) by rewrite /val4_arr /load4_val /load4 W64.of_uintK W64_mod /W /=.
  move: hm0 hm1 hz hnz; rewrite store4_val /val4_arr; smt().
qed.

local lemma mac_s128_fp_equiv :
  equiv [ P256_point_ct.M.mac_s128 ~ P256_fp_mont.M.mac_s128 :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof. by proc; sim. qed.

local lemma mac_s128_fn_equiv :
  equiv [ P256_point_ct.M.mac_s128 ~ P256_fn_mont.M.mac_s128 :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof. by proc; sim. qed.

local lemma asr62_s128_fp_equiv :
  equiv [ P256_point_ct.M.asr62_s128 ~ P256_fp_mont.M.asr62_s128 :
    ={acc_hi, acc_lo} ==> ={res} ].
proof. by proc; sim. qed.

local lemma asr62_s128_fn_equiv :
  equiv [ P256_point_ct.M.asr62_s128 ~ P256_fn_mont.M.asr62_s128 :
    ={acc_hi, acc_lo} ==> ={res} ].
proof. by proc; sim. qed.

local lemma mac_s128_zero (h0 l0 a0 : W64.t) :
  phoare [ P256_point_ct.M.mac_s128 :
    acc_hi = h0 /\ acc_lo = l0 /\ a = a0 /\ b = W64.zero ==>
    res = (h0, l0)
  ] = 1%r.
proof.
  proc; wp; skip => />.
  have hsz : W64.to_sint W64.zero = 0
    by rewrite W64.to_sintE W64.to_uint0 /W64.smod /=; have ? := p256_exp2_pos 63 _; [done | smt()].
  have h6 : (IMUL_64 a0 W64.zero).`6 = W64.zero.
  - have -> : (IMUL_64 a0 W64.zero).`6 = W64.wmulhs a0 W64.zero by done.
    by rewrite /W64.wmulhs hsz mulr0 div0z.
  have h7 : (IMUL_64 a0 W64.zero).`7 = W64.zero.
  - have -> : (IMUL_64 a0 W64.zero).`7 = a0 * W64.zero by done.
    by rewrite W64.WRingA.mulr0.
  move: h6 h7; case (IMUL_64 a0 W64.zero) => _0 _1 _2 _3 _4 ph pl /= -> ->.
  have ha1 := addc_eq l0 W64.zero false; move: ha1; case (W64.addc l0 W64.zero false) => cf1 s0 /= eq1.
  have ha2 := addc_eq h0 W64.zero cf1; move: ha2; case (W64.addc h0 W64.zero cf1) => cf2 s1 /= eq2.
  have ? := to_uint_bound l0; have ? := to_uint_bound s0; have ? := to_uint_bound h0; have ? := to_uint_bound s1.
  have hcf1 : !cf1 by move: eq1; rewrite ?W64.to_uint0 /b2i /W; smt().
  have hs0 : s0 = l0 by rewrite W64.to_uint_eq; move: eq1; rewrite hcf1 ?W64.to_uint0 b2i0; smt().
  have hs1 : s1 = h0 by rewrite W64.to_uint_eq; move: eq2; rewrite hcf1 ?W64.to_uint0 b2i0 /b2i /W; smt().
  by rewrite hs0 hs1.
qed.

local lemma sg62_divsteps_half_fp_equiv :
  equiv [ P256_point_ct.M.sg62_divsteps_half ~ P256_fp_mont.M.fp_safegcd62_divsteps_half :
    ={zeta_0, f0, g0} ==>
    res{1}.`1 = res{2}.`1 /\ res{1}.`2 = res{2}.`2 /\
    res{1}.`3 = res{2}.`3 /\ res{1}.`4 = res{2}.`4 /\ res{1}.`5 = res{2}.`5
  ].
proof.
  proc; wp.
  while (={loop_c, cnt, zeta_0, f, g, u, v, q, r}); first by wp; skip => />.
  by wp; skip => />.
qed.

local lemma sg62_divsteps_half_fn_equiv :
  equiv [ P256_point_ct.M.sg62_divsteps_half ~ P256_fn_mont.M.fn_safegcd62_divsteps_half :
    ={zeta_0, f0, g0} ==>
    res{1}.`1 = res{2}.`1 /\ res{1}.`2 = res{2}.`2 /\
    res{1}.`3 = res{2}.`3 /\ res{1}.`4 = res{2}.`4 /\ res{1}.`5 = res{2}.`5
  ].
proof.
  proc; wp.
  while (={loop_c, cnt, zeta_0, f, g, u, v, q, r}); first by wp; skip => />.
  by wp; skip => />.
qed.

local lemma sg62_lin2_fp_equiv :
  equiv [ P256_point_ct.M.sg62_lin2 ~ P256_fp_mont.M.fp_sg62_lin2 :
    ={sx, sy, c0, c1} ==> ={res} ].
proof.
  proc; inline P256_point_ct.M.mac_s128 P256_fp_mont.M.mac_s128 P256_point_ct.M.asr62_s128 P256_fp_mont.M.asr62_s128; by sim.
qed.

local lemma sg62_lin2_fn_equiv :
  equiv [ P256_point_ct.M.sg62_lin2 ~ P256_fn_mont.M.fn_sg62_lin2 :
    ={sx, sy, c0, c1} ==> ={res} ].
proof.
  proc; inline P256_point_ct.M.mac_s128 P256_fn_mont.M.mac_s128 P256_point_ct.M.asr62_s128 P256_fn_mont.M.asr62_s128; by sim.
qed.

local lemma sg62_calc_m_fp_equiv :
  equiv [ P256_point_ct.M.sg62_calc_m ~ P256_fp_mont.M.fp_sg62_calc_m :
    ={c0, c1, d0, e0, sd_m, se_m} /\ inv62{1} = W64.of_int 4611686018427387903 ==> ={res} ].
proof. by proc; wp; skip => />. qed.

local lemma sg62_calc_m_fn_equiv :
  equiv [ P256_point_ct.M.sg62_calc_m ~ P256_fn_mont.M.fn_sg62_calc_m :
    ={c0, c1, d0, e0, sd_m, se_m} /\ inv62{1} = W64.of_int 3687945983376704433 ==> ={res} ].
proof. by proc; wp; skip => />. qed.

local lemma sg62_lin3_mod_fp_equiv :
  equiv [ P256_point_ct.M.sg62_lin3_mod ~ P256_fp_mont.M.fp_sg62_lin3_p :
    ={sx, sy, c0, c1, cm} /\
    smod{1}.[0] = W64.of_int 4611686018427387903 /\
    smod{1}.[1] = W64.of_int 17179869183 /\
    smod{1}.[2] = W64.zero /\
    smod{1}.[3] = W64.of_int 4611685743549481024 /\
    smod{1}.[4] = W64.of_int 255 ==>
    ={res} ].
proof.
  proc.
  seq 25 25 : (={hi, lo, sx, sy, c0, c1, cm, m62, res_0} /\
               smod{1}.[2] = W64.zero /\
               smod{1}.[3] = W64.of_int 4611685743549481024 /\
               smod{1}.[4] = W64.of_int 255).
  - wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv.
    wp; call asr62_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv.
    wp; call asr62_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv.
    by wp; skip => &1 &2 [[-> [-> [-> [-> ->]]]] [-> [-> [-> [-> ->]]]]].
  seq 2 0 : (={hi, lo, sx, sy, c0, c1, cm, m62, res_0} /\
             smod{1}.[3] = W64.of_int 4611685743549481024 /\
             smod{1}.[4] = W64.of_int 255).
  - exists* hi{1}, lo{1}, cm{1}; elim* => h2 l2 cm2.
    by call {1} (mac_s128_zero h2 l2 cm2); wp; skip => &1 &2 [[-> [-> ->]] [[-> [-> [-> [-> [-> [-> [-> [-> ->]]]]]]]] [-> [-> ->]]]].
  wp; call asr62_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv.
  wp; call asr62_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv; wp; call mac_s128_fp_equiv.
  by wp; call asr62_s128_fp_equiv; wp; skip => &1 &2 [[-> [-> [-> [-> [-> [-> [-> [-> ->]]]]]]]] [-> ->]].
qed.

local lemma sg62_lin3_mod_fn_equiv :
  equiv [ P256_point_ct.M.sg62_lin3_mod ~ P256_fn_mont.M.fn_sg62_lin3_n :
    ={sx, sy, c0, c1, cm} /\
    smod{1}.[0] = W64.of_int 3727233105432618321 /\
    smod{1}.[1] = W64.of_int 3718823987352861203 /\
    smod{1}.[2] = W64.of_int 4611686018427387899 /\
    smod{1}.[3] = W64.of_int 4611685743549481023 /\
    smod{1}.[4] = W64.of_int 255 ==>
    ={res} ].
proof.
  proc; inline P256_point_ct.M.mac_s128 P256_fn_mont.M.mac_s128 P256_point_ct.M.asr62_s128 P256_fn_mont.M.asr62_s128.
  by wp; skip => &1 &2 [[-> [-> [-> [-> ->]]]] [-> [-> [-> [-> ->]]]]].
qed.

local lemma safegcd62_modinv_ct_fp_equiv :
  equiv [ P256_point_ct.M.safegcd62_modinv_ct ~ MemBridge.fp_inv_from_arr :
    sx{1} = aa{2} /\
    pmod{1}.[0] = W64.of_int 4611686018427387903 /\
    pmod{1}.[1] = W64.of_int 17179869183 /\
    pmod{1}.[2] = W64.zero /\
    pmod{1}.[3] = W64.of_int 4611685743549481024 /\
    pmod{1}.[4] = W64.of_int 255 /\
    m_inv62{1} = W64.of_int 4611686018427387903 ==>
    res{1}.`1 = res{2}.[0] /\ res{1}.`2 = res{2}.[1] /\
    res{1}.`3 = res{2}.[2] /\ res{1}.`4 = res{2}.[3]
  ].
proof.
  proc; inline P256_fp_mont.M.sfj_p256_fp_inv_ct.
  seq 96 96 : (={snd, snf} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 4611686018427387903 /\
               smod{1}.[1] = W64.of_int 17179869183 /\
               smod{1}.[2] = W64.zero /\
               smod{1}.[3] = W64.of_int 4611685743549481024 /\
               smod{1}.[4] = W64.of_int 255).
  - call sg62_lin2_fp_equiv; wp; call sg62_lin3_mod_fp_equiv; wp; call sg62_calc_m_fp_equiv; wp; call sg62_divsteps_half_fp_equiv; wp.
    while (={loop_b, batch, s_batch, s_zeta, sf, sg, sd, se} /\
           s_outp{2} = W64.of_int 64 /\
           s_inv62{1} = W64.of_int 4611686018427387903 /\
           smod{1}.[0] = W64.of_int 4611686018427387903 /\
           smod{1}.[1] = W64.of_int 17179869183 /\
           smod{1}.[2] = W64.zero /\
           smod{1}.[3] = W64.of_int 4611685743549481024 /\
           smod{1}.[4] = W64.of_int 255).
    + wp; call sg62_lin2_fp_equiv; wp; call sg62_lin2_fp_equiv.
      wp; call sg62_lin3_mod_fp_equiv; wp; call sg62_calc_m_fp_equiv.
      wp; call sg62_lin3_mod_fp_equiv; wp; call sg62_calc_m_fp_equiv.
      wp; call sg62_divsteps_half_fp_equiv; wp; skip => />; smt().
    wp; skip => /= &1 &2 [<- [hp0 [hp1 [hp2 [hp3 [hp4 hinv]]]]]].
    rewrite /= !protect_64E !W64.to_uintD !W64.of_uintK W64_mod /W /=.
    have := store4_load_off Glob.mem{2} W64.zero sx{1}.[0] sx{1}.[1] sx{1}.[2] sx{1}.[3].
    rewrite W64.to_uint0 /= => -[-> [-> [-> ->]]].
    by rewrite hp0 hp1 hp2 hp3 hp4 hinv /=; smt().
  seq 40 37 : (={d0, d1, d2, d3, d4, m62, snf} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 4611686018427387903 /\
               smod{1}.[1] = W64.of_int 17179869183 /\
               smod{1}.[2] = W64.zero /\
               smod{1}.[3] = W64.of_int 4611685743549481024 /\
               smod{1}.[4] = W64.of_int 255).
  - by wp; skip => &1 &2 [[-> ->] [-> [-> [-> [-> [-> ->]]]]]]; smt(W64.and0w W64.WRingA.addr0).
  seq 38 38 : (={d0, d1, d2, d3, d4, m62} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 4611686018427387903 /\
               smod{1}.[1] = W64.of_int 17179869183 /\
               smod{1}.[2] = W64.zero /\
               smod{1}.[3] = W64.of_int 4611685743549481024 /\
               smod{1}.[4] = W64.of_int 255).
  - by wp; skip => />.
  seq 34 31 : (={d0, d1, d2, d3, d4} /\ s_outp{2} = W64.of_int 64).
  - by wp; skip => &1 &2 [[-> [-> [-> [-> [-> ->]]]]] [-> [-> [-> [-> [-> ->]]]]]]; smt(W64.and0w W64.WRingA.addr0).
  seq 22 22 : (={x0, x1, x2, x3} /\ s_outp{2} = W64.of_int 64); first by wp; skip => />.
  seq 0 2 : (={x0, x1, x2, x3} /\ outp{2} = W64.of_int 64);
    first by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] ->]; rewrite protect_64E.
  seq 0 4 : (={x0, x1, x2, x3} /\
             loadW64 Glob.mem{2} 64 = x0{2} /\ loadW64 Glob.mem{2} 72 = x1{2} /\
             loadW64 Glob.mem{2} 80 = x2{2} /\ loadW64 Glob.mem{2} 88 = x3{2}).
  - by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] ->]; rewrite !add_64_off_uint !store4_raw64_load_off //=.
  by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] [-> [-> [-> ->]]]].
qed.

local lemma safegcd62_modinv_ct_fn_equiv :
  equiv [ P256_point_ct.M.safegcd62_modinv_ct ~ MemBridge.fn_inv_from_arr :
    sx{1} = aa{2} /\
    pmod{1}.[0] = W64.of_int 3727233105432618321 /\
    pmod{1}.[1] = W64.of_int 3718823987352861203 /\
    pmod{1}.[2] = W64.of_int 4611686018427387899 /\
    pmod{1}.[3] = W64.of_int 4611685743549481023 /\
    pmod{1}.[4] = W64.of_int 255 /\
    m_inv62{1} = W64.of_int 3687945983376704433 ==>
    res{1}.`1 = res{2}.[0] /\ res{1}.`2 = res{2}.[1] /\
    res{1}.`3 = res{2}.[2] /\ res{1}.`4 = res{2}.[3]
  ].
proof.
  proc; inline P256_fn_mont.M.sfj_p256_fn_inv_ct.
  seq 96 96 : (={snd, snf} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 3727233105432618321 /\
               smod{1}.[1] = W64.of_int 3718823987352861203 /\
               smod{1}.[2] = W64.of_int 4611686018427387899 /\
               smod{1}.[3] = W64.of_int 4611685743549481023 /\
               smod{1}.[4] = W64.of_int 255).
  - call sg62_lin2_fn_equiv; wp; call sg62_lin3_mod_fn_equiv; wp; call sg62_calc_m_fn_equiv; wp; call sg62_divsteps_half_fn_equiv; wp.
    while (={loop_b, batch, s_batch, s_zeta, sf, sg, sd, se} /\
           s_outp{2} = W64.of_int 64 /\
           s_inv62{1} = W64.of_int 3687945983376704433 /\
           smod{1}.[0] = W64.of_int 3727233105432618321 /\
           smod{1}.[1] = W64.of_int 3718823987352861203 /\
           smod{1}.[2] = W64.of_int 4611686018427387899 /\
           smod{1}.[3] = W64.of_int 4611685743549481023 /\
           smod{1}.[4] = W64.of_int 255).
    + wp; call sg62_lin2_fn_equiv; wp; call sg62_lin2_fn_equiv.
      wp; call sg62_lin3_mod_fn_equiv; wp; call sg62_calc_m_fn_equiv.
      wp; call sg62_lin3_mod_fn_equiv; wp; call sg62_calc_m_fn_equiv.
      wp; call sg62_divsteps_half_fn_equiv; wp; skip => />; smt().
    wp; skip => /= &1 &2 [<- [hp0 [hp1 [hp2 [hp3 [hp4 hinv]]]]]].
    rewrite /= !protect_64E !W64.to_uintD !W64.of_uintK W64_mod /W /=.
    have := store4_load_off Glob.mem{2} W64.zero sx{1}.[0] sx{1}.[1] sx{1}.[2] sx{1}.[3].
    rewrite W64.to_uint0 /= => -[-> [-> [-> ->]]].
    by rewrite hp0 hp1 hp2 hp3 hp4 hinv /=; smt().
  seq 40 40 : (={d0, d1, d2, d3, d4, m62, snf} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 3727233105432618321 /\
               smod{1}.[1] = W64.of_int 3718823987352861203 /\
               smod{1}.[2] = W64.of_int 4611686018427387899 /\
               smod{1}.[3] = W64.of_int 4611685743549481023 /\
               smod{1}.[4] = W64.of_int 255).
  - by wp; skip => &1 &2 [[-> ->] [-> [-> [-> [-> [-> ->]]]]]].
  seq 38 38 : (={d0, d1, d2, d3, d4, m62} /\
               s_outp{2} = W64.of_int 64 /\
               smod{1}.[0] = W64.of_int 3727233105432618321 /\
               smod{1}.[1] = W64.of_int 3718823987352861203 /\
               smod{1}.[2] = W64.of_int 4611686018427387899 /\
               smod{1}.[3] = W64.of_int 4611685743549481023 /\
               smod{1}.[4] = W64.of_int 255).
  - by wp; skip => />.
  seq 34 34 : (={d0, d1, d2, d3, d4} /\ s_outp{2} = W64.of_int 64).
  - by wp; skip => &1 &2 [[-> [-> [-> [-> [-> ->]]]]] [-> [-> [-> [-> [-> ->]]]]]].
  seq 22 22 : (={x0, x1, x2, x3} /\ s_outp{2} = W64.of_int 64); first by wp; skip => />.
  seq 0 2 : (={x0, x1, x2, x3} /\ outp{2} = W64.of_int 64);
    first by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] ->]; rewrite protect_64E.
  seq 0 4 : (={x0, x1, x2, x3} /\
             loadW64 Glob.mem{2} 64 = x0{2} /\ loadW64 Glob.mem{2} 72 = x1{2} /\
             loadW64 Glob.mem{2} 80 = x2{2} /\ loadW64 Glob.mem{2} 88 = x3{2}).
  - by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] ->]; rewrite !add_64_off_uint !store4_raw64_load_off //=.
  by wp; skip => /= &1 &2 [[-> [-> [-> ->]]] [-> [-> [-> ->]]]].
qed.

lemma safegcd62_modinv_ct_fp_spec (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  val4_arr sx0 < P_256_val =>
  pm0.[0] = W64.of_int 4611686018427387903 =>
  pm0.[1] = W64.of_int 17179869183 =>
  pm0.[2] = W64.zero =>
  pm0.[3] = W64.of_int 4611685743549481024 =>
  pm0.[4] = W64.of_int 255 =>
  phoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 4611686018427387903 /\ msf = msf0 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))
  ] = 1%r.
proof.
  move=> halt hp0 hp1 hp2 hp3 hp4.
  bypr => &m; split; first by done.
  move=> [hsx [hpm [hinv hmsf]]].
  have -> :
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
       (let a_c = val4_arr sx0 in
         (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
         (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))] =
    Pr[MemBridge.fp_inv_from_arr(sx0) @ &m :
       0 <= val4_arr res < P_256_val /\
       (let a_c = val4_arr sx0 in
         (a_c = 0 => val4_arr res = 0) /\
         (a_c <> 0 => (val4_arr res * a_c) %% P_256_val = 1))].
  - byequiv safegcd62_modinv_ct_fp_equiv.
    + by rewrite hsx hpm hinv hp0 hp1 hp2 hp3 hp4.
    + by move=> &1 &2 [h1 [h2 [h3 h4]]]; rewrite /val4_arr h1 h2 h3 h4.
  by byphoare (fp_inv_from_arr_spec Glob.mem{m} sx0 halt).
qed.

lemma safegcd62_modinv_ct_fp_hoare (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  val4_arr sx0 < P_256_val =>
  pm0.[0] = W64.of_int 4611686018427387903 =>
  pm0.[1] = W64.of_int 17179869183 =>
  pm0.[2] = W64.zero =>
  pm0.[3] = W64.of_int 4611685743549481024 =>
  pm0.[4] = W64.of_int 255 =>
  hoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 4611686018427387903 /\ msf = msf0 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))
  ].
proof.
  move=> halt hp0 hp1 hp2 hp3 hp4.
  by conseq (safegcd62_modinv_ct_fp_spec sx0 pm0 msf0 halt hp0 hp1 hp2 hp3 hp4).
qed.

lemma safegcd62_modinv_ct_fn_spec (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  val4_arr sx0 < N_256_val =>
  pm0.[0] = W64.of_int 3727233105432618321 =>
  pm0.[1] = W64.of_int 3718823987352861203 =>
  pm0.[2] = W64.of_int 4611686018427387899 =>
  pm0.[3] = W64.of_int 4611685743549481023 =>
  pm0.[4] = W64.of_int 255 =>
  phoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 3687945983376704433 /\ msf = msf0 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))
  ] = 1%r.
proof.
  move=> halt hp0 hp1 hp2 hp3 hp4.
  bypr => &m; split; first by done.
  move=> [hsx [hpm [hinv hmsf]]].
  have -> :
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
       0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
       (let a_c = val4_arr sx0 in
         (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
         (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))] =
    Pr[MemBridge.fn_inv_from_arr(sx0) @ &m :
       0 <= val4_arr res < N_256_val /\
       (let a_c = val4_arr sx0 in
         (a_c = 0 => val4_arr res = 0) /\
         (a_c <> 0 => (val4_arr res * a_c) %% N_256_val = 1))].
  - byequiv safegcd62_modinv_ct_fn_equiv.
    + by rewrite hsx hpm hinv hp0 hp1 hp2 hp3 hp4.
    + by move=> &1 &2 [h1 [h2 [h3 h4]]]; rewrite /val4_arr h1 h2 h3 h4.
  by byphoare (fn_inv_from_arr_spec Glob.mem{m} sx0 halt).
qed.

lemma safegcd62_modinv_ct_fn_hoare (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  val4_arr sx0 < N_256_val =>
  pm0.[0] = W64.of_int 3727233105432618321 =>
  pm0.[1] = W64.of_int 3718823987352861203 =>
  pm0.[2] = W64.of_int 4611686018427387899 =>
  pm0.[3] = W64.of_int 4611685743549481023 =>
  pm0.[4] = W64.of_int 255 =>
  hoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 3687945983376704433 /\ msf = msf0 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))
  ].
proof.
  move=> halt hp0 hp1 hp2 hp3 hp4.
  by conseq (safegcd62_modinv_ct_fn_spec sx0 pm0 msf0 halt hp0 hp1 hp2 hp3 hp4).
qed.

lemma mac_s128_ll : islossless P256_point_ct.M.mac_s128.
proof. by proc; islossless. qed.

lemma asr62_s128_ll : islossless P256_point_ct.M.asr62_s128.
proof. by proc; islossless. qed.

lemma sg62_divsteps_half_ll : islossless P256_point_ct.M.sg62_divsteps_half.
proof.
  proc; wp.
  while (loop_c = (W64.zero \ult cnt)) (W64.to_uint cnt).
  - move=> z; wp; skip => &hr [[heq hcont] hz].
    have hcnt_pos : 0 < W64.to_uint cnt{hr} by move: hcont; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (cnt{hr} - W64.one) = W64.to_uint cnt{hr} - 1
      by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite /= hdec; smt().
  wp; skip => &hr _; split; [done | move=> cont0 i0 heq hi; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound)].
qed.

lemma sg62_lin2_ll : islossless P256_point_ct.M.sg62_lin2.
proof.
  proc.
  do 5! (wp; call asr62_s128_ll; do 2! (wp; call mac_s128_ll)).
  by wp.
qed.

lemma sg62_lin3_mod_ll : islossless P256_point_ct.M.sg62_lin3_mod.
proof.
  proc.
  do 5! (wp; call asr62_s128_ll; do 3! (wp; call mac_s128_ll)).
  by wp.
qed.

lemma sg62_calc_m_ll : islossless P256_point_ct.M.sg62_calc_m.
proof. by proc; islossless. qed.

lemma safegcd62_modinv_ct_ll : islossless P256_point_ct.M.safegcd62_modinv_ct.
proof.
  proc; wp.
  call sg62_lin2_ll; wp; call sg62_lin3_mod_ll; wp; call sg62_calc_m_ll; wp; call sg62_divsteps_half_ll; wp.
  while (loop_b = (W64.zero \ult batch) /\ s_batch = batch) (W64.to_uint batch).
  - move=> z; wp; call sg62_lin2_ll; wp; call sg62_lin2_ll.
    wp; call sg62_lin3_mod_ll; wp; call sg62_calc_m_ll.
    wp; call sg62_lin3_mod_ll; wp; call sg62_calc_m_ll.
    wp; call sg62_divsteps_half_ll; wp; skip => &hr [[[heq hsb] hcont] hz] /=.
    have hb_pos : 0 < W64.to_uint batch{hr} by move: hcont; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (batch{hr} - W64.one) = W64.to_uint batch{hr} - 1
      by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite hsb hdec; smt().
  wp; skip => &hr _; split; [done | move=> b0 l0 sb0; split; [move=> [heq hsb] hcont; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound) | by done]].
qed.

end section P256_M1.

section P256_M2.

(* ============================================================================ *)
(* Projective Point & Affine Array Representation Helpers                       *)
(* ============================================================================ *)

op arr12_x (a : W64.t Array12.t) : int = val4 a.[0] a.[1] a.[2] a.[3].
op arr12_y (a : W64.t Array12.t) : int = val4 a.[4] a.[5] a.[6] a.[7].
op arr12_z (a : W64.t Array12.t) : int = val4 a.[8] a.[9] a.[10] a.[11].

op arr12_mont_valid (a : W64.t Array12.t) : bool =
  arr12_x a < P_256_val /\ arr12_y a < P_256_val /\ arr12_z a < P_256_val.

op arr12_mont_proj (a : W64.t Array12.t) : proj_pt =
  (mont_to_fp (arr12_x a), mont_to_fp (arr12_y a), mont_to_fp (arr12_z a)).

op arr8_x (a : W64.t Array8.t) : int = val4 a.[0] a.[1] a.[2] a.[3].
op arr8_y (a : W64.t Array8.t) : int = val4 a.[4] a.[5] a.[6] a.[7].

op arr8_mont_valid (a : W64.t Array8.t) : bool =
  arr8_x a < P_256_val /\ arr8_y a < P_256_val.

lemma arr12_set_x (a : W64.t Array12.t) (x0 x1 x2 x3 : W64.t) :
  arr12_x (a.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3]) = val4 x0 x1 x2 x3 /\
  arr12_y (a.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3]) = arr12_y a /\
  arr12_z (a.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3]) = arr12_z a.
proof. by rewrite /arr12_x /arr12_y /arr12_z !Array12.get_setE //=. qed.

lemma arr12_set_y (a : W64.t Array12.t) (y0 y1 y2 y3 : W64.t) :
  arr12_x (a.[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3]) = arr12_x a /\
  arr12_y (a.[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3]) = val4 y0 y1 y2 y3 /\
  arr12_z (a.[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3]) = arr12_z a.
proof. by rewrite /arr12_x /arr12_y /arr12_z !Array12.get_setE //=. qed.

lemma arr12_set_z (a : W64.t Array12.t) (z0 z1 z2 z3 : W64.t) :
  arr12_x (a.[8 <- z0].[9 <- z1].[10 <- z2].[11 <- z3]) = arr12_x a /\
  arr12_y (a.[8 <- z0].[9 <- z1].[10 <- z2].[11 <- z3]) = arr12_y a /\
  arr12_z (a.[8 <- z0].[9 <- z1].[10 <- z2].[11 <- z3]) = val4 z0 z1 z2 z3.
proof. by rewrite /arr12_x /arr12_y /arr12_z !Array12.get_setE //=. qed.

lemma arr12_x_bounds (a : W64.t Array12.t) : 0 <= arr12_x a < W4 by exact val4_bounds.
lemma arr12_y_bounds (a : W64.t Array12.t) : 0 <= arr12_y a < W4 by exact val4_bounds.
lemma arr12_z_bounds (a : W64.t Array12.t) : 0 <= arr12_z a < W4 by exact val4_bounds.
lemma arr8_x_bounds (a : W64.t Array8.t) : 0 <= arr8_x a < W4 by exact val4_bounds.
lemma arr8_y_bounds (a : W64.t Array8.t) : 0 <= arr8_y a < W4 by exact val4_bounds.

(* Montgomery-tagged field operation wrappers *)
local lemma fp_mul_ok (a0 b0 : W64.t Array4.t) (va vb : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_mul_m :
    la = a0 /\ lb = b0 /\ arr4_mont_ok a0 va /\ arr4_mont_ok b0 vb ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = va * vb
  ].
proof.
  conseq (fp_mul_m_mont_hoare a0 b0).
  - by move=> &hr [-> [-> [[ha_lt _] _]]].
  - by move=> &hr [_ [_ [[_ ha_eq] [_ hb_eq]]]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq hb_eq.
qed.

local lemma fp_sqr_ok (a0 : W64.t Array4.t) (va : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_sqr_m :
    la = a0 /\ arr4_mont_ok a0 va ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = va * va
  ].
proof.
  conseq (fp_sqr_m_mont_hoare a0).
  - by move=> &hr [-> [ha_lt _]].
  - by move=> &hr [_ [_ ha_eq]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq.
qed.

local lemma fp_add_ok (a0 b0 : W64.t Array4.t) (va vb : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_add_m :
    sa = a0 /\ sb = b0 /\ arr4_mont_ok a0 va /\ arr4_mont_ok b0 vb ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = va + vb
  ].
proof.
  conseq (fp_add_m_mont_hoare a0 b0).
  - by move=> &hr [-> [-> [[ha_lt _] [hb_lt _]]]].
  - by move=> &hr [_ [_ [[_ ha_eq] [_ hb_eq]]]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq hb_eq.
qed.

local lemma fp_sub_ok (a0 b0 : W64.t Array4.t) (va vb : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_sub_m :
    sa = a0 /\ sb = b0 /\ arr4_mont_ok a0 va /\ arr4_mont_ok b0 vb ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = va - vb
  ].
proof.
  conseq (fp_sub_m_mont_hoare a0 b0).
  - by move=> &hr [-> [-> [[ha_lt _] [hb_lt _]]]].
  - by move=> &hr [_ [_ [[_ ha_eq] [_ hb_eq]]]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq hb_eq.
qed.

local lemma fp_mul2_ok (a0 : W64.t Array4.t) (va : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_mul2_m :
    sa = a0 /\ arr4_mont_ok a0 va ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f2 * va
  ].
proof.
  conseq (fp_mul2_m_mont_hoare a0).
  - by move=> &hr [-> [ha_lt _]].
  - by move=> &hr [_ [_ ha_eq]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq.
qed.

local lemma fp_mul3_ok (a0 : W64.t Array4.t) (va : P256.Fp.zmod) :
  hoare [ P256_point_ct.M.fp_mul3_m :
    sa = a0 /\ arr4_mont_ok a0 va ==>
    val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    mont_to_fp (val4 res.`1 res.`2 res.`3 res.`4) = P256.f3 * va
  ].
proof.
  conseq (fp_mul3_m_mont_hoare a0).
  - by move=> &hr [-> [ha_lt _]].
  - by move=> &hr [_ [_ ha_eq]] r [r_lt r_eq]; rewrite r_lt r_eq ha_eq.
qed.

(* ============================================================================ *)
(* 1. rcb_madd_ct (Unconditional Spec; q_xy Need Not Be on Curve)               *)
(* ============================================================================ *)

lemma rcb_madd_ct_hoare (out0 : W64.t Array12.t) (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  hoare [ P256_point_ct.M.rcb_madd_ct :
    out_p = out0 /\ in_p = p0 /\ q_xy = q0 /\ arr12_mont_valid p0 /\ arr8_mont_valid q0 ==>
    arr12_mont_valid res /\
    arr12_mont_proj res = rcb_madd_fp (arr12_mont_proj p0) (mont_to_fp (arr8_x q0)) (mont_to_fp (arr8_y q0))
  ].
proof.
  proc.
  pose X1 := mont_to_fp (arr12_x p0).
  pose Y1 := mont_to_fp (arr12_y p0).
  pose Z1 := mont_to_fp (arr12_z p0).
  pose x2 := mont_to_fp (arr8_x q0).
  pose y2 := mont_to_fp (arr8_y q0).
  pose t0 := X1 * x2.
  pose t1 := Y1 * y2.
  pose t3 := (x2 + y2) * (X1 + Y1) - (t0 + t1).
  pose t4 := y2 * Z1 + Y1.
  pose u  := x2 * Z1 + X1.
  pose bz := P256.b * Z1.
  pose xt := P256.f3 * (u - bz).
  pose ap := t1 - xt.
  pose am := t1 + xt.
  pose bu := P256.b * u.
  pose z3 := P256.f3 * Z1.
  pose bb := P256.f3 * (bu - z3 - t0).
  pose cc := P256.f3 * t0 - z3.
  pose X3 := t3 * am - t4 * bb.
  pose Y3 := am * ap + cc * bb.
  pose Z3 := t4 * ap + t3 * cc.
  seq 71 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
            arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b).
  - by wp; skip => />.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0).
  - by wp; ecall (fp_mul_ok lpx lx2 X1 x2); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1).
  - by wp; ecall (fp_mul_ok lpy ly2 Y1 y2); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 (x2 + y2)).
  - by wp; ecall (fp_add_ok lx2 ly2 x2 y2); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 (x2 + y2) /\ arr4_mont_ok st4 (X1 + Y1)).
  - by wp; ecall (fp_add_ok lpx lpy X1 Y1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 ((x2 + y2) * (X1 + Y1))).
  - by wp; ecall (fp_mul_ok st3 st4 (x2 + y2) (X1 + Y1)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 ((x2 + y2) * (X1 + Y1)) /\ arr4_mont_ok st4 (t0 + t1)).
  - by wp; ecall (fp_add_ok st0 st1 t0 t1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3).
  - by wp; ecall (fp_sub_ok st3 st4 ((x2 + y2) * (X1 + Y1)) (t0 + t1)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok ly2 y2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 (y2 * Z1)).
  - by wp; ecall (fp_mul_ok ly2 lpz y2 Z1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpy Y1 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok lx2 x2 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4).
  - by wp; ecall (fp_add_ok st4 lpy (y2 * Z1) Y1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpx X1 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su (x2 * Z1)).
  - by wp; ecall (fp_mul_ok lx2 lpz x2 Z1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u).
  - by wp; ecall (fp_add_ok su lpx (x2 * Z1) X1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u /\ arr4_mont_ok sbz bz).
  - by wp; ecall (fp_mul_ok sbm lpz P256.b Z1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt (u - bz)).
  - by wp; ecall (fp_sub_ok su sbz u bz); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt xt).
  - by wp; ecall (fp_mul3_ok sxt (u - bz)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt xt /\ arr4_mont_ok sap ap).
  - by wp; ecall (fp_sub_ok st1 sxt t1 xt); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\ arr4_mont_ok sbm P256.b /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok su u /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am).
  - by wp; ecall (fp_add_ok st1 sxt t1 xt); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\ arr4_mont_ok lpz Z1 /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbu bu).
  - by wp; ecall (fp_mul_ok sbm su P256.b u); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbu bu /\ arr4_mont_ok sz3 z3).
  - by wp; ecall (fp_mul3_ok lpz Z1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb (bu - z3)).
  - by wp; ecall (fp_sub_ok sbu sz3 bu z3); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb (bu - z3 - t0)).
  - by wp; ecall (fp_sub_ok sbb st0 (bu - z3) t0); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st0 t0 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb bb).
  - by wp; ecall (fp_mul3_ok sbb (bu - z3 - t0)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc (P256.f3 * t0)).
  - by wp; ecall (fp_mul3_ok st0 t0); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc).
  - by wp; ecall (fp_sub_ok scc sz3 (P256.f3 * t0) z3); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok lox (t3 * am)).
  - by wp; ecall (fp_mul_ok st3 sam t3 am); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (out_p = out0 /\
           arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok lox (t3 * am) /\ arr4_mont_ok stmp (t4 * bb)).
  - by wp; ecall (fp_mul_ok st4 sbb t4 bb); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\
           arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3).
  - wp; ecall (fp_sub_ok lox stmp (t3 * am) (t4 * bb)); skip => />; move=> *; by rewrite !arr12_set_x //.
  seq 5 : (arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\
           arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3 /\ arr4_mont_ok loy (am * ap)).
  - by wp; ecall (fp_mul_ok sam sap am ap); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok scc cc /\
           arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3 /\ arr4_mont_ok loy (am * ap) /\ arr4_mont_ok stmp (cc * bb)).
  - by wp; ecall (fp_mul_ok scc sbb cc bb); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st3 t3 /\ arr4_mont_ok st4 t4 /\ arr4_mont_ok sap ap /\ arr4_mont_ok scc cc /\
           arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3 /\ arr12_y out_p < P_256_val /\ mont_to_fp (arr12_y out_p) = Y3).
  - wp; ecall (fp_add_ok loy stmp (am * ap) (cc * bb)); skip => />; move=> *; by rewrite !arr12_set_y //.
  seq 5 : (arr4_mont_ok st3 t3 /\ arr4_mont_ok scc cc /\
           arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3 /\ arr12_y out_p < P_256_val /\ mont_to_fp (arr12_y out_p) = Y3 /\ arr4_mont_ok loz (t4 * ap)).
  - by wp; ecall (fp_mul_ok st4 sap t4 ap); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr12_x out_p < P_256_val /\ mont_to_fp (arr12_x out_p) = X3 /\ arr12_y out_p < P_256_val /\ mont_to_fp (arr12_y out_p) = Y3 /\
           arr4_mont_ok loz (t4 * ap) /\ arr4_mont_ok stmp (t3 * cc)).
  - by wp; ecall (fp_mul_ok st3 scc t3 cc); skip => />; move=> *; rewrite arr4_set4_val //.
  wp; ecall (fp_add_ok loz stmp (t4 * ap) (t3 * cc)); skip => />; move=> *.
  by rewrite /arr12_mont_proj !arr12_set_z /rcb_madd_fp /=; smt().
qed.

lemma rcb_madd_ct_ll : islossless P256_point_ct.M.rcb_madd_ct.
proof.
  proc; wp.
  call fp_add_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sub_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sub_m_ll; wp; call fp_mul3_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_sub_m_ll; wp; call fp_sub_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_sub_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_sub_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sub_m_ll; wp; call fp_add_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_add_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; by wp.
qed.

lemma rcb_madd_ct_spec (out0 : W64.t Array12.t) (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  phoare [ P256_point_ct.M.rcb_madd_ct :
    out_p = out0 /\ in_p = p0 /\ q_xy = q0 /\ arr12_mont_valid p0 /\ arr8_mont_valid q0 ==>
    arr12_mont_valid res /\
    arr12_mont_proj res = rcb_madd_fp (arr12_mont_proj p0) (mont_to_fp (arr8_x q0)) (mont_to_fp (arr8_y q0))
  ] = 1%r.
proof. by conseq rcb_madd_ct_ll (rcb_madd_ct_hoare out0 p0 q0). qed.

lemma rcb_madd_ct_valid_spec (out0 : W64.t Array12.t) (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  valid_proj (arr12_mont_proj p0) =>
  P256.on_curve (ECAff (mont_to_fp (arr8_x q0)) (mont_to_fp (arr8_y q0))) =>
  phoare [ P256_point_ct.M.rcb_madd_ct :
    out_p = out0 /\ in_p = p0 /\ q_xy = q0 /\ arr12_mont_valid p0 /\ arr8_mont_valid q0 ==>
    arr12_mont_valid res /\
    valid_proj (arr12_mont_proj res) /\
    proj_to_pt (arr12_mont_proj res) =
      P256.ec_add (proj_to_pt (arr12_mont_proj p0)) (ECAff (mont_to_fp (arr8_x q0)) (mont_to_fp (arr8_y q0)))
  ] = 1%r.
proof.
  move=> hp hq.
  have [hvp hep] := rcb_madd_fp_spec (arr12_mont_proj p0) (mont_to_fp (arr8_x q0)) (mont_to_fp (arr8_y q0)) hp hq.
  conseq rcb_madd_ct_ll (rcb_madd_ct_hoare out0 p0 q0) => &hr _ out1.
  by split => [[_ hho] | [_ [hv hr]]]; [split; [done | exact hho] | rewrite hv hr hvp hep].
qed.

(* ============================================================================ *)
(* 2. rcb_dbl_ct                                                                *)
(* ============================================================================ *)

lemma rcb_dbl_ct_hoare (p0 : W64.t Array12.t) :
  hoare [ P256_point_ct.M.rcb_dbl_ct :
    p = p0 /\ arr12_mont_valid p0 ==>
    arr12_mont_valid res /\
    arr12_mont_proj res = rcb_dbl_fp (arr12_mont_proj p0)
  ].
proof.
  proc.
  pose X := mont_to_fp (arr12_x p0).
  pose Y := mont_to_fp (arr12_y p0).
  pose Z := mont_to_fp (arr12_z p0).
  pose t0 := X * X.
  pose t1 := Y * Y.
  pose t2 := Z * Z.
  pose t3 := P256.f2 * (X * Y).
  pose u  := P256.f2 * (X * Z).
  pose bt := P256.b * t2.
  pose xt := P256.f3 * (u - bt).
  pose ap := t1 - xt.
  pose am := t1 + xt.
  pose bu := P256.b * u.
  pose z3 := P256.f3 * t2.
  pose bb := P256.f3 * (bu - z3 - t0).
  pose cc := P256.f3 * t0 - z3.
  pose yz := P256.f2 * (Y * Z).
  pose X3 := am * t3 - yz * bb.
  pose Y3 := am * ap + cc * bb.
  pose Z3 := P256.f2 * (P256.f2 * (yz * t1)).
  seq 54 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b).
  - by wp; skip => />.
  seq 5 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0).
  - by wp; ecall (fp_sqr_ok lpx X); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1).
  - by wp; ecall (fp_sqr_ok lpy Y); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2).
  - by wp; ecall (fp_sqr_ok lpz Z); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 (X * Y)).
  - by wp; ecall (fp_mul_ok lpx lpy X Y); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpx X /\ arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3).
  - by wp; ecall (fp_mul2_ok st3 (X * Y)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su (X * Z)).
  - by wp; ecall (fp_mul_ok lpx lpz X Z); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u).
  - by wp; ecall (fp_mul2_ok su (X * Z)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u /\ arr4_mont_ok sbt bt).
  - by wp; ecall (fp_mul_ok sbm st2 P256.b t2); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt (u - bt)).
  - by wp; ecall (fp_sub_ok su sbt u bt); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt xt).
  - by wp; ecall (fp_mul3_ok sxt (u - bt)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u /\ arr4_mont_ok sxt xt /\ arr4_mont_ok sap ap).
  - by wp; ecall (fp_sub_ok st1 sxt t1 xt); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok sbm P256.b /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok su u /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am).
  - by wp; ecall (fp_add_ok st1 sxt t1 xt); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st2 t2 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbu bu).
  - by wp; ecall (fp_mul_ok sbm su P256.b u); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbu bu /\ arr4_mont_ok sz3 z3).
  - by wp; ecall (fp_mul3_ok st2 t2); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb (bu - z3)).
  - by wp; ecall (fp_sub_ok sbu sz3 bu z3); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb (bu - z3 - t0)).
  - by wp; ecall (fp_sub_ok sbb st0 (bu - z3) t0); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st0 t0 /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb bb).
  - by wp; ecall (fp_mul3_ok sbb (bu - z3 - t0)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sz3 z3 /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc (P256.f3 * t0)).
  - by wp; ecall (fp_mul3_ok st0 t0); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok lpy Y /\ arr4_mont_ok lpz Z /\ arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc).
  - by wp; ecall (fp_sub_ok scc sz3 (P256.f3 * t0) z3); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz (Y * Z)).
  - by wp; ecall (fp_mul_ok lpy lpz Y Z); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok st3 t3 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz yz).
  - by wp; ecall (fp_mul2_ok syz (Y * Z)); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz yz /\ arr4_mont_ok lox (am * t3)).
  - by wp; ecall (fp_mul_ok sam st3 am t3); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz yz /\ arr4_mont_ok lox (am * t3) /\ arr4_mont_ok stmp (yz * bb)).
  - by wp; ecall (fp_mul_ok syz sbb yz bb); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok sap ap /\ arr4_mont_ok sam am /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz yz /\
           arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3).
  - wp; ecall (fp_sub_ok lox stmp (am * t3) (yz * bb)); skip => />; move=> *; by rewrite !arr12_set_x //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok sbb bb /\ arr4_mont_ok scc cc /\ arr4_mont_ok syz yz /\
           arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3 /\ arr4_mont_ok loy (am * ap)).
  - by wp; ecall (fp_mul_ok sam sap am ap); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok syz yz /\
           arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3 /\ arr4_mont_ok loy (am * ap) /\ arr4_mont_ok stmp (cc * bb)).
  - by wp; ecall (fp_mul_ok scc sbb cc bb); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr4_mont_ok st1 t1 /\ arr4_mont_ok syz yz /\
           arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3 /\ arr12_y p < P_256_val /\ mont_to_fp (arr12_y p) = Y3).
  - wp; ecall (fp_add_ok loy stmp (am * ap) (cc * bb)); skip => />; move=> *; by rewrite !arr12_set_y //.
  seq 5 : (arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3 /\ arr12_y p < P_256_val /\ mont_to_fp (arr12_y p) = Y3 /\ arr4_mont_ok loz (yz * t1)).
  - by wp; ecall (fp_mul_ok syz st1 yz t1); skip => />; move=> *; rewrite arr4_set4_val //.
  seq 5 : (arr12_x p < P_256_val /\ mont_to_fp (arr12_x p) = X3 /\ arr12_y p < P_256_val /\ mont_to_fp (arr12_y p) = Y3 /\ arr4_mont_ok loz (P256.f2 * (yz * t1))).
  - by wp; ecall (fp_mul2_ok loz (yz * t1)); skip => />; move=> *; rewrite arr4_set4_val //.
  wp; ecall (fp_mul2_ok loz (P256.f2 * (yz * t1))); skip => />; move=> *.
  have ht3 : t3 = P256.f2 * X * Y by rewrite /t3; ring.
  have hu  : u = P256.f2 * X * Z by rewrite /u; ring.
  have hyz : yz = P256.f2 * Y * Z by rewrite /yz; ring.
  by rewrite /arr12_mont_proj !arr12_set_z /rcb_dbl_fp /=; smt().
qed.

lemma rcb_dbl_ct_ll : islossless P256_point_ct.M.rcb_dbl_ct.
proof.
  proc; wp.
  call fp_mul2_m_ll; wp; call fp_mul2_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sub_m_ll; wp; call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_mul2_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sub_m_ll; wp; call fp_mul3_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_sub_m_ll; wp; call fp_sub_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_add_m_ll; wp; call fp_sub_m_ll; wp.
  call fp_mul3_m_ll; wp; call fp_sub_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_mul2_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_mul2_m_ll; wp; call fp_mul_m_ll; wp.
  call fp_sqr_m_ll; wp; call fp_sqr_m_ll; wp; call fp_sqr_m_ll; by wp.
qed.

lemma rcb_dbl_ct_spec (p0 : W64.t Array12.t) :
  phoare [ P256_point_ct.M.rcb_dbl_ct :
    p = p0 /\ arr12_mont_valid p0 ==>
    arr12_mont_valid res /\
    arr12_mont_proj res = rcb_dbl_fp (arr12_mont_proj p0)
  ] = 1%r.
proof. by conseq rcb_dbl_ct_ll (rcb_dbl_ct_hoare p0). qed.

lemma rcb_dbl_ct_valid_spec (p0 : W64.t Array12.t) :
  valid_proj (arr12_mont_proj p0) =>
  phoare [ P256_point_ct.M.rcb_dbl_ct :
    p = p0 /\ arr12_mont_valid p0 ==>
    arr12_mont_valid res /\
    valid_proj (arr12_mont_proj res) /\
    proj_to_pt (arr12_mont_proj res) = P256.ec_dbl (proj_to_pt (arr12_mont_proj p0))
  ] = 1%r.
proof.
  move=> hp.
  have [hvp hep] := rcb_dbl_fp_spec (arr12_mont_proj p0) hp.
  conseq rcb_dbl_ct_ll (rcb_dbl_ct_hoare p0) => &hr _ out1.
  by split => [[_ hho] | [_ [hv hr]]]; [split; [done | exact hho] | rewrite hv hr hvp hep].
qed.

(* ============================================================================ *)
(* 3. p256_cselect_proj12                                                       *)
(* ============================================================================ *)

lemma p256_cselect_proj12_hoare (acc0 nxt0 : W64.t Array12.t) (m0 : W64.t) :
  (m0 = W64.zero \/ m0 = W64.onew) =>
  hoare [ P256_point_ct.M.p256_cselect_proj12 :
    acc = acc0 /\ nxt = nxt0 /\ mask = m0 ==>
    res = (if m0 = W64.zero then acc0 else nxt0)
  ].
proof.
  move=> hm; proc.
  while (0 <= i <= 12 /\ nxt = nxt0 /\ mask = m0 /\ nm = invw m0 /\
         forall j, 0 <= j < 12 => acc.[j] = if j < i then (if m0 = W64.zero then acc0.[j] else nxt0.[j]) else acc0.[j]).
  - wp; skip => &hr [# hi0 hi12 hnxt hmask hnm hacc hlt].
    rewrite hnxt hmask hnm /=.
    split; first by smt().
    move=> j hj; rewrite Array12.get_setE //.
    case: (j = i{hr}) => [-> | hne]; last by move: (hacc j hj); smt().
    have -> : i{hr} < i{hr} + 1 by smt().
    have hacc_i : acc{hr}.[i{hr}] = acc0.[i{hr}] by move: (hacc i{hr} _); smt().
    rewrite /= hacc_i.
    case: hm => -> /=.
    + by rewrite invw_zero andw_onew_r.
    + have -> : (W64.onew = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0 W64_mod /W.
      by rewrite /= invw_onew andw_zero_r W64.or0w.
  wp; skip => &hr [-> [-> ->]].
  split; first by smt().
  move=> acc1 i0 hge [# hi0 hi12 _ _ _ hacc]; apply Array12.tP => j hj; move: (hacc j hj).
  by move=> h; rewrite h; case: (m0 = W64.zero) => /=; smt().
qed.

lemma p256_cselect_proj12_ll : islossless P256_point_ct.M.p256_cselect_proj12.
proof.
  proc; while (0 <= i <= 12) (12 - i).
  - by move=> z; wp; skip => &hr /#.
  by wp; skip => /#.
qed.

lemma p256_cselect_proj12_spec (acc0 nxt0 : W64.t Array12.t) (m0 : W64.t) :
  (m0 = W64.zero \/ m0 = W64.onew) =>
  phoare [ P256_point_ct.M.p256_cselect_proj12 :
    acc = acc0 /\ nxt = nxt0 /\ mask = m0 ==>
    res = (if m0 = W64.zero then acc0 else nxt0)
  ] = 1%r.
proof. move=> hm; by conseq p256_cselect_proj12_ll (p256_cselect_proj12_hoare acc0 nxt0 m0 hm). qed.

(* ============================================================================ *)
(* 4. booth_scan_row_ct                                                         *)
(* ============================================================================ *)

lemma booth_eq_mask (a b : W64.t) :
  ((((W64.of_int 0 - (a `^` b)) `|` (a `^` b)) `>>` W8.of_int 63) - W64.of_int 1) =
  (if a = b then W64.onew else W64.zero).
proof.
  pose t := a `^` b.
  have hxor : (t = W64.zero) <=> (a = b).
  - split => [hz | ha]; last by rewrite /t ha W64.xorwK.
    apply W64.wordP => i hi.
    have hbit : (a `^` b).[i] = W64.zero.[i] by rewrite -/t hz.
    by move: hbit; rewrite W64.xorwE W64.zerowE //; smt().
  case: (t = W64.zero) => [ht0 | htnz].
  - have -> : a = b by apply hxor.
    rewrite ht0 /=.
    have -> : (W64.zero `>>` W8.of_int 63) = W64.zero
      by apply W64.to_uint_eq; rewrite W64.shr_div_le 1:// W64.to_uint0.
    by apply W64.to_uint_eq; rewrite ?W64.to_uintD W64.to_uintN ?W64.to_uint0 W64.to_uint1 W64.to_uint_onew W64_mod /W.
  - have -> : (a = b) = false by move: htnz; rewrite hxor => ->.
    rewrite /= -/t.
    pose u := (-t) `|` t.
    have hnz : u `|>>` W8.of_int 63 = W64.onew
      by rewrite /u nz_mask_neg ifF 1:htnz.
    have hsar : u `|>>` W8.of_int 63 = (if u.[63] then W64.onew else W64.zero).
    + apply W64.wordP => i hi.
      rewrite /W64.(`|>>`) /W64.shift_mask /= W64.sarE W64.initiE //=.
      have -> : min 63 (i + 63) = 63 by smt().
      smt(W64.onewE W64.zerowE).
    have hzo : W64.zero <> W64.onew
      by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint_onew; smt(W64.max_uintS W64_mod).
    have hbit63 : u.[63] by move: hnz; rewrite hsar; case: (u.[63]) => //= _.
    have h2_63 : exp 2 63 = 9223372036854775808.
    + have : 2 * exp 2 63 = W by rewrite -p256_exp2_64 (_ : 64 = 63 + 1) // exprS //; ring.
      by rewrite /W; smt().
    have hu_div : W64.to_uint u %/ 9223372036854775808 = 1.
    + move: hbit63; rewrite W64.get_to_uint // h2_63 /= => hbit1.
      have hu := to_uint_bound u; rewrite /W in hu; smt().
    have hsh1 : (u `>>` W8.of_int 63) = W64.one
      by apply W64.to_uint_eq; rewrite W64.shr_div_le // W64.to_uint1 h2_63 hu_div.
    rewrite -/u hsh1.
    by apply W64.to_uint_eq; rewrite ?W64.to_uintD W64.to_uintN W64.to_uint1 W64.to_uint0 /=.
qed.

lemma p256_booth_addr (tbl : W64.t) (row col off : int) :
  W64.to_uint tbl + 45056 < W =>
  0 <= row < 22 => 0 <= col < 32 => 0 <= off < 64 =>
  W64.to_uint (tbl + W64.of_int (row * 2048 + col * 64) + W64.of_int off) =
  W64.to_uint tbl + row * 2048 + col * 64 + off /\
  (tbl + W64.of_int (row * 2048 + col * 64) + W64.of_int 64 =
   tbl + W64.of_int (row * 2048 + (col + 1) * 64)).
proof.
  move=> hptr hrow hcol hoff.
  have h1 : W64.to_uint (tbl + W64.of_int (row * 2048 + col * 64)) = W64.to_uint tbl + row * 2048 + col * 64.
  - have hsm : W64.to_uint (W64.of_int (row * 2048 + col * 64)) = row * 2048 + col * 64
      by rewrite W64.of_uintK W64_mod /W modz_small; smt().
    rewrite W64.to_uintD_small; first by rewrite hsm W64_mod; smt().
    by rewrite hsm; ring.
  have hoff_sm : W64.to_uint (W64.of_int off) = off by rewrite W64.of_uintK W64_mod /W modz_small; smt().
  split.
  - rewrite W64.to_uintD_small; first by rewrite h1 hoff_sm W64_mod; smt().
    by rewrite h1 hoff_sm; ring.
  - apply W64.to_uint_eq.
    have h64 : W64.to_uint (W64.of_int 64) = 64 by rewrite W64.of_uintK W64_mod /W.
    have hsm2 : W64.to_uint (W64.of_int (row * 2048 + (col + 1) * 64)) = row * 2048 + (col + 1) * 64
      by rewrite W64.of_uintK W64_mod /W modz_small; smt().
    have hb1 : W64.to_uint (tbl + W64.of_int (row * 2048 + col * 64)) + W64.to_uint (W64.of_int 64) < W64.modulus
      by rewrite h1 h64 W64_mod; smt().
    have hb2 : W64.to_uint tbl + W64.to_uint (W64.of_int (row * 2048 + (col + 1) * 64)) < W64.modulus
      by rewrite hsm2 W64_mod; smt().
    rewrite {1}W64.to_uintD_small; first by exact hb1.
    rewrite h1 h64.
    rewrite W64.to_uintD_small; first by exact hb2.
    by rewrite hsm2; ring.
qed.

lemma booth_scan_row_ct_hoare (m0 : global_mem_t) (spxy0 : W64.t Array8.t) (tbl : W64.t)
    (P : P256.pt) (row mag0 sign0 : int) :
  P256.on_curve P =>
  valid_p256_booth_tbl_for m0 tbl P =>
  0 <= row < 22 => 0 <= mag0 <= 32 => (sign0 = 0 \/ sign0 = 1) =>
  hoare [ P256_point_ct.M.booth_scan_row_ct :
    Glob.mem = m0 /\ spxy = spxy0 /\
    row_ptr = tbl + W64.of_int (row * 2048) /\
    mag = W64.of_int mag0 /\ sign = W64.of_int sign0 ==>
    Glob.mem = m0 /\
    arr8_mont_valid res.`1 /\
    (mag0 = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
    (1 <= mag0 =>
      ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
        P256.ec_mul ((if sign0 = 1 then -mag0 else mag0) * exp 2 (12 * row)) P /\
      P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1))))
  ].
proof.
  move=> hP [hptr htbl] hrow hmag hsign.
  proc.
  pose ent_p := tbl + W64.of_int (row * 2048 + (mag0 - 1) * 64).
  seq 23 : (Glob.mem = m0 /\ spxy = spxy0 /\ s_sign = W64.of_int sign0 /\ s_mag = W64.of_int mag0 /\
            1 <= W64.to_uint idx <= 33 /\ loop_c = (idx \ule W64.of_int 32) /\
            cur_p = tbl + W64.of_int (row * 2048 + (W64.to_uint idx - 1) * 64) /\
            ((mag0 = 0 \/ W64.to_uint idx <= mag0) =>
              val4_arr srx = 0 /\ val4_arr sry = 0 /\
              srx.[0] = W64.zero /\ srx.[1] = W64.zero /\ srx.[2] = W64.zero /\ srx.[3] = W64.zero /\
              sry.[0] = W64.zero /\ sry.[1] = W64.zero /\ sry.[2] = W64.zero /\ sry.[3] = W64.zero) /\
            ((1 <= mag0 /\ mag0 < W64.to_uint idx) =>
              srx.[0] = loadW64 m0 (W64.to_uint ent_p) /\
              srx.[1] = loadW64 m0 (W64.to_uint ent_p + 8) /\
              srx.[2] = loadW64 m0 (W64.to_uint ent_p + 16) /\
              srx.[3] = loadW64 m0 (W64.to_uint ent_p + 24) /\
              sry.[0] = loadW64 m0 (W64.to_uint ent_p + 32) /\
              sry.[1] = loadW64 m0 (W64.to_uint ent_p + 40) /\
              sry.[2] = loadW64 m0 (W64.to_uint ent_p + 48) /\
              sry.[3] = loadW64 m0 (W64.to_uint ent_p + 56))).
  - wp; skip => &hr [-> [-> [-> [-> ->]]]].
    rewrite ?W64.to_uint1 /=.
    split; first by move=> _; rewrite /val4_arr !Array4.get_setE //= /val4 !W64.to_uint0 //.
    by smt().
  seq 1 : (Glob.mem = m0 /\ spxy = spxy0 /\ s_sign = W64.of_int sign0 /\ s_mag = W64.of_int mag0 /\
           ((mag0 = 0 =>
             val4_arr srx = 0 /\ val4_arr sry = 0 /\
             srx.[0] = W64.zero /\ srx.[1] = W64.zero /\ srx.[2] = W64.zero /\ srx.[3] = W64.zero /\
             sry.[0] = W64.zero /\ sry.[1] = W64.zero /\ sry.[2] = W64.zero /\ sry.[3] = W64.zero) /\
            (1 <= mag0 =>
             srx.[0] = loadW64 m0 (W64.to_uint ent_p) /\
             srx.[1] = loadW64 m0 (W64.to_uint ent_p + 8) /\
             srx.[2] = loadW64 m0 (W64.to_uint ent_p + 16) /\
             srx.[3] = loadW64 m0 (W64.to_uint ent_p + 24) /\
             sry.[0] = loadW64 m0 (W64.to_uint ent_p + 32) /\
             sry.[1] = loadW64 m0 (W64.to_uint ent_p + 40) /\
             sry.[2] = loadW64 m0 (W64.to_uint ent_p + 48) /\
             sry.[3] = loadW64 m0 (W64.to_uint ent_p + 56)))).
  - while (Glob.mem = m0 /\ spxy = spxy0 /\ s_sign = W64.of_int sign0 /\ s_mag = W64.of_int mag0 /\
           1 <= W64.to_uint idx <= 33 /\ loop_c = (idx \ule W64.of_int 32) /\
           cur_p = tbl + W64.of_int (row * 2048 + (W64.to_uint idx - 1) * 64) /\
           ((mag0 = 0 \/ W64.to_uint idx <= mag0) =>
             val4_arr srx = 0 /\ val4_arr sry = 0 /\
             srx.[0] = W64.zero /\ srx.[1] = W64.zero /\ srx.[2] = W64.zero /\ srx.[3] = W64.zero /\
             sry.[0] = W64.zero /\ sry.[1] = W64.zero /\ sry.[2] = W64.zero /\ sry.[3] = W64.zero) /\
           ((1 <= mag0 /\ mag0 < W64.to_uint idx) =>
             srx.[0] = loadW64 m0 (W64.to_uint ent_p) /\
             srx.[1] = loadW64 m0 (W64.to_uint ent_p + 8) /\
             srx.[2] = loadW64 m0 (W64.to_uint ent_p + 16) /\
             srx.[3] = loadW64 m0 (W64.to_uint ent_p + 24) /\
             sry.[0] = loadW64 m0 (W64.to_uint ent_p + 32) /\
             sry.[1] = loadW64 m0 (W64.to_uint ent_p + 40) /\
             sry.[2] = loadW64 m0 (W64.to_uint ent_p + 48) /\
             sry.[3] = loadW64 m0 (W64.to_uint ent_p + 56))).
    + wp; skip => &hr [# hmem hspxy hssign hsmag hidx_lo hidx_hi hloop hcur hzero hdone hcont].
      have hidx_le32 : W64.to_uint idx{hr} <= 32.
      * by move: hcont; rewrite hloop W64.uleE W64.of_uintK W64_mod /W /=.
      pose col := W64.to_uint idx{hr} - 1.
      have hcol : 0 <= col < 32 by rewrite /col; smt().
      rewrite /= hmem hspxy hssign hsmag !protect_64E hcur.
      have heq_mask := booth_eq_mask (W64.of_int mag0) idx{hr}.
      have heq_idx : (W64.of_int mag0 = idx{hr}) = (mag0 = W64.to_uint idx{hr}).
      * rewrite W64.to_uint_eq W64.of_uintK W64_mod /W modz_small; smt().
      rewrite heq_mask heq_idx.
      have hidx1 : W64.to_uint (idx{hr} + W64.of_int 1) = W64.to_uint idx{hr} + 1.
      * by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
      have [ha0 hnxt] := p256_booth_addr tbl row col 0 hptr hrow hcol _; first by done.
      have [ha8 _] := p256_booth_addr tbl row col 8 hptr hrow hcol _; first by done.
      have [ha16 _] := p256_booth_addr tbl row col 16 hptr hrow hcol _; first by done.
      have [ha24 _] := p256_booth_addr tbl row col 24 hptr hrow hcol _; first by done.
      have [ha32 _] := p256_booth_addr tbl row col 32 hptr hrow hcol _; first by done.
      have [ha40 _] := p256_booth_addr tbl row col 40 hptr hrow hcol _; first by done.
      have [ha48 _] := p256_booth_addr tbl row col 48 hptr hrow hcol _; first by done.
      have [ha56 _] := p256_booth_addr tbl row col 56 hptr hrow hcol _; first by done.
      rewrite hidx1.
      have hnxt' : tbl + W64.of_int (row * 2048 + col * 64) + W64.of_int 64 =
                   tbl + W64.of_int (row * 2048 + W64.to_uint idx{hr} * 64) by rewrite hnxt /col; smt().
      rewrite hnxt'.
      split; first by done.
      split; first by done.
      split; first by done.
      split; first by done.
      split; first by smt().
      split; first by done.
      split.
      * move=> hle.
        have hf : (mag0 = W64.to_uint idx{hr}) = false by smt().
        have hcz : mag0 = 0 \/ W64.to_uint idx{hr} <= mag0 by smt().
        have [hv0x [hv0y [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]]]] := hzero hcz.
        by rewrite hf /= ?andw_zero_r hx0 hx1 hx2 hx3 hy0 hy1 hy2 hy3 ?W64.orw0 ?Array4.get_setE //= ?arr4_set4_val /val4 !W64.to_uint0 //.
      * move=> [hm_pos hm_lt].
        case: (mag0 = W64.to_uint idx{hr}) => [hmatch | hneq].
        - have hcz : mag0 = 0 \/ W64.to_uint idx{hr} <= mag0 by right; smt().
          have [hv0x [hv0y [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]]]] := hzero hcz.
          rewrite ?andw_onew_r hx0 hx1 hx2 hx3 hy0 hy1 hy2 hy3 ?W64.or0w.
          have -> : ent_p = tbl + W64.of_int (row * 2048 + col * 64) by rewrite /ent_p /col hmatch.
          have h0 : W64.to_uint (tbl + W64.of_int (row * 2048 + col * 64)) = W64.to_uint tbl + row * 2048 + col * 64
            by rewrite -(W64.addr0_s (tbl + W64.of_int (row * 2048 + col * 64))) ha0; smt().
          by rewrite -/col ha8 ha16 ha24 ha32 ha40 ha48 ha56 h0.
        - have hcd : 1 <= mag0 /\ mag0 < W64.to_uint idx{hr} by split; smt().
          have [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]] := hdone hcd.
          by rewrite ?andw_zero_r ?W64.orw0 hx0 hx1 hx2 hx3 hy0 hy1 hy2 hy3.
    + skip => &hr hinv; split; first by exact hinv.
      move=> cur_p0 idx0 loop_c0 srx0 sry0 hstop [# hmem hspxy hssign hsmag hidx_lo hidx_hi hloop hcur hzero hdone].
      have hidx33 : W64.to_uint idx0 = 33.
      * move: hstop; rewrite hloop W64.uleE W64.of_uintK W64_mod /W /=; smt().
      rewrite hmem hspxy hssign hsmag.
      do 4! (split; first by done).
      split.
      * move=> hm0; have hcz : mag0 = 0 \/ W64.to_uint idx0 <= mag0 by left; exact hm0.
        exact (hzero hcz).
      * move=> hm_pos; have hcd : 1 <= mag0 /\ mag0 < W64.to_uint idx0 by split; smt().
        exact (hdone hcd).
  seq 13 : (Glob.mem = m0 /\ s_sign = W64.of_int sign0 /\
            arr8_x spxy < P_256_val /\ val4 ry0 ry1 ry2 ry3 < P_256_val /\
            (mag0 = 0 => arr8_x spxy = 0 /\ val4 ry0 ry1 ry2 ry3 = 0) /\
            (1 <= mag0 =>
              ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (val4 ry0 ry1 ry2 ry3)) =
                P256.ec_mul (mag0 * exp 2 (12 * row)) P)).
  - wp; skip => &hr [# hmem hspxy hssign hsmag hz hd].
    rewrite /= hmem hssign /arr8_x !Array8.get_setE //=.
    case: (mag0 = 0) => [hm0 | hnz].
    + have [hv0x [hv0y [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]]]] := hz hm0.
      rewrite /val4_arr in hv0x; rewrite /val4_arr in hv0y.
      by rewrite hm0 hv0x hv0y; smt(P_256_gt1000).
    + have hm1 : 1 <= mag0 by smt().
      have [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]] := hd hm1.
      have hmc : 0 <= mag0 - 1 < 32 by smt().
      have [hxm [hym hec]] := htbl row (mag0 - 1) hrow hmc.
      move: hxm hym hec; rewrite /= -/ent_p => hxm hym hec.
      have [he0 _] := p256_booth_addr tbl row (mag0 - 1) 0 hptr hrow hmc _; first by done.
      have [he32 _] := p256_booth_addr tbl row (mag0 - 1) 32 hptr hrow hmc _; first by done.
      have hp32 : tbl + W64.of_int (row * 2048 + (mag0 - 1) * 64 + 32) = ent_p + W64.of_int 32
        by rewrite /ent_p; apply W64.to_uint_eq; rewrite he32 W64.to_uintD_small; rewrite W64.of_uintK W64_mod /W; smt().
      move: hym hec; rewrite hp32 => hym hec.
      have hvx : val4 srx{hr}.[0] srx{hr}.[1] srx{hr}.[2] srx{hr}.[3] = load4_val m0 ent_p
        by rewrite /load4_val /load4 /= hx0 hx1 hx2 hx3.
      have he32' : W64.to_uint (ent_p + W64.of_int 32) = W64.to_uint ent_p + 32
        by rewrite /ent_p he32 -(W64.addr0_s (tbl + W64.of_int (row * 2048 + (mag0 - 1) * 64))) he0; smt().
      have hvy : val4 sry{hr}.[0] sry{hr}.[1] sry{hr}.[2] sry{hr}.[3] = load4_val m0 (ent_p + W64.of_int 32)
        by rewrite /load4_val /load4 /= hy0 hy1 hy2 hy3 he32'.
      by rewrite hvx hvy; smt().
  wp; ecall (fp_neg_regs_hoare ry0 ry1 ry2 ry3); skip => &hr [# hmem hssign hx_lt hy_lt hm0 hm1].
  split; first by rewrite hy_lt.
  move=> _ [ny0 ny1 ny2 ny3] /= [[hny_lo hny_lt] hny_eq].
  rewrite /= hmem hssign /arr8_mont_valid /arr8_x /arr8_y !Array8.get_setE //=.
  have hsm : W64.of_int sign0 = W64.zero \/ W64.of_int sign0 = W64.one.
  - by case: hsign => ->; [left; done | right; apply W64.to_uint_eq; rewrite ?W64.of_uintK ?W64.to_uint1 W64_mod /W].
  have hnegm := neg_bit_mask (W64.of_int sign0) hsm.
  rewrite hnegm /=.
  case: hsign => -> /=.
  - rewrite /= ?invw_zero ?andw_onew_r ?andw_zero_r ?W64.orw0.
    split; first by smt().
    split; first by move=> hmz; exact (hm0 hmz).
    move=> hmpos; have hec := hm1 hmpos; rewrite /arr8_x in hec.
    have hon : P256.on_curve (ECAff (mont_to_fp (val4 spxy{hr}.[0] spxy{hr}.[1] spxy{hr}.[2] spxy{hr}.[3]))
                                    (mont_to_fp (val4 ry0{hr} ry1{hr} ry2{hr} ry3{hr})))
      by rewrite hec P256.ec_mul_on_curve.
    by split; [exact hec | exact hon].
  - have h1nz : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    rewrite h1nz /= ?invw_onew ?andw_zero_r ?andw_onew_r ?W64.or0w.
    split; first by smt().
    split.
    + move=> hmz; have [hx0 hy0] := hm0 hmz; rewrite /arr8_x in hx0; rewrite hx0; move: hny_eq; rewrite hy0 /=; smt(mod0z).
    + move=> hmpos; have hec := hm1 hmpos; rewrite /arr8_x in hec.
      have hy_neg : mont_to_fp (val4 ny0 ny1 ny2 ny3) = - mont_to_fp (val4 ry0{hr} ry1{hr} ry2{hr} ry3{hr})
        by rewrite hny_eq mont_to_fp_mod mont_to_fp_neg.
      rewrite hy_neg.
      have hec' : ECAff (mont_to_fp (val4 spxy{hr}.[0] spxy{hr}.[1] spxy{hr}.[2] spxy{hr}.[3]))
                        (- mont_to_fp (val4 ry0{hr} ry1{hr} ry2{hr} ry3{hr})) =
                  P256.ec_mul ((-mag0) * exp 2 (12 * row)) P.
      * rewrite (_ : (-mag0) * exp 2 (12 * row) = -(mag0 * exp 2 (12 * row))) 1:/# P256.ec_mul_neg -hec //=.
      have hon : P256.on_curve (ECAff (mont_to_fp (val4 spxy{hr}.[0] spxy{hr}.[1] spxy{hr}.[2] spxy{hr}.[3]))
                                      (- mont_to_fp (val4 ry0{hr} ry1{hr} ry2{hr} ry3{hr})))
        by rewrite hec' P256.ec_mul_on_curve.
      by split; [exact hec' | exact hon].
qed.

lemma booth_scan_row_ct_ll : islossless P256_point_ct.M.booth_scan_row_ct.
proof.
  proc; wp; call fp_neg_regs_ll; wp.
  while (1 <= W64.to_uint idx <= 33 /\ loop_c = (idx \ule W64.of_int 32)) (33 - W64.to_uint idx).
  - move=> z; wp; skip => &hr [# hlo hhi heq hcont hz].
    have hle : W64.to_uint idx{hr} <= 32 by move: hcont; rewrite heq W64.uleE W64.of_uintK W64_mod /W /=.
    have h1 : W64.to_uint (idx{hr} + W64.of_int 1) = W64.to_uint idx{hr} + 1
      by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
    by rewrite /= h1; smt().
  wp; skip => &hr _ /=.
  by move=> idx0 loop_c0 [[hlo hhi] heq] hv; rewrite heq W64.uleE W64.of_uintK W64_mod /W /=; smt().
qed.

lemma booth_scan_row_ct_spec (m0 : global_mem_t) (spxy0 : W64.t Array8.t) (tbl : W64.t)
    (P : P256.pt) (row mag0 sign0 : int) :
  P256.on_curve P =>
  valid_p256_booth_tbl_for m0 tbl P =>
  0 <= row < 22 => 0 <= mag0 <= 32 => (sign0 = 0 \/ sign0 = 1) =>
  phoare [ P256_point_ct.M.booth_scan_row_ct :
    Glob.mem = m0 /\ spxy = spxy0 /\
    row_ptr = tbl + W64.of_int (row * 2048) /\
    mag = W64.of_int mag0 /\ sign = W64.of_int sign0 ==>
    Glob.mem = m0 /\
    arr8_mont_valid res.`1 /\
    (mag0 = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
    (1 <= mag0 =>
      ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
        P256.ec_mul ((if sign0 = 1 then -mag0 else mag0) * exp 2 (12 * row)) P /\
      P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1))))
  ] = 1%r.
proof.
  move=> hP htbl hrow hmag hsign.
  by conseq booth_scan_row_ct_ll (booth_scan_row_ct_hoare m0 spxy0 tbl P row mag0 sign0 hP htbl hrow hmag hsign).
qed.

end section P256_M2.

section P256_M3.

(* ============================================================================ *)
(* 1. Pure Helpers: Bit/Limb Shifts, Montgomery Conversion, Disjoint Stores     *)
(* ============================================================================ *)

local lemma w64_onew_neq0 : W64.onew <> W64.zero.
proof. by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0 W64_mod /W. qed.

local lemma w64_2_neq0 : W64.of_int 2 <> W64.zero.
proof. by rewrite W64.to_uint_eq W64.of_uintK W64.to_uint0 W64_mod /W. qed.

local lemma val4_zero : val4 W64.zero W64.zero W64.zero W64.zero = 0.
proof. by rewrite /val4 !W64.to_uint0. qed.

local lemma p256_exp2_5 : exp 2 5 = 32.
proof. by rewrite (_ : 5 = 4 + 1) // exprD_nneg // p256_exp2_4 p256_exp2_1. qed.

local lemma p256_exp2_11 : exp 2 11 = 2048.
proof. by rewrite (_ : 11 = 8 + 3) // exprD_nneg // p256_exp2_8 p256_exp2_3. qed.

local lemma p256_exp2_12 : exp 2 12 = 4096.
proof. by rewrite (_ : 12 = 6 + 6) // exprD_nneg // p256_exp2_6. qed.

local lemma p256_exp2_17 : exp 2 17 = 131072.
proof. by rewrite (_ : 17 = 12 + 5) // exprD_nneg // p256_exp2_12 p256_exp2_5. qed.

local lemma p256_exp2_63 : exp 2 63 = W %/ 2.
proof.
  have h : 2 * exp 2 63 = W.
  - by rewrite -p256_exp2_1 -exprD_nneg // (_ : 1 + 63 = 64) // p256_exp2_64.
  by rewrite -h mulrC mulzK.
qed.

local lemma p256_mod_mul (x a b : int) :
  0 < a => 0 < b => (x * b) %% (a * b) = (x %% a) * b.
proof.
  move=> ha hb.
  have {1}-> : x = (x %/ a) * a + x %% a by rewrite -divz_eq.
  have -> : ((x %/ a) * a + x %% a) * b = (x %% a) * b + (x %/ a) * (a * b) by ring.
  have ? := modz_cmp x a ha.
  by rewrite modzMDr modz_small; smt().
qed.

local lemma divz_exp2_add (x a b : int) :
  0 <= a => 0 <= b => (x %/ exp 2 a) %/ exp 2 b = x %/ exp 2 (a + b).
proof.
  move=> ha hb.
  have ha_pos := p256_exp2_pos a ha.
  have hb_pos := p256_exp2_pos b hb.
  by rewrite (Ring.IntID.exprD_nneg 2 a b ha hb) divz_mul 1:ltzW //.
qed.

local lemma w64_shrd_to_uint (lo hi : W64.t) (k : int) :
  0 < k < 64 =>
  W64.to_uint ((lo `>>` W8.of_int k) `|` (hi `<<` W8.of_int (64 - k))) =
  W64.to_uint lo %/ exp 2 k + (W64.to_uint hi %% exp 2 k) * exp 2 (64 - k).
proof.
  move=> [hk0 hk64].
  have hnk : 0 <= 64 - k < 64 by smt().
  have hk_bd : 0 <= k < 64 by smt().
  have hdisj : (lo `>>` W8.of_int k) `&` (hi `<<` W8.of_int (64 - k)) = W64.zero.
  - rewrite (W64.shr_shrw k lo hk_bd) (W64.shl_shlw (64 - k) hi hnk).
    by apply W64.shrw_shlw_disjoint; smt().
  have hkpos : 0 < exp 2 k by apply p256_exp2_pos; smt().
  have hnkpos : 0 < exp 2 (64 - k) by apply p256_exp2_pos; smt().
  have hexpW : exp 2 k * exp 2 (64 - k) = W.
  - by rewrite -exprD_nneg 1:/# 1:/# (_ : k + (64 - k) = 64) 1:/# p256_exp2_64.
  rewrite (W64.to_uint_orw_disjoint _ _ hdisj) (W64.shr_div_le lo k hk_bd).
  rewrite (W64.shl_shlw (64 - k) hi hnk) (W64.to_uint_shl hi (64 - k) _) 1:/#.
  by rewrite W64_mod -hexpW (p256_mod_mul _ _ _ hkpos hnkpos).
qed.

local lemma shr4_val (k0 k1 k2 k3 : W64.t) (s : int) :
  0 < s < 64 =>
  val4 ((k0 `>>` W8.of_int s) `|` (k1 `<<` W8.of_int (64 - s)))
       ((k1 `>>` W8.of_int s) `|` (k2 `<<` W8.of_int (64 - s)))
       ((k2 `>>` W8.of_int s) `|` (k3 `<<` W8.of_int (64 - s)))
       (k3 `>>` W8.of_int s) =
  val4 k0 k1 k2 k3 %/ exp 2 s.
proof.
  move=> hs.
  rewrite /val4 !w64_shrd_to_uint // W64.shr_div_le 1:/#.
  pose S := exp 2 s; pose T := exp 2 (64 - s).
  have hS : 0 < S by apply p256_exp2_pos; smt().
  have hT : 0 < T by apply p256_exp2_pos; smt().
  have hST : S * T = W by rewrite /S /T -exprD_nneg 1:/# 1:/# (_ : s + (64 - s) = 64) 1:/# p256_exp2_64.
  have hW2 : W2 = W * W by rewrite /W2 /W.
  have hW3 : W3 = W * W2 by rewrite /W3 /W2 /W.
  pose q0 := W64.to_uint k0 %/ S; pose r0 := W64.to_uint k0 %% S.
  pose q1 := W64.to_uint k1 %/ S; pose r1 := W64.to_uint k1 %% S.
  pose q2 := W64.to_uint k2 %/ S; pose r2 := W64.to_uint k2 %% S.
  pose q3 := W64.to_uint k3 %/ S; pose r3 := W64.to_uint k3 %% S.
  have hd0 : W64.to_uint k0 = q0 * S + r0 by rewrite /q0 /r0 -divz_eq; ring.
  have hd1 : W64.to_uint k1 = q1 * S + r1 by rewrite /q1 /r1 -divz_eq; ring.
  have hd2 : W64.to_uint k2 = q2 * S + r2 by rewrite /q2 /r2 -divz_eq; ring.
  have hd3 : W64.to_uint k3 = q3 * S + r3 by rewrite /q3 /r3 -divz_eq; ring.
  have hr0 : 0 <= r0 < S by apply modz_cmp; exact hS.
  pose V := (q0 + r1 * T) + W * (q1 + r2 * T) + W2 * (q2 + r3 * T) + W3 * q3.
  have hk_eq : (q0 * S + r0) + W * (q1 * S + r1) + W2 * (q2 * S + r2) + W3 * (q3 * S + r3) =
               V * S + r0.
  - by rewrite /V hW3 hW2 -hST; ring.
  by rewrite hd0 hd1 hd2 hd3 hk_eq divzMDl 1:/# (divz_small r0 S) 1:/#; ring.
qed.

local lemma shr4_5_val (k0 k1 k2 k3 : W64.t) :
  val4 ((k0 `>>` W8.of_int 5) `|` (k1 `<<` W8.of_int 59))
       ((k1 `>>` W8.of_int 5) `|` (k2 `<<` W8.of_int 59))
       ((k2 `>>` W8.of_int 5) `|` (k3 `<<` W8.of_int 59))
       (k3 `>>` W8.of_int 5) =
  val4 k0 k1 k2 k3 %/ exp 2 5.
proof.
  have h := shr4_val k0 k1 k2 k3 5 _; first by done.
  by rewrite /= -p256_exp2_5 in h.
qed.

local lemma shr4_12_val (k0 k1 k2 k3 : W64.t) :
  val4 ((k0 `>>` W8.of_int 12) `|` (k1 `<<` W8.of_int 52))
       ((k1 `>>` W8.of_int 12) `|` (k2 `<<` W8.of_int 52))
       ((k2 `>>` W8.of_int 12) `|` (k3 `<<` W8.of_int 52))
       (k3 `>>` W8.of_int 12) =
  val4 k0 k1 k2 k3 %/ 4096.
proof.
  have h := shr4_val k0 k1 k2 k3 12 _; first by done.
  by rewrite /= in h.
qed.

local lemma shl4_1_val5 (k0 k1 k2 k3 : W64.t) :
  let s0 = k0 `<<` W8.of_int 1 in
  let s1 = (k1 `<<` W8.of_int 1) `|` (k0 `>>` W8.of_int 63) in
  let s2 = (k2 `<<` W8.of_int 1) `|` (k1 `>>` W8.of_int 63) in
  let s3 = (k3 `<<` W8.of_int 1) `|` (k2 `>>` W8.of_int 63) in
  let s4 = k3 `>>` W8.of_int 63 in
  val5 s0 s1 s2 s3 s4 = 2 * val4 k0 k1 k2 k3 /\ W64.to_uint s4 <= 1.
proof.
  rewrite /=.
  have hexp63 : exp 2 63 * 2 = W by rewrite -p256_exp2_1 -exprD_nneg // p256_exp2_64.
  have h63pos : 0 < exp 2 63 by apply p256_exp2_pos; smt().
  have hs0 : W64.to_uint (k0 `<<` W8.of_int 1) = (W64.to_uint k0 %% exp 2 63) * 2.
  - rewrite (W64.shl_shlw 1 k0 _) 1:// (W64.to_uint_shl k0 1 _) 1:// p256_exp2_1 W64_mod -hexp63.
    by rewrite (p256_mod_mul _ _ 2 h63pos) //.
  have hs1 : W64.to_uint ((k1 `<<` W8.of_int 1) `|` (k0 `>>` W8.of_int 63)) =
             W64.to_uint k0 %/ exp 2 63 + (W64.to_uint k1 %% exp 2 63) * 2.
  - by rewrite W64.orwC (w64_shrd_to_uint k0 k1 63 _) 1:// p256_exp2_1.
  have hs2 : W64.to_uint ((k2 `<<` W8.of_int 1) `|` (k1 `>>` W8.of_int 63)) =
             W64.to_uint k1 %/ exp 2 63 + (W64.to_uint k2 %% exp 2 63) * 2.
  - by rewrite W64.orwC (w64_shrd_to_uint k1 k2 63 _) 1:// p256_exp2_1.
  have hs3 : W64.to_uint ((k3 `<<` W8.of_int 1) `|` (k2 `>>` W8.of_int 63)) =
             W64.to_uint k2 %/ exp 2 63 + (W64.to_uint k3 %% exp 2 63) * 2.
  - by rewrite W64.orwC (w64_shrd_to_uint k2 k3 63 _) 1:// p256_exp2_1.
  have hs4 : W64.to_uint (k3 `>>` W8.of_int 63) = W64.to_uint k3 %/ exp 2 63
    by rewrite W64.shr_div_le.
  have hk3_b := to_uint_bound k3.
  have hs4_le1 : W64.to_uint (k3 `>>` W8.of_int 63) <= 1.
  - by rewrite hs4 p256_exp2_63; rewrite /W in hk3_b; rewrite /W; smt().
  split; last by exact hs4_le1.
  rewrite /val5 /val4 hs0 hs1 hs2 hs3 hs4.
  pose q0 := W64.to_uint k0 %/ exp 2 63; pose r0 := W64.to_uint k0 %% exp 2 63.
  pose q1 := W64.to_uint k1 %/ exp 2 63; pose r1 := W64.to_uint k1 %% exp 2 63.
  pose q2 := W64.to_uint k2 %/ exp 2 63; pose r2 := W64.to_uint k2 %% exp 2 63.
  pose q3 := W64.to_uint k3 %/ exp 2 63; pose r3 := W64.to_uint k3 %% exp 2 63.
  have hd0 : W64.to_uint k0 = r0 + exp 2 63 * q0 by rewrite /r0 /q0 {1}(divz_eq (W64.to_uint k0) (exp 2 63)); ring.
  have hd1 : W64.to_uint k1 = r1 + exp 2 63 * q1 by rewrite /r1 /q1 {1}(divz_eq (W64.to_uint k1) (exp 2 63)); ring.
  have hd2 : W64.to_uint k2 = r2 + exp 2 63 * q2 by rewrite /r2 /q2 {1}(divz_eq (W64.to_uint k2) (exp 2 63)); ring.
  have hd3 : W64.to_uint k3 = r3 + exp 2 63 * q3 by rewrite /r3 /q3 {1}(divz_eq (W64.to_uint k3) (exp 2 63)); ring.
  rewrite hd0 hd1 hd2 hd3.
  have hW4 : W4 = W3 * W by rewrite /W4.
  have hW3 : W3 = W2 * W by rewrite /W3.
  have hW2 : W2 = W * W by rewrite /W2.
  rewrite hW4 hW3 hW2 -hexp63; ring.
qed.

local lemma shr5_12_val5 (s0 s1 s2 s3 s4 : W64.t) :
  W64.to_uint s4 <= 1 =>
  val5 ((s0 `>>` W8.of_int 12) `|` (s1 `<<` W8.of_int 52))
       ((s1 `>>` W8.of_int 12) `|` (s2 `<<` W8.of_int 52))
       ((s2 `>>` W8.of_int 12) `|` (s3 `<<` W8.of_int 52))
       ((s3 `>>` W8.of_int 12) `|` (s4 `<<` W8.of_int 52))
       (s4 `>>` W8.of_int 12) =
  val5 s0 s1 s2 s3 s4 %/ 4096 /\
  W64.to_uint (s4 `>>` W8.of_int 12) = 0.
proof.
  move=> hs4_le1.
  have hs4_nn := W64.to_uint_cmp s4.
  have hs4' : W64.to_uint (s4 `>>` W8.of_int 12) = 0.
  - by rewrite W64.shr_div_le 1:// p256_exp2_12 divz_small; smt().
  split; last by exact hs4'.
  have hw0 := w64_shrd_to_uint s0 s1 12 _; first by done.
  have hw1 := w64_shrd_to_uint s1 s2 12 _; first by done.
  have hw2 := w64_shrd_to_uint s2 s3 12 _; first by done.
  have hw3 := w64_shrd_to_uint s3 s4 12 _; first by done.
  rewrite /= in hw0; rewrite /= in hw1; rewrite /= in hw2; rewrite /= in hw3.
  have hr4 : W64.to_uint s4 %% 4096 = W64.to_uint s4 by rewrite modz_small; smt().
  rewrite /val5 /val4 hw0 hw1 hw2 hw3 hs4' hr4 /=.
  pose T := 4503599627370496.
  have hT : 4096 * T = W by rewrite /T /W.
  pose q0 := W64.to_uint s0 %/ 4096; pose r0 := W64.to_uint s0 %% 4096.
  pose q1 := W64.to_uint s1 %/ 4096; pose r1 := W64.to_uint s1 %% 4096.
  pose q2 := W64.to_uint s2 %/ 4096; pose r2 := W64.to_uint s2 %% 4096.
  pose q3 := W64.to_uint s3 %/ 4096; pose r3 := W64.to_uint s3 %% 4096.
  have hd0 : W64.to_uint s0 = q0 * 4096 + r0 by rewrite /q0 /r0 {1}(divz_eq (W64.to_uint s0) 4096); ring.
  have hd1 : W64.to_uint s1 = q1 * 4096 + r1 by rewrite /q1 /r1 {1}(divz_eq (W64.to_uint s1) 4096); ring.
  have hd2 : W64.to_uint s2 = q2 * 4096 + r2 by rewrite /q2 /r2 {1}(divz_eq (W64.to_uint s2) 4096); ring.
  have hd3 : W64.to_uint s3 = q3 * 4096 + r3 by rewrite /q3 /r3 {1}(divz_eq (W64.to_uint s3) 4096); ring.
  pose V := (q0 + r1 * T) + W * (q1 + r2 * T) + W2 * (q2 + r3 * T) + W3 * (q3 + W64.to_uint s4 * T).
  have hW4 : W4 = W3 * W by rewrite /W4.
  have hW3 : W3 = W2 * W by rewrite /W3.
  have hW2 : W2 = W * W by rewrite /W2.
  have heq : (q0 * 4096 + r0) + W * (q1 * 4096 + r1) + W2 * (q2 * 4096 + r2) + W3 * (q3 * 4096 + r3) + W4 * W64.to_uint s4 =
             V * 4096 + r0.
  - by rewrite /V hW4 hW3 hW2 -hT; ring.
  have hr0 : 0 <= r0 < 4096 by apply modz_cmp; smt().
  by rewrite hd0 hd1 hd2 hd3 heq divzMDl 1:/# (divz_small r0 4096) 1:/#; ring.
qed.

local lemma val4_mod128 (s0 s1 s2 s3 : W64.t) :
  W64.to_uint s0 %% 128 = val4 s0 s1 s2 s3 %% 128.
proof.
  rewrite /val4 /W3 /W2 (_ : W = (W %/ 128) * 128) 1:/# /#.
qed.

local lemma val5_mod128 (s0 s1 s2 s3 s4 : W64.t) :
  W64.to_uint s0 %% 128 = val5 s0 s1 s2 s3 s4 %% 128.
proof.
  rewrite /val5 /val4 /W4 /W3 /W2 (_ : W = (W %/ 128) * 128) 1:/# /#.
qed.

local lemma or4_eq0_iff (a0 a1 a2 a3 : W64.t) :
  ((a0 `|` a1 `|` a2 `|` a3) = W64.zero) <=> (val4 a0 a1 a2 a3 = 0).
proof. by rewrite or4_zero -val4_eq0. qed.

local lemma row_shl11 (row : W64.t) :
  0 <= W64.to_uint row < 22 =>
  W64.to_uint (row `<<` W8.of_int 11) = W64.to_uint row * 2048 /\
  (row `<<` W8.of_int 11) = W64.of_int (W64.to_uint row * 2048).
proof.
  move=> [hr0 hr22].
  have hltW : 0 <= W64.to_uint row * 2048 < W by rewrite /W; smt().
  have hsh : W64.to_uint (row `<<` W8.of_int 11) = W64.to_uint row * 2048.
  - by rewrite (W64.shl_shlw 11 row _) 1:// W64.to_uint_shl 1:// p256_exp2_11 W64_mod modz_small.
  split; first by exact hsh.
  by apply W64.to_uint_eq; rewrite hsh W64.of_uintK W64_mod modz_small.
qed.

local lemma fp_red_step_mod (vi vj qi wi z : int) :
  0 <= vi < P_256_val => 0 <= qi < W => 0 < wi =>
  W * vj = vi + qi * P_256_val =>
  (wi * vi) %% P_256_val = z %% P_256_val =>
  0 <= vj < P_256_val /\ ((wi * W) * vj) %% P_256_val = z %% P_256_val.
proof.
  move=> [hvi0 hviP] [hqi0 hqiW] hwi heq hmod.
  have hnn : 0 <= W * vj by rewrite heq; smt(P_256_gt1000).
  have hdiff : W * (P_256_val - vj) = P_256_val - vi + (W - 1 - qi) * P_256_val.
  - have -> : W * (P_256_val - vj) = W * P_256_val - W * vj by ring.
    by rewrite heq; ring.
  have hdiff_pos : 0 < W * (P_256_val - vj) by rewrite hdiff; smt(P_256_gt1000).
  split; first by rewrite /W in hnn; rewrite /W in hdiff_pos; smt().
  have -> : (wi * W) * vj = wi * vi + (wi * qi) * P_256_val by rewrite -mulrA heq; ring.
  by rewrite modzMDr hmod.
qed.

local lemma fp_red_final_eq (v z : int) :
  (W4 * v) %% P_256_val = z %% P_256_val =>
  v %% P_256_val = (z * R_INV_P256_val) %% P_256_val.
proof.
  move=> hmod.
  have -> : v %% P_256_val = (v * 1) %% P_256_val by rewrite mulr1.
  rewrite -p256_r_inv_spec modzMmr.
  have -> : v * (W4 * R_INV_P256_val) = (W4 * v) * R_INV_P256_val by ring.
  by rewrite -modzMml hmod modzMml.
qed.

local lemma proj_mont_to_aff_mul_inv (acc : W64.t Array12.t) (z_std z_inv rx ry : int) :
  arr12_mont_valid acc =>
  valid_proj (arr12_mont_proj acc) =>
  0 <= z_std < P_256_val =>
  z_std = (arr12_z acc * R_INV_P256_val) %% P_256_val =>
  0 <= z_inv < P_256_val =>
  (z_std = 0 => z_inv = 0) =>
  (z_std <> 0 => (z_inv * z_std) %% P_256_val = 1) =>
  0 <= rx < P_256_val =>
  rx = (arr12_x acc * z_inv * R_INV_P256_val) %% P_256_val =>
  0 <= ry < P_256_val =>
  ry = (arr12_y acc * z_inv * R_INV_P256_val) %% P_256_val =>
  rx = p256_pt_x_int (proj_to_pt (arr12_mont_proj acc)) /\
  ry = p256_pt_y_int (proj_to_pt (arr12_mont_proj acc)).
proof.
  move=> hvalid hproj hz_b hz_eq hzi_b hzi0 hzinz hrx_b hrx_eq hry_b hry_eq.
  have hz_fp : P256.Fp.inzmod z_std = mont_to_fp (arr12_z acc)
    by rewrite hz_eq -/mont_to_fp mont_to_fp_from_mont.
  case: (mont_to_fp (arr12_z acc) = P256.Fp.zero) => [hz_zero | hz_nz].
  - have hz_mod0 : z_std %% P_256_val = 0 by rewrite -P256.Fp.inzmodK hz_fp hz_zero P256.Fp.zeroE.
    have hz_is0 : z_std = 0 by move: hz_mod0; rewrite modz_small; smt(P_256_gt1000).
    have hzi_is0 := hzi0 hz_is0.
    have hrx0 : rx = 0 by rewrite hrx_eq hzi_is0 /=; smt(mod0z).
    have hry0 : ry = 0 by rewrite hry_eq hzi_is0 /=; smt(mod0z).
    by move: hproj; rewrite /proj_to_pt /arr12_mont_proj /= hz_zero /= hrx0 hry0.
  - have hz_st_nz : z_std <> 0 by apply/negP => h0; move: hz_nz; rewrite -hz_fp h0 p256_inzmod0.
    have hinv_mod := hzinz hz_st_nz.
    have hinv_fp : P256.Fp.inzmod z_inv * mont_to_fp (arr12_z acc) = P256.Fp.one.
    + rewrite -hz_fp -P256.Fp.inzmodM.
      by rewrite -P256_curve.inzmod_mod hinv_mod p256_inzmod1.
    have hinv_eq : P256.Fp.inzmod z_inv = P256.Fp.inv (mont_to_fp (arr12_z acc)).
    + apply (P256.Fp.ZModpField.mulIf (mont_to_fp (arr12_z acc)) hz_nz).
      by rewrite hinv_fp (P256.Fp.ZModpField.mulVf _ hz_nz).
    have hrx_fp : P256.Fp.inzmod rx = mont_to_fp (arr12_x acc) / mont_to_fp (arr12_z acc).
    + rewrite hrx_eq P256_curve.inzmod_mod.
      have -> : arr12_x acc * z_inv * R_INV_P256_val = (arr12_x acc * R_INV_P256_val) * z_inv by ring.
      by rewrite P256.Fp.inzmodM -/(mont_to_fp (arr12_x acc)) hinv_eq.
    have hry_fp : P256.Fp.inzmod ry = mont_to_fp (arr12_y acc) / mont_to_fp (arr12_z acc).
    + rewrite hry_eq P256_curve.inzmod_mod.
      have -> : arr12_y acc * z_inv * R_INV_P256_val = (arr12_y acc * R_INV_P256_val) * z_inv by ring.
      by rewrite P256.Fp.inzmodM -/(mont_to_fp (arr12_y acc)) hinv_eq.
    rewrite /proj_to_pt /arr12_mont_proj /= ifF; first exact hz_nz.
    by rewrite /= -hrx_fp -hry_fp !P256.Fp.inzmodK !modz_small; smt(P_256_gt1000).
qed.

local lemma store8_disjoint32_spec (m : global_mem_t) (px py : W64.t)
    (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  valid_ptr32 px => valid_ptr32 py => disjoint32 px py =>
  let m1 = store4 m px a0 a1 a2 a3 in
  let m2 = store4 m1 py b0 b1 b2 b3 in
  load4_val m2 px = val4 a0 a1 a2 a3 /\
  load4_val m2 py = val4 b0 b1 b2 b3 /\
  (forall j, !(W64.to_uint px <= j < W64.to_uint px + 32) =>
             !(W64.to_uint py <= j < W64.to_uint py + 32) =>
             m2.[j] = m.[j]).
proof.
  move=> hpx hpy hdisj /=; split; [| split].
  - have hfr : forall k, 0 <= k <= 24 =>
      loadW64 (store4 (store4 m px a0 a1 a2 a3) py b0 b1 b2 b3) (W64.to_uint px + k) =
      loadW64 (store4 m px a0 a1 a2 a3) (W64.to_uint px + k).
    + move=> k hk; rewrite {1}/store4.
      do 4! (rewrite store_load64_neq; first by rewrite /disjoint32 in hdisj; smt()).
      by done.
    have hl : load4 (store4 (store4 m px a0 a1 a2 a3) py b0 b1 b2 b3) px = (a0, a1, a2, a3).
    + rewrite /load4 (hfr 8 _) // (hfr 16 _) // (hfr 24 _) //.
      have -> : loadW64 (store4 (store4 m px a0 a1 a2 a3) py b0 b1 b2 b3) (W64.to_uint px) =
                loadW64 (store4 m px a0 a1 a2 a3) (W64.to_uint px).
      * by rewrite -{1}(addz0 (W64.to_uint px)) (hfr 0 _) // addz0.
      by rewrite -(store4_load4 m px a0 a1 a2 a3) /load4.
    by rewrite /load4_val hl.
  - by rewrite store4_val.
  - move=> j hjx hjy.
    by rewrite (store4_frame (store4 m px a0 a1 a2 a3) py b0 b1 b2 b3 j hjy)
               (store4_frame m px a0 a1 a2 a3 j hjx).
qed.

(* ============================================================================ *)
(* 2. Call-Site Precondition-Bundled Hoare Wrappers                             *)
(* ============================================================================ *)

local lemma booth_scan_row_ct_call (m0 : global_mem_t) (spxy0 : W64.t Array8.t) (tbl : W64.t)
    (P : P256.pt) (row_i : int) (mag_w sign_w : W64.t) :
  hoare [ P256_point_ct.M.booth_scan_row_ct :
    Glob.mem = m0 /\ spxy = spxy0 /\
    row_ptr = tbl + W64.of_int (row_i * 2048) /\
    mag = mag_w /\ sign = sign_w /\
    P256.on_curve P /\ valid_p256_booth_tbl_for m0 tbl P /\
    0 <= row_i < 22 /\ 0 <= W64.to_uint mag_w <= 32 /\
    (W64.to_uint sign_w = 0 \/ W64.to_uint sign_w = 1) ==>
    Glob.mem = m0 /\
    arr8_mont_valid res.`1 /\
    (W64.to_uint mag_w = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
    (1 <= W64.to_uint mag_w =>
      ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
        P256.ec_mul ((if W64.to_uint sign_w = 1 then -(W64.to_uint mag_w) else W64.to_uint mag_w) * exp 2 (12 * row_i)) P /\
      P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1))))
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hm [hspxy [hrow_ptr [hmag [hsign [hP [htbl [hrow [hmag_b hsign_b]]]]]]]]].
  have h1 : Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      arr8_mont_valid res.`1 /\
      (W64.to_uint mag_w = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
      (1 <= W64.to_uint mag_w =>
        ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
          P256.ec_mul ((if W64.to_uint sign_w = 1 then -(W64.to_uint mag_w) else W64.to_uint mag_w) * exp 2 (12 * row_i)) P /\
        P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1))))] = 1%r.
  - by byphoare (booth_scan_row_ct_spec m0 spxy0 tbl P row_i (W64.to_uint mag_w) (W64.to_uint sign_w) hP htbl hrow hmag_b hsign_b) => //=;
      rewrite hm hspxy hrow_ptr hmag hsign !W64.to_uintK.
  have hle : Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m : true] <= 1%r
    by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        arr8_mont_valid res.`1 /\
        (W64.to_uint mag_w = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
        (1 <= W64.to_uint mag_w =>
          ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
            P256.ec_mul ((if W64.to_uint sign_w = 1 then -(W64.to_uint mag_w) else W64.to_uint mag_w) * exp 2 (12 * row_i)) P /\
          P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)))))]
    by rewrite Pr[mu_ge0].
  have hnot :
    Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        arr8_mont_valid res.`1 /\
        (W64.to_uint mag_w = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
        (1 <= W64.to_uint mag_w =>
          ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
            P256.ec_mul ((if W64.to_uint sign_w = 1 then -(W64.to_uint mag_w) else W64.to_uint mag_w) * exp 2 (12 * row_i)) P /\
          P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)))))] =
    Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m : true] -
    Pr[P256_point_ct.M.booth_scan_row_ct(spxy{m}, row_ptr{m}, mag{m}, sign{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      arr8_mont_valid res.`1 /\
      (W64.to_uint mag_w = 0 => arr8_x res.`1 = 0 /\ arr8_y res.`1 = 0) /\
      (1 <= W64.to_uint mag_w =>
        ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1)) =
          P256.ec_mul ((if W64.to_uint sign_w = 1 then -(W64.to_uint mag_w) else W64.to_uint mag_w) * exp 2 (12 * row_i)) P /\
        P256.on_curve (ECAff (mont_to_fp (arr8_x res.`1)) (mont_to_fp (arr8_y res.`1))))]
    by rewrite Pr[mu_not].
  smt().
qed.


local lemma p256_cselect_proj12_call (acc0 nxt0 : W64.t Array12.t) (m0 : W64.t) :
  hoare [ P256_point_ct.M.p256_cselect_proj12 :
    acc = acc0 /\ nxt = nxt0 /\ mask = m0 /\ (m0 = W64.zero \/ m0 = W64.onew) ==>
    res = (if m0 = W64.zero then acc0 else nxt0)
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha [hn [hm hor]]].
  have h1 : Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m :
      res = (if m0 = W64.zero then acc0 else nxt0)] = 1%r
    by byphoare (p256_cselect_proj12_spec acc0 nxt0 m0 hor) => //; rewrite ha hn hm.
  have hle : Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m : true] <= 1%r
    by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m :
      !(res = (if m0 = W64.zero then acc0 else nxt0))]
    by rewrite Pr[mu_ge0].
  have hnot :
    Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m :
      !(res = (if m0 = W64.zero then acc0 else nxt0))] =
    Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m : true] -
    Pr[P256_point_ct.M.p256_cselect_proj12(acc{m}, nxt{m}, mask{m}) @ &m :
      res = (if m0 = W64.zero then acc0 else nxt0)]
    by rewrite Pr[mu_not].
  smt().
qed.


local lemma safegcd62_modinv_ct_fp_call (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  hoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 4611686018427387903 /\ msf = msf0 /\
    val4_arr sx0 < P_256_val /\
    pm0.[0] = W64.of_int 4611686018427387903 /\
    pm0.[1] = W64.of_int 17179869183 /\
    pm0.[2] = W64.zero /\
    pm0.[3] = W64.of_int 4611685743549481024 /\
    pm0.[4] = W64.of_int 255 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hsx [hpm [hinv [hmsf [hlt [hp0 [hp1 [hp2 [hp3 hp4]]]]]]]]].
  have h1 : Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
      (let a_c = val4_arr sx0 in
        (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
        (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))] = 1%r
    by byphoare (safegcd62_modinv_ct_fp_spec sx0 pm0 msf0 hlt hp0 hp1 hp2 hp3 hp4) => //; rewrite hsx hpm hinv hmsf.
  have hle : Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m : true] <= 1%r
    by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      !(0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
        (let a_c = val4_arr sx0 in
          (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
          (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1)))]
    by rewrite Pr[mu_ge0].
  have hnot :
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      !(0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
        (let a_c = val4_arr sx0 in
          (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
          (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1)))] =
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m : true] -
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256_val /\
      (let a_c = val4_arr sx0 in
        (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
        (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% P_256_val = 1))]
    by rewrite Pr[mu_not].
  smt().
qed.


local lemma safegcd62_modinv_ct_fn_call (sx0 : W64.t Array4.t) (pm0 : W64.t Array5.t) (msf0 : W64.t) :
  hoare [ P256_point_ct.M.safegcd62_modinv_ct :
    sx = sx0 /\ pmod = pm0 /\ m_inv62 = W64.of_int 3687945983376704433 /\ msf = msf0 /\
    val4_arr sx0 < N_256_val /\
    pm0.[0] = W64.of_int 3727233105432618321 /\
    pm0.[1] = W64.of_int 3718823987352861203 /\
    pm0.[2] = W64.of_int 4611686018427387899 /\
    pm0.[3] = W64.of_int 4611685743549481023 /\
    pm0.[4] = W64.of_int 255 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
    (let a_c = val4_arr sx0 in
      (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
      (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hsx [hpm [hinv [hmsf [hlt [hp0 [hp1 [hp2 [hp3 hp4]]]]]]]]].
  have h1 : Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
      (let a_c = val4_arr sx0 in
        (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
        (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))] = 1%r
    by byphoare (safegcd62_modinv_ct_fn_spec sx0 pm0 msf0 hlt hp0 hp1 hp2 hp3 hp4) => //; rewrite hsx hpm hinv hmsf.
  have hle : Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m : true] <= 1%r
    by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      !(0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
        (let a_c = val4_arr sx0 in
          (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
          (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1)))]
    by rewrite Pr[mu_ge0].
  have hnot :
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      !(0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
        (let a_c = val4_arr sx0 in
          (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
          (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1)))] =
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m : true] -
    Pr[P256_point_ct.M.safegcd62_modinv_ct(sx{m}, pmod{m}, m_inv62{m}, msf{m}) @ &m :
      0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256_val /\
      (let a_c = val4_arr sx0 in
        (a_c = 0 => val4 res.`1 res.`2 res.`3 res.`4 = 0) /\
        (a_c <> 0 => (val4 res.`1 res.`2 res.`3 res.`4 * a_c) %% N_256_val = 1))]
    by rewrite Pr[mu_not].
  smt().
qed.


local lemma fp_sub_p_if_ge_ll : islossless P256_point_ct.M.fp_sub_p_if_ge.
proof. by proc; inline *; islossless. qed.

local lemma fp_red_step_ll : islossless P256_point_ct.M.fp_red_step.
proof. by proc; inline *; islossless. qed.

local lemma fn_sub_n_if_ge_ll : islossless P256_point_ct.M.fn_sub_n_if_ge.
proof. by proc; inline *; islossless. qed.

(* ============================================================================ *)
(* 3. scalar_mul_base_ct_core                                                   *)
(* ============================================================================ *)

lemma scalar_mul_base_ct_core_hoare (m0 : global_mem_t) (sk0 : W64.t Array4.t) (tbl : W64.t)
    (P : P256.pt) (msf0 : W64.t) :
  P256.on_curve P =>
  valid_p256_booth_tbl_for m0 tbl P =>
  hoare [ P256_point_ct.M.scalar_mul_base_ct_core :
    Glob.mem = m0 /\ sk_in = sk0 /\ g_ct_table = tbl /\ msf = msf0 ==>
    Glob.mem = m0 /\
    0 <= arr8_x res.`1 < P_256_val /\
    0 <= arr8_y res.`1 < P_256_val /\
    arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
    arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P)
  ].
proof.
  move=> hP htbl; proc.
  pose k_val := val4_arr sk0.
  have hk_bnd : 0 <= k_val < W4 by rewrite /k_val; exact val4_arr_bounds.
  seq 53 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
            val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 5 /\
            row_ptr = tbl + W64.of_int (0 * 2048) /\
            (W64.to_uint sign = 0 \/ W64.to_uint sign = 1) /\
            0 <= W64.to_uint mag <= 32 /\
            (if W64.to_uint sign = 1 then -(W64.to_uint mag) else W64.to_uint mag) =
              booth6_val ((k_val %/ exp 2 5) %% 128) /\
            ((mag = W64.zero) <=> (booth6_val ((k_val %/ exp 2 5) %% 128) = 0))).
  - wp; skip => &hr [-> [-> [-> _]]].
    rewrite /= arr4_set4_val -/k_val.
    have hshr5' := shr4_5_val sk0.[0] sk0.[1] sk0.[2] sk0.[3].
    have hmod := val4_mod128 ((sk0.[0] `>>` W8.of_int 5) `|` (sk0.[1] `<<` W8.of_int 59))
                             ((sk0.[1] `>>` W8.of_int 5) `|` (sk0.[2] `<<` W8.of_int 59))
                             ((sk0.[2] `>>` W8.of_int 5) `|` (sk0.[3] `<<` W8.of_int 59))
                             (sk0.[3] `>>` W8.of_int 5).
    have hdec := booth6_word_decode ((sk0.[0] `>>` W8.of_int 5) `|` (sk0.[1] `<<` W8.of_int 59)).
    move: hdec; rewrite /= hmod hshr5' => -[hs [hm [hv heq0]]].
    have hk_v : val4 sk0.[0] sk0.[1] sk0.[2] sk0.[3] = k_val by rewrite /k_val /val4_arr.
    pose sg := (((sk0.[0] `>>` W8.of_int 5) `|` (sk0.[1] `<<` W8.of_int 59)) `&` W64.of_int 127 `>>` W8.of_int 6) `&` W64.one.
    have hs' : W64.to_uint sg = 0 \/ W64.to_uint sg = 1.
    + by move: hs; rewrite -/sg; case=> ->; [left; rewrite W64.to_uint0 | right; rewrite W64.to_uint1].
    have hs1 : (W64.to_uint sg = 1) = (sg = W64.one).
    + by rewrite eq_iff; split => [h | ->]; [apply W64.to_uint_eq; rewrite h W64.to_uint1 | rewrite W64.to_uint1].
    rewrite hk_v !p256_exp2_5 -/sg hs1.
    move: hm hs' hv heq0; rewrite -/sg hk_v !p256_exp2_5 => hm hs' -> ->.
    by rewrite -hs1 hs' hm.
  seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 5 /\
           arr8_mont_valid spxy /\
           (booth6_val ((k_val %/ exp 2 5) %% 128) <> 0 =>
             ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
               P256.ec_mul (booth6_val ((k_val %/ exp 2 5) %% 128) * exp 2 0) P /\
             P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy))))).
  - ecall (booth_scan_row_ct_call Glob.mem spxy s_tbl P 0 mag sign); skip => &hr [# hmem htbl_s hsk hs4 hrptr hs hm0 hm32 hv heq0].
    split; first by rewrite hmem htbl_s hrptr hP htbl hs hm0 hm32 /=.
    move=> _ [spxy1 msf1] [hm1 [hval1 [hz1 hnz1]]].
    rewrite /= hmem htbl_s hsk hs4 p256_exp2_5 hval1 //= => hbnz.
    have hmpos : 1 <= W64.to_uint mag{hr}.
    + have : W64.to_uint mag{hr} <> 0 by apply/negP => h0; apply hbnz; rewrite -p256_exp2_5 -heq0; apply W64.to_uint_eq; rewrite h0 W64.to_uint0.
      smt().
    have [hec hon] := hnz1 hmpos; rewrite hv p256_exp2_5 /= in hec.
    by rewrite hec; move: hon; rewrite /=.
  seq 91 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
            1 <= W64.to_uint s_row <= 21 /\ row = s_row /\
            loop_c = (row \ult W64.of_int 21) /\
            val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
            arr12_mont_valid acc /\
            valid_proj (arr12_mont_proj acc) /\
            proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P).
  - wp; skip => &hr [# hmem htbl_s hsk hs4 hval_s hspxy_nz].
    simplify.
    rewrite hmem htbl_s hsk.
    have hshr12 := shr4_12_val s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr}.
    have hshr12' : val4 ((s_s0{hr} `>>` W8.of_int 12) `|` (s_s1{hr} `<<` W8.of_int 52))
                        ((s_s1{hr} `>>` W8.of_int 12) `|` (s_s2{hr} `<<` W8.of_int 52))
                        ((s_s2{hr} `>>` W8.of_int 12) `|` (s_s3{hr} `<<` W8.of_int 52))
                        (s_s3{hr} `>>` W8.of_int 12) = k_val %/ exp 2 17.
    + by rewrite hshr12 hs4 -p256_exp2_12 (divz_exp2_add k_val 5 12 _ _) // (_ : 5 + 12 = 17) //.
    rewrite hshr12' p256_exp2_17.
    do ! (split; first by done).
    have hmod := val4_mod128 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr}.
    have hdec := booth6_word_decode s_s0{hr}.
    move: hdec; rewrite /= hmod hs4 => -[_ [_ [_ heq0]]].
    pose mag_w := (((s_s0{hr} `&` W64.of_int 127) `^` (- (((s_s0{hr} `&` W64.of_int 127) `>>` W8.of_int 6) `&` W64.one))) `&` W64.of_int 127) + W64.one `>>` W8.one.
    have hnz_eq := nz_mask_neg mag_w.
    rewrite -/mag_w hnz_eq.
    have hp1_1 : p256_p1_sum_upto k_val 1 = booth6_val ((k_val %/ exp 2 5) %% 128) * exp 2 0.
    + by rewrite /p256_p1_sum_upto (_ : 1 = 0 + 1) // BIA.big_int_recr //= BIA.big_geq //.
    rewrite hp1_1.
    case: (mag_w = W64.zero) => [hmz | hmnz].
    + have hb0 : booth6_val ((k_val %/ exp 2 5) %% 128) = 0 by rewrite -heq0 -/mag_w hmz.
      rewrite hb0 invw_zero !andw_zero_r !andw_onew_r !W64.or0w /=.
      have hrm_lt : P256_R_MONT_val < P_256_val by rewrite /P256_R_MONT_val /P_256_val.
      have hacc_v : arr12_mont_valid
        (acc{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                .[4 <- W64.one].[5 <- W64.of_int 18446744069414584320]
                .[6 <- W64.of_int 18446744073709551615].[7 <- W64.of_int 4294967294]
                .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero]).
      * by rewrite /arr12_mont_valid /arr12_x /arr12_y /arr12_z !Array12.get_setE //= !val4_zero p256_r_mont_val4; smt(P_256_gt1000).
      split; first by exact hacc_v.
      rewrite /valid_proj /proj_to_pt /arr12_mont_proj /arr12_x /arr12_y /arr12_z !Array12.get_setE //= !val4_zero p256_r_mont_val4.
      by rewrite mont_to_fp_0 mont_to_fp_R /= P256.Fp.ZModpField.oner_neq0 P256.ec_mul_0.
    + have hbnz : booth6_val ((k_val %/ exp 2 5) %% 128) <> 0 by rewrite -heq0 -/mag_w hmnz.
      have [hvx hvy] := hspxy_nz hbnz.
      rewrite p256_exp2_5 /= in hvx; rewrite /= in hvy.
      rewrite /= invw_onew !andw_zero_r !W64.orw0.
      have hrm_lt : P256_R_MONT_val < P_256_val by rewrite /P256_R_MONT_val /P_256_val.
      have [hx_lt hy_lt] : arr8_x spxy{hr} < P_256_val /\ arr8_y spxy{hr} < P_256_val by smt().
      rewrite /arr8_x in hx_lt; rewrite /arr8_y in hy_lt.
      have hacc_v : arr12_mont_valid
        (acc{hr}.[0 <- spxy{hr}.[0]].[1 <- spxy{hr}.[1]].[2 <- spxy{hr}.[2]].[3 <- spxy{hr}.[3]]
                .[4 <- spxy{hr}.[4]].[5 <- spxy{hr}.[5]].[6 <- spxy{hr}.[6]].[7 <- spxy{hr}.[7]]
                .[8 <- W64.one].[9 <- W64.of_int 18446744069414584320]
                .[10 <- W64.of_int 18446744073709551615].[11 <- W64.of_int 4294967294]).
      * by rewrite /arr12_mont_valid /arr12_x /arr12_y /arr12_z !Array12.get_setE //= p256_r_mont_val4; smt().
      split; first by exact hacc_v.
      rewrite /valid_proj /proj_to_pt /arr12_mont_proj /arr12_x /arr12_y /arr12_z !Array12.get_setE //= p256_r_mont_val4.
      rewrite mont_to_fp_R /= !ifF; 1,2: by exact P256.Fp.ZModpField.oner_neq0.
      by rewrite /= !divr1; move: hvx hvy; rewrite /arr8_x /arr8_y => -> ->.
  (* Pass 1 while loop *)
  seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           1 <= W64.to_uint s_row <= 21 /\ row = s_row /\
           loop_c = (row \ult W64.of_int 21) /\
           val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
           arr12_mont_valid acc /\
           valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P /\
           !loop_c).
  - while (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           1 <= W64.to_uint s_row <= 21 /\ row = s_row /\
           loop_c = (row \ult W64.of_int 21) /\
           val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
           arr12_mont_valid acc /\
           valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P).
    + seq 21 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
                1 <= W64.to_uint s_row < 21 /\
                val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
                arr12_mont_valid acc /\
                valid_proj (arr12_mont_proj acc) /\
                proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P /\
                row_ptr = tbl + W64.of_int (W64.to_uint s_row * 2048) /\
                (W64.to_uint sign = 0 \/ W64.to_uint sign = 1) /\
                0 <= W64.to_uint mag <= 32 /\
                (if W64.to_uint sign = 1 then -(W64.to_uint mag) else W64.to_uint mag) =
                  booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) /\
                ((mag = W64.zero) <=> (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) = 0))).
      * wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_hi hreq hloop hs4 hacc hv hpt hcont].
        have hr_lt21 : W64.to_uint s_row{hr} < 21 by move: hcont; rewrite hloop hreq W64.ultE W64.of_uintK W64_mod /W /=.
        simplify; rewrite !protect_64E hmem htbl_s hsk hs4 hacc hv hpt.
        have [hsh hsh_w] := row_shl11 s_row{hr} _; first by smt().
        have hmod := val4_mod128 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr}.
        have hdec := booth6_word_decode s_s0{hr}.
        move: hdec; rewrite /= hmod hs4 => -[hs [hm [hv' heq0]]].
        rewrite hsh_w.
        pose sg := ((s_s0{hr} `&` W64.of_int 127) `>>` W8.of_int 6) `&` W64.one.
        have hs' : W64.to_uint sg = 0 \/ W64.to_uint sg = 1
          by move: hs; rewrite -/sg; case=> ->; [left; rewrite W64.to_uint0 | right; rewrite W64.to_uint1].
        have hs1 : (W64.to_uint sg = 1) = (sg = W64.one)
          by rewrite eq_iff; split => [h | ->]; [apply W64.to_uint_eq; rewrite h W64.to_uint1 | rewrite W64.to_uint1].
        rewrite -/sg hs1.
        have hs'' : W64.to_uint sg = 0 \/ sg = W64.one by move: hs'; rewrite hs1.
        move: hm hv' heq0; rewrite -/sg => hm' -> ->.
        by rewrite hs'' hm' hr_lo hr_lt21.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               1 <= W64.to_uint s_row < 21 /\
               val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
               arr12_mont_valid acc /\
               valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P /\
               arr8_mont_valid spxy /\
               (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) <> 0 =>
                 ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                   P256.ec_mul (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                 P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy))))).
      * ecall (booth_scan_row_ct_call Glob.mem spxy s_tbl P (W64.to_uint s_row) mag sign); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hrptr hs hm0 hm32 hv' heq0].
        split; first by rewrite hmem htbl_s hrptr hP htbl hs hm0 hm32 /=; smt().
        move=> _ [spxy1 msf1] [hm1 [hval1 [hz1 hnz1]]].
        rewrite /= hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hval1 //= => hbnz.
        have hmpos : 1 <= W64.to_uint mag{hr}.
        + have : W64.to_uint mag{hr} <> 0 by apply/negP => h0; apply hbnz; rewrite -heq0; apply W64.to_uint_eq; rewrite h0 W64.to_uint0.
          smt().
        have [hec hon] := hnz1 hmpos; rewrite hv' /= in hec.
        by rewrite hec; move: hon; rewrite /=.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               1 <= W64.to_uint s_row < 21 /\
               val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
               arr12_mont_valid acc /\
               valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P /\
               arr12_mont_valid nxt /\
               arr12_mont_proj nxt = rcb_madd_fp (arr12_mont_proj acc) (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) /\
               (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) <> 0 =>
                 ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                   P256.ec_mul (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                 P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy))))).
      * ecall (rcb_madd_ct_hoare nxt acc spxy); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hspxy hec].
        split; first by rewrite /= hacc hspxy.
        move=> _ nxt1 [hnxtv hnxtp].
        by rewrite hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hnxtv hnxtp; exact hec.
      seq 17 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
                1 <= W64.to_uint s_row < 21 /\
                val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
                arr12_mont_valid acc /\
                valid_proj (arr12_mont_proj acc) /\
                proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row)) P /\
                arr12_mont_valid nxt /\
                arr12_mont_proj nxt = rcb_madd_fp (arr12_mont_proj acc) (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) /\
                (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) <> 0 =>
                  ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                    P256.ec_mul (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                  P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)))) /\
                (nz = W64.zero \/ nz = W64.onew) /\
                ((nz = W64.zero) <=> (booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row + 5)) %% 128) = 0))).
      * wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hnxtv hnxtp hec].
        simplify; rewrite hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hnxtv hnxtp.
        have hmod := val4_mod128 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr}.
        have hdec := booth6_word_decode s_s0{hr}.
        move: hdec; rewrite /= hmod hs4 => -[_ [_ [_ heq0]]].
        pose mag_w := (((s_s0{hr} `&` W64.of_int 127) `^` (- (((s_s0{hr} `&` W64.of_int 127) `>>` W8.of_int 6) `&` W64.one))) `&` W64.of_int 127) + W64.one `>>` W8.one.
        have hnz_eq := nz_mask_neg mag_w.
        rewrite -/mag_w hnz_eq.
        do ! (split; first by done).
        split; first by case: (mag_w = W64.zero).
        by rewrite -heq0 -/mag_w; case: (mag_w = W64.zero) => //=; rewrite w64_onew_neq0.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               1 <= W64.to_uint s_row < 21 /\
               val4 s_s0 s_s1 s_s2 s_s3 = k_val %/ exp 2 (12 * W64.to_uint s_row + 5) /\
               arr12_mont_valid acc /\
               valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) =
                 P256.ec_mul (p256_p1_sum_upto k_val (W64.to_uint s_row + 1)) P).
      * ecall (p256_cselect_proj12_call acc nxt nz); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt hnxtv hnxtp hec hnzb hnz0].
        split; first by rewrite /= hnzb.
        move=> _ acc1 ->.
        have hp1_S : p256_p1_sum_upto k_val (W64.to_uint s_row{hr} + 1) =
                     p256_p1_sum_upto k_val (W64.to_uint s_row{hr}) +
                     booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row{hr} + 5)) %% 128) * exp 2 (12 * W64.to_uint s_row{hr})
          by rewrite /p256_p1_sum_upto BIA.big_int_recr 1:/#.
        rewrite hmem htbl_s hsk hr_lo hr_lt hs4 /= hp1_S.
        case: (nz{hr} = W64.zero) => [hz | hnz].
        - have -> : booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row{hr} + 5)) %% 128) = 0 by rewrite -hnz0.
          by rewrite /= hacc hv hpt.
        - have hbnz : booth6_val ((k_val %/ exp 2 (12 * W64.to_uint s_row{hr} + 5)) %% 128) <> 0 by rewrite -hnz0.
          have [hspxy_eq hspxy_on] := hec hbnz.
          have [hvp hep] := rcb_madd_fp_spec (arr12_mont_proj acc{hr}) (mont_to_fp (arr8_x spxy{hr})) (mont_to_fp (arr8_y spxy{hr})) hv hspxy_on.
          rewrite hnxtv hnxtp hvp hep hpt hspxy_eq -P256.ec_mul_add //=.
      wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4 hacc hv hpt].
      simplify; rewrite !protect_64E hmem htbl_s hsk hacc hv.
      have hrow1 : W64.to_uint (s_row{hr} + W64.one) = W64.to_uint s_row{hr} + 1
        by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
      have hshr12 := shr4_12_val s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr}.
      have hrnn : 0 <= 12 * W64.to_uint s_row{hr} + 5 by smt().
      have hshr12' : val4 ((s_s0{hr} `>>` W8.of_int 12) `|` (s_s1{hr} `<<` W8.of_int 52))
                          ((s_s1{hr} `>>` W8.of_int 12) `|` (s_s2{hr} `<<` W8.of_int 52))
                          ((s_s2{hr} `>>` W8.of_int 12) `|` (s_s3{hr} `<<` W8.of_int 52))
                          (s_s3{hr} `>>` W8.of_int 12) =
                     k_val %/ exp 2 (12 * (W64.to_uint s_row{hr} + 1) + 5).
      + by rewrite hshr12 hs4 -p256_exp2_12 (divz_exp2_add k_val _ 12 hrnn _) // (_ : 12 * W64.to_uint s_row{hr} + 5 + 12 = 12 * (W64.to_uint s_row{hr} + 1) + 5) 1:/#.
      rewrite hrow1 hshr12' hpt; smt().
    + by skip => &hr hinv; split; [exact hinv | move=> *; smt()].
  (* 6 doublings *)
  seq 4 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           0 <= W64.to_uint s_dbl <= 6 /\
           loop_c = (W64.zero \ult s_dbl) /\
           arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (exp 2 (6 - W64.to_uint s_dbl) * p256_p1_sum k_val) P).
  - wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_hi hreq hloop hs4 hacc hv hpt hstop].
    have hr21 : W64.to_uint s_row{hr} = 21
      by move: hstop; rewrite hloop hreq W64.ultE W64.of_uintK W64_mod /W /=; smt().
    move: hpt; rewrite hr21 -/p256_p1_sum => hpt.
    by simplify; rewrite hmem htbl_s hsk hacc hv hpt.
  seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           0 <= W64.to_uint s_dbl <= 6 /\
           loop_c = (W64.zero \ult s_dbl) /\
           arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (exp 2 (6 - W64.to_uint s_dbl) * p256_p1_sum k_val) P /\
           !loop_c).
  - while (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           0 <= W64.to_uint s_dbl <= 6 /\
           loop_c = (W64.zero \ult s_dbl) /\
           arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (exp 2 (6 - W64.to_uint s_dbl) * p256_p1_sum k_val) P).
    + seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               1 <= W64.to_uint s_dbl <= 6 /\
               arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) = P256.ec_mul (exp 2 (6 - W64.to_uint s_dbl) * p256_p1_sum k_val) P).
      * wp; skip => &hr [# hmem htbl_s hsk hd0 hd6 hloop hacc hv hpt hcont].
        have hd_pos : 1 <= W64.to_uint s_dbl{hr} by move: hcont; rewrite hloop W64.ultE W64.to_uint0; smt().
        by rewrite /= hmem htbl_s hsk hacc hv hpt; smt().
      wp; ecall (rcb_dbl_ct_hoare acc); skip => &hr [# hmem htbl_s hsk hd1 hd6 hacc hv hpt].
      split; first by rewrite /= hacc.
      move=> _ acc1 [hacc1 hp1].
      simplify; rewrite !protect_64E hmem htbl_s hsk hacc1.
      have hd_sub : W64.to_uint (s_dbl{hr} - W64.one) = W64.to_uint s_dbl{hr} - 1.
      * by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
      have [hv1 hpt1] := rcb_dbl_fp_spec (arr12_mont_proj acc{hr}) hv.
      have hpow : exp 2 (6 - (W64.to_uint s_dbl{hr} - 1)) = 2 * exp 2 (6 - W64.to_uint s_dbl{hr}).
      * by rewrite (_ : 6 - (W64.to_uint s_dbl{hr} - 1) = (6 - W64.to_uint s_dbl{hr}) + 1) 1:/# exprS 1:/#.
      rewrite hd_sub hp1 hv1 hpt1 hpt.
      rewrite -P256.ec_mul_2 1:(P256.ec_mul_on_curve _ P hP) -P256.ec_mul_mul // hpow mulrA; smt().
    + by skip => &hr hinv; split; [exact hinv | move=> *; smt()].
  (* Prepare 5-limb 2*k for Pass 2 *)
  seq 32 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
            0 <= W64.to_uint s_row <= 22 /\ row = s_row /\
            loop_c = (row \ult W64.of_int 22) /\
            W64.to_uint s_s4 <= 1 /\
            val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
            arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
            proj_to_pt (arr12_mont_proj acc) =
              P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P).
  - wp; skip => &hr [# hmem htbl_s hsk hd0 hd6 hloop hacc hv hpt hstop].
    have hd_zero : W64.to_uint s_dbl{hr} = 0
      by move: hstop; rewrite hloop W64.ultE W64.to_uint0; smt().
    move: hpt; rewrite hd_zero /= => hpt.
    simplify; rewrite hmem htbl_s hsk.
    have [hsh5 hs4_le1] := shl4_1_val5 sk{hr}.[0] sk{hr}.[1] sk{hr}.[2] sk{hr}.[3].
    rewrite /val4_arr in hsk; rewrite hsh5 hsk hs4_le1 hacc hv.
    have hp2_0 : p256_p2_sum_upto k_val 0 = 0 by rewrite /p256_p2_sum_upto BIA.big_geq.
    by rewrite hp2_0 hpt.
  (* Pass 2 while loop *)
  seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           0 <= W64.to_uint s_row <= 22 /\ row = s_row /\
           loop_c = (row \ult W64.of_int 22) /\
           W64.to_uint s_s4 <= 1 /\
           val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
           arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) =
             P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P /\
           !loop_c).
  - while (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
           0 <= W64.to_uint s_row <= 22 /\ row = s_row /\
           loop_c = (row \ult W64.of_int 22) /\
           W64.to_uint s_s4 <= 1 /\
           val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
           arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) =
             P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P).
    + seq 21 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
                0 <= W64.to_uint s_row < 22 /\
                W64.to_uint s_s4 <= 1 /\
                val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
                arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
                proj_to_pt (arr12_mont_proj acc) =
                  P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P /\
                row_ptr = tbl + W64.of_int (W64.to_uint s_row * 2048) /\
                (W64.to_uint sign = 0 \/ W64.to_uint sign = 1) /\
                0 <= W64.to_uint mag <= 32 /\
                (if W64.to_uint sign = 1 then -(W64.to_uint mag) else W64.to_uint mag) =
                  booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) /\
                ((mag = W64.zero) <=> (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) = 0))).
      * wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_hi hreq hloop hs4_le1 hs5 hacc hv hpt hcont].
        have hr_lt22 : W64.to_uint s_row{hr} < 22 by move: hcont; rewrite hloop hreq W64.ultE W64.of_uintK W64_mod /W /=.
        simplify; rewrite !protect_64E hmem htbl_s hsk hs4_le1 hs5 hacc hv hpt.
        have [hsh hsh_w] := row_shl11 s_row{hr} _; first by smt().
        have hmod := val5_mod128 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr} s_s4{hr}.
        have hdec := booth6_word_decode s_s0{hr}.
        move: hdec; rewrite /= hmod hs5 => -[hs [hm [hv' heq0]]].
        rewrite hsh_w.
        pose sg := ((s_s0{hr} `&` W64.of_int 127) `>>` W8.of_int 6) `&` W64.one.
        have hs' : W64.to_uint sg = 0 \/ W64.to_uint sg = 1
          by move: hs; rewrite -/sg; case=> ->; [left; rewrite W64.to_uint0 | right; rewrite W64.to_uint1].
        have hs1 : (W64.to_uint sg = 1) = (sg = W64.one)
          by rewrite eq_iff; split => [h | ->]; [apply W64.to_uint_eq; rewrite h W64.to_uint1 | rewrite W64.to_uint1].
        rewrite -/sg hs1.
        have hs'' : W64.to_uint sg = 0 \/ sg = W64.one by move: hs'; rewrite hs1.
        move: hm hv' heq0; rewrite -/sg => hm' -> ->.
        by rewrite hs'' hm' hr_lo hr_lt22.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               0 <= W64.to_uint s_row < 22 /\
               W64.to_uint s_s4 <= 1 /\
               val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
               arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) =
                 P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P /\
               arr8_mont_valid spxy /\
               (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) <> 0 =>
                 ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                   P256.ec_mul (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                 P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy))))).
      * ecall (booth_scan_row_ct_call Glob.mem spxy s_tbl P (W64.to_uint s_row) mag sign); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hrptr hs hm0 hm32 hv' heq0].
        split; first by rewrite hmem htbl_s hrptr hP htbl hs hm0 hm32 /=; smt().
        move=> _ [spxy1 msf1] [hm1 [hval1 [hz1 hnz1]]].
        rewrite /= hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hval1 //= => hbnz.
        have hmpos : 1 <= W64.to_uint mag{hr}.
        + have : W64.to_uint mag{hr} <> 0 by apply/negP => h0; apply hbnz; rewrite -heq0; apply W64.to_uint_eq; rewrite h0 W64.to_uint0.
          smt().
        have [hec hon] := hnz1 hmpos; rewrite hv' /= in hec.
        by rewrite hec; move: hon; rewrite /=.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               0 <= W64.to_uint s_row < 22 /\
               W64.to_uint s_s4 <= 1 /\
               val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
               arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) =
                 P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P /\
               arr12_mont_valid nxt /\
               arr12_mont_proj nxt = rcb_madd_fp (arr12_mont_proj acc) (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) /\
               (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) <> 0 =>
                 ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                   P256.ec_mul (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                 P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy))))).
      * ecall (rcb_madd_ct_hoare nxt acc spxy); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hspxy hec].
        split; first by rewrite /= hacc hspxy.
        move=> _ nxt1 [hnxtv hnxtp].
        by rewrite hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hnxtv hnxtp; exact hec.
      seq 17 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
                0 <= W64.to_uint s_row < 22 /\
                W64.to_uint s_s4 <= 1 /\
                val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
                arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
                proj_to_pt (arr12_mont_proj acc) =
                  P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row)) P /\
                arr12_mont_valid nxt /\
                arr12_mont_proj nxt = rcb_madd_fp (arr12_mont_proj acc) (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) /\
                (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) <> 0 =>
                  ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)) =
                    P256.ec_mul (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) * exp 2 (12 * W64.to_uint s_row)) P /\
                  P256.on_curve (ECAff (mont_to_fp (arr8_x spxy)) (mont_to_fp (arr8_y spxy)))) /\
                (nz = W64.zero \/ nz = W64.onew) /\
                ((nz = W64.zero) <=> (booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row)) %% 128) = 0))).
      * wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hnxtv hnxtp hec].
        simplify; rewrite hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hnxtv hnxtp.
        have hmod := val5_mod128 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr} s_s4{hr}.
        have hdec := booth6_word_decode s_s0{hr}.
        move: hdec; rewrite /= hmod hs5 => -[_ [_ [_ heq0]]].
        pose mag_w := (((s_s0{hr} `&` W64.of_int 127) `^` (- (((s_s0{hr} `&` W64.of_int 127) `>>` W8.of_int 6) `&` W64.one))) `&` W64.of_int 127) + W64.one `>>` W8.one.
        have hnz_eq := nz_mask_neg mag_w.
        rewrite -/mag_w hnz_eq.
        do ! (split; first by done).
        split; first by case: (mag_w = W64.zero).
        by rewrite -heq0 -/mag_w; case: (mag_w = W64.zero) => //=; rewrite w64_onew_neq0.
      seq 1 : (Glob.mem = m0 /\ s_tbl = tbl /\ val4_arr sk = k_val /\
               0 <= W64.to_uint s_row < 22 /\
               W64.to_uint s_s4 <= 1 /\
               val5 s_s0 s_s1 s_s2 s_s3 s_s4 = (2 * k_val) %/ exp 2 (12 * W64.to_uint s_row) /\
               arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
               proj_to_pt (arr12_mont_proj acc) =
                 P256.ec_mul (64 * p256_p1_sum k_val + p256_p2_sum_upto k_val (W64.to_uint s_row + 1)) P).
      * ecall (p256_cselect_proj12_call acc nxt nz); skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt hnxtv hnxtp hec hnzb hnz0].
        split; first by rewrite /= hnzb.
        move=> _ acc1 ->.
        have hp2_S : p256_p2_sum_upto k_val (W64.to_uint s_row{hr} + 1) =
                     p256_p2_sum_upto k_val (W64.to_uint s_row{hr}) +
                     booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row{hr})) %% 128) * exp 2 (12 * W64.to_uint s_row{hr})
          by rewrite /p256_p2_sum_upto BIA.big_int_recr 1:/#.
        rewrite hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 /= hp2_S.
        case: (nz{hr} = W64.zero) => [hz | hnz].
        - have -> : booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row{hr})) %% 128) = 0 by rewrite -hnz0.
          by rewrite /= hacc hv hpt.
        - have hbnz : booth6_val (((2 * k_val) %/ exp 2 (12 * W64.to_uint s_row{hr})) %% 128) <> 0 by rewrite -hnz0.
          have [hspxy_eq hspxy_on] := hec hbnz.
          have [hvp hep] := rcb_madd_fp_spec (arr12_mont_proj acc{hr}) (mont_to_fp (arr8_x spxy{hr})) (mont_to_fp (arr8_y spxy{hr})) hv hspxy_on.
          rewrite hnxtv hnxtp hvp hep hpt hspxy_eq -P256.ec_mul_add //=.
          congr; ring.
      wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_lt hs4_le1 hs5 hacc hv hpt].
      simplify; rewrite !protect_64E hmem htbl_s hsk hacc hv.
      have hrow1 : W64.to_uint (s_row{hr} + W64.one) = W64.to_uint s_row{hr} + 1
        by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
      have [hshr12 hshr_s4] := shr5_12_val5 s_s0{hr} s_s1{hr} s_s2{hr} s_s3{hr} s_s4{hr} hs4_le1.
      have hrnn : 0 <= 12 * W64.to_uint s_row{hr} by smt().
      have hshr12' : val5 ((s_s0{hr} `>>` W8.of_int 12) `|` (s_s1{hr} `<<` W8.of_int 52))
                          ((s_s1{hr} `>>` W8.of_int 12) `|` (s_s2{hr} `<<` W8.of_int 52))
                          ((s_s2{hr} `>>` W8.of_int 12) `|` (s_s3{hr} `<<` W8.of_int 52))
                          ((s_s3{hr} `>>` W8.of_int 12) `|` (s_s4{hr} `<<` W8.of_int 52))
                          (s_s4{hr} `>>` W8.of_int 12) =
                     (2 * k_val) %/ exp 2 (12 * (W64.to_uint s_row{hr} + 1)).
      + by rewrite hshr12 hs5 -p256_exp2_12 (divz_exp2_add (2 * k_val) _ 12 hrnn _) // (_ : 12 * W64.to_uint s_row{hr} + 12 = 12 * (W64.to_uint s_row{hr} + 1)) 1:/#.
      rewrite hrow1 hshr_s4 hshr12' hpt; smt().
    + by skip => &hr hinv; split; [exact hinv | move=> *; smt()].
  (* Convert projective acc (X:Y:Z) to affine (X/Z, Y/Z) *)
  seq 6 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           val4 x0 x1 x2 x3 = arr12_z acc /\
           p3 = W64.of_int 18446744069414584321).
  - wp; skip => &hr [# hmem htbl_s hsk hr_lo hr_hi hreq hloop hs4_le1 hs5 hacc hv hpt hstop].
    have hr22 : W64.to_uint s_row{hr} = 22
      by move: hstop; rewrite hloop hreq W64.ultE W64.of_uintK W64_mod /W /=; smt().
    move: hpt; rewrite hr22 -/p256_p2_sum (p256_booth_decomp k_val hk_bnd) => hpt.
    by rewrite /= hmem hacc hv hpt /arr12_z.
  seq 1 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           (W * val4 x0 x1 x2 x3) %% P_256_val = arr12_z acc %% P_256_val /\
           p3 = W64.of_int 18446744069414584321).
  - ecall (fp_red_step_hoare x0 x1 x2 x3); skip => &hr [# hmem hacc hv hpt hzx hp3].
    split; first by rewrite hp3 /=.
    move=> _ [r0 r1 r2 r3] /= heq.
    have hzb := val4_bounds x0{hr} x1{hr} x2{hr} x3{hr}.
    have hqb := to_uint_bound x0{hr}.
    have hz_lt : val4 x0{hr} x1{hr} x2{hr} x3{hr} < P_256_val by move: hacc; rewrite /arr12_mont_valid -hzx.
    have [hr_b h1] := fp_red_step_mod (val4 x0{hr} x1{hr} x2{hr} x3{hr}) (val4 r0 r1 r2 r3) (W64.to_uint x0{hr}) 1 (arr12_z acc{hr}) _ _ _ _ _;
      [smt() | exact hqb | done | exact heq | by rewrite hzx | ].
    have h1' : (W * val4 r0 r1 r2 r3) %% P_256_val = arr12_z acc{hr} %% P_256_val
      by move: h1; rewrite (_ : 1 * W = W) //.
    by rewrite hmem hacc hv hpt hr_b h1' hp3.
  seq 1 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           (W2 * val4 x0 x1 x2 x3) %% P_256_val = arr12_z acc %% P_256_val /\
           p3 = W64.of_int 18446744069414584321).
  - ecall (fp_red_step_hoare x0 x1 x2 x3); skip => &hr [# hmem hacc hv hpt hx_lo hx_lt hmod hp3].
    split; first by rewrite hp3 /=.
    move=> _ [r0 r1 r2 r3] /= heq.
    have hW : 0 < W by rewrite /W.
    have hqb := to_uint_bound x0{hr}.
    have [? h2] := fp_red_step_mod (val4 x0{hr} x1{hr} x2{hr} x3{hr}) (val4 r0 r1 r2 r3) (W64.to_uint x0{hr}) W (arr12_z acc{hr}) _ _ hW heq hmod;
      [smt() | exact hqb | ].
    by rewrite -/W2 in h2; rewrite hmem hacc hv hpt h2 hp3; smt().
  seq 1 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           (W3 * val4 x0 x1 x2 x3) %% P_256_val = arr12_z acc %% P_256_val /\
           p3 = W64.of_int 18446744069414584321).
  - ecall (fp_red_step_hoare x0 x1 x2 x3); skip => &hr [# hmem hacc hv hpt hx_lo hx_lt hmod hp3].
    split; first by rewrite hp3 /=.
    move=> _ [r0 r1 r2 r3] /= heq.
    have hW2 : 0 < W2 by rewrite /W2 /W.
    have hqb := to_uint_bound x0{hr}.
    have [? h3] := fp_red_step_mod (val4 x0{hr} x1{hr} x2{hr} x3{hr}) (val4 r0 r1 r2 r3) (W64.to_uint x0{hr}) W2 (arr12_z acc{hr}) _ _ hW2 heq hmod;
      [smt() | exact hqb | ].
    by rewrite -/W3 in h3; rewrite hmem hacc hv hpt h3 hp3; smt().
  seq 1 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           val4 x0 x1 x2 x3 %% P_256_val = (arr12_z acc * R_INV_P256_val) %% P_256_val).
  - ecall (fp_red_step_hoare x0 x1 x2 x3); skip => &hr [# hmem hacc hv hpt hx_lo hx_lt hmod hp3].
    split; first by rewrite hp3 /=.
    move=> _ [r0 r1 r2 r3] /= heq.
    have hW3 : 0 < W3 by rewrite /W3 /W2 /W.
    have hqb := to_uint_bound x0{hr}.
    have hW4_eq : W3 * W = W4 by rewrite /W4 /W3 /W2 /W.
    have [hr_b h4] := fp_red_step_mod (val4 x0{hr} x1{hr} x2{hr} x3{hr}) (val4 r0 r1 r2 r3) (W64.to_uint x0{hr}) W3 (arr12_z acc{hr}) _ _ hW3 heq hmod;
      [smt() | exact hqb | ].
    rewrite hW4_eq in h4.
    by rewrite hmem hacc hv hpt hr_b /= (fp_red_final_eq _ _ h4).
  seq 2 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           val4 x0 x1 x2 x3 = (arr12_z acc * R_INV_P256_val) %% P_256_val).
  - ecall (fp_sub_p_if_ge_hoare x0 x1 x2 x3 z); wp; skip => &hr [# hmem hacc hv hpt hx_lo hx_lt hmod].
    split; first by rewrite /= ?W64.to_uint0; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    by rewrite hmem hacc hv hpt hr0 hr1 heq hmod.
  seq 15 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
            proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
            0 <= val4_arr sz_std < P_256_val /\
            val4_arr sz_std = (arr12_z acc * R_INV_P256_val) %% P_256_val /\
            inv62 = W64.of_int 4611686018427387903 /\
            spmod.[0] = W64.of_int 4611686018427387903 /\
            spmod.[1] = W64.of_int 17179869183 /\
            spmod.[2] = W64.zero /\
            spmod.[3] = W64.of_int 4611685743549481024 /\
            spmod.[4] = W64.of_int 255).
  - wp; skip => &hr [# hmem hacc hv hpt hx_lo hx_lt hmod].
    simplify; by rewrite /= hmem hacc hv hpt arr4_set4_val ?Array5.get_setE //= hx_lo hx_lt hmod.
  seq 1 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4_arr sz_std < P_256_val /\
           val4_arr sz_std = (arr12_z acc * R_INV_P256_val) %% P_256_val /\
           0 <= val4 x0 x1 x2 x3 < P_256_val /\
           (val4_arr sz_std = 0 => val4 x0 x1 x2 x3 = 0) /\
           (val4_arr sz_std <> 0 => (val4 x0 x1 x2 x3 * val4_arr sz_std) %% P_256_val = 1)).
  - ecall (safegcd62_modinv_ct_fp_call sz_std spmod msf); skip => &hr [# hmem hacc hv hpt hz_lo hz_lt hz_eq hinv hp0 hp1 hp2 hp3 hp4].
    split; first by rewrite /= hinv hp0 hp1 hp2 hp3 hp4 hz_lt.
    move=> _ [r0 r1 r2 r3 msf1] /= [[hr0 hr1] [hz0 hznz]].
    rewrite /= hmem hacc hv hpt hz_lo hz_lt hr0 hr1 /=.
    split; first by exact hz_eq.
    by split; [exact hz0 | exact hznz].
  seq 20 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
            proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
            0 <= val4_arr sz_std < P_256_val /\
            val4_arr sz_std = (arr12_z acc * R_INV_P256_val) %% P_256_val /\
            0 <= val4_arr sz_inv < P_256_val /\
            (val4_arr sz_std = 0 => val4_arr sz_inv = 0) /\
            (val4_arr sz_std <> 0 => (val4_arr sz_inv * val4_arr sz_std) %% P_256_val = 1) /\
            val4_arr sax = arr12_x acc /\ val4_arr say = arr12_y acc).
  - wp; skip => &hr [# hmem hacc hv hpt hz_lo hz_lt hz_eq hzi_lo hzi_lt hzi0 hzinz].
    simplify; rewrite /= ?arr4_set4_val hmem hacc hv hpt hz_lo hz_lt hzi_lo hzi_lt /arr12_x /arr12_y /=.
    by split; [exact hz_eq | split; [exact hzi0 | exact hzinz]].
  seq 5 : (Glob.mem = m0 /\ arr12_mont_valid acc /\ valid_proj (arr12_mont_proj acc) /\
           proj_to_pt (arr12_mont_proj acc) = P256.ec_mul k_val P /\
           0 <= val4_arr sz_std < P_256_val /\
           val4_arr sz_std = (arr12_z acc * R_INV_P256_val) %% P_256_val /\
           0 <= val4_arr sz_inv < P_256_val /\
           (val4_arr sz_std = 0 => val4_arr sz_inv = 0) /\
           (val4_arr sz_std <> 0 => (val4_arr sz_inv * val4_arr sz_std) %% P_256_val = 1) /\
           val4_arr say = arr12_y acc /\
           0 <= arr8_x out_xy < P_256_val /\
           arr8_x out_xy = (arr12_x acc * val4_arr sz_inv * R_INV_P256_val) %% P_256_val).
  - wp; ecall (fp_mul_m_hoare sax sz_inv); skip => &hr [# hmem hacc hv hpt hz_lo hz_lt hz_eq hzi_lo hzi_lt hzi0 hzinz hsax hsay].
    split; first by rewrite hsax; move: hacc; rewrite /arr12_mont_valid => -[hx _].
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    simplify; rewrite /= hmem hacc hv hpt hz_lo hz_lt hzi_lo hzi_lt hsay /arr8_x ?Array8.get_setE //= hr0 hr1 heq hsax /=.
    by split; [exact hz_eq | split; [exact hzi0 | exact hzinz]].
  wp; ecall (fp_mul_m_hoare say sz_inv); skip => &hr [# hmem hacc hv hpt hz_lo hz_lt hz_eq hzi_lo hzi_lt hzi0 hzinz hsay hrx_lo hrx_lt hrx_eq].
  split; first by rewrite hsay; move: hacc; rewrite /arr12_mont_valid => -[_ [hy _]].
  move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
  simplify; rewrite /= hmem /arr8_x /arr8_y ?Array8.get_setE //=.
  have hzd : 0 <= val4_arr sz_std{hr} < P_256_val by rewrite hz_lo hz_lt.
  have hzid : 0 <= val4_arr sz_inv{hr} < P_256_val by rewrite hzi_lo hzi_lt.
  have hrxd : 0 <= val4 out_xy{hr}.[0] out_xy{hr}.[1] out_xy{hr}.[2] out_xy{hr}.[3] < P_256_val
    by move: hrx_lo hrx_lt; rewrite /arr8_x => -> ->.
  have hrd : 0 <= val4 r0 r1 r2 r3 < P_256_val by rewrite hr0 hr1.
  have [hptx hpty] := proj_mont_to_aff_mul_inv acc{hr} (val4_arr sz_std{hr}) (val4_arr sz_inv{hr})
    (val4 out_xy{hr}.[0] out_xy{hr}.[1] out_xy{hr}.[2] out_xy{hr}.[3]) (val4 r0 r1 r2 r3)
    hacc hv hzd hz_eq hzid hzi0 hzinz hrxd _ hrd _.
  - by move: hrx_eq; rewrite /arr8_x.
  - by rewrite heq hsay.
  by move: hrx_lo hrx_lt; rewrite /arr8_x => h0 h1; rewrite h0 h1 hr0 hr1 hptx hpty hpt.
qed.

lemma scalar_mul_base_ct_core_ll : islossless P256_point_ct.M.scalar_mul_base_ct_core.
proof.
  proc; wp.
  call fp_mul_m_ll; wp; call fp_mul_m_ll; wp.
  call safegcd62_modinv_ct_ll; wp.
  call fp_sub_p_if_ge_ll; wp.
  do 4! (call fp_red_step_ll; wp).
  while (0 <= W64.to_uint s_row <= 22 /\ row = s_row /\ loop_c = (row \ult W64.of_int 22))
        (22 - W64.to_uint s_row).
  - move=> z; wp; call p256_cselect_proj12_ll; wp; call rcb_madd_ct_ll; call booth_scan_row_ct_ll; wp.
    skip => &hr [# hlo hhi hreq heq hcont hz].
    have hlt : W64.to_uint s_row{hr} < 22 by move: hcont; rewrite heq hreq W64.ultE W64.of_uintK W64_mod /W /=.
    simplify => result; simplify; rewrite !protect_64E.
    have hrow1 : W64.to_uint (s_row{hr} + W64.one) = W64.to_uint s_row{hr} + 1
      by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
    by rewrite hrow1; smt().
  wp; while (0 <= W64.to_uint s_dbl <= 6 /\ loop_c = (W64.zero \ult s_dbl)) (W64.to_uint s_dbl).
  - move=> z; wp; call rcb_dbl_ct_ll; wp; skip => &hr [# hlo hhi heq hcont hz].
    have hpos : 1 <= W64.to_uint s_dbl{hr} by move: hcont; rewrite heq W64.ultE W64.to_uint0; smt().
    simplify; rewrite /= !protect_64E.
    have hsub : W64.to_uint (s_dbl{hr} - W64.one) = W64.to_uint s_dbl{hr} - 1
      by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite hsub; smt().
  wp; while (1 <= W64.to_uint s_row <= 21 /\ row = s_row /\ loop_c = (row \ult W64.of_int 21))
            (21 - W64.to_uint s_row).
  - move=> z; wp; call p256_cselect_proj12_ll; wp; call rcb_madd_ct_ll; call booth_scan_row_ct_ll; wp.
    skip => &hr [# hlo hhi hreq heq hcont hz].
    have hlt : W64.to_uint s_row{hr} < 21 by move: hcont; rewrite heq hreq W64.ultE W64.of_uintK W64_mod /W /=.
    simplify => result; simplify; rewrite !protect_64E.
    have hrow1 : W64.to_uint (s_row{hr} + W64.one) = W64.to_uint s_row{hr} + 1
      by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1].
    by rewrite hrow1; smt().
  wp; call booth_scan_row_ct_ll; wp; skip => &hr _ /=.
  move=> loop_c0 row0 s_row0; split.
  - move=> [[hlo hhi] [hreq heq]] hv.
    by rewrite heq hreq W64.ultE W64.of_uintK W64_mod /W /=; smt().
  - move=> _ [[_ _] _] loop_c1 s_dbl0; split.
    + move=> [[hlo hhi] heq] hv.
      by rewrite heq W64.ultE W64.to_uint0 /=; smt().
    + move=> _ [[_ _] _] loop_c2 row1 s_row1 [[hlo hhi] [hreq heq]] hv.
      by rewrite heq hreq W64.ultE W64.of_uintK W64_mod /W /=; smt().
qed.

lemma scalar_mul_base_ct_core_spec (m0 : global_mem_t) (sk0 : W64.t Array4.t) (tbl : W64.t)
    (P : P256.pt) (msf0 : W64.t) :
  P256.on_curve P =>
  valid_p256_booth_tbl_for m0 tbl P =>
  phoare [ P256_point_ct.M.scalar_mul_base_ct_core :
    Glob.mem = m0 /\ sk_in = sk0 /\ g_ct_table = tbl /\ msf = msf0 ==>
    Glob.mem = m0 /\
    0 <= arr8_x res.`1 < P_256_val /\
    0 <= arr8_y res.`1 < P_256_val /\
    arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
    arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P)
  ] = 1%r.
proof.
  move=> hP htbl.
  by conseq scalar_mul_base_ct_core_ll (scalar_mul_base_ct_core_hoare m0 sk0 tbl P msf0 hP htbl).
qed.

local lemma scalar_mul_base_ct_core_call (m0 : global_mem_t) (sk0 : W64.t Array4.t) (tbl : W64.t)
    (P : P256.pt) (msf0 : W64.t) :
  hoare [ P256_point_ct.M.scalar_mul_base_ct_core :
    Glob.mem = m0 /\ sk_in = sk0 /\ g_ct_table = tbl /\ msf = msf0 /\
    P256.on_curve P /\ valid_p256_booth_tbl_for m0 tbl P ==>
    Glob.mem = m0 /\
    0 <= arr8_x res.`1 < P_256_val /\
    0 <= arr8_y res.`1 < P_256_val /\
    arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
    arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P)
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hm [hsk [ht [hmsf [hP htbl]]]]].
  have h1 : Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      0 <= arr8_x res.`1 < P_256_val /\
      0 <= arr8_y res.`1 < P_256_val /\
      arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
      arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P)] = 1%r
    by byphoare (scalar_mul_base_ct_core_spec m0 sk0 tbl P msf0 hP htbl) => //; rewrite hm hsk ht hmsf.
  have hle : Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m : true] <= 1%r
    by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        0 <= arr8_x res.`1 < P_256_val /\
        0 <= arr8_y res.`1 < P_256_val /\
        arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
        arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P))]
    by rewrite Pr[mu_ge0].
  have hnot :
    Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        0 <= arr8_x res.`1 < P_256_val /\
        0 <= arr8_y res.`1 < P_256_val /\
        arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
        arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P))] =
    Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m : true] -
    Pr[P256_point_ct.M.scalar_mul_base_ct_core(sk_in{m}, g_ct_table{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      0 <= arr8_x res.`1 < P_256_val /\
      0 <= arr8_y res.`1 < P_256_val /\
      arr8_x res.`1 = p256_pt_x_int (P256.ec_mul (val4_arr sk0) P) /\
      arr8_y res.`1 = p256_pt_y_int (P256.ec_mul (val4_arr sk0) P)]
    by rewrite Pr[mu_not].
  smt().
qed.


(* ============================================================================ *)
(* 4. sfj_p256_scalar_mul_base_ct_x86                                           *)
(* ============================================================================ *)

lemma sfj_p256_scalar_mul_base_ct_x86_hoare (m0 : global_mem_t)
    (out_xp0 out_yp0 kp0 tbl : W64.t) (P : P256.pt) :
  P256.on_curve P =>
  valid_ptr32 out_xp0 => valid_ptr32 out_yp0 => disjoint32 out_xp0 out_yp0 =>
  valid_ptr32 kp0 => valid_p256_booth_tbl_for m0 tbl P =>
  hoare [ P256_point_ct.M.sfj_p256_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xp = out_xp0 /\ out_yp = out_yp0 /\ kp = kp0 /\ g_ct_table = tbl ==>
    0 <= load4_val Glob.mem out_xp0 < P_256_val /\
    0 <= load4_val Glob.mem out_yp0 < P_256_val /\
    load4_val Glob.mem out_xp0 = p256_pt_x_int (P256.ec_mul (load4_val m0 kp0) P) /\
    load4_val Glob.mem out_yp0 = p256_pt_y_int (P256.ec_mul (load4_val m0 kp0) P) /\
    forall j, !(W64.to_uint out_xp0 <= j < W64.to_uint out_xp0 + 32) =>
              !(W64.to_uint out_yp0 <= j < W64.to_uint out_yp0 + 32) =>
              Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hP hox hoy hdisj hkp htbl; proc.
  seq 17 : (Glob.mem = m0 /\ s_ox = out_xp0 /\ s_oy = out_yp0 /\
            g_ct_table = tbl /\ val4_arr sk = load4_val m0 kp0).
  - wp; skip => &hr [-> [-> [-> [-> ->]]]].
    simplify; rewrite /= !protect_64E arr4_set4_val /load4_val /load4 /=.
    by rewrite ?ptr_add_0 (ptr_add_small kp0 8) 1,2:/# (ptr_add_small kp0 16) 1,2:/# (ptr_add_small kp0 24) 1,2:/#.
  wp; ecall (scalar_mul_base_ct_core_call m0 sk tbl P msf).
  skip => &hr [# hmem hox_s hoy_s htbl_s hsk_eq].
  split; first by rewrite /= hmem htbl_s hP htbl.
  move=> _ [sout_xy1 msf1] /= [# hm1 hx_lo hx_lt hy_lo hy_lt hx_eq hy_eq].
  simplify; rewrite /= hm1 hox_s hoy_s !protect_64E.
  rewrite ?ptr_add_0 (ptr_add_small out_xp0 8) 1,2:/# (ptr_add_small out_xp0 16) 1,2:/# (ptr_add_small out_xp0 24) 1,2:/#.
  rewrite (ptr_add_small out_yp0 8) 1,2:/# (ptr_add_small out_yp0 16) 1,2:/# (ptr_add_small out_yp0 24) 1,2:/#.
  have [hstx [hsty hfr]] := store8_disjoint32_spec m0 out_xp0 out_yp0
    sout_xy1.[0] sout_xy1.[1] sout_xy1.[2] sout_xy1.[3]
    sout_xy1.[4] sout_xy1.[5] sout_xy1.[6] sout_xy1.[7] hox hoy hdisj.
  rewrite /store4 in hstx; rewrite /store4 in hsty; rewrite /store4 in hfr.
  rewrite hstx hsty /= -hsk_eq.
  move: hx_lo hx_lt hy_lo hy_lt hx_eq hy_eq; rewrite /arr8_x /arr8_y => hx0 hx1 hy0 hy1 hxe hye.
  by rewrite hx0 hx1 hy0 hy1 hxe hye /=; exact hfr.
qed.

lemma sfj_p256_scalar_mul_base_ct_x86_ll :
  islossless P256_point_ct.M.sfj_p256_scalar_mul_base_ct_x86.
proof.
  by proc; wp; call scalar_mul_base_ct_core_ll; wp; skip.
qed.

lemma sfj_p256_scalar_mul_base_ct_x86_spec (m0 : global_mem_t)
    (out_xp0 out_yp0 kp0 tbl : W64.t) (P : P256.pt) :
  P256.on_curve P =>
  valid_ptr32 out_xp0 => valid_ptr32 out_yp0 => disjoint32 out_xp0 out_yp0 =>
  valid_ptr32 kp0 => valid_p256_booth_tbl_for m0 tbl P =>
  phoare [ P256_point_ct.M.sfj_p256_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xp = out_xp0 /\ out_yp = out_yp0 /\ kp = kp0 /\ g_ct_table = tbl ==>
    0 <= load4_val Glob.mem out_xp0 < P_256_val /\
    0 <= load4_val Glob.mem out_yp0 < P_256_val /\
    load4_val Glob.mem out_xp0 = p256_pt_x_int (P256.ec_mul (load4_val m0 kp0) P) /\
    load4_val Glob.mem out_yp0 = p256_pt_y_int (P256.ec_mul (load4_val m0 kp0) P) /\
    forall j, !(W64.to_uint out_xp0 <= j < W64.to_uint out_xp0 + 32) =>
              !(W64.to_uint out_yp0 <= j < W64.to_uint out_yp0 + 32) =>
              Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hP hox hoy hdisj hkp htbl.
  by conseq sfj_p256_scalar_mul_base_ct_x86_ll
            (sfj_p256_scalar_mul_base_ct_x86_hoare m0 out_xp0 out_yp0 kp0 tbl P hP hox hoy hdisj hkp htbl).
qed.

lemma sfj_p256_scalar_mul_base_ct_x86_G_spec (m0 : global_mem_t)
    (out_xp0 out_yp0 kp0 tbl : W64.t) :
  valid_ptr32 out_xp0 => valid_ptr32 out_yp0 => disjoint32 out_xp0 out_yp0 =>
  valid_ptr32 kp0 => valid_p256_booth_tbl m0 tbl =>
  phoare [ P256_point_ct.M.sfj_p256_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xp = out_xp0 /\ out_yp = out_yp0 /\ kp = kp0 /\ g_ct_table = tbl ==>
    0 <= load4_val Glob.mem out_xp0 < P_256_val /\
    0 <= load4_val Glob.mem out_yp0 < P_256_val /\
    load4_val Glob.mem out_xp0 = p256_pt_x_int (P256.ec_mul (load4_val m0 kp0) G_P256) /\
    load4_val Glob.mem out_yp0 = p256_pt_y_int (P256.ec_mul (load4_val m0 kp0) G_P256) /\
    forall j, !(W64.to_uint out_xp0 <= j < W64.to_uint out_xp0 + 32) =>
              !(W64.to_uint out_yp0 <= j < W64.to_uint out_yp0 + 32) =>
              Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hox hoy hdisj hkp htbl.
  exact (sfj_p256_scalar_mul_base_ct_x86_spec m0 out_xp0 out_yp0 kp0 tbl G_P256 G_P256_on_curve hox hoy hdisj hkp htbl).
qed.


(* ============================================================================ *)
(* 5. sfj_p256_sign_core_ct_x86 & ECDSA Verification Link                       *)
(* ============================================================================ *)

local lemma p256_n_val4 :
  val4 (W64.of_int 17562291160714782033) (W64.of_int 13611842547513532036)
       (W64.of_int 18446744073709551615) (W64.of_int 18446744069414584320) = N_256_val.
proof. by rewrite /val4 !W64.of_uintK /N_256_val W64_mod /W. qed.

local lemma sbb_zero_mask (cf : bool) :
  (sbb_64 W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
proof.
  rewrite W64.subcE /=.
  case: cf => /=; rewrite W64.to_uint_eq /=.
  - by rewrite b2i1 W64.of_uintK W64.to_uint_onew.
  - by rewrite b2i0 W64.of_uintK ?W64.to_uint0.
qed.

local lemma sub4_n_borrow (t0 t1 t2 t3 : W64.t) :
  (sbb_64 t3 (W64.of_int 18446744069414584320)
    (sbb_64 t2 (W64.of_int 18446744073709551615)
      (sbb_64 t1 (W64.of_int 13611842547513532036)
        (sbb_64 t0 (W64.of_int 17562291160714782033) false).`1).`1).`1).`1 <=>
  val4 t0 t1 t2 t3 < N_256_val.
proof.
  have hsub := sub4_chain t0 t1 t2 t3
    (W64.of_int 17562291160714782033) (W64.of_int 13611842547513532036)
    (W64.of_int 18446744073709551615) (W64.of_int 18446744069414584320) false.
  move: hsub;
  case (sbb_64 t0 (W64.of_int 17562291160714782033) false) => c1 d0 /=;
  case (sbb_64 t1 (W64.of_int 13611842547513532036) c1) => c2 d1 /=;
  case (sbb_64 t2 (W64.of_int 18446744073709551615) c2) => c3 d2 /=;
  case (sbb_64 t3 (W64.of_int 18446744069414584320) c3) => cf d3 /= heq.
  have ? := val4_bounds t0 t1 t2 t3; have ? := val4_bounds d0 d1 d2 d3.
  move: heq; rewrite p256_n_val4 b2i0 /= /N_256_val /W4 /W3 /W2 /W /b2i.
  by case cf => /=; smt().
qed.

local lemma k_ok_mask_spec (t0 t1 t2 t3 : W64.t) :
  let k_nz = t0 `|` t1 `|` t2 `|` t3 in
  let k_nz_m = ((-k_nz) `|` k_nz) `|>>` W8.of_int 63 in
  let cf1 = (sbb_64 t0 (W64.of_int 17562291160714782033) false).`1 in
  let cf2 = (sbb_64 t1 (W64.of_int 13611842547513532036) cf1).`1 in
  let cf3 = (sbb_64 t2 (W64.of_int 18446744073709551615) cf2).`1 in
  let cf4 = (sbb_64 t3 (W64.of_int 18446744069414584320) cf3).`1 in
  let k_lt_n = (sbb_64 W64.zero W64.zero cf4).`2 in
  (k_nz_m `&` k_lt_n) = (if 0 < val4 t0 t1 t2 t3 /\ val4 t0 t1 t2 t3 < N_256_val then W64.onew else W64.zero).
proof.
  rewrite /= nz_mask_neg or4_zero -val4_eq0 sub4_n_borrow sbb_zero_mask.
  have hvb := val4_bounds t0 t1 t2 t3.
  case: (val4 t0 t1 t2 t3 = 0) => [hz | hnz].
  - by rewrite hz /= ?W64.and0w.
  - have hpos : 0 < val4 t0 t1 t2 t3 by smt().
    case: (val4 t0 t1 t2 t3 < N_256_val) => [hlt | hge].
    + by rewrite /= hpos ?andw_onew_r.
    + by rewrite /= ?andw_zero_r.
qed.

local lemma k_ok_mask_borrow (t0 t1 t2 t3 : W64.t) :
  (((-(t0 `|` t1 `|` t2 `|` t3)) `|` (t0 `|` t1 `|` t2 `|` t3)) `|>>` W8.of_int 63) `&`
  (sbb_64 W64.zero W64.zero
    (W64.subc_borrow t3 (W64.of_int 18446744069414584320)
      (W64.subc_borrow t2 (W64.of_int 18446744073709551615)
        (W64.subc_borrow t1 (W64.of_int 13611842547513532036)
          (W64.subc_borrow t0 (W64.of_int 17562291160714782033) false))))).`2 =
  (if 0 < val4 t0 t1 t2 t3 /\ val4 t0 t1 t2 t3 < N_256_val then W64.onew else W64.zero).
proof. by move: (k_ok_mask_spec t0 t1 t2 t3); simplify. qed.

local lemma adcx4_chain (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  let r0 = ADCX_64 a0 b0 false in
  let r1 = ADCX_64 a1 b1 r0.`1 in
  let r2 = ADCX_64 a2 b2 r1.`1 in
  let r3 = ADCX_64 a3 b3 r2.`1 in
  let c4 = (ADCX_64 W64.zero W64.zero r3.`1).`2 in
  val4 r0.`2 r1.`2 r2.`2 r3.`2 + W4 * W64.to_uint c4 = val4 a0 a1 a2 a3 + val4 b0 b1 b2 b3 /\
  (c4 = W64.zero \/ c4 = W64.one).
proof.
  rewrite /=.
  have hadd := add4_chain a0 a1 a2 a3 b0 b1 b2 b3 false.
  move: hadd;
  case (ADCX_64 a0 b0 false) => cf1 t0 /=;
  case (ADCX_64 a1 b1 cf1) => cf2 t1 /=;
  case (ADCX_64 a2 b2 cf2) => cf3 t2 /=;
  case (ADCX_64 a3 b3 cf3) => cf4 t3 /= heq.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have hc := addc_eq W64.zero W64.zero cf4.
  move: hc heq; case (W64.addc W64.zero W64.zero cf4) => _cf c4 /= hhc heq.
  have ? := to_uint_bound c4.
  move: hhc heq; rewrite /W /b2i /=.
  case: cf4 => /= hhc heq.
  - have hc4 : c4 = W64.one by apply W64.to_uint_eq; rewrite W64.to_uint1; smt().
    by rewrite hc4 W64.to_uint1 /=; smt().
  - have hc4 : c4 = W64.zero by apply W64.to_uint_eq; rewrite W64.to_uint0; smt().
    by rewrite hc4 W64.to_uint0 /=; smt().
qed.

lemma sfj_p256_sign_core_ct_x86_hoare (m0 : global_mem_t)
    (out_rp0 out_sp0 kp0 dp0 zp0 tbl : W64.t) :
  valid_ptr32 out_rp0 => valid_ptr32 out_sp0 => disjoint32 out_rp0 out_sp0 =>
  valid_ptr32 kp0 => valid_ptr32 dp0 => valid_ptr32 zp0 =>
  valid_p256_booth_tbl m0 tbl =>
  hoare [ P256_point_ct.M.sfj_p256_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rp = out_rp0 /\ out_sp = out_sp0 /\
    kp = kp0 /\ dp = dp0 /\ zp = zp0 /\ g_ct_table = tbl ==>
    let k_raw = load4_val m0 kp0 in
    let dc = load4_val m0 dp0 %% N_256_val in
    let kc = k_raw %% N_256_val in
    let zc = load4_val m0 zp0 %% N_256_val in
    let r_math = p256_pt_x_int (P256.ec_mul kc G_P256) %% N_256_val in
    let valid_sig = (0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0) in
    let out_r = load4_val Glob.mem out_rp0 in
    let out_s = load4_val Glob.mem out_sp0 in
    (valid_sig =>
      res = W64.zero /\
      0 < out_r < N_256_val /\ 0 < out_s < N_256_val /\
      out_r = r_math /\
      (kc * out_s) %% N_256_val = (zc + out_r * dc) %% N_256_val) /\
    (!valid_sig =>
      res = W64.of_int 2 /\ out_r = 0 /\ out_s = 0) /\
    (forall j, !(W64.to_uint out_rp0 <= j < W64.to_uint out_rp0 + 32) =>
               !(W64.to_uint out_sp0 <= j < W64.to_uint out_sp0 + 32) =>
               Glob.mem.[j] = m0.[j])
  ].
proof.
  move=> hor hos hdisj hkp hdp hzp htbl; proc.
  pose k_raw := load4_val m0 kp0.
  pose dc := load4_val m0 dp0 %% N_256_val.
  pose kc := k_raw %% N_256_val.
  pose zc := load4_val m0 zp0 %% N_256_val.
  pose r_math := p256_pt_x_int (P256.ec_mul kc G_P256) %% N_256_val.
  pose valid_sig := (0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0).
  have hN_pos : 0 < N_256_val by smt(N_256_gt1000).
  have hk_bnd : 0 <= k_raw < W4 by rewrite /k_raw; exact load4_val_bounds.
  have hd_bnd : 0 <= load4_val m0 dp0 < W4 by exact load4_val_bounds.
  have hz_bnd : 0 <= load4_val m0 zp0 < W4 by exact load4_val_bounds.
  have hkc_bnd : 0 <= kc < N_256_val by smt().
  have hdc_bnd : 0 <= dc < N_256_val by smt().
  have hzc_bnd : 0 <= zc < N_256_val by smt().
  have hr_bnd : 0 <= r_math < N_256_val by smt().
  seq 53 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
            dp = dp0 /\ zp = zp0 /\ g_ct_table = tbl /\
            val4_arr sk = k_raw /\
            val4 t0 t1 t2 t3 = k_raw /\
            zero = W64.zero /\
            s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [-> [-> [-> [-> [-> [-> ->]]]]]].
    simplify; rewrite /= !protect_64E arr4_set4_val /k_raw /load4_val /load4 /=.
    rewrite ?ptr_add_0 (ptr_add_small kp0 8) 1,2:/# (ptr_add_small kp0 16) 1,2:/# (ptr_add_small kp0 24) 1,2:/#.
    by rewrite k_ok_mask_borrow.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           dp = dp0 /\ zp = zp0 /\ g_ct_table = tbl /\
           val4_arr sk = k_raw /\
           val4 t0 t1 t2 t3 = kc /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 zero); skip => &hr [# hmem hsor hsos hdp0 hzp0 htbl0 hsk htk hz hsok].
    split; first by rewrite /= hz htk ?W64.to_uint0 /=; have := two_N_256_gt_W4; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    by rewrite hmem hsor hsos hdp0 hzp0 htbl0 hsk hsok heq hz ?W64.to_uint0 /= htk.
  seq 9 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           zp = zp0 /\ g_ct_table = tbl /\
           val4_arr sk = k_raw /\ val4_arr sk_red = kc /\
           val4 t0 t1 t2 t3 = load4_val m0 dp0 /\
           zero = W64.zero /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hdp0 hzp0 htbl0 hsk htk hsok].
    simplify; rewrite /= hmem hdp0 arr4_set4_val /load4_val /load4 /=.
    rewrite ?ptr_add_0 (ptr_add_small dp0 8) 1,2:/# (ptr_add_small dp0 16) 1,2:/# (ptr_add_small dp0 24) 1,2:/#.
    by rewrite hsor hsos hzp0 htbl0 hsk htk hsok.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           zp = zp0 /\ g_ct_table = tbl /\
           val4_arr sk = k_raw /\ val4_arr sk_red = kc /\
           val4 t0 t1 t2 t3 = dc /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 zero); skip => &hr [# hmem hsor hsos hzp0 htbl0 hsk hskr htd hz hsok].
    split; first by rewrite /= hz htd ?W64.to_uint0 /=; have := two_N_256_gt_W4; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    by rewrite hmem hsor hsos hzp0 htbl0 hsk hskr hsok heq hz ?W64.to_uint0 /= htd.
  seq 9 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           g_ct_table = tbl /\
           val4_arr sk = k_raw /\ val4_arr sk_red = kc /\ val4_arr sd_red = dc /\
           val4 t0 t1 t2 t3 = load4_val m0 zp0 /\
           zero = W64.zero /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hzp0 htbl0 hsk hskr htd hsok].
    simplify; rewrite /= hmem hzp0 arr4_set4_val /load4_val /load4 /=.
    rewrite ?ptr_add_0 (ptr_add_small zp0 8) 1,2:/# (ptr_add_small zp0 16) 1,2:/# (ptr_add_small zp0 24) 1,2:/#.
    by rewrite hsor hsos htbl0 hsk hskr htd hsok.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           g_ct_table = tbl /\
           val4_arr sk = k_raw /\ val4_arr sk_red = kc /\ val4_arr sd_red = dc /\
           val4 t0 t1 t2 t3 = zc /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 zero); skip => &hr [# hmem hsor hsos htbl0 hsk hskr hsd htz hz hsok].
    split; first by rewrite /= hz htz ?W64.to_uint0 /=; have := two_N_256_gt_W4; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    by rewrite hmem hsor hsos htbl0 hsk hskr hsd hsok heq hz ?W64.to_uint0 /= htz.
  seq 4 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           g_ct_table = tbl /\
           val4_arr sk = k_raw /\ val4_arr sk_red = kc /\
           val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos htbl0 hsk hskr hsd htz hsok].
    by simplify; rewrite /= arr4_set4_val hmem hsor hsos htbl0 hsk hskr hsd htz hsok.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           0 <= arr8_x srxy < P_256_val /\
           arr8_x srxy = p256_pt_x_int (P256.ec_mul kc G_P256) /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (scalar_mul_base_ct_core_call m0 sk tbl G_P256 msf); skip => &hr [# hmem hsor hsos htbl0 hsk hskr hsd hsz hsok].
    split; first by rewrite /= hmem htbl0 G_P256_on_curve; exact htbl.
    move=> _ [srxy1 msf1] /= [# hm1 hx_lo hx_lt hy_lo hy_lt hx_eq hy_eq].
    by rewrite /= hm1 hsor hsos hskr hsd hsz hsok hx_lo hx_lt hx_eq hsk -G_P256_mul_mod.
  seq 5 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4 t0 t1 t2 t3 < P_256_val /\
           val4 t0 t1 t2 t3 = p256_pt_x_int (P256.ec_mul kc G_P256) /\
           zero = W64.zero /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrx_lo hrx_lt hrx_eq hsok].
    by simplify; rewrite /= hmem hsor hsos hskr hsd hsz hsok; move: hrx_lt hrx_eq; rewrite /arr8_x => -> ->.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4 t0 t1 t2 t3 = r_math /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 zero); skip => &hr [# hmem hsor hsos hskr hsd hsz hrx_lt hrx_eq hz hsok].
    split; first by rewrite /= hz ?W64.to_uint0 /=; have := P_256_lt_2N; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    by rewrite hmem hsor hsos hskr hsd hsz hsok heq hz ?W64.to_uint0 /= hrx_eq.
  seq 15 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
            val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
            val4_arr sr_val = r_math /\
            inv62 = W64.of_int 3687945983376704433 /\
            snmod.[0] = W64.of_int 3727233105432618321 /\
            snmod.[1] = W64.of_int 3718823987352861203 /\
            snmod.[2] = W64.of_int 4611686018427387899 /\
            snmod.[3] = W64.of_int 4611685743549481023 /\
            snmod.[4] = W64.of_int 255 /\
            s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hsok].
    by simplify; rewrite /= hmem hsor hsos hskr hsd hsz arr4_set4_val hrm ?Array5.get_setE //= hsok.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           0 <= val4 t0 t1 t2 t3 < N_256_val /\
           (kc <> 0 => (val4 t0 t1 t2 t3 * kc) %% N_256_val = 1) /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (safegcd62_modinv_ct_fn_call sk_red snmod msf); skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hinv hn0 hn1 hn2 hn3 hn4 hsok].
    split; first by rewrite /= hinv hn0 hn1 hn2 hn3 hn4 hskr; smt().
    move=> _ [r0 r1 r2 r3 msf1] /= [[hr0 hr1] [hk0 hknz]].
    rewrite hmem hsor hsos hskr hsd hsz hrm hr0 hr1 hsok /=.
    by move=> hnz; rewrite -hskr; apply hknz; rewrite hskr.
  seq 4 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           val4_arr sk_inv < N_256_val /\
           (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lo hki_lt hki_nz hsok].
    simplify; rewrite /= arr4_set4_val hmem hsor hsos hskr hsd hsz hrm hki_lt hsok /=.
    by exact hki_nz.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           val4_arr sk_inv < N_256_val /\
           (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
           0 <= val4 t0 t1 t2 t3 < N_256_val /\
           val4 t0 t1 t2 t3 = (r_math * dc) %% N_256_val /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_mul_m_hoare sr_val sd_red); skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz hsok].
    split; first by rewrite /= hrm hsd; smt().
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    rewrite /= hmem hsor hsos hskr hsd hsz hrm hki_lt hr0 hr1 hsok /=.
    by split; [exact hki_nz | rewrite heq hrm hsd].
  seq 19 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
            val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
            val4_arr sr_val = r_math /\
            val4_arr sk_inv < N_256_val /\
            (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
            (c4 = W64.zero \/ c4 = W64.one) /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint c4 = zc + (r_math * dc) %% N_256_val /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint c4 < 2 * N_256_val /\
            s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz hrd_lo hrd_lt hrd_eq hsok].
    simplify; rewrite set0_64E /= ?Array4.get_setE //=; simplify.
    have [hadcx hc4] := adcx4_chain sz_red{hr}.[0] sz_red{hr}.[1] sz_red{hr}.[2] sz_red{hr}.[3] t0{hr} t1{hr} t2{hr} t3{hr}.
    move: hadcx hc4; simplify => hadcx hc4.
    have hsz' : val4 sz_red{hr}.[0] sz_red{hr}.[1] sz_red{hr}.[2] sz_red{hr}.[3] = zc by exact hsz.
    rewrite hmem hsor hsos hskr hsd hsz hrm hki_lt hsok hc4 /= hadcx hsz' hrd_eq /=.
    by split; [exact hki_nz | smt()].
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           val4_arr sk_inv < N_256_val /\
           (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
           0 <= val4 t0 t1 t2 t3 < N_256_val /\
           val4 t0 t1 t2 t3 = (zc + r_math * dc) %% N_256_val /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 c4); skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz hc4 heq hlt2n hsok].
    split; first by rewrite /= hc4 hlt2n.
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] hred].
    rewrite /= hmem hsor hsos hskr hsd hsz hrm hki_lt hr0 hr1 hsok /=.
    by split; [exact hki_nz | rewrite hred heq modzDmr].
  seq 4 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           val4_arr sk_inv < N_256_val /\
           (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
           val4_arr sz_rd < N_256_val /\
           val4_arr sz_rd = (zc + r_math * dc) %% N_256_val /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz h_lo h_lt heq hsok].
    simplify; rewrite /= arr4_set4_val hmem hsor hsos hskr hsd hsz hrm hki_lt h_lt heq hsok /=.
    by exact hki_nz.
  seq 1 : (Glob.mem = m0 /\ s_or = out_rp0 /\ s_os = out_sp0 /\
           val4_arr sk_red = kc /\ val4_arr sd_red = dc /\ val4_arr sz_red = zc /\
           val4_arr sr_val = r_math /\
           val4_arr sk_inv < N_256_val /\
           (kc <> 0 => (val4_arr sk_inv * kc) %% N_256_val = 1) /\
           0 <= val4 t0 t1 t2 t3 < N_256_val /\
           val4 t0 t1 t2 t3 = (val4_arr sk_inv * (zc + r_math * dc)) %% N_256_val /\
           s_k_ok = (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)).
  - ecall (fn_mul_m_hoare sk_inv sz_rd); skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz hzrd_lt hzrd_eq hsok].
    split; first by rewrite /= hki_lt hzrd_lt.
    move=> _ [r0 r1 r2 r3] /= [[hr0 hr1] heq].
    rewrite /= hmem hsor hsos hskr hsd hsz hrm hki_lt hr0 hr1 hsok /=.
    by split; [exact hki_nz | rewrite heq hzrd_eq modzMmr].
  wp; skip => &hr [# hmem hsor hsos hskr hsd hsz hrm hki_lt hki_nz hs_lo hs_lt hs_eq hsok].
  simplify; rewrite /= hmem hsor hsos !protect_64E ?Array4.get_setE //=.
  rewrite ?ptr_add_0 (ptr_add_small out_rp0 8) 1,2:/# (ptr_add_small out_rp0 16) 1,2:/# (ptr_add_small out_rp0 24) 1,2:/#.
  rewrite (ptr_add_small out_sp0 8) 1,2:/# (ptr_add_small out_sp0 16) 1,2:/# (ptr_add_small out_sp0 24) 1,2:/#.
  have hrm' : val4 sr_val{hr}.[0] sr_val{hr}.[1] sr_val{hr}.[2] sr_val{hr}.[3] = r_math by exact hrm.
  rewrite !nz_mask_neg !or4_zero -!val4_eq0 hrm' hsok.
  have hok_eq :
    ((if val4 t0{hr} t1{hr} t2{hr} t3{hr} = 0 then W64.zero else W64.onew) `&`
     (if r_math = 0 then W64.zero else W64.onew) `&`
     (if 0 < k_raw /\ k_raw < N_256_val then W64.onew else W64.zero)) =
    (if valid_sig then W64.onew else W64.zero).
  - rewrite /valid_sig.
    case: (0 < k_raw /\ k_raw < N_256_val) => [hk_ok | hk_bad]; last by rewrite /= ?andw_zero_r; smt().
    have hkc_nz : kc <> 0 by rewrite /kc modz_small; smt().
    have hkc_inv := hki_nz hkc_nz.
    have hs_zero : val4 t0{hr} t1{hr} t2{hr} t3{hr} = 0 <=> (zc + r_math * dc) %% N_256_val = 0.
    + rewrite hs_eq; split => [h0 | h0]; last by rewrite -modzMmr h0 mulr0 mod0z.
      have hmul : (kc * ((val4_arr sk_inv{hr} * (zc + r_math * dc)) %% N_256_val)) %% N_256_val = 0
        by rewrite h0 mulr0 mod0z.
      move: hmul; rewrite modzMmr (_ : kc * (val4_arr sk_inv{hr} * (zc + r_math * dc)) = (val4_arr sk_inv{hr} * kc) * (zc + r_math * dc)) 1:/#.
      by rewrite -modzMml hkc_inv mul1r.
    rewrite hs_zero.
    case: (r_math = 0) => [hr0 | hrnz]; first by rewrite /= ?andw_zero_r ?W64.and0w ?andw_onew_r.
    case: ((zc + r_math * dc) %% N_256_val = 0) => [hs0 | hsnz]; first by rewrite /= ?andw_zero_r ?W64.and0w ?andw_onew_r.
    by have [-> ->] := hk_ok; rewrite /= ?andw_onew_r.
  rewrite hok_eq.
  have [hst_r [hst_s hst_fr]] := store8_disjoint32_spec m0 out_rp0 out_sp0
    (sr_val{hr}.[0] `&` (if valid_sig then W64.onew else W64.zero))
    (sr_val{hr}.[1] `&` (if valid_sig then W64.onew else W64.zero))
    (sr_val{hr}.[2] `&` (if valid_sig then W64.onew else W64.zero))
    (sr_val{hr}.[3] `&` (if valid_sig then W64.onew else W64.zero))
    (t0{hr} `&` (if valid_sig then W64.onew else W64.zero))
    (t1{hr} `&` (if valid_sig then W64.onew else W64.zero))
    (t2{hr} `&` (if valid_sig then W64.onew else W64.zero))
    (t3{hr} `&` (if valid_sig then W64.onew else W64.zero))
    hor hos hdisj.
  rewrite /store4 in hst_r; rewrite /store4 in hst_s; rewrite /store4 in hst_fr.
  split; [| split; [| by exact hst_fr]].
  - move=> hvs; have hvs' : valid_sig by exact hvs.
    rewrite hvs' /= ?andw_onew_r.
    move: hst_r hst_s; rewrite hvs' /= ?andw_onew_r => -> ->.
    rewrite hrm'.
    have [hk_pos [hk_lt [hr_nz hs_nz]]] := hvs'.
    have hkc_nz : kc <> 0 by rewrite /kc modz_small; smt().
    have hkc_s : (kc * val4 t0{hr} t1{hr} t2{hr} t3{hr}) %% N_256_val = (zc + r_math * dc) %% N_256_val.
    + rewrite hs_eq modzMmr (_ : kc * (val4_arr sk_inv{hr} * (zc + r_math * dc)) = (val4_arr sk_inv{hr} * kc) * (zc + r_math * dc)) 1:/#.
      by rewrite -modzMml (hki_nz hkc_nz) mul1r.
    have hs_pos : 0 < val4 t0{hr} t1{hr} t2{hr} t3{hr} < N_256_val.
    + have : val4 t0{hr} t1{hr} t2{hr} t3{hr} <> 0
        by apply/negP => h0; move: hkc_s; rewrite h0 mulr0 mod0z => heq; apply hs_nz; rewrite -heq.
      by smt().
    have hsh0 : W64.zero `<<` W8.of_int 1 = W64.zero
      by rewrite W64.to_uint_eq W64.to_uint_shl // W64.to_uint0.
    by rewrite hsh0 hkc_s; smt().
  - move=> hnvs; have hnvs' : !valid_sig by exact hnvs.
    rewrite hnvs' /= ?andw_zero_r.
    move: hst_r hst_s; rewrite hnvs' /= ?andw_zero_r val4_zero => -> -> /=.
    by rewrite W64.to_uint_eq W64.to_uint_shl // ?W64.to_uint1 !W64.of_uintK W64_mod /W.
qed.

lemma sfj_p256_sign_core_ct_x86_ll :
  islossless P256_point_ct.M.sfj_p256_sign_core_ct_x86.
proof.
  proc; wp.
  call fn_mul_m_ll; wp; call fn_sub_n_if_ge_ll; wp; call fn_mul_m_ll; wp.
  call safegcd62_modinv_ct_ll; wp; call fn_sub_n_if_ge_ll; wp.
  call scalar_mul_base_ct_core_ll; wp.
  do 3! (call fn_sub_n_if_ge_ll; wp).
  by skip.
qed.

lemma sfj_p256_sign_core_ct_x86_spec (m0 : global_mem_t)
    (out_rp0 out_sp0 kp0 dp0 zp0 tbl : W64.t) :
  valid_ptr32 out_rp0 => valid_ptr32 out_sp0 => disjoint32 out_rp0 out_sp0 =>
  valid_ptr32 kp0 => valid_ptr32 dp0 => valid_ptr32 zp0 =>
  valid_p256_booth_tbl m0 tbl =>
  phoare [ P256_point_ct.M.sfj_p256_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rp = out_rp0 /\ out_sp = out_sp0 /\
    kp = kp0 /\ dp = dp0 /\ zp = zp0 /\ g_ct_table = tbl ==>
    let k_raw = load4_val m0 kp0 in
    let dc = load4_val m0 dp0 %% N_256_val in
    let kc = k_raw %% N_256_val in
    let zc = load4_val m0 zp0 %% N_256_val in
    let r_math = p256_pt_x_int (P256.ec_mul kc G_P256) %% N_256_val in
    let valid_sig = (0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0) in
    let out_r = load4_val Glob.mem out_rp0 in
    let out_s = load4_val Glob.mem out_sp0 in
    (valid_sig =>
      res = W64.zero /\
      0 < out_r < N_256_val /\ 0 < out_s < N_256_val /\
      out_r = r_math /\
      (kc * out_s) %% N_256_val = (zc + out_r * dc) %% N_256_val) /\
    (!valid_sig =>
      res = W64.of_int 2 /\ out_r = 0 /\ out_s = 0) /\
    (forall j, !(W64.to_uint out_rp0 <= j < W64.to_uint out_rp0 + 32) =>
               !(W64.to_uint out_sp0 <= j < W64.to_uint out_sp0 + 32) =>
               Glob.mem.[j] = m0.[j])
  ] = 1%r.
proof.
  move=> hor hos hdisj hkp hdp hzp htbl.
  by conseq sfj_p256_sign_core_ct_x86_ll
            (sfj_p256_sign_core_ct_x86_hoare m0 out_rp0 out_sp0 kp0 dp0 zp0 tbl hor hos hdisj hkp hdp hzp htbl) => //.
qed.

(* --- End-to-End ECDSA Verification Link --- *)

lemma ecdsa_p256_verify_from_sign_eq (d k z r s s_inv : int) :
  0 < r < N_256_val =>
  0 < s < N_256_val =>
  (s_inv * s) %% N_256_val = 1 =>
  (k * s) %% N_256_val = (z + r * d) %% N_256_val =>
  r = p256_pt_x_int (P256.ec_mul k G_P256) %% N_256_val =>
  let Q = P256.ec_mul d G_P256 in
  let u1 = (z * s_inv) %% N_256_val in
  let u2 = (r * s_inv) %% N_256_val in
  let V = P256.ec_add (P256.ec_mul u1 G_P256) (P256.ec_mul u2 Q) in
  V <> ECInf /\ p256_pt_x_int V %% N_256_val = r.
proof.
  move=> hr hs hsinv hsign hr_x /=.
  have hQ_on : P256.on_curve (P256.ec_mul d G_P256) by exact (P256.ec_mul_on_curve d G_P256 G_P256_on_curve).
  have hV_eq : P256.ec_add (P256.ec_mul ((z * s_inv) %% N_256_val) G_P256)
                           (P256.ec_mul ((r * s_inv) %% N_256_val) (P256.ec_mul d G_P256)) =
               P256.ec_mul k G_P256.
  - rewrite -(P256.ec_mul_mul _ _ _ G_P256_on_curve) -(P256.ec_mul_add _ _ _ G_P256_on_curve).
    rewrite (G_P256_mul_mod ((z * s_inv) %% N_256_val + (r * s_inv) %% N_256_val * d)) (G_P256_mul_mod k).
    congr.
    have heq_mod : ((z * s_inv) %% N_256_val + (r * s_inv) %% N_256_val * d) %% N_256_val = ((z + r * d) * s_inv) %% N_256_val.
    + rewrite modzDml -modzDmr modzMml modzDmr.
      have -> : z * s_inv + r * s_inv * d = (z + r * d) * s_inv by ring.
      by done.
    rewrite heq_mod -modzMml -hsign modzMml.
    have -> : (k * s) * s_inv = k * (s_inv * s) by ring.
    by rewrite -modzMmr hsinv mulz1.
  rewrite hV_eq; split; [| by exact/eq_sym/hr_x].
  apply/negP => hk_inf; move: hr_x.
  by rewrite hk_inf /=; smt().
qed.

lemma sfj_p256_sign_core_ecdsa_verify_spec (m0 : global_mem_t)
    (out_rp0 out_sp0 kp0 dp0 zp0 tbl : W64.t) :
  valid_ptr32 out_rp0 => valid_ptr32 out_sp0 => disjoint32 out_rp0 out_sp0 =>
  valid_ptr32 kp0 => valid_ptr32 dp0 => valid_ptr32 zp0 =>
  valid_p256_booth_tbl m0 tbl =>
  phoare [ P256_point_ct.M.sfj_p256_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rp = out_rp0 /\ out_sp = out_sp0 /\
    kp = kp0 /\ dp = dp0 /\ zp = zp0 /\ g_ct_table = tbl ==>
    res = W64.zero =>
    let Q = P256.ec_mul (load4_val m0 dp0) G_P256 in
    let z_val = load4_val m0 zp0 in
    let r = load4_val Glob.mem out_rp0 in
    let s = load4_val Glob.mem out_sp0 in
    forall s_inv, (s_inv * s) %% N_256_val = 1 =>
    let u1 = (z_val * s_inv) %% N_256_val in
    let u2 = (r * s_inv) %% N_256_val in
    let V = P256.ec_add (P256.ec_mul u1 G_P256) (P256.ec_mul u2 Q) in
    0 < r < N_256_val /\ 0 < s < N_256_val /\
    V <> ECInf /\ p256_pt_x_int V %% N_256_val = r
  ] = 1%r.
proof.
  move=> hor hos hdisj hkp hdp hzp htbl.
  conseq sfj_p256_sign_core_ct_x86_ll
         (sfj_p256_sign_core_ct_x86_hoare m0 out_rp0 out_sp0 kp0 dp0 zp0 tbl hor hos hdisj hkp hdp hzp htbl).
  move=> &hr _ res1 m1 /=; split => [[_ hH] | hH]; first by exact hH.
  split; [| exact hH].
  pose k_raw := load4_val m0 kp0.
  pose dc := load4_val m0 dp0 %% N_256_val.
  pose kc := k_raw %% N_256_val.
  pose zc := load4_val m0 zp0 %% N_256_val.
  pose r_math := p256_pt_x_int (P256.ec_mul kc G_P256) %% N_256_val.
  move: hH => [hok [hnok _]] hres0 s_inv hsinv.
  have hvs : 0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0.
  - have [// | hbad] : (0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0) \/
                       !(0 < k_raw /\ k_raw < N_256_val /\ r_math <> 0 /\ (zc + r_math * dc) %% N_256_val <> 0) by smt().
    have [hres2 _] := hnok hbad.
    by move: hres0; rewrite hres2 w64_2_neq0.
  have [_ [hr_b [hs_b [hr_eq hsign]]]] := hok hvs.
  have hQ_mod : P256.ec_mul (load4_val m0 dp0) G_P256 = P256.ec_mul dc G_P256 by rewrite /dc G_P256_mul_mod.
  have hz_mod : (load4_val m0 zp0 * s_inv) %% N_256_val = (zc * s_inv) %% N_256_val by rewrite /zc modzMml.
  have hsign' : (kc * load4_val m1 out_sp0) %% N_256_val = (zc + load4_val m1 out_rp0 * dc) %% N_256_val by exact hsign.
  have [hV_neq hV_x] := ecdsa_p256_verify_from_sign_eq dc kc zc (load4_val m1 out_rp0) (load4_val m1 out_sp0) s_inv hr_b hs_b hsinv hsign' hr_eq.
  by rewrite hQ_mod hz_mod /=; split; [exact hr_b | split; [exact hs_b | split; [exact hV_neq | exact hV_x]]].
qed.

end section P256_M3.
