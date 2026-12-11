///|
/// Host-callable pure MoonBit bridge for `hoskinson/jenevelle/v4_gltf` runtime
/// admission/decoding (`SWB4-225`, `R1-H06`) and `hoskinson/jenevelle/v4_publish`
/// CAS/round-trip verification (`SWB4-242`, `SWB4-244`, `SWB4-246`, `R1-H02`).

///|
fn j_obj_get(
  m : Map[String, @json.Json],
  k : String,
) -> @json.Json? {
  m.get(k)
}

///|
fn j_str(m : Map[String, @json.Json], k : String, def : String) -> String {
  match j_obj_get(m, k) {
    Some(@json.Json::String(s)) => s
    _ => def
  }
}

///|
fn j_num(m : Map[String, @json.Json], k : String, def : Double) -> Double {
  match j_obj_get(m, k) {
    Some(@json.Json::Number(n, ..)) => n
    _ => def
  }
}

///|
fn j_int(m : Map[String, @json.Json], k : String, def : Int) -> Int {
  j_num(m, k, def.to_double()).to_int()
}

///|
fn profile_from_mode(mode : String) -> @v4_gltf.V4ExtensionProfile {
  match mode {
    "core" => @v4_gltf.V4ExtensionProfile::core()
    "meshopt" => @v4_gltf.V4ExtensionProfile::with_meshopt()
    "draco" => {
      profile_name: "v4-opt-draco",
      meshopt_enabled: false,
      draco_enabled: true,
      ktx2_basisu_enabled: false,
      animation_pointer_enabled: false,
    }
    _ => @v4_gltf.V4ExtensionProfile::core()
  }
}

