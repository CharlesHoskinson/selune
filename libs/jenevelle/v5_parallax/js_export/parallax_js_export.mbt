///|
/// JS ESM foreign-library export bridge for `v5_parallax`.
/// Keeps `hoskinson/jenevelle/v5_parallax` a pure multi-target (`native`, `js`,
/// `wasm-gc`) package with byte-identical `.mbti`, while exposing compiled
/// MoonBit shader emitters, frame planner, haze oracle, and evidence gate to
/// the strict-CSP deferred Chromium harness (`SWBP-038`–`SWBP-046`).

///|
let bridge_sha_hex : String = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

///|
#export_name("parallax_abi_sha256")
pub fn parallax_abi_sha256() -> String {
  @v5s.ABI_DESCRIPTOR_SHA256
}

///|
#export_name("parallax_wgsl_vertex")
pub fn parallax_wgsl_vertex() -> String {
  match
    @vp.emit_parallax_shader_program(
      @v5s.WebGpu,
      @v5s.portable_webgpu_stage_limits(),
    ) {
    Ok(s) => s.vertex_source
    Err(_) => ""
  }
}

///|
#export_name("parallax_wgsl_fragment")
pub fn parallax_wgsl_fragment() -> String {
  match
    @vp.emit_parallax_shader_program(
      @v5s.WebGpu,
      @v5s.portable_webgpu_stage_limits(),
    ) {
    Ok(s) => s.fragment_source
    Err(_) => ""
  }
}

///|
#export_name("parallax_glsl_vertex")
pub fn parallax_glsl_vertex() -> String {
  match
    @vp.emit_parallax_shader_program(
      @v5s.WebGl2,
      @v5s.portable_webgl2_stage_limits(),
    ) {
    Ok(s) => s.vertex_source
    Err(_) => ""
  }
}

///|
#export_name("parallax_glsl_fragment")
pub fn parallax_glsl_fragment() -> String {
  match
    @vp.emit_parallax_shader_program(
      @v5s.WebGl2,
      @v5s.portable_webgl2_stage_limits(),
    ) {
    Ok(s) => s.fragment_source
    Err(_) => ""
  }
}

///|
fn rat_or_zero(s : String) -> @vp.Rational {
  match @vp.Rational::from_decimal_string(s) {
    Ok(r) => r
    Err(_) => @vp.Rational::zero()
  }
}

///|
fn make_bridge_scene_layers() -> Array[@vp.ParallaxLayerConfig] {
  let sky_haze = @vp.LayerHazeConfig::disabled(art_height=180)
  let far_haze : @vp.LayerHazeConfig = {
    mode: @vp.AlignedArtRow,
    amount: 0.80,
    mist: 0.20,
    strength: 1.0,
    art_top: 40,
    art_bottom: 140,
    art_height: 180,
    atlas_offset_y: 0,
    has_visible_art: true,
  }
  let mid_haze : @vp.LayerHazeConfig = {
    mode: @vp.AlignedArtRow,
    amount: 0.45,
    mist: 0.20,
    strength: 1.0,
    art_top: 60,
    art_bottom: 160,
    art_height: 180,
    atlas_offset_y: 0,
    has_visible_art: true,
  }
  let near_haze : @vp.LayerHazeConfig = {
    mode: @vp.ScreenRow,
    amount: 0.20,
    mist: 0.15,
    strength: 1.0,
    art_top: 80,
    art_bottom: 170,
    art_height: 180,
    atlas_offset_y: 0,
    has_visible_art: true,
  }
  let fg_haze = @vp.LayerHazeConfig::disabled(art_height=180)
  [
    {
      layer_id: "sky",
      asset_id: "sky-grad",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Sky,
      z_order: -100,
      authored_ordinal: 0,
      scroll_x: rat_or_zero("0"),
      scroll_y: rat_or_zero("0"),
      art_scale: 1,
      art_width: 320,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.Anchored,
      haze: sky_haze,
      bypass_haze: true,
    },
    {
      layer_id: "far_mountains",
      asset_id: "far-mtn",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Background,
      z_order: -30,
      authored_ordinal: 1,
      scroll_x: rat_or_zero("0.08"),
      scroll_y: rat_or_zero("0.02"),
      art_scale: 3,
      art_width: 256,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.Repeat(
        period_x=256,
        period_y=180,
        repeat_x=true,
        repeat_y=false,
        spare_copies=2,
      ),
      haze: far_haze,
      bypass_haze: false,
    },
    {
      layer_id: "mid_hills",
      asset_id: "mid-hills",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Background,
      z_order: -20,
      authored_ordinal: 2,
      scroll_x: rat_or_zero("0.27"),
      scroll_y: rat_or_zero("0.10"),
      art_scale: 1,
      art_width: 256,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.Repeat(
        period_x=256,
        period_y=180,
        repeat_x=true,
        repeat_y=false,
        spare_copies=2,
      ),
      haze: mid_haze,
      bypass_haze: false,
    },
    {
      layer_id: "near_forest",
      asset_id: "near-forest",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Background,
      z_order: -10,
      authored_ordinal: 3,
      scroll_x: rat_or_zero("0.60"),
      scroll_y: rat_or_zero("0.25"),
      art_scale: 1,
      art_width: 384,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.StripChunks(
        strip_w=384,
        chunk_w=64,
        ahead=2,
        repeat_y=false,
        period_y=180,
      ),
      haze: near_haze,
      bypass_haze: false,
    },
    {
      layer_id: "gameplay",
      asset_id: "gameplay-world",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Gameplay,
      z_order: 0,
      authored_ordinal: 4,
      scroll_x: rat_or_zero("1.00"),
      scroll_y: rat_or_zero("1.00"),
      art_scale: 1,
      art_width: 256,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.Repeat(
        period_x=256,
        period_y=180,
        repeat_x=true,
        repeat_y=false,
        spare_copies=2,
      ),
      haze: sky_haze,
      bypass_haze: true,
    },
    {
      layer_id: "fg_canopy",
      asset_id: "fg-canopy",
      asset_sha256: bridge_sha_hex,
      plane: @vp.Foreground,
      z_order: 10,
      authored_ordinal: 5,
      scroll_x: rat_or_zero("1.45"),
      scroll_y: rat_or_zero("1.10"),
      art_scale: 1,
      art_width: 256,
      art_height: 180,
      vertical_offset_px: @vp.Rational::zero(),
      mode: @vp.Repeat(
        period_x=256,
        period_y=180,
        repeat_x=true,
        repeat_y=false,
        spare_copies=4,
      ),
      haze: fg_haze,
      bypass_haze: true,
    },
  ]
}

