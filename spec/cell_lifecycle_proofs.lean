module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proof of ALL 10 Iteration-2 cell-lifecycle
  safety invariants plus their conjunction `invAllSafety` for `spec/cell_lifecycle.qnt`
  (`cell_lifecycle_param`), quantified over EVERY value of the 5 constants
  (`MAX_CLOCK`, `CELLS`, `UNMANAGED_WT`, `LEASE_TTL`, `SALVAGE_TTL`).

  Zero `sorry`, zero SMT trust — audited on Lean's 3 standard axioms alone
  (`[propext, Classical.choice, Quot.sound]`) via:

      quint verify cell_lifecycle.qnt --backend veil --main cell_lifecycle_param \
        --proofs cell_lifecycle_proofs.lean \
        --invariants invNeverDeleteLiveLease invNoDeleteBeforeSeal invProcsDeadOnceSealed \
          invReclaimedClean invUnmanagedUntouched invSubmittedNeverLost \
          invMonotonicMainCas invSubmittedHasCommit invExclusiveValSlot \
          invFencedExcludesLiveLease invAllSafety
-/

quint_module "cell_lifecycle.qnt" (main := cell_lifecycle_param) (invariants := [
  invNeverDeleteLiveLease,
  invNoDeleteBeforeSeal,
  invProcsDeadOnceSealed,
  invReclaimedClean,
  invUnmanagedUntouched,
  invSubmittedNeverLost,
  invMonotonicMainCas,
  invSubmittedHasCommit,
  invExclusiveValSlot,
  invFencedExcludesLiveLease,
  invAllSafety
])

#gen_steps

/-- Pointwise per-cell invariant (quantifier-free, map-free for millisecond kernel checks). -/
structure CellOk (clock : Int) (r : CellRec) (w : HostWt) : Prop where
  unusedClean : r.state = .Unused →
    (r.collectorClaimed = false ∧ r.gitLanded = false ∧ r.landed = false ∧
     r.prepHead = 0 ∧ r.validatedTree = 0 ∧ r.inQueue = false)
  fenceNonNeg : r.collectorFence ≥ 0
  neverDeleteLive : ((r.state = .Created ∨ r.state = .Running) ∧
      r.collectorClaimed = false ∧ clock < r.leaseExpires) →
    (w.exists = true ∧ w.metaExists = true ∧ w.locked = true ∧ w.quarantined = false)
  noDeleteBeforeSeal : (r.state = .Created ∨ r.state = .Running ∨
      r.state = .Submitted ∨ r.state = .Abandoned) →
    (w.metaExists = true ∧ w.quarantined = false)
  procsDeadOnceSealed : (r.state = .Sealed ∨ r.state = .Reclaimed) →
    (r.collectorClaimed = true ∧ r.procObs = .ObsConfirmedDead ∧ r.procsAlive = false)
  reclaimedClean : r.state = .Reclaimed →
    (r.procsAlive = false ∧ w.exists = false ∧ w.metaExists = false ∧
     w.locked = false ∧ w.quarantined = false)
  submittedHasCommit : (r.state = .Submitted ∨ r.gitLanded = true ∨ r.landed = true) →
    r.committedOid > 0
  fencedExcludesLiveLease : r.collectorClaimed = true →
    (r.state ≠ .Created ∧ r.state ≠ .Running ∧ r.collectorFence ≥ 1)

