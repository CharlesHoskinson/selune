/-!
  Pure Mathematical & Policy Kernel Lemmas for Jenevelle v4 (`spec/JenevelleV4Kernels.lean`).

  Mirrors the honest scoping of `spec/JenevelleV3Kernels.lean`:
  - Pure Lean 4.35.0 Core (ZERO external imports, ZERO `omega` runtime hooks,
    ZERO `sorry`, ZERO custom axioms, ZERO `native_decide`). Every theorem
    depends only on Lean's standard logical axioms (at most `[propext]`).
  - Covers pure arithmetic and policy predicates aligned parameter-for-parameter
    with `libs/jenevelle/v4_proofs/v4_kernels.mbt`, `v4_scene/predicates.mbt`,
    `v4_render/staging_fencing.mbt`, `v4_gltf/bounds.mbt`, `v4_review/predicates.mbt`,
    and `v4_publish/cas_predicates.mbt`.
  - Scope & Honesty Boundary:
    * All 14 Quint state-machine models are proved directly via genuine
      `quint_module` + Veil 2.0 `holds%` reachable-state theorems in
      `spec/jenevelle_v4_model_proofs.lean` (`spec/jenevelle_v4/*_proofs.lean`).
    * Production MoonBit implementation rows (`scope implementation`) in
      `openspec/changes/jenevelle-v4/obligations_v4.mars` remain `status open`
      (backed honestly by L2 dual-prelude `moon prove` kernels and L0 executable
      checks, NOT claimed as L3 implementation-proved by these standalone lemmas).
-/

namespace JenevelleV4

-- ============================================================================
-- Constants (exact match to production v4 MoonBit predicates)
-- ============================================================================

def blendDuration : Nat := 4
def workerQueueCap : Nat := 4
def backendWebGPU : Nat := 1
def backendWebGL2 : Nat := 2
def backendStaticStep : Nat := 3
def leaseFree : Nat := 0
def leaseWriting : Nat := 1
def leasePublished : Nat := 2
def actionBeginWrite : Nat := 0
def actionPublish : Nat := 1
def actionProducerWrite : Nat := 2
def actionConsumerRetire : Nat := 3
def maxSliceAlign : Nat := 65536
def glbHeaderAndJsonHdr : Nat := 20
def glbBinHdr : Nat := 8
def glbMagic : Nat := 1179937895
def glbVersion : Nat := 2
def stagePolish : Nat := 3

-- ============================================================================
-- 1. Scene Graph Topology & Revision Policy (`v4_scene/predicates.mbt`)
-- ============================================================================

def sceneEditAdmits (nodeCount parentOrder childOrder : Nat) : Bool :=
  decide (0 < nodeCount) &&
  decide (parentOrder < nodeCount) &&
  decide (childOrder < nodeCount) &&
  decide (parentOrder < childOrder)

def sceneGraphStep (nodeCount parentOrder childOrder rev : Nat) : Nat :=
  if sceneEditAdmits nodeCount parentOrder childOrder then rev + 1 else rev

theorem topoStepAcyclic (nodeCount parentOrder childOrder : Nat)
    (hOrder : parentOrder < childOrder)
    (hBound : childOrder < nodeCount) :
    parentOrder < nodeCount ∧ parentOrder ≠ childOrder :=
  ⟨Nat.lt_trans hOrder hBound, Nat.ne_of_lt hOrder⟩

theorem sceneGraphAdmitsAdvances (nodeCount parentOrder childOrder rev : Nat)
    (hOrder : parentOrder < childOrder)
    (hBound : childOrder < nodeCount) :
    rev < sceneGraphStep nodeCount parentOrder childOrder rev ∧
    sceneGraphStep nodeCount parentOrder childOrder rev = rev + 1 := by
  have hParent : parentOrder < nodeCount := Nat.lt_trans hOrder hBound
  have hPos : 0 < nodeCount := Nat.lt_of_le_of_lt (Nat.zero_le _) hBound
  unfold sceneGraphStep sceneEditAdmits
  simp [hPos, hParent, hBound, hOrder]

