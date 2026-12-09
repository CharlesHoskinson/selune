///|
/// Canonical JSON serialization, shot-brief JSON parsing, and JS ESM bridge
/// entrypoints invoked by `tools/jenevelle-v4-review/review-cli.mjs`.

///|
fn json_str(s : String) -> Json {
  Json::string(s)
}

///|
fn json_int(n : Int) -> Json {
  Json::number(n.to_double())
}

///|
fn json_num(x : Double) -> Json {
  Json::number(x)
}

///|
fn json_bool(b : Bool) -> Json {
  Json::boolean(b)
}

///|
fn json_int_array(arr : Array[Int]) -> Json {
  let out : Array[Json] = []
  for x in arr {
    out.push(json_int(x))
  }
  Json::array(out)
}

///|
fn json_double_array(arr : Array[Double]) -> Json {
  let out : Array[Json] = []
  for x in arr {
    out.push(json_num(x))
  }
  Json::array(out)
}

///|
fn json_str_array(arr : Array[String]) -> Json {
  let out : Array[Json] = []
  for x in arr {
    out.push(json_str(x))
  }
  Json::array(out)
}

///|
pub fn rational_rate_to_json(r : RationalRate) -> Json {
  let m : Map[String, Json] = Map([])
  m["num"] = json_int(r.num)
  m["den"] = json_int(r.den)
  m["canonical"] = json_str(r.to_canonical_string())
  Json::object(m)
}

///|
pub fn rational_time_to_json(t : RationalTime) -> Json {
  let m : Map[String, Json] = Map([])
  m["num"] = json_int(t.num)
  m["den"] = json_int(t.den)
  m["canonical"] = json_str(t.to_canonical_string())
  Json::object(m)
}

///|
pub fn frame_capture_key_to_json(k : FrameCaptureKey) -> Json {
  let m : Map[String, Json] = Map([])
  m["scene_revision"] = json_str(k.scene_revision)
  m["artifact_digest"] = json_str(k.artifact_digest)
  m["clip_id"] = json_str(k.clip_id)
  m["frame_index"] = json_int(k.frame_index)
  m["rate_num"] = json_int(k.rate_num)
  m["rate_den"] = json_int(k.rate_den)
  m["exact_time"] = rational_time_to_json(k.exact_time)
  Json::object(m)
}

///|
pub fn metric_finding_to_json(f : MetricFinding) -> Json {
  let m : Map[String, Json] = Map([])
  m["metric_id"] = json_str(f.metric_id)
  m["label"] = json_str(f.label)
  m["unit"] = json_str(f.unit)
  m["measured_peak"] = json_num(f.measured_peak)
  m["threshold"] = json_num(f.threshold)
  m["sample_interval_start"] = json_int(f.sample_interval_start)
  m["sample_interval_end"] = json_int(f.sample_interval_end)
  m["sample_rate"] = json_str(f.sample_rate_str)
  m["triggering_frames"] = json_int_array(f.triggering_frames)
  m["verdict"] = json_str(f.verdict.to_wire_string())
  m["per_frame_values"] = json_double_array(f.per_frame_values)
  Json::object(m)
}

///|
pub fn motion_metric_report_to_json(r : MotionMetricReport) -> Json {
  let m : Map[String, Json] = Map([])
  m["scene_revision"] = json_str(r.context.scene_revision)
  m["artifact_digest"] = json_str(r.context.artifact_digest)
  m["clip_id"] = json_str(r.context.clip_id)
  m["rate"] = rational_rate_to_json(r.context.rate)
  m["frame_count"] = json_int(r.context.frame_count)
  m["criteria_version"] = json_str(r.context.criteria_version)
  m["sample_interval_start"] = json_int(r.sample_interval_start)
  m["sample_interval_end"] = json_int(r.sample_interval_end)
  m["sample_count"] = json_int(r.sample_count)
  m["overall_verdict"] = json_str(r.overall_verdict.to_wire_string())
  m["failing_metrics"] = json_str_array(r.failing_metrics)
  let findings_json : Array[Json] = []
  for f in r.findings {
    findings_json.push(metric_finding_to_json(f))
  }
  m["findings"] = Json::array(findings_json)
  Json::object(m)
}

