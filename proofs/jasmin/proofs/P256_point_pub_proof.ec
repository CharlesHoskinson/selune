(* Layer D Verification: Top-Level P-256 ECDSA Verification (sfj_p256_verify_x86) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array5 Array8 Array12 Array96 Array257.
require import Common Primes EllipticCurve P256_fp_mont_proof P256_fn_mont_proof P256_curve P256_pub_math P256_point_pub P256_point_pub_field_proof P256_point_pub_inv_proof P256_point_pub_jac_proof P256_point_pub_coz_proof.
require P256_fp_sqrt_proof.

import SLH64 Ring.IntID IntOrder.

(* ============================================================================ *)
(* Part 1: Pure Pointer, Memory, Word, Array & Arithmetic Helpers               *)
(* (Kept outside ZModpField so SMT solves pure goals instantaneously)           *)
(* ============================================================================ *)

section P256VerifyHelpers.

lemma inp_ptrs_valid (p : W64.t) :
  valid_ptr_p256_inp p =>
  p <> W64.zero /\
  W64.to_uint (p + W64.of_int 0) = W64.to_uint p /\
  W64.to_uint (p + W64.of_int 4) = W64.to_uint p + 4 /\
  valid_ptr32 (p + W64.of_int 8) /\
  valid_ptr32 (p + W64.of_int 40) /\
  valid_ptr32 (p + W64.of_int 72) /\
  valid_ptr32 (p + W64.of_int 104) /\
  valid_ptr32 (p + W64.of_int 136).
proof.
  rewrite /valid_ptr_p256_inp /valid_ptr32 => [] [hp0 hp168].
  have h0 : W64.to_uint (p + W64.of_int 0) = W64.to_uint p by rewrite ptr_add_0.
  have h4 : W64.to_uint (p + W64.of_int 4) = W64.to_uint p + 4
    by apply ptr_add_small64; smt().
  have h8 : W64.to_uint (p + W64.of_int 8) = W64.to_uint p + 8
    by apply ptr_add_small64; smt().
  have h40 : W64.to_uint (p + W64.of_int 40) = W64.to_uint p + 40
    by apply ptr_add_small64; smt().
  have h72 : W64.to_uint (p + W64.of_int 72) = W64.to_uint p + 72
    by apply ptr_add_small64; smt().
  have h104 : W64.to_uint (p + W64.of_int 104) = W64.to_uint p + 104
    by apply ptr_add_small64; smt().
  have h136 : W64.to_uint (p + W64.of_int 136) = W64.to_uint p + 136
    by apply ptr_add_small64; smt().
  have hnz : p <> W64.zero by rewrite W64.to_uint_eq W64.to_uint0; smt().
  rewrite hnz h0 h4 h8 h40 h72 h104 h136 /=.
  smt().
qed.

lemma gtbl_ptr_nz (g : W64.t) :
  valid_ptr_p256_gtbl g => g <> W64.zero.
proof.
  rewrite /valid_ptr_p256_gtbl W64.to_uint_eq W64.to_uint0; smt().
qed.

lemma gtbl_load_vals (m : global_mem_t) (g : W64.t) (idx : int) :
  valid_ptr_p256_gtbl g => 0 <= idx < 2048 =>
  let p = g + W64.of_int (64 * idx) in
  val4 (loadW64 m (W64.to_uint (p + W64.of_int 0)))
       (loadW64 m (W64.to_uint (p + W64.of_int 8)))
       (loadW64 m (W64.to_uint (p + W64.of_int 16)))
       (loadW64 m (W64.to_uint (p + W64.of_int 24))) = load4_val m p /\
  val4 (loadW64 m (W64.to_uint (p + W64.of_int 32)))
       (loadW64 m (W64.to_uint (p + W64.of_int 40)))
       (loadW64 m (W64.to_uint (p + W64.of_int 48)))
       (loadW64 m (W64.to_uint (p + W64.of_int 56))) = load4_val m (p + W64.of_int 32).
proof.
  move=> [hg0 hg131] hidx /=.
  pose p := g + W64.of_int (64 * idx).
  have hp_bd : W64.to_uint p = W64.to_uint g + 64 * idx
    by rewrite /p ptr_add_small64; smt().
  have hp_k : forall k, 0 <= k <= 56 => W64.to_uint (p + W64.of_int k) = W64.to_uint p + k
    by move=> k hk; rewrite ptr_add_small64; [smt() | rewrite hp_bd; smt() | done].
  by rewrite /load4_val /load4 (hp_k 8) // (hp_k 16) // (hp_k 24) // (hp_k 32) // (hp_k 40) // (hp_k 48) // (hp_k 56) // /=; smt().
qed.

lemma smod_n_eq (s : W64.t Array5.t) :
  s.[0 <- W64.of_int 3727233105432618321]
   .[1 <- W64.of_int 3718823987352861203]
   .[2 <- W64.of_int 4611686018427387899]
   .[3 <- W64.of_int 4611685743549481023]
   .[4 <- W64.of_int 255] = p256_nmod_arr.
proof.
  apply Array5.ext_eq => i hi.
  rewrite /p256_nmod_arr !Array5.get_setE //= Array5.get_of_list //.
  have : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 \/ i = 4 by smt().
  by move=> [-> | [-> | [-> | [-> | ->]]]] //=.
qed.

lemma smod_p_eq (s : W64.t Array5.t) :
  s.[0 <- W64.of_int 4611686018427387903]
   .[1 <- W64.of_int 17179869183]
   .[2 <- W64.of_int 0]
   .[3 <- W64.of_int 4611685743549481024]
   .[4 <- W64.of_int 255] = p256_pmod_arr.
proof.
  apply Array5.ext_eq => i hi.
  rewrite /p256_pmod_arr !Array5.get_setE //= Array5.get_of_list //.
  have : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 \/ i = 4 by smt().
  by move=> [-> | [-> | [-> | [-> | ->]]]] //=.
qed.

lemma p256_n_inv62_eq : W64.of_int 3687945983376704433 = W64.of_int P256_N_INV62 by [].
lemma p256_p_inv62_eq : W64.of_int 4611686018427387903 = W64.of_int P256_P_INV62 by [].

lemma val4_inj (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  val4 a0 a1 a2 a3 = val4 b0 b1 b2 b3 <=>
  a0 = b0 /\ a1 = b1 /\ a2 = b2 /\ a3 = b3.
proof.
  split; [| by move=> [-> [-> [-> ->]]]].
  rewrite /val4.
  have ? := to_uint_bound a0; have ? := to_uint_bound a1;
  have ? := to_uint_bound a2; have ? := to_uint_bound a3;
  have ? := to_uint_bound b0; have ? := to_uint_bound b1;
  have ? := to_uint_bound b2; have ? := to_uint_bound b3.
  move=> h; rewrite !W64.to_uint_eq; move: h; rewrite /W3 /W2 /W; smt().
qed.

lemma xorw_eq0_iff (a b : W64.t) :
  (a `^` b = W64.zero) <=> (a = b).
proof.
  split => [h | ->]; last by rewrite W64.xorwK.
  apply W64.wordP => i hi.
  have [h0 _] := W64.wordP (a `^` b) W64.zero.
  have := h0 h i hi; rewrite W64.xorwE W64.zerowE //; smt().
qed.

lemma xor_or4_zero_iff (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  ((((a0 `^` b0) `|` (a1 `^` b1)) `|` (a2 `^` b2)) `|` (a3 `^` b3) = W64.zero) <=>
  val4 a0 a1 a2 a3 = val4 b0 b1 b2 b3.
proof.
  by rewrite or4_zero !xorw_eq0_iff val4_inj.
qed.

lemma ver_sigextu64_props (w : W16.t) :
  let d = W4u16.sigextu64 w in
  W64.to_sint d = W16.to_sint w /\
  ((d = W64.zero) <=> W16.to_sint w = 0) /\
  ((W64.of_int 0 \slt d) <=> 0 < W16.to_sint w).
proof.
  have h1 : W64.to_sint (W4u16.sigextu64 w) = W16.to_sint w
    by rewrite /W4u16.sigextu64 W64.to_sintK_small //; have := W16.to_sint_cmp w; rewrite /=; smt().
  split; first by exact h1.
  split.
  - split => [h | h]; [by rewrite -h1 h W64.to_sintE W64.to_uint0 /W64.smod /= | by rewrite /W4u16.sigextu64 h].
  - by rewrite W64.sltE h1 W64.to_sintE W64.to_uint0 /W64.smod /=.
qed.

lemma ver_wnaf_g_pos (w : W16.t) :
  0 < W16.to_sint w < 4096 =>
  W16.to_sint w %% 2 <> 0 =>
  let d = W4u16.sigextu64 w in
  let idx = ((d - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6 in
  let k = (W16.to_sint w - 1) %/ 2 in
  0 <= k < 2048 /\
  2 * k + 1 = W16.to_sint w /\
  idx = W64.of_int (64 * k).
proof.
  move=> hbd hodd /=.
  have hd_eq : W4u16.sigextu64 w = W64.of_int (W16.to_sint w) by rewrite /W4u16.sigextu64.
  have hsub : W4u16.sigextu64 w - W64.one = W64.of_int (W16.to_sint w - 1).
  - apply W64.to_uint_eq; rewrite hd_eq W64.to_uintB;
      [rewrite W64.uleE W64.to_uint1 W64.of_uintK W64_mod /W; smt() |
       rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
  have hshr : (W4u16.sigextu64 w - W64.one) `>>` W8.of_int 1 = W64.of_int ((W16.to_sint w - 1) %/ 2).
  - apply W64.to_uint_eq; rewrite hsub W64.shr_div_le // expr1 !W64.of_uintK W64_mod /W /=; smt().
  have hshl : (((W4u16.sigextu64 w - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6) =
              W64.of_int (64 * ((W16.to_sint w - 1) %/ 2)).
  - apply W64.to_uint_eq; rewrite hshr (W64.shl_shlw 6 _ _) // W64.to_uint_shl // !W64.of_uintK !W64_mod /W /=.
    by rewrite modz_small; smt().
  by rewrite hshl; smt().
qed.

lemma ver_wnaf_g_neg (w : W16.t) :
  -4096 < W16.to_sint w < 0 =>
  W16.to_sint w %% 2 <> 0 =>
  let d = W4u16.sigextu64 w in
  let idx = (((-d) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6 in
  let k = (-W16.to_sint w - 1) %/ 2 in
  0 <= k < 2048 /\
  2 * k + 1 = -W16.to_sint w /\
  idx = W64.of_int (64 * k).
proof.
  move=> hbd hodd /=.
  have hd_eq : - W4u16.sigextu64 w = W64.of_int (- W16.to_sint w).
  - apply W64.to_uint_eq; rewrite /W4u16.sigextu64 W64.to_uintN !W64.of_uintK W64_mod /W /=; smt().
  have hsub : (- W4u16.sigextu64 w) - W64.one = W64.of_int (- W16.to_sint w - 1).
  - apply W64.to_uint_eq; rewrite hd_eq W64.to_uintB;
      [rewrite W64.uleE W64.to_uint1 W64.of_uintK W64_mod /W; smt() |
       rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
  have hshr : ((- W4u16.sigextu64 w) - W64.one) `>>` W8.of_int 1 = W64.of_int ((- W16.to_sint w - 1) %/ 2).
  - apply W64.to_uint_eq; rewrite hsub W64.shr_div_le // expr1 !W64.of_uintK W64_mod /W /=; smt().
  have hshl : ((((- W4u16.sigextu64 w) - W64.one) `>>` W8.of_int 1) `<<` W8.of_int 6) =
              W64.of_int (64 * ((- W16.to_sint w - 1) %/ 2)).
  - apply W64.to_uint_eq; rewrite hshr (W64.shl_shlw 6 _ _) // W64.to_uint_shl // !W64.of_uintK !W64_mod /W /=.
    by rewrite modz_small; smt().
  by rewrite hshl; smt().
qed.

lemma ver_wnaf_q_pos (w : W16.t) :
  0 < W16.to_sint w < 16 =>
  W16.to_sint w %% 2 <> 0 =>
  let d = W4u16.sigextu64 w in
  let idx = (d - W64.one) `>>` W8.of_int 1 in
  let k = (W16.to_sint w - 1) %/ 2 in
  0 <= k < 8 /\ 0 <= W64.to_uint idx <= 7 /\
  2 * k + 1 = W16.to_sint w /\
  W64.to_uint idx = k.
proof.
  move=> hbd hodd /=.
  have hd_eq : W4u16.sigextu64 w = W64.of_int (W16.to_sint w) by rewrite /W4u16.sigextu64.
  have hsub : W4u16.sigextu64 w - W64.one = W64.of_int (W16.to_sint w - 1).
  - apply W64.to_uint_eq; rewrite hd_eq W64.to_uintB;
      [rewrite W64.uleE W64.to_uint1 W64.of_uintK W64_mod /W; smt() |
       rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
  have hshr : W64.to_uint ((W4u16.sigextu64 w - W64.one) `>>` W8.of_int 1) = (W16.to_sint w - 1) %/ 2.
  - by rewrite hsub W64.shr_div_le // expr1 W64.of_uintK W64_mod /W /=; smt().
  by rewrite hshr; smt().
qed.

lemma ver_wnaf_q_neg (w : W16.t) :
  -16 < W16.to_sint w < 0 =>
  W16.to_sint w %% 2 <> 0 =>
  let d = W4u16.sigextu64 w in
  let idx = ((-d) - W64.one) `>>` W8.of_int 1 in
  let k = (-W16.to_sint w - 1) %/ 2 in
  0 <= k < 8 /\ 0 <= W64.to_uint idx <= 7 /\
  2 * k + 1 = -W16.to_sint w /\
  W64.to_uint idx = k.
proof.
  move=> hbd hodd /=.
  have hd_eq : - W4u16.sigextu64 w = W64.of_int (- W16.to_sint w).
  - apply W64.to_uint_eq; rewrite /W4u16.sigextu64 W64.to_uintN !W64.of_uintK W64_mod /W /=; smt().
  have hsub : (- W4u16.sigextu64 w) - W64.one = W64.of_int (- W16.to_sint w - 1).
  - apply W64.to_uint_eq; rewrite hd_eq W64.to_uintB;
      [rewrite W64.uleE W64.to_uint1 W64.of_uintK W64_mod /W; smt() |
       rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
  have hshr : W64.to_uint (((- W4u16.sigextu64 w) - W64.one) `>>` W8.of_int 1) = (-W16.to_sint w - 1) %/ 2.
  - by rewrite hsub W64.shr_div_le // expr1 W64.of_uintK W64_mod /W /=; smt().
  by rewrite hshr; smt().
qed.

lemma ver_wnaf_w13_bd :
  2 <= W64.to_uint (W64.of_int 13) <= 15 /\
  exp 2 (W64.to_uint (W64.of_int 13) - 1) = 4096.
proof. by rewrite W64.of_uintK W64_mod /W /=. qed.

lemma ver_wnaf_w5_bd :
  2 <= W64.to_uint (W64.of_int 5) <= 15 /\
  exp 2 (W64.to_uint (W64.of_int 5) - 1) = 16.
proof. by rewrite W64.of_uintK W64_mod /W /=. qed.

lemma ver_top_max_props (tg tq : W64.t) :
  0 <= W64.to_uint tg <= 256 =>
  0 <= W64.to_uint tq <= 256 =>
  let top = if tg \ult tq then tq else tg in
  0 <= W64.to_uint top <= 256 /\
  W64.to_uint tg <= W64.to_uint top /\
  W64.to_uint tq <= W64.to_uint top /\
  W64.to_sint top = W64.to_uint top /\
  -1 <= W64.to_sint top <= W64.to_uint top.
proof.
  move=> htg htq /=.
  case: (tg \ult tq) => hult.
  - have hlt : W64.to_uint tg < W64.to_uint tq by move: hult; rewrite W64.ultE.
    have hs : W64.to_sint tq = W64.to_uint tq by rewrite W64.to_sintE /W64.smod; smt().
    smt().
  - have hge : W64.to_uint tq <= W64.to_uint tg by move: hult; rewrite W64.ultE; smt().
    have hs : W64.to_sint tg = W64.to_uint tg by rewrite W64.to_sintE /W64.smod; smt().
    smt().
qed.

lemma ver_bit_cond (b : W64.t) (top_u : int) :
  0 <= top_u <= 256 =>
  -1 <= W64.to_sint b <= top_u =>
  ((W64.of_int 0 \sle b) <=> 0 <= W64.to_sint b) /\
  (0 <= W64.to_sint b => W64.to_uint b = W64.to_sint b) /\
  (!(W64.of_int 0 \sle b) => W64.to_sint b = -1).
proof.
  move=> htop hb.
  have h0s : W64.to_sint (W64.of_int 0) = 0 by rewrite W64.to_sintE W64.of_uintK W64_mod /W64.smod.
  have hsle : (W64.of_int 0 \sle b) <=> 0 <= W64.to_sint b by rewrite W64.sleE h0s.
  have htu : 0 <= W64.to_sint b => W64.to_uint b = W64.to_sint b
    by have := to_uint_bound b; rewrite W64.to_sintE /W64.smod; smt().
  by split; [exact hsle | split; [exact htu | rewrite hsle; smt()]].
qed.

lemma ver_bit_dec (b : W64.t) (top_u : int) :
  0 <= top_u <= 256 =>
  0 <= W64.to_sint b <= top_u =>
  W64.to_sint (b - W64.of_int 1) = W64.to_sint b - 1 /\
  -1 <= W64.to_sint (b - W64.of_int 1) <= top_u /\
  W64.to_sint (b - W64.of_int 1) + 1 < W64.to_sint b + 1.
proof.
  move=> htop hb.
  have h1s : W64.to_sint (W64.of_int 1) = 1 by rewrite W64.to_sintE W64.of_uintK W64_mod /W64.smod.
  have hdec : W64.to_sint (b - W64.of_int 1) = W64.to_sint b - 1.
  - rewrite W64.to_sintB_small h1s; [rewrite /=; smt() | done].
  by rewrite hdec; smt().
qed.

lemma ver_bit_ll_exit (b : W64.t) :
  -1 <= W64.to_sint b =>
  W64.to_sint b + 1 <= 0 =>
  !(W64.of_int 0 \sle b).
proof.
  move=> _ hle; rewrite W64.sleE W64.to_sintE W64.of_uintK W64_mod /W64.smod /=; smt().
qed.

lemma ver_wnaf_slice_step (w : W16.t Array257.t) (bi top_u : int) :
  0 <= bi <= top_u =>
  2 * wnaf_slice w (bi + 1) (top_u - bi) + W16.to_sint w.[bi] =
  wnaf_slice w ((bi - 1) + 1) (top_u - (bi - 1)).
proof.
  move=> hbi.
  have hlen : top_u - (bi - 1) = (top_u - bi) + 1 by ring.
  have hlo : (bi - 1) + 1 = bi by ring.
  rewrite hlen hlo (wnaf_slice_cons w bi (top_u - bi)); [smt() | ring].
qed.

lemma ver_qbuf_inc8_all (idx : W64.t) :
  0 <= W64.to_uint idx <= 7 =>
  let b0 = idx `<<` W8.of_int 3 in
  let b1 = b0 + W64.one in
  let b2 = b1 + W64.one in
  let b3 = b2 + W64.one in
  let b4 = b3 + W64.one in
  let b5 = b4 + W64.one in
  let b6 = b5 + W64.one in
  let b7 = b6 + W64.one in
  W64.to_uint b0 = 8 * W64.to_uint idx /\
  W64.to_uint b1 = 8 * W64.to_uint idx + 1 /\
  W64.to_uint b2 = 8 * W64.to_uint idx + 2 /\
  W64.to_uint b3 = 8 * W64.to_uint idx + 3 /\
  W64.to_uint b4 = 8 * W64.to_uint idx + 4 /\
  W64.to_uint b5 = 8 * W64.to_uint idx + 5 /\
  W64.to_uint b6 = 8 * W64.to_uint idx + 6 /\
  W64.to_uint b7 = 8 * W64.to_uint idx + 7.
proof. by move=> hbd /=; exact (coz_base8_all idx hbd). qed.

lemma ver_qbuf_load8 (q : W64.t Array96.t) (k : int) (pt0 : W64.t Array8.t) :
  pt0.[0 <- q.[8 * k]].[1 <- q.[8 * k + 1]].[2 <- q.[8 * k + 2]].[3 <- q.[8 * k + 3]]
     .[4 <- q.[8 * k + 4]].[5 <- q.[8 * k + 5]].[6 <- q.[8 * k + 6]].[7 <- q.[8 * k + 7]] =
  qbuf_pt_arr q k.
proof.
  apply Array8.ext_eq => i hi.
  rewrite /qbuf_pt_arr Array8.initiE // !Array8.get_setE //.
  by smt().
qed.

lemma ver_arr8_set8_x (pt0 : W64.t Array8.t) (x0 x1 x2 x3 y0 y1 y2 y3 : W64.t) :
  arr8_x pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3].[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3] =
  val4 x0 x1 x2 x3.
proof. by rewrite /arr8_x !Array8.get_setE //=. qed.

lemma ver_arr8_set8_y (pt0 : W64.t Array8.t) (x0 x1 x2 x3 y0 y1 y2 y3 : W64.t) :
  arr8_y pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3].[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3] =
  val4 y0 y1 y2 y3.
proof. by rewrite /arr8_y !Array8.get_setE //=. qed.

lemma ver_arr4_load_y (pt0 : W64.t Array8.t) (a : W64.t Array4.t) :
  a.[0 <- pt0.[4]].[1 <- pt0.[5]].[2 <- pt0.[6]].[3 <- pt0.[7]] =
  Array4.init (fun j => pt0.[4 + j]).
proof. by apply Array4.ext_eq => i hi; rewrite Array4.initiE // !Array4.get_setE //=; smt(). qed.

lemma ver_z_lt_2n (z : int) :
  0 <= z < W4 => z + W4 * W64.to_uint (W64.of_int 0) < 2 * N_256.
proof.
  rewrite W64.of_uintK W64_mod /W /= => h.
  have := two_N_256_gt_W4; rewrite N_256_eq; smt().
qed.

lemma p256_r_lt_pmn_check (r0 r1 r2 r3 : W64.t) :
  let (c1, _) = sbb_64 r0 (W64.of_int 884452912994769582) false in
  let (cf, _) = sbb_64 r1 (W64.of_int 4834901530490986875) c1 in
  ((r2 `|` r3 = W64.zero /\ cf) <=> val4 r0 r1 r2 r3 < P256_PMN_val).
proof.
  have h1 := subc_eq r0 (W64.of_int 884452912994769582) false.
  have h2 := subc_eq r1 (W64.of_int 4834901530490986875) (sbb_64 r0 (W64.of_int 884452912994769582) false).`1.
  move: h1 h2;
  case: (sbb_64 r0 (W64.of_int 884452912994769582) false) => c1 d0 /= e1;
  case: (sbb_64 r1 (W64.of_int 4834901530490986875) c1) => cf d1 /= e2.
  have [hpmn_val hpmn_w2] := p256_pmn_eq.
  have ? := to_uint_bound r0; have ? := to_uint_bound r1;
  have ? := to_uint_bound r2; have ? := to_uint_bound r3;
  have ? := to_uint_bound d0; have ? := to_uint_bound d1.
  have hsub2 : W64.to_uint r0 + W * W64.to_uint r1 - P256_PMN_val =
               W64.to_uint d0 + W * W64.to_uint d1 - W2 * b2i cf.
  - move: e1 e2; rewrite b2i0 hpmn_val /W2; smt().
  have hcf_iff : cf <=> W64.to_uint r0 + W * W64.to_uint r1 < P256_PMN_val.
  - move: hsub2; case: (cf) => /= h; [move: h; rewrite b2i1 /W2 /W; smt() | move: h; rewrite b2i0 /W2 /W; smt()].
  rewrite or2_zero_iff !W64.to_uint_eq !W64.to_uint0 hcf_iff /val4 /W3 /W2 /W.
  move: hpmn_w2; rewrite /W2 /W; smt().
qed.

lemma p256_r_plus_n_add4 (r0 r1 r2 r3 : W64.t) :
  val4 r0 r1 r2 r3 < P256_PMN_val =>
  let (c1, s0) = adc_64 r0 (W64.of_int 17562291160714782033) false in
  let (c2, s1) = adc_64 r1 (W64.of_int 13611842547513532036) c1 in
  let (c3, s2) = adc_64 r2 (W64.of_int 18446744073709551615) c2 in
  let (_,  s3) = adc_64 r3 (W64.of_int 18446744069414584320) c3 in
  0 <= val4 s0 s1 s2 s3 < P_256 /\
  val4 s0 s1 s2 s3 = val4 r0 r1 r2 r3 + N_256_val.
proof.
  move=> hpmn.
  have h0 := addc_eq r0 (W64.of_int 17562291160714782033) false.
  have h1 := addc_eq r1 (W64.of_int 13611842547513532036) (W64.addc r0 (W64.of_int 17562291160714782033) false).`1.
  have h2 := addc_eq r2 (W64.of_int 18446744073709551615)
               (W64.addc r1 (W64.of_int 13611842547513532036)
                 (W64.addc r0 (W64.of_int 17562291160714782033) false).`1).`1.
  have h3 := addc_eq r3 (W64.of_int 18446744069414584320)
               (W64.addc r2 (W64.of_int 18446744073709551615)
                 (W64.addc r1 (W64.of_int 13611842547513532036)
                   (W64.addc r0 (W64.of_int 17562291160714782033) false).`1).`1).`1.
  move: h0 h1 h2 h3;
  case: (W64.addc r0 (W64.of_int 17562291160714782033) false) => c1 s0 /= e0;
  case: (W64.addc r1 (W64.of_int 13611842547513532036) c1) => c2 s1 /= e1;
  case: (W64.addc r2 (W64.of_int 18446744073709551615) c2) => c3 s2 /= e2;
  case: (W64.addc r3 (W64.of_int 18446744069414584320) c3) => c4 s3 /= e3.
  have hsum : val4 s0 s1 s2 s3 + W4 * b2i c4 = val4 r0 r1 r2 r3 + N_256_val.
  - move: e0 e1 e2 e3; rewrite /val4 /W4 /W3 /W2 /N_256_val /W ?W64.of_uintK ?W64_mod b2i0 /=; smt().
  have hb_r := val4_bounds r0 r1 r2 r3.
  have hb_s := val4_bounds s0 s1 s2 s3.
  have hc4 : !c4.
  - move: hpmn hsum; rewrite /P256_PMN_val /P_256_val /N_256_val /W4 /W3 /W2 /W; smt().
  move: hsum; rewrite hc4 b2i0 /= => heq.
  rewrite heq; split; last done.
  move: hpmn; rewrite /P256_PMN_val /N_256_val -P_256_eq; smt().
qed.

lemma ver_pmn_lt_n_lt_p (r0 : int) :
  r0 < P256_PMN_val =>
  P256_PMN_val = P_256_val - N_256_val =>
  r0 + N_256_val < P_256_val by smt().

lemma ver_bit_enter_cond (b : W64.t) :
  -1 <= W64.to_sint b <= 256 =>
  W64.of_int 0 \sle b => 0 <= W64.to_sint b <= 256.
proof. move=> hbd hsle; have [h _] := ver_bit_cond b 256 _ hbd; [done | smt()]. qed.

lemma ver_nz_0_ge1 (x : int) : 0 <= x => x <> 0 => 1 <= x by smt().
lemma ver_bad_pos (x : int) : !(1 <= x) => x = 0 \/ !(0 <= x) by smt().
lemma ver_bd_p256_ge0 (a0 a1 a2 a3 : W64.t) : 0 <= val4 a0 a1 a2 a3 by have [? _] := val4_bounds a0 a1 a2 a3.
lemma ver_wnaf_len_nn (top_u bi : int) : -1 <= bi <= top_u => 0 <= bi => 0 <= top_u - bi by smt().
lemma ver_256_bd : 0 <= 256 <= 256 by [].
lemma ver_bit_m1_ge : forall (b : W64.t), -1 <= W64.to_sint b <= 256 => -1 <= W64.to_sint b by smt().
lemma ver_256_nn : 0 <= 256 by [].
lemma ver_r_pos_ge1 (r0 : int) : 0 <= r0 => r0 <> 0 => 1 <= r0 by smt().
lemma ver_gt_n_invalid (r0 n0 : int) : !(r0 < n0) => !(1 <= r0 < n0) by smt().
lemma ver_lt_bounds_merge (a : bool) (b c : int) : a => b < c => a /\ b < c by [].
lemma ver_wnaf_all_ge0 : forall (x : int), 0 <= x <= 256 => 0 <= x by smt().
lemma ver_top_max_idx_lt (j top0 : int) : 0 <= top0 => top0 < j => j < 257 => 0 <= j < 257 by smt().
lemma ver_neg_zero_ge : -1 <= 0 by smt().
lemma ver_wnaf_len_pos (top_u bi : int) : 0 <= bi <= top_u => 0 < top_u - bi + 1 by smt().
lemma ver_wnaf_sub_zero_eq (top_u : int) : top_u - top_u = 0 by smt().
lemma ver_wnaf_in_range (bi top_u : int) : 0 <= top_u <= 256 => 0 <= bi <= top_u => 0 <= bi < 257 by smt().
lemma ver_wnaf_nz_odd_bd (dj lim : int) :
  (dj = 0 \/ (dj %% 2 <> 0 /\ -lim < dj < lim)) =>
  dj <> 0 =>
  0 < dj =>
  0 < dj < lim /\ dj %% 2 <> 0 by smt().
lemma ver_wnaf_nz_odd_neg_bd (dj lim : int) :
  (dj = 0 \/ (dj %% 2 <> 0 /\ -lim < dj < lim)) =>
  dj <> 0 =>
  !(0 < dj) =>
  -lim < dj < 0 /\ dj %% 2 <> 0 by smt().

lemma w64_0_ne_1 : (W64.zero = W64.one) = false
  by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint1.
lemma ver_1_lt_p256 : 0 <= 1 < P_256
  by rewrite P_256_eq /P_256_val.
lemma ver_ge1_neq0 (x : int) : 1 <= x => x <> 0 by smt().
lemma ver_lt_n_lt_p (x : int) : x < N_256_val => x < P_256
  by rewrite -N_256_eq; have := N_256_le_P_256; smt().
lemma ver_pad0_bd (t top_u : int) :
  0 <= t <= 256 => t <= top_u => 0 <= t + 1 <= top_u + 1 by smt().
lemma ver_pad0_idx (j t top_u : int) :
  0 <= top_u <= 256 => 0 + (t + 1) <= j < 0 + (top_u + 1) => t < j < 257 by smt().
lemma ver_bit_pos_bd (bi top_u : int) :
  -1 <= bi <= top_u => 0 <= bi => 0 <= bi <= top_u by smt().
lemma ver_bit_ge0_m1 (bi top_u : int) :
  0 <= bi <= top_u => -1 <= bi <= top_u by smt().
lemma ver_m1_exit (top_u : int) : -1 + 1 = 0 /\ top_u - (-1) = top_u + 1 by smt().
lemma ver_neg_neg (x : int) : - (- x) = x by smt().
lemma ver_sub_p256_eq : P_256 = P_256_val by exact P_256_eq.
lemma ver_qbuf_x_eq (q : W64.t Array96.t) (k : int) :
  val4 q.[8 * k] q.[8 * k + 1] q.[8 * k + 2] q.[8 * k + 3] = qbuf_x q k.
proof. by rewrite /qbuf_x /qbuf_slot4 /val4_arr !Array4.initiE //=. qed.
lemma ver_qbuf_y_eq (q : W64.t Array96.t) (k : int) :
  val4 q.[8 * k + 4] q.[8 * k + 5] q.[8 * k + 6] q.[8 * k + 7] = qbuf_y q k.
proof. by rewrite /qbuf_y /qbuf_slot4 /val4_arr !Array4.initiE //=. qed.
lemma ver_arr8_set4_x (pt0 : W64.t Array8.t) (x0 x1 x2 x3 : W64.t) :
  arr8_x pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3] = val4 x0 x1 x2 x3.
proof. by rewrite /arr8_x !Array8.get_setE //=. qed.

lemma ver_r_lt_pmn_true (r0 r1 r2 r3 : W64.t) :
  r2 `|` r3 = W64.zero =>
  ((sbb_64 r1 (W64.of_int 4834901530490986875)
     (sbb_64 r0 (W64.of_int 884452912994769582) false).`1).`1 <=>
   val4 r0 r1 r2 r3 < P256_PMN_val).
proof.
  move=> h0; have := p256_r_lt_pmn_check r0 r1 r2 r3.
  case: (sbb_64 r0 (W64.of_int 884452912994769582) false) => c1 d0 /=.
  case: (sbb_64 r1 (W64.of_int 4834901530490986875) c1) => cf d1 /=.
  by rewrite h0.
qed.

lemma ver_r_lt_pmn_false (r0 r1 r2 r3 : W64.t) :
  r2 `|` r3 <> W64.zero => !(val4 r0 r1 r2 r3 < P256_PMN_val).
proof.
  move=> hnz; have := p256_r_lt_pmn_check r0 r1 r2 r3.
  case: (sbb_64 r0 (W64.of_int 884452912994769582) false) => c1 d0 /=.
  case: (sbb_64 r1 (W64.of_int 4834901530490986875) c1) => cf d1 /=.
  by rewrite hnz /=.
qed.

lemma ver_r_plus_n_val (r0 r1 r2 r3 : W64.t) :
  val4 r0 r1 r2 r3 < P256_PMN_val =>
  let a0 = adc_64 r0 (W64.of_int 17562291160714782033) false in
  let a1 = adc_64 r1 (W64.of_int 13611842547513532036) a0.`1 in
  let a2 = adc_64 r2 (W64.of_int 18446744073709551615) a1.`1 in
  let a3 = adc_64 r3 (W64.of_int 18446744069414584320) a2.`1 in
  0 <= val4 a0.`2 a1.`2 a2.`2 a3.`2 < P_256 /\
  val4 a0.`2 a1.`2 a2.`2 a3.`2 = val4 r0 r1 r2 r3 + N_256_val.
proof.
  move=> h; have := p256_r_plus_n_add4 r0 r1 r2 r3 h.
  case: (adc_64 r0 (W64.of_int 17562291160714782033) false) => c1 s0 /=.
  case: (adc_64 r1 (W64.of_int 13611842547513532036) c1) => c2 s1 /=.
  case: (adc_64 r2 (W64.of_int 18446744073709551615) c2) => c3 s2 /=.
  by case: (adc_64 r3 (W64.of_int 18446744069414584320) c3) => c4 s3 /=.
qed.

lemma ver_arr12_x_bounds (a : W64.t Array12.t) :
  arr12_x a < P_256 => 0 <= arr12_x a < P_256.
proof. move=> h; have [? _] := val4_bounds a.[0] a.[1] a.[2] a.[3]; smt(). qed.

lemma ver_arr12_z_bounds (a : W64.t Array12.t) :
  arr12_z a < P_256 => 0 <= arr12_z a < P_256.
proof. move=> h; have [? _] := val4_bounds a.[8] a.[9] a.[10] a.[11]; smt(). qed.

lemma ver_top_sint_256 (tg tq : W64.t) :
  0 <= W64.to_uint tg <= 256 =>
  0 <= W64.to_uint tq <= 256 =>
  let top = if tg \ult tq then tq else tg in
  -1 <= W64.to_sint top <= 256.
proof. move=> htg htq /=; have [h1 [_ [_ [_ h5]]]] := ver_top_max_props tg tq htg htq; smt(). qed.

lemma ver_w64_em (x y : W64.t) : x = y \/ x <> y by smt().
lemma ver_w32_em (x y : W32.t) : x = y \/ x <> y by smt().

end section P256VerifyHelpers.

(* ============================================================================ *)
(* Part 2: Algebraic Glue & Top-Level Verification Proof                        *)
(* ============================================================================ *)

section P256VerifyProof.

import P256 P256.Fp P256.Fp.ZModpField.

lemma mont_to_fp_eq (x : int) : mont_to_fp x = fp_mont_fp x.
proof. by rewrite /mont_to_fp /fp_mont_fp R_INV_P256_eq. qed.

lemma fp_exp2_1 (x : P256.Fp.zmod) :
  P256.Fp.ZModpRing.exp x (exp 2 (W64.to_uint (W64.of_int 1))) = x * x.
proof.
  by rewrite W64.of_uintK W64_mod /W /= (_ : 2 = 1 + 1) // ZModpRing.exprS // ZModpRing.expr1.
qed.

lemma arr12_zero_valid (acc0 : W64.t Array12.t) :
  let acc =
    acc0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
        .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
        .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] in
  arr12_valid acc /\ arr12_pt acc = P256.ECInf.
proof.
  have hx : arr12_x acc0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                        .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                        .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] = 0
    by rewrite /arr12_x /val4 !Array12.get_setE //= W64.to_uint0.
  have hy : arr12_y acc0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                        .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                        .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] = 0
    by rewrite /arr12_y /val4 !Array12.get_setE //= W64.to_uint0.
  have hz : arr12_z acc0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                        .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                        .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] = 0
    by rewrite /arr12_z /val4 !Array12.get_setE //= W64.to_uint0.
  rewrite /= /arr12_valid /arr12_canon /arr12_pt /valid_jac /jac_to_pt hx hy hz fp_mont_fp_zero /=.
  by rewrite P_256_pos.
qed.

lemma arr8_pos_valid_pt (pt0 : W64.t Array8.t) (x0 x1 x2 x3 y0 y1 y2 y3 : W64.t) :
  val4 x0 x1 x2 x3 < P_256 =>
  val4 y0 y1 y2 y3 < P_256 =>
  let pt1 = pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3].[4 <- y0].[5 <- y1].[6 <- y2].[7 <- y3] in
  P256.on_curve (ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 y0 y1 y2 y3))) =>
  arr8_valid pt1 /\
  arr8_pt pt1 = ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 y0 y1 y2 y3)).
proof.
  move=> hx hy /= hon.
  by rewrite /arr8_valid /arr8_canon /arr8_pt ver_arr8_set8_x ver_arr8_set8_y hx hy /= hon.
qed.

lemma arr8_neg_flip_pt (pt0 : W64.t Array8.t) (x0 x1 x2 x3 oy0 oy1 oy2 oy3 ny0 ny1 ny2 ny3 : W64.t) :
  val4 x0 x1 x2 x3 < P_256 =>
  0 <= val4 ny0 ny1 ny2 ny3 < P_256 =>
  val4 ny0 ny1 ny2 ny3 = (- val4 oy0 oy1 oy2 oy3) %% P_256 =>
  P256.on_curve (ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 oy0 oy1 oy2 oy3))) =>
  arr8_valid (pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3].[4 <- ny0].[5 <- ny1].[6 <- ny2].[7 <- ny3]) /\
  arr8_pt (pt0.[0 <- x0].[1 <- x1].[2 <- x2].[3 <- x3].[4 <- ny0].[5 <- ny1].[6 <- ny2].[7 <- ny3]) =
    P256.ec_neg (ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 oy0 oy1 oy2 oy3))).
