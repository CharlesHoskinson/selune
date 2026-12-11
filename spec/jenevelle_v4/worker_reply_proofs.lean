module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/worker_reply.qnt` (`worker_reply`, SWB4-024):
    - `inv_valid_generation`
    - `inv_not_cancelled`
    - `inv_queue_bounded`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "worker_reply.qnt" (main := worker_reply) (invariants := [
  inv_valid_generation,
  inv_not_cancelled,
  inv_queue_bounded,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.publishedGen = -1 ∨ (st.s.publishedGen = st.s.gen ∧ st.s.publishedSceneRev = st.s.sceneRev)) ∧
  st.s.publishedCancelled = false ∧
  (0 ≤ st.s.outstanding ∧ st.s.outstanding ≤ QUEUE_CAP)

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv, QUEUE_CAP]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2, ⟨h3a, h3b⟩⟩
  cases hs <;> dsimp [Inv, defect, QUEUE_CAP] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_valid_generation_holds : holds% inv_valid_generation := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _, _⟩
  dsimp [inv_valid_generation, FieldRepresentation.get, getFrom]
  grind

theorem inv_not_cancelled_holds : holds% inv_not_cancelled := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2, _⟩
  dsimp [inv_not_cancelled, FieldRepresentation.get, getFrom]
  grind

theorem inv_queue_bounded_holds : holds% inv_queue_bounded := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, _, ⟨h3a, h3b⟩⟩
  dsimp [inv_queue_bounded, QUEUE_CAP, FieldRepresentation.get, getFrom] at *
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨⟨inv_valid_generation_holds th st hr, inv_not_cancelled_holds th st hr⟩,
    inv_queue_bounded_holds th st hr⟩

end worker_reply