theorem sceneGraphRefusesInvalid (nodeCount parentOrder childOrder rev : Nat)
    (hInvalid : nodeCount = 0 ∨ nodeCount ≤ parentOrder ∨
      nodeCount ≤ childOrder ∨ childOrder ≤ parentOrder) :
    sceneGraphStep nodeCount parentOrder childOrder rev = rev := by
  unfold sceneGraphStep sceneEditAdmits
  rcases hInvalid with h | h | h | h
  · subst h; simp
  · have hNot : ¬ (parentOrder < nodeCount) := Nat.not_lt_of_ge h
    simp [hNot]
  · have hNot : ¬ (childOrder < nodeCount) := Nat.not_lt_of_ge h
    simp [hNot]
  · have hNot : ¬ (parentOrder < childOrder) := Nat.not_lt_of_ge h
    simp [hNot]

-- ============================================================================
-- 2. Animation Transition Policy (`v4_scene/predicates.mbt`)
-- ============================================================================

def finishAnimTransition (guardOpen : Bool) (blendStep : Nat) : Nat :=
  if guardOpen && decide (blendStep = blendDuration) then 1 else 0

theorem animTransitionValid (guardOpen : Bool) (blendStep : Nat)
    (hGuard : guardOpen = true)
    (hSchedule : blendStep = blendDuration) :
    finishAnimTransition guardOpen blendStep = 1 := by
  subst hGuard; subst hSchedule
  simp [finishAnimTransition, blendDuration]

theorem animTransitionRefusesInvalid (guardOpen : Bool) (blendStep : Nat)
    (hInvalid : guardOpen = false ∨ blendStep ≠ blendDuration) :
    finishAnimTransition guardOpen blendStep = 0 := by
  rcases hInvalid with h | h <;> simp [finishAnimTransition, h]

-- ============================================================================
-- 3. Staged Slice & Slab Subslice Bounds (`v4_render/staging_fencing.mbt`)
--    Matches exact `1 <= align <= 65536` guard from `staging_fencing.mbt:20-21`
--    and `v4_proofs/v4_kernels.mbt:83`.
-- ============================================================================

def sliceFits (capacity offset count align : Nat) : Bool :=
  decide (0 < align) &&
  decide (align ≤ maxSliceAlign) &&
  decide (offset ≤ capacity) &&
  decide (count ≤ capacity - offset) &&
  decide (offset % align = 0)

def slabSubsliceFits (memBytes baseOff relOff byteLen align : Nat) : Bool :=
  decide (0 < align) &&
  decide (align ≤ maxSliceAlign) &&
  decide (baseOff ≤ memBytes) &&
  decide (relOff ≤ memBytes - baseOff) &&
  decide (byteLen ≤ memBytes - baseOff - relOff) &&
  decide (baseOff % align = 0) &&
  decide (relOff % align = 0)

theorem sliceFitsEndBound (capacity offset count : Nat)
    (hOffset : offset ≤ capacity)
    (hCount : count ≤ capacity - offset) :
    offset + count ≤ capacity := by
  have h := Nat.add_le_add_left hCount offset
  rwa [Nat.add_sub_of_le hOffset] at h

theorem sliceFitsSound (capacity offset count align : Nat)
    (hFits : sliceFits capacity offset count align = true) :
    0 < align ∧ align ≤ maxSliceAlign ∧
    offset + count ≤ capacity ∧ offset % align = 0 := by
  unfold sliceFits at hFits
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hFits
  rcases hFits with ⟨⟨⟨⟨hPos, hMax⟩, hOff⟩, hCnt⟩, hMod⟩
  exact ⟨hPos, hMax, sliceFitsEndBound capacity offset count hOff hCnt, hMod⟩

theorem sliceFitsRefusesInvalid (capacity offset count align : Nat)
    (hInvalid : align = 0 ∨ maxSliceAlign < align ∨
      capacity < offset + count ∨ offset % align ≠ 0) :
    sliceFits capacity offset count align = false := by
  cases h : sliceFits capacity offset count align with
  | false => rfl
  | true =>
    have hs := sliceFitsSound capacity offset count align h
    rcases hs with ⟨hPos, hMax, hEnd, hMod⟩
    rcases hInvalid with h0 | hHi | hOver | hUnaligned
    · rw [h0] at hPos; exact absurd hPos (Nat.lt_irrefl 0)
    · exact absurd hHi (Nat.not_lt_of_ge hMax)
    · exact absurd hOver (Nat.not_lt_of_ge hEnd)
    · exact absurd hMod hUnaligned