proof.
  move=> hx [_ hny] hmod hon.
  have hneg_fp : fp_mont_fp (val4 ny0 ny1 ny2 ny3) = - fp_mont_fp (val4 oy0 oy1 oy2 oy3)
    by rewrite hmod fp_mont_fp_neg.
  have hneg_pt :
    ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 ny0 ny1 ny2 ny3)) =
    P256.ec_neg (ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 oy0 oy1 oy2 oy3)))
    by rewrite hneg_fp.
  have hon_neg : P256.on_curve (ECAff (fp_mont_fp (val4 x0 x1 x2 x3)) (fp_mont_fp (val4 ny0 ny1 ny2 ny3)))
    by rewrite hneg_pt; exact (P256.ec_neg_on_curve _ hon).
  by rewrite /arr8_valid /arr8_canon /arr8_pt ver_arr8_set8_x ver_arr8_set8_y hx hny hon_neg hneg_fp.
qed.

lemma coz_fwd_ready_set_z (Q : P256.pt) (z_final : P256.Fp.zmod) (q : W64.t Array96.t)
    (r0 r1 r2 r3 : W64.t) :
  coz_fwd_ready Q z_final q =>
  coz_fwd_ready Q z_final q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3].
proof.
  move=> [hq0x [hq0y [hq0pt [hzf hj_all]]]].
  pose q' := q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3].
  have [_ [hx0 [hy0 [hh [hx hy]]]]] := qbuf_set4_z_props q r0 r1 r2 r3.
  rewrite /coz_fwd_ready hx0 hy0 hq0x hq0y hq0pt hzf /=.
  move=> j hj; have [hh_lt [hh_nz [hx_lt [hy_lt hpt]]]] := hj_all j hj.
  have hprod : coz_h_prod q' (j + 1) 7 = coz_h_prod q (j + 1) 7.
  - apply coz_h_prod_eq => i hi; apply hh; exact (coz_k1_7_le7 i j hj hi).
  by rewrite (hh j hj) (hx j (coz_1_7_lt8_iff j hj)) (hy j (coz_1_7_lt8_iff j hj)) hprod hh_lt hh_nz hx_lt hy_lt hpt.
