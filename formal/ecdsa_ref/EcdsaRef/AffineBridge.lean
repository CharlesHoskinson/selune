module

public import NativeSecpVerify
public import EcdsaRef.DoubleAndAdd
public import EcdsaRef.MathlibBridge
import Mathlib.Tactic

@[expose] public section

namespace EcdsaRef.AffineBridge

open NativeSecpVerify
open EcdsaRef.MathlibBridge

local instance : Fact (Nat.Prime p) := ⟨EcdsaRef.Primality.secp256k1_p_prime⟩

abbrev CurvePoint := (shortCurve (7 : ZMod p)).Point

def valid : Option Point → Prop
  | none => True
  | some point =>
      point.x < p ∧ point.y < p ∧
        (point.y : ZMod p) ^ 2 = (point.x : ZMod p) ^ 3 + 7

noncomputable def decode : Option Point → CurvePoint
  | none => 0
  | some point => nativePoint (jacobianOfAffine point)

def canonical : Option Point → Prop
  | none => True
  | some point => point.x < p ∧ point.y < p

theorem valid_canonical (point : Option Point) (h : valid point) :
    canonical point := by
  cases point with
  | none => trivial
  | some point => exact ⟨h.1, h.2.1⟩

theorem decode_some (point : Point) (h : valid (some point)) :
    ∃ hp : (shortCurve (7 : ZMod p)).Nonsingular
        (point.x : ZMod p) (point.y : ZMod p),
      decode (some point) = .some (point.x : ZMod p) (point.y : ZMod p) hp := by
  have hp : (shortCurve (7 : ZMod p)).Nonsingular
      (point.x : ZMod p) (point.y : ZMod p) :=
    ((shortCurve (7 : ZMod p)).equation_iff_nonsingular_of_Δ_ne_zero
      secp_discriminant_ne_zero).mp
      ((shortCurve_equation_iff (7 : ZMod p) _ _).mpr (by
        simpa [EcdsaRef.Jacobian.onAffineCurve] using h.2.2))
  refine ⟨hp, ?_⟩
  have hv : EcdsaRef.NativeBridge.curveValid (jacobianOfAffine point) :=
    EcdsaRef.NativeBridge.curveValid_ofAffine point h.1 h.2.1 h.2.2
  rw [decode, nativePoint_of_valid _ hv]
  unfold nativeToPoint toPoint
  simp [jacobianOfAffine]

theorem canonical_addWith (invFn : Nat → Nat → Nat)
    (left right : Option Point)
    (hl : canonical left) (hr : canonical right) :
    canonical (addWith invFn left right) := by
  cases left with
  | none => simpa [addWith] using hr
  | some a =>
    cases right with
    | none => simpa [addWith] using hl
    | some b =>
      simp only [addWith, Id.run]
      split_ifs
      all_goals dsimp [canonical, pure]
      all_goals exact ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide)⟩

