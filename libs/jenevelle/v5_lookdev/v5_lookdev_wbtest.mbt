///|
/// Whitebox positive and negative-control test suite for Wave 1 frozen schema
/// `hoskinson/jenevelle/v5_lookdev` (`SWB5-068..071` and `SPEC-R2-M01`).

///|
fn make_test_camera() -> CameraTransform {
  {
    matrix_col_major: [
      1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.45,
      3.15, 1.0,
    ],
    yfov_deg: 38.0,
    near_m: 0.1,
    far_m: 50.0,
    projection_kind: "perspective",
    transform_digest: "sha256:cam-runtime-default-v5",
  }
}

///|
fn make_test_identity() -> LookdevCaptureIdentity {
  {
    scene_asset_digest: PINNED_RC4_RIG_SHA256,
    renderer_profile_digest: "sha256:profile-v5-cycles-webgpu",
    fixture_digest: "sha256:fixture-macbeth-v5",
    mask_digest: "sha256:mask-macbeth-v5",
    clip_id: "walk_cycle_01",
    rational_sample: { num: 6L, den: 24L },
    camera_transform: make_test_camera(),
    resolution: { width: 960, height: 540 },
    hdr_env_digest: "sha256:hdr-studio-neutral-v5",
    lighting_setup_digest: "sha256:lights-three-point-v5",
    exposure_ev: 0.0,
    output_primaries: SrgbRec709,
    transfer_function: SrgbOetf,
    tonemapper: AgX,
  }
}

///|
fn make_b0_capture(
  engine : ReferenceEngine,
  id : LookdevCaptureIdentity,
) -> LookdevCaptureRecord {
  {
    capture_id: "cap-blender-b0",
    role: BlenderClean0,
    engine: Some(engine),
    backend: None,
    renderer_version: PINNED_BLENDER_VERSION,
    renderer_build_hash: PINNED_BLENDER_BUILD_HASH,
    identity: id,
    scene_linear_output_sha256: "sha256:b0-linear-0001",
    display_encoded_output_sha256: "sha256:b0-display-0001",
  }
}

///|
fn make_candidate_capture(
  id : LookdevCaptureIdentity,
) -> LookdevCaptureRecord {
  {
    capture_id: "cap-candidate-wgpu",
    role: Candidate,
    engine: None,
    backend: Some(WebGpu),
    renderer_version: "jenevelle-v5.0.0",
    renderer_build_hash: "c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1",
    identity: id,
    scene_linear_output_sha256: "sha256:cand-linear-0001",
    display_encoded_output_sha256: "sha256:cand-display-0001",
  }
}

///|
fn make_test_quad_pins(
  engine : ReferenceEngine,
  fixture : FixtureKind,
) -> ReferenceQuadPins {
  {
    engine,
    backend: WebGpu,
    fixture,
    rational_sample: { num: 6L, den: 24L },
    seed: 42,
    blender_version: PINNED_BLENDER_VERSION,
    blender_build_hash: PINNED_BLENDER_BUILD_HASH,
    blender_binary_sha256: PINNED_BLENDER_BINARY_SHA256,
    threejs_commit: PINNED_THREEJS_COMMIT,
    t0_linear_sha256: "sha256:t0-linear-0001",
    t0_display_sha256: "sha256:t0-display-0001",
    t1_linear_sha256: "sha256:t1-linear-0001",
    t1_display_sha256: "sha256:t1-display-0001",
    b0_linear_sha256: "sha256:b0-linear-0001",
    b0_display_sha256: "sha256:b0-display-0001",
    b1_linear_sha256: "sha256:b1-linear-0001",
    b1_display_sha256: "sha256:b1-display-0001",
  }
}

///|
fn make_six_positive_pairs(
  domain : ColorDomain,
  metric : MetricKind,
  scores : Array[Double],
) -> Array[PositivePairObservation] {
  let kinds = all_six_positive_pairs()
  let out : Array[PositivePairObservation] = []
  for i = 0; i < 6; i = i + 1 {
    let (left_role, right_role) = kinds[i].expected_roles()
    out.push({
      pair_kind: kinds[i],
      left_role,
      right_role,
      domain,
      metric,
      score: scores[i],
    })
  }
  out
}

///|
fn make_fault_obs(
  fault_id : String,
  fixture : FixtureKind,
  roi_id : String,
  domain : ColorDomain,
  metric : MetricKind,
  original_t0 : String,
  score_vs_b0 : Double,
  score_vs_b1 : Double,
) -> FaultControlObservation {
  {
    fault_id,
    fault_magnitude_spec: "+1/3 stop linear multiply by 2^(1/3)",
    source_role: ThreeJsFault(fault_id),
    original_t0_digest: original_t0,
    fault_image_digest: "sha256:fault-" + fault_id + "-mutated",
    fixture,
    roi_id,
    domain,
    metric,
    score_vs_b0,
    score_vs_b1,
  }
}

