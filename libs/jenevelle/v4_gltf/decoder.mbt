///|
/// Core skinned GLB 2.0 profile decoder (`SWB4-043`) and deterministic clip sampler oracle.
/// Validates indexed triangle meshes, explicit node TRS, acyclic node hierarchy,
/// skinned joints (up to 4 core influences with weight normalization within tolerance),
/// inverseBindMatrices counts, morph targets, and STEP/LINEAR/CUBICSPLINE animation clips.

///|
fn json_as_object(j : Json) -> Map[String, Json]? {
  match j {
    Object(m) => Some(m)
    _ => None
  }
}

///|
fn json_as_array(j : Json) -> Array[Json]? {
  match j {
    Array(a) => Some(a)
    _ => None
  }
}

///|
fn json_as_string(j : Json) -> String? {
  match j {
    String(s) => Some(s)
    _ => None
  }
}

///|
fn json_as_int(j : Json) -> Int? {
  match j {
    Number(n, ..) => {
      if !double_is_finite(n) {
        return None
      }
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
fn json_as_double(j : Json) -> Double? {
  match j {
    Number(n, ..) => if double_is_finite(n) { Some(n) } else { None }
    _ => None
  }
}

///|
fn json_as_bool(j : Json) -> Bool? {
  match j {
    True => Some(true)
    False => Some(false)
    _ => None
  }
}

///|
fn normalize_quat(
  x : Double,
  y : Double,
  z : Double,
  w : Double,
  tolerance : Double,
  label : String,
) -> Result[V4Quat, V4GlbError] {
  if !double_is_finite(x) ||
    !double_is_finite(y) ||
    !double_is_finite(z) ||
    !double_is_finite(w) {
    return Err(V4GlbError::NonFiniteFloat("\{label}: non-finite quaternion"))
  }
  let len_sq = x * x + y * y + z * z + w * w
  if !double_is_finite(len_sq) || len_sq <= 0.0 {
    return Err(
      V4GlbError::InvalidTransform("\{label}: zero-length quaternion"),
    )
  }
  let len = len_sq.sqrt()
  let diff = if len >= 1.0 { len - 1.0 } else { 1.0 - len }
  if diff > tolerance {
    return Err(
      V4GlbError::InvalidTransform(
        "\{label}: quaternion length \{len} outside unit tolerance \{tolerance}",
      ),
    )
  }
  Ok({
    x: Float::from_double(x / len),
    y: Float::from_double(y / len),
    z: Float::from_double(z / len),
    w: Float::from_double(w / len),
  })
}

///|
fn is_meshopt_fallback_buffer(buf_obj : Map[String, Json]) -> Bool {
  match buf_obj.get("extensions").bind(json_as_object) {
    Some(exts) =>
      match exts.get("EXT_meshopt_compression").bind(json_as_object) {
        Some(mo) =>
          match mo.get("fallback").bind(json_as_bool) {
            Some(true) => true
            _ => false
          }
        None => false
      }
    None => false
  }
}

///|
fn parse_vec3_json(
  arr_j : Json,
  label : String,
) -> Result[V4Vec3, V4GlbError] {
  let arr = match json_as_array(arr_j) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidTransform("\{label} must be array"))
  }
  if arr.length() != 3 {
    return Err(
      V4GlbError::InvalidTransform("\{label} must have exactly 3 elements"),
    )
  }
  let x = match json_as_double(arr[0]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[0] invalid"))
  }
  let y = match json_as_double(arr[1]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[1] invalid"))
  }
  let z = match json_as_double(arr[2]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[2] invalid"))
  }
  Ok({
    x: Float::from_double(x),
    y: Float::from_double(y),
    z: Float::from_double(z),
  })
}

///|
fn parse_quat_json(
  arr_j : Json,
  tolerance : Double,
  label : String,
) -> Result[V4Quat, V4GlbError] {
  let arr = match json_as_array(arr_j) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidTransform("\{label} must be array"))
  }
  if arr.length() != 4 {
    return Err(
      V4GlbError::InvalidTransform("\{label} must have exactly 4 elements"),
    )
  }
  let x = match json_as_double(arr[0]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[0] invalid"))
  }
  let y = match json_as_double(arr[1]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[1] invalid"))
  }
  let z = match json_as_double(arr[2]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[2] invalid"))
  }
  let w = match json_as_double(arr[3]) {
    Some(v) => v
    None => return Err(V4GlbError::NonFiniteFloat("\{label}[3] invalid"))
  }
  normalize_quat(x, y, z, w, tolerance, label)
}

///|
fn identity_mat4_floats() -> Array[Float] {
  [
    1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0,
    1.0,
  ]
}

///|
fn lookup_clip_id_for_index(
  clip_map : Array[(String, Int)],
  anim_index : Int,
) -> String? {
  for i = 0; i < clip_map.length(); i = i + 1 {
    let (cid, idx) = clip_map[i]
    if idx == anim_index {
      return Some(cid)
    }
  }
  None
}

