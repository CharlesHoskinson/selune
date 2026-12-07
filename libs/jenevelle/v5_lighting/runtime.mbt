///|
/// Production Wave 2 lighting & shadow runtime for `hoskinson/jenevelle/v5_lighting`
/// (`SWB5-021`..`SWB5-029`, `WD-SF-008`).
///
/// Directly delegates byte-budget and write-slice ownership/disjointness admission
/// to `hoskinson/jenevelle/v5_proofs::fits_byte_budget` and
/// `hoskinson/jenevelle/v5_proofs::owns_disjoint_slice`.

///|
/// Convert a `Bytes` buffer into lowercase hexadecimal string for ABI vector checks.
pub fn bytes_to_hex(bytes : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i].to_int()
    let hi = (b >> 4) & 0xF
    let lo = b & 0xF
    sb.write_char(digits[hi].to_int().unsafe_to_char())
    sb.write_char(digits[lo].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Admit an arbitrary set of buffer/atlas write-slice claims against `byte_limit`
/// under `active_generation`, delegating EXCLUSIVELY to `v5_proofs::fits_byte_budget`
/// and `v5_proofs::owns_disjoint_slice` (`SWB5-023`, `SWB5-027`, `SWB5-028`, `WD-SF-008`).
pub fn admit_write_slice_claims(
  active_generation : Int,
  claims : Array[WriteSliceClaim],
  byte_limit : Int,
) -> Result[Int, LightingError] {
  let mut total_bytes = 0
  for i = 0; i < claims.length(); i = i + 1 {
    let ci = claims[i]
    if !@v5_proofs.fits_byte_budget(total_bytes, ci.length, byte_limit) {
      return Err(ByteBudgetExceeded(total_bytes, ci.length, byte_limit))
    }
    total_bytes = total_bytes + ci.length
    if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      ci.owner_generation,
      active_generation,
      ci.offset,
      ci.length,
      byte_limit,
      1,
      byte_limit + 1,
    ) {
      return Err(SliceOwnershipViolation(i, ci.offset))
    }
    for j = 0; j < i; j = j + 1 {
      let cj = claims[j]
      if !@v5_proofs.owns_disjoint_slice(
        active_generation,
        cj.owner_generation,
        ci.owner_generation,
        cj.offset,
        cj.length,
        ci.offset,
        ci.length,
        byte_limit,
      ) {
        return Err(SliceOwnershipViolation(j, i))
      }
    }
  }
  Ok(total_bytes)
}

