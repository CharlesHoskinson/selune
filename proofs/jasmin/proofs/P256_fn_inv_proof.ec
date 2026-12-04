require import AllCore IntDiv CoreMap List Distr Ring StdOrder.
from Jasmin require import JModel_x86.
import SLH64 Ring.IntID IntOrder.
require import Array4 Array5 Common Primes SafeGCDPoly SafeGCD SafeGCDWords.
require import P256_fn_mont P256_fn_mont_proof.

section P256FnInv.

(* NIST P-256 group order N SafeGCD62 constants *)
abbrev P256_N_INV62 : int = 3687945983376704433.
abbrev P256_N_L0    : int = 3727233105432618321.
abbrev P256_N_L1    : int = 3718823987352861203.
abbrev P256_N_L2    : int = 4611686018427387899.
abbrev P256_N_L3    : int = 4611685743549481023.
abbrev P256_N_L4    : int = 255.

lemma N_256_eq_val : N_256 = N_256_val.
proof. by rewrite /N_256 /N_256_val /W3 /W2 /W. qed.

lemma prime_N_256 : prime N_256.
proof. by rewrite N_256_eq_val; exact prime_N_256_val. qed.

lemma N_256_lt_W4 : N_256 < W4.
proof. by rewrite /N_256 /W4 /W3 /W2 /W. qed.

lemma N_256_odd : N_256 %% 2 <> 0.
proof. by rewrite /N_256 /W3 /W. qed.

lemma N_256_inv62_spec : (N_256 * P256_N_INV62) %% B62 = 1.
proof. by rewrite /N_256 /W3 /W /B62. qed.

lemma N_256_5limbs :
  val5s (W64.of_int P256_N_L0) (W64.of_int P256_N_L1) (W64.of_int P256_N_L2)
        (W64.of_int P256_N_L3) (W64.of_int P256_N_L4) = N_256.
proof.
  by rewrite /val5s ?W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod
             /N_256 /B62_4 /B62_3 /B62_2 /B62 /W3 /W.
qed.

lemma pow2_le (a b : int) : 0 <= a => a <= b => exp 2 a <= exp 2 b.
proof.
  move=> ha hab.
  have -> : b = a + (b - a) by ring.
  rewrite exprD_nneg //; first by smt().
  have ha0 : 0 < exp 2 a by exact (pow2_ge0 a ha).
  have hba0 : 1 <= exp 2 (b - a) by apply pow2_ge1; smt().
  smt().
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
lemma p256_fn_mac_s128_ll : islossless P256_fn_mont.M.mac_s128.
proof. by proc; islossless. qed.

lemma p256_fn_asr62_s128_ll : islossless P256_fn_mont.M.asr62_s128.
proof. by proc; islossless. qed.

lemma p256_fn_safegcd62_divsteps_half_ll :
  islossless P256_fn_mont.M.fn_safegcd62_divsteps_half.
proof.
  proc; wp.
  while (loop_c = (W64.zero \ult cnt)) (W64.to_uint cnt).
  - move=> z; wp; skip => &hr [[heq hcont] hz].
    have hcnt_pos : 0 < W64.to_uint cnt{hr} by move: hcont; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (cnt{hr} - W64.one) = W64.to_uint cnt{hr} - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite /= hdec; smt().
  wp; skip => &hr _; split; [done | move=> cont0 i0 heq hi; rewrite heq W64.ultE W64.to_uint0; smt(to_uint_bound)].
qed.

lemma p256_fn_sg62_lin3_n_ll : islossless P256_fn_mont.M.fn_sg62_lin3_n.
proof.
  proc.
  do 5! (wp; call p256_fn_asr62_s128_ll; do 3! (wp; call p256_fn_mac_s128_ll)).
  by wp.
qed.

lemma p256_fn_sg62_lin2_ll : islossless P256_fn_mont.M.fn_sg62_lin2.
proof.
  proc.
  do 5! (wp; call p256_fn_asr62_s128_ll; do 2! (wp; call p256_fn_mac_s128_ll)).
  by wp.
qed.

lemma p256_fn_sg62_calc_m_ll : islossless P256_fn_mont.M.fn_sg62_calc_m.
proof. by proc; islossless. qed.

(* 1. Signed 64x64->128 multiply-accumulate *)
lemma p256_fn_mac_s128_hoare (hi0 lo0 a0 b0 : W64.t) :
  hoare [ P256_fn_mont.M.mac_s128 :
    acc_hi = hi0 /\ acc_lo = lo0 /\ a = a0 /\ b = b0 /\
    S128_MIN <= W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0 <= S128_MAX ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 + W64.to_sint a0 * W64.to_sint b0
  ].
proof.
  proc; wp; skip => &hr [-> [-> [-> [-> hbd]]]] /=.
  have him := wdwords_imul a0 b0.
  move: him; case (IMUL_64 a0 b0) => _0 _1 _2 _3 _4 ph pl /= him.
  have hadd := wdwords_adc_add hi0 lo0 ph pl _.
  - by rewrite him; exact hbd.
  move: hadd; case (W64.addc lo0 pl false) => cf lo' /=; case (W64.addc hi0 ph cf) => _5 hi' /= hadd.
  by rewrite hadd him.
qed.

(* 2. 128-bit arithmetic shift right by 62 *)
lemma p256_fn_asr62_s128_hoare (hi0 lo0 : W64.t) :
  hoare [ P256_fn_mont.M.asr62_s128 :
    acc_hi = hi0 /\ acc_lo = lo0 ==>
    W64.wdwords res.`1 res.`2 = W64.wdwords hi0 lo0 %/ B62
  ].
proof. by proc; wp; skip => />; exact wdwords_asr62_shift. qed.

