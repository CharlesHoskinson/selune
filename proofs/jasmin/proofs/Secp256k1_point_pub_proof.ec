(* Top-level verification for secp256k1_point_pub (x86-64 typing): ECDSA, BIP-340, pubkey decompression *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array12 Common Primes Secp256k1_fp_proof Secp256k1_fp_sqrt_proof Secp256k1_curve Secp256k1_glv Secp256k1_point_pub.
require import Secp256k1_point_pub_field_proof Secp256k1_point_pub_inv_proof Secp256k1_point_pub_jac_proof Secp256k1_point_pub_lc_proof.

import Ring.IntID IntOrder K1 K1.Fp K1.Fp.ZModpField.

(* ============================================================================ *)
(* Shared pointer / load / store / parity helpers for M3b1a, M3b1b, M3b2        *)
(* ============================================================================ *)

lemma k1pub_w64_to_uint_small (n : int) :
  0 <= n < W => W64.to_uint (W64.of_int n) = n.
proof. by move=> hn; rewrite W64.of_uintK W64_mod /W modz_small. qed.

lemma k1pub_ptr64_off (p : W64.t) (off : int) :
  valid_ptr64 p => 0 <= off < 64 =>
  W64.to_uint (p + W64.of_int off) = W64.to_uint p + off.
proof.
  move=> hp hoff; rewrite /valid_ptr64 in hp; have ? := W64.to_uint_cmp p.
  have hoff' : W64.to_uint (W64.of_int off) = off by apply k1pub_w64_to_uint_small; smt().
  by rewrite W64.to_uintD_small; [rewrite hoff' W64_mod; smt() | rewrite hoff'].
qed.

lemma k1pub_ptr64_32_off (p : W64.t) (off : int) :
  valid_ptr64 p => 0 <= off < 32 =>
  W64.to_uint ((p + W64.of_int 32) + W64.of_int off) = W64.to_uint p + 32 + off.
proof.
  move=> hp hoff.
  have hp32 : W64.to_uint (p + W64.of_int 32) = W64.to_uint p + 32
    by apply (k1pub_ptr64_off p 32 hp); smt().
  have hoff' : W64.to_uint (W64.of_int off) = off by apply k1pub_w64_to_uint_small; smt().
  rewrite /valid_ptr64 in hp; have ? := W64.to_uint_cmp p.
  by rewrite W64.to_uintD_small; [rewrite hp32 hoff' W64_mod; smt() | rewrite hp32 hoff'].
qed.

lemma k1pub_valid_ptr64_32 (p : W64.t) : valid_ptr64 p => valid_ptr32 p.
proof. by rewrite /valid_ptr64 /valid_ptr32; smt(). qed.

lemma k1pub_store8_interleaved_spec (m : global_mem_t) (outp : W64.t)
    (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  valid_ptr64 outp =>
  let m1 = storeW64 m  (W64.to_uint (outp + W64.of_int 0)) a0 in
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
  rewrite (k1pub_ptr64_off outp 0 hp) 1:/# (k1pub_ptr64_off outp 8 hp) 1:/#
          (k1pub_ptr64_off outp 16 hp) 1:/# (k1pub_ptr64_off outp 24 hp) 1:/#.
  rewrite (k1pub_ptr64_32_off outp 0 hp) 1:/# (k1pub_ptr64_32_off outp 8 hp) 1:/#
          (k1pub_ptr64_32_off outp 16 hp) 1:/# (k1pub_ptr64_32_off outp 24 hp) 1:/# /=.
  have hp32 : W64.to_uint (outp + W64.of_int 32) = W64.to_uint outp + 32
    by apply (k1pub_ptr64_off outp 32 hp); smt().
  split; [| split].
  - rewrite /load4_val /load4 /=.
    by do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
  - rewrite /load4_val /load4 /= hp32.
    by do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
  - by move=> j hj; rewrite !storeW64E !get_storesE /=; smt().
qed.

lemma k1pub_store8_zero_spec (m : global_mem_t) (outp : W64.t) :
  valid_ptr64 outp =>
  let m1 = storeW64 m  (W64.to_uint (outp + W64.of_int 0)) W64.zero in
  let m2 = storeW64 m1 (W64.to_uint (outp + W64.of_int 8)) W64.zero in
  let m3 = storeW64 m2 (W64.to_uint (outp + W64.of_int 16)) W64.zero in
  let m4 = storeW64 m3 (W64.to_uint (outp + W64.of_int 24)) W64.zero in
  let m5 = storeW64 m4 (W64.to_uint (outp + W64.of_int 32)) W64.zero in
  let m6 = storeW64 m5 (W64.to_uint (outp + W64.of_int 40)) W64.zero in
  let m7 = storeW64 m6 (W64.to_uint (outp + W64.of_int 48)) W64.zero in
  let m8 = storeW64 m7 (W64.to_uint (outp + W64.of_int 56)) W64.zero in
  load4_val m8 outp = 0 /\
  load4_val m8 (outp + W64.of_int 32) = 0 /\
  (forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 64) => m8.[j] = m.[j]).
proof.
  move=> hp /=.
  rewrite (k1pub_ptr64_off outp 0 hp) 1:/# (k1pub_ptr64_off outp 8 hp) 1:/#
          (k1pub_ptr64_off outp 16 hp) 1:/# (k1pub_ptr64_off outp 24 hp) 1:/#
          (k1pub_ptr64_off outp 32 hp) 1:/# (k1pub_ptr64_off outp 40 hp) 1:/#
          (k1pub_ptr64_off outp 48 hp) 1:/# (k1pub_ptr64_off outp 56 hp) 1:/# /=.
  have hp32 : W64.to_uint (outp + W64.of_int 32) = W64.to_uint outp + 32
    by apply (k1pub_ptr64_off outp 32 hp); smt().
  split; [| split].
  - rewrite /load4_val /load4 /=.
    do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
    by rewrite /val4 /W3 /W2 /W !W64.to_uint0.
  - rewrite /load4_val /load4 /= hp32.
    do! ((rewrite store_load64_eq) || (rewrite store_load64_neq; first by smt())).
    by rewrite /val4 /W3 /W2 /W !W64.to_uint0.
  - by move=> j hj; rewrite !storeW64E !get_storesE /=; smt().
qed.

lemma k1pub_load8_vals (m : global_mem_t) (p : W64.t) (q : W64.t Array8.t) :
  valid_ptr64 p =>
  (forall j, 0 <= j < 8 => q.[j] = loadW64 m (W64.to_uint (p + W64.of_int (8 * j)))) =>
  val4_arr (arr8_lo q) = load4_val m p /\
  val4_arr (arr8_hi q) = load4_val m (p + W64.of_int 32).
proof.
  move=> hp hq.
  have hp32 : valid_ptr32 p by apply k1pub_valid_ptr64_32.
  have hp32' : valid_ptr32 (p + W64.of_int 32)
    by rewrite /valid_ptr32 (k1pub_ptr64_off p 32 hp) 1:/#; move: hp; rewrite /valid_ptr64; smt().
  split.
  - apply (load4_val_of_limbs m p (arr8_lo q) hp32) => j hj.
    by rewrite /arr8_lo Array4.initiE //=; apply hq; smt().
  - apply (load4_val_of_limbs m (p + W64.of_int 32) (arr8_hi q) hp32') => j hj.
    rewrite /arr8_hi Array4.initiE //=.
    have -> : (p + W64.of_int 32) + W64.of_int (8 * j) = p + W64.of_int (8 * (4 + j)).
    + apply W64.to_uint_eq.
      rewrite (k1pub_ptr64_32_off p (8 * j) hp) 1:/# (k1pub_ptr64_off p (8 * (4 + j)) hp) 1:/#.
      smt().
    by apply hq; smt().
qed.

lemma k1pub_and_one_to_uint (w : W64.t) :
  W64.to_uint (w `&` W64.one) = W64.to_uint w %% 2.
proof.
  have -> : W64.one = W64.of_int (2 ^ 1 - 1) by done.
  by rewrite W64.to_uint_and_mod // exp2_1.
qed.

lemma k1pub_val4_mod2 (a : W64.t Array4.t) :
  val4_arr a %% 2 = W64.to_uint a.[0] %% 2.
proof.
  rewrite /val4_arr /val4 /W3 /W2 /W.
  have -> : W64.to_uint a.[0] + 18446744073709551616 * W64.to_uint a.[1] +
            340282366920938463463374607431768211456 * W64.to_uint a.[2] +
            6277101735386680763835789423207666416102355444464034512896 * W64.to_uint a.[3]
          = W64.to_uint a.[0] +
            (9223372036854775808 * W64.to_uint a.[1] +
             170141183460469231731687303715884105728 * W64.to_uint a.[2] +
             3138550867693340381917894711603833208051177722232017256448 * W64.to_uint a.[3]) * 2
    by ring.
  exact modzMDr.
qed.

lemma k1pub_and_one_zero_iff (a : W64.t Array4.t) :
  (a.[0] `&` W64.one = W64.zero) <=> (val4_arr a %% 2 = 0).
proof.
  by rewrite k1pub_val4_mod2 W64.to_uint_eq W64.to_uint0 k1pub_and_one_to_uint.
qed.

lemma k1pub_xor_and_one_iff (a0 b : W64.t) :
  ((a0 `^` b) `&` W64.one = W64.zero) <=> (W64.to_uint a0 %% 2 = W64.to_uint b %% 2).
proof.
  have h1 : (a0 `^` b) `&` W64.one = (a0 `&` W64.one) `^` (b `&` W64.one).
  - apply W64.wordP => i hi; rewrite W64.andwE !W64.xorwE !W64.andwE; smt().
  have hxor0 : forall (x y : W64.t), (x `^` y = W64.zero) <=> x = y
    by move=> x y; rewrite W64.WRing.addr_eq0; split => [-> | ->]; smt(W64.xorwK).
  by rewrite h1 hxor0 W64.to_uint_eq !k1pub_and_one_to_uint.
qed.

lemma k1pub_fp_inv_from_mod (z : W64.t Array4.t) (zi : int) :
  arr4_fp z <> K1.Fp.zero =>
  (zi * (val4_arr z %% P_K1_val)) %% P_K1_val = 1 =>
  K1.Fp.inzmod zi = inv (arr4_fp z).
proof.
  move=> hnz hmod.
  have h1 : K1.Fp.inzmod zi * arr4_fp z = K1.Fp.one.
  - rewrite /arr4_fp -K1.Fp.inzmodM.
    have -> : K1.Fp.one = K1.Fp.inzmod 1 by exact k1_inzmod1.
    by apply k1_inzmod_mod_eq; rewrite -modzMmr hmod modz_small // /P_K1_val.
  have h2 : K1.Fp.inzmod zi * arr4_fp z * inv (arr4_fp z) = inv (arr4_fp z)
    by rewrite h1; ring.
  by rewrite -h2 -mulrA (mulfV _ hnz); ring.
qed.

lemma k1pub_jac_x_eq_iff (X Z v : K1.Fp.zmod) :
  Z <> K1.Fp.zero =>
  (X / (Z * Z) = v <=> v * (Z * Z) = X).
proof.
  move=> hznz.
  have hz2 : Z * Z <> K1.Fp.zero by apply mulf_neq0.
  split => [<- | <-].
  - have -> : X / (Z * Z) * (Z * Z) = X * ((Z * Z) * inv (Z * Z)) by ring.
    by rewrite (mulfV _ hz2) mulr1.
  - have -> : (v * (Z * Z)) / (Z * Z) = v * ((Z * Z) * inv (Z * Z)) by ring.
    by rewrite (mulfV _ hz2) mulr1.
qed.

lemma k1pub_modinv62_p_hoare (out0 in0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.pub_modinv62_fn :
    out_p = out0 /\ in_p = in0 /\ is_fn = W64.zero ==>
    0 <= val4_arr res < P_K1_val /\
    (let a_c = val4_arr in0 %% P_K1_val in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% P_K1_val = 1))
  ].
proof.
  proc*; call (pub_modinv62_fn_hoare out0 in0 W64.zero); skip.
  by rewrite /= -P_K1_eq; smt().
qed.

lemma k1pub_modinv62_n_hoare (out0 in0 : W64.t Array4.t) :
  hoare [ Secp256k1_point_pub.M.pub_modinv62_fn :
    out_p = out0 /\ in_p = in0 /\ is_fn = W64.one ==>
    0 <= val4_arr res < N_K1_val /\
    (let a_c = val4_arr in0 %% N_K1_val in
      (a_c = 0 => val4_arr res = 0) /\
      (a_c <> 0 => (val4_arr res * a_c) %% N_K1_val = 1))
  ].
proof.
  have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
  proc*; call (pub_modinv62_fn_hoare out0 in0 W64.one); skip.
  by rewrite /= h10 /= -N_K1_eq; smt().
qed.

(* ============================================================================ *)
(* Top-level ECDSA verification: sfj_k1_verify_ecdsa_x86                        *)
(* ============================================================================ *)

section K1PubM3b1a.

local lemma n_limbs_val :
  val4 (W64.of_int 13822214165235122497) (W64.of_int 13451932020343611451)
       (W64.of_int 18446744073709551614) (W64.of_int 18446744073709551615) = N_K1_val.
proof. by rewrite /val4 !W64.of_uintK !W64_mod /N_K1_val /W3 /W2 /W. qed.

local lemma pmn_limbs_val :
  val4 (W64.of_int 4624529904179460846) (W64.of_int 4994812053365940164)
       (W64.of_int 1) (W64.of_int 0) = K1_PMN_val.
proof. by rewrite /val4 !W64.of_uintK !W64_mod /K1_PMN_val /P_K1_val /N_K1_val /W3 /W2 /W. qed.

local lemma ecdsa_R_unique (z0 r0 s0 : int) (Q : K1.pt) (s_inv s_inv' : int) :
  K1.on_curve Q =>
  (s0 * s_inv) %% N_K1_val = 1 =>
  (s0 * s_inv') %% N_K1_val = 1 =>
  K1.ec_add (K1.ec_mul ((z0 %% N_K1_val) * s_inv') G_K1) (K1.ec_mul (r0 * s_inv') Q) =
  K1.ec_add (K1.ec_mul (((z0 %% N_K1_val) * s_inv) %% N_K1_val) G_K1) (K1.ec_mul ((r0 * s_inv) %% N_K1_val) Q).
proof.
  move=> hQ hs1 hs2.
  have hsinv : s_inv' %% N_K1_val = s_inv %% N_K1_val by exact (k1_ecdsa_sinv_unique s0 s_inv' s_inv hs2 hs1).
  have h1 : ((z0 %% N_K1_val) * s_inv') %% N_K1_val = ((z0 %% N_K1_val) * s_inv) %% N_K1_val
    by rewrite -modzMmr hsinv modzMmr.
  have h2 : (r0 * s_inv') %% N_K1_val = (r0 * s_inv) %% N_K1_val
    by rewrite -modzMmr hsinv modzMmr.
  by rewrite G_K1_mul_mod h1 -G_K1_mul_mod -(k1_on_curve_mul_mod Q (r0 * s_inv') hQ) h2.
qed.

local lemma ecdsa_match_iff (z0 r0 s0 qx0 qy0 s_inv : int) (rx ry : K1.Fp.zmod) :
  1 <= r0 => r0 < N_K1_val =>
  1 <= s0 => s0 < N_K1_val =>
  0 <= qx0 => qx0 < P_K1_val =>
  0 <= qy0 => qy0 < P_K1_val =>
  K1.on_curve (K1.ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) =>
  (s0 * s_inv) %% N_K1_val = 1 =>
  K1.ec_add
    (K1.ec_mul (((z0 %% N_K1_val) * s_inv) %% N_K1_val) G_K1)
    (K1.ec_mul ((r0 * s_inv) %% N_K1_val) (K1.ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) =
    K1.ECAff rx ry =>
  (k1_ecdsa_valid z0 r0 s0 qx0 qy0 <=>
   (rx = K1.Fp.inzmod r0 \/ (r0 < K1_PMN_val /\ rx = K1.Fp.inzmod (r0 + N_K1_val)))).
proof.
  move=> hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsinv hR.
  rewrite /k1_ecdsa_valid hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ /=.
  split.
  - move=> /> si' rx' ry' hsi' hR' hmod'.
    have hR'' :
      K1.ec_add (K1.ec_mul ((z0 %% N_K1_val) * si') G_K1)
        (K1.ec_mul (r0 * si') (K1.ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) =
      K1.ECAff rx' ry'
      by rewrite -hmod' hR'.
    have heq : K1.ECAff rx' ry' = K1.ECAff rx ry
      by rewrite -hR'' -hR; exact (ecdsa_R_unique z0 r0 s0 _ s_inv si' hQ hsinv hsi').
    have hrx : rx' = rx by smt().
    by rewrite hmod' -k1_ecdsa_x_eq_iff // -hrx hmod'.
  - move=> hrx; exists s_inv rx ry; split; first exact hsinv.
    split.
    + by rewrite G_K1_mul_mod -(k1_on_curve_mul_mod _ (r0 * s_inv) hQ) hR.
    + by rewrite k1_ecdsa_x_eq_iff // hrx.
qed.

local lemma orv_ne0_iff_ge1 (a : W64.t Array4.t) :
  (a.[0] `|` a.[1] `|` a.[2] `|` a.[3] <> W64.zero) <=> 1 <= val4_arr a.
proof.
  have [h0 _] := val4_arr_bounds a.
  have hiff : (a.[0] `|` a.[1] `|` a.[2] `|` a.[3] = W64.zero) <=> (val4_arr a = 0)
    by rewrite /val4_arr val4_eq0 -or4_zero.
  clear -h0 hiff; smt().
qed.

lemma sfj_k1_verify_ecdsa_x86_ll :
  islossless Secp256k1_point_pub.M.sfj_k1_verify_ecdsa_x86.
proof.
  proc; wp.
  seq 46 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 8) (8 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by wp; skip.
  if; last by wp; skip.
  seq 7 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by wp; skip.
  if; last by wp; skip.
  seq 2 : true 1%r 1%r 0%r _ (true) => //; first by call pub_point_is_valid_fn_ll; wp; skip.
  if; last by wp; skip.
  seq 26 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call pub_verify_linear_comb_fn_ll; wp.
    call fn_mul_pub_fn_ll; wp; call fn_mul_pub_fn_ll; wp.
    call pub_modinv62_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fn_canon_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by wp; skip.
  seq 3 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_is_zero_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by wp; skip.
  seq 13 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_eq_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; call fp_sqr_n_pub_ll; wp; skip => />; smt().
  if; [by wp; skip |].
  seq 7 : true 1%r 1%r 0%r _ (true) => //.
  - call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by wp; skip.
  seq 28 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_eq_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  by if; [wp; skip | wp; skip].
qed.

lemma sfj_k1_verify_ecdsa_x86_hoare (m0 : global_mem_t) (zp0 rp0 sp0 qp0 gtbl0 : W64.t) :
  valid_ptr32 zp0 => valid_ptr32 rp0 => valid_ptr32 sp0 => valid_ptr64 qp0 =>
  valid_ptr_gtbl gtbl0 => valid_k1_pub_gtbl m0 gtbl0 =>
  hoare [ Secp256k1_point_pub.M.sfj_k1_verify_ecdsa_x86 :
    Glob.mem = m0 /\ zp = zp0 /\ rp = rp0 /\ sp_0 = sp0 /\ qp = qp0 /\ g_tbl = gtbl0
    ==>
    Glob.mem = m0 /\
    res = (if k1_ecdsa_valid (load4_val m0 zp0) (load4_val m0 rp0) (load4_val m0 sp0)
                             (load4_val m0 qp0) (load4_val m0 (qp0 + W64.of_int 32))
           then W64.zero else W64.one)
  ].
proof.
  move=> hzp hrp hsp hqp hgtbl hktbl.
  proc.
  pose z0 := load4_val m0 zp0.
  pose r0 := load4_val m0 rp0.
  pose s0 := load4_val m0 sp0.
  pose qx0 := load4_val m0 qp0.
  pose qy0 := load4_val m0 (qp0 + W64.of_int 32).
  seq 46 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
            val4_arr n_lim = N_K1_val /\
            (orv <> W64.zero <=> 1 <= r0) /\
            lt = (if r0 < N_K1_val then W64.one else W64.zero)).
  - seq 45 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
              val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
              val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
              val4_arr n_lim = N_K1_val /\ val4_arr ar = r0 /\
              (orv <> W64.zero <=> 1 <= r0)).
    + seq 34 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
                val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0).
      * seq 32 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ qp = qp0 /\
                  val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0).
        -- wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                      zp = zp0 /\ rp = rp0 /\ sp_0 = sp0 /\ qp = qp0 /\
                      (forall k, 0 <= k < j =>
                        sz.[k] = loadW64 m0 (W64.to_uint (zp0 + W64.of_int (8 * k))) /\
                        sr.[k] = loadW64 m0 (W64.to_uint (rp0 + W64.of_int (8 * k))) /\
                        ss.[k] = loadW64 m0 (W64.to_uint (sp0 + W64.of_int (8 * k))))).
           ++ by wp; skip => /> *; smt(Array4.get_setE).
           ++ wp; skip => /> *; split; [by smt() |].
              move=> /> j1 sr1 ss1 sz1 hdone *.
              have hz1 : val4_arr sz1 = z0 by apply (load4_val_of_limbs m0 zp0 sz1 hzp); smt().
              have hr1 : val4_arr sr1 = r0 by apply (load4_val_of_limbs m0 rp0 sr1 hrp); smt().
              have hs1 : val4_arr ss1 = s0 by apply (load4_val_of_limbs m0 sp0 ss1 hsp); smt().
              by smt().
        -- wp; while (0 <= j <= 8 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ qp = qp0 /\
                      val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
                      (forall k, 0 <= k < j => sqxy.[k] = loadW64 m0 (W64.to_uint (qp0 + W64.of_int (8 * k))))).
           ++ by wp; skip => /> *; smt(Array8.get_setE).
           ++ wp; skip => /> *; split; [by smt() |].
              move=> /> j1 sq1 hdone *.
              have [hqx1 hqy1] : val4_arr (arr8_lo sq1) = qx0 /\ val4_arr (arr8_hi sq1) = qy0
                by apply (k1pub_load8_vals m0 qp0 sq1 hqp); smt().
              by smt().
      * wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
                   val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
                   val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
                   val4_arr n_lim = N_K1_val /\ (orv <> W64.zero <=> 1 <= r0) /\
                   forall k, 0 <= k < j => ar.[k] = sr.[k]).
        -- by wp; skip => /> *; smt(Array4.get_setE).
        -- wp; skip => /> &hr hsz hsr hss hqx hqy.
           have hn : val4_arr n_lim{hr}.[0 <- W64.of_int 13822214165235122497].[1 <- W64.of_int 13451932020343611451].[2 <- W64.of_int 18446744073709551614].[3 <- W64.of_int 18446744073709551615] = N_K1_val
             by rewrite /val4_arr !Array4.get_setE //= n_limbs_val.
           have ho : (((sr{hr}.[0] `|` sr{hr}.[1]) `|` sr{hr}.[2]) `|` sr{hr}.[3] <> W64.zero) <=> 1 <= r0
             by rewrite -hsr orv_ne0_iff_ge1.
           split; [by smt() |].
           move=> /> ar1 j1 hdone *.
           have har1 : val4_arr ar1 = r0 by rewrite -hsr; apply congr1; apply Array4.ext_eq; smt().
           by smt().
    + ecall (u256_lt_hoare ar n_lim); skip => /> &hr hsz hsr hss hqx hqy hn har horv.
      by rewrite har hn.
  wp; if; last by skip => /> &hr *; rewrite /k1_ecdsa_valid; smt().
  if; last by skip => /> &hr *; rewrite /k1_ecdsa_valid; smt().
  seq 7 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           val4_arr n_lim = N_K1_val /\
           1 <= r0 < N_K1_val /\
           (orv <> W64.zero <=> 1 <= s0) /\
           lt = (if s0 < N_K1_val then W64.one else W64.zero)).
  - ecall (u256_lt_hoare as_ n_lim); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           val4_arr n_lim = N_K1_val /\ 1 <= r0 < N_K1_val /\
           forall k, 0 <= k < j => as_.[k] = ss.[k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + wp; skip => /> &hr hsz hsr hss hqx hqy hn *.
      have hr_bd : 1 <= r0 < N_K1_val by smt().
      split; [by smt() |].
      move=> /> as1 j1 hdone *; have has1 : as1 = ss{hr} by apply Array4.ext_eq; smt().
      have hor : (((as1.[0] `|` as1.[1]) `|` as1.[2]) `|` as1.[3] <> W64.zero) <=> 1 <= s0
        by rewrite has1 -hss orv_ne0_iff_ge1.
      by rewrite has1 hn hss; smt().
  if; last by skip => /> &hr *; rewrite /k1_ecdsa_valid; smt().
  if; last by skip => /> &hr *; rewrite /k1_ecdsa_valid; smt().
  seq 2 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
           ok = if 0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
                   K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))
                then W64.one else W64.zero).
  - ecall (pub_point_is_valid_fn_hoare pq); wp; skip => /> &hr hsz hsr hss hqx hqy hn hr1 hrN *.
    by rewrite /arr8_x /arr8_y /arr4_fp hqx hqy; smt().
  if; last by skip => /> &hr *; rewrite /k1_ecdsa_valid; smt().
  seq 26 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
            1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
            0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
            0 <= val4_arr s_sinv < N_K1_val /\
            (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
            lc_acc_inv pres inf K1.Fp.one
              (K1.ec_add
                (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                  (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))))).
  - exists* sqxy, res_buf, ss, sz, sr; elim* => pq_0 rb_0 ss_0 sz_0 sr_0.
    pose Q := ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0).
    seq 10 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
              val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\
              val4_arr ss = s0 /\ ss = ss_0 /\
              val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
              sqxy = pq_0 /\ res_buf = rb_0 /\
              1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
              0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\ K1.on_curve Q /\
              0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1).
    + wp; ecall (k1pub_modinv62_n_hoare s_sinv ss_0); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sr = r0 /\ val4_arr ss = s0 /\ ss = ss_0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             sqxy = pq_0 /\ res_buf = rb_0 /\
             0 <= val4_arr av < N_K1_val /\ val4_arr av = z0 %% N_K1_val /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\ K1.on_curve Q /\
             forall k, 0 <= k < j => sz.[k] = av.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; ecall (fn_canon_hoare av); wp.
        while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr sz = z0 /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\ ss = ss_0 /\
               val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
               sqxy = pq_0 /\ res_buf = rb_0 /\
               1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
               0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\ K1.on_curve Q /\
               forall k, 0 <= k < j => av.[k] = sz.[k]).
        -- by wp; skip => /> *; smt(Array4.get_setE).
        -- wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN *.
           have [hqx0 [hqxP [hqy0 [hqyP hQ]]]] : 0 <= qx0 /\ qx0 < P_K1_val /\ 0 <= qy0 /\ qy0 < P_K1_val /\ K1.on_curve Q
             by rewrite /Q; smt().
           split; [by smt() |].
           move=> /> av1 j1 hdone hj0 hj4 _ _ _ _ _ hav1 av2 hav2_0 hav2_N hav2_eq.
           have hav1_val : val4_arr av1 = z0 by rewrite -hsz; apply congr1; apply Array4.ext_eq; smt().
           split; [by rewrite hav2_eq hav1_val; smt() |].
           move=> /> j2 sz1 hdone2 hj2_0 hj2_4 _ hsz_cp sinv1 h01 h0N hze hnze.
           have hsz1_eq : sz1 = av2 by apply Array4.ext_eq; smt().
           have hsz1 : val4_arr sz1 = z0 %% N_K1_val by rewrite hsz1_eq hav2_eq hav1_val.
           have hs_mod : val4_arr ss_0 %% N_K1_val <> 0 by rewrite hss modz_small; smt().
           have /= hinv1 := hnze hs_mod.
           rewrite hss modzMmr IntID.mulrC in hinv1.
           by smt().
    + exists* sz, sr, s_sinv; elim* => sz_c sr_c sinv_0.
      ecall (pub_verify_linear_comb_fn_hoare m0 rb_0 su1 su2 pq_0 gtbl0); wp.
      ecall (fn_mul_pub_fn_hoare su2 sr_c sinv_0); wp.
      ecall (fn_mul_pub_fn_hoare su1 sz_c sinv_0); wp.
      skip => /> hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1
                 mu1 mu1_0 mu1_N mu1_eq mu2 mu2_0 mu2_N mu2_eq.
      have hQ' : K1.on_curve (ECAff (arr8_x pq_0) (arr8_y pq_0))
        by rewrite /arr8_x /arr8_y /arr4_fp hqx hqy; exact hQ.
      split; first exact hQ'.
      move=> /> _ _ _ [pres1 inf1] hacc.
      rewrite /arr8_x /arr8_y /arr4_fp hqx hqy in hacc.
      by rewrite -hsz -hsr -mu1_eq -mu2_eq; exact hacc.
  if; last first.
  - skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hacc hinf_ne.
    rewrite /lc_acc_inv in hacc; have [hinfc [hinf_eq _]] := hacc.
    have hinf1 : inf{hr} = W64.one by smt().
    have hR : K1.ec_add (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv{hr}) %% N_K1_val) G_K1)
                        (K1.ec_mul ((r0 * val4_arr s_sinv{hr}) %% N_K1_val)
                          (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) = K1.ECInf
      by exact (hinf_eq hinf1).
    have hnot_ex : !(exists s_inv rx ry,
      (s0 * s_inv) %% N_K1_val = 1 /\
      K1.ec_add
        (K1.ec_mul ((z0 %% N_K1_val) * s_inv) G_K1)
        (K1.ec_mul (r0 * s_inv) (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) = K1.ECAff rx ry /\
      K1.Fp.asint rx %% N_K1_val = r0).
    - apply/negP; case=> si' rx' ry' [hsi' [hR' hmod']].
      have hbad : K1.ECAff rx' ry' = K1.ECInf
        by rewrite -hR' -hR; exact (ecdsa_R_unique z0 r0 s0 (K1.ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) (val4_arr s_sinv{hr}) si' hQ hsi1 hsi').
      done.
    by rewrite /k1_ecdsa_valid hnot_ex.
  seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
           0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
           0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
           inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
           sz2 = arr12_hi pres /\ hz <> W64.zero /\
           k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
             K1.ec_add
               (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
               (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                 (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)))).
  - ecall (fp_is_zero_fp_hoare az); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
           0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
           0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
           inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
           k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
             K1.ec_add
               (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
               (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                 (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
           forall k, 0 <= k < j => az.[k] = pres.[8 + k] /\ sz2.[k] = pres.[8 + k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hacc *.
      have h01 : (W64.zero = W64.one) = false by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint1.
      move: hacc; rewrite /lc_acc_inv h01 /= => /> hznz hjac.
      rewrite k1_jac_zg_one in hjac.
      split; [by smt() |].
      move=> /> az1 j1 sz2_1 hdone *.
      have heq1 : az1 = arr12_hi pres{hr} by apply Array4.ext_eq => k hk; rewrite /arr12_hi Array4.initiE //=; smt().
      have heq2 : sz2_1 = arr12_hi pres{hr} by apply Array4.ext_eq => k hk; rewrite /arr12_hi Array4.initiE //=; smt().
      have hnz1 : arr4_fp az1 <> K1.Fp.zero by rewrite heq1; exact hznz.
      by smt().
  if; last by conseq (_ : false ==> _) => //; smt().
  seq 13 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
            1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
            0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
            0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
            inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
            arr4_fp sz2 = arr12_z pres * arr12_z pres /\
            k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
              K1.ec_add
                (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                  (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
            (diff = W64.zero <=>
              arr12_x pres / (arr12_z pres * arr12_z pres) = K1.Fp.inzmod r0)).
  - exists* pres; elim* => pres_0.
    seq 4 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)))).
    + by wp; ecall (fp_sqr_n_pub_1_fp_hoare sz2); wp; skip => />.
    seq 6 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             arr4_fp stmp = K1.Fp.inzmod r0 * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)))).
    + wp; ecall (fp_mul_pub_fn_fp_hoare stmp sr); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
             forall k, 0 <= k < j => stmp.[k] = sz2.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac.
        split; [by smt() |].
        move=> /> j1 st1 hdone *.
        have hst1 : st1 = sz2{hr} by apply Array4.ext_eq; smt().
        have hmul_eq : arr4_fp st1 * arr4_fp sr{hr} = K1.Fp.inzmod r0 * (arr12_z pres_0 * arr12_z pres_0)
          by rewrite hst1 hsz2 /arr4_fp hsr mulrC.
        by smt().
    + ecall (fp_eq_fp_hoare az2 b1); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             arr4_fp stmp = K1.Fp.inzmod r0 * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
             forall k, 0 <= k < j => az2.[k] = stmp.[k] /\ b1.[k] = pres_0.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hstmp hjac.
        split; [by smt() |].
        move=> /> az2_1 b1_1 j2 hdone2 *.
        have haz : az2_1 = stmp{hr} by apply Array4.ext_eq; smt().
        have hb1 : b1_1 = arr12_lo pres_0 by apply Array4.ext_eq => k hk; rewrite /arr12_lo Array4.initiE //=; smt().
        have heq_iff : (arr4_fp az2_1 = arr4_fp b1_1) <=> (arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod r0)
          by rewrite haz hb1 hstmp /arr12_x k1pub_jac_x_eq_iff.
        by smt().
  if.
  - wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hiff *.
    have hrx_eq : arr12_x pres{hr} / (arr12_z pres{hr} * arr12_z pres{hr}) = K1.Fp.inzmod r0 by smt().
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have -> : k1_ecdsa_valid z0 r0 s0 qx0 qy0; last done.
    by rewrite (ecdsa_match_iff z0 r0 s0 qx0 qy0 (val4_arr s_sinv{hr}) _ _ hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi1 hR); left; exact hrx_eq.
  seq 7 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
            1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
            0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
            0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
            inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
            arr4_fp sz2 = arr12_z pres * arr12_z pres /\
            k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
              K1.ec_add
                (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                  (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
            arr12_x pres / (arr12_z pres * arr12_z pres) <> K1.Fp.inzmod r0 /\
            lt = (if r0 < K1_PMN_val then W64.one else W64.zero)).
  - ecall (u256_lt_hoare ar1 pmn); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
           1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
           0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
           0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
           inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
           arr4_fp sz2 = arr12_z pres * arr12_z pres /\
           k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
             K1.ec_add
               (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
               (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                 (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
           val4_arr pmn = K1_PMN_val /\
           forall k, 0 <= k < j => ar1.[k] = sr.[k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hiff *.
      have hpmn : val4_arr pmn{hr}.[0 <- W64.of_int 4624529904179460846].[1 <- W64.of_int 4994812053365940164].[2 <- W64.of_int 1].[3 <- W64.of_int 0] = K1_PMN_val
        by rewrite /val4_arr !Array4.get_setE //= pmn_limbs_val.
      split; [by smt() |].
      move=> /> ar1_1 j1 hdone *; have har1 : ar1_1 = sr{hr} by apply Array4.ext_eq; smt().
      by rewrite har1 hsr hpmn; smt().
  if; last first.
  - skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hrx_ne hge.
    have hge' : P_K1_val <= r0 + N_K1_val.
    + have h10 : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
      move: hge; rewrite /K1_PMN_val; case (r0 < P_K1_val - N_K1_val) => hlt; [by rewrite h10 | by clear -hlt; smt()].
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have hk : !k1_ecdsa_valid z0 r0 s0 qx0 qy0.
    + rewrite (ecdsa_match_iff z0 r0 s0 qx0 qy0 (val4_arr s_sinv{hr}) _ _ hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi1 hR).
      by clear -hrx_ne hge'; smt().
    by rewrite hk.
  seq 28 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
            1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
            0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
            0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
            inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
            arr4_fp sz2 = arr12_z pres * arr12_z pres /\
            k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
              K1.ec_add
                (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                  (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
            arr12_x pres / (arr12_z pres * arr12_z pres) <> K1.Fp.inzmod r0 /\
            r0 < K1_PMN_val /\
            (diff = W64.zero <=>
              arr12_x pres / (arr12_z pres * arr12_z pres) = K1.Fp.inzmod (r0 + N_K1_val))).
  - exists* pres; elim* => pres_0.
    seq 19 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
              val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
              val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
              1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
              0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
              K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
              0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
              inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
              arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
              arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) <> K1.Fp.inzmod r0 /\
              r0 < K1_PMN_val /\ val4_arr ar2 = r0 + N_K1_val /\
              k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
                K1.ec_add
                  (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                  (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                    (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)))).
    + wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
                 val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
                 val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
                 1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
                 0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
                 K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
                 0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
                 inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
                 arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
                 arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) <> K1.Fp.inzmod r0 /\
                 r0 < K1_PMN_val /\ val4_arr n_lim2 = N_K1_val /\
                 k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
                   K1.ec_add
                     (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                     (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                       (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
                 forall k, 0 <= k < j => ar2.[k] = sr.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hrx_ne hlt.
        have hr_pmn : r0 < K1_PMN_val by move: hlt; case (r0 < K1_PMN_val) => //=.
        have hn2 : val4 (W64.of_int 13822214165235122497) (W64.of_int 13451932020343611451)
                        (W64.of_int 18446744073709551614) (W64.of_int 18446744073709551615) = N_K1_val
          by rewrite n_limbs_val.
        split; [by smt() |].
        move=> /> ar2_0 j0 hdone *; have har2_0 : ar2_0 = sr{hr} by apply Array4.ext_eq; smt().
        rewrite set0_64E /=.
        move: (add4_chain ar2_0.[0] ar2_0.[1] ar2_0.[2] ar2_0.[3]
                 (W64.of_int 13822214165235122497) (W64.of_int 13451932020343611451)
                 (W64.of_int 18446744073709551614) (W64.of_int 18446744073709551615) false).
        case: (ADCX_64 ar2_0.[0] (W64.of_int 13822214165235122497) false) => c1 d0 /=.
        case: (ADCX_64 ar2_0.[1] (W64.of_int 13451932020343611451) c1) => c2 d1 /=.
        case: (ADCX_64 ar2_0.[2] (W64.of_int 18446744073709551614) c2) => c3 d2 /=.
        case: (ADCX_64 ar2_0.[3] (W64.of_int 18446744073709551615) c3) => c4 d3 /= hadd.
        have hval : val4 d0 d1 d2 d3 + W4 * b2i c4 = r0 + N_K1_val
          by rewrite hadd -/(val4_arr ar2_0) har2_0 hsr hn2.
        have hbnd := val4_bounds d0 d1 d2 d3.
        have hW4_gt : P_K1_val < W4 by rewrite /P_K1_val /W4 /W3 /W2 /W.
        have hc4 : !c4 by clear -hval hbnd hr1 hr_pmn hW4_gt; rewrite /K1_PMN_val in hr_pmn; smt().
        by rewrite /val4_arr !Array4.get_setE //=; clear -hval hc4; smt().
    seq 6 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) <> K1.Fp.inzmod r0 /\
             r0 < K1_PMN_val /\
             arr4_fp stmp = K1.Fp.inzmod (r0 + N_K1_val) * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)))).
    + wp; ecall (fp_mul_pub_fn_fp_hoare stmp srpn); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) <> K1.Fp.inzmod r0 /\
             r0 < K1_PMN_val /\ val4_arr ar2 = r0 + N_K1_val /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
             forall k, 0 <= k < j => srpn.[k] = ar2.[k] /\ stmp.[k] = sz2.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hrx_ne hr_pmn har2 hjac.
        split; [by smt() |].
        move=> /> j1 srpn1 stmp1 hdone1 *.
        have hsrpn_eq : val4_arr srpn1 = r0 + N_K1_val by rewrite -har2; apply congr1; apply Array4.ext_eq; smt().
        have hstmp1 : stmp1 = sz2{hr} by apply Array4.ext_eq; smt().
        have hmul_eq : arr4_fp stmp1 * arr4_fp srpn1 = K1.Fp.inzmod (r0 + N_K1_val) * (arr12_z pres_0 * arr12_z pres_0)
          by rewrite hstmp1 hsz2 /arr4_fp hsrpn_eq mulrC.
        by smt().
    + ecall (fp_eq_fp_hoare ar2 b2); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr sz = z0 %% N_K1_val /\ val4_arr sr = r0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo sqxy) = qx0 /\ val4_arr (arr8_hi sqxy) = qy0 /\
             1 <= r0 < N_K1_val /\ 1 <= s0 < N_K1_val /\
             0 <= qx0 < P_K1_val /\ 0 <= qy0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0)) /\
             0 <= val4_arr s_sinv < N_K1_val /\ (s0 * val4_arr s_sinv) %% N_K1_val = 1 /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr4_fp sz2 = arr12_z pres_0 * arr12_z pres_0 /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) <> K1.Fp.inzmod r0 /\
             r0 < K1_PMN_val /\
             arr4_fp stmp = K1.Fp.inzmod (r0 + N_K1_val) * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul (((z0 %% N_K1_val) * val4_arr s_sinv) %% N_K1_val) G_K1)
                 (K1.ec_mul ((r0 * val4_arr s_sinv) %% N_K1_val)
                   (ECAff (K1.Fp.inzmod qx0) (K1.Fp.inzmod qy0))) /\
             forall k, 0 <= k < j => ar2.[k] = stmp.[k] /\ b2.[k] = pres_0.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hrx_ne hr_pmn hstmp hjac.
        split; [by smt() |].
        move=> /> ar2_2 b2_1 j2 hdone2 hj0 hj4 hfor res_d hres_d.
        have har : ar2_2 = stmp{hr} by apply Array4.ext_eq; smt().
        have hb2 : b2_1 = arr12_lo pres_0 by apply Array4.ext_eq => k hk; rewrite /arr12_lo Array4.initiE //=; smt().
        have heq_iff : (arr4_fp ar2_2 = arr4_fp b2_1) <=> (arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod (r0 + N_K1_val))
          by rewrite har hb2 hstmp /arr12_x k1pub_jac_x_eq_iff.
        by clear -hrx_ne heq_iff hres_d; smt().
  if.
  - wp; skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hrx_ne hr_pmn hiff *.
    have hrx_eq : arr12_x pres{hr} / (arr12_z pres{hr} * arr12_z pres{hr}) = K1.Fp.inzmod (r0 + N_K1_val) by clear -hiff; smt().
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have -> : k1_ecdsa_valid z0 r0 s0 qx0 qy0; last done.
    by rewrite (ecdsa_match_iff z0 r0 s0 qx0 qy0 (val4_arr s_sinv{hr}) _ _ hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi1 hR); right; rewrite /K1_PMN_val in hr_pmn; clear -hr_pmn hrx_eq; smt().
  - skip => /> &hr hsz hsr hss hqx hqy hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi0 hsiN hsi1 hznz hsz2 hjac hrx_ne hr_pmn hiff hdiff_ne.
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have hk : !k1_ecdsa_valid z0 r0 s0 qx0 qy0.
    + rewrite (ecdsa_match_iff z0 r0 s0 qx0 qy0 (val4_arr s_sinv{hr}) _ _ hr1 hrN hs1 hsN hqx0 hqxP hqy0 hqyP hQ hsi1 hR).
      by clear -hrx_ne hiff hdiff_ne; smt().
    by rewrite hk.
