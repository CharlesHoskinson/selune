module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/renderer_recovery.qnt` (`renderer_recovery`, SWB4-026):
    - `inv_snapshot_preserved`
    - `inv_generation_invalidated`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "renderer_recovery.qnt" (main := renderer_recovery) (invariants := [
  inv_snapshot_preserved,
  inv_generation_invalidated,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.snapshotRev = st.s.acceptedRev ∧
   st.s.snapshotClip = st.s.acceptedClip ∧
   st.s.snapshotFrame = st.s.acceptedFrame) ∧
  st.s.generation ≥ st.s.restoredCount ∧
  st.s.oldGenInvalidated = true

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨⟨h1a, h1b, h1c⟩, h2, h3⟩
  cases hs <;> dsimp [Inv, defect] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_snapshot_preserved_holds : holds% inv_snapshot_preserved := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨⟨h1a, h1b, h1c⟩, _, _⟩
  dsimp [inv_snapshot_preserved, FieldRepresentation.get, getFrom]
  grind

theorem inv_generation_invalidated_holds : holds% inv_generation_invalidated := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2, h3⟩
  dsimp [inv_generation_invalidated, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_snapshot_preserved_holds th st hr, inv_generation_invalidated_holds th st hr⟩

end renderer_recovery
