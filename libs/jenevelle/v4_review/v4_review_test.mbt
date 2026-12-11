///|
/// Comprehensive blackbox acceptance + negative-control test suite for
/// `hoskinson/jenevelle/v4_review` (`SWB4-121`..`SWB4-127`) and exported N04 predicates.

///|
fn make_evidence(
  ctx : @v4_review.ReviewContext,
  verdict : @v4_review.Verdict,
) -> @v4_review.ReviewEvidence {
  {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    sample_clock: ctx.rate,
    criteria_version: ctx.criteria_version,
    blender_capture_digest: "sha256:blender-\{ctx.scene_revision}",
    browser_capture_digest: "sha256:browser-\{ctx.scene_revision}",
    checklist_id: "chk-walk-01",
    metrics_verdict: verdict,
    metric_report_digest: "sha256:metrics-\{ctx.scene_revision}",
  }
}

///|
fn make_approval(
  ctx : @v4_review.ReviewContext,
  ev : @v4_review.ReviewEvidence,
  stage : @v4_review.ReviewStage,
  actor_id : String,
  actor_kind : @v4_review.ActorKind,
) -> @v4_review.ApprovalAction {
  {
    actor_id,
    actor_kind,
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    sample_clock: ctx.rate,
    criteria_version: ctx.criteria_version,
    blender_capture_digest: ev.blender_capture_digest,
    browser_capture_digest: ev.browser_capture_digest,
    approved_stage: stage,
    notes: "Review decision for \{stage.to_wire_string()}",
    timestamp_utc: "2026-12-06T21:10:00Z",
  }
}

///|
fn[T] describe_res_err(res : Result[T, @v4_review.ReviewError]) -> String {
  match res {
    Ok(_) => "Ok"
    Err(e) => "Err(\{e.to_error_string()})"
  }
}

///|
test "SWB4-121: deterministic rational capture keys match across Blender and WebBrowser" {
  let ctx = @v4_review.canonical_shot_context()
  let samples = @v4_review.build_clean_walk_cycle_fixture(ctx)

  // Rational reduction: 48/2 fps reduces identically to 24/1 fps; frame 12 -> 1/2 s.
  let rate_unreduced : @v4_review.RationalRate = { num: 48, den: 2 }
  let pose12 = samples[12]
  let req_blender : @v4_review.SampleRequest = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: 12,
    frame_count: ctx.frame_count,
    rate: ctx.rate,
    clock_mode: PinnedRational,
    source: Blender,
  }
  let req_browser : @v4_review.SampleRequest = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: 12,
    frame_count: ctx.frame_count,
    rate: rate_unreduced,
    clock_mode: PinnedRational,
    source: WebBrowser,
  }

  let fb = match
    @v4_review.capture_frame(req_blender, pose12, "sha256:blender-f12") {
    Ok(f) => f
    Err(e) => fail("expected blender capture ok, got \{e.to_error_string()}")
  }
  let fw = match
    @v4_review.capture_frame(req_browser, pose12, "sha256:browser-f12") {
    Ok(f) => f
    Err(e) => fail("expected browser capture ok, got \{e.to_error_string()}")
  }

  assert_true(@v4_review.capture_keys_equivalent(fb.key, fw.key))
  assert_eq(fb.key.rate_num, 24)
  assert_eq(fb.key.rate_den, 1)
  assert_eq(fw.key.rate_num, 24)
  assert_eq(fw.key.rate_den, 1)
  assert_eq(fb.key.exact_time, { num: 1, den: 2 })
  assert_eq(fw.key.exact_time, { num: 1, den: 2 })
  assert_eq(fb.source, Blender)
  assert_eq(fw.source, WebBrowser)
  assert_eq(fb.renderer_time.milliseconds_rounded, 500L)
  assert_eq(
    fb.renderer_time.rounding_mode,
    "round-half-up-renderer-boundary",
  )

  match @v4_review.compare_source_captures(fb, fw, 0.001) {
    Ok(cmp) => {
      assert_eq(cmp.verdict, Passed)
      assert_eq(cmp.max_joint_delta_m, 0.0)
    }
    Err(e) => fail("expected capture pair match, got \{e.to_error_string()}")
  }

  // Exported N04 pure predicates agree with production capture equivalence.
  assert_true(@v4_review.v4_rational_valid(12, 24, 24, 1))
  assert_true(@v4_review.v4_rational_time_equal(12, 24, 1, 2))
  assert_true(
    @v4_review.v4_capture_key_matches(
      1, 100, 7, 12, 24, 1, 1, 100, 7, 12, 48, 2,
    ),
  )
}

