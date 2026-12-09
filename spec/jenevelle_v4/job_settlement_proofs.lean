module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/job_settlement.qnt` (`job_settlement`, SWB4-204/SWB4-206):
    - `inv_no_cancelled_settlement`
    - `inv_no_superseded_settlement`
    - `inv_single_terminal_result`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "job_settlement.qnt" (main := job_settlement) (invariants := [
  inv_no_cancelled_settlement,
  inv_no_superseded_settlement,
  inv_single_terminal_result,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  (st.s.settled = false ∨ st.s.settledEpoch = st.s.cancelEpoch) ∧
  (st.s.settled = false ∨ st.s.settledAttempt = st.s.curAttempt) ∧
  st.s.doubleSettled = false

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

theorem inv_no_cancelled_settlement_holds : holds% inv_no_cancelled_settlement := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, _, _⟩
  dsimp [inv_no_cancelled_settlement, FieldRepresentation.get, getFrom]
  grind

theorem inv_no_superseded_settlement_holds : holds% inv_no_superseded_settlement := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, h2, _⟩
  dsimp [inv_no_superseded_settlement, FieldRepresentation.get, getFrom]
  grind

theorem inv_single_terminal_result_holds : holds% inv_single_terminal_result := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, _, h3⟩
  dsimp [inv_single_terminal_result, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨⟨inv_no_cancelled_settlement_holds th st hr, inv_no_superseded_settlement_holds th st hr⟩,
    inv_single_terminal_result_holds th st hr⟩

end job_settlement
