/-!
  Pure Mathematical & Policy Kernel Theorems for Jenevelle v5 (`spec/JenevelleV5Kernels.lean`).

  Mirrors the honest scoping of `spec/JenevelleV4Kernels.lean` (`WD-SF-012`, `WD-SF-013`):
  - Pure Lean 4.35.0 Core (ZERO external imports, ZERO `sorry`, ZERO custom axioms,
    ZERO `native_decide`). Every theorem depends only on Lean's standard logical
    axioms (`[propext, Classical.choice, Quot.sound]`).
  - Covers all 8 pure policy contracts corresponding parameter-for-parameter with
    `libs/jenevelle/v5_proofs/v5_kernels.mbt` and frozen N02-A ABI constants
    (`256`, `48`, `14`, `672`, `768`, `80`, `16`):
      1. `align_up_checked` (`SWB5-011`, `SWB5-121`)
      2. `checked_record_offset` (`SWB5-011`, `SWB5-121`)
      3. `owns_disjoint_slice` (`SWB5-023`, `SWB5-027`, `SWB5-028`)
      4. `fits_byte_budget` (`SWB5-023`, `SWB5-047`)
      5. `graph_admissible` (`SWB5-061`, `SWB5-062`, `SWB5-063`, `SWB5-072`)
      6. `capture_identity_equal` (`SWB5-068`)
      7. `generation_equal` (`SWB5-045`, `SWB5-072`, `SWB5-084`)
      8. `can_attach_evidence` (`SWB5-127`)
  - Scope & Honesty Boundary:
    * All 9 Quint state-machine models (25 atomic invariants + 9 `inv_all`) are
      proved directly via genuine `quint_module` + Veil 2.0 `holds%` theorems in
      `spec/jenevelle_v5/<module>/<module>_proofs.lean`.
    * Production MoonBit implementation rows (`scope implementation`) in
      `openspec/changes/jenevelle-v5/obligations_v5.mars` remain `status open`
      (backed honestly by L2 dual-prelude `moon prove` kernels and L0 checks,
      NEVER upgraded to L3 implementation-proved by standalone policy lemmas).
-/

namespace JenevelleV5

-- ============================================================================
-- Frozen N02-A ABI Constants (`tools/jenevelle-v5-qa/shader/abi-descriptor.json`)
-- ============================================================================

def abiMaterialUboBytes : Int := 256
def abiPortableUniformAlign : Int := 256
def abiUvEntryBytes : Int := 48
def abiUvMaxEntries : Int := 14
def abiUvRawMaxBytes : Int := 672
def abiUvAlignedStride256 : Int := 768
def abiLightRecordBytes : Int := 80
def abiMaxFragmentUnits : Int := 16

-- ============================================================================
-- 1. `align_up_checked` (`SWB5-011`, `SWB5-121`)
-- ============================================================================

def alignUpChecked (value align limit : Int) : Bool × Int :=
  if value < 0 || align ≤ 0 || limit < 0 || value > limit then
    (false, 0)
  else
    let rem := value % align
    if rem == 0 then
      (true, value)
    else
      let pad := align - rem
      let headroom := limit - value
      if pad ≤ headroom then
        (true, value + pad)
      else
        (false, 0)