theorem sliceFits_refuses_align_65537 :
    sliceFits 8 0 1 65537 = false := rfl

theorem slabSubsliceSound (memBytes baseOff relOff byteLen align : Nat)
    (hFits : slabSubsliceFits memBytes baseOff relOff byteLen align = true) :
    0 < align ∧ align ≤ maxSliceAlign ∧
    baseOff + relOff + byteLen ≤ memBytes ∧
    baseOff % align = 0 ∧ relOff % align = 0 := by
  unfold slabSubsliceFits at hFits
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hFits
  rcases hFits with ⟨⟨⟨⟨⟨⟨hPos, hMax⟩, hBase⟩, hRel⟩, hLen⟩, hA1⟩, hA2⟩
  have h1 : baseOff + relOff ≤ memBytes := by
    have h := Nat.add_le_add_left hRel baseOff
    rwa [Nat.add_sub_of_le hBase] at h
  have hLen' : byteLen ≤ memBytes - (baseOff + relOff) := by
    rwa [Nat.sub_sub] at hLen
  have h2 : baseOff + relOff + byteLen ≤ memBytes := by
    have h := Nat.add_le_add_left hLen' (baseOff + relOff)
    rwa [Nat.add_sub_of_le h1] at h
  exact ⟨hPos, hMax, h2, hA1, hA2⟩

-- ============================================================================
-- 4. Worker Ticket Reply Admission (`v4_render/worker_tickets.mbt`)
-- ============================================================================

def workerReplyAdmit (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) : Bool :=
  decide (replyGen = activeGen) &&
  decide (replyRev = activeRev) &&
  (!cancelled) &&
  decide (0 < outstanding)

def settleWorkerReply (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) : Nat :=
  if workerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled
  then outstanding - 1
  else outstanding

theorem workerReplyValid (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool)
    (hGen : replyGen = activeGen)
    (hRev : replyRev = activeRev)
    (hNotCancelled : cancelled = false)
    (hPositive : 0 < outstanding)
    (hBounded : outstanding ≤ workerQueueCap) :
    settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
    settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap := by
  subst hGen; subst hRev; subst hNotCancelled
  unfold settleWorkerReply workerReplyAdmit
  simp [hPositive]
  have hSubLt : outstanding - 1 < outstanding := Nat.sub_lt hPositive Nat.zero_lt_one
  exact ⟨hSubLt, Nat.lt_of_lt_of_le hSubLt hBounded⟩

theorem workerReplyRefusesStale
    (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool)
    (hStale : replyGen ≠ activeGen ∨ replyRev ≠ activeRev ∨
      cancelled = true ∨ outstanding = 0) :
    workerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled = false := by
  cases h : workerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled with
  | false => rfl
  | true =>
    unfold workerReplyAdmit at h
    simp only [Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq] at h
    rcases h with ⟨⟨⟨hG, hR⟩, hC⟩, hPos⟩
    rcases hStale with hs | hs | hs | hs
    · exact absurd hG hs
    · exact absurd hR hs
    · rw [hs] at hC; cases hC
    · rw [hs] at hPos; exact absurd hPos (Nat.lt_irrefl 0)

-- ============================================================================
-- 5. Renderer Backend Ordered Fallback (`v4_render/backend_recovery.mbt`)
--    Covers ALL 3 ordered branches: WebGPU -> WebGL2 -> StaticStep.
-- ============================================================================

def boolToFlag (b : Bool) : Nat :=
  if b then 1 else 0

def selectBackend (webgpuAvail webgl2Avail : Bool) : Nat :=
  if webgpuAvail then backendWebGPU
  else if webgl2Avail then backendWebGL2
  else backendStaticStep

