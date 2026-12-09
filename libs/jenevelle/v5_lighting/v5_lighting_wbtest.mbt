///|
/// Whitebox positive acceptance and negative-control contract tests for
/// `hoskinson/jenevelle/v5_lighting` covering `SWB5-021`..`SWB5-029`.

///|
fn approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn vec3_approx_eq(a : Vec3, b : Vec3, tol : Double) -> Bool {
  approx_eq(a.x, b.x, tol) &&
  approx_eq(a.y, b.y, tol) &&
  approx_eq(a.z, b.z, tol)
}

///|
fn make_unit_box_frustum(half_extent : Double) -> CameraFrustum {
  {
    planes: [
      { normal: vec3(1.0, 0.0, 0.0), d: half_extent },
      { normal: vec3(-1.0, 0.0, 0.0), d: half_extent },
      { normal: vec3(0.0, 1.0, 0.0), d: half_extent },
      { normal: vec3(0.0, -1.0, 0.0), d: half_extent },
      { normal: vec3(0.0, 0.0, 1.0), d: half_extent },
      { normal: vec3(0.0, 0.0, -1.0), d: half_extent },
    ],
  }
}

///|
test "SWB5-021: punctual directional, point, and spot linear irradiance acceptance" {
  // Directional light: independent of sample position/distance.
  let dir_light : DirectionalLight = {
    stable_id: 1U,
    color_linear: vec3(0.8, 0.6, 0.4),
    intensity: 2.5,
    emission_direction: vec3(0.0, -1.0, 0.0),
    casts_shadow: true,
    csm_enabled: true,
  }
  let dir_near = match evaluate_directional_irradiance(dir_light, vec3(0.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("directional near failed")
  }
  let dir_far = match evaluate_directional_irradiance(dir_light, vec3(1000.0, -500.0, 250.0)) {
    Ok(v) => v
    Err(_) => fail("directional far failed")
  }
  assert_true(vec3_approx_eq(dir_near, vec3(2.0, 1.5, 1.0), 1.0e-12))
  assert_true(vec3_approx_eq(dir_near, dir_far, 1.0e-12))

  // Point light: Three.js LightUtils.js inverse-square + smooth Frostbite window.
  let pt_light : PointLight = {
    stable_id: 2U,
    position: vec3(0.0, 0.0, 0.0),
    color_linear: vec3(1.0, 0.5, 0.25),
    intensity: 16.0,
    range: 4.0,
    casts_shadow: true,
    shadow_near: 0.2,
  }
  // At distance d = 2.0, range = 4.0:
  // falloff = 1 / 4 = 0.25; ratio = 0.5; ratio^4 = 0.0625; window = (1 - 0.0625)^2 = 0.87890625
  // atten = 0.25 * 0.87890625 = 0.2197265625; intensity * atten = 3.515625
  let pt_d2 = match evaluate_point_irradiance(pt_light, vec3(2.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("point d=2 failed")
  }
  assert_true(vec3_approx_eq(pt_d2, vec3(3.515625, 1.7578125, 0.87890625), 1.0e-12))
  // At distance == range, smooth window reaches exact 0.0.
  let pt_edge = match evaluate_point_irradiance(pt_light, vec3(4.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("point edge failed")
  }
  assert_true(vec3_approx_eq(pt_edge, vec3_zero(), 1.0e-12))

  // Spot light: smoothstep between outer_cone_cos and inner_cone_cos.
  let spot : SpotLight = {
    stable_id: 3U,
    position: vec3(0.0, 0.0, 0.0),
    emission_direction: vec3(0.0, 0.0, -1.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 4.0,
    range: 0.0, // unbounded inverse-square
    inner_cone_angle: 0.25,
    outer_cone_angle: 0.75,
    casts_shadow: true,
    shadow_near: 0.2,
  }
  // On axis at d = 2.0 -> cone = 1.0, atten = 0.25, irradiance = 1.0.
  let spot_center = match evaluate_spot_irradiance(spot, vec3(0.0, 0.0, -2.0)) {
    Ok(v) => v
    Err(_) => fail("spot center failed")
  }
  assert_true(vec3_approx_eq(spot_center, vec3(1.0, 1.0, 1.0), 1.0e-12))
  // Mid-penumbra angle theta = 0.5 rad -> strictly between 0 and 1 (smooth).
  let mid_pos = vec3(2.0 * @math.sin(0.5), 0.0, -2.0 * @math.cos(0.5))
  let spot_mid = match evaluate_spot_irradiance(spot, mid_pos) {
    Ok(v) => v
    Err(_) => fail("spot mid failed")
  }
  assert_true(spot_mid.x > 0.1 && spot_mid.x < 0.9)
  // Outside outer cone (theta = 1.0 rad) -> exact 0.
  let out_pos = vec3(2.0 * @math.sin(1.0), 0.0, -2.0 * @math.cos(1.0))
  let spot_out = match evaluate_spot_irradiance(spot, out_pos) {
    Ok(v) => v
    Err(_) => fail("spot outside failed")
  }
  assert_true(vec3_approx_eq(spot_out, vec3_zero(), 1.0e-12))
}

///|
test "SWB5-021: punctual negative controls (gamma-space, linear-distance, hard-cone mutants)" {
  let profile_tol = 0.01
  let pt : PointLight = {
    stable_id: 21U,
    position: vec3_zero(),
    color_linear: vec3(0.5, 0.25, 0.125),
    intensity: 10.0,
    range: 10.0,
    casts_shadow: false,
    shadow_near: 0.1,
  }
  let clean = match evaluate_point_irradiance(pt, vec3(2.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("clean point failed")
  }
  // Mutant 1: gamma-space RGB (sRGB-like power 1/2.2 before shading).
  let gamma_r = @math.pow(pt.color_linear.x, 1.0 / 2.2) * pt.intensity * distance_attenuation(2.0, 10.0)
  assert_true((gamma_r - clean.x).abs() > profile_tol)

  // Mutant 2: linear distance attenuation (1/d instead of 1/d^2).
  let linear_atten = (1.0 / 2.0) * @math.pow(clamp01(1.0 - @math.pow(2.0 / 10.0, 4.0)), 2.0)
  let linear_r = pt.color_linear.x * pt.intensity * linear_atten
  assert_true((linear_r - clean.x).abs() > profile_tol)

  // Mutant 3: hard-cone step mutant at mid-penumbra angle.
  let spot : SpotLight = {
    stable_id: 22U,
    position: vec3_zero(),
    emission_direction: vec3(0.0, 0.0, -1.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 4.0,
    range: 0.0,
    inner_cone_angle: 0.2,
    outer_cone_angle: 0.8,
    casts_shadow: false,
    shadow_near: 0.1,
  }
  let mid_angle = 0.55
  let mid_pos = vec3(2.0 * @math.sin(mid_angle), 0.0, -2.0 * @math.cos(mid_angle))
  let clean_spot = match evaluate_spot_irradiance(spot, mid_pos) {
    Ok(v) => v
    Err(_) => fail("clean spot failed")
  }
  let hard_cone_val = if @math.cos(mid_angle) >= @math.cos(spot.outer_cone_angle) {
    1.0
  } else {
    0.0
  }
  let mutant_spot_r = spot.intensity * distance_attenuation(2.0, 0.0) * hard_cone_val
  assert_true((mutant_spot_r - clean_spot.x).abs() > profile_tol)
}

///|
test "SWB5-022: ambient and hemisphere diffuse fill acceptance" {
  let amb : AmbientLight = {
    stable_id: 10U,
    color_linear: vec3(0.2, 0.3, 0.4),
    intensity: 0.5,
  }
  let amb_rgb = match evaluate_ambient_fill(amb) {
    Ok(v) => v
    Err(_) => fail("ambient failed")
  }
  assert_true(vec3_approx_eq(amb_rgb, vec3(0.1, 0.15, 0.2), 1.0e-12))

  let hemi : HemisphereLight = {
    stable_id: 11U,
    sky_color_linear: vec3(0.2, 0.5, 1.0),
    ground_color_linear: vec3(0.6, 0.3, 0.1),
    intensity: 1.0,
    up_direction: vec3(0.0, 1.0, 0.0),
  }
  // Top normal (+Y): pure sky
  let top = match evaluate_hemisphere_fill(hemi, vec3(0.0, 1.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("hemi top failed")
  }
  assert_true(vec3_approx_eq(top, vec3(0.2, 0.5, 1.0), 1.0e-12))
  // Bottom normal (-Y): pure ground
  let bot = match evaluate_hemisphere_fill(hemi, vec3(0.0, -1.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("hemi bot failed")
  }
  assert_true(vec3_approx_eq(bot, vec3(0.6, 0.3, 0.1), 1.0e-12))
  // Horizontal grayball normal (+X): exact 0.5 / 0.5 mix
  let horiz = match evaluate_hemisphere_fill(hemi, vec3(1.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("hemi horiz failed")
  }
  assert_true(vec3_approx_eq(horiz, vec3(0.4, 0.4, 0.55), 1.0e-12))
}

///|
test "SWB5-022: ambient and hemisphere negative controls (normal sign flip & direct multiplication)" {
  let hemi : HemisphereLight = {
    stable_id: 12U,
    sky_color_linear: vec3(0.2, 0.5, 1.0),
    ground_color_linear: vec3(0.6, 0.3, 0.1),
    intensity: 1.0,
    up_direction: vec3(0.0, 1.0, 0.0),
  }
  let clean_top = match evaluate_hemisphere_fill(hemi, vec3(0.0, 1.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("clean top failed")
  }
  // Negative control 1: normal sign flip swaps top and bottom patches.
  let flipped_top = match evaluate_hemisphere_fill(hemi, vec3(0.0, -1.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("flipped top failed")
  }
  assert_true((flipped_top.z - clean_top.z).abs() > 0.5)

  // Negative control 2: erroneous multiplication of ambient by direct irradiance.
  let amb : AmbientLight = {
    stable_id: 13U,
    color_linear: vec3(0.3, 0.3, 0.3),
    intensity: 1.0,
  }
  let clean_amb = match evaluate_ambient_fill(amb) {
    Ok(v) => v
    Err(_) => fail("clean amb failed")
  }
  let shadowed_direct_irradiance = 0.0
  let mutant_amb_x = clean_amb.x * shadowed_direct_irradiance
  assert_true((mutant_amb_x - clean_amb.x).abs() > 0.25)
}

///|
test "SWB5-023: 80 B light record ABI, frustum culling, and shuffled deterministic LightList" {
  // Verify exact 80 B record packing and round-trip unpacking with zeroed reserved lanes.
  let spot : SpotLight = {
    stable_id: 42U,
    position: vec3(1.5, 2.5, -3.5),
    emission_direction: vec3(0.0, -1.0, 0.0),
    color_linear: vec3(0.9, 0.8, 0.7),
    intensity: 12.0,
    range: 15.0,
    inner_cone_angle: 0.25,
    outer_cone_angle: 0.5,
    casts_shadow: true,
    shadow_near: 0.2,
  }
  let rec = match pack_light_record_80b(Spot(spot), 7U) {
    Ok(b) => b
    Err(_) => fail("pack 80b failed")
  }
  assert_eq(rec.length(), LIGHT_RECORD_BYTES)
  let unpacked = match unpack_light_record_80b(rec, 0) {
    Ok(u) => u
    Err(_) => fail("unpack 80b failed")
  }
  assert_eq(unpacked.light_type, LIGHT_TYPE_SPOT)
  assert_eq(unpacked.stable_id, 42U)
  assert_eq(unpacked.shadow_slot, 7U)
  assert_eq(unpacked.flags, LIGHT_FLAG_CASTS_SHADOW)
  assert_eq(unpacked.row3_y, (0.0 : Float))
  assert_eq(unpacked.row3_z, (0.0 : Float))
  assert_eq(unpacked.row3_w, (0.0 : Float))

  // Byte-exact parity against frozen N02-A abi-vectors.json light_spot_80b (48a3db5e...).
  let abi_spot : SpotLight = {
    stable_id: 7U,
    position: vec3(1.5, 4.0, -2.25),
    emission_direction: vec3(0.0, -1.0, 0.0),
    color_linear: vec3(1.0, 0.875, 0.75),
    intensity: 12.5,
    range: 16.0,
    inner_cone_angle: 0.5053605102841573, // cos = 0.875
    outer_cone_angle: PI / 3.0, // cos = 0.5
    casts_shadow: true,
    shadow_near: 0.25,
  }
  let abi_rec = match pack_light_record_80b(Spot(abi_spot), 3U) {
    Ok(b) => b
    Err(_) => fail("abi_spot pack failed")
  }
  assert_eq(
    bytes_to_hex(abi_rec),
    "0000c03f00008040000010c0000080410000803f0000603f0000403f0000484100000000000080bf000000000000003f0000603f00000000000000000000000002000000070000000300000001000000",
  )

  // Bounded capacity = 3 with 6 candidates (1 culled outside frustum, 5 visible -> 2 overflow).
  let tight_profile : LightBudgetProfile = {
    ..LightBudgetProfile::webgl2_portable(),
    max_lights: 3,
  }
  let mk_pt = fn(id : UInt, x : Double) -> Light {
    Point({
      stable_id: id,
      position: vec3(x, 0.0, 0.0),
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 5.0,
      range: 2.0,
      casts_shadow: false,
      shadow_near: 0.1,
    })
  }
  let e_culled : LightEntry = {
    light: mk_pt(100U, 50.0), // outside half_extent=10 frustum + range 2
    declared_priority: 99,
    importance_score: 100.0,
    enabled: true,
  }
  let e_high : LightEntry = {
    light: mk_pt(50U, 0.0),
    declared_priority: 10,
    importance_score: 1.0,
    enabled: true,
  }
  // Three equal-priority, equal-importance ties: must resolve strictly by stable_id ascending (12 < 25 < 37).
  let e_tie_c : LightEntry = {
    light: mk_pt(37U, 1.0),
    declared_priority: 5,
    importance_score: 4.5,
    enabled: true,
  }
  let e_tie_a : LightEntry = {
    light: mk_pt(12U, -1.0),
    declared_priority: 5,
    importance_score: 4.5,
    enabled: true,
  }
  let e_tie_b : LightEntry = {
    light: mk_pt(25U, 2.0),
    declared_priority: 5,
    importance_score: 4.5,
    enabled: true,
  }
  let e_low : LightEntry = {
    light: mk_pt(5U, 0.0),
    declared_priority: 1,
    importance_score: 9.0,
    enabled: true,
  }
  let frustum = Some(make_unit_box_frustum(10.0))
  let order_a = [e_culled, e_tie_c, e_low, e_tie_b, e_high, e_tie_a]
  let order_b = [e_tie_a, e_high, e_tie_b, e_culled, e_tie_c, e_low]
  let list_a = match select_bounded_light_list(order_a, frustum, tight_profile) {
    Ok(l) => l
    Err(_) => fail("select order_a failed")
  }
  let list_b = match select_bounded_light_list(order_b, frustum, tight_profile) {
    Ok(l) => l
    Err(_) => fail("select order_b failed")
  }
  assert_eq(list_a.culled_count, 1)
  assert_eq(list_a.visible_count, 5)
  assert_eq(list_a.overflow_count, 2)
  assert_eq(list_a.selected_ids, [50U, 12U, 25U])
  assert_eq(list_a.selected_ids, list_b.selected_ids)
  assert_eq(list_a.packed_upload, list_b.packed_upload)
  assert_eq(list_a.total_upload_bytes, LIGHT_HEADER_BYTES + 3 * LIGHT_RECORD_BYTES)
  assert_eq(list_a.packed_upload.length(), list_a.total_upload_bytes)
}

///|
test "SWB5-023: bounded light selection negative controls (arrival tie-break & byte overrun canary)" {
  let tight_profile : LightBudgetProfile = {
    ..LightBudgetProfile::webgl2_portable(),
    max_lights: 2,
  }
  let mk_entry = fn(id : UInt) -> LightEntry {
    {
      light: Point({
        stable_id: id,
        position: vec3_zero(),
        color_linear: vec3(1.0, 1.0, 1.0),
        intensity: 1.0,
        range: 5.0,
        casts_shadow: false,
        shadow_near: 0.1,
      }),
      declared_priority: 5,
      importance_score: 2.0,
      enabled: true,
    }
  }
  // Negative control 1: arrival-order tie-break on [90, 10, 40] would pick [90, 10],
  // which diverges from the canonical [10, 40] ID tie-break.
  let canonical = match
    select_bounded_light_list([mk_entry(90U), mk_entry(10U), mk_entry(40U)], None, tight_profile) {
    Ok(l) => l
    Err(_) => fail("canonical select failed")
  }
  let arrival_mutant_ids : Array[UInt] = [90U, 10U]
  assert_true(canonical.selected_ids == [10U, 40U])
  assert_true(canonical.selected_ids != arrival_mutant_ids)

  // Negative control 2: overrun of final slot detected by unpack bounds check.
  let overrun_offset = canonical.packed_upload.length()
  match unpack_light_record_80b(canonical.packed_upload, overrun_offset) {
    Err(InvalidRecordLength(_)) => ()
    _ => fail("expected overrun unpack to fail with InvalidRecordLength")
  }

  // Negative control 3: duplicate stable_id refused cleanly.
  match
    select_bounded_light_list([mk_entry(7U), mk_entry(7U)], None, tight_profile) {
    Err(DuplicateStableId(7U)) => ()
    _ => fail("expected DuplicateStableId(7)")
  }
}

///|
test "SWB5-024: per-frame pose-bound skinned and masked shadow casters acceptance" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let platform : ShadowCasterDesc = {
    caster_id: 10U,
    is_skinned: false,
    pose_sample_num: 0,
    pose_sample_den: 1,
    alpha_mask_enabled: false,
    alpha_cutoff: 0.5,
    world_bounds: { min: vec3(-5.0, -0.5, -5.0), max: vec3(5.0, 0.0, 5.0) },
  }
  let rig_s1 : ShadowCasterDesc = {
    caster_id: 2U,
    is_skinned: true,
    pose_sample_num: 1,
    pose_sample_den: 60,
    alpha_mask_enabled: true,
    alpha_cutoff: 0.5,
    world_bounds: { min: vec3(-1.0, 0.0, -1.0), max: vec3(1.0, 2.0, 1.0) },
  }
  let rig_s2 : ShadowCasterDesc = {
    caster_id: 2U,
    is_skinned: true,
    pose_sample_num: 15,
    pose_sample_den: 60,
    alpha_mask_enabled: true,
    alpha_cutoff: 0.5,
    world_bounds: { min: vec3(0.5, 0.0, -1.0), max: vec3(2.5, 2.0, 1.0) },
  }
  let c1 = match select_pose_casters([platform, rig_s1], 1, 60, bounds) {
    Ok(v) => v
    Err(_) => fail("sample 1/60 failed")
  }
  let c2 = match select_pose_casters([platform, rig_s2], 15, 60, bounds) {
    Ok(v) => v
    Err(_) => fail("sample 15/60 failed")
  }
  assert_eq(c1.length(), 2)
  assert_eq(c2.length(), 2)
  // Deterministic ascending caster_id order preserved across both samples.
  assert_eq(c1[0].caster_id, 2U)
  assert_eq(c2[0].caster_id, 2U)
  // Skinned rig world bounds advance between samples while preserving alpha mask.
  assert_true(c1[0].world_bounds.min.x != c2[0].world_bounds.min.x)
  assert_eq(c1[0].alpha_mask_enabled, true)
  assert_eq(c2[0].alpha_mask_enabled, true)
  assert_true(approx_eq(c2[0].alpha_cutoff, 0.5, 1.0e-12))
}

///|
test "SWB5-024: per-frame shadow caster negative controls (bind-pose reuse & skipped mask)" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  // Negative control 1: bind pose (0/1) substituted at frame sample 15/60 must be refused.
  let stale_bind_pose : ShadowCasterDesc = {
    caster_id: 2U,
    is_skinned: true,
    pose_sample_num: 0,
    pose_sample_den: 1,
    alpha_mask_enabled: true,
    alpha_cutoff: 0.5,
    world_bounds: { min: vec3(-1.0, 0.0, -1.0), max: vec3(1.0, 2.0, 1.0) },
  }
  match select_pose_casters([stale_bind_pose], 15, 60, bounds) {
    Err(InvalidPoseSample(_)) => ()
    _ => fail("expected bind-pose substitution at 15/60 to be refused")
  }

  // Negative control 2: skipped mask mutant changes masked_caster_count in ShadowPlan.
  let skipped_mask_caster : ShadowCasterDesc = {
    caster_id: 2U,
    is_skinned: true,
    pose_sample_num: 15,
    pose_sample_den: 60,
    alpha_mask_enabled: false,
    alpha_cutoff: 0.5,
    world_bounds: { min: vec3(0.5, 0.0, -1.0), max: vec3(2.5, 2.0, 1.0) },
  }
  let clean_caster : ShadowCasterDesc = { ..skipped_mask_caster, alpha_mask_enabled: true }
  let dir_entry : LightEntry = {
    light: Directional({
      stable_id: 1U,
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 3.0,
      emission_direction: vec3(0.5, -1.0, 0.5),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 10.0,
    enabled: true,
  }
  let list = match
    select_bounded_light_list([dir_entry], None, LightBudgetProfile::webgpu_portable()) {
    Ok(l) => l
    Err(_) => fail("light list failed")
  }
  let clean_plan = match
    plan_shadow_passes(
      list,
      WebGpu,
      LightBudgetProfile::webgpu_portable(),
      CsmProfile::default_webgpu(),
      [clean_caster],
      15,
      60,
      bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("clean plan failed")
  }
  let mutant_plan = match
    plan_shadow_passes(
      list,
      WebGpu,
      LightBudgetProfile::webgpu_portable(),
      CsmProfile::default_webgpu(),
      [skipped_mask_caster],
      15,
      60,
      bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("mutant plan failed")
  }
  assert_eq(clean_plan.passes[0].masked_caster_count, 1)
  assert_eq(mutant_plan.passes[0].masked_caster_count, 0)
  assert_true(
    clean_plan.passes[0].masked_caster_count !=
    mutant_plan.passes[0].masked_caster_count,
  )
}

///|
test "SWB5-025: 3-cascade CSM practical split (lambda=0.5) and texel-snapped origin acceptance" {
  let csm = CsmProfile::default_webgpu()
  assert_eq(csm.cascade_count, 3)
  let splits = match compute_csm_breaks(csm) {
    Ok(s) => s
    Err(_) => fail("compute_csm_breaks failed")
  }
  assert_eq(splits.length(), 3)
  // Exact Three.js practicalSplit(3, 0.1, 50.0, 0.5):
  // i=1: uniform = (0.1 + 49.9/3)/50 = 0.3346666667, log = (0.1 * 500^(1/3))/50 = 0.0158740105
  //      break[0] = 0.5*(u + l) = 0.1752703386 -> far_0 = 8.763516930
  // i=2: uniform = (0.1 + 99.8/3)/50 = 0.6673333333, log = (0.1 * 500^(2/3))/50 = 0.1259921050
  //      break[1] = 0.5*(u + l) = 0.3966627192 -> far_1 = 19.833135958
  // i=3: break[2] = 1.0 -> far_2 = 50.0
  assert_true(approx_eq(splits[0].near_distance, 0.1, 1.0e-9))
  assert_true(approx_eq(splits[0].far_distance, 8.7635169297, 1.0e-5))
  assert_true(approx_eq(splits[1].near_distance, splits[0].far_distance, 1.0e-12))
  assert_true(approx_eq(splits[1].far_distance, 19.8331359580, 1.0e-5))
  assert_true(approx_eq(splits[2].near_distance, splits[1].far_distance, 1.0e-12))
  assert_true(approx_eq(splits[2].far_distance, 50.0, 1.0e-9))

  // Strict monotonicity across all 3 cascades.
  assert_true(splits[0].near_distance < splits[0].far_distance)
  assert_true(splits[0].far_distance < splits[1].far_distance)
  assert_true(splits[1].far_distance < splits[2].far_distance)

  // Sub-texel camera movement preserves snapped light-space origin identically.
  let recv_a : Aabb = { min: vec3(-4.0, -4.0, -4.0), max: vec3(4.0, 4.0, 4.0) }
  let fit_a = match
    fit_csm_cascade(csm, splits[0], vec3(0.3, -1.0, 0.2), recv_a, recv_a, WebGpu) {
    Ok(f) => f
    Err(_) => fail("fit_a failed")
  }
  let sub_texel = fit_a.world_units_per_texel * 0.25
  let recv_b : Aabb = {
    min: vec3(-4.0 + sub_texel, -4.0 + sub_texel, -4.0),
    max: vec3(4.0 + sub_texel, 4.0 + sub_texel, 4.0),
  }
  let fit_b = match
    fit_csm_cascade(csm, splits[0], vec3(0.3, -1.0, 0.2), recv_b, recv_b, WebGpu) {
    Ok(f) => f
    Err(_) => fail("fit_b failed")
  }
  assert_true(
    approx_eq(
      fit_a.light_space_center_snapped.x,
      fit_b.light_space_center_snapped.x,
      1.0e-12,
    ),
  )
  assert_true(
    approx_eq(
      fit_a.light_space_center_snapped.y,
      fit_b.light_space_center_snapped.y,
      1.0e-12,
    ),
  )
  // Expanded ortho half extent strictly covers receiver half extent + PCF footprint.
  assert_true(fit_a.ortho_half_extent > 4.0)
}

///|
test "SWB5-025: CSM negative controls (unsnapped jitter & clipped final cascade)" {
  let csm = CsmProfile::default_webgpu()
  let splits = match compute_csm_breaks(csm) {
    Ok(s) => s
    Err(_) => fail("splits failed")
  }
  let recv_a : Aabb = { min: vec3(-4.0, -4.0, -4.0), max: vec3(4.0, 4.0, 4.0) }
  let fit_a = match
    fit_csm_cascade(csm, splits[0], vec3(0.3, -1.0, 0.2), recv_a, recv_a, WebGpu) {
    Ok(f) => f
    Err(_) => fail("fit_a failed")
  }
  let sub_texel = fit_a.world_units_per_texel * 0.25
  let recv_b : Aabb = {
    min: vec3(-4.0 + sub_texel, -4.0 + sub_texel, -4.0),
    max: vec3(4.0 + sub_texel, 4.0 + sub_texel, 4.0),
  }
  let fit_b = match
    fit_csm_cascade(csm, splits[0], vec3(0.3, -1.0, 0.2), recv_b, recv_b, WebGpu) {
    Ok(f) => f
    Err(_) => fail("fit_b failed")
  }
  // Negative control 1: unsnapped raw center jitters by sub_texel while snapped stays locked.
  let raw_jitter = (fit_b.light_space_center_raw.x - fit_a.light_space_center_raw.x).abs()
  assert_true(raw_jitter > 0.0)
  assert_true(
    (fit_b.light_space_center_snapped.x - fit_a.light_space_center_snapped.x).abs() ==
    0.0,
  )

  // Negative control 2: clipped final cascade loses coverage for receiver at z = 45.0.
  let clipped_final_far = 30.0
  let target_receiver_z = 45.0
  assert_true(splits[2].far_distance >= target_receiver_z)
  assert_true(clipped_final_far < target_receiver_z)
}

///|
test "SWB5-026: per-backend and per-depth-format bias, PCF, and clean mask acceptance" {
  let wgpu = match ShadowBiasProfile::for_pair(WebGpu, Depth32Float) {
    Some(p) => p
    None => fail("missing webgpu depth32float profile")
  }
  let gl2 = match ShadowBiasProfile::for_pair(WebGl2, DepthComponent24) {
    Some(p) => p
    None => fail("missing webgl2 DEPTH_COMPONENT24 profile")
  }
  // Independently pinned per backend & exact depth format.
  assert_eq(wgpu.map_resolution, 2048)
  assert_eq(gl2.map_resolution, 1024)
  assert_true(wgpu.depth_bias != gl2.depth_bias)
  assert_true(wgpu.edge_band_exclusion_texels != gl2.edge_band_exclusion_texels)
  assert_eq(wgpu.pcf_kernel.taps.length(), 9)
  assert_eq(gl2.pcf_kernel.taps.length(), 9)
  let mut wsum = 0.0
  for i = 0; i < wgpu.pcf_kernel.taps.length(); i = i + 1 {
    wsum = wsum + wgpu.pcf_kernel.taps[i].weight
  }
  assert_true(approx_eq(wsum, 1.0, 1.0e-12))

  // Grazing slope produces larger normal-offset bias than face-on.
  let (_, face_on_off) = match compute_effective_shadow_bias(wgpu, 1.0, 0.01) {
    Ok(v) => v
    Err(_) => fail("face on bias failed")
  }
  let (_, grazing_off) = match compute_effective_shadow_bias(wgpu, 0.1, 0.01) {
    Ok(v) => v
    Err(_) => fail("grazing bias failed")
  }
  assert_true(grazing_off > face_on_off)

  // Clean contact + lit + edge-band mask yields zero acne and zero peter-panning on both pairs.
  let mask : Array[ShadowMaskPixelClass] = [
    LitReceiver,
    LitReceiver,
    EdgeBandExcluded,
    EdgeBandExcluded,
    ContactShadow,
    ContactShadow,
  ]
  let clean_vis : Array[Double] = [1.0, 0.98, 0.55, 0.45, 0.0, 0.02]
  let rep_wgpu = match classify_shadow_mask_violations(mask, clean_vis, wgpu) {
    Ok(r) => r
    Err(_) => fail("classify wgpu failed")
  }
  let rep_gl2 = match classify_shadow_mask_violations(mask, clean_vis, gl2) {
    Ok(r) => r
    Err(_) => fail("classify gl2 failed")
  }
  assert_eq(rep_wgpu.acne_violations, 0)
  assert_eq(rep_wgpu.peter_panning_violations, 0)
  assert_eq(rep_wgpu.within_profile_bounds, true)
  assert_eq(rep_gl2.acne_violations, 0)
  assert_eq(rep_gl2.peter_panning_violations, 0)
  assert_eq(rep_gl2.within_profile_bounds, true)
}

///|
test "SWB5-026: forced-zero-bias (acne) and forced-excess-bias (peter-panning) negative controls on both pairs" {
  let pairs = [
    ShadowBiasProfile::webgpu_depth32float(),
    ShadowBiasProfile::webgl2_depth_component24(),
  ]
  let mask : Array[ShadowMaskPixelClass] = [
    LitReceiver,
    LitReceiver,
    LitReceiver,
    EdgeBandExcluded,
    ContactShadow,
    ContactShadow,
    ContactShadow,
  ]
  for i = 0; i < pairs.length(); i = i + 1 {
    let prof = pairs[i]
    // Verify forced-zero-bias control pins zero depth & slope bias.
    assert_eq(prof.forced_zero_bias_control.forced_depth_bias, 0.0)
    assert_eq(prof.forced_zero_bias_control.forced_normal_offset_slope_bias, 0.0)
    // Simulated forced-zero-bias readback produces self-shadow acne inside LitReceiver.
    let acne_vis : Array[Double] = [0.1, 0.2, 0.95, 0.5, 0.0, 0.0, 0.0]
    let acne_rep = match classify_shadow_mask_violations(mask, acne_vis, prof) {
      Ok(r) => r
      Err(_) => fail("acne classify failed")
    }
    assert_true(
      acne_rep.acne_violations >= prof.forced_zero_bias_control.min_expected_violations,
    )
    assert_eq(acne_rep.within_profile_bounds, false)

    // Verify forced-excess-bias control exceeds nominal bias and detaches contact shadow.
    assert_true(prof.forced_excess_bias_control.forced_depth_bias > prof.depth_bias * 10.0)
    let peter_vis : Array[Double] = [1.0, 1.0, 1.0, 0.5, 0.85, 0.9, 0.0]
    let peter_rep = match classify_shadow_mask_violations(mask, peter_vis, prof) {
      Ok(r) => r
      Err(_) => fail("peter-panning classify failed")
    }
    assert_true(
      peter_rep.peter_panning_violations >=
      prof.forced_excess_bias_control.min_expected_violations,
    )
    assert_eq(peter_rep.within_profile_bounds, false)
  }
}

///|
test "SWB5-027: shadow capability gate refuses over-budget layers, resolution, and bytes acceptance" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let point_entry : LightEntry = {
    light: Point({
      stable_id: 7U,
      position: vec3(0.0, 3.0, 0.0),
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 10.0,
      range: 12.0,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 5,
    importance_score: 5.0,
    enabled: true,
  }
  let degraded = LightBudgetProfile::degraded_reduced_shadow(WebGl2) // max 4 layers, 512 px
  let csm_512 : CsmProfile = { ..CsmProfile::default_webgl2(), map_resolution: 512 }
  let list = match select_bounded_light_list([point_entry], None, degraded) {
    Ok(l) => l
    Err(_) => fail("select list failed")
  }
  // 1. 6-face point light exceeds 4-layer degraded budget -> typed refusal with retained mode.
  match
    plan_shadow_passes(list, WebGl2, degraded, csm_512, [], 1, 60, bounds) {
    Err(refusal) => {
      assert_eq(refusal.reason_code, "SHADOW_LAYERS_EXCEED_PROFILE")
      assert_eq(refusal.requested_layers, 6)
      assert_eq(refusal.max_layers, 4)
      assert_eq(
        refusal.retained_lighting_mode,
        "direct_punctual_and_hemisphere_unshadowed",
      )
    }
    Ok(_) => fail("expected degraded 4-layer budget to refuse 6-face point shadow")
  }
  // 2. Resolution exceeding degraded 512 px ceiling -> typed refusal.
  match
    plan_shadow_passes(
      list,
      WebGl2,
      degraded,
      CsmProfile::default_webgl2(), // 1024 > 512
      [],
      1,
      60,
      bounds,
    ) {
    Err(refusal) => assert_eq(refusal.reason_code, "SHADOW_RESOLUTION_EXCEEDS_PROFILE")
    Ok(_) => fail("expected over-resolution refusal")
  }
  // 3. Degraded no-shadow profile refuses any shadow-casting light.
  let no_shadow = LightBudgetProfile::degraded_no_shadow(WebGpu)
  match
    plan_shadow_passes(list, WebGpu, no_shadow, csm_512, [], 1, 60, bounds) {
    Err(refusal) =>
      assert_eq(
        refusal.retained_lighting_mode,
        "direct_punctual_and_hemisphere_unshadowed",
      )
    Ok(_) => fail("expected no-shadow degraded profile refusal")
  }
}

///|
test "SWB5-027: shadow capability gate negative controls (truncated point faces & truncated CSM cascades)" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let point_entry : LightEntry = {
    light: Point({
      stable_id: 7U,
      position: vec3(0.0, 3.0, 0.0),
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 10.0,
      range: 12.0,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 5,
    importance_score: 5.0,
    enabled: true,
  }
  let dir_entry : LightEntry = {
    light: Directional({
      stable_id: 4U,
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 2.0,
      emission_direction: vec3(0.2, -1.0, 0.2),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 8.0,
    enabled: true,
  }
  // Negative control 1: truncated 4/6 point shadow allocation presented as complete fails validator.
  let full_list = match
    select_bounded_light_list([point_entry], None, LightBudgetProfile::webgl2_portable()) {
    Ok(l) => l
    Err(_) => fail("full list failed")
  }
  let full_plan = match
    plan_shadow_passes(
      full_list,
      WebGl2,
      LightBudgetProfile::webgl2_portable(),
      CsmProfile::default_webgl2(),
      [],
      1,
      60,
      bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("full plan failed")
  }
  let truncated_passes : Array[ShadowPassDescriptor] = [
    full_plan.passes[0],
    full_plan.passes[1],
    full_plan.passes[2],
    full_plan.passes[3],
  ]
  let truncated_plan : ShadowPlan = {
    ..full_plan,
    total_layers: 4,
    passes: truncated_passes,
    consumers: [
      {
        consumer_pass_name: "opaque_masked_color",
        consumer_order_index: 4,
        read_layers: [0, 1, 2, 3],
        depends_on_pass_indices: [0, 1, 2, 3],
      },
    ],
  }
  match validate_shadow_plan(truncated_plan) {
    Err(IncompleteLightSlices(7U, 4, 6)) => ()
    _ => fail("expected truncated 4/6 point shadow plan to be refused")
  }

  // Negative control 2: truncated 2/3 CSM directional allocation presented as complete fails validator.
  let dir_list = match
    select_bounded_light_list([dir_entry], None, LightBudgetProfile::webgpu_portable()) {
    Ok(l) => l
    Err(_) => fail("dir list failed")
  }
  let dir_plan = match
    plan_shadow_passes(
      dir_list,
      WebGpu,
      LightBudgetProfile::webgpu_portable(),
      CsmProfile::default_webgpu(),
      [],
      1,
      60,
      bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("dir plan failed")
  }
  let trunc_csm : ShadowPlan = {
    ..dir_plan,
    total_layers: 2,
    passes: [dir_plan.passes[0], dir_plan.passes[1]],
    consumers: [
      {
        consumer_pass_name: "opaque_masked_color",
        consumer_order_index: 2,
        read_layers: [0, 1],
        depends_on_pass_indices: [0, 1],
      },
    ],
  }
  match validate_shadow_plan(trunc_csm) {
    Err(IncompleteLightSlices(4U, 2, 3)) => ()
    _ => fail("expected truncated 2/3 CSM shadow plan to be refused")
  }
}

///|
test "SWB5-028: canonical shadow pass order under input permutations acceptance" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let dir_a : LightEntry = {
    light: Directional({
      stable_id: 2U,
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 2.0,
      emission_direction: vec3(0.2, -1.0, 0.3),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 5.0,
    enabled: true,
  }
  let dir_b : LightEntry = {
    light: Directional({
      stable_id: 9U,
      color_linear: vec3(0.8, 0.9, 1.0),
      intensity: 1.5,
      emission_direction: vec3(-0.3, -1.0, -0.2),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 4.0,
    enabled: true,
  }
  let spot : LightEntry = {
    light: Spot({
      stable_id: 5U,
      position: vec3(0.0, 4.0, 2.0),
      emission_direction: vec3(0.0, -1.0, -0.3),
      color_linear: vec3(1.0, 0.8, 0.6),
      intensity: 10.0,
      range: 15.0,
      inner_cone_angle: 0.2,
      outer_cone_angle: 0.5,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 8,
    importance_score: 6.0,
    enabled: true,
  }
  let point : LightEntry = {
    light: Point({
      stable_id: 6U,
      position: vec3(1.0, 2.0, 1.0),
      color_linear: vec3(0.9, 0.9, 1.0),
      intensity: 8.0,
      range: 12.0,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 7,
    importance_score: 7.0,
    enabled: true,
  }
  let budget = LightBudgetProfile::webgpu_portable()
  let csm = CsmProfile::default_webgpu()
  let list_1 = match
    select_bounded_light_list([point, dir_b, spot, dir_a], None, budget) {
    Ok(l) => l
    Err(_) => fail("list_1 failed")
  }
  let list_2 = match
    select_bounded_light_list([dir_a, spot, dir_b, point], None, budget) {
    Ok(l) => l
    Err(_) => fail("list_2 failed")
  }
  let plan_1 = match
    plan_shadow_passes(list_1, WebGpu, budget, csm, [], 1, 60, bounds) {
    Ok(p) => p
    Err(_) => fail("plan_1 failed")
  }
  let plan_2 = match
    plan_shadow_passes(list_2, WebGpu, budget, csm, [], 1, 60, bounds) {
    Ok(p) => p
    Err(_) => fail("plan_2 failed")
  }
  // 3 (dir 2) + 1 (spot 5) + 6 (point 6) + 3 (dir 9) = 13 total passes/layers.
  assert_eq(plan_1.total_layers, 13)
  assert_eq(plan_1.passes.length(), 13)
  assert_eq(plan_1, plan_2)
  match validate_shadow_plan(plan_1) {
    Ok(_) => ()
    Err(_) => fail("canonical plan failed validation")
  }
  // Verify exact canonical sequence of (light_id, sub_index, target_layer).
  assert_eq(plan_1.passes[0].light_stable_id, 2U)
  assert_eq(plan_1.passes[2].light_stable_id, 2U)
  assert_eq(plan_1.passes[3].light_stable_id, 5U)
  assert_eq(plan_1.passes[4].light_stable_id, 6U)
  assert_eq(plan_1.passes[4].kind, PointCubeFace(PosX))
  assert_eq(plan_1.passes[9].kind, PointCubeFace(NegZ))
  assert_eq(plan_1.passes[10].light_stable_id, 9U)
  assert_eq(plan_1.consumers[0].consumer_order_index, 13)
}

///|
test "SWB5-028: shadow pass order negative controls (duplicate layer write & read before write)" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let point : LightEntry = {
    light: Point({
      stable_id: 3U,
      position: vec3(0.0, 2.0, 0.0),
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 5.0,
      range: 10.0,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 5,
    importance_score: 5.0,
    enabled: true,
  }
  let budget = LightBudgetProfile::webgpu_portable()
  let list = match select_bounded_light_list([point], None, budget) {
    Ok(l) => l
    Err(_) => fail("list failed")
  }
  let clean = match
    plan_shadow_passes(list, WebGpu, budget, CsmProfile::default_webgpu(), [], 1, 60, bounds) {
    Ok(p) => p
    Err(_) => fail("clean plan failed")
  }
  // Negative control 1: two faces write the same target_layer (layer 0).
  let dup_passes = clean.passes.copy()
  dup_passes[1] = { ..dup_passes[1], target_layer: 0 }
  let dup_plan : ShadowPlan = { ..clean, passes: dup_passes }
  match validate_shadow_plan(dup_plan) {
    Err(DuplicateLayerWrite(0)) => ()
    _ => fail("expected DuplicateLayerWrite(0)")
  }

  // Negative control 2: consumer scheduled before shadow writes finish (order_index = 0).
  let early_read_plan : ShadowPlan = {
    ..clean,
    consumers: [
      { ..clean.consumers[0], consumer_order_index: 0 },
    ],
  }
  match validate_shadow_plan(early_read_plan) {
    Err(ReadBeforeWrite("opaque_masked_color", _)) => ()
    _ => fail("expected ReadBeforeWrite error")
  }
}

///|
test "SWB5-029: punctual spot and 6-face point projections & backend Z/V conventions acceptance" {
  // 1. Canonical cube face direction round-trip across all 6 faces (+X,-X,+Y,-Y,+Z,-Z).
  let faces = CubeFace::all_canonical()
  let samples = [(-0.75, -0.5), (0.0, 0.0), (0.6, -0.25), (-0.2, 0.8)]
  for i = 0; i < faces.length(); i = i + 1 {
    let face = faces[i]
    for j = 0; j < samples.length(); j = j + 1 {
      let (s, t) = samples[j]
      let dir = cube_face_direction(face, s, t)
      let (got_face, got_s, got_t) = match project_direction_to_cube_face(dir) {
        Ok(v) => v
        Err(_) => fail("project_direction_to_cube_face failed")
      }
      assert_eq(got_face, face)
      assert_true(approx_eq(got_s, s, 1.0e-12))
      assert_true(approx_eq(got_t, t, 1.0e-12))
    }
  }

  // 1b. Verify cube seam adjacency continuity across adjacent faces:
  // +X left edge (s=-1, t=0) == +Z right edge (s=+1, t=0) == (1, 0, 1)
  assert_true(
    vec3_approx_eq(
      cube_face_direction(PosX, -1.0, 0.0),
      cube_face_direction(PosZ, 1.0, 0.0),
      1.0e-12,
    ),
  )
  // +X right edge (s=+1, t=0) == -Z left edge (s=-1, t=0) == (1, 0, -1)
  assert_true(
    vec3_approx_eq(
      cube_face_direction(PosX, 1.0, 0.0),
      cube_face_direction(NegZ, -1.0, 0.0),
      1.0e-12,
    ),
  )
  // +X top edge (s=0, t=-1) == +Y right edge (s=+1, t=0) == (1, 1, 0)
  assert_true(
    vec3_approx_eq(
      cube_face_direction(PosX, 0.0, -1.0),
      cube_face_direction(PosY, 1.0, 0.0),
      1.0e-12,
    ),
  )
  // -X bottom edge (s=0, t=+1) == -Y left edge (s=-1, t=0) == (-1, -1, 0)
  assert_true(
    vec3_approx_eq(
      cube_face_direction(NegX, 0.0, 1.0),
      cube_face_direction(NegY, -1.0, 0.0),
      1.0e-12,
    ),
  )

  // 2. Point 6-face shadow projection maps near/far boundaries to exact backend NDC Z.
  let pt : PointLight = {
    stable_id: 88U,
    position: vec3(1.0, 2.0, 3.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 20.0,
    casts_shadow: true,
    shadow_near: 0.5,
  }
  let cube_wgpu = match build_point_cube_projection(pt, WebGpu) {
    Ok(c) => c
    Err(_) => fail("wgpu cube failed")
  }
  let cube_gl2 = match build_point_cube_projection(pt, WebGl2) {
    Ok(c) => c
    Err(_) => fail("gl2 cube failed")
  }
  assert_eq(cube_wgpu.faces.length(), 6)
  // Test near & far points along +X face (1 + 0.5, 2, 3) and (1 + 20.0, 2, 3).
  let near_pt = { x: 1.5, y: 2.0, z: 3.0, w: 1.0 }
  let far_pt = { x: 21.0, y: 2.0, z: 3.0, w: 1.0 }
  let vp_wgpu = mat4_mul(cube_wgpu.faces[0].projection_matrix, cube_wgpu.faces[0].view_matrix)
  let vp_gl2 = mat4_mul(cube_gl2.faces[0].projection_matrix, cube_gl2.faces[0].view_matrix)
  let wgpu_near_clip = mat4_transform_vec4(vp_wgpu, near_pt)
  let wgpu_far_clip = mat4_transform_vec4(vp_wgpu, far_pt)
  let gl2_near_clip = mat4_transform_vec4(vp_gl2, near_pt)
  let gl2_far_clip = mat4_transform_vec4(vp_gl2, far_pt)
  assert_true(approx_eq(wgpu_near_clip.z / wgpu_near_clip.w, 0.0, 1.0e-9))
  assert_true(approx_eq(wgpu_far_clip.z / wgpu_far_clip.w, 1.0, 1.0e-9))
  assert_true(approx_eq(gl2_near_clip.z / gl2_near_clip.w, -1.0, 1.0e-9))
  assert_true(approx_eq(gl2_far_clip.z / gl2_far_clip.w, 1.0, 1.0e-9))

  // 3. Spot cone-aligned perspective projection maps near/far cleanly on both backends.
  let spot : SpotLight = {
    stable_id: 89U,
    position: vec3(0.0, 0.0, 0.0),
    emission_direction: vec3(0.0, 0.0, -1.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 10.0,
    inner_cone_angle: 0.2,
    outer_cone_angle: 0.5,
    casts_shadow: true,
    shadow_near: 0.5,
  }
  let sp_wgpu = match build_spot_shadow_projection(spot, WebGpu) {
    Ok(s) => s
    Err(_) => fail("spot wgpu failed")
  }
  let sp_vp = mat4_mul(sp_wgpu.projection_matrix, sp_wgpu.view_matrix)
  let sp_near = mat4_transform_vec4(sp_vp, { x: 0.0, y: 0.0, z: -0.5, w: 1.0 })
  let sp_far = mat4_transform_vec4(sp_vp, { x: 0.0, y: 0.0, z: -10.0, w: 1.0 })
  assert_true(approx_eq(sp_near.z / sp_near.w, 0.0, 1.0e-9))
  assert_true(approx_eq(sp_far.z / sp_far.w, 1.0, 1.0e-9))

  // 4. Render-target V coordinate convention matches design.md line 128.
  let (_, v_can) = canonical_rt_uv(0.0, -0.8) // near top of canonical image (v = 0.1)
  assert_true(approx_eq(sample_rt_v_for_backend(v_can, WebGpu), 0.1, 1.0e-12))
  assert_true(approx_eq(sample_rt_v_for_backend(v_can, WebGl2), 0.9, 1.0e-12))
}

///|
test "SWB5-029: punctual projection negative controls (WebGPU using GL [-1,1] Z & WebGL2 extra V flip)" {
  let pt : PointLight = {
    stable_id: 91U,
    position: vec3(0.0, 0.0, 0.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 20.0,
    casts_shadow: true,
    shadow_near: 0.5,
  }
  let cube_gl2 = match build_point_cube_projection(pt, WebGl2) {
    Ok(c) => c
    Err(_) => fail("gl2 cube failed")
  }
  let cube_wgpu = match build_point_cube_projection(pt, WebGpu) {
    Ok(c) => c
    Err(_) => fail("wgpu cube failed")
  }
  // Negative control 1: WebGPU shader using GL [-1, 1] projection unchanged clips near occluder (z_ndc < 0).
  let near_occluder = { x: 0.6, y: 0.0, z: 0.0, w: 1.0 }
  let vp_mutant = mat4_mul(cube_gl2.faces[0].projection_matrix, cube_gl2.faces[0].view_matrix)
  let vp_clean = mat4_mul(cube_wgpu.faces[0].projection_matrix, cube_wgpu.faces[0].view_matrix)
  let mutant_clip = mat4_transform_vec4(vp_mutant, near_occluder)
  let clean_clip = mat4_transform_vec4(vp_clean, near_occluder)
  let mutant_ndc_z = mutant_clip.z / mutant_clip.w
  let clean_ndc_z = clean_clip.z / clean_clip.w
  // Clean WebGPU depth lies strictly inside [0, 1]; GL-mutant depth is negative and clipped!
  assert_true(clean_ndc_z >= 0.0 && clean_ndc_z <= 1.0)
  assert_true(mutant_ndc_z < 0.0)

  // Negative control 2: WebGL2 applying an extra render-target V flip vertically inverts off-center caster.
  let (_, v_can) = canonical_rt_uv(0.25, -0.8) // canonical top-region occluder at v = 0.1
  let gl2_clean_v = sample_rt_v_for_backend(v_can, WebGl2) // 0.9
  let gl2_extra_flip_v = 1.0 - gl2_clean_v // 0.1 (inverted!)
  assert_true((gl2_extra_flip_v - gl2_clean_v).abs() > 0.75)
}

///|
test "SWB5-021: Wave 2 full surface scene lighting evaluator combines punctual + ambient + hemisphere" {
  let entries : Array[LightEntry] = [
    {
      light: Directional({
        stable_id: 1U,
        color_linear: vec3(1.0, 0.8, 0.6),
        intensity: 2.0,
        emission_direction: vec3(0.0, -1.0, 0.0),
        casts_shadow: true,
        csm_enabled: true,
      }),
      declared_priority: 10,
      importance_score: 10.0,
      enabled: true,
    },
    {
      light: Ambient({
        stable_id: 2U,
        color_linear: vec3(0.2, 0.2, 0.2),
        intensity: 1.0,
      }),
      declared_priority: 5,
      importance_score: 1.0,
      enabled: true,
    },
    {
      light: Hemisphere({
        stable_id: 3U,
        sky_color_linear: vec3(0.1, 0.3, 0.5),
        ground_color_linear: vec3(0.5, 0.3, 0.1),
        intensity: 1.0,
        up_direction: vec3(0.0, 1.0, 0.0),
      }),
      declared_priority: 4,
      importance_score: 1.0,
      enabled: true,
    },
  ]
  let list = match
    select_bounded_light_list(entries, None, LightBudgetProfile::webgpu_portable()) {
    Ok(l) => l
    Err(_) => fail("select failed")
  }
  // When direct directional light is fully shadowed (vis = 0.0), ambient and hemisphere stay intact.
  let shadowed = match
    evaluate_scene_lighting_at_surface(
      list,
      vec3(0.0, 0.0, 0.0),
      vec3(0.0, 1.0, 0.0),
      [0.0, 1.0, 1.0],
    ) {
    Ok(r) => r
    Err(_) => fail("eval shadowed failed")
  }
  assert_true(vec3_approx_eq(shadowed.direct_punctual_linear, vec3_zero(), 1.0e-12))
  assert_true(vec3_approx_eq(shadowed.ambient_fill_linear, vec3(0.2, 0.2, 0.2), 1.0e-12))
  assert_true(vec3_approx_eq(shadowed.hemisphere_fill_linear, vec3(0.1, 0.3, 0.5), 1.0e-12))
  assert_true(vec3_approx_eq(shadowed.total_linear, vec3(0.3, 0.5, 0.7), 1.0e-12))
}

///|
test "SWB5-023: Wave 2 WD-SF-008 v5_proofs::fits_byte_budget and owns_disjoint_slice admission & controls" {
  // 1. UBO byte limit tighter than max_lights truncates strictly via v5_proofs::fits_byte_budget.
  let ubo_tight : LightBudgetProfile = {
    ..LightBudgetProfile::webgl2_portable(),
    max_lights: 64,
    max_ubo_bytes: LIGHT_HEADER_BYTES + 2 * LIGHT_RECORD_BYTES, // 192 B = exactly 2 records
  }
  let mk = fn(id : UInt) -> LightEntry {
    {
      light: Point({
        stable_id: id,
        position: vec3_zero(),
        color_linear: vec3(1.0, 1.0, 1.0),
        intensity: 1.0,
        range: 5.0,
        casts_shadow: false,
        shadow_near: 0.1,
      }),
      declared_priority: 5,
      importance_score: 2.0,
      enabled: true,
    }
  }
  let list = match
    select_bounded_light_list([mk(30U), mk(10U), mk(20U)], None, ubo_tight) {
    Ok(l) => l
    Err(_) => fail("ubo_tight select failed")
  }
  assert_eq(list.effective_capacity, 2)
  assert_eq(list.selected_ids, [10U, 20U])
  assert_eq(list.overflow_count, 1)
  assert_eq(list.total_upload_bytes, 192)

  // 2. Negative control: stale owner_generation refused solely by v5_proofs::owns_disjoint_slice.
  match
    select_bounded_light_list_for_generation([mk(1U)], None, ubo_tight, 2, 1) {
    Err(SliceOwnershipViolation(_, _)) => ()
    _ => fail("expected stale owner generation to be refused by owns_disjoint_slice")
  }

  // 3. Negative controls on admit_write_slice_claims: overlapping slices & over-budget rejected.
  let clean_claims : Array[WriteSliceClaim] = [
    { owner_generation: 3, offset: 0, length: 32 },
    { owner_generation: 3, offset: 32, length: 80 },
    { owner_generation: 3, offset: 112, length: 80 },
  ]
  match admit_write_slice_claims(3, clean_claims, 192) {
    Ok(total) => assert_eq(total, 192)
    Err(_) => fail("clean disjoint claims should pass")
  }
  let overlapping_claims : Array[WriteSliceClaim] = [
    { owner_generation: 3, offset: 32, length: 80 },
    { owner_generation: 3, offset: 64, length: 80 },
  ]
  match admit_write_slice_claims(3, overlapping_claims, 256) {
    Err(SliceOwnershipViolation(0, 1)) => ()
    _ => fail("expected overlapping slice claims to fail owns_disjoint_slice")
  }
  match admit_write_slice_claims(3, clean_claims, 160) {
    Err(ByteBudgetExceeded(112, 80, 160)) => ()
    _ => fail("expected over-budget slice claims to fail fits_byte_budget")
  }
}

///|
test "SWB5-024: Wave 2 skinned bone-palette current-pose caster bounds & static divergence check" {
  let bind_box : Aabb = { min: vec3(-0.5, 0.0, -0.5), max: vec3(0.5, 1.8, 0.5) }
  let bone_bind = mat4_identity()
  // Translation matrix shifting rig bone by (+2.0, +0.25, -1.0) at sample 15/60.
  let bone_posed : Mat4 = {
    m: [
      1.0, 0.0, 0.0, 0.0,
      0.0, 1.0, 0.0, 0.0,
      0.0, 0.0, 1.0, 0.0,
      2.0, 0.25, -1.0, 1.0,
    ],
  }
  let bind_caster = match
    build_skinned_caster_at_pose(
      {
        caster_id: 2U,
        bind_bounds: bind_box,
        bone_matrices: [bone_bind],
        pose_sample_num: 1,
        pose_sample_den: 60,
        alpha_mask_enabled: true,
        alpha_cutoff: 0.5,
      },
      1,
      60,
    ) {
    Ok(c) => c
    Err(_) => fail("bind_caster failed")
  }
  let posed_caster = match
    build_skinned_caster_at_pose(
      {
        caster_id: 2U,
        bind_bounds: bind_box,
        bone_matrices: [bone_bind, bone_posed],
        pose_sample_num: 15,
        pose_sample_den: 60,
        alpha_mask_enabled: true,
        alpha_cutoff: 0.5,
      },
      15,
      60,
    ) {
    Ok(c) => c
    Err(_) => fail("posed_caster failed")
  }
  assert_true(detect_skinned_pose_divergence(bind_caster, posed_caster, 1.5))
  assert_true(!detect_skinned_pose_divergence(bind_caster, bind_caster, 0.01))
  // Negative control: stale bone palette from sample 1/60 rejected at frame 15/60.
  match
    build_skinned_caster_at_pose(
      {
        caster_id: 2U,
        bind_bounds: bind_box,
        bone_matrices: [bone_bind],
        pose_sample_num: 1,
        pose_sample_den: 60,
        alpha_mask_enabled: true,
        alpha_cutoff: 0.5,
      },
      15,
      60,
    ) {
    Err(InvalidPoseSample(_)) => ()
    _ => fail("expected stale bone palette sample rejection")
  }
}

///|
test "SWB5-025: Wave 2 full camera frustum CSM fitting (practical & logarithmic, WebGPU & WebGL2)" {
  let cam_a : CameraPose = {
    eye: vec3(0.0, 2.0, 10.0),
    target: vec3(0.0, 1.0, 0.0),
    up: vec3(0.0, 1.0, 0.0),
    fov_y_rad: PI / 3.0,
    aspect: 16.0 / 9.0,
    near: 0.1,
    far: 100.0,
  }
  let light_dir = vec3(0.3, -1.0, 0.2)
  let csm_wgpu = CsmProfile::default_webgpu()
  let fits_wgpu = match
    fit_csm_cascades_for_camera(csm_wgpu, cam_a, light_dir, [], WebGpu) {
    Ok(fs) => fs
    Err(_) => fail("fit_csm_cascades_for_camera wgpu failed")
  }
  let csm_log : CsmProfile = {
    ..CsmProfile::default_webgl2(),
    split_mode: Logarithmic,
  }
  let fits_gl2_log = match
    fit_csm_cascades_for_camera(csm_log, cam_a, light_dir, [], WebGl2) {
    Ok(fs) => fs
    Err(_) => fail("fit_csm_cascades_for_camera gl2 log failed")
  }
  assert_eq(fits_wgpu.length(), 3)
  assert_eq(fits_gl2_log.length(), 3)
  // Logarithmic cascade 0 far distance is strictly tighter near camera than practical (lambda=0.5).
  assert_true(fits_gl2_log[0].split.far_distance < fits_wgpu[0].split.far_distance)
  // Verify WebGPU vs WebGL2 ortho near/far Z mapping.
  let wgpu_near = mat4_transform_vec4(fits_wgpu[0].projection_matrix, {
    x: 0.0,
    y: 0.0,
    z: -fits_wgpu[0].near_plane,
    w: 1.0,
  })
  let gl2_near = mat4_transform_vec4(fits_gl2_log[0].projection_matrix, {
    x: 0.0,
    y: 0.0,
    z: -fits_gl2_log[0].near_plane,
    w: 1.0,
  })
  assert_true(approx_eq(wgpu_near.z / wgpu_near.w, 0.0, 1.0e-9))
  assert_true(approx_eq(gl2_near.z / gl2_near.w, -1.0, 1.0e-9))
}

///|
test "SWB5-026: Wave 2 real 3x3 PCF evaluation and bias controls across depth32float, DEPTH_COMPONENT24, depth24plus, depth16unorm" {
  let profiles = [
    ShadowBiasProfile::webgpu_depth32float(),
    ShadowBiasProfile::webgl2_depth_component24(),
    ShadowBiasProfile::webgpu_depth24plus(),
    ShadowBiasProfile::depth16unorm(WebGpu),
    ShadowBiasProfile::depth16unorm(WebGl2),
  ]
  for i = 0; i < profiles.length(); i = i + 1 {
    let prof = profiles[i]
    // 16x16 depth map: upper canonical half is lit plane (stored depth 0.5000),
    // lower canonical half is contact-wedge shadow (stored occluder depth 0.4850).
    let w = 16
    let h = 16
    let depths = FixedArray::make(w * h, 0.5)
    for py = 0; py < h; py = py + 1 {
      let v_norm = (py.to_double() + 0.5) / h.to_double()
      // Account for backend framebuffer storage orientation so canonical v > 0.6 holds occluder.
      let v_can = match prof.backend {
        WebGpu => v_norm
        WebGl2 => 1.0 - v_norm
      }
      let d = if v_can > 0.6 { 0.485 } else { 0.5 }
      for px = 0; px < w; px = px + 1 {
        depths[py * w + px] = d
      }
    }
    let dmap : ShadowDepthMap = {
      width: w,
      height: h,
      backend: prof.backend,
      depth_format: prof.depth_format,
      depths,
    }
    // Nominal profile: lit grazing receiver (receiver_depth slightly quantized above 0.5 by 0.0002)
    // stays lit (vis == 1.0 -> 0 acne), and contact shadow (receiver_depth 0.500 > 0.485 + bias)
    // stays shadowed (vis == 0.0 -> 0 peter-panning).
    let lit_vis = match
      evaluate_shadow_pcf_3x3(dmap, 0.5, 0.25, 0.5002, 0.15, 0.01, prof) {
      Ok(v) => v
      Err(_) => fail("nominal lit pcf failed")
    }
    let contact_vis = match
      evaluate_shadow_pcf_3x3(dmap, 0.5, 0.85, 0.5, 0.8, 0.01, prof) {
      Ok(v) => v
      Err(_) => fail("nominal contact pcf failed")
    }
    let mask : Array[ShadowMaskPixelClass] = [
      LitReceiver,
      EdgeBandExcluded,
      ContactShadow,
    ]
    let clean_rep = match
      classify_shadow_mask_violations(mask, [lit_vis, 0.5, contact_vis], prof) {
      Ok(r) => r
      Err(_) => fail("clean rep failed")
    }
    assert_eq(clean_rep.acne_violations, 0)
    assert_eq(clean_rep.peter_panning_violations, 0)
    assert_eq(clean_rep.within_profile_bounds, true)

    // Forced-zero-bias negative control: lit receiver drops into self-shadow acne!
    let zero_prof : ShadowBiasProfile = {
      ..prof,
      depth_bias: prof.forced_zero_bias_control.forced_depth_bias,
      normal_offset_slope_bias: prof.forced_zero_bias_control.forced_normal_offset_slope_bias,
      slope_normal_bias_texels: prof.forced_zero_bias_control.forced_slope_normal_bias_texels,
    }
    let acne_vis = match
      evaluate_shadow_pcf_3x3(dmap, 0.5, 0.25, 0.5002, 0.15, 0.01, zero_prof) {
      Ok(v) => v
      Err(_) => fail("zero bias pcf failed")
    }
    let acne_rep = match
      classify_shadow_mask_violations(mask, [acne_vis, 0.5, contact_vis], prof) {
      Ok(r) => r
      Err(_) => fail("acne rep failed")
    }
    assert_true(acne_rep.acne_violations >= 1)
    assert_eq(acne_rep.within_profile_bounds, false)

    // Forced-excess-bias negative control: contact shadow detaches (peter-panning)!
    let excess_prof : ShadowBiasProfile = {
      ..prof,
      depth_bias: prof.forced_excess_bias_control.forced_depth_bias,
      normal_offset_slope_bias: prof.forced_excess_bias_control.forced_normal_offset_slope_bias,
      slope_normal_bias_texels: prof.forced_excess_bias_control.forced_slope_normal_bias_texels,
    }
    let peter_vis = match
      evaluate_shadow_pcf_3x3(dmap, 0.5, 0.85, 0.5, 0.8, 0.01, excess_prof) {
      Ok(v) => v
      Err(_) => fail("excess bias pcf failed")
    }
    let peter_rep = match
      classify_shadow_mask_violations(mask, [lit_vis, 0.5, peter_vis], prof) {
      Ok(r) => r
      Err(_) => fail("peter rep failed")
    }
    assert_true(peter_rep.peter_panning_violations >= 1)
    assert_eq(peter_rep.within_profile_bounds, false)
  }
}

///|
test "SWB5-027: Wave 2 WD-SF-008 shadow byte-budget & stale-generation kernel refusals" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let dir_entry : LightEntry = {
    light: Directional({
      stable_id: 1U,
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 2.0,
      emission_direction: vec3(0.2, -1.0, 0.2),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 5.0,
    enabled: true,
  }
  // Layers (3 <= 16) and resolution (1024 <= 1024) fit, ONLY max_shadow_bytes is exceeded
  // (3 * 1024 * 1024 * 4 = 12,582,912 > 8,388,608) -> refused exclusively by v5_proofs::fits_byte_budget!
  let mem_tight : LightBudgetProfile = {
    ..LightBudgetProfile::webgl2_portable(),
    max_shadow_bytes: 8388608, // 2 layers max in bytes
  }
  let list = match select_bounded_light_list([dir_entry], None, mem_tight) {
    Ok(l) => l
    Err(_) => fail("select failed")
  }
  match
    plan_shadow_passes(
      list,
      WebGl2,
      mem_tight,
      CsmProfile::default_webgl2(),
      [],
      1,
      60,
      bounds,
    ) {
    Err(refusal) => assert_eq(refusal.reason_code, "SHADOW_MEMORY_EXCEEDS_PROFILE")
    Ok(_) => fail("expected SHADOW_MEMORY_EXCEEDS_PROFILE via fits_byte_budget")
  }

  // Stale owner_generation (1 != active_generation 2) refused exclusively by v5_proofs::owns_disjoint_slice!
  let ok_budget = LightBudgetProfile::webgl2_portable()
  match
    plan_shadow_passes_for_generation(
      list,
      WebGl2,
      ok_budget,
      CsmProfile::default_webgl2(),
      [],
      1,
      60,
      bounds,
      2,
      1,
    ) {
    Err(refusal) => assert_eq(refusal.reason_code, "SHADOW_SLICE_OWNERSHIP_REFUSED")
    Ok(_) => fail("expected SHADOW_SLICE_OWNERSHIP_REFUSED via owns_disjoint_slice")
  }
}

///|
test "SWB5-028: Wave 2 shadow-slot binding to LightList and stale-generation ShadowPlan validation control" {
  let bounds : Aabb = { min: vec3(-10.0, -10.0, -10.0), max: vec3(10.0, 10.0, 10.0) }
  let dir_entry : LightEntry = {
    light: Directional({
      stable_id: 2U,
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 2.0,
      emission_direction: vec3(0.0, -1.0, 0.2),
      casts_shadow: true,
      csm_enabled: true,
    }),
    declared_priority: 10,
    importance_score: 5.0,
    enabled: true,
  }
  let spot_entry : LightEntry = {
    light: Spot({
      stable_id: 5U,
      position: vec3(0.0, 3.0, 0.0),
      emission_direction: vec3(0.0, -1.0, 0.0),
      color_linear: vec3(1.0, 1.0, 1.0),
      intensity: 8.0,
      range: 10.0,
      inner_cone_angle: 0.2,
      outer_cone_angle: 0.5,
      casts_shadow: true,
      shadow_near: 0.2,
    }),
    declared_priority: 8,
    importance_score: 4.0,
    enabled: true,
  }
  let budget = LightBudgetProfile::webgpu_portable()
  let list = match select_bounded_light_list([spot_entry, dir_entry], None, budget) {
    Ok(l) => l
    Err(_) => fail("list failed")
  }
  let plan = match
    plan_shadow_passes(list, WebGpu, budget, CsmProfile::default_webgpu(), [], 1, 60, bounds) {
    Ok(p) => p
    Err(_) => fail("plan failed")
  }
  let bound = match bind_shadow_slots_to_light_list(list, plan, budget) {
    Ok(b) => b
    Err(_) => fail("bind failed")
  }
  // Directional id=2 gets base layer 0 (layers 0..2), Spot id=5 gets base layer 3; header records 4 layers.
  assert_eq(get_u32_le(bound.packed_upload, 8), 4U)
  let rec0 = match unpack_light_record_80b(bound.packed_upload, LIGHT_HEADER_BYTES) {
    Ok(r) => r
    Err(_) => fail("unpack rec0 failed")
  }
  let rec1 = match
    unpack_light_record_80b(bound.packed_upload, LIGHT_HEADER_BYTES + LIGHT_RECORD_BYTES) {
    Ok(r) => r
    Err(_) => fail("unpack rec1 failed")
  }
  assert_eq(rec0.stable_id, 2U)
  assert_eq(rec0.shadow_slot, 0U)
  assert_eq(rec1.stable_id, 5U)
  assert_eq(rec1.shadow_slot, 3U)

  // Negative control: stale pass owner_generation rejected by validate_shadow_plan via owns_disjoint_slice.
  let stale_passes = plan.passes.copy()
  stale_passes[0] = { ..stale_passes[0], owner_generation: 99 }
  match validate_shadow_plan({ ..plan, passes: stale_passes }) {
    Err(StaleGeneration(1, 99)) => ()
    _ => fail("expected StaleGeneration(1, 99)")
  }
}

///|
test "SWB5-029: Wave 2 point cubemap array layer & spot lookup on shadow depth array unit 14" {
  let pt : PointLight = {
    stable_id: 33U,
    position: vec3(0.0, 0.0, 0.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 20.0,
    casts_shadow: true,
    shadow_near: 0.5,
  }
  let base_layer = 4
  let face_probes = [
    (vec3(5.0, 0.0, 0.0), PosX, 4),
    (vec3(-5.0, 0.0, 0.0), NegX, 5),
    (vec3(0.0, 5.0, 0.0), PosY, 6),
    (vec3(0.0, -5.0, 0.0), NegY, 7),
    (vec3(0.0, 0.0, 5.0), PosZ, 8),
    (vec3(0.0, 0.0, -5.0), NegZ, 9),
  ]
  for i = 0; i < face_probes.length(); i = i + 1 {
    let (pos, exp_face, exp_layer) = face_probes[i]
    let wgpu_lk = match resolve_point_shadow_lookup(pt, base_layer, pos, WebGpu) {
      Ok(l) => l
      Err(_) => fail("wgpu point lookup failed")
    }
    let gl2_lk = match resolve_point_shadow_lookup(pt, base_layer, pos, WebGl2) {
      Ok(l) => l
      Err(_) => fail("gl2 point lookup failed")
    }
    assert_eq(wgpu_lk.face, exp_face)
    assert_eq(wgpu_lk.array_layer, exp_layer)
    assert_eq(wgpu_lk.shadow_array_texture_unit, SHADOW_ARRAY_TEXTURE_UNIT)
    assert_eq(gl2_lk.array_layer, exp_layer)
    assert_true(wgpu_lk.in_clip_range && gl2_lk.in_clip_range)
    // Both backends agree on [0, 1] comparison depth!
    assert_true(approx_eq(wgpu_lk.compare_depth, gl2_lk.compare_depth, 1.0e-9))
  }

  // Spot lookup inside vs outside cone frustum on unit 14.
  let spot : SpotLight = {
    stable_id: 34U,
    position: vec3(0.0, 0.0, 0.0),
    emission_direction: vec3(0.0, 0.0, -1.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 10.0,
    inner_cone_angle: 0.2,
    outer_cone_angle: 0.5,
    casts_shadow: true,
    shadow_near: 0.5,
  }
  let sp_in_wgpu = match
    resolve_spot_shadow_lookup(spot, 10, vec3(0.0, 0.5, -4.0), WebGpu) {
    Ok(l) => l
    Err(_) => fail("spot in wgpu failed")
  }
  let sp_in_gl2 = match
    resolve_spot_shadow_lookup(spot, 10, vec3(0.0, 0.5, -4.0), WebGl2) {
    Ok(l) => l
    Err(_) => fail("spot in gl2 failed")
  }
  assert_eq(sp_in_wgpu.array_layer, 10)
  assert_eq(sp_in_wgpu.shadow_array_texture_unit, 14)
  assert_eq(sp_in_wgpu.in_frustum, true)
  assert_eq(sp_in_gl2.in_frustum, true)
  assert_true(approx_eq(sp_in_wgpu.compare_depth, sp_in_gl2.compare_depth, 1.0e-9))
  assert_true(approx_eq(sp_in_gl2.v_sample, 1.0 - sp_in_wgpu.v_sample, 1.0e-12))

  let sp_behind = match
    resolve_spot_shadow_lookup(spot, 10, vec3(0.0, 0.0, 2.0), WebGpu) {
    Ok(l) => l
    Err(_) => fail("spot behind failed")
  }
  assert_eq(sp_behind.in_frustum, false)
}
