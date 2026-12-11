(* GLV Endomorphism, Cofactor=1 Subgroup Theorem, Lattice Split, Jacobian+GlobalZ+CoZ Formulas *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array132 Common Primes EllipticCurve Secp256k1_curve.

import Ring.IntID IntOrder Bigint.
import K1 K1.Fp K1.Fp.ZModpField.

(* ============================================================================ *)
(* 1. Constants & Algebraic Identities                                          *)
(* ============================================================================ *)

op K1_BETA_val : int =
  55594575648329892869085402983802832744385952214688224221778511981742606582254.
op K1_LAM_val  : int =
  37718080363155996902926221483475020450927657555482586988616620542887997980018.
op K1_MB1_val  : int = 303414439467246543595250775667605759171.
op K1_B2_val   : int = 64502973549206556628585045361533709077.
op K1_A1_val   : int = K1_B2_val.
op K1_A2_val   : int = 367917413016453100223835821029139468248.
op K1_G1_val   : int =
  21949224512762693861512883645436906316123769664773102907882521278123970637873.
op K1_G2_val   : int =
  103246583619904461035481197785446227098457807945486720222659797044629401272177.
op K1_HN_val   : int = (N_K1_val - 1) %/ 2.
op K1_PMN_val  : int = P_K1_val - N_K1_val.

op k1_beta : K1.Fp.zmod = K1.Fp.inzmod K1_BETA_val.

lemma k1_beta_cube : k1_beta * k1_beta * k1_beta = K1.Fp.one.
proof.
  rewrite /k1_beta -!inzmodM; apply/K1.Fp.asint_inj.
  rewrite K1.Fp.oneE !K1.Fp.inzmodK; by [].
qed.

lemma k1_beta_neq0 : k1_beta <> K1.Fp.zero.
proof.
  case: (k1_beta = K1.Fp.zero) => [hb | //].
  have h1 : K1.Fp.one = K1.Fp.zero by rewrite -k1_beta_cube hb !mul0r.
  by move: oner_neq0; rewrite h1.
qed.

lemma k1_beta_neq1 : k1_beta <> K1.Fp.one.
proof.
  case: (k1_beta = K1.Fp.one) => [hb | //].
  have h : K1.Fp.asint k1_beta = K1.Fp.asint K1.Fp.one by rewrite hb.
  by move: h; rewrite /k1_beta K1.Fp.inzmodK K1.Fp.oneE; smt().
qed.

lemma k1_beta_quad : k1_beta * k1_beta + k1_beta + K1.Fp.one = K1.Fp.zero.
proof.
  have hfac : (k1_beta - K1.Fp.one) * (k1_beta * k1_beta + k1_beta + K1.Fp.one) = K1.Fp.zero.
  - have -> : (k1_beta - K1.Fp.one) * (k1_beta * k1_beta + k1_beta + K1.Fp.one) =
              k1_beta * k1_beta * k1_beta - K1.Fp.one by ring.
    by rewrite k1_beta_cube subrr.
  have hnz : k1_beta - K1.Fp.one <> K1.Fp.zero by rewrite subr_eq0; exact k1_beta_neq1.
  apply (mulfI (k1_beta - K1.Fp.one) hnz); rewrite mulr0; exact hfac.
qed.

lemma k1_lam_cube : (K1_LAM_val * K1_LAM_val * K1_LAM_val) %% N_K1_val = 1 by [].
lemma K1_A1_B2_det : K1_A1_val * K1_B2_val + K1_A2_val * K1_MB1_val = N_K1_val by [].
lemma K1_A1_cong : (K1_A1_val - K1_MB1_val * K1_LAM_val) %% N_K1_val = 0 by [].
lemma K1_A2_cong : (K1_A2_val + K1_B2_val * K1_LAM_val) %% N_K1_val = 0 by [].

(* ============================================================================ *)
(* 2. GLV Endomorphism k1_phi                                                   *)
(* ============================================================================ *)

op k1_phi (P : K1.pt) : K1.pt =
  with P = ECInf => ECInf
  with P = ECAff x y => ECAff (k1_beta * x) y.

lemma k1_phi_on_curve (P : K1.pt) :
  K1.on_curve P => K1.on_curve (k1_phi P).
proof.
  case: P => //= x y ->; rewrite K1_a_eq0 !mul0r !addr0.
  have -> : (k1_beta * x) * (k1_beta * x) * (k1_beta * x) = (k1_beta * k1_beta * k1_beta) * (x * x * x) by ring.
  by rewrite k1_beta_cube mul1r.
qed.

lemma k1_phi_neg (P : K1.pt) :
  k1_phi (K1.ec_neg P) = K1.ec_neg (k1_phi P).
proof. by case: P. qed.

lemma k1_phi_add (P Q : K1.pt) :
  K1.on_curve P => K1.on_curve Q =>
  k1_phi (K1.ec_add P Q) = K1.ec_add (k1_phi P) (k1_phi Q).
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1] /=; [by rewrite ?K1.ec_add_0l | move=> hP].
  case: Q hQ => [|x2 y2] /=; [by rewrite ?K1.ec_add_0r | move=> hQ].
  have heq_x : (k1_beta * x1 = k1_beta * x2) <=> (x1 = x2).
  - split => [h | -> //]; exact (mulfI k1_beta k1_beta_neq0 _ _ h).
  case: (x1 = x2 /\ y1 = -y2) => [[hx hy] /= | hnop /=].
  - by rewrite ifT; [rewrite heq_x hx hy | done].
  - have hnop' : !(k1_beta * x1 = k1_beta * x2 /\ y1 = -y2) by rewrite heq_x.
    rewrite ifF //= /K1.line_slope /=.
    have hy1_nz : y1 <> K1.Fp.zero by exact (K1.aff_y_neq0 x1 y1 hP).
    have hf2_nz : K1.f2 <> K1.Fp.zero by exact K1.f2_neq0.
    have h2y1_nz : K1.f2 * y1 <> K1.Fp.zero by exact (mulf_neq0 _ _ hf2_nz hy1_nz).
    pose l := if x1 = x2 then (K1.f3 * x1 * x1 + K1.a) / (K1.f2 * y1) else (y2 - y1) / (x2 - x1).
    pose l' := if k1_beta * x1 = k1_beta * x2 then (K1.f3 * (k1_beta * x1) * (k1_beta * x1) + K1.a) / (K1.f2 * y1) else (y2 - y1) / (k1_beta * x2 - k1_beta * x1).
    have hl' : l' = (k1_beta * k1_beta) * l.
    + rewrite /l' /l heq_x; case: (x1 = x2) => hx /=.
      * by rewrite K1_a_eq0 !addr0; field; smt(mulf_neq0).
      * have hx_nz : x2 - x1 <> K1.Fp.zero by rewrite subr_eq0 eq_sym; exact hx.
        have hbx_nz : k1_beta * x2 - k1_beta * x1 <> K1.Fp.zero.
        - have -> : k1_beta * x2 - k1_beta * x1 = k1_beta * (x2 - x1) by ring.
          exact (mulf_neq0 _ _ k1_beta_neq0 hx_nz).
        have hinvb : k1_beta * k1_beta = inv k1_beta.
        - apply (mulfI k1_beta k1_beta_neq0); rewrite mulrA k1_beta_cube (mulfV k1_beta k1_beta_neq0) //.
        have hbf : k1_beta * x2 - k1_beta * x1 = k1_beta * (x2 - x1) by ring.
        by rewrite hbf invfM -hinvb; ring.
    rewrite /= -/l -/l' hl'.
    have hx3 : (k1_beta * k1_beta * l) * (k1_beta * k1_beta * l) - k1_beta * x1 - k1_beta * x2
               = k1_beta * (l * l - x1 - x2).
    + have -> : (k1_beta * k1_beta * l) * (k1_beta * k1_beta * l) - k1_beta * x1 - k1_beta * x2
                = k1_beta * ((k1_beta * k1_beta * k1_beta) * l * l - x1 - x2) by ring.
      by rewrite k1_beta_cube mul1r.
    have hy3 : k1_beta * k1_beta * l * (k1_beta * x1 - k1_beta * (l * l - x1 - x2)) - y1
               = l * (x1 - (l * l - x1 - x2)) - y1.
    + have -> : k1_beta * k1_beta * l * (k1_beta * x1 - k1_beta * (l * l - x1 - x2)) - y1
                = (k1_beta * k1_beta * k1_beta) * l * (x1 - (l * l - x1 - x2)) - y1 by ring.
      by rewrite k1_beta_cube mul1r.
    by rewrite hx3 hy3.
qed.

lemma k1_phi_mul (k : int) (P : K1.pt) :
  K1.on_curve P =>
  k1_phi (K1.ec_mul k P) = K1.ec_mul k (k1_phi P).
proof.
  move=> hP.
  have hnat : forall n, 0 <= n => k1_phi (K1.ec_mul_nat n P) = K1.ec_mul_nat n (k1_phi P).
  - elim/natind => [n hle hn | n hn ih _].
    + have -> : n = 0 by smt().
      by rewrite /K1.ec_mul_nat !iter0.
    + rewrite /K1.ec_mul_nat !iterS // -/(K1.ec_mul_nat n P) -/(K1.ec_mul_nat n (k1_phi P)).
      rewrite k1_phi_add // 1:(K1.ec_mul_nat_on_curve _ _ hP) ih //.
  rewrite /K1.ec_mul; case: (0 <= k) => hk; [exact (hnat k hk) |].
  by rewrite k1_phi_neg hnat 1:/#.
qed.

(* ============================================================================ *)
(* 3. Pigeonhole Principle & Cofactor=1 Theorem (No Subgroup Preconditions!)    *)
(* ============================================================================ *)

lemma pigeonhole_int (m : int) :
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

op k1_pt_rank (P : K1.pt) : int =
  with P = ECInf => 2 * P_K1_val
  with P = ECAff x y =>
    2 * K1.Fp.asint x + (if K1.Fp.asint y <= (P_K1_val - 1) %/ 2 then 0 else 1).

lemma k1_pt_rank_range (P : K1.pt) :
  0 <= k1_pt_rank P < 2 * P_K1_val + 1.
proof.
  case: P => [|x y] /=; [smt(P_K1_gt1000) |].
  have hx : 0 <= K1.Fp.asint x < P_K1_val by exact (K1.Fp.rg_asint x).
  smt(P_K1_gt1000).
qed.

lemma k1_pt_rank_inj (P Q : K1.pt) :
  K1.on_curve P => K1.on_curve Q =>
  k1_pt_rank P = k1_pt_rank Q => P = Q.
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1].
  - move=> _; case: Q hQ => [|x2 y2].
    + by [].
    + move=> _ /=; have hx2 : 0 <= K1.Fp.asint x2 < P_K1_val by exact (K1.Fp.rg_asint x2).
      smt().
  - move=> hP; case: Q hQ => [|x2 y2].
    + move=> _ /=; have hx1 : 0 <= K1.Fp.asint x1 < P_K1_val by exact (K1.Fp.rg_asint x1).
      smt().
    + move=> hQ /= heq.
    have hx : K1.Fp.asint x1 = K1.Fp.asint x2 by smt().
    have hx_eq : x1 = x2 by apply K1.Fp.asint_inj; exact hx.
    subst x2.
    have hpar : (K1.Fp.asint y1 <= (P_K1_val - 1) %/ 2) = (K1.Fp.asint y2 <= (P_K1_val - 1) %/ 2) by smt().
    have hy1_nz : y1 <> K1.Fp.zero by exact (K1.aff_y_neq0 x1 y1 hP).
    have hsq : (y1 - y2) * (y1 + y2) = K1.Fp.zero.
    + have -> : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
      move: hP hQ; rewrite !K1_on_curve_iff => -> ->; ring.
    move: hsq; rewrite mulf_eq0 subr_eq0 addr_eq0; case => [<- // | hy_opp].
    (* y1 = -y2 contradicts both being in the same half-range mod P_K1_val *)
    have hy1_b : 0 <= K1.Fp.asint y1 < P_K1_val by exact (K1.Fp.rg_asint y1).
    have hy1_a0 : K1.Fp.asint y1 <> 0.
    + case: (K1.Fp.asint y1 = 0) => [h0 | //].
      by have : y1 = K1.Fp.zero by apply K1.Fp.asint_inj; rewrite h0 K1.Fp.zeroE.
    have hy2_a : K1.Fp.asint y2 = P_K1_val - K1.Fp.asint y1.
    + have hsum : K1.Fp.asint (-y2) + K1.Fp.asint y2 = P_K1_val \/ (y2 = K1.Fp.zero).
      * case: (y2 = K1.Fp.zero) => [hy20 | hy2nz]; [by right | left].
        have hy2_b : 0 <= K1.Fp.asint y2 < P_K1_val by exact (K1.Fp.rg_asint y2).
        have hy2_a0 : K1.Fp.asint y2 <> 0.
        - case: (K1.Fp.asint y2 = 0) => [h0 | //].
          by have : y2 = K1.Fp.zero by apply K1.Fp.asint_inj; rewrite h0 K1.Fp.zeroE.
        have oppE_k1 : K1.Fp.asint (-y2) = (- (K1.Fp.asint y2)) %% P_K1_val by exact (K1.Fp.oppE y2).
        rewrite oppE_k1 -(modzDl (-(K1.Fp.asint y2)) P_K1_val).
        have -> : P_K1_val + -(K1.Fp.asint y2) = P_K1_val - K1.Fp.asint y2 by ring.
        rewrite modz_small; smt(P_K1_gt1000).
      move: hsum => [hs | hy20].
      * by rewrite -hy_opp in hs; smt().
      * by move: hy1_nz; rewrite hy_opp hy20 oppr0.
    have hodd : P_K1_val = 2 * ((P_K1_val - 1) %/ 2) + 1 by rewrite /P_K1_val.
    by smt().
qed.

lemma k1_cofactor1 (Q : K1.pt) :
  K1.on_curve Q => exists d, 0 <= d < N_K1_val /\ Q = K1.ec_mul d G_K1.
proof.
  move=> hQ.
  case: (exists d, 0 <= d < N_K1_val /\ Q = K1.ec_mul d G_K1) => [// | hno].
  pose pt_of := fun (i : int) =>
    if i < N_K1_val then K1.ec_mul i G_K1
    else if i < 2 * N_K1_val then K1.ec_add Q (K1.ec_mul (i - N_K1_val) G_K1)
    else K1.ec_add (K1.ec_neg Q) (K1.ec_mul (i - 2 * N_K1_val) G_K1).
  have hpt_on : forall i, K1.on_curve (pt_of i).
  - move=> i; rewrite /pt_of; case: (i < N_K1_val) => hi1.
    + exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
    + case: (i < 2 * N_K1_val) => hi2.
      * have hQ_on : K1.on_curve Q by exact hQ.
        exact (K1.ec_add_on_curve _ _ hQ_on (K1.ec_mul_on_curve _ _ G_K1_on_curve)).
      * have hnQ_on : K1.on_curve (K1.ec_neg Q) by exact (K1.ec_neg_on_curve _ hQ).
        exact (K1.ec_add_on_curve _ _ hnQ_on (K1.ec_mul_on_curve _ _ G_K1_on_curve)).
  pose f := fun (i : int) => k1_pt_rank (pt_of i).
  have hlt : 2 * P_K1_val + 1 < 3 * N_K1_val by rewrite /P_K1_val /N_K1_val.
  have hrange : forall i, 0 <= i < 3 * N_K1_val => 0 <= f i < 2 * P_K1_val + 1.
  - move=> i _; exact (k1_pt_rank_range (pt_of i)).
  have hge0 : 0 <= 2 * P_K1_val + 1 by smt(P_K1_gt1000).
  case: (pigeonhole_int (2 * P_K1_val + 1) hge0 (3 * N_K1_val) f hlt hrange) => i j hpair.
  have hij : 0 <= i < j by smt().
  have hj : j < 3 * N_K1_val by smt().
  have heq : f i = f j by smt().
  have hpt_eq : pt_of i = pt_of j by exact (k1_pt_rank_inj _ _ (hpt_on i) (hpt_on j) heq).
  have hNpos : 0 < N_K1_val by smt(prime_N_K1_val gt0_prime).
  have hsub_G : forall a b, K1.ec_mul a G_K1 = K1.ec_mul b G_K1 => (a - b) %% N_K1_val = 0.
  - move=> a b heqG.
    have hinf : K1.ec_mul (a - b) G_K1 = ECInf.
    + rewrite K1.ec_mul_add 1:G_K1_on_curve heqG K1.ec_mul_neg K1.ec_add_neg_r 1:(K1.ec_mul_on_curve _ _ G_K1_on_curve) //.
    by move: hinf; rewrite G_K1_mul_eq_inf_iff.
  have hcanc : forall A B C, K1.on_curve A => K1.on_curve B => K1.on_curve C =>
      K1.ec_add A B = K1.ec_add A C => B = C.
  - move=> A B C hA hB hC hAB.
    have hl : K1.ec_add (K1.ec_add A B) (K1.ec_neg A) = B.
    + by rewrite (K1.ec_add_comm A B hA hB) K1.ec_add_cancel //.
    have hr : K1.ec_add (K1.ec_add A C) (K1.ec_neg A) = C.
    + by rewrite (K1.ec_add_comm A C hA hC) K1.ec_add_cancel //.
    by rewrite -hl hAB hr.
  move: hpt_eq; rewrite /pt_of.
  case: (i < N_K1_val) => hi1; case: (j < N_K1_val) => hj1.
  - move=> heqG; have := hsub_G i j heqG; smt().
  - case: (j < 2 * N_K1_val) => hj2.
    + move=> h1.
      have hQeq : Q = K1.ec_mul ((i - (j - N_K1_val)) %% N_K1_val) G_K1.
      * rewrite -G_K1_mul_mod K1.ec_mul_add 1:G_K1_on_curve h1 K1.ec_mul_neg.
        by rewrite K1.ec_add_cancel 1:hQ 1:(K1.ec_mul_on_curve _ _ G_K1_on_curve).
      by apply hno; exists ((i - (j - N_K1_val)) %% N_K1_val); split; [smt(modz_cmp)| exact hQeq].
    + move=> h1.
      have hQeq : Q = K1.ec_mul (((j - 2 * N_K1_val) - i) %% N_K1_val) G_K1.
      * pose B := K1.ec_mul (j - 2 * N_K1_val) G_K1.
        have hB_on : K1.on_curve B by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
        have hnQ_on : K1.on_curve (K1.ec_neg Q) by exact (K1.ec_neg_on_curve _ hQ).
        have hnB_on : K1.on_curve (K1.ec_neg B) by exact (K1.ec_neg_on_curve _ hB_on).
        rewrite -G_K1_mul_mod K1.ec_mul_add 1:G_K1_on_curve K1.ec_mul_neg h1 -/B.
        rewrite (K1.ec_neg_add (K1.ec_neg Q) B hnQ_on hB_on) K1.ec_neg_invol.
        rewrite (K1.ec_add_comm Q (K1.ec_neg B) hQ hnB_on).
        by rewrite -(K1.ec_add_assoc B (K1.ec_neg B) Q hB_on hnB_on hQ) K1.ec_add_neg_r // K1.ec_add_0l.
      by apply hno; exists (((j - 2 * N_K1_val) - i) %% N_K1_val); split; [smt(modz_cmp)| exact hQeq].
  - smt().
  - case: (i < 2 * N_K1_val) => hi2; case: (j < 2 * N_K1_val) => hj2.
    + move=> h1; have hG := hcanc Q _ _ hQ (K1.ec_mul_on_curve _ _ G_K1_on_curve) (K1.ec_mul_on_curve _ _ G_K1_on_curve) h1.
      have := hsub_G _ _ hG; smt().
    + move=> h1.
      (* 2 * Q = ((j - 2*N) - (i - N)) * G *)
      pose k := (j - 2 * N_K1_val) - (i - N_K1_val).
      have h2Q : K1.ec_add Q Q = K1.ec_mul k G_K1.
      * pose A := K1.ec_mul (i - N_K1_val) G_K1.
        pose B := K1.ec_mul (j - 2 * N_K1_val) G_K1.
        have hA_on : K1.on_curve A by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
        have hB_on : K1.on_curve B by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
        have hstep : K1.ec_add Q (K1.ec_add (K1.ec_add Q A) (K1.ec_neg A))
                   = K1.ec_add Q (K1.ec_add (K1.ec_add (K1.ec_neg Q) B) (K1.ec_neg A)).
        - by rewrite h1.
        have hlhs : K1.ec_add Q (K1.ec_add (K1.ec_add Q A) (K1.ec_neg A)) = K1.ec_add Q Q.
        - by rewrite K1.ec_add_cancel.
        have hrhs : K1.ec_add Q (K1.ec_add (K1.ec_add (K1.ec_neg Q) B) (K1.ec_neg A)) = K1.ec_mul k G_K1.
        - have hnQ_on : K1.on_curve (K1.ec_neg Q) by exact (K1.ec_neg_on_curve _ hQ).
          have hnA_on : K1.on_curve (K1.ec_neg A) by exact (K1.ec_neg_on_curve _ hA_on).
          have hBA_on : K1.on_curve (K1.ec_add B (K1.ec_neg A)) by exact (K1.ec_add_on_curve _ _ hB_on hnA_on).
          rewrite (K1.ec_add_assoc (K1.ec_neg Q) B (K1.ec_neg A) hnQ_on hB_on hnA_on).
          rewrite -(K1.ec_add_assoc Q (K1.ec_neg Q) (K1.ec_add B (K1.ec_neg A)) hQ hnQ_on hBA_on).
          rewrite K1.ec_add_neg_r // K1.ec_add_0l.
          by rewrite /k K1.ec_mul_add 1:G_K1_on_curve K1.ec_mul_neg.
        by rewrite -hlhs hstep hrhs.
      pose halfN := (N_K1_val + 1) %/ 2.
      have h2half : 2 * halfN = N_K1_val + 1 by rewrite /halfN /N_K1_val.
      pose d := (k * halfN) %% N_K1_val.
      pose R := K1.ec_add Q (K1.ec_neg (K1.ec_mul d G_K1)).
      have hR_on : K1.on_curve R by exact (K1.ec_add_on_curve _ _ hQ (K1.ec_neg_on_curve _ (K1.ec_mul_on_curve _ _ G_K1_on_curve))).
      have hR_nz : R <> ECInf.
      * case: (R = ECInf) => [hR0 | //].
        have hQd : Q = K1.ec_mul d G_K1.
        - have hdG_on : K1.on_curve (K1.ec_mul d G_K1) by exact (K1.ec_mul_on_curve _ _ G_K1_on_curve).
          have hndG_on : K1.on_curve (K1.ec_neg (K1.ec_mul d G_K1)) by exact (K1.ec_neg_on_curve _ hdG_on).
          have htmp : K1.ec_add R (K1.ec_mul d G_K1) = K1.ec_add ECInf (K1.ec_mul d G_K1) by rewrite hR0.
          move: htmp; rewrite /R K1.ec_add_0l (K1.ec_add_assoc Q (K1.ec_neg (K1.ec_mul d G_K1)) (K1.ec_mul d G_K1) hQ hndG_on hdG_on) K1.ec_add_neg_l // K1.ec_add_0r //.
        by apply hno; exists d; split; [exact (modz_cmp _ _ hNpos) | exact hQd].
      have h2d : K1.ec_mul (2 * d) G_K1 = K1.ec_mul k G_K1.
      * rewrite G_K1_mul_mod (G_K1_mul_mod k).
        have -> : (2 * d) %% N_K1_val = k %% N_K1_val.
        - rewrite /d -modzMmr modz_mod modzMmr.
          have -> : 2 * (k * halfN) = k * (2 * halfN) by ring.
          rewrite h2half.
          have -> : k * (N_K1_val + 1) = k * N_K1_val + k by ring.
          by rewrite modzMDl.
        done.
      have hR2 : K1.ec_add R R = ECInf.
      * rewrite /R.
        pose D := K1.ec_neg (K1.ec_mul d G_K1).
        have hD_on : K1.on_curve D by exact (K1.ec_neg_on_curve _ (K1.ec_mul_on_curve _ _ G_K1_on_curve)).
        have hQD_on : K1.on_curve (K1.ec_add Q D) by exact (K1.ec_add_on_curve _ _ hQ hD_on).
        have hQQ_on : K1.on_curve (K1.ec_add Q Q) by exact (K1.ec_add_on_curve _ _ hQ hQ).
        have hrearr : K1.ec_add (K1.ec_add Q D) (K1.ec_add Q D) = K1.ec_add (K1.ec_add Q Q) (K1.ec_add D D).
        - have hDD_on : K1.on_curve (K1.ec_add D D) by exact (K1.ec_add_on_curve _ _ hD_on hD_on).
          rewrite (K1.ec_add_assoc Q D (K1.ec_add Q D) hQ hD_on hQD_on).
          rewrite -(K1.ec_add_assoc D Q D hD_on hQ hD_on).
          rewrite (K1.ec_add_comm D Q hD_on hQ).
          rewrite (K1.ec_add_assoc Q D D hQ hD_on hD_on).
          by rewrite -(K1.ec_add_assoc Q Q (K1.ec_add D D) hQ hQ hDD_on).
        have hDD : K1.ec_add D D = K1.ec_neg (K1.ec_mul (2 * d) G_K1).
        - rewrite /D (_ : 2 * d = d + d) 1:/# K1.ec_mul_add 1:G_K1_on_curve K1.ec_neg_add 1:(K1.ec_mul_on_curve _ _ G_K1_on_curve) 1:(K1.ec_mul_on_curve _ _ G_K1_on_curve) //.
        by rewrite hrearr hDD h2Q h2d K1.ec_add_neg_r 1:(K1.ec_mul_on_curve _ _ G_K1_on_curve).
      have hno2 : forall (X : K1.pt), K1.on_curve X => X <> ECInf => K1.ec_add X X = ECInf => false.
      * case=> [|rx ry] // hc _ hinf.
        have hy0 : ry = K1.Fp.zero.
        - move: hinf; rewrite /=.
          case: (ry = -ry) => [hy | //].
          have h2y : K1.f2 * ry = K1.Fp.zero.
          + rewrite /K1.f2; have -> : (K1.Fp.one + K1.Fp.one) * ry = ry + ry by ring.
            by rewrite {2}hy addrN.
          by move: h2y; rewrite mulf_eq0 K1.f2_neq0.
        by move: (K1.aff_y_neq0 rx ry hc); rewrite hy0.
      exact (hno2 R hR_on hR_nz hR2).
    + smt().
    + move=> h1; have hG := hcanc (K1.ec_neg Q) _ _ (K1.ec_neg_on_curve _ hQ) (K1.ec_mul_on_curve _ _ G_K1_on_curve) (K1.ec_mul_on_curve _ _ G_K1_on_curve) h1.
      have := hsub_G _ _ hG; smt().
qed.

lemma k1_point_order (Q : K1.pt) :
  K1.on_curve Q => K1.ec_mul N_K1_val Q = ECInf.
proof.
  move=> hQ; case: (k1_cofactor1 Q hQ) => d [_ ->].
  rewrite -K1.ec_mul_mul 1:G_K1_on_curve (IntID.mulrC N_K1_val d) K1.ec_mul_mul 1:G_K1_on_curve G_K1_order K1.ec_mul_inf //.
qed.

lemma k1_point_mul_mod (k : int) (Q : K1.pt) :
  K1.on_curve Q => K1.ec_mul k Q = K1.ec_mul (k %% N_K1_val) Q.
proof.
  move=> hQ; have hNpos : 0 < N_K1_val by smt(prime_N_K1_val gt0_prime).
  exact (K1.ec_mul_mod_order N_K1_val k Q hQ hNpos (k1_point_order Q hQ)).
qed.

lemma k1_point_small_neq_inf (k : int) (Q : K1.pt) :
  K1.on_curve Q => Q <> ECInf => 0 < `|k| < N_K1_val =>
  K1.ec_mul k Q <> ECInf.
proof.
  move=> hQ hQnz hk.
  case: (0 <= k) => hk0.
  - have hk_bd : 0 < k < N_K1_val by smt().
    exact (K1.ec_mul_prime_order_neq_inf N_K1_val k Q hQ hQnz prime_N_K1_val (k1_point_order Q hQ) hk_bd).
  - rewrite {1}(_ : k = -(-k)) 1:/# K1.ec_mul_neg.
    have hk_bd : 0 < -k < N_K1_val by smt().
    have hpos : K1.ec_mul (-k) Q <> ECInf.
    + exact (K1.ec_mul_prime_order_neq_inf N_K1_val (-k) Q hQ hQnz prime_N_K1_val (k1_point_order Q hQ) hk_bd).
    by case: (K1.ec_mul (-k) Q) hpos.
qed.

lemma k1_point_diff_x_small (Q : K1.pt) (a b : int) :
  K1.on_curve Q => Q <> ECInf =>
  0 < a < N_K1_val => 0 < b < N_K1_val => a <> b => a + b <> N_K1_val =>
  exists x1 y1 x2 y2,
    K1.ec_mul a Q = ECAff x1 y1 /\
    K1.ec_mul b Q = ECAff x2 y2 /\
    x1 <> x2.
proof.
  move=> hQ hQnz ha hb hne hsum.
  have ha_abs : 0 < `|a| < N_K1_val by smt().
  have hb_abs : 0 < `|b| < N_K1_val by smt().
  have ha_nz : K1.ec_mul a Q <> ECInf by exact (k1_point_small_neq_inf a Q hQ hQnz ha_abs).
  have hb_nz : K1.ec_mul b Q <> ECInf by exact (k1_point_small_neq_inf b Q hQ hQnz hb_abs).
  have hex_a : exists x1 y1, K1.ec_mul a Q = ECAff x1 y1.
  - by case: (K1.ec_mul a Q) ha_nz => // x1 y1 _; exists x1 y1.
  have hex_b : exists x2 y2, K1.ec_mul b Q = ECAff x2 y2.
  - by case: (K1.ec_mul b Q) hb_nz => // x2 y2 _; exists x2 y2.
  case: hex_a => x1 y1 ha_eq.
  case: hex_b => x2 y2 hb_eq.
  have ha_on : K1.on_curve (ECAff x1 y1) by rewrite -ha_eq; exact (K1.ec_mul_on_curve a Q hQ).
  have hb_on : K1.on_curve (ECAff x2 y2) by rewrite -hb_eq; exact (K1.ec_mul_on_curve b Q hQ).
  exists x1 y1 x2 y2; split; [exact ha_eq | split; [exact hb_eq |]].
  case: (x1 = x2) => [hx | //].
  have hsq : (y1 - y2) * (y1 + y2) = K1.Fp.zero.
  - have -> : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
    move: ha_on hb_on; rewrite !K1_on_curve_iff hx => -> ->; ring.
  move: hsq; rewrite mulf_eq0 subr_eq0 addr_eq0; case => [hy | hy].
  - have heq_pt : K1.ec_mul a Q = K1.ec_mul b Q by rewrite ha_eq hb_eq hx hy.
    have heq : K1.ec_mul (a - b) Q = ECInf.
    + by rewrite K1.ec_mul_add // K1.ec_mul_neg heq_pt K1.ec_add_neg_r 1:(K1.ec_mul_on_curve _ _ hQ).
    have hab_bd : 0 < `|a - b| < N_K1_val by smt().
    by have := k1_point_small_neq_inf (a - b) Q hQ hQnz hab_bd.
  - have heq_pt : K1.ec_mul b Q = K1.ec_neg (K1.ec_mul a Q).
    + by rewrite ha_eq hb_eq /= hx hy opprK.
    have heq : K1.ec_mul (a + b) Q = ECInf.
    + by rewrite K1.ec_mul_add // heq_pt K1.ec_add_neg_r 1:(K1.ec_mul_on_curve _ _ hQ).
    rewrite k1_point_mul_mod // in heq.
    have hsum_bd : 0 < `|(a + b) %% N_K1_val| < N_K1_val by smt().
    by have := k1_point_small_neq_inf ((a + b) %% N_K1_val) Q hQ hQnz hsum_bd.
qed.


(* ============================================================================ *)
(* 4. GLV Scalar Decomposition Algebra                                          *)
(* ============================================================================ *)

op pow2_384 : int = W4 * W2.
op pow2_383 : int = pow2_384 %/ 2.

lemma pow2_384_pos : 0 < pow2_384 by [].
lemma pow2_383_twice : 2 * pow2_383 = pow2_384 by [].

lemma k1_glv_split_math (k : int) :
  0 <= k < N_K1_val =>
  let c1 = (k * K1_G1_val + pow2_383) %/ pow2_384 in
  let c2 = (k * K1_G2_val + pow2_383) %/ pow2_384 in
  let p1 = c1 * K1_MB1_val in
  let p2 = c2 * K1_B2_val in
  let r1 = k - c1 * K1_A1_val - c2 * K1_A2_val in
  let r2 = p1 - p2 in
  let neg2 = (p1 < p2) in
  let abs2 = if neg2 then p2 - p1 else p1 - p2 in
  let r2_lam = (abs2 * K1_LAM_val) %% N_K1_val in
  let r1_mod = (if neg2 then k + r2_lam else k - r2_lam) %% N_K1_val in
  let neg1 = (K1_HN_val < r1_mod) in
  let abs1 = if neg1 then (0 - r1_mod) %% N_K1_val else r1_mod in
  0 <= c1 < W2 /\
  0 <= c2 < W2 /\
  0 <= p1 < W4 /\
  0 <= p2 < W4 /\
  `|r2| < W2 /\
  `|r1| < W2 /\
  `|r1| <= K1_HN_val /\
  abs2 = `|r2| /\
  abs1 = `|r1| /\
  0 <= r2_lam < N_K1_val /\
  0 <= r1_mod < N_K1_val /\
  (if neg2 then -abs2 else abs2) = r2 /\
  (if neg1 then -abs1 else abs1) = r1 /\
  ((if neg1 then -abs1 else abs1) + (if neg2 then -abs2 else abs2) * K1_LAM_val) %% N_K1_val = k.
proof.
  move=> [hk0 hkN] /=.
  pose c1 := (k * K1_G1_val + pow2_383) %/ pow2_384.
  pose c2 := (k * K1_G2_val + pow2_383) %/ pow2_384.
  pose p1 := c1 * K1_MB1_val.
  pose p2 := c2 * K1_B2_val.
  pose r1 := k - c1 * K1_A1_val - c2 * K1_A2_val.
  pose r2 := p1 - p2.

  have hc1_bd : 0 <= c1 < W2.
  - have hnum : 0 <= k * K1_G1_val + pow2_383 < W2 * pow2_384 by smt().
    smt(divz_ge0 ltz_divLR).
  have hc2_bd : 0 <= c2 < W2.
  - have hnum : 0 <= k * K1_G2_val + pow2_383 < W2 * pow2_384 by smt().
    smt(divz_ge0 ltz_divLR).
  have hp1_bd : 0 <= p1 < W4.
  - rewrite /p1; have : c1 < W2 by smt().
    have : 0 <= K1_MB1_val < W2 by done.
    smt().
  have hp2_bd : 0 <= p2 < W4.
  - rewrite /p2; have : c2 < W2 by smt().
    have : 0 <= K1_B2_val < W2 by done.
    smt().

  pose d1 := pow2_384 * c1 - k * K1_G1_val.
  pose d2 := pow2_384 * c2 - k * K1_G2_val.
  have hd1_bd : -pow2_383 <= d1 <= pow2_383.
  - have hq := divz_eq (k * K1_G1_val + pow2_383) pow2_384.
    have hr := modz_cmp (k * K1_G1_val + pow2_383) pow2_384 pow2_384_pos.
    rewrite /d1 /c1; smt().
  have hd2_bd : -pow2_383 <= d2 <= pow2_383.
  - have hq := divz_eq (k * K1_G2_val + pow2_383) pow2_384.
    have hr := modz_cmp (k * K1_G2_val + pow2_383) pow2_384 pow2_384_pos.
    rewrite /d2 /c2; smt().

  pose e1 := pow2_384 * K1_B2_val - N_K1_val * K1_G1_val.
  pose e2 := pow2_384 * K1_MB1_val - N_K1_val * K1_G2_val.
  pose c_k1 := K1_A1_val * e1 + K1_A2_val * e2.
  have hid1 : pow2_384 * N_K1_val * r1 =
              k * c_k1 - K1_A1_val * N_K1_val * d1 - K1_A2_val * N_K1_val * d2.
  - have hzero : N_K1_val - K1_A1_val * K1_B2_val - K1_A2_val * K1_MB1_val = 0 by smt(K1_A1_B2_det).
    have hdiff : pow2_384 * N_K1_val * r1 -
                 (k * c_k1 - K1_A1_val * N_K1_val * d1 - K1_A2_val * N_K1_val * d2) =
                 pow2_384 * k * (N_K1_val - K1_A1_val * K1_B2_val - K1_A2_val * K1_MB1_val)
      by rewrite /r1 /c_k1 /e1 /e2 /d1 /d2; ring.
    rewrite hzero mulr0 in hdiff; smt().

  pose c_k2 := K1_MB1_val * N_K1_val * K1_G1_val - K1_B2_val * N_K1_val * K1_G2_val.
  have hid2 : pow2_384 * N_K1_val * r2 =
              k * c_k2 + K1_MB1_val * N_K1_val * d1 - K1_B2_val * N_K1_val * d2.
  - rewrite /r2 /p1 /p2 /c_k2 /d1 /d2; ring.

  have hr1_hn : `|r1| <= K1_HN_val.
  - have hbound : `|k * c_k1 - K1_A1_val * N_K1_val * d1 - K1_A2_val * N_K1_val * d2| <= pow2_384 * N_K1_val * K1_HN_val.
    + smt().
    smt().
  have hr1_w2 : `|r1| < W2.
  - have hbound : `|k * c_k1 - K1_A1_val * N_K1_val * d1 - K1_A2_val * N_K1_val * d2| < pow2_384 * N_K1_val * W2.
    + smt().
    smt().
  have hr2_w2 : `|r2| < W2.
  - have hbound : `|k * c_k2 + K1_MB1_val * N_K1_val * d1 - K1_B2_val * N_K1_val * d2| < pow2_384 * N_K1_val * W2.
    + smt().
    smt().

  pose q1 := (K1_A1_val - K1_MB1_val * K1_LAM_val) %/ N_K1_val.
  pose q2 := (K1_A2_val + K1_B2_val * K1_LAM_val) %/ N_K1_val.
  have hq1 : K1_A1_val - K1_MB1_val * K1_LAM_val = q1 * N_K1_val.
  - by rewrite /q1; smt(divz_eq K1_A1_cong).
  have hq2 : K1_A2_val + K1_B2_val * K1_LAM_val = q2 * N_K1_val.
  - by rewrite /q2; smt(divz_eq K1_A2_cong).
  have hlin_id : r1 + r2 * K1_LAM_val = k + (-c1 * q1 - c2 * q2) * N_K1_val.
  - have hdiff : r1 + r2 * K1_LAM_val - k =
                 -c1 * (K1_A1_val - K1_MB1_val * K1_LAM_val) -
                  c2 * (K1_A2_val + K1_B2_val * K1_LAM_val)
      by rewrite /r1 /r2 /p1 /p2; ring.
    rewrite hq1 hq2 in hdiff; smt().
  have hcong : (r1 + r2 * K1_LAM_val) %% N_K1_val = k %% N_K1_val.
  - by rewrite hlin_id modzMDr.

  pose neg2 := (p1 < p2).
  pose abs2 := if neg2 then p2 - p1 else p1 - p2.
  pose r2_lam := (abs2 * K1_LAM_val) %% N_K1_val.
  pose r1_mod := (if neg2 then k + r2_lam else k - r2_lam) %% N_K1_val.
  pose neg1 := (K1_HN_val < r1_mod).
  pose abs1 := if neg1 then (0 - r1_mod) %% N_K1_val else r1_mod.

  have hs2 : (if neg2 then -abs2 else abs2) = r2 by rewrite /neg2 /abs2 /r2; smt().
  have habs2 : abs2 = `|r2| by rewrite /abs2 /r2; smt().

  have hr1_eq_mod : r1_mod = r1 %% N_K1_val.
  - have hdiv := divz_eq (abs2 * K1_LAM_val) N_K1_val.
    pose q := (abs2 * K1_LAM_val) %/ N_K1_val.
    have hsplit : abs2 * K1_LAM_val = r2_lam + q * N_K1_val by move: hdiv; rewrite -/r2_lam -/q; smt().
    have ->: (if neg2 then k + r2_lam else k - r2_lam) %% N_K1_val =
             r1 %% N_K1_val.
    + have heq_lin : (if neg2 then k + r2_lam else k - r2_lam) =
                     r1 + (c1 * q1 + c2 * q2 + (if neg2 then -q else q)) * N_K1_val.
      * case: (neg2 = true) => [h | h]; move: hs2 hlin_id hsplit; rewrite ?h //=; smt().
      by rewrite heq_lin modzMDr.
    done.

  have hr1_bds : r1_mod = (if r1 < 0 then N_K1_val + r1 else r1).
  - rewrite hr1_eq_mod.
    case: (r1 < 0) => hr1n; last by rewrite modz_small; smt().
    have ->: r1 = (r1 + N_K1_val) + (-1) * N_K1_val by ring.
    by rewrite modzMDr modz_small; smt().

  have hneg1_iff : neg1 <=> r1 < 0 by rewrite /neg1 hr1_bds; smt().
  have habs1 : abs1 = `|r1|.
  - case: (r1 < 0) => hr1n; last by rewrite /abs1; smt().
    have h1 : abs1 = (0 - (N_K1_val + r1)) %% N_K1_val by rewrite /abs1 hr1_bds; smt().
    have h2 : (0 - (N_K1_val + r1)) %% N_K1_val = -r1.
    + have ->: 0 - (N_K1_val + r1) = (-r1) + (-1) * N_K1_val by ring.
      by rewrite modzMDr modz_small; smt().
    by rewrite h1 h2; smt().
  have hs1 : (if neg1 then -abs1 else abs1) = r1 by smt().

  split; [exact hc1_bd | split; [exact hc2_bd | split; [exact hp1_bd | split; [exact hp2_bd |]]]].
  split; [exact hr2_w2 | split; [exact hr1_w2 | split; [exact hr1_hn | split; [exact habs2 |]]]].
  split; [exact habs1 | split; [smt(modz_cmp) | split; [smt(modz_cmp) | split; [exact hs2 |]]]].
  split; [exact hs1 | rewrite hs1 hs2 hcong modz_small; smt()].
qed.

(* ============================================================================ *)
(* 5. Jacobian, Global-Z, and Co-Z Elliptic Curve Formulas over F_p             *)
(* ============================================================================ *)

op k1_jac_to_pt (x y z : K1.Fp.zmod) : K1.pt =
  if z = K1.Fp.zero then ECInf else ECAff (x / (z * z)) (y / (z * z * z)).

op k1_jac_zg (x y z zg : K1.Fp.zmod) : K1.pt =
  k1_jac_to_pt x y (z * zg).

lemma fp_frac_eq (a b c d : K1.Fp.zmod) :
  b <> K1.Fp.zero => d <> K1.Fp.zero => a * d = c * b => a / b = c / d.
proof.
  move=> hb hd heq.
  have hbd : b * d <> K1.Fp.zero by exact (mulf_neq0 b d hb hd).
  apply (mulfI (b * d) hbd).
  have hL : (b * d) * (a / b) = a * d.
  - have ->: (b * d) * (a / b) = (b * inv b) * (a * d) by ring.
    by rewrite (mulfV b hb) mul1r.
  have hR : (b * d) * (c / d) = c * b.
  - have ->: (b * d) * (c / d) = (d * inv d) * (c * b) by ring.
    by rewrite (mulfV d hd) mul1r.
  by rewrite hL hR heq.
qed.

lemma fp_inv_neq0 (x : K1.Fp.zmod) :
  x <> K1.Fp.zero => inv x <> K1.Fp.zero.
proof.
  move=> hx; case: (inv x = K1.Fp.zero) => [hi | //].
  have h0 : x * inv x = K1.Fp.zero by rewrite hi mulr0.
  by rewrite (mulfV x hx) in h0; move: h0; exact oner_neq0.
qed.

lemma k1_jac_rescale (x y z s : K1.Fp.zmod) :
  s <> K1.Fp.zero =>
  k1_jac_to_pt (x * (s * s)) (y * (s * s * s)) (z * s) = k1_jac_to_pt x y z.
proof.
  move=> hs; rewrite /k1_jac_to_pt.
  case: (z = K1.Fp.zero) => hz.
  - by rewrite hz mul0r ifT.
  - have hzs : z * s <> K1.Fp.zero by exact (mulf_neq0 z s hz hs).
    rewrite {1}ifF; first exact hzs.
    have hzx : (z * s) * (z * s) <> K1.Fp.zero by exact (mulf_neq0 _ _ hzs hzs).
    have hz2 : z * z <> K1.Fp.zero by exact (mulf_neq0 _ _ hz hz).
    have hzy : (z * s) * (z * s) * (z * s) <> K1.Fp.zero by exact (mulf_neq0 _ _ hzx hzs).
    have hz3 : z * z * z <> K1.Fp.zero by exact (mulf_neq0 _ _ hz2 hz).
    have hx : (x * (s * s)) / ((z * s) * (z * s)) = x / (z * z) by apply (fp_frac_eq _ _ _ _ hzx hz2); ring.
    have hy : (y * (s * s * s)) / ((z * s) * (z * s) * (z * s)) = y / (z * z * z) by apply (fp_frac_eq _ _ _ _ hzy hz3); ring.
    by rewrite hx hy.
qed.

lemma k1_jac_phi (x y z zg : K1.Fp.zmod) :
  k1_phi (k1_jac_zg x y z zg) = k1_jac_zg (k1_beta * x) y z zg.
proof.
  rewrite /k1_jac_zg /k1_jac_to_pt.
  case: (z * zg = K1.Fp.zero) => //= hnz.
  have ->: k1_beta * (x / (z * zg * (z * zg))) = (k1_beta * x) / (z * zg * (z * zg)) by ring.
  done.
qed.

lemma k1_jac_neg (x y z zg : K1.Fp.zmod) :
  K1.ec_neg (k1_jac_zg x y z zg) = k1_jac_zg x (-y) z zg.
proof.
  rewrite /k1_jac_zg /k1_jac_to_pt.
  case: (z * zg = K1.Fp.zero) => //= hnz.
  by rewrite mulNr.
qed.

lemma k1_jac_dbl_fp_spec (x y z zg l : K1.Fp.zmod) :
  z <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  K1.on_curve (k1_jac_zg x y z zg) =>
  K1.f2 * l = K1.f3 * x * x =>
  let s = y * y in
  let s2 = s * s in
  let t = x * s in
  let z3 = y * z in
  let x3 = l * l - K1.f2 * t in
  let y3 = l * (t - x3) - s2 in
  z3 <> K1.Fp.zero /\
  k1_jac_zg x3 y3 z3 zg = K1.ec_dbl (k1_jac_zg x y z zg).
proof.
  move=> hz hzg hon hl /=.
  have hze : z * zg <> K1.Fp.zero by exact (mulf_neq0 z zg hz hzg).
  have hP : k1_jac_zg x y z zg = ECAff (x / ((z * zg) * (z * zg))) (y / ((z * zg) * (z * zg) * (z * zg)))
    by rewrite /k1_jac_zg /k1_jac_to_pt ifF.
  have hon' : K1.on_curve (ECAff (x / ((z * zg) * (z * zg))) (y / ((z * zg) * (z * zg) * (z * zg))))
    by rewrite -hP.
  have hpy_nz := K1.aff_y_neq0 _ _ hon'.
  have hy_nz : y <> K1.Fp.zero.
  - case: (y = K1.Fp.zero) => // hy0; move: hpy_nz; by rewrite hy0 mul0r.
  have hz3_nz : y * z <> K1.Fp.zero by exact (mulf_neq0 y z hy_nz hz).
  split; [exact hz3_nz |].
  pose ze := z * zg.
  pose z2 := ze * ze.
  pose z3e := ze * ze * ze.
  have hz2_nz : z2 <> K1.Fp.zero by exact (mulf_neq0 ze ze hze hze).
  have hz3e_nz : z3e <> K1.Fp.zero by exact (mulf_neq0 z2 ze hz2_nz hze).
  have hz_new : (y * z) * zg <> K1.Fp.zero by exact (mulf_neq0 _ _ hz3_nz hzg).
  have hze_eq : (y * z) * zg = y * ze by rewrite /ze; ring.

  have hlam : K1.line_slope (x / z2) (y / z3e) (x / z2) (y / z3e) = l / ((y * z) * zg).
  - rewrite /K1.line_slope /= K1_a_eq0 addr0.
    have hden : K1.f2 * (y / z3e) <> K1.Fp.zero by exact (mulf_neq0 _ _ K1.f2_neq0 hpy_nz).
    apply (fp_frac_eq _ _ _ _ hden hz_new).
    have ->: K1.f3 * (x / z2) * (x / z2) * ((y * z) * zg) =
             (K1.f3 * x * x) * (y * ze) * (inv z2 * inv z2)
      by rewrite /ze; ring.
    rewrite -hl.
    have ->: K1.f2 * l * (y * ze) * (inv z2 * inv z2) =
             (K1.f2 * l * (y * ze) * (inv z2 * inv z2)) * (z3e * inv z3e)
      by rewrite (mulfV z3e hz3e_nz) mulr1.
    have ->: K1.f2 * l * (y * ze) * (inv z2 * inv z2) * (z3e * inv z3e) =
             l * (K1.f2 * (y * inv z3e)) * (z2 * inv z2) * (z2 * inv z2)
      by rewrite /z2 /z3e; ring.
    by rewrite (mulfV z2 hz2_nz) !mulr1.

  rewrite hP /k1_jac_zg /K1.ec_dbl /k1_jac_to_pt ifF; first exact hz_new.
  rewrite /=.
  have hnodbl : y / (z * zg * (z * zg) * (z * zg)) <> - (y / (z * zg * (z * zg) * (z * zg))).
  - case: (y / (z * zg * (z * zg) * (z * zg)) = - (y / (z * zg * (z * zg) * (z * zg)))) => [hneg | //].
    have h2y : K1.f2 * (y / (z * zg * (z * zg) * (z * zg))) = K1.Fp.zero.
    + rewrite /K1.f2; have ->: (K1.Fp.one + K1.Fp.one) * (y / (z * zg * (z * zg) * (z * zg))) =
                               (y / (z * zg * (z * zg) * (z * zg))) + (y / (z * zg * (z * zg) * (z * zg))) by ring.
      by rewrite {2}hneg addrN.
    by move: h2y; rewrite mulf_eq0 K1.f2_neq0 hpy_nz.
  rewrite ifF; first exact hnodbl.
  rewrite /z3e /z2 /ze in hlam.
  rewrite /= hlam.
  have hzn2 : ((y * z) * zg) * ((y * z) * zg) <> K1.Fp.zero by exact (mulf_neq0 _ _ hz_new hz_new).
  have hzn3 : ((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg) <> K1.Fp.zero by exact (mulf_neq0 _ _ hzn2 hz_new).
  have hx3_eq : (l * l - K1.f2 * (x * (y * y))) / (((y * z) * zg) * ((y * z) * zg)) =
                l / ((y * z) * zg) * (l / ((y * z) * zg)) - x / z2 - x / z2.
  - apply (mulfI _ hzn2).
    have ->: (((y * z) * zg) * ((y * z) * zg)) * ((l * l - K1.f2 * (x * (y * y))) / (((y * z) * zg) * ((y * z) * zg))) =
             (((y * z) * zg) * ((y * z) * zg) * inv (((y * z) * zg) * ((y * z) * zg))) * (l * l - K1.f2 * (x * (y * y))) by ring.
    rewrite (mulfV _ hzn2) mul1r.
    have ->: (((y * z) * zg) * ((y * z) * zg)) * (l / ((y * z) * zg) * (l / ((y * z) * zg)) - x / z2 - x / z2) =
             (l * l) * (((y * z) * zg) * inv ((y * z) * zg)) * (((y * z) * zg) * inv ((y * z) * zg))
             - K1.f2 * (x * (y * y)) * (z2 * inv z2)
      by rewrite hze_eq /z2 /K1.f2; ring.
    by rewrite (mulfV _ hz_new) (mulfV _ hz2_nz) !mulr1.
  have hy3_eq : (l * (x * (y * y) - (l * l - K1.f2 * (x * (y * y)))) - (y * y) * (y * y)) / (((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg)) =
                l / ((y * z) * zg) * (x / z2 - (l / ((y * z) * zg) * (l / ((y * z) * zg)) - x / z2 - x / z2)) - y / z3e.
  - rewrite -hx3_eq.
    apply (mulfI _ hzn3).
    have ->: (((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg)) * ((l * (x * (y * y) - (l * l - K1.f2 * (x * (y * y)))) - (y * y) * (y * y)) / (((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg))) =
             ((((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg)) * inv (((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg))) * (l * (x * (y * y) - (l * l - K1.f2 * (x * (y * y)))) - (y * y) * (y * y)) by ring.
    rewrite (mulfV _ hzn3) mul1r.
    have ->: (((y * z) * zg) * ((y * z) * zg) * ((y * z) * zg)) *
             (l / ((y * z) * zg) * (x / z2 - (l * l - K1.f2 * (x * (y * y))) / (((y * z) * zg) * ((y * z) * zg))) - y / z3e) =
             l * (((y * z) * zg) * inv ((y * z) * zg)) * (x * (y * y) * (z2 * inv z2) - (l * l - K1.f2 * (x * (y * y))) * ((((y * z) * zg) * ((y * z) * zg)) * inv (((y * z) * zg) * ((y * z) * zg))))
             - (y * y) * (y * y) * (z3e * inv z3e)
      by rewrite hze_eq /z2 /z3e; ring.
    by rewrite (mulfV _ hz_new) (mulfV _ hz2_nz) (mulfV _ hzn2) (mulfV _ hz3e_nz) !mulr1.
  by rewrite hx3_eq hy3_eq.
qed.

lemma k1_jac_madd_fp_spec (x1 y1 z1 qx qy zg : K1.Fp.zmod) (zsc : bool) :
  z1 <> K1.Fp.zero =>
  zg <> K1.Fp.zero =>
  let P = k1_jac_zg x1 y1 z1 zg in
  let Q = if zsc then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg in
  K1.on_curve P =>
  K1.on_curve Q =>
  let az = if zsc then z1 * zg else z1 in
  let az2 = az * az in
  let h = qx * az2 - x1 in
  let rr = qy * az * az2 - y1 in
  (h = K1.Fp.zero /\ rr = K1.Fp.zero => K1.ec_add P Q = K1.ec_dbl P) /\
  (h = K1.Fp.zero /\ rr <> K1.Fp.zero => K1.ec_add P Q = ECInf) /\
  (h <> K1.Fp.zero =>
    let hh = h * h in
    let hhh = h * hh in
    let v = x1 * hh in
    let z3 = z1 * h in
    let x3 = rr * rr - hhh - K1.f2 * v in
    let y3 = rr * (v - x3) - y1 * hhh in
    z3 <> K1.Fp.zero /\ k1_jac_zg x3 y3 z3 zg = K1.ec_add P Q).
proof.
  move=> hz1 hzg /= honP honQ.
  have hze : z1 * zg <> K1.Fp.zero by exact (mulf_neq0 z1 zg hz1 hzg).
  have hzg2 : zg * zg <> K1.Fp.zero by exact (mulf_neq0 zg zg hzg hzg).
  have hzg3 : zg * zg * zg <> K1.Fp.zero by exact (mulf_neq0 _ _ hzg2 hzg).
  pose ze := z1 * zg.
  pose z2 := ze * ze.
  pose z3e := ze * ze * ze.
  have hz2_nz : z2 <> K1.Fp.zero by exact (mulf_neq0 ze ze hze hze).
  have hz3_nz : z3e <> K1.Fp.zero by exact (mulf_neq0 z2 ze hz2_nz hze).
  pose px1 := x1 / z2.
  pose py1 := y1 / z3e.
  have hP : k1_jac_zg x1 y1 z1 zg = ECAff px1 py1
    by rewrite /k1_jac_zg /k1_jac_to_pt ifF 1:hze.
  pose az := if zsc then ze else z1.
  have haz_nz : az <> K1.Fp.zero.
  - rewrite /az; case: (zsc = true) => [-> /= | hzsc]; [exact hze |].
    by have ->: zsc = false by smt().
  pose az2 := az * az.
  pose qx' := qx * az2 / z2.
  pose qy' := qy * az * az2 / z3e.
  have hQ : (if zsc then ECAff qx qy else k1_jac_zg qx qy K1.Fp.one zg) = ECAff qx' qy'.
  - case: (zsc = true) => [hzsc | hzsc]; [rewrite hzsc /= | have hzf : zsc = false by smt()].
    + rewrite /qx' /qy' /az2 /az hzsc /=.
      have h1 : qx * (ze * ze) / z2 = qx.
      * have ->: qx * (ze * ze) / z2 = qx * (z2 * inv z2) by rewrite /z2; ring.
        by rewrite (mulfV z2 hz2_nz) mulr1.
      have h2 : qy * ze * (ze * ze) / z3e = qy.
      * have ->: qy * ze * (ze * ze) / z3e = qy * (z3e * inv z3e) by rewrite /z3e; ring.
        by rewrite (mulfV z3e hz3_nz) mulr1.
      by rewrite h1 h2.
    + rewrite hzf /= /k1_jac_zg /k1_jac_to_pt mul1r ifF; first exact hzg.
      rewrite /qx' /qy' /az2 /az hzf /=.
      have h1 : qx / (zg * zg) = qx * (z1 * z1) / z2
        by apply (fp_frac_eq _ _ _ _ hzg2 hz2_nz); rewrite /z2 /ze; ring.
      have h2 : qy / (zg * zg * zg) = qy * z1 * (z1 * z1) / z3e
        by apply (fp_frac_eq _ _ _ _ hzg3 hz3_nz); rewrite /z3e /ze; ring.
      by rewrite h1 h2.

  pose h := qx * az2 - x1.
  pose rr := qy * az * az2 - y1.
  have hdx : qx' - px1 = h / z2 by rewrite /qx' /px1 /h; ring.
  have hdy : qy' - py1 = rr / z3e by rewrite /qy' /py1 /rr; ring.
  rewrite -/az -/az2 -/h -/rr.

  split.
  - move=> [hh0 hrr0].
    have hqx : qx' = px1 by rewrite -subr_eq0 hdx hh0 mul0r.
    have hqy : qy' = py1 by rewrite -subr_eq0 hdy hrr0 mul0r.
    by rewrite hP hQ hqx hqy /K1.ec_dbl.

  split.
  - move=> [hh0 hrrnz].
    have hqx : qx' = px1 by rewrite -subr_eq0 hdx hh0 mul0r.
    have hqy : qy' <> py1.
    + case: (qy' = py1) => // heq.
      have h0 : rr / z3e = K1.Fp.zero by rewrite -hdy heq subrr.
      by move: h0; rewrite mulf_eq0 (fp_inv_neq0 z3e hz3_nz) hrrnz.
    have honP' : K1.on_curve (ECAff px1 py1) by rewrite -hP.
    have honQ' : K1.on_curve (ECAff qx' qy') by rewrite -hQ.
    have hy2 : (qy' - py1) * (qy' + py1) = K1.Fp.zero.
    + have ->: (qy' - py1) * (qy' + py1) = qy' * qy' - py1 * py1 by ring.
      move: honP' honQ'; rewrite !K1_on_curve_iff hqx => -> ->; ring.
    have hyopp : py1 = -qy'.
    + have hnz' : qy' - py1 <> K1.Fp.zero by rewrite subr_eq0; exact hqy.
      have hsum : qy' + py1 = K1.Fp.zero by apply (mulfI (qy' - py1) hnz'); rewrite mulr0; exact hy2.
      have ->: py1 = (qy' + py1) - qy' by ring.
      by rewrite hsum; ring.
    rewrite hP hQ /= ifT; first by rewrite hqx hyopp.
    done.

  move=> hnz /=.
  have hz3_new : z1 * h <> K1.Fp.zero by exact (mulf_neq0 z1 h hz1 hnz).
  split; [exact hz3_new |].
  have hqx_neq : px1 <> qx'.
  - case: (px1 = qx') => // heq.
    have h0 : h / z2 = K1.Fp.zero by rewrite -hdx -heq subrr.
    by move: h0; rewrite mulf_eq0 (fp_inv_neq0 z2 hz2_nz) hnz.
  have hzn : (z1 * h) * zg <> K1.Fp.zero by exact (mulf_neq0 _ _ hz3_new hzg).
  have hzn_eq : (z1 * h) * zg = h * ze by rewrite /ze; ring.
  have hlam : K1.line_slope px1 py1 qx' qy' = rr / ((z1 * h) * zg).
  - rewrite /K1.line_slope ifF; first exact hqx_neq.
    rewrite hdy hdx hzn_eq.
    have hhd : h / z2 <> K1.Fp.zero by exact (mulf_neq0 _ _ hnz (fp_inv_neq0 z2 hz2_nz)).
    have hhz : h * ze <> K1.Fp.zero by exact (mulf_neq0 h ze hnz hze).
    apply (fp_frac_eq _ _ _ _ hhd hhz).
    have ->: (rr / z3e) * (h * ze) = rr * (h * (ze * inv z3e)) by ring.
    have ->: rr * (h / z2) = rr * (h * inv z2) by ring.
    congr; apply (mulfI z3e hz3_nz); apply (mulfI z2 hz2_nz).
    have ->: z2 * (z3e * (h * (ze * inv z3e))) = z2 * (z3e * inv z3e) * h * ze by ring.
    rewrite (mulfV z3e hz3_nz) mulr1.
    have ->: z2 * (z3e * (h * inv z2)) = z3e * (z2 * inv z2) * h by ring.
    rewrite (mulfV z2 hz2_nz) mulr1 /z2 /z3e; ring.

  have hnop : ! (px1 = qx' /\ py1 = -qy') by rewrite hqx_neq.
  rewrite hP hQ /k1_jac_zg /k1_jac_to_pt ifF; first exact hzn.
  rewrite /= ifF; first exact hnop.
  rewrite /= hlam.
  have hzn2 : ((z1 * h) * zg) * ((z1 * h) * zg) <> K1.Fp.zero by exact (mulf_neq0 _ _ hzn hzn).
  have hzn3 : ((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg) <> K1.Fp.zero by exact (mulf_neq0 _ _ hzn2 hzn).
  have hqx'_eq : qx' = (x1 + h) / z2 by rewrite /h /qx'; ring.
  pose x3 := rr * rr - h * (h * h) - K1.f2 * (x1 * (h * h)).
  have hx3_eq : x3 / (((z1 * h) * zg) * ((z1 * h) * zg)) =
                rr / ((z1 * h) * zg) * (rr / ((z1 * h) * zg)) - px1 - qx'.
  - apply (mulfI _ hzn2).
    have ->: (((z1 * h) * zg) * ((z1 * h) * zg)) * (x3 / (((z1 * h) * zg) * ((z1 * h) * zg))) =
             ((((z1 * h) * zg) * ((z1 * h) * zg)) * inv (((z1 * h) * zg) * ((z1 * h) * zg))) * x3 by ring.
    rewrite (mulfV _ hzn2) mul1r hqx'_eq /px1.
    have ->: (((z1 * h) * zg) * ((z1 * h) * zg)) * (rr / ((z1 * h) * zg) * (rr / ((z1 * h) * zg)) - x1 / z2 - (x1 + h) / z2) =
             (rr * rr) * (((z1 * h) * zg) * inv ((z1 * h) * zg)) * (((z1 * h) * zg) * inv ((z1 * h) * zg))
             - (K1.f2 * (x1 * (h * h)) + h * (h * h)) * (z2 * inv z2)
      by rewrite hzn_eq /z2 /K1.f2; ring.
    rewrite (mulfV _ hzn) (mulfV _ hz2_nz) !mulr1 /x3; ring.
  have hy3_eq : (rr * (x1 * (h * h) - x3) - y1 * (h * (h * h))) / (((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg)) =
                rr / ((z1 * h) * zg) * (px1 - (rr / ((z1 * h) * zg) * (rr / ((z1 * h) * zg)) - px1 - qx')) - py1.
  - rewrite -hx3_eq.
    apply (mulfI _ hzn3).
    have ->: (((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg)) * ((rr * (x1 * (h * h) - x3) - y1 * (h * (h * h))) / (((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg))) =
             ((((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg)) * inv (((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg))) * (rr * (x1 * (h * h) - x3) - y1 * (h * (h * h))) by ring.
    rewrite (mulfV _ hzn3) mul1r /px1 /py1.
    have ->: (((z1 * h) * zg) * ((z1 * h) * zg) * ((z1 * h) * zg)) *
             (rr / ((z1 * h) * zg) * (x1 / z2 - x3 / (((z1 * h) * zg) * ((z1 * h) * zg))) - y1 / z3e) =
             rr * (((z1 * h) * zg) * inv ((z1 * h) * zg)) * (x1 * (h * h) * (z2 * inv z2) - x3 * ((((z1 * h) * zg) * ((z1 * h) * zg)) * inv (((z1 * h) * zg) * ((z1 * h) * zg))))
             - y1 * (h * (h * h)) * (z3e * inv z3e)
      by rewrite hzn_eq /z2 /z3e; ring.
    by rewrite (mulfV _ hzn) (mulfV _ hz2_nz) (mulfV _ hzn2) (mulfV _ hz3_nz) !mulr1.
  by rewrite -/x3 hx3_eq hy3_eq.
qed.

lemma k1_coz_init_fp_spec (qx qy l : K1.Fp.zmod) :
  K1.on_curve (ECAff qx qy) =>
  K1.f2 * l = K1.f3 * qx * qx =>
  let s = qy * qy in
  let s2 = s * s in
  let t = qx * s in
  let dx = l * l - K1.f2 * t in
  let dy = l * (t - dx) - s2 in
  qy <> K1.Fp.zero /\
  k1_jac_to_pt t s2 qy = ECAff qx qy /\
  k1_jac_to_pt dx dy qy = K1.ec_dbl (ECAff qx qy).
proof.
  move=> hon hl /=.
  have hqy : qy <> K1.Fp.zero by exact (K1.aff_y_neq0 qx qy hon).
  have h1 : K1.Fp.one <> K1.Fp.zero by exact oner_neq0.
  have h1inv : inv K1.Fp.one = K1.Fp.one.
  - by apply (mulfI K1.Fp.one h1); rewrite (mulfV K1.Fp.one h1) mulr1.
  have hQ_jac : k1_jac_zg qx qy K1.Fp.one K1.Fp.one = ECAff qx qy.
  - rewrite /k1_jac_zg /k1_jac_to_pt !mulr1 ifF; first exact h1.
    by rewrite h1inv !mulr1.
  have hon_jac : K1.on_curve (k1_jac_zg qx qy K1.Fp.one K1.Fp.one) by rewrite hQ_jac.
  have [hz3 hdbl] := k1_jac_dbl_fp_spec qx qy K1.Fp.one K1.Fp.one l h1 h1 hon_jac hl.
  split; [exact hqy | split].
  - have ->: ECAff qx qy = k1_jac_to_pt qx qy K1.Fp.one.
    + rewrite /k1_jac_to_pt ifF; first exact h1.
      by rewrite !mulr1 h1inv !mulr1.
    have hres := k1_jac_rescale qx qy K1.Fp.one qy hqy.
    have ->: (qy * qy) * (qy * qy) = qy * (qy * qy * qy) by ring.
    by move: hres; rewrite mul1r => <-.
  - by move: hdbl; rewrite hQ_jac /k1_jac_zg !mulr1.
qed.

lemma k1_coz_fwd_fp_spec (px py dx dy z : K1.Fp.zmod) :
  z <> K1.Fp.zero =>
  K1.on_curve (k1_jac_to_pt px py z) =>
  K1.on_curve (k1_jac_to_pt dx dy z) =>
  dx <> px =>
  let h = dx - px in
  let rr = dy - py in
  let hh = h * h in
  let hhh = h * hh in
  let u1 = px * hh in
  let s1 = py * hhh in
  let px' = rr * rr - hhh - K1.f2 * u1 in
  let py' = (u1 - px') * rr - s1 in
  let dx' = u1 + hhh in
  let dy' = dy * hhh in
  h <> K1.Fp.zero /\
  z * h <> K1.Fp.zero /\
  k1_jac_to_pt u1 s1 (z * h) = k1_jac_to_pt px py z /\
  k1_jac_to_pt dx' dy' (z * h) = k1_jac_to_pt dx dy z /\
  k1_jac_to_pt px' py' (z * h) = K1.ec_add (k1_jac_to_pt px py z) (k1_jac_to_pt dx dy z).
proof.
  move=> hz honP honD hneq /=.
  have hnz : dx - px <> K1.Fp.zero by rewrite subr_eq0.
  have hzh : z * (dx - px) <> K1.Fp.zero by exact (mulf_neq0 z _ hz hnz).
  split; [exact hnz | split; [exact hzh |]].
  split.
  - have h1 : px * ((dx - px) * (dx - px)) = px * ((dx - px) * (dx - px)) by ring.
    have h2 : py * ((dx - px) * ((dx - px) * (dx - px))) = py * ((dx - px) * (dx - px) * (dx - px)) by ring.
    rewrite h2; exact (k1_jac_rescale px py z (dx - px) hnz).
  split.
  - have ->: px * ((dx - px) * (dx - px)) + (dx - px) * ((dx - px) * (dx - px)) =
             dx * ((dx - px) * (dx - px)) by ring.
    have ->: dy * ((dx - px) * ((dx - px) * (dx - px))) = dy * ((dx - px) * (dx - px) * (dx - px)) by ring.
    exact (k1_jac_rescale dx dy z (dx - px) hnz).
  - pose Q := k1_jac_to_pt dx dy z.
    have hD_aff : Q = ECAff (dx / (z * z)) (dy / (z * z * z))
      by rewrite /Q /k1_jac_to_pt ifF 1:hz.
    have hdx_eq : dx / (z * z) * (z * z) - px = dx - px.
    + have hz2 : z * z <> K1.Fp.zero by exact (mulf_neq0 z z hz hz).
      have ->: dx / (z * z) * (z * z) = dx * (inv (z * z) * (z * z)) by ring.
      by rewrite (mulrC (inv (z * z)) (z * z)) (mulfV _ hz2) mulr1.
    have hdy_eq : dy / (z * z * z) * z * (z * z) - py = dy - py.
    + have hz2 : z * z <> K1.Fp.zero by exact (mulf_neq0 z z hz hz).
      have hz3 : z * z * z <> K1.Fp.zero by exact (mulf_neq0 _ _ hz2 hz).
      have ->: dy / (z * z * z) * z * (z * z) = dy * (inv (z * z * z) * (z * z * z)) by ring.
      by rewrite (mulrC (inv (z * z * z)) _) (mulfV _ hz3) mulr1.
    have honD_aff : dy / (z * z * z) * (dy / (z * z * z)) =
                    dx / (z * z) * (dx / (z * z)) * (dx / (z * z)) + K1.a * (dx / (z * z)) + K1.b
      by move: honD; rewrite -/Q hD_aff.
    have hm := k1_jac_madd_fp_spec px py z (dx / (z * z)) (dy / (z * z * z)) K1.Fp.one true hz oner_neq0.
    move: hm; rewrite /= /k1_jac_zg !mulr1 -hD_aff /Q => hm.
    have hm' := hm honP honD_aff.
    rewrite hdx_eq hdy_eq in hm'.
    have [_ [_ hm3]] := hm'.
    have [_ heq] := hm3 hnz.
    have hy_eq : ((px * ((dx - px) * (dx - px)) -
                  ((dy - py) * (dy - py) - (dx - px) * ((dx - px) * (dx - px)) -
                   K1.f2 * (px * ((dx - px) * (dx - px))))) * (dy - py) -
                  py * ((dx - px) * ((dx - px) * (dx - px)))) =
                 ((dy - py) * (px * ((dx - px) * (dx - px)) -
                  ((dy - py) * (dy - py) - (dx - px) * ((dx - px) * (dx - px)) -
                   K1.f2 * (px * ((dx - px) * (dx - px))))) -
                  py * ((dx - px) * ((dx - px) * (dx - px)))) by ring.
    by rewrite hy_eq heq.
qed.

(* ============================================================================ *)
(* 6. wNAF Slices, g_tbl Layout, and Exported Signature Predicates              *)
(* ============================================================================ *)

op wnaf_slice (w : W16.t Array132.t) (lo n : int) : int =
  BIA.bigi predT (fun j => W16.to_sint w.[lo + j] * exp 2 j) 0 n.

lemma wnaf_slice0 (w : W16.t Array132.t) (lo n : int) :
  n <= 0 => wnaf_slice w lo n = 0.
proof. by move=> hn; rewrite /wnaf_slice BIA.big_geq. qed.

lemma wnaf_slice_rcons (w : W16.t Array132.t) (lo n : int) :
  0 <= n =>
  wnaf_slice w lo (n + 1) = wnaf_slice w lo n + W16.to_sint w.[lo + n] * exp 2 n.
proof. by move=> hn; rewrite /wnaf_slice BIA.big_int_recr. qed.

lemma wnaf_slice_cons (w : W16.t Array132.t) (lo n : int) :
  0 <= n =>
  wnaf_slice w lo (n + 1) = W16.to_sint w.[lo] + 2 * wnaf_slice w (lo + 1) n.
proof.
  move=> hn; elim/intind: n hn => [|i hi ih].
  - by rewrite wnaf_slice_rcons // !wnaf_slice0 // addr0 expr0 /=; ring.
  - rewrite wnaf_slice_rcons 1:/# ih wnaf_slice_rcons // (_ : lo + 1 + i = lo + (i + 1)) 1:/# exprS //; ring.
qed.

lemma wnaf_slice_eq (w1 w2 : W16.t Array132.t) (lo n : int) :
  (forall j, lo <= j < lo + n => w1.[j] = w2.[j]) =>
  wnaf_slice w1 lo n = wnaf_slice w2 lo n.
proof.
  move=> heq; rewrite /wnaf_slice; apply BIA.eq_big_int => j hj /=.
  by rewrite heq 1:/#.
qed.

lemma w16_to_sint0 : W16.to_sint W16.zero = 0
  by rewrite W16.to_sintE W16.to_uint0 /W16.smod /=.

lemma wnaf_slice_pad0_aux (w : W16.t Array132.t) (lo m k : int) :
  0 <= m => 0 <= k =>
  (forall j, lo + m <= j < lo + (m + k) => w.[j] = W16.zero) =>
  wnaf_slice w lo (m + k) = wnaf_slice w lo m.
proof.
  move=> hm hk; elim/intind: k hk => [|i hi ih] hz.
  - by rewrite addr0.
  - rewrite addrA wnaf_slice_rcons 1:/# hz 1:/# w16_to_sint0 /= ih // => j hj; apply hz; smt().
qed.

lemma wnaf_slice_pad0 (w : W16.t Array132.t) (lo m n : int) :
  0 <= m <= n =>
  (forall j, lo + m <= j < lo + n => w.[j] = W16.zero) =>
  wnaf_slice w lo n = wnaf_slice w lo m.
proof.
  move=> [hm hmn] hz.
  have ->: n = m + (n - m) by ring.
  by apply (wnaf_slice_pad0_aux w lo m (n - m)) => //; [smt() | move=> j hj; apply hz; smt()].
qed.

lemma wnaf_slice_drop0 (w : W16.t Array132.t) (d a n : int) :
  0 <= d => d <= n =>
  (forall j, a <= j < a + d => w.[j] = W16.zero) =>
  exp 2 d * wnaf_slice w (a + d) (n - d) = wnaf_slice w a n.
proof.
  move=> hd0; elim/intind: d hd0 a n => [a n _ _ | i hi ih a n hin hz].
  - by rewrite expr0 /=; smt().
  - have ->: wnaf_slice w a n = 2 * wnaf_slice w (a + 1) (n - 1).
    + have hn1 : n = (n - 1) + 1 by ring.
      rewrite {1}hn1 wnaf_slice_cons; first by smt().
      rewrite (hz a _); first by smt().
      by rewrite w16_to_sint0 /=.
    have <-: exp 2 i * wnaf_slice w (a + 1 + i) (n - 1 - i) = wnaf_slice w (a + 1) (n - 1).
    + apply ih; [smt() | move=> j hj; apply hz; smt()].
    have ->: a + 1 + i = a + (i + 1) by ring.
    have ->: n - 1 - i = n - (i + 1) by ring.
    rewrite exprS 1:hi; ring.
qed.

lemma wnaf_slice_zero_skip (w : W16.t Array132.t) (lo hi max_len : int) :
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
  have ->: lo + 1 + (hi - lo - 1) = hi by ring.
  have ->: max_len - (lo + 1) - (hi - lo - 1) = max_len - hi by ring.
  have hh : hi - lo = (hi - lo - 1) + 1 by ring.
  rewrite {1}hh exprS 1:hd; ring.
qed.

lemma ptr_add_small64 (p : W64.t) (k : int) :
  0 <= k => W64.to_uint p + k < W =>
  W64.to_uint (p + W64.of_int k) = W64.to_uint p + k.
proof.
  move=> hk hlt.
  have hk_u : W64.to_uint (W64.of_int k) = k by rewrite W64.of_uintK W64_mod /W; smt(W64.to_uint_cmp).
  by rewrite W64.to_uintD_small; [rewrite hk_u W64_mod /W; smt() | rewrite hk_u].
qed.

op valid_ptr_gtbl (p : W64.t) : bool =
  W64.to_uint p + 196608 <= W.

op valid_k1_pub_gtbl (m : global_mem_t) (g_tbl : W64.t) : bool =
  forall t, 0 <= t < 2048 =>
    let gx = load4_val m (g_tbl + W64.of_int (64 * t)) in
    let gy = load4_val m (g_tbl + W64.of_int (64 * t + 32)) in
    let px = load4_val m (g_tbl + W64.of_int (131072 + 32 * t)) in
    0 <= gx < P_K1_val /\ 0 <= gy < P_K1_val /\ 0 <= px < P_K1_val /\
    K1.ec_mul (2 * t + 1) G_K1 = ECAff (K1.Fp.inzmod gx) (K1.Fp.inzmod gy) /\
    k1_phi (K1.ec_mul (2 * t + 1) G_K1) = ECAff (K1.Fp.inzmod px) (K1.Fp.inzmod gy).

lemma gtbl_off_base (g_tbl : W64.t) (t : int) :
  valid_ptr_gtbl g_tbl => 0 <= t < 2048 =>
  g_tbl + ((((W64.of_int (2 * t + 1) - W64.one) `>>` (W8.of_int 1)) `<<` (W8.of_int 6))) =
  g_tbl + W64.of_int (64 * t).
proof.
  move=> hv ht.
  have ->: W64.of_int (2 * t + 1) - W64.one = W64.of_int (2 * t).
  - apply W64.to_uint_eq; rewrite W64.to_uintB; first by rewrite W64.uleE !W64.of_uintK W64_mod /W; smt().
    by rewrite !W64.of_uintK W64_mod /W; smt().
  have ->: W64.of_int (2 * t) `>>` W8.of_int 1 = W64.of_int t.
  - by apply W64.to_uint_eq; rewrite W64.shr_div_le // expr1 !W64.of_uintK W64_mod /W /=; smt().
  have ->: W64.of_int t `<<` W8.of_int 6 = W64.of_int (64 * t).
  - by apply W64.to_uint_eq; rewrite W64.to_uint_shl // !W64.of_uintK W64_mod /W /=; smt().
  done.
qed.

lemma gtbl_off_phix (g_tbl : W64.t) (t : int) :
  valid_ptr_gtbl g_tbl => 0 <= t < 2048 =>
  ((((W64.of_int (2 * t + 1) - W64.one) `>>` (W8.of_int 1)) `<<` (W8.of_int 5)) + W64.of_int 131072 + g_tbl) =
  g_tbl + W64.of_int (131072 + 32 * t).
proof.
  move=> hv ht.
  have ->: W64.of_int (2 * t + 1) - W64.one = W64.of_int (2 * t).
  - apply W64.to_uint_eq; rewrite W64.to_uintB; first by rewrite W64.uleE !W64.of_uintK W64_mod /W; smt().
    by rewrite !W64.of_uintK W64_mod /W; smt().
  have ->: W64.of_int (2 * t) `>>` W8.of_int 1 = W64.of_int t.
  - by apply W64.to_uint_eq; rewrite W64.shr_div_le // expr1 !W64.of_uintK W64_mod /W /=; smt().
  have ->: W64.of_int t `<<` W8.of_int 5 = W64.of_int (32 * t).
  - by apply W64.to_uint_eq; rewrite W64.to_uint_shl // !W64.of_uintK W64_mod /W /=; smt().
  by apply W64.to_uint_eq; rewrite !W64.to_uintD !W64.of_uintK !W64_mod /W ?modzDml; smt(W64.to_uint_cmp).
qed.

op k1_ecdsa_valid (z r s qx qy : int) : bool =
  1 <= r < N_K1_val /\ 1 <= s < N_K1_val /\
  0 <= qx < P_K1_val /\ 0 <= qy < P_K1_val /\
  K1.on_curve (ECAff (K1.Fp.inzmod qx) (K1.Fp.inzmod qy)) /\
  exists s_inv rx ry,
    (s * s_inv) %% N_K1_val = 1 /\
    K1.ec_add
      (K1.ec_mul ((z %% N_K1_val) * s_inv) G_K1)
      (K1.ec_mul (r * s_inv) (ECAff (K1.Fp.inzmod qx) (K1.Fp.inzmod qy))) = ECAff rx ry /\
    K1.Fp.asint rx %% N_K1_val = r.

lemma k1_ecdsa_sinv_unique (s s1 s2 : int) :
  (s * s1) %% N_K1_val = 1 =>
  (s * s2) %% N_K1_val = 1 =>
  s1 %% N_K1_val = s2 %% N_K1_val.
proof.
  move=> hs1 hs2.
  have hd1 : N_K1_val %| (1 - s * s1) by rewrite dvdzE; smt().
  have hd2 : N_K1_val %| (1 - s * s2) by rewrite dvdzE; smt().
  have hd : N_K1_val %| (s1 - s2).
  - have ->: s1 - s2 = s1 * (1 - s * s2) - s2 * (1 - s * s1) by ring.
    by apply dvdzB; [apply dvdz_mull; exact hd2 | apply dvdz_mull; exact hd1].
  case/dvdzP: hd => q hq.
  have ->: s1 = s2 + q * N_K1_val by smt().
  exact modzMDr.
qed.

lemma k1_ecdsa_x_eq_iff (r : int) (rx : K1.Fp.zmod) :
  1 <= r < N_K1_val =>
  (K1.Fp.asint rx %% N_K1_val = r <=>
   rx = K1.Fp.inzmod r \/ (r < K1_PMN_val /\ rx = K1.Fp.inzmod (r + N_K1_val))).
proof.
  move=> [hr1 hrN].
  have hrg : 0 <= K1.Fp.asint rx < P_K1_val by exact K1.Fp.rg_asint.
  split.
  - move=> hmod.
    case: (K1.Fp.asint rx < N_K1_val) => hlt.
    + left; apply K1.Fp.asint_inj; rewrite K1.Fp.inzmodK; smt(modz_small).
    + right; split; first by rewrite /K1_PMN_val; smt().
      apply K1.Fp.asint_inj; rewrite K1.Fp.inzmodK; smt(modz_small).
  - move=> [-> | [hrp ->]].
    + by rewrite K1.Fp.inzmodK; smt(modz_small).
    + have h_sm : (r + N_K1_val) %% P_K1_val = r + N_K1_val
        by move: hrp; rewrite /K1_PMN_val => hrp'; rewrite modz_small; smt().
      rewrite K1.Fp.inzmodK h_sm (_ : r + N_K1_val = r + 1 * N_K1_val) 1:/#.
      by rewrite modzMDr modz_small; smt().
qed.

op k1_bip340_valid (e rx_in s px py : int) : bool =
  0 <= rx_in < P_K1_val /\ 0 <= s < N_K1_val /\
  0 <= px < P_K1_val /\ 0 <= py < P_K1_val /\
  py %% 2 = 0 /\
  K1.on_curve (ECAff (K1.Fp.inzmod px) (K1.Fp.inzmod py)) /\
  exists rx ry,
    K1.ec_add
      (K1.ec_mul s G_K1)
      (K1.ec_mul (-e) (ECAff (K1.Fp.inzmod px) (K1.Fp.inzmod py))) = ECAff rx ry /\
    K1.Fp.asint rx = rx_in /\
    K1.Fp.asint ry %% 2 = 0.

op k1_decompress_has_point (x : int) : bool =
  0 <= x < P_K1_val /\
  exists y, K1.on_curve (ECAff (K1.Fp.inzmod x) y).


(* ============================================================================ *)
(* 7. GLV Endomorphism Certificate: k1_phi Q = ec_mul K1_LAM_val Q              *)
(* ============================================================================ *)

op k1_lam_tr : (bool * (int * int * int)) list = [
  (true, (114544289132854671785371450145272078301207510924172161292488302719104112524699, 32748224938747404814623910738487752935528512903530129802856995983256684603122, 32670510020758816978083085130507043184471273380659243275938904335757337482424));
  (false, (51933843143812652644505178544144681343644972547728078288422598537736447254682, 11459717541452515831676711801866130891451708982897435545502923512293103223983, 2495529425514013603112062956016048768598028302660062126144759257006286115115));
  (false, (75709677520419835476848267775527766184406819625570103327187106016732707563726, 101080184269497693661701297170270667949239961408068852209893203487322896414334, 95591842478277963737816282115052757161334482461242921126864733087359655673036));
  (true, (52290672485285908261769163657631985852603018163044526542183512010632223681465, 51007398968882240819244771353498976224050636912903403504418301648094414220653, 95283208932832771016029618011037441541648840216359110694998418177482408013481));
  (false, (19419535127418834972743437801786869741225398668777047682360495986699574772707, 36926736237634700429991077149031070431793518691580190041267756967318266545863, 36190698241064416297852879918052508577896868573391763161909267388747311883419));
  (false, (106317702206281788224148389238222257345544790177284414757644765092152784374925, 31225662973557134397163939870902341586261522477032365826582040845562835693897, 99924557229502262876189895141318784387056325839190891690775546317801110893833));
  (false, (84841808102601330463464990288520513085387417713087209902822890692942822167583, 15610995147048597928929185362305813093586584354333822144181028284457463391434, 103174145467426903761968503481624339930018326576923496165958462091512736606331));
  (true, (44274796092229268093194017994158403459617375363071375748339616196507754507218, 1479754366748622237750391663472338885596218688441787216775050120608148206682, 40189683674168781824158622764684992407020213034688559462846136820575615811014));
  (false, (60995615656506256367716454044025844142753950796664757656424028618321332894198, 52565105825741402904653019459428674043098635511483928272706199598231018311640, 81653190953896283010161694880739279317390326811596523449910299828060038634609));
  (true, (63335867206494192014782213304282970720664312106865681789580720521812736730462, 69832168981800158227291389727861484897664662415621575123401546295552153058136, 24307378478289415944286331095877050040885199673354510144588694889979457254608));
  (false, (18857331233859645439403804710726450616382440578808615897505731751944263952847, 43155656754221638492651987620406345091822612669256782357274236621474436363484, 95969128816913765364039228530099723689422391676704487924579543677545716368841));
  (false, (12234576675755280910135814649335720694467282176274285973724941711053798288317, 79102293282688975783146255520721740596163712356510896763433413724999654998675, 87385085399122417226864471460812317034930679301202115869004941747800184962960));
  (true, (40652939615033193360235464456038201910446240758043712934477321576743516680996, 1576784461108940395131280892805113512793687515332645912464818288289633977521, 55477640974805145494794608465403897821851361482213337244490651551361811742218));
  (false, (66367006021192411198402487733355114924565897391895139873332448113477832118842, 105191386845798363179492597134124016366750935772797024734804927594158994299179, 7014809070081941654751828146370018601894241753583627679278032607370973113163));
  (true, (115224173616694469056595022661870531350481694369076524834675554458078646536929, 68814800878068215736306309146433957583908293281290641905787879635463279039099, 72372492870263399575017666479465703630108924628645382296327812562055594551397));
  (false, (62515064532946126226606176659363840862216836137056442655603400348754989874860, 86506478511616374753607926383829036550508454822990685885331881253321706722980, 21671194870944821258437098701907603698629813966225471363148516010555191079865));
  (false, (18853386178582362596066237018903586679905049450570019828146920801086826540001, 28611261292816628822442890396379112169758263998780612915481027006532948688159, 39825971366730782402299304141272085118207232354088514276660965579887801388716));
  (false, (66689735756150042032339989746533951272108332250305311566362225033070239805531, 71717964445125082648917040780116296383860595645695243951274673610754500992605, 113902003497746498902928906875708398944800514215678643289325472546854753416316));
  (false, (90254517315817397295555400859405267446221646807372165553094826201603529117980, 95527434153655703050065287059786582982607990736050620158921448372875653490156, 114298801457105584512443728095011701478432335926262480488229403354602662610316));
  (true, (60400024729426720386633983252695003265623455576883623907725737406083291692596, 83272671297850060531050549639316378271528070853848303411840278361703768882568, 30919700768211285702315834865124820435798248015862474636205105176153036982570));
  (false, (306586425378977884431192088013106770941379926690797464122699256430932140345, 54837058691106110218496611309072175996066168683132940383962949472081308945435, 90617224173264124420563729631010439123136466988036665438842672945896237389668));
  (true, (69988926634557160280493970051591007622299993080272003697411592171761698412765, 112997486390615555984343587382193659397185705848219059957975776274489594642894, 46112263220127270166994761939416608135492096484711913420561092795689843484174));
  (false, (112574385213651793678649861692583723078562747262981958529003958683212284687755, 103298090580020698340796623275511602761728332548385180557661953078385092953200, 102750868298700196380380803673081579246400849755786115805714431481614976139522));
  (true, (41952675167759549053445529439143355726514731386744006918018378730532641513909, 109331732790327700930499848382079689172640336814406364777507477796823886843850, 9908567658032698611331598255461146289559491627399309012090856189795597284559));
  (false, (50076863572713141169716571088552612312534484623129714528558741212013869823685, 76805307981045143475698276481673469337467819394300586759784608481339932457563, 74862672488900293235118124388910335696183930775588738768276195966541872319810));
  (false, (84889655949044922211825015341342291061951008858786091147996418661825281123548, 4383789329415115540828899886871503328405823441722933050136651136039982982095, 22236103474229438259257453837425230986259771488587523431424421649345148250351));
  (true, (115505493810949950546108476496691851511284796794403082659472401006289502932722, 38152408497866641741459419609725771818040990943992602643731229360650008768409, 82560355441360710558791790045743587329015894168519079635177861031121285969354));
  (false, (10395185712079036092810873637851329366177642357816750913755899745016758752394, 36986018219085677453631100228231955752793993103783988847332303376432924954493, 2773337180756387998807826111576217993496117367813753320281367475141066504557));
  (false, (11361989186570374790369366568152675430735702638568536955801696757985509064926, 114736854370031497603704076625552885960288232549223947650777083771260585885665, 68104356570086528889165845529269785482270488376913254186574368635134635207968));
  (true, (9641533269187420112825163055109007789684098202979045934886133849851427155555, 69199086707498957266707230776231718530346524102700264076059403486273346295312, 4890750449114171350228104823169511270296679134662435250347328361124971258827));
  (false, (75779900297141572396604451239149090764389755220782710252022380199421576708750, 111021370712494619013093032835227159454112660980128381041248449537405140071391, 16477015997954491230120065692864108239270533274893433665591598001163204610170));
  (true, (107863432162554330674272430156913877427686619562627594186111916267749136643697, 36088690215924537290989947783503032663377747893897522680629720231888624326015, 112816207673563947560491219936214620312418490589938732363248402720331680404635));
  (false, (105416783166618326616225942771499565208005978351311806631515358370061490049519, 108711844784700589086051554641827858907316442119788587916365571044441312485227, 102493920644296991431235662857595591153259041679721456759216033925414383442156));
  (false, (109417855209512858851409804720491035866270365164815183930547342091755675568399, 61799489164047532555725080693877680609313704165719068275699472057829388875753, 71471341296282541723293893995581199493895913871152032793985352112050711730874));
  (true, (67342044899158071105925706782628130917332570079571844095220517837948395261815, 97169755716893699362671989182024845117831915627202455104623244154694582595700, 77473788601355363136130828932202324938887094511210868154282859960416371422537));
  (false, (20143939888879126807696756626620054970200883859283394241852851239842194244737, 47474838021290705519138503279697748801193140859241546584942257033151045706010, 27917503458740684886353116370644197377598557759347171464805883350777134278097));
  (false, (73962544330286250749576516348583795831139340099253002845558211115484670900880, 35778981627464076819032189528044036838052090575288080745749663460341056284000, 20183089482932364482430816998496613002314719392583671166794507502713851947408));
  (true, (31444607531163900719045364499385239921508077293655279473222015995364521247162, 69656100915380044742107601022948953406716192024023606938924499347419208568714, 74280112207974568103242523897552998429657009335574378213699050329763058363335));
  (false, (67225830029413301821464550260270271769385353853747819815283013523130525512007, 33506205567192933845928174257437495037586933196729885813857879034159219319129, 80944088785695037588945598037038234075486003209173863759221831850695722489397));
  (false, (7941963170469310899662527185939727135082188059947248285531971751659830407168, 25848795673830744708268503520580561265815780762044040666167733931152607556067, 25045312948850425003452322427694495532905695570398274076536646966939103562869));
  (false, (63917614732913695402938323956781386496620175112271691749451010662421672103642, 77701412990507551523445611837689043391977221863300764340023976880804863346772, 53414661486134474650757643046017749832602409006621763477834363844235992845220));
  (true, (8482577009044466715524953191068646643645675528988322867928397434084207404275, 34417841569766836338938262917002522191092934481587649880704882577704880053032, 28632697574009691741396527301691020164657833175543964983545480859077639065727));
  (false, (76749776166171068154459776357537133201477037827535709145660402248676477381788, 110372077333906701146974021375367232745361751791402529732336425558639792399255, 17716966969744301041315364117384436403222788098759983634040938357584146876313));
  (true, (60133997127532102616681760992952776578959687669836075864609820692962465342164, 61345848313744538924332709504480462509012956040039606370924637170249956431111, 12846749200095134610053537732288935833544867185290903460415422528519435173160));
  (false, (28023216420798274118167861249704012810511026273849010170769860922577376063458, 18532049952965187578988239066797481077940718809818427140764444068640720403716, 37437673609440536771483909699090989249383119022113127354355906575264037462062));
  (false, (21611566122301912670281980848479679932436676342607822214713589159967523433460, 25401731517065330566959604443474734510408646743449585873991076188730081851113, 81479727020997944147307990323547963425456152825951685973922234638844587482161));
  (false, (72878798214595926425644053837659069865598951783567983458266129143195308440063, 109923227681521261576778605445928432962352192955618569900190581203746032164205, 54610851568186437983179170743321626986687191922779581436185305026842182382055));
  (true, (95261435640884868888962423467834212581504449884079789783292992279131674036508, 10813635738827514360175752192285547415303047731532223813157882605179328373512, 33883010407346163282086386702663038688532817811761511435310180745527162770477));
  (false, (30407564782176171777547362078392190824426696329792667558590125410293111010473, 114091431274538252903164344455200346274878597516435243988831492560816912687895, 54859470769338564638715371607280904254585161091675636015841620117782459922057));
  (true, (101668998260535385781313772910898954093042789341653736022605992726069828726719, 50111735322830577269013569527952358400226131777981586345159037801184020455880, 102528075067752913280192656373643691967815755369342714976160545919284045167065));
  (false, (25252727908809660710536714331488954558192243668523285426544604468022736503215, 55015965464030322174280853009836361528516497686848552804782583993070295084238, 104550921369999598714616348499647501049589588998412673682172343928703622319434));
  (false, (43957016938673918647189811071691901055566266489426906775797997467879441231549, 120432393425096157913707928640504885492752056267585984939181461993101914319, 8434500671394127537179048461920782436866215858222557601591113538627604519523));
  (false, (44640902112475970947752646687997502064126315455668860577740451036104226892577, 32905719764118240863151543097148925346810660440095310690453560300830670686574, 84301090067236509275618737077739435904795979681782947430630939865070237115644));
  (false, (3227853415055938136596769740290075535414627709169865371058850341254168711164, 49406914526875014359257976771028018245066163428124663848725652173903437022041, 74363436716182651670622610871546600261660074424068751174432958321137660325301));
  (false, (69556083094110352841400609637324967186297726178545617829564925439301658958793, 45821324904856270629903717248864617772277721595032300597615952119310993555820, 98250373741145976518588347146334931167062779430270575753408506031927430573574));
  (false, (24916969162434289704608998905289447549817070878759674864890481758583549453296, 20737747162020316127336559675972325376395395256800639241888416427035370269722, 61962879189884093301397270694959202703784277893733384529842198325590520875468));
  (false, (90455384366669484571925500593751410026530885360592500101323009043584749092798, 52818364499647984108045394242288412672856294749161480220766748370254981443107, 99669528627105764211618916454615415115148188941018811085670959700762895231110));
  (false, (72147501522571460327215658795854645185645509860785302272311593523946941726961, 25544246153045869763389916853848418668383706907177253293699190647144061924131, 5406080616954621406049894432965406475560650386358236421919085327228772980689));
  (true, (27865046619916745695897259100080289279274608328116424844371670184571379161336, 2458993024179622923575754158886501819400969556256216094785795344122779256434, 109583147639900458561755691896302875391546008171711063230169719415199351909387));
  (false, (87208130628381752483332631067166624946091869480851322792747158669023837263762, 21927902642039018783320363103860317103973320677062854344118333170920268514571, 1162708293441697678197623667912351916391112008290697287959022507345410671517));
  (false, (25247279971261223165507098155603042678990436519173539967644388790460845899872, 74358895530773417102343544002236134804819486298021400116234180520815334283449, 42914654704215241153685649951957735996129024778460880594110951997708315291950));
  (true, (34967943769335813489611305179007536380644645608675993978501277724894429216827, 56782896776130473194314878061323377307062661799839772233790823069049340171565, 95522920340824671895641672460128413596863011178626975326476580831442986992657));
  (false, (46170794076387834913258499248089686568657015072468786433896081114958584950599, 70481773868196039263816001607317639958804173829454712121166818324273370506921, 60153159419953687247607130714036970106677649968376357503770913515358907843948));
  (true, (59114602432301857678806557332712105126956630610442833983659721483362642542422, 32681684357997760015115633060477980273820883565479574634731171120273056010753, 92100109432749604075997037161894910205508690086404035043503659094470392251563));
  (false, (55381147121844679839289597451031065212181785058998976267256315841442486886448, 75784037107316403968755295456055001488660591241970955269407239365521726372893, 69467108717318411471805134514063107981869093136021988139770867774580008028541));
  (true, (82607798491658792084285925984813660217650083330632012760862092495461653564478, 96211125740036193861843727057382058832117579200113440767286986673950799435797, 65324959957375536282130618046923785803680631306707052101009446391656007622796));
  (false, (27979830907712138010028575342811771785916776380150163154486576625373940623435, 31698002012952572182203475646657555572001269664473820209559973958577881216662, 94035314664052036159320289335387051696721177820488771431041927114734728366492));
  (false, (80154498530694763078899658820245840077026053220123901319798140625795542836340, 112846475399775861981859848574381912278752320043103439666777671023269558355035, 75744940598849201324301981769159568274701664536381954304928859108499213422587));
  (false, (93752445955754912621662452963566416871954162702182354707707759057349411376616, 53845451804496304211963539177289037646620736335148069453575112650812963071700, 46138494479491073035485920159391757177634528227777812988027748024645721756355));
  (false, (105657986522443022700010842171986014673145088071970918072626641400436197945400, 111762276432354386975277124229931737642587994093973696668330958327233000790159, 84116642334677360784266368875409510917585725345475856901037186772701304496748));
  (false, (33676700818196041913979081544687594376028781100100623452823227370154217835937, 20321613145537707164559762330385503512039500144117850307466266555708628224958, 77683081177366420805244572625361462357066994680650816027115804166565327884521));
  (true, (30241465159574400752768198162153598103919908172037787134604912002778523579381, 34290756412584156923821903387668029638403386013223342052118972400547437026339, 5175390453371509174612281657789315576699962686966447984191136797412312624513));
  (false, (94746417618122086490369813166172551959295634487774170800570582707996560576364, 88978663550439020639250046960517833289854882138189126545205636219853384066039, 85296294500757379718667091285266042951801810116460247940334876513194326096135));
  (true, (57670335548731226549825075191627156295795233838997702894659087399280558037748, 104923792045647238268662245308194022562421571259082587533044326064602843359958, 34217718294249252708026978852236316137539390317508202253955240181710829123482));
  (false, (42285175282795838490783679238665842148117889116868194724406324751853920255461, 25152908067327997234493509781349407096121276242301455202148838086389053489436, 31187688225558036198663652165417849549663189101616912284505264544506778919631));
  (false, (92440813617003205078032837571080116472553406031754383465003748632444107819686, 38089601992702800181690965927584390562083887044554188779857051853802743802460, 97587959069258220885710125702928339820607955117952684432710911738249861103220));
  (false, (74091480034786748333083424622280761952991508553742838585976768472134123087830, 56497797935373247629816796695803042171189875693431888936461141224318951788055, 75140394201104160519864529607355472557955392512061222894947411778532683849101));
  (false, (50343014099808851132824295045751282043577888141280239316881056256337700299963, 57412449393090311749194381082600131257859995460424013670054042440215583297874, 91150689328998934276610103601376412506645834821695479302686217843150157793955));
  (false, (115069712282539369858130051524789434490837118173742397710377551613008529668829, 88277955479322997198780574559915280895733784854779876462019303482211440645309, 5056976146487994239077258548251551087080976015675295164473873907136771782185));
  (true, (92513889252712586882206837220206089969978758407783738138576260474490824724004, 270548732395574525810486632787088560333241366255013570236312848756393544972, 25215259246156046172575513984605776251195140943218877934364142655985433814134));
  (false, (79764296591699995381843003799774960647516963843866134668712069718901826011662, 20992465179029064300392782431032858085929880345456744745520438578907484443887, 6884948357029685908687148890437998394523874994338410380658711686329006429386));
  (true, (75074579275496305787367643442602361724296731556183197908565984374170851567706, 75711725070619034713493891157848735739183766869379832782449277017196353537303, 73414605614885808176868031745829754598090956740039388981528779771523945462413));
  (false, (83317862314997577132411819314148816413170533171845023915103942738467069932829, 15236998972643361024625143523856245133423489537919116296464557773083636305515, 89013673320928177527756602956509519337196216357880354593094415307967772522647));
  (true, (7415648012578530262632281351180759491148383693393916567095284729093348416752, 54729931812060472286630674194030049860293560866186913498519158259553349203386, 7174262903583852766242529575228097945464861254205117768659109295924439093623));
  (false, (45368611616566750757405330448925156348118109062454222155761054629724980663776, 11749221752635641471752163583008202453270979174623586460182886310129529180555, 92311061695323260727636730444035279083262636527197326905078051233302034619947));
  (false, (54904482729767096596024383196128676603957430893679459144348811526601629462251, 105372673528566590297440400346892498479381591353409281857515675364392738750370, 11815549826067707813326894568331178683104729590949402222933410968541420256156));
  (false, (43395789745375601864022114739036387337377161230964442724617130247549875174391, 74227257261521245321992828389645125552201811674412659197249664451937719868071, 90702023426526721050922012752191905739032142018205773231556239551255612149130));
  (false, (31338570066380214229938790303033387279801776266306649237897187235813697452067, 67740713593470793100903192050235149514389043885527884772730940407416744664433, 69700599448228284639973571020170658559397880540475708201109829215891290378665));
  (false, (20467274871504895732939196934354048048694234341058824987217255315777296288152, 64558263001844870486925145070213127329484279180227123089796589241519531382663, 103379975874455215187511620385737897189123721621616209518299892969629930597449));
  (false, (33089132474383779916328628085969629001588298277205739896639619836360468011724, 85654986474953012066112650238987396263122720716849046558579350053110946863228, 20440289943448490159144477528957012210543045399128458386628847774166439714778));
  (true, (17972118883127139662085884288073105638930621846575306765997936949238441343677, 55637582451097187583753874574980129943280454186396982889505358299761042124325, 67173178881663938066640479788362208054687589250641969755148934032144680806664));
  (false, (90486198335639326178357137296790552224414512875968444684081116854665161998657, 23459491990593206781154055116921681080865244048961828201156273837428280474082, 97023574842070527241100471596234375627778659040446886931782070572881514892496));
  (false, (4103184789325458887189974312363059163608868605245630921961461806318926998033, 1853614084172923259187112798198568847079067480535471577807553345360592513161, 34239843820343456856867867393860650665648560587162435730039210634523390837710));
  (true, (23978652301691860878357497855477858728481430285553372839496426731417754805633, 91427234982958381754420312345533591193219007880384543049855612247038757719877, 1298337417533403150337725435518013772312126336152938531387964200926005474076));
  (false, (2090943919046517729880927144985476255366335364014840074340161342620951415627, 85426176056681672171596761719339068660351048627383746716267865945418486773145, 60011565055777117541444875858426120055024394127782836218673260125260841408592));
  (false, (34503246263730213769583434264903844305247484492122637005261618512838155542397, 77017007278655834064416774584560682076173992205217856521133032380456072007162, 73069607099312166452875989048596567640212829041930154795772711834310375402689));
  (false, (7978340842391465279757643993821194022652999524311016646823068237311609625176, 80294504260286724608523389672485613693616411230913512733904539804353768041310, 34813462823815067504187848127950845400251475611996333927313545582813396726482));
  (true, (60868841047567894534069515651225268661072535724886836196469450430113302680520, 60980034873249183229127305895590345829225448632789942172985237309425040186407, 95912975372289697129231324427423378417434525280650566106143068009565092927783));
  (false, (6383713228522826520042142197682689522638785243930904572049643788549659971412, 112086375508888527351086224239775823461658858166682624321386710453609262733724, 41652550055852829589328351187112922059234760395305108721140756481606922112318));
  (false, (75000283082948686910530968461000140327128811318187491432250260357773342455887, 64717399037294820482531231675192648250898390674305463979322311350921286538075, 99175692973430456103878553738349252781214744412685510672906610952269011171430));
  (true, (5428676920041323094746355155697956136774686107573913449169579203095063139462, 27727045155988953732848982454728792967663355809859724829366981978988987486435, 18039209017596160467106736444784198616378857777130113020630090761778030810407));
  (false, (62749364026277873375873721826556876780822548278443472840919485496739277242876, 54166847553781261609843996148497464757880116846590864982073114147277140856267, 19259936837216730106727279112072590168340329802699134148453969524642937305387));
  (false, (87020199660581830532766994639090830086770856729447717310306271437132646671553, 78738081488662554232038509999532620304269756628821601069790775518980043121782, 73180672051589439746654890011939083829436670715472385015120015163860515212521));
  (false, (69633294607729790336009175698429871039251399791091905359158716872213787639126, 61373476773404575271987850261413018333843638381282754277305666938377949418980, 73780497552359627266258772037652330677990273173788486643228901694680701585194));
  (true, (34116257631977843820775774548865027885170552815754415877309449750869685691533, 54304797242663792199447678329112166408395271047107521287296533319963492501191, 12667319536554194484226229733858301471251055058957502749362625637946653317923));
  (false, (7899643922006935270372275690372860985757072553084549354257628523540679735936, 67170031183124536925025766043856843435647107111669650544459846283963309359983, 26117691041773009176494537743280009049785417070631412504001837661568942719324));
  (false, (101766934206260114028270502600320168439493408630521904379271351912078106037565, 88070326366759763414524454806226293797255035342211509648254167418734451582759, 74856234793838205879650882364150699088313605739174057841963846312705767724216));
  (false, (70770361142006057840789977291689177024836610119244397518061515803364827218753, 94869062724875507762099138719849969085748719012857195688371613369689599783440, 16760947167581274158870475132893616126871712433183035659859844661145322597660));
  (true, (110623171887642694596425169434741037215146750828822657273777645033348101718162, 34624909273254425434204893541036843534860169214310883108367104357421112223953, 34866819907943405028221183754901029074256286719352249785182177877302988436290));
  (false, (14650148178727846361488463702966703179246134518802521231089071039326722740805, 105499723072301020833382824007370752883392827368219437884656580821067313395438, 99348480060413842084459053167662628210767791653186194051753490115784308747418));
  (true, (67925815885825029625274728180712822619533880300741651256748900382548529241895, 38231118577932885049475300379582487652756979672961195705653027348763143279208, 43708273275415145275725675798675303469490993093962588948290581564222442412087));
  (false, (29437779682774027112075014634132256245872147326979445570462876393511625616016, 36786983102684988672156844913996593195147551012809873070748196530937051782984, 104043505363386098029762823833758221907975445245398262232960033237758246373115));
  (false, (475348331380685764412857521666578841722851757414074196704946371041856973135, 425822881323548790321070049399817610689356343845810168593593623871339936461, 42568526949446810277321603593703196134560421330653736164725561904122607931035));
  (false, (91218969663732105041535852857454990736734600299155317729224164811560811407548, 68617409877915913887036159214661571728859554280815942362930528818682284797373, 57354251121439201839848770051916085446790788643043357675796814318879790216664));
  (false, (86224647881698425331518978476856536764971038206173093793307089737212516374261, 41275021964688918991201237946691886953874165007706023443596241709712399677710, 38016526318825858640022832703445654072919287860766913222842616953541573447017));
  (false, (88199011576639468532377887575373297113572383048933452925890552918736057946965, 14769262956252850210269664852330911350294950783872984944272207276607156573430, 62054910486539424193044874597817393299363527097601735162858414986976569740794));
  (true, (23873329487067859189664236238091512088122547323714867771198862592007562287912, 92322440674359380979144392248846989043056834026671998557841353604882221904806, 20553095850990152677093769935619133595002312511040984890507822629023340423932));
  (false, (10551951179906481528993708785291972650663219192657238710239306792054784900842, 17437670157547951937071684058440306537221500072978580283520198669562358535122, 23869313946702092759366049510350508108148263882452969017318231794676821321432));
  (true, (22749315727208897604469831665584341369699324469097518536715659907331506053054, 19359327202606372538322058021350539791541717575691595998646723538211775948058, 18991226113943264515400466794881396982138751221511399704695969372493822506537));
  (false, (114417330212663114060781496161705166452574547182811152370330582870418613941846, 25753235608520729775355531620349269731128840410519991530708323425802105231714, 98230298335534599631187148591113452885123385626807133937263028783326540761738));
  (true, (69060925773470301928779619383367620064021816010141198055825458940879234269794, 72230952933821231112722449452897468253607467166134160395888319286557783111864, 99439239421284660177138197783310707776822529018773818799134916485631558421179));
  (false, (26511701305722370436517844974926801577544667080853727627136036162077139110478, 92212376837573751468241532571323536468761127551803865982072111355278433993282, 48438288656092271906357887552003217177704275777187100422181806852530191711850));
  (false, (46514544981603883504866140956524800609582099376174579574601153763487199771716, 51763247216937699089236881897432934623972326883042264579033171240328913292086, 26784394505476758803091524390289541528946821028756901385931275964501774594079));
  (false, (1313082439401456643054510733212631805594088947517056082397644785519405579305, 105434217451533882822852059153130064426638132512965312300697322879051324185402, 46987325456882328029124844590022388640283506262249844146520484076506609580236));
  (false, (82870179209464448485837765944179184079671906590928047260935523083940606369686, 20697103662825718205583281075763556275675389760313728438234506153542293392251, 93027152551358917347613279424557249691621733367943609810546216776750438997449));
  (false, (51368698475843900076931293246532542557772049908513200454129201469665016151527, 113450031676835799953255972829395569753893115424629619902786591420972481219835, 47345435445336262732765795345733490176366575833594868873682135219409408331949));
  (false, (51410774936023816429502752183815280474629524883973276664040696305590431808164, 66809329245135030960714937843064788428559782146127163293795394585809472969739, 106099807203141044992394701593550294821211745470543298658937820575972215867954));
  (false, (36711726052751579740709729638285482457093486502727086428334977295254384185439, 91308024657907657796423784017367194314871877209966614623705375008157259978989, 66680717770532055003711987782382669605660371176881617454041384103289419468090));
  (false, (84593287426448137356895751551173607955204745609487111604269130558345406457662, 48340131367626875913904298187525477325649229610372910505795226328487248405466, 94000537239611127885816686704813359440477029081261562257660731096654334714321));
  (false, (24007009968516091257181414112386182840887527039909092942876613723000654842594, 40464220485062332585750896100603763516199290748362060030388580721689990424045, 27135934201676127112598943310485106481725238990657726683879241491252758242896));
  (true, (25642324794192364647881719443955214388538596204771471327516408788727978406156, 81900596351531896898589338139829887478294400819786374352983115127883028311047, 46064821473898556135015673104243635673437946926109860913667569247010752719393));
  (false, (52957140880260609694452558487928100274031174586362404252266647249713135171183, 40689203566352636315703700306091596534743511084090780153671301523819111367054, 5625020240032999656851835234530812239446556710508812436761905544479899604440));
  (false, (38310462014610876255039690387135495605070933376535682382945297549607508256781, 20380285184631711450579092067596393318553163518546325285783472219037899007585, 109625111335249702261227046986902758194278471106225752562819034576998394916655));
  (true, (57445436380275002773954653069917293202912889396081990252660064391671231268269, 18384441762973414535864372188089895483010291263299072227312364860485667569191, 105944811845592577890561954841962765673461267228375086708484658739958718718044));
  (false, (103418656278898356406153279670893738148295515198558080015653649156700918969876, 105004661916445980971657413450017960538447205724239671342356134695612266461374, 107198628956268337759501599410936184658988641190949624274924078874893647156689));
  (false, (67106773524088653795689856127809574735811420738441783244167504927750100141238, 25670062870889584204026702116289015021276087395627834737196857965971277365599, 49694433098106223158293043926042254016365829868539685352715559652289739163839));
  (false, (18388410867418955009506566447987710921600473078245993391299997658806050471654, 85630786099687677329391705160361595762143581869063628371825596626924240170138, 8567078365809313981221249643947825862969647497438527234454411408407000223767));
  (false, (108678062881162868728415331532770591495155188965143835020192995451923221887989, 113193435147658035679943301820453657539620363741858772853203585895115770485949, 85783773564903769022332811320816374014806756685565731814340446338401127141172));
  (true, (104124726995941605155431480130380983824408485983929082072285816538511636411360, 44743731659364887812411735197976919705232210921491369395706326455933616580776, 76927012623853036529455862405084485406965433602693238510512695199068496189683));
  (false, (76177482714097959023807525165552839923839118397648510122184697218946842304085, 63724348060245675807932170124216653351468703522696176935936322930385016463911, 62862088354743988870578922219756013650260074353616165874395650341969082922808));
  (false, (46744925467322871647008810484306324454005361063918417696907427371464250520857, 41797403678627303702690347474824851321341889797628387887410082582397829531354, 17884142638666142314532026588741747819536274320131464050603033821774673087235));
  (false, (67521311849395327555215238628219781815520442255667093957263031271319023354626, 24965976297836797770865053664786020861677168691828564272219524359795324469794, 101744526648809462186550495691248203655677478577630138094152231257507606056997));
  (false, (14798145098556181121819564825142361206132730194285538425296670711217783876724, 34038848204098438880886063596686392504730864720478877257503256435987860995116, 72863894862895355989206053232638283688996327932794320115105972083730337559613));
  (false, (70698094264123942819266438247512095322231296265408175838470811207512660462320, 75948691400303190816229568028864189837838360649285962680517386721073314910754, 22218971643017189224919607551864280600114265799194263035634336416973341695635));
  (false, (72148688009612902851768805447872157837247149311490389501299713970940321628219, 59977661684244753336403638408796075297699104876431033933731735114110320766950, 39074449145083454754182344839389343804572204444826076489818988080577100877833));
  (false, (46674823081009243187583287609861930904442145325773393664975368159055713086348, 32074950260649226176240463581086895614246312758787146624331613361951435884824, 51300050893272935461053840183173044646332704359690802017113335458790005066173));
  (true, (49410587417918958153020237030700651500943910784644212268847337715032296621405, 110001334193212074248735318383465785549773775761616824618743625287444939950077, 774100203178282253907727049536461570617654562794771311834241883538722615679));
  (false, (36670539547549590958710964862445761273654695698719819638076412055913137336577, 61830593457515634926026383970974364254760471854136263085675162775027554585152, 77254251034403883434983710338241127433143287253225375997464417592047365890031));
  (false, (31943304725913256677477784264042767782683502933797030061260835109507974161888, 13496619421975578079370967283315706259253119144107906931963047168291700304588, 46944519114365998367471022186367677024396185312142341009680923337025690794866));
  (false, (20445390779958743012826122905460370722995424545453884229992168161923917440134, 80687945601881013857763387356261078712100641656174611537545943964781214128750, 45783136449113672182207719419067724512568083510874440550271226486375298648419));
  (true, (45641051952577520749422571537975985365138765951717746603604554254358487102908, 34566260480801897765895395127641490553676985033121529476893115431723943115456, 43300358273159005360472132701068787479456096668299633489861258444715535330209));
  (false, (5024375073965440996174195226195172090527311569375102531774431648511974240544, 65462583383601883838476604772368940620190457259146388835496752026198537330547, 70334236326351133336276513989510420083620948905828906738060325494353461154220));
  (false, (64453245459620589258940748347700245617391546887049030050938571894412160059889, 49295384812408474642420099525486794544284877081742586809024169607489884448910, 2694456621407219447671290717424547674070566662035935834921497334969658640593));
  (false, (30963313500107621748185042273797655062005135977021016385719843054561376509613, 97083974111170965919661764510413313922275352104568472246651950976491737062274, 348614773476533072143093572141737320240201386053831654186760721925108019381));
  (true, (98138126499273051726385203338145532833046152931044053004734994831103189624309, 871346260424375602719049512833099203869951788881858842019737249257621387570, 109806331958581718279951791886677870382050423285238620728801874139505100416327));
  (false, (1465369213360735846220068082040623402406863238690288335283153924181689227466, 79412908557887154326458309343695181768487065708322472642909983392720364952974, 113638246998063478123366130966950728262157944194867979055705773412665840042076));
  (true, (29399171869180778061787138697391798977730199090955733099570655468959032330171, 110492129550167951904098865942497289701899850826849785842459646073126157537884, 58188641341997780454431440597848371916993715587801099432955865310806809399252));
  (false, (90006196680871838584492878952919303946012001294946128908630853499606001694816, 108459676153970223199993212444163480404618443987299105654155096370175528016189, 111994244175226187957088625521954310512039724988295154962403840647543288927960));
  (false, (61674734154955221871786080081998799777178125918030911027136364151438052418429, 13497139143996012889607574846104252638390820946649415255068328272979822137060, 61370346193502863858185592108965809924688667593976536194058400034976719395738));
  (false, (54591864326416430594044331549754939404703295295980323961158115633825035159023, 35046277218952067281727235875416091739893703377146604689702956918788349573295, 11662589910046776996148327583204339116075913366883566232185176557737759010208));
  (true, (44134865775751658124055432219057613796160475116620070873405574456830181347386, 100959838425344336456455759874287236688587679118172073981665992964108816430201, 66418595409155405445640583173336723517040998467318985732517763833634702262086));
  (false, (61391415749937526530473103669112355221716624319546912585536251110073723433879, 91721929980590805915146343233546708759656402192979732181679228784678028810016, 17615034522288655852054313511820114622290996002651671108892663080618797095040));
  (false, (31864635274157680971307654177729198426589846856832764571549291904172742551896, 81406837135586663806350356331591343881354024152957287783733422463496609662177, 83676314861476534175436269673887404346963290423613949124399305742894083179081));
  (false, (20269602488402951081007157204217131235780538607427558501351633631700924695383, 78499242274823631926016419224052483647927367300965831074752572233781923062496, 42387929053334993057312098270020621627628351184473572557772785581186534711942));
  (false, (598949274264476361074191958281867462507098190983215012896410229299047167810, 73987814928349534937135675068198403814610792433749776385185749062043716855349, 78531106039384005874869257642721405270065251670639401338629659092359777985468));
  (true, (93748860169395919848080391949925536387332486997620422999723250667850640393951, 2314626511737607932859179143322243389423084651889157896066040527428588559838, 58765808420983660879368297663919757666966718998562420015217721109450012962660));
  (false, (103448108108090181971650039474428071292268869581336791134763122179801039643999, 93654692623788163524533850226763406803061706256006537161406705496216695049216, 91299725055353730833539817178242551688676218603437463849041358307954222386460));
  (false, (46856534806758260379187860188484474532716611724756789947421243197282315171275, 3918107825832071106533694893228559745970235100266931067379539399893327506205, 109146221448492193473800204793683688326807544950767968502297950667930857237387));
  (true, (1981712734212779265079980973777102535630024705679889376706931061272366936114, 59997750374504822091153672603719178752190137478940364311239420471028577654798, 51275520525097689289834174364333737480465574020419519074172992277377028636202));
  (false, (39135241433666251313013077862460407989845810762789170884483447388830843515127, 50511216794998642899164285005057066994080439548853241751601445981531421859277, 34055696070520227603199853605784047805138227450152083230751874897470826786113));
  (true, (46733301099381113940483741523575814661218770038438915033012607293593627367339, 95587263721972197070692551541030965943690347476475390668286611268066436961118, 26290310255320969669954390416472848528712122738389809341489861141886027378771));
  (false, (69532014941999563690695322749611163546993369837677085524799756640250787945336, 81911469835647682004747038126928045238520467976947222001585750702966319505684, 24850336459024026652747966027197187247772550010328897155594575720229476254552));
  (false, (38559566766023169763674998520251075811561054794773641667600803851907633052626, 35905586226362860118431426129041933436801420842772724485141971743563583559372, 74907732720445026676400600337328506663670353489922663947630076784626695576778));
  (true, (67000322121786513602692396531654374953449448060774703404259421235846667012201, 12625124572891290462297153531485761996570914417558877515165465028418548243796, 35521033131480044659592012976442767773870636774349074700835991111618641553274));
  (false, (19767624888552961503141002185489002585064580758274790961010645009529533186431, 41018304592514211408666656584707117391258371988223958859526320523968290406393, 70480414962350912967191910774853414769416241653668860673741849429073876066632));
  (false, (71563191831595973172897265502517630419767141762776134539274914671886053510402, 42560243122885162008131350379162684684362456934247619004020553406344194443408, 99868904985882239347545610849750517202795080904492118560290035239426850932121));
  (false, (9903072914758413451051862360800628392688639418212645782671490640998190154651, 78988304864266719321142098090402665235393794306204059850544646702485903273241, 110232640346212846240487683064266110826538622070352710597290510593457019551170));
  (false, (90076006226207572758032446579815767422536390280290869831875836357803295700658, 112543028026924444153399160091699161589784341348265847764436887192508207386967, 61278113777229167711451024375602219800155711873685908085458667719817394100168));
  (false, (18982688973250035827253667394678041068014245653220308808490445450689327254198, 111951373585934657738984144967319865570859531849911866209139883643509236542056, 80770528870396776412741062118588487946374664152792325886172291860642612473276));
  (true, (65512537673424920543302373403831747590783802307419073687468289743579614868188, 6278177239637141472437959459699086188643431684863252466099656230368845625903, 51105854560840912487758706552746608852397522814234995599290682872089680220080));
  (false, (88209693514372296643070405218042118490943751535609800569812892768681000835484, 86014492531694231278854624123078982905773028104926762252863960065765036100854, 35079869230934541368211443053978391723235123567104381378953976770078008692922));
  (false, (5222276425054918940292671756913261432592227577440985130673437473949655853053, 34078748873954785819465960867220279749547761545590859485638999721105675414692, 65885975398905901979987275411765846649605859133125019284233613910102122005461));
  (false, (42240039031633017416631130192415675160659185110954922771448855589460008959944, 72239716996089624276602536459511806669719677751857107754905855837941519109842, 84391695802145999831766668924128386472340754533295494955871821617300513941396));
  (true, (67805031644007718461328795258790732549482123107426512422172583994752645760647, 21351629926544764067123673630313906042258471243854175774658667082165666840393, 60536543901361259561536238375815346641739570658533927067663950797718592582505));
  (false, (90343359663014212292201760608047343842022948092398916656188381931990117614313, 66248281787489110779772378515393832022754617310435360709937321613004935355065, 6050237395335169612517393352636312373113820209734805429717136299499151253058));
  (false, (22209936530886749199476885301679318913104312884947399541510165235625767864284, 85478607340703268051229305860462479359451677615912605009811109040942611198168, 74702084465631454836275262697611377139408450107135586108887092395898283448498));
  (false, (75825956992474732028504513215352392126740675785127051007624280676921866189887, 34512549995775324596701946485320828337524203443675022956327569072466860694890, 45114800508443367067305237294308051689621276690744241801223232641172154032895));
  (false, (17825921618460285958546961516927935993399205862198149544150757741473892906505, 98539602576749962533675452037756964764815383551853196914227904449760157389538, 93158844414366230583063067687803252785581985936085832566287334109412205733585));
  (true, (39270996277813924966206706392627841447844558859062735611485473651613328117837, 86319656485525086837742510631874248937066331515658402873436177765378239937955, 30639674154777341586427517647863580755893497372517547730102612948237733425654));
  (false, (40835469065755223162733573970278416929993102239790433080513920468522445985116, 12729417463627736089550752685335541541046011201657329655928004128766694888998, 97348243719520683773001912819256134727911618235419015886165498507281468477638));
  (false, (65520008222080769705742918571964530935428281211167930053199063972000389564363, 101426782451619235420924871541146616581935628629227105238678456007352708589366, 72118139110915364442936336316242698697603674563871039567215042497051622942036));
  (true, (92136863743325725458120041728883822228848304923775319916372461635663085779068, 30565811943703743152319467042960940212826058885217109984436448816190422462956, 44253571357731848120772312619839422391695868140417721908123515667569486946212));
  (false, (47915711417724130750481527297444941300529363657774973848734836234241189322794, 107623989111542347611340139824537828242677998310344280185877937640008511422735, 8210795300342667889647091665958933379257796979711639019372703003001372591502));
  (true, (74480163559118570586574547583722156339420325665960699751553792102012388996346, 53057424405584981125803778088534302448783271821846442851895658264128819408519, 13836471763306189373927207311585545216082987523102629430249669221749392655580));
  (false, (18393965671257594838586350059598441871168789150413802306108138846654128075954, 90537998771313882905807955531411554894515453245791118539276488872009752285568, 61519633590227343154484920331914000903793994218636898615221217576409172453899));
  (true, (65806866278193603411093000201376931740266453782204212068455442137880981280710, 15088127732252831309671876347076441168636932089146836599201155373012037153402, 27513323750358575856569498112908130104284364570237341891363775888274519147442));
  (false, (38096597152621794069272110488144124268718891118404552018526400800001233246348, 75008320821018804843532596119567478921765492681352122857363176952086104092032, 36194632570090976319983585924455848547382632396347564967385265438136581949094));
  (false, (4210877127085526605770470576108380538684988857748989923239706166061635557910, 14321187367741192255350450803457825847675608735773623457916893070331977829139, 36196539450686365229735723599712433290537075553985385136936432856817503032800));
  (false, (114486362517404921324250632769384112483937038854993430270656264563324931416275, 113701514341484634930753604748745647328360505137312217703570259454851773102729, 58331829221596007257029366683784003142877048680326221612124253482506912459008));
  (false, (59348037298824216501214886927146903291410854699226660132900708711275928860462, 35920573592993769510922240494379805813046666066627707545657290742849633906514, 100186406309883046807494782325048057053201508017876130705971213516893552751117));
  (true, (70403018197739746156709923137909415652652523863681825431504880329447672807139, 15118414513035480869076614133544169056744633672037927660520795079148394677945, 93728768360716992580635274455112113499680381707607103615793177595647769173121));
  (false, (78742481938074995170777256911269251754222164760344343919745550558948079940256, 79797696863809152345123816114264433843261532510799462681330436033979198007348, 55437198684745383790709624083962516370309885001486025327723994617345833431112));
  (false, (12088692459391152480809965028264670524888658109258814864174556460208182272625, 60387236291221966962206989131610300552222063463960066850796465084199643239250, 68501807099147798065138176689564329062463357000573500582391592981369440519379));
  (false, (85576562305567571529218171984443261677603756240451729618632592288977236165394, 84705504753831432970720522299184168619073519623680792454481955733668353020881, 12548240913803021763201656303275860215603616200628195114524576306315528285414));
  (false, (6328476329001787301998386658932726442303760094074170745420633985847096857871, 83636191899448951514151992099152841213172116412819756661332376273234771879236, 55153701347563216401727209745892172100911820549657647705387469122017864899814));
  (true, (108923874434493575944817964342553542651655138753440932701574315452661418731668, 92946385945351329699282999820086265124405257911534269730663058421998148356171, 57237661283368074444774931868463294251275583871008119389848713104634170352734));
  (false, (4020578877296715594116924897765299701546338506852705369644209779034355608006, 47904598107027345094538774450930593790272661639089647086477902090896024990496, 89002000919265342605856022323824640966672201232019601204713547027177317323605));
  (false, (94141356217368026131776244485661044519455662681426172593095572038441368643084, 89972159510372559715135983481289709934414400763658868702546053560291434535517, 110403816069393829629779802259518053337983458083146803105837407427690585539933));
  (true, (37939752020448327988935894463126375301279593374135871292488880491049471405514, 92474755029859598673023202928388022797824691533915662855026926342624043213505, 70782353257945341032451656112512715427378081236454598512669568997477438610566));
  (false, (96611127522986035488762065558053662808083452717617296789340591399877716380899, 51484907280099850503948332058414372840712758515563021311518928405077252863369, 79753816025827175837822233989479866030560099746973613636678151838234822158686));
  (true, (8951700889564134116150312183083318989182204011219028811776123567112701963607, 68006384906990075390168248694951171515761301161788507909473354526446356285362, 7522604125554612459057606890603129293356549029580029738103294623432641418794));
  (false, (19132667285473102200984950272363995360926276344347414132192506622441741123662, 16119591521431845644216804419105019810278903655807109341084324562002452753492, 44775282952221869871802295075661276061363302927331889738603494915236396012146));
  (true, (19092272784850039019034065724334962058830503066462244334008575357920092441160, 90867216933972049985685549161189347519249512239293527539556476858174103578496, 54870658998994864936650188440202265733051330614798246148796444357430539922439));
  (false, (11252903823017208745125499681531763479043522150867404184219867857334099215398, 3928990137169807434963589826293253086494612274803522199244953506276914207409, 80277259685868291775792162812006623211229425677547803599878014726281622778116));
  (false, (104417436009315618727841313516095464103968177095368597130352743741214224924623, 84685767586661276556612927751371234782303925072797900695865109956927833409451, 78065271856814395777017111269787518356187227479686259098719872791772412653532));
  (true, (103568868484224718208277914754159528214148052972630106383598158910489122713170, 115620602886123974547655361449027006214003846617399166962819965515153724477191, 46901214967902000596218485124391527204996145369265046479868060957621113374773));
  (false, (58515315433593101471985852174097914802682355402670266025789962358676368717422, 59198594702181460070387637519601611779858634297048737927445128246346216145913, 72190610868759547336883804982662249344046207538053804345806115358672427626902));
  (false, (87059249467059953335845911033222642258698945914127861367498384031284790350446, 13958947191922443455592512389264766799791889668450183229574053711760498805103, 16666603514633576297940381924292662870853245836918962737048751490322896034498));
  (true, (40601013544584551853851638765027735081946666058764859941636231878869958101184, 53671523604348805358568035826840604820219121971640930511551076990520461368640, 57695730021826297966687545829536556192771481425654188538425318359751824070435));
  (false, (35471879905217582297195168560735172893761982728681422888492048767088477914605, 90341700836867143217854019477180977052643637245661844164702507773293947436534, 7394512813390315153111443719084717878595281252327461416498172960593147789475));
  (false, (64538474256705281757019643078229327595822299900359622885611472896867700426582, 98409121167421739950694711951771313929724960060122788056609874616652183308932, 30865482040221801389124446125332491860875702045651835659115891043141422833830));
  (false, (35561236215755411953187537876681185723062295510506344004340575958448105520227, 79561173932505056727089544597003197468455220286001418384029637294996688949012, 70899137471498190480292537317521069678299634501200523595058698031653954446895));
  (false, (88233173782905223621160006534660598362246447760613103732092249287767438277891, 89525269814215836075563710024859538038361863757533515786206932533835245390139, 107737254132288373721846476478992940434792104845028130305738826423282737747763));
  (true, (25153676343761068300062992986082844682422070927731732594015954423925794075574, 81055468388001015836998434068358493041136059632195350672593012981392444347719, 37949260900847828194265713579694260554436491365771287652298289146104576448863));
  (false, (60913065378268916404943879622311772767128423595933912897346533618161097712214, 46937124568946722955936156956666268850312202147217521582519236643399476258282, 69704232767265119276058453527759840038218803009004928084126271402592598239725));
  (false, (32383596544663019022485467005314651486428981946167324126566999827120208000550, 48114181014173546513564561810615597353816355098561881465500017545622449774930, 114770001510306198550265002951799477266614752633981543934813033333569313727777));
  (false, (101122484077302792666286408402523658689129844799794234064240037542542865921548, 185077715834899109227759791080951330345015364228305686805606583188033756476, 105138529436209585225021747662098255891874890011739564852413912533724267298856));
  (false, (63399503804847042223135408784626794947279482002109088750870611015801052992048, 54484879082730191702106169250004847281603776114314420596175969944234508995243, 56064122582075944809117914046262693534065342186161122071326639691678316537936));
  (false, (51285434032639933783399287160884866634492144373863080939045236424691244740642, 22662561009518900007080357380128493573102272243250109386564311443081221566998, 78445830170102070224672872397012868167979186194491017457545941859316829068271));
  (false, (3467732714549549994064788277741370763368107615439551009981675143583134550536, 103260452738904245253623423116917067006631548292343301653706960847774578896508, 83200010279536867978363072229179754316973177543238397737096793502247115635105));
  (true, (78566154522509793340049579173165682413320109197046954831391636971462989028689, 31072949570248164200759949471390819464572389895314438643643759300686686764501, 97657692237732242349547888721037794695972470277504107451776704131094037923673));
  (false, (41390942287328195064946242601217492705862075728543610801607942746314241829635, 25776854993909834102453886261768141070059844714834208747949119858248588686806, 93245832694627459928074287351198825272585424923377884291920185522344031984980));
  (false, (26367646433674567071133293228857428863172047086981275815207043154713626596020, 55215525772666449124073920246210719325313874061066151845908563137362672119853, 44916535136767122535565508043014360702797971030945995240314926810382839935233));
  (false, (84621673886802551861422083023568164090982111846293785452573898297373498862330, 21887996214624054890636251894929256287292441142356801790283950932545565826208, 52215106524771913981762788177821830628211330911469377184380177789879710000742));
  (false, (110984149264415262247317100429700196179567331834583298602927997117875922004107, 9023501480008303820110409859998385021641955202673781973755140313997342052856, 113247337906379947883417900040148364906908584590081335566833584333031211191390));
  (false, (89492109629558644426937625925563659831971964633888646895951124510499452203922, 27613466037543642273497933576254544880426023656273764169177862476314370531784, 75401390715908399653497349893723757015300181900936809718164423412954647637060));
  (false, (79087355442358177824768487035229237607381599403651581133350827502504126123180, 35475854335580042550904469805692217349693324996743133011784073148416644604903, 108745302853663692271572689956070112441234871004777449770791384229848994489349));
  (false, (80784484453565038872052193150592758348017616820880460988466092492156178896151, 18897128864231921754571547841513195955647955081888411345800578314811845747000, 101057030694797457655767471488689039812000194460755860590940296048202479607652));
  (true, (61909631563396128773744521370974704404184403993120918878961419764812113826431, 94543601831505673397728764774750120533254257342927671928901420269739246809193, 22272129180078095289992647957336509435612168483971435223154184666867493616595));
  (false, (38576504391483942632183482893685163042571482861761534059097229763695464664580, 94578569506345600476482904448680241236789621110090667579818366376823292755076, 76219772893457625113329473442938519574214744861423620824726358913606653415263));
  (false, (11833535547391402074499880126406430752689085295665470445500282445507251199361, 85258165000008609882438045046577350177824064173869199997960143790674904342650, 87949837571493713874308366103702565915335022086738268080527179380534547055117));
  (true, (101794496588133711907059549553430346490983014835008206065777154281083423592730, 69152151281675160517935425120909342856193383123308276757074737730985178588301, 59480737249190772002818289740280787347406703498681906985172561685348942594596));
  (false, (95414940277950175206717649839507894570685272592955644510727590420922096256272, 107446070214165320852712817296284469077196359300074989865672666512379359138247, 51593043128090762501348421667313905864857272827461648413020318357954821463050));
  (true, (6936888784043234407102045730845024469482270778087671293236633169330040222916, 27090828423860848717459111544127583849667540905311745205423676275132814306176, 33784863419151774947801772390979550787019261058248511428405927984467018089567));
  (false, (17917288916861398772698506608472116191709764167171275910352649294325377023743, 114387489986302402071648010279520952964427049010912580371504774172240035942220, 95378610340484941780076764351239656102801182413759429886066442847466682094890));
  (false, (97718458725996283487648491749342005863641392292440075174817083319260752586623, 104961092869127280754914755397582862888070680005548577195586112523392973040696, 64743944330457820567477753547864068685894992768468722214896234287825132699737));
  (false, (101456744981983174567472857303821153583836332580398104418543723220964232427635, 80587930826572999449954904167324437151019763500753270742954412942713972857670, 2536695115816561425683682395993469821974432837078381599468094525051406929120));
  (true, (113502450660138090201023095118266515448318003811339235428548772870475047818441, 52267367602381148103770990225118219830746809804870202038151546851070204384521, 108204633230202804342180092219141883049305165209128862118060368501510978836960));
  (false, (79317611577765242427295224829723883327427291659921430901677371589844905987026, 80425706007936003573561044168599395725136704175958347986356975432771646364013, 16130583104974457859581234174676518720854142277770772215042696463592076096481));
  (true, (29882118531936422426206487258133590711535563643483665810089870635990090723604, 7573926565679487008962273145230983895979170304194370186994582683508673117949, 60572544400198931783510366237770378585968608943873338366779520866123196862502));
  (false, (79285481260525205062795444673790497868433991906886947769997036459256517863138, 51405454826573082744889468670994596993891800960145891710338957447473796686181, 45678485880668531455604637812417263923098675205105189776193879086584832085529));
  (false, (12476700165923669019975909324053734387222545894681087520940803877891133724753, 24602479449990735897005344425285909172029024532107428909551586861334827049302, 2793479176627047364607187833244871066986817662825893291925370908916124109927));
  (false, (25723815490082664381876426955817522735979250261697875340795775674414634281220, 4674957771146063804829892844661564974023932982705133507995274607287635699981, 71001360752976287677030604064469569807891376774219490154717449760718603574731));
  (true, (83169107298468216191654623266250403631954818389545363779337406561436154210473, 73077932736937635913279527596779788934911900475359880076367107849162588055489, 43096550538051709939020806804775916631384024260911190821308413119513793461514));
  (false, (101031839878073007766905987353849064067238419878069608032480254923393959134288, 12205359497688270330417905420472290320062557655639062110019553283400005346726, 27312929818232639006619169134575768388028811226949379149095732314116146151516));
  (true, (98526795970060189754476686582730699302474339119647536585770460379941701402981, 29964550846536264810400004700807331718706496330848531850148317467815830949328, 105252613893879502558401178327614761065330799590870934741025943360136179416407));
  (false, (99882729350188955496112024655952969318201934726752321097141252357300292171091, 38303851229830259364704881382951941491197787476888635150398721563832678065147, 67395793934912137191165063185894914763233204958881919374955775660508575659622));
  (true, (21486870310089735399100878378379048365794106814939574623284869197029084680487, 20945477200182797108213183281055234001479631625343623729332451601413107785891, 107767091140404489743717668268709156968871705017271183244078251008852019381370));
  (false, (44800058861199775258286006650531781676844548367409310466279039558279501968879, 65540069757267064092458843859668619068994236645300633422090458371373922699863, 63717206374858614789365859519844628097950090249798744420231537854705496836003));
  (true, (113666381871365760172228087441556444048009377762912731051142961784123834909696, 93551583369902137126962217054941715281157845844457702267427925100416055313253, 110214909733309805147498032157311482705999952901035302848054200520823729767575));
  (false, (51782284376175384502331420043871971067778797643090278749589561555369219795347, 92664939799351661112939228995352188712274822266761511904677121954784170388005, 98103691232182928319148147550646590082489336867060198782550956040761800444377));
  (false, (85081748019637559473375082322179392062022909387549234383014510954145423912997, 103191948827913784367762355195650332796016467254507459783208945311828986587856, 19075764597190154496273710840109090594899049792254785973738480412687453560762));
  (false, (48175100422561069740606268061961997340417028770328047984242446744068930312228, 33457153547009155498060197275963416741705527725699340368465277356426165573770, 33672861302798746861831134527834309667593909453365325439840232682807304379027));
  (false, (89757990901795890915549253266439203335962929880727187553696541247536676276647, 37136019098395536903698213157524050190061070456835621566158028433012270169360, 49078068868506525509860548710289622482110083309974678142305232714357330993660));
  (true, (100334507680882146805889726520360637638807658109948799018810133492020958808647, 51418598720722504999192795188554367767038942476200963040703445875906864784760, 39035083741767309988452070263416671116682019137903805522619213573767190596111));
  (false, (23082749316085298647002231488347169689335268213333625946771244132454016999704, 25391961514891703411713337690346055729220419540701427209688589793606713662254, 79084447885021605049478029385533509477423467512686689303336152080915151540830));
  (true, (101946019808950123851590307603053353667769116738632659220960565635955986225498, 31952919352204819612874657645377747675005142286317289739385324477202768038018, 55857589356855968361849741430337679328586208023392742847361714640098217227004));
  (false, (50202089498289180642132651717374930045110197976780501742953568674908283689519, 40250788650699912997851574832900601733283932582610383161399465659103900787217, 56428112224581569408984470755376152489850258716499972774566992575872843399386));
  (false, (104663423179306905069486688440117744054721102747340068567159836144227393176687, 98336077959527064009586195350521798833730862606495265865090107284548245708989, 70535136312695120636031571115151508856941070702432796608475504774702839307701));
  (true, (51988724602851010263672519926698828693969878608348921557489164942084197419248, 71107779299437949312688404781811008203970756196528071483270105560669289456495, 69271024239302862871801217757832757954938148844933457864632303475097076974273));
  (false, (67221722628975484207763782148646721427828310552557555488424868930642020149824, 76616331919584797181578309856427636190783816976079113573433584851959123820469, 22855295334842563535060030821283558242441365484790655829045840917665173924824));
  (true, (71329288766293000108813151008612218473537371208732638701215361759466614777852, 17972468661923487239765106274703011256899844914322075443213932137568457012489, 89390576651724262077758219588320866387490019296529902015261743518281194303538));
  (false, (55917603056918388869217204806796659195111882389957877806087498410085118977739, 82316794281910103163987368575818104738009662088910928537774701461174102444523, 59602474627029047604526922466778321837902867269505781067927010516022582849116));
  (true, (58285471050789502114724918631039796667380156202908968960576280840006398380562, 67732135189111245586273637320334514491731366610713414398548673472066705437043, 53117903674556277646490485622453424169376933908656446775050499706259253632373));
  (false, (74201086890581750558494412299250675286961239330199299718615054110745008226884, 38837080533003255735932748963311060580388052429820294802043287463245493483409, 15380631189522129501879607595439750486068992048709505820859049365605548932712));
  (true, (8409912980286575131310144406115463041895330590539991354133657440834582234577, 102195357862258381243521860860718031103006510739455043661603690669024139832214, 111888142751841742550054643455386435235477388436447041507032835670325530147279));
  (false, (60615562762415922468011180616936288211582162292266766258907723278514557081893, 84697421486741226940859682422344908366921674453752437827302834767177547108474, 60022178817515563071874903057040858231437871991502318407432038624309963108980));
  (true, (92395302850532690591059920722639375087496450372400999453459889718450903043238, 86249908339893387656601049346841641575956536720870266137610443750297155252289, 12610651794720472323795638744579377241269269080488182745685411204912678753170));
  (false, (64871977630575883650869573707161510660255886850923308111992898839104434423826, 46704269314069822939347858621247782509940526525689364189475321079605313556573, 27245298085065349653197183634884817501909839777505748094094138721354979304740));
  (false, (52782750339010373277639659597009956703981812742118083397421725189454842929401, 11329268833831770468551311738053718999141115107042460986005533606937112064598, 11065436446264698674628483270387622470128866985779382545250927205486365747458));
  (false, (17979416982649988008027821915382718216461982808736835370416703500359016427318, 62643118116347197695213575658877936551070206446235479411533425692897519607445, 28265499771201649446665929531330512935907313359493744198297667228287193214622));
  (false, (98381728784267280679221051780853764753962373855132446460152149551493454453808, 37675717040983797452412320336921490555141529072978312986993368821077892599288, 2100801917532193936876706343372572565211512619916841827544643739448025868938));
  (false, (76047554527996671335899969581513524690338075282375704560851647290896900713252, 19955014468551733988515510885447727781397989966063090863450516626520895054146, 94214643474824318869860156268811177783108407916518382277139392676993525990679));
  (false, (88619181776191503751835946281067290183817501723334251092999755632983706267704, 46803233976863497525027648133323611442471186650565869181079935958521812845223, 16748042355191493833122756420581278048160023242024464651579982201023687545987));
  (false, (59941941834534698296041136027880839858648767500165929542264199681903107255898, 67831376141548370177402728442045717558887479368993348076955384614500553229964, 74962447649537093433902413117694982049538804861368238363367270952695720974471));
  (true, (35787198233636585486668441842623373798088640441193547338379815219489257045427, 60240211903075054233091648507195775631123269079871885800843872407337134146914, 23136253571661866391135311134266301197799592690668991438259400314875051618959));
  (false, (29918549146354013912591361820707528289416642523319401812687475874000802134465, 106467457756843957867656306111424058196711335685526640996589438160408139462506, 10498590689720241030674068427546181619793742361459020106314335386140163628950));
  (false, (5540921492458933670033714705991094578761424078563855713316025130823055880240, 78857543272442775566233528997761253587114875356141509006515945566256019559019, 27995180111486026115686490993994778211567599579833812988462882507910409591575));
  (true, (106676416769574446623345712047236510522429885816362518570540922537458318004228, 112614658938849238811662623551981973810001517554334286806564854853433907098335, 64614211212086287266207125988129407463313609519069150221281638752181460515274));
  (false, (2942000270609935648083366542613393863018905110021257537897516116620255299881, 9518209014423478775207091150001826697675767154301455805381744761526036537470, 29424630763014102636615019488445493872114275105633794963251212795128598462299));
  (false, (88305340537334021521099654025364253029543247377203504915205743720039744581126, 76182279752974007616469142456359102741875680897460835000923182895464245011192, 81836017726428782992790424170049957337707765363773950672224305356896719362009));
  (false, (50669238939277443036559530905929066095456669867537756482976622159358014707733, 6916332393741357246694647690847681718145569038384093368010760745269910153963, 54768122804963950187641527847626914005942283223543342634133138625742212933150));
  (true, (22817174387553195836789627549905136373857701556262703706852311030757281776417, 92383923071898519689970346703236540749689714143586311075184776001543062260680, 104750809121979316270932758059343423720658425237037153061105229012360056226200));
  (false, (16644660951393855973674190250751469732012023181685314648506520098430942209038, 80968077919525495163137267931174486553144184164084171225057497309715117100219, 44727956823249122525506543323867015963927417960319597027853676133497991821369));
  (false, (77721738523391762924630147301042398838405596627295183216736911920052794927989, 99030824522607496054113764698941730480877465368721280087775353341862112368754, 13787436525015819749461305990572934991849267595635492047225861843388222173079));
  (true, (63434895597251680965169686471470967892666426395650374045281589125762458037355, 64192998107719288326222266522866371976452383636030301363004486484182071685947, 79097023427703216688671868166999533480861574943590882743721889842266702220649));
  (false, (108356335481611806156155389431347867163231724693554200461754951389829074043451, 64975915816874448862877399312796073060519745962751587985675809064290738379692, 95740916291693655656006221448562315109685659420091995947207860709067394298603));
  (true, (41657123992394557752683994525663671351162232707625859198779028269582800822790, 72507981615384922156289431033093824398001479587892619877166229005576375966503, 13589526819568395243186336500184138444755612814672992152761467983287489521550));
  (false, (48352074317342435809387498875710983899780660947820108564107202427007747981497, 91320259318012949509106728872480831682706365360777278221502135659584161421218, 91754318863192392531576470514055177287810494542746844464927292845259361782782));
  (false, (12690360593110394826704006961873929602929969653201095529247395051389288690166, 786338512230545784044297622330114658868074469174418127382326452251272052608, 52686955236912277946303898012820155835836326868796026664404803302762237267500));
  (false, (21313726642268385879281246655155996488496328849092996223267787743103483939434, 114441607878021833315909567699826474371865665369920131403723764819600243616381, 108178652220035749205735278093909357526695238484158726255299178041705905779518));
  (true, (51520094627149754528986815996826886808620798379739728398078422281313741191158, 75738909668577794173553789121657460463167609356574203445251758550622726769949, 792818248539869046581532430900954388592648084364123143322234287873905370797));
  (false, (82892442300728063806333111187653416635648437323365060860247542561987034514200, 67799080662620851387267496570558393057530119149509523571095074542201213356025, 24355686164282955191853728795891213019087494502977979506244985904935518166739));
  (true, (112921115703550306959582155439340290265729175792986268634848893801769988251529, 65037972220366384218120878603062391908587796800895959455340344910692294051643, 23788727539877094782844733842427022657140469423735319586764949365975408049962));
  (false, (18202062695550159763349440610884848534753488346083167178675866101821961297466, 93167905138243561038239678377068982045459575490405170518107875517256687400238, 81337818561913432131814652066712503701205268537107833715676848696502265001990));
  (true, (34842837085393174878793183152570636489204782370625928096205681892709805200353, 72316991624834098949565473281255508163783458168258306344909930081339190988633, 70272973168108327863290561484919294000146000451349501205902159087960612815920));
  (false, (68435816636881291797357906240378283807556119000924987577139711960774981314063, 95793957132790931889925352816377851564837125834855187030491061534103659341671, 6296918908035423805343172318205452342475554837676627466356102564294761516145));
  (true, (63384865572840069644322123122859019536021301534227366552386958930044628228440, 56752880666762252030623604823490516609171856729396932926925991560016584608231, 33324227957471103814016999008191428968738141547203257225227719919533696371789));
  (false, (26188305049824507884430290398272067653627112442264140371488500194102287553887, 75386489840775035455887275244341701753005833310447577446514953521893606292851, 33988402688873920890009765161547197622233525871599788626458623708185655244390));
  (true, (81211401235149801031749625473718946512541446153657313010822652011827187509023, 55814994149819551098850238342109183259615940323882905622946619976540718246216, 77333413395757885873724594406328895971683253178035982587739542551999083940886));
  (false, (77492603318461742408846410155501485322658825156642295042648892140131057939649, 96496065383759008818071846375952635197754013971779186772710263956572260341024, 46531779432688081434693499191989622071921056931251549451300902243957425682475));
  (false, (33269224662029628187891873891495079072217552764465210503204702453631841112623, 95702333526266801655656497630439867593818437798729608392389189038687796846663, 24617818712601706887503813406879766515740193797514902739220230733156543811015));
  (false, (22848586835528021161804181190363154286975039860160959066667294077472228681626, 94384887921045422999492617638704884741779570834893635619596980587567348861689, 94939679110545554156368971291683132006294212118354781229046909718623044625679));
  (false, (60647960589154162456116625037242461253549058073754107070205525939344603867724, 90173334287720431342342230860533080591834961164809624331603345496502360348229, 68131371782468966486349963862422390328549636844571307586681623370800695256764));
  (false, (66452607285560517587209859627846814321664544465190855503262364928422173003514, 44470074041023143100613353054432956938600482863940872394128590865314597455778, 97237769509532891926305708027995404442468608981794232350938234125661950680876));
  (false, (15194674316384863621717380315124653434476045830981825065847969413772449438056, 53026465594168043754325029197597353421481449732566160167173323521499063085169, 35144249645782474858912141140770927671698124891237999419141380727522036390652));
  (true, (111692224709309128906443648160563009158223102762065234877519038104473919961341, 78104676530329421771483096719429367333726433067826223200272179679182223793057, 33237425876558799111108041969601893460101609269771145883212394407650159156232));
  (false, (13510516315557075394601493148315223024559882248702790587584583966467516468558, 24875444025794764977377917323515067641274724275451152813706986971684117844718, 23478804451497447199266565082643093514247827824224388901784526549087019184760));
  (true, (8952196379362440063567316030310797731526515094017437777644427508285612031946, 41486023222149525295886620670110442971288688616448745387420011319442546481229, 114883261284407670844810231461771258846788621587038780220057752243758576039274));
  (false, (22045536325258927045902247979009160965365546784513413459738658818404880003456, 58372466992742095076975490720973820851031508057734472077244488065603779961894, 76842335028076169078547277450243262323354951152499852261667830819237657026258));
  (false, (49801351535245549891795075594624626451389968303011886731827937918206012478390, 41244009889663799277031024632111590614529422538301817520662035808794631590067, 53164587710371382377027409701147701447894575512978106812219789011790405709759));
  (true, (56954237526427550240609365045741310682305357054606478552418676634252722108391, 20093612013514535128519974245465954381741713862232783980978358115323625515064, 22331686104192712355810864419142023488796695256501275771730735795216569309520));
  (false, (62626354950496659603220716944580369088408219498859661674959718818324141242070, 41597156289266308060328272416443130110062004683353871210363467021558895676254, 55876301133744792196248975899301355865925659158326714953848285868395137366384));
  (true, (20200655539827654259808801123354365481407421188512734362661587934591779266, 34970048797499177088606877250699710013294525565382453250713032568405243293701, 72095148975282749914408760000213053140763733962352405402530277142213480051306));
  (false, (56041081356284773538029679441900278813664003519955461335166558000010070630648, 18130435008347084557716495797255563022470088488467540700050290139767150555745, 103565870048709454085474576299558942055229517438687016509675367451272636222364));
  (false, (65419757932706795957722263034475886870382949075289294620411745603971822487123, 93826988341780574304104338996904594776177370175468627243303426542065096767695, 47016166965670978763287719954539182812926414477554648597508383813676089460719));
  (false, (58670364141903144190033725863375996269527346748248183671879628037172887840917, 111418607153716346847654182339545559049640268415055366250889651610130957803886, 23446019594369056944903641220717016115678399663311415612410137297691744944003));
  (true, (101061378520060461533627108111770864006906442228020641265956607284816182204113, 11905136837925990167125870848548710974275026554658846905472913701216835640399, 6540585230195705138406028173816314271799504348834599919183675968090464514581));
  (false, (95666383395686911311057960078132374100412089432589548975568609097106209209736, 52702031756468839207703679285438396299578924906100142255950958973368195547084, 109718208058755724941829519656367614907035972416430772103735958040233163288912));
  (false, (10831648119430799871889083052124880215399669290381074356774615880618197814217, 23632584202161906901500388912186256487815562507467378374199368201651353883930, 77061559841897170847602724769907157754226676373620614714918146242997277413329));
  (false, (39098547739539937068078022596360497667176932899353819050728738266640363110358, 107423002663891851488553227202923115038982155302729014434580301992650443859887, 84110289214177168131345248841938493853727053113876927019715116788389722899407));
  (false, (95186534005959426752738700265948988153114811067129013229090728791409590689259, 20529825194981371258767600338965496243084568426042125481645625384685236958722, 20753206874349058755552413006679455619300959299814444959527956760403496102114));
  (true, (50639878652734719235736327756843895907240525397949547458495145289556516113189, 75192713240409755265506334812396130100717059713503033193001976502365793086478, 38462513750807493334184019710669544841229920826236448651584417339815480198715));
  (false, (49223244427054520955843832287066038924757099049243929491916866437952974725323, 71659386665878749515907129988467247643520961304102713609488302983484200515331, 69143828696032280945361092012614544331561859242177140624650194300217366585464));
  (true, (1825375343622467773003016076483187816878429145879623636009279384232964222577, 88377166241379691704888459821807426122486161906036773425610780539162636078163, 12654124831535929535209349817775904608223618846206892386008874473273269216996));
  (false, (72801134589483928479815002349618506305253906042423267398691775093682938827374, 4094689513496686434427417109609677754503095927484571685446944688025664494708, 26036875333881108969845722818412733038028106870474135639286873569112399362341));
  (true, (39763572845748830934039392417798479457273063770450873842927954111065653303099, 21712414215183598770628009440019433585369266449612839541716396976633532132353, 75996708887626114574788486394000465197462878450191101988855450382644972248441));
  (false, (89425035235315578148713495309671874363793369259679244967390544358066223943843, 57961998574177808497382800634831724885597456347219513542777046473140111853456, 90886176739139355471230013327737806878955704535115252598443007224731267093518));
  (false, (51455885897006068048644936205162269438600593449706666083456768226238950720229, 107680705078451397057615838325105156025375002677515622563255867534411442464817, 84036072909905407274033156948249238697727845854648838061144917269478494272359));
  (true, (55817693123570646978424138787570274514710715485165741035137514998931875810454, 61346742845307922256324506502240021643600304736969561434221322281317189182362, 102316393729454412167987503306836313954128694469808694111741793393582651916508));
  (false, (36421244190031273223991374518501508892856305461645190633139421584364841162567, 89430796399842656097305775367660877531024821662500805710540084202075922902971, 105231290441461320241135310238064541450444588088156485676975039399598884656175));
  (true, (12194752434022233639538245582793916647047575923211954428176177471519212112365, 21391769614266281849239329018699600176023944953621848695351817313108881714937, 75418776508004200750872641089596504168704890178356472015831702158911564062930));
  (false, (53117191615080459420987992226303037775793732493083094527745512365129544826456, 78664679217826509043177538127001961807092975947172625720573179621810614409164, 50694886229067893683339910583862387068042832719336691024998435892514133663618));
  (true, (112173868511523780922724921527772157504499291039456391982596920246832991130747, 77599350998939290513950069203865920526302847917310698207147715721279174158069, 75210907663816946339689210112491594119587233868271724950485700816684583034691));
  (false, (75272056725795300321503093992824794079662762673232087986370925401111458665124, 7461504221161515400530555816437134018519526906843437597241469240875374511996, 46219686588168098052532454727572272041619120812770834243144339019245380959490));
  (true, (90544081952303876481160021344519491447684047061598999809111839366856258609628, 41659343039895455379441506297851255651629979089192526902616792916995422919255, 25862768950936630325089479767021768331100120189154555785431884002340107317702));
  (false, (77330317544131864735026133816989358916812775703881966728717285289586889974540, 86323849168076614225365523044497341984554809321608130382346457526449980195454, 57376962252941282535018403200716348747721039255824423265820869653021646317840));
  (false, (14040928579254175916657579776440052793710362054857849909936213799926246862474, 81428241984056745787217810105011215475768395332234766463340345543380278513355, 87667826310393036634987440629180794807016489522366733514886143807433789929121));
  (true, (102661724029902234353988517379259687097402600275514464147711283907771719400966, 74683224780356179437236785441359732938298254229655651297245649665581835033657, 78957089658096908262333982709464934492019170124893933775131266153733161155860));
  (false, (69036142163912602833515912223721357576771690810870366363513752256911429270573, 46190126899152742227078144300146560688890980070824043834259581062527165558110, 70108212845017353119521787686534973800638739676766094650742406143818561581289));
  (false, (39917280878884450142191004198200313938256126769396899537226304890124818360501, 94182055034708225279360982807096561984083690389842941486367173404047953087643, 64693368786855819791690269288139069229141282280361728000114649866509498798223));
  (true, (69978815322922036861489070920945749506025901207791951596249486258315632916122, 78651530915843008016984119156933083728477036691268246579269941192390848703620, 107014554589243047118243258071434479580540677593692990830622418889359606810458));
  (false, (54172702827103426527983311628536060373058921620814897825261386459252995023151, 21036227965895469624356786878932583634594290285986121227892129812356742494770, 34308706082102795709175001857200107141904042908360164008673018773912137185280));
  (true, (89010983248535398645021115695077815060254039109858059877933117311558969220578, 6334736326542833591842771590684117074992570982760703655800394058489027663619, 14480494306962493587657050088929978405238266197229390258926916945372006016767));
  (false, (46171540316540682573706888821311768638618100717031523925513504875932533222564, 49888405629855961626955584842279072757541453759023999426543683444186650502190, 92616708877633458749200182170824530370827637462141316935508563293620742522468));
  (true, (76932401888654483642072157031031289463684604329855925205418255624124485253495, 31917216523727087842618807120698102281172601283720573811627059558126439876466, 35969907509232388304671118065463874329119070247070508133150672290210949094840));
  (false, (96677067420128333342799025524427875014653624228890556646460441785985878392944, 62783346704017691226146564283593593552248921938832181810753289193471200129023, 55453785338710331071675741549436415334234702843132664178405468963487949087393));
  (false, (58961381589893163918663728586082788656150077113162352431834586883582033212783, 105926165545332377990488543851800940150614126429263816300371665517389207909418, 71928033974782567062659765273523436282422875633453457045037178301687193874000));
  (false, (87680865835615190267110681927088106472698309656271670882025763034691412507215, 84043586523321011630126021885407472016584239848654862246261576690434433638755, 29371202457421701296115224903159726157094995585979002920957454684905644561670));
  (true, (18358297684480223754671752099897533785202411806824685283694721974728614884740, 97732805848332559836980449683784322348299344826215797572212723820160087540826, 50839605730202998667516556025130714497681949498481327371207069344498469733052));
  (false, (84621034717962395629379727909160493697260953578429099293112934323296485501003, 62734929862317013780178511356264406183221501446994694460614538859838517066545, 85809971922096650212667541464055255812521071240958726856450200758390295461454))
].

lemma k1_phi_G :
  K1.ec_mul K1_LAM_val G_K1 = k1_phi G_K1.
proof.
  have hst0_v : valid_proj (lift_proj (0, 1, 0))
    by rewrite /valid_proj /lift_proj /= k1_inzmod0 /= k1_inzmod1 oner_neq0.
  have hst0_pt : proj_to_pt (lift_proj (0, 1, 0)) = K1.ec_mul 0 G_K1
    by rewrite /proj_to_pt /lift_proj /= k1_inzmod0 /= K1.ec_mul_0.
  have htr : check_k1_tr (0, 1, 0) k1_lam_tr; first by [].
  have hsc : k1_tr_scalar 0 k1_lam_tr = K1_LAM_val; first by [].
  have hlast : k1_tr_last (0, 1, 0) k1_lam_tr =
               (84621034717962395629379727909160493697260953578429099293112934323296485501003,
                62734929862317013780178511356264406183221501446994694460614538859838517066545,
                85809971922096650212667541464055255812521071240958726856450200758390295461454);
    first by [].
  have [_ hpt] := check_k1_tr_sound k1_lam_tr (0, 1, 0) 0 hst0_v hst0_pt htr.
  rewrite -hsc -hpt hlast /proj_to_pt /lift_proj /G_K1 /=.
  pose X := K1.Fp.inzmod 84621034717962395629379727909160493697260953578429099293112934323296485501003.
  pose Y := K1.Fp.inzmod 62734929862317013780178511356264406183221501446994694460614538859838517066545.
  pose Z := K1.Fp.inzmod 85809971922096650212667541464055255812521071240958726856450200758390295461454.
  have hZ : Z <> K1.Fp.zero.
  - case: (Z = K1.Fp.zero) => [hz | //].
    have : K1.Fp.asint Z = K1.Fp.asint K1.Fp.zero by rewrite hz.
    by rewrite /Z K1.Fp.inzmodK K1.Fp.zeroE; smt().
  rewrite -/X -/Y -/Z ifF; first by [].
  have hx : X / Z = k1_beta * K1.Fp.inzmod Gx_K1.
  - apply (mulfI Z hZ).
    have ->: Z * (X / Z) = X * (Z * inv Z) by ring.
    rewrite (mulfV Z hZ) mulr1 /X /Z /k1_beta -!inzmodM.
    by apply K1.Fp.asint_inj; rewrite !K1.Fp.inzmodK.
  have hy : Y / Z = K1.Fp.inzmod Gy_K1.
  - apply (mulfI Z hZ).
    have ->: Z * (Y / Z) = Y * (Z * inv Z) by ring.
    rewrite (mulfV Z hZ) mulr1 /Y /Z -!inzmodM.
    by apply K1.Fp.asint_inj; rewrite !K1.Fp.inzmodK.
  by rewrite hx hy.
qed.

lemma k1_phi_eq_lam_mul (Q : K1.pt) :
  K1.on_curve Q =>
  k1_phi Q = K1.ec_mul K1_LAM_val Q.
proof.
  move=> hQ; case: (k1_cofactor1 Q hQ) => d [_ ->].
  rewrite k1_phi_mul 1:G_K1_on_curve -k1_phi_G -!K1.ec_mul_mul 1:G_K1_on_curve 1:G_K1_on_curve.
  by rewrite (IntID.mulrC d K1_LAM_val).
qed.
