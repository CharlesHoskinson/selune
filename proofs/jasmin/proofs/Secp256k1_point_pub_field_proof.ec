(* Layer A & Layer B Verification for secp256k1_point_pub (x86-64 typing) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array5 Array6 Array8 Common Primes SafeGCDPoly SafeGCD SafeGCDWords SafeGCDVar.
require import Secp256k1_fp Secp256k1_fp_proof Secp256k1_fp_sqrt_proof Secp256k1_fp_inv_proof.
require import Secp256k1_fn Secp256k1_fn_proof Secp256k1_fn_inv_proof.
require import EllipticCurve Secp256k1_curve Secp256k1_glv Secp256k1_point_pub.

import Ring.IntID IntOrder Bigint.

section K1PubM1a.

lemma P_K1_eq : P_K1 = P_K1_val by rewrite /P_K1 /P_K1_val /W4 /W3 /W2 /W.
lemma N_K1_eq : N_K1 = N_K1_val by rewrite /N_K1 /N_K1_val /C_N_K1 /W4 /W3 /W2 /W.

local lemma hoare_ll_phoare_true : true by done.

(* Convert phoare with precondition P to hoare by case split *)
local lemma array4_copy_4 (dst src : W64.t Array4.t) :
  (forall i, 0 <= i < 4 => dst.[i] = src.[i]) =>
  val4_arr dst = val4_arr src.
proof.
  move=> h; rewrite /val4_arr /val4.
  by rewrite (h 0 _) // (h 1 _) // (h 2 _) // (h 3 _) //.
qed.

local lemma array4_ext_4 (dst src : W64.t Array4.t) :
  (forall i, 0 <= i < 4 => dst.[i] = src.[i]) =>
  dst = src.
proof.
  by move=> h; apply Array4.ext_eq => i hi; exact (h i hi).
qed.

(* ============================================================================ *)
(* Layer A1: Procs Identical to Secp256k1_fp / Secp256k1_fn                     *)
(* ============================================================================ *)

local lemma mulx_u64_equiv :
  equiv [ Secp256k1_point_pub.M.mulx_u64 ~ Secp256k1_fp.M.mulx_u64 :
    ={m_rdx, x} ==> ={res} ].
proof. by proc; sim. qed.

local lemma mulx_u64_fn_equiv :
  equiv [ Secp256k1_point_pub.M.mulx_u64 ~ Secp256k1_fn.M.mulx_u64 :
    ={m_rdx, x} ==> ={res} ].
proof. by proc; sim. qed.

lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.mulx_u64 :
    m_rdx = m0 /\ x = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  bypr => &m; split; [smt() | move=> [hm hx]].
  have -> :
    Pr[Secp256k1_point_pub.M.mulx_u64(m_rdx{m}, x{m}) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0] =
    Pr[Secp256k1_fp.M.mulx_u64(m0, x0) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0].
  - by byequiv mulx_u64_equiv => //; rewrite hm hx.
  by byphoare (Secp256k1_fp_proof.mulx_u64_spec m0 x0).
qed.

local lemma fp_canon_equiv :
  equiv [ Secp256k1_point_pub.M.fp_canon ~ Secp256k1_fp.M.fp_canon :
    ={a} ==> ={res} ].
proof. by proc; sim. qed.

lemma fp_canon_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = val4_arr a0 %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split => // ha.
  have -> :
    Pr[Secp256k1_point_pub.M.fp_canon(a{m}) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1] =
    Pr[Secp256k1_fp.M.fp_canon(a0) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1].
  - by byequiv fp_canon_equiv => //; rewrite ha.
  by byphoare (Secp256k1_fp_proof.fp_canon_spec a0).
qed.

lemma fp_canon_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = val4_arr a0 %% P_K1_val
  ].
proof. by conseq (fp_canon_spec a0). qed.

local lemma fn_canon_equiv :
  equiv [ Secp256k1_point_pub.M.fn_canon ~ Secp256k1_fn.M.fn_canon :
    ={a} ==> ={res} ].
proof. by proc; sim. qed.

lemma fn_canon_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fn_canon :
    a = a0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val4_arr a0 %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split => // ha.
  have -> :
    Pr[Secp256k1_point_pub.M.fn_canon(a{m}) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val4_arr a0 %% N_K1] =
    Pr[Secp256k1_fn.M.fn_canon(a0) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val4_arr a0 %% N_K1].
  - by byequiv fn_canon_equiv => //; rewrite ha.
  by byphoare (Secp256k1_fn_proof.fn_canon_spec a0).
qed.

lemma fn_canon_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fn_canon :
    a = a0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val4_arr a0 %% N_K1_val
  ].
proof. by conseq (fn_canon_spec a0). qed.

lemma fn_canon_ll : islossless Secp256k1_point_pub.M.fn_canon.
proof. by proc; islossless. qed.

local lemma fn_reduce512_equiv :
  equiv [ Secp256k1_point_pub.M.fn_reduce512 ~ Secp256k1_fn.M.fn_reduce512 :
    ={r} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_pub.M.mulx_u64 Secp256k1_fn.M.mulx_u64.
  call fn_canon_equiv; by sim.
qed.

lemma fn_reduce512_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_point_pub.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val8_arr r_in %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split => // hr.
  have -> :
    Pr[Secp256k1_point_pub.M.fn_reduce512(r{m}) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val8_arr r_in %% N_K1] =
    Pr[Secp256k1_fn.M.fn_reduce512(r_in) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val8_arr r_in %% N_K1].
  - by byequiv fn_reduce512_equiv => //; rewrite hr.
  by byphoare (Secp256k1_fn_proof.fn_reduce512_spec r_in).
qed.

local lemma fn_reduce512_hoare (r_in : W64.t Array8.t) :
  hoare [ Secp256k1_point_pub.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val8_arr r_in %% N_K1_val
  ].
proof. by conseq (fn_reduce512_spec r_in). qed.

local lemma fp_reduce512_lazy_equiv :
  equiv [ Secp256k1_point_pub.M.fp_reduce512_lazy ~ Secp256k1_fp.M.fp_reduce512 :
    ={r} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc.
  ecall {2} (Secp256k1_fp_proof.fp_canon_spec out{2}).
  conseq (: ={r} ==> ={out}) => //=.
  - by move=> &1 &2 _ out_L out_R -> result [hres heq]; split; [exact hres | rewrite heq].
  inline Secp256k1_point_pub.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_reduce512_lazy_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_point_pub.M.fp_reduce512_lazy :
    r = r_in ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = val8_arr r_in %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; [by [] | move=> hr].
  have -> :
    Pr[Secp256k1_point_pub.M.fp_reduce512_lazy(r{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = val8_arr r_in %% P_K1] =
    Pr[Secp256k1_fp.M.fp_reduce512(r_in) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val8_arr r_in %% P_K1].
  - byequiv fp_reduce512_lazy_equiv; first by rewrite hr.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val8_arr r_in) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_reduce512_spec r_in).
qed.

local lemma fp_add_lazy_equiv :
  equiv [ Secp256k1_point_pub.M.fp_add_lazy ~ Secp256k1_fp.M.fp_add_inner :
    ={a, b} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc.
  ecall {2} (Secp256k1_fp_proof.fp_canon_spec a{2}).
  conseq (: ={a, b} ==> ={a}) => //=.
  - by move=> &1 &2 _ a_L a_R -> result [hres heq]; split; [exact hres | rewrite heq].
  by sim.
qed.

lemma fp_add_lazy_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr a0 + val4_arr b0) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; [by [] | move=> [ha hb]].
  have -> :
    Pr[Secp256k1_point_pub.M.fp_add_lazy(a{m}, b{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr a0 + val4_arr b0) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_add_inner(a0, b0) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% P_K1].
  - byequiv fp_add_lazy_equiv; first by rewrite ha hb.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr a0 + val4_arr b0) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_add_inner_spec a0 b0).
qed.

lemma fp_sub_lazy_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_sub_lazy :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr a0 - val4_arr b0) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; proc; wp; skip => />.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hc1 := sub4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: hc1;
  case (sbb_64 a0.[0] b0.[0] false) => c1 d0 /=;
  case (sbb_64 a0.[1] b0.[1] c1) => c2 d1 /=;
  case (sbb_64 a0.[2] b0.[2] c2) => c3 d2 /=;
  case (sbb_64 a0.[3] b0.[3] c3) => bf1 d3 /= heq1.
  have hc2 := sub4_chain d0 d1 d2 d3
                (if bf1 then W64.of_int K1_P_C else W64.zero)
                W64.zero W64.zero W64.zero false.
  move: hc2;
  case (sbb_64 d0 (if bf1 then W64.of_int K1_P_C else W64.zero) false) => e1 u0 /=;
  case (sbb_64 d1 W64.zero e1) => e2 u1 /=;
  case (sbb_64 d2 W64.zero e2) => e3 u2 /=;
  case (sbb_64 d3 W64.zero e3) => bf2 u3 /= heq2.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hd_bnd := val4_bounds d0 d1 d2 d3; have hu_bnd := val4_bounds u0 u1 u2 u3.
  have hm1 : W64.to_uint (if bf1 then W64.of_int K1_P_C else W64.zero) = b2i bf1 * K1_P_C.
  - by case bf1; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have heq1' : val4 d0 d1 d2 d3 - W4 * b2i bf1 = val4_arr a0 - val4_arr b0.
  - by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have heq2' : val4 u0 u1 u2 u3 - W4 * b2i bf2 = val4 d0 d1 d2 d3 - b2i bf1 * K1_P_C.
  - by move: heq2; rewrite /val4 !W64.to_uint0 b2i0 /= hm1; smt().
  have hbf2_imp : bf2 => bf1.
  - move=> h; move: heq2'; rewrite h b2i1 /=; case bf1 => //=; smt().
  have hsub0_no_ovf : bf2 => K1_P_C <= W64.to_uint u0.
  - move=> h; have h1 := hbf2_imp h.
    have hu_ge : W4 - K1_P_C <= val4 u0 u1 u2 u3 by move: heq2' hd_bnd; rewrite h h1 b2i1 /=; smt().
    have ? := to_uint_bound u1; have ? := to_uint_bound u2; have ? := to_uint_bound u3.
    move: hu_ge; rewrite /val4 /W4 /W3 /W2 /W; smt().
  have hfinal_val :
    val4 (u0 - (if bf2 then W64.of_int K1_P_C else W64.zero)) u1 u2 u3 =
    val4_arr a0 - val4_arr b0 + (b2i bf1 + b2i bf2) * P_K1.
  - case bf2 => hbf2.
    + have h0 : W64.to_uint (u0 - W64.of_int K1_P_C) = W64.to_uint u0 - K1_P_C.
      * rewrite W64.to_uintB ?W64.uleE hKc; [exact (hsub0_no_ovf hbf2) | done].
      rewrite /val4 h0 /P_K1; move: heq1' heq2'; rewrite hbf2 (hbf2_imp hbf2) !b2i1 /=; smt().
    + have ->: u0 - W64.zero = u0
        by rewrite W64.to_uint_eq W64.to_uintB ?W64.uleE W64.to_uint0 /=; smt(to_uint_bound).
      rewrite /val4; move: heq1' heq2'; rewrite hbf2 b2i0 /= /P_K1; smt().
  have hval_res :
    val4_arr a0.[0 <- d0].[1 <- d1].[2 <- d2].[3 <- d3].[0 <- u0].[1 <- u1].[2 <- u2].[3 <- u3]
      .[0 <- u0 - (if bf2 then W64.of_int K1_P_C else W64.zero)] =
    val4 (u0 - (if bf2 then W64.of_int K1_P_C else W64.zero)) u1 u2 u3
    by rewrite /val4_arr !get_setE //=.
  rewrite hval_res.
  split; first by smt(val4_bounds).
  rewrite hfinal_val.
  have -> : (val4_arr a0 - val4_arr b0 + (b2i bf1 + b2i bf2) * P_K1) =
            (val4_arr a0 - val4_arr b0) + (b2i bf1 + b2i bf2) * P_K1 by ring.
  by rewrite modzMDr.