qed.

lemma fp_from_mont_inv_to_mont (z_m z_std z_inv_std : int) :
  0 <= z_std < P_256 =>
  z_std = (z_m * R_INV_P256) %% P_256 =>
  fp_mont_fp z_m <> P256.Fp.zero =>
  (z_std <> 0 =>
   (z_inv_std * z_std) %% P_256 = 1 =>
   P256.Fp.inzmod z_inv_std = inv (fp_mont_fp z_m)) /\
  (z_std <> 0).
proof.
  move=> [hz0 hzp] hz_eq hzm_nz.
  have hzm_fp : fp_mont_fp z_m = P256.Fp.inzmod z_std.
  - rewrite hz_eq /fp_mont_fp.
    by apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK -P_256_eq modz_mod.
  have hz_nz : z_std <> 0.
  - by case: (z_std = 0) => [h0 | //]; have : false by apply hzm_nz; rewrite hzm_fp h0 p256_inzmod0 //.
  split; last by exact hz_nz.
  move=> _ hmul.
  have hprod1 : P256.Fp.inzmod z_inv_std * fp_mont_fp z_m = P256.Fp.one.
  - rewrite hzm_fp -P256.Fp.inzmodM.
    by apply P256.Fp.asint_inj; rewrite P256.Fp.inzmodK P256.Fp.oneE -P_256_eq hmul.
  move: hprod1 => /(congr1 (fun u => u * inv (fp_mont_fp z_m))) hinv.
  move: hinv => /=; rewrite -P256.Fp.ZModpRing.mulrA (P256.Fp.ZModpField.mulrV (fp_mont_fp z_m) hzm_nz) mulr1 mul1r.
  by move=> ->.
qed.

lemma p256_jac_x_match_iff (X Z rx_t : P256.Fp.zmod) :
  Z <> P256.Fp.zero =>
  (X = rx_t * (Z * Z) <=> X / (Z * Z) = rx_t).
proof.
  move=> hnz.
  have hzz : Z * Z <> P256.Fp.zero by apply mulf_neq0.
  split => [-> | <-]; first by rewrite -mulrA (mulfV (Z * Z) hzz) mulr1.
  by rewrite -mulrA (mulrC (inv (Z * Z)) (Z * Z)) (mulfV (Z * Z) hzz) mulr1.
qed.

lemma p256_ecdsa_R_unique (z r s : int) (Q : P256.pt) (s1 s2 : int) :
  P256.on_curve Q =>
  (s * s1) %% N_256_val = 1 =>
  (s * s2) %% N_256_val = 1 =>
  P256.ec_add (P256.ec_mul ((z %% N_256_val) * s1) G_P256) (P256.ec_mul (r * s1) Q) =
  P256.ec_add (P256.ec_mul ((z %% N_256_val) * s2) G_P256) (P256.ec_mul (r * s2) Q).
proof.
  move=> hQ hs1 hs2.
  have heqs : s1 %% N_256_val = s2 %% N_256_val by exact (p256_ecdsa_sinv_unique s s1 s2 hs1 hs2).
  have hm1 : ((z %% N_256_val) * s1) %% N_256_val = ((z %% N_256_val) * s2) %% N_256_val
    by rewrite -modzMmr heqs modzMmr.
  have hm2 : (r * s1) %% N_256_val = (r * s2) %% N_256_val
    by rewrite -modzMmr heqs modzMmr.
  rewrite (G_P256_mul_mod ((z %% N_256_val) * s1)) hm1 -(G_P256_mul_mod ((z %% N_256_val) * s2)).
  by rewrite (p256_point_mul_mod (r * s1) Q hQ) hm2 -(p256_point_mul_mod (r * s2) Q hQ).
qed.

lemma p256_ecdsa_valid_iff_R_aff (z r s qx qy w : int) (rx ry : P256.Fp.zmod) :
  1 <= r < N_256_val =>
  1 <= s < N_256_val =>
  0 <= qx < P_256_val =>
  0 <= qy < P_256_val =>
  P256.on_curve (ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy)) =>
  (s * w) %% N_256_val = 1 =>
  P256.ec_add
    (P256.ec_mul (((z %% N_256_val) * w) %% N_256_val) G_P256)
    (P256.ec_mul ((r * w) %% N_256_val) (ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy))) =
  ECAff rx ry =>
  (p256_ecdsa_valid z r s qx qy <=>
   rx = P256.Fp.inzmod r \/ (r < P256_PMN_val /\ rx = P256.Fp.inzmod (r + N_256_val))).
proof.
  move=> hr hs hqx hqy hQ hw hR.
  pose Q := ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy).
  have hRw : P256.ec_add (P256.ec_mul ((z %% N_256_val) * w) G_P256) (P256.ec_mul (r * w) Q) = ECAff rx ry
    by rewrite G_P256_mul_mod (p256_point_mul_mod (r * w) Q hQ) hR.
  split.
  - move=> [_ [_ [_ [_ [_ [s_inv rx' ry' [hsi [hR' hrx']]]]]]]].
    have heqR : ECAff rx' ry' = ECAff rx ry.
    + by rewrite -hR' -hRw; exact (p256_ecdsa_R_unique z r s Q s_inv w hQ hsi hw).
    have heqx : rx = rx' by move: heqR => [] -> _.
    by rewrite -(p256_ecdsa_x_eq_iff r rx hr) heqx.
  - move=> hrx.
    rewrite /p256_ecdsa_valid hr hs hqx hqy hQ /=.
    exists w rx ry.
    by rewrite hw hRw /= (p256_ecdsa_x_eq_iff r rx hr).
qed.

lemma p256_ecdsa_invalid_of_R_inf (z r s qx qy w : int) :
  1 <= r < N_256_val =>
  1 <= s < N_256_val =>
  0 <= qx < P_256_val =>
  0 <= qy < P_256_val =>
  P256.on_curve (ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy)) =>
  (s * w) %% N_256_val = 1 =>
  P256.ec_add
    (P256.ec_mul (((z %% N_256_val) * w) %% N_256_val) G_P256)
    (P256.ec_mul ((r * w) %% N_256_val) (ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy))) = ECInf =>
  ! p256_ecdsa_valid z r s qx qy.
proof.
  move=> hr hs hqx hqy hQ hw hR_inf.
  pose Q := ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy).
  case: (p256_ecdsa_valid z r s qx qy) => [hval | //].
  move: hval => [_ [_ [_ [_ [_ [s_inv rx ry [hsi [hR _]]]]]]]].
  have hbad : ECAff rx ry = ECInf.
  - by rewrite -hR (p256_ecdsa_R_unique z r s Q s_inv w hQ hsi hw) G_P256_mul_mod (p256_point_mul_mod (r * w) Q hQ) hR_inf.
  by [].
qed.

(* --- Local true_h & Hoare wrappers --- *)

local lemma fp_neg_regs_true_h : hoare [ P256_point_pub.M.fp_neg_regs : true ==> true ].
proof. by conseq pub_fp_neg_regs_ll. qed.

local lemma jac_dbl_true_h : hoare [ P256_point_pub.M.p256_jac_dbl_pub : true ==> true ].
proof. by conseq pub_p256_jac_dbl_pub_ll. qed.

local lemma jac_madd_true_h : hoare [ P256_point_pub.M.p256_jac_madd_pub : true ==> true ].
proof. by conseq pub_p256_jac_madd_pub_ll. qed.

local lemma ver_fn_sub_n_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_point_pub.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256
  ].
proof. by conseq (pub_fn_sub_n_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

local lemma ver_fp_sqr_n_pub_1_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = W64.of_int 1 /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sa_in)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_sqr_n_pub :
    sa = sa_in /\ cnt = W64.of_int 1 /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sa_in)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [hsa [hcnt hbd]]; byphoare (_ : sa = sa_in /\ cnt = W64.of_int 1 ==> _) => //.
    conseq (pub_fp_sqr_n_pub_pow2_spec sa_in (W64.of_int 1) hbd) => //.
    by move=> &hr _ result; rewrite fp_exp2_1.
  by conseq hspec.
qed.

local lemma ver_p256_wnaf_encode_pub_hoare (out0 : W16.t Array257.t) (su0 : W64.t Array4.t) (w0 : W64.t) :
  hoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    out = out0 /\ su = su0 /\ w = w0 /\ 2 <= W64.to_uint w0 <= 15 ==>
    0 <= W64.to_uint res.`2 <= 256 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2 + 1) = val4_arr su0 /\
    (forall j, W64.to_uint res.`2 < j < 257 => res.`1.[j] = W16.zero) /\
    (forall j, 0 <= j < 257 =>
       let dj = W16.to_sint res.`1.[j] in
       dj = 0 \/ (dj %% 2 <> 0 /\ -exp 2 (W64.to_uint w0 - 1) < dj < exp 2 (W64.to_uint w0 - 1)))
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    out = out0 /\ su = su0 /\ w = w0 /\ 2 <= W64.to_uint w0 <= 15 ==>
    0 <= W64.to_uint res.`2 <= 256 /\
    wnaf_slice res.`1 0 (W64.to_uint res.`2 + 1) = val4_arr su0 /\
    (forall j, W64.to_uint res.`2 < j < 257 => res.`1.[j] = W16.zero) /\
    (forall j, 0 <= j < 257 =>
       let dj = W16.to_sint res.`1.[j] in
       dj = 0 \/ (dj %% 2 <> 0 /\ -exp 2 (W64.to_uint w0 - 1) < dj < exp 2 (W64.to_uint w0 - 1)))
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 [h3 hw]]]; byphoare (pub_p256_wnaf_encode_pub_spec out0 su0 w0 hw) => //.
  by conseq hspec.
qed.

local lemma wnaf_encode_term_hoare (w0 : W64.t) :
  hoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    w = w0 /\ 2 <= W64.to_uint w0 <= 15 ==> 0 <= W64.to_uint res.`2 <= 256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.p256_wnaf_encode_pub :
    w = w0 /\ 2 <= W64.to_uint w0 <= 15 ==> 0 <= W64.to_uint res.`2 <= 256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 hw]; byphoare (pub_p256_wnaf_encode_pub_term w0 hw) => //.
  by conseq hspec.
qed.

local lemma ver_fp_to_mont_cold_hoare (out_in sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = P256_fp_sqrt_proof.mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_to_mont_cold_pub :
    out_p = out_in /\ sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * W4) %% P_256 /\
    val4_arr res = P256_fp_sqrt_proof.mpm (val4_arr sa_in) 1 P_256 /\
    fp_mont_fp (val4_arr res) = P256.Fp.inzmod (val4_arr sa_in)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 hlt]]; byphoare (pub_fp_to_mont_cold_pub_spec out_in sa_in hlt) => //.
  by conseq hspec.
qed.

local lemma ver_p256_curve_rhs_hoare (out_in sx_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in /\ val4_arr sx_in < P_256 ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = P256_fp_sqrt_proof.mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.p256_curve_rhs_pub :
    out_rhs = out_in /\ sx_m = sx_in /\ val4_arr sx_in < P_256 ==>
    let x_std = (val4_arr sx_in * R_INV_P256) %% P_256 in
    0 <= val4_arr res < P_256 /\
    fp_mont_fp (val4_arr res) =
      fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) * fp_mont_fp (val4_arr sx_in) -
      P256.f3 * fp_mont_fp (val4_arr sx_in) + P256.b /\
    val4_arr res = (((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) * W4) %% P_256 /\
    val4_arr res = P256_fp_sqrt_proof.mpm ((x_std * x_std * x_std - 3 * x_std + B_P256_val) %% P_256) 1 P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 hlt]]; byphoare (pub_p256_curve_rhs_pub_spec out_in sx_in hlt) => //.
  by conseq hspec.
qed.

local lemma ver_fp_from_mont_m_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_from_mont_m :
    sa = sa_in /\ val4_arr sa_in < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * R_INV_P256) %% P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 hlt]; byphoare (pub_fp_from_mont_m_spec sa_in hlt) => //.
  by conseq hspec.
qed.

local lemma ver_fp_neg_regs_hoare (x0 x1 x2 x3 : W64.t) :
  hoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_neg_regs :
    a0 = x0 /\ a1 = x1 /\ a2 = x2 /\ a3 = x3 /\ val4 x0 x1 x2 x3 < P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (- val4 x0 x1 x2 x3) %% P_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 [h3 [h4 hlt]]]]; byphoare (pub_fp_neg_regs_spec x0 x1 x2 x3 hlt) => //.
  by conseq hspec.
qed.

local lemma ver_fp_mul_cold_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fp_mul_cold_pub :
    sa = sa_in /\ sb = sb_in /\ val4_arr sa_in < P_256 /\ val4_arr sb_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    val4_arr res = (val4_arr sa_in * val4_arr sb_in * R_INV_P256) %% P_256 /\
    fp_mont_fp (val4_arr res) = fp_mont_fp (val4_arr sa_in) * fp_mont_fp (val4_arr sb_in)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 [hlt1 hlt2]]]; byphoare (pub_fp_mul_cold_pub_spec sa_in sb_in hlt1 hlt2) => //.
  by conseq hspec.
qed.

local lemma ver_fn_mul_m_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in /\ (val4_arr sa_in < N_256 \/ val4_arr sb_in < N_256) ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * val4_arr sb_in) %% N_256
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.fn_mul_m :
    sa = sa_in /\ sb = sb_in /\ (val4_arr sa_in < N_256 \/ val4_arr sb_in < N_256) ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = (val4_arr sa_in * val4_arr sb_in) %% N_256
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 hlt]]; byphoare (pub_fn_mul_m_spec sa_in sb_in hlt) => //.
  by conseq hspec.
qed.

local lemma ver_safegcd62_modinv_fp_hoare (out0 sx_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_pmod_arr /\ m_inv62 = W64.of_int P256_P_INV62 /\
    val4_arr sx_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% P_256 = 1)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_pmod_arr /\ m_inv62 = W64.of_int P256_P_INV62 /\
    val4_arr sx_in < P_256 ==>
    0 <= val4_arr res < P_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% P_256 = 1)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 [h3 [h4 hlt]]]]; byphoare (pub_safegcd62_modinv_fp_spec out0 sx_in hlt) => //.
  by conseq hspec.
qed.

local lemma ver_safegcd62_modinv_fn_hoare (out0 sx_in : W64.t Array4.t) :
  hoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_nmod_arr /\ m_inv62 = W64.of_int P256_N_INV62 /\
    val4_arr sx_in < N_256 ==>
    0 <= val4_arr res < N_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% N_256 = 1)
  ].
proof.
  have hspec : phoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_nmod_arr /\ m_inv62 = W64.of_int P256_N_INV62 /\
    val4_arr sx_in < N_256 ==>
    0 <= val4_arr res < N_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% N_256 = 1)
  ] = 1%r.
  - bypr => &m; split; first by done.
    move=> [h1 [h2 [h3 [h4 hlt]]]]; byphoare (pub_safegcd62_modinv_fn_spec out0 sx_in hlt) => //.
  by conseq hspec.