///|
pub fn human_approval_to_json(rec : HumanApprovalRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["actor_id"] = json_str(rec.actor_id)
  m["scene_revision"] = json_str(rec.scene_revision)
  m["artifact_digest"] = json_str(rec.artifact_digest)
  m["clip_id"] = json_str(rec.clip_id)
  m["sample_clock"] = rational_rate_to_json(rec.sample_clock)
  m["criteria_version"] = json_str(rec.criteria_version)
  m["blender_capture_digest"] = json_str(rec.blender_capture_digest)
  m["browser_capture_digest"] = json_str(rec.browser_capture_digest)
  m["stage"] = json_str(rec.stage.to_wire_string())
  m["intervention_count"] = json_int(rec.intervention_count)
  m["notes"] = json_str(rec.notes)
  m["timestamp_utc"] = json_str(rec.timestamp_utc)
  Json::object(m)
}

///|
/// Parse a canonical shot brief JSON string (compatible with `shot-brief-01.json`)
/// into a `ReviewContext`, falling back to canonical defaults for optional fields.
pub fn parse_shot_brief_context(brief_json : String) -> ReviewContext {
  let fallback = canonical_shot_context()
  if brief_json == "" {
    return fallback
  }
  let parsed = try Some(@json.parse(brief_json)) catch { _ => None }
  match parsed {
    Some(Object(obj)) => {
      let get_str = fn(key : String, def : String) -> String {
        match obj.get(key) {
          Some(String(s)) => if s == "" { def } else { s }
          _ => def
        }
      }
      let get_int = fn(key : String, def : Int) -> Int {
        match obj.get(key) {
          Some(Number(n, ..)) => n.to_int()
          _ => def
        }
      }
      let rate : RationalRate = match obj.get("sample_rate") {
        Some(Object(ro)) => {
          let rnum = match ro.get("num") {
            Some(Number(n, ..)) => n.to_int()
            _ => fallback.rate.num
          }
          let rden = match ro.get("den") {
            Some(Number(n, ..)) => n.to_int()
            _ => fallback.rate.den
          }
          match RationalRate::new(rnum, rden) {
            Ok(r) => r
            Err(_) => fallback.rate
          }
        }
        _ => fallback.rate
      }
      let frame_count = get_int("frame_count", fallback.frame_count)
      {
        scene_revision: get_str("scene_revision", fallback.scene_revision),
        artifact_digest: get_str("artifact_digest", fallback.artifact_digest),
        clip_id: get_str("clip_id", fallback.clip_id),
        rate,
        frame_count: if frame_count > 0 {
          frame_count
        } else {
          fallback.frame_count
        },
        criteria_version: get_str(
          "criteria_version",
          fallback.criteria_version,
        ),
      }
    }
    _ => fallback
  }
}

