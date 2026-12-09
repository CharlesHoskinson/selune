///|
/// Stale review input refusal (`SWB4-123`), review stage progression state
/// machine (`SWB4-124`), and human final approval + intervention tracking (`SWB4-126`).

///|
/// Pinned technical evidence package attached to a candidate revision (`SWB4-123`, `SWB4-124`).
#derive(Eq, Debug)
pub(all) struct ReviewEvidence {
  scene_revision : String
  artifact_digest : String
  clip_id : String
  sample_clock : RationalRate
  criteria_version : String
  blender_capture_digest : String
  browser_capture_digest : String
  checklist_id : String
  metrics_verdict : Verdict
  metric_report_digest : String
}

///|
/// Submitted approval action (`SWB4-124`, `SWB4-126`).
#derive(Eq, Debug)
pub(all) struct ApprovalAction {
  actor_id : String
  actor_kind : ActorKind
  scene_revision : String
  artifact_digest : String
  clip_id : String
  sample_clock : RationalRate
  criteria_version : String
  blender_capture_digest : String
  browser_capture_digest : String
  approved_stage : ReviewStage
  notes : String
  timestamp_utc : String
}

///|
/// Authored manual intervention or repair recorded honestly against the shot (`SWB4-126`).
#derive(Eq, Debug)
pub(all) struct InterventionRecord {
  intervention_id : String
  actor_id : String
  scene_revision : String
  stage : ReviewStage
  kind : String
  summary : String
}

///|
/// Immutable recorded human approval bound to revision, capture digests, criteria,
/// and exact intervention count (`SWB4-126`).
#derive(Eq, Debug)
pub(all) struct HumanApprovalRecord {
  actor_id : String
  scene_revision : String
  artifact_digest : String
  clip_id : String
  sample_clock : RationalRate
  criteria_version : String
  blender_capture_digest : String
  browser_capture_digest : String
  stage : ReviewStage
  intervention_count : Int
  interventions : Array[InterventionRecord]
  notes : String
  timestamp_utc : String
}

///|
/// Audit trail entry emitted on every accepted stage transition, rejection, or revision bump (`SWB4-124`).
#derive(Eq, Debug)
pub(all) struct StageTransitionRecord {
  from_stage : ReviewStage
  to_stage : ReviewStage
  scene_revision : String
  checklist_id : String
  metric_report_digest : String
  approval_actor_id : String
  reason : String
}

///|
/// Immutable review controller state (`SWB4-123`, `SWB4-124`, `SWB4-126`).
#derive(Eq, Debug)
pub(all) struct ReviewController {
  context : ReviewContext
  stage : ReviewStage
  attached_evidence : ReviewEvidence?
  blocking_approval : HumanApprovalRecord?
  spline_approval : HumanApprovalRecord?
  polish_approval : HumanApprovalRecord?
  interventions : Array[InterventionRecord]
  history : Array[StageTransitionRecord]
}

///|
/// Construct a fresh `ReviewController` starting at `Draft`.
pub fn ReviewController::new(ctx : ReviewContext) -> Result[ReviewController, ReviewError] {
  if ctx.scene_revision == "" {
    return Err(EmptyEvidenceDigest("scene_revision"))
  }
  if ctx.artifact_digest == "" {
    return Err(EmptyEvidenceDigest("artifact_digest"))
  }
  if ctx.clip_id == "" {
    return Err(EmptyEvidenceDigest("clip_id"))
  }
  if ctx.criteria_version == "" {
    return Err(EmptyEvidenceDigest("criteria_version"))
  }
  if ctx.frame_count <= 0 {
    return Err(FrameOutOfRange(0, ctx.frame_count))
  }
  let reduced_rate = match RationalRate::new(ctx.rate.num, ctx.rate.den) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let clean_ctx : ReviewContext = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    rate: reduced_rate,
    frame_count: ctx.frame_count,
    criteria_version: ctx.criteria_version,
  }
  Ok({
    context: clean_ctx,
    stage: Draft,
    attached_evidence: None,
    blocking_approval: None,
    spline_approval: None,
    polish_approval: None,
    interventions: [],
    history: [],
  })
}