///|
test "SWB4-121: negative control rejects wall-clock mode and detects delayed pose/frame drift" {
  let ctx = @v4_review.canonical_shot_context()
  let samples = @v4_review.build_clean_walk_cycle_fixture(ctx)
  let target_frame = 13

  let wc_req : @v4_review.SampleRequest = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: target_frame,
    frame_count: ctx.frame_count,
    rate: ctx.rate,
    clock_mode: WallClock,
    source: WebBrowser,
  }
  let res_wc = @v4_review.validate_sample_request(wc_req)
  match res_wc {
    Err(WallClockNotPinned) => ()
    _ => fail("expected WallClockNotPinned, got \{describe_res_err(res_wc)}")
  }

  let blender_frame = match
    @v4_review.capture_frame(
      {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        frame_index: target_frame,
        frame_count: ctx.frame_count,
        rate: ctx.rate,
        clock_mode: PinnedRational,
        source: Blender,
      },
      samples[target_frame],
      "sha256:blender-f13",
    ) {
    Ok(f) => f
    Err(e) => fail("unexpected error: \{e.to_error_string()}")
  }

  let drifted_wc = @v4_review.simulate_wall_clock_capture(
    ctx, samples, target_frame, 125, "sha256:web-wc-125ms", false,
  )
  assert_true(drifted_wc.key.frame_index != target_frame)
  let r1 = @v4_review.compare_source_captures(blender_frame, drifted_wc, 0.001)
  match r1 {
    Err(WallClockNotPinned) => ()
    _ => fail("expected WallClockNotPinned, got \{describe_res_err(r1)}")
  }

  let spoofed_wc = @v4_review.simulate_wall_clock_capture(
    ctx, samples, target_frame, 125, "sha256:web-spoofed-125ms", true,
  )
  let r2 = @v4_review.compare_source_captures(blender_frame, spoofed_wc, 0.001)
  match r2 {
    Err(PoseDriftDetected(13, _)) => ()
    _ => fail("expected PoseDriftDetected(13), got \{describe_res_err(r2)}")
  }
}

///|
test "SWB4-122: clean reference walk cycle passes all 7 motion metrics with units and thresholds" {
  let ctx = @v4_review.canonical_shot_context()
  let samples = @v4_review.build_clean_walk_cycle_fixture(ctx)
  let thresholds = @v4_review.MetricThresholds::default_walk_cycle()

  let report = match @v4_review.evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(e) => fail("expected clean metrics ok, got \{e.to_error_string()}")
  }
  assert_eq(report.overall_verdict, Passed)
  assert_eq(report.sample_interval_start, 0)
  assert_eq(report.sample_interval_end, 23)
  assert_eq(report.sample_count, 24)
  assert_eq(report.findings.length(), 7)
  assert_eq(report.failing_metrics.length(), 0)

  let expected_ids = [
    ("velocity", "m/s"),
    ("acceleration", "m/s^2"),
    ("jerk", "m/s^3"),
    ("foot_slide", "m/s"),
    ("ground_penetration", "m"),
    ("root_drift", "m"),
    ("discontinuity", "m"),
  ]
  for i = 0; i < expected_ids.length(); i = i + 1 {
    let f = report.findings[i]
    assert_eq(f.metric_id, expected_ids[i].0)
    assert_eq(f.unit, expected_ids[i].1)
    assert_eq(f.verdict, Passed)
    assert_eq(f.triggering_frames.length(), 0)
    assert_eq(f.per_frame_values.length(), 24)
    assert_eq(f.sample_rate_str, "24/1 fps")
  }
  assert_eq(report.findings[3].measured_peak, 0.0)
  assert_eq(report.findings[4].measured_peak, 0.0)
  assert_eq(report.findings[5].measured_peak, 0.0)

  // Verify shot-brief-01.json threshold parser matches frozen schema values.
  let sample_brief = "{\"scene_revision\":\"rev-0001\",\"clip_id\":\"walk_cycle_01\",\"sample_rate\":{\"num\":24,\"den\":1},\"frame_count\":24,\"criteria_version\":\"1.0.0\",\"thresholds\":{\"max_velocity_mps\":6.0,\"max_acceleration_mps2\":35.0,\"max_jerk_mps3\":180.0,\"max_foot_slide_mps\":0.04,\"max_ground_penetration_m\":0.005,\"max_root_drift_m\":0.02,\"max_loop_discontinuity_m\":0.008}}"
  let parsed_th = @v4_review.parse_shot_brief_thresholds(sample_brief)
  assert_eq(parsed_th.max_foot_slide_mps, 0.04)
  assert_eq(parsed_th.max_discontinuity_m, 0.008)
}