(* 3. 62-step half-delta divstep transition-matrix loop *)
lemma p256_fn_safegcd62_divsteps_half_hoare (z_i f_i g_i : int) :
  f_i %% 2 <> 0 => `|z_i| <= 1000 =>
  hoare [ P256_fn_mont.M.fn_safegcd62_divsteps_half :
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
  have hz_lt : `|z_i| < B62 by rewrite /B62; smt().
  proc; wp.
  while (
    0 <= W64.to_uint cnt <= 62 /\
    loop_c = (W64.zero \ult cnt) /\
    let k = 62 - W64.to_uint cnt in
    let ms = divstep_mat_n k z_i f_i g_i 1 in
    ms.`2 %% 2 <> 0 /\
    `|ms.`1| < B62 /\
    `|ms.`4| + `|ms.`5| <= exp 2 k /\
    `|ms.`6| + `|ms.`7| <= exp 2 k /\
    W64.to_sint zeta_0 = ms.`1 /\
    W64.to_uint f %% exp 2 (W64.to_uint cnt) = ms.`2 %% exp 2 (W64.to_uint cnt) /\
    W64.to_uint g %% exp 2 (W64.to_uint cnt) = ms.`3 %% exp 2 (W64.to_uint cnt) /\
    W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
    W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7
  ).
  - wp; skip => &hr [[hcnt [hloop [hmfodd [hmz [hmuv [hmqr [hzetaw [hfw [hgw [huw [hvw [hqw hrw]]]]]]]]]]]] hcond] /=.
    pose rem := W64.to_uint cnt{hr}.
    pose k := 62 - rem.
    pose ms := divstep_mat_n k z_i f_i g_i 1.
    have hrem_pos : 1 <= rem by move: hcond; rewrite hloop W64.ultE W64.to_uint0; smt().
    have hrem_bd : 1 <= rem <= 62 by rewrite /rem; smt().
    have hk_bd : 0 <= k <= 61 by rewrite /k; smt().
    have hsc_pos : 0 <= exp 2 k by smt(pow2_ge0).
    have hsc_le : exp 2 k <= exp 2 61 by apply pow2_le; smt().
    have hdw := divstep_word_p256 rem ms.`1 ms.`2 ms.`3 ms.`4 ms.`5 ms.`6 ms.`7 (exp 2 k)
                  zeta_0{hr} f{hr} g{hr} u{hr} v{hr} q{hr} r{hr}
                  hrem_bd hmfodd hmz hsc_pos hsc_le hmuv hmqr hzetaw hfw hgw huw hvw hqw hrw.
    pose ds := divstep_mat_step ms.`1 ms.`2 ms.`3 ms.`4 ms.`5 ms.`6 ms.`7.
    move: hdw => /=; rewrite -/(ds); move=> [hz' [hf' [hg' [hu' [hv' [hq' hr']]]]]].
    have hms_spec := divstep_mat_n_spec k z_i f_i g_i 1 _ _ hfodd; [smt() | by [] |].
    move: hms_spec => /=; move=> [hms_dv [hms_l1 [hms_l2 [hms_b1 hms_b2]]]].
    have hst_spec := divstep_mat_step_spec ms.`1 ms.`2 ms.`3 f_i g_i ms.`4 ms.`5 ms.`6 ms.`7 (exp 2 k)
                       _ hmfodd _ _ hmuv hmqr.
    + exact hsc_pos.
    + by rewrite /ms hms_l1.
    + by rewrite /ms hms_l2.
    move: hst_spec => /=; rewrite -/(ds); move=> [hds_dv [hds_l1 [hds_l2 [hds_b1 hds_b2]]]].
    have hmat_step : divstep_mat_n (k + 1) z_i f_i g_i 1 = ds.
    + by rewrite /ds /ms /divstep_mat_n iterS 1:/# -/(divstep_mat_n k z_i f_i g_i 1) /=.
    have hrem_dec : W64.to_uint (cnt{hr} - W64.one) = rem - 1.
    + rewrite /rem W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1; smt()].
    have hk_succ : 62 - W64.to_uint (cnt{hr} - W64.one) = k + 1 by rewrite hrem_dec /k; ring.
    have hexp_succ : 2 * exp 2 k = exp 2 (k + 1) by rewrite exprS 1:/#.
    have hz_succ : `|ds.`1| < B62.
    + have hdv_succ : ds.`1 = (divstep_n (k + 1) z_i f_i g_i).`1.
      * rewrite /divstep_n iterS 1:/# -/(divstep_n k z_i f_i g_i) -hms_dv /=; smt().
      have hzb := divstep_n_z_bound (k + 1) z_i f_i g_i _.
      * smt().
      rewrite hdv_succ /B62; smt().
    have hf_succ : ds.`2 %% 2 <> 0.
    + have hdv_f : ds.`2 = (divstep_n (k + 1) z_i f_i g_i).`2.
      * rewrite /divstep_n iterS 1:/# -/(divstep_n k z_i f_i g_i) -hms_dv /=; smt().
      rewrite hdv_f; apply (divstep_f_odd_n (k + 1) z_i f_i g_i _ hfodd); smt().
    split; [smt() |].
    rewrite hk_succ hmat_step hrem_dec.
    split; [exact hf_succ |].
    split; [exact hz_succ |].
    split; [rewrite -hexp_succ; exact hds_b1 |].
    split; [rewrite -hexp_succ; exact hds_b2 |].
    by rewrite hz' hf' hg' hu' hv' hq' hr'.
  wp; skip => &hr [hz [hf hg]] /=.
  have hu0 : W64.to_sint W64.one = 1 by rewrite W64.to_sintE W64.to_uint1 /W64.smod /=.
  have hv0 : W64.to_sint W64.zero = 0 by rewrite W64.to_sintE W64.to_uint0 /W64.smod /=.
  split.
  - by rewrite /B62 in hf; rewrite /B62 in hg; rewrite /divstep_mat_n iter0 //= hz hf hg hu0 hv0.
  move=> cnt0 f1 g1 loop_c0 q0 r0 u0 v0 z1 hcond [hcnt [hloop [hmf [hmz [hmuv [hmqr [hz1 [hf1 [hg1 [hu1 [hv1 [hq1 hr1]]]]]]]]]]]].
  have hcnt0 : W64.to_uint cnt0 = 0 by move: hcond; rewrite hloop W64.ultE W64.to_uint0; smt().
  move: hmuv hmqr hz1 hu1 hv1 hq1 hr1; rewrite hcnt0 /=.
  by rewrite /B62 => hmuv' hmqr' -> -> -> -> -> /=.
qed.

lemma p256_fn_safegcd62_divsteps_half_call (z_i f_i g_i : int) :
  hoare [ P256_fn_mont.M.fn_safegcd62_divsteps_half :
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
  case (f_i %% 2 <> 0 /\ `|z_i| <= 1000) => [[hfodd hzb] | hbad].
  - by conseq (p256_fn_safegcd62_divsteps_half_hoare z_i f_i g_i hfodd hzb) => />.
  - by bypr => &m [#]; smt().
qed.

(* 4. Wuille quotient m calculation *)
lemma p256_fn_sg62_calc_m_hoare (d_arr e_arr : W64.t Array5.t) (c0w c1w : W64.t) :
  wf5s d_arr => wf5s e_arr =>
  -2 * N_256 < val5s_arr d_arr < N_256 =>
  -2 * N_256 < val5s_arr e_arr < N_256 =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  hoare [ P256_fn_mont.M.fn_sg62_calc_m :
    c0 = c0w /\ c1 = c1w /\
    d0 = d_arr.[0] /\ e0 = e_arr.[0] /\
    sd_m = d_arr.[4] `|>>` W8.of_int 63 /\ se_m = e_arr.[4] `|>>` W8.of_int 63 ==>
    -2 * B62 + 1 <= W64.to_sint res <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint res * N_256) %% B62 = 0 /\
    W64.to_sint res =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * P256_N_INV62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62
  ].
proof.
  move=> hwfd hwfe hd_bd he_bd hc01.
  have hinv_bd : 0 <= P256_N_INV62 < B62 by rewrite /B62.
  have hmd := wuille_md_word N_256 P256_N_INV62 (val5s_arr d_arr) (val5s_arr e_arr) d_arr e_arr c0w c1w
                N_256_pos N_256_odd N_256_inv62_spec hinv_bd hd_bd he_bd hwfd hwfe _ _ hc01; [done | done |].
  move: hmd => /=; move=> [hmd_eq [hmd_bd hdiv0]].
  proc; wp; skip => &hr [-> [-> [-> [-> [-> ->]]]]] /=.
  rewrite /M62 /M62_int /B62 in hmd_eq; rewrite /M62 /M62_int /B62 in hmd_bd; rewrite /M62 /M62_int /B62 in hdiv0.
  by rewrite /B62; split; [exact hmd_bd | split; [exact hdiv0 | exact hmd_eq]].
qed.

lemma p256_fn_sg62_calc_m_call (d_arr e_arr : W64.t Array5.t) (c0w c1w : W64.t) :
  hoare [ P256_fn_mont.M.fn_sg62_calc_m :
    wf5s d_arr /\ wf5s e_arr /\
    -2 * N_256 < val5s_arr d_arr < N_256 /\
    -2 * N_256 < val5s_arr e_arr < N_256 /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    c0 = c0w /\ c1 = c1w /\
    d0 = d_arr.[0] /\ e0 = e_arr.[0] /\
    sd_m = d_arr.[4] `|>>` W8.of_int 63 /\ se_m = e_arr.[4] `|>>` W8.of_int 63 ==>
    -2 * B62 + 1 <= W64.to_sint res <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint res * N_256) %% B62 = 0 /\
    W64.to_sint res =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * P256_N_INV62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62
  ].
proof.
  case (wf5s d_arr /\ wf5s e_arr /\
        -2 * N_256 < val5s_arr d_arr < N_256 /\
        -2 * N_256 < val5s_arr e_arr < N_256 /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62) => [[hwfd [hwfe [hd [he hc01]]]] | hbad].
  - by conseq (p256_fn_sg62_calc_m_hoare d_arr e_arr c0w c1w hwfd hwfe hd he hc01) => />.
  - by bypr => &m [#]; smt().
qed.

(* 5. 5x62-bit linear combination update on (d, e) mod N_256 *)
lemma p256_fn_sg62_lin3_n_hoare (d_arr e_arr : W64.t Array5.t) (c0w c1w cmw : W64.t) :
  wf5s d_arr => wf5s e_arr =>
  -2 * N_256 < val5s_arr d_arr < N_256 =>
  -2 * N_256 < val5s_arr e_arr < N_256 =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  -2 * B62 + 1 <= W64.to_sint cmw <= B62 =>
  (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * N_256) %% B62 = 0 =>
  W64.to_sint cmw =
    (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
    (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
    ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * P256_N_INV62 +
     ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62 =>
  hoare [ P256_fn_mont.M.fn_sg62_lin3_n :
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw ==>
    wf5s res /\
    -2 * N_256 < val5s_arr res < N_256 /\
    (B62 * val5s_arr res) %% N_256 =
      (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) %% N_256 /\
    (val5s_arr d_arr = 0 /\ W64.to_sint c1w = 0 => val5s_arr res = 0)
  ].
proof.
  move=> hwfd hwfe hd_bd he_bd hc01 hcm_bd hdiv0 hcm_eq.
  have hwuille := wuille_de_update_spec N_256 P256_N_INV62 (val5s_arr d_arr) (val5s_arr e_arr)
                    (W64.to_sint c0w) (W64.to_sint c1w) N_256_pos N_256_odd N_256_inv62_spec hd_bd he_bd hc01.
  move: hwuille => /=; move=> [_ [_ [_ [hd'_bd hd'_mod]]]].
  have [c0i c1i [hc0i hc1i]] : exists c0i c1i, c0i = W64.to_sint c0w /\ c1i = W64.to_sint c1w
    by exists (W64.to_sint c0w) (W64.to_sint c1w).
  have hc01' : `|c0i| + `|c1i| <= B62 by rewrite hc0i hc1i; exact hc01.
  have hdiv0' : (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + W64.to_sint cmw * N_256) %% B62 = 0
    by rewrite hc0i hc1i; exact hdiv0.
  pose cmi := W64.to_sint cmw.
  pose x0 := W64.to_uint d_arr.[0]. pose x1 := W64.to_uint d_arr.[1].
  pose x2 := W64.to_uint d_arr.[2]. pose x3 := W64.to_uint d_arr.[3].
  pose x4 := W64.to_sint d_arr.[4].
  pose y0 := W64.to_uint e_arr.[0]. pose y1 := W64.to_uint e_arr.[1].
  pose y2 := W64.to_uint e_arr.[2]. pose y3 := W64.to_uint e_arr.[3].
  pose y4 := W64.to_sint e_arr.[4].
  move: hwfd hwfe => [hdx hdx4] [hey hey4].
  have hx0_s : W64.to_sint d_arr.[0] = x0 by rewrite /x0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 0 _; smt().
  have hx1_s : W64.to_sint d_arr.[1] = x1 by rewrite /x1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 1 _; smt().
  have hx2_s : W64.to_sint d_arr.[2] = x2 by rewrite /x2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 2 _; smt().
  have hx3_s : W64.to_sint d_arr.[3] = x3 by rewrite /x3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hdx 3 _; smt().
  have hy0_s : W64.to_sint e_arr.[0] = y0 by rewrite /y0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 0 _; smt().
  have hy1_s : W64.to_sint e_arr.[1] = y1 by rewrite /y1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 1 _; smt().
  have hy2_s : W64.to_sint e_arr.[2] = y2 by rewrite /y2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 2 _; smt().
  have hy3_s : W64.to_sint e_arr.[3] = y3 by rewrite /y3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hey 3 _; smt().
  have hm0s : W64.to_sint (W64.of_int P256_N_L0) = P256_N_L0 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have hm1s : W64.to_sint (W64.of_int P256_N_L1) = P256_N_L1 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have hm2s : W64.to_sint (W64.of_int P256_N_L2) = P256_N_L2 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have hm3s : W64.to_sint (W64.of_int P256_N_L3) = P256_N_L3 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have hm4s : W64.to_sint (W64.of_int P256_N_L4) = P256_N_L4 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
  have hx0_bd : 0 <= x0 < B62 by rewrite /x0 (hdx 0 _) 1://; smt(to_uint_bound).
  have hx1_bd : 0 <= x1 < B62 by rewrite /x1 (hdx 1 _) 1://; smt(to_uint_bound).
  have hx2_bd : 0 <= x2 < B62 by rewrite /x2 (hdx 2 _) 1://; smt(to_uint_bound).
  have hx3_bd : 0 <= x3 < B62 by rewrite /x3 (hdx 3 _) 1://; smt(to_uint_bound).
  have hy0_bd : 0 <= y0 < B62 by rewrite /y0 (hey 0 _) 1://; smt(to_uint_bound).
  have hy1_bd : 0 <= y1 < B62 by rewrite /y1 (hey 1 _) 1://; smt(to_uint_bound).
  have hy2_bd : 0 <= y2 < B62 by rewrite /y2 (hey 2 _) 1://; smt(to_uint_bound).
  have hy3_bd : 0 <= y3 < B62 by rewrite /y3 (hey 3 _) 1://; smt(to_uint_bound).
  have hbnds := lin5_limbs_bounds c0i c1i cmi x0 x1 x2 x3 x4 y0 y1 y2 y3 y4
                  P256_N_L0 P256_N_L1 P256_N_L2 P256_N_L3 P256_N_L4
                  hc01' hcm_bd hx0_bd hx1_bd hx2_bd hx3_bd hdx4 hy0_bd hy1_bd hy2_bd hy3_bd hey4
                  _ _ _ _ _;
                  [rewrite /B62 // | rewrite /B62 // | rewrite /B62 // | rewrite /B62 // | done |].
  move: hbnds => /=; move=> [hb01 [hb02 [hb03 [hba0
                            [hb11 [hb12 [hb13 [hba1
                            [hb21 [hb22 [hb23 [hba2
                            [hb31 [hb32 [hb33 [hba3
                            [hb41 [hb42 [hb43 hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0i * x0 + c1i * y0 + cmi * P256_N_L0.
  pose s1 := c0i * x1 + c1i * y1 + cmi * P256_N_L1.
  pose s2 := c0i * x2 + c1i * y2 + cmi * P256_N_L2.
  pose s3 := c0i * x3 + c1i * y3 + cmi * P256_N_L3.
  pose s4 := c0i * x4 + c1i * y4 + cmi * P256_N_L4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have ->: a0 = c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * N_256
                  - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                         + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                         + cmi * (P256_N_L1 + B62 * P256_N_L2 + B62_2 * P256_N_L3 + B62_3 * P256_N_L4)).
    rewrite /a0 /s0 hc0i hc1i /cmi /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -N_256_5limbs /val5s_arr /val5s.
      rewrite !W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod /=.
      by rewrite /B62_4 /B62_3 /B62_2; ring.
    have ->: (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * N_256
              - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                     + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                     + cmi * (P256_N_L1 + B62 * P256_N_L2 + B62_2 * P256_N_L3 + B62_3 * P256_N_L4)))
           = (c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * N_256)
             + (- (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                 + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)
                 + cmi * (P256_N_L1 + B62 * P256_N_L2 + B62_2 * P256_N_L3 + B62_3 * P256_N_L4))) * B62 by ring.
    by rewrite modzMDr hdiv0'.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0 by rewrite /W64.wdwords W64.to_uint0 /W64.to_sint /W64.smod /=.
  proc.
  (* Limb 0: stmts 1..11 *)
  seq 11 : (
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a0 %/ B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo cm k).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> ->]]]] /=.
    rewrite hwd0 hx0_s hy0_s hm0s.
    split; [by move: hb01; rewrite hc0i /x0; smt() | move=> _ r1 hr1].
    split; [by move: hb02; rewrite hc0i hc1i /x0 /y0 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb03; rewrite hc0i hc1i /cmi /x0 /y0 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite /M62 /M62_int hr4 hr3 /a0 /s0 hc0i hc1i /cmi /x0 /y0; smt().
  (* Limb 1: stmts 12..21 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a1 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo cm k).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> ha1_in]]]]]] /=.
    rewrite hx1_s hy1_s hm1s.
    split; [by move: hb11; rewrite hc0i hc1i /cmi /x0 /y0 /x1 ha1_in /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb12; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb13; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /x1 /y1; smt().
  (* Limb 2: stmts 22..31 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a2 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo cm k).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> [ha2_in hnd0]]]]]]] /=.
    rewrite hx2_s hy2_s hm2s.
    split; [by move: hb21; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 ha2_in /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb22; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb23; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2; smt().
  (* Limb 3: stmts 32..41 = 10 stmts *)
  seq 10 : (
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw /\ m62 = M62 /\
    W64.wdwords hi lo = a3 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62 /\
    W64.to_uint res_0.[2] = a3 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo cm k).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [-> [ha3_in [hnd0 hnd1]]]]]]]] /=.
    rewrite hx3_s hy3_s hm3s.
    split; [by move: hb31; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 ha3_in /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb32; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 hr1; smt() | move=> _ r2 hr2].
    split; [by move: hb33; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
    by rewrite hr4 ?get_setE // -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3; smt().
  (* Limb 4 & return: stmts 40..50 = 11 stmts *)
  wp; ecall (p256_fn_asr62_s128_hoare hi lo).
  wp; ecall (p256_fn_mac_s128_hoare hi lo cm k).
  wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
  wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
  wp; skip => &hr [-> [-> [-> [-> [-> [-> [ha4_in [hnd0 [hnd1 hnd2]]]]]]]]] /=.
  rewrite hm4s.
  split; [by move: hb41; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 ha4_in /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0; smt() | move=> _ r1 hr1].
  split; [by move: hb42; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hr1; smt() | move=> _ r2 hr2].
  split; [by move: hb43; rewrite hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hr2; smt() | move=> _ r3 hr3 r4 hr4 /=].
  have ha4_val : W64.wdwords r4.`1 r4.`2 = a4 %/ B62.
  - by rewrite hr4 hr3 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hlo_sint : W64.to_sint r4.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnd3 : W64.to_uint (r3.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r3.`1 r3.`2) hr3 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 hc0i hc1i /cmi /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hnd_lt0 : 0 <= W64.to_uint res_0{hr}.[0] /\ W64.to_uint res_0{hr}.[0] < B62 by rewrite hnd0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnd_lt1 : 0 <= W64.to_uint res_0{hr}.[1] /\ W64.to_uint res_0{hr}.[1] < B62 by rewrite hnd1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnd_lt2 : 0 <= W64.to_uint res_0{hr}.[2] /\ W64.to_uint res_0{hr}.[2] < B62 by rewrite hnd2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnd_lt3 : 0 <= W64.to_uint (r3.`2 `&` M62) /\ W64.to_uint (r3.`2 `&` M62) < B62 by rewrite hnd3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = c0i * val5s_arr d_arr + c1i * val5s_arr e_arr + cmi * N_256.
  - rewrite /s0 /s1 /s2 /s3 /s4 /cmi /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 -N_256_5limbs /val5s_arr /val5s.
    rewrite !W64.of_uintK (W64.to_sintE (W64.of_int 255)) /W64.smod /= ?W64_mod /=.
    by rewrite /B62_4 /B62_3 /B62_2; ring.
  have hval_res :
    val5s_arr res_0{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2] =
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * N_256) %/ B62.
  - rewrite /val5s_arr /val5s !get_setE //= hnd0 hnd1 hnd2 hnd3 hlo_sint hsum_eq hlin_comb.
    by rewrite hc0i hc1i /cmi.
  have hval_res' :
    val5s res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r3.`2 `&` M62) r4.`2 =
    val5s_arr res_0{hr}.[3 <- r3.`2 `&` M62].[4 <- r4.`2]
    by rewrite /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r4.`2 <= 255.
  - apply (val5s_top_bound res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r3.`2 `&` M62) r4.`2 N_256);
      [smt() | smt() | smt() | smt() | exact N_256_pos | exact N_256_lt_W4 |].
    by rewrite hval_res' hval_res hcm_eq; exact hd'_bd.
  split; [split; [move=> idx [hi0 hi4]; rewrite !get_setE //; smt() | rewrite !get_setE //; exact htop] |].
  split; [by move: hd'_bd; rewrite -hcm_eq -hval_res; smt() |].
  split; [by rewrite hval_res hcm_eq; exact hd'_mod |].
  by move=> [hd0_z hc1_z]; move: hcm_eq; rewrite hval_res hd0_z hc1_z /= => -> /=.
qed.

lemma p256_fn_sg62_lin3_n_call (d_arr e_arr : W64.t Array5.t) (c0w c1w cmw : W64.t) :
  hoare [ P256_fn_mont.M.fn_sg62_lin3_n :
    wf5s d_arr /\ wf5s e_arr /\
    -2 * N_256 < val5s_arr d_arr < N_256 /\
    -2 * N_256 < val5s_arr e_arr < N_256 /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    -2 * B62 + 1 <= W64.to_sint cmw <= B62 /\
    (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * N_256) %% B62 = 0 /\
    W64.to_sint cmw =
      (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
      (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
      ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * P256_N_INV62 +
       ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
        (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62 /\
    sx = d_arr /\ sy = e_arr /\ c0 = c0w /\ c1 = c1w /\ cm = cmw ==>
    wf5s res /\
    -2 * N_256 < val5s_arr res < N_256 /\
    (B62 * val5s_arr res) %% N_256 =
      (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) %% N_256 /\
    (val5s_arr d_arr = 0 /\ W64.to_sint c1w = 0 => val5s_arr res = 0)
  ].
proof.
  case (wf5s d_arr /\ wf5s e_arr /\
        -2 * N_256 < val5s_arr d_arr < N_256 /\
        -2 * N_256 < val5s_arr e_arr < N_256 /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
        -2 * B62 + 1 <= W64.to_sint cmw <= B62 /\
        (W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr + W64.to_sint cmw * N_256) %% B62 = 0 /\
        W64.to_sint cmw =
          (if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
          (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w -
          ((W64.to_sint c0w * val5s_arr d_arr + W64.to_sint c1w * val5s_arr e_arr) * P256_N_INV62 +
           ((if val5s_arr d_arr < 0 then 1 else 0) * W64.to_sint c0w +
            (if val5s_arr e_arr < 0 then 1 else 0) * W64.to_sint c1w)) %% B62) =>
       [[hwfd [hwfe [hd [he [hc01 [hcmbd [hdiv hcmeq]]]]]]] | hbad].
  - by conseq (p256_fn_sg62_lin3_n_hoare d_arr e_arr c0w c1w cmw hwfd hwfe hd he hc01 hcmbd hdiv hcmeq) => />.
  - by bypr => &m [#]; smt().
qed.

(* 6. 5x62-bit linear combination update on (f, g) *)
lemma p256_fn_sg62_lin2_hoare (f0 g0 : W64.t Array5.t) (c0w c1w : W64.t) (target : int) :
  wf5s f0 => wf5s g0 =>
  `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 =>
  W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target =>
  `|target| <= N_256 =>
  hoare [ P256_fn_mont.M.fn_sg62_lin2 :
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  move=> hwff hwfg hc01 hlin htgt.
  pose c0i := W64.to_sint c0w. pose c1i := W64.to_sint c1w.
  pose x0 := W64.to_uint f0.[0]. pose x1 := W64.to_uint f0.[1].
  pose x2 := W64.to_uint f0.[2]. pose x3 := W64.to_uint f0.[3].
  pose x4 := W64.to_sint f0.[4].
  pose y0 := W64.to_uint g0.[0]. pose y1 := W64.to_uint g0.[1].
  pose y2 := W64.to_uint g0.[2]. pose y3 := W64.to_uint g0.[3].
  pose y4 := W64.to_sint g0.[4].
  move: hwff hwfg => [hfx hfx4] [hgy hgy4].
  have hx0_s : W64.to_sint f0.[0] = x0 by rewrite /x0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hfx 0 _; smt().
  have hx1_s : W64.to_sint f0.[1] = x1 by rewrite /x1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hfx 1 _; smt().
  have hx2_s : W64.to_sint f0.[2] = x2 by rewrite /x2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hfx 2 _; smt().
  have hx3_s : W64.to_sint f0.[3] = x3 by rewrite /x3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hfx 3 _; smt().
  have hy0_s : W64.to_sint g0.[0] = y0 by rewrite /y0 w64_to_sint_uint_small // W_half_eq_2_B62; have := hgy 0 _; smt().
  have hy1_s : W64.to_sint g0.[1] = y1 by rewrite /y1 w64_to_sint_uint_small // W_half_eq_2_B62; have := hgy 1 _; smt().
  have hy2_s : W64.to_sint g0.[2] = y2 by rewrite /y2 w64_to_sint_uint_small // W_half_eq_2_B62; have := hgy 2 _; smt().
  have hy3_s : W64.to_sint g0.[3] = y3 by rewrite /y3 w64_to_sint_uint_small // W_half_eq_2_B62; have := hgy 3 _; smt().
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
  have hbnds := lin5_limbs_bounds c0i c1i 0 x0 x1 x2 x3 x4 y0 y1 y2 y3 y4 0 0 0 0 0
                  hc01 hcm0 hx0_bd hx1_bd hx2_bd hx3_bd hfx4 hy0_bd hy1_bd hy2_bd hy3_bd hgy4
                  hm_bd hm_bd hm_bd hm_bd _; [done |].
  move: hbnds => /=; move=> [hb01 [hb02 [_ [hba0
                            [hb11 [hb12 [_ [hba1
                            [hb21 [hb22 [_ [hba2
                            [hb31 [hb32 [_ [hba3
                            [hb41 [hb42 [_ hba4]]]]]]]]]]]]]]]]]]].
  pose s0 := c0i * x0 + c1i * y0.
  pose s1 := c0i * x1 + c1i * y1.
  pose s2 := c0i * x2 + c1i * y2.
  pose s3 := c0i * x3 + c1i * y3.
  pose s4 := c0i * x4 + c1i * y4.
  pose a0 := s0.
  pose a1 := a0 %/ B62 + s1.
  pose a2 := a1 %/ B62 + s2.
  pose a3 := a2 %/ B62 + s3.
  pose a4 := a3 %/ B62 + s4.
  have ha0_div : a0 %% B62 = 0.
  - have ->: a0 = c0i * val5s_arr f0 + c1i * val5s_arr g0
                  - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                         + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)).
    + by rewrite /a0 /s0 /c0i /c1i /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
    have ->: (c0i * val5s_arr f0 + c1i * val5s_arr g0
              - B62 * (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                     + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4)))
           = target * B62
             + (- (c0i * (x1 + B62 * x2 + B62_2 * x3 + B62_3 * x4)
                 + c1i * (y1 + B62 * y2 + B62_2 * y3 + B62_3 * y4))) * B62
      by rewrite hlin; ring.
    by rewrite modzMDr modzMl.
  have hwd0 : W64.wdwords W64.zero W64.zero = 0 by rewrite /W64.wdwords W64.to_uint0 /W64.to_sint /W64.smod /=.
  proc.
  (* Limb 0: stmts 1..9 *)
  seq 9 : (sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w /\ m62 = M62 /\ W64.wdwords hi lo = a0 %/ B62).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> ->]]] /=.
    rewrite hwd0 hx0_s hy0_s.
    split; [by move: hb01; rewrite /c0i /x0; smt() | move=> _ r1 hr1].
    split; [by move: hb02; rewrite /c0i /c1i /x0 /y0 hr1; smt() | move=> _ r2 hr2 r3 hr3 /=].
    by rewrite /M62 /M62_int hr3 hr2 /a0 /s0 /c0i /c1i /x0 /y0; smt().
  (* Limb 1: stmts 10..17 = 8 stmts *)
  seq 8 : (
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w /\ m62 = M62 /\
    W64.wdwords hi lo = a1 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> ha1_in]]]]] /=.
    rewrite hx1_s hy1_s.
    split; [by move: hb11; rewrite /c0i /x0 /y0 /x1 ha1_in /a0 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb12; rewrite /c0i /c1i /x0 /y0 /x1 /y1 hr1; smt() | move=> _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 /a1 /s1 /a0 /s0 /c0i /c1i /x0 /y0 /x1 /y1; smt().
  (* Limb 2: stmts 18..25 = 8 stmts *)
  seq 8 : (
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w /\ m62 = M62 /\
    W64.wdwords hi lo = a2 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [ha2_in hnf0]]]]]] /=.
    rewrite hx2_s hy2_s.
    split; [by move: hb21; rewrite /c0i /x0 /y0 /x1 /y1 /x2 ha2_in /a1 /a0 /s1 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb22; rewrite /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 hr1; smt() | move=> _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 /a2 /s2 /a1 /a0 /s1 /s0 /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2; smt().
  (* Limb 3: stmts 26..33 = 8 stmts *)
  seq 8 : (
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w /\ m62 = M62 /\
    W64.wdwords hi lo = a3 %/ B62 /\
    W64.to_uint res_0.[0] = a1 %% B62 /\
    W64.to_uint res_0.[1] = a2 %% B62 /\
    W64.to_uint res_0.[2] = a3 %% B62
  ).
  - ecall (p256_fn_asr62_s128_hoare hi lo).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
    wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
    wp; skip => &hr [-> [-> [-> [-> [-> [ha3_in [hnf0 hnf1]]]]]]] /=.
    rewrite hx3_s hy3_s.
    split; [by move: hb31; rewrite /c0i /x0 /y0 /x1 /y1 /x2 /y2 /x3 ha3_in /a2 /a1 /a0 /s2 /s1 /s0; smt() | move=> _ r1 hr1].
    split; [by move: hb32; rewrite /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 hr1; smt() | move=> _ r2 hr2 r3 hr3 /=].
    by rewrite hr3 ?get_setE // -(wdwords_mod_B62 r2.`1 r2.`2) hr2 /a3 /s3 /a2 /a1 /a0 /s2 /s1 /s0 /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3; smt().
  (* Limb 4 & return: stmts 34..42 = 9 stmts *)
  wp; ecall (p256_fn_asr62_s128_hoare hi lo).
  wp; ecall (p256_fn_mac_s128_hoare hi lo c1 b).
  wp; ecall (p256_fn_mac_s128_hoare hi lo c0 a).
  wp; skip => &hr [-> [-> [-> [-> [-> [ha4_in [hnf0 [hnf1 hnf2]]]]]]]] /=.
  split; [by move: hb41; rewrite /c0i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 ha4_in /a3 /a2 /a1 /a0 /s3 /s2 /s1 /s0; smt() | move=> _ r1 hr1].
  split; [by move: hb42; rewrite /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4 hr1; smt() | move=> _ r2 hr2 r3 hr3 /=].
  have ha4_val : W64.wdwords r3.`1 r3.`2 = a4 %/ B62 by rewrite hr3 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hlo_sint : W64.to_sint r3.`2 = a4 %/ B62.
  - rewrite -ha4_val; apply wdwords_lo_fits_sint; rewrite ha4_val; exact hba4.
  have htele := lin5_telescope s0 s1 s2 s3 s4 a0 a1 a2 a3 a4
                  (a1 %% B62) (a2 %% B62) (a3 %% B62) (a4 %% B62) (a4 %/ B62)
                  _ ha0_div _ _ _ _ _ _ _ _ _; first 10 by done.
  move: htele => [_ hsum_eq].
  have hnf3 : W64.to_uint (r2.`2 `&` M62) = a4 %% B62.
  - by rewrite -(wdwords_mod_B62 r2.`1 r2.`2) hr2 /a4 /s4 /a3 /s3 /a2 /s2 /a1 /s1 /a0 /s0 /c0i /c1i /x0 /y0 /x1 /y1 /x2 /y2 /x3 /y3 /x4 /y4; smt().
  have hnf_lt0 : 0 <= W64.to_uint res_0{hr}.[0] /\ W64.to_uint res_0{hr}.[0] < B62 by rewrite hnf0; have := modz_cmp a1 B62 B62_pos; smt().
  have hnf_lt1 : 0 <= W64.to_uint res_0{hr}.[1] /\ W64.to_uint res_0{hr}.[1] < B62 by rewrite hnf1; have := modz_cmp a2 B62 B62_pos; smt().
  have hnf_lt2 : 0 <= W64.to_uint res_0{hr}.[2] /\ W64.to_uint res_0{hr}.[2] < B62 by rewrite hnf2; have := modz_cmp a3 B62 B62_pos; smt().
  have hnf_lt3 : 0 <= W64.to_uint (r2.`2 `&` M62) /\ W64.to_uint (r2.`2 `&` M62) < B62 by rewrite hnf3; have := modz_cmp a4 B62 B62_pos; smt().
  have hlin_comb : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4
                 = c0i * val5s_arr f0 + c1i * val5s_arr g0.
  - by rewrite /s0 /s1 /s2 /s3 /s4 /c0i /c1i /x0 /x1 /x2 /x3 /x4 /y0 /y1 /y2 /y3 /y4 /val5s_arr /val5s /B62_4 /B62_3 /B62_2; ring.
  have hval_res : val5s_arr res_0{hr}.[3 <- r2.`2 `&` M62].[4 <- r3.`2] = target.
  - rewrite /val5s_arr /val5s !get_setE //= hnf0 hnf1 hnf2 hnf3 hlo_sint hsum_eq hlin_comb hlin.
    have hB_nz : B62 <> 0 by rewrite /B62.
    by rewrite (_ : B62 * target = target * B62) 1:/# (mulzK _ _ hB_nz).
  have hval_res' :
    val5s res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r2.`2 `&` M62) r3.`2 =
    val5s_arr res_0{hr}.[3 <- r2.`2 `&` M62].[4 <- r3.`2]
    by rewrite /val5s_arr !get_setE //=.
  have htop : -512 <= W64.to_sint r3.`2 <= 255.
  - apply (val5s_top_bound_le res_0{hr}.[0] res_0{hr}.[1] res_0{hr}.[2] (r2.`2 `&` M62) r3.`2 N_256);
      [smt() | smt() | smt() | smt() | exact N_256_pos | exact N_256_lt_W4 |].
    by rewrite hval_res' hval_res; smt().
  split; [split; [move=> idx [hi0 hi4]; rewrite !get_setE //; smt() | rewrite !get_setE //; exact htop] | exact hval_res].
qed.

lemma p256_fn_sg62_lin2_call (f0 g0 : W64.t Array5.t) (c0w c1w : W64.t) (target : int) :
  hoare [ P256_fn_mont.M.fn_sg62_lin2 :
    wf5s f0 /\ wf5s g0 /\
    `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
    W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target /\
    `|target| <= N_256 /\
    sx = f0 /\ sy = g0 /\ c0 = c0w /\ c1 = c1w ==>
    wf5s res /\ val5s_arr res = target
  ].
proof.
  case (wf5s f0 /\ wf5s g0 /\
        `|W64.to_sint c0w| + `|W64.to_sint c1w| <= B62 /\
        W64.to_sint c0w * val5s_arr f0 + W64.to_sint c1w * val5s_arr g0 = B62 * target /\
        `|target| <= N_256) => [[hwff [hwfg [hc01 [hlin htgt]]]] | hbad].
  - by conseq (p256_fn_sg62_lin2_hoare f0 g0 c0w c1w target hwff hwfg hc01 hlin htgt) => />.
  - by bypr => &m [#]; smt().
qed.

(* Losslessness of sfj_p256_fn_inv_ct *)
lemma sfj_p256_fn_inv_ct_ll : islossless P256_fn_mont.M.sfj_p256_fn_inv_ct.
proof.
  proc.
  wp; call p256_fn_sg62_lin2_ll; wp; call p256_fn_sg62_lin3_n_ll; wp; call p256_fn_sg62_calc_m_ll.
  wp; call p256_fn_safegcd62_divsteps_half_ll.
  wp; while (s_batch = batch /\ loop_b = (W64.zero \ult batch)) (W64.to_uint batch).
  - move=> z.
    wp; call p256_fn_sg62_lin2_ll; wp; call p256_fn_sg62_lin2_ll.
    wp; call p256_fn_sg62_lin3_n_ll; wp; call p256_fn_sg62_calc_m_ll.
    wp; call p256_fn_sg62_lin3_n_ll; wp; call p256_fn_sg62_calc_m_ll.
    wp; call p256_fn_safegcd62_divsteps_half_ll.
    wp; skip => &hr [[[hsbat hloop] hcont] hz].
    have hb_pos : 0 < W64.to_uint s_batch{hr} by move: hcont; rewrite hloop -hsbat W64.ultE W64.to_uint0; smt(to_uint_bound).
    have hdec : W64.to_uint (s_batch{hr} - W64.one) = W64.to_uint s_batch{hr} - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    by rewrite /= hdec; smt().
  by wp; skip => />; smt(W64.ultE W64.to_uint0 to_uint_bound).
qed.

(* 7. Partial correctness + termination for sfj_p256_fn_inv_ct *)
lemma sfj_p256_fn_inv_ct_hoare (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => load4_val m0 ap0 < N_256 =>
  hoare [ P256_fn_mont.M.sfj_p256_fn_inv_ct :
    Glob.mem = m0 /\ outp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < N_256 /\
    (let a_c = load4_val m0 ap0 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_256 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hrp hap ha_lt.
  have [a_c ha_c] : exists x, x = load4_val m0 ap0 by exists (load4_val m0 ap0).
  have ha_bnd : 0 <= a_c < N_256 by have [ha_ge0 _] := load4_val_bounds m0 ap0; rewrite ha_c; smt().
  have hB_eq : 1 * exp 2 62 = B62 by rewrite /= B62_exp.
  proc.
  (* Setup: top 1..71 *)
  seq 71 : (
    Glob.mem = m0 /\ s_outp = rp0 /\
    0 <= W64.to_uint batch <= 9 /\
    s_batch = batch /\
    loop_b = (W64.zero \ult batch) /\
    wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
    let k = 62 * (9 - W64.to_uint batch) in
    let st = divstep_n k (-1) N_256 a_c in
    W64.to_sint s_zeta = st.`1 /\
    val5s_arr sf = st.`2 /\
    val5s_arr sg = st.`3 /\
    -2 * N_256 < val5s_arr sd < N_256 /\
    -2 * N_256 < val5s_arr se < N_256 /\
    (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
    (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
    (a_c = 0 => val5s_arr sd = 0)
  ).
  - wp; skip => &hr [-> [-> ->]] /=.
    rewrite !protect_64E ?ptr_add_0 ?ptr_add_small //=.
    have hup := unpack4to5_spec (loadW64 m0 (W64.to_uint ap0))
                                (loadW64 m0 (W64.to_uint ap0 + 8))
                                (loadW64 m0 (W64.to_uint ap0 + 16))
                                (loadW64 m0 (W64.to_uint ap0 + 24)).
    move: hup => /=; move=> [hg0 [hg1 [hg2 [hg3 [hg4 hgval]]]]].
    have hx_ac : val4 (loadW64 m0 (W64.to_uint ap0))
                      (loadW64 m0 (W64.to_uint ap0 + 8))
                      (loadW64 m0 (W64.to_uint ap0 + 16))
                      (loadW64 m0 (W64.to_uint ap0 + 24)) = a_c
      by rewrite ha_c /load4_val /load4.
    have hl0 : W64.to_uint (W64.of_int P256_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl1 : W64.to_uint (W64.of_int P256_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl2 : W64.to_uint (W64.of_int P256_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hl3 : W64.to_uint (W64.of_int P256_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hzu : W64.to_uint W64.zero < B62 by rewrite W64.to_uint0 /B62.
    have hou : W64.to_uint W64.one < B62 by rewrite W64.to_uint1 /B62.
    have h9w : W64.to_uint (W64.of_int 9) = 9 by rewrite W64.of_uintK W64_mod /W /=.
    have hsz : W64.to_sint (W64.of_int (-1)) = -1 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
    rewrite ?h9w ?hsz /divstep_n iter0 //=.
    rewrite ?h9w ?hsz /=.
    split; [split => [i [hi1 hi2] |]; rewrite !get_setE // ?W64.to_sintE ?W64.of_uintK /W64.smod /=; smt() |].
    split; [split => [i [hi1 hi2] |]; [move: hg0 hg1 hg2 hg3; rewrite /M62 /M62_int => hg0' hg1' hg2' hg3'; rewrite !get_setE //; smt() | rewrite !get_setE //; smt()] |].
    split; [split => [i [hi1 hi2] |]; rewrite !get_setE // ?W64.to_sintE ?W64.to_uint0 /W64.smod /=; smt() |].
    split; [split => [i [hi1 hi2] |]; rewrite !get_setE // ?W64.to_sintE ?W64.to_uint0 /W64.smod /=; smt() |].
    split; [by rewrite /val5s_arr !get_setE //=; exact N_256_5limbs |].
    split; [move: hgval; rewrite /M62 /M62_int => hgval'; by rewrite /val5s_arr !get_setE //= hgval' hx_ac |].
    split; [by rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=; smt(N_256_pos) |].
    split; [by rewrite /val5s_arr !get_setE //= /val5s W64.to_uint1 !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=; smt(N_256_pos) |].
    split; [by rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /= |].
    split; [by rewrite /val5s_arr !get_setE //= /val5s W64.to_uint1 !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=; smt() |].
    by move=> _; rewrite /val5s_arr !get_setE //= /val5s !W64.to_uint0 W64.to_sintE W64.to_uint0 /W64.smod /=.
  (* Outer loop: 9 batches x 62 divsteps (80 stmts per iteration) *)
  seq 1 : (
    (Glob.mem = m0 /\ s_outp = rp0 /\
     0 <= W64.to_uint batch <= 9 /\
     s_batch = batch /\
     loop_b = (W64.zero \ult batch) /\
     wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
     let k = 62 * (9 - W64.to_uint batch) in
     let st = divstep_n k (-1) N_256 a_c in
     W64.to_sint s_zeta = st.`1 /\
     val5s_arr sf = st.`2 /\
     val5s_arr sg = st.`3 /\
     -2 * N_256 < val5s_arr sd < N_256 /\
     -2 * N_256 < val5s_arr se < N_256 /\
     (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
     (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
     (a_c = 0 => val5s_arr sd = 0)) /\
    !loop_b
  ); last first.
  (* 10th final batch + normalization + store: post-while stmts 1..154 *)
  - (* 10th divsteps call: stmts 1..5 *)
    seq 5 : (
      Glob.mem = m0 /\ s_outp = rp0 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      let st9 = divstep_n 558 (-1) N_256 a_c in
      let ms10 = divstep_mat_n 62 st9.`1 st9.`2 st9.`3 1 in
      val5s_arr sf = st9.`2 /\ val5s_arr sg = st9.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st9.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st9.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      W64.to_sint u = ms10.`4 /\ W64.to_sint v = ms10.`5 /\
      `|W64.to_sint u| + `|W64.to_sint v| <= B62
    ).
    + ecall (p256_fn_safegcd62_divsteps_half_call
               (divstep_n 558 (-1) N_256 a_c).`1
               (divstep_n 558 (-1) N_256 a_c).`2
               (divstep_n 558 (-1) N_256 a_c).`3).
      wp; skip => &hr [[hmem [hsout [hbat [hsbat [hloop [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme hdz]]]]]]]]]]]]]]]] hcond] /=.
      have hbat0 : W64.to_uint batch{hr} = 0 by move: hcond; rewrite hloop W64.ultE W64.to_uint0; smt().
      move: hz hvf hvg hmd hme; rewrite hbat0 /= => hz hvf hvg hmd hme.
      have hzb : `|(divstep_n 558 (-1) N_256 a_c).`1| <= 1000
        by have h := divstep_n_z_bound 558 (-1) N_256 a_c _; [done | smt()].
      have hfodd : (divstep_n 558 (-1) N_256 a_c).`2 %% 2 <> 0
        by apply (divstep_f_odd_n 558 (-1) N_256 a_c _ N_256_odd).
      split; [split; [exact hfodd | split; [exact hzb | by rewrite hz -(val5s_mod_B62 sf{hr} hwff) -(val5s_mod_B62 sg{hr} hwfg) hvf hvg !modz_mod /=]] |].
      move=> _ rds [hr1 [hr2 [hr3 [hr4 [hr5 [hbuv hbqr]]]]]].
      rewrite hbuv hmem hsout hwff hwfg hwfd hwfe hvf hvg hmd hme hr2 hr3 /=.
      by split; [exact hbd | split; [exact hbe | exact hdz]].
    (* Final d = fn_sg62_lin3_n(sd, se, u, v, md): stmts 6..17 = 12 stmts *)
    pose st9 := divstep_n 558 (-1) N_256 a_c.
    pose ms10 := divstep_mat_n 62 st9.`1 st9.`2 st9.`3 1.
    pose st_f := divstep_n 620 (-1) N_256 a_c.
    have hms10_spec := divstep_mat_n_spec 62 st9.`1 st9.`2 st9.`3 1 _ _ _;
      [done | by [] | by apply (divstep_f_odd_n 558 (-1) N_256 a_c _ N_256_odd) |].
    move: hms10_spec => /=; rewrite -/(ms10); move=> [hms10_dv [hms10_l1 [hms10_l2 [hms10_b1 hms10_b2]]]].
    have hst_f_eq : (ms10.`1, ms10.`2, ms10.`3) = st_f.
    + rewrite hms10_dv /st_f (_ : 620 = 558 + 62) // divstep_n_add //.
    have hW4_exp : W4 = exp 2 256 by rewrite (_ : 256 = 64 * 4) // exprM pow2_64 (_ : 4 = 2 + 2) // exprD_nneg // expr2 /W4 /W2.
    have hterm : st_f.`3 = 0.
    + rewrite /st_f; apply (safegcd_620_terminates N_256 a_c N_256_pos _ N_256_odd _);
        [have := N_256_lt_W4; rewrite hW4_exp; smt() | smt()].
    have hg0_eq : a_c = 0 => st_f.`2 = N_256.
    + move=> hac0; rewrite /st_f hac0; have [h_f0 _] := divstep_n_g0_f 620 (-1) N_256 _ N_256_odd; [done | exact h_f0].
    have hf_sign_nz : st_f.`2 <> 0 by have hodd := divstep_f_odd_n 620 (-1) N_256 a_c _ N_256_odd; [done | smt()].
    have hf_bnd10 : `|st_f.`2| <= N_256.
    + have hf10 := divstep_n_max_bound 620 N_256 (-1) N_256 a_c _ _ _ _ N_256_odd; [done | smt(N_256_pos) | smt(N_256_pos) | smt() |].
      by rewrite /st_f; smt().
    seq 11 : (
      Glob.mem = m0 /\ s_outp = rp0 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      val5s_arr sf = st9.`2 /\ val5s_arr sg = st9.`3 /\
      s_u = u /\ s_v = v /\
      W64.to_sint u = ms10.`4 /\ W64.to_sint v = ms10.`5 /\
      `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
      -2 * N_256 < val5s_arr sd < N_256 /\
      -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st9.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st9.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      -2 * B62 + 1 <= W64.to_sint md <= B62 /\
      (W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se + W64.to_sint md * N_256) %% B62 = 0 /\
      W64.to_sint md =
        (if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
        (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v -
        ((W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se) * P256_N_INV62 +
         ((if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
          (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v)) %% B62
    ).
    + exists* sd, se, u, v; elim* => d0 e0 u0 v0.
      ecall (p256_fn_sg62_calc_m_call d0 e0 u0 v0).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hwff [hwfg [hwfd [hwfe [hvf [hvg [hbd [hbe [hmd [hme [hdz [hu [hv huv]]]]]]]]]]]]]]]] /=.
      split; [rewrite hwfd hwfe huv /=; by split; [exact hbd | exact hbe] |].
      move=> _ r_m [hrm1 [hrm2 hrm3]].
      rewrite /ms10 /st9 hmem hsout hvf hvg hmd hme /=.
      by split; [exact hwff | split; [exact hwfg | split; [exact hwfd | split; [exact hwfe | split; [exact hu | split; [exact hv | split; [exact huv | split; [exact hbd | split; [exact hbe | split; [exact hdz | split; [exact hrm1 | split; [exact hrm2 | exact hrm3]]]]]]]]]]]].
    seq 1 : (
      Glob.mem = m0 /\ s_outp = rp0 /\
      wf5s sf /\ wf5s sg /\ wf5s snd /\
      val5s_arr sf = st9.`2 /\ val5s_arr sg = st9.`3 /\
      s_u = u /\ s_v = v /\
      W64.to_sint u = ms10.`4 /\ W64.to_sint v = ms10.`5 /\
      `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
      -2 * N_256 < val5s_arr snd < N_256 /\
      (val5s_arr snd * a_c) %% N_256 = st_f.`2 %% N_256 /\
      (a_c = 0 => val5s_arr snd = 0)
    ).
    + exists* sd, se, u, v, md; elim* => d0 e0 u0 v0 m0w.
      ecall (p256_fn_sg62_lin3_n_call d0 e0 u0 v0 m0w).
      skip => &hr [[-> [-> [-> [-> ->]]]] [hmem [hsout [hwff [hwfg [hwfd [hwfe [hvf [hvg [hsu [hsv [hu [hv [huv [hbd [hbe [hmd [hme [hdz [hm_bd [hm_div hm_eq]]]]]]]]]]]]]]]]]]]]] /=.
      split; [by split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | split; [exact huv | split; [exact hm_bd | split; [exact hm_div | exact hm_eq]]]]]]] |].
      move=> _ r_nd [hrw [hrbd [hrmod hrz]]].
      split; [exact hmem | split; [exact hsout | split; [exact hwff | split; [exact hwfg | split; [exact hrw |]]]]].
      split; [exact hvf | split; [exact hvg | split; [exact hsu | split; [exact hsv | split; [exact hu | split; [exact hv | split; [exact huv |]]]]]]].
      split; [exact hrbd | split].
      * have hmod_B : (B62 * (val5s_arr r_nd * a_c)) %% N_256 = (B62 * st_f.`2) %% N_256.
        - have ->: B62 * (val5s_arr r_nd * a_c) = (B62 * val5s_arr r_nd) * a_c by ring.
          rewrite -modzMml hrmod modzMml.
          have ->: (W64.to_sint u{hr} * val5s_arr sd{hr} + W64.to_sint v{hr} * val5s_arr se{hr}) * a_c
                 = W64.to_sint u{hr} * (val5s_arr sd{hr} * a_c) + W64.to_sint v{hr} * (val5s_arr se{hr} * a_c) by ring.
          rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint u{hr})) -(modzMmr (W64.to_sint v{hr})) hmd hme modzMmr modzMmr modzDml modzDmr.
          have ->: W64.to_sint u{hr} * st9.`2 + W64.to_sint v{hr} * st9.`3 = ms10.`4 * st9.`2 + ms10.`5 * st9.`3
            by rewrite hu hv.
          by rewrite hms10_l1 (_ : ms10.`2 = st_f.`2) 1:/# /B62; ring.
        exact (cancel_B62_mod N_256 (val5s_arr r_nd * a_c) st_f.`2 N_256_pos N_256_odd hmod_B).
      * move=> hac0; apply hrz; split; [exact (hdz hac0) |].
        have h10g0 := divstep_mat_n_g0 62 st9.`1 N_256 1 _.
        - done.
        have [hst9_f hst9_g] : st9.`2 = N_256 /\ st9.`3 = 0
          by rewrite /st9 hac0; apply (divstep_n_g0_f 558 (-1) N_256 _ N_256_odd); done.
        rewrite hv; move: h10g0; rewrite /ms10 hst9_f hst9_g => /= -> /#.
    (* Final f = fn_sg62_lin2(sf, sg, u, v): stmts 18..20 = 3 stmts *)
    seq 3 : (
      Glob.mem = m0 /\ s_outp = rp0 /\
      wf5s snd /\ wf5s snf /\
      val5s_arr snf = st_f.`2 /\
      -2 * N_256 < val5s_arr snd < N_256 /\
      (val5s_arr snd * a_c) %% N_256 = st_f.`2 %% N_256 /\
      (a_c = 0 => val5s_arr snd = 0)
    ).
    + exists* sf, sg, s_u, s_v; elim* => f0 g0 u0 v0.
      ecall (p256_fn_sg62_lin2_call f0 g0 u0 v0 st_f.`2).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hwff [hwfg [hwnd [hvf [hvg [hsu [hsv [hu [hv [huv [hdbd [hdm hdz]]]]]]]]]]]]]]] /=.
      rewrite hwff hwfg hsu hsv huv hf_bnd10 /=.
      split.
      * rewrite hu hv hvf hvg hms10_l1 (_ : ms10.`2 = st_f.`2) 1:/# /B62; ring.
      * move=> _ rnf [hrw hrval]; rewrite hmem hsout hwnd hrw hrval hdm /=; by split; [exact hdbd | exact hdz].
    (* Step 1: if d < 0, d += n => (-n, n): stmts 21..60 = 40 stmts *)
    seq 40 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ m62 = M62 /\
      wf5s snf /\ val5s_arr snf = st_f.`2 /\
      W64.to_uint d0 < B62 /\ W64.to_uint d1 < B62 /\ W64.to_uint d2 < B62 /\ W64.to_uint d3 < B62 /\
      -256 <= W64.to_sint d4 <= 255 /\
      -N_256 < val5s d0 d1 d2 d3 d4 < N_256 /\
      exists d_raw, -2 * N_256 < d_raw < N_256 /\
        (d_raw * a_c) %% N_256 = st_f.`2 %% N_256 /\
        val5s d0 d1 d2 d3 d4 = d_raw + (if d_raw < 0 then N_256 else 0) /\
        (a_c = 0 => val5s d0 d1 d2 d3 d4 = 0)
    ).
    + wp; skip => &hr [hmem [hsout [hwnd [hwnf [hvf [hdbd [hdm hdz]]]]]]] /=.
      move: hwnd => [hd_lt hd4].
      have hd0b : W64.to_uint snd{hr}.[0] < B62 by apply hd_lt.
      have hd1b : W64.to_uint snd{hr}.[1] < B62 by apply hd_lt.
      have hd2b : W64.to_uint snd{hr}.[2] < B62 by apply hd_lt.
      have hd3b : W64.to_uint snd{hr}.[3] < B62 by apply hd_lt.
      have hm0' : W64.to_uint (W64.of_int P256_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
      have hm1' : W64.to_uint (W64.of_int P256_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
      have hm2' : W64.to_uint (W64.of_int P256_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
      have hm3' : W64.to_uint (W64.of_int P256_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
      have hm4' : 0 <= W64.to_sint (W64.of_int P256_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
      have hca := cond_add_mod5s_spec snd{hr}.[0] snd{hr}.[1] snd{hr}.[2] snd{hr}.[3] snd{hr}.[4]
                    (W64.of_int P256_N_L0) (W64.of_int P256_N_L1) (W64.of_int P256_N_L2) (W64.of_int P256_N_L3) (W64.of_int P256_N_L4)
                    _ hd0b hd1b hd2b hd3b hd4 hm0' hm1' hm2' hm3' hm4' _.
      * by rewrite N_256_5limbs N_256_pos N_256_lt_W4.
      * by rewrite N_256_5limbs -/(val5s_arr snd{hr}); smt().
      have hM62_val : M62 = W64.of_int 4611686018427387903 by rewrite /M62 /M62_int.
      move: hca; rewrite N_256_5limbs hM62_val /= => -[hl0 [hl1 [hl2 [hl3 [hl4 hval1]]]]].
      have hd1_bd : -N_256 < val5s_arr snd{hr} + (if val5s_arr snd{hr} < 0 then N_256 else 0) < N_256 by smt().
      rewrite /val5s_arr in hd1_bd.
      split; [exact hmem | split; [exact hsout | split; [exact hwnf | split; [exact hvf |]]]].
      split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
      split; [apply (val5s_top_bound_tight _ _ _ _ _ N_256 hl0 hl1 hl2 hl3 N_256_pos N_256_lt_W4); rewrite hval1; exact hd1_bd |].
      split; [rewrite hval1; exact hd1_bd |].
      exists (val5s snd{hr}.[0] snd{hr}.[1] snd{hr}.[2] snd{hr}.[3] snd{hr}.[4]); split; [exact hdbd | split; [exact hdm | split; [exact hval1 |]]].
      by move=> hac0; rewrite hval1; move: (hdz hac0); rewrite /val5s_arr => -> /=.
    (* Step 2: if f < 0, d = -d => (-n, n): stmts 61..98 = 38 stmts *)
    seq 38 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ m62 = M62 /\
      W64.to_uint d0 < B62 /\ W64.to_uint d1 < B62 /\ W64.to_uint d2 < B62 /\ W64.to_uint d3 < B62 /\
      -256 <= W64.to_sint d4 <= 255 /\
      -N_256 < val5s d0 d1 d2 d3 d4 < N_256 /\
      exists d_raw, -2 * N_256 < d_raw < N_256 /\
        (d_raw * a_c) %% N_256 = st_f.`2 %% N_256 /\
        val5s d0 d1 d2 d3 d4 = (if st_f.`2 < 0 then -(d_raw + (if d_raw < 0 then N_256 else 0))
                                else d_raw + (if d_raw < 0 then N_256 else 0)) /\
        (a_c = 0 => val5s d0 d1 d2 d3 d4 = 0)
    ).
    + wp; skip => &hr [hmem [hsout [hm62 [hwnf [hvf [hl0 [hl1 [hl2 [hl3 [hl4 [hd1_bd [d_raw [hdr_bd [hmd [hd1_eq hd1_z]]]]]]]]]]]]]]] /=.
      have hcneg := cond_neg5s_spec d0{hr} d1{hr} d2{hr} d3{hr} d4{hr} hl0 hl1 hl2 hl3 hl4.
      rewrite w64_of_int_zero in hcneg; move: hcneg => /=; move=> [hng0 [hng1 [hng2 [hng3 [hng4 hngv]]]]].
      have hmask : snf{hr}.[4] `|>>` W8.of_int 63 = (if st_f.`2 < 0 then W64.onew else W64.zero)
        by rewrite sar63_mask (val5s_sign snf{hr} hwnf) hvf.
      have hms : snf{hr}.[4] `|>>` W8.of_int 63 = W64.onew \/ snf{hr}.[4] `|>>` W8.of_int 63 = W64.zero
        by rewrite hmask; case (st_f.`2 < 0).
      rewrite hm62 !(cselect_word_eq _ _ _ hms) hmask.
      split; [exact hmem | split; [exact hsout | split; [done |]]].
      case (st_f.`2 < 0) => [hfneg /= | hfpos /=].
      * split; [exact hng0 | split; [exact hng1 | split; [exact hng2 | split; [exact hng3 |]]]].
        split; [apply (val5s_top_bound_tight _ _ _ _ _ N_256 hng0 hng1 hng2 hng3 N_256_pos N_256_lt_W4); rewrite hngv; smt() |].
        split; [rewrite hngv; smt() |].
        exists d_raw; split; [exact hdr_bd | split; [exact hmd | split; [by rewrite hngv hd1_eq |]]].
        move=> hac0; have := hg0_eq hac0; smt(N_256_pos).
      * have hzo : (W64.zero = W64.onew) = false by rewrite eq_iff; split => //; rewrite W64.wordP => h; have := h 0 _; [done | by rewrite W64.zerowE // W64.onewE].
        rewrite hzo /=.
        split; [exact hl0 | split; [exact hl1 | split; [exact hl2 | split; [exact hl3 |]]]].
        split; [exact hl4 | split; [exact hd1_bd |]].
        exists d_raw; split; [exact hdr_bd | split; [exact hmd | split; [exact hd1_eq | exact hd1_z]]].
    (* Step 3 + Pack + Store: stmts 99..160 = 62 stmts *)
    wp; skip => &hr [hmem [hsout [hm62 [hl0 [hl1 [hl2 [hl3 [hl4 [hd2_bd [d_raw [hdr_bd [hmd2 [hd2_eq hd2_z]]]]]]]]]]]]] /=.
    have hm0' : W64.to_uint (W64.of_int P256_N_L0) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hm1' : W64.to_uint (W64.of_int P256_N_L1) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hm2' : W64.to_uint (W64.of_int P256_N_L2) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hm3' : W64.to_uint (W64.of_int P256_N_L3) < B62 by rewrite W64.of_uintK W64_mod /W /B62.
    have hm4' : 0 <= W64.to_sint (W64.of_int P256_N_L4) <= 255 by rewrite W64.to_sintE W64.of_uintK /W64.smod /=.
    have hl4_le : -512 <= W64.to_sint d4{hr} <= 255 by smt().
    have hca2 := cond_add_mod5s_spec d0{hr} d1{hr} d2{hr} d3{hr} d4{hr}
                   (W64.of_int P256_N_L0) (W64.of_int P256_N_L1) (W64.of_int P256_N_L2) (W64.of_int P256_N_L3) (W64.of_int P256_N_L4)
                   _ hl0 hl1 hl2 hl3 hl4_le hm0' hm1' hm2' hm3' hm4' _.
    * by rewrite N_256_5limbs N_256_pos N_256_lt_W4.
    * by rewrite N_256_5limbs; smt().
    rewrite N_256_5limbs in hca2; move: hca2 => /=.
    rewrite hm62.
    pose mask3 := d4{hr} `|>>` W8.of_int 63.
    pose c3_0 := d0{hr} + (W64.of_int P256_N_L0 `&` mask3).
    pose r3_0 := c3_0 `&` M62.
    pose c3_1 := (c3_0 `>>` W8.of_int 62) + d1{hr} + (W64.of_int P256_N_L1 `&` mask3).
    pose r3_1 := c3_1 `&` M62.
    pose c3_2 := (c3_1 `>>` W8.of_int 62) + d2{hr} + (W64.of_int P256_N_L2 `&` mask3).
    pose r3_2 := c3_2 `&` M62.
    pose c3_3 := (c3_2 `>>` W8.of_int 62) + d3{hr} + (W64.of_int P256_N_L3 `&` mask3).
    pose r3_3 := c3_3 `&` M62.
    pose r3_4 := d4{hr} + (c3_3 `>>` W8.of_int 62) + (W64.of_int P256_N_L4 `&` mask3).
    move=> [ho0 [ho1 [ho2 [ho3 [ho4 hvo]]]]].
    have hnorm := safegcd_final_norm_spec N_256 d_raw st_f.`2 N_256_pos _ hf_sign_nz; [smt() |].
    move: hnorm => /=; move=> [hnorm_bd hnorm_mod].
    have hv3_eq : val5s r3_0 r3_1 r3_2 r3_3 r3_4
                = (let d1 = d_raw + (if d_raw < 0 then N_256 else 0) in
                   let d2 = if st_f.`2 < 0 then -d1 else d1 in
                   d2 + (if d2 < 0 then N_256 else 0))
      by rewrite hvo hd2_eq.
    have ho4_pos : 0 <= W64.to_sint r3_4 <= 255.
    * apply (val5s_top_bound_nneg r3_0 r3_1 r3_2 r3_3 r3_4 N_256 ho0 ho1 ho2 ho3 N_256_pos N_256_lt_W4).
      by rewrite hv3_eq; exact hnorm_bd.
    have hpack := pack5to4_spec r3_0 r3_1 r3_2 r3_3 r3_4 ho0 ho1 ho2 ho3 ho4_pos.
    rewrite !protect_64E hmem hsout ?ptr_add_0 ?ptr_add_small //=.
    pose w0 := r3_0 `|` (r3_1 `<<` W8.of_int 62).
    pose w1 := (r3_1 `>>` W8.of_int 2) `|` (r3_2 `<<` W8.of_int 60).
    pose w2 := (r3_2 `>>` W8.of_int 4) `|` (r3_3 `<<` W8.of_int 58).
    pose w3 := (r3_3 `>>` W8.of_int 6) `|` (r3_4 `<<` W8.of_int 56).
    have hst_mem :
      storeW64
        (storeW64
          (storeW64
            (storeW64 m0 (W64.to_uint rp0) w0)
            (W64.to_uint rp0 + 8) w1)
          (W64.to_uint rp0 + 16) w2)
        (W64.to_uint rp0 + 24) w3 = store4 m0 rp0 w0 w1 w2 w3
      by rewrite /store4.
    move: hpack => /= hpack.
    rewrite -/(w0) -/(w1) -/(w2) -/(w3) hst_mem store4_val // hpack hv3_eq /=.
    split; [exact hnorm_bd |].
    split.
    * rewrite -ha_c; split => [hac0 | hacnz].
      - have hd20 : (if st_f.`2 < 0 then -(d_raw + (if d_raw < 0 then N_256 else 0))
                     else d_raw + (if d_raw < 0 then N_256 else 0)) = 0
          by rewrite -hd2_eq (hd2_z hac0).
        by rewrite hd20 /=.
      - have hfin := safegcd_prime_final N_256 a_c (-1) N_256 a_c st_f.`2 620 _ prime_N_256 N_256_odd _ _ hterm;
          [done | smt() | done |].
        move: hnorm_bd hnorm_mod => /= hnorm_bd' hnorm_mod'.
        apply (safegcd_inv_conclude N_256 a_c d_raw st_f.`2 _ prime_N_256 _ hfin hmd2 hnorm_bd' hnorm_mod');
          smt().
    * move=> j hj; exact (store4_frame m0 rp0 w0 w1 w2 w3 j hj).
  (* Outer loop invariant across 9 batches of 62 divsteps *)
  - while (
      Glob.mem = m0 /\ s_outp = rp0 /\
      0 <= W64.to_uint batch <= 9 /\
      s_batch = batch /\
      loop_b = (W64.zero \ult batch) /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      let k = 62 * (9 - W64.to_uint batch) in
      let st = divstep_n k (-1) N_256 a_c in
      W64.to_sint s_zeta = st.`1 /\
      val5s_arr sf = st.`2 /\
      val5s_arr sg = st.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\
      -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0)
    ); last by skip => //=.
    exists* batch; elim* => b_w.
    pose b := 9 - W64.to_uint b_w.
    pose st := divstep_n (62 * b) (-1) N_256 a_c.
    pose ms := divstep_mat_n 62 st.`1 st.`2 st.`3 1.
    pose st' := divstep_n (62 * (b + 1)) (-1) N_256 a_c.
    (* Inside loop body: 80 statements split 5 + 14 + 1 + 9 + 1 + 23 + 3 + 24 = 80 *)
    seq 5 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      W64.to_sint zeta_0 = ms.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      W64.to_sint u = ms.`4 /\ W64.to_sint v = ms.`5 /\
      W64.to_sint q = ms.`6 /\ W64.to_sint r = ms.`7 /\
      `|W64.to_sint u| + `|W64.to_sint v| <= B62 /\
      `|W64.to_sint q| + `|W64.to_sint r| <= B62
    ).
    + ecall (p256_fn_safegcd62_divsteps_half_call st.`1 st.`2 st.`3).
      wp; skip => &hr [hbweq [[hmem [hsout [hbat [hsbat [hloop [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme hdz]]]]]]]]]]]]]]]] hcond]] /=.
      have hb_pos : 1 <= W64.to_uint batch{hr} by move: hcond; rewrite hloop W64.ultE W64.to_uint0; smt().
      have hb_w_bd : 0 <= b <= 8 by rewrite /b hbweq; smt().
      have hf_odd : st.`2 %% 2 <> 0 by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) N_256 a_c _ N_256_odd); smt().
      have hz_bd : `|st.`1| <= 1000 by have h := divstep_n_z_bound (62 * b) (-1) N_256 a_c _; [smt() | smt()].
      split; [split; [exact hf_odd | split; [exact hz_bd | by rewrite /st /b hbweq hz -(val5s_mod_B62 sf{hr} hwff) -(val5s_mod_B62 sg{hr} hwfg) hvf hvg !modz_mod /=]] |].
      move=> _ r_ds [hr1 [hr2 [hr3 [hr4 [hr5 [huv hqr]]]]]].
      have hb_w_19 : 1 <= W64.to_uint batch{hr} <= 9 by smt().
      rewrite huv hqr /ms hr1 hr2 hr3 hr4 hr5.
      rewrite /st /b hbweq hsbat hmem hsout hwff hwfg hwfd hwfe hvf hvg hmd hme /=.
      by split; [exact hb_w_19 | split; [exact hbd | split; [exact hbe | exact hdz]]].
    (* Check loop statements 6..19 = 14 stmts ending at md <@ calc_m *)
    seq 14 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\
      W64.to_sint s_zeta = ms.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      s_u = u /\ s_v = v /\
      W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
      `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
      -2 * B62 + 1 <= W64.to_sint md <= B62 /\
      (W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se + W64.to_sint md * N_256) %% B62 = 0 /\
      W64.to_sint md =
        (if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
        (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v -
        ((W64.to_sint u * val5s_arr sd + W64.to_sint v * val5s_arr se) * P256_N_INV62 +
         ((if val5s_arr sd < 0 then 1 else 0) * W64.to_sint u +
          (if val5s_arr se < 0 then 1 else 0) * W64.to_sint v)) %% B62
    ).
    + exists* sd, se, u, v; elim* => d0 e0 u0 v0.
      ecall (p256_fn_sg62_calc_m_call d0 e0 u0 v0).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme [hdz [hu [hv [hq [hr_s [huv hqr]]]]]]]]]]]]]]]]]]]]]] /=.
      split; [rewrite hwfd hwfe huv /=; by split; [exact hbd | exact hbe] |].
      move=> _ r_m [hrm1 [hrm2 hrm3]].
      rewrite hmem hsout hsb hz hvf hvg hmd hme /=.
      by split; [exact hb_bd | split; [exact hwff | split; [exact hwfg | split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | split; [exact hdz | split; [exact hu | split; [exact hv | split; [exact hq | split; [exact hr_s | split; [exact huv | split; [exact hqr | split; [exact hrm1 | split; [exact hrm2 | exact hrm3]]]]]]]]]]]]]]]].
    (* Stmt 20: snd <@ fn_sg62_lin3_n *)
    seq 1 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snd /\
      W64.to_sint s_zeta = ms.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
      `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
      -2 * N_256 < val5s_arr snd < N_256 /\
      (val5s_arr snd * a_c) %% N_256 = st'.`2 %% N_256 /\
      (a_c = 0 => val5s_arr snd = 0)
    ).
    + exists* sd, se, u, v, md; elim* => d0 e0 u0 v0 m0w.
      ecall (p256_fn_sg62_lin3_n_call d0 e0 u0 v0 m0w).
      skip => &hr [[-> [-> [-> [-> ->]]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwfd [hwfe [hz [hvf [hvg [hbd [hbe [hmd [hme [hdz [hsu [hsv [hu [hv [hq [hr_s [huv [hqr [hm_bd [hm_div hm_eq]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
      have hb_w_bd : 0 <= b <= 8 by rewrite /b; smt().
      have hms_spec := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
        [done | done | by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) N_256 a_c _ N_256_odd); smt() |].
      move: hms_spec => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 [hms_l2 [hms_b1 hms_b2]]]].
      have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
        by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; smt().
      split; [by split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | split; [rewrite -hsu -hsv; exact huv | split; [exact hm_bd | split; [exact hm_div | exact hm_eq]]]]]]] |].
      move=> _ r_nd [hrw [hrbd [hrmod hrz]]].
      rewrite huv hqr hmem hsout hsb hwff hwfg hwfd hwfe hrw hz hvf hvg hmd hme hu hv hq hr_s /=.
      split; [exact hb_bd | split; [exact hbd | split; [exact hbe | split; [exact hdz | split; [exact hrbd |]]]]].
      split.
      * have hmod_B : (B62 * (val5s_arr r_nd * a_c)) %% N_256 = (B62 * st'.`2) %% N_256.
        - have ->: B62 * (val5s_arr r_nd * a_c) = (B62 * val5s_arr r_nd) * a_c by ring.
          rewrite -modzMml hrmod modzMml.
          have ->: (W64.to_sint u{hr} * val5s_arr sd{hr} + W64.to_sint v{hr} * val5s_arr se{hr}) * a_c
                 = W64.to_sint u{hr} * (val5s_arr sd{hr} * a_c) + W64.to_sint v{hr} * (val5s_arr se{hr} * a_c) by ring.
          rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint u{hr})) -(modzMmr (W64.to_sint v{hr})) hmd hme modzMmr modzMmr modzDml modzDmr.
          have ->: W64.to_sint u{hr} * st.`2 + W64.to_sint v{hr} * st.`3 = ms.`4 * st.`2 + ms.`5 * st.`3
            by rewrite -hsu hu -hsv hv.
          by rewrite hms_l1 (_ : ms.`2 = st'.`2) 1:/# /B62; ring.
        exact (cancel_B62_mod N_256 (val5s_arr r_nd * a_c) st'.`2 N_256_pos N_256_odd hmod_B).
      * move=> hac0; apply hrz; split; [exact (hdz hac0) |].
        have h10g0 := divstep_mat_n_g0 62 st.`1 N_256 1 _; [done |].
        have [hst0_f hst0_g] : st.`2 = N_256 /\ st.`3 = 0
          by rewrite /st hac0; apply (divstep_n_g0_f (62 * b) (-1) N_256 _ N_256_odd); smt().
        rewrite -hsv hv; move: h10g0; rewrite /ms hst0_f hst0_g => /= -> /#.
    (* Stmts 21..29 = 9 stmts ending at me <@ calc_m *)
    seq 9 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snd /\
      W64.to_sint s_zeta = ms.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0) /\
      W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
      s_q = q /\ s_r = r /\
      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
      `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
      -2 * N_256 < val5s_arr snd < N_256 /\
      (val5s_arr snd * a_c) %% N_256 = st'.`2 %% N_256 /\
      (a_c = 0 => val5s_arr snd = 0) /\
      -2 * B62 + 1 <= W64.to_sint me <= B62 /\
      (W64.to_sint q * val5s_arr sd + W64.to_sint r * val5s_arr se + W64.to_sint me * N_256) %% B62 = 0 /\
      W64.to_sint me =
        (if val5s_arr sd < 0 then 1 else 0) * W64.to_sint q +
        (if val5s_arr se < 0 then 1 else 0) * W64.to_sint r -
        ((W64.to_sint q * val5s_arr sd + W64.to_sint r * val5s_arr se) * P256_N_INV62 +
         ((if val5s_arr sd < 0 then 1 else 0) * W64.to_sint q +
          (if val5s_arr se < 0 then 1 else 0) * W64.to_sint r)) %% B62
    ).
    + exists* sd, se, s_q, s_r; elim* => d0 e0 q0 r0.
      ecall (p256_fn_sg62_calc_m_call d0 e0 q0 r0).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwfd [hwfe [hwnd [hz [hvf [hvg [hbd [hbe [hmd [hme [hdz [hu [hv [hq [hr_s [huv [hqr [hndbd [hndm hndz]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
      split; [rewrite hwfd hwfe hqr /=; by split; [exact hbd | exact hbe] |].
      move=> _ r_m [hrm1 [hrm2 hrm3]].
      rewrite hmem hsout hsb hz hvf hvg hmd hme /=.
      by split; [exact hb_bd | split; [exact hwff | split; [exact hwfg | split; [exact hwfd | split; [exact hwfe | split; [exact hwnd | split; [exact hbd | split; [exact hbe | split; [exact hdz | split; [exact hu | split; [exact hv | split; [exact hq | split; [exact hr_s | split; [exact huv | split; [exact hqr | split; [exact hndbd | split; [exact hndm | split; [exact hndz | split; [exact hrm1 | split; [exact hrm2 | exact hrm3]]]]]]]]]]]]]]]]]]]].
    (* Stmt 30: sne <@ fn_sg62_lin3_n *)
    seq 1 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s snd /\ wf5s sne /\
      W64.to_sint s_zeta = ms.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      W64.to_sint s_u = ms.`4 /\ W64.to_sint s_v = ms.`5 /\
      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
      `|W64.to_sint s_u| + `|W64.to_sint s_v| <= B62 /\
      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
      -2 * N_256 < val5s_arr snd < N_256 /\ -2 * N_256 < val5s_arr sne < N_256 /\
      (val5s_arr snd * a_c) %% N_256 = st'.`2 %% N_256 /\
      (val5s_arr sne * a_c) %% N_256 = st'.`3 %% N_256 /\
      (a_c = 0 => val5s_arr snd = 0)
    ).
    + exists* sd, se, q, r, me; elim* => d0 e0 q0 r0 m0w.
      ecall (p256_fn_sg62_lin3_n_call d0 e0 q0 r0 m0w).
      skip => &hr [[-> [-> [-> [-> ->]]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwfd [hwfe [hwnd [hz [hvf [hvg [hbd [hbe [hmd [hme [hdz [hu [hv [hsq [hsr [hq [hr_s [huv [hqr [hndbd [hndm [hndz [hm_bd [hm_div hm_eq]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]] /=.
      have hb_w_bd : 0 <= b <= 8 by rewrite /b; smt().
      have hms_spec := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
        [done | done | by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) N_256 a_c _ N_256_odd); smt() |].
      move: hms_spec => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 [hms_l2 [hms_b1 hms_b2]]]].
      have hst'_eq : (ms.`1, ms.`2, ms.`3) = st'
        by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; smt().
      split; [by split; [exact hwfd | split; [exact hwfe | split; [exact hbd | split; [exact hbe | split; [rewrite -hsq -hsr; exact hqr | split; [exact hm_bd | split; [exact hm_div | exact hm_eq]]]]]]] |].
      move=> _ r_ne [hrw [hrbd [hrmod _]]].
      rewrite huv hqr hmem hsout hsb hwff hwfg hwnd hrw hz hvf hvg hu hv hq hr_s hndm /=.
      split; [exact hb_bd | split; [exact hndbd | split; [exact hrbd | split; [| exact hndz]]]].
      have hmod_B : (B62 * (val5s_arr r_ne * a_c)) %% N_256 = (B62 * st'.`3) %% N_256.
      * have ->: B62 * (val5s_arr r_ne * a_c) = (B62 * val5s_arr r_ne) * a_c by ring.
        rewrite -modzMml hrmod modzMml.
        have ->: (W64.to_sint q{hr} * val5s_arr sd{hr} + W64.to_sint r{hr} * val5s_arr se{hr}) * a_c
               = W64.to_sint q{hr} * (val5s_arr sd{hr} * a_c) + W64.to_sint r{hr} * (val5s_arr se{hr} * a_c) by ring.
        rewrite -modzDml -modzDmr -(modzMmr (W64.to_sint q{hr})) -(modzMmr (W64.to_sint r{hr})) hmd hme modzMmr modzMmr modzDml modzDmr.
        have ->: W64.to_sint q{hr} * st.`2 + W64.to_sint r{hr} * st.`3 = ms.`6 * st.`2 + ms.`7 * st.`3
          by rewrite -hsq hq -hsr hr_s.
        by rewrite hms_l2 (_ : ms.`3 = st'.`3) 1:/# /B62; ring.
      exact (cancel_B62_mod N_256 (val5s_arr r_ne * a_c) st'.`3 N_256_pos N_256_odd hmod_B).
    (* Stmts 31..53 = 23 stmts ending at snf <@ fn_sg62_lin2 *)
    seq 23 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sf /\ wf5s sg /\ wf5s sd /\ wf5s se /\ wf5s snf /\
      W64.to_sint s_zeta = st'.`1 /\
      val5s_arr sf = st.`2 /\ val5s_arr sg = st.`3 /\
      val5s_arr snf = st'.`2 /\
      W64.to_sint s_q = ms.`6 /\ W64.to_sint s_r = ms.`7 /\
      `|W64.to_sint s_q| + `|W64.to_sint s_r| <= B62 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st'.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st'.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0)
    ).
    + exists* sf, sg, s_u, s_v; elim* => f0 g0 u0 v0.
      ecall (p256_fn_sg62_lin2_call f0 g0 u0 v0 st'.`2).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwnd [hwne [hz [hvf [hvg [hu [hv [hq [hr_s [huv [hqr [hndbd [hnebd [hndm [hnem hndz]]]]]]]]]]]]]]]]]]]]]] /=.
      have hb_w_bd : 0 <= b <= 8 by rewrite /b; smt().
      have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
        [done | by [] | by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) N_256 a_c _ N_256_odd); smt() |].
      move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 [hms_l2 [hms_b1 hms_b2]]]].
      have hmax := divstep_n_max_bound (62 * (b + 1)) N_256 (-1) N_256 a_c _ _ _ _ N_256_odd;
        [smt() | smt(N_256_pos) | smt(N_256_pos) | smt() |].
      have hst'_eq : (ms.`1, ms.`2, ms.`3) = st' by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; smt().
      split; [rewrite hwff hwfg huv /=; split; [rewrite hu hv hvf hvg hms_l1 (_ : ms.`2 = st'.`2) 1:/# /B62; ring | rewrite /st'; smt()] |].
      move=> _ r_nf [hnfw hnfv].
      have hsd_eq : sd{hr}.[0 <- snd{hr}.[0]].[1 <- snd{hr}.[1]].[2 <- snd{hr}.[2]].[3 <- snd{hr}.[3]].[4 <- snd{hr}.[4]] = snd{hr}
        by apply array5_eq5; rewrite !get_setE //.
      have hse_eq : se{hr}.[0 <- sne{hr}.[0]].[1 <- sne{hr}.[1]].[2 <- sne{hr}.[2]].[3 <- sne{hr}.[3]].[4 <- sne{hr}.[4]] = sne{hr}
        by apply array5_eq5; rewrite !get_setE //.
      rewrite hqr hmem hsout hsb hwff hwfg hsd_eq hse_eq hwnd hwne hnfw hz (_ : ms.`1 = st'.`1) 1:/# hvf hvg hnfv hq hr_s hndm hnem /=.
      by split; [exact hb_bd | split; [exact hndbd | split; [exact hnebd | exact hndz]]].
    (* Stmts 54..56 = 3 stmts ending at sng <@ fn_sg62_lin2 *)
    seq 3 : (
      Glob.mem = m0 /\ s_outp = rp0 /\ s_batch = b_w /\ 1 <= W64.to_uint b_w <= 9 /\
      wf5s sd /\ wf5s se /\ wf5s snf /\ wf5s sng /\
      W64.to_sint s_zeta = st'.`1 /\
      val5s_arr snf = st'.`2 /\ val5s_arr sng = st'.`3 /\
      -2 * N_256 < val5s_arr sd < N_256 /\ -2 * N_256 < val5s_arr se < N_256 /\
      (val5s_arr sd * a_c) %% N_256 = st'.`2 %% N_256 /\
      (val5s_arr se * a_c) %% N_256 = st'.`3 %% N_256 /\
      (a_c = 0 => val5s_arr sd = 0)
    ).
    + exists* sf, sg, s_q, s_r; elim* => f0 g0 q0 r0.
      ecall (p256_fn_sg62_lin2_call f0 g0 q0 r0 st'.`3).
      wp; skip => &hr [[-> [-> [-> ->]]] [hmem [hsout [hsb [hb_bd [hwff [hwfg [hwfd [hwfe [hwnf [hz [hvf [hvg [hnfv [hq [hr_s [hqr [hdbd [hebd [hdm [hem hdz]]]]]]]]]]]]]]]]]]]]] /=.
      have hb_w_bd : 0 <= b <= 8 by rewrite /b; smt().
      have hms_sp := divstep_mat_n_spec 62 st.`1 st.`2 st.`3 1 _ _ _;
        [done | by [] | by rewrite /st; apply (divstep_f_odd_n (62 * b) (-1) N_256 a_c _ N_256_odd); smt() |].
      move: hms_sp => /=; rewrite -/(ms); move=> [hms_dv [hms_l1 [hms_l2 [hms_b1 hms_b2]]]].
      have hmax := divstep_n_max_bound (62 * (b + 1)) N_256 (-1) N_256 a_c _ _ _ _ N_256_odd;
        [smt() | smt(N_256_pos) | smt(N_256_pos) | smt() |].
      have hst'_eq : (ms.`1, ms.`2, ms.`3) = st' by rewrite hms_dv /st' /st (_ : 62 * (b + 1) = 62 * b + 62) 1:/# divstep_n_add //; smt().
      split; [rewrite hwff hwfg hqr /=; split; [rewrite hq hr_s hvf hvg hms_l2 (_ : ms.`3 = st'.`3) 1:/# /B62; ring | rewrite /st'; smt()] |].
      move=> _ r_ng [hngw hngv].
      rewrite hmem hsout hsb hwfd hwfe hwnf hngw hz hnfv hngv hdm hem /=.
      by split; [exact hb_bd | split; [exact hdbd | split; [exact hebd | exact hdz]]].
    (* Stmts 57..80 = 24 stmts: copy snf->sf, sng->sg, decrement batch *)
    + wp; skip => &hr [hmem [hsout [hsb [hb_bd [hwfd [hwfe [hwnf [hwng [hz [hnfv [hngv [hdbd [hebd [hdm [hem hdz]]]]]]]]]]]]]]] /=.
      have hb_w_bd : 1 <= W64.to_uint b_w <= 9 by exact hb_bd.
      have hdec : W64.to_uint (b_w - W64.one) = W64.to_uint b_w - 1.
      * rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1; smt()].
      have hsf_eq : sf{hr}.[0 <- snf{hr}.[0]].[1 <- snf{hr}.[1]].[2 <- snf{hr}.[2]].[3 <- snf{hr}.[3]].[4 <- snf{hr}.[4]] = snf{hr}
        by apply array5_eq5; rewrite !get_setE //.
      have hsg_eq : sg{hr}.[0 <- sng{hr}.[0]].[1 <- sng{hr}.[1]].[2 <- sng{hr}.[2]].[3 <- sng{hr}.[3]].[4 <- sng{hr}.[4]] = sng{hr}
        by apply array5_eq5; rewrite !get_setE //.
      have hk_eq : 62 * (9 - (W64.to_uint b_w - 1)) = 62 * (b + 1)
        by rewrite /b; ring.
      rewrite hsb hdec hsf_eq hsg_eq /=.
      split; [exact hmem | split; [exact hsout | split; [smt() |]]].
      split; [exact hwnf | split; [exact hwng | split; [exact hwfd | split; [exact hwfe |]]]].
      rewrite hk_eq -/(st') hz hnfv hngv hdm hem /=.
      by split; [exact hdbd | split; [exact hebd | exact hdz]].
qed.

lemma sfj_p256_fn_inv_ct_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => load4_val m0 ap0 < N_256 =>
  phoare [ P256_fn_mont.M.sfj_p256_fn_inv_ct :
    Glob.mem = m0 /\ outp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < N_256 /\
    (let a_c = load4_val m0 ap0 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_256 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap ha_lt.
  conseq (: true ==> true) (sfj_p256_fn_inv_ct_hoare m0 rp0 ap0 hrp hap ha_lt) => //.
  exact sfj_p256_fn_inv_ct_ll.
qed.

end section P256FnInv.

