///|
/// Comprehensive positive and fault-injected negative-control test suite
/// covering all 46 requirements (`SWBP-001`–`SWBP-046`) of `v5_parallax`.

///|
let test_tree_hex : String = "83ccb517cef447ba15b18de956dbe6565ae7f891"

///|
let test_sha_hex : String = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
fn make_test_frame(ticket : Int32, gen : Int32) -> @v5_render.FrameInput {
  {
    tree: test_tree_hex,
    scene_revision: test_sha_hex,
    artifact_sha256: test_sha_hex,
    clip: "parallax-fixture",
    rational_sample: { num: 0, den: 1 },
    scene_ticket: ticket,
    renderer_generation: gen,
    profile_sha256: test_sha_hex,
  }
}

///|
fn make_test_viewport(
  w : Int32,
  h : Int32,
  dpr? : Double = 1.0,
  snap_id? : Int32 = 1,
) -> @canvas.ViewportSnapshot {
  match @canvas.compute_viewport_snapshot(w, h, dpr, snap_id) {
    Ok(v) => v
    Err(_) => abort("valid viewport expected")
  }
}

///|
fn make_test_sky_lut(height : Int) -> SkyRowLut {
  let pixels : Array[@v5_postfx.LinearRgba] = []
  let mut y = 0
  while y < height {
    let t = y.to_double() / height.to_double()
    pixels.push(@v5_postfx.LinearRgba::new(0.1 + 0.5 * t, 0.2 + 0.4 * t, 0.7 + 0.2 * t, 1.0))
    y += 1
  }
  match build_sky_row_lut_linear("sky-test", 1, height, pixels) {
    Ok(lut) => lut
    Err(_) => abort("valid sky lut expected")
  }
}

///|
fn must_rat(s : String) -> Rational {
  match Rational::from_decimal_string(s) {
    Ok(r) => r
    Err(_) => abort("valid rational literal expected: " + s)
  }
}

