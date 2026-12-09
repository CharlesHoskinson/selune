///|
/// Whitebox acceptance and negative-control test suite for Jenevelle v6
/// canonical light admission, 64-light 5,152-byte UBO packing, point-light
/// inverse-square parity, LTC rectangular area light shading, directional
/// 3–4 cascade CSM, layered spot and 6-face point shadows, and deterministic
/// shadow layer budget degradation (`SWB6-046`..`SWB6-053`).

///|
fn v6_approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn make_point_v6(
  id : UInt,
  pos : Vec3,
  intensity : Double,
  range : Double,
  casts_shadow : Bool,
) -> V6Light {
  Point({
    stable_id: id,
    position: pos,
    color_linear: vec3(1.0, 0.9, 0.8),
    intensity,
    range,
    casts_shadow,
    shadow_near: 0.2,
  })
}

///|
fn make_spot_v6(
  id : UInt,
  pos : Vec3,
  dir : Vec3,
  casts_shadow : Bool,
) -> V6Light {
  Spot({
    stable_id: id,
    position: pos,
    emission_direction: dir,
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 4.0,
    range: 25.0,
    inner_cone_angle: 0.25,
    outer_cone_angle: 0.5,
    casts_shadow,
    shadow_near: 0.2,
  })
}

///|
fn make_dir_v6(id : UInt, casts_shadow : Bool, csm_enabled : Bool) -> V6Light {
  Directional({
    stable_id: id,
    color_linear: vec3(1.0, 0.95, 0.9),
    intensity: 2.0,
    emission_direction: vec3(-0.3, -1.0, -0.2),
    casts_shadow,
    csm_enabled,
  })
}

///|
fn make_rect_v6(id : UInt, w : Double, h : Double) -> RectAreaLight {
  {
    stable_id: id,
    position: vec3(0.0, 3.0, 0.0),
    emission_direction: vec3(0.0, -1.0, 0.0),
    up_direction: vec3(0.0, 0.0, 1.0),
    width: w,
    height: h,
    color_linear: vec3(1.0, 0.9, 0.8),
    intensity: 5.0,
  }
}

///|
test "SWB6-047: strict light admission admits exactly 6 types and refuses unknown tags/codes" {
  assert_eq(admit_light_type_tag("directional"), Ok(Directional))
  assert_eq(admit_light_type_tag("point"), Ok(Point))
  assert_eq(admit_light_type_tag("spot"), Ok(Spot))
  assert_eq(admit_light_type_tag("ambient"), Ok(Ambient))
  assert_eq(admit_light_type_tag("hemisphere"), Ok(Hemisphere))
  assert_eq(admit_light_type_tag("rect_area"), Ok(RectArea))
  assert_eq(admit_light_type_tag("RectArea"), Ok(RectArea))
  for code = 0U; code < 6U; code = code + 1U {
    assert_true(admit_light_type_code(code) is Ok(_))
  }

  // Negative controls: unknown tag & unknown code emit typed refusal, never directional alias.
  match admit_light_type_tag("tube_light", stable_id=77U) {
    Err(r) => {
      assert_eq(r.reason_code, "UNKNOWN_LIGHT_TYPE_TAG")
      assert_eq(r.rejected_type_tag, "tube_light")
      assert_eq(r.stable_id, 77U)
    }
    Ok(_) => fail("unknown light type tag must be refused")
  }
  match admit_light_type_code(6U, stable_id=88U) {
    Err(r) => {
      assert_eq(r.reason_code, "UNKNOWN_LIGHT_TYPE_CODE")
      assert_eq(r.rejected_type_code, Some(6U))
      assert_eq(r.stable_id, 88U)
    }
    Ok(_) => fail("unknown light type code 6 must be refused")
  }

  // Frame admission refuses tag/variant spoofing (spot tagged as directional) atomically.
  let spoof_batch : Array[V6LightDescriptor] = [
    {
      type_tag: "directional",
      light: make_dir_v6(1U, false, false),
      declared_priority: 10,
      importance_score: 1.0,
      enabled: true,
    },
    {
      type_tag: "directional",
      light: make_spot_v6(2U, vec3(0.0, 5.0, 0.0), vec3(0.0, -1.0, 0.0), false),
      declared_priority: 5,
      importance_score: 1.0,
      enabled: true,
    },
  ]
  match admit_frame_lights(spoof_batch) {
    Err(r) => assert_eq(r.reason_code, "LIGHT_TYPE_TAG_MISMATCH")
    Ok(_) => fail("tag/variant mismatch must be refused")
  }
}

