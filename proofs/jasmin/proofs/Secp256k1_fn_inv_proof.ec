require import AllCore IntDiv CoreMap List Distr Ring StdOrder.
from Jasmin require import JModel_x86.
import SLH64 Ring.IntID IntOrder.
require import Array4 Array5 Common Primes SafeGCDPoly SafeGCD SafeGCDWords.
require import Secp256k1_fn Secp256k1_fn_proof.

section Secp256k1FnInv.

(* Secp256k1 scalar-order SafeGCD constants *)
abbrev K1_N_INV62 : int = 3815112494326173377.
abbrev K1_N_L0    : int = 4598842128380346689.
abbrev K1_N_L1    : int = 3079181878673178862.
abbrev K1_N_L2    : int = 4611686018427387883.
abbrev K1_N_L3    : int = 4611686018427387903.
abbrev K1_N_L4    : int = 255.

lemma N_K1_eq_val : N_K1 = N_K1_val.
proof. by rewrite /N_K1 /C_N_K1 /N_K1_val /W4 /W3 /W2 /W. qed.

lemma prime_N_K1 : prime N_K1.
proof. by rewrite N_K1_eq_val; exact prime_N_K1_val. qed.

lemma N_K1_odd : N_K1 %% 2 <> 0.
proof. by rewrite /N_K1 /C_N_K1 /W2 /W. qed.

lemma N_K1_lt_W4 : N_K1 < W4.
proof. by rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W. qed.

lemma N_K1_inv62_spec : (N_K1 * K1_N_INV62) %% B62 = 1.
proof. by rewrite /N_K1 /C_N_K1 /W2 /W /B62. qed.

lemma N_K1_5limbs :
  val5s (W64.of_int K1_N_L0) (W64.of_int K1_N_L1) (W64.of_int K1_N_L2)
        (W64.of_int K1_N_L3) (W64.of_int K1_N_L4) = N_K1.
proof.
  by rewrite /val5s !W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod
             /N_K1 /C_N_K1 /B62_4 /B62_3 /B62_2 /B62 /W4 /W3 /W2 /W.
qed.

lemma array5_eq5 (a b : W64.t Array5.t) :
  a.[0] = b.[0] => a.[1] = b.[1] => a.[2] = b.[2] => a.[3] = b.[3] => a.[4] = b.[4] =>
  a = b.
proof.
  move=> h0 h1 h2 h3 h4; apply Array5.ext_eq => i hi.
  smt().
qed.

lemma divstep_n_add (a b z f g : int) :
  0 <= a => 0 <= b =>
  divstep_n (a + b) z f g =
  divstep_n b (divstep_n a z f g).`1 (divstep_n a z f g).`2 (divstep_n a z f g).`3.
proof.
  move=> ha hb; move: hb; elim/natind: b => [b hb_le hb_ge | i hi ih _].
  - have ->: b = 0 by smt().
    rewrite addz0 {2}/divstep_n iter0 //=.
    by case (divstep_n a z f g).
  - rewrite (_ : a + (i + 1) = (a + i) + 1) 1:/#.
    by rewrite {1}/divstep_n iterS 1:/# -/(divstep_n (a + i) z f g) (ih hi) {2}/divstep_n iterS // -/(divstep_n i _ _ _) /=.
qed.

(* Losslessness of SafeGCD helpers *)
lemma k1_fn_sg_madd_sn_ll : islossless Secp256k1_fn.M.sg_madd_sn.
proof. by proc; inline *; islossless. qed.

lemma k1_fn_sg_madd_ss_ll : islossless Secp256k1_fn.M.sg_madd_ss.
proof. by proc; inline *; islossless. qed.

lemma k1_fn_sg_asr62_ll : islossless Secp256k1_fn.M.sg_asr62.
proof. by proc; islossless. qed.

lemma k1_fn_sg59_divsteps_ll : islossless Secp256k1_fn.M.sg59_divsteps.
proof.
  proc; wp.
  while (cont = (W64.zero \ult i)) (W64.to_uint i).
  - move=> z; wp; skip => &hr [[heq hcont] hz].
    have hi_pos : 0 < W64.to_uint i{hr} by move: hcont; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (i{hr} - W64.one) = W64.to_uint i{hr} - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite /= hdec; smt().
  wp; skip => &hr _; split; [done | move=> cont0 i0 heq hi; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound)].
qed.

lemma k1_fn_sg62_update_de_one_ll : islossless Secp256k1_fn.M.fn_sg62_update_de_one.
proof.
  proc.
  wp; call k1_fn_sg_asr62_ll.
  wp; call k1_fn_sg_madd_sn_ll; wp; call k1_fn_sg_madd_ss_ll; wp; call k1_fn_sg_madd_ss_ll.
  do 4! (wp; call k1_fn_sg_asr62_ll; wp; call k1_fn_sg_madd_sn_ll; wp; call k1_fn_sg_madd_sn_ll; wp; call k1_fn_sg_madd_sn_ll).
  by wp.
qed.

lemma k1_fn_sg62_update_fg_one_ll : islossless Secp256k1_fn.M.sg62_update_fg_one.
proof.
  proc.
  wp; call k1_fn_sg_asr62_ll.
  wp; call k1_fn_sg_madd_ss_ll; wp; call k1_fn_sg_madd_ss_ll.
  do 4! (wp; call k1_fn_sg_asr62_ll; wp; call k1_fn_sg_madd_sn_ll; wp; call k1_fn_sg_madd_sn_ll).
  by wp.
qed.

lemma fn_canon_ll : islossless Secp256k1_fn.M.fn_canon.
proof. by proc; wp; skip. qed.

(* 1. Signed x unsigned 64x64->128 multiply-accumulate *)
lemma k1_fn_sg_madd_sn_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ Secp256k1_fn.M.sg_madd_sn :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_uint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_uint b0
  ].
proof.
  proc; inline Secp256k1_fn.M.mulx_u64; wp; skip => /> hbd1 hbd2.
  have hmul := wdwords_mul_sn a0 b0.
  move: hmul; case (MULX_64 a0 b0) => mhi mlo /= hmul.
  have hadd := wdwords_adc_add hi0 lo0 (mhi - (b0 `&` (a0 `|>>` W8.of_int 63))) mlo _.
  - by rewrite hmul.
  move: hadd; case (W64.addc lo0 mlo false) => cf0 l' /=;
  case (W64.addc hi0 (mhi - (b0 `&` (a0 `|>>` W8.of_int 63))) cf0) => cf1 h' /= ->.
  by rewrite hmul.
qed.

(* 2. Signed x signed 64x64->128 multiply-accumulate *)
lemma k1_fn_sg_madd_ss_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ Secp256k1_fn.M.sg_madd_ss :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0
  ].
proof.
  proc; inline Secp256k1_fn.M.mulx_u64; wp; skip => /> hbd1 hbd2.
  have hmul := wdwords_mul_ss a0 b0.
  move: hmul; case (MULX_64 a0 b0) => mhi mlo /= hmul.
  have hadd := wdwords_adc_add hi0 lo0
                 (mhi - (b0 `&` (a0 `|>>` W8.of_int 63)) - (a0 `&` (b0 `|>>` W8.of_int 63)))
                 mlo _.
  - by rewrite hmul.
  move: hadd; case (W64.addc lo0 mlo false) => cf0 l' /=;
  case (W64.addc hi0 (mhi - (b0 `&` (a0 `|>>` W8.of_int 63)) - (a0 `&` (b0 `|>>` W8.of_int 63))) cf0)
    => cf1 h' /= ->.
  by rewrite hmul.
qed.

(* 3. 128-bit signed arithmetic shift right by 62 *)
lemma k1_fn_sg_asr62_hoare (hi0 lo0 : W64.t) :
  hoare [ Secp256k1_fn.M.sg_asr62 :
    hi = hi0 /\ lo = lo0 ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 %/ B62
  ].
proof.
  proc; wp; skip => />.
  exact (wdwords_asr62_shrd hi0 lo0).
qed.

(* 4. 59-step SafeGCD divsteps (scale = 8, output scale = 8 * 2^59 = B62) *)
lemma k1_fn_sg59_divsteps_hoare (z_i f_i g_i : int) :
  hoare [ Secp256k1_fn.M.sg59_divsteps :
    f_i %% 2 <> 0 /\
    `|z_i| <= 1000 /\
    W64.to_sint zeta_0 = z_i /\
    W64.to_uint f0 %% exp 2 59 = f_i %% exp 2 59 /\
    W64.to_uint g0 %% exp 2 59 = g_i %% exp 2 59 ==>
    let s = divstep_mat_n 59 z_i f_i g_i 8 in
    W64.to_sint res.`1 = s.`1 /\
    W64.to_sint res.`2 = s.`4 /\
    W64.to_sint res.`3 = s.`5 /\
    W64.to_sint res.`4 = s.`6 /\
    W64.to_sint res.`5 = s.`7
  ].