qed.

lemma sfj_k1_verify_ecdsa_x86_spec (m0 : global_mem_t) (zp0 rp0 sp0 qp0 gtbl0 : W64.t) :
  valid_ptr32 zp0 => valid_ptr32 rp0 => valid_ptr32 sp0 => valid_ptr64 qp0 =>
  valid_ptr_gtbl gtbl0 => valid_k1_pub_gtbl m0 gtbl0 =>
  phoare [ Secp256k1_point_pub.M.sfj_k1_verify_ecdsa_x86 :
    Glob.mem = m0 /\ zp = zp0 /\ rp = rp0 /\ sp_0 = sp0 /\ qp = qp0 /\ g_tbl = gtbl0
    ==>
    Glob.mem = m0 /\
    res = (if k1_ecdsa_valid (load4_val m0 zp0) (load4_val m0 rp0) (load4_val m0 sp0)
                             (load4_val m0 qp0) (load4_val m0 (qp0 + W64.of_int 32))
           then W64.zero else W64.one)
  ] = 1%r.
proof.
  move=> hzp hrp hsp hqp hgtbl hktbl.
  by conseq sfj_k1_verify_ecdsa_x86_ll (sfj_k1_verify_ecdsa_x86_hoare m0 zp0 rp0 sp0 qp0 gtbl0 hzp hrp hsp hqp hgtbl hktbl).