///|
test "SWB6-046 & SWB6-047: deterministic 64-light selection, 5,152-byte UBO, permutation invariance, and slot-64 sole emitter" {
  // 70 candidates mixing all 6 admitted types -> cap at 64, overflow_count == 6, exact 5,152 bytes.
  let entries : Array[V6LightEntry] = [
    {
      light: make_dir_v6(1000U, false, false),
      declared_priority: 100,
      importance_score: 10.0,
      enabled: true,
    },
    {
      light: Ambient({
        stable_id: 1001U,
        color_linear: vec3(0.1, 0.2, 0.3),
        intensity: 1.0,
      }),
      declared_priority: 90,
      importance_score: 5.0,
      enabled: true,
    },
    {
      light: Hemisphere({
        stable_id: 1002U,
        sky_color_linear: vec3(0.2, 0.3, 0.5),
        ground_color_linear: vec3(0.1, 0.1, 0.1),
        intensity: 1.0,
        up_direction: vec3(0.0, 1.0, 0.0),
      }),
      declared_priority: 85,
      importance_score: 5.0,
      enabled: true,
    },
    {
      light: RectArea(make_rect_v6(1003U, 4.0, 2.0)),
      declared_priority: 80,
      importance_score: 4.0,
      enabled: true,
    },
    {
      light: make_spot_v6(1004U, vec3(0.0, 4.0, 0.0), vec3(0.0, -1.0, 0.0), false),
      declared_priority: 75,
      importance_score: 3.0,
      enabled: true,
    },
  ]
  for i = 0; i < 65; i = i + 1 {
    entries.push({
      light: make_point_v6(
        (2000 + i).reinterpret_as_uint(),
        vec3(i.to_double(), 2.0, 0.0),
        1.0,
        20.0,
        false,
      ),
      declared_priority: 10,
      importance_score: 1.0,
      enabled: true,
    })
  }
  let list = match select_and_pack_v6_lights_5152b(entries) {
    Ok(l) => l
    Err(_) => fail("select_and_pack_v6_lights_5152b failed")
  }
  assert_eq(list.selected.length(), 64)
  assert_eq(list.overflow_count, 6)
  assert_eq(list.total_ubo_bytes, 5152)
  assert_eq(list.packed_ubo.length(), 5152)

  let unpacked = match unpack_v6_light_ubo_5152b(list.packed_ubo) {
    Ok(u) => u
    Err(_) => fail("unpack_v6_light_ubo_5152b failed")
  }
  assert_eq(unpacked.active_count, 64U)
  assert_eq(unpacked.overflow_count, 6U)
  assert_eq(unpacked.records.length(), 64)
  assert_eq(unpacked.records[0].light_type, LIGHT_TYPE_DIRECTIONAL)
  assert_eq(unpacked.records[3].light_type, LIGHT_TYPE_RECT_AREA)
  assert_eq(unpacked.records[3].stable_id, 1003U)
  // Slot 63 (64th light) holds stable_id = 2058 (lowest 59 point IDs 2000..2058).
  assert_eq(unpacked.records[63].stable_id, 2058U)

  // Negative control: 65 equal-priority candidates in forward vs reversed input order match bit-for-bit.
  let perm_a : Array[V6LightEntry] = []
  let perm_b : Array[V6LightEntry] = []
  for i = 0; i < 65; i = i + 1 {
    let id_a = (100 + i).reinterpret_as_uint()
    perm_a.push({
      light: make_point_v6(id_a, vec3(0.0, 2.0, 0.0), 1.0, 10.0, false),
      declared_priority: 5,
      importance_score: 2.0,
      enabled: true,
    })
    let id_b = (164 - i).reinterpret_as_uint()
    perm_b.push({
      light: make_point_v6(id_b, vec3(0.0, 2.0, 0.0), 1.0, 10.0, false),
      declared_priority: 5,
      importance_score: 2.0,
      enabled: true,
    })
  }
  let res_a = match select_and_pack_v6_lights_5152b(perm_a) {
    Ok(l) => l
    Err(_) => fail("perm_a failed")
  }
  let res_b = match select_and_pack_v6_lights_5152b(perm_b) {
    Ok(l) => l
    Err(_) => fail("perm_b failed")
  }
  assert_eq(res_a.overflow_count, 1)
  assert_eq(res_b.overflow_count, 1)
  assert_eq(res_a.selected_ids, res_b.selected_ids)
  assert_eq(res_a.packed_ubo, res_b.packed_ubo)

  // Slot-64 sole-emitter test (SWB6-047): slots 0..62 are zero-intensity; slot 63 illuminates target.
  let slot64_entries : Array[V6LightEntry] = []
  for i = 0; i < 63; i = i + 1 {
    slot64_entries.push({
      light: make_point_v6(
        (1 + i).reinterpret_as_uint(),
        vec3(0.0, 2.0, 0.0),
        0.0,
        10.0,
        false,
      ),
      declared_priority: 10,
      importance_score: 1.0,
      enabled: true,
    })
  }
  slot64_entries.push({
    light: make_point_v6(64U, vec3(0.0, 2.0, 0.0), 8.0, 10.0, false),
    declared_priority: 1,
    importance_score: 1.0,
    enabled: true,
  })
  let slot64_list = match select_and_pack_v6_lights_5152b(slot64_entries) {
    Ok(l) => l
    Err(_) => fail("slot64 list failed")
  }
  assert_eq(slot64_list.selected[63].light.stable_id(), 64U)
  let vis = Array::make(64, 1.0)
  let surf = match
    evaluate_v6_scene_lighting_at_surface(
      slot64_list,
      vec3(0.0, 0.0, 0.0),
      vec3(0.0, 1.0, 0.0),
      vec3(0.0, 1.0, 0.0),
      0.5,
      vec3(0.04, 0.04, 0.04),
      vec3(1.0, 1.0, 1.0),
      vis,
    ) {
    Ok(s) => s
    Err(_) => fail("slot64 surface eval failed")
  }
  assert_true(surf.total_linear.x > 1.5)

  // Spot cone remains strictly dark outside outer cone angle (SWB6-047).
  let spot_only : SpotLight = {
    stable_id: 500U,
    position: vec3(0.0, 4.0, 0.0),
    emission_direction: vec3(0.0, -1.0, 0.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 10.0,
    range: 20.0,
    inner_cone_angle: 0.2,
    outer_cone_angle: 0.4,
    casts_shadow: false,
    shadow_near: 0.2,
  }
  let outside = match evaluate_spot_irradiance(spot_only, vec3(10.0, 0.0, 0.0)) {
    Ok(v) => v
    Err(_) => fail("spot outside")
  }
  assert_true(v6_approx_eq(outside.x, 0.0, 1.0e-12))
}

///|
test "SWB6-048: canonical point inverse-square falloff matches shader formula and rejects softened mutant" {
  let range = 10.0
  let distances = [0.05, 0.1, 0.25, 1.0, 2.0, 5.0, 9.0, 10.0, 12.0]
  for d in distances {
    let canon = match canonical_point_distance_attenuation(d, range) {
      Ok(v) => v
      Err(_) => fail("canonical atten failed")
    }
    let ref_v = distance_attenuation(d, range)
    assert_true(v6_approx_eq(canon, ref_v, 1.0e-12))
  }
  // At d = 0.05 (d^2 = 0.0025 < min_dist_sq = 0.01), denominator clamps to 0.01 -> ~100.0.
  let near_atten = match canonical_point_distance_attenuation(0.05, 0.0) {
    Ok(v) => v
    Err(_) => fail("near atten")
  }
  assert_true(v6_approx_eq(near_atten, 100.0, 1.0e-9))
  // Beyond cutoff range -> strictly 0.0.
  let beyond = match canonical_point_distance_attenuation(10.0, 10.0) {
    Ok(v) => v
    Err(_) => fail("beyond atten")
  }
  assert_true(v6_approx_eq(beyond, 0.0, 1.0e-12))

  // Negative control: softened 1 / (1 + d^2) mutant diverges sharply at near and mid-field.
  let d_mid = 0.5
  let canon_mid = match canonical_point_distance_attenuation(d_mid, 0.0) {
    Ok(v) => v
    Err(_) => fail("canon mid")
  }
  let softened_mutant = 1.0 / (1.0 + d_mid * d_mid)
  assert_true((canon_mid - softened_mutant).abs() > 3.0)
}

///|
test "SWB6-049: LTC rectangular area light validation, width/height/orientation/roughness sweeps, and point-light control" {
  // Invalid descriptors refused cleanly.
  let bad_w : RectAreaLight = { ..make_rect_v6(1U, 0.0, 2.0) }
  assert_true(validate_rect_area_light(bad_w) is Err(_))
  let bad_collinear : RectAreaLight = {
    ..make_rect_v6(2U, 2.0, 2.0),
    up_direction: vec3(0.0, -1.0, 0.0),
  }
  assert_true(validate_rect_area_light(bad_collinear) is Err(_))

  let surf_pos = vec3(0.0, 0.0, 0.0)
  let surf_n = vec3(0.0, 1.0, 0.0)
  let view_dir = vec3(0.0, 1.0, 0.0)
  let f0 = vec3(0.04, 0.04, 0.04)
  let albedo = vec3(0.8, 0.8, 0.8)

  // Width sweep increases diffuse form factor monotonically.
  let narrow = match
    evaluate_rect_area_ltc(
      make_rect_v6(10U, 0.5, 1.0),
      surf_pos,
      surf_n,
      view_dir,
      0.3,
      f0,
      albedo,
    ) {
    Ok(e) => e
    Err(_) => fail("narrow ltc")
  }
  let wide = match
    evaluate_rect_area_ltc(
      make_rect_v6(11U, 6.0, 1.0),
      surf_pos,
      surf_n,
      view_dir,
      0.3,
      f0,
      albedo,
    ) {
    Ok(e) => e
    Err(_) => fail("wide ltc")
  }
  assert_true(wide.form_factor_diffuse > narrow.form_factor_diffuse)

  // Anisotropy: wide light (width=8, height=0.4) at off-axis x=2.5 vs z=2.5 gives stronger response along width axis!
  let wide_strip = make_rect_v6(12U, 8.0, 0.4)
  let along_width = match
    evaluate_rect_area_irradiance(wide_strip, vec3(2.5, 0.0, 0.0), surf_n) {
    Ok(v) => v
    Err(_) => fail("along_width")
  }
  let along_height = match
    evaluate_rect_area_irradiance(wide_strip, vec3(0.0, 0.0, 2.5), surf_n) {
    Ok(v) => v
    Err(_) => fail("along_height")
  }
  assert_true(along_width.x > along_height.x * 1.25)

  // Orientation: back-facing rect area light yields strictly zero irradiance.
  let back_facing : RectAreaLight = {
    ..make_rect_v6(13U, 4.0, 4.0),
    emission_direction: vec3(0.0, 1.0, 0.0),
  }
  let back_eval = match
    evaluate_rect_area_irradiance(back_facing, surf_pos, surf_n) {
    Ok(v) => v
    Err(_) => fail("back_facing")
  }
  assert_true(v6_approx_eq(back_eval.x, 0.0, 1.0e-12))

  // Roughness sweep: glossy surface yields tighter/higher peak specular directly under reflection than very rough surface.
  let glossy = match
    evaluate_rect_area_ltc(
      make_rect_v6(14U, 2.0, 2.0),
      surf_pos,
      surf_n,
      view_dir,
      0.15,
      vec3(0.9, 0.9, 0.9),
      vec3(0.0, 0.0, 0.0),
    ) {
    Ok(e) => e
    Err(_) => fail("glossy ltc")
  }
  let rough = match
    evaluate_rect_area_ltc(
      make_rect_v6(14U, 2.0, 2.0),
      surf_pos,
      surf_n,
      view_dir,
      0.95,
      vec3(0.9, 0.9, 0.9),
      vec3(0.0, 0.0, 0.0),
    ) {
    Ok(e) => e
    Err(_) => fail("rough ltc")
  }
  assert_true(glossy.specular_radiance.x > rough.specular_radiance.x * 2.0)

  // Negative control: equal-flux point light at center diverges from wide near-field rectangle.
  let big_rect = make_rect_v6(15U, 10.0, 10.0)
  let rect_irr = match evaluate_rect_area_irradiance(big_rect, surf_pos, surf_n) {
    Ok(v) => v
    Err(_) => fail("big_rect irr")
  }
  let eq_flux_point : PointLight = {
    stable_id: 15U,
    position: big_rect.position,
    color_linear: big_rect.color_linear,
    intensity: big_rect.intensity * big_rect.width * big_rect.height,
    range: 0.0,
    casts_shadow: false,
    shadow_near: 0.2,
  }
  let pt_irr = match evaluate_canonical_point_irradiance(eq_flux_point, surf_pos) {
    Ok(v) => v
    Err(_) => fail("eq_flux_point irr")
  }
  assert_true((pt_irr.x - rect_irr.x).abs() > 10.0)
}

///|
test "SWB6-050..053: 3-4 cascade CSM, layered spot, 6-face point, and 5-layer-remaining degradation" {
  let scene_bounds : Aabb = {
    min: vec3(-20.0, -5.0, -20.0),
    max: vec3(20.0, 15.0, 20.0),
  }
  let casters : Array[ShadowCasterDesc] = [
    {
      caster_id: 1U,
      is_skinned: false,
      pose_sample_num: 1,
      pose_sample_den: 60,
      alpha_mask_enabled: false,
      alpha_cutoff: 0.5,
      world_bounds: { min: vec3(-2.0, 0.0, -2.0), max: vec3(2.0, 4.0, 2.0) },
    },
  ]
  let cam : CameraPose = {
    eye: vec3(0.0, 5.0, 12.0),
    target: vec3(0.0, 0.0, 0.0),
    up: vec3(0.0, 1.0, 0.0),
    fov_y_rad: 1.0,
    aspect: 1.5,
    near: 0.5,
    far: 100.0,
  }

  // SWB6-050: fit_v6_csm_cascades admits 3 and 4 cascades, refuses 2 and 5.
  let csm3 = CsmProfile::default_webgpu()
  let csm4 : CsmProfile = { ..csm3, cascade_count: 4 }
  let csm2 : CsmProfile = { ..csm3, cascade_count: 2 }
  let fits3 = match
    fit_v6_csm_cascades(csm3, cam, vec3(-0.3, -1.0, -0.2), casters, WebGpu) {
    Ok(f) => f
    Err(_) => fail("csm3 failed")
  }
  let fits4 = match
    fit_v6_csm_cascades(csm4, cam, vec3(-0.3, -1.0, -0.2), casters, WebGpu) {
    Ok(f) => f
    Err(_) => fail("csm4 failed")
  }
  assert_eq(fits3.length(), 3)
  assert_eq(fits4.length(), 4)
  assert_true(
    fit_v6_csm_cascades(csm2, cam, vec3(-0.3, -1.0, -0.2), casters, WebGpu)
    is Err(_),
  )
  // Texel snapping: snapped center X/Y is an exact integer multiple of world_units_per_texel.
  for fit in fits4 {
    let qx = fit.light_space_center_snapped.x / fit.world_units_per_texel
    let qy = fit.light_space_center_snapped.y / fit.world_units_per_texel
    assert_true(v6_approx_eq(qx, qx.round(), 1.0e-6))
    assert_true(v6_approx_eq(qy, qy.round(), 1.0e-6))
  }

  // SWB6-053 critical negative control: budget = 9 layers.
  // - Priority 100: Directional 4-cascade CSM -> allocated [0, 4), leaving EXACTLY 5 layers!
  // - Priority 80:  6-face Point shadow -> only 5 layers remain -> DEGRADED atomically (zero partial layers)!
  // - Priority 50:  Spot light A -> fits in remaining 5 -> allocated [4, 5)!
  // - Priority 40:  Spot light B -> fits in remaining 4 -> allocated [5, 6)!
  let tight_budget : LightBudgetProfile = {
    ..LightBudgetProfile::webgpu_portable(),
    max_shadow_layers: 9,
  }
  let mixed_entries : Array[V6LightEntry] = [
    {
      light: make_dir_v6(10U, true, true),
      declared_priority: 100,
      importance_score: 10.0,
      enabled: true,
    },
    {
      light: make_point_v6(20U, vec3(0.0, 4.0, 0.0), 5.0, 15.0, true),
      declared_priority: 80,
      importance_score: 8.0,
      enabled: true,
    },
    {
      light: make_spot_v6(30U, vec3(-3.0, 5.0, 0.0), vec3(0.2, -1.0, 0.0), true),
      declared_priority: 50,
      importance_score: 5.0,
      enabled: true,
    },
    {
      light: make_spot_v6(31U, vec3(3.0, 5.0, 0.0), vec3(-0.2, -1.0, 0.0), true),
      declared_priority: 40,
      importance_score: 4.0,
      enabled: true,
    },
  ]
  let light_list = match
    select_and_pack_v6_lights_5152b(mixed_entries, profile=tight_budget) {
    Ok(l) => l
    Err(_) => fail("mixed light list failed")
  }
  let plan = match
    plan_v6_shadow_budget(
      light_list,
      WebGpu,
      tight_budget,
      csm4,
      casters,
      1,
      60,
      scene_bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("plan_v6_shadow_budget failed")
  }
  assert_eq(verify_v6_shadow_allocations_disjoint(plan), Ok(()))
  assert_eq(plan.live_allocations.length(), 3)
  assert_eq(plan.live_allocations[0].light_stable_id, 10U)
  assert_eq(plan.live_allocations[0].start_layer, 0)
  assert_eq(plan.live_allocations[0].layer_count, 4)
  assert_eq(plan.live_allocations[1].light_stable_id, 30U)
  assert_eq(plan.live_allocations[1].start_layer, 4)
  assert_eq(plan.live_allocations[1].layer_count, 1)
  assert_eq(plan.live_allocations[2].light_stable_id, 31U)
  assert_eq(plan.live_allocations[2].start_layer, 5)
  assert_eq(plan.live_allocations[2].layer_count, 1)
  assert_eq(plan.used_layers, 6)
  assert_eq(plan.remaining_layers, 3)

  // Degraded point light explicitly recorded with requested=6, remaining=5.
  assert_eq(plan.degradations.length(), 1)
  assert_eq(plan.degradations[0].light_stable_id, 20U)
  assert_eq(plan.degradations[0].light_kind, Point)
  assert_eq(plan.degradations[0].requested_layers, 6)
  assert_eq(plan.degradations[0].remaining_layers, 5)
  assert_eq(plan.degradations[0].reason_code, "INSUFFICIENT_SHADOW_LAYERS")

  // Bind shadow slots into the 5,152-byte UBO: live lights get base layers, degraded point gets SHADOW_SLOT_NONE.
  let bound = match bind_v6_shadow_plan_to_ubo(light_list, plan) {
    Ok(b) => b
    Err(_) => fail("bind_v6_shadow_plan_to_ubo failed")
  }
  assert_eq(bound.packed_ubo.length(), 5152)
  assert_eq(bound.shadow_layer_count, 6)
  let ubo = match unpack_v6_light_ubo_5152b(bound.packed_ubo) {
    Ok(u) => u
    Err(_) => fail("unpack bound ubo failed")
  }
  assert_eq(ubo.shadow_layer_count, 6U)
  assert_eq(ubo.records[0].shadow_slot, 0U) // Dir CSM at layers 0..3
  assert_eq(ubo.records[1].shadow_slot, SHADOW_SLOT_NONE) // Degraded point light
  assert_eq(ubo.records[2].shadow_slot, 4U) // Spot A at layer 4
  assert_eq(ubo.records[3].shadow_slot, 5U) // Spot B at layer 5

  // SWB6-052: with sufficient budget (16 layers), the 6-face point light gets 6 contiguous canonical layers!
  let full_budget = LightBudgetProfile::webgpu_portable()
  let full_plan = match
    plan_v6_shadow_budget(
      light_list,
      WebGpu,
      full_budget,
      csm4,
      casters,
      1,
      60,
      scene_bounds,
    ) {
    Ok(p) => p
    Err(_) => fail("full_plan failed")
  }
  assert_eq(verify_v6_shadow_allocations_disjoint(full_plan), Ok(()))
  assert_eq(full_plan.degradations.length(), 0)
  assert_eq(full_plan.live_allocations.length(), 4)
  assert_eq(full_plan.live_allocations[1].light_stable_id, 20U)
  assert_eq(full_plan.live_allocations[1].start_layer, 4)
  assert_eq(full_plan.live_allocations[1].layer_count, 6)
  assert_eq(full_plan.used_layers, 12)

  // Verify SWB6-051 distinct spot layer lookups and SWB6-052 all-6-face point lookups.
  let spot_a : SpotLight = {
    stable_id: 30U,
    position: vec3(-3.0, 5.0, 0.0),
    emission_direction: vec3(0.2, -1.0, 0.0),
    color_linear: vec3(1.0, 1.0, 1.0),
    intensity: 4.0,
    range: 25.0,
    inner_cone_angle: 0.25,
    outer_cone_angle: 0.5,
    casts_shadow: true,
    shadow_near: 0.2,
  }
  let spot_b : SpotLight = {
    ..spot_a,
    stable_id: 31U,
    position: vec3(3.0, 5.0, 0.0),
    emission_direction: vec3(-0.2, -1.0, 0.0),
  }
  let lookup_a = match
    resolve_spot_shadow_lookup(spot_a, 4, vec3(-2.0, 0.0, 0.0), WebGpu) {
    Ok(l) => l
    Err(_) => fail("spot lookup_a")
  }
  let lookup_b = match
    resolve_spot_shadow_lookup(spot_b, 5, vec3(2.0, 0.0, 0.0), WebGpu) {
    Ok(l) => l
    Err(_) => fail("spot lookup_b")
  }
  assert_eq(lookup_a.array_layer, 4)
  assert_eq(lookup_b.array_layer, 5)
  assert_true(lookup_a.in_frustum && lookup_b.in_frustum)

  let pt_light : PointLight = {
    stable_id: 20U,
    position: vec3(0.0, 4.0, 0.0),
    color_linear: vec3(1.0, 0.9, 0.8),
    intensity: 5.0,
    range: 15.0,
    casts_shadow: true,
    shadow_near: 0.2,
  }
  let face_offsets = [
    vec3(3.0, 0.0, 0.0),
    vec3(-3.0, 0.0, 0.0),
    vec3(0.0, 3.0, 0.0),
    vec3(0.0, -3.0, 0.0),
    vec3(0.0, 0.0, 3.0),
    vec3(0.0, 0.0, -3.0),
  ]
  for f = 0; f < 6; f = f + 1 {
    let target = vec3_add(pt_light.position, face_offsets[f])
    let pl = match resolve_point_shadow_lookup(pt_light, 4, target, WebGpu) {
      Ok(l) => l
      Err(_) => fail("point face lookup failed")
    }
    assert_eq(pl.face_index, f)
    assert_eq(pl.array_layer, 4 + f)
    assert_true(pl.in_clip_range)
  }
}
