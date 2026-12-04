(* SafeGCD shared pure-integer algebra, 5x62-bit limb arithmetic, 128-bit signed MAC/ASR62, and 64-bit word divsteps *)

require import AllCore IntDiv Ring StdOrder IntMin.
from Jasmin require import JModel_x86.
require import Array4 Array5 Common Primes SafeGCDPoly.

import Ring.IntID IntOrder.

(* ============================================================================ *)
(* Section A: Pure-integer SafeGCD algebra, matrix transitions, and bounds      *)
(* ============================================================================ *)

op B62 : int = 4611686018427387904.
op M62_int : int = 4611686018427387903.
op M62 : W64.t = W64.of_int M62_int.

lemma B62_pos : 0 < B62 by done.
lemma B62_exp : B62 = exp 2 62.
proof.
  have h4  : exp 2 4  = 16 by exact pow2_4.
  have h8  : exp 2 8  = 256 by exact pow2_8.
  have h16 : exp 2 16 = 65536 by exact pow2_16.
  have h32 : exp 2 32 = 4294967296 by rewrite (_ : 32 = 16 + 16) // exprD_nneg // h16.
  have h30 : exp 2 30 = 1073741824 by rewrite (_ : 30 = 16 + 8 + 4 + 2) // !exprD_nneg // h16 h8 h4 pow2_2.
  rewrite (_ : 62 = 32 + 30) // exprD_nneg // h32 h30 /B62; by ring.
qed.

lemma W_eq_4_B62 : W = 4 * B62 by rewrite /W /B62.
lemma W_half_eq_2_B62 : W %/ 2 = 2 * B62 by rewrite /W /B62.
lemma B62_pow4_eq_4_W4 : B62 * B62 * B62 * B62 * 256 = W4 by rewrite /B62 /W4 /W3 /W2 /W.

lemma pow2_ge1 (k : int) : 0 <= k => 1 <= exp 2 k by move=> hk; have := pow2_ge0 k hk; smt().

lemma cancel_2_mod (M x y : int) :
  0 < M => M %% 2 <> 0 => (2 * x) %% M = (2 * y) %% M => x %% M = y %% M.
proof.
  move=> hM hodd hmod.
  have hdvd : M %| (2 * (y - x)).
  - have ->: 2 * (y - x) = 2 * y - 2 * x by ring.
    by rewrite -eqmodE hmod.
  have hM_eq : 1 = M - 2 * (M %/ 2) by have := divz_eq M 2; smt().
  have hdiff : y - x = M * (y - x) - (M %/ 2) * (2 * (y - x)).
  - have ->: M * (y - x) - (M %/ 2) * (2 * (y - x)) = (M - 2 * (M %/ 2)) * (y - x) by ring.
    by rewrite -hM_eq.
  have hdvd_yx : M %| (y - x).
  - rewrite hdiff; apply dvdzB.
    + apply dvdz_mulr; exact dvdzz.
    + exact (dvdz_mull M (M %/ 2) (2 * (y - x)) hdvd).
  rewrite eqmodE; exact hdvd_yx.
qed.

lemma cancel_pow2_mod (k M x y : int) :
  0 <= k => 0 < M => M %% 2 <> 0 =>
  (exp 2 k * x) %% M = (exp 2 k * y) %% M => x %% M = y %% M.
proof.
  move=> hk hM hodd; move: x y; elim/intind: k hk => [|i hi ih] x y hmod.
  - by rewrite expr0 in hmod.
  - rewrite exprS // in hmod.
    have hmod' : (2 * (exp 2 i * x)) %% M = (2 * (exp 2 i * y)) %% M.
    + by move: hmod; rewrite !mulrA.
    have h2 := cancel_2_mod M (exp 2 i * x) (exp 2 i * y) hM hodd hmod'.
    exact (ih x y h2).
qed.

lemma cancel_B62_mod (M x y : int) :
  0 < M => M %% 2 <> 0 => (B62 * x) %% M = (B62 * y) %% M => x %% M = y %% M.
proof. move=> hM hodd h; rewrite B62_exp in h; exact (cancel_pow2_mod 62 M x y _ hM hodd h). qed.

lemma divstep_f_odd_n (k z f g : int) :
  0 <= k => f %% 2 <> 0 => (divstep_n k z f g).`2 %% 2 <> 0.
proof.
  move=> hk hf; elim/intind: k hk => [|i hi ih].
  - by rewrite /divstep_n iter0.
  - rewrite /divstep_n iterS // -/(divstep_n i z f g) /=.
    exact (divstep_f_odd_any _ _ _ ih).
qed.

lemma divstep_max_bound (M z f g : int) :
  0 <= M => `|f| <= M => `|g| <= M => f %% 2 <> 0 =>
  `| (divstep z f g).`2 | <= M /\ `| (divstep z f g).`3 | <= M.
proof.
  move=> hM hf hg hfodd; rewrite /divstep.
  case (g %% 2 = 0) => [hge /= | hgo /=].
  - split; [exact hf |].
    have hdiv : 2 * (g %/ 2) = g by exact div2_exact.
    smt().
  - case (0 <= z) => [hz /= | hz /=].
    + split; [exact hf | smt()].
    + split; [exact hg | smt()].
qed.

lemma divstep_n_max_bound (k M z f g : int) :
  0 <= k => 0 <= M => `|f| <= M => `|g| <= M => f %% 2 <> 0 =>
  `| (divstep_n k z f g).`2 | <= M /\ `| (divstep_n k z f g).`3 | <= M.
proof.
  move=> hk hM hf hg hfodd; elim/intind: k hk => [|i hi [ihf ihg]].
  - by rewrite /divstep_n iter0.
  - rewrite /divstep_n iterS // -/(divstep_n i z f g) /=.
    exact (divstep_max_bound M _ _ _ hM ihf ihg (divstep_f_odd_n i z f g hi hfodd)).
qed.

lemma divstep_z_bound (B z f g : int) :
  `|z| <= B => `|(divstep z f g).`1| <= B + 1.
