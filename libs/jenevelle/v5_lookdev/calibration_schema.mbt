///|
/// Frozen Wave 1 lookdev identity pairing, metric validation, six-pair
/// reference-derived calibration (`T0/T1`, `B0/B1`, `T0/B0`, `T0/B1`, `T1/B0`,
/// `T1/B1`), midpoint threshold `(P + N) / 2` with `P < N` guard, SPEC-R2-M01
/// zero-unmapped-ROI coverage verification, and canonical JSON encoders.

///|
fn is_nonempty_str(s : String) -> Bool {
  s.length() > 0
}

///|
fn abs_double(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
pub fn validate_ssim_profile(
  profile : SsimKernelProfile,
) -> Result[Unit, LookdevError] {
  if profile.window_size < 3 || profile.window_size % 2 == 0 {
    return Err(
      InvalidSsimProfile(
        "window_size must be an odd integer >= 3, got " +
        profile.window_size.to_string(),
      ),
    )
  }
  if !is_finite_double(profile.sigma) || profile.sigma <= 0.0 {
    return Err(InvalidSsimProfile("sigma must be finite and > 0"))
  }
  if !is_finite_double(profile.k1) || profile.k1 <= 0.0 {
    return Err(InvalidSsimProfile("k1 must be finite and > 0"))
  }
  if !is_finite_double(profile.k2) || profile.k2 <= 0.0 {
    return Err(InvalidSsimProfile("k2 must be finite and > 0"))
  }
  if !is_finite_double(profile.dynamic_range_l) ||
    abs_double(profile.dynamic_range_l - 1.0) > 1.0e-9 {
    return Err(
      InvalidSsimProfile(
        "dynamic_range_l must be 1.0 for normalized display luminance",
      ),
    )
  }
  if !is_finite_double(profile.luma_r) ||
    !is_finite_double(profile.luma_g) ||
    !is_finite_double(profile.luma_b) ||
    profile.luma_r < 0.0 ||
    profile.luma_g < 0.0 ||
    profile.luma_b < 0.0 {
    return Err(InvalidSsimProfile("luminance weights must be finite and >= 0"))
  }
  let weight_sum = profile.luma_r + profile.luma_g + profile.luma_b
  if abs_double(weight_sum - 1.0) > 1.0e-6 {
    return Err(
      InvalidSsimProfile("luminance weights must sum to 1.0 within 1e-6"),
    )
  }
  if profile.auto_exposure_allowed {
    return Err(
      InvalidSsimProfile(
        "automatic exposure fitting is forbidden in lookdev comparison",
      ),
    )
  }
  if profile.geometric_registration_allowed {
    return Err(
      InvalidSsimProfile(
        "geometric registration fitting is forbidden in lookdev comparison",
      ),
    )
  }
  Ok(())
}

///|
pub fn validate_camera_transform(
  cam : CameraTransform,
) -> Result[Unit, LookdevError] {
  if cam.matrix_col_major.length() != 16 {
    return Err(
      InvalidIdentityField(
        "camera_transform.matrix_col_major",
        "must contain exactly 16 elements",
      ),
    )
  }
  for i = 0; i < 16; i = i + 1 {
    if !is_finite_double(cam.matrix_col_major[i]) {
      return Err(
        InvalidIdentityField(
          "camera_transform.matrix_col_major",
          "element at index " + i.to_string() + " is non-finite",
        ),
      )
    }
  }
  if cam.projection_kind != "perspective" &&
    cam.projection_kind != "orthographic" {
    return Err(
      InvalidIdentityField(
        "camera_transform.projection_kind",
        "must be perspective or orthographic",
      ),
    )
  }
  if !is_finite_double(cam.yfov_deg) {
    return Err(
      InvalidIdentityField("camera_transform.yfov_deg", "must be finite"),
    )
  }
  if cam.projection_kind == "perspective" &&
    (cam.yfov_deg <= 0.0 || cam.yfov_deg >= 180.0) {
    return Err(
      InvalidIdentityField(
        "camera_transform.yfov_deg",
        "perspective yfov_deg must lie in (0, 180)",
      ),
    )
  }
  if cam.projection_kind == "orthographic" && cam.yfov_deg < 0.0 {
    return Err(
      InvalidIdentityField(
        "camera_transform.yfov_deg",
        "orthographic yfov_deg must be >= 0",
      ),
    )
  }
  if !is_finite_double(cam.near_m) || cam.near_m <= 0.0 {
    return Err(
      InvalidIdentityField("camera_transform.near_m", "must be finite and > 0"),
    )
  }
  if !is_finite_double(cam.far_m) || cam.far_m <= cam.near_m {
    return Err(
      InvalidIdentityField(
        "camera_transform.far_m",
        "must be finite and > near_m",
      ),
    )
  }
  if !is_nonempty_str(cam.transform_digest) {
    return Err(
      InvalidIdentityField(
        "camera_transform.transform_digest",
        "must be non-empty",
      ),
    )
  }
  Ok(())
}

///|
pub fn camera_transforms_equal(
  a : CameraTransform,
  b : CameraTransform,
) -> Bool {
  if a.matrix_col_major.length() != 16 || b.matrix_col_major.length() != 16 {
    return false
  }
  for i = 0; i < 16; i = i + 1 {
    if a.matrix_col_major[i] != b.matrix_col_major[i] {
      return false
    }
  }
  a.yfov_deg == b.yfov_deg &&
  a.near_m == b.near_m &&
  a.far_m == b.far_m &&
  a.projection_kind == b.projection_kind &&
  a.transform_digest == b.transform_digest
}

///|
pub fn validate_capture_identity(
  id : LookdevCaptureIdentity,
) -> Result[Unit, LookdevError] {
  if !is_nonempty_str(id.scene_asset_digest) {
    return Err(InvalidIdentityField("scene_asset_digest", "must be non-empty"))
  }
  if !is_nonempty_str(id.renderer_profile_digest) {
    return Err(
      InvalidIdentityField("renderer_profile_digest", "must be non-empty"),
    )
  }
  if !is_nonempty_str(id.fixture_digest) {
    return Err(InvalidIdentityField("fixture_digest", "must be non-empty"))
  }
  if !is_nonempty_str(id.mask_digest) {
    return Err(InvalidIdentityField("mask_digest", "must be non-empty"))
  }
  if !is_nonempty_str(id.clip_id) {
    return Err(InvalidIdentityField("clip_id", "must be non-empty"))
  }
  if !id.rational_sample.is_valid() {
    return Err(
      InvalidIdentityField(
        "rational_sample",
        "numerator must be >= 0 and denominator must be > 0",
      ),
    )
  }
  match validate_camera_transform(id.camera_transform) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !id.resolution.is_valid() {
    return Err(
      InvalidIdentityField("resolution", "width and height must be > 0"),
    )
  }
  if !is_nonempty_str(id.hdr_env_digest) {
    return Err(InvalidIdentityField("hdr_env_digest", "must be non-empty"))
  }
  if !is_nonempty_str(id.lighting_setup_digest) {
    return Err(
      InvalidIdentityField("lighting_setup_digest", "must be non-empty"),
    )
  }
  if !is_finite_double(id.exposure_ev) {
    return Err(InvalidIdentityField("exposure_ev", "must be finite"))
  }
  Ok(())
}

///|
pub fn validate_capture_record(
  rec : LookdevCaptureRecord,
) -> Result[Unit, LookdevError] {
  if !is_nonempty_str(rec.capture_id) {
    return Err(InvalidIdentityField("capture_id", "must be non-empty"))
  }
  if !is_nonempty_str(rec.renderer_version) {
    return Err(InvalidIdentityField("renderer_version", "must be non-empty"))
  }
  if !is_nonempty_str(rec.renderer_build_hash) {
    return Err(InvalidIdentityField("renderer_build_hash", "must be non-empty"))
  }
  if !is_nonempty_str(rec.scene_linear_output_sha256) {
    return Err(
      InvalidIdentityField("scene_linear_output_sha256", "must be non-empty"),
    )
  }
  if !is_nonempty_str(rec.display_encoded_output_sha256) {
    return Err(
      InvalidIdentityField(
        "display_encoded_output_sha256",
        "must be non-empty",
      ),
    )
  }
  if rec.scene_linear_output_sha256 == rec.display_encoded_output_sha256 {
    return Err(
      InvalidIdentityField(
        "scene_linear_output_sha256",
        "scene-linear and display-encoded output digests must remain distinct",
      ),
    )
  }
  match rec.role {
    BlenderClean0 | BlenderClean1 =>
      match rec.engine {
        None =>
          return Err(
            InvalidCaptureRole(
              "Blender reference capture must declare Cycles or Eevee engine",
            ),
          )
        Some(_) => ()
      }
    ThreeJsClean0 | ThreeJsClean1 | ThreeJsFault(_) | Candidate =>
      match rec.engine {
        Some(_) =>
          return Err(
            InvalidCaptureRole(
              "Non-Blender capture must not declare a Blender reference engine",
            ),
          )
        None => ()
      }
  }
  validate_capture_identity(rec.identity)
}

///|
fn fnv1a_u31(s : String) -> Int {
  let mut h : UInt = 2166136261U
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_uint()
    h = (h ^ cu) * 16777619U
  }
  (h & 0x7FFFFFFEU).reinterpret_as_int()
}

