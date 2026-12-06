module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/review_identity.qnt` (`review_identity`, SWB4-123):
    - `inv_scene_identity_match` (scene rev + artifact id)
    - `inv_clip_identity_match` (clip id + clock key + criteria version)
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "review_identity.qnt" (main := review_identity) (invariants := [
  inv_scene_identity_match,
  inv_clip_identity_match,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.attachedCount = 0 ∨
    (st.s.attachedSceneRev = st.s.curSceneRev ∧ st.s.attachedArtifactId = st.s.curArtifactId)) ∧
  (st.s.attachedCount = 0 ∨
    (st.s.attachedClipId = st.s.curClipId ∧
     st.s.attachedClockKey = st.s.curClockKey ∧
     st.s.attachedCriteriaVer = st.s.curCriteriaVer))

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2⟩
  cases hs <;> dsimp [Inv, defect] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_scene_identity_match_holds : holds% inv_scene_identity_match := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _⟩
  dsimp [inv_scene_identity_match, FieldRepresentation.get, getFrom]
  grind

theorem inv_clip_identity_match_holds : holds% inv_clip_identity_match := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2⟩
  dsimp [inv_clip_identity_match, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_scene_identity_match_holds th st hr, inv_clip_identity_match_holds th st hr⟩

end review_identity
