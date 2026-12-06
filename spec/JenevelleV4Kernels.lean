/-!
  Standalone Lean 4.35.0 Kernel Proofs, Positive Reachability Witnesses, and
  Premise-Drop Countermodels for Jenevelle v4 (`spec/JenevelleV4Kernels.lean`).

  Pure Lean 4.35.0 Core (ZERO external imports, ZERO `omega` runtime hooks,
  ZERO `sorry`, ZERO custom axioms, ZERO `native_decide`). Every theorem
  depends only on Lean's standard logical axioms (at most `[propext]`),
  verified via `#print axioms` and `selune mars audit`.

  Scope & Honesty Boundary:
  - These theorems establish **model-scope** safety invariants and pure arithmetic
    policy kernel properties matching `openspec/changes/jenevelle-v4/obligations_v4.mars`.
  - They do **NOT** close Wave 2/3 production implementation rows (`scope implementation`).
-/

namespace JenevelleV4

/-! ==========================================================================
    Constants
    ========================================================================== -/

def blendDuration : Nat := 4
def workerQueueCap : Nat := 4
def backendWebGPU : Nat := 1
def backendWebGL2 : Nat := 2
def backendStaticStep : Nat := 3
def leaseFree : Nat := 0
def leaseWriting : Nat := 1
def leasePublished : Nat := 2
def glbHeaderAndJsonHdr : Nat := 20
def glbBinHdr : Nat := 8

/-! ==========================================================================
    1. SceneGraphModel (SWB4-001, SWB4-002)
    ========================================================================== -/

def commitSceneGraph (knownParents acyclic : Bool) (rev : Nat) : Nat :=
  if knownParents && acyclic then rev + 1 else rev

theorem sceneGraphCommitValid (knownParents acyclic : Bool) (rev : Nat)
    (hKnown : knownParents = true)
    (hAcyclic : acyclic = true) :
    rev < commitSceneGraph knownParents acyclic rev ∧
    commitSceneGraph knownParents acyclic rev = rev + 1 := by
  subst hKnown; subst hAcyclic
  simp [commitSceneGraph]

theorem sceneGraphCommitValid_witness :
    ∃ (knownParents acyclic : Bool) (_rev : Nat),
      knownParents = true ∧ acyclic = true :=
  ⟨true, true, 0, rfl, rfl⟩

theorem sceneGraphCommitValid_drop_hKnown :
    ∃ (knownParents acyclic : Bool) (rev : Nat),
      acyclic = true ∧
      ¬ (knownParents = true) ∧
      ¬ (rev < commitSceneGraph knownParents acyclic rev ∧
         commitSceneGraph knownParents acyclic rev = rev + 1) :=
  ⟨false, true, 0, rfl, by decide, by simp [commitSceneGraph]⟩

theorem sceneGraphCommitValid_drop_hAcyclic :
    ∃ (knownParents acyclic : Bool) (rev : Nat),
      knownParents = true ∧
      ¬ (acyclic = true) ∧
      ¬ (rev < commitSceneGraph knownParents acyclic rev ∧
         commitSceneGraph knownParents acyclic rev = rev + 1) :=
  ⟨true, false, 0, rfl, by decide, by simp [commitSceneGraph]⟩

theorem sceneGraphInvalidKeepsRev (knownParents acyclic : Bool) (rev : Nat)
    (hInvalid : knownParents = false ∨ acyclic = false) :
    commitSceneGraph knownParents acyclic rev = rev := by
  rcases hInvalid with h | h <;> simp [commitSceneGraph, h]

theorem topoStepAcyclic (nodeCount parentOrder childOrder : Nat)
    (hOrder : parentOrder < childOrder)
    (hBound : childOrder < nodeCount) :
    parentOrder < nodeCount ∧ parentOrder ≠ childOrder :=
  ⟨Nat.lt_trans hOrder hBound, Nat.ne_of_lt hOrder⟩

theorem topoStepAcyclic_witness :
    ∃ (nodeCount parentOrder childOrder : Nat),
      parentOrder < childOrder ∧ childOrder < nodeCount :=
  ⟨3, 0, 2, by decide, by decide⟩

theorem topoStepAcyclic_drop_hOrder :
    ∃ (nodeCount parentOrder childOrder : Nat),
      childOrder < nodeCount ∧
      ¬ (parentOrder < childOrder) ∧
      ¬ (parentOrder < nodeCount ∧ parentOrder ≠ childOrder) :=
  ⟨3, 1, 1, by decide, by decide, by decide⟩

theorem topoStepAcyclic_drop_hBound :
    ∃ (nodeCount parentOrder childOrder : Nat),
      parentOrder < childOrder ∧
      ¬ (childOrder < nodeCount) ∧
      ¬ (parentOrder < nodeCount ∧ parentOrder ≠ childOrder) :=
  ⟨2, 2, 3, by decide, by decide, by decide⟩

/-! ==========================================================================
    2. AnimationTransitionModel (SWB4-004)
    ========================================================================== -/

def finishAnimTransition (guardOpen : Bool) (blendStep : Nat) : Nat :=
  if guardOpen && decide (blendStep = blendDuration) then 1 else 0

theorem animTransitionValid (guardOpen : Bool) (blendStep : Nat)
    (hGuard : guardOpen = true)
    (hSchedule : blendStep = blendDuration) :
    finishAnimTransition guardOpen blendStep = 1 := by
  subst hGuard; subst hSchedule
  simp [finishAnimTransition, blendDuration]

theorem animTransitionValid_witness :
    ∃ (guardOpen : Bool) (blendStep : Nat),
      guardOpen = true ∧ blendStep = blendDuration :=
  ⟨true, blendDuration, rfl, rfl⟩

theorem animTransitionValid_drop_hGuard :
    ∃ (guardOpen : Bool) (blendStep : Nat),
      blendStep = blendDuration ∧
      ¬ (guardOpen = true) ∧
      ¬ (finishAnimTransition guardOpen blendStep = 1) :=
  ⟨false, blendDuration, rfl, by decide, by decide⟩

theorem animTransitionValid_drop_hSchedule :
    ∃ (guardOpen : Bool) (blendStep : Nat),
      guardOpen = true ∧
      ¬ (blendStep = blendDuration) ∧
      ¬ (finishAnimTransition guardOpen blendStep = 1) :=
  ⟨true, 2, rfl, by decide, by decide⟩

theorem animTransitionRefusesInvalid (guardOpen : Bool) (blendStep : Nat)
    (hInvalid : guardOpen = false ∨ blendStep ≠ blendDuration) :
    finishAnimTransition guardOpen blendStep = 0 := by
  rcases hInvalid with h | h
  · simp [finishAnimTransition, h]
  · simp [finishAnimTransition, h]

/-! ==========================================================================
    3. WorkerReplyModel (SWB4-024)
    ========================================================================== -/

def settleWorkerReply (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) : Nat :=
  if decide (replyGen = activeGen) &&
     decide (replyRev = activeRev) &&
     (!cancelled) &&
     decide (0 < outstanding)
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
  unfold settleWorkerReply
  simp [hPositive]
  have hSubLt : outstanding - 1 < outstanding := Nat.sub_lt hPositive (Nat.zero_lt_one)
  exact ⟨hSubLt, Nat.lt_of_lt_of_le hSubLt hBounded⟩

theorem workerReplyValid_witness :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyGen = activeGen ∧
      replyRev = activeRev ∧
      cancelled = false ∧
      0 < outstanding ∧
      outstanding ≤ workerQueueCap :=
  ⟨1, 1, 1, 1, 2, false, rfl, rfl, rfl, by decide, by decide⟩

theorem workerReplyValid_drop_hGen :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyRev = activeRev ∧
      cancelled = false ∧
      0 < outstanding ∧
      outstanding ≤ workerQueueCap ∧
      ¬ (replyGen = activeGen) ∧
      ¬ (settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
         settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) :=
  ⟨1, 1, 0, 1, 2, false, rfl, rfl, by decide, by decide, by decide, by decide⟩

theorem workerReplyValid_drop_hRev :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyGen = activeGen ∧
      cancelled = false ∧
      0 < outstanding ∧
      outstanding ≤ workerQueueCap ∧
      ¬ (replyRev = activeRev) ∧
      ¬ (settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
         settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) :=
  ⟨1, 1, 1, 0, 2, false, rfl, rfl, by decide, by decide, by decide, by decide⟩

theorem workerReplyValid_drop_hNotCancelled :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyGen = activeGen ∧
      replyRev = activeRev ∧
      0 < outstanding ∧
      outstanding ≤ workerQueueCap ∧
      ¬ (cancelled = false) ∧
      ¬ (settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
         settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) :=
  ⟨1, 1, 1, 1, 2, true, rfl, rfl, by decide, by decide, by decide, by decide⟩

theorem workerReplyValid_drop_hPositive :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyGen = activeGen ∧
      replyRev = activeRev ∧
      cancelled = false ∧
      outstanding ≤ workerQueueCap ∧
      ¬ (0 < outstanding) ∧
      ¬ (settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
         settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) :=
  ⟨1, 1, 1, 1, 0, false, rfl, rfl, rfl, by decide, by decide, by decide⟩

theorem workerReplyValid_drop_hBounded :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      replyGen = activeGen ∧
      replyRev = activeRev ∧
      cancelled = false ∧
      0 < outstanding ∧
      ¬ (outstanding ≤ workerQueueCap) ∧
      ¬ (settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
         settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) :=
  ⟨1, 1, 1, 1, 5, false, rfl, rfl, rfl, by decide, by decide, by decide⟩

/-! ==========================================================================
    4. RendererBackendModel (SWB4-025)
    ========================================================================== -/

def selectBackend (webgpuAvail webgl2Avail : Bool) : Nat :=
  if webgpuAvail then backendWebGPU
  else if webgl2Avail then backendWebGL2
  else backendStaticStep

theorem backendFallbackToWebGL2 (webgpuAvail webgl2Avail : Bool)
    (hNoWebGPU : webgpuAvail = false)
    (hWebGL2 : webgl2Avail = true) :
    selectBackend webgpuAvail webgl2Avail = backendWebGL2 := by
  subst hNoWebGPU; subst hWebGL2
  rfl

theorem backendFallbackToWebGL2_witness :
    ∃ (webgpuAvail webgl2Avail : Bool),
      webgpuAvail = false ∧ webgl2Avail = true :=
  ⟨false, true, rfl, rfl⟩

theorem backendFallbackToWebGL2_drop_hNoWebGPU :
    ∃ (webgpuAvail webgl2Avail : Bool),
      webgl2Avail = true ∧
      ¬ (webgpuAvail = false) ∧
      ¬ (selectBackend webgpuAvail webgl2Avail = backendWebGL2) :=
  ⟨true, true, rfl, by decide, by decide⟩