///|
fn fnv1a_pos_i31(s : String) -> Int {
  if s.length() == 0 {
    0
  } else {
    let raw = fnv1a_u31(s)
    if raw <= 0 || raw >= 2147483645 {
      1 + raw % 2147483644
    } else {
      raw
    }
  }
}

///|
fn fnv1a_nonneg_i31(s : String) -> Int {
  if s.length() == 0 {
    -1
  } else {
    let raw = fnv1a_u31(s)
    if raw < 0 || raw >= 2147483645 {
      raw % 2147483644
    } else {
      raw
    }
  }
}

///|
fn bump_distinct_pos(v : Int) -> Int {
  if v >= 2147483645 || v < 1 {
    1
  } else {
    v + 1
  }
}

///|
fn bump_distinct_nonneg(v : Int) -> Int {
  if v >= 2147483645 || v < 0 {
    0
  } else {
    v + 1
  }
}

///|
fn encode_fixture_mask_canon(id : LookdevCaptureIdentity) -> String {
  id.fixture_digest + "\u001f" + id.mask_digest
}

///|
fn encode_scene_setup_canon(id : LookdevCaptureIdentity) -> String {
  let buf = StringBuilder()
  let cam = id.camera_transform
  for i = 0; i < cam.matrix_col_major.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    buf.write_string(cam.matrix_col_major[i].to_string())
  }
  buf.write_string("\u001f")
  buf.write_string(cam.yfov_deg.to_string())
  buf.write_string("\u001f")
  buf.write_string(cam.near_m.to_string())
  buf.write_string("\u001f")
  buf.write_string(cam.far_m.to_string())
  buf.write_string("\u001f")
  buf.write_string(cam.projection_kind)
  buf.write_string("\u001f")
  buf.write_string(cam.transform_digest)
  buf.write_string("\u001f")
  buf.write_string(id.resolution.width.to_string())
  buf.write_string("x")
  buf.write_string(id.resolution.height.to_string())
  buf.write_string("\u001f")
  buf.write_string(id.hdr_env_digest)
  buf.write_string("\u001f")
  buf.write_string(id.lighting_setup_digest)
  buf.write_string("\u001f")
  buf.write_string(id.exposure_ev.to_string())
  buf.to_string()
}

///|
fn encode_color_profile_canon(id : LookdevCaptureIdentity) -> String {
  id.output_primaries.to_wire_string() +
  "\u001f" +
  id.transfer_function.to_wire_string() +
  "\u001f" +
  id.tonemapper.to_wire_string()
}

///|
/// Normalizes one 14-field `LookdevCaptureIdentity` into the 8-slot integer
/// tuple consumed by proved kernel `v5_proofs::capture_identity_equal`.
pub fn normalize_capture_identity_key(
  id : LookdevCaptureIdentity,
) -> NormalizedCaptureIdentityKey {
  let (sample_num, sample_den) = match id.rational_sample.canonicalize() {
    Some(c) =>
      if c.num >= 0L &&
        c.num <= 2147483647L &&
        c.den >= 1L &&
        c.den <= 2147483647L {
        (c.num.to_int(), c.den.to_int())
      } else {
        (-1, 0)
      }
    None => (-1, 0)
  }
  {
    asset_id: fnv1a_pos_i31(id.scene_asset_digest),
    profile_id: fnv1a_pos_i31(id.renderer_profile_digest),
    fixture_id: fnv1a_pos_i31(encode_fixture_mask_canon(id)),
    clip_id: fnv1a_nonneg_i31(id.clip_id),
    sample_num,
    sample_den,
    scene_setup_id: fnv1a_pos_i31(encode_scene_setup_canon(id)),
    color_profile_id: fnv1a_pos_i31(encode_color_profile_canon(id)),
  }
}

///|
/// Normalizes a pair of `LookdevCaptureIdentity` tuples into collision-free
/// integer slots so `v5_proofs::capture_identity_equal` decides exact equality.
pub fn normalize_capture_identity_pair_keys(
  lhs : LookdevCaptureIdentity,
  rhs : LookdevCaptureIdentity,
) -> (NormalizedCaptureIdentityKey, NormalizedCaptureIdentityKey) {
  let lk = normalize_capture_identity_key(lhs)
  let raw_rk = normalize_capture_identity_key(rhs)
  let rhs_asset_id = if lhs.scene_asset_digest != rhs.scene_asset_digest &&
    lk.asset_id == raw_rk.asset_id {
    bump_distinct_pos(lk.asset_id)
  } else {
    raw_rk.asset_id
  }
  let rhs_profile_id = if lhs.renderer_profile_digest !=
    rhs.renderer_profile_digest &&
    lk.profile_id == raw_rk.profile_id {
    bump_distinct_pos(lk.profile_id)
  } else {
    raw_rk.profile_id
  }
  let rhs_fixture_id = if (
      lhs.fixture_digest != rhs.fixture_digest ||
      lhs.mask_digest != rhs.mask_digest
    ) &&
    lk.fixture_id == raw_rk.fixture_id {
    bump_distinct_pos(lk.fixture_id)
  } else {
    raw_rk.fixture_id
  }
  let rhs_clip_id = if lhs.clip_id != rhs.clip_id &&
    lk.clip_id == raw_rk.clip_id {
    bump_distinct_nonneg(lk.clip_id)
  } else {
    raw_rk.clip_id
  }
  let scene_differs = !camera_transforms_equal(
      lhs.camera_transform,
      rhs.camera_transform,
    ) ||
    lhs.resolution != rhs.resolution ||
    lhs.hdr_env_digest != rhs.hdr_env_digest ||
    lhs.lighting_setup_digest != rhs.lighting_setup_digest ||
    lhs.exposure_ev != rhs.exposure_ev
  let rhs_scene_setup_id = if scene_differs &&
    lk.scene_setup_id == raw_rk.scene_setup_id {
    bump_distinct_pos(lk.scene_setup_id)
  } else {
    raw_rk.scene_setup_id
  }
  let color_differs = lhs.output_primaries != rhs.output_primaries ||
    lhs.transfer_function != rhs.transfer_function ||
    lhs.tonemapper != rhs.tonemapper
  let rhs_color_profile_id = if color_differs &&
    lk.color_profile_id == raw_rk.color_profile_id {
    bump_distinct_pos(lk.color_profile_id)
  } else {
    raw_rk.color_profile_id
  }
  (
    lk,
    {
      asset_id: rhs_asset_id,
      profile_id: rhs_profile_id,
      fixture_id: rhs_fixture_id,
      clip_id: rhs_clip_id,
      sample_num: raw_rk.sample_num,
      sample_den: raw_rk.sample_den,
      scene_setup_id: rhs_scene_setup_id,
      color_profile_id: rhs_color_profile_id,
    },
  )
}