///|
test "verdict vocabulary enforces exact 10 wire strings and non-upgradable pass semantics" {
  let verdicts : Array[(LookdevVerdict, String, Bool, Bool)] = [
    (Proved, "proved", true, false),
    (Passed, "passed", true, false),
    (Failed, "failed", false, false),
    (Disproved, "disproved", false, false),
    (Counterexample, "counterexample", false, false),
    (Timeout, "timeout", false, true),
    (Unknown, "unknown", false, true),
    (Unsupported, "unsupported", false, true),
    (Cancelled, "cancelled", false, true),
    (ToolError, "tool-error", false, true),
  ]
  for entry in verdicts {
    let (v, wire, exp_pass, exp_inc) = entry
    assert_eq(v.to_wire_string(), wire)
    assert_eq(LookdevVerdict::from_wire_string(wire), Some(v))
    assert_eq(v.is_pass(), exp_pass)
    assert_eq(v.is_inconclusive(), exp_inc)
  }
  assert_eq(LookdevVerdict::from_wire_string("PASS"), None)
  assert_eq(LookdevVerdict::from_wire_string("ok"), None)
}

///|
test "rational sample canonical equality accepts equivalent fractions and refuses invalid clocks" {
  let a : RationalSample = { num: 6L, den: 24L }
  let b : RationalSample = { num: 1L, den: 4L }
  let z1 : RationalSample = { num: 0L, den: 24L }
  let z2 : RationalSample = { num: 0L, den: 1L }
  let bad_zero_den : RationalSample = { num: 6L, den: 0L }
  let bad_neg_num : RationalSample = { num: -1L, den: 24L }
  assert_true(a.equals_canonical(b))
  assert_true(z1.equals_canonical(z2))
  assert_false(a.equals_canonical({ num: 12L, den: 24L }))
  assert_false(bad_zero_den.is_valid())
  assert_false(bad_neg_num.is_valid())
  assert_eq(bad_zero_den.canonicalize(), None)
  assert_false(bad_zero_den.equals_canonical(a))
}

///|
test "SWB5-068 positive: fully matched 14-field identity pair with canonical rational sample passes" {
  let id_ref = make_test_identity()
  let id_cand = { ..id_ref, rational_sample: { num: 1L, den: 4L } }
  let ref_cap = make_b0_capture(Cycles, id_ref)
  let cand_cap = make_candidate_capture(id_cand)
  assert_eq(validate_capture_pair_identity(ref_cap, cand_cap), Ok(()))
}

///|
test "SWB5-068 negative controls: every single-field identity mutation is refused before scoring" {
  let base = make_test_identity()
  let ref_cap = make_b0_capture(Cycles, base)

  let mutated_cam = {
    ..base.camera_transform,
    yfov_deg: 42.0,
    transform_digest: "sha256:cam-mutated",
  }
  let mutations : Array[(String, LookdevCaptureIdentity)] = [
    ("scene_asset_digest", { ..base, scene_asset_digest: "sha256:other-glb" }),
    (
      "renderer_profile_digest",
      { ..base, renderer_profile_digest: "sha256:other-profile" },
    ),
    ("fixture_digest", { ..base, fixture_digest: "sha256:other-fixture" }),
    ("mask_digest", { ..base, mask_digest: "sha256:other-mask" }),
    ("clip_id", { ..base, clip_id: "idle_01" }),
    ("rational_sample", { ..base, rational_sample: { num: 12L, den: 24L } }),
    ("camera_transform", { ..base, camera_transform: mutated_cam }),
    ("resolution", { ..base, resolution: { width: 1280, height: 720 } }),
    ("hdr_env_digest", { ..base, hdr_env_digest: "sha256:other-hdr" }),
    (
      "lighting_setup_digest",
      { ..base, lighting_setup_digest: "sha256:other-lights" },
    ),
    ("exposure_ev", { ..base, exposure_ev: 0.333333 }),
    ("output_primaries", { ..base, output_primaries: DisplayP3 }),
    ("transfer_function", { ..base, transfer_function: Linear }),
    ("tonemapper", { ..base, tonemapper: AcesFilmic }),
  ]
  assert_eq(mutations.length(), 14)
  for entry in mutations {
    let (field_name, mut_id) = entry
    let cand = make_candidate_capture(mut_id)
    match validate_capture_pair_identity(ref_cap, cand) {
      Err(IdentityMismatch(actual_field, _, _)) =>
        assert_eq(actual_field, field_name)
      _ => abort("expected IdentityMismatch for field " + field_name)
    }
  }

  // Equal linear and display output digests on a capture are refused.
  let collapsed_cap = {
    ..make_candidate_capture(base),
    display_encoded_output_sha256: "sha256:cand-linear-0001",
  }
  match validate_capture_pair_identity(ref_cap, collapsed_cap) {
    Err(InvalidIdentityField("scene_linear_output_sha256", _)) => ()
    _ => abort("expected refusal when linear and display digests collapse")
  }
}