///|
/// Verify that `ReviewEvidence` strictly matches all five current revision identity keys
/// (`scene_revision`, `artifact_digest`, `clip_id`, `sample_clock`, `criteria_version`)
/// and has non-empty capture digests (`SWB4-123`).
pub fn verify_evidence_current(
  ctx : ReviewContext,
  ev : ReviewEvidence,
) -> Result[Unit, ReviewError] {
  if ev.scene_revision != ctx.scene_revision {
    return Err(StaleSceneRevision(ctx.scene_revision, ev.scene_revision))
  }
  if ev.artifact_digest != ctx.artifact_digest {
    return Err(StaleArtifactDigest(ctx.artifact_digest, ev.artifact_digest))
  }
  if ev.clip_id != ctx.clip_id {
    return Err(StaleClipId(ctx.clip_id, ev.clip_id))
  }
  if !ctx.rate.canonical_eq(ev.sample_clock) {
    return Err(
      StaleSampleClock(
        ctx.rate.to_canonical_string(),
        ev.sample_clock.to_canonical_string(),
      ),
    )
  }
  if ev.criteria_version != ctx.criteria_version {
    return Err(
      StaleCriteriaVersion(ctx.criteria_version, ev.criteria_version),
    )
  }
  if ev.blender_capture_digest == "" {
    return Err(EmptyEvidenceDigest("blender_capture_digest"))
  }
  if ev.browser_capture_digest == "" {
    return Err(EmptyEvidenceDigest("browser_capture_digest"))
  }
  if !v4_review_identity_strings_match(
    ctx,
    ev.scene_revision,
    ev.artifact_digest,
    ev.clip_id,
    ev.sample_clock,
    ev.criteria_version,
  ) {
    return Err(StaleSceneRevision(ctx.scene_revision, ev.scene_revision))
  }
  Ok(())
}

///|
/// Verify that an `ApprovalAction` matches the current revision, capture digests,
/// target stage, and carries an explicit named human actor (`SWB4-123`, `SWB4-126`).
pub fn verify_human_approval(
  ctx : ReviewContext,
  ev : ReviewEvidence,
  target_stage : ReviewStage,
  approval : ApprovalAction,
) -> Result[Unit, ReviewError] {
  if !v4_actor_is_human(approval.actor_kind) {
    return Err(NonHumanApproverRefused(approval.actor_kind.to_wire_string()))
  }
  if approval.actor_id == "" {
    return Err(EmptyApproverId)
  }
  if approval.approved_stage != target_stage {
    return Err(MissingHumanApproval(target_stage))
  }
  if approval.scene_revision != ctx.scene_revision {
    return Err(
      StaleSceneRevision(ctx.scene_revision, approval.scene_revision),
    )
  }
  if approval.artifact_digest != ctx.artifact_digest {
    return Err(
      StaleArtifactDigest(ctx.artifact_digest, approval.artifact_digest),
    )
  }
  if approval.clip_id != ctx.clip_id {
    return Err(StaleClipId(ctx.clip_id, approval.clip_id))
  }
  if !ctx.rate.canonical_eq(approval.sample_clock) {
    return Err(
      StaleSampleClock(
        ctx.rate.to_canonical_string(),
        approval.sample_clock.to_canonical_string(),
      ),
    )
  }
  if approval.criteria_version != ctx.criteria_version {
    return Err(
      StaleCriteriaVersion(ctx.criteria_version, approval.criteria_version),
    )
  }
  if approval.blender_capture_digest != ev.blender_capture_digest {
    return Err(
      StaleArtifactDigest(
        ev.blender_capture_digest,
        approval.blender_capture_digest,
      ),
    )
  }
  if approval.browser_capture_digest != ev.browser_capture_digest {
    return Err(
      StaleArtifactDigest(
        ev.browser_capture_digest,
        approval.browser_capture_digest,
      ),
    )
  }
  Ok(())
}

///|
/// Attach current-revision evidence to the review controller (`SWB4-123`).
/// Refuses stale evidence without mutating state.
pub fn ReviewController::attach_evidence(
  self : ReviewController,
  ev : ReviewEvidence,
) -> Result[ReviewController, ReviewError] {
  match verify_evidence_current(self.context, ev) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok({
    context: self.context,
    stage: self.stage,
    attached_evidence: Some(ev),
    blocking_approval: self.blocking_approval,
    spline_approval: self.spline_approval,
    polish_approval: self.polish_approval,
    interventions: self.interventions,
    history: self.history,
  })
}

///|
/// Record an authored manual intervention or repair honestly against the shot (`SWB4-126`).
pub fn ReviewController::record_intervention(
  self : ReviewController,
  intervention_id : String,
  actor_id : String,
  kind : String,
  summary : String,
) -> Result[ReviewController, ReviewError] {
  if actor_id == "" {
    return Err(EmptyApproverId)
  }
  if intervention_id == "" {
    return Err(EmptyEvidenceDigest("intervention_id"))
  }
  let next_interventions : Array[InterventionRecord] = []
  for item in self.interventions {
    next_interventions.push(item)
  }
  next_interventions.push({
    intervention_id,
    actor_id,
    scene_revision: self.context.scene_revision,
    stage: self.stage,
    kind,
    summary,
  })
  Ok({
    context: self.context,
    stage: self.stage,
    attached_evidence: self.attached_evidence,
    blocking_approval: self.blocking_approval,
    spline_approval: self.spline_approval,
    polish_approval: self.polish_approval,
    interventions: next_interventions,
    history: self.history,
  })
}