///|
/// Field-level mismatch diagnostic invoked ONLY after `v5_proofs::capture_identity_equal`
/// refuses a shaded capture pair.
fn diagnose_capture_identity_mismatch(
  a : LookdevCaptureIdentity,
  b : LookdevCaptureIdentity,
) -> LookdevError {
  if a.scene_asset_digest != b.scene_asset_digest {
    return IdentityMismatch(
      "scene_asset_digest",
      a.scene_asset_digest,
      b.scene_asset_digest,
    )
  }
  if a.renderer_profile_digest != b.renderer_profile_digest {
    return IdentityMismatch(
      "renderer_profile_digest",
      a.renderer_profile_digest,
      b.renderer_profile_digest,
    )
  }
  if a.fixture_digest != b.fixture_digest {
    return IdentityMismatch("fixture_digest", a.fixture_digest, b.fixture_digest)
  }
  if a.mask_digest != b.mask_digest {
    return IdentityMismatch("mask_digest", a.mask_digest, b.mask_digest)
  }
  if a.clip_id != b.clip_id {
    return IdentityMismatch("clip_id", a.clip_id, b.clip_id)
  }
  if !a.rational_sample.equals_canonical(b.rational_sample) {
    return IdentityMismatch(
      "rational_sample",
      a.rational_sample.to_wire_string(),
      b.rational_sample.to_wire_string(),
    )
  }
  if !camera_transforms_equal(a.camera_transform, b.camera_transform) {
    return IdentityMismatch(
      "camera_transform",
      a.camera_transform.transform_digest,
      b.camera_transform.transform_digest,
    )
  }
  if a.resolution != b.resolution {
    return IdentityMismatch(
      "resolution",
      a.resolution.width.to_string() + "x" + a.resolution.height.to_string(),
      b.resolution.width.to_string() + "x" + b.resolution.height.to_string(),
    )
  }
  if a.hdr_env_digest != b.hdr_env_digest {
    return IdentityMismatch("hdr_env_digest", a.hdr_env_digest, b.hdr_env_digest)
  }
  if a.lighting_setup_digest != b.lighting_setup_digest {
    return IdentityMismatch(
      "lighting_setup_digest",
      a.lighting_setup_digest,
      b.lighting_setup_digest,
    )
  }
  if a.exposure_ev != b.exposure_ev {
    return IdentityMismatch(
      "exposure_ev",
      a.exposure_ev.to_string(),
      b.exposure_ev.to_string(),
    )
  }
  if a.output_primaries != b.output_primaries {
    return IdentityMismatch(
      "output_primaries",
      a.output_primaries.to_wire_string(),
      b.output_primaries.to_wire_string(),
    )
  }
  if a.transfer_function != b.transfer_function {
    return IdentityMismatch(
      "transfer_function",
      a.transfer_function.to_wire_string(),
      b.transfer_function.to_wire_string(),
    )
  }
  if a.tonemapper != b.tonemapper {
    return IdentityMismatch(
      "tonemapper",
      a.tonemapper.to_wire_string(),
      b.tonemapper.to_wire_string(),
    )
  }
  IdentityMismatch("v5_proofs.capture_identity_equal", "true", "false")
}

///|
/// Exact 14-field identity gate (`SWB5-068`, `WD-SF-008`) executed BEFORE any
/// metric scoring. Delegates the production pair-admission decision directly to
/// dual-prelude proved kernel `hoskinson/jenevelle/v5_proofs::capture_identity_equal`.
pub fn validate_capture_pair_identity(
  reference : LookdevCaptureRecord,
  candidate : LookdevCaptureRecord,
) -> Result[Unit, LookdevError] {
  match validate_capture_record(reference) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_capture_record(candidate) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if reference.role.is_candidate() {
    return Err(
      InvalidCaptureRole("reference capture cannot carry Candidate role"),
    )
  }
  let (lk, rk) = normalize_capture_identity_pair_keys(
    reference.identity,
    candidate.identity,
  )
  let admitted = @v5_proofs.capture_identity_equal(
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
  )
  if !admitted {
    return Err(
      diagnose_capture_identity_mismatch(reference.identity, candidate.identity),
    )
  }
  Ok(())
}

