require import AllCore IntDiv Ring StdOrder ZModP.
import Ring.IntID IntOrder.

(* ============================================================================ *)
(* Axiom-free Short Weierstrass Elliptic Curve Group Law over F_p (p prime > 3) *)
(* Used by secp256k1 and P-256 verification without introducing any axioms.     *)
(* ============================================================================ *)

abstract theory ShortWeierstrass.

const p : { int | prime p /\ 3 < p } as p_props.

clone import ZModField as Fp with
  op p <- p
  proof prime_p by smt(p_props).
import Fp.ZModpField.

const a_int : int.
const b_int : { int |
  forall (x : Fp.zmod),
    x * x * x + Fp.inzmod a_int * x + Fp.inzmod b_int <> Fp.zero
} as no_order2.

op a : Fp.zmod = Fp.inzmod a_int.
op b : Fp.zmod = Fp.inzmod b_int.

op f2 : Fp.zmod = Fp.one + Fp.one.
op f3 : Fp.zmod = Fp.one + Fp.one + Fp.one.

lemma p_gt3 : 3 < p by smt(p_props).
lemma p_prime : prime p by smt(p_props).

lemma f2_eq : f2 = Fp.inzmod 2.
proof. by apply/Fp.asint_inj; rewrite Fp.addE Fp.oneE Fp.inzmodK; smt(p_gt3). qed.

lemma f3_eq : f3 = Fp.inzmod 3.
proof. by apply/Fp.asint_inj; rewrite !Fp.addE Fp.oneE Fp.inzmodK; smt(p_gt3). qed.

lemma f2_neq0 : f2 <> Fp.zero.
proof.
  rewrite f2_eq Fp.inzmod_eq0P dvdzE modz_small; smt(p_gt3).
qed.

lemma f3_neq0 : f3 <> Fp.zero.
proof.
  rewrite f3_eq Fp.inzmod_eq0P dvdzE modz_small; smt(p_gt3).
qed.

(* Affine curve points *)
type pt = [
  | ECInf
  | ECAff of Fp.zmod & Fp.zmod
].

op on_curve (P : pt) : bool =
  with P = ECInf => true
  with P = ECAff x y => y * y = x * x * x + a * x + b.

lemma aff_y_neq0 (x y : Fp.zmod) :
  on_curve (ECAff x y) => y <> Fp.zero.
proof.
  move=> /= hc; case (y = Fp.zero) => [hy | //].
  have h0 : x * x * x + a * x + b = Fp.zero by rewrite -hc hy; ring.
  by have := no_order2 x; rewrite -/a -/b h0.
qed.

op ec_neg (P : pt) : pt =
  with P = ECInf => ECInf
  with P = ECAff x y => ECAff x (-y).

op line_slope (x1 y1 x2 y2 : Fp.zmod) : Fp.zmod =
  if x1 = x2 then (f3 * x1 * x1 + a) / (f2 * y1)
  else (y2 - y1) / (x2 - x1).

op ec_add (P Q : pt) : pt =
  with P = ECInf, Q = _ => Q
  with P = _, Q = ECInf => P
  with P = ECAff x1 y1, Q = ECAff x2 y2 =>
    if x1 = x2 /\ y1 = -y2 then ECInf
    else
      let lam = line_slope x1 y1 x2 y2 in
      let x3  = lam * lam - x1 - x2 in
      let y3  = lam * (x1 - x3) - y1 in
      ECAff x3 y3.

op ec_dbl (P : pt) : pt = ec_add P P.

lemma ec_neg_on_curve (P : pt) :
  on_curve P => on_curve (ec_neg P).
proof.
  by case: P => //= x y <-; ring.
qed.

lemma ec_neg_invol (P : pt) : ec_neg (ec_neg P) = P.
proof.
  case: P => [|x y] //=; by rewrite opprK.
qed.

lemma ec_neg_inj (P Q : pt) : ec_neg P = ec_neg Q => P = Q.
proof.
  by move=> h; rewrite -(ec_neg_invol P) -(ec_neg_invol Q) h.
qed.

lemma ec_add_0l (P : pt) : ec_add ECInf P = P by case: P.
lemma ec_add_0r (P : pt) : ec_add P ECInf = P by case: P.

(* Line cubic identity: if y^2 = x^3 + ax + b and line y = l*x + d intersects (x1, y1), (x2, y2),
   then x^3 + ax + b - (l*x + d)^2 = (x - x1)(x - x2)(x - (l^2 - x1 - x2)). *)
lemma cubic_line_factor (x1 y1 x2 y2 l d x : Fp.zmod) :
  y1 * y1 = x1 * x1 * x1 + a * x1 + b =>
  y2 * y2 = x2 * x2 * x2 + a * x2 + b =>
  y1 = l * x1 + d =>
  y2 = l * x2 + d =>
  (x1 = x2 => f2 * y1 * l = f3 * x1 * x1 + a) =>
  x * x * x + a * x + b - (l * x + d) * (l * x + d) =
  (x - x1) * (x - x2) * (x - (l * l - x1 - x2)).
proof.
  move=> hc1 hc2 hl1 hl2 htan.
  have hd : d = y1 - l * x1 by rewrite hl1; ring.
  case: (x1 = x2) => hx.
  - subst x2.
    have hder : f2 * y1 * l = f3 * x1 * x1 + a by apply htan.
    have ha : a = f2 * y1 * l - f3 * x1 * x1 by rewrite hder; ring.
    have hb : b = y1 * y1 - x1 * x1 * x1 - a * x1 by rewrite hc1; ring.
    rewrite hb ha hd /f3 /f2; ring.
  - have hl : y2 - y1 = l * (x2 - x1) by rewrite hl1 hl2; ring.
    have h1 : y2 * y2 - y1 * y1 = (x2 * x2 * x2 + a * x2 + b) - (x1 * x1 * x1 + a * x1 + b) by rewrite hc1 hc2.
    have h2 : (x2 - x1) * (x2 * x2 + x1 * x2 + x1 * x1 + a - l * l * (x1 + x2) - f2 * l * d)
            = ((x2 * x2 * x2 + a * x2 + b) - (x1 * x1 * x1 + a * x1 + b)) - (y2 * y2 - y1 * y1)
      by rewrite hl1 hl2 /f2; ring.
    have hc_diff : (x2 - x1) * (x2 * x2 + x1 * x2 + x1 * x1 + a - l * l * (x1 + x2) - f2 * l * d) = Fp.zero.
    + by rewrite h2 h1; ring.
    have hnz : x2 - x1 <> Fp.zero by smt(@Fp).
    have hc1_0 : x2 * x2 + x1 * x2 + x1 * x1 + a - l * l * (x1 + x2) - f2 * l * d = Fp.zero.
    + apply (Fp.ZModpField.mulfI (x2 - x1) hnz); rewrite Fp.ZModpField.mulr0; exact hc_diff.
    have ha : a = -(x2 * x2 + x1 * x2 + x1 * x1) + l * l * (x1 + x2) + f2 * l * d.
    + by rewrite -(subr0 a) -hc1_0; ring.
    have hb : b = y1 * y1 - x1 * x1 * x1 - a * x1 by rewrite hc1; ring.
    rewrite hb ha hd /f2; ring.
qed.

lemma ec_add_on_curve (P Q : pt) :
  on_curve P => on_curve Q => on_curve (ec_add P Q).
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1] /=; [by rewrite ec_add_0l | move=> hc1].
  case: Q hQ => [|x2 y2] /=; [by exact hc1 | move=> hc2].
  case: (x1 = x2 /\ y1 = -y2) => // hnop /=.
  pose lam := line_slope x1 y1 x2 y2.
  pose d   := y1 - lam * x1.
  pose x3  := lam * lam - x1 - x2.
  pose y3  := lam * (x1 - x3) - y1.
  have hl1 : y1 = lam * x1 + d by rewrite /d; ring.
  have hl2 : y2 = lam * x2 + d.
  - rewrite /d /lam /line_slope.
    case: (x1 = x2) => hx.
    + have hy_neq : y1 <> -y2 by smt().
      have hy : y1 = y2.
      * have : (y1 - y2) * (y1 + y2) = Fp.zero.
        - have -> : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
          by rewrite hc1 hc2 hx; ring.
        rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
      by rewrite -hx -hy; ring.
    + by field; smt(@Fp).
  have htan : x1 = x2 => f2 * y1 * lam = f3 * x1 * x1 + a.
  - move=> hx; rewrite /lam /line_slope hx /=.
    have hy_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
    by rewrite ?invfM; field; smt(@Fp f2_neq0).
  have hcub := cubic_line_factor x1 y1 x2 y2 lam d x3 hc1 hc2 hl1 hl2 htan.
  have hy3_eq : y3 = -(lam * x3 + d) by rewrite /y3 /d; ring.
  have hdiff : x3 * x3 * x3 + a * x3 + b - y3 * y3 = Fp.zero.
  - by rewrite hy3_eq mulrNN hcub -/x3; ring.
  by move: hdiff; rewrite subr_eq0 => <-.
qed.

lemma ec_dbl_on_curve (P : pt) :
  on_curve P => on_curve (ec_dbl P).
proof. by move=> hP; apply ec_add_on_curve. qed.

lemma ec_add_comm (P Q : pt) :
  on_curve P => on_curve Q => ec_add P Q = ec_add Q P.
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1] /=; [by rewrite ec_add_0l ec_add_0r | move=> hc1].
  case: Q hQ => [|x2 y2] //= hc2.
  have hopp : (x1 = x2 /\ y1 = -y2) <=> (x2 = x1 /\ y2 = -y1) by smt(@Fp).
  rewrite hopp; case: (x2 = x1 /\ y2 = -y1) => // hnop /=.
  case: (x1 = x2) => hx.
  - subst x2.
    have hy : y1 = y2.
    + have hsq : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
      have : (y1 - y2) * (y1 + y2) = Fp.zero by rewrite hsq hc1 hc2; ring.
      rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
    by subst y2.
  - have hne : x2 <> x1 by smt().
    rewrite /line_slope !ifF //=.
    have hlam : (y2 - y1) / (x2 - x1) = (y1 - y2) / (x1 - x2) by field; smt(@Fp).
    rewrite -!hlam; pose l := (y2 - y1) / (x2 - x1).
    pose x3 := l * l - x1 - x2.
    have hx3 : l * l - x1 - x2 = l * l - x2 - x1 by ring.
    rewrite -hx3 -/x3.
    have hy3 : l * (x1 - x3) - y1 = l * (x2 - x3) - y2.
    + by rewrite /l; field; smt(@Fp).
    by rewrite hy3.
qed.

(* Cancellation: (P + Q) + (-Q) = P *)
lemma ec_add_cancel (P Q : pt) :
  on_curve P => on_curve Q => ec_add (ec_add P Q) (ec_neg Q) = P.