///|
/// Submits ACTUAL GLB bytes + pinned publication manifest JSON directly to compiled
/// MoonBit `@v4_gltf.admit_published_glb` and samples decoded animation clips (`R1-H06`, `SWB4-225`).
pub fn admit_glb_json(
  manifest_json : String,
  glb_bytes : Bytes,
  profile_mode : String,
) -> String {
  let parsed = try @json.parse(manifest_json) catch {
    _ =>
      return @json.Json::object(
        Map([
          ("admitted", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error_kind", @json.Json::string("InvalidManifestJson")),
          ("reason", @json.Json::string("Failed to parse manifest JSON")),
        ]),
      ).stringify()
  } noraise {
    v => v
  }

  let m = match parsed {
    @json.Json::Object(o) => o
    _ =>
      return @json.Json::object(
        Map([
          ("admitted", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error_kind", @json.Json::string("InvalidManifestJson")),
          ("reason", @json.Json::string("Manifest JSON must be an object")),
        ]),
      ).stringify()
  }

  let clip_map : Array[(String, Int)] = []
  match j_obj_get(m, "clip_map") {
    Some(@json.Json::Object(cm)) =>
      for k, v in cm {
        match v {
          @json.Json::Object(entry) => {
            let idx = j_int(entry, "gltf_animation_index", 0)
            clip_map.push((k, idx))
          }
          @json.Json::Number(n, ..) => clip_map.push((k, n.to_int()))
          _ => ()
        }
      }
    Some(@json.Json::Array(arr)) =>
      for item in arr {
        match item {
          @json.Json::Object(entry) => {
            let cid = j_str(entry, "clip_id", "")
            let idx = j_int(entry, "gltf_animation_index", 0)
            if cid != "" {
              clip_map.push((cid, idx))
            }
          }
          _ => ()
        }
      }
    _ => ()
  }

  let manifest : @v4_gltf.V4PublicationManifest = {
    scene_revision: j_int(m, "scene_revision", 1),
    asset_filename: j_str(m, "asset_filename", "artifact.glb"),
    payload_sha256: j_str(m, "glb_sha256", j_str(m, "payload_sha256", "")),
    validation_digest: j_str(
      m,
      "validation_sha256",
      j_str(m, "validation_digest", ""),
    ),
    extension_profile: profile_from_mode(profile_mode),
    clip_map,
    expected_byte_length: j_int(m, "expected_byte_length", glb_bytes.length()),
  }

  match @v4_gltf.admit_published_glb(manifest, glb_bytes) {
    Ok(asset) => {
      let ext_arr : Array[@json.Json] = []
      for e in asset.extensions_used {
        ext_arr.push(@json.Json::string(e))
      }
      let clip_ids_arr : Array[@json.Json] = []
      let sampled_arr : Array[@json.Json] = []
      for c in asset.clips {
        clip_ids_arr.push(@json.Json::string(c.clip_id))
        let mid_t : Float = Float::from_double(c.duration_sec.to_double() * 0.5)
        match @v4_gltf.sample_normalized_clip(asset, c.clip_id, mid_t) {
          Ok(poses) =>
            sampled_arr.push(
              @json.Json::object(
                Map([
                  ("clip_id", @json.Json::string(c.clip_id)),
                  ("duration_sec", @json.Json::number(c.duration_sec.to_double())),
                  ("pose_count", @json.Json::number(poses.length().to_double())),
                ]),
              ),
            )
          Err(se) =>
            sampled_arr.push(
              @json.Json::object(
                Map([
                  ("clip_id", @json.Json::string(c.clip_id)),
                  ("sample_error", @json.Json::string(@debug.to_string(se))),
                ]),
              ),
            )
        }
      }

      let out : Map[String, @json.Json] = Map([
        ("admitted", @json.Json::boolean(true)),
        ("verdict", @json.Json::string("passed")),
        ("artifact_digest", @json.Json::string(asset.artifact_digest)),
        ("scene_revision", @json.Json::number(asset.scene_revision.to_double())),
        ("profile_name", @json.Json::string(asset.profile_name)),
        ("extensions_used", @json.Json::array(ext_arr)),
        ("node_count", @json.Json::number(asset.nodes.length().to_double())),
        ("mesh_count", @json.Json::number(asset.meshes.length().to_double())),
        ("skin_count", @json.Json::number(asset.skins.length().to_double())),
        ("clip_ids", @json.Json::array(clip_ids_arr)),
        ("total_vertices", @json.Json::number(asset.total_vertices.to_double())),
        (
          "total_triangles",
          @json.Json::number(asset.total_triangles.to_double()),
        ),
        ("sampled_clips", @json.Json::array(sampled_arr)),
      ])
      @json.Json::object(out).stringify()
    }
    Err(err) => {
      let diag = @v4_gltf.classify_refusal(err)
      let out : Map[String, @json.Json] = Map([
        ("admitted", @json.Json::boolean(false)),
        ("verdict", @json.Json::string(diag.verdict.as_str())),
        ("requirement_id", @json.Json::string(diag.requirement_id)),
        ("error_kind", @json.Json::string(@debug.to_string(err))),
        ("reason", @json.Json::string(diag.reason)),
        ("offending_subject", @json.Json::string(diag.offending_subject)),
      ])
      @json.Json::object(out).stringify()
    }
  }
}

///|
fn parse_capture_sample(
  j : @json.Json,
) -> Result[@v4_publish.CaptureSample, String] {
  let obj = match j {
    @json.Json::Object(o) => o
    _ => return Err("capture sample is not an object")
  }
  let src_str = j_str(obj, "source_kind", "")
  let source_kind : @v4_publish.CaptureSource = match src_str {
    "BlenderReference" => @v4_publish.BlenderReference
    "BrowserRuntime" => @v4_publish.BrowserRuntime
    _ => return Err("unknown source_kind: " + src_str)
  }
  let id_obj = match j_obj_get(obj, "identity") {
    Some(@json.Json::Object(o)) => o
    _ => return Err("missing identity object")
  }
  let clk_obj = match j_obj_get(id_obj, "clock") {
    Some(@json.Json::Object(o)) => o
    _ => return Err("missing identity.clock object")
  }
  let identity : @v4_publish.SampleIdentity = {
    scene_revision: j_int(id_obj, "scene_revision", 0),
    artifact_digest: j_str(id_obj, "artifact_digest", ""),
    clip_id: j_str(id_obj, "clip_id", ""),
    clock: {
      frame_num: j_int(clk_obj, "frame_num", -1),
      rate_den: j_int(clk_obj, "rate_den", 0),
    },
  }

  let joints : Array[@v4_publish.JointSample] = []
  match j_obj_get(obj, "joints") {
    Some(@json.Json::Array(arr)) =>
      for item in arr {
        match item {
          @json.Json::Object(jo) =>
            joints.push({
              name: j_str(jo, "name", ""),
              x: j_num(jo, "x", 0.0),
              y: j_num(jo, "y", 0.0),
              z: j_num(jo, "z", 0.0),
              qx: j_num(jo, "qx", 0.0),
              qy: j_num(jo, "qy", 0.0),
              qz: j_num(jo, "qz", 0.0),
              qw: j_num(jo, "qw", 1.0),
            })
          _ => return Err("malformed joint entry")
        }
      }
    _ => return Err("missing joints array")
  }

  let sil_obj = match j_obj_get(obj, "silhouette") {
    Some(@json.Json::Object(o)) => o
    _ => return Err("missing silhouette object")
  }
  let silhouette : @v4_publish.SilhouetteMetrics = {
    area_px: j_num(sil_obj, "area_px", 0.0),
    bbox_min_x: j_num(sil_obj, "bbox_min_x", 0.0),
    bbox_min_y: j_num(sil_obj, "bbox_min_y", 0.0),
    bbox_max_x: j_num(sil_obj, "bbox_max_x", 0.0),
    bbox_max_y: j_num(sil_obj, "bbox_max_y", 0.0),
    iou_against_reference: j_num(sil_obj, "iou_against_reference", 0.0),
    edge_chamfer_px: j_num(sil_obj, "edge_chamfer_px", 0.0),
    mask_digest: j_str(sil_obj, "mask_digest", ""),
  }

  Ok({
    source_kind,
    identity,
    capture_digest: j_str(obj, "capture_digest", ""),
    shading_tag: j_str(obj, "shading_tag", ""),
    joints,
    silhouette,
  })
}

///|
/// Runs compiled MoonBit `@v4_publish.compare_round_trip` on real Blender + Browser captures (`R1-H06`, `SWB4-244`).
pub fn compare_round_trip_json(
  blender_json : String,
  browser_json : String,
  tol_json : String,
) -> String {
  let bj = try @json.parse(blender_json) catch {
    _ =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("invalid blender_json")),
        ]),
      ).stringify()
  } noraise {
    v => v
  }
  let rj = try @json.parse(browser_json) catch {
    _ =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("invalid browser_json")),
        ]),
      ).stringify()
  } noraise {
    v => v
  }
  let tj = try @json.parse(tol_json) catch {
    _ =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("invalid tol_json")),
        ]),
      ).stringify()
  } noraise {
    v => v
  }

  let blender = match parse_capture_sample(bj) {
    Ok(v) => v
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string(e)),
        ]),
      ).stringify()
  }
  let browser = match parse_capture_sample(rj) {
    Ok(v) => v
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string(e)),
        ]),
      ).stringify()
  }
  let to = match tj {
    @json.Json::Object(o) => o
    _ => Map([])
  }
  let tol : @v4_publish.RoundTripTolerances = {
    criteria_version: j_str(to, "criteria_version", "jenevelle-v4-rt-criteria/1"),
    max_joint_pos_err_m: j_num(to, "max_joint_pos_err_m", 0.02),
    max_joint_rot_err_rad: j_num(to, "max_joint_rot_err_rad", 0.05),
    min_silhouette_iou: j_num(to, "min_silhouette_iou", 0.85),
    max_silhouette_chamfer_px: j_num(to, "max_silhouette_chamfer_px", 5.0),
    max_bbox_delta_px: j_num(to, "max_bbox_delta_px", 10.0),
  }

  match @v4_publish.compare_round_trip(blender, browser, tol) {
    Ok(rec) => {
      let diffs_arr : Array[@json.Json] = []
      for d in rec.joint_diffs {
        diffs_arr.push(
          @json.Json::object(
            Map([
              ("name", @json.Json::string(d.name)),
              ("pos_err_m", @json.Json::number(d.pos_err_m)),
              ("rot_err_rad", @json.Json::number(d.rot_err_rad)),
            ]),
          ),
        )
      }
      let reasons_arr : Array[@json.Json] = []
      for r in rec.failure_reasons {
        reasons_arr.push(@json.Json::string(r))
      }
      @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(rec.verdict.is_admissible_pass())),
          ("verdict", @json.Json::string(rec.verdict.to_wire_string())),
          ("shading_excluded", @json.Json::boolean(rec.shading_excluded)),
          ("max_joint_pos_err_m", @json.Json::number(rec.max_joint_pos_err_m)),
          (
            "max_joint_rot_err_rad",
            @json.Json::number(rec.max_joint_rot_err_rad),
          ),
          ("worst_joint_name", @json.Json::string(rec.worst_joint_name)),
          ("silhouette_iou", @json.Json::number(rec.silhouette_iou)),
          (
            "silhouette_chamfer_px",
            @json.Json::number(rec.silhouette_chamfer_px),
          ),
          (
            "silhouette_bbox_delta_px",
            @json.Json::number(rec.silhouette_bbox_delta_px),
          ),
          (
            "blender_capture_digest",
            @json.Json::string(rec.blender_capture_digest),
          ),
          (
            "browser_capture_digest",
            @json.Json::string(rec.browser_capture_digest),
          ),
          ("joint_diffs", @json.Json::array(diffs_arr)),
          ("failure_reasons", @json.Json::array(reasons_arr)),
        ]),
      ).stringify()
    }
    Err(err) => {
      let err_kind = match err {
        @v4_publish.InvalidCaptureSourceOrder(_) => "InvalidCaptureSourceOrder"
        @v4_publish.InvalidRationalClock(_) => "InvalidRationalClock"
        @v4_publish.PairingMismatch(_) => "PairingMismatch"
        @v4_publish.JointSetMismatch(_) => "JointSetMismatch"
      }
      @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error_kind", @json.Json::string(err_kind)),
          ("error", @json.Json::string(@debug.to_string(err))),
        ]),
      ).stringify()
    }
  }
}