///|
/// Validates a per-ROI lookdev metric record (`SWB5-069`).
pub fn validate_metric_record(
  rec : LookdevMetricRecord,
) -> Result[Unit, LookdevError] {
  if !is_nonempty_str(rec.roi_id) {
    return Err(InvalidMetricRecord("roi_id must be non-empty"))
  }
  if !is_nonempty_str(rec.mask_digest) {
    return Err(InvalidMetricRecord("mask_digest must be non-empty"))
  }
  if rec.linear_domain != PreTonemapSceneLinearRgb {
    return Err(
      DomainMismatch(
        "linear_domain must be pre_tonemap_scene_linear_rgb, got " +
        rec.linear_domain.to_wire_string(),
      ),
    )
  }
  if rec.display_domain != PostTonemapDisplaySrgbD65Lab {
    return Err(
      DomainMismatch(
        "display_domain must be post_tonemap_display_srgb_d65_lab, got " +
        rec.display_domain.to_wire_string(),
      ),
    )
  }
  if rec.ssim_domain != PostTonemapDisplayLuminance {
    return Err(
      DomainMismatch(
        "ssim_domain must be post_tonemap_display_luminance, got " +
        rec.ssim_domain.to_wire_string(),
      ),
    )
  }
  match validate_ssim_profile(rec.ssim_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !is_finite_double(rec.mean_linear_rgb_err) || rec.mean_linear_rgb_err < 0.0 {
    return Err(
      NonFiniteScore("mean_linear_rgb_err must be finite and >= 0.0"),
    )
  }
  if !is_finite_double(rec.max_linear_rgb_err) || rec.max_linear_rgb_err < 0.0 {
    return Err(NonFiniteScore("max_linear_rgb_err must be finite and >= 0.0"))
  }
  if rec.max_linear_rgb_err < rec.mean_linear_rgb_err {
    return Err(
      InvalidMetricRecord(
        "max_linear_rgb_err must be >= mean_linear_rgb_err",
      ),
    )
  }
  if !is_finite_double(rec.ciede2000_d65_lab) || rec.ciede2000_d65_lab < 0.0 {
    return Err(NonFiniteScore("ciede2000_d65_lab must be finite and >= 0.0"))
  }
  if !is_finite_double(rec.one_minus_ssim_luma) ||
    rec.one_minus_ssim_luma < 0.0 ||
    rec.one_minus_ssim_luma > 2.0 {
    return Err(
      NonFiniteScore(
        "one_minus_ssim_luma must be finite and within [0.0, 2.0]",
      ),
    )
  }
  match rec.hdr_peak_location_err_px {
    Some(v) =>
      if !is_finite_double(v) || v < 0.0 {
        return Err(
          NonFiniteScore("hdr_peak_location_err_px must be finite and >= 0.0"),
        )
      }
    None =>
      if rec.roi_id == "chrome_sphere_reflection_peak" {
        return Err(
          InvalidMetricRecord(
            "chrome_sphere_reflection_peak requires hdr_peak_location_err_px",
          ),
        )
      }
  }
  match rec.roi_energy_rel_err {
    Some(v) =>
      if !is_finite_double(v) || v < 0.0 {
        return Err(
          NonFiniteScore("roi_energy_rel_err must be finite and >= 0.0"),
        )
      }
    None =>
      if rec.roi_id == "chrome_sphere_reflection_peak" {
        return Err(
          InvalidMetricRecord(
            "chrome_sphere_reflection_peak requires roi_energy_rel_err",
          ),
        )
      }
  }
  match rec.highlight_width_rel_err {
    Some(v) =>
      if !is_finite_double(v) || v < 0.0 {
        return Err(
          NonFiniteScore("highlight_width_rel_err must be finite and >= 0.0"),
        )
      }
    None =>
      if rec.roi_id == "chrome_sphere_highlight_width" {
        return Err(
          InvalidMetricRecord(
            "chrome_sphere_highlight_width requires highlight_width_rel_err",
          ),
        )
      }
  }
  Ok(())
}

///|
pub fn validate_reference_quad_pins(
  pins : ReferenceQuadPins,
) -> Result[Unit, LookdevError] {
  if !pins.rational_sample.is_valid() {
    return Err(
      InvalidIdentityField(
        "reference_pins.rational_sample",
        "must be a valid rational sample",
      ),
    )
  }
  if !is_nonempty_str(pins.blender_version) ||
    !is_nonempty_str(pins.blender_build_hash) ||
    !is_nonempty_str(pins.blender_binary_sha256) {
    return Err(
      MissingReferencePin(
        "Blender version, build hash, and binary sha256 must be pinned",
      ),
    )
  }
  if !is_nonempty_str(pins.threejs_commit) {
    return Err(MissingReferencePin("Three.js reference commit must be pinned"))
  }
  if !is_nonempty_str(pins.t0_linear_sha256) ||
    !is_nonempty_str(pins.t0_display_sha256) {
    return Err(MissingReferencePin("T0 linear and display hashes are required"))
  }
  if !is_nonempty_str(pins.t1_linear_sha256) ||
    !is_nonempty_str(pins.t1_display_sha256) {
    return Err(MissingReferencePin("T1 linear and display hashes are required"))
  }
  if !is_nonempty_str(pins.b0_linear_sha256) ||
    !is_nonempty_str(pins.b0_display_sha256) {
    return Err(MissingReferencePin("B0 linear and display hashes are required"))
  }
  if !is_nonempty_str(pins.b1_linear_sha256) ||
    !is_nonempty_str(pins.b1_display_sha256) {
    return Err(MissingReferencePin("B1 linear and display hashes are required"))
  }
  Ok(())
}

///|
fn expected_t0_digest_for_domain(
  pins : ReferenceQuadPins,
  domain : ColorDomain,
) -> String {
  match domain {
    PreTonemapSceneLinearRgb => pins.t0_linear_sha256
    PostTonemapDisplaySrgbD65Lab | PostTonemapDisplayLuminance =>
      pins.t0_display_sha256
  }
}

///|
fn pair_kind_index(kind : PositivePairKind) -> Int {
  match kind {
    T0T1 => 0
    B0B1 => 1
    T0B0 => 2
    T0B1 => 3
    T1B0 => 4
    T1B1 => 5
  }
}

///|
/// Seals a reference-derived tolerance envelope for one ROI and metric
/// (`design.md:150-161`, `SWB5-070`):
/// - Rejects any candidate contamination.
/// - Requires all 6 positive pairs (`T0/T1`, `B0/B1`, `T0/B0`, `T0/B1`, `T1/B0`,
///   `T1/B1`) in the exact same color domain and metric to compute `P = max`.
/// - Requires >= 1 mapped single-fault control derived from pinned `T0` and
///   evaluated against both `B0` and `B1` to compute `N = min`.
/// - Sets midpoint threshold `(P + N) / 2` iff `P < N` (`Passed`), else leaves
///   `threshold = None` and returns `Unknown` with `blocks_qualification = true`.
pub fn seal_roi_metric_envelope(
  profile_id : String,
  roi_id : String,
  mask_digest : String,
  domain : ColorDomain,
  metric : MetricKind,
  pins : ReferenceQuadPins,
  positive_pairs : Array[PositivePairObservation],
  fault_controls : Array[FaultControlObservation],
) -> Result[SealedRoiEnvelope, LookdevError] {
  if !is_nonempty_str(profile_id) {
    return Err(InvalidIdentityField("profile_id", "must be non-empty"))
  }
  if !is_nonempty_str(roi_id) {
    return Err(InvalidIdentityField("roi_id", "must be non-empty"))
  }
  if !is_nonempty_str(mask_digest) {
    return Err(InvalidIdentityField("mask_digest", "must be non-empty"))
  }
  if domain != metric.expected_domain() {
    return Err(
      DomainMismatch(
        "metric " +
        metric.to_wire_string() +
        " requires domain " +
        metric.expected_domain().to_wire_string() +
        ", got " +
        domain.to_wire_string(),
      ),
    )
  }
  match validate_reference_quad_pins(pins) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let seen : Array[Bool] = [false, false, false, false, false, false]
  let mut max_p = -1.0
  for obs in positive_pairs {
    if obs.left_role.is_candidate() || obs.right_role.is_candidate() {
      return Err(
        CandidateContamination(
          "candidate capture cannot participate in positive calibration pair " +
          obs.pair_kind.to_wire_string(),
        ),
      )
    }
    let (exp_left, exp_right) = obs.pair_kind.expected_roles()
    if obs.left_role != exp_left || obs.right_role != exp_right {
      return Err(
        InvalidCaptureRole(
          "pair " +
          obs.pair_kind.to_wire_string() +
          " expected (" +
          exp_left.to_wire_string() +
          ", " +
          exp_right.to_wire_string() +
          "), got (" +
          obs.left_role.to_wire_string() +
          ", " +
          obs.right_role.to_wire_string() +
          ")",
        ),
      )
    }
    if obs.domain != domain {
      return Err(
        DomainMismatch(
          "positive pair " +
          obs.pair_kind.to_wire_string() +
          " domain mismatch",
        ),
      )
    }
    if obs.metric != metric {
      return Err(
        MetricMismatch(
          "positive pair " +
          obs.pair_kind.to_wire_string() +
          " metric mismatch",
        ),
      )
    }
    if !is_finite_double(obs.score) || obs.score < 0.0 {
      return Err(
        NonFiniteScore(
          "positive pair " +
          obs.pair_kind.to_wire_string() +
          " score must be finite and >= 0.0",
        ),
      )
    }
    let idx = pair_kind_index(obs.pair_kind)
    if seen[idx] {
      return Err(
        DuplicatePositivePair(
          "duplicate positive pair " + obs.pair_kind.to_wire_string(),
        ),
      )
    }
    seen[idx] = true
    if obs.score > max_p {
      max_p = obs.score
    }
  }
  let all_pairs = all_six_positive_pairs()
  for i = 0; i < 6; i = i + 1 {
    if !seen[i] {
      return Err(
        MissingPositivePair(
          "missing required positive pair " + all_pairs[i].to_wire_string(),
        ),
      )
    }
  }
  if fault_controls.length() == 0 {
    return Err(
      MissingFaultControl(
        "ROI " +
        roi_id +
        " metric " +
        metric.to_wire_string() +
        " has zero mapped single-fault controls",
      ),
    )
  }
  let expected_t0 = expected_t0_digest_for_domain(pins, domain)
  let mapped_fault_ids : Array[String] = []
  let mut has_n = false
  let mut min_n = 0.0
  for fc in fault_controls {
    if fc.source_role.is_candidate() {
      return Err(
        CandidateContamination(
          "candidate capture cannot supply fault control " + fc.fault_id,
        ),
      )
    }
    if !is_nonempty_str(fc.fault_id) {
      return Err(InvalidFaultControl("fault_id must be non-empty"))
    }
    if !is_nonempty_str(fc.fault_magnitude_spec) {
      return Err(
        InvalidFaultControl(
          "fault " + fc.fault_id + " is missing pinned fault_magnitude_spec",
        ),
      )
    }
    match fc.source_role {
      ThreeJsFault(role_fault_id) =>
        if role_fault_id != fc.fault_id {
          return Err(
            InvalidFaultControl(
              "fault source_role id does not match fault_id " + fc.fault_id,
            ),
          )
        }
      _ =>
        return Err(
          InvalidFaultControl(
            "fault " + fc.fault_id + " must carry ThreeJsFault role",
          ),
        )
    }
    if fc.fixture != pins.fixture {
      return Err(
        InvalidFaultControl(
          "fault " + fc.fault_id + " fixture does not match reference pins",
        ),
      )
    }
    if fc.roi_id != roi_id {
      return Err(
        InvalidFaultControl(
          "fault " +
          fc.fault_id +
          " targets ROI " +
          fc.roi_id +
          ", expected " +
          roi_id,
        ),
      )
    }
    if fc.domain != domain {
      return Err(
        DomainMismatch("fault " + fc.fault_id + " domain mismatch"),
      )
    }
    if fc.metric != metric {
      return Err(
        MetricMismatch("fault " + fc.fault_id + " metric mismatch"),
      )
    }
    if fc.original_t0_digest != expected_t0 {
      return Err(
        InvalidFaultControl(
          "fault " +
          fc.fault_id +
          " original_t0_digest does not match pinned T0 digest",
        ),
      )
    }
    if !is_nonempty_str(fc.fault_image_digest) ||
      fc.fault_image_digest == fc.original_t0_digest {
      return Err(
        InvalidFaultControl(
          "fault " +
          fc.fault_id +
          " fault_image_digest must be non-empty and distinct from pinned T0",
        ),
      )
    }
    if !is_finite_double(fc.score_vs_b0) ||
      fc.score_vs_b0 < 0.0 ||
      !is_finite_double(fc.score_vs_b1) ||
      fc.score_vs_b1 < 0.0 {
      return Err(
        NonFiniteScore(
          "fault " +
          fc.fault_id +
          " scores vs B0 and B1 must be finite and >= 0.0",
        ),
      )
    }
    let pair_min = if fc.score_vs_b0 < fc.score_vs_b1 {
      fc.score_vs_b0
    } else {
      fc.score_vs_b1
    }
    if !has_n || pair_min < min_n {
      min_n = pair_min
      has_n = true
    }
    mapped_fault_ids.push(fc.fault_id)
  }
  let margin = min_n - max_p
  if max_p < min_n {
    let mid = (max_p + min_n) / 2.0
    if !is_finite_double(mid) {
      return Err(NonFiniteScore("midpoint threshold overflowed double range"))
    }
    Ok({
      profile_id,
      engine: pins.engine,
      backend: pins.backend,
      fixture: pins.fixture,
      roi_id,
      mask_digest,
      rational_sample: pins.rational_sample,
      domain,
      metric,
      reference_pins: pins,
      candidate_reference_target: BlenderClean0,
      positive_p: max_p,
      negative_n: min_n,
      threshold: Some(mid),
      separation_margin: margin,
      mapped_fault_ids,
      verdict: Passed,
      blocks_qualification: false,
      reason: "calibrated_separating_envelope",
    })
  } else {
    Ok({
      profile_id,
      engine: pins.engine,
      backend: pins.backend,
      fixture: pins.fixture,
      roi_id,
      mask_digest,
      rational_sample: pins.rational_sample,
      domain,
      metric,
      reference_pins: pins,
      candidate_reference_target: BlenderClean0,
      positive_p: max_p,
      negative_n: min_n,
      threshold: None,
      separation_margin: margin,
      mapped_fault_ids,
      verdict: Unknown,
      blocks_qualification: true,
      reason: "nonseparating_envelope_p_ge_n",
    })
  }
}

///|
/// Evaluates a candidate capture against pinned `B0` and a sealed envelope.
/// Enforces full 14-field identity pairing (`SWB5-068`) before comparing scores,
/// keeps reference/candidate hashes distinct, and never passes an unsealed or
/// non-separating (`Unknown`) envelope (`SWB5-069`, `SWB5-070`).
pub fn evaluate_candidate_against_envelope(
  reference_b0 : LookdevCaptureRecord,
  candidate : LookdevCaptureRecord,
  envelope : SealedRoiEnvelope,
  observed_score : Double,
) -> Result[CandidateMetricEvaluation, LookdevError] {
  if reference_b0.role != BlenderClean0 {
    return Err(
      InvalidCaptureRole(
        "candidate evaluation reference must be BlenderClean0 (B0), got " +
        reference_b0.role.to_wire_string(),
      ),
    )
  }
  if candidate.role != Candidate {
    return Err(
      InvalidCaptureRole(
        "candidate evaluation target must carry Candidate role, got " +
        candidate.role.to_wire_string(),
      ),
    )
  }
  match reference_b0.engine {
    Some(eng) =>
      if eng != envelope.engine {
        return Err(
          InvalidCaptureRole(
            "reference B0 engine " +
            eng.to_wire_string() +
            " does not match envelope engine " +
            envelope.engine.to_wire_string(),
          ),
        )
      }
    None =>
      return Err(
        InvalidCaptureRole("reference B0 capture must declare engine"),
      )
  }
  match validate_capture_pair_identity(reference_b0, candidate) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if reference_b0.identity.mask_digest != envelope.mask_digest {
    return Err(
      IdentityMismatch(
        "envelope.mask_digest",
        envelope.mask_digest,
        reference_b0.identity.mask_digest,
      ),
    )
  }
  if !reference_b0.identity.rational_sample.equals_canonical(
      envelope.rational_sample,
    ) {
    return Err(
      IdentityMismatch(
        "envelope.rational_sample",
        envelope.rational_sample.to_wire_string(),
        reference_b0.identity.rational_sample.to_wire_string(),
      ),
    )
  }
  if reference_b0.scene_linear_output_sha256 !=
    envelope.reference_pins.b0_linear_sha256 ||
    reference_b0.display_encoded_output_sha256 !=
    envelope.reference_pins.b0_display_sha256 {
    return Err(
      MissingReferencePin(
        "reference B0 output digests do not match sealed envelope B0 pin",
      ),
    )
  }
  if !is_finite_double(observed_score) || observed_score < 0.0 {
    return Err(NonFiniteScore("observed_score must be finite and >= 0.0"))
  }
  let (verdict, reason) = match envelope.threshold {
    Some(th) =>
      if !envelope.verdict.is_pass() || envelope.blocks_qualification {
        (Unknown, "envelope_blocks_qualification")
      } else if observed_score <= th {
        (Passed, "within_frozen_midpoint_threshold")
      } else {
        (Failed, "exceeded_frozen_midpoint_threshold")
      }
    None => (Unknown, "envelope_unsealed_or_nonseparating")
  }
  Ok({
    profile_id: envelope.profile_id,
    engine: envelope.engine,
    backend: envelope.backend,
    fixture: envelope.fixture,
    roi_id: envelope.roi_id,
    metric: envelope.metric,
    domain: envelope.domain,
    reference_role: BlenderClean0,
    reference_linear_sha256: reference_b0.scene_linear_output_sha256,
    reference_display_sha256: reference_b0.display_encoded_output_sha256,
    candidate_linear_sha256: candidate.scene_linear_output_sha256,
    candidate_display_sha256: candidate.display_encoded_output_sha256,
    observed_score,
    frozen_threshold: envelope.threshold,
    verdict,
    reason,
  })
}

///|
/// Complete list of required ROIs across all 5 lookdev fixtures (`design.md:140-146`).
pub fn canonical_v5_required_rois() -> Array[RequiredRoiSpec] {
  [
    {
      fixture: MacbethChart,
      roi_id: "macbeth_neutral_patches",
      observable_summary: "Scene-linear neutral patch means in matched masks",
      required_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, Ciede2000D65Lab],
    },
    {
      fixture: MacbethChart,
      roi_id: "macbeth_color_midtones",
      observable_summary: "CIEDE2000 on display RGB converted to D65 Lab and midtone luminance SSIM",
      required_metrics: [Ciede2000D65Lab, OneMinusSsimLuma],
    },
    {
      fixture: Grayball,
      roi_id: "grayball_diffuse_patch",
      observable_summary: "Absolute scene-linear RGB patch error and irradiance gradient",
      required_metrics: [MeanLinearRgbErr, MaxLinearRgbErr],
    },
    {
      fixture: Grayball,
      roi_id: "grayball_midtones",
      observable_summary: "Grayball midtone display transfer and luminance structure",
      required_metrics: [Ciede2000D65Lab, OneMinusSsimLuma],
    },
    {
      fixture: Grayball,
      roi_id: "grayball_contact_shadow_mask",
      observable_summary: "Contact-shadow mask luminance and radiometric edge fidelity",
      required_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, OneMinusSsimLuma],
    },
    {
      fixture: ChromeSphere,
      roi_id: "chrome_sphere_reflection_peak",
      observable_summary: "HDR reflection peak location and ROI energy",
      required_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        HdrPeakLocationErrPx,
        RoiEnergyRelErr,
      ],
    },
    {
      fixture: ChromeSphere,
      roi_id: "chrome_sphere_highlight_width",
      observable_summary: "Roughness-driven specular highlight width and structure",
      required_metrics: [HighlightWidthRelErr, OneMinusSsimLuma],
    },
    {
      fixture: MaterialBall,
      roi_id: "material_ball_texture_lobe",
      observable_summary: "Texture-lobe scene-linear RGB error, D65 Lab color, and display luminance SSIM",
      required_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fixture: MaterialBall,
      roi_id: "material_ball_grazing_sheen",
      observable_summary: "Grazing-angle sheen lobe scene-linear RGB, D65 Lab, and display luminance SSIM",
      required_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_shade_roi",
      observable_summary: "Animated asymmetric rig direct and indirect shading across pinned rational samples",
      required_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_caster_roi",
      observable_summary: "Animated asymmetric rig skinned primary shadow caster receiver mask",
      required_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, OneMinusSsimLuma],
    },
    {
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_post_roi",
      observable_summary: "Animated asymmetric rig HDR post composite (bloom, tonemap, single sRGB output)",
      required_metrics: [
        MeanLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
  ]
}