///|
/// Decodes and validates a GLB 2.0 binary payload into a `V4NormalizedAsset`
/// under the negotiated `V4ExtensionProfile` (`SWB4-041`..`SWB4-044`).
pub fn decode_glb_asset(
  bytes : Bytes,
  profile? : V4ExtensionProfile = V4ExtensionProfile::core(),
  scene_revision? : Int = 1,
  clip_map? : Array[(String, Int)] = [],
  weight_tolerance? : Double = 0.01,
  quat_tolerance? : Double = 0.01,
) -> Result[V4NormalizedAsset, V4GlbError] {
  // 1. Bounded GLB 2.0 envelope admission BEFORE allocating from declared lengths (SWB4-041)
  let env = match parse_glb_envelope(bytes) {
    Ok(e) => e
    Err(err) => return Err(err)
  }

  // 2. Decode UTF-8 JSON chunk with duplicate-key rejection
  let json_slice = bytes[env.json_offset:env.json_offset + env.json_length]
  let json_text = @utf8.decode(json_slice) catch {
    _ => return Err(V4GlbError::InvalidJson("JSON chunk is not valid UTF-8"))
  }
  let root_json = @json.parse(json_text, reject_duplicate_keys=true) catch {
    _ => return Err(V4GlbError::InvalidJson("JSON chunk failed strict parse"))
  }
  let root = match json_as_object(root_json) {
    Some(m) => m
    None => return Err(V4GlbError::InvalidJson("glTF root must be an object"))
  }

  // 3. Check asset.version == "2.0"
  match root.get("asset").bind(json_as_object) {
    Some(asset_obj) =>
      match asset_obj.get("version").bind(json_as_string) {
        Some("2.0") => ()
        _ =>
          return Err(
            V4GlbError::InvalidJson("asset.version must be \"2.0\""),
          )
      }
    None => return Err(V4GlbError::InvalidJson("missing asset object"))
  }

  // 4. Required extension check BEFORE invoking any decoder (SWB4-044)
  let extensions_used = match check_required_extensions(root, profile) {
    Ok(u) => u
    Err(e) => return Err(e)
  }

  // 5. Buffers validation & BIN chunk padding validation (SWB4-041)
  let buffers_json = match root.get("buffers").bind(json_as_array) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidJson("missing buffers array"))
  }
  if buffers_json.is_empty() {
    return Err(V4GlbError::InvalidJson("buffers array must not be empty"))
  }
  let mut declared_buf0_len = 0
  let fallback_buffer_flags : Array[Bool] = []
  for i = 0; i < buffers_json.length(); i = i + 1 {
    let bobj = match json_as_object(buffers_json[i]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("buffers[\{i}] must be object"))
    }
    if bobj.contains("uri") {
      return Err(
        V4GlbError::ExternalBuffer(
          "buffers[\{i}] declares external uri; core profile requires self-contained GLB",
        ),
      )
    }
    let blen = match bobj.get("byteLength").bind(json_as_int) {
      Some(v) => v
      None =>
        return Err(V4GlbError::InvalidJson("buffers[\{i}] missing byteLength"))
    }
    if blen <= 0 {
      return Err(
        V4GlbError::OutOfBounds("buffers[\{i}].byteLength must be positive"),
      )
    }
    if i == 0 {
      declared_buf0_len = blen
      match validate_bin_chunk_padding(bytes, env, declared_buf0_len) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      fallback_buffer_flags.push(false)
    } else {
      let is_fb = is_meshopt_fallback_buffer(bobj)
      if !profile.meshopt_enabled || !is_fb {
        return Err(
          V4GlbError::ExternalBuffer(
            "buffers[\{i}] unsupported outside negotiated meshopt fallback profile",
          ),
        )
      }
      fallback_buffer_flags.push(true)
    }
  }

  // 6. BufferViews validation & optional EXT_meshopt_compression decoding (SWB4-042, SWB4-044)
  let bv_json = match root.get("bufferViews").bind(json_as_array) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidJson("missing bufferViews array"))
  }
  let buffer_views : Array[V4BufferView] = []
  for i = 0; i < bv_json.length(); i = i + 1 {
    let bv_obj = match json_as_object(bv_json[i]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("bufferViews[\{i}] not object"))
    }
    let buf_idx = match bv_obj.get("buffer").bind(json_as_int) {
      Some(v) => v
      None => -1
    }
    if buf_idx < 0 || buf_idx >= buffers_json.length() {
      return Err(
        V4GlbError::OutOfBounds("bufferViews[\{i}].buffer \{buf_idx} invalid"),
      )
    }
    let bo = match bv_obj.get("byteOffset") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson("bufferViews[\{i}].byteOffset invalid"),
            )
        }
      None => 0
    }
    let bl = match bv_obj.get("byteLength").bind(json_as_int) {
      Some(v) => v
      None =>
        return Err(
          V4GlbError::InvalidJson("bufferViews[\{i}].byteLength missing"),
        )
    }
    let bs = match bv_obj.get("byteStride") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson("bufferViews[\{i}].byteStride invalid"),
            )
        }
      None => 0
    }
    let meshopt_ext = match bv_obj.get("extensions").bind(json_as_object) {
      Some(exts) => exts.get("EXT_meshopt_compression").bind(json_as_object)
      None => None
    }
    let bv : V4BufferView = match meshopt_ext {
      Some(mo_obj) => {
        if !profile.meshopt_enabled {
          return Err(
            V4GlbError::UnsupportedRequiredExtension("EXT_meshopt_compression"),
          )
        }
        let decoded = match
          decode_meshopt_buffer_view(
            bytes,
            env.bin_offset,
            declared_buf0_len,
            bl,
            mo_obj,
          ) {
          Ok(d) => d
          Err(e) => return Err(e)
        }
        {
          buffer_index: buf_idx,
          byte_offset: 0,
          byte_length: decoded.length(),
          byte_stride: bs,
          decoded_bytes: Some(decoded),
        }
      }
      None => {
        if buf_idx != 0 || fallback_buffer_flags[buf_idx] {
          return Err(
            V4GlbError::OutOfBounds(
              "bufferViews[\{i}] references non-embedded buffer \{buf_idx} without meshopt extension",
            ),
          )
        }
        {
          buffer_index: 0,
          byte_offset: bo,
          byte_length: bl,
          byte_stride: bs,
          decoded_bytes: None,
        }
      }
    }
    match validate_buffer_view(bv, declared_buf0_len) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    buffer_views.push(bv)
  }

  // 7. Accessors validation (SWB4-042)
  let acc_json = match root.get("accessors").bind(json_as_array) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidJson("missing accessors array"))
  }
  let accessors : Array[V4Accessor] = []
  for i = 0; i < acc_json.length(); i = i + 1 {
    let aobj = match json_as_object(acc_json[i]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("accessors[\{i}] must be object"))
    }
    if aobj.contains("sparse") {
      return Err(
        V4GlbError::UnsupportedProfileFeature(
          "accessors[\{i}].sparse not supported in core profile",
        ),
      )
    }
    let bv_idx = match aobj.get("bufferView").bind(json_as_int) {
      Some(v) => v
      None =>
        return Err(
          V4GlbError::UnsupportedProfileFeature(
            "accessors[\{i}] missing bufferView",
          ),
        )
    }
    let bo = match aobj.get("byteOffset") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson("accessors[\{i}].byteOffset invalid"),
            )
        }
      None => 0
    }
    let comp_type = match aobj.get("componentType").bind(json_as_int) {
      Some(v) => v
      None =>
        return Err(
          V4GlbError::InvalidJson("accessors[\{i}].componentType missing"),
        )
    }
    let count = match aobj.get("count").bind(json_as_int) {
      Some(v) => v
      None =>
        return Err(V4GlbError::InvalidJson("accessors[\{i}].count missing"))
    }
    let ty = match aobj.get("type").bind(json_as_string) {
      Some(s) => s
      None =>
        return Err(V4GlbError::InvalidJson("accessors[\{i}].type missing"))
    }
    let normalized = match aobj.get("normalized").bind(json_as_bool) {
      Some(b) => b
      None => false
    }
    let comp_size = match component_byte_size_opt(comp_type) {
      Some(s) => s
      None =>
        return Err(
          V4GlbError::BadAttributeFormat(
            "accessors[\{i}] unsupported componentType \{comp_type}",
          ),
        )
    }
    let comp_count = match type_component_count_opt(ty) {
      Some(c) => c
      None =>
        return Err(
          V4GlbError::BadAttributeFormat("accessors[\{i}] unsupported type \{ty}"),
        )
    }
    let acc : V4Accessor = {
      buffer_view: bv_idx,
      byte_offset: bo,
      component_type: comp_type,
      component_size: comp_size,
      component_count: comp_count,
      count,
      normalized,
      ty,
    }
    match validate_accessor(acc, buffer_views) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    accessors.push(acc)
  }

  // 8. Meshes (indexed TRIANGLES, core 4 skin influences, morph targets) (SWB4-043)
  let meshes_json = match root.get("meshes").bind(json_as_array) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidJson("missing meshes array"))
  }
  let meshes : Array[V4NormalizedMesh] = []
  let mut total_vertices = 0
  let mut total_triangles = 0
  for mi = 0; mi < meshes_json.length(); mi = mi + 1 {
    let mobj = match json_as_object(meshes_json[mi]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("meshes[\{mi}] must be object"))
    }
    let mesh_name = match mobj.get("name").bind(json_as_string) {
      Some(s) => s
      None => "mesh_\{mi}"
    }
    let prims_json = match mobj.get("primitives").bind(json_as_array) {
      Some(a) => a
      None =>
        return Err(
          V4GlbError::InvalidJson("meshes[\{mi}] missing primitives"),
        )
    }
    if prims_json.is_empty() {
      return Err(
        V4GlbError::InvalidJson("meshes[\{mi}].primitives must not be empty"),
      )
    }
    let prims : Array[V4NormalizedPrimitive] = []
    let mut expected_morph_count = -1
    for pi = 0; pi < prims_json.length(); pi = pi + 1 {
      let pobj = match json_as_object(prims_json[pi]) {
        Some(m) => m
        None =>
          return Err(
            V4GlbError::InvalidJson("meshes[\{mi}].primitives[\{pi}] invalid"),
          )
      }
      if pobj.contains("extensions") {
        match pobj.get("extensions").bind(json_as_object) {
          Some(pexts) =>
            if pexts.contains("KHR_draco_mesh_compression") &&
              !profile.draco_enabled {
              return Err(
                V4GlbError::UnsupportedRequiredExtension(
                  "KHR_draco_mesh_compression",
                ),
              )
            }
          None => ()
        }
      }
      let mode = match pobj.get("mode") {
        Some(j) =>
          match json_as_int(j) {
            Some(v) => v
            None =>
              return Err(V4GlbError::InvalidJson("primitive mode must be int"))
          }
        None => 4
      }
      if mode != 4 {
        return Err(
          V4GlbError::UnsupportedProfileFeature(
            "primitive mode \{mode} unsupported; core profile requires TRIANGLES (4)",
          ),
        )
      }
      let attrs = match pobj.get("attributes").bind(json_as_object) {
        Some(m) => m
        None =>
          return Err(
            V4GlbError::InvalidJson("primitive missing attributes map"),
          )
      }
      if attrs.contains("JOINTS_1") || attrs.contains("WEIGHTS_1") {
        return Err(
          V4GlbError::UnsupportedSkinLayout(
            "meshes[\{mi}].primitives[\{pi}] exceeds 4 core influences (JOINTS_1/WEIGHTS_1)",
          ),
        )
      }
      let pos_idx = match attrs.get("POSITION").bind(json_as_int) {
        Some(v) => v
        None =>
          return Err(
            V4GlbError::BadAttributeFormat("primitive missing POSITION"),
          )
      }
      if pos_idx < 0 || pos_idx >= accessors.length() {
        return Err(V4GlbError::OutOfBounds("POSITION accessor out of range"))
      }
      let pos_acc = accessors[pos_idx]
      let vertex_count = pos_acc.count
      let positions = match
        decode_f32_accessor_samples(
          bytes,
          env.bin_offset,
          declared_buf0_len,
          buffer_views,
          pos_acc,
          "VEC3",
          "POSITION",
        ) {
        Ok(p) => p
        Err(e) => return Err(e)
      }

      // Compute AABB
      let mut min_x = positions[0]
      let mut min_y = positions[1]
      let mut min_z = positions[2]
      let mut max_x = positions[0]
      let mut max_y = positions[1]
      let mut max_z = positions[2]
      for v = 1; v < vertex_count; v = v + 1 {
        let px = positions[v * 3]
        let py = positions[v * 3 + 1]
        let pz = positions[v * 3 + 2]
        if px < min_x {
          min_x = px
        }
        if py < min_y {
          min_y = py
        }
        if pz < min_z {
          min_z = pz
        }
        if px > max_x {
          max_x = px
        }
        if py > max_y {
          max_y = py
        }
        if pz > max_z {
          max_z = pz
        }
      }

      // Optional NORMAL (defaults to (0, 1, 0) per vertex)
      let normals : Array[Float] = match attrs.get("NORMAL") {
        Some(nj) => {
          let ni = match json_as_int(nj) {
            Some(v) => v
            None =>
              return Err(V4GlbError::BadAttributeFormat("bad NORMAL index"))
          }
          if ni < 0 || ni >= accessors.length() {
            return Err(V4GlbError::OutOfBounds("NORMAL accessor out of range"))
          }
          if accessors[ni].count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat("NORMAL count != POSITION count"),
            )
          }
          match
            decode_f32_accessor_samples(
              bytes,
              env.bin_offset,
              declared_buf0_len,
              buffer_views,
              accessors[ni],
              "VEC3",
              "NORMAL",
            ) {
            Ok(ns) => ns
            Err(e) => return Err(e)
          }
        }
        None => {
          let ns : Array[Float] = Array(capacity=vertex_count * 3)
          for _v = 0; _v < vertex_count; _v = _v + 1 {
            ns.push(0.0)
            ns.push(1.0)
            ns.push(0.0)
          }
          ns
        }
      }

      // Optional TEXCOORD_0
      let texcoords : Array[Float] = match attrs.get("TEXCOORD_0") {
        Some(tj) => {
          let ti = match json_as_int(tj) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::BadAttributeFormat("bad TEXCOORD_0 index"),
              )
          }
          if ti < 0 || ti >= accessors.length() {
            return Err(
              V4GlbError::OutOfBounds("TEXCOORD_0 accessor out of range"),
            )
          }
          if accessors[ti].count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat(
                "TEXCOORD_0 count != POSITION count",
              ),
            )
          }
          match
            decode_f32_accessor_samples(
              bytes,
              env.bin_offset,
              declared_buf0_len,
              buffer_views,
              accessors[ti],
              "VEC2",
              "TEXCOORD_0",
            ) {
            Ok(uvs) => uvs
            Err(e) => return Err(e)
          }
        }
        None => []
      }

      // Optional COLOR_0 (VEC3 or VEC4 f32 in [0, 1])
      let colors : Array[Float] = match attrs.get("COLOR_0") {
        Some(cj) => {
          let ci = match json_as_int(cj) {
            Some(v) => v
            None =>
              return Err(V4GlbError::BadAttributeFormat("bad COLOR_0 index"))
          }
          if ci < 0 || ci >= accessors.length() {
            return Err(
              V4GlbError::OutOfBounds("COLOR_0 accessor out of range"),
            )
          }
          let cacc = accessors[ci]
          if cacc.count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat("COLOR_0 count != POSITION count"),
            )
          }
          if cacc.ty == "VEC3" {
            let raw_c = match
              decode_f32_accessor_samples(
                bytes,
                env.bin_offset,
                declared_buf0_len,
                buffer_views,
                cacc,
                "VEC3",
                "COLOR_0",
              ) {
              Ok(cs) => cs
              Err(e) => return Err(e)
            }
            let rgba : Array[Float] = Array(capacity=vertex_count * 4)
            for v = 0; v < vertex_count; v = v + 1 {
              let r = raw_c[v * 3]
              let g = raw_c[v * 3 + 1]
              let b = raw_c[v * 3 + 2]
              if r < 0.0 || r > 1.0 || g < 0.0 || g > 1.0 || b < 0.0 || b > 1.0 {
                return Err(
                  V4GlbError::BadAttributeFormat(
                    "COLOR_0 component outside [0, 1]",
                  ),
                )
              }
              rgba.push(r)
              rgba.push(g)
              rgba.push(b)
              rgba.push(1.0)
            }
            rgba
          } else if cacc.ty == "VEC4" {
            let raw_c = match
              decode_f32_accessor_samples(
                bytes,
                env.bin_offset,
                declared_buf0_len,
                buffer_views,
                cacc,
                "VEC4",
                "COLOR_0",
              ) {
              Ok(cs) => cs
              Err(e) => return Err(e)
            }
            for k = 0; k < raw_c.length(); k = k + 1 {
              if raw_c[k] < 0.0 || raw_c[k] > 1.0 {
                return Err(
                  V4GlbError::BadAttributeFormat(
                    "COLOR_0 component outside [0, 1]",
                  ),
                )
              }
            }
            raw_c
          } else {
            return Err(
              V4GlbError::BadAttributeFormat("COLOR_0 must be VEC3 or VEC4"),
            )
          }
        }
        None => []
      }

      // Optional paired JOINTS_0 + WEIGHTS_0 (core 4 influences)
      let has_joints = attrs.contains("JOINTS_0")
      let has_weights = attrs.contains("WEIGHTS_0")
      if has_joints != has_weights {
        return Err(
          V4GlbError::UnsupportedSkinLayout(
            "JOINTS_0 and WEIGHTS_0 must be paired",
          ),
        )
      }
      let mut joints : Array[Int] = []
      let mut weights : Array[Float] = []
      if has_joints {
        let ji = match attrs.get("JOINTS_0").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(V4GlbError::BadAttributeFormat("bad JOINTS_0 index"))
        }
        let wi = match attrs.get("WEIGHTS_0").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(V4GlbError::BadAttributeFormat("bad WEIGHTS_0 index"))
        }
        if ji < 0 || ji >= accessors.length() || wi < 0 || wi >= accessors.length() {
          return Err(
            V4GlbError::OutOfBounds("JOINTS_0 or WEIGHTS_0 accessor out of range"),
          )
        }
        if accessors[ji].count != vertex_count || accessors[wi].count != vertex_count {
          return Err(
            V4GlbError::UnsupportedSkinLayout(
              "JOINTS_0/WEIGHTS_0 count != POSITION count",
            ),
          )
        }
        joints = match
          decode_joints_accessor_samples(
            bytes,
            env.bin_offset,
            declared_buf0_len,
            buffer_views,
            accessors[ji],
          ) {
          Ok(js) => js
          Err(e) => return Err(e)
        }
        weights = match
          decode_weights_accessor_samples(
            bytes,
            env.bin_offset,
            declared_buf0_len,
            buffer_views,
            accessors[wi],
            weight_tolerance~,
          ) {
          Ok(ws) => ws
          Err(e) => return Err(e)
        }
      }

      // Required indexed triangle indices
      let idx_acc_i = match pobj.get("indices").bind(json_as_int) {
        Some(v) => v
        None =>
          return Err(
            V4GlbError::UnsupportedProfileFeature(
              "core profile requires indexed triangle primitives",
            ),
          )
      }
      if idx_acc_i < 0 || idx_acc_i >= accessors.length() {
        return Err(V4GlbError::OutOfBounds("indices accessor out of range"))
      }
      let idx_acc = accessors[idx_acc_i]
      if idx_acc.count < 3 || idx_acc.count % 3 != 0 {
        return Err(
          V4GlbError::BadAttributeFormat(
            "indices count \{idx_acc.count} must be positive multiple of 3",
          ),
        )
      }
      let indices = match
        decode_index_accessor_samples(
          bytes,
          env.bin_offset,
          declared_buf0_len,
          buffer_views,
          idx_acc,
          vertex_count,
        ) {
        Ok(ixs) => ixs
        Err(e) => return Err(e)
      }

      // Optional morph targets
      let morph_targets : Array[V4MorphTarget] = []
      match pobj.get("targets") {
        Some(tj) => {
          let tarr = match json_as_array(tj) {
            Some(a) => a
            None =>
              return Err(
                V4GlbError::InvalidMorphTarget("primitive.targets must be array"),
              )
          }
          if tarr.length() > V4_CORE_MAX_MORPH_TARGETS {
            return Err(
              V4GlbError::InvalidMorphTarget(
                "morph target count \{tarr.length()} exceeds cap \{V4_CORE_MAX_MORPH_TARGETS}",
              ),
            )
          }
          for ti = 0; ti < tarr.length(); ti = ti + 1 {
            let tobj = match json_as_object(tarr[ti]) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidMorphTarget("morph target[\{ti}] not object"),
                )
            }
            let tp_idx = match tobj.get("POSITION").bind(json_as_int) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::InvalidMorphTarget(
                    "morph target[\{ti}] missing POSITION",
                  ),
                )
            }
            if tp_idx < 0 || tp_idx >= accessors.length() {
              return Err(
                V4GlbError::OutOfBounds(
                  "morph target[\{ti}] POSITION out of range",
                ),
              )
            }
            if accessors[tp_idx].count != vertex_count {
              return Err(
                V4GlbError::InvalidMorphTarget(
                  "morph target[\{ti}] POSITION count != vertex_count",
                ),
              )
            }
            let pos_deltas = match
              decode_f32_accessor_samples(
                bytes,
                env.bin_offset,
                declared_buf0_len,
                buffer_views,
                accessors[tp_idx],
                "VEC3",
                "morph.POSITION",
              ) {
              Ok(d) => d
              Err(e) => return Err(e)
            }
            let norm_deltas : Array[Float] = match tobj.get("NORMAL") {
              Some(tnj) => {
                let tn_idx = match json_as_int(tnj) {
                  Some(v) => v
                  None =>
                    return Err(
                      V4GlbError::InvalidMorphTarget(
                        "morph target[\{ti}] bad NORMAL index",
                      ),
                    )
                }
                if tn_idx < 0 || tn_idx >= accessors.length() {
                  return Err(
                    V4GlbError::OutOfBounds(
                      "morph target[\{ti}] NORMAL out of range",
                    ),
                  )
                }
                if accessors[tn_idx].count != vertex_count {
                  return Err(
                    V4GlbError::InvalidMorphTarget(
                      "morph target[\{ti}] NORMAL count != vertex_count",
                    ),
                  )
                }
                match
                  decode_f32_accessor_samples(
                    bytes,
                    env.bin_offset,
                    declared_buf0_len,
                    buffer_views,
                    accessors[tn_idx],
                    "VEC3",
                    "morph.NORMAL",
                  ) {
                  Ok(d) => d
                  Err(e) => return Err(e)
                }
              }
              None => []
            }
            morph_targets.push({ position_deltas: pos_deltas, normal_deltas: norm_deltas })
          }
        }
        None => ()
      }
      if expected_morph_count < 0 {
        expected_morph_count = morph_targets.length()
      } else if morph_targets.length() != expected_morph_count {
        return Err(
          V4GlbError::InvalidMorphTarget(
            "meshes[\{mi}] primitives have inconsistent morph target counts",
          ),
        )
      }

      let tri_count = indices.length() / 3
      total_vertices = total_vertices + vertex_count
      total_triangles = total_triangles + tri_count
      prims.push({
        vertex_count,
        index_count: indices.length(),
        triangle_count: tri_count,
        positions,
        normals,
        texcoords,
        colors,
        joints,
        weights,
        indices,
        morph_targets,
        bounds_min: { x: min_x, y: min_y, z: min_z },
        bounds_max: { x: max_x, y: max_y, z: max_z },
        is_skinned: has_joints,
      })
    }

    let morph_count = if expected_morph_count < 0 { 0 } else { expected_morph_count }
    let default_morph_weights : Array[Float] = []
    match mobj.get("weights") {
      Some(wj) => {
        let warr = match json_as_array(wj) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidMorphTarget("meshes[\{mi}].weights must be array"),
            )
        }
        if warr.length() != morph_count {
          return Err(
            V4GlbError::InvalidMorphTarget(
              "meshes[\{mi}].weights length \{warr.length()} != morph count \{morph_count}",
            ),
          )
        }
        for wi = 0; wi < warr.length(); wi = wi + 1 {
          match json_as_double(warr[wi]) {
            Some(v) => default_morph_weights.push(Float::from_double(v))
            None =>
              return Err(
                V4GlbError::NonFiniteFloat("meshes[\{mi}].weights[\{wi}] non-finite"),
              )
          }
        }
      }
      None =>
        for _wi = 0; _wi < morph_count; _wi = _wi + 1 {
          default_morph_weights.push(0.0)
        }
    }
    meshes.push({
      name: mesh_name,
      primitives: prims,
      default_morph_weights,
    })
  }

  // 9. Nodes & Hierarchy Validation (TRS only, single-parent acyclic tree) (SWB4-043)
  let nodes_json = match root.get("nodes").bind(json_as_array) {
    Some(a) => a
    None => return Err(V4GlbError::InvalidJson("missing nodes array"))
  }
  let node_count = nodes_json.length()
  if node_count == 0 {
    return Err(V4GlbError::InvalidNodeHierarchy("nodes array must not be empty"))
  }
  let parents : FixedArray[Int] = FixedArray::make(node_count, -1)
  let node_names : Array[String] = []
  let node_children : Array[Array[Int]] = []
  let node_meshes : Array[Int] = []
  let node_skins : Array[Int] = []
  let node_trs_list : Array[V4NodeTrs] = []
  let node_weights_list : Array[Array[Float]] = []

  for ni = 0; ni < node_count; ni = ni + 1 {
    let nobj = match json_as_object(nodes_json[ni]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("nodes[\{ni}] must be object"))
    }
    if nobj.contains("matrix") {
      return Err(
        V4GlbError::UnsupportedProfileFeature(
          "nodes[\{ni}].matrix unsupported; core profile requires explicit TRS",
        ),
      )
    }
    let name = match nobj.get("name").bind(json_as_string) {
      Some(s) => s
      None => "node_\{ni}"
    }
    let mesh_idx = match nobj.get("mesh") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None => return Err(V4GlbError::InvalidJson("nodes[\{ni}].mesh invalid"))
        }
      None => -1
    }
    if mesh_idx >= meshes.length() || mesh_idx < -1 {
      return Err(
        V4GlbError::OutOfBounds("nodes[\{ni}].mesh \{mesh_idx} out of range"),
      )
    }
    let skin_idx = match nobj.get("skin") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None => return Err(V4GlbError::InvalidJson("nodes[\{ni}].skin invalid"))
        }
      None => -1
    }
    let translation : V4Vec3 = match nobj.get("translation") {
      Some(tj) =>
        match parse_vec3_json(tj, "nodes[\{ni}].translation") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      None => { x: 0.0, y: 0.0, z: 0.0 }
    }
    let rotation : V4Quat = match nobj.get("rotation") {
      Some(rj) =>
        match parse_quat_json(rj, quat_tolerance, "nodes[\{ni}].rotation") {
          Ok(q) => q
          Err(e) => return Err(e)
        }
      None => { x: 0.0, y: 0.0, z: 0.0, w: 1.0 }
    }
    let scale : V4Vec3 = match nobj.get("scale") {
      Some(sj) =>
        match parse_vec3_json(sj, "nodes[\{ni}].scale") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      None => { x: 1.0, y: 1.0, z: 1.0 }
    }
    let children : Array[Int] = []
    match nobj.get("children") {
      Some(cj) => {
        let carr = match json_as_array(cj) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidNodeHierarchy(
                "nodes[\{ni}].children must be array",
              ),
            )
        }
        for ci = 0; ci < carr.length(); ci = ci + 1 {
          let child = match json_as_int(carr[ci]) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::InvalidNodeHierarchy(
                  "nodes[\{ni}].children[\{ci}] must be int",
                ),
              )
          }
          if child < 0 || child >= node_count {
            return Err(
              V4GlbError::InvalidNodeHierarchy(
                "nodes[\{ni}].children[\{ci}]=\{child} out of range",
              ),
            )
          }
          if child == ni {
            return Err(
              V4GlbError::InvalidNodeHierarchy("nodes[\{ni}] cannot parent itself"),
            )
          }
          if parents[child] != -1 {
            return Err(
              V4GlbError::InvalidNodeHierarchy(
                "node \{child} has multiple parents (\{parents[child]} and \{ni})",
              ),
            )
          }
          parents[child] = ni
          children.push(child)
        }
      }
      None => ()
    }
    let morph_w : Array[Float] = []
    let expected_w_len = if mesh_idx >= 0 {
      meshes[mesh_idx].default_morph_weights.length()
    } else {
      0
    }
    match nobj.get("weights") {
      Some(wj) => {
        let warr = match json_as_array(wj) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidMorphTarget("nodes[\{ni}].weights must be array"),
            )
        }
        if warr.length() != expected_w_len {
          return Err(
            V4GlbError::InvalidMorphTarget(
              "nodes[\{ni}].weights length \{warr.length()} != \{expected_w_len}",
            ),
          )
        }
        for wi = 0; wi < warr.length(); wi = wi + 1 {
          match json_as_double(warr[wi]) {
            Some(v) => morph_w.push(Float::from_double(v))
            None =>
              return Err(
                V4GlbError::NonFiniteFloat("nodes[\{ni}].weights[\{wi}] non-finite"),
              )
          }
        }
      }
      None =>
        if mesh_idx >= 0 {
          for wi = 0; wi < expected_w_len; wi = wi + 1 {
            morph_w.push(meshes[mesh_idx].default_morph_weights[wi])
          }
        }
    }
    node_names.push(name)
    node_children.push(children)
    node_meshes.push(mesh_idx)
    node_skins.push(skin_idx)
    node_trs_list.push({ translation, rotation, scale })
    node_weights_list.push(morph_w)
  }

  // Acyclicity & topological parent-before-child ordering check
  let visited : FixedArray[Int] = FixedArray::make(node_count, 0) // 0=unvisited, 1=visiting, 2=done
  for start = 0; start < node_count; start = start + 1 {
    let mut cur = start
    let mut steps = 0
    while cur >= 0 {
      if steps > node_count {
        return Err(
          V4GlbError::InvalidNodeHierarchy("cycle detected in node parent chain"),
        )
      }
      cur = parents[cur]
      steps = steps + 1
    }
  }
  let topo_order : Array[Int] = []
  let queue : Array[Int] = []
  let root_nodes : Array[Int] = []
  for ni = 0; ni < node_count; ni = ni + 1 {
    if parents[ni] == -1 {
      root_nodes.push(ni)
      queue.push(ni)
      visited[ni] = 2
    }
  }
  let mut q_head = 0
  while q_head < queue.length() {
    let u = queue[q_head]
    q_head = q_head + 1
    topo_order.push(u)
    let ch = node_children[u]
    for ci = 0; ci < ch.length(); ci = ci + 1 {
      let c = ch[ci]
      if visited[c] != 0 {
        return Err(
          V4GlbError::InvalidNodeHierarchy("cycle or shared child at node \{c}"),
        )
      }
      visited[c] = 2
      queue.push(c)
    }
  }
  if topo_order.length() != node_count {
    return Err(
      V4GlbError::InvalidNodeHierarchy(
        "disconnected cycle: only \{topo_order.length()}/\{node_count} nodes reachable from roots",
      ),
    )
  }

  // Validate declared scenes (if present)
  match root.get("scenes").bind(json_as_array) {
    Some(scenes_arr) =>
      for si = 0; si < scenes_arr.length(); si = si + 1 {
        match json_as_object(scenes_arr[si]) {
          Some(sobj) =>
            match sobj.get("nodes").bind(json_as_array) {
              Some(s_nodes) =>
                for rj = 0; rj < s_nodes.length(); rj = rj + 1 {
                  let r = match json_as_int(s_nodes[rj]) {
                    Some(v) => v
                    None =>
                      return Err(
                        V4GlbError::InvalidNodeHierarchy(
                          "scenes[\{si}].nodes[\{rj}] invalid",
                        ),
                      )
                  }
                  if r < 0 || r >= node_count {
                    return Err(
                      V4GlbError::InvalidNodeHierarchy(
                        "scenes[\{si}].nodes[\{rj}]=\{r} out of range",
                      ),
                    )
                  }
                  if parents[r] != -1 {
                    return Err(
                      V4GlbError::InvalidNodeHierarchy(
                        "scenes[\{si}] root node \{r} has parent \{parents[r]}",
                      ),
                    )
                  }
                }
              None => ()
            }
          None =>
            return Err(
              V4GlbError::InvalidJson("scenes[\{si}] must be object"),
            )
        }
      }
    None => ()
  }

  // 10. Skins validation (joints bounds, uniqueness, inverseBindMatrices count) (SWB4-043)
  let skins : Array[V4NormalizedSkin] = []
  match root.get("skins") {
    Some(sj) => {
      let skins_arr = match json_as_array(sj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("skins must be array"))
      }
      for si = 0; si < skins_arr.length(); si = si + 1 {
        let sobj = match json_as_object(skins_arr[si]) {
          Some(m) => m
          None =>
            return Err(V4GlbError::InvalidJson("skins[\{si}] must be object"))
        }
        let sname = match sobj.get("name").bind(json_as_string) {
          Some(s) => s
          None => "skin_\{si}"
        }
        let joints_json = match sobj.get("joints").bind(json_as_array) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::UnsupportedSkinLayout("skins[\{si}] missing joints"),
            )
        }
        if joints_json.is_empty() || joints_json.length() > V4_CORE_MAX_JOINTS {
          return Err(
            V4GlbError::UnsupportedSkinLayout(
              "skins[\{si}].joints length \{joints_json.length()} out of [1, \{V4_CORE_MAX_JOINTS}]",
            ),
          )
        }
        let seen_joint : FixedArray[Bool] = FixedArray::make(node_count, false)
        let joints : Array[Int] = []
        for ji = 0; ji < joints_json.length(); ji = ji + 1 {
          let jnode = match json_as_int(joints_json[ji]) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::UnsupportedSkinLayout(
                  "skins[\{si}].joints[\{ji}] not int",
                ),
              )
          }
          if jnode < 0 || jnode >= node_count {
            return Err(
              V4GlbError::JointIndexOutOfRange(
                joint_slot=jnode,
                joint_count=node_count,
              ),
            )
          }
          if seen_joint[jnode] {
            return Err(
              V4GlbError::UnsupportedSkinLayout(
                "skins[\{si}] duplicate joint node \{jnode}",
              ),
            )
          }
          seen_joint[jnode] = true
          joints.push(jnode)
        }
        let skeleton = match sobj.get("skeleton") {
          Some(skj) => {
            let sk = match json_as_int(skj) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::UnsupportedSkinLayout(
                    "skins[\{si}].skeleton not int",
                  ),
                )
            }
            if sk < 0 || sk >= node_count {
              return Err(
                V4GlbError::JointIndexOutOfRange(
                  joint_slot=sk,
                  joint_count=node_count,
                ),
              )
            }
            sk
          }
          None => -1
        }
        let ibm_floats : Array[Float] = match sobj.get("inverseBindMatrices") {
          Some(ibj) => {
            let ib_idx = match json_as_int(ibj) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::UnsupportedSkinLayout(
                    "skins[\{si}].inverseBindMatrices invalid",
                  ),
                )
            }
            if ib_idx < 0 || ib_idx >= accessors.length() {
              return Err(
                V4GlbError::OutOfBounds(
                  "skins[\{si}].inverseBindMatrices accessor out of range",
                ),
              )
            }
            let ib_acc = accessors[ib_idx]
            if ib_acc.count != joints.length() {
              return Err(
                V4GlbError::InverseBindCountMismatch(
                  expected=joints.length(),
                  actual=ib_acc.count,
                ),
              )
            }
            match
              decode_f32_accessor_samples(
                bytes,
                env.bin_offset,
                declared_buf0_len,
                buffer_views,
                ib_acc,
                "MAT4",
                "inverseBindMatrices",
              ) {
              Ok(ms) => ms
              Err(e) => return Err(e)
            }
          }
          None => {
            let all_id : Array[Float] = Array(capacity=joints.length() * 16)
            let id = identity_mat4_floats()
            for _ji = 0; _ji < joints.length(); _ji = _ji + 1 {
              for k = 0; k < 16; k = k + 1 {
                all_id.push(id[k])
              }
            }
            all_id
          }
        }
        skins.push({
          name: sname,
          skeleton,
          joints,
          inverse_bind_matrices: ibm_floats,
        })
      }
    }
    None => ()
  }

  // 11. Cross-validate node skin bindings & JOINTS_0 bounds against skins[s].joints.length()
  let nodes : Array[V4NormalizedNode] = []
  for ni = 0; ni < node_count; ni = ni + 1 {
    let m_idx = node_meshes[ni]
    let s_idx = node_skins[ni]
    if s_idx >= 0 {
      if s_idx >= skins.length() {
        return Err(
          V4GlbError::UnsupportedSkinLayout(
            "nodes[\{ni}].skin \{s_idx} out of range",
          ),
        )
      }
      if m_idx < 0 {
        return Err(
          V4GlbError::UnsupportedSkinLayout(
            "nodes[\{ni}] binds skin \{s_idx} without a mesh",
          ),
        )
      }
      let joint_count = skins[s_idx].joints.length()
      let m = meshes[m_idx]
      for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
        let p = m.primitives[pi]
        if !p.is_skinned {
          return Err(
            V4GlbError::UnsupportedSkinLayout(
              "nodes[\{ni}] binds skin \{s_idx} to unskinned primitive \{pi}",
            ),
          )
        }
        for ji = 0; ji < p.joints.length(); ji = ji + 1 {
          let jslot = p.joints[ji]
          if jslot < 0 || jslot >= joint_count {
            return Err(
              V4GlbError::JointIndexOutOfRange(
                joint_slot=jslot,
                joint_count~,
              ),
            )
          }
        }
      }
    } else if m_idx >= 0 {
      let m = meshes[m_idx]
      for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
        if m.primitives[pi].is_skinned {
          return Err(
            V4GlbError::UnsupportedSkinLayout(
              "nodes[\{ni}] references skinned mesh \{m_idx} without skin binding",
            ),
          )
        }
      }
    }
    nodes.push({
      index: ni,
      name: node_names[ni],
      parent: parents[ni],
      children: node_children[ni],
      mesh: m_idx,
      skin: s_idx,
      trs: node_trs_list[ni],
      morph_weights: node_weights_list[ni],
    })
  }

  // 12. Animations validation (clip identities, STEP/LINEAR/CUBICSPLINE, finite values) (SWB4-043)
  let clips : Array[V4AnimClip] = []
  let seen_clip_ids : Map[String, Bool] = Map([])
  match root.get("animations") {
    Some(aj) => {
      let anims_arr = match json_as_array(aj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("animations must be array"))
      }
      for ai = 0; ai < anims_arr.length(); ai = ai + 1 {
        let aobj = match json_as_object(anims_arr[ai]) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidAnimation("animations[\{ai}] must be object"),
            )
        }
        let clip_id = match lookup_clip_id_for_index(clip_map, ai) {
          Some(mapped) => mapped
          None =>
            match aobj.get("name").bind(json_as_string) {
              Some(s) =>
                if s.is_empty() {
                  return Err(
                    V4GlbError::InvalidClipIdentity(
                      "animations[\{ai}] has empty clip name",
                    ),
                  )
                } else {
                  s
                }
              None =>
                return Err(
                  V4GlbError::InvalidClipIdentity(
                    "animations[\{ai}] missing required clip name/identity",
                  ),
                )
            }
        }
        if seen_clip_ids.contains(clip_id) {
          return Err(
            V4GlbError::InvalidClipIdentity("duplicate clip identity \{clip_id}"),
          )
        }
        seen_clip_ids[clip_id] = true

        let samplers_json = match aobj.get("samplers").bind(json_as_array) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidAnimation(
                "animations[\{ai}] missing samplers",
              ),
            )
        }
        let channels_json = match aobj.get("channels").bind(json_as_array) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidAnimation(
                "animations[\{ai}] missing channels",
              ),
            )
        }
        if samplers_json.is_empty() || channels_json.is_empty() {
          return Err(
            V4GlbError::InvalidAnimation(
              "animations[\{ai}] must have at least one sampler and channel",
            ),
          )
        }

        // Parse channels first so we know each sampler's target path & morph count
        let channels : Array[V4AnimChannel] = []
        let seen_targets : Map[String, Bool] = Map([])
        let sampler_paths : Array[V4AnimPath?] = Array::make(
          samplers_json.length(),
          None,
        )
        let sampler_morph_counts : Array[Int] = Array::make(
          samplers_json.length(),
          0,
        )
        for ci = 0; ci < channels_json.length(); ci = ci + 1 {
          let cobj = match json_as_object(channels_json[ci]) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidAnimation("channel[\{ci}] not object"),
              )
          }
          let s_idx = match cobj.get("sampler").bind(json_as_int) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::InvalidAnimation("channel[\{ci}] missing sampler"),
              )
          }
          if s_idx < 0 || s_idx >= samplers_json.length() {
            return Err(
              V4GlbError::OutOfBounds(
                "channel[\{ci}].sampler \{s_idx} out of range",
              ),
            )
          }
          let tobj = match cobj.get("target").bind(json_as_object) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidAnimation("channel[\{ci}] missing target"),
              )
          }
          let path_str = match tobj.get("path").bind(json_as_string) {
            Some(s) => s
            None =>
              return Err(
                V4GlbError::InvalidAnimation("channel[\{ci}] missing target.path"),
              )
          }
          if path_str == "pointer" {
            if !profile.animation_pointer_enabled {
              return Err(
                V4GlbError::UnsupportedRequiredExtension(
                  "KHR_animation_pointer",
                ),
              )
            }
            return Err(
              V4GlbError::UnsupportedProfileFeature(
                "KHR_animation_pointer channel path not implemented in core decoder",
              ),
            )
          }
          let path : V4AnimPath = match path_str {
            "translation" => V4AnimPath::Translation
            "rotation" => V4AnimPath::Rotation
            "scale" => V4AnimPath::Scale
            "weights" => V4AnimPath::Weights
            _ =>
              return Err(
                V4GlbError::UnsupportedProfileFeature(
                  "unsupported animation path \{path_str}",
                ),
              )
          }
          let target_node = match tobj.get("node").bind(json_as_int) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::InvalidAnimation("channel[\{ci}] missing target.node"),
              )
          }
          if target_node < 0 || target_node >= node_count {
            return Err(
              V4GlbError::OutOfBounds(
                "channel[\{ci}].target.node \{target_node} out of range",
              ),
            )
          }
          let tkey = "\{target_node}:\{path_str}"
          if seen_targets.contains(tkey) {
            return Err(
              V4GlbError::InvalidAnimation(
                "duplicate animation channel targeting \{tkey}",
              ),
            )
          }
          seen_targets[tkey] = true

          let mut morph_cnt = 0
          if path == V4AnimPath::Weights {
            let m_idx = nodes[target_node].mesh
            if m_idx < 0 || meshes[m_idx].default_morph_weights.is_empty() {
              return Err(
                V4GlbError::InvalidAnimation(
                  "weights channel targets node \{target_node} with no morph targets",
                ),
              )
            }
            morph_cnt = meshes[m_idx].default_morph_weights.length()
          }
          match sampler_paths[s_idx] {
            None => {
              sampler_paths[s_idx] = Some(path)
              sampler_morph_counts[s_idx] = morph_cnt
            }
            Some(prev_path) =>
              if prev_path != path || sampler_morph_counts[s_idx] != morph_cnt {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler \{s_idx} shared across incompatible paths/morph counts",
                  ),
                )
              }
          }
          channels.push({ sampler_index: s_idx, target_node, path })
        }

        // Decode and validate each sampler
        let samplers : Array[V4AnimSampler] = []
        let mut max_time : Float = 0.0
        for si = 0; si < samplers_json.length(); si = si + 1 {
          let sobj = match json_as_object(samplers_json[si]) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidAnimation("sampler[\{si}] not object"),
              )
          }
          let in_idx = match sobj.get("input").bind(json_as_int) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::InvalidAnimation("sampler[\{si}] missing input"),
              )
          }
          let out_idx = match sobj.get("output").bind(json_as_int) {
            Some(v) => v
            None =>
              return Err(
                V4GlbError::InvalidAnimation("sampler[\{si}] missing output"),
              )
          }
          if in_idx < 0 ||
            in_idx >= accessors.length() ||
            out_idx < 0 ||
            out_idx >= accessors.length() {
            return Err(
              V4GlbError::OutOfBounds(
                "sampler[\{si}] input/output accessor out of range",
              ),
            )
          }
          let interp = match sobj.get("interpolation") {
            None | Some(String("LINEAR")) => V4Interpolation::Linear
            Some(String("STEP")) => V4Interpolation::Step
            Some(String("CUBICSPLINE")) => V4Interpolation::CubicSpline
            _ =>
              return Err(
                V4GlbError::UnsupportedProfileFeature(
                  "sampler[\{si}] unsupported interpolation mode",
                ),
              )
          }
          let timestamps = match
            decode_f32_accessor_samples(
              bytes,
              env.bin_offset,
              declared_buf0_len,
              buffer_views,
              accessors[in_idx],
              "SCALAR",
              "anim.input",
            ) {
            Ok(ts) => ts
            Err(e) => return Err(e)
          }
          if timestamps.is_empty() {
            return Err(
              V4GlbError::InvalidAnimation("sampler[\{si}] empty timestamps"),
            )
          }
          for ti = 0; ti < timestamps.length(); ti = ti + 1 {
            if timestamps[ti] < 0.0 {
              return Err(
                V4GlbError::InvalidAnimation(
                  "sampler[\{si}] negative timestamp \{timestamps[ti]}",
                ),
              )
            }
            if ti > 0 && timestamps[ti] < timestamps[ti - 1] {
              return Err(
                V4GlbError::InvalidAnimation(
                  "sampler[\{si}] non-monotonic timestamps at \{ti}",
                ),
              )
            }
          }
          let last_t = timestamps[timestamps.length() - 1]
          if last_t > max_time {
            max_time = last_t
          }
          let factor = if interp == V4Interpolation::CubicSpline { 3 } else { 1 }
          let key_count = timestamps.length()
          let out_acc = accessors[out_idx]
          let (values, stride_floats) = match sampler_paths[si] {
            Some(V4AnimPath::Translation) | Some(V4AnimPath::Scale) => {
              if out_acc.count != key_count * factor {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] VEC3 output count \{out_acc.count} != \{key_count * factor}",
                  ),
                )
              }
              let vs = match
                decode_f32_accessor_samples(
                  bytes,
                  env.bin_offset,
                  declared_buf0_len,
                  buffer_views,
                  out_acc,
                  "VEC3",
                  "anim.output.vec3",
                ) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              (vs, 3)
            }
            Some(V4AnimPath::Rotation) => {
              if out_acc.count != key_count * factor {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] VEC4 rotation count \{out_acc.count} != \{key_count * factor}",
                  ),
                )
              }
              let vs = match
                decode_f32_or_normalized_accessor_samples(
                  bytes,
                  env.bin_offset,
                  declared_buf0_len,
                  buffer_views,
                  out_acc,
                  "VEC4",
                  "anim.output.quat",
                ) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              // Normalize actual value keyframes (every slot for STEP/LINEAR, middle slot 3*k+1 for CUBICSPLINE)
              for k = 0; k < key_count; k = k + 1 {
                let slot = if interp == V4Interpolation::CubicSpline {
                  k * 3 + 1
                } else {
                  k
                }
                let q = match
                  normalize_quat(
                    vs[slot * 4].to_double(),
                    vs[slot * 4 + 1].to_double(),
                    vs[slot * 4 + 2].to_double(),
                    vs[slot * 4 + 3].to_double(),
                    quat_tolerance,
                    "anim[\{ai}].sampler[\{si}].key[\{k}]",
                  ) {
                  Ok(nq) => nq
                  Err(e) => return Err(e)
                }
                vs[slot * 4] = q.x
                vs[slot * 4 + 1] = q.y
                vs[slot * 4 + 2] = q.z
                vs[slot * 4 + 3] = q.w
              }
              (vs, 4)
            }
            Some(V4AnimPath::Weights) => {
              let mc = sampler_morph_counts[si]
              if out_acc.count != key_count * factor * mc {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] weights output count \{out_acc.count} != \{key_count * factor * mc}",
                  ),
                )
              }
              let vs = match
                decode_f32_or_normalized_accessor_samples(
                  bytes,
                  env.bin_offset,
                  declared_buf0_len,
                  buffer_views,
                  out_acc,
                  "SCALAR",
                  "anim.output.weights",
                ) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              (vs, mc)
            }
            None =>
              return Err(
                V4GlbError::InvalidAnimation(
                  "sampler[\{si}] unreferenced by any channel",
                ),
              )
          }
          samplers.push({ interpolation: interp, timestamps, values, stride_floats })
        }
        clips.push({
          clip_id,
          gltf_index: ai,
          duration_sec: max_time,
          samplers,
          channels,
        })
      }
    }
    None => ()
  }

  // Verify every clip_map entry resolved to an actual animation clip
  for i = 0; i < clip_map.length(); i = i + 1 {
    let (cid, idx) = clip_map[i]
    if idx < 0 || idx >= clips.length() {
      return Err(
        V4GlbError::InvalidClipIdentity(
          "manifest clip_map entry \{cid} -> \{idx} missing from GLB animations",
        ),
      )
    }
  }

  let digest = @idb.sha256_bytes(bytes)
  Ok({
    artifact_digest: digest,
    scene_revision,
    profile_name: profile.profile_name,
    extensions_used,
    root_nodes,
    topological_order: topo_order,
    nodes,
    meshes,
    skins,
    clips,
    total_vertices,
    total_triangles,
  })
}