///|
test "SWB5-069 metric record positive and negative controls enforce domains and SSIM profile" {
  let valid_chrome : LookdevMetricRecord = {
    fixture: ChromeSphere,
    roi_id: "chrome_sphere_reflection_peak",
    mask_digest: "sha256:mask-chrome-v5",
    linear_domain: PreTonemapSceneLinearRgb,
    display_domain: PostTonemapDisplaySrgbD65Lab,
    ssim_domain: PostTonemapDisplayLuminance,
    mean_linear_rgb_err: 0.012,
    max_linear_rgb_err: 0.045,
    ciede2000_d65_lab: 0.95,
    one_minus_ssim_luma: 0.008,
    ssim_profile: SsimKernelProfile::canonical_default(),
    hdr_peak_location_err_px: Some(0.5),
    roi_energy_rel_err: Some(0.015),
    highlight_width_rel_err: None,
  }
  assert_eq(validate_metric_record(valid_chrome), Ok(()))

  // Negative 1: auto exposure fitting enabled
  let bad_auto_exp = {
    ..valid_chrome,
    ssim_profile: {
      ..SsimKernelProfile::canonical_default(),
      auto_exposure_allowed: true,
    },
  }
  match validate_metric_record(bad_auto_exp) {
    Err(InvalidSsimProfile(_)) => ()
    _ => abort("expected InvalidSsimProfile for auto_exposure_allowed=true")
  }

  // Negative 2: geometric registration enabled
  let bad_reg = {
    ..valid_chrome,
    ssim_profile: {
      ..SsimKernelProfile::canonical_default(),
      geometric_registration_allowed: true,
    },
  }
  match validate_metric_record(bad_reg) {
    Err(InvalidSsimProfile(_)) => ()
    _ => abort("expected InvalidSsimProfile for geometric_registration_allowed")
  }

  // Negative 3: max_linear_rgb_err < mean_linear_rgb_err
  let bad_bounds = { ..valid_chrome, max_linear_rgb_err: 0.005 }
  match validate_metric_record(bad_bounds) {
    Err(InvalidMetricRecord(_)) => ()
    _ => abort("expected InvalidMetricRecord when max < mean")
  }

  // Negative 4: wrong linear domain
  let bad_domain = {
    ..valid_chrome,
    linear_domain: PostTonemapDisplayLuminance,
  }
  match validate_metric_record(bad_domain) {
    Err(DomainMismatch(_)) => ()
    _ => abort("expected DomainMismatch for wrong linear_domain")
  }

  // Negative 5: missing required Chrome sphere HDR peak observable
  let missing_peak = { ..valid_chrome, hdr_peak_location_err_px: None }
  match validate_metric_record(missing_peak) {
    Err(InvalidMetricRecord(_)) => ()
    _ => abort("expected InvalidMetricRecord when chrome peak metric missing")
  }
}

///|
test "SWB5-070 positive: six-pair envelope computes max P, min N, midpoint (P+N)/2, and evaluates candidate against B0" {
  let pins = make_test_quad_pins(Cycles, MacbethChart)
  let pos_pairs = make_six_positive_pairs(
    PreTonemapSceneLinearRgb,
    MeanLinearRgbErr,
    [0.004, 0.003, 0.018, 0.020, 0.017, 0.019],
  )
  let faults = [
    make_fault_obs(
      "exposure_plus_third_stop",
      MacbethChart,
      "macbeth_neutral_patches",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins.t0_linear_sha256,
      0.145,
      0.140,
    ),
  ]
  let env = match
    seal_roi_metric_envelope(
      "profile-cycles-webgpu-v5",
      "macbeth_neutral_patches",
      "sha256:mask-macbeth-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      pos_pairs,
      faults,
    ) {
    Ok(e) => e
    Err(_) => abort("expected separating envelope seal to succeed")
  }
  assert_eq(env.positive_p, 0.020)
  assert_eq(env.negative_n, 0.140)
  assert_eq(env.threshold, Some(0.080))
  assert_eq(env.verdict, Passed)
  assert_false(env.blocks_qualification)
  assert_eq(env.candidate_reference_target, BlenderClean0)

  let id = make_test_identity()
  let ref_b0 = make_b0_capture(Cycles, id)
  let cand = make_candidate_capture(id)

  // Clean candidate within midpoint threshold passes.
  let pass_eval = match
    evaluate_candidate_against_envelope(ref_b0, cand, env, 0.035) {
    Ok(ev) => ev
    Err(_) => abort("expected clean candidate evaluation to succeed")
  }
  assert_eq(pass_eval.verdict, Passed)
  assert_eq(pass_eval.reference_role, BlenderClean0)
  assert_true(
    pass_eval.reference_linear_sha256 != pass_eval.candidate_linear_sha256,
  )

  // Faulty candidate above midpoint threshold fails.
  let fail_eval = match
    evaluate_candidate_against_envelope(ref_b0, cand, env, 0.095) {
    Ok(ev) => ev
    Err(_) => abort("expected failing candidate evaluation to return Ok(Failed)")
  }
  assert_eq(fail_eval.verdict, Failed)
}