///|
/// Canonical `SPEC-R2-M01` pinned single-fault mappings covering 100% of
/// required ROIs and metrics (4 baseline faults from `design.md:154-160` plus
/// pinned faults for Chrome sphere, Material ball texture-lobe, and Animated
/// asymmetric rig shade, caster, and post ROIs). Zero unmapped ROIs.
pub fn canonical_v5_fault_mappings() -> Array[RoiFaultMappingEntry] {
  [
    {
      fault_id: "exposure_plus_third_stop",
      fixture: MacbethChart,
      roi_id: "macbeth_neutral_patches",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "+1/3 stop (multiply scene-linear RGB by 2^(1/3) = 1.2599210498948732)",
      injection_point: "pre_tonemap_scene_linear_rgb",
      covered_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, Ciede2000D65Lab],
    },
    {
      fault_id: "double_srgb_transfer",
      fixture: MacbethChart,
      roi_id: "macbeth_color_midtones",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "apply forward sRGB OETF one additional time to encoded display RGB before final quantization",
      injection_point: "post_tonemap_display_srgb_pre_quantize",
      covered_metrics: [Ciede2000D65Lab, OneMinusSsimLuma],
    },
    {
      fault_id: "exposure_plus_third_stop",
      fixture: Grayball,
      roi_id: "grayball_diffuse_patch",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "+1/3 stop (multiply scene-linear RGB by 2^(1/3) = 1.2599210498948732)",
      injection_point: "pre_tonemap_scene_linear_rgb",
      covered_metrics: [MeanLinearRgbErr, MaxLinearRgbErr],
    },
    {
      fault_id: "double_srgb_transfer",
      fixture: Grayball,
      roi_id: "grayball_midtones",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "apply forward sRGB OETF one additional time to encoded display RGB before final quantization",
      injection_point: "post_tonemap_display_srgb_pre_quantize",
      covered_metrics: [Ciede2000D65Lab, OneMinusSsimLuma],
    },
    {
      fault_id: "shadow_displacement_plus_2u",
      fixture: Grayball,
      roi_id: "grayball_contact_shadow_mask",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "offset receiver shadow-map lookup in +U by +2.0 shadow-map texels",
      injection_point: "receiver_shadow_lookup_uv",
      covered_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, OneMinusSsimLuma],
    },
    {
      fault_id: "chrome_env_yaw_plus_15deg",
      fixture: ChromeSphere,
      roi_id: "chrome_sphere_reflection_peak",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "rotate HDR environment yaw around +Y by +15.0 deg (+0.2617993877991494 rad)",
      injection_point: "ibl_environment_orientation_yaw",
      covered_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        HdrPeakLocationErrPx,
        RoiEnergyRelErr,
      ],
    },
    {
      fault_id: "chrome_specular_mip_bias_plus_1",
      fixture: ChromeSphere,
      roi_id: "chrome_sphere_highlight_width",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "add +1.0 mip-level bias to PMREM specular prefilter lookup",
      injection_point: "pmrem_specular_lod_selection",
      covered_metrics: [HighlightWidthRelErr, OneMinusSsimLuma],
    },
    {
      fault_id: "material_ball_base_color_transfer_swap",
      fixture: MaterialBall,
      roi_id: "material_ball_texture_lobe",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "swap baseColorTexture sRGB/linear transfer (read sRGB texels without sRGB-to-linear EOTF decode)",
      injection_point: "base_color_texture_decode",
      covered_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fault_id: "sheen_lobe_removal",
      fixture: MaterialBall,
      roi_id: "material_ball_grazing_sheen",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "set direct and environment sheen lobe contribution to 0.0",
      injection_point: "pbr_sheen_lobe_evaluation",
      covered_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fault_id: "rig_key_light_minus_30pct",
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_shade_roi",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "scale primary directional key-light scene-linear intensity by 0.70 (-30%)",
      injection_point: "punctual_key_light_intensity",
      covered_metrics: [
        MeanLinearRgbErr,
        MaxLinearRgbErr,
        Ciede2000D65Lab,
        OneMinusSsimLuma,
      ],
    },
    {
      fault_id: "rig_primary_caster_disabled",
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_caster_roi",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "disable shadow casting for primary skinned mesh RigPrimaryMesh in shadow pass",
      injection_point: "shadow_caster_submission_rig_primary",
      covered_metrics: [MeanLinearRgbErr, MaxLinearRgbErr, OneMinusSsimLuma],
    },
    {
      fault_id: "exposure_plus_third_stop",
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_post_roi",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "+1/3 stop (multiply scene-linear RGB by 2^(1/3) = 1.2599210498948732) before bloom and tone mapping",
      injection_point: "pre_post_bloom_scene_linear_rgb",
      covered_metrics: [MeanLinearRgbErr],
    },
    {
      fault_id: "double_srgb_transfer",
      fixture: AnimatedAsymmetricRig,
      roi_id: "rig_post_roi",
      derived_from_role: ThreeJsClean0,
      magnitude_spec: "apply forward sRGB OETF one additional time to encoded display RGB before final quantization",
      injection_point: "post_tonemap_display_srgb_pre_quantize",
      covered_metrics: [Ciede2000D65Lab, OneMinusSsimLuma],
    },
  ]
}

