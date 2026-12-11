module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL safety invariants of
  `spec/jenevelle_v4/hot_reload.qnt` (`hot_reload`, SWB4-243):
    - `inv_no_stale_ticket_replace`
    - `inv_active_digest_verified`
    - `inv_all`

  Zero `sorry`, zero SMT trust — audited on Lean's standard axioms alone.
-/

quint_module "hot_reload.qnt" (main := hot_reload) (invariants := [
  inv_no_stale_ticket_replace,
  inv_active_digest_verified,
  inv_all
])

#gen_steps

private def Inv (st : State FieldAbstractType) : Prop :=
  st.s.staleReplaced = false ∧
  st.s.activeTicket ≤ st.s.currentTicket ∧
  st.s.activeVerified = true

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

theorem inv_no_stale_ticket_replace_holds : holds% inv_no_stale_ticket_replace := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨h1, h2, _⟩
  dsimp [inv_no_stale_ticket_replace, FieldRepresentation.get, getFrom]
  grind

theorem inv_active_digest_verified_holds : holds% inv_active_digest_verified := by
  intro th st hr
  rcases inv_reachable th st hr with ⟨_, _, h3⟩
  dsimp [inv_active_digest_verified, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨inv_no_stale_ticket_replace_holds th st hr, inv_active_digest_verified_holds th st hr⟩

end hot_reload