def v4BackendSelectFlag (wgpuFlag wgl2Flag : Nat) : Nat :=
  if wgpuFlag = 1 then backendWebGPU
  else if wgl2Flag = 1 then backendWebGL2
  else backendStaticStep

theorem backendSelectAllBranches (webgpuAvail webgl2Avail : Bool) :
    v4BackendSelectFlag (boolToFlag webgpuAvail) (boolToFlag webgl2Avail) =
      selectBackend webgpuAvail webgl2Avail ∧
    (webgpuAvail = true → selectBackend webgpuAvail webgl2Avail = backendWebGPU) ∧
    (webgpuAvail = false → webgl2Avail = true → selectBackend webgpuAvail webgl2Avail = backendWebGL2) ∧
    (webgpuAvail = false → webgl2Avail = false → selectBackend webgpuAvail webgl2Avail = backendStaticStep) ∧
    (backendWebGPU ≤ selectBackend webgpuAvail webgl2Avail ∧
      selectBackend webgpuAvail webgl2Avail ≤ backendStaticStep) := by
  cases webgpuAvail <;> cases webgl2Avail <;> decide

-- ============================================================================
-- 6. Renderer Recovery & Handle Generation (`v4_render/frame_envelope.mbt`)
-- ============================================================================

def recoverContext (oldGen snapRev snapFrame : Nat) (contextLost : Bool) : Nat × Nat × Nat :=
  if contextLost then (oldGen + 1, snapRev, snapFrame) else (oldGen, snapRev, snapFrame)

theorem contextRecoveryPreservesSnapshot (oldGen snapRev snapFrame : Nat) (contextLost : Bool)
    (hLost : contextLost = true) :
    oldGen < (recoverContext oldGen snapRev snapFrame contextLost).1 ∧
    (recoverContext oldGen snapRev snapFrame contextLost).2.1 = snapRev ∧
    (recoverContext oldGen snapRev snapFrame contextLost).2.2 = snapFrame := by
  subst hLost
  simp [recoverContext]

def handleGenAdmit (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool) : Bool :=
  deviceLive && envelopeValid && decide (handleGen = activeGen)

theorem handleGenRefusesInvalid (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool)
    (hInvalid : deviceLive = false ∨ envelopeValid = false ∨ handleGen ≠ activeGen) :
    handleGenAdmit activeGen handleGen deviceLive envelopeValid = false := by
  rcases hInvalid with h | h | h <;> simp [handleGenAdmit, h]

-- ============================================================================
-- 7. Arena Lease Transition Policy (`v4_render/staging_fencing.mbt`)
-- ============================================================================

def leaseTransition (state arenaGen leaseGen actionKind : Nat) : Bool × Nat :=
  if actionKind = actionBeginWrite then
    if state = leaseFree then (true, leaseWriting) else (false, state)
  else if actionKind = actionPublish then
    if state = leaseWriting && decide (leaseGen = arenaGen) then (true, leasePublished) else (false, state)
  else if actionKind = actionProducerWrite then
    if state = leaseWriting && decide (leaseGen = arenaGen) then (true, leaseWriting) else (false, state)
  else if state = leasePublished && decide (leaseGen = arenaGen) then
    (true, leaseFree)
  else
    (false, state)

theorem leaseLifecycleSound (arenaGen : Nat) :
    leaseTransition leaseFree arenaGen arenaGen actionBeginWrite = (true, leaseWriting) ∧
    leaseTransition leaseWriting arenaGen arenaGen actionPublish = (true, leasePublished) ∧
    leaseTransition leasePublished arenaGen arenaGen actionProducerWrite = (false, leasePublished) ∧
    leaseTransition leasePublished arenaGen arenaGen actionConsumerRetire = (true, leaseFree) := by
  simp [leaseTransition, actionBeginWrite, actionPublish, actionProducerWrite,
    actionConsumerRetire, leaseFree, leaseWriting, leasePublished]

theorem leaseRetireRefusesStaleGen (arenaGen leaseGen : Nat)
    (hStale : leaseGen ≠ arenaGen) :
    leaseTransition leasePublished arenaGen leaseGen actionConsumerRetire = (false, leasePublished) := by
  simp [leaseTransition, actionBeginWrite, actionPublish, actionProducerWrite,
    actionConsumerRetire, leasePublished, hStale]

