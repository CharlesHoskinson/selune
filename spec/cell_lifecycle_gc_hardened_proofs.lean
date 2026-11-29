module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proofs for ALL 5 GC-hardening invariants
  plus their conjunction `invAllGcHardened` of `spec/cell_lifecycle.qnt`
  (`cell_lifecycle_gc_hardened`):
    1. `invMonotonicFence`
    2. `invStartingCellSafe`
    3. `invRow3NeverDeletesRegistered`
    4. `invSalvageNeverLostAcrossCrash`
    5. `invSealedConfirmedDead`
    6. `invAllGcHardened`

  Zero `sorry`, zero SMT trust — standard axioms `[propext, Classical.choice, Quot.sound]` only.
-/

quint_module "cell_lifecycle.qnt" (main := cell_lifecycle_gc_hardened) (invariants := [
  invMonotonicFence,
  invStartingCellSafe,
  invRow3NeverDeletesRegistered,
  invSalvageNeverLostAcrossCrash,
  invSealedConfirmedDead,
  invAllGcHardened
])

#gen_steps

/-- Pointwise per-cell inductive invariant for `cell_lifecycle_gc_hardened`. -/
structure GcCellOk (r : GcCellRec) (mf : Int) : Prop where
  fenceEq : r.collectorFence = mf
  fenceNonNeg : r.collectorFence ≥ 0
  ownerFencePos : r.collectorOwner ≠ 0 → r.collectorFence ≥ 1
  unusedClean : r.state = .GcUnused → (r.dirExists = false ∧ r.quarantined = false)
  liveNoOwner :
    (r.state = .GcUnused ∨ r.state = .GcCreated ∨ r.state = .GcStarting ∨ r.state = .GcRunning) →
    r.collectorOwner = 0
  liveDirOk :
    (r.state = .GcCreated ∨ r.state = .GcStarting ∨ r.state = .GcRunning) →
    (r.dirExists = true ∧ r.quarantined = false)
  salvageOk :
    ((r.state = .GcSealed ∨ r.state = .GcReclaimed) ∧ r.salvageOnDisk = true) →
    (r.salvageRecorded = true ∧ r.salvageExpires > 0)
  sealedDead :
    (r.state = .GcSealed ∨ r.state = .GcReclaimed) →
    (r.collectorOwner ≠ 0 ∧ (r.procObs = .GcObsAbsent ∨ r.procObs = .GcObsEmpty))

/-- Global inductive invariant for `cell_lifecycle_gc_hardened`. -/
structure GcInv (s : State FieldAbstractType) : Prop where
  clockNonNeg : s.clock ≥ 0
  noStaleRow3 : s.staleRow3DeletedRegistered = false
  cellsDomain : ∀ c, c ∈ s.cells ↔ c ∈ CELLS
  fenceDomain : ∀ c, c ∈ s.maxFenceSeen ↔ c ∈ CELLS
  cellOk : ∀ c ∈ CELLS, GcCellOk (Quint.Map.get s.cells c) (Quint.Map.get s.maxFenceSeen c)