proof.
  move=> hP hQ.
  case: P hP => [|x1 y1] /=; [case: Q hQ => [|x2 y2] //= _; by rewrite ?opprK | move=> hc1].
  case: Q hQ => [|x2 y2] //= hc2.
  have hy2_nz : y2 <> Fp.zero by exact (aff_y_neq0 x2 y2 hc2).
  have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
  case: (x1 = x2 /\ y1 = -y2) => [ [hx hy] /= | hnop /=].
  - by subst x2; rewrite -hy.
  pose l := line_slope x1 y1 x2 y2.
  pose d := y1 - l * x1.
  pose x3 := l * l - x1 - x2.
  pose y3 := l * (x1 - x3) - y1.
  have hc3 : on_curve (ECAff x3 y3).
  - by have := ec_add_on_curve (ECAff x1 y1) (ECAff x2 y2) hc1 hc2; rewrite /= ifF //=.
  rewrite /=.
  have hl1 : y1 = l * x1 + d by rewrite /d; ring.
  have hl2 : y2 = l * x2 + d.
  - rewrite /d /l /line_slope; case: (x1 = x2) => hx.
    + have hy : y1 = y2.
      * have hsq : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
        have : (y1 - y2) * (y1 + y2) = Fp.zero by rewrite hsq hc1 hc2 hx; ring.
        rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
      by rewrite -hx -hy; ring.
    + by field; smt(@Fp).
  have htan : x1 = x2 => f2 * y1 * l = f3 * x1 * x1 + a.
  - move=> hx; rewrite /l /line_slope hx /=.
    by rewrite ?invfM; field; smt(@Fp f2_neq0).
  have hy3_eq : y3 = -(l * x3 + d) by rewrite /y3 /d; ring.
  (* Notice: (ECAff x3 y3) + (ECAff x2 (-y2)): check x3 = x2 *)
  case: (x3 = x2) => hx3.
  - (* x3 = x2 => either y3 = y2 (so (ECAff x3 y3) = ec_neg (ECAff x2 (-y2))) or y3 = -y2 *)
    have hy3_sq : (y3 - y2) * (y3 + y2) = Fp.zero.
    + have := hc3; rewrite /= => hc3'.
      have -> : (y3 - y2) * (y3 + y2) = y3 * y3 - y2 * y2 by ring.
      by rewrite hc3' hc2 hx3; ring.
    (* Check if y3 = -y2: then y2 = l*x2 + d => x3 = x2 => (y2) = l*x3 + d = -y3!Wait: y3 = -(l*x3+d) = -(l*x2+d) = -y2! *)
    have hy3_neg : y3 = -y2 by rewrite hy3_eq hx3 -hl2.
    have hy3_nneg : y3 <> y2.
    + case: (y3 = y2) => [heq | //] /=.
      have h0 : y2 + y2 = Fp.zero by rewrite -{2}heq hy3_neg; ring.
      have h0' : f2 * y2 = Fp.zero by rewrite /f2 mulrDl mul1r h0.
      by have := Fp.ZModpField.mulf_neq0 f2 y2 f2_neq0 hy2_nz; rewrite h0'.
    have hy_f : (y3 = y2) = false by smt().
    rewrite opprK hy_f /=.
    (* Evaluate formal tangent identity via cubic_line_factor at x2 + 1 and x2 - 1 *)
    have hp1 := cubic_line_factor x1 y1 x2 y2 l d (x2 + Fp.one) hc1 hc2 hl1 hl2 htan.
    have hm1 := cubic_line_factor x1 y1 x2 y2 l d (x2 - Fp.one) hc1 hc2 hl1 hl2 htan.
    pose l2 := line_slope x3 y3 x2 (-y2).
    have hl2_eq : l2 = -l.
    + rewrite /l2 /line_slope hx3 /= -/y3 hy3_neg /=.
      have hsub :
        ((x2 + Fp.one) * (x2 + Fp.one) * (x2 + Fp.one) + a * (x2 + Fp.one) + b - (l * (x2 + Fp.one) + d) * (l * (x2 + Fp.one) + d)) -
        ((x2 - Fp.one) * (x2 - Fp.one) * (x2 - Fp.one) + a * (x2 - Fp.one) + b - (l * (x2 - Fp.one) + d) * (l * (x2 - Fp.one) + d)) =
        ((x2 + Fp.one - x1) * (x2 + Fp.one - x2) * (x2 + Fp.one - x3)) -
        ((x2 - Fp.one - x1) * (x2 - Fp.one - x2) * (x2 - Fp.one - x3)) by rewrite hp1 hm1.
      have hl_tan : f3 * x2 * x2 + a = f2 * y2 * l.
      * have hrhs0 : ((x2 + Fp.one - x1) * (x2 + Fp.one - x2) * (x2 + Fp.one - x3)) -
                     ((x2 - Fp.one - x1) * (x2 - Fp.one - x2) * (x2 - Fp.one - x3)) = f2.
        - rewrite -/x3 hx3 /f2; ring.
        have hlhs0 : ((x2 + Fp.one) * (x2 + Fp.one) * (x2 + Fp.one) + a * (x2 + Fp.one) + b - (l * (x2 + Fp.one) + d) * (l * (x2 + Fp.one) + d)) -
                     ((x2 - Fp.one) * (x2 - Fp.one) * (x2 - Fp.one) + a * (x2 - Fp.one) + b - (l * (x2 - Fp.one) + d) * (l * (x2 - Fp.one) + d)) =
                     f2 * (f3 * x2 * x2 + a - f2 * y2 * l) + f2.
        - by rewrite hl2 /f3 /f2; ring.
        have hfz : f2 * (f3 * x2 * x2 + a - f2 * y2 * l) = Fp.zero.
        - have -> : f2 * (f3 * x2 * x2 + a - f2 * y2 * l) = (f2 * (f3 * x2 * x2 + a - f2 * y2 * l) + f2) - f2 by ring.
          by rewrite -hlhs0 hsub hrhs0; ring.
        have h0 : f3 * x2 * x2 + a - f2 * y2 * l = Fp.zero by move: hfz; rewrite Fp.ZModpField.mulf_eq0; smt(f2_neq0).
        by move: h0; rewrite subr_eq0.
      by rewrite hl_tan ?invfM; field; smt(@Fp f2_neq0).
    rewrite -/l2 hl2_eq /=.
    have hx4 : (-l) * (-l) - x3 - x2 = x1 by rewrite /x3; ring.
    have hy4 : (-l) * (x3 - ((-l) * (-l) - x3 - x2)) - y3 = y1.
    + rewrite hx4 hx3 hy3_neg hl2 hl1; ring.
    by rewrite hy4 hx4.
  - (* x3 <> x2: then chord through (x3, y3) and (x2, -y2) has slope l2 = ( -y2 - y3 ) / (x2 - x3) = -l! *)
    rewrite /=.
    pose l2 := line_slope x3 y3 x2 (-y2).
    have hnz : x2 - x3 <> Fp.zero by smt(@Fp).
    have hl2_eq : l2 = -l.
    + rewrite /l2 /line_slope /= ifF //=.
      have hnum : -y2 - y3 = -l * (x2 - x3) by rewrite hy3_eq hl2; ring.
      rewrite hnum; field; smt(@Fp).
    rewrite -/l2 hl2_eq /=.
    have hx4 : (-l) * (-l) - x3 - x2 = x1 by rewrite /x3; ring.
    have hy4 : (-l) * (x3 - ((-l) * (-l) - x3 - x2)) - y3 = y1.
    + by rewrite hx4 /y3; ring.
    by rewrite hy4 hx4.
qed.

(* Helper: (-2y_1)*(l) vs cubic_line_factor finished cleanly. Now prove collinearity symmetry:
   If P + Q = -R (with P, Q, R on curve and none ECInf, P <> -Q), then Q + R = -P and R + P = -Q! *)
lemma ec_neg_sum_cyc (P Q R : pt) :
  on_curve P => on_curve Q => on_curve R =>
  ec_add P Q = ec_neg R => ec_add Q R = ec_neg P.
proof.
  move=> hP hQ hR.
  case: P hP => [|x1 y1] /=; [move=> heq; rewrite ec_add_0l in heq; move: heq; case: R hR => /= [->|x3 y3 _ ->] //= | move=> hc1].
  case: Q hQ => [|x2 y2] /=; [move=> heq; rewrite ?ec_add_0r in heq; by rewrite ?ec_add_0l -(ec_neg_invol R) -heq /= | move=> hc2].
  case: R hR => [|x3 y3] /=; [move=> heq; move: heq; rewrite /=; case: (x1 = x2 /\ y1 = -y2) => [[-> ->] _ | /= //]; by rewrite ?ec_add_0r /= ?opprK | move=> hc3 heq].
  - (* P, Q, R all affine! If P = -Q then ECInf = ec_neg R (impossible). So P + Q is affine = (x3, -y3). *)
    have hnop : !(x1 = x2 /\ y1 = -y2) by case: (x1 = x2 /\ y1 = -y2) heq => //.
    move: heq; rewrite /= ifF //= => -[hx3 hy3].
    pose l := line_slope x1 y1 x2 y2.
    case: (x2 = x3 /\ y2 = -y3) => [[hx23 hy23]|hnop23].
    + have hinf := ec_add_cancel (ECAff x1 y1) (ECAff x2 y2) hc1 hc2.
      have hPQ : ec_add (ECAff x1 y1) (ECAff x2 y2) = ECAff x2 y2
        by rewrite /= ifF //= -/l hy3 hx3 -hx23 -hy23.
      by move: hinf; rewrite hPQ /= opprK /=.
    + have hl1 : y1 = l * x1 + (y1 - l * x1) by ring.
      have hl2 : y2 = l * x2 + (y1 - l * x1).
      * rewrite /l /line_slope; case: (x1 = x2) => hx.
        - have hy : y1 = y2.
          + have hsq : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
            have : (y1 - y2) * (y1 + y2) = Fp.zero by rewrite hsq hc1 hc2 hx; ring.
            rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
          by rewrite -hx -hy; ring.
        - by field; smt(@Fp).
      have htan : x1 = x2 => f2 * y1 * l = f3 * x1 * x1 + a.
      * move=> hx; rewrite /l /line_slope hx /=.
        have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
        by rewrite ?invfM; field; smt(@Fp f2_neq0).
      have hmy3 : -y3 = -(l * x3 + (y1 - l * x1)) by rewrite -hy3 hx3 /l; ring.
      have hl3 : y3 = l * x3 + (y1 - l * x1) by rewrite -(Fp.ZModpField.opprK y3) hmy3; ring.
      have hslope : line_slope x2 y2 x3 y3 = l.
      * rewrite /line_slope; case: (x2 = x3) => hx23.
        - have hy23 : y2 = y3.
          + have hsq : (y2 - y3) * (y2 + y3) = y2 * y2 - y3 * y3 by ring.
            have : (y2 - y3) * (y2 + y3) = Fp.zero by rewrite hsq hc2 hc3 hx23; ring.
            rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
          have hp1 := cubic_line_factor x1 y1 x2 y2 l (y1 - l * x1) (x2 + Fp.one) hc1 hc2 hl1 hl2 htan.
          have hm1 := cubic_line_factor x1 y1 x2 y2 l (y1 - l * x1) (x2 - Fp.one) hc1 hc2 hl1 hl2 htan.
          have hdiff :
            ((x2 + Fp.one) * (x2 + Fp.one) * (x2 + Fp.one) + a * (x2 + Fp.one) + b - (l * (x2 + Fp.one) + (y1 - l * x1)) * (l * (x2 + Fp.one) + (y1 - l * x1))) -
            ((x2 - Fp.one) * (x2 - Fp.one) * (x2 - Fp.one) + a * (x2 - Fp.one) + b - (l * (x2 - Fp.one) + (y1 - l * x1)) * (l * (x2 - Fp.one) + (y1 - l * x1))) =
            ((x2 + Fp.one - x1) * (x2 + Fp.one - x2) * (x2 + Fp.one - (l * l - x1 - x2))) -
            ((x2 - Fp.one - x1) * (x2 - Fp.one - x2) * (x2 - Fp.one - (l * l - x1 - x2))) by rewrite hp1 hm1.
          have hx3_eq : l * l - x1 - x2 = x2 by rewrite /l hx3 hx23.
          have hl_tan2 : f3 * x2 * x2 + a = f2 * y2 * l.
          + have hrhs0 : ((x2 + Fp.one - x1) * (x2 + Fp.one - x2) * (x2 + Fp.one - (l * l - x1 - x2))) -
                         ((x2 - Fp.one - x1) * (x2 - Fp.one - x2) * (x2 - Fp.one - (l * l - x1 - x2))) = f2.
            - by rewrite hx3_eq /f2; ring.
            have hlhs0 : ((x2 + Fp.one) * (x2 + Fp.one) * (x2 + Fp.one) + a * (x2 + Fp.one) + b - (l * (x2 + Fp.one) + (y1 - l * x1)) * (l * (x2 + Fp.one) + (y1 - l * x1))) -
                         ((x2 - Fp.one) * (x2 - Fp.one) * (x2 - Fp.one) + a * (x2 - Fp.one) + b - (l * (x2 - Fp.one) + (y1 - l * x1)) * (l * (x2 - Fp.one) + (y1 - l * x1))) =
                         f2 * (f3 * x2 * x2 + a - f2 * y2 * l) + f2.
            - by rewrite hl2 /f3 /f2; ring.
            have hfz : f2 * (f3 * x2 * x2 + a - f2 * y2 * l) = Fp.zero.
            - have -> : f2 * (f3 * x2 * x2 + a - f2 * y2 * l) = (f2 * (f3 * x2 * x2 + a - f2 * y2 * l) + f2) - f2 by ring.
              by rewrite -hlhs0 hdiff hrhs0; ring.
            have h0 : f3 * x2 * x2 + a - f2 * y2 * l = Fp.zero by move: hfz; rewrite Fp.ZModpField.mulf_eq0; smt(f2_neq0).
            by move: h0; rewrite subr_eq0.
          have hy2_nz : y2 <> Fp.zero by exact (aff_y_neq0 x2 y2 hc2).
          by rewrite hl_tan2 ?invfM; field; smt(@Fp f2_neq0).
        - by rewrite hl2 hl3; field; smt(@Fp).
      rewrite hslope.
      have hres_x : l * l - x2 - x3 = x1 by rewrite -hx3 /l; ring.
      have hres_y : l * (x2 - (l * l - x2 - x3)) - y2 = -y1 by rewrite hres_x hl1 hl2; ring.
      by rewrite hres_y hres_x.
qed.

(* ============================================================================ *)
(* Quadratic interpolation engine (Thery / Friedl) for associativity            *)
(* ============================================================================ *)

op qeval (u v w x : Fp.zmod) : Fp.zmod = u * x * x + v * x + w.

op poly4_roots (u v w x1 x2 x3 x4 : Fp.zmod) : bool =
  f2 * u * v - Fp.one = -(u * u) * (x1 + x2 + x3 + x4) /\
  v * v + f2 * u * w = (u * u) * (x1 * x2 + x1 * x3 + x1 * x4 + x2 * x3 + x2 * x4 + x3 * x4) /\
  f2 * v * w - a = -(u * u) * (x1 * x2 * x3 + x1 * x2 * x4 + x1 * x3 * x4 + x2 * x3 * x4) /\
  w * w - b = (u * u) * (x1 * x2 * x3 * x4).

lemma quad_interp_add (x1 y1 x2 y2 x3 y3 x4 u v w : Fp.zmod) :
  on_curve (ECAff x1 y1) =>
  on_curve (ECAff x2 y2) =>
  on_curve (ECAff x3 y3) =>
  !(x1 = x2 /\ y1 = -y2) =>
  ec_add (ECAff x1 y1) (ECAff x2 y2) <> ec_neg (ECAff x3 y3) =>
  u <> Fp.zero =>
  poly4_roots u v w x1 x2 x3 x4 =>
  qeval u v w x1 = y1 =>
  qeval u v w x2 = y2 =>
  qeval u v w x3 = y3 =>
  (x1 = x2 => f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a) =>
  ec_add (ec_add (ECAff x1 y1) (ECAff x2 y2)) (ECAff x3 y3) = ECAff x4 (-(qeval u v w x4)).
proof.
  move=> hc1 hc2 hc3 hnop12 hnop123 hu [hp3 [hp2 [hp1 hp0]]] hq1 hq2 hq3 hdtan.
  pose P1 := ECAff x1 y1; pose P2 := ECAff x2 y2; pose P3 := ECAff x3 y3.
  have hPQ_eq : ec_add P1 P2 =
    let l12 = line_slope x1 y1 x2 y2 in
    let x12 = l12 * l12 - x1 - x2 in
    let y12 = l12 * (x1 - x12) - y1 in
    ECAff x12 y12 by rewrite /P1 /P2 /= ifF //=.
  pose l12 := line_slope x1 y1 x2 y2.
  pose d12 := y1 - l12 * x1.
  pose x12 := l12 * l12 - x1 - x2.
  pose y12 := l12 * (x1 - x12) - y1.
  have hy12 : y12 = -(l12 * x12 + d12) by rewrite /y12 /d12; ring.
  have hl1 : y1 = l12 * x1 + d12 by rewrite /d12; ring.
  have hl2 : y2 = l12 * x2 + d12.
  - rewrite /d12 /l12 /line_slope; case: (x1 = x2) => hx.
    + have hy : y1 = y2.
      * have hsq : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
        have : (y1 - y2) * (y1 + y2) = Fp.zero by rewrite hsq hc1 hc2 hx; ring.
        rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
      by rewrite -hx -hy; ring.
    + by field; smt(@Fp).
  have htan12 : x1 = x2 => f2 * y1 * l12 = f3 * x1 * x1 + a.
  - move=> hx; rewrite /l12 /line_slope hx /=.
    have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
    by rewrite ?invfM; field; smt(@Fp f2_neq0).
  (* Match f(x) = qeval u v w x and l12*x + d12: v = l12 - u*(x1 + x2) and w = d12 + u*x1*x2 *)
  have hv_eq : v = l12 - u * (x1 + x2).
  - case: (x1 = x2) => hx.
    + subst x2.
      have h12 : f2 * y1 * l12 = f3 * x1 * x1 + a by apply htan12.
      have hdt : f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a by apply hdtan.
      have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
      have h2y_nz : f2 * y1 <> Fp.zero by apply Fp.ZModpField.mulf_neq0; [exact f2_neq0 | exact hy1_nz].
      have hdiff0 : f2 * y1 * (v - (l12 - u * (x1 + x1))) = Fp.zero.
      * have -> : f2 * y1 * (v - (l12 - u * (x1 + x1))) = f2 * y1 * (f2 * u * x1 + v) - f2 * y1 * l12 by rewrite /f2; ring.
        by rewrite hdt h12; ring.
      move: hdiff0; rewrite Fp.ZModpField.mulf_eq0 => -[h0 | hok]; first by move: h2y_nz; rewrite h0.
      have -> : v = (v - (l12 - u * (x1 + x1))) + (l12 - u * (x1 + x1)) by ring.
      by rewrite hok; ring.
    + have h1 : qeval u v w x2 - qeval u v w x1 = y2 - y1 by rewrite hq1 hq2.
      have hnz : x2 - x1 <> Fp.zero by smt(@Fp).
      have : (u * (x2 + x1) + v - l12) * (x2 - x1) = Fp.zero.
      * have -> : (u * (x2 + x1) + v - l12) * (x2 - x1) = (qeval u v w x2 - qeval u v w x1) - (y2 - y1) by rewrite /qeval hl1 hl2; ring.
        by rewrite h1; ring.
      rewrite Fp.ZModpField.mulf_eq0 => -[hz | hbad]; last by move: hnz; rewrite hbad.
      have -> : v = (u * (x2 + x1) + v - l12) + (l12 - u * (x1 + x2)) by ring.
      by rewrite hz; ring.
  have hw_eq : w = d12 + u * x1 * x2.
  - have hq1' : u * x1 * x1 + (l12 - u * (x1 + x2)) * x1 + w = l12 * x1 + d12 by rewrite -hv_eq -hl1 -hq1 /qeval.
    have -> : w = (u * x1 * x1 + (l12 - u * (x1 + x2)) * x1 + w) - (u * x1 * x1 + (l12 - u * (x1 + x2)) * x1) by ring.
    by rewrite hq1'; ring.
  (* Combine polynomial coefficients from poly4_roots *)
  have hpoly : forall x,
    qeval u v w x * qeval u v w x - (x * x * x + a * x + b) =
    u * u * (x - x1) * (x - x2) * (x - x3) * (x - x4).
  - move=> x.
    have hexp :
      qeval u v w x * qeval u v w x - (x * x * x + a * x + b) =
      u * u * (x * x * x * x) +
      (f2 * u * v - Fp.one) * (x * x * x) +
      (v * v + f2 * u * w) * (x * x) +
      (f2 * v * w - a) * x +
      (w * w - b) by rewrite /qeval /f2; ring.
    rewrite hexp hp3 hp2 hp1 hp0; ring.
  have hl12_invu : u * (x3 + x4 - x1 - x2) = inv u - f2 * l12.
  - have hzero : u * (u * (x3 + x4 - x1 - x2) - (inv u - f2 * l12)) =
                 (f2 * u * v - Fp.one) + u * u * (x1 + x2 + x3 + x4).
    + by rewrite hv_eq /f2; field; smt(@Fp).
    have hz : u * (u * (x3 + x4 - x1 - x2) - (inv u - f2 * l12)) = Fp.zero by rewrite hzero hp3; ring.
    by move: hz; rewrite Fp.ZModpField.mulf_eq0 => -[h0 | hok]; [move: hu; rewrite h0 | move: hok; rewrite subr_eq0].
  have hQ_eq : forall x, qeval u v w x + (l12 * x + d12) = u * (x - x3) * (x - x4) + inv u * (x - x12).
  - move=> x.
    have hc1_x : v + l12 = inv u - u * (x3 + x4).
    + have h0 : (v + l12) - (inv u - u * (x3 + x4)) = Fp.zero.
      * have -> : (v + l12) - (inv u - u * (x3 + x4)) = u * (x3 + x4 - x1 - x2) - (inv u - f2 * l12) by rewrite hv_eq /f2; ring.
        by rewrite hl12_invu; ring.
      by move: h0; rewrite subr_eq0.
    have hc0_x : w + d12 = u * x3 * x4 - inv u * x12.
    + have he2 : u * u * x3 * x4 = (v * v + f2 * u * w) - u * u * x1 * x2 - u * (x1 + x2) * (u * (x3 + x4))
        by rewrite hp2; ring.
      have h34 : u * (x3 + x4) = inv u - l12 - v.
      * have -> : inv u - l12 - v = inv u - (v + l12) by ring.
        by rewrite hc1_x; ring.
      have hu_c0 : u * (w + d12) = u * u * x3 * x4 - x12 by rewrite he2 h34 /x12 hv_eq hw_eq /f2; field; smt(@Fp).
      have hdiff0 : u * (w + d12 - (u * x3 * x4 - inv u * x12)) = Fp.zero.
      * have -> : u * (w + d12 - (u * x3 * x4 - inv u * x12)) = u * (w + d12) - u * (u * x3 * x4 - inv u * x12) by ring.
        by rewrite hu_c0; field; smt(@Fp).
      by move: hdiff0; rewrite Fp.ZModpField.mulf_eq0 => -[h0 | hok]; [move: hu; rewrite h0 | move: hok; rewrite subr_eq0].
    have -> : qeval u v w x + (l12 * x + d12) = u * x * x + (v + l12) * x + (w + d12) by rewrite /qeval; ring.
    by rewrite hc1_x hc0_x; ring.
  (* Specialize hQ_eq at x12 *)
  have hQ_x12 : qeval u v w x12 - y12 = u * (x12 - x3) * (x12 - x4).
  - have h1 := hQ_eq x12.
    have -> : qeval u v w x12 - y12 = qeval u v w x12 + (l12 * x12 + d12) - inv u * (x12 - x12) by rewrite hy12; ring.
    by rewrite h1; ring.
  (* Compute ec_add (ECAff x12 y12) (ECAff x3 y3) *)
  have hnop12' : !(x12 = x3 /\ y12 = -y3) by move: hnop123; rewrite hPQ_eq /=.
  rewrite hPQ_eq /P3 /= -/l12 -/x12 -/y12 ifF //=.
  pose lL := line_slope x12 y12 x3 y3.
  have hlL_eq : lL = v + u * (x3 + x4).
  - case: (x12 = x3) => hx12.
    + have hy3_eq : y12 = y3.
      * have hc12 : y12 * y12 = x12 * x12 * x12 + a * x12 + b by have := ec_add_on_curve P1 P2 hc1 hc2; rewrite hPQ_eq /=.
        have hsq : (y12 - y3) * (y12 + y3) = y12 * y12 - y3 * y3 by ring.
        have : (y12 - y3) * (y12 + y3) = Fp.zero by rewrite hsq hc12 hc3 hx12; ring.
        rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
      have h3nz : y3 <> Fp.zero by exact (aff_y_neq0 x3 y3 hc3).
      have h2y3_nz : f2 * y3 <> Fp.zero by apply Fp.ZModpField.mulf_neq0; [exact f2_neq0 | exact h3nz].
      have hux : u * (x3 - x1) * (x3 - x2) = f2 * y3.
      * have -> : u * (x3 - x1) * (x3 - x2) = qeval u v w x3 - (l12 * x3 + d12) by rewrite /qeval hv_eq hw_eq; ring.
        have h12_eq : l12 * x12 + d12 = -y12 by rewrite hy12; ring.
        by rewrite hq3 -hx12 h12_eq hy3_eq /f2; ring.
      have hderiv : f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a) =
                    u * u * (x3 - x1) * (x3 - x2) * (x3 - x4).
      * have hp1' := hpoly (x3 + Fp.one); have hm1' := hpoly (x3 - Fp.one).
        have hdiff :
          (qeval u v w (x3 + Fp.one) * qeval u v w (x3 + Fp.one) - ((x3 + Fp.one) * (x3 + Fp.one) * (x3 + Fp.one) + a * (x3 + Fp.one) + b)) -
          (qeval u v w (x3 - Fp.one) * qeval u v w (x3 - Fp.one) - ((x3 - Fp.one) * (x3 - Fp.one) * (x3 - Fp.one) + a * (x3 - Fp.one) + b)) =
          (u * u * (x3 + Fp.one - x1) * (x3 + Fp.one - x2) * Fp.one * (x3 + Fp.one - x4)) -
          (u * u * (x3 - Fp.one - x1) * (x3 - Fp.one - x2) * (-Fp.one) * (x3 - Fp.one - x4)) by rewrite hp1' hm1'; ring.
        have hy3_q : u * x3 * x3 + v * x3 + w = y3 by exact hq3.
        have hlhs_d :
          (qeval u v w (x3 + Fp.one) * qeval u v w (x3 + Fp.one) - ((x3 + Fp.one) * (x3 + Fp.one) * (x3 + Fp.one) + a * (x3 + Fp.one) + b)) -
          (qeval u v w (x3 - Fp.one) * qeval u v w (x3 - Fp.one) - ((x3 - Fp.one) * (x3 - Fp.one) * (x3 - Fp.one) + a * (x3 - Fp.one) + b)) =
          f2 * (f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a)) + f2 * (f2 * u * (f2 * u * x3 + v) - Fp.one).
        - by rewrite /qeval -hy3_q /f3 /f2; ring.
        have hrhs_d :
          (u * u * (x3 + Fp.one - x1) * (x3 + Fp.one - x2) * Fp.one * (x3 + Fp.one - x4)) -
          (u * u * (x3 - Fp.one - x1) * (x3 - Fp.one - x2) * (-Fp.one) * (x3 - Fp.one - x4)) =
          f2 * (u * u * (x3 - x1) * (x3 - x2) * (x3 - x4)) + f2 * (u * u * (f2 * x3 - x1 - x2 - x4 + x3)).
        - by rewrite /f2; ring.
        have htail : f2 * u * (f2 * u * x3 + v) - Fp.one = u * u * (f2 * x3 - x1 - x2 - x4 + x3).
        - have -> : f2 * u * (f2 * u * x3 + v) - Fp.one = (f2 * u * v - Fp.one) + f2 * f2 * u * u * x3 by rewrite /f2; ring.
          by rewrite hp3 /f2; ring.
        have hfz : f2 * (f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a)) =
                   f2 * (u * u * (x3 - x1) * (x3 - x2) * (x3 - x4)).
        - have -> : f2 * (f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a)) =
                    (f2 * (f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a)) + f2 * (f2 * u * (f2 * u * x3 + v) - Fp.one)) -
                    f2 * (f2 * u * (f2 * u * x3 + v) - Fp.one) by ring.
          by rewrite -hlhs_d hdiff hrhs_d htail; ring.
        by apply (Fp.ZModpField.mulfI f2 f2_neq0); exact hfz.
      rewrite /lL /line_slope hx12 /=.
      have hmul_eq : f2 * y3 * ((f3 * x3 * x3 + a) / (f2 * y3)) = f2 * y3 * (v + u * (x3 + x4)).
      * have hsub_0 : f2 * y3 * (v + u * (x3 + x4)) - (f3 * x3 * x3 + a) =
                      f2 * y3 * (f2 * u * x3 + v) - (f3 * x3 * x3 + a) - f2 * y3 * u * (x3 - x4) by rewrite /f2; ring.
        have heq_f : f3 * x3 * x3 + a = f2 * y3 * (v + u * (x3 + x4)).
        - have hz : f2 * y3 * (v + u * (x3 + x4)) - (f3 * x3 * x3 + a) = Fp.zero by rewrite hsub_0 hderiv -hux; ring.
          by move: hz; rewrite subr_eq0 => ->.
        by rewrite heq_f ?invfM; field; smt(@Fp f2_neq0).
      by rewrite hy3_eq; apply (Fp.ZModpField.mulfI (f2 * y3) h2y3_nz); exact hmul_eq.
    + rewrite /lL /line_slope ifF //=.
      have hmul : (qeval u v w x3 - qeval u v w x12) + u * (x12 - x3) * (x12 - x4) = y3 - y12 by rewrite -hQ_x12 hq3; ring.
      have hnum : y3 - y12 = (v + u * (x3 + x4)) * (x3 - x12) by rewrite -hmul /qeval; ring.
      by rewrite hnum; field; smt(@Fp).
  (* Now lL = inv u - l12 follows from hlL_eq and hl12_invu! *)
  have hlL_alt : lL = inv u - l12.
  - rewrite hlL_eq; have -> : v + u * (x3 + x4) = l12 + u * (x3 + x4 - x1 - x2) by rewrite hv_eq; ring.
    by rewrite hl12_invu /f2; ring.
  (* Conclude x-coordinate = x4 and y-coordinate = -(qeval u v w x4)! *)
  have hx4_eq : lL * lL - x12 - x3 = x4.
  - have heq : (lL * lL - x12 - x3) - x4 = (inv u - l12) * (inv u - l12) - (l12 * l12 - x1 - x2) - x3 - x4 by rewrite hlL_alt /x12; ring.
    have hfin : u * u * ((inv u - l12) * (inv u - l12) - (l12 * l12 - x1 - x2) - x3 - x4) =
                Fp.one - f2 * u * l12 - u * u * (x3 + x4 - x1 - x2) by rewrite /f2; field; smt(@Fp).
    have h0 : u * u * ((lL * lL - x12 - x3) - x4) = Fp.zero.
    + rewrite heq hfin.
      have -> : u * u * (x3 + x4 - x1 - x2) = u * (u * (x3 + x4 - x1 - x2)) by ring.
      by rewrite hl12_invu; field; smt(@Fp).
    by move: h0; rewrite !Fp.ZModpField.mulf_eq0 => -[[h0 | h0] | hok]; [move: hu; rewrite h0 | move: hu; rewrite h0 | move: hok; rewrite subr_eq0].
  have hy4_eq : lL * (x12 - (lL * lL - x12 - x3)) - y12 = -(qeval u v w x4).
  - rewrite hx4_eq.
    have hy12_lL : y12 = lL * x12 + (y3 - lL * x3).
    + case: (x12 = x3) => hx12.
      * have hc12 : y12 * y12 = x12 * x12 * x12 + a * x12 + b by have := ec_add_on_curve P1 P2 hc1 hc2; rewrite hPQ_eq /=.
        have hy3_eq : y12 = y3.
        - have hsq : (y12 - y3) * (y12 + y3) = y12 * y12 - y3 * y3 by ring.
          have : (y12 - y3) * (y12 + y3) = Fp.zero by rewrite hsq hc12 hc3 hx12; ring.
          rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
        by rewrite hx12 hy3_eq; ring.
      * by rewrite /lL /line_slope ifF //=; field; smt(@Fp).
    have -> : lL * (x12 - x4) - y12 = -(lL * x4 + (y3 - lL * x3)) by rewrite hy12_lL; ring.
    by rewrite hlL_eq -hq3 /qeval; ring.
  by rewrite -/lL hy4_eq hx4_eq.
