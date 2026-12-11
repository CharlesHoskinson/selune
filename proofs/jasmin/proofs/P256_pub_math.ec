(* Pure mathematical foundations for NIST P-256 public ECDSA verification & pubkey decompression *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array12 Array96 Array257.
require import Common Primes EllipticCurve P256_curve.

import Ring.IntID IntOrder Bigint.

(* ============================================================================ *)
(* 1. P-256 Cofactor-1 Group & Prime-Order Distinctness Lemmas                  *)
(* ============================================================================ *)

section P256Group.

import P256 P256.Fp P256.Fp.ZModpField.

local lemma pigeonhole_int (m : int) :
  0 <= m =>
  forall (n : int) (f : int -> int),
    m < n =>
    (forall i, 0 <= i < n => 0 <= f i < m) =>
    exists i j, 0 <= i < j /\ j < n /\ f i = f j.
proof.
  elim/intind: m => [|m hm ih] n f hmn hf.
  - have [_ hf0] := hf 0 _; first by smt().
    by smt().
  - case: (exists i1, 0 <= i1 < n /\ f i1 = m) => [[i1 [hi1_b hi1_v]] | hnom].
    + case: (exists i2, 0 <= i2 < n /\ i2 <> i1 /\ f i2 = m) => [[i2 [hi2_b [hne hi2_v]]] | hunq].
      * case: (i1 < i2) => hlt; [exists i1 i2 | exists i2 i1]; smt().
      * pose g := fun (k : int) => if k < i1 then f k else f (k + 1).
        have hg_bd : forall k, 0 <= k < n - 1 => 0 <= g k < m.
        - move=> k hk; rewrite /g; case: (k < i1) => hki.
          + have hkn : 0 <= k < n by smt().
            have [h0 hhi] := hf k hkn.
            have hne : (f k = m) => false by move=> hfm; apply hunq; exists k; smt().
            smt().
          + have hkn : 0 <= k + 1 < n by smt().
            have [h0 hhi] := hf (k + 1) hkn.
            have hne : (f (k + 1) = m) => false by move=> hfm; apply hunq; exists (k + 1); smt().
            smt().
        have hlt_n : m < n - 1 by smt().
        case: (ih (n - 1) g hlt_n hg_bd) => a b hres.
        pose a' := if a < i1 then a else a + 1.
        pose b' := if b < i1 then b else b + 1.
        exists a' b'; smt().
    + have hf' : forall i, 0 <= i < n => 0 <= f i < m.
      * move=> i hi; have [h0 hhi] := hf i hi.
        have hne : (f i = m) => false by move=> hfm; apply hnom; exists i; smt().
        smt().
      have hmn' : m < n by smt().
      exact (ih n f hmn' hf').
qed.

op p256_pt_rank (P : P256.pt) : int =
  with P = ECInf => 2 * P_256_val
  with P = ECAff x y =>
    2 * P256.Fp.asint x + (if P256.Fp.asint y <= (P_256_val - 1) %/ 2 then 0 else 1).

lemma p256_pt_rank_range (P : P256.pt) :
  0 <= p256_pt_rank P < 2 * P_256_val + 1.
proof.
  case: P => [|x y] /=; [smt(P_256_gt1000) |].
  have hx : 0 <= P256.Fp.asint x < P_256_val by exact (P256.Fp.rg_asint x).
  smt(P_256_gt1000).
qed.

lemma p256_pt_rank_inj (P Q : P256.pt) :
  P256.on_curve P => P256.on_curve Q =>
  p256_pt_rank P = p256_pt_rank Q => P = Q.
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1].
  - move=> _; case: Q hQ => [|x2 y2] //= _.
    have hx2 : 0 <= P256.Fp.asint x2 < P_256_val by exact (P256.Fp.rg_asint x2).
    smt().
  - move=> hP; case: Q hQ => [|x2 y2].
    + move=> _ /=; have hx1 : 0 <= P256.Fp.asint x1 < P_256_val by exact (P256.Fp.rg_asint x1).
      smt().
    + move=> hQ /= heq.
      have hx : P256.Fp.asint x1 = P256.Fp.asint x2 by smt().
      have hx_eq : x1 = x2 by apply P256.Fp.asint_inj; exact hx.
      subst x2.
      have hpar : (P256.Fp.asint y1 <= (P_256_val - 1) %/ 2) = (P256.Fp.asint y2 <= (P_256_val - 1) %/ 2) by smt().
      have hy1_nz : y1 <> P256.Fp.zero by exact (P256.aff_y_neq0 x1 y1 hP).
      have hsq : (y1 - y2) * (y1 + y2) = P256.Fp.zero.
      * have -> : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
        move: hP hQ; rewrite !P256_on_curve_iff => -> ->; ring.
      move: hsq; rewrite mulf_eq0 subr_eq0 addr_eq0; case => [<- // | hy_opp].
      have hy1_b : 0 <= P256.Fp.asint y1 < P_256_val by exact (P256.Fp.rg_asint y1).
      have hy2_a : P256.Fp.asint y2 = P_256_val - P256.Fp.asint y1.
      * have hsum : P256.Fp.asint (-y2) + P256.Fp.asint y2 = P_256_val \/ (y2 = P256.Fp.zero).
        - case: (y2 = P256.Fp.zero) => [hy20 | hy2nz]; [by right | left].
          have hy2_b : 0 <= P256.Fp.asint y2 < P_256_val by exact (P256.Fp.rg_asint y2).
          have hy2_a0 : P256.Fp.asint y2 <> 0.
          + case: (P256.Fp.asint y2 = 0) => [h0 | //].
            by have : y2 = P256.Fp.zero by apply P256.Fp.asint_inj; rewrite h0 P256.Fp.zeroE.
          have oppE_p : P256.Fp.asint (-y2) = (- (P256.Fp.asint y2)) %% P_256_val by exact (P256.Fp.oppE y2).
          rewrite oppE_p -(modzDl (-(P256.Fp.asint y2)) P_256_val).
          have -> : P_256_val + -(P256.Fp.asint y2) = P_256_val - P256.Fp.asint y2 by ring.
          rewrite modz_small; smt(P_256_gt1000).
        move: hsum => [hs | hy20].
        - by rewrite -hy_opp in hs; smt().
        - by move: hy1_nz; rewrite hy_opp hy20 oppr0.
      have hy1_a0 : P256.Fp.asint y1 <> 0.
      * case: (P256.Fp.asint y1 = 0) => [h0 | //].
        by have : y1 = P256.Fp.zero by apply P256.Fp.asint_inj; rewrite h0 P256.Fp.zeroE.
      have hodd : P_256_val = 2 * ((P_256_val - 1) %/ 2) + 1 by rewrite /P_256_val.
      by smt().
qed.

lemma p256_cofactor1 (Q : P256.pt) :
  P256.on_curve Q => exists d, 0 <= d < N_256_val /\ Q = P256.ec_mul d G_P256.
proof.
  move=> hQ.
  case: (exists d, 0 <= d < N_256_val /\ Q = P256.ec_mul d G_P256) => [// | hno].
  pose pt_of := fun (i : int) =>
    if i < N_256_val then P256.ec_mul i G_P256
    else if i < 2 * N_256_val then P256.ec_add Q (P256.ec_mul (i - N_256_val) G_P256)
    else P256.ec_add (P256.ec_neg Q) (P256.ec_mul (i - 2 * N_256_val) G_P256).
  have hpt_on : forall i, P256.on_curve (pt_of i).
  - move=> i; rewrite /pt_of; case: (i < N_256_val) => hi1.
    + exact (P256.ec_mul_on_curve _ _ G_P256_on_curve).
    + case: (i < 2 * N_256_val) => hi2.
      * exact (P256.ec_add_on_curve _ _ hQ (P256.ec_mul_on_curve _ _ G_P256_on_curve)).
      * exact (P256.ec_add_on_curve _ _ (P256.ec_neg_on_curve _ hQ) (P256.ec_mul_on_curve _ _ G_P256_on_curve)).
  pose f := fun (i : int) => p256_pt_rank (pt_of i).
  have hlt : 2 * P_256_val + 1 < 3 * N_256_val by rewrite /P_256_val /N_256_val.
  have hrange : forall i, 0 <= i < 3 * N_256_val => 0 <= f i < 2 * P_256_val + 1
    by move=> i _; exact (p256_pt_rank_range (pt_of i)).
  have hge0 : 0 <= 2 * P_256_val + 1 by smt(P_256_gt1000).
  case: (pigeonhole_int (2 * P_256_val + 1) hge0 (3 * N_256_val) f hlt hrange) => i j hpair.
  have hij : 0 <= i < j by smt().
  have hj : j < 3 * N_256_val by smt().
  have heq : f i = f j by smt().
  have hpt_eq : pt_of i = pt_of j by exact (p256_pt_rank_inj _ _ (hpt_on i) (hpt_on j) heq).
  have hNpos : 0 < N_256_val by smt(prime_N_256_val gt0_prime).
  have hsub_G : forall a b, P256.ec_mul a G_P256 = P256.ec_mul b G_P256 => (a - b) %% N_256_val = 0.
  - move=> a b heqG.
    have hinf : P256.ec_mul (a - b) G_P256 = ECInf.
    + rewrite P256.ec_mul_add 1:G_P256_on_curve heqG P256.ec_mul_neg P256.ec_add_neg_r 1:(P256.ec_mul_on_curve _ _ G_P256_on_curve) //.
    by move: hinf; rewrite G_P256_mul_eq_inf_iff.
  have hcanc : forall A B C, P256.on_curve A => P256.on_curve B => P256.on_curve C =>
      P256.ec_add A B = P256.ec_add A C => B = C.
  - move=> A B C hA hB hC hAB.
    have hl : P256.ec_add (P256.ec_add A B) (P256.ec_neg A) = B
      by rewrite (P256.ec_add_comm A B hA hB) P256.ec_add_cancel //.
    have hr : P256.ec_add (P256.ec_add A C) (P256.ec_neg A) = C
      by rewrite (P256.ec_add_comm A C hA hC) P256.ec_add_cancel //.
    by rewrite -hl hAB hr.
  move: hpt_eq; rewrite /pt_of.
  case: (i < N_256_val) => hi1; case: (j < N_256_val) => hj1.
  - move=> heqG; have := hsub_G i j heqG; smt().
  - case: (j < 2 * N_256_val) => hj2.
    + move=> h1.
      have hQeq : Q = P256.ec_mul ((i - (j - N_256_val)) %% N_256_val) G_P256.
      * rewrite -G_P256_mul_mod P256.ec_mul_add 1:G_P256_on_curve h1 P256.ec_mul_neg.
        by rewrite P256.ec_add_cancel 1:hQ 1:(P256.ec_mul_on_curve _ _ G_P256_on_curve).
      by apply hno; exists ((i - (j - N_256_val)) %% N_256_val); split; [smt(modz_cmp) | exact hQeq].
    + move=> h1.
      have hQeq : Q = P256.ec_mul (((j - 2 * N_256_val) - i) %% N_256_val) G_P256.
      * pose B := P256.ec_mul (j - 2 * N_256_val) G_P256.
        have hB_on : P256.on_curve B by exact (P256.ec_mul_on_curve _ _ G_P256_on_curve).
        have hnQ_on : P256.on_curve (P256.ec_neg Q) by exact (P256.ec_neg_on_curve _ hQ).
        have hnB_on : P256.on_curve (P256.ec_neg B) by exact (P256.ec_neg_on_curve _ hB_on).
        rewrite -G_P256_mul_mod P256.ec_mul_add 1:G_P256_on_curve P256.ec_mul_neg h1 -/B.
        rewrite (P256.ec_neg_add (P256.ec_neg Q) B hnQ_on hB_on) P256.ec_neg_invol.
        rewrite (P256.ec_add_comm Q (P256.ec_neg B) hQ hnB_on).
        by rewrite -(P256.ec_add_assoc B (P256.ec_neg B) Q hB_on hnB_on hQ) P256.ec_add_neg_r // P256.ec_add_0l.
      by apply hno; exists (((j - 2 * N_256_val) - i) %% N_256_val); split; [smt(modz_cmp) | exact hQeq].
  - smt().
  - case: (i < 2 * N_256_val) => hi2; case: (j < 2 * N_256_val) => hj2.
    + move=> h1; have hG := hcanc Q _ _ hQ (P256.ec_mul_on_curve _ _ G_P256_on_curve) (P256.ec_mul_on_curve _ _ G_P256_on_curve) h1.
      have := hsub_G _ _ hG; smt().
    + move=> h1.
      pose k := (j - 2 * N_256_val) - (i - N_256_val).
      have h2Q : P256.ec_add Q Q = P256.ec_mul k G_P256.
      * pose A := P256.ec_mul (i - N_256_val) G_P256.
        pose B := P256.ec_mul (j - 2 * N_256_val) G_P256.
        have hA_on : P256.on_curve A by exact (P256.ec_mul_on_curve _ _ G_P256_on_curve).
        have hB_on : P256.on_curve B by exact (P256.ec_mul_on_curve _ _ G_P256_on_curve).
        have hstep : P256.ec_add Q (P256.ec_add (P256.ec_add Q A) (P256.ec_neg A))
                   = P256.ec_add Q (P256.ec_add (P256.ec_add (P256.ec_neg Q) B) (P256.ec_neg A))
          by rewrite h1.
        have hlhs : P256.ec_add Q (P256.ec_add (P256.ec_add Q A) (P256.ec_neg A)) = P256.ec_add Q Q
          by rewrite P256.ec_add_cancel.
        have hrhs : P256.ec_add Q (P256.ec_add (P256.ec_add (P256.ec_neg Q) B) (P256.ec_neg A)) = P256.ec_mul k G_P256.
        - have hnQ_on : P256.on_curve (P256.ec_neg Q) by exact (P256.ec_neg_on_curve _ hQ).
          have hnA_on : P256.on_curve (P256.ec_neg A) by exact (P256.ec_neg_on_curve _ hA_on).
          have hBA_on : P256.on_curve (P256.ec_add B (P256.ec_neg A)) by exact (P256.ec_add_on_curve _ _ hB_on hnA_on).
          rewrite (P256.ec_add_assoc (P256.ec_neg Q) B (P256.ec_neg A) hnQ_on hB_on hnA_on).
          rewrite -(P256.ec_add_assoc Q (P256.ec_neg Q) (P256.ec_add B (P256.ec_neg A)) hQ hnQ_on hBA_on).
          rewrite P256.ec_add_neg_r // P256.ec_add_0l.
          by rewrite /k P256.ec_mul_add 1:G_P256_on_curve P256.ec_mul_neg.
        by rewrite -hlhs hstep hrhs.
      pose halfN := (N_256_val + 1) %/ 2.
      have h2half : 2 * halfN = N_256_val + 1 by rewrite /halfN /N_256_val.
      pose d := (k * halfN) %% N_256_val.
      pose R := P256.ec_add Q (P256.ec_neg (P256.ec_mul d G_P256)).
      have hR_on : P256.on_curve R by exact (P256.ec_add_on_curve _ _ hQ (P256.ec_neg_on_curve _ (P256.ec_mul_on_curve _ _ G_P256_on_curve))).
      have hR_nz : R <> ECInf.
      * case: (R = ECInf) => [hR0 | //].
        have hQd : Q = P256.ec_mul d G_P256.
        - have hdG_on : P256.on_curve (P256.ec_mul d G_P256) by exact (P256.ec_mul_on_curve _ _ G_P256_on_curve).
          have hndG_on : P256.on_curve (P256.ec_neg (P256.ec_mul d G_P256)) by exact (P256.ec_neg_on_curve _ hdG_on).
          have htmp : P256.ec_add R (P256.ec_mul d G_P256) = P256.ec_add ECInf (P256.ec_mul d G_P256) by rewrite hR0.
          move: htmp; rewrite /R P256.ec_add_0l (P256.ec_add_assoc Q (P256.ec_neg (P256.ec_mul d G_P256)) (P256.ec_mul d G_P256) hQ hndG_on hdG_on) P256.ec_add_neg_l // P256.ec_add_0r //.
        by apply hno; exists d; split; [exact (modz_cmp _ _ hNpos) | exact hQd].
      have h2d : P256.ec_mul (2 * d) G_P256 = P256.ec_mul k G_P256.
      * rewrite G_P256_mul_mod (G_P256_mul_mod k).
        have -> : (2 * d) %% N_256_val = k %% N_256_val.
        - rewrite /d -modzMmr modz_mod modzMmr.
          have -> : 2 * (k * halfN) = k * (2 * halfN) by ring.
          rewrite h2half.
          have -> : k * (N_256_val + 1) = k * N_256_val + k by ring.
          by rewrite modzMDl.
        done.
      have hR2 : P256.ec_add R R = ECInf.
      * rewrite /R.
        pose D := P256.ec_neg (P256.ec_mul d G_P256).
        have hD_on : P256.on_curve D by exact (P256.ec_neg_on_curve _ (P256.ec_mul_on_curve _ _ G_P256_on_curve)).
        have hQD_on : P256.on_curve (P256.ec_add Q D) by exact (P256.ec_add_on_curve _ _ hQ hD_on).
        have hrearr : P256.ec_add (P256.ec_add Q D) (P256.ec_add Q D) = P256.ec_add (P256.ec_add Q Q) (P256.ec_add D D).
        - have hDD_on : P256.on_curve (P256.ec_add D D) by exact (P256.ec_add_on_curve _ _ hD_on hD_on).
          rewrite (P256.ec_add_assoc Q D (P256.ec_add Q D) hQ hD_on hQD_on).
          rewrite -(P256.ec_add_assoc D Q D hD_on hQ hD_on).
          rewrite (P256.ec_add_comm D Q hD_on hQ).
          rewrite (P256.ec_add_assoc Q D D hQ hD_on hD_on).
          by rewrite -(P256.ec_add_assoc Q Q (P256.ec_add D D) hQ hQ hDD_on).
        have hDD : P256.ec_add D D = P256.ec_neg (P256.ec_mul (2 * d) G_P256).
        - rewrite /D (_ : 2 * d = d + d) 1:/# P256.ec_mul_add 1:G_P256_on_curve P256.ec_neg_add 1:(P256.ec_mul_on_curve _ _ G_P256_on_curve) 1:(P256.ec_mul_on_curve _ _ G_P256_on_curve) //.
        by rewrite hrearr hDD h2Q h2d P256.ec_add_neg_r 1:(P256.ec_mul_on_curve _ _ G_P256_on_curve).
      have hno2 : forall (X : P256.pt), P256.on_curve X => X <> ECInf => P256.ec_add X X = ECInf => false.
      * case=> [|rx ry] // hc _ hinf.
        have hy0 : ry = P256.Fp.zero.
        - move: hinf; rewrite /=.
          case: (ry = -ry) => [hy | //].
          have h2y : P256.f2 * ry = P256.Fp.zero.
          + rewrite /P256.f2; have -> : (P256.Fp.one + P256.Fp.one) * ry = ry + ry by ring.
            by rewrite {2}hy addrN.
          by move: h2y; rewrite mulf_eq0 P256.f2_neq0.
        by move: (P256.aff_y_neq0 rx ry hc); rewrite hy0.
      exact (hno2 R hR_on hR_nz hR2).
    + smt().
    + move=> h1; have hG := hcanc (P256.ec_neg Q) _ _ (P256.ec_neg_on_curve _ hQ) (P256.ec_mul_on_curve _ _ G_P256_on_curve) (P256.ec_mul_on_curve _ _ G_P256_on_curve) h1.
      have := hsub_G _ _ hG; smt().
qed.

lemma p256_point_order (Q : P256.pt) :
  P256.on_curve Q => P256.ec_mul N_256_val Q = ECInf.
proof.
  move=> hQ; case: (p256_cofactor1 Q hQ) => d [_ ->].
  rewrite -P256.ec_mul_mul 1:G_P256_on_curve (IntID.mulrC N_256_val d) P256.ec_mul_mul 1:G_P256_on_curve G_P256_order P256.ec_mul_inf //.
qed.

lemma p256_point_mul_mod (k : int) (Q : P256.pt) :
  P256.on_curve Q => P256.ec_mul k Q = P256.ec_mul (k %% N_256_val) Q.
proof.
  move=> hQ; have hNpos : 0 < N_256_val by smt(prime_N_256_val gt0_prime).
  exact (P256.ec_mul_mod_order N_256_val k Q hQ hNpos (p256_point_order Q hQ)).
qed.

lemma p256_point_small_neq_inf (k : int) (Q : P256.pt) :
  P256.on_curve Q => Q <> ECInf => 0 < `|k| < N_256_val =>
  P256.ec_mul k Q <> ECInf.
proof.
  move=> hQ hQnz hk.
  case: (0 <= k) => hk0.
  - have hk_bd : 0 < k < N_256_val by smt().
    exact (P256.ec_mul_prime_order_neq_inf N_256_val k Q hQ hQnz prime_N_256_val (p256_point_order Q hQ) hk_bd).
  - rewrite {1}(_ : k = -(-k)) 1:/# P256.ec_mul_neg.
    have hk_bd : 0 < -k < N_256_val by smt().
    have hpos : P256.ec_mul (-k) Q <> ECInf
      by exact (P256.ec_mul_prime_order_neq_inf N_256_val (-k) Q hQ hQnz prime_N_256_val (p256_point_order Q hQ) hk_bd).
    by case: (P256.ec_mul (-k) Q) hpos.
qed.

lemma p256_point_diff_x_small (Q : P256.pt) (a b : int) :
  P256.on_curve Q => Q <> ECInf =>
  0 < a < N_256_val => 0 < b < N_256_val => a <> b => a + b <> N_256_val =>
  exists x1 y1 x2 y2,
    P256.ec_mul a Q = ECAff x1 y1 /\
    P256.ec_mul b Q = ECAff x2 y2 /\
    x1 <> x2.
proof.
  move=> hQ hQnz ha hb hne hsum.
  have ha_abs : 0 < `|a| < N_256_val by smt().
  have hb_abs : 0 < `|b| < N_256_val by smt().
  have ha_nz : P256.ec_mul a Q <> ECInf by exact (p256_point_small_neq_inf a Q hQ hQnz ha_abs).
  have hb_nz : P256.ec_mul b Q <> ECInf by exact (p256_point_small_neq_inf b Q hQ hQnz hb_abs).
  have hex_a : exists x1 y1, P256.ec_mul a Q = ECAff x1 y1.
  - by case: (P256.ec_mul a Q) ha_nz => // x1 y1 _; exists x1 y1.
  have hex_b : exists x2 y2, P256.ec_mul b Q = ECAff x2 y2.
  - by case: (P256.ec_mul b Q) hb_nz => // x2 y2 _; exists x2 y2.
  case: hex_a => x1 y1 ha_eq.
  case: hex_b => x2 y2 hb_eq.
  have hon1 : P256.on_curve (ECAff x1 y1) by rewrite -ha_eq; exact (P256.ec_mul_on_curve a Q hQ).
  have hon2 : P256.on_curve (ECAff x2 y2) by rewrite -hb_eq; exact (P256.ec_mul_on_curve b Q hQ).
  exists x1 y1 x2 y2; split; [exact ha_eq | split; [exact hb_eq |]].
  case: (x1 = x2) => [hx | //].
  have hsq : (y1 - y2) * (y1 + y2) = P256.Fp.zero.
  - have -> : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
    move: hon1 hon2; rewrite !P256_on_curve_iff hx => -> ->; ring.
  move: hsq; rewrite mulf_eq0 subr_eq0 addr_eq0 => -[hy | hy].
  - have heq_pt : P256.ec_mul a Q = P256.ec_mul b Q by rewrite ha_eq hb_eq hx hy.
    have hinf : P256.ec_mul (a - b) Q = ECInf.
    + rewrite P256.ec_mul_add 1:hQ heq_pt P256.ec_mul_neg P256.ec_add_neg_r 1:(P256.ec_mul_on_curve _ _ hQ) //.
    have hdiff_nz : 0 < `|a - b| < N_256_val by smt().
    by have := p256_point_small_neq_inf (a - b) Q hQ hQnz hdiff_nz.
  - have hopp_pt : P256.ec_mul b Q = P256.ec_neg (P256.ec_mul a Q).
    + by rewrite ha_eq hb_eq /= hx hy opprK.
    have hinf : P256.ec_mul (a + b) Q = ECInf.
    + by rewrite P256.ec_mul_add 1:hQ hopp_pt P256.ec_add_neg_r 1:(P256.ec_mul_on_curve _ _ hQ).
    rewrite p256_point_mul_mod // in hinf.
    have hsum_bd : 0 < `|(a + b) %% N_256_val| < N_256_val by smt().
    by have := p256_point_small_neq_inf ((a + b) %% N_256_val) Q hQ hQnz hsum_bd.
qed.

end section P256Group.

(* ============================================================================ *)
(* 2. Big-Endian 256-Bit Wire Load/Store, Pointers, Table & Spec Predicates     *)
(* ============================================================================ *)

section P256Wire.

lemma ptr_add_small64 (p : W64.t) (k : int) :
  0 <= k => W64.to_uint p + k < W =>
  W64.to_uint (p + W64.of_int k) = W64.to_uint p + k.
proof.
  move=> hk hlt.
  have hk_u : W64.to_uint (W64.of_int k) = k
    by rewrite W64.of_uintK W64_mod /W modz_small //; smt(W64.to_uint_cmp).
  by rewrite W64.to_uintD_small; [rewrite hk_u W64_mod /W; smt() | rewrite hk_u].
qed.

op load_be32 (m : global_mem_t) (p : W64.t) : int =
  BIA.bigi predT (fun i => W8.to_uint m.[W64.to_uint p + 31 - i] * exp 256 i) 0 32.

local lemma exp256_pos (n : int) : 0 <= n => 0 < exp 256 n.
proof.
  move=> hn; elim/intind: n hn => [|k hk ih]; [by rewrite expr0 | by rewrite exprS //; smt()].
qed.

local lemma exp256_8 : exp 256 8 = W.
proof.
  have -> : 256 = exp 2 8 by rewrite pow2_8.
  by rewrite -exprM (_ : 8 * 8 = 64) // pow2_64 /W.
qed.

local lemma exp256_big_bound (n : int) (f : int -> int) :
  0 <= n => (forall i, 0 <= i < n => 0 <= f i < 256) =>
  0 <= BIA.bigi predT (fun i => f i * exp 256 i) 0 n < exp 256 n.
proof.
  move=> hn; elim/intind: n hn => [_|k hk ih hf].
  - by rewrite BIA.big_geq // expr0.
  - have hsub : 0 <= BIA.bigi predT (fun i => f i * exp 256 i) 0 k < exp 256 k
      by apply ih => i hi; apply hf; smt().
    have hlast := hf k _; first smt().
    have hp := exp256_pos k hk.
    rewrite BIA.big_int_recr // exprS //.
    have h0 : 0 <= f k * exp 256 k by apply mulr_ge0; smt().
    have h1 : f k * exp 256 k <= 255 * exp 256 k by apply ler_wpmul2r; smt().
    smt().
qed.

lemma load_be32_bounds (m : global_mem_t) (p : W64.t) :
  0 <= load_be32 m p < W4.
proof.
  have h8 : exp 256 8 = W by exact exp256_8.
  have h32 : exp 256 32 = W4.
  - have -> : 32 = 8 + 8 + 8 + 8 by done.
    by rewrite !exprD_nneg // h8 /W4 /W3 /W2.
  rewrite -h32 /load_be32; apply exp256_big_bound => // i _.
  by have [] := W8.to_uint_cmp m.[W64.to_uint p + 31 - i].
qed.

lemma load_be32_frame (m1 m2 : global_mem_t) (p : W64.t) :
  (forall j, W64.to_uint p <= j < W64.to_uint p + 32 => m1.[j] = m2.[j]) =>
  load_be32 m1 p = load_be32 m2 p.
proof.
  move=> heq; rewrite /load_be32; apply BIA.eq_big_int => i hi /=.
  by rewrite heq 1:/#.
qed.

lemma bswap64_bits8 (w : W64.t) (k : int) :
  0 <= k < 8 => (BSWAP_64 w) \bits8 k = w \bits8 (7 - k).
proof.
  move=> hk; rewrite /BSWAP_64 /(\o) /=.
  have hsz : size (rev (W8u8.Pack.to_list (W8u8.unpack8 w))) = 8
    by rewrite size_rev W8u8.Pack.size_to_list.
  rewrite W8u8.get_pack8 // nth_rev 1:(W8u8.Pack.size_to_list) 1://.
  rewrite W8u8.Pack.size_to_list W8u8.Pack.get_to_list W8u8.get_unpack8 1:/#.
  by congr; smt().
qed.

local lemma int_base256_decomp (n x : int) :
  0 <= n => 0 <= x < exp 256 n =>
  x = BIA.bigi predT (fun i => ((x %/ exp 256 i) %% 256) * exp 256 i) 0 n.
proof.
  move=> hn; elim/intind: n hn x => [x hx | k hk ih x hx].
  - rewrite expr0 in hx; have -> : x = 0 by smt().
    by rewrite BIA.big_geq.
  - have hkpos := exp256_pos k hk.
    have hk_eq : exp 256 (k + 1) = 256 * exp 256 k by rewrite exprS.
    pose q := x %/ exp 256 k.
    pose r := x %% exp 256 k.
    have hq_bd : 0 <= q < 256 by rewrite /q; smt().
    have hr_bd : 0 <= r < exp 256 k by rewrite /r; exact (modz_cmp x (exp 256 k) hkpos).
    have hdecomp : x = r + q * exp 256 k by rewrite /q /r; have := divz_eq x (exp 256 k); smt().
    have hq_mod : q %% 256 = q by rewrite modz_small.
    have hsub :
      BIA.bigi predT (fun i => ((x %/ exp 256 i) %% 256) * exp 256 i) 0 k =
      BIA.bigi predT (fun i => ((r %/ exp 256 i) %% 256) * exp 256 i) 0 k.
    + apply BIA.eq_big_int => i hi /=.
      have hi_pos : 0 < exp 256 i by apply exp256_pos; smt().
      have hd_pos : 1 <= k - i by smt().
      have hexp_k : exp 256 k = exp 256 (k - i) * exp 256 i by rewrite -exprD_nneg 1:/# 1:/#; congr; smt().
      have hexp_d : exp 256 (k - i) = 256 * exp 256 (k - i - 1) by rewrite -exprS 1:/#; congr; smt().
      have hx_div : x %/ exp 256 i = r %/ exp 256 i + (q * exp 256 (k - i - 1)) * 256.
      * rewrite hdecomp hexp_k hexp_d.
        have -> : r + q * (256 * exp 256 (k - i - 1) * exp 256 i) =
                  r + (q * exp 256 (k - i - 1) * 256) * exp 256 i by ring.
        by rewrite divzMDr; smt().
      by rewrite hx_div modzMDr.
    rewrite BIA.big_int_recr // hsub -(ih r hr_bd) /=.
    have -> : (x %/ exp 256 k) %% 256 = q by rewrite -/q modz_small.
    by rewrite -hdecomp.
qed.

lemma w64_to_uint_bits8 (w : W64.t) :
  W64.to_uint w = BIA.bigi predT (fun i => W8.to_uint (w \bits8 i) * exp 256 i) 0 8.
proof.
  have hbd : 0 <= W64.to_uint w < exp 256 8 by rewrite exp256_8; exact to_uint_bound.
  have -> : W64.to_uint w = BIA.bigi predT (fun i => ((W64.to_uint w %/ exp 256 i) %% 256) * exp 256 i) 0 8
    by apply (int_base256_decomp 8 (W64.to_uint w) _ hbd); smt().
  apply BIA.eq_big_int => i hi /=.
  rewrite W8u8.bits8_div 1:/# W8.of_uintK (_ : W8.modulus = 256) //=.
  have -> : 2 ^ (8 * i) = exp 256 i.
  - have -> : 256 = exp 2 8 by rewrite pow2_8.
    by rewrite -exprM (_ : 2 ^ (8 * i) = exp 2 (8 * i)) //; smt().
  done.
qed.

local lemma bswap64_load64_sum (m : global_mem_t) (a : int) :
  W64.to_uint (BSWAP_64 (loadW64 m a)) =
  BIA.bigi predT (fun k => W8.to_uint m.[a + 7 - k] * exp 256 k) 0 8.
proof.
  rewrite w64_to_uint_bits8; apply BIA.eq_big_int => k hk /=.
  by rewrite bswap64_bits8 // loadW64_bits8 1:/# (_ : a + (7 - k) = a + 7 - k) 1:/#.
qed.

local lemma bigi_shift_exp256 (off : int) (f : int -> int) :
  0 <= off =>
  BIA.bigi predT (fun k => f k * exp 256 k) 0 8 * exp 256 off =
  BIA.bigi predT (fun i => f (i - off) * exp 256 i) off (off + 8).
proof.
  move=> hoff.
  rewrite Bigint.BIA.mulr_suml.
  have hlhs : BIA.bigi predT (fun k => (f k * exp 256 k) * exp 256 off) 0 8 =
              BIA.bigi predT (fun k => f k * exp 256 (k + off)) 0 8
    by apply BIA.eq_big_int => k hk /=; rewrite exprD_nneg 1:/# //; ring.
  rewrite hlhs /=.
  have -> : off + 8 = off + 8 by ring.
  have hgen : forall n, 0 <= n =>
    BIA.bigi predT (fun k => f k * exp 256 (k + off)) 0 n =
    BIA.bigi predT (fun i => f (i - off) * exp 256 i) off (off + n).
  - move=> n hn; elim/intind: n hn => [|m hm ih].
    + by rewrite !BIA.big_geq 1:/# 1:/#.
    + rewrite (_ : off + (m + 1) = (off + m) + 1) 1:/# !BIA.big_int_recr 1:/# 1:/# /=.
      by rewrite ih (_ : off + m - off = m) 1:/# (_ : m + off = off + m) 1:/#.
  by apply hgen.
qed.

lemma load_be32_eq_bswap (m : global_mem_t) (p : W64.t) :
  val4
    (BSWAP_64 (loadW64 m (W64.to_uint p + 24)))
    (BSWAP_64 (loadW64 m (W64.to_uint p + 16)))
    (BSWAP_64 (loadW64 m (W64.to_uint p + 8)))
    (BSWAP_64 (loadW64 m (W64.to_uint p))) = load_be32 m p.
proof.
  rewrite /val4 !bswap64_load64_sum /W3 /W2 -exp256_8.
  have h16 : exp 256 8 * exp 256 8 = exp 256 16 by rewrite -exprD_nneg.
  have h24 : exp 256 8 * exp 256 8 * exp 256 8 = exp 256 24 by rewrite -!exprD_nneg.
  rewrite h24 h16.
  have h1 : exp 256 8 * BIA.bigi predT (fun k => W8.to_uint m.[W64.to_uint p + 16 + 7 - k] * exp 256 k) 0 8 =
            BIA.bigi predT (fun i => W8.to_uint m.[W64.to_uint p + 31 - i] * exp 256 i) 8 16.
  - rewrite mulrC bigi_shift_exp256 //; apply BIA.eq_big_int => i hi /=; congr; smt().
  have h2 : exp 256 16 * BIA.bigi predT (fun k => W8.to_uint m.[W64.to_uint p + 8 + 7 - k] * exp 256 k) 0 8 =
            BIA.bigi predT (fun i => W8.to_uint m.[W64.to_uint p + 31 - i] * exp 256 i) 16 24.
  - rewrite mulrC bigi_shift_exp256 //; apply BIA.eq_big_int => i hi /=; congr; smt().
  have h3 : exp 256 24 * BIA.bigi predT (fun k => W8.to_uint m.[W64.to_uint p + 7 - k] * exp 256 k) 0 8 =
            BIA.bigi predT (fun i => W8.to_uint m.[W64.to_uint p + 31 - i] * exp 256 i) 24 32.
  - rewrite mulrC bigi_shift_exp256 //; apply BIA.eq_big_int => i hi /=; congr; smt().
  have h0 : BIA.bigi predT (fun k => W8.to_uint m.[W64.to_uint p + 24 + 7 - k] * exp 256 k) 0 8 =
            BIA.bigi predT (fun i => W8.to_uint m.[W64.to_uint p + 31 - i] * exp 256 i) 0 8.
  - by apply BIA.eq_big_int => i hi /=; smt().
  rewrite h0.
  rewrite h1.
  rewrite h2.
  rewrite h3.
  rewrite /load_be32.
  rewrite (BIA.big_cat_int 8 0 32) // (BIA.big_cat_int 16 8 32) // (BIA.big_cat_int 24 16 32) //; ring.
qed.

lemma store_be32_spec (m : global_mem_t) (p a0 a1 a2 a3 : W64.t) :
  let m1 =
    storeW64
      (storeW64
        (storeW64
          (storeW64 m (W64.to_uint p) (BSWAP_64 a3))
          (W64.to_uint p + 8) (BSWAP_64 a2))
        (W64.to_uint p + 16) (BSWAP_64 a1))
      (W64.to_uint p + 24) (BSWAP_64 a0) in
  load_be32 m1 p = val4 a0 a1 a2 a3 /\
  (forall j, !(W64.to_uint p <= j < W64.to_uint p + 32) => m1.[j] = m.[j]).
proof.
  move=> /=; split.
  - rewrite -load_be32_eq_bswap.
    have hw0 : loadW64
      (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) (BSWAP_64 a3))
        (W64.to_uint p + 8) (BSWAP_64 a2)) (W64.to_uint p + 16) (BSWAP_64 a1))
        (W64.to_uint p + 24) (BSWAP_64 a0)) (W64.to_uint p + 24) = BSWAP_64 a0
      by rewrite store_load64_eq.
    have hw1 : loadW64
      (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) (BSWAP_64 a3))
        (W64.to_uint p + 8) (BSWAP_64 a2)) (W64.to_uint p + 16) (BSWAP_64 a1))
        (W64.to_uint p + 24) (BSWAP_64 a0)) (W64.to_uint p + 16) = BSWAP_64 a1
      by rewrite store_load64_neq 1:/# store_load64_eq.
    have hw2 : loadW64
      (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) (BSWAP_64 a3))
        (W64.to_uint p + 8) (BSWAP_64 a2)) (W64.to_uint p + 16) (BSWAP_64 a1))
        (W64.to_uint p + 24) (BSWAP_64 a0)) (W64.to_uint p + 8) = BSWAP_64 a2
      by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
    have hw3 : loadW64
      (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) (BSWAP_64 a3))
        (W64.to_uint p + 8) (BSWAP_64 a2)) (W64.to_uint p + 16) (BSWAP_64 a1))
        (W64.to_uint p + 24) (BSWAP_64 a0)) (W64.to_uint p) = BSWAP_64 a3
      by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
    by rewrite hw0 hw1 hw2 hw3 !bswap64K.
  - by move=> j hj; rewrite !storeW64E !get_storesE !W8u8.size_to_list /=; smt().
qed.

(* ABI / Pointer / Table Validity Predicates *)
op valid_ptr_p256_inp (p : W64.t) : bool =
  0 < W64.to_uint p /\ W64.to_uint p + 168 <= W.

op valid_ptr_comp33 (p : W64.t) : bool =
  0 < W64.to_uint p /\ W64.to_uint p + 33 <= W.

op valid_ptr64_nz (p : W64.t) : bool =
  0 < W64.to_uint p /\ W64.to_uint p + 64 <= W.

op valid_ptr_p256_gtbl (p : W64.t) : bool =
  0 < W64.to_uint p /\ W64.to_uint p + 131072 <= W.

op valid_p256_pub_gtbl (m : global_mem_t) (base : W64.t) : bool =
  forall (idx : int), 0 <= idx < 2048 =>
    let p = base + W64.of_int (64 * idx) in
    let xm = load4_val m p in
    let ym = load4_val m (p + W64.of_int 32) in
    0 <= xm < P_256_val /\ 0 <= ym < P_256_val /\
    P256.ec_mul (2 * idx + 1) G_P256 = P256.ECAff (mont_to_fp xm) (mont_to_fp ym).

(* P-256 ECDSA & Decompression Top-Level Mathematical Specs *)
op P256_PMN_val : int = P_256_val - N_256_val.

lemma p256_pmn_eq :
  P256_PMN_val = 884452912994769582 + W * 4834901530490986875 /\ P256_PMN_val < W2.
proof.
  by rewrite /P256_PMN_val /P_256_val /N_256_val /W2 /W.
qed.

op p256_ecdsa_valid (z r s qx qy : int) : bool =
  1 <= r < N_256_val /\ 1 <= s < N_256_val /\
  0 <= qx < P_256_val /\ 0 <= qy < P_256_val /\
  P256.on_curve (P256.ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy)) /\
  exists s_inv rx ry,
    (s * s_inv) %% N_256_val = 1 /\
    P256.ec_add
      (P256.ec_mul ((z %% N_256_val) * s_inv) G_P256)
      (P256.ec_mul (r * s_inv) (P256.ECAff (P256.Fp.inzmod qx) (P256.Fp.inzmod qy))) = P256.ECAff rx ry /\
    P256.Fp.asint rx %% N_256_val = r.

lemma p256_ecdsa_sinv_unique (s s1 s2 : int) :
  (s * s1) %% N_256_val = 1 =>
  (s * s2) %% N_256_val = 1 =>
  s1 %% N_256_val = s2 %% N_256_val.
proof.
  move=> hs1 hs2.
  have hN1 : 1 %% N_256_val = 1 by rewrite modz_small; smt(N_256_gt1000).
  have hd1 : N_256_val %| (1 - s * s1) by rewrite -eqmodE hN1 hs1.
  have hd2 : N_256_val %| (1 - s * s2) by rewrite -eqmodE hN1 hs2.
  have hd : N_256_val %| (s1 - s2).
  - have -> : s1 - s2 = s1 * (1 - s * s2) - s2 * (1 - s * s1) by ring.
    by apply dvdzB; [apply dvdz_mull; exact hd2 | apply dvdz_mull; exact hd1].
  case/dvdzP: hd => q hq.
  have -> : s1 = s2 + q * N_256_val by smt().
  exact modzMDr.
qed.

lemma p256_ecdsa_x_eq_iff (r : int) (rx : P256.Fp.zmod) :
  1 <= r < N_256_val =>
  (P256.Fp.asint rx %% N_256_val = r <=>
   rx = P256.Fp.inzmod r \/ (r < P256_PMN_val /\ rx = P256.Fp.inzmod (r + N_256_val))).
proof.
  move=> [hr1 hrN].
  have hrg : 0 <= P256.Fp.asint rx < P_256_val by exact P256.Fp.rg_asint.
  have h2N : P_256_val < 2 * N_256_val by exact P_256_lt_2N.
  split.
  - move=> hmod.
    case: (P256.Fp.asint rx < N_256_val) => hlt.
    + left; apply P256.Fp.asint_inj; rewrite P256.Fp.inzmodK; smt(modz_small).
    + right; split; first by rewrite /P256_PMN_val; smt().
      apply P256.Fp.asint_inj; rewrite P256.Fp.inzmodK; smt(modz_small).
  - move=> [-> | [hrp ->]].
    + by rewrite P256.Fp.inzmodK; smt(modz_small).
    + have h_sm : (r + N_256_val) %% P_256_val = r + N_256_val
        by move: hrp; rewrite /P256_PMN_val => hrp'; rewrite modz_small; smt().
      rewrite P256.Fp.inzmodK h_sm (_ : r + N_256_val = r + 1 * N_256_val) 1:/#.
      by rewrite modzMDr modz_small; smt().
qed.

op p256_decompress_has_point (x : int) : bool =
  0 <= x < P_256_val /\ exists y, P256.on_curve (P256.ECAff (P256.Fp.inzmod x) y).

lemma p256_decompress_qr_iff (x0 : int) :
  0 <= x0 < P_256_val =>
  (p256_decompress_has_point x0 <=>
   exists y, (y * y) %% P_256_val = (x0 * x0 * x0 - 3 * x0 + B_P256_val) %% P_256_val).
proof.
  move=> [hx0 hxP].
  rewrite /p256_decompress_has_point.
  have hx : x0 %% P_256_val = x0 by rewrite modz_small //; smt().
  have hf3 : P256.f3 = P256.Fp.inzmod 3 by exact P256.f3_eq.
  split => [[_ [y hy]] | [y hy]].
  - exists (P256.Fp.asint y).
    move: hy; rewrite P256_on_curve_iff hf3 P256_b_eq -!P256.Fp.inzmodM -P256.Fp.inzmodB -P256.Fp.inzmodD.
    move=> /(congr1 P256.Fp.asint).
    rewrite P256.Fp.mulE !P256.Fp.inzmodK; smt().
  - split; first by smt().
    exists (P256.Fp.inzmod y).
    rewrite P256_on_curve_iff hf3 P256_b_eq -!P256.Fp.inzmodM -P256.Fp.inzmodB -P256.Fp.inzmodD.
    by apply P256.Fp.asint_inj; rewrite !P256.Fp.inzmodK; smt().
qed.

end section P256Wire.

(* ============================================================================ *)
(* 3. Jacobian (a = -3) & Co-Z (ZADDU) Algebraic Proofs over P256.Fp            *)
(* ============================================================================ *)

section P256JacCoZ.

import P256 P256.Fp P256.Fp.ZModpField.

op jac_to_pt (X Y Z : P256.Fp.zmod) : P256.pt =
  if Z = P256.Fp.zero then ECInf else ECAff (X / (Z * Z)) (Y / (Z * Z * Z)).

op valid_jac (X Y Z : P256.Fp.zmod) : bool =
  Z = P256.Fp.zero \/ P256.on_curve (jac_to_pt X Y Z).

local lemma fp_inv_neq0 (x : P256.Fp.zmod) : x <> P256.Fp.zero => inv x <> P256.Fp.zero by
  move=> hx; smt(mulfV oner_neq0 mulr0).

local lemma fp_frac_eq (a b c d : P256.Fp.zmod) :
  b <> P256.Fp.zero => d <> P256.Fp.zero =>
  a * d = c * b => a / b = c / d.
proof.
  move=> hb hd heq.
  apply (mulfI b hb); apply (mulfI d hd).
  have -> : d * (b * (a / b)) = a * (b * inv b) * d by ring.
  have -> : d * (b * (c / d)) = c * (d * inv d) * b by ring.
  by rewrite (mulfV b hb) (mulfV d hd) !mulr1 heq.
qed.

local lemma jac_to_pt_nz (X Y Z : P256.Fp.zmod) :
  Z <> P256.Fp.zero => jac_to_pt X Y Z = ECAff (X / (Z * Z)) (Y / (Z * Z * Z)).
proof. by move=> hZ; rewrite /jac_to_pt; smt(). qed.

lemma p256_jac_rescale (X Y Z s : P256.Fp.zmod) :
  s <> P256.Fp.zero =>
  jac_to_pt (X * (s * s)) (Y * (s * s * s)) (Z * s) = jac_to_pt X Y Z.
proof.
  move=> hs.
  case: (Z = P256.Fp.zero) => hZ.
  - by rewrite /jac_to_pt; subst Z; rewrite mul0r.
  - have hzs : Z * s <> P256.Fp.zero by exact (mulf_neq0 Z s hZ hs).
    rewrite (jac_to_pt_nz _ _ (Z * s) hzs) (jac_to_pt_nz X Y Z hZ).
    have h1 : (Z * s) * (Z * s) <> P256.Fp.zero by exact (mulf_neq0 _ _ hzs hzs).
    have h2 : Z * Z <> P256.Fp.zero by exact (mulf_neq0 Z Z hZ hZ).
    have h3 : (Z * s) * (Z * s) * (Z * s) <> P256.Fp.zero by exact (mulf_neq0 _ _ h1 hzs).
    have h4 : Z * Z * Z <> P256.Fp.zero by exact (mulf_neq0 _ _ h2 hZ).
    have -> : (X * (s * s)) / ((Z * s) * (Z * s)) = X / (Z * Z) by apply (fp_frac_eq _ _ _ _ h1 h2); ring.
    have -> : (Y * (s * s * s)) / ((Z * s) * (Z * s) * (Z * s)) = Y / (Z * Z * Z) by apply (fp_frac_eq _ _ _ _ h3 h4); ring.
    done.
qed.

(* dbl-2001-b for a = -3 matching p256_jac_dbl_pub *)
lemma p256_jac_dbl_alg (X Y Z : P256.Fp.zmod) :
  Z <> P256.Fp.zero =>
  P256.on_curve (jac_to_pt X Y Z) =>
  let jd = Z * Z in
  let jg = Y * Y in
  let jb = X * jg in
  let ja = P256.f3 * (X - jd) * (X + jd) in
  let b4 = P256.Fp.inzmod 4 * jb in
  let b8 = P256.Fp.inzmod 8 * jb in
  let Z3 = (Y + Z) * (Y + Z) - jg - jd in
  let X3 = ja * ja - b8 in
  let Y3 = ja * (b4 - X3) - P256.Fp.inzmod 8 * (jg * jg) in
  Z3 <> P256.Fp.zero /\ valid_jac X3 Y3 Z3 /\ jac_to_pt X3 Y3 Z3 = P256.ec_dbl (jac_to_pt X Y Z).
proof.
  move=> hZ hon /=.
  pose z2 := Z * Z; pose z3e := Z * Z * Z.
  have hz2 : z2 <> P256.Fp.zero by exact (mulf_neq0 Z Z hZ hZ).
  have hz3 : z3e <> P256.Fp.zero by exact (mulf_neq0 _ _ hz2 hZ).
  pose x := X / z2; pose y := Y / z3e.
  have hP : jac_to_pt X Y Z = ECAff x y by rewrite (jac_to_pt_nz X Y Z hZ).
  have hon' : P256.on_curve (ECAff x y) by rewrite -hP.
  have hy_nz : y <> P256.Fp.zero by exact (P256.aff_y_neq0 x y hon').
  have hY_nz : Y <> P256.Fp.zero.
  - case: (Y = P256.Fp.zero) => // h0; move: hy_nz; by rewrite /y h0 mul0r.
  pose jd := Z * Z.
  pose jg := Y * Y.
  pose jb := X * jg.
  pose ja := P256.f3 * (X - jd) * (X + jd).
  pose b4 := P256.Fp.inzmod 4 * jb.
  pose b8 := P256.Fp.inzmod 8 * jb.
  pose Z3 := (Y + Z) * (Y + Z) - jg - jd.
  pose X3 := ja * ja - b8.
  pose Y3 := ja * (b4 - X3) - P256.Fp.inzmod 8 * (jg * jg).
  have h2_11 : P256.f2 = P256.Fp.one + P256.Fp.one by done.
  have hZ3_eq : Z3 = P256.f2 * Y * Z.
  - by rewrite /Z3 /jg /jd h2_11; ring.
  have hZ3_nz : Z3 <> P256.Fp.zero
    by rewrite hZ3_eq; exact (mulf_neq0 _ _ (mulf_neq0 _ _ P256.f2_neq0 hY_nz) hZ).
  have hlam : P256.line_slope x y x y = ja / Z3.
  - rewrite /P256.line_slope /= P256_a_eq_m3.
    have hden : P256.f2 * y <> P256.Fp.zero by exact (mulf_neq0 _ _ P256.f2_neq0 hy_nz).
    apply (fp_frac_eq _ _ _ _ hden hZ3_nz).
    have hl : (P256.f3 * x * x + -P256.f3) * Z3 = P256.f3 * (X * X - Z * Z * Z * Z) * (P256.f2 * Y * Z) * (inv z2 * inv z2).
    + rewrite /x hZ3_eq.
      have -> : -P256.f3 = -P256.f3 * (z2 * inv z2) * (z2 * inv z2) by rewrite (mulfV z2 hz2) !mulr1.
      rewrite /z2; ring.
    have hr : ja * (P256.f2 * y) = (ja * (P256.f2 * Y * inv z3e)) * (z2 * inv z2) * (z2 * inv z2).
    + rewrite /y (mulfV z2 hz2) !mulr1; ring.
    rewrite hl hr; apply (mulfI z3e hz3).
    have -> : z3e * (P256.f3 * (X * X - Z * Z * Z * Z) * (P256.f2 * Y * Z) * (inv z2 * inv z2)) =
              P256.f3 * (X * X - Z * Z * Z * Z) * (P256.f2 * Y) * (Z * z3e) * (inv z2 * inv z2) by ring.
    have -> : z3e * (ja * (P256.f2 * Y * inv z3e) * (z2 * inv z2) * (z2 * inv z2)) =
              ja * (P256.f2 * Y) * (z3e * inv z3e) * (z2 * inv z2) * (z2 * inv z2) by ring.
    rewrite (mulfV z3e hz3) !mulr1 (mulfV z2 hz2) !mulr1.
    have -> : Z * z3e = z2 * z2 by rewrite /z3e /z2; ring.
    have -> : P256.f3 * (X * X - Z * Z * Z * Z) * (P256.f2 * Y) * (z2 * z2) * (inv z2 * inv z2) =
              P256.f3 * (X * X - Z * Z * Z * Z) * (P256.f2 * Y) * (z2 * inv z2) * (z2 * inv z2) by ring.
    rewrite (mulfV z2 hz2) !mulr1 /ja /jd; ring.
  have hnodbl : y <> -y.
  - case: (y = -y) => [heqn | //].
    have h2y0 : P256.f2 * y = P256.Fp.zero.
    + rewrite h2_11; have -> : (P256.Fp.one + P256.Fp.one) * y = y + y by ring.
      by rewrite {2}heqn addrN.
    have hy0 : y = P256.Fp.zero by move: h2y0; rewrite mulf_eq0 P256.f2_neq0.
    smt().
  have hZ3_2 : Z3 * Z3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hZ3_nz hZ3_nz).
  have hZ3_3 : Z3 * Z3 * Z3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hZ3_2 hZ3_nz).
  have hX3 : X3 / (Z3 * Z3) = (ja / Z3) * (ja / Z3) - x - x.
  - apply (mulfI _ hZ3_2).
    have -> : (Z3 * Z3) * (X3 / (Z3 * Z3)) = ((Z3 * Z3) * inv (Z3 * Z3)) * X3 by ring.
    rewrite (mulfV _ hZ3_2) mul1r.
    have -> : (Z3 * Z3) * ((ja / Z3) * (ja / Z3) - x - x) =
              (ja * ja) * (Z3 * inv Z3) * (Z3 * inv Z3) -
              (P256.Fp.inzmod 8 * jb) * (z2 * inv z2).
    + rewrite hZ3_eq /x /z2 p256_8_eq /jb /jg h2_11; ring.
    by rewrite (mulfV Z3 hZ3_nz) (mulfV z2 hz2) !mulr1 /X3 /b8.
  have hY3 : Y3 / (Z3 * Z3 * Z3) = (ja / Z3) * (x - ((ja / Z3) * (ja / Z3) - x - x)) - y.
  - rewrite -hX3; apply (mulfI _ hZ3_3).
    have -> : (Z3 * Z3 * Z3) * (Y3 / (Z3 * Z3 * Z3)) = ((Z3 * Z3 * Z3) * inv (Z3 * Z3 * Z3)) * Y3 by ring.
    rewrite (mulfV _ hZ3_3) mul1r.
    have -> : (Z3 * Z3 * Z3) * ((ja / Z3) * (x - X3 / (Z3 * Z3)) - y) =
              ja * (Z3 * inv Z3) * (b4 * (z2 * inv z2) - X3 * ((Z3 * Z3) * inv (Z3 * Z3))) -
              (P256.Fp.inzmod 8 * (jg * jg)) * (z3e * inv z3e).
    + rewrite hZ3_eq /x /y /z2 /z3e /b4 /jb /jg p256_4_eq p256_8_eq h2_11; ring.
    by rewrite (mulfV Z3 hZ3_nz) (mulfV z2 hz2) (mulfV _ hZ3_2) (mulfV z3e hz3) !mulr1 /Y3.
  have hdbl : jac_to_pt X3 Y3 Z3 = P256.ec_dbl (jac_to_pt X Y Z).
  - by rewrite hP (jac_to_pt_nz X3 Y3 Z3 hZ3_nz) /P256.ec_dbl /= ifF 1:/# /= hlam /= hX3 hY3.
  split; [exact hZ3_nz | split; [right; rewrite hdbl; exact (P256.ec_dbl_on_curve _ hon) | exact hdbl]].
qed.

(* madd-2007-bl for Jacobian + Affine matching p256_jac_madd_pub *)
lemma p256_jac_madd_alg (X1 Y1 Z1 qx qy : P256.Fp.zmod) :
  Z1 <> P256.Fp.zero =>
  P256.on_curve (jac_to_pt X1 Y1 Z1) =>
  P256.on_curve (ECAff qx qy) =>
  let z1z1 = Z1 * Z1 in
  let u2 = qx * z1z1 in
  let s2 = qy * Z1 * z1z1 in
  let h = u2 - X1 in
  let rr = s2 - Y1 in
  (h = P256.Fp.zero /\ rr = P256.Fp.zero =>
    P256.ec_add (jac_to_pt X1 Y1 Z1) (ECAff qx qy) = P256.ec_dbl (jac_to_pt X1 Y1 Z1)) /\
  (h = P256.Fp.zero /\ rr <> P256.Fp.zero =>
    P256.ec_add (jac_to_pt X1 Y1 Z1) (ECAff qx qy) = ECInf) /\
  (h <> P256.Fp.zero =>
    let hh = h * h in
    let si = P256.Fp.inzmod 4 * hh in
    let sj = h * si in
    let sr = P256.f2 * rr in
    let sv = X1 * si in
    let X3 = sr * sr - sj - P256.f2 * sv in
    let Y3 = sr * (sv - X3) - P256.f2 * (Y1 * sj) in
    let Z3 = (Z1 + h) * (Z1 + h) - z1z1 - hh in
    Z3 <> P256.Fp.zero /\ valid_jac X3 Y3 Z3 /\
    jac_to_pt X3 Y3 Z3 = P256.ec_add (jac_to_pt X1 Y1 Z1) (ECAff qx qy)).
proof.
  move=> hZ1 honP honQ /=.
  pose z1z1 := Z1 * Z1; pose z1_3 := Z1 * Z1 * Z1.
  have hz2 : z1z1 <> P256.Fp.zero by exact (mulf_neq0 Z1 Z1 hZ1 hZ1).
  have hz3 : z1_3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hz2 hZ1).
  pose x1 := X1 / z1z1; pose y1 := Y1 / z1_3.
  have hP : jac_to_pt X1 Y1 Z1 = ECAff x1 y1 by rewrite (jac_to_pt_nz X1 Y1 Z1 hZ1).
  pose u2 := qx * z1z1; pose s2 := qy * Z1 * z1z1.
  pose h := u2 - X1; pose rr := s2 - Y1.
  have hdx : qx - x1 = h / z1z1.
  - rewrite /x1 /h /u2; apply (mulfI _ hz2).
    have -> : z1z1 * (qx - X1 / z1z1) = qx * z1z1 - X1 * (z1z1 * inv z1z1) by ring.
    have -> : z1z1 * ((qx * z1z1 - X1) / z1z1) = (qx * z1z1 - X1) * (z1z1 * inv z1z1) by ring.
    by rewrite (mulfV z1z1 hz2) !mulr1.
  have hdy : qy - y1 = rr / z1_3.
  - rewrite /y1 /rr /s2; apply (mulfI _ hz3).
    have -> : z1_3 * (qy - Y1 / z1_3) = qy * z1_3 - Y1 * (z1_3 * inv z1_3) by ring.
    have -> : z1_3 * ((qy * Z1 * z1z1 - Y1) / z1_3) = (qy * Z1 * z1z1 - Y1) * (z1_3 * inv z1_3) by ring.
    by rewrite (mulfV z1_3 hz3) !mulr1 /z1_3 /z1z1; ring.
  split.
  - move=> [hh0 hrr0].
    have hqx : qx = x1 by rewrite -subr_eq0 hdx hh0 mul0r.
    have hqy : qy = y1 by rewrite -subr_eq0 hdy hrr0 mul0r.
    by rewrite hP hqx hqy /P256.ec_dbl.
  split.
  - move=> [hh0 hrrnz].
    have hqx : qx = x1 by rewrite -subr_eq0 hdx hh0 mul0r.
    have hqy : qy <> y1.
    + case: (qy = y1) => // heq.
      have h0 : rr / z1_3 = P256.Fp.zero by rewrite -hdy heq subrr.
      by move: h0; rewrite mulf_eq0 (fp_inv_neq0 z1_3 hz3) hrrnz.
    have hon1 : P256.on_curve (ECAff x1 y1) by rewrite -hP.
    have hy2 : (qy - y1) * (qy + y1) = P256.Fp.zero.
    + have -> : (qy - y1) * (qy + y1) = qy * qy - y1 * y1 by ring.
      move: hon1 honQ; rewrite !P256_on_curve_iff hqx => -> ->; ring.
    have hyopp : y1 = -qy.
    + have hnz' : qy - y1 <> P256.Fp.zero by rewrite subr_eq0; exact hqy.
      have hsum : qy + y1 = P256.Fp.zero by apply (mulfI (qy - y1) hnz'); rewrite mulr0; exact hy2.
      have -> : y1 = (qy + y1) - qy by ring.
      by rewrite hsum; ring.
    by rewrite hP /= ifT 1:/#.
  move=> hnz /=.
  have h2_11 : P256.f2 = P256.Fp.one + P256.Fp.one by done.
  pose hh := h * h; pose si := P256.Fp.inzmod 4 * hh; pose sj := h * si;
  pose sr := P256.f2 * rr; pose sv := X1 * si;
  pose X3 := sr * sr - sj - P256.f2 * sv;
  pose Y3 := sr * (sv - X3) - P256.f2 * (Y1 * sj);
  pose Z3 := (Z1 + h) * (Z1 + h) - z1z1 - hh.
  have hZ3_eq : Z3 = P256.f2 * Z1 * h by rewrite /Z3 /z1z1 /hh h2_11; ring.
  have hZ3_nz : Z3 <> P256.Fp.zero
    by rewrite hZ3_eq; exact (mulf_neq0 _ _ (mulf_neq0 _ _ P256.f2_neq0 hZ1) hnz).
  have hqx_neq : x1 <> qx.
  - case: (x1 = qx) => // heq; move: hdx; rewrite heq subrr => h0.
    have h0' : h = h / z1z1 * z1z1.
    + have -> : h / z1z1 * z1z1 = h * (z1z1 * inv z1z1) by ring.
      by rewrite (mulfV z1z1 hz2) mulr1.
    by move: h0'; rewrite -h0 mul0r; smt().
  have hlam : P256.line_slope x1 y1 qx qy = sr / Z3.
  - rewrite /P256.line_slope ifF 1:/# hdy hdx.
    have hhd : h / z1z1 <> P256.Fp.zero by exact (mulf_neq0 _ _ hnz (fp_inv_neq0 z1z1 hz2)).
    apply (fp_frac_eq _ _ _ _ hhd hZ3_nz).
    apply (mulfI z1_3 hz3).
    have -> : z1_3 * (rr / z1_3 * Z3) = rr * Z3 * (z1_3 * inv z1_3) by ring.
    have -> : z1_3 * (sr * (h / z1z1)) = sr * h * Z1 * (z1z1 * inv z1z1) by rewrite /z1_3 /z1z1; ring.
    by rewrite (mulfV z1_3 hz3) (mulfV z1z1 hz2) !mulr1 hZ3_eq /sr; ring.
  have hZ3_2 : Z3 * Z3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hZ3_nz hZ3_nz).
  have hZ3_3 : Z3 * Z3 * Z3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hZ3_2 hZ3_nz).
  have hqx_eq : qx = (X1 + h) / z1z1.
  - rewrite /h /u2; apply (mulfI z1z1 hz2).
    have -> : z1z1 * ((X1 + (qx * z1z1 - X1)) / z1z1) = (qx * z1z1) * (z1z1 * inv z1z1) by ring.
    by rewrite (mulfV z1z1 hz2) mulr1; ring.
  have hX3 : X3 / (Z3 * Z3) = (sr / Z3) * (sr / Z3) - x1 - qx.
  - apply (mulfI _ hZ3_2).
    have -> : (Z3 * Z3) * (X3 / (Z3 * Z3)) = X3 * ((Z3 * Z3) * inv (Z3 * Z3)) by ring.
    rewrite (mulfV _ hZ3_2) mulr1 hqx_eq /x1.
    have -> : (Z3 * Z3) * (sr / Z3 * (sr / Z3) - X1 / z1z1 - (X1 + h) / z1z1) =
              (sr * sr) * (Z3 * inv Z3) * (Z3 * inv Z3) - (sj + P256.f2 * sv) * (z1z1 * inv z1z1).
    + rewrite hZ3_eq /sj /sv /si /hh /z1z1 p256_4_eq h2_11; ring.
    by rewrite (mulfV Z3 hZ3_nz) (mulfV z1z1 hz2) !mulr1 /X3; ring.
  have hY3 : Y3 / (Z3 * Z3 * Z3) = (sr / Z3) * (x1 - ((sr / Z3) * (sr / Z3) - x1 - qx)) - y1.
  - rewrite -hX3; apply (mulfI _ hZ3_3).
    have -> : (Z3 * Z3 * Z3) * (Y3 / (Z3 * Z3 * Z3)) = Y3 * ((Z3 * Z3 * Z3) * inv (Z3 * Z3 * Z3)) by ring.
    rewrite (mulfV _ hZ3_3) mulr1 /x1 /y1.
    have -> : (Z3 * Z3 * Z3) * (sr / Z3 * (X1 / z1z1 - X3 / (Z3 * Z3)) - Y1 / z1_3) =
              sr * (Z3 * inv Z3) * (sv * (z1z1 * inv z1z1) - X3 * ((Z3 * Z3) * inv (Z3 * Z3))) -
              P256.f2 * (Y1 * sj) * (z1_3 * inv z1_3).
    + rewrite hZ3_eq /sv /sj /si /hh /z1_3 /z1z1 p256_4_eq h2_11; ring.
    by rewrite (mulfV Z3 hZ3_nz) (mulfV z1z1 hz2) (mulfV _ hZ3_2) (mulfV z1_3 hz3) !mulr1 /Y3; ring.
  have hadd : jac_to_pt X3 Y3 Z3 = P256.ec_add (jac_to_pt X1 Y1 Z1) (ECAff qx qy).
  - rewrite hP (jac_to_pt_nz _ _ Z3 hZ3_nz) /= ifF 1:/#.
    by rewrite hlam /= hX3 hY3.
  split; [exact hZ3_nz | split; [right; rewrite hadd; exact (P256.ec_add_on_curve _ _ honP honQ) | exact hadd]].
qed.

(* Co-Z initialization from affine Q matching p256_q_coz_fwd lines 1050-1080 *)
lemma p256_coz_init_alg (qx qy : P256.Fp.zmod) :
  P256.on_curve (ECAff qx qy) =>
  let jg = qy * qy in
  let jb = qx * jg in
  let x2 = qx * qx in
  let ja = P256.f3 * (x2 - P256.Fp.one) in
  let zd = P256.f2 * qy in
  let b4 = P256.Fp.inzmod 4 * jb in
  let b8 = P256.Fp.inzmod 8 * jb in
  let xd = ja * ja - b8 in
  let g2 = P256.Fp.inzmod 8 * (jg * jg) in
  let yd = ja * (b4 - xd) - g2 in
  let zd2 = zd * zd in
  let zd3 = zd2 * zd in
  let xp = qx * zd2 in
  let yp = qy * zd3 in
  zd <> P256.Fp.zero /\
  jac_to_pt xp yp zd = ECAff qx qy /\
  jac_to_pt xd yd zd = P256.ec_dbl (ECAff qx qy) /\
  valid_jac xp yp zd /\ valid_jac xd yd zd.
proof.
  move=> hon /=.
  have h1 : P256.Fp.one <> P256.Fp.zero by exact oner_neq0.
  have hQ : jac_to_pt qx qy P256.Fp.one = ECAff qx qy
    by rewrite (jac_to_pt_nz qx qy P256.Fp.one h1) !mul1r !divr1.
  have hon1 : P256.on_curve (jac_to_pt qx qy P256.Fp.one) by rewrite hQ.
  have [hz3 [hv3 hdbl]] := p256_jac_dbl_alg qx qy P256.Fp.one h1 hon1.
  have hz_eq : (qy + P256.Fp.one) * (qy + P256.Fp.one) - qy * qy - P256.Fp.one * P256.Fp.one = P256.f2 * qy
    by rewrite /P256.f2; ring.
  have ha_eq : P256.f3 * (qx - P256.Fp.one * P256.Fp.one) * (qx + P256.Fp.one * P256.Fp.one) = P256.f3 * (qx * qx - P256.Fp.one) by ring.
  move: hz3 hv3 hdbl; rewrite /= hz_eq ha_eq hQ => hz_nz hv hdbl'.
  have hres : jac_to_pt (qx * ((P256.f2 * qy) * (P256.f2 * qy))) (qy * ((P256.f2 * qy) * (P256.f2 * qy) * (P256.f2 * qy))) (P256.f2 * qy) = ECAff qx qy.
  - have := p256_jac_rescale qx qy P256.Fp.one (P256.f2 * qy) hz_nz.
    by rewrite mul1r hQ.
  split; [exact hz_nz | split; [exact hres | split; [exact hdbl' |]]].
  by split; [right; rewrite hres | right; rewrite hdbl'; exact (P256.ec_dbl_on_curve _ hon)].
qed.

(* Co-Z ZADDU step matching p256_q_coz_fwd lines 1085-1125 *)
lemma p256_coz_zaddu_alg (xp yp xd yd z : P256.Fp.zmod) :
  z <> P256.Fp.zero =>
  P256.on_curve (jac_to_pt xp yp z) =>
  P256.on_curve (jac_to_pt xd yd z) =>
  xp <> xd =>
  let h = xp - xd in
  let sr = yp - yd in
  let hh = h * h in
  let ud = xd * hh in
  let up = xp * hh in
  let hhh = up - ud in
  let sd = yd * hhh in
  let xn = sr * sr - (ud + up) in
  let yn = sr * (ud - xn) - sd in
  h <> P256.Fp.zero /\
  z * h <> P256.Fp.zero /\
  jac_to_pt ud sd (z * h) = jac_to_pt xd yd z /\
  jac_to_pt xn yn (z * h) = P256.ec_add (jac_to_pt xd yd z) (jac_to_pt xp yp z).
proof.
  move=> hz honP honD hneq /=.
  pose h := xp - xd.
  have hnz : h <> P256.Fp.zero by rewrite /h subr_eq0.
  have hzh : z * h <> P256.Fp.zero by exact (mulf_neq0 z h hz hnz).
  have hhh_eq : xp * (h * h) - xd * (h * h) = h * (h * h) by rewrite /h; ring.
  split; [exact hnz | split; [exact hzh |]].
  split.
  - rewrite -/h hhh_eq.
    have -> : yd * (h * (h * h)) = yd * (h * h * h) by ring.
    exact (p256_jac_rescale xd yd z h hnz).
  - pose z2 := z * z; pose z3 := z * z * z.
    have hz2 : z2 <> P256.Fp.zero by exact (mulf_neq0 z z hz hz).
    have hz3 : z3 <> P256.Fp.zero by exact (mulf_neq0 _ _ hz2 hz).
    pose px := xp / z2; pose py := yp / z3.
    pose dx := xd / z2; pose dy := yd / z3.
    have hP : jac_to_pt xp yp z = ECAff px py by rewrite (jac_to_pt_nz xp yp z hz).
    have hD : jac_to_pt xd yd z = ECAff dx dy by rewrite (jac_to_pt_nz xd yd z hz).
    have hdx_neq : dx <> px.
    + case: (dx = px) => // heq.
      have hxe : xp = xd.
      * have : xp / z2 * z2 = xd / z2 * z2 by rewrite -/px -/dx heq.
        have hre : forall u, u / z2 * z2 = u * (z2 * inv z2) by move=> u; ring.
        by rewrite !hre (mulfV z2 hz2) !mulr1.
      by smt().
    have hzh2 : (z * h) * (z * h) <> P256.Fp.zero by exact (mulf_neq0 _ _ hzh hzh).
    have hzh3 : (z * h) * (z * h) * (z * h) <> P256.Fp.zero by exact (mulf_neq0 _ _ hzh2 hzh).
    pose sr := yp - yd.
    have hlam : P256.line_slope dx dy px py = sr / (z * h).
    + rewrite /P256.line_slope ifF 1:/# /dy /py /dx /px /sr /h.
      have hden : px - dx <> P256.Fp.zero by rewrite subr_eq0; smt().
      apply (fp_frac_eq _ _ _ _ hden hzh).
      apply (mulfI z3 hz3); apply (mulfI z2 hz2).
      have -> : z2 * (z3 * ((yp / z3 - yd / z3) * (z * (xp - xd)))) =
                (yp * (z3 * inv z3) - yd * (z3 * inv z3)) * z2 * z * (xp - xd) by ring.
      have -> : z2 * (z3 * ((yp - yd) * (xp / z2 - xd / z2))) =
                (yp - yd) * (xp * (z2 * inv z2) - xd * (z2 * inv z2)) * z3 by ring.
      by rewrite (mulfV z3 hz3) (mulfV z2 hz2) !mulr1 /z3 /z2; ring.
    pose ud := xd * (h * h); pose up := xp * (h * h); pose sd := yd * (up - ud);
    pose xn := sr * sr - (ud + up); pose yn := sr * (ud - xn) - sd.
    have hxn : xn / ((z * h) * (z * h)) = (sr / (z * h)) * (sr / (z * h)) - dx - px.
    + apply (mulfI _ hzh2).
      have -> : (z * h * (z * h)) * (xn / (z * h * (z * h))) = xn * ((z * h * (z * h)) * inv (z * h * (z * h))) by ring.
      rewrite (mulfV _ hzh2) mulr1 /dx /px.
      have -> : (z * h * (z * h)) * ((sr / (z * h)) * (sr / (z * h)) - xd / z2 - xp / z2) =
                sr * sr * ((z * h) * inv (z * h)) * ((z * h) * inv (z * h)) - (ud + up) * (z2 * inv z2)
        by rewrite /ud /up /z2; ring.
      by rewrite (mulfV _ hzh) (mulfV z2 hz2) !mulr1 /xn.
    have hyn : yn / ((z * h) * (z * h) * (z * h)) = (sr / (z * h)) * (dx - ((sr / (z * h)) * (sr / (z * h)) - dx - px)) - dy.
    + rewrite -hxn; apply (mulfI _ hzh3).
      have -> : (z * h * (z * h) * (z * h)) * (yn / (z * h * (z * h) * (z * h))) =
                yn * ((z * h * (z * h) * (z * h)) * inv (z * h * (z * h) * (z * h))) by ring.
      rewrite (mulfV _ hzh3) mulr1 /dx /dy.
      have -> : (z * h * (z * h) * (z * h)) * ((sr / (z * h)) * (xd / z2 - xn / (z * h * (z * h))) - yd / z3) =
                sr * ((z * h) * inv (z * h)) * (ud * (z2 * inv z2) - xn * ((z * h * (z * h)) * inv (z * h * (z * h)))) -
                sd * (z3 * inv z3).
      * have hsd_eq : sd = yd * (h * (h * h)) by rewrite /sd /up /ud /h; ring.
        by rewrite hsd_eq /ud /z3 /z2; ring.
      by rewrite (mulfV _ hzh) (mulfV z2 hz2) (mulfV _ hzh2) (mulfV z3 hz3) !mulr1 /yn.
    by rewrite hP hD /= ifF 1:/# hlam /= -/h -/sr (jac_to_pt_nz _ _ (z * h) hzh) /= -/ud -/up -/sd -/xn -/yn hxn hyn.
qed.

end section P256JacCoZ.

(* ============================================================================ *)
(* 4. Public wNAF Representation over Array257 & Straus-Shamir Horner Step      *)
(* ============================================================================ *)

section P256Wnaf.

op wnaf_slice (w : W16.t Array257.t) (lo n : int) : int =
  BIA.bigi predT (fun j => W16.to_sint w.[lo + j] * exp 2 j) 0 n.

lemma wnaf_slice0 (w : W16.t Array257.t) (lo n : int) :
  n <= 0 => wnaf_slice w lo n = 0.
proof. by move=> hn; rewrite /wnaf_slice BIA.big_geq. qed.

lemma wnaf_slice_rcons (w : W16.t Array257.t) (lo n : int) :
  0 <= n =>
  wnaf_slice w lo (n + 1) = wnaf_slice w lo n + W16.to_sint w.[lo + n] * exp 2 n.
proof. by move=> hn; rewrite /wnaf_slice BIA.big_int_recr. qed.

lemma wnaf_slice_cons (w : W16.t Array257.t) (lo n : int) :
  0 <= n =>
  wnaf_slice w lo (n + 1) = W16.to_sint w.[lo] + 2 * wnaf_slice w (lo + 1) n.
proof.
  move=> hn; elim/intind: n hn => [|i hi ih].
  - by rewrite wnaf_slice_rcons // !wnaf_slice0 // addr0 expr0 /=; ring.
  - rewrite wnaf_slice_rcons 1:/# ih wnaf_slice_rcons // (_ : lo + 1 + i = lo + (i + 1)) 1:/# exprS //; ring.
qed.

lemma wnaf_slice_eq (w1 w2 : W16.t Array257.t) (lo n : int) :
  (forall j, lo <= j < lo + n => w1.[j] = w2.[j]) =>
  wnaf_slice w1 lo n = wnaf_slice w2 lo n.
proof.
  move=> heq; rewrite /wnaf_slice; apply BIA.eq_big_int => j hj /=.
  by rewrite heq 1:/#.
qed.

lemma w16_to_sint0 : W16.to_sint W16.zero = 0.
proof.
  by rewrite W16.to_sintE W16.to_uint0 /W16.smod /=.
qed.

lemma wnaf_slice_pad0_aux (w : W16.t Array257.t) (lo m k : int) :
  0 <= m => 0 <= k =>
  (forall j, lo + m <= j < lo + (m + k) => w.[j] = W16.zero) =>
  wnaf_slice w lo (m + k) = wnaf_slice w lo m.
proof.
  move=> hm hk; elim/intind: k hk => [|i hi ih] hz.
  - by rewrite addr0.
  - rewrite addrA wnaf_slice_rcons 1:/# hz 1:/# w16_to_sint0 /= ih // => j hj; apply hz; smt().
qed.

lemma wnaf_slice_pad0 (w : W16.t Array257.t) (lo m n : int) :
  0 <= m <= n =>
  (forall j, lo + m <= j < lo + n => w.[j] = W16.zero) =>
  wnaf_slice w lo n = wnaf_slice w lo m.
proof.
  move=> [hm hmn] hz.
  have -> : n = m + (n - m) by ring.
  by apply (wnaf_slice_pad0_aux w lo m (n - m)) => //; [smt() | move=> j hj; apply hz; smt()].
qed.

lemma wnaf_slice_drop0 (w : W16.t Array257.t) (d a n : int) :
  0 <= d => d <= n =>
  (forall j, a <= j < a + d => w.[j] = W16.zero) =>
  exp 2 d * wnaf_slice w (a + d) (n - d) = wnaf_slice w a n.
proof.
  move=> hd0; elim/intind: d hd0 a n => [a n _ _ | i hi ih a n hin hz].
  - by rewrite expr0 /=; smt().
  - have -> : wnaf_slice w a n = 2 * wnaf_slice w (a + 1) (n - 1).
    + have hn1 : n = (n - 1) + 1 by ring.
      rewrite {1}hn1 wnaf_slice_cons 1:/# (hz a _) 1:/# w16_to_sint0 /=.
      done.
    have <- : exp 2 i * wnaf_slice w (a + 1 + i) (n - 1 - i) = wnaf_slice w (a + 1) (n - 1)
      by apply ih; [smt() | move=> j hj; apply hz; smt()].
    have -> : a + 1 + i = a + (i + 1) by ring.
    have -> : n - 1 - i = n - (i + 1) by ring.
    rewrite exprS 1:hi; ring.
qed.

lemma wnaf_slice_zero_skip (w : W16.t Array257.t) (lo hi max_len : int) :
  0 <= lo < hi <= max_len =>
  (forall j, lo < j < hi => w.[j] = W16.zero) =>
  exp 2 (hi - lo) * wnaf_slice w hi (max_len - hi) =
  2 * wnaf_slice w (lo + 1) (max_len - (lo + 1)).
proof.
  move=> hord hz.
  have hd : 0 <= hi - lo - 1 by smt().
  have hle : hi - lo - 1 <= max_len - (lo + 1) by smt().
  have hz' : forall j, lo + 1 <= j < lo + 1 + (hi - lo - 1) => w.[j] = W16.zero
    by move=> j hj; apply hz; smt().
  have hdrop := wnaf_slice_drop0 w (hi - lo - 1) (lo + 1) (max_len - (lo + 1)) hd hle hz'.
  rewrite -hdrop.
  have -> : lo + 1 + (hi - lo - 1) = hi by ring.
  have -> : max_len - (lo + 1) - (hi - lo - 1) = max_len - hi by ring.
  have hh : hi - lo = (hi - lo - 1) + 1 by ring.
  rewrite {1}hh exprS 1:hd; ring.
qed.

lemma ec_mul_horner_step (G Q : P256.pt) (a b da db : int) :
  P256.on_curve G => P256.on_curve Q =>
  P256.ec_add
    (P256.ec_add
      (P256.ec_dbl (P256.ec_add (P256.ec_mul a G) (P256.ec_mul b Q)))
      (P256.ec_mul da G))
    (P256.ec_mul db Q) =
  P256.ec_add (P256.ec_mul (2 * a + da) G) (P256.ec_mul (2 * b + db) Q).
proof.
  move=> hG hQ.
  have hdbl : P256.ec_dbl (P256.ec_add (P256.ec_mul a G) (P256.ec_mul b Q)) =
              P256.ec_add (P256.ec_mul (2 * a) G) (P256.ec_mul (2 * b) Q).
  - rewrite /P256.ec_dbl.
    have haG : P256.on_curve (P256.ec_mul a G) by exact (P256.ec_mul_on_curve a G hG).
    have hbQ : P256.on_curve (P256.ec_mul b Q) by exact (P256.ec_mul_on_curve b Q hQ).
    have haG2 : P256.on_curve (P256.ec_add (P256.ec_mul a G) (P256.ec_mul a G)) by exact (P256.ec_add_on_curve _ _ haG haG).
    have hbQ2 : P256.on_curve (P256.ec_add (P256.ec_mul b Q) (P256.ec_mul b Q)) by exact (P256.ec_add_on_curve _ _ hbQ hbQ).
    have h1 : P256.ec_add (P256.ec_add (P256.ec_mul a G) (P256.ec_mul b Q))
                          (P256.ec_add (P256.ec_mul a G) (P256.ec_mul b Q)) =
              P256.ec_add (P256.ec_add (P256.ec_mul a G) (P256.ec_mul a G))
                          (P256.ec_add (P256.ec_mul b Q) (P256.ec_mul b Q)).
    + have hba : P256.on_curve (P256.ec_add (P256.ec_mul a G) (P256.ec_mul b Q)) by exact (P256.ec_add_on_curve _ _ haG hbQ).
      rewrite (P256.ec_add_assoc (P256.ec_mul a G) (P256.ec_mul b Q) _ haG hbQ hba).
      rewrite -(P256.ec_add_assoc (P256.ec_mul b Q) (P256.ec_mul a G) (P256.ec_mul b Q) hbQ haG hbQ).
      rewrite (P256.ec_add_comm (P256.ec_mul b Q) (P256.ec_mul a G) hbQ haG).
      rewrite (P256.ec_add_assoc (P256.ec_mul a G) (P256.ec_mul b Q) (P256.ec_mul b Q) haG hbQ hbQ).
      by rewrite -(P256.ec_add_assoc (P256.ec_mul a G) (P256.ec_mul a G) _ haG haG hbQ2).
    rewrite h1 (_ : 2 * a = a + a) 1:/# (_ : 2 * b = b + b) 1:/#.
    by rewrite !P256.ec_mul_add.
  rewrite hdbl.
  have h2aG : P256.on_curve (P256.ec_mul (2 * a) G) by exact (P256.ec_mul_on_curve _ G hG).
  have h2bQ : P256.on_curve (P256.ec_mul (2 * b) Q) by exact (P256.ec_mul_on_curve _ Q hQ).
  have hdaG : P256.on_curve (P256.ec_mul da G) by exact (P256.ec_mul_on_curve da G hG).
  have hdbQ : P256.on_curve (P256.ec_mul db Q) by exact (P256.ec_mul_on_curve db Q hQ).
  have h2b_da : P256.on_curve (P256.ec_add (P256.ec_mul (2 * b) Q) (P256.ec_mul da G)) by exact (P256.ec_add_on_curve _ _ h2bQ hdaG).
  have h_top : P256.ec_add
    (P256.ec_add (P256.ec_mul (2 * a) G) (P256.ec_mul (2 * b) Q))
    (P256.ec_mul da G) =
    P256.ec_add (P256.ec_mul (2 * a + da) G) (P256.ec_mul (2 * b) Q).
  - rewrite (P256.ec_add_assoc (P256.ec_mul (2 * a) G) (P256.ec_mul (2 * b) Q) (P256.ec_mul da G) h2aG h2bQ hdaG).
    rewrite (P256.ec_add_comm (P256.ec_mul (2 * b) Q) (P256.ec_mul da G) h2bQ hdaG).
    rewrite -(P256.ec_add_assoc (P256.ec_mul (2 * a) G) (P256.ec_mul da G) (P256.ec_mul (2 * b) Q) h2aG hdaG h2bQ).
    by rewrite P256.ec_mul_add.
  have h2adaG : P256.on_curve (P256.ec_mul (2 * a + da) G) by exact (P256.ec_mul_on_curve _ G hG).
  by rewrite h_top (P256.ec_add_assoc _ (P256.ec_mul (2 * b) Q) (P256.ec_mul db Q) h2adaG h2bQ hdbQ) -(P256.ec_mul_add (2 * b) db Q hQ).
qed.

end section P256Wnaf.