theorem backendFallbackToWebGL2_drop_hWebGL2 :
    ∃ (webgpuAvail webgl2Avail : Bool),
      webgpuAvail = false ∧
      ¬ (webgl2Avail = true) ∧
      ¬ (selectBackend webgpuAvail webgl2Avail = backendWebGL2) :=
  ⟨false, false, rfl, by decide, by decide⟩

theorem backendSelectTotal (webgpuAvail webgl2Avail : Bool) :
    backendWebGPU ≤ selectBackend webgpuAvail webgl2Avail ∧
    selectBackend webgpuAvail webgl2Avail ≤ backendStaticStep := by
  cases webgpuAvail <;> cases webgl2Avail <;> decide

/-! ==========================================================================
    5. RendererRecoveryModel (SWB4-026)
    ========================================================================== -/

def recoverContext (oldGen snapRev snapFrame : Nat) (contextLost : Bool) : Nat × Nat × Nat :=
  if contextLost then (oldGen + 1, snapRev, snapFrame) else (oldGen, snapRev, snapFrame)

theorem contextRecoveryPreservesSnapshot (oldGen snapRev snapFrame : Nat) (contextLost : Bool)
    (hLost : contextLost = true) :
    oldGen < (recoverContext oldGen snapRev snapFrame contextLost).1 ∧
    (recoverContext oldGen snapRev snapFrame contextLost).2.1 = snapRev ∧
    (recoverContext oldGen snapRev snapFrame contextLost).2.2 = snapFrame := by
  subst hLost
  simp [recoverContext]

theorem contextRecoveryPreservesSnapshot_witness :
    ∃ (_oldGen _snapRev _snapFrame : Nat) (contextLost : Bool),
      contextLost = true :=
  ⟨0, 1, 12, true, rfl⟩

theorem contextRecoveryPreservesSnapshot_drop_hLost :
    ∃ (oldGen snapRev snapFrame : Nat) (contextLost : Bool),
      ¬ (contextLost = true) ∧
      ¬ (oldGen < (recoverContext oldGen snapRev snapFrame contextLost).1 ∧
         (recoverContext oldGen snapRev snapFrame contextLost).2.1 = snapRev ∧
         (recoverContext oldGen snapRev snapFrame contextLost).2.2 = snapFrame) :=
  ⟨0, 1, 12, false, by decide, by simp [recoverContext]⟩

/-! ==========================================================================
    6. ArenaOwnershipModel & Staged Slice Bounds (SWB4-022, SWB4-038)
    ========================================================================== -/

def retireArenaLease (state arenaGen leaseGen : Nat) : Nat :=
  if decide (state = leasePublished) && decide (leaseGen = arenaGen)
  then leaseFree
  else state

theorem arenaLeaseRetireValid (state arenaGen leaseGen : Nat)
    (hPublished : state = leasePublished)
    (hGenMatch : leaseGen = arenaGen) :
    retireArenaLease state arenaGen leaseGen = leaseFree := by
  subst hPublished; subst hGenMatch
  simp [retireArenaLease, leasePublished, leaseFree]

theorem arenaLeaseRetireValid_witness :
    ∃ (state arenaGen leaseGen : Nat),
      state = leasePublished ∧ leaseGen = arenaGen :=
  ⟨leasePublished, 1, 1, rfl, rfl⟩

theorem arenaLeaseRetireValid_drop_hPublished :
    ∃ (state arenaGen leaseGen : Nat),
      leaseGen = arenaGen ∧
      ¬ (state = leasePublished) ∧
      ¬ (retireArenaLease state arenaGen leaseGen = leaseFree) :=
  ⟨leaseWriting, 1, 1, rfl, by decide, by decide⟩

theorem arenaLeaseRetireValid_drop_hGenMatch :
    ∃ (state arenaGen leaseGen : Nat),
      state = leasePublished ∧
      ¬ (leaseGen = arenaGen) ∧
      ¬ (retireArenaLease state arenaGen leaseGen = leaseFree) :=
  ⟨leasePublished, 2, 1, rfl, by decide, by decide⟩

def producerWriteAllowed (state arenaGen leaseGen : Nat) : Bool :=
  decide (state = leaseWriting) && decide (leaseGen = arenaGen)

theorem publishedArenaImmutable (arenaGen leaseGen : Nat) :
    producerWriteAllowed leasePublished arenaGen leaseGen = false := by
  simp [producerWriteAllowed, leasePublished, leaseWriting]

theorem sliceFitsEndBound (capacity offset count : Nat)
    (hOffset : offset ≤ capacity)
    (hCount : count ≤ capacity - offset) :
    offset + count ≤ capacity := by
  have h := Nat.add_le_add_left hCount offset
  rwa [Nat.add_sub_of_le hOffset] at h

theorem sliceFitsEndBound_witness :
    ∃ (capacity offset count : Nat),
      offset ≤ capacity ∧ count ≤ capacity - offset :=
  ⟨64, 16, 48, by decide, by decide⟩

theorem sliceFitsEndBound_drop_hOffset :
    ∃ (capacity offset count : Nat),
      count ≤ capacity - offset ∧
      ¬ (offset ≤ capacity) ∧
      ¬ (offset + count ≤ capacity) :=
  ⟨64, 80, 0, by decide, by decide, by decide⟩

theorem sliceFitsEndBound_drop_hCount :
    ∃ (capacity offset count : Nat),
      offset ≤ capacity ∧
      ¬ (count ≤ capacity - offset) ∧
      ¬ (offset + count ≤ capacity) :=
  ⟨64, 48, 32, by decide, by decide, by decide⟩

/-! ==========================================================================
    7. RendererGenerationModel (SWB4-040)
    ========================================================================== -/

def admitDrawBatch (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool) : Bool :=
  deviceLive && envelopeValid && decide (handleGen = activeGen)

theorem rendererHandleGenValid (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool)
    (hLive : deviceLive = true)
    (hEnvelope : envelopeValid = true)
    (hGenMatch : handleGen = activeGen) :
    admitDrawBatch activeGen handleGen deviceLive envelopeValid = true := by
  subst hLive; subst hEnvelope; subst hGenMatch
  simp [admitDrawBatch]

theorem rendererHandleGenValid_witness :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      deviceLive = true ∧ envelopeValid = true ∧ handleGen = activeGen :=
  ⟨2, 2, true, true, rfl, rfl, rfl⟩

theorem rendererHandleGenValid_drop_hLive :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      envelopeValid = true ∧
      handleGen = activeGen ∧
      ¬ (deviceLive = true) ∧
      ¬ (admitDrawBatch activeGen handleGen deviceLive envelopeValid = true) :=
  ⟨2, 2, false, true, rfl, rfl, by decide, by decide⟩

theorem rendererHandleGenValid_drop_hEnvelope :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      deviceLive = true ∧
      handleGen = activeGen ∧
      ¬ (envelopeValid = true) ∧
      ¬ (admitDrawBatch activeGen handleGen deviceLive envelopeValid = true) :=
  ⟨2, 2, true, false, rfl, rfl, by decide, by decide⟩

theorem rendererHandleGenValid_drop_hGenMatch :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      deviceLive = true ∧
      envelopeValid = true ∧
      ¬ (handleGen = activeGen) ∧
      ¬ (admitDrawBatch activeGen handleGen deviceLive envelopeValid = true) :=
  ⟨2, 1, true, true, rfl, rfl, by decide, by decide⟩

theorem staleRendererHandleRefused (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool)
    (hStale : handleGen ≠ activeGen) :
    admitDrawBatch activeGen handleGen deviceLive envelopeValid = false := by
  simp [admitDrawBatch, hStale]

/-! ==========================================================================
    8. GlbAccessorModel (SWB4-041, SWB4-042)
    ========================================================================== -/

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

theorem glbAccessorSpanBound_witness :
    ∃ (viewLen offset steps stride elemSize : Nat),
      offset ≤ viewLen ∧
      elemSize ≤ viewLen - offset ∧
      steps ≤ (viewLen - offset - elemSize) / stride :=
  ⟨64, 16, 2, 16, 12, by decide, by decide, by decide⟩

theorem glbAccessorSpanBound_drop_hOffset :
    ∃ (viewLen offset steps stride elemSize : Nat),
      elemSize ≤ viewLen - offset ∧
      steps ≤ (viewLen - offset - elemSize) / stride ∧
      ¬ (offset ≤ viewLen) ∧
      ¬ (offset + steps * stride + elemSize ≤ viewLen) :=
  ⟨64, 80, 0, 16, 0, by decide, by decide, by decide, by decide⟩

theorem glbAccessorSpanBound_drop_hElem :
    ∃ (viewLen offset steps stride elemSize : Nat),
      offset ≤ viewLen ∧
      steps ≤ (viewLen - offset - elemSize) / stride ∧
      ¬ (elemSize ≤ viewLen - offset) ∧
      ¬ (offset + steps * stride + elemSize ≤ viewLen) :=
  ⟨64, 56, 0, 16, 12, by decide, by decide, by decide, by decide⟩