qed.

(* Helper: build polynomial coeffs when x1, x2, x3 are pairwise distinct (Lagrange) *)
lemma lagrange_poly4 (x1 y1 x2 y2 x3 y3 : Fp.zmod) :
  on_curve (ECAff x1 y1) => on_curve (ECAff x2 y2) => on_curve (ECAff x3 y3) =>
  x1 <> x2 => x2 <> x3 => x1 <> x3 =>
  let u = y1 / ((x1 - x2) * (x1 - x3)) + y2 / ((x2 - x1) * (x2 - x3)) + y3 / ((x3 - x1) * (x3 - x2)) in
  let v = -(y1 * (x2 + x3) / ((x1 - x2) * (x1 - x3)) +
            y2 * (x1 + x3) / ((x2 - x1) * (x2 - x3)) +
            y3 * (x1 + x2) / ((x3 - x1) * (x3 - x2))) in
  let w = y1 * x2 * x3 / ((x1 - x2) * (x1 - x3)) +
          y2 * x1 * x3 / ((x2 - x1) * (x2 - x3)) +
          y3 * x1 * x2 / ((x3 - x1) * (x3 - x2)) in
  qeval u v w x1 = y1 /\ qeval u v w x2 = y2 /\ qeval u v w x3 = y3 /\
  (u <> Fp.zero =>
    let x4 = (Fp.one - f2 * u * v) / (u * u) - x1 - x2 - x3 in
    poly4_roots u v w x1 x2 x3 x4).
