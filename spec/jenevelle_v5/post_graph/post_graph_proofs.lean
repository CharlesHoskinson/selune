module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of all safety invariants of
  `spec/jenevelle_v5/post_graph/post_graph.qnt`
  (`SWB5-061`, `SWB5-062`, `SWB5-063`, `SWB5-072`):
    - `inv_selected_profile_is_supported`
    - `inv_post_reads_final_resolve`
    - `inv_graph_refuses_invalid_edges`
    - `inv_targets_share_generation`
    - `inv_all`

  Zero `sorry`, zero custom axioms — standard Lean axioms only.
-/

quint_module "post_graph.qnt" (main := post_graph) (invariants := [
  inv_selected_profile_is_supported,
  inv_post_reads_final_resolve,
  inv_graph_refuses_invalid_edges,
  inv_targets_share_generation,
  inv_all
])

#gen_steps

private def Inv (s : State FieldAbstractType) : Prop :=
  (s.selectedProfile = 1 →
    s.capRenderable = true ∧ s.capFilterable = true ∧
    s.capResolvable = true ∧ s.capFboComplete = true) ∧
  (s.msaaEnabled = true ∧ s.postReadTarget > 0 →
    s.postReadTarget = 2 ∧ s.finalResolved = true ∧
    s.foregroundKeptMsaaDepth = true ∧ s.ssaoSingleSampleReplayed = true) ∧
  (s.activeGraphAcyclic = true ∧
   s.activeGraphReadsResolved = true ∧
   s.activeGraphHasFeedback = false) ∧
  (s.activeTargetComplete = true ∧
   s.activeTargetSizeGen = s.curSizeGen ∧
   s.activeTargetDevGen = s.curDevGen)

private theorem inv_init {th : Theory} {s : State FieldAbstractType}
    (h : Initial th s) : Inv s := by
  cases h
  dsimp [Inv]
  grind

private theorem inv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : Inv s) (hs : Step th s s') : Inv s' := by
  rcases h with ⟨h1, h2, ⟨h3a, h3b, h3c⟩, ⟨h4a, h4b, h4c⟩⟩
  cases hs <;> dsimp [Inv] at * <;> grind

private theorem inv_reachable (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) : Inv s :=
  reachable_induction
    (P := fun _ t ↦ Inv t)
    (fun _ _ _ hi ↦ inv_init hi)
    (fun _ _ _ _ hP hst ↦ inv_step hP hst) th s hr

theorem inv_selected_profile_is_supported_holds :
    holds% inv_selected_profile_is_supported := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨h1, _, _, _⟩
  dsimp [inv_selected_profile_is_supported, FieldRepresentation.get, getFrom]
  grind

theorem inv_post_reads_final_resolve_holds :
    holds% inv_post_reads_final_resolve := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, h2, _, _⟩
  dsimp [inv_post_reads_final_resolve, FieldRepresentation.get, getFrom]
  grind

theorem inv_graph_refuses_invalid_edges_holds :
    holds% inv_graph_refuses_invalid_edges := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, ⟨h3a, h3b, h3c⟩, _⟩
  dsimp [inv_graph_refuses_invalid_edges, FieldRepresentation.get, getFrom]
  grind

theorem inv_targets_share_generation_holds :
    holds% inv_targets_share_generation := by
  intro th s hr
  rcases inv_reachable th s hr with ⟨_, _, _, ⟨h4a, h4b, h4c⟩⟩
  dsimp [inv_targets_share_generation, FieldRepresentation.get, getFrom]
  grind

theorem inv_all_holds : holds% inv_all := by
  intro th s hr
  exact ⟨⟨⟨inv_selected_profile_is_supported_holds th s hr,
    inv_post_reads_final_resolve_holds th s hr⟩,
    inv_graph_refuses_invalid_edges_holds th s hr⟩,
    inv_targets_share_generation_holds th s hr⟩

end post_graph
