// Jenevelle v4 ReviewGateModel (SWB4-124, SWB4-126).
// Covers: review stage progression (Draft -> Blocking -> Spline -> PolishApproved)
// requiring current-revision checklist/metrics and explicit human final approval.
// Out of scope: VLM advisory critique generation and HTML report formatting.
module review_gate {
  pure val defect = 0

  // Stage: 0 = Draft, 1 = Blocking, 2 = Spline, 3 = PolishApproved
  type GateState = {
    rev: int,
    stage: int,
    metricsRev: int,
    checklistRev: int,
    humanApprovalRev: int,
    stageEvidenced: bool,
    polishHumanApproved: bool
  }

  var s: GateState

  action init = s' = {
    rev: 1,
    stage: 0,
    metricsRev: 0,
    checklistRev: 0,
    humanApprovalRev: 0,
    stageEvidenced: true,
    polishHumanApproved: true
  }

  action recordMetrics = all {
    s.metricsRev != s.rev,
    s' = s.with("metricsRev", s.rev)
  }

  action recordChecklist = all {
    s.checklistRev != s.rev,
    s' = s.with("checklistRev", s.rev)
  }

  action recordHumanApproval = all {
    s.metricsRev == s.rev,
    s.checklistRev == s.rev,
    s.humanApprovalRev != s.rev,
    s' = s.with("humanApprovalRev", s.rev)
  }

  action bumpRevision = all {
    s.rev < 3,
    s' = s.with("rev", s.rev + 1)
          .with("stage", 0)
          .with("stageEvidenced", true)
          .with("polishHumanApproved", true)
  }

  // Advancing from Draft to Blocking requires current metrics and checklist.
  // defect == 1 omits the current-revision evidence check.
  action advanceBlocking = {
    val hasEvidence = (s.metricsRev == s.rev and s.checklistRev == s.rev)
    all {
      s.stage == 0,
      if (defect == 1) true else hasEvidence,
      s' = s.with("stage", 1).with("stageEvidenced", hasEvidence)
    }
  }

  action advanceSpline = all {
    s.stage == 1,
    s.metricsRev == s.rev,
    s.checklistRev == s.rev,
    s' = s.with("stage", 2).with("stageEvidenced", true)
  }

  // Final Polish approval requires current metrics, checklist, AND explicit human approval.
  // defect == 2 accepts polish without human approval for the current revision.
  action approvePolish = {
    val hasHuman = (s.humanApprovalRev == s.rev)
    all {
      s.stage == 2,
      s.metricsRev == s.rev,
      s.checklistRev == s.rev,
      if (defect == 2) true else hasHuman,
      s' = s.with("stage", 3)
            .with("stageEvidenced", true)
            .with("polishHumanApproved", hasHuman)
    }
  }

  action idle = s' = s

  action step = any {
    recordMetrics,
    recordChecklist,
    recordHumanApproval,
    bumpRevision,
    advanceBlocking,
    advanceSpline,
    approvePolish,
    idle
  }

  val inv_stage_evidence_current = (s.stage > 0) implies s.stageEvidenced
  val inv_human_final_approval = (s.stage == 3) implies (s.polishHumanApproved and s.humanApprovalRev == s.rev)
  val inv_all = and { inv_stage_evidence_current, inv_human_final_approval }
  val wit_polish_approved = s.stage == 3 and s.stageEvidenced and s.polishHumanApproved and s.humanApprovalRev == s.rev
  val not_wit_polish_approved = not(wit_polish_approved)
}
