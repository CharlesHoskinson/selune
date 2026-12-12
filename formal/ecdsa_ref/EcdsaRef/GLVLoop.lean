module

public import EcdsaRef.GLVSplit

@[expose] public section

/-!
# Four-way GLV scalar loop

This file separates the mathematical bit recurrence from the executable
Jacobian table and loop. The table refinement is a separate obligation.
-/

namespace EcdsaRef.GLVLoop

variable {E : Type*} [AddCommMonoid E]

theorem scalar_div2 (k : Nat) (P : E) :
    k • P = (k / 2) • P + (k / 2) • P + (k % 2) • P := by
  have hk : k = (k / 2) * 2 + k % 2 := by omega
  conv_lhs => rw [hk]
  simp [add_nsmul, mul_nsmul, two_nsmul]

theorem four_div2 (a b c d : Nat) (A B C D : E) :
    a • A + b • B + c • C + d • D =
      let high := (a / 2) • A + (b / 2) • B +
        (c / 2) • C + (d / 2) • D
      high + high +
        ((a % 2) • A + (b % 2) • B +
          (c % 2) • C + (d % 2) • D) := by
  rw [scalar_div2 a A, scalar_div2 b B,
    scalar_div2 c C, scalar_div2 d D]
  dsimp
  abel

end EcdsaRef.GLVLoop

namespace EcdsaRef.GLVLoop

open NativeSecpVerify EcdsaRef.NativeBridge EcdsaRef.MathlibBridge

local instance : Fact (Nat.Prime p) :=
  ⟨EcdsaRef.Primality.secp256k1_p_prime⟩

theorem glvFourTable_size (points : Array Point) :
    (glvFourTable points).size = 16 := by
  simp [glvFourTable]

theorem glvFourTable_zero (points : Array Point) :
    (glvFourTable points).getD 0 jacobianZero = jacobianZero := by
  simp [glvFourTable]

def glvFourEntry (points : Array Point) (mask : Nat) : Jacobian :=
  (List.range' 0 4).foldl (fun entry bit =>
    if (mask / (2 ^ bit)) % 2 == 1 then
      jacobianAdd entry (jacobianOfAffine (points.getD bit generator))
    else entry) jacobianZero

private theorem glvFourTable_eq_entries (points : Array Point) :
    glvFourTable points = #[glvFourEntry points 0,
      glvFourEntry points 1,
      glvFourEntry points 2,
      glvFourEntry points 3,
      glvFourEntry points 4,
      glvFourEntry points 5,
      glvFourEntry points 6,
      glvFourEntry points 7,
      glvFourEntry points 8,
      glvFourEntry points 9,
      glvFourEntry points 10,
      glvFourEntry points 11,
      glvFourEntry points 12,
      glvFourEntry points 13,
      glvFourEntry points 14,
      glvFourEntry points 15] := by
  simp [glvFourTable, glvFourEntry, List.range', List.forIn_cons, List.foldl]

theorem glvFourTable_getD (points : Array Point) (mask : Nat) (hmask : mask < 16) :
    (glvFourTable points).getD mask jacobianZero = glvFourEntry points mask := by
  rw [glvFourTable_eq_entries]
  interval_cases mask <;> rfl

theorem glvFourEntry_one_valid (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator))) :
    curveValid (glvFourEntry points 1) := by
  simpa [glvFourEntry, List.range', List.foldl,
    jacobianAdd, jacobianZero] using h0

theorem glvFold_valid (points : Array Point) (mask : Nat)
    (bits : List Nat) (entry : Jacobian)
    (hentry : curveValid entry)
    (hpoints : ∀ bit ∈ bits,
      curveValid (jacobianOfAffine (points.getD bit generator))) :
    curveValid (bits.foldl (fun acc bit =>
      if (mask / (2 ^ bit)) % 2 == 1 then
        jacobianAdd acc (jacobianOfAffine (points.getD bit generator))
      else acc) entry) := by
  induction bits generalizing entry with
  | nil => simpa using hentry
  | cons bit rest ih =>
    simp only [List.foldl_cons]
    have hbit := hpoints bit (by simp)
    have hrest : ∀ i ∈ rest,
        curveValid (jacobianOfAffine (points.getD i generator)) := by
      intro i hi
      exact hpoints i (by simp [hi])
    by_cases h : (mask / (2 ^ bit)) % 2 = 1
    · simp only [h]
      exact ih _ (curveValid_add _ _ hentry hbit) hrest
    · have hbeq : ((mask / (2 ^ bit)) % 2 == 1) = false := by simp [h]
      simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
      exact ih _ hentry hrest