qed.

local lemma fp_mul_s_equiv :
  equiv [ Secp256k1_point_pub.M.fp_mul_s ~ Secp256k1_fp.M.fp_mul_stack :
    ={a, b} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc; call fp_reduce512_lazy_equiv.
  inline Secp256k1_point_pub.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_mul_s_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; [by [] | move=> [ha hb]].
  have -> :
    Pr[Secp256k1_point_pub.M.fp_mul_s(a{m}, b{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr aa * val4_arr bb) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_mul_stack(aa, bb) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr aa * val4_arr bb) %% P_K1].
  - byequiv fp_mul_s_equiv; first by rewrite ha hb.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr aa * val4_arr bb) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_sqrt_proof.fp_mul_stack_spec aa bb).
qed.

lemma fp_mul_s_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val
  ].
proof. by conseq (fp_mul_s_spec aa bb). qed.

lemma fp_mul_s_ll : islossless Secp256k1_point_pub.M.fp_mul_s.
proof. by proc; inline Secp256k1_point_pub.M.fp_reduce512_lazy Secp256k1_point_pub.M.mulx_u64; islossless. qed.

local lemma fp_sqr_lazy_equiv :
  equiv [ Secp256k1_point_pub.M.fp_sqr_lazy ~ Secp256k1_fp.M.fp_sqr_inner :
    ={a} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc; call fp_reduce512_lazy_equiv.
  inline Secp256k1_point_pub.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_sqr_lazy_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_sqr_lazy :
    a = aa ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr aa) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; [by [] | move=> ha].
  have -> :
    Pr[Secp256k1_point_pub.M.fp_sqr_lazy(a{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr aa * val4_arr aa) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_sqr_inner(aa) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr aa * val4_arr aa) %% P_K1].
  - byequiv fp_sqr_lazy_equiv; first by rewrite ha.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr aa * val4_arr aa) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_sqr_inner_spec aa).
qed.

lemma fp_sqr_lazy_hoare (aa : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_sqr_lazy :
    a = aa ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr aa) %% P_K1_val
  ].
proof. by conseq (fp_sqr_lazy_spec aa). qed.

lemma fp_sqr_lazy_ll : islossless Secp256k1_point_pub.M.fp_sqr_lazy.
proof. by proc; inline Secp256k1_point_pub.M.fp_reduce512_lazy Secp256k1_point_pub.M.mulx_u64; islossless. qed.

lemma fp_dbl_lazy_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_dbl_lazy :
    a = a0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (2 * val4_arr a0) %% P_K1_val
  ] = 1%r.
proof.
  proc; wp; skip => />.
  rewrite !set0_64E /=.
  have hc1 := add4_chain a0.[0] a0.[1] a0.[2] a0.[3] a0.[0] a0.[1] a0.[2] a0.[3] false.
  move: hc1;
  case (ADCX_64 a0.[0] a0.[0] false) => c1 s0 /=;
  case (ADCX_64 a0.[1] a0.[1] c1) => c2 s1 /=;
  case (ADCX_64 a0.[2] a0.[2] c2) => c3 s2 /=;
  case (ADCX_64 a0.[3] a0.[3] c3) => cf1 s3 /= heq1.
  have hc2 := add4_chain s0 s1 s2 s3
                (if cf1 then W64.of_int K1_P_C else W64.zero)
                W64.zero W64.zero W64.zero false.
  move: hc2;
  case (ADCX_64 s0 (if cf1 then W64.of_int K1_P_C else W64.zero) false) => d1 t0 /=;
  case (ADCX_64 s1 W64.zero d1) => d2 t1 /=;
  case (ADCX_64 s2 W64.zero d2) => d3 t2 /=;
  case (ADCX_64 s3 W64.zero d3) => cf2 t3 /= heq2.
  have ha_bnd := val4_arr_bounds a0.
  have hs_bnd := val4_bounds s0 s1 s2 s3; have ht_bnd := val4_bounds t0 t1 t2 t3.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hm1 : W64.to_uint (if cf1 then W64.of_int K1_P_C else W64.zero) = b2i cf1 * K1_P_C.
  - by case cf1; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have heq1' : val4 s0 s1 s2 s3 + W4 * b2i cf1 = 2 * val4_arr a0.
  - by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have heq2' : val4 t0 t1 t2 t3 + W4 * b2i cf2 = val4 s0 s1 s2 s3 + b2i cf1 * K1_P_C.
  - by move: heq2; rewrite /val4 !W64.to_uint0 b2i0 /= hm1; smt().
  have hcf2_imp : cf2 => cf1.
  - move=> h; move: heq2'; rewrite h b2i1 /=; case cf1 => //=; smt().
  have hadd0_no_ovf : cf2 => W64.to_uint t0 + K1_P_C < W.
  - move=> h; have h1 := hcf2_imp h.
    have ht_small : val4 t0 t1 t2 t3 < K1_P_C by move: heq2'; rewrite h h1 b2i1 /=; smt().
    have ? : W64.to_uint t0 <= val4 t0 t1 t2 t3.
    + have ? := to_uint_bound t1; have ? := to_uint_bound t2; have ? := to_uint_bound t3.
      rewrite /val4 /W3 /W2 /W; smt().
    rewrite /W; smt().
  have hfinal_val :
    val4 (t0 + (if cf2 then W64.of_int K1_P_C else W64.zero)) t1 t2 t3 =
    2 * val4_arr a0 - (b2i cf1 + b2i cf2) * P_K1.
  - case cf2 => hcf2.
    + have h0 : W64.to_uint (t0 + W64.of_int K1_P_C) = W64.to_uint t0 + K1_P_C.
      * rewrite add64_eq; [rewrite hKc; exact (hadd0_no_ovf hcf2) | rewrite hKc //].
      rewrite /val4 h0 /P_K1; move: heq1' heq2'; rewrite hcf2 (hcf2_imp hcf2) !b2i1 /=; smt().
    + rewrite W64.addr0_s /val4; move: heq1' heq2'; rewrite hcf2 b2i0 /= /P_K1; smt().
  have hval_res :
    val4_arr a0.[0 <- s0].[1 <- s1].[2 <- s2].[3 <- s3].[0 <- t0].[1 <- t1].[2 <- t2].[3 <- t3]
      .[0 <- t0 + (if cf2 then W64.of_int K1_P_C else W64.zero)] =
    val4 (t0 + (if cf2 then W64.of_int K1_P_C else W64.zero)) t1 t2 t3
    by rewrite /val4_arr !get_setE //=.
  rewrite hval_res.
  split; first by smt(val4_bounds).
  rewrite -P_K1_eq hfinal_val.
  have -> : (2 * val4_arr a0 - (b2i cf1 + b2i cf2) * P_K1) =
            (2 * val4_arr a0) + (-(b2i cf1 + b2i cf2)) * P_K1 by ring.
  by rewrite modzMDr.
qed.

lemma fn_mul_s_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fn_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% N_K1_val
  ].