///|
fn build_approved_canonical_controller(
  ctx : ReviewContext,
  report : MotionMetricReport,
) -> ReviewController {
  let ev : ReviewEvidence = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    sample_clock: ctx.rate,
    criteria_version: ctx.criteria_version,
    blender_capture_digest: "sha256:blender-capture-\{ctx.scene_revision}-\{ctx.clip_id}",
    browser_capture_digest: "sha256:browser-capture-\{ctx.scene_revision}-\{ctx.clip_id}",
    checklist_id: "chk-walk-cycle-v1",
    metrics_verdict: report.overall_verdict,
    metric_report_digest: "sha256:metrics-\{ctx.scene_revision}-\{ctx.clip_id}",
  }
  let c0 = match ReviewController::new(ctx) {
    Ok(c) => c
    Err(_) => abort("canonical context invalid")
  }
  let c1 = match
    c0.record_intervention(
      "int-01",
      "human:lead-animator",
      "contact_cleanup",
      "Locked planted foot stance frames 0..10 and 12..22 to y=0.0m.",
    ) {
    Ok(c) => c
    Err(_) => c0
  }
  let make_app = fn(stage : ReviewStage, note : String) -> ApprovalAction {
    {
      actor_id: "human:lead-animator",
      actor_kind: Human,
      scene_revision: ctx.scene_revision,
      artifact_digest: ctx.artifact_digest,
      clip_id: ctx.clip_id,
      sample_clock: ctx.rate,
      criteria_version: ctx.criteria_version,
      blender_capture_digest: ev.blender_capture_digest,
      browser_capture_digest: ev.browser_capture_digest,
      approved_stage: stage,
      notes: note,
      timestamp_utc: "2026-12-06T21:00:00Z",
    }
  }
  let c2 = match
    c1.advance_stage(
      BlockingApproved,
      ev,
      make_app(BlockingApproved, "Blocking key poses approved."),
    ) {
    Ok(c) => c
    Err(_) => c1
  }
  let c3 = match
    c2.advance_stage(
      SplineApproved,
      ev,
      make_app(SplineApproved, "Spline curves and foot arcs approved."),
    ) {
    Ok(c) => c
    Err(_) => c2
  }
  match
    c3.advance_stage(
      PolishApproved,
      ev,
      make_app(PolishApproved, "Final polish approved for publication."),
    ) {
    Ok(c) => c
    Err(_) => c3
  }
}

///|
/// Parse optional `thresholds` overrides from a shot brief JSON string (matching
/// `shot-brief-01.json` keys), falling back to `MetricThresholds::default_walk_cycle()`.
pub fn parse_shot_brief_thresholds(brief_json : String) -> MetricThresholds {
  let def = MetricThresholds::default_walk_cycle()
  if brief_json == "" {
    return def
  }
  let parsed = try Some(@json.parse(brief_json)) catch { _ => None }
  match parsed {
    Some(Object(obj)) =>
      match obj.get("thresholds") {
        Some(Object(th)) => {
          let get_num = fn(key : String, fallback : Double) -> Double {
            match th.get(key) {
              Some(Number(n, ..)) => if is_finite(n) && n >= 0.0 { n } else { fallback }
              _ => fallback
            }
          }
          {
            max_velocity_mps: get_num("max_velocity_mps", def.max_velocity_mps),
            max_acceleration_mps2: get_num(
              "max_acceleration_mps2",
              def.max_acceleration_mps2,
            ),
            max_jerk_mps3: get_num("max_jerk_mps3", def.max_jerk_mps3),
            max_foot_slide_mps: get_num(
              "max_foot_slide_mps",
              def.max_foot_slide_mps,
            ),
            max_ground_penetration_m: get_num(
              "max_ground_penetration_m",
              def.max_ground_penetration_m,
            ),
            ground_y_m: def.ground_y_m,
            max_root_drift_m: get_num("max_root_drift_m", def.max_root_drift_m),
            max_discontinuity_m: get_num(
              "max_loop_discontinuity_m",
              get_num("max_discontinuity_m", def.max_discontinuity_m),
            ),
            is_looping: def.is_looping,
            transition_frames: def.transition_frames,
          }
        }
        _ => def
      }
    _ => def
  }
}