///|
fn make_bridge_sky_lut(height : Int) -> @vp.SkyRowLut {
  let pixels : Array[@v5p.LinearRgba] = []
  let mut y = 0
  while y < height {
    let t = y.to_double() / height.to_double()
    pixels.push(
      @v5p.LinearRgba::new(0.08 + 0.42 * t, 0.16 + 0.44 * t, 0.55 + 0.35 * t, 1.0),
    )
    y += 1
  }
  match @vp.build_sky_row_lut_linear("sky-grad", 1, height, pixels) {
    Ok(l) => l
    Err(_) => abort("sky lut failed")
  }
}

///|
#export_name("parallax_plan_scene_json")
pub fn parallax_plan_scene_json(
  tree_hex : String,
  cam_cx_str : String,
  cam_cy_str : String,
  zoom_str : String,
  haze_strength : Double,
  view_w : Int,
  view_h : Int,
  ticket : Int,
  gen : Int,
) -> String {
  let profile = @vp.ParallaxViewportProfile::default()
  let planner = match @vp.ParallaxPlanner::new(profile, make_bridge_scene_layers()) {
    Ok(p) => p
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let cx = match @vp.Rational::from_decimal_string(cam_cx_str) {
    Ok(r) => r
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let cy = match @vp.Rational::from_decimal_string(cam_cy_str) {
    Ok(r) => r
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let zm = match @vp.Rational::from_decimal_string(zoom_str) {
    Ok(r) => r
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let vp = match
    @canvas.compute_viewport_snapshot(view_w, view_h, 1.0, ticket) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false,\"error\":\"INVALID_VIEWPORT\"}"
  }
  let snap : @vp.ParallaxCameraSnapshot = {
    frame: {
      tree: tree_hex,
      scene_revision: bridge_sha_hex,
      artifact_sha256: bridge_sha_hex,
      clip: "parallax-live",
      rational_sample: { num: 0, den: 1 },
      scene_ticket: ticket,
      renderer_generation: gen,
      profile_sha256: bridge_sha_hex,
    },
    viewport: vp,
    center_x: cx,
    center_y: cy,
    zoom: zm,
    haze_strength_override: Some(haze_strength),
  }
  let plan = match planner.commit_frame(snap, make_bridge_sky_lut(view_h)) {
    Ok(p) => p
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let sb = StringBuilder()
  sb.write_string("{\"ok\":true,\"plan_digest\":\"")
  sb.write_string(plan.plan_digest_sha256)
  sb.write_string("\",\"placements\":[")
  let mut pi = 0
  while pi < plan.placements.length() {
    let pl = plan.placements[pi]
    if pi > 0 {
      sb.write_string(",")
    }
    sb.write_string("{\"layer_id\":\"")
    sb.write_string(pl.layer_id)
    sb.write_string("\",\"plane\":\"")
    sb.write_string(pl.plane.label())
    sb.write_string("\",\"z\":")
    sb.write_string(pl.z_order.to_string())
    sb.write_string(",\"grow\":")
    sb.write_string(pl.grow_exact.to_double().to_string())
    sb.write_string(",\"grow_2dp\":\"")
    sb.write_string(@vp.display_round_2dp(pl.grow_exact))
    sb.write_string("\",\"pivot_x\":")
    sb.write_string(pl.pivot_x.to_double().to_string())
    sb.write_string(",\"screen_offset_x\":")
    sb.write_string(pl.screen_offset_x.to_double().to_string())
    sb.write_string(",\"backing_offset_x\":")
    sb.write_string(pl.backing_offset_x.to_string())
    sb.write_string(",\"vis_left_x\":")
    sb.write_string(pl.visible_left_x.to_double().to_string())
    sb.write_string(",\"vis_right_x\":")
    sb.write_string(pl.visible_right_x.to_double().to_string())
    sb.write_string(",\"phase_x_r\":")
    sb.write_string(pl.phase_x_r.to_double().to_string())
    sb.write_string("}")
    pi += 1
  }
  sb.write_string("],\"draws\":[")
  let mut di = 0
  while di < plan.draws.length() {
    let d = plan.draws[di]
    if di > 0 {
      sb.write_string(",")
    }
    sb.write_string("{\"layer_id\":\"")
    sb.write_string(d.layer_id)
    sb.write_string("\",\"local_x\":")
    sb.write_string(d.viewport_local_x.to_double().to_string())
    sb.write_string(",\"local_y\":")
    sb.write_string(d.viewport_local_y.to_double().to_string())
    sb.write_string(",\"draw_w\":")
    sb.write_string(d.draw_width.to_double().to_string())
    sb.write_string(",\"draw_h\":")
    sb.write_string(d.draw_height.to_double().to_string())
    sb.write_string(",\"uv_off_x\":")
    sb.write_string(d.uv_offset_x.to_double().to_string())
    sb.write_string(",\"uv_off_y\":")
    sb.write_string(d.uv_offset_y.to_double().to_string())
    sb.write_string(",\"uv_scale_x\":")
    sb.write_string(d.uv_scale_x.to_double().to_string())
    sb.write_string(",\"uv_scale_y\":")
    sb.write_string(d.uv_scale_y.to_double().to_string())
    sb.write_string(",\"repeat_flags\":")
    let rf = (if d.repeat_x { 1 } else { 0 }) | (if d.repeat_y { 2 } else { 0 })
    sb.write_string(rf.to_string())
    sb.write_string(",\"haze_mode\":")
    sb.write_string(d.haze_mode.code().to_string())
    sb.write_string(",\"haze_amount\":")
    sb.write_string(d.haze_amount.to_double().to_string())
    sb.write_string(",\"haze_mist\":")
    sb.write_string(d.haze_mist.to_double().to_string())
    sb.write_string(",\"haze_strength\":")
    sb.write_string(d.haze_strength.to_double().to_string())
    sb.write_string(",\"art_top\":")
    sb.write_string(d.art_top.to_string())
    sb.write_string(",\"art_bottom\":")
    sb.write_string(d.art_bottom.to_string())
    sb.write_string(",\"art_height\":")
    sb.write_string(d.art_height.to_string())
    sb.write_string(",\"ubo_len\":")
    sb.write_string(d.layer_ubo_bytes.length().to_string())
    sb.write_string("}")
    di += 1
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
#export_name("parallax_eval_haze_json")
pub fn parallax_eval_haze_json(
  src_r : Double,
  src_g : Double,
  src_b : Double,
  src_a : Double,
  src_a_u8 : Int,
  art_row : Int,
  screen_row : Int,
  sky_r : Double,
  sky_g : Double,
  sky_b : Double,
  amount : Double,
  mist : Double,
  strength : Double,
  art_top : Int,
  art_bottom : Int,
  art_height : Int,
  mode_code : Int,
  bypass : Bool,
) -> String {
  let lut = match
    @vp.build_sky_row_lut_linear("single", 1, 1, [
      @v5p.LinearRgba::new(sky_r, sky_g, sky_b, 1.0),
    ]) {
    Ok(l) => l
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let mode = if mode_code == 2 {
    @vp.ScreenRow
  } else if mode_code == 1 {
    @vp.AlignedArtRow
  } else {
    @vp.Disabled
  }
  let cfg : @vp.LayerHazeConfig = {
    mode,
    amount,
    mist,
    strength,
    art_top,
    art_bottom,
    art_height,
    atlas_offset_y: 0,
    has_visible_art: true,
  }
  match
    @vp.apply_haze_pixel(
      "eval",
      @v5p.LinearRgba::new(src_r, src_g, src_b, src_a),
      src_a_u8,
      art_row,
      screen_row,
      lut,
      cfg,
      bypass,
    ) {
    Err(e) => "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
    Ok((px, a_u8)) => {
      let sr = @v5p.quantize_unorm8(@v5p.linear_to_srgb_channel(px.r))
      let sg = @v5p.quantize_unorm8(@v5p.linear_to_srgb_channel(px.g))
      let sb = @v5p.quantize_unorm8(@v5p.linear_to_srgb_channel(px.b))
      "{\"ok\":true,\"r\":" +
      px.r.to_string() +
      ",\"g\":" +
      px.g.to_string() +
      ",\"b\":" +
      px.b.to_string() +
      ",\"a\":" +
      px.a.to_string() +
      ",\"a_u8\":" +
      a_u8.to_string() +
      ",\"srgb_r\":" +
      sr.to_string() +
      ",\"srgb_g\":" +
      sg.to_string() +
      ",\"srgb_b\":" +
      sb.to_string() +
      "}"
    }
  }
}

///|
#export_name("parallax_admit_evidence_json")
pub fn parallax_admit_evidence_json(
  tree_hex : String,
  receipt_tree_hex : String,
  plan_gen : Int,
  obs_gen : Int,
  adapter_present : Bool,
  is_fallback_code : Int,
  known_sw : Bool,
  webgl2_live : Bool,
  static_cp : Bool,
  req_hw : Bool,
  claimed_verdict : String,
) -> String {
  let profile = @vp.ParallaxViewportProfile::default()
  let planner = match
    @vp.ParallaxPlanner::new(profile, [make_bridge_scene_layers()[4]]) {
    Ok(p) => p
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let vp = match @canvas.compute_viewport_snapshot(320, 180, 1.0, 1) {
    Ok(v) => v
    Err(_) => return "{\"ok\":false,\"error\":\"INVALID_VIEWPORT\"}"
  }
  let snap : @vp.ParallaxCameraSnapshot = {
    frame: {
      tree: tree_hex,
      scene_revision: bridge_sha_hex,
      artifact_sha256: bridge_sha_hex,
      clip: "parallax-live",
      rational_sample: { num: 0, den: 1 },
      scene_ticket: 1,
      renderer_generation: plan_gen,
      profile_sha256: bridge_sha_hex,
    },
    viewport: vp,
    center_x: @vp.Rational::from_int(160),
    center_y: @vp.Rational::from_int(90),
    zoom: @vp.Rational::one(),
    haze_strength_override: None,
  }
  let plan = match planner.commit_frame(snap, make_bridge_sky_lut(180)) {
    Ok(p) => p
    Err(e) => return "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
  let fb : Bool? = if is_fallback_code == 1 {
    Some(true)
  } else if is_fallback_code == 0 {
    Some(false)
  } else {
    None
  }
  let obs : @v5r.HardwareAdapterObservation = {
    adapter_present,
    is_fallback_adapter: fb,
    vendor: if known_sw { "google" } else { "" },
    architecture: if known_sw { "swiftshader" } else { "" },
    device: if known_sw { "swiftshader" } else { "" },
    description: if known_sw { "SwiftShader" } else { "" },
    native_submit_verified: adapter_present,
    host_graphics_corroborated: false,
    known_software_renderer: known_sw,
    webgl2_live,
    static_checkpoint_rendered: static_cp,
  }
  let v = match @v5r.EvidenceVerdict::parse(claimed_verdict) {
    Some(ver) => ver
    None => @v5r.Unknown
  }
  let req : @v5r.ReceiptAttachmentRequest = {
    requirement_id: "SWBP-045",
    candidate_tree: tree_hex,
    receipt_tree: receipt_tree_hex,
    expected_scope: @v5r.Empirical,
    receipt_scope: @v5r.Empirical,
    observed_verdict: v,
    claimed_verdict: v,
    observed_tier: @v5r.L0,
    claimed_tier: @v5r.L0,
    receipt_path: "receipts/parallax.json",
    receipt_sha256: bridge_sha_hex,
  }
  match @vp.admit_parallax_browser_evidence(plan, obs_gen, obs, req_hw, req) {
    Ok((cls, _)) =>
      "{\"ok\":true,\"classification\":\"" + cls.label() + "\"}"
    Err(e) => "{\"ok\":false,\"error\":\"" + e.code() + "\"}"
  }
}