proof.
  proc.
  seq 36 : (a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\ b = bb /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint aa.[0] * val4_arr bb).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /=.
    have hm := row0_mul_eq aa.[0] bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[0] bb.[0]) => hi0 r0 /=;
    case (MULX_64 aa.[0] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 r1 /=;
    case (MULX_64 aa.[0] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 aa.[0] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ heq].
    by rewrite /val4_arr heq.
  seq 38 : (a2 = aa.[2] /\ a3 = aa.[3] /\ b = bb /\
            W64.to_uint r.[0] + W * val5 r.[1] r.[2] r.[3] r.[4] r.[5] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1]) * val4_arr bb).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] aa.[1]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[1] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[1] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[2] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[1] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[3] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[1] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[4] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[1] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (a3 = aa.[3] /\ b = bb /\
            W64.to_uint r.[0] + W * W64.to_uint r.[1] + W2 * val5 r.[2] r.[3] r.[4] r.[5] r.[6] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1] + W2 * W64.to_uint aa.[2]) * val4_arr bb).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[2] r{hr}.[3] r{hr}.[4] r{hr}.[5] aa.[2]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[2] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[2] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[3] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[2] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[4] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[2] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[5] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[2] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _13 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (val8_arr r = val4_arr aa * val4_arr bb).
  - inline Secp256k1_point_pub.M.mulx_u64; wp; skip => /> &hr hrow2.
    rewrite !set0_64E /= /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[3] r{hr}.[4] r{hr}.[5] r{hr}.[6] aa.[3]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[3] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[3] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[4] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[3] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[5] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[3] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[6] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[3] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _18 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
    move: heq hrow2; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  ecall (fn_reduce512_hoare r); skip => /> &hr hprod out _ _ ->.
  by rewrite hprod.
qed.

lemma fn_mul_s_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fn_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% N_K1_val
  ] = 1%r.
proof.
  conseq (: true ==> true) (fn_mul_s_hoare aa bb) => //.
  by proc; inline *; islossless.
qed.

(* ============================================================================ *)
(* Layer A2: New Field & Scalar Procs in Secp256k1_point_pub                  *)
(* ============================================================================ *)

lemma fp_is_zero_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_is_zero :
    a = a0 ==>
    (res = W64.zero <=> val4_arr a0 %% P_K1_val = 0)
  ] = 1%r.
proof.
  proc; wp; skip => />.
  rewrite !set0_64E /=.
  have hc := add4_chain a0.[0] a0.[1] a0.[2] a0.[3]
               (W64.of_int K1_P_C) W64.zero W64.zero W64.zero false.
  move: hc;
  case (ADCX_64 a0.[0] (W64.of_int K1_P_C) false) => c1 t0 /=;
  case (ADCX_64 a0.[1] W64.zero c1) => c2 t1 /=;
  case (ADCX_64 a0.[2] W64.zero c2) => c3 t2 /=;
  case (ADCX_64 a0.[3] W64.zero c3) => cf t3 /= heq.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have heq' : val4 t0 t1 t2 t3 + W4 * b2i cf = val4_arr a0 + K1_P_C
    by move: heq; rewrite /val4 !W64.to_uint0 ?hKc b2i0 /= /val4_arr; smt().
  have ha_bnd := val4_arr_bounds a0; have ht_bnd := val4_bounds t0 t1 t2 t3.
  pose u0 := if cf then t0 else a0.[0].
  pose u1 := if cf then t1 else a0.[1].
  pose u2 := if cf then t2 else a0.[2].
  pose u3 := if cf then t3 else a0.[3].
  have hu_val : val4 u0 u1 u2 u3 = val4_arr a0 %% P_K1_val.
  - rewrite -P_K1_eq; rewrite /u0 /u1 /u2 /u3.
    case (cf) => hcf /=; [move: heq'; rewrite hcf b2i1 /P_K1 /= | move: heq'; rewrite hcf b2i0 /P_K1 /=].
    + move=> h; have ->: val4 t0 t1 t2 t3 = val4_arr a0 + (-1) * (W4 - K1_P_C) by smt().
      rewrite -{1}(modz_small (val4_arr a0 + (-1) * (W4 - K1_P_C)) (W4 - K1_P_C)); first by smt().
      by rewrite modzMDr.
    + by move=> h; rewrite modz_small 1:/# /val4_arr.
  have ->: ((u0 `|` u1) `|` (u2 `|` u3)) = (u0 `|` u1 `|` u2 `|` u3)
    by apply W64.wordP => k hk; rewrite !W64.orwE; smt().
  by rewrite or4_zero -val4_eq0 hu_val.
qed.

lemma fp_eq_ll : islossless Secp256k1_point_pub.M.fp_eq.
proof.
  proc; wp; inline Secp256k1_point_pub.M.fp_canon; wp.
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | by wp; skip => />; smt()].
qed.

lemma fp_eq_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_eq :
    a = a0 /\ b = b0 ==>
    (res = W64.zero <=> val4_arr a0 %% P_K1_val = val4_arr b0 %% P_K1_val)
  ].
proof.
  proc; wp.
  ecall (fp_canon_hoare cb); ecall (fp_canon_hoare ca).
  while (0 <= j <= 4 /\ a = a0 /\ b = b0 /\
         (forall k, 0 <= k < j => ca.[k] = a0.[k] /\ cb.[k] = b0.[k])).
  - wp; skip => /> &hr hj0 hj4 hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite !Array4.get_setE; smt()].
  wp; skip => &hr [-> ->].
  split; [smt() | move=> ca' cb' j' hcond [hjb [_ [_ heq]]]].
  have hj_4 : j' = 4 by smt().
  have hca_eq : val4_arr ca' = val4_arr a0 by apply array4_copy_4 => k hk; have := heq k _; smt().
  have hcb_eq : val4_arr cb' = val4_arr b0 by apply array4_copy_4 => k hk; have := heq k _; smt().
  split; [done | move=> _ ca1 [hca1_bd hca1]].
  split; [done | move=> _ cb1 [hcb1_bd hcb1]].
  rewrite hca_eq in hca1; rewrite hcb_eq in hcb1.
  have hx_eq : forall (x y : W64.t), (x `^` y = W64.zero) <=> (x = y).
  - move=> x y; split => [h0 | ->]; last by rewrite W64.xorwK.
    by rewrite W64.wordP => k hk; move: (W64.wordP (x `^` y) W64.zero) => [h _]; have := h h0 k hk; rewrite W64.xorwE W64.zerowE; smt().
  rewrite or4_zero !hx_eq -hca1 -hcb1.
  by split;
    [move=> [h0 [h1 [h2 h3]]]; rewrite /val4_arr /val4 h0 h1 h2 h3 |
     move=> hval; move: hval; rewrite /val4_arr; exact (val4_inj ca1.[0] ca1.[1] ca1.[2] ca1.[3] cb1.[0] cb1.[1] cb1.[2] cb1.[3])].
qed.

lemma fp_eq_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_eq :
    a = a0 /\ b = b0 ==>
    (res = W64.zero <=> val4_arr a0 %% P_K1_val = val4_arr b0 %% P_K1_val)
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fp_eq_hoare a0 b0) => //; exact fp_eq_ll.
qed.

lemma u256_lt_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.u256_lt :
    a = a0 /\ b = b0 ==>
    res = (if val4_arr a0 < val4_arr b0 then W64.one else W64.zero)
  ] = 1%r.
proof.
  proc; wp; skip => />.
  have hc := sub4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: hc;
  case (sbb_64 a0.[0] b0.[0] false) => c1 d0 /=;
  case (sbb_64 a0.[1] b0.[1] c1) => c2 d1 /=;
  case (sbb_64 a0.[2] b0.[2] c2) => c3 d2 /=;
  case (sbb_64 a0.[3] b0.[3] c3) => cf d3 /= heq.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hd_bnd := val4_bounds d0 d1 d2 d3.
  have heq' : val4 d0 d1 d2 d3 - W4 * b2i cf = val4_arr a0 - val4_arr b0
    by move: heq; rewrite b2i0 /= /val4_arr; smt().
  by case (cf) => hcf /=; [move: heq'; rewrite hcf b2i1 /=; smt() | move: heq'; rewrite hcf b2i0 /=; smt()].
qed.

local lemma shrd1_eq_or (hi lo : W64.t) :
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

