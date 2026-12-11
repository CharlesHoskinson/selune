(* SafeGCD word-level 128-bit MAC/ASR62, 64-bit divsteps, unpack/pack, and normalization *)

require import AllCore IntDiv Ring StdOrder IntMin.
from Jasmin require import JModel_x86.
require import Array4 Array5 Common Primes SafeGCDPoly SafeGCD.

import Ring.IntID IntOrder.

(* Basic W64 algebraic helpers *)
lemma addw_zero_r (w : W64.t) : w + W64.zero = w.
proof.
  apply W64.to_uint_eq; have hw := to_uint_bound w; rewrite /= in hw.
  by rewrite W64.to_uintD W64.to_uint0 /= modz_small; smt().
qed.

lemma addw_zero_l (w : W64.t) : W64.zero + w = w.
proof.
  apply W64.to_uint_eq; have hw := to_uint_bound w; rewrite /= in hw.
  by rewrite W64.to_uintD W64.to_uint0 /= modz_small; smt().
qed.

lemma subw_zero_r (w : W64.t) : w - W64.zero = w.
proof.
  apply W64.to_uint_eq; have hw := to_uint_bound w; rewrite /= in hw.
  by rewrite W64.to_uintD W64.to_uintN W64.to_uint0 /= modz_small; smt().
qed.

lemma xorw_zero_r (w : W64.t) : w `^` W64.zero = w by exact W64.xorw0.

lemma xorw_onew_invw (w : W64.t) : w `^` W64.onew = W64.invw w.
proof. by apply W64.wordP => i hi; smt(W64.xorwE W64.onewE W64.invwE). qed.

lemma neg_zero_eq : - W64.zero = W64.zero.
proof. by apply W64.to_uint_eq; rewrite W64.to_uintN W64.to_uint0 /=. qed.

lemma neg_one_eq : - W64.one = W64.onew.
proof. by apply W64.to_uint_eq; rewrite W64.to_uintN W64.to_uint1 W64.to_uint_onew /=. qed.

lemma w64_of_int_zero : W64.of_int 0 = W64.zero by done.

lemma w64_sint_D (a b : W64.t) (A B : int) :
  W64.to_sint a = A => W64.to_sint b = B =>
  -(W %/ 2) <= A + B <= W %/ 2 - 1 =>
  W64.to_sint (a + b) = A + B.
proof. move=> ha hb hbd; rewrite -ha -hb; apply W64.to_sintD_small; rewrite /= ?pow2_63_val; rewrite /W in hbd; smt(). qed.

lemma w64_sint_B (a b : W64.t) (A B : int) :
  W64.to_sint a = A => W64.to_sint b = B =>
  -(W %/ 2) <= A - B <= W %/ 2 - 1 =>
  W64.to_sint (a - b) = A - B.
proof. move=> ha hb hbd; rewrite -ha -hb; apply W64.to_sintB_small; rewrite /= ?pow2_63_val; rewrite /W in hbd; smt(). qed.

lemma w64_sint_mod_W (x : W64.t) : W64.to_sint x %% W = W64.to_uint x %% W.
proof.
  rewrite W64.to_sintE /W64.smod /=.
  have hx := to_uint_bound x; rewrite /= in hx; rewrite /W; smt(modzDr modz_small).
qed.

lemma w64_to_sint_nneg (w : W64.t) :
  0 <= W64.to_sint w => W64.to_sint w = W64.to_uint w.
proof.
  have hw := to_uint_bound w; rewrite /= in hw.
  rewrite W64.to_sintE /W64.smod /= ?pow2_63_val; smt().
qed.

lemma w64_to_sint_uint_small (w : W64.t) :
  W64.to_uint w < W %/ 2 => W64.to_sint w = W64.to_uint w.
proof.
  have hw := to_uint_bound w; rewrite /= in hw.
  rewrite W64.to_sintE /W64.smod /= ?pow2_63_val /W; smt().
qed.

(* 1. Narrowing 128-bit accumulator to signed 64-bit word *)
lemma wdwords_lo_fits_sint (hi lo : W64.t) :
  -(W %/ 2) <= W64.wdwords hi lo <= W %/ 2 - 1 =>
  W64.to_sint lo = W64.wdwords hi lo.
proof.
  rewrite /W64.wdwords ?W64_mod /W => hbd.
  have hlo := to_uint_bound lo; rewrite /= in hlo.
  have hhi := W64.to_sint_cmp hi; rewrite /= ?pow2_63_val in hhi.
  by rewrite W64.to_sintE /W64.smod /= ?pow2_63_val; smt().
qed.

(* 2. Signed 64x64->128 multiply (IMUL_64 for P-256 and MULX_64 ss for k1) *)
lemma wdwords_imul (a b : W64.t) :
  W64.wdwords (IMUL_64 a b).`6 (IMUL_64 a b).`7 = W64.to_sint a * W64.to_sint b.
proof.
  have h6 : (IMUL_64 a b).`6 = W64.wmulhs a b by done.
  have h7 : (IMUL_64 a b).`7 = a * b by done.
  rewrite h6 h7 /W64.wmulhs /W64.wdwords ?W64_mod.
  have ha := W64.to_sint_cmp a; have hb := W64.to_sint_cmp b.
  rewrite /= ?pow2_63_val in ha.
  rewrite /= ?pow2_63_val in hb.
  pose P := W64.to_sint a * W64.to_sint b.
  have hP_bd : `|P| <= 9223372036854775808 * 9223372036854775808.
  - rewrite /P normrM; apply (ler_trans (9223372036854775808 * `|W64.to_sint b|));
      [apply ler_wpmul2r | apply ler_wpmul2l]; smt().
  pose Q := P %/ W.
  have hQ_bd : -(W %/ 2) <= Q <= W %/ 2 - 1 by rewrite /Q /W; smt().
  have hq_eq : W64.to_sint (W64.of_int Q) = Q by apply (to_sint_modW Q (W64.of_int Q) hQ_bd) => //.
  rewrite -/Q hq_eq.
  have hlo : W64.to_uint (a * b) = P %% W.
  - rewrite W64.to_uintM ?W64_mod /P.
    have ->: (W64.to_sint a * W64.to_sint b) %% W = ((W64.to_sint a %% W) * (W64.to_sint b %% W)) %% W.
    + smt(modzMml modzMmr modz_mod).
    rewrite (w64_sint_mod_W a) (w64_sint_mod_W b); smt(modzMml modzMmr modz_mod).
  rewrite hlo /Q; have := divz_eq P W; smt().
qed.

lemma wdwords_mul_ss (a b : W64.t) :
  let (hi, lo) = MULX_64 a b in
  let sa = a `|>>` W8.of_int 63 in
  let sb = b `|>>` W8.of_int 63 in
  W64.wdwords (hi - (b `&` sa) - (a `&` sb)) lo = W64.to_sint a * W64.to_sint b.
proof.
  have hsn := wdwords_mul_sn a b.
  move: hsn; case (MULX_64 a b) => hi lo /= hsn.
  pose hi1 := hi - (b `&` (a `|>>` W8.of_int 63)).
  have hsn1 : W64.wdwords hi1 lo = W64.to_sint a * W64.to_uint b by exact hsn.
  have ha := W64.to_sint_cmp a; have hb := W64.to_sint_cmp b.
  rewrite /= ?pow2_63_val in ha.
  rewrite /= ?pow2_63_val in hb.
  have hWpos : 0 < W by rewrite /W.
  case (W64.to_sint b < 0) => [hbn | hbp].
  - have hsb : b `|>>` W8.of_int 63 = W64.onew by rewrite sar63_mask; smt().
    rewrite hsb /= ?andw_onew_r.
    pose H := W64.to_sint hi1 - W64.to_sint a.
    have hb_u : W64.to_sint b = W64.to_uint b - W.
    + rewrite W64.to_sintE /W64.smod /= in hbn.
      rewrite W64.to_sintE /W64.smod /= /W; smt(to_uint_bound).
    have hpeq : H * W + W64.to_uint lo = W64.to_sint a * W64.to_sint b.
    + rewrite /H hb_u.
      have ->: (W64.to_sint hi1 - W64.to_sint a) * W + W64.to_uint lo
             = (W64.to_sint hi1 * W + W64.to_uint lo) - W64.to_sint a * W by ring.
      move: hsn1; rewrite /W64.wdwords ?W64_mod => ->; ring.
    have hlo_bd := to_uint_bound lo; rewrite /= in hlo_bd.
    have hP_bd : `|W64.to_sint a * W64.to_sint b| <= 9223372036854775808 * 9223372036854775808.
    + rewrite normrM; apply (ler_trans (9223372036854775808 * `|W64.to_sint b|));
        [apply ler_wpmul2r | apply ler_wpmul2l]; smt().
    have hHW_lo : W * (-9223372036854775808) < W * H.
    + have ->: W * H = W64.to_sint a * W64.to_sint b - W64.to_uint lo by rewrite -hpeq; ring.
      rewrite /W; smt().
    have hHW_hi : W * H < W * 9223372036854775808.
    + have ->: W * H = W64.to_sint a * W64.to_sint b - W64.to_uint lo by rewrite -hpeq; ring.
      rewrite /W; smt().
    have hH_lo := cancel_pos_lt W (-9223372036854775808) H hWpos hHW_lo.
    have hH_hi := cancel_pos_lt W H 9223372036854775808 hWpos hHW_hi.
    have hH_bd : -(W %/ 2) <= H <= W %/ 2 - 1 by rewrite /W; smt().
    have hhi2_eq : hi1 - a = W64.of_int H.
    + apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN !W64.of_uintK ?W64_mod /H.
      have h1 := w64_sint_mod_W hi1; have ha_m := w64_sint_mod_W a.
      smt(modzDml modzDmr modzNm modz_mod).
    by rewrite /W64.wdwords ?W64_mod (to_sint_modW H (hi1 - a) hH_bd hhi2_eq) hpeq.
  - have hsb : b `|>>` W8.of_int 63 = W64.zero by rewrite sar63_mask; smt().
    have hbu : W64.to_sint b = W64.to_uint b by apply w64_to_sint_nneg; smt().
    by rewrite hsb /= ?andw_zero_r ?subw_zero_r hbu hsn1.
qed.

(* 3. Mod B62 and 62-bit arithmetic right shift (SHRD_64 and shift/or variants) *)
lemma wdwords_mod_B62 (hi lo : W64.t) :
  W64.wdwords hi lo %% B62 = W64.to_uint (lo `&` M62).
proof.
  rewrite /W64.wdwords ?W64_mod W_eq_4_B62 and_M62.
  have ->: W64.to_sint hi * (4 * B62) + W64.to_uint lo
         = W64.to_uint lo + (4 * W64.to_sint hi) * B62 by ring.
  by rewrite modzMDr.
qed.

lemma wdwords_asr62_shift (hi lo : W64.t) :
  W64.wdwords (hi `|>>` W8.of_int 62) ((lo `>>` W8.of_int 62) `|` (hi `<<` W8.of_int 2)) =
  W64.wdwords hi lo %/ B62.
proof.
  have hdisj : (lo `>>` W8.of_int 62) `&` (hi `<<` W8.of_int 2) = W64.zero.
  - rewrite (W64.shr_shrw 62 lo _) 1:// (W64.shl_shlw 2 hi _) 1://.
    by apply W64.shrw_shlw_disjoint => //.
  have hlo_u : W64.to_uint ((lo `>>` W8.of_int 62) `|` (hi `<<` W8.of_int 2)) =
               W64.to_uint (lo `>>` W8.of_int 62) + W64.to_uint (hi `<<` W8.of_int 2).
  - exact (W64.to_uint_orw_disjoint _ _ hdisj).
  have hshr : W64.to_uint (lo `>>` W8.of_int 62) = W64.to_uint lo %/ B62.
  - by rewrite W64.shr_div_le // -B62_exp.
  have hshl : W64.to_uint (hi `<<` W8.of_int 2) = (4 * W64.to_uint hi) %% W.
  - have ->: W64.to_uint (hi `<<` W8.of_int 2) = W64.to_uint (hi `<<<` 2) by rewrite (W64.shl_shlw 2 hi _).
    by rewrite W64.to_uint_shl // W64_mod pow2_2 mulrC.
  have hm_hi : W64.to_uint hi %% B62 = W64.to_sint hi %% B62.
  - rewrite W64.to_sintE /W64.smod /=; have hx := to_uint_bound hi; rewrite /= in hx.
    case (9223372036854775808 <= W64.to_uint hi) => hx1 /=;
      [have ->: W64.to_uint hi - 18446744073709551616 = W64.to_uint hi + (-4) * B62 by rewrite /B62; ring |];
      smt(modzMDr).
  have hmod_hi : (4 * W64.to_uint hi) %% W = 4 * (W64.to_sint hi %% B62).
  - rewrite W_eq_4_B62 -hm_hi.
    have hd := divz_eq (W64.to_uint hi) B62.
    have hr := modz_cmp (W64.to_uint hi) B62 B62_pos.
    have ->: 4 * W64.to_uint hi = 4 * (W64.to_uint hi %% B62) + (W64.to_uint hi %/ B62) * (4 * B62) by rewrite {1}hd; ring.
    by rewrite modzMDr modz_small; smt().
  rewrite /W64.wdwords ?W64_mod sar62_sint hlo_u hshr hshl hmod_hi.
  have hdiv_hi := divz_eq (W64.to_sint hi) B62.
  have hdiv_lo := divz_eq (W64.to_uint lo) B62.
  have hlo_bd := to_uint_bound lo; rewrite /= in hlo_bd.
  have hlo_r := modz_cmp (W64.to_uint lo) B62 B62_pos.
  have ->: W64.to_sint hi %/ B62 * W + (W64.to_uint lo %/ B62 + 4 * (W64.to_sint hi %% B62))
         = 4 * (W64.to_sint hi %/ B62 * B62 + W64.to_sint hi %% B62) + W64.to_uint lo %/ B62.
  - rewrite W_eq_4_B62; ring.
  rewrite -hdiv_hi.
  have ->: W64.to_sint hi * W + W64.to_uint lo
         = (4 * W64.to_sint hi + W64.to_uint lo %/ B62) * B62 + W64.to_uint lo %% B62.
  - rewrite W_eq_4_B62 {1}hdiv_lo; ring.
  have hB_nz : B62 <> 0 by rewrite /B62.
  have hq0 : (W64.to_uint lo %% B62) %/ B62 = 0 by apply divz_small; rewrite /B62; smt().
  by rewrite eq_sym (divzMDl _ _ _ hB_nz) hq0.