proof.
  move=> hz; rewrite /divstep.
  case (g %% 2 = 0) => [_|_ /=]; [smt() |].
  case (0 <= z) => /=; smt().
qed.

lemma divstep_n_z_bound (k z f g : int) :
  0 <= k => `|(divstep_n k z f g).`1| <= `|z| + k.
proof.
  move=> hk; elim/intind: k hk => [|i hi ih].
  - by rewrite /divstep_n iter0 /=; smt().
  - rewrite /divstep_n iterS // -/(divstep_n i z f g) /=.
    have h := divstep_z_bound (`|z| + i) (divstep_n i z f g).`1 (divstep_n i z f g).`2 (divstep_n i z f g).`3 ih.
    smt().
qed.

lemma divstep_dvd (k z f g : int) :
  f %% 2 <> 0 =>
  k %| (divstep z f g).`2 => k %| (divstep z f g).`3 =>
  k %| f /\ k %| g.
proof.
  move=> hfodd; rewrite /divstep.
  case (g %% 2 = 0) => [hge /= hkf hkg | hgo /=].
  - split; [exact hkf |].
    have <- : 2 * (g %/ 2) = g by exact div2_exact.
    exact (dvdz_mull _ _ _ hkg).
  - have hplus : (g + f) %% 2 = 0 by smt().
    have hminus : (g - f) %% 2 = 0 by smt().
    case (0 <= z) => [_ /= hkf hkg | _ /= hkg hkf].
    + split; [exact hkf |].
      have hsum : g + f = 2 * ((g + f) %/ 2) by rewrite eq_sym; exact div2_exact.
      have hksum : k %| (g + f) by rewrite hsum; exact (dvdz_mull _ _ _ hkg).
      have ->: g = (g + f) - f by ring.
      exact (dvdzB _ _ _ hksum hkf).
    + split; [| exact hkg].
      have hdiff : g - f = 2 * ((g - f) %/ 2) by rewrite eq_sym; exact div2_exact.
      have hkdiff : k %| (g - f) by rewrite hdiff; exact (dvdz_mull _ _ _ hkf).
      have ->: f = g - (g - f) by ring.
      exact (dvdzB _ _ _ hkg hkdiff).
qed.

lemma divstep_n_dvd (n k z f g : int) :
  0 <= n => f %% 2 <> 0 =>
  k %| (divstep_n n z f g).`2 => k %| (divstep_n n z f g).`3 =>
  k %| f /\ k %| g.
proof.
  move=> hn hfodd; elim/intind: n hn => [|i hi ih].
  - by rewrite /divstep_n iter0.
  - rewrite /divstep_n iterS // -/(divstep_n i z f g) /= => h2 h3.
    have [hf' hg'] := divstep_dvd k _ _ _ (divstep_f_odd_n i z f g hi hfodd) h2 h3.
    exact (ih hf' hg').
qed.

lemma safegcd_prime_final (M a_c z f g f_fin : int) (n : int) :
  0 <= n => prime M => M %% 2 <> 0 => 0 < a_c < M =>
  (divstep_n n z M a_c).`2 = f_fin => (divstep_n n z M a_c).`3 = 0 =>
  f_fin = 1 \/ f_fin = -1.
proof.
  move=> hn hprime hModd [ha0 haM] hf hg.
  have hf_dvd : f_fin %| f_fin by exact dvdzz.
  have hg_dvd : f_fin %| 0 by exact dvdz0.
  have h2 : f_fin %| (divstep_n n z M a_c).`2 by rewrite hf.
  have h3 : f_fin %| (divstep_n n z M a_c).`3 by rewrite hg.
  have [hM ha] := divstep_n_dvd n f_fin z M a_c hn hModd h2 h3.
  move: hprime; rewrite /prime => -[hM1 hdivM].
  case (hdivM f_fin hM) => hnorm.
  - smt().
  - have ha_div : `|f_fin| %| a_c by rewrite dvdz_norml.
    have hle : `|f_fin| <= `|a_c| by apply dvdz_le => //; smt().
    smt().
qed.

(* Transition matrix tracking scaled SafeGCD updates *)
op divstep_mat_step (z f g u v q r : int) : int * int * int * int * int * int * int =
  if g %% 2 = 0 then (z - 1, f, g %/ 2, 2 * u, 2 * v, q, r)
  else if 0 <= z then (z - 1, f, (g + f) %/ 2, 2 * u, 2 * v, q + u, r + v)
  else (-z - 2, g, (g - f) %/ 2, 2 * q, 2 * r, q - u, r - v).

op divstep_mat_n (k z f g S : int) : int * int * int * int * int * int * int =
  iter k (fun s : int * int * int * int * int * int * int =>
    divstep_mat_step s.`1 s.`2 s.`3 s.`4 s.`5 s.`6 s.`7) (z, f, g, S, 0, 0, S).

lemma divstep_mat_step_spec (z f g f0 g0 u v q r scale : int) :
  0 <= scale => f %% 2 <> 0 =>
  u * f0 + v * g0 = scale * f =>
  q * f0 + r * g0 = scale * g =>
  `|u| + `|v| <= scale =>
  `|q| + `|r| <= scale =>
  let s = divstep_mat_step z f g u v q r in
  (s.`1, s.`2, s.`3) = divstep z f g /\
  s.`4 * f0 + s.`5 * g0 = 2 * scale * s.`2 /\
  s.`6 * f0 + s.`7 * g0 = 2 * scale * s.`3 /\
  `|s.`4| + `|s.`5| <= 2 * scale /\
  `|s.`6| + `|s.`7| <= 2 * scale.