///|
/// Advance the shot by exactly one review stage (`Draft -> BlockingApproved ->
/// SplineApproved -> PolishApproved`) (`SWB4-124`, `SWB4-126`).
/// Refuses stage skips, stale evidence, failing/non-pass metrics, missing checklist,
/// and missing or non-human approval (e.g., vision-model critique).
pub fn ReviewController::advance_stage(
  self : ReviewController,
  target : ReviewStage,
  ev : ReviewEvidence,
  approval : ApprovalAction,
) -> Result[ReviewController, ReviewError] {
  let curr_code = v4_stage_code(self.stage)
  let target_code = v4_stage_code(target)

  // Check stage progression order first to report stage skips explicitly.
  if curr_code >= 3 || target_code != curr_code + 1 {
    return Err(InvalidStageTransition(self.stage, target))
  }

  // Enforce current-revision identity (`SWB4-123`).
  match verify_evidence_current(self.context, ev) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Enforce required technical checklist & passing metrics (`SWB4-124`).
  if ev.checklist_id == "" {
    return Err(MissingStageEvidence(target, "missing-checklist-id"))
  }
  if ev.metric_report_digest == "" {
    return Err(MissingStageEvidence(target, "missing-metric-report-digest"))
  }
  if !ev.metrics_verdict.is_positive_pass() ||
    !v4_verdict_is_pass_code(ev.metrics_verdict.to_code()) {
    return Err(
      MissingStageEvidence(
        target,
        "metrics-verdict-\{ev.metrics_verdict.to_wire_string()}",
      ),
    )
  }

  // Enforce explicit named human approval (`SWB4-124`, `SWB4-126`).
  match verify_human_approval(self.context, ev, target, approval) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Cross-check exported pure formal gate predicate (`N04` refinement binding).
  let step_ok = v4_stage_step_valid(curr_code, target_code, 1, 1, 1, 1)
  if !step_ok {
    return Err(InvalidStageTransition(self.stage, target))
  }
  if target == PolishApproved {
    let final_ok = v4_human_final_approval_valid(
      target_code,
      1,
      1,
      if v4_actor_is_human(approval.actor_kind) { 1 } else { 0 },
      if approval.actor_id != "" { 1 } else { 0 },
      if ev.blender_capture_digest != "" { 1 } else { 0 },
      if ev.browser_capture_digest != "" { 1 } else { 0 },
    )
    if !final_ok {
      return Err(MissingHumanApproval(PolishApproved))
    }
  }

  let copied_interventions : Array[InterventionRecord] = []
  for item in self.interventions {
    copied_interventions.push(item)
  }
  let record : HumanApprovalRecord = {
    actor_id: approval.actor_id,
    scene_revision: self.context.scene_revision,
    artifact_digest: self.context.artifact_digest,
    clip_id: self.context.clip_id,
    sample_clock: self.context.rate,
    criteria_version: self.context.criteria_version,
    blender_capture_digest: ev.blender_capture_digest,
    browser_capture_digest: ev.browser_capture_digest,
    stage: target,
    intervention_count: copied_interventions.length(),
    interventions: copied_interventions,
    notes: approval.notes,
    timestamp_utc: approval.timestamp_utc,
  }

  let next_history : Array[StageTransitionRecord] = []
  for h in self.history {
    next_history.push(h)
  }
  next_history.push({
    from_stage: self.stage,
    to_stage: target,
    scene_revision: self.context.scene_revision,
    checklist_id: ev.checklist_id,
    metric_report_digest: ev.metric_report_digest,
    approval_actor_id: approval.actor_id,
    reason: "stage-approved",
  })

  let next_blocking = match target {
    BlockingApproved => Some(record)
    _ => self.blocking_approval
  }
  let next_spline = match target {
    SplineApproved => Some(record)
    _ => self.spline_approval
  }
  let next_polish = match target {
    PolishApproved => Some(record)
    _ => self.polish_approval
  }

  Ok({
    context: self.context,
    stage: target,
    attached_evidence: Some(ev),
    blocking_approval: next_blocking,
    spline_approval: next_spline,
    polish_approval: next_polish,
    interventions: copied_interventions,
    history: next_history,
  })
}