theorem glbAccessorSpanBound_drop_hDivBound :
    ∃ (viewLen offset steps stride elemSize : Nat),
      offset ≤ viewLen ∧
      elemSize ≤ viewLen - offset ∧
      ¬ (steps ≤ (viewLen - offset - elemSize) / stride) ∧
      ¬ (offset + steps * stride + elemSize ≤ viewLen) :=
  ⟨64, 48, 1, 16, 12, by decide, by decide, by decide, by decide⟩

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
    rw [hBin, Nat.sub_sub, Nat.sub_sub]
    rw [Nat.add_assoc]
  rw [hBin', Nat.add_sub_of_le h2]

/-! ==========================================================================
    9. ReviewIdentityModel (SWB4-123)
    ========================================================================== -/

def admitReviewEvidence (curRev curClip curClock evRev evClip evClock : Nat) : Bool :=
  decide (evRev = curRev) && decide (evClip = curClip) && decide (evClock = curClock)

theorem reviewIdentityAdmitValid (curRev curClip curClock evRev evClip evClock : Nat)
    (hRev : evRev = curRev)
    (hClip : evClip = curClip)
    (hClock : evClock = curClock) :
    admitReviewEvidence curRev curClip curClock evRev evClip evClock = true := by
  subst hRev; subst hClip; subst hClock
  simp [admitReviewEvidence]

theorem reviewIdentityAdmitValid_witness :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      evRev = curRev ∧ evClip = curClip ∧ evClock = curClock :=
  ⟨2, 1, 24, 2, 1, 24, rfl, rfl, rfl⟩

theorem reviewIdentityAdmitValid_drop_hRev :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      evClip = curClip ∧
      evClock = curClock ∧
      ¬ (evRev = curRev) ∧
      ¬ (admitReviewEvidence curRev curClip curClock evRev evClip evClock = true) :=
  ⟨2, 1, 24, 1, 1, 24, rfl, rfl, by decide, by decide⟩

theorem reviewIdentityAdmitValid_drop_hClip :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      evRev = curRev ∧
      evClock = curClock ∧
      ¬ (evClip = curClip) ∧
      ¬ (admitReviewEvidence curRev curClip curClock evRev evClip evClock = true) :=
  ⟨2, 1, 24, 2, 0, 24, rfl, rfl, by decide, by decide⟩

theorem reviewIdentityAdmitValid_drop_hClock :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      evRev = curRev ∧
      evClip = curClip ∧
      ¬ (evClock = curClock) ∧
      ¬ (admitReviewEvidence curRev curClip curClock evRev evClip evClock = true) :=
  ⟨2, 1, 24, 2, 1, 30, rfl, rfl, by decide, by decide⟩

/-! ==========================================================================
    10. ReviewGateModel (SWB4-124, SWB4-126)
    ========================================================================== -/

def approvePolishStage (curRev metricsRev checklistRev humanRev : Nat) : Bool :=
  decide (metricsRev = curRev) &&
  decide (checklistRev = curRev) &&
  decide (humanRev = curRev)

theorem reviewPolishGateValid (curRev metricsRev checklistRev humanRev : Nat)
    (hMetrics : metricsRev = curRev)
    (hChecklist : checklistRev = curRev)
    (hHuman : humanRev = curRev) :
    approvePolishStage curRev metricsRev checklistRev humanRev = true := by
  subst hMetrics; subst hChecklist; subst hHuman
  simp [approvePolishStage]

theorem reviewPolishGateValid_witness :
    ∃ (curRev metricsRev checklistRev humanRev : Nat),
      metricsRev = curRev ∧ checklistRev = curRev ∧ humanRev = curRev :=
  ⟨2, 2, 2, 2, rfl, rfl, rfl⟩

theorem reviewPolishGateValid_drop_hMetrics :
    ∃ (curRev metricsRev checklistRev humanRev : Nat),
      checklistRev = curRev ∧
      humanRev = curRev ∧
      ¬ (metricsRev = curRev) ∧
      ¬ (approvePolishStage curRev metricsRev checklistRev humanRev = true) :=
  ⟨2, 1, 2, 2, rfl, rfl, by decide, by decide⟩

theorem reviewPolishGateValid_drop_hChecklist :
    ∃ (curRev metricsRev checklistRev humanRev : Nat),
      metricsRev = curRev ∧
      humanRev = curRev ∧
      ¬ (checklistRev = curRev) ∧
      ¬ (approvePolishStage curRev metricsRev checklistRev humanRev = true) :=
  ⟨2, 2, 1, 2, rfl, rfl, by decide, by decide⟩

theorem reviewPolishGateValid_drop_hHuman :
    ∃ (curRev metricsRev checklistRev humanRev : Nat),
      metricsRev = curRev ∧
      checklistRev = curRev ∧
      ¬ (humanRev = curRev) ∧
      ¬ (approvePolishStage curRev metricsRev checklistRev humanRev = true) :=
  ⟨2, 2, 2, 0, rfl, rfl, by decide, by decide⟩

/-! ==========================================================================
    11. JobSettlementModel (SWB4-204, SWB4-206)
    ========================================================================== -/

def settleAuthoringJob (activeEpoch activeAttempt resEpoch resAttempt : Nat)
    (alreadySettled : Bool) : Bool :=
  (!alreadySettled) &&
  decide (resEpoch = activeEpoch) &&
  decide (resAttempt = activeAttempt)

theorem jobSettlementValid (activeEpoch activeAttempt resEpoch resAttempt : Nat)
    (alreadySettled : Bool)
    (hUnsettled : alreadySettled = false)
    (hEpoch : resEpoch = activeEpoch)
    (hAttempt : resAttempt = activeAttempt) :
    settleAuthoringJob activeEpoch activeAttempt resEpoch resAttempt alreadySettled = true := by
  subst hUnsettled; subst hEpoch; subst hAttempt
  simp [settleAuthoringJob]

theorem jobSettlementValid_witness :
    ∃ (activeEpoch activeAttempt resEpoch resAttempt : Nat) (alreadySettled : Bool),
      alreadySettled = false ∧ resEpoch = activeEpoch ∧ resAttempt = activeAttempt :=
  ⟨1, 2, 1, 2, false, rfl, rfl, rfl⟩

theorem jobSettlementValid_drop_hUnsettled :
    ∃ (activeEpoch activeAttempt resEpoch resAttempt : Nat) (alreadySettled : Bool),
      resEpoch = activeEpoch ∧
      resAttempt = activeAttempt ∧
      ¬ (alreadySettled = false) ∧
      ¬ (settleAuthoringJob activeEpoch activeAttempt resEpoch resAttempt alreadySettled = true) :=
  ⟨1, 2, 1, 2, true, rfl, rfl, by decide, by decide⟩

theorem jobSettlementValid_drop_hEpoch :
    ∃ (activeEpoch activeAttempt resEpoch resAttempt : Nat) (alreadySettled : Bool),
      alreadySettled = false ∧
      resAttempt = activeAttempt ∧
      ¬ (resEpoch = activeEpoch) ∧
      ¬ (settleAuthoringJob activeEpoch activeAttempt resEpoch resAttempt alreadySettled = true) :=
  ⟨1, 2, 0, 2, false, rfl, rfl, by decide, by decide⟩

theorem jobSettlementValid_drop_hAttempt :
    ∃ (activeEpoch activeAttempt resEpoch resAttempt : Nat) (alreadySettled : Bool),
      alreadySettled = false ∧
      resEpoch = activeEpoch ∧
      ¬ (resAttempt = activeAttempt) ∧
      ¬ (settleAuthoringJob activeEpoch activeAttempt resEpoch resAttempt alreadySettled = true) :=
  ⟨1, 2, 1, 1, false, rfl, rfl, by decide, by decide⟩

/-! ==========================================================================
    12. PublicationEvidenceModel (SWB4-241)
    ========================================================================== -/

def admitPublicationEvidence (stagedPayload stagedScene valPayload valScene : Nat)
    (valPassed : Bool) : Bool :=
  valPassed &&
  decide (valPayload = stagedPayload) &&
  decide (valScene = stagedScene)

theorem publicationEvidenceValid (stagedPayload stagedScene valPayload valScene : Nat)
    (valPassed : Bool)
    (hValPassed : valPassed = true)
    (hPayload : valPayload = stagedPayload)
    (hScene : valScene = stagedScene) :
    admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true := by
  subst hValPassed; subst hPayload; subst hScene
  simp [admitPublicationEvidence]

theorem publicationEvidenceValid_witness :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      valPassed = true ∧ valPayload = stagedPayload ∧ valScene = stagedScene :=
  ⟨2, 2, 2, 2, true, rfl, rfl, rfl⟩

theorem publicationEvidenceValid_drop_hValPassed :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      valPayload = stagedPayload ∧
      valScene = stagedScene ∧
      ¬ (valPassed = true) ∧
      ¬ (admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true) :=
  ⟨2, 2, 2, 2, false, rfl, rfl, by decide, by decide⟩

theorem publicationEvidenceValid_drop_hPayload :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      valPassed = true ∧
      valScene = stagedScene ∧
      ¬ (valPayload = stagedPayload) ∧
      ¬ (admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true) :=
  ⟨3, 2, 2, 2, true, rfl, rfl, by decide, by decide⟩

theorem publicationEvidenceValid_drop_hScene :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      valPassed = true ∧
      valPayload = stagedPayload ∧
      ¬ (valScene = stagedScene) ∧
      ¬ (admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true) :=
  ⟨2, 3, 2, 2, true, rfl, rfl, by decide, by decide⟩

/-! ==========================================================================
    13. AtomicPublicationModel (SWB4-242, SWB4-246)
    ========================================================================== -/

def publishCasAdvance (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool) : Nat :=
  if decide (activeRev < ceiling) && decide (expectedBase = activeRev) && bytesVerified
  then activeRev + 1
  else activeRev

theorem atomicPublishCasValid (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool)
    (hUnderCeiling : activeRev < ceiling)
    (hBaseMatch : expectedBase = activeRev)
    (hVerified : bytesVerified = true) :
    activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
    publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
    publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling := by
  subst hBaseMatch; subst hVerified
  unfold publishCasAdvance
  simp [hUnderCeiling]
  exact hUnderCeiling

theorem atomicPublishCasValid_witness :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool),
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true :=
  ⟨1, 4, 1, true, by decide, rfl, rfl⟩

theorem atomicPublishCasValid_drop_hUnderCeiling :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool),
      expectedBase = activeRev ∧
      bytesVerified = true ∧
      ¬ (activeRev < ceiling) ∧
      ¬ (activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) :=
  ⟨4, 4, 4, true, rfl, rfl, by decide, by decide⟩

theorem atomicPublishCasValid_drop_hBaseMatch :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool),
      activeRev < ceiling ∧
      bytesVerified = true ∧
      ¬ (expectedBase = activeRev) ∧
      ¬ (activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) :=
  ⟨1, 4, 0, true, by decide, rfl, by decide, by decide⟩

theorem atomicPublishCasValid_drop_hVerified :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified : Bool),
      activeRev < ceiling ∧
      expectedBase = activeRev ∧
      ¬ (bytesVerified = true) ∧
      ¬ (activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
         publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) :=
  ⟨1, 4, 1, false, by decide, rfl, by decide, by decide⟩

/-! ==========================================================================
    14. HotReloadModel (SWB4-243)
    ========================================================================== -/

def activateHotReload (currentTicket activeTicket incomingTicket : Nat)
    (digestVerified : Bool) : Nat :=
  if decide (incomingTicket = currentTicket) &&
     decide (activeTicket ≤ incomingTicket) &&
     digestVerified
  then incomingTicket
  else activeTicket

theorem hotReloadActivationValid (currentTicket activeTicket incomingTicket : Nat)
    (digestVerified : Bool)
    (hAdvance : activeTicket < currentTicket)
    (hCurrent : incomingTicket = currentTicket)
    (hVerified : digestVerified = true) :
    activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
    activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket := by
  subst hCurrent; subst hVerified
  have hLe : activeTicket ≤ incomingTicket := Nat.le_of_lt hAdvance
  unfold activateHotReload
  simp [hLe, hAdvance]

theorem hotReloadActivationValid_witness :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      activeTicket < currentTicket ∧ incomingTicket = currentTicket ∧ digestVerified = true :=
  ⟨2, 1, 2, true, by decide, rfl, rfl⟩

theorem hotReloadActivationValid_drop_hAdvance :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      incomingTicket = currentTicket ∧
      digestVerified = true ∧
      ¬ (activeTicket < currentTicket) ∧
      ¬ (activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
         activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket) :=
  ⟨2, 2, 2, true, rfl, rfl, by decide, by decide⟩