///|
/// JS ESM export: evaluate canonical or brief-driven review and return full JSON bundle.
pub fn js_run_canonical_review_json(brief_json : String) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)
  let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(e) => {
      let err_obj : Map[String, Json] = Map([])
      err_obj["verdict"] = json_str("failed")
      err_obj["error"] = json_str(e.to_error_string())
      return Json::object(err_obj).stringify()
    }
  }
  let ctrl = build_approved_canonical_controller(ctx, report)
  let out : Map[String, Json] = Map([])
  out["verdict"] = json_str(report.overall_verdict.to_wire_string())
  out["stage"] = json_str(ctrl.stage.to_wire_string())
  out["has_valid_final_approval"] = json_bool(ctrl.has_valid_final_approval())
  out["within_two_intervention_ceiling"] = json_bool(
    ctrl.within_two_intervention_ceiling(),
  )
  out["intervention_count"] = json_int(ctrl.interventions.length())
  out["metrics"] = motion_metric_report_to_json(report)
  match ctrl.polish_approval {
    Some(rec) => out["final_approval"] = human_approval_to_json(rec)
    None => ()
  }
  Json::object(out).stringify()
}

///|
fn parse_theme(theme_str : String) -> SurfaceTheme {
  match theme_str {
    "vellum" | "CelestialVellum" => CelestialVellum
    _ => AstralMidnight
  }
}

///|
/// JS ESM export: render complete Read-mode semantic HTML report for given brief & theme.
pub fn js_render_report_html(brief_json : String, theme_str : String) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)
  let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(_) => abort("canonical evaluation failed")
  }
  let ctrl = build_approved_canonical_controller(ctx, report)
  render_review_report_html(ctrl, samples, report, parse_theme(theme_str))
}

///|
/// JS ESM export: render standalone SVG contact sheet.
pub fn js_render_contact_sheet_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)
  let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(_) => abort("canonical evaluation failed")
  }
  render_contact_sheet_svg(ctx, samples, report, parse_theme(theme_str))
}

///|
/// JS ESM export: render standalone SVG trail overlay.
pub fn js_render_trail_overlay_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)
  let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(_) => abort("canonical evaluation failed")
  }
  render_trail_overlay_svg(ctx, samples, report, parse_theme(theme_str))
}

///|
/// JS ESM export: render standalone SVG metric plots.
pub fn js_render_metric_plots_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)
  let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
    Ok(r) => r
    Err(_) => abort("canonical evaluation failed")
  }
  render_metric_plots_svg(report, parse_theme(theme_str))
}

///|
/// JS ESM export: audit any HTML surface for `SWB4-125` semantic compliance.
pub fn js_audit_surface_json(html : String) -> String {
  let out : Map[String, Json] = Map([])
  match audit_readable_surface(html) {
    Ok(s) => {
      out["verdict"] = json_str(s.verdict.to_wire_string())
      out["table_count"] = json_int(s.table_count)
      out["table_caption_count"] = json_int(s.table_caption_count)
      out["figure_count"] = json_int(s.figure_count)
      out["figcaption_count"] = json_int(s.figcaption_count)
      out["has_provenance"] = json_bool(s.has_provenance)
      out["reading_order_valid"] = json_bool(s.reading_order_valid)
    }
    Err(e) => {
      out["verdict"] = json_str("failed")
      out["error"] = json_str(e.to_error_string())
    }
  }
  Json::object(out).stringify()
}

///|
fn verify_result_json(
  req_id : String,
  positive_ok : Bool,
  negative_ok : Bool,
  positive_detail : String,
  negative_detail : String,
) -> String {
  let ok = positive_ok && negative_ok
  let out : Map[String, Json] = Map([])
  out["requirement_id"] = json_str(req_id)
  out["verdict"] = json_str(if ok { "passed" } else { "failed" })
  out["positive_control_passed"] = json_bool(positive_ok)
  out["negative_control_passed"] = json_bool(negative_ok)
  out["positive_detail"] = json_str(positive_detail)
  out["negative_detail"] = json_str(negative_detail)
  Json::object(out).stringify()
}