theorem alignUpCheckedSound (value align limit aligned : Int)
    (h : alignUpChecked value align limit = (true, aligned)) :
    0 ≤ value ∧ 1 ≤ align ∧ 0 ≤ limit ∧ value ≤ aligned ∧ aligned ≤ limit ∧
    aligned % align = 0 ∧ aligned - value < align := by
  unfold alignUpChecked at h
  split at h
  · cases h
  · rename_i hValid
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at hValid
    have hVal : 0 ≤ value := by omega
    have hAlign : 1 ≤ align := by omega
    have hLim : 0 ≤ limit := by omega
    have hLe : value ≤ limit := by omega
    dsimp only at h
    split at h
    · rename_i hRem
      have hRemEq : value % align = 0 := by simpa using hRem
      injection h with _ hEq
      subst hEq
      exact ⟨hVal, hAlign, hLim, Int.le_refl _, hLe, hRemEq, by omega⟩
    · rename_i hRemNe
      have hRemNe0 : value % align ≠ 0 := by simpa using hRemNe
      have hRemGe : 0 ≤ value % align := Int.emod_nonneg value (by omega)
      have hRemLt : value % align < align := Int.emod_lt_of_pos value (by omega)
      split at h
      · rename_i hFit
        injection h with _ hEq
        subst hEq
        have hMod : (value + (align - value % align)) % align = 0 := by
          have hDiv := Int.mul_ediv_add_emod value align
          have hEqMul : value + (align - value % align) = align * (value / align + 1) := by
            rw [Int.mul_add, Int.mul_one]
            omega
          rw [hEqMul, Int.mul_emod_right]
        exact ⟨hVal, hAlign, hLim, by omega, by omega, hMod, by omega⟩
      · cases h

theorem alignUpCheckedRefusesZeroAlign (value limit : Int) :
    alignUpChecked value 0 limit = (false, 0) := by
  unfold alignUpChecked
  simp

theorem alignUpCheckedPositiveWitness :
    alignUpChecked 256 256 1024 = (true, 256) ∧
    alignUpChecked abiUvRawMaxBytes abiPortableUniformAlign 1024 = (true, abiUvAlignedStride256) := by
  decide

theorem alignUpCheckedDropLimit1023 :
    alignUpChecked 1023 16 1023 = (false, 0) := by
  decide

-- ============================================================================
-- 2. `checked_record_offset` (`SWB5-011`, `SWB5-121`)
-- ============================================================================

def checkedRecordOffset (base index stride recordLen cap : Int) : Bool × Int :=
  if base < 0 || index < 0 || recordLen ≤ 0 || stride < recordLen || cap < 0 || base > cap then
    (false, 0)
  else
    let remAfterBase := cap - base
    if recordLen > remAfterBase then
      (false, 0)
    else
      let availForStep := remAfterBase - recordLen
      if index ≤ availForStep / stride then
        (true, base + index * stride)
      else
        (false, 0)

theorem checkedRecordOffsetSound (base index stride recordLen cap offset : Int)
    (h : checkedRecordOffset base index stride recordLen cap = (true, offset)) :
    0 ≤ base ∧ 0 ≤ index ∧ 1 ≤ recordLen ∧ recordLen ≤ stride ∧
    offset = base + index * stride ∧ base ≤ offset ∧ offset + recordLen ≤ cap := by
  unfold checkedRecordOffset at h
  split at h
  · cases h
  · rename_i h1
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at h1
    dsimp only at h
    split at h
    · cases h
    · rename_i h2
      split at h
      · rename_i h3
        injection h with _ hEq
        have hBase : 0 ≤ base := by omega
        have hIdx : 0 ≤ index := by omega
        have hRec : 1 ≤ recordLen := by omega
        have hStride : recordLen ≤ stride := by omega
        have hMulLe : stride * index ≤ stride * ((cap - base - recordLen) / stride) :=
          Int.mul_le_mul_of_nonneg_left h3 (by omega)
        have hE : stride * ((cap - base - recordLen) / stride) + (cap - base - recordLen) % stride =
            cap - base - recordLen := Int.mul_ediv_add_emod (cap - base - recordLen) stride
        have hModNonneg : 0 ≤ (cap - base - recordLen) % stride :=
          Int.emod_nonneg (cap - base - recordLen) (by omega)
        have hComm : index * stride = stride * index := Int.mul_comm index stride
        have hStepLe : index * stride ≤ cap - base - recordLen := by
          rw [hComm]
          omega
        have hStepNonneg : 0 ≤ index * stride := Int.mul_nonneg hIdx (by omega)
        exact ⟨hBase, hIdx, hRec, hStride, hEq.symm, by omega, by omega⟩
      · cases h