private theorem gcInv_of_cells_put
    {s s' : State FieldAbstractType}
    (h : GcInv s)
    {x : Int} (hx : x ∈ CELLS) {r' : GcCellRec}
    (hcells : s'.cells = Quint.Map.put s.cells x r')
    (hmf : s'.maxFenceSeen = s.maxFenceSeen)
    (hclk : s'.clock = s.clock)
    (hr3 : s'.staleRow3DeletedRegistered = s.staleRow3DeletedRegistered)
    (hok : GcCellOk r' (Quint.Map.get s.maxFenceSeen x)) :
    GcInv s' := by
  constructor
  · rw [hclk]; exact h.clockNonNeg
  · rw [hr3]; exact h.noStaleRow3
  · intro c; rw [hcells, Quint.Map.mem_put, h.cellsDomain]
    exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
  · rw [hmf]; exact h.fenceDomain
  · intro c hc; rw [hcells, hmf]
    by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · subst hxc; exact hok
    · exact h.cellOk c hc

private theorem gcInv_of_both_put
    {s s' : State FieldAbstractType}
    (h : GcInv s)
    {x : Int} (hx : x ∈ CELLS) {r' : GcCellRec} {nf : Int}
    (hcells : s'.cells = Quint.Map.put s.cells x r')
    (hmf : s'.maxFenceSeen = Quint.Map.put s.maxFenceSeen x nf)
    (hclk : s'.clock = s.clock)
    (hr3 : s'.staleRow3DeletedRegistered = s.staleRow3DeletedRegistered)
    (hok : GcCellOk r' nf) :
    GcInv s' := by
  constructor
  · rw [hclk]; exact h.clockNonNeg
  · rw [hr3]; exact h.noStaleRow3
  · intro c; rw [hcells, Quint.Map.mem_put, h.cellsDomain]
    exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
  · intro c; rw [hmf, Quint.Map.mem_put, h.fenceDomain]
    exact ⟨fun | Or.inl heq => heq ▸ hx | Or.inr hm => hm, Or.inr⟩
  · intro c hc; rw [hcells, hmf]
    by_cases hxc : x = c <;> simp only [Quint.Map.get_put, hxc, ↓reduceIte]
    · exact hok
    · exact h.cellOk c hc

private theorem collector_ne_zero {col : Int} (hcol : col ∈ COLLECTORS) : col ≠ 0 := by
  dsimp only [COLLECTORS] at hcol
  simp [Quint.Set.mem_ofList] at hcol
  omega

theorem gcInv_init {th : Theory} {s : State FieldAbstractType} (h : Initial th s) : GcInv s := by
  cases h
  constructor
  · dsimp only; exact Int.le_refl 0
  · rfl
  · intro c; simp [Quint.Map.mem_mapBy]
  · intro c; simp [Quint.Map.mem_mapBy]
  · intro c hc
    dsimp only
    have h1 : Quint.Map.get (Quint.Map.mapBy CELLS fun _ => EMPTY_GC_CELL) c = EMPTY_GC_CELL := by grind
    have h2 : Quint.Map.get (Quint.Map.mapBy CELLS fun _ => (0 : Int)) c = 0 := by grind
    rw [h1, h2]
    constructor <;> grind [EMPTY_GC_CELL]

theorem gcInv_step {th : Theory} {s s' : State FieldAbstractType}
    (h : GcInv s) (hs : Step th s s') : GcInv s' := by
  cases hs with
  | supervisorCreateRegisterAndDir c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | supervisorFinishMeta c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorReconcileRow3Check c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | supervisorBeginStart c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | supervisorObserveCgroupAndRun c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | envSetProcObs_5 c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | envSetProcObs_6 c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | envSetProcObs_7 c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorRow7Abandon c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorClaimInitial c hc col hcol hg =>
    have hok := h.cellOk c hc
    have hnz := collector_ne_zero hcol
    refine gcInv_of_both_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorTakeover c hc col hcol hg =>
    have hok := h.cellOk c hc
    have hnz := collector_ne_zero hcol
    refine gcInv_of_both_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorWriteSalvageRef c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorSealChecked c hc col hcol hg =>
    have hok := h.cellOk c hc
    have hnz := collector_ne_zero hcol
    have hclk := h.clockNonNeg
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind [SALVAGE_TTL]
  | collectorFinish c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorExpireSalvageRef c hc col hcol hg =>
    have hok := h.cellOk c hc
    refine gcInv_of_cells_put h hc rfl rfl rfl rfl ?_
    rcases hok with ⟨h1, h2, h3, h4, h5, h6, h7, h8⟩
    constructor <;> grind
  | collectorHubPruneNow c hc col hcol hg =>
    exact ⟨h.clockNonNeg, h.noStaleRow3, h.cellsDomain, h.fenceDomain, h.cellOk⟩
  | tickClock c hc col hcol hg =>
    have hclk := h.clockNonNeg
    exact ⟨by grind, h.noStaleRow3, h.cellsDomain, h.fenceDomain, h.cellOk⟩

private theorem gcInv_reachable
    (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : GcInv st :=
  reachable_induction
    (P := fun _ s => GcInv s)
    (fun _ _ _ hi => gcInv_init hi)
    (fun _ _ _ _ hP hst => gcInv_step hP hst) th st hr

theorem invMonotonicFence_holds : holds% invMonotonicFence := by
  intro th st hr
  have h := (gcInv_reachable th st hr).cellOk
  dsimp only [invMonotonicFence, FieldRepresentation.get, getFrom]
  intro c hc; have hok := h c hc; grind [GcCellOk]

theorem invStartingCellSafe_holds : holds% invStartingCellSafe := by
  intro th st hr
  have h := (gcInv_reachable th st hr).cellOk
  dsimp only [invStartingCellSafe, FieldRepresentation.get, getFrom]
  intro c hc; have hok := h c hc; grind [GcCellOk]

theorem invRow3NeverDeletesRegistered_holds : holds% invRow3NeverDeletesRegistered := by
  intro th st hr
  have hg := gcInv_reachable th st hr
  dsimp only [invRow3NeverDeletesRegistered, FieldRepresentation.get, getFrom]
  refine ⟨by grind [hg.noStaleRow3], ?_⟩
  intro c hc; have hok := hg.cellOk c hc; grind [GcCellOk]

theorem invSalvageNeverLostAcrossCrash_holds : holds% invSalvageNeverLostAcrossCrash := by
  intro th st hr
  have h := (gcInv_reachable th st hr).cellOk
  dsimp only [invSalvageNeverLostAcrossCrash, FieldRepresentation.get, getFrom]
  intro c hc; have hok := h c hc; grind [GcCellOk]

theorem invSealedConfirmedDead_holds : holds% invSealedConfirmedDead := by
  intro th st hr
  have h := (gcInv_reachable th st hr).cellOk
  dsimp only [invSealedConfirmedDead, FieldRepresentation.get, getFrom]
  intro c hc; have hok := h c hc; grind [GcCellOk]

theorem invAllGcHardened_holds : holds% invAllGcHardened := by
  intro th st hr
  dsimp only [invAllGcHardened]
  exact ⟨⟨⟨⟨
    invMonotonicFence_holds th st hr,
    invStartingCellSafe_holds th st hr⟩,
    invRow3NeverDeletesRegistered_holds th st hr⟩,
    invSalvageNeverLostAcrossCrash_holds th st hr⟩,
    invSealedConfirmedDead_holds th st hr⟩