///|
test "SWB5-070 negative controls: omitted cross-renderer pair, candidate contamination, missing fault, and P>=N unknown guard" {
  let pins = make_test_quad_pins(Eevee, Grayball)
  let full_pairs = make_six_positive_pairs(
    PreTonemapSceneLinearRgb,
    MeanLinearRgbErr,
    [0.005, 0.004, 0.025, 0.028, 0.024, 0.026],
  )
  let valid_fault = make_fault_obs(
    "exposure_plus_third_stop",
    Grayball,
    "grayball_diffuse_patch",
    PreTonemapSceneLinearRgb,
    MeanLinearRgbErr,
    pins.t0_linear_sha256,
    0.150,
    0.148,
  )

  // Negative 1: omit a cross-renderer pair (T1/B1)
  let missing_cross : Array[PositivePairObservation] = []
  for i = 0; i < 5; i = i + 1 {
    missing_cross.push(full_pairs[i])
  }
  match
    seal_roi_metric_envelope(
      "profile-eevee-webgpu-v5",
      "grayball_diffuse_patch",
      "sha256:mask-grayball-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      missing_cross,
      [valid_fault],
    ) {
    Err(MissingPositivePair(_)) => ()
    _ => abort("expected MissingPositivePair when T1/B1 is omitted")
  }

  // Negative 2: candidate contamination inside positive pair
  let contaminated_pairs : Array[PositivePairObservation] = []
  for i = 0; i < 6; i = i + 1 {
    if i == 2 {
      contaminated_pairs.push({ ..full_pairs[i], left_role: Candidate })
    } else {
      contaminated_pairs.push(full_pairs[i])
    }
  }
  match
    seal_roi_metric_envelope(
      "profile-eevee-webgpu-v5",
      "grayball_diffuse_patch",
      "sha256:mask-grayball-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      contaminated_pairs,
      [valid_fault],
    ) {
    Err(CandidateContamination(_)) => ()
    _ => abort("expected CandidateContamination when Candidate supplies P")
  }

  // Negative 3: zero mapped fault controls
  match
    seal_roi_metric_envelope(
      "profile-eevee-webgpu-v5",
      "grayball_diffuse_patch",
      "sha256:mask-grayball-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      full_pairs,
      [],
    ) {
    Err(MissingFaultControl(_)) => ()
    _ => abort("expected MissingFaultControl when fault_controls is empty")
  }

  // Negative 4: unmutated fault digest equal to T0 digest
  let noop_fault = {
    ..valid_fault,
    fault_image_digest: pins.t0_linear_sha256,
  }
  match
    seal_roi_metric_envelope(
      "profile-eevee-webgpu-v5",
      "grayball_diffuse_patch",
      "sha256:mask-grayball-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      full_pairs,
      [noop_fault],
    ) {
    Err(InvalidFaultControl(_)) => ()
    _ => abort("expected InvalidFaultControl when fault digest equals T0")
  }

  // Negative 5: overlapping envelope (P >= N) yields Unknown and blocks qualification
  let overlapping_fault = {
    ..valid_fault,
    score_vs_b0: 0.025,
    score_vs_b1: 0.028,
  }
  let unknown_env = match
    seal_roi_metric_envelope(
      "profile-eevee-webgpu-v5",
      "grayball_diffuse_patch",
      "sha256:mask-macbeth-v5",
      PreTonemapSceneLinearRgb,
      MeanLinearRgbErr,
      pins,
      full_pairs,
      [overlapping_fault],
    ) {
    Ok(e) => e
    Err(_) => abort("expected overlapping envelope to seal as Unknown")
  }
  assert_eq(unknown_env.verdict, Unknown)
  assert_eq(unknown_env.threshold, None)
  assert_true(unknown_env.blocks_qualification)

  // Candidate against Unknown envelope stays Unknown even at score 0.0!
  let id = make_test_identity()
  let ref_b0 = make_b0_capture(Eevee, id)
  let cand = make_candidate_capture(id)
  let blocked_eval = match
    evaluate_candidate_against_envelope(ref_b0, cand, unknown_env, 0.0) {
    Ok(ev) => ev
    Err(_) => abort("expected candidate evaluation against Unknown to return Ok(Unknown)")
  }
  assert_eq(blocked_eval.verdict, Unknown)
  assert_eq(blocked_eval.frozen_threshold, None)
}