theorem checkedRecordOffsetWitnessAndDrops :
    checkedRecordOffset 0 1 256 256 512 = (true, 256) ∧
    checkedRecordOffset 0 1 256 256 511 = (false, 0) ∧
    checkedRecordOffset 0 13 abiUvEntryBytes abiUvEntryBytes abiUvRawMaxBytes = (true, 624) ∧
    checkedRecordOffset 0 14 abiUvEntryBytes abiUvEntryBytes abiUvRawMaxBytes = (false, 0) := by
  decide

-- ============================================================================
-- 3. `owns_disjoint_slice` (`SWB5-023`, `SWB5-027`, `SWB5-028`)
-- ============================================================================

def ownsDisjointSlice (activeGen ownerAGen ownerBGen offsetA lenA offsetB lenB cap : Int) : Bool :=
  decide (1 ≤ activeGen) &&
  decide (ownerAGen = activeGen) &&
  decide (ownerBGen = activeGen) &&
  decide (0 ≤ cap) &&
  decide (0 ≤ offsetA) &&
  decide (1 ≤ lenA) &&
  decide (0 ≤ offsetB) &&
  decide (1 ≤ lenB) &&
  decide (offsetA ≤ cap) &&
  decide (lenA ≤ cap - offsetA) &&
  decide (offsetB ≤ cap) &&
  decide (lenB ≤ cap - offsetB) &&
  (decide (offsetA + lenA ≤ offsetB) || decide (offsetB + lenB ≤ offsetA))

theorem ownsDisjointSliceSound
    (activeGen ownerAGen ownerBGen offsetA lenA offsetB lenB cap : Int)
    (h : ownsDisjointSlice activeGen ownerAGen ownerBGen offsetA lenA offsetB lenB cap = true) :
    1 ≤ activeGen ∧ ownerAGen = activeGen ∧ ownerBGen = activeGen ∧
    offsetA + lenA ≤ cap ∧ offsetB + lenB ≤ cap ∧
    (offsetA + lenA ≤ offsetB ∨ offsetB + lenB ≤ offsetA) := by
  unfold ownsDisjointSlice at h
  simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
  rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, h10⟩, _⟩, h12⟩, hDisj⟩
  exact ⟨h1, h2, h3, by omega, by omega, hDisj⟩

theorem ownsDisjointSliceRefusesOverlap
    (activeGen ownerAGen ownerBGen offsetA lenA offsetB lenB cap : Int)
    (hOverlap : offsetB < offsetA + lenA ∧ offsetA < offsetB + lenB) :
    ownsDisjointSlice activeGen ownerAGen ownerBGen offsetA lenA offsetB lenB cap = false := by
  unfold ownsDisjointSlice
  have h1 : ¬ (offsetA + lenA ≤ offsetB) := by omega
  have h2 : ¬ (offsetB + lenB ≤ offsetA) := by omega
  simp [h1, h2]

theorem ownsDisjointSliceWitnessAndDrops :
    ownsDisjointSlice 1 1 1 0 16 16 16 64 = true ∧
    ownsDisjointSlice 1 1 1 0 16 15 16 64 = false ∧
    ownsDisjointSlice 2 1 2 0 16 16 16 64 = false ∧
    ownsDisjointSlice 1 1 1 0 16 16 16 31 = false := by
  decide

-- ============================================================================
-- 4. `fits_byte_budget` (`SWB5-023`, `SWB5-047`)
-- ============================================================================

def fitsByteBudget (used requested limit : Int) : Bool :=
  decide (0 ≤ used) &&
  decide (0 ≤ requested) &&
  decide (0 ≤ limit) &&
  decide (used ≤ limit) &&
  decide (requested ≤ limit - used)

theorem fitsByteBudgetIff (used requested limit : Int) :
    fitsByteBudget used requested limit = true ↔
    (0 ≤ used ∧ 0 ≤ requested ∧ 0 ≤ limit ∧ used + requested ≤ limit) := by
  unfold fitsByteBudget
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  omega

theorem fitsByteBudgetWitnessAndDrops :
    fitsByteBudget 256 256 512 = true ∧
    fitsByteBudget 256 257 512 = false ∧
    fitsByteBudget (-1) 256 512 = false ∧
    fitsByteBudget 15 1 abiMaxFragmentUnits = true ∧
    fitsByteBudget 16 1 abiMaxFragmentUnits = false := by
  decide