///|
fn eval_sampler_floats(sampler : V4AnimSampler, time_sec : Float) -> Array[Float] {
  let ts = sampler.timestamps
  let n = ts.length()
  let stride = sampler.stride_floats
  let out : Array[Float] = Array::make(stride, 0.0)
  if n == 1 || time_sec <= ts[0] {
    let base = if sampler.interpolation == V4Interpolation::CubicSpline {
      stride
    } else {
      0
    }
    for c = 0; c < stride; c = c + 1 {
      out[c] = sampler.values[base + c]
    }
    return out
  }
  if time_sec >= ts[n - 1] {
    let base = if sampler.interpolation == V4Interpolation::CubicSpline {
      ((n - 1) * 3 + 1) * stride
    } else {
      (n - 1) * stride
    }
    for c = 0; c < stride; c = c + 1 {
      out[c] = sampler.values[base + c]
    }
    return out
  }
  let mut k = 0
  while k + 1 < n && ts[k + 1] <= time_sec {
    k = k + 1
  }
  let t0 = ts[k].to_double()
  let t1 = ts[k + 1].to_double()
  let dt = t1 - t0
  let s = if dt > 0.0 { (time_sec.to_double() - t0) / dt } else { 0.0 }
  match sampler.interpolation {
    Step => {
      let base = k * stride
      for c = 0; c < stride; c = c + 1 {
        out[c] = sampler.values[base + c]
      }
    }
    Linear => {
      let b0 = k * stride
      let b1 = (k + 1) * stride
      for c = 0; c < stride; c = c + 1 {
        let v0 = sampler.values[b0 + c].to_double()
        let v1 = sampler.values[b1 + c].to_double()
        out[c] = Float::from_double(v0 + (v1 - v0) * s)
      }
    }
    CubicSpline => {
      let s2 = s * s
      let s3 = s2 * s
      let h00 = 2.0 * s3 - 3.0 * s2 + 1.0
      let h10 = s3 - 2.0 * s2 + s
      let h01 = -2.0 * s3 + 3.0 * s2
      let h11 = s3 - s2
      let vk_off = (k * 3 + 1) * stride
      let bk_off = (k * 3 + 2) * stride
      let ak1_off = (k + 1) * 3 * stride
      let vk1_off = ((k + 1) * 3 + 1) * stride
      for c = 0; c < stride; c = c + 1 {
        let vk = sampler.values[vk_off + c].to_double()
        let bk = sampler.values[bk_off + c].to_double()
        let ak1 = sampler.values[ak1_off + c].to_double()
        let vk1 = sampler.values[vk1_off + c].to_double()
        out[c] = Float::from_double(
          h00 * vk + dt * h10 * bk + h01 * vk1 + dt * h11 * ak1,
        )
      }
    }
  }
  out
}