///|
test "SPEC-R2-M01 positive and negative controls: 100% of required ROIs across all 5 fixtures carry pinned T0 single faults" {
  let reqs = canonical_v5_required_rois()
  let maps = canonical_v5_fault_mappings()
  assert_eq(reqs.length(), 12)
  let covered = match validate_roi_fault_coverage(reqs, maps) {
    Ok(n) => n
    Err(_) => abort("expected canonical SPEC-R2-M01 coverage to pass")
  }
  assert_eq(covered, 36)

  // Negative control: removing any of the newly required SPEC-R2-M01 faults fails coverage!
  let dropped_fault_ids = [
    "chrome_env_yaw_plus_15deg", "chrome_specular_mip_bias_plus_1", "material_ball_base_color_transfer_swap",
    "rig_key_light_minus_30pct", "rig_primary_caster_disabled",
  ]
  for dropped in dropped_fault_ids {
    let filtered : Array[RoiFaultMappingEntry] = []
    for fm in maps {
      if fm.fault_id != dropped {
        filtered.push(fm)
      }
    }
    match validate_roi_fault_coverage(reqs, filtered) {
      Err(UnmappedRoiFault(_)) => ()
      _ => abort("expected UnmappedRoiFault when dropping " + dropped)
    }
  }

  // Negative control: a fault derived from Candidate instead of pinned T0 is rejected.
  let bad_role_maps : Array[RoiFaultMappingEntry] = []
  for i = 0; i < maps.length(); i = i + 1 {
    if i == 0 {
      bad_role_maps.push({ ..maps[i], derived_from_role: Candidate })
    } else {
      bad_role_maps.push(maps[i])
    }
  }
  match validate_roi_fault_coverage(reqs, bad_role_maps) {
    Err(InvalidFaultControl(_)) => ()
    _ => abort("expected InvalidFaultControl when fault derives from Candidate")
  }
}

///|
test "SWB5-070 boundary controls: exact P==N stays unknown, duplicate pair refused, and engine mismatch refused" {
  let pins = make_test_quad_pins(Cycles, MaterialBall)
  let pairs = make_six_positive_pairs(
    PostTonemapDisplayLuminance,
    OneMinusSsimLuma,
    [0.002, 0.003, 0.015, 0.018, 0.016, 0.017],
  )
  let eq_fault = make_fault_obs(
    "sheen_lobe_removal",
    MaterialBall,
    "material_ball_grazing_sheen",
    PostTonemapDisplayLuminance,
    OneMinusSsimLuma,
    pins.t0_display_sha256,
    0.018,
    0.025,
  )
  // Exact boundary P == N == 0.018 must stay Unknown (P < N is strict).
  let boundary_env = match
    seal_roi_metric_envelope(
      "profile-cycles-webgpu-v5",
      "material_ball_grazing_sheen",
      "sha256:mask-macbeth-v5",
      PostTonemapDisplayLuminance,
      OneMinusSsimLuma,
      pins,
      pairs,
      [eq_fault],
    ) {
    Ok(e) => e
    Err(_) => abort("expected exact P==N boundary to return Unknown envelope")
  }
  assert_eq(boundary_env.verdict, Unknown)
  assert_eq(boundary_env.threshold, None)
  assert_true(boundary_env.blocks_qualification)

  // Duplicate pair refused
  let dup_pairs = make_six_positive_pairs(
    PostTonemapDisplayLuminance,
    OneMinusSsimLuma,
    [0.002, 0.003, 0.015, 0.018, 0.016, 0.017],
  )
  dup_pairs.push(dup_pairs[0])
  match
    seal_roi_metric_envelope(
      "profile-cycles-webgpu-v5",
      "material_ball_grazing_sheen",
      "sha256:mask-macbeth-v5",
      PostTonemapDisplayLuminance,
      OneMinusSsimLuma,
      pins,
      dup_pairs,
      [eq_fault],
    ) {
    Err(DuplicatePositivePair(_)) => ()
    _ => abort("expected DuplicatePositivePair when T0/T1 appears twice")
  }

  // Separating envelope rejects EEVEE B0 when sealed for Cycles
  let sep_fault = { ..eq_fault, score_vs_b0: 0.080, score_vs_b1: 0.082 }
  let sep_env = match
    seal_roi_metric_envelope(
      "profile-cycles-webgpu-v5",
      "material_ball_grazing_sheen",
      "sha256:mask-macbeth-v5",
      PostTonemapDisplayLuminance,
      OneMinusSsimLuma,
      pins,
      pairs,
      [sep_fault],
    ) {
    Ok(e) => e
    Err(_) => abort("expected separating envelope")
  }
  let id = make_test_identity()
  let wrong_engine_b0 = make_b0_capture(Eevee, id)
  let cand = make_candidate_capture(id)
  match evaluate_candidate_against_envelope(wrong_engine_b0, cand, sep_env, 0.01) {
    Err(InvalidCaptureRole(_)) => ()
    _ => abort("expected InvalidCaptureRole on Cycles/Eevee engine mismatch")
  }
}