-- ============================================================================
-- 5. `graph_admissible` (`SWB5-061`, `SWB5-062`, `SWB5-063`, `SWB5-072`)
-- ============================================================================

def graphAdmissible
    (profileSupported : Bool) (activeGen targetGen : Int)
    (msaaEnabled hasFinalResolve keepsMsaaDepth ssaoEnabled ssaoSingleSampleReplay : Bool)
    (opaqueOrder snapshotResolveOrder foregroundOrder finalResolveOrder postOrder : Int)
    (producersCompatible acyclic distinctWriteAttachments hasRwFeedback : Bool) : Bool :=
  profileSupported &&
  decide (1 ≤ activeGen) &&
  decide (targetGen = activeGen) &&
  decide (0 ≤ opaqueOrder) &&
  decide (opaqueOrder < snapshotResolveOrder) &&
  decide (snapshotResolveOrder < foregroundOrder) &&
  decide (foregroundOrder < finalResolveOrder) &&
  decide (finalResolveOrder < postOrder) &&
  (!msaaEnabled || (hasFinalResolve && keepsMsaaDepth)) &&
  (!ssaoEnabled || ssaoSingleSampleReplay) &&
  producersCompatible &&
  acyclic &&
  distinctWriteAttachments &&
  !hasRwFeedback

