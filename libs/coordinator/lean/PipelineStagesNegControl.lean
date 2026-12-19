/-
  Standalone axiom-hygiene and concrete negative-control counterexamples for
  `libs/coordinator/lean/PipelineStagesProofs.lean` (ALL 30 Q13 L3 theorems).
  Verify with `elan run leanprover/lean4:v4.36.0 lean`.
-/
import PipelineStagesProofs

namespace PipelineStagesNegControl

open PipelineStagesProofs

/-- Q13-01 negative control: direct skip Stage 3 -> Stage 4b or Stage 5 is rejected. -/
theorem neg_stage3_skip_rejected :
    isValidStageStep .stage3 .stage4b = false ∧
    isValidStageStep .stage3 .stage5 = false :=
  ⟨rfl, rfl⟩

/-- Q13-02 negative control: worker-lane evidence Receipt cannot advance a stage. -/
theorem neg_worker_receipt_cannot_advance :
    canAdvanceStage {
      current := .stage1, target := .stage2, hasGateReceipt := true,
      gateIssuer := .backendLane, gateKind := .evidence, gateAdvancing := true,
      stage4aStop := none, stage4bAdvancingGate := false
    } = false :=
  rfl

/-- W3-09 negative control: non-advancing Stage-2 gate (`gateAdvancing = false`) cannot advance Stage 2 -> Stage 3. -/
theorem neg_stage2_non_advancing_rejected :
    canAdvanceStage {
      current := .stage2, target := .stage3, hasGateReceipt := true,
      gateIssuer := .masterCoordinator, gateKind := .gate, gateAdvancing := false,
      stage4aStop := none, stage4bAdvancingGate := false
    } = false :=
  rfl

/-- Q13-10 / Q13-11 negative control: L0 attainable target and floor > target fail Stage 2. -/
theorem neg_stage2_infeasible_rejected :
    stage2RowFeasible 0 0 = false ∧ stage2RowFeasible 1 2 = false :=
  ⟨rfl, rfl⟩

/-- Q13-27 / Q13-30 / Q13-31 negative control: tie g = 2*nf and p95 regression > baseline*(1+nf) rejected. -/
theorem neg_abba_tie_and_p95_rejected :
    abbaSelectorAccepts {
      incumbentId := 1, pairedBaselineId := 1, scale := 5,
      gainScaled := 2, nfScaled := 1, baselineP95 := 5, candidateP95 := 5
    } = false ∧
    abbaSelectorAccepts {
      incumbentId := 1, pairedBaselineId := 1, scale := 5,
      gainScaled := 3, nfScaled := 1, baselineP95 := 5, candidateP95 := 7
    } = false :=
  ⟨rfl, rfl⟩

/-- Q13-34 / Q13-46 negative control (Erratum E2): 1 candidate exhausting retries from streak 0 does NOT open a checker fault. -/
theorem neg_e2_single_candidate_no_fault :
    shouldOpenCheckerFault (nextConsecutiveToolErrorCount 0 .toolError) = false :=
  rfl

/-- Q13-16 / Q13-48 negative control (Erratum E3): Stage 4b soundness block blocks Stage 5 even if advancing flag were true. -/
theorem neg_e3_stage4b_soundness_block_blocks_stage5 :
    stage4bFallback 0 .soundnessBlock true = .blockStage5Keep4a :=
  rfl

/-- Q13-43 negative control: Stage 6 fallback does NOT apply to Stage 4b. -/
theorem neg_stage6_fallback_not_applicable_to_4b :
    finalizeStage6 .stage4b 0 true = .notApplicableNonStage6 :=
  rfl

#print axioms PipelineStagesProofs.pipelineStageOrder
#print axioms PipelineStagesProofs.stageAdvanceRequiresGateReceipt
#print axioms PipelineStagesProofs.stageAdvanceRequiresAdvancingGate
#print axioms PipelineStagesProofs.gateReceiptRequiresMatchingReplay
#print axioms PipelineStagesProofs.gateReceiptRequiresApprovedAudit
#print axioms PipelineStagesProofs.runOpenReceiptStage1Parent
#print axioms PipelineStagesProofs.stageGateReceiptBindsEvidence
#print axioms PipelineStagesProofs.stage2AttainableTarget
#print axioms PipelineStagesProofs.listedAssumptionExcluded
#print axioms PipelineStagesProofs.stage2FailsOnTargetL0
#print axioms PipelineStagesProofs.stage2FailsOnFloorExceedsTarget
#print axioms PipelineStagesProofs.stage4aDoneRequiresAllSatisfied
#print axioms PipelineStagesProofs.stage4aNoSpeedComparison
#print axioms PipelineStagesProofs.stage4bRequires4aDoneGate
#print axioms PipelineStagesProofs.stage5Requires4bGateReceipt
#print axioms PipelineStagesProofs.stage4bAdvancingFallbackTo4a
#print axioms PipelineStagesProofs.rejectVerdictOrLevelRegression
#print axioms PipelineStagesProofs.rejectAddedAxiom
#print axioms PipelineStagesProofs.rejectFailedSecurityGate
#print axioms PipelineStagesProofs.selectorUsesIncumbentBaseline
#print axioms PipelineStagesProofs.selectorAcceptanceInequality
#print axioms PipelineStagesProofs.retryCapOnToolErrorOrTimeout
#print axioms PipelineStagesProofs.rejectCandidateAfterThirdAttempt
#print axioms PipelineStagesProofs.openCheckerFaultThreeCandidates
#print axioms PipelineStagesProofs.stage4aStopTriggerSet
#print axioms PipelineStagesProofs.stage4bAnd6StopTriggerSet
#print axioms PipelineStagesProofs.stopTriggerPrecedenceOrder
#print axioms PipelineStagesProofs.nonDone4aBlocks4b
#print axioms PipelineStagesProofs.contractDigestChangeReturnsStage2
#print axioms PipelineStagesProofs.stage6FailedSearchKeepsReference
#print axioms PipelineStagesProofs.resetConsecutiveCheckerToolErrorCount

end PipelineStagesNegControl