local lemma shrd1_val (hi lo : W64.t) :
  W64.to_uint (SHRD_64 lo hi (W8.of_int 1)).`6 =
  W64.to_uint lo %/ 2 + (W64.to_uint hi %% 2) * (W %/ 2).
proof.
  rewrite shrd1_eq_or.
  have hdisj : (lo `>>` W8.of_int 1) `&` (hi `<<` W8.of_int 63) = W64.zero
    by rewrite (W64.shr_shrw 1 lo _) 1:// (W64.shl_shlw 63 hi _) 1://; apply W64.shrw_shlw_disjoint.
  rewrite (W64.to_uint_orw_disjoint _ _ hdisj) W64.shr_div_le // expr1.
  rewrite (W64.shl_shlw 63 hi _) 1:// W64.to_uint_shl // W64_mod.
  have h2_63 : 2 ^ 63 = W %/ 2 by rewrite /W.
  rewrite h2_63; have := divz_eq (W64.to_uint hi) 2; have := to_uint_bound hi; rewrite /W; smt(modzMDr).
qed.

lemma fp_half_lazy_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_half_lazy :
    a = a0 ==>
    0 <= val4_arr res < W4 /\
    (2 * val4_arr res) %% P_K1_val = val4_arr a0 %% P_K1_val
  ] = 1%r.
proof.
  proc; wp; skip => />.
  rewrite !set0_64E /=.
  pose hbit := a0.[0] `&` W64.one.
  have hmask1 : W64.one = W64.of_int (2 ^ 1 - 1)
    by rewrite W64.to_uint_eq W64.to_uint1 W64.of_uintK /=.
  have hh_bit : hbit = W64.zero \/ hbit = W64.one.
  - case: (W64.to_uint a0.[0] %% 2 = 0) => [h0 | h1].
    + left; apply W64.to_uint_eq; rewrite /hbit hmask1 W64.to_uint_and_mod // expr1 W64.to_uint0 h0.
    + right; apply W64.to_uint_eq; rewrite /hbit hmask1 W64.to_uint_and_mod // expr1 W64.to_uint1; smt(modz_cmp).
  have hzero_iff : (hbit = W64.zero) <=> (W64.to_uint a0.[0] %% 2 = 0)
    by rewrite /hbit hmask1 W64.to_uint_eq W64.to_uint_and_mod // expr1 W64.to_uint0.
  have hodd : -hbit = (if W64.to_uint a0.[0] %% 2 = 0 then W64.zero else W64.onew)
    by rewrite (neg_bit_mask hbit hh_bit) hzero_iff //.
  pose b0 := (SHRD_64 a0.[0] a0.[1] (W8.of_int 1)).`6.
  pose b1 := (SHRD_64 a0.[1] a0.[2] (W8.of_int 1)).`6.
  pose b2 := (SHRD_64 a0.[2] a0.[3] (W8.of_int 1)).`6.
  pose b3 := a0.[3] `>>` W8.of_int 1.
  have hb_val : 2 * val4 b0 b1 b2 b3 + W64.to_uint a0.[0] %% 2 = val4_arr a0 /\
                0 <= val4 b0 b1 b2 b3 < W4 %/ 2.
  - have h0 := shrd1_val a0.[1] a0.[0]; have h1 := shrd1_val a0.[2] a0.[1]; have h2 := shrd1_val a0.[3] a0.[2].
    have h3 : W64.to_uint b3 = W64.to_uint a0.[3] %/ 2 by rewrite /b3 W64.shr_div_le // expr1.
    have ha0_b := to_uint_bound a0.[0]; have ha1_b := to_uint_bound a0.[1];
    have ha2_b := to_uint_bound a0.[2]; have ha3_b := to_uint_bound a0.[3].
    rewrite /val4_arr /val4 -/b0 -/b1 -/b2 h0 h1 h2 h3 /W4 /W3 /W2 /W; smt().
  have hm0_val : W64.to_uint (W64.of_int 18446744071562067480 `&` (-hbit)) =
                 (if W64.to_uint a0.[0] %% 2 = 0 then 0 else 18446744071562067480).
  - rewrite hodd; case (W64.to_uint a0.[0] %% 2 = 0) => _;
      [by rewrite andw_zero_r W64.to_uint0 | by rewrite andw_onew_r W64.of_uintK W64_mod /W].
  have hm1_val : W64.to_uint (W64.of_int 18446744073709551615 `&` (-hbit)) =
                 (if W64.to_uint a0.[0] %% 2 = 0 then 0 else 18446744073709551615).
  - rewrite hodd; case (W64.to_uint a0.[0] %% 2 = 0) => _;
      [by rewrite andw_zero_r W64.to_uint0 | by rewrite andw_onew_r W64.of_uintK W64_mod /W].
  have hm3_val : W64.to_uint (W64.of_int 9223372036854775807 `&` (-hbit)) =
                 (if W64.to_uint a0.[0] %% 2 = 0 then 0 else 9223372036854775807).
  - rewrite hodd; case (W64.to_uint a0.[0] %% 2 = 0) => _;
      [by rewrite andw_zero_r W64.to_uint0 | by rewrite andw_onew_r W64.of_uintK W64_mod /W].
  rewrite -/b0 -/b1 -/b2 -/b3 -/hbit.
  have hc := add4_chain b0 b1 b2 b3
               (W64.of_int 18446744071562067480 `&` (-hbit))
               (W64.of_int 18446744073709551615 `&` (-hbit))
               (W64.of_int 18446744073709551615 `&` (-hbit))
               (W64.of_int 9223372036854775807 `&` (-hbit)) false.
  move: hc.
  case (ADCX_64 b0 (W64.of_int 18446744071562067480 `&` (-hbit)) false) => c1 r0 /=;
  case (ADCX_64 b1 (W64.of_int 18446744073709551615 `&` (-hbit)) c1) => c2 r1 /=;
  case (ADCX_64 b2 (W64.of_int 18446744073709551615 `&` (-hbit)) c2) => c3 r2 /=;
  case (ADCX_64 b3 (W64.of_int 9223372036854775807 `&` (-hbit)) c3) => cf r3 /= heq.
  have hr_bnd := val4_bounds r0 r1 r2 r3.
  have hcf0 : !cf.
  - move: heq; rewrite /val4 hm0_val hm1_val hm3_val b2i0 /=.
    case (W64.to_uint a0.[0] %% 2 = 0) => _;
      [move=> h; case (cf) => hcf //; move: h hb_val hr_bnd; rewrite hcf b2i1 /W4 /W3 /W2 /W; smt() |
       move=> h; case (cf) => hcf //; move: h hb_val hr_bnd; rewrite hcf b2i1 /W4 /W3 /W2 /W; smt()].
  have hr_val : val4 r0 r1 r2 r3 = val4 b0 b1 b2 b3 + (if W64.to_uint a0.[0] %% 2 = 0 then 0 else (P_K1_val + 1) %/ 2).
  - move: heq; rewrite /val4 hm0_val hm1_val hm3_val hcf0 b2i0 /P_K1_val /W4 /W3 /W2 /W /=.
    by case (W64.to_uint a0.[0] %% 2 = 0) => _ /=; smt().
  have hval_res :
    val4_arr a0.[0 <- r0].[1 <- r1].[2 <- r2].[3 <- r3] = val4 r0 r1 r2 r3
    by rewrite /val4_arr !get_setE //=.
  rewrite hval_res.
  split; first by smt(val4_bounds).
  rewrite hr_val.
  case (W64.to_uint a0.[0] %% 2 = 0) => [heven | hodd2];
    [by have ->: 2 * val4 b0 b1 b2 b3 = val4_arr a0 by smt() |].
  have hmod1 : W64.to_uint a0.[0] %% 2 = 1 by smt().
  have ->: 2 * (val4 b0 b1 b2 b3 + (P_K1_val + 1) %/ 2) = val4_arr a0 + 1 * P_K1_val
    by rewrite /P_K1_val; smt().
  by rewrite modzMDr.
qed.

lemma fp_cneg_canon_hoare (a0 : W64.t Array4.t) (ng0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.fp_cneg_canon :
    0 <= val4_arr a0 <= P_K1_val /\ a = a0 /\ neg = ng0 ==>
    0 <= val4_arr res <= P_K1_val /\
    val4_arr res = (if ng0 <> W64.zero then P_K1_val - val4_arr a0 else val4_arr a0)
  ].
proof.
  proc; wp; skip => &hr [ha [-> ->]].
  have hKc : W64.to_uint (W64.of_int 18446744069414583343) = 18446744069414583343
    by rewrite W64.of_uintK W64_mod /W.
  have hFF : W64.to_uint (W64.of_int 18446744073709551615) = W - 1
    by rewrite W64.of_uintK W64_mod /W.
  have hp_val :
    val4 (W64.of_int 18446744069414583343)
         (W64.of_int 18446744073709551615)
         (W64.of_int 18446744073709551615)
         (W64.of_int 18446744073709551615) = P_K1_val.
  - by rewrite /val4 hKc hFF /P_K1_val /W3 /W2 /W.
  have hc := sub4_chain
               (W64.of_int 18446744069414583343)
               (W64.of_int 18446744073709551615)
               (W64.of_int 18446744073709551615)
               (W64.of_int 18446744073709551615)
               a0.[0] a0.[1] a0.[2] a0.[3] false.
  move: hc;
  case (sbb_64 (W64.of_int 18446744069414583343) a0.[0] false) => c1 d0 /=;
  case (sbb_64 (W64.of_int 18446744073709551615) a0.[1] c1) => c2 d1 /=;
  case (sbb_64 (W64.of_int 18446744073709551615) a0.[2] c2) => c3 d2 /=;
  case (sbb_64 (W64.of_int 18446744073709551615) a0.[3] c3) => cf d3 /= heq.
  have hd_bnd := val4_bounds d0 d1 d2 d3.
  have hcf0 : !cf.
  - move: heq ha; rewrite hp_val b2i0 /= /val4_arr; smt().
  have hd_val : val4 d0 d1 d2 d3 = P_K1_val - val4_arr a0.
  - by move: heq; rewrite hp_val hcf0 !b2i0 /= /val4_arr; smt().
  have hval_res :
    val4_arr a0.[0 <- if !(TEST_64 ng0 ng0).`5 then d0 else a0.[0]]
               .[1 <- if !(TEST_64 ng0 ng0).`5 then d1 else a0.[1]]
               .[2 <- if !(TEST_64 ng0 ng0).`5 then d2 else a0.[2]]
               .[3 <- if !(TEST_64 ng0 ng0).`5 then d3 else a0.[3]] =
    val4 (if !(TEST_64 ng0 ng0).`5 then d0 else a0.[0])
         (if !(TEST_64 ng0 ng0).`5 then d1 else a0.[1])
         (if !(TEST_64 ng0 ng0).`5 then d2 else a0.[2])
         (if !(TEST_64 ng0 ng0).`5 then d3 else a0.[3])
    by rewrite /val4_arr !get_setE //=.
  rewrite hval_res test_self_zf; case (ng0 = W64.zero) => hng0 /=.
  - by rewrite -/(val4_arr a0); smt().
  - by rewrite hd_val /P_K1_val; smt().
qed.

lemma fp_cneg_canon_ll : islossless Secp256k1_point_pub.M.fp_cneg_canon.
proof. by proc; islossless. qed.

lemma fp_cneg_canon_spec (a0 : W64.t Array4.t) (ng0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.fp_cneg_canon :
    0 <= val4_arr a0 <= P_K1_val /\ a = a0 /\ neg = ng0 ==>
    0 <= val4_arr res <= P_K1_val /\
    val4_arr res = (if ng0 <> W64.zero then P_K1_val - val4_arr a0 else val4_arr a0)
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fp_cneg_canon_hoare a0 ng0) => //; exact fp_cneg_canon_ll.
qed.

lemma fp_cneg_lazy_ll : islossless Secp256k1_point_pub.M.fp_cneg_lazy.
proof.
  by proc; inline Secp256k1_point_pub.M.fp_canon Secp256k1_point_pub.M.fp_cneg_canon; islossless.
qed.

lemma fp_cneg_lazy_hoare (a0 : W64.t Array4.t) (ng0 : W64.t) :
  hoare [ Secp256k1_point_pub.M.fp_cneg_lazy :
    a = a0 /\ neg = ng0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = (if ng0 <> W64.zero then (- val4_arr a0) %% P_K1_val else val4_arr a0 %% P_K1_val)
  ].
proof.
  proc.
  ecall (fp_canon_hoare a).
  ecall (fp_cneg_canon_hoare a neg).
  ecall (fp_canon_hoare a).
  skip => &hr [-> ->].
  split; [done | move=> _ a1 [ha1_bd ha1_eq]].
  split; [smt() | move=> _ a2 [ha2_bd ha2_val]].
  split; [done | move=> _ r_out [hres_bd hres_eq]].
  split; [exact hres_bd | rewrite hres_eq ha2_val ha1_eq].
  case (ng0 = W64.zero) => /= hng.
  - by rewrite modz_mod.
  - rewrite (_ : P_K1_val - val4_arr a0 %% P_K1_val = -(val4_arr a0 %% P_K1_val) + 1 * P_K1_val) 1:/#.
    by rewrite modzMDr modzNm.
qed.

lemma fp_cneg_lazy_spec (a0 : W64.t Array4.t) (ng0 : W64.t) :
  phoare [ Secp256k1_point_pub.M.fp_cneg_lazy :
    a = a0 /\ neg = ng0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = (if ng0 <> W64.zero then (- val4_arr a0) %% P_K1_val else val4_arr a0 %% P_K1_val)
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fp_cneg_lazy_hoare a0 ng0) => //; exact fp_cneg_lazy_ll.
qed.

lemma fp_mul_pub_fn_ll : islossless Secp256k1_point_pub.M.fp_mul_pub_fn.
proof.
  proc; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp].
  call fp_mul_s_ll.
  wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp].
  while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