proof.
  have hB2_gt : 2000 < B62 by rewrite /B62.
  have h8s : W64.to_sint (W64.of_int 8) = 8 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have h0s : W64.to_sint (W64.of_int 0) = 0 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  proc.
  seq 48 : (
    f_i %% 2 <> 0 /\ `|z_i| <= 1000 /\
    exists k, 1 <= k <= 59 /\
      i = W64.of_int (59 - k) /\
      cont = (0 < 59 - k) /\
      let s = divstep_mat_n k z_i f_i g_i 8 in
      W64.to_sint zeta_0 = s.`1 /\
      W64.to_uint f %% exp 2 (59 - k) = s.`2 %% exp 2 (59 - k) /\
      W64.to_uint g %% exp 2 (59 - k) = s.`3 %% exp 2 (59 - k) /\
      W64.to_sint u = s.`4 /\ W64.to_sint v = s.`5 /\
      W64.to_sint q = s.`6 /\ W64.to_sint r = s.`7
  ).
  - wp; skip => &hr [hfodd [hzi [hz0 [hf0 hg0]]]].
    split; [exact hfodd | split; [exact hzi | exists 1; split; [done |]]].
    rewrite /divstep_mat_n iter1 /=.
    have hrem : 1 <= 59 <= 62 by done.
    have hzi_B : `|z_i| < B62 by smt().
    have hsc0 : 0 <= 8 by done.
    have hsc_hi : 8 <= exp 2 61 by rewrite (_ : 61 = 4 + 57) // exprD_nneg // pow2_4; smt(pow2_ge0).
    have hw := divstep_word_k1 59 z_i f_i g_i 8 0 0 8 8 zeta_0{hr} f0{hr} g0{hr}
                 (W64.of_int 8) (W64.of_int 0) (W64.of_int 0) (W64.of_int 8)
                 hrem hfodd hzi_B hsc0 hsc_hi _ _ hz0 hf0 hg0 h8s h0s h0s h8s; first 2 by done.
    by move: hw => /=; rewrite ?W64.xor0w ?W64.addrN ?W64.and0w ?W64.add0w ?W64.addw0 /=.
  - wp; while (
      f_i %% 2 <> 0 /\ `|z_i| <= 1000 /\
      exists k, 1 <= k <= 59 /\
        i = W64.of_int (59 - k) /\
        cont = (0 < 59 - k) /\
        let s = divstep_mat_n k z_i f_i g_i 8 in
        W64.to_sint zeta_0 = s.`1 /\
        W64.to_uint f %% exp 2 (59 - k) = s.`2 %% exp 2 (59 - k) /\
        W64.to_uint g %% exp 2 (59 - k) = s.`3 %% exp 2 (59 - k) /\
        W64.to_sint u = s.`4 /\ W64.to_sint v = s.`5 /\
        W64.to_sint q = s.`6 /\ W64.to_sint r = s.`7
    ).
    + wp; skip => &hr [[hfodd [hzi [k [hk [hi [hcont [hzeta [hf [hg [hu [hv [hq hr]]]]]]]]]]]] hcont'].
      split; [exact hfodd | split; [exact hzi |]].
      have hk58 : 1 <= k <= 58 by smt().
      exists (k + 1); split; [smt() |].
      pose s1 := divstep_mat_n k z_i f_i g_i 8.
      have [hdn [hl1 [hl2 [hb1 hb2]]]] := divstep_mat_n_spec k z_i f_i g_i 8 _ _ hfodd; [smt() | done |].
      move: hzeta hf hg hu hv hq hr hdn hl1 hl2 hb1 hb2; rewrite -/s1 => hzeta hf hg hu hv hq hr hdn hl1 hl2 hb1 hb2.
      have hrem : 1 <= 59 - k <= 62 by smt().
      have hf1odd : s1.`2 %% 2 <> 0.
      * have hfn := divstep_f_odd_n k z_i f_i g_i _ hfodd; [smt() |].
        by move: hfn; rewrite -hdn /=.
      have hz1_B : `|s1.`1| < B62.
      * have hzb := divstep_n_z_bound k z_i f_i g_i _; [smt() |].
        by move: hzb; rewrite -hdn /=; smt().
      have hsc_pos : 0 <= 8 * exp 2 k by have := pow2_ge0 k _; smt().
      have hsc_hi : 8 * exp 2 k <= exp 2 61.
      * have h8 : 8 = exp 2 3 by rewrite (_ : 3 = 2 + 1) // exprD_nneg // pow2_2 expr1.
        have h61 : exp 2 61 = exp 2 3 * (exp 2 k * exp 2 (58 - k)).
        - rewrite -exprD_nneg 1:/# 1:/# -exprD_nneg 1:// 1:/# (_ : 3 + (k + (58 - k)) = 61) 1:/# //.
        have ->: 8 * exp 2 k = exp 2 3 * (exp 2 k * 1) by rewrite -h8; ring.
        rewrite h61; apply ler_wpmul2l; [smt(pow2_ge0) |].
        apply ler_wpmul2l; [smt(pow2_ge0) | apply pow2_ge1; smt()].
      have hw := divstep_word_k1 (59 - k) s1.`1 s1.`2 s1.`3 s1.`4 s1.`5 s1.`6 s1.`7 (8 * exp 2 k)
                   zeta_0{hr} f{hr} g{hr} u{hr} v{hr} q{hr} r{hr}
                   hrem hf1odd hz1_B hsc_pos hsc_hi hb1 hb2 hzeta hf hg hu hv hq hr.
      have ->: divstep_mat_n (k + 1) z_i f_i g_i 8 = divstep_mat_step s1.`1 s1.`2 s1.`3 s1.`4 s1.`5 s1.`6 s1.`7.
      * by rewrite /divstep_mat_n iterS 1:/#.
      move: hw => /=; move=> [hzw [hfw [hgw [huw [hvw [hqw hrw]]]]]].
      have hi_dec : W64.of_int (59 - k) - W64.of_int 1 = W64.of_int (59 - (k + 1)).
      * apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN !W64.of_uintK ?W64_mod; smt().
      have hlt_dec : W64.of_int 0 \ult W64.of_int (59 - (k + 1)) = (0 < 59 - (k + 1)).
      * rewrite W64.ultE !W64.of_uintK ?W64_mod; smt().
      move: hfw hgw; rewrite (_ : 59 - k - 1 = 59 - (k + 1)) 1:/# => hfw hgw.
      by rewrite hi hi_dec hlt_dec /= hzw hfw hgw huw hvw hqw hrw.
    + skip => &hr Hpre; split; [exact Hpre |].
      move=> cont0 f1 g1 i0 msf0 q0 r0 u0 v0 zeta_0_0 hcont' [hfodd [hzi [k [hk [hi [hcont [hzeta [hf [hg [hu [hv [hq hr]]]]]]]]]]]] /=.
      have hk59 : k = 59 by smt().
      by rewrite -hk59 hzeta hu hv hq hr /=.
qed.