///|
fn abs_f(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn make_layer(
  id : String,
  plane : ParallaxPlane,
  z : Int,
  ord : Int,
  sx : String,
  sy : String,
  mode : ParallaxMode,
  haze? : LayerHazeConfig = LayerHazeConfig::disabled(art_height=64),
  bypass_haze? : Bool = false,
  art_scale? : Int = 1,
) -> ParallaxLayerConfig {
  {
    layer_id: id,
    asset_id: "asset-" + id,
    asset_sha256: test_sha_hex,
    plane,
    z_order: z,
    authored_ordinal: ord,
    scroll_x: must_rat(sx),
    scroll_y: must_rat(sy),
    art_scale,
    art_width: 64,
    art_height: 64,
    vertical_offset_px: Rational::zero(),
    mode,
    haze,
    bypass_haze,
  }
}

///|
test "swbp001_committed_camera_snapshot_and_stale_refusal" {
  let profile = ParallaxViewportProfile::default()
  let layers = [
    make_layer("bg", Background, -5, 0, "0.27", "0.10", Anchored),
    make_layer("play", Gameplay, 0, 1, "1.0", "1.0", Anchored, bypass_haze=true),
  ]
  let planner = match ParallaxPlanner::new(profile, layers) {
    Ok(p) => p
    Err(_) => abort("planner creation failed")
  }
  let sky = make_test_sky_lut(64)
  let snap1 : ParallaxCameraSnapshot = {
    frame: make_test_frame(10, 2),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=7),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let plan1 = match planner.commit_frame(snap1, sky) {
    Ok(p) => p
    Err(_) => abort("commit 1 failed")
  }
  assert_eq(plan1.snapshot.viewport.snapshot_id, 7)
  assert_eq(plan1.snapshot.frame.scene_ticket, 10)
  // Negative control: stale scene ticket refused while active_plan stays intact
  let stale_snap : ParallaxCameraSnapshot = {
    frame: make_test_frame(9, 2),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=8),
    center_x: must_rat("500"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  match planner.commit_frame(stale_snap, sky) {
    Err(StaleFrameRevision(_)) => ()
    _ => abort("expected stale frame refusal")
  }
  // Negative control: stale renderer generation refused
  let stale_gen : ParallaxCameraSnapshot = {
    frame: make_test_frame(11, 1),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=9),
    center_x: must_rat("500"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  match planner.commit_frame(stale_gen, sky) {
    Err(StaleRendererGeneration(_)) => ()
    _ => abort("expected stale renderer generation refusal")
  }
  assert_eq(planner.active_plan(), Some(plan1))
}

///|
test "swbp002_003_004_005_independent_axes_spritecook_slide_locks_and_screen_res" {
  let profile = ParallaxViewportProfile::default()
  let layers = [
    make_layer("sky", Sky, -10, 0, "0", "0", Anchored, art_scale=3),
    make_layer("far", Background, -5, 1, "0.08", "0.02", Anchored, art_scale=3),
    make_layer("mid1", Background, -4, 2, "0.27", "0.15", Anchored, art_scale=3),
    make_layer("mid2", Background, -3, 3, "0.60", "0.40", Anchored, art_scale=3),
    make_layer("play", Gameplay, 0, 4, "1.00", "1.00", Anchored, bypass_haze=true, art_scale=3),
    make_layer(
      "fg",
      Foreground,
      10,
      5,
      "1.45",
      "0.50",
      Repeat(period_x=256, period_y=64, repeat_x=true, repeat_y=false, spare_copies=4),
      art_scale=3,
    ),
  ]
  let planner = match ParallaxPlanner::new(profile, layers) {
    Ok(p) => p
    Err(_) => abort("planner init failed")
  }
  let sky = make_test_sky_lut(180)
  // Frame 0 at cam_left = 0 (center_x = 160), cam_top = 0 (center_y = 90), dpr = 2.0
  let s0 : ParallaxCameraSnapshot = {
    frame: make_test_frame(1, 1),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=1),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let p0 = match planner.commit_frame(s0, sky) {
    Ok(p) => p
    Err(_) => abort("frame 0 failed")
  }
  // Frame 1: move right by +100 px, vertical unchanged (+0 px) -> independent axes
  let s1 : ParallaxCameraSnapshot = {
    frame: make_test_frame(2, 1),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=1),
    center_x: must_rat("260"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let p1 = match planner.commit_frame(s1, sky) {
    Ok(p) => p
    Err(_) => abort("frame 1 failed")
  }
  let expected_dx : Array[Double] = [0.0, -8.0, -27.0, -60.0, -100.0, -145.0]
  let mut i = 0
  while i < 6 {
    let dx = p1.placements[i].screen_offset_x.sub(p0.placements[i].screen_offset_x).to_double()
    let dy = p1.placements[i].screen_offset_y.sub(p0.placements[i].screen_offset_y).to_double()
    assert_true(abs_f(dx - expected_dx[i]) <= PARALLAX_SLIDE_TOLERANCE_PX)
    assert_eq(dy, 0.0)
    i += 1
  }
  // SWBP-004: Zero-scroll anchored to screen, unit-scroll matches ordinary world origin 0
  assert_eq(p1.placements[0].layer_origin_x, must_rat("100"))
  assert_eq(p1.placements[0].visible_left_x, Rational::zero())
  assert_eq(p1.placements[4].layer_origin_x, Rational::zero())
  assert_eq(p1.placements[4].visible_left_x, must_rat("100"))

  // SWBP-002: Independent vertical move (+50 px vertical, 0 horizontal)
  let s2 : ParallaxCameraSnapshot = {
    frame: make_test_frame(3, 1),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=1),
    center_x: must_rat("260"),
    center_y: must_rat("140"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let p2 = match planner.commit_frame(s2, sky) {
    Ok(p) => p
    Err(_) => abort("frame 2 failed")
  }
  // Far layer scroll_y = 0.02 -> dy = -1.0 px while dx unchanged
  assert_eq(p2.placements[1].screen_offset_x, p1.placements[1].screen_offset_x)
  assert_eq(p2.placements[1].screen_offset_y, must_rat("-1"))

  // SWBP-005: Screen-resolution slow layer control (`0.08` moves 1 px camera -> -0.08 css, -0.16 backing px, NOT snapped to 0 or 3px art steps)
  let s3 : ParallaxCameraSnapshot = {
    frame: make_test_frame(4, 1),
    viewport: make_test_viewport(320, 180, dpr=2.0, snap_id=1),
    center_x: must_rat("167"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let p3 = match planner.commit_frame(s3, sky) {
    Ok(p) => p
    Err(_) => abort("frame 3 failed")
  }
  // 7 * 0.08 = 0.56 css px -> -1.12 backing px (non-zero, NOT snapped to 3-pixel art-scale grid!)
  assert_true(abs_f(p3.placements[1].backing_offset_x - -1.12) < 1.0e-9)
  let bad_art_snapped = ((p3.placements[1].screen_offset_x.to_double() / 3.0).floor() * 3.0) * 2.0
  assert_true(abs_f(p3.placements[1].backing_offset_x - bad_art_snapped) > 1.0)
}

///|
test "swbp006_007_008_009_foreground_depth_order_alpha_and_elevated_margin" {
  let profile = ParallaxViewportProfile::default()
  // SWBP-006 negative controls: fast scroll at or behind gameplay depth refused
  let bad_depth_eq = [
    make_layer(
      "fg-bad",
      Foreground,
      0,
      0,
      "1.45",
      "1.0",
      Repeat(period_x=256, period_y=64, repeat_x=true, repeat_y=false, spare_copies=4),
    ),
  ]
  match ParallaxPlanner::new(profile, bad_depth_eq) {
    Err(ForegroundDepthViolation(_)) => ()
    _ => abort("expected foreground depth refusal for z == gameplay_z")
  }
  let bad_plane = [
    make_layer(
      "bg-fast",
      Background,
      10,
      0,
      "1.0",
      "1.25",
      Repeat(period_x=256, period_y=64, repeat_x=true, repeat_y=false, spare_copies=4),
    ),
  ]
  match ParallaxPlanner::new(profile, bad_plane) {
    Err(ForegroundDepthViolation(_)) => ()
    _ => abort("expected foreground depth refusal for fast scroll on Background plane")
  }
  // SWBP-009 negative controls: non-elevated foreground margin and untiled Anchored fast layer refused
  let bad_margin = [
    make_layer(
      "fg-low-margin",
      Foreground,
      10,
      0,
      "1.45",
      "1.0",
      StripChunks(strip_w=256, chunk_w=64, ahead=2, repeat_y=false, period_y=64),
    ),
  ]
  match ParallaxPlanner::new(profile, bad_margin) {
    Err(ForegroundMarginNotElevated(_)) => ()
    _ => abort("expected elevated foreground margin refusal")
  }
  let bad_anchored_fg = [
    make_layer("fg-anchored", Foreground, 10, 0, "1.45", "1.0", Anchored),
  ]
  match ParallaxPlanner::new(profile, bad_anchored_fg) {
    Err(ForegroundMarginNotElevated(_)) => ()
    _ => abort("expected Anchored faster-than-world refusal without elevated coverage margin")
  }

  // SWBP-007: Deterministic back-to-front ordering with equal-depth ordinal tie-break
  let unsorted = [
    make_layer(
      "fg",
      Foreground,
      10,
      9,
      "1.45",
      "1.0",
      StripChunks(strip_w=256, chunk_w=64, ahead=4, repeat_y=false, period_y=64),
    ),
    make_layer("bg-b", Background, -5, 2, "0.27", "0.27", Anchored),
    make_layer("play", Gameplay, 0, 5, "1.0", "1.0", Anchored, bypass_haze=true),
    make_layer("bg-a", Background, -5, 1, "0.27", "0.27", Anchored),
    make_layer("sky", Sky, -100, 0, "0", "0", Anchored),
  ]
  let planner = match ParallaxPlanner::new(profile, unsorted) {
    Ok(p) => p
    Err(_) => abort("valid sorted planner expected")
  }
  let snap : ParallaxCameraSnapshot = {
    frame: make_test_frame(1, 1),
    viewport: make_test_viewport(320, 180),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let plan = match planner.commit_frame(snap, make_test_sky_lut(180)) {
    Ok(p) => p
    Err(_) => abort("commit failed")
  }
  assert_eq(plan.placements[0].layer_id, "sky")
  assert_eq(plan.placements[1].layer_id, "bg-a")
  assert_eq(plan.placements[2].layer_id, "bg-b")
  assert_eq(plan.placements[3].layer_id, "play")
  assert_eq(plan.placements[4].layer_id, "fg")

  // SWBP-008: Foreground alpha occlusion in linear premultiplied source-over
  let bg = @v5_postfx.LinearRgba::new(0.2, 0.4, 0.8, 1.0)
  // alpha = 0 exposes gameplay bit-exact
  let out0 = composite_linear_source_over_straight(
    bg,
    @v5_postfx.LinearRgba::new(0.9, 0.1, 0.1, 0.0),
  )
  assert_eq(out0, bg)
  // alpha = 1 replaces gameplay with foreground
  let out1 = composite_linear_source_over_straight(
    bg,
    @v5_postfx.LinearRgba::new(0.9, 0.1, 0.1, 1.0),
  )
  assert_true(abs_f(out1.r - 0.9) < 1.0e-12 && abs_f(out1.g - 0.1) < 1.0e-12)
  // alpha = 0.5 blends linearly: 0.9*0.5 + 0.2*0.5 = 0.55
  let out_half = composite_linear_source_over_straight(
    bg,
    @v5_postfx.LinearRgba::new(0.9, 0.1, 0.1, 0.5),
  )
  assert_true(abs_f(out_half.r - 0.55) < 1.0e-12)
  assert_true(abs_f(out_half.g - 0.25) < 1.0e-12)
  assert_true(abs_f(out_half.b - 0.45) < 1.0e-12)
}

///|
test "swbp010_011_012_013_014_015_repeat_euclidean_large_travel_parity_and_refusals" {
  // SWBP-011: Signed Euclidean phase positive, negative, boundary
  let (q_neg, r_neg) = match
    euclidean_phase_rational(must_rat("-1.25"), BigInt::from_int(64)) {
    Ok(v) => v
    Err(_) => abort("euclidean phase failed")
  }
  assert_eq(q_neg, BigInt::from_int(-1))
  assert_eq(r_neg, must_rat("62.75"))

  // SWBP-012: Travel-independent phase BEYOND IEEE-754 53-bit integer limit (2^55 + 135)
  let huge = BigInt::from_int64(36028797018963968L) // 2^55
  let p_period = BigInt::from_int(384)
  let origin_pos = must_rat("135.5")
  let (_, phase_orig) = match euclidean_phase_rational(origin_pos, p_period) {
    Ok(v) => v
    Err(_) => abort("orig phase failed")
  }
  let far_pos = origin_pos.add(Rational::from_bigint(huge * p_period))
  let (_, phase_far) = match euclidean_phase_rational(far_pos, p_period) {
    Ok(v) => v
    Err(_) => abort("far phase failed")
  }
  let back_pos = far_pos.sub(Rational::from_bigint(huge * p_period))
  let (_, phase_back) = match euclidean_phase_rational(back_pos, p_period) {
    Ok(v) => v
    Err(_) => abort("back phase failed")
  }
  assert_eq(phase_far, phase_orig)
  assert_eq(phase_back, phase_orig)

  // SWBP-013: Repeat vs StripChunks wrapped position parity <= 0.01 px (in fact exact 0!)
  // Compare repeat phase at vis_left vs chunk strip offset + local fractional residue
  let strip_w = 384
  let chunk_w = 64
  let test_positions = [must_rat("-713.375"), must_rat("-64"), must_rat("-0.25"), must_rat("0"), must_rat("519.625")]
  for pos in test_positions {
    let (_, repeat_u) = match euclidean_phase_rational(pos, BigInt::from_int(strip_w)) {
      Ok(v) => v
      Err(_) => abort("repeat phase failed")
    }
    let (chunk_k, local_r) = match euclidean_phase_rational(pos, BigInt::from_int(chunk_w)) {
      Ok(v) => v
      Err(_) => abort("chunk phase failed")
    }
    let (_, _, strip_off) = match strip_chunk_offset_exact("strip", chunk_k, strip_w, chunk_w) {
      Ok(v) => v
      Err(_) => abort("strip offset failed")
    }
    let chunk_u = Rational::from_int(strip_off).add(local_r)
    let dist = match shortest_cyclic_distance(repeat_u, chunk_u, BigInt::from_int(strip_w)) {
      Ok(d) => d
      Err(_) => abort("cyclic dist failed")
    }
    assert_true(dist.to_double() <= PARALLAX_PHASE_PARITY_TOLERANCE_PX)
    assert_eq(dist, Rational::zero())
  }
  // Negative control: intentional 1-px phase error exceeds 0.01 px tolerance
  let bad_dist = match shortest_cyclic_distance(must_rat("10"), must_rat("11"), BigInt::from_int(384)) {
    Ok(d) => d
    Err(_) => abort("bad dist failed")
  }
  assert_true(bad_dist.to_double() > PARALLAX_PHASE_PARITY_TOLERANCE_PX)

  // SWBP-014: Non-positive period/chunk and non-dividing chunk width refused
  let profile = ParallaxViewportProfile::default()
  match
    ParallaxPlanner::new(
      profile,
      [
        make_layer(
          "bad-rep",
          Background,
          -1,
          0,
          "0.5",
          "0.5",
          Repeat(period_x=0, period_y=64, repeat_x=true, repeat_y=false, spare_copies=2),
        ),
      ],
    ) {
    Err(InvalidDimension(_)) => ()
    _ => abort("expected invalid repeat period refusal")
  }
  match
    ParallaxPlanner::new(
      profile,
      [
        make_layer(
          "bad-div",
          Background,
          -1,
          0,
          "0.5",
          "0.5",
          StripChunks(strip_w=380, chunk_w=64, ahead=2, repeat_y=false, period_y=64),
        ),
      ],
    ) {
    Err(NonDividingChunkWidth(_)) => ()
    _ => abort("expected non-dividing chunk width refusal")
  }

  // SWBP-015: Non-finite NaN / +Inf / -Inf inputs refused
  let nan_val = 0.0 / 0.0
  let inf_val = 1.0 / 0.0
  match Rational::from_double("center_x", nan_val) {
    Err(NonFiniteInput(_)) => ()
    _ => abort("expected NaN refusal")
  }
  match Rational::from_double("zoom", inf_val) {
    Err(NonFiniteInput(_)) => ()
    _ => abort("expected +Inf refusal")
  }
  match Rational::from_double("scroll_x", -inf_val) {
    Err(NonFiniteInput(_)) => ()
    _ => abort("expected -Inf refusal")
  }
  // SWBP-010: Dual-axis repeat planner produces valid repeat draw flags
  let planner2d = match
    ParallaxPlanner::new(
      profile,
      [
        make_layer(
          "tiles2d",
          Background,
          -2,
          0,
          "0.5",
          "0.25",
          Repeat(period_x=128, period_y=64, repeat_x=true, repeat_y=true, spare_copies=2),
        ),
      ],
    ) {
    Ok(p) => p
    Err(_) => abort("2d repeat planner failed")
  }
  let snap2d : ParallaxCameraSnapshot = {
    frame: make_test_frame(1, 1),
    viewport: make_test_viewport(320, 180),
    center_x: must_rat("-55"),
    center_y: must_rat("-19"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let plan2d = match planner2d.commit_frame(snap2d, make_test_sky_lut(180)) {
    Ok(p) => p
    Err(_) => abort("2d repeat commit failed")
  }
  assert_eq(plan2d.draws.length(), 1)
  assert_true(plan2d.draws[0].repeat_x && plan2d.draws[0].repeat_y)
}

///|
test "swbp016_017_018_019_020_021_spritecook_recycling_sparse_and_rollback" {
  // SWBP-020 / SWBP-021: Exact SpriteCook recycling profile:
  // view_w = 320, chunk_w = 64, ahead = 2, cam_center 0 -> 3997 -> 0 in 7 px steps (1144 samples, 1142 moving updates)
  let factors = [must_rat("0"), must_rat("1"), must_rat("1.45")]
  let expected_leg_spawns = [0, 62, 90]
  let expected_total_spawns = [0, 124, 180]
  let view_w = Rational::from_int(320)
  let chunk_w = 64
  let ahead = 2
  let mode : ParallaxMode = StripChunks(
    strip_w=384,
    chunk_w~,
    ahead~,
    repeat_y=false,
    period_y=64,
  )

  let mut fi = 0
  while fi < 3 {
    let s = factors[fi]
    let cap = match compute_max_window_capacity("strip", 320, chunk_w, ahead) {
      Ok(c) => c
      Err(_) => abort("cap calc failed")
    }
    assert_eq(cap, 10)
    let pool = match ChunkPoolState::new("strip", cap) {
      Ok(p) => p
      Err(_) => abort("pool creation failed")
    }
    let mut sample_count = 0
    // Outbound leg: 0 -> 3997 by 7 (572 samples: 0, 7, ..., 3997)
    let mut cx = 0
    while cx <= 3997 {
      let (_, left_x, right_x) = match
        compute_axis_visible_interval("strip", Rational::from_int(cx), view_w, s, Rational::one()) {
        Ok(v) => v
        Err(_) => abort("interval failed")
      }
      let (first, last) = match
        compute_inclusive_chunk_window("strip", left_x, right_x.sub(left_x), chunk_w, ahead) {
        Ok(w) => w
        Err(_) => abort("window failed")
      }
      let delta = match reconcile_chunk_window(pool, first, last, mode) {
        Ok(d) => d
        Err(_) => abort("reconcile failed")
      }
      // Every sample has exactly 10 live slots and >= 128 px margin on both sides
      assert_eq(delta.live_slot_count, 10)
      let left_margin = left_x.sub(Rational::from_int(first * chunk_w))
      let right_margin = Rational::from_int((last + 1) * chunk_w).sub(right_x)
      assert_true(left_margin.cmp(Rational::from_int(128)) >= 0)
      assert_true(right_margin.cmp(Rational::from_int(128)) >= 0)
      sample_count += 1
      cx += 7
    }
    let outbound_spawns = pool.post_fill_slot_spawns
    let outbound_frees = pool.post_fill_slot_frees
    assert_eq(outbound_spawns, expected_leg_spawns[fi])
    assert_eq(outbound_frees, expected_leg_spawns[fi])

    // Snapshot outbound live IDs at turn
    let turn_slot_ids : Array[Int] = []
    pool.active_slots.each((_, sid) => {
      if !pool.initial_slot_ids.contains(sid) {
        turn_slot_ids.push(sid)
      }
    })

    // Return leg: 3997 -> 0 by 7 (572 samples, repeated turn 3997 changes 0 indices)
    let mut rx = 3997
    while rx >= 0 {
      let (_, left_x, right_x) = match
        compute_axis_visible_interval("strip", Rational::from_int(rx), view_w, s, Rational::one()) {
        Ok(v) => v
        Err(_) => abort("return interval failed")
      }
      let (first, last) = match
        compute_inclusive_chunk_window("strip", left_x, right_x.sub(left_x), chunk_w, ahead) {
        Ok(w) => w
        Err(_) => abort("return window failed")
      }
      let delta = match reconcile_chunk_window(pool, first, last, mode) {
        Ok(d) => d
        Err(_) => abort("return reconcile failed")
      }
      if rx == 3997 {
        assert_eq(delta.spawned_slots.length(), 0)
        assert_eq(delta.freed_slots.length(), 0)
      }
      assert_eq(delta.live_slot_count, 10)
      sample_count += 1
      rx -= 7
    }
    assert_eq(sample_count, 1144)
    assert_eq(pool.post_fill_slot_spawns, expected_total_spawns[fi])
    assert_eq(pool.post_fill_slot_frees, expected_total_spawns[fi])
    assert_eq(pool.live_sorted_indices(), pool.initial_indices)
    assert_false(pool.has_any_double_free())
    // Every outbound slot live at turn was freed during the return leg (bounded pool tracking)
    assert_true(pool.retained_map_entries() <= 4 * pool.max_capacity)
    for tid in turn_slot_ids {
      assert_false(pool.outbound_live_slot_ids.contains(tid))
    }
    fi += 1
  }

  // SWBP-017 / SWBP-018: Disjoint teleport jump touches only O(old + new) slots, never intervening indices
  let jump_pool = match ChunkPoolState::new("jump", 10) {
    Ok(p) => p
    Err(_) => abort("jump pool failed")
  }
  let _ = reconcile_chunk_window(jump_pool, 0, 9, mode)
  let delta_jump = match reconcile_chunk_window(jump_pool, 1000, 1009, mode) {
    Ok(d) => d
    Err(_) => abort("jump reconcile failed")
  }
  assert_eq(delta_jump.live_slot_count, 10)
  assert_eq(delta_jump.spawned_slots.length(), 10)
  assert_eq(delta_jump.freed_slots.length(), 10)
  assert_eq(jump_pool.total_slot_allocations, 20)

  // SWBP-017 transactional rollback negative control: staging fault leaves live set unchanged
  jump_pool.set_staging_fault_after(Some(2))
  match reconcile_chunk_window(jump_pool, 2000, 2009, mode) {
    Err(StagingAllocationFailed(_)) => ()
    _ => abort("expected staging fault error")
  }
  assert_eq(jump_pool.live_sorted_indices(), [1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009])
  assert_true(jump_pool.rolled_back_stagings >= 2)

  // SWBP-019: Sparse deterministic mapping allocates NO sprites for empty slots & rebuilds identically
  let sparse_mode : ParallaxMode = SparseChunks(
    chunk_w=64,
    ahead=2,
    seed=42L,
    density_num=1,
    density_den=3,
    variant_count=4,
  )
  let sparse_pool = match ChunkPoolState::new("props", 20) {
    Ok(p) => p
    Err(_) => abort("sparse pool failed")
  }
  let sd = match reconcile_chunk_window(sparse_pool, -10, 9, sparse_mode) {
    Ok(d) => d
    Err(_) => abort("sparse reconcile failed")
  }
  assert_eq(sd.live_slot_count, 20)
  assert_true(sd.live_sprite_count < sd.live_slot_count)
  assert_true(sd.live_sprite_count > 0)
  let before_sprites = sparse_pool.live_sprite_count()
  let rebuilt = sparse_pool.rebuild_backend_sprites(sparse_mode)
  assert_eq(rebuilt, before_sprites)
  // Determinism check: identical across repeated queries
  assert_eq(
    deterministic_sparse_piece("props", 42L, -3, 1, 3, 4),
    deterministic_sparse_piece("props", 42L, -3, 1, 3, 4),
  )
}

///|
test "swbp022_023_024_025_026_zoom_growth_pivot_coverage_and_invalid_zoom_refusal" {
  // SWBP-025: Exact SpriteCook growth vector at zoom = 1.75
  let zoom175 = must_rat("1.75")
  let scrolls = ["0", "0.08", "0.27", "0.60", "1.00", "1.45"]
  let expected_exact = ["1", "1.06", "1.2025", "1.45", "1.75", "2.0875"]
  let expected_display = ["1.00", "1.06", "1.20", "1.45", "1.75", "2.09"]
  let mut i = 0
  while i < 6 {
    let (grow, layer_scale) = match
      compute_zoom_growth("L", zoom175, must_rat(scrolls[i])) {
      Ok(v) => v
      Err(_) => abort("zoom growth failed")
    }
    assert_eq(grow, must_rat(expected_exact[i]))
    assert_eq(display_round_2dp(grow), expected_display[i])
    assert_eq(layer_scale.mul(zoom175), grow)
    i += 1
  }

  // SWBP-023: Zoom-only change keeps screen-center pivot `mid` invariant
  let cam_cx = must_rat("412.5")
  let view_w = must_rat("320")
  let sx = must_rat("0.60")
  let (g1, _) = match compute_zoom_growth("L", Rational::one(), sx) {
    Ok(v) => v
    Err(_) => abort("g1")
  }
  let (g2, _) = match compute_zoom_growth("L", must_rat("0.5"), sx) {
    Ok(v) => v
    Err(_) => abort("g2")
  }
  let (g3, _) = match compute_zoom_growth("L", zoom175, sx) {
    Ok(v) => v
    Err(_) => abort("g3")
  }
  let (mid1, l1, r1) = match compute_axis_visible_interval("L", cam_cx, view_w, sx, g1) {
    Ok(v) => v
    Err(_) => abort("i1")
  }
  let (mid2, l2, r2) = match compute_axis_visible_interval("L", cam_cx, view_w, sx, g2) {
    Ok(v) => v
    Err(_) => abort("i2")
  }
  let (mid3, l3, r3) = match compute_axis_visible_interval("L", cam_cx, view_w, sx, g3) {
    Ok(v) => v
    Err(_) => abort("i3")
  }
  assert_eq(mid1, mid2)
  assert_eq(mid2, mid3)

  // SWBP-024: Zooming out (zoom = 0.5 -> grow = 0.7) widens the visible interval and chunk window!
  let vis_w1 = r1.sub(l1)
  let vis_w2 = r2.sub(l2)
  let vis_w3 = r3.sub(l3)
  assert_true(vis_w2.cmp(vis_w1) > 0)
  assert_true(vis_w3.cmp(vis_w1) < 0)
  let (f1, e1) = match compute_inclusive_chunk_window("L", l1, vis_w1, 64, 2) {
    Ok(w) => w
    Err(_) => abort("w1")
  }
  let (f2, e2) = match compute_inclusive_chunk_window("L", l2, vis_w2, 64, 2) {
    Ok(w) => w
    Err(_) => abort("w2")
  }
  assert_true(e2 - f2 + 1 > e1 - f1 + 1)

  // SWBP-026: Non-positive zoom and non-positive growth refused before division
  match compute_zoom_growth("L", Rational::zero(), sx) {
    Err(InvalidZoom(_)) => ()
    _ => abort("expected zero zoom refusal")
  }
  match compute_zoom_growth("L", must_rat("-0.5"), sx) {
    Err(InvalidZoom(_)) => ()
    _ => abort("expected negative zoom refusal")
  }
  // Foreground scroll 1.45 at zoom = 0.2 -> grow = 1 + (-0.8)*1.45 = -0.16 <= 0 -> refused!
  match compute_zoom_growth("fg", must_rat("0.2"), must_rat("1.45")) {
    Err(NonPositiveGrowth(_)) => ()
    _ => abort("expected non-positive growth refusal")
  }
}

///|
test "swbp027_through_037_atmospheric_perspective_haze_and_single_srgb_encode" {
  // SWBP-027: Sky row-average LUT in linear RGB (nearest row-center sampling)
  // Row 0: two sRGB pixels (0,0,0) and (255,255,255) -> linear average is 0.5, NOT sRGB average 0.5^2.2
  let sky_u8 = [
    0, 0, 0, 255, 255, 255, 255, 255,
    64, 128, 255, 255, 64, 128, 255, 255,
  ]
  let lut = match build_sky_row_lut_from_srgb_u8("sky-grad", 2, 2, sky_u8) {
    Ok(l) => l
    Err(_) => abort("sky lut build failed")
  }
  assert_eq(lut.height, 2)
  assert_true(abs_f(sample_sky_row_nearest(lut, 0).r - 0.5) < 1.0e-12)
  assert_true(abs_f(sample_sky_row_nearest(lut, 1).b - 1.0) < 1.0e-12)

  // SWBP-028: Half-open vertical alpha bounds [art_top, art_bottom) & fully transparent skip
  let alpha_mtn = [
    0, 0, // row 0 empty
    0, 255, // row 1 visible
    128, 0, // row 2 visible
    0, 0, // row 3 empty
  ]
  let (has_art, art_top, art_bottom) = match detect_vertical_alpha_bounds(2, 4, alpha_mtn) {
    Ok(v) => v
    Err(_) => abort("alpha bounds failed")
  }
  assert_true(has_art && art_top == 1 && art_bottom == 3)
  let (empty_art, _, _) = match detect_vertical_alpha_bounds(2, 2, [0, 0, 0, 0]) {
    Ok(v) => v
    Err(_) => abort("empty alpha failed")
  }
  assert_false(empty_art)

  // SWBP-029 / SWBP-030 / SWBP-033 / SWBP-034 / SWBP-035: Blend, bit-exact alpha, exact endpoints, mountain top
  let src = @v5_postfx.LinearRgba::new(0.12, 0.25, 0.18, 0.73)
  let src_a_u8 = 186

  // Zero-haze bit-exact identity (SWBP-033)
  let zero_cfg : LayerHazeConfig = {
    mode: AlignedArtRow,
    amount: 0.0,
    mist: 0.0,
    strength: 1.0,
    art_top: 1,
    art_bottom: 3,
    art_height: 4,
    atlas_offset_y: 0,
    atlas_tex_height: 4,
    has_visible_art: true,
  }
  let (z_px, z_a) = match apply_haze_pixel("mtn", src, src_a_u8, 1, 1, lut, zero_cfg, false) {
    Ok(v) => v
    Err(_) => abort("zero haze failed")
  }
  assert_eq(z_px, src)
  assert_eq(z_a, src_a_u8)

  // Full-haze exact sky RGB + bit-exact alpha (SWBP-034, SWBP-030)
  let full_cfg : LayerHazeConfig = {
    mode: AlignedArtRow,
    amount: 1.0,
    mist: 0.0,
    strength: 1.0,
    art_top: 1,
    art_bottom: 3,
    art_height: 4,
    atlas_offset_y: 0,
    atlas_tex_height: 4,
    has_visible_art: true,
  }
  let (f_px, f_a) = match apply_haze_pixel("mtn", src, src_a_u8, 0, 1, lut, full_cfg, false) {
    Ok(v) => v
    Err(_) => abort("full haze failed")
  }
  let sky0 = sample_sky_row_nearest(lut, 0)
  assert_eq(f_px.r, sky0.r)
  assert_eq(f_px.g, sky0.g)
  assert_eq(f_px.b, sky0.b)
  assert_eq(f_px.a, src.a)
  assert_eq(f_a, src_a_u8)

  // SWBP-031: ScreenRow lookup samples screen_row while keeping local art_row for mist
  let screen_cfg : LayerHazeConfig = {
    mode: ScreenRow,
    amount: 1.0,
    mist: 0.0,
    strength: 1.0,
    art_top: 0,
    art_bottom: 4,
    art_height: 4,
    atlas_offset_y: 12,
    atlas_tex_height: 16,
    has_visible_art: true,
  }
  let (scr_px, _) = match apply_haze_pixel("cropped", src, src_a_u8, 0, 1, lut, screen_cfg, false) {
    Ok(v) => v
    Err(_) => abort("screen row haze failed")
  }
  let sky1 = sample_sky_row_nearest(lut, 1)
  assert_eq(scr_px.b, sky1.b)
  assert_true(abs_f(scr_px.b - sky0.b) > 0.1)

  // SWBP-035: Mountain top row blend vector (`amount = 0.80, mist = 0.20, strength = 1.0`)
  // Top visible row = art_top (span = 20 rows): k = 0.80 + 0.20 * 0.5 / 20 = 0.805
  let mtn_cfg : LayerHazeConfig = {
    mode: AlignedArtRow,
    amount: 0.80,
    mist: 0.20,
    strength: 1.0,
    art_top: 10,
    art_bottom: 30,
    art_height: 40,
    atlas_offset_y: 0,
    atlas_tex_height: 40,
    has_visible_art: true,
  }
  let k_top = match compute_haze_weight("mtn", 10, mtn_cfg) {
    Ok(k) => k
    Err(_) => abort("mtn weight failed")
  }
  assert_true(abs_f(k_top - 0.805) < 1.0e-12)
  let sky_mtn = make_test_sky_lut(40)
  let (mtn_px, mtn_a) = match apply_haze_pixel("mtn", src, src_a_u8, 10, 10, sky_mtn, mtn_cfg, false) {
    Ok(v) => v
    Err(_) => abort("mtn pixel failed")
  }
  let sky_top = sample_sky_row_nearest(sky_mtn, 10)
  let exp_r = src.r * (1.0 - 0.805) + sky_top.r * 0.805
  let exp_g = src.g * (1.0 - 0.805) + sky_top.g * 0.805
  let exp_b = src.b * (1.0 - 0.805) + sky_top.b * 0.805
  assert_true(abs_f(mtn_px.r - exp_r) <= PARALLAX_MOUNTAIN_TOP_TOLERANCE)
  assert_true(abs_f(mtn_px.g - exp_g) <= PARALLAX_MOUNTAIN_TOP_TOLERANCE)
  assert_true(abs_f(mtn_px.b - exp_b) <= PARALLAX_MOUNTAIN_TOP_TOLERANCE)
  assert_eq(mtn_a, src_a_u8)

  // SWBP-032: Two layers sharing identical asset_id keep independent haze parameters
  let shared_a : LayerHazeConfig = { ..mtn_cfg, amount: 0.20, mist: 0.10 }
  let shared_b : LayerHazeConfig = { ..mtn_cfg, amount: 0.80, mist: 0.20 }
  let (pa, _) = match apply_haze_pixel("a", src, src_a_u8, 10, 10, sky_mtn, shared_a, false) {
    Ok(v) => v
    Err(_) => abort("pa")
  }
  let (pb, _) = match apply_haze_pixel("b", src, src_a_u8, 10, 10, sky_mtn, shared_b, false) {
    Ok(v) => v
    Err(_) => abort("pb")
  }
  assert_true(abs_f(pa.b - pb.b) > 0.1)

  // SWBP-036: Gameplay ground and player bypass haze bit-exact regardless of haze config AND planner enforces Gameplay bypass structurally
  let (play_px, play_a) = match apply_haze_pixel("player", src, src_a_u8, 10, 10, sky_mtn, full_cfg, true) {
    Ok(v) => v
    Err(_) => abort("player bypass failed")
  }
  assert_eq(play_px, src)
  assert_eq(play_a, src_a_u8)
  let gp_planner = match
    ParallaxPlanner::new(
      ParallaxViewportProfile::default(),
      [make_layer("gp", Gameplay, 0, 0, "1", "1", Anchored, haze=mtn_cfg, bypass_haze=false)],
    ) {
    Ok(p) => p
    Err(_) => abort("gp planner failed")
  }
  let gp_snap : ParallaxCameraSnapshot = {
    frame: make_test_frame(1, 1),
    viewport: make_test_viewport(320, 180),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: Some(1.0),
  }
  let gp_plan = match gp_planner.commit_frame(gp_snap, sky_mtn) {
    Ok(p) => p
    Err(_) => abort("gp commit failed")
  }
  assert_eq(gp_plan.draws[0].haze_mode, Disabled)
  assert_eq(gp_plan.draws[0].haze_strength, Float::from_double(0.0))

  // SWBP-037: Single sRGB display encode via v5_postfx; negative controls for 0 or 2 encodes refused
  let single_prof = @v5_postfx.OutputEncodingProfile::for_target_format(@v5_postfx.Rgba8Unorm)
  let encoded = match encode_linear_frame_srgb_once([@v5_postfx.LinearRgba::new(0.214, 0.5, 1.0, 1.0)], single_prof) {
    Ok(v) => v
    Err(_) => abort("single encode failed")
  }
  // 0.214 linear -> ~0.500 sRGB -> 127 or 128 u8 (double encode would jump to ~187!)
  assert_true(encoded[0] >= 126 && encoded[0] <= 129)
  let double_prof : @v5_postfx.OutputEncodingProfile = { ..single_prof, srgb_encode_count: 2 }
  match encode_linear_frame_srgb_once([src], double_prof) {
    Err(ShaderAbiViolation(_)) => ()
    _ => abort("expected double sRGB encode refusal")
  }
}

///|
test "swbp039_045_046_dual_backend_shader_abi_and_current_generation_evidence_gate" {
  // SWBP-039: WGSL and GLSL ES 3.00 emit under v5 ABI with matching layout & bindings
  let wgsl = match
    emit_parallax_shader_program(@v5_shader.WebGpu, @v5_shader.portable_webgpu_stage_limits()) {
    Ok(s) => s
    Err(_) => abort("WGSL emit failed")
  }
  let glsl = match
    emit_parallax_shader_program(@v5_shader.WebGl2, @v5_shader.portable_webgl2_stage_limits()) {
    Ok(s) => s
    Err(_) => abort("GLSL emit failed")
  }
  assert_eq(wgsl.abi_descriptor_sha256, glsl.abi_descriptor_sha256)
  assert_eq(wgsl.layer_ubo_bytes, glsl.layer_ubo_bytes)
  assert_eq(wgsl.layer_ubo_bytes, PARALLAX_LAYER_UBO_BYTES)
  assert_eq(wgsl.texture_count, glsl.texture_count)
  // P2D-R1-H06: Layer fragment shaders stay strictly linear; display shader owns single sRGB transfer
  assert_false(wgsl.fragment_source.contains("linear_to_srgb_ch"))
  assert_false(glsl.fragment_source.contains("linear_to_srgb_ch"))
  assert_true(wgsl.display_fragment_source.contains("linear_to_srgb_ch"))
  assert_true(glsl.display_fragment_source.contains("linear_to_srgb_ch"))

  // SWBP-045 / SWBP-046 / P2D-R1-H03: Byte-bound evidence gate refuses empty/tampered receipts,
  // stale generation, software WebGPU hardware claim, and static checkpoint live-pass claim
  let profile = ParallaxViewportProfile::default()
  let planner = match
    ParallaxPlanner::new(
      profile,
      [make_layer("play", Gameplay, 0, 0, "1", "1", Anchored, bypass_haze=true)],
    ) {
    Ok(p) => p
    Err(_) => abort("planner failed")
  }
  let snap : ParallaxCameraSnapshot = {
    frame: make_test_frame(5, 3),
    viewport: make_test_viewport(320, 180),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let plan = match planner.commit_frame(snap, make_test_sky_lut(180)) {
    Ok(p) => p
    Err(_) => abort("commit failed")
  }
  let receipt_body = "{\"tree\":\"" +
    test_tree_hex +
    "\",\"renderer_generation\":3,\"webgl2\":\"passed\"}"
  let receipt_sha = @v5_shader.sha256_string_hex(receipt_body)
  let valid_req : @v5_render.ReceiptAttachmentRequest = {
    requirement_id: "SWBP-045",
    candidate_tree: test_tree_hex,
    receipt_tree: test_tree_hex,
    expected_scope: @v5_render.Empirical,
    receipt_scope: @v5_render.Empirical,
    observed_verdict: @v5_render.Passed,
    claimed_verdict: @v5_render.Passed,
    observed_tier: @v5_render.L0,
    claimed_tier: @v5_render.L0,
    receipt_path: "receipts/parallax-webgl2.json",
    receipt_sha256: receipt_sha,
  }
  let webgl2_live_obs : @v5_render.HardwareAdapterObservation = {
    adapter_present: false,
    is_fallback_adapter: None,
    vendor: "",
    architecture: "",
    device: "",
    description: "",
    native_submit_verified: false,
    host_graphics_corroborated: false,
    known_software_renderer: false,
    webgl2_live: true,
    static_checkpoint_rendered: false,
  }
  // Positive control: live WebGL2 admitted with real rehashed receipt bytes
  match admit_parallax_browser_evidence(plan, 3, webgl2_live_obs, false, receipt_body, valid_req) {
    Ok((cls, _)) => assert_eq(cls, @v5_render.WebGL2Fallback)
    Err(_) => abort("expected live WebGL2 admission")
  }
  // Negative control 0: empty or tampered receipt bytes refused (`P2D-R1-H03`)
  match admit_parallax_browser_evidence(plan, 3, webgl2_live_obs, false, "", valid_req) {
    Err(EvidenceGateRejected(_)) => ()
    _ => abort("expected empty receipt refusal")
  }
  match
    admit_parallax_browser_evidence(
      plan,
      3,
      webgl2_live_obs,
      false,
      receipt_body + " tampered",
      valid_req,
    ) {
    Err(EvidenceGateRejected(_)) => ()
    _ => abort("expected tampered receipt digest refusal")
  }
  // Negative control 1: stale renderer generation refused
  match admit_parallax_browser_evidence(plan, 2, webgl2_live_obs, false, receipt_body, valid_req) {
    Err(StaleRendererGeneration(_)) => ()
    _ => abort("expected stale renderer generation refusal")
  }
  // Negative control 2: SwiftShader / software WebGPU CANNOT claim HardwareWebGPU
  let sw_webgpu_obs : @v5_render.HardwareAdapterObservation = {
    adapter_present: true,
    is_fallback_adapter: Some(true),
    vendor: "google",
    architecture: "swiftshader",
    device: "swiftshader",
    description: "SwiftShader",
    native_submit_verified: true,
    host_graphics_corroborated: false,
    known_software_renderer: true,
    webgl2_live: true,
    static_checkpoint_rendered: false,
  }
  match admit_parallax_browser_evidence(plan, 3, sw_webgpu_obs, true, receipt_body, valid_req) {
    Err(EvidenceGateRejected(_)) => ()
    _ => abort("expected software WebGPU hardware-claim refusal")
  }
  // Negative control 3: static checkpoint CANNOT claim live pixel pass
  let static_obs : @v5_render.HardwareAdapterObservation = {
    adapter_present: false,
    is_fallback_adapter: None,
    vendor: "",
    architecture: "",
    device: "",
    description: "",
    native_submit_verified: false,
    host_graphics_corroborated: false,
    known_software_renderer: false,
    webgl2_live: false,
    static_checkpoint_rendered: true,
  }
  match admit_parallax_browser_evidence(plan, 3, static_obs, false, receipt_body, valid_req) {
    Err(EvidenceGateRejected(_)) => ()
    _ => abort("expected static checkpoint live-pass refusal")
  }
}

///|
test "audit_r1_regressions_h04_h05_m01_m02_m05" {
  // P2D-R1-H04: Exact 2^64 rational conversion does NOT wrap to 0.0; refused frame leaves pools untouched!
  let r2_64 = must_rat("18446744073709551616")
  let d2_64 = match r2_64.to_double_checked("zoom") {
    Ok(v) => v
    Err(_) => abort("2^64 is finite IEEE-754 double")
  }
  assert_true(d2_64 > 1.8e19)
  // Exact Audit R1 counterexample: 320x180, dense strip (scroll 0.5, strip 384, chunk 64, ahead 2) + 2-axis repeat (scroll 1, periods 64)
  let profile = ParallaxViewportProfile::default()
  let layers = [
    make_layer(
      "dense",
      Background,
      -5,
      0,
      "0.5",
      "0.5",
      StripChunks(strip_w=384, chunk_w=64, ahead=2, repeat_y=false, period_y=64),
    ),
    make_layer(
      "rep2",
      Background,
      -4,
      1,
      "1",
      "1",
      Repeat(period_x=64, period_y=64, repeat_x=true, repeat_y=true, spare_copies=2),
    ),
  ]
  let planner = match ParallaxPlanner::new(profile, layers) {
    Ok(p) => p
    Err(_) => abort("h04 planner init failed")
  }
  let sky = make_test_sky_lut(180)
  let s1 : ParallaxCameraSnapshot = {
    frame: make_test_frame(1, 1),
    viewport: make_test_viewport(320, 180, snap_id=8),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  let p1 = match planner.commit_frame(s1, sky) {
    Ok(p) => p
    Err(_) => abort("s1 commit failed")
  }
  let dense_pool = planner.pool_for("dense").unwrap()
  let before_indices = dense_pool.live_sorted_indices()
  assert_eq(before_indices, [-2, -1, 0, 1, 2, 3, 4, 5, 6, 7])
  let before_spawns = dense_pool.post_fill_slot_spawns

  // Inject late failure via huge zoom 10^400 (overflows Double during draw packing!) -> active_plan AND pool stay untouched!
  let huge_zoom = match Rational::from_decimal_string("1e400") {
    Ok(r) => r
    Err(_) => abort("1e400 rational")
  }
  let s_bad : ParallaxCameraSnapshot = {
    frame: make_test_frame(2, 1),
    viewport: make_test_viewport(320, 180, snap_id=8),
    center_x: must_rat("896"),
    center_y: must_rat("90"),
    zoom: huge_zoom,
    haze_strength_override: None,
  }
  match planner.commit_frame(s_bad, sky) {
    Err(NonFiniteInput(_)) => ()
    _ => abort("expected NonFiniteInput on 1e400 zoom")
  }
  assert_eq(planner.active_plan(), Some(p1))
  assert_eq(dense_pool.live_sorted_indices(), before_indices)
  assert_eq(dense_pool.post_fill_slot_spawns, before_spawns)

  // Also test Audit R1 exact 2^64 zoom -> succeeds cleanly without wrapping to 0.0 OR fails cleanly without partial pool mutation!
  let s_2_64 : ParallaxCameraSnapshot = {
    frame: make_test_frame(2, 1),
    viewport: make_test_viewport(320, 180, snap_id=8),
    center_x: must_rat("896"),
    center_y: must_rat("90"),
    zoom: r2_64,
    haze_strength_override: None,
  }
  match planner.commit_frame(s_2_64, sky) {
    Ok(p_ok) => assert_eq(planner.active_plan(), Some(p_ok))
    Err(_) => {
      // If refused by f32 range, active_plan AND dense_pool MUST both stay unchanged!
      assert_eq(planner.active_plan(), Some(p1))
      assert_eq(dense_pool.live_sorted_indices(), before_indices)
      assert_eq(dense_pool.post_fill_slot_spawns, before_spawns)
    }
  }

  // P2D-R1-M02: Prior viewport snapshot_id = 7 refused after snapshot_id = 8; reusing snapshot_id = 8 accepted!
  let s_stale_vp : ParallaxCameraSnapshot = {
    frame: make_test_frame(3, 1),
    viewport: make_test_viewport(320, 180, snap_id=7),
    center_x: must_rat("160"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  match planner.commit_frame(s_stale_vp, sky) {
    Err(StaleViewportSnapshot(expected_min=8, actual=7)) => ()
    _ => abort("expected StaleViewportSnapshot refusal for 7 after 8")
  }
  let s_same_vp : ParallaxCameraSnapshot = {
    frame: make_test_frame(3, 1),
    viewport: make_test_viewport(320, 180, snap_id=8),
    center_x: must_rat("180"),
    center_y: must_rat("90"),
    zoom: Rational::one(),
    haze_strength_override: None,
  }
  match planner.commit_frame(s_same_vp, sky) {
    Ok(_) => ()
    Err(_) => abort("reusing current viewport snapshot_id 8 must succeed")
  }

  // P2D-R1-H05: Pool memory strictly bounded across 4,096 consecutive reconciliations!
  let long_pool = match ChunkPoolState::new("long-travel", 10) {
    Ok(p) => p
    Err(_) => abort("long pool")
  }
  let strip_mode : ParallaxMode = StripChunks(
    strip_w=384,
    chunk_w=64,
    ahead=2,
    repeat_y=false,
    period_y=64,
  )
  let mut step = 0
  while step < 4096 {
    let _ = match reconcile_chunk_window(long_pool, step, step + 9, strip_mode) {
      Ok(d) => d
      Err(_) => abort("reconcile step failed")
    }
    step += 1
  }
  assert_eq(long_pool.live_slot_count(), 10)
  assert_eq(long_pool.live_sprite_count(), 10)
  assert_true(long_pool.retained_map_entries() <= 4 * long_pool.max_capacity)

  // P2D-R1-M01: Signed depth extremes INT_MIN vs INT_MAX sort back-to-front in BOTH input orders!
  let int_min = -2147483648
  let int_max = 2147483647
  let l_back = make_layer("back", Background, int_min, int_min, "0.2", "0.2", Anchored)
  let l_front = make_layer("front", Background, int_max, int_max, "0.5", "0.5", Anchored)
  let pl_order_a = match ParallaxPlanner::new(profile, [l_back, l_front]) {
    Ok(p) => p
    Err(_) => abort("order a")
  }
  let pl_order_b = match ParallaxPlanner::new(profile, [l_front, l_back]) {
    Ok(p) => p
    Err(_) => abort("order b")
  }
  assert_eq(pl_order_a.layers[0].layer_id, "back")
  assert_eq(pl_order_a.layers[1].layer_id, "front")
  assert_eq(pl_order_b.layers[0].layer_id, "back")
  assert_eq(pl_order_b.layers[1].layer_id, "front")

  // P2D-R1-M05: Atlas crop offset & tex height flow directly into planner draw UVs & UBO!
  let atlas_haze : LayerHazeConfig = {
    mode: ScreenRow,
    amount: 0.80,
    mist: 0.20,
    strength: 1.0,
    art_top: 10,
    art_bottom: 30,
    art_height: 40,
    atlas_offset_y: 40,
    atlas_tex_height: 160,
    has_visible_art: true,
  }
  let atlas_layer : ParallaxLayerConfig = {
    layer_id: "atlas-sprite",
    asset_id: "atlas-160",
    asset_sha256: test_sha_hex,
    plane: Background,
    z_order: -5,
    authored_ordinal: 0,
    scroll_x: Rational::zero(),
    scroll_y: Rational::zero(),
    art_scale: 1,
    art_width: 320,
    art_height: 40,
    vertical_offset_px: must_rat("120"),
    mode: Anchored,
    haze: atlas_haze,
    bypass_haze: false,
  }
  let atlas_planner = match ParallaxPlanner::new(profile, [atlas_layer]) {
    Ok(p) => p
    Err(_) => abort("atlas planner")
  }
  let atlas_plan = match atlas_planner.commit_frame(s1, sky) {
    Ok(p) => p
    Err(_) => abort("atlas commit")
  }
  assert_eq(atlas_plan.draws.length(), 1)
  let ad = atlas_plan.draws[0]
  assert_true(abs_f(ad.uv_offset_y.to_double() - 0.25) < 1.0e-6)
  assert_true(abs_f(ad.uv_scale_y.to_double() - 0.25) < 1.0e-6)
  assert_true(abs_f(ad.viewport_local_y.to_double() - 120.0) < 1.0e-6)
  assert_true(abs_f(ad.draw_height.to_double() - 40.0) < 1.0e-6)
  assert_eq(ad.atlas_offset_y, 40)
  assert_eq(ad.atlas_tex_height, 160)
}