theorem hotReloadActivationValid_drop_hCurrent :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      activeTicket < currentTicket ∧
      digestVerified = true ∧
      ¬ (incomingTicket = currentTicket) ∧
      ¬ (activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
         activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket) :=
  ⟨3, 1, 2, true, by decide, rfl, by decide, by decide⟩

theorem hotReloadActivationValid_drop_hVerified :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      activeTicket < currentTicket ∧
      incomingTicket = currentTicket ∧
      ¬ (digestVerified = true) ∧
      ¬ (activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
         activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket) :=
  ⟨2, 1, 2, false, by decide, rfl, by decide, by decide⟩

theorem staleHotReloadRefused (currentTicket activeTicket incomingTicket : Nat)
    (digestVerified : Bool)
    (hStale : incomingTicket < activeTicket) :
    activateHotReload currentTicket activeTicket incomingTicket digestVerified = activeTicket := by
  have hNotLe : ¬ (activeTicket ≤ incomingTicket) := Nat.not_le_of_gt hStale
  simp [activateHotReload, hNotLe]

/-! ==========================================================================
    15. Wave 3 Production Kernel Code-Refinement Theorems & Representation
        Relations (`SWB4_001`, `SWB4_022`, `SWB4_024`, `SWB4_025`, `SWB4_038`,
        `SWB4_040`, `SWB4_041`, `SWB4_042`, `SWB4_123`, `SWB4_124`, `SWB4_126`,
        `SWB4_127`, `SWB4_241`, `SWB4_242`, `SWB4_243`, `SWB4_246`)
    ========================================================================== -/

def actionBeginWrite : Nat := 0
def actionPublish : Nat := 1
def actionProducerWrite : Nat := 2
def actionConsumerRetire : Nat := 3
def stagePolish : Nat := 3
def glbMagic : Nat := 1179937895
def glbVersion : Nat := 2

-- === 15.1 SWB4_001 Scene Graph Code Refinement (`v4_scene/predicates.mbt`) ===

def sceneRepKnown (nodeCount parentOrder childOrder : Nat) : Bool :=
  decide (0 < nodeCount) && decide (parentOrder < nodeCount) && decide (childOrder < nodeCount)

def sceneRepAcyclic (parentOrder childOrder : Nat) : Bool :=
  decide (parentOrder < childOrder)

def codeSceneEditAdmits (nodeCount parentOrder childOrder : Nat) : Bool :=
  sceneRepKnown nodeCount parentOrder childOrder && sceneRepAcyclic parentOrder childOrder

def codeSceneGraphStep (nodeCount parentOrder childOrder rev : Nat) : Nat :=
  if codeSceneEditAdmits nodeCount parentOrder childOrder then rev + 1 else rev

theorem codeSceneGraphInitRefines :
    sceneRepKnown 3 0 1 = true ∧ sceneRepAcyclic 0 1 = true ∧
    codeSceneGraphStep 3 0 1 0 = commitSceneGraph (sceneRepKnown 3 0 1) (sceneRepAcyclic 0 1) 0 := by
  decide

theorem codeSceneGraphStepMatchesModel (nodeCount parentOrder childOrder rev : Nat) :
    codeSceneGraphStep nodeCount parentOrder childOrder rev =
    commitSceneGraph (sceneRepKnown nodeCount parentOrder childOrder)
      (sceneRepAcyclic parentOrder childOrder) rev := by
  rfl

theorem codeSceneGraphRefusesInvalid
    (knownParents acyclic : Bool) (rev nodeCount parentOrder childOrder : Nat)
    (_hModel : knownParents = true → acyclic = true →
      rev < commitSceneGraph knownParents acyclic rev ∧
      commitSceneGraph knownParents acyclic rev = rev + 1)
    (hRep : knownParents = sceneRepKnown nodeCount parentOrder childOrder ∧
      acyclic = sceneRepAcyclic parentOrder childOrder)
    (hInvalid : knownParents = false ∨ acyclic = false) :
    ¬ (rev < codeSceneGraphStep nodeCount parentOrder childOrder rev) := by
  rw [codeSceneGraphStepMatchesModel, ← hRep.1, ← hRep.2]
  rw [sceneGraphInvalidKeepsRev knownParents acyclic rev hInvalid]
  exact Nat.lt_irrefl rev

theorem codeSceneGraphRefusesInvalid_witness :
    ∃ (knownParents acyclic : Bool) (rev nodeCount parentOrder childOrder : Nat),
      (knownParents = true → acyclic = true →
        rev < commitSceneGraph knownParents acyclic rev ∧
        commitSceneGraph knownParents acyclic rev = rev + 1) ∧
      (knownParents = sceneRepKnown nodeCount parentOrder childOrder ∧
        acyclic = sceneRepAcyclic parentOrder childOrder) ∧
      (knownParents = false ∨ acyclic = false) :=
  ⟨true, false, 0, 3, 2, 1, sceneGraphCommitValid true false 0, ⟨rfl, rfl⟩, Or.inr rfl⟩

theorem codeSceneGraphRefusesInvalid_drop_hRep :
    ∃ (knownParents acyclic : Bool) (rev nodeCount parentOrder childOrder : Nat),
      (knownParents = true → acyclic = true →
        rev < commitSceneGraph knownParents acyclic rev ∧
        commitSceneGraph knownParents acyclic rev = rev + 1) ∧
      (knownParents = false ∨ acyclic = false) ∧
      ¬ (knownParents = sceneRepKnown nodeCount parentOrder childOrder ∧
        acyclic = sceneRepAcyclic parentOrder childOrder) ∧
      ¬ (¬ (rev < codeSceneGraphStep nodeCount parentOrder childOrder rev)) :=
  ⟨false, true, 0, 3, 0, 2, sceneGraphCommitValid false true 0, Or.inl rfl,
    by decide, fun h => h (by decide)⟩

theorem codeSceneGraphRefusesInvalid_drop_hInvalid :
    ∃ (knownParents acyclic : Bool) (rev nodeCount parentOrder childOrder : Nat),
      (knownParents = true → acyclic = true →
        rev < commitSceneGraph knownParents acyclic rev ∧
        commitSceneGraph knownParents acyclic rev = rev + 1) ∧
      (knownParents = sceneRepKnown nodeCount parentOrder childOrder ∧
        acyclic = sceneRepAcyclic parentOrder childOrder) ∧
      ¬ (knownParents = false ∨ acyclic = false) ∧
      ¬ (¬ (rev < codeSceneGraphStep nodeCount parentOrder childOrder rev)) :=
  ⟨true, true, 0, 3, 0, 2, sceneGraphCommitValid true true 0, ⟨rfl, rfl⟩,
    by decide, fun h => h (by decide)⟩

-- === 15.2 SWB4_022 Staged Slice & Slab Bounds (`v4_render/staging_fencing.mbt`) ===

def codeSliceFits (capacity offset count align : Nat) : Bool :=
  decide (0 < align) &&
  decide (offset ≤ capacity) &&
  decide (count ≤ capacity - offset) &&
  decide (offset % align = 0)

def codeSlabSubsliceFits (memBytes baseOff relOff byteLen align : Nat) : Bool :=
  decide (0 < align) &&
  decide (baseOff ≤ memBytes) &&
  decide (relOff ≤ memBytes - baseOff) &&
  decide (byteLen ≤ memBytes - baseOff - relOff) &&
  decide (baseOff % align = 0) &&
  decide (relOff % align = 0)

theorem codeSlabSubsliceSound (memBytes baseOff relOff byteLen align : Nat)
    (hFits : codeSlabSubsliceFits memBytes baseOff relOff byteLen align = true) :
    baseOff + relOff + byteLen ≤ memBytes ∧
    baseOff % align = 0 ∧
    relOff % align = 0 := by
  unfold codeSlabSubsliceFits at hFits
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hFits
  rcases hFits with ⟨⟨⟨⟨⟨_, hBase⟩, hRel⟩, hLen⟩, hA1⟩, hA2⟩
  have h1 : baseOff + relOff ≤ memBytes := by
    have h := Nat.add_le_add_left hRel baseOff
    rwa [Nat.add_sub_of_le hBase] at h
  have hLen' : byteLen ≤ memBytes - (baseOff + relOff) := by
    rwa [Nat.sub_sub] at hLen
  have h2 : baseOff + relOff + byteLen ≤ memBytes := by
    have h := Nat.add_le_add_left hLen' (baseOff + relOff)
    rwa [Nat.add_sub_of_le h1] at h
  exact ⟨h2, hA1, hA2⟩

theorem codeSliceBoundsRefusesInvalid (capacity offset count align : Nat)
    (hBadSlice : capacity < offset + count ∨ (0 < align ∧ offset % align ≠ 0)) :
    ¬ (codeSliceFits capacity offset count align = true) := by
  intro hFits
  unfold codeSliceFits at hFits
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hFits
  rcases hFits with ⟨⟨⟨_, hOff⟩, hCnt⟩, hMod⟩
  rcases hBadSlice with hOver | ⟨_, hNe⟩
  · have hLe : offset + count ≤ capacity := sliceFitsEndBound capacity offset count hOff hCnt
    exact Nat.not_lt_of_ge hLe hOver
  · exact hNe hMod

theorem codeSliceBoundsRefusesInvalid_witness :
    ∃ (capacity offset count align : Nat),
      capacity < offset + count ∨ (0 < align ∧ offset % align ≠ 0) :=
  ⟨64, 48, 32, 16, Or.inl (by decide)⟩

theorem codeSliceBoundsRefusesInvalid_drop_hBadSlice :
    ∃ (capacity offset count align : Nat),
      ¬ (capacity < offset + count ∨ (0 < align ∧ offset % align ≠ 0)) ∧
      ¬ (¬ (codeSliceFits capacity offset count align = true)) :=
  ⟨64, 16, 48, 16, by decide, fun h => h (by decide)⟩

-- === 15.3 SWB4_024 Worker Reply Identity (`v4_render/worker_tickets.mbt`) ===

def codeWorkerReplyAdmit (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) : Bool :=
  decide (replyGen = activeGen) &&
  decide (replyRev = activeRev) &&
  (!cancelled) &&
  decide (0 < outstanding)

def codeWorkerReplyNextOut (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) : Nat :=
  if codeWorkerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled
  then outstanding - 1
  else outstanding

theorem codeWorkerReplyStepMatchesModel (activeGen activeRev replyGen replyRev outstanding : Nat)
    (cancelled : Bool) :
    codeWorkerReplyNextOut activeGen activeRev replyGen replyRev outstanding cancelled =
    settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled := by
  rfl

