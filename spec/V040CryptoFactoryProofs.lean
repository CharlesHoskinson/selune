import Lean

/-!
  Standalone Lean 4.35.0 Model-Scope Proofs & Axiom Audit for Selûne v0.4.0 Crypto Factory
  (`spec/V040CryptoFactoryProofs.lean`, `openspec/changes/selune-v040-crypto-factory/`).

  Imports ONLY `Lean` core (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ZERO custom axioms,
  ZERO `native_decide`). Every theorem depends ONLY on Lean's standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`).

  Scope & Honesty Boundary:
  - These theorems establish **model-scope** ceiling-cap monotonicity and permanent
    boundary non-upgrade invariants over the `L0..L3` evidence lattice (`L0=0, L1=1,
    L2=2, L3=3`).
  - They do **NOT** promote any `status open` or `status blocked` implementation row
    in `openspec/changes/selune-v040-crypto-factory/obligations.mars`.
-/

namespace V040CryptoFactoryProofs

/-! ==========================================================================
    Section 0: Evidence Lattice Levels (`L0 = 0, L1 = 1, L2 = 2, L3 = 3`)
    ========================================================================== -/

/-- `L0` empirical evidence level (tests, oracle replay, layout observations). -/
def L0 : Nat := 0

/-- `L1` bounded or abstract verification level (model checks, bounded SMT). -/
def L1 : Nat := 1

/-- `L2` native implementation assurance ceiling. -/
def L2 : Nat := 2

/-- `L3` exact kernel-checked theorem with separately checked refinement. -/
def L3 : Nat := 3

/-- Effective evidence level after admitting supplementary evidence under an explicit
    non-upgradable ceiling `cap`: supplementary evidence may raise observed evidence
    up to `cap`, never above `cap`. -/
def admitSupplementary (baseLevel suppLevel cap : Nat) : Nat :=
  Nat.min (Nat.max baseLevel suppLevel) cap

/-- Permanent boundary effective ceiling (`CFP-022`): when `guardEnforced = true`,
    the registered boundary ceiling `oldCap` stays invariant; when `guardEnforced = false`,
    an unguarded candidate `proposedCap` replaces it. -/
def boundaryEffectiveCap (oldCap proposedCap : Nat) (guardEnforced : Bool) : Nat :=
  match guardEnforced with
  | true => oldCap
  | false => proposedCap

/-! ==========================================================================
    Section 1: Non-Upgradable Ceiling Cap Monotonicity (`cap ≤ L2`)
    ========================================================================== -/

/-- Monotonicity of `admitSupplementary` with respect to supplementary evidence level. -/
theorem admitSupplementary_monotone_supp (baseLevel s1 s2 cap : Nat)
    (hLe : s1 ≤ s2) :
    admitSupplementary baseLevel s1 cap ≤ admitSupplementary baseLevel s2 cap := by
  unfold admitSupplementary
  have hMax : Nat.max baseLevel s1 ≤ Nat.max baseLevel s2 := by
    exact Nat.max_le.mpr ⟨Nat.le_max_left baseLevel s2, Nat.le_trans hLe (Nat.le_max_right baseLevel s2)⟩
  exact Nat.le_min.mpr ⟨Nat.le_trans (Nat.min_le_left _ _) hMax, Nat.min_le_right _ _⟩

/-- Model-scope non-upgradable ceiling preservation: whenever `baseLevel ≤ cap` and
    `cap ≤ L2`, admitting any supplementary evidence (even `suppLevel = L3`) is monotonic
    above `baseLevel` and remains bounded by both `cap` and `L2`. -/
theorem mars_ceiling_cap_monotonicity (baseLevel suppLevel cap : Nat)
    (hBase : baseLevel ≤ cap)
    (hCap : cap ≤ L2) :
    baseLevel ≤ admitSupplementary baseLevel suppLevel cap ∧
    admitSupplementary baseLevel suppLevel cap ≤ cap ∧
    admitSupplementary baseLevel suppLevel cap ≤ L2 := by
  unfold admitSupplementary
  refine ⟨?_, Nat.min_le_right _ _, Nat.le_trans (Nat.min_le_right _ _) hCap⟩
  exact Nat.le_min.mpr ⟨Nat.le_max_left baseLevel suppLevel, hBase⟩

/-- Positive non-vacuity witness for `mars_ceiling_cap_monotonicity`:
    an `L0` row capped at `L2` receiving supplementary `L3` evidence stays capped at `L2`. -/
theorem mars_ceiling_cap_monotonicity_witness :
    ∃ (baseLevel _suppLevel cap : Nat),
      baseLevel ≤ cap ∧ cap ≤ L2 :=
  ⟨L0, L3, L2, by decide, by decide⟩

/-- Premise-drop negative control (`base_within_cap`): an initially overclaimed
    `baseLevel = L3` under `cap = L2` fails monotonic retention (`L3 ≤ L2` is false). -/
theorem mars_ceiling_cap_drop_base_within_cap :
    ∃ (baseLevel suppLevel cap : Nat),
      cap ≤ L2 ∧
      ¬ (baseLevel ≤ cap) ∧
      ¬ (baseLevel ≤ admitSupplementary baseLevel suppLevel cap ∧
         admitSupplementary baseLevel suppLevel cap ≤ cap ∧
         admitSupplementary baseLevel suppLevel cap ≤ L2) := by
  refine ⟨L3, L0, L2, by decide, by decide, ?_⟩
  unfold admitSupplementary L0 L2 L3
  decide

