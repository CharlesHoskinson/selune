(* Variable-time Dettman / libsecp256k1 SafeGCD62 pure math, invariant, termination, and TZCNT word lemmas *)

require import AllCore IntDiv Ring StdOrder IntMin List BitEncoding.
from Jasmin require import JModel_x86.
require import Common Primes SafeGCDPoly SafeGCD SafeGCDWords.

import Ring.IntID IntOrder BitEncoding.BS2Int.

lemma exp2_6 : exp 2 6 = 64 by rewrite (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
lemma pow2_6_val : 2 ^ 6 = 64 by rewrite -(_ : 2 ^ 6 = exp 2 6) // exp2_6.
lemma exp2_64_W : exp 2 64 = W by rewrite pow2_64 /W.
lemma W8_mod : W8.modulus = 256 by done.
lemma pow2_8_val : 2 ^ 8 = 256 by rewrite -(_ : 2 ^ 8 = exp 2 8) // pow2_8.

(* ============================================================================ *)
(* Section 1: Coprimality & 6-bit Inverse Multiplier (Dettman jump)             *)
(* ============================================================================ *)

op coprime_int (f g : int) : bool = forall k, k %| f => k %| g => `|k| = 1.

lemma coprime_int_sym (f g : int) : coprime_int f g => coprime_int g f.
proof. by move=> h k hk1 hk2; exact (h k hk2 hk1). qed.

lemma coprime_int_neg_r (f g : int) : coprime_int f g => coprime_int f (-g).
proof.
  move=> h k hkf hkg; apply (h k hkf).
  have ->: g = -(-g) by ring.
  exact (dvdzN _ _ hkg).
qed.

lemma dvdz_unit_mul (d x u : int) :
  (u = 1 \/ u = -1) => d %| (x * u) => d %| x.
proof.
  move=> [-> | ->] h; [by move: h; rewrite mulr1 |].
  have ->: x = -(x * (-1)) by ring.
  exact (dvdzN _ _ h).
qed.

lemma coprime_int_swap_neg (f g : int) : coprime_int f g => coprime_int g (-f).
proof.
  move=> h; apply coprime_int_neg_r; exact (coprime_int_sym f g h).
qed.

lemma coprime_int_add_mul (f g w : int) :
  coprime_int f g => coprime_int f (g + w * f).
proof.
  move=> h k hkf hksum; apply (h k hkf).
  have ->: g = (g + w * f) - w * f by ring.
  apply dvdzB => //; exact (dvdz_mull _ _ _ hkf).
qed.

lemma coprime_int_div2 (f g : int) :
  f %% 2 <> 0 => g %% 2 = 0 => coprime_int f g => coprime_int f (g %/ 2).
proof.
  move=> hfodd hg2 h k hkf hkg2; apply (h k hkf).
  have <-: 2 * (g %/ 2) = g by exact div2_exact.
  exact (dvdz_mull _ _ _ hkg2).
qed.

lemma coprime_int_div_pow2 (z f g : int) :
  0 <= z => f %% 2 <> 0 => exp 2 z %| g => coprime_int f g => coprime_int f (g %/ exp 2 z).
proof.
  move=> hz hfodd; move: g; elim/intind: z hz => [|i hi ih] g hdvd hcop.
  - by rewrite expr0 divz1.
  - have h2pos : 0 < exp 2 i by apply (exp_pos_gt0 2); smt().
    have hdvdS : 2 * exp 2 i %| g by (move: hdvd; rewrite exprS).
    have hdvd_i : exp 2 i %| g.
    + have hdvd_sub : exp 2 i %| 2 * exp 2 i by apply dvdz_mull; exact dvdzz.
      exact (dvdz_trans (2 * exp 2 i) (exp 2 i) g hdvd_sub hdvdS).
    have hg_div : 2 %| (g %/ exp 2 i).
    + move: hdvdS => /dvdzP [q hq].
      have ->: g %/ exp 2 i = 2 * q.
      * rewrite hq (_ : q * (2 * exp 2 i) = (2 * q) * exp 2 i) 1:/# mulzK; smt().
      by apply dvdz_mulr; exact dvdzz.
    have ih' := ih g hdvd_i hcop.
    have ->: exp 2 (i + 1) = exp 2 i * 2 by rewrite exprS // mulrC.
    rewrite divzMr 1:/# //.
    apply (coprime_int_div2 f (g %/ exp 2 i) hfodd _ ih').
    by rewrite -dvdzE.
qed.

lemma coprime_int_g0 (f : int) : coprime_int f 0 => f = 1 \/ f = -1.
proof.
  move=> h; have h1 : f %| f by exact dvdzz.
  have h2 : f %| 0 by exact (dvdz0 f).
  have := h f h1 h2; smt().
qed.

lemma coprime_int_init (M a : int) :
  prime M => 0 < a < M => coprime_int M a.
proof.
  move=> [hM1 hdivM] [ha0 haM] k hkM hka.
  case (hdivM k hkM) => hcase; [smt() |].
  have hk_div_a : `|k| %| a by rewrite dvdz_norml.
  have : `|k| <= a by smt(dvdz_le).
  smt().
qed.

lemma coprime_int_not_both (f g : int) :
  coprime_int f g => 2 <= max `|f| `|g| =>
  `|(if `|f| < `|g| then f else g)| < max `|f| `|g|.
proof.
  move=> hcop hm.
  case (`|f| = `|g|) => [heq | hne]; last by smt().
  have h1 : `|f| %| f by (rewrite dvdz_norml; exact dvdzz).
  have h2 : `|g| %| g by (rewrite dvdz_norml; exact dvdzz).
  rewrite -heq in h2.
  have := hcop `|f| h1 h2; smt().
qed.

lemma odd_sq_mod8 (f : int) :
  f %% 2 <> 0 => (f * f) %% 8 = 1.
proof.
  move=> hf.
  pose q := f %/ 8; pose r := f %% 8.
  have hf_eq : f = q * 8 + r by rewrite (divz_eq f 8).
  have hr_bd : 0 <= r < 8 by apply modz_cmp.
  have hr_odd : r %% 2 <> 0 by smt().
  rewrite hf_eq (_ : (q * 8 + r) * (q * 8 + r) = r * r + (q * q * 8 + 2 * q * r) * 8) 1:/# modzMDr.
  case (r = 1) => [-> //|?]; case (r = 3) => [-> //|?]; case (r = 5) => [-> //|?];
  have ->: r = 7 by smt().
  done.
qed.

lemma odd_inv_approx_mod64 (f : int) :
  f %% 2 <> 0 => (f * (f * (f * f - 2)) + 1) %% 64 = 0.
proof.
  move=> hf; have h8 : (f * f) %% 8 = 1 by exact (odd_sq_mod8 f hf).
  have [k hk] : exists k, f * f - 1 = 8 * k by (exists ((f * f - 1) %/ 8); smt()).
  have ->: f * (f * (f * f - 2)) + 1 = (f * f - 1) * (f * f - 1) by ring.
  by rewrite hk; smt().
qed.

lemma dettman_w_spec (f g lim : int) :
  f %% 2 <> 0 => 1 <= lim <= 6 =>
  let w = (f * g * (f * f - 2)) %% exp 2 lim in
  0 <= w < exp 2 lim /\ exp 2 lim %| (g + w * f).
proof.
  move=> hf [hl1 hl6] /=.
  have h2l_pos : 0 < exp 2 lim by (apply (exp_pos_gt0 2); smt()).
  pose w := (f * g * (f * f - 2)) %% exp 2 lim.
  split; [by apply modz_cmp => //; smt() |].
  have h64 : exp 2 lim %| 64.
  - rewrite -exp2_6 (_ : 6 = lim + (6 - lim)) 1:/# exprD_nneg 1:/# 1:/#.
    by apply dvdz_mulr; exact dvdzz.
  have hdvd : exp 2 lim %| (g + (f * g * (f * f - 2)) * f).
  - have ->: g + (f * g * (f * f - 2)) * f = g * (f * (f * (f * f - 2)) + 1) by ring.
    apply dvdz_mull; apply (dvdz_trans 64 _ _ h64); rewrite dvdzE; exact (odd_inv_approx_mod64 f hf).
  have hw_congr : (f * g * (f * f - 2) - w) %% exp 2 lim = 0 by smt(modz_mod).
  have ->: g + w * f = (g + (f * g * (f * f - 2)) * f) - (f * g * (f * f - 2) - w) * f by ring.
  apply dvdzB => //; apply dvdz_mulr; by rewrite dvdzE.
qed.

(* ============================================================================ *)
(* Section 2: Dettman Variable-Time Invariant & Strict Lyapunov Rank            *)
(* ============================================================================ *)

op dettman_inv (M et f g : int) : bool =
  2 < M /\ M < W4 /\
  f %% 2 <> 0 /\
  coprime_int f g /\
  `|f| <= M /\ `|g| <= M /\
  (g <> 0 => et <= 258 /\ (et < 0 => exp 2 (-et) * `|g| <= 3 * M)).