theorem glvFourEntry_valid (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator)))
    (h1 : curveValid (jacobianOfAffine (points.getD 1 generator)))
    (h2 : curveValid (jacobianOfAffine (points.getD 2 generator)))
    (h3 : curveValid (jacobianOfAffine (points.getD 3 generator)))
    (mask : Nat) : curveValid (glvFourEntry points mask) := by
  unfold glvFourEntry
  apply glvFold_valid points mask (List.range' 0 4) jacobianZero curveValid_zero
  intro bit hb
  have hcases : bit = 0 ∨ bit = 1 ∨ bit = 2 ∨ bit = 3 := by
    simpa [List.range'] using hb
  rcases hcases with rfl | rfl | rfl | rfl
  · exact h0
  · exact h1
  · exact h2
  · exact h3

theorem glvFold_point (points : Array Point) (mask : Nat)
    (bits : List Nat) (entry : Jacobian)
    (hentry : curveValid entry)
    (hpoints : ∀ bit ∈ bits,
      curveValid (jacobianOfAffine (points.getD bit generator))) :
    nativePoint (bits.foldl (fun acc bit =>
      if (mask / (2 ^ bit)) % 2 == 1 then
        jacobianAdd acc (jacobianOfAffine (points.getD bit generator))
      else acc) entry) =
    bits.foldl (fun acc bit =>
      if (mask / (2 ^ bit)) % 2 == 1 then
        acc + nativePoint (jacobianOfAffine (points.getD bit generator))
      else acc) (nativePoint entry) := by
  induction bits generalizing entry with
  | nil => rfl
  | cons bit rest ih =>
    simp only [List.foldl_cons]
    have hbit := hpoints bit (by simp)
    have hrest : ∀ i ∈ rest,
        curveValid (jacobianOfAffine (points.getD i generator)) := by
      intro i hi
      exact hpoints i (by simp [hi])
    by_cases h : (mask / (2 ^ bit)) % 2 = 1
    · have hi := ih _ (curveValid_add _ _ hentry hbit) hrest
      rw [nativePoint_add entry _ hentry hbit] at hi
      simpa [h] using hi
    · have hbeq : ((mask / (2 ^ bit)) % 2 == 1) = false := by simp [h]
      simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
      exact ih _ hentry hrest

theorem glvFourEntry_point_fold (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator)))
    (h1 : curveValid (jacobianOfAffine (points.getD 1 generator)))
    (h2 : curveValid (jacobianOfAffine (points.getD 2 generator)))
    (h3 : curveValid (jacobianOfAffine (points.getD 3 generator)))
    (mask : Nat) :
    nativePoint (glvFourEntry points mask) =
      (List.range' 0 4).foldl (fun acc bit =>
        if (mask / (2 ^ bit)) % 2 == 1 then
          acc + nativePoint (jacobianOfAffine (points.getD bit generator))
        else acc) 0 := by
  unfold glvFourEntry
  rw [glvFold_point points mask (List.range' 0 4) jacobianZero curveValid_zero]
  · rw [nativePoint_zero]
  · intro bit hb
    have hcases : bit = 0 ∨ bit = 1 ∨ bit = 2 ∨ bit = 3 := by
      simpa [List.range'] using hb
    rcases hcases with rfl | rfl | rfl | rfl
    · exact h0
    · exact h1
    · exact h2
    · exact h3

theorem glvFourTable_valid (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator)))
    (h1 : curveValid (jacobianOfAffine (points.getD 1 generator)))
    (h2 : curveValid (jacobianOfAffine (points.getD 2 generator)))
    (h3 : curveValid (jacobianOfAffine (points.getD 3 generator)))
    (i : Nat) : curveValid ((glvFourTable points).getD i jacobianZero) := by
  by_cases hi : i < 16
  · rw [glvFourTable_getD points i hi]
    exact glvFourEntry_valid points h0 h1 h2 h3 i
  · have hisize : ¬i < (glvFourTable points).size := by
      rw [glvFourTable_size]
      exact hi
    simp [Array.getD_eq_getD_getElem?, hisize,
      curveValid_zero]

theorem glvFourTable_point (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator)))
    (h1 : curveValid (jacobianOfAffine (points.getD 1 generator)))
    (h2 : curveValid (jacobianOfAffine (points.getD 2 generator)))
    (h3 : curveValid (jacobianOfAffine (points.getD 3 generator)))
    (mask : Nat) (hmask : mask < 16) :
    nativePoint ((glvFourTable points).getD mask jacobianZero) =
      (mask % 2) • nativePoint (jacobianOfAffine (points.getD 0 generator)) +
      (mask / 2 % 2) • nativePoint (jacobianOfAffine (points.getD 1 generator)) +
      (mask / 4 % 2) • nativePoint (jacobianOfAffine (points.getD 2 generator)) +
      (mask / 8 % 2) • nativePoint (jacobianOfAffine (points.getD 3 generator)) := by
  rw [glvFourTable_getD points mask hmask,
    glvFourEntry_point_fold points h0 h1 h2 h3 mask]
  interval_cases mask <;> simp [List.range', List.foldl]


theorem fourLoop_curveValid (a b c d : Nat) (table : Array Jacobian)
    (hvalid : ∀ i : Nat, curveValid (table.getD i jacobianZero)) :
    curveValid (jacobianGlvFourLoop a b c d table) := by
  induction hsum : a + b + c + d using Nat.strong_induction_on
      generalizing a b c d with
  | ind k ih =>
    by_cases hz : a + b + c + d = 0
    · have ha : a = 0 := by omega
      have hb : b = 0 := by omega
      have hc : c = 0 := by omega
      have hd : d = 0 := by omega
      subst a; subst b; subst c; subst d
      simp [jacobianGlvFourLoop, curveValid_zero]
    · have hlt : a / 2 + b / 2 + c / 2 + d / 2 < k := by omega
      let high := jacobianGlvFourLoop (a / 2) (b / 2) (c / 2) (d / 2) table
      have hh : curveValid high :=
        ih _ hlt (a / 2) (b / 2) (c / 2) (d / 2) rfl
      let digit := a % 2 + 2 * (b % 2) + 4 * (c % 2) + 8 * (d % 2)
      by_cases hd : digit = 0
      · rw [jacobianGlvFourLoop, dite_eq_right hz]
        change curveValid (if digit == 0 then jacobianDouble high else
          jacobianAdd (jacobianDouble high) (table.getD digit jacobianZero))
        simpa [hd] using curveValid_double high hh
      · rw [jacobianGlvFourLoop, dite_eq_right hz]
        change curveValid (if digit == 0 then jacobianDouble high else
          jacobianAdd (jacobianDouble high) (table.getD digit jacobianZero))
        simpa [hd] using
          curveValid_add (jacobianDouble high)
            (table.getD digit jacobianZero)
            (curveValid_double high hh) (hvalid digit)


theorem nativePoint_fourLoop (a b c d : Nat) (table : Array Jacobian)
    (A B C D : (shortCurve (7 : ZMod p)).Point)
    (hvalid : ∀ i : Nat, curveValid (table.getD i jacobianZero))
    (hpoint : ∀ a b c d : Nat,
      nativePoint (table.getD
        (a % 2 + 2 * (b % 2) + 4 * (c % 2) + 8 * (d % 2)) jacobianZero) =
      (a % 2) • A + (b % 2) • B + (c % 2) • C + (d % 2) • D) :
    nativePoint (jacobianGlvFourLoop a b c d table) =
      a • A + b • B + c • C + d • D := by
  induction hsum : a + b + c + d using Nat.strong_induction_on
      generalizing a b c d with
  | ind k ih =>
    by_cases hz : a + b + c + d = 0
    · have ha : a = 0 := by omega
      have hb : b = 0 := by omega
      have hc : c = 0 := by omega
      have hd : d = 0 := by omega
      subst a; subst b; subst c; subst d
      simp [jacobianGlvFourLoop, nativePoint_zero]
    · have hlt : a / 2 + b / 2 + c / 2 + d / 2 < k := by omega
      let high := jacobianGlvFourLoop (a / 2) (b / 2) (c / 2) (d / 2) table
      have hh : curveValid high := fourLoop_curveValid _ _ _ _ table hvalid
      have hhigh : nativePoint high =
          (a / 2) • A + (b / 2) • B + (c / 2) • C + (d / 2) • D :=
        ih _ hlt (a / 2) (b / 2) (c / 2) (d / 2) rfl
      let digit := a % 2 + 2 * (b % 2) + 4 * (c % 2) + 8 * (d % 2)
      by_cases hd : digit = 0
      · have ha0 : a % 2 = 0 := by omega
        have hb0 : b % 2 = 0 := by omega
        have hc0 : c % 2 = 0 := by omega
        have hd0 : d % 2 = 0 := by omega
        rw [jacobianGlvFourLoop, dite_eq_right hz]
        change nativePoint (if digit == 0 then jacobianDouble high else
          jacobianAdd (jacobianDouble high) (table.getD digit jacobianZero)) = _
        simp only [hd, beq_self_eq_true, ↓reduceIte]
        rw [nativePoint_double high hh, hhigh]
        simpa [ha0, hb0, hc0, hd0] using
          (four_div2 a b c d A B C D).symm
      · rw [jacobianGlvFourLoop, dite_eq_right hz]
        change nativePoint (if digit == 0 then jacobianDouble high else
          jacobianAdd (jacobianDouble high) (table.getD digit jacobianZero)) = _
        have hbeq : (digit == 0) = false := by simp [hd]
        simp only [hbeq, Bool.false_eq_true, ↓reduceIte]
        rw [nativePoint_add _ _ (curveValid_double high hh) (hvalid digit),
          nativePoint_double high hh, hhigh, hpoint a b c d]
        exact (four_div2 a b c d A B C D).symm

theorem nativePoint_glvFourLoop (a b c d : Nat) (points : Array Point)
    (h0 : curveValid (jacobianOfAffine (points.getD 0 generator)))
    (h1 : curveValid (jacobianOfAffine (points.getD 1 generator)))
    (h2 : curveValid (jacobianOfAffine (points.getD 2 generator)))
    (h3 : curveValid (jacobianOfAffine (points.getD 3 generator))) :
    nativePoint (jacobianGlvFourLoop a b c d (glvFourTable points)) =
      a • nativePoint (jacobianOfAffine (points.getD 0 generator)) +
      b • nativePoint (jacobianOfAffine (points.getD 1 generator)) +
      c • nativePoint (jacobianOfAffine (points.getD 2 generator)) +
      d • nativePoint (jacobianOfAffine (points.getD 3 generator)) := by
  apply nativePoint_fourLoop a b c d (glvFourTable points)
    _ _ _ _ (glvFourTable_valid points h0 h1 h2 h3)
  intro x y z w
  let digit := x % 2 + 2 * (y % 2) + 4 * (z % 2) + 8 * (w % 2)
  have hlt : digit < 16 := by omega
  have h0bit : digit % 2 = x % 2 := by omega
  have h1bit : digit / 2 % 2 = y % 2 := by omega
  have h2bit : digit / 4 % 2 = z % 2 := by omega
  have h3bit : digit / 8 % 2 = w % 2 := by omega
  change nativePoint ((glvFourTable points).getD digit jacobianZero) = _
  rw [glvFourTable_point points h0 h1 h2 h3 digit hlt,
    h0bit, h1bit, h2bit, h3bit]

/-- A direct four-point interface avoids reducing array lookup proofs in
later verifier theorems. -/
theorem nativePoint_glvFourLoop4 (a b c d : Nat) (P0 P1 P2 P3 : Point)
    (h0 : curveValid (jacobianOfAffine P0))
    (h1 : curveValid (jacobianOfAffine P1))
    (h2 : curveValid (jacobianOfAffine P2))
    (h3 : curveValid (jacobianOfAffine P3)) :
    nativePoint (jacobianGlvFourLoop a b c d
      (glvFourTable #[P0, P1, P2, P3])) =
      a • nativePoint (jacobianOfAffine P0) +
      b • nativePoint (jacobianOfAffine P1) +
      c • nativePoint (jacobianOfAffine P2) +
      d • nativePoint (jacobianOfAffine P3) := by
  simpa using
    nativePoint_glvFourLoop a b c d #[P0, P1, P2, P3]
      (by simpa using h0) (by simpa using h1)
      (by simpa using h2) (by simpa using h3)

theorem glvFourLoop4_curveValid (a b c d : Nat) (P0 P1 P2 P3 : Point)
    (h0 : curveValid (jacobianOfAffine P0))
    (h1 : curveValid (jacobianOfAffine P1))
    (h2 : curveValid (jacobianOfAffine P2))
    (h3 : curveValid (jacobianOfAffine P3)) :
    curveValid (jacobianGlvFourLoop a b c d
      (glvFourTable #[P0, P1, P2, P3])) := by
  apply fourLoop_curveValid
  exact glvFourTable_valid _
    (by simpa using h0) (by simpa using h1)
    (by simpa using h2) (by simpa using h3)

end EcdsaRef.GLVLoop