///|
test "SWB4-122: negative controls detect injected foot slide, penetration, discontinuity, and root drift at exact frames" {
  let ctx = @v4_review.canonical_shot_context()
  let clean = @v4_review.build_clean_walk_cycle_fixture(ctx)
  let thresholds = @v4_review.MetricThresholds::default_walk_cycle()

  let slid = @v4_review.inject_foot_slide(clean, 4, 5, 0.04)
  let r_slide = match @v4_review.evaluate_motion_metrics(ctx, slid, thresholds) {
    Ok(r) => r
    Err(e) => fail("unexpected error: \{e.to_error_string()}")
  }
  assert_eq(r_slide.overall_verdict, Failed)
  assert_eq(r_slide.findings[3].metric_id, "foot_slide")
  assert_eq(r_slide.findings[3].verdict, Failed)
  assert_eq(r_slide.findings[3].triggering_frames, [4, 5])

  let pen = @v4_review.inject_ground_penetration(clean, 15, 16, 0.04)
  let r_pen = match @v4_review.evaluate_motion_metrics(ctx, pen, thresholds) {
    Ok(r) => r
    Err(e) => fail("unexpected error: \{e.to_error_string()}")
  }
  assert_eq(r_pen.overall_verdict, Failed)
  assert_eq(r_pen.findings[4].metric_id, "ground_penetration")
  assert_eq(r_pen.findings[4].verdict, Failed)
  assert_eq(r_pen.findings[4].triggering_frames, [15, 16])

  let disc = @v4_review.inject_discontinuity(clean, 12, 0.30)
  let r_disc = match @v4_review.evaluate_motion_metrics(ctx, disc, thresholds) {
    Ok(r) => r
    Err(e) => fail("unexpected error: \{e.to_error_string()}")
  }
  assert_eq(r_disc.overall_verdict, Failed)
  assert_eq(r_disc.findings[6].metric_id, "discontinuity")
  assert_eq(r_disc.findings[6].verdict, Failed)
  assert_true(r_disc.findings[6].triggering_frames.contains(12))

  let drift = @v4_review.inject_root_drift(clean, 19, 0.18)
  let r_drift = match @v4_review.evaluate_motion_metrics(ctx, drift, thresholds) {
    Ok(r) => r
    Err(e) => fail("unexpected error: \{e.to_error_string()}")
  }
  assert_eq(r_drift.overall_verdict, Failed)
  assert_eq(r_drift.findings[5].metric_id, "root_drift")
  assert_eq(r_drift.findings[5].verdict, Failed)
  assert_eq(r_drift.findings[5].triggering_frames, [19, 20, 21, 22, 23])
}