lemma dettman_inv_eta_bounds (M et f g : int) :
  dettman_inv M et f g => g <> 0 => -257 <= et <= 258.
proof.
  move=> [hM2 [hMW [hfodd [hcop [hf [hg heta]]]]]] hg0.
  have [heta_hi heta_lo] := heta hg0.
  split => //; case (et < 0) => [hn | ?]; last smt().
  have h2_ge : exp 2 (-et) <= exp 2 (-et) * `|g|.
  - have hg1 : 1 <= `|g| by smt().
    smt(SafeGCD.pow2_ge1).
  have hlt : exp 2 (-et) < 3 * W4 by smt().
  have h256 : exp 2 256 = W4.
  - rewrite (_ : 256 = 64 * 4) // exprM exp2_64_W (_ : 4 = 2 + 2) // exprD_nneg // !expr2 /W4 /W3 /W2; ring.
  have h258 : 3 * W4 <= exp 2 258.
  - rewrite (_ : 258 = 256 + 2) // exprD_nneg // h256 pow2_2 /W4 /W3 /W2 /W; smt().
  have hlt258 : exp 2 (-et) < exp 2 258 by smt().
  have : -et < 258.
  - case (-et < 258) => // hge.
    have := ler_weexpn2l 2 _ 258 (-et) _ => //; smt().
  smt().
qed.

lemma dettman_inv_init (M a : int) :
  prime M => 2 < M => M < W4 => 0 < a < M =>
  dettman_inv M (-1) M a.