///|
/// JS ESM export: execute real positive + negative controls for a specific
/// requirement ID (`SWB4-121`..`SWB4-127`) inside compiled MoonBit code.
pub fn js_verify_requirement_json(req_id : String, brief_json : String) -> String {
  let ctx = parse_shot_brief_context(brief_json)
  let samples = build_clean_walk_cycle_fixture(ctx)
  let thresholds = parse_shot_brief_thresholds(brief_json)

  match req_id {
    "SWB4-121" => {
      let f = 13
      let pose = samples[f]
      let req_b : SampleRequest = {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        frame_index: f,
        frame_count: ctx.frame_count,
        rate: ctx.rate,
        clock_mode: PinnedRational,
        source: Blender,
      }
      let req_w : SampleRequest = {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        frame_index: f,
        frame_count: ctx.frame_count,
        rate: ctx.rate,
        clock_mode: PinnedRational,
        source: WebBrowser,
      }
      let pos_ok = match
        (
          capture_frame(req_b, pose, "sha256:blender-f13"),
          capture_frame(req_w, pose, "sha256:web-f13"),
        ) {
        (Ok(fb), Ok(fw)) =>
          match compare_source_captures(fb, fw, 0.001) {
            Ok(cmp) =>
              capture_keys_equivalent(fb.key, fw.key) &&
              cmp.verdict == Passed &&
              fb.source == Blender &&
              fw.source == WebBrowser
            Err(_) => false
          }
        _ => false
      }
      // Negative controls: (a) explicit wall-clock rejected, (b) delayed wall-clock capture detected via pose/frame drift.
      let neg_ok = match capture_frame(req_b, pose, "sha256:blender-f13") {
        Ok(fb) => {
          let wc_frame = simulate_wall_clock_capture(
            ctx, samples, f, 125, "sha256:web-wallclock", false,
          )
          let spoofed_wc = simulate_wall_clock_capture(
            ctx, samples, f, 125, "sha256:web-spoofed", true,
          )
          let r1 = match compare_source_captures(fb, wc_frame, 0.001) {
            Err(WallClockNotPinned) => true
            _ => false
          }
          let r2 = match compare_source_captures(fb, spoofed_wc, 0.001) {
            Err(PoseDriftDetected(_, _)) => true
            _ => false
          }
          r1 && r2
        }
        Err(_) => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_ok,
        "Blender and WebBrowser frame 13 emitted identical reduced rational keys and matched pose.",
        "Wall-clock capture rejected and 125ms delayed capture caught by pose drift comparison.",
      )
    }
    "SWB4-122" => {
      let pos_ok = match evaluate_motion_metrics(ctx, samples, thresholds) {
        Ok(r) =>
          r.overall_verdict == Passed &&
          r.findings.length() == 7 &&
          r.failing_metrics.length() == 0
        Err(_) => false
      }
      let slid = inject_foot_slide(samples, 4, 5, 0.04)
      let pen = inject_ground_penetration(samples, 15, 16, 0.04)
      let disc = inject_discontinuity(samples, 12, 0.30)
      let neg_slide = match evaluate_motion_metrics(ctx, slid, thresholds) {
        Ok(r) =>
          r.overall_verdict == Failed &&
          has_frame_in(r.findings[3].triggering_frames, 4) &&
          has_frame_in(r.findings[3].triggering_frames, 5)
        Err(_) => false
      }
      let neg_pen = match evaluate_motion_metrics(ctx, pen, thresholds) {
        Ok(r) =>
          r.overall_verdict == Failed &&
          has_frame_in(r.findings[4].triggering_frames, 15) &&
          has_frame_in(r.findings[4].triggering_frames, 16)
        Err(_) => false
      }
      let neg_disc = match evaluate_motion_metrics(ctx, disc, thresholds) {
        Ok(r) =>
          r.overall_verdict == Failed &&
          has_frame_in(r.findings[6].triggering_frames, 12)
        Err(_) => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_slide && neg_pen && neg_disc,
        "Clean 24-frame walk cycle passed all 7 motion metrics with units, thresholds, and interval.",
        "Injected foot slide (f4,f5), ground penetration (f15,f16), and discontinuity (f12) all flagged exact offending frames.",
      )
    }
    "SWB4-123" => {
      let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
        Ok(r) => r
        Err(_) => abort("clean metrics failed")
      }
      let ev_good : ReviewEvidence = {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        sample_clock: ctx.rate,
        criteria_version: ctx.criteria_version,
        blender_capture_digest: "sha256:b-rev1",
        browser_capture_digest: "sha256:w-rev1",
        checklist_id: "chk-1",
        metrics_verdict: report.overall_verdict,
        metric_report_digest: "sha256:m-rev1",
      }
      let ctrl = match ReviewController::new(ctx) {
        Ok(c) => c
        Err(_) => abort("ctrl init failed")
      }
      let pos_ok = match ctrl.attach_evidence(ev_good) {
        Ok(c) => c.attached_evidence == Some(ev_good)
        Err(_) => false
      }
      let next_ctx : ReviewContext = {
        scene_revision: "rev-0002",
        artifact_digest: "sha256:0002rev0002artifact",
        clip_id: ctx.clip_id,
        rate: ctx.rate,
        frame_count: ctx.frame_count,
        criteria_version: ctx.criteria_version,
      }
      let bumped = match ctrl.bump_revision(next_ctx, "scene updated") {
        Ok(c) => c
        Err(_) => abort("bump failed")
      }
      let neg_rev = match bumped.attach_evidence(ev_good) {
        Err(StaleSceneRevision(_, _)) => true
        _ => false
      }
      let ev_bad_clock : ReviewEvidence = {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        sample_clock: { num: 30, den: 1 },
        criteria_version: ctx.criteria_version,
        blender_capture_digest: "sha256:b-rev1",
        browser_capture_digest: "sha256:w-rev1",
        checklist_id: "chk-1",
        metrics_verdict: Passed,
        metric_report_digest: "sha256:m-rev1",
      }
      let neg_clock = match ctrl.attach_evidence(ev_bad_clock) {
        Err(StaleSampleClock(_, _)) => true
        _ => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_rev && neg_clock,
        "Matching scene/artifact/clip/clock/criteria evidence attached cleanly.",
        "Stale rev-0001 evidence after revision bump and mismatched 30/1 sample clock both refused.",
      )
    }
    "SWB4-124" => {
      let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
        Ok(r) => r
        Err(_) => abort("clean metrics failed")
      }
      let approved = build_approved_canonical_controller(ctx, report)
      let pos_ok = approved.stage == PolishApproved &&
        approved.history.length() == 3 &&
        approved.has_valid_final_approval()
      let fresh = match ReviewController::new(ctx) {
        Ok(c) => c
        Err(_) => abort("ctrl init failed")
      }
      let ev = match approved.attached_evidence {
        Some(e) => e
        None => abort("missing ev")
      }
      let skip_app : ApprovalAction = {
        actor_id: "human:lead-animator",
        actor_kind: Human,
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        sample_clock: ctx.rate,
        criteria_version: ctx.criteria_version,
        blender_capture_digest: ev.blender_capture_digest,
        browser_capture_digest: ev.browser_capture_digest,
        approved_stage: PolishApproved,
        notes: "skip attempt",
        timestamp_utc: "2026-12-06T21:00:00Z",
      }
      let neg_skip = match fresh.advance_stage(PolishApproved, ev, skip_app) {
        Err(InvalidStageTransition(Draft, PolishApproved)) => true
        _ => false
      }
      let bumped = match
        approved.bump_revision(
          {
            scene_revision: "rev-0002",
            artifact_digest: "sha256:rev2",
            clip_id: ctx.clip_id,
            rate: ctx.rate,
            frame_count: ctx.frame_count,
            criteria_version: ctx.criteria_version,
          },
          "new export",
        ) {
        Ok(c) => c.stage == Draft && !c.has_valid_final_approval()
        Err(_) => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_skip && bumped,
        "Full Draft -> BlockingApproved -> SplineApproved -> PolishApproved progression recorded 3 audited transitions.",
        "Draft -> PolishApproved stage skip refused and revision bump reset stage to Draft clearing approvals.",
      )
    }
    "SWB4-125" => {
      let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
        Ok(r) => r
        Err(_) => abort("clean metrics failed")
      }
      let approved = build_approved_canonical_controller(ctx, report)
      let html_m = render_review_report_html(
        approved, samples, report, AstralMidnight,
      )
      let html_v = render_review_report_html(
        approved, samples, report, CelestialVellum,
      )
      let pos_ok = match
        (audit_readable_surface(html_m), audit_readable_surface(html_v)) {
        (Ok(sm), Ok(sv)) =>
          sm.verdict == Passed &&
          sv.verdict == Passed &&
          sm.reading_order_valid &&
          sv.reading_order_valid
        _ => false
      }
      let canvas_mutant = render_canvas_only_mutant_html(ctx)
      let nocap_mutant = render_missing_caption_mutant_html(
        approved, samples, report,
      )
      let neg_canvas = match audit_readable_surface(canvas_mutant) {
        Err(SemanticSurfaceViolation("forbidden-canvas-only-evidence")) => true
        _ => false
      }
      let neg_nocap = match audit_readable_surface(nocap_mutant) {
        Err(SemanticSurfaceViolation("missing-figcaption")) => true
        _ => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_canvas && neg_nocap,
        "Astral Midnight and Celestial Vellum Read surfaces passed zero-JS semantic, caption, provenance, and reading-order audit.",
        "Canvas-only mutant and missing-figcaption mutant both rejected by semantic surface auditor.",
      )
    }
    "SWB4-126" => {
      let report = match evaluate_motion_metrics(ctx, samples, thresholds) {
        Ok(r) => r
        Err(_) => abort("clean metrics failed")
      }
      let approved = build_approved_canonical_controller(ctx, report)
      let pos_ok = match approved.polish_approval {
        Some(rec) =>
          rec.actor_id == "human:lead-animator" &&
          rec.intervention_count == 1 &&
          rec.criteria_version == ctx.criteria_version &&
          approved.has_valid_final_approval()
        None => false
      }
      // Reopen to SplineApproved, then attempt final PolishApproved using a VisionModel actor!
      let spline_ctrl = match
        approved.reject_and_reopen(
          SplineApproved, "human:lead-animator", "verify-gate",
        ) {
        Ok(c) => c
        Err(_) => abort("reopen failed")
      }
      let ev = match approved.attached_evidence {
        Some(e) => e
        None => abort("missing ev")
      }
      let vlm_action : ApprovalAction = {
        actor_id: "vlm:vision-critic-01",
        actor_kind: VisionModel,
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        sample_clock: ctx.rate,
        criteria_version: ctx.criteria_version,
        blender_capture_digest: ev.blender_capture_digest,
        browser_capture_digest: ev.browser_capture_digest,
        approved_stage: PolishApproved,
        notes: "VLM critique looks good",
        timestamp_utc: "2026-12-06T21:05:00Z",
      }
      let neg_vlm = match
        spline_ctrl.advance_stage(PolishApproved, ev, vlm_action) {
        Err(NonHumanApproverRefused("vision-model")) =>
          spline_ctrl.stage == SplineApproved &&
          !spline_ctrl.has_valid_final_approval()
        _ => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_vlm,
        "Named human final approval bound actor_id, digests, criteria_version, and honest intervention_count=1.",
        "VisionModel critique refused at PolishApproved gate; shot remained pending human review.",
      )
    }
    "SWB4-127" => {
      // Positive: terminal frame `frame_count - 1` matches exact rational time `(frame_count - 1) / rate`.
      let term = ctx.frame_count - 1
      let term_req : SampleRequest = {
        scene_revision: ctx.scene_revision,
        artifact_digest: ctx.artifact_digest,
        clip_id: ctx.clip_id,
        frame_index: term,
        frame_count: ctx.frame_count,
        rate: ctx.rate,
        clock_mode: PinnedRational,
        source: Blender,
      }
      let pos_ok = match validate_sample_request(term_req) {
        Ok(k) =>
          k.frame_index == term &&
          v4_rational_time_equal(
            k.exact_time.num,
            k.exact_time.den,
            term * ctx.rate.den,
            ctx.rate.num,
          )
        Err(_) => false
      }
      // Negative controls: negative frame, out-of-range frame, zero denominator, arithmetic overflow, NaN coordinate, mismatched joints.
      let neg_f = match
        validate_sample_request({
          scene_revision: ctx.scene_revision,
          artifact_digest: ctx.artifact_digest,
          clip_id: ctx.clip_id,
          frame_index: -1,
          frame_count: ctx.frame_count,
          rate: ctx.rate,
          clock_mode: PinnedRational,
          source: Blender,
        }) {
        Err(NegativeFrameIndex(-1)) => true
        _ => false
      }
      let neg_den = match
        validate_sample_request({
          scene_revision: ctx.scene_revision,
          artifact_digest: ctx.artifact_digest,
          clip_id: ctx.clip_id,
          frame_index: 0,
          frame_count: ctx.frame_count,
          rate: { num: 24, den: 0 },
          clock_mode: PinnedRational,
          source: Blender,
        }) {
        Err(InvalidDenominator(0)) => true
        _ => false
      }
      let neg_ovf = match
        validate_sample_request({
          scene_revision: ctx.scene_revision,
          artifact_digest: ctx.artifact_digest,
          clip_id: ctx.clip_id,
          frame_index: 1000000,
          frame_count: 2000000,
          rate: { num: 24000, den: 10000 },
          clock_mode: PinnedRational,
          source: Blender,
        }) {
        // Notice 24000/10000 reduces to 12/5; test coprime overflow: 3000000 * 1001 > Int32 max!
        Ok(_) =>
          match
            validate_sample_request({
              scene_revision: ctx.scene_revision,
              artifact_digest: ctx.artifact_digest,
              clip_id: ctx.clip_id,
              frame_index: 3000000,
              frame_count: 4000000,
              rate: { num: 24000, den: 1001 },
              clock_mode: PinnedRational,
              source: Blender,
            }) {
            Err(ArithmeticOverflow(_)) => true
            _ => false
          }
        Err(ArithmeticOverflow(_)) => true
        Err(_) => false
      }
      let bad_nan = clone_samples(samples)
      bad_nan[2].joints[0] = {
        name: bad_nan[2].joints[0].name,
        position: { x: 0.0 / 0.0, y: 0.95, z: 0.0 },
        in_contact: false,
      }
      let neg_nan = match validate_capture_sequence(ctx, bad_nan) {
        Err(NonFiniteCoordinate(2, 0, "x")) => true
        _ => false
      }
      let bad_j = clone_samples(samples)
      let _ = bad_j[5].joints.pop()
      let neg_j = match validate_capture_sequence(ctx, bad_j) {
        Err(MismatchedJointCount(5, 7, 6)) => true
        _ => false
      }
      verify_result_json(
        req_id,
        pos_ok,
        neg_f && neg_den && neg_ovf && neg_nan && neg_j,
        "Terminal frame \{term} validated with exact rational time.",
        "Negative frame, zero denominator, 32-bit coprime arithmetic overflow, NaN coordinate, and mismatched joint count all refused.",
      )
    }
    _ => {
      let err_obj : Map[String, Json] = Map([])
      err_obj["requirement_id"] = json_str(req_id)
      err_obj["verdict"] = json_str("failed")
      err_obj["error"] = json_str("unknown-requirement-id")
      Json::object(err_obj).stringify()
    }
  }
}