-- ============================================================================
-- 8. GLB Envelope & Accessor Span Bounds (`v4_gltf/bounds.mbt`)
-- ============================================================================

def glbHeaderValid (magic version declaredLen actualLen : Nat) : Bool :=
  decide (magic = glbMagic) &&
  decide (version = glbVersion) &&
  decide (glbHeaderAndJsonHdr ≤ declaredLen) &&
  decide (declaredLen = actualLen) &&
  decide (declaredLen % 4 = 0)

theorem glbHeaderRefusesInvalid (magic version declaredLen actualLen : Nat)
    (hBadHeader : magic ≠ glbMagic ∨ version ≠ glbVersion ∨
      declaredLen ≠ actualLen ∨ declaredLen < glbHeaderAndJsonHdr ∨ declaredLen % 4 ≠ 0) :
    glbHeaderValid magic version declaredLen actualLen = false := by
  cases h : glbHeaderValid magic version declaredLen actualLen with
  | false => rfl
  | true =>
    unfold glbHeaderValid at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨⟨⟨hM, hV⟩, hMin⟩, hEq⟩, hAlign⟩
    rcases hBadHeader with hb | hb | hb | hb | hb
    · exact absurd hM hb
    · exact absurd hV hb
    · exact absurd hEq hb
    · exact absurd hb (Nat.not_lt_of_ge hMin)
    · exact absurd hAlign hb

