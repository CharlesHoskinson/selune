(* Layer B Verification: Variable-Time SafeGCD62 Inversion for p256_point_pub (x86-64 typing) *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder.
from Jasmin require import JModel_x86.
import SLH64 Ring.IntID IntOrder.
require import Array4 Array5 Common Primes SafeGCDPoly SafeGCD SafeGCDWords SafeGCDVar.
require import P256_fp_mont_proof P256_fn_mont_proof P256_fp_sqrt_proof P256_curve P256_point_pub.
require P256_fp_mont P256_fp_inv_proof P256_fn_inv_proof.

section P256PubInv.

(* ============================================================================ *)
(* Part 1: Modulus Parameterization, Constants, and Word Helpers               *)
(* ============================================================================ *)

op P256_P_INV62 : int = 4611686018427387903.
op P256_N_INV62 : int = 3687945983376704433.

op mod5_ok (M M_inv62 : int) (smod : W64.t Array5.t) : bool =
  prime M /\ 0 < M /\ M <= P_256 /\ M %% 2 <> 0 /\
  0 <= M_inv62 < B62 /\ (M * M_inv62) %% B62 = 1 /\
  W64.to_uint smod.[0] < B62 /\ W64.to_uint smod.[1] < B62 /\
  W64.to_uint smod.[2] < B62 /\ W64.to_uint smod.[3] < B62 /\
  0 <= W64.to_sint smod.[4] <= 255 /\
  val5s_arr smod = M.

lemma N_256_le_P_256 : N_256 <= P_256 by rewrite /N_256 /P_256.

op p256_pmod_arr : W64.t Array5.t =
  Array5.of_list W64.zero
    [W64.of_int 4611686018427387903; W64.of_int 17179869183;
     W64.of_int 0; W64.of_int 4611685743549481024; W64.of_int 255].

op p256_nmod_arr : W64.t Array5.t =
  Array5.of_list W64.zero
    [W64.of_int 3727233105432618321; W64.of_int 3718823987352861203;
     W64.of_int 4611686018427387899; W64.of_int 4611685743549481023; W64.of_int 255].

lemma p256_pmod_ok : mod5_ok P_256 P256_P_INV62 p256_pmod_arr.
proof.
  rewrite /mod5_ok /p256_pmod_arr /P256_P_INV62 /val5s_arr /=.
  split; [exact prime_P_256 |].
  split; [exact P_256_pos |].
  split; [exact P256_fp_inv_proof.P_256_odd |].
  split; [by rewrite /B62 |].
  split; [exact P256_fp_inv_proof.P_256_inv62_spec |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite W64.to_sintE W64.of_uintK /W64.smod /= |].
  exact P256_fp_inv_proof.P_256_5limbs.
qed.

lemma p256_nmod_ok : mod5_ok N_256 P256_N_INV62 p256_nmod_arr.
proof.
  rewrite /mod5_ok /p256_nmod_arr /P256_N_INV62 /val5s_arr /=.
  split; [exact P256_fn_inv_proof.prime_N_256 |].
  split; [exact N_256_pos |].
  split; [exact N_256_le_P_256 |].
  split; [exact P256_fn_inv_proof.N_256_odd |].
  split; [by rewrite /B62 |].
  split; [exact P256_fn_inv_proof.N_256_inv62_spec |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite /B62 |].
  split; [by rewrite W64.to_sintE W64.of_uintK /W64.smod /= |].
  exact P256_fn_inv_proof.N_256_5limbs.
qed.

local lemma array5_eq5 (a b : W64.t Array5.t) :
  a.[0] = b.[0] => a.[1] = b.[1] => a.[2] = b.[2] => a.[3] = b.[3] => a.[4] = b.[4] =>
  a = b.
proof. by move=> h0 h1 h2 h3 h4; apply Array5.ext_eq => i hi; smt(). qed.

local lemma w64_to_sint_zero : W64.to_sint W64.zero = 0.
proof. by rewrite W64.to_sintE W64.to_uint0 /W64.smod /=. qed.

local lemma w64_to_uint_small (n : int) :
  0 <= n < W => W64.to_uint (W64.of_int n) = n.
proof. by move=> hn; rewrite W64.of_uintK ?W64_mod modz_small. qed.

lemma w64_neg_sub2_sint (z : W64.t) (zi : int) :
  W64.to_sint z = zi => `|zi| < B62 =>
  W64.to_sint ((- z) - W64.of_int 2) = - zi - 2.
proof.
  move=> hz hzi.
  have hbd : -(W %/ 2) <= - zi - 2 <= W %/ 2 - 1 by rewrite W_half_eq_2_B62 /B62; smt().
  have heq : (- z) - W64.of_int 2 = W64.of_int (- zi - 2).
  - apply W64.to_uint_eq; rewrite W64.to_uintD !W64.to_uintN !W64.of_uintK ?W64_mod.
    have hm := w64_sint_mod_W z; rewrite hz in hm.
    have hz_bd := to_uint_bound z; rewrite /= in hz_bd.
    rewrite /W; smt(modzDml modzDmr modzNm modz_mod).
  exact (to_sint_modW (- zi - 2) ((- z) - W64.of_int 2) hbd heq).
qed.

lemma mod_pow2_shrink (x y a b : int) :
  0 <= a <= b => x %% exp 2 b = y %% exp 2 b => x %% exp 2 a = y %% exp 2 a.
proof.
  move=> [ha hab] hmod.
  have hdvd : exp 2 a %| exp 2 b.
  - have -> : b = a + (b - a) by ring.
    rewrite exprD_nneg 1:ha 1:/#; apply dvdz_mulr; exact dvdzz.
  by rewrite -(modz_dvd x (exp 2 b) (exp 2 a) hdvd) hmod modz_dvd.
qed.

lemma divstep_mat_n_skip_zeros_iter (tz k z_i f_i g_i : int) :
  0 <= k => 0 <= tz => f_i %% 2 <> 0 =>
  let ms = divstep_mat_n k z_i f_i g_i 1 in
  exp 2 tz %| ms.`3 =>
  divstep_mat_n (k + tz) z_i f_i g_i 1 =
  (ms.`1 - tz, ms.`2, ms.`3 %/ exp 2 tz, ms.`4 * exp 2 tz, ms.`5 * exp 2 tz, ms.`6, ms.`7).
proof.
  move=> hk htz hfodd; elim/intind: tz htz => [|j hj ih] /=.
  - by move=> _; smt().
  - move=> hdvd_succ.
    have hjS : exp 2 (j + 1) = exp 2 j * 2 by rewrite exprS // mulrC.
    have h2pos : 0 < exp 2 j by smt(pow2_ge1).
    have hdvd_j : exp 2 j %| (divstep_mat_n k z_i f_i g_i 1).`3.
    + have hd_step : exp 2 j %| exp 2 (j + 1) by rewrite hjS; apply dvdz_mulr; exact dvdzz.
      exact (dvdz_trans (exp 2 (j + 1)) _ _ hd_step hdvd_succ).
    have hms_j := ih hdvd_j.
    have hg_div2 : ((divstep_mat_n k z_i f_i g_i 1).`3 %/ exp 2 j) %% 2 = 0.
    + move: hdvd_succ => /dvdzP [q hq]; rewrite hq hjS.
      have -> : q * (exp 2 j * 2) = (2 * q) * exp 2 j by ring.
      rewrite mulzK 1:/# mulrC modzMl //.
    have -> : k + (j + 1) = (k + j) + 1 by ring.
    rewrite {1}/divstep_mat_n iterS 1:/# -/(divstep_mat_n (k + j) z_i f_i g_i 1) hms_j /= {1}/divstep_mat_step /=.
    by rewrite hg_div2 /= hjS divzMr 1:/# 1://; smt().
qed.

lemma or2_zero_iff (a b : W64.t) :
  (a `|` b = W64.zero) <=> (a = W64.zero /\ b = W64.zero).
proof.
  split => [h | [-> ->]].
  - split; apply W64.wordP => i hi; rewrite W64.zerowE //=;
      have [h0 _] := W64.wordP (a `|` b) W64.zero;
      have := h0 h i hi; rewrite W64.orwE W64.zerowE //; smt().
  - by rewrite W64.or0w.
qed.

lemma or4_zero_iff (a b c d : W64.t) :
  (((a `|` b) `|` c) `|` d = W64.zero) <=>
  (a = W64.zero /\ b = W64.zero /\ c = W64.zero /\ d = W64.zero).
proof. by rewrite !or2_zero_iff; smt(). qed.

lemma or5_zero_iff (a b c d e : W64.t) :
  ((((a `|` b) `|` c) `|` d) `|` e = W64.zero) <=>
  (a = W64.zero /\ b = W64.zero /\ c = W64.zero /\ d = W64.zero /\ e = W64.zero).
proof. by rewrite !or2_zero_iff; smt(). qed.

lemma val4_zero_iff (x : W64.t Array4.t) :
  (x.[0] = W64.zero /\ x.[1] = W64.zero /\ x.[2] = W64.zero /\ x.[3] = W64.zero) <=>
  val4_arr x = 0.
proof.
  split => [[h0 [h1 [h2 h3]]] | hz].
  - by rewrite /val4_arr /val4 h0 h1 h2 h3 !W64.to_uint0.
  - have ? := to_uint_bound x.[0]; have ? := to_uint_bound x.[1];
    have ? := to_uint_bound x.[2]; have ? := to_uint_bound x.[3].
    move: hz; rewrite /val4_arr /val4 /W3 /W2 /W => hz.
    rewrite !W64.to_uint_eq !W64.to_uint0; smt().
qed.

lemma wf5s_zero_iff (a : W64.t Array5.t) :
  wf5s a =>
  (((((a.[0] `|` a.[1]) `|` a.[2]) `|` a.[3]) `|` a.[4]) = W64.zero <=>
   val5s_arr a = 0).
proof.
  move=> [hlow h4]; rewrite or5_zero_iff.
  have hlo := val5s_low4_bounds a.[0] a.[1] a.[2] a.[3]
                (hlow 0 _) (hlow 1 _) (hlow 2 _) (hlow 3 _) => //.
  split => [[h0 [h1 [h2 [h3 ha4]]]] | hz].
  - by rewrite /val5s_arr /val5s h0 h1 h2 h3 ha4 !W64.to_uint0 w64_to_sint_zero.
  - have h4_0 : W64.to_sint a.[4] = 0 by move: hz; rewrite /val5s_arr /val5s; smt(B62_pos).
    have ha4_0 : a.[4] = W64.zero.
    + apply W64.to_uint_eq; rewrite W64.to_uint0.
      have ha4_bd := to_uint_bound a.[4]; rewrite /= in ha4_bd.
      have hm := w64_sint_mod_W a.[4]; rewrite h4_0 /W in hm; smt().
    have ? := to_uint_bound a.[0]; have ? := to_uint_bound a.[1];
    have ? := to_uint_bound a.[2]; have ? := to_uint_bound a.[3].
    rewrite ha4_0 !W64.to_uint_eq !W64.to_uint0.
    move: hz; rewrite /val5s_arr /val5s h4_0 /B62_4 /B62_3 /B62_2 /B62 /=; smt().
qed.

(* ============================================================================ *)
(* Part 2: Direct sim Transfers (mac_s128, asr62_s128, sg62_lin2)               *)
(* ============================================================================ *)

lemma pub_mac_s128_equiv :
  equiv [ P256_point_pub.M.mac_s128 ~ P256_fp_mont.M.mac_s128 :
    ={acc_hi, acc_lo, a, b} ==> ={res} ].
proof. by proc; sim. qed.

lemma pub_mac_s128_ll : islossless P256_point_pub.M.mac_s128.
proof. by proc; islossless. qed.

lemma pub_mac_s128_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ P256_point_pub.M.mac_s128 :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0
  ].
proof.
  by conseq pub_mac_s128_equiv (P256_fp_inv_proof.p256_fp_mac_s128_hoare hi0 lo0 a0 b0); smt().
qed.

lemma pub_asr62_s128_equiv :
  equiv [ P256_point_pub.M.asr62_s128 ~ P256_fp_mont.M.asr62_s128 :
    ={acc_hi, acc_lo} ==> ={res} ].
proof. by proc; sim. qed.

lemma pub_asr62_s128_ll : islossless P256_point_pub.M.asr62_s128.
proof. by proc; islossless. qed.

lemma pub_asr62_s128_hoare (hi0 lo0 : W64.t) :
  hoare [ P256_point_pub.M.asr62_s128 :
    acc_hi = hi0 /\ acc_lo = lo0 ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 %/ B62
  ].
proof.
  by conseq pub_asr62_s128_equiv (P256_fp_inv_proof.p256_fp_asr62_s128_hoare hi0 lo0); smt().
qed.

lemma pub_sg62_lin2_equiv :
  equiv [ P256_point_pub.M.sg62_lin2 ~ P256_fp_mont.M.fp_sg62_lin2 :
    ={sx, sy, c0, c1} ==> ={res} ].
proof. by proc; sim. qed.

lemma pub_sg62_lin2_ll : islossless P256_point_pub.M.sg62_lin2.
proof. by proc; wp; do 5! (call pub_asr62_s128_ll; wp; call pub_mac_s128_ll; wp; call pub_mac_s128_ll; wp); skip => />. qed.

lemma pub_sg62_lin2_hoare (f0 g0 : W64.t Array5.t) (c0w c1w : W64.t) (target : int) :
  wf5s f0 => wf5s g0 =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target =>
  `|target| <= P_256 =>
  hoare [ P256_point_pub.M.sg62_lin2 :
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  move=> hwff hwfg hc01 hlin htgt.
  by conseq pub_sg62_lin2_equiv (P256_fp_inv_proof.p256_fp_sg62_lin2_hoare f0 g0 c0w c1w target hwff hwfg hc01 hlin htgt); smt().
qed.

lemma pub_sg62_lin2_call (f0 g0 : W64.t Array5.t) (c0w c1w : W64.t) (target : int) :
  hoare [ P256_point_pub.M.sg62_lin2 :
    wf5s f0 /\ wf5s g0 /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target /\
    `|target| <= P_256 /\
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  case (wf5s f0 /\ wf5s g0 /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
        W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target /\
        `|target| <= P_256) => [[hwff [hwfg [hc01 [hlin htgt]]]] | hbad].
  - by conseq (pub_sg62_lin2_hoare f0 g0 c0w c1w target hwff hwfg hc01 hlin htgt) => />.
  - by bypr => &m [#]; smt().
qed.

lemma pub_sg62_lin2_spec (f0 g0 : W64.t Array5.t) (c0w c1w : W64.t) (target : int) :
  wf5s f0 => wf5s g0 =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target =>
  `|target| <= P_256 =>
  phoare [ P256_point_pub.M.sg62_lin2 :
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w ==>
    wf5s res /\ val5s_arr res = target
  ] = 1%r.
proof.
  move=> hwff hwfg hc01 hlin htgt.
  conseq (: true ==> true) (pub_sg62_lin2_hoare f0 g0 c0w c1w target hwff hwfg hc01 hlin htgt) => //.
  exact pub_sg62_lin2_ll.
qed.

(* ============================================================================ *)
(* Part 3: Parametric sg62_calc_m and sg62_lin3_mod                             *)
(* ============================================================================ *)

lemma pub_sg62_calc_m_ll : islossless P256_point_pub.M.sg62_calc_m.
proof. by proc; islossless. qed.

lemma pub_sg62_calc_m_hoare (M M_inv62 : int) (smod_in d_arr e_arr : W64.t Array5.t) (c0w c1w : W64.t) :
  mod5_ok M M_inv62 smod_in =>
  wf5s d_arr => wf5s e_arr =>
  -2 * M < val5s_arr d_arr < M =>
  -2 * M < val5s_arr e_arr < M =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  hoare [ P256_point_pub.M.sg62_calc_m :
    c0 = c0w /\ c1 = c1w /\
    d0 = d_arr.[0] /\ e0 = e_arr.[0] /\
    sd_m = (d_arr.[4] `|>>` W8.of_int 63) /\
    se_m = (e_arr.[4] `|>>` W8.of_int 63) /\
    inv62 = W64.of_int M_inv62 ==>
    -2 * B62 + 1 <= W64.to_sint res <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint res * M) %% B62 = 0 /\
    W64.to_sint res =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * M_inv62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62
  ].
proof.
  move=> hmod hwfd hwfe hd_bd he_bd hc01.
  move: hmod => [_ [hM_pos [_ [hM_odd [hinv_bd [hinv_eq _]]]]]].
  have hw := wuille_md_word M M_inv62 (val5s_arr d_arr) (val5s_arr e_arr) d_arr e_arr c0w c1w
               hM_pos hM_odd hinv_eq hinv_bd hd_bd he_bd hwfd hwfe _ _ hc01; [done | done |].
  move: hw => /=; move=> [hmd_eq [hmd_bd hdiv0]].
  proc; wp; skip => &hr [-> [-> [-> [-> [-> [-> ->]]]]]] /=.
  have -> : W64.of_int 4611686018427387903 = M62 by rewrite /M62 /M62_int.
  by split; [exact hmd_bd | split; [exact hdiv0 | exact hmd_eq]].
qed.

lemma pub_sg62_calc_m_call (M M_inv62 : int) (smod_in d_arr e_arr : W64.t Array5.t) (c0w c1w : W64.t) :
  hoare [ P256_point_pub.M.sg62_calc_m :
    mod5_ok M M_inv62 smod_in /\
    wf5s d_arr /\ wf5s e_arr /\
    -2 * M < val5s_arr d_arr < M /\
    -2 * M < val5s_arr e_arr < M /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    c0 = c0w /\ c1 = c1w /\
    d0 = d_arr.[0] /\ e0 = e_arr.[0] /\
    sd_m = (d_arr.[4] `|>>` W8.of_int 63) /\
    se_m = (e_arr.[4] `|>>` W8.of_int 63) /\
    inv62 = W64.of_int M_inv62 ==>
    -2 * B62 + 1 <= W64.to_sint res <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint res * M) %% B62 = 0 /\
    W64.to_sint res =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * M_inv62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62
  ].
proof.
  case (mod5_ok M M_inv62 smod_in /\
        wf5s d_arr /\ wf5s e_arr /\
        -2 * M < val5s_arr d_arr < M /\
        -2 * M < val5s_arr e_arr < M /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62) => [[hmod [hwfd [hwfe [hd [he hc01]]]]] | hbad].
  - by conseq (pub_sg62_calc_m_hoare M M_inv62 smod_in d_arr e_arr c0w c1w hmod hwfd hwfe hd he hc01) => />.
  - by bypr => &m [#]; smt().
qed.

lemma pub_sg62_lin3_mod_ll : islossless P256_point_pub.M.sg62_lin3_mod.
proof.
  proc; wp; call pub_asr62_s128_ll; wp.
  do 4! (call pub_mac_s128_ll; wp; call pub_mac_s128_ll; wp; call pub_mac_s128_ll; wp; call pub_asr62_s128_ll; wp).
  wp; call pub_mac_s128_ll; wp; call pub_mac_s128_ll; wp; call pub_mac_s128_ll; wp; skip => />.
qed.

lemma pub_sg62_lin3_mod_hoare
  (M M_inv62 : int) (smod_in d_arr e_arr : W64.t Array5.t) (c0w c1w cmw : W64.t) :
  mod5_ok M M_inv62 smod_in =>
  wf5s d_arr => wf5s e_arr =>
  -2 * M < val5s_arr d_arr < M =>
  -2 * M < val5s_arr e_arr < M =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  -2 * B62 + 1 <= W64.to_sint cmw <= B62 =>
  (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * M) %% B62 = 0 =>
  W64.to_sint cmw =
    (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
    (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
    ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * M_inv62 +
     ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62 =>
  hoare [ P256_point_pub.M.sg62_lin3_mod :
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw ==>
    wf5s res /\
    -2 * M < val5s_arr res < M /\
    (B62 * val5s_arr res) %% M =
      (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) %% M
  ].
proof.
  move=> hmod hwfd hwfe hd_bd he_bd hc01 hcm_bd hdiv0 hcm_eq.
  move: hmod => [_ [hM_pos [hM_le [hM_odd [_ [hinv_eq [hm0_lt [hm1_lt [hm2_lt [hm3_lt [hm4_bd hM_val]]]]]]]]]]].
  have hM_lt_W4 : M < W4 by have := P_256_lt_W4; smt().
  have hwuille := wuille_de_update_spec M M_inv62 (val5s_arr d_arr) (val5s_arr e_arr)
                    (W64.to_sint c0w) (W64.to_sint c1w) hM_pos hM_odd hinv_eq hd_bd he_bd hc01.
  move: hwuille => /=; move=> [_ [_ [_ [hd'_bd hd'_mod]]]].
  have [c0i c1i [hc0i hc1i]] : exists c0i c1i, c0i = W64.to_sint c0w /\ c1i = W64.to_sint c1w
    by exists (W64.to_sint c0w) (W64.to_sint c1w).
  have hc01' : `|c0i| + `|c1i| <= B62 by rewrite hc0i hc1i; exact hc01.
  have hdiv0' : (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + W64.to_sint cmw * M) %% B62 = 0
    by rewrite hc0i hc1i; exact hdiv0.
  pose cmi := W64.to_sint cmw.
  pose x0 := W64.to_uint d_arr.[0]. pose x1 := W64.to_uint d_arr.[1].
  pose x2 := W64.to_uint d_arr.[2]. pose x3 := W64.to_uint d_arr.[3].
  pose x4 := W64.to_sint d_arr.[4].
  pose y0 := W64.to_uint e_arr.[0]. pose y1 := W64.to_uint e_arr.[1].
  pose y2 := W64.to_uint e_arr.[2]. pose y3 := W64.to_uint e_arr.[3].
  pose y4 := W64.to_sint e_arr.[4].
  pose m0 := W64.to_uint smod_in.[0]. pose m1 := W64.to_uint smod_in.[1].
  pose m2 := W64.to_uint smod_in.[2]. pose m3 := W64.to_uint smod_in.[3].
  pose m4 := W64.to_sint smod_in.[4].
  move: hwfd hwfe => [hdx hdx4] [hey hey4].
  have hx0_s : W64.to_sint d_arr.[0] = x0 by rewrite /x0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 0 _; smt().
  have hx1_s : W64.to_sint d_arr.[1] = x1 by rewrite /x1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 1 _; smt().
  have hx2_s : W64.to_sint d_arr.[2] = x2 by rewrite /x2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 2 _; smt().
  have hx3_s : W64.to_sint d_arr.[3] = x3 by rewrite /x3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 3 _; smt().
  have hy0_s : W64.to_sint e_arr.[0] = y0 by rewrite /y0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 0 _; smt().
  have hy1_s : W64.to_sint e_arr.[1] = y1 by rewrite /y1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 1 _; smt().
  have hy2_s : W64.to_sint e_arr.[2] = y2 by rewrite /y2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 2 _; smt().
  have hy3_s : W64.to_sint e_arr.[3] = y3 by rewrite /y3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 3 _; smt().
  have hm0_s : W64.to_sint smod_in.[0] = m0 by rewrite /m0 w64_to_sint_uint_small // W_half_eq_2_B62; smt(B62_pos).
  have hm1_s : W64.to_sint smod_in.[1] = m1 by rewrite /m1 w64_to_sint_uint_small // W_half_eq_2_B62; smt(B62_pos).
  have hm2_s : W64.to_sint smod_in.[2] = m2 by rewrite /m2 w64_to_sint_uint_small // W_half_eq_2_B62; smt(B62_pos).
  have hm3_s : W64.to_sint smod_in.[3] = m3 by rewrite /m3 w64_to_sint_uint_small // W_half_eq_2_B62; smt(B62_pos).
  have hx0_bd : 0 <= x0 < B62 by rewrite /x0 (hdx 0 _) 1://; smt(to_uint_bound).
  have hx1_bd : 0 <= x1 < B62 by rewrite /x1 (hdx 1 _) 1://; smt(to_uint_bound).
  have hx2_bd : 0 <= x2 < B62 by rewrite /x2 (hdx 2 _) 1://; smt(to_uint_bound).
  have hx3_bd : 0 <= x3 < B62 by rewrite /x3 (hdx 3 _) 1://; smt(to_uint_bound).
  have hy0_bd : 0 <= y0 < B62 by rewrite /y0 (hey 0 _) 1://; smt(to_uint_bound).
  have hy1_bd : 0 <= y1 < B62 by rewrite /y1 (hey 1 _) 1://; smt(to_uint_bound).
  have hy2_bd : 0 <= y2 < B62 by rewrite /y2 (hey 2 _) 1://; smt(to_uint_bound).
  have hy3_bd : 0 <= y3 < B62 by rewrite /y3 (hey 3 _) 1://; smt(to_uint_bound).
  have hm0_bd : 0 <= m0 < B62 by rewrite /m0; smt(to_uint_bound).
  have hm1_bd : 0 <= m1 < B62 by rewrite /m1; smt(to_uint_bound).
  have hm2_bd : 0 <= m2 < B62 by rewrite /m2; smt(to_uint_bound).
  have hm3_bd : 0 <= m3 < B62 by rewrite /m3; smt(to_uint_bound).
  have hbnds := lin5_limbs_bounds c0i c1i cmi x0 x1 x2 x3 x4 y0 y1 y2 y3 y4 m0 m1 m2 m3 m4
                  hc01' hcm_bd hx0_bd hx1_bd hx2_bd hx3_bd hdx4 hy0_bd hy1_bd hy2_bd hy3_bd hey4
                  hm0_bd hm1_bd hm2_bd hm3_bd hm4_bd.
  move: hbnds => /=; move=> [hb01 [hb02 [hb03 [hba0
                            [hb11 [hb12 [hb13 [hba1
                            [hb21 [hb22 [hb23 [hba2
                            [hb31 [hb32 [hb33 [hba3
                            [hb41 [hb42 [hb43 hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0i * x0 + c1i * y0 + cmi * m0.
  pose s1 := c0i * x1 + c1i * y1 + cmi * m1.
  pose s2 := c0i * x2 + c1i * y2 + cmi * m2.
  pose s3 := c0i * x3 + c1i * y3 + cmi * m3.
  pose s4 := c0i * x4 + c1i * y4 + cmi * m4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have -> : a0 = c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * M
                   - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                          + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                          + cmi * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4)).
    + rewrite /a0 /s0 -hM_val /val5s_arr /val5s /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /m0 /m1 /m2 /m3 /m4.
      by rewrite /B62_4 /B62_3 /B62_2; ring.
    have -> : (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * M
               - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                      + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                      + cmi * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4)))
            = (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * M)
              + (- (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                  + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                  + cmi * (m1 + B62 * m2 + B62_2 * m3 + B62_3 * m4))) * B62 by ring.
    by rewrite modzMDr hdiv0'.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0
    by rewrite /W64.wdwords W64.to_uint0 w64_to_sint_zero.
  proc.
  (* Limb 0: stmts 1..11 *)
  seq 11 : (
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a0 %/ B62
  ).
  - ecall (pub_asr62_s128_hoare hi lo).
    wp; ecall (pub_mac_s128_hoare hi lo cm k).
    wp; ecall (pub_mac_s128_hoare hi lo c1 b).
    wp; ecall (pub_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> ->]]]]] /=.
    rewrite hwd0 hx0_s hy0_s hm0_s.
    split; [by move: hb01; rewrite hc0i /x0; smt() | move=> _ r1 hr1].
    split; [by move: hb02; rewrite hc0i hc1i /x0 /y0 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb03; rewrite hc0i hc1i /cmi /x0 /y0 /m0 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite /M62 /M62_int hr4 hr3 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0; smt().
  (* Limb 1: stmts 12..21 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a1 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62
  ).
  - ecall (pub_asr62_s128_hoare hi lo).
    wp; ecall (pub_mac_s128_hoare hi lo cm k).
    wp; ecall (pub_mac_s128_hoare hi lo c1 b).
    wp; ecall (pub_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> [-> ha1_in]]]]]]] /=.
    rewrite hx1_s hy1_s hm1_s.
    split; [by move: hb11; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 ha1_in /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb12; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb13; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1; smt().
  (* Limb 2: stmts 22..31 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a2 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62
  ).
  - ecall (pub_asr62_s128_hoare hi lo).
    wp; ecall (pub_mac_s128_hoare hi lo cm k).
    wp; ecall (pub_mac_s128_hoare hi lo c1 b).
    wp; ecall (pub_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> [-> [ha2_in hnd0]]]]]]]] /=.
    rewrite hx2_s hy2_s hm2_s.
    split; [by move: hb21; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 ha2_in /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb22; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb23; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2; smt().
  (* Limb 3: stmts 32..41 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a3 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62 /\
    W64.to_uint res_0.[2] = a3 %% B62
  ).
  - ecall (pub_asr62_s128_hoare hi lo).
    wp; ecall (pub_mac_s128_hoare hi lo cm k).
    wp; ecall (pub_mac_s128_hoare hi lo c1 b).
    wp; ecall (pub_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> [-> [ha3_in [hnd0 hnd1]]]]]]]]] /=.
    rewrite hx3_s hy3_s hm3_s.
    split; [by move: hb31; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 ha3_in /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb32; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb33; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3; smt().
  (* Limb 4 & return: stmts 42..53 *)
  wp; ecall (pub_asr62_s128_hoare hi lo).
  wp; ecall (pub_mac_s128_hoare hi lo cm k).
  wp; ecall (pub_mac_s128_hoare hi lo c1 b).
  wp; ecall (pub_mac_s128_hoare hi lo c0 a).
  wp; skip => &hr [-> [-> [-> [-> [-> [-> [-> [ha4_in [hnd0 [hnd1 hnd2]]]]]]]]]] /=.
  split; [by move: hb41; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 /x4 ha4_in /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
  split; [by move: hb42; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 /x4 /y4 hr1; smt() | move=> _ r2 hr2].
  split; [by move: hb43; rewrite hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 /x4 /y4 /m4 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
  have ha4_val : W64.wdwords r4.`1 r4.`2 = a4 %/ B62.
  - by rewrite hr4 hr3 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 /x4 /y4 /m4; smt().
  have hlo_sint : W64.to_sint r4.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnd3 : W64.to_uint (r3.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /m0 /x1 /y1 /m1 /x2 /y2 /m2 /x3 /y3 /m3 /x4 /y4 /m4; smt().
  have hnd_lt0 : 0 <= W64.to_uint res_0{hr}.[0] /\ W64.to_uint res_0{hr}.[0] < B62 by rewrite hnd0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnd_lt1 : 0 <= W64.to_uint res_0{hr}.[1] /\ W64.to_uint res_0{hr}.[1] < B62 by rewrite hnd1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnd_lt2 : 0 <= W64.to_uint res_0{hr}.[2] /\ W64.to_uint res_0{hr}.[2] < B62 by rewrite hnd2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnd_lt3 : 0 <= W64.to_uint (r3.`2 `&` M62) /\ W64.to_uint (r3.`2 `&` M62) < B62 by rewrite hnd3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * M.
  - rewrite /s0 /s1 /s2 /s3 /s4 -hM_val /val5s_arr /val5s /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /m0 /m1 /m2 /m3 /m4.
    by rewrite /B62_4 /B62_3 /B62_2; ring.
  have hval_res :
    val5s_arr res_0{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2] =
    (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * M) %/ B62.
  - by rewrite /val5s_arr /val5s !get_setE //= hnd0 hnd1 hnd2 hnd3 hlo_sint hsum_eq hlin_comb.
  have hval_res' :
    val5s res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r3.`2 `&` M62) r4.`2 =
    val5s_arr res_0{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2]
    by rewrite /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r4.`2 <= 255.
  - apply (val5s_top_bound res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r3.`2 `&` M62) r4.`2 M);
      [smt() | smt() | smt() | smt() | exact hM_pos | exact hM_lt_W4 |].
    by rewrite hval_res' hval_res hc0i hc1i /cmi hcm_eq; exact hd'_bd.
  split; [split; [move=> idx [hi0 hi4]; rewrite !get_setE //; smt() | rewrite !get_setE //; exact htop] |].
  split; [by rewrite hval_res hc0i hc1i /cmi hcm_eq; exact hd'_bd |].
  by rewrite hval_res hc0i hc1i /cmi hcm_eq; exact hd'_mod.
qed.

lemma pub_sg62_lin3_mod_call
  (M M_inv62 : int) (smod_in d_arr e_arr : W64.t Array5.t) (c0w c1w cmw : W64.t) :
  hoare [ P256_point_pub.M.sg62_lin3_mod :
    mod5_ok M M_inv62 smod_in /\
    wf5s d_arr /\ wf5s e_arr /\
    -2 * M < val5s_arr d_arr < M /\
    -2 * M < val5s_arr e_arr < M /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    -2 * B62 + 1 <= W64.to_sint cmw <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * M) %% B62 = 0 /\
    W64.to_sint cmw =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * M_inv62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62 /\
    sx = d_arr /\ sy = e_arr /\ smod = smod_in /\ c0 = c0w /\ c1 = c1w /\ cm = cmw ==>
    wf5s res /\
    -2 * M < val5s_arr res < M /\
    (B62 * val5s_arr res) %% M =
      (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) %% M
  ].
proof.
  case (mod5_ok M M_inv62 smod_in /\
        wf5s d_arr /\ wf5s e_arr /\
        -2 * M < val5s_arr d_arr < M /\
        -2 * M < val5s_arr e_arr < M /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
        -2 * B62 + 1 <= W64.to_sint cmw <= B62 /\
        (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * M) %% B62 = 0 /\
        W64.to_sint cmw =
          (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
          (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
          ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * M_inv62 +
           ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
            (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62) =>
    [[hmod [hwfd [hwfe [hd [he [hc01 [hcm_bd [hdiv0 hcm_eq]]]]]]]] | hbad].
  - by conseq (pub_sg62_lin3_mod_hoare M M_inv62 smod_in d_arr e_arr c0w c1w cmw
                 hmod hwfd hwfe hd he hc01 hcm_bd hdiv0 hcm_eq) => />.
  - by bypr => &m [#]; smt().
qed.

(* ============================================================================ *)
(* Part 4: Variable-Time sg62_divsteps_var                                      *)
(* ============================================================================ *)

lemma pub_sg62_divsteps_var_ll : islossless P256_point_pub.M.sg62_divsteps_var.
proof.
  proc; wp.
  while true (W64.to_uint rem).
  - move=> z.
    conseq (: true ==> true)
           (: (W64.of_int 0 \ult rem) /\ W64.to_uint rem = z ==> W64.to_uint rem < z) => //;
      last by islossless.
    seq 1 : (0 < W64.to_uint rem /\ W64.to_uint rem = z /\
             (g = W64.zero => tz = rem) /\ tz \ule rem).
    + if; wp; skip => &hr [[hcond hz] hg0] /=.
      * by rewrite !W64.uleE; smt(W64.ultE W64.to_uint0 W64.of_uintK).
      * case (rem{hr} \ult (TZCNT_64 g{hr}).`6) => hcmp /=;
          move: hcond hcmp; rewrite !W64.uleE !W64.ultE W64.to_uint0 /=; smt().
    seq 1 : (W64.to_uint rem < z \/ (W64.to_uint rem = z /\ 0 < W64.to_uint rem)).
    + if; wp; skip => &hr [[hpos [hz [hg0 hule]]] htz] /=.
      * have htz_pos : 0 < W64.to_uint tz{hr} by move: htz; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
        rewrite W64.to_uintB //; left; smt().
      * right; smt().
    + if; wp; skip => &hr [hcase hult] /=.
      * have hr_pos : 0 < W64.to_uint rem{hr} by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
        rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1; smt()].
      * have hr0 : W64.to_uint rem{hr} = 0 by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt(to_uint_bound).
        smt().
  - by wp; skip => />; smt(W64.ultE W64.to_uint0 to_uint_bound).
qed.

lemma pub_sg62_divsteps_var_hoare (z_i f_i g_i : int) :
  f_i %% 2 <> 0 => `|z_i| <= 1000 =>
  hoare [ P256_point_pub.M.sg62_divsteps_var :
    W64.to_sint zeta_0 = z_i /\
    W64.to_uint f0 %% B62 = f_i %% B62 /\
    W64.to_uint g0 %% B62 = g_i %% B62 ==>
    let ms = divstep_mat_n 62 z_i f_i g_i 1 in
    W64.to_sint res.`1 = ms.`1 /\
    W64.to_sint res.`2 = ms.`4 /\
    W64.to_sint res.`3 = ms.`5 /\
    W64.to_sint res.`4 = ms.`6 /\
    W64.to_sint res.`5 = ms.`7 /\
    `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
    `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62
  ].
proof.
  move=> hfodd hz_bd.
  proc; wp.
  while (
    0 <= W64.to_uint rem <= 62 /\
    let k = 62 - W64.to_uint rem in
    let ms = divstep_mat_n k z_i f_i g_i 1 in
    ms.`2 %% 2 <> 0 /\
    `|ms.`1| <= `|z_i| + k /\
    `|ms.`4| + `|ms.`5| <= exp 2 k /\
    `|ms.`6| + `|ms.`7| <= exp 2 k /\
    W64.to_sint zeta_0 = ms.`1 /\
    W64.to_uint f %% exp 2 (W64.to_uint rem) = ms.`2 %% exp 2 (W64.to_uint rem) /\
    W64.to_uint g %% exp 2 (W64.to_uint rem) = ms.`3 %% exp 2 (W64.to_uint rem) /\
    W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
    W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7
  ).
  - seq 1 : (
      0 < W64.to_uint rem <= 62 /\
      (let k = 62 - W64.to_uint rem in
       let ms = divstep_mat_n k z_i f_i g_i 1 in
       ms.`2 %% 2 <> 0 /\
       `|ms.`1| <= `|z_i| + k /\
       `|ms.`4| + `|ms.`5| <= exp 2 k /\
       `|ms.`6| + `|ms.`7| <= exp 2 k /\
       W64.to_sint zeta_0 = ms.`1 /\
       W64.to_uint f %% exp 2 (W64.to_uint rem) = ms.`2 %% exp 2 (W64.to_uint rem) /\
       W64.to_uint g %% exp 2 (W64.to_uint rem) = ms.`3 %% exp 2 (W64.to_uint rem) /\
       W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
       W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7) /\
      W64.to_uint tz =
        if g = W64.zero then W64.to_uint rem
        else min (W64.to_uint (TZCNT_64 g).`6) (W64.to_uint rem)
    ).
    + if; wp; skip => &hr [[[hrem hbody] hcond] hg0] /=.
      * have hrem_pos : 0 < W64.to_uint rem{hr} by move: hcond; rewrite W64.ultE W64.to_uint0.
        have hrem_bd : 0 < W64.to_uint rem{hr} <= 62 by clear hbody; smt().
        by split; [exact hrem_bd | split; [exact hbody | rewrite hg0 //]].
      * have hrem_pos : 0 < W64.to_uint rem{hr} by move: hcond; rewrite W64.ultE W64.to_uint0.
        have hrem_bd : 0 < W64.to_uint rem{hr} <= 62 by clear hbody; smt().
        case (rem{hr} \ult (TZCNT_64 g{hr}).`6) => hcmp /=;
          (split; [exact hrem_bd | split; [exact hbody | rewrite hg0 /=; clear hbody; move: hcmp; rewrite W64.ultE; smt()]]).
    seq 1 : (
      0 <= W64.to_uint rem <= 62 /\
      (let k = 62 - W64.to_uint rem in
       let ms = divstep_mat_n k z_i f_i g_i 1 in
       ms.`2 %% 2 <> 0 /\
       (0 < W64.to_uint rem => ms.`3 %% 2 <> 0) /\
       `|ms.`1| <= `|z_i| + k /\
       `|ms.`4| + `|ms.`5| <= exp 2 k /\
       `|ms.`6| + `|ms.`7| <= exp 2 k /\
       W64.to_sint zeta_0 = ms.`1 /\
       W64.to_uint f %% exp 2 (W64.to_uint rem) = ms.`2 %% exp 2 (W64.to_uint rem) /\
       W64.to_uint g %% exp 2 (W64.to_uint rem) = ms.`3 %% exp 2 (W64.to_uint rem) /\
       W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
       W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7)
    ).
    + if; wp; skip => &hr [[hrem [[hmfodd [hmz [hmuv [hmqr [hz [hf [hg [hu [hv [hq hr]]]]]]]]]] htz]] htz_pos] /=.
      * pose rem0 := W64.to_uint rem{hr}.
        pose k0 := 62 - rem0.
        pose ms0 := divstep_mat_n k0 z_i f_i g_i 1.
        have htz_cl := tzcnt64_clamped_spec g{hr} rem0 ms0.`3 _ hg; first by smt().
        move: htz_cl => /=.
        rewrite -htz.
        pose z0 := W64.to_uint tz{hr}.
        move=> [[hz0 hzi] [hg_dvd [hz_odd hg_shr]]].
        have h2z_pos : 0 < exp 2 z0 by smt(pow2_ge1).
        have hzw_eq : tz{hr} = W64.of_int z0 by rewrite /z0 W64.to_uintK.
        have hrem_new : W64.to_uint (rem{hr} - tz{hr}) = rem0 - z0
          by rewrite W64.to_uintB ?W64.uleE; smt().
        have hk_new : 62 - (rem0 - z0) = k0 + z0 by rewrite /k0; ring.
        have hskip := divstep_mat_n_skip_zeros_iter z0 k0 z_i f_i g_i _ hz0 hfodd hg_dvd; first by rewrite /k0; smt().
        move: hskip => /=; rewrite -/(ms0) => hskip.
        have hpow_u : exp 2 (k0 + z0) = exp 2 k0 * exp 2 z0 by rewrite exprD_nneg; smt().
        have hpow62 : exp 2 (k0 + z0) <= B62 by rewrite B62_exp; apply pow2_mono; smt().
        have htz_s : W64.to_sint tz{hr} = z0
          by apply w64_to_sint_uint_small; rewrite W_half_eq_2_B62 /B62; smt().
        have hz_new : W64.to_sint (zeta_0{hr} - tz{hr}) = ms0.`1 - z0.
        - apply (w64_sint_B zeta_0{hr} tz{hr} ms0.`1 z0 hz htz_s).
          rewrite W_half_eq_2_B62 /B62; smt().
        have hu_new : W64.to_sint (u{hr} `<<` (truncateu8 tz{hr} `&` W8.of_int 63)) = ms0.`4 * exp 2 z0.
        - rewrite hzw_eq -hu; apply w64_shl_sint; [smt() |].
          have h1 : `|W64.to_sint u{hr} * exp 2 z0| <= exp 2 (k0 + z0)
            by rewrite hu normrM (ger0_norm (exp 2 z0)) 1:/# hpow_u; apply ler_wpmul2r; smt().
          rewrite W_half_eq_2_B62; smt(B62_pos).
        have hv_new : W64.to_sint (v{hr} `<<` (truncateu8 tz{hr} `&` W8.of_int 63)) = ms0.`5 * exp 2 z0.
        - rewrite hzw_eq -hv; apply w64_shl_sint; [smt() |].
          have h1 : `|W64.to_sint v{hr} * exp 2 z0| <= exp 2 (k0 + z0)
            by rewrite hv normrM (ger0_norm (exp 2 z0)) 1:/# hpow_u; apply ler_wpmul2r; smt().
          rewrite W_half_eq_2_B62; smt(B62_pos).
        have huv_new : `|ms0.`4 * exp 2 z0| + `|ms0.`5 * exp 2 z0| <= exp 2 (k0 + z0).
        - rewrite !normrM (ger0_norm (exp 2 z0)) 1:/# hpow_u.
          have -> : `|ms0.`4| * exp 2 z0 + `|ms0.`5| * exp 2 z0 = (`|ms0.`4| + `|ms0.`5|) * exp 2 z0 by ring.
          by apply ler_wpmul2r; smt().
        have hqr_new : `|ms0.`6| + `|ms0.`7| <= exp 2 (k0 + z0)
          by have h2 := pow2_mono k0 (k0 + z0) _; [smt() | smt()].
        rewrite hrem_new hk_new hskip /=.
        split; [clear hskip; smt() |].
        split; [exact hmfodd |].
        split; [move=> hrp; apply hz_odd; smt() |].
        split; [clear hskip; smt() |].
        split; [exact huv_new |].
        split; [exact hqr_new |].
        split; [exact hz_new |].
        split; [by apply (mod_pow2_shrink (W64.to_uint f{hr}) ms0.`2 (rem0 - z0) rem0 _ hf); smt() |].
        split; [by rewrite hzw_eq; exact hg_shr |].
        by rewrite hu_new hv_new hq hr.
      * pose rem0 := W64.to_uint rem{hr}.
        pose k0 := 62 - rem0.
        pose ms0 := divstep_mat_n k0 z_i f_i g_i 1.
        have htz_cl := tzcnt64_clamped_spec g{hr} rem0 ms0.`3 _ hg; first by smt().
        move: htz_cl => /=.
        rewrite -htz.
        have htz0 : W64.to_uint tz{hr} = 0 by move: htz_pos; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt(to_uint_bound).
        rewrite htz0 expr0 divz1 /=.
        move=> [_ [_ [hz_odd _]]].
        split; [smt() |].
        split; [exact hmfodd |].
        split; [move=> _; apply hz_odd; smt() |].
        by rewrite hmz hmuv hmqr hz hf hg hu hv hq hr.
    + if; last first.
      * wp; skip => &hr [[hrem_bd [hmfodd [_ hrest]]] hle] /=.
        by split; [exact hrem_bd | split; [exact hmfodd | exact hrest]].
      * if; wp; skip => &hr [[[hrem_bd hbody] hcond] hslt] /=; move: hbody => [hmfodd [hmgodd_imp [hmz [hmuv [hmqr [hz [hf [hg [hu [hv [hq hr]]]]]]]]]]].
        -- pose rem0 := W64.to_uint rem{hr}.
           pose k0 := 62 - rem0.
           pose ms0 := divstep_mat_n k0 z_i f_i g_i 1.
           have hrem_pos : 1 <= rem0 <= 62 by move: hcond; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt().
           have hk_bd : 0 <= k0 <= 61 by rewrite /k0; smt().
           have hmgodd : ms0.`3 %% 2 <> 0 by apply hmgodd_imp; smt().
           have hslt' : ms0.`1 < 0 by move: hslt; rewrite W64.sltE w64_to_sint_zero hz.
           have hk0_ge0 : 0 <= k0 by clear - hk_bd; smt().
           have hms_sp := divstep_mat_n_spec k0 z_i f_i g_i 1 hk0_ge0 _ hfodd; first by [].
           move: hms_sp => /=; rewrite -/(ms0); move=> [hms_dv [hms_l1 [hms_l2 _]]].
           have hsc_pos : 0 <= exp 2 k0 by smt(pow2_ge0).
           have hst_sp := divstep_mat_step_spec ms0.`1 ms0.`2 ms0.`3 f_i g_i ms0.`4 ms0.`5 ms0.`6 ms0.`7 (exp 2 k0) hsc_pos hmfodd hms_l1 hms_l2 hmuv hmqr.
           move: hst_sp => /=; move=> [hds_dv [hds_l1 [hds_l2 [hds_b1 hds_b2]]]].
           pose ds := divstep_mat_step ms0.`1 ms0.`2 ms0.`3 ms0.`4 ms0.`5 ms0.`6 ms0.`7.
           have hmat_succ : divstep_mat_n (k0 + 1) z_i f_i g_i 1 = ds
             by rewrite /ds /ms0 /divstep_mat_n iterS 1:/# -/(divstep_mat_n k0 z_i f_i g_i 1) /=.
           have hrem_dec : W64.to_uint (rem{hr} - W64.one) = rem0 - 1
             by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
           have hk_succ : 62 - (rem0 - 1) = k0 + 1 by rewrite /k0; ring.
           have hexp_succ : 2 * exp 2 k0 = exp 2 (k0 + 1) by rewrite exprS 1:/#.
           have hexp_le62 : exp 2 (k0 + 1) <= B62 by rewrite B62_exp; apply pow2_mono; smt().
           have hmg_f : (ms0.`3 %% 2 = 0) = false by smt().
           have hz_f : (0 <= ms0.`1) = false by smt().
           have hds_step : ds = (- ms0.`1 - 2, ms0.`3, (ms0.`3 - ms0.`2) %/ 2, 2 * ms0.`6, 2 * ms0.`7, ms0.`6 - ms0.`4, ms0.`7 - ms0.`5)
             by rewrite /ds /divstep_mat_step hmg_f hz_f /=.
           have hf_succ : ds.`2 %% 2 <> 0 by rewrite hds_step /=; exact hmgodd.
           have hz_succ_bd : `|ds.`1| <= `|z_i| + (k0 + 1) by rewrite hds_step /=; smt().
           have hzeta_w : W64.to_sint ((- zeta_0{hr}) - W64.of_int 2) = - ms0.`1 - 2
             by apply w64_neg_sub2_sint; [exact hz | rewrite /B62; smt()].
           have hremW : exp 2 rem0 %| W by apply pow2_dvd_W; smt().
           have hm_f_sub : exp 2 (rem0 - 1) %| exp 2 rem0
             by rewrite (pow2_succ_even rem0 _); [smt() | apply dvdz_mull; exact dvdzz].
           have hg_w : W64.to_uint ((g{hr} - f{hr}) `>>` W8.one) %% exp 2 (rem0 - 1) = ((ms0.`3 - ms0.`2) %/ 2) %% exp 2 (rem0 - 1).
           ++ apply (shr1_mod_pow2 (g{hr} - f{hr}) ((ms0.`3 - ms0.`2) %/ 2) rem0); [smt() |].
              rewrite W64.to_uintD W64.to_uintN ?W64_mod (modz_dvd _ W _ hremW) -(modzDmr _ _ (exp 2 rem0)) (modz_dvd _ W _ hremW) modzDmr.
              have h2gm : 2 * ((ms0.`3 - ms0.`2) %/ 2) = ms0.`3 - ms0.`2 by apply div2_exact; smt().
              have -> : (W64.to_uint g{hr} - W64.to_uint f{hr}) %% exp 2 rem0 = (ms0.`3 - ms0.`2) %% exp 2 rem0.
              + rewrite -(modzDml (W64.to_uint g{hr}) (- W64.to_uint f{hr}) (exp 2 rem0)) hg modzDml.
                by rewrite -(modzDmr ms0.`3 (- W64.to_uint f{hr}) (exp 2 rem0))
                           -(modzNm (W64.to_uint f{hr}) (exp 2 rem0)) hf modzNm modzDmr.
              by rewrite h2gm.
           have hf_w : W64.to_uint g{hr} %% exp 2 (rem0 - 1) = ms0.`3 %% exp 2 (rem0 - 1)
             by rewrite -(modz_dvd _ (exp 2 rem0) (exp 2 (rem0 - 1)) hm_f_sub) hg modz_dvd.
           have hq_shl : W64.to_sint (q{hr} `<<` W8.one) = 2 * ms0.`6
             by apply (w64_shl1_sint q{hr} ms0.`6 hq); rewrite W_half_eq_2_B62; smt().
           have hr_shl : W64.to_sint (r{hr} `<<` W8.one) = 2 * ms0.`7
             by apply (w64_shl1_sint r{hr} ms0.`7 hr); rewrite W_half_eq_2_B62; smt().
           have hqu_w : W64.to_sint (q{hr} - u{hr}) = ms0.`6 - ms0.`4
             by apply (w64_sint_B q{hr} u{hr} ms0.`6 ms0.`4 hq hu); rewrite W_half_eq_2_B62; smt().
           have hrv_w : W64.to_sint (r{hr} - v{hr}) = ms0.`7 - ms0.`5
             by apply (w64_sint_B r{hr} v{hr} ms0.`7 ms0.`5 hr hv); rewrite W_half_eq_2_B62; smt().
           rewrite hrem_dec hk_succ hmat_succ.
           split; [smt() |].
           split; [exact hf_succ |].
           split; [exact hz_succ_bd |].
           split; [rewrite -hexp_succ; exact hds_b1 |].
           split; [rewrite -hexp_succ; exact hds_b2 |].
           by rewrite hds_step hzeta_w hf_w hg_w hq_shl hr_shl hqu_w hrv_w.
        -- pose rem0 := W64.to_uint rem{hr}.
           pose k0 := 62 - rem0.
           pose ms0 := divstep_mat_n k0 z_i f_i g_i 1.
           have hrem_pos : 1 <= rem0 <= 62 by move: hcond; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=; smt().
           have hk_bd : 0 <= k0 <= 61 by rewrite /k0; smt().
           have hmgodd : ms0.`3 %% 2 <> 0 by apply hmgodd_imp; smt().
           have hslt' : 0 <= ms0.`1 by move: hslt; rewrite W64.sltE w64_to_sint_zero hz; smt().
           have hk0_ge0 : 0 <= k0 by clear - hk_bd; smt().
           have hms_sp := divstep_mat_n_spec k0 z_i f_i g_i 1 hk0_ge0 _ hfodd; first by [].
           move: hms_sp => /=; rewrite -/(ms0); move=> [hms_dv [hms_l1 [hms_l2 _]]].
           have hsc_pos : 0 <= exp 2 k0 by smt(pow2_ge0).
           have hst_sp := divstep_mat_step_spec ms0.`1 ms0.`2 ms0.`3 f_i g_i ms0.`4 ms0.`5 ms0.`6 ms0.`7 (exp 2 k0) hsc_pos hmfodd hms_l1 hms_l2 hmuv hmqr.
           move: hst_sp => /=; move=> [hds_dv [hds_l1 [hds_l2 [hds_b1 hds_b2]]]].
           pose ds := divstep_mat_step ms0.`1 ms0.`2 ms0.`3 ms0.`4 ms0.`5 ms0.`6 ms0.`7.
           have hmat_succ : divstep_mat_n (k0 + 1) z_i f_i g_i 1 = ds
             by rewrite /ds /ms0 /divstep_mat_n iterS 1:/# -/(divstep_mat_n k0 z_i f_i g_i 1) /=.
           have hrem_dec : W64.to_uint (rem{hr} - W64.one) = rem0 - 1
             by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
           have hk_succ : 62 - (rem0 - 1) = k0 + 1 by rewrite /k0; ring.
           have hexp_succ : 2 * exp 2 k0 = exp 2 (k0 + 1) by rewrite exprS 1:/#.
           have hexp_le62 : exp 2 (k0 + 1) <= B62 by rewrite B62_exp; apply pow2_mono; smt().
           have hmg_f : (ms0.`3 %% 2 = 0) = false by smt().
           have hds_step : ds = (ms0.`1 - 1, ms0.`2, (ms0.`3 + ms0.`2) %/ 2, 2 * ms0.`4, 2 * ms0.`5, ms0.`6 + ms0.`4, ms0.`7 + ms0.`5)
             by rewrite /ds /divstep_mat_step hmg_f hslt' /=.
           have hf_succ : ds.`2 %% 2 <> 0 by rewrite hds_step /=; exact hmfodd.
           have hz_succ_bd : `|ds.`1| <= `|z_i| + (k0 + 1) by rewrite hds_step /=; smt().
           have h1_s : W64.to_sint W64.one = 1 by rewrite W64.to_sintE W64.to_uint1 /W64.smod /=.
           have hzeta_w : W64.to_sint (zeta_0{hr} - W64.one) = ms0.`1 - 1
             by apply (w64_sint_B zeta_0{hr} W64.one ms0.`1 1 hz h1_s); rewrite W_half_eq_2_B62 /B62; smt().
           have hremW : exp 2 rem0 %| W by apply pow2_dvd_W; smt().
           have hm_f_sub : exp 2 (rem0 - 1) %| exp 2 rem0
             by rewrite (pow2_succ_even rem0 _); [smt() | apply dvdz_mull; exact dvdzz].
           have hf_w : W64.to_uint f{hr} %% exp 2 (rem0 - 1) = ms0.`2 %% exp 2 (rem0 - 1)
             by rewrite -(modz_dvd _ (exp 2 rem0) (exp 2 (rem0 - 1)) hm_f_sub) hf modz_dvd.
           have hg_w : W64.to_uint ((g{hr} + f{hr}) `>>` W8.one) %% exp 2 (rem0 - 1) = ((ms0.`3 + ms0.`2) %/ 2) %% exp 2 (rem0 - 1).
           ++ apply (shr1_mod_pow2 (g{hr} + f{hr}) ((ms0.`3 + ms0.`2) %/ 2) rem0); [smt() |].
              rewrite W64.to_uintD ?W64_mod (modz_dvd _ W _ hremW).
              have h2gp : 2 * ((ms0.`3 + ms0.`2) %/ 2) = ms0.`3 + ms0.`2 by apply div2_exact; smt().
              have -> : (W64.to_uint g{hr} + W64.to_uint f{hr}) %% exp 2 rem0 = (ms0.`3 + ms0.`2) %% exp 2 rem0.
              + rewrite -(modzDml (W64.to_uint g{hr}) (W64.to_uint f{hr}) (exp 2 rem0)) hg modzDml.
                by rewrite -(modzDmr ms0.`3 (W64.to_uint f{hr}) (exp 2 rem0)) hf modzDmr.
              by rewrite h2gp.
           have hu_shl : W64.to_sint (u{hr} `<<` W8.one) = 2 * ms0.`4
             by apply (w64_shl1_sint u{hr} ms0.`4 hu); rewrite W_half_eq_2_B62; smt().
           have hv_shl : W64.to_sint (v{hr} `<<` W8.one) = 2 * ms0.`5
             by apply (w64_shl1_sint v{hr} ms0.`5 hv); rewrite W_half_eq_2_B62; smt().
           have hqu_w : W64.to_sint (q{hr} + u{hr}) = ms0.`6 + ms0.`4
             by apply (w64_sint_D q{hr} u{hr} ms0.`6 ms0.`4 hq hu); rewrite W_half_eq_2_B62; smt().
           have hrv_w : W64.to_sint (r{hr} + v{hr}) = ms0.`7 + ms0.`5
             by apply (w64_sint_D r{hr} v{hr} ms0.`7 ms0.`5 hr hv); rewrite W_half_eq_2_B62; smt().
           rewrite hrem_dec hk_succ hmat_succ.
           split; [smt() |].
           split; [exact hf_succ |].
           split; [exact hz_succ_bd |].
           split; [rewrite -hexp_succ; exact hds_b1 |].
           split; [rewrite -hexp_succ; exact hds_b2 |].
           by rewrite hds_step hzeta_w hf_w hg_w hu_shl hv_shl hqu_w hrv_w.
  wp; skip => &hr [hz [hf hg]] /=.
  have h62u : W64.to_uint (W64.of_int 62) = 62 by rewrite W64.of_uintK ?W64_mod /W /=.
  have hu0 : W64.to_sint W64.one = 1 by rewrite W64.to_sintE W64.to_uint1 /W64.smod /=.
  have hv0 : W64.to_sint W64.zero = 0 by exact w64_to_sint_zero.
  rewrite ?h62u -?B62_exp.
  split.
  - by rewrite /divstep_mat_n iter0 //= hz hf hg hu0 hv0; smt().
  move=> f1 g1 q0 r0 rem0 u0 v0 zeta1 hcond [hrem0 [hmf [hmz [hmuv [hmqr [hz1 [hf1 [hg1 [hu1 [hv1 [hq1 hr1]]]]]]]]]]].
  have hrem_z : W64.to_uint rem0 = 0 by move: hcond; rewrite W64.ultE W64.to_uint0; smt(to_uint_bound).
  have hk62 : 62 - W64.to_uint rem0 = 62 by rewrite hrem_z.
  move: hmuv hmqr hz1 hu1 hv1 hq1 hr1; rewrite hk62 -B62_exp => hmuv' hmqr' -> -> -> -> -> /=.
  by split; [exact hmuv' | exact hmqr'].
qed.

lemma pub_sg62_divsteps_var_call (z_i f_i g_i : int) :
  hoare [ P256_point_pub.M.sg62_divsteps_var :
    f_i %% 2 <> 0 /\ `|z_i| <= 1000 /\
    W64.to_sint zeta_0 = z_i /\
    W64.to_uint f0 %% B62 = f_i %% B62 /\
    W64.to_uint g0 %% B62 = g_i %% B62 ==>
    let ms = divstep_mat_n 62 z_i f_i g_i 1 in
    W64.to_sint res.`1 = ms.`1 /\
    W64.to_sint res.`2 = ms.`4 /\
    W64.to_sint res.`3 = ms.`5 /\
    W64.to_sint res.`4 = ms.`6 /\
    W64.to_sint res.`5 = ms.`7 /\
    `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
    `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62
  ].
proof.
  case (f_i %% 2 <> 0 /\ `|z_i| <= 1000) => [[hfodd hz] | hbad].
  - by conseq (pub_sg62_divsteps_var_hoare z_i f_i g_i hfodd hz) => />.
  - by bypr => &m [#]; smt().
qed.

lemma pub_sg62_divsteps_var_spec (z_i f_i g_i : int) :
  f_i %% 2 <> 0 => `|z_i| <= 1000 =>
  phoare [ P256_point_pub.M.sg62_divsteps_var :
    W64.to_sint zeta_0 = z_i /\
    W64.to_uint f0 %% B62 = f_i %% B62 /\
    W64.to_uint g0 %% B62 = g_i %% B62 ==>
    let ms = divstep_mat_n 62 z_i f_i g_i 1 in
    W64.to_sint res.`1 = ms.`1 /\
    W64.to_sint res.`2 = ms.`4 /\
    W64.to_sint res.`3 = ms.`5 /\
    W64.to_sint res.`4 = ms.`6 /\
    W64.to_sint res.`5 = ms.`7 /\
    `|W64.to_sint res.`2| + `|W64.to_sint res.`3| <= B62 /\
    `|W64.to_sint res.`4| + `|W64.to_sint res.`5| <= B62
  ] = 1%r.
proof.
  move=> hfodd hz.
  conseq (: true ==> true) (pub_sg62_divsteps_var_hoare z_i f_i g_i hfodd hz) => //.
  exact pub_sg62_divsteps_var_ll.
qed.

(* ============================================================================ *)
(* Part 5: Parametric safegcd62_modinv_pub and Fp / Fn Specializations          *)
(* ============================================================================ *)

lemma pub_safegcd62_modinv_pub_ll : islossless P256_point_pub.M.safegcd62_modinv_pub.
proof.
  proc.
  seq 33 : true 1%r 1%r 0%r _ (true) => //; first by islossless.
  if; first by islossless.
  wp.
  while (s_batch = batch) (W64.to_uint batch).
  - move=> z.
    conseq (: true ==> true)
           (: (s_batch = batch /\ (W64.of_int 0 \ult batch)) /\ W64.to_uint batch = z ==>
              s_batch = batch /\ W64.to_uint batch < z) => //.
    + seq 35 : (s_batch = batch /\ W64.to_uint batch = z /\ 0 < W64.to_uint batch).
      * wp; call (: true ==> true); [by conseq pub_sg62_lin3_mod_ll |].
        wp; call (: true ==> true); [by conseq pub_sg62_calc_m_ll |].
        wp; call (: true ==> true); [by conseq pub_sg62_lin2_ll |].
        wp; call (: true ==> true); [by conseq pub_sg62_lin2_ll |].
        wp; call (: true ==> true); [by conseq pub_sg62_divsteps_var_ll |].
        wp; skip => &hr [[hsb hult] hz] /=.
        have hpos : 0 < W64.to_uint batch{hr}
          by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
        by split; [exact hsb | split; [exact hz | exact hpos]].
      * if.
        -- wp; skip => &hr [[hsb [hz hpos]] _] /=.
           by rewrite ?W64.to_uint0 ?W64.of_uintK /=; smt().
        -- wp; call (: true ==> true); [by conseq pub_sg62_lin3_mod_ll |].
           wp; call (: true ==> true); [by conseq pub_sg62_calc_m_ll |].
           wp; skip => &hr [[hsb [hz hpos]] _] /=.
           have hdec : W64.to_uint (s_batch{hr} - W64.one) = W64.to_uint s_batch{hr} - 1
             by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
           by rewrite hdec hsb hz; smt().
    + seq 35 : true 1%r 1%r 0%r _ (true) => //.
      * by wp; call pub_sg62_lin3_mod_ll; wp; call pub_sg62_calc_m_ll;
           wp; call pub_sg62_lin2_ll; wp; call pub_sg62_lin2_ll;
           wp; call pub_sg62_divsteps_var_ll; wp.
      * by if; [wp | wp; call pub_sg62_lin3_mod_ll; wp; call pub_sg62_calc_m_ll; wp].
  - by wp; skip => />; smt(W64.ultE W64.to_uint0 to_uint_bound).
qed.

lemma pub_safegcd62_modinv_pub_hoare
  (M M_inv62 : int) (out0 sx_in : W64.t Array4.t) (pmod_in : W64.t Array5.t) :
  mod5_ok M M_inv62 pmod_in =>
  val4_arr sx_in < M =>
  hoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = pmod_in /\ m_inv62 = W64.of_int M_inv62 ==>
    0 <= val4_arr res < M /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% M = 1)
  ].
proof.
  move=> hmod ha_lt.
  have [hM_prime [hM_pos [hM_le [hM_odd [hinv_bd [hinv_eq [hm0_lt [hm1_lt [hm2_lt [hm3_lt [hm4_bd hM_val]]]]]]]]]]] := hmod.
  have hM_gt1 : 1 < M by exact (gt1_prime M hM_prime).
  have hM_lt_W4 : M < W4 by have := P_256_lt_W4; smt().
  have hW4_exp : W4 = exp 2 256
    by rewrite (_ : 256 = 64 * 4) // exprM pow2_64 (_ : 4 = 2 + 2) // exprD_nneg // expr2 /W4 /W2 /#.
  have [a_c ha_c] : exists x, x = val4_arr sx_in by exists (val4_arr sx_in).
  have [ha_ge0 ha_w4] := val4_arr_bounds sx_in.
  have ha_bnd : 0 <= a_c < M by rewrite ha_c; smt().
  have hwf_mod : wf5s pmod_in by split => [i [hi0 hi4] |]; smt().
  have hM_val5 : val5s pmod_in.[0] pmod_in.[1] pmod_in.[2] pmod_in.[3] pmod_in.[4] = M by exact hM_val.
  proc.
  seq 33 : (
    out_p = out0 /\ smod = pmod_in /\ sf = pmod_in /\
    s_inv62 = W64.of_int M_inv62 /\
    x0 = sx_in.[0] /\ x1 = sx_in.[1] /\ x2 = sx_in.[2] /\ x3 = sx_in.[3] /\
    g_nz = (((sx_in.[0] `|` sx_in.[1]) `|` sx_in.[2]) `|` sx_in.[3])
  ); first by wp; skip => &hr [-> [-> [-> ->]]] /=; split; apply array5_eq5; rewrite !get_setE //.
  if.
  - wp; skip => &hr [[-> [_ [_ [_ [_ [_ [_ [_ ->]]]]]]]] hgz] /=.
    have hzero : val4_arr out0.[0 <- W64.zero].[1 <- W64.zero].[2 <- W64.zero].[3 <- W64.zero] = 0
      by rewrite /val4_arr /val4 !Array4.get_setE //= !W64.to_uint0.
    have hx0 : val4_arr sx_in = 0 by rewrite -val4_zero_iff -or4_zero_iff; exact hgz.
    by rewrite hzero hx0 hM_pos.
  - (* g_nz <> 0 *)
    (* 44 stmts before while *)
    seq 44 : (
      out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
      a_c <> 0 /\ 0 < a_c < M /\
      s_batch = batch /\ W64.to_uint batch = 10 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      W64.to_sint s_zeta = -1 /\
      val5s_arr sf = M /\ val5s_arr sg = a_c /\
      val5s_arr sd = 0 /\ val5s_arr se = 1
    ).
    + wp; skip => &hr [[-> [-> [-> [-> [-> [-> [-> [-> ->]]]]]]]] hgnz] /=.
      have hac_nz : a_c <> 0.
      * by move: hgnz; rewrite or4_zero_iff val4_zero_iff -ha_c.
      have hup := unpack4to5_spec sx_in.[0] sx_in.[1] sx_in.[2] sx_in.[3].
      move: hup => /=; move=> [hg0 [hg1 [hg2 [hg3 [hg4 hgval]]]]].
      have hM62 : W64.of_int 4611686018427387903 = M62 by rewrite /M62 /M62_int.
      have hz_u : W64.to_uint W64.zero < B62 by rewrite W64.to_uint0 /B62.
      have h1_u : W64.to_uint W64.one < B62 by rewrite W64.to_uint1 /B62.
      have hm1_s : W64.to_sint (W64.of_int (-1)) = -1 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
      have hx_ac : val4 sx_in.[0] sx_in.[1] sx_in.[2] sx_in.[3] = a_c by rewrite ha_c /val4_arr.
      split; [exact hac_nz |].
      split; [smt() |].
      split; [exact hwf_mod |].
      split; [split => [i [hi0 hi4] |]; rewrite !get_setE // ?hM62; smt() |].
      split; [split => [i [hi0 hi4] |]; rewrite !get_setE // ?w64_to_sint_zero; smt() |].
      split; [split => [i [hi0 hi4] |]; rewrite !get_setE // ?w64_to_sint_zero; smt() |].
      split; [exact hm1_s |].
      split; [exact hM_val |].
      split; [by rewrite /val5s_arr !get_setE //= hM62 hgval hx_ac |].
      split; [by rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint0 w64_to_sint_zero |].
      by rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint1 !W64.to_uint0 w64_to_sint_zero.
    (* Batch loop: 1..10 variable-time batches until g = 0 *)
    seq 1 : (
      out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
      a_c <> 0 /\ 0 < a_c < M /\
      exists b, 1 <= b <= 10 /\
      let st = divstep_n (62 * b) (-1) M a_c in
      st.`3 = 0 /\ wf5s sf /\ wf5s sd /\
      val5s_arr sf = st.`2 /\
      -2 * M < val5s_arr sd < M /\
      (val5s_arr sd * a_c) %% M = st.`2 %% M
    ).
    + while (
        out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
        a_c <> 0 /\ 0 < a_c < M /\
        s_batch = batch /\ W64.to_uint batch <= 10 /\
        (0 < W64.to_uint batch =>
         let b = 10 - W64.to_uint batch in
         let st = divstep_n (62 * b) (-1) M a_c in
         wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
         W64.to_sint s_zeta = st.`1 /\
         val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
         -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
         (val5s_arr sd * a_c) %% M = st.`2 %% M /\
         (val5s_arr se * a_c) %% M = st.`3 %% M) /\
        (W64.to_uint batch = 0 =>
         exists b, 1 <= b <= 10 /\
         let st = divstep_n (62 * b) (-1) M a_c in
         st.`3 = 0 /\ wf5s sf /\ wf5s sd /\
         val5s_arr sf = st.`2 /\
         -2 * M < val5s_arr sd < M /\
         (val5s_arr sd * a_c) %% M = st.`2 %% M)
      ).
      * (* Wait: move into seq 4, seq 8, seq 3, seq 10, seq 1, seq 9, if *)
        seq 4 : (
          out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
          a_c <> 0 /\ 0 < a_c < M /\
          s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
          wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
          let b = 10 - W64.to_uint batch in
          let st = divstep_n (62 * b) (-1) M a_c in
          let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
          val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
          -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
          (val5s_arr sd * a_c) %% M = st.`2 %% M /\
          (val5s_arr se * a_c) %% M = st.`3 %% M /\
          W64.to_sint zeta_0 = ms.`1 /\
          W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
          W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7 /\
          `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
          `|W64.to_sint q| + `|W64.to_sint r| <= B62
        ).
        - exists* batch, s_zeta, sf, sg; elim* => b_w z0 f0 g0.
          pose b := 10 - W64.to_uint b_w.
          pose st := divstep_n (62 * b) (-1) M a_c.
          move=> b0.
          ecall (pub_sg62_divsteps_var_call st.`1 st.`2 st.`3).
          wp; skip => &hr [[<- [<- [<- <-]]] [[hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_le [hpos_br _]]]]]]]] hult]] /=.
          have hb_pos : 0 < W64.to_uint b_w by move: hult; rewrite W64.ultE ?W64.to_uint0 ?W64.of_uintK /=.
          have hb10 : 1 <= W64.to_uint b_w <= 10 by smt().
          have [hwff [hwfg [hwfd [hwfe [hz0 [hvf [hvg [hdb [heb [hdm hem]]]]]]]]]] := hpos_br hb_pos.
          have hb_bd : 0 <= b <= 9 by rewrite /b; clear -hb10; smt().
          have hf_odd : st.`2 %% 2 <> 0 by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) M a_c _ hM_odd); clear -hb_bd; smt().
          have hz_bd : `|st.`1| <= 1000 by have hz_n := divstep_n_z_bound (62 * b) (-1) M a_c _; [clear -hb_bd; smt() | move: hz_n; rewrite /st /b; clear -hb10; smt()].
          have hf0_B : W64.to_uint f0.[0] %% B62 = st.`2 %% B62
            by rewrite -(val5s_mod_B62 f0 hwff) hvf modz_mod.
          have hg0_B : W64.to_uint g0.[0] %% B62 = st.`3 %% B62
            by rewrite -(val5s_mod_B62 g0 hwfg) hvg modz_mod.
          rewrite hf_odd hz_bd hz0 hf0_B hg0_B /st /b /=.
          move=> res_dv [hr1 [hr2 [hr3 [hr4 [hr5 [huv hqr]]]]]].
          by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb10 hwff hwfg hwfd hwfe hvf hvg hdb heb hdm hem huv hqr hr1 hr2 hr3 hr4 hr5.
        - (* 8 stmts: s_zeta..snf <@ sg62_lin2 *)
          seq 8 : (
            out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
            a_c <> 0 /\ 0 < a_c < M /\
            s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
            wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\
            let b = 10 - W64.to_uint batch in
            let st = divstep_n (62 * b) (-1) M a_c in
            let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
            let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
            val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
            val5s_arr snf = st'.`2 /\
            -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
            (val5s_arr sd * a_c) %% M = st.`2 %% M /\
            (val5s_arr se * a_c) %% M = st.`3 %% M /\
            W64.to_sint s_zeta = st'.`1 /\
            s_u = u /\ s_v = v /\
            W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
            W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
            `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
            `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62
          ).
          + exists* batch, sf, sg, u, v; elim* => b_w f0 g0 u0 v0.
            pose b := 10 - W64.to_uint b_w.
            pose st' := divstep_n (62 * (b + 1)) (-1) M a_c.
            ecall (pub_sg62_lin2_call f0 g0 u0 v0 st'.`2).
            wp; skip => &hr [[<- [-> [-> [-> ->]]]] [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hvf [hvg [hdb [heb [hdm [hem [hz [hu [hv [hq [hr [huv hqr]]]]]]]]]]]]]]]]]]]]]]]] /=.
            pose st := divstep_n (62 * b) (-1) M a_c.
            pose ms := divstep_mat_n 62 st.`1 st.`2 st.`3 1.
            have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
              [done | done | by rewrite /st /b; apply (divstep_f_odd_n (62 * (10 - W64.to_uint b_w)) (-1) M a_c _ hM_odd); clear -hb_bd; smt() |].
            move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 _]].
            have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
              by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; rewrite /b; clear -hb_bd; smt().
            have hmax := divstep_n_max_bound (62 * (b + 1)) M (-1) M a_c _ _ _ _ hM_odd;
              [rewrite /b; clear -hb_bd; smt() | clear -hM_pos; smt() | clear -hM_pos; smt() | clear -hac_bd; smt() |].
            rewrite hwff hwfg huv /=.
            split.
            * have hms2_eq : ms.`2 = st'.`2 by rewrite -hst'_eq.
              rewrite /ms /st /b in hms_l1; rewrite /ms /st /b in hms2_eq.
              rewrite hu hv hvf hvg hms_l1 hms2_eq /B62; split; [done | rewrite /st'; clear -hmax hM_le; smt()].
            * move=> _ r_nf [hnfw hnfv].
              have hms1_eq : ms.`1 = st'.`1 by rewrite -hst'_eq.
              rewrite /ms /st /st' /b in hms1_eq.
              rewrite /st' /b in hnfv.
              by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwfd hwfe hnfw hvf hvg hnfv hdb heb hdm hem hz hms1_eq hqr hu hv hq hr.
          - (* 3 stmts: sng <@ sg62_lin2 *)
            seq 3 : (
              out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
              a_c <> 0 /\ 0 < a_c < M /\
              s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
              wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\
              let b = 10 - W64.to_uint batch in
              let st = divstep_n (62 * b) (-1) M a_c in
              let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
              let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
              val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
              val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
              -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
              (val5s_arr sd * a_c) %% M = st.`2 %% M /\
              (val5s_arr se * a_c) %% M = st.`3 %% M /\
              W64.to_sint s_zeta = st'.`1 /\
              s_u = u /\ s_v = v /\
              W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
              W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
              `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
              `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62
            ).
            + exists* batch, sf, sg, s_q, s_r; elim* => b_w f0 g0 q0 r0.
              pose b := 10 - W64.to_uint b_w.
              pose st' := divstep_n (62 * (b + 1)) (-1) M a_c.
              ecall (pub_sg62_lin2_call f0 g0 q0 r0 st'.`3).
              wp; skip => &hr [[<- [-> [-> [-> ->]]]] [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hvf [hvg [hnfv [hdb [heb [hdm [hem [hz [hsu [hsv [hu [hv [hq [hr [huv hqr]]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
              pose st := divstep_n (62 * b) (-1) M a_c.
              pose ms := divstep_mat_n 62 st.`1 st.`2 st.`3 1.
              have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
                [done | done | by rewrite /st /b; apply (divstep_f_odd_n (62 * (10 - W64.to_uint b_w)) (-1) M a_c _ hM_odd); clear -hb_bd; smt() |].
              move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [_ [hms_l2 _]]].
              have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
                by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; rewrite /b; clear -hb_bd; smt().
              have hmax := divstep_n_max_bound (62 * (b + 1)) M (-1) M a_c _ _ _ _ hM_odd;
                [rewrite /b; clear -hb_bd; smt() | clear -hM_pos; smt() | clear -hM_pos; smt() | clear -hac_bd; smt() |].
              rewrite hwff hwfg hqr /=.
              split.
              * have hms3_eq : ms.`3 = st'.`3 by rewrite -hst'_eq.
                rewrite /ms /st /b in hms_l2; rewrite /ms /st /b in hms3_eq.
                rewrite hq hr hvf hvg hms_l2 hms3_eq /B62; split; [done | rewrite /st'; clear -hmax hM_le; smt()].
              * move=> _ r_ng [hngw hngv].
                rewrite /st' /b in hngv.
                by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwfd hwfe hwnf hngw hvf hvg hnfv hngv hdb heb hdm hem hz huv hu hv hq hr hsu hsv.
            - (* 10 stmts: md <@ sg62_calc_m *)
              seq 10 : (
                out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
                a_c <> 0 /\ 0 < a_c < M /\
                s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
                wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\
                let b = 10 - W64.to_uint batch in
                let st = divstep_n (62 * b) (-1) M a_c in
                let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
                let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
                val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
                val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
                -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
                (val5s_arr sd * a_c) %% M = st.`2 %% M /\
                (val5s_arr se * a_c) %% M = st.`3 %% M /\
                W64.to_sint s_zeta = st'.`1 /\
                s_u = u /\ s_v = v /\
                W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
                W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
                `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
                `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
                -2 * B62 + 1 <= W64.to_sint md <= B62 /\
                (W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se + W64.to_sint md * M) %% B62 = 0 /\
                W64.to_sint md =
                  (if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
                  (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v -
                  ((W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se) * M_inv62 +
                   ((if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
                    (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v)) %% B62
              ).
              + exists* sd, se, s_u, s_v; elim* => d0 e0 u0 v0.
                ecall (pub_sg62_calc_m_call M M_inv62 pmod_in d0 e0 u0 v0).
                wp; skip => &hr [[-> [-> [-> ->]]] [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hwng [hvf [hvg [hnfv [hngv [hdb [heb [hdm [hem [hz [hsu [hsv [hu [hv [hq [hr [huv hqr]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
                split; [rewrite hinv hwfd hwfe huv /=; by split; [exact hmod | split; [exact hdb | exact heb]] |].
                move=> _ r_m [hrm1 [hrm2 hrm3]].
                by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwff hwfg hwfd hwfe hwnf hwng hvf hvg hnfv hngv hdb heb hdm hem hz huv hqr hrm1 hrm2 hrm3 hu hv hq hr.
              - (* 1 stmt: snd <@ sg62_lin3_mod *)
                seq 1 : (
                  out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
                  a_c <> 0 /\ 0 < a_c < M /\
                  s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
                  wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\ wf5s snd /\
                  let b = 10 - W64.to_uint batch in
                  let st = divstep_n (62 * b) (-1) M a_c in
                  let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
                  let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
                  val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
                  val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
                  -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
                  (val5s_arr sd * a_c) %% M = st.`2 %% M /\
                  (val5s_arr se * a_c) %% M = st.`3 %% M /\
                  W64.to_sint s_zeta = st'.`1 /\
                  W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
                  W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
                  `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
                  `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
                  -2 * M < val5s_arr snd < M /\
                  (val5s_arr snd * a_c) %% M = st'.`2 %% M
                ).
                + exists* batch, sd, se, u, v, md; elim* => b_w d0 e0 u0 v0 m0w.
                  ecall (pub_sg62_lin3_mod_call M M_inv62 pmod_in d0 e0 u0 v0 m0w).
                  skip => &hr [[<- [-> [-> [-> [-> ->]]]]] [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hwng [hvf [hvg [hnfv [hngv [hdb [heb [hdm [hem [hz [hsu [hsv [hu [hv [hq [hr [huv [hqr [hm_bd [hm_div hm_eq]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
                  pose b := 10 - W64.to_uint b_w.
                  pose st := divstep_n (62 * b) (-1) M a_c.
                  pose ms := divstep_mat_n 62 st.`1 st.`2 st.`3 1.
                  pose st' := divstep_n (62 * (b + 1)) (-1) M a_c.
                  have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
                    [done | done | by rewrite /st /b; apply (divstep_f_odd_n (62 * (10 - W64.to_uint b_w)) (-1) M a_c _ hM_odd); clear -hb_bd; smt() |].
                  move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 _]].
                  have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
                    by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; rewrite /b; clear -hb_bd; smt().
                  split; [rewrite hsmod hwfd hwfe /=; by split; [exact hmod | split; [exact hdb | split; [exact heb | split; [rewrite -hsu -hsv; exact huv | split; [exact hm_bd | split; [exact hm_div | exact hm_eq]]]]]] |].
                  move=> _ r_nd [hrw [hrbd hrmod]].
                  rewrite /st /b (_ : 11 - W64.to_uint b_w = 10 - W64.to_uint b_w + 1) 1:/# hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwff hwfg hwfd hwfe hwnf hwng hrw hvf hvg hnfv hngv hdb heb hdm hem hz huv hqr hu hv hq hr hrbd /=.
                  have hmod_B : (B62 * (val5s_arr r_nd * a_c)) %% M = (B62 * st'.`2) %% M.
                  * have -> : B62 * (val5s_arr r_nd * a_c) = (B62 * val5s_arr r_nd) * a_c by ring.
                    rewrite -modzMml hrmod modzMml.
                    have -> : (W64.to_sint u{hr} * val5s_arr sd{hr} + W64.to_sint v{hr} * val5s_arr se{hr}) * a_c
                            = W64.to_sint u{hr} * (val5s_arr sd{hr} * a_c) + W64.to_sint v{hr} * (val5s_arr se{hr} * a_c) by ring.
                    rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint u{hr})) -(modzMmr (W64.to_sint v{hr})) hdm hem modzMmr modzMmr modzDml modzDmr.
                    have hms2_eq : ms.`2 = st'.`2 by rewrite -hst'_eq.
                    rewrite /ms /st /b in hms_l1; rewrite /ms /st /b in hms2_eq.
                    by rewrite -hsu hu -hsv hv hms_l1 hms2_eq /B62; ring.
                  have hfin := cancel_B62_mod M (val5s_arr r_nd * a_c) st'.`2 hM_pos hM_odd hmod_B.
                  by move: hfin; rewrite /st' /b.
                - (* 9 stmts: g_nz <- or5 sng *)
                  seq 9 : (
                    out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
                    a_c <> 0 /\ 0 < a_c < M /\
                    s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
                    wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\ wf5s snd /\
                    let b = 10 - W64.to_uint batch in
                    let st = divstep_n (62 * b) (-1) M a_c in
                    let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
                    let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
                    val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
                    val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
                    -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
                    (val5s_arr sd * a_c) %% M = st.`2 %% M /\
                    (val5s_arr se * a_c) %% M = st.`3 %% M /\
                    W64.to_sint s_zeta = st'.`1 /\
                    W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
                    W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
                    `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
                    `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
                    -2 * M < val5s_arr snd < M /\
                    (val5s_arr snd * a_c) %% M = st'.`2 %% M /\
                    g_nz = ((((sng.[0] `|` sng.[1]) `|` sng.[2]) `|` sng.[3]) `|` sng.[4])
                  ); first by wp; skip => />.
                  if.
                  + (* Early exit: g_nz = 0 *)
                    wp; skip => &hr [[hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hwng [hwnd [hvf [hvg [hnfv [hngv [hdb [heb [hdm [hem [hz [hu [hv [hq [hr [huv [hqr [hndbd [hndm hgnz]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] hgz] /=.
                    pose b := 10 - W64.to_uint batch{hr}.
                    pose st' := divstep_n (62 * (b + 1)) (-1) M a_c.
                    have hsd_eq : sd{hr}.[0 <- snd{hr}.[0]].[1 <- snd{hr}.[1]].[2 <- snd{hr}.[2]].[3 <- snd{hr}.[3]].[4 <- snd{hr}.[4]] = snd{hr}
                      by apply array5_eq5; rewrite !get_setE //.
                    have hsf_eq : sf{hr}.[0 <- snf{hr}.[0]].[1 <- snf{hr}.[1]].[2 <- snf{hr}.[2]].[3 <- snf{hr}.[3]].[4 <- snf{hr}.[4]] = snf{hr}
                      by apply array5_eq5; rewrite !get_setE //.
                    have hst3_0 : st'.`3 = 0.
                    * rewrite -hngv -(wf5s_zero_iff sng{hr} hwng) -hgnz.
                      by exact hgz.
                    rewrite hout hsmod hinv hac_nz hac_bd hsd_eq hsf_eq /=.
                    exists (b + 1); split; [rewrite /b; clear -hb_bd; smt() |].
                    by rewrite /= hst3_0 hwnf hwnd hnfv hndbd hndm.
                  + (* Continue: compute me and sne, copy arrays, decrement batch *)
                    seq 10 : (
                      out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
                      a_c <> 0 /\ 0 < a_c < M /\
                      s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
                      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\ wf5s snd /\
                      let b = 10 - W64.to_uint batch in
                      let st = divstep_n (62 * b) (-1) M a_c in
                      let ms = divstep_mat_n 62 st.`1 st.`2 st.`3 1 in
                      let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
                      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
                      val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
                      -2 * M < val5s_arr sd < M /\ -2 * M < val5s_arr se < M /\
                      (val5s_arr sd * a_c) %% M = st.`2 %% M /\
                      (val5s_arr se * a_c) %% M = st.`3 %% M /\
                      W64.to_sint s_zeta = st'.`1 /\
                      s_q = q /\ s_r = r /\
                      W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
                      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
                      `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
                      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
                      -2 * M < val5s_arr snd < M /\
                      (val5s_arr snd * a_c) %% M = st'.`2 %% M /\
                      g_nz = ((((sng.[0] `|` sng.[1]) `|` sng.[2]) `|` sng.[3]) `|` sng.[4]) /\
                      g_nz <> W64.zero /\
                      -2 * B62 + 1 <= W64.to_sint me <= B62 /\
                      (W64.to_sint q * val5s_arr sd + W64.to_sint r * val5s_arr se + W64.to_sint me * M) %% B62 = 0 /\
                      W64.to_sint me =
                        (if val5s_arr sd < 0 then 1 else 0) * W64.to_sint q +
                        (if val5s_arr se < 0 then 1 else 0) * W64.to_sint r -
                        ((W64.to_sint q * val5s_arr sd + W64.to_sint r * val5s_arr se) * M_inv62 +
                         ((if val5s_arr sd < 0 then 1 else 0) * W64.to_sint q +
                          (if val5s_arr se < 0 then 1 else 0) * W64.to_sint r)) %% B62
                    ).
                    * exists* sd, se, s_q, s_r; elim* => d0 e0 q0 r0.
                      ecall (pub_sg62_calc_m_call M M_inv62 pmod_in d0 e0 q0 r0).
                      wp; skip => &hr [[-> [-> [-> ->]]] [[hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hwng [hwnd [hvf [hvg [hnfv [hngv [hdb [heb [hdm [hem [hz [hu [hv [hq [hr [huv [hqr [hndbd [hndm hgnz]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] hgnz_nz]] /=.
                      have hgnz_zero : g_nz{hr} <> W64.zero by exact hgnz_nz.
                      split; [rewrite hinv hwfd hwfe hqr /=; by split; [exact hmod | split; [exact hdb | exact heb]] |].
                      move=> _ r_m [hrm1 [hrm2 hrm3]].
                      by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwff hwfg hwfd hwfe hwnf hwng hwnd hvf hvg hnfv hngv hdb heb hdm hem hz huv hqr hrm1 hrm2 hrm3 hu hv hq hr hndbd hndm hgnz_zero hgnz.
                    * seq 1 : (
                        out_p = out0 /\ smod = pmod_in /\ s_inv62 = W64.of_int M_inv62 /\
                        a_c <> 0 /\ 0 < a_c < M /\
                        s_batch = batch /\ 1 <= W64.to_uint batch <= 10 /\
                        wf5s snf /\ wf5s sng /\ wf5s snd /\ wf5s sne /\
                        let b = 10 - W64.to_uint batch in
                        let st' = divstep_n (62 * (b + 1)) (-1) M a_c in
                        val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
                        W64.to_sint s_zeta = st'.`1 /\
                        -2 * M < val5s_arr snd < M /\ -2 * M < val5s_arr sne < M /\
                        (val5s_arr snd * a_c) %% M = st'.`2 %% M /\
                        (val5s_arr sne * a_c) %% M = st'.`3 %% M /\
                        ((((sng.[0] `|` sng.[1]) `|` sng.[2]) `|` sng.[3]) `|` sng.[4]) <> W64.zero
                      ).
                      - exists* batch, sd, se, q, r, me; elim* => b_w d0 e0 q0 r0 m0w.
                        ecall (pub_sg62_lin3_mod_call M M_inv62 pmod_in d0 e0 q0 r0 m0w).
                        skip => &hr [[<- [-> [-> [-> [-> ->]]]]] [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hwng [hwnd [hvf [hvg [hnfv [hngv [hdb [heb [hdm [hem [hz [hsq [hsr [hu [hv [hq [hr [huv [hqr [hndbd [hndm [hgnz [hgnz_nz [hm_bd [hm_div hm_eq]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
                        pose b := 10 - W64.to_uint b_w.
                        pose st := divstep_n (62 * b) (-1) M a_c.
                        pose ms := divstep_mat_n 62 st.`1 st.`2 st.`3 1.
                        pose st' := divstep_n (62 * (b + 1)) (-1) M a_c.
                        have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
                          [done | done | by rewrite /st /b; apply (divstep_f_odd_n (62 * (10 - W64.to_uint b_w)) (-1) M a_c _ hM_odd); clear -hb_bd; smt() |].
                        move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [_ [hms_l2 _]]].
                        have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
                          by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; rewrite /b; clear -hb_bd; smt().
                        split; [rewrite hsmod hwfd hwfe /=; by split; [exact hmod | split; [exact hdb | split; [exact heb | split; [rewrite -hsq -hsr; exact hqr | split; [exact hm_bd | split; [exact hm_div | exact hm_eq]]]]]] |].
                        move=> _ r_ne [hrw [hrbd hrmod]].
                        rewrite (_ : 11 - W64.to_uint b_w = 10 - W64.to_uint b_w + 1) 1:/# hout hsmod hinv hac_nz hac_bd hsbat hb_bd hwnf hwng hwnd hrw hnfv hngv hz hndbd hrbd hndm -hgnz hgnz_nz /=.
                        have hmod_B : (B62 * (val5s_arr r_ne * a_c)) %% M = (B62 * st'.`3) %% M.
                        * have -> : B62 * (val5s_arr r_ne * a_c) = (B62 * val5s_arr r_ne) * a_c by ring.
                          rewrite -modzMml hrmod modzMml.
                          have -> : (W64.to_sint q{hr} * val5s_arr sd{hr} + W64.to_sint r{hr} * val5s_arr se{hr}) * a_c
                                  = W64.to_sint q{hr} * (val5s_arr sd{hr} * a_c) + W64.to_sint r{hr} * (val5s_arr se{hr} * a_c) by ring.
                          rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint q{hr})) -(modzMmr (W64.to_sint r{hr})) hdm hem modzMmr modzMmr modzDml modzDmr.
                          have hms3_eq : ms.`3 = st'.`3 by rewrite -hst'_eq.
                          rewrite /ms /st /b in hms_l2; rewrite /ms /st /b in hms3_eq.
                          by rewrite -hsq hq -hsr hr hms_l2 hms3_eq /B62; ring.
                        have hfin := cancel_B62_mod M (val5s_arr r_ne * a_c) st'.`3 hM_pos hM_odd hmod_B.
                        by move: hfin; rewrite /st' /b.
                      - (* Copy snd->sd, sne->se, snf->sf, sng->sg and decrement batch *)
                        wp; skip => &hr [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb_bd [hwnf [hwng [hwnd [hwne [hnfv [hngv [hz [hndbd [hnebd [hndm [hnem hgnz_nz]]]]]]]]]]]]]]]]]] /=.
                        pose b := 10 - W64.to_uint batch{hr}.
                        have hnot1 : W64.to_uint batch{hr} = 1 => false.
                        * move=> hb1.
                          have hterm : (divstep_n 620 (-1) M a_c).`3 = 0
                            by apply (safegcd_620_terminates M a_c hM_pos _ hM_odd _);
                              [have := hM_lt_W4; rewrite hW4_exp; clear; smt() | clear -hac_bd; smt()].
                          by move: hgnz_nz; rewrite (wf5s_zero_iff sng{hr} hwng) hngv hb1 /= hterm.
                        have hb_ge2 : 2 <= W64.to_uint batch{hr} <= 10 by clear -hb_bd hnot1; smt().
                        have hdec : W64.to_uint (s_batch{hr} - W64.one) = W64.to_uint batch{hr} - 1
                          by rewrite hsbat W64.to_uintB; [rewrite W64.uleE W64.to_uint1; clear -hb_ge2; smt() | rewrite W64.to_uint1].
                        have hb_succ : 10 - W64.to_uint (s_batch{hr} - W64.one) = 10 - W64.to_uint batch{hr} + 1 by rewrite hdec; ring.
                        have hsd_eq : sd{hr}.[0 <- snd{hr}.[0]].[1 <- snd{hr}.[1]].[2 <- snd{hr}.[2]].[3 <- snd{hr}.[3]].[4 <- snd{hr}.[4]] = snd{hr}
                          by apply array5_eq5; rewrite !get_setE //.
                        have hse_eq : se{hr}.[0 <- sne{hr}.[0]].[1 <- sne{hr}.[1]].[2 <- sne{hr}.[2]].[3 <- sne{hr}.[3]].[4 <- sne{hr}.[4]] = sne{hr}
                          by apply array5_eq5; rewrite !get_setE //.
                        have hsf_eq : sf{hr}.[0 <- snf{hr}.[0]].[1 <- snf{hr}.[1]].[2 <- snf{hr}.[2]].[3 <- snf{hr}.[3]].[4 <- snf{hr}.[4]] = snf{hr}
                          by apply array5_eq5; rewrite !get_setE //.
                        have hsg_eq : sg{hr}.[0 <- sng{hr}.[0]].[1 <- sng{hr}.[1]].[2 <- sng{hr}.[2]].[3 <- sng{hr}.[3]].[4 <- sng{hr}.[4]] = sng{hr}
                          by apply array5_eq5; rewrite !get_setE //.
                        rewrite hout hsmod hinv hac_nz hac_bd hsd_eq hse_eq hsf_eq hsg_eq /=.
                        split; [rewrite hdec; clear -hb_ge2; smt() |].
                        split; [move=> _; rewrite hb_succ hwnf hwng hwnd hwne hz hnfv hngv hndbd hnebd hndm hnem // |].
                        by rewrite hdec; clear -hb_ge2; smt().
      * (* while init and exit *)
        wp; skip => &hr [hout [hsmod [hinv [hac_nz [hac_bd [hsbat [hb10 [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hvd hve]]]]]]]]]]]]]]] /=.
        split.
        - by rewrite hout hsmod hinv hac_nz hac_bd hsbat hb10 /divstep_n iter0 //= hwff hwfg hwfd hwfe hz hvf hvg hvd hve /=; clear -hM_pos hac_bd; smt().
        - move=> batch0 s_batch0 s_zeta0 sd0 se0 sf0 sg0 hnot [hout' [hsmod' [hinv' [hac_nz' [hac_bd' [_ [_ [_ hzero_br]]]]]]]].
          have hb0 : W64.to_uint batch0 = 0 by move: hnot; rewrite W64.ultE W64.to_uint0; have := to_uint_bound batch0; clear; smt().
          by rewrite hout' hsmod' hinv' hac_nz' hac_bd'; exact (hzero_br hb0).
    (* Final normalization (Blocks A, B, C) and 5->4 pack *)
    seq 40 : (
      out_p = out0 /\ smod = pmod_in /\ m62 = M62 /\
      a_c <> 0 /\ 0 < a_c < M /\
      wf5s sf /\
      W64.to_uint d0 < B62 /\ W64.to_uint d1 < B62 /\ W64.to_uint d2 < B62 /\ W64.to_uint d3 < B62 /\
      -256 <= W64.to_sint d4 <= 255 /\
      -M < val5s d0 d1 d2 d3 d4 < M /\
      exists b d_raw, 1 <= b <= 10 /\
        let st_f = divstep_n (62 * b) (-1) M a_c in
        st_f.`3 = 0 /\ st_f.`2 <> 0 /\
        (st_f.`2 = 1 \/ st_f.`2 = -1) /\
        val5s_arr sf = st_f.`2 /\
        -2 * M < d_raw < M /\
        (d_raw * a_c) %% M = st_f.`2 %% M /\
        val5s d0 d1 d2 d3 d4 = d_raw + (if d_raw < 0 then M else 0)
    ).
    + wp; skip => &hr [hout [hsmod [hinv [hac_nz [hac_bd [b [hb_bd [hst3 [hwnf [hwnd [hvf [hdbd hdm]]]]]]]]]]]] /=.
      pose st_f := divstep_n (62 * b) (-1) M a_c.
      have hfin : st_f.`2 = 1 \/ st_f.`2 = -1
        by apply (safegcd_prime_final M a_c (-1) st_f.`2 st_f.`3 st_f.`2 (62 * b));
           [clear -hb_bd; smt() | exact hM_prime | exact hM_odd | exact hac_bd | done | exact hst3].
      have hf_nz : st_f.`2 <> 0 by clear -hfin; smt().
      move: hwnd => [hd_lt hd4].
      have hd0b : W64.to_uint sd{hr}.[0] < B62 by apply hd_lt.
      have hd1b : W64.to_uint sd{hr}.[1] < B62 by apply hd_lt.
      have hd2b : W64.to_uint sd{hr}.[2] < B62 by apply hd_lt.
      have hd3b : W64.to_uint sd{hr}.[3] < B62 by apply hd_lt.
      have hca := cond_add_mod5s_spec sd{hr}.[0] sd{hr}.[1] sd{hr}.[2] sd{hr}.[3] sd{hr}.[4]
                    pmod_in.[0] pmod_in.[1] pmod_in.[2] pmod_in.[3] pmod_in.[4]
                    _ hd0b hd1b hd2b hd3b hd4 hm0_lt hm1_lt hm2_lt hm3_lt hm4_bd _;
        [by rewrite hM_val5; clear -hM_pos hM_lt_W4; smt() | by rewrite hM_val5 -/(val5s_arr sd{hr}); clear -hdbd; smt() |].
      have hM62_eq : W64.of_int 4611686018427387903 = M62 by rewrite /M62 /M62_int.
      rewrite hM_val5 in hca; move: hca => /=; rewrite hsmod hM62_eq /=.
      move=> [hl0 [hl1 [hl2 [hl3 [hl4 hval1]]]]].
      have hd1_bd : -M < val5s_arr sd{hr} + (if val5s_arr sd{hr} < 0 then M else 0) < M by clear -hdbd hM_pos; smt().
      rewrite /val5s_arr in hd1_bd.
      rewrite hout hwnf hl0 hl1 hl2 hl3 hac_nz hac_bd /=.
      split; [apply (val5s_top_bound_tight _ _ _ _ _ M hl0 hl1 hl2 hl3 hM_pos hM_lt_W4); rewrite hval1; exact hd1_bd |].
      split; [rewrite hval1; exact hd1_bd |].
      exists b (val5s_arr sd{hr}); split; [exact hb_bd | split; [exact hst3 | split; [exact hf_nz | split; [exact hfin | split; [exact hvf | split; [exact hdbd | split; [exact hdm | exact hval1]]]]]]].
    seq 38 : (
      out_p = out0 /\ smod = pmod_in /\ m62 = M62 /\
      a_c <> 0 /\ 0 < a_c < M /\
      W64.to_uint d0 < B62 /\ W64.to_uint d1 < B62 /\ W64.to_uint d2 < B62 /\ W64.to_uint d3 < B62 /\
      -256 <= W64.to_sint d4 <= 255 /\
      -M < val5s d0 d1 d2 d3 d4 < M /\
      exists b d_raw, 1 <= b <= 10 /\
        let st_f = divstep_n (62 * b) (-1) M a_c in
        st_f.`3 = 0 /\ st_f.`2 <> 0 /\
        (st_f.`2 = 1 \/ st_f.`2 = -1) /\
        -2 * M < d_raw < M /\
        (d_raw * a_c) %% M = st_f.`2 %% M /\
        val5s d0 d1 d2 d3 d4 = (if st_f.`2 < 0 then -(d_raw + (if d_raw < 0 then M else 0))
                                else d_raw + (if d_raw < 0 then M else 0))
    ).
    + wp; skip => &hr [hout [hsmod [hm62 [hac_nz [hac_bd [hwnf [hl0 [hl1 [hl2 [hl3 [hl4 [hd1_bd [b d_raw [hb_bd [hst3 [hf_nz [hfin [hvf [hdr_bd [hdm hd1_eq]]]]]]]]]]]]]]]]]]]] /=.
      have hcneg := cond_neg5s_spec d0{hr} d1{hr} d2{hr} d3{hr} d4{hr} hl0 hl1 hl2 hl3 hl4.
      move: hcneg => /=; move=> [hng0 [hng1 [hng2 [hng3 [hng4 hngv]]]]].
      have hmask : sf{hr}.[4] `|>>` W8.of_int 63 = (if (divstep_n (62 * b) (-1) M a_c).`2 < 0 then W64.onew else W64.zero)
        by rewrite sar63_mask (val5s_sign sf{hr} hwnf) hvf.
      have hms : sf{hr}.[4] `|>>` W8.of_int 63 = W64.onew \/ sf{hr}.[4] `|>>` W8.of_int 63 = W64.zero
        by rewrite hmask; case ((divstep_n (62 * b) (-1) M a_c).`2 < 0).
      rewrite hm62 !(cselect_word_eq _ _ _ hms) hmask hout hsmod hac_nz hac_bd /=.
      case ((divstep_n (62 * b) (-1) M a_c).`2 < 0) => [hfneg /= | hfpos /=].
      * split; [exact hng0 | split; [exact hng1 | split; [exact hng2 | split; [exact hng3 |]]]].
        split; [apply (val5s_top_bound_tight _ _ _ _ _ M hng0 hng1 hng2 hng3 hM_pos hM_lt_W4); rewrite hngv; clear -hd1_bd; smt() |].
        split; [rewrite hngv; clear -hd1_bd; smt() |].
        exists b d_raw; split; [exact hb_bd | split; [exact hst3 | split; [exact hf_nz | split; [exact hfin | split; [exact hdr_bd | split; [exact hdm | by rewrite hngv hd1_eq; clear -hfneg; smt()]]]]]].
      * have hzo : (W64.zero = W64.onew) = false by rewrite eq_iff; split => //; rewrite W64.wordP => h; have := h 0 _; [done | by rewrite W64.zerowE // W64.onewE].
        rewrite hzo /=.
        split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
        split; [exact hl4 | split; [exact hd1_bd |]].
        exists b d_raw; split; [exact hb_bd | split; [exact hst3 | split; [exact hf_nz | split; [exact hfin | split; [exact hdr_bd | split; [exact hdm | by rewrite hd1_eq; clear -hfpos; smt()]]]]]].
    wp; skip => &hr [hout [hsmod [hm62 [hac_nz [hac_bd [hl0 [hl1 [hl2 [hl3 [hl4 [hd2_bd [b d_raw [hb_bd [hst3 [hf_nz [hfin [hdr_bd [hdm hd2_eq]]]]]]]]]]]]]]]]]] /=.
      pose st_f := divstep_n (62 * b) (-1) M a_c.
      have hl4_le : -512 <= W64.to_sint d4{hr} <= 255 by clear -hl4; smt().
      have hca2 := cond_add_mod5s_spec d0{hr} d1{hr} d2{hr} d3{hr} d4{hr}
                     pmod_in.[0] pmod_in.[1] pmod_in.[2] pmod_in.[3] pmod_in.[4]
                     _ hl0 hl1 hl2 hl3 hl4_le hm0_lt hm1_lt hm2_lt hm3_lt hm4_bd _;
        [by rewrite hM_val5; clear -hM_pos hM_lt_W4; smt() | by rewrite hM_val5; clear -hd2_bd; smt() |].
      rewrite hM_val5 in hca2; move: hca2 => /=.
      rewrite hsmod hm62.
      pose mask3 := d4{hr} `|>>` W8.of_int 63.
      pose c3_0 := d0{hr} + (pmod_in.[0] `&` mask3).
      pose r3_0 := c3_0 `&` M62.
      pose c3_1 := (c3_0 `>>` W8.of_int 62) + d1{hr} + (pmod_in.[1] `&` mask3).
      pose r3_1 := c3_1 `&` M62.
      pose c3_2 := (c3_1 `>>` W8.of_int 62) + d2{hr} + (pmod_in.[2] `&` mask3).
      pose r3_2 := c3_2 `&` M62.
      pose c3_3 := (c3_2 `>>` W8.of_int 62) + d3{hr} + (pmod_in.[3] `&` mask3).
      pose r3_3 := c3_3 `&` M62.
      pose r3_4 := d4{hr} + (c3_3 `>>` W8.of_int 62) + (pmod_in.[4] `&` mask3).
      move=> [ho0 [ho1 [ho2 [ho3 [ho4 hvo]]]]].
      have hnorm := safegcd_final_norm_spec M d_raw st_f.`2 hM_pos _ hf_nz; [clear -hdr_bd; smt() |].
      move: hnorm => /=; move=> [hnorm_bd hnorm_mod].
      have hv3_eq : val5s r3_0 r3_1 r3_2 r3_3 r3_4
                  = (let d1 = d_raw + (if d_raw < 0 then M else 0) in
                     let d2 = if st_f.`2 < 0 then -d1 else d1 in
                     d2 + (if d2 < 0 then M else 0))
        by rewrite hvo hd2_eq.
      have ho4_pos : 0 <= W64.to_sint r3_4 <= 255.
      * apply (val5s_top_bound_nneg r3_0 r3_1 r3_2 r3_3 r3_4 M ho0 ho1 ho2 ho3 hM_pos hM_lt_W4).
        by rewrite hv3_eq; exact hnorm_bd.
      have hpack := pack5to4_spec r3_0 r3_1 r3_2 r3_3 r3_4 ho0 ho1 ho2 ho3 ho4_pos.
      move: hpack => /= hpack.
      have hval_out :
        val4_arr out_p{hr}.[0 <- r3_0 `|` (r3_1 `<<` W8.of_int 62)]
                           .[1 <- (r3_1 `>>` W8.of_int 2) `|` (r3_2 `<<` W8.of_int 60)]
                           .[2 <- (r3_2 `>>` W8.of_int 4) `|` (r3_3 `<<` W8.of_int 58)]
                           .[3 <- (r3_3 `>>` W8.of_int 6) `|` (r3_4 `<<` W8.of_int 56)]
        = val5s r3_0 r3_1 r3_2 r3_3 r3_4
        by rewrite /val4_arr !Array4.get_setE //= hpack.
      rewrite hval_out hv3_eq -ha_c.
      split; [exact hnorm_bd |].
      split; [move=> haz; clear -hac_nz haz; smt() |].
      move=> _.
      apply (safegcd_inv_conclude M a_c d_raw st_f.`2 _ hM_prime hac_bd hfin hdm hnorm_bd hnorm_mod).
qed.

lemma pub_safegcd62_modinv_pub_spec
  (M M_inv62 : int) (out0 sx_in : W64.t Array4.t) (pmod_in : W64.t Array5.t) :
  mod5_ok M M_inv62 pmod_in =>
  val4_arr sx_in < M =>
  phoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = pmod_in /\ m_inv62 = W64.of_int M_inv62 ==>
    0 <= val4_arr res < M /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% M = 1)
  ] = 1%r.
proof.
  move=> hmod ha_lt.
  conseq (: true ==> true) (pub_safegcd62_modinv_pub_hoare M M_inv62 out0 sx_in pmod_in hmod ha_lt) => //.
  exact pub_safegcd62_modinv_pub_ll.
qed.

lemma pub_safegcd62_modinv_fp_hoare (out0 sx_in : W64.t Array4.t) :
  val4_arr sx_in < P_256 =>
  hoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_pmod_arr /\ m_inv62 = W64.of_int P256_P_INV62 ==>
    0 <= val4_arr res < P_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% P_256 = 1)
  ].
proof. by move=> ha; exact (pub_safegcd62_modinv_pub_hoare P_256 P256_P_INV62 out0 sx_in p256_pmod_arr p256_pmod_ok ha). qed.

lemma pub_safegcd62_modinv_fp_spec (out0 sx_in : W64.t Array4.t) :
  val4_arr sx_in < P_256 =>
  phoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_pmod_arr /\ m_inv62 = W64.of_int P256_P_INV62 ==>
    0 <= val4_arr res < P_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% P_256 = 1)
  ] = 1%r.
proof. by move=> ha; exact (pub_safegcd62_modinv_pub_spec P_256 P256_P_INV62 out0 sx_in p256_pmod_arr p256_pmod_ok ha). qed.

lemma pub_safegcd62_modinv_fn_hoare (out0 sx_in : W64.t Array4.t) :
  val4_arr sx_in < N_256 =>
  hoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_nmod_arr /\ m_inv62 = W64.of_int P256_N_INV62 ==>
    0 <= val4_arr res < N_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% N_256 = 1)
  ].
proof. by move=> ha; exact (pub_safegcd62_modinv_pub_hoare N_256 P256_N_INV62 out0 sx_in p256_nmod_arr p256_nmod_ok ha). qed.

lemma pub_safegcd62_modinv_fn_spec (out0 sx_in : W64.t Array4.t) :
  val4_arr sx_in < N_256 =>
  phoare [ P256_point_pub.M.safegcd62_modinv_pub :
    out_p = out0 /\ sx = sx_in /\ pmod = p256_nmod_arr /\ m_inv62 = W64.of_int P256_N_INV62 ==>
    0 <= val4_arr res < N_256 /\
    (val4_arr sx_in = 0 => val4_arr res = 0) /\
    (val4_arr sx_in <> 0 => (val4_arr res * val4_arr sx_in) %% N_256 = 1)
  ] = 1%r.
proof. by move=> ha; exact (pub_safegcd62_modinv_pub_spec N_256 P256_N_INV62 out0 sx_in p256_nmod_arr p256_nmod_ok ha). qed.

end section P256PubInv.