proof.
  move=> hpr hM2 hMW [ha0 haM].
  have hModd : M %% 2 <> 0.
  - move: hpr => [_ hdiv].
    case (M %% 2 = 0) => [hm2 | //].
    have : 2 %| M by rewrite dvdzE.
    move=> /hdiv; smt().
  have ha : 0 < a < M by smt().
  have hcop := coprime_int_init M a hpr ha.
  rewrite /dettman_inv.
  split; first exact hM2.
  split; first exact hMW.
  split; first exact hModd.
  split; first exact hcop.
  split; first by smt().
  split; first by smt().
  move=> _; split; first by smt().
  move=> _; rewrite opprK expr1; smt().
qed.

op dettman_rank (et f g : int) : int =
  if g = 0 then 0
  else if `|f| = 1 /\ `|g| = 1 then
    if g = -f then (if 0 <= et then 1 else 300)
    else (if et < 0 then 1 else et + 2)
  else
    let m = max `|f| `|g| in
    m * 2000 + (if `|g| = m then 1500 else et + 300).

lemma dettman_rank_ge0 (M et f g : int) :
  dettman_inv M et f g => 0 <= dettman_rank et f g.
proof.
  move=> hinv; case (g = 0) => [-> | hg0].
  - by rewrite /dettman_rank.
  - have heta := dettman_inv_eta_bounds M et f g hinv hg0.
    rewrite /dettman_rank hg0 /=.
    case (`|f| = 1 /\ `|g| = 1) => [[hf1 hg1] /= | hm /=]; smt().
qed.

lemma pow2_mono (a b : int) : 0 <= a <= b => exp 2 a <= exp 2 b.
proof. move=> [ha hab]; apply (ler_weexpn2l 2) => //. qed.

lemma dettman_shift_step (M et f g z : int) :
  dettman_inv M et f g => g <> 0 => 1 <= z => exp 2 z %| g =>
  dettman_inv M (et - z) f (g %/ exp 2 z) /\
  dettman_rank (et - z) f (g %/ exp 2 z) < dettman_rank et f g.
proof.
  move=> hinv hg0 hz hdvd.
  have [hM2 [hMW [hfodd [hcop [hf [hg heta]]]]]] := hinv.
  have [heta_hi heta_lo] := heta hg0.
  have heta_bds := dettman_inv_eta_bounds M et f g hinv hg0.
  have h2z_pos : 0 < exp 2 z by smt(SafeGCD.pow2_ge1).
  have h2z_ge2 : 2 <= exp 2 z.
  - have hz1 : 0 <= z - 1 by smt().
    have ->: z = (z - 1) + 1 by smt().
    rewrite exprD_nneg // expr1; have := SafeGCD.pow2_ge1 (z - 1) hz1; smt().
  pose g' := g %/ exp 2 z.
  have hg_eq : g = g' * exp 2 z by rewrite /g' divzK //.
  have hg'_abs : `|g'| * exp 2 z = `|g| by rewrite hg_eq normrM (ger0_norm (exp 2 z)) 1:/#.
  have hg'_lt : `|g'| < `|g|.
  - have : `|g'| * 2 <= `|g'| * exp 2 z by apply ler_wpmul2l; smt(normr_ge0).
    smt(normr_ge0).
  have hcop' : coprime_int f g'.
  - apply (coprime_int_div_pow2 z f g _ hfodd hdvd hcop); smt().
  have hinv' : dettman_inv M (et - z) f g'.
  - rewrite /dettman_inv.
    split; first exact hM2.
    split; first exact hMW.
    split; first exact hfodd.
    split; first exact hcop'.
    split; first exact hf.
    split; first by smt().
    move=> hg'0.
    split; first by smt().
    move=> heta'_neg.
    case (0 <= et) => [heta0 | heta_neg].
    + have hexp : exp 2 (-(et - z)) * `|g'| <= exp 2 z * `|g'|.
      * apply ler_wpmul2r; [exact normr_ge0 |].
        apply pow2_mono; smt().
      rewrite (mulrC (exp 2 z) `|g'|) hg'_abs in hexp.
      smt().
    + have ->: -(et - z) = (-et) + z by ring.
      rewrite exprD_nneg 1:/# 1:/#.
      have ->: exp 2 (-et) * exp 2 z * `|g'| = exp 2 (-et) * (`|g'| * exp 2 z) by ring.
      rewrite hg'_abs; apply heta_lo; smt().
  split; [exact hinv' |].
  case (g' = 0) => [hg'0 | hg'0].
  - rewrite /dettman_rank hg0 hg'0 /=.
    have : 0 < dettman_rank et f g.
    + rewrite /dettman_rank hg0 /=.
      case (`|f| = 1 /\ `|g| = 1) => [_ /= | _ /=]; smt().
    smt().
  - have hg2_ge : 2 <= `|g| by smt().
    have hnot11 : !(`|f| = 1 /\ `|g| = 1) by smt().
    have heta'_bds := dettman_inv_eta_bounds M (et - z) f g' hinv' hg'0.
    rewrite /dettman_rank hg0 hg'0 /=.
    have ->: (`|f| = 1 /\ `|g| = 1) = false by smt().
    rewrite /=.
    pose m := max `|f| `|g|.
    have hm_ge2 : 2 <= m by smt().
    case (`|f| = 1 /\ `|g'| = 1) => [[hf1 hg'1] /= | hnot11' /=]; [smt() |].
    pose m' := max `|f| `|g'|.
    have hm'_le : m' <= m by smt().
    case (`|g| = m) => [hgm | hgnm]; [| smt()].
    case (`|g'| = m') => [hg'm | hg'nm]; smt().
qed.

op dettman_pending (M R0 lim et f g : int) : bool =
  2 < M /\ M < W4 /\
  1 <= lim /\ lim <= 6 /\
  0 <= et /\ et <= 258 /\
  f %% 2 <> 0 /\
  coprime_int f g /\
  `|f| <= M /\
  exp 2 lim %| g /\
  `|g| <= (2 * exp 2 lim - 1) * M /\
  (forall z, lim <= z => exp 2 z %| g =>
     dettman_inv M (et - z) f (g %/ exp 2 z) /\
     dettman_rank (et - z) f (g %/ exp 2 z) < R0).

lemma dettman_div2_strict_bound (a b k M : int) :
  1 <= k => `|a| <= M => `|b| <= M => !(`|a| = M /\ `|b| = M) => 2 <= M =>
  (`|a| + (exp 2 k - 1) * `|b|) < exp 2 k * M.
proof.
  move=> hk ha hb hnot hm2.
  have h2k : 2 <= exp 2 k.
  - have hk1 : 0 <= k - 1 by smt().
    have ->: k = (k - 1) + 1 by smt().
    rewrite exprD_nneg // expr1; have := SafeGCD.pow2_ge1 (k - 1) hk1; smt().
  case (`|b| = M) => [hbm | hbnm].
  - have han : `|a| <= M - 1 by smt().
    rewrite hbm; smt().
  - have hbn : `|b| <= M - 1 by smt().
    have : `|a| + (exp 2 k - 1) * `|b| <= M + (exp 2 k - 1) * (M - 1) by smt().
    smt().
qed.

lemma dettman_div_pow2_lt (num z m : int) :
  0 <= z => 0 < m => exp 2 z %| num => `|num| < exp 2 z * m =>
  `|num %/ exp 2 z| < m.
proof.
  move=> hz hm hdvd hlt.
  have h2z : 0 < exp 2 z by smt(SafeGCD.pow2_ge1).
  have hnum : `|num %/ exp 2 z| * exp 2 z = `|num|.
  - have hnum_eq : num = (num %/ exp 2 z) * exp 2 z by rewrite divzK //.
    by rewrite {2}hnum_eq normrM (ger0_norm (exp 2 z)) 1:/#.
  have hlt2 : `|num %/ exp 2 z| * exp 2 z < exp 2 z * m by rewrite hnum; exact hlt.
  case (`|num %/ exp 2 z| < m) => // hge.
  have : exp 2 z * m <= exp 2 z * `|num %/ exp 2 z| by (apply ler_wpmul2l; smt()).
  smt().
qed.

lemma dettman_jump_enter (M et f g lim w : int) :
  dettman_inv M et f g => g <> 0 => g %% 2 <> 0 =>
  let et1 = if et < 0 then -et else et in
  let f1 = if et < 0 then g else f in
  let g1 = if et < 0 then -f else g in
  1 <= lim <= min (et1 + 1) 6 =>
  0 <= w < exp 2 lim =>
  exp 2 lim %| (g1 + w * f1) =>
  dettman_pending M (dettman_rank et f g) lim et1 f1 (g1 + w * f1).
proof.
  move=> hinv hg0 hgodd /=.
  pose et1 := if et < 0 then -et else et.
  pose f1 := if et < 0 then g else f.
  pose g1 := if et < 0 then -f else g.
  move=> [hl1 hl_min] [hw0 hw_hi] hdvd_lim.
  have [hM2 [hMW [hfodd [hcop [hf [hg heta]]]]]] := hinv.
  have heta_bds := dettman_inv_eta_bounds M et f g hinv hg0.
  have heta1_bds : 0 <= et1 /\ et1 <= 258 by (rewrite /et1; smt()).
  have hf1_odd : f1 %% 2 <> 0 by (rewrite /f1; case (et < 0) => _; [exact hgodd | exact hfodd]).
  have hcop1 : coprime_int f1 g1 by (rewrite /f1 /g1; case (et < 0) => _; [exact (coprime_int_swap_neg f g hcop) | exact hcop]).
  have hcop_new : coprime_int f1 (g1 + w * f1) by exact (coprime_int_add_mul f1 g1 w hcop1).
  have hl6 : lim <= 6 by smt().
  have h2l_pos : 0 < exp 2 lim by smt(SafeGCD.pow2_ge1).
  have hf1_bd : `|f1| <= M by (rewrite /f1; smt()).
  have hg1_bd : `|g1| <= M by (rewrite /g1; smt()).
  have hgnew_tri : `|g1 + w * f1| <= `|g1| + w * `|f1|.
  - apply (ler_trans (`|g1| + `|w * f1|)); [exact ler_norm_add | rewrite normrM (ger0_norm w) //; smt()].
  have hgnew_M2l : `|g1 + w * f1| <= exp 2 lim * M.
  - have hwf : w * `|f1| <= (exp 2 lim - 1) * M.
    + apply (ler_trans (w * M)); [apply ler_wpmul2l; smt() | apply ler_wpmul2r; smt()].
    have hsum_le : `|g1| + w * `|f1| <= M + (exp 2 lim - 1) * M by smt().
    have hring : M + (exp 2 lim - 1) * M = exp 2 lim * M by ring.
    smt().
  have hgnew_loose : `|g1 + w * f1| <= (2 * exp 2 lim - 1) * M.
  - have : exp 2 lim * M <= (2 * exp 2 lim - 1) * M by (apply ler_wpmul2r; smt(SafeGCD.pow2_ge1)).
    smt().
  rewrite /dettman_pending.
  split; first exact hM2.
  split; first exact hMW.
  split; first exact hl1.
  split; first exact hl6.
  split; first by smt().
  split; first by smt().
  split; first exact hf1_odd.
  split; first exact hcop_new.
  split; first exact hf1_bd.
  split; first exact hdvd_lim.
  split; first exact hgnew_loose.
  move=> z hz hdvd_z.
  have hz_pos : 0 < z by smt().
  have h2z_pos : 0 < exp 2 z by smt(SafeGCD.pow2_ge1).
  have h2lim_le_z : exp 2 lim <= exp 2 z by (apply pow2_mono; smt()).
  pose g' := (g1 + w * f1) %/ exp 2 z.
  pose et' := et1 - z.
  have hg'_eq : g1 + w * f1 = g' * exp 2 z by rewrite /g' divzK //.
  have hg'_abs : `|g'| * exp 2 z = `|g1 + w * f1|.
  - by rewrite hg'_eq normrM (ger0_norm (exp 2 z)) 1:/#.
  have hg'_bd : `|g'| <= M.
  - have hmul : exp 2 z * `|g'| <= exp 2 z * M.
    + rewrite mulrC hg'_abs.
      apply (ler_trans (exp 2 lim * M)); [exact hgnew_M2l | apply ler_wpmul2r; smt()].
    exact (cancel_pos_le (exp 2 z) _ _ h2z_pos hmul).
  have hcop' : coprime_int f1 g'.
  - apply (coprime_int_div_pow2 z f1 (g1 + w * f1) _ hf1_odd hdvd_z hcop_new); smt().
  have h3M_new : et' < 0 => exp 2 (-et') * `|g'| <= 3 * M.
  - move=> heta'_neg.
    have h2eta1_pos : 0 < exp 2 et1 by smt(SafeGCD.pow2_ge1).
    have hrel : exp 2 z = exp 2 (-et') * exp 2 et1.
    + rewrite /et' -exprD_nneg 1:/# 1:/#; congr; ring.
    have hmul : exp 2 et1 * (exp 2 (-et') * `|g'|) = `|g1 + w * f1| by (rewrite -hg'_abs hrel; ring).
    case (et < 0) => [hswap | hnoswap].
    + have [_ h3M] := heta hg0.
      have hd3M := h3M hswap.
      pose d := -et.
      have hd1 : 1 <= d by smt().
      have heta1_d : et1 = d by rewrite /et1 hswap.
      have h2l_le_2d : exp 2 lim <= 2 * exp 2 d.
      * rewrite -exprS 1:/#; apply pow2_mono; smt().
      case (d = 1) => [hd_eq1 | hd2].
      * have h2d_eq : exp 2 et1 = 2 by rewrite heta1_d hd_eq1 expr1.
        have h2l_4 : exp 2 lim <= 4 by (rewrite -pow2_2; apply pow2_mono; smt()).
        have h4M : exp 2 lim * M <= 4 * M by (apply ler_wpmul2r; smt()).
        have hmul_le : exp 2 et1 * (exp 2 (-et') * `|g'|) <= exp 2 et1 * (3 * M) by (rewrite hmul h2d_eq; smt()).
        exact (cancel_pos_le (exp 2 et1) _ _ h2eta1_pos hmul_le).
      * have h2d_pos : 0 < exp 2 d by smt(SafeGCD.pow2_ge1).
        have h2d_ge4 : 4 <= exp 2 d.
        -- have ->: 4 = exp 2 2 by rewrite pow2_2.
           apply pow2_mono; smt().
        have hw_f1 : w * `|f1| * exp 2 d <= (2 * exp 2 d - 1) * (3 * M).
        -- have h1 : w * `|f1| * exp 2 d = w * (exp 2 d * `|g|).
           ++ by rewrite /f1 hswap /=; ring.
           rewrite h1.
           have h3M_ge0 : 0 <= 3 * M by smt().
           apply (ler_trans ((exp 2 lim - 1) * (exp 2 d * `|g|))).
           ++ apply ler_wpmul2r; [apply mulr_ge0; [smt(SafeGCD.pow2_ge1) | exact normr_ge0] | smt()].
           ++ apply (ler_trans ((exp 2 lim - 1) * (3 * M))).
              ** apply ler_wpmul2l; [smt(SafeGCD.pow2_ge1) | exact hd3M].
              ** apply ler_wpmul2r => //; smt().
        have htot : (`|g1| + w * `|f1|) * exp 2 d <= 3 * M * exp 2 d * exp 2 d.
        -- have ->: (`|g1| + w * `|f1|) * exp 2 d = `|g1| * exp 2 d + w * `|f1| * exp 2 d by ring.
           have hg1d : `|g1| * exp 2 d <= M * exp 2 d by (apply ler_wpmul2r => //; smt()).
           have hpoly : M * exp 2 d + (2 * exp 2 d - 1) * (3 * M) <= 3 * M * exp 2 d * exp 2 d.
           ++ rewrite -subr_ge0.
              have ->: 3 * M * exp 2 d * exp 2 d - (M * exp 2 d + (2 * exp 2 d - 1) * (3 * M))
                       = M * (exp 2 d * (3 * exp 2 d - 7) + 3) by ring.
              apply mulr_ge0; first smt().
              have : 4 * 5 <= exp 2 d * 5 by (apply ler_wpmul2r; smt()).
              have : exp 2 d * 5 <= exp 2 d * (3 * exp 2 d - 7) by (apply ler_wpmul2l; smt()).
              smt().
           smt().
        have htot' : (exp 2 d * exp 2 d) * (exp 2 (-et') * `|g'|) <= (exp 2 d * exp 2 d) * (3 * M).
        -- apply (ler_trans (`|g1 + w * f1| * exp 2 d)).
           ++ have ->: `|g1 + w * f1| * exp 2 d = (exp 2 d * exp 2 d) * (exp 2 (-et') * `|g'|).
              ** rewrite -hmul -heta1_d; ring.
              smt().
           ++ apply (ler_trans ((`|g1| + w * `|f1|) * exp 2 d)); [apply ler_wpmul2r; smt() |].
              have hring : 3 * M * exp 2 d * exp 2 d = (exp 2 d * exp 2 d) * (3 * M) by ring.
              rewrite -hring; exact htot.
        have hdd_pos : 0 < exp 2 d * exp 2 d by apply mulr_gt0.
        exact (cancel_pos_le (exp 2 d * exp 2 d) _ _ hdd_pos htot').
    + have heta1_eq : et1 = et by rewrite /et1 hnoswap.
      have h2l_le_2eta : exp 2 lim <= 2 * exp 2 et1.
      * rewrite -exprS 1:/#; apply pow2_mono; smt().
      have h1 : `|g1 + w * f1| <= (2 * exp 2 et1) * M.
      * apply (ler_trans (exp 2 lim * M)); [exact hgnew_M2l | apply ler_wpmul2r; smt()].
      have h2 : (2 * M) * exp 2 et1 <= (3 * M) * exp 2 et1 by (apply ler_wpmul2r; smt()).
      have hmul_le : exp 2 et1 * (exp 2 (-et') * `|g'|) <= exp 2 et1 * (3 * M).
      * rewrite hmul.
        have hring1 : (2 * exp 2 et1) * M = (2 * M) * exp 2 et1 by ring.
        have hring2 : exp 2 et1 * (3 * M) = (3 * M) * exp 2 et1 by ring.
        smt().
      exact (cancel_pos_le (exp 2 et1) _ _ h2eta1_pos hmul_le).
  have hinv' : dettman_inv M et' f1 g'.
  - rewrite /dettman_inv.
    split; first exact hM2.
    split; first exact hMW.
    split; first exact hf1_odd.
    split; first exact hcop'.
    split; first exact hf1_bd.
    split; first exact hg'_bd.
    move=> _; split; [smt() | exact h3M_new].
  split; [exact hinv' |].
  (* Now strict rank decrease: dettman_rank et' f1 g' < dettman_rank et f g *)
  case (g' = 0) => [hg'0 | hg'0].
  - rewrite /dettman_rank hg0 hg'0 /=.
    case (`|f| = 1 /\ `|g| = 1) => [_ /= | _ /=]; smt().
  - have heta'_bds := dettman_inv_eta_bounds M et' f1 g' hinv' hg'0.
    case (`|f| = 1 /\ `|g| = 1) => [[hf1_abs hg1_abs] | hm2].
    + (* Case |f| = 1 /\ |g| = 1 *)
      have hf1_eq1 : `|f1| = 1 by (rewrite /f1; smt()).
      have hg1_eq1 : `|g1| = 1 by (rewrite /g1; smt()).
      have heq_f1 : f1 = 1 \/ f1 = -1 by smt().
      have heq_g1 : g1 = 1 \/ g1 = -1 by smt().
      have hg'_eq1 : g1 = f1 /\ g' = f1 /\ z = lim.
      * have hw_small_neg : (g1 = -f1) => w = 1.
        -- move=> hgf; have hwm1 : exp 2 lim %| (-f1 + w * f1) by rewrite -hgf.
           have hdiv_wm1 : exp 2 lim %| (w - 1).
           ++ have hmul1 : exp 2 lim %| ((w - 1) * f1) by rewrite (_ : (w - 1) * f1 = -f1 + w * f1) 1:/# -hgf.
              exact (dvdz_unit_mul (exp 2 lim) (w - 1) f1 heq_f1 hmul1).
           move: hdiv_wm1 => /dvdzP [q hq].
           have h2l_ge2 : 2 <= exp 2 lim.
           ++ have ->: lim = (lim - 1) + 1 by smt().
              rewrite exprD_nneg 1:/# // expr1; smt(SafeGCD.pow2_ge1).
           have hq0 : q = 0 by smt().
           smt().
        case (g1 = -f1) => [hgf | hnot].
        -- move: hg'_eq; rewrite (hw_small_neg hgf) hgf (_ : -f1 + 1 * f1 = 0) 1:/#.
           have : g' * exp 2 z <> 0 by (apply mulf_neq0; smt()).
           smt().
        -- have hgf_eq : g1 = f1 by smt().
           have hw_eq : w = exp 2 lim - 1.
           ++ have hfp : exp 2 lim %| (f1 + w * f1) by rewrite -{1}hgf_eq.
              have hmul1 : exp 2 lim %| ((w + 1) * f1) by rewrite (_ : (w + 1) * f1 = f1 + w * f1) 1:/#.
              have hdiv_w1 : exp 2 lim %| (w + 1) by exact (dvdz_unit_mul (exp 2 lim) (w + 1) f1 heq_f1 hmul1).
              have : 1 <= w + 1 <= exp 2 lim by smt().
              move: hdiv_w1 => /dvdzP [q hq].
              have hq1 : q = 1 by smt().
              smt().
           have hnum_eq : g1 + w * f1 = exp 2 lim * f1 by (rewrite hgf_eq hw_eq; ring).
           move: hg'_eq; rewrite hnum_eq => heq_mul.
           have hnorm_mul : `|g'| * exp 2 z = exp 2 lim.
           ++ rewrite hg'_abs hnum_eq normrM (ger0_norm (exp 2 lim)) 1:/# hf1_eq1 mulr1 //.
           case (lim = z) => [hlz | hl_ne].
           ++ have hg'f1 : g' = f1.
              ** have : (g' - f1) * exp 2 lim = 0 by (move: heq_mul; rewrite -hlz; smt()).
                 smt(mulf_eq0).
              split; [exact hgf_eq | split; [exact hg'f1 | by rewrite hlz]].
           ++ have h2lim1 : exp 2 (lim + 1) <= exp 2 z by (apply pow2_mono; smt()).
              rewrite exprS 1:/# mulrC in h2lim1.
              have : 2 * exp 2 lim <= `|g'| * exp 2 z by smt().
              smt().
      have [hg1_f1 [hg'f1 hz_lim]] := hg'_eq1.
      have hg'1 : `|g'| = 1 by rewrite hg'f1 hf1_eq1.
      rewrite /dettman_rank hg0 hg'0 /=.
      rewrite hf1_abs hg1_abs hf1_eq1 hg'1 /=.
      case (et < 0) => [hswap | hnoswap].
      * have hgf : g = -f \/ g = f by smt().
        case (g = -f) => [hgf_neg /= | hgf_eq /=].
        -- (* g = -f, et < 0 => swap makes g1 = -f = f1, rank drops from 300 to <= 259 *)
           have ->: (0 <= et) = false by smt().
           rewrite hg'f1 /=.
           have ->: (f1 = -f1) = false by smt().
           rewrite /=.
           case (et' < 0) => _ /=; smt().
        -- (* g = f, et < 0 => swap makes g1 = -f = -f1, contradicting hg1_f1 *)
           have : g1 = -f1 by (rewrite /g1 /f1 hswap; smt()).
           smt().
      * case (g = -f) => [hgf /= | hgf /=].
        -- (* no swap, g1 = -f1, contradicting hg1_f1 *)
           have : g1 = -f1 by rewrite /g1 /f1 hnoswap /= hgf.
           smt().
        -- (* g = f, et >= 0: g' = f1 = g, et' = et - lim < et *)
           have heta1_eq : et1 = et by (rewrite /et1; smt()).
           have heta_pos : (et < 0) = false by smt().
           have hnot_neg1 : (f1 = -f1) = false by smt().
           rewrite hg'f1 hnot_neg1 ?heta_pos /=.
           case (et' < 0) => [h'neg /= | h'nneg /=]; smt().
    + (* Case max(|f|, |g|) >= 2 *)
      pose m := max `|f| `|g|.
      have hm_ge2 : 2 <= m by smt().
      have hf1_le_m : `|f1| <= m by (rewrite /f1; smt()).
      have hg1_le_m : `|g1| <= m by (rewrite /g1; smt()).
      have hnot_both : !(`|g1| = m /\ `|f1| = m).
      * have hcm : `|(if `|f1| < `|g1| then f1 else g1)| < max `|f1| `|g1|.
        -- apply coprime_int_not_both => //; smt().
        smt().
      have hg'_lt_m : `|g'| < m.
      * have hlt_num : `|g1 + w * f1| < exp 2 z * m.
        -- have h1w : w * `|f1| <= (exp 2 lim - 1) * `|f1| by (apply ler_wpmul2r; [exact normr_ge0 | smt()]).
           have h1 : `|g1 + w * f1| <= `|g1| + (exp 2 lim - 1) * `|f1| by smt().
           have h2 : `|g1| + (exp 2 lim - 1) * `|f1| < exp 2 lim * m.
           ++ apply (dettman_div2_strict_bound g1 f1 lim m hl1 hg1_le_m hf1_le_m hnot_both hm_ge2).
           have h3 : exp 2 lim * m <= exp 2 z * m by (apply ler_wpmul2r; smt()).
           smt().
        apply (dettman_div_pow2_lt (g1 + w * f1) z m _ _ hdvd_z hlt_num); smt().
      rewrite /dettman_rank hg0 hg'0 /=.
      have ->: (`|f| = 1 /\ `|g| = 1) = false by smt().
      rewrite /=.
      case (`|f1| = 1 /\ `|g'| = 1) => [[hf1_1 hg'_1] /= | hm'_ge2 /=]; [smt() |].
      pose m' := max `|f1| `|g'|.
      have hm'_le : m' <= m by smt().
      case (`|g| = m) => [hgm | hgnm]; [| smt()].
      case (`|g'| = m') => [hg'm | hg'nm]; smt().
qed.

(* ============================================================================ *)
(* Section 3: TZCNT_64 & Word-Level Bitwise/Shift Lemmas                        *)
(* ============================================================================ *)

lemma lzcnt_bs2int_eq_size (bs : bool list) :
  lzcnt bs = size bs <=> bs2int bs = 0.
proof.
  elim: bs => [|b l ih] /=.
  - by rewrite bs2int_nil.
  - rewrite bs2int_cons; have hge := bs2int_ge0 l.
    case: b => [_ /= | _ /=]; [rewrite b2i1; smt(size_ge0) | rewrite b2i0; smt(lzcnt_size)].
qed.

lemma lzcnt_bs2int_dvd_odd (bs : bool list) :
  lzcnt bs < size bs =>
  exp 2 (lzcnt bs) %| bs2int bs /\ (bs2int bs %/ exp 2 (lzcnt bs)) %% 2 = 1.
proof.
  elim: bs => [|b l ih] /=.
  - smt().
  - case: b => [_ _ /= | _ hlt /=].
    + rewrite bs2int_cons b2i1 /= ?expr0 ?dvd1z ?divz1; smt().
    + have hlt' : lzcnt l < size l by smt().
      have [hdvd hodd] := ih hlt'.
      have hpos : 0 <= lzcnt l by (have := lzcnt_size l; smt()).
      have h2pos : 0 < exp 2 (lzcnt l) by smt(SafeGCD.pow2_ge1).
      have hexp : exp 2 (1 + lzcnt l) = 2 * exp 2 (lzcnt l) by rewrite (_ : 1 + lzcnt l = lzcnt l + 1) 1:/# exprS 1:/#.
      rewrite bs2int_cons b2i0 /= hexp.
      have ->: 2 * bs2int l = (bs2int l %/ exp 2 (lzcnt l)) * (2 * exp 2 (lzcnt l)).
      * have hd : bs2int l %/ exp 2 (lzcnt l) * exp 2 (lzcnt l) = bs2int l by exact (divzK _ _ hdvd).
        rewrite -{1}hd; ring.
      split; [apply dvdz_mull; exact dvdzz |].
      rewrite mulzK 1:/#; smt().
qed.

lemma tzcnt64_spec (w : W64.t) :
  w <> W64.zero =>
  let z = W64.to_uint (TZCNT_64 w).`6 in
  0 <= z < 64 /\
  exp 2 z %| W64.to_uint w /\
  (W64.to_uint w %/ exp 2 z) %% 2 = 1.
proof.
  move=> hw0 /=.
  have hw_u0 : W64.to_uint w <> 0.
  - apply negP => hu; apply hw0; apply W64.to_uint_eq; rewrite W64.to_uint0; exact hu.
  have hw_bits : bs2int (W64.w2bits w) <> 0 by rewrite -W64.to_uintE.
  have hsz : size (W64.w2bits w) = 64 by exact (W64.size_w2bits' w).
  have hlz_lt : lzcnt (W64.w2bits w) < 64.
  - have := lzcnt_size (W64.w2bits w); have := lzcnt_bs2int_eq_size (W64.w2bits w); smt().
  have hlz_bd : 0 <= lzcnt (W64.w2bits w) < 64 by (have := lzcnt_size (W64.w2bits w); smt()).
  have hz_eq : W64.to_uint (TZCNT_64 w).`6 = lzcnt (W64.w2bits w).
  - rewrite /TZCNT_64 /W64.ALU.TZCNT_64 /= W64.of_uintK ?W64_mod modz_small; [rewrite /W; smt() | smt()].
  rewrite hz_eq hlz_bd /=.
  rewrite W64.to_uintE; apply lzcnt_bs2int_dvd_odd; smt().
qed.

lemma trunc8_mask63 (s : int) :
  0 <= s < 64 =>
  truncateu8 (W64.of_int s) `&` W8.of_int 63 = W8.of_int s.
proof.
  move=> hs; rewrite /W8u8.truncateu8 W64.to_uintK_small 1:(W64_mod) 1:/W 1:/#.
  apply W8.to_uint_eq.
  have ->: W8.of_int 63 = W8.of_int (2 ^ 6 - 1) by rewrite pow2_6_val.
  by rewrite W8.to_uint_and_mod // !W8.of_uintK W8_mod pow2_6_val /=; smt().
qed.

lemma tzcnt64_clamped_spec (w : W64.t) (i g_i : int) :
  1 <= i <= 62 =>
  W64.to_uint w %% exp 2 i = g_i %% exp 2 i =>
  let zeros = if w = W64.zero then i else min (W64.to_uint (TZCNT_64 w).`6) i in
  0 <= zeros <= i /\
  exp 2 zeros %| g_i /\
  (zeros < i => (g_i %/ exp 2 zeros) %% 2 <> 0) /\
  W64.to_uint (w `>>` (truncateu8 (W64.of_int zeros) `&` W8.of_int 63)) %% exp 2 (i - zeros)
    = (g_i %/ exp 2 zeros) %% exp 2 (i - zeros).
proof.
  move=> hi hmod /=.
  have h2i_pos : 0 < exp 2 i by smt(SafeGCD.pow2_ge1).
  pose z := if w = W64.zero then i else min (W64.to_uint (TZCNT_64 w).`6) i.
  have hz_bd : 0 <= z <= i.
  - rewrite /z; case (w = W64.zero) => [hw0 /= | hw0 /=]; [smt() | have [? _] := tzcnt64_spec w hw0; smt()].
  have h2z_pos : 0 < exp 2 z by smt(SafeGCD.pow2_ge1).
  have h2iz_pos : 0 < exp 2 (i - z) by smt(SafeGCD.pow2_ge1).
  have hi_split : exp 2 i = exp 2 (i - z) * exp 2 z.
  - rewrite -exprD_nneg 1:/# 1:/#; congr; ring.
  have h2z_dvd_i : exp 2 z %| exp 2 i by (rewrite hi_split; apply dvdz_mull; exact dvdzz).
  have hw_dvd_z : exp 2 z %| W64.to_uint w.
  - rewrite /z; case (w = W64.zero) => [hw0 /= | hw0 /=].
    + by rewrite hw0 W64.to_uint0 dvdz0.
    + have [hz_bds [hdvd _]] := tzcnt64_spec w hw0.
      case (W64.to_uint (TZCNT_64 w).`6 <= i) => [hle | hgt].
      * have ->: min (W64.to_uint (TZCNT_64 w).`6) i = W64.to_uint (TZCNT_64 w).`6 by smt().
        exact hdvd.
      * have ->: min (W64.to_uint (TZCNT_64 w).`6) i = i by smt().
        have hle : exp 2 i %| exp 2 (W64.to_uint (TZCNT_64 w).`6).
        -- have ->: W64.to_uint (TZCNT_64 w).`6 = i + (W64.to_uint (TZCNT_64 w).`6 - i) by ring.
           rewrite exprD_nneg 1:/# 1:/#; apply dvdz_mulr; exact dvdzz.
        exact (dvdz_trans (exp 2 (W64.to_uint (TZCNT_64 w).`6)) _ _ hle hdvd).
  have hg_dvd_z : exp 2 z %| g_i.
  - rewrite dvdzE -(modz_dvd g_i (exp 2 i) (exp 2 z) h2z_dvd_i) -hmod (modz_dvd _ _ _ h2z_dvd_i).
    rewrite -dvdzE; exact hw_dvd_z.
  have hlt_odd : z < i => (g_i %/ exp 2 z) %% 2 <> 0.
  - move=> hzi.
    have hw0 : w <> W64.zero by (move: hzi; rewrite /z; case (w = W64.zero) => [? /= | ? /=]; smt()).
    have hz_eq : z = W64.to_uint (TZCNT_64 w).`6 by (move: hzi; rewrite /z; case (w = W64.zero) => [? /= | ? /=]; smt()).
    have [hz_bds [_ hwodd]] := tzcnt64_spec w hw0.
    have hmod_ge2 : 2 %| exp 2 (i - z).
    + have ->: i - z = (i - z - 1) + 1 by smt().
      rewrite exprS 1:/#; apply dvdz_mulr; exact dvdzz.
    have hdiv_mod : (W64.to_uint w %/ exp 2 z) %% exp 2 (i - z) = (g_i %/ exp 2 z) %% exp 2 (i - z).
    + have ->: W64.to_uint w %/ exp 2 z = (W64.to_uint w %% exp 2 i) %/ exp 2 z + (W64.to_uint w %/ exp 2 i) * exp 2 (i - z).
      * have h1 : W64.to_uint w = W64.to_uint w %% exp 2 i + (W64.to_uint w %/ exp 2 i) * exp 2 i by smt(divz_eq).
        have h2 : ((W64.to_uint w %/ exp 2 i) * exp 2 i) = ((W64.to_uint w %/ exp 2 i) * exp 2 (i - z)) * exp 2 z by (rewrite hi_split; ring).
        rewrite {1}h1 h2 divzMDr 1:/#; smt().
      have ->: g_i %/ exp 2 z = (g_i %% exp 2 i) %/ exp 2 z + (g_i %/ exp 2 i) * exp 2 (i - z).
      * have h1 : g_i = g_i %% exp 2 i + (g_i %/ exp 2 i) * exp 2 i by smt(divz_eq).
        have h2 : ((g_i %/ exp 2 i) * exp 2 i) = ((g_i %/ exp 2 i) * exp 2 (i - z)) * exp 2 z by (rewrite hi_split; ring).
        rewrite {1}h1 h2 divzMDr 1:/#; smt().
      by rewrite !modzMDr hmod.
    have hmod2_eq : (W64.to_uint w %/ exp 2 z) %% 2 = (g_i %/ exp 2 z) %% 2.
    + rewrite -(modz_dvd _ _ _ hmod_ge2) hdiv_mod (modz_dvd _ _ _ hmod_ge2) //.
    smt().
  split; [exact hz_bd | split; [exact hg_dvd_z | split; [exact hlt_odd |]]].
  have hshr : W64.to_uint (w `>>` (truncateu8 (W64.of_int z) `&` W8.of_int 63)) = W64.to_uint w %/ exp 2 z.
  - rewrite (trunc8_mask63 z _) 1:/# W64.shr_shrw 1:/# W64.to_uint_shr 1:/#.
    by rewrite (_ : 2 ^ z = exp 2 z) //.
  rewrite hshr.
  have ->: W64.to_uint w %/ exp 2 z = (W64.to_uint w %% exp 2 i) %/ exp 2 z + (W64.to_uint w %/ exp 2 i) * exp 2 (i - z).
  - have h1 : W64.to_uint w = W64.to_uint w %% exp 2 i + (W64.to_uint w %/ exp 2 i) * exp 2 i by smt(divz_eq).
    have h2 : ((W64.to_uint w %/ exp 2 i) * exp 2 i) = ((W64.to_uint w %/ exp 2 i) * exp 2 (i - z)) * exp 2 z by (rewrite hi_split; ring).
    rewrite {1}h1 h2 divzMDr 1:/#; smt().
  have ->: g_i %/ exp 2 z = (g_i %% exp 2 i) %/ exp 2 z + (g_i %/ exp 2 i) * exp 2 (i - z).
  - have h1 : g_i = g_i %% exp 2 i + (g_i %/ exp 2 i) * exp 2 i by smt(divz_eq).
    have h2 : ((g_i %/ exp 2 i) * exp 2 i) = ((g_i %/ exp 2 i) * exp 2 (i - z)) * exp 2 z by (rewrite hi_split; ring).
    rewrite {1}h1 h2 divzMDr 1:/#; smt().
  by rewrite !modzMDr hmod.
qed.

lemma w64_shl_sint (u : W64.t) (k : int) :
  0 <= k < 64 =>
  -(W %/ 2) <= W64.to_sint u * exp 2 k < W %/ 2 =>
  W64.to_sint (u `<<` (truncateu8 (W64.of_int k) `&` W8.of_int 63)) = W64.to_sint u * exp 2 k.
proof.
  move=> hk hbd.
  apply (to_sint_modW (W64.to_sint u * exp 2 k) _); first by smt().
  apply W64.to_uint_eq; rewrite (trunc8_mask63 k hk) W64.shl_shlw 1:/# W64.to_uint_shl 1:/# !W64.of_uintK ?W64_mod.
  rewrite -(modzMml (W64.to_uint u) (2 ^ k) W) -w64_sint_mod_W modzMml.
  by rewrite (_ : 2 ^ k = exp 2 k) //.
qed.

lemma w64_mask_lim (lim : int) :
  1 <= lim <= 6 =>
  W64.onew `>>` (truncateu8 (W64.of_int (64 - lim)) `&` W8.of_int 63) = W64.of_int (exp 2 lim - 1).
proof.
  move=> hlim.
  apply W64.to_uint_eq; rewrite (trunc8_mask63 (64 - lim) _) 1:/# W64.shr_shrw 1:/# W64.to_uint_shr 1:/# W64.to_uint_onew W64.of_uintK ?W64_mod.
  have h2l : 0 < exp 2 lim by smt(SafeGCD.pow2_ge1).
  have h2_64l : 0 < 2 ^ (64 - lim) by apply gt0_pow2.
  have hprod : 2 ^ (64 - lim) * exp 2 lim = W.
  - have ->: 2 ^ (64 - lim) = exp 2 (64 - lim) by done.
    rewrite -exprD_nneg 1:/# 1:/# (_ : 64 - lim + lim = 64) 1:/# exp2_64_W //.
  have ->: (W - 1) = (exp 2 lim - 1) * 2 ^ (64 - lim) + (2 ^ (64 - lim) - 1) by (rewrite -hprod; ring).
  rewrite divzMDl 1:/# divz_small 1:/# addr0 modz_small; smt().
qed.

lemma dettman_w_word (f g : W64.t) (f_i g_i lim i : int) :
  1 <= lim <= i => i <= 62 => lim <= 6 =>
  f_i %% 2 <> 0 =>
  W64.to_uint f %% exp 2 i = f_i %% exp 2 i =>
  W64.to_uint g %% exp 2 i = g_i %% exp 2 i =>
  let w_w = (((f * f - W64.of_int 2) * f) * g) `&` (W64.onew `>>` (truncateu8 (W64.of_int (64 - lim)) `&` W8.of_int 63)) in
  0 <= W64.to_uint w_w < exp 2 lim /\
  W64.to_uint w_w = (f_i * g_i * (f_i * f_i - 2)) %% exp 2 lim /\
  exp 2 lim %| (g_i + W64.to_uint w_w * f_i).
proof.
  move=> [hl1 hli] hi62 hl6 hfodd hfmod hgmod /=.
  have hl16 : 1 <= lim <= 6 by smt().
  rewrite (w64_mask_lim lim hl16).
  pose w_w := ((f * f - W64.of_int 2) * f * g) `&` W64.of_int (exp 2 lim - 1).
  have hlim0 : 0 <= lim by smt().
  have hw_u : W64.to_uint w_w = W64.to_uint ((f * f - W64.of_int 2) * f * g) %% exp 2 lim.
  - rewrite /w_w.
    have ->: W64.of_int (exp 2 lim - 1) = W64.of_int (2 ^ lim - 1) by done.
    exact (W64.to_uint_and_mod lim ((f * f - W64.of_int 2) * f * g) hlim0).
  have h2l_dvd_i : exp 2 lim %| exp 2 i.
  - have ->: i = lim + (i - lim) by ring.
    rewrite exprD_nneg 1:/# 1:/#; apply dvdz_mulr; exact dvdzz.
  have h2l_dvd_W : exp 2 lim %| W.
  - rewrite -exp2_64_W (_ : 64 = lim + (64 - lim)) 1:/# exprD_nneg 1:/# 1:/#.
    apply dvdz_mulr; exact dvdzz.
  have hf_l : W64.to_uint f %% exp 2 lim = f_i %% exp 2 lim.
  - by rewrite -(modz_dvd _ _ _ h2l_dvd_i) hfmod (modz_dvd _ _ _ h2l_dvd_i).
  have hg_l : W64.to_uint g %% exp 2 lim = g_i %% exp 2 lim.
  - by rewrite -(modz_dvd _ _ _ h2l_dvd_i) hgmod (modz_dvd _ _ _ h2l_dvd_i).
  have hprod : W64.to_uint ((f * f - W64.of_int 2) * f * g) %% exp 2 lim = (f_i * g_i * (f_i * f_i - 2)) %% exp 2 lim.
  - have hsub2 : W64.to_uint (f * f - W64.of_int 2) %% exp 2 lim = (f_i * f_i - 2) %% exp 2 lim.
    + rewrite W64.to_uintD W64.to_uintN W64.to_uintM W64.of_uintK ?W64_mod (modz_dvd _ _ _ h2l_dvd_W).
      rewrite -(modzDml _ _ (exp 2 lim)) (modz_dvd _ _ _ h2l_dvd_W).
      rewrite -(modzDmr _ _ (exp 2 lim)) (modz_dvd _ _ _ h2l_dvd_W).
      have ->: 2 %% W = 2 by done.
      rewrite -(modzMml (W64.to_uint f) (W64.to_uint f) (exp 2 lim)) hf_l modzMml.
      rewrite -(modzMmr f_i (W64.to_uint f) (exp 2 lim)) hf_l modzMmr.
      by rewrite modzDmr modzDml.
    have hmul3 : W64.to_uint ((f * f - W64.of_int 2) * f) %% exp 2 lim = ((f_i * f_i - 2) * f_i) %% exp 2 lim.
    + rewrite W64.to_uintM ?W64_mod (modz_dvd _ _ _ h2l_dvd_W).
      rewrite -(modzMml (W64.to_uint (f * f - W64.of_int 2)) (W64.to_uint f) (exp 2 lim)) hsub2 modzMml.
      by rewrite -(modzMmr (f_i * f_i - 2) (W64.to_uint f) (exp 2 lim)) hf_l modzMmr.
    rewrite W64.to_uintM ?W64_mod (modz_dvd _ _ _ h2l_dvd_W).
    rewrite -(modzMml (W64.to_uint ((f * f - W64.of_int 2) * f)) (W64.to_uint g) (exp 2 lim)) hmul3 modzMml.
    rewrite -(modzMmr ((f_i * f_i - 2) * f_i) (W64.to_uint g) (exp 2 lim)) hg_l modzMmr.
    by congr; congr; ring.
  rewrite hw_u hprod.
  exact (dettman_w_spec f_i g_i lim hfodd hl16).
qed.

lemma w64_mod_pow2_neg (x : W64.t) (x_i k : int) :
  0 <= k <= 64 => W64.to_uint x %% exp 2 k = x_i %% exp 2 k =>
  W64.to_uint (- x) %% exp 2 k = (- x_i) %% exp 2 k.
proof.
  move=> hk hx.
  have hkW : exp 2 k %| W.
  - rewrite -exp2_64_W (_ : 64 = k + (64 - k)) 1:/# exprD_nneg 1:/# 1:/#.
    apply dvdz_mulr; exact dvdzz.
  rewrite W64.to_uintN ?W64_mod (modz_dvd _ _ _ hkW).
  rewrite -(modzNm (W64.to_uint x) (exp 2 k)) hx modzNm //.
qed.

lemma w64_mod_pow2_add_mul (g f w : W64.t) (g_i f_i w_i k : int) :
  0 <= k <= 64 =>
  W64.to_uint g %% exp 2 k = g_i %% exp 2 k =>
  W64.to_uint f %% exp 2 k = f_i %% exp 2 k =>
  W64.to_uint w = w_i =>
  W64.to_uint (g + f * w) %% exp 2 k = (g_i + w_i * f_i) %% exp 2 k.
proof.
  move=> hk hg hf hw.
  have hkW : exp 2 k %| W.
  - rewrite -exp2_64_W (_ : 64 = k + (64 - k)) 1:/# exprD_nneg 1:/# 1:/#.
    apply dvdz_mulr; exact dvdzz.
  rewrite W64.to_uintD W64.to_uintM ?W64_mod !(modz_dvd _ _ _ hkW).
  rewrite -(modzDml (W64.to_uint g) ((W64.to_uint f * W64.to_uint w) %% W) (exp 2 k)) hg modzDml.
  rewrite -(modzDmr g_i ((W64.to_uint f * W64.to_uint w) %% W) (exp 2 k)) (modz_dvd _ _ _ hkW).
  rewrite -(modzMml (W64.to_uint f) (W64.to_uint w) (exp 2 k)) hf modzMml hw.
  rewrite modzDmr; congr; congr; ring.
qed.

lemma w64_add_mul_sint (q u w : W64.t) (q_i u_i w_i : int) :
  W64.to_sint q = q_i => W64.to_sint u = u_i => W64.to_uint w = w_i =>
  -(W %/ 2) <= q_i + u_i * w_i < W %/ 2 =>
  W64.to_sint (q + u * w) = q_i + u_i * w_i.
proof.
  move=> hq hu hw hbd.
  apply (to_sint_modW (q_i + u_i * w_i) _); first by smt().
  apply W64.to_uint_eq; rewrite W64.to_uintD W64.to_uintM !W64.of_uintK ?W64_mod.
  rewrite -(modzDml (W64.to_uint q) _ W) -w64_sint_mod_W hq modzDml.
  rewrite -(modzMml (W64.to_uint u) (W64.to_uint w) W) -w64_sint_mod_W hu modzMml hw.
  by rewrite modzDmr.
qed.

(* ============================================================================ *)
(* Section 4: Standard Bernstein-Yang Zero-Skipping Helper (for P-256)          *)
(* ============================================================================ *)

lemma divstep_mat_skip_zeros (tz z f g S : int) :
  0 <= tz => f %% 2 <> 0 => exp 2 tz %| g =>
  divstep_mat_n tz z f g S = (z - tz, f, g %/ exp 2 tz, S * exp 2 tz, 0, 0, S).
proof.
  move=> htz hfodd; move: z g S; elim/intind: tz htz => [|k hk ih] z g S hdvd.
  - by rewrite /divstep_mat_n iter0 ?expr0 ?divz1 ?mulr1 ?subr0; smt().
  - have hkS : exp 2 (k + 1) = exp 2 k * 2 by rewrite exprS // mulrC.
    have h2pos : 0 < exp 2 k by smt(SafeGCD.pow2_ge1).
    have hdvd_k : exp 2 k %| g.
    + have hdvd_step : exp 2 k %| exp 2 (k + 1).
      * rewrite hkS; apply dvdz_mulr; exact dvdzz.
      exact (dvdz_trans (exp 2 (k + 1)) _ _ hdvd_step hdvd).
    have hg_div2 : (g %/ exp 2 k) %% 2 = 0.
    + move: hdvd => /dvdzP [q hq]; rewrite hq hkS.
      have ->: q * (exp 2 k * 2) = (2 * q) * exp 2 k by ring.
      rewrite mulzK 1:/# mulrC modzMl //.
    rewrite /divstep_mat_n iterS // -/(divstep_mat_n k z f g S) (ih z g S hdvd_k) /divstep_mat_step /=.
    rewrite hg_div2 /= hkS divzMr 1:/# 1://.
    smt().
qed.