qed.

lemma fp_mul_pub_fn_hoare (ap0 bp0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fp_mul_pub_fn :
    ap = ap0 /\ bp = bp0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr ap0 * val4_arr bp0) %% P_K1_val
  ].
proof.
  proc.
  while (0 <= j <= 4 /\ 0 <= val4_arr a < W4 /\
         val4_arr a %% P_K1_val = (val4_arr ap0 * val4_arr bp0) %% P_K1_val /\
         (forall k, 0 <= k < j => ap.[k] = a.[k])).
  - wp; skip => /> &hr hj0 hj4 ha0 haW ha_mod hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite Array4.get_setE; smt()].
  wp; ecall (fp_mul_s_hoare a sb).
  wp; while (0 <= j <= 4 /\ ap = ap0 /\ sb = bp0 /\
             (forall k, 0 <= k < j => a.[k] = ap0.[k])).
  - wp; skip => /> &hr hj0 hj4 hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite Array4.get_setE; smt()].
  wp; while (0 <= j <= 4 /\ ap = ap0 /\ bp = bp0 /\
             (forall k, 0 <= k < j => sb.[k] = bp0.[k])).
  - wp; skip => /> &hr hj0 hj4 hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite Array4.get_setE; smt()].
  wp; skip => &hr [-> ->].
  split; [smt() | move=> j1 sb1 hcond1 [hj1_b [_ [_ hsb1]]]].
  have ->: sb1 = bp0 by apply array4_ext_4 => k hk; apply (hsb1 k); smt().
  split; [smt() | move=> a1 j2 hcond2 [hj2_b [_ [_ ha1]]]].
  have ->: a1 = ap0 by apply array4_ext_4 => k hk; apply (ha1 k); smt().
  split; [done | move=> _ a2 [ha2_bd ha2_mod]].
  split; [smt() | move=> ap2 j3 hcond3 [hj3_b [ha2_bd' [ha2_m' hap2]]]].
  have ->: val4_arr ap2 = val4_arr a2 by apply array4_copy_4 => k hk; apply (hap2 k); smt().
  by split; [exact ha2_bd' | exact ha2_m'].
qed.

lemma fp_mul_pub_fn_spec (ap0 bp0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fp_mul_pub_fn :
    ap = ap0 /\ bp = bp0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr ap0 * val4_arr bp0) %% P_K1_val
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fp_mul_pub_fn_hoare ap0 bp0) => //; exact fp_mul_pub_fn_ll.
qed.

lemma fn_mul_s_ll : islossless Secp256k1_point_pub.M.fn_mul_s.
proof. by proc; inline *; islossless. qed.

lemma fn_mul_pub_fn_ll : islossless Secp256k1_point_pub.M.fn_mul_pub_fn.
proof.
  proc; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp].
  call fn_mul_s_ll.
  wp; while true (4 - j); [by move=> z; wp; skip => /> &hr; smt() | wp; skip => />; smt()].
qed.

lemma fn_mul_pub_fn_hoare (out0 ap0 bp0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fn_mul_pub_fn :
    out_p = out0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr ap0 * val4_arr bp0) %% N_K1_val
  ].
proof.
  proc.
  while (0 <= j <= 4 /\ 0 <= val4_arr a < N_K1_val /\
         val4_arr a = (val4_arr ap0 * val4_arr bp0) %% N_K1_val /\
         (forall k, 0 <= k < j => out_p.[k] = a.[k])).
  - wp; skip => /> &hr hj0 hj4 ha0 haN ha_mod hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite Array4.get_setE; smt()].
  wp; ecall (fn_mul_s_hoare a sb).
  wp; while (0 <= j <= 4 /\ ap = ap0 /\ bp = bp0 /\
             (forall k, 0 <= k < j => a.[k] = ap0.[k] /\ sb.[k] = bp0.[k])).
  - wp; skip => /> &hr hj0 hj4 hprev hlt.
    split; [smt() | by move=> k hk1 hk2; rewrite !Array4.get_setE; smt()].
  wp; skip => &hr [-> [-> ->]].
  split; [smt() | move=> a1 j1 sb1 hcond1 [hj1_b [_ [_ hcopy1]]]].
  have ->: a1 = ap0 by apply array4_ext_4 => k hk; have [? _] : a1.[k] = ap0.[k] /\ sb1.[k] = bp0.[k] by apply (hcopy1 k); smt().
  have ->: sb1 = bp0 by apply array4_ext_4 => k hk; have [_ ?] : a1.[k] = ap0.[k] /\ sb1.[k] = bp0.[k] by apply (hcopy1 k); smt().
  split; [done | move=> _ a2 [ha2_bd ha2_mod]].
  split; [smt() | move=> j2 out2 hcond2 [hj2_b [ha2_bd' [ha2_m' hout2]]]].
  have ->: val4_arr out2 = val4_arr a2 by apply array4_copy_4 => k hk; apply (hout2 k); smt().
  by split; [exact ha2_bd' | exact ha2_m'].
qed.

lemma fn_mul_pub_fn_spec (out0 ap0 bp0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fn_mul_pub_fn :
    out_p = out0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr ap0 * val4_arr bp0) %% N_K1_val
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fn_mul_pub_fn_hoare out0 ap0 bp0) => //; exact fn_mul_pub_fn_ll.
qed.

lemma fn_add_inner_ll : islossless Secp256k1_point_pub.M.fn_add_inner.
proof. by proc; inline Secp256k1_point_pub.M.fn_canon; islossless. qed.

lemma fn_add_inner_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fn_add_inner :
    val4_arr a0 + val4_arr b0 < W4 + N_K1_val /\ a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val
  ].