///|
fn eval_sampler_quat(sampler : V4AnimSampler, time_sec : Float) -> V4Quat {
  let ts = sampler.timestamps
  let n = ts.length()
  if sampler.interpolation == V4Interpolation::Linear &&
    n > 1 &&
    time_sec > ts[0] &&
    time_sec < ts[n - 1] {
    let mut k = 0
    while k + 1 < n && ts[k + 1] <= time_sec {
      k = k + 1
    }
    let t0 = ts[k].to_double()
    let t1 = ts[k + 1].to_double()
    let dt = t1 - t0
    let s = if dt > 0.0 { (time_sec.to_double() - t0) / dt } else { 0.0 }
    let b0 = k * 4
    let b1 = (k + 1) * 4
    let x0 = sampler.values[b0].to_double()
    let y0 = sampler.values[b0 + 1].to_double()
    let z0 = sampler.values[b0 + 2].to_double()
    let w0 = sampler.values[b0 + 3].to_double()
    let mut x1 = sampler.values[b1].to_double()
    let mut y1 = sampler.values[b1 + 1].to_double()
    let mut z1 = sampler.values[b1 + 2].to_double()
    let mut w1 = sampler.values[b1 + 3].to_double()
    if x0 * x1 + y0 * y1 + z0 * z1 + w0 * w1 < 0.0 {
      x1 = -x1
      y1 = -y1
      z1 = -z1
      w1 = -w1
    }
    let rx = x0 + (x1 - x0) * s
    let ry = y0 + (y1 - y0) * s
    let rz = z0 + (z1 - z0) * s
    let rw = w0 + (w1 - w0) * s
    let len = (rx * rx + ry * ry + rz * rz + rw * rw).sqrt()
    if len > 0.0 {
      return {
        x: Float::from_double(rx / len),
        y: Float::from_double(ry / len),
        z: Float::from_double(rz / len),
        w: Float::from_double(rw / len),
      }
    }
  }
  let raw = eval_sampler_floats(sampler, time_sec)
  let rx = raw[0].to_double()
  let ry = raw[1].to_double()
  let rz = raw[2].to_double()
  let rw = raw[3].to_double()
  let len = (rx * rx + ry * ry + rz * rz + rw * rw).sqrt()
  if len > 0.0 {
    {
      x: Float::from_double(rx / len),
      y: Float::from_double(ry / len),
      z: Float::from_double(rz / len),
      w: Float::from_double(rw / len),
    }
  } else {
    { x: 0.0, y: 0.0, z: 0.0, w: 1.0 }
  }
}

