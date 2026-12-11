module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/cloud_evidence/cloud_evidence.qnt`
  (`SWB5-081`, `SWB5-088`, `SWB5-102`, `SWB5-104`, `SWB5-106`):
    - `inv_hardware_claim_has_observed_facts`
    - `inv_no_eligible_run_has_inconclusive_verdict`
    - `inv_invalid_credentials_block_unstarted_rows`
    - `inv_cloud_class_matches_observed_renderer`
    - `inv_terminal_matrix_keeps_all_cases`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "cloud_evidence.qnt" (main := cloud_evidence) (invariants := [
  inv_hardware_claim_has_observed_facts,
  inv_no_eligible_run_has_inconclusive_verdict,
  inv_invalid_credentials_block_unstarted_rows,
  inv_cloud_class_matches_observed_renderer,
  inv_terminal_matrix_keeps_all_cases,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.nativeSt.settled = true ∧ s.nativeSt.cls = 1 →
    s.nativeSt.adapterNonNull = true ∧
    s.nativeSt.fallbackFalse = true ∧
    s.nativeSt.vendorNonEmpty = true ∧
    s.nativeSt.archNonEmpty = true ∧
    s.nativeSt.wgslReadbackOk = true ∧
    s.nativeSt.graphicsCorroborated = true) ∧
  (s.hostSt.attemptFinished = true ∧ s.hostSt.eligibleNativeSession = false →
    s.hostSt.hardwareVerdict = 6 ∨ s.hostSt.hardwareVerdict = 7) ∧
  (s.credSt.faultActive = true →
    s.credSt.rowVerdict = 6 ∧
    s.credSt.rowBlocked = true ∧
    s.credSt.sessionRequests = 0 ∧
    s.credSt.launcherRetries = 0 ∧
    s.credSt.secretPrompts = 0) ∧
  (s.cloudSt.rowSettled = true → s.cloudSt.settledClass = s.cloudSt.observedRenderer) ∧
  (s.matrixSt.plannedRows = 2 ∧
   (s.matrixSt.complete = true →
     s.matrixSt.settledRows = s.matrixSt.plannedRows ∧
     s.matrixSt.row0Verdict ≠ 0 ∧
     s.matrixSt.row1Verdict ≠ 0 ∧
     (s.matrixSt.row0SessionStarted = true → s.matrixSt.row0TeardownRecorded = true) ∧
     (s.matrixSt.row1SessionStarted = true → s.matrixSt.row1TeardownRecorded = true)))

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨h1, h2, h3, h4, ⟨h5a, h5b⟩⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_hardware_claim_has_observed_facts_holds :
    holds% inv_hardware_claim_has_observed_facts := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨h1, _, _, _, _⟩
  dsimp [inv_hardware_claim_has_observed_facts, FieldRepresentation.get, getFrom]
  grind

theorem inv_no_eligible_run_has_inconclusive_verdict_holds :
    holds% inv_no_eligible_run_has_inconclusive_verdict := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, h2, _, _, _⟩
  dsimp [inv_no_eligible_run_has_inconclusive_verdict, FieldRepresentation.get, getFrom]
  grind

theorem inv_invalid_credentials_block_unstarted_rows_holds :
    holds% inv_invalid_credentials_block_unstarted_rows := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, h3, _, _⟩
  dsimp [inv_invalid_credentials_block_unstarted_rows, FieldRepresentation.get, getFrom]
  grind

theorem inv_cloud_class_matches_observed_renderer_holds :
    holds% inv_cloud_class_matches_observed_renderer := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, _, h4, _⟩
  dsimp [inv_cloud_class_matches_observed_renderer, FieldRepresentation.get, getFrom]
  grind

theorem inv_terminal_matrix_keeps_all_cases_holds :
    holds% inv_terminal_matrix_keeps_all_cases := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, _, _, ⟨_, h5b⟩⟩
  dsimp [inv_terminal_matrix_keeps_all_cases, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨⟨⟨inv_hardware_claim_has_observed_facts_holds th s hr,
    inv_no_eligible_run_has_inconclusive_verdict_holds th s hr⟩,
    inv_invalid_credentials_block_unstarted_rows_holds th s hr⟩,
    inv_cloud_class_matches_observed_renderer_holds th s hr⟩,
    inv_terminal_matrix_keeps_all_cases_holds th s hr⟩

end cloud_evidence