proof.
  proc; ecall (fn_canon_hoare a); wp; skip => &hr [hsum [-> ->]].
  rewrite !set0_64E /=.
  have hc0 : W64.to_uint (W64.of_int 4624529908474429119) = 4624529908474429119
    by rewrite W64.of_uintK W64_mod /W.
  have hc1 : W64.to_uint (W64.of_int 4994812053365940164) = 4994812053365940164
    by rewrite W64.of_uintK W64_mod /W.
  have hCN :
    val4 (W64.of_int 4624529908474429119) (W64.of_int 4994812053365940164) (W64.of_int 1) W64.zero =
    W4 - N_K1_val
    by rewrite /val4 hc0 hc1 W64.to_uint1 W64.to_uint0 /N_K1_val /W4 /W3 /W2 /W.
  have ha1 := add4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: ha1;
  case (ADCX_64 a0.[0] b0.[0] false) => d1 s0 /=;
  case (ADCX_64 a0.[1] b0.[1] d1) => d2 s1 /=;
  case (ADCX_64 a0.[2] b0.[2] d2) => d3 s2 /=;
  case (ADCX_64 a0.[3] b0.[3] d3) => cf1 s3 /= heq1.
  have ha2 := add4_chain s0 s1 s2 s3
                (if cf1 then W64.of_int 4624529908474429119 else W64.zero)
                (if cf1 then W64.of_int 4994812053365940164 else W64.zero)
                (if cf1 then W64.of_int 1 else W64.zero)
                W64.zero false.
  move: ha2;
  case (ADCX_64 s0 (if cf1 then W64.of_int 4624529908474429119 else W64.zero) false) => e1 t0 /=;
  case (ADCX_64 s1 (if cf1 then W64.of_int 4994812053365940164 else W64.zero) e1) => e2 t1 /=;
  case (ADCX_64 s2 (if cf1 then W64.of_int 1 else W64.zero) e2) => e3 t2 /=;
  case (ADCX_64 s3 W64.zero e3) => cf2 t3 /= heq2.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hs_bnd := val4_bounds s0 s1 s2 s3; have ht_bnd := val4_bounds t0 t1 t2 t3.
  have heq1' : val4 s0 s1 s2 s3 + W4 * b2i cf1 = val4_arr a0 + val4_arr b0
    by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have hm_val :
    val4 (if cf1 then W64.of_int 4624529908474429119 else W64.zero)
         (if cf1 then W64.of_int 4994812053365940164 else W64.zero)
         (if cf1 then W64.of_int 1 else W64.zero) W64.zero = b2i cf1 * (W4 - N_K1_val).
  - by case (cf1) => hcf1 /=; [rewrite b2i1 hCN | rewrite b2i0 /val4 !W64.to_uint0 /=].
  have heq2' : val4 t0 t1 t2 t3 + W4 * b2i cf2 = val4 s0 s1 s2 s3 + b2i cf1 * (W4 - N_K1_val)
    by move: heq2; rewrite b2i0 /= hm_val; smt().
  have hcf2_0 : !cf2.
  - case (cf2) => hcf2 //; case (cf1) => hcf1 /=;
      [move: heq2' heq1' hsum ht_bnd hs_bnd; rewrite hcf2 hcf1 !b2i1 /=; smt() |
       move: heq2' heq1' hsum ht_bnd hs_bnd; rewrite hcf2 hcf1 b2i1 b2i0 /=; smt()].
  have ht_val : val4 t0 t1 t2 t3 = val4_arr a0 + val4_arr b0 + (- b2i cf1) * N_K1_val
    by move: heq1' heq2'; rewrite hcf2_0 b2i0 /=; smt().
  have hval_res :
    val4_arr a0.[0 <- s0].[1 <- s1].[2 <- s2].[3 <- s3].[0 <- t0].[1 <- t1].[2 <- t2].[3 <- t3] =
    val4 t0 t1 t2 t3
    by rewrite /val4_arr !get_setE //=.
  move=> out [hout_bd hout_eq].
  split; [exact hout_bd |].
  by rewrite hout_eq hval_res ht_val modzMDr.
qed.

lemma fn_add_inner_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fn_add_inner :
    val4_arr a0 + val4_arr b0 < W4 + N_K1_val /\ a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fn_add_inner_hoare a0 b0) => //; exact fn_add_inner_ll.
qed.

lemma fn_sub_inner_ll : islossless Secp256k1_point_pub.M.fn_sub_inner.
proof. by proc; inline Secp256k1_point_pub.M.fn_canon; islossless. qed.

lemma fn_sub_inner_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.fn_sub_inner :
    val4_arr b0 <= val4_arr a0 + N_K1_val /\ a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 - val4_arr b0) %% N_K1_val
  ].
proof.
  proc; ecall (fn_canon_hoare a); wp; skip => &hr [hdiff [-> ->]].
  have hc0 : W64.to_uint (W64.of_int 4624529908474429119) = 4624529908474429119
    by rewrite W64.of_uintK W64_mod /W.
  have hc1 : W64.to_uint (W64.of_int 4994812053365940164) = 4994812053365940164
    by rewrite W64.of_uintK W64_mod /W.
  have hCN :
    val4 (W64.of_int 4624529908474429119) (W64.of_int 4994812053365940164) (W64.of_int 1) W64.zero =
    W4 - N_K1_val
    by rewrite /val4 hc0 hc1 W64.to_uint1 W64.to_uint0 /N_K1_val /W4 /W3 /W2 /W.
  have hs1 := sub4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: hs1;
  case (sbb_64 a0.[0] b0.[0] false) => d1 s0 /=;
  case (sbb_64 a0.[1] b0.[1] d1) => d2 s1 /=;
  case (sbb_64 a0.[2] b0.[2] d2) => d3 s2 /=;
  case (sbb_64 a0.[3] b0.[3] d3) => bf1 s3 /= heq1.
  have hs2 := sub4_chain s0 s1 s2 s3
                (if bf1 then W64.of_int 4624529908474429119 else W64.zero)
                (if bf1 then W64.of_int 4994812053365940164 else W64.zero)
                (if bf1 then W64.of_int 1 else W64.zero)
                W64.zero false.
  move: hs2;
  case (sbb_64 s0 (if bf1 then W64.of_int 4624529908474429119 else W64.zero) false) => e1 t0 /=;
  case (sbb_64 s1 (if bf1 then W64.of_int 4994812053365940164 else W64.zero) e1) => e2 t1 /=;
  case (sbb_64 s2 (if bf1 then W64.of_int 1 else W64.zero) e2) => e3 t2 /=;
  case (sbb_64 s3 W64.zero e3) => bf2 t3 /= heq2.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hs_bnd := val4_bounds s0 s1 s2 s3; have ht_bnd := val4_bounds t0 t1 t2 t3.
  have heq1' : val4 s0 s1 s2 s3 - W4 * b2i bf1 = val4_arr a0 - val4_arr b0
    by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have hm_val :
    val4 (if bf1 then W64.of_int 4624529908474429119 else W64.zero)
         (if bf1 then W64.of_int 4994812053365940164 else W64.zero)
         (if bf1 then W64.of_int 1 else W64.zero) W64.zero = b2i bf1 * (W4 - N_K1_val).
  - by case (bf1) => hbf1 /=; [rewrite b2i1 hCN | rewrite b2i0 /val4 !W64.to_uint0 /=].
  have heq2' : val4 t0 t1 t2 t3 - W4 * b2i bf2 = val4 s0 s1 s2 s3 - b2i bf1 * (W4 - N_K1_val)
    by move: heq2; rewrite b2i0 /= hm_val; smt().
  have hbf2_0 : !bf2.
  - case (bf2) => hbf2 //; case (bf1) => hbf1 /=;
      [move: heq2' heq1' hdiff ht_bnd hs_bnd; rewrite hbf2 hbf1 !b2i1 /=; smt() |
       move: heq2' heq1' hdiff ht_bnd hs_bnd; rewrite hbf2 hbf1 b2i1 b2i0 /=; smt()].
  have ht_val : val4 t0 t1 t2 t3 = val4_arr a0 - val4_arr b0 + b2i bf1 * N_K1_val
    by move: heq1' heq2'; rewrite hbf2_0 b2i0 /=; smt().
  have hval_res :
    val4_arr a0.[0 <- s0].[1 <- s1].[2 <- s2].[3 <- s3].[0 <- t0].[1 <- t1].[2 <- t2].[3 <- t3] =
    val4 t0 t1 t2 t3
    by rewrite /val4_arr !get_setE //=.
  move=> out [hout_bd hout_eq].
  split; [exact hout_bd |].
  by rewrite hout_eq hval_res ht_val modzMDr.
qed.

lemma fn_sub_inner_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_pub.M.fn_sub_inner :
    val4_arr b0 <= val4_arr a0 + N_K1_val /\ a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 - val4_arr b0) %% N_K1_val
  ] = 1%r.
proof.
  by conseq (: true ==> true) (fn_sub_inner_hoare a0 b0) => //; exact fn_sub_inner_ll.
qed.

end section K1PubM1a.

section K1PubM1b.

local lemma array4_ext_4b (dst src : W64.t Array4.t) :
  (forall i, 0 <= i < 4 => dst.[i] = src.[i]) =>
  dst = src.
proof.
  by move=> h; apply Array4.ext_eq => i hi; exact (h i hi).
qed.

local lemma array4_copy_4b (dst src : W64.t Array4.t) :
  (forall i, 0 <= i < 4 => dst.[i] = src.[i]) =>
  val4_arr dst = val4_arr src.
proof.
  move=> h; rewrite /val4_arr /val4.
  by rewrite (h 0 _) // (h 1 _) // (h 2 _) // (h 3 _) //.
qed.

(* ============================================================================ *)
(* Layer A3: fp_sqr_n_pub via RefSqr equivalence                                *)
(* ============================================================================ *)

