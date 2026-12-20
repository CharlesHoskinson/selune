/-
  Standalone axiom-hygiene and concrete negative/positive control checks for
  `proofs/jasmin/lean/JasminRewriteGateProofs.lean` (`Q12-04`..`Q12-20`).
-/
import JasminRewriteGateProofs

namespace JasminRewriteGateNegControl

open JasminRewriteGateProofs

private def okObs (lv : EvidenceLevel) : SingleObs :=
  { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
    isPassing := true, level := lv, treeMatch := true, dirtyCount := Nat.zero,
    toolchainPinned := true, readsCount := Nat.succ Nat.zero, exactMethodMatch := true,
    exitCode := Nat.zero, candDigestMatch := true, commandInvocationValid := true,
    executionLogAttested := true }

private def okBuild : BuildObs :=
  { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
    isPassing := true, treeMatch := true, dirtyCount := Nat.zero, toolchainPinned := true,
    readsCount := Nat.succ (Nat.succ Nat.zero), exactMethodMatch := true, exitCode := Nat.zero,
    candJazzReadMatch := true, jasmincBinReadMatch := true, envMatch := true,
    flagsMatch := true, stackZeroMatch := true, emittedAsmValid := true, emittedBinValid := true,
    commandInvocationValid := true, executionLogAttested := true }

private def baseCandidate : RewriteCandidateState :=
  { arch := .x86_64
  , jasmincBinMeasuredMatch := true
  , refJazzMeasuredMatch := true
  , refEcMeasuredMatch := true
  , ecExtract :=
      { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
        isPassing := true, level := .l1, treeMatch := true, dirtyCount := Nat.zero,
        toolchainPinned := true, readsCount := Nat.succ (Nat.succ Nat.zero),
        exactMethodMatch := true, exitCode := Nat.zero, candReadMatch := true,
        jasmin2ecPinReadMatch := true, extractedEcRecorded := true,
        commandInvocationValid := true, executionLogAttested := true }
  , ecEquiv :=
      { present := true, gateVerified := true, independentEnvelope := true, isEvidence := true,
        isProved := true, level := .l2, treeMatch := true, dirtyCount := Nat.zero,
        toolchainPinned := true, readsCount := Nat.succ (Nat.succ (Nat.succ Nat.zero)),
        exactMethodMatch := true, exitCode := Nat.zero, refSubjectMatch := true,
        refEcReadMatch := true, extractedEcReadMatch := true, easycryptPinReadMatch := true,
        candDigestMatch := true, goalContractMatch := true, parentLinksExtract := true,
        commandInvocationValid := true, executionLogAttested := true }
  , ctDoit := okObs .l1
  , ctSct := okObs .l1
  , checkSafety := okObs .l1
  , binaryErasure := okObs .l0
  , build1 := okBuild
  , build2 := okBuild
  , buildsDistinct := true
  , emittedAsmBuildsEqual := true
  , candAsmMeasuredMatch := true
  , emittedBinBuildsEqual := true
  , missingSlhOps := Nat.zero
  , slhCountShortfalls := Nat.zero
  , stackZeroMatch := true
  , compileFlagsMatch := true
  , hasNewInstr := false
  , hwDiff := okObs .l0
  , hwDiffRefBinReadMatch := true
  , hwDiffCoversAllNew := true
  }

/-- Positive control: valid candidate with all observations passes (`accepted`). -/
theorem pos_valid_candidate_accepted :
    evaluateRewriteGate baseCandidate = GateDecision.accepted :=
  rfl

/-- Negative control 1 (`Q12-04`): diff-test-only L0 candidate without Proved L2
    EasyCrypt equivalence is rejected. -/
theorem neg_q12_04_diff_test_only_rejected :
    let cand : RewriteCandidateState :=
      { baseCandidate with
        ecEquiv := { baseCandidate.ecEquiv with isProved := false, level := .l0, exactMethodMatch := false } }
    evaluateRewriteGate cand = GateDecision.rejected :=
  rfl

/-- Negative control 1b (`W4-05` / `Q12-04`): extraction alone without equivalence proof,
    empty reads, missing independent envelope, unpinned toolchain, or missing parent link
    are each strictly rejected (never accepted). -/
theorem neg_w4_05_synthetic_and_extraction_only_rejected :
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with present := false } } = GateDecision.needsRun ∧
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with parentLinksExtract := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with independentEnvelope := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with toolchainPinned := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ctDoit := { baseCandidate.ctDoit with readsCount := Nat.zero } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecExtract := { baseCandidate.ecExtract with present := false } } = GateDecision.needsRun :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- Negative control 2 (`Q12-13`): missing binary erasure receipt yields `needsRun`. -/
theorem neg_q12_13_missing_erasure_needs_run :
    let cand : RewriteCandidateState :=
      { baseCandidate with
        binaryErasure := { baseCandidate.binaryErasure with present := false } }
    evaluateRewriteGate cand = GateDecision.needsRun :=
  rfl

/-- Negative control 3 (`Q12-14` + `Q12-13`): new instruction without hw diff receipt
    yields `needsRun`. -/
theorem neg_q12_14_new_instr_missing_hw_diff_needs_run :
    let cand : RewriteCandidateState :=
      { baseCandidate with
        hasNewInstr := true,
        hwDiff := { baseCandidate.hwDiff with present := false } }
    evaluateRewriteGate cand = GateDecision.needsRun :=
  rfl

/-- Negative control 4 (`Q12-08`, `Q12-09`, `Q12-11`): dropped SLH operator, mismatched
    `-stack-zero`, or altered compile flags are each rejected. -/
