/-
  Silverfire v1.0.0 Q04 Formal Bridge Lean 4.36.0 Kernel Proofs
  (`libs/formal_bridge/lean/FormalBridgeProofs.lean`).

  Proves all 5 Wave-2 T06 Lean obligations (`Q04-02`, `Q04-03`, `Q04-06`,
  `Q04-07`, `Q04-08`) with:
    - ZERO `sorry`
    - ZERO `native_decide`
    - Standard Lean 4 axioms ONLY (`propext`, `Classical.choice`, `Quot.sound`)
    - Positive non-vacuity witnesses (`*_witness`) AND premise-drop
      counterexamples (`*_drop_*`) for every hypothesis of every theorem.
-/

namespace FormalBridgeProofs

/-- Per-run core Q02 Backend EvidenceLevel cap rank aligned 1-to-1 with
    `libs/formal_bridge/proofs/kernel.mbt::core_run_backend_cap_rank`:
    - 0 = empirical -> L0 (0)
    - 1 = quint / jasmin-ct / jasmin-checksafety -> L1 (1)
    - 2 = SMT/BMC -> L2 (2) iff planMode = 3 ∧ recordedMode = 3 ∧ hasExhFields, else L1 (1)
    - 3 = moon_prove / EasyCrypt -> L2 (2)
    - 4 = lean_bv_decide -> L2 (2) iff bvAuditOk ∧ auditedGoalsNonempty, else L0 (0)
    - 5 = strict Lean / Veil -> L3 (3) iff strictAuditOk ∧ auditedGoalsNonempty, else L0 (0) -/
def coreRunBackendCap
    (familyCode planMode recordedMode : Nat)
    (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool) : Nat :=
  if familyCode = 5 then
    if strictAuditOk && auditedGoalsNonempty then 3 else 0
  else if familyCode = 4 then
    if bvAuditOk && auditedGoalsNonempty then 2 else 0
  else if familyCode = 3 then
    2
  else if familyCode = 2 then
    if planMode = 3 && recordedMode = 3 && hasExhFields then 2 else 1
  else if familyCode = 1 then
    1
  else
    0

/-- Strict minimum of plugin manifest `pluginMax`, core ceiling `coreCap`, and
    the recomputed per-run backend cap (`Q04-02`, `Q04-03`, `W2-01`). -/
def effectiveRunCap
    (familyCode planMode recordedMode : Nat)
    (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool)
    (pluginMax coreCap : Nat) : Nat :=
  min pluginMax (min coreCap
    (coreRunBackendCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk))

/-- Backend receipt kind & issuer role admission (`Q04-07`):
    ONLY `evidence` (0) issued by `backend-lane` (0) is allowed.
    `gate` (1), `run-open` (2), and `master-coordinator` (1) are strictly refused. -/
def backendReceiptKindAllowed (receiptKindCode issuerRoleCode : Nat) : Bool :=
  decide (receiptKindCode = 0) && decide (issuerRoleCode = 0)

/-- Only `proved` (0) and `passed` (1) are passing verdicts in the 10-word vocabulary. -/
def isPassingVerdict (verdictCode : Nat) : Bool :=
  decide (verdictCode = 0 ∨ verdictCode = 1)

/-- Release Gate tree cleanliness (`Q04-08`, `W2-02`):
    Requires BOTH request dirty state AND receipt dirty metadata to be zero. -/
def releaseGateCleanTree
    (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat) : Bool :=
  decide (reqDirtyCount = 0 ∧ reqDirtyPaths = 0 ∧ recDirtyCount = 0 ∧ recDirtyPaths = 0)

/-- Fail-closed Gate check evaluation (`Q04-03`, `Q04-06`, `Q04-07`, `Q04-08`). -/
def gateCheckPasses
    (hasReceipt isNeedsRun : Bool)
    (receiptKindCode issuerRoleCode verdictCode : Nat)
    (treeMatches levelWithinCap isReleaseGate : Bool)
    (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat) : Bool :=
  if isNeedsRun || !hasReceipt then
    false
  else if !backendReceiptKindAllowed receiptKindCode issuerRoleCode then
    false
  else if !isPassingVerdict verdictCode then
    false
  else if !treeMatches || !levelWithinCap then
    false
  else if isReleaseGate &&
      !releaseGateCleanTree reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths then
    false
  else
    true

private theorem coreRunBackendCap_le_three
    (familyCode planMode recordedMode : Nat)
    (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool) :
    coreRunBackendCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk ≤ 3 := by
  unfold coreRunBackendCap
  repeat (split <;> try omega)