theorem codeWorkerReplyRefusesStale
    (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool)
    (_hModel : replyGen = activeGen → replyRev = activeRev → cancelled = false →
      0 < outstanding → outstanding ≤ workerQueueCap →
      settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
      settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap)
    (hStale : replyGen ≠ activeGen ∨ replyRev ≠ activeRev ∨ cancelled = true) :
    ¬ (codeWorkerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled = true) := by
  intro hAdmit
  unfold codeWorkerReplyAdmit at hAdmit
  simp only [Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq] at hAdmit
  rcases hAdmit with ⟨⟨⟨hG, hR⟩, hC⟩, _⟩
  rcases hStale with h | h | h
  · exact h hG
  · exact h hR
  · rw [h] at hC; cases hC

theorem codeWorkerReplyRefusesStale_witness :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      (replyGen = activeGen → replyRev = activeRev → cancelled = false →
        0 < outstanding → outstanding ≤ workerQueueCap →
        settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
        settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) ∧
      (replyGen ≠ activeGen ∨ replyRev ≠ activeRev ∨ cancelled = true) :=
  ⟨1, 1, 0, 1, 2, false, workerReplyValid 1 1 0 1 2 false, Or.inl (by decide)⟩

theorem codeWorkerReplyRefusesStale_drop_hStale :
    ∃ (activeGen activeRev replyGen replyRev outstanding : Nat) (cancelled : Bool),
      (replyGen = activeGen → replyRev = activeRev → cancelled = false →
        0 < outstanding → outstanding ≤ workerQueueCap →
        settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < outstanding ∧
        settleWorkerReply activeGen activeRev replyGen replyRev outstanding cancelled < workerQueueCap) ∧
      ¬ (replyGen ≠ activeGen ∨ replyRev ≠ activeRev ∨ cancelled = true) ∧
      ¬ (¬ (codeWorkerReplyAdmit activeGen activeRev replyGen replyRev outstanding cancelled = true)) :=
  ⟨1, 1, 1, 1, 2, false, workerReplyValid 1 1 1 1 2 false, by decide, fun h => h (by decide)⟩

-- === 15.4 SWB4_025 Renderer Backend Fallback (`v4_render/backend_recovery.mbt`) ===

def boolToFlag (b : Bool) : Nat :=
  if b then 1 else 0

def codeV4BackendSelect (wgpuFlag wgl2Flag : Nat) : Nat :=
  if wgpuFlag = 1 then backendWebGPU
  else if wgl2Flag = 1 then backendWebGL2
  else backendStaticStep

def codeBackendSelect (webgpuAvail webgl2Avail : Bool) : Nat :=
  codeV4BackendSelect (boolToFlag webgpuAvail) (boolToFlag webgl2Avail)

theorem codeBackendSelectRefinesModel (webgpuAvail webgl2Avail : Bool)
    (hModel : webgpuAvail = false → webgl2Avail = true →
      selectBackend webgpuAvail webgl2Avail = backendWebGL2)
    (hNoWebGPU : webgpuAvail = false)
    (hWebGL2 : webgl2Avail = true) :
    codeBackendSelect webgpuAvail webgl2Avail = selectBackend webgpuAvail webgl2Avail ∧
    codeBackendSelect webgpuAvail webgl2Avail = backendWebGL2 := by
  have hm := hModel hNoWebGPU hWebGL2
  subst hNoWebGPU; subst hWebGL2
  exact ⟨by rw [hm]; rfl, rfl⟩

theorem codeBackendSelectRefinesModel_witness :
    ∃ (webgpuAvail webgl2Avail : Bool),
      (webgpuAvail = false → webgl2Avail = true →
        selectBackend webgpuAvail webgl2Avail = backendWebGL2) ∧
      webgpuAvail = false ∧ webgl2Avail = true :=
  ⟨false, true, backendFallbackToWebGL2 false true, rfl, rfl⟩

theorem codeBackendSelectRefinesModel_drop_hNoWebGPU :
    ∃ (webgpuAvail webgl2Avail : Bool),
      (webgpuAvail = false → webgl2Avail = true →
        selectBackend webgpuAvail webgl2Avail = backendWebGL2) ∧
      webgl2Avail = true ∧
      ¬ (webgpuAvail = false) ∧
      ¬ (codeBackendSelect webgpuAvail webgl2Avail = selectBackend webgpuAvail webgl2Avail ∧
         codeBackendSelect webgpuAvail webgl2Avail = backendWebGL2) :=
  ⟨true, true, backendFallbackToWebGL2 true true, rfl, by decide, by decide⟩

theorem codeBackendSelectRefinesModel_drop_hWebGL2 :
    ∃ (webgpuAvail webgl2Avail : Bool),
      (webgpuAvail = false → webgl2Avail = true →
        selectBackend webgpuAvail webgl2Avail = backendWebGL2) ∧
      webgpuAvail = false ∧
      ¬ (webgl2Avail = true) ∧
      ¬ (codeBackendSelect webgpuAvail webgl2Avail = selectBackend webgpuAvail webgl2Avail ∧
         codeBackendSelect webgpuAvail webgl2Avail = backendWebGL2) :=
  ⟨false, false, backendFallbackToWebGL2 false false, rfl, by decide, by decide⟩

-- === 15.5 SWB4_038 Arena Lease Ownership Fencing (`v4_render/staging_fencing.mbt`) ===

def codeLeaseTransition (state arenaGen leaseGen actionKind : Nat) : Bool × Nat :=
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

theorem codeLeaseInitAndPublishRefines (arenaGen : Nat) :
    codeLeaseTransition leaseFree arenaGen arenaGen actionBeginWrite = (true, leaseWriting) ∧
    codeLeaseTransition leaseWriting arenaGen arenaGen actionPublish = (true, leasePublished) ∧
    codeLeaseTransition leasePublished arenaGen arenaGen actionProducerWrite = (false, leasePublished) := by
  simp [codeLeaseTransition, actionBeginWrite, actionPublish, actionProducerWrite,
    leaseFree, leaseWriting, leasePublished]

theorem codeArenaLeaseRefinesModel (state arenaGen leaseGen actionKind : Nat)
    (hModel : state = leasePublished → leaseGen = arenaGen →
      retireArenaLease state arenaGen leaseGen = leaseFree)
    (hPublished : state = leasePublished)
    (hGenMatch : leaseGen = arenaGen)
    (hRetire : actionKind = actionConsumerRetire) :
    (codeLeaseTransition state arenaGen leaseGen actionKind).1 = true ∧
    (codeLeaseTransition state arenaGen leaseGen actionKind).2 =
      retireArenaLease state arenaGen leaseGen ∧
    (codeLeaseTransition state arenaGen leaseGen actionKind).2 = leaseFree := by
  have hm := hModel hPublished hGenMatch
  rw [hm]
  subst hPublished; subst hGenMatch; subst hRetire
  simp [codeLeaseTransition, actionBeginWrite, actionPublish, actionProducerWrite,
    actionConsumerRetire, leasePublished, leaseFree]

theorem codeArenaLeaseRefinesModel_witness :
    ∃ (state arenaGen leaseGen actionKind : Nat),
      (state = leasePublished → leaseGen = arenaGen →
        retireArenaLease state arenaGen leaseGen = leaseFree) ∧
      state = leasePublished ∧ leaseGen = arenaGen ∧ actionKind = actionConsumerRetire :=
  ⟨leasePublished, 1, 1, actionConsumerRetire, arenaLeaseRetireValid leasePublished 1 1,
    rfl, rfl, rfl⟩

theorem codeArenaLeaseRefinesModel_drop_hPublished :
    ∃ (state arenaGen leaseGen actionKind : Nat),
      (state = leasePublished → leaseGen = arenaGen →
        retireArenaLease state arenaGen leaseGen = leaseFree) ∧
      leaseGen = arenaGen ∧
      actionKind = actionConsumerRetire ∧
      ¬ (state = leasePublished) ∧
      ¬ ((codeLeaseTransition state arenaGen leaseGen actionKind).1 = true ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 =
           retireArenaLease state arenaGen leaseGen ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 = leaseFree) :=
  ⟨leaseWriting, 1, 1, actionConsumerRetire, arenaLeaseRetireValid leaseWriting 1 1,
    rfl, rfl, by decide, by decide⟩

theorem codeArenaLeaseRefinesModel_drop_hGenMatch :
    ∃ (state arenaGen leaseGen actionKind : Nat),
      (state = leasePublished → leaseGen = arenaGen →
        retireArenaLease state arenaGen leaseGen = leaseFree) ∧
      state = leasePublished ∧
      actionKind = actionConsumerRetire ∧
      ¬ (leaseGen = arenaGen) ∧
      ¬ ((codeLeaseTransition state arenaGen leaseGen actionKind).1 = true ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 =
           retireArenaLease state arenaGen leaseGen ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 = leaseFree) :=
  ⟨leasePublished, 2, 1, actionConsumerRetire, arenaLeaseRetireValid leasePublished 2 1,
    rfl, rfl, by decide, by decide⟩

theorem codeArenaLeaseRefinesModel_drop_hRetire :
    ∃ (state arenaGen leaseGen actionKind : Nat),
      (state = leasePublished → leaseGen = arenaGen →
        retireArenaLease state arenaGen leaseGen = leaseFree) ∧
      state = leasePublished ∧
      leaseGen = arenaGen ∧
      ¬ (actionKind = actionConsumerRetire) ∧
      ¬ ((codeLeaseTransition state arenaGen leaseGen actionKind).1 = true ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 =
           retireArenaLease state arenaGen leaseGen ∧
         (codeLeaseTransition state arenaGen leaseGen actionKind).2 = leaseFree) :=
  ⟨leasePublished, 1, 1, actionProducerWrite, arenaLeaseRetireValid leasePublished 1 1,
    rfl, rfl, by decide, by decide⟩

-- === 15.6 SWB4_040 Renderer Handle Generation (`v4_render/frame_envelope.mbt`) ===

def codeHandleGenAdmit (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool) : Bool :=
  deviceLive && envelopeValid && decide (handleGen = activeGen)

theorem codeHandleGenRefusesStale
    (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool)
    (_hModel : deviceLive = true → envelopeValid = true → handleGen = activeGen →
      admitDrawBatch activeGen handleGen deviceLive envelopeValid = true)
    (hStaleGen : handleGen ≠ activeGen) :
    ¬ (codeHandleGenAdmit activeGen handleGen deviceLive envelopeValid = true) := by
  intro hAdmit
  unfold codeHandleGenAdmit at hAdmit
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hAdmit
  exact hStaleGen hAdmit.2

theorem codeHandleGenRefusesStale_witness :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      (deviceLive = true → envelopeValid = true → handleGen = activeGen →
        admitDrawBatch activeGen handleGen deviceLive envelopeValid = true) ∧
      handleGen ≠ activeGen :=
  ⟨2, 1, true, true, rendererHandleGenValid 2 1 true true, by decide⟩