///|
test "SWB4-123: matching evidence attaches cleanly and all 5 stale identity mismatches are refused" {
  let ctx = @v4_review.canonical_shot_context()
  let ev_ok = make_evidence(ctx, Passed)
  let ctrl = match @v4_review.ReviewController::new(ctx) {
    Ok(c) => c
    Err(e) => fail("init failed: \{e.to_error_string()}")
  }

  let attached = match ctrl.attach_evidence(ev_ok) {
    Ok(c) => c
    Err(e) => fail("attach failed: \{e.to_error_string()}")
  }
  assert_eq(attached.attached_evidence, Some(ev_ok))

  let rev2_ctx : @v4_review.ReviewContext = {
    scene_revision: "rev-0002",
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    rate: ctx.rate,
    frame_count: ctx.frame_count,
    criteria_version: ctx.criteria_version,
  }
  let ctrl_rev2 = match attached.bump_revision(rev2_ctx, "scene changed") {
    Ok(c) => c
    Err(e) => fail("bump failed: \{e.to_error_string()}")
  }
  let r_rev = ctrl_rev2.attach_evidence(ev_ok)
  match r_rev {
    Err(StaleSceneRevision("rev-0002", "rev-0001")) => ()
    _ => fail("expected StaleSceneRevision, got \{describe_res_err(r_rev)}")
  }

  let bad_art : @v4_review.ReviewEvidence = {
    scene_revision: ctx.scene_revision,
    artifact_digest: "sha256:stale-glb",
    clip_id: ctx.clip_id,
    sample_clock: ctx.rate,
    criteria_version: ctx.criteria_version,
    blender_capture_digest: ev_ok.blender_capture_digest,
    browser_capture_digest: ev_ok.browser_capture_digest,
    checklist_id: ev_ok.checklist_id,
    metrics_verdict: Passed,
    metric_report_digest: ev_ok.metric_report_digest,
  }
  let r_art = ctrl.attach_evidence(bad_art)
  match r_art {
    Err(StaleArtifactDigest(_, "sha256:stale-glb")) => ()
    _ => fail("expected StaleArtifactDigest, got \{describe_res_err(r_art)}")
  }

  let bad_clip : @v4_review.ReviewEvidence = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: "run_cycle_99",
    sample_clock: ctx.rate,
    criteria_version: ctx.criteria_version,
    blender_capture_digest: ev_ok.blender_capture_digest,
    browser_capture_digest: ev_ok.browser_capture_digest,
    checklist_id: ev_ok.checklist_id,
    metrics_verdict: Passed,
    metric_report_digest: ev_ok.metric_report_digest,
  }
  let r_clip = ctrl.attach_evidence(bad_clip)
  match r_clip {
    Err(StaleClipId("walk_cycle_01", "run_cycle_99")) => ()
    _ => fail("expected StaleClipId, got \{describe_res_err(r_clip)}")
  }

  let bad_clock : @v4_review.ReviewEvidence = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    sample_clock: { num: 30, den: 1 },
    criteria_version: ctx.criteria_version,
    blender_capture_digest: ev_ok.blender_capture_digest,
    browser_capture_digest: ev_ok.browser_capture_digest,
    checklist_id: ev_ok.checklist_id,
    metrics_verdict: Passed,
    metric_report_digest: ev_ok.metric_report_digest,
  }
  let r_clock = ctrl.attach_evidence(bad_clock)
  match r_clock {
    Err(StaleSampleClock("24/1", "30/1")) => ()
    _ => fail("expected StaleSampleClock, got \{describe_res_err(r_clock)}")
  }

  let bad_crit : @v4_review.ReviewEvidence = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    sample_clock: ctx.rate,
    criteria_version: "0.9.0",
    blender_capture_digest: ev_ok.blender_capture_digest,
    browser_capture_digest: ev_ok.browser_capture_digest,
    checklist_id: ev_ok.checklist_id,
    metrics_verdict: Passed,
    metric_report_digest: ev_ok.metric_report_digest,
  }
  let r_crit = ctrl.attach_evidence(bad_crit)
  match r_crit {
    Err(StaleCriteriaVersion("1.0.0", "0.9.0")) => ()
    _ => fail("expected StaleCriteriaVersion, got \{describe_res_err(r_crit)}")
  }

  assert_true(
    @v4_review.v4_review_matches(1, 2, 3, 24, 1, 10, 1, 2, 3, 48, 2, 10),
  )
  assert_false(
    @v4_review.v4_review_matches(1, 2, 3, 24, 1, 10, 2, 2, 3, 24, 1, 10),
  )
}