///|
test "SWB5-071 RC4 carry-forward tolerances and JSON encoders remain pinned and deterministic" {
  let rc4 = canonical_rc4_round_trip_carry_forward()
  assert_eq(rc4.criteria_version, PINNED_RC4_CRITERIA_VERSION)
  assert_eq(rc4.asymmetric_rig_sha256, PINNED_RC4_RIG_SHA256)
  assert_eq(rc4.rational_samples.length(), 4)
  assert_eq(rc4.max_joint_pos_err_m, 0.005)
  assert_eq(rc4.min_silhouette_iou, 0.9)
  assert_eq(rc4.required_negative_controls.length(), 4)

  let id_json = capture_identity_to_json(make_test_identity()).stringify()
  assert_true(id_json.contains("\"tonemapper\":\"AgX\""))
  assert_true(id_json.contains("\"wire\":\"6/24\""))
}

///|
test "WD-SF-008: normalized identity keys bind directly into proved v5_proofs::capture_identity_equal" {
  let id_a = make_test_identity()
  let id_b = { ..id_a, rational_sample: { num: 1L, den: 4L } }
  let (lk, rk) = normalize_capture_identity_pair_keys(id_a, id_b)
  assert_eq(lk.sample_num, 1)
  assert_eq(lk.sample_den, 4)
  assert_true(
    @v5_proofs.capture_identity_equal(
      lk.asset_id,
      lk.profile_id,
      lk.fixture_id,
      lk.clip_id,
      lk.sample_num,
      lk.sample_den,
      lk.scene_setup_id,
      lk.color_profile_id,
      rk.asset_id,
      rk.profile_id,
      rk.fixture_id,
      rk.clip_id,
      rk.sample_num,
      rk.sample_den,
      rk.scene_setup_id,
      rk.color_profile_id,
    ),
  )

  let id_mut = { ..id_a, tonemapper: Neutral }
  let (lk2, rk2) = normalize_capture_identity_pair_keys(id_a, id_mut)
  assert_true(lk2.color_profile_id != rk2.color_profile_id)
  assert_false(
    @v5_proofs.capture_identity_equal(
      lk2.asset_id,
      lk2.profile_id,
      lk2.fixture_id,
      lk2.clip_id,
      lk2.sample_num,
      lk2.sample_den,
      lk2.scene_setup_id,
      lk2.color_profile_id,
      rk2.asset_id,
      rk2.profile_id,
      rk2.fixture_id,
      rk2.clip_id,
      rk2.sample_num,
      rk2.sample_den,
      rk2.scene_setup_id,
      rk2.color_profile_id,
    ),
  )
}

///|
test "SWB5-069 CIEDE2000 matches Sharma-Wu-Dalal 2005 reference vector and detects sRGB double transfer" {
  // Sharma-Wu-Dalal (2005) Table 1 pair #1: expected DeltaE00 = 2.0425
  let de = ciede2000_delta_e(
    (50.0, 2.6772, -79.7751),
    (50.0, 0.0, -82.7485),
  )
  assert_true(abs_double(de - 2.0425) < 0.001)
  assert_eq(ciede2000_delta_e((50.0, 0.0, 0.0), (50.0, 0.0, 0.0)), 0.0)

  // IEC sRGB EOTF/OETF round-trip
  let lin = srgb_channel_to_linear(0.5)
  let back = linear_channel_to_srgb(lin)
  assert_true(abs_double(back - 0.5) < 1.0e-9)
}