theorem graphAdmissibleSound
    (profileSupported : Bool) (activeGen targetGen : Int)
    (msaaEnabled hasFinalResolve keepsMsaaDepth ssaoEnabled ssaoSingleSampleReplay : Bool)
    (opaqueOrder snapshotResolveOrder foregroundOrder finalResolveOrder postOrder : Int)
    (producersCompatible acyclic distinctWriteAttachments hasRwFeedback : Bool)
    (h : graphAdmissible profileSupported activeGen targetGen msaaEnabled hasFinalResolve
      keepsMsaaDepth ssaoEnabled ssaoSingleSampleReplay opaqueOrder snapshotResolveOrder
      foregroundOrder finalResolveOrder postOrder producersCompatible acyclic
      distinctWriteAttachments hasRwFeedback = true) :
    profileSupported = true ∧ targetGen = activeGen ∧ 1 ≤ activeGen ∧
    opaqueOrder < postOrder ∧ finalResolveOrder < postOrder ∧
    (msaaEnabled = true → hasFinalResolve = true ∧ keepsMsaaDepth = true) ∧
    (ssaoEnabled = true → ssaoSingleSampleReplay = true) ∧
    producersCompatible = true ∧ acyclic = true ∧
    distinctWriteAttachments = true ∧ hasRwFeedback = false := by
  unfold graphAdmissible at h
  simp only [Bool.and_eq_true, Bool.or_eq_true, Bool.not_eq_true', decide_eq_true_eq] at h
  rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨hProf, hGenPos⟩, hGenEq⟩, _⟩, hO1⟩, hO2⟩, hO3⟩, hO4⟩, hMsaa⟩, hSsao⟩, hProd⟩, hAcyc⟩, hDist⟩, hFb⟩
  refine ⟨hProf, hGenEq, hGenPos, by omega, hO4, ?_, ?_, hProd, hAcyc, hDist, hFb⟩
  · intro hm
    rcases hMsaa with hF | ⟨hR, hD⟩
    · rw [hm] at hF; cases hF
    · exact ⟨hR, hD⟩
  · intro hs
    rcases hSsao with hF | hS
    · rw [hs] at hF; cases hF
    · exact hS

theorem graphAdmissibleRefusesFeedback
    (profileSupported : Bool) (activeGen targetGen : Int)
    (msaaEnabled hasFinalResolve keepsMsaaDepth ssaoEnabled ssaoSingleSampleReplay : Bool)
    (opaqueOrder snapshotResolveOrder foregroundOrder finalResolveOrder postOrder : Int)
    (producersCompatible acyclic distinctWriteAttachments : Bool) :
    graphAdmissible profileSupported activeGen targetGen msaaEnabled hasFinalResolve
      keepsMsaaDepth ssaoEnabled ssaoSingleSampleReplay opaqueOrder snapshotResolveOrder
      foregroundOrder finalResolveOrder postOrder producersCompatible acyclic
      distinctWriteAttachments true = false := by
  simp [graphAdmissible]

theorem graphAdmissibleWitnessAndDrops :
    graphAdmissible true 1 1 true true true true true 0 1 2 3 4 true true true false = true ∧
    graphAdmissible true 1 1 true false true true true 0 1 2 3 4 true true true false = false ∧
    graphAdmissible true 1 1 true true true true true 0 1 2 3 4 true true true true = false := by
  decide

-- ============================================================================
-- 6. `capture_identity_equal` (`SWB5-068`)
-- ============================================================================

def captureIdentityEqual
    (lhsAsset lhsProfile lhsFixture lhsClip lhsSampleNum lhsSampleDen lhsSceneSetup lhsColorProfile
     rhsAsset rhsProfile rhsFixture rhsClip rhsSampleNum rhsSampleDen rhsSceneSetup rhsColorProfile : Int) : Bool :=
  decide (1 ≤ lhsAsset) &&
  decide (1 ≤ lhsProfile) &&
  decide (1 ≤ lhsFixture) &&
  decide (0 ≤ lhsClip) &&
  decide (0 ≤ lhsSampleNum) &&
  decide (1 ≤ lhsSampleDen) &&
  decide (1 ≤ lhsSceneSetup) &&
  decide (1 ≤ lhsColorProfile) &&
  decide (lhsAsset = rhsAsset) &&
  decide (lhsProfile = rhsProfile) &&
  decide (lhsFixture = rhsFixture) &&
  decide (lhsClip = rhsClip) &&
  decide (lhsSampleNum = rhsSampleNum) &&
  decide (lhsSampleDen = rhsSampleDen) &&
  decide (lhsSceneSetup = rhsSceneSetup) &&
  decide (lhsColorProfile = rhsColorProfile)

theorem captureIdentityEqualSound
    (lhsAsset lhsProfile lhsFixture lhsClip lhsSampleNum lhsSampleDen lhsSceneSetup lhsColorProfile
     rhsAsset rhsProfile rhsFixture rhsClip rhsSampleNum rhsSampleDen rhsSceneSetup rhsColorProfile : Int)
    (h : captureIdentityEqual lhsAsset lhsProfile lhsFixture lhsClip lhsSampleNum lhsSampleDen
      lhsSceneSetup lhsColorProfile rhsAsset rhsProfile rhsFixture rhsClip rhsSampleNum
      rhsSampleDen rhsSceneSetup rhsColorProfile = true) :
    1 ≤ lhsSampleDen ∧
    lhsAsset = rhsAsset ∧ lhsProfile = rhsProfile ∧ lhsFixture = rhsFixture ∧
    lhsClip = rhsClip ∧ lhsSampleNum = rhsSampleNum ∧ lhsSampleDen = rhsSampleDen ∧
    lhsSceneSetup = rhsSceneSetup ∧ lhsColorProfile = rhsColorProfile := by
  unfold captureIdentityEqual at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨_, _⟩, _⟩, _⟩, _⟩, hDen⟩, _⟩, _⟩, hA⟩, hP⟩, hF⟩, hC⟩, hN⟩, hD⟩, hS⟩, hCP⟩
  exact ⟨hDen, hA, hP, hF, hC, hN, hD, hS, hCP⟩

theorem captureIdentityEqualWitnessAndDrops :
    captureIdentityEqual 101 201 301 1 12 24 401 501 101 201 301 1 12 24 401 501 = true ∧
    captureIdentityEqual 101 201 301 1 12 24 401 501 101 201 301 2 12 24 401 501 = false ∧
    captureIdentityEqual 101 201 301 1 12 24 401 501 101 201 301 1 13 24 401 501 = false ∧
    captureIdentityEqual 101 201 301 1 12 24 401 501 102 201 301 1 12 24 401 501 = false ∧
    captureIdentityEqual 101 201 301 1 12 24 401 501 101 201 301 1 12 24 401 502 = false := by
  decide

-- ============================================================================
-- 7. `generation_equal` (`SWB5-045`, `SWB5-072`, `SWB5-084`)
-- ============================================================================

def generationEqual (activeGen handleGen : Int) : Bool :=
  decide (1 ≤ activeGen) && decide (handleGen = activeGen)

theorem generationEqualIff (activeGen handleGen : Int) :
    generationEqual activeGen handleGen = true ↔ (1 ≤ activeGen ∧ handleGen = activeGen) := by
  unfold generationEqual
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem generationEqualRefusesPreceding (activeGen : Int) :
    generationEqual activeGen (activeGen - 1) = false := by
  unfold generationEqual
  have hNe : ¬ (activeGen - 1 = activeGen) := by omega
  simp [hNe]

-- ============================================================================
-- 8. `can_attach_evidence` (`SWB5-127`)
-- ============================================================================

def canAttachEvidence
    (candidateTreeId receiptTreeId expectedScope receiptScope
     observedVerdict claimedVerdict observedTier claimedTier : Int) : Bool :=
  decide (1 ≤ candidateTreeId) &&
  decide (receiptTreeId = candidateTreeId) &&
  decide (1 ≤ expectedScope) &&
  decide (expectedScope ≤ 3) &&
  decide (receiptScope = expectedScope) &&
  decide (0 ≤ observedVerdict) &&
  decide (observedVerdict ≤ 9) &&
  decide (claimedVerdict = observedVerdict) &&
  decide (0 ≤ observedTier) &&
  decide (observedTier ≤ 3) &&
  decide (0 ≤ claimedTier) &&
  decide (claimedTier ≤ observedTier) &&
  (decide (claimedVerdict ≠ 0) || decide (2 ≤ observedTier))

theorem canAttachEvidenceSound
    (candidateTreeId receiptTreeId expectedScope receiptScope
     observedVerdict claimedVerdict observedTier claimedTier : Int)
    (h : canAttachEvidence candidateTreeId receiptTreeId expectedScope receiptScope
      observedVerdict claimedVerdict observedTier claimedTier = true) :
    receiptTreeId = candidateTreeId ∧
    receiptScope = expectedScope ∧
    claimedVerdict = observedVerdict ∧
    0 ≤ observedVerdict ∧ observedVerdict ≤ 9 ∧
    claimedTier ≤ observedTier ∧
    (claimedVerdict = 0 → 2 ≤ observedTier) := by
  unfold canAttachEvidence at h
  simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
  rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨_, hTree⟩, _⟩, _⟩, hScope⟩, hV0⟩, hV9⟩, hVeq⟩, _⟩, _⟩, _⟩, hTier⟩, hProved⟩
  refine ⟨hTree, hScope, hVeq, hV0, hV9, hTier, ?_⟩
  intro hZero
  rcases hProved with hNe | hGe
  · exact absurd hZero hNe
  · exact hGe

theorem canAttachEvidenceRefusesTierUpgrade
    (candidateTreeId receiptTreeId expectedScope receiptScope
     observedVerdict claimedVerdict observedTier claimedTier : Int)
    (hUp : observedTier < claimedTier) :
    canAttachEvidence candidateTreeId receiptTreeId expectedScope receiptScope
      observedVerdict claimedVerdict observedTier claimedTier = false := by
  unfold canAttachEvidence
  have hNot : ¬ (claimedTier ≤ observedTier) := by omega
  simp [hNot]

theorem canAttachEvidenceWitnessAndDrops :
    canAttachEvidence 1001 1001 1 1 1 1 1 1 = true ∧
    canAttachEvidence 1001 1002 1 1 1 1 1 1 = false ∧
    canAttachEvidence 1001 1001 1 1 1 1 1 3 = false ∧
    canAttachEvidence 1001 1001 2 1 1 1 1 1 = false ∧
    canAttachEvidence 1001 1001 1 1 6 1 1 1 = false := by
  decide

end JenevelleV5