(* 5. 5x62-bit linear combination update on (d, e) modulo N_K1 *)
lemma k1_fn_sg62_update_de_one_hoare (d0 e0 : W64.t Array5.t) (u0 v0 : W64.t) :
  wf5s d0 => wf5s e0 =>
  -2 * N_K1 < val5s_arr d0 < N_K1 =>
  -2 * N_K1 < val5s_arr e0 < N_K1 =>
  `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 =>
  hoare [ Secp256k1_fn.M.fn_sg62_update_de_one :
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 ==>
    wf5s res /\
    -2 * N_K1 < val5s_arr res < N_K1 /\
    (B62 * val5s_arr res) %% N_K1 =
      (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) %% N_K1 /\
    (val5s_arr d0 = 0 /\ W64.to_sint v0 = 0 => val5s_arr res = 0)
  ].
proof.
  move=> hwfd hwfe hd_bd he_bd huv.
  have hinv_bd : 0 <= K1_N_INV62 < B62 by rewrite /B62.
  have hd_eq : val5s_arr d0 = val5s_arr d0 by done.
  have he_eq : val5s_arr e0 = val5s_arr e0 by done.
  have hmd_spec := wuille_md_word N_K1 K1_N_INV62 (val5s_arr d0) (val5s_arr e0) d0 e0 u0 v0
                     N_K1_pos N_K1_odd N_K1_inv62_spec hinv_bd hd_bd he_bd hwfd hwfe hd_eq he_eq huv.
  have hwuille := wuille_de_update_spec N_K1 K1_N_INV62 (val5s_arr d0) (val5s_arr e0)
                    (W64.to_sint u0) (W64.to_sint v0) N_K1_pos N_K1_odd N_K1_inv62_spec hd_bd he_bd huv.
  move: hmd_spec => /=; move=> [hmd_eq [hmd_bd hdiv0]].
  move: hwuille => /=; move=> [_ [_ [_ [hd'_bd hd'_mod]]]].
  pose md_w := ((u0 `&` (d0.[4] `|>>` W8.of_int 63)) + (v0 `&` (e0.[4] `|>>` W8.of_int 63))) -
               (((u0 * d0.[0] + v0 * e0.[0]) * W64.of_int K1_N_INV62 +
                 ((u0 `&` (d0.[4] `|>>` W8.of_int 63)) + (v0 `&` (e0.[4] `|>>` W8.of_int 63)))) `&` M62).
  have hmd_w_sint : W64.to_sint md_w = (if val5s_arr d0 < 0 then 1 else 0) * W64.to_sint u0 +
                                        (if val5s_arr e0 < 0 then 1 else 0) * W64.to_sint v0 -
                                        ((W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) * K1_N_INV62 +
                                         ((if val5s_arr d0 < 0 then 1 else 0) * W64.to_sint u0 +
                                          (if val5s_arr e0 < 0 then 1 else 0) * W64.to_sint v0)) %% B62
    by exact hmd_eq.
  have hde_c : exists c0 c1, c0 = W64.to_sint u0 /\ c1 = W64.to_sint v0
    by exists (W64.to_sint u0) (W64.to_sint v0).
  case hde_c => c0 c1 [hc0 hc1].
  have huv' : `|c0| + `|c1| <= B62 by rewrite hc0 hc1; exact huv.
  have hdiv0' : (c0 * val5s_arr d0 + c1 * val5s_arr e0 + W64.to_sint md_w * N_K1) %% B62 = 0
    by rewrite hc0 hc1; exact hdiv0.
  pose cm := W64.to_sint md_w.
  pose x0 := W64.to_uint d0.[0]. pose x1 := W64.to_uint d0.[1].
  pose x2 := W64.to_uint d0.[2]. pose x3 := W64.to_uint d0.[3].
  pose x4 := W64.to_sint d0.[4].
  pose y0 := W64.to_uint e0.[0]. pose y1 := W64.to_uint e0.[1].
  pose y2 := W64.to_uint e0.[2]. pose y3 := W64.to_uint e0.[3].
  pose y4 := W64.to_sint e0.[4].
  have hm0 : W64.to_uint (W64.of_int K1_N_L0) = K1_N_L0 by rewrite W64.of_uintK W64_mod /W.
  have hm1 : W64.to_uint (W64.of_int K1_N_L1) = K1_N_L1 by rewrite W64.of_uintK W64_mod /W.
  have hm2 : W64.to_uint (W64.of_int K1_N_L2) = K1_N_L2 by rewrite W64.of_uintK W64_mod /W.
  have hm3 : W64.to_uint (W64.of_int K1_N_L3) = K1_N_L3 by rewrite W64.of_uintK W64_mod /W.
  have hm4 : W64.to_uint (W64.of_int K1_N_L4) = K1_N_L4 by rewrite W64.of_uintK W64_mod /W.
  move: hwfd hwfe => [hdx hdx4] [hey hey4].
  have hx0_bd : 0 <= x0 < B62 by rewrite /x0 (hdx 0 _) 1://; smt(to_uint_bound).
  have hx1_bd : 0 <= x1 < B62 by rewrite /x1 (hdx 1 _) 1://; smt(to_uint_bound).
  have hx2_bd : 0 <= x2 < B62 by rewrite /x2 (hdx 2 _) 1://; smt(to_uint_bound).
  have hx3_bd : 0 <= x3 < B62 by rewrite /x3 (hdx 3 _) 1://; smt(to_uint_bound).
  have hy0_bd : 0 <= y0 < B62 by rewrite /y0 (hey 0 _) 1://; smt(to_uint_bound).
  have hy1_bd : 0 <= y1 < B62 by rewrite /y1 (hey 1 _) 1://; smt(to_uint_bound).
  have hy2_bd : 0 <= y2 < B62 by rewrite /y2 (hey 2 _) 1://; smt(to_uint_bound).
  have hy3_bd : 0 <= y3 < B62 by rewrite /y3 (hey 3 _) 1://; smt(to_uint_bound).
  have hbnds := lin5_limbs_bounds c0 c1 cm x0 x1 x2 x3 x4 y0 y1 y2 y3 y4
                  K1_N_L0 K1_N_L1 K1_N_L2 K1_N_L3 K1_N_L4
                  huv' hmd_bd hx0_bd hx1_bd hx2_bd hx3_bd hdx4 hy0_bd hy1_bd hy2_bd hy3_bd hey4
                  _ _ _ _ _;
                  [rewrite /B62 // | rewrite /B62 // | rewrite /B62 // | rewrite /B62 // | done |].
  move: hbnds => /=; move=> [hb01 [hb02 [hb03 [hba0
                            [hb11 [hb12 [hb13 [hba1
                            [hb21 [hb22 [hb23 [hba2
                            [hb31 [hb32 [hb33 [hba3
                            [hb41 [hb42 [hb43 hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0 * x0 + c1 * y0 + cm * K1_N_L0.
  pose s1 := c0 * x1 + c1 * y1 + cm * K1_N_L1.
  pose s2 := c0 * x2 + c1 * y2 + cm * K1_N_L2.
  pose s3 := c0 * x3 + c1 * y3 + cm * K1_N_L3.
  pose s4 := c0 * x4 + c1 * y4 + cm * K1_N_L4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have ->: a0 = c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * N_K1
                  - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                         + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                         + cm * (K1_N_L1 + B62 * K1_N_L2 + B62_2 * K1_N_L3 + B62_3 * K1_N_L4)).
    + rewrite /a0 /s0 /cm /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -N_K1_5limbs /val5s_arr /val5s.
      rewrite !W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod /=.
      by rewrite /B62_4 /B62_3 /B62_2; ring.
    have ->: (c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * N_K1
              - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                     + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                     + cm * (K1_N_L1 + B62 * K1_N_L2 + B62_2 * K1_N_L3 + B62_3 * K1_N_L4)))
           = (c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * N_K1)
             + (- (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                 + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                 + cm * (K1_N_L1 + B62 * K1_N_L2 + B62_2 * K1_N_L3 + B62_3 * K1_N_L4))) * B62 by ring.
    by rewrite modzMDr hdiv0'.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0 by rewrite /W64.wdwords W64.to_uint0 /W64.to_sint /W64.smod /=.
  proc.
  seq 24 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\
    m62 = M62 /\ md = md_w /\ W64.wdwords c_hi c_lo = 0
  ).
  - wp; skip => />; rewrite /md_w /M62 /M62_int.
    have ->: d0.[0] * u0 = u0 * d0.[0] by apply W64.to_uint_eq; rewrite !W64.to_uintM mulzC.
    by have ->: e0.[0] * v0 = v0 * e0.[0] by apply W64.to_uint_eq; rewrite !W64.to_uintM mulzC.
  (* Limb 0: lines 955..961 = 7 stmts *)
  seq 7 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a0 %/ B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr h00.
    split; [by move: hb01; rewrite /x0; rewrite h00 -hc0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb02; rewrite /x0 /y0; rewrite hr1 h00 -hc0 -hc1; smt() | move=> _ _ r2 hr2].
    split; [by move: hb03; rewrite /cm /x0 /y0; rewrite hr2 hr1 h00 -hc0 -hc1; smt() | move=> _ _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 hr3 hr2 hr1 h00 -hc0 -hc1 /a0 /s0 /cm /x0 /y0; smt().
  (* Limb 1: lines 962..971 = 10 stmts *)
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a1 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha1_in.
    split; [by move: hb11; rewrite /cm /x0 /y0 /x1; rewrite ha1_in -hc0 /a0 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb12; rewrite /cm /x0 /y0 /x1 /y1; rewrite hr1 ha1_in -hc0 -hc1 /a0 /s0; smt() | move=> _ _ r2 hr2].
    split; [by move: hb13; rewrite /cm /x0 /y0 /x1 /y1; rewrite hr2 hr1 ha1_in -hc0 -hc1 /a0 /s0; smt() | move=> _ _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha1_in /a1 /s1 /a0 /s0 /cm /x0 /y0 /x1 /y1 -hc0 -hc1; smt().
  (* Limb 2: lines 972..981 = 10 stmts *)
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a2 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62 /\
    W64.to_uint nd.[1] = a2 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha2_in hnd0.
    split; [by move: hb21; rewrite /cm /x0 /y0 /x1 /y1 /x2; rewrite ha2_in -hc0 /a1 /a0 /s1 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb22; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2; rewrite hr1 ha2_in -hc0 -hc1 /a1 /a0 /s1 /s0; smt() | move=> _ _ r2 hr2].
    split; [by move: hb23; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2; rewrite hr2 hr1 ha2_in -hc0 -hc1 /a1 /a0 /s1 /s0; smt() | move=> _ _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha2_in /a2 /s2 /a1 /a0 /s1 /s0 /cm /x0 /y0 /x1 /y1 /x2 /y2 -hc0 -hc1; smt().
  (* Limb 3: lines 982..991 = 10 stmts *)
  seq 10 : (
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\ md = md_w /\
    W64.wdwords c_hi c_lo = a3 %/ B62 /\
    W64.to_uint nd.[0] = a1 %% B62 /\
    W64.to_uint nd.[1] = a2 %% B62 /\
    W64.to_uint nd.[2] = a3 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo md mod_l).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha3_in hnd0 hnd1.
    split; [by move: hb31; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3; rewrite ha3_in -hc0 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb32; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3; rewrite hr1 ha3_in -hc0 -hc1 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ _ r2 hr2].
    split; [by move: hb33; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3; rewrite hr2 hr1 ha3_in -hc0 -hc1 /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha3_in /a3 /s3 /a2 /a1 /a0 /s2 /s1 /s0 /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 -hc0 -hc1; smt().
  (* Limb 4 & return: lines 992..1003 *)
  wp; ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
  wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo md mod_l).
  wp; ecall (k1_fn_sg_madd_ss_hoare c_hi c_lo v tmp).
  wp; ecall (k1_fn_sg_madd_ss_hoare c_hi c_lo u tmp).
  wp; skip => /> &hr ha4_in hnd0 hnd1 hnd2.
  split; [by move: hb41; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4; rewrite ha4_in -hc0 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ _ r1 hr1].
  split; [by move: hb42; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; rewrite hr1 ha4_in -hc0 -hc1 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ _ r2 hr2].
  split; [by move: hb43; rewrite /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; rewrite hr2 hr1 ha4_in -hc0 -hc1 /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ _ r3 hr3 r4 hr4 /=].
  have ha4_val : W64.wdwords r4.`1 r4.`2 = a4 %/ B62 by rewrite hr4 hr3 hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hlo_sint : W64.to_sint r4.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnd3 : W64.to_uint (r3.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r3.`1 r3.`2) hr3 hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /cm /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hnd_lt0 : 0 <= W64.to_uint nd{hr}.[0] /\ W64.to_uint nd{hr}.[0] < B62 by rewrite hnd0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnd_lt1 : 0 <= W64.to_uint nd{hr}.[1] /\ W64.to_uint nd{hr}.[1] < B62 by rewrite hnd1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnd_lt2 : 0 <= W64.to_uint nd{hr}.[2] /\ W64.to_uint nd{hr}.[2] < B62 by rewrite hnd2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnd_lt3 : 0 <= W64.to_uint (r3.`2 `&` M62) /\ W64.to_uint (r3.`2 `&` M62) < B62 by rewrite hnd3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = c0 * val5s_arr d0 + c1 * val5s_arr e0 + cm * N_K1.
  - rewrite /s0 /s1 /s2 /s3 /s4 /cm /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -N_K1_5limbs /val5s_arr /val5s.
    rewrite !W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod /=.
    by rewrite /B62_4 /B62_3 /B62_2; ring.
  have hval_res :
    val5s_arr nd{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2] =
    (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0 + W64.to_sint md_w * N_K1) %/ B62.
  - by rewrite /val5s_arr /val5s !get_setE //= hnd0 hnd1 hnd2 hnd3 hlo_sint hsum_eq hlin_comb hc0 hc1.
  have hval_res' :
    val5s nd{hr}.[0] nd{hr}.[1] nd{hr}.[2] (r3.`2 `&` M62) r4.`2 =
    val5s_arr nd{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2]
    by rewrite /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r4.`2 <= 255.
  - apply (val5s_top_bound nd{hr}.[0] nd{hr}.[1] nd{hr}.[2] (r3.`2 `&` M62) r4.`2 N_K1);
      [smt() | smt() | smt() | smt() | exact N_K1_pos | exact N_K1_lt_W4 |].
    by rewrite hval_res' hval_res hmd_w_sint; exact hd'_bd.
  split; [split; [move=> idx hi0 hi4; rewrite !get_setE //; smt() | smt()] |].
  split; [by move: hd'_bd; rewrite -hmd_w_sint -hval_res; smt() |].
  split; [by rewrite hval_res hmd_w_sint; exact hd'_mod |].
  by move=> hd0_z hv0_z; move: hmd_w_sint; rewrite hval_res hd0_z hv0_z /= => -> /=.
qed.

lemma k1_fn_sg62_update_de_one_hoare_pre (d0 e0 : W64.t Array5.t) (u0 v0 : W64.t) :
  hoare [ Secp256k1_fn.M.fn_sg62_update_de_one :
    wf5s d0 /\ wf5s e0 /\
    -2 * N_K1 < val5s_arr d0 < N_K1 /\
    -2 * N_K1 < val5s_arr e0 < N_K1 /\
    `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 /\
    d = d0 /\ e = e0 /\ u = u0 /\ v = v0 ==>
    wf5s res /\
    -2 * N_K1 < val5s_arr res < N_K1 /\
    (B62 * val5s_arr res) %% N_K1 =
      (W64.to_sint u0 * val5s_arr d0 + W64.to_sint v0 * val5s_arr e0) %% N_K1 /\
    (val5s_arr d0 = 0 /\ W64.to_sint v0 = 0 => val5s_arr res = 0)
  ].
proof.
  case (wf5s d0 /\ wf5s e0 /\ -2 * N_K1 < val5s_arr d0 < N_K1 /\
        -2 * N_K1 < val5s_arr e0 < N_K1 /\ `|W64.to_sint u0| + `|W64.to_sint v0| <= B62) =>
       [[hwfd [hwfe [hd [he huv]]]] | hbad].
  - by conseq (k1_fn_sg62_update_de_one_hoare d0 e0 u0 v0 hwfd hwfe hd he huv) => />.
  - by bypr => &m [#]; smt().
qed.

(* 6. 5x62-bit linear combination update on (f, g) *)
lemma k1_fn_sg62_update_fg_one_hoare (f0 g0 : W64.t Array5.t) (u0 v0 : W64.t) (target : int) :
  wf5s f0 => wf5s g0 =>
  `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 =>
  W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target =>
  `|target| <= N_K1 =>
  hoare [ Secp256k1_fn.M.sg62_update_fg_one :
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  move=> hwff hwfg huv hlin htgt.
  have hfg_c : exists c0 c1, c0 = W64.to_sint u0 /\ c1 = W64.to_sint v0
    by exists (W64.to_sint u0) (W64.to_sint v0).
  case hfg_c => c0 c1 [hc0 hc1].
  have huv' : `|c0| + `|c1| <= B62 by rewrite hc0 hc1; exact huv.
  have hlin' : c0 * val5s_arr f0 + c1 * val5s_arr g0 = B62 * target
    by rewrite hc0 hc1; exact hlin.
  pose x0 := W64.to_uint f0.[0]. pose x1 := W64.to_uint f0.[1].
  pose x2 := W64.to_uint f0.[2]. pose x3 := W64.to_uint f0.[3].
  pose x4 := W64.to_sint f0.[4].
  pose y0 := W64.to_uint g0.[0]. pose y1 := W64.to_uint g0.[1].
  pose y2 := W64.to_uint g0.[2]. pose y3 := W64.to_uint g0.[3].
  pose y4 := W64.to_sint g0.[4].
  move: hwff hwfg => [hfx hfx4] [hgy hgy4].
  have hx0_bd : 0 <= x0 < B62 by rewrite /x0 (hfx 0 _) 1://; smt(to_uint_bound).
  have hx1_bd : 0 <= x1 < B62 by rewrite /x1 (hfx 1 _) 1://; smt(to_uint_bound).
  have hx2_bd : 0 <= x2 < B62 by rewrite /x2 (hfx 2 _) 1://; smt(to_uint_bound).
  have hx3_bd : 0 <= x3 < B62 by rewrite /x3 (hfx 3 _) 1://; smt(to_uint_bound).
  have hy0_bd : 0 <= y0 < B62 by rewrite /y0 (hgy 0 _) 1://; smt(to_uint_bound).
  have hy1_bd : 0 <= y1 < B62 by rewrite /y1 (hgy 1 _) 1://; smt(to_uint_bound).
  have hy2_bd : 0 <= y2 < B62 by rewrite /y2 (hgy 2 _) 1://; smt(to_uint_bound).
  have hy3_bd : 0 <= y3 < B62 by rewrite /y3 (hgy 3 _) 1://; smt(to_uint_bound).
  have hcm0 : -2 * B62 + 1 <= 0 <= B62 by rewrite /B62.
  have hm_bd : 0 <= 0 < B62 by exact B62_pos.
  have hbnds := lin5_limbs_bounds c0 c1 0 x0 x1 x2 x3 x4 y0 y1 y2 y3 y4 0 0 0 0 0
                  huv' hcm0 hx0_bd hx1_bd hx2_bd hx3_bd hfx4 hy0_bd hy1_bd hy2_bd hy3_bd hgy4
                  hm_bd hm_bd hm_bd hm_bd _; [done |].
  move: hbnds => /=; move=> [hb01 [hb02 [_ [hba0
                            [hb11 [hb12 [_ [hba1
                            [hb21 [hb22 [_ [hba2
                            [hb31 [hb32 [_ [hba3
                            [hb41 [hb42 [_ hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0 * x0 + c1 * y0.
  pose s1 := c0 * x1 + c1 * y1.
  pose s2 := c0 * x2 + c1 * y2.
  pose s3 := c0 * x3 + c1 * y3.
  pose s4 := c0 * x4 + c1 * y4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have ->: a0 = c0 * val5s_arr f0 + c1 * val5s_arr g0
                  - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                         + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)).
    + by rewrite /a0 /s0 /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
    have ->: (c0 * val5s_arr f0 + c1 * val5s_arr g0
              - B62 * (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                     + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)))
           = target * B62
             + (- (c0 * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                 + c1 * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4))) * B62
      by rewrite hlin'; ring.
    by rewrite modzMDr modzMl.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0 by rewrite /W64.wdwords W64.to_uint0 /W64.to_sint /W64.smod /=.
  proc.
  seq 4 : (f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\ W64.wdwords c_hi c_lo = 0).
  - by wp; skip => />.
  (* Limb 0: lines 1017..1021 = 5 stmts *)
  seq 5 : (
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\
    W64.wdwords c_hi c_lo = a0 %/ B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr h00.
    split; [by move: hb01; rewrite /x0; rewrite h00 -hc0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb02; rewrite /x0 /y0; rewrite hr1 h00 -hc0 -hc1; smt() | move=> _ _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 hr2 hr1 h00 -hc0 -hc1 /a0 /s0 /x0 /y0; smt().
  (* Limb 1: lines 1022..1029 = 8 stmts *)
  seq 8 : (
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\
    W64.wdwords c_hi c_lo = a1 %/ B62 /\
    W64.to_uint nf.[0] = a1 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha1_in.
    split; [by move: hb11; rewrite /x0 /y0 /x1; rewrite ha1_in -hc0 /a0 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb12; rewrite /x0 /y0 /x1 /y1; rewrite hr1 ha1_in -hc0 -hc1 /a0 /s0; smt() | move=> _ _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 hr1 ha1_in /a1 /s1 /a0 /s0 /x0 /y0 /x1 /y1 -hc0 -hc1; smt().
  (* Limb 2: lines 1030..1037 = 8 stmts *)
  seq 8 : (
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\
    W64.wdwords c_hi c_lo = a2 %/ B62 /\
    W64.to_uint nf.[0] = a1 %% B62 /\
    W64.to_uint nf.[1] = a2 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha2_in hnf0.
    split; [by move: hb21; rewrite /x0 /y0 /x1 /y1 /x2; rewrite ha2_in -hc0 /a1 /s1 /a0 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb22; rewrite /x0 /y0 /x1 /y1 /x2 /y2; rewrite hr1 ha2_in -hc0 -hc1 /a1 /s1 /a0 /s0; smt() | move=> _ _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 hr1 ha2_in /a2 /s2 /a1 /s1 /a0 /s0 /x0 /y0 /x1 /y1 /x2 /y2 -hc0 -hc1; smt().
  (* Limb 3: lines 1038..1045 = 8 stmts *)
  seq 8 : (
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 /\ m62 = M62 /\
    W64.wdwords c_hi c_lo = a3 %/ B62 /\
    W64.to_uint nf.[0] = a1 %% B62 /\
    W64.to_uint nf.[1] = a2 %% B62 /\
    W64.to_uint nf.[2] = a3 %% B62
  ).
  - ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo v tmp).
    wp; ecall (k1_fn_sg_madd_sn_hoare c_hi c_lo u tmp).
    wp; skip => /> &hr ha3_in hnf0 hnf1.
    split; [by move: hb31; rewrite /x0 /y0 /x1 /y1 /x2 /y2 /x3; rewrite ha3_in -hc0 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ _ r1 hr1].
    split; [by move: hb32; rewrite /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3; rewrite hr1 ha3_in -hc0 -hc1 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 hr1 ha3_in /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 -hc0 -hc1; smt().
  (* Limb 4 & return *)
  wp; ecall (k1_fn_sg_asr62_hoare c_hi c_lo).
  wp; ecall (k1_fn_sg_madd_ss_hoare c_hi c_lo v tmp).
  wp; ecall (k1_fn_sg_madd_ss_hoare c_hi c_lo u tmp).
  wp; skip => /> &hr ha4_in hnf0 hnf1 hnf2.
  split; [by move: hb41; rewrite /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4; rewrite ha4_in -hc0 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ _ r1 hr1].
  split; [by move: hb42; rewrite /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; rewrite hr1 ha4_in -hc0 -hc1 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ _ r2 hr2 r3 hr3 /=].
  have ha4_val : W64.wdwords r3.`1 r3.`2 = a4 %/ B62 by rewrite hr3 hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hlo_sint : W64.to_sint r3.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnf3 : W64.to_uint (r2.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r2.`1 r2.`2) hr2 hr1 ha4_in -hc0 -hc1 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hnf_lt0 : 0 <= W64.to_uint nf{hr}.[0] /\ W64.to_uint nf{hr}.[0] < B62 by rewrite hnf0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnf_lt1 : 0 <= W64.to_uint nf{hr}.[1] /\ W64.to_uint nf{hr}.[1] < B62 by rewrite hnf1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnf_lt2 : 0 <= W64.to_uint nf{hr}.[2] /\ W64.to_uint nf{hr}.[2] < B62 by rewrite hnf2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnf_lt3 : 0 <= W64.to_uint (r2.`2 `&` M62) /\ W64.to_uint (r2.`2 `&` M62) < B62 by rewrite hnf3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = B62 * target.
  - by rewrite /s0 /s1 /s2 /s3 /s4 /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -hlin' /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
  have hval_res : val5s_arr nf{hr}.[3 <- r2.`2 `&` M62].[4 <- r3.`2] = target.
  - rewrite /val5s_arr /val5s !get_setE //= hnf0 hnf1 hnf2 hnf3 hlo_sint hsum_eq hlin_comb.
    have ->: B62 * target = target * B62 + 0 by ring.
    have hBnz : B62 <> 0 by rewrite /B62.
    by rewrite (divzMDl _ _ _ hBnz) /=.
  have hval_res' :
    val5s nf{hr}.[0] nf{hr}.[1] nf{hr}.[2] (r2.`2 `&` M62) r3.`2 = target
    by rewrite -hval_res /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r3.`2 <= 255.
  - apply (val5s_top_bound_le nf{hr}.[0] nf{hr}.[1] nf{hr}.[2] (r2.`2 `&` M62) r3.`2 N_K1);
      [smt() | smt() | smt() | smt() | exact N_K1_pos | exact N_K1_lt_W4 |].
    rewrite hval_res'; smt().
  split; [split; [move=> idx hi0 hi4; rewrite !get_setE //; smt() | smt()] | exact hval_res].
qed.

lemma k1_fn_sg62_update_fg_one_hoare_pre (f0 g0 : W64.t Array5.t) (u0 v0 : W64.t) (target : int) :
  hoare [ Secp256k1_fn.M.sg62_update_fg_one :
    wf5s f0 /\ wf5s g0 /\
    `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 /\
    W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target /\
    `|target| <= N_K1 /\
    f = f0 /\ g = g0 /\ u = u0 /\ v = v0 ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  case (wf5s f0 /\ wf5s g0 /\ `|W64.to_sint u0| + `|W64.to_sint v0| <= B62 /\
        W64.to_sint u0 * val5s_arr f0 + W64.to_sint v0 * val5s_arr g0 = B62 * target /\ `|target| <= N_K1) =>
       [[hwff [hwfg [huv [hlin htgt]]]] | hbad].
  - by conseq (k1_fn_sg62_update_fg_one_hoare f0 g0 u0 v0 target hwff hwfg huv hlin htgt) => />.
  - by bypr => &m [#]; smt().
qed.

(* Losslessness of sfj_k1_fn_inv_ct *)
lemma sfj_k1_fn_inv_ct_ll : islossless Secp256k1_fn.M.sfj_k1_fn_inv_ct.
proof.
  proc.
  wp.
  while (s_iter = iter /\ cont = (W64.zero \ult iter)) (W64.to_uint iter).
  - move=> z.
    wp; while true (5 - j); 1: by move=> z2; wp; skip => /> &hr; smt().
    wp; call k1_fn_sg62_update_fg_one_ll.
    call k1_fn_sg62_update_de_one_ll.
    wp; call k1_fn_sg62_update_fg_one_ll.
    call k1_fn_sg62_update_de_one_ll.
    wp; call k1_fn_sg59_divsteps_ll.
    wp; skip => &hr [[[hsit hcont] heq] hz].
    have hi_pos : 0 < W64.to_uint s_iter{hr} by move: heq; rewrite hcont hsit W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (s_iter{hr} - W64.one) = W64.to_uint s_iter{hr} - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    move=> r_ds j0; split; [smt() | move=> _ /=].
    by rewrite protect_64E /= hdec; smt().
  wp; while true (5 - j); 1: by move=> z2; wp; skip => /> &hr; smt().
  wp; call k1_fn_sg62_update_fg_one_ll.
  call k1_fn_sg62_update_de_one_ll.
  wp; call k1_fn_sg62_update_fg_one_ll.
  call k1_fn_sg62_update_de_one_ll.
  wp; call k1_fn_sg59_divsteps_ll.
  wp; call fn_canon_ll.
  by wp; skip => />; smt(W64.ultE W64.to_uint0 to_uint_bound).
qed.

(* 7. Partial correctness + termination for sfj_k1_fn_inv_ct *)
lemma sfj_k1_fn_inv_ct_hoare (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  hoare [ Secp256k1_fn.M.sfj_k1_fn_inv_ct :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    (let a_c = load4_val m0 ap0 %% N_K1 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_K1 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hrp hap.
  have ha_c_ex : exists a_c, a_c = load4_val m0 ap0 %% N_K1 by exists (load4_val m0 ap0 %% N_K1).
  case ha_c_ex => a_c ha_c.
  have ha_bnd : 0 <= a_c < N_K1 by rewrite ha_c; have := modz_cmp (load4_val m0 ap0) N_K1 N_K1_pos; smt().
  have hB_eq : 8 * exp 2 59 = B62.
  - have ->: 8 = exp 2 3 by rewrite (_ : 3 = 2 + 1) // exprD_nneg // pow2_2 expr1.
    by rewrite -exprD_nneg // B62_exp.
  proc.
  (* Initial unpacking + setup: lines 1100..1164 = 65 statements *)
  seq 65 : (
    Glob.mem = m0 /\ s_rp = rp0 /\
    wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
    W64.to_sint s_zeta = -1 /\
    val5s_arr f = N_K1 /\ val5s_arr g = a_c /\
    val5s_arr d = 0 /\ val5s_arr e = 1 /\
    iter = W64.of_int 10 /\ s_iter = W64.of_int 10
  ).
  - wp; ecall (fn_canon_hoare x).
    wp; skip => />; rewrite !protect_64E ?ptr_add_0 ?ptr_add_small //=.
    move=> x' hx0 hxP hx_val.
    have hx_ac : val4 x'.[0] x'.[1] x'.[2] x'.[3] = a_c by rewrite -/(val4_arr x') hx_val ha_c /load4_val /load4.
    have hup := unpack4to5_spec x'.[0] x'.[1] x'.[2] x'.[3].
    move: hup => /=; move=> [hg0 [hg1 [hg2 [hg3 [hg4 hgval]]]]].
    have hl0 : W64.to_uint (W64.of_int K1_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl1 : W64.to_uint (W64.of_int K1_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl2 : W64.to_uint (W64.of_int K1_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl3 : W64.to_uint (W64.of_int K1_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hzu : W64.to_uint W64.zero < B62 by rewrite W64.to_uint0 /B62.
    have hou : W64.to_uint W64.one < B62 by rewrite W64.to_uint1 /B62.
    split; [split => [i hi1 hi2 |]; [rewrite !get_setE //; smt() | by rewrite W64.to_sintE W64.of_uintK /W64.smod /=] |].
    split; [split => [i hi1 hi2 |]; [move: hg0 hg1 hg2 hg3; rewrite /M62 => hg0' hg1' hg2' hg3'; rewrite !get_setE //; smt() | smt()] |].
    split; [split => [i hi1 hi2 |]; [rewrite !get_setE //; smt() | by rewrite W64.to_sintE W64.to_uint0 /W64.smod /=] |].
    split; [split => [i hi1 hi2 |]; [rewrite !get_setE //; smt() | by rewrite W64.to_sintE W64.to_uint0 /W64.smod /=] |].
    split; [by rewrite W64.to_sintE W64.of_uintK /W64.smod /= |].
    split; [by rewrite /val5s_arr !get_setE //=; exact N_K1_5limbs |].
    split; [move: hgval; rewrite /M62 => hgval'; by rewrite /val5s_arr !get_setE //= hgval' hx_ac |].
    split; [by rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /= |].
    by rewrite /val5s_arr !get_setE //= /val5s W64.to_uint1 !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=.
  (* Batch 0 before outer loop *)
  seq 20 : (
    Glob.mem = m0 /\ s_rp = rp0 /\
    0 <= W64.to_uint iter <= 9 /\
    s_iter = iter /\
    cont = (W64.zero \ult iter) /\
    let st = divstep_n (59 * (10 - W64.to_uint iter)) (-1) N_K1 a_c in
    wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
    W64.to_sint s_zeta = st.`1 /\
    val5s_arr f = st.`2 /\ val5s_arr g = st.`3 /\
    -2 * N_K1 < val5s_arr d < N_K1 /\
    -2 * N_K1 < val5s_arr e < N_K1 /\
    (val5s_arr d * a_c) %% N_K1 = st.`2 %% N_K1 /\
    (val5s_arr e * a_c) %% N_K1 = st.`3 %% N_K1 /\
    (a_c = 0 => val5s_arr d = 0)
  ).
  - seq 13 : (
      Glob.mem = m0 /\ s_rp = rp0 /\ s_iter = W64.of_int 10 /\
      let st = divstep_n 59 (-1) N_K1 a_c in
      wf5s nf /\ wf5s ng /\ wf5s nd /\ wf5s ne /\
      W64.to_sint s_zeta = st.`1 /\
      val5s_arr nf = st.`2 /\ val5s_arr ng = st.`3 /\
      -2 * N_K1 < val5s_arr nd < N_K1 /\
      -2 * N_K1 < val5s_arr ne < N_K1 /\
      (val5s_arr nd * a_c) %% N_K1 = st.`2 %% N_K1 /\
      (val5s_arr ne * a_c) %% N_K1 = st.`3 %% N_K1 /\
      (a_c = 0 => val5s_arr nd = 0)
    ).
    + pose ms0 := divstep_mat_n 59 (-1) N_K1 a_c 8.
      have [hdn [hfg1 [hfg2 [huv1 huv2]]]] := divstep_mat_n_spec 59 (-1) N_K1 a_c 8 _ _ N_K1_odd; [done | done |].
      move: hdn hfg1 hfg2 huv1 huv2; rewrite hB_eq -/ms0 => hdn hfg1 hfg2 huv1 huv2.
      have hmax := divstep_n_max_bound 59 N_K1 (-1) N_K1 a_c _ _ _ _ N_K1_odd; [done | smt(N_K1_pos) | smt(N_K1_pos) | smt() |].
      rewrite -hdn /= in hmax.
      seq 4 : (
        Glob.mem = m0 /\ s_rp = rp0 /\ s_iter = W64.of_int 10 /\
        wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
        val5s_arr f = N_K1 /\ val5s_arr g = a_c /\
        val5s_arr d = 0 /\ val5s_arr e = 1 /\
        W64.to_sint zeta_0 = ms0.`1 /\
        W64.to_sint u = ms0.`4 /\ W64.to_sint v = ms0.`5 /\
        W64.to_sint q = ms0.`6 /\ W64.to_sint r = ms0.`7
      ).
      * call (k1_fn_sg59_divsteps_hoare (-1) N_K1 a_c).
        wp; skip => &hr [hmem [hsrp [hwff [hwfg [hwfd [hwfe [hz [hv_f [hv_g [hv_d [hv_e [_ hsit]]]]]]]]]]]] /=.
        split.
        - split; [exact N_K1_odd | split; [done | split; [exact hz | split]]].
          + have hm := val5s_mod_B62 f{hr} hwff.
            have hdvd : exp 2 59 %| B62 by rewrite B62_exp (_ : 62 = 59 + 3) // exprD_nneg //; apply dvdz_mulr; apply dvdzz.
            by rewrite -hm modz_dvd // hv_f.
          + have hm := val5s_mod_B62 g{hr} hwfg.
            have hdvd : exp 2 59 %| B62 by rewrite B62_exp (_ : 62 = 59 + 3) // exprD_nneg //; apply dvdz_mulr; apply dvdzz.
            by rewrite -hm modz_dvd // hv_g.
        - move=> _ r_ds [hz' [hu' [hv' [hq' hr']]]].
          by rewrite -/ms0 hmem hsrp hsit hwff hwfg hwfd hwfe hv_f hv_g hv_d hv_e hz' hu' hv' hq' hr'.
      * ecall (k1_fn_sg62_update_fg_one_hoare_pre f g q r ms0.`3).
        ecall (k1_fn_sg62_update_de_one_hoare_pre d e q r).
        wp; ecall (k1_fn_sg62_update_fg_one_hoare_pre f g u v ms0.`2).
        ecall (k1_fn_sg62_update_de_one_hoare_pre d e u v).
        wp; skip => &hr [hmem [hsrp [hsit [hwff [hwfg [hwfd [hwfe [hv_f [hv_g [hv_d [hv_e [hz' [hu' [hv' [hq' hr']]]]]]]]]]]]]]] /=.
        have hd0 : -2 * N_K1 < val5s_arr d{hr} < N_K1 by rewrite hv_d; smt(N_K1_pos).
        have he0 : -2 * N_K1 < val5s_arr e{hr} < N_K1 by rewrite hv_e; smt(N_K1_pos).
        have hfg1' : W64.to_sint u{hr} * val5s_arr f{hr} + W64.to_sint v{hr} * val5s_arr g{hr} = B62 * ms0.`2
          by rewrite hu' hv' hv_f hv_g hfg1.
        have hfg2' : W64.to_sint q{hr} * val5s_arr f{hr} + W64.to_sint r{hr} * val5s_arr g{hr} = B62 * ms0.`3
          by rewrite hq' hr' hv_f hv_g hfg2.
        split; [split; [exact hwfd | split; [exact hwfe | split; [exact hd0 | split; [exact he0 | by rewrite hu' hv' huv1]]]] | move=> _ r_nd [hwf_nd [hnd_bd [hnd_mod hnd_z]]]].
        split; [split; [exact hwff | split; [exact hwfg | split; [by rewrite hu' hv' huv1 | split; [exact hfg1' | smt()]]]] | move=> _ r_nf [hwf_nf hnf_v]].
        split; [split; [exact hwfd | split; [exact hwfe | split; [exact hd0 | split; [exact he0 | by rewrite hq' hr' huv2]]]] | move=> _ r_ne [hwf_ne [hne_bd [hne_mod hne_z]]]].
        split; [split; [exact hwff | split; [exact hwfg | split; [by rewrite hq' hr' huv2 | split; [exact hfg2' | smt()]]]] | move=> _ r_ng [hwf_ng hng_v]].
        rewrite -hdn /=.
        split; [exact hmem | split; [exact hsrp | split; [exact hsit |]]].
        split; [exact hwf_nf | split; [exact hwf_ng | split; [exact hwf_nd | split; [exact hwf_ne |]]]].
        split; [exact hz' | split; [exact hnf_v | split; [exact hng_v | split; [exact hnd_bd | split; [exact hne_bd |]]]]].
        split.
        - have hmod_B : (B62 * (val5s_arr r_nd * a_c)) %% N_K1 = (B62 * ms0.`2) %% N_K1.
          + have ->: B62 * (val5s_arr r_nd * a_c) = (B62 * val5s_arr r_nd) * a_c by ring.
            rewrite -modzMml hnd_mod modzMml hu' hv' hv_d hv_e /=; smt(modz_mod modzMml modzMmr).
          exact (cancel_B62_mod N_K1 (val5s_arr r_nd * a_c) ms0.`2 N_K1_pos N_K1_odd hmod_B).
        split.
        - have hmod_B : (B62 * (val5s_arr r_ne * a_c)) %% N_K1 = (B62 * ms0.`3) %% N_K1.
          + have ->: B62 * (val5s_arr r_ne * a_c) = (B62 * val5s_arr r_ne) * a_c by ring.
            rewrite -modzMml hne_mod modzMml hq' hr' hv_d hv_e /=.
            have ->: (ms0.`6 * 0 + ms0.`7 * 1) * a_c = ms0.`7 * a_c by ring.
            have <-: ms0.`6 * N_K1 + ms0.`7 * a_c = B62 * ms0.`3 by exact hfg2.
            have ->: ms0.`6 * N_K1 + ms0.`7 * a_c = ms0.`7 * a_c + ms0.`6 * N_K1 by ring.
            by rewrite modzMDr.
          exact (cancel_B62_mod N_K1 (val5s_arr r_ne * a_c) ms0.`3 N_K1_pos N_K1_odd hmod_B).
        move=> hac0; apply hnd_z; split; [exact hv_d |].
        have hg0 := divstep_mat_n_g0 59 (-1) N_K1 8 _; [done |].
        have htmp : (divstep_mat_n 59 (-1) N_K1 0 8).`5 = ms0.`5 by rewrite /ms0 hac0.
        by rewrite hv' -htmp hg0 /=.
    + (* Copy 5 loop + iter decrement for batch 0 *)
      rcondt 2; [by wp; skip |].
      rcondt 11; [by wp; skip |].
      rcondt 20; [by wp; skip |].
      rcondt 29; [by wp; skip |].
      rcondt 38; [by wp; skip |].
      rcondf 47; [by wp; skip |].
      wp; skip => &hr [hmem [hsrp [hsit [hwfnf [hwfng [hwfnd [hwfne [hz' [hvnf [hvng [hbdnd [hbdne [hmodnd [hmodne hznd]]]]]]]]]]]]]] /=.
      have heq_d : d{hr}.[0 <- nd{hr}.[0]].[1 <- nd{hr}.[1]].[2 <- nd{hr}.[2]].[3 <- nd{hr}.[3]].[4 <- nd{hr}.[4]] = nd{hr}
        by apply array5_eq5; rewrite !get_setE.
      have heq_e : e{hr}.[0 <- ne{hr}.[0]].[1 <- ne{hr}.[1]].[2 <- ne{hr}.[2]].[3 <- ne{hr}.[3]].[4 <- ne{hr}.[4]] = ne{hr}
        by apply array5_eq5; rewrite !get_setE.
      have heq_f : f{hr}.[0 <- nf{hr}.[0]].[1 <- nf{hr}.[1]].[2 <- nf{hr}.[2]].[3 <- nf{hr}.[3]].[4 <- nf{hr}.[4]] = nf{hr}
        by apply array5_eq5; rewrite !get_setE.
      have heq_g : g{hr}.[0 <- ng{hr}.[0]].[1 <- ng{hr}.[1]].[2 <- ng{hr}.[2]].[3 <- ng{hr}.[3]].[4 <- ng{hr}.[4]] = ng{hr}
        by apply array5_eq5; rewrite !get_setE.
      rewrite !protect_64E hsit heq_d heq_e heq_f heq_g.
      have h9 : W64.of_int 10 - W64.one = W64.of_int 9
        by apply W64.to_uint_eq; rewrite W64.to_uintB ?W64.uleE W64.to_uint1 !W64.of_uintK ?W64_mod /W /=.
      have h9_u : W64.to_uint (W64.of_int 9) = 9 by rewrite W64.of_uintK ?W64_mod /W.
      rewrite h9 h9_u /= hmem hsrp hwfnf hwfng hwfnd hwfne hz' hvnf hvng hbdnd hbdne hmodnd hmodne /=; exact hznd.
  (* Outer loop: batches 1..9 *)
  - seq 1 : (
      Glob.mem = m0 /\ s_rp = rp0 /\
      wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
      let st = divstep_n 590 (-1) N_K1 a_c in
      W64.to_sint s_zeta = st.`1 /\
      val5s_arr f = st.`2 /\ val5s_arr g = st.`3 /\
      -2 * N_K1 < val5s_arr d < N_K1 /\
      -2 * N_K1 < val5s_arr e < N_K1 /\
      (val5s_arr d * a_c) %% N_K1 = st.`2 %% N_K1 /\
      (val5s_arr e * a_c) %% N_K1 = st.`3 %% N_K1 /\
      (a_c = 0 => val5s_arr d = 0)
    ).
    + while (
        Glob.mem = m0 /\ s_rp = rp0 /\
        0 <= W64.to_uint iter <= 9 /\
        s_iter = iter /\
        cont = (W64.zero \ult iter) /\
        let st = divstep_n (59 * (10 - W64.to_uint iter)) (-1) N_K1 a_c in
        wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
        W64.to_sint s_zeta = st.`1 /\
        val5s_arr f = st.`2 /\ val5s_arr g = st.`3 /\
        -2 * N_K1 < val5s_arr d < N_K1 /\
        -2 * N_K1 < val5s_arr e < N_K1 /\
        (val5s_arr d * a_c) %% N_K1 = st.`2 %% N_K1 /\
        (val5s_arr e * a_c) %% N_K1 = st.`3 %% N_K1 /\
        (a_c = 0 => val5s_arr d = 0)
      ).
      * exists* s_iter; elim* => it_w.
        pose b := 10 - W64.to_uint it_w.
        pose st := divstep_n (59 * b) (-1) N_K1 a_c.
        seq 14 : (
          Glob.mem = m0 /\ s_rp = rp0 /\
          1 <= W64.to_uint it_w <= 9 /\
          s_iter = it_w /\
          let st' = divstep_n (59 * (b + 1)) (-1) N_K1 a_c in
          wf5s nf /\ wf5s ng /\ wf5s nd /\ wf5s ne /\
          W64.to_sint s_zeta = st'.`1 /\
          val5s_arr nf = st'.`2 /\ val5s_arr ng = st'.`3 /\
          -2 * N_K1 < val5s_arr nd < N_K1 /\
          -2 * N_K1 < val5s_arr ne < N_K1 /\
          (val5s_arr nd * a_c) %% N_K1 = st'.`2 %% N_K1 /\
          (val5s_arr ne * a_c) %% N_K1 = st'.`3 %% N_K1 /\
          (a_c = 0 => val5s_arr nd = 0)
        ).
        - seq 5 : (
            Glob.mem = m0 /\ s_rp = rp0 /\ s_iter = it_w /\
            1 <= W64.to_uint it_w <= 9 /\
            wf5s f /\ wf5s g /\ wf5s d /\ wf5s e /\
            val5s_arr f = st.`2 /\ val5s_arr g = st.`3 /\
            -2 * N_K1 < val5s_arr d < N_K1 /\ -2 * N_K1 < val5s_arr e < N_K1 /\
            (val5s_arr d * a_c) %% N_K1 = st.`2 %% N_K1 /\
            (val5s_arr e * a_c) %% N_K1 = st.`3 %% N_K1 /\
            (a_c = 0 => val5s_arr d = 0) /\
            let ms = divstep_mat_n 59 st.`1 st.`2 st.`3 8 in
            W64.to_sint zeta_0 = ms.`1 /\
            W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
            W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7
          ).
          + call (k1_fn_sg59_divsteps_hoare st.`1 st.`2 st.`3).
            wp; skip => &hr [hitw [[hmem [hsrp [hitbd [hsit [hcont_eq [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme hdz]]]]]]]]]]]]]]]] hcont]] /=.
            have hiter_eq : iter{hr} = it_w by rewrite -hsit -hitw.
            move: hcont hvf hvg hz hmd hme; rewrite hcont_eq hiter_eq /= -/b -/st => hcont hvf hvg hz hmd hme.
            have hiteq : 1 <= W64.to_uint it_w <= 9 by move: hcont; rewrite W64.ultE W64.to_uint0; smt().
            have hb_bd : 1 <= b <= 9 by rewrite /b; smt().
            have hf_odd : st.`2 %% 2 <> 0 by rewrite /st; apply (divstep_f_odd_n (59 * b) (-1) N_K1 a_c _ N_K1_odd); smt().
            have hz_bd : `|st.`1| <= 1000 by rewrite /st; have := divstep_n_z_bound (59 * b) (-1) N_K1 a_c _; [smt() | smt()].
            have hmod_f : W64.to_uint f{hr}.[0] %% exp 2 59 = st.`2 %% exp 2 59.
            * have hm := val5s_mod_B62 f{hr} hwff.
              have hdvd : exp 2 59 %| B62 by rewrite B62_exp (_ : 62 = 59 + 3) // exprD_nneg //; apply dvdz_mulr; apply dvdzz.
              by rewrite -hm modz_dvd // hvf.
            have hmod_g : W64.to_uint g{hr}.[0] %% exp 2 59 = st.`3 %% exp 2 59.
            * have hm := val5s_mod_B62 g{hr} hwfg.
              have hdvd : exp 2 59 %| B62 by rewrite B62_exp (_ : 62 = 59 + 3) // exprD_nneg //; apply dvdz_mulr; apply dvdzz.
              by rewrite -hm modz_dvd // hvg.
            split; [split; [exact hf_odd | split; [exact hz_bd | split; [exact hz | split; [by move: hmod_f; rewrite /= | by move: hmod_g; rewrite /=]]]] |].
            move=> _ r_ds [hz' [hu' [hv' [hq' hr']]]].
            rewrite -hitw hmem hsrp hiteq hwff hwfg hwfd hwfe hvf hvg hbd hbe hmd hme hz' hu' hv' hq' hr' /=; exact hdz.
          + pose ms := divstep_mat_n 59 st.`1 st.`2 st.`3 8.
            ecall (k1_fn_sg62_update_fg_one_hoare_pre f g q r ms.`3).
            ecall (k1_fn_sg62_update_de_one_hoare_pre d e q r).
            wp; ecall (k1_fn_sg62_update_fg_one_hoare_pre f g u v ms.`2).
            ecall (k1_fn_sg62_update_de_one_hoare_pre d e u v).
            wp; skip => &hr [hmem [hsrp [hsit [hit19 [hwff [hwfg [hwfd [hwfe [hvf [hvg [hbd [hbe [hmd [hme [hdz [hz' [hu' [hv' [hq' hr']]]]]]]]]]]]]]]]]]] /=.
            have [hit1 hit9] : 1 <= W64.to_uint it_w /\ W64.to_uint it_w <= 9 by smt().
            have hb_bd : 1 <= b <= 9 by rewrite /b; smt().
            have hf_odd : st.`2 %% 2 <> 0 by rewrite /st; apply (divstep_f_odd_n (59 * b) (-1) N_K1 a_c _ N_K1_odd); smt().
            have [hdn [hfg1 [hfg2 [huv1 huv2]]]] := divstep_mat_n_spec 59 st.`1 st.`2 st.`3 8 _ _ hf_odd; [done | done |].
            move: hdn hfg1 hfg2 huv1 huv2; rewrite hB_eq -/ms => hdn hfg1 hfg2 huv1 huv2.
            have [hst2_max hst3_max] : `|st.`2| <= N_K1 /\ `|st.`3| <= N_K1.
            * rewrite /st; apply (divstep_n_max_bound (59 * b) N_K1 (-1) N_K1 a_c _ _ _ _ N_K1_odd);
                [smt() | smt(N_K1_pos) | smt(N_K1_pos) | smt()].
            have hnext_max : `|ms.`2| <= N_K1 /\ `|ms.`3| <= N_K1.
            * have h := divstep_n_max_bound 59 N_K1 st.`1 st.`2 st.`3 _ _ hst2_max hst3_max hf_odd; [done | smt(N_K1_pos) |].
              by rewrite -hdn /= in h.
            have hfg1' : W64.to_sint u{hr} * val5s_arr f{hr} + W64.to_sint v{hr} * val5s_arr g{hr} = B62 * ms.`2
              by rewrite hu' hv' hvf hvg hfg1.
            have hfg2' : W64.to_sint q{hr} * val5s_arr f{hr} + W64.to_sint r{hr} * val5s_arr g{hr} = B62 * ms.`3
              by rewrite hq' hr' hvf hvg hfg2.
            split; [split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | by rewrite hu' hv' huv1]]]] | move=> _ r_nd [hwf_nd [hnd_bd [hnd_mod hnd_z]]]].
            split; [split; [exact hwff | split; [exact hwfg | split; [by rewrite hu' hv' huv1 | split; [exact hfg1' | smt()]]]] | move=> _ r_nf [hwf_nf hnf_v]].
            split; [split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | by rewrite hq' hr' huv2]]]] | move=> _ r_ne [hwf_ne [hne_bd [hne_mod hne_z]]]].
            split; [split; [exact hwff | split; [exact hwfg | split; [by rewrite hq' hr' huv2 | split; [exact hfg2' | smt()]]]] | move=> _ r_ng [hwf_ng hng_v]].
            have hst_n' : divstep_n (59 * (b + 1)) (-1) N_K1 a_c = (ms.`1, ms.`2, ms.`3).
            * rewrite (_ : 59 * (b + 1) = 59 * b + 59) 1:/# (divstep_n_add (59 * b) 59 (-1) N_K1 a_c _ _) 1:/# 1:// -/st -hdn //.
            rewrite hst_n' /=.
            split; [exact hmem | split; [exact hsrp | split; [exact hit19 | split; [exact hsit |]]]].
            split; [exact hwf_nf | split; [exact hwf_ng | split; [exact hwf_nd | split; [exact hwf_ne |]]]].
            split; [exact hz' | split; [exact hnf_v | split; [exact hng_v | split; [exact hnd_bd | split; [exact hne_bd |]]]]].
            split.
            * have hmod_B : (B62 * (val5s_arr r_nd * a_c)) %% N_K1 = (B62 * ms.`2) %% N_K1.
              - have ->: B62 * (val5s_arr r_nd * a_c) = (B62 * val5s_arr r_nd) * a_c by ring.
                rewrite -modzMml hnd_mod modzMml hu' hv' -/ms.
                have h1 : (ms.`4 * (val5s_arr d{hr} * a_c) + ms.`5 * (val5s_arr e{hr} * a_c)) %% N_K1 = (ms.`4 * st.`2 + ms.`5 * st.`3) %% N_K1
                  by rewrite -modzDml -modzDmr -(modzMmr ms.`4 _ N_K1) hmd -(modzMmr ms.`5 _ N_K1) hme !modzMmr modzDml modzDmr.
                have ->: (ms.`4 * val5s_arr d{hr} + ms.`5 * val5s_arr e{hr}) * a_c
                       = ms.`4 * (val5s_arr d{hr} * a_c) + ms.`5 * (val5s_arr e{hr} * a_c) by ring.
                by rewrite h1 hfg1.
              exact (cancel_B62_mod N_K1 (val5s_arr r_nd * a_c) ms.`2 N_K1_pos N_K1_odd hmod_B).
            split.
            * have hmod_B : (B62 * (val5s_arr r_ne * a_c)) %% N_K1 = (B62 * ms.`3) %% N_K1.
              - have ->: B62 * (val5s_arr r_ne * a_c) = (B62 * val5s_arr r_ne) * a_c by ring.
                rewrite -modzMml hne_mod modzMml hq' hr' -/ms.
                have h1 : (ms.`6 * (val5s_arr d{hr} * a_c) + ms.`7 * (val5s_arr e{hr} * a_c)) %% N_K1 = (ms.`6 * st.`2 + ms.`7 * st.`3) %% N_K1
                  by rewrite -modzDml -modzDmr -(modzMmr ms.`6 _ N_K1) hmd -(modzMmr ms.`7 _ N_K1) hme !modzMmr modzDml modzDmr.
                have ->: (ms.`6 * val5s_arr d{hr} + ms.`7 * val5s_arr e{hr}) * a_c
                       = ms.`6 * (val5s_arr d{hr} * a_c) + ms.`7 * (val5s_arr e{hr} * a_c) by ring.
                by rewrite h1 hfg2.
              exact (cancel_B62_mod N_K1 (val5s_arr r_ne * a_c) ms.`3 N_K1_pos N_K1_odd hmod_B).
            move=> hac0; apply hnd_z; split; [exact (hdz hac0) |].
            have [hg0_st2 hg0_st3] : st.`2 = N_K1 /\ st.`3 = 0.
            * rewrite /st hac0; apply divstep_n_g0_f; [smt() | exact N_K1_odd].
            have hg0 := divstep_mat_n_g0 59 st.`1 st.`2 8 _; [done |].
            have htmp : (divstep_mat_n 59 st.`1 st.`2 0 8).`5 = ms.`5 by rewrite /ms hg0_st3.
            by rewrite hv' -htmp hg0 /=.
        - (* Copy 5 loop + iter decrement for outer loop body *)
          rcondt 2; [by wp; skip |].
          rcondt 11; [by wp; skip |].
          rcondt 20; [by wp; skip |].
          rcondt 29; [by wp; skip |].
          rcondt 38; [by wp; skip |].
          rcondf 47; [by wp; skip |].
          wp; skip => &hr [hmem [hsrp [hit19 [hsit [hwfnf [hwfng [hwfnd [hwfne [hz' [hvnf [hvng [hbdnd [hbdne [hmodnd [hmodne hznd]]]]]]]]]]]]]]] /=.
          have [hit1 hit9] : 1 <= W64.to_uint it_w /\ W64.to_uint it_w <= 9 by smt().
          have heq_d : d{hr}.[0 <- nd{hr}.[0]].[1 <- nd{hr}.[1]].[2 <- nd{hr}.[2]].[3 <- nd{hr}.[3]].[4 <- nd{hr}.[4]] = nd{hr}
            by apply array5_eq5; rewrite !get_setE.
          have heq_e : e{hr}.[0 <- ne{hr}.[0]].[1 <- ne{hr}.[1]].[2 <- ne{hr}.[2]].[3 <- ne{hr}.[3]].[4 <- ne{hr}.[4]] = ne{hr}
            by apply array5_eq5; rewrite !get_setE.
          have heq_f : f{hr}.[0 <- nf{hr}.[0]].[1 <- nf{hr}.[1]].[2 <- nf{hr}.[2]].[3 <- nf{hr}.[3]].[4 <- nf{hr}.[4]] = nf{hr}
            by apply array5_eq5; rewrite !get_setE.
          have heq_g : g{hr}.[0 <- ng{hr}.[0]].[1 <- ng{hr}.[1]].[2 <- ng{hr}.[2]].[3 <- ng{hr}.[3]].[4 <- ng{hr}.[4]] = ng{hr}
            by apply array5_eq5; rewrite !get_setE.
          rewrite !protect_64E hsit heq_d heq_e heq_f heq_g.
          have hdec : W64.to_uint (it_w - W64.one) = W64.to_uint it_w - 1.
          + by rewrite W64.to_uintB ?W64.uleE W64.to_uint1 /=; smt().
          have hmin : 10 - (W64.to_uint it_w - 1) = (10 - W64.to_uint it_w) + 1 by ring.
          rewrite hdec hmin /=.
          rewrite hmem hsrp hwfnf hwfng hwfnd hwfne hz' hvnf hvng hbdnd hbdne hmodnd hmodne /b /=.
          smt().
      * skip => &hr Hpre; split; [exact Hpre |].
        move=> cont0 d0 e0 f0 g0 iter0 s_iter0 s_zeta0 hcont [hmem [hsrp [hitbd [hsit [hcont_eq [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme hdz]]]]]]]]]]]]]]]] /=.
        have hz_it : W64.to_uint iter0 = 0 by move: hcont; rewrite hcont_eq W64.ultE W64.to_uint0; smt().
        move: hz hvf hvg hmd hme; rewrite hz_it /= => -> -> -> -> ->.
        rewrite hmem hsrp hwff hwfg hwfd hwfe hbd hbe /=; exact hdz.
    + (* Final normalization, pack 5->4, and store: lines 1228..1365 *)
      pose st_f := divstep_n 590 (-1) N_K1 a_c.
      have hW4_exp : W4 = exp 2 256 by rewrite (_ : 256 = 64 * 4) // exprM pow2_64 /W4 /W3 /W2 /W; ring.
      have hterm : st_f.`3 = 0.
      * rewrite /st_f; apply (safegcd_590_terminates N_K1 a_c N_K1_pos _ N_K1_odd _);
          [have := N_K1_lt_W4; rewrite hW4_exp; smt() | smt()].
      have hg0_eq : a_c = 0 => st_f.`2 = N_K1.
      * move=> hac0; rewrite /st_f hac0.
        have [h_f0 _] := divstep_n_g0_f 590 (-1) N_K1 _ N_K1_odd; [done | exact h_f0].
      have hf_sign_nz : st_f.`2 <> 0 by have hodd := divstep_f_odd_n 590 (-1) N_K1 a_c _ N_K1_odd; [done | smt()].
      (* Block A: first conditional add of N_K1 (lines 1228..1268 = 41 stmts) *)
      seq 41 : (
        Glob.mem = m0 /\ s_rp = rp0 /\ m62 = M62 /\ wf5s f /\
        val5s_arr f = st_f.`2 /\
        W64.to_uint l0 < B62 /\ W64.to_uint l1 < B62 /\ W64.to_uint l2 < B62 /\ W64.to_uint l3 < B62 /\
        -256 <= W64.to_sint l4 <= 255 /\
        -N_K1 < val5s l0 l1 l2 l3 l4 < N_K1 /\
        exists d_raw, -2 * N_K1 < d_raw < N_K1 /\
          (d_raw * a_c) %% N_K1 = st_f.`2 %% N_K1 /\
          val5s l0 l1 l2 l3 l4 = d_raw + (if d_raw < 0 then N_K1 else 0) /\
          (a_c = 0 => val5s l0 l1 l2 l3 l4 = 0)
      ).
      * wp; skip => &hr [hmem [hsrp [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme hdz]]]]]]]]]]]]] /=.
        move: hwfd => [hd_lt hd4].
        have hd0b : W64.to_uint d{hr}.[0] < B62 by apply hd_lt.
        have hd1b : W64.to_uint d{hr}.[1] < B62 by apply hd_lt.
        have hd2b : W64.to_uint d{hr}.[2] < B62 by apply hd_lt.
        have hd3b : W64.to_uint d{hr}.[3] < B62 by apply hd_lt.
        have hm0' : W64.to_uint (W64.of_int K1_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
        have hm1' : W64.to_uint (W64.of_int K1_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
        have hm2' : W64.to_uint (W64.of_int K1_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
        have hm3' : W64.to_uint (W64.of_int K1_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
        have hm4' : 0 <= W64.to_sint (W64.of_int K1_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
        have hca := cond_add_mod5s_spec d{hr}.[0] d{hr}.[1] d{hr}.[2] d{hr}.[3] d{hr}.[4]
                      (W64.of_int K1_N_L0) (W64.of_int K1_N_L1) (W64.of_int K1_N_L2)
                      (W64.of_int K1_N_L3) (W64.of_int K1_N_L4)
                      _ hd0b hd1b hd2b hd3b hd4 hm0' hm1' hm2' hm3' hm4' _.
        - by rewrite N_K1_5limbs N_K1_pos N_K1_lt_W4.
        - by rewrite N_K1_5limbs -/(val5s_arr d{hr}); smt().
        rewrite N_K1_5limbs in hca; move: hca => /=.
        rewrite /M62 /M62_int /=.
        move=> [hl0 [hl1 [hl2 [hl3 [hl4 hval1]]]]].
        have hd1_bd : -N_K1 < val5s_arr d{hr} + (if val5s_arr d{hr} < 0 then N_K1 else 0) < N_K1 by smt().
        split; [exact hmem | split; [exact hsrp | split; [exact hwff | split; [exact hvf |]]]].
        split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
        split; [apply (val5s_top_bound_tight _ _ _ _ _ N_K1 hl0 hl1 hl2 hl3 N_K1_pos N_K1_lt_W4); rewrite hval1; exact hd1_bd |].
        split; [by rewrite hval1 | exists (val5s_arr d{hr})].
        split; [exact hbd | split; [exact hmd | split; [exact hval1 |]]].
        by move=> hac0; rewrite hval1 -/(val5s_arr d{hr}) (hdz hac0) /=.
      * (* Block B: conditional negate on f.[4] sign (lines 1269..1306 = 38 stmts) *)
        seq 38 : (
          Glob.mem = m0 /\ s_rp = rp0 /\ m62 = M62 /\
          W64.to_uint l0 < B62 /\ W64.to_uint l1 < B62 /\ W64.to_uint l2 < B62 /\ W64.to_uint l3 < B62 /\
          -256 <= W64.to_sint l4 <= 255 /\
          -N_K1 < val5s l0 l1 l2 l3 l4 < N_K1 /\
          exists d_raw, -2 * N_K1 < d_raw < N_K1 /\
            (d_raw * a_c) %% N_K1 = st_f.`2 %% N_K1 /\
            val5s l0 l1 l2 l3 l4 = (if st_f.`2 < 0 then -(d_raw + (if d_raw < 0 then N_K1 else 0))
                                    else d_raw + (if d_raw < 0 then N_K1 else 0)) /\
            (a_c = 0 => val5s l0 l1 l2 l3 l4 = 0)
        ).
        - wp; skip => &hr [hmem [hsrp [hm62 [hwff [hvf [hl0 [hl1 [hl2 [hl3 [hl4 [hd1_bd [d_raw [hdr_bd [hmd [hd1_eq hd1_z]]]]]]]]]]]]]]] /=.
          have hcneg := cond_neg5s_spec l0{hr} l1{hr} l2{hr} l3{hr} l4{hr} hl0 hl1 hl2 hl3 hl4.
          move: hcneg => /=; move=> [hng0 [hng1 [hng2 [hng3 [hng4 hngv]]]]].
          have hmask : f{hr}.[4] `|>>` W8.of_int 63 = (if st_f.`2 < 0 then W64.onew else W64.zero)
            by rewrite sar63_mask (val5s_sign f{hr} hwff) hvf.
          have hms : f{hr}.[4] `|>>` W8.of_int 63 = W64.onew \/ f{hr}.[4] `|>>` W8.of_int 63 = W64.zero
            by rewrite hmask; case (st_f.`2 < 0).
          rewrite hm62 !(cselect_word_eq _ _ _ hms) hmask.
          split; [exact hmem | split; [exact hsrp | split; [done |]]].
          case (st_f.`2 < 0) => [hfneg /= | hfpos /=].
          + split; [exact hng0 | split; [exact hng1 | split; [exact hng2 | split; [exact hng3 |]]]].
            split; [apply (val5s_top_bound_tight _ _ _ _ _ N_K1 hng0 hng1 hng2 hng3 N_K1_pos N_K1_lt_W4); rewrite hngv; smt() |].
            split; [rewrite hngv; smt() |].
            exists d_raw; split; [exact hdr_bd | split; [exact hmd | split; [by rewrite hngv hd1_eq |]]].
            move=> hac0; have := hg0_eq hac0; smt(N_K1_pos).
          + have hzo : (W64.zero = W64.onew) = false by rewrite eq_iff; split => //; rewrite W64.wordP => h; have := h 0 _; [done | by rewrite W64.zerowE // W64.onewE].
            rewrite hzo /=.
            split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
            split; [exact hl4 | split; [exact hd1_bd |]].
            exists d_raw; split; [exact hdr_bd | split; [exact hmd | split; [exact hd1_eq | exact hd1_z]]].
        - (* Block C + D: second conditional add, pack 5->4, store *)
          wp; skip => &hr [hmem [hsrp [hm62 [hl0 [hl1 [hl2 [hl3 [hl4 [hd2_bd [d_raw [hdr_bd [hmd2 [hd2_eq hd2_z]]]]]]]]]]]]] /=.
          have hm0' : W64.to_uint (W64.of_int K1_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
          have hm1' : W64.to_uint (W64.of_int K1_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
          have hm2' : W64.to_uint (W64.of_int K1_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
          have hm3' : W64.to_uint (W64.of_int K1_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
          have hm4' : 0 <= W64.to_sint (W64.of_int K1_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
          have hl4_le : -512 <= W64.to_sint l4{hr} <= 255 by smt().
          have hca2 := cond_add_mod5s_spec l0{hr} l1{hr} l2{hr} l3{hr} l4{hr}
                         (W64.of_int K1_N_L0) (W64.of_int K1_N_L1) (W64.of_int K1_N_L2)
                         (W64.of_int K1_N_L3) (W64.of_int K1_N_L4)
                         _ hl0 hl1 hl2 hl3 hl4_le hm0' hm1' hm2' hm3' hm4' _.
          - by rewrite N_K1_5limbs N_K1_pos N_K1_lt_W4.
          - by rewrite N_K1_5limbs; smt().
          rewrite N_K1_5limbs in hca2; move: hca2 => /=; move=> [ho0 [ho1 [ho2 [ho3 [ho4 hvo]]]]].
          have hnorm := safegcd_final_norm_spec N_K1 d_raw st_f.`2 N_K1_pos _ hf_sign_nz; [smt() |].
          move: hnorm => /=; move=> [hnorm_bd hnorm_mod].
          pose mask3 := l4{hr} `|>>` W8.of_int 63.
          pose c3_0 := l0{hr} + (W64.of_int 4598842128380346689 `&` mask3).
          pose r3_0 := c3_0 `&` M62.
          pose c3_1 := (c3_0 `>>` W8.of_int 62) + l1{hr} + (W64.of_int 3079181878673178862 `&` mask3).
          pose r3_1 := c3_1 `&` M62.
          pose c3_2 := (c3_1 `>>` W8.of_int 62) + l2{hr} + (W64.of_int 4611686018427387883 `&` mask3).
          pose r3_2 := c3_2 `&` M62.
          pose c3_3 := (c3_2 `>>` W8.of_int 62) + l3{hr} + (W64.of_int 4611686018427387903 `&` mask3).
          pose r3_3 := c3_3 `&` M62.
          pose r3_4 := l4{hr} + (c3_3 `>>` W8.of_int 62) + (W64.of_int 255 `&` mask3).
          have hv3_eq : val5s r3_0 r3_1 r3_2 r3_3 r3_4
                      = (let d1 = d_raw + (if d_raw < 0 then N_K1 else 0) in
                         let d2 = if st_f.`2 < 0 then -d1 else d1 in
                         d2 + (if d2 < 0 then N_K1 else 0))
            by rewrite hvo hd2_eq.
          have ho4_pos : 0 <= W64.to_sint r3_4 <= 255.
          - apply (val5s_top_bound_nneg r3_0 r3_1 r3_2 r3_3 r3_4 N_K1 ho0 ho1 ho2 ho3 N_K1_pos N_K1_lt_W4).
            by rewrite hv3_eq; exact hnorm_bd.
          have hpack := pack5to4_spec r3_0 r3_1 r3_2 r3_3 r3_4 ho0 ho1 ho2 ho3 ho4_pos.
          rewrite !protect_64E hmem hsrp ?ptr_add_0 ?ptr_add_small //=.
          rewrite hm62.
          pose w0 := (r3_1 `<<` W8.of_int 62) `|` r3_0.
          pose w1 := (r3_1 `>>` W8.of_int 2) `|` (r3_2 `<<` W8.of_int 60).
          pose w2 := (r3_2 `>>` W8.of_int 4) `|` (r3_3 `<<` W8.of_int 58).
          pose w3 := (r3_3 `>>` W8.of_int 6) `|` (r3_4 `<<` W8.of_int 56).
          have hw0_eq : w0 = r3_0 `|` (r3_1 `<<` W8.of_int 62) by exact W64.orwC.
          have hval_res : val4 w0 w1 w2 w3 = val5s r3_0 r3_1 r3_2 r3_3 r3_4
            by rewrite hw0_eq; exact hpack.
          have hst_mem :
            storeW64
              (storeW64
                (storeW64
                  (storeW64 m0 (W64.to_uint rp0) w0)
                  (W64.to_uint rp0 + 8) w1)
                (W64.to_uint rp0 + 16) w2)
              (W64.to_uint rp0 + 24) w3 = store4 m0 rp0 w0 w1 w2 w3
            by rewrite /store4.
          rewrite -/(r3_0) -/(r3_1) -/(r3_2) -/(r3_3) -/(w0) -/(w1) -/(w2) -/(w3) hst_mem store4_val // hval_res hv3_eq /= -ha_c.
          split; [exact hnorm_bd |].
          split.
          - split => [hac0 | hacnz].
            + have hd20 : (if st_f.`2 < 0 then -(d_raw + (if d_raw < 0 then N_K1 else 0))
                           else d_raw + (if d_raw < 0 then N_K1 else 0)) = 0
                by rewrite -hd2_eq (hd2_z hac0).
              by rewrite hd20 /=.
            + have hfin := safegcd_prime_final N_K1 a_c (-1) N_K1 a_c st_f.`2 590 _ prime_N_K1 N_K1_odd _ _ hterm;
                [done | smt(modz_cmp N_K1_pos) | done |].
              move: hnorm_bd hnorm_mod => /= => hnorm_bd' hnorm_mod'.
              apply (safegcd_inv_conclude N_K1 a_c d_raw st_f.`2 _ prime_N_K1 _ hfin hmd2 hnorm_bd' hnorm_mod');
                smt(modz_cmp N_K1_pos).
          - move=> j hj; exact (store4_frame m0 rp0 w0 w1 w2 w3 j hj).
qed.

lemma sfj_k1_fn_inv_ct_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fn.M.sfj_k1_fn_inv_ct :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    (let a_c = load4_val m0 ap0 %% N_K1 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_K1 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap.
  conseq (: true ==> true) (sfj_k1_fn_inv_ct_hoare m0 rp0 ap0 hrp hap) => //.
  exact sfj_k1_fn_inv_ct_ll.
qed.

end section Secp256k1FnInv.