///|
test "SWB5-069 linear + perceptual pixel comparator detects exposure, double sRGB, and Chrome peak shift" {
  let w = 16
  let h = 16
  let n = w * h
  let ref_lin : Array[Double] = Array::make(n * 3, 0.25)
  let cand_lin_same : Array[Double] = Array::make(n * 3, 0.25)
  let cand_lin_exp : Array[Double] = Array::make(n * 3, 0.25 * 1.2599210498948732)
  let ref_srgb : Array[Double] = Array::make(n * 3, 0.5)
  let cand_srgb_same : Array[Double] = Array::make(n * 3, 0.5)
  let cand_srgb_dbl : Array[Double] = Array::make(
    n * 3,
    linear_channel_to_srgb(0.5),
  )
  let mask : Array[Bool] = Array::make(n, true)

  // Put a structured gradient so SSIM variance is non-trivial
  for y = 0; y < h; y = y + 1 {
    for x = 0; x < w; x = x + 1 {
      let i = (y * w + x) * 3
      let v = 0.2 + 0.5 * (x.to_double() / 15.0)
      let sv = linear_channel_to_srgb(v)
      let dv = linear_channel_to_srgb(sv)
      ref_lin[i] = v
      ref_lin[i + 1] = v
      ref_lin[i + 2] = v
      cand_lin_same[i] = v
      cand_lin_same[i + 1] = v
      cand_lin_same[i + 2] = v
      cand_lin_exp[i] = v * 1.2599210498948732
      cand_lin_exp[i + 1] = v * 1.2599210498948732
      cand_lin_exp[i + 2] = v * 1.2599210498948732
      ref_srgb[i] = sv
      ref_srgb[i + 1] = sv
      ref_srgb[i + 2] = sv
      cand_srgb_same[i] = sv
      cand_srgb_same[i + 1] = sv
      cand_srgb_same[i + 2] = sv
      cand_srgb_dbl[i] = dv
      cand_srgb_dbl[i + 1] = dv
      cand_srgb_dbl[i + 2] = dv
    }
  }

  let id = make_test_identity()
  let ref_cap = make_b0_capture(Cycles, id)
  let cand_cap = make_candidate_capture(id)
  let ssim_prof = SsimKernelProfile::canonical_default()

  // Identical buffers -> zero error
  let rec_zero = match
    compare_shaded_roi_buffers(
      ref_cap, cand_cap, MacbethChart, "macbeth_neutral_patches", ref_lin, cand_lin_same,
      ref_srgb, cand_srgb_same, mask, w, h, ssim_prof,
    ) {
    Ok(r) => r
    Err(_) => abort("expected identical buffers to compare cleanly")
  }
  assert_eq(rec_zero.mean_linear_rgb_err, 0.0)
  assert_eq(rec_zero.ciede2000_d65_lab, 0.0)
  assert_eq(rec_zero.one_minus_ssim_luma, 0.0)

  // +1/3 stop exposure & double sRGB transfer -> clear non-zero errors
  let rec_fault = match
    compare_shaded_roi_buffers(
      ref_cap, cand_cap, MacbethChart, "macbeth_neutral_patches", ref_lin, cand_lin_exp,
      ref_srgb, cand_srgb_dbl, mask, w, h, ssim_prof,
    ) {
    Ok(r) => r
    Err(_) => abort("expected faulted buffers to report metrics")
  }
  assert_true(rec_fault.mean_linear_rgb_err > 0.1)
  assert_true(rec_fault.ciede2000_d65_lab > 10.0)
  assert_true(rec_fault.one_minus_ssim_luma > 0.01)

  // SWB5-068 negative control: mismatched tonemapper refuses BEFORE inspecting empty pixel buffers!
  let bad_cand = make_candidate_capture({ ..id, tonemapper: Reinhard })
  match
    compare_shaded_roi_buffers(
      ref_cap, bad_cand, MacbethChart, "macbeth_neutral_patches", [], [], [], [],
      [], 0, 0, ssim_prof,
    ) {
    Err(IdentityMismatch("tonemapper", "AgX", "Reinhard")) => ()
    _ => abort("expected identity mismatch refusal before pixel analysis")
  }

  // Chrome sphere HDR peak centroid shift & highlight width delta
  let chrome_ref : Array[Double] = Array::make(n * 3, 0.1)
  let chrome_shift : Array[Double] = Array::make(n * 3, 0.1)
  // Ref peak centered at (5, 8)
  let p0 = (8 * w + 5) * 3
  chrome_ref[p0] = 8.0
  chrome_ref[p0 + 1] = 8.0
  chrome_ref[p0 + 2] = 8.0
  // Shifted wider peak centered around (9, 8)
  for dx = -1; dx <= 1; dx = dx + 1 {
    let px = (8 * w + 9 + dx) * 3
    chrome_shift[px] = 6.0
    chrome_shift[px + 1] = 6.0
    chrome_shift[px + 2] = 6.0
  }
  let chrome_lin = match
    compute_roi_linear_metrics(chrome_ref, chrome_shift, mask, w, h) {
    Ok(m) => m
    Err(_) => abort("expected chrome linear metrics")
  }
  assert_true(abs_double(chrome_lin.hdr_peak_location_err_px - 4.0) < 0.01)
  assert_true(chrome_lin.highlight_width_rel_err > 0.5)
}