///|
/// Bind validated `ShadowPlan` base array layers into `LightList` records and
/// repack the canonical 32 B header + 80 B light records with `shadow_layer_count`
/// (`SWB5-023`, `SWB5-027`, `SWB5-028`, `WD-SF-008`).
pub fn bind_shadow_slots_to_light_list(
  light_list : LightList,
  shadow_plan : ShadowPlan,
  budget : LightBudgetProfile,
) -> Result[LightList, LightingError] {
  match validate_shadow_plan(shadow_plan) {
    Ok(_) => ()
    Err(_) =>
      return Err(
        SliceOwnershipViolation(
          light_list.active_generation,
          shadow_plan.active_generation,
        ),
      )
  }
  let active_gen = shadow_plan.active_generation
  if !@v5_proofs.fits_byte_budget(
    0,
    light_list.total_upload_bytes,
    budget.max_ubo_bytes,
  ) ||
    !@v5_proofs.fits_byte_budget(
      0,
      light_list.total_upload_bytes,
      budget.max_allocation_bytes,
    ) {
    return Err(
      ByteBudgetExceeded(0, light_list.total_upload_bytes, budget.max_ubo_bytes),
    )
  }
  let rebound : Array[SelectedLight] = []
  let take_count = light_list.selected.length()
  let buf = Array::make(light_list.total_upload_bytes, b'\x00')
  put_u32_le(buf, 0, take_count.reinterpret_as_uint())
  put_u32_le(buf, 4, light_list.overflow_count.reinterpret_as_uint())
  put_u32_le(buf, 8, shadow_plan.total_layers.reinterpret_as_uint())
  put_u32_le(buf, 12, 0U)
  put_f32_le(buf, 16, light_list.ambient_sum_linear.x)
  put_f32_le(buf, 20, light_list.ambient_sum_linear.y)
  put_f32_le(buf, 24, light_list.ambient_sum_linear.z)
  put_f32_le(buf, 28, 0.0)
  for i = 0; i < take_count; i = i + 1 {
    let item = light_list.selected[i]
    let lid = item.light.stable_id()
    let mut assigned_slot = SHADOW_SLOT_NONE
    for p = 0; p < shadow_plan.passes.length(); p = p + 1 {
      if shadow_plan.passes[p].light_stable_id == lid {
        assigned_slot = shadow_plan.passes[p].target_layer.reinterpret_as_uint()
        break
      }
    }
    let off_i = LIGHT_HEADER_BYTES + i * LIGHT_RECORD_BYTES
    if !@v5_proofs.owns_disjoint_slice(
      active_gen,
      light_list.owner_generation,
      light_list.owner_generation,
      0,
      LIGHT_HEADER_BYTES,
      off_i,
      LIGHT_RECORD_BYTES,
      light_list.total_upload_bytes,
    ) {
      return Err(SliceOwnershipViolation(0, off_i))
    }
    let updated : SelectedLight = { ..item, shadow_slot: assigned_slot }
    rebound.push(updated)
    let rec = match pack_light_record_80b(updated.light, assigned_slot) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    for b = 0; b < LIGHT_RECORD_BYTES; b = b + 1 {
      buf[off_i + b] = rec[b]
    }
  }
  Ok({
    ..light_list,
    active_generation: active_gen,
    selected: rebound,
    packed_upload: Bytes::from_array(buf),
  })
}