///|
/// Explicitly reject or reopen a shot to an earlier review stage (`SWB4-124`),
/// clearing approvals downstream of `target`.
pub fn ReviewController::reject_and_reopen(
  self : ReviewController,
  target : ReviewStage,
  actor_id : String,
  reason : String,
) -> Result[ReviewController, ReviewError] {
  if actor_id == "" {
    return Err(EmptyApproverId)
  }
  let curr_code = v4_stage_code(self.stage)
  let target_code = v4_stage_code(target)
  if !v4_stage_reopen_valid(curr_code, target_code) {
    return Err(InvalidStageTransition(self.stage, target))
  }
  let next_history : Array[StageTransitionRecord] = []
  for h in self.history {
    next_history.push(h)
  }
  next_history.push({
    from_stage: self.stage,
    to_stage: target,
    scene_revision: self.context.scene_revision,
    checklist_id: "",
    metric_report_digest: "",
    approval_actor_id: actor_id,
    reason: if reason == "" { "reopened" } else { reason },
  })
  let next_blocking = if target_code >= 1 {
    self.blocking_approval
  } else {
    None
  }
  let next_spline = if target_code >= 2 { self.spline_approval } else { None }
  Ok({
    context: self.context,
    stage: target,
    attached_evidence: self.attached_evidence,
    blocking_approval: next_blocking,
    spline_approval: next_spline,
    polish_approval: None,
    interventions: self.interventions,
    history: next_history,
  })
}

///|
/// Bump the active revision (`SWB4-124`, `SWB4-123`): unconditionally resets
/// stage to `Draft` and invalidates all previous-revision evidence and approvals.
pub fn ReviewController::bump_revision(
  self : ReviewController,
  next_ctx : ReviewContext,
  reason : String,
) -> Result[ReviewController, ReviewError] {
  if next_ctx.scene_revision == "" {
    return Err(EmptyEvidenceDigest("scene_revision"))
  }
  if next_ctx.artifact_digest == "" {
    return Err(EmptyEvidenceDigest("artifact_digest"))
  }
  if next_ctx.clip_id == "" {
    return Err(EmptyEvidenceDigest("clip_id"))
  }
  if next_ctx.criteria_version == "" {
    return Err(EmptyEvidenceDigest("criteria_version"))
  }
  if next_ctx.frame_count <= 0 {
    return Err(FrameOutOfRange(0, next_ctx.frame_count))
  }
  let reduced_rate = match RationalRate::new(next_ctx.rate.num, next_ctx.rate.den) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let clean_ctx : ReviewContext = {
    scene_revision: next_ctx.scene_revision,
    artifact_digest: next_ctx.artifact_digest,
    clip_id: next_ctx.clip_id,
    rate: reduced_rate,
    frame_count: next_ctx.frame_count,
    criteria_version: next_ctx.criteria_version,
  }
  let next_history : Array[StageTransitionRecord] = []
  for h in self.history {
    next_history.push(h)
  }
  next_history.push({
    from_stage: self.stage,
    to_stage: Draft,
    scene_revision: clean_ctx.scene_revision,
    checklist_id: "",
    metric_report_digest: "",
    approval_actor_id: "system:revision-bump",
    reason: if reason == "" { "revision-bump-reset" } else { reason },
  })
  Ok({
    context: clean_ctx,
    stage: Draft,
    attached_evidence: None,
    blocking_approval: None,
    spline_approval: None,
    polish_approval: None,
    interventions: self.interventions,
    history: next_history,
  })
}

///|
/// Returns true iff the controller currently holds a valid final human polish approval
/// bound to the active revision (`SWB4-126`).
pub fn ReviewController::has_valid_final_approval(
  self : ReviewController,
) -> Bool {
  match (self.stage, self.polish_approval, self.attached_evidence) {
    (PolishApproved, Some(rec), Some(ev)) =>
      rec.scene_revision == self.context.scene_revision &&
      rec.artifact_digest == self.context.artifact_digest &&
      rec.clip_id == self.context.clip_id &&
      rec.criteria_version == self.context.criteria_version &&
      rec.actor_id != "" &&
      rec.blender_capture_digest == ev.blender_capture_digest &&
      rec.browser_capture_digest == ev.browser_capture_digest &&
      ev.metrics_verdict.is_positive_pass()
    _ => false
  }
}

///|
/// Candidate measurement predicate (`design.md` line 58): checks whether recorded
/// manual interventions stay within the two-intervention ceiling without hiding excess count.
pub fn ReviewController::within_two_intervention_ceiling(
  self : ReviewController,
) -> Bool {
  self.interventions.length() <= 2
}