qed.

end section K1PubM3b1a.

section K1PubM3b1b.

local lemma p_limbs_val :
  val4 (W64.of_int 18446744069414583343) (W64.of_int 18446744073709551615)
       (W64.of_int 18446744073709551615) (W64.of_int 18446744073709551615) = P_K1_val.
proof. by rewrite /val4 !W64.of_uintK !W64_mod /P_K1_val /W3 /W2 /W. qed.

local lemma n_limbs_val :
  val4 (W64.of_int 13822214165235122497) (W64.of_int 13451932020343611451)
       (W64.of_int 18446744073709551614) (W64.of_int 18446744073709551615) = N_K1_val.
proof. by rewrite /val4 !W64.of_uintK !W64_mod /N_K1_val /W3 /W2 /W. qed.

local lemma bip340_match_iff (e0 rx0 s0 px0 py0 : int) (rx ry : K1.Fp.zmod) :
  0 <= rx0 => rx0 < P_K1_val =>
  0 <= s0 => s0 < N_K1_val =>
  0 <= px0 => px0 < P_K1_val =>
  0 <= py0 => py0 < P_K1_val =>
  py0 %% 2 = 0 =>
  K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) =>
  K1.ec_add
    (K1.ec_mul s0 G_K1)
    (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) =
    ECAff rx ry =>
  (k1_bip340_valid e0 rx0 s0 px0 py0 <=>
   (rx = K1.Fp.inzmod rx0 /\ K1.Fp.asint ry %% 2 = 0)).