local module RefSqr = {
  proc step (sa : W64.t Array4.t, r_in : W64.t Array8.t) : W64.t Array4.t * W64.t Array8.t = {
    var aux:W64.t;
    var aux_0:W64.t;
    var aux_1:bool;
    var m:W64.t;
    var cf:bool;
    var zero:W64.t;
    var x:W64.t;
    var r:W64.t Array8.t;
    var lo:W64.t;
    var of_0:bool;
    var hi:W64.t;
    var a:W64.t Array4.t;
    var  _0:bool;
    var  _1:bool;
    var  _2:bool;
    var  _3:bool;
    var  _4:bool;
    var  _5:bool;
    var  _6:bool;
    var  _7:bool;
    var  _8:bool;
    var  _9:bool;
    var  _10:bool;
    var  _11:bool;
    var  _12:bool;
    var  _13:bool;
    var  _14:W64.t;
    var  _15:bool;
    var  _16:bool;
    var  _17:bool;
    var  _18:bool;
    var  _19:bool;
    var  _20:bool;
    r <- r_in;
    m <- sa.[0];
    ( _0, cf,  _1,  _2,  _3, zero) <- (set0_64);
    x <- sa.[1];
    (aux, aux_0) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    r.[2] <- aux;
    r.[1] <- aux_0;
    x <- sa.[2];
    (aux, aux_0) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    r.[3] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    x <- sa.[3];
    (aux, aux_0) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    r.[4] <- aux;
    lo <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[4] zero cf);
     _4 <- aux_1;
    r.[4] <- aux;
    m <- sa.[1];
    (of_0, cf,  _5,  _6,  _7, zero) <- (set0_64);
    x <- sa.[2];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[3] lo cf);
    cf <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] hi of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    x <- sa.[3];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    r.[5] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[5] hi of_0);
     _8 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] zero cf);
     _9 <- aux_1;
    r.[5] <- aux;
    m <- sa.[2];
    ( _10, cf,  _11,  _12,  _13,  _14) <- (set0_64);
    x <- sa.[3];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, x);
    (aux_1, aux) <- (ADCX_64 r.[5] lo cf);
    cf <- aux_1;
    r.[5] <- aux;
    r.[6] <- (W64.of_int 0);
    (aux_1, aux) <- (ADCX_64 r.[6] hi cf);
     _15 <- aux_1;
    r.[6] <- aux;
    (of_0, cf,  _16,  _17,  _18, zero) <- (set0_64);
    r.[7] <- (W64.of_int 0);
    (aux_1, aux) <- (ADOX_64 r.[1] r.[1] of_0);
    of_0 <- aux_1;
    r.[1] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[2] r.[2] of_0);
    of_0 <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[3] r.[3] of_0);
    of_0 <- aux_1;
    r.[3] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[4] r.[4] of_0);
    of_0 <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[5] r.[5] of_0);
    of_0 <- aux_1;
    r.[5] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[6] r.[6] of_0);
    of_0 <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADOX_64 r.[7] zero of_0);
     _19 <- aux_1;
    r.[7] <- aux;
    m <- sa.[0];
    (aux, aux_0) <@ Secp256k1_point_pub.M.mulx_u64 (m, m);
    hi <- aux;
    r.[0] <- aux_0;
    (aux_1, aux) <- (ADCX_64 r.[1] hi cf);
    cf <- aux_1;
    r.[1] <- aux;
    m <- sa.[1];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[2] lo cf);
    cf <- aux_1;
    r.[2] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[3] hi cf);
    cf <- aux_1;
    r.[3] <- aux;
    m <- sa.[2];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[4] lo cf);
    cf <- aux_1;
    r.[4] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[5] hi cf);
    cf <- aux_1;
    r.[5] <- aux;
    m <- sa.[3];
    (hi, lo) <@ Secp256k1_point_pub.M.mulx_u64 (m, m);
    (aux_1, aux) <- (ADCX_64 r.[6] lo cf);
    cf <- aux_1;
    r.[6] <- aux;
    (aux_1, aux) <- (ADCX_64 r.[7] hi cf);
     _20 <- aux_1;
    r.[7] <- aux;
    a <@ Secp256k1_point_pub.M.fp_reduce512_lazy (r);
    return (a, r);
  }

  proc sqr_n (ap:W64.t Array4.t, n:W64.t) : W64.t Array4.t = {
    var a:W64.t Array4.t;
    var r:W64.t Array8.t;
    var sa:W64.t Array4.t;
    var s_n:W64.t;
    var j:int;
    a <- witness;
    r <- witness;
    sa <- witness;
    j <- 0;
    while ((j < 4)) {
      a.[j] <- ap.[j];
      j <- (j + 1);
    }
    s_n <- n;
    j <- 0;
    while ((j < 4)) {
      sa.[j] <- a.[j];
      j <- (j + 1);
    }
    (a, r) <@ step (sa, r);
    n <- s_n;
    n <- (n - (W64.of_int 1));
    s_n <- n;
    while (((W64.of_int 0) \ult n)) {
      j <- 0;
      while ((j < 4)) {
        sa.[j] <- a.[j];
        j <- (j + 1);
      }
      (a, r) <@ step (sa, r);
      n <- s_n;
      n <- (n - (W64.of_int 1));
      s_n <- n;
    }
    j <- 0;
    while ((j < 4)) {
      ap.[j] <- a.[j];
      j <- (j + 1);
    }
    return ap;
  }
}.

