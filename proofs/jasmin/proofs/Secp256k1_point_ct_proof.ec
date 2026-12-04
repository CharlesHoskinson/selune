(* Formal Verification of Secp256k1 Constant-Time Point Arithmetic & Signing (x86-64) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array5 Array8 Array11 Array12 Common Primes SafeGCDWords.
require import Secp256k1_fp Secp256k1_fp_proof Secp256k1_fp_sqrt_proof Secp256k1_fp_inv_proof.
require import Secp256k1_fn Secp256k1_fn_proof Secp256k1_fn_inv_proof.
require import EllipticCurve Secp256k1_curve.
require import Secp256k1_point_ct.

import Ring.IntID IntOrder Bigint.

section.

(* ============================================================================ *)
(* Preliminaries, Word Helpers & MemBridge Wrappers                             *)
(* ============================================================================ *)

lemma P_K1_eq : P_K1 = P_K1_val by rewrite /P_K1 /P_K1_val /W4 /W3 /W2 /W.
lemma N_K1_eq : N_K1 = N_K1_val by rewrite /N_K1 /N_K1_val /C_N_K1 /W4 /W3 /W2 /W.

lemma nz_sar_mask (w : W64.t) :
  ((w `|` (-w)) `|>>` W8.of_int 63) =
  (if w = W64.zero then W64.zero else W64.onew).
proof.
  have -> : (-w) = W64.of_int 0 - w by rewrite -w64_of_int_zero eq_sym addw_zero_l.
  by rewrite W64.orwC; exact (nz_mask w).
qed.

lemma nz_shr_bit (w : W64.t) :
  ((w `|` (-w)) `>>` W8.of_int 63) =
  (if w = W64.zero then W64.zero else W64.one).
proof.
  have hbit63 : (w `|` (-w)).[63] = (w <> W64.zero).
  - have h0 : ((w `|` (-w)) `|>>` W8.of_int 63).[0] = (w <> W64.zero).
    + by rewrite nz_sar_mask; case (w = W64.zero) => _ //=.
    by move: h0; rewrite /W64.(`|>>`) W64.sarE W64.initiE //=.
  apply W64.to_uint_eq; rewrite W64.shr_div_le //=.
  have -> : W64.to_uint (w `|` (-w)) %/ 9223372036854775808 = b2i (w `|` (-w)).[63].
  - rewrite W64.get_to_uint //=; have ? := to_uint_bound (w `|` (-w)); smt().
  by rewrite hbit63; case (w = W64.zero) => _ /=; rewrite ?W64.to_uint0 ?W64.to_uint1.
qed.

local lemma load4_store4_disjoint (m : global_mem_t) (p q : W64.t) (w0 w1 w2 w3 : W64.t) :
  W64.to_uint q + 32 <= W64.to_uint p \/ W64.to_uint p + 32 <= W64.to_uint q =>
  load4_val (store4 m q w0 w1 w2 w3) p = load4_val m p.
proof.
  by move=> hdisj; rewrite /load4_val /load4 /store4; do! (rewrite store_load64_neq; first by smt()).
qed.

local lemma store4_load_off (m : global_mem_t) (p : W64.t) (x0 x1 x2 x3 : W64.t) :
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p) = x0 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 8) = x1 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 16) = x2 /\
  loadW64 (store4 m p x0 x1 x2 x3) (W64.to_uint p + 24) = x3.
proof.
  by move: (store4_load4 m p x0 x1 x2 x3); rewrite /load4 /=.
qed.

local lemma store4_loadW64_disjoint (m : global_mem_t) (p : W64.t) (x0 x1 x2 x3 : W64.t) (addr : int) :
  (addr + 8 <= W64.to_uint p \/ W64.to_uint p + 32 <= addr) =>
  loadW64 (store4 m p x0 x1 x2 x3) addr = loadW64 m addr.
proof.
  by move=> h; rewrite /store4 store_load64_neq 1:/# store_load64_neq 1:/# store_load64_neq 1:/# store_load64_neq 1:/#.
qed.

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

local module MemBridge = {
  proc fn_add_from_arr (aa bb : W64.t Array4.t) : W64.t Array4.t = {
    var out : W64.t Array4.t;
    out <- witness;
    Glob.mem <- store4 Glob.mem (W64.of_int 0) aa.[0] aa.[1] aa.[2] aa.[3];
    Glob.mem <- store4 Glob.mem (W64.of_int 32) bb.[0] bb.[1] bb.[2] bb.[3];
    Secp256k1_fn.M.sfj_k1_fn_add (W64.of_int 64, W64.of_int 0, W64.of_int 32);
    out.[0] <- loadW64 Glob.mem 64;
    out.[1] <- loadW64 Glob.mem 72;
    out.[2] <- loadW64 Glob.mem 80;
    out.[3] <- loadW64 Glob.mem 88;
    return out;
  }
  proc fp_inv_from_arr (aa : W64.t Array4.t) : W64.t Array4.t = {
    var out : W64.t Array4.t;
    out <- witness;
    Glob.mem <- store4 Glob.mem (W64.of_int 0) aa.[0] aa.[1] aa.[2] aa.[3];
    Secp256k1_fp.M.sfj_k1_fp_inv_ct (W64.of_int 64, W64.of_int 0);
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
    Secp256k1_fn.M.sfj_k1_fn_inv_ct (W64.of_int 64, W64.of_int 0);
    out.[0] <- loadW64 Glob.mem 64;
    out.[1] <- loadW64 Glob.mem 72;
    out.[2] <- loadW64 Glob.mem 80;
    out.[3] <- loadW64 Glob.mem 88;
    return out;
  }
}.

local lemma hvp0 : valid_ptr32 (W64.of_int 0) by rewrite /valid_ptr32 W64.of_uintK W64_mod /W.
local lemma hvp32 : valid_ptr32 (W64.of_int 32) by rewrite /valid_ptr32 W64.of_uintK W64_mod /W.
local lemma hvp64 : valid_ptr32 (W64.of_int 64) by rewrite /valid_ptr32 W64.of_uintK W64_mod /W.

local lemma fn_add_from_arr_spec (m0 : global_mem_t) (aa0 bb0 : W64.t Array4.t) :
  phoare [ MemBridge.fn_add_from_arr :
    Glob.mem = m0 /\ aa = aa0 /\ bb = bb0 ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = (val4_arr aa0 + val4_arr bb0) %% N_K1
  ] = 1%r.
proof.
  proc.
  wp; call (sfj_k1_fn_add_spec
              (store4 (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
                      (W64.of_int 32) bb0.[0] bb0.[1] bb0.[2] bb0.[3])
              (W64.of_int 64) (W64.of_int 0) (W64.of_int 32) hvp64 hvp0 hvp32).
  wp; skip => />.
  have -> :
    load4_val (store4 (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
                      (W64.of_int 32) bb0.[0] bb0.[1] bb0.[2] bb0.[3])
              (W64.of_int 0) = val4_arr aa0.
  - by rewrite load4_store4_disjoint; [rewrite !W64.of_uintK W64_mod /W /= | rewrite store4_val].
  have -> :
    load4_val (store4 (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
                      (W64.of_int 32) bb0.[0] bb0.[1] bb0.[2] bb0.[3])
              (W64.of_int 32) = val4_arr bb0 by rewrite store4_val.
  move=> m1 hm0 hm1 hm_eq hfr.
  have -> :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m1 64].[1 <- loadW64 m1 72].[2 <- loadW64 m1 80].[3 <- loadW64 m1 88]) =
    load4_val m1 (W64.of_int 64) by rewrite /val4_arr /load4_val /load4 W64.of_uintK W64_mod /W /=.
  by rewrite hm_eq /val4_arr.
qed.

local lemma fp_inv_from_arr_spec (m0 : global_mem_t) (aa0 : W64.t Array4.t) :
  phoare [ MemBridge.fp_inv_from_arr :
    Glob.mem = m0 /\ aa = aa0 ==>
    0 <= val4_arr res < P_K1 /\
    (let a_c = val4_arr aa0 %% P_K1 in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% P_K1 = 1))
  ] = 1%r.
proof.
  proc.
  wp; call (sfj_k1_fp_inv_ct_spec
              (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
              (W64.of_int 64) (W64.of_int 0) hvp64 hvp0).
  wp; skip => /> m1 hm0 hm1 hz hnz hfr.
    have -> :
      val4_arr
        (witness<:W64.t Array4.t>.[0 <- loadW64 m1 64].[1 <- loadW64 m1 72].[2 <- loadW64 m1 80].[3 <- loadW64 m1 88]) =
      load4_val m1 (W64.of_int 64) by rewrite /val4_arr /load4_val /load4 W64.of_uintK W64_mod /W /=.
    move: hz hnz; rewrite store4_val /val4_arr; smt().
qed.

local lemma fn_inv_from_arr_spec (m0 : global_mem_t) (aa0 : W64.t Array4.t) :
  phoare [ MemBridge.fn_inv_from_arr :
    Glob.mem = m0 /\ aa = aa0 ==>
    0 <= val4_arr res < N_K1 /\
    (let a_c = val4_arr aa0 %% N_K1 in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% N_K1 = 1))
  ] = 1%r.
proof.
  proc.
  wp; call (sfj_k1_fn_inv_ct_spec
              (store4 m0 (W64.of_int 0) aa0.[0] aa0.[1] aa0.[2] aa0.[3])
              (W64.of_int 64) (W64.of_int 0) hvp64 hvp0).
  wp; skip => /> m1 hm0 hm1 hz hnz hfr.
    have -> :
      val4_arr
        (witness<:W64.t Array4.t>.[0 <- loadW64 m1 64].[1 <- loadW64 m1 72].[2 <- loadW64 m1 80].[3 <- loadW64 m1 88]) =
      load4_val m1 (W64.of_int 64) by rewrite /val4_arr /load4_val /load4 W64.of_uintK W64_mod /W /=.
    move: hz hnz; rewrite store4_val /val4_arr; smt().
qed.

(* ============================================================================ *)
(* Layer A: Field (P_K1) & Scalar (N_K1) Arithmetic Specs                       *)
(* ============================================================================ *)

local lemma mulx_u64_equiv :
  equiv [ Secp256k1_point_ct.M.mulx_u64 ~ Secp256k1_fp.M.mulx_u64 :
    ={m_rdx, x} ==> ={res} ].
proof. by proc; sim. qed.

local lemma mulx_u64_fn_equiv :
  equiv [ Secp256k1_point_ct.M.mulx_u64 ~ Secp256k1_fn.M.mulx_u64 :
    ={m_rdx, x} ==> ={res} ].
proof. by proc; sim. qed.

lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ Secp256k1_point_ct.M.mulx_u64 :
    m_rdx = m0 /\ x = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  bypr => &m; split; first by done.
  move=> [hm hx].
  have -> :
    Pr[Secp256k1_point_ct.M.mulx_u64(m_rdx{m}, x{m}) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0] =
    Pr[Secp256k1_fp.M.mulx_u64(m0, x0) @ &m :
       W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0].
  - by byequiv mulx_u64_equiv => //; rewrite hm hx.
  by byphoare (Secp256k1_fp_proof.mulx_u64_spec m0 x0).
qed.

local lemma fp_canon_equiv :
  equiv [ Secp256k1_point_ct.M.fp_canon ~ Secp256k1_fp.M.fp_canon :
    ={a} ==> ={res} ].
proof. by proc; sim. qed.

lemma fp_canon_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = val4_arr a0 %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> ha.
  have -> :
    Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1] =
    Pr[Secp256k1_fp.M.fp_canon(a0) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1].
  - by byequiv fp_canon_equiv => //; rewrite ha.
  by byphoare (Secp256k1_fp_proof.fp_canon_spec a0).
qed.

local lemma fn_canon_equiv :
  equiv [ Secp256k1_point_ct.M.fn_canon ~ Secp256k1_fn.M.fn_canon :
    ={a} ==> ={res} ].
proof. by proc; sim. qed.

lemma fn_canon_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fn_canon :
    a = a0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val4_arr a0 %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split; first by done.
  move=> ha.
  have -> :
    Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val4_arr a0 %% N_K1] =
    Pr[Secp256k1_fn.M.fn_canon(a0) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val4_arr a0 %% N_K1].
  - by byequiv fn_canon_equiv => //; rewrite ha.
  by byphoare (Secp256k1_fn_proof.fn_canon_spec a0).
qed.

local lemma fn_reduce512_equiv :
  equiv [ Secp256k1_point_ct.M.fn_reduce512 ~ Secp256k1_fn.M.fn_reduce512 :
    ={r} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fn.M.mulx_u64.
  call fn_canon_equiv; by sim.
qed.

lemma fn_reduce512_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_point_ct.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val8_arr r_in %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split; first by done.
  move=> hr.
  have -> :
    Pr[Secp256k1_point_ct.M.fn_reduce512(r{m}) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val8_arr r_in %% N_K1] =
    Pr[Secp256k1_fn.M.fn_reduce512(r_in) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = val8_arr r_in %% N_K1].
  - by byequiv fn_reduce512_equiv => //; rewrite hr.
  have hhoare := Secp256k1_fn_proof.fn_reduce512_hoare r_in.
  by byphoare (_ : r = r_in ==> _) => //; conseq (: true ==> true) hhoare => //; proc; inline *; islossless.
qed.

local lemma fn_reduce512_hoare (r_in : W64.t Array8.t) :
  hoare [ Secp256k1_point_ct.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = val8_arr r_in %% N_K1 ].
proof.
  conseq (fn_reduce512_equiv) (Secp256k1_fn_proof.fn_reduce512_hoare r_in); smt().
qed.

local lemma fp_reduce512_lazy_equiv :
  equiv [ Secp256k1_point_ct.M.fp_reduce512_lazy ~ Secp256k1_fp.M.fp_reduce512 :
    ={r} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc.
  ecall {2} (Secp256k1_fp_proof.fp_canon_spec out{2}).
  conseq (: ={r} ==> ={out}) => //=.
  - by move=> &1 &2 _ out_L out_R -> result [hres heq]; split; [exact hres | rewrite heq].
  inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_reduce512_lazy_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_point_ct.M.fp_reduce512_lazy :
    r = r_in ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = val8_arr r_in %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> hr.
  have -> :
    Pr[Secp256k1_point_ct.M.fp_reduce512_lazy(r{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = val8_arr r_in %% P_K1] =
    Pr[Secp256k1_fp.M.fp_reduce512(r_in) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = val8_arr r_in %% P_K1].
  - byequiv fp_reduce512_lazy_equiv; first by rewrite hr.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val8_arr r_in) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_reduce512_spec r_in).
qed.

local lemma fp_add_lazy_equiv :
  equiv [ Secp256k1_point_ct.M.fp_add_lazy ~ Secp256k1_fp.M.fp_add_inner :
    ={a, b} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc.
  ecall {2} (Secp256k1_fp_proof.fp_canon_spec a{2}).
  conseq (: ={a, b} ==> ={a}) => //=.
  - by move=> &1 &2 _ a_L a_R -> result [hres heq]; split; [exact hres | rewrite heq].
  by sim.
qed.

lemma fp_add_lazy_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr a0 + val4_arr b0) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> [ha hb].
  have -> :
    Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr a0 + val4_arr b0) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_add_inner(a0, b0) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% P_K1].
  - byequiv fp_add_lazy_equiv; first by rewrite ha hb.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr a0 + val4_arr b0) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_add_inner_spec a0 b0).
qed.

local lemma fp_mul_s_equiv :
  equiv [ Secp256k1_point_ct.M.fp_mul_s ~ Secp256k1_fp.M.fp_mul_stack :
    ={a, b} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc; call fp_reduce512_lazy_equiv.
  inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_mul_s_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> [ha hb].
  have -> :
    Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr aa * val4_arr bb) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_mul_stack(aa, bb) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr aa * val4_arr bb) %% P_K1].
  - byequiv fp_mul_s_equiv; first by rewrite ha hb.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr aa * val4_arr bb) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_sqrt_proof.fp_mul_stack_spec aa bb).
qed.

local lemma fp_sqr_lazy_equiv :
  equiv [ Secp256k1_point_ct.M.fp_sqr_lazy ~ Secp256k1_fp.M.fp_sqr_inner :
    ={a} ==> 0 <= val4_arr res{2} < P_K1 /\ val4_arr res{1} %% P_K1 = val4_arr res{2} ].
proof.
  proc; call fp_reduce512_lazy_equiv.
  inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

lemma fp_sqr_lazy_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_sqr_lazy :
    a = aa ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr aa) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> ha.
  have -> :
    Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m :
       0 <= val4_arr res < W4 /\ val4_arr res %% P_K1 = (val4_arr aa * val4_arr aa) %% P_K1] =
    Pr[Secp256k1_fp.M.fp_sqr_inner(aa) @ &m :
       0 <= val4_arr res < P_K1 /\ val4_arr res = (val4_arr aa * val4_arr aa) %% P_K1].
  - byequiv fp_sqr_lazy_equiv; first by rewrite ha.
    move=> &1 &2 [hr2 heq]; have ? := val4_arr_bounds res{1}; have ? := modz_cmp (val4_arr aa * val4_arr aa) P_K1.
    smt(P_K1_pos P_K1_lt_W4).
  by byphoare (Secp256k1_fp_proof.fp_sqr_inner_spec aa).
qed.

lemma fp_dbl_lazy_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_dbl_lazy :
    a = a0 ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr a0 + val4_arr a0) %% P_K1_val
  ] = 1%r.