/-- Q04-02: Plugin manifest `max_level` bounds effective evidence level on every run. -/
theorem pluginManifestMaxLevel
    (familyCode planMode recordedMode pluginMax coreCap claimed : Nat)
    (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool)
    (h_claimed : claimed ≤ effectiveRunCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap) :
    claimed ≤ pluginMax ∧
    effectiveRunCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap ≤ pluginMax ∧
    claimed ≤ 3 := by
  have h_run := coreRunBackendCap_le_three familyCode planMode recordedMode
    hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk
  unfold effectiveRunCap at h_claimed ⊢
  omega

theorem pluginManifestMaxLevel_witness :
    ∃ (familyCode planMode recordedMode pluginMax coreCap claimed : Nat)
      (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool),
      claimed ≤ effectiveRunCap familyCode planMode recordedMode
        hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap :=
  ⟨2, 3, 3, 2, 2, 2, true, false, false, false, by decide⟩

theorem pluginManifestMaxLevel_drop_claimed :
    ∃ (familyCode planMode recordedMode pluginMax coreCap claimed : Nat)
      (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool),
      ¬ (claimed ≤ effectiveRunCap familyCode planMode recordedMode
          hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap) ∧
      ¬ (claimed ≤ pluginMax ∧
         effectiveRunCap familyCode planMode recordedMode
           hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap ≤ pluginMax ∧
         claimed ≤ 3) :=
  ⟨2, 2, 2, 1, 2, 2, false, false, false, false, by decide⟩

/-- Q04-03: Core clamping takes the strict minimum of core cap, plugin manifest max,
    plan mode, recorded mode, exhaustive predicate, and strict/bv axiom audits.
    A plugin can NEVER exceed core cap or its recomputed per-run cap. -/
theorem coreClampPluginMaxLevel
    (familyCode planMode recordedMode pluginMax coreCap : Nat)
    (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool)
    (h_core : coreCap ≤ 3)
    (h_plugin : pluginMax ≤ 3) :
    let eff := effectiveRunCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap
    let runCap := coreRunBackendCap familyCode planMode recordedMode
      hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk
    eff ≤ coreCap ∧
    eff ≤ pluginMax ∧
    eff ≤ runCap ∧
    (eff = pluginMax ∨ eff = coreCap ∨ eff = runCap) ∧
    (familyCode = 0 → eff = 0) ∧
    (familyCode = 1 → eff ≤ 1) ∧
    (familyCode = 2 → ¬ (planMode = 3 ∧ recordedMode = 3 ∧ hasExhFields = true) → eff ≤ 1) ∧
    (familyCode = 3 → eff ≤ 2) ∧
    (familyCode = 4 → eff ≤ 2 ∧ (¬ (bvAuditOk = true ∧ auditedGoalsNonempty = true) → eff = 0)) ∧
    (familyCode = 5 → (¬ (strictAuditOk = true ∧ auditedGoalsNonempty = true) → eff = 0)) ∧
    (eff = 3 → familyCode = 5 ∧ strictAuditOk = true ∧ auditedGoalsNonempty = true ∧
      pluginMax = 3 ∧ coreCap = 3) := by
  dsimp only
  unfold effectiveRunCap coreRunBackendCap
  by_cases h5 : familyCode = 5
  · subst h5
    cases strictAuditOk <;> cases auditedGoalsNonempty <;> simp <;> omega
  · by_cases h4 : familyCode = 4
    · subst h4
      cases bvAuditOk <;> cases auditedGoalsNonempty <;> simp <;> omega
    · by_cases h3 : familyCode = 3
      · subst h3
        simp; omega
      · by_cases h2 : familyCode = 2
        · subst h2
          by_cases hexh : planMode = 3 ∧ recordedMode = 3 ∧ hasExhFields = true
          · rcases hexh with ⟨hp, hr, hf⟩
            subst hp; subst hr; subst hf
            simp; omega
          · have hcond : (decide (planMode = 3) && decide (recordedMode = 3) && hasExhFields) = false := by
              cases hasExhFields <;> simp_all
            simp [hcond]; omega
        · by_cases h1 : familyCode = 1
          · subst h1
            simp; omega
          · simp [h5, h4, h3, h2, h1]

theorem coreClampPluginMaxLevel_witness :
    ∃ (_familyCode _planMode _recordedMode pluginMax coreCap : Nat)
      (_hasExhFields _strictAuditOk _auditedGoalsNonempty _bvAuditOk : Bool),
      coreCap ≤ 3 ∧ pluginMax ≤ 3 :=
  ⟨5, 3, 3, 3, 3, true, true, true, false, by omega, by omega⟩