///|
fn metric_in_array(m : MetricKind, xs : Array[MetricKind]) -> Bool {
  for x in xs {
    if x == m {
      return true
    }
  }
  false
}

///|
/// Programmatically enforces `SPEC-R2-M01`:
/// 1. All 5 required fixtures must appear in `required`.
/// 2. Every `(fixture, roi_id, metric)` in `required` must have at least one
///    well-formed single-fault mapping derived from `ThreeJsClean0` (`T0`) with
///    non-empty `fault_id`, `magnitude_spec`, and `injection_point`.
/// Returns total covered `(roi, metric)` targets on success.
pub fn validate_roi_fault_coverage(
  required : Array[RequiredRoiSpec],
  mappings : Array[RoiFaultMappingEntry],
) -> Result[Int, LookdevError] {
  for f in mappings {
    if f.derived_from_role != ThreeJsClean0 {
      return Err(
        InvalidFaultControl(
          "fault mapping " +
          f.fault_id +
          " must derive from pinned ThreeJsClean0 (T0)",
        ),
      )
    }
    if !is_nonempty_str(f.fault_id) ||
      !is_nonempty_str(f.magnitude_spec) ||
      !is_nonempty_str(f.injection_point) {
      return Err(
        InvalidFaultControl(
          "fault mapping for ROI " +
          f.roi_id +
          " must pin non-empty fault_id, magnitude_spec, and injection_point",
        ),
      )
    }
    if f.covered_metrics.length() == 0 {
      return Err(
        InvalidFaultControl(
          "fault mapping " + f.fault_id + " must declare >= 1 covered metric",
        ),
      )
    }
  }
  let all_fix = all_required_fixtures()
  for fix in all_fix {
    let mut found_fix = false
    for r in required {
      if r.fixture == fix {
        found_fix = true
        break
      }
    }
    if !found_fix {
      return Err(
        UnmappedRoiFault(
          "required fixture missing from calibration set: " +
          fix.to_wire_string(),
        ),
      )
    }
  }
  let mut covered_pairs = 0
  for r in required {
    if r.required_metrics.length() == 0 {
      return Err(
        UnmappedRoiFault("ROI " + r.roi_id + " declares zero required metrics"),
      )
    }
    for m in r.required_metrics {
      let mut mapped = false
      for fm in mappings {
        if fm.fixture == r.fixture &&
          fm.roi_id == r.roi_id &&
          metric_in_array(m, fm.covered_metrics) {
          mapped = true
          break
        }
      }
      if !mapped {
        return Err(
          UnmappedRoiFault(
            "unmapped ROI/metric target: fixture=" +
            r.fixture.to_wire_string() +
            " roi=" +
            r.roi_id +
            " metric=" +
            m.to_wire_string(),
          ),
        )
      }
      covered_pairs = covered_pairs + 1
    }
  }
  Ok(covered_pairs)
}