proof.
  rewrite -P_K1_eq; proc; wp; skip => />.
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
  have heq1' : val4 s0 s1 s2 s3 + W4 * b2i cf1 = val4_arr a0 + val4_arr a0.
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
    val4_arr a0 + val4_arr a0 - (b2i cf1 + b2i cf2) * P_K1.
  - case cf2 => hcf2.
    + have h0 : W64.to_uint (t0 + W64.of_int K1_P_C) = W64.to_uint t0 + K1_P_C.
      * rewrite add64_eq; [rewrite hKc; exact (hadd0_no_ovf hcf2) | rewrite hKc //].
      rewrite /val4 h0 /P_K1; move: heq1' heq2'; rewrite hcf2 (hcf2_imp hcf2) !b2i1 /=; smt().
    + rewrite W64.addr0_s /val4; move: heq1' heq2'; rewrite hcf2 b2i0 /= /P_K1; smt().
  split; first by smt(val4_arr_bounds).
  rewrite /val4_arr !get_setE //= hfinal_val.
  have -> : (val4_arr a0 + val4_arr a0 - (b2i cf1 + b2i cf2) * P_K1) =
            (val4_arr a0 + val4_arr a0) + (-(b2i cf1 + b2i cf2)) * P_K1 by smt().
  by rewrite modzMDr /val4_arr.
qed.

lemma fp_sub_lazy_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_sub_lazy :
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
    + have -> : u0 - W64.zero = u0 by exact (subw_zero_r u0).
      rewrite /val4; move: heq1' heq2'; rewrite hbf2 b2i0 /= /P_K1; smt().
  split; first by smt(val4_arr_bounds).
  rewrite /val4_arr !get_setE //= hfinal_val modzMDr //.
qed.

lemma fp_mul_small_lazy_spec (aa : W64.t Array4.t) (kk : int) :
  0 <= kk <= 100 =>
  phoare [ Secp256k1_point_ct.M.fp_mul_small_lazy :
    a = aa /\ k = kk ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (kk * val4_arr aa) %% P_K1_val
  ] = 1%r.
proof.
  move=> hk; rewrite -P_K1_eq; proc; inline Secp256k1_point_ct.M.mulx_u64; wp; skip => />.
  rewrite !set0_64E /=.
  have hm_u : W64.to_uint (W64.of_int kk) = kk by rewrite W64.of_uintK W64_mod /W; smt().
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hrow := row0_mul_eq (W64.of_int kk) aa.[0] aa.[1] aa.[2] aa.[3].
  move: hrow;
  case (MULX_64 (W64.of_int kk) aa.[0]) => r1_0 r0 /=;
  case (MULX_64 (W64.of_int kk) aa.[1]) => r2_0 lo1 /=;
  case (ADCX_64 r1_0 lo1 false) => cf1 r1 /=;
  case (MULX_64 (W64.of_int kk) aa.[2]) => r3_0 lo2 /=;
  case (ADCX_64 r2_0 lo2 cf1) => cf2 r2 /=;
  case (MULX_64 (W64.of_int kk) aa.[3]) => hi lo3 /=;
  case (ADCX_64 r3_0 lo3 cf2) => cf3 r3 /=;
  case (ADCX_64 hi W64.zero cf3) => _cf4 hi' /= [_ hrow_val].
  have ha_bnd := val4_arr_bounds aa; have hr4_bnd := val4_bounds r0 r1 r2 r3.
  have hhi'_bnd : 0 <= W64.to_uint hi' < 100.
  - move: hrow_val ha_bnd hr4_bnd; rewrite hm_u /val5 /val4_arr /W4 /W3 /W2 /W; smt().
  have hm2 := mulx_eq (W64.of_int K1_P_C) hi'; move: hm2.
  case (MULX_64 (W64.of_int K1_P_C) hi') => hi2 lo2' /= em2.
  have hhi2 : W64.to_uint hi2 = 0 /\ W64.to_uint lo2' = K1_P_C * W64.to_uint hi'.
  - have ? := to_uint_bound lo2'; have ? := to_uint_bound hi2; move: em2 hhi'_bnd; rewrite /W; smt().
  have hc := add4_chain r0 r1 r2 r3 lo2' W64.zero W64.zero W64.zero false; move: hc.
  case (ADCX_64 r0 lo2' false) => d1 s0 /=;
  case (ADCX_64 r1 W64.zero d1) => d2 s1 /=;
  case (ADCX_64 r2 W64.zero d2) => d3 s2 /=;
  case (ADCX_64 r3 W64.zero d3) => cf s3 /= heq_add.
  have heq_add' : val4 s0 s1 s2 s3 + W4 * b2i cf = val4 r0 r1 r2 r3 + K1_P_C * W64.to_uint hi'.
  - by move: heq_add hhi2; rewrite /val4 !W64.to_uint0 b2i0 /=; smt().
  have hno_ovf : cf => W64.to_uint s0 + K1_P_C < W.
  - move=> hcf.
    have hs_small : val4 s0 s1 s2 s3 < K1_P_C * W64.to_uint hi'.
    + move: heq_add' hr4_bnd; rewrite hcf b2i1 /=; smt().
    have ? : W64.to_uint s0 <= val4 s0 s1 s2 s3.
    + have ? := to_uint_bound s1; have ? := to_uint_bound s2; have ? := to_uint_bound s3.
      rewrite /val4 /W3 /W2 /W; smt().
    move: hs_small hhi'_bnd; rewrite /W; smt().
  have hfinal_val :
    val4 (s0 + (if cf then W64.of_int K1_P_C else W64.zero)) s1 s2 s3 =
    kk * val4_arr aa - (W64.to_uint hi' + b2i cf) * P_K1.
  - case cf => hcf.
    + have h0 : W64.to_uint (s0 + W64.of_int K1_P_C) = W64.to_uint s0 + K1_P_C.
      * rewrite add64_eq; [rewrite hKc; exact (hno_ovf hcf) | rewrite hKc //].
      have hs0 : val4 (s0 + W64.of_int K1_P_C) s1 s2 s3 = val4 s0 s1 s2 s3 + K1_P_C by rewrite /val4 h0; ring.
      move: hrow_val heq_add'; rewrite hs0 /val5 /val4_arr hm_u /P_K1 hcf b2i1 /=; smt().
    + move: hrow_val heq_add'; rewrite W64.addr0_s /val5 /val4_arr hm_u /P_K1 hcf b2i0 /=; smt().
  split; first by smt(val4_arr_bounds).
  rewrite /val4_arr !get_setE //= hfinal_val.
  have -> : kk * val4_arr aa - (W64.to_uint hi' + b2i cf) * P_K1 =
            kk * val4_arr aa + (-(W64.to_uint hi' + b2i cf)) * P_K1 by ring.
  by rewrite modzMDr /val4_arr.
qed.

local lemma fn_add_inner_equiv :
  equiv [ Secp256k1_point_ct.M.fn_add_inner ~ MemBridge.fn_add_from_arr :
    a{1} = aa{2} /\ b{1} = bb{2} ==> ={res} ].
proof.
  proc.
  inline Secp256k1_fn.M.sfj_k1_fn_add.
  seq 0 20 : (={a, b} /\ rp{2} = W64.of_int 64).
  - wp; skip => &1 &2 [<- <-].
    rewrite /= !protect_64E /=.
    have ha := store4_load_off Glob.mem{2} W64.zero a{1}.[0] a{1}.[1] a{1}.[2] a{1}.[3].
    have hb := store4_load_off (store4 Glob.mem{2} W64.zero a{1}.[0] a{1}.[1] a{1}.[2] a{1}.[3])
                 (W64.of_int 32) b{1}.[0] b{1}.[1] b{1}.[2] b{1}.[3].
    move: ha hb; rewrite !W64.to_uint0 !W64.of_uintK !W64_mod /W /= => -[ha0 [ha1 [ha2 ha3]]] [hb0 [hb1 [hb2 hb3]]].
    have hda : forall addr, (addr + 8 <= 32 \/ 64 <= addr) =>
      loadW64 (store4 (store4 Glob.mem{2} W64.zero a{1}.[0] a{1}.[1] a{1}.[2] a{1}.[3])
                      (W64.of_int 32) b{1}.[0] b{1}.[1] b{1}.[2] b{1}.[3]) addr =
      loadW64 (store4 Glob.mem{2} W64.zero a{1}.[0] a{1}.[1] a{1}.[2] a{1}.[3]) addr.
    + by move=> addr h; apply store4_loadW64_disjoint; rewrite W64.of_uintK W64_mod /W /=; exact h.
    rewrite (hda 0 _) // (hda 8 _) // (hda 16 _) // (hda 24 _) // ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3.
    by split; apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
  seq 54 54 : (={a} /\ rp{2} = W64.of_int 64); first by conseq (: ={a, b} ==> ={a}) => //; sim.
  seq 1 1 : (={a} /\ rp{2} = W64.of_int 64); first by call fn_canon_equiv; skip => &1 &2 [-> ->].
  wp; skip => &1 &2 [<- ->].
  rewrite /=.
  have [-> [-> [-> ->]]] := store4_raw_load_off Glob.mem{2} 64 a{1}.[0] a{1}.[1] a{1}.[2] a{1}.[3].
  by apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
qed.

lemma fn_add_inner_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fn_add_inner :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split; first by done.
  move=> [ha hb].
  have -> :
    Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1] =
    Pr[MemBridge.fn_add_from_arr(a0, b0) @ &m :
       0 <= val4_arr res < N_K1 /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1].
  - byequiv fn_add_inner_equiv; [by rewrite ha hb | by move=> &1 &2 ->].
  by byphoare (fn_add_from_arr_spec Glob.mem{m} a0 b0).
qed.

lemma fn_mul_s_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fn_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% N_K1
  ].
proof.
  proc.
  seq 36 : (a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\ b = bb /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint aa.[0] * val4_arr bb).
  - inline Secp256k1_point_ct.M.mulx_u64; wp; skip => />.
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
  - inline Secp256k1_point_ct.M.mulx_u64; wp; skip => /> &hr hrow0.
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
  - inline Secp256k1_point_ct.M.mulx_u64; wp; skip => /> &hr hrow1.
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
  - inline Secp256k1_point_ct.M.mulx_u64; wp; skip => /> &hr hrow2.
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
  phoare [ Secp256k1_point_ct.M.fn_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% N_K1_val
  ] = 1%r.
proof.
  rewrite -N_K1_eq; conseq (: true ==> true) (fn_mul_s_hoare aa bb) => //.
  by proc; inline *; islossless.
qed.

(* ============================================================================ *)
(* Layer B: SafeGCD Constant-Time Inversions Mod P_K1 and N_K1                  *)
(* ============================================================================ *)

local lemma sg_madd_sn_fp_equiv :
  equiv [ Secp256k1_point_ct.M.sg_madd_sn ~ Secp256k1_fp.M.sg_madd_sn :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fp.M.mulx_u64; by sim.
qed.

local lemma sg_madd_ss_fp_equiv :
  equiv [ Secp256k1_point_ct.M.sg_madd_ss ~ Secp256k1_fp.M.sg_madd_ss :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fp.M.mulx_u64; by sim.
qed.

local lemma sg_asr62_fp_equiv :
  equiv [ Secp256k1_point_ct.M.sg_asr62 ~ Secp256k1_fp.M.sg_asr62 :
    ={hi, lo} ==> ={res} ].
proof. by proc; sim. qed.

local lemma sg_madd_sn_fn_equiv :
  equiv [ Secp256k1_point_ct.M.sg_madd_sn ~ Secp256k1_fn.M.sg_madd_sn :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fn.M.mulx_u64; by sim.
qed.

local lemma sg_madd_ss_fn_equiv :
  equiv [ Secp256k1_point_ct.M.sg_madd_ss ~ Secp256k1_fn.M.sg_madd_ss :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof.
  proc; inline Secp256k1_point_ct.M.mulx_u64 Secp256k1_fn.M.mulx_u64; by sim.
qed.

local lemma sg_asr62_fn_equiv :
  equiv [ Secp256k1_point_ct.M.sg_asr62 ~ Secp256k1_fn.M.sg_asr62 :
    ={hi, lo} ==> ={res} ].
proof. by proc; sim. qed.

local lemma sg62_update_fg_one_fp_equiv :
  equiv [ Secp256k1_point_ct.M.sg62_update_fg_one ~ Secp256k1_fp.M.sg62_update_fg_one :
    ={f, g, u, v} ==> ={res} ].
proof.
  proc.
  inline Secp256k1_point_ct.M.sg_madd_sn Secp256k1_point_ct.M.sg_madd_ss Secp256k1_point_ct.M.sg_asr62 Secp256k1_point_ct.M.mulx_u64.
  inline Secp256k1_fp.M.sg_madd_sn Secp256k1_fp.M.sg_madd_ss Secp256k1_fp.M.sg_asr62 Secp256k1_fp.M.mulx_u64.
  by sim.
qed.

local lemma sg62_update_fg_one_fn_equiv :
  equiv [ Secp256k1_point_ct.M.sg62_update_fg_one ~ Secp256k1_fn.M.sg62_update_fg_one :
    ={f, g, u, v} ==> ={res} ].
proof.
  proc.
  inline Secp256k1_point_ct.M.sg_madd_sn Secp256k1_point_ct.M.sg_madd_ss Secp256k1_point_ct.M.sg_asr62 Secp256k1_point_ct.M.mulx_u64.
  inline Secp256k1_fn.M.sg_madd_sn Secp256k1_fn.M.sg_madd_ss Secp256k1_fn.M.sg_asr62 Secp256k1_fn.M.mulx_u64.
  by sim.
qed.

local lemma sg59_divsteps_fp_equiv :
  equiv [ Secp256k1_point_ct.M.sg59_divsteps ~ Secp256k1_fp.M.sg59_divsteps :
    (zeta_0{1}, f0{1}, g0{1}) = (zeta_0{2}, f0{2}, g0{2}) ==>
    res{1}.`1 = res{2}.`1 /\ res{1}.`2 = res{2}.`2 /\
    res{1}.`3 = res{2}.`3 /\ res{1}.`4 = res{2}.`4 /\ res{1}.`5 = res{2}.`5 ].
proof.
  proc; wp.
  while (={cont, i, zeta_0, f, g, u, v, q, r}).
  - by wp; skip => />.
  - by wp; skip => />.
qed.

local lemma sg59_divsteps_fn_equiv :
  equiv [ Secp256k1_point_ct.M.sg59_divsteps ~ Secp256k1_fn.M.sg59_divsteps :
    (zeta_0{1}, f0{1}, g0{1}) = (zeta_0{2}, f0{2}, g0{2}) ==>
    res{1}.`1 = res{2}.`1 /\ res{1}.`2 = res{2}.`2 /\
    res{1}.`3 = res{2}.`3 /\ res{1}.`4 = res{2}.`4 /\ res{1}.`5 = res{2}.`5 ].
proof.
  proc; wp.
  while (={cont, i, zeta_0, f, g, u, v, q, r}).
  - by wp; skip => />.
  - by wp; skip => />.
qed.

local lemma fp_sg62_update_de_one_equiv :
  equiv [ Secp256k1_point_ct.M.sg62_update_de_one ~ Secp256k1_fp.M.fp_sg62_update_de_one :
    ={d, e, u, v} /\
    m0{1} = 4611686014132419631 /\ m1{1} = 4611686018427387903 /\
    m2{1} = 4611686018427387903 /\ m3{1} = 4611686018427387903 /\
    m4{1} = 255 /\ iNV62{1} = 2866531139136965327 ==>
    ={res} ].
proof.
  proc.
  inline Secp256k1_point_ct.M.sg_madd_sn Secp256k1_point_ct.M.sg_madd_ss Secp256k1_point_ct.M.sg_asr62 Secp256k1_point_ct.M.mulx_u64.
  inline Secp256k1_fp.M.sg_madd_sn Secp256k1_fp.M.sg_madd_ss Secp256k1_fp.M.sg_asr62 Secp256k1_fp.M.mulx_u64.
  by wp; skip => /> &1 &2 -> -> -> -> -> ->.
qed.

local lemma fn_sg62_update_de_one_equiv :
  equiv [ Secp256k1_point_ct.M.sg62_update_de_one ~ Secp256k1_fn.M.fn_sg62_update_de_one :
    ={d, e, u, v} /\
    m0{1} = 4598842128380346689 /\ m1{1} = 3079181878673178862 /\
    m2{1} = 4611686018427387883 /\ m3{1} = 4611686018427387903 /\
    m4{1} = 255 /\ iNV62{1} = 3815112494326173377 ==>
    ={res} ].
proof.
  proc.
  inline Secp256k1_point_ct.M.sg_madd_sn Secp256k1_point_ct.M.sg_madd_ss Secp256k1_point_ct.M.sg_asr62 Secp256k1_point_ct.M.mulx_u64.
  inline Secp256k1_fn.M.sg_madd_sn Secp256k1_fn.M.sg_madd_ss Secp256k1_fn.M.sg_asr62 Secp256k1_fn.M.mulx_u64.
  by wp; skip => /> &1 &2 -> -> -> -> -> ->.
qed.

local lemma fp_inv_ct_fn_equiv :
  equiv [ Secp256k1_point_ct.M.fp_inv_ct_fn ~ MemBridge.fp_inv_from_arr :
    in_p{1} = aa{2} ==> res{1}.`1 = res{2} ].
proof.
  proc.
  seq 5 3 : (x{1}.[0] = loadW64 Glob.mem{2} 64 /\
             x{1}.[1] = loadW64 Glob.mem{2} 72 /\
             x{1}.[2] = loadW64 Glob.mem{2} 80 /\
             x{1}.[3] = loadW64 Glob.mem{2} 88).
  - inline Secp256k1_fp.M.sfj_k1_fp_inv_ct Secp256k1_point_ct.M.sg59_inv_generic.
    seq 220 221 : (={t0, t1, t2, t3} /\ s_rp{2} = W64.of_int 64).
    + seq 89 90 : (={d, f} /\ m0{1} = 4611686014132419631 /\ m1{1} = 4611686018427387903 /\
                   m2{1} = 4611686018427387903 /\ m3{1} = 4611686018427387903 /\
                   m4{1} = 255 /\ s_rp{2} = W64.of_int 64).
      * conseq (: _ ==>
             ={cont, iter, s_iter, zeta_0, s_zeta, f, g, d, e} /\
             m0{1} = 4611686014132419631 /\ m1{1} = 4611686018427387903 /\
             m2{1} = 4611686018427387903 /\ m3{1} = 4611686018427387903 /\
             m4{1} = 255 /\ iNV62{1} = 2866531139136965327 /\ s_rp{2} = W64.of_int 64 /\ rp{2} = W64.of_int 64) => //.
        while (={cont, iter, s_iter, zeta_0, s_zeta, f, g, d, e} /\
               m0{1} = 4611686014132419631 /\ m1{1} = 4611686018427387903 /\
               m2{1} = 4611686018427387903 /\ m3{1} = 4611686018427387903 /\
               m4{1} = 255 /\ iNV62{1} = 2866531139136965327 /\ s_rp{2} = W64.of_int 64 /\ rp{2} = W64.of_int 64).
        - wp; while (j0{1} = j{2} /\ 0 <= j{2} <= 5 /\ ={nd, ne, nf, ng, d, e, f, g}).
          + by wp; skip => />; smt().
          wp; call sg62_update_fg_one_fp_equiv; call fp_sg62_update_de_one_equiv.
          wp; call sg62_update_fg_one_fp_equiv; call fp_sg62_update_de_one_equiv.
          wp; call sg59_divsteps_fp_equiv; wp; skip => />; rewrite !protect_64E //=.
        wp; while (j0{1} = j{2} /\ 0 <= j{2} <= 5 /\ ={nd, ne, nf, ng, d, e, f, g}).
        - by wp; skip => />; smt().
        wp; call sg62_update_fg_one_fp_equiv; call fp_sg62_update_de_one_equiv.
        wp; call sg62_update_fg_one_fp_equiv; call fp_sg62_update_de_one_equiv.
        wp; call sg59_divsteps_fp_equiv; wp.
        call fp_canon_equiv; wp.
        while {1} (0 <= j{1} <= 4 /\
                   forall k, 0 <= k < j{1} => x{1}.[k] = in_p{1}.[k]) (4 - j{1}).
        - move=> &m z; wp; skip => &1 />; smt(Array4.get_setE).
        wp; skip => &1 &2 <-.
        rewrite /= !protect_64E /=.
        have ha := store4_load_off Glob.mem{2} W64.zero in_p{1}.[0] in_p{1}.[1] in_p{1}.[2] in_p{1}.[3].
        move: ha; rewrite !W64.to_uint0 /= => -[ha0 [ha1 [ha2 ha3]]].
        rewrite ha0 ha1 ha2 ha3.
        split; first by smt().
        move=> j_L x_L; split; first by smt().
        move=> hj [hjl hxall].
        split; first by apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
        by move=> /> *; rewrite ?protect_64E //=.
      * by wp; skip => &1 &2 />.
    + wp; skip => &1 &2 [[<- [<- [<- <-]]] ->].
      rewrite /= !protect_64E /= ?Array4.get_setE /=.
      have [-> [-> [-> ->]]] := store4_raw_load_off Glob.mem{2} 64 t0{1} t1{1} t2{1} t3{1}.
      by done.
  - wp.
    while {1} (0 <= j{1} <= 4 /\
               x{1}.[0] = loadW64 Glob.mem{2} 64 /\ x{1}.[1] = loadW64 Glob.mem{2} 72 /\
               x{1}.[2] = loadW64 Glob.mem{2} 80 /\ x{1}.[3] = loadW64 Glob.mem{2} 88 /\
               forall k, 0 <= k < j{1} => out_p{1}.[k] = x{1}.[k]) (4 - j{1}).
    + move=> &m z; wp; skip => &1 />; smt(Array4.get_setE).
    wp; skip => &1 &2 [h0 [h1 [h2 h3]]].
    split; first by rewrite ?h0 ?h1 ?h2 ?h3; smt().
    move=> j1 out1; split; first by smt().
    by move=> hj hinv; apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
qed.

lemma fp_inv_ct_fn_spec (op0 ip0 : W64.t Array4.t) (msf0 : W64.t) :
  phoare [ Secp256k1_point_ct.M.fp_inv_ct_fn :
    out_p = op0 /\ in_p = ip0 /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < P_K1_val /\
    (let a_c = val4_arr ip0 %% P_K1_val in
      (a_c = 0 => val4_arr res.`1 = 0) /\
      (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1))
  ] = 1%r.
proof.
  rewrite -P_K1_eq; bypr => &m; split; first by done.
  move=> [_ [hip _]].
  have -> :
    Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
       0 <= val4_arr res.`1 < P_K1 /\
       (let a_c = val4_arr ip0 %% P_K1 in
         (a_c = 0 => val4_arr res.`1 = 0) /\
         (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1 = 1))] =
    Pr[MemBridge.fp_inv_from_arr(ip0) @ &m :
       0 <= val4_arr res < P_K1 /\
       (let a_c = val4_arr ip0 %% P_K1 in
         (a_c = 0 => val4_arr res = 0) /\
         (a_c <> 0 => (val4_arr res * a_c) %% P_K1 = 1))].
  - byequiv fp_inv_ct_fn_equiv; [by rewrite hip | by move=> &1 &2 ->].
  by byphoare (fp_inv_from_arr_spec Glob.mem{m} ip0).
qed.

local lemma fn_inv_ct_fn_equiv :
  equiv [ Secp256k1_point_ct.M.fn_inv_ct_fn ~ MemBridge.fn_inv_from_arr :
    in_p{1} = aa{2} ==> res{1}.`1 = res{2} ].
proof.
  proc.
  seq 5 3 : (x{1}.[0] = loadW64 Glob.mem{2} 64 /\
             x{1}.[1] = loadW64 Glob.mem{2} 72 /\
             x{1}.[2] = loadW64 Glob.mem{2} 80 /\
             x{1}.[3] = loadW64 Glob.mem{2} 88).
  - inline Secp256k1_fn.M.sfj_k1_fn_inv_ct Secp256k1_point_ct.M.sg59_inv_generic.
    seq 220 221 : (={t0, t1, t2, t3} /\ s_rp{2} = W64.of_int 64).
    + seq 89 90 : (={d, f} /\ m0{1} = 4598842128380346689 /\ m1{1} = 3079181878673178862 /\
                   m2{1} = 4611686018427387883 /\ m3{1} = 4611686018427387903 /\
                   m4{1} = 255 /\ s_rp{2} = W64.of_int 64).
      * conseq (: _ ==>
             ={cont, iter, s_iter, zeta_0, s_zeta, f, g, d, e} /\
             m0{1} = 4598842128380346689 /\ m1{1} = 3079181878673178862 /\
             m2{1} = 4611686018427387883 /\ m3{1} = 4611686018427387903 /\
             m4{1} = 255 /\ iNV62{1} = 3815112494326173377 /\ s_rp{2} = W64.of_int 64 /\ rp{2} = W64.of_int 64) => //.
        while (={cont, iter, s_iter, zeta_0, s_zeta, f, g, d, e} /\
               m0{1} = 4598842128380346689 /\ m1{1} = 3079181878673178862 /\
               m2{1} = 4611686018427387883 /\ m3{1} = 4611686018427387903 /\
               m4{1} = 255 /\ iNV62{1} = 3815112494326173377 /\ s_rp{2} = W64.of_int 64 /\ rp{2} = W64.of_int 64).
        - wp; while (j0{1} = j{2} /\ 0 <= j{2} <= 5 /\ ={nd, ne, nf, ng, d, e, f, g}).
          + by wp; skip => />; smt().
          wp; call sg62_update_fg_one_fn_equiv; call fn_sg62_update_de_one_equiv.
          wp; call sg62_update_fg_one_fn_equiv; call fn_sg62_update_de_one_equiv.
          wp; call sg59_divsteps_fn_equiv; wp; skip => />; rewrite !protect_64E //=.
        wp; while (j0{1} = j{2} /\ 0 <= j{2} <= 5 /\ ={nd, ne, nf, ng, d, e, f, g}).
        - by wp; skip => />; smt().
        wp; call sg62_update_fg_one_fn_equiv; call fn_sg62_update_de_one_equiv.
        wp; call sg62_update_fg_one_fn_equiv; call fn_sg62_update_de_one_equiv.
        wp; call sg59_divsteps_fn_equiv; wp.
        call fn_canon_equiv; wp.
        while {1} (0 <= j{1} <= 4 /\
                   forall k, 0 <= k < j{1} => x{1}.[k] = in_p{1}.[k]) (4 - j{1}).
        - move=> &m z; wp; skip => &1 />; smt(Array4.get_setE).
        wp; skip => &1 &2 <-.
        rewrite /= !protect_64E /=.
        have ha := store4_load_off Glob.mem{2} W64.zero in_p{1}.[0] in_p{1}.[1] in_p{1}.[2] in_p{1}.[3].
        move: ha; rewrite !W64.to_uint0 /= => -[ha0 [ha1 [ha2 ha3]]].
        rewrite ha0 ha1 ha2 ha3.
        split; first by smt().
        move=> j_L x_L; split; first by smt().
        move=> hj [hjl hxall].
        split; first by apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
        by move=> /> *; rewrite ?protect_64E //=.
      * by wp; skip => &1 &2 />.
    + wp; skip => &1 &2 [[<- [<- [<- <-]]] ->].
      rewrite /= !protect_64E /= ?Array4.get_setE /=.
      have [-> [-> [-> ->]]] := store4_raw_load_off Glob.mem{2} 64 t0{1} t1{1} t2{1} t3{1}.
      by done.
  - wp.
    while {1} (0 <= j{1} <= 4 /\
               x{1}.[0] = loadW64 Glob.mem{2} 64 /\ x{1}.[1] = loadW64 Glob.mem{2} 72 /\
               x{1}.[2] = loadW64 Glob.mem{2} 80 /\ x{1}.[3] = loadW64 Glob.mem{2} 88 /\
               forall k, 0 <= k < j{1} => out_p{1}.[k] = x{1}.[k]) (4 - j{1}).
    + move=> &m z; wp; skip => &1 />; smt(Array4.get_setE).
    wp; skip => &1 &2 [h0 [h1 [h2 h3]]].
    split; first by rewrite ?h0 ?h1 ?h2 ?h3; smt().
    move=> j1 out1; split; first by smt().
    by move=> hj hinv; apply Array4.ext_eq => i hi; rewrite !get_setE //=; smt().
qed.

lemma fn_inv_ct_fn_spec (op0 ip0 : W64.t Array4.t) (msf0 : W64.t) :
  phoare [ Secp256k1_point_ct.M.fn_inv_ct_fn :
    out_p = op0 /\ in_p = ip0 /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < N_K1_val /\
    (let a_c = val4_arr ip0 %% N_K1_val in
      (a_c = 0 => val4_arr res.`1 = 0) /\
      (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1))
  ] = 1%r.
proof.
  rewrite -N_K1_eq; bypr => &m; split; first by done.
  move=> [_ [hip _]].
  have -> :
    Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
       0 <= val4_arr res.`1 < N_K1 /\
       (let a_c = val4_arr ip0 %% N_K1 in
         (a_c = 0 => val4_arr res.`1 = 0) /\
         (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1 = 1))] =
    Pr[MemBridge.fn_inv_from_arr(ip0) @ &m :
       0 <= val4_arr res < N_K1 /\
       (let a_c = val4_arr ip0 %% N_K1 in
         (a_c = 0 => val4_arr res = 0) /\
         (a_c <> 0 => (val4_arr res * a_c) %% N_K1 = 1))].
  - byequiv fn_inv_ct_fn_equiv; [by rewrite hip | by move=> &1 &2 ->].
  by byphoare (fn_inv_from_arr_spec Glob.mem{m} ip0).
qed.

end section.

(* ============================================================================ *)
(* Layer C: Field Bridge, RCB Point Arithmetic & Constant-Time Comb             *)
(* ============================================================================ *)

op arr4_fp (a : W64.t Array4.t) : K1.Fp.zmod = K1.Fp.inzmod (val4_arr a).

op arr12_x (p : W64.t Array12.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4 p.[0] p.[1] p.[2] p.[3]).
op arr12_y (p : W64.t Array12.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4 p.[4] p.[5] p.[6] p.[7]).
op arr12_z (p : W64.t Array12.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4 p.[8] p.[9] p.[10] p.[11]).
op arr12_to_proj (p : W64.t Array12.t) : proj_pt =
  (arr12_x p, arr12_y p, arr12_z p).

op arr8_x (q : W64.t Array8.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4 q.[0] q.[1] q.[2] q.[3]).
op arr8_y (q : W64.t Array8.t) : K1.Fp.zmod =
  K1.Fp.inzmod (val4 q.[4] q.[5] q.[6] q.[7]).
op arr8_to_aff (q : W64.t Array8.t) : K1.Fp.zmod * K1.Fp.zmod =
  (arr8_x q, arr8_y q).

lemma k1_inzmod_mod_eq (x y : int) :
  x %% P_K1_val = y %% P_K1_val => K1.Fp.inzmod x = K1.Fp.inzmod y.
proof. by move=> h; apply K1.Fp.asint_inj; rewrite !K1.Fp.inzmodK h. qed.

section RCB.
import K1.Fp.
import K1.Fp.ZModpField.

local lemma fp_add_lazy_ll : islossless Secp256k1_point_ct.M.fp_add_lazy.
proof. by proc; inline *; islossless. qed.

local lemma fp_sub_lazy_ll : islossless Secp256k1_point_ct.M.fp_sub_lazy.
proof. by proc; inline *; islossless. qed.

local lemma fp_dbl_lazy_ll : islossless Secp256k1_point_ct.M.fp_dbl_lazy.
proof. by proc; inline *; islossless. qed.

local lemma fp_mul_s_ll : islossless Secp256k1_point_ct.M.fp_mul_s.
proof. by proc; inline *; islossless. qed.

local lemma fp_sqr_lazy_ll : islossless Secp256k1_point_ct.M.fp_sqr_lazy.
proof. by proc; inline *; islossless. qed.

local lemma fp_mul_small_lazy_ll : islossless Secp256k1_point_ct.M.fp_mul_small_lazy.
proof. by proc; inline *; islossless. qed.

local lemma fp_add_lazy_fp_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = arr4_fp a0 + arr4_fp b0
  ] = 1%r.
proof.
  proc *; call (fp_add_lazy_spec a0 b0); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodD; apply k1_inzmod_mod_eq.
qed.

local lemma fp_add_lazy_fp_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_add_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = arr4_fp a0 + arr4_fp b0
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have h1 : Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp a0 + arr4_fp b0] = 1%r
    by byphoare (fp_add_lazy_fp_spec a0 b0).
  have hle : Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp a0 + arr4_fp b0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp a0 + arr4_fp b0)] =
              Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_add_lazy(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp a0 + arr4_fp b0]
    by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_sub_lazy_fp_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_sub_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = arr4_fp a0 - arr4_fp b0
  ] = 1%r.
proof.
  proc *; call (fp_sub_lazy_spec a0 b0); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodB; apply k1_inzmod_mod_eq.
qed.

local lemma fp_sub_lazy_fp_hoare (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_sub_lazy :
    a = a0 /\ b = b0 ==>
    arr4_fp res = arr4_fp a0 - arr4_fp b0
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have h1 : Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp a0 - arr4_fp b0] = 1%r
    by byphoare (fp_sub_lazy_fp_spec a0 b0).
  have hle : Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp a0 - arr4_fp b0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp a0 - arr4_fp b0)] =
              Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_sub_lazy(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp a0 - arr4_fp b0]
    by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_dbl_lazy_fp_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_dbl_lazy :
    a = a0 ==>
    arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0
  ] = 1%r.
proof.
  proc *; call (fp_dbl_lazy_spec a0); skip => /> res0 _ hmod.
  rewrite /arr4_fp -K1.Fp.inzmodM (_ : 2 * val4_arr a0 = Int.(+) (val4_arr a0) (val4_arr a0)) 1:/#.
  by apply k1_inzmod_mod_eq.
qed.

local lemma fp_dbl_lazy_fp_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_dbl_lazy :
    a = a0 ==>
    arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0
  ].
proof.
  bypr => &m; split; first by done.
  move=> ha.
  have h1 : Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0] = 1%r
    by byphoare (fp_dbl_lazy_fp_spec a0).
  have hle : Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : !(arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : !(arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0)] =
              Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_dbl_lazy(a{m}) @ &m : arr4_fp res = K1.Fp.inzmod 2 * arr4_fp a0]
    by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_mul_s_fp_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_mul_s :
    a = aa /\ b = bb ==>
    arr4_fp res = arr4_fp aa * arr4_fp bb
  ] = 1%r.
proof.
  proc *; call (fp_mul_s_spec aa bb); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodM; apply k1_inzmod_mod_eq.
qed.

local lemma fp_mul_s_fp_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_mul_s :
    a = aa /\ b = bb ==>
    arr4_fp res = arr4_fp aa * arr4_fp bb
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have h1 : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp aa * arr4_fp bb] = 1%r
    by byphoare (fp_mul_s_fp_spec aa bb).
  have hle : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp aa * arr4_fp bb)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : !(arr4_fp res = arr4_fp aa * arr4_fp bb)] =
              Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : arr4_fp res = arr4_fp aa * arr4_fp bb]
    by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_sqr_lazy_fp_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_point_ct.M.fp_sqr_lazy :
    a = aa ==>
    arr4_fp res = arr4_fp aa * arr4_fp aa
  ] = 1%r.
proof.
  proc *; call (fp_sqr_lazy_spec aa); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodM; apply k1_inzmod_mod_eq.
qed.

local lemma fp_sqr_lazy_fp_hoare (aa : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_sqr_lazy :
    a = aa ==>
    arr4_fp res = arr4_fp aa * arr4_fp aa
  ].
proof.
  bypr => &m; split; first by done.
  move=> ha.
  have h1 : Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : arr4_fp res = arr4_fp aa * arr4_fp aa] = 1%r
    by byphoare (fp_sqr_lazy_fp_spec aa).
  have hle : Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : !(arr4_fp res = arr4_fp aa * arr4_fp aa)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : !(arr4_fp res = arr4_fp aa * arr4_fp aa)] =
              Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_sqr_lazy(a{m}) @ &m : arr4_fp res = arr4_fp aa * arr4_fp aa]
    by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_mul_small_lazy_fp_spec (aa : W64.t Array4.t) (kk : int) :
  0 <= kk <= 100 =>
  phoare [ Secp256k1_point_ct.M.fp_mul_small_lazy :
    a = aa /\ k = kk ==>
    arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa
  ] = 1%r.
proof.
  move=> hk; proc *; call (fp_mul_small_lazy_spec aa kk hk); skip => /> res0 _ hmod.
  by rewrite /arr4_fp -K1.Fp.inzmodM; apply k1_inzmod_mod_eq.
qed.

local lemma fp_mul_small_lazy_fp_hoare (aa : W64.t Array4.t) (kk : int) :
  0 <= kk <= 100 =>
  hoare [ Secp256k1_point_ct.M.fp_mul_small_lazy :
    a = aa /\ k = kk ==>
    arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa
  ].
proof.
  move=> hk; bypr => &m; split; first by done.
  move=> [ha hkeq].
  have h1 : Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa] = 1%r
    by byphoare (fp_mul_small_lazy_fp_spec aa kk hk).
  have hle : Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : !(arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : !(arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa)] =
              Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : true] -
              Pr[Secp256k1_point_ct.M.fp_mul_small_lazy(a{m}, k{m}) @ &m : arr4_fp res = K1.Fp.inzmod kk * arr4_fp aa]
    by rewrite Pr[mu_not].
  smt().
qed.

lemma rcb_dbl_hoare (p0 : W64.t Array12.t) :
  hoare [ Secp256k1_point_ct.M.rcb_dbl :
    p = p0 ==>
    arr12_to_proj res = rcb_dbl_fp (arr12_to_proj p0)
  ].