qed.

lemma shrd62_eq_or (hi lo : W64.t) :
  (SHRD_64 lo hi (W8.of_int 62)).`6 = (lo `>>` W8.of_int 62) `|` (hi `<<` W8.of_int 2).
proof.
  have hdisj : (lo `>>>` 62) `&` (hi `<<<` 2) = W64.zero by apply W64.shrw_shlw_disjoint => //.
  have h62 : W8.to_uint (W8.of_int 62) = 62 by rewrite W8.of_uintK /=.
  have h1 : (SHRD_64 lo hi (W8.of_int 62)).`6 = (lo `>>>` 62) +^ (hi `<<<` 2).
  - by rewrite /SHRD_64 /W64.SHIFT.rflags_OF /W64.shift_mask h62 /=.
  rewrite h1 -(W64.shr_shrw 62 lo _) 1:// -(W64.shl_shlw 2 hi _) 1://.
  rewrite W64.orw_xorw.
  have hdisj' : (lo `>>` W8.of_int 62) `&` (hi `<<` W8.of_int 2) = W64.zero.
  - by rewrite (W64.shr_shrw 62 lo _) 1:// (W64.shl_shlw 2 hi _) 1:// hdisj.
  by rewrite hdisj' W64.xorw0.
qed.

lemma wdwords_asr62_shrd (hi lo : W64.t) :
  W64.wdwords (hi `|>>` W8.of_int 62) (SHRD_64 lo hi (W8.of_int 62)).`6 =
  W64.wdwords hi lo %/ B62.
proof. by rewrite shrd62_eq_or; exact (wdwords_asr62_shift hi lo). qed.

(* 4. Word-level Wuille md calculation *)
lemma wuille_md_word (M M_inv62 d_val e_val : int)
                     (d e : W64.t Array5.t) (u v : W64.t) :
  0 < M => M %% 2 <> 0 => (M * M_inv62) %% B62 = 1 =>
  0 <= M_inv62 < B62 =>
  -2 * M < d_val < M => -2 * M < e_val < M =>
  wf5s d => wf5s e =>
  val5s_arr d = d_val => val5s_arr e = e_val =>
  `|W64.to_sint u| + `|W64.to_sint v| <= B62 =>
  let sd_m = d.[4] `|>>` W8.of_int 63 in
  let se_m = e.[4] `|>>` W8.of_int 63 in
  let m_init = (u `&` sd_m) + (v `&` se_m) in
  let inv62_w = W64.of_int M_inv62 in
  let d_delta = ((u * d.[0] + v * e.[0]) * inv62_w + m_init) `&` M62 in
  let md = m_init - d_delta in
  let m_init_i = (if d_val < 0 then 1 else 0) * W64.to_sint u + (if e_val < 0 then 1 else 0) * W64.to_sint v in
  let delta0_i = ((W64.to_sint u * d_val + W64.to_sint v * e_val) * M_inv62 + m_init_i) %% B62 in
  W64.to_sint md = m_init_i - delta0_i /\
  -2 * B62 + 1 <= W64.to_sint md <= B62 /\
  (W64.to_sint u * d_val + W64.to_sint v * e_val + W64.to_sint md * M) %% B62 = 0.
proof.
  move=> hM hModd hinv _ hd_bd he_bd hwf_d hwf_e hdv hev huv /=.
  have hw := wuille_de_update_spec M M_inv62 d_val e_val (W64.to_sint u) (W64.to_sint v) hM hModd hinv hd_bd he_bd huv.
  move: hw => /= [_ [hmd_bd [hdiv0 _]]].
  pose m_init_i := (if d_val < 0 then 1 else 0) * W64.to_sint u + (if e_val < 0 then 1 else 0) * W64.to_sint v.
  pose delta0_i := ((W64.to_sint u * d_val + W64.to_sint v * e_val) * M_inv62 + m_init_i) %% B62.
  have hsd : d.[4] `|>>` W8.of_int 63 = (if d_val < 0 then W64.onew else W64.zero).
  - by rewrite sar63_mask (val5s_sign d hwf_d) hdv.
  have hse : e.[4] `|>>` W8.of_int 63 = (if e_val < 0 then W64.onew else W64.zero).
  - by rewrite sar63_mask (val5s_sign e hwf_e) hev.
  have hu_sd : u `&` (d.[4] `|>>` W8.of_int 63) = W64.of_int ((if d_val < 0 then 1 else 0) * W64.to_sint u).
  - rewrite hsd; case (d_val < 0) => [_|_].
    + by rewrite /= ?andw_onew_r to_sint_word_of_int.
    + by rewrite /= ?andw_zero_r ?w64_of_int_zero.
  have hv_se : v `&` (e.[4] `|>>` W8.of_int 63) = W64.of_int ((if e_val < 0 then 1 else 0) * W64.to_sint v).
  - rewrite hse; case (e_val < 0) => [_|_].
    + by rewrite /= ?andw_onew_r to_sint_word_of_int.
    + by rewrite /= ?andw_zero_r ?w64_of_int_zero.
  have hmi_w : (u `&` (d.[4] `|>>` W8.of_int 63)) + (v `&` (e.[4] `|>>` W8.of_int 63)) = W64.of_int m_init_i.
  - rewrite hu_sd hv_se; apply W64.to_uint_eq; rewrite W64.to_uintD !W64.of_uintK ?W64_mod /m_init_i.
    smt(modzDml modzDmr modz_mod).
  have hmod_W_B62 : forall (z : int), (z %% W) %% B62 = z %% B62.
  - move=> z; rewrite W_eq_4_B62; apply modz_dvd; apply dvdz_mull; apply dvdzz.
  have hmod_sint_B62 : forall (x : W64.t), W64.to_uint x %% B62 = W64.to_sint x %% B62.
  - move=> x; rewrite W64.to_sintE /W64.smod /=; have hx := to_uint_bound x.
    case (9223372036854775808 <= W64.to_uint x) => hx1 /=;
      [have ->: W64.to_uint x - 18446744073709551616 = W64.to_uint x + (-4) * B62 by rewrite /B62; ring |];
      smt(modzMDr).
  have hm_eq : ((u * d.[0] + v * e.[0]) * W64.of_int M_inv62 + W64.of_int m_init_i) `&` M62 = W64.of_int delta0_i.
  - apply W64.to_uint_eq; rewrite and_M62.
    have hd0_mod : d_val %% B62 = W64.to_uint d.[0] by rewrite -hdv (val5s_mod_B62 d hwf_d).
    have he0_mod : e_val %% B62 = W64.to_uint e.[0] by rewrite -hev (val5s_mod_B62 e hwf_e).
    have hd0_bd : 0 <= W64.to_uint d.[0] < B62 by have := to_uint_bound d.[0]; move: hwf_d; rewrite /wf5s; smt().
    have he0_bd : 0 <= W64.to_uint e.[0] < B62 by have := to_uint_bound e.[0]; move: hwf_e; rewrite /wf5s; smt().
    have hdelta_bd : 0 <= delta0_i < B62 by rewrite /delta0_i; apply (modz_cmp _ _ B62_pos).
    have hds_mod : delta0_i %% W = delta0_i by rewrite /B62 in hdelta_bd; apply modz_small; rewrite /W; smt().
    rewrite !(W64.to_uintD, W64.to_uintM, W64.of_uintK) ?W64_mod hds_mod.
    have hu_B := hmod_sint_B62 u; have hv_B := hmod_sint_B62 v.
    have hw_r : forall (x y : int), (x + y %% W) %% B62 = (x + y) %% B62.
    + by move=> x y; rewrite -(modzDmr x (y %% W) B62) hmod_W_B62 modzDmr.
    have hw_m : forall (x y : int), ((x %% W) * (y %% W)) %% B62 = (x * y) %% B62.
    + by move=> x y; rewrite -(modzMmr _ _ B62) hmod_W_B62 modzMmr -(modzMml _ _ B62) hmod_W_B62 modzMml.
    have hw_sum : forall (x y : int), (x %% W + y %% W) %% B62 = (x + y) %% B62.
    + by move=> x y; rewrite hw_r -(modzDml _ y B62) hmod_W_B62 modzDml.
    have hdrop : forall (a b c d_ : int),
      ((((a %% W + b %% W) %% W * (c %% W)) %% W + d_ %% W) %% W) %% B62
      = ((a + b) * c + d_) %% B62.
    + move=> a b c d_.
      by rewrite hmod_W_B62 hw_r -(modzDml _ d_ B62) hmod_W_B62 hw_m -(modzMml _ c B62) hw_sum modzMml modzDml.
    have hlin_mod : (W64.to_uint u * W64.to_uint d.[0] + W64.to_uint v * W64.to_uint e.[0]) %% B62
                  = (W64.to_sint u * d_val + W64.to_sint v * e_val) %% B62.
    + have hm1 : (W64.to_uint u * W64.to_uint d.[0]) %% B62 = (W64.to_sint u * d_val) %% B62.
      * by rewrite -(modzMml _ _ B62) hu_B modzMml -hd0_mod modzMmr.
      have hm2 : (W64.to_uint v * W64.to_uint e.[0]) %% B62 = (W64.to_sint v * e_val) %% B62.
      * by rewrite -(modzMml _ _ B62) hv_B modzMml -he0_mod modzMmr.
      by rewrite -(modzDml _ _ B62) -(modzDmr _ _ B62) hm1 hm2 modzDmr modzDml.
    by rewrite hdrop /delta0_i -(modzDml _ m_init_i B62) -(modzMml _ M_inv62 B62) hlin_mod modzMml modzDml.
  have hmd_w : ((u `&` (d.[4] `|>>` W8.of_int 63)) + (v `&` (e.[4] `|>>` W8.of_int 63))) -
               (((u * d.[0] + v * e.[0]) * W64.of_int M_inv62 + ((u `&` (d.[4] `|>>` W8.of_int 63)) + (v `&` (e.[4] `|>>` W8.of_int 63)))) `&` M62)
               = W64.of_int (m_init_i - delta0_i).
  - rewrite hmi_w hm_eq; apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN !W64.of_uintK ?W64_mod.
    smt(modzDml modzDmr modzNm modz_mod).
  have hmd_sint : W64.to_sint (W64.of_int (m_init_i - delta0_i)) = m_init_i - delta0_i.
  - rewrite /= /B62 in hmd_bd.
    apply W64.to_sintK_small; rewrite /= ?pow2_63_val; smt().
  rewrite hmd_w hmd_sint; split => //; split; [exact hmd_bd | exact hdiv0].
qed.

(* 5. 5-limb 62-bit linear-combination telescope & 128-bit accumulator bounds *)
lemma lin5_telescope (s0 s1 s2 s3 s4 a0 a1 a2 a3 a4 r0 r1 r2 r3 r4 : int) :
  a0 = s0 => a0 %% B62 = 0 =>
  a1 = a0 %/ B62 + s1 => r0 = a1 %% B62 =>
  a2 = a1 %/ B62 + s2 => r1 = a2 %% B62 =>
  a3 = a2 %/ B62 + s3 => r2 = a3 %% B62 =>
  a4 = a3 %/ B62 + s4 => r3 = a4 %% B62 =>
  r4 = a4 %/ B62 =>
  (s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4) %% B62 = 0 /\
  r0 + B62 * r1 + B62_2 * r2 + B62_3 * r3 + B62_4 * r4 =
    (s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4) %/ B62.
proof.
  move=> ha0 hmod0 ha1 hr0 ha2 hr1 ha3 hr2 ha4 hr3 hr4.
  have hs0 : s0 = B62 * (a0 %/ B62) by have := divz_eq a0 B62; smt().
  have hs1 : s1 = r0 + B62 * (a1 %/ B62) - a0 %/ B62 by have := divz_eq a1 B62; smt().
  have hs2 : s2 = r1 + B62 * (a2 %/ B62) - a1 %/ B62 by have := divz_eq a2 B62; smt().
  have hs3 : s3 = r2 + B62 * (a3 %/ B62) - a2 %/ B62 by have := divz_eq a3 B62; smt().
  have hs4 : s4 = r3 + B62 * r4 - a3 %/ B62 by have := divz_eq a4 B62; smt().
  pose Q := r0 + B62 * r1 + B62_2 * r2 + B62_3 * r3 + B62_4 * r4.
  have htotal : s0 + B62 * s1 + B62_2 * s2 + B62_3 * s3 + B62_4 * s4 = B62 * Q.
  - rewrite /Q hs0 hs1 hs2 hs3 hs4 /B62_4 /B62_3 /B62_2; ring.
  split; [by rewrite htotal modzMr |].
  rewrite htotal; have ->: B62 * Q = Q * B62 + 0 by ring.
  have hB_nz : B62 <> 0 by rewrite /B62.
  by rewrite (divzMDl _ _ _ hB_nz) /=.
qed.

lemma lin5_limbs_bounds (c0 c1 cm x0 x1 x2 x3 x4 y0 y1 y2 y3 y4 m0 m1 m2 m3 m4 : int) :
  `|c0| + `|c1| <= B62 => -2 * B62 + 1 <= cm <= B62 =>
  0 <= x0 < B62 => 0 <= x1 < B62 => 0 <= x2 < B62 => 0 <= x3 < B62 => -512 <= x4 <= 255 =>
  0 <= y0 < B62 => 0 <= y1 < B62 => 0 <= y2 < B62 => 0 <= y3 < B62 => -512 <= y4 <= 255 =>
  0 <= m0 < B62 => 0 <= m1 < B62 => 0 <= m2 < B62 => 0 <= m3 < B62 => 0 <= m4 <= 255 =>
  let s0 = c0 * x0 + c1 * y0 + cm * m0 in
  let s1 = c0 * x1 + c1 * y1 + cm * m1 in
  let s2 = c0 * x2 + c1 * y2 + cm * m2 in
  let s3 = c0 * x3 + c1 * y3 + cm * m3 in
  let s4 = c0 * x4 + c1 * y4 + cm * m4 in
  let a0 = s0 in
  let a1 = a0 %/ B62 + s1 in
  let a2 = a1 %/ B62 + s2 in
  let a3 = a2 %/ B62 + s3 in
  let a4 = a3 %/ B62 + s4 in
  S128_MIN <= c0 * x0 <= S128_MAX /\
  S128_MIN <= c0 * x0 + c1 * y0 <= S128_MAX /\
  S128_MIN <= a0 <= S128_MAX /\ `|a0 %/ B62| <= 3 * B62 /\
  S128_MIN <= a0 %/ B62 + c0 * x1 <= S128_MAX /\
  S128_MIN <= a0 %/ B62 + c0 * x1 + c1 * y1 <= S128_MAX /\
  S128_MIN <= a1 <= S128_MAX /\ `|a1 %/ B62| <= 3 * B62 /\
  S128_MIN <= a1 %/ B62 + c0 * x2 <= S128_MAX /\
  S128_MIN <= a1 %/ B62 + c0 * x2 + c1 * y2 <= S128_MAX /\
  S128_MIN <= a2 <= S128_MAX /\ `|a2 %/ B62| <= 3 * B62 /\
  S128_MIN <= a2 %/ B62 + c0 * x3 <= S128_MAX /\
  S128_MIN <= a2 %/ B62 + c0 * x3 + c1 * y3 <= S128_MAX /\
  S128_MIN <= a3 <= S128_MAX /\ `|a3 %/ B62| <= 3 * B62 /\
  S128_MIN <= a3 %/ B62 + c0 * x4 <= S128_MAX /\
  S128_MIN <= a3 %/ B62 + c0 * x4 + c1 * y4 <= S128_MAX /\
  S128_MIN <= a4 <= S128_MAX /\ -(W %/ 2) <= a4 %/ B62 <= W %/ 2 - 1.
proof.
  move=> hc01 hcm hx0 hx1 hx2 hx3 hx4 hy0 hy1 hy2 hy3 hy4 hm0 hm1 hm2 hm3 hm4 /=.
  have hsmin : S128_MIN = -8 * B62 * B62 by rewrite W_eq_4_B62; ring.
  have hsmax : S128_MAX = 8 * B62 * B62 - 1 by rewrite W_eq_4_B62; ring.
  have hB2 : 1000 < B62 by rewrite /B62.
  have hstep : forall (acc a b c : int),
    `|acc| <= 3 * B62 =>
    0 <= a < B62 => 0 <= b < B62 => 0 <= c < B62 =>
    S128_MIN <= acc + c0 * a <= S128_MAX /\
    S128_MIN <= acc + c0 * a + c1 * b <= S128_MAX /\
    S128_MIN <= acc + c0 * a + c1 * b + cm * c <= S128_MAX /\
    `| (acc + c0 * a + c1 * b + cm * c) %/ B62 | <= 3 * B62.
  - move=> acc a b c hacc ha hb hc.
    have hc0_b : `|c0| <= B62 by smt().
    have hc1_b : `|c1| <= B62 by smt().
    have hcm_b : `|cm| <= 2 * B62 by smt().
    have hp1t : `|c0 * a| <= `|c0| * (B62 - 1) by rewrite normrM; apply ler_wpmul2l; smt().
    have hp2t : `|c1 * b| <= `|c1| * (B62 - 1) by rewrite normrM; apply ler_wpmul2l; smt().
    have hp12_t : `|c0 * a| + `|c1 * b| <= B62 * (B62 - 1).
    + have : (`|c0| + `|c1|) * (B62 - 1) <= B62 * (B62 - 1) by apply ler_wpmul2r; smt().
      have ->: (`|c0| + `|c1|) * (B62 - 1) = `|c0| * (B62 - 1) + `|c1| * (B62 - 1) by ring.
      smt().
    have hp3' : `|cm * c| <= 2 * B62 * B62 - 2 * B62.
    + have h3b : `|cm| * (B62 - 1) <= (2 * B62) * (B62 - 1) by apply ler_wpmul2r; smt().
      have h3m : `|cm * c| <= `|cm| * (B62 - 1) by rewrite normrM; apply ler_wpmul2l; smt().
      have h3eq : 2 * B62 * (B62 - 1) = 2 * B62 * B62 - 2 * B62 by ring.
      smt().
    have htri4 : `|acc + c0 * a + c1 * b + cm * c| <= `|acc| + `|c0 * a| + `|c1 * b| + `|cm * c|.
    + have h1 := ler_norm_add (acc + c0 * a + c1 * b) (cm * c).
      have h2 := ler_norm_add (acc + c0 * a) (c1 * b).
      have h3 := ler_norm_add acc (c0 * a).
      smt().
    have htot_t : `|acc + c0 * a + c1 * b + cm * c| <= 3 * B62 * B62.
    + have h12eq : B62 * (B62 - 1) = B62 * B62 - B62 by ring.
      smt().
    have hd_tight : `|(acc + c0 * a + c1 * b + cm * c) %/ B62| <= 3 * B62.
    + have hrem := modz_cmp (acc + c0 * a + c1 * b + cm * c) B62 B62_pos.
      have hde := divz_eq (acc + c0 * a + c1 * b + cm * c) B62.
      have hl0 : - (3 * B62) * B62 <= acc + c0 * a + c1 * b + cm * c by smt().
      have hh0 : acc + c0 * a + c1 * b + cm * c <= (3 * B62) * B62 by smt().
      have hdn : - (3 * B62) <= (acc + c0 * a + c1 * b + cm * c) %/ B62.
      * have hdn0 : B62 * (- (3 * B62) - 1) < B62 * ((acc + c0 * a + c1 * b + cm * c) %/ B62) by smt().
        have hdn1 := cancel_pos_lt B62 (- (3 * B62) - 1) ((acc + c0 * a + c1 * b + cm * c) %/ B62) B62_pos hdn0.
        smt().
      have hdp : (acc + c0 * a + c1 * b + cm * c) %/ B62 <= 3 * B62.
      * have hdp0 : B62 * ((acc + c0 * a + c1 * b + cm * c) %/ B62) < B62 * (3 * B62 + 1) by smt().
        have hdp1 := cancel_pos_lt B62 ((acc + c0 * a + c1 * b + cm * c) %/ B62) (3 * B62 + 1) B62_pos hdp0.
        smt().
      smt().
    have hlo1 : -(B62 * B62) <= c0 * a by smt().
    have hlo12 : -2 * B62 * B62 <= c0 * a + c1 * b by smt().
    rewrite hsmin hsmax; smt().
  have h0_init : `|0| <= 3 * B62 by rewrite /B62.
  have [h00 [h01 [h02 h0c]]] := hstep 0 x0 y0 m0 h0_init hx0 hy0 hm0.
  have [h10 [h11 [h12 h1c]]] := hstep ((c0 * x0 + c1 * y0 + cm * m0) %/ B62) x1 y1 m1 h0c hx1 hy1 hm1.
  have [h20 [h21 [h22 h2c]]] := hstep (((c0 * x0 + c1 * y0 + cm * m0) %/ B62 + c0 * x1 + c1 * y1 + cm * m1) %/ B62) x2 y2 m2 h1c hx2 hy2 hm2.
  have [h30 [h31 [h32 h3c]]] := hstep ((((c0 * x0 + c1 * y0 + cm * m0) %/ B62 + c0 * x1 + c1 * y1 + cm * m1) %/ B62 + c0 * x2 + c1 * y2 + cm * m2) %/ B62) x3 y3 m3 h2c hx3 hy3 hm3.
  pose c3 := (((((c0 * x0 + c1 * y0 + cm * m0) %/ B62 + c0 * x1 + c1 * y1 + cm * m1) %/ B62 + c0 * x2 + c1 * y2 + cm * m2) %/ B62 + c0 * x3 + c1 * y3 + cm * m3) %/ B62).
  have h4p1 : `|c0 * x4| <= 512 * B62.
  - rewrite normrM; apply (ler_trans (B62 * 512));
      [apply (ler_trans (`|c0| * 512)); [apply ler_wpmul2l | apply ler_wpmul2r] |]; smt().
  have h4p2 : `|c1 * y4| <= 512 * B62.
  - rewrite normrM; apply (ler_trans (B62 * 512));
      [apply (ler_trans (`|c1| * 512)); [apply ler_wpmul2l | apply ler_wpmul2r] |]; smt().
  have h4p3 : `|cm * m4| <= 510 * B62.
  - rewrite normrM; apply (ler_trans (2 * B62 * 255));
      [apply (ler_trans (`|cm| * 255)); [apply ler_wpmul2l | apply ler_wpmul2r] |]; smt().
  have h40 : S128_MIN <= c3 + c0 * x4 <= S128_MAX by rewrite hsmin hsmax; smt().
  have h41 : S128_MIN <= c3 + c0 * x4 + c1 * y4 <= S128_MAX by rewrite hsmin hsmax; smt().
  have h42 : S128_MIN <= c3 + c0 * x4 + c1 * y4 + cm * m4 <= S128_MAX by rewrite hsmin hsmax; smt().
  have h4q : -(W %/ 2) <= (c3 + c0 * x4 + c1 * y4 + cm * m4) %/ B62 <= W %/ 2 - 1.
  - have : `|c3 + c0 * x4 + c1 * y4 + cm * m4| <= 1600 * B62 by smt().
    rewrite W_half_eq_2_B62; have := divz_eq (c3 + c0 * x4 + c1 * y4 + cm * m4) B62;
      have := modz_cmp (c3 + c0 * x4 + c1 * y4 + cm * m4) B62 B62_pos; smt(B62_pos).
  smt().
qed.

(* 6. Divstep single-step word arithmetic (k1 and P-256 encodings) *)
lemma pow2_succ_even (rem : int) :
  1 <= rem => exp 2 rem = 2 * exp 2 (rem - 1).
proof.
  move=> hr.
  have hr1 : 0 <= rem - 1 by smt().
  rewrite {1}(_ : rem = (rem - 1) + 1) 1:/# exprD_nneg // expr1; ring.
qed.

lemma shr1_mod_pow2 (w : W64.t) (q rem : int) :
  1 <= rem <= 64 =>
  W64.to_uint w %% exp 2 rem = (2 * q) %% exp 2 rem =>
  W64.to_uint (w `>>` W8.of_int 1) %% exp 2 (rem - 1) = q %% exp 2 (rem - 1).
proof.
  move=> [hr1 hr64] hmod.
  rewrite W64.shr_div_le // expr1.
  pose M := exp 2 (rem - 1).
  have hM : 0 < M by apply pow2_ge0; smt().
  have hexp : exp 2 rem = 2 * M by rewrite /M (pow2_succ_even rem hr1).
  move: hmod; rewrite hexp => hmod.
  have hdw := divz_eq (W64.to_uint w) (2 * M).
  have hm2 : (2 * q) %% (2 * M) = 2 * (q %% M).
  - have hqm := modz_cmp q M hM.
    have hdq := divz_eq q M.
    have ->: 2 * q = (q %/ M) * (2 * M) + 2 * (q %% M) by rewrite {1}hdq; ring.
    rewrite modzMDl modz_small; smt().
  move: hmod; rewrite hm2 => hmod.
  have ->: W64.to_uint w %/ 2 = (W64.to_uint w %/ (2 * M)) * M + (q %% M).
  - have h1 : W64.to_uint w = ((W64.to_uint w %/ (2 * M)) * M + (q %% M)) * 2.
    + rewrite {1}hdw hmod; ring.
    have hM2_nz : 2 <> 0 by done.
    have h2' : ((W64.to_uint w %/ (2 * M)) * M + (q %% M)) * 2 %/ 2 = ((W64.to_uint w %/ (2 * M)) * M + (q %% M)).
    + have ->: ((W64.to_uint w %/ (2 * M)) * M + (q %% M)) * 2 = ((W64.to_uint w %/ (2 * M)) * M + (q %% M)) * 2 + 0 by ring.
      by rewrite (divzMDl _ 0 2 hM2_nz) /=.
    by rewrite {1}h1 h2'.
  by rewrite modzMDl modz_mod.
qed.

lemma lsb_eq_mod2 (g : W64.t) :
  g `&` W64.one = (if W64.to_uint g %% 2 = 0 then W64.zero else W64.one).
proof.
  have ->: W64.one = W64.of_int (2^1 - 1) by rewrite W64.to_uint_eq W64.of_uintK W64.to_uint1 /=.
  rewrite (W64.and_mod 1 g) // expr1.
  have h2_pos : 0 < 2 by done.
  have hg2 := modz_cmp (W64.to_uint g) 2 h2_pos.
  case (W64.to_uint g %% 2 = 0) => [-> //= | hne /=].
  by rewrite W64.to_uint_eq !W64.of_uintK /=; smt().
qed.

lemma xor_mask_sub (x mask : W64.t) :
  (mask = W64.zero \/ mask = W64.onew) =>
  (x `^` mask) - mask = (if mask = W64.zero then x else -x).
proof.
  case => -> /=.
  - by rewrite ?xorw_zero_r ?subw_zero_r.
  - have ->: (W64.onew = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0.
    rewrite /= ?xorw_onew_invw.
    apply W64.to_uint_eq; rewrite !W64.to_uintD !W64.to_uintN ?W64.to_uint1 W64.to_uint_invw W64.to_uint_onew ?W64_mod.
    have hx := to_uint_bound x; rewrite /= in hx; rewrite /W; smt(modz_mod modzDmr modzDml).
qed.

lemma w64_zeta_neg_step (zz : W64.t) (z_i : int) :
  W64.to_sint zz = z_i => `|z_i| < B62 =>
  W64.to_sint ((zz `^` W64.onew) - W64.one) = -z_i - 2.
proof.
  move=> hzeta hz.
  rewrite xorw_onew_invw.
  have hbd : -(W %/ 2) <= -z_i - 2 <= W %/ 2 - 1 by rewrite W_half_eq_2_B62 /B62; smt().
  have heq : W64.invw zz - W64.one = W64.of_int (-z_i - 2).
  - apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN W64.to_uint1 W64.to_uint_invw !W64.of_uintK ?W64_mod.
    have hm := w64_sint_mod_W zz; rewrite hzeta in hm.
    have hz_bd := to_uint_bound zz; rewrite /= in hz_bd; rewrite /W; smt(modzDml modzDmr modzNm modz_mod).
  exact (to_sint_modW (-z_i - 2) (W64.invw zz - W64.one) hbd heq).
qed.

lemma w64_shl1_sint (a : W64.t) (A : int) :
  W64.to_sint a = A => -(W %/ 2) <= 2 * A <= W %/ 2 - 1 =>
  W64.to_sint (a `<<` W8.of_int 1) = 2 * A.
proof.
  move=> ha hbd.
  have ->: a `<<` W8.of_int 1 = a + a.
  - apply W64.to_uint_eq; rewrite (W64.shl_shlw 1 a _) 1:// W64.to_uint_shl // W64.to_uintD /= ?W64_mod; smt().
  have hbd2 : -(W %/ 2) <= A + A <= W %/ 2 - 1 by smt().
  by rewrite (_ : 2 * A = A + A) 1:/# (w64_sint_D a a A A ha ha hbd2).
qed.

lemma pow2_dvd_W (rem : int) :
  0 <= rem <= 62 => exp 2 rem %| W.
proof.
  move=> hrem.
  have ->: W = exp 2 64 by rewrite W_eq_4_B62 B62_exp (_ : 64 = 62 + 2) // exprD_nneg // pow2_2; ring.
  rewrite (_ : 64 = rem + (64 - rem)) 1:/# exprD_nneg 1:/# 1:/#; apply dvdz_mulr; apply dvdzz.
qed.

lemma divstep_word_k1 (rem z_i f_i g_i u_i v_i q_i r_i scale : int)
                       (zz f g u v q r : W64.t) :
  1 <= rem <= 62 => f_i %% 2 <> 0 =>
  `|z_i| < B62 => 0 <= scale => scale <= exp 2 61 =>
  `|u_i| + `|v_i| <= scale => `|q_i| + `|r_i| <= scale =>
  W64.to_sint zz = z_i =>
  W64.to_uint f %% exp 2 rem = f_i %% exp 2 rem =>
  W64.to_uint g %% exp 2 rem = g_i %% exp 2 rem =>
  W64.to_sint u = u_i => W64.to_sint v = v_i =>
  W64.to_sint q = q_i => W64.to_sint r = r_i =>
  let mask1 = zz `|>>` W8.of_int 63 in
  let mask2 = - (g `&` W64.one) in
  let x = (f `^` mask1) - mask1 in
  let y = (u `^` mask1) - mask1 in
  let z = (v `^` mask1) - mask1 in
  let g1 = g + (x `&` mask2) in
  let q1 = q + (y `&` mask2) in
  let r1 = r + (z `&` mask2) in
  let m = mask1 `&` mask2 in
  let zz' = (zz `^` m) - W64.one in
  let f' = f + (g1 `&` m) in
  let u' = (u + (q1 `&` m)) `<<` W8.of_int 1 in
  let v' = (v + (r1 `&` m)) `<<` W8.of_int 1 in
  let g' = g1 `>>` W8.of_int 1 in
  let ds = divstep_mat_step z_i f_i g_i u_i v_i q_i r_i in
  W64.to_sint zz' = ds.`1 /\
  W64.to_uint f' %% exp 2 (rem - 1) = ds.`2 %% exp 2 (rem - 1) /\
  W64.to_uint g' %% exp 2 (rem - 1) = ds.`3 %% exp 2 (rem - 1) /\
  W64.to_sint u' = ds.`4 /\ W64.to_sint v' = ds.`5 /\
  W64.to_sint q1 = ds.`6 /\ W64.to_sint r1 = ds.`7.
proof.
  move=> hrem hfodd hzi hsc0 hsc_hi huv hqr hzeta hf hg hu hv hq hr /=.
  have hexp62 : exp 2 61 <= 4611686018427387904 %/ 2.
  - have h2 : exp 2 62 = exp 2 61 * 2 by rewrite (_ : 62 = 61 + 1) // exprD_nneg // expr1.
    rewrite -B62_exp /B62 in h2; smt().
  have hsc_bd : scale <= 2305843009213693952 by smt().
  have hg_mod2 : W64.to_uint g %% 2 = g_i %% 2.
  - have h2M : 2 %| exp 2 rem.
    + rewrite (pow2_succ_even rem _); [smt() | apply dvdz_mulr; apply dvdzz].
    by rewrite -(modz_dvd (W64.to_uint g) (exp 2 rem) 2 h2M) hg (modz_dvd g_i (exp 2 rem) 2 h2M).
  have hm_f_sub : exp 2 (rem - 1) %| exp 2 rem.
  - rewrite (pow2_succ_even rem _); [smt() | apply dvdz_mull; apply dvdzz].
  have hrem_W : exp 2 rem %| W by apply pow2_dvd_W; smt().
  have hzz_dec : W64.to_sint (zz + W64.onew) = z_i - 1.
  - have hm1_s : W64.to_sint W64.onew = -1 by rewrite W64.to_sintE W64.to_uint_onew /W64.smod /=.
    rewrite (_ : z_i - 1 = z_i + (-1)) 1:/#.
    apply (w64_sint_D zz W64.onew z_i (-1) hzeta hm1_s _); rewrite W_half_eq_2_B62 /B62; smt().
  have hrem64 : 1 <= rem <= 64 by smt().
  rewrite sar63_mask lsb_eq_mod2 hg_mod2.
  have h1_s : W64.to_sint W64.one = 1 by rewrite W64.to_sintE W64.to_uint1 /W64.smod /=.
  case (g_i %% 2 = 0) => [hge /= | hgo /=].
  - rewrite neg_zero_eq ?andw_zero_r ?addw_zero_r ?W64.xorw0 /divstep_mat_step hge /=.
    split; [apply (w64_sint_B zz W64.one z_i 1 hzeta h1_s _); rewrite W_half_eq_2_B62 /B62; smt() |].
    split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hf modz_dvd // |].
    split; [apply (shr1_mod_pow2 g (g_i %/ 2) rem hrem64 _); have := div2_exact g_i hge; smt() |].
    split; [apply (w64_shl1_sint u u_i hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
    split; [apply (w64_shl1_sint v v_i hv _); rewrite W_half_eq_2_B62 /B62; smt() |].
    smt().
  - rewrite neg_one_eq /= ?andw_onew_r /divstep_mat_step.
    have ->: (g_i %% 2 = 0) = false by smt().
    rewrite /=.
    case (0 <= z_i) => [hz_p /= | hz_n /=].
    + have hz_n' : (W64.to_sint zz < 0) = false by smt().
      rewrite hz_n' /= ?andw_zero_r ?andw_onew_r ?xorw_zero_r ?subw_zero_r ?addw_zero_r ?W64.xorw0.
      split; [exact hzz_dec |].
      split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hf modz_dvd // |].
      split.
      * apply (shr1_mod_pow2 (g + f) ((g_i + f_i) %/ 2) rem hrem64 _).
        rewrite W64.to_uintD ?W64_mod (modz_dvd _ W _ hrem_W).
        have h2gp : 2 * ((g_i + f_i) %/ 2) = g_i + f_i by apply div2_exact; smt().
        by rewrite h2gp -(modzDml _ _ (exp 2 rem)) -(modzDmr _ _ (exp 2 rem)) hf hg modzDmr modzDml.
      * split; [apply (w64_shl1_sint u u_i hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_shl1_sint v v_i hv _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_sint_D q u q_i u_i hq hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        apply (w64_sint_D r v r_i v_i hr hv _); rewrite W_half_eq_2_B62 /B62; smt().
    + have hz_n' : (W64.to_sint zz < 0) = true by smt().
      rewrite hz_n' /=.
      have hinv_sub1 : forall (a : W64.t), W64.invw a - W64.onew = -a.
      * move=> a; apply W64.to_uint_eq; rewrite W64.to_uintD !W64.to_uintN W64.to_uint_invw W64.to_uint_onew ?W64_mod.
        have ha := to_uint_bound a; rewrite /= in ha; rewrite /W; smt(modz_mod modzDmr modzDml).
      have hplusminus : forall (a b : W64.t), a + (b + (-a)) = b.
      * move=> a b; apply W64.to_uint_eq; rewrite !W64.to_uintD W64.to_uintN ?W64_mod.
        have ha := to_uint_bound a; have hb := to_uint_bound b; rewrite /= in ha; rewrite /= in hb; rewrite /W; smt(modzDml modzDmr modzNm modz_mod).
      rewrite ?hinv_sub1 ?hplusminus.
      have hzz_neg : W64.to_sint (W64.invw zz + W64.onew) = -z_i - 2.
      * have ->: W64.invw zz + W64.onew = (zz `^` W64.onew) - W64.one by rewrite xorw_onew_invw neg_one_eq.
        exact (w64_zeta_neg_step zz z_i hzeta hzi).
      split; [exact hzz_neg |].
      split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hg modz_dvd // |].
      split.
      * apply (shr1_mod_pow2 (g + (-f)) ((g_i - f_i) %/ 2) rem hrem64 _).
        rewrite W64.to_uintD W64.to_uintN ?W64_mod (modz_dvd _ W _ hrem_W) -(modzDmr _ _ (exp 2 rem)) (modz_dvd _ W _ hrem_W) modzDmr.
        have h2gm : 2 * ((g_i - f_i) %/ 2) = g_i - f_i by apply div2_exact; smt().
        rewrite h2gm -(modzDml _ _ (exp 2 rem)) hg modzDml -(modzDmr _ _ (exp 2 rem)) -(modzNm _ (exp 2 rem)) hf modzNm modzDmr; smt().
      * split; [apply (w64_shl1_sint q q_i hq _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_shl1_sint r r_i hr _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_sint_B q u q_i u_i hq hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        apply (w64_sint_B r v r_i v_i hr hv _); rewrite W_half_eq_2_B62 /B62; smt().
qed.

lemma divstep_word_p256 (rem z_i f_i g_i u_i v_i q_i r_i scale : int)
                         (zz f g u v q r : W64.t) :
  1 <= rem <= 62 => f_i %% 2 <> 0 =>
  `|z_i| < B62 => 0 <= scale => scale <= exp 2 61 =>
  `|u_i| + `|v_i| <= scale => `|q_i| + `|r_i| <= scale =>
  W64.to_sint zz = z_i =>
  W64.to_uint f %% exp 2 rem = f_i %% exp 2 rem =>
  W64.to_uint g %% exp 2 rem = g_i %% exp 2 rem =>
  W64.to_sint u = u_i => W64.to_sint v = v_i =>
  W64.to_sint q = q_i => W64.to_sint r = r_i =>
  let t2 = g `&` W64.one in
  let t1 = (zz `>>` W8.of_int 63) `&` t2 in
  let c1_m = W64.zero - t1 in
  let nc1_m = W64.invw c1_m in
  let m_add = (W64.zero - t2) `&` nc1_m in
  let zz' = (zz `^` c1_m) - W64.one in
  let f' = (f `&` nc1_m) `|` (g `&` c1_m) in
  let g' = (g + (f `&` m_add) - (f `&` c1_m)) `>>` W8.of_int 1 in
  let u' = ((u `&` nc1_m) `|` (q `&` c1_m)) `<<` W8.of_int 1 in
  let q' = q + (u `&` m_add) - (u `&` c1_m) in
  let v' = ((v `&` nc1_m) `|` (r `&` c1_m)) `<<` W8.of_int 1 in
  let r' = r + (v `&` m_add) - (v `&` c1_m) in
  let ds = divstep_mat_step z_i f_i g_i u_i v_i q_i r_i in
  W64.to_sint zz' = ds.`1 /\
  W64.to_uint f' %% exp 2 (rem - 1) = ds.`2 %% exp 2 (rem - 1) /\
  W64.to_uint g' %% exp 2 (rem - 1) = ds.`3 %% exp 2 (rem - 1) /\
  W64.to_sint u' = ds.`4 /\ W64.to_sint v' = ds.`5 /\
  W64.to_sint q' = ds.`6 /\ W64.to_sint r' = ds.`7.
proof.
  move=> hrem hfodd hzi hsc0 hsc_hi huv hqr hzeta hf hg hu hv hq hr /=.
  have hexp62 : exp 2 61 <= 4611686018427387904 %/ 2.
  - have h2 : exp 2 62 = exp 2 61 * 2 by rewrite (_ : 62 = 61 + 1) // exprD_nneg // expr1.
    rewrite -B62_exp /B62 in h2; smt().
  have hsc_bd : scale <= 2305843009213693952 by smt().
  have hg_mod2 : W64.to_uint g %% 2 = g_i %% 2.
  - have h2M : 2 %| exp 2 rem.
    + rewrite (pow2_succ_even rem _); [smt() | apply dvdz_mulr; apply dvdzz].
    by rewrite -(modz_dvd (W64.to_uint g) (exp 2 rem) 2 h2M) hg (modz_dvd g_i (exp 2 rem) 2 h2M).
  have hm_f_sub : exp 2 (rem - 1) %| exp 2 rem.
  - rewrite (pow2_succ_even rem _); [smt() | apply dvdz_mull; apply dvdzz].
  have hrem_W : exp 2 rem %| W by apply pow2_dvd_W; smt().
  have h0_sub : forall (w : W64.t), W64.zero - w = -w.
  - move=> w; apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN W64.to_uint0 /= ?W64_mod; smt().
  have hzz_dec : W64.to_sint (zz + W64.onew) = z_i - 1.
  - have hm1_s : W64.to_sint W64.onew = -1 by rewrite W64.to_sintE W64.to_uint_onew /W64.smod /=.
    rewrite (_ : z_i - 1 = z_i + (-1)) 1:/#.
    apply (w64_sint_D zz W64.onew z_i (-1) hzeta hm1_s _); rewrite W_half_eq_2_B62 /B62; smt().
  have h1_s : W64.to_sint W64.one = 1 by rewrite W64.to_sintE W64.to_uint1 /W64.smod /=.
  have hrem64 : 1 <= rem <= 64 by smt().
  rewrite shr63_bit lsb_eq_mod2 hg_mod2.
  case (g_i %% 2 = 0) => [hge /= | hgo /=].
  - rewrite ?andw_zero_r ?h0_sub ?neg_zero_eq ?invw_zero ?andw_zero_r ?andw_onew_r.
    rewrite ?W64.orw0 ?W64.xorw0 ?addw_zero_r ?subw_zero_r /divstep_mat_step hge /=.
    split; [apply (w64_sint_B zz W64.one z_i 1 hzeta h1_s _); rewrite W_half_eq_2_B62 /B62; smt() |].
    split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hf modz_dvd // |].
    split; [apply (shr1_mod_pow2 g (g_i %/ 2) rem hrem64 _); have := div2_exact g_i hge; smt() |].
    split; [apply (w64_shl1_sint u u_i hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
    split; [apply (w64_shl1_sint v v_i hv _); rewrite W_half_eq_2_B62 /B62; smt() |].
    smt().
  - rewrite ?andw_onew_r /divstep_mat_step.
    have ->: (g_i %% 2 = 0) = false by smt().
    rewrite /=.
    case (0 <= z_i) => [hz_p /= | hz_n /=].
    + have hz_n' : (W64.to_sint zz < 0) = false by smt().
      have h0z : forall (w : W64.t), w `&` W64.zero = W64.zero by exact andw_zero_r.
      rewrite hz_n' /= ?andw_zero_r ?h0_sub ?neg_zero_eq ?invw_zero ?neg_one_eq ?andw_onew_r ?h0z.
      rewrite ?W64.orw0 ?W64.xorw0 ?subw_zero_r /=.
      split; [exact hzz_dec |].
      split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hf modz_dvd // |].
      split.
      * apply (shr1_mod_pow2 (g + f) ((g_i + f_i) %/ 2) rem hrem64 _).
        rewrite W64.to_uintD ?W64_mod (modz_dvd _ W _ hrem_W).
        have h2gp : 2 * ((g_i + f_i) %/ 2) = g_i + f_i by apply div2_exact; smt().
        by rewrite h2gp -(modzDml _ _ (exp 2 rem)) -(modzDmr _ _ (exp 2 rem)) hf hg modzDmr modzDml.
      * split; [apply (w64_shl1_sint u u_i hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_shl1_sint v v_i hv _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_sint_D q u q_i u_i hq hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        apply (w64_sint_D r v r_i v_i hr hv _); rewrite W_half_eq_2_B62 /B62; smt().
    + have hz_n' : (W64.to_sint zz < 0) = true by smt().
      rewrite hz_n' /= ?W64.andw1 ?h0_sub ?neg_one_eq ?invw_onew ?andw_zero_r ?andw_onew_r ?W64.or0w ?addw_zero_r /=.
      have hzz_neg : W64.to_sint (W64.invw zz + W64.onew) = -z_i - 2.
      * have ->: W64.invw zz + W64.onew = (zz `^` W64.onew) - W64.one by rewrite xorw_onew_invw neg_one_eq.
        exact (w64_zeta_neg_step zz z_i hzeta hzi).
      split; [exact hzz_neg |].
      split; [by rewrite -(modz_dvd _ (exp 2 rem) (exp 2 (rem - 1)) hm_f_sub) hg modz_dvd // |].
      split.
      * apply (shr1_mod_pow2 (g - f) ((g_i - f_i) %/ 2) rem hrem64 _).
        rewrite W64.to_uintD W64.to_uintN ?W64_mod (modz_dvd _ W _ hrem_W) -(modzDmr _ _ (exp 2 rem)) (modz_dvd _ W _ hrem_W) modzDmr.
        have h2gm : 2 * ((g_i - f_i) %/ 2) = g_i - f_i by apply div2_exact; smt().
        rewrite h2gm -(modzDml _ _ (exp 2 rem)) hg modzDml -(modzDmr _ _ (exp 2 rem)) -(modzNm _ (exp 2 rem)) hf modzNm modzDmr; smt().
      * split; [apply (w64_shl1_sint q q_i hq _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_shl1_sint r r_i hr _); rewrite W_half_eq_2_B62 /B62; smt() |].
        split; [apply (w64_sint_B q u q_i u_i hq hu _); rewrite W_half_eq_2_B62 /B62; smt() |].
        apply (w64_sint_B r v r_i v_i hr hv _); rewrite W_half_eq_2_B62 /B62; smt().
qed.

(* 7. 4x64 <-> 5x62 pack / unpack conversion *)
lemma shl_lt_disjoint (k : int) (hi lo : W64.t) :
  0 <= k < 64 => W64.to_uint lo < exp 2 k => (hi `<<` W8.of_int k) `&` lo = W64.zero.
proof.
  move=> hk hlo; apply W64.wordP => i hi_i.
  rewrite W64.andwE (W64.shl_shlw k hi hk) W64.shlwE // W64.zerowE.
  case (i < k) => [hlt /= | hge /=]; first by rewrite W64.get_out 1:/# //.
  rewrite (W64.get_to_uint lo i) hi_i /=.
  have h2i : exp 2 k <= 2 ^ i.
  - have ->: 2 ^ i = exp 2 i by done.
    have ->: i = k + (i - k) by smt().
    rewrite exprD_nneg 1:/# 1:/#.
    have hge1 : 1 <= exp 2 (i - k) by apply pow2_ge1; smt().
    have hk0 : 0 <= k by smt().
    have := pow2_ge0 k hk0; smt().
  have hdiv : W64.to_uint lo %/ 2 ^ i = 0.
  - by rewrite divz_small //; have := to_uint_bound lo; rewrite /=; smt().
  by rewrite hdiv.
qed.

lemma unpack4to5_spec (x0 x1 x2 x3 : W64.t) :
  let g0 = x0 `&` M62 in
  let g1 = ((x0 `>>` W8.of_int 62) `|` (x1 `<<` W8.of_int 2)) `&` M62 in
  let g2 = ((x1 `>>` W8.of_int 60) `|` (x2 `<<` W8.of_int 4)) `&` M62 in
  let g3 = ((x2 `>>` W8.of_int 58) `|` (x3 `<<` W8.of_int 6)) `&` M62 in
  let g4 = x3 `>>` W8.of_int 56 in
  W64.to_uint g0 < B62 /\ W64.to_uint g1 < B62 /\ W64.to_uint g2 < B62 /\ W64.to_uint g3 < B62 /\
  0 <= W64.to_sint g4 <= 255 /\
  val5s g0 g1 g2 g3 g4 = val4 x0 x1 x2 x3.
proof.
  move=> /=.
  have hexp60 : exp 2 60 * 4 = B62 by rewrite B62_exp (_ : 62 = 60 + 2) // exprD_nneg // pow2_2.
  have hexp58 : exp 2 58 * 16 = B62 by rewrite B62_exp (_ : 62 = 58 + 4) // exprD_nneg // pow2_4.
  have hexp56 : exp 2 56 * 64 = B62 by rewrite B62_exp (_ : 62 = 56 + 6) // exprD_nneg // (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
  have h56_pos : 0 < exp 2 56 by apply pow2_ge0.
  have h58_pos : 0 < exp 2 58 by apply pow2_ge0.
  have h60_pos : 0 < exp 2 60 by apply pow2_ge0.
  have hx0 := to_uint_bound x0; have hx1 := to_uint_bound x1.
  have hx2 := to_uint_bound x2; have hx3 := to_uint_bound x3.
  rewrite /= in hx0. rewrite /= in hx1. rewrite /= in hx2. rewrite /= in hx3.
  have hg0 : W64.to_uint (x0 `&` M62) = W64.to_uint x0 %% B62 by exact (and_M62 x0).
  have hpart : forall (a b : W64.t) (sh_r sh_l : int),
    0 < sh_l <= 62 => sh_r + sh_l = 64 =>
    W64.to_uint (((a `>>` W8.of_int sh_r) `|` (b `<<` W8.of_int sh_l)) `&` M62) =
    (W64.to_uint a %/ exp 2 sh_r + exp 2 sh_l * (W64.to_uint b %% exp 2 (62 - sh_l))) %% B62 /\
    W64.to_uint a %/ exp 2 sh_r + exp 2 sh_l * (W64.to_uint b %% exp 2 (62 - sh_l)) < B62.
  - move=> a b sh_r sh_l [hl0 hl62] hsum.
    have hr_bd : 0 <= sh_r < 64 by smt().
    have hdisj : (a `>>` W8.of_int sh_r) `&` (b `<<` W8.of_int sh_l) = W64.zero.
    + rewrite (W64.shr_shrw sh_r a hr_bd) (W64.shl_shlw sh_l b _) 1:/#.
      by apply W64.shrw_shlw_disjoint; smt().
    have hor := W64.to_uint_orw_disjoint _ _ hdisj.
    have hshr := W64.shr_div_le a sh_r hr_bd.
    have hshl : W64.to_uint (b `<<` W8.of_int sh_l) = (W64.to_uint b * exp 2 sh_l) %% W.
    + rewrite (W64.shl_shlw sh_l b _) 1:/# W64.to_uint_shl 1:/# W64_mod //.
    rewrite and_M62 hor hshr hshl.
    have hW_dvd_B : B62 %| W by rewrite W_eq_4_B62; apply dvdz_mull; apply dvdzz.
    have ha_bd := to_uint_bound a; have hb_bd := to_uint_bound b.
    rewrite /= in ha_bd.
    rewrite /= in hb_bd.
    have hexp_W : exp 2 sh_r * exp 2 sh_l = W.
    + rewrite -exprD_nneg 1:/# 1:/# hsum (_ : 64 = 62 + 2) // exprD_nneg // -B62_exp pow2_2 W_eq_4_B62; ring.
    have h62_eq : 62 - sh_l + sh_l = 62 by ring.
    have hexp_B : exp 2 (62 - sh_l) * exp 2 sh_l = B62.
    + by rewrite -exprD_nneg 1:/# 1:/# h62_eq B62_exp.
    have h62sl_pos : 0 < exp 2 (62 - sh_l) by apply pow2_ge0; smt().
    have hr_pos : 0 < exp 2 sh_r by apply pow2_ge0; smt().
    have hrem_b := modz_cmp (W64.to_uint b) (exp 2 (62 - sh_l)) h62sl_pos.
    have hd_b := divz_eq (W64.to_uint b) (exp 2 (62 - sh_l)).
    have hdiv_a_bd : W64.to_uint a %/ exp 2 sh_r < exp 2 sh_l.
    + have hd := divz_eq (W64.to_uint a) (exp 2 sh_r).
      have hr := modz_cmp (W64.to_uint a) (exp 2 sh_r) hr_pos.
      have hprod_eq : exp 2 sh_r * (W64.to_uint a %/ exp 2 sh_r) = W64.to_uint a - W64.to_uint a %% exp 2 sh_r by rewrite {2}hd; ring.
      have hm_lt : exp 2 sh_r * (W64.to_uint a %/ exp 2 sh_r) < exp 2 sh_r * exp 2 sh_l.
      * rewrite hprod_eq hexp_W; rewrite /W in ha_bd; smt().
      exact (cancel_pos_lt (exp 2 sh_r) (W64.to_uint a %/ exp 2 sh_r) (exp 2 sh_l) hr_pos hm_lt).
    have hlt_B : W64.to_uint a %/ exp 2 sh_r + exp 2 sh_l * (W64.to_uint b %% exp 2 (62 - sh_l)) < B62.
    + have hsl_pos : 0 < exp 2 sh_l by apply pow2_ge0; smt().
      have hmul_bd : exp 2 sh_l * (W64.to_uint b %% exp 2 (62 - sh_l)) <= exp 2 sh_l * (exp 2 (62 - sh_l) - 1).
      * by apply ler_wpmul2l; smt().
      have hexp_eq : exp 2 sh_l * (exp 2 (62 - sh_l) - 1) = B62 - exp 2 sh_l by rewrite -hexp_B; ring.
      smt().
    split => //; rewrite -modzDmr (modz_dvd _ W B62 hW_dvd_B) modzDmr.
    have hmul_eq : W64.to_uint b * exp 2 sh_l =
                   (W64.to_uint b %/ exp 2 (62 - sh_l)) * B62 + exp 2 sh_l * (W64.to_uint b %% exp 2 (62 - sh_l)).
    + rewrite -hexp_B {1}hd_b; ring.
    by rewrite hmul_eq -modzDmr modzMDl modzDmr.
  have [h1_m h1_lt] := hpart x0 x1 62 2 _ _ => //.
  have [h2_m h2_lt] := hpart x1 x2 60 4 _ _ => //.
  have [h3_m h3_lt] := hpart x2 x3 58 6 _ _ => //.
  rewrite -B62_exp pow2_2 (_ : 62 - 2 = 60) // in h1_m; rewrite -B62_exp pow2_2 (_ : 62 - 2 = 60) // in h1_lt.
  rewrite pow2_4 (_ : 62 - 4 = 58) // in h2_m; rewrite pow2_4 (_ : 62 - 4 = 58) // in h2_lt.
  have hexp6 : exp 2 6 = 64 by rewrite (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
  move: h3_m h3_lt; rewrite hexp6 (_ : 62 - 6 = 56) // => h3_m h3_lt.
  have hrm1 := modz_cmp (W64.to_uint x1) (exp 2 60) h60_pos.
  have hrm2 := modz_cmp (W64.to_uint x2) (exp 2 58) h58_pos.
  have hrm3 := modz_cmp (W64.to_uint x3) (exp 2 56) h56_pos.
  have hg1_u : W64.to_uint (((x0 `>>` W8.of_int 62) `|` (x1 `<<` W8.of_int 2)) `&` M62)
             = W64.to_uint x0 %/ B62 + 4 * (W64.to_uint x1 %% exp 2 60).
  - by rewrite h1_m modz_small; smt(divz_ge0 B62_pos).
  have hg2_u : W64.to_uint (((x1 `>>` W8.of_int 60) `|` (x2 `<<` W8.of_int 4)) `&` M62)
             = W64.to_uint x1 %/ exp 2 60 + 16 * (W64.to_uint x2 %% exp 2 58).
  - by rewrite h2_m modz_small; smt(divz_ge0 B62_pos).
  have hg3_u : W64.to_uint (((x2 `>>` W8.of_int 58) `|` (x3 `<<` W8.of_int 6)) `&` M62)
             = W64.to_uint x2 %/ exp 2 58 + 64 * (W64.to_uint x3 %% exp 2 56).
  - by rewrite h3_m modz_small; smt(divz_ge0 B62_pos).
  have hg4_u : W64.to_uint (x3 `>>` W8.of_int 56) = W64.to_uint x3 %/ exp 2 56 by rewrite W64.shr_div_le //.
  have hg4_lt : W64.to_uint (x3 `>>` W8.of_int 56) < 256.
  - rewrite hg4_u.
    have hd3 := divz_eq (W64.to_uint x3) (exp 2 56).
    have h64 : exp 2 56 * 256 = W by rewrite W_eq_4_B62 -hexp56; ring.
    have hprod : exp 2 56 * (W64.to_uint x3 %/ exp 2 56) = W64.to_uint x3 - W64.to_uint x3 %% exp 2 56 by rewrite {2}hd3; ring.
    have hlt_w : exp 2 56 * (W64.to_uint x3 %/ exp 2 56) < exp 2 56 * 256 by rewrite hprod h64; smt().
    exact (cancel_pos_lt (exp 2 56) (W64.to_uint x3 %/ exp 2 56) 256 h56_pos hlt_w).
  have hg4_s : W64.to_sint (x3 `>>` W8.of_int 56) = W64.to_uint (x3 `>>` W8.of_int 56).
  - apply w64_to_sint_uint_small; rewrite W_half_eq_2_B62 /B62; smt().
  split; [rewrite hg0; have := modz_cmp (W64.to_uint x0) B62 B62_pos; smt() |].
  split; [by rewrite hg1_u; smt() |].
  split; [by rewrite hg2_u; smt() |].
  split; [by rewrite hg3_u; smt() |].
  split; [smt() |].
  rewrite /val5s /val4 hg0 hg1_u hg2_u hg3_u hg4_s hg4_u.
  have dx0 := divz_eq (W64.to_uint x0) B62.
  have dx1 := divz_eq (W64.to_uint x1) (exp 2 60).
  have dx2 := divz_eq (W64.to_uint x2) (exp 2 58).
  have dx3 := divz_eq (W64.to_uint x3) (exp 2 56).
  have hx0_d : W64.to_uint x0 %% B62 + B62 * (W64.to_uint x0 %/ B62) = W64.to_uint x0 by smt().
  have hx1_d : W64.to_uint x1 %% exp 2 60 + exp 2 60 * (W64.to_uint x1 %/ exp 2 60) = W64.to_uint x1 by smt().
  have hx2_d : W64.to_uint x2 %% exp 2 58 + exp 2 58 * (W64.to_uint x2 %/ exp 2 58) = W64.to_uint x2 by smt().
  have hx3_d : W64.to_uint x3 %% exp 2 56 + exp 2 56 * (W64.to_uint x3 %/ exp 2 56) = W64.to_uint x3 by smt().
  have h1s : B62 * (W64.to_uint x0 %/ B62 + 4 * (W64.to_uint x1 %% exp 2 60))
           = B62 * (W64.to_uint x0 %/ B62) + W * (W64.to_uint x1 %% exp 2 60)
           by rewrite W_eq_4_B62; ring.
  have h2s : B62_2 * (W64.to_uint x1 %/ exp 2 60 + 16 * (W64.to_uint x2 %% exp 2 58))
           = W * (exp 2 60 * (W64.to_uint x1 %/ exp 2 60)) + W2 * (W64.to_uint x2 %% exp 2 58)
           by rewrite /W2 W_eq_4_B62 /B62_2 -hexp60; ring.
  have h3s : B62_3 * (W64.to_uint x2 %/ exp 2 58 + 64 * (W64.to_uint x3 %% exp 2 56))
           = W2 * (exp 2 58 * (W64.to_uint x2 %/ exp 2 58)) + W3 * (W64.to_uint x3 %% exp 2 56)
           by rewrite /W3 /W2 W_eq_4_B62 /B62_3 /B62_2 -hexp58; ring.
  have h4s : B62_4 * (W64.to_uint x3 %/ exp 2 56)
           = W3 * (exp 2 56 * (W64.to_uint x3 %/ exp 2 56))
           by rewrite /W3 /W2 W_eq_4_B62 /B62_4 /B62_3 /B62_2 -hexp56; ring.
  rewrite h1s h2s h3s h4s.
  have ->: W64.to_uint x0 %% B62 + (B62 * (W64.to_uint x0 %/ B62) + W * (W64.to_uint x1 %% exp 2 60))
         + (W * (exp 2 60 * (W64.to_uint x1 %/ exp 2 60)) + W2 * (W64.to_uint x2 %% exp 2 58))
         + (W2 * (exp 2 58 * (W64.to_uint x2 %/ exp 2 58)) + W3 * (W64.to_uint x3 %% exp 2 56))
         + W3 * (exp 2 56 * (W64.to_uint x3 %/ exp 2 56))
         = (W64.to_uint x0 %% B62 + B62 * (W64.to_uint x0 %/ B62))
         + W * (W64.to_uint x1 %% exp 2 60 + exp 2 60 * (W64.to_uint x1 %/ exp 2 60))
         + W2 * (W64.to_uint x2 %% exp 2 58 + exp 2 58 * (W64.to_uint x2 %/ exp 2 58))
         + W3 * (W64.to_uint x3 %% exp 2 56 + exp 2 56 * (W64.to_uint x3 %/ exp 2 56)) by ring.
  by rewrite hx0_d hx1_d hx2_d hx3_d.
qed.

lemma pack5to4_spec (l0 l1 l2 l3 l4 : W64.t) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 <= W64.to_sint l4 <= 255 =>
  let x0 = l0 `|` (l1 `<<` W8.of_int 62) in
  let x1 = (l1 `>>` W8.of_int 2) `|` (l2 `<<` W8.of_int 60) in
  let x2 = (l2 `>>` W8.of_int 4) `|` (l3 `<<` W8.of_int 58) in
  let x3 = (l3 `>>` W8.of_int 6) `|` (l4 `<<` W8.of_int 56) in
  val4 x0 x1 x2 x3 = val5s l0 l1 l2 l3 l4.
proof.
  move=> hl0 hl1 hl2 hl3 hl4 /=.
  have hl4_u : W64.to_uint l4 = W64.to_sint l4.
  - by rewrite eq_sym w64_to_sint_nneg //; smt().
  have h62 : B62 = exp 2 62 by exact B62_exp.
  have h60 : exp 2 60 * 4 = B62 by rewrite B62_exp (_ : 62 = 60 + 2) // exprD_nneg // pow2_2.
  have h58 : exp 2 58 * 16 = B62 by rewrite B62_exp (_ : 62 = 58 + 4) // exprD_nneg // pow2_4.
  have h56 : exp 2 56 * 64 = B62 by rewrite B62_exp (_ : 62 = 56 + 6) // exprD_nneg // (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
  have h60_pos : 0 < exp 2 60 by apply pow2_ge0.
  have h58_pos : 0 < exp 2 58 by apply pow2_ge0.
  have h56_pos : 0 < exp 2 56 by apply pow2_ge0.
  have hdisj0 : l0 `&` (l1 `<<` W8.of_int 62) = W64.zero by rewrite W64.andwC shl_lt_disjoint // -B62_exp.
  have hdisj1 : (l1 `>>` W8.of_int 2) `&` (l2 `<<` W8.of_int 60) = W64.zero.
  - rewrite W64.andwC shl_lt_disjoint // W64.shr_div_le // pow2_2.
    have := divz_eq (W64.to_uint l1) 4; have : 0 <= W64.to_uint l1 %% 4 < 4 by apply modz_cmp.
    smt().
  have hdisj2 : (l2 `>>` W8.of_int 4) `&` (l3 `<<` W8.of_int 58) = W64.zero.
  - rewrite W64.andwC shl_lt_disjoint // W64.shr_div_le // pow2_4.
    have := divz_eq (W64.to_uint l2) 16; have : 0 <= W64.to_uint l2 %% 16 < 16 by apply modz_cmp.
    smt().
  have hdisj3 : (l3 `>>` W8.of_int 6) `&` (l4 `<<` W8.of_int 56) = W64.zero.
  - rewrite W64.andwC shl_lt_disjoint // W64.shr_div_le //.
    have ->: exp 2 6 = 64 by rewrite (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
    have := divz_eq (W64.to_uint l3) 64; have : 0 <= W64.to_uint l3 %% 64 < 64 by apply modz_cmp.
    smt().
  have hx0 : W64.to_uint (l0 `|` (l1 `<<` W8.of_int 62)) = W64.to_uint l0 + B62 * (W64.to_uint l1 %% 4).
  - rewrite (W64.to_uint_orw_disjoint _ _ hdisj0) (W64.shl_shlw 62 l1 _) 1:// W64.to_uint_shl // W64_mod -B62_exp.
    have d := divz_eq (W64.to_uint l1) 4; have r : 0 <= W64.to_uint l1 %% 4 < 4 by apply modz_cmp.
    have ->: W64.to_uint l1 * B62 = (W64.to_uint l1 %% 4) * B62 + (W64.to_uint l1 %/ 4) * W by rewrite W_eq_4_B62 {1}d; ring.
    rewrite modzMDr modz_small; [rewrite W_eq_4_B62; smt(B62_pos) | by ring].
  have hx1 : W64.to_uint ((l1 `>>` W8.of_int 2) `|` (l2 `<<` W8.of_int 60)) = W64.to_uint l1 %/ 4 + exp 2 60 * (W64.to_uint l2 %% 16).
  - rewrite (W64.to_uint_orw_disjoint _ _ hdisj1) W64.shr_div_le // pow2_2 (W64.shl_shlw 60 l2 _) 1:// W64.to_uint_shl // W64_mod.
    have d := divz_eq (W64.to_uint l2) 16; have r : 0 <= W64.to_uint l2 %% 16 < 16 by apply modz_cmp.
    have ->: W64.to_uint l2 * exp 2 60 = exp 2 60 * (W64.to_uint l2 %% 16) + (W64.to_uint l2 %/ 16) * W.
    + rewrite W_eq_4_B62 -h60 {1}d; ring.
    have hle1 : exp 2 60 * (W64.to_uint l2 %% 16) <= exp 2 60 * 15 by apply ler_wpmul2l; smt().
    have hdiff1 : 4 * (exp 2 60 * 4) - exp 2 60 * 15 = exp 2 60 by ring.
    have hlt1 : exp 2 60 * 15 < W by rewrite W_eq_4_B62 -h60; smt().
    rewrite modzMDr modz_small; [smt(mulr_ge0) | by ring].
  have hx2 : W64.to_uint ((l2 `>>` W8.of_int 4) `|` (l3 `<<` W8.of_int 58)) = W64.to_uint l2 %/ 16 + exp 2 58 * (W64.to_uint l3 %% 64).
  - rewrite (W64.to_uint_orw_disjoint _ _ hdisj2) W64.shr_div_le // pow2_4 (W64.shl_shlw 58 l3 _) 1:// W64.to_uint_shl // W64_mod.
    have d := divz_eq (W64.to_uint l3) 64; have r : 0 <= W64.to_uint l3 %% 64 < 64 by apply modz_cmp.
    have ->: W64.to_uint l3 * exp 2 58 = exp 2 58 * (W64.to_uint l3 %% 64) + (W64.to_uint l3 %/ 64) * W.
    + rewrite W_eq_4_B62 -h58 {1}d; ring.
    have hle2 : exp 2 58 * (W64.to_uint l3 %% 64) <= exp 2 58 * 63 by apply ler_wpmul2l; smt().
    have hdiff2 : 4 * (exp 2 58 * 16) - exp 2 58 * 63 = exp 2 58 by ring.
    have hlt2 : exp 2 58 * 63 < W by rewrite W_eq_4_B62 -h58; smt().
    rewrite modzMDr modz_small; [smt(mulr_ge0) | by ring].
  have hx3 : W64.to_uint ((l3 `>>` W8.of_int 6) `|` (l4 `<<` W8.of_int 56)) = W64.to_uint l3 %/ 64 + exp 2 56 * W64.to_sint l4.
  - rewrite (W64.to_uint_orw_disjoint _ _ hdisj3) W64.shr_div_le // (W64.shl_shlw 56 l4 _) 1:// W64.to_uint_shl // W64_mod hl4_u.
    have ->: exp 2 6 = 64 by rewrite (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
    have h256 : exp 2 56 * 256 = W by rewrite W_eq_4_B62 -h56; ring.
    have hle3 : exp 2 56 * W64.to_sint l4 <= exp 2 56 * 255 by apply ler_wpmul2l; smt().
    have hdiff3 : exp 2 56 * 256 - exp 2 56 * 255 = exp 2 56 by ring.
    rewrite modz_small; [rewrite -h256; smt(mulr_ge0) | by ring].
  have h1s : 4 * (W64.to_uint l1 %/ 4 + exp 2 60 * (W64.to_uint l2 %% 16))
           = 4 * (W64.to_uint l1 %/ 4) + B62 * (W64.to_uint l2 %% 16) by rewrite -h60; ring.
  have h2s : 4 * 4 * (W64.to_uint l2 %/ 16 + exp 2 58 * (W64.to_uint l3 %% 64))
           = 16 * (W64.to_uint l2 %/ 16) + B62 * (W64.to_uint l3 %% 64) by rewrite -h58; ring.
  have h3s : 4 * 4 * 4 * (W64.to_uint l3 %/ 64 + exp 2 56 * W64.to_sint l4)
           = 64 * (W64.to_uint l3 %/ 64) + B62 * W64.to_sint l4 by rewrite -h56; ring.
  rewrite /val4 /val5s hx0 hx1 hx2 hx3 /W3 /W2 /B62_4 /B62_3 /B62_2 W_eq_4_B62.
  have ->: W64.to_uint l0 + B62 * (W64.to_uint l1 %% 4)
         + 4 * B62 * (W64.to_uint l1 %/ 4 + exp 2 60 * (W64.to_uint l2 %% 16))
         + (4 * B62) * (4 * B62) * (W64.to_uint l2 %/ 16 + exp 2 58 * (W64.to_uint l3 %% 64))
         + (4 * B62) * (4 * B62) * (4 * B62) * (W64.to_uint l3 %/ 64 + exp 2 56 * W64.to_sint l4)
         = W64.to_uint l0
         + B62 * (W64.to_uint l1 %% 4 + 4 * (W64.to_uint l1 %/ 4 + exp 2 60 * (W64.to_uint l2 %% 16)))
         + B62 * B62 * (4 * 4 * (W64.to_uint l2 %/ 16 + exp 2 58 * (W64.to_uint l3 %% 64)))
         + B62 * B62 * B62 * (4 * 4 * 4 * (W64.to_uint l3 %/ 64 + exp 2 56 * W64.to_sint l4)) by ring.
  rewrite h1s h2s h3s.
  have d1 := divz_eq (W64.to_uint l1) 4.
  have d2 := divz_eq (W64.to_uint l2) 16.
  have d3 := divz_eq (W64.to_uint l3) 64.
  smt().
qed.

(* 8. Conditional addition of modulus, constant-time negation, and conditional select *)
lemma cond_add_mod5s_spec (l0 l1 l2 l3 l4 m0 m1 m2 m3 m4 : W64.t) :
  let M = val5s m0 m1 m2 m3 m4 in
  0 < M < W4 =>
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 => W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  -512 <= W64.to_sint l4 <= 255 =>
  W64.to_uint m0 < B62 => W64.to_uint m1 < B62 => W64.to_uint m2 < B62 => W64.to_uint m3 < B62 =>
  0 <= W64.to_sint m4 <= 255 =>
  -2 * M <= val5s l0 l1 l2 l3 l4 < M =>
  let mask = l4 `|>>` W8.of_int 63 in
  let c0 = l0 + (m0 `&` mask) in
  let l0' = c0 `&` M62 in
  let c1 = (c0 `>>` W8.of_int 62) + l1 + (m1 `&` mask) in
  let l1' = c1 `&` M62 in
  let c2 = (c1 `>>` W8.of_int 62) + l2 + (m2 `&` mask) in
  let l2' = c2 `&` M62 in
  let c3 = (c2 `>>` W8.of_int 62) + l3 + (m3 `&` mask) in
  let l3' = c3 `&` M62 in
  let l4' = l4 + (c3 `>>` W8.of_int 62) + (m4 `&` mask) in
  W64.to_uint l0' < B62 /\ W64.to_uint l1' < B62 /\ W64.to_uint l2' < B62 /\ W64.to_uint l3' < B62 /\
  -512 <= W64.to_sint l4' <= 255 /\
  val5s l0' l1' l2' l3' l4' = val5s l0 l1 l2 l3 l4 + (if val5s l0 l1 l2 l3 l4 < 0 then M else 0).
proof.
  move=> /= [hM0 hMW] hl0 hl1 hl2 hl3 hl4 hm0 hm1 hm2 hm3 hm4 hrange.
  have hl_neg : (W64.to_sint l4 < 0) <=> (val5s l0 l1 l2 l3 l4 < 0).
  - have hlow := val5s_low4_bounds l0 l1 l2 l3 hl0 hl1 hl2 hl3.
    rewrite /val5s; smt(B62_pos).
  have hmask : l4 `|>>` W8.of_int 63 = (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero).
  - by rewrite sar63_mask hl_neg.
  have hB2_lt_W : 2 * B62 < W by rewrite W_eq_4_B62; smt(B62_pos).
  have hstep : forall (cin l m : W64.t),
    0 <= W64.to_uint cin <= 1 => W64.to_uint l < B62 => W64.to_uint m < B62 =>
    W64.to_uint (cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) =
      W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0) /\
    W64.to_uint ((cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `&` M62) < B62 /\
    0 <= W64.to_uint ((cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62) <= 1 /\
    W64.to_uint ((cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `&` M62)
      + B62 * W64.to_uint ((cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62)
      = W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0).
  - move=> cin l m hcin hl hm.
    have hms : W64.to_uint (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))
             = (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0).
    + by case (val5s l0 l1 l2 l3 l4 < 0) => _ /=; rewrite ?andw_onew_r ?andw_zero_r ?W64.to_uint0.
    have hsum_u : W64.to_uint (cin + l + (m `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)))
                = W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0).
    + rewrite !W64.to_uintD hms ?W64_mod; have := to_uint_bound l; have := to_uint_bound m; smt().
    have hsum_bd : 0 <= W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0) < 2 * B62.
    + have := to_uint_bound l; have := to_uint_bound m; smt(B62_pos).
    rewrite and_M62 W64.shr_div_le // -B62_exp hsum_u.
    have hd := divz_eq (W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0)) B62.
    have hr := modz_cmp (W64.to_uint cin + W64.to_uint l + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_uint m else 0)) B62 B62_pos.
    smt().
  rewrite hmask.
  have h0cin : 0 <= W64.to_uint W64.zero <= 1 by rewrite W64.to_uint0.
  have hs0 := hstep W64.zero l0 m0 h0cin hl0 hm0.
  move: hs0; rewrite addw_zero_l W64.to_uint0 /=; move=> [hc0_u [hl0'_lt [hc0_s heq0]]].
  have hs1 := hstep ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62) l1 m1 hc0_s hl1 hm1.
  move: hs1 => [hc1_u [hl1'_lt [hc1_s heq1]]].
  pose c1_w := ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62) + l1 + (m1 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)).
  have hs2 := hstep (c1_w `>>` W8.of_int 62) l2 m2 hc1_s hl2 hm2.
  move: hs2 => [hc2_u [hl2'_lt [hc2_s heq2]]].
  pose c2_w := (c1_w `>>` W8.of_int 62) + l2 + (m2 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)).
  have hs3 := hstep (c2_w `>>` W8.of_int 62) l3 m3 hc2_s hl3 hm3.
  move: hs3 => [hc3_u [hl3'_lt [hc3_s heq3]]].
  pose c3_w := (c2_w `>>` W8.of_int 62) + l3 + (m3 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)).
  have hm4_s : W64.to_sint (m4 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))
             = (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_sint m4 else 0).
  - by case (val5s l0 l1 l2 l3 l4 < 0) => _ /=; [rewrite ?andw_onew_r | rewrite ?andw_zero_r W64.to_sintE /W64.smod ?W64.to_uint0 /=].
  have hc3_sint : W64.to_sint (c3_w `>>` W8.of_int 62) = W64.to_uint (c3_w `>>` W8.of_int 62).
  - apply w64_to_sint_uint_small; rewrite W_half_eq_2_B62 /B62; smt().
  have hl4'_s : W64.to_sint (l4 + (c3_w `>>` W8.of_int 62) + (m4 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)))
              = W64.to_sint l4 + W64.to_uint (c3_w `>>` W8.of_int 62) + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_sint m4 else 0).
  - have hl4c : W64.to_sint (l4 + (c3_w `>>` W8.of_int 62)) = W64.to_sint l4 + W64.to_uint (c3_w `>>` W8.of_int 62).
    + apply (w64_sint_D _ _ _ _ _ hc3_sint _); [done | rewrite W_half_eq_2_B62 /B62; smt()].
    apply (w64_sint_D _ _ _ _ hl4c hm4_s _); rewrite W_half_eq_2_B62 /B62; smt().
  have hval : val5s ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `&` M62)
                    (c1_w `&` M62) (c2_w `&` M62) (c3_w `&` M62)
                    (l4 + (c3_w `>>` W8.of_int 62) + (m4 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero)))
            = val5s l0 l1 l2 l3 l4 + (if val5s l0 l1 l2 l3 l4 < 0 then val5s m0 m1 m2 m3 m4 else 0).
  - rewrite /val5s hl4'_s.
    have ->: W64.to_uint ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `&` M62)
           + B62 * W64.to_uint (c1_w `&` M62) + B62_2 * W64.to_uint (c2_w `&` M62)
           + B62_3 * W64.to_uint (c3_w `&` M62)
           + B62_4 * (W64.to_sint l4 + W64.to_uint (c3_w `>>` W8.of_int 62) + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_sint m4 else 0))
           = (W64.to_uint ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `&` M62)
              + B62 * W64.to_uint ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62))
           + B62 * (W64.to_uint (c1_w `&` M62) + B62 * W64.to_uint (c1_w `>>` W8.of_int 62) - W64.to_uint ((l0 + (m0 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) `>>` W8.of_int 62))
           + B62_2 * (W64.to_uint (c2_w `&` M62) + B62 * W64.to_uint (c2_w `>>` W8.of_int 62) - W64.to_uint (c1_w `>>` W8.of_int 62))
           + B62_3 * (W64.to_uint (c3_w `&` M62) + B62 * W64.to_uint (c3_w `>>` W8.of_int 62) - W64.to_uint (c2_w `>>` W8.of_int 62))
           + B62_4 * (W64.to_sint l4 + (if val5s l0 l1 l2 l3 l4 < 0 then W64.to_sint m4 else 0))
           by rewrite /B62_4 /B62_3 /B62_2; ring.
    rewrite heq0 heq1 heq2 heq3.
    case (val5s l0 l1 l2 l3 l4 < 0) => [hn | hp].
    + have hn' : W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4 < 0 by rewrite -/val5s.
      have hif1 : (if W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4 < 0 then W64.to_uint m0 + B62 * W64.to_uint m1 + B62_2 * W64.to_uint m2 + B62_3 * W64.to_uint m3 + B62_4 * W64.to_sint m4 else 0) = W64.to_uint m0 + B62 * W64.to_uint m1 + B62_2 * W64.to_uint m2 + B62_3 * W64.to_uint m3 + B62_4 * W64.to_sint m4 by smt().
      by rewrite hif1; ring.
    + have hp' : !(W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4 < 0) by rewrite -/val5s.
      have hif1 : (if W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4 < 0 then W64.to_uint m0 + B62 * W64.to_uint m1 + B62_2 * W64.to_uint m2 + B62_3 * W64.to_uint m3 + B62_4 * W64.to_sint m4 else 0) = 0 by smt().
      by rewrite hif1; ring.
  have htop : -512 <= W64.to_sint (l4 + (c3_w `>>` W8.of_int 62) + (m4 `&` (if val5s l0 l1 l2 l3 l4 < 0 then W64.onew else W64.zero))) <= 255.
  - apply (val5s_top_bound_le _ _ _ _ _ (val5s m0 m1 m2 m3 m4) hl0'_lt hl1'_lt hl2'_lt hl3'_lt hM0 hMW _).
    rewrite hval; smt().
  smt().
qed.

lemma cond_neg5s_spec (l0 l1 l2 l3 l4 : W64.t) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  -256 <= W64.to_sint l4 <= 255 =>
  let c0 = W64.zero - l0 in
  let ng0 = c0 `&` M62 in
  let c1 = (c0 `|>>` W8.of_int 63) - l1 in
  let ng1 = c1 `&` M62 in
  let c2 = (c1 `|>>` W8.of_int 63) - l2 in
  let ng2 = c2 `&` M62 in
  let c3 = (c2 `|>>` W8.of_int 63) - l3 in
  let ng3 = c3 `&` M62 in
  let ng4 = (c3 `|>>` W8.of_int 63) - l4 in
  W64.to_uint ng0 < B62 /\ W64.to_uint ng1 < B62 /\ W64.to_uint ng2 < B62 /\ W64.to_uint ng3 < B62 /\
  -256 <= W64.to_sint ng4 <= 256 /\
  val5s ng0 ng1 ng2 ng3 ng4 = - val5s l0 l1 l2 l3 l4.
proof.
  move=> hl0 hl1 hl2 hl3 hl4 /=.
  have hneg_step : forall (cin l : W64.t),
    -1 <= W64.to_sint cin <= 0 => 0 <= W64.to_uint l < B62 =>
    W64.to_sint (cin - l) = W64.to_sint cin - W64.to_uint l /\
    -1 <= W64.to_sint ((cin - l) `|>>` W8.of_int 63) <= 0 /\
    W64.to_uint ((cin - l) `&` M62) < B62 /\
    W64.to_uint ((cin - l) `&` M62) + B62 * W64.to_sint ((cin - l) `|>>` W8.of_int 63)
      = W64.to_sint cin - W64.to_uint l.
  - move=> cin l hcin hl.
    have hl_s : W64.to_sint l = W64.to_uint l.
    + apply w64_to_sint_uint_small; rewrite W_half_eq_2_B62 /B62; smt().
    have hdiff_s : W64.to_sint (cin - l) = W64.to_sint cin - W64.to_uint l.
    + by apply (w64_sint_B cin l (W64.to_sint cin) (W64.to_uint l) _ hl_s _); [done | rewrite W_half_eq_2_B62 /B62; smt()].
    have hmod : (cin - l) `&` M62 = W64.of_int ((W64.to_sint cin - W64.to_uint l) %% B62).
    + apply W64.to_uint_eq; rewrite and_M62 W64.of_uintK ?W64_mod.
      have hm := w64_sint_mod_W (cin - l); rewrite hdiff_s in hm.
      have hdivB : B62 %| W by rewrite W_eq_4_B62; apply dvdz_mull; apply dvdzz.
      have h0 : W64.to_uint (cin - l) %% B62 = (W64.to_sint cin - W64.to_uint l) %% B62.
      * by rewrite -(modz_dvd (W64.to_uint (cin - l)) W B62 hdivB) -hm (modz_dvd _ W B62 hdivB).
      have hrc := modz_cmp (W64.to_sint cin - W64.to_uint l) B62 B62_pos.
      have hbd_w : 0 <= (W64.to_sint cin - W64.to_uint l) %% B62 < W by rewrite W_eq_4_B62; smt(B62_pos).
      by rewrite h0 (modz_small _ W hbd_w).
    have hsar : W64.to_sint ((cin - l) `|>>` W8.of_int 63)
              = (if W64.to_sint cin - W64.to_uint l < 0 then -1 else 0).
    + rewrite sar63_mask hdiff_s; case (W64.to_sint cin - W64.to_uint l < 0) => _ /=;
        [by rewrite W64.to_sintE /W64.smod ?W64.to_uint_onew /= |
         by rewrite W64.to_sintE /W64.smod ?W64.to_uint0 /=].
    rewrite hmod W64.of_uintK ?W64_mod.
    have hrc := modz_cmp (W64.to_sint cin - W64.to_uint l) B62 B62_pos.
    have hbd_w : 0 <= (W64.to_sint cin - W64.to_uint l) %% B62 < W by rewrite W_eq_4_B62; smt(B62_pos).
    rewrite (modz_small _ W hbd_w).
    rewrite hdiff_s hsar.
    have hd := divz_eq (W64.to_sint cin - W64.to_uint l) B62.
    have hq_eq : (W64.to_sint cin - W64.to_uint l) %/ B62
               = (if W64.to_sint cin - W64.to_uint l < 0 then -1 else 0).
    + by move: hl hrc hd; rewrite /B62 => ? ? ?; smt().
    by move: hl hrc hd hq_eq; rewrite /B62 => ? ? ? ?; smt().
  have hc0_in : -1 <= W64.to_sint W64.zero <= 0 by rewrite W64.to_sintE /W64.smod W64.to_uint0 /=.
  have hl0_in : 0 <= W64.to_uint l0 < B62 by have := to_uint_bound l0; smt().
  have hs0 := hneg_step W64.zero l0 hc0_in hl0_in.
  have hz_s : W64.to_sint W64.zero = 0 by rewrite W64.to_sintE /W64.smod W64.to_uint0 /=.
  have h0_sub_l0 : W64.zero - l0 = -l0 by apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN W64.to_uint0 /= ?W64_mod; smt().
  move: hs0; rewrite hz_s h0_sub_l0; move=> [hd0 [hc1_s [hng0_lt heq0]]].
  have hl1_in : 0 <= W64.to_uint l1 < B62 by have := to_uint_bound l1; smt().
  have hs1 := hneg_step ((-l0) `|>>` W8.of_int 63) l1 hc1_s hl1_in.
  move: hs1 => [hd1 [hc2_s [hng1_lt heq1]]].
  have hl2_in : 0 <= W64.to_uint l2 < B62 by have := to_uint_bound l2; smt().
  have hs2 := hneg_step ((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) l2 hc2_s hl2_in.
  move: hs2 => [hd2 [hc3_s [hng2_lt heq2]]].
  have hl3_in : 0 <= W64.to_uint l3 < B62 by have := to_uint_bound l3; smt().
  have hs3 := hneg_step ((((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) - l2) `|>>` W8.of_int 63) l3 hc3_s hl3_in.
  move: hs3 => [hd3 [hc4_s [hng3_lt heq3]]].
  pose c4 := (((((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) - l2) `|>>` W8.of_int 63) - l3) `|>>` W8.of_int 63.
  have hng4_s : W64.to_sint (c4 - l4) = W64.to_sint c4 - W64.to_sint l4.
  - by apply (w64_sint_B c4 l4 (W64.to_sint c4) (W64.to_sint l4) _ _ _); [done | done | rewrite W_half_eq_2_B62 /B62; smt()].
  have hc4_bd : -1 <= W64.to_sint c4 <= 0 by exact hc4_s.
  split => //; split => //; split => //; split => //; split; first by rewrite hng4_s; smt().
  rewrite /val5s hng4_s.
  have ->: - (W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4)
         = (0 - W64.to_uint l0)
         + B62 * (W64.to_sint ((-l0) `|>>` W8.of_int 63) - W64.to_uint l1 - W64.to_sint ((-l0) `|>>` W8.of_int 63))
         + B62_2 * (W64.to_sint ((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) - W64.to_uint l2 - W64.to_sint ((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63))
         + B62_3 * (W64.to_sint ((((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) - l2) `|>>` W8.of_int 63) - W64.to_uint l3 - W64.to_sint ((((((-l0) `|>>` W8.of_int 63) - l1) `|>>` W8.of_int 63) - l2) `|>>` W8.of_int 63))
         + B62_4 * (W64.to_sint c4 - W64.to_sint l4 - W64.to_sint c4)
         by rewrite /B62_4 /B62_3 /B62_2; ring.
  by rewrite -heq0 -heq1 -heq2 -heq3 /B62_4 /B62_3 /B62_2 /c4; ring.
qed.

lemma cselect_word_eq (l ng mask : W64.t) :
  (mask = W64.onew \/ mask = W64.zero) =>
  (l `&` W64.invw mask) `|` (ng `&` mask) = (if mask = W64.onew then ng else l).
proof.
  case => -> /=.
  - by rewrite invw_onew ?andw_zero_r ?andw_onew_r ?W64.or0w.
  - have ->: (W64.zero = W64.onew) = false by rewrite W64.to_uint_eq W64.to_uint_onew W64.to_uint0.
    by rewrite /= invw_zero ?andw_onew_r ?andw_zero_r ?W64.orw0.
qed.

lemma val5s_top_bound_tight (l0 l1 l2 l3 l4 : W64.t) (M : int) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 < M => M < W4 => -M < val5s l0 l1 l2 l3 l4 < M =>
  -256 <= W64.to_sint l4 <= 255.
proof.
  move=> h0 h1 h2 h3 hM hMW [hlo hhi].
  have hlow := val5s_low4_bounds l0 l1 l2 l3 h0 h1 h2 h3.
  move: hMW; rewrite -B62_4_bounds => hMW.
  move: hlo hhi; rewrite /val5s.
  pose low := W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3.
  have h4pos : 0 < B62_4 by rewrite /B62_4 /B62_3 /B62_2 /B62.
  move=> hlow_gt hhigh_lt.
  have hl4_lo : B62_4 * (-257) < B62_4 * W64.to_sint l4.
  - have : -(B62_4 * 256) < low + B62_4 * W64.to_sint l4 by smt().
    smt().
  have hl4_hi : B62_4 * W64.to_sint l4 < B62_4 * 256 by smt().
  split; [have := cancel_pos_lt B62_4 (-257) (W64.to_sint l4) h4pos hl4_lo; smt() |
          have := cancel_pos_lt B62_4 (W64.to_sint l4) 256 h4pos hl4_hi; smt()].
qed.

lemma val5s_top_bound_nneg (l0 l1 l2 l3 l4 : W64.t) (M : int) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 < M => M < W4 => 0 <= val5s l0 l1 l2 l3 l4 < M =>
  0 <= W64.to_sint l4 <= 255.
proof.
  move=> h0 h1 h2 h3 hM hMW [hlo hhi].
  have hlow := val5s_low4_bounds l0 l1 l2 l3 h0 h1 h2 h3.
  move: hMW; rewrite -B62_4_bounds => hMW.
  move: hlo hhi; rewrite /val5s.
  pose low := W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3.
  have h4pos : 0 < B62_4 by rewrite /B62_4 /B62_3 /B62_2 /B62.
  move=> hlow_ge hhigh_lt.
  have hl4_lo : B62_4 * (-1) < B62_4 * W64.to_sint l4 by smt().
  have hl4_hi : B62_4 * W64.to_sint l4 < B62_4 * 256 by smt().
  split; [have := cancel_pos_lt B62_4 (-1) (W64.to_sint l4) h4pos hl4_lo; smt() |
          have := cancel_pos_lt B62_4 (W64.to_sint l4) 256 h4pos hl4_hi; smt()].
qed.

lemma divstep_n_g0_f (k z f : int) :
  0 <= k => f %% 2 <> 0 =>
  (divstep_n k z f 0).`2 = f /\ (divstep_n k z f 0).`3 = 0.
proof.
  move=> hk hfodd.
  have [hm _] := divstep_mat_n_spec k z f 0 1 hk _ hfodd => //.
  rewrite (divstep_mat_n_g0 k z f 1 hk) /= in hm.
  smt().
qed.