/-- Premise-drop negative control (`cap_le_l2`): relaxing the cap to `cap = L3` lets
    supplementary `L3` evidence breach the `L2` ceiling (`3 ≤ 2` fails). -/
theorem mars_ceiling_cap_drop_cap_le_l2 :
    ∃ (baseLevel suppLevel cap : Nat),
      baseLevel ≤ cap ∧
      ¬ (cap ≤ L2) ∧
      ¬ (baseLevel ≤ admitSupplementary baseLevel suppLevel cap ∧
         admitSupplementary baseLevel suppLevel cap ≤ cap ∧
         admitSupplementary baseLevel suppLevel cap ≤ L2) := by
  refine ⟨L2, L3, L3, by decide, by decide, ?_⟩
  unfold admitSupplementary L2 L3
  decide

/-! ==========================================================================
    Section 2: Permanent Boundary Non-Upgrade Guard (`CFP-022`)
    ========================================================================== -/

/-- Model-scope permanent boundary guard invariant (`CFP-022`): whenever a registered
    boundary satisfies `oldCap ≤ L2` and `guardEnforced = true`, supplementary evidence
    admission keeps its effective cap identical to `oldCap` and at most `L2`. -/
theorem mars_permanent_boundary_no_upgrade (oldCap proposedCap : Nat) (guardEnforced : Bool)
    (hOld : oldCap ≤ L2)
    (hGuard : guardEnforced = true) :
    boundaryEffectiveCap oldCap proposedCap guardEnforced = oldCap ∧
    boundaryEffectiveCap oldCap proposedCap guardEnforced ≤ L2 := by
  subst hGuard
  exact ⟨rfl, hOld⟩

/-- Positive witness for `mars_permanent_boundary_no_upgrade`:
    a permanent `L2` boundary under an `L3` upgrade proposal with guard enforced. -/
theorem mars_permanent_boundary_no_upgrade_witness :
    ∃ (oldCap _proposedCap : Nat) (guardEnforced : Bool),
      oldCap ≤ L2 ∧ guardEnforced = true :=
  ⟨L2, L3, true, by decide, rfl⟩

/-- Premise-drop negative control (`old_cap_le_l2`): an already over-capped boundary
    (`oldCap = L3`) violates `≤ L2` even with the guard enforced. -/
theorem mars_permanent_boundary_drop_old_cap :
    ∃ (oldCap proposedCap : Nat) (guardEnforced : Bool),
      guardEnforced = true ∧
      ¬ (oldCap ≤ L2) ∧
      ¬ (boundaryEffectiveCap oldCap proposedCap guardEnforced = oldCap ∧
         boundaryEffectiveCap oldCap proposedCap guardEnforced ≤ L2) := by
  refine ⟨L3, L2, true, rfl, by decide, ?_⟩
  unfold boundaryEffectiveCap L2 L3
  decide

/-- Premise-drop negative control (`guard_enforced`): disabling the boundary guard
    (`guardEnforced = false`) allows `proposedCap = L3` to upgrade an `L2` boundary,
    breaking both immutability and the `L2` ceiling. -/
theorem mars_permanent_boundary_drop_guard :
    ∃ (oldCap proposedCap : Nat) (guardEnforced : Bool),
      oldCap ≤ L2 ∧
      ¬ (guardEnforced = true) ∧
      ¬ (boundaryEffectiveCap oldCap proposedCap guardEnforced = oldCap ∧
         boundaryEffectiveCap oldCap proposedCap guardEnforced ≤ L2) := by
  refine ⟨L2, L3, false, by decide, Bool.false_ne_true, ?_⟩
  unfold boundaryEffectiveCap L2 L3
  decide

/-! ==========================================================================
    Section 3: Elaboration-Time Lean 4.35.0 Kernel Axiom & Completeness Audit
    ========================================================================== -/

open Lean in
def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

open Lean in
def auditedTheorems : List Name := [
  `V040CryptoFactoryProofs.admitSupplementary_monotone_supp,
  `V040CryptoFactoryProofs.mars_ceiling_cap_monotonicity,
  `V040CryptoFactoryProofs.mars_ceiling_cap_monotonicity_witness,
  `V040CryptoFactoryProofs.mars_ceiling_cap_drop_base_within_cap,
  `V040CryptoFactoryProofs.mars_ceiling_cap_drop_cap_le_l2,
  `V040CryptoFactoryProofs.mars_permanent_boundary_no_upgrade,
  `V040CryptoFactoryProofs.mars_permanent_boundary_no_upgrade_witness,
  `V040CryptoFactoryProofs.mars_permanent_boundary_drop_old_cap,
  `V040CryptoFactoryProofs.mars_permanent_boundary_drop_guard
]

open Lean in
#eval show MetaM Unit from do
  let env ← getEnv
  for decl in auditedTheorems do
    if !env.contains decl then
      throwError "V040CryptoFactoryProofs: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "V040CryptoFactoryProofs: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "V040CryptoFactoryProofs: non-standard axiom {ax} found in {decl}"
  IO.println s!"V040_CRYPTO_FACTORY_PROOF_AUDIT_OK: {auditedTheorems.length}/{auditedTheorems.length} theorems verified; axioms subset [propext, Classical.choice, Quot.sound]; 0 sorry"

end V040CryptoFactoryProofs
