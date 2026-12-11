module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/arena_ownership.qnt` (`arena_ownership`, SWB4-038):
    - `inv_immutable_while_leased` (explicit published byte snapshot equality)
    - `inv_generation_fenced`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "arena_ownership.qnt" (main := arena_ownership) (invariants := [
  inv_immutable_while_leased,
  inv_generation_fenced,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  ((st.s.leaseState = 2 ∧ st.s.readerHolding = true) →
    st.s.bufferPayload = st.s.publishedSnapshot) ∧
  (st.s.lastConsumedGen = -1 ∨ st.s.lastConsumedGen = st.s.arenaGen) ∧
  (st.s.leaseState = 2 → (st.s.leaseGen = st.s.arenaGen ∧ st.s.readerHolding = true))

private theorem inv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : Inv st := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : Inv st) (hs : Step th st st') : Inv st' := by
  rcases h with ⟨h1, h2, h3⟩
  cases hs <;> dsimp [Inv, defect] at * <;> grind

private theorem inv_reachable (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : Inv st :=
  reachable_induction
    (P := fun _ s => Inv s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

theorem inv_immutable_while_leased_holds : holds% inv_immutable_while_leased := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _, _⟩
  dsimp [inv_immutable_while_leased, FieldRepresentation.get, getFrom]
  grind

theorem inv_generation_fenced_holds : holds% inv_generation_fenced := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2, h3⟩
  dsimp [inv_generation_fenced, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_immutable_while_leased_holds th st hr, inv_generation_fenced_holds th st hr⟩

end arena_ownership