private theorem cellOk_mono_clock {t t' : Int} {r : CellRec} {w : HostWt}
    (ht : t ≤ t') (h : CellOk t r w) : CellOk t' r w := by
  rcases h with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
  exact ⟨h1, h2, fun ⟨hs, hc, hlt⟩ => h3 ⟨hs, hc, by omega⟩, h4, h5, h6, h7, h8⟩

/-- Global inductive invariant packaging all 10 safety invariants + structural strengthening. -/
structure CellInv
    (MAX_CLOCK : Int)
    (CELLS : Std.ExtTreeSet Int compare)
    (UNMANAGED_WT LEASE_TTL SALVAGE_TTL : Int)
    (s : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)) : Prop where
  cellsDomain : ∀ c, c ∈ s.cells ↔ c ∈ CELLS
  hostWtsDomain : ∀ w, w ∈ s.hostWts ↔ w ∈ CELLS ∨ w = UNMANAGED_WT
  submittedInCells : ∀ c ∈ s.submittedWorkIds, c ∈ CELLS
  submittedOk : ∀ c ∈ s.submittedWorkIds,
    (Quint.Map.get s.cells c).state ≠ .Unused ∧
    ((Quint.Map.get s.cells c).candidateRefSet = true ∨
     (Quint.Map.get s.cells c).gitLanded = true ∨
     (Quint.Map.get s.cells c).landed = true ∨
     (Quint.Map.get s.cells c).conflictReturned = true)
  cellOk : ∀ c ∈ CELLS, CellOk s.clock (Quint.Map.get s.cells c) (Quint.Map.get s.hostWts c)
  unmanagedUntouched : UNMANAGED_WT ∉ CELLS →
    ((Quint.Map.get s.hostWts UNMANAGED_WT).exists = true ∧
     (Quint.Map.get s.hostWts UNMANAGED_WT).metaExists = true ∧
     (Quint.Map.get s.hostWts UNMANAGED_WT).hasMarker = false ∧
     (Quint.Map.get s.hostWts UNMANAGED_WT).quarantined = false)
  monotonicMainCas : s.mainRev = (s.mainHistory.length : Int) ∧ s.mainRev ≥ 1
  exclusiveValSlot :
    s.valSlotHolder = 0 ∨
    (s.valSlotHolder ∈ CELLS ∧
     (Quint.Map.get s.cells s.valSlotHolder).prepHead > 0 ∧
     (Quint.Map.get s.cells s.valSlotHolder).validatedTree = 0)

private theorem cellInv_of_cells_put
    {MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {s s' : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)}
    (h : CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s)
    {x : Int} (hx : x ∈ CELLS) {r' : CellRec}
    (hcells : s'.cells = Quint.Map.put s.cells x r')
    (hwts : s'.hostWts = s.hostWts)
    (hclk : s'.clock = s.clock)
    (hmr : s'.mainRev = s.mainRev)
    (hmh : s'.mainHistory = s.mainHistory)
    (hvs : s'.valSlotHolder = s.valSlotHolder)
    (hsw : s'.submittedWorkIds = s.submittedWorkIds)
    (hok : CellOk s.clock r' (Quint.Map.get s.hostWts x))
    (hsub : x ∈ s.submittedWorkIds →
      r'.state ≠ .Unused ∧ (r'.candidateRefSet = true ∨ r'.gitLanded = true ∨ r'.landed = true ∨ r'.conflictReturned = true))
    (hval : s.valSlotHolder = x →
      (Quint.Map.get s.cells x).prepHead > 0 →
      (Quint.Map.get s.cells x).validatedTree = 0 →
      r'.prepHead > 0 ∧ r'.validatedTree = 0) :
    CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s' := by
  constructor
  · intro c; rw [hcells, Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
  · rw [hwts]; exact h.hostWtsDomain
  · rw [hsw]; exact h.submittedInCells
  · intro c hc; rw [hsw] at hc; rw [hcells]; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · subst hxc; exact hsub hc
    · exact h.submittedOk c hc
  · intro c hc; rw [hclk, hcells, hwts]; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · subst hxc; exact hok
    · exact h.cellOk c hc
  · rw [hwts]; exact h.unmanagedUntouched
  · rw [hmr, hmh]; exact h.monotonicMainCas
  · rw [hvs, hcells]
    rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
    · exact Or.inl hv0
    · right; by_cases hxv : x = s.valSlotHolder <;> simp only [Quint.Map.get_put, hxv, ↓reduceIte]
      · have hp' : (Quint.Map.get s.cells x).prepHead > 0 := hxv ▸ hvp
        have hv' : (Quint.Map.get s.cells x).validatedTree = 0 := hxv ▸ hvv
        exact ⟨hvc, (hval hxv.symm hp' hv').1, (hval hxv.symm hp' hv').2⟩
      · exact ⟨hvc, hvp, hvv⟩

private theorem cellInv_of_both_put
    {MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {s s' : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)}
    (h : CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s)
    {x : Int} (hx : x ∈ CELLS) {r' : CellRec} {w' : HostWt}
    (hcells : s'.cells = Quint.Map.put s.cells x r')
    (hwts : s'.hostWts = Quint.Map.put s.hostWts x w')
    (hclk : s'.clock = s.clock)
    (hmr : s'.mainRev = s.mainRev)
    (hmh : s'.mainHistory = s.mainHistory)
    (hvs : s'.valSlotHolder = s.valSlotHolder)
    (hsw : s'.submittedWorkIds = s.submittedWorkIds)
    (hok : CellOk s.clock r' w')
    (hsub : x ∈ s.submittedWorkIds →
      r'.state ≠ .Unused ∧ (r'.candidateRefSet = true ∨ r'.gitLanded = true ∨ r'.landed = true ∨ r'.conflictReturned = true))
    (hval : s.valSlotHolder = x →
      (Quint.Map.get s.cells x).prepHead > 0 →
      (Quint.Map.get s.cells x).validatedTree = 0 →
      r'.prepHead > 0 ∧ r'.validatedTree = 0) :
    CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s' := by
  constructor
  · intro c; rw [hcells, Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
  · intro w; rw [hwts, Quint.Map.mem_put, h.hostWtsDomain]; exact ⟨fun | Or.inl heq => Or.inl (heq ▸ hx) | Or.inr hm => hm, Or.inr⟩
  · rw [hsw]; exact h.submittedInCells
  · intro c hc; rw [hsw] at hc; rw [hcells]; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · subst hxc; exact hsub hc
    · exact h.submittedOk c hc
  · intro c hc; rw [hclk, hcells, hwts]; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · exact hok
    · exact h.cellOk c hc
  · intro hnu; rw [hwts]
    have hne : x ≠ UNMANAGED_WT := fun heq => hnu (heq ▸ hx)
    simp only [Quint.Map.get_put, hne, ↓reduceIte]
    exact h.unmanagedUntouched hnu
  · rw [hmr, hmh]; exact h.monotonicMainCas
  · rw [hvs, hcells]
    rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
    · exact Or.inl hv0
    · right; by_cases hxv : x = s.valSlotHolder <;> simp only [Quint.Map.get_put, hxv, ↓reduceIte]
      · have hp' : (Quint.Map.get s.cells x).prepHead > 0 := hxv ▸ hvp
        have hv' : (Quint.Map.get s.cells x).validatedTree = 0 := hxv ▸ hvv
        exact ⟨hvc, (hval hxv.symm hp' hv').1, (hval hxv.symm hp' hv').2⟩
      · exact ⟨hvc, hvp, hvv⟩

theorem cellInv_init
    {MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {th : Theory MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {s : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)}
    (h : Initial th s) : CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s := by
  cases h
  constructor
  · intro c; simp [Quint.Map.mem_mapBy]
  · intro w; simp [Quint.Map.mem_mapBy, Quint.Set.mem_union, Quint.Set.mem_ofList]
  · intro c hc; simp [Quint.Set.mem_ofList] at hc
  · intro c hc; simp [Quint.Set.mem_ofList] at hc
  · intro c hc
    dsimp only
    have h1 : Quint.Map.get (Quint.Map.mapBy CELLS fun _ => EMPTY_CELL) c = EMPTY_CELL := by grind
    have h2 : Quint.Map.get (Quint.Map.mapBy (Quint.Set.union CELLS (Quint.Set.ofList [UNMANAGED_WT])) fun w =>
        if Quint.Set.mem w CELLS = true then EMPTY_WT else HUMAN_WT) c = EMPTY_WT := by grind
    rw [h1, h2]
    constructor <;> grind [EMPTY_CELL, EMPTY_WT]
  · intro hnu
    dsimp only
    have h2 : Quint.Map.get (Quint.Map.mapBy (Quint.Set.union CELLS (Quint.Set.ofList [UNMANAGED_WT])) fun w =>
        if Quint.Set.mem w CELLS = true then EMPTY_WT else HUMAN_WT) UNMANAGED_WT = HUMAN_WT := by grind
    rw [h2]; grind [HUMAN_WT]
  · dsimp only; exact ⟨rfl, Int.le_refl 1⟩
  · exact Or.inl rfl

theorem cellInv_step
    {MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {th : Theory MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    {s s' : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)}
    (h : CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s)
    (hs : Step th s s') : CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s' := by
  cases hs with
  | supervisorCreateCell x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_both_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ ?_
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorCreate]
    · intro hmem; have hne := (h.submittedOk x hmem).1; grind [canSupervisorCreate]
    · intro _ hp _; have hu := hok.unusedClean (by grind [canSupervisorCreate]); omega
  | supervisorStartRunning x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorStart]
    · intro hmem; have hsub := h.submittedOk x hmem; grind
  | supervisorRenewLease x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorRenew]
  | agentWriteEdits x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canAgentEdit]
  | agentLocalCommit x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canAgentCommit]
  | supervisorPublishRef x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorPublishRef]
    · intro hmem; exact ⟨(h.submittedOk x hmem).1, Or.inl rfl⟩
  | supervisorCommitSubmit x hx hg =>
    have hok := h.cellOk x hx
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · intro c hc; simp only [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hc
      rcases hc with hm | heq
      · exact h.submittedInCells c hm
      · exact heq ▸ hx
    · intro c hc; simp only [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hc
      by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · refine ⟨(fun hu => by cases hu), Or.inl (by grind [canSupervisorCommitSubmit])⟩
      · rcases hc with hm | heq
        · exact h.submittedOk c hm
        · exact absurd heq.symm hxc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canSupervisorCommitSubmit]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · exact h.monotonicMainCas
    · rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
      · exact Or.inl hv0
      · right; by_cases hxv : x = s.valSlotHolder <;> simp only [Quint.Map.get_put, hxv, ↓reduceIte] <;> exact ⟨hvc, hvp, hvv⟩
  | supervisorAbandonOnCrash_7 x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorAbandon]
    · intro hmem; exact ⟨(fun hu => by cases hu), (h.submittedOk x hmem).2⟩
  | supervisorAbandonOnCrash_8 x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canSupervisorAbandon]
    · intro hmem; exact ⟨(fun hu => by cases hu), (h.submittedOk x hmem).2⟩
  | collectorClaimFence x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorClaimFence]
    · intro hmem; have hsub := h.submittedOk x hmem; grind [canCollectorClaimFence]
  | collectorObserveDead x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorObserveDead]
  | collectorObserveError x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorObserveError]
  | collectorSeal x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorSeal]
    · intro hmem; exact ⟨(fun hu => by cases hu), (h.submittedOk x hmem).2⟩
  | collectorQuarantine x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_both_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorQuarantine]
  | collectorPruneMeta x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_both_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorPruneMeta]
  | collectorFinishReclaim x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_both_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorFinishReclaim]
    · intro hmem; exact ⟨(fun hu => by cases hu), (h.submittedOk x hmem).2⟩
  | collectorExpireSalvage x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ (fun hmem => h.submittedOk x hmem) (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canCollectorExpireSalvage]
  | queueAcquireValSlot x hx hg =>
    have hok := h.cellOk x hx
    have hmr := h.monotonicMainCas.2
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · exact h.submittedInCells
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte] <;> exact h.submittedOk c hc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canQueueAcquireValSlot]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · exact h.monotonicMainCas
    · right; dsimp only; simp only [Quint.Map.get_put, ↓reduceIte]; exact ⟨hx, by grind, trivial⟩
  | queueFinishValidation x hx hg =>
    have hok := h.cellOk x hx
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · exact h.submittedInCells
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte] <;> exact h.submittedOk c hc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canQueueFinishValidation]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · exact h.monotonicMainCas
    · exact Or.inl rfl
  | queueLandCas x hx hg =>
    have hok := h.cellOk x hx
    have hmmc := h.monotonicMainCas
    have hvt : (Quint.Map.get s.cells x).validatedTree > 0 := by grind [canQueueLandCas]
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · exact h.submittedInCells
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · exact ⟨(h.submittedOk c hc).1, Or.inr (Or.inl trivial)⟩
      · exact h.submittedOk c hc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canQueueLandCas]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · grind
    · rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
      · exact Or.inl hv0
      · have hne : x ≠ s.valSlotHolder := by intro heq; subst heq; omega
        right; simp only [Quint.Map.get_put, hne, ↓reduceIte]; exact ⟨hvc, hvp, hvv⟩
  | queueFinalizeLand x hx hg =>
    have hok := h.cellOk x hx
    refine cellInv_of_cells_put h hx rfl rfl rfl rfl rfl rfl rfl ?_ ?_ (fun _ hp hv => ⟨hp, hv⟩)
    · rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
      constructor <;> grind [canQueueFinalizeLand]
    · intro hmem; exact ⟨(h.submittedOk x hmem).1, Or.inr (Or.inr (Or.inl rfl))⟩
  | queueStaleCasRefused x hx hg =>
    have hok := h.cellOk x hx
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · exact h.submittedInCells
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte] <;> exact h.submittedOk c hc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canQueueStaleCasRefused]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · exact h.monotonicMainCas
    · by_cases hxv : s.valSlotHolder = x
      · left; simp [hxv]
      · have hne : x ≠ s.valSlotHolder := fun heq => hxv heq.symm
        simp only [hxv, ↓reduceIte]
        rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
        · exact Or.inl hv0
        · right; simp only [Quint.Map.get_put, hne, ↓reduceIte]; exact ⟨hvc, hvp, hvv⟩
  | queueRejectConflict x hx hg =>
    have hok := h.cellOk x hx
    constructor
    · intro c; rw [Quint.Map.mem_put, h.cellsDomain]; exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
    · exact h.hostWtsDomain
    · exact h.submittedInCells
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · exact ⟨(h.submittedOk c hc).1, Or.inr (Or.inr (Or.inr trivial))⟩
      · exact h.submittedOk c hc
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind [canQueueRejectConflict]
      · exact h.cellOk c hc
    · exact h.unmanagedUntouched
    · exact h.monotonicMainCas
    · by_cases hxv : s.valSlotHolder = x
      · left; simp [hxv]
      · have hne : x ≠ s.valSlotHolder := fun heq => hxv heq.symm
        simp only [hxv, ↓reduceIte]
        rcases h.exclusiveValSlot with hv0 | ⟨hvc, hvp, hvv⟩
        · exact Or.inl hv0
        · right; simp only [Quint.Map.get_put, hne, ↓reduceIte]; exact ⟨hvc, hvp, hvv⟩
  | hostMissingDirFault x hx hg =>
    have hok := h.cellOk x hx
    constructor
    · exact h.cellsDomain
    · intro w; rw [Quint.Map.mem_put, h.hostWtsDomain]; exact ⟨fun | Or.inl heq => Or.inl (heq ▸ hx) | Or.inr hm => hm, Or.inr⟩
    · exact h.submittedInCells
    · exact h.submittedOk
    · intro c hc; by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
      · subst hxc; rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
        constructor <;> grind
      · exact h.cellOk c hc
    · intro hnu
      have hne : x ≠ UNMANAGED_WT := fun heq => hnu (heq ▸ hx)
      simp only [Quint.Map.get_put, hne, ↓reduceIte]
      exact h.unmanagedUntouched hnu
    · exact h.monotonicMainCas
    · exact h.exclusiveValSlot
  | tickClock hg =>
    exact ⟨h.cellsDomain, h.hostWtsDomain, h.submittedInCells, h.submittedOk,
      fun c hc => cellOk_mono_clock (by dsimp only; omega) (h.cellOk c hc),
      h.unmanagedUntouched, h.monotonicMainCas, h.exclusiveValSlot⟩
  | setRegistryHealth_25 _ =>
    exact ⟨h.cellsDomain, h.hostWtsDomain, h.submittedInCells, h.submittedOk,
      h.cellOk, h.unmanagedUntouched, h.monotonicMainCas, h.exclusiveValSlot⟩
  | setRegistryHealth_26 _ =>
    exact ⟨h.cellsDomain, h.hostWtsDomain, h.submittedInCells, h.submittedOk,
      h.cellOk, h.unmanagedUntouched, h.monotonicMainCas, h.exclusiveValSlot⟩
  | setDiskPressure_27 _ =>
    exact ⟨h.cellsDomain, h.hostWtsDomain, h.submittedInCells, h.submittedOk,
      h.cellOk, h.unmanagedUntouched, h.monotonicMainCas, h.exclusiveValSlot⟩
  | setDiskPressure_28 _ =>
    exact ⟨h.cellsDomain, h.hostWtsDomain, h.submittedInCells, h.submittedOk,
      h.cellOk, h.unmanagedUntouched, h.monotonicMainCas, h.exclusiveValSlot⟩

private theorem cellInv_reachable
    {MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL}
    (th : Theory MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL)
    (st : State (FieldAbstractType MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL))
    (hr : (relationalTransitionSystem MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL).reachable th st) :
    CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL st :=
  reachable_induction
    (P := fun _ s => CellInv MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL s)
    (fun _ _ _ hi => cellInv_init hi)
    (fun _ _ _ _ hP hst => cellInv_step hP hst) th st hr

theorem invNeverDeleteLiveLease_holds : holds% invNeverDeleteLiveLease := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invNeverDeleteLiveLease, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).neverDeleteLive; grind [isLeaseLive]

theorem invNoDeleteBeforeSeal_holds : holds% invNoDeleteBeforeSeal := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invNoDeleteBeforeSeal, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).noDeleteBeforeSeal; grind

theorem invProcsDeadOnceSealed_holds : holds% invProcsDeadOnceSealed := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invProcsDeadOnceSealed, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).procsDeadOnceSealed; grind

theorem invReclaimedClean_holds : holds% invReclaimedClean := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invReclaimedClean, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).reclaimedClean; grind

theorem invUnmanagedUntouched_holds : holds% invUnmanagedUntouched := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).unmanagedUntouched
  dsimp only [invUnmanagedUntouched, FieldRepresentation.get, getFrom]
  grind

theorem invSubmittedNeverLost_holds : holds% invSubmittedNeverLost := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).submittedOk
  dsimp only [invSubmittedNeverLost, FieldRepresentation.get, getFrom]
  intro c hc; have hs := (h c hc).2; grind