theorem cast_ne_of_canonical {a b : Nat}
    (ha : a < p) (hb : b < p) (hne : a ≠ b) :
    (a : ZMod p) ≠ (b : ZMod p) := by
  intro heq
  apply hne
  have hmod := (ZMod.natCast_eq_natCast_iff' a b p).mp heq
  simpa [Nat.mod_eq_of_lt ha, Nat.mod_eq_of_lt hb] using hmod

theorem addWith_distinct_cast (a b : Point)
    (hax : a.x < p) (hay : a.y < p)
    (hbx : b.x < p) (_hby : b.y < p)
    (hx : a.x ≠ b.x) :
    ∃ c : Point,
      addWith inverse (some a) (some b) = some c ∧
      (c.x : ZMod p) =
        (((b.y : ZMod p) - (a.y : ZMod p)) /
          ((b.x : ZMod p) - (a.x : ZMod p))) ^ 2 -
          (a.x : ZMod p) - (b.x : ZMod p) ∧
      (c.y : ZMod p) =
        (((b.y : ZMod p) - (a.y : ZMod p)) /
          ((b.x : ZMod p) - (a.x : ZMod p))) *
          ((a.x : ZMod p) - (c.x : ZMod p)) - (a.y : ZMod p) := by
  let numerator := subMod b.y a.y p
  let denominator := subMod b.x a.x p
  let slope := numerator * inverse denominator p % p
  let x := subMod (subMod (slope * slope % p) a.x p) b.x p
  let y := subMod (slope * subMod a.x x p % p) a.y p
  let c : Point := ⟨x, y⟩
  have hresult : addWith inverse (some a) (some b) = some c := by
    simp [addWith, hx, c, x, y, slope, numerator, denominator]
  have hden : (denominator : ZMod p) ≠ 0 := by
    rw [show (denominator : ZMod p) = (b.x : ZMod p) - (a.x : ZMod p) from
      EcdsaRef.NativeBridge.subMod_cast b.x a.x hax]
    exact sub_ne_zero.mpr (Ne.symm (cast_ne_of_canonical hax hbx hx))
  have hslope : (slope : ZMod p) =
      ((b.y : ZMod p) - (a.y : ZMod p)) /
        ((b.x : ZMod p) - (a.x : ZMod p)) := by
    have hnumerator : (numerator : ZMod p) =
        (b.y : ZMod p) - (a.y : ZMod p) :=
      EcdsaRef.NativeBridge.subMod_cast b.y a.y hay
    have hdenominator : (denominator : ZMod p) =
        (b.x : ZMod p) - (a.x : ZMod p) :=
      EcdsaRef.NativeBridge.subMod_cast b.x a.x hax
    simp only [slope, ZMod.natCast_mod, Nat.cast_mul]
    rw [hnumerator,
      EcdsaRef.InverseBridge.inverse_p_correct denominator hden,
      hdenominator]
    simp [div_eq_mul_inv]
  have hxcast : (x : ZMod p) =
      (slope : ZMod p) ^ 2 - (a.x : ZMod p) - (b.x : ZMod p) := by
    unfold x
    rw [EcdsaRef.NativeBridge.subMod_cast _ b.x hbx,
      EcdsaRef.NativeBridge.subMod_cast _ a.x hax]
    simp only [ZMod.natCast_mod, Nat.cast_mul]
    ring
  have hycast : (y : ZMod p) =
      (slope : ZMod p) * ((a.x : ZMod p) - (x : ZMod p)) -
        (a.y : ZMod p) := by
    unfold y
    rw [EcdsaRef.NativeBridge.subMod_cast _ a.y hay]
    simp only [ZMod.natCast_mod, Nat.cast_mul]
    rw [EcdsaRef.NativeBridge.subMod_cast a.x x
      (EcdsaRef.NativeBridge.subMod_lt _ _)]
  refine ⟨c, hresult, ?_, ?_⟩
  · simp only [c, hxcast, hslope]
  · simp only [c, hycast, hslope]

theorem addWith_distinct_refines (a b : Point)
    (ha : valid (some a)) (hb : valid (some b)) (hx : a.x ≠ b.x) :
    valid (addWith inverse (some a) (some b)) ∧
      decode (addWith inverse (some a) (some b)) =
        decode (some a) + decode (some b) := by
  obtain ⟨c, hadd, hcx, hcy⟩ :=
    addWith_distinct_cast a b ha.1 ha.2.1 hb.1 hb.2.1 hx
  obtain ⟨hna, hda⟩ := decode_some a ha
  obtain ⟨hnb, hdb⟩ := decode_some b hb
  have hxF : (a.x : ZMod p) ≠ (b.x : ZMod p) :=
    cast_ne_of_canonical ha.1 hb.1 hx
  obtain ⟨hnc, hgroup⟩ := shortCurve_secant_groupLaw
    (7 : ZMod p) (a.x : ZMod p) (a.y : ZMod p)
    (b.x : ZMod p) (b.y : ZMod p) hna hnb hxF
  have hcurveC : (c.y : ZMod p) ^ 2 = (c.x : ZMod p) ^ 3 + 7 := by
    have heqn := ((shortCurve (7 : ZMod p)).equation_iff_nonsingular_of_Δ_ne_zero
      secp_discriminant_ne_zero).mpr hnc
    have hcurve := (shortCurve_equation_iff (7 : ZMod p) _ _).mp heqn
    simpa [EcdsaRef.Jacobian.onAffineCurve, hcx, hcy] using hcurve
  have hcanon : canonical (some c) := by
    rw [← hadd]
    exact canonical_addWith inverse (some a) (some b)
      (valid_canonical _ ha) (valid_canonical _ hb)
  have hc : valid (some c) := ⟨hcanon.1, hcanon.2, hcurveC⟩
  obtain ⟨hnc', hdc⟩ := decode_some c hc
  constructor
  · simpa only [hadd] using hc
  · rw [hadd, hdc, hda, hdb]
    simpa only [hcx, hcy] using hgroup

theorem addWith_opposite_refines (a b : Point)
    (ha : valid (some a)) (hb : valid (some b))
    (hx : a.x = b.x) (hy : (a.y + b.y) % p = 0) :
    valid (addWith inverse (some a) (some b)) ∧
      decode (addWith inverse (some a) (some b)) =
        decode (some a) + decode (some b) := by
  obtain ⟨hna, hda⟩ := decode_some a ha
  obtain ⟨hnb, hdb⟩ := decode_some b hb
  have hxF : (a.x : ZMod p) = (b.x : ZMod p) := congrArg _ hx
  have hyF : (a.y : ZMod p) =
      (shortCurve (7 : ZMod p)).negY (b.x : ZMod p) (b.y : ZMod p) := by
    have hsum : (a.y : ZMod p) + (b.y : ZMod p) = 0 := by
      have hcast := congrArg (fun t : Nat => (t : ZMod p)) hy
      simpa only [ZMod.natCast_mod, Nat.cast_add, Nat.cast_zero] using hcast
    simpa [WeierstrassCurve.Affine.negY, shortCurve] using eq_neg_of_add_eq_zero_left hsum
  have hgroup : decode (some a) + decode (some b) = 0 := by
    rw [hda, hdb]
    exact WeierstrassCurve.Affine.Point.add_of_Y_eq hxF hyF
  have hresult : addWith inverse (some a) (some b) = none := by
    simp [addWith, hx, hy]
  constructor
  · simp [hresult, valid]
  · rw [hresult]
    change 0 = decode (some a) + decode (some b)
    exact hgroup.symm

theorem same_x_not_opposite_same_y (a b : Point)
    (ha : valid (some a)) (hb : valid (some b))
    (hx : a.x = b.x) (hsum : (a.y + b.y) % p ≠ 0) :
    a.y = b.y := by
  have hxF : (a.x : ZMod p) = (b.x : ZMod p) := congrArg _ hx
  have hysq : (a.y : ZMod p) ^ 2 = (b.y : ZMod p) ^ 2 := by
    rw [ha.2.2, hb.2.2, hxF]
  have hsumF : (a.y : ZMod p) + (b.y : ZMod p) ≠ 0 := by
    intro hzero
    apply hsum
    have hcast : ((a.y + b.y : Nat) : ZMod p) = 0 := by
      simpa only [Nat.cast_add] using hzero
    have hmod := (ZMod.natCast_eq_natCast_iff' (a.y + b.y) 0 p).mp hcast
    simpa using hmod
  have hdiff : (a.y : ZMod p) - (b.y : ZMod p) = 0 := by
    have hmul : ((a.y : ZMod p) - (b.y : ZMod p)) *
        ((a.y : ZMod p) + (b.y : ZMod p)) = 0 := by
      calc
        _ = (a.y : ZMod p) ^ 2 - (b.y : ZMod p) ^ 2 := by ring
        _ = 0 := by rw [hysq]; ring
    exact (mul_eq_zero.mp hmul).resolve_right hsumF
  have hyF : (a.y : ZMod p) = (b.y : ZMod p) := sub_eq_zero.mp hdiff
  have hmod := (ZMod.natCast_eq_natCast_iff' a.y b.y p).mp hyF
  simpa [Nat.mod_eq_of_lt ha.2.1, Nat.mod_eq_of_lt hb.2.1] using hmod

theorem addWith_tangent_cast (a : Point)
    (hax : a.x < p) (hay : a.y < p)
    (hsum : (a.y + a.y) % p ≠ 0) :
    ∃ c : Point,
      addWith inverse (some a) (some a) = some c ∧
      (c.x : ZMod p) =
        EcdsaRef.Jacobian.affineDoubleX (a.x : ZMod p) (a.y : ZMod p) ∧
      (c.y : ZMod p) =
        EcdsaRef.Jacobian.affineDoubleY (a.x : ZMod p) (a.y : ZMod p) := by
  let numerator := 3 * a.x * a.x % p
  let denominator := 2 * a.y % p
  let slope := numerator * inverse denominator p % p
  let x := subMod (subMod (slope * slope % p) a.x p) a.x p
  let y := subMod (slope * subMod a.x x p % p) a.y p
  let c : Point := ⟨x, y⟩
  have hresult : addWith inverse (some a) (some a) = some c := by
    simp [addWith, hsum, c, x, y, slope, numerator, denominator]
  have hden : (denominator : ZMod p) ≠ 0 := by
    intro hzero
    apply hsum
    have hcast : ((a.y + a.y : Nat) : ZMod p) = 0 := by
      have hNat : a.y + a.y = 2 * a.y := by omega
      rw [hNat]
      have hden_eq : (denominator : ZMod p) = ((2 * a.y : Nat) : ZMod p) := by
        dsimp [denominator]
        exact ZMod.natCast_mod _ _
      exact hden_eq.symm.trans hzero
    have hmod := (ZMod.natCast_eq_natCast_iff' (a.y + a.y) 0 p).mp hcast
    simpa using hmod
  have hslope : (slope : ZMod p) =
      (3 * (a.x : ZMod p) ^ 2) / (2 * (a.y : ZMod p)) := by
    have hnumerator : (numerator : ZMod p) =
        3 * (a.x : ZMod p) ^ 2 := by
      simp [numerator, ZMod.natCast_mod]
      ring
    have hdenominator : (denominator : ZMod p) =
        2 * (a.y : ZMod p) := by
      simp [denominator, ZMod.natCast_mod]
    simp only [slope, ZMod.natCast_mod, Nat.cast_mul]
    rw [hnumerator,
      EcdsaRef.InverseBridge.inverse_p_correct denominator hden,
      hdenominator]
    simp [div_eq_mul_inv]
  have hxcast : (x : ZMod p) =
      (slope : ZMod p) ^ 2 - 2 * (a.x : ZMod p) := by
    unfold x
    rw [EcdsaRef.NativeBridge.subMod_cast _ a.x hax,
      EcdsaRef.NativeBridge.subMod_cast _ a.x hax]
    simp only [ZMod.natCast_mod, Nat.cast_mul]
    ring
  have hycast : (y : ZMod p) =
      (slope : ZMod p) * ((a.x : ZMod p) - (x : ZMod p)) -
        (a.y : ZMod p) := by
    unfold y
    rw [EcdsaRef.NativeBridge.subMod_cast _ a.y hay]
    simp only [ZMod.natCast_mod, Nat.cast_mul]
    rw [EcdsaRef.NativeBridge.subMod_cast a.x x
      (EcdsaRef.NativeBridge.subMod_lt _ _)]
  refine ⟨c, hresult, ?_, ?_⟩
  · simpa [EcdsaRef.Jacobian.affineDoubleX, hslope] using hxcast
  · simpa only [c, hslope, hxcast, EcdsaRef.Jacobian.affineDoubleY,
      EcdsaRef.Jacobian.affineDoubleX] using hycast

theorem addWith_tangent_refines (a : Point)
    (ha : valid (some a)) (hsum : (a.y + a.y) % p ≠ 0) :
    valid (addWith inverse (some a) (some a)) ∧
      decode (addWith inverse (some a) (some a)) =
        decode (some a) + decode (some a) := by
  obtain ⟨c, hadd, hcx, hcy⟩ :=
    addWith_tangent_cast a ha.1 ha.2.1 hsum
  obtain ⟨hna, hda⟩ := decode_some a ha
  have hyNat : a.y ≠ 0 := by
    intro hzero
    simp [hzero] at hsum
  have hyF : (a.y : ZMod p) ≠ 0 :=
    cast_ne_of_canonical ha.2.1 (by decide) hyNat
  have h2 : (2 : ZMod p) ≠ 0 := by decide
  obtain ⟨hnc, hgroup⟩ := shortCurve_tangent_groupLaw
    (7 : ZMod p) (a.x : ZMod p) (a.y : ZMod p) hna hyF h2
  have hcurveC : (c.y : ZMod p) ^ 2 = (c.x : ZMod p) ^ 3 + 7 := by
    have heqn := ((shortCurve (7 : ZMod p)).equation_iff_nonsingular_of_Δ_ne_zero
      secp_discriminant_ne_zero).mpr hnc
    have hcurve := (shortCurve_equation_iff (7 : ZMod p) _ _).mp heqn
    simpa [EcdsaRef.Jacobian.onAffineCurve, hcx, hcy] using hcurve
  have hcanon : canonical (some c) := by
    rw [← hadd]
    exact canonical_addWith inverse (some a) (some a)
      (valid_canonical _ ha) (valid_canonical _ ha)
  have hc : valid (some c) := ⟨hcanon.1, hcanon.2, hcurveC⟩
  obtain ⟨hnc', hdc⟩ := decode_some c hc
  constructor
  · simpa only [hadd] using hc
  · rw [hadd, hdc, hda]
    simpa only [hcx, hcy] using hgroup

theorem addWith_refines (left right : Option Point)
    (hl : valid left) (hr : valid right) :
    valid (addWith inverse left right) ∧
      decode (addWith inverse left right) = decode left + decode right := by
  cases left with
  | none => simpa [addWith, decode] using hr
  | some a =>
    cases right with
    | none => simpa [addWith, decode] using hl
    | some b =>
      by_cases hx : a.x = b.x
      · by_cases hy : (a.y + b.y) % p = 0
        · exact addWith_opposite_refines a b hl hr hx hy
        · have hyeq := same_x_not_opposite_same_y a b hl hr hx hy
          have hab : a = b := by
            cases a with
            | mk ax ay =>
              cases b with
              | mk bx byy =>
                exact congrArg₂ Point.mk hx hyeq
          cases hab
          exact addWith_tangent_refines a hl hy
      · exact addWith_distinct_refines a b hl hr hx

/-- The executable affine multiplier admits the same scalar-loop invariant
    as the Jacobian multiplier. The point-operation hypotheses are discharged
    separately for canonical points on the curve. -/
theorem mulLoopWith_refines
    {E : Type*} [AddCommMonoid E]
    (invFn : Nat → Nat → Nat)
    (valid : Option Point → Prop) (decode : Option Point → E)
    (hadd_valid : ∀ a b, valid a → valid b → valid (addWith invFn a b))
    (hadd_decode : ∀ a b, valid a → valid b →
      decode (addWith invFn a b) = decode a + decode b)
    (k : Nat) (acc base : Option Point)
    (hacc : valid acc) (hbase : valid base) :
    valid (mulLoopWith invFn k acc base) ∧
      decode (mulLoopWith invFn k acc base) =
        decode acc + k • decode base := by
  induction k using Nat.strong_induction_on generalizing acc base with
  | ind k ih =>
    by_cases hk : k = 0
    · subst k
      simp [mulLoopWith, hacc]
    · have hlt : k / 2 < k :=
        Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)
      let nextAcc := if k % 2 == 1 then addWith invFn acc base else acc
      let nextBase := addWith invFn base base
      have hnextAcc : valid nextAcc := by
        unfold nextAcc
        split_ifs with h
        · exact hadd_valid acc base hacc hbase
        · exact hacc
      have hnextBase : valid nextBase := hadd_valid base base hbase hbase
      have hrec := ih (k / 2) hlt nextAcc nextBase hnextAcc hnextBase
      have hdef : mulLoopWith invFn k acc base =
          mulLoopWith invFn (k / 2) nextAcc nextBase := by
        rw [mulLoopWith.eq_1]
        simp [hk, nextAcc, nextBase]
      rw [hdef]
      refine ⟨hrec.1, ?_⟩
      rw [hrec.2]
      have hacc_decode : decode nextAcc =
          decode acc + if k % 2 == 1 then decode base else 0 := by
        unfold nextAcc
        split_ifs with h
        · simp [hadd_decode acc base hacc hbase]
        · simp
      have hbase_decode : decode nextBase = decode base + decode base := by
        exact hadd_decode base base hbase hbase
      rw [hacc_decode, hbase_decode]
      exact (EcdsaRef.DoubleAndAdd.step_preserves k (decode acc) (decode base)).symm

theorem mulLoopWith_correct (k : Nat) (acc base : Option Point)
    (hacc : valid acc) (hbase : valid base) :
    valid (mulLoopWith inverse k acc base) ∧
      decode (mulLoopWith inverse k acc base) =
        decode acc + k • decode base :=
  mulLoopWith_refines inverse valid decode
    (fun a b ha hb => (addWith_refines a b ha hb).1)
    (fun a b ha hb => (addWith_refines a b ha hb).2)
    k acc base hacc hbase

theorem mulWith_correct (k : Nat) (point : Point)
    (hp : valid (some point)) :
    valid (mulWith inverse k point) ∧
      decode (mulWith inverse k point) = k • decode (some point) := by
  have h := mulLoopWith_correct k none (some point) trivial hp
  simpa [mulWith, decode] using h

theorem pointXCheck_decode (point : Option Point) (hp : valid point) :
    pointXCheck (decode point) = affineRCheck point := by
  cases point with
  | none => simp [decode, pointXCheck, pointX?, affineRCheck]
  | some a =>
    obtain ⟨hn, hdecode⟩ := decode_some a hp
    rw [hdecode]
    have hval : ((a.x : ZMod p).val) = a.x :=
      ZMod.val_cast_of_lt hp.1
    simp [pointXCheck, pointX?, hval, affineRCheck]

theorem pointXCheckFor_decode (r : Nat) (point : Option Point)
    (hp : valid point) :
    (match pointX? (decode point) with
      | none => false
      | some x => x.val % n == r) = affineRCheckFor r point := by
  cases point with
  | none => simp [decode, pointX?, affineRCheckFor]
  | some a =>
    obtain ⟨hn, hdecode⟩ := decode_some a hp
    rw [hdecode]
    have hval : ((a.x : ZMod p).val) = a.x :=
      ZMod.val_cast_of_lt hp.1
    simp [pointX?, hval, affineRCheckFor]

theorem curve_check_of_valid (q : Point) (hq : valid (some q)) :
    q.y * q.y % p = (q.x * q.x % p * q.x + 7) % p := by
  apply (ZMod.natCast_eq_natCast_iff'
    (q.y * q.y) (q.x * q.x % p * q.x + 7) p).mp
  simpa [pow_succ, pow_two, mul_assoc, ZMod.natCast_mod] using hq.2.2

/-- The executable affine verifier computes the Mathlib ECDSA point check
    for every canonical public key on secp256k1 and every digest. -/
theorem verify_eq_mathematical (q : Point) (z : Nat)
    (hq : valid (some q)) :
    verify q z = pointXCheck (mathematicalVerificationPoint q z) := by
  have hg : valid (some generator) := by
    have h := EcdsaRef.NativeBridge.generator_curveValid
    refine ⟨h.1.1, h.1.2.1, ?_⟩
    simpa [EcdsaRef.Jacobian.onProjectiveCurve, jacobianOfAffine] using
      h.2.resolve_left (by decide)
  let u₁ := z * inverse sigS n % n
  let u₂ := sigR * inverse sigS n % n
  let result := addWith inverse (mulWith inverse u₁ generator)
    (mulWith inverse u₂ q)
  have hmulG := mulWith_correct u₁ generator hg
  have hmulQ := mulWith_correct u₂ q hq
  have hadd := addWith_refines
    (mulWith inverse u₁ generator) (mulWith inverse u₂ q)
    hmulG.1 hmulQ.1
  have hpoint : decode result = mathematicalVerificationPoint q z := by
    rw [hadd.2, hmulG.2, hmulQ.2]
    unfold mathematicalVerificationPoint
    rw [← verifier_u₁_eq z, ← verifier_u₂_eq]
    rfl
  have hcheck :
      affineRCheck result =
      pointXCheck (mathematicalVerificationPoint q z) := by
    exact (pointXCheck_decode result hadd.1).symm.trans
      (congrArg pointXCheck hpoint)
  have hcurve := curve_check_of_valid q hq
  have hr : sigR ≠ 0 ∧ sigR < n := by decide
  have hs : sigS ≠ 0 ∧ sigS < n ∧ sigS ≤ n / 2 := by decide
  have hguard : ¬((n ≤ sigR ∨ n ≤ sigS) ∨ n / 2 < sigS) := by omega
  have hqguard :
      (q.x ≥ p || q.y ≥ p ||
        q.y * q.y % p != (q.x * q.x % p * q.x + 7) % p) = false := by
    simp [Nat.not_le.mpr hq.1, Nat.not_le.mpr hq.2.1, hcurve]
  have hsigguard :
      (sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2) = false := by
    decide
  unfold verify verifyWith
  simp only [hqguard, hsigguard, Bool.false_eq_true, ite_false]
  exact hcheck

end EcdsaRef.AffineBridge