proof.
  move=> hrx0 hrxP hs0 hsN hpx0 hpxP hpy0 hpyP hpy2 hP hR.
  rewrite /k1_bip340_valid hrx0 hrxP hs0 hsN hpx0 hpxP hpy0 hpyP hpy2 hP /=.
  have -> : K1.ec_mul (-e0) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) =
            K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
    by rewrite (k1_on_curve_mul_mod _ (-e0) hP).
  have hrx_iff : (K1.Fp.asint rx = rx0) <=> (rx = K1.Fp.inzmod rx0).
  - split => [<- | ->]; [by rewrite K1.Fp.asintK | by rewrite K1.Fp.inzmodK modz_small].
  split.
  - case=> rx' ry' [hR' [hrx' hpy']].
    have [erx ery] : rx' = rx /\ ry' = ry by move: hR'; rewrite hR => />; done.
    by move: hrx' hpy'; rewrite erx ery hrx_iff => -> ->.
  - by move=> [hrx hpy]; exists rx ry; rewrite hR hrx_iff hrx hpy.
qed.

lemma sfj_k1_verify_bip340_x86_ll :
  islossless Secp256k1_point_pub.M.sfj_k1_verify_bip340_x86.
proof.
  proc; wp.
  seq 39 : true 1%r 1%r 0%r _ (true) => //.
  - call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 8) (8 - j); first by move=> z; wp; skip; smt().
    wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by skip.
  seq 9 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by skip.
  if; last by skip.
  seq 2 : true 1%r 1%r 0%r _ (true) => //; first by call pub_point_is_valid_fn_ll; wp; skip.
  if; last by skip.
  seq 16 : true 1%r 1%r 0%r _ (true) => //.
  - call pub_verify_linear_comb_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fn_sub_inner_ll; wp; call fn_canon_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by skip.
  seq 3 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_is_zero_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by skip.
  seq 11 : true 1%r 1%r 0%r _ (true) => //.
  - call fp_eq_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp; call fp_sqr_n_pub_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if; last by skip.
  seq 24 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call fp_canon_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp; call fp_sqr_n_pub_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; call pub_modinv62_fn_ll; wp; skip => />; smt().
  by if; wp; skip.
qed.

lemma sfj_k1_verify_bip340_x86_hoare (m0 : global_mem_t) (ep0 rxp0 sp0 pp0 gtbl0 : W64.t) :
  valid_ptr32 ep0 => valid_ptr32 rxp0 => valid_ptr32 sp0 => valid_ptr64 pp0 =>
  valid_ptr_gtbl gtbl0 => valid_k1_pub_gtbl m0 gtbl0 =>
  hoare [ Secp256k1_point_pub.M.sfj_k1_verify_bip340_x86 :
    Glob.mem = m0 /\ ep = ep0 /\ rxp = rxp0 /\ sp_0 = sp0 /\ pp = pp0 /\ g_tbl = gtbl0
    ==>
    Glob.mem = m0 /\
    res = (if k1_bip340_valid (load4_val m0 ep0) (load4_val m0 rxp0) (load4_val m0 sp0)
                              (load4_val m0 pp0) (load4_val m0 (pp0 + W64.of_int 32))
           then W64.zero else W64.one)
  ].