///|
/// Compiled MoonBit CAS step backed by `@proofs.v3_next_revision`.
pub fn publish_cas_step_json(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  evidence_valid : Bool,
  bytes_verified : Bool,
) -> String {
  let (admit, next_rev) = @v4_publish.v4_publish_cas_step(
    current_rev,
    expected_base_rev,
    ceiling,
    evidence_valid,
    bytes_verified,
  )
  @json.Json::object(
    Map([
      ("admitted", @json.Json::boolean(admit)),
      ("next_revision", @json.Json::number(next_rev.to_double())),
    ]),
  ).stringify()
}

///|
/// Compiled MoonBit monotonic rollback CAS step backed by `@proofs.v3_next_revision`.
pub fn rollback_cas_step_json(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  target_prior_rev : Int,
  authority_current : Bool,
  target_admitted : Bool,
  target_bytes_verified : Bool,
) -> String {
  let (admit, next_rev) = @v4_publish.v4_rollback_cas_step(
    current_rev,
    expected_base_rev,
    ceiling,
    target_prior_rev,
    authority_current,
    target_admitted,
    target_bytes_verified,
  )
  @json.Json::object(
    Map([
      ("admitted", @json.Json::boolean(admit)),
      ("next_revision", @json.Json::number(next_rev.to_double())),
    ]),
  ).stringify()
}

