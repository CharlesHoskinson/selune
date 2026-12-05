import Lean

/-!
  Standalone Lean 4.35.0 Foundation Model-Scope Proofs & Axiom Audit for
  Selûne v0.4.0 Silverfire Closure (`spec/SilverfireClosureV040Proofs.lean`,
  `openspec/changes/selune-v040-silverfire-closure/`).

  Imports ONLY `Lean` core (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ZERO custom axioms,
  ZERO `native_decide`, ZERO `Lean.ofReduceBool`, ZERO `Lean.trustCompiler`).
  Every theorem depends ONLY on Lean's standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`).

  Scope & Honesty Boundary:
  - These theorems establish **model-scope** non-vacuity and premise-drop controls for
    `SFC-021` (permanent `NonUpgradableEvidence` preservation), `SFC-019` (signed 30-bit
    limb accumulator range), and `SFC-020`/`SFC-032` (zero non-invertibility on `secp256k1`
    field prime).
  - They do **NOT** promote any `status open` or `status blocked` implementation row in
    `openspec/changes/selune-v040-silverfire-closure/obligations.mars`.
-/

namespace SilverfireClosureV040Proofs

/-! ==========================================================================
    Section 1: `SFC-021` Permanent `NonUpgradableEvidence` Preservation
    ========================================================================== -/

/-- Admission model for closure claims against ledger rows: a closure claim is admitted
    only if the targeted row is non-permanent (`isPermanent = false`) or the claim does
    not target that row (`targetsRow = false`). -/
def closureAdmitted (isPermanent targetsRow : Bool) : Prop :=
  isPermanent = false ∨ targetsRow = false

/-- Model-scope `SFC-021` invariant: any closure or upgrade claim targeting a permanent
    `NonUpgradableEvidence` row (`isPermanent = true`, `targetsRow = true`) is rejected. -/
theorem mars_sfc_permanent_row_rejected (isPermanent targetsRow : Bool)
    (hPerm : isPermanent = true)
    (hTarget : targetsRow = true) :
    ¬ closureAdmitted isPermanent targetsRow := by
  intro hAcc
  rcases hAcc with hF | hNT
  · rw [hPerm] at hF; cases hF
  · rw [hTarget] at hNT; cases hNT

/-- Positive non-vacuity witness for `mars_sfc_permanent_row_rejected`. -/
theorem mars_sfc_permanent_row_rejected_witness :
    ∃ (isPermanent targetsRow : Bool),
      isPermanent = true ∧ targetsRow = true :=
  ⟨true, true, rfl, rfl⟩

/-- Premise-drop negative control (`is_permanent`): a non-permanent row (`isPermanent = false`)
    targeted by a closure claim is legitimately admitted. -/
theorem mars_sfc_permanent_row_drop_is_permanent :
    ∃ (isPermanent targetsRow : Bool),
      targetsRow = true ∧
      ¬ (isPermanent = true) ∧
      ¬ (¬ closureAdmitted isPermanent targetsRow) :=
  ⟨false, true, rfl, by decide, fun h => h (Or.inl rfl)⟩

/-- Premise-drop negative control (`targets_row`): a claim that does not target a permanent
    row (`targetsRow = false`) is legitimately admitted. -/
theorem mars_sfc_permanent_row_drop_targets_row :
    ∃ (isPermanent targetsRow : Bool),
      isPermanent = true ∧
      ¬ (targetsRow = true) ∧
      ¬ (¬ closureAdmitted isPermanent targetsRow) :=
  ⟨true, false, rfl, by decide, fun h => h (Or.inr rfl)⟩

/-! ==========================================================================
    Section 2: `SFC-019` Signed 30-Bit SafeGCD30 Limb Addition Range
    ========================================================================== -/

/-- Canonical signed 30-bit limb interval `[-2^29, 2^29 - 1]`. -/
def limb30InRange (v : Int) : Prop :=
  -(536870912 : Int) ≤ v ∧ v ≤ 536870911

/-- Sum-accumulator interval `[-2^30, 2^30 - 2]` strictly inside signed 32-bit `Int32`. -/
def accSumInRange (a : Int) : Prop :=
  -(1073741824 : Int) ≤ a ∧ a ≤ 1073741822

/-- Model-scope `SFC-019` invariant: adding two canonical signed 30-bit limbs stays strictly
    within `[-2^30, 2^30 - 2]` with zero signed 32-bit overflow. -/