qed.

(* --- Losslessness --- *)

lemma pub_sfj_p256_verify_x86_ll :
  islossless P256_point_pub.M.sfj_p256_verify_x86.
proof.
  proc; wp; sp.
  if; last by skip.
  if; last by skip.
  sp.
  if; last by skip.
  if; last by skip.
  seq 12 : true 1%r 1%r 0%r _ (true) => //.
  - seq 10 : true 1%r 1%r 0%r _ (true) => //.
    + by wp; call pub_u256_lt_n_ll; wp; call pub_u256_is_zero_ll; wp; call pub_u256_load_be_ll; wp; skip.
    + seq 1 : true 1%r 1%r 0%r _ (true) => //.
      * if; last by skip.
        if; last by skip.
        seq 7 : true 1%r 1%r 0%r _ (true) => //.
        -- by wp; call pub_u256_lt_n_ll; wp; call pub_u256_is_zero_ll; wp; call pub_u256_load_be_ll; wp; skip.
        -- if; last by skip.
           if; last by skip.
           seq 6 : true 1%r 1%r 0%r _ (true) => //.
           ++ by wp; call pub_u256_lt_p_ll; wp; call pub_u256_load_be_ll; wp; skip.
           ++ if; last by skip.
              seq 6 : true 1%r 1%r 0%r _ (true) => //.
              ** by wp; call pub_u256_lt_p_ll; wp; call pub_u256_load_be_ll; wp; skip.
              ** by if; [wp; skip | skip].
      * if; last by skip.
        seq 25 : true 1%r 1%r 0%r _ (true) => //.
        -- by wp; call pub_p256_curve_rhs_pub_ll; wp; call pub_fp_sqr_n_pub_ll; wp;
             call pub_fp_to_mont_cold_pub_ll; wp; call pub_fp_to_mont_cold_pub_ll; wp; skip.
        -- by islossless.
  - if; last by skip.
    seq 31 : true 1%r 1%r 0%r _ (true) => //.
    + by call pub_p256_q_coz_fwd_ll; wp; call pub_fn_mul_m_ll; wp; call pub_fn_mul_m_ll; wp;
        call pub_safegcd62_modinv_pub_ll; wp; call pub_fn_sub_n_if_ge_ll; wp; call pub_u256_load_be_ll; wp; skip.
    + if; last by skip.
      seq 35 : true 1%r 1%r 0%r _ (true) => //.
      * by call pub_p256_q_coz_bwd_ll; wp; call pub_fp_to_mont_cold_pub_ll; wp;
          call pub_safegcd62_modinv_pub_ll; wp; call pub_fp_from_mont_m_ll; wp; skip.
      * seq 22 : true 1%r 1%r 0%r _ (s_bit = bit /\ -1 <= W64.to_sint bit <= 256) => //.
        -- wp; ecall (wnaf_encode_term_hoare (W64.of_int 5)); wp;
             ecall (wnaf_encode_term_hoare (W64.of_int 13)); wp; skip => &hr _ /=.
           move=> r1 htg r2 htq.
           have h : -1 <= W64.to_sint (if r1.`2 \ult r2.`2 then r2.`2 else r1.`2) <= 256
             by exact (ver_top_sint_256 r1.`2 r2.`2 htg htq).
           by move: h; case: (r1.`2 \ult r2.`2).
        -- have [hw5 hw5p] := ver_wnaf_w5_bd.
           have [hw13 hw13p] := ver_wnaf_w13_bd.
           wp; call (pub_p256_wnaf_encode_pub_term (W64.of_int 5) hw5).
           wp; call (pub_p256_wnaf_encode_pub_term (W64.of_int 13) hw13).
           by wp; skip => />.
        -- seq 1 : true 1%r 1%r 0%r _ (true) => //.
           ++ while (s_bit = bit /\ -1 <= W64.to_sint bit <= 256) (W64.to_sint bit + 1).
              ** move=> z; seq 7 : true 1%r 1%r 0%r _ (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256) => //.
                 --- seq 4 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                     +++ seq 3 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                         *** wp; call jac_dbl_true_h; skip => &hr [# -> hbd1 hbd2 hsle hz] /=.
                             have hbd : -1 <= W64.to_sint bit{hr} <= 256 by rewrite hbd1 hbd2.
                             by rewrite -?hz ?hz /=; exact (ver_bit_enter_cond bit{hr} hbd hsle).
                         *** if; last by skip.
                             seq 1 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                             ---- by if; [wp; skip | wp; call fp_neg_regs_true_h; wp; skip].
                             ---- seq 1 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                                  ++++ by call jac_madd_true_h; skip.
                                  ++++ by if; [call jac_dbl_true_h; skip | skip].
                     +++ seq 2 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                         *** by wp; skip => &hr [-> [-> hbd]] /=.
                         *** if; last by skip.
                             seq 1 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                             ---- by if; [wp; skip | wp; call fp_neg_regs_true_h; wp; skip].
                             ---- seq 1 : (s_bit = bit /\ z = W64.to_sint bit + 1 /\ 0 <= W64.to_sint bit <= 256).
                                  ++++ by call jac_madd_true_h; skip.
                                  ++++ by if; [call jac_dbl_true_h; skip | skip].
                 --- seq 4 : true 1%r 1%r 0%r _ (true) => //.
                     +++ seq 3 : true 1%r 1%r 0%r _ (true) => //; first by wp; call pub_p256_jac_dbl_pub_ll; skip.
                         if; last by skip.
                         seq 1 : true 1%r 1%r 0%r _ (true) => //; first by if; [wp; skip | wp; call pub_fp_neg_regs_ll; wp; skip].
                         seq 1 : true 1%r 1%r 0%r _ (true) => //; first by call pub_p256_jac_madd_pub_ll; skip.
                         by if; [call pub_p256_jac_dbl_pub_ll; skip | skip].
                     +++ seq 2 : true 1%r 1%r 0%r _ (true) => //; first by wp; skip.
                         if; last by skip.
                         seq 1 : true 1%r 1%r 0%r _ (true) => //; first by if; [wp; skip | wp; call pub_fp_neg_regs_ll; wp; skip].
                         seq 1 : true 1%r 1%r 0%r _ (true) => //; first by call pub_p256_jac_madd_pub_ll; skip.
                         by if; [call pub_p256_jac_dbl_pub_ll; skip | skip].
                 --- wp; skip => &hr [-> [hz hbd]] /=.
                     have [_ [hbd' hlt]] := ver_bit_dec bit{hr} 256 ver_256_bd hbd.
                     by rewrite hbd' hz hlt.
              ** skip => &hr [hs hbd]; split; [by rewrite hs hbd |].
                 by move=> bit0 s0; split; [move=> [_ hbd0] hdone; exact (ver_bit_ll_exit bit0 (ver_bit_m1_ge bit0 hbd0) hdone) | done].
           ++ seq 5 : true 1%r 1%r 0%r _ (true) => //; first by call pub_u256_is_zero_ll; wp; skip.
              if; last by skip.
              seq 19 : true 1%r 1%r 0%r _ (true) => //.
              ** by wp; call pub_fp_mul_cold_pub_ll; wp; call pub_fp_to_mont_cold_pub_ll; wp;
                   call pub_fp_sqr_n_pub_ll; wp; skip.
              ** if; first by wp; skip.
                 sp; if; last by skip.
                 sp; if; last by skip.
                 seq 25 : true 1%r 1%r 0%r _ (true) => //.
                 --- by wp; call pub_fp_mul_cold_pub_ll; wp; call pub_fp_to_mont_cold_pub_ll; wp; skip.
                 --- by if; [wp; skip | skip].
qed.

(* --- Bad-Header Spec --- *)

local lemma pub_sfj_p256_verify_x86_bad_header_hoare (m0 : global_mem_t) (inp0 gtbl0 : W64.t) :
  (inp0 = W64.zero \/ gtbl0 = W64.zero \/
   (valid_ptr_p256_inp inp0 /\
    (loadW32 m0 (W64.to_uint inp0) <> W32.of_int 1 \/
     loadW32 m0 (W64.to_uint inp0 + 4) <> W32.of_int 2))) =>
  hoare [ P256_point_pub.M.sfj_p256_verify_x86 :
    Glob.mem = m0 /\ inp = inp0 /\ g_pub_table = gtbl0 ==>
    Glob.mem = m0 /\ res = W64.of_int 3
  ].
proof.
  move=> hbad; proc.
  have [hi0 | hni] := ver_w64_em inp0 W64.zero.
  - rcondf 29; [by wp; skip => />; rewrite hi0 | by wp; skip => />].
  have [hg0 | hng] := ver_w64_em gtbl0 W64.zero.
  - rcondt 29; [by wp; skip => />; exact hni | rcondf 29; [by wp; skip => />; rewrite hg0 | by wp; skip => />]].
  have [hptr [h1 | h2]] :
    valid_ptr_p256_inp inp0 /\
    (loadW32 m0 (W64.to_uint inp0) <> W32.of_int 1 \/
     loadW32 m0 (W64.to_uint inp0 + 4) <> W32.of_int 2)
    by case: hbad => [hc | [hc | ]]; [by move: hni; rewrite hc | by move: hng; rewrite hc |].
  - have [_ [hp0 [hp4 _]]] := inp_ptrs_valid inp0 hptr.
    rcondt 29; [by wp; skip => />; exact hni |].
    rcondt 29; [by wp; skip => />; exact hng |].
    rcondf 33; [by wp; skip => />; rewrite ?hp0; exact h1 | by wp; skip => />].
  - have [_ [hp0 [hp4 _]]] := inp_ptrs_valid inp0 hptr.
    have [habi | habi_ne] := ver_w32_em (loadW32 m0 (W64.to_uint inp0)) (W32.of_int 1).
    + rcondt 29; [by wp; skip => />; exact hni |].
      rcondt 29; [by wp; skip => />; exact hng |].
      rcondt 33; [by wp; skip => />; rewrite ?hp0 habi |].
      rcondf 33; [by wp; skip => />; rewrite hp4; exact h2 | by wp; skip => />].
    + rcondt 29; [by wp; skip => />; exact hni |].
      rcondt 29; [by wp; skip => />; exact hng |].
      rcondf 33; [by wp; skip => />; rewrite ?hp0; exact habi_ne | by wp; skip => />].
qed.

lemma pub_sfj_p256_verify_x86_bad_header_spec (m0 : global_mem_t) (inp0 gtbl0 : W64.t) :
  (inp0 = W64.zero \/ gtbl0 = W64.zero \/
   (valid_ptr_p256_inp inp0 /\
    (loadW32 m0 (W64.to_uint inp0) <> W32.of_int 1 \/
     loadW32 m0 (W64.to_uint inp0 + 4) <> W32.of_int 2))) =>
  phoare [ P256_point_pub.M.sfj_p256_verify_x86 :
    Glob.mem = m0 /\ inp = inp0 /\ g_pub_table = gtbl0 ==>
    Glob.mem = m0 /\ res = W64.of_int 3
  ] = 1%r.
proof.
  move=> hbad.
  conseq (: true ==> true) (pub_sfj_p256_verify_x86_bad_header_hoare m0 inp0 gtbl0 hbad) => //.
  exact pub_sfj_p256_verify_x86_ll.
qed.

(* --- Main Verification Hoare & Spec --- *)

local op ver_static_inv (mem_cur m0 : global_mem_t) (gtbl0 : W64.t)
    (r_in s_in qx_in qy_in z_in : int)
    (s_gtbl s_status : W64.t) (sr sw su1 su2 : W64.t Array4.t)
    (qbuf : W64.t Array96.t) (wnaf_g wnaf_q : W16.t Array257.t) (top_g : W64.t) : bool =
  mem_cur = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
  1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
  0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
  P256.on_curve (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in)) /\
  val4_arr sr = r_in /\
  0 <= val4_arr sw < N_256_val /\
  (s_in * val4_arr sw) %% N_256_val = 1 /\
  val4_arr su1 = ((z_in %% N_256_val) * val4_arr sw) %% N_256_val /\
  val4_arr su2 = (r_in * val4_arr sw) %% N_256_val /\
  (forall j, 0 <= j < 8 =>
    qbuf_x qbuf j < P_256 /\
    qbuf_y qbuf j < P_256 /\
    arr8_valid (qbuf_pt_arr qbuf j) /\
    arr8_pt (qbuf_pt_arr qbuf j) = P256.ec_mul (2 * j + 1) (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in))) /\
  0 <= W64.to_uint top_g <= 256 /\
  wnaf_slice wnaf_g 0 (W64.to_uint top_g + 1) = val4_arr su1 /\
  wnaf_slice wnaf_q 0 (W64.to_uint top_g + 1) = val4_arr su2 /\
  (forall j, 0 <= j < 257 =>
    let dj = W16.to_sint wnaf_g.[j] in
    dj = 0 \/ (dj %% 2 <> 0 /\ -4096 < dj < 4096)) /\
  (forall j, 0 <= j < 257 =>
    let dj = W16.to_sint wnaf_q.[j] in
    dj = 0 \/ (dj %% 2 <> 0 /\ -16 < dj < 16)).

lemma pub_sfj_p256_verify_x86_hoare (m0 : global_mem_t) (inp0 gtbl0 : W64.t) :
  valid_ptr_p256_inp inp0 =>
  valid_ptr_p256_gtbl gtbl0 =>
  valid_p256_pub_gtbl m0 gtbl0 =>
  loadW32 m0 (W64.to_uint inp0) = W32.of_int 1 =>
  loadW32 m0 (W64.to_uint inp0 + 4) = W32.of_int 2 =>
  hoare [ P256_point_pub.M.sfj_p256_verify_x86 :
    Glob.mem = m0 /\ inp = inp0 /\ g_pub_table = gtbl0 ==>
    Glob.mem = m0 /\
    res =
      (if p256_ecdsa_valid
            (load_be32 m0 (inp0 + W64.of_int 8))
            (load_be32 m0 (inp0 + W64.of_int 104))
            (load_be32 m0 (inp0 + W64.of_int 136))
            (load_be32 m0 (inp0 + W64.of_int 40))
            (load_be32 m0 (inp0 + W64.of_int 72))
       then W64.zero else W64.one)
  ].
proof.
  move=> hptr hgptr hgtbl habi_eq hsuite_eq.
  have [hnzp [hp0 [hp4 [hp8 [hp40 [hp72 [hp104 hp136]]]]]]] := inp_ptrs_valid inp0 hptr.
  have hnzg := gtbl_ptr_nz gtbl0 hgptr.
  proc.
  pose z_in := load_be32 m0 (inp0 + W64.of_int 8).
  pose qx_in := load_be32 m0 (inp0 + W64.of_int 40).
  pose qy_in := load_be32 m0 (inp0 + W64.of_int 72).
  pose r_in := load_be32 m0 (inp0 + W64.of_int 104).
  pose s_in := load_be32 m0 (inp0 + W64.of_int 136).
  have [hz_lo hz_hi] := load_be32_bounds m0 (inp0 + W64.of_int 8).
  have [hqx_lo hqx_hi] := load_be32_bounds m0 (inp0 + W64.of_int 40).
  have [hqy_lo hqy_hi] := load_be32_bounds m0 (inp0 + W64.of_int 72).
  have [hr_lo hr_hi] := load_be32_bounds m0 (inp0 + W64.of_int 104).
  have [hs_lo hs_hi] := load_be32_bounds m0 (inp0 + W64.of_int 136).
  seq 28 : (Glob.mem = m0 /\ inp = inp0 /\ g_pub_table = gtbl0).
  - by wp; skip => />.
  rcondt 1; first by wp; skip => />; exact hnzp.
  rcondt 1; first by wp; skip => />; exact hnzg.
  seq 4 : (Glob.mem = m0 /\ s_inp = inp0 /\ inp = inp0 /\ s_gtbl = gtbl0 /\
           abi = W32.of_int 1 /\ suite = W32.of_int 2).
  - by wp; skip => &hr [-> [-> ->]] /=; rewrite ?hp0 hp4 habi_eq hsuite_eq.
  rcondt 1; first by wp; skip => />.
  rcondt 1; first by wp; skip => />.

  (* Stage 2: Load & Range Check r, s, qx, qy *)
  seq 11 : (
    Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
    (ok = W64.zero \/ ok = W64.one) /\
    (ok = W64.one <=>
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val) /\
    (ok = W64.one =>
      val4_arr sr = r_in /\ val4_arr ss = s_in /\ val4_arr sqx = qx_in /\ val4_arr sqy = qy_in)
  ).
  - seq 10 : (
      Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ inp = inp0 /\ s_status = W64.one /\
      val4_arr sr = r_in /\
      (nz = W64.zero <=> r_in = 0) /\
      (lt_ok <> W64.zero <=> r_in < N_256_val) /\
      ok = W64.zero
    ).
    + wp; ecall (pub_u256_lt_n_hoare r0 r1 r2 r3);
        ecall (pub_u256_is_zero_hoare r0 r1 r2 r3);
        wp; ecall (pub_u256_load_be_hoare m0 inp0 104 hp104); wp; skip => &hr [-> [-> [-> [-> _]]]] /=.
      move=> rm [hrm _] /= rnz hrnz rlt [_ hrlt].
      by rewrite /val4_arr !Array4.get_setE //= hrnz hrlt hrm N_256_eq.
    if; last first.
    + skip => &hr [[hm0 [hsinp [hsgtbl [hinp [hstat [hsr [hnz [hlt ->]]]]]]]] hzn] /=.
      have hnz0 : nz{hr} = W64.zero by move: hzn; case: (nz{hr} = W64.zero).
      have hr_z : r_in = 0 by rewrite -hnz hnz0.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 hr_z /=.
    if; last first.
    + skip => &hr [[[hm0 [hsinp [hsgtbl [hinp [hstat [hsr [hnz [hlt ->]]]]]]]] hr_nz] hge] /=.
      have hr_ge : !(r_in < N_256_val) by rewrite -hlt.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 (ver_gt_n_invalid r_in N_256_val hr_ge) /=.
    seq 7 : (
      Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ inp = inp0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ val4_arr sr = r_in /\ val4_arr ss = s_in /\
      (nz = W64.zero <=> s_in = 0) /\
      (lt_ok <> W64.zero <=> s_in < N_256_val) /\
      ok = W64.zero
    ).
    + wp; ecall (pub_u256_lt_n_hoare r0 r1 r2 r3);
        ecall (pub_u256_is_zero_hoare r0 r1 r2 r3);
        wp; ecall (pub_u256_load_be_hoare m0 inp0 136 hp136); skip => &hr [[[hm0 [hsinp [hsgtbl [hinp [hstat [hsr [hnz [hlt hok]]]]]]]] hr_nz] hr_lt] /=.
      have hr_ne0 : r_in <> 0.
      * by case: (r_in = 0) => [h0 | //]; have : false by apply hr_nz; rewrite hnz h0.
      have hr_ltN : r_in < N_256_val by rewrite -hlt; exact hr_lt.
      have hr1 : 1 <= r_in < N_256_val by rewrite (ver_r_pos_ge1 r_in hr_lo hr_ne0) hr_ltN.
      rewrite hm0 hinp /= => sm [hsm _] /= snz hsnz slt [_ hslt].
      by rewrite hsinp hsgtbl hstat hsr hr1 hsnz hslt hok /val4_arr !Array4.get_setE //= hsm N_256_eq.
    if; last first.
    + skip => &hr [[hm0 [hsinp [hsgtbl [hinp [hstat [hr1 [hsr [hss [hnz [hlt ->]]]]]]]]]] hzn] /=.
      have hnz0 : nz{hr} = W64.zero by move: hzn; case: (nz{hr} = W64.zero).
      have hs_z : s_in = 0 by rewrite -hnz hnz0.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 hs_z /=.
    if; last first.
    + skip => &hr [[[hm0 [hsinp [hsgtbl [hinp [hstat [hr1 [hsr [hss [hnz [hlt ->]]]]]]]]]] hs_nz] hge] /=.
      have hs_ge : !(s_in < N_256_val) by rewrite -hlt.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 (ver_gt_n_invalid s_in N_256_val hs_ge) /=.
    seq 6 : (
      Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ inp = inp0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      val4_arr sr = r_in /\ val4_arr ss = s_in /\ val4_arr sqx = qx_in /\
      (lt_ok <> W64.zero <=> qx_in < P_256_val) /\
      ok = W64.zero
    ).
    + wp; ecall (pub_u256_lt_p_hoare r0 r1 r2 r3);
        wp; ecall (pub_u256_load_be_hoare m0 inp0 40 hp40); skip => &hr [[[hm0 [hsinp [hsgtbl [hinp [hstat [hr1 [hsr [hss [hnz [hlt hok]]]]]]]]]] hs_nz] hs_lt] /=.
      have hs_ne0 : s_in <> 0.
      * by case: (s_in = 0) => [h0 | //]; have : false by apply hs_nz; rewrite hnz h0.
      have hs_ltN : s_in < N_256_val by rewrite -hlt; exact hs_lt.
      have hs1 : 1 <= s_in < N_256_val by rewrite (ver_r_pos_ge1 s_in hs_lo hs_ne0) hs_ltN.
      rewrite hm0 hinp /= => xqm [hxqm _] /= xlt [_ hxlt].
      by rewrite hsinp hsgtbl hstat hsr hss hr1 hs1 hxlt hok /val4_arr !Array4.get_setE //= hxqm P_256_eq.
    if; last first.
    + skip => &hr [[hm0 [hsinp [hsgtbl [hinp [hstat [hr1 [hs1 [hsr [hss [hsqx [hlt ->]]]]]]]]]]] hge] /=.
      have hqx_ge : !(qx_in < P_256_val) by rewrite -hlt.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 hqx_ge /=.
    seq 6 : (
      Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\ 0 <= qx_in < P_256_val /\
      val4_arr sr = r_in /\ val4_arr ss = s_in /\ val4_arr sqx = qx_in /\ val4_arr sqy = qy_in /\
      (lt_ok <> W64.zero <=> qy_in < P_256_val) /\
      ok = W64.zero
    ).
    + wp; ecall (pub_u256_lt_p_hoare r0 r1 r2 r3);
        wp; ecall (pub_u256_load_be_hoare m0 inp0 72 hp72); skip => &hr [[hm0 [hsinp [hsgtbl [hinp [hstat [hr1 [hs1 [hsr [hss [hsqx [hlt hok]]]]]]]]]]] hlt_qx] /=.
      have hqx_ltP : qx_in < P_256_val by rewrite -hlt; exact hlt_qx.
      have hqx1 : 0 <= qx_in < P_256_val by rewrite hqx_lo hqx_ltP.
      rewrite hm0 hinp /= => yqm [hyqm _] /= ylt [_ hylt].
      by rewrite hsinp hsgtbl hstat hsr hss hsqx hr1 hs1 hqx1 hylt hok /val4_arr !Array4.get_setE //= hyqm P_256_eq.
    if.
    + wp; skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hr1 [hs1 [hqx1 [hsr [hss [hsqx [hsqy [hlt _]]]]]]]]]]]] hlt_qy] /=.
      have hqy_ltP : qy_in < P_256_val by rewrite -hlt; exact hlt_qy.
      have hqy1 : 0 <= qy_in < P_256_val by rewrite hqy_lo hqy_ltP.
      by rewrite hm0 hsinp hsgtbl hstat /= hr1 hs1 hqx1 hqy1 hsr hss hsqx hsqy.
    + skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hr1 [hs1 [hqx1 [hsr [hss [hsqx [hsqy [hlt ->]]]]]]]]]]]] hge] /=.
      have hqy_ge : !(qy_in < P_256_val) by rewrite -hlt.
      by rewrite hm0 hsinp hsgtbl hstat /= w64_0_ne_1 hqy_ge /=.

  (* Stage 3: Curve Point Q Check *)
  seq 1 : (
    Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
    (ok = W64.zero \/ ok = W64.one) /\
    (ok = W64.one <=>
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
      P256.on_curve (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in))) /\
    (ok = W64.one =>
      val4_arr sr = r_in /\ val4_arr ss = s_in /\
      arr8_valid q_aff /\
      arr8_pt q_aff = ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in))
  ).
  - if.
    + seq 36 : (
        Glob.mem = m0 /\ s_inp = inp0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
        ok = W64.one /\
        1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
        0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
        val4_arr sr = r_in /\ val4_arr ss = s_in /\
        arr8_canon q_aff /\
        arr8_pt q_aff = ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in) /\
        (t = W64.zero <=> P256.on_curve (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in)))
      ).
      * wp; ecall (ver_p256_curve_rhs_hoare srhs qxm);
          wp; ecall (ver_fp_sqr_n_pub_1_hoare slhs);
          wp; ecall (ver_fp_to_mont_cold_hoare qym sqy);
          wp; ecall (ver_fp_to_mont_cold_hoare qxm sqx);
          skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hok [hiff hvals]]]]]] hok_nz] /=.
        have hok1 : ok{hr} = W64.one by move: hok hok_nz; case: (ok{hr} = W64.zero).
        have [hr1 [hs1 [hqx1 hqy1]]] : 1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\ 0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val
          by rewrite -hiff hok1.
        have [hqx_lo' hqx_lt] := hqx1.
        have [hqy_lo' hqy_lt] := hqy1.
        have [hsr [hss [hsqx hsqy]]] := hvals hok1.
        have hx_p : val4_arr sqx{hr} < P_256 by rewrite hsqx P_256_eq; exact hqx_lt.
        have hy_p : val4_arr sqy{hr} < P_256 by rewrite hsqy P_256_eq; exact hqy_lt.
        rewrite hx_p /= => rqx [hrqx_bd [_ [_ hqx_fp]]] /=.
        have [hrqx_lo hrqx_lt] := hrqx_bd.
        rewrite hy_p /= => rqy [hrqy_bd [_ [_ hqy_fp]]] /=.
        have [hrqy_lo hrqy_lt] := hrqy_bd.
        have hslhs_eq :
          val4_arr slhs{hr}.[0 <- rqy.[0]].[1 <- rqy.[1]].[2 <- rqy.[2]].[3 <- rqy.[3]] = val4_arr rqy
          by rewrite /val4_arr !Array4.get_setE //=.
        rewrite hslhs_eq hrqy_lt /= => rlhs [hrlhs_bd hrlhs_fp] /=.
        rewrite hrqx_lt /= => rrhs [hrrhs_bd [hrrhs_fp _]] /=.
        have hc_x : arr8_x q_aff{hr}.[0 <- rqx.[0]].[1 <- rqx.[1]].[2 <- rqx.[2]].[3 <- rqx.[3]]
                                    .[4 <- rqy.[0]].[5 <- rqy.[1]].[6 <- rqy.[2]].[7 <- rqy.[3]] = val4_arr rqx
          by rewrite /arr8_x /val4_arr !Array8.get_setE //=.
        have hc_y : arr8_y q_aff{hr}.[0 <- rqx.[0]].[1 <- rqx.[1]].[2 <- rqx.[2]].[3 <- rqx.[3]]
                                    .[4 <- rqy.[0]].[5 <- rqy.[1]].[6 <- rqy.[2]].[7 <- rqy.[3]] = val4_arr rqy
          by rewrite /arr8_y /val4_arr !Array8.get_setE //=.
        rewrite hsqx in hqx_fp.
        rewrite hsqy in hqy_fp.
        rewrite hm0 hsinp hsgtbl hstat hok1 hr1 hs1 hqx1 hqy1 hsr hss /arr8_canon /arr8_pt hc_x hc_y hrqx_lt hrqy_lt hqx_fp hqy_fp.
        rewrite xor_or4_zero_iff -/(val4_arr rlhs) -/(val4_arr rrhs).
        rewrite -(fp_mont_fp_eq_iff (val4_arr rlhs) (val4_arr rrhs) hrlhs_bd hrrhs_bd).
        by rewrite hrlhs_fp hrrhs_fp hqx_fp hqy_fp P256_a_eq_m3 mulNr.
      * if.
        -- wp; skip => &hr [[hm0 [hsinp [hsgtbl [hstat [_ [hr1 [hs1 [hqx1 [hqy1 [hsr [hss [hcanon [hpt hon_iff]]]]]]]]]]]]] htnz] /=.
           have hnot_on : ! P256.on_curve (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in))
             by rewrite -hon_iff; exact htnz.
           move: hnot_on; rewrite /= => hnot_on.
           by rewrite hm0 hsinp hsgtbl hstat w64_0_ne_1 hnot_on /=.
        -- skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hok1 [hr1 [hs1 [hqx1 [hqy1 [hsr [hss [hcanon [hpt hon_iff]]]]]]]]]]]]] ht0].
           have ht_eq : t{hr} = W64.zero by move: ht0; case: (t{hr} = W64.zero).
           have hon : P256.on_curve (ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in))
             by rewrite -hon_iff ht_eq.
           by rewrite hm0 hsinp hsgtbl hstat hok1 hr1 hs1 hqx1 hqy1 hsr hss /arr8_valid hcanon hpt !hon /=.
    + skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hok [hiff hvals]]]]]] hnok] /=.
      have hok0 : ok{hr} = W64.zero by move: hok hnok; case: (ok{hr} = W64.zero).
      have hbad : !(1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\ 0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val)
        by rewrite -hiff hok0 w64_0_ne_1.
      rewrite hok0 hm0 hsinp hsgtbl hstat /= w64_0_ne_1 /=.
      case: (1 <= r_in < N_256_val) => [hr1 | //].
      case: (1 <= s_in < N_256_val) => [hs1 | //].
      case: (0 <= qx_in < P_256_val) => [hqx1 | //].
      case: (0 <= qy_in < P_256_val) => [hqy1 | //].
      by move: hbad; rewrite hr1 hs1 hqx1 hqy1.

  (* Stage 4: Verification Core *)
  seq 1 : (
    Glob.mem = m0 /\
    s_status =
      (if p256_ecdsa_valid z_in r_in s_in qx_in qy_in then W64.zero else W64.one)
  ).
  - if; last first.
    + skip => &hr [[hm0 [_ [_ [hstat [hok [hiff _]]]]]] hnok] /=.
      have hok0 : ok{hr} = W64.zero by move: hok hnok; case: (ok{hr} = W64.zero).
      have hbad : ! p256_ecdsa_valid z_in r_in s_in qx_in qy_in.
      * case: (p256_ecdsa_valid z_in r_in s_in qx_in qy_in) => [hval | //].
        move: hval => [hr [hs [hqx [hqy [hon _]]]]].
        have h1 : ok{hr} = W64.one by rewrite hiff hr hs hqx hqy hon.
        by move: h1; rewrite hok0 w64_0_ne_1.
      by rewrite hm0 hstat hbad /=.

    (* True branch of Stage 4: valid range & curve point Q *)
    pose Q := ECAff (P256.Fp.inzmod qx_in) (P256.Fp.inzmod qy_in).
    (* Stage 4a: z mod n, w = s^-1 mod n, u1, u2, q_coz_fwd *)
    seq 31 : (
      Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
      P256.on_curve Q /\
      val4_arr sr = r_in /\
      0 <= val4_arr sw < N_256_val /\
      (s_in * val4_arr sw) %% N_256_val = 1 /\
      0 <= val4_arr su1 < N_256_val /\
      0 <= val4_arr su2 < N_256_val /\
      val4_arr su1 = ((z_in %% N_256_val) * val4_arr sw) %% N_256_val /\
      val4_arr su2 = (r_in * val4_arr sw) %% N_256_val /\
      ok = W64.one /\
      qbuf_z qbuf < P_256 /\
      coz_fwd_ready Q (fp_mont_fp (qbuf_z qbuf)) qbuf
    ).
    + ecall (pub_p256_q_coz_fwd_hoare qbuf q_aff);
        wp; ecall (ver_fn_mul_m_hoare sr sw);
        wp; ecall (ver_fn_mul_m_hoare sz sw);
        wp; ecall (ver_safegcd62_modinv_fn_hoare sw ss);
        wp; ecall (ver_fn_sub_n_if_ge_hoare r0 r1 r2 r3 t);
        wp; ecall (pub_u256_load_be_hoare m0 inp0 8 hp8);
        wp; skip => &hr [[hm0 [hsinp [hsgtbl [hstat [hok [hiff hvals]]]]]] hok_nz] /=.
      have hok1 : ok{hr} = W64.one by move: hok hok_nz; case: (ok{hr} = W64.zero).
      have [hr1 [hs1 [hqx1 [hqy1 honQ]]]] :
        1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
        0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\ P256.on_curve Q
        by rewrite -hiff hok1.
      have [hr1_lo hr1_hi] := hr1.
      have [hs1_lo hs1_hi] := hs1.
      have [hsr [hss [hqaff_v hqaff_pt]]] := hvals hok1.
      rewrite hm0 hsinp /= => rz [hrz_eq hrz_bd] /=.
      rewrite (ver_z_lt_2n _ hrz_bd) /= => rsz [hsz_bd hsz_eq] /=.
      have [hsz_lo hsz_hi] := hsz_bd.
      rewrite smod_n_eq p256_n_inv62_eq hss N_256_eq hs1_hi /= => rsw [hsw_bd [_ hsw_inv]] /=.
      have hsw_inv' : (s_in * val4_arr rsw) %% N_256_val = 1
        by rewrite IntID.mulrC; apply hsw_inv; exact (ver_ge1_neq0 s_in hs1_lo).
      have hsz_n : val4_arr sz{hr}.[0 <- rsz.`1].[1 <- rsz.`2].[2 <- rsz.`3].[3 <- rsz.`4] = z_in %% N_256_val
        by rewrite /val4_arr !Array4.get_setE //= /z_in hsz_eq hrz_eq N_256_eq.
      have hsz_lt_n : val4_arr sz{hr}.[0 <- rsz.`1].[1 <- rsz.`2].[2 <- rsz.`3].[3 <- rsz.`4] < N_256_val
        by rewrite /val4_arr !Array4.get_setE //= -N_256_eq hsz_hi.
      have hsr_lt_n : val4_arr sr{hr} < N_256_val by rewrite hsr hr1_hi.
      rewrite hsz_lt_n /= => ru1 [hu1_bd hu1_eq] /=.
      rewrite hsr_lt_n /= => ru2 [hu2_bd hu2_eq] /=.
      rewrite hqaff_v /=; move=> [rqbuf rok] [hqok [hqz hqready]].
      have hsu1_val : val4_arr su1{hr}.[0 <- ru1.`1].[1 <- ru1.`2].[2 <- ru1.`3].[3 <- ru1.`4] = val4 ru1.`1 ru1.`2 ru1.`3 ru1.`4
        by rewrite /val4_arr !Array4.get_setE //=.
      have hsu2_val : val4_arr su2{hr}.[0 <- ru2.`1].[1 <- ru2.`2].[2 <- ru2.`3].[3 <- ru2.`4] = val4 ru2.`1 ru2.`2 ru2.`3 ru2.`4
        by rewrite /val4_arr !Array4.get_setE //=.
      rewrite hsgtbl hstat hr1 hs1_lo hqx1 hqy1 honQ hsr hsw_bd hsw_inv' hsu1_val hsu2_val hu1_bd hu2_bd.
      rewrite hu1_eq hu2_eq hsz_n hsr hqok hqz /=.
      by rewrite hqaff_pt in hqready; exact hqready.

    (* L2985: if (ok <> 0) *)
    rcondt 1; first by wp; skip => /> *; rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.

    (* Stage 4b: invert Z_acc and run q_coz_bwd *)
    seq 35 : (
      Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
      P256.on_curve Q /\
      val4_arr sr = r_in /\
      0 <= val4_arr sw < N_256_val /\
      (s_in * val4_arr sw) %% N_256_val = 1 /\
      0 <= val4_arr su1 < N_256_val /\
      0 <= val4_arr su2 < N_256_val /\
      val4_arr su1 = ((z_in %% N_256_val) * val4_arr sw) %% N_256_val /\
      val4_arr su2 = (r_in * val4_arr sw) %% N_256_val /\
      forall j, 0 <= j < 8 =>
        qbuf_x qbuf j < P_256 /\
        qbuf_y qbuf j < P_256 /\
        arr8_valid (qbuf_pt_arr qbuf j) /\
        arr8_pt (qbuf_pt_arr qbuf j) = P256.ec_mul (2 * j + 1) Q
    ).
    + exlim qbuf => qbuf_i.
      pose zf0 := fp_mont_fp (qbuf_z qbuf_i).
      seq 34 : (
        Glob.mem = m0 /\ s_gtbl = gtbl0 /\ s_status = W64.one /\
        1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
        0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
        P256.on_curve Q /\
        val4_arr sr = r_in /\
        0 <= val4_arr sw < N_256_val /\
        (s_in * val4_arr sw) %% N_256_val = 1 /\
        0 <= val4_arr su1 < N_256_val /\
        0 <= val4_arr su2 < N_256_val /\
        val4_arr su1 = ((z_in %% N_256_val) * val4_arr sw) %% N_256_val /\
        val4_arr su2 = (r_in * val4_arr sw) %% N_256_val /\
        coz_fwd_ready Q zf0 qbuf /\
        qbuf_z qbuf < P_256 /\
        fp_mont_fp (qbuf_z qbuf) = inv zf0
      ).
      * wp; ecall (ver_fp_to_mont_cold_hoare stmp sz_inv_std);
          wp; ecall (ver_safegcd62_modinv_fp_hoare sz_inv_std sz_std);
          wp; ecall (ver_fp_from_mont_m_hoare sz_acc);
          wp; skip => &hr [hqbi [hm0 [hsgtbl [hstat [hr1 [hs1 [hqx1 [hqy1 [honQ [hsr [hsw_bd [hsw_inv [hu1_bd [hu2_bd [hu1_eq [hu2_eq [_ [hqz hready]]]]]]]]]]]]]]]]]] /=.
        have hzf_nz : zf0 <> P256.Fp.zero by have [_ [_ [_ [hneq _]]]] := hready; rewrite /zf0 hqbi.
        have hszacc_eq : val4_arr sz_acc{hr}.[0 <- qbuf{hr}.[92]].[1 <- qbuf{hr}.[93]].[2 <- qbuf{hr}.[94]].[3 <- qbuf{hr}.[95]] = qbuf_z qbuf_i
          by rewrite /qbuf_z /val4_arr /qbuf_slot4 !Array4.get_setE //= hqbi.
        rewrite -hqbi in hqz.
        rewrite hszacc_eq hqz /= => rzstd [hrzstd_bd hrzstd_eq] /=.
        have [_ hrzstd_lt] := hrzstd_bd.
        have hszstd_eq : val4_arr sz_std{hr}.[0 <- rzstd.`1].[1 <- rzstd.`2].[2 <- rzstd.`3].[3 <- rzstd.`4] = val4 rzstd.`1 rzstd.`2 rzstd.`3 rzstd.`4
          by rewrite /val4_arr !Array4.get_setE //=.
        rewrite smod_p_eq p256_p_inv62_eq hszstd_eq hrzstd_lt /= => rinv [hrinv_bd [_ hrinv_mod]] /=.
        have [_ hrinv_lt] := hrinv_bd.
        have [hinv_imp hstd_nz] := fp_from_mont_inv_to_mont (qbuf_z qbuf_i) (val4 rzstd.`1 rzstd.`2 rzstd.`3 rzstd.`4) (val4_arr rinv) hrzstd_bd hrzstd_eq hzf_nz.
        have hinv_fp : P256.Fp.inzmod (val4_arr rinv) = inv zf0
          by apply hinv_imp => //; apply hrinv_mod; rewrite ?hszstd_eq; exact hstd_nz.
        rewrite hrinv_lt /= => rtmp [hrtmp_bd [_ [_ htmp_fp]]] /=.
        have [_ hrtmp_lt] := hrtmp_bd.
        have hqb_z' : qbuf_z qbuf{hr}.[92 <- rtmp.[0]].[93 <- rtmp.[1]].[94 <- rtmp.[2]].[95 <- rtmp.[3]] = val4_arr rtmp
          by rewrite /qbuf_z /val4_arr /qbuf_slot4 !Array4.initiE //= !Array96.get_setE //=.
        have hready' : coz_fwd_ready Q zf0 qbuf{hr} by rewrite /zf0 hqbi; exact hready.
        rewrite hqb_z' htmp_fp hinv_fp hrtmp_lt.
        by rewrite hm0 hsgtbl hstat hr1 hs1 hqx1 hqy1 honQ hsr hsw_bd hsw_inv hu1_bd hu2_bd hu1_eq hu2_eq (coz_fwd_ready_set_z Q zf0 qbuf{hr} _ _ _ _ hready').
      * exlim qbuf => qbuf_b.
        ecall (pub_p256_q_coz_bwd_hoare Q zf0 qbuf_b); skip => &hr [hqbb [hm0 [hsgtbl [hstat [hr1 [hs1 [hqx1 [hqy1 [honQ [hsr [hsw_bd [hsw_inv [hu1_bd [hu2_bd [hu1_eq [hu2_eq [hready [hqz hzinv]]]]]]]]]]]]]]]]]] /=.
        rewrite hqbb honQ hready hqz hzinv /= => rqbuf hres.
        by rewrite hm0 hsgtbl hstat hr1 hs1 hqx1 hqy1 hsr hsw_bd hsw_inv hu1_bd hu2_bd hu1_eq hu2_eq /=; exact hres.

    (* Stage 4c: wNAF encode su1 (w=13) and su2 (w=5) & init acc = inf *)
    seq 22 : (
      ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
        s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
      s_bit = bit /\
      W64.to_sint bit = W64.to_uint top_g /\
      -1 <= W64.to_sint bit <= W64.to_uint top_g /\
      arr12_valid acc /\
      arr12_pt acc =
        P256.ec_add
          (P256.ec_mul (wnaf_slice wnaf_g (W64.to_sint bit + 1) (W64.to_uint top_g - W64.to_sint bit)) G_P256)
          (P256.ec_mul (wnaf_slice wnaf_q (W64.to_sint bit + 1) (W64.to_uint top_g - W64.to_sint bit)) Q)
    ).
    + wp; ecall (ver_p256_wnaf_encode_pub_hoare wnaf_q su2 (W64.of_int 5));
        wp; ecall (ver_p256_wnaf_encode_pub_hoare wnaf_g su1 (W64.of_int 13));
        wp; skip => &hr [hm0 [hsgtbl [hstat [hr1 [hs1 [hqx1 [hqy1 [honQ [hsr [hsw_bd [hsw_inv [hu1_bd [hu2_bd [hu1_eq [hu2_eq hqbuf]]]]]]]]]]]]]]] /=.
      move=> [wg tg] [htg_bd [hwg_sl [hwg_0 hwg_all]]] /=.
      move=> [wq tq] [htq_bd [hwq_sl [hwq_0 hwq_all]]] /=.
      have [htop_bd [htg_le [htq_le [htop_sint htop_neg]]]] := ver_top_max_props tg tq htg_bd htq_bd.
      have [hacc_v hacc_pt] := arr12_zero_valid acc{hr}.
      have hmain : forall (top0 : W64.t),
        0 <= W64.to_uint top0 <= 256 =>
        W64.to_uint tg <= W64.to_uint top0 =>
        W64.to_uint tq <= W64.to_uint top0 =>
        W64.to_sint top0 = W64.to_uint top0 =>
        -1 <= W64.to_sint top0 <= W64.to_uint top0 =>
        ver_static_inv Glob.mem{hr} m0 gtbl0 r_in s_in qx_in qy_in z_in
          s_gtbl{hr} s_status{hr} sr{hr} sw{hr} su1{hr} su2{hr} qbuf{hr} wg wq top0 /\
        W64.to_sint top0 = W64.to_uint top0 /\
        -1 <= W64.to_sint top0 <= W64.to_uint top0 /\
        arr12_valid acc{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                           .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                           .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] /\
        arr12_pt acc{hr}.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero]
                        .[4 <- W64.zero].[5 <- W64.zero].[6 <- W64.zero].[7 <- W64.zero]
                        .[8 <- W64.zero].[9 <- W64.zero].[10 <- W64.zero].[11 <- W64.zero] =
        P256.ec_add
          (P256.ec_mul (wnaf_slice wg (W64.to_sint top0 + 1) (W64.to_uint top0 - W64.to_sint top0)) G_P256)
          (P256.ec_mul (wnaf_slice wq (W64.to_sint top0 + 1) (W64.to_uint top0 - W64.to_sint top0)) Q).
      * move=> top0 htop_bd' htg_le' htq_le' htop_sint' htop_neg'.
        have hwg_pad : wnaf_slice wg 0 (W64.to_uint top0 + 1) = val4_arr su1{hr}.
        - rewrite -hwg_sl; apply wnaf_slice_pad0 => //; [exact (ver_pad0_bd (W64.to_uint tg) (W64.to_uint top0) htg_bd htg_le') | move=> j hj; apply hwg_0; exact (ver_pad0_idx j (W64.to_uint tg) (W64.to_uint top0) htop_bd' hj)].
        have hwq_pad : wnaf_slice wq 0 (W64.to_uint top0 + 1) = val4_arr su2{hr}.
        - rewrite -hwq_sl; apply wnaf_slice_pad0 => //; [exact (ver_pad0_bd (W64.to_uint tq) (W64.to_uint top0) htq_bd htq_le') | move=> j hj; apply hwq_0; exact (ver_pad0_idx j (W64.to_uint tq) (W64.to_uint top0) htop_bd' hj)].
        split.
        - rewrite /ver_static_inv -/Q hm0 hsgtbl hstat hr1 hs1 hqx1 hqy1 honQ hsr hsw_bd hsw_inv hu1_eq hu2_eq /=.
          split; first by exact hqbuf.
          rewrite htop_bd' hwg_pad hwq_pad hu1_eq hu2_eq /=.
          split; [by move=> j hj /=; exact (hwg_all j hj) | by move=> j hj /=; exact (hwq_all j hj)].
        - by rewrite htop_neg' htop_sint' hacc_v hacc_pt ver_wnaf_sub_zero_eq !wnaf_slice0 // !P256.ec_mul_0 P256.ec_add_0r.
      move: htop_bd htg_le htq_le htop_sint htop_neg; rewrite /=.
      case: (tg \ult tq) => _ h1 h2 h3 h4 h5 /=.
      - by apply (hmain tq); [move: h1 | move: h2 | move: h3 | move: h4 | move: h5].
      - by apply (hmain tg); [move: h1 | move: h2 | move: h3 | move: h4 | move: h5].

    (* Stage 4d: Shamir simultaneous wNAF loop *)
    seq 1 : (
      ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
        s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
      arr12_valid acc /\
      arr12_pt acc = P256.ec_add (P256.ec_mul (val4_arr su1) G_P256) (P256.ec_mul (val4_arr su2) Q)
    ).
    + while (
        ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
          s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
        s_bit = bit /\
        -1 <= W64.to_sint bit <= W64.to_uint top_g /\
        arr12_valid acc /\
        arr12_pt acc =
          P256.ec_add
            (P256.ec_mul (wnaf_slice wnaf_g (W64.to_sint bit + 1) (W64.to_uint top_g - W64.to_sint bit)) G_P256)
            (P256.ec_mul (wnaf_slice wnaf_q (W64.to_sint bit + 1) (W64.to_uint top_g - W64.to_sint bit)) Q)
      ).
      * exlim bit => bit0.
        pose bi := W64.to_sint bit0.
        seq 1 : (
          ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
            s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
          s_bit = bit0 /\
          0 <= bi <= W64.to_uint top_g /\
          arr12_valid acc /\
          arr12_pt acc =
            P256.ec_dbl
              (P256.ec_add
                (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q))
        ).
        -- ecall (pub_p256_jac_dbl_pub_hoare acc); skip => &hr [hbit [[hstat [hsbit [hbd [hacc_v hacc_pt]]]] hsle]] /=.
           have htop_bd : 0 <= W64.to_uint top_g{hr} <= 256 by have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [? _]]]]]]]]]]]]]]] := hstat.
           have hbd0 : -1 <= W64.to_sint bit0 <= W64.to_uint top_g{hr} by rewrite hbit; exact hbd.
           have hsle0 : W64.of_int 0 \sle bit0 by rewrite hbit; exact hsle.
           have [hsle_iff _] := ver_bit_cond bit0 (W64.to_uint top_g{hr}) htop_bd hbd0.
           have hbi0 : 0 <= bi by rewrite /bi -hsle_iff; exact hsle0.
           have hbi_bd : 0 <= bi <= W64.to_uint top_g{hr} by exact (ver_bit_pos_bd bi (W64.to_uint top_g{hr}) hbd0 hbi0).
           rewrite hacc_v /= => racc [hrv hrpt] /=.
           by rewrite hstat hbi_bd hsbit hrv hrpt hacc_pt /bi hbit.
        seq 3 : (
          ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
            s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
          s_bit = bit0 /\
          0 <= bi <= W64.to_uint top_g /\
          arr12_valid acc /\
          arr12_pt acc =
            P256.ec_add
              (P256.ec_dbl
                (P256.ec_add
                  (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                  (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
              (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256)
        ).
        -- seq 2 : (
             ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
               s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
             s_bit = bit0 /\
             0 <= bi <= W64.to_uint top_g /\
             d = W4u16.sigextu64 wnaf_g.[bi] /\
             arr12_valid acc /\
             arr12_pt acc =
               P256.ec_dbl
                 (P256.ec_add
                   (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                   (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q))
           ).
           ++ wp; skip => &hr [hstat [hsbit [hbi_bd [hacc_v hacc_pt]]]] /=.
              have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [htop_bd _]]]]]]]]]]]]]]] := hstat.
              have [hbi_lo _] := hbi_bd.
              have [_ [hbu _]] := ver_bit_cond bit0 (W64.to_uint top_g{hr}) htop_bd (ver_bit_ge0_m1 bi (W64.to_uint top_g{hr}) hbi_bd).
              have htu : W64.to_uint bit0 = bi by exact (hbu hbi_lo).
              by rewrite hstat hsbit hbi_bd htu hacc_v hacc_pt.
           if; last first.
           ++ skip => &hr [[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd0] /=.
              have hd_z : d{hr} = W64.zero by move: hd0; case: (d{hr} = W64.zero).
              have [_ [hz_iff _]] := ver_sigextu64_props wnaf_g{hr}.[bi].
              have hdg0 : W16.to_sint wnaf_g{hr}.[bi] = 0 by rewrite -hz_iff -hd hd_z.
              by rewrite hstat hsbit hbi_bd hacc_v hacc_pt hdg0 P256.ec_mul_0 P256.ec_add_0r.
           ++ seq 1 : (
                ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
                  s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
                s_bit = bit0 /\
                0 <= bi <= W64.to_uint top_g /\
                arr12_valid acc /\
                arr12_pt acc =
                  P256.ec_dbl
                    (P256.ec_add
                      (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                      (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)) /\
                arr8_valid pt /\
                arr8_pt pt = P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256
              ).
              ** if.
                 --- wp; skip => &hr [[[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd_nz] hd_pos] /=.
                     have [hm0 [hsgtbl [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [htop_bd [_ [_ [hwg_all _]]]]]]]]]]]]]]]]]] := hstat.
                     have [_ [hz_iff hlt_iff]] := ver_sigextu64_props wnaf_g{hr}.[bi].
                     have hd_ne0 : W16.to_sint wnaf_g{hr}.[bi] <> 0 by rewrite -hz_iff -hd.
                     have hd_gt0 : 0 < W16.to_sint wnaf_g{hr}.[bi] by rewrite -hlt_iff -hd.
                     have hbi_in : 0 <= bi < 257 by exact (ver_wnaf_in_range bi (W64.to_uint top_g{hr}) htop_bd hbi_bd).
                     have [hd_pos_bd hd_odd] := ver_wnaf_nz_odd_bd (W16.to_sint wnaf_g{hr}.[bi]) 4096 (hwg_all bi hbi_in) hd_ne0 hd_gt0.
                     have [hk_bd [hk_val hidx_eq]] := ver_wnaf_g_pos wnaf_g{hr}.[bi] hd_pos_bd hd_odd.
                     pose kg := (W16.to_sint wnaf_g{hr}.[bi] - 1) %/ 2.
                     have [hlx hly] := gtbl_load_vals m0 gtbl0 kg hgptr hk_bd.
                     rewrite W64.addr0_s in hlx.
                     have [[_ hxm_lt] [[_ hym_lt] hpt_mul]] := hgtbl kg hk_bd.
                     have hon_g : P256.on_curve (ECAff (fp_mont_fp (load4_val m0 (gtbl0 + W64.of_int (64 * kg))))
                                                       (fp_mont_fp (load4_val m0 ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 32))))
                       by rewrite -!mont_to_fp_eq -hpt_mul; exact (P256.ec_mul_on_curve (2 * kg + 1) G_P256 G_P256_on_curve).
                     rewrite hstat hsbit hbi_bd hacc_v hacc_pt /=.
                     rewrite hm0 hsgtbl hd !hidx_eq -/kg -hk_val hpt_mul !mont_to_fp_eq -hlx -hly.
                     by apply arr8_pos_valid_pt; [rewrite hlx ver_sub_p256_eq; exact hxm_lt | rewrite hly ver_sub_p256_eq; exact hym_lt | rewrite hlx hly; exact hon_g].
                 --- wp; ecall (ver_fp_neg_regs_hoare r0 r1 r2 r3); wp; skip => &hr [[[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd_nz] hd_npos] /=.
                     have [hm0 [hsgtbl [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [htop_bd [_ [_ [hwg_all _]]]]]]]]]]]]]]]]]] := hstat.
                     have [_ [hz_iff hlt_iff]] := ver_sigextu64_props wnaf_g{hr}.[bi].
                     have hd_ne0 : W16.to_sint wnaf_g{hr}.[bi] <> 0 by rewrite -hz_iff -hd.
                     have hd_ngt0 : !(0 < W16.to_sint wnaf_g{hr}.[bi]) by rewrite -hlt_iff -hd.
                     have hbi_in : 0 <= bi < 257 by exact (ver_wnaf_in_range bi (W64.to_uint top_g{hr}) htop_bd hbi_bd).
                     have [hd_neg_bd hd_odd] := ver_wnaf_nz_odd_neg_bd (W16.to_sint wnaf_g{hr}.[bi]) 4096 (hwg_all bi hbi_in) hd_ne0 hd_ngt0.
                     have [hk_bd [hk_val hidx_eq]] := ver_wnaf_g_neg wnaf_g{hr}.[bi] hd_neg_bd hd_odd.
                     pose kg := (- W16.to_sint wnaf_g{hr}.[bi] - 1) %/ 2.
                     have [hlx hly] := gtbl_load_vals m0 gtbl0 kg hgptr hk_bd.
                     rewrite W64.addr0_s in hlx.
                     have [[_ hxm_lt] [[_ hym_lt] hpt_mul]] := hgtbl kg hk_bd.
                     have hon_g : P256.on_curve (ECAff (fp_mont_fp (load4_val m0 (gtbl0 + W64.of_int (64 * kg))))
                                                       (fp_mont_fp (load4_val m0 ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 32))))
                       by rewrite -!mont_to_fp_eq -hpt_mul; exact (P256.ec_mul_on_curve (2 * kg + 1) G_P256 G_P256_on_curve).
                     have hyn_lt : val4 (loadW64 m0 (W64.to_uint ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 32)))
                                        (loadW64 m0 (W64.to_uint ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 40)))
                                        (loadW64 m0 (W64.to_uint ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 48)))
                                        (loadW64 m0 (W64.to_uint ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 56))) < P_256
                       by rewrite hly ver_sub_p256_eq; exact hym_lt.
                     split; first by rewrite hm0 hsgtbl hd !hidx_eq -/kg; exact hyn_lt.
                     move=> _ rneg [hneg_bd hneg_mod].
                     rewrite hstat hsbit hbi_bd hacc_v hacc_pt /=.
                     rewrite hm0 hsgtbl hd !hidx_eq -/kg in hneg_mod.
                     rewrite hm0 hsgtbl hd !hidx_eq -/kg.
                     have hmul_neg : P256.ec_mul (W16.to_sint wnaf_g{hr}.[bi]) G_P256 =
                                     P256.ec_neg (ECAff (fp_mont_fp (load4_val m0 (gtbl0 + W64.of_int (64 * kg))))
                                                        (fp_mont_fp (load4_val m0 ((gtbl0 + W64.of_int (64 * kg)) + W64.of_int 32))))
                       by rewrite -{1}(ver_neg_neg (W16.to_sint wnaf_g{hr}.[bi])) P256.ec_mul_neg -hk_val hpt_mul !mont_to_fp_eq.
                     rewrite hmul_neg -hlx -hly.
                     by apply arr8_neg_flip_pt; [rewrite hlx ver_sub_p256_eq; exact hxm_lt | exact hneg_bd | exact hneg_mod | rewrite hlx hly; exact hon_g].
              ** seq 1 : (
                   ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
                     s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
                   s_bit = bit0 /\
                   0 <= bi <= W64.to_uint top_g /\
                   arr12_valid acc /\
                   (need_dbl = W64.zero \/ need_dbl = W64.one) /\
                   (need_dbl = W64.zero =>
                     arr12_pt acc =
                       P256.ec_add
                         (P256.ec_dbl
                           (P256.ec_add
                             (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                             (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                         (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256)) /\
                   (need_dbl <> W64.zero =>
                     arr12_pt acc =
                       P256.ec_dbl
                         (P256.ec_add
                           (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                           (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)) /\
                     P256.ec_add
                       (P256.ec_dbl
                         (P256.ec_add
                           (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                           (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                       (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256) =
                     P256.ec_dbl
                       (P256.ec_dbl
                         (P256.ec_add
                           (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                           (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q))))
                 ).
                 --- ecall (pub_p256_jac_madd_pub_hoare acc pt); skip => &hr [hstat [hsbit [hbi_bd [hacc_v [hacc_pt [hpt_v hpt_p]]]]]] /=.
                     rewrite hacc_v hpt_v /=; move=> [racc rndbl] [hrv [hrnd [hm0_imp hm1_imp]]] /=.
                     rewrite hacc_pt hpt_p in hm0_imp.
                     rewrite hacc_pt hpt_p in hm1_imp.
                     by rewrite hstat hsbit hbi_bd hrv hrnd /=; split; [exact hm0_imp | exact hm1_imp].
                 --- if.
                     +++ ecall (pub_p256_jac_dbl_pub_hoare acc); skip => &hr [[hstat [hsbit [hbi_bd [hacc_v [hnd_cases [hm0_imp hm1_imp]]]]]] hnd_nz] /=.
                         have [hacc0 hadd_eq] := hm1_imp hnd_nz.
                         rewrite hacc_v /= => racc [hrv hrpt] /=.
                         by rewrite hstat hsbit hbi_bd hrv hrpt hacc0 -hadd_eq.
                     +++ skip => &hr [[hstat [hsbit [hbi_bd [hacc_v [hnd_cases [hm0_imp _]]]]]] hnd0] /=.
                         have hnd_z : need_dbl{hr} = W64.zero by move: hnd0; case: (need_dbl{hr} = W64.zero).
                         by rewrite hstat hsbit hbi_bd hacc_v (hm0_imp hnd_z).
        seq 3 : (
          ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
            s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
          s_bit = bit0 /\
          0 <= bi <= W64.to_uint top_g /\
          arr12_valid acc /\
          arr12_pt acc =
            P256.ec_add
              (P256.ec_add
                (P256.ec_dbl
                  (P256.ec_add
                    (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                    (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256))
              (P256.ec_mul (W16.to_sint wnaf_q.[bi]) Q)
        ).
        -- seq 2 : (
             ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
               s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
             s_bit = bit0 /\
             0 <= bi <= W64.to_uint top_g /\
             d = W4u16.sigextu64 wnaf_q.[bi] /\
             arr12_valid acc /\
             arr12_pt acc =
               P256.ec_add
                 (P256.ec_dbl
                   (P256.ec_add
                     (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                     (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                 (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256)
           ).
           ++ wp; skip => &hr [hstat [hsbit [hbi_bd [hacc_v hacc_pt]]]] /=.
              have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [htop_bd _]]]]]]]]]]]]]]] := hstat.
              have [hbi_lo _] := hbi_bd.
              have [_ [hbu _]] := ver_bit_cond bit0 (W64.to_uint top_g{hr}) htop_bd (ver_bit_ge0_m1 bi (W64.to_uint top_g{hr}) hbi_bd).
              have htu : W64.to_uint bit0 = bi by exact (hbu hbi_lo).
              by rewrite hstat hsbit hbi_bd htu hacc_v hacc_pt.
           if; last first.
           ++ skip => &hr [[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd0] /=.
              have hd_z : d{hr} = W64.zero by move: hd0; case: (d{hr} = W64.zero).
              have [_ [hz_iff _]] := ver_sigextu64_props wnaf_q{hr}.[bi].
              have hdq0 : W16.to_sint wnaf_q{hr}.[bi] = 0 by rewrite -hz_iff -hd hd_z.
              by rewrite hstat hsbit hbi_bd hacc_v hacc_pt hdq0 P256.ec_mul_0 P256.ec_add_0r.
           ++ seq 1 : (
                ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
                  s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
                s_bit = bit0 /\
                0 <= bi <= W64.to_uint top_g /\
                arr12_valid acc /\
                arr12_pt acc =
                  P256.ec_add
                    (P256.ec_dbl
                      (P256.ec_add
                        (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                        (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                    (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256) /\
                arr8_valid pt /\
                arr8_pt pt = P256.ec_mul (W16.to_sint wnaf_q.[bi]) Q
              ).
              ** if.
                 --- wp; skip => &hr [[[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd_nz] hd_pos] /=.
                     have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [hqbuf [htop_bd [_ [_ [_ hwq_all]]]]]]]]]]]]]]]]]] := hstat.
                     have [_ [hz_iff hlt_iff]] := ver_sigextu64_props wnaf_q{hr}.[bi].
                     have hd_ne0 : W16.to_sint wnaf_q{hr}.[bi] <> 0 by rewrite -hz_iff -hd.
                     have hd_gt0 : 0 < W16.to_sint wnaf_q{hr}.[bi] by rewrite -hlt_iff -hd.
                     have hbi_in : 0 <= bi < 257 by exact (ver_wnaf_in_range bi (W64.to_uint top_g{hr}) htop_bd hbi_bd).
                     have [hd_pos_bd hd_odd] := ver_wnaf_nz_odd_bd (W16.to_sint wnaf_q{hr}.[bi]) 16 (hwq_all bi hbi_in) hd_ne0 hd_gt0.
                     have [hk_bd [hidx_bd [hk_val hidx_val]]] := ver_wnaf_q_pos wnaf_q{hr}.[bi] hd_pos_bd hd_odd.
                     pose idx_w := (W4u16.sigextu64 wnaf_q{hr}.[bi] - W64.one) `>>` W8.of_int 1.
                     pose kq := (W16.to_sint wnaf_q{hr}.[bi] - 1) %/ 2.
                     have [hb0 [hb1 [hb2 [hb3 [hb4 [hb5 [hb6 hb7]]]]]]] := ver_qbuf_inc8_all idx_w hidx_bd.
                     have [hqx_lt [hqy_lt [hqv hqp]]] := hqbuf kq hk_bd.
                     rewrite hstat hsbit hbi_bd hacc_v hacc_pt /=.
                     rewrite hd -/idx_w hb0 hb1 hb2 hb3 hb4 hb5 hb6 hb7 hidx_val -/kq ver_qbuf_load8.
                     by rewrite hqv hqp -hk_val.
                 --- wp; ecall (ver_fp_neg_regs_hoare r0 r1 r2 r3); wp; skip => &hr [[[hstat [hsbit [hbi_bd [hd [hacc_v hacc_pt]]]]] hd_nz] hd_npos] /=.
                     have [_ [_ [_ [_ [_ [_ [_ [honQ [_ [_ [_ [_ [_ [hqbuf [htop_bd [_ [_ [_ hwq_all]]]]]]]]]]]]]]]]]] := hstat.
                     have [_ [hz_iff hlt_iff]] := ver_sigextu64_props wnaf_q{hr}.[bi].
                     have hd_ne0 : W16.to_sint wnaf_q{hr}.[bi] <> 0 by rewrite -hz_iff -hd.
                     have hd_ngt0 : !(0 < W16.to_sint wnaf_q{hr}.[bi]) by rewrite -hlt_iff -hd.
                     have hbi_in : 0 <= bi < 257 by exact (ver_wnaf_in_range bi (W64.to_uint top_g{hr}) htop_bd hbi_bd).
                     have [hd_neg_bd hd_odd] := ver_wnaf_nz_odd_neg_bd (W16.to_sint wnaf_q{hr}.[bi]) 16 (hwq_all bi hbi_in) hd_ne0 hd_ngt0.
                     have [hk_bd [hidx_bd [hk_val hidx_val]]] := ver_wnaf_q_neg wnaf_q{hr}.[bi] hd_neg_bd hd_odd.
                     pose idx_w := ((- W4u16.sigextu64 wnaf_q{hr}.[bi]) - W64.one) `>>` W8.of_int 1.
                     pose kq := (- W16.to_sint wnaf_q{hr}.[bi] - 1) %/ 2.
                     have [hb0 [hb1 [hb2 [hb3 [hb4 [hb5 [hb6 hb7]]]]]]] := ver_qbuf_inc8_all idx_w hidx_bd.
                     have [hqx_lt [hqy_lt [hqv hqp]]] := hqbuf kq hk_bd.
                     rewrite hd -/idx_w hb0 hb1 hb2 hb3 hb4 hb5 hb6 hb7 hidx_val -/kq.
                     have hy_lt : val4 qbuf{hr}.[8 * kq + 4] qbuf{hr}.[8 * kq + 5] qbuf{hr}.[8 * kq + 6] qbuf{hr}.[8 * kq + 7] < P_256
                       by rewrite ver_qbuf_y_eq; exact hqy_lt.
                     rewrite hy_lt /= => rneg [hneg_bd hneg_mod] /=.
                     rewrite hstat hsbit hbi_bd hacc_v hacc_pt /=.
                     have hpt_aff :
                       ECAff (fp_mont_fp (val4 qbuf{hr}.[8 * kq] qbuf{hr}.[8 * kq + 1] qbuf{hr}.[8 * kq + 2] qbuf{hr}.[8 * kq + 3]))
                             (fp_mont_fp (val4 qbuf{hr}.[8 * kq + 4] qbuf{hr}.[8 * kq + 5] qbuf{hr}.[8 * kq + 6] qbuf{hr}.[8 * kq + 7])) =
                       P256.ec_mul (2 * kq + 1) Q
                       by rewrite ver_qbuf_x_eq ver_qbuf_y_eq -qbuf_pt_arr_x -qbuf_pt_arr_y -/(arr8_pt (qbuf_pt_arr qbuf{hr} kq)) hqp.
                     have hon_qk :
                       P256.on_curve
                         (ECAff (fp_mont_fp (val4 qbuf{hr}.[8 * kq] qbuf{hr}.[8 * kq + 1] qbuf{hr}.[8 * kq + 2] qbuf{hr}.[8 * kq + 3]))
                                (fp_mont_fp (val4 qbuf{hr}.[8 * kq + 4] qbuf{hr}.[8 * kq + 5] qbuf{hr}.[8 * kq + 6] qbuf{hr}.[8 * kq + 7])))
                       by rewrite hpt_aff; exact (P256.ec_mul_on_curve (2 * kq + 1) Q honQ).
                     have hmul_neg :
                       P256.ec_mul (W16.to_sint wnaf_q{hr}.[bi]) Q =
                       P256.ec_neg
                         (ECAff (fp_mont_fp (val4 qbuf{hr}.[8 * kq] qbuf{hr}.[8 * kq + 1] qbuf{hr}.[8 * kq + 2] qbuf{hr}.[8 * kq + 3]))
                                (fp_mont_fp (val4 qbuf{hr}.[8 * kq + 4] qbuf{hr}.[8 * kq + 5] qbuf{hr}.[8 * kq + 6] qbuf{hr}.[8 * kq + 7])))
                       by rewrite -{1}(ver_neg_neg (W16.to_sint wnaf_q{hr}.[bi])) P256.ec_mul_neg -hk_val hpt_aff.
                     rewrite hmul_neg.
                     by apply arr8_neg_flip_pt; [rewrite ver_qbuf_x_eq; exact hqx_lt | exact hneg_bd | exact hneg_mod | exact hon_qk].
              ** seq 1 : (
                   ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
                     s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
                   s_bit = bit0 /\
                   0 <= bi <= W64.to_uint top_g /\
                   arr12_valid acc /\
                   (need_dbl = W64.zero \/ need_dbl = W64.one) /\
                   (need_dbl = W64.zero =>
                     arr12_pt acc =
                       P256.ec_add
                         (P256.ec_add
                           (P256.ec_dbl
                             (P256.ec_add
                               (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                               (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                           (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256))
                         (P256.ec_mul (W16.to_sint wnaf_q.[bi]) Q)) /\
                   (need_dbl <> W64.zero =>
                     arr12_pt acc =
                       P256.ec_add
                         (P256.ec_dbl
                           (P256.ec_add
                             (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                             (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                         (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256) /\
                     P256.ec_add
                       (P256.ec_add
                         (P256.ec_dbl
                           (P256.ec_add
                             (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                             (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                         (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256))
                       (P256.ec_mul (W16.to_sint wnaf_q.[bi]) Q) =
                     P256.ec_dbl
                       (P256.ec_add
                         (P256.ec_dbl
                           (P256.ec_add
                             (P256.ec_mul (wnaf_slice wnaf_g (bi + 1) (W64.to_uint top_g - bi)) G_P256)
                             (P256.ec_mul (wnaf_slice wnaf_q (bi + 1) (W64.to_uint top_g - bi)) Q)))
                         (P256.ec_mul (W16.to_sint wnaf_g.[bi]) G_P256)))
                 ).
                 --- ecall (pub_p256_jac_madd_pub_hoare acc pt); skip => &hr [hstat [hsbit [hbi_bd [hacc_v [hacc_pt [hpt_v hpt_p]]]]]] /=.
                     rewrite hacc_v hpt_v /=; move=> [racc rndbl] [hrv [hrnd [hm0_imp hm1_imp]]] /=.
                     rewrite hacc_pt hpt_p in hm0_imp.
                     rewrite hacc_pt hpt_p in hm1_imp.
                     by rewrite hstat hsbit hbi_bd hrv hrnd /=; split; [exact hm0_imp | exact hm1_imp].
                 --- if.
                     +++ ecall (pub_p256_jac_dbl_pub_hoare acc); skip => &hr [[hstat [hsbit [hbi_bd [hacc_v [hnd_cases [hm0_imp hm1_imp]]]]]] hnd_nz] /=.
                         have [hacc0 hadd_eq] := hm1_imp hnd_nz.
                         rewrite hacc_v /= => racc [hrv hrpt] /=.
                         by rewrite hstat hsbit hbi_bd hrv hrpt hacc0 -hadd_eq.
                     +++ skip => &hr [[hstat [hsbit [hbi_bd [hacc_v [hnd_cases [hm0_imp _]]]]]] hnd0] /=.
                         have hnd_z : need_dbl{hr} = W64.zero by move: hnd0; case: (need_dbl{hr} = W64.zero).
                         by rewrite hstat hsbit hbi_bd hacc_v (hm0_imp hnd_z).
        wp; skip => &hr [hstat [hsbit [hbi_bd [hacc_v hacc_pt]]]] /=.
        have [_ [_ [_ [_ [_ [_ [_ [honQ [_ [_ [_ [_ [_ [_ [htop_bd _]]]]]]]]]]]]]]] := hstat.
        have [hdec [hdec_bd _]] := ver_bit_dec bit0 (W64.to_uint top_g{hr}) htop_bd hbi_bd.
        rewrite hstat hsbit hdec_bd hdec hacc_v hacc_pt /=.
        rewrite (ec_mul_horner_step G_P256 Q _ _ _ _ G_P256_on_curve honQ).
        by rewrite (ver_wnaf_slice_step wnaf_g{hr} bi (W64.to_uint top_g{hr}) hbi_bd)
                   (ver_wnaf_slice_step wnaf_q{hr} bi (W64.to_uint top_g{hr}) hbi_bd).
      * skip => &hr [hstat [hsbit [_ [hbd [hacc_v hacc_pt]]]]]; split; first by rewrite hstat hsbit hbd hacc_v hacc_pt.
        move=> acc_e bit_e s_bit_e hsle [hstat_e [hsbit_e [hbd_e [hacc_ve hacc_pte]]]].
        have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [htop_bd [hwg_sl [hwq_sl _]]]]]]]]]]]]]]]]] := hstat_e.
        have [_ [_ hm1]] := ver_bit_cond bit_e (W64.to_uint top_g{hr}) htop_bd hbd_e.
        have hm1_eq : W64.to_sint bit_e = -1 by exact (hm1 hsle).
        have [hm1_1 hm1_2] := ver_m1_exit (W64.to_uint top_g{hr}).
        by rewrite hstat_e hacc_ve hacc_pte hm1_eq hm1_1 hm1_2 hwg_sl hwq_sl.

    (* Stage 4e: Compare R.x mod n against r *)
    seq 5 : (
      ver_static_inv Glob.mem m0 gtbl0 r_in s_in qx_in qy_in z_in
        s_gtbl s_status sr sw su1 su2 qbuf wnaf_g wnaf_q top_g /\
      arr12_valid acc /\
      arr12_pt acc = P256.ec_add (P256.ec_mul (val4_arr su1) G_P256) (P256.ec_mul (val4_arr su2) Q) /\
      r0 = acc.[8] /\ r1 = acc.[9] /\ r2 = acc.[10] /\ r3 = acc.[11] /\
      (nz = W64.zero <=> arr12_z acc = 0)
    ).
    + wp; ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp; skip => &hr [hstat [hacc_v hacc_pt]] /=.
      by move=> rnz hrnz; rewrite hstat hacc_v hacc_pt /arr12_z hrnz.
    if; last first.
    + skip => &hr [[hstat [hacc_v [hacc_pt [_ [_ [_ [_ hnz]]]]]]] hnz0] /=.
      have [hm0 [_ [hsst [hr1 [hs1 [hqx1 [hqy1 [honQ [_ [_ [hsw_inv [hu1_eq [hu2_eq _]]]]]]]]]]]]] := hstat.
      have hnz_eq0 : nz{hr} = W64.zero by move: hnz0; case: (nz{hr} = W64.zero).
      have hz0 : arr12_z acc{hr} = 0 by rewrite -hnz hnz_eq0.
      have hinf : P256.ec_add (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw{hr}) %% N_256_val) G_P256)
                              (P256.ec_mul ((r_in * val4_arr sw{hr}) %% N_256_val) Q) = ECInf
        by rewrite -hu1_eq -hu2_eq -hacc_pt /arr12_pt /jac_to_pt hz0 fp_mont_fp_zero /=.
      have hbad := p256_ecdsa_invalid_of_R_inf z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) hr1 hs1 hqx1 hqy1 honQ hsw_inv hinf.
      by rewrite hm0 hsst hbad /=.
    seq 19 : (
      Glob.mem = m0 /\ s_status = W64.one /\
      1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
      0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
      P256.on_curve Q /\
      (s_in * val4_arr sw) %% N_256_val = 1 /\
      val4_arr sr = r_in /\
      0 <= val4_arr sz2 < P_256 /\
      fp_mont_fp (val4_arr sz2) = fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) /\
      fp_mont_fp (arr12_z acc) <> P256.Fp.zero /\
      0 <= arr12_x acc < P_256 /\
      P256.ec_add
        (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw) %% N_256_val) G_P256)
        (P256.ec_mul ((r_in * val4_arr sw) %% N_256_val) Q) =
        ECAff (fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)))
              (fp_mont_fp (arr12_y acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc))) /\
      (t = W64.zero <=>
       fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)) = P256.Fp.inzmod r_in)
    ).
    + wp; ecall (ver_fp_mul_cold_hoare sr_m sz2);
        ecall (ver_fp_to_mont_cold_hoare sr_m sr);
        ecall (ver_fp_sqr_n_pub_1_hoare sz2);
        wp; skip => &hr [[hstat [hacc_v [hacc_pt [hr0 [hr1' [hr2' [hr3' hnz]]]]]]] hnz_nz] /=.
      have [hm0 [_ [hsst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsr [_ [hsw_inv [hu1_eq [hu2_eq _]]]]]]]]]]]]] := hstat.
      have [_ hr1_hi] := hr1.
      have [[hx_lt [_ hz_lt]] _] := hacc_v.
      have hx_bd := ver_arr12_x_bounds acc{hr} hx_lt.
      have hz_bd := ver_arr12_z_bounds acc{hr} hz_lt.
      have hz_ne0 : arr12_z acc{hr} <> 0.
      * by case: (arr12_z acc{hr} = 0) => [h0 | //]; have : false by apply hnz_nz; rewrite hnz h0.
      have hZ_nz : fp_mont_fp (arr12_z acc{hr}) <> P256.Fp.zero
        by rewrite (fp_mont_fp_zero_iff (arr12_z acc{hr}) hz_bd); exact hz_ne0.
      have hsz2_eq : val4_arr sz2{hr}.[0 <- r0{hr}].[1 <- r1{hr}].[2 <- r2{hr}].[3 <- r3{hr}] = arr12_z acc{hr}
        by rewrite /val4_arr !Array4.get_setE //= hr0 hr1' hr2' hr3'.
      have hsr_lt_p : val4_arr sr{hr} < P_256 by rewrite hsr (ver_lt_n_lt_p r_in hr1_hi).
      rewrite hsz2_eq hz_lt /= => rsz2 [hrsz2_bd hrsz2_fp] /=.
      have [hrsz2_ge0 hrsz2_lt] := hrsz2_bd.
      rewrite hsr_lt_p /= => rm1 [hrm1_bd [_ [_ hrm1_fp]]] /=.
      have [_ hrm1_lt] := hrm1_bd.
      rewrite hrm1_lt hrsz2_lt /= => rm2 [hrm2_bd [_ hrm2_fp]] /=.
      rewrite hm0 hsst hr1 hs1 hqx1 hqy1 honQ hsw_inv hsr hrsz2_ge0 hrsz2_fp hZ_nz hx_bd /=.
      have hR_aff :
        P256.ec_add
          (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw{hr}) %% N_256_val) G_P256)
          (P256.ec_mul ((r_in * val4_arr sw{hr}) %% N_256_val) Q) =
        ECAff (fp_mont_fp (arr12_x acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})))
              (fp_mont_fp (arr12_y acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})))
        by rewrite -hu1_eq -hu2_eq -hacc_pt /arr12_pt /jac_to_pt hZ_nz.
      rewrite hR_aff /=.
      rewrite xor_or4_zero_iff -/(arr12_x acc{hr}) -/(val4_arr rm2).
      rewrite -(fp_mont_fp_eq_iff (arr12_x acc{hr}) (val4_arr rm2) hx_bd hrm2_bd).
      rewrite hrm2_fp hrm1_fp hsr hrsz2_fp.
      exact (p256_jac_x_match_iff (fp_mont_fp (arr12_x acc{hr})) (fp_mont_fp (arr12_z acc{hr})) (P256.Fp.inzmod r_in) hZ_nz).
    if.
    + wp; skip => &hr [[hm0 [_ [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [_ [_ [_ [_ [_ [hR_aff htx]]]]]]]]]]]]]] ht0] /=.
      have ht_eq : t{hr} = W64.zero by move: ht0; case: (t{hr} = W64.zero).
      have hrx_eq : fp_mont_fp (arr12_x acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})) = P256.Fp.inzmod r_in
        by rewrite -htx ht_eq.
      have hiff := p256_ecdsa_valid_iff_R_aff z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) _ _ hr1 hs1 hqx1 hqy1 honQ hsw_inv hR_aff.
      have hv : p256_ecdsa_valid z_in r_in s_in qx_in qy_in by rewrite hiff; left; exact hrx_eq.
      by rewrite hm0 hv /=.
    + seq 6 : (
        Glob.mem = m0 /\ s_status = W64.one /\
        1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
        0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
        P256.on_curve Q /\
        (s_in * val4_arr sw) %% N_256_val = 1 /\
        val4_arr sr = r_in /\
        r0 = sr.[0] /\ r1 = sr.[1] /\ r2 = sr.[2] /\ r3 = sr.[3] /\
        t = r2 `|` r3 /\
        0 <= val4_arr sz2 < P_256 /\
        fp_mont_fp (val4_arr sz2) = fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) /\
        fp_mont_fp (arr12_z acc) <> P256.Fp.zero /\
        0 <= arr12_x acc < P_256 /\
        P256.ec_add
          (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw) %% N_256_val) G_P256)
          (P256.ec_mul ((r_in * val4_arr sw) %% N_256_val) Q) =
          ECAff (fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)))
                (fp_mont_fp (arr12_y acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc))) /\
        fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)) <> P256.Fp.inzmod r_in
      ).
      * wp; skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [hsr [hsz2_bd [hsz2_fp [hZ_nz [hx_bd [hR_aff htx]]]]]]]]]]]]]] htnz] /=.
        have hne_rx : fp_mont_fp (arr12_x acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})) <> P256.Fp.inzmod r_in
          by rewrite -htx; exact htnz.
        by rewrite hm0 hst hr1 hs1 hqx1 hqy1 honQ hsw_inv hsr hsz2_bd hsz2_fp hZ_nz hx_bd hR_aff hne_rx.
      if; last first.
      * skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [hsr [_ [_ [hr2 [hr3 [ht [hsz2_bd [hsz2_fp [hZ_nz [_ [hR_aff hne_rx]]]]]]]]]]]]]]]]]]] htnz] /=.
        have hnot_pmn : !(r_in < P256_PMN_val) by rewrite -hsr /val4_arr; apply ver_r_lt_pmn_false; rewrite -hr2 -hr3 -ht.
        have hiff := p256_ecdsa_valid_iff_R_aff z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) _ _ hr1 hs1 hqx1 hqy1 honQ hsw_inv hR_aff.
        have hbad : !(p256_ecdsa_valid z_in r_in s_in qx_in qy_in)
          by case: (p256_ecdsa_valid z_in r_in s_in qx_in qy_in) => [hv | //]; move: hv; rewrite hiff; move=> [hc | [hc _]]; [by apply hne_rx | by apply hnot_pmn].
        by rewrite hm0 hst hbad /=.
      * seq 6 : (
          Glob.mem = m0 /\ s_status = W64.one /\
          1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
          0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
          P256.on_curve Q /\
          (s_in * val4_arr sw) %% N_256_val = 1 /\
          val4_arr sr = r_in /\
          r0 = sr.[0] /\ r1 = sr.[1] /\ r2 = sr.[2] /\ r3 = sr.[3] /\
          0 <= val4_arr sz2 < P_256 /\
          fp_mont_fp (val4_arr sz2) = fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) /\
          fp_mont_fp (arr12_z acc) <> P256.Fp.zero /\
          0 <= arr12_x acc < P_256 /\
          P256.ec_add
            (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw) %% N_256_val) G_P256)
            (P256.ec_mul ((r_in * val4_arr sw) %% N_256_val) Q) =
            ECAff (fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)))
                  (fp_mont_fp (arr12_y acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc))) /\
          fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)) <> P256.Fp.inzmod r_in /\
          (cf <=> r_in < P256_PMN_val)
        ).
        -- wp; skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [hsr [hr0 [hr1' [hr2 [hr3 [ht [hsz2_bd [hsz2_fp [hZ_nz [hx_bd [hR_aff hne_rx]]]]]]]]]]]]]]]]]]] ht0] /=.
           have ht_eq : r2{hr} `|` r3{hr} = W64.zero by rewrite -ht; move: ht0; case: (t{hr} = W64.zero).
           have hr_val : val4 r0{hr} r1{hr} r2{hr} r3{hr} = r_in by rewrite -hsr /val4_arr hr0 hr1' hr2 hr3.
           have hcf_iff := ver_r_lt_pmn_true r0{hr} r1{hr} r2{hr} r3{hr} ht_eq.
           rewrite hr_val in hcf_iff.
           by rewrite hm0 hst hr1 hs1 hqx1 hqy1 honQ hsw_inv hsr hcf_iff hr0 hr1' hr2 hr3 hsz2_bd hsz2_fp hZ_nz hx_bd hR_aff hne_rx.
        -- if; last first.
           ++ skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [_ [_ [_ [_ [_ [_ [_ [_ [_ [hR_aff [hne_rx hcf]]]]]]]]]]]]]]]]]]] hncf] /=.
              have hnot_pmn : !(r_in < P256_PMN_val) by rewrite -hcf.
              have hiff := p256_ecdsa_valid_iff_R_aff z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) _ _ hr1 hs1 hqx1 hqy1 honQ hsw_inv hR_aff.
              have hbad : !(p256_ecdsa_valid z_in r_in s_in qx_in qy_in)
                by case: (p256_ecdsa_valid z_in r_in s_in qx_in qy_in) => [hv | //]; move: hv; rewrite hiff; move=> [hc | [hc _]]; [by apply hne_rx | by apply hnot_pmn].
              by rewrite hm0 hst hbad /=.
           ++ seq 25 : (
                Glob.mem = m0 /\ s_status = W64.one /\
                1 <= r_in < N_256_val /\ 1 <= s_in < N_256_val /\
                0 <= qx_in < P_256_val /\ 0 <= qy_in < P_256_val /\
                P256.on_curve Q /\
                (s_in * val4_arr sw) %% N_256_val = 1 /\
                r_in < P256_PMN_val /\
                P256.ec_add
                  (P256.ec_mul (((z_in %% N_256_val) * val4_arr sw) %% N_256_val) G_P256)
                  (P256.ec_mul ((r_in * val4_arr sw) %% N_256_val) Q) =
                  ECAff (fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)))
                        (fp_mont_fp (arr12_y acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc))) /\
                fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)) <> P256.Fp.inzmod r_in /\
                (t = W64.zero <=>
                 fp_mont_fp (arr12_x acc) / (fp_mont_fp (arr12_z acc) * fp_mont_fp (arr12_z acc)) = P256.Fp.inzmod (r_in + N_256_val))
              ).
              ** wp; ecall (ver_fp_mul_cold_hoare sr_m sz2);
                   ecall (ver_fp_to_mont_cold_hoare sr_m srn);
                   wp; skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [hsr [hr0 [hr1' [hr2 [hr3 [hsz2_bd [hsz2_fp [hZ_nz [hx_bd [hR_aff [hne_rx hcf]]]]]]]]]]]]]]]]]]] hcf_t] /=.
                 have [_ hsz2_lt] := hsz2_bd.
                 have hr_pmn : r_in < P256_PMN_val by rewrite -hcf.
                 have hval_pmn : val4 r0{hr} r1{hr} r2{hr} r3{hr} < P256_PMN_val by rewrite hr0 hr1' hr2 hr3 -/(val4_arr sr{hr}) hsr; exact hr_pmn.
                 have [hrpn_bd hrpn_eq] := ver_r_plus_n_val r0{hr} r1{hr} r2{hr} r3{hr} hval_pmn.
                 have [_ hrpn_lt] := hrpn_bd.
                 have hsrn_eq :
                   val4_arr srn{hr}.[0 <- (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`2]
                                   .[1 <- (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`2]
                                   .[2 <- (adc_64 r2{hr} (W64.of_int 18446744073709551615) (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`1).`2]
                                   .[3 <- (adc_64 r3{hr} (W64.of_int 18446744069414584320) (adc_64 r2{hr} (W64.of_int 18446744073709551615) (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`1).`1).`2] =
                   r_in + N_256_val
                   by rewrite /val4_arr !Array4.get_setE //= hrpn_eq -hsr /val4_arr hr0 hr1' hr2 hr3.
                 have hsrn_lt :
                   val4_arr srn{hr}.[0 <- (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`2]
                                   .[1 <- (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`2]
                                   .[2 <- (adc_64 r2{hr} (W64.of_int 18446744073709551615) (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`1).`2]
                                   .[3 <- (adc_64 r3{hr} (W64.of_int 18446744069414584320) (adc_64 r2{hr} (W64.of_int 18446744073709551615) (adc_64 r1{hr} (W64.of_int 13611842547513532036) (adc_64 r0{hr} (W64.of_int 17562291160714782033) false).`1).`1).`1).`2] < P_256
                   by rewrite /val4_arr !Array4.get_setE //=; exact hrpn_lt.
                 rewrite hsrn_lt /= => rm1 [hrm1_bd [_ [_ hrm1_fp]]] /=.
                 have [_ hrm1_lt] := hrm1_bd.
                 rewrite hrm1_lt hsz2_lt /= => rm2 [hrm2_bd [_ hrm2_fp]] /=.
                 rewrite hm0 hst hr1 hs1 hqx1 hqy1 honQ hsw_inv hr_pmn hR_aff hne_rx /=.
                 rewrite xor_or4_zero_iff -/(arr12_x acc{hr}) -/(val4_arr rm2).
                 rewrite -(fp_mont_fp_eq_iff (arr12_x acc{hr}) (val4_arr rm2) hx_bd hrm2_bd).
                 rewrite hrm2_fp hrm1_fp hsz2_fp hsrn_eq.
                 exact (p256_jac_x_match_iff (fp_mont_fp (arr12_x acc{hr})) (fp_mont_fp (arr12_z acc{hr})) (P256.Fp.inzmod (r_in + N_256_val)) hZ_nz).
              ** if.
                 --- wp; skip => &hr [[hm0 [_ [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [hr_pmn [hR_aff [_ htx]]]]]]]]]]] ht0] /=.
                     have ht_eq : t{hr} = W64.zero by move: ht0; case: (t{hr} = W64.zero).
                     have hrx_eq : fp_mont_fp (arr12_x acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})) = P256.Fp.inzmod (r_in + N_256_val)
                       by rewrite -htx ht_eq.
                     have hiff := p256_ecdsa_valid_iff_R_aff z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) _ _ hr1 hs1 hqx1 hqy1 honQ hsw_inv hR_aff.
                     have hv : p256_ecdsa_valid z_in r_in s_in qx_in qy_in by rewrite hiff; right; split; [exact hr_pmn | exact hrx_eq].
                     by rewrite hm0 hv /=.
                 --- skip => &hr [[hm0 [hst [hr1 [hs1 [hqx1 [hqy1 [honQ [hsw_inv [_ [hR_aff [hne_rx htx]]]]]]]]]]] htnz] /=.
                     have hne_rpn : fp_mont_fp (arr12_x acc{hr}) / (fp_mont_fp (arr12_z acc{hr}) * fp_mont_fp (arr12_z acc{hr})) <> P256.Fp.inzmod (r_in + N_256_val)
                       by rewrite -htx; exact htnz.
                     have hiff := p256_ecdsa_valid_iff_R_aff z_in r_in s_in qx_in qy_in (val4_arr sw{hr}) _ _ hr1 hs1 hqx1 hqy1 honQ hsw_inv hR_aff.
                     have hbad : !(p256_ecdsa_valid z_in r_in s_in qx_in qy_in)
                       by case: (p256_ecdsa_valid z_in r_in s_in qx_in qy_in) => [hv | //]; move: hv; rewrite hiff; move=> [hc | [_ hc]]; [by apply hne_rx | by apply hne_rpn].
                     by rewrite hm0 hst hbad /=.
  by wp; skip => &hr [hm0 hs]; rewrite hm0 hs.
qed.

lemma pub_sfj_p256_verify_x86_spec (m0 : global_mem_t) (inp0 gtbl0 : W64.t) :
  valid_ptr_p256_inp inp0 =>
  valid_ptr_p256_gtbl gtbl0 =>
  valid_p256_pub_gtbl m0 gtbl0 =>
  loadW32 m0 (W64.to_uint inp0) = W32.of_int 1 =>
  loadW32 m0 (W64.to_uint inp0 + 4) = W32.of_int 2 =>
  phoare [ P256_point_pub.M.sfj_p256_verify_x86 :
    Glob.mem = m0 /\ inp = inp0 /\ g_pub_table = gtbl0 ==>
    Glob.mem = m0 /\
    res =
      (if p256_ecdsa_valid
            (load_be32 m0 (inp0 + W64.of_int 8))
            (load_be32 m0 (inp0 + W64.of_int 104))
            (load_be32 m0 (inp0 + W64.of_int 136))
            (load_be32 m0 (inp0 + W64.of_int 40))
            (load_be32 m0 (inp0 + W64.of_int 72))
       then W64.zero else W64.one)
  ] = 1%r.
proof.
  move=> hptr hgptr hgtbl habi hsuite.
  conseq (: true ==> true) (pub_sfj_p256_verify_x86_hoare m0 inp0 gtbl0 hptr hgptr hgtbl habi hsuite) => //.
  exact pub_sfj_p256_verify_x86_ll.
qed.

end section P256VerifyProof.