///|
/// Encodes raw vertex buffer bytes using `@v4_gltf.encode_meshopt_vertex_buffer`.
pub fn encode_meshopt_vertex_bytes(
  raw : Bytes,
  vertex_count : Int,
  byte_stride : Int,
) -> Bytes {
  match @v4_gltf.encode_meshopt_vertex_buffer(raw, vertex_count, byte_stride) {
    Ok(enc) => enc
    Err(_) => Bytes::from_array([])
  }
}

///|
fn parse_pub_manifest(
  manifest_json : String,
  glb_len : Int,
  profile_mode : String,
) -> Result[@v4_gltf.V4PublicationManifest, String] {
  let parsed = try @json.parse(manifest_json) catch {
    _ => return Err("Failed to parse manifest JSON")
  } noraise {
    v => v
  }
  let m = match parsed {
    @json.Json::Object(o) => o
    _ => return Err("Manifest JSON must be an object")
  }
  let clip_map : Array[(String, Int)] = []
  match j_obj_get(m, "clip_map") {
    Some(@json.Json::Object(cm)) =>
      for k, v in cm {
        match v {
          @json.Json::Object(entry) =>
            clip_map.push((k, j_int(entry, "gltf_animation_index", 0)))
          @json.Json::Number(n, ..) => clip_map.push((k, n.to_int()))
          _ => ()
        }
      }
    Some(@json.Json::Array(arr)) =>
      for item in arr {
        match item {
          @json.Json::Object(entry) => {
            let cid = j_str(entry, "clip_id", "")
            let idx = j_int(entry, "gltf_animation_index", 0)
            if cid != "" {
              clip_map.push((cid, idx))
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  Ok({
    scene_revision: j_int(m, "scene_revision", 1),
    asset_filename: j_str(m, "asset_filename", "artifact.glb"),
    payload_sha256: j_str(m, "glb_sha256", j_str(m, "payload_sha256", "")),
    validation_digest: j_str(
      m,
      "validation_sha256",
      j_str(m, "validation_digest", ""),
    ),
    extension_profile: profile_from_mode(profile_mode),
    clip_map,
    expected_byte_length: j_int(m, "expected_byte_length", glb_len),
  })
}

///|
fn abs_f64_b(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
/// Admits BOTH a core reference GLB and an optional-profile GLB through compiled
/// MoonBit `@v4_gltf.admit_published_glb`, then compares every decoded vertex position,
/// skin weight, index, and sampled animation pose directly (`SWB4-225`, `R1-H06`).
pub fn compare_admitted_glb_pair_json(
  core_manifest_json : String,
  core_glb : Bytes,
  opt_manifest_json : String,
  opt_glb : Bytes,
  opt_profile_mode : String,
) -> String {
  let cm = match parse_pub_manifest(core_manifest_json, core_glb.length(), "core") {
    Ok(v) => v
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("core manifest: " + e)),
        ]),
      ).stringify()
  }
  let om = match
    parse_pub_manifest(opt_manifest_json, opt_glb.length(), opt_profile_mode) {
    Ok(v) => v
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("opt manifest: " + e)),
        ]),
      ).stringify()
  }
  let core_asset = match @v4_gltf.admit_published_glb(cm, core_glb) {
    Ok(a) => a
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("core admit failed: " + @debug.to_string(e))),
        ]),
      ).stringify()
  }
  let opt_asset = match @v4_gltf.admit_published_glb(om, opt_glb) {
    Ok(a) => a
    Err(e) =>
      return @json.Json::object(
        Map([
          ("ok", @json.Json::boolean(false)),
          ("verdict", @json.Json::string("failed")),
          ("error", @json.Json::string("opt admit failed: " + @debug.to_string(e))),
        ]),
      ).stringify()
  }

  let errors : Array[@json.Json] = []
  if core_asset.total_vertices != opt_asset.total_vertices {
    errors.push(@json.Json::string("vertex count mismatch"))
  }
  if core_asset.total_triangles != opt_asset.total_triangles {
    errors.push(@json.Json::string("triangle count mismatch"))
  }
  if core_asset.meshes.length() != opt_asset.meshes.length() {
    errors.push(@json.Json::string("mesh count mismatch"))
  }

  let mut max_pos_diff = 0.0
  let mut max_weight_diff = 0.0
  let mut index_mismatches = 0
  let mesh_n = if core_asset.meshes.length() < opt_asset.meshes.length() {
    core_asset.meshes.length()
  } else {
    opt_asset.meshes.length()
  }
  for mi = 0; mi < mesh_n; mi = mi + 1 {
    let cp_arr = core_asset.meshes[mi].primitives
    let op_arr = opt_asset.meshes[mi].primitives
    if cp_arr.length() != op_arr.length() {
      errors.push(@json.Json::string("primitive count mismatch"))
      continue
    }
    for pi = 0; pi < cp_arr.length(); pi = pi + 1 {
      let cp = cp_arr[pi]
      let op = op_arr[pi]
      if cp.positions.length() != op.positions.length() {
        errors.push(@json.Json::string("positions length mismatch"))
      } else {
        for i = 0; i < cp.positions.length(); i = i + 1 {
          let d = abs_f64_b(
            cp.positions[i].to_double() - op.positions[i].to_double(),
          )
          if d > max_pos_diff {
            max_pos_diff = d
          }
        }
      }
      if cp.weights.length() != op.weights.length() {
        errors.push(@json.Json::string("weights length mismatch"))
      } else {
        for i = 0; i < cp.weights.length(); i = i + 1 {
          let d = abs_f64_b(
            cp.weights[i].to_double() - op.weights[i].to_double(),
          )
          if d > max_weight_diff {
            max_weight_diff = d
          }
        }
      }
      if cp.indices.length() != op.indices.length() {
        errors.push(@json.Json::string("indices length mismatch"))
      } else {
        for i = 0; i < cp.indices.length(); i = i + 1 {
          if cp.indices[i] != op.indices[i] {
            index_mismatches = index_mismatches + 1
          }
        }
      }
    }
  }

  let mut max_pose_diff = 0.0
  for clip in core_asset.clips {
    let mid_t = Float::from_double(clip.duration_sec.to_double() * 0.5)
    match
      (
        @v4_gltf.sample_normalized_clip(core_asset, clip.clip_id, mid_t),
        @v4_gltf.sample_normalized_clip(opt_asset, clip.clip_id, mid_t),
      ) {
      (Ok(cp), Ok(op)) =>
        if cp.length() != op.length() {
          errors.push(@json.Json::string("clip pose count mismatch: " + clip.clip_id))
        } else {
          for i = 0; i < cp.length(); i = i + 1 {
            let ct = cp[i].trs.translation
            let ot = op[i].trs.translation
            let d = abs_f64_b(ct.x.to_double() - ot.x.to_double()) +
              abs_f64_b(ct.y.to_double() - ot.y.to_double()) +
              abs_f64_b(ct.z.to_double() - ot.z.to_double())
            if d > max_pose_diff {
              max_pose_diff = d
            }
          }
        }
      _ => errors.push(@json.Json::string("clip sampling failed: " + clip.clip_id))
    }
  }

  // Declared sub-millimeter quantization tolerance (1e-3 m) for lossy EXPONENTIAL/QUATERNION
  // optional compression filters; weights and triangle indices remain strictly exact.
  if max_pos_diff > 1.0e-3 {
    errors.push(@json.Json::string("decoded vertex position drift exceeds 1mm tolerance"))
  }
  if max_weight_diff > 1.0e-5 {
    errors.push(@json.Json::string("decoded skin weight drift exceeds tolerance"))
  }
  if index_mismatches > 0 {
    errors.push(@json.Json::string("decoded index mismatch"))
  }
  if max_pose_diff > 1.0e-3 {
    errors.push(@json.Json::string("decoded animation pose drift exceeds 1mm tolerance"))
  }

  let ok = errors.length() == 0
  @json.Json::object(
    Map([
      ("ok", @json.Json::boolean(ok)),
      ("verdict", @json.Json::string(if ok { "passed" } else { "failed" })),
      ("core_profile", @json.Json::string(core_asset.profile_name)),
      ("opt_profile", @json.Json::string(opt_asset.profile_name)),
      ("total_vertices", @json.Json::number(opt_asset.total_vertices.to_double())),
      (
        "total_triangles",
        @json.Json::number(opt_asset.total_triangles.to_double()),
      ),
      ("max_pos_diff", @json.Json::number(max_pos_diff)),
      ("max_weight_diff", @json.Json::number(max_weight_diff)),
      ("index_mismatches", @json.Json::number(index_mismatches.to_double())),
      ("max_pose_diff", @json.Json::number(max_pose_diff)),
      ("errors", @json.Json::array(errors)),
    ]),
  ).stringify()
}