proof.
  move=> hep hrxp hsp hpp hgtbl hktbl.
  proc.
  pose e0 := load4_val m0 ep0.
  pose rx0 := load4_val m0 rxp0.
  pose s0 := load4_val m0 sp0.
  pose px0 := load4_val m0 pp0.
  pose py0 := load4_val m0 (pp0 + W64.of_int 32).
  seq 39 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
            lt = (if rx0 < P_K1_val then W64.one else W64.zero)).
  - ecall (u256_lt_hoare arx p_lim); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           val4_arr p_lim = P_K1_val /\
           forall k, 0 <= k < j => arx.[k] = srx.[k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + seq 31 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                    val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
                    val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0).
      * seq 29 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ pp = pp0 /\
                  val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0).
        -- wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\
                      ep = ep0 /\ rxp = rxp0 /\ sp_0 = sp0 /\ pp = pp0 /\
                      (forall k, 0 <= k < j =>
                        se.[k] = loadW64 m0 (W64.to_uint (ep0 + W64.of_int (8 * k))) /\
                        srx.[k] = loadW64 m0 (W64.to_uint (rxp0 + W64.of_int (8 * k))) /\
                        ss.[k] = loadW64 m0 (W64.to_uint (sp0 + W64.of_int (8 * k))))).
           ++ by wp; skip => /> *; smt(Array4.get_setE).
           ++ wp; skip => /> *; split; [by smt() |].
              move=> /> j1 se1 srx1 ss1 hdone *.
              have he1 : val4_arr se1 = e0 by apply (load4_val_of_limbs m0 ep0 se1 hep); smt().
              have hr1 : val4_arr srx1 = rx0 by apply (load4_val_of_limbs m0 rxp0 srx1 hrxp); smt().
              have hs1 : val4_arr ss1 = s0 by apply (load4_val_of_limbs m0 sp0 ss1 hsp); smt().
              by smt().
        -- wp; while (0 <= j <= 8 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ pp = pp0 /\
                      val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
                      (forall k, 0 <= k < j => spxy.[k] = loadW64 m0 (W64.to_uint (pp0 + W64.of_int (8 * k))))).
           ++ by wp; skip => /> *; smt(Array8.get_setE).
           ++ wp; skip => /> *; split; [by smt() |].
              move=> /> j1 sp1 hdone *.
              have [hpx1 hpy1] : val4_arr (arr8_lo sp1) = px0 /\ val4_arr (arr8_hi sp1) = py0
                by apply (k1pub_load8_vals m0 pp0 sp1 hpp); smt().
              by smt().
      * wp; skip => /> &hr hse hsrx hss hpx hpy.
        have hp : val4_arr p_lim{hr}.[0 <- W64.of_int 18446744069414583343].[1 <- W64.of_int 18446744073709551615].[2 <- W64.of_int 18446744073709551615].[3 <- W64.of_int 18446744073709551615] = P_K1_val
          by rewrite /val4_arr !Array4.get_setE //= p_limbs_val.
        split; [by smt() |].
        move=> /> arx1 j1 hdone *; have harx : arx1 = srx{hr} by apply Array4.ext_eq; smt().
        by rewrite harx hsrx hp.
  wp; if; last by skip => /> &hr *; rewrite /k1_bip340_valid; smt().
  seq 9 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           0 <= rx0 < P_K1_val /\
           lt = (if s0 < N_K1_val then W64.one else W64.zero) /\
           (parity = W64.zero <=> py0 %% 2 = 0)).
  - wp; ecall (u256_lt_hoare as_ n_lim); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           0 <= rx0 < P_K1_val /\ val4_arr n_lim = N_K1_val /\
           forall k, 0 <= k < j => as_.[k] = ss.[k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + wp; skip => /> &hr hse hsrx hss hpx hpy *.
      have hrx_bd : 0 <= rx0 < P_K1_val by have := load4_val_bounds m0 rxp0; smt().
      have hn : val4_arr n_lim{hr}.[0 <- W64.of_int 13822214165235122497].[1 <- W64.of_int 13451932020343611451].[2 <- W64.of_int 18446744073709551614].[3 <- W64.of_int 18446744073709551615] = N_K1_val
        by rewrite /val4_arr !Array4.get_setE //= n_limbs_val.
      split; [by smt() |].
      move=> /> as1 j1 hdone *; have has1 : as1 = ss{hr} by apply Array4.ext_eq; smt().
      have -> : spxy{hr}.[4] = (arr8_hi spxy{hr}).[0] by rewrite /arr8_hi Array4.initiE //=.
      by rewrite has1 hss hn k1pub_and_one_zero_iff hpy.
  if; last by skip => /> &hr *; rewrite /k1_bip340_valid; smt().
  if; last by skip => /> &hr *; rewrite /k1_bip340_valid; smt().
  seq 2 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
           ok = if 0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
                   K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
                then W64.one else W64.zero).
  - ecall (pub_point_is_valid_fn_hoare pq); wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP *.
    have hs_bd : 0 <= s0 < N_K1_val by have := load4_val_bounds m0 sp0; smt().
    by rewrite /arr8_x /arr8_y /arr4_fp hpx hpy; smt().
  if; last by skip => /> &hr *; rewrite /k1_bip340_valid; smt().
  seq 16 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
            0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
            0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
            lc_acc_inv pres inf K1.Fp.one
              (K1.ec_add
                (K1.ec_mul s0 G_K1)
                (K1.ec_mul ((-e0) %% N_K1_val)
                  (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))))).
  - pose P := ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0).
    seq 10 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
              val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
              val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
              0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
              0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P /\
              0 <= val4_arr sneg_e < N_K1_val /\ val4_arr sneg_e = (-e0) %% N_K1_val).
    + seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
               val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
               0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
               0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P /\
               0 <= val4_arr ae < N_K1_val /\ val4_arr ae = e0 %% N_K1_val).
      * wp; ecall (fn_canon_hoare ae); wp.
        while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
               val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
               0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
               0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P /\
               forall k, 0 <= k < j => ae.[k] = se.[k]).
        -- by wp; skip => /> *; smt(Array4.get_setE).
        -- wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 *.
           have [hpx_bd [hpy_bd hP]] : 0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P by rewrite /P; smt().
           split; [by smt() |].
           move=> /> ae1 j1 hdone *.
           have hae1 : val4_arr ae1 = e0 by rewrite -hse; apply congr1; apply Array4.ext_eq; smt().
           by smt().
      seq 5 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
               val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
               0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
               0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P /\
               0 <= val4_arr ae < N_K1_val /\ val4_arr ae = (-e0) %% N_K1_val).
      * wp; ecall (fn_sub_inner_hoare zero4 ae); wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hae0 haeN hae_eq.
        have hze : val4_arr zero4{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero] = 0
          by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.to_uint0 /=.
        split; first by rewrite hze; smt().
        move=> /> _ ae3 hae3_0 hae3_N hae3_eq.
        by rewrite hae3_eq hze IntID.sub0r hae_eq modzNm.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\ K1.on_curve P /\
             0 <= val4_arr ae < N_K1_val /\ val4_arr ae = (-e0) %% N_K1_val /\
             forall k, 0 <= k < j => sneg_e.[k] = ae.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hae0 haeN hae_eq.
        split; [by smt() |].
        move=> /> j2 sn1 hdone2 *.
        have hsn : val4_arr sn1 = val4_arr ae{hr} by apply congr1; apply Array4.ext_eq; smt().
        by rewrite hsn hae_eq; smt().
    + exists* res_buf, ss, sneg_e, spxy; elim* => rb_0 ss_0 sn_0 sp_0.
      ecall (pub_verify_linear_comb_fn_hoare m0 rb_0 ss_0 sn_0 sp_0 gtbl0); wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hsn0 hsnN hsn_eq.
      have hP' : K1.on_curve (ECAff (arr8_x sp_0) (arr8_y sp_0))
        by rewrite /arr8_x /arr8_y /arr4_fp hpx hpy; exact hP.
      split; first by rewrite hss hs0 hsN K1_a_eq0 K1_b_eq7 mul0r addr0 -K1_on_curve_iff hP'.
      move=> _ _ _ _ _ [pres1 inf1] /= hacc.
      rewrite /arr8_x /arr8_y /arr4_fp hpx hpy in hacc.
      by rewrite -hss -hsn_eq; exact hacc.
  if; last first.
  - skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hacc hinf_ne.
    rewrite /lc_acc_inv in hacc; have [hinfc [hinf_eq _]] := hacc.
    have hinf1 : inf{hr} = W64.one by smt().
    have hR : K1.ec_add (K1.ec_mul s0 G_K1)
                        (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) = K1.ECInf
      by exact (hinf_eq hinf1).
    have hP' : K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
      by rewrite K1_on_curve_iff; move: hP; rewrite K1_a_eq0 K1_b_eq7 mul0r addr0.
    have hnot_ex : !(exists rx ry,
      K1.ec_add (K1.ec_mul s0 G_K1) (K1.ec_mul (-e0) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) = ECAff rx ry /\
      K1.Fp.asint rx = rx0 /\ K1.Fp.asint ry %% 2 = 0).
    + apply/negP; case=> rx' ry' [hR' _].
      by move: hR'; rewrite -(k1_on_curve_mul_mod (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) (-e0) hP') hR.
    by rewrite /k1_bip340_valid hnot_ex.
  seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
           0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
           inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
           sz_fp = arr12_hi pres /\ hz <> W64.zero /\
           k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
             K1.ec_add
               (K1.ec_mul s0 G_K1)
               (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)))).
  - ecall (fp_is_zero_fp_hoare az); wp.
    while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
           val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
           val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
           0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
           0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
           inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
           k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
             K1.ec_add
               (K1.ec_mul s0 G_K1)
               (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
           forall k, 0 <= k < j => az.[k] = pres.[8 + k] /\ sz_fp.[k] = az.[k]).
    + by wp; skip => /> *; smt(Array4.get_setE).
    + wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hacc *.
      have h01 : (W64.zero = W64.one) = false by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint1.
      move: hacc; rewrite /lc_acc_inv h01 /= => /> hznz hjac.
      rewrite k1_jac_zg_one in hjac.
      split; [by smt() |].
      move=> /> az1 j1 sz1 hdone *.
      have heq1 : az1 = arr12_hi pres{hr} by apply Array4.ext_eq => k hk; rewrite /arr12_hi Array4.initiE //=; smt().
      have heq2 : sz1 = arr12_hi pres{hr} by apply Array4.ext_eq => k hk; rewrite /arr12_hi Array4.initiE //=; smt().
      have hnz1 : arr4_fp az1 <> K1.Fp.zero by rewrite heq1; exact hznz.
      by smt().
  if; last by conseq (_ : false ==> _) => //; smt().
  seq 11 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
            0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
            0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
            inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
            sz_fp = arr12_hi pres /\
            k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
              K1.ec_add
                (K1.ec_mul s0 G_K1)
                (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
            (diff = W64.zero <=>
              arr12_x pres / (arr12_z pres * arr12_z pres) = K1.Fp.inzmod rx0)).
  - exists* pres; elim* => pres_0.
    seq 5 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             sz_fp = arr12_hi pres_0 /\
             arr4_fp p_out = arr12_z pres_0 * arr12_z pres_0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)))).
    + wp; ecall (fp_sqr_n_pub_1_fp_hoare p_out); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             sz_fp = arr12_hi pres_0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             forall k, 0 <= k < j => stmp.[k] = sz_fp.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz _ hjac *.
        split; [by smt() |].
        move=> /> j1 st1 hdone *.
        have hst1 : st1 = arr12_hi pres_0 by apply Array4.ext_eq; smt().
        have hst1_fp : arr4_fp st1 * arr4_fp st1 = arr12_z pres_0 * arr12_z pres_0 by rewrite hst1 /arr12_z.
        by smt().
    seq 3 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             sz_fp = arr12_hi pres_0 /\
             arr4_fp stmp = K1.Fp.inzmod rx0 * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)))).
    + wp; ecall (fp_mul_pub_fn_fp_hoare p_out srx); wp.
      skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hpout hjac st3 hmul2.
      by rewrite hmul2 hpout /arr4_fp hsrx mulrC.
    + ecall (fp_eq_fp_hoare az2 b); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             sz_fp = arr12_hi pres_0 /\
             arr4_fp stmp = K1.Fp.inzmod rx0 * (arr12_z pres_0 * arr12_z pres_0) /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             forall k, 0 <= k < j => az2.[k] = stmp.[k] /\ b.[k] = pres_0.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hstmp hjac.
        split; [by smt() |].
        move=> /> az2_1 b1 j2 hdone2 *.
        have haz : az2_1 = stmp{hr} by apply Array4.ext_eq; smt().
        have hb1 : b1 = arr12_lo pres_0 by apply Array4.ext_eq => k hk; rewrite /arr12_lo Array4.initiE //=; smt().
        have heq_iff : (arr4_fp az2_1 = arr4_fp b1) <=> (arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0)
          by rewrite haz hb1 hstmp /arr12_x k1pub_jac_x_eq_iff.
        by smt().
  if; last first.
  - skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hjac hiff hdiff_ne.
    have hP' : K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
      by rewrite K1_on_curve_iff; move: hP; rewrite K1_a_eq0 K1_b_eq7 mul0r addr0.
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have hk : !k1_bip340_valid e0 rx0 s0 px0 py0.
    + rewrite (bip340_match_iff e0 rx0 s0 px0 py0 _ _ hrx0 hrxP hs0 hsN hpx0 hpxP hpy0 hpyP hpy2 hP' hR).
      by clear -hiff hdiff_ne; smt().
    by rewrite hk.
  seq 24 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
            val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
            val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
            0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
            0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
            K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
            inf = W64.zero /\ arr12_z pres <> K1.Fp.zero /\
            arr12_x pres / (arr12_z pres * arr12_z pres) = K1.Fp.inzmod rx0 /\
            k1_jac_to_pt (arr12_x pres) (arr12_y pres) (arr12_z pres) =
              K1.ec_add
                (K1.ec_mul s0 G_K1)
                (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
            (parity = W64.zero <=>
              K1.Fp.asint (arr12_y pres / (arr12_z pres * arr12_z pres * arr12_z pres)) %% 2 = 0)).
  - exists* pres; elim* => pres_0.
    seq 5 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             arr4_fp sz_inv = inv (arr12_z pres_0)).
    + wp; ecall (k1pub_modinv62_p_hoare sz_inv sz_fp); wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hjac hiff zi h0 hP' h0z hnz.
      have hz_mod : val4_arr (arr12_hi pres_0) %% P_K1_val <> 0.
      * apply/negP => hm0; apply hznz.
        by rewrite /arr12_z /arr4_fp -k1_inzmod0; apply k1_inzmod_mod_eq; rewrite hm0 mod0z.
      have hinv := hnz hz_mod.
      by rewrite {1}/arr4_fp (k1pub_fp_inv_from_mod (arr12_hi pres_0) (val4_arr zi) _ hinv) //.
    seq 8 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             arr4_fp sz2 = inv (arr12_z pres_0) * inv (arr12_z pres_0) * inv (arr12_z pres_0)).
    + seq 5 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
               val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
               0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
               0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
               K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
               inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
               arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
               k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
                 K1.ec_add
                   (K1.ec_mul s0 G_K1)
                   (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
               arr4_fp sz_inv = inv (arr12_z pres_0) /\
               arr4_fp p_out = inv (arr12_z pres_0) * inv (arr12_z pres_0)).
      * wp; ecall (fp_sqr_n_pub_1_fp_hoare p_out); wp.
        while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
               val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
               val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
               0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
               0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
               K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
               inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
               arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
               k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
                 K1.ec_add
                   (K1.ec_mul s0 G_K1)
                   (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
               arr4_fp sz_inv = inv (arr12_z pres_0) /\
               forall k, 0 <= k < j => sz2.[k] = sz_inv.[k]).
        -- by wp; skip => /> *; smt(Array4.get_setE).
        -- wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hzinv.
           split; [by smt() |].
           move=> /> j1 sz2_1 hdone *; have hsz2 : sz2_1 = sz_inv{hr} by apply Array4.ext_eq; smt().
           by smt().
      * wp; ecall (fp_mul_pub_fn_fp_hoare p_out sz_inv); wp.
        skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hzinv hpout sz2_3 hmul.
        by rewrite hmul hpout hzinv.
    seq 6 : (Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             arr4_fp stmp = arr12_y pres_0 / (arr12_z pres_0 * arr12_z pres_0 * arr12_z pres_0)).
    + wp; ecall (fp_mul_pub_fn_fp_hoare p_out sz2); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             arr4_fp sz2 = inv (arr12_z pres_0) * inv (arr12_z pres_0) * inv (arr12_z pres_0) /\
             forall k, 0 <= k < j => stmp.[k] = pres_0.[4 + k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hsz2.
        split; [by smt() |].
        move=> /> j1 st1 hdone *.
        have hst1 : st1 = arr12_mid pres_0 by apply Array4.ext_eq => k hk; rewrite /arr12_mid Array4.initiE //=; smt().
        have hmul_eq : arr4_fp st1 * arr4_fp sz2{hr} = arr12_y pres_0 / (arr12_z pres_0 * arr12_z pres_0 * arr12_z pres_0)
          by rewrite hst1 -/arr12_y hsz2; field; clear -hznz; smt(@K1.Fp).
        by smt().
    + wp; ecall (fp_canon_hoare ay); wp.
      while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
             val4_arr se = e0 /\ val4_arr srx = rx0 /\ val4_arr ss = s0 /\
             val4_arr (arr8_lo spxy) = px0 /\ val4_arr (arr8_hi spxy) = py0 /\
             0 <= rx0 < P_K1_val /\ 0 <= s0 < N_K1_val /\ py0 %% 2 = 0 /\
             0 <= px0 < P_K1_val /\ 0 <= py0 < P_K1_val /\
             K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0)) /\
             inf = W64.zero /\ pres = pres_0 /\ arr12_z pres_0 <> K1.Fp.zero /\
             arr12_x pres_0 / (arr12_z pres_0 * arr12_z pres_0) = K1.Fp.inzmod rx0 /\
             k1_jac_to_pt (arr12_x pres_0) (arr12_y pres_0) (arr12_z pres_0) =
               K1.ec_add
                 (K1.ec_mul s0 G_K1)
                 (K1.ec_mul ((-e0) %% N_K1_val) (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))) /\
             arr4_fp stmp = arr12_y pres_0 / (arr12_z pres_0 * arr12_z pres_0 * arr12_z pres_0) /\
             forall k, 0 <= k < j => ay.[k] = stmp.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hstmp.
        split; [by smt() |].
        move=> /> ay1 j1 hdone *; have hay1 : ay1 = stmp{hr} by apply Array4.ext_eq; smt().
        have hstmp_asint : val4_arr ay1 %% P_K1_val = K1.Fp.asint (arr12_y pres_0 / (arr12_z pres_0 * arr12_z pres_0 * arr12_z pres_0))
          by rewrite hay1 -hstmp /arr4_fp K1.Fp.inzmodK.
        by rewrite k1pub_and_one_zero_iff; smt().
  if.
  - wp; skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hiff *.
    have hP' : K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
      by rewrite K1_on_curve_iff; move: hP; rewrite K1_a_eq0 K1_b_eq7 mul0r addr0.
    have hry2 : K1.Fp.asint (arr12_y pres{hr} / (arr12_z pres{hr} * arr12_z pres{hr} * arr12_z pres{hr})) %% 2 = 0 by clear -hiff; smt().
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have -> : k1_bip340_valid e0 rx0 s0 px0 py0; last done.
    by rewrite (bip340_match_iff e0 rx0 s0 px0 py0 _ _ hrx0 hrxP hs0 hsN hpx0 hpxP hpy0 hpyP hpy2 hP' hR) hrx_eq hry2.
  - skip => /> &hr hse hsrx hss hpx hpy hrx0 hrxP hs0 hsN hpy2 hpx0 hpxP hpy0 hpyP hP hznz hrx_eq hjac hiff hpar_ne.
    have hP' : K1.on_curve (ECAff (K1.Fp.inzmod px0) (K1.Fp.inzmod py0))
      by rewrite K1_on_curve_iff; move: hP; rewrite K1_a_eq0 K1_b_eq7 mul0r addr0.
    move: hjac; rewrite /k1_jac_to_pt hznz /= => /eq_sym hR.
    have hk : !k1_bip340_valid e0 rx0 s0 px0 py0.
    + rewrite (bip340_match_iff e0 rx0 s0 px0 py0 _ _ hrx0 hrxP hs0 hsN hpx0 hpxP hpy0 hpyP hpy2 hP' hR).
      by clear -hiff hpar_ne; smt().
    by rewrite hk.
qed.

lemma sfj_k1_verify_bip340_x86_spec (m0 : global_mem_t) (ep0 rxp0 sp0 pp0 gtbl0 : W64.t) :
  valid_ptr32 ep0 => valid_ptr32 rxp0 => valid_ptr32 sp0 => valid_ptr64 pp0 =>
  valid_ptr_gtbl gtbl0 => valid_k1_pub_gtbl m0 gtbl0 =>
  phoare [ Secp256k1_point_pub.M.sfj_k1_verify_bip340_x86 :
    Glob.mem = m0 /\ ep = ep0 /\ rxp = rxp0 /\ sp_0 = sp0 /\ pp = pp0 /\ g_tbl = gtbl0
    ==>
    Glob.mem = m0 /\
    res = (if k1_bip340_valid (load4_val m0 ep0) (load4_val m0 rxp0) (load4_val m0 sp0)
                              (load4_val m0 pp0) (load4_val m0 (pp0 + W64.of_int 32))
           then W64.zero else W64.one)
  ] = 1%r.
proof.
  move=> hep hrxp hsp hpp hgtbl hktbl.
  by conseq sfj_k1_verify_bip340_x86_ll (sfj_k1_verify_bip340_x86_hoare m0 ep0 rxp0 sp0 pp0 gtbl0 hep hrxp hsp hpp hgtbl hktbl).
qed.

end section K1PubM3b1b.

section K1PubM3b2.

local lemma p_limbs_val :
  val4 (W64.of_int 18446744069414583343) (W64.of_int 18446744073709551615)
       (W64.of_int 18446744073709551615) (W64.of_int 18446744073709551615) = P_K1_val.
proof. by rewrite /val4 !W64.of_uintK !W64_mod /P_K1_val /W3 /W2 /W. qed.

local lemma P_K1_val_pos : 0 < P_K1_val.
proof. by rewrite /P_K1_val. qed.

local lemma P_K1_val_odd : P_K1_val %% 2 = 1.
proof.
  have := P_K1_val_mod4; smt().
qed.

local lemma mp_mod_base (a e p : int) :
  0 < p => 0 <= e => mp (a %% p) e p = mp a e p.
proof.
  move=> hp he; rewrite !mp_def.
  move: he; elim/natind: e => [n hn0 hn | n hn ih _].
  - have -> : n = 0 by smt().
    by rewrite !expr0.
  - by rewrite !exprS // modzMml -modzMmr ih // modzMmr.
qed.

local lemma fp_sqr_n_pub_mp_hoare (ap0 : W64.t Array4.t) (k : int) :
  hoare [ Secp256k1_point_pub.M.fp_sqr_n_pub :
    0 < k /\ k < 1000 /\ ap = ap0 /\ n = W64.of_int k ==>
    0 <= val4_arr res < W4 /\
    val4_arr res %% P_K1_val = mp (val4_arr ap0) (p2 k) P_K1_val
  ].
proof.
  have : (0 < k /\ k < 1000) \/ !(0 < k /\ k < 1000) by smt().
  case=> [[hk0 hk1] | hbad].
  - by conseq (fp_sqr_n_pub_mp_spec ap0 k hk0 hk1).
  - by conseq (_ : false ==> _) => // &hr [#]; smt().
qed.

local lemma mp_step_sqr (r e k : int) (u w : W64.t Array4.t) :
  0 <= e => 0 <= k =>
  val4_arr u %% P_K1_val = mp r e P_K1_val =>
  val4_arr w %% P_K1_val = mp (val4_arr u) (p2 k) P_K1_val =>
  val4_arr w %% P_K1_val = mp r (e * p2 k) P_K1_val.
proof.
  move=> he hk hequ heqw.
  have hp2 : 0 <= p2 k by apply ltzW; exact (p2_ge0 k hk).
  by rewrite heqw -(mp_mod_base (val4_arr u) (p2 k) P_K1_val P_K1_val_pos hp2) hequ
             (mp_pow2 r e k P_K1_val P_K1_val_pos he hk).
qed.

local lemma mp_step_mul (r e1 e2 : int) (u v w : W64.t Array4.t) :
  0 <= e1 => 0 <= e2 =>
  val4_arr u %% P_K1_val = mp r e1 P_K1_val =>
  val4_arr v %% P_K1_val = mp r e2 P_K1_val =>
  val4_arr w %% P_K1_val = (val4_arr u * val4_arr v) %% P_K1_val =>
  val4_arr w %% P_K1_val = mp r (e1 + e2) P_K1_val.
proof.
  move=> he1 he2 hequ heqv heqw.
  by rewrite heqw -modzMml -modzMmr hequ heqv (mp_mul r e1 e2 P_K1_val P_K1_val_pos he1 he2).
qed.

local lemma exp_ones_mul_add (a b : int) :
  0 <= a => 0 <= b =>
  (p2 a - 1) * p2 b + (p2 b - 1) = p2 (a + b) - 1.
proof. by move=> ha hb; rewrite p2_mul //; ring. qed.

local lemma exp_246_eq :
  (p2 223 - 1) * p2 23 + (p2 22 - 1) = p2 246 - p2 22 - 1.
proof.
  have h246 : p2 223 * p2 23 = p2 246 by rewrite -(p2_mul 223 23).
  have h23m : p2 23 = 2 * p2 22 by rewrite (_ : 23 = 1 + 22) // p2_mul // (_ : p2 1 = 2) // /p2 expr1.
  by clear -h246 h23m; smt().
qed.

local lemma hk246_ge0 : 0 <= p2 246 - p2 22 - 1.
proof.
  have -> : p2 246 = p2 224 * p2 22 by rewrite -(p2_mul 224 22).
  have h224 : 2 <= p2 224.
  - have -> : p2 224 = p2 1 * p2 223 by rewrite -(p2_mul 1 223).
    have -> : p2 1 = 2 by rewrite /p2 expr1.
    have := p2_ge0 223 _; smt().
  have := p2_ge0 22 _; smt().
qed.

local lemma exp_252_eq :
  (p2 246 - p2 22 - 1) * p2 6 + 3 = p2 252 - p2 28 - 61.
proof.
  have h252 : p2 246 * p2 6 = p2 252 by rewrite -(p2_mul 246 6).
  have h28 : p2 22 * p2 6 = p2 28 by rewrite -(p2_mul 22 6).
  have h2_6 : p2 6 = 64 by rewrite /p2 (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
  by clear -h252 h28 h2_6; smt().
qed.

local lemma hk252_ge0 : 0 <= p2 252 - p2 28 - 61.
proof.
  have h252 : p2 252 = p2 224 * p2 28 by rewrite -(p2_mul 224 28).
  have h224 : 2 <= p2 224.
  - have -> : p2 224 = p2 1 * p2 223 by rewrite -(p2_mul 1 223).
    have -> : p2 1 = 2 by rewrite /p2 expr1.
    have := p2_ge0 223 _; smt().
  have h28 : 64 <= p2 28.
  - have -> : p2 28 = p2 6 * p2 22 by rewrite -(p2_mul 6 22).
    have -> : p2 6 = 64 by rewrite /p2 (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
    have := p2_ge0 22 _; smt().
  by clear -h252 h224 h28; smt().
qed.

local lemma exp_sqrt_eq :
  (p2 252 - p2 28 - 61) * p2 2 = (P_K1_val + 1) %/ 4.
proof.
  have hsqrt : (P_K1_val + 1) %/ 4 = p2 254 - p2 30 - 244 by rewrite -P_K1_eq_val P_K1_sqrt_exp -!p2_def.
  have h254 : p2 254 = 4 * p2 252 by rewrite (_ : 254 = 2 + 252) // p2_mul // (_ : p2 2 = 4) // /p2 pow2_2.
  have h30  : p2 30  = 4 * p2 28  by rewrite (_ : 30  = 2 + 28)  // p2_mul // (_ : p2 2 = 4) // /p2 pow2_2.
  have hp2_2 : p2 2 = 4 by rewrite /p2 pow2_2.
  by rewrite hsqrt h254 h30 hp2_2; ring.
qed.

local lemma k1_decompress_qr_iff (x0 : int) :
  0 <= x0 < P_K1_val =>
  (k1_decompress_has_point x0 <=>
   exists y, (y * y) %% P_K1_val = (x0 * x0 * x0 + 7) %% P_K1_val).
proof.
  move=> [hx0 hxP].
  rewrite /k1_decompress_has_point hx0 hxP /=.
  have hx : x0 %% P_K1_val = x0 by rewrite modz_small //; smt().
  split => [[y hy] | [y hy]].
  - exists (K1.Fp.asint y).
    move: hy; rewrite K1_a_eq0 K1_b_eq7 mul0r addr0 -!K1.Fp.inzmodM -!K1.Fp.inzmodD => /(congr1 K1.Fp.asint).
    by rewrite K1.Fp.mulE !K1.Fp.inzmodK hx.
  - exists (K1.Fp.inzmod y).
    rewrite K1_a_eq0 K1_b_eq7 mul0r addr0 -!K1.Fp.inzmodM -!K1.Fp.inzmodD; apply K1.Fp.asint_inj.
    by rewrite !K1.Fp.inzmodK hx; exact hy.
qed.

lemma sfj_k1_pub_decompress_x86_ll :
  islossless Secp256k1_point_pub.M.sfj_k1_pub_decompress_x86.
proof.
  proc; wp.
  seq 26 : true 1%r 1%r 0%r _ (true) => //.
  - call u256_lt_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  if.
  - wp; while (0 <= j <= 8) (8 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  seq 19 : true 1%r 1%r 0%r _ (true) => //.
  - while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_canon_ll; call fp_add_lazy_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_mul_pub_fn_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_sqr_n_pub_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  do 2! (seq 8 : true 1%r 1%r 0%r _ (true) => //;
         first by wp; while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_mul_pub_fn_ll; wp;
         while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_sqr_n_pub_ll; wp; skip => />; smt()).
  do 2! (seq 6 : true 1%r 1%r 0%r _ (true) => //;
         first by call fp_mul_pub_fn_ll; wp;
         while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_sqr_n_pub_ll; wp; skip => />; smt()).
  do 4! (seq 8 : true 1%r 1%r 0%r _ (true) => //;
         first by wp; while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_mul_pub_fn_ll; wp;
         while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_sqr_n_pub_ll; wp; skip => />; smt()).
  do 5! (seq 6 : true 1%r 1%r 0%r _ (true) => //;
         first by call fp_mul_pub_fn_ll; wp;
         while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |];
         wp; call fp_sqr_n_pub_ll; wp; skip => />; smt()).
  seq 13 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call fp_eq_ll; wp.
    while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |].
    wp; call fp_sqr_n_pub_ll; wp.
    while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |].
    wp; call fp_canon_ll; wp.
    while (0 <= j <= 4) (4 - j); [by move=> z; wp; skip; smt() |].
    wp; call fp_sqr_n_pub_ll; wp; skip => />; smt().
  if.
  - wp; while (0 <= j <= 8) (8 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
  - wp; while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    wp; call fp_cneg_canon_ll; wp.
    while (0 <= j <= 4) (4 - j); first by move=> z; wp; skip; smt().
    by wp; skip => />; smt().
qed.

lemma sfj_k1_pub_decompress_x86_hoare (m0 : global_mem_t) (outp0 xp0 y_odd0 : W64.t) :
  valid_ptr64 outp0 => valid_ptr32 xp0 =>
  hoare [ Secp256k1_point_pub.M.sfj_k1_pub_decompress_x86 :
    Glob.mem = m0 /\ outp = outp0 /\ xp = xp0 /\ y_odd = y_odd0
    ==>
    let x0 = load4_val m0 xp0 in
    (res = W64.zero <=> k1_decompress_has_point x0) /\
    (res = W64.zero \/ res = W64.one) /\
    (res = W64.zero =>
      load4_val Glob.mem outp0 = x0 /\
      0 <= load4_val Glob.mem (outp0 + W64.of_int 32) < P_K1_val /\
      K1.on_curve (ECAff (K1.Fp.inzmod (load4_val Glob.mem outp0))
                         (K1.Fp.inzmod (load4_val Glob.mem (outp0 + W64.of_int 32)))) /\
      load4_val Glob.mem (outp0 + W64.of_int 32) %% 2 = W64.to_uint y_odd0 %% 2) /\
    (res = W64.one =>
      load4_val Glob.mem outp0 = 0 /\
      load4_val Glob.mem (outp0 + W64.of_int 32) = 0) /\
    (forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 64) => Glob.mem.[j] = m0.[j])
  ].
proof.
  move=> houtp hxp.
  proc.
  pose x0 := load4_val m0 xp0.
  pose rhs := (x0 * x0 * x0 + 7) %% P_K1_val.
  seq 26 : (Glob.mem = m0 /\ s_outp = outp0 /\ outp = outp0 /\ s_yodd = y_odd0 /\
            val4_arr s_x = x0 /\
            lt = (if x0 < P_K1_val then W64.one else W64.zero)).
  - seq 21 : (Glob.mem = m0 /\ s_outp = outp0 /\ outp = outp0 /\ s_yodd = y_odd0 /\
              val4_arr x_in = x0 /\ val4_arr s_x = x0).
    + wp; while (0 <= j <= 4 /\ Glob.mem = m0 /\ s_outp = outp0 /\ outp = outp0 /\
                 xp = xp0 /\ s_yodd = y_odd0 /\
                 forall k, 0 <= k < j =>
                   x_in.[k] = loadW64 m0 (W64.to_uint (xp0 + W64.of_int (8 * k))) /\
                   s_x.[k] = x_in.[k]).
      * by wp; skip => /> *; smt(Array4.get_setE).
      * wp; skip => />; split; [by smt() |].
        move=> /> j1 sx1 xin1 hdone *.
        have hxin : val4_arr xin1 = x0 by apply (load4_val_of_limbs m0 xp0 xin1 hxp); smt().
        have hsx : sx1 = xin1 by apply Array4.ext_eq; smt().
        by rewrite hsx hxin.
    + wp; ecall (u256_lt_hoare x_in p_lim); wp; skip => /> &hr hxin hsx.
      have hp : val4_arr p_lim{hr}.[0 <- W64.of_int 18446744069414583343].[1 <- W64.of_int 18446744073709551615].[2 <- W64.of_int 18446744073709551615].[3 <- W64.of_int 18446744073709551615] = P_K1_val
        by rewrite /val4_arr !Array4.get_setE //= p_limbs_val.
      by rewrite hxin hp.
  if.
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondt 10; [by wp; skip => /> |]; rcondt 12; [by wp; skip => /> |];
    rcondt 14; [by wp; skip => /> |]; rcondt 16; [by wp; skip => /> |];
    rcondf 18; [by wp; skip => /> |].
    wp; skip => /> &hr hsx hlt.
    have [hz0 [hz1 hframe]] := k1pub_store8_zero_spec m0 outp0 houtp.
    move: hz0 hz1 hframe; rewrite !W64.addr0_s /= => hz0 hz1 hframe.
    have hx_ge : !(x0 < P_K1_val) by move: hlt; case (x0 < P_K1_val) => //; rewrite W64_one_neq_zero.
    split; first by clear -hx_ge; rewrite !W64_one_neq_zero; smt().
    split; first by move=> hc; move: hc; rewrite W64_one_neq_zero.
    split; first by split; [exact hz0 | exact hz1].
    exact hframe.
  have : x0 < P_K1_val \/ !(x0 < P_K1_val) by smt().
  case=> [hx_lt | hx_ge]; last first.
  - by conseq (_ : false ==> _) => // &hr [#] _ _ _ _ _ -> /=; rewrite hx_ge.
  have hx_bd : 0 <= x0 < P_K1_val by have := load4_val_bounds m0 xp0; smt().
  (* 5506..5537: rhs = x0^3 + 7 mod p *)
  seq 19 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
            0 <= rhs < P_K1_val /\
            val4_arr s_rhs = rhs /\
            val4_arr s_rhs %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val /\
            val4_arr pcur %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val).
  - seq 5 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             val4_arr pcur %% P_K1_val = (x0 * x0) %% P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 1); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx _ res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      by rewrite heq0 hsx /p2 expr1 mp_def expr2.
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             val4_arr pcur %% P_K1_val = (x0 * x0 * x0) %% P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      by rewrite heq0 hsx -modzMml hcur modzMml.
    seq 7 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             val4_arr a %% P_K1_val = rhs).
    + ecall (fp_add_lazy_fp_hoare a seven); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hcur res0 heq0; rewrite !array4_copy_eq in heq0.
      have h7 : val4_arr seven{hr}.[0 <- W64.of_int 7].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero] = 7
        by rewrite /val4_arr /val4 !Array4.get_setE //= k1pub_w64_to_uint_small /W // !W64.to_uint0.
      have hval : K1.Fp.asint (arr4_fp res0) = K1.Fp.asint (K1.Fp.inzmod (val4_arr pcur{hr} + 7)).
      * by rewrite heq0 /arr4_fp h7 -K1.Fp.inzmodD.
      move: hval; rewrite /arr4_fp !K1.Fp.inzmodK => ->.
      by rewrite -modzDml hcur modzDml /rhs.
    seq 1 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr a = rhs).
    + ecall (fp_canon_hoare a); skip => /> &hr hsx ha res0 hr0 hrP heq0.
      by rewrite heq0 ha /=; rewrite -ha -heq0 hr0 hrP.
    + rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
      rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
      rcondf 14; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP ha.
      have -> : s_rhs{hr}.[0 <- a{hr}.[0]].[1 <- a{hr}.[1]].[2 <- a{hr}.[2]].[3 <- a{hr}.[3]] = a{hr} by apply array4_copy_eq.
      have -> : pcur{hr}.[0 <- a{hr}.[0]].[1 <- a{hr}.[1]].[2 <- a{hr}.[2]].[3 <- a{hr}.[3]] = a{hr} by apply array4_copy_eq.
      by rewrite ha /p2 expr1 /= mp_def expr1 modz_small.
  (* 5538..5551: s_v2 = rhs^(2^2 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_rhs %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_rhs %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 1 - 1) * p2 1) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 1).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hsrhs_mp hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 1 - 1) 1 pcur{hr} res0 (p2_sub1_ge0 1 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_rhs %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hsrhs_mp hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 1 - 1) * p2 1 by have := p2_sub1_ge0 1 _; have := p2_ge0 1 _; smt().
      by rewrite -(exp_ones_mul_add 1 1) //; apply (mp_step_mul rhs _ (p2 1 - 1) pcur{hr} s_rhs{hr} res0 hge (p2_sub1_ge0 1 _) hcur hsrhs_mp heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5552..5565: s_v3 = rhs^(2^3 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_rhs %% P_K1_val = mp rhs (p2 1 - 1) P_K1_val /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 2 - 1) * p2 1) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 1).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hsrhs_mp hv2 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 2 - 1) 1 pcur{hr} res0 (p2_sub1_ge0 2 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hsrhs_mp hv2 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 2 - 1) * p2 1 by have := p2_sub1_ge0 2 _; have := p2_ge0 1 _; smt().
      by rewrite -(exp_ones_mul_add 2 1) //; apply (mp_step_mul rhs _ (p2 1 - 1) pcur{hr} s_rhs{hr} res0 hge (p2_sub1_ge0 1 _) hcur hsrhs_mp heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5566..5574: rhs^(2^6 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 6 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 3 - 1) * p2 3) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 3).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 3 - 1) 3 pcur{hr} res0 (p2_sub1_ge0 3 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 3 - 1) * p2 3 by have := p2_sub1_ge0 3 _; have := p2_ge0 3 _; smt().
      by rewrite -(exp_ones_mul_add 3 3) //; apply (mp_step_mul rhs _ (p2 3 - 1) pcur{hr} s_v3{hr} res0 hge (p2_sub1_ge0 3 _) hcur hv3 heq0).
  (* 5575..5583: rhs^(2^9 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 9 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 6 - 1) * p2 3) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 3).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 6 - 1) 3 pcur{hr} res0 (p2_sub1_ge0 6 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 6 - 1) * p2 3 by have := p2_sub1_ge0 6 _; have := p2_ge0 3 _; smt().
      by rewrite -(exp_ones_mul_add 6 3) //; apply (mp_step_mul rhs _ (p2 3 - 1) pcur{hr} s_v3{hr} res0 hge (p2_sub1_ge0 3 _) hcur hv3 heq0).
  (* 5584..5597: s_tmp = rhs^(2^11 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_tmp %% P_K1_val = mp rhs (p2 11 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 11 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 9 - 1) * p2 2) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 2).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 9 - 1) 2 pcur{hr} res0 (p2_sub1_ge0 9 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 11 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 9 - 1) * p2 2 by have := p2_sub1_ge0 9 _; have := p2_ge0 2 _; smt().
      by rewrite -(exp_ones_mul_add 9 2) //; apply (mp_step_mul rhs _ (p2 2 - 1) pcur{hr} s_v2{hr} res0 hge (p2_sub1_ge0 2 _) hcur hv2 heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5598..5611: s_v22 = rhs^(2^22 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_tmp %% P_K1_val = mp rhs (p2 11 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 11 - 1) * p2 11) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 11).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 htmp hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 11 - 1) 11 pcur{hr} res0 (p2_sub1_ge0 11 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 htmp hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 11 - 1) * p2 11 by have := p2_sub1_ge0 11 _; have := p2_ge0 11 _; smt().
      by rewrite -(exp_ones_mul_add 11 11) //; apply (mp_step_mul rhs _ (p2 11 - 1) pcur{hr} s_tmp{hr} res0 hge (p2_sub1_ge0 11 _) hcur htmp heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5612..5625: s_v44 = rhs^(2^44 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 22 - 1) * p2 22) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 22).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 22 - 1) 22 pcur{hr} res0 (p2_sub1_ge0 22 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 22 - 1) * p2 22 by have := p2_sub1_ge0 22 _; have := p2_ge0 22 _; smt().
      by rewrite -(exp_ones_mul_add 22 22) //; apply (mp_step_mul rhs _ (p2 22 - 1) pcur{hr} s_v22{hr} res0 hge (p2_sub1_ge0 22 _) hcur hv22 heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5626..5639: s_tmp = rhs^(2^88 - 1) *)
  seq 8 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
           val4_arr s_tmp %% P_K1_val = mp rhs (p2 88 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 88 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 44 - 1) * p2 44) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 44).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 44 - 1) 44 pcur{hr} res0 (p2_sub1_ge0 44 _) _ hcur heq0).
    seq 4 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs (p2 88 - 1) P_K1_val).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 44 - 1) * p2 44 by have := p2_sub1_ge0 44 _; have := p2_ge0 44 _; smt().
      by rewrite -(exp_ones_mul_add 44 44) //; apply (mp_step_mul rhs _ (p2 44 - 1) pcur{hr} s_v44{hr} res0 hge (p2_sub1_ge0 44 _) hcur hv44 heq0).
    + rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      by wp; skip => /> &hr *; rewrite !array4_copy_eq.
  (* 5640..5648: rhs^(2^176 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 176 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
             val4_arr s_tmp %% P_K1_val = mp rhs (p2 88 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 88 - 1) * p2 88) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 88).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 htmp hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 88 - 1) 88 pcur{hr} res0 (p2_sub1_ge0 88 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 htmp hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 88 - 1) * p2 88 by have := p2_sub1_ge0 88 _; have := p2_ge0 88 _; smt().
      by rewrite -(exp_ones_mul_add 88 88) //; apply (mp_step_mul rhs _ (p2 88 - 1) pcur{hr} s_tmp{hr} res0 hge (p2_sub1_ge0 88 _) hcur htmp heq0).
  (* 5649..5657: rhs^(2^220 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 220 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr s_v44 %% P_K1_val = mp rhs (p2 44 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 176 - 1) * p2 44) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 44).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 176 - 1) 44 pcur{hr} res0 (p2_sub1_ge0 176 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hv44 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 176 - 1) * p2 44 by have := p2_sub1_ge0 176 _; have := p2_ge0 44 _; smt().
      by rewrite -(exp_ones_mul_add 176 44) //; apply (mp_step_mul rhs _ (p2 44 - 1) pcur{hr} s_v44{hr} res0 hge (p2_sub1_ge0 44 _) hcur hv44 heq0).
  (* 5658..5666: rhs^(2^223 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 223 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v3 %% P_K1_val = mp rhs (p2 3 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 220 - 1) * p2 3) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 3).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 220 - 1) 3 pcur{hr} res0 (p2_sub1_ge0 220 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv3 hv22 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 220 - 1) * p2 3 by have := p2_sub1_ge0 220 _; have := p2_ge0 3 _; smt().
      by rewrite -(exp_ones_mul_add 220 3) //; apply (mp_step_mul rhs _ (p2 3 - 1) pcur{hr} s_v3{hr} res0 hge (p2_sub1_ge0 3 _) hcur hv3 heq0).
  (* 5667..5675: rhs^(2^246 - 2^22 - 1) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 246 - p2 22 - 1) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr s_v22 %% P_K1_val = mp rhs (p2 22 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 223 - 1) * p2 23) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 23).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv22 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 223 - 1) 23 pcur{hr} res0 (p2_sub1_ge0 223 _) _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hv22 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 223 - 1) * p2 23 by have := p2_sub1_ge0 223 _; have := p2_ge0 23 _; smt().
      by rewrite -exp_246_eq; apply (mp_step_mul rhs _ (p2 22 - 1) pcur{hr} s_v22{hr} res0 hge (p2_sub1_ge0 22 _) hcur hv22 heq0).
  (* 5676..5684: rhs^(2^252 - 2^28 - 61) *)
  seq 6 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr pcur %% P_K1_val = mp rhs (p2 252 - p2 28 - 61) P_K1_val).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             val4_arr s_v2 %% P_K1_val = mp rhs (p2 2 - 1) P_K1_val /\
             val4_arr pcur %% P_K1_val = mp rhs ((p2 246 - p2 22 - 1) * p2 6) P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 6).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hcur res0 _ _ heq0.
      by apply (mp_step_sqr rhs (p2 246 - p2 22 - 1) 6 pcur{hr} res0 hk246_ge0 _ hcur heq0).
    + wp; ecall (fp_mul_pub_fn_hoare pcur pmul); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hv2 hcur res0 _ _ heq0; rewrite !array4_copy_eq in heq0.
      have hge : 0 <= (p2 246 - p2 22 - 1) * p2 6 by have := p2_ge0 6 _; smt(hk246_ge0).
      have h3 : p2 2 - 1 = 3 by rewrite /p2 pow2_2.
      by rewrite -exp_252_eq; apply (mp_step_mul rhs _ 3 pcur{hr} s_v2{hr} res0 hge _ hcur _ heq0) => //; rewrite -h3.
  (* 5685..5686: pcur = rhs^((P_K1_val + 1)/4) mod p *)
  seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           val4_arr pcur %% P_K1_val = mp rhs ((P_K1_val + 1) %/ 4) P_K1_val).
  - wp; ecall (fp_sqr_n_pub_mp_hoare pcur 2).
    wp; skip => /> &hr hsx hr0 hrP hsrhs hcur res0 _ _ heq0.
    by rewrite -exp_sqrt_eq; apply (mp_step_sqr rhs (p2 252 - p2 28 - 61) 2 pcur{hr} res0 hk252_ge0 _ hcur heq0).
  (* 5687..5698: fp_canon, store s_tmp & pcur *)
  seq 5 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
           0 <= val4_arr s_tmp < P_K1_val /\
           val4_arr s_tmp = mp rhs ((P_K1_val + 1) %/ 4) P_K1_val /\
           val4_arr pcur = mp rhs ((P_K1_val + 1) %/ 4) P_K1_val).
  - seq 3 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             0 <= val4_arr a < P_K1_val /\
             val4_arr a = mp rhs ((P_K1_val + 1) %/ 4) P_K1_val).
    + ecall (fp_canon_hoare a); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
      rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
      rcondf 10; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hcur res0 hr0' hrP' heq0; rewrite !array4_copy_eq in heq0.
      by rewrite heq0 hcur.
    + rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
      rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
      rcondf 14; [by wp; skip => /> |].
      by wp; skip => />.
  (* 5699..5708: square pcur, check fp_eq(pcur, s_rhs), restore outp *)
  seq 6 : (Glob.mem = m0 /\ outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
           0 <= rhs < P_K1_val /\
           0 <= val4_arr s_tmp < P_K1_val /\
           (diff = W64.zero <=> k1_decompress_has_point x0) /\
           (diff = W64.zero => (val4_arr s_tmp * val4_arr s_tmp) %% P_K1_val = rhs)).
  - seq 2 : (Glob.mem = m0 /\ s_outp = outp0 /\ s_yodd = y_odd0 /\ val4_arr s_x = x0 /\
             0 <= rhs < P_K1_val /\ val4_arr s_rhs = rhs /\
             0 <= val4_arr s_tmp < P_K1_val /\
             val4_arr s_tmp = mp rhs ((P_K1_val + 1) %/ 4) P_K1_val /\
             val4_arr pcur %% P_K1_val = (val4_arr s_tmp * val4_arr s_tmp) %% P_K1_val).
    + wp; ecall (fp_sqr_n_pub_mp_hoare pcur 1).
      wp; skip => /> &hr hsx hr0 hrP hsrhs hst0 hstP hst hcur res0 _ _ heq0.
      by rewrite heq0 hcur -hst /p2 expr1 mp_def expr2.
    + wp; ecall (fp_eq_hoare a b); wp.
      rcondt 2; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |];
      rcondt 8; [by wp; skip => /> |]; rcondt 11; [by wp; skip => /> |];
      rcondf 14; [by wp; skip => /> |].
      wp; skip => /> &hr hsx hr0 hrP hsrhs hst0 hstP hst hcur res0 heq_d.
      rewrite !array4_copy_eq in heq_d.
      have hrmod : rhs %% P_K1_val = rhs by apply modz_small; split => //.
      have hsqr_iff : (res0 = W64.zero) <=> ((val4_arr s_tmp{hr} * val4_arr s_tmp{hr}) %% P_K1_val = rhs)
        by move: heq_d; rewrite hcur hsrhs hrmod.
      have hqr : ((val4_arr s_tmp{hr} * val4_arr s_tmp{hr}) %% P_K1_val = rhs) <=> k1_decompress_has_point x0.
      * rewrite (k1_decompress_qr_iff x0 hx_bd); split => [hs | [y hy]].
        - by exists (val4_arr s_tmp{hr}); rewrite hs.
        - have hex : exists y0, (y0 * y0) %% P_K1_val = (x0 * x0 * x0 + 7) %% P_K1_val by exists y.
          have h34 := sqrt_mod_3mod4_mp P_K1_val (x0 * x0 * x0 + 7) prime_P_K1_val P_K1_val_mod4 hex.
          have hexp0 : 0 <= (P_K1_val + 1) %/ 4 by rewrite /P_K1_val.
          have hmp : mp rhs ((P_K1_val + 1) %/ 4) P_K1_val = mp (x0 * x0 * x0 + 7) ((P_K1_val + 1) %/ 4) P_K1_val
            by rewrite /rhs mp_mod_base // P_K1_val_pos.
          by rewrite hst hmp /rhs; exact h34.
      split.
      * rewrite hsqr_iff hqr /k1_decompress_has_point.
        split => [[_ [y hy]] | hx0 hxP y hy].
        - exists y; move: hy; by rewrite K1_on_curve_iff K1_a_eq0 K1_b_eq7 mul0r addr0.
        - split; [exact hx_bd | exists y; move: hy; by rewrite K1_on_curve_iff K1_a_eq0 K1_b_eq7 mul0r addr0].
      * by move=> h0; rewrite -hsqr_iff h0.
  if.
  - rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondt 10; [by wp; skip => /> |]; rcondt 12; [by wp; skip => /> |];
    rcondt 14; [by wp; skip => /> |]; rcondt 16; [by wp; skip => /> |];
    rcondf 18; [by wp; skip => /> |].
    wp; skip => &hr hpre.
    have [hm0 [hout0 [hiff hne]]] :
      Glob.mem{hr} = m0 /\ outp{hr} = outp0 /\
      (diff{hr} = W64.zero <=> k1_decompress_has_point x0) /\ diff{hr} <> W64.zero
      by clear -hpre; smt().
    rewrite hm0 hout0 /= ?W64.addr0_s /=.
    have [hz0 [hz1 hframe]] := k1pub_store8_zero_spec m0 outp0 houtp.
    move: hz0 hz1 hframe; rewrite !W64.addr0_s /= => hz0 hz1 hframe.
    split; first by rewrite W64_one_neq_zero; move: hiff hne; rewrite /x0; smt().
    split; first by move=> hc; move: hc; rewrite W64_one_neq_zero.
    split; first by split; [exact hz0 | exact hz1].
    exact hframe.
  (* 5719..5740: valid point, adjust y parity with fp_cneg_canon, store interleaved (x, y) *)
  seq 6 : (Glob.mem = m0 /\ outp = outp0 /\ val4_arr s_x = x0 /\
           0 <= val4_arr y_out < P_K1_val /\
           K1.on_curve (ECAff (K1.Fp.inzmod x0) (K1.Fp.inzmod (val4_arr y_out))) /\
           val4_arr y_out %% 2 = W64.to_uint y_odd0 %% 2).
  - wp; ecall (fp_cneg_canon_hoare y_out parity); wp.
    rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |];
    rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |];
    rcondf 10; [by wp; skip => /> |].
    wp; skip => &hr hpre.
    have [hm0 [hout0 [hsyy [hsx [hst0 [hstP hsqr]]]]]] :
      Glob.mem{hr} = m0 /\ outp{hr} = outp0 /\ s_yodd{hr} = y_odd0 /\
      val4_arr s_x{hr} = x0 /\ 0 <= val4_arr s_tmp{hr} /\ val4_arr s_tmp{hr} < P_K1_val /\
      (val4_arr s_tmp{hr} * val4_arr s_tmp{hr}) %% P_K1_val = rhs
      by clear -hpre; smt().
    rewrite hm0 hout0 hsyy hsx /= !array4_copy_eq /=.
    pose ys := val4_arr s_tmp{hr}.
    have hy_on : K1.on_curve (ECAff (K1.Fp.inzmod x0) (K1.Fp.inzmod ys)).
    + rewrite K1_on_curve_iff -!K1.Fp.inzmodM -!K1.Fp.inzmodD; apply K1.Fp.asint_inj.
      have hx : x0 %% P_K1_val = x0 by rewrite modz_small //; exact hx_bd.
      by rewrite !K1.Fp.inzmodK !hx /ys hsqr /rhs.
    have hy_nz_mod : K1.Fp.inzmod ys <> K1.Fp.zero
      by exact (K1.aff_y_neq0 (K1.Fp.inzmod x0) (K1.Fp.inzmod ys) hy_on).
    have hy_gt0 : 0 < ys.
    + have : ys <> 0.
      * apply/negP => h0; apply hy_nz_mod.
        by rewrite h0 k1_inzmod0.
      by clear -hst0; smt().
    split; [by clear -hy_gt0 hstP; smt() |].
    move=> _ res0 [[hres0 hresP] hres_eq].
    have hpar_iff : ((s_tmp{hr}.[0] `^` y_odd0) `&` W64.one = W64.zero) <=>
                    (ys %% 2 = W64.to_uint y_odd0 %% 2)
      by rewrite k1pub_xor_and_one_iff /ys k1pub_val4_mod2.
    case ((s_tmp{hr}.[0] `^` y_odd0) `&` W64.one = W64.zero) => [hp0 | hp1].
    + have hy_eq : val4_arr res0 = ys by rewrite hres_eq hp0 /=.
      have hy_par : val4_arr res0 %% 2 = W64.to_uint y_odd0 %% 2 by rewrite hy_eq -hpar_iff.
      by rewrite hy_eq; split; [clear -hy_gt0 hstP; smt() | split; [exact hy_on | rewrite -hy_eq; exact hy_par]].
    + have hy_eq : val4_arr res0 = P_K1_val - ys by rewrite hres_eq hp1 /=.
      have hy_bd : 0 <= val4_arr res0 < P_K1_val by rewrite hy_eq; clear -hy_gt0 hstP; smt().
      have hy_on' : K1.on_curve (ECAff (K1.Fp.inzmod x0) (K1.Fp.inzmod (val4_arr res0))).
      * move: hy_on; rewrite !K1_on_curve_iff hy_eq => <-.
        have hinz : K1.Fp.inzmod (P_K1_val - ys) = - K1.Fp.inzmod ys.
        - apply K1.Fp.asint_inj; rewrite K1.Fp.oppE !K1.Fp.inzmodK.
          have hmy : ys %% P_K1_val = ys by rewrite modz_small //; smt().
          have -> : P_K1_val - ys = (- ys) + 1 * P_K1_val by ring.
          by rewrite hmy modzMDr.
        by rewrite hinz; ring.
      have hpar_ne : ys %% 2 <> W64.to_uint y_odd0 %% 2 by rewrite -hpar_iff.
      have hy_par : val4_arr res0 %% 2 = W64.to_uint y_odd0 %% 2.
      * have ho := P_K1_val_odd.
        have hyo : 0 <= W64.to_uint y_odd0 by have [] := W64.to_uint_cmp y_odd0.
        rewrite hy_eq; clear -ho hpar_ne hyo; smt().
      by split; [exact hy_bd | split; [exact hy_on' | exact hy_par]].
  - rcondt 2; [by wp; skip => /> |]; rcondt 6; [by wp; skip => /> |];
    rcondt 10; [by wp; skip => /> |]; rcondt 14; [by wp; skip => /> |];
    rcondf 18; [by wp; skip => /> |].
    wp; skip => &hr hpre.
    have [hm0 [hout0 [hsx [hy0 [hyP [hy_on hy_par]]]]]] :
      Glob.mem{hr} = m0 /\ outp{hr} = outp0 /\ val4_arr s_x{hr} = x0 /\
      0 <= val4_arr y_out{hr} /\ val4_arr y_out{hr} < P_K1_val /\
      K1.on_curve (ECAff (K1.Fp.inzmod x0) (K1.Fp.inzmod (val4_arr y_out{hr}))) /\
      val4_arr y_out{hr} %% 2 = W64.to_uint y_odd0 %% 2
      by clear -hpre; smt().
    rewrite hm0 hout0 /= ?W64.addr0_s /=.
    have [h0 [h1 hframe]] :=
      k1pub_store8_interleaved_spec m0 outp0 s_x{hr}.[0] s_x{hr}.[1] s_x{hr}.[2] s_x{hr}.[3]
        y_out{hr}.[0] y_out{hr}.[1] y_out{hr}.[2] y_out{hr}.[3] houtp.
    rewrite !W64.addr0_s /= -!/(val4_arr _) hsx in h0.
    rewrite !W64.addr0_s /= -!/(val4_arr _) in h1.
    rewrite !W64.addr0_s /= in hframe.
    have hex_y : k1_decompress_has_point x0.
    + rewrite /k1_decompress_has_point; split; [exact hx_bd | by exists (K1.Fp.inzmod (val4_arr y_out{hr}))].
    split; first by rewrite -/x0; exact hex_y.
    split; first by rewrite h0 h1; split; [by rewrite /x0 | split; [clear -hy0 hyP; smt() | split; [exact hy_on | exact hy_par]]].
    split; first by move=> hc; move: hc; rewrite W64_zero_neq_one.
    exact hframe.
qed.

lemma sfj_k1_pub_decompress_x86_spec (m0 : global_mem_t) (outp0 xp0 y_odd0 : W64.t) :
  valid_ptr64 outp0 => valid_ptr32 xp0 =>
  phoare [ Secp256k1_point_pub.M.sfj_k1_pub_decompress_x86 :
    Glob.mem = m0 /\ outp = outp0 /\ xp = xp0 /\ y_odd = y_odd0
    ==>
    let x0 = load4_val m0 xp0 in
    (res = W64.zero <=> k1_decompress_has_point x0) /\
    (res = W64.zero \/ res = W64.one) /\
    (res = W64.zero =>
      load4_val Glob.mem outp0 = x0 /\
      0 <= load4_val Glob.mem (outp0 + W64.of_int 32) < P_K1_val /\
      K1.on_curve (ECAff (K1.Fp.inzmod (load4_val Glob.mem outp0))
                         (K1.Fp.inzmod (load4_val Glob.mem (outp0 + W64.of_int 32)))) /\
      load4_val Glob.mem (outp0 + W64.of_int 32) %% 2 = W64.to_uint y_odd0 %% 2) /\
    (res = W64.one =>
      load4_val Glob.mem outp0 = 0 /\
      load4_val Glob.mem (outp0 + W64.of_int 32) = 0) /\
    (forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 64) => Glob.mem.[j] = m0.[j])
  ] = 1%r.
proof.
  move=> houtp hxp.
  by conseq sfj_k1_pub_decompress_x86_ll (sfj_k1_pub_decompress_x86_hoare m0 outp0 xp0 y_odd0 houtp hxp).
qed.

end section K1PubM3b2.