proof.
  move=> hc1 hc2 hc3 h12 h23 h13 u v w.
  have hd12 : x1 - x2 <> Fp.zero by smt(@Fp).
  have hd23 : x2 - x3 <> Fp.zero by smt(@Fp).
  have hd13 : x1 - x3 <> Fp.zero by smt(@Fp).
  have hden1 : (x1 - x2) * (x1 - x3) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ hd12 hd13).
  have hden2 : (x2 - x1) * (x2 - x3) <> Fp.zero by apply Fp.ZModpField.mulf_neq0; [smt(@Fp) | exact hd23].
  have hden3 : (x3 - x1) * (x3 - x2) <> Fp.zero by apply Fp.ZModpField.mulf_neq0; smt(@Fp).
  have hq1 : qeval u v w x1 = y1 by rewrite /qeval /u /v /w !invfM; field; smt(@Fp).
  have hq2 : qeval u v w x2 = y2 by rewrite /qeval /u /v /w !invfM; field; smt(@Fp).
  have hq3 : qeval u v w x3 = y3 by rewrite /qeval /u /v /w !invfM; field; smt(@Fp).
  split; [exact hq1 | split; [exact hq2 | split; [exact hq3 |]]].
  move=> hu x4.
  pose A := (v * v + f2 * u * w) - (u * u) * (x1 * x2 + x1 * x3 + x1 * x4 + x2 * x3 + x2 * x4 + x3 * x4).
  pose B := (f2 * v * w - a) + (u * u) * (x1 * x2 * x3 + x1 * x2 * x4 + x1 * x3 * x4 + x2 * x3 * x4).
  pose C := (w * w - b) - (u * u) * (x1 * x2 * x3 * x4).
  have hp3 : f2 * u * v - Fp.one = -(u * u) * (x1 + x2 + x3 + x4) by rewrite /x4 /f2 !invfM; field; smt(@Fp).
  have hrem : forall x,
    A * x * x + B * x + C =
    (qeval u v w x * qeval u v w x - (x * x * x + a * x + b)) - u * u * (x - x1) * (x - x2) * (x - x3) * (x - x4).
  - move=> x.
    have -> : (qeval u v w x * qeval u v w x - (x * x * x + a * x + b)) - u * u * (x - x1) * (x - x2) * (x - x3) * (x - x4) =
              (f2 * u * v - Fp.one + u * u * (x1 + x2 + x3 + x4)) * (x * x * x) + A * x * x + B * x + C
      by rewrite /A /B /C /qeval /f2; ring.
    by rewrite hp3; ring.
  have hr1 : A * x1 * x1 + B * x1 + C = Fp.zero by rewrite (hrem x1) hq1 hc1; ring.
  have hr2 : A * x2 * x2 + B * x2 + C = Fp.zero by rewrite (hrem x2) hq2 hc2; ring.
  have hr3 : A * x3 * x3 + B * x3 + C = Fp.zero by rewrite (hrem x3) hq3 hc3; ring.
  (* Vandermonde: (x1-x2)(x2-x3)(x1-x3)*A = 0 -> A = 0, then (x1-x2)*B = 0 -> B = 0, then C = 0 *)
  have hA : A = Fp.zero.
  - have h12' : A * (x1 - x2) * (x1 + x2) + B * (x1 - x2) =
               (A * x1 * x1 + B * x1 + C) - (A * x2 * x2 + B * x2 + C) by ring.
    have h23' : A * (x2 - x3) * (x2 + x3) + B * (x2 - x3) =
               (A * x2 * x2 + B * x2 + C) - (A * x3 * x3 + B * x3 + C) by ring.
    have hcomb : A * (x1 - x2) * (x2 - x3) * (x1 - x3) =
                 (A * (x1 - x2) * (x1 + x2) + B * (x1 - x2)) * (x2 - x3) -
                 (A * (x2 - x3) * (x2 + x3) + B * (x2 - x3)) * (x1 - x2) by ring.
    have hvd_nz : (x1 - x2) * (x2 - x3) * (x1 - x3) <> Fp.zero.
    + exact (Fp.ZModpField.mulf_neq0 _ _ (Fp.ZModpField.mulf_neq0 _ _ hd12 hd23) hd13).
    have hcomb0 : A * ((x1 - x2) * (x2 - x3) * (x1 - x3)) = Fp.zero.
    + have -> : A * ((x1 - x2) * (x2 - x3) * (x1 - x3)) = A * (x1 - x2) * (x2 - x3) * (x1 - x3) by ring.
      by rewrite hcomb h12' h23' hr1 hr2 hr3; ring.
    by move: hcomb0; rewrite Fp.ZModpField.mulf_eq0; smt().
  have hB : B = Fp.zero.
  - have hB_eq : B * (x1 - x2) = (A * x1 * x1 + B * x1 + C) - (A * x2 * x2 + B * x2 + C) - A * (x1 - x2) * (x1 + x2) by ring.
    have hB0 : B * (x1 - x2) = Fp.zero by rewrite hB_eq hr1 hr2 hA; ring.
    by move: hB0; rewrite Fp.ZModpField.mulf_eq0; smt().
  have hC : C = Fp.zero by move: hr1; rewrite hA hB; smt(@Fp).
  rewrite /poly4_roots hp3 /=.
  split; [by move: hA; rewrite /A; smt(@Fp) |].
  split; [by move: hB; rewrite /B; smt(@Fp) | by move: hC; rewrite /C; smt(@Fp)].