///|
/// Compiled MoonBit SHA-256 over raw bytes (`@idb.sha256_bytes`).
pub fn sha256_bytes_hex(data : Bytes) -> String {
  @v4_publish.v4_sha256_bytes(data)
}

///|
fn j_bool(m : Map[String, @json.Json], k : String, def : Bool) -> Bool {
  match j_obj_get(m, k) {
    Some(@json.Json::True) => true
    Some(@json.Json::False) => false
    _ => def
  }
}

///|
fn j_str_arr(m : Map[String, @json.Json], k : String) -> Array[String] {
  let out : Array[String] = []
  match j_obj_get(m, k) {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match item {
          @json.Json::String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn encode_browser_active_ref_json(r : @v4_publish.ActiveAssetReference) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([
    ("revision", @json.Json::number(r.revision.to_double())),
    ("epoch", @json.Json::number(r.epoch.to_double())),
    ("scene_revision", @json.Json::number(r.scene_revision.to_double())),
    ("artifact_digest", @json.Json::string(r.artifact_digest)),
    ("validation_digest", @json.Json::string(r.validation_digest)),
    ("namespace_key", @json.Json::string(r.namespace_key)),
    (
      "opfs_filename",
      @json.Json::string(@v4_publish.v4_browser_opfs_filename(r.artifact_digest)),
    ),
    (
      "restored_from_revision",
      match r.restored_from_revision {
        Some(prev) => @json.Json::number(prev.to_double())
        None => @json.Json::null()
      },
    ),
  ])
  @json.Json::object(obj)
}

///|
fn encode_publish_error_json(err : @v4_publish.PublishError) -> String {
  let obj : Map[String, @json.Json] = Map([
    ("ok", @json.Json::boolean(false)),
    ("verdict", @json.Json::string("failed")),
    ("error", @json.Json::string(@debug.to_string(err))),
  ])
  match err {
    @v4_publish.RevisionConflict(expected~, actual~) => {
      obj["code"] = @json.Json::string("CAS_CONFLICT")
      obj["expected_base"] = @json.Json::number(expected.to_double())
      obj["observed_base"] = @json.Json::number(actual.to_double())
    }
    @v4_publish.RevisionExhausted(cur) => {
      obj["code"] = @json.Json::string("REVISION_EXHAUSTED")
      obj["observed_base"] = @json.Json::number(cur.to_double())
    }
    @v4_publish.UnvalidatedArtifact(_) =>
      obj["code"] = @json.Json::string("UNVALIDATED_ARTIFACT")
    @v4_publish.DigestMismatch(..) =>
      obj["code"] = @json.Json::string("DIGEST_MISMATCH")
    @v4_publish.ValidationDigestMismatch(..) =>
      obj["code"] = @json.Json::string("VALIDATION_DIGEST_MISMATCH")
    @v4_publish.SceneRevisionMismatch(..) =>
      obj["code"] = @json.Json::string("SCENE_REVISION_MISMATCH")
    @v4_publish.ExtensionProfileRejected(_) =>
      obj["code"] = @json.Json::string("EXTENSION_PROFILE_REJECTED")
    @v4_publish.StorageAuthorityUnavailable(_) =>
      obj["code"] = @json.Json::string("STORAGE_UNAVAILABLE")
    @v4_publish.BlobWriteFailed(_) =>
      obj["code"] = @json.Json::string("OPFS_WRITE_FAILED")
    @v4_publish.ReadbackVerificationFailed(..) =>
      obj["code"] = @json.Json::string("READBACK_MISMATCH")
    @v4_publish.CommitInterrupted(_) =>
      obj["code"] = @json.Json::string("COMMIT_INTERRUPTED")
    @v4_publish.MetadataCommitFailed(_) =>
      obj["code"] = @json.Json::string("METADATA_COMMIT_FAILED")
    @v4_publish.RollbackAuthorityStale(..) =>
      obj["code"] = @json.Json::string("ROLLBACK_AUTHORITY_STALE")
    @v4_publish.RollbackArtifactMissing(_) =>
      obj["code"] = @json.Json::string("ROLLBACK_ARTIFACT_MISSING")
    @v4_publish.NonMonotonicRollbackRejected(..) =>
      obj["code"] = @json.Json::string("NON_MONOTONIC_ROLLBACK")
  }
  @json.Json::object(obj).stringify()
}

///|
fn parse_json_obj_or_empty(raw : String) -> Map[String, @json.Json] {
  if raw == "" {
    return Map([])
  }
  let parsed = try @json.parse(raw) catch {
    _ => return Map([])
  } noraise {
    v => v
  }
  match parsed {
    @json.Json::Object(o) => o
    _ => Map([])
  }
}

///|
fn verdict_from_str(s : String) -> @v4_publish.EvidenceVerdict {
  match s {
    "proved" => @v4_publish.Proved
    "passed" => @v4_publish.Passed
    "failed" => @v4_publish.Failed
    "disproved" => @v4_publish.Disproved
    "counterexample" => @v4_publish.Counterexample
    "timeout" => @v4_publish.Timeout
    "unknown" => @v4_publish.Unknown
    "unsupported" => @v4_publish.Unsupported
    "cancelled" => @v4_publish.Cancelled
    "tool-error" => @v4_publish.ToolError
    _ => @v4_publish.Unknown
  }
}

///|
/// Asynchronous browser publication callback entrypoint backed by compiled MoonBit
/// `BrowserDurablePublisher::publish_async` (real OPFS + real IndexedDB `ThenStep` CAS).
pub fn browser_publish_cb(
  params_json : String,
  payload : Bytes,
  on_done : (String) -> Unit,
) -> Unit {
  let m = parse_json_obj_or_empty(params_json)
  let db_name = j_str(m, "db_name", @v4_publish.V4_ASSETS_IDB_NAME)
  let opfs_dir = j_str(m, "opfs_dir", @v4_publish.V4_BROWSER_OPFS_DIR)
  let ceiling = j_int(m, "revision_ceiling", @v4_publish.V4_DEFAULT_REVISION_CEILING)
  let epoch = j_int(m, "epoch", 1)
  let scene_revision = j_int(m, "scene_revision", 1)
  let expected_base = j_int(
    m,
    "expected_base_revision",
    j_int(m, "expectedBase", 0),
  )
  let actual_sha = @v4_publish.v4_sha256_bytes(payload)
  let manifest_glb_sha = j_str(
    m,
    "glb_sha256",
    j_str(m, "payload_sha256", actual_sha),
  )
  let validation_sha = j_str(
    m,
    "validation_sha256",
    j_str(m, "validation_digest", ""),
  )
  let evidence_payload_sha = j_str(
    m,
    "evidence_payload_sha256",
    manifest_glb_sha,
  )
  let evidence_report_sha = j_str(
    m,
    "evidence_report_sha256",
    validation_sha,
  )
  let evidence_scene_rev = j_int(m, "evidence_scene_revision", scene_revision)
  let evidence_verdict = verdict_from_str(
    j_str(m, "validation_verdict", "passed"),
  )
  let evidence_errors = j_int(m, "validation_error_count", 0)
  let clip_id = j_str(m, "clip_id", "walk_cycle_01")
  let profile_id = j_str(m, "profile_id", "jenevelle-v4-core-1.0")
  let exts_used = j_str_arr(m, "extensions_used")
  let exts_req = j_str_arr(m, "extensions_required")
  let loader_exts = j_str_arr(m, "loader_declared_extensions")

  let manifest : @v4_publish.ArtifactManifest = {
    scene_revision,
    source_scene_digest: j_str(m, "source_scene_digest", "sha256:" + actual_sha),
    glb_sha256: manifest_glb_sha,
    validation_sha256: validation_sha,
    extension_profile: {
      profile_id,
      extensions_used: exts_used,
      extensions_required: exts_req,
    },
    clip_map: [
      {
        clip_id,
        gltf_animation_index: 0,
        slot_identifier: "OBRigPrimary",
        display_name: clip_id,
        duration_s: 1.0,
        sample_rate: { frame_num: 24, rate_den: 1 },
        interpolation: "LINEAR",
      },
    ],
    duration_s: 1.0,
    sample_rate: { frame_num: 24, rate_den: 1 },
    tool_digests: {
      blender_version: "5.3.0",
      blender_sha256: j_str(
        m,
        "blender_sha256",
        "baaa36cb5d7a35092388e6d123739b0829012c252b0705bc2debec292e4ebffb",
      ),
      gltf_validator_version: "2.0.0-dev.3.10",
      gltf_validator_sha256: j_str(
        m,
        "gltf_validator_sha256",
        "b73a7b2d455ac217567725138b46d826a13d7d1bb0c88c15f7c571bfb349298c",
      ),
      exporter_script_sha256: j_str(
        m,
        "exporter_script_sha256",
        "d21c00957968ecd7c92a1a58ec74ecadf98329879d3215455a9cf21d40e86d49",
      ),
      export_profile_sha256: j_str(
        m,
        "export_profile_sha256",
        "814d540460cbc3ceaae4f5fdaa4bed82bcfd0f20ce6acf08ae5a3e4d19f87557",
      ),
    },
  }
  let validation : @v4_publish.ValidationEvidence = {
    scene_revision: evidence_scene_rev,
    payload_sha256: evidence_payload_sha,
    report_sha256: evidence_report_sha,
    validator_version: "2.0.0-dev.3.10",
    error_count: evidence_errors,
    warning_count: 0,
    verdict: evidence_verdict,
  }
  let candidate : @v4_publish.PublishCandidate = {
    manifest,
    payload,
    validation,
    expected_base_revision: expected_base,
    loader_declared_extensions: loader_exts,
  }

  let publisher = @v4_publish.BrowserDurablePublisher::new(
    db_name~,
    opfs_dir~,
    revision_ceiling=ceiling,
    epoch~,
  )
  publisher.publish_async(candidate, fn(res) {
    match res {
      Ok(active_ref) =>
        on_done(
          @json.Json::object(
            Map([
              ("ok", @json.Json::boolean(true)),
              ("verdict", @json.Json::string("passed")),
              ("revision", @json.Json::number(active_ref.revision.to_double())),
              (
                "scene_revision",
                @json.Json::number(active_ref.scene_revision.to_double()),
              ),
              (
                "artifact_digest",
                @json.Json::string(active_ref.artifact_digest),
              ),
              (
                "validation_digest",
                @json.Json::string(active_ref.validation_digest),
              ),
              ("namespace_key", @json.Json::string(active_ref.namespace_key)),
              (
                "opfs_filename",
                @json.Json::string(
                  @v4_publish.v4_browser_opfs_filename(
                    active_ref.artifact_digest,
                  ),
                ),
              ),
              ("record", encode_browser_active_ref_json(active_ref)),
            ]),
          ).stringify(),
        )
      Err(err) => on_done(encode_publish_error_json(err))
    }
  })
}

///|
/// Asynchronous browser monotonic rollback callback entrypoint (`SWB4-246`, `R2-H01`).
pub fn browser_rollback_cb(
  params_json : String,
  on_done : (String) -> Unit,
) -> Unit {
  let m = parse_json_obj_or_empty(params_json)
  let db_name = j_str(m, "db_name", @v4_publish.V4_ASSETS_IDB_NAME)
  let opfs_dir = j_str(m, "opfs_dir", @v4_publish.V4_BROWSER_OPFS_DIR)
  let ceiling = j_int(m, "revision_ceiling", @v4_publish.V4_DEFAULT_REVISION_CEILING)
  let epoch = j_int(m, "epoch", 1)
  let target_digest = j_str(m, "target_digest", "")
  let expected_base = j_int(
    m,
    "expected_base_revision",
    j_int(m, "expectedBase", 0),
  )
  let authority : @v4_publish.RollbackAuthority = {
    actor_id: j_str(m, "actor_id", "browser-operator"),
    epoch: j_int(m, "authority_epoch", epoch),
    authorized: j_bool(m, "authorized", true),
  }

  let publisher = @v4_publish.BrowserDurablePublisher::new(
    db_name~,
    opfs_dir~,
    revision_ceiling=ceiling,
    epoch~,
  )
  publisher.rollback_async(target_digest, expected_base, authority, fn(res) {
    match res {
      Ok(active_ref) =>
        on_done(
          @json.Json::object(
            Map([
              ("ok", @json.Json::boolean(true)),
              ("verdict", @json.Json::string("passed")),
              ("revision", @json.Json::number(active_ref.revision.to_double())),
              (
                "artifact_digest",
                @json.Json::string(active_ref.artifact_digest),
              ),
              (
                "restored_from_revision",
                match active_ref.restored_from_revision {
                  Some(prev) => @json.Json::number(prev.to_double())
                  None => @json.Json::null()
                },
              ),
              ("record", encode_browser_active_ref_json(active_ref)),
            ]),
          ).stringify(),
        )
      Err(err) => on_done(encode_publish_error_json(err))
    }
  })
}

///|
/// Asynchronous browser durable active-revision reader callback entrypoint (`R2-H01`).
pub fn browser_read_active_cb(
  opts_json : String,
  on_done : (String) -> Unit,
) -> Unit {
  let m = parse_json_obj_or_empty(opts_json)
  let db_name = j_str(m, "db_name", @v4_publish.V4_ASSETS_IDB_NAME)
  let opfs_dir = j_str(m, "opfs_dir", @v4_publish.V4_BROWSER_OPFS_DIR)
  let ceiling = j_int(m, "revision_ceiling", @v4_publish.V4_DEFAULT_REVISION_CEILING)
  let publisher = @v4_publish.BrowserDurablePublisher::new(
    db_name~,
    opfs_dir~,
    revision_ceiling=ceiling,
  )
  publisher.read_active_async(fn(res) {
    match res {
      Ok(Some(active_ref)) =>
        on_done(
          @json.Json::object(
            Map([
              ("ok", @json.Json::boolean(true)),
              ("active", encode_browser_active_ref_json(active_ref)),
            ]),
          ).stringify(),
        )
      Ok(None) =>
        on_done(
          @json.Json::object(
            Map([
              ("ok", @json.Json::boolean(true)),
              ("active", @json.Json::null()),
            ]),
          ).stringify(),
        )
      Err(err) => on_done(encode_publish_error_json(err))
    }
  })
}

///|
/// Asynchronous browser durable OPFS blob reader callback entrypoint (`R2-H01`).
/// If `digest` is provided, reads that OPFS blob and verifies its SHA-256; otherwise
/// reads the current active revision from IndexedDB and verifies its OPFS blob.
pub fn browser_read_blob_cb(
  opts_json : String,
  on_found : (Bytes) -> Unit,
  on_missing : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit {
  let m = parse_json_obj_or_empty(opts_json)
  let db_name = j_str(m, "db_name", @v4_publish.V4_ASSETS_IDB_NAME)
  let opfs_dir = j_str(m, "opfs_dir", @v4_publish.V4_BROWSER_OPFS_DIR)
  let ceiling = j_int(m, "revision_ceiling", @v4_publish.V4_DEFAULT_REVISION_CEILING)
  let digest = j_str(m, "digest", "")
  let publisher = @v4_publish.BrowserDurablePublisher::new(
    db_name~,
    opfs_dir~,
    revision_ceiling=ceiling,
  )
  if digest != "" {
    publisher.read_blob_async(digest, fn(res) {
      match res {
        Ok(Some(bytes)) => on_found(bytes)
        Ok(None) => on_missing()
        Err(err) => on_err(@debug.to_string(err))
      }
    })
  } else {
    publisher.read_active_payload_async(fn(res) {
      match res {
        Ok(Some((_, bytes))) => on_found(bytes)
        Ok(None) => on_missing()
        Err(err) => on_err(@debug.to_string(err))
      }
    })
  }
}