theorem mars_sfc_limb30_sum_in_acc (x y : Int)
    (hx : limb30InRange x)
    (hy : limb30InRange y) :
    accSumInRange (x + y) := by
  rcases hx with ⟨hxLo, hxHi⟩
  rcases hy with ⟨hyLo, hyHi⟩
  exact ⟨Int.add_le_add hxLo hyLo, Int.add_le_add hxHi hyHi⟩

/-- Positive non-vacuity witness for `mars_sfc_limb30_sum_in_acc`. -/
theorem mars_sfc_limb30_sum_in_acc_witness :
    ∃ (x y : Int), limb30InRange x ∧ limb30InRange y :=
  ⟨536870911, -536870912, ⟨by decide, by decide⟩, ⟨by decide, by decide⟩⟩

/-- Premise-drop negative control (`x_in_range`): dropping the range bound on `x` yields an
    overflow witness (`x = 536870912`, `y = 536870911`, `x + y = 1073741823 > 1073741822`). -/
theorem mars_sfc_limb30_sum_drop_x_range :
    ∃ (x y : Int),
      limb30InRange y ∧
      ¬ limb30InRange x ∧
      ¬ accSumInRange (x + y) :=
  ⟨536870912, 536870911,
    ⟨by decide, by decide⟩,
    fun h => absurd h.2 (by decide),
    fun h => absurd h.2 (by decide)⟩

/-- Premise-drop negative control (`y_in_range`): dropping the range bound on `y` yields an
    overflow witness (`x = 536870911`, `y = 536870912`, `x + y = 1073741823 > 1073741822`). -/
theorem mars_sfc_limb30_sum_drop_y_range :
    ∃ (x y : Int),
      limb30InRange x ∧
      ¬ limb30InRange y ∧
      ¬ accSumInRange (x + y) :=
  ⟨536870911, 536870912,
    ⟨by decide, by decide⟩,
    fun h => absurd h.2 (by decide),
    fun h => absurd h.2 (by decide)⟩

/-! ==========================================================================
    Section 3: `SFC-020` / `SFC-032` SafeGCD30 Zero Non-Invertibility
    ========================================================================== -/

/-- Exact secp256k1 field prime `p = 2^256 - 2^32 - 977`. -/
def secp256k1Prime : Nat :=
  0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F

/-- Existence of a modular multiplicative inverse of `a` modulo `m`. -/
def hasModInverse (a m : Nat) : Prop :=
  ∃ x : Nat, (a * x) % m = 1

/-- Model-scope `SFC-032` invariant: zero has no multiplicative inverse modulo any `m`. -/
theorem mars_sfc_zero_no_mod_inv (a m : Nat)
    (hZero : a = 0) :
    ¬ hasModInverse a m := by
  rintro ⟨x, hx⟩
  rw [hZero, Nat.zero_mul, Nat.zero_mod] at hx
  cases hx

/-- Positive non-vacuity witness on the real `secp256k1` field prime (`a = 0`). -/
theorem mars_sfc_zero_no_mod_inv_witness :
    ∃ (a _m : Nat), a = 0 :=
  ⟨0, secp256k1Prime, rfl⟩

/-- Premise-drop negative control (`a_is_zero`): for nonzero `a = 1` modulo `secp256k1Prime`,
    the modular inverse `x = 1` exists, falsifying universal non-invertibility. -/
theorem mars_sfc_zero_no_mod_inv_drop_zero :
    ∃ (a m : Nat),
      ¬ (a = 0) ∧
      ¬ (¬ hasModInverse a m) := by
  refine ⟨1, secp256k1Prime, by decide, ?_⟩
  intro hNoInv
  apply hNoInv
  refine ⟨1, ?_⟩
  decide

/-! ==========================================================================
    Section 4: Kernel Axiom Audit (Zero `sorry`, Zero `ofReduceBool`, Zero `trustCompiler`)
    ========================================================================== -/

#print axioms mars_sfc_permanent_row_rejected
#print axioms mars_sfc_permanent_row_rejected_witness
#print axioms mars_sfc_permanent_row_drop_is_permanent
#print axioms mars_sfc_permanent_row_drop_targets_row
#print axioms mars_sfc_limb30_sum_in_acc
#print axioms mars_sfc_limb30_sum_in_acc_witness
#print axioms mars_sfc_limb30_sum_drop_x_range
#print axioms mars_sfc_limb30_sum_drop_y_range
#print axioms mars_sfc_zero_no_mod_inv
#print axioms mars_sfc_zero_no_mod_inv_witness
#print axioms mars_sfc_zero_no_mod_inv_drop_zero

end SilverfireClosureV040Proofs