qed.

(* Helper: build polynomial coeffs when P1 = P2 and x1 <> x3 (Hermite) *)
lemma hermite_poly4 (x1 y1 x3 y3 : Fp.zmod) :
  on_curve (ECAff x1 y1) => on_curve (ECAff x3 y3) =>
  x1 <> x3 =>
  let l12 = (f3 * x1 * x1 + a) / (f2 * y1) in
  let d12 = y1 - l12 * x1 in
  let u = (y3 - l12 * x3 - d12) / ((x3 - x1) * (x3 - x1)) in
  let v = l12 - f2 * u * x1 in
  let w = d12 + u * x1 * x1 in
  qeval u v w x1 = y1 /\ qeval u v w x3 = y3 /\
  f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a /\
  (u <> Fp.zero =>
    let x4 = (Fp.one - f2 * u * v) / (u * u) - f2 * x1 - x3 in
    poly4_roots u v w x1 x1 x3 x4).
proof.
  move=> hc1 hc3 h13 l12 d12 u v w.
  have h31 : x3 - x1 <> Fp.zero by smt(@Fp).
  have hden : (x3 - x1) * (x3 - x1) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h31 h31).
  have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
  have h2y1_nz : f2 * y1 <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ f2_neq0 hy1_nz).
  have hq1 : qeval u v w x1 = y1 by rewrite /qeval /v /w /d12 /f2; ring.
  have hu_mul : u * ((x3 - x1) * (x3 - x1)) = y3 - l12 * x3 - d12 by rewrite /u !invfM; field; smt(@Fp).
  have hq3 : qeval u v w x3 = y3.
  - have -> : qeval u v w x3 = u * ((x3 - x1) * (x3 - x1)) + l12 * x3 + d12 by rewrite /qeval /v /w /f2; ring.
    by rewrite hu_mul; ring.
  have hdt : f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a.
  - rewrite /v /l12 !invfM; field; smt(@Fp f2_neq0).
  split; [exact hq1 | split; [exact hq3 | split; [exact hdt |]]].
  move=> hu x4.
  pose A := (v * v + f2 * u * w) - (u * u) * (x1 * x1 + x1 * x3 + x1 * x4 + x1 * x3 + x1 * x4 + x3 * x4).
  pose B := (f2 * v * w - a) + (u * u) * (x1 * x1 * x3 + x1 * x1 * x4 + x1 * x3 * x4 + x1 * x3 * x4).
  pose C := (w * w - b) - (u * u) * (x1 * x1 * x3 * x4).
  have hp3 : f2 * u * v - Fp.one = -(u * u) * (x1 + x1 + x3 + x4).
  - have hu2 : u * u <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 u u hu hu).
    have -> : x1 + x1 + x3 + x4 = (Fp.one - f2 * u * v) / (u * u) by rewrite /x4 /f2; ring.
    have -> : -(u * u) * ((Fp.one - f2 * u * v) / (u * u)) = -((Fp.one - f2 * u * v) * ((u * u) * inv (u * u))) by ring.
    by rewrite (Fp.ZModpField.mulfV (u * u) hu2); ring.
  have hrem : forall x,
    A * x * x + B * x + C =
    (qeval u v w x * qeval u v w x - (x * x * x + a * x + b)) - u * u * (x - x1) * (x - x1) * (x - x3) * (x - x4).
  - move=> x.
    have -> : (qeval u v w x * qeval u v w x - (x * x * x + a * x + b)) - u * u * (x - x1) * (x - x1) * (x - x3) * (x - x4) =
              (f2 * u * v - Fp.one + u * u * (x1 + x1 + x3 + x4)) * (x * x * x) + A * x * x + B * x + C
      by rewrite /A /B /C /qeval /f2; ring.
    by rewrite hp3; ring.
  have hr1 : A * x1 * x1 + B * x1 + C = Fp.zero by rewrite (hrem x1) hq1 hc1; ring.
  have hr3 : A * x3 * x3 + B * x3 + C = Fp.zero by rewrite (hrem x3) hq3 hc3; ring.
  have hdr1 : f2 * A * x1 + B = Fp.zero.
  - have hp1' := hrem (x1 + Fp.one); have hm1' := hrem (x1 - Fp.one).
    have hdiff_l : (A * (x1 + Fp.one) * (x1 + Fp.one) + B * (x1 + Fp.one) + C) -
                   (A * (x1 - Fp.one) * (x1 - Fp.one) + B * (x1 - Fp.one) + C) =
                   f2 * (f2 * A * x1 + B) by rewrite /f2; ring.
    have ha_eq : a = f2 * y1 * (f2 * u * x1 + v) - f3 * x1 * x1 by rewrite hdt; ring.
    have hdiff_r :
      ((qeval u v w (x1 + Fp.one) * qeval u v w (x1 + Fp.one) - ((x1 + Fp.one)*(x1 + Fp.one)*(x1 + Fp.one) + a*(x1 + Fp.one) + b)) -
       u * u * ((x1 + Fp.one) - x1) * ((x1 + Fp.one) - x1) * ((x1 + Fp.one) - x3) * ((x1 + Fp.one) - x4)) -
      ((qeval u v w (x1 - Fp.one) * qeval u v w (x1 - Fp.one) - ((x1 - Fp.one)*(x1 - Fp.one)*(x1 - Fp.one) + a*(x1 - Fp.one) + b)) -
       u * u * ((x1 - Fp.one) - x1) * ((x1 - Fp.one) - x1) * ((x1 - Fp.one) - x3) * ((x1 - Fp.one) - x4)) = Fp.zero.
    + (* direct substitution via ha_eq and hp3 *)
      have hexp :
        ((qeval u v w (x1 + Fp.one) * qeval u v w (x1 + Fp.one) - ((x1 + Fp.one)*(x1 + Fp.one)*(x1 + Fp.one) + a*(x1 + Fp.one) + b)) -
         u * u * ((x1 + Fp.one) - x1) * ((x1 + Fp.one) - x1) * ((x1 + Fp.one) - x3) * ((x1 + Fp.one) - x4)) -
        ((qeval u v w (x1 - Fp.one) * qeval u v w (x1 - Fp.one) - ((x1 - Fp.one)*(x1 - Fp.one)*(x1 - Fp.one) + a*(x1 - Fp.one) + b)) -
         u * u * ((x1 - Fp.one) - x1) * ((x1 - Fp.one) - x1) * ((x1 - Fp.one) - x3) * ((x1 - Fp.one) - x4)) =
        f2 * (f2 * u * (f2 * u * x1 + v) - Fp.one + u * u * (x1 + x1 + x3 + x4 - f2 * x1 - f2 * x1)) +
        f2 * (f2 * (u * x1 * x1 + v * x1 + w) * (f2 * u * x1 + v) - f3 * x1 * x1 - a) by rewrite /qeval /f3 /f2; ring.
      have h1_0 : f2 * u * (f2 * u * x1 + v) - Fp.one + u * u * (x1 + x1 + x3 + x4 - f2 * x1 - f2 * x1) = Fp.zero.
      * have -> : f2 * u * (f2 * u * x1 + v) - Fp.one + u * u * (x1 + x1 + x3 + x4 - f2 * x1 - f2 * x1) =
                  (f2 * u * v - Fp.one) + u * u * (x1 + x1 + x3 + x4) by rewrite /f2; ring.
        by rewrite hp3; ring.
      have h2_0 : f2 * (u * x1 * x1 + v * x1 + w) * (f2 * u * x1 + v) - f3 * x1 * x1 - a = Fp.zero.
      * have he1 : u * x1 * x1 + v * x1 + w = y1 by exact hq1.
        by rewrite he1 ha_eq /f3 /f2; ring.
      by rewrite hexp h1_0 h2_0; ring.
    have : f2 * (f2 * A * x1 + B) = Fp.zero by rewrite -hdiff_l hp1' hm1' hdiff_r.
    by rewrite Fp.ZModpField.mulf_eq0; smt(f2_neq0).
  have hAx3 : A * (x3 - x1) * (x3 - x1) = Fp.zero.
  - have -> : A * (x3 - x1) * (x3 - x1) =
              (A * x3 * x3 + B * x3 + C) - (A * x1 * x1 + B * x1 + C) - (f2 * A * x1 + B) * (x3 - x1) by rewrite /f2; ring.
    by rewrite hr3 hr1 hdr1; ring.
  have hA : A = Fp.zero.
  - have hAx3' : A * ((x3 - x1) * (x3 - x1)) = Fp.zero.
    + have -> : A * ((x3 - x1) * (x3 - x1)) = A * (x3 - x1) * (x3 - x1) by ring.
      by rewrite hAx3.
    by move: hAx3'; rewrite !Fp.ZModpField.mulf_eq0 => -[// | [hbad|hbad]]; move: h31; rewrite hbad.
  have hB : B = Fp.zero.
  - have -> : B = (f2 * A * x1 + B) - f2 * A * x1 by ring.
    by rewrite hdr1 hA; ring.
  have hC : C = Fp.zero.
  - have -> : C = (A * x1 * x1 + B * x1 + C) - (A * x1 * x1 + B * x1) by ring.
    by rewrite hr1 hA hB; ring.
  rewrite /poly4_roots hp3 /=.
  split; first by move: hA; rewrite /A subr_eq0.
  split.
  - have -> : f2 * v * w - a = B - (u * u) * (x1 * x1 * x3 + x1 * x1 * x4 + x1 * x3 * x4 + x1 * x3 * x4) by rewrite /B; ring.
    by rewrite hB; ring.
  - by move: hC; rewrite /C subr_eq0.
qed.