///|
/// Unchanged RC4 `SWB4-244` asymmetric rig round-trip contract preserved by `SWB5-071`.
pub fn canonical_rc4_round_trip_carry_forward() -> Rc4RoundTripCarryForward {
  {
    criteria_version: PINNED_RC4_CRITERIA_VERSION,
    asymmetric_rig_sha256: PINNED_RC4_RIG_SHA256,
    asymmetric_rig_meta_sha256: PINNED_RC4_RIG_META_SHA256,
    rational_samples: [
      { num: 0L, den: 24L },
      { num: 6L, den: 24L },
      { num: 12L, den: 24L },
      { num: 18L, den: 24L },
    ],
    max_joint_pos_err_m: 0.005,
    max_joint_rot_err_rad: 0.05,
    min_silhouette_iou: 0.9,
    max_silhouette_chamfer_px: 3.0,
    max_bbox_delta_px: 8.0,
    required_negative_controls: [
      "wrong_scene_revision", "wrong_clip_id", "wrong_artifact_digest", "perturbed_joint_pose",
    ],
  }
}

///|
/// Canonical JSON encoding for `LookdevCaptureIdentity`.
pub fn capture_identity_to_json(id : LookdevCaptureIdentity) -> Json {
  let cam_mat : Array[Json] = []
  for v in id.camera_transform.matrix_col_major {
    cam_mat.push(Json::number(v))
  }
  let cam_obj : Map[String, Json] = Map([])
  cam_obj["matrix_col_major"] = Json::array(cam_mat)
  cam_obj["yfov_deg"] = Json::number(id.camera_transform.yfov_deg)
  cam_obj["near_m"] = Json::number(id.camera_transform.near_m)
  cam_obj["far_m"] = Json::number(id.camera_transform.far_m)
  cam_obj["projection_kind"] = Json::string(id.camera_transform.projection_kind)
  cam_obj["transform_digest"] = Json::string(
    id.camera_transform.transform_digest,
  )
  let res_obj : Map[String, Json] = Map([])
  res_obj["width"] = Json::number(id.resolution.width.to_double())
  res_obj["height"] = Json::number(id.resolution.height.to_double())
  let sample_obj : Map[String, Json] = Map([])
  sample_obj["num"] = Json::number(id.rational_sample.num.to_double())
  sample_obj["den"] = Json::number(id.rational_sample.den.to_double())
  sample_obj["wire"] = Json::string(id.rational_sample.to_wire_string())
  let obj : Map[String, Json] = Map([])
  obj["scene_asset_digest"] = Json::string(id.scene_asset_digest)
  obj["renderer_profile_digest"] = Json::string(id.renderer_profile_digest)
  obj["fixture_digest"] = Json::string(id.fixture_digest)
  obj["mask_digest"] = Json::string(id.mask_digest)
  obj["clip_id"] = Json::string(id.clip_id)
  obj["rational_sample"] = Json::object(sample_obj)
  obj["camera_transform"] = Json::object(cam_obj)
  obj["resolution"] = Json::object(res_obj)
  obj["hdr_env_digest"] = Json::string(id.hdr_env_digest)
  obj["lighting_setup_digest"] = Json::string(id.lighting_setup_digest)
  obj["exposure_ev"] = Json::number(id.exposure_ev)
  obj["output_primaries"] = Json::string(id.output_primaries.to_wire_string())
  obj["transfer_function"] = Json::string(id.transfer_function.to_wire_string())
  obj["tonemapper"] = Json::string(id.tonemapper.to_wire_string())
  Json::object(obj)
}