///|
test "SWB4-124: review stage progression advances strictly step-by-step, supports reopen, refuses skips and inconclusive verdicts, and resets on revision bump" {
  let ctx = @v4_review.canonical_shot_context()
  let ev = make_evidence(ctx, Passed)
  let c0 = match @v4_review.ReviewController::new(ctx) {
    Ok(c) => c
    Err(e) => fail("init failed: \{e.to_error_string()}")
  }

  let r_skip1 = c0.advance_stage(
    PolishApproved,
    ev,
    make_approval(ctx, ev, PolishApproved, "human:director", Human),
  )
  match r_skip1 {
    Err(InvalidStageTransition(Draft, PolishApproved)) => ()
    _ => fail("expected InvalidStageTransition, got \{describe_res_err(r_skip1)}")
  }

  let ev_timeout = make_evidence(ctx, Timeout)
  let r_to = c0.advance_stage(
    BlockingApproved,
    ev_timeout,
    make_approval(ctx, ev_timeout, BlockingApproved, "human:director", Human),
  )
  match r_to {
    Err(MissingStageEvidence(BlockingApproved, "metrics-verdict-timeout")) => ()
    _ => fail("expected MissingStageEvidence(timeout), got \{describe_res_err(r_to)}")
  }
  assert_false(@v4_review.v4_verdict_is_pass_code(5))
  assert_false(@v4_review.v4_verdict_is_pass_code(6))
  assert_true(@v4_review.v4_verdict_is_pass_code(0))
  assert_true(@v4_review.v4_verdict_is_pass_code(1))

  let c1 = match
    c0.advance_stage(
      BlockingApproved,
      ev,
      make_approval(ctx, ev, BlockingApproved, "human:animator-a", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("blocking failed: \{e.to_error_string()}")
  }
  assert_eq(c1.stage, BlockingApproved)

  let r_skip2 = c1.advance_stage(
    PolishApproved,
    ev,
    make_approval(ctx, ev, PolishApproved, "human:director", Human),
  )
  match r_skip2 {
    Err(InvalidStageTransition(BlockingApproved, PolishApproved)) => ()
    _ => fail("expected InvalidStageTransition, got \{describe_res_err(r_skip2)}")
  }

  let c2 = match
    c1.advance_stage(
      SplineApproved,
      ev,
      make_approval(ctx, ev, SplineApproved, "human:animator-a", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("spline failed: \{e.to_error_string()}")
  }
  assert_eq(c2.stage, SplineApproved)

  let reopened = match
    c2.reject_and_reopen(
      BlockingApproved, "human:director", "fix knee pop before polish",
    ) {
    Ok(c) => c
    Err(e) => fail("reopen failed: \{e.to_error_string()}")
  }
  assert_eq(reopened.stage, BlockingApproved)
  assert_eq(reopened.spline_approval, None)
  assert_true(reopened.blocking_approval is Some(_))

  let c2_again = match
    reopened.advance_stage(
      SplineApproved,
      ev,
      make_approval(ctx, ev, SplineApproved, "human:animator-a", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("spline retry failed: \{e.to_error_string()}")
  }
  let c3 = match
    c2_again.advance_stage(
      PolishApproved,
      ev,
      make_approval(ctx, ev, PolishApproved, "human:director", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("polish failed: \{e.to_error_string()}")
  }
  assert_eq(c3.stage, PolishApproved)
  assert_true(c3.has_valid_final_approval())
  assert_eq(c3.history[c3.history.length() - 1].checklist_id, "chk-walk-01")
  assert_eq(
    c3.history[c3.history.length() - 1].approval_actor_id,
    "human:director",
  )

  let c_bumped = match
    c3.bump_revision(
      {
        scene_revision: "rev-0002",
        artifact_digest: "sha256:rev2-glb",
        clip_id: ctx.clip_id,
        rate: ctx.rate,
        frame_count: ctx.frame_count,
        criteria_version: ctx.criteria_version,
      },
      "mesh updated",
    ) {
    Ok(c) => c
    Err(e) => fail("bump failed: \{e.to_error_string()}")
  }
  assert_eq(c_bumped.stage, Draft)
  assert_eq(c_bumped.blocking_approval, None)
  assert_eq(c_bumped.spline_approval, None)
  assert_eq(c_bumped.polish_approval, None)
  assert_false(c_bumped.has_valid_final_approval())

  assert_true(@v4_review.v4_stage_step_valid(0, 1, 1, 1, 1, 1))
  assert_false(@v4_review.v4_stage_step_valid(0, 3, 1, 1, 1, 1))
  assert_false(@v4_review.v4_stage_step_valid(2, 3, 1, 1, 1, 0))
  assert_true(@v4_review.v4_revision_bump_resets(1, 2, 0, 1))
}

///|
test "SWB4-125: Read-mode HTML/SVG surface passes scripts-disabled audit and catches canvas-only and missing-caption mutants" {
  let ctx = @v4_review.canonical_shot_context()
  let samples = @v4_review.build_clean_walk_cycle_fixture(ctx)
  let report = match
    @v4_review.evaluate_motion_metrics(
      ctx,
      samples,
      @v4_review.MetricThresholds::default_walk_cycle(),
    ) {
    Ok(r) => r
    Err(e) => fail("eval failed: \{e.to_error_string()}")
  }
  let ev = make_evidence(ctx, Passed)
  let c0 = match @v4_review.ReviewController::new(ctx) {
    Ok(c) => c
    Err(e) => fail("init failed: \{e.to_error_string()}")
  }
  let ctrl = match c0.attach_evidence(ev) {
    Ok(c) => c
    Err(e) => fail("attach failed: \{e.to_error_string()}")
  }

  let html_midnight = @v4_review.render_review_report_html(
    ctrl, samples, report, AstralMidnight,
  )
  let html_vellum = @v4_review.render_review_report_html(
    ctrl, samples, report, CelestialVellum,
  )

  match @v4_review.audit_readable_surface(html_midnight) {
    Ok(s) => {
      assert_eq(s.verdict, Passed)
      assert_true(s.table_count >= 2)
      assert_true(s.figure_count == 3)
      assert_true(s.figcaption_count == 3)
      assert_true(s.has_provenance)
      assert_true(s.has_read_measure)
      assert_true(s.reading_order_valid)
    }
    Err(e) => fail("midnight audit failed: \{e.to_error_string()}")
  }
  match @v4_review.audit_readable_surface(html_vellum) {
    Ok(s) => assert_eq(s.verdict, Passed)
    Err(e) => fail("vellum audit failed: \{e.to_error_string()}")
  }
  assert_true(html_midnight.contains("#070B16"))
  assert_true(html_midnight.contains("#38E8C6"))
  assert_true(html_vellum.contains("#F7F9FC"))
  assert_true(html_vellum.contains("#08665E"))

  let all_verdicts : Array[@v4_review.Verdict] = [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  for v in all_verdicts {
    let badge = @v4_review.render_verdict_badge_html(v)
    assert_true(badge.contains("data-verdict=\"\{v.to_wire_string()}\""))
    assert_true(badge.contains("data-shape=\"\{v.badge_shape()}\""))
  }

  let canvas_mutant = @v4_review.render_canvas_only_mutant_html(ctx)
  let r_can = @v4_review.audit_readable_surface(canvas_mutant)
  match r_can {
    Err(SemanticSurfaceViolation("forbidden-canvas-only-evidence")) => ()
    _ =>
      fail(
        "expected forbidden-canvas-only-evidence, got \{describe_res_err(r_can)}",
      )
  }

  let nocap_mutant = @v4_review.render_missing_caption_mutant_html(
    ctrl, samples, report,
  )
  let r_cap = @v4_review.audit_readable_surface(nocap_mutant)
  match r_cap {
    Err(SemanticSurfaceViolation("missing-figcaption")) => ()
    _ => fail("expected missing-figcaption, got \{describe_res_err(r_cap)}")
  }
}

///|
test "SWB4-126: human final approval records actor, digests, criteria, and honest interventions while refusing vision-model and automated sign-off" {
  let ctx = @v4_review.canonical_shot_context()
  let ev = make_evidence(ctx, Passed)
  let c0 = match @v4_review.ReviewController::new(ctx) {
    Ok(c) => c
    Err(e) => fail("init failed: \{e.to_error_string()}")
  }
  let c_int1 = match
    c0.record_intervention(
      "int-01", "human:animator-a", "authored_correction", "Tuned left ankle arc",
    ) {
    Ok(c) => c
    Err(e) => fail("int1 failed: \{e.to_error_string()}")
  }
  let c_int2 = match
    c_int1.record_intervention(
      "int-02", "human:animator-a", "rig_repair", "Clamped toe contact at f4",
    ) {
    Ok(c) => c
    Err(e) => fail("int2 failed: \{e.to_error_string()}")
  }
  let c1 = match
    c_int2.advance_stage(
      BlockingApproved,
      ev,
      make_approval(ctx, ev, BlockingApproved, "human:animator-a", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("blocking failed: \{e.to_error_string()}")
  }
  let c2 = match
    c1.advance_stage(
      SplineApproved,
      ev,
      make_approval(ctx, ev, SplineApproved, "human:animator-a", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("spline failed: \{e.to_error_string()}")
  }

  let r_vlm = c2.advance_stage(
    PolishApproved,
    ev,
    make_approval(ctx, ev, PolishApproved, "vlm:critic-v4", VisionModel),
  )
  match r_vlm {
    Err(NonHumanApproverRefused("vision-model")) => ()
    _ => fail("expected NonHumanApproverRefused(vision-model), got \{describe_res_err(r_vlm)}")
  }
  assert_eq(c2.stage, SplineApproved)
  assert_false(c2.has_valid_final_approval())

  let r_bot = c2.advance_stage(
    PolishApproved,
    ev,
    make_approval(ctx, ev, PolishApproved, "bot:ci-auto", AutomatedBot),
  )
  match r_bot {
    Err(NonHumanApproverRefused("automated-bot")) => ()
    _ => fail("expected NonHumanApproverRefused(automated-bot), got \{describe_res_err(r_bot)}")
  }

  let r_empty = c2.advance_stage(
    PolishApproved,
    ev,
    make_approval(ctx, ev, PolishApproved, "", Human),
  )
  match r_empty {
    Err(EmptyApproverId) => ()
    _ => fail("expected EmptyApproverId, got \{describe_res_err(r_empty)}")
  }

  let c3 = match
    c2.advance_stage(
      PolishApproved,
      ev,
      make_approval(ctx, ev, PolishApproved, "human:art-director", Human),
    ) {
    Ok(c) => c
    Err(e) => fail("final human approval failed: \{e.to_error_string()}")
  }
  assert_true(c3.has_valid_final_approval())
  assert_true(c3.within_two_intervention_ceiling())
  match c3.polish_approval {
    Some(rec) => {
      assert_eq(rec.actor_id, "human:art-director")
      assert_eq(rec.scene_revision, "rev-0001")
      assert_eq(rec.blender_capture_digest, ev.blender_capture_digest)
      assert_eq(rec.browser_capture_digest, ev.browser_capture_digest)
      assert_eq(rec.criteria_version, "1.0.0")
      assert_eq(rec.intervention_count, 2)
    }
    None => fail("expected polish_approval record")
  }

  let c3_extra = match
    c3.record_intervention(
      "int-03", "human:art-director", "authored_correction", "Post-review shoulder tweak",
    ) {
    Ok(c) => c
    Err(e) => fail("int3 failed: \{e.to_error_string()}")
  }
  assert_eq(c3_extra.interventions.length(), 3)
  assert_false(c3_extra.within_two_intervention_ceiling())

  assert_true(@v4_review.v4_human_final_approval_valid(3, 1, 1, 1, 1, 1, 1))
  assert_false(@v4_review.v4_human_final_approval_valid(3, 1, 1, 0, 1, 1, 1))
}

///|
test "SWB4-127: terminal frame succeeds with exact rational time and all invalid capture samples are refused" {
  let ctx = @v4_review.canonical_shot_context()
  let samples = @v4_review.build_clean_walk_cycle_fixture(ctx)

  let term_req : @v4_review.SampleRequest = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: 23,
    frame_count: 24,
    rate: { num: 24, den: 1 },
    clock_mode: PinnedRational,
    source: Blender,
  }
  match @v4_review.validate_sample_request(term_req) {
    Ok(k) => {
      assert_eq(k.frame_index, 23)
      assert_eq(k.exact_time, { num: 23, den: 24 })
    }
    Err(e) => fail("terminal frame should pass, got \{e.to_error_string()}")
  }

  let r_neg = @v4_review.validate_sample_request({
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: -1,
    frame_count: 24,
    rate: { num: 24, den: 1 },
    clock_mode: PinnedRational,
    source: Blender,
  })
  match r_neg {
    Err(NegativeFrameIndex(-1)) => ()
    _ => fail("expected NegativeFrameIndex(-1), got \{describe_res_err(r_neg)}")
  }

  let r_oor = @v4_review.validate_sample_request({
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: 24,
    frame_count: 24,
    rate: { num: 24, den: 1 },
    clock_mode: PinnedRational,
    source: Blender,
  })
  match r_oor {
    Err(FrameOutOfRange(24, 24)) => ()
    _ => fail("expected FrameOutOfRange(24, 24), got \{describe_res_err(r_oor)}")
  }

  let r_den0 = @v4_review.RationalTime::new(1, 0)
  match r_den0 {
    Err(InvalidDenominator(0)) => ()
    _ => fail("expected InvalidDenominator(0), got \{describe_res_err(r_den0)}")
  }
  let r_denneg = @v4_review.RationalTime::new(1, -24)
  match r_denneg {
    Err(InvalidDenominator(-24)) => ()
    _ => fail("expected InvalidDenominator(-24), got \{describe_res_err(r_denneg)}")
  }

  let r_ovf = @v4_review.validate_sample_request({
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: 3000000,
    frame_count: 4000000,
    rate: { num: 24000, den: 1001 },
    clock_mode: PinnedRational,
    source: Blender,
  })
  match r_ovf {
    Err(ArithmeticOverflow(_)) => ()
    _ => fail("expected ArithmeticOverflow, got \{describe_res_err(r_ovf)}")
  }

  let nan_samples = @v4_review.build_clean_walk_cycle_fixture(ctx)
  nan_samples[3].joints[1] = {
    name: nan_samples[3].joints[1].name,
    position: { x: 0.0 / 0.0, y: 1.0, z: 0.0 },
    in_contact: false,
  }
  let r_nan = @v4_review.validate_capture_sequence(ctx, nan_samples)
  match r_nan {
    Err(NonFiniteCoordinate(3, 1, "x")) => ()
    _ => fail("expected NonFiniteCoordinate(3, 1, x), got \{describe_res_err(r_nan)}")
  }

  let inf_samples = @v4_review.build_clean_walk_cycle_fixture(ctx)
  inf_samples[1] = {
    frame_index: inf_samples[1].frame_index,
    sample_time: inf_samples[1].sample_time,
    root_position: { x: 0.0, y: 1.0 / 0.0, z: 0.0 },
    joints: inf_samples[1].joints,
  }
  let r_inf = @v4_review.validate_capture_sequence(ctx, inf_samples)
  match r_inf {
    Err(NonFiniteCoordinate(1, -1, "y")) => ()
    _ => fail("expected NonFiniteCoordinate(1, -1, y), got \{describe_res_err(r_inf)}")
  }

  let bad_joints = @v4_review.build_clean_walk_cycle_fixture(ctx)
  let _ = bad_joints[6].joints.pop()
  let r_joints = @v4_review.validate_capture_sequence(ctx, bad_joints)
  match r_joints {
    Err(MismatchedJointCount(6, 7, 6)) => ()
    _ => fail("expected MismatchedJointCount(6, 7, 6), got \{describe_res_err(r_joints)}")
  }

  let bad_ts = @v4_review.build_clean_walk_cycle_fixture(ctx)
  bad_ts[2] = {
    frame_index: 2,
    sample_time: { num: 25, den: 24 },
    root_position: bad_ts[2].root_position,
    joints: bad_ts[2].joints,
  }
  let r_ts = @v4_review.validate_capture_sequence(ctx, bad_ts)
  match r_ts {
    Err(TimestampOutOfInterval(2)) => ()
    _ => fail("expected TimestampOutOfInterval(2), got \{describe_res_err(r_ts)}")
  }

  let non_mono = [samples[5], samples[4]]
  let r_mono = @v4_review.validate_capture_sequence(ctx, non_mono)
  match r_mono {
    Err(NonMonotonicTimestamp(1)) => ()
    _ => fail("expected NonMonotonicTimestamp(1), got \{describe_res_err(r_mono)}")
  }
}

///|
test "SWB4-121..127: JS ESM entrypoints execute end-to-end cleanly" {
  let reqs = [
    "SWB4-121", "SWB4-122", "SWB4-123", "SWB4-124", "SWB4-125", "SWB4-126", "SWB4-127",
  ]
  for r in reqs {
    let out = @v4_review.js_verify_requirement_json(r, "")
    assert_true(out.contains("\"verdict\":\"passed\""))
    assert_true(out.contains("\"positive_control_passed\":true"))
    assert_true(out.contains("\"negative_control_passed\":true"))
  }
  let bundle = @v4_review.js_run_canonical_review_json("")
  assert_true(bundle.contains("\"verdict\":\"passed\""))
  assert_true(bundle.contains("\"stage\":\"polish-approved\""))
  assert_true(bundle.contains("\"has_valid_final_approval\":true"))
}