proof.
  move=> hsc hfodd hlin1 hlin2 hbd1 hbd2 /=.
  case (g %% 2 = 0) => [hge | hgo].
  - rewrite /divstep_mat_step /divstep hge /=.
    have h2g : 2 * (g %/ 2) = g by exact div2_exact.
    split; [(have ->: (2 * u) * f0 + (2 * v) * g0 = 2 * (u * f0 + v * g0) by ring); by rewrite hlin1; ring |].
    split; [by rewrite hlin2 (_ : 2 * scale * (g %/ 2) = scale * (2 * (g %/ 2))) 1:/# h2g |].
    split; smt().
  - rewrite /divstep_mat_step /divstep.
    have ->: (g %% 2 = 0) = false by smt().
    rewrite /=.
    case (0 <= z) => [hz /= | hz /=].
    + have h2gp : 2 * ((g + f) %/ 2) = g + f by apply div2_exact => /#.
      split; [(have ->: (2 * u) * f0 + (2 * v) * g0 = 2 * (u * f0 + v * g0) by ring); by rewrite hlin1; ring |].
      split.
      * have ->: (q + u) * f0 + (r + v) * g0 = (q * f0 + r * g0) + (u * f0 + v * g0) by ring.
        rewrite hlin1 hlin2.
        have ->: scale * g + scale * f = scale * (g + f) by ring.
        by rewrite -{1}h2gp; ring.
      * split; smt().
    + have h2gm : 2 * ((g - f) %/ 2) = g - f by apply div2_exact => /#.
      split; [(have ->: (2 * q) * f0 + (2 * r) * g0 = 2 * (q * f0 + r * g0) by ring); by rewrite hlin2; ring |].
      split.
      * have ->: (q - u) * f0 + (r - v) * g0 = (q * f0 + r * g0) - (u * f0 + v * g0) by ring.
        rewrite hlin1 hlin2.
        have ->: scale * g - scale * f = scale * (g - f) by ring.
        by rewrite -{1}h2gm; ring.
      * split; smt().
qed.

lemma divstep_mat_n_spec (k z f0 g0 S : int) :
  0 <= k => 0 < S => f0 %% 2 <> 0 =>
  let s = divstep_mat_n k z f0 g0 S in
  (s.`1, s.`2, s.`3) = divstep_n k z f0 g0 /\
  s.`4 * f0 + s.`5 * g0 = S * exp 2 k * s.`2 /\
  s.`6 * f0 + s.`7 * g0 = S * exp 2 k * s.`3 /\
  `|s.`4| + `|s.`5| <= S * exp 2 k /\
  `|s.`6| + `|s.`7| <= S * exp 2 k.
proof.
  move=> hk hS hfodd; elim/intind: k hk => [|i hi ih].
  - rewrite /divstep_mat_n /divstep_n !iter0 //=; smt().
  - rewrite /divstep_mat_n iterS // -/(divstep_mat_n i z f0 g0 S) /=.
    move: ih; case: (divstep_mat_n i z f0 g0 S) => z1 f1 g1 u1 v1 q1 r1 /= [hdv [hl1 [hl2 [hb1 hb2]]]].
    have hf1odd : f1 %% 2 <> 0.
    + have hfn := divstep_f_odd_n i z f0 g0 hi hfodd.
      by rewrite -hdv /= in hfn.
    have hsc : 0 <= S * exp 2 i by apply mulr_ge0; [smt() | by apply ltrW; apply pow2_ge0].
    have hst := divstep_mat_step_spec z1 f1 g1 f0 g0 u1 v1 q1 r1 (S * exp 2 i) hsc hf1odd hl1 hl2 hb1 hb2.
    move: hst => [hs1 [hs2 [hs3 [hs4 hs5]]]].
    rewrite exprS //; split.
    + rewrite /divstep_n iterS // -/(divstep_n i z f0 g0) -hdv /=; exact hs1.
    + split; [by rewrite hs2; ring | split; [by rewrite hs3; ring | split; smt()]].
qed.

lemma divstep_mat_n_g0 (k z f S : int) :
  0 <= k =>
  divstep_mat_n k z f 0 S = (z - k, f, 0, S * exp 2 k, 0, 0, S).
proof.
  move=> hk; elim/intind: k hk => [|i hi ih].
  - by rewrite /divstep_mat_n iter0 //= expr0 /=.
  - rewrite /divstep_mat_n iterS // -/(divstep_mat_n i z f 0 S) ih /= /divstep_mat_step /= exprS //; smt().
qed.

(* Wuille's d/e update algebra & canonical range preservation *)
lemma wuille_de_update_spec (M M_inv62 d e u v : int) :
  0 < M => M %% 2 <> 0 => (M * M_inv62) %% B62 = 1 =>
  -2 * M < d < M => -2 * M < e < M =>
  `|u| + `|v| <= B62 =>
  let sd = if d < 0 then 1 else 0 in
  let se = if e < 0 then 1 else 0 in
  let m_init = sd * u + se * v in
  let delta_0 = ((u * d + v * e) * M_inv62 + m_init) %% B62 in
  let md = m_init - delta_0 in
  -B62 <= m_init <= B62 /\
  -2 * B62 + 1 <= md <= B62 /\
  (u * d + v * e + md * M) %% B62 = 0 /\
  let d' = (u * d + v * e + md * M) %/ B62 in
  -2 * M < d' < M /\ (B62 * d') %% M = (u * d + v * e) %% M.
proof.
  move=> hM hModd hinv hd he huv /=.
  have hmi_bd : -B62 <= (if d < 0 then 1 else 0) * u + (if e < 0 then 1 else 0) * v <= B62 by smt().
  pose m_init := (if d < 0 then 1 else 0) * u + (if e < 0 then 1 else 0) * v.
  pose delta_0 := ((u * d + v * e) * M_inv62 + m_init) %% B62.
  pose md := m_init - delta_0.
  have hd0_bd : 0 <= delta_0 < B62 by apply modz_cmp => //; exact B62_pos.
  have hmd_bd : -2 * B62 + 1 <= md <= B62 by smt().
  pose S0 := u * d + v * e.
  have hdiv0 : (S0 + md * M) %% B62 = 0.
  - have hcongr : S0 + md * M = S0 + m_init * M - delta_0 * M by rewrite /md; ring.
    have hd_mod : delta_0 %% B62 = (S0 * M_inv62 + m_init) %% B62 by rewrite /delta_0 modz_mod.
    have hmul : (S0 + m_init * M - delta_0 * M) %% B62 = (S0 + m_init * M - (S0 * M_inv62 + m_init) * M) %% B62.
    + rewrite eqmodE.
      have ->: S0 + m_init * M - (S0 * M_inv62 + m_init) * M - (S0 + m_init * M - delta_0 * M) = (delta_0 - (S0 * M_inv62 + m_init)) * M by ring.
      by apply dvdz_mulr; rewrite -eqmodE eq_sym; exact hd_mod.
    have hring : S0 + m_init * M - (S0 * M_inv62 + m_init) * M = S0 * (1 - M * M_inv62) by ring.
    have hinv1 : (1 - M * M_inv62) %% B62 = 0 by smt().
    rewrite hcongr hmul hring; have ->: (S0 * (1 - M * M_inv62)) %% B62 = (S0 * ((1 - M * M_inv62) %% B62)) %% B62 by smt(modzMmr).
    by rewrite hinv1.
  split; [exact hmi_bd | split; [exact hmd_bd | split; [exact hdiv0 |]]].
  pose d' := (S0 + md * M) %/ B62.
  have hdecomp : B62 * d' = S0 + md * M by rewrite /d' mulrC divzK // dvdzE.
  have hd_adj : `|d + (if d < 0 then 1 else 0) * M| <= M - 1 by smt().
  have he_adj : `|e + (if e < 0 then 1 else 0) * M| <= M - 1 by smt().
  have hadj_sum : S0 + m_init * M = u * (d + (if d < 0 then 1 else 0) * M) + v * (e + (if e < 0 then 1 else 0) * M).
  - rewrite /S0 /m_init; ring.
  have hadj_bd : `|S0 + m_init * M| <= (`|u| + `|v|) * (M - 1).
  - rewrite hadj_sum; apply (ler_trans (`|u| * `|d + (if d < 0 then 1 else 0) * M| + `|v| * `|e + (if e < 0 then 1 else 0) * M|)).
    + by rewrite -!normrM; exact ler_norm_add.
    + smt(normr_ge0).
  have hsum_bd : `|S0 + m_init * M| <= B62 * (M - 1).
  - apply (ler_trans ((`|u| + `|v|) * (M - 1))); [exact hadj_bd |].
    by apply ler_wpmul2r => //; smt().
  have hdm_bd : delta_0 * M <= (B62 - 1) * M by apply ler_wpmul2r => //; smt().
  have hde : S0 + md * M = (S0 + m_init * M) - delta_0 * M by rewrite /md; ring.
  have htotal_lo : B62 * (-2 * M) < B62 * d'.
  - rewrite hdecomp hde.
    have h1 : B62 * (-2 * M) < -(B62 * (M - 1)) - (B62 - 1) * M.
    + have ->: -(B62 * (M - 1)) - (B62 - 1) * M = B62 * (-2 * M) + B62 + M by ring.
      smt(B62_pos).
    have h2 : -(B62 * (M - 1)) - (B62 - 1) * M <= S0 + m_init * M - delta_0 * M by smt().
    exact (ltr_le_trans _ _ _ h1 h2).
  have htotal_hi : B62 * d' < B62 * M.
  - rewrite hdecomp hde.
    have h1 : S0 + m_init * M - delta_0 * M <= B62 * (M - 1) by smt().
    have h2 : B62 * (M - 1) < B62 * M.
    + have ->: B62 * (M - 1) = B62 * M - B62 by ring.
      smt(B62_pos).
    exact (ler_lt_trans _ _ _ h1 h2).
  have hd_lo : -2 * M < d' by exact (cancel_pos_lt B62 (-2 * M) d' B62_pos htotal_lo).
  have hd_hi : d' < M by exact (cancel_pos_lt B62 d' M B62_pos htotal_hi).
  by rewrite hdecomp modzMDr.
qed.

lemma safegcd_final_norm_spec (M d f : int) :
  0 < M => -2 * M < d < M => f <> 0 =>
  let d1 = d + (if d < 0 then M else 0) in
  let d2 = if f < 0 then -d1 else d1 in
  let d3 = d2 + (if d2 < 0 then M else 0) in
  0 <= d3 < M /\ d3 %% M = (if f < 0 then -d else d) %% M.
proof.
  move=> hM hd hf /=.
  pose d1 := d + (if d < 0 then M else 0).
  pose d2 := if f < 0 then -d1 else d1.
  pose d3 := d2 + (if d2 < 0 then M else 0).
  have hd1_bd : -M < d1 < M by smt().
  have hd1_mod : d1 %% M = d %% M by rewrite /d1; case (d < 0) => [_|//]; rewrite modzDr.
  have hd2_bd : -M < d2 < M by rewrite /d2; smt().
  have hd2_mod : d2 %% M = (if f < 0 then -d else d) %% M.
  - rewrite /d2; case (f < 0) => [_|//].
    by rewrite -modzNm hd1_mod modzNm.
  have hmod3 : d3 %% M = (if f < 0 then -d else d) %% M.
  - by rewrite /d3 -hd2_mod; case (d2 < 0) => [_|//]; rewrite modzDr.
  by rewrite hmod3 /d3; smt().
qed.

lemma safegcd_inv_conclude (M a_c d f out : int) :
  prime M => 0 < a_c < M =>
  (f = 1 \/ f = -1) =>
  (d * a_c) %% M = f %% M =>
  0 <= out < M =>
  out %% M = (if f < 0 then -d else d) %% M =>
  (out * a_c) %% M = 1.
proof.
  move=> hprime [ha0 haM] hf hd_eq [hout0 houtM] hout_eq.
  have hM1 : 1 < M by move: hprime; rewrite /prime => -[? _].
  case hf => hf_val.
  - have hf0' : (f < 0) = false by smt().
    move: hout_eq; rewrite hf0' /= => hpos.
    have ->: (out * a_c) %% M = (d * a_c) %% M by rewrite -modzMml hpos modzMml.
    rewrite hd_eq hf_val /= modz_small; smt().
  - have hf0' : (f < 0) = true by smt().
    move: hout_eq; rewrite hf0' /= => hneg.
    have ->: (out * a_c) %% M = ((-d) * a_c) %% M by rewrite -modzMml hneg modzMml.
    have ->: (-d) * a_c = -(d * a_c) by ring.
    have hneg1 : (-(d * a_c)) %% M = (-((d * a_c) %% M)) %% M by smt(modzNm modz_mod).
    rewrite hneg1 hd_eq hf_val /=.
    smt(modzNm modz_small).
qed.

(* ============================================================================ *)
(* Section C1: 5x62-bit limb representation, bit masks, and 128-bit MAC/ASR62   *)
(* ============================================================================ *)

op B62_2 : int = B62 * B62.
op B62_3 : int = B62_2 * B62.
op B62_4 : int = B62_3 * B62.

lemma B62_4_bounds : B62_4 * 256 = W4 by rewrite /B62_4 /B62_3 /B62_2 /B62 /W4 /W3 /W2 /W.

op val5s (l0 l1 l2 l3 l4 : W64.t) : int =
  W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 +
  B62_3 * W64.to_uint l3 + B62_4 * W64.to_sint l4.

op val5s_arr (a : W64.t Array5.t) : int = val5s a.[0] a.[1] a.[2] a.[3] a.[4].

op wf5s (a : W64.t Array5.t) : bool =
  (forall i, 0 <= i < 4 => W64.to_uint a.[i] < B62) /\
  -512 <= W64.to_sint a.[4] <= 255.

lemma val5s_low4_bounds (l0 l1 l2 l3 : W64.t) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 <= W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3 < B62_4.
proof.
  move=> h0 h1 h2 h3.
  have ? := to_uint_bound l0; have ? := to_uint_bound l1.
  have ? := to_uint_bound l2; have ? := to_uint_bound l3.
  rewrite /B62_4 /B62_3 /B62_2 /B62; smt().
qed.

lemma val5s_sign (a : W64.t Array5.t) :
  wf5s a => (W64.to_sint a.[4] < 0 <=> val5s_arr a < 0).
proof.
  move=> [hlow h4].
  have hlo := val5s_low4_bounds a.[0] a.[1] a.[2] a.[3] (hlow 0 _) (hlow 1 _) (hlow 2 _) (hlow 3 _) => //.
  rewrite /val5s_arr /val5s; smt(B62_pos).
qed.

lemma val5s_mod_B62 (a : W64.t Array5.t) :
  wf5s a => val5s_arr a %% B62 = W64.to_uint a.[0].
proof.
  move=> [hlow _].
  have ha0 : 0 <= W64.to_uint a.[0] < B62 by have := to_uint_bound a.[0]; have := hlow 0 _; smt().
  rewrite /val5s_arr /val5s /B62_4 /B62_3 /B62_2.
  have ->: W64.to_uint a.[0] + B62 * W64.to_uint a.[1] + B62 * B62 * W64.to_uint a.[2] +
           B62 * B62 * B62 * W64.to_uint a.[3] + B62 * B62 * B62 * B62 * W64.to_sint a.[4]
         = W64.to_uint a.[0] + (W64.to_uint a.[1] + B62 * W64.to_uint a.[2] + B62 * B62 * W64.to_uint a.[3] + B62 * B62 * B62 * W64.to_sint a.[4]) * B62 by ring.
  rewrite modzMDr modz_small; smt(B62_pos).
qed.

lemma val5s_top_bound_le (l0 l1 l2 l3 l4 : W64.t) (M : int) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 < M => M < W4 => -2 * M <= val5s l0 l1 l2 l3 l4 <= M =>
  -512 <= W64.to_sint l4 <= 255.
proof.
  move=> h0 h1 h2 h3 hM hMW [hlo hhi].
  have hlow := val5s_low4_bounds l0 l1 l2 l3 h0 h1 h2 h3.
  move: hMW; rewrite -B62_4_bounds => hMW.
  move: hlo hhi; rewrite /val5s.
  pose low := W64.to_uint l0 + B62 * W64.to_uint l1 + B62_2 * W64.to_uint l2 + B62_3 * W64.to_uint l3.
  have h4pos : 0 < B62_4 by rewrite /B62_4 /B62_3 /B62_2 /B62.
  move=> hlow_gt hhigh_lt.
  have hl4_lo : B62_4 * (-513) < B62_4 * W64.to_sint l4.
  - have : -2 * (B62_4 * 256) < low + B62_4 * W64.to_sint l4 by smt().
    smt().
  have hl4_hi : B62_4 * W64.to_sint l4 < B62_4 * 256 by smt().
  split; [have := cancel_pos_lt B62_4 (-513) (W64.to_sint l4) h4pos hl4_lo; smt() |
          have := cancel_pos_lt B62_4 (W64.to_sint l4) 256 h4pos hl4_hi; smt()].
qed.

lemma val5s_top_bound (l0 l1 l2 l3 l4 : W64.t) (M : int) :
  W64.to_uint l0 < B62 => W64.to_uint l1 < B62 =>
  W64.to_uint l2 < B62 => W64.to_uint l3 < B62 =>
  0 < M => M < W4 => -2 * M < val5s l0 l1 l2 l3 l4 < M =>
  -512 <= W64.to_sint l4 <= 255.
proof.
  move=> h0 h1 h2 h3 hM hMW [hlo hhi].
  apply (val5s_top_bound_le l0 l1 l2 l3 l4 M h0 h1 h2 h3 hM hMW); smt().
qed.

lemma pow2_63_val : 2 ^ 63 = 9223372036854775808.
proof. by rewrite -(_ : 2 ^ 63 = exp 2 63) // (_ : 63 = 62 + 1) // exprD_nneg // -B62_exp /B62. qed.

lemma bit_one_gt0 (i : int) :
  1 <= i < 64 => !(W64.one).[i].
proof.
  move=> [hi1 hi64]; rewrite W64.get_to_uint W64.to_uint1.
  have h2i : 2 <= 2 ^ i.
  - have ->: 2 ^ i = exp 2 i by done.
    have ->: i = (i - 1) + 1 by smt().
    rewrite exprD_nneg 1:/# 1:// expr1; have := pow2_ge1 (i - 1) _; smt().
  smt(divz_small).
qed.

lemma to_sint_lt0 (x : W64.t) : (W64.to_sint x < 0) <=> x.[63].
proof.
  rewrite W64.get_to_uint /= W64.to_sintE /W64.smod /=.
  have hx := to_uint_bound x; rewrite /W in hx.
  rewrite ?pow2_63_val; smt().
qed.

lemma sar63_mask (x : W64.t) :
  x `|>>` W8.of_int 63 = (if W64.to_sint x < 0 then W64.onew else W64.zero).
proof.
  apply W64.wordP => i hi.
  rewrite /W64.(`|>>`) /W64.shift_mask /= W64.sarE W64.initiE //=.
  have ->: min 63 (i + 63) = 63 by smt().
  rewrite -to_sint_lt0.
  smt(W64.onewE W64.zerowE).
qed.

lemma shr63_bit_neg (x : W64.t) :
  W64.to_sint x < 0 => x `>>` W8.of_int 63 = W64.one.
proof.
  move=> hx1; rewrite W64.to_uint_eq W64.shr_shrw // W64.to_uint_shr //= ?W64.to_uint1.
  have hx := to_uint_bound x; rewrite /W in hx.
  rewrite W64.to_sintE /W64.smod /= ?pow2_63_val in hx1; smt(pow2_63_val).
qed.

lemma shr63_bit_nneg (x : W64.t) :
  0 <= W64.to_sint x => x `>>` W8.of_int 63 = W64.zero.
proof.
  move=> hx0; rewrite W64.to_uint_eq W64.shr_shrw // W64.to_uint_shr //= ?W64.to_uint0.
  have hx := to_uint_bound x; rewrite /W in hx.
  rewrite W64.to_sintE /W64.smod /= ?pow2_63_val in hx0; smt(pow2_63_val).
qed.

lemma shr63_bit (x : W64.t) :
  x `>>` W8.of_int 63 = (if W64.to_sint x < 0 then W64.one else W64.zero).
proof. smt(shr63_bit_neg shr63_bit_nneg). qed.

lemma sar62_sint (x : W64.t) :
  W64.to_sint (x `|>>` W8.of_int 62) = W64.to_sint x %/ B62.
proof.
  pose q := W64.to_uint x %/ B62.
  pose r := W64.to_uint x %% B62.
  have hx_eq : W64.to_uint x = q * B62 + r by smt(divz_eq).
  have hx_bd := to_uint_bound x; rewrite W_eq_4_B62 in hx_bd.
  have hq_bd : 0 <= q < 4 by rewrite /q; smt(B62_pos).
  have hr_bd : 0 <= r < B62 by rewrite /r; apply modz_cmp => //; exact B62_pos.
  have hx63 : x.[63] = (2 <= q).
  - rewrite W64.get_to_uint /= hx_eq; smt(B62_pos pow2_63_val).
  have hx62 : x.[62] = (q %% 2 <> 0).
  - rewrite W64.get_to_uint /= hx_eq.
    have h2_62 : 2 ^ 62 = B62 by rewrite -B62_exp.
    rewrite ?h2_62 /B62; smt(divzMDl divz_small B62_pos).
  have hsx : W64.to_sint x = (if 2 <= q then q - 4 else q) * B62 + r.
  - rewrite W64.to_sintE /W64.smod /= ?pow2_63_val hx_eq; rewrite /B62; smt().
  have hs_div : W64.to_sint x %/ B62 = if 2 <= q then q - 4 else q.
  - smt(B62_pos divzMDl divzMDr divz_small).
  rewrite hs_div.
  have ->: x `|>>` W8.of_int 62 = W64.of_int (if 2 <= q then q - 4 else q).
  - apply W64.wordP => i hi.
    rewrite /W64.(`|>>`) /W64.shift_mask /= W64.sarE W64.initiE //=.
    case (i = 0) => [-> /= | hi0].
    + rewrite hx62 W64.get_to_uint /= W64.of_uintK ?W64_mod.
      case (q = 0) => [-> //|?]; case (q = 1) => [-> //|?]; case (q = 2) => [-> //|?]; by have ->: q = 3 by smt().
    + have ->: min 63 (i + 62) = 63 by smt().
      have hi164 : 1 <= i < 64 by smt().
      have h2i : 2 <= 2 ^ i.
      * have ->: 2 ^ i = exp 2 i by done.
        have ->: i = (i - 1) + 1 by smt().
        rewrite exprD_nneg 1:/# 1:// expr1; have := pow2_ge1 (i - 1) _; smt().
      rewrite hx63.
      have hneg2 : (W64.of_int (-2)).[i].
      * have ->: W64.of_int (-2) = W64.invw W64.one by rewrite W64.to_uint_eq W64.of_uintK W64.to_uint_invw W64.to_uint1 /= ?W64_mod.
        by rewrite W64.invwE // (bit_one_gt0 i hi164).
      have hneg1 : (W64.of_int (-1)).[i].
      * have ->: W64.of_int (-1) = W64.onew by rewrite W64.to_uint_eq W64.of_uintK W64.to_uint_onew /= ?W64_mod.
        by rewrite W64.onewE.
      case (q = 0) => [-> /= |?].
      * smt(W64.get_to_uint W64.of_uintK W64.zerowE).
      * case (q = 1) => [-> /= |?].
        -- smt(W64.get_to_uint W64.of_uintK W64.to_uint1 divz_small).
        -- case (q = 2) => [-> /= |?]; [by rewrite hneg2 |].
           have ->: q = 3 by smt().
           by rewrite hneg1.
  by apply W64.to_sintK_small; rewrite ?pow2_63_val /=; smt().
qed.

lemma and_M62 (x : W64.t) :
  W64.to_uint (x `&` M62) = W64.to_uint x %% B62.
proof.
  have ->: M62 = W64.of_int (2 ^ 62 - 1) by rewrite /M62 /M62_int -B62_exp /B62.
  rewrite -B62_exp; apply (W64.to_uint_and_mod 62 x) => //.
qed.

(* Signed 128-bit accumulator using W64.wdwords *)
abbrev S128_MIN : int = -(W * W %/ 2).
abbrev S128_MAX : int = W * W %/ 2 - 1.

lemma wdwords_range (hi lo : W64.t) :
  S128_MIN <= W64.wdwords hi lo <= S128_MAX.
proof.
  have hhi := W64.to_sint_cmp hi; have hlo := to_uint_bound lo.
  rewrite /= ?pow2_63_val in hhi.
  rewrite /= /W in hlo.
  rewrite /= /W64.wdwords ?W64_mod /W.
  smt().
qed.

lemma to_sint_modW (K : int) (x : W64.t) :
  -(W %/ 2) <= K <= W %/ 2 - 1 =>
  x = W64.of_int K =>
  W64.to_sint x = K.
proof.
  move=> hK ->; apply W64.to_sintK_small.
  rewrite /= /W in hK.
  rewrite /= ?pow2_63_val; smt().
qed.

lemma to_sint_word_of_int (x : W64.t) :
  W64.of_int (W64.to_sint x) = x.
proof.
  apply W64.to_uint_eq; rewrite W64.of_uintK W64.to_sintE /W64.smod /= ?W64_mod.
  have ? := to_uint_bound x; smt().
qed.

lemma wdwords_adc_add (acc_hi acc_lo hi lo : W64.t) :
  S128_MIN <= W64.wdwords acc_hi acc_lo + W64.wdwords hi lo <= S128_MAX =>
  let (cf, lo') = W64.addc acc_lo lo false in
  let (_, hi') = W64.addc acc_hi hi cf in
  W64.wdwords hi' lo' = W64.wdwords acc_hi acc_lo + W64.wdwords hi lo.
proof.
  move=> hbd /=.
  have h1 := addc_eq acc_lo lo false.
  move: h1; case (W64.addc acc_lo lo false) => cf0 lo0 /= h1.
  rewrite b2i0 /= in h1.
  have haddc_hi : (W64.addc acc_hi hi cf0).`2 = acc_hi + hi + W64.of_int (b2i cf0).
  - by rewrite W64.addcE /=; smt(W64.WRingA.addrA W64.WRingA.addrC).
  move: haddc_hi; case (W64.addc acc_hi hi cf0) => _cf1 hi1 /= heq2.
  pose K := W64.to_sint acc_hi + W64.to_sint hi + b2i cf0.
  have hlo0_bd := to_uint_bound lo0; rewrite /= in hlo0_bd.
  have htotal : W64.wdwords acc_hi acc_lo + W64.wdwords hi lo = K * W + W64.to_uint lo0.
  - rewrite /W64.wdwords ?W64_mod /K.
    have hsplit : W64.to_sint acc_hi * W + W64.to_uint acc_lo + (W64.to_sint hi * W + W64.to_uint lo)
                = (W64.to_sint acc_hi + W64.to_sint hi) * W + (W64.to_uint acc_lo + W64.to_uint lo) by ring.
    rewrite hsplit -h1; ring.
  have hK_bd : -(W %/ 2) <= K <= W %/ 2 - 1.
  - move: hbd; rewrite /= htotal /W => hbd.
    smt().
  have hmod : forall (x : W64.t), W64.to_uint x %% W = W64.to_sint x %% W.
  - move=> x; rewrite W64.to_sintE /W64.smod /=.
    have hx := to_uint_bound x; rewrite /= in hx; rewrite /W.
    case (9223372036854775808 <= W64.to_uint x) => hx1 /=; smt(modzDr modz_small).
  have hhi1_eq : hi1 = W64.of_int K.
  - apply W64.to_uint_eq; rewrite heq2 !W64.to_uintD !W64.of_uintK ?W64_mod /K.
    have hacc := hmod acc_hi; have hhi := hmod hi.
    smt(modzDml modzDmr modz_mod).
  by rewrite /W64.wdwords ?W64_mod (to_sint_modW K hi1 hK_bd hhi1_eq) -htotal.
qed.

lemma wdwords_mul_sn (a b : W64.t) :
  let (hi, lo) = MULX_64 a b in
  let sa = a `|>>` W8.of_int 63 in
  let corr = b `&` sa in
  let hi' = hi - corr in
  W64.wdwords hi' lo = W64.to_sint a * W64.to_uint b.
proof.
  have hm := mulx_eq a b; move: hm; case (MULX_64 a b) => hi lo /= hm.
  have hhi_bd := to_uint_bound hi; have hlo_bd := to_uint_bound lo.
  have ha_bd := W64.to_sint_cmp a; have hb_bd := to_uint_bound b.
  rewrite /= ?pow2_63_val in ha_bd.
  rewrite /= in hb_bd.
  rewrite /= in hhi_bd.
  rewrite /= in hlo_bd.
  have hWpos : 0 < W by rewrite /W.
  case (W64.to_sint a < 0) => [han | hap].
  - have hsa : a `|>>` W8.of_int 63 = W64.onew by rewrite sar63_mask; smt().
    rewrite hsa /= ?andw_onew_r.
    pose H := W64.to_uint hi - W64.to_uint b.
    have hprod_lo : -9223372036854775808 * (W - 1) <= W64.to_sint a * W64.to_uint b.
    + have h1 : (-9223372036854775808) * (W - 1) <= (-9223372036854775808) * W64.to_uint b by rewrite /W; smt().
      have h2 : (-9223372036854775808) * W64.to_uint b <= W64.to_sint a * W64.to_uint b.
      * by apply IntOrder.ler_wpmul2r; smt().
      exact (IntOrder.ler_trans _ _ _ h1 h2).
    have hprod_hi : W64.to_sint a * W64.to_uint b <= 0.
    + apply (IntOrder.ler_trans (0 * W64.to_uint b)); [apply IntOrder.ler_wpmul2r; smt() | smt()].
    have hpeq : H * W + W64.to_uint lo = W64.to_sint a * W64.to_uint b.
    + have ha_u : W64.to_sint a = W64.to_uint a - W.
      * rewrite W64.to_sintE /W64.smod /= in han.
        rewrite W64.to_sintE /W64.smod /= /W; smt(to_uint_bound).
      rewrite /H ha_u; have ->: (W64.to_uint hi - W64.to_uint b) * W + W64.to_uint lo = (W64.to_uint lo + W * W64.to_uint hi) - W * W64.to_uint b by ring.
      by rewrite hm; ring.
    have hHW_lo : W * (-9223372036854775808 - 1) < W * H.
    + have ->: W * H = W64.to_sint a * W64.to_uint b - W64.to_uint lo by rewrite -hpeq; ring.
      rewrite /W; smt().
    have hHW_hi : W * H < W * 9223372036854775808.
    + have ->: W * H = W64.to_sint a * W64.to_uint b - W64.to_uint lo by rewrite -hpeq; ring.
      rewrite /W; smt().
    have hH_lo : -9223372036854775808 - 1 < H by exact (cancel_pos_lt W (-9223372036854775808 - 1) H hWpos hHW_lo).
    have hH_hi : H < 9223372036854775808 by exact (cancel_pos_lt W H 9223372036854775808 hWpos hHW_hi).
    have hH_bd : -(W %/ 2) <= H <= W %/ 2 - 1 by rewrite /W; smt().
    have hhi'_eq : hi - b = W64.of_int H.
    + apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN !W64.of_uintK ?W64_mod /H.
      smt(modzDmr modz_mod).
    by rewrite /W64.wdwords ?W64_mod (to_sint_modW H (hi - b) hH_bd hhi'_eq) hpeq.
  - have hsa : a `|>>` W8.of_int 63 = W64.zero by rewrite sar63_mask; smt().
    have hsub0 : hi - W64.zero = hi.
    + by apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintN W64.to_uint0 /= ?W64_mod; smt(W64.to_uint_mod).
    rewrite hsa /= ?andw_zero_r ?hsub0.
    pose H := W64.to_uint hi.
    have hprod_lo : 0 <= W64.to_sint a * W64.to_uint b.
    + by apply IntOrder.mulr_ge0; smt().
    have hprod_hi : W64.to_sint a * W64.to_uint b <= 9223372036854775807 * (W - 1).
    + have h1 : W64.to_sint a * W64.to_uint b <= 9223372036854775807 * W64.to_uint b.
      * by apply IntOrder.ler_wpmul2r; smt().
      have h2 : 9223372036854775807 * W64.to_uint b <= 9223372036854775807 * (W - 1) by rewrite /W; smt().
      exact (IntOrder.ler_trans _ _ _ h1 h2).
    have hpeq : H * W + W64.to_uint lo = W64.to_sint a * W64.to_uint b.
    + have ha_u : W64.to_sint a = W64.to_uint a by apply W64.to_sint_unsigned => /#.
      have ->: H * W + W64.to_uint lo = W64.to_uint lo + W * W64.to_uint hi by rewrite /H; ring.
      by rewrite hm ha_u.
    have hHW_hi : W * H < W * 9223372036854775808.
    + have ->: W * H = W64.to_sint a * W64.to_uint b - W64.to_uint lo by rewrite -hpeq; ring.
      rewrite /W; smt().
    have hH_hi : H < 9223372036854775808 by exact (cancel_pos_lt W H 9223372036854775808 hWpos hHW_hi).
    have hH_bd : -(W %/ 2) <= H <= W %/ 2 - 1 by rewrite /W /H; smt().
    have hhi'_eq : hi = W64.of_int H by rewrite /H W64.to_uintK'.
    by rewrite /W64.wdwords ?W64_mod (to_sint_modW H hi hH_bd hhi'_eq) hpeq.
qed.