///|
/// Canonical JSON encoding for `LookdevMetricRecord`.
pub fn metric_record_to_json(rec : LookdevMetricRecord) -> Json {
  let ssim_obj : Map[String, Json] = Map([])
  ssim_obj["window_size"] = Json::number(
    rec.ssim_profile.window_size.to_double(),
  )
  ssim_obj["sigma"] = Json::number(rec.ssim_profile.sigma)
  ssim_obj["border_mode"] = Json::string(
    rec.ssim_profile.border_mode.to_wire_string(),
  )
  ssim_obj["k1"] = Json::number(rec.ssim_profile.k1)
  ssim_obj["k2"] = Json::number(rec.ssim_profile.k2)
  ssim_obj["dynamic_range_l"] = Json::number(rec.ssim_profile.dynamic_range_l)
  ssim_obj["auto_exposure_allowed"] = Json::boolean(
    rec.ssim_profile.auto_exposure_allowed,
  )
  ssim_obj["geometric_registration_allowed"] = Json::boolean(
    rec.ssim_profile.geometric_registration_allowed,
  )
  let obj : Map[String, Json] = Map([])
  obj["fixture"] = Json::string(rec.fixture.to_wire_string())
  obj["roi_id"] = Json::string(rec.roi_id)
  obj["mask_digest"] = Json::string(rec.mask_digest)
  obj["linear_domain"] = Json::string(rec.linear_domain.to_wire_string())
  obj["display_domain"] = Json::string(rec.display_domain.to_wire_string())
  obj["ssim_domain"] = Json::string(rec.ssim_domain.to_wire_string())
  obj["mean_linear_rgb_err"] = Json::number(rec.mean_linear_rgb_err)
  obj["max_linear_rgb_err"] = Json::number(rec.max_linear_rgb_err)
  obj["ciede2000_d65_lab"] = Json::number(rec.ciede2000_d65_lab)
  obj["one_minus_ssim_luma"] = Json::number(rec.one_minus_ssim_luma)
  obj["ssim_profile"] = Json::object(ssim_obj)
  obj["hdr_peak_location_err_px"] = match rec.hdr_peak_location_err_px {
    Some(v) => Json::number(v)
    None => Json::null()
  }
  obj["roi_energy_rel_err"] = match rec.roi_energy_rel_err {
    Some(v) => Json::number(v)
    None => Json::null()
  }
  obj["highlight_width_rel_err"] = match rec.highlight_width_rel_err {
    Some(v) => Json::number(v)
    None => Json::null()
  }
  Json::object(obj)
}

///|
/// Canonical JSON encoding for `SealedRoiEnvelope`.
pub fn sealed_envelope_to_json(env : SealedRoiEnvelope) -> Json {
  let faults : Array[Json] = []
  for f in env.mapped_fault_ids {
    faults.push(Json::string(f))
  }
  let obj : Map[String, Json] = Map([])
  obj["profile_id"] = Json::string(env.profile_id)
  obj["engine"] = Json::string(env.engine.to_wire_string())
  obj["backend"] = Json::string(env.backend.to_wire_string())
  obj["fixture"] = Json::string(env.fixture.to_wire_string())
  obj["roi_id"] = Json::string(env.roi_id)
  obj["mask_digest"] = Json::string(env.mask_digest)
  obj["rational_sample"] = Json::string(env.rational_sample.to_wire_string())
  obj["domain"] = Json::string(env.domain.to_wire_string())
  obj["metric"] = Json::string(env.metric.to_wire_string())
  obj["candidate_reference_target"] = Json::string(
    env.candidate_reference_target.to_wire_string(),
  )
  obj["positive_p"] = Json::number(env.positive_p)
  obj["negative_n"] = Json::number(env.negative_n)
  obj["threshold"] = match env.threshold {
    Some(v) => Json::number(v)
    None => Json::null()
  }
  obj["separation_margin"] = Json::number(env.separation_margin)
  obj["mapped_fault_ids"] = Json::array(faults)
  obj["verdict"] = Json::string(env.verdict.to_wire_string())
  obj["blocks_qualification"] = Json::boolean(env.blocks_qualification)
  obj["reason"] = Json::string(env.reason)
  Json::object(obj)
}

///|
/// Canonical JSON encoding for `CandidateMetricEvaluation`.
pub fn candidate_evaluation_to_json(ev : CandidateMetricEvaluation) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["profile_id"] = Json::string(ev.profile_id)
  obj["engine"] = Json::string(ev.engine.to_wire_string())
  obj["backend"] = Json::string(ev.backend.to_wire_string())
  obj["fixture"] = Json::string(ev.fixture.to_wire_string())
  obj["roi_id"] = Json::string(ev.roi_id)
  obj["metric"] = Json::string(ev.metric.to_wire_string())
  obj["domain"] = Json::string(ev.domain.to_wire_string())
  obj["reference_role"] = Json::string(ev.reference_role.to_wire_string())
  obj["reference_linear_sha256"] = Json::string(ev.reference_linear_sha256)
  obj["reference_display_sha256"] = Json::string(ev.reference_display_sha256)
  obj["candidate_linear_sha256"] = Json::string(ev.candidate_linear_sha256)
  obj["candidate_display_sha256"] = Json::string(ev.candidate_display_sha256)
  obj["observed_score"] = Json::number(ev.observed_score)
  obj["frozen_threshold"] = match ev.frozen_threshold {
    Some(v) => Json::number(v)
    None => Json::null()
  }
  obj["verdict"] = Json::string(ev.verdict.to_wire_string())
  obj["reason"] = Json::string(ev.reason)
  Json::object(obj)
}