theorem coreClampPluginMaxLevel_drop_core :
    ∃ (familyCode planMode recordedMode pluginMax coreCap : Nat)
      (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool),
      pluginMax ≤ 3 ∧
      ¬ (coreCap ≤ 3) ∧
      ¬ (let eff := effectiveRunCap familyCode planMode recordedMode
           hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap
         eff = 3 → familyCode = 5 ∧ strictAuditOk = true ∧ auditedGoalsNonempty = true ∧
           pluginMax = 3 ∧ coreCap = 3) := by
  refine ⟨5, 3, 3, 3, 4, false, true, true, false, by omega, by omega, ?_⟩
  simp [effectiveRunCap, coreRunBackendCap]

theorem coreClampPluginMaxLevel_drop_plugin :
    ∃ (familyCode planMode recordedMode pluginMax coreCap : Nat)
      (hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk : Bool),
      coreCap ≤ 3 ∧
      ¬ (pluginMax ≤ 3) ∧
      ¬ (let eff := effectiveRunCap familyCode planMode recordedMode
           hasExhFields strictAuditOk auditedGoalsNonempty bvAuditOk pluginMax coreCap
         eff = 3 → familyCode = 5 ∧ strictAuditOk = true ∧ auditedGoalsNonempty = true ∧
           pluginMax = 3 ∧ coreCap = 3) := by
  refine ⟨5, 3, 3, 4, 3, false, true, true, false, by omega, by omega, ?_⟩
  simp [effectiveRunCap, coreRunBackendCap]

/-- Q04-06: Any row with a missing or `NEEDS-RUN` required plugin is refused by the Gate. -/
theorem gateRejectNeedsRun
    (hasReceipt isNeedsRun : Bool)
    (receiptKindCode issuerRoleCode verdictCode : Nat)
    (treeMatches levelWithinCap isReleaseGate : Bool)
    (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat)
    (h_missing : isNeedsRun = true ∨ hasReceipt = false) :
    gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
      treeMatches levelWithinCap isReleaseGate
      reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false := by
  unfold gateCheckPasses
  rcases h_missing with h_nr | h_no_rec
  · simp [h_nr]
  · simp [h_no_rec]

theorem gateRejectNeedsRun_witness :
    ∃ (hasReceipt isNeedsRun : Bool)
      (_receiptKindCode _issuerRoleCode _verdictCode : Nat)
      (_treeMatches _levelWithinCap _isReleaseGate : Bool)
      (_reqDirtyCount _reqDirtyPaths _recDirtyCount _recDirtyPaths : Nat),
      isNeedsRun = true ∨ hasReceipt = false :=
  ⟨false, true, 0, 0, 6, true, true, true, 0, 0, 0, 0, Or.inl rfl⟩

theorem gateRejectNeedsRun_drop_missing :
    ∃ (hasReceipt isNeedsRun : Bool)
      (receiptKindCode issuerRoleCode verdictCode : Nat)
      (treeMatches levelWithinCap isReleaseGate : Bool)
      (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat),
      ¬ (isNeedsRun = true ∨ hasReceipt = false) ∧
      ¬ (gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
          treeMatches levelWithinCap isReleaseGate
          reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false) :=
  ⟨true, false, 0, 0, 0, true, true, true, 0, 0, 0, 0, by decide⟩

/-- Q04-07: A backend-role invocation can NEVER emit an accepted `gate` or `run-open`
    receipt, nor can a `master-coordinator` role pass the Backend interface. -/
theorem backendNoGateReceipt
    (receiptKindCode issuerRoleCode : Nat)
    (hasReceipt isNeedsRun : Bool)
    (verdictCode : Nat)
    (treeMatches levelWithinCap isReleaseGate : Bool)
    (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat)
    (h_forbidden : receiptKindCode = 1 ∨ receiptKindCode = 2 ∨ issuerRoleCode = 1) :
    backendReceiptKindAllowed receiptKindCode issuerRoleCode = false ∧
    gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
      treeMatches levelWithinCap isReleaseGate
      reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false := by
  have h_disallowed : backendReceiptKindAllowed receiptKindCode issuerRoleCode = false := by
    unfold backendReceiptKindAllowed
    rcases h_forbidden with h1 | h2 | hrole
    · subst h1; simp
    · subst h2; simp
    · subst hrole; simp
  refine ⟨h_disallowed, ?_⟩
  unfold gateCheckPasses
  cases isNeedsRun <;> cases hasReceipt <;> simp [h_disallowed]