local lemma ref_sqr_step_equiv :
  equiv [ RefSqr.step ~ Secp256k1_point_pub.M.fp_sqr_lazy : sa{1} = a{2} ==> res{1}.`1 = res{2} ].
proof.
  proc.
  seq 57 56 : (r{1}.[1] = r{2}.[1] /\ r{1}.[2] = r{2}.[2] /\ r{1}.[3] = r{2}.[3] /\
               r{1}.[4] = r{2}.[4] /\ r{1}.[5] = r{2}.[5] /\ r{1}.[6] = r{2}.[6] /\
               sa{1} = a{2} /\
               a0{2} = a{2}.[0] /\ a1{2} = a{2}.[1] /\ a2{2} = a{2}.[2] /\ a3{2} = a{2}.[3]).
  - do 6! (wp; call (: ={m_rdx, x} ==> ={res}); first by proc; sim).
    by wp; skip => &hr1 &hr2 /> *; rewrite !Array8.get_setE //=.
  seq 23 23 : (r{1}.[1] = r{2}.[1] /\ r{1}.[2] = r{2}.[2] /\ r{1}.[3] = r{2}.[3] /\
               r{1}.[4] = r{2}.[4] /\ r{1}.[5] = r{2}.[5] /\ r{1}.[6] = r{2}.[6] /\
               r{1}.[7] = r{2}.[7] /\ cf{1} = cf{2} /\ sa{1} = a{2} /\
               a0{2} = a{2}.[0] /\ a1{2} = a{2}.[1] /\ a2{2} = a{2}.[2] /\ a3{2} = a{2}.[3]).
  - by wp; skip => &hr1 &hr2 /> h1 h2 h3 h4 h5 h6; rewrite ?Array8.get_setE //= ?h1 ?h2 ?h3 ?h4 ?h5 ?h6 //=.
  call (: ={r} ==> ={res}); first by proc; sim.
  do 4! (wp; call (: ={m_rdx, x} ==> ={res}); first by proc; sim).
  wp; skip => &hr1 &hr2 /> *; apply Array8.ext_eq => k hk.
  by rewrite !Array8.get_setE //; smt().
qed.

local lemma ref_sqr_step_ll : islossless RefSqr.step.
proof.
  by proc; inline Secp256k1_point_pub.M.fp_reduce512_lazy Secp256k1_point_pub.M.mulx_u64; islossless.
qed.

local lemma ref_sqr_step_hoare (aa : W64.t Array4.t) (rin : W64.t Array8.t) :
  hoare [ RefSqr.step :
    sa = aa /\ r_in = rin ==>
    0 <= val4_arr res.`1 < W4 /\
    val4_arr res.`1 %% P_K1_val = (val4_arr aa * val4_arr aa) %% P_K1_val
  ].
proof.
  by conseq ref_sqr_step_equiv (fp_sqr_lazy_hoare aa) => //; smt().
qed.

local lemma fp_sqr_n_pub_ref_equiv :
  equiv [ Secp256k1_point_pub.M.fp_sqr_n_pub ~ RefSqr.sqr_n : ={ap, n} ==> ={res} ].
proof.
  proc.
  seq 6 6 : (={ap, a, n, s_n, r}).
  - wp; while ((={j, ap} /\ 0 <= j{1} <= 4) /\ (forall k, 0 <= k < j{1} => a{1}.[k] = a{2}.[k])).
    + wp; skip => &1 &2 /> hj0 hj4 hprev hlt; split; [smt() | by move=> k hk1 hk2; rewrite !Array4.get_setE; smt()].
    + wp; skip => &1 &2 Hpre; split; first by smt().
      move=> aL jL aR jR hnjL hnjR Hinv.
      have ha : aL = aR by apply array4_ext_4b => k hk; smt().
      by smt().
  seq 2 2 : (={ap, a, n, s_n, r, sa}).
  - while ((={j, ap, a, n, s_n, r} /\ 0 <= j{1} <= 4) /\ (forall k, 0 <= k < j{1} => sa{1}.[k] = sa{2}.[k])).
    + wp; skip => &1 &2 /> hj0 hj4 hprev hlt; split; [smt() | by move=> k hk1 hk2; rewrite !Array4.get_setE; smt()].
    + wp; skip => &1 &2 Hpre; split; first by smt().
      move=> jL saL jR saR hnjL hnjR Hinv.
      have hsa : saL = saR by apply array4_ext_4b => k hk; smt().
      by smt().
  seq 114 4 : (={ap, n, s_n, a, r}).
  - seq 111 1 : (={ap, s_n, a, r}); last by wp; skip => />.
    inline {2} RefSqr.step; wp.
    seq 0 2 : (={ap, s_n} /\ sa{1} = sa0{2} /\ r{1} = r_in{2}); first by wp; skip => />.
    by sim.
  seq 1 1 : (={ap, n, s_n, a, r}).
  - while (={ap, n, s_n, a, r}).
    + seq 2 2 : (={ap, a, n, s_n, r, sa}).
      * while ((={j, ap, a, n, s_n, r} /\ 0 <= j{1} <= 4) /\ (forall k, 0 <= k < j{1} => sa{1}.[k] = sa{2}.[k])).
        - wp; skip => &1 &2 /> hj0 hj4 hprev hlt; split; [smt() | by move=> k hk1 hk2; rewrite !Array4.get_setE; smt()].
        - wp; skip => &1 &2 Hpre; split; first by smt().
          move=> jL saL jR saR hnjL hnjR Hinv.
          have hsa : saL = saR by apply array4_ext_4b => k hk; smt().
          by smt().
      seq 111 1 : (={ap, s_n, a, r}); last by wp; skip => />.
      inline {2} RefSqr.step; wp.
      seq 0 2 : (={ap, s_n} /\ sa{1} = sa0{2} /\ r{1} = r_in{2}); first by wp; skip => />.
      by sim.
    + by wp; skip => />.
  by sim.
qed.

lemma fp_sqr_n_pub_ll : islossless Secp256k1_point_pub.M.fp_sqr_n_pub.
proof.
  bypr => &m; split; [by [] | move=> _].
  have -> :
    Pr[Secp256k1_point_pub.M.fp_sqr_n_pub(ap{m}, n{m}) @ &m : true] =
    Pr[RefSqr.sqr_n(ap{m}, n{m}) @ &m : true]
    by byequiv fp_sqr_n_pub_ref_equiv.
  byphoare (_ : true ==> true) => //; proc.
  while true (4 - j); [by move=> z; wp; skip => &hr />; smt() | wp].
  while (n = s_n) (W64.to_uint n).
  - move=> z; wp; call ref_sqr_step_ll.
    while (n = s_n /\ W64.to_uint n = z /\ W64.zero \ult n) (4 - j);
      [by move=> z2; wp; skip => &hr />; smt() |].
    by wp; skip => &hr />; smt(W64.ultE W64.to_uint0 W64.uleE W64.to_uint1 W64.to_uintB).
  wp; call ref_sqr_step_ll.
  while true (4 - j); [by move=> z; wp; skip => &hr />; smt() | wp].
  while true (4 - j); [by move=> z; wp; skip => &hr />; smt() | by wp; skip => />; smt(W64.ultE W64.to_uint0)].
qed.

lemma fp_sqr_n_pub_hoare (ap0 : W64.t Array4.t) (k : int) :
  0 < k => k < W =>
  hoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    ap = ap0 /\ n = W64.of_int k ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = exp (val4_arr ap0) (exp 2 k) %% P_K1_val
  ].
proof.
  move=> hk0 hkW.
  conseq fp_sqr_n_pub_ref_equiv (_ : ap = ap0 /\ n = W64.of_int k ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = exp (val4_arr ap0) (exp 2 k) %% P_K1_val) => //; first by smt().
  proc.
  while (0 <= j <= 4 /\ 0 <= val4_arr a < W4 /\
         val4_arr a %% P_K1_val = exp (val4_arr ap0) (exp 2 k) %% P_K1_val /\
         (forall idx, 0 <= idx < j => ap.[idx] = a.[idx])).
  - by wp; skip => &hr /> *; split; [smt() | move=> idx h1 h2; rewrite Array4.get_setE; smt()].
  wp; while (n = s_n /\ 0 <= W64.to_uint n /\ W64.to_uint n <= k - 1 /\
             0 <= val4_arr a < W4 /\
             val4_arr a %% P_K1_val = exp (val4_arr ap0) (exp 2 (k - W64.to_uint n)) %% P_K1_val).
  - wp; ecall (ref_sqr_step_hoare sa r).
    while (0 <= j <= 4 /\ n = s_n /\ 0 < W64.to_uint n /\ W64.to_uint n <= k - 1 /\
           0 <= val4_arr a < W4 /\
           val4_arr a %% P_K1_val = exp (val4_arr ap0) (exp 2 (k - W64.to_uint n)) %% P_K1_val /\
           (forall idx, 0 <= idx < j => sa.[idx] = a.[idx])).
    + by wp; skip => &hr /> *; split; [smt() | move=> idx h1 h2; rewrite Array4.get_setE; smt()].
    wp; skip => &hr [[hns [hn0 [hnk [ha_bd ha_mod]]]] hcond].
    have hn_pos : 0 < W64.to_uint s_n{hr} by move: hcond; rewrite -hns W64.ultE W64.to_uint0; smt().
    split; [smt() | move=> j2 sa2 hcond2 Hloop2].
    have hsa_eq : val4_arr sa2 = val4_arr a{hr} by apply array4_copy_4b => idx hi; smt().
    split; [done | move=> _ [a' r'] /= [ha'_bd ha'_mod]].
    have hdec : W64.to_uint (s_n{hr} - W64.one) = W64.to_uint s_n{hr} - 1
      by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    split; [rewrite hdec; smt() | split; [rewrite hdec; smt() | split; [exact ha'_bd |]]].
    rewrite hdec ha'_mod hsa_eq -modzMml -modzMmr ha_mod modzMml modzMmr -expr2.
    rewrite (_ : k - (W64.to_uint s_n{hr} - 1) = (k - W64.to_uint n{hr}) + 1) 1:/#.
    have h2pos : 0 <= k - W64.to_uint n{hr} by smt().
    by rewrite exprS 1:h2pos (mulrC 2) exprM.
  wp; ecall (ref_sqr_step_hoare sa r).
  while (0 <= j <= 4 /\ s_n = n /\ n = W64.of_int k /\ a = ap0 /\
         (forall idx, 0 <= idx < j => sa.[idx] = ap0.[idx])).
  - by wp; skip => &hr /> *; split; [smt() | move=> idx h1 h2; rewrite Array4.get_setE; smt()].
  wp; while (0 <= j <= 4 /\ ap = ap0 /\ n = W64.of_int k /\
             (forall idx, 0 <= idx < j => a.[idx] = ap0.[idx])).
  - by wp; skip => &hr /> *; split; [smt() | move=> idx h1 h2; rewrite Array4.get_setE; smt()].
  wp; skip => &hr [-> ->].
  split; [smt() | move=> a1 j1 hcond1 H1].
  have ha1_eq : a1 = ap0 by apply array4_ext_4b => idx hi; smt().
  split; [rewrite ha1_eq; smt() | move=> j2 sa2 hcond2 H2].
  have hsa2_eq : val4_arr sa2 = val4_arr ap0 by apply array4_copy_4b => idx hi; smt().
  split; [done | move=> _ [a2 r2] /= [ha2_bd ha2_mod]].
  have hk_eq : W64.to_uint (W64.of_int k) = k by rewrite W64.of_uintK modz_small; [smt(W64_mod) | done].
  have hdec1 : W64.to_uint (W64.of_int k - W64.one) = k - 1
    by rewrite W64.to_uintB; [rewrite W64.uleE hk_eq W64.to_uint1; smt() | rewrite hk_eq W64.to_uint1].
  split.
  - split; [rewrite hdec1; smt() | split; [rewrite hdec1; smt() | split; [exact ha2_bd |]]].
    by rewrite hdec1 (_ : k - (k - 1) = 1) 1:/# expr1 expr2 ha2_mod hsa2_eq.
  move=> a3 n3 sn3 hcond3 [hns3 [hn3_0 [hn3_k [ha3_bd ha3_mod]]]].
  have hn3_z : W64.to_uint n3 = 0 by move: hcond3; rewrite W64.ultE W64.to_uint0; smt().
  split; [smt() | move=> ap3 j3 hcond4 H4].
  have ->: val4_arr ap3 = val4_arr a3 by apply array4_copy_4b => idx hi; smt().
  by smt().
qed.

lemma fp_sqr_n_pub_spec (ap0 : W64.t Array4.t) (k : int) :
  0 < k => k < W =>
  phoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    ap = ap0 /\ n = W64.of_int k ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = exp (val4_arr ap0) (exp 2 k) %% P_K1_val
  ] = 1%r.
proof.
  move=> hk0 hkW; conseq (: true ==> true) (fp_sqr_n_pub_hoare ap0 k hk0 hkW) => //; exact fp_sqr_n_pub_ll.
qed.

lemma fp_sqr_n_pub_mp_spec (ap0 : W64.t Array4.t) (k : int) :
  0 < k => k < 1000 =>
  phoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    ap = ap0 /\ n = W64.of_int k ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = mp (val4_arr ap0) (p2 k) P_K1_val
  ] = 1%r.
proof.
  move=> hk0 hk1000.
  have hkW : k < W by rewrite /W; smt().
  by rewrite mp_def p2_def; exact (fp_sqr_n_pub_spec ap0 k hk0 hkW).
qed.

end section K1PubM1b.
