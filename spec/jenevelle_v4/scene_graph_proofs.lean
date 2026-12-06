module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/scene_graph.qnt` (`scene_graph`, SWB4-001):
    - `inv_acyclic`
    - `inv_known_parents`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "scene_graph.qnt" (main := scene_graph) (invariants := [
  inv_acyclic,
  inv_known_parents,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  st.s.p0 = -1 ∧ st.s.p1 = 0 ∧ (st.s.p2 = 0 ∨ st.s.p2 = 1)

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  omega

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨hp0, hp1, hp2⟩
  cases hs <;>
    dsimp [Inv, defect, graphAcyclic, nodeAcyclic, parentOf, graphKnownParents, isKnownParent] at * <;>
    grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_acyclic_holds : holds% inv_acyclic := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨hp0, hp1, hp2⟩
  rcases hp2 with hp2 | hp2 <;>
    simp [inv_acyclic, graphAcyclic, nodeAcyclic, parentOf, FieldRepresentation.get, getFrom,
      hp0, hp1, hp2]

theorem inv_known_parents_holds : holds% inv_known_parents := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨hp0, hp1, hp2⟩
  rcases hp2 with hp2 | hp2 <;>
    simp [inv_known_parents, graphKnownParents, isKnownParent, FieldRepresentation.get, getFrom,
      hp0, hp1, hp2]

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_acyclic_holds th st hr, inv_known_parents_holds th st hr⟩

end scene_graph