theorem codeHandleGenRefusesStale_drop_hStaleGen :
    ∃ (activeGen handleGen : Nat) (deviceLive envelopeValid : Bool),
      (deviceLive = true → envelopeValid = true → handleGen = activeGen →
        admitDrawBatch activeGen handleGen deviceLive envelopeValid = true) ∧
      ¬ (handleGen ≠ activeGen) ∧
      ¬ (¬ (codeHandleGenAdmit activeGen handleGen deviceLive envelopeValid = true)) :=
  ⟨2, 2, true, true, rendererHandleGenValid 2 2 true true, by decide, fun h => h (by decide)⟩

-- === 15.7 SWB4_041 GLB Envelope Admission (`v4_gltf/bounds.mbt`) ===

def codeGlbHeaderValid (magic version declaredLen actualLen : Nat) : Bool :=
  decide (magic = glbMagic) &&
  decide (version = glbVersion) &&
  decide (glbHeaderAndJsonHdr ≤ declaredLen) &&
  decide (declaredLen = actualLen) &&
  decide (declaredLen % 4 = 0)

theorem codeGlbHeaderRefusesInvalid (magic version declaredLen actualLen : Nat)
    (hBadHeader : magic ≠ glbMagic ∨ version ≠ glbVersion ∨
      declaredLen ≠ actualLen ∨ declaredLen < glbHeaderAndJsonHdr ∨ declaredLen % 4 ≠ 0) :
    ¬ (codeGlbHeaderValid magic version declaredLen actualLen = true) := by
  intro hOk
  unfold codeGlbHeaderValid at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨⟨⟨hM, hV⟩, hMin⟩, hEq⟩, hAlign⟩
  rcases hBadHeader with h | h | h | h | h
  · exact h hM
  · exact h hV
  · exact h hEq
  · exact Nat.not_lt_of_ge hMin h
  · exact h hAlign

theorem codeGlbHeaderRefusesInvalid_witness :
    ∃ (magic version declaredLen actualLen : Nat),
      magic ≠ glbMagic ∨ version ≠ glbVersion ∨
      declaredLen ≠ actualLen ∨ declaredLen < glbHeaderAndJsonHdr ∨ declaredLen % 4 ≠ 0 :=
  ⟨0, glbVersion, 36, 36, Or.inl (by decide)⟩

theorem codeGlbHeaderRefusesInvalid_drop_hBadHeader :
    ∃ (magic version declaredLen actualLen : Nat),
      ¬ (magic ≠ glbMagic ∨ version ≠ glbVersion ∨
        declaredLen ≠ actualLen ∨ declaredLen < glbHeaderAndJsonHdr ∨ declaredLen % 4 ≠ 0) ∧
      ¬ (¬ (codeGlbHeaderValid magic version declaredLen actualLen = true)) :=
  ⟨glbMagic, glbVersion, 36, 36, by decide, fun h => h (by decide)⟩

-- === 15.8 SWB4_042 GLB Accessor Bounds (`v4_gltf/bounds.mbt`) ===

def codeAccessorSpanFits (viewLen offset steps stride elemSize : Nat) : Bool :=
  decide (offset ≤ viewLen) &&
  decide (elemSize ≤ viewLen - offset) &&
  (decide (steps = 0) ||
    (decide (elemSize ≤ stride) &&
     decide (0 < stride) &&
     decide (steps ≤ (viewLen - offset - elemSize) / stride)))

theorem codeGlbAccessorRefusesOverrun (viewLen offset steps stride elemSize : Nat)
    (hModel : offset ≤ viewLen → elemSize ≤ viewLen - offset →
      steps ≤ (viewLen - offset - elemSize) / stride →
      offset + steps * stride + elemSize ≤ viewLen)
    (hOverruns : viewLen < offset + steps * stride + elemSize) :
    ¬ (codeAccessorSpanFits viewLen offset steps stride elemSize = true) := by
  intro hFits
  unfold codeAccessorSpanFits at hFits
  simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at hFits
  rcases hFits with ⟨⟨hOff, hElem⟩, hSteps | ⟨⟨_, _⟩, hDiv⟩⟩
  · have hDiv0 : steps ≤ (viewLen - offset - elemSize) / stride := by
      rw [hSteps]; exact Nat.zero_le _
    exact Nat.not_lt_of_ge (hModel hOff hElem hDiv0) hOverruns
  · exact Nat.not_lt_of_ge (hModel hOff hElem hDiv) hOverruns

theorem codeGlbAccessorRefusesOverrun_witness :
    ∃ (viewLen offset steps stride elemSize : Nat),
      (offset ≤ viewLen → elemSize ≤ viewLen - offset →
        steps ≤ (viewLen - offset - elemSize) / stride →
        offset + steps * stride + elemSize ≤ viewLen) ∧
      viewLen < offset + steps * stride + elemSize :=
  ⟨64, 48, 1, 16, 12, glbAccessorSpanBound 64 48 1 16 12, by decide⟩

theorem codeGlbAccessorRefusesOverrun_drop_hOverruns :
    ∃ (viewLen offset steps stride elemSize : Nat),
      (offset ≤ viewLen → elemSize ≤ viewLen - offset →
        steps ≤ (viewLen - offset - elemSize) / stride →
        offset + steps * stride + elemSize ≤ viewLen) ∧
      ¬ (viewLen < offset + steps * stride + elemSize) ∧
      ¬ (¬ (codeAccessorSpanFits viewLen offset steps stride elemSize = true)) :=
  ⟨64, 16, 2, 16, 12, glbAccessorSpanBound 64 16 2 16 12, by decide, fun h => h (by decide)⟩

-- === 15.9 SWB4_123 Stale Review Inputs (`v4_review/predicates.mbt`) ===

def codeReviewMatches (curRev curClip curClock evRev evClip evClock : Nat) : Bool :=
  decide (evRev = curRev) && decide (evClip = curClip) && decide (evClock = curClock)

theorem codeReviewIdentityRefusesStale (curRev curClip curClock evRev evClip evClock : Nat)
    (_hModel : evRev = curRev → evClip = curClip → evClock = curClock →
      admitReviewEvidence curRev curClip curClock evRev evClip evClock = true)
    (hMismatch : evRev ≠ curRev ∨ evClip ≠ curClip ∨ evClock ≠ curClock) :
    ¬ (codeReviewMatches curRev curClip curClock evRev evClip evClock = true) := by
  intro hOk
  unfold codeReviewMatches at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨hR, hC⟩, hK⟩
  rcases hMismatch with h | h | h
  · exact h hR
  · exact h hC
  · exact h hK

theorem codeReviewIdentityRefusesStale_witness :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      (evRev = curRev → evClip = curClip → evClock = curClock →
        admitReviewEvidence curRev curClip curClock evRev evClip evClock = true) ∧
      (evRev ≠ curRev ∨ evClip ≠ curClip ∨ evClock ≠ curClock) :=
  ⟨2, 1, 24, 1, 1, 24, reviewIdentityAdmitValid 2 1 24 1 1 24, Or.inl (by decide)⟩

theorem codeReviewIdentityRefusesStale_drop_hMismatch :
    ∃ (curRev curClip curClock evRev evClip evClock : Nat),
      (evRev = curRev → evClip = curClip → evClock = curClock →
        admitReviewEvidence curRev curClip curClock evRev evClip evClock = true) ∧
      ¬ (evRev ≠ curRev ∨ evClip ≠ curClip ∨ evClock ≠ curClock) ∧
      ¬ (¬ (codeReviewMatches curRev curClip curClock evRev evClip evClock = true)) :=
  ⟨2, 1, 24, 2, 1, 24, reviewIdentityAdmitValid 2 1 24 2 1 24, by decide, fun h => h (by decide)⟩

-- === 15.10 SWB4_124 Review Stage Progression (`v4_review/predicates.mbt`) ===

def codeStageStepValid (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat) : Bool :=
  decide (currentStage < stagePolish) &&
  decide (targetStage = currentStage + 1) &&
  approvePolishStage curRev metricsRev checklistRev humanRev

theorem codeReviewStageRefinesModel
    (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat)
    (hModel : metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
      approvePolishStage curRev metricsRev checklistRev humanRev = true)
    (hMetrics : metricsRev = curRev)
    (hChecklist : checklistRev = curRev)
    (hHuman : humanRev = curRev)
    (hUnderPolish : currentStage < stagePolish)
    (hNextStep : targetStage = currentStage + 1) :
    codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true := by
  have hm := hModel hMetrics hChecklist hHuman
  unfold codeStageStepValid
  simp [hUnderPolish, hNextStep, hm]

theorem codeReviewStageRefinesModel_witness :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      metricsRev = curRev ∧ checklistRev = curRev ∧ humanRev = curRev ∧
      currentStage < stagePolish ∧ targetStage = currentStage + 1 :=
  ⟨2, 2, 2, 2, 0, 1, reviewPolishGateValid 2 2 2 2, rfl, rfl, rfl, by decide, rfl⟩