(* Note: eliminate the dummy lagrange_poly4? No, use lagrange_poly4 directly and drop poly4_distinct dummy! *)
(* Let's prove ec_add_assoc cleanly from lagrange_poly4, hermite_poly4, quad_interp_add, and ec_neg_sum_cyc! *)
lemma ec_add_aff_fold (x1 y1 x2 y2 : Fp.zmod) :
  (if x1 = x2 /\ y1 = -y2 then ECInf
   else
     let lam = line_slope x1 y1 x2 y2 in
     let x3  = lam * lam - x1 - x2 in
     let y3  = lam * (x1 - x3) - y1 in
     ECAff x3 y3) = ec_add (ECAff x1 y1) (ECAff x2 y2) by done.

lemma ec_add_assoc (P Q R : pt) :
  on_curve P => on_curve Q => on_curve R =>
  ec_add (ec_add P Q) R = ec_add P (ec_add Q R).
proof.
  move=> hP hQ hR.
  have hec_neg_l : forall X, on_curve X => ec_add (ec_neg X) X = ECInf by case=> //= x y _.
  have hec_neg_r : forall X, on_curve X => ec_add X (ec_neg X) = ECInf by case=> //= x y _; rewrite opprK.
  case: (P = ECInf) => [-> | hPnz]; first by rewrite ?ec_add_0l.
  case: (Q = ECInf) => [-> | hQnz]; first by rewrite ?ec_add_0r ?ec_add_0l.
  case: (R = ECInf) => [-> | hRnz]; first by rewrite ?ec_add_0r.
  case: (P = ec_neg Q) => [-> | hPQ_neg].
  - have hnQ : on_curve (ec_neg Q) by exact (ec_neg_on_curve Q hQ).
    rewrite hec_neg_l // ec_add_0l (ec_add_comm (ec_neg Q) (ec_add Q R) hnQ (ec_add_on_curve _ _ hQ hR)).
    by rewrite (ec_add_comm Q R hQ hR) (ec_add_cancel R Q hR hQ).
  case: (Q = ec_neg R) => [-> | hQR_neg].
  - have hnR : on_curve (ec_neg R) by exact (ec_neg_on_curve R hR).
    have -> : ec_add (ec_add P (ec_neg R)) R = ec_add (ec_add P (ec_neg R)) (ec_neg (ec_neg R)) by rewrite ec_neg_invol.
    by rewrite (ec_add_cancel P (ec_neg R) hP hnR) hec_neg_l // ec_add_0r.
  case: (P = ec_neg R) => [-> | hPR_neg].
  - have hnR : on_curve (ec_neg R) by exact (ec_neg_on_curve R hR).
    have hL : ec_add (ec_add (ec_neg R) Q) R = Q.
    + rewrite (ec_add_comm (ec_neg R) Q hnR hQ).
      have -> : ec_add (ec_add Q (ec_neg R)) R = ec_add (ec_add Q (ec_neg R)) (ec_neg (ec_neg R)) by rewrite ec_neg_invol.
      exact (ec_add_cancel Q (ec_neg R) hQ hnR).
    have hR' : ec_add (ec_neg R) (ec_add Q R) = Q.
    + by rewrite (ec_add_comm (ec_neg R) (ec_add Q R) hnR (ec_add_on_curve _ _ hQ hR)) (ec_add_cancel Q R hQ hR).
    by rewrite hL hR'.
  case: (P = R) => [-> | hneqPR].
  - by rewrite (ec_add_comm (ec_add R Q) R (ec_add_on_curve _ _ hR hQ) hR) (ec_add_comm Q R hQ hR).
  case: (ec_add P Q = ec_neg R) => [hsum0 | hnop123].
  - have hsum0R := ec_neg_sum_cyc P Q R hP hQ hR hsum0.
    by rewrite hsum0 hsum0R hec_neg_l // hec_neg_r.
  have hnop231 : ec_add R Q <> ec_neg P.
  - case: (ec_add R Q = ec_neg P) => [hbad | //] /=.
    suff: ec_add P Q = ec_neg R by move=> hbad2; move: hnop123; rewrite hbad2.
    by rewrite (ec_add_comm P Q hP hQ) (ec_neg_sum_cyc R Q P hR hQ hP hbad).
  have hpt_aff : forall X, X <> ECInf => exists x y, X = ECAff x y by case=> // x y _; exists x y.
  case: (hpt_aff P hPnz) => x1 y1 hPeq.
  case: (hpt_aff Q hQnz) => x2 y2 hQeq.
  case: (hpt_aff R hRnz) => x3 y3 hReq.
  have hc1 : y1 * y1 = x1 * x1 * x1 + a * x1 + b by move: hP; rewrite hPeq /=.
  have hc2 : y2 * y2 = x2 * x2 * x2 + a * x2 + b by move: hQ; rewrite hQeq /=.
  have hc3 : y3 * y3 = x3 * x3 * x3 + a * x3 + b by move: hR; rewrite hReq /=.
  move: hPQ_neg hQR_neg hPR_neg hneqPR hnop123 hnop231.
  rewrite hPeq hQeq hReq => hPQ_neg hQR_neg hPR_neg hneqPR hnop123 hnop231.
  clear hPeq hQeq hReq hP hQ hR hPnz hQnz hRnz hpt_aff hec_neg_l hec_neg_r.
  have hnop12 : !(x1 = x2 /\ y1 = -y2) by case: (x1 = x2 /\ y1 = -y2) => [[hx hy]|//]; move: hPQ_neg; rewrite hx hy /=.
  have hnop23 : !(x2 = x3 /\ y2 = -y3) by case: (x2 = x3 /\ y2 = -y3) => [[hx hy]|//]; move: hQR_neg; rewrite hx hy /=.
  have hnop13 : !(x1 = x3 /\ y1 = -y3) by case: (x1 = x3 /\ y1 = -y3) => [[hx hy]|//]; move: hPR_neg; rewrite hx hy /=.
  clear hPQ_neg hQR_neg hPR_neg.
  have hx13_neq : x1 <> x3.
  - case: (x1 = x3) => [hx | //] /=.
    suff: ECAff x1 y1 = ECAff x3 y3 by move=> hbad; move: hneqPR; rewrite hbad.
    rewrite /= hx /=.
    have hsq : (y1 - y3) * (y1 + y3) = y1 * y1 - y3 * y3 by ring.
    have : (y1 - y3) * (y1 + y3) = Fp.zero by rewrite hsq hc1 hc3 hx; ring.
    rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
  clear hneqPR.
  case: (x1 = x2) => hx12.
  - (* P = Q and x1 <> x3 -> Hermite! *)
    have hy12 : y1 = y2.
    + have hsq : (y1 - y2) * (y1 + y2) = y1 * y1 - y2 * y2 by ring.
      have : (y1 - y2) * (y1 + y2) = Fp.zero by rewrite hsq hc1 hc2 hx12; ring.
      rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
    subst x2 y2.
    have [hq1 [hq3 [hdt hpoly]]] := hermite_poly4 x1 y1 x3 y3 hc1 hc3 hx13_neq.
    pose l12 := (f3 * x1 * x1 + a) / (f2 * y1); pose d12 := y1 - l12 * x1.
    pose u := (y3 - l12 * x3 - d12) / ((x3 - x1) * (x3 - x1)).
    pose v := l12 - f2 * u * x1; pose w := d12 + u * x1 * x1.
    have hu_nz : u <> Fp.zero.
    + case: (u = Fp.zero) => [hu0 | //] /=.
      suff: ec_add (ECAff x1 y1) (ECAff x1 y1) = ec_neg (ECAff x3 y3) by smt().
      have h31 : x3 - x1 <> Fp.zero by smt(@Fp).
      have hden : (x3 - x1) * (x3 - x1) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h31 h31).
      have hline : y3 = l12 * x3 + d12.
      * have heq : u * ((x3 - x1) * (x3 - x1)) = y3 - l12 * x3 - d12.
        - have -> : u * ((x3 - x1) * (x3 - x1)) = (y3 - l12 * x3 - d12) * (((x3 - x1) * (x3 - x1)) * inv ((x3 - x1) * (x3 - x1))) by rewrite /u; ring.
          by rewrite (Fp.ZModpField.mulfV _ hden); ring.
        move: heq; rewrite hu0 mul0r; smt(@Fp).
      have hl1' : y1 = l12 * x1 + d12 by rewrite /d12; ring.
      have htan' : x1 = x1 => f2 * y1 * l12 = f3 * x1 * x1 + a.
      * move=> _; rewrite /l12; have hy1_nz : y1 <> Fp.zero by exact (aff_y_neq0 x1 y1 hc1).
        by rewrite !invfM; field; smt(@Fp f2_neq0).
      have hcub := cubic_line_factor x1 y1 x1 y1 l12 d12 x3 hc1 hc1 hl1' hl1' htan'.
      have hx3_0 : (x3 - x1) * (x3 - x1) * (x3 - (l12 * l12 - x1 - x1)) = Fp.zero by rewrite -hcub -hline hc3; ring.
      have hx3_eq : x3 = l12 * l12 - x1 - x1 by move: hx3_0; rewrite !Fp.ZModpField.mulf_eq0; smt(@Fp).
      have hy_ok : l12 * (x1 - (l12 * l12 - x1 - x1)) - y1 = -y3 by rewrite -hx3_eq hline /d12; ring.
      rewrite /= ifF //= /line_slope /= -/l12.
      by rewrite hy_ok -hx3_eq.
    have hp4 := hpoly hu_nz; pose x4 := (Fp.one - f2 * u * v) / (u * u) - f2 * x1 - x3.
    have hdt11 : x1 = x1 => f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a by move=> _; exact hdt.
    have hlhs := quad_interp_add x1 y1 x1 y1 x3 y3 x4 u v w hc1 hc1 hc3 hnop12 hnop123 hu_nz hp4 hq1 hq1 hq3 hdt11.
    have hnop31 : !(x3 = x1 /\ y3 = -y1) by smt(@Fp).
    have hdt31 : x3 = x1 => f2 * y3 * (f2 * u * x3 + v) = f3 * x3 * x3 + a by smt().
    have hp4_op : poly4_roots u v w x1 x1 x3 x4 by exact hp4.
    have hp4' : poly4_roots u v w x3 x1 x1 x4.
    - move: hp4_op; rewrite /poly4_roots => -[hp4_3 [hp4_2 [hp4_1 hp4_0]]].
      split; [by rewrite hp4_3; ring | split; [by rewrite hp4_2; ring | split; [by rewrite hp4_1; ring | by rewrite hp4_0; ring]]].
    have hrhs := quad_interp_add x3 y3 x1 y1 x1 y1 x4 u v w hc3 hc1 hc1 hnop31 hnop231 hu_nz hp4' hq3 hq1 hq1 hdt31.
    rewrite ?ec_add_aff_fold (ec_add_comm (ECAff x1 y1) (ec_add (ECAff x1 y1) (ECAff x3 y3)) hc1 (ec_add_on_curve (ECAff x1 y1) (ECAff x3 y3) hc1 hc3)).
    by rewrite (ec_add_comm (ECAff x1 y1) (ECAff x3 y3) hc1 hc3) hlhs hrhs.
  case: (x2 = x3) => hx23.
  - (* Q = R -> swap via Hermite on (R, Q, P)! *)
    have hy23 : y2 = y3.
    + have hsq : (y2 - y3) * (y2 + y3) = y2 * y2 - y3 * y3 by ring.
      have : (y2 - y3) * (y2 + y3) = Fp.zero by rewrite hsq hc2 hc3 hx23; ring.
      rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
    subst x3 y3.
    have h21 : x2 <> x1 by smt().
    have [hq2 [hq1 [hdt hpoly]]] := hermite_poly4 x2 y2 x1 y1 hc2 hc1 h21.
    pose l22 := (f3 * x2 * x2 + a) / (f2 * y2); pose d22 := y2 - l22 * x2.
    pose u := (y1 - l22 * x1 - d22) / ((x1 - x2) * (x1 - x2)).
    pose v := l22 - f2 * u * x2; pose w := d22 + u * x2 * x2.
    have hu_nz : u <> Fp.zero.
    + case: (u = Fp.zero) => [hu0 | //] /=.
      suff: ec_add (ECAff x2 y2) (ECAff x2 y2) = ec_neg (ECAff x1 y1) by smt().
      have h12' : x1 - x2 <> Fp.zero by smt(@Fp).
      have hden : (x1 - x2) * (x1 - x2) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h12' h12').
      have hline : y1 = l22 * x1 + d22.
      * have heq : u * ((x1 - x2) * (x1 - x2)) = y1 - l22 * x1 - d22.
        - have -> : u * ((x1 - x2) * (x1 - x2)) = (y1 - l22 * x1 - d22) * (((x1 - x2) * (x1 - x2)) * inv ((x1 - x2) * (x1 - x2))) by rewrite /u; ring.
          by rewrite (Fp.ZModpField.mulfV _ hden); ring.
        move: heq; rewrite hu0 mul0r; smt(@Fp).
      have hl2' : y2 = l22 * x2 + d22 by rewrite /d22; ring.
      have htan' : x2 = x2 => f2 * y2 * l22 = f3 * x2 * x2 + a.
      * move=> _; rewrite /l22; have hy2_nz : y2 <> Fp.zero by exact (aff_y_neq0 x2 y2 hc2).
        by rewrite !invfM; field; smt(@Fp f2_neq0).
      have hcub := cubic_line_factor x2 y2 x2 y2 l22 d22 x1 hc2 hc2 hl2' hl2' htan'.
      have hx1_0 : (x1 - x2) * (x1 - x2) * (x1 - (l22 * l22 - x2 - x2)) = Fp.zero by rewrite -hcub -hline hc1; ring.
      have hx1_eq : x1 = l22 * l22 - x2 - x2 by move: hx1_0; rewrite !Fp.ZModpField.mulf_eq0; smt(@Fp).
      have hy_ok : l22 * (x2 - (l22 * l22 - x2 - x2)) - y2 = -y1 by rewrite -hx1_eq hline /d22; ring.
      by rewrite /= ifF //= /line_slope /= -/l22 hy_ok -hx1_eq.
    have hp4 := hpoly hu_nz; pose x4 := (Fp.one - f2 * u * v) / (u * u) - f2 * x2 - x1.
    have hnop12' : !(x1 = x2 /\ y1 = -y2) by exact hnop12.
    have h12_sum : ec_add (ECAff x1 y1) (ECAff x2 y2) <> ec_neg (ECAff x2 y2) by exact hnop123.
    have hdt12 : x1 = x2 => f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a by smt().
    have hp4_op : poly4_roots u v w x2 x2 x1 x4 by exact hp4.
    have hp4' : poly4_roots u v w x1 x2 x2 x4.
    - move: hp4_op; rewrite /poly4_roots => -[hp4_3 [hp4_2 [hp4_1 hp4_0]]].
      split; [by rewrite hp4_3; ring | split; [by rewrite hp4_2; ring | split; [by rewrite hp4_1; ring | by rewrite hp4_0; ring]]].
    have hlhs := quad_interp_add x1 y1 x2 y2 x2 y2 x4 u v w hc1 hc2 hc2 hnop12' h12_sum hu_nz hp4' hq1 hq2 hq2 hdt12.
    have hnop22 : !(x2 = x2 /\ y2 = -y2) by exact hnop23.
    have hdt22 : x2 = x2 => f2 * y2 * (f2 * u * x2 + v) = f3 * x2 * x2 + a by move=> _; exact hdt.
    have hrhs := quad_interp_add x2 y2 x2 y2 x1 y1 x4 u v w hc2 hc2 hc1 hnop22 hnop231 hu_nz hp4 hq2 hq2 hq1 hdt22.
    by rewrite ?ec_add_aff_fold hlhs (ec_add_comm (ECAff x1 y1) (ec_add (ECAff x2 y2) (ECAff x2 y2)) hc1 (ec_add_on_curve (ECAff x2 y2) (ECAff x2 y2) hc2 hc2)) hrhs.
  - (* Pairwise distinct x1, x2, x3 -> Lagrange! *)
    have [hq1 [hq2 [hq3 hpoly]]] := lagrange_poly4 x1 y1 x2 y2 x3 y3 hc1 hc2 hc3 hx12 hx23 hx13_neq.
    pose u := y1 / ((x1 - x2) * (x1 - x3)) + y2 / ((x2 - x1) * (x2 - x3)) + y3 / ((x3 - x1) * (x3 - x2)).
    pose v := -(y1 * (x2 + x3) / ((x1 - x2) * (x1 - x3)) +
                y2 * (x1 + x3) / ((x2 - x1) * (x2 - x3)) +
                y3 * (x1 + x2) / ((x3 - x1) * (x3 - x2))).
    pose w := y1 * x2 * x3 / ((x1 - x2) * (x1 - x3)) +
              y2 * x1 * x3 / ((x2 - x1) * (x2 - x3)) +
              y3 * x1 * x2 / ((x3 - x1) * (x3 - x2)).
    have hu_nz : u <> Fp.zero.
    + case: (u = Fp.zero) => [hu0 | //] /=.
      suff: ec_add (ECAff x1 y1) (ECAff x2 y2) = ec_neg (ECAff x3 y3) by smt().
      pose l12 := (y2 - y1) / (x2 - x1); pose d12 := y1 - l12 * x1.
      have h21 : x2 - x1 <> Fp.zero by smt(@Fp).
      have h31 : x3 - x1 <> Fp.zero by smt(@Fp).
      have h32 : x3 - x2 <> Fp.zero by smt(@Fp).
      have hline3 : y3 = l12 * x3 + d12.
      * have h12' : x1 - x2 <> Fp.zero by smt(@Fp).
        have h13' : x1 - x3 <> Fp.zero by smt(@Fp).
        have h23' : x2 - x3 <> Fp.zero by smt(@Fp).
        have h12_13 : (x1 - x2) * (x1 - x3) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h12' h13').
        have h21_23 : (x2 - x1) * (x2 - x3) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h21 h23').
        have h31_32 : (x3 - x1) * (x3 - x2) <> Fp.zero by exact (Fp.ZModpField.mulf_neq0 _ _ h31 h32).
        have t1 : (y1 / ((x1 - x2) * (x1 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) = y1 * (x3 - x2).
        - have -> : (y1 / ((x1 - x2) * (x1 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) =
                    y1 * (x3 - x2) * (((x1 - x2) * (x1 - x3)) * inv ((x1 - x2) * (x1 - x3))) by ring.
          by rewrite (Fp.ZModpField.mulfV _ h12_13); ring.
        have t2 : (y2 / ((x2 - x1) * (x2 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) = -y2 * (x3 - x1).
        - have -> : (y2 / ((x2 - x1) * (x2 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) =
                    -y2 * (x3 - x1) * (((x2 - x1) * (x2 - x3)) * inv ((x2 - x1) * (x2 - x3))) by ring.
          by rewrite (Fp.ZModpField.mulfV _ h21_23); ring.
        have t3 : (y3 / ((x3 - x1) * (x3 - x2))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) = y3 * (x2 - x1).
        - have -> : (y3 / ((x3 - x1) * (x3 - x2))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) =
                    y3 * (x2 - x1) * (((x3 - x1) * (x3 - x2)) * inv ((x3 - x1) * (x3 - x2))) by ring.
          by rewrite (Fp.ZModpField.mulfV _ h31_32); ring.
        have hnum : y1 * (x3 - x2) - y2 * (x3 - x1) + y3 * (x2 - x1) = Fp.zero.
        - have -> : y1 * (x3 - x2) - y2 * (x3 - x1) + y3 * (x2 - x1) = u * ((x2 - x1) * (x3 - x1) * (x3 - x2)).
          + rewrite /u; have -> : (y1 / ((x1 - x2) * (x1 - x3)) + y2 / ((x2 - x1) * (x2 - x3)) + y3 / ((x3 - x1) * (x3 - x2))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) =
                                   (y1 / ((x1 - x2) * (x1 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) +
                                   (y2 / ((x2 - x1) * (x2 - x3))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) +
                                   (y3 / ((x3 - x1) * (x3 - x2))) * ((x2 - x1) * (x3 - x1) * (x3 - x2)) by ring.
            by rewrite t1 t2 t3; ring.
          by rewrite hu0 mul0r.
        have hprod0 : (y3 - (l12 * x3 + d12)) * (x2 - x1) = Fp.zero.
        - have -> : (y3 - (l12 * x3 + d12)) * (x2 - x1) =
                    (y3 - y1) * (x2 - x1) - (y2 - y1) * (x3 - x1) * ((x2 - x1) * inv (x2 - x1)) by rewrite /d12 /l12; ring.
          by rewrite (Fp.ZModpField.mulfV _ h21) -hnum; ring.
        by move: hprod0; rewrite Fp.ZModpField.mulf_eq0; smt(@Fp).
      have hl1' : y1 = l12 * x1 + d12 by rewrite /d12; ring.
      have hl2' : y2 = l12 * x2 + d12.
      * have -> : l12 * x2 + d12 = y1 + (y2 - y1) * ((x2 - x1) * inv (x2 - x1)) by rewrite /d12 /l12; ring.
        by rewrite (Fp.ZModpField.mulfV _ h21); ring.
      have htan' : x1 = x2 => f2 * y1 * l12 = f3 * x1 * x1 + a by smt().
      have hcub := cubic_line_factor x1 y1 x2 y2 l12 d12 x3 hc1 hc2 hl1' hl2' htan'.
      have hx3_0 : (x3 - x1) * (x3 - x2) * (x3 - (l12 * l12 - x1 - x2)) = Fp.zero by rewrite -hcub -hline3 hc3; ring.
      have hx3_eq : x3 = l12 * l12 - x1 - x2 by move: hx3_0; rewrite !Fp.ZModpField.mulf_eq0; smt(@Fp).
      have hy_ok : l12 * (x1 - (l12 * l12 - x1 - x2)) - y1 = -y3 by rewrite -hx3_eq hline3 /d12; ring.
      by rewrite /= ifF //= /line_slope ifF //= -/l12 hy_ok -hx3_eq.
    have hp4 := hpoly hu_nz; pose x4 := (Fp.one - f2 * u * v) / (u * u) - x1 - x2 - x3.
    have hdt12 : x1 = x2 => f2 * y1 * (f2 * u * x1 + v) = f3 * x1 * x1 + a by smt().
    have hdt32 : x3 = x2 => f2 * y3 * (f2 * u * x3 + v) = f3 * x3 * x3 + a by smt().
    have hlhs := quad_interp_add x1 y1 x2 y2 x3 y3 x4 u v w hc1 hc2 hc3 hnop12 hnop123 hu_nz hp4 hq1 hq2 hq3 hdt12.
    have hnop32 : !(x3 = x2 /\ y3 = -y2) by smt(@Fp).
    have hp4_op : poly4_roots u v w x1 x2 x3 x4 by exact hp4.
    have hp4' : poly4_roots u v w x3 x2 x1 x4.
    - move: hp4_op; rewrite /poly4_roots => -[hp4_3 [hp4_2 [hp4_1 hp4_0]]].
      split; [by rewrite hp4_3; ring | split; [by rewrite hp4_2; ring | split; [by rewrite hp4_1; ring | by rewrite hp4_0; ring]]].
    have hrhs := quad_interp_add x3 y3 x2 y2 x1 y1 x4 u v w hc3 hc2 hc1 hnop32 hnop231 hu_nz hp4' hq3 hq2 hq1 hdt32.
    have hfx23 : false = (x2 = x3) by smt().
    by rewrite hfx23 ?ec_add_aff_fold hlhs (ec_add_comm (ECAff x1 y1) (ec_add (ECAff x2 y2) (ECAff x3 y3)) hc1 (ec_add_on_curve (ECAff x2 y2) (ECAff x3 y3) hc2 hc3)) (ec_add_comm (ECAff x2 y2) (ECAff x3 y3) hc2 hc3) hrhs.
qed.

lemma ec_add_neg_l (P : pt) : on_curve P => ec_add (ec_neg P) P = ECInf.
proof. by case: P => [|x y] //=. qed.

lemma ec_add_neg_r (P : pt) : on_curve P => ec_add P (ec_neg P) = ECInf.
proof. by case: P => [|x y] //= _; rewrite opprK. qed.

lemma ec_neg_add (P Q : pt) :
  on_curve P => on_curve Q => ec_neg (ec_add P Q) = ec_add (ec_neg P) (ec_neg Q).
proof.
  move=> hP hQ.
  have hnP  : on_curve (ec_neg P) by exact (ec_neg_on_curve P hP).
  have hnQ  : on_curve (ec_neg Q) by exact (ec_neg_on_curve Q hQ).
  have hPQ  : on_curve (ec_add P Q) by exact (ec_add_on_curve P Q hP hQ).
  have hnPQ : on_curve (ec_neg (ec_add P Q)) by exact (ec_neg_on_curve _ hPQ).
  have hnPnQ : on_curve (ec_add (ec_neg P) (ec_neg Q)) by exact (ec_add_on_curve _ _ hnP hnQ).
  have hQnQ : on_curve (ec_add Q (ec_neg Q)) by exact (ec_add_on_curve _ _ hQ hnQ).
  have hnPQ_n : on_curve (ec_add (ec_neg P) (ec_add Q (ec_neg Q))) by exact (ec_add_on_curve _ _ hnP hQnQ).
  have hnP_Q : on_curve (ec_add (ec_neg P) (ec_neg Q)) by exact hnPnQ.
  have h1 : ec_add (ec_add P Q) (ec_add (ec_neg P) (ec_neg Q)) = ECInf.
  - rewrite (ec_add_assoc P Q (ec_add (ec_neg P) (ec_neg Q)) hP hQ hnPnQ).
    rewrite -(ec_add_assoc Q (ec_neg P) (ec_neg Q) hQ hnP hnQ).
    rewrite (ec_add_comm Q (ec_neg P) hQ hnP).
    rewrite (ec_add_assoc (ec_neg P) Q (ec_neg Q) hnP hQ hnQ).
    rewrite -(ec_add_assoc P (ec_neg P) (ec_add Q (ec_neg Q)) hP hnP hQnQ).
    by rewrite (ec_add_neg_r P hP) (ec_add_neg_r Q hQ) ec_add_0l.
  have h2 : ec_add (ec_add (ec_add P Q) (ec_add (ec_neg P) (ec_neg Q))) (ec_neg (ec_add P Q)) =
            ec_add ECInf (ec_neg (ec_add P Q)) by rewrite h1.
  move: h2.
  rewrite ec_add_0l (ec_add_comm (ec_add P Q) (ec_add (ec_neg P) (ec_neg Q)) hPQ hnPnQ).
  rewrite (ec_add_assoc (ec_add (ec_neg P) (ec_neg Q)) (ec_add P Q) (ec_neg (ec_add P Q)) hnPnQ hPQ hnPQ).
  by rewrite (ec_add_neg_r (ec_add P Q) hPQ) ec_add_0r => ->.
qed.

(* ============================================================================ *)
(* Scalar Multiplication Laws                                                   *)
(* ============================================================================ *)

op ec_mul_nat (n : int) (P : pt) : pt = iter n (ec_add P) ECInf.

op ec_mul (k : int) (P : pt) : pt =
  if 0 <= k then ec_mul_nat k P else ec_neg (ec_mul_nat (-k) P).

lemma ec_mul_nat_on_curve (n : int) (P : pt) :
  on_curve P => on_curve (ec_mul_nat n P).
proof.
  move=> hP; case: (0 <= n) => hn; last by rewrite /ec_mul_nat iter0 1:/#.
  elim/natind: n hn => [n hle hn | n hn ih _].
  - have -> : n = 0 by smt().
    by rewrite /ec_mul_nat iter0.
  - by rewrite /ec_mul_nat iterS // -/(ec_mul_nat n P); exact (ec_add_on_curve _ _ hP (ih hn)).
qed.

lemma ec_mul_on_curve (k : int) (P : pt) :
  on_curve P => on_curve (ec_mul k P).
proof.
  move=> hP; rewrite /ec_mul; case: (0 <= k) => hk; [|apply ec_neg_on_curve]; exact (ec_mul_nat_on_curve _ _ hP).
qed.

lemma ec_mul_0 (P : pt) : ec_mul 0 P = ECInf by rewrite /ec_mul /= /ec_mul_nat iter0.
lemma ec_mul_1 (P : pt) : ec_mul 1 P = P by rewrite /ec_mul /= /ec_mul_nat (_ : 1 = 0 + 1) // iterS // iter0 // ec_add_0r.

lemma ec_mul_neg (k : int) (P : pt) :
  ec_mul (-k) P = ec_neg (ec_mul k P).
proof.
  rewrite /ec_mul; case: (k = 0) => [-> /= | hnz].
  - by rewrite /ec_mul_nat iter0.
  - case: (0 <= k) => hk /=.
    + by rewrite (_ : (0 <= -k) = false) 1:/#.
    + by rewrite (_ : 0 <= -k) 1:/# /= ec_neg_invol.
qed.

lemma ec_mul_nat_add (m n : int) (P : pt) :
  0 <= m => 0 <= n => on_curve P =>
  ec_mul_nat (m + n) P = ec_add (ec_mul_nat m P) (ec_mul_nat n P).
proof.
  move=> hm hn hP; elim/natind: m hm => [m hle hm | m hm ih _].
  - have -> : m = 0 by smt().
    by rewrite add0z {2}/ec_mul_nat iter0 // ec_add_0l.
  - have -> : (m + 1) + n = (m + n) + 1 by ring.
    rewrite {1}/ec_mul_nat iterS 1:/# -/(ec_mul_nat (m + n) P) {2}/ec_mul_nat iterS 1:/# -/(ec_mul_nat m P) (ih hm).
    by rewrite (ec_add_assoc P (ec_mul_nat m P) (ec_mul_nat n P) hP (ec_mul_nat_on_curve _ _ hP) (ec_mul_nat_on_curve _ _ hP)).
qed.

lemma ec_mul_add (m n : int) (P : pt) :
  on_curve P =>
  ec_mul (m + n) P = ec_add (ec_mul m P) (ec_mul n P).
proof.
  move=> hP.
  have hsub : forall a b, 0 <= b <= a => ec_mul (a - b) P = ec_add (ec_mul a P) (ec_neg (ec_mul b P)).
  - move=> a b [hb hba]; rewrite /ec_mul (_ : 0 <= a - b) 1:/# (_ : 0 <= a) 1:/# (_ : 0 <= b) 1:/# /=.
    have {2}-> : a = (a - b) + b by ring.
    have ha_b : 0 <= a - b by smt().
    by rewrite (ec_mul_nat_add (a - b) b P ha_b hb hP) (ec_add_cancel (ec_mul_nat (a - b) P) (ec_mul_nat b P) (ec_mul_nat_on_curve _ _ hP) (ec_mul_nat_on_curve _ _ hP)).
  case: (0 <= m) => hm; case: (0 <= n) => hn.
  - rewrite /ec_mul (_ : 0 <= m + n) 1:/# /= hm hn /=; exact (ec_mul_nat_add _ _ _ hm hn hP).
  - case: (0 <= m + n) => hmn.
    + have -> : m + n = m - (-n) by ring.
      have hord' : 0 <= -n <= m by smt().
      by rewrite (hsub m (-n) hord') -ec_mul_neg Ring.IntID.opprK.
    + have -> : m + n = -((-n) - m) by ring.
      have hord' : 0 <= m <= -n by smt().
      rewrite ec_mul_neg (hsub (-n) m hord') ec_neg_add 1:(ec_mul_on_curve _ _ hP) 1:(ec_neg_on_curve _ (ec_mul_on_curve _ _ hP)).
      by rewrite ec_neg_invol (ec_add_comm (ec_neg (ec_mul (-n) P)) (ec_mul m P) (ec_neg_on_curve _ (ec_mul_on_curve _ _ hP)) (ec_mul_on_curve _ _ hP)) -ec_mul_neg.
  - case: (0 <= m + n) => hmn.
    + have -> : m + n = n - (-m) by ring.
      have hord' : 0 <= -m <= n by smt().
      by rewrite (hsub n (-m) hord') (ec_add_comm (ec_mul n P) (ec_neg (ec_mul (-m) P)) (ec_mul_on_curve _ _ hP) (ec_neg_on_curve _ (ec_mul_on_curve _ _ hP))) -ec_mul_neg.
    + have -> : m + n = -((-m) - n) by ring.
      have hord' : 0 <= n <= -m by smt().
      rewrite ec_mul_neg (hsub (-m) n hord') ec_neg_add 1:(ec_mul_on_curve _ _ hP) 1:(ec_neg_on_curve _ (ec_mul_on_curve _ _ hP)).
      by rewrite ec_neg_invol -ec_mul_neg.
  - have -> : m + n = -((-m) + (-n)) by ring.
    have hm' : 0 <= -m by smt().
    have hn' : 0 <= -n by smt().
    rewrite ec_mul_neg /ec_mul (_ : 0 <= -m + -n) 1:/# /= (_ : (0 <= m) = false) 1:/# /= (_ : (0 <= n) = false) 1:/# /=.
    by rewrite (ec_mul_nat_add (-m) (-n) P hm' hn' hP) (ec_neg_add (ec_mul_nat (-m) P) (ec_mul_nat (-n) P) (ec_mul_nat_on_curve _ _ hP) (ec_mul_nat_on_curve _ _ hP)).
qed.

lemma ec_mul_S (k : int) (P : pt) :
  on_curve P => ec_mul (k + 1) P = ec_add (ec_mul k P) P.
proof. by move=> hP; rewrite ec_mul_add // ec_mul_1. qed.

lemma ec_mul_2 (P : pt) :
  on_curve P => ec_mul 2 P = ec_dbl P.
proof. by move=> hP; rewrite (_ : 2 = 1 + 1) // ec_mul_add // ec_mul_1. qed.

lemma ec_mul_neg_pt (k : int) (P : pt) :
  on_curve P => ec_mul k (ec_neg P) = ec_neg (ec_mul k P).
proof.
  move=> hP; have : forall n, 0 <= n => ec_mul_nat n (ec_neg P) = ec_neg (ec_mul_nat n P).
  - elim/natind => [n hle hn | n hn ih _].
    + have -> : n = 0 by smt().
      by rewrite {1}/ec_mul_nat iter0 // /ec_mul_nat iter0.
    + by rewrite {1}/ec_mul_nat iterS // -/(ec_mul_nat n (ec_neg P)) (ih hn) /ec_mul_nat iterS // -/(ec_mul_nat n P) (ec_neg_add P (ec_mul_nat n P) hP (ec_mul_nat_on_curve _ _ hP)).
  move=> hnat; rewrite /ec_mul; case: (0 <= k) => hk; [exact (hnat k hk) | by rewrite hnat 1:/#].
qed.

lemma ec_mul_mul (m n : int) (P : pt) :
  on_curve P => ec_mul (m * n) P = ec_mul m (ec_mul n P).
proof.
  move=> hP.
  have hpos : forall k, 0 <= k => ec_mul (k * n) P = ec_mul k (ec_mul n P).
  - elim/natind => [k hle hk | k hk ih _].
    + have -> : k = 0 by smt().
      have -> : 0 * n = 0 by ring.
      by rewrite !ec_mul_0.
    + have -> : (k + 1) * n = k * n + n by ring.
      by rewrite ec_mul_add // (ih hk) ec_mul_S 1:(ec_mul_on_curve _ _ hP).
  case: (0 <= m) => hm; first by exact (hpos m hm).
  have -> : m * n = -((-m) * n) by ring.
  by rewrite ec_mul_neg hpos 1:/# -(ec_mul_neg (-m)) Ring.IntID.opprK.
qed.

lemma ec_mul_inf (k : int) : ec_mul k ECInf = ECInf.
proof.
  have hnat : forall n, 0 <= n => ec_mul_nat n ECInf = ECInf.
  - elim/natind => [n hle hn | n hn ih _].
    + have -> : n = 0 by smt().
      by rewrite /ec_mul_nat iter0.
    + by rewrite /ec_mul_nat iterS // -/(ec_mul_nat n ECInf) (ih hn) ec_add_0l.
  by rewrite /ec_mul; case: (0 <= k) => hk; rewrite hnat 1:/# /=.
qed.

lemma ec_mul_mod_order (ord k : int) (P : pt) :
  on_curve P => 0 < ord => ec_mul ord P = ECInf =>
  ec_mul k P = ec_mul (k %% ord) P.
proof.
  move=> hP hord hzero.
  have {1}-> : k = (k %/ ord) * ord + (k %% ord) by have := divz_eq k ord; smt().
  by rewrite ec_mul_add // ec_mul_mul // hzero ec_mul_inf ec_add_0l.
qed.

(* Prime-order subgroup non-degeneracy: 0 < k < ord => k*P <> ECInf *)
lemma ec_mul_prime_order_neq_inf (ord k : int) (P : pt) :
  on_curve P => P <> ECInf => prime ord => ec_mul ord P = ECInf =>
  0 < k < ord => ec_mul k P <> ECInf.
proof.
  move=> hP hPnz hpr hord hk; case: (ec_mul k P = ECInf) => [hbad | //] /=.
  have hcop : coprime ord k by apply prime_coprime => //; rewrite modz_small; smt().
  case: (Bezout ord k hcop) => u v huv.
  have h1 : ec_mul 1 P = P by exact ec_mul_1.
  rewrite -huv (ec_mul_add _ _ _ hP) (ec_mul_mul u ord P hP) (ec_mul_mul v k P hP) hord hbad !ec_mul_inf ec_add_0l in h1.
  by move: hPnz; rewrite -h1.
qed.

end ShortWeierstrass.