///|
/// Evaluate full scene-linear lighting at a shading surface point (`SWB5-021`, `SWB5-022`).
/// `shadow_visibilities` maps selected light index to shadow visibility `[0, 1]`
/// (empty array treats all direct lights as unshadowed `1.0`).
/// Ambient and hemisphere diffuse fill remain strictly additive and independent
/// of direct punctual irradiance.
pub fn evaluate_scene_lighting_at_surface(
  light_list : LightList,
  surface_pos : Vec3,
  surface_normal : Vec3,
  shadow_visibilities : Array[Double],
) -> Result[SurfaceLightingResult, LightingError] {
  if !vec3_is_finite(surface_pos) {
    return Err(NonFiniteInput("surface_pos"))
  }
  let n = match vec3_normalize(surface_normal) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut direct = vec3_zero()
  let mut ambient = vec3_zero()
  let mut hemi = vec3_zero()
  for i = 0; i < light_list.selected.length(); i = i + 1 {
    let vis = if i < shadow_visibilities.length() {
      let v = shadow_visibilities[i]
      if !double_is_finite(v) {
        return Err(NonFiniteInput("shadow_visibility"))
      }
      clamp01(v)
    } else {
      1.0
    }
    match light_list.selected[i].light {
      Directional(l) => {
        let irr = match evaluate_directional_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let emit_dir = match vec3_normalize(l.emission_direction) {
          Ok(d) => d
          Err(e) => return Err(e)
        }
        let to_light = vec3_scale(emit_dir, -1.0)
        let ndotl = clamp01(vec3_dot(n, to_light))
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Point(l) => {
        let irr = match evaluate_point_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let to_light_raw = vec3_sub(l.position, surface_pos)
        let dist = vec3_length(to_light_raw)
        let ndotl = if dist > 1.0e-12 {
          clamp01(vec3_dot(n, vec3_scale(to_light_raw, 1.0 / dist)))
        } else {
          1.0
        }
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Spot(l) => {
        let irr = match evaluate_spot_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let to_light_raw = vec3_sub(l.position, surface_pos)
        let dist = vec3_length(to_light_raw)
        let ndotl = if dist > 1.0e-12 {
          clamp01(vec3_dot(n, vec3_scale(to_light_raw, 1.0 / dist)))
        } else {
          1.0
        }
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Ambient(l) => {
        let fill = match evaluate_ambient_fill(l) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        ambient = vec3_add(ambient, fill)
      }
      Hemisphere(l) => {
        let fill = match evaluate_hemisphere_fill(l, n) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        hemi = vec3_add(hemi, fill)
      }
    }
  }
  let total = vec3_add(direct, vec3_add(ambient, hemi))
  Ok({
    direct_punctual_linear: direct,
    ambient_fill_linear: ambient,
    hemisphere_fill_linear: hemi,
    total_linear: total,
  })
}

///|
/// Transform an `Aabb` by a 4x4 affine matrix, computing the conservative enclosing
/// axis-aligned bounds of all 8 transformed corners (`SWB5-024`, `SWB5-025`).
pub fn transform_aabb_by_mat4(
  aabb : Aabb,
  mat : Mat4,
) -> Result[Aabb, LightingError] {
  if !aabb_is_valid(aabb) || mat.m.length() != 16 {
    return Err(InvalidRange("invalid aabb or mat4"))
  }
  for k = 0; k < 16; k = k + 1 {
    if !double_is_finite(mat.m[k]) {
      return Err(NonFiniteInput("mat4"))
    }
  }
  let xs = [aabb.min.x, aabb.max.x]
  let ys = [aabb.min.y, aabb.max.y]
  let zs = [aabb.min.z, aabb.max.z]
  let mut initialized = false
  let mut min_x = 0.0
  let mut min_y = 0.0
  let mut min_z = 0.0
  let mut max_x = 0.0
  let mut max_y = 0.0
  let mut max_z = 0.0
  for ix = 0; ix < 2; ix = ix + 1 {
    for iy = 0; iy < 2; iy = iy + 1 {
      for iz = 0; iz < 2; iz = iz + 1 {
        let p = mat4_transform_vec4(mat, {
          x: xs[ix],
          y: ys[iy],
          z: zs[iz],
          w: 1.0,
        })
        let inv_w = if p.w.abs() > 1.0e-12 { 1.0 / p.w } else { 1.0 }
        let px = p.x * inv_w
        let py = p.y * inv_w
        let pz = p.z * inv_w
        if !initialized {
          min_x = px
          max_x = px
          min_y = py
          max_y = py
          min_z = pz
          max_z = pz
          initialized = true
        } else {
          if px < min_x { min_x = px }
          if px > max_x { max_x = px }
          if py < min_y { min_y = py }
          if py > max_y { max_y = py }
          if pz < min_z { min_z = pz }
          if pz > max_z { max_z = pz }
        }
      }
    }
  }
  Ok({ min: vec3(min_x, min_y, min_z), max: vec3(max_x, max_y, max_z) })
}

///|
/// Build a current-frame skinned `ShadowCasterDesc` by evaluating its current-pose
/// bone palette bounds and enforcing exact rational sample equality (`SWB5-024`).
pub fn build_skinned_caster_at_pose(
  input : SkinnedCasterPoseInput,
  active_sample_num : Int,
  active_sample_den : Int,
) -> Result[ShadowCasterDesc, LightingError] {
  if active_sample_den <= 0 ||
    active_sample_num < 0 ||
    input.pose_sample_den <= 0 ||
    input.pose_sample_num < 0 {
    return Err(InvalidPoseSample("invalid rational sample denominator/numerator"))
  }
  if input.pose_sample_num.to_int64() * active_sample_den.to_int64() !=
    active_sample_num.to_int64() * input.pose_sample_den.to_int64() {
    return Err(
      InvalidPoseSample("skinned bone palette sample does not match active frame"),
    )
  }
  if input.bone_matrices.length() == 0 {
    return Err(InvalidRange("skinned caster requires at least one bone matrix"))
  }
  if input.alpha_mask_enabled &&
    (!double_is_finite(input.alpha_cutoff) ||
    input.alpha_cutoff < 0.0 ||
    input.alpha_cutoff > 1.0) {
    return Err(InvalidRange("alpha_cutoff must be in [0, 1]"))
  }
  let mut union_bounds = match
    transform_aabb_by_mat4(input.bind_bounds, input.bone_matrices[0]) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  for i = 1; i < input.bone_matrices.length(); i = i + 1 {
    let bone_box = match
      transform_aabb_by_mat4(input.bind_bounds, input.bone_matrices[i]) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    union_bounds = aabb_union(union_bounds, bone_box)
  }
  Ok({
    caster_id: input.caster_id,
    is_skinned: true,
    pose_sample_num: input.pose_sample_num,
    pose_sample_den: input.pose_sample_den,
    alpha_mask_enabled: input.alpha_mask_enabled,
    alpha_cutoff: input.alpha_cutoff,
    world_bounds: union_bounds,
  })
}

///|
/// Measure whether an animated skinned caster's current-pose world bounds diverge
/// from static bind-pose bounds by at least `min_delta` (`SWB5-024`).
pub fn detect_skinned_pose_divergence(
  bind_caster : ShadowCasterDesc,
  posed_caster : ShadowCasterDesc,
  min_delta : Double,
) -> Bool {
  let d_min_x = (posed_caster.world_bounds.min.x - bind_caster.world_bounds.min.x).abs()
  let d_min_y = (posed_caster.world_bounds.min.y - bind_caster.world_bounds.min.y).abs()
  let d_min_z = (posed_caster.world_bounds.min.z - bind_caster.world_bounds.min.z).abs()
  let d_max_x = (posed_caster.world_bounds.max.x - bind_caster.world_bounds.max.x).abs()
  let d_max_y = (posed_caster.world_bounds.max.y - bind_caster.world_bounds.max.y).abs()
  let d_max_z = (posed_caster.world_bounds.max.z - bind_caster.world_bounds.max.z).abs()
  let mut max_d = d_min_x
  if d_min_y > max_d { max_d = d_min_y }
  if d_min_z > max_d { max_d = d_min_z }
  if d_max_x > max_d { max_d = d_max_x }
  if d_max_y > max_d { max_d = d_max_y }
  if d_max_z > max_d { max_d = d_max_z }
  max_d >= min_delta
}

///|
/// Compute the 8 world-space corners of a perspective camera sub-frustum slice
/// `[split_near, split_far]` (`SWB5-025`).
pub fn compute_perspective_frustum_corners(
  camera : CameraPose,
  split_near : Double,
  split_far : Double,
) -> Result[FixedArray[Vec3], LightingError] {
  if !double_is_finite(camera.fov_y_rad) ||
    !double_is_finite(camera.aspect) ||
    !double_is_finite(split_near) ||
    !double_is_finite(split_far) {
    return Err(NonFiniteInput("CameraPose"))
  }
  if camera.fov_y_rad <= 0.0 ||
    camera.fov_y_rad >= PI ||
    camera.aspect <= 0.0 ||
    split_near <= 0.0 ||
    split_far <= split_near {
    return Err(InvalidRange("invalid camera frustum slice"))
  }
  let forward = match vec3_normalize(vec3_sub(camera.target, camera.eye)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let up_n = match vec3_normalize(camera.up) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let right = match vec3_normalize(vec3_cross(forward, up_n)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let true_up = vec3_cross(right, forward)
  let tan_half = @math.tan(camera.fov_y_rad * 0.5)
  let nh = split_near * tan_half
  let nw = nh * camera.aspect
  let fh = split_far * tan_half
  let fw = fh * camera.aspect
  let nc = vec3_add(camera.eye, vec3_scale(forward, split_near))
  let fc = vec3_add(camera.eye, vec3_scale(forward, split_far))
  let corners : FixedArray[Vec3] = [
    vec3_add(nc, vec3_add(vec3_scale(true_up, nh), vec3_scale(right, nw))),
    vec3_add(nc, vec3_add(vec3_scale(true_up, -nh), vec3_scale(right, nw))),
    vec3_add(nc, vec3_add(vec3_scale(true_up, -nh), vec3_scale(right, -nw))),
    vec3_add(nc, vec3_add(vec3_scale(true_up, nh), vec3_scale(right, -nw))),
    vec3_add(fc, vec3_add(vec3_scale(true_up, fh), vec3_scale(right, fw))),
    vec3_add(fc, vec3_add(vec3_scale(true_up, -fh), vec3_scale(right, fw))),
    vec3_add(fc, vec3_add(vec3_scale(true_up, -fh), vec3_scale(right, -fw))),
    vec3_add(fc, vec3_add(vec3_scale(true_up, fh), vec3_scale(right, -fw))),
  ]
  Ok(corners)
}

///|
/// Fit all configured CSM cascades for an active `CameraPose`, projecting camera
/// frustum corners and visible casters into light space and producing texel-snapped
/// backend-specific orthographic matrices (`SWB5-025`).
pub fn fit_csm_cascades_for_camera(
  profile : CsmProfile,
  camera : CameraPose,
  light_dir : Vec3,
  casters : Array[ShadowCasterDesc],
  backend : GraphicsBackend,
) -> Result[Array[CascadeFit], LightingError] {
  let effective_profile : CsmProfile = {
    ..profile,
    camera_near: camera.near,
    camera_far: camera.far,
  }
  let splits = match compute_csm_breaks(effective_profile) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let dir = match vec3_normalize(light_dir) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let up_ref = if dir.y.abs() > 0.99 {
    vec3(0.0, 0.0, 1.0)
  } else {
    vec3(0.0, 1.0, 0.0)
  }
  let light_basis_view = match mat4_look_at(vec3_zero(), dir, up_ref) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let mut casters_light_opt : Aabb? = None
  for i = 0; i < casters.length(); i = i + 1 {
    let cb = match
      transform_aabb_by_mat4(casters[i].world_bounds, light_basis_view) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    casters_light_opt = match casters_light_opt {
      None => Some(cb)
      Some(prev) => Some(aabb_union(prev, cb))
    }
  }
  let fits : Array[CascadeFit] = []
  for i = 0; i < splits.length(); i = i + 1 {
    let split = splits[i]
    let corners = match
      compute_perspective_frustum_corners(
        camera,
        split.near_distance,
        split.far_distance,
      ) {
      Ok(cs) => cs
      Err(e) => return Err(e)
    }
    let p0 = mat4_transform_vec4(light_basis_view, {
      x: corners[0].x,
      y: corners[0].y,
      z: corners[0].z,
      w: 1.0,
    })
    let mut min_x = p0.x
    let mut max_x = p0.x
    let mut min_y = p0.y
    let mut max_y = p0.y
    let mut min_z = p0.z
    let mut max_z = p0.z
    for k = 1; k < 8; k = k + 1 {
      let pk = mat4_transform_vec4(light_basis_view, {
        x: corners[k].x,
        y: corners[k].y,
        z: corners[k].z,
        w: 1.0,
      })
      if pk.x < min_x { min_x = pk.x }
      if pk.x > max_x { max_x = pk.x }
      if pk.y < min_y { min_y = pk.y }
      if pk.y > max_y { max_y = pk.y }
      if pk.z < min_z { min_z = pk.z }
      if pk.z > max_z { max_z = pk.z }
    }
    let recv_light : Aabb = {
      min: vec3(min_x, min_y, min_z),
      max: vec3(max_x, max_y, max_z),
    }
    let caster_light = match casters_light_opt {
      Some(cb) => aabb_union(recv_light, cb)
      None => recv_light
    }
    let fit = match
      fit_csm_cascade(
        effective_profile,
        split,
        dir,
        recv_light,
        caster_light,
        backend,
      ) {
      Ok(f) => f
      Err(e) => return Err(e)
    }
    fits.push(fit)
  }
  Ok(fits)
}

///|
/// Quantize a `[0, 1]` shadow depth sample to the exact numeric resolution of
/// `ShadowDepthFormat` (`depth32float`, `DEPTH_COMPONENT24`, `depth24plus`, `depth16unorm`).
pub fn quantize_depth_for_format(
  depth : Double,
  format : ShadowDepthFormat,
) -> Double {
  let d = clamp01(depth)
  match format {
    Depth32Float => canonical_f32(d).to_double()
    DepthComponent24 | Depth24Plus => {
      let scale = 16777215.0 // 2^24 - 1
      (d * scale + 0.5).floor() / scale
    }
    Depth16Unorm => {
      let scale = 65535.0 // 2^16 - 1
      (d * scale + 0.5).floor() / scale
    }
  }
}

///|
/// Evaluate the pinned 9-tap fixed 3x3 PCF filter with separated constant depth bias
/// and slope normal-offset bias against a `ShadowDepthMap` (`SWB5-026`).
pub fn evaluate_shadow_pcf_3x3(
  depth_map : ShadowDepthMap,
  uv_u : Double,
  uv_v_canonical : Double,
  receiver_depth : Double,
  ndotl : Double,
  world_texel_size : Double,
  profile : ShadowBiasProfile,
) -> Result[Double, LightingError] {
  if depth_map.width <= 0 ||
    depth_map.height <= 0 ||
    depth_map.depths.length() != depth_map.width * depth_map.height {
    return Err(InvalidRange("invalid ShadowDepthMap dimensions"))
  }
  if !double_is_finite(uv_u) ||
    !double_is_finite(uv_v_canonical) ||
    !double_is_finite(receiver_depth) {
    return Err(NonFiniteInput("evaluate_shadow_pcf_3x3"))
  }
  let (depth_bias, normal_offset_world) = match
    compute_effective_shadow_bias(profile, ndotl, world_texel_size) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Convert normal offset in world units into conservative depth bias shift.
  let effective_ref_depth = receiver_depth - depth_bias - normal_offset_world * 0.05
  let v_sample = sample_rt_v_for_backend(uv_v_canonical, depth_map.backend)
  let texel_u = 1.0 / depth_map.width.to_double()
  let texel_v = 1.0 / depth_map.height.to_double()
  let taps = profile.pcf_kernel.taps
  let mut visibility_sum = 0.0
  for i = 0; i < taps.length(); i = i + 1 {
    let tap = taps[i]
    let su = clamp01(uv_u + tap.dx * texel_u)
    let sv = clamp01(v_sample + tap.dy * texel_v)
    let px_raw = (su * depth_map.width.to_double()).floor().to_int()
    let py_raw = (sv * depth_map.height.to_double()).floor().to_int()
    let px = if px_raw < 0 {
      0
    } else if px_raw >= depth_map.width {
      depth_map.width - 1
    } else {
      px_raw
    }
    let py = if py_raw < 0 {
      0
    } else if py_raw >= depth_map.height {
      depth_map.height - 1
    } else {
      py_raw
    }
    let stored_depth = quantize_depth_for_format(
      depth_map.depths[py * depth_map.width + px],
      depth_map.depth_format,
    )
    // Forward-Z less-equal shadow comparison (lit when effective_ref_depth <= stored_depth).
    let lit = if effective_ref_depth <= stored_depth { 1.0 } else { 0.0 }
    visibility_sum = visibility_sum + lit * tap.weight
  }
  Ok(clamp01(visibility_sum))
}

///|
/// Resolve a point-light world position into the exact comparison-sampled
/// cubemap shadow depth array layer (unit 14), canonical/backend sampler UV,
/// and `[0, 1]` comparison depth (`SWB5-029`).
pub fn resolve_point_shadow_lookup(
  light : PointLight,
  shadow_base_layer : Int,
  world_pos : Vec3,
  backend : GraphicsBackend,
) -> Result[PointShadowLookup, LightingError] {
  if shadow_base_layer < 0 {
    return Err(InvalidRange("shadow_base_layer must be >= 0"))
  }
  let cube = match build_point_cube_projection(light, backend) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let rel = vec3_sub(world_pos, light.position)
  let (face, s, t) = match project_direction_to_cube_face(rel) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let face_idx = face.index()
  let fp = cube.faces[face_idx]
  let vp = mat4_mul(fp.projection_matrix, fp.view_matrix)
  let clip = mat4_transform_vec4(vp, {
    x: world_pos.x,
    y: world_pos.y,
    z: world_pos.z,
    w: 1.0,
  })
  let ndc_z = if clip.w.abs() > 1.0e-12 { clip.z / clip.w } else { 2.0 }
  let (compare_depth, in_clip_range) = match backend {
    WebGpu => (ndc_z, ndc_z >= 0.0 && ndc_z <= 1.0)
    WebGl2 => (0.5 * ndc_z + 0.5, ndc_z >= -1.0 && ndc_z <= 1.0)
  }
  let (u, v_canonical) = canonical_rt_uv(s, t)
  let v_sample = sample_rt_v_for_backend(v_canonical, backend)
  Ok({
    light_stable_id: light.stable_id,
    face,
    face_index: face_idx,
    array_layer: shadow_base_layer + face_idx,
    shadow_array_texture_unit: SHADOW_ARRAY_TEXTURE_UNIT,
    u,
    v_canonical,
    v_sample,
    compare_depth,
    in_clip_range,
    backend,
  })
}

///|
/// Resolve a spot-light world position into the exact comparison-sampled
/// shadow depth array layer (unit 14), canonical/backend sampler UV,
/// and `[0, 1]` comparison depth (`SWB5-029`).
pub fn resolve_spot_shadow_lookup(
  light : SpotLight,
  shadow_layer : Int,
  world_pos : Vec3,
  backend : GraphicsBackend,
) -> Result[SpotShadowLookup, LightingError] {
  if shadow_layer < 0 {
    return Err(InvalidRange("shadow_layer must be >= 0"))
  }
  let proj = match build_spot_shadow_projection(light, backend) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let vp = mat4_mul(proj.projection_matrix, proj.view_matrix)
  let clip = mat4_transform_vec4(vp, {
    x: world_pos.x,
    y: world_pos.y,
    z: world_pos.z,
    w: 1.0,
  })
  if clip.w <= 1.0e-12 {
    return Ok({
      light_stable_id: light.stable_id,
      array_layer: shadow_layer,
      shadow_array_texture_unit: SHADOW_ARRAY_TEXTURE_UNIT,
      u: 0.0,
      v_canonical: 0.0,
      v_sample: 0.0,
      compare_depth: 1.0,
      in_frustum: false,
      backend,
    })
  }
  let ndc_x = clip.x / clip.w
  let ndc_y = clip.y / clip.w
  let ndc_z = clip.z / clip.w
  let u = 0.5 * ndc_x + 0.5
  let v_canonical = 0.5 * (1.0 - ndc_y)
  let v_sample = sample_rt_v_for_backend(v_canonical, backend)
  let (compare_depth, z_ok) = match backend {
    WebGpu => (ndc_z, ndc_z >= 0.0 && ndc_z <= 1.0)
    WebGl2 => (0.5 * ndc_z + 0.5, ndc_z >= -1.0 && ndc_z <= 1.0)
  }
  let in_frustum = ndc_x >= -1.0 &&
    ndc_x <= 1.0 &&
    ndc_y >= -1.0 &&
    ndc_y <= 1.0 &&
    z_ok
  Ok({
    light_stable_id: light.stable_id,
    array_layer: shadow_layer,
    shadow_array_texture_unit: SHADOW_ARRAY_TEXTURE_UNIT,
    u,
    v_canonical,
    v_sample,
    compare_depth,
    in_frustum,
    backend,
  })
}