theorem codeReviewStageRefinesModel_drop_hMetrics :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      checklistRev = curRev ∧ humanRev = curRev ∧
      currentStage < stagePolish ∧ targetStage = currentStage + 1 ∧
      ¬ (metricsRev = curRev) ∧
      ¬ (codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :=
  ⟨2, 1, 2, 2, 0, 1, reviewPolishGateValid 2 1 2 2, rfl, rfl, by decide, rfl, by decide, by decide⟩

theorem codeReviewStageRefinesModel_drop_hChecklist :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      metricsRev = curRev ∧ humanRev = curRev ∧
      currentStage < stagePolish ∧ targetStage = currentStage + 1 ∧
      ¬ (checklistRev = curRev) ∧
      ¬ (codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :=
  ⟨2, 2, 1, 2, 0, 1, reviewPolishGateValid 2 2 1 2, rfl, rfl, by decide, rfl, by decide, by decide⟩

theorem codeReviewStageRefinesModel_drop_hHuman :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      metricsRev = curRev ∧ checklistRev = curRev ∧
      currentStage < stagePolish ∧ targetStage = currentStage + 1 ∧
      ¬ (humanRev = curRev) ∧
      ¬ (codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :=
  ⟨2, 2, 2, 0, 0, 1, reviewPolishGateValid 2 2 2 0, rfl, rfl, by decide, rfl, by decide, by decide⟩

theorem codeReviewStageRefinesModel_drop_hUnderPolish :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      metricsRev = curRev ∧ checklistRev = curRev ∧ humanRev = curRev ∧
      targetStage = currentStage + 1 ∧
      ¬ (currentStage < stagePolish) ∧
      ¬ (codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :=
  ⟨2, 2, 2, 2, 3, 4, reviewPolishGateValid 2 2 2 2, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeReviewStageRefinesModel_drop_hNextStep :
    ∃ (curRev metricsRev checklistRev humanRev currentStage targetStage : Nat),
      (metricsRev = curRev → checklistRev = curRev → humanRev = curRev →
        approvePolishStage curRev metricsRev checklistRev humanRev = true) ∧
      metricsRev = curRev ∧ checklistRev = curRev ∧ humanRev = curRev ∧
      currentStage < stagePolish ∧
      ¬ (targetStage = currentStage + 1) ∧
      ¬ (codeStageStepValid curRev metricsRev checklistRev humanRev currentStage targetStage = true) :=
  ⟨2, 2, 2, 2, 0, 2, reviewPolishGateValid 2 2 2 2, rfl, rfl, rfl, by decide, by decide, by decide⟩

-- === 15.11 SWB4_126 Human Final Approval Record (`v4_review/predicates.mbt`) ===

def codeHumanFinalApprovalValid (stage : Nat)
    (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool) : Bool :=
  decide (stage = stagePolish) &&
  evidenceMatches &&
  metricsPassed &&
  actorIsHuman &&
  actorNonempty &&
  capturesBound

theorem codeHumanApprovalRefinement (stage : Nat)
    (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool)
    (hStage : stage = stagePolish)
    (hEvidence : evidenceMatches = true)
    (hMetrics : metricsPassed = true)
    (hHuman : actorIsHuman = true)
    (hActor : actorNonempty = true)
    (hCaptures : capturesBound = true) :
    codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true := by
  subst hStage; subst hEvidence; subst hMetrics; subst hHuman; subst hActor; subst hCaptures
  simp [codeHumanFinalApprovalValid]

theorem codeHumanApprovalRefinement_witness :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ evidenceMatches = true ∧ metricsPassed = true ∧
      actorIsHuman = true ∧ actorNonempty = true ∧ capturesBound = true :=
  ⟨stagePolish, true, true, true, true, true, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem codeHumanApprovalRefinement_drop_hStage :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      evidenceMatches = true ∧ metricsPassed = true ∧
      actorIsHuman = true ∧ actorNonempty = true ∧ capturesBound = true ∧
      ¬ (stage = stagePolish) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨2, true, true, true, true, true, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeHumanApprovalRefinement_drop_hEvidence :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ metricsPassed = true ∧
      actorIsHuman = true ∧ actorNonempty = true ∧ capturesBound = true ∧
      ¬ (evidenceMatches = true) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨stagePolish, false, true, true, true, true, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeHumanApprovalRefinement_drop_hMetrics :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ evidenceMatches = true ∧
      actorIsHuman = true ∧ actorNonempty = true ∧ capturesBound = true ∧
      ¬ (metricsPassed = true) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨stagePolish, true, false, true, true, true, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeHumanApprovalRefinement_drop_hHuman :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ evidenceMatches = true ∧ metricsPassed = true ∧
      actorNonempty = true ∧ capturesBound = true ∧
      ¬ (actorIsHuman = true) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨stagePolish, true, true, false, true, true, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeHumanApprovalRefinement_drop_hActor :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ evidenceMatches = true ∧ metricsPassed = true ∧
      actorIsHuman = true ∧ capturesBound = true ∧
      ¬ (actorNonempty = true) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨stagePolish, true, true, true, false, true, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeHumanApprovalRefinement_drop_hCaptures :
    ∃ (stage : Nat) (evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound : Bool),
      stage = stagePolish ∧ evidenceMatches = true ∧ metricsPassed = true ∧
      actorIsHuman = true ∧ actorNonempty = true ∧
      ¬ (capturesBound = true) ∧
      ¬ (codeHumanFinalApprovalValid stage evidenceMatches metricsPassed actorIsHuman actorNonempty capturesBound = true) :=
  ⟨stagePolish, true, true, true, true, false, rfl, rfl, rfl, rfl, rfl, by decide, by decide⟩

-- === 15.12 SWB4_127 Invalid Capture Sample (`v4_review/predicates.mbt`) ===

def codeRationalSampleValid (frameIndex frameCount rateNum rateDen : Nat) : Bool :=
  decide (0 < frameCount) &&
  decide (frameIndex < frameCount) &&
  decide (0 < rateNum) &&
  decide (0 < rateDen)

theorem codeCaptureSampleRefusesInvalid (frameIndex frameCount rateNum rateDen : Nat)
    (hOutOfBounds : frameCount ≤ frameIndex ∨ rateNum = 0 ∨ rateDen = 0) :
    ¬ (codeRationalSampleValid frameIndex frameCount rateNum rateDen = true) := by
  intro hOk
  unfold codeRationalSampleValid at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨⟨_, hLt⟩, hN⟩, hD⟩
  rcases hOutOfBounds with h | h | h
  · exact Nat.not_lt_of_ge h hLt
  · rw [h] at hN; exact Nat.lt_irrefl 0 hN
  · rw [h] at hD; exact Nat.lt_irrefl 0 hD

theorem codeCaptureSampleRefusesInvalid_witness :
    ∃ (frameIndex frameCount rateNum rateDen : Nat),
      frameCount ≤ frameIndex ∨ rateNum = 0 ∨ rateDen = 0 :=
  ⟨25, 24, 24, 1, Or.inl (by decide)⟩

theorem codeCaptureSampleRefusesInvalid_drop_hOutOfBounds :
    ∃ (frameIndex frameCount rateNum rateDen : Nat),
      ¬ (frameCount ≤ frameIndex ∨ rateNum = 0 ∨ rateDen = 0) ∧
      ¬ (¬ (codeRationalSampleValid frameIndex frameCount rateNum rateDen = true)) :=
  ⟨12, 24, 24, 1, by decide, fun h => h (by decide)⟩

-- === 15.13 SWB4_241 Unvalidated Artifact Publication (`v4_publish/cas_predicates.mbt`) ===

def codeValidationMatches (stagedPayload stagedScene valPayload valScene : Nat)
    (valPassed : Bool) : Bool :=
  valPassed && decide (valPayload = stagedPayload) && decide (valScene = stagedScene)

theorem codePubEvidenceRefusesUnvalidated
    (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool)
    (_hModel : valPassed = true → valPayload = stagedPayload → valScene = stagedScene →
      admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true)
    (hUnvalidated : valPassed = false ∨ valPayload ≠ stagedPayload ∨ valScene ≠ stagedScene) :
    ¬ (codeValidationMatches stagedPayload stagedScene valPayload valScene valPassed = true) := by
  intro hOk
  unfold codeValidationMatches at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨hV, hP⟩, hS⟩
  rcases hUnvalidated with h | h | h
  · rw [h] at hV; cases hV
  · exact h hP
  · exact h hS

theorem codePubEvidenceRefusesUnvalidated_witness :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      (valPassed = true → valPayload = stagedPayload → valScene = stagedScene →
        admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true) ∧
      (valPassed = false ∨ valPayload ≠ stagedPayload ∨ valScene ≠ stagedScene) :=
  ⟨2, 2, 2, 2, false, publicationEvidenceValid 2 2 2 2 false, Or.inl rfl⟩

theorem codePubEvidenceRefusesUnvalidated_drop_hUnvalidated :
    ∃ (stagedPayload stagedScene valPayload valScene : Nat) (valPassed : Bool),
      (valPassed = true → valPayload = stagedPayload → valScene = stagedScene →
        admitPublicationEvidence stagedPayload stagedScene valPayload valScene valPassed = true) ∧
      ¬ (valPassed = false ∨ valPayload ≠ stagedPayload ∨ valScene ≠ stagedScene) ∧
      ¬ (¬ (codeValidationMatches stagedPayload stagedScene valPayload valScene valPassed = true)) :=
  ⟨2, 2, 2, 2, true, publicationEvidenceValid 2 2 2 2 true, by decide, fun h => h (by decide)⟩

-- === 15.14 SWB4_242 Atomic Revision Publication (`v4_publish/cas_predicates.mbt`) ===

def codePublishCasStep (activeRev ceiling expectedBase : Nat)
    (bytesVerified evidenceValid : Bool) : Nat :=
  if evidenceValid && bytesVerified && decide (expectedBase = activeRev) && decide (activeRev < ceiling)
  then activeRev + 1
  else activeRev

theorem codeAtomicPublishRefinesModel
    (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool)
    (hModel : activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
      activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
      publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
      publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling)
    (hUnderCeiling : activeRev < ceiling)
    (hBaseMatch : expectedBase = activeRev)
    (hVerified : bytesVerified = true)
    (hEvidence : evidenceValid = true) :
    codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
      publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
    activeRev < codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
    codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling := by
  have hm := hModel hUnderCeiling hBaseMatch hVerified
  have hEq : codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
      publishCasAdvance activeRev ceiling expectedBase bytesVerified := by
    subst hBaseMatch; subst hVerified; subst hEvidence
    simp [codePublishCasStep, publishCasAdvance, hUnderCeiling]
  rw [hEq]
  exact ⟨rfl, hm.1, hm.2.2⟩

theorem codeAtomicPublishRefinesModel_witness :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧ evidenceValid = true :=
  ⟨1, 4, 1, true, true, atomicPublishCasValid 1 4 1 true, by decide, rfl, rfl, rfl⟩

theorem codeAtomicPublishRefinesModel_drop_hUnderCeiling :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      expectedBase = activeRev ∧ bytesVerified = true ∧ evidenceValid = true ∧
      ¬ (activeRev < ceiling) ∧
      ¬ (codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
         codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling) :=
  ⟨4, 4, 4, true, true, atomicPublishCasValid 4 4 4 true, rfl, rfl, rfl, by decide, by decide⟩

theorem codeAtomicPublishRefinesModel_drop_hBaseMatch :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ bytesVerified = true ∧ evidenceValid = true ∧
      ¬ (expectedBase = activeRev) ∧
      ¬ (codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
         codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling) :=
  ⟨1, 4, 0, true, true, atomicPublishCasValid 1 4 0 true, by decide, rfl, rfl, by decide, by decide⟩

theorem codeAtomicPublishRefinesModel_drop_hVerified :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ evidenceValid = true ∧
      ¬ (bytesVerified = true) ∧
      ¬ (codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
         codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling) :=
  ⟨1, 4, 1, false, true, atomicPublishCasValid 1 4 1 false, by decide, rfl, rfl, by decide, by decide⟩

theorem codeAtomicPublishRefinesModel_drop_hEvidence :
    ∃ (activeRev ceiling expectedBase : Nat) (bytesVerified evidenceValid : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧
      ¬ (evidenceValid = true) ∧
      ¬ (codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ∧
         codePublishCasStep activeRev ceiling expectedBase bytesVerified evidenceValid ≤ ceiling) :=
  ⟨1, 4, 1, true, false, atomicPublishCasValid 1 4 1 true, by decide, rfl, rfl, by decide, by decide⟩

-- === 15.15 SWB4_243 Stale Hot Reload (`v4_publish/cas_predicates.mbt`) ===

def codeHotReloadActivates (currentTicket activeTicket incomingTicket : Nat)
    (digestVerified : Bool) : Bool :=
  decide (incomingTicket = currentTicket) &&
  decide (activeTicket ≤ incomingTicket) &&
  digestVerified

theorem codeHotReloadRefusesStale
    (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool)
    (_hModel : activeTicket < currentTicket → incomingTicket = currentTicket →
      digestVerified = true →
      activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
      activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket)
    (hStaleOrUnverified : incomingTicket ≠ currentTicket ∨ incomingTicket < activeTicket ∨ digestVerified = false) :
    ¬ (codeHotReloadActivates currentTicket activeTicket incomingTicket digestVerified = true) := by
  intro hOk
  unfold codeHotReloadActivates at hOk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hOk
  rcases hOk with ⟨⟨hEq, hLe⟩, hVer⟩
  rcases hStaleOrUnverified with h | h | h
  · exact h hEq
  · exact Nat.not_lt_of_ge hLe h
  · rw [h] at hVer; cases hVer

theorem codeHotReloadRefusesStale_witness :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      (activeTicket < currentTicket → incomingTicket = currentTicket →
        digestVerified = true →
        activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
        activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket) ∧
      (incomingTicket ≠ currentTicket ∨ incomingTicket < activeTicket ∨ digestVerified = false) :=
  ⟨3, 2, 1, true, hotReloadActivationValid 3 2 1 true, Or.inl (by decide)⟩

theorem codeHotReloadRefusesStale_drop_hStaleOrUnverified :
    ∃ (currentTicket activeTicket incomingTicket : Nat) (digestVerified : Bool),
      (activeTicket < currentTicket → incomingTicket = currentTicket →
        digestVerified = true →
        activeTicket < activateHotReload currentTicket activeTicket incomingTicket digestVerified ∧
        activateHotReload currentTicket activeTicket incomingTicket digestVerified = currentTicket) ∧
      ¬ (incomingTicket ≠ currentTicket ∨ incomingTicket < activeTicket ∨ digestVerified = false) ∧
      ¬ (¬ (codeHotReloadActivates currentTicket activeTicket incomingTicket digestVerified = true)) :=
  ⟨3, 2, 3, true, hotReloadActivationValid 3 2 3 true, by decide, fun h => h (by decide)⟩

-- === 15.16 SWB4_246 Monotonic Artifact Rollback CAS (`v4_publish/cas_predicates.mbt`) ===

def codeRollbackCasStep (activeRev ceiling expectedBase targetPriorRev : Nat)
    (bytesVerified authorityCurrent targetAdmitted : Bool) : Nat :=
  if authorityCurrent && targetAdmitted && bytesVerified &&
     decide (0 < activeRev) && decide (0 < targetPriorRev) &&
     decide (targetPriorRev ≤ activeRev) && decide (expectedBase = activeRev) &&
     decide (activeRev < ceiling)
  then activeRev + 1
  else activeRev

theorem codeRollbackCasRefinesModel
    (activeRev ceiling expectedBase targetPriorRev : Nat)
    (bytesVerified authorityCurrent targetAdmitted : Bool)
    (hModel : activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
      activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
      publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
      publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling)
    (hUnderCeiling : activeRev < ceiling)
    (hBaseMatch : expectedBase = activeRev)
    (hVerified : bytesVerified = true)
    (hPriorValid : 0 < targetPriorRev ∧ targetPriorRev ≤ activeRev)
    (hAuthority : authorityCurrent = true)
    (hAdmitted : targetAdmitted = true) :
    codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
      publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
    activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
    codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling := by
  have hm := hModel hUnderCeiling hBaseMatch hVerified
  have hPosRev : 0 < activeRev := Nat.lt_of_lt_of_le hPriorValid.1 hPriorValid.2
  have hEq : codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
      publishCasAdvance activeRev ceiling expectedBase bytesVerified := by
    subst hBaseMatch; subst hVerified; subst hAuthority; subst hAdmitted
    simp [codeRollbackCasStep, publishCasAdvance, hUnderCeiling, hPosRev, hPriorValid.1, hPriorValid.2]
  rw [hEq]
  exact ⟨rfl, hm.1, hm.2.2⟩

theorem codeRollbackCasRefinesModel_witness :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      authorityCurrent = true ∧ targetAdmitted = true :=
  ⟨2, 4, 2, 1, true, true, true, atomicPublishCasValid 2 4 2 true,
    by decide, rfl, rfl, ⟨by decide, by decide⟩, rfl, rfl⟩

theorem codeRollbackCasRefinesModel_drop_hUnderCeiling :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      expectedBase = activeRev ∧ bytesVerified = true ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      authorityCurrent = true ∧ targetAdmitted = true ∧
      ¬ (activeRev < ceiling) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨4, 4, 4, 1, true, true, true, atomicPublishCasValid 4 4 4 true,
    rfl, rfl, ⟨by decide, by decide⟩, rfl, rfl, by decide, by decide⟩

theorem codeRollbackCasRefinesModel_drop_hBaseMatch :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ bytesVerified = true ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      authorityCurrent = true ∧ targetAdmitted = true ∧
      ¬ (expectedBase = activeRev) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨2, 4, 1, 1, true, true, true, atomicPublishCasValid 2 4 1 true,
    by decide, rfl, ⟨by decide, by decide⟩, rfl, rfl, by decide, by decide⟩

theorem codeRollbackCasRefinesModel_drop_hVerified :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      authorityCurrent = true ∧ targetAdmitted = true ∧
      ¬ (bytesVerified = true) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨2, 4, 2, 1, false, true, true, atomicPublishCasValid 2 4 2 false,
    by decide, rfl, ⟨by decide, by decide⟩, rfl, rfl, by decide, by decide⟩

theorem codeRollbackCasRefinesModel_drop_hPriorValid :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧
      authorityCurrent = true ∧ targetAdmitted = true ∧
      ¬ (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨2, 4, 2, 3, true, true, true, atomicPublishCasValid 2 4 2 true,
    by decide, rfl, rfl, rfl, rfl, by decide, by decide⟩

theorem codeRollbackCasRefinesModel_drop_hAuthority :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      targetAdmitted = true ∧
      ¬ (authorityCurrent = true) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨2, 4, 2, 1, true, false, true, atomicPublishCasValid 2 4 2 true,
    by decide, rfl, rfl, ⟨by decide, by decide⟩, rfl, by decide, by decide⟩

theorem codeRollbackCasRefinesModel_drop_hAdmitted :
    ∃ (activeRev ceiling expectedBase targetPriorRev : Nat)
      (bytesVerified authorityCurrent targetAdmitted : Bool),
      (activeRev < ceiling → expectedBase = activeRev → bytesVerified = true →
        activeRev < publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified = activeRev + 1 ∧
        publishCasAdvance activeRev ceiling expectedBase bytesVerified ≤ ceiling) ∧
      activeRev < ceiling ∧ expectedBase = activeRev ∧ bytesVerified = true ∧
      (0 < targetPriorRev ∧ targetPriorRev ≤ activeRev) ∧
      authorityCurrent = true ∧
      ¬ (targetAdmitted = true) ∧
      ¬ (codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted =
          publishCasAdvance activeRev ceiling expectedBase bytesVerified ∧
         activeRev < codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ∧
         codeRollbackCasStep activeRev ceiling expectedBase targetPriorRev bytesVerified authorityCurrent targetAdmitted ≤ ceiling) :=
  ⟨2, 4, 2, 1, true, true, false, atomicPublishCasValid 2 4 2 true,
    by decide, rfl, rfl, ⟨by decide, by decide⟩, rfl, by decide, by decide⟩

end JenevelleV4

-- Axiom audit for every exported v4 theorem (must contain only standard axioms)
#print axioms JenevelleV4.sceneGraphCommitValid
#print axioms JenevelleV4.sceneGraphInvalidKeepsRev
#print axioms JenevelleV4.topoStepAcyclic
#print axioms JenevelleV4.animTransitionValid
#print axioms JenevelleV4.animTransitionRefusesInvalid
#print axioms JenevelleV4.workerReplyValid
#print axioms JenevelleV4.backendFallbackToWebGL2
#print axioms JenevelleV4.backendSelectTotal
#print axioms JenevelleV4.contextRecoveryPreservesSnapshot
#print axioms JenevelleV4.arenaLeaseRetireValid
#print axioms JenevelleV4.publishedArenaImmutable
#print axioms JenevelleV4.sliceFitsEndBound
#print axioms JenevelleV4.rendererHandleGenValid
#print axioms JenevelleV4.staleRendererHandleRefused
#print axioms JenevelleV4.glbAccessorSpanBound
#print axioms JenevelleV4.glbHeaderChunkExact
#print axioms JenevelleV4.reviewIdentityAdmitValid
#print axioms JenevelleV4.reviewPolishGateValid
#print axioms JenevelleV4.jobSettlementValid
#print axioms JenevelleV4.publicationEvidenceValid
#print axioms JenevelleV4.atomicPublishCasValid
#print axioms JenevelleV4.hotReloadActivationValid
#print axioms JenevelleV4.staleHotReloadRefused
#print axioms JenevelleV4.codeSceneGraphInitRefines
#print axioms JenevelleV4.codeSceneGraphStepMatchesModel
#print axioms JenevelleV4.codeSceneGraphRefusesInvalid
#print axioms JenevelleV4.codeSlabSubsliceSound
#print axioms JenevelleV4.codeSliceBoundsRefusesInvalid
#print axioms JenevelleV4.codeWorkerReplyStepMatchesModel
#print axioms JenevelleV4.codeWorkerReplyRefusesStale
#print axioms JenevelleV4.codeBackendSelectRefinesModel
#print axioms JenevelleV4.codeLeaseInitAndPublishRefines
#print axioms JenevelleV4.codeArenaLeaseRefinesModel
#print axioms JenevelleV4.codeHandleGenRefusesStale
#print axioms JenevelleV4.codeGlbHeaderRefusesInvalid
#print axioms JenevelleV4.codeGlbAccessorRefusesOverrun
#print axioms JenevelleV4.codeReviewIdentityRefusesStale
#print axioms JenevelleV4.codeReviewStageRefinesModel
#print axioms JenevelleV4.codeHumanApprovalRefinement
#print axioms JenevelleV4.codeCaptureSampleRefusesInvalid
#print axioms JenevelleV4.codePubEvidenceRefusesUnvalidated
#print axioms JenevelleV4.codeAtomicPublishRefinesModel
#print axioms JenevelleV4.codeHotReloadRefusesStale
#print axioms JenevelleV4.codeRollbackCasRefinesModel