theorem invMonotonicMainCas_holds : holds% invMonotonicMainCas := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).monotonicMainCas
  dsimp only [invMonotonicMainCas, FieldRepresentation.get, getFrom, Quint.List.length]
  grind

theorem invSubmittedHasCommit_holds : holds% invSubmittedHasCommit := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invSubmittedHasCommit, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).submittedHasCommit; grind

theorem invExclusiveValSlot_holds : holds% invExclusiveValSlot := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).exclusiveValSlot
  dsimp only [invExclusiveValSlot, FieldRepresentation.get, getFrom]
  grind

theorem invFencedExcludesLiveLease_holds : holds% invFencedExcludesLiveLease := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  have h := (cellInv_reachable th st hr).cellOk
  dsimp only [invFencedExcludesLiveLease, FieldRepresentation.get, getFrom]
  intro c hc; have hok := (h c hc).fencedExcludesLiveLease; grind

theorem invAllSafety_holds : holds% invAllSafety := by
  intro MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr
  dsimp only [invAllSafety]
  exact ⟨⟨⟨⟨⟨⟨⟨⟨⟨
    invNeverDeleteLiveLease_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr,
    invNoDeleteBeforeSeal_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invProcsDeadOnceSealed_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invReclaimedClean_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invUnmanagedUntouched_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invSubmittedNeverLost_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invMonotonicMainCas_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invSubmittedHasCommit_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invExclusiveValSlot_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩,
    invFencedExcludesLiveLease_holds MAX_CLOCK CELLS UNMANAGED_WT LEASE_TTL SALVAGE_TTL th st hr⟩

end cell_lifecycle_param