///|
test "SWB5-071 RC4 round-trip preservation passes at observed RC4 bounds and refuses all 4 negative controls" {
  let tol = canonical_rc4_round_trip_carry_forward()
  let base_obs : Rc4RoundTripObservation = {
    scene_revision: 1,
    expected_scene_revision: 1,
    clip_id: "walk_cycle_01",
    expected_clip_id: "walk_cycle_01",
    artifact_digest: PINNED_RC4_RIG_SHA256,
    expected_artifact_digest: PINNED_RC4_RIG_SHA256,
    rational_sample: { num: 6L, den: 24L },
    joints: [
      { name: "root", pos_err_m: 0.000000581, rot_err_rad: 0.0001 },
      { name: "arm_right_asym", pos_err_m: 0.00000042, rot_err_rad: 0.0002 },
    ],
    silhouette_iou: 0.985,
    silhouette_chamfer_px: 0.45,
    bbox_delta_px: 1.0,
    shading_excluded: true,
  }
  let ok_res = match verify_rc4_round_trip_preservation(base_obs, tol) {
    Ok(r) => r
    Err(_) => abort("expected clean RC4 round-trip sample to pass")
  }
  assert_eq(ok_res.verdict, Passed)
  assert_true(ok_res.max_joint_pos_err_m < 0.000001)
  assert_true(ok_res.silhouette_iou >= 0.98)

  // Negative 1: wrong scene_revision
  match
    verify_rc4_round_trip_preservation({ ..base_obs, scene_revision: 2 }, tol) {
    Err(IdentityMismatch("scene_revision", "1", "2")) => ()
    _ => abort("expected scene_revision refusal")
  }
  // Negative 2: wrong clip_id
  match
    verify_rc4_round_trip_preservation({ ..base_obs, clip_id: "wrong_clip" }, tol) {
    Err(IdentityMismatch("clip_id", "walk_cycle_01", "wrong_clip")) => ()
    _ => abort("expected clip_id refusal")
  }
  // Negative 3: wrong artifact_digest
  match
    verify_rc4_round_trip_preservation(
      { ..base_obs, artifact_digest: "sha256:tampered" },
      tol,
    ) {
    Err(IdentityMismatch("artifact_digest", _, "sha256:tampered")) => ()
    _ => abort("expected artifact_digest refusal")
  }
  // Negative 4: perturbed joint pose (+0.08m drift)
  let drifted = match
    verify_rc4_round_trip_preservation(
      {
        ..base_obs,
        joints: [{ name: "arm_right_asym", pos_err_m: 0.08, rot_err_rad: 0.001 }],
      },
      tol,
    ) {
    Ok(r) => r
    Err(_) => abort("expected perturbed pose to return Failed verdict")
  }
  assert_eq(drifted.verdict, Failed)
  assert_true(drifted.failure_reasons.length() > 0)
}

///|
test "N06-B2 bridge replay helpers enforce candidate contamination refusal and threshold evaluation" {
  let pos_contam = bridge_replay_candidate_contamination_json(
    "cycles", "macbeth_chart", "macbeth_neutral_patches", "sha256:mask", "mean_linear_rgb_err",
    true,
  )
  assert_true(pos_contam.contains("\"CandidateContamination\""))
  let fault_contam = bridge_replay_candidate_contamination_json(
    "eevee", "macbeth_chart", "macbeth_neutral_patches", "sha256:mask", "mean_linear_rgb_err",
    false,
  )
  assert_true(fault_contam.contains("\"CandidateContamination\""))

  let pass_eval = bridge_evaluate_envelope_score_json(
    "profile-cycles",
    "cycles",
    "webgl2",
    "macbeth_chart",
    "macbeth_neutral_patches",
    "sha256:mask",
    0,
    1,
    "mean_linear_rgb_err",
    "sha256:t0-l",
    "sha256:t0-d",
    "sha256:t1-l",
    "sha256:t1-d",
    "sha256:b0-l",
    "sha256:b0-d",
    "sha256:b1-l",
    "sha256:b1-d",
    [0.0, 0.001, 0.004, 0.004, 0.004, 0.004],
    "exposure_plus_third_stop",
    "+1/3 stop",
    "sha256:fault-l",
    0.067,
    0.067,
    0.004,
  )
  assert_true(pass_eval.contains("\"verdict\":\"passed\""))

  let fault_eval = bridge_evaluate_envelope_score_json(
    "profile-cycles",
    "cycles",
    "webgl2",
    "macbeth_chart",
    "macbeth_neutral_patches",
    "sha256:mask",
    0,
    1,
    "mean_linear_rgb_err",
    "sha256:t0-l",
    "sha256:t0-d",
    "sha256:t1-l",
    "sha256:t1-d",
    "sha256:b0-l",
    "sha256:b0-d",
    "sha256:b1-l",
    "sha256:b1-d",
    [0.0, 0.001, 0.004, 0.004, 0.004, 0.004],
    "exposure_plus_third_stop",
    "+1/3 stop",
    "sha256:fault-l",
    0.067,
    0.067,
    0.067,
  )
  assert_true(fault_eval.contains("\"verdict\":\"failed\""))
}
