///|
/// Real compiled MoonBit browser runtime pipeline bridging `v4_gltf`, `v4_scene`,
/// `v4_render`, and `v4_publish` into the live browser Web Worker and SSR shell
/// (`R1-H03`, `R1-H04`, `SWB4-023`..`SWB4-026`, `SWB4-043`..`SWB4-048`, `SWB4-244`).

///|
fn b64_val(cu : Int) -> Int {
  if cu >= 65 && cu <= 90 {
    cu - 65
  } else if cu >= 97 && cu <= 122 {
    cu - 97 + 26
  } else if cu >= 48 && cu <= 57 {
    cu - 48 + 52
  } else if cu == 43 {
    62
  } else if cu == 47 {
    63
  } else {
    -1
  }
}

///|
fn decode_base64_to_bytes(b64 : String) -> Bytes {
  let n = b64.length()
  let out : Array[Byte] = []
  let mut buf = 0
  let mut bits = 0
  for i = 0; i < n; i = i + 1 {
    let cu = b64.code_unit_at(i).to_int()
    if cu == 61 {
      break
    }
    let v = b64_val(cu)
    if v < 0 {
      continue
    }
    buf = (buf << 6) | v
    bits = bits + 6
    if bits >= 8 {
      bits = bits - 8
      out.push(((buf >> bits) & 0xFF).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      buf.write_string("\\\"")
    } else if cu == 92 {
      buf.write_string("\\\\")
    } else if cu == 10 {
      buf.write_string("\\n")
    } else if cu == 13 {
      buf.write_string("\\r")
    } else if cu == 9 {
      buf.write_string("\\t")
    } else {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn write_f64_rounded(buf : StringBuilder, v : Double) -> Unit {
  if !@v4scene.double_is_finite(v) {
    buf.write_string("0")
    return
  }
  // Keep full double precision string representation
  buf.write_string(v.to_string())
}

///|
fn gltf_err_code(err : @v4gltf.V4GlbError) -> String {
  match err {
    @v4gltf.V4GlbError::UnsupportedRequiredExtension(_) => "MALFORMED_REQUIRED_EXT"
    @v4gltf.V4GlbError::DigestMismatch(..) => "DIGEST_MISMATCH"
    @v4gltf.V4GlbError::StaleTicket(_) => "STALE_HOT_RELOAD_TICKET"
    @v4gltf.V4GlbError::BadMagic(_) | @v4gltf.V4GlbError::UnsupportedVersion(_) =>
      "INVALID_GLB_HEADER"
    @v4gltf.V4GlbError::OutOfBounds(_) | @v4gltf.V4GlbError::IndexOutOfRange(..) =>
      "ACCESSOR_BOUNDS_ERROR"
    _ => "GLB_ADMISSION_REFUSED"
  }
}

///|
fn to_scene_trs(t : @v4gltf.V4NodeTrs) -> @v4scene.Trs {
  let q_raw = @v4scene.Quat::new(
    t.rotation.x.to_double(),
    t.rotation.y.to_double(),
    t.rotation.z.to_double(),
    t.rotation.w.to_double(),
  )
  let q = match q_raw.normalize() {
    Some(qn) => qn
    None => @v4scene.Quat::identity()
  }
  @v4scene.Trs::new(
    @v4scene.Vec3::new(
      t.translation.x.to_double(),
      t.translation.y.to_double(),
      t.translation.z.to_double(),
    ),
    q,
    @v4scene.Vec3::new(
      t.scale.x.to_double(),
      t.scale.y.to_double(),
      t.scale.z.to_double(),
    ),
  )
}

///|
fn vec3_cross(a : @v4scene.Vec3, b : @v4scene.Vec3) -> @v4scene.Vec3 {
  @v4scene.Vec3::new(
    a.y * b.z - a.z * b.y,
    a.z * b.x - a.x * b.z,
    a.x * b.y - a.y * b.x,
  )
}

///|
fn vec3_normalize_safe(v : @v4scene.Vec3) -> @v4scene.Vec3 {
  let len = v.length()
  if len <= 1.0e-9 {
    @v4scene.Vec3::new(0.0, 1.0, 0.0)
  } else {
    @v4scene.Vec3::new(v.x / len, v.y / len, v.z / len)
  }
}

///|
fn refusal_json(
  code : String,
  verdict : String,
  reason : String,
  requirement_id : String,
  sha256 : String,
) -> String {
  "{\"ok\":false,\"code\":\"" +
  json_escape(code) +
  "\",\"verdict\":\"" +
  json_escape(verdict) +
  "\",\"reason\":\"" +
  json_escape(reason) +
  "\",\"requirement_id\":\"" +
  json_escape(requirement_id) +
  "\",\"glb_sha256\":\"" +
  json_escape(sha256) +
  "\"}"
}

///|
pub(all) struct ManifestClipEntry {
  clip_id : String
  animation_index : Int
  frame_count : Int
  rate_num : Int
  rate_den : Int
}

///|
fn json_int_field(obj : Map[String, Json], key : String) -> Int? {
  match obj.get(key) {
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() == n {
        Some(i)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn parse_clip_entry_object(
  clip_id : String,
  obj : Map[String, Json],
) -> ManifestClipEntry? {
  if clip_id.length() == 0 {
    return None
  }
  let animation_index = match json_int_field(obj, "animation_index") {
    Some(v) => v
    None => return None
  }
  let frame_count = match json_int_field(obj, "frame_count") {
    Some(v) => v
    None => return None
  }
  let rate_num = match json_int_field(obj, "rate_num") {
    Some(v) => v
    None => return None
  }
  let rate_den = match json_int_field(obj, "rate_den") {
    Some(v) => v
    None => return None
  }
  if animation_index < 0 || frame_count <= 0 || rate_num <= 0 || rate_den <= 0 {
    return None
  }
  Some({ clip_id, animation_index, frame_count, rate_num, rate_den })
}

///|
/// Parses an authoritative verified publication manifest clip map JSON (`R2-H02`).
/// Accepts either:
/// - JSON object `{ "<clip_id>": { "animation_index": Int, "frame_count": Int, "rate_num": Int, "rate_den": Int } }`
/// - JSON array `[{ "clip_id": String, "animation_index": Int, "frame_count": Int, "rate_num": Int, "rate_den": Int }]`
/// Rejects empty, malformed, duplicate-key, or negative/non-positive parameter entries.
pub fn parse_manifest_clip_map_json(
  manifest_clip_map_json : String,
) -> Result[Array[ManifestClipEntry], String] {
  if manifest_clip_map_json.length() == 0 {
    return Err("Authoritative clip_map manifest JSON is required and must not be empty")
  }
  let parsed = @json.parse(manifest_clip_map_json, reject_duplicate_keys=true) catch {
    _ => return Err("Authoritative clip_map manifest JSON failed strict parse")
  }
  let entries : Array[ManifestClipEntry] = []
  match parsed {
    Object(root_map) => {
      // Allow either direct clip map object or `{ "clip_map": { ... } }` wrapper
      let target_map = match root_map.get("clip_map") {
        Some(Object(inner)) => inner
        _ => root_map
      }
      for k, v in target_map {
        match v {
          Object(cm) =>
            match parse_clip_entry_object(k, cm) {
              Some(entry) => entries.push(entry)
              None => return Err("Invalid manifest clip entry for '" + k + "'")
            }
          _ => return Err("Manifest clip entry for '" + k + "' must be an object")
        }
      }
    }
    Array(items) =>
      for item in items {
        match item {
          Object(cm) => {
            let cid = match cm.get("clip_id") {
              Some(String(s)) => s
              _ => return Err("Manifest clip array entry missing string clip_id")
            }
            match parse_clip_entry_object(cid, cm) {
              Some(entry) => entries.push(entry)
              None => return Err("Invalid manifest clip entry for '" + cid + "'")
            }
          }
          _ => return Err("Manifest clip array elements must be objects")
        }
      }
    _ => return Err("Manifest clip_map must be a JSON object or array")
  }
  if entries.length() == 0 {
    return Err("Authoritative clip_map manifest must contain at least one clip entry")
  }
  Ok(entries)
}

///|
/// Admits a real binary GLB (base64 encoded), verifies SHA-256 + required extensions
/// + authoritative manifest clip_map + strict capture frame bounds via
/// `hoskinson/jenevelle/v4_gltf`, evaluates rational-time pose & skinned vertices
/// via `hoskinson/jenevelle/v4_scene`, and validates the single-batch frame envelope
/// via `hoskinson/jenevelle/v4_render` (`R2-H02`, `SWB4-003`, `SWB4-045`, `SWB4-047`, `SWB4-127`).
pub fn admit_and_evaluate_glb_json(
  glb_b64 : String,
  expected_sha256 : String,
  clip_id : String,
  frame_num : Int,
  rate_num : Int,
  rate_den : Int,
  scene_revision : Int,
  manifest_clip_map_json : String,
) -> String {
  let bytes = decode_base64_to_bytes(glb_b64)
  let actual_sha256 = @v4gltf.compute_glb_sha256(bytes)
  if expected_sha256.length() > 0 && actual_sha256 != expected_sha256 {
    return refusal_json(
      "DIGEST_MISMATCH",
      "failed",
      "GLB SHA-256 digest mismatch: expected " +
      expected_sha256 +
      ", actual " +
      actual_sha256,
      "SWB4-041",
      actual_sha256,
    )
  }

  // 1. Parse and validate authoritative publication manifest clip_map (R2-H02)
  let manifest_entries = match parse_manifest_clip_map_json(manifest_clip_map_json) {
    Ok(e) => e
    Err(msg) =>
      return refusal_json(
        "INVALID_CLIP_MANIFEST",
        "failed",
        msg,
        "SWB4-045",
        actual_sha256,
      )
  }

  // 2. Strictly look up requested clip_id in authoritative manifest (NEVER alias to index 0!)
  if clip_id.length() == 0 {
    return refusal_json(
      "UNKNOWN_CLIP_ID",
      "failed",
      "Requested clip_id is empty; must match an entry in the authoritative artifact manifest.",
      "SWB4-045",
      actual_sha256,
    )
  }
  let mut matched_entry : ManifestClipEntry? = None
  for entry in manifest_entries {
    if entry.clip_id == clip_id {
      matched_entry = Some(entry)
      break
    }
  }
  let clip_entry = match matched_entry {
    Some(e) => e
    None =>
      return refusal_json(
        "UNKNOWN_CLIP_ID",
        "failed",
        "Requested clip_id '" +
        clip_id +
        "' is not listed in the authoritative artifact manifest.",
        "SWB4-045",
        actual_sha256,
      )
  }

  // 3. Strictly validate capture interval BEFORE decoding/sampling (NEVER silently clamp!)
  if rate_num <= 0 || rate_den <= 0 {
    return refusal_json(
      "INVALID_CAPTURE_SAMPLE",
      "failed",
      "Invalid rational capture rate " +
      rate_num.to_string() +
      "/" +
      rate_den.to_string() +
      " (numerator and denominator must be strictly positive).",
      "SWB4-003",
      actual_sha256,
    )
  }
  if frame_num < 0 ||
    frame_num >= clip_entry.frame_count ||
    !@v4scene.v4_rational_frame_valid(
      frame_num,
      0,
      clip_entry.frame_count - 1,
      rate_num,
      rate_den,
    ) {
    return refusal_json(
      "INVALID_CAPTURE_SAMPLE",
      "failed",
      "Capture frame " +
      frame_num.to_string() +
      " is outside authoritative clip interval [0, " +
      clip_entry.frame_count.to_string() +
      ") for clip '" +
      clip_id +
      "'.",
      "SWB4-003",
      actual_sha256,
    )
  }
  let clock = match @v4scene.RationalClock::from_frame(frame_num, rate_num, rate_den) {
    Ok(c) => c
    Err(_) =>
      return refusal_json(
        "INVALID_CAPTURE_SAMPLE",
        "failed",
        "RationalClock::from_frame refused frame " +
        frame_num.to_string() +
        " at rate " +
        rate_num.to_string() +
        "/" +
        rate_den.to_string(),
        "SWB4-003",
        actual_sha256,
      )
  }
  let time_sec = clock.to_seconds()

  // 4. Decode GLB with exact authoritative manifest clip_map (all declared clips verified!)
  let clip_map : Array[(String, Int)] = []
  for entry in manifest_entries {
    clip_map.push((entry.clip_id, entry.animation_index))
  }
  let profile = @v4gltf.V4ExtensionProfile::with_meshopt()
  let asset = match
    @v4gltf.decode_glb_asset(
      bytes,
      profile~,
      scene_revision~,
      clip_map~,
    ) {
    Ok(a) => a
    Err(err) => {
      let diag = @v4gltf.classify_refusal(err)
      return refusal_json(
        gltf_err_code(err),
        diag.verdict.as_str(),
        diag.reason,
        diag.requirement_id,
        actual_sha256,
      )
    }
  }

  // 5. Verify requested clip_id exists in decoded normalized clips and sample it strictly
  //    (NEVER fall back to asset.clips[0], and ALWAYS propagate sampling errors!)
  let sampled_map : Map[Int, @v4gltf.V4NodeTrs] = Map([])
  match
    @v4gltf.sample_normalized_clip(
      asset,
      clip_id,
      Float::from_double(time_sec),
    ) {
    Ok(poses) =>
      for p in poses {
        sampled_map[p.node_index] = p.trs
      }
    Err(err) => {
      let diag = @v4gltf.classify_refusal(err)
      return refusal_json(
        gltf_err_code(err),
        diag.verdict.as_str(),
        "Clip sampling refused for '" + clip_id + "': " + diag.reason,
        diag.requirement_id,
        actual_sha256,
      )
    }
  }

  // Build SceneSnapshot and evaluate real world transforms via v4_scene
  let node_ids : Array[Int] = []
  let parent_indices : Array[Int] = []
  let local_trs : Array[@v4scene.Trs] = []
  for node in asset.nodes {
    node_ids.push(node.index)
    parent_indices.push(node.parent)
    let trs_v4 = match sampled_map.get(node.index) {
      Some(override_trs) => override_trs
      None => node.trs
    }
    local_trs.push(to_scene_trs(trs_v4))
  }
  let snapshot : @v4scene.SceneSnapshot = {
    revision: scene_revision,
    node_ids,
    parent_indices,
    local_trs,
  }
  let world_mats = match @v4scene.evaluate_world_transforms_snapshot(snapshot) {
    Ok(wm) => wm
    Err(_) =>
      return refusal_json(
        "SCENE_GRAPH_ERROR",
        "failed",
        "v4_scene world transform evaluation failed",
        "SWB4-001",
        actual_sha256,
      )
  }

  // Evaluate real skinning palettes via v4_scene for every skin in the GLB
  let palettes : Array[@v4scene.SkinPalette?] = []
  for si = 0; si < asset.skins.length(); si = si + 1 {
    let sk = asset.skins[si]
    let inv_binds : Array[@v4scene.Mat4] = []
    let jcount = sk.joints.length()
    for ji = 0; ji < jcount; ji = ji + 1 {
      let base = ji * 16
      if base + 16 <= sk.inverse_bind_matrices.length() {
        let arr : Array[Double] = []
        for k = 0; k < 16; k = k + 1 {
          arr.push(sk.inverse_bind_matrices[base + k].to_double())
        }
        match @v4scene.Mat4::from_column_major(arr) {
          Some(m) => inv_binds.push(m)
          None => inv_binds.push(@v4scene.Mat4::identity())
        }
      } else {
        inv_binds.push(@v4scene.Mat4::identity())
      }
    }
    let binding : @v4scene.SkinBinding = {
      skin_id: sk.name,
      joint_node_indices: sk.joints,
      inverse_bind_matrices: inv_binds,
    }
    match @v4scene.evaluate_skinning_palette(world_mats, binding) {
      Ok(pal) => palettes.push(Some(pal))
      Err(_) => palettes.push(None)
    }
  }

  // Evaluate skinned triangle positions & flat/shaded normals for every mesh node
  let out_pos : Array[Double] = []
  let out_norm : Array[Double] = []
  let out_col : Array[Double] = []
  let out_idx : Array[Int] = []
  let mut vert_base = 0

  for node in asset.nodes {
    if node.mesh < 0 || node.mesh >= asset.meshes.length() {
      continue
    }
    let mesh = asset.meshes[node.mesh]
    let skin_pal : @v4scene.SkinPalette? = if node.skin >= 0 &&
      node.skin < palettes.length() {
      palettes[node.skin]
    } else {
      None
    }
    let node_world = world_mats[node.index]
    // Distinct calibrated Selune colors per mesh (RigPrimary=Moonglow/Silverfire, RigSecondary=Amethyst)
    let is_secondary = node.skin == 1 || node.mesh == 1
    let col_r = if is_secondary { 0.72 } else { 0.22 }
    let col_g = if is_secondary { 0.61 } else { 0.85 }
    let col_b = if is_secondary { 1.0 } else { 0.82 }

    for prim in mesh.primitives {
      let vc = prim.vertex_count
      let world_verts : Array[@v4scene.Vec3] = []
      for vi = 0; vi < vc; vi = vi + 1 {
        let px = prim.positions[vi * 3].to_double()
        let py = prim.positions[vi * 3 + 1].to_double()
        let pz = prim.positions[vi * 3 + 2].to_double()
        let p_in = @v4scene.Vec3::new(px, py, pz)
        let p_world = match skin_pal {
          Some(pal) =>
            if prim.is_skinned &&
              vi * 4 + 3 < prim.joints.length() &&
              vi * 4 + 3 < prim.weights.length() {
              let j4 = (
                prim.joints[vi * 4],
                prim.joints[vi * 4 + 1],
                prim.joints[vi * 4 + 2],
                prim.joints[vi * 4 + 3],
              )
              let w4 = (
                prim.weights[vi * 4].to_double(),
                prim.weights[vi * 4 + 1].to_double(),
                prim.weights[vi * 4 + 2].to_double(),
                prim.weights[vi * 4 + 3].to_double(),
              )
              match @v4scene.skin_vertex(p_in, j4, w4, pal) {
                Ok(sv) => sv
                Err(_) => node_world.transform_point(p_in)
              }
            } else {
              node_world.transform_point(p_in)
            }
          None => node_world.transform_point(p_in)
        }
        world_verts.push(p_world)
      }

      // Emit per-triangle vertices with accurate transformed geometric normals
      let ic = prim.indices.length()
      let mut ti = 0
      while ti + 2 < ic {
        let i0 = prim.indices[ti]
        let i1 = prim.indices[ti + 1]
        let i2 = prim.indices[ti + 2]
        if i0 >= 0 && i0 < vc && i1 >= 0 && i1 < vc && i2 >= 0 && i2 < vc {
          let v0 = world_verts[i0]
          let v1 = world_verts[i1]
          let v2 = world_verts[i2]
          let e1 = v1.sub(v0)
          let e2 = v2.sub(v0)
          let nrm = vec3_normalize_safe(vec3_cross(e1, e2))
          // Emit v0, v1, v2
          for v in [v0, v1, v2] {
            out_pos.push(v.x)
            out_pos.push(v.y)
            out_pos.push(v.z)
            out_norm.push(nrm.x)
            out_norm.push(nrm.y)
            out_norm.push(nrm.z)
            out_col.push(col_r)
            out_col.push(col_g)
            out_col.push(col_b)
            out_idx.push(vert_base)
            vert_base = vert_base + 1
          }
        }
        ti = ti + 3
      }
    }
  }

  // Validate single-batch GPU frame envelope via real v4_render
  let vertex_bytes = vert_base * 9 * 4
  let index_bytes = out_idx.length() * 2
  let padded_vbytes = (vertex_bytes + 3) / 4 * 4
  let padded_ibytes = (index_bytes + 3) / 4 * 4
  let total_stage_bytes = padded_vbytes + padded_ibytes
  let env : @v4render.FrameEnvelope = {
    scene_revision,
    frame_index: frame_num,
    renderer_gen: 1,
    arena_gen: 1,
    view_gen: 1,
    spans: [
      {
        dest_buffer_id: 1,
        handle_gen: 1,
        arena_offset: 0,
        byte_len: if padded_vbytes > 0 { padded_vbytes } else { 4 },
        align: 4,
        dest_offset: 0,
      },
      {
        dest_buffer_id: 2,
        handle_gen: 1,
        arena_offset: if padded_vbytes > 0 { padded_vbytes } else { 4 },
        byte_len: if padded_ibytes > 0 { padded_ibytes } else { 4 },
        align: 4,
        dest_offset: 0,
      },
    ],
    draw_cmds: [
      {
        pipeline_id: 1,
        vertex_buffer_id: 1,
        index_buffer_id: 2,
        handle_gen: 1,
        element_count: out_idx.length(),
        instance_count: 1,
      },
    ],
  }
  let envelope_ok = match
    @v4render.validate_frame_envelope(
      env,
      1,
      1,
      1,
      if total_stage_bytes + 64 > 65536 {
        total_stage_bytes + 64
      } else {
        65536
      },
      true,
    ) {
    Ok(_) => true
    Err(_) => false
  }

  // Extract world-space joint positions & skeleton parent-child line segments
  let buf = StringBuilder()
  buf.write_string("{\"ok\":true,\"glb_sha256\":\"")
  buf.write_string(actual_sha256)
  buf.write_string("\",\"clip_id\":\"")
  buf.write_string(json_escape(clip_id))
  buf.write_string("\",\"animation_index\":")
  buf.write_string(clip_entry.animation_index.to_string())
  buf.write_string(",\"frame_num\":")
  buf.write_string(frame_num.to_string())
  buf.write_string(",\"rate_num\":")
  buf.write_string(rate_num.to_string())
  buf.write_string(",\"rate_den\":")
  buf.write_string(rate_den.to_string())
  buf.write_string(",\"time_sec\":")
  write_f64_rounded(buf, time_sec)
  buf.write_string(",\"node_count\":")
  buf.write_string(asset.nodes.length().to_string())
  buf.write_string(",\"skin_count\":")
  buf.write_string(asset.skins.length().to_string())
  buf.write_string(",\"vertex_count\":")
  buf.write_string(vert_base.to_string())
  buf.write_string(",\"triangle_count\":")
  buf.write_string((out_idx.length() / 3).to_string())
  buf.write_string(",\"single_batch_envelope_valid\":")
  buf.write_string(if envelope_ok { "true" } else { "false" })

  // Joints array (both glTF Y-up world coordinates and Blender Z-up conversion [x, -z, y])
  buf.write_string(",\"joints\":[")
  let mut first_j = true
  for sk in asset.skins {
    for j_node in sk.joints {
      if j_node >= 0 && j_node < asset.nodes.length() {
        let nd = asset.nodes[j_node]
        let p = world_mats[j_node].transform_point(@v4scene.Vec3::zero())
        let parent_idx = nd.parent
        let pp = if parent_idx >= 0 && parent_idx < world_mats.length() {
          world_mats[parent_idx].transform_point(@v4scene.Vec3::zero())
        } else {
          p
        }
        if !first_j {
          buf.write_string(",")
        }
        first_j = false
        buf.write_string("{\"name\":\"")
        buf.write_string(json_escape(nd.name))
        buf.write_string("\",\"skin\":\"")
        buf.write_string(json_escape(sk.name))
        buf.write_string("\",\"node_index\":")
        buf.write_string(j_node.to_string())
        buf.write_string(",\"parent_index\":")
        buf.write_string(parent_idx.to_string())
        buf.write_string(",\"gltf_pos\":[")
        write_f64_rounded(buf, p.x)
        buf.write_string(",")
        write_f64_rounded(buf, p.y)
        buf.write_string(",")
        write_f64_rounded(buf, p.z)
        buf.write_string("],\"blender_pos\":[")
        // glTF (+X right, +Y up, +Z forward) -> Blender (+X right, -Z forward => Y_bl = -Z_gltf, Z_bl = Y_gltf)
        write_f64_rounded(buf, p.x)
        buf.write_string(",")
        write_f64_rounded(buf, -p.z)
        buf.write_string(",")
        write_f64_rounded(buf, p.y)
        buf.write_string("],\"parent_gltf_pos\":[")
        write_f64_rounded(buf, pp.x)
        buf.write_string(",")
        write_f64_rounded(buf, pp.y)
        buf.write_string(",")
        write_f64_rounded(buf, pp.z)
        buf.write_string("]}")
      }
    }
  }
  buf.write_string("]")

  // Packed interleaved positions, normals, colors, indices
  buf.write_string(",\"positions\":[")
  for i = 0; i < out_pos.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    write_f64_rounded(buf, out_pos[i])
  }
  buf.write_string("],\"normals\":[")
  for i = 0; i < out_norm.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    write_f64_rounded(buf, out_norm[i])
  }
  buf.write_string("],\"colors\":[")
  for i = 0; i < out_col.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    write_f64_rounded(buf, out_col[i])
  }
  buf.write_string("],\"indices\":[")
  for i = 0; i < out_idx.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    buf.write_string(out_idx[i].to_string())
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// Typed worker reply ticket binding exact generation, revision, artifact digest,
/// and clip identity (`R2-H03`, `SWB4-024`, `SWB4-046`, `SWB4-243`).
#derive(Eq, Debug)
pub(all) struct V4WorkerReplyTicket {
  active_ticket_id : Int
  active_gen : Int
  active_rev : Int
  reply_ticket_id : Int
  reply_gen : Int
  reply_rev : Int
  expected_digest : String
  reply_digest : String
  expected_clip : String
  reply_clip : String
}

///|
/// Evaluates a typed `V4WorkerReplyTicket` against `v4_render::check_worker_reply_admit`
/// (with exact non-swapped `active_gen, active_rev, reply_gen, reply_rev` argument order),
/// `v4_gltf::v4_worker_ticket_matches`, and strict non-empty digest & clip identity binding.
pub fn settle_worker_reply_ticket(
  ticket : V4WorkerReplyTicket,
) -> (Bool, String, String, String) {
  let (render_ok, _) = @v4render.check_worker_reply_admit(
    ticket.active_gen,
    ticket.active_rev,
    ticket.reply_gen,
    ticket.reply_rev,
    false,
    1,
  )
  let gltf_ok = @v4gltf.v4_worker_ticket_matches(
    ticket.active_rev,
    ticket.active_gen,
    ticket.reply_rev,
    ticket.reply_gen,
  )
  if !(render_ok && gltf_ok && ticket.active_ticket_id == ticket.reply_ticket_id) {
    return (
      false,
      "counterexample",
      "STALE_HOT_RELOAD_TICKET",
      "Delayed worker reply (ticket=" +
      ticket.reply_ticket_id.to_string() +
      ", gen=" +
      ticket.reply_gen.to_string() +
      ", rev=" +
      ticket.reply_rev.to_string() +
      ") discarded; active ticket=" +
      ticket.active_ticket_id.to_string() +
      ", gen=" +
      ticket.active_gen.to_string() +
      ", rev=" +
      ticket.active_rev.to_string() +
      " preserved.",
    )
  }
  if ticket.expected_digest.length() == 0 ||
    ticket.reply_digest.length() == 0 ||
    !@v4render.sha256_full_digest_equal(
      ticket.expected_digest,
      ticket.reply_digest,
    ) {
    return (
      false,
      "failed",
      "DIGEST_MISMATCH",
      "Worker reply artifact digest '" +
      ticket.reply_digest +
      "' does not match expected active digest '" +
      ticket.expected_digest +
      "'.",
    )
  }
  if ticket.expected_clip.length() == 0 ||
    ticket.reply_clip.length() == 0 ||
    ticket.expected_clip != ticket.reply_clip {
    return (
      false,
      "failed",
      "CLIP_MISMATCH",
      "Worker reply clip_id '" +
      ticket.reply_clip +
      "' does not match expected active clip_id '" +
      ticket.expected_clip +
      "'.",
    )
  }
  (
    true,
    "passed",
    "TICKET_ADMITTED",
    "Worker reply matches active ticket, generation, revision, artifact digest, and clip ID.",
  )
}

///|
/// Settles a worker decode completion against active ticket/generation/revision
/// AND expected artifact digest + expected clip ID (`R2-H03`).
pub fn settle_worker_ticket_json(
  active_ticket_id~ : Int,
  active_gen~ : Int,
  active_rev~ : Int,
  reply_ticket_id~ : Int,
  reply_gen~ : Int,
  reply_rev~ : Int,
  expected_digest~ : String,
  reply_digest~ : String,
  expected_clip~ : String,
  reply_clip~ : String,
) -> String {
  let ticket : V4WorkerReplyTicket = {
    active_ticket_id,
    active_gen,
    active_rev,
    reply_ticket_id,
    reply_gen,
    reply_rev,
    expected_digest,
    reply_digest,
    expected_clip,
    reply_clip,
  }
  let (admitted, verdict, code, reason) = settle_worker_reply_ticket(ticket)
  "{\"admitted\":" +
  (if admitted { "true" } else { "false" }) +
  ",\"verdict\":\"" +
  json_escape(verdict) +
  "\",\"code\":\"" +
  json_escape(code) +
  "\",\"reason\":\"" +
  json_escape(reason) +
  "\"}"
}

///|
/// Selects graphics backend via real `v4_render::select_render_backend` (`WebGPU -> WebGL2 -> StaticFallback`).
pub fn select_backend_json(
  webgpu_available : Bool,
  webgl2_available : Bool,
  webgpu_reason : String,
  webgl2_reason : String,
) -> String {
  let avail : @v4render.BackendAvailability = {
    webgpu_available,
    webgpu_reason,
    webgl2_available,
    webgl2_reason,
  }
  let (backend, reason) = @v4render.select_render_backend(avail)
  let b_str = match backend {
    @v4render.RenderBackend::WebGPU => "webgpu"
    @v4render.RenderBackend::WebGL2 => "webgl2"
    @v4render.RenderBackend::StaticStepView => "static-fallback"
  }
  "{\"backend\":\"" + b_str + "\",\"reason\":\"" + json_escape(reason) + "\"}"
}