proof.
  proc.
  pose X := arr12_x p0; pose Y := arr12_y p0; pose Z := arr12_z p0.
  pose t0 := Y * Y; pose z3_0 := K1.Fp.inzmod 8 * t0; pose t1 := Y * Z.
  pose t2 := K1.Fp.inzmod 21 * (Z * Z); pose x3_t := t2 * z3_0; pose y3_t := t0 + t2.
  pose z3 := t1 * z3_0; pose t0p := t0 - K1.Fp.inzmod 3 * t2.
  seq 11 : (p = p0); first by wp; skip => />.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z).
  - rcondt 2; [by wp; skip => /> |]; rcondt 6; [by wp; skip => /> |];
    rcondt 10; [by wp; skip => /> |]; rcondt 14; [by wp; skip => /> |];
    rcondf 18; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /X /Y /Z /arr4_fp /arr12_x /arr12_y /arr12_z /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp a = Y).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp a = t0).
  - by ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [h1 [h2 [h3 ha]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp a = t0 /\ arr4_fp st0 = t0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp a = z3_0 /\ arr4_fp st0 = t0).
  - by ecall (fp_mul_small_lazy_fp_hoare a 8 _); [skip => &hr [h1 [h2 [h3 [ha h4]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 ha h4] | smt()].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp a = Y).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp a = t1).
  - by ecall (fp_mul_s_fp_hoare a sz); skip => &hr [h1 [h2 [hsz [h3 [h4 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hsz h3 h4 ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz = Z /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = Z).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = Z * Z).
  - by ecall (fp_sqr_lazy_fp_hoare a); skip => &hr [h1 [h2 [h3 [h4 [h5 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha].
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = t2).
  - by ecall (fp_mul_small_lazy_fp_hoare a 21 _); [skip => &hr [h1 [h2 [h3 [h4 [h5 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha] | smt()].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp a = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp a = x3_t).
  - by ecall (fp_mul_s_fp_hoare a sz3); skip => &hr [h1 [h2 [hsz3 [h3 [h4 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hsz3 h3 h4 h5 ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp a = t0 /\ arr4_fp b = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp a = y3_t).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [ha hb]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 ha hb].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3_0 /\ arr4_fp st0 = t0 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp a = t1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp st0 = t0 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp a = z3).
  - by ecall (fp_mul_s_fp_hoare a sz3); skip => &hr [h1 [h2 [hsz3 [h3 [h4 [h5 [h6 ha]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hsz3 h3 h4 h5 h6 ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0 /\ arr4_fp st2 = t2 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp b = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp b = K1.Fp.inzmod 3 * t2).
  - by ecall (fp_mul_small_lazy_fp_hoare b 3 _); [skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 hb]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 hb] | smt()].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp b = K1.Fp.inzmod 3 * t2 /\ arr4_fp a = t0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp a = t0p).
  - by ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [hb ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 hb ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp sx3 = x3_t /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp a = t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp sx3 = x3_t /\ arr4_fp st0 = t0p /\ arr4_fp a = t0p * y3_t).
  - by ecall (fp_mul_s_fp_hoare a sy3); skip => &hr [h1 [h2 [h3 [h4 [hsy3 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 hsy3 h5 ha].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0p /\ arr4_fp a = t0p * y3_t /\ arr4_fp b = x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0p /\ arr4_fp a = t0p * y3_t + x3_t).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [ha hb]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 ha hb].
  seq 2 : (arr4_fp sx = X /\ arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0p /\ arr12_y p = t0p * y3_t + x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr12_y /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sy = Y /\ arr4_fp sz3 = z3 /\ arr4_fp st0 = t0p /\ arr12_y p = t0p * y3_t + x3_t /\ arr4_fp a = X).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sz3 = z3 /\ arr4_fp st0 = t0p /\ arr12_y p = t0p * y3_t + x3_t /\ arr4_fp a = X * Y).
  - by ecall (fp_mul_s_fp_hoare a sy); skip => &hr [hsy [h1 [h2 [h3 ha]]]]; split; [by rewrite /= | move=> _ r ->; rewrite hsy h1 h2 h3 ha].
  seq 1 : (arr4_fp sz3 = z3 /\ arr12_y p = t0p * y3_t + x3_t /\ arr4_fp a = (X * Y) * t0p).
  - by ecall (fp_mul_s_fp_hoare a st0); skip => &hr [h1 [hst0 [h2 ha]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 hst0 h2 ha].
  seq 1 : (arr4_fp sz3 = z3 /\ arr12_y p = t0p * y3_t + x3_t /\ arr4_fp a = K1.Fp.inzmod 2 * ((X * Y) * t0p)).
  - by ecall (fp_dbl_lazy_fp_hoare a); skip => &hr [h1 [h2 ha]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 ha].
  rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
  rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
  rcondf 14; [by wp; skip => /> |].
  wp; skip => /> &hr hsz3 hy ha.
  rewrite /arr12_to_proj /rcb_dbl_fp /= -/X -/Y -/Z.
  have -> : arr12_x p{hr}.[0 <- a{hr}.[0]].[8 <- sz3{hr}.[0]].[1 <- a{hr}.[1]].[9 <- sz3{hr}.[1]].[2 <- a{hr}.[2]].[10 <- sz3{hr}.[2]].[3 <- a{hr}.[3]].[11 <- sz3{hr}.[3]] = arr4_fp a{hr}
    by rewrite /arr12_x /arr4_fp /val4_arr !get_setE //=.
  have -> : arr12_y p{hr}.[0 <- a{hr}.[0]].[8 <- sz3{hr}.[0]].[1 <- a{hr}.[1]].[9 <- sz3{hr}.[1]].[2 <- a{hr}.[2]].[10 <- sz3{hr}.[2]].[3 <- a{hr}.[3]].[11 <- sz3{hr}.[3]] = arr12_y p{hr}
    by rewrite /arr12_y !get_setE //=.
  have -> : arr12_z p{hr}.[0 <- a{hr}.[0]].[8 <- sz3{hr}.[0]].[1 <- a{hr}.[1]].[9 <- sz3{hr}.[1]].[2 <- a{hr}.[2]].[10 <- sz3{hr}.[2]].[3 <- a{hr}.[3]].[11 <- sz3{hr}.[3]] = arr4_fp sz3{hr}
    by rewrite /arr12_z /arr4_fp /val4_arr !get_setE //=.
  rewrite ha hy hsz3 /t0p /z3 /y3_t /x3_t /t2 /t1 /z3_0 /t0.
  by split; [ring | split; ring].
qed.

lemma rcb_dbl_ll : islossless Secp256k1_point_ct.M.rcb_dbl.
proof.
  proc.
  while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_dbl_lazy_ll; call fp_mul_s_ll; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sub_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll; call fp_sqr_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sqr_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  by wp; skip => />; smt().
qed.

lemma rcb_dbl_spec (p0 : W64.t Array12.t) :
  phoare [ Secp256k1_point_ct.M.rcb_dbl :
    p = p0 ==>
    arr12_to_proj res = rcb_dbl_fp (arr12_to_proj p0)
  ] = 1%r.
proof. by conseq rcb_dbl_ll (rcb_dbl_hoare p0) => //. qed.

lemma rcb_dbl_valid_hoare (p0 : W64.t Array12.t) (B : K1.pt) (k : int) :
  K1.on_curve B =>
  valid_proj (arr12_to_proj p0) =>
  proj_to_pt (arr12_to_proj p0) = K1.ec_mul k B =>
  hoare [ Secp256k1_point_ct.M.rcb_dbl :
    p = p0 ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (Int.( * ) 2 k) B
  ].
proof.
  move=> hB hv hpt.
  conseq (rcb_dbl_hoare p0) => &hr _ r ->.
  have [hv' hpt'] := rcb_dbl_fp_spec (arr12_to_proj p0) hv.
  rewrite hv' /= hpt' hpt -K1.ec_mul_2; first by exact (K1.ec_mul_on_curve k B hB).
  by rewrite -K1.ec_mul_mul //; exact hB.
qed.

lemma rcb_dbl_valid_spec (p0 : W64.t Array12.t) (B : K1.pt) (k : int) :
  K1.on_curve B =>
  valid_proj (arr12_to_proj p0) =>
  proj_to_pt (arr12_to_proj p0) = K1.ec_mul k B =>
  phoare [ Secp256k1_point_ct.M.rcb_dbl :
    p = p0 ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (Int.( * ) 2 k) B
  ] = 1%r.
proof. by move=> hB hv hpt; conseq rcb_dbl_ll (rcb_dbl_valid_hoare p0 B k hB hv hpt) => //. qed.

lemma rcb_add_mixed_hoare (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  hoare [ Secp256k1_point_ct.M.rcb_add_mixed :
    p = p0 /\ q = q0 ==>
    arr12_to_proj res = rcb_add_mixed_fp (arr12_to_proj p0) (arr8_to_aff q0).`1 (arr8_to_aff q0).`2
  ].
proof.
  proc.
  pose X1 := arr12_x p0; pose Y1 := arr12_y p0; pose Z1 := arr12_z p0.
  pose x2 := arr8_x q0; pose y2 := arr8_y q0.
  pose t0 := X1 * x2; pose t1 := Y1 * y2.
  pose t3 := (X1 + Y1) * (x2 + y2) - (t0 + t1).
  pose t4 := y2 * Z1 + Y1.
  pose y3_t := K1.Fp.inzmod 21 * (x2 * Z1 + X1).
  pose t0p := K1.Fp.inzmod 3 * t0.
  pose t2 := K1.Fp.inzmod 21 * Z1.
  pose z3_t := t1 + t2; pose t1p := t1 - t2; pose x3_t := t4 * y3_t.
  seq 15 : (p = p0 /\ q = q0); first by wp; skip => />.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondt 14; [by wp; skip => /> |]; rcondt 20; [by wp; skip => /> |];
    rcondf 26; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /X1 /Y1 /Z1 /x2 /y2 /arr4_fp /arr12_x /arr12_y /arr12_z /arr8_x /arr8_y /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp a = X1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp a = t0).
  - by ecall (fp_mul_s_fp_hoare a sx2); skip => &hr [h1 [h2 [h3 [hsx2 [h4 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 hsx2 h4 ha].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp a = Y1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp a = t1).
  - by ecall (fp_mul_s_fp_hoare a sy2); skip => &hr [h1 [h2 [h3 [h4 [hsy2 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 hsy2 h5 ha].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = x2 /\ arr4_fp b = y2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = x2 + y2).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [ha hb]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 ha hb].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = x2 + y2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = x2 + y2 /\ arr4_fp a = X1 /\ arr4_fp b = Y1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = x2 + y2 /\ arr4_fp a = X1 + Y1).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [h8 [ha hb]]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 h8 ha hb].
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = (X1 + Y1) * (x2 + y2)).
  - by ecall (fp_mul_s_fp_hoare a st3); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [hst3 ha]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 hst3 ha].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = (X1 + Y1) * (x2 + y2)).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = (X1 + Y1) * (x2 + y2) /\ arr4_fp a = t0 /\ arr4_fp b = t1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = (X1 + Y1) * (x2 + y2) /\ arr4_fp a = t0 + t1).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [h8 [ha hb]]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 h8 ha hb].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp sy2 = y2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp a = (X1 + Y1) * (x2 + y2) /\ arr4_fp b = t0 + t1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp sy2 = y2 /\ arr4_fp a = t3).
  - by ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [h7 [ha hb]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 h7 ha hb].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp sy2 = y2 /\ arr4_fp st3 = t3).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp a = y2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp a = y2 * Z1).
  - by ecall (fp_mul_s_fp_hoare a sz1); skip => &hr [h1 [h2 [hsz1 [h3 [h4 [h5 [h6 ha]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hsz1 h3 h4 h5 h6 ha].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sy1 = Y1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp a = y2 * Z1 /\ arr4_fp b = Y1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp a = t4).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [_ [h2 [h3 [h4 [h5 [h6 [ha hb]]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 ha hb].
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sz1 = Z1 /\ arr4_fp sx2 = x2 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sx1 = X1 /\ arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp a = x2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sx1 = X1 /\ arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp a = x2 * Z1).
  - by ecall (fp_mul_s_fp_hoare a sz1); skip => &hr [h1 [hsz1 [h2 [h3 [h4 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 hsz1 h2 h3 h4 h5 ha].
  seq 2 : (arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp a = x2 * Z1 /\ arr4_fp b = X1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp a = x2 * Z1 + X1).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [ha hb]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha hb].
  seq 1 : (arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp a = y3_t).
  - by ecall (fp_mul_small_lazy_fp_hoare a 21 _); [skip => &hr [h1 [h2 [h3 [h4 [h5 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha] | smt()].
  seq 2 : (arr4_fp sz1 = Z1 /\ arr4_fp st0 = t0 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp sz1 = Z1 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp a = t0).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp sz1 = Z1 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp a = t0p).
  - by ecall (fp_mul_small_lazy_fp_hoare a 3 _); [skip => &hr [h1 [h2 [h3 [h4 [h5 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha] | smt()].
  seq 2 : (arr4_fp sz1 = Z1 /\ arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp a = Z1).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp a = t2).
  - by ecall (fp_mul_small_lazy_fp_hoare a 21 _); [skip => &hr [h1 [h2 [h3 [h4 [h5 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha] | smt()].
  seq 2 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp st2 = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp st2 = t2 /\ arr4_fp a = t1 /\ arr4_fp b = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp st2 = t2 /\ arr4_fp a = z3_t).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [ha hb]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 ha hb].
  seq 2 : (arr4_fp st1 = t1 /\ arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp st2 = t2 /\ arr4_fp sz3 = z3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp a = t1 /\ arr4_fp b = t2).
  - rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
    rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
    rcondf 14; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp a = t1p).
  - by ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [ha hb]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha hb].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp a = t4).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp a = x3_t).
  - by ecall (fp_mul_s_fp_hoare a sy3); skip => &hr [h1 [h2 [hsy3 [h3 [h4 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hsy3 h3 h4 h5 ha].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp sx3 = x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp sx3 = x3_t /\ arr4_fp a = t3).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp sx3 = x3_t /\ arr4_fp a = t3 * t1p).
  - by ecall (fp_mul_s_fp_hoare a st1); skip => &hr [h1 [h2 [h3 [h4 [h5 [hst1 [h6 ha]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 hst1 h6 ha].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp a = t3 * t1p /\ arr4_fp b = x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr4_fp a = t3 * t1p - x3_t).
  - by ecall (fp_sub_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [h6 [ha hb]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 h6 ha hb].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr12_x p = t3 * t1p - x3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr12_x /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp sy3 = y3_t /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp a = y3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp a = y3_t * t0p).
  - by ecall (fp_mul_s_fp_hoare a st0); skip => &hr [h1 [h2 [_ [hst0 [h3 [h4 [h5 ha]]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 hst0 h3 h4 h5 ha].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr4_fp st1 = t1p /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp sy3 = y3_t * t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp sy3 = y3_t * t0p /\ arr4_fp a = t1p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp sy3 = y3_t * t0p /\ arr4_fp a = t1p * z3_t).
  - by ecall (fp_mul_s_fp_hoare a sz3); skip => &hr [h1 [h2 [h3 [hsz3 [h4 [h5 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 hsz3 h4 h5 ha].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp a = t1p * z3_t /\ arr4_fp b = y3_t * t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr4_fp a = t1p * z3_t + y3_t * t0p).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [h3 [h4 [h5 [ha hb]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 h3 h4 h5 ha hb].
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr12_x /arr12_y /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st3 = t3 /\ arr4_fp st4 = t4 /\ arr4_fp st0 = t0p /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp a = t0p).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st4 = t4 /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp a = t0p * t3).
  - by ecall (fp_mul_s_fp_hoare a st3); skip => &hr [hst3 [h1 [_ [h2 [h3 [h4 ha]]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite hst3 h1 h2 h3 h4 ha].
  seq 2 : (arr4_fp st4 = t4 /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp st0 = t0p * t3).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 2 : (arr4_fp st4 = t4 /\ arr4_fp sz3 = z3_t /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp st0 = t0p * t3 /\ arr4_fp a = z3_t).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr4_fp st4 = t4 /\ arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp st0 = t0p * t3 /\ arr4_fp a = z3_t * t4).
  - by ecall (fp_mul_s_fp_hoare a st4); skip => &hr [hst4 [_ [h1 [h2 [h3 ha]]]]]; split; [by rewrite /= | move=> _ r ->; rewrite hst4 h1 h2 h3 ha].
  seq 2 : (arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp a = z3_t * t4 /\ arr4_fp b = t0p * t3).
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite /arr4_fp /val4_arr !get_setE //=.
  seq 1 : (arr12_x p = t3 * t1p - x3_t /\ arr12_y p = t1p * z3_t + y3_t * t0p /\ arr4_fp a = z3_t * t4 + t0p * t3).
  - by ecall (fp_add_lazy_fp_hoare a b); skip => &hr [h1 [h2 [ha hb]]]; split; [by rewrite /= | move=> _ r ->; rewrite h1 h2 ha hb].
  rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
  rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
  rcondf 10; [by wp; skip => /> |].
  wp; skip => /> &hr hx hy ha.
  rewrite /arr12_to_proj /rcb_add_mixed_fp /= -/X1 -/Y1 -/Z1 -/x2 -/y2.
  have -> : arr12_x p{hr}.[8 <- a{hr}.[0]].[9 <- a{hr}.[1]].[10 <- a{hr}.[2]].[11 <- a{hr}.[3]] = arr12_x p{hr}
    by rewrite /arr12_x !get_setE //=.
  have -> : arr12_y p{hr}.[8 <- a{hr}.[0]].[9 <- a{hr}.[1]].[10 <- a{hr}.[2]].[11 <- a{hr}.[3]] = arr12_y p{hr}
    by rewrite /arr12_y !get_setE //=.
  have -> : arr12_z p{hr}.[8 <- a{hr}.[0]].[9 <- a{hr}.[1]].[10 <- a{hr}.[2]].[11 <- a{hr}.[3]] = arr4_fp a{hr}
    by rewrite /arr12_z /arr4_fp /val4_arr !get_setE //=.
  rewrite hx hy ha /x3_t /t1p /z3_t /t2 /t0p /y3_t /t4 /t3 /t1 /t0.
  by split; [ring | split; ring].
qed.

lemma rcb_add_mixed_ll : islossless Secp256k1_point_ct.M.rcb_add_mixed.
proof.
  proc.
  while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sub_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sub_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_small_lazy_ll; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sub_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_add_lazy_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_s_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  by wp; skip => />; smt().
qed.

lemma rcb_add_mixed_spec (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) :
  phoare [ Secp256k1_point_ct.M.rcb_add_mixed :
    p = p0 /\ q = q0 ==>
    arr12_to_proj res = rcb_add_mixed_fp (arr12_to_proj p0) (arr8_to_aff q0).`1 (arr8_to_aff q0).`2
  ] = 1%r.
proof. by conseq rcb_add_mixed_ll (rcb_add_mixed_hoare p0 q0) => //. qed.

lemma rcb_add_mixed_valid_hoare (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) (B : K1.pt) (k1 k2 : int) :
  K1.on_curve B =>
  valid_proj (arr12_to_proj p0) =>
  proj_to_pt (arr12_to_proj p0) = K1.ec_mul k1 B =>
  K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2 = K1.ec_mul k2 B =>
  K1.on_curve (K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2) =>
  hoare [ Secp256k1_point_ct.M.rcb_add_mixed :
    p = p0 /\ q = q0 ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (Int.(+) k1 k2) B
  ].
proof.
  move=> hB hv hpt1 hpt2 hq_on.
  conseq (rcb_add_mixed_hoare p0 q0) => &hr _ r ->.
  have [hv' hpt'] := rcb_add_mixed_fp_spec (arr12_to_proj p0) (arr8_to_aff q0).`1 (arr8_to_aff q0).`2 hv hq_on.
  rewrite hv' /= hpt' hpt1 hpt2.
  by rewrite -K1.ec_mul_add //.
qed.

lemma rcb_add_mixed_valid_spec (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) (B : K1.pt) (k1 k2 : int) :
  K1.on_curve B =>
  valid_proj (arr12_to_proj p0) =>
  proj_to_pt (arr12_to_proj p0) = K1.ec_mul k1 B =>
  K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2 = K1.ec_mul k2 B =>
  K1.on_curve (K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2) =>
  phoare [ Secp256k1_point_ct.M.rcb_add_mixed :
    p = p0 /\ q = q0 ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (Int.(+) k1 k2) B
  ] = 1%r.
proof.
  move=> hB hv hpt1 hpt2 hq_on.
  by conseq rcb_add_mixed_ll (rcb_add_mixed_valid_hoare p0 q0 B k1 k2 hB hv hpt1 hpt2 hq_on) => //.
qed.

end section RCB.

section Comb.

local lemma cmp64_zf (x y : W64.t) : (CMP_64 x y).`5 = (x = y).
proof.
  by rewrite /CMP_64 /W64.ALU.CMP_64 /W64.ALU.rflags_of_aluop /W64.ALU.ZF_of /= W64.WRingA.subr_eq0.
qed.

local lemma trunc8_mask63 (s : int) : 0 <= s < 4 => ((truncateu8 (W64.of_int s)) `&` W8.of_int 63) = W8.of_int s.
proof.
  move=> hs; rewrite /W8u8.truncateu8 W64.to_uintK_small 1:(W64_mod) 1:/W 1:/#.
  apply W8.to_uint_eq.
  have -> : W8.of_int 63 = W8.of_int (2 ^ 6 - 1) by done.
  by rewrite W8.to_uint_and_mod // W8.of_uintK exp2_8 exp2_6 /=; smt().
qed.

local lemma exp2_40 : exp 2 40 = 1099511627776 by rewrite (_ : 40 = 32 + 8) // IntID.exprD_nneg // exp2_32 exp2_8.
local lemma exp2_48 : exp 2 48 = 281474976710656 by rewrite (_ : 48 = 32 + 16) // IntID.exprD_nneg // exp2_32 exp2_16.
local lemma exp2_56 : exp 2 56 = 72057594037927936 by rewrite (_ : 56 = 32 + 24) // IntID.exprD_nneg // exp2_32 exp2_24.
local lemma exp2_63 : exp 2 63 = 9223372036854775808 by rewrite (_ : 63 = 56 + 7) // IntID.exprD_nneg // exp2_56 exp2_7.
local lemma exp2_64 : exp 2 64 = W by rewrite (_ : 64 = 32 + 32) // IntID.exprD_nneg // exp2_32.
local lemma exp2_256 : exp 2 256 = W4 by rewrite (_ : 256 = 64 + 64 + 64 + 64) // !IntID.exprD_nneg // exp2_64 /W4 /W3 /W2; ring.
local lemma exp2_263 : exp 2 263 = 128 * W4 by rewrite (_ : 263 = 256 + 7) // IntID.exprD_nneg // exp2_256 exp2_7; ring.

local lemma w64_bound (x : W64.t) : 0 <= W64.to_uint x < W.
proof.
  by have := W64.to_uint_cmp x; rewrite exp2_64.
qed.

local lemma w64_to_uint_of_int_small (x : int) :
  0 <= x < W => W64.to_uint (W64.of_int x) = x.
proof.
  by move=> hx; rewrite W64.of_uintK exp2_64 modz_small.
qed.

local lemma comb_row_ptr (tbl : W64.t) (blk : int) :
  valid_ptr_comb tbl => 0 <= blk < 11 =>
  (W64.of_int blk `<<` W8.of_int 11) + tbl = W64.of_int (W64.to_uint tbl + 2048 * blk).
proof.
  move=> hptr hblk; rewrite /valid_ptr_comb in hptr.
  have ? := w64_bound tbl.
  have hsh : W64.to_uint (W64.of_int blk `<<` W8.of_int 11) = 2048 * blk.
  - rewrite W64.to_uint_shl // w64_to_uint_of_int_small 1:/# exp2_64 modz_small; smt().
  apply W64.to_uint_eq.
  rewrite W64.to_uintD_small; first by rewrite hsh exp2_64; smt().
  by rewrite hsh w64_to_uint_of_int_small; smt().
qed.

local lemma comb_entry_addr (tbl : W64.t) (blk idx off : int) :
  valid_ptr_comb tbl => 0 <= blk < 11 => 0 <= idx < 32 => 0 <= off < 64 =>
  let row_p = W64.of_int (W64.to_uint tbl + 2048 * blk) in
  let ent_p = W64.of_int (W64.to_uint row_p + 64 * idx) in
  W64.to_uint ((row_p + W64.of_int (64 * idx)) + W64.of_int off) = W64.to_uint ent_p + off /\
  W64.to_uint (W64.of_int (W64.to_uint ent_p + 32)) = W64.to_uint ent_p + 32.
proof.
  move=> hptr hblk hidx hoff /=; rewrite /valid_ptr_comb in hptr.
  have ? := w64_bound tbl.
  have hrow : W64.to_uint (W64.of_int (W64.to_uint tbl + 2048 * blk)) = W64.to_uint tbl + 2048 * blk by rewrite w64_to_uint_of_int_small; smt().
  by rewrite hrow !w64_to_uint_of_int_small; smt().
qed.

local lemma k1_inzmod_sub_p (x y : int) :
  K1.ECAff (K1.Fp.inzmod x) (K1.Fp.inzmod (P_K1_val - y)) =
  K1.ec_neg (K1.ECAff (K1.Fp.inzmod x) (K1.Fp.inzmod y)).
proof.
  by rewrite /= -K1.Fp.inzmodN (k1_inzmod_mod_eq (P_K1_val - y) (-y) _) // modzDl.
qed.

local lemma xor_onew_mask31 (x : int) :
  0 <= x < 32 => ((W64.of_int x `^` W64.onew) `&` W64.of_int 31) = W64.of_int (31 - x).
proof.
  move=> hx.
  have hb5 : forall y i, 0 <= y < 32 => 5 <= i < 64 => (W64.of_int y).[i] = false.
  - move=> y i hy hi; rewrite W64.get_to_uint (_ : 0 <= i < 64) 1:/# /= w64_to_uint_of_int_small 1:/#.
    have hle : 32 <= 2 ^ i by rewrite -exp2_5 StdOrder.IntOrder.ler_weexpn2l //; smt().
    by rewrite divz_small //; smt().
  pose b := W64.of_int x; pose c := (b `^` W64.onew) `&` W64.of_int 31.
  have hdisj : b `&` c = W64.zero.
  - apply W64.wordP => i hi.
    by rewrite W64.andwE W64.zerowE /c W64.andwE W64.xorwE W64.onewE hi /=; case: b.[i].
  have hor : b `|` c = W64.of_int 31.
  - apply W64.wordP => i hi; rewrite W64.orwE /c W64.andwE W64.xorwE W64.onewE hi /= /b.
    case: (i < 5) => [hlt5 | hge5].
    + have h31 : (W64.of_int 31).[i] = true.
      * have : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 \/ i = 4 by smt().
        by case=> [-> | [-> | [-> | [-> | ->]]]]; rewrite W64.get_to_uint /= ?exp2_0 ?exp2_1 ?exp2_2 ?exp2_3 ?exp2_4 /=.
      by rewrite h31; case: ((W64.of_int x).[i]).
    + by rewrite !hb5 //; smt().
  have hsum : W64.to_uint b + W64.to_uint c = 31.
  - have <- := W64.to_uint_orw_disjoint b c hdisj.
    by rewrite hor w64_to_uint_of_int_small; smt().
  have hb_eq : W64.to_uint b = x by rewrite /b w64_to_uint_of_int_small; smt().
  by apply W64.to_uint_eq; rewrite -/c w64_to_uint_of_int_small; smt().
qed.

local lemma w64_bit_eq (w : W64.t) (k : int) :
  0 <= k < 64 => b2i w.[k] = bit_at (W64.to_uint w) k.
proof.
  move=> hk; rewrite W64.get_to_uint hk /= /bit_at.
  have hge0 : 0 <= (W64.to_uint w %/ 2 ^ k) %% 2 < 2 by smt().
  smt().
qed.

local lemma modz_mul_r (x a b : int) :
  0 < a => 0 < b => (x * a) %% (b * a) = (x %% b) * a.
proof.
  move=> ha hb.
  have -> : x * a = (x %/ b) * (b * a) + (x %% b) * a by rewrite {1}(divz_eq x b); ring.
  by rewrite modzMDl modz_small; smt().
qed.

local lemma w64_shift_or_63 (lo hi : W64.t) :
  W64.to_uint ((lo `>>` W8.of_int 1) `|` (hi `<<` W8.of_int 63)) =
  W64.to_uint lo %/ 2 + (W64.to_uint hi %% 2) * 9223372036854775808.
proof.
  have hdisj : (lo `>>` W8.of_int 1) `&` (hi `<<` W8.of_int 63) = W64.zero.
  - apply W64.wordP => i hi0.
    rewrite W64.andwE W64.zerowE W64.shr_shrw 1:/# W64.shl_shlw 1:/# W64.shrwE W64.shlwE hi0 /=.
    by smt(W64.get_out).
  rewrite W64.to_uint_orw_disjoint // W64.shr_div_le // W64.to_uint_shl // exp2_63 exp2_64 exp2_1.
  have -> : W = 2 * 9223372036854775808 by done.
  by rewrite modz_mul_r.
qed.

local lemma mod_mul_split (q r m1 m2 m3 : int) :
  0 < m2 => 0 < m3 => m3 %| m1 => 0 <= q < m2 =>
  (q + (r %% m1) * m2) %% (m3 * m2) = q + (r %% m3) * m2.
proof.
  move=> hm2 hm3 hd hq.
  have -> : r %% m1 = (r %% m1) %/ m3 * m3 + (r %% m1) %% m3 by rewrite -divz_eq.
  rewrite (modz_dvd _ _ _ hd).
  have -> : q + ((r %% m1) %/ m3 * m3 + r %% m3) * m2 = (q + r %% m3 * m2) + (r %% m1) %/ m3 * (m3 * m2) by ring.
  by rewrite modzMDr modz_small; smt().
qed.

local lemma w64_or_48_16 (a b : W64.t) :
  W64.to_uint (((a `>>` W8.of_int 48) `|` (b `<<` W8.of_int 16)) `&` W64.of_int 16777215) =
  W64.to_uint a %/ 281474976710656 + (W64.to_uint b %% 256) * 65536.
proof.
  have hdisj : (a `>>` W8.of_int 48) `&` (b `<<` W8.of_int 16) = W64.zero.
  - apply W64.wordP => i hi; rewrite W64.andwE W64.zerowE W64.shr_shrw 1:/# W64.shl_shlw 1:/# W64.shrwE W64.shlwE hi /=; smt(W64.get_out).
  have -> : W64.of_int 16777215 = W64.of_int (2 ^ 24 - 1) by done.
  rewrite W64.to_uint_and_mod // W64.to_uint_orw_disjoint // W64.shr_div_le // W64.to_uint_shl //.
  rewrite exp2_24 exp2_48 exp2_16 exp2_64.
  have -> : W = 281474976710656 * 65536 by done.
  have hd : 256 %| 281474976710656; first by [].
  have ? := w64_bound a; rewrite modz_mul_r // (_ : 16777216 = 256 * 65536) 1:/# mod_mul_split //; smt().
qed.

local lemma w64_or_56_8 (a b : W64.t) :
  W64.to_uint (((a `>>` W8.of_int 56) `|` (b `<<` W8.of_int 8)) `&` W64.of_int 16777215) =
  W64.to_uint a %/ 72057594037927936 + (W64.to_uint b %% 65536) * 256.
proof.
  have hdisj : (a `>>` W8.of_int 56) `&` (b `<<` W8.of_int 8) = W64.zero.
  - apply W64.wordP => i hi; rewrite W64.andwE W64.zerowE W64.shr_shrw 1:/# W64.shl_shlw 1:/# W64.shrwE W64.shlwE hi /=; smt(W64.get_out).
  have -> : W64.of_int 16777215 = W64.of_int (2 ^ 24 - 1) by done.
  rewrite W64.to_uint_and_mod // W64.to_uint_orw_disjoint // W64.shr_div_le // W64.to_uint_shl //.
  rewrite exp2_24 exp2_56 exp2_8 exp2_64.
  have -> : W = 72057594037927936 * 256 by done.
  have hd : 65536 %| 72057594037927936; first by [].
  have ? := w64_bound a; rewrite modz_mul_r // (_ : 16777216 = 65536 * 256) 1:/# mod_mul_split //; smt().
qed.

local lemma w64_mask24 (a : W64.t) :
  W64.to_uint (a `&` W64.of_int 16777215) = W64.to_uint a %% 16777216.
proof.
  have -> : W64.of_int 16777215 = W64.of_int (2 ^ 24 - 1) by done.
  by rewrite W64.to_uint_and_mod // exp2_24.
qed.

local lemma w64_shr_mask24 (a : W64.t) (sh : int) :
  0 <= sh < 64 =>
  W64.to_uint ((a `>>` W8.of_int sh) `&` W64.of_int 16777215) = (W64.to_uint a %/ exp 2 sh) %% 16777216.
proof.
  move=> hsh; rewrite w64_mask24 W64.shr_div_le //.
qed.

local lemma k1_comb_repack_words (b0 b1 b2 b3 : W64.t) :
  let w0 = b0 `&` W64.of_int 16777215 in
  let w1 = (b0 `>>` W8.of_int 24) `&` W64.of_int 16777215 in
  let w2 = ((b0 `>>` W8.of_int 48) `|` (b1 `<<` W8.of_int 16)) `&` W64.of_int 16777215 in
  let w3 = (b1 `>>` W8.of_int 8) `&` W64.of_int 16777215 in
  let w4 = (b1 `>>` W8.of_int 32) `&` W64.of_int 16777215 in
  let w5 = ((b1 `>>` W8.of_int 56) `|` (b2 `<<` W8.of_int 8)) `&` W64.of_int 16777215 in
  let w6 = (b2 `>>` W8.of_int 16) `&` W64.of_int 16777215 in
  let w7 = (b2 `>>` W8.of_int 40) `&` W64.of_int 16777215 in
  let w8 = b3 `&` W64.of_int 16777215 in
  let w9 = (b3 `>>` W8.of_int 24) `&` W64.of_int 16777215 in
  let w10 = ((b3 `>>` W8.of_int 48) `|` (W64.of_int 128 `<<` W8.of_int 16)) `&` W64.of_int 16777215 in
  (0 <= W64.to_uint w0 < 16777216 /\ 0 <= W64.to_uint w1 < 16777216 /\
   0 <= W64.to_uint w2 < 16777216 /\ 0 <= W64.to_uint w3 < 16777216 /\
   0 <= W64.to_uint w4 < 16777216 /\ 0 <= W64.to_uint w5 < 16777216 /\
   0 <= W64.to_uint w6 < 16777216 /\ 0 <= W64.to_uint w7 < 16777216 /\
   0 <= W64.to_uint w8 < 16777216 /\ 0 <= W64.to_uint w9 < 16777216 /\
   0 <= W64.to_uint w10 < 16777216) /\
  W64.to_uint w0 +
  exp 2 24 * W64.to_uint w1 +
  exp 2 48 * W64.to_uint w2 +
  exp 2 72 * W64.to_uint w3 +
  exp 2 96 * W64.to_uint w4 +
  exp 2 120 * W64.to_uint w5 +
  exp 2 144 * W64.to_uint w6 +
  exp 2 168 * W64.to_uint w7 +
  exp 2 192 * W64.to_uint w8 +
  exp 2 216 * W64.to_uint w9 +
  exp 2 240 * W64.to_uint w10 =
  val4 b0 b1 b2 b3 + exp 2 263.
proof.
  rewrite /= !w64_or_48_16 w64_or_56_8 !w64_shr_mask24 // !w64_mask24.
  have ? := w64_bound b0; have ? := w64_bound b1;
  have ? := w64_bound b2; have ? := w64_bound b3.
  rewrite (w64_to_uint_of_int_small 128) //=.
  split; first by smt().
  have decomp2 : forall (x k : int), 0 < k => x = x %% k + k * (x %/ k) by move=> x k hk; rewrite {1}(divz_eq x k) addzC mulzC.
  have hsplit24_48 : forall x, x = x %% 16777216 + 16777216 * ((x %/ 16777216) %% 16777216) + 281474976710656 * (x %/ 281474976710656).
  - move=> x; rewrite {1}(decomp2 x 16777216 _) 1:/# {1}(decomp2 (x %/ 16777216) 16777216 _) 1:/# -divzMr 1,2:/# (_ : 16777216 * 16777216 = 281474976710656) 1:/#; ring.
  pose x0 := W64.to_uint b0; pose x1 := W64.to_uint b1; pose x2 := W64.to_uint b2; pose x3 := W64.to_uint b3.
  have hb0 := hsplit24_48 x0.
  have hb1 : x1 = x1 %% 256 + 256 * ((x1 %/ 256) %% 16777216) + 4294967296 * ((x1 %/ 4294967296) %% 16777216) + 72057594037927936 * (x1 %/ 72057594037927936).
  - rewrite {1}(decomp2 x1 256 _) 1:/# {1}(decomp2 (x1 %/ 256) 16777216 _) 1:/# -divzMr 1,2:/# (_ : 256 * 16777216 = 4294967296) 1:/# {1}(decomp2 (x1 %/ 4294967296) 16777216 _) 1:/# -divzMr 1,2:/# (_ : 4294967296 * 16777216 = 72057594037927936) 1:/#; ring.
  have hb2 : x2 = x2 %% 65536 + 65536 * ((x2 %/ 65536) %% 16777216) + 1099511627776 * ((x2 %/ 1099511627776) %% 16777216).
  - have -> : (x2 %/ 1099511627776) %% 16777216 = x2 %/ 1099511627776 by rewrite modz_small; smt().
    rewrite {1}(decomp2 x2 65536 _) 1:/# {1}(decomp2 (x2 %/ 65536) 16777216 _) 1:/# -divzMr 1,2:/# (_ : 65536 * 16777216 = 1099511627776) 1:/#; ring.
  have hb3 := hsplit24_48 x3.
  have hval : val4 b0 b1 b2 b3 = x0 + W * x1 + W2 * x2 + W3 * x3 by rewrite /val4.
  have hval' : val4 b0 b1 b2 b3 =
    (x0 %% 16777216 + 16777216 * ((x0 %/ 16777216) %% 16777216) + 281474976710656 * (x0 %/ 281474976710656)) +
    W * (x1 %% 256 + 256 * ((x1 %/ 256) %% 16777216) + 4294967296 * ((x1 %/ 4294967296) %% 16777216) + 72057594037927936 * (x1 %/ 72057594037927936)) +
    W2 * (x2 %% 65536 + 65536 * ((x2 %/ 65536) %% 16777216) + 1099511627776 * ((x2 %/ 1099511627776) %% 16777216)) +
    W3 * (x3 %% 16777216 + 16777216 * ((x3 %/ 16777216) %% 16777216) + 281474976710656 * (x3 %/ 281474976710656)).
  - by rewrite hval -hb0 -hb1 -hb2 -hb3.
  by rewrite hval' /x0 /x1 /x2 /x3 /W3 /W2 /W; ring.
qed.

local lemma w64_pow2_bit (k i : int) :
  0 <= k < 64 => 0 <= i < 64 => (W64.of_int (exp 2 k)).[i] = (i = k).
proof.
  move=> hk hi; rewrite W64.get_to_uint hi /= W64.of_uintK exp2_64.
  have hge : 0 < exp 2 k by apply expr_gt0; smt().
  have hlt : exp 2 k < W.
  - have hle : exp 2 (k + 1) <= exp 2 64 by apply StdOrder.IntOrder.ler_weexpn2l => //; smt().
    by move: hle; rewrite exp2_64 IntID.exprS 1:/#; smt().
  rewrite (modz_small (exp 2 k) W) 1:/#.
  case: (i = k) => [-> | hneq]; first by rewrite divzz (_ : exp 2 k <> 0) 1:/#.
  case: (i < k) => [hlt_ik | hgt_ik].
  - have -> : k = (k - i - 1) + 1 + i by smt().
    have hpi : exp 2 i <> 0 by smt(expr_gt0).
    rewrite IntID.exprD_nneg 1,2:/# mulzK // IntID.exprD_nneg 1,2:/# exp2_1.
    by rewrite mulzC modzMr.
  - have hle : exp 2 (k + 1) <= exp 2 i by apply StdOrder.IntOrder.ler_weexpn2l => //; smt().
    rewrite IntID.exprS 1:/# in hle.
    by rewrite divz_small; smt().
qed.

local lemma w64_and_mask31 (x : int) :
  0 <= x < 32 => (W64.of_int x `&` W64.of_int 31) = W64.of_int x.
proof.
  move=> hx; apply W64.to_uint_eq.
  have -> : W64.of_int 31 = W64.of_int (2 ^ 5 - 1) by done.
  by rewrite W64.to_uint_and_mod // w64_to_uint_of_int_small 1:/# exp2_5 modz_small; smt().
qed.

local lemma p_limbs_val :
  val4 (W64.of_int 18446744069414583343) (W64.of_int 18446744073709551615)
       (W64.of_int 18446744073709551615) (W64.of_int 18446744073709551615) = P_K1_val.
proof.
  by rewrite /val4 !w64_to_uint_of_int_small // /P_K1_val /W4 /W3 /W2 /W.
qed.

local lemma n_limbs_val :
  val4 (W64.of_int 13822214165235122497) (W64.of_int 13451932020343611451)
       (W64.of_int 18446744073709551614) (W64.of_int 18446744073709551615) = N_K1_val.
proof.
  by rewrite /val4 !w64_to_uint_of_int_small // /N_K1_val /W4 /W3 /W2 /W.
qed.

local lemma rcb_dbl_call (p0 : W64.t Array12.t) (B : K1.pt) (k : int) :
  hoare [ Secp256k1_point_ct.M.rcb_dbl :
    p = p0 /\ K1.on_curve B /\
    valid_proj (arr12_to_proj p0) /\ proj_to_pt (arr12_to_proj p0) = K1.ec_mul k B ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (2 * k) B
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hp [hB [hv hpt]]].
  have h1p : Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m :
      valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (2 * k) B] = 1%r
    by byphoare (rcb_dbl_valid_spec p0 B k hB hv hpt).
  have hle : Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m :
      !(valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (2 * k) B)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m :
      !(valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (2 * k) B)] =
    Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.rcb_dbl(p{m}) @ &m :
      valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (2 * k) B] by rewrite Pr[mu_not].
  smt().
qed.

local lemma rcb_add_mixed_call (p0 : W64.t Array12.t) (q0 : W64.t Array8.t) (B : K1.pt) (k1 k2 : int) :
  hoare [ Secp256k1_point_ct.M.rcb_add_mixed :
    p = p0 /\ q = q0 /\ K1.on_curve B /\
    valid_proj (arr12_to_proj p0) /\ proj_to_pt (arr12_to_proj p0) = K1.ec_mul k1 B /\
    K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2 = K1.ec_mul k2 B /\
    K1.on_curve (K1.ECAff (arr8_to_aff q0).`1 (arr8_to_aff q0).`2) ==>
    valid_proj (arr12_to_proj res) /\
    proj_to_pt (arr12_to_proj res) = K1.ec_mul (k1 + k2) B
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hp [hq [hB [hv [h1 [h2 hon]]]]]].
  have h1p : Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m :
      valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (k1 + k2) B] = 1%r
    by byphoare (rcb_add_mixed_valid_spec p0 q0 B k1 k2 hB hv h1 h2 hon).
  have hle : Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m :
      !(valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (k1 + k2) B)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m :
      !(valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (k1 + k2) B)] =
    Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.rcb_add_mixed(p{m}, q{m}) @ &m :
      valid_proj (arr12_to_proj res) /\ proj_to_pt (arr12_to_proj res) = K1.ec_mul (k1 + k2) B] by rewrite Pr[mu_not].
  smt().
qed.

lemma comb_select_row32_hoare (m0 : global_mem_t) (out0 : W64.t Array8.t)
    (tbl : W64.t) (B : K1.pt) (blk idx0 neg0 : int) :
  valid_k1_comb_tbl_for m0 tbl B =>
  0 <= blk < 11 => 0 <= idx0 < 32 => (neg0 = 0 \/ neg0 = 1) =>
  hoare [ Secp256k1_point_ct.M.comb_select_row32 :
    Glob.mem = m0 /\ out_xy = out0 /\
    row_ptr = W64.of_int (W64.to_uint tbl + 2048 * blk) /\
    idx = W64.of_int idx0 /\ neg_flag = W64.of_int neg0 ==>
    Glob.mem = m0 /\
    let sgn = if neg0 = 0 then 1 else -1 in
    K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
    K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
    K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2)
  ].
proof.
  move=> htbl hblk hidx0 hneg.
  have [hptr [hB hent]] := htbl.
  proc.
  seq 11 :
    (let row_p = W64.of_int (W64.to_uint tbl + 2048 * blk) in
     let ent_p = W64.of_int (W64.to_uint row_p + 64 * idx0) in
     Glob.mem = m0 /\ out_xy = out0 /\ row_ptr = row_p /\
     idx = W64.of_int idx0 /\ s_neg = W64.of_int neg0 /\
     x0 = loadW64 m0 (W64.to_uint ent_p) /\
     x1 = loadW64 m0 (W64.to_uint ent_p + 8) /\
     x2 = loadW64 m0 (W64.to_uint ent_p + 16) /\
     x3 = loadW64 m0 (W64.to_uint ent_p + 24) /\
     y0 = loadW64 m0 (W64.to_uint ent_p + 32) /\
     y1 = loadW64 m0 (W64.to_uint ent_p + 40) /\
     y2 = loadW64 m0 (W64.to_uint ent_p + 48) /\
     y3 = loadW64 m0 (W64.to_uint ent_p + 56)).
  - while
      (let row_p = W64.of_int (W64.to_uint tbl + 2048 * blk) in
       let ent_p = W64.of_int (W64.to_uint row_p + 64 * idx0) in
       0 <= i <= 32 /\ Glob.mem = m0 /\ out_xy = out0 /\ row_ptr = row_p /\
       idx = W64.of_int idx0 /\ s_neg = W64.of_int neg0 /\
       (idx0 < i =>
         x0 = loadW64 m0 (W64.to_uint ent_p) /\
         x1 = loadW64 m0 (W64.to_uint ent_p + 8) /\
         x2 = loadW64 m0 (W64.to_uint ent_p + 16) /\
         x3 = loadW64 m0 (W64.to_uint ent_p + 24) /\
         y0 = loadW64 m0 (W64.to_uint ent_p + 32) /\
         y1 = loadW64 m0 (W64.to_uint ent_p + 40) /\
         y2 = loadW64 m0 (W64.to_uint ent_p + 48) /\
         y3 = loadW64 m0 (W64.to_uint ent_p + 56))).
    + wp; skip => &hr /=.
      pose row_p := W64.of_int (W64.to_uint tbl + 2048 * blk).
      pose ent_p := W64.of_int (W64.to_uint row_p + 64 * idx0).
      move=> [[hi [hm [hout [hrow [hidx [hsneg hdone]]]]]] hlt].
      have hcmp : (CMP_64 (W64.of_int idx0) (W64.of_int i{hr})).`5 = (idx0 = i{hr}).
      * by rewrite cmp64_zf W64.to_uint_eq !w64_to_uint_of_int_small; smt().
      rewrite hidx hrow hcmp.
      split; first by smt().
      split; first by done.
      split; first by done.
      split; first by done.
      split; first by done.
      split; first by done.
      case: (i{hr} = idx0) => [heq | hneq].
      * move=> _; have -> : (idx0 = i{hr}) = true by smt().
        rewrite heq /=.
        have ha0 : W64.to_uint (row_p + W64.of_int (64 * idx0)) = W64.to_uint ent_p.
        - have [h1 _] := comb_entry_addr tbl blk idx0 0 hptr hblk hidx0 _; first by trivial.
          by rewrite -(W64.addr0_s (row_p + W64.of_int (64 * idx0))) h1; smt().
        have ha : forall off, 0 <= off < 64 =>
          W64.to_uint (row_p + W64.of_int (64 * idx0 + off)) = W64.to_uint ent_p + off.
        - move=> off hoff; have [h1 _] := comb_entry_addr tbl blk idx0 off hptr hblk hidx0 hoff.
          by rewrite -h1 W64.addA_ofint.
        by rewrite hm ha0 (ha 8) 1:// (ha 16) 1:// (ha 24) 1:// (ha 32) 1:// (ha 40) 1:// (ha 48) 1:// (ha 56) 1://.
      * have -> : (idx0 = i{hr}) = false by smt().
        by rewrite /= => hlt'; apply hdone; smt().
    + by wp; skip => /> /#.
  - wp; skip => &hr /=.
    pose row_p := W64.of_int (W64.to_uint tbl + 2048 * blk).
    pose ent_p := W64.of_int (W64.to_uint row_p + 64 * idx0).
    move=> [hm [_ [_ [_ [hsneg [hx0 [hx1 [hx2 [hx3 [hy0 [hy1 [hy2 hy3]]]]]]]]]]]].
    rewrite hm hsneg /=.
    have [hx_b [hy_b hpt_b]] := hent blk idx0 hblk hidx0.
    move: hx_b hy_b hpt_b; rewrite /= -/row_p -/ent_p => hx_b hy_b hpt_b.
    have [_ hent32] := comb_entry_addr tbl blk idx0 0 hptr hblk hidx0 _; first by trivial.
    move: hent32; rewrite /= -/row_p -/ent_p => hent32.
    have hy_pos := valid_k1_comb_tbl_y_pos m0 tbl B blk idx0 htbl hblk hidx0.
    move: hy_pos; rewrite /= -/row_p -/ent_p => hy_pos.
    have hvx : val4 x0{hr} x1{hr} x2{hr} x3{hr} = load4_val m0 ent_p.
    + by rewrite /load4_val /load4 /= hx0 hx1 hx2 hx3.
    have hvy : val4 y0{hr} y1{hr} y2{hr} y3{hr} = load4_val m0 (W64.of_int (W64.to_uint ent_p + 32)).
    + by rewrite /load4_val /load4 /= hent32 hy0 hy1 hy2 hy3.
    have hsub := sub4_chain (W64.of_int 18446744069414583343) (W64.of_int 18446744073709551615)
                            (W64.of_int 18446744073709551615) (W64.of_int 18446744073709551615)
                            y0{hr} y1{hr} y2{hr} y3{hr} false.
    move: hsub; rewrite p_limbs_val /=.
    case: (sbb_64 (W64.of_int 18446744069414583343) y0{hr} false) => cf1 p0 /=.
    case: (sbb_64 (W64.of_int 18446744073709551615) y1{hr} cf1) => cf2 p1 /=.
    case: (sbb_64 (W64.of_int 18446744073709551615) y2{hr} cf2) => cf3 p2 /=.
    case: (sbb_64 (W64.of_int 18446744073709551615) y3{hr} cf3) => cf4 p3 /= hsub_eq.
    have hp_val : val4 p0 p1 p2 p3 = P_K1_val - load4_val m0 (W64.of_int (W64.to_uint ent_p + 32)).
    + rewrite hvy in hsub_eq; have ? := val4_bounds p0 p1 p2 p3.
      have ? : P_K1_val < W4 by rewrite /P_K1_val /W4 /W3 /W2 /W.
      smt().
    rewrite test_self_zf /arr8_to_aff /arr8_x /arr8_y /= ?get_setE //= hvx.
    case: hneg => -> /=.
    + by rewrite hvy; split; [exact/eq_sym/hpt_b | have := K1.ec_mul_on_curve (k1_comb_coeff blk idx0) B hB; rewrite hpt_b /=].
    + have hnz : (W64.of_int 1 = W64.zero) = false by rewrite W64.to_uint_eq w64_to_uint_of_int_small 1:/# W64.to_uint0.
      have hy_neg : K1.Fp.inzmod (P_K1_val - load4_val m0 (W64.of_int (W64.to_uint ent_p + 32))) =
                    K1.Fp.inzmod (- load4_val m0 (W64.of_int (W64.to_uint ent_p + 32)))
        by apply k1_inzmod_mod_eq; rewrite modzDl.
      rewrite hnz /= hp_val hy_neg K1.Fp.inzmodN (_ : (-1) * k1_comb_coeff blk idx0 = -(k1_comb_coeff blk idx0)) 1:/# K1.ec_mul_neg hpt_b /=.
      by have := K1.ec_mul_on_curve (-(k1_comb_coeff blk idx0)) B hB; rewrite K1.ec_mul_neg hpt_b /=.
qed.

lemma comb_select_row32_ll : islossless Secp256k1_point_ct.M.comb_select_row32.
proof.
  proc; wp; while true (32 - i); first by move=> z; wp; skip => />; smt().
  by wp; skip => />; smt().
qed.

lemma comb_select_row32_spec (m0 : global_mem_t) (out0 : W64.t Array8.t)
    (tbl : W64.t) (B : K1.pt) (blk idx0 neg0 : int) :
  valid_k1_comb_tbl_for m0 tbl B =>
  0 <= blk < 11 => 0 <= idx0 < 32 => (neg0 = 0 \/ neg0 = 1) =>
  phoare [ Secp256k1_point_ct.M.comb_select_row32 :
    Glob.mem = m0 /\ out_xy = out0 /\
    row_ptr = W64.of_int (W64.to_uint tbl + 2048 * blk) /\
    idx = W64.of_int idx0 /\ neg_flag = W64.of_int neg0 ==>
    Glob.mem = m0 /\
    let sgn = if neg0 = 0 then 1 else -1 in
    K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
    K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
    K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2)
  ] = 1%r.
proof. by move=> htbl hblk hidx0 hneg; conseq comb_select_row32_ll (comb_select_row32_hoare m0 out0 tbl B blk idx0 neg0 htbl hblk hidx0 hneg) => //. qed.

local lemma comb_select_row32_call (m0 : global_mem_t) (out0 : W64.t Array8.t)
    (tbl : W64.t) (B : K1.pt) (blk idx0 neg0 : int) :
  hoare [ Secp256k1_point_ct.M.comb_select_row32 :
    Glob.mem = m0 /\ out_xy = out0 /\
    row_ptr = W64.of_int (W64.to_uint tbl + 2048 * blk) /\
    idx = W64.of_int idx0 /\ neg_flag = W64.of_int neg0 /\
    valid_k1_comb_tbl_for m0 tbl B /\
    0 <= blk < 11 /\ 0 <= idx0 < 32 /\ (neg0 = 0 \/ neg0 = 1) ==>
    Glob.mem = m0 /\
    let sgn = if neg0 = 0 then 1 else -1 in
    K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
    K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
    K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2)
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hm [hout [hrow [hidx [hnegf [htbl [hblk [hidx0 hneg]]]]]]]].
  have h1p : Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m :
      Glob.mem = m0 /\
      let sgn = if neg0 = 0 then 1 else -1 in
      K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
      K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
      K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2)] = 1%r
    by byphoare (comb_select_row32_spec m0 out0 tbl B blk idx0 neg0 htbl hblk hidx0 hneg).
  have hle : Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m :
      !(Glob.mem = m0 /\
        let sgn = if neg0 = 0 then 1 else -1 in
        K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
        K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
        K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m :
      !(Glob.mem = m0 /\
        let sgn = if neg0 = 0 then 1 else -1 in
        K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
        K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
        K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2))] =
    Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.comb_select_row32(out_xy{m}, row_ptr{m}, idx{m}, neg_flag{m}) @ &m :
      Glob.mem = m0 /\
      let sgn = if neg0 = 0 then 1 else -1 in
      K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2 =
      K1.ec_mul (sgn * k1_comb_coeff blk idx0) B /\
      K1.on_curve (K1.ECAff (arr8_to_aff res).`1 (arr8_to_aff res).`2)] by rewrite Pr[mu_not].
  smt().
qed.

local lemma w64_shr_bit (w : W64.t) (sh i : int) :
  0 <= sh < 64 => 0 <= i < 64 => (w `>>` W8.of_int sh).[i] = w.[i + sh].
proof. by move=> hsh hi; rewrite W64.shr_shrw 1:hsh W64.shrwE hi. qed.

lemma ct_extract_digit_shifted_hoare (v0 : W64.t) :
  hoare [ Secp256k1_point_ct.M.ct_extract_digit_shifted :
    v = v0 ==>
    res.`1 = W64.of_int (k1_digit_idx (W64.to_uint v0)) /\
    res.`2 = W64.of_int (k1_digit_neg (W64.to_uint v0))
  ].
proof.
  proc; wp; skip => />.
  pose vv := W64.to_uint v0.
  pose b5w := (((((v0 `&` W64.of_int 1) `|` ((v0 `>>` W8.of_int 3) `&` W64.of_int 2)) `|`
                 ((v0 `>>` W8.of_int 6) `&` W64.of_int 4)) `|`
                ((v0 `>>` W8.of_int 9) `&` W64.of_int 8)) `|`
               ((v0 `>>` W8.of_int 12) `&` W64.of_int 16)).
  pose c5w := (v0 `>>` W8.of_int 20) `&` W64.of_int 1.
  have hb5 : b5w = W64.of_int (k1_digit_b5 vv).
  - apply W64.wordP => i hi.
    rewrite /b5w !W64.orwE !W64.andwE !w64_shr_bit //=.
    rewrite (w64_pow2_bit 0 i) //= (w64_pow2_bit 1 i) //= (w64_pow2_bit 2 i) //= (w64_pow2_bit 3 i) //= (w64_pow2_bit 4 i) //=.
    have hbit0 : b2i v0.[0] = bit_at vv 0 by apply w64_bit_eq.
    have hb0 := bit_at_bits vv 0.
    have hbit4 : b2i v0.[4] = bit_at vv 4 by apply w64_bit_eq.
    have hb4 := bit_at_bits vv 4.
    have hbit8 : b2i v0.[8] = bit_at vv 8 by apply w64_bit_eq.
    have hb8 := bit_at_bits vv 8.
    have hbit12 : b2i v0.[12] = bit_at vv 12 by apply w64_bit_eq.
    have hb12 := bit_at_bits vv 12.
    have hbit16 : b2i v0.[16] = bit_at vv 16 by apply w64_bit_eq.
    have hb16 := bit_at_bits vv 16.
    have hbnd := k1_digit_b5_bounds vv.
    rewrite (W64.get_to_uint (W64.of_int (k1_digit_b5 vv)) i) hi /= w64_to_uint_of_int_small 1:/# /k1_digit_b5 -/vv.
    case: (i < 5) => [hlt5 | hge5].
    + have : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 \/ i = 4 by smt().
      by case=> [-> | [-> | [-> | [-> | ->]]]]; rewrite ?exp2_0 ?exp2_1 ?exp2_2 ?exp2_3 ?exp2_4 /=; smt().
    + have hle : 32 <= 2 ^ i by rewrite -exp2_5 StdOrder.IntOrder.ler_weexpn2l //; smt().
      by rewrite divz_small 1:/# /=; smt().
  have hc5 : c5w = W64.of_int (k1_digit_c5 vv).
  - apply W64.wordP => i hi.
    rewrite /c5w W64.andwE w64_shr_bit //= (w64_pow2_bit 0 i) //=.
    have hbit20 : b2i v0.[20] = bit_at vv 20 by apply w64_bit_eq.
    have hc := bit_at_bits vv 20.
    have hcb : 0 <= bit_at vv 20 < W by rewrite /W; smt().
    rewrite (W64.get_to_uint (W64.of_int (k1_digit_c5 vv)) i) hi /= /k1_digit_c5 -/vv (w64_to_uint_of_int_small _ hcb).
    case: (i = 0) => [-> /= | hneq]; first by smt().
    have hle : 2 <= 2 ^ i by rewrite -exp2_1 StdOrder.IntOrder.ler_weexpn2l //; smt().
    by rewrite divz_small 1:/# /=; smt().
  rewrite -/b5w -/c5w hb5 hc5 /k1_digit_idx /k1_digit_neg -/vv.
  have hbnd := k1_digit_b5_bounds vv.
  case: (bit_at_bits vv 20) => hc /=.
  - rewrite /k1_digit_c5 -/vv hc /= ?W64.WRingA.subr0.
    have -> : -(W64.of_int 1) = W64.onew by exact W64.minus_one.
    by rewrite xor_onew_mask31 1:hbnd.
  - have hopp0 : -(W64.of_int 0) = W64.zero by exact W64.WRingA.oppr0.
    by rewrite /k1_digit_c5 -/vv hc /= ?W64.WRingA.subrr ?W64.WRingA.oppr0 ?hopp0 ?W64.xorw0 w64_and_mask31 1:hbnd.
qed.

lemma ct_extract_digit_shifted_ll : islossless Secp256k1_point_ct.M.ct_extract_digit_shifted.
proof. by proc; islossless. qed.

lemma ct_extract_digit_shifted_spec (v0 : W64.t) :
  phoare [ Secp256k1_point_ct.M.ct_extract_digit_shifted :
    v = v0 ==>
    res.`1 = W64.of_int (k1_digit_idx (W64.to_uint v0)) /\
    res.`2 = W64.of_int (k1_digit_neg (W64.to_uint v0))
  ] = 1%r.
proof. by conseq ct_extract_digit_shifted_ll (ct_extract_digit_shifted_hoare v0) => //. qed.

lemma ct_comb_phase_fn_hoare (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (wp0 : W64.t Array11.t) (tbl : W64.t) (B : K1.pt)
    (k_init sh0 sb0 : int) (msf0 : W64.t) :
  valid_k1_comb_tbl_for m0 tbl B =>
  valid_proj (arr12_to_proj acc0) =>
  proj_to_pt (arr12_to_proj acc0) = K1.ec_mul k_init B =>
  0 <= sh0 < 4 => 0 <= sb0 < 11 =>
  hoare [ Secp256k1_point_ct.M.ct_comb_phase_fn :
    Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ comb_tbl = tbl /\
    sh = W64.of_int sh0 /\ start_blk = W64.of_int sb0 /\ msf = msf0 ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    proj_to_pt (arr12_to_proj res.`1) =
    K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B
  ].
proof.
  move=> htbl hv0 hpt0 hsh hsb.
  have [hptr [hB _]] := htbl.
  proc.
  seq 13 :
    (Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ s_tbl = tbl /\
     s_sh = W64.of_int sh0 /\ s_blk = W64.of_int sb0 /\ blk = W64.of_int sb0 /\
     v = (wp0.[sb0] `>>` W8.of_int sh0) /\ pq = q_buf).
  - wp; skip => />.
    by rewrite !protect_64E w64_to_uint_of_int_small 1:/# trunc8_mask63 //.
  seq 1 :
    (Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ s_tbl = tbl /\
     s_sh = W64.of_int sh0 /\ s_blk = W64.of_int sb0 /\ blk = W64.of_int sb0 /\
     pq = q_buf /\
     idx = W64.of_int (k1_digit_idx (W64.to_uint wp0.[sb0] %/ exp 2 sh0)) /\
     neg_flag = W64.of_int (k1_digit_neg (W64.to_uint wp0.[sb0] %/ exp 2 sh0))).
  - ecall (ct_extract_digit_shifted_hoare v); skip => &hr [hm [hacc [hwp [htbl' [hsh' [hsb' [hblk [hv hpq]]]]]]]].
    rewrite hv; split; [by done | move=> _ r [hr1 hr2]].
    by rewrite hr1 hr2 hm hacc hwp htbl' hsh' hsb' hblk hpq W64.shr_div_le 1:/#.
  seq 5 :
    (Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ s_tbl = tbl /\
     s_sh = W64.of_int sh0 /\ s_blk = W64.of_int sb0 /\
     row_ptr = W64.of_int (W64.to_uint tbl + 2048 * sb0) /\
     idx = W64.of_int (k1_digit_idx (W64.to_uint wp0.[sb0] %/ exp 2 sh0)) /\
     neg_flag = W64.of_int (k1_digit_neg (W64.to_uint wp0.[sb0] %/ exp 2 sh0))).
  - wp; skip => &hr [hm [hacc [hwp [htbl' [hsh' [hsb' [hblk [hpq [hidx hneg]]]]]]]]].
    by rewrite hm hacc hwp htbl' hsh' hsb' hblk hidx hneg protect_64E comb_row_ptr //.
  seq 1 :
    (Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ s_tbl = tbl /\
     s_sh = W64.of_int sh0 /\ s_blk = W64.of_int sb0 /\
     K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2 =
       K1.ec_mul (k1_blk_term sb0 (W64.to_uint wp0.[sb0]) sh0) B /\
     K1.on_curve (K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2)).
  - ecall (comb_select_row32_call Glob.mem pq tbl B sb0
            (k1_digit_idx (W64.to_uint wp0.[sb0] %/ exp 2 sh0))
            (k1_digit_neg (W64.to_uint wp0.[sb0] %/ exp 2 sh0))).
    skip => &hr [hm [hacc [hwp [htbl' [hsh' [hsb' [hrow [hidx hneg]]]]]]]].
    have hneg_b : k1_digit_neg (W64.to_uint wp0.[sb0] %/ exp 2 sh0) = 0 \/
                  k1_digit_neg (W64.to_uint wp0.[sb0] %/ exp 2 sh0) = 1
      by have := bit_at_bits (W64.to_uint wp0.[sb0] %/ exp 2 sh0) 20; rewrite /k1_digit_neg /k1_digit_c5; smt().
    rewrite hm hrow hidx hneg htbl hsb (k1_digit_idx_bounds _) hneg_b.
    split; [by done | move=> _ r [hmr [heq_r hon_r]]].
    by rewrite hmr hacc hwp htbl' hsh' hsb' hon_r /= -heq_r.
  seq 1 :
    (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\ s_blk = W64.of_int sb0 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
     K1.ec_mul (k_init + k1_blk_term sb0 (W64.to_uint wp0.[sb0]) sh0) B).
  - ecall (rcb_add_mixed_call acc pq B k_init
            (k1_blk_term sb0 (W64.to_uint wp0.[sb0]) sh0)).
    skip => &hr [hm [hacc [hwp [htbl' [hsh' [hsb' [hpq hq_on]]]]]]].
    by rewrite hacc hv0 hpt0 hq_on hpq hB; split; [done | move=> _ r [-> ->]; rewrite hm hwp htbl' hsh' hsb'].
  seq 6 :
    (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
     sb0 + 1 <= W64.to_uint s_blk <= 11 /\
     cont = (W64.to_uint s_blk < 11) /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
     K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
  - wp; skip => &hr [hm [hwp [htbl' [hsh' [hsb' [hv' hpt']]]]]].
    rewrite !protect_64E hsb'.
    have hsum : W64.of_int sb0 + W64.of_int 1 = W64.of_int (sb0 + 1).
    + rewrite W64.to_uint_eq W64.to_uintD_small; [rewrite !w64_to_uint_of_int_small 1,2:/# exp2_64; smt() | by rewrite !w64_to_uint_of_int_small; smt()].
    rewrite hsum /= W64.ultE !w64_to_uint_of_int_small 1,2:/#.
    by rewrite hm hwp htbl' hsh' hv' hpt' BIA.big_ltn 1:/# BIA.big_geq 1:/# /=; smt().
  wp; while
    (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
     sb0 + 1 <= W64.to_uint s_blk <= 11 /\
     cont = (W64.to_uint s_blk < 11) /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
     K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
  - seq 8 :
      (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
       sb0 + 1 <= W64.to_uint s_blk < 11 /\ blk = s_blk /\
       v = (wp0.[W64.to_uint s_blk] `>>` W8.of_int sh0) /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
    + wp; skip => &hr [[hm [hwp [htbl' [hsh' [hrg [hcont [hv' hpt']]]]]]] hc].
      rewrite /= hm hwp htbl' hsh' hv' hpt' !protect_64E trunc8_mask63 //.
      smt().
    seq 1 :
      (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
       sb0 + 1 <= W64.to_uint s_blk < 11 /\ blk = s_blk /\
       idx = W64.of_int (k1_digit_idx (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0)) /\
       neg_flag = W64.of_int (k1_digit_neg (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0)) /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
    + ecall (ct_extract_digit_shifted_hoare v); skip => &hr [hm [hwp [htbl' [hsh' [hrg [hblk [hv [hv' hpt']]]]]]]].
      by rewrite hv; split; [done | move=> _ r [-> ->]; rewrite hm hwp htbl' hsh' hrg hblk hv' hpt' W64.shr_div_le 1:/#].
    seq 5 :
      (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
       sb0 + 1 <= W64.to_uint s_blk < 11 /\
       row_ptr = W64.of_int (W64.to_uint tbl + 2048 * W64.to_uint s_blk) /\
       idx = W64.of_int (k1_digit_idx (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0)) /\
       neg_flag = W64.of_int (k1_digit_neg (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0)) /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
    + wp; skip => &hr [hm [hwp [htbl' [hsh' [hrg [hblk [hidx [hneg [hv' hpt']]]]]]]]].
      have hptr_blk : (s_blk{hr} `<<` W8.of_int 11) + tbl = W64.of_int (W64.to_uint tbl + 2048 * W64.to_uint s_blk{hr})
        by rewrite -{1}(W64.to_uintK' s_blk{hr}) comb_row_ptr //; smt().
      by rewrite /= hm hwp htbl' hsh' hrg hblk hidx hneg hv' hpt' protect_64E hptr_blk.
    seq 1 :
      (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
       sb0 + 1 <= W64.to_uint s_blk < 11 /\
       K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2 =
         K1.ec_mul (k1_blk_term (W64.to_uint s_blk) (W64.to_uint wp0.[W64.to_uint s_blk]) sh0) B /\
       K1.on_curve (K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2) /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk)) B).
    + ecall (comb_select_row32_call Glob.mem pq tbl B (W64.to_uint s_blk)
              (k1_digit_idx (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0))
              (k1_digit_neg (W64.to_uint wp0.[W64.to_uint s_blk] %/ exp 2 sh0))).
      skip => &hr [hm [hwp [htbl' [hsh' [hrg [hrow [hidx [hneg [hv' hpt']]]]]]]]].
      have hneg_b : k1_digit_neg (W64.to_uint wp0.[W64.to_uint s_blk{hr}] %/ exp 2 sh0) = 0 \/
                    k1_digit_neg (W64.to_uint wp0.[W64.to_uint s_blk{hr}] %/ exp 2 sh0) = 1
        by have := bit_at_bits (W64.to_uint wp0.[W64.to_uint s_blk{hr}] %/ exp 2 sh0) 20; rewrite /k1_digit_neg /k1_digit_c5; smt().
      rewrite hm hrow hidx hneg htbl hneg_b (k1_digit_idx_bounds _).
      split; [smt() | move=> _ r [hmr [heq_r hon_r]]].
      by rewrite hmr hwp htbl' hsh' hrg hon_r hv' hpt' /= -heq_r.
    seq 1 :
      (Glob.mem = m0 /\ w_p = wp0 /\ s_tbl = tbl /\ s_sh = W64.of_int sh0 /\
       sb0 + 1 <= W64.to_uint s_blk < 11 /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk + 1)) B).
    + ecall (rcb_add_mixed_call acc pq B
              (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 (W64.to_uint s_blk))
              (k1_blk_term (W64.to_uint s_blk) (W64.to_uint wp0.[W64.to_uint s_blk]) sh0)).
      skip => &hr [hm [hwp [htbl' [hsh' [hrg [hpq [hq_on [hv' hpt']]]]]]]].
      rewrite hv' hpt' hq_on hpq hB; split; [by done |].
      move=> _ r [hv'' hpt''].
      rewrite hm hwp htbl' hsh' hrg hv'' hpt'' /=.
      by rewrite BIA.big_int_recr 1:/# /=; congr; ring.
    + wp; skip => &hr [hm [hwp [htbl' [hsh' [hrg [hv' hpt']]]]]].
      rewrite /= !protect_64E.
      have hsucc : W64.to_uint (s_blk{hr} + W64.one) = W64.to_uint s_blk{hr} + 1.
      * rewrite W64.to_uintD_small; [rewrite W64.to_uint1 exp2_64; smt() | by rewrite W64.to_uint1].
      by rewrite W64.ultE hsucc (w64_to_uint_of_int_small 11) 1:/# hv' hpt' hm hwp htbl' hsh' /=; smt().
  - skip => />; smt().
qed.

lemma ct_comb_phase_fn_ll : islossless Secp256k1_point_ct.M.ct_comb_phase_fn.
proof.
  proc; wp.
  while (cont => W64.to_uint s_blk < 11) (if cont then 11 - W64.to_uint s_blk else 0).
  - move=> z; wp; call rcb_add_mixed_ll; wp; call comb_select_row32_ll; wp; call ct_extract_digit_shifted_ll; wp; skip => /> &hr h1 hc.
    rewrite /= !protect_64E W64.ultE (w64_to_uint_of_int_small 11) 1:/#.
    by rewrite W64.to_uintD_small; [rewrite W64.to_uint1 exp2_64; have ? := w64_bound s_blk{hr}; smt() | rewrite W64.to_uint1; smt()].
  - wp; call rcb_add_mixed_ll; wp; call comb_select_row32_ll; wp; call ct_extract_digit_shifted_ll; wp; skip => /> &hr.
    by rewrite /= !protect_64E W64.ultE (w64_to_uint_of_int_small 11) 1:/#; smt(W64.to_uint_cmp).
qed.

lemma ct_comb_phase_fn_spec (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (wp0 : W64.t Array11.t) (tbl : W64.t) (B : K1.pt)
    (k_init sh0 sb0 : int) (msf0 : W64.t) :
  valid_k1_comb_tbl_for m0 tbl B =>
  valid_proj (arr12_to_proj acc0) =>
  proj_to_pt (arr12_to_proj acc0) = K1.ec_mul k_init B =>
  0 <= sh0 < 4 => 0 <= sb0 < 11 =>
  phoare [ Secp256k1_point_ct.M.ct_comb_phase_fn :
    Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ comb_tbl = tbl /\
    sh = W64.of_int sh0 /\ start_blk = W64.of_int sb0 /\ msf = msf0 ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    proj_to_pt (arr12_to_proj res.`1) =
    K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B
  ] = 1%r.
proof.
  move=> htbl hv0 hpt0 hsh hsb.
  by conseq ct_comb_phase_fn_ll (ct_comb_phase_fn_hoare m0 acc0 wp0 tbl B k_init sh0 sb0 msf0 htbl hv0 hpt0 hsh hsb) => //.
qed.

local lemma ct_comb_phase_fn_call (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (wp0 : W64.t Array11.t) (tbl : W64.t) (B : K1.pt)
    (k_init sh0 sb0 : int) (msf0 : W64.t) :
  hoare [ Secp256k1_point_ct.M.ct_comb_phase_fn :
    Glob.mem = m0 /\ acc = acc0 /\ w_p = wp0 /\ comb_tbl = tbl /\
    sh = W64.of_int sh0 /\ start_blk = W64.of_int sb0 /\ msf = msf0 /\
    valid_k1_comb_tbl_for m0 tbl B /\
    valid_proj (arr12_to_proj acc0) /\
    proj_to_pt (arr12_to_proj acc0) = K1.ec_mul k_init B /\
    0 <= sh0 < 4 /\ 0 <= sb0 < 11 ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    proj_to_pt (arr12_to_proj res.`1) =
    K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hm [hacc [hwp [htbl' [hsh' [hsb' [hmsf [htbl [hv0 [hpt0 [hsh hsb]]]]]]]]]]].
  have h1p : Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      valid_proj (arr12_to_proj res.`1) /\
      proj_to_pt (arr12_to_proj res.`1) =
      K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B] = 1%r
    by byphoare (ct_comb_phase_fn_spec m0 acc0 wp0 tbl B k_init sh0 sb0 msf0 htbl hv0 hpt0 hsh hsb).
  have hle : Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        valid_proj (arr12_to_proj res.`1) /\
        proj_to_pt (arr12_to_proj res.`1) =
        K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        valid_proj (arr12_to_proj res.`1) /\
        proj_to_pt (arr12_to_proj res.`1) =
        K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B)] =
    Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.ct_comb_phase_fn(acc{m}, w_p{m}, comb_tbl{m}, sh{m}, start_blk{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      valid_proj (arr12_to_proj res.`1) /\
      proj_to_pt (arr12_to_proj res.`1) =
      K1.ec_mul (k_init + BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint wp0.[i]) sh0) sb0 11) B] by rewrite Pr[mu_not].
  smt().
qed.

local op k1_odd_scalar (kc : W64.t Array4.t) : int =
  val4_arr kc + (if val4_arr kc %% 2 = 0 then N_K1_val else 0).

lemma ct_comb_mul_hom_hoare (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (kc0 : W64.t Array4.t) (tbl : W64.t) (B : K1.pt) (msf0 : W64.t) :
  valid_k1_comb_tbl_for m0 tbl B =>
  0 <= val4_arr kc0 < N_K1_val =>
  hoare [ Secp256k1_point_ct.M.ct_comb_mul_hom :
    Glob.mem = m0 /\ acc = acc0 /\ k_canon = kc0 /\ comb_tbl = tbl /\ msf = msf0 ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
    proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B
  ].
proof.
  move=> htbl hkc.
  have [hptr [hB _]] := htbl.
  have [hM_rng [hM_odd _]] :
    1 <= k1_odd_scalar kc0 < 2 * N_K1_val /\
    k1_odd_scalar kc0 %% 2 = 1 /\
    k1_odd_scalar kc0 %% N_K1_val = val4_arr kc0
    by apply (k1_m_odd_bounds (val4_arr kc0) hkc).
  proc.
  seq 99 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263).
  - wp; skip => &hr [hm [_ [hkc_eq [htbl_eq hmsf_eq]]]].
    rewrite /= hm htbl_eq hmsf_eq hkc_eq set0_64E /=.
    have heven_mod : W64.to_uint (kc0.[0] `&` W64.one) = W64.to_uint kc0.[0] %% 2.
    + have -> : W64.one = W64.of_int (2 ^ 1 - 1) by done.
      by rewrite W64.to_uint_and_mod // exp2_1.
    have hval_par : val4_arr kc0 %% 2 = W64.to_uint kc0.[0] %% 2.
    + rewrite /val4_arr /val4 /W3 /W2 (_ : W = 9223372036854775808 * 2) 1:/#.
      by smt().
    pose ev := (kc0.[0] `&` W64.one) - W64.one.
    have hev : ev = (if val4_arr kc0 %% 2 = 0 then W64.onew else W64.zero).
    + rewrite /ev; case: (val4_arr kc0 %% 2 = 0) => [he | ho].
      * have -> : kc0.[0] `&` W64.one = W64.zero by rewrite W64.to_uint_eq heven_mod W64.to_uint0; smt().
        by rewrite W64.WRingA.sub0r W64.minus_one.
      * have -> : kc0.[0] `&` W64.one = W64.one by rewrite W64.to_uint_eq heven_mod W64.to_uint1; smt().
        by rewrite W64.WRingA.subrr.
    rewrite -/ev hev.
    pose nn0 := W64.of_int 13822214165235122497 `&` (if val4_arr kc0 %% 2 = 0 then W64.onew else W64.zero).
    pose nn1 := W64.of_int 13451932020343611451 `&` (if val4_arr kc0 %% 2 = 0 then W64.onew else W64.zero).
    pose nn2 := W64.of_int 18446744073709551614 `&` (if val4_arr kc0 %% 2 = 0 then W64.onew else W64.zero).
    pose nn3 := W64.of_int 18446744073709551615 `&` (if val4_arr kc0 %% 2 = 0 then W64.onew else W64.zero).
    have hnn_val : val4 nn0 nn1 nn2 nn3 = (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0).
    + case: (val4_arr kc0 %% 2 = 0) => hpar; rewrite /nn0 /nn1 /nn2 /nn3 hpar /=.
      * by rewrite n_limbs_val.
      * by rewrite /val4 !W64.to_uint0 /=.
    have hadd := add4_chain kc0.[0] kc0.[1] kc0.[2] kc0.[3] nn0 nn1 nn2 nn3 false.
    move: hadd; rewrite /= -/nn0 -/nn1 -/nn2 -/nn3.
    case: (ADCX_64 kc0.[0] nn0 false) => cf1 mm0 /=.
    case: (ADCX_64 kc0.[1] nn1 cf1) => cf2 mm1 /=.
    case: (ADCX_64 kc0.[2] nn2 cf2) => cf3 mm2 /=.
    case: (ADCX_64 kc0.[3] nn3 cf3) => cf4 mm3 /= hm_eq.
    have hM_sum : val4 mm0 mm1 mm2 mm3 + W4 * b2i cf4 = k1_odd_scalar kc0.
    + by rewrite /k1_odd_scalar -hnn_val /val4_arr hm_eq.
    have hM_mod0 : W64.to_uint mm0 %% 2 = 1.
    + by have := hM_odd; rewrite -hM_sum /val4 /W4 /W3 /W2 (_ : W = 9223372036854775808 * 2) 1:/#; smt().
    have hm4_eq := addc_eq W64.zero W64.zero cf4.
    move: hm4_eq; rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    case: (W64.addc W64.zero W64.zero cf4) => _cf4 mm4 /= hm4_eq.
    have hm4_val : W64.to_uint mm4 = b2i cf4.
    + have hmb := to_uint_bound mm4; rewrite /W in hmb; rewrite /W in hm4_eq; smt().
    pose bb0 := (mm0 `>>` W8.one) `|` (mm1 `<<` W8.of_int 63).
    pose bb1 := (mm1 `>>` W8.one) `|` (mm2 `<<` W8.of_int 63).
    pose bb2 := (mm2 `>>` W8.one) `|` (mm3 `<<` W8.of_int 63).
    pose bb3 := (mm3 `>>` W8.one) `|` (mm4 `<<` W8.of_int 63).
    have hbb_val : val4 bb0 bb1 bb2 bb3 = (k1_odd_scalar kc0 - 1) %/ 2.
    + rewrite /val4 /bb0 /bb1 /bb2 /bb3 (_ : W8.one = W8.of_int 1) 1:// !w64_shift_or_63.
      have d2 : forall z, z = 2 * (z %/ 2) + z %% 2 by move=> z; rewrite {1}(divz_eq z 2); ring.
      have hm_d0 := d2 (W64.to_uint mm0); have hm_d1 := d2 (W64.to_uint mm1);
      have hm_d2 := d2 (W64.to_uint mm2); have hm_d3 := d2 (W64.to_uint mm3).
      have hms : val4 mm0 mm1 mm2 mm3 =
        (2 * (W64.to_uint mm0 %/ 2) + W64.to_uint mm0 %% 2) +
        W * (2 * (W64.to_uint mm1 %/ 2) + W64.to_uint mm1 %% 2) +
        W2 * (2 * (W64.to_uint mm2 %/ 2) + W64.to_uint mm2 %% 2) +
        W3 * (2 * (W64.to_uint mm3 %/ 2) + W64.to_uint mm3 %% 2)
        by rewrite /val4 -hm_d0 -hm_d1 -hm_d2 -hm_d3.
      have hM_2 :
        2 * ((W64.to_uint mm0 %/ 2 + (W64.to_uint mm1 %% 2) * 9223372036854775808) +
             W * (W64.to_uint mm1 %/ 2 + (W64.to_uint mm2 %% 2) * 9223372036854775808) +
             W2 * (W64.to_uint mm2 %/ 2 + (W64.to_uint mm3 %% 2) * 9223372036854775808) +
             W3 * (W64.to_uint mm3 %/ 2 + (W64.to_uint mm4 %% 2) * 9223372036854775808)) = k1_odd_scalar kc0 - 1.
      * rewrite -hM_sum hms hm4_val hM_mod0.
        have -> : b2i cf4 %% 2 = b2i cf4 by case: cf4.
        rewrite /W4 /W3 /W2 /W; ring.
      smt().
    have [hws_bnd hws_sum] := k1_comb_repack_words bb0 bb1 bb2 bb3.
    rewrite /= hbb_val in hws_sum.
    rewrite -/bb0 -/bb1 -/bb2 -/bb3 /=.
    split.
    + move=> blk hblk.
      have : blk = 0 \/ blk = 1 \/ blk = 2 \/ blk = 3 \/ blk = 4 \/
             blk = 5 \/ blk = 6 \/ blk = 7 \/ blk = 8 \/ blk = 9 \/ blk = 10 by smt().
      by case=> [-> | [-> | [-> | [-> | [-> | [-> | [-> | [-> | [-> | [-> | ->]]]]]]]]]] /=; smt().
    + by rewrite bigi_0_11 /=; smt().
  seq 2 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     t = (w.[0] `>>` W8.of_int 3)).
  - by wp; skip => />.
  seq 1 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     idx = W64.of_int (k1_digit_idx (W64.to_uint w.[0] %/ exp 2 3)) /\
     neg_flag = W64.of_int (k1_digit_neg (W64.to_uint w.[0] %/ exp 2 3))).
  - ecall (ct_extract_digit_shifted_hoare t); skip => &hr [hm [htbl' [hmsf [hws [hsum ht]]]]].
    by rewrite ht; split; [done | move=> _ r [-> ->]; rewrite hm htbl' hmsf hsum W64.shr_div_le 1:/#].
  seq 3 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     row_ptr = W64.of_int (W64.to_uint tbl + 2048 * 0) /\
     idx = W64.of_int (k1_digit_idx (W64.to_uint w.[0] %/ exp 2 3)) /\
     neg_flag = W64.of_int (k1_digit_neg (W64.to_uint w.[0] %/ exp 2 3))).
  - by wp; skip => />.
  seq 1 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2 =
       K1.ec_mul (k1_blk_term 0 (W64.to_uint w.[0]) 3) B /\
     K1.on_curve (K1.ECAff (arr8_to_aff pq).`1 (arr8_to_aff pq).`2)).
  - ecall (comb_select_row32_call Glob.mem pq tbl B 0
            (k1_digit_idx (W64.to_uint w.[0] %/ exp 2 3))
            (k1_digit_neg (W64.to_uint w.[0] %/ exp 2 3))).
    skip => &hr [hm [htbl' [hmsf [hws [hsum [hrow [hidx hneg]]]]]]].
    have hneg_b : k1_digit_neg (W64.to_uint w{hr}.[0] %/ exp 2 3) = 0 \/
                  k1_digit_neg (W64.to_uint w{hr}.[0] %/ exp 2 3) = 1
      by have := bit_at_bits (W64.to_uint w{hr}.[0] %/ exp 2 3) 20; rewrite /k1_digit_neg /k1_digit_c5; smt().
    rewrite hm hrow hidx hneg htbl hneg_b (k1_digit_idx_bounds _).
    split; [by smt() | move=> _ r [hmr [heq_r hon_r]]].
    by rewrite hmr htbl' hmsf hsum hon_r /= -heq_r.
  seq 6 :
    (Glob.mem = m0 /\ s_tbl = tbl /\ msf = msf0 /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) = K1.ec_mul (k1_blk_term 0 (W64.to_uint w.[0]) 3) B).
  - rcondt 2; first by wp; skip => />.
    rcondt 7; first by wp; skip => />.
    rcondt 12; first by wp; skip => />.
    rcondt 17; first by wp; skip => />.
    rcondf 22; first by wp; skip => />.
    wp; skip => &hr [hm [htbl' [hmsf [hws [hsum [hpq hq_on]]]]]].
    rewrite hm htbl' hmsf hsum /=.
    have harr : arr12_to_proj
      (acc{hr}.[0 <- pq{hr}.[0]].[4 <- pq{hr}.[4]].[1 <- pq{hr}.[1]].[5 <- pq{hr}.[5]].[2 <- pq{hr}.[2]]
         .[6 <- pq{hr}.[6]].[3 <- pq{hr}.[3]].[7 <- pq{hr}.[7]]
         .[8 <- W64.one].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero]) =
      ((arr8_to_aff pq{hr}).`1, (arr8_to_aff pq{hr}).`2, K1.Fp.one).
    + rewrite /arr12_to_proj /arr12_x /arr12_y /arr12_z /arr8_to_aff /arr8_x /arr8_y /=.
      have -> : val4 W64.one W64.zero W64.zero W64.zero = 1.
      * by rewrite /val4 W64.to_uint1 !W64.to_uint0 /=.
      by rewrite k1_inzmod1.
    rewrite !harr /=; split; [by done | split].
    + by rewrite /valid_proj /= K1.Fp.ZModpField.oner_neq0 /= !K1.Fp.ZModpField.divr1.
    + by rewrite /proj_to_pt /= K1.Fp.ZModpField.oner_neq0 /= !K1.Fp.ZModpField.divr1.
  seq 6 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11) B).
  - seq 5 :
      (Glob.mem = m0 /\ s_tbl = tbl /\
       (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
       BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) = K1.ec_mul (k1_blk_term 0 (W64.to_uint w.[0]) 3) B /\
       pw = w /\ row_ptr = tbl /\ sh = W64.of_int 3 /\ start_blk = W64.of_int 1).
    + by wp; skip => />; rewrite protect_64E.
    + ecall (ct_comb_phase_fn_call Glob.mem acc pw tbl B (k1_blk_term 0 (W64.to_uint pw.[0]) 3) 3 1 msf).
      skip => &hr [hm [htbl' [hws [hsum [hv' [hpt' [hpw [hrow [hsh hsb]]]]]]]]].
      rewrite hm hpw hrow hsh hsb htbl hv' hpt'; split; first by smt().
      move=> _ r [hmr [hv'' hpt'']].
      by rewrite /= htbl' hsum hv'' hpt'' /= (BIA.big_ltn 0 11) 1:/# /=.
  seq 1 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11) B).
  - ecall (rcb_dbl_call acc B (BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11)).
    skip => &hr [hm [htbl' [hws [hsum [hv' hpt']]]]].
    by rewrite hB hv' hpt'; split; [done | move=> _ r [hv'' hpt'']; rewrite /= hm htbl' hsum hv'' hpt''].
  seq 6 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                  BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11) B).
  - seq 5 :
      (Glob.mem = m0 /\ s_tbl = tbl /\
       (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
       BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
         K1.ec_mul (2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11) B /\
       pw = w /\ row_ptr = tbl /\ sh = W64.of_int 2 /\ start_blk = W64.of_int 0).
    + by wp; skip => />; rewrite protect_64E.
    + ecall (ct_comb_phase_fn_call Glob.mem acc pw tbl B
              (2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 3) 0 11) 2 0 msf).
      skip => &hr [hm [htbl' [hws [hsum [hv' [hpt' [hpw [hrow [hsh hsb]]]]]]]]].
      rewrite hm hpw hrow hsh hsb htbl hv' hpt'; split; first by smt().
      by move=> _ r [hmr [hv'' hpt'']]; rewrite /= htbl' hsum hv'' hpt''.
  seq 1 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                  2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11) B).
  - ecall (rcb_dbl_call acc B
            (2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
             BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11)).
    skip => &hr [hm [htbl' [hws [hsum [hv' hpt']]]]].
    rewrite hB hv' hpt'; split; first by done.
    by move=> _ r [hv'' hpt'']; rewrite /= hm htbl' hsum hv'' hpt'' /=; split; [done | congr; ring].
  seq 6 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                  2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11 +
                  BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 1) 0 11) B).
  - seq 5 :
      (Glob.mem = m0 /\ s_tbl = tbl /\
       (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
       BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
         K1.ec_mul (4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                    2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11) B /\
       pw = w /\ row_ptr = tbl /\ sh = W64.of_int 1 /\ start_blk = W64.of_int 0).
    + by wp; skip => />; rewrite protect_64E.
    + ecall (ct_comb_phase_fn_call Glob.mem acc pw tbl B
              (4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 3) 0 11 +
               2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 2) 0 11) 1 0 msf).
      skip => &hr [hm [htbl' [hws [hsum [hv' [hpt' [hpw [hrow [hsh hsb]]]]]]]]].
      rewrite hm hpw hrow hsh hsb htbl hv' hpt'; split; first by smt().
      by move=> _ r [hmr [hv'' hpt'']]; rewrite /= htbl' hsum hv'' hpt''.
  seq 1 :
    (Glob.mem = m0 /\ s_tbl = tbl /\
     (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
     BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
     valid_proj (arr12_to_proj acc) /\
     proj_to_pt (arr12_to_proj acc) =
       K1.ec_mul (8 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                  4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11 +
                  2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 1) 0 11) B).
  - ecall (rcb_dbl_call acc B
            (4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
             2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11 +
             BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 1) 0 11)).
    skip => &hr [hm [htbl' [hws [hsum [hv' hpt']]]]].
    rewrite hB hv' hpt'; split; first by done.
    by move=> _ r [hv'' hpt'']; rewrite /= hm htbl' hsum hv'' hpt'' /=; split; [done | congr; ring].
  - seq 5 :
      (Glob.mem = m0 /\ s_tbl = tbl /\
       (forall blk, 0 <= blk < 11 => 0 <= W64.to_uint w.[blk] < 16777216) /\
       BIA.bigi predT (fun blk => exp 2 (24 * blk) * W64.to_uint w.[blk]) 0 11 = (k1_odd_scalar kc0 - 1) %/ 2 + exp 2 263 /\
       valid_proj (arr12_to_proj acc) /\
       proj_to_pt (arr12_to_proj acc) =
         K1.ec_mul (8 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 3) 0 11 +
                    4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 2) 0 11 +
                    2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint w.[i]) 1) 0 11) B /\
       pw = w /\ row_ptr = tbl /\ sh = W64.of_int 0 /\ start_blk = W64.of_int 0).
    + by wp; skip => />; rewrite protect_64E.
    + ecall (ct_comb_phase_fn_call Glob.mem acc pw tbl B
              (8 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 3) 0 11 +
               4 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 2) 0 11 +
               2 * BIA.bigi predT (fun i => k1_blk_term i (W64.to_uint pw.[i]) 1) 0 11) 0 0 msf).
      skip => &hr [hm [htbl' [hws [hsum [hv' [hpt' [hpw [hrow [hsh hsb]]]]]]]]].
      rewrite hm hpw hrow hsh hsb htbl hv' hpt'; split; first by smt().
      move=> _ r [hmr [hv'' hpt'']].
      rewrite /= hv'' hpt'' /=.
      have /= hfull := k1_full_booth (k1_odd_scalar kc0) (fun blk => W64.to_uint w{hr}.[blk]) hM_rng hM_odd hws hsum.
      by rewrite /k1_odd_scalar in hfull; rewrite -hfull; congr; try ring; smt().
qed.

lemma ct_comb_mul_hom_ll : islossless Secp256k1_point_ct.M.ct_comb_mul_hom.
proof.
  proc; wp.
  call ct_comb_phase_fn_ll; wp; call rcb_dbl_ll; wp.
  call ct_comb_phase_fn_ll; wp; call rcb_dbl_ll; wp.
  call ct_comb_phase_fn_ll; wp; call rcb_dbl_ll; wp.
  call ct_comb_phase_fn_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call comb_select_row32_ll; wp; call ct_extract_digit_shifted_ll; wp; skip => />; smt().
qed.

lemma ct_comb_mul_hom_spec (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (kc0 : W64.t Array4.t) (tbl : W64.t) (B : K1.pt) (msf0 : W64.t) :
  valid_k1_comb_tbl_for m0 tbl B =>
  0 <= val4_arr kc0 < N_K1_val =>
  phoare [ Secp256k1_point_ct.M.ct_comb_mul_hom :
    Glob.mem = m0 /\ acc = acc0 /\ k_canon = kc0 /\ comb_tbl = tbl /\ msf = msf0 ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
    proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B
  ] = 1%r.
proof.
  move=> htbl hkc.
  by conseq ct_comb_mul_hom_ll (ct_comb_mul_hom_hoare m0 acc0 kc0 tbl B msf0 htbl hkc) => //.
qed.

end section Comb.

(* ============================================================================ *)
(* Layer D: Scalar Multiplication Base Point, ECDSA Signing Core & Verify Link *)
(* ============================================================================ *)

op k1_pt_x_int (P : K1.pt) : int =
  with P = K1.ECInf => 0
  with P = K1.ECAff x _ => K1.Fp.asint x.

section FpInv.
import K1.Fp.
import K1.Fp.ZModpField.

lemma k1_fp_inv_from_mod (a b : int) :
  (b * a) %% P_K1_val = 1 =>
  K1.Fp.inzmod b = K1.Fp.inv (K1.Fp.inzmod a).
proof.
  move=> hba.
  have h1 : K1.Fp.inzmod b * K1.Fp.inzmod a = K1.Fp.one.
  - rewrite -K1.Fp.inzmodM -k1_inzmod1; apply k1_inzmod_mod_eq; by rewrite hba.
  have ha0 : K1.Fp.inzmod a <> K1.Fp.zero.
  - apply/negP => ha0.
    move: h1; rewrite ha0 mulr0 => hz.
    by move: K1.Fp.ZModpField.oner_neq0; rewrite -hz.
  have h2 : K1.Fp.inzmod a * K1.Fp.inv (K1.Fp.inzmod a) = K1.Fp.one.
  - by rewrite (K1.Fp.ZModpField.mulfV (K1.Fp.inzmod a) ha0).
  by rewrite -(mulr1 (K1.Fp.inzmod b)) -h2 mulrA h1 mul1r.
qed.

end section FpInv.

section TopLevel.

(* --- Lifted Hoare + Lossless + Call Wrappers from Layer B / C --- *)

local lemma fp_canon_ll : islossless Secp256k1_point_ct.M.fp_canon.
proof. by proc *; exists* a; elim* => a0; call (fp_canon_spec a0); skip => />. qed.

local lemma fn_canon_ll : islossless Secp256k1_point_ct.M.fn_canon.
proof. by proc *; exists* a; elim* => a0; call (fn_canon_spec a0); skip => />. qed.

local lemma fp_mul_s_ll : islossless Secp256k1_point_ct.M.fp_mul_s.
proof. by proc *; exists* a, b; elim* => a0 b0; call (fp_mul_s_spec a0 b0); skip => />. qed.

local lemma fn_mul_s_ll : islossless Secp256k1_point_ct.M.fn_mul_s.
proof. by proc *; exists* a, b; elim* => a0 b0; call (fn_mul_s_spec a0 b0); skip => />. qed.

local lemma fn_add_inner_ll : islossless Secp256k1_point_ct.M.fn_add_inner.
proof. by proc *; exists* a, b; elim* => a0 b0; call (fn_add_inner_spec a0 b0); skip => />. qed.

local lemma fp_inv_ct_fn_ll : islossless Secp256k1_point_ct.M.fp_inv_ct_fn.
proof. by proc *; exists* out_p, in_p, msf; elim* => op0 ip0 msf0; call (fp_inv_ct_fn_spec op0 ip0 msf0); skip => />. qed.

local lemma fn_inv_ct_fn_ll : islossless Secp256k1_point_ct.M.fn_inv_ct_fn.
proof. by proc *; exists* out_p, in_p, msf; elim* => op0 ip0 msf0; call (fn_inv_ct_fn_spec op0 ip0 msf0); skip => />. qed.

local lemma fp_canon_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1_val /\
    val4_arr res = val4_arr a0 %% P_K1_val
  ].
proof.
  bypr => &m; split; first by done.
  move=> ha.
  have h1 : Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m :
      0 <= val4_arr res < P_K1_val /\ val4_arr res = val4_arr a0 %% P_K1_val] = 1%r
    by rewrite ha; byphoare (fp_canon_spec a0).
  have hle : Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m :
      !(0 <= val4_arr res < P_K1_val /\ val4_arr res = val4_arr a0 %% P_K1_val)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m :
      !(0 <= val4_arr res < P_K1_val /\ val4_arr res = val4_arr a0 %% P_K1_val)] =
    Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fp_canon(a{m}) @ &m :
      0 <= val4_arr res < P_K1_val /\ val4_arr res = val4_arr a0 %% P_K1_val] by rewrite Pr[mu_not].
  smt().
qed.

local lemma fn_canon_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fn_canon :
    a = a0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = val4_arr a0 %% N_K1_val
  ].
proof.
  bypr => &m; split; first by done.
  move=> ha.
  have h1 : Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m :
      0 <= val4_arr res < N_K1_val /\ val4_arr res = val4_arr a0 %% N_K1_val] = 1%r
    by rewrite ha; byphoare (fn_canon_spec a0).
  have hle : Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m :
      !(0 <= val4_arr res < N_K1_val /\ val4_arr res = val4_arr a0 %% N_K1_val)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m :
      !(0 <= val4_arr res < N_K1_val /\ val4_arr res = val4_arr a0 %% N_K1_val)] =
    Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fn_canon(a{m}) @ &m :
      0 <= val4_arr res < N_K1_val /\ val4_arr res = val4_arr a0 %% N_K1_val] by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_mul_s_call (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fp_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have h1 : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m :
      0 <= val4_arr res < W4 /\ val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val] = 1%r
    by rewrite ha hb; byphoare (fp_mul_s_spec aa bb).
  have hle : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m :
      !(0 <= val4_arr res < W4 /\ val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m :
      !(0 <= val4_arr res < W4 /\ val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val)] =
    Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fp_mul_s(a{m}, b{m}) @ &m :
      0 <= val4_arr res < W4 /\ val4_arr res %% P_K1_val = (val4_arr aa * val4_arr bb) %% P_K1_val] by rewrite Pr[mu_not].
  smt().
qed.

local lemma fn_mul_s_call (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fn_mul_s :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% N_K1_val
  ].
proof. by conseq (fn_mul_s_hoare aa bb) => //=; rewrite -N_K1_eq. qed.

local lemma fn_add_inner_call (a0 b0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_ct.M.fn_add_inner :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < N_K1_val /\
    val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val
  ].
proof.
  bypr => &m; split; first by done.
  move=> [ha hb].
  have h1 : Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m :
      0 <= val4_arr res < N_K1_val /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val] = 1%r
    by rewrite ha hb; byphoare (fn_add_inner_spec a0 b0).
  have hle : Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m :
      !(0 <= val4_arr res < N_K1_val /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m :
      !(0 <= val4_arr res < N_K1_val /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val)] =
    Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fn_add_inner(a{m}, b{m}) @ &m :
      0 <= val4_arr res < N_K1_val /\ val4_arr res = (val4_arr a0 + val4_arr b0) %% N_K1_val] by rewrite Pr[mu_not].
  smt().
qed.

local lemma fp_inv_ct_fn_call (op0 ip0 : W64.t Array4.t) (msf0 : W64.t) :
  hoare [ Secp256k1_point_ct.M.fp_inv_ct_fn :
    out_p = op0 /\ in_p = ip0 /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < P_K1_val /\
    (let a_c = val4_arr ip0 %% P_K1_val in
      (a_c = 0 => val4_arr res.`1 = 0) /\
      (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1))
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hop [hip hmsf]].
  have h1 : Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      0 <= val4_arr res.`1 < P_K1_val /\
      (let a_c = val4_arr ip0 %% P_K1_val in
        (a_c = 0 => val4_arr res.`1 = 0) /\
        (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1))] = 1%r
    by rewrite hop hip hmsf; byphoare (fp_inv_ct_fn_spec op0 ip0 msf0).
  have hle : Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      !(0 <= val4_arr res.`1 < P_K1_val /\
        (let a_c = val4_arr ip0 %% P_K1_val in
          (a_c = 0 => val4_arr res.`1 = 0) /\
          (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1)))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      !(0 <= val4_arr res.`1 < P_K1_val /\
        (let a_c = val4_arr ip0 %% P_K1_val in
          (a_c = 0 => val4_arr res.`1 = 0) /\
          (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1)))] =
    Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fp_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      0 <= val4_arr res.`1 < P_K1_val /\
      (let a_c = val4_arr ip0 %% P_K1_val in
        (a_c = 0 => val4_arr res.`1 = 0) /\
        (a_c <> 0 => (val4_arr res.`1 * a_c) %% P_K1_val = 1))] by rewrite Pr[mu_not].
  smt().
qed.

local lemma fn_inv_ct_fn_call (op0 ip0 : W64.t Array4.t) (msf0 : W64.t) :
  hoare [ Secp256k1_point_ct.M.fn_inv_ct_fn :
    out_p = op0 /\ in_p = ip0 /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < N_K1_val /\
    (let a_c = val4_arr ip0 %% N_K1_val in
      (a_c = 0 => val4_arr res.`1 = 0) /\
      (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1))
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hop [hip hmsf]].
  have h1 : Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      0 <= val4_arr res.`1 < N_K1_val /\
      (let a_c = val4_arr ip0 %% N_K1_val in
        (a_c = 0 => val4_arr res.`1 = 0) /\
        (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1))] = 1%r
    by rewrite hop hip hmsf; byphoare (fn_inv_ct_fn_spec op0 ip0 msf0).
  have hle : Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      !(0 <= val4_arr res.`1 < N_K1_val /\
        (let a_c = val4_arr ip0 %% N_K1_val in
          (a_c = 0 => val4_arr res.`1 = 0) /\
          (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1)))] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      !(0 <= val4_arr res.`1 < N_K1_val /\
        (let a_c = val4_arr ip0 %% N_K1_val in
          (a_c = 0 => val4_arr res.`1 = 0) /\
          (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1)))] =
    Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.fn_inv_ct_fn(out_p{m}, in_p{m}, msf{m}) @ &m :
      0 <= val4_arr res.`1 < N_K1_val /\
      (let a_c = val4_arr ip0 %% N_K1_val in
        (a_c = 0 => val4_arr res.`1 = 0) /\
        (a_c <> 0 => (val4_arr res.`1 * a_c) %% N_K1_val = 1))] by rewrite Pr[mu_not].
  smt().
qed.

local lemma ct_comb_mul_hom_call (m0 : global_mem_t) (acc0 : W64.t Array12.t)
    (kc0 : W64.t Array4.t) (tbl : W64.t) (B : K1.pt) (msf0 : W64.t) :
  hoare [ Secp256k1_point_ct.M.ct_comb_mul_hom :
    Glob.mem = m0 /\ acc = acc0 /\ k_canon = kc0 /\ comb_tbl = tbl /\ msf = msf0 /\
    valid_k1_comb_tbl_for m0 tbl B /\ 0 <= val4_arr kc0 < N_K1_val ==>
    Glob.mem = m0 /\
    valid_proj (arr12_to_proj res.`1) /\
    let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
    proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B
  ].
proof.
  bypr => &m; split; first by done.
  move=> [hm [hacc [hkc [htbl' [hmsf [htbl hkc_b]]]]]].
  have h1 : Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      valid_proj (arr12_to_proj res.`1) /\
      let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
      proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B] = 1%r
    by byphoare (ct_comb_mul_hom_spec m0 acc0 kc0 tbl B msf0 htbl hkc_b).
  have hle : Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m : true] <= 1%r by rewrite Pr[mu_le1].
  have h0 : 0%r <= Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        valid_proj (arr12_to_proj res.`1) /\
        let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
        proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B)] by rewrite Pr[mu_ge0].
  have hnot : Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m :
      !(Glob.mem = m0 /\
        valid_proj (arr12_to_proj res.`1) /\
        let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
        proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B)] =
    Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m : true] -
    Pr[Secp256k1_point_ct.M.ct_comb_mul_hom(acc{m}, k_canon{m}, comb_tbl{m}, msf{m}) @ &m :
      Glob.mem = m0 /\
      valid_proj (arr12_to_proj res.`1) /\
      let M = val4_arr kc0 + (if val4_arr kc0 %% 2 = 0 then N_K1_val else 0) in
      proj_to_pt (arr12_to_proj res.`1) = K1.ec_mul M B] by rewrite Pr[mu_not].
  smt().
qed.

(* --- Pure Helpers for Zero/Nonzero Bitmasks, Pointer Framing & Field Inverse --- *)

local lemma exp2_64_d : exp 2 64 = W by rewrite (_ : 64 = 32 + 32) // IntID.exprD_nneg // exp2_32.

local lemma w64_to_uint_small (x : int) :
  0 <= x < W => W64.to_uint (W64.of_int x) = x.
proof. by move=> hx; rewrite W64.of_uintK exp2_64_d modz_small. qed.

local lemma or4_eq0 (w0 w1 w2 w3 : W64.t) :
  ((((w0 `|` w1) `|` w2) `|` w3) = W64.zero) <=> (val4 w0 w1 w2 w3 = 0).
proof.
  rewrite val4_eq0; split.
  - move=> h.
    have hbit : forall (w : W64.t), (forall i, 0 <= i < 64 => w.[i] = false) => w = W64.zero
      by move=> w hw; apply W64.wordP => i hi; rewrite W64.zerowE (hw i hi).
    have ha : forall (x y : W64.t), x `|` y = W64.zero => x = W64.zero /\ y = W64.zero.
    + move=> x y hxy; split; apply hbit => i hi.
      * have hor0 : (x `|` y).[i] = W64.zero.[i] by rewrite hxy.
        by move: hor0; rewrite W64.orwE W64.zerowE; smt().
      * have hor0 : (x `|` y).[i] = W64.zero.[i] by rewrite hxy.
        by move: hor0; rewrite W64.orwE W64.zerowE; smt().
    have [h012 h3] := ha _ _ h.
    have [h01 h2] := ha _ _ h012.
    have [h0 h1] := ha _ _ h01.
    done.
  - by move=> [-> [-> [-> ->]]]; rewrite !W64.orw0.
qed.

local lemma val4_and_zero (a0 a1 a2 a3 : W64.t) :
  val4 (a0 `&` W64.zero) (a1 `&` W64.zero) (a2 `&` W64.zero) (a3 `&` W64.zero) = 0.
proof. by rewrite !W64.andw0 /val4 !W64.to_uint0 /=. qed.

local lemma val4_and_onew (a0 a1 a2 a3 : W64.t) :
  val4 (a0 `&` W64.onew) (a1 `&` W64.onew) (a2 `&` W64.onew) (a3 `&` W64.onew) = val4 a0 a1 a2 a3.
proof. by rewrite !W64.andw1. qed.

local lemma ptr64_off (p : W64.t) (off : int) :
  valid_ptr64 p => 0 <= off < 64 =>
  W64.to_uint (p + W64.of_int off) = W64.to_uint p + off.
proof.
  move=> hp hoff; rewrite /valid_ptr64 in hp; have ? := W64.to_uint_cmp p.
  have hoff' : W64.to_uint (W64.of_int off) = off by apply w64_to_uint_small; rewrite /W; smt().
  by rewrite W64.to_uintD_small; [rewrite hoff' exp2_64_d; smt() | rewrite hoff'].
qed.

local lemma ptr64_32_off (p : W64.t) (off : int) :
  valid_ptr64 p => 0 <= off < 32 =>
  W64.to_uint ((p + W64.of_int 32) + W64.of_int off) = W64.to_uint p + 32 + off.
proof.
  move=> hp hoff.
  have hp32 : W64.to_uint (p + W64.of_int 32) = W64.to_uint p + 32 by apply (ptr64_off p 32 hp); smt().
  have hoff' : W64.to_uint (W64.of_int off) = off by apply w64_to_uint_small; rewrite /W; smt().
  rewrite /valid_ptr64 in hp; have ? := W64.to_uint_cmp p.
  by rewrite W64.to_uintD_small; [rewrite hp32 hoff' exp2_64_d; smt() | rewrite hp32 hoff'].
qed.

local lemma valid_ptr64_32 (p : W64.t) : valid_ptr64 p => valid_ptr32 p.
proof. by rewrite /valid_ptr64 /valid_ptr32; smt(). qed.

local lemma store8_interleaved_spec (m : global_mem_t) (outp : W64.t)
    (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  valid_ptr64 outp =>
  let m1 = storeW64 m (W64.to_uint (outp + W64.of_int 0)) a0 in
  let m2 = storeW64 m1 (W64.to_uint ((outp + W64.of_int 32) + W64.of_int 0)) b0 in
  let m3 = storeW64 m2 (W64.to_uint (outp + W64.of_int 8)) a1 in
  let m4 = storeW64 m3 (W64.to_uint ((outp + W64.of_int 32) + W64.of_int 8)) b1 in
  let m5 = storeW64 m4 (W64.to_uint (outp + W64.of_int 16)) a2 in
  let m6 = storeW64 m5 (W64.to_uint ((outp + W64.of_int 32) + W64.of_int 16)) b2 in
  let m7 = storeW64 m6 (W64.to_uint (outp + W64.of_int 24)) a3 in
  let m8 = storeW64 m7 (W64.to_uint ((outp + W64.of_int 32) + W64.of_int 24)) b3 in
  load4_val m8 outp = val4 a0 a1 a2 a3 /\
  load4_val m8 (outp + W64.of_int 32) = val4 b0 b1 b2 b3 /\
  (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => m8.[j] = m.[j]).
proof.
  move=> hp /=.
  rewrite (ptr64_off outp 0 hp) 1:/# (ptr64_off outp 8 hp) 1:/# (ptr64_off outp 16 hp) 1:/# (ptr64_off outp 24 hp) 1:/#.
  rewrite (ptr64_32_off outp 0 hp) 1:/# (ptr64_32_off outp 8 hp) 1:/# (ptr64_32_off outp 16 hp) 1:/# (ptr64_32_off outp 24 hp) 1:/# /=.
  have hp32 : W64.to_uint (outp + W64.of_int 32) = W64.to_uint outp + 32 by apply (ptr64_off outp 32 hp); smt().
  split; [| split].
  - rewrite /load4_val /load4 /=.
    by do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
  - rewrite /load4_val /load4 /= hp32.
    by do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
  - by move=> j hj; rewrite !storeW64E !get_storesE /=; smt().
qed.

local lemma proj_to_aff_mul_inv (P : proj_pt) (zi ax ay : int) :
  valid_proj P =>
  P.`3 <> K1.Fp.zero =>
  (zi * K1.Fp.asint P.`3) %% P_K1_val = 1 =>
  0 <= ax < P_K1_val => ax %% P_K1_val = (K1.Fp.asint P.`1 * zi) %% P_K1_val =>
  0 <= ay < P_K1_val => ay %% P_K1_val = (K1.Fp.asint P.`2 * zi) %% P_K1_val =>
  K1.ECAff (K1.Fp.inzmod ax) (K1.Fp.inzmod ay) = proj_to_pt P.
proof.
  case: P => X Y Z hv hznz hzi hax_b hax hay_b hay /=.
  rewrite /proj_to_pt /= hznz /=.
  have hinv : K1.Fp.inzmod zi = K1.Fp.inv (K1.Fp.inzmod (K1.Fp.asint Z)) by exact (k1_fp_inv_from_mod _ _ hzi).
  have hx : K1.Fp.inzmod ax = K1.Fp.(/) X Z.
  - rewrite -(K1.Fp.asintK X) -(K1.Fp.asintK Z) -hinv -K1.Fp.inzmodM; apply k1_inzmod_mod_eq; exact hax.
  have hy : K1.Fp.inzmod ay = K1.Fp.(/) Y Z.
  - rewrite -(K1.Fp.asintK Y) -(K1.Fp.asintK Z) -hinv -K1.Fp.inzmodM; apply k1_inzmod_mod_eq; exact hay.
  by rewrite hx hy.
qed.

local lemma arr12_z_zero_iff (p : W64.t Array12.t) (z : int) :
  0 <= z < P_K1_val => K1.Fp.inzmod z = arr12_z p =>
  (z = 0 <=> proj_to_pt (arr12_to_proj p) = K1.ECInf).
proof.
  move=> hz0 hz1.
  rewrite /proj_to_pt /arr12_to_proj /=; case: (arr12_z p = K1.Fp.zero) => [hz_eq | hz_neq] /=.
  - have hmod : z %% P_K1_val = 0 by rewrite -K1.Fp.inzmodK hz1 hz_eq K1.Fp.zeroE.
    by move: hmod; rewrite modz_small; smt(P_K1_gt1000).
  - by apply/negP => h0; move: hz_neq; rewrite -hz1 h0 k1_inzmod0.
qed.

local lemma proj_nz_inf (p : W64.t Array12.t) :
  proj_to_pt (arr12_to_proj p) <> K1.ECInf => arr12_z p <> K1.Fp.zero.
proof. by rewrite /proj_to_pt /arr12_to_proj /=; case: (arr12_z p = K1.Fp.zero). qed.

local lemma proj_asint_nz_inf (p : W64.t Array12.t) :
  proj_to_pt (arr12_to_proj p) <> K1.ECInf => K1.Fp.asint (arr12_z p) <> 0.
proof.
  move=> h; apply/negP => h0.
  have hbad : arr12_z p = K1.Fp.zero by apply K1.Fp.asint_inj; rewrite h0 K1.Fp.zeroE.
  by move: (proj_nz_inf p h); rewrite hbad.
qed.

local lemma array4_copy4 (a b : W64.t Array4.t) :
  a.[0 <- b.[0]].[1 <- b.[1]].[2 <- b.[2]].[3 <- b.[3]] = b.
proof.
  apply Array4.ext_eq => i hi.
  have : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 by smt().
  by case=> [-> | [-> | [-> | ->]]]; rewrite !get_setE //.
qed.

local lemma w64_onew_neq0 : W64.onew <> W64.zero.
proof. by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0 exp2_64_d /W. qed.

(* --- Base-Point Constant-Time Scalar Multiplication --- *)

local op k1_mul_mem (m : global_mem_t) (kp : W64.t) (B : K1.pt) : K1.pt =
  K1.ec_mul (load4_val m kp) B.

lemma sfj_k1_scalar_mul_base_ct_x86_hoare (m0 : global_mem_t) (outp kp tbl : W64.t) (B : K1.pt) :
  valid_ptr64 outp => valid_ptr32 kp =>
  valid_k1_comb_tbl_for m0 tbl B => K1.ec_mul N_K1_val B = K1.ECInf =>
  hoare [ Secp256k1_point_ct.M.sfj_k1_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xy_p = outp /\ k_p = kp /\ comb_tbl = tbl ==>
    let Q = K1.ec_mul (load4_val m0 kp) B in
    let x_out = load4_val Glob.mem outp in
    let y_out = load4_val Glob.mem (outp + W64.of_int 32) in
    (Q = K1.ECInf => res = W64.zero /\ x_out = 0 /\ y_out = 0) /\
    (Q <> K1.ECInf => res = W64.one /\ 0 <= x_out < P_K1_val /\ 0 <= y_out < P_K1_val /\
      K1.ECAff (K1.Fp.inzmod x_out) (K1.Fp.inzmod y_out) = Q) /\
    (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => Glob.mem.[j] = m0.[j])
  ].
proof.
  move=> houtp hkp htbl hB_ord.
  have [hptr [hB _]] := htbl.
  have hQ_mod : k1_mul_mem m0 kp B = K1.ec_mul (load4_val m0 kp %% N_K1_val) B.
  - by rewrite /k1_mul_mem (K1.ec_mul_mod_order N_K1_val _ B hB _ hB_ord); smt(N_K1_gt1000).
  proc.
  seq 19 :
    (Glob.mem = m0 /\ s_outp = outp /\ comb_tbl = tbl /\
     val4_arr k_c = load4_val m0 kp).
  - rcondt 19; first by wp; skip => />.
    rcondt 21; first by wp; skip => />.
    rcondt 23; first by wp; skip => />.
    rcondt 25; first by wp; skip => />.
    rcondf 27; first by wp; skip => />.
    wp; skip => />.
    rewrite ?protect_64E /val4_arr /val4 /load4_val /load4 /=.
    by rewrite (ptr_add_small kp 8) 1,2:/# (ptr_add_small kp 16) 1,2:/# (ptr_add_small kp 24) 1,2:/#.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\ comb_tbl = tbl /\
     0 <= val4_arr k_c < N_K1_val /\ val4_arr k_c = load4_val m0 kp %% N_K1_val).
  - ecall (fn_canon_hoare k_c); skip => &hr [hm [hout [ht hk]]].
    by split; [done | move=> _ r [hr0 hr1]; rewrite hm hout ht hr0 hr1 hk].
  seq 2 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B).
  - seq 1 : (Glob.mem = m0 /\ s_outp = outp /\ comb_tbl = tbl /\
             0 <= val4_arr k_c < N_K1_val /\ val4_arr k_c = load4_val m0 kp %% N_K1_val /\
             pacc = acc_buf).
    + by wp; skip => />.
    + ecall (ct_comb_mul_hom_call Glob.mem pacc k_c comb_tbl B msf).
      skip => &hr [hm [hout [ht [hk0 [hk1 hpacc]]]]].
      rewrite hm ht htbl hk0; split; [by done | move=> _ r [hmr [hv hpt]]].
      rewrite /= hout hv hpt /=.
      have /= [_ [_ hmodM]] := k1_m_odd_bounds (val4_arr k_c{hr}) hk0.
      by rewrite (K1.ec_mul_mod_order N_K1_val _ B hB _ hB_ord) 1:/# hmodM hk1 -hQ_mod.
  seq 2 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     K1.Fp.inzmod (val4_arr z_c) = arr12_z pacc).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => /> &hr -> ->; rewrite /val4_arr /arr12_z /=.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     0 <= val4_arr z_c < P_K1_val /\
     K1.Fp.inzmod (val4_arr z_c) = arr12_z pacc).
  - ecall (fp_canon_hoare z_c); skip => &hr [hm [hout [hv [hpt hz]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm hout hv hpt hr0 /= -hz.
    by apply k1_inzmod_mod_eq; rewrite hr1 modz_mod.
  seq 17 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     0 <= val4_arr pz < P_K1_val /\
     K1.Fp.inzmod (val4_arr pz) = arr12_z pacc /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew)).
  - seq 13 :
      (Glob.mem = m0 /\ s_outp = outp /\
       valid_proj (arr12_to_proj pacc) /\
       proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
       0 <= val4_arr z_c < P_K1_val /\
       K1.Fp.inzmod (val4_arr z_c) = arr12_z pacc /\
       s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
       s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew)).
    + wp; skip => &hr [hm [hout [hv [hpt [hz0 hz1]]]]].
      have hzc0 : val4_arr z_c{hr} = 0 <=> k1_mul_mem m0 kp B = K1.ECInf
        by rewrite -hpt (arr12_z_zero_iff pacc{hr} (val4_arr z_c{hr}) hz0 hz1).
      have hor0 : ((z_c{hr}.[0] `|` z_c{hr}.[1]) `|` z_c{hr}.[2]) `|` z_c{hr}.[3] = W64.zero <=> k1_mul_mem m0 kp B = K1.ECInf.
      * by rewrite or4_eq0 -/val4_arr hzc0.
      by rewrite /= hm hout hv hpt hz0 hz1 nz_shr_bit hor0; case: (k1_mul_mem m0 kp B = K1.ECInf) => /=; rewrite ?W64.WRingA.oppr0 ?W64.minus_one.
    + rcondt 2; first by wp; skip => />.
      rcondt 4; first by wp; skip => />.
      rcondt 6; first by wp; skip => />.
      rcondt 8; first by wp; skip => />.
      rcondf 10; first by wp; skip => />.
      by wp; skip => /> &hr *; rewrite /val4_arr /=.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr pzinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr pzinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1)).
  - ecall (fp_inv_ct_fn_call pzinv pz msf); skip => &hr [hm [hout [hv [hpt [hpz0 [hpz1 [hfin hfm]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite /= hm hout hv hpt hfin hfm hr0 /=.
    move=> hQ_neq.
    have hpz_mod : val4_arr pz{hr} %% P_K1_val = K1.Fp.asint (arr12_z pacc{hr}) by rewrite -hpz1 K1.Fp.inzmodK.
    have hznz : K1.Fp.asint (arr12_z pacc{hr}) <> 0 by apply proj_asint_nz_inf; rewrite hpt.
    by move: hr1; rewrite /= hpz_mod /= hznz /=.
  seq 3 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     K1.Fp.inzmod (val4_arr ax) = arr12_x pacc).
  - rcondt 3; first by wp; skip => />.
    rcondt 5; first by wp; skip => />.
    rcondt 7; first by wp; skip => />.
    rcondt 9; first by wp; skip => />.
    rcondf 11; first by wp; skip => />.
    by wp; skip => /> &hr *; rewrite /val4_arr /arr12_x /=.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val)).
  - ecall (fp_mul_s_call ax s_zinv); skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 hax]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm hout hv hpt hfin hfm hz0 /=; split; [exact hz1 | move=> hQ_neq; rewrite hr1].
    have hax' : K1.Fp.asint (arr12_x pacc{hr}) = val4_arr ax{hr} %% P_K1_val by rewrite -hax K1.Fp.inzmodK.
    by rewrite hax' modzMml.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     0 <= val4_arr ax < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val)).
  - ecall (fp_canon_hoare ax); skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 hax]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm hout hv hpt hfin hfm hz0 hr0 /=; split; [exact hz1 | move=> hQ_neq; rewrite hr1 modz_mod (hax hQ_neq)].
  seq 4 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     0 <= val4_arr s_ax < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val) /\
     K1.Fp.inzmod (val4_arr ay) = arr12_y pacc).
  - seq 2 :
      (Glob.mem = m0 /\ s_outp = outp /\
       valid_proj (arr12_to_proj pacc) /\
       proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
       s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
       s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
       0 <= val4_arr s_zinv < P_K1_val /\
       (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
       0 <= val4_arr s_ax < P_K1_val /\
       (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val)).
    + rcondt 2; first by wp; skip => />.
      rcondt 4; first by wp; skip => />.
      rcondt 6; first by wp; skip => />.
      rcondt 8; first by wp; skip => />.
      rcondf 10; first by wp; skip => />.
      by wp; skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hax0 hax1]]]]]]]]];
         rewrite /= hm hout hv hpt hfin hfm hz0 /= array4_copy4 hax0 /=;
         split; [exact hz1 | exact hax1].
    + rcondt 2; first by wp; skip => />.
      rcondt 4; first by wp; skip => />.
      rcondt 6; first by wp; skip => />.
      rcondt 8; first by wp; skip => />.
      rcondf 10; first by wp; skip => />.
      by wp; skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hsx0 hsx1]]]]]]]]];
         rewrite /= hm hout hv hpt hfin hfm hz0 hsx0 /= /val4_arr /arr12_y /=;
         split; [exact hz1 | exact hsx1].
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     0 <= val4_arr s_ax < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val) /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr ay %% P_K1_val = (K1.Fp.asint (arr12_y pacc) * val4_arr s_zinv) %% P_K1_val)).
  - ecall (fp_mul_s_call ay s_zinv); skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hsx0 [hsx1 hay]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm hout hv hpt hfin hfm hz0 hsx0 /=; split; [exact hz1 | split; [exact hsx1 | move=> hQ_neq; rewrite hr1]].
    have hay' : K1.Fp.asint (arr12_y pacc{hr}) = val4_arr ay{hr} %% P_K1_val by rewrite -hay K1.Fp.inzmodK.
    by rewrite hay' modzMml.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     s_fmask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     0 <= val4_arr s_ax < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val) /\
     0 <= val4_arr ay < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr ay %% P_K1_val = (K1.Fp.asint (arr12_y pacc) * val4_arr s_zinv) %% P_K1_val)).
  - ecall (fp_canon_hoare ay); skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hsx0 [hsx1 hay]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm hout hv hpt hfin hfm hz0 hsx0 hr0 /=; split; [exact hz1 | split; [exact hsx1 | move=> hQ_neq; rewrite hr1 modz_mod (hay hQ_neq)]].
  seq 5 :
    (Glob.mem = m0 /\ out_xy_p = outp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = k1_mul_mem m0 kp B /\
     s_fin = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.one) /\
     fin_mask = (if k1_mul_mem m0 kp B = K1.ECInf then W64.zero else W64.onew) /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     0 <= val4_arr s_ax < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ax %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val) /\
     0 <= val4_arr s_ay < P_K1_val /\
     (k1_mul_mem m0 kp B <> K1.ECInf => val4_arr s_ay %% P_K1_val = (K1.Fp.asint (arr12_y pacc) * val4_arr s_zinv) %% P_K1_val)).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hsx0 [hsx1 [hay0 hay1]]]]]]]]]]];
       rewrite /= ?protect_64E hm hout hv hpt hfin hfm hz0 hsx0 /= array4_copy4 hay0 /=;
       split; [exact hz1 | split; [exact hsx1 | exact hay1]].
  - rcondt 2; first by wp; skip => />.
    rcondt 9; first by wp; skip => />.
    rcondt 16; first by wp; skip => />.
    rcondt 23; first by wp; skip => />.
    rcondf 30; first by wp; skip => />.
    wp; skip => &hr [hm [hout [hv [hpt [hfin [hfm [hz0 [hz1 [hsx0 [hsx1 [hsy0 hsy1]]]]]]]]]]].
    rewrite /= hm hout hfin hfm.
    have hst := store8_interleaved_spec m0 outp
      (s_ax{hr}.[0] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ax{hr}.[1] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ax{hr}.[2] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ax{hr}.[3] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ay{hr}.[0] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ay{hr}.[1] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ay{hr}.[2] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew))
      (s_ay{hr}.[3] `&` (if K1.ec_mul (load4_val m0 kp) B = K1.ECInf then W64.zero else W64.onew)) houtp.
    move: hst => /= [hst_x [hst_y hst_fr]].
    rewrite /k1_mul_mem in hpt; rewrite /k1_mul_mem in hz1; rewrite /k1_mul_mem in hsx1; rewrite /k1_mul_mem in hsy1; rewrite /k1_mul_mem.
    rewrite /= hst_x hst_y; split; [| split].
    + by move=> -> /=; rewrite /val4 !W64.to_uint0 /=.
    + move=> hQ_neq; rewrite hQ_neq /= -/val4_arr.
      have hznz : arr12_z pacc{hr} <> K1.Fp.zero by apply proj_nz_inf; rewrite hpt.
      by rewrite hsx0 hsy0 /= (proj_to_aff_mul_inv (arr12_to_proj pacc{hr}) (val4_arr s_zinv{hr}) (val4_arr s_ax{hr}) (val4_arr s_ay{hr}) hv hznz (hz1 hQ_neq) hsx0 (hsx1 hQ_neq) hsy0 (hsy1 hQ_neq)) hpt.
    + by exact hst_fr.
qed.

lemma sfj_k1_scalar_mul_base_ct_x86_ll : islossless Secp256k1_point_ct.M.sfj_k1_scalar_mul_base_ct_x86.
proof.
  proc; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_canon_ll; wp; call fp_mul_s_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_canon_ll; wp; call fp_mul_s_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_inv_ct_fn_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call ct_comb_mul_hom_ll; wp; call fn_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; skip => />; smt().
qed.

lemma sfj_k1_scalar_mul_base_ct_x86_spec (m0 : global_mem_t) (outp kp tbl : W64.t) (B : K1.pt) :
  valid_ptr64 outp => valid_ptr32 kp =>
  valid_k1_comb_tbl_for m0 tbl B => K1.ec_mul N_K1_val B = K1.ECInf =>
  phoare [ Secp256k1_point_ct.M.sfj_k1_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xy_p = outp /\ k_p = kp /\ comb_tbl = tbl ==>
    let Q = K1.ec_mul (load4_val m0 kp) B in
    let x_out = load4_val Glob.mem outp in
    let y_out = load4_val Glob.mem (outp + W64.of_int 32) in
    (Q = K1.ECInf => res = W64.zero /\ x_out = 0 /\ y_out = 0) /\
    (Q <> K1.ECInf => res = W64.one /\ 0 <= x_out < P_K1_val /\ 0 <= y_out < P_K1_val /\
      K1.ECAff (K1.Fp.inzmod x_out) (K1.Fp.inzmod y_out) = Q) /\
    (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => Glob.mem.[j] = m0.[j])
  ] = 1%r.
proof.
  move=> houtp hkp htbl hB_ord.
  by conseq sfj_k1_scalar_mul_base_ct_x86_ll (sfj_k1_scalar_mul_base_ct_x86_hoare m0 outp kp tbl B houtp hkp htbl hB_ord) => //.
qed.

lemma sfj_k1_scalar_mul_base_ct_x86_G_spec (m0 : global_mem_t) (outp kp tbl : W64.t) :
  valid_ptr64 outp => valid_ptr32 kp => valid_k1_comb_tbl m0 tbl =>
  phoare [ Secp256k1_point_ct.M.sfj_k1_scalar_mul_base_ct_x86 :
    Glob.mem = m0 /\ out_xy_p = outp /\ k_p = kp /\ comb_tbl = tbl ==>
    let Q = K1.ec_mul (load4_val m0 kp) G_K1 in
    let x_out = load4_val Glob.mem outp in
    let y_out = load4_val Glob.mem (outp + W64.of_int 32) in
    (res = W64.zero <=> load4_val m0 kp %% N_K1_val = 0) /\
    (Q = K1.ECInf => res = W64.zero /\ x_out = 0 /\ y_out = 0) /\
    (Q <> K1.ECInf => res = W64.one /\ 0 <= x_out < P_K1_val /\ 0 <= y_out < P_K1_val /\
      K1.ECAff (K1.Fp.inzmod x_out) (K1.Fp.inzmod y_out) = Q) /\
    (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => Glob.mem.[j] = m0.[j])
  ] = 1%r.
proof.
  move=> houtp hkp htbl.
  conseq (sfj_k1_scalar_mul_base_ct_x86_spec m0 outp kp tbl G_K1 houtp hkp htbl G_K1_order).
  move=> &hr _ res1 m1 /=; split => [[_ ->] // | [hinf [hninf hfr]]].
  split; [| by split; [exact hinf | split; [exact hninf | exact hfr]]].
  rewrite -G_K1_mul_eq_inf_iff.
  case: (K1.ec_mul (load4_val m0 kp) G_K1 = K1.ECInf) => hQ /=.
  - by move: (hinf hQ) => [-> _].
  - by move: (hninf hQ) => [-> _]; rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0 /=; split => // hbad; move: hQ; rewrite hbad.
qed.

(* --- ECDSA Signing Core --- *)

local lemma sign_core_mask_cases (m0 m1 m2 m3 : W64.t) :
  let ok = m0 `&` m1 `&` m2 `&` m3 in
  (m0 = W64.zero \/ m0 = W64.onew) =>
  (m1 = W64.zero \/ m1 = W64.onew) =>
  (m2 = W64.zero \/ m2 = W64.onew) =>
  (m3 = W64.zero \/ m3 = W64.onew) =>
  (m0 = W64.onew /\ m1 = W64.onew /\ m2 = W64.onew /\ m3 = W64.onew => ok = W64.onew /\ W64.of_int 2 - (ok `&` W64.of_int 2) = W64.zero) /\
  (!(m0 = W64.onew /\ m1 = W64.onew /\ m2 = W64.onew /\ m3 = W64.onew) => ok = W64.zero /\ W64.of_int 2 - (ok `&` W64.of_int 2) = W64.of_int 2).
proof.
  move=> /= h0 h1 h2 h3.
  have h1w0 : W64.onew <> W64.zero by exact w64_onew_neq0.
  have h0w1 : W64.zero <> W64.onew by rewrite eq_sym w64_onew_neq0.
  by case: h0 => ->; case: h1 => ->; case: h2 => ->; case: h3 => ->;
     rewrite ?W64.andw0 ?W64.and0w ?W64.andw1 ?W64.and1w /= ?W64.WRingA.subr0 ?W64.WRingA.subrr ?h1w0 ?h0w1 //=.
qed.

local op sc_dc (m0 : global_mem_t) (dp : W64.t) : int = load4_val m0 dp %% N_K1_val.
local op sc_kc (m0 : global_mem_t) (kp : W64.t) : int = load4_val m0 kp %% N_K1_val.
local op sc_zc (m0 : global_mem_t) (zp : W64.t) : int = load4_val m0 zp %% N_K1_val.
local op sc_R (m0 : global_mem_t) (kp : W64.t) : K1.pt = K1.ec_mul (sc_kc m0 kp) G_K1.
local op sc_r (m0 : global_mem_t) (kp : W64.t) : int = k1_pt_x_int (sc_R m0 kp) %% N_K1_val.
local op sc_valid (m0 : global_mem_t) (dp kp zp : W64.t) : bool =
  sc_kc m0 kp <> 0 /\ sc_r m0 kp <> 0 /\ (sc_zc m0 zp + sc_r m0 kp * sc_dc m0 dp) %% N_K1_val <> 0.

lemma sfj_k1_sign_core_ct_x86_hoare (m0 : global_mem_t) (outp dp kp zp tbl : W64.t) :
  valid_ptr64 outp => valid_ptr32 dp => valid_ptr32 kp => valid_ptr32 zp =>
  valid_k1_comb_tbl m0 tbl =>
  hoare [ Secp256k1_point_ct.M.sfj_k1_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rs_p = outp /\ d_p = dp /\ k_p = kp /\ z_p = zp /\ comb_tbl = tbl ==>
    let dc = load4_val m0 dp %% N_K1_val in
    let kc = load4_val m0 kp %% N_K1_val in
    let zc = load4_val m0 zp %% N_K1_val in
    let R = K1.ec_mul kc G_K1 in
    let r_math = k1_pt_x_int R %% N_K1_val in
    let valid_sig = (kc <> 0 /\ r_math <> 0 /\ (zc + r_math * dc) %% N_K1_val <> 0) in
    let out_r = load4_val Glob.mem outp in
    let out_s = load4_val Glob.mem (outp + W64.of_int 32) in
    (valid_sig =>
      res = W64.zero /\
      0 < out_r < N_K1_val /\ 0 < out_s < N_K1_val /\
      out_r = r_math /\
      (kc * out_s) %% N_K1_val = (zc + out_r * dc) %% N_K1_val) /\
    (!valid_sig =>
      res = W64.of_int 2 /\ out_r = 0 /\ out_s = 0) /\
    (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => Glob.mem.[j] = m0.[j])
  ].
proof.
  move=> houtp hdp hkp hzp htbl.
  proc.
  seq 30 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_kp = kp /\ s_zp = zp /\ s_tbl = tbl /\
     val4_arr d_c = load4_val m0 dp).
  - rcondt 30; first by wp; skip => />.
    rcondt 32; first by wp; skip => />.
    rcondt 34; first by wp; skip => />.
    rcondt 36; first by wp; skip => />.
    rcondf 38; first by wp; skip => />.
    wp; skip => />.
    rewrite ?protect_64E /val4_arr /val4 /load4_val /load4 /=.
    by rewrite (ptr_add_small dp 8) 1,2:/# (ptr_add_small dp 16) 1,2:/# (ptr_add_small dp 24) 1,2:/#.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_kp = kp /\ s_zp = zp /\ s_tbl = tbl /\
     0 <= val4_arr d_c < N_K1_val /\ val4_arr d_c = sc_dc m0 dp).
  - ecall (fn_canon_hoare d_c); skip => &hr [hm [ho [hk [hz [ht hdc]]]]].
    by split; [done | move=> _ r [hr0 hr1]; rewrite hm ho hk hz ht hr0 hr1 hdc /sc_dc].
  seq 6 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_kp = kp /\ s_zp = zp /\ s_tbl = tbl /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     val4_arr z_c = load4_val m0 zp).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    rcondt 13; first by wp; skip => />.
    rcondt 15; first by wp; skip => />.
    rcondt 17; first by wp; skip => />.
    rcondt 19; first by wp; skip => />.
    rcondf 21; first by wp; skip => />.
    wp; skip => &hr [hm [ho [hk [hz [ht [hd0 hd1]]]]]].
    rewrite /= ?protect_64E array4_copy4 hm ho hk hz ht hd0 hd1 /val4_arr /val4 /load4_val /load4 /=.
    by rewrite (ptr_add_small zp 8) 1,2:/# (ptr_add_small zp 16) 1,2:/# (ptr_add_small zp 24) 1,2:/#.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_kp = kp /\ s_zp = zp /\ s_tbl = tbl /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr z_c < N_K1_val /\ val4_arr z_c = sc_zc m0 zp).
  - ecall (fn_canon_hoare z_c); skip => &hr [hm [ho [hk [hz [ht [hd0 [hd1 hzc]]]]]]].
    by split; [done | move=> _ r [hr0 hr1]; rewrite hm ho hk hz ht hd0 hd1 hr0 hr1 hzc /sc_zc].
  seq 6 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_tbl = tbl /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     val4_arr k_c = load4_val m0 kp).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    rcondt 13; first by wp; skip => />.
    rcondt 15; first by wp; skip => />.
    rcondt 17; first by wp; skip => />.
    rcondt 19; first by wp; skip => />.
    rcondf 21; first by wp; skip => />.
    wp; skip => &hr [hm [ho [hk [hz [ht [hd0 [hd1 [hz0 hz1]]]]]]]].
    rewrite /= ?protect_64E array4_copy4 hm ho hk ht hd0 hd1 hz0 hz1 /val4_arr /val4 /load4_val /load4 /=.
    by rewrite (ptr_add_small kp 8) 1,2:/# (ptr_add_small kp 16) 1,2:/# (ptr_add_small kp 24) 1,2:/#.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\ s_tbl = tbl /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr k_c < N_K1_val /\ val4_arr k_c = sc_kc m0 kp).
  - ecall (fn_canon_hoare k_c); skip => &hr [hm [ho [ht [hd0 [hd1 [hz0 [hz1 hkc]]]]]]].
    by split; [done | move=> _ r [hr0 hr1]; rewrite hm ho ht hd0 hd1 hz0 hz1 hr0 hr1 hkc /sc_kc].
  seq 5 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     0 <= val4_arr k_c < N_K1_val /\ val4_arr k_c = sc_kc m0 kp /\
     comb_tbl = tbl /\ pacc = acc_buf).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => /> &hr *; rewrite /= ?protect_64E array4_copy4.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp).
  - ecall (ct_comb_mul_hom_call Glob.mem pacc k_c comb_tbl G_K1 msf).
    skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hkc0 [hkc1 [ht hpacc]]]]]]]]]]].
    rewrite /valid_k1_comb_tbl in htbl; rewrite hm ht htbl hkc0; split; [by done | move=> _ r [hmr [hv hpt]]].
    rewrite /= ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt /=.
    have /= [_ [_ hmodM]] := k1_m_odd_bounds (val4_arr k_c{hr}) hkc0.
    by rewrite /sc_R G_K1_mul_mod hmodM hkc1.
  seq 2 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     K1.Fp.inzmod (val4_arr rx) = arr12_z pacc).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => /> &hr *; rewrite /val4_arr /arr12_z /=.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr rx < P_K1_val /\
     K1.Fp.inzmod (val4_arr rx) = arr12_z pacc).
  - ecall (fp_canon_hoare rx); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt hrx]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hr0 /= -hrx; apply k1_inzmod_mod_eq; rewrite hr1 modz_mod.
  seq 4 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     p_in = s_zfp /\ p_out = s_zinv).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => /> &hr *; rewrite /= array4_copy4.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr p_out < P_K1_val /\
     (sc_R m0 kp <> K1.ECInf => (val4_arr p_out * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1)).
  - ecall (fp_inv_ct_fn_call p_out p_in msf); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hpin hpout]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite /= hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hr0 /= => hR_neq.
    have hp_mod : val4_arr p_in{hr} %% P_K1_val = K1.Fp.asint (arr12_z pacc{hr}) by rewrite hpin -hzfp1 K1.Fp.inzmodK.
    have hznz : K1.Fp.asint (arr12_z pacc{hr}) <> 0 by apply proj_asint_nz_inf; rewrite hpt.
    by move: hr1; rewrite /= hp_mod /= hznz /=.
  seq 3 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (sc_R m0 kp <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     K1.Fp.inzmod (val4_arr rx) = arr12_x pacc).
  - rcondt 3; first by wp; skip => />.
    rcondt 5; first by wp; skip => />.
    rcondt 7; first by wp; skip => />.
    rcondt 9; first by wp; skip => />.
    rcondf 11; first by wp; skip => />.
    by wp; skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hzinv0 hzinv1]]]]]]]]]]]]];
       rewrite /= hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hzinv0 /= /val4_arr /arr12_x /=;
       exact hzinv1.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_zinv < P_K1_val /\
     (sc_R m0 kp <> K1.ECInf => (val4_arr s_zinv * K1.Fp.asint (arr12_z pacc)) %% P_K1_val = 1) /\
     (sc_R m0 kp <> K1.ECInf => val4_arr rx %% P_K1_val = (K1.Fp.asint (arr12_x pacc) * val4_arr s_zinv) %% P_K1_val)).
  - ecall (fp_mul_s_call rx s_zinv); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hzinv0 [hzinv1 hrx]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hzinv0 /=; split; [exact hzinv1 | move=> hR_neq; rewrite hr1].
    have hrx' : K1.Fp.asint (arr12_x pacc{hr}) = val4_arr rx{hr} %% P_K1_val by rewrite -hrx K1.Fp.inzmodK.
    by rewrite hrx' modzMml.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     (sc_R m0 kp <> K1.ECInf => 0 <= val4_arr rx < P_K1_val /\ val4_arr rx = k1_pt_x_int (sc_R m0 kp))).
  - ecall (fp_canon_hoare rx); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hzinv0 [hzinv1 hrx]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 /=.
    move=> hR_neq; split; [by done | ].
    have hznz : arr12_z pacc{hr} <> K1.Fp.zero by apply proj_nz_inf; rewrite hpt.
    have hinv_eq : K1.Fp.inzmod (val4_arr s_zinv{hr}) = K1.Fp.inv (arr12_z pacc{hr}).
    + by rewrite -(K1.Fp.asintK (arr12_z pacc{hr})) (k1_fp_inv_from_mod _ _ (hzinv1 hR_neq)).
    have hrx_mod : val4_arr r %% P_K1_val = (K1.Fp.asint (arr12_x pacc{hr}) * val4_arr s_zinv{hr}) %% P_K1_val
      by rewrite hr1 modz_mod (hrx hR_neq).
    have hrx_fp : K1.Fp.inzmod (val4_arr r) = K1.Fp.(/) (arr12_x pacc{hr}) (arr12_z pacc{hr}).
    + rewrite -hinv_eq -(K1.Fp.asintK (arr12_x pacc{hr})) -K1.Fp.inzmodM.
      by apply k1_inzmod_mod_eq; exact hrx_mod.
    have hR_aff : sc_R m0 kp = K1.ECAff (K1.Fp.inzmod (val4_arr r)) (K1.Fp.(/) (arr12_y pacc{hr}) (arr12_z pacc{hr})).
    + by move: hpt; rewrite /arr12_to_proj /proj_to_pt /= hznz /= => <-; rewrite hrx_fp.
    by rewrite hR_aff /= K1.Fp.inzmodK modz_small; smt(P_K1_gt1000).
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr rx < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr rx = sc_r m0 kp)).
  - ecall (fn_canon_hoare rx); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 hrx]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hr0 /=.
    by move=> hR_neq; rewrite hr1 /sc_r; have [_ ->] := hrx hR_neq.
  seq 4 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     p_in = s_k /\ p_out = s_kinv).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hrx0 hrx1]]]]]]]]]]]]];
       rewrite /= hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 /= array4_copy4 hrx0 /=;
       exact hrx1.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr p_out < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr p_out * sc_kc m0 kp) %% N_K1_val = 1)).
  - ecall (fn_inv_ct_fn_call p_out p_in msf); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hsr0 [hsr1 [hpin hpout]]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    rewrite /= hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hsr0 hr0 /=; split; [exact hsr1 | move=> hkcnz].
    have hk_mod : val4_arr p_in{hr} %% N_K1_val = sc_kc m0 kp by rewrite hpin modz_small; [smt(N_K1_gt1000) | exact hk1].
    by move: hr1; rewrite /= hk_mod /= hkcnz /=.
  seq 3 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     rd = s_r).
  - rcondt 3; first by wp; skip => />.
    rcondt 5; first by wp; skip => />.
    rcondt 7; first by wp; skip => />.
    rcondt 9; first by wp; skip => />.
    rcondf 11; first by wp; skip => />.
    by wp; skip => /> &hr *; apply array4_copy4.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     0 <= val4_arr rd < N_K1_val /\
     val4_arr rd = (val4_arr s_r * sc_dc m0 dp) %% N_K1_val).
  - ecall (fn_mul_s_call rd s_d); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hsr0 [hsr1 [hkinv0 [hkinv1 hrd]]]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hsr0 hkinv0 hr0 /=; split; [exact hsr1 | split; [exact hkinv1 | rewrite hr1 hrd hd1]].
  seq 2 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     0 <= val4_arr rd < N_K1_val /\
     val4_arr rd = (val4_arr s_r * sc_dc m0 dp) %% N_K1_val /\
     z_c = s_z).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    by wp; skip => /> &hr *; apply array4_copy4.
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     0 <= val4_arr rd < N_K1_val /\
     val4_arr rd = (sc_zc m0 zp + val4_arr s_r * sc_dc m0 dp) %% N_K1_val).
  - ecall (fn_add_inner_call z_c rd); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hsr0 [hsr1 [hkinv0 [hkinv1 [hrd0 [hrd1 hzc]]]]]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hsr0 hkinv0 hr0 /=; split; [exact hsr1 | split; [exact hkinv1 | rewrite hr1 hzc hz1 hrd1 modzDmr]].
  seq 1 :
    (Glob.mem = m0 /\ s_outp = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_zfp < P_K1_val /\
     K1.Fp.inzmod (val4_arr s_zfp) = arr12_z pacc /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     0 <= val4_arr s_sc < N_K1_val /\
     val4_arr s_sc = ((sc_zc m0 zp + val4_arr s_r * sc_dc m0 dp) * val4_arr s_kinv) %% N_K1_val).
  - ecall (fn_mul_s_call rd s_kinv); skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hsr0 [hsr1 [hkinv0 [hkinv1 [hrd0 hrd1]]]]]]]]]]]]]]]]].
    split; [by done | move=> _ r [hr0 hr1]].
    by rewrite hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hzfp0 hzfp1 hsr0 hkinv0 hr0 /=; split; [exact hsr1 | split; [exact hkinv1 | rewrite hr1 hrd1 modzMml]].
  seq 40 :
    (Glob.mem = m0 /\ out_rs_p = outp /\
     0 <= val4_arr s_d < N_K1_val /\ val4_arr s_d = sc_dc m0 dp /\
     0 <= val4_arr s_z < N_K1_val /\ val4_arr s_z = sc_zc m0 zp /\
     0 <= val4_arr s_k < N_K1_val /\ val4_arr s_k = sc_kc m0 kp /\
     valid_proj (arr12_to_proj pacc) /\
     proj_to_pt (arr12_to_proj pacc) = sc_R m0 kp /\
     0 <= val4_arr s_r < N_K1_val /\
     (sc_R m0 kp <> K1.ECInf => val4_arr s_r = sc_r m0 kp) /\
     0 <= val4_arr s_kinv < N_K1_val /\
     (sc_kc m0 kp <> 0 => (val4_arr s_kinv * sc_kc m0 kp) %% N_K1_val = 1) /\
     0 <= val4_arr s_s < N_K1_val /\
     val4_arr s_s = ((sc_zc m0 zp + val4_arr s_r * sc_dc m0 dp) * val4_arr s_kinv) %% N_K1_val /\
     (sc_valid m0 dp kp zp => ok_mask = W64.onew) /\
     (!sc_valid m0 dp kp zp => ok_mask = W64.zero)).
  - rcondt 2; first by wp; skip => />.
    rcondt 4; first by wp; skip => />.
    rcondt 6; first by wp; skip => />.
    rcondt 8; first by wp; skip => />.
    rcondf 10; first by wp; skip => />.
    wp; skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hzfp0 [hzfp1 [hsr0 [hsr1 [hkinv0 [hkinv1 [hsc0 hsc1]]]]]]]]]]]]]]]]].
    have hss : val4_arr (s_s{hr}.[0 <- s_sc{hr}.[0]].[1 <- s_sc{hr}.[1]].[2 <- s_sc{hr}.[2]].[3 <- s_sc{hr}.[3]]) = val4_arr s_sc{hr}
      by rewrite /val4_arr /val4 /=.
    rewrite /= hm ho hd0 hd1 hz0 hz1 hk0 hk1 hv hpt hsr0 hkinv0 hss hsc0 hsc1 ?protect_64E //=.
    split; [exact hsr1 | split; [exact hkinv1 | ]].
    rewrite !nz_sar_mask ?get_setE //= !or4_eq0 /=.
    have hkor0 : val4 s_k{hr}.[0] s_k{hr}.[1] s_k{hr}.[2] s_k{hr}.[3] = 0 <=> sc_kc m0 kp = 0 by rewrite -/val4_arr -hk1.
    have hzor0 : val4 s_zfp{hr}.[0] s_zfp{hr}.[1] s_zfp{hr}.[2] s_zfp{hr}.[3] = 0 <=> sc_R m0 kp = K1.ECInf
      by rewrite -/val4_arr -hpt (arr12_z_zero_iff pacc{hr} (val4_arr s_zfp{hr}) hzfp0 hzfp1).
    have hR_inf_iff : sc_R m0 kp = K1.ECInf <=> sc_kc m0 kp = 0 by rewrite /sc_R G_K1_mul_eq_inf_iff /sc_kc modz_mod.
    have hs_zero_iff : sc_kc m0 kp <> 0 => (val4_arr s_sc{hr} = 0 <=> (sc_zc m0 zp + val4_arr s_r{hr} * sc_dc m0 dp) %% N_K1_val = 0).
    + move=> hkc_nz; rewrite hsc1; split => [h0 | h0]; last by rewrite -modzMml h0.
      have hmul : (((sc_zc m0 zp + val4_arr s_r{hr} * sc_dc m0 dp) * val4_arr s_kinv{hr}) * sc_kc m0 kp) %% N_K1_val = 0
        by rewrite -modzMml h0 mod0z.
      have hinv_k : (val4_arr s_kinv{hr} * sc_kc m0 kp) %% N_K1_val = 1 by exact (hkinv1 hkc_nz).
      by move: hmul; rewrite -mulrA -modzMmr hinv_k mulz1.
    have hok := sign_core_mask_cases
      (if val4 s_zfp{hr}.[0] s_zfp{hr}.[1] s_zfp{hr}.[2] s_zfp{hr}.[3] = 0 then W64.zero else W64.onew)
      (if val4 s_k{hr}.[0] s_k{hr}.[1] s_k{hr}.[2] s_k{hr}.[3] = 0 then W64.zero else W64.onew)
      (if val4 s_r{hr}.[0] s_r{hr}.[1] s_r{hr}.[2] s_r{hr}.[3] = 0 then W64.zero else W64.onew)
      (if val4 s_sc{hr}.[0] s_sc{hr}.[1] s_sc{hr}.[2] s_sc{hr}.[3] = 0 then W64.zero else W64.onew)
      _ _ _ _; 1..4: by case: (_ = 0).
    move: hok => /= [hok1 hok0].
    rewrite hkor0 hzor0 hR_inf_iff in hok1; rewrite hkor0 hzor0 hR_inf_iff in hok0; rewrite hkor0 hzor0 hR_inf_iff.
    rewrite /sc_valid.
    split => [hvs | hnvs].
    + have [hkc_nz [hr_nz hs_nz]] := hvs.
      have hR_neq : sc_R m0 kp <> K1.ECInf by rewrite hR_inf_iff.
      have hsr_eq : val4_arr s_r{hr} = sc_r m0 kp by exact (hsr1 hR_neq).
      have hsc_nz : val4_arr s_sc{hr} <> 0 by rewrite (hs_zero_iff hkc_nz) hsr_eq.
      have hconj : (if sc_kc m0 kp = 0 then W64.zero else W64.onew) = W64.onew /\
                   (if sc_kc m0 kp = 0 then W64.zero else W64.onew) = W64.onew /\
                   (if val4 s_r{hr}.[0] s_r{hr}.[1] s_r{hr}.[2] s_r{hr}.[3] = 0 then W64.zero else W64.onew) = W64.onew /\
                   (if val4 s_sc{hr}.[0] s_sc{hr}.[1] s_sc{hr}.[2] s_sc{hr}.[3] = 0 then W64.zero else W64.onew) = W64.onew.
      * rewrite /val4_arr in hsr_eq; rewrite /val4_arr in hsc_nz.
        by rewrite hsr_eq hkc_nz hr_nz hsc_nz.
      by have [-> _] := hok1 hconj.
    + have hneg : !( (if sc_kc m0 kp = 0 then W64.zero else W64.onew) = W64.onew /\
                    (if sc_kc m0 kp = 0 then W64.zero else W64.onew) = W64.onew /\
                    (if val4 s_r{hr}.[0] s_r{hr}.[1] s_r{hr}.[2] s_r{hr}.[3] = 0 then W64.zero else W64.onew) = W64.onew /\
                    (if val4 s_sc{hr}.[0] s_sc{hr}.[1] s_sc{hr}.[2] s_sc{hr}.[3] = 0 then W64.zero else W64.onew) = W64.onew ).
      * apply/negP => [[hc0 [hc1 [hc2 hc3]]]].
        have hkc_nz : sc_kc m0 kp <> 0 by apply/negP => h0; move: hc0; rewrite h0 /= eq_sym w64_onew_neq0.
        have hR_neq : sc_R m0 kp <> K1.ECInf by rewrite hR_inf_iff.
        have hsr_nz : val4_arr s_r{hr} <> 0 by apply/negP => h0; move: hc2; rewrite /val4_arr in h0; rewrite h0 /= eq_sym w64_onew_neq0.
        have hr_nz : sc_r m0 kp <> 0 by move: hsr_nz; rewrite (hsr1 hR_neq).
        have hsc_nz : val4_arr s_sc{hr} <> 0 by apply/negP => h0; move: hc3; rewrite /val4_arr in h0; rewrite h0 /= eq_sym w64_onew_neq0.
        have hs_nz : (sc_zc m0 zp + sc_r m0 kp * sc_dc m0 dp) %% N_K1_val <> 0 by move: hsc_nz; rewrite (hs_zero_iff hkc_nz) (hsr1 hR_neq).
        by apply hnvs; split; [exact hkc_nz | split; [exact hr_nz | exact hs_nz]].
      by have [-> _] := hok0 hneg.
  - rcondt 2; first by wp; skip => />.
    rcondt 9; first by wp; skip => />.
    rcondt 16; first by wp; skip => />.
    rcondt 23; first by wp; skip => />.
    rcondf 30; first by wp; skip => />.
    wp; skip => &hr [hm [ho [hd0 [hd1 [hz0 [hz1 [hk0 [hk1 [hv [hpt [hsr0 [hsr1 [hkinv0 [hkinv1 [hss0 [hss1 [hok1 hok0]]]]]]]]]]]]]]]]].
    rewrite /= hm ho.
    have hst := store8_interleaved_spec m0 outp
      (s_r{hr}.[0] `&` ok_mask{hr}) (s_r{hr}.[1] `&` ok_mask{hr}) (s_r{hr}.[2] `&` ok_mask{hr}) (s_r{hr}.[3] `&` ok_mask{hr})
      (s_s{hr}.[0] `&` ok_mask{hr}) (s_s{hr}.[1] `&` ok_mask{hr}) (s_s{hr}.[2] `&` ok_mask{hr}) (s_s{hr}.[3] `&` ok_mask{hr}) houtp.
    move: hst => /= [hst_r [hst_s hst_fr]].
    rewrite /= hst_r hst_s; split; [| split].
    + move=> hvs.
      have hvs' : sc_valid m0 dp kp zp by move: hvs; rewrite /sc_valid /sc_r /sc_R /sc_dc /sc_kc /sc_zc.
      have [hkc_nz [hr_nz hs_nz]] := hvs'.
      have hR_neq : sc_R m0 kp <> K1.ECInf by rewrite /sc_R G_K1_mul_eq_inf_iff /sc_kc modz_mod.
      have -> : ok_mask{hr} = W64.onew by exact (hok1 hvs').
      rewrite !val4_and_onew.
      have hsr_eq : val4_arr s_r{hr} = sc_r m0 kp by exact (hsr1 hR_neq).
      have h_st_eq : W64.of_int 2 - (W64.onew `&` W64.of_int 2) = W64.zero by rewrite W64.and1w W64.WRingA.subrr.
      have hkc_s : (sc_kc m0 kp * val4_arr s_s{hr}) %% N_K1_val = (sc_zc m0 zp + sc_r m0 kp * sc_dc m0 dp) %% N_K1_val.
      * rewrite hss1 hsr_eq modzMmr.
        have -> : sc_kc m0 kp * ((sc_zc m0 zp + sc_r m0 kp * sc_dc m0 dp) * val4_arr s_kinv{hr}) =
                  (sc_zc m0 zp + sc_r m0 kp * sc_dc m0 dp) * (val4_arr s_kinv{hr} * sc_kc m0 kp) by ring.
        by rewrite -modzMmr (hkinv1 hkc_nz) mulz1.
      have hs_pos : 0 < val4_arr s_s{hr} < N_K1_val.
      * have : val4_arr s_s{hr} <> 0 by apply/negP => h0; move: hkc_s; rewrite h0 mulr0 mod0z => heq; move: hs_nz; rewrite -heq.
        by smt().
      rewrite /val4_arr in hsr0; rewrite /val4_arr in hsr_eq; rewrite /val4_arr in hs_pos; rewrite /val4_arr in hkc_s.
      rewrite /sc_r /sc_R /sc_kc in hsr_eq; rewrite /sc_r /sc_R /sc_kc in hr_nz; rewrite /sc_r /sc_R /sc_dc /sc_kc /sc_zc in hkc_s.
      by rewrite h_st_eq hsr_eq hkc_s; smt().
    + move=> hnvs.
      have hnvs' : !sc_valid m0 dp kp zp by move: hnvs; rewrite /sc_valid /sc_r /sc_R /sc_dc /sc_kc /sc_zc.
      have -> : ok_mask{hr} = W64.zero by exact (hok0 hnvs').
      by rewrite !val4_and_zero W64.and0w W64.WRingA.subr0.
    + by exact hst_fr.
qed.

lemma sfj_k1_sign_core_ct_x86_ll : islossless Secp256k1_point_ct.M.sfj_k1_sign_core_ct_x86.
proof.
  proc; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_mul_s_ll; wp; call fn_add_inner_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_mul_s_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_inv_ct_fn_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_canon_ll; wp; call fp_canon_ll; wp; call fp_mul_s_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_inv_ct_fn_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fp_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call ct_comb_mul_hom_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; call fn_canon_ll; wp.
  while true (4 - j); first by move=> z; wp; skip => />; smt().
  wp; skip => />; smt().
qed.

lemma sfj_k1_sign_core_ct_x86_spec (m0 : global_mem_t) (outp dp kp zp tbl : W64.t) :
  valid_ptr64 outp => valid_ptr32 dp => valid_ptr32 kp => valid_ptr32 zp =>
  valid_k1_comb_tbl m0 tbl =>
  phoare [ Secp256k1_point_ct.M.sfj_k1_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rs_p = outp /\ d_p = dp /\ k_p = kp /\ z_p = zp /\ comb_tbl = tbl ==>
    let dc = load4_val m0 dp %% N_K1_val in
    let kc = load4_val m0 kp %% N_K1_val in
    let zc = load4_val m0 zp %% N_K1_val in
    let R = K1.ec_mul kc G_K1 in
    let r_math = k1_pt_x_int R %% N_K1_val in
    let valid_sig = (kc <> 0 /\ r_math <> 0 /\ (zc + r_math * dc) %% N_K1_val <> 0) in
    let out_r = load4_val Glob.mem outp in
    let out_s = load4_val Glob.mem (outp + W64.of_int 32) in
    (valid_sig =>
      res = W64.zero /\
      0 < out_r < N_K1_val /\ 0 < out_s < N_K1_val /\
      out_r = r_math /\
      (kc * out_s) %% N_K1_val = (zc + out_r * dc) %% N_K1_val) /\
    (!valid_sig =>
      res = W64.of_int 2 /\ out_r = 0 /\ out_s = 0) /\
    (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => Glob.mem.[j] = m0.[j])
  ] = 1%r.
proof.
  move=> houtp hdp hkp hzp htbl.
  by conseq sfj_k1_sign_core_ct_x86_ll (sfj_k1_sign_core_ct_x86_hoare m0 outp dp kp zp tbl houtp hdp hkp hzp htbl) => //.
qed.

(* --- End-to-End ECDSA Verification Link --- *)

lemma ecdsa_k1_verify_from_sign_eq (d k z r s s_inv : int) :
  0 < r < N_K1_val =>
  0 < s < N_K1_val =>
  (s_inv * s) %% N_K1_val = 1 =>
  (k * s) %% N_K1_val = (z + r * d) %% N_K1_val =>
  r = k1_pt_x_int (K1.ec_mul k G_K1) %% N_K1_val =>
  let Q = K1.ec_mul d G_K1 in
  let u1 = (z * s_inv) %% N_K1_val in
  let u2 = (r * s_inv) %% N_K1_val in
  let V = K1.ec_add (K1.ec_mul u1 G_K1) (K1.ec_mul u2 Q) in
  V <> K1.ECInf /\ k1_pt_x_int V %% N_K1_val = r.
proof.
  move=> hr hs hsinv hsign hr_x /=.
  have hQ_on : K1.on_curve (K1.ec_mul d G_K1) by exact (K1.ec_mul_on_curve d G_K1 G_K1_on_curve).
  have hV_eq : K1.ec_add (K1.ec_mul ((z * s_inv) %% N_K1_val) G_K1) (K1.ec_mul ((r * s_inv) %% N_K1_val) (K1.ec_mul d G_K1)) =
               K1.ec_mul k G_K1.
  - rewrite -(K1.ec_mul_mul _ _ _ G_K1_on_curve) -(K1.ec_mul_add _ _ _ G_K1_on_curve).
    rewrite (G_K1_mul_mod ((z * s_inv) %% N_K1_val + (r * s_inv) %% N_K1_val * d)) (G_K1_mul_mod k).
    congr.
    have heq_mod : ((z * s_inv) %% N_K1_val + (r * s_inv) %% N_K1_val * d) %% N_K1_val = ((z + r * d) * s_inv) %% N_K1_val.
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

lemma sfj_k1_sign_core_ecdsa_verify_spec (m0 : global_mem_t) (outp dp kp zp tbl : W64.t) :
  valid_ptr64 outp => valid_ptr32 dp => valid_ptr32 kp => valid_ptr32 zp =>
  valid_k1_comb_tbl m0 tbl =>
  phoare [ Secp256k1_point_ct.M.sfj_k1_sign_core_ct_x86 :
    Glob.mem = m0 /\ out_rs_p = outp /\ d_p = dp /\ k_p = kp /\ z_p = zp /\ comb_tbl = tbl ==>
    res = W64.zero =>
    let Q = K1.ec_mul (load4_val m0 dp) G_K1 in
    let z_val = load4_val m0 zp in
    let r = load4_val Glob.mem outp in
    let s = load4_val Glob.mem (outp + W64.of_int 32) in
    forall s_inv, (s_inv * s) %% N_K1_val = 1 =>
    let u1 = (z_val * s_inv) %% N_K1_val in
    let u2 = (r * s_inv) %% N_K1_val in
    let V = K1.ec_add (K1.ec_mul u1 G_K1) (K1.ec_mul u2 Q) in
    0 < r < N_K1_val /\ 0 < s < N_K1_val /\
    V <> K1.ECInf /\ k1_pt_x_int V %% N_K1_val = r
  ] = 1%r.
proof.
  move=> houtp hdp hkp hzp htbl.
  conseq sfj_k1_sign_core_ct_x86_ll (sfj_k1_sign_core_ct_x86_hoare m0 outp dp kp zp tbl houtp hdp hkp hzp htbl).
  move=> &hr _ res1 m1 /=; split => [[_ hH] | hH]; first by exact hH.
  split; [| exact hH].
  pose dc := load4_val m0 dp %% N_K1_val; pose kc := load4_val m0 kp %% N_K1_val; pose zc := load4_val m0 zp %% N_K1_val.
  pose r_math := k1_pt_x_int (K1.ec_mul kc G_K1) %% N_K1_val.
  move: hH => [hok [hnok _]] hres0 s_inv hsinv.
  have hvs : kc <> 0 /\ r_math <> 0 /\ (zc + r_math * dc) %% N_K1_val <> 0.
  - have [// | hbad] : (kc <> 0 /\ r_math <> 0 /\ (zc + r_math * dc) %% N_K1_val <> 0) \/ !(kc <> 0 /\ r_math <> 0 /\ (zc + r_math * dc) %% N_K1_val <> 0) by smt().
    have [hres2 _] := hnok hbad.
    by move: hres0; rewrite hres2; smt(@W64).
  have [_ [hr_b [hs_b [hr_eq hsign]]]] := hok hvs.
  have hQ_mod : K1.ec_mul (load4_val m0 dp) G_K1 = K1.ec_mul dc G_K1 by rewrite /dc G_K1_mul_mod.
  have hz_mod : (load4_val m0 zp * s_inv) %% N_K1_val = (zc * s_inv) %% N_K1_val by rewrite /zc modzMml.
  have hsign' : (kc * load4_val m1 (outp + W64.of_int 32)) %% N_K1_val = (zc + load4_val m1 outp * dc) %% N_K1_val by exact hsign.
  have [hV_neq hV_x] := ecdsa_k1_verify_from_sign_eq dc kc zc (load4_val m1 outp) (load4_val m1 (outp + W64.of_int 32)) s_inv hr_b hs_b hsinv hsign' hr_eq.
  by rewrite hQ_mod hz_mod /=; split; [exact hr_b | split; [exact hs_b | split; [exact hV_neq | exact hV_x]]].
qed.

end section TopLevel.