theorem glbHeaderChunkExact (actualLen jsonLen binLen : Nat)
    (hMin : glbHeaderAndJsonHdr ≤ actualLen)
    (hJson : jsonLen ≤ actualLen - glbHeaderAndJsonHdr)
    (hRem : glbBinHdr ≤ actualLen - glbHeaderAndJsonHdr - jsonLen)
    (hBin : binLen = actualLen - glbHeaderAndJsonHdr - jsonLen - glbBinHdr) :
    glbHeaderAndJsonHdr + jsonLen + glbBinHdr + binLen = actualLen := by
  have h1 : glbHeaderAndJsonHdr + jsonLen ≤ actualLen := by
    have h := Nat.add_le_add_left hJson glbHeaderAndJsonHdr
    rwa [Nat.add_sub_of_le hMin] at h
  have hRem' : glbBinHdr ≤ actualLen - (glbHeaderAndJsonHdr + jsonLen) := by
    rwa [Nat.sub_sub] at hRem
  have h2 : glbHeaderAndJsonHdr + jsonLen + glbBinHdr ≤ actualLen := by
    have h := Nat.add_le_add_left hRem' (glbHeaderAndJsonHdr + jsonLen)
    rwa [Nat.add_sub_of_le h1] at h
  have hBin' : binLen = actualLen - (glbHeaderAndJsonHdr + jsonLen + glbBinHdr) := by
    rw [hBin, Nat.sub_sub, Nat.sub_sub, Nat.add_assoc]
  rw [hBin', Nat.add_sub_of_le h2]

theorem glbAccessorSpanBound (viewLen offset steps stride elemSize : Nat)
    (hOffset : offset ≤ viewLen)
    (hElem : elemSize ≤ viewLen - offset)
    (hDivBound : steps ≤ (viewLen - offset - elemSize) / stride) :
    offset + steps * stride + elemSize ≤ viewLen := by
  have hMul : steps * stride ≤ ((viewLen - offset - elemSize) / stride) * stride :=
    Nat.mul_le_mul_right stride hDivBound
  have hDivMul : ((viewLen - offset - elemSize) / stride) * stride ≤ viewLen - offset - elemSize := by
    rw [Nat.mul_comm]
    exact Nat.mul_div_le (viewLen - offset - elemSize) stride
  have hStepBound : steps * stride ≤ viewLen - offset - elemSize :=
    Nat.le_trans hMul hDivMul
  have hComm : offset + steps * stride + elemSize = offset + elemSize + steps * stride :=
    Nat.add_right_comm offset (steps * stride) elemSize
  rw [hComm]
  have hOE : offset + elemSize ≤ viewLen := by
    have h := Nat.add_le_add_left hElem offset
    rwa [Nat.add_sub_of_le hOffset] at h
  have hStepBound' : steps * stride ≤ viewLen - (offset + elemSize) := by
    rwa [Nat.sub_sub] at hStepBound
  have hTotal := Nat.add_le_add_left hStepBound' (offset + elemSize)
  rwa [Nat.add_sub_of_le hOE] at hTotal

def accessorSpanFits (viewLen offset steps stride elemSize : Nat) : Bool :=
  decide (offset ≤ viewLen) &&
  decide (elemSize ≤ viewLen - offset) &&
  (decide (steps = 0) ||
    (decide (elemSize ≤ stride) &&
     decide (0 < stride) &&
     decide (steps ≤ (viewLen - offset - elemSize) / stride)))

theorem glbAccessorRefusesOverrun (viewLen offset steps stride elemSize : Nat)
    (hOverruns : viewLen < offset + steps * stride + elemSize) :
    accessorSpanFits viewLen offset steps stride elemSize = false := by
  cases h : accessorSpanFits viewLen offset steps stride elemSize with
  | false => rfl
  | true =>
    unfold accessorSpanFits at h
    simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨hOff, hElem⟩, hSteps | ⟨⟨_, _⟩, hDiv⟩⟩
    · have hDiv0 : steps ≤ (viewLen - offset - elemSize) / stride := by
        rw [hSteps]; exact Nat.zero_le _
      exact absurd hOverruns (Nat.not_lt_of_ge (glbAccessorSpanBound viewLen offset steps stride elemSize hOff hElem hDiv0))
    · exact absurd hOverruns (Nat.not_lt_of_ge (glbAccessorSpanBound viewLen offset steps stride elemSize hOff hElem hDiv))

-- ============================================================================
-- 9. Motion Review 12-Argument Identity, Stage Gate, Approval & Sampling
--    Matches exact 12-argument signature of `v4_review/predicates.mbt::v4_review_matches`.
-- ============================================================================

def reviewMatches
    (activeRev activeArt activeClip activeRateNum activeRateDen activeCriteria
     evRev evArt evClip evRateNum evRateDen evCriteria : Nat) : Bool :=
  decide (activeRev = evRev) &&
  decide (activeArt = evArt) &&
  decide (activeClip = evClip) &&
  decide (activeCriteria = evCriteria) &&
  decide (0 < activeRateNum) &&
  decide (0 < activeRateDen) &&
  decide (0 < evRateNum) &&
  decide (0 < evRateDen) &&
  decide (activeRateNum * evRateDen = evRateNum * activeRateDen)

theorem reviewIdentityRefusesMismatch
    (activeRev activeArt activeClip activeRateNum activeRateDen activeCriteria
     evRev evArt evClip evRateNum evRateDen evCriteria : Nat)
    (hMismatch :
      activeRev ≠ evRev ∨
      activeArt ≠ evArt ∨
      activeClip ≠ evClip ∨
      activeCriteria ≠ evCriteria ∨
      activeRateNum = 0 ∨ activeRateDen = 0 ∨
      evRateNum = 0 ∨ evRateDen = 0 ∨
      activeRateNum * evRateDen ≠ evRateNum * activeRateDen) :
    reviewMatches activeRev activeArt activeClip activeRateNum activeRateDen activeCriteria
      evRev evArt evClip evRateNum evRateDen evCriteria = false := by
  cases h : reviewMatches activeRev activeArt activeClip activeRateNum activeRateDen activeCriteria
      evRev evArt evClip evRateNum evRateDen evCriteria with
  | false => rfl
  | true =>
    unfold reviewMatches at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨hR, hA⟩, hC⟩, hCr⟩, hAN⟩, hAD⟩, hEN⟩, hED⟩, hRat⟩
    rcases hMismatch with hm | hm | hm | hm | hm | hm | hm | hm | hm
    · exact absurd hR hm
    · exact absurd hA hm
    · exact absurd hC hm
    · exact absurd hCr hm
    · rw [hm] at hAN; exact absurd hAN (Nat.lt_irrefl 0)
    · rw [hm] at hAD; exact absurd hAD (Nat.lt_irrefl 0)
    · rw [hm] at hEN; exact absurd hEN (Nat.lt_irrefl 0)
    · rw [hm] at hED; exact absurd hED (Nat.lt_irrefl 0)
    · exact absurd hRat hm

theorem reviewMatches_accepts_equiv_rational_rate :
    reviewMatches 2 10 1 24 1 3 2 10 1 48 2 3 = true := rfl

theorem reviewMatches_refuses_artifact_mismatch :
    reviewMatches 2 10 1 24 1 3 2 11 1 24 1 3 = false := rfl

def stageStepValid (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat) : Bool :=
  decide (currentStage < stagePolish) &&
  decide (targetStage = currentStage + 1) &&
  decide (metricsRev = curRev) &&
  decide (checklistRev = curRev) &&
  decide (humanRev = curRev)

theorem stageStepSound (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat)
    (hOk : stageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :
    currentStage < stagePolish ∧ targetStage = currentStage + 1 ∧
    metricsRev = curRev ∧ checklistRev = curRev ∧ humanRev = curRev := by
  unfold stageStepValid at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨⟨⟨hS, hT⟩, hM⟩, hC⟩, hH⟩
  exact ⟨hS, hT, hM, hC, hH⟩

def humanFinalApprovalValid (stage : Nat)
    (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool) : Bool :=
  decide (stage = stagePolish) &&
  evidenceMatches &&
  metricsPassed &&
  actorIsHuman &&
  actorNonempty &&
  capturesBound

theorem humanApprovalRequiresHumanActor (stage : Nat)
    (evidenceMatches metricsPassed actorNonempty capturesBound : Bool) :
    humanFinalApprovalValid stage evidenceMatches metricsPassed false actorNonempty capturesBound = false := by
  simp [humanFinalApprovalValid]

def rationalSampleValid (frameIndex frameCount rateNum rateDen : Nat) : Bool :=
  decide (0 < frameCount) &&
  decide (frameIndex < frameCount) &&
  decide (0 < rateNum) &&
  decide (0 < rateDen)

theorem captureSampleRefusesInvalid (frameIndex frameCount rateNum rateDen : Nat)
    (hOutOfBounds : frameCount ≤ frameIndex ∨ rateNum = 0 ∨ rateDen = 0) :
    rationalSampleValid frameIndex frameCount rateNum rateDen = false := by
  cases h : rationalSampleValid frameIndex frameCount rateNum rateDen with
  | false => rfl
  | true =>
    unfold rationalSampleValid at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨⟨_, hLt⟩, hN⟩, hD⟩
    rcases hOutOfBounds with hm | hm | hm
    · exact absurd hLt (Nat.not_lt_of_ge hm)
    · rw [hm] at hN; exact absurd hN (Nat.lt_irrefl 0)
    · rw [hm] at hD; exact absurd hD (Nat.lt_irrefl 0)

-- ============================================================================
-- 10. Authoring Job Settlement Policy (`job_settlement.qnt`)
-- ============================================================================

def settleAuthoringJob (activeEpoch activeAttempt resEpoch resAttempt : Nat)
    (alreadySettled : Bool) : Bool :=
  (!alreadySettled) &&
  decide (resEpoch = activeEpoch) &&
  decide (resAttempt = activeAttempt)

theorem jobSettlementRefusesStaleOrDuplicate
    (activeEpoch activeAttempt resEpoch resAttempt : Nat) (alreadySettled : Bool)
    (hBad : alreadySettled = true ∨ resEpoch ≠ activeEpoch ∨ resAttempt ≠ activeAttempt) :
    settleAuthoringJob activeEpoch activeAttempt resEpoch resAttempt alreadySettled = false := by
  rcases hBad with h | h | h <;> simp [settleAuthoringJob, h]

-- ============================================================================
-- 11. Publication Evidence, Revision-Ceiling CAS Arithmetic, & Hot-Reload
--     Pure arithmetic predicates matching `v4_publish/cas_predicates.mbt`.
--     Durable storage I/O and OPFS/IndexedDB effects remain outside Lean scope.
-- ============================================================================

def validationMatches (stagedPayload stagedScene valPayload valScene : Nat)
    (valPassed : Bool) : Bool :=
  valPassed && decide (valPayload = stagedPayload) && decide (valScene = stagedScene)

theorem pubEvidenceRefusesUnvalidated
    (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool)
    (hBad : valPassed = false ∨ valPayload ≠ stagedPayload ∨ valScene ≠ stagedScene) :
    validationMatches stagedPayload stagedScene valPayload valScene valPassed = false := by
  rcases hBad with h | h | h <;> simp [validationMatches, h]

def publishCasStep (activeRev ceiling expectedBase : Nat)
    (bytesVerified evidenceValid : Bool) : Nat :=
  if evidenceValid && bytesVerified && decide (expectedBase = activeRev) && decide (activeRev < ceiling)
  then activeRev + 1
  else activeRev

theorem publishCasStepBounded (activeRev ceiling expectedBase : Nat)
    (bytesVerified evidenceValid : Bool)
    (hUnderCeiling : activeRev < ceiling)
    (hBaseMatch : expectedBase = activeRev)
    (hVerified : bytesVerified = true)
    (hEvidence : evidenceValid = true) :
    activeRev < publishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
    publishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid = activeRev + 1 ∧
    publishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling := by
  subst hBaseMatch; subst hVerified; subst hEvidence
  unfold publishCasStep
  simp [hUnderCeiling]
  exact hUnderCeiling

def rollbackCasStep (activeRev ceiling expectedBase targetPriorRev : Nat)
    (bytesVerified authorityCurrent targetAdmitted : Bool) : Nat :=
  if authorityCurrent && targetAdmitted && bytesVerified &&
     decide (0 < activeRev) && decide (0 < targetPriorRev) &&
     decide (targetPriorRev ≤ activeRev) && decide (expectedBase = activeRev) &&
     decide (activeRev < ceiling)
  then activeRev + 1
  else activeRev

theorem rollbackCasStepBounded (activeRev ceiling expectedBase targetPriorRev : Nat)
    (bytesVerified authorityCurrent targetAdmitted : Bool)
    (hUnderCeiling : activeRev < ceiling)
    (hBaseMatch : expectedBase = activeRev)
    (hVerified : bytesVerified = true)
    (hPriorValid : 0 < targetPriorRev ∧ targetPriorRev ≤ activeRev)
    (hAuthority : authorityCurrent = true)
    (hAdmitted : targetAdmitted = true) :
    activeRev < rollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
    rollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted = activeRev + 1 ∧
    rollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling := by
  have hPosRev : 0 < activeRev := Nat.lt_of_lt_of_le hPriorValid.1 hPriorValid.2
  subst hBaseMatch; subst hVerified; subst hAuthority; subst hAdmitted
  unfold rollbackCasStep
  simp [hUnderCeiling, hPosRev, hPriorValid.1, hPriorValid.2]
  exact hUnderCeiling

def hotReloadActivates (currentTicket activeTicket incomingTicket : Nat)
    (digestVerified : Bool) : Bool :=
  decide (incomingTicket = currentTicket) &&
  decide (activeTicket ≤ incomingTicket) &&
  digestVerified

theorem hotReloadRefusesStaleOrUnverified
    (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool)
    (hBad : incomingTicket ≠ currentTicket ∨ incomingTicket < activeTicket ∨ digestVerified = false) :
    hotReloadActivates currentTicket activeTicket incomingTicket digestVerified = false := by
  cases h : hotReloadActivates currentTicket activeTicket incomingTicket digestVerified with
  | false => rfl
  | true =>
    unfold hotReloadActivates at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨hEq, hLe⟩, hVer⟩
    rcases hBad with hb | hb | hb
    · exact absurd hEq hb
    · exact absurd hb (Nat.not_lt_of_ge hLe)
    · rw [hb] at hVer; cases hVer

end JenevelleV4