theorem neg_q12_08_09_11_slh_stack_flags_rejected :
    evaluateRewriteGate { baseCandidate with missingSlhOps := Nat.succ Nat.zero } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with stackZeroMatch := false } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with compileFlagsMatch := false } = GateDecision.rejected :=
  ⟨rfl, rfl, rfl⟩

/-- Negative control 5 (`Q12-20`): AArch64 L2 claim or enabled AArch64 rewrite lane
    is strictly rejected by `validateCryptoPack`. -/
theorem neg_q12_20_aarch64_l2_and_rewrite_rejected :
    validateCryptoPack [{ arch := .aarch64, level := .l2, definesRewriteLane := false }] = false ∧
    validateCryptoPack [{ arch := .aarch64, level := .l1, definesRewriteLane := true }] = false ∧
    validateCryptoPack [{ arch := .aarch64, level := .l1, definesRewriteLane := false },
                        { arch := .x86_64,  level := .l2, definesRewriteLane := true }] = true :=
  ⟨rfl, rfl, rfl⟩

/-- Negative control 6 (`Q12-15`, `Q12-16`, `W4-07`): unreproduced, unparseable-hex,
    or unbound counterexamples and proof-goals misclassified as counterexamples are
    strictly rejected; reproduced hex-parseable replay-bound diff-test counterexample
    and proof-goal diagnostic are accepted. -/
theorem neg_q12_15_16_feedback_controls :
    validateFeedback { origin := .differentialTest, kind := .counterexample,
                       reproduced := false, validHexInput := true, validHexOutputs := true,
                       outputsDiverge := true, replayBound := true } = false ∧
    validateFeedback { origin := .differentialTest, kind := .counterexample,
                       reproduced := true, validHexInput := false, validHexOutputs := false,
                       outputsDiverge := true, replayBound := false } = false ∧
    validateFeedback { origin := .differentialTest, kind := .counterexample,
                       reproduced := true, validHexInput := true, validHexOutputs := true,
                       outputsDiverge := true, replayBound := false } = false ∧
    validateFeedback { origin := .easyCryptProofGoal, kind := .counterexample,
                       reproduced := true, validHexInput := true, validHexOutputs := true,
                       outputsDiverge := true, replayBound := true } = false ∧
    validateFeedback { origin := .differentialTest, kind := .counterexample,
                       reproduced := true, validHexInput := true, validHexOutputs := true,
                       outputsDiverge := true, replayBound := true } = true ∧
    validateFeedback { origin := .easyCryptProofGoal, kind := .diagnostic,
                       reproduced := false, validHexInput := false, validHexOutputs := false,
                       outputsDiverge := false, replayBound := false } = true :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- Negative control 1c (`W4-06`): unmeasured ref `.ec`, unmeasured `jasminc` binary,
    missing build 2, non-distinct builds, missing candidate `.s`, or hw-diff missing ref binary
    are each strictly rejected/NEEDS-RUN (never accepted). -/
theorem neg_w4_06_measured_inputs_and_dual_builds_rejected :
    evaluateRewriteGate { baseCandidate with refEcMeasuredMatch := false } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with jasmincBinMeasuredMatch := false } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with build2 := { okBuild with present := false } } = GateDecision.needsRun ∧
    evaluateRewriteGate { baseCandidate with buildsDistinct := false } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with candAsmMeasuredMatch := false } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with hasNewInstr := true, hwDiffRefBinReadMatch := false } = GateDecision.rejected :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- Negative control 1d (`W4-05` / `W4-06`): version-only command invocations or
    missing/unattested execution/build logs on EasyCrypt, jasmin2ec, jasmin-ct,
    and jasminc dual builds are each strictly rejected (never accepted). -/
theorem neg_w4_05_version_only_and_unattested_rejected :
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with commandInvocationValid := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecEquiv := { baseCandidate.ecEquiv with executionLogAttested := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecExtract := { baseCandidate.ecExtract with commandInvocationValid := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ecExtract := { baseCandidate.ecExtract with executionLogAttested := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ctDoit := { baseCandidate.ctDoit with commandInvocationValid := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with ctDoit := { baseCandidate.ctDoit with executionLogAttested := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with build1 := { baseCandidate.build1 with commandInvocationValid := false } } = GateDecision.rejected ∧
    evaluateRewriteGate { baseCandidate with build2 := { baseCandidate.build2 with executionLogAttested := false } } = GateDecision.rejected :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

#print axioms JasminRewriteGateProofs.rewriteGateRequiresEasyCryptEquiv
#print axioms JasminRewriteGateProofs.rewriteGateRejectsExtractionWithoutProof
#print axioms JasminRewriteGateProofs.rewriteGateRejectsSyntheticOrEmptyReads
#print axioms JasminRewriteGateProofs.rewriteGateRequiresMeasuredInputsAndDualBuilds
#print axioms JasminRewriteGateProofs.rewriteGateMissingObsIsNeedsRun
#print axioms JasminRewriteGateProofs.rewriteGatePreservesSlhAndFlags
#print axioms JasminRewriteGateProofs.rewriteGateCapsAArch64AtL1
#print axioms JasminRewriteGateProofs.rewriteGateRejectsUnreproducedCounterexample
#print axioms JasminRewriteGateProofs.rewriteGateRejectsProofGoalAsCounterexample
#print axioms JasminRewriteGateProofs.rewriteGateRejectsVersionOnlyCommand

end JasminRewriteGateNegControl