///|
/// Samples an admitted `V4NormalizedAsset` clip at an explicit non-negative finite
/// timestamp, returning deterministic per-node TRS and morph weights (`SWB4-043`).
pub fn sample_normalized_clip(
  asset : V4NormalizedAsset,
  clip_id : String,
  time_sec : Float,
) -> Result[Array[V4SampledNodePose], V4GlbError] {
  if !float_is_finite(time_sec) || time_sec < 0.0 {
    return Err(
      V4GlbError::InvalidAnimation(
        "sample timestamp must be finite and non-negative",
      ),
    )
  }
  let mut found_clip : V4AnimClip? = None
  for i = 0; i < asset.clips.length(); i = i + 1 {
    if asset.clips[i].clip_id == clip_id {
      found_clip = Some(asset.clips[i])
    }
  }
  let clip = match found_clip {
    Some(c) => c
    None =>
      return Err(V4GlbError::InvalidClipIdentity("unknown clip_id \{clip_id}"))
  }
  let poses : Array[V4SampledNodePose] = []
  for ni = 0; ni < asset.nodes.length(); ni = ni + 1 {
    let node = asset.nodes[ni]
    let mw : Array[Float] = []
    for k = 0; k < node.morph_weights.length(); k = k + 1 {
      mw.push(node.morph_weights[k])
    }
    poses.push({ node_index: ni, trs: node.trs, morph_weights: mw })
  }
  for ci = 0; ci < clip.channels.length(); ci = ci + 1 {
    let ch = clip.channels[ci]
    let sampler = clip.samplers[ch.sampler_index]
    let cur = poses[ch.target_node]
    match ch.path {
      Translation => {
        let v = eval_sampler_floats(sampler, time_sec)
        poses[ch.target_node] = {
          node_index: cur.node_index,
          trs: {
            translation: { x: v[0], y: v[1], z: v[2] },
            rotation: cur.trs.rotation,
            scale: cur.trs.scale,
          },
          morph_weights: cur.morph_weights,
        }
      }
      Rotation => {
        let q = eval_sampler_quat(sampler, time_sec)
        poses[ch.target_node] = {
          node_index: cur.node_index,
          trs: {
            translation: cur.trs.translation,
            rotation: q,
            scale: cur.trs.scale,
          },
          morph_weights: cur.morph_weights,
        }
      }
      Scale => {
        let v = eval_sampler_floats(sampler, time_sec)
        poses[ch.target_node] = {
          node_index: cur.node_index,
          trs: {
            translation: cur.trs.translation,
            rotation: cur.trs.rotation,
            scale: { x: v[0], y: v[1], z: v[2] },
          },
          morph_weights: cur.morph_weights,
        }
      }
      Weights => {
        let ws = eval_sampler_floats(sampler, time_sec)
        poses[ch.target_node] = {
          node_index: cur.node_index,
          trs: cur.trs,
          morph_weights: ws,
        }
      }
    }
  }
  Ok(poses)
}