theorem backendNoGateReceipt_witness :
    ∃ (receiptKindCode issuerRoleCode : Nat),
      receiptKindCode = 1 ∨ receiptKindCode = 2 ∨ issuerRoleCode = 1 :=
  ⟨1, 0, Or.inl rfl⟩

theorem backendNoGateReceipt_drop_forbidden :
    ∃ (receiptKindCode issuerRoleCode : Nat)
      (hasReceipt isNeedsRun : Bool)
      (verdictCode : Nat)
      (treeMatches levelWithinCap isReleaseGate : Bool)
      (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat),
      ¬ (receiptKindCode = 1 ∨ receiptKindCode = 2 ∨ issuerRoleCode = 1) ∧
      ¬ (backendReceiptKindAllowed receiptKindCode issuerRoleCode = false ∧
         gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
           treeMatches levelWithinCap isReleaseGate
           reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false) :=
  ⟨0, 0, true, false, 0, true, true, true, 0, 0, 0, 0, by decide⟩

/-- Q04-08: A dirty tree (whether on the request OR on the receipt) is ALWAYS
    rejected by the release Gate, even when receipt metadata claims clean. -/
theorem releaseGateRejectDirtyTree
    (hasReceipt isNeedsRun : Bool)
    (receiptKindCode issuerRoleCode verdictCode : Nat)
    (treeMatches levelWithinCap isReleaseGate : Bool)
    (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat)
    (h_rel : isReleaseGate = true)
    (h_dirty : reqDirtyCount > 0 ∨ reqDirtyPaths > 0 ∨ recDirtyCount > 0 ∨ recDirtyPaths > 0) :
    releaseGateCleanTree reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false ∧
    gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
      treeMatches levelWithinCap isReleaseGate
      reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false := by
  have h_not_clean :
      releaseGateCleanTree reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false := by
    unfold releaseGateCleanTree
    rw [decide_eq_false_iff_not]
    omega
  refine ⟨h_not_clean, ?_⟩
  unfold gateCheckPasses
  subst h_rel
  cases isNeedsRun <;> cases hasReceipt <;>
    cases (backendReceiptKindAllowed receiptKindCode issuerRoleCode) <;>
    cases (isPassingVerdict verdictCode) <;>
    cases treeMatches <;> cases levelWithinCap <;>
    simp [h_not_clean]

theorem releaseGateRejectDirtyTree_witness :
    ∃ (isReleaseGate : Bool)
      (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat),
      isReleaseGate = true ∧
      (reqDirtyCount > 0 ∨ reqDirtyPaths > 0 ∨ recDirtyCount > 0 ∨ recDirtyPaths > 0) :=
  ⟨true, 1, 0, 0, 0, rfl, Or.inl (by omega)⟩

theorem releaseGateRejectDirtyTree_drop_rel :
    ∃ (hasReceipt isNeedsRun : Bool)
      (receiptKindCode issuerRoleCode verdictCode : Nat)
      (treeMatches levelWithinCap isReleaseGate : Bool)
      (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat),
      (reqDirtyCount > 0 ∨ reqDirtyPaths > 0 ∨ recDirtyCount > 0 ∨ recDirtyPaths > 0) ∧
      ¬ (isReleaseGate = true) ∧
      ¬ (releaseGateCleanTree reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false ∧
         gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
           treeMatches levelWithinCap isReleaseGate
           reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false) :=
  ⟨true, false, 0, 0, 0, true, true, false, 1, 0, 0, 0, by decide⟩

theorem releaseGateRejectDirtyTree_drop_dirty :
    ∃ (hasReceipt isNeedsRun : Bool)
      (receiptKindCode issuerRoleCode verdictCode : Nat)
      (treeMatches levelWithinCap isReleaseGate : Bool)
      (reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths : Nat),
      isReleaseGate = true ∧
      ¬ (reqDirtyCount > 0 ∨ reqDirtyPaths > 0 ∨ recDirtyCount > 0 ∨ recDirtyPaths > 0) ∧
      ¬ (releaseGateCleanTree reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false ∧
         gateCheckPasses hasReceipt isNeedsRun receiptKindCode issuerRoleCode verdictCode
           treeMatches levelWithinCap isReleaseGate
           reqDirtyCount reqDirtyPaths recDirtyCount recDirtyPaths = false) :=
  ⟨true, false, 0, 0, 0, true, true, true, 0, 0, 0, 0, by decide⟩

end FormalBridgeProofs
