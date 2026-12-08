///|
/// Unified canonical glTF 2.0 / GLB 2.0 admission decoder (`SWB6-073`, `SWB6-074`, `SWB6-079`).
/// Admits binary GLB and external glTF scenes through one canonical typed pipeline supporting:
/// - `node.matrix` (4x4 column-major) with accurate TRS decomposition and exact matrix retention
/// - `accessor.sparse` with overflow-safe bounds checks and zero-initialized omitted `bufferView`
/// - Non-indexed triangle primitives (synthesizing sequential indices with bounds checks)
/// - Deterministic synthetic clip naming (`"clip_<index>"`) for unnamed animation clips
/// - Full PBR material & KHR extension extraction (`KHR_texture_transform`, `KHR_materials_unlit`,
///   `KHR_materials_sheen`, `KHR_materials_specular`, `KHR_materials_clearcoat`,
///   `KHR_materials_transmission`, `KHR_materials_volume`, `KHR_materials_ior`,
///   `KHR_materials_emissive_strength`)
/// - `KHR_lights_punctual`, `EXT_mesh_gpu_instancing`, `KHR_mesh_quantization`,
///   `EXT_texture_webp`, `EXT_texture_avif`, `KHR_texture_basisu`, and `EXT_meshopt_compression`
/// - Fail-closed `extensionsRequired` and bounds/buffer-length refusal before asset emission
/// - Deterministic canonical semantic asset digest for GLB/glTF, matrix/TRS, sparse/dense,
///   and indexed/non-indexed twin equivalence.

///|
const V6_PI_OVER_4 : Double = 0.7853981633974483

///|
const V6_PI_OVER_2 : Double = 1.5707963267948966

///|
const V6_DEFAULT_ATTENUATION_DISTANCE : Float = 1000000.0

///|
/// Returns the pinned list of glTF 2.0 extensions admitted by `Profile::V6Unified`.
pub fn v6_admitted_extensions() -> Array[String] {
  [
    "EXT_meshopt_compression",
    "KHR_texture_transform",
    "KHR_materials_unlit",
    "KHR_materials_sheen",
    "KHR_materials_specular",
    "KHR_materials_clearcoat",
    "KHR_materials_transmission",
    "KHR_materials_volume",
    "KHR_materials_ior",
    "KHR_materials_emissive_strength",
    "KHR_lights_punctual",
    "EXT_mesh_gpu_instancing",
    "KHR_mesh_quantization",
    "EXT_texture_webp",
    "EXT_texture_avif",
    "KHR_texture_basisu",
  ]
}

///|
/// Returns whether `extension_name` is in the unified v6 admitted extension set.
pub fn v6_extension_is_admitted(extension_name : String) -> Bool {
  match extension_name {
    "EXT_meshopt_compression"
    | "KHR_texture_transform"
    | "KHR_materials_unlit"
    | "KHR_materials_sheen"
    | "KHR_materials_specular"
    | "KHR_materials_clearcoat"
    | "KHR_materials_transmission"
    | "KHR_materials_volume"
    | "KHR_materials_ior"
    | "KHR_materials_emissive_strength"
    | "KHR_lights_punctual"
    | "EXT_mesh_gpu_instancing"
    | "KHR_mesh_quantization"
    | "EXT_texture_webp"
    | "EXT_texture_avif"
    | "KHR_texture_basisu" => true
    _ => false
  }
}

///|
fn v6_profile_supports_extension(
  profile : Profile,
  ext_profile : V4ExtensionProfile,
  extension_name : String,
) -> Bool {
  match profile {
    Profile::V4Core => ext_profile.supports_name(extension_name)
    Profile::V6Unified =>
      match extension_name {
        "EXT_meshopt_compression" => ext_profile.meshopt_enabled
        "KHR_draco_mesh_compression" => ext_profile.draco_enabled
        "KHR_animation_pointer" => ext_profile.animation_pointer_enabled
        _ => v6_extension_is_admitted(extension_name)
      }
  }
}

///|
/// Validates `extensionsRequired` and `extensionsUsed` fail-closed for the active
/// `Profile` and `V4ExtensionProfile`, returning `(extensions_used, extensions_required)`.
pub fn check_required_extensions_v6(
  root : Map[String, Json],
  profile : Profile,
  ext_profile : V4ExtensionProfile,
) -> Result[(Array[String], Array[String]), V4GlbError] {
  let required : Array[String] = []
  match root.get("extensionsRequired") {
    Some(Array(req_arr)) =>
      for i = 0; i < req_arr.length(); i = i + 1 {
        match req_arr[i] {
          String(ext_name) => {
            if !v6_profile_supports_extension(profile, ext_profile, ext_name) {
              return Err(V4GlbError::UnsupportedRequiredExtension(ext_name))
            }
            required.push(ext_name)
          }
          _ =>
            return Err(
              V4GlbError::InvalidJson(
                "extensionsRequired[\{i}] must be a string",
              ),
            )
        }
      }
    Some(_) =>
      return Err(
        V4GlbError::InvalidJson("extensionsRequired must be an array"),
      )
    None => ()
  }
  let used : Array[String] = []
  match root.get("extensionsUsed") {
    Some(Array(used_arr)) =>
      for i = 0; i < used_arr.length(); i = i + 1 {
        match used_arr[i] {
          String(ext_name) => used.push(ext_name)
          _ =>
            return Err(
              V4GlbError::InvalidJson("extensionsUsed[\{i}] must be a string"),
            )
        }
      }
    Some(_) =>
      return Err(V4GlbError::InvalidJson("extensionsUsed must be an array"))
    None => ()
  }
  Ok((used, required))
}

///|
fn clean_zero_f32(v : Float) -> Float {
  if v == 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn canonicalize_quat_sign(q : V4Quat) -> V4Quat {
  let eps : Float = 0.000001
  let negate = if q.w > eps {
    false
  } else if q.w < -eps {
    true
  } else if q.z > eps {
    false
  } else if q.z < -eps {
    true
  } else if q.y > eps {
    false
  } else if q.y < -eps {
    true
  } else {
    q.x < -eps
  }
  if negate {
    {
      x: clean_zero_f32(-q.x),
      y: clean_zero_f32(-q.y),
      z: clean_zero_f32(-q.z),
      w: clean_zero_f32(-q.w),
    }
  } else {
    {
      x: clean_zero_f32(q.x),
      y: clean_zero_f32(q.y),
      z: clean_zero_f32(q.z),
      w: clean_zero_f32(q.w),
    }
  }
}

///|
/// Composes a column-major 4x4 affine matrix (`T * R * S`) from a `V4NodeTrs`.
pub fn v6_trs_to_mat4(trs : V4NodeTrs) -> Array[Float] {
  let x = trs.rotation.x.to_double()
  let y = trs.rotation.y.to_double()
  let z = trs.rotation.z.to_double()
  let w = trs.rotation.w.to_double()
  let x2 = x + x
  let y2 = y + y
  let z2 = z + z
  let xx = x * x2
  let xy = x * y2
  let xz = x * z2
  let yy = y * y2
  let yz = y * z2
  let zz = z * z2
  let wx = w * x2
  let wy = w * y2
  let wz = w * z2
  let sx = trs.scale.x.to_double()
  let sy = trs.scale.y.to_double()
  let sz = trs.scale.z.to_double()
  [
    clean_zero_f32(Float::from_double((1.0 - (yy + zz)) * sx)),
    clean_zero_f32(Float::from_double((xy + wz) * sx)),
    clean_zero_f32(Float::from_double((xz - wy) * sx)),
    0.0,
    clean_zero_f32(Float::from_double((xy - wz) * sy)),
    clean_zero_f32(Float::from_double((1.0 - (xx + zz)) * sy)),
    clean_zero_f32(Float::from_double((yz + wx) * sy)),
    0.0,
    clean_zero_f32(Float::from_double((xz + wy) * sz)),
    clean_zero_f32(Float::from_double((yz - wx) * sz)),
    clean_zero_f32(Float::from_double((1.0 - (xx + yy)) * sz)),
    0.0,
    clean_zero_f32(trs.translation.x),
    clean_zero_f32(trs.translation.y),
    clean_zero_f32(trs.translation.z),
    1.0,
  ]
}

///|
fn abs_f64(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
/// Accurately decomposes a 16-element column-major glTF 2.0 node matrix into
/// `(translation, unit rotation quaternion, scale)` (`SWB6-073`).
/// Rejects non-finite elements or non-affine bottom rows (`[m3, m7, m11, m15] != [0, 0, 0, 1]`).
pub fn v6_mat4_to_trs(
  m : Array[Float],
  quat_tolerance? : Double = 0.01,
) -> Result[V4NodeTrs, V4GlbError] {
  if m.length() != 16 {
    return Err(
      V4GlbError::InvalidTransform(
        "node.matrix must have 16 elements, got \{m.length()}",
      ),
    )
  }
  for i = 0; i < 16; i = i + 1 {
    if !float_is_finite(m[i]) {
      return Err(
        V4GlbError::NonFiniteFloat("node.matrix[\{i}] is non-finite"),
      )
    }
  }
  let row3_eps = 0.0001
  if abs_f64(m[3].to_double()) > row3_eps ||
    abs_f64(m[7].to_double()) > row3_eps ||
    abs_f64(m[11].to_double()) > row3_eps ||
    abs_f64(m[15].to_double() - 1.0) > row3_eps {
    return Err(
      V4GlbError::InvalidTransform(
        "node.matrix bottom row must be [0, 0, 0, 1] for TRS decomposition",
      ),
    )
  }
  let m0 = m[0].to_double()
  let m1 = m[1].to_double()
  let m2 = m[2].to_double()
  let m4 = m[4].to_double()
  let m5 = m[5].to_double()
  let m6 = m[6].to_double()
  let m8 = m[8].to_double()
  let m9 = m[9].to_double()
  let m10 = m[10].to_double()
  let tx = clean_zero_f32(m[12])
  let ty = clean_zero_f32(m[13])
  let tz = clean_zero_f32(m[14])

  let mut sx = (m0 * m0 + m1 * m1 + m2 * m2).sqrt()
  let sy = (m4 * m4 + m5 * m5 + m6 * m6).sqrt()
  let sz = (m8 * m8 + m9 * m9 + m10 * m10).sqrt()

  let det = m0 * (m5 * m10 - m6 * m9) -
    m4 * (m1 * m10 - m2 * m9) +
    m8 * (m1 * m6 - m2 * m5)
  if det < 0.0 {
    sx = -sx
  }

  let eps = 1.0e-12
  let rot : V4Quat = if abs_f64(sx) < eps ||
    abs_f64(sy) < eps ||
    abs_f64(sz) < eps {
    { x: 0.0, y: 0.0, z: 0.0, w: 1.0 }
  } else {
    let r00 = m0 / sx
    let r10 = m1 / sx
    let r20 = m2 / sx
    let r01 = m4 / sy
    let r11 = m5 / sy
    let r21 = m6 / sy
    let r02 = m8 / sz
    let r12 = m9 / sz
    let r22 = m10 / sz

    let trace = r00 + r11 + r22
    let (qx, qy, qz, qw) = if trace > 0.0 {
      let disc = trace + 1.0
      if disc <= 0.0 || !double_is_finite(disc) {
        return Err(
          V4GlbError::InvalidTransform(
            "node.matrix rotation component is degenerate",
          ),
        )
      }
      let s = 2.0 * disc.sqrt()
      (
        (r21 - r12) / s,
        (r02 - r20) / s,
        (r10 - r01) / s,
        0.25 * s,
      )
    } else if r00 > r11 && r00 > r22 {
      let disc = 1.0 + r00 - r11 - r22
      if disc <= 0.0 || !double_is_finite(disc) {
        return Err(
          V4GlbError::InvalidTransform(
            "node.matrix rotation component is degenerate",
          ),
        )
      }
      let s = 2.0 * disc.sqrt()
      (
        0.25 * s,
        (r01 + r10) / s,
        (r02 + r20) / s,
        (r21 - r12) / s,
      )
    } else if r11 > r22 {
      let disc = 1.0 + r11 - r00 - r22
      if disc <= 0.0 || !double_is_finite(disc) {
        return Err(
          V4GlbError::InvalidTransform(
            "node.matrix rotation component is degenerate",
          ),
        )
      }
      let s = 2.0 * disc.sqrt()
      (
        (r01 + r10) / s,
        0.25 * s,
        (r12 + r21) / s,
        (r02 - r20) / s,
      )
    } else {
      let disc = 1.0 + r22 - r00 - r11
      if disc <= 0.0 || !double_is_finite(disc) {
        return Err(
          V4GlbError::InvalidTransform(
            "node.matrix rotation component is degenerate",
          ),
        )
      }
      let s = 2.0 * disc.sqrt()
      (
        (r02 + r20) / s,
        (r12 + r21) / s,
        0.25 * s,
        (r10 - r01) / s,
      )
    }
    match normalize_quat(qx, qy, qz, qw, quat_tolerance, "node.matrix.rotation") {
      Ok(q) => canonicalize_quat_sign(q)
      Err(e) => return Err(e)
    }
  }
  Ok({
    translation: { x: tx, y: ty, z: tz },
    rotation: rot,
    scale: {
      x: clean_zero_f32(Float::from_double(sx)),
      y: clean_zero_f32(Float::from_double(sy)),
      z: clean_zero_f32(Float::from_double(sz)),
    },
  })
}

///|
fn parse_mat4_json(
  arr_j : Json,
  label : String,
) -> Result[Array[Float], V4GlbError] {
  match json_as_array(arr_j) {
    Some(arr) => {
      if arr.length() != 16 {
        return Err(
          V4GlbError::InvalidTransform(
            "\{label} must have 16 elements, got \{arr.length()}",
          ),
        )
      }
      let out : Array[Float] = Array(capacity=16)
      for i = 0; i < 16; i = i + 1 {
        match json_as_double(arr[i]) {
          Some(v) => {
            let f = Float::from_double(v)
            if !float_is_finite(f) {
              return Err(
                V4GlbError::NonFiniteFloat("\{label}[\{i}] is non-finite"),
              )
            }
            out.push(clean_zero_f32(f))
          }
          None =>
            return Err(
              V4GlbError::NonFiniteFloat("\{label}[\{i}] must be finite number"),
            )
        }
      }
      Ok(out)
    }
    None => Err(V4GlbError::InvalidTransform("\{label} must be an array"))
  }
}

///|
fn base64_decode_char(ch : UInt16) -> Int {
  let c = ch.to_int()
  if c >= 65 && c <= 90 {
    c - 65
  } else if c >= 97 && c <= 122 {
    c - 97 + 26
  } else if c >= 48 && c <= 57 {
    c - 48 + 52
  } else if c == 43 {
    62
  } else if c == 47 {
    63
  } else {
    -1
  }
}

///|
fn decode_data_uri(uri : String) -> Result[(String, Bytes), V4GlbError] {
  if uri.length() < 5 ||
    uri[0] != 'd' ||
    uri[1] != 'a' ||
    uri[2] != 't' ||
    uri[3] != 'a' ||
    uri[4] != ':' {
    return Err(V4GlbError::ExternalBuffer("URI is not a data: URI"))
  }
  let mut comma = -1
  for i = 5; i < uri.length(); i = i + 1 {
    if uri[i] == ',' {
      comma = i
      break
    }
  }
  if comma < 0 {
    return Err(V4GlbError::InvalidJson("malformed data: URI missing comma"))
  }
  // Parse MIME type before optional ";base64"
  let meta_sb = StringBuilder()
  for i = 5; i < comma; i = i + 1 {
    meta_sb.write_char(Int::unsafe_to_char(uri[i].to_int()))
  }
  let meta = meta_sb.to_string()
  let mut semi = -1
  for i = 0; i < meta.length(); i = i + 1 {
    if meta[i] == ';' {
      semi = i
      break
    }
  }
  let is_base64 = meta.length() >= 7 &&
    meta[meta.length() - 7] == ';' &&
    meta[meta.length() - 6] == 'b' &&
    meta[meta.length() - 5] == 'a' &&
    meta[meta.length() - 4] == 's' &&
    meta[meta.length() - 3] == 'e' &&
    meta[meta.length() - 2] == '6' &&
    meta[meta.length() - 1] == '4'
  if !is_base64 {
    return Err(
      V4GlbError::InvalidJson("data: URI must use ;base64 encoding"),
    )
  }
  let mime = if semi > 0 {
    let msb = StringBuilder()
    for i = 0; i < semi; i = i + 1 {
      msb.write_char(Int::unsafe_to_char(meta[i].to_int()))
    }
    msb.to_string()
  } else {
    ""
  }
  // Collect non-whitespace base64 symbols
  let clean : Array[UInt16] = []
  for i = comma + 1; i < uri.length(); i = i + 1 {
    let ch = uri[i]
    if ch != ' ' && ch != '\n' && ch != '\r' && ch != '\t' {
      clean.push(ch)
    }
  }
  if clean.length() % 4 != 0 {
    return Err(
      V4GlbError::InvalidJson("data: URI base64 payload has invalid length"),
    )
  }
  let out : Array[Byte] = Array(capacity=clean.length() / 4 * 3)
  let mut i = 0
  while i < clean.length() {
    let c0 = clean[i]
    let c1 = clean[i + 1]
    let c2 = clean[i + 2]
    let c3 = clean[i + 3]
    let v0 = base64_decode_char(c0)
    let v1 = base64_decode_char(c1)
    if v0 < 0 || v1 < 0 {
      return Err(V4GlbError::InvalidJson("invalid base64 character in data URI"))
    }
    let pad2 = c2 == '='
    let pad3 = c3 == '='
    if pad2 && !pad3 {
      return Err(V4GlbError::InvalidJson("invalid base64 padding in data URI"))
    }
    if (pad2 || pad3) && i + 4 < clean.length() {
      return Err(
        V4GlbError::InvalidJson("unexpected base64 padding before end of URI"),
      )
    }
    let v2 = if pad2 { 0 } else { base64_decode_char(c2) }
    let v3 = if pad3 { 0 } else { base64_decode_char(c3) }
    if (!pad2 && v2 < 0) || (!pad3 && v3 < 0) {
      return Err(V4GlbError::InvalidJson("invalid base64 character in data URI"))
    }
    let triple = (v0 << 18) | (v1 << 12) | (v2 << 6) | v3
    out.push(((triple >> 16) & 0xFF).to_byte())
    if !pad2 {
      out.push(((triple >> 8) & 0xFF).to_byte())
    }
    if !pad3 {
      out.push((triple & 0xFF).to_byte())
    }
    i = i + 4
  }
  Ok((mime, Bytes::from_array(out)))
}

///|
/// Validates a `V6Accessor`, including optional omitted `bufferView` (zero base)
/// and full checked overflow-safe bounds on `sparse.count`, `sparse.indices`, and
/// `sparse.values` (`SWB6-073`).
pub fn validate_v6_accessor(
  acc : V6Accessor,
  buffer_views : Array[V4BufferView],
) -> Result[Unit, V4GlbError] {
  let base = acc.base
  if base.count <= 0 || base.byte_offset < 0 {
    return Err(
      V4GlbError::OutOfBounds(
        "accessor has invalid count=\{base.count} byteOffset=\{base.byte_offset}",
      ),
    )
  }
  let comp_size = match component_byte_size_opt(base.component_type) {
    Some(s) => s
    None =>
      return Err(
        V4GlbError::BadAttributeFormat(
          "unsupported componentType \{base.component_type}",
        ),
      )
  }
  let comp_count = match type_component_count_opt(base.ty) {
    Some(c) => c
    None =>
      return Err(V4GlbError::BadAttributeFormat("unsupported type \{base.ty}"))
  }
  if base.component_size != comp_size || base.component_count != comp_count {
    return Err(
      V4GlbError::BadAttributeFormat("accessor component metadata mismatch"),
    )
  }
  let elem_size = v4_accessor_elem_size(comp_size, comp_count)
  if elem_size <= 0 {
    return Err(
      V4GlbError::BadAttributeFormat(
        "unsupported component/type combination \{base.component_type}/\{base.ty}",
      ),
    )
  }
  if base.buffer_view >= 0 {
    match validate_accessor(base, buffer_views) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let bv = buffer_views[base.buffer_view]
    let (base_bounds_ok, _base_end) = @v6p.gltf_accessor_bounds_checked(
      base.byte_offset,
      bv.byte_stride,
      base.count,
      elem_size,
      bv.byte_length,
    )
    if !base_bounds_ok {
      return Err(
        V4GlbError::ArithmeticOverflow(
          "accessor span failed v6_proofs::gltf_accessor_bounds_checked (view_len=\{bv.byte_length}, off=\{base.byte_offset}, count=\{base.count}, elem=\{elem_size}, stride=\{bv.byte_stride})",
        ),
      )
    }
  } else if base.byte_offset != 0 {
    return Err(
      V4GlbError::OutOfBounds(
        "accessor omitting bufferView must not declare non-zero byteOffset=\{base.byte_offset}",
      ),
    )
  }
  match acc.sparse {
    None => Ok(())
    Some(sp) => {
      if sp.count <= 0 || sp.count > base.count {
        return Err(
          V4GlbError::OutOfBounds(
            "accessor.sparse.count=\{sp.count} out of range [1, \{base.count}]",
          ),
        )
      }
      // Validate sparse.indices
      let idx_bv_i = sp.indices.buffer_view
      if idx_bv_i < 0 || idx_bv_i >= buffer_views.length() {
        return Err(
          V4GlbError::OutOfBounds(
            "accessor.sparse.indices.bufferView \{idx_bv_i} out of range",
          ),
        )
      }
      if sp.indices.byte_offset < 0 {
        return Err(
          V4GlbError::OutOfBounds(
            "accessor.sparse.indices.byteOffset \{sp.indices.byte_offset} negative",
          ),
        )
      }
      let idx_comp_size = match sp.indices.component_type {
        5121 => 1
        5123 => 2
        5125 => 4
        _ =>
          return Err(
            V4GlbError::BadAttributeFormat(
              "accessor.sparse.indices.componentType \{sp.indices.component_type} must be 5121/5123/5125",
            ),
          )
      }
      if sp.indices.component_size != idx_comp_size {
        return Err(
          V4GlbError::BadAttributeFormat(
            "accessor.sparse.indices component_size mismatch",
          ),
        )
      }
      let idx_bv = buffer_views[idx_bv_i]
      if idx_bv.byte_stride != 0 {
        return Err(
          V4GlbError::BadAccessorAlignment(
            "accessor.sparse.indices bufferView must not declare byteStride",
          ),
        )
      }
      if idx_bv.byte_offset % idx_comp_size != 0 ||
        sp.indices.byte_offset % idx_comp_size != 0 {
        return Err(
          V4GlbError::BadAccessorAlignment(
            "accessor.sparse.indices offset \{idx_bv.byte_offset}+\{sp.indices.byte_offset} not aligned to \{idx_comp_size}",
          ),
        )
      }
      let (idx_bounds_ok, _idx_end) = @v6p.gltf_accessor_bounds_checked(
        sp.indices.byte_offset,
        0,
        sp.count,
        idx_comp_size,
        idx_bv.byte_length,
      )
      if !idx_bounds_ok ||
        !v4_accessor_span_fits(
          idx_bv.byte_length,
          sp.indices.byte_offset,
          sp.count,
          idx_comp_size,
          1,
          0,
        ) {
        return Err(
          V4GlbError::ArithmeticOverflow(
            "accessor.sparse.indices span exceeds bufferView (view_len=\{idx_bv.byte_length}, off=\{sp.indices.byte_offset}, count=\{sp.count})",
          ),
        )
      }
      // Validate sparse.values
      let val_bv_i = sp.values.buffer_view
      if val_bv_i < 0 || val_bv_i >= buffer_views.length() {
        return Err(
          V4GlbError::OutOfBounds(
            "accessor.sparse.values.bufferView \{val_bv_i} out of range",
          ),
        )
      }
      if sp.values.byte_offset < 0 {
        return Err(
          V4GlbError::OutOfBounds(
            "accessor.sparse.values.byteOffset \{sp.values.byte_offset} negative",
          ),
        )
      }
      let val_bv = buffer_views[val_bv_i]
      if val_bv.byte_stride != 0 {
        return Err(
          V4GlbError::BadAccessorAlignment(
            "accessor.sparse.values bufferView must not declare byteStride",
          ),
        )
      }
      if val_bv.byte_offset % comp_size != 0 ||
        sp.values.byte_offset % comp_size != 0 {
        return Err(
          V4GlbError::BadAccessorAlignment(
            "accessor.sparse.values offset \{val_bv.byte_offset}+\{sp.values.byte_offset} not aligned to \{comp_size}",
          ),
        )
      }
      let (val_bounds_ok, _val_end) = @v6p.gltf_accessor_bounds_checked(
        sp.values.byte_offset,
        0,
        sp.count,
        elem_size,
        val_bv.byte_length,
      )
      if !val_bounds_ok ||
        !v4_accessor_span_fits(
          val_bv.byte_length,
          sp.values.byte_offset,
          sp.count,
          comp_size,
          comp_count,
          0,
        ) {
        return Err(
          V4GlbError::ArithmeticOverflow(
            "accessor.sparse.values span exceeds bufferView (view_len=\{val_bv.byte_length}, off=\{sp.values.byte_offset}, count=\{sp.count})",
          ),
        )
      }
      Ok(())
    }
  }
}

///|
fn v6_view_source(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  bv : V4BufferView,
) -> (Bytes, Int, Int) {
  match bv.decoded_bytes {
    Some(decoded) => (decoded, 0, decoded.length())
    None => {
      let bi = bv.buffer_index
      let base = buf_offsets[bi]
      (buf_bytes[bi], base + bv.byte_offset, base + buf_declared_lens[bi])
    }
  }
}

///|
fn read_component_as_float(
  src : Bytes,
  off : Int,
  comp_type : Int,
  normalized : Bool,
  label : String,
  elem_i : Int,
  comp_i : Int,
) -> Result[Float, V4GlbError] {
  match comp_type {
    5126 => {
      let v = read_f32_le(src, off)
      if !float_is_finite(v) {
        return Err(
          V4GlbError::NonFiniteFloat(
            "\{label}: non-finite float at elem \{elem_i}[\{comp_i}]",
          ),
        )
      }
      Ok(v)
    }
    5120 => {
      let b = src[off].to_int() & 0xFF
      let s = if b >= 128 { b - 256 } else { b }
      let d = if normalized {
        let f = s.to_double() / 127.0
        if f < -1.0 {
          -1.0
        } else {
          f
        }
      } else {
        s.to_double()
      }
      Ok(Float::from_double(d))
    }
    5121 => {
      let u = src[off].to_int() & 0xFF
      let d = if normalized { u.to_double() / 255.0 } else { u.to_double() }
      Ok(Float::from_double(d))
    }
    5122 => {
      let s = read_i16_le(src, off)
      let d = if normalized {
        let f = s.to_double() / 32767.0
        if f < -1.0 {
          -1.0
        } else {
          f
        }
      } else {
        s.to_double()
      }
      Ok(Float::from_double(d))
    }
    5123 => {
      let u = read_u16_le(src, off)
      let d = if normalized { u.to_double() / 65535.0 } else { u.to_double() }
      Ok(Float::from_double(d))
    }
    _ =>
      Err(
        V4GlbError::BadAttributeFormat(
          "\{label}: unsupported componentType \{comp_type}",
        ),
      )
  }
}

///|
fn decode_sparse_indices(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  sp : V6SparseAccessor,
  acc_count : Int,
  label : String,
) -> Result[Array[Int], V4GlbError] {
  let idx_bv = buffer_views[sp.indices.buffer_view]
  let (src, base_off, limit_len) = v6_view_source(
    buf_bytes, buf_offsets, buf_declared_lens, idx_bv,
  )
  let elem_size = sp.indices.component_size
  let out : Array[Int] = Array(capacity=sp.count)
  let mut prev = -1
  for i = 0; i < sp.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      sp.indices.byte_offset,
      i,
      elem_size,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(
        V4GlbError::OutOfBounds("\{label}: sparse index \{i} out of bounds"),
      )
    }
    let idx = match sp.indices.component_type {
      5121 => src[off].to_int() & 0xFF
      5123 => read_u16_le(src, off)
      _ => {
        let u = read_u32_le(src, off)
        if u > 0x7FFFFFFFU {
          return Err(
            V4GlbError::OutOfBounds(
              "\{label}: sparse index \{u} exceeds Int32 range",
            ),
          )
        }
        u.reinterpret_as_int()
      }
    }
    if idx < 0 || idx >= acc_count {
      return Err(
        V4GlbError::OutOfBounds(
          "\{label}: sparse index \{idx} out of range [0, \{acc_count})",
        ),
      )
    }
    if idx <= prev {
      return Err(
        V4GlbError::OutOfBounds(
          "\{label}: sparse indices must be strictly increasing (\{idx} <= \{prev})",
        ),
      )
    }
    prev = idx
    out.push(idx)
  }
  Ok(out)
}

///|
fn decode_v6_float_accessor(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  acc : V6Accessor,
  expected_ty : String,
  label : String,
  allow_normalized_int : Bool,
  allow_unnormalized_int : Bool,
  signed_only_int? : Bool = false,
) -> Result[Array[Float], V4GlbError] {
  let base = acc.base
  if base.ty != expected_ty {
    return Err(
      V4GlbError::BadAttributeFormat(
        "\{label}: expected \{expected_ty}, got \{base.ty}",
      ),
    )
  }
  let fmt_ok = if base.component_type == 5126 {
    true
  } else {
    let valid_int_type = if signed_only_int {
      base.component_type == 5120 || base.component_type == 5122
    } else {
      base.component_type == 5120 ||
      base.component_type == 5121 ||
      base.component_type == 5122 ||
      base.component_type == 5123
    }
    valid_int_type &&
    ((base.normalized && allow_normalized_int) ||
    (!base.normalized && allow_unnormalized_int))
  }
  if !fmt_ok {
    return Err(
      V4GlbError::BadAttributeFormat(
        "\{label}: unsupported format \{base.ty}:\{base.component_type} (normalized=\{base.normalized})",
      ),
    )
  }
  match validate_v6_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let comps = base.component_count
  let comp_size = base.component_size
  let elem_size = v4_accessor_elem_size(comp_size, comps)
  let total_floats = base.count * comps
  let out : Array[Float] = Array(capacity=total_floats)

  if base.buffer_view >= 0 {
    let bv = buffer_views[base.buffer_view]
    let (src, base_off, limit_len) = v6_view_source(
      buf_bytes, buf_offsets, buf_declared_lens, bv,
    )
    let stride = if bv.byte_stride == 0 { elem_size } else { bv.byte_stride }
    for i = 0; i < base.count; i = i + 1 {
      let off = v4_accessor_element_offset(
        base_off,
        base.byte_offset,
        i,
        stride,
        limit_len,
        elem_size,
      )
      if off < 0 {
        return Err(
          V4GlbError::OutOfBounds("\{label}: element \{i} out of bounds"),
        )
      }
      for c = 0; c < comps; c = c + 1 {
        match
          read_component_as_float(
            src,
            off + c * comp_size,
            base.component_type,
            base.normalized,
            label,
            i,
            c,
          ) {
          Ok(v) => out.push(v)
          Err(e) => return Err(e)
        }
      }
    }
  } else {
    for _k = 0; _k < total_floats; _k = _k + 1 {
      out.push(0.0)
    }
  }

  match acc.sparse {
    None => ()
    Some(sp) => {
      let sp_indices = match
        decode_sparse_indices(
          buf_bytes, buf_offsets, buf_declared_lens, buffer_views, sp, base.count,
          label,
        ) {
        Ok(ixs) => ixs
        Err(e) => return Err(e)
      }
      let val_bv = buffer_views[sp.values.buffer_view]
      let (vsrc, vbase, vlimit) = v6_view_source(
        buf_bytes, buf_offsets, buf_declared_lens, val_bv,
      )
      for si = 0; si < sp.count; si = si + 1 {
        let off = v4_accessor_element_offset(
          vbase,
          sp.values.byte_offset,
          si,
          elem_size,
          vlimit,
          elem_size,
        )
        if off < 0 {
          return Err(
            V4GlbError::OutOfBounds(
              "\{label}: sparse value \{si} out of bounds",
            ),
          )
        }
        let target_elem = sp_indices[si]
        for c = 0; c < comps; c = c + 1 {
          match
            read_component_as_float(
              vsrc,
              off + c * comp_size,
              base.component_type,
              base.normalized,
              label,
              target_elem,
              c,
            ) {
            Ok(v) => out[target_elem * comps + c] = v
            Err(e) => return Err(e)
          }
        }
      }
    }
  }
  Ok(out)
}

///|
fn decode_v6_index_accessor(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  acc : V6Accessor,
  vertex_count : Int,
) -> Result[Array[Int], V4GlbError] {
  let base = acc.base
  if base.ty != "SCALAR" ||
    (base.component_type != 5121 &&
    base.component_type != 5123 &&
    base.component_type != 5125) {
    return Err(
      V4GlbError::BadAttributeFormat(
        "indices must be SCALAR u8/u16/u32, got \{base.ty}:\{base.component_type}",
      ),
    )
  }
  match validate_v6_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let elem_size = base.component_size
  let out : Array[Int] = Array(capacity=base.count)
  if base.buffer_view >= 0 {
    let bv = buffer_views[base.buffer_view]
    let (src, base_off, limit_len) = v6_view_source(
      buf_bytes, buf_offsets, buf_declared_lens, bv,
    )
    let stride = if bv.byte_stride == 0 { elem_size } else { bv.byte_stride }
    for i = 0; i < base.count; i = i + 1 {
      let off = v4_accessor_element_offset(
        base_off,
        base.byte_offset,
        i,
        stride,
        limit_len,
        elem_size,
      )
      if off < 0 {
        return Err(V4GlbError::OutOfBounds("indices[\{i}] out of bounds"))
      }
      let idx = match base.component_type {
        5121 => src[off].to_int() & 0xFF
        5123 => read_u16_le(src, off)
        _ => {
          let u = read_u32_le(src, off)
          if u > 0x7FFFFFFFU {
            return Err(
              V4GlbError::IndexOutOfRange(
                index=u.reinterpret_as_int(),
                vertex_count~,
              ),
            )
          }
          u.reinterpret_as_int()
        }
      }
      out.push(idx)
    }
  } else {
    for _i = 0; _i < base.count; _i = _i + 1 {
      out.push(0)
    }
  }
  match acc.sparse {
    None => ()
    Some(sp) => {
      let sp_indices = match
        decode_sparse_indices(
          buf_bytes, buf_offsets, buf_declared_lens, buffer_views, sp, base.count,
          "indices",
        ) {
        Ok(ixs) => ixs
        Err(e) => return Err(e)
      }
      let val_bv = buffer_views[sp.values.buffer_view]
      let (vsrc, vbase, vlimit) = v6_view_source(
        buf_bytes, buf_offsets, buf_declared_lens, val_bv,
      )
      for si = 0; si < sp.count; si = si + 1 {
        let off = v4_accessor_element_offset(
          vbase,
          sp.values.byte_offset,
          si,
          elem_size,
          vlimit,
          elem_size,
        )
        if off < 0 {
          return Err(
            V4GlbError::OutOfBounds("indices sparse value \{si} out of bounds"),
          )
        }
        let idx = match base.component_type {
          5121 => vsrc[off].to_int() & 0xFF
          5123 => read_u16_le(vsrc, off)
          _ => {
            let u = read_u32_le(vsrc, off)
            if u > 0x7FFFFFFFU {
              return Err(
                V4GlbError::IndexOutOfRange(
                  index=u.reinterpret_as_int(),
                  vertex_count~,
                ),
              )
            }
            u.reinterpret_as_int()
          }
        }
        out[sp_indices[si]] = idx
      }
    }
  }
  for i = 0; i < out.length(); i = i + 1 {
    let idx = out[i]
    if idx < 0 || idx >= vertex_count {
      return Err(V4GlbError::IndexOutOfRange(index=idx, vertex_count~))
    }
  }
  Ok(out)
}

///|
fn decode_v6_joints_accessor(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  acc : V6Accessor,
) -> Result[Array[Int], V4GlbError] {
  let base = acc.base
  if base.ty != "VEC4" ||
    (base.component_type != 5121 && base.component_type != 5123) {
    return Err(
      V4GlbError::BadAttributeFormat(
        "JOINTS_0 must be VEC4 u8/u16, got \{base.ty}:\{base.component_type}",
      ),
    )
  }
  match validate_v6_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let comp_size = base.component_size
  let elem_size = v4_accessor_elem_size(comp_size, 4)
  let out : Array[Int] = Array(capacity=base.count * 4)
  if base.buffer_view >= 0 {
    let bv = buffer_views[base.buffer_view]
    let (src, base_off, limit_len) = v6_view_source(
      buf_bytes, buf_offsets, buf_declared_lens, bv,
    )
    let stride = if bv.byte_stride == 0 { elem_size } else { bv.byte_stride }
    for i = 0; i < base.count; i = i + 1 {
      let off = v4_accessor_element_offset(
        base_off,
        base.byte_offset,
        i,
        stride,
        limit_len,
        elem_size,
      )
      if off < 0 {
        return Err(V4GlbError::OutOfBounds("JOINTS_0[\{i}] out of bounds"))
      }
      for c = 0; c < 4; c = c + 1 {
        let j = if base.component_type == 5121 {
          src[off + c].to_int() & 0xFF
        } else {
          read_u16_le(src, off + c * 2)
        }
        out.push(j)
      }
    }
  } else {
    for _k = 0; _k < base.count * 4; _k = _k + 1 {
      out.push(0)
    }
  }
  match acc.sparse {
    None => ()
    Some(sp) => {
      let sp_indices = match
        decode_sparse_indices(
          buf_bytes, buf_offsets, buf_declared_lens, buffer_views, sp, base.count,
          "JOINTS_0",
        ) {
        Ok(ixs) => ixs
        Err(e) => return Err(e)
      }
      let val_bv = buffer_views[sp.values.buffer_view]
      let (vsrc, vbase, vlimit) = v6_view_source(
        buf_bytes, buf_offsets, buf_declared_lens, val_bv,
      )
      for si = 0; si < sp.count; si = si + 1 {
        let off = v4_accessor_element_offset(
          vbase,
          sp.values.byte_offset,
          si,
          elem_size,
          vlimit,
          elem_size,
        )
        if off < 0 {
          return Err(
            V4GlbError::OutOfBounds("JOINTS_0 sparse value \{si} out of bounds"),
          )
        }
        let target = sp_indices[si]
        for c = 0; c < 4; c = c + 1 {
          let j = if base.component_type == 5121 {
            vsrc[off + c].to_int() & 0xFF
          } else {
            read_u16_le(vsrc, off + c * 2)
          }
          out[target * 4 + c] = j
        }
      }
    }
  }
  Ok(out)
}

///|
fn decode_v6_weights_accessor(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  acc : V6Accessor,
  weight_tolerance : Double,
) -> Result[Array[Float], V4GlbError] {
  let base = acc.base
  let valid_fmt = base.ty == "VEC4" &&
    (base.component_type == 5126 ||
    base.component_type == 5121 ||
    base.component_type == 5123)
  if !valid_fmt {
    return Err(
      V4GlbError::BadAttributeFormat(
        "WEIGHTS_0 must be VEC4 f32/u8/u16, got \{base.ty}:\{base.component_type}",
      ),
    )
  }
  // Treat u8/u16 weights as normalized (per glTF 2.0 spec and existing v4 behavior)
  let eff_acc : V6Accessor = {
    base: { ..base, normalized: base.component_type != 5126 || base.normalized },
    sparse: acc.sparse,
  }
  let raw = match
    decode_v6_float_accessor(
      buf_bytes,
      buf_offsets,
      buf_declared_lens,
      buffer_views,
      eff_acc,
      "VEC4",
      "WEIGHTS_0",
      true,
      false,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out : Array[Float] = Array(capacity=base.count * 4)
  for i = 0; i < base.count; i = i + 1 {
    let mut sum = 0.0
    for c = 0; c < 4; c = c + 1 {
      let val = raw[i * 4 + c].to_double()
      if val < 0.0 {
        return Err(
          V4GlbError::InvalidSkinWeights(
            "WEIGHTS_0[\{i}][\{c}] is negative (\{val})",
          ),
        )
      }
      sum = sum + val
    }
    let diff = if sum >= 1.0 { sum - 1.0 } else { 1.0 - sum }
    if sum <= 0.0 || !double_is_finite(sum) || diff > weight_tolerance {
      return Err(
        V4GlbError::InvalidSkinWeights(
          "WEIGHTS_0[\{i}] sum \{sum} outside tolerance \{weight_tolerance}",
        ),
      )
    }
    for c = 0; c < 4; c = c + 1 {
      out.push(Float::from_double(raw[i * 4 + c].to_double() / sum))
    }
  }
  Ok(out)
}

///|
fn decode_meshopt_buffer_view_multi(
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  fallback_flags : Array[Bool],
  declared_view_len : Int,
  ext_obj : Map[String, Json],
  allow_multi_buffer : Bool,
) -> Result[Bytes, V4GlbError] {
  let src_buf = match ext_obj.get("buffer").bind(json_as_int) {
    Some(v) => v
    None => -1
  }
  if !allow_multi_buffer {
    if src_buf != 0 {
      return Err(
        V4GlbError::MeshoptDecodeFailed(
          "EXT_meshopt_compression.buffer must reference embedded BIN buffer 0",
        ),
      )
    }
  } else if src_buf < 0 ||
    src_buf >= buf_bytes.length() ||
    fallback_flags[src_buf] {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "EXT_meshopt_compression.buffer \{src_buf} out of range or references fallback buffer",
      ),
    )
  }
  decode_meshopt_buffer_view(
    buf_bytes[src_buf],
    buf_offsets[src_buf],
    buf_declared_lens[src_buf],
    declared_view_len,
    {
      // Delegate to existing audited decoder with buffer remapped to 0 on the resolved backing bytes
      let m : Map[String, Json] = Map([])
      ext_obj.each(fn(k, v) { m[k] = v })
      m["buffer"] = Json::number(0.0)
      m
    },
  )
}

///|
fn parse_finite_float_opt(
  obj : Map[String, Json],
  key : String,
  default_val : Float,
  label : String,
) -> Result[Float, V4GlbError] {
  match obj.get(key) {
    None => Ok(default_val)
    Some(j) =>
      match json_as_double(j) {
        Some(v) => {
          let f = Float::from_double(v)
          if !float_is_finite(f) {
            Err(V4GlbError::NonFiniteFloat("\{label}.\{key} is non-finite"))
          } else {
            Ok(clean_zero_f32(f))
          }
        }
        None =>
          Err(V4GlbError::InvalidJson("\{label}.\{key} must be finite number"))
      }
  }
}

///|
fn parse_vec3_opt(
  obj : Map[String, Json],
  key : String,
  default_val : V4Vec3,
  label : String,
) -> Result[V4Vec3, V4GlbError] {
  match obj.get(key) {
    None => Ok(default_val)
    Some(j) => parse_vec3_json(j, "\{label}.\{key}")
  }
}

///|
fn parse_texture_ref_opt(
  obj : Map[String, Json],
  key : String,
  tex_count : Int,
  label : String,
) -> Result[V6TextureRef?, V4GlbError] {
  match obj.get(key) {
    None => Ok(None)
    Some(j) => {
      let tobj = match json_as_object(j) {
        Some(m) => m
        None =>
          return Err(
            V4GlbError::InvalidJson("\{label}.\{key} must be an object"),
          )
      }
      let tex_idx = match tobj.get("index").bind(json_as_int) {
        Some(v) => v
        None =>
          return Err(
            V4GlbError::InvalidJson("\{label}.\{key}.index missing or invalid"),
          )
      }
      if tex_idx < 0 || tex_idx >= tex_count {
        return Err(
          V4GlbError::OutOfBounds(
            "\{label}.\{key}.index \{tex_idx} out of range [0, \{tex_count})",
          ),
        )
      }
      let base_tc = match tobj.get("texCoord") {
        None => 0
        Some(tcj) =>
          match json_as_int(tcj) {
            Some(v) =>
              if v < 0 {
                return Err(
                  V4GlbError::OutOfBounds(
                    "\{label}.\{key}.texCoord \{v} must be non-negative",
                  ),
                )
              } else {
                v
              }
            None =>
              return Err(
                V4GlbError::InvalidJson("\{label}.\{key}.texCoord invalid"),
              )
          }
      }
      let mut effective_tc = base_tc
      let transform : V6TextureTransform? = match
        tobj.get("extensions").bind(json_as_object) {
        Some(exts) =>
          match exts.get("KHR_texture_transform") {
            None => None
            Some(ttj) => {
              let tt = match json_as_object(ttj) {
                Some(m) => m
                None =>
                  return Err(
                    V4GlbError::InvalidJson(
                      "\{label}.\{key}.KHR_texture_transform must be object",
                    ),
                  )
              }
              let (off_u, off_v) = match tt.get("offset") {
                None => ((0.0 : Float), (0.0 : Float))
                Some(oj) =>
                  match json_as_array(oj) {
                    Some(arr) => {
                      if arr.length() != 2 {
                        return Err(
                          V4GlbError::InvalidJson(
                            "\{label}.\{key}.KHR_texture_transform.offset must have 2 elements",
                          ),
                        )
                      }
                      let u = match json_as_double(arr[0]) {
                        Some(d) => clean_zero_f32(Float::from_double(d))
                        None =>
                          return Err(
                            V4GlbError::NonFiniteFloat(
                              "\{label}.\{key}.KHR_texture_transform.offset[0] non-finite",
                            ),
                          )
                      }
                      let v = match json_as_double(arr[1]) {
                        Some(d) => clean_zero_f32(Float::from_double(d))
                        None =>
                          return Err(
                            V4GlbError::NonFiniteFloat(
                              "\{label}.\{key}.KHR_texture_transform.offset[1] non-finite",
                            ),
                          )
                      }
                      (u, v)
                    }
                    None =>
                      return Err(
                        V4GlbError::InvalidJson(
                          "\{label}.\{key}.KHR_texture_transform.offset must be array",
                        ),
                      )
                  }
              }
              let (sc_u, sc_v) = match tt.get("scale") {
                None => ((1.0 : Float), (1.0 : Float))
                Some(sj) =>
                  match json_as_array(sj) {
                    Some(arr) => {
                      if arr.length() != 2 {
                        return Err(
                          V4GlbError::InvalidJson(
                            "\{label}.\{key}.KHR_texture_transform.scale must have 2 elements",
                          ),
                        )
                      }
                      let u = match json_as_double(arr[0]) {
                        Some(d) => clean_zero_f32(Float::from_double(d))
                        None =>
                          return Err(
                            V4GlbError::NonFiniteFloat(
                              "\{label}.\{key}.KHR_texture_transform.scale[0] non-finite",
                            ),
                          )
                      }
                      let v = match json_as_double(arr[1]) {
                        Some(d) => clean_zero_f32(Float::from_double(d))
                        None =>
                          return Err(
                            V4GlbError::NonFiniteFloat(
                              "\{label}.\{key}.KHR_texture_transform.scale[1] non-finite",
                            ),
                          )
                      }
                      (u, v)
                    }
                    None =>
                      return Err(
                        V4GlbError::InvalidJson(
                          "\{label}.\{key}.KHR_texture_transform.scale must be array",
                        ),
                      )
                  }
              }
              let rot = match
                parse_finite_float_opt(
                  tt,
                  "rotation",
                  0.0,
                  "\{label}.\{key}.KHR_texture_transform",
                ) {
                Ok(r) => r
                Err(e) => return Err(e)
              }
              let tc_override : Int? = match tt.get("texCoord") {
                None => None
                Some(tcj) =>
                  match json_as_int(tcj) {
                    Some(v) =>
                      if v < 0 {
                        return Err(
                          V4GlbError::OutOfBounds(
                            "\{label}.\{key}.KHR_texture_transform.texCoord \{v} negative",
                          ),
                        )
                      } else {
                        effective_tc = v
                        Some(v)
                      }
                    None =>
                      return Err(
                        V4GlbError::InvalidJson(
                          "\{label}.\{key}.KHR_texture_transform.texCoord invalid",
                        ),
                      )
                  }
              }
              Some({
                offset_u: off_u,
                offset_v: off_v,
                rotation: rot,
                scale_u: sc_u,
                scale_v: sc_v,
                tex_coord_override: tc_override,
              })
            }
          }
        None => None
      }
      Ok(
        Some({
          texture_index: tex_idx,
          tex_coord: effective_tc,
          base_tex_coord: base_tc,
          transform,
        }),
      )
    }
  }
}

///|
fn parse_v6_samplers(
  root : Map[String, Json],
) -> Result[Array[V6Sampler], V4GlbError] {
  let out : Array[V6Sampler] = []
  match root.get("samplers") {
    None => Ok(out)
    Some(sj) => {
      let arr = match json_as_array(sj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("samplers must be array"))
      }
      for i = 0; i < arr.length(); i = i + 1 {
        let obj = match json_as_object(arr[i]) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidJson("samplers[\{i}] must be object"),
            )
        }
        let mag_filter = match obj.get("magFilter") {
          None => -1
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v == 9728 || v == 9729 {
                  v
                } else {
                  return Err(
                    V4GlbError::InvalidJson(
                      "samplers[\{i}].magFilter \{v} invalid",
                    ),
                  )
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("samplers[\{i}].magFilter invalid"),
                )
            }
        }
        let min_filter = match obj.get("minFilter") {
          None => -1
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v == 9728 ||
                  v == 9729 ||
                  v == 9984 ||
                  v == 9985 ||
                  v == 9986 ||
                  v == 9987 {
                  v
                } else {
                  return Err(
                    V4GlbError::InvalidJson(
                      "samplers[\{i}].minFilter \{v} invalid",
                    ),
                  )
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("samplers[\{i}].minFilter invalid"),
                )
            }
        }
        let wrap_s = match obj.get("wrapS") {
          None => 10497
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v == 33071 || v == 33648 || v == 10497 {
                  v
                } else {
                  return Err(
                    V4GlbError::InvalidJson("samplers[\{i}].wrapS \{v} invalid"),
                  )
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("samplers[\{i}].wrapS invalid"),
                )
            }
        }
        let wrap_t = match obj.get("wrapT") {
          None => 10497
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v == 33071 || v == 33648 || v == 10497 {
                  v
                } else {
                  return Err(
                    V4GlbError::InvalidJson("samplers[\{i}].wrapT \{v} invalid"),
                  )
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("samplers[\{i}].wrapT invalid"),
                )
            }
        }
        out.push({ mag_filter, min_filter, wrap_s, wrap_t })
      }
      Ok(out)
    }
  }
}

///|
fn parse_v6_images(
  root : Map[String, Json],
  buffer_views : Array[V4BufferView],
  decoded_buffer_views : Array[V6DecodedBufferView],
) -> Result[Array[V6Image], V4GlbError] {
  let out : Array[V6Image] = []
  match root.get("images") {
    None => Ok(out)
    Some(ij) => {
      let arr = match json_as_array(ij) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("images must be array"))
      }
      for i = 0; i < arr.length(); i = i + 1 {
        let obj = match json_as_object(arr[i]) {
          Some(m) => m
          None =>
            return Err(V4GlbError::InvalidJson("images[\{i}] must be object"))
        }
        let name = match obj.get("name").bind(json_as_string) {
          Some(s) => s
          None => "image_\{i}"
        }
        let mut mime_type = match obj.get("mimeType").bind(json_as_string) {
          Some(s) => s
          None => ""
        }
        let uri = match obj.get("uri").bind(json_as_string) {
          Some(s) => s
          None => ""
        }
        let bv_idx = match obj.get("bufferView") {
          None => -1
          Some(j) =>
            match json_as_int(j) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::InvalidJson("images[\{i}].bufferView invalid"),
                )
            }
        }
        let mut byte_length = 0
        let mut data = Bytes::from_array([])
        if bv_idx >= 0 {
          if bv_idx >= buffer_views.length() {
            return Err(
              V4GlbError::OutOfBounds(
                "images[\{i}].bufferView \{bv_idx} out of range",
              ),
            )
          }
          data = decoded_buffer_views[bv_idx].data
          byte_length = data.length()
        } else if uri.length() >= 5 &&
          uri[0] == 'd' &&
          uri[1] == 'a' &&
          uri[2] == 't' &&
          uri[3] == 'a' &&
          uri[4] == ':' {
          match decode_data_uri(uri) {
            Ok((data_mime, data_bytes)) => {
              if mime_type.is_empty() {
                mime_type = data_mime
              }
              data = data_bytes
              byte_length = data_bytes.length()
            }
            Err(e) => return Err(e)
          }
        }
        out.push({
          index: i,
          name,
          mime_type,
          uri,
          buffer_view: bv_idx,
          byte_length,
          data,
        })
      }
      Ok(out)
    }
  }
}

///|
fn parse_v6_textures(
  root : Map[String, Json],
  image_count : Int,
  sampler_count : Int,
) -> Result[Array[V6Texture], V4GlbError] {
  let out : Array[V6Texture] = []
  match root.get("textures") {
    None => Ok(out)
    Some(tj) => {
      let arr = match json_as_array(tj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("textures must be array"))
      }
      for i = 0; i < arr.length(); i = i + 1 {
        let obj = match json_as_object(arr[i]) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidJson("textures[\{i}] must be object"),
            )
        }
        let name = match obj.get("name").bind(json_as_string) {
          Some(s) => s
          None => "texture_\{i}"
        }
        let sampler = match obj.get("sampler") {
          None => -1
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v < 0 || v >= sampler_count {
                  return Err(
                    V4GlbError::OutOfBounds(
                      "textures[\{i}].sampler \{v} out of range",
                    ),
                  )
                } else {
                  v
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("textures[\{i}].sampler invalid"),
                )
            }
        }
        let base_source = match obj.get("source") {
          None => -1
          Some(j) =>
            match json_as_int(j) {
              Some(v) =>
                if v < 0 || v >= image_count {
                  return Err(
                    V4GlbError::OutOfBounds(
                      "textures[\{i}].source \{v} out of range",
                    ),
                  )
                } else {
                  v
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson("textures[\{i}].source invalid"),
                )
            }
        }
        let mut webp_source = -1
        let mut avif_source = -1
        let mut basisu_source = -1
        match obj.get("extensions").bind(json_as_object) {
          Some(exts) => {
            match exts.get("EXT_texture_webp") {
              None => ()
              Some(ej) =>
                match json_as_object(ej).bind(fn(m) { m.get("source") }).bind(json_as_int) {
                  Some(v) =>
                    if v < 0 || v >= image_count {
                      return Err(
                        V4GlbError::OutOfBounds(
                          "textures[\{i}].EXT_texture_webp.source \{v} out of range",
                        ),
                      )
                    } else {
                      webp_source = v
                    }
                  None =>
                    return Err(
                      V4GlbError::InvalidJson(
                        "textures[\{i}].EXT_texture_webp missing valid source",
                      ),
                    )
                }
            }
            match exts.get("EXT_texture_avif") {
              None => ()
              Some(ej) =>
                match json_as_object(ej).bind(fn(m) { m.get("source") }).bind(json_as_int) {
                  Some(v) =>
                    if v < 0 || v >= image_count {
                      return Err(
                        V4GlbError::OutOfBounds(
                          "textures[\{i}].EXT_texture_avif.source \{v} out of range",
                        ),
                      )
                    } else {
                      avif_source = v
                    }
                  None =>
                    return Err(
                      V4GlbError::InvalidJson(
                        "textures[\{i}].EXT_texture_avif missing valid source",
                      ),
                    )
                }
            }
            match exts.get("KHR_texture_basisu") {
              None => ()
              Some(ej) =>
                match json_as_object(ej).bind(fn(m) { m.get("source") }).bind(json_as_int) {
                  Some(v) =>
                    if v < 0 || v >= image_count {
                      return Err(
                        V4GlbError::OutOfBounds(
                          "textures[\{i}].KHR_texture_basisu.source \{v} out of range",
                        ),
                      )
                    } else {
                      basisu_source = v
                    }
                  None =>
                    return Err(
                      V4GlbError::InvalidJson(
                        "textures[\{i}].KHR_texture_basisu missing valid source",
                      ),
                    )
                }
            }
          }
          None => ()
        }
        let (resolved_source, resolved_source_kind) = if basisu_source >= 0 {
          (basisu_source, V6TextureSourceKind::Basisu)
        } else if avif_source >= 0 {
          (avif_source, V6TextureSourceKind::Avif)
        } else if webp_source >= 0 {
          (webp_source, V6TextureSourceKind::Webp)
        } else if base_source >= 0 {
          (base_source, V6TextureSourceKind::Base)
        } else {
          return Err(
            V4GlbError::OutOfBounds(
              "textures[\{i}] has neither base source nor admitted extension image source",
            ),
          )
        }
        out.push({
          index: i,
          name,
          sampler,
          base_source,
          webp_source,
          avif_source,
          basisu_source,
          resolved_source,
          resolved_source_kind,
        })
      }
      Ok(out)
    }
  }
}

///|
fn parse_v6_materials(
  root : Map[String, Json],
  tex_count : Int,
) -> Result[Array[V6Material], V4GlbError] {
  let out : Array[V6Material] = []
  match root.get("materials") {
    None => Ok(out)
    Some(mj) => {
      let arr = match json_as_array(mj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("materials must be array"))
      }
      for i = 0; i < arr.length(); i = i + 1 {
        let label = "materials[\{i}]"
        let obj = match json_as_object(arr[i]) {
          Some(m) => m
          None => return Err(V4GlbError::InvalidJson("\{label} must be object"))
        }
        let name = match obj.get("name").bind(json_as_string) {
          Some(s) => s
          None => "material_\{i}"
        }
        let pbr = match obj.get("pbrMetallicRoughness") {
          None => Map([])
          Some(pj) =>
            match json_as_object(pj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.pbrMetallicRoughness must be object",
                  ),
                )
            }
        }
        let (bc_r, bc_g, bc_b, bc_a) = match pbr.get("baseColorFactor") {
          None => ((1.0 : Float), (1.0 : Float), (1.0 : Float), (1.0 : Float))
          Some(bj) =>
            match json_as_array(bj) {
              Some(ba) => {
                if ba.length() != 4 {
                  return Err(
                    V4GlbError::InvalidJson(
                      "\{label}.baseColorFactor must have 4 elements",
                    ),
                  )
                }
                let r = match json_as_double(ba[0]) {
                  Some(d) => clean_zero_f32(Float::from_double(d))
                  None =>
                    return Err(
                      V4GlbError::NonFiniteFloat(
                        "\{label}.baseColorFactor[0] non-finite",
                      ),
                    )
                }
                let g = match json_as_double(ba[1]) {
                  Some(d) => clean_zero_f32(Float::from_double(d))
                  None =>
                    return Err(
                      V4GlbError::NonFiniteFloat(
                        "\{label}.baseColorFactor[1] non-finite",
                      ),
                    )
                }
                let b = match json_as_double(ba[2]) {
                  Some(d) => clean_zero_f32(Float::from_double(d))
                  None =>
                    return Err(
                      V4GlbError::NonFiniteFloat(
                        "\{label}.baseColorFactor[2] non-finite",
                      ),
                    )
                }
                let a = match json_as_double(ba[3]) {
                  Some(d) => clean_zero_f32(Float::from_double(d))
                  None =>
                    return Err(
                      V4GlbError::NonFiniteFloat(
                        "\{label}.baseColorFactor[3] non-finite",
                      ),
                    )
                }
                (r, g, b, a)
              }
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.baseColorFactor must be array",
                  ),
                )
            }
        }
        let metallic_factor = match
          parse_finite_float_opt(pbr, "metallicFactor", 1.0, label) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let roughness_factor = match
          parse_finite_float_opt(pbr, "roughnessFactor", 1.0, label) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let base_color_texture = match
          parse_texture_ref_opt(pbr, "baseColorTexture", tex_count, label) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let metallic_roughness_texture = match
          parse_texture_ref_opt(
            pbr,
            "metallicRoughnessTexture",
            tex_count,
            label,
          ) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let normal_texture = match
          parse_texture_ref_opt(obj, "normalTexture", tex_count, label) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let normal_scale = match obj.get("normalTexture").bind(json_as_object) {
          Some(nt) =>
            match
              parse_finite_float_opt(nt, "scale", 1.0, "\{label}.normalTexture") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
          None => (1.0 : Float)
        }
        let occlusion_texture = match
          parse_texture_ref_opt(obj, "occlusionTexture", tex_count, label) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let occlusion_strength = match
          obj.get("occlusionTexture").bind(json_as_object) {
          Some(ot) =>
            match
              parse_finite_float_opt(
                ot,
                "strength",
                1.0,
                "\{label}.occlusionTexture",
              ) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
          None => (1.0 : Float)
        }
        let emissive_factor = match
          parse_vec3_opt(
            obj,
            "emissiveFactor",
            { x: 0.0, y: 0.0, z: 0.0 },
            label,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let emissive_texture = match
          parse_texture_ref_opt(obj, "emissiveTexture", tex_count, label) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let alpha_mode : V6AlphaMode = match obj.get("alphaMode") {
          None | Some(String("OPAQUE")) => V6AlphaMode::Opaque
          Some(String("MASK")) => V6AlphaMode::Mask
          Some(String("BLEND")) => V6AlphaMode::Blend
          _ =>
            return Err(
              V4GlbError::InvalidJson(
                "\{label}.alphaMode must be OPAQUE, MASK, or BLEND",
              ),
            )
        }
        let alpha_cutoff = match
          parse_finite_float_opt(obj, "alphaCutoff", 0.5, label) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let double_sided = match obj.get("doubleSided") {
          None => false
          Some(j) =>
            match json_as_bool(j) {
              Some(b) => b
              None =>
                return Err(
                  V4GlbError::InvalidJson("\{label}.doubleSided must be bool"),
                )
            }
        }

        let exts = match obj.get("extensions") {
          None => Map([])
          Some(ej) =>
            match json_as_object(ej) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson("\{label}.extensions must be object"),
                )
            }
        }
        let unlit = match exts.get("KHR_materials_unlit") {
          None => false
          Some(uj) =>
            match json_as_object(uj) {
              Some(_) => true
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_unlit must be object",
                  ),
                )
            }
        }
        let emissive_strength = match
          exts.get("KHR_materials_emissive_strength") {
          None => (1.0 : Float)
          Some(esj) =>
            match json_as_object(esj) {
              Some(eso) => {
                let s = match
                  parse_finite_float_opt(
                    eso,
                    "emissiveStrength",
                    1.0,
                    "\{label}.KHR_materials_emissive_strength",
                  ) {
                  Ok(v) => v
                  Err(e) => return Err(e)
                }
                if s < 0.0 {
                  return Err(
                    V4GlbError::InvalidJson(
                      "\{label}.emissiveStrength must be non-negative",
                    ),
                  )
                }
                s
              }
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_emissive_strength must be object",
                  ),
                )
            }
        }
        let ior = match exts.get("KHR_materials_ior") {
          None => (1.5 : Float)
          Some(ij) =>
            match json_as_object(ij) {
              Some(io) => {
                let v = match
                  parse_finite_float_opt(
                    io,
                    "ior",
                    1.5,
                    "\{label}.KHR_materials_ior",
                  ) {
                  Ok(val) => val
                  Err(e) => return Err(e)
                }
                if v < 0.0 {
                  return Err(
                    V4GlbError::InvalidJson("\{label}.ior must be non-negative"),
                  )
                }
                v
              }
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_ior must be object",
                  ),
                )
            }
        }
        let clearcoat : V6ClearcoatMaterial? = match
          exts.get("KHR_materials_clearcoat") {
          None => None
          Some(cj) => {
            let co = match json_as_object(cj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_clearcoat must be object",
                  ),
                )
            }
            let clabel = "\{label}.KHR_materials_clearcoat"
            let factor = match
              parse_finite_float_opt(co, "clearcoatFactor", 0.0, clabel) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let texture = match
              parse_texture_ref_opt(co, "clearcoatTexture", tex_count, clabel) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let roughness_factor = match
              parse_finite_float_opt(
                co,
                "clearcoatRoughnessFactor",
                0.0,
                clabel,
              ) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let roughness_texture = match
              parse_texture_ref_opt(
                co,
                "clearcoatRoughnessTexture",
                tex_count,
                clabel,
              ) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let normal_texture = match
              parse_texture_ref_opt(
                co,
                "clearcoatNormalTexture",
                tex_count,
                clabel,
              ) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let normal_scale = match
              co.get("clearcoatNormalTexture").bind(json_as_object) {
              Some(cnt) =>
                match
                  parse_finite_float_opt(
                    cnt,
                    "scale",
                    1.0,
                    "\{clabel}.clearcoatNormalTexture",
                  ) {
                  Ok(v) => v
                  Err(e) => return Err(e)
                }
              None => (1.0 : Float)
            }
            Some({
              factor,
              texture,
              roughness_factor,
              roughness_texture,
              normal_texture,
              normal_scale,
            })
          }
        }
        let sheen : V6SheenMaterial? = match exts.get("KHR_materials_sheen") {
          None => None
          Some(sj) => {
            let so = match json_as_object(sj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_sheen must be object",
                  ),
                )
            }
            let slabel = "\{label}.KHR_materials_sheen"
            let color_factor = match
              parse_vec3_opt(
                so,
                "sheenColorFactor",
                { x: 0.0, y: 0.0, z: 0.0 },
                slabel,
              ) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let color_texture = match
              parse_texture_ref_opt(so, "sheenColorTexture", tex_count, slabel) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let roughness_factor = match
              parse_finite_float_opt(so, "sheenRoughnessFactor", 0.0, slabel) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let roughness_texture = match
              parse_texture_ref_opt(
                so,
                "sheenRoughnessTexture",
                tex_count,
                slabel,
              ) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            Some({
              color_factor,
              color_texture,
              roughness_factor,
              roughness_texture,
            })
          }
        }
        let specular : V6SpecularMaterial? = match
          exts.get("KHR_materials_specular") {
          None => None
          Some(spj) => {
            let spo = match json_as_object(spj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_specular must be object",
                  ),
                )
            }
            let splabel = "\{label}.KHR_materials_specular"
            let factor = match
              parse_finite_float_opt(spo, "specularFactor", 1.0, splabel) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let texture = match
              parse_texture_ref_opt(spo, "specularTexture", tex_count, splabel) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let color_factor = match
              parse_vec3_opt(
                spo,
                "specularColorFactor",
                { x: 1.0, y: 1.0, z: 1.0 },
                splabel,
              ) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let color_texture = match
              parse_texture_ref_opt(
                spo,
                "specularColorTexture",
                tex_count,
                splabel,
              ) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            Some({ factor, texture, color_factor, color_texture })
          }
        }
        let transmission : V6TransmissionMaterial? = match
          exts.get("KHR_materials_transmission") {
          None => None
          Some(tj) => {
            let to = match json_as_object(tj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_transmission must be object",
                  ),
                )
            }
            let tlabel = "\{label}.KHR_materials_transmission"
            let factor = match
              parse_finite_float_opt(to, "transmissionFactor", 0.0, tlabel) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let texture = match
              parse_texture_ref_opt(
                to,
                "transmissionTexture",
                tex_count,
                tlabel,
              ) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            Some({ factor, texture })
          }
        }
        let volume : V6VolumeMaterial? = match
          exts.get("KHR_materials_volume") {
          None => None
          Some(vj) => {
            let vo = match json_as_object(vj) {
              Some(m) => m
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "\{label}.KHR_materials_volume must be object",
                  ),
                )
            }
            let vlabel = "\{label}.KHR_materials_volume"
            let thickness_factor = match
              parse_finite_float_opt(vo, "thicknessFactor", 0.0, vlabel) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let thickness_texture = match
              parse_texture_ref_opt(vo, "thicknessTexture", tex_count, vlabel) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            let attenuation_distance = match
              parse_finite_float_opt(
                vo,
                "attenuationDistance",
                V6_DEFAULT_ATTENUATION_DISTANCE,
                vlabel,
              ) {
              Ok(v) =>
                if v <= 0.0 {
                  return Err(
                    V4GlbError::InvalidJson(
                      "\{vlabel}.attenuationDistance must be positive",
                    ),
                  )
                } else {
                  v
                }
              Err(e) => return Err(e)
            }
            let attenuation_color = match
              parse_vec3_opt(
                vo,
                "attenuationColor",
                { x: 1.0, y: 1.0, z: 1.0 },
                vlabel,
              ) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            Some({
              thickness_factor,
              thickness_texture,
              attenuation_distance,
              attenuation_color,
            })
          }
        }
        out.push({
          index: i,
          name,
          base_color_r: bc_r,
          base_color_g: bc_g,
          base_color_b: bc_b,
          base_color_a: bc_a,
          metallic_factor,
          roughness_factor,
          base_color_texture,
          metallic_roughness_texture,
          normal_texture,
          normal_scale,
          occlusion_texture,
          occlusion_strength,
          emissive_factor,
          emissive_texture,
          emissive_strength,
          alpha_mode,
          alpha_cutoff,
          double_sided,
          unlit,
          ior,
          clearcoat,
          sheen,
          specular,
          transmission,
          volume,
        })
      }
      Ok(out)
    }
  }
}

///|
fn parse_v6_lights(
  root : Map[String, Json],
) -> Result[Array[V6PunctualLight], V4GlbError] {
  let out : Array[V6PunctualLight] = []
  let lobj = match root.get("extensions").bind(json_as_object) {
    Some(exts) =>
      match exts.get("KHR_lights_punctual") {
        None => return Ok(out)
        Some(lj) =>
          match json_as_object(lj) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidJson("KHR_lights_punctual must be object"),
              )
          }
      }
    None => return Ok(out)
  }
  let arr = match lobj.get("lights") {
    None => return Ok(out)
    Some(aj) =>
      match json_as_array(aj) {
        Some(a) => a
        None =>
          return Err(
            V4GlbError::InvalidJson(
              "KHR_lights_punctual.lights must be array",
            ),
          )
      }
  }
  for i = 0; i < arr.length(); i = i + 1 {
    let label = "KHR_lights_punctual.lights[\{i}]"
    let obj = match json_as_object(arr[i]) {
      Some(m) => m
      None => return Err(V4GlbError::InvalidJson("\{label} must be object"))
    }
    let name = match obj.get("name").bind(json_as_string) {
      Some(s) => s
      None => "light_\{i}"
    }
    let light_type : V6PunctualLightType = match
      obj.get("type").bind(json_as_string) {
      Some("directional") => V6PunctualLightType::Directional
      Some("point") => V6PunctualLightType::Point
      Some("spot") => V6PunctualLightType::Spot
      _ =>
        return Err(
          V4GlbError::InvalidJson(
            "\{label}.type must be directional, point, or spot",
          ),
        )
    }
    let color = match
      parse_vec3_opt(obj, "color", { x: 1.0, y: 1.0, z: 1.0 }, label) {
      Ok(c) =>
        if c.x < 0.0 || c.y < 0.0 || c.z < 0.0 {
          return Err(
            V4GlbError::InvalidJson("\{label}.color components must be >= 0"),
          )
        } else {
          c
        }
      Err(e) => return Err(e)
    }
    let intensity = match parse_finite_float_opt(obj, "intensity", 1.0, label) {
      Ok(v) =>
        if v < 0.0 {
          return Err(
            V4GlbError::InvalidJson("\{label}.intensity must be >= 0"),
          )
        } else {
          v
        }
      Err(e) => return Err(e)
    }
    let range : Float? = match obj.get("range") {
      None => None
      Some(rj) =>
        match json_as_double(rj) {
          Some(d) =>
            if d <= 0.0 {
              return Err(
                V4GlbError::InvalidJson("\{label}.range must be positive"),
              )
            } else {
              Some(clean_zero_f32(Float::from_double(d)))
            }
          None =>
            return Err(
              V4GlbError::NonFiniteFloat("\{label}.range must be finite"),
            )
        }
    }
    let mut inner_cone : Float = 0.0
    let mut outer_cone : Float = Float::from_double(V6_PI_OVER_4)
    if light_type == V6PunctualLightType::Spot {
      match obj.get("spot") {
        None => ()
        Some(sj) => {
          let sobj = match json_as_object(sj) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidJson("\{label}.spot must be object"),
              )
          }
          inner_cone = match
            parse_finite_float_opt(sobj, "innerConeAngle", 0.0, "\{label}.spot") {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          outer_cone = match
            parse_finite_float_opt(
              sobj,
              "outerConeAngle",
              Float::from_double(V6_PI_OVER_4),
              "\{label}.spot",
            ) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
        }
      }
      let inner_d = inner_cone.to_double()
      let outer_d = outer_cone.to_double()
      if inner_d < 0.0 ||
        outer_d <= 0.0 ||
        outer_d > V6_PI_OVER_2 + 0.0001 ||
        inner_d >= outer_d {
        return Err(
          V4GlbError::InvalidJson(
            "\{label}.spot cone angles invalid (0 <= inner < outer <= pi/2)",
          ),
        )
      }
    }
    out.push({
      index: i,
      name,
      light_type,
      color,
      intensity,
      range,
      spot_inner_cone_angle: inner_cone,
      spot_outer_cone_angle: outer_cone,
    })
  }
  Ok(out)
}

///|
fn parse_node_gpu_instancing(
  nobj : Map[String, Json],
  node_idx : Int,
  buf_bytes : Array[Bytes],
  buf_offsets : Array[Int],
  buf_declared_lens : Array[Int],
  buffer_views : Array[V4BufferView],
  accessors : Array[V6Accessor],
  quat_tolerance : Double,
) -> Result[V6GpuInstancing?, V4GlbError] {
  let ext_obj = match nobj.get("extensions").bind(json_as_object) {
    Some(exts) =>
      match exts.get("EXT_mesh_gpu_instancing") {
        None => return Ok(None)
        Some(ej) =>
          match json_as_object(ej) {
            Some(m) => m
            None =>
              return Err(
                V4GlbError::InvalidJson(
                  "nodes[\{node_idx}].EXT_mesh_gpu_instancing must be object",
                ),
              )
          }
      }
    None => return Ok(None)
  }
  let attrs = match ext_obj.get("attributes").bind(json_as_object) {
    Some(m) => m
    None =>
      return Err(
        V4GlbError::InvalidJson(
          "nodes[\{node_idx}].EXT_mesh_gpu_instancing missing attributes",
        ),
      )
  }
  if attrs.is_empty() {
    return Err(
      V4GlbError::InvalidJson(
        "nodes[\{node_idx}].EXT_mesh_gpu_instancing.attributes must not be empty",
      ),
    )
  }
  let mut instance_count = -1
  let mut err_opt : V4GlbError? = None
  attrs.each(fn(attr_name, jv) {
    if err_opt is Some(_) {
      return
    }
    match json_as_int(jv) {
      Some(ai) =>
        if ai < 0 || ai >= accessors.length() {
          err_opt = Some(
            V4GlbError::OutOfBounds(
              "nodes[\{node_idx}].EXT_mesh_gpu_instancing.\{attr_name} accessor \{ai} out of range",
            ),
          )
        } else {
          let cnt = accessors[ai].base.count
          if instance_count < 0 {
            instance_count = cnt
          } else if cnt != instance_count {
            err_opt = Some(
              V4GlbError::BadAttributeFormat(
                "nodes[\{node_idx}].EXT_mesh_gpu_instancing.\{attr_name} count \{cnt} != \{instance_count}",
              ),
            )
          }
        }
      None =>
        err_opt = Some(
          V4GlbError::BadAttributeFormat(
            "nodes[\{node_idx}].EXT_mesh_gpu_instancing.\{attr_name} invalid accessor index",
          ),
        )
    }
  })
  match err_opt {
    Some(e) => return Err(e)
    None => ()
  }
  if instance_count <= 0 {
    return Err(
      V4GlbError::OutOfBounds(
        "nodes[\{node_idx}].EXT_mesh_gpu_instancing instance_count must be positive",
      ),
    )
  }
  let has_translation = attrs.contains("TRANSLATION")
  let has_rotation = attrs.contains("ROTATION")
  let has_scale = attrs.contains("SCALE")

  let translations : Array[Float] = match
    attrs.get("TRANSLATION").bind(json_as_int) {
    Some(ai) =>
      match
        decode_v6_float_accessor(
          buf_bytes,
          buf_offsets,
          buf_declared_lens,
          buffer_views,
          accessors[ai],
          "VEC3",
          "EXT_mesh_gpu_instancing.TRANSLATION",
          false,
          false,
        ) {
        Ok(vs) => vs
        Err(e) => return Err(e)
      }
    None => []
  }
  let rotations : Array[Float] = match attrs.get("ROTATION").bind(json_as_int) {
    Some(ai) =>
      match
        decode_v6_float_accessor(
          buf_bytes,
          buf_offsets,
          buf_declared_lens,
          buffer_views,
          accessors[ai],
          "VEC4",
          "EXT_mesh_gpu_instancing.ROTATION",
          true,
          false,
          signed_only_int=true,
        ) {
        Ok(vs) => vs
        Err(e) => return Err(e)
      }
    None => []
  }
  let scales : Array[Float] = match attrs.get("SCALE").bind(json_as_int) {
    Some(ai) =>
      match
        decode_v6_float_accessor(
          buf_bytes,
          buf_offsets,
          buf_declared_lens,
          buffer_views,
          accessors[ai],
          "VEC3",
          "EXT_mesh_gpu_instancing.SCALE",
          false,
          false,
        ) {
        Ok(vs) => vs
        Err(e) => return Err(e)
      }
    None => []
  }

  let transforms : Array[V4NodeTrs] = Array(capacity=instance_count)
  for k = 0; k < instance_count; k = k + 1 {
    let t : V4Vec3 = if has_translation {
      {
        x: clean_zero_f32(translations[k * 3]),
        y: clean_zero_f32(translations[k * 3 + 1]),
        z: clean_zero_f32(translations[k * 3 + 2]),
      }
    } else {
      { x: 0.0, y: 0.0, z: 0.0 }
    }
    let r : V4Quat = if has_rotation {
      match
        normalize_quat(
          rotations[k * 4].to_double(),
          rotations[k * 4 + 1].to_double(),
          rotations[k * 4 + 2].to_double(),
          rotations[k * 4 + 3].to_double(),
          quat_tolerance,
          "nodes[\{node_idx}].EXT_mesh_gpu_instancing.ROTATION[\{k}]",
        ) {
        Ok(q) => canonicalize_quat_sign(q)
        Err(e) => return Err(e)
      }
    } else {
      { x: 0.0, y: 0.0, z: 0.0, w: 1.0 }
    }
    let s : V4Vec3 = if has_scale {
      {
        x: clean_zero_f32(scales[k * 3]),
        y: clean_zero_f32(scales[k * 3 + 1]),
        z: clean_zero_f32(scales[k * 3 + 2]),
      }
    } else {
      { x: 1.0, y: 1.0, z: 1.0 }
    }
    transforms.push({ translation: t, rotation: r, scale: s })
  }
  Ok(
    Some({
      instance_count,
      transforms,
      has_translation,
      has_rotation,
      has_scale,
    }),
  )
}

///|
fn digest_push_u32(buf : Array[Byte], v : UInt) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn digest_push_i32(buf : Array[Byte], v : Int) -> Unit {
  digest_push_u32(buf, v.reinterpret_as_uint())
}

///|
fn digest_push_i64(buf : Array[Byte], v : Int64) -> Unit {
  let u = v.reinterpret_as_uint64()
  for shift = 0; shift < 64; shift = shift + 8 {
    buf.push(((u >> shift) & 0xFFUL).to_byte())
  }
}

///|
fn digest_push_bool(buf : Array[Byte], b : Bool) -> Unit {
  buf.push(if b { b'\x01' } else { b'\x00' })
}

///|
fn digest_push_str(buf : Array[Byte], s : String) -> Unit {
  let b = @utf8.encode(s)
  digest_push_i32(buf, b.length())
  for i = 0; i < b.length(); i = i + 1 {
    buf.push(b[i])
  }
}

///|
fn digest_push_f32(buf : Array[Byte], v : Float) -> Unit {
  let d = v.to_double()
  if abs_f64(d) <= 1.0e12 {
    let scaled = d * 100000.0
    let q : Int64 = if scaled >= 0.0 {
      (scaled + 0.5).to_int64()
    } else {
      (scaled - 0.5).to_int64()
    }
    buf.push(b'\x01')
    digest_push_i64(buf, q)
  } else {
    buf.push(b'\x02')
    digest_push_u32(buf, clean_zero_f32(v).reinterpret_as_uint())
  }
}

///|
fn digest_push_vec3(buf : Array[Byte], v : V4Vec3) -> Unit {
  digest_push_f32(buf, v.x)
  digest_push_f32(buf, v.y)
  digest_push_f32(buf, v.z)
}

///|
fn digest_push_tex_ref(buf : Array[Byte], tr : V6TextureRef?) -> Unit {
  match tr {
    None => buf.push(b'\x00')
    Some(r) => {
      buf.push(b'\x01')
      digest_push_i32(buf, r.texture_index)
      digest_push_i32(buf, r.tex_coord)
      match r.transform {
        None => buf.push(b'\x00')
        Some(t) => {
          buf.push(b'\x01')
          digest_push_f32(buf, t.offset_u)
          digest_push_f32(buf, t.offset_v)
          digest_push_f32(buf, t.rotation)
          digest_push_f32(buf, t.scale_u)
          digest_push_f32(buf, t.scale_v)
          match t.tex_coord_override {
            None => buf.push(b'\x00')
            Some(tc) => {
              buf.push(b'\x01')
              digest_push_i32(buf, tc)
            }
          }
        }
      }
    }
  }
}

///|
/// Computes a deterministic semantic SHA-256 digest over an admitted `V6NormalizedAsset`
/// (`SWB6-073`, `SWB6-080`). Equivalent binary GLB / external glTF, matrix / TRS,
/// sparse / dense, indexed / non-indexed, and Meshopt / uncompressed assets produce
/// the exact same canonical digest.
pub fn compute_canonical_asset_digest(asset : V6NormalizedAsset) -> String {
  let buf : Array[Byte] = Array(capacity=4096)
  digest_push_str(buf, "jenevelle.v6.canonical_asset.v1")

  // Root nodes & topological order
  digest_push_i32(buf, asset.root_nodes.length())
  for i = 0; i < asset.root_nodes.length(); i = i + 1 {
    digest_push_i32(buf, asset.root_nodes[i])
  }
  digest_push_i32(buf, asset.topological_order.length())
  for i = 0; i < asset.topological_order.length(); i = i + 1 {
    digest_push_i32(buf, asset.topological_order[i])
  }

  // Nodes (canonical local_matrix guarantees matrix == TRS equivalence)
  digest_push_i32(buf, asset.nodes.length())
  for i = 0; i < asset.nodes.length(); i = i + 1 {
    let n = asset.nodes[i]
    digest_push_i32(buf, n.index)
    digest_push_str(buf, n.name)
    digest_push_i32(buf, n.parent)
    digest_push_i32(buf, n.children.length())
    for c = 0; c < n.children.length(); c = c + 1 {
      digest_push_i32(buf, n.children[c])
    }
    digest_push_i32(buf, n.mesh)
    digest_push_i32(buf, n.skin)
    digest_push_i32(buf, n.light)
    for k = 0; k < n.local_matrix.length(); k = k + 1 {
      digest_push_f32(buf, n.local_matrix[k])
    }
    digest_push_i32(buf, n.morph_weights.length())
    for w = 0; w < n.morph_weights.length(); w = w + 1 {
      digest_push_f32(buf, n.morph_weights[w])
    }
    match n.gpu_instancing {
      None => buf.push(b'\x00')
      Some(inst) => {
        buf.push(b'\x01')
        digest_push_i32(buf, inst.instance_count)
        for k = 0; k < inst.transforms.length(); k = k + 1 {
          let im = v6_trs_to_mat4(inst.transforms[k])
          for j = 0; j < 16; j = j + 1 {
            digest_push_f32(buf, im[j])
          }
        }
      }
    }
  }

  // Meshes & unrolled triangle streams (guarantees indexed == non-indexed equivalence)
  digest_push_i32(buf, asset.meshes.length())
  for mi = 0; mi < asset.meshes.length(); mi = mi + 1 {
    let m = asset.meshes[mi]
    digest_push_str(buf, m.name)
    digest_push_i32(buf, m.default_morph_weights.length())
    for w = 0; w < m.default_morph_weights.length(); w = w + 1 {
      digest_push_f32(buf, m.default_morph_weights[w])
    }
    digest_push_i32(buf, m.primitives.length())
    for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
      let p = m.primitives[pi]
      digest_push_i32(buf, p.material_index)
      digest_push_i32(buf, p.triangle_count)
      digest_push_i32(buf, p.index_count)
      digest_push_bool(buf, p.is_skinned)
      digest_push_vec3(buf, p.bounds_min)
      digest_push_vec3(buf, p.bounds_max)
      let has_tangents = !p.tangents.is_empty()
      let has_uv0 = !p.texcoords.is_empty()
      let has_uv1 = !p.texcoords_1.is_empty()
      let has_colors = !p.colors.is_empty()
      digest_push_bool(buf, has_tangents)
      digest_push_bool(buf, has_uv0)
      digest_push_bool(buf, has_uv1)
      digest_push_bool(buf, has_colors)
      for k = 0; k < p.indices.length(); k = k + 1 {
        let v = p.indices[k]
        digest_push_f32(buf, p.positions[v * 3])
        digest_push_f32(buf, p.positions[v * 3 + 1])
        digest_push_f32(buf, p.positions[v * 3 + 2])
        digest_push_f32(buf, p.normals[v * 3])
        digest_push_f32(buf, p.normals[v * 3 + 1])
        digest_push_f32(buf, p.normals[v * 3 + 2])
        if has_tangents {
          digest_push_f32(buf, p.tangents[v * 4])
          digest_push_f32(buf, p.tangents[v * 4 + 1])
          digest_push_f32(buf, p.tangents[v * 4 + 2])
          digest_push_f32(buf, p.tangents[v * 4 + 3])
        }
        if has_uv0 {
          digest_push_f32(buf, p.texcoords[v * 2])
          digest_push_f32(buf, p.texcoords[v * 2 + 1])
        }
        if has_uv1 {
          digest_push_f32(buf, p.texcoords_1[v * 2])
          digest_push_f32(buf, p.texcoords_1[v * 2 + 1])
        }
        if has_colors {
          digest_push_f32(buf, p.colors[v * 4])
          digest_push_f32(buf, p.colors[v * 4 + 1])
          digest_push_f32(buf, p.colors[v * 4 + 2])
          digest_push_f32(buf, p.colors[v * 4 + 3])
        }
        if p.is_skinned {
          digest_push_i32(buf, p.joints[v * 4])
          digest_push_i32(buf, p.joints[v * 4 + 1])
          digest_push_i32(buf, p.joints[v * 4 + 2])
          digest_push_i32(buf, p.joints[v * 4 + 3])
          digest_push_f32(buf, p.weights[v * 4])
          digest_push_f32(buf, p.weights[v * 4 + 1])
          digest_push_f32(buf, p.weights[v * 4 + 2])
          digest_push_f32(buf, p.weights[v * 4 + 3])
        }
      }
      digest_push_i32(buf, p.morph_targets.length())
      for ti = 0; ti < p.morph_targets.length(); ti = ti + 1 {
        let mt = p.morph_targets[ti]
        let mt_has_n = !mt.normal_deltas.is_empty()
        let mt_has_t = !mt.tangent_deltas.is_empty()
        digest_push_bool(buf, mt_has_n)
        digest_push_bool(buf, mt_has_t)
        for k = 0; k < p.indices.length(); k = k + 1 {
          let v = p.indices[k]
          digest_push_f32(buf, mt.position_deltas[v * 3])
          digest_push_f32(buf, mt.position_deltas[v * 3 + 1])
          digest_push_f32(buf, mt.position_deltas[v * 3 + 2])
          if mt_has_n {
            digest_push_f32(buf, mt.normal_deltas[v * 3])
            digest_push_f32(buf, mt.normal_deltas[v * 3 + 1])
            digest_push_f32(buf, mt.normal_deltas[v * 3 + 2])
          }
          if mt_has_t {
            digest_push_f32(buf, mt.tangent_deltas[v * 3])
            digest_push_f32(buf, mt.tangent_deltas[v * 3 + 1])
            digest_push_f32(buf, mt.tangent_deltas[v * 3 + 2])
          }
        }
      }
    }
  }

  // Materials
  digest_push_i32(buf, asset.materials.length())
  for i = 0; i < asset.materials.length(); i = i + 1 {
    let mat = asset.materials[i]
    digest_push_i32(buf, mat.index)
    digest_push_str(buf, mat.name)
    digest_push_f32(buf, mat.base_color_r)
    digest_push_f32(buf, mat.base_color_g)
    digest_push_f32(buf, mat.base_color_b)
    digest_push_f32(buf, mat.base_color_a)
    digest_push_f32(buf, mat.metallic_factor)
    digest_push_f32(buf, mat.roughness_factor)
    digest_push_tex_ref(buf, mat.base_color_texture)
    digest_push_tex_ref(buf, mat.metallic_roughness_texture)
    digest_push_tex_ref(buf, mat.normal_texture)
    digest_push_f32(buf, mat.normal_scale)
    digest_push_tex_ref(buf, mat.occlusion_texture)
    digest_push_f32(buf, mat.occlusion_strength)
    digest_push_vec3(buf, mat.emissive_factor)
    digest_push_tex_ref(buf, mat.emissive_texture)
    digest_push_f32(buf, mat.emissive_strength)
    digest_push_str(buf, mat.alpha_mode.as_str())
    digest_push_f32(buf, mat.alpha_cutoff)
    digest_push_bool(buf, mat.double_sided)
    digest_push_bool(buf, mat.unlit)
    digest_push_f32(buf, mat.ior)
    match mat.clearcoat {
      None => buf.push(b'\x00')
      Some(cc) => {
        buf.push(b'\x01')
        digest_push_f32(buf, cc.factor)
        digest_push_tex_ref(buf, cc.texture)
        digest_push_f32(buf, cc.roughness_factor)
        digest_push_tex_ref(buf, cc.roughness_texture)
        digest_push_tex_ref(buf, cc.normal_texture)
        digest_push_f32(buf, cc.normal_scale)
      }
    }
    match mat.sheen {
      None => buf.push(b'\x00')
      Some(sh) => {
        buf.push(b'\x01')
        digest_push_vec3(buf, sh.color_factor)
        digest_push_tex_ref(buf, sh.color_texture)
        digest_push_f32(buf, sh.roughness_factor)
        digest_push_tex_ref(buf, sh.roughness_texture)
      }
    }
    match mat.specular {
      None => buf.push(b'\x00')
      Some(sp) => {
        buf.push(b'\x01')
        digest_push_f32(buf, sp.factor)
        digest_push_tex_ref(buf, sp.texture)
        digest_push_vec3(buf, sp.color_factor)
        digest_push_tex_ref(buf, sp.color_texture)
      }
    }
    match mat.transmission {
      None => buf.push(b'\x00')
      Some(tr) => {
        buf.push(b'\x01')
        digest_push_f32(buf, tr.factor)
        digest_push_tex_ref(buf, tr.texture)
      }
    }
    match mat.volume {
      None => buf.push(b'\x00')
      Some(vol) => {
        buf.push(b'\x01')
        digest_push_f32(buf, vol.thickness_factor)
        digest_push_tex_ref(buf, vol.thickness_texture)
        digest_push_f32(buf, vol.attenuation_distance)
        digest_push_vec3(buf, vol.attenuation_color)
      }
    }
  }

  // Textures, images, samplers
  digest_push_i32(buf, asset.textures.length())
  for i = 0; i < asset.textures.length(); i = i + 1 {
    let t = asset.textures[i]
    digest_push_i32(buf, t.index)
    digest_push_str(buf, t.name)
    digest_push_i32(buf, t.sampler)
    digest_push_i32(buf, t.base_source)
    digest_push_i32(buf, t.webp_source)
    digest_push_i32(buf, t.avif_source)
    digest_push_i32(buf, t.basisu_source)
    digest_push_i32(buf, t.resolved_source)
    digest_push_str(buf, t.resolved_source_kind.as_str())
  }
  digest_push_i32(buf, asset.images.length())
  for i = 0; i < asset.images.length(); i = i + 1 {
    let img = asset.images[i]
    digest_push_i32(buf, img.index)
    digest_push_str(buf, img.name)
    digest_push_str(buf, img.mime_type)
    digest_push_i32(buf, img.byte_length)
  }
  digest_push_i32(buf, asset.samplers.length())
  for i = 0; i < asset.samplers.length(); i = i + 1 {
    let smp = asset.samplers[i]
    digest_push_i32(buf, smp.mag_filter)
    digest_push_i32(buf, smp.min_filter)
    digest_push_i32(buf, smp.wrap_s)
    digest_push_i32(buf, smp.wrap_t)
  }

  // Punctual lights
  digest_push_i32(buf, asset.lights.length())
  for i = 0; i < asset.lights.length(); i = i + 1 {
    let l = asset.lights[i]
    digest_push_i32(buf, l.index)
    digest_push_str(buf, l.name)
    digest_push_str(buf, l.light_type.as_str())
    digest_push_vec3(buf, l.color)
    digest_push_f32(buf, l.intensity)
    match l.range {
      None => buf.push(b'\x00')
      Some(r) => {
        buf.push(b'\x01')
        digest_push_f32(buf, r)
      }
    }
    digest_push_f32(buf, l.spot_inner_cone_angle)
    digest_push_f32(buf, l.spot_outer_cone_angle)
  }

  // Skins
  digest_push_i32(buf, asset.skins.length())
  for i = 0; i < asset.skins.length(); i = i + 1 {
    let sk = asset.skins[i]
    digest_push_str(buf, sk.name)
    digest_push_i32(buf, sk.skeleton)
    digest_push_i32(buf, sk.joints.length())
    for j = 0; j < sk.joints.length(); j = j + 1 {
      digest_push_i32(buf, sk.joints[j])
    }
    digest_push_i32(buf, sk.inverse_bind_matrices.length())
    for k = 0; k < sk.inverse_bind_matrices.length(); k = k + 1 {
      digest_push_f32(buf, sk.inverse_bind_matrices[k])
    }
  }

  // Clips
  digest_push_i32(buf, asset.clips.length())
  for i = 0; i < asset.clips.length(); i = i + 1 {
    let c = asset.clips[i]
    digest_push_str(buf, c.clip_id)
    digest_push_i32(buf, c.gltf_index)
    digest_push_f32(buf, c.duration_sec)
    digest_push_i32(buf, c.samplers.length())
    for si = 0; si < c.samplers.length(); si = si + 1 {
      let s = c.samplers[si]
      let interp_tag : Byte = match s.interpolation {
        V4Interpolation::Step => b'\x00'
        V4Interpolation::Linear => b'\x01'
        V4Interpolation::CubicSpline => b'\x02'
      }
      buf.push(interp_tag)
      digest_push_i32(buf, s.stride_floats)
      digest_push_i32(buf, s.timestamps.length())
      for t = 0; t < s.timestamps.length(); t = t + 1 {
        digest_push_f32(buf, s.timestamps[t])
      }
      digest_push_i32(buf, s.values.length())
      for v = 0; v < s.values.length(); v = v + 1 {
        digest_push_f32(buf, s.values[v])
      }
    }
    digest_push_i32(buf, c.channels.length())
    for ci = 0; ci < c.channels.length(); ci = ci + 1 {
      let ch = c.channels[ci]
      digest_push_i32(buf, ch.sampler_index)
      digest_push_i32(buf, ch.target_node)
      let ptag : Byte = match ch.path {
        V4AnimPath::Translation => b'\x00'
        V4AnimPath::Rotation => b'\x01'
        V4AnimPath::Scale => b'\x02'
        V4AnimPath::Weights => b'\x03'
      }
      buf.push(ptag)
    }
  }

  @idb.sha256_bytes(Bytes::from_array(buf))
}

///|
/// Single canonical glTF 2.0 document admission core shared by both binary GLB
/// (`decode_glb_asset`, `decode_glb_v6`) and external glTF (`decode_gltf_v6`).
fn decode_gltf_document_core(
  root : Map[String, Json],
  is_glb : Bool,
  glb_bytes_opt : Bytes?,
  glb_env_opt : V4GlbEnvelope?,
  external_buffers : Array[Bytes],
  artifact_digest : String,
  profile : Profile,
  ext_profile : V4ExtensionProfile,
  scene_revision : Int,
  clip_map : Array[(String, Int)],
  weight_tolerance : Double,
  quat_tolerance : Double,
) -> Result[V6NormalizedAsset, V4GlbError] {
  let is_v6 = profile == Profile::V6Unified

  // 1. Check asset.version == "2.0"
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

  // 2. Fail-closed required extension check BEFORE invoking any decoder
  let (extensions_used, extensions_required) = match
    check_required_extensions_v6(root, profile, ext_profile) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }

  // 3. Buffers validation (GLB BIN padding or external glTF / data URI backing checks)
  let buffers_json = match root.get("buffers") {
    Some(bj) =>
      match json_as_array(bj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("buffers must be array"))
      }
    None =>
      if is_v6 {
        []
      } else {
        return Err(V4GlbError::InvalidJson("missing buffers array"))
      }
  }
  if !is_v6 && buffers_json.is_empty() {
    return Err(V4GlbError::InvalidJson("buffers array must not be empty"))
  }

  let buf_bytes : Array[Bytes] = []
  let buf_offsets : Array[Int] = []
  let buf_declared_lens : Array[Int] = []
  let fallback_buffer_flags : Array[Bool] = []
  let empty_bytes = Bytes::from_array([])

  for i = 0; i < buffers_json.length(); i = i + 1 {
    let bobj = match json_as_object(buffers_json[i]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("buffers[\{i}] must be object"))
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
    let is_fb = is_meshopt_fallback_buffer(bobj)
    if is_glb {
      if bobj.contains("uri") {
        if !is_v6 {
          return Err(
            V4GlbError::ExternalBuffer(
              "buffers[\{i}] declares external uri; core profile requires self-contained GLB",
            ),
          )
        }
        // In V6Unified GLB, allow inline data: URI buffers if present; reject external file URIs
        let uri_str = match bobj.get("uri").bind(json_as_string) {
          Some(s) => s
          None =>
            return Err(
              V4GlbError::ExternalBuffer("buffers[\{i}].uri must be string"),
            )
        }
        match decode_data_uri(uri_str) {
          Ok((_, decoded)) => {
            if blen > decoded.length() {
              return Err(
                V4GlbError::OutOfBounds(
                  "buffers[\{i}].byteLength \{blen} exceeds decoded data URI length \{decoded.length()}",
                ),
              )
            }
            buf_bytes.push(decoded)
            buf_offsets.push(0)
            buf_declared_lens.push(blen)
            fallback_buffer_flags.push(false)
          }
          Err(e) => return Err(e)
        }
      } else if i == 0 {
        let glb_bytes = match glb_bytes_opt {
          Some(b) => b
          None => return Err(V4GlbError::OutOfBounds("missing GLB bytes"))
        }
        let env = match glb_env_opt {
          Some(e) => e
          None => return Err(V4GlbError::OutOfBounds("missing GLB envelope"))
        }
        match validate_bin_chunk_padding(glb_bytes, env, blen) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        buf_bytes.push(glb_bytes)
        buf_offsets.push(env.bin_offset)
        buf_declared_lens.push(blen)
        fallback_buffer_flags.push(false)
      } else {
        if !ext_profile.meshopt_enabled || !is_fb {
          return Err(
            V4GlbError::ExternalBuffer(
              "buffers[\{i}] unsupported outside negotiated meshopt fallback profile",
            ),
          )
        }
        buf_bytes.push(empty_bytes)
        buf_offsets.push(0)
        buf_declared_lens.push(blen)
        fallback_buffer_flags.push(true)
      }
    } else {
      // External glTF document
      if is_fb && !bobj.contains("uri") && i >= external_buffers.length() {
        if !ext_profile.meshopt_enabled {
          return Err(
            V4GlbError::ExternalBuffer(
              "buffers[\{i}] fallback buffer requires meshopt enabled",
            ),
          )
        }
        buf_bytes.push(empty_bytes)
        buf_offsets.push(0)
        buf_declared_lens.push(blen)
        fallback_buffer_flags.push(true)
      } else if i < external_buffers.length() {
        let backing = external_buffers[i]
        if blen > backing.length() {
          return Err(
            V4GlbError::OutOfBounds(
              "buffers[\{i}].byteLength \{blen} exceeds external buffer length \{backing.length()}",
            ),
          )
        }
        buf_bytes.push(backing)
        buf_offsets.push(0)
        buf_declared_lens.push(blen)
        fallback_buffer_flags.push(false)
      } else {
        match bobj.get("uri").bind(json_as_string) {
          Some(uri_str) =>
            match decode_data_uri(uri_str) {
              Ok((_, decoded)) => {
                if blen > decoded.length() {
                  return Err(
                    V4GlbError::OutOfBounds(
                      "buffers[\{i}].byteLength \{blen} exceeds decoded data URI length \{decoded.length()}",
                    ),
                  )
                }
                buf_bytes.push(decoded)
                buf_offsets.push(0)
                buf_declared_lens.push(blen)
                fallback_buffer_flags.push(false)
              }
              Err(e) => return Err(e)
            }
          None =>
            if is_fb && ext_profile.meshopt_enabled {
              buf_bytes.push(empty_bytes)
              buf_offsets.push(0)
              buf_declared_lens.push(blen)
              fallback_buffer_flags.push(true)
            } else {
              return Err(
                V4GlbError::ExternalBuffer(
                  "buffers[\{i}] missing backing bytes and no inline data URI",
                ),
              )
            }
        }
      }
    }
  }

  // 4. BufferViews validation & optional EXT_meshopt_compression decoding
  let bv_json = match root.get("bufferViews") {
    Some(bvj) =>
      match json_as_array(bvj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("bufferViews must be array"))
      }
    None =>
      if is_v6 {
        []
      } else {
        return Err(V4GlbError::InvalidJson("missing bufferViews array"))
      }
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
        if !ext_profile.meshopt_enabled {
          return Err(
            V4GlbError::UnsupportedRequiredExtension("EXT_meshopt_compression"),
          )
        }
        let decoded = match
          decode_meshopt_buffer_view_multi(
            buf_bytes,
            buf_offsets,
            buf_declared_lens,
            fallback_buffer_flags,
            bl,
            mo_obj,
            is_v6,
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
        if (!is_v6 && buf_idx != 0) || fallback_buffer_flags[buf_idx] {
          return Err(
            V4GlbError::OutOfBounds(
              "bufferViews[\{i}] references non-embedded buffer \{buf_idx} without meshopt extension",
            ),
          )
        }
        {
          buffer_index: buf_idx,
          byte_offset: bo,
          byte_length: bl,
          byte_stride: bs,
          decoded_bytes: None,
        }
      }
    }
    match validate_buffer_view(bv, buf_declared_lens[buf_idx]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    buffer_views.push(bv)
  }

  let decoded_buffer_views : Array[V6DecodedBufferView] = Array(
    capacity=buffer_views.length(),
  )
  for i = 0; i < buffer_views.length(); i = i + 1 {
    let bv = buffer_views[i]
    let (was_meshopt_decoded, data) = match bv.decoded_bytes {
      Some(decoded) => (true, decoded)
      None =>
        (
          false,
          slice_bytes_checked(
            buf_bytes[bv.buffer_index],
            buf_offsets[bv.buffer_index] + bv.byte_offset,
            bv.byte_length,
          ),
        )
    }
    decoded_buffer_views.push({
      index: i,
      buffer_index: bv.buffer_index,
      byte_length: data.length(),
      byte_stride: bv.byte_stride,
      was_meshopt_decoded,
      data,
    })
  }

  // 5. Accessors validation (with checked sparse accessors in V6Unified)
  let acc_json = match root.get("accessors") {
    Some(aj) =>
      match json_as_array(aj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("accessors must be array"))
      }
    None =>
      if is_v6 {
        []
      } else {
        return Err(V4GlbError::InvalidJson("missing accessors array"))
      }
  }
  let accessors : Array[V6Accessor] = []
  for i = 0; i < acc_json.length(); i = i + 1 {
    let aobj = match json_as_object(acc_json[i]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("accessors[\{i}] must be object"))
    }
    if !is_v6 && aobj.contains("sparse") {
      return Err(
        V4GlbError::UnsupportedProfileFeature(
          "accessors[\{i}].sparse not supported in core profile",
        ),
      )
    }
    let bv_idx = match aobj.get("bufferView") {
      Some(bvj) =>
        match json_as_int(bvj) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson("accessors[\{i}].bufferView invalid"),
            )
        }
      None =>
        if is_v6 {
          -1
        } else {
          return Err(
            V4GlbError::UnsupportedProfileFeature(
              "accessors[\{i}] missing bufferView",
            ),
          )
        }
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
    let normalized = match aobj.get("normalized") {
      None => false
      Some(nj) =>
        match json_as_bool(nj) {
          Some(b) => b
          None =>
            return Err(
              V4GlbError::InvalidJson("accessors[\{i}].normalized must be bool"),
            )
        }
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
          V4GlbError::BadAttributeFormat(
            "accessors[\{i}] unsupported type \{ty}",
          ),
        )
    }
    let sparse : V6SparseAccessor? = match aobj.get("sparse") {
      None => None
      Some(spj) => {
        let spobj = match json_as_object(spj) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidJson("accessors[\{i}].sparse must be object"),
            )
        }
        let sp_count = match spobj.get("count").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.count missing or invalid",
              ),
            )
        }
        let spi_obj = match spobj.get("indices").bind(json_as_object) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.indices missing or invalid",
              ),
            )
        }
        let spi_bv = match spi_obj.get("bufferView").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.indices.bufferView missing",
              ),
            )
        }
        let spi_off = match spi_obj.get("byteOffset") {
          None => 0
          Some(j) =>
            match json_as_int(j) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "accessors[\{i}].sparse.indices.byteOffset invalid",
                  ),
                )
            }
        }
        let spi_ct = match spi_obj.get("componentType").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.indices.componentType missing",
              ),
            )
        }
        let spi_cs = match spi_ct {
          5121 => 1
          5123 => 2
          5125 => 4
          _ =>
            return Err(
              V4GlbError::BadAttributeFormat(
                "accessors[\{i}].sparse.indices.componentType \{spi_ct} invalid",
              ),
            )
        }
        let spv_obj = match spobj.get("values").bind(json_as_object) {
          Some(m) => m
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.values missing or invalid",
              ),
            )
        }
        let spv_bv = match spv_obj.get("bufferView").bind(json_as_int) {
          Some(v) => v
          None =>
            return Err(
              V4GlbError::InvalidJson(
                "accessors[\{i}].sparse.values.bufferView missing",
              ),
            )
        }
        let spv_off = match spv_obj.get("byteOffset") {
          None => 0
          Some(j) =>
            match json_as_int(j) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "accessors[\{i}].sparse.values.byteOffset invalid",
                  ),
                )
            }
        }
        Some({
          count: sp_count,
          indices: {
            buffer_view: spi_bv,
            byte_offset: spi_off,
            component_type: spi_ct,
            component_size: spi_cs,
          },
          values: { buffer_view: spv_bv, byte_offset: spv_off },
        })
      }
    }
    let acc : V6Accessor = {
      base: {
        buffer_view: bv_idx,
        byte_offset: bo,
        component_type: comp_type,
        component_size: comp_size,
        component_count: comp_count,
        count,
        normalized,
        ty,
      },
      sparse,
    }
    match validate_v6_accessor(acc, buffer_views) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    accessors.push(acc)
  }

  // 6. Samplers, Images, Textures, Materials, Punctual Lights (V6Unified)
  let samplers : Array[V6Sampler] = if is_v6 {
    match parse_v6_samplers(root) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
  } else {
    []
  }
  let images : Array[V6Image] = if is_v6 {
    match parse_v6_images(root, buffer_views, decoded_buffer_views) {
      Ok(im) => im
      Err(e) => return Err(e)
    }
  } else {
    []
  }
  let textures : Array[V6Texture] = if is_v6 {
    match parse_v6_textures(root, images.length(), samplers.length()) {
      Ok(ts) => ts
      Err(e) => return Err(e)
    }
  } else {
    []
  }
  let materials : Array[V6Material] = if is_v6 {
    match parse_v6_materials(root, textures.length()) {
      Ok(ms) => ms
      Err(e) => return Err(e)
    }
  } else {
    []
  }
  let lights : Array[V6PunctualLight] = if is_v6 {
    match parse_v6_lights(root) {
      Ok(ls) => ls
      Err(e) => return Err(e)
    }
  } else {
    []
  }

  // 7. Meshes & Primitives
  let meshes_json = match root.get("meshes") {
    Some(mj) =>
      match json_as_array(mj) {
        Some(a) => a
        None => return Err(V4GlbError::InvalidJson("meshes must be array"))
      }
    None =>
      if is_v6 {
        []
      } else {
        return Err(V4GlbError::InvalidJson("missing meshes array"))
      }
  }
  let meshes : Array[V6NormalizedMesh] = []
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
    let prims : Array[V6NormalizedPrimitive] = []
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
              !ext_profile.draco_enabled {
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
            "primitive mode \{mode} unsupported; profile requires TRIANGLES (4)",
          ),
        )
      }
      let material_index = if is_v6 {
        match pobj.get("material") {
          None => -1
          Some(mj) =>
            match json_as_int(mj) {
              Some(v) =>
                if v < 0 || v >= materials.length() {
                  return Err(
                    V4GlbError::OutOfBounds(
                      "meshes[\{mi}].primitives[\{pi}].material \{v} out of range",
                    ),
                  )
                } else {
                  v
                }
              None =>
                return Err(
                  V4GlbError::InvalidJson(
                    "meshes[\{mi}].primitives[\{pi}].material invalid",
                  ),
                )
            }
        }
      } else {
        -1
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
      let vertex_count = pos_acc.base.count
      let position_format : V6AttributeFormat = {
        accessor_index: pos_idx,
        component_type: pos_acc.base.component_type,
        normalized: pos_acc.base.normalized,
        ty: pos_acc.base.ty,
      }
      let positions = match
        decode_v6_float_accessor(
          buf_bytes,
          buf_offsets,
          buf_declared_lens,
          buffer_views,
          pos_acc,
          "VEC3",
          "POSITION",
          is_v6,
          is_v6,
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
      let mut normal_format : V6AttributeFormat? = None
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
          let nacc = accessors[ni]
          if nacc.base.count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat("NORMAL count != POSITION count"),
            )
          }
          normal_format = Some({
            accessor_index: ni,
            component_type: nacc.base.component_type,
            normalized: nacc.base.normalized,
            ty: nacc.base.ty,
          })
          match
            decode_v6_float_accessor(
              buf_bytes,
              buf_offsets,
              buf_declared_lens,
              buffer_views,
              nacc,
              "VEC3",
              "NORMAL",
              is_v6,
              false,
              signed_only_int=true,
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

      // Optional TANGENT (VEC4)
      let mut tangent_format : V6AttributeFormat? = None
      let tangents : Array[Float] = if is_v6 {
        match attrs.get("TANGENT") {
          Some(tj) => {
            let ti = match json_as_int(tj) {
              Some(v) => v
              None =>
                return Err(V4GlbError::BadAttributeFormat("bad TANGENT index"))
            }
            if ti < 0 || ti >= accessors.length() {
              return Err(
                V4GlbError::OutOfBounds("TANGENT accessor out of range"),
              )
            }
            let tacc = accessors[ti]
            if tacc.base.count != vertex_count {
              return Err(
                V4GlbError::BadAttributeFormat(
                  "TANGENT count != POSITION count",
                ),
              )
            }
            tangent_format = Some({
              accessor_index: ti,
              component_type: tacc.base.component_type,
              normalized: tacc.base.normalized,
              ty: tacc.base.ty,
            })
            match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                tacc,
                "VEC4",
                "TANGENT",
                true,
                false,
                signed_only_int=true,
              ) {
              Ok(ts) => ts
              Err(e) => return Err(e)
            }
          }
          None => []
        }
      } else {
        []
      }

      // Optional TEXCOORD_0
      let mut texcoord0_format : V6AttributeFormat? = None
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
          let tacc = accessors[ti]
          if tacc.base.count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat(
                "TEXCOORD_0 count != POSITION count",
              ),
            )
          }
          texcoord0_format = Some({
            accessor_index: ti,
            component_type: tacc.base.component_type,
            normalized: tacc.base.normalized,
            ty: tacc.base.ty,
          })
          match
            decode_v6_float_accessor(
              buf_bytes,
              buf_offsets,
              buf_declared_lens,
              buffer_views,
              tacc,
              "VEC2",
              "TEXCOORD_0",
              is_v6,
              is_v6,
            ) {
            Ok(uvs) => uvs
            Err(e) => return Err(e)
          }
        }
        None => []
      }

      // Optional TEXCOORD_1 (V6Unified)
      let mut texcoord1_format : V6AttributeFormat? = None
      let texcoords_1 : Array[Float] = if is_v6 {
        match attrs.get("TEXCOORD_1") {
          Some(tj) => {
            let ti = match json_as_int(tj) {
              Some(v) => v
              None =>
                return Err(
                  V4GlbError::BadAttributeFormat("bad TEXCOORD_1 index"),
                )
            }
            if ti < 0 || ti >= accessors.length() {
              return Err(
                V4GlbError::OutOfBounds("TEXCOORD_1 accessor out of range"),
              )
            }
            let tacc = accessors[ti]
            if tacc.base.count != vertex_count {
              return Err(
                V4GlbError::BadAttributeFormat(
                  "TEXCOORD_1 count != POSITION count",
                ),
              )
            }
            texcoord1_format = Some({
              accessor_index: ti,
              component_type: tacc.base.component_type,
              normalized: tacc.base.normalized,
              ty: tacc.base.ty,
            })
            match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                tacc,
                "VEC2",
                "TEXCOORD_1",
                true,
                true,
              ) {
              Ok(uvs) => uvs
              Err(e) => return Err(e)
            }
          }
          None => []
        }
      } else {
        []
      }

      // Optional COLOR_0 (VEC3 or VEC4 in [0, 1])
      let mut color_format : V6AttributeFormat? = None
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
          if cacc.base.count != vertex_count {
            return Err(
              V4GlbError::BadAttributeFormat("COLOR_0 count != POSITION count"),
            )
          }
          color_format = Some({
            accessor_index: ci,
            component_type: cacc.base.component_type,
            normalized: cacc.base.normalized,
            ty: cacc.base.ty,
          })
          let eff_cacc : V6Accessor = if is_v6 &&
            (cacc.base.component_type == 5121 ||
            cacc.base.component_type == 5123) {
            { base: { ..cacc.base, normalized: true }, sparse: cacc.sparse }
          } else {
            cacc
          }
          if cacc.base.ty == "VEC3" {
            let raw_c = match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                eff_cacc,
                "VEC3",
                "COLOR_0",
                is_v6,
                false,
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
          } else if cacc.base.ty == "VEC4" {
            let raw_c = match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                eff_cacc,
                "VEC4",
                "COLOR_0",
                is_v6,
                false,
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
        if ji < 0 ||
          ji >= accessors.length() ||
          wi < 0 ||
          wi >= accessors.length() {
          return Err(
            V4GlbError::OutOfBounds(
              "JOINTS_0 or WEIGHTS_0 accessor out of range",
            ),
          )
        }
        if accessors[ji].base.count != vertex_count ||
          accessors[wi].base.count != vertex_count {
          return Err(
            V4GlbError::UnsupportedSkinLayout(
              "JOINTS_0/WEIGHTS_0 count != POSITION count",
            ),
          )
        }
        joints = match
          decode_v6_joints_accessor(
            buf_bytes,
            buf_offsets,
            buf_declared_lens,
            buffer_views,
            accessors[ji],
          ) {
          Ok(js) => js
          Err(e) => return Err(e)
        }
        weights = match
          decode_v6_weights_accessor(
            buf_bytes,
            buf_offsets,
            buf_declared_lens,
            buffer_views,
            accessors[wi],
            weight_tolerance,
          ) {
          Ok(ws) => ws
          Err(e) => return Err(e)
        }
      }

      // Triangle indices (required in V4Core; optional synthesized sequential stream in V6Unified)
      let (is_indexed, indices) = match pobj.get("indices") {
        Some(ij) => {
          let idx_acc_i = match json_as_int(ij) {
            Some(v) => v
            None =>
              return Err(V4GlbError::BadAttributeFormat("bad indices index"))
          }
          if idx_acc_i < 0 || idx_acc_i >= accessors.length() {
            return Err(V4GlbError::OutOfBounds("indices accessor out of range"))
          }
          let idx_acc = accessors[idx_acc_i]
          if idx_acc.base.count < 3 || idx_acc.base.count % 3 != 0 {
            return Err(
              V4GlbError::BadAttributeFormat(
                "indices count \{idx_acc.base.count} must be positive multiple of 3",
              ),
            )
          }
          match
            decode_v6_index_accessor(
              buf_bytes,
              buf_offsets,
              buf_declared_lens,
              buffer_views,
              idx_acc,
              vertex_count,
            ) {
            Ok(ixs) => (true, ixs)
            Err(e) => return Err(e)
          }
        }
        None => {
          if !is_v6 {
            return Err(
              V4GlbError::UnsupportedProfileFeature(
                "core profile requires indexed triangle primitives",
              ),
            )
          }
          if vertex_count < 3 || vertex_count % 3 != 0 {
            return Err(
              V4GlbError::BadAttributeFormat(
                "non-indexed TRIANGLES vertex_count \{vertex_count} must be positive multiple of 3",
              ),
            )
          }
          let seq : Array[Int] = Array(capacity=vertex_count)
          for k = 0; k < vertex_count; k = k + 1 {
            seq.push(k)
          }
          (false, seq)
        }
      }

      // Optional morph targets
      let morph_targets : Array[V6MorphTarget] = []
      match pobj.get("targets") {
        Some(tj) => {
          let tarr = match json_as_array(tj) {
            Some(a) => a
            None =>
              return Err(
                V4GlbError::InvalidMorphTarget(
                  "primitive.targets must be array",
                ),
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
                  V4GlbError::InvalidMorphTarget(
                    "morph target[\{ti}] not object",
                  ),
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
            if accessors[tp_idx].base.count != vertex_count {
              return Err(
                V4GlbError::InvalidMorphTarget(
                  "morph target[\{ti}] POSITION count != vertex_count",
                ),
              )
            }
            let pos_deltas = match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                accessors[tp_idx],
                "VEC3",
                "morph.POSITION",
                is_v6,
                is_v6,
                signed_only_int=true,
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
                if accessors[tn_idx].base.count != vertex_count {
                  return Err(
                    V4GlbError::InvalidMorphTarget(
                      "morph target[\{ti}] NORMAL count != vertex_count",
                    ),
                  )
                }
                match
                  decode_v6_float_accessor(
                    buf_bytes,
                    buf_offsets,
                    buf_declared_lens,
                    buffer_views,
                    accessors[tn_idx],
                    "VEC3",
                    "morph.NORMAL",
                    is_v6,
                    false,
                    signed_only_int=true,
                  ) {
                  Ok(d) => d
                  Err(e) => return Err(e)
                }
              }
              None => []
            }
            let tang_deltas : Array[Float] = if is_v6 {
              match tobj.get("TANGENT") {
                Some(ttj) => {
                  let tt_idx = match json_as_int(ttj) {
                    Some(v) => v
                    None =>
                      return Err(
                        V4GlbError::InvalidMorphTarget(
                          "morph target[\{ti}] bad TANGENT index",
                        ),
                      )
                  }
                  if tt_idx < 0 || tt_idx >= accessors.length() {
                    return Err(
                      V4GlbError::OutOfBounds(
                        "morph target[\{ti}] TANGENT out of range",
                      ),
                    )
                  }
                  if accessors[tt_idx].base.count != vertex_count {
                    return Err(
                      V4GlbError::InvalidMorphTarget(
                        "morph target[\{ti}] TANGENT count != vertex_count",
                      ),
                    )
                  }
                  match
                    decode_v6_float_accessor(
                      buf_bytes,
                      buf_offsets,
                      buf_declared_lens,
                      buffer_views,
                      accessors[tt_idx],
                      "VEC3",
                      "morph.TANGENT",
                      true,
                      false,
                      signed_only_int=true,
                    ) {
                    Ok(d) => d
                    Err(e) => return Err(e)
                  }
                }
                None => []
              }
            } else {
              []
            }
            morph_targets.push({
              position_deltas: pos_deltas,
              normal_deltas: norm_deltas,
              tangent_deltas: tang_deltas,
            })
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
        is_indexed,
        material_index,
        mode,
        positions,
        normals,
        tangents,
        texcoords,
        texcoords_1,
        colors,
        joints,
        weights,
        indices,
        morph_targets,
        position_format,
        normal_format,
        tangent_format,
        texcoord0_format,
        texcoord1_format,
        color_format,
        bounds_min: { x: min_x, y: min_y, z: min_z },
        bounds_max: { x: max_x, y: max_y, z: max_z },
        is_skinned: has_joints,
      })
    }

    let morph_count = if expected_morph_count < 0 {
      0
    } else {
      expected_morph_count
    }
    let default_morph_weights : Array[Float] = []
    match mobj.get("weights") {
      Some(wj) => {
        let warr = match json_as_array(wj) {
          Some(a) => a
          None =>
            return Err(
              V4GlbError::InvalidMorphTarget(
                "meshes[\{mi}].weights must be array",
              ),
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
                V4GlbError::NonFiniteFloat(
                  "meshes[\{mi}].weights[\{wi}] non-finite",
                ),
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

  // 8. Nodes & Hierarchy Validation (TRS + matrix decomposition in V6Unified)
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
  let node_lights : Array[Int] = []
  let node_has_matrix : Array[Bool] = []
  let node_local_matrices : Array[Array[Float]] = []
  let node_trs_list : Array[V4NodeTrs] = []
  let node_weights_list : Array[Array[Float]] = []
  let node_instancing_list : Array[V6GpuInstancing?] = []

  for ni = 0; ni < node_count; ni = ni + 1 {
    let nobj = match json_as_object(nodes_json[ni]) {
      Some(m) => m
      None =>
        return Err(V4GlbError::InvalidJson("nodes[\{ni}] must be object"))
    }
    let has_matrix = nobj.contains("matrix")
    if has_matrix && !is_v6 {
      return Err(
        V4GlbError::UnsupportedProfileFeature(
          "nodes[\{ni}].matrix unsupported; core profile requires explicit TRS",
        ),
      )
    }
    if has_matrix &&
      (nobj.contains("translation") ||
      nobj.contains("rotation") ||
      nobj.contains("scale")) {
      return Err(
        V4GlbError::InvalidTransform(
          "nodes[\{ni}] cannot specify both matrix and TRS properties",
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
          None =>
            return Err(V4GlbError::InvalidJson("nodes[\{ni}].mesh invalid"))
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
          None =>
            return Err(V4GlbError::InvalidJson("nodes[\{ni}].skin invalid"))
        }
      None => -1
    }
    let light_idx = if is_v6 {
      match nobj.get("extensions").bind(json_as_object) {
        Some(exts) =>
          match exts.get("KHR_lights_punctual") {
            None => -1
            Some(lj) =>
              match json_as_object(lj).bind(fn(m) { m.get("light") }).bind(json_as_int) {
                Some(v) =>
                  if v < 0 || v >= lights.length() {
                    return Err(
                      V4GlbError::OutOfBounds(
                        "nodes[\{ni}].KHR_lights_punctual.light \{v} out of range",
                      ),
                    )
                  } else {
                    v
                  }
                None =>
                  return Err(
                    V4GlbError::InvalidJson(
                      "nodes[\{ni}].KHR_lights_punctual missing valid light index",
                    ),
                  )
              }
          }
        None => -1
      }
    } else {
      -1
    }

    let (trs, local_matrix) : (V4NodeTrs, Array[Float]) = if has_matrix {
      let mat_j = match nobj.get("matrix") {
        Some(j) => j
        None =>
          return Err(
            V4GlbError::InvalidTransform("nodes[\{ni}].matrix missing"),
          )
      }
      let mat = match parse_mat4_json(mat_j, "nodes[\{ni}].matrix") {
        Ok(m) => m
        Err(e) => return Err(e)
      }
      let dec = match v6_mat4_to_trs(mat, quat_tolerance~) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      (dec, mat)
    } else {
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
            Ok(q) => if is_v6 { canonicalize_quat_sign(q) } else { q }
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
      let t : V4NodeTrs = { translation, rotation, scale }
      (t, v6_trs_to_mat4(t))
    }

    let gpu_instancing : V6GpuInstancing? = if is_v6 {
      match
        parse_node_gpu_instancing(
          nobj,
          ni,
          buf_bytes,
          buf_offsets,
          buf_declared_lens,
          buffer_views,
          accessors,
          quat_tolerance,
        ) {
        Ok(gi) => gi
        Err(e) => return Err(e)
      }
    } else {
      None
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
              V4GlbError::InvalidNodeHierarchy(
                "nodes[\{ni}] cannot parent itself",
              ),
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
              V4GlbError::InvalidMorphTarget(
                "nodes[\{ni}].weights must be array",
              ),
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
                V4GlbError::NonFiniteFloat(
                  "nodes[\{ni}].weights[\{wi}] non-finite",
                ),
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
    node_lights.push(light_idx)
    node_has_matrix.push(has_matrix)
    node_local_matrices.push(local_matrix)
    node_trs_list.push(trs)
    node_weights_list.push(morph_w)
    node_instancing_list.push(gpu_instancing)
  }

  // Acyclicity & topological parent-before-child ordering check
  let visited : FixedArray[Int] = FixedArray::make(node_count, 0)
  for start = 0; start < node_count; start = start + 1 {
    let mut cur = start
    let mut steps = 0
    while cur >= 0 {
      if steps > node_count {
        return Err(
          V4GlbError::InvalidNodeHierarchy(
            "cycle detected in node parent chain",
          ),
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

  // 9. Skins validation (V4_CORE_MAX_JOINTS = 256 preserved)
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
            if ib_acc.base.count != joints.length() {
              return Err(
                V4GlbError::InverseBindCountMismatch(
                  expected=joints.length(),
                  actual=ib_acc.base.count,
                ),
              )
            }
            match
              decode_v6_float_accessor(
                buf_bytes,
                buf_offsets,
                buf_declared_lens,
                buffer_views,
                ib_acc,
                "MAT4",
                "inverseBindMatrices",
                false,
                false,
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

  // 10. Cross-validate node skin bindings & JOINTS_0 bounds
  let nodes : Array[V6NormalizedNode] = []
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
      light: node_lights[ni],
      has_explicit_matrix: node_has_matrix[ni],
      local_matrix: node_local_matrices[ni],
      trs: node_trs_list[ni],
      morph_weights: node_weights_list[ni],
      gpu_instancing: node_instancing_list[ni],
    })
  }

  // 11. Animations validation (unnamed clips -> "clip_<index>" in V6Unified)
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
                  if is_v6 {
                    "clip_\{ai}"
                  } else {
                    return Err(
                      V4GlbError::InvalidClipIdentity(
                        "animations[\{ai}] has empty clip name",
                      ),
                    )
                  }
                } else {
                  s
                }
              None =>
                if is_v6 {
                  "clip_\{ai}"
                } else {
                  return Err(
                    V4GlbError::InvalidClipIdentity(
                      "animations[\{ai}] missing required clip name/identity",
                    ),
                  )
                }
            }
        }
        if seen_clip_ids.contains(clip_id) {
          return Err(
            V4GlbError::InvalidClipIdentity(
              "duplicate clip identity \{clip_id}",
            ),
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
                V4GlbError::InvalidAnimation(
                  "channel[\{ci}] missing target.path",
                ),
              )
          }
          if path_str == "pointer" {
            if !ext_profile.animation_pointer_enabled {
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
                V4GlbError::InvalidAnimation(
                  "channel[\{ci}] missing target.node",
                ),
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

        let anim_samplers : Array[V4AnimSampler] = []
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
            decode_v6_float_accessor(
              buf_bytes,
              buf_offsets,
              buf_declared_lens,
              buffer_views,
              accessors[in_idx],
              "SCALAR",
              "anim.input",
              false,
              false,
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
          let factor = if interp == V4Interpolation::CubicSpline {
            3
          } else {
            1
          }
          let key_count = timestamps.length()
          let out_acc = accessors[out_idx]
          let (values, stride_floats) = match sampler_paths[si] {
            Some(V4AnimPath::Translation) | Some(V4AnimPath::Scale) => {
              if out_acc.base.count != key_count * factor {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] VEC3 output count \{out_acc.base.count} != \{key_count * factor}",
                  ),
                )
              }
              let vs = match
                decode_v6_float_accessor(
                  buf_bytes,
                  buf_offsets,
                  buf_declared_lens,
                  buffer_views,
                  out_acc,
                  "VEC3",
                  "anim.output.vec3",
                  false,
                  false,
                ) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              (vs, 3)
            }
            Some(V4AnimPath::Rotation) => {
              if out_acc.base.count != key_count * factor {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] VEC4 rotation count \{out_acc.base.count} != \{key_count * factor}",
                  ),
                )
              }
              let vs = match
                decode_v6_float_accessor(
                  buf_bytes,
                  buf_offsets,
                  buf_declared_lens,
                  buffer_views,
                  out_acc,
                  "VEC4",
                  "anim.output.quat",
                  true,
                  false,
                ) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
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
              if out_acc.base.count != key_count * factor * mc {
                return Err(
                  V4GlbError::InvalidAnimation(
                    "sampler[\{si}] weights output count \{out_acc.base.count} != \{key_count * factor * mc}",
                  ),
                )
              }
              let vs = match
                decode_v6_float_accessor(
                  buf_bytes,
                  buf_offsets,
                  buf_declared_lens,
                  buffer_views,
                  out_acc,
                  "SCALAR",
                  "anim.output.weights",
                  true,
                  false,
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
          anim_samplers.push({
            interpolation: interp,
            timestamps,
            values,
            stride_floats,
          })
        }
        clips.push({
          clip_id,
          gltf_index: ai,
          duration_sec: max_time,
          samplers: anim_samplers,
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

  let profile_name = match profile {
    Profile::V4Core => ext_profile.profile_name
    Profile::V6Unified => "v6-unified-gltf-2.0"
  }
  let draft : V6NormalizedAsset = {
    artifact_digest,
    canonical_digest: "",
    scene_revision,
    profile,
    profile_name,
    extensions_used,
    extensions_required,
    root_nodes,
    topological_order: topo_order,
    nodes,
    meshes,
    materials,
    textures,
    images,
    samplers,
    lights,
    skins,
    clips,
    buffer_views: decoded_buffer_views,
    total_vertices,
    total_triangles,
  }
  let canonical_digest = compute_canonical_asset_digest(draft)
  Ok({ ..draft, canonical_digest })
}

///|
/// Unified canonical binary GLB 2.0 decoder (`SWB6-073`, `SWB6-074`, `SWB6-079`).
/// Defaults to `Profile::V6Unified` with audited pure-MoonBit Meshopt enabled;
/// pass `profile=Profile::V4Core` for strict legacy core profile admission.
pub fn decode_glb_v6(
  bytes : Bytes,
  profile? : Profile = Profile::V6Unified,
  ext_profile? : V4ExtensionProfile = V4ExtensionProfile::with_meshopt(),
  scene_revision? : Int = 1,
  clip_map? : Array[(String, Int)] = [],
  weight_tolerance? : Double = 0.01,
  quat_tolerance? : Double = 0.01,
) -> Result[V6NormalizedAsset, V4GlbError] {
  let env = match parse_glb_envelope(bytes) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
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
  let artifact_digest = @idb.sha256_bytes(bytes)
  decode_gltf_document_core(
    root,
    true,
    Some(bytes),
    Some(env),
    [],
    artifact_digest,
    profile,
    ext_profile,
    scene_revision,
    clip_map,
    weight_tolerance,
    quat_tolerance,
  )
}

///|
/// Unified canonical external glTF 2.0 JSON decoder (`SWB6-073`, `SWB6-074`, `SWB6-079`).
/// Routes through the exact same typed admission pipeline as `decode_glb_v6`, accepting
/// external binary buffer slices (`external_buffers`) and/or inline base64 `data:` URIs.
pub fn decode_gltf_v6(
  json_text : String,
  external_buffers : Array[Bytes],
  profile? : Profile = Profile::V6Unified,
  ext_profile? : V4ExtensionProfile = V4ExtensionProfile::with_meshopt(),
  scene_revision? : Int = 1,
  clip_map? : Array[(String, Int)] = [],
  weight_tolerance? : Double = 0.01,
  quat_tolerance? : Double = 0.01,
) -> Result[V6NormalizedAsset, V4GlbError] {
  let root_json = @json.parse(json_text, reject_duplicate_keys=true) catch {
    _ => return Err(V4GlbError::InvalidJson("glTF JSON failed strict parse"))
  }
  let root = match json_as_object(root_json) {
    Some(m) => m
    None => return Err(V4GlbError::InvalidJson("glTF root must be an object"))
  }
  let artifact_digest = @idb.sha256_bytes(@utf8.encode(json_text))
  decode_gltf_document_core(
    root,
    false,
    None,
    None,
    external_buffers,
    artifact_digest,
    profile,
    ext_profile,
    scene_revision,
    clip_map,
    weight_tolerance,
    quat_tolerance,
  )
}

///|
/// Samples an animation clip on a `V6NormalizedAsset` at `time_sec`, delegating to
/// the canonical pose sampler.
pub fn sample_normalized_clip_v6(
  asset : V6NormalizedAsset,
  clip_id : String,
  time_sec : Float,
) -> Result[Array[V4SampledNodePose], V4GlbError] {
  sample_normalized_clip(asset.to_v4_asset(), clip_id, time_sec)
}

///|
fn slice_bytes_checked(src : Bytes, start : Int, len : Int) -> Bytes {
  if len <= 0 {
    return Bytes::from_array([])
  }
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[start + i]
  }
  Bytes::from_array(out)
}

///|
fn pack_f32_array_le(vals : Array[Float]) -> Bytes {
  let n = vals.length()
  if n == 0 {
    return Bytes::from_array([])
  }
  let out = FixedArray::make(n * 4, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let bits = clean_zero_f32(vals[i]).reinterpret_as_uint()
    let off = i * 4
    out[off] = (bits & 0xFFU).to_byte()
    out[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
    out[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
    out[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn pack_u16_array_le(vals : Array[Int]) -> Bytes {
  let n = vals.length()
  if n == 0 {
    return Bytes::from_array([])
  }
  let out = FixedArray::make(n * 2, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let v = vals[i] & 0xFFFF
    let off = i * 2
    out[off] = (v & 0xFF).to_byte()
    out[off + 1] = ((v >> 8) & 0xFF).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn pack_u32_array_le(vals : Array[Int]) -> Bytes {
  let n = vals.length()
  if n == 0 {
    return Bytes::from_array([])
  }
  let out = FixedArray::make(n * 4, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let bits = vals[i].reinterpret_as_uint()
    let off = i * 4
    out[off] = (bits & 0xFFU).to_byte()
    out[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
    out[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
    out[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn v4_interpolation_as_str(interp : V4Interpolation) -> String {
  match interp {
    V4Interpolation::Step => "STEP"
    V4Interpolation::Linear => "LINEAR"
    V4Interpolation::CubicSpline => "CUBICSPLINE"
  }
}

///|
fn v4_anim_path_as_str(path : V4AnimPath) -> String {
  match path {
    V4AnimPath::Translation => "translation"
    V4AnimPath::Rotation => "rotation"
    V4AnimPath::Scale => "scale"
    V4AnimPath::Weights => "weights"
  }
}

///|
/// Exports the complete canonical decoded asset payload (decompressed Meshopt and raw
/// bufferViews, sparse-applied and non-indexed-materialized primitive typed arrays and
/// little-endian byte buffers, node TRS/4x4 matrices/instancing, skin inverseBindMatrices,
/// animation sampler timelines/values, and resolved image byte slices) so `v6_bridge`
/// and runtime GPU upload consume the exact MoonBit-admitted buffers without re-parsing
/// raw GLB bytes (`SWB6-073`, `SWB6-074`, `SWB6-079`).
pub fn extract_v6_decoded_payload(asset : V6NormalizedAsset) -> V6DecodedPayload {
  let decoded_meshes : Array[V6DecodedMesh] = Array(
    capacity=asset.meshes.length(),
  )
  for m in asset.meshes {
    let decoded_prims : Array[V6DecodedPrimitive] = Array(
      capacity=m.primitives.length(),
    )
    for p in m.primitives {
      let decoded_morphs : Array[V6DecodedMorphTarget] = Array(
        capacity=p.morph_targets.length(),
      )
      for mt in p.morph_targets {
        decoded_morphs.push({
          position_deltas: mt.position_deltas,
          normal_deltas: mt.normal_deltas,
          tangent_deltas: mt.tangent_deltas,
          position_deltas_f32_le: pack_f32_array_le(mt.position_deltas),
          normal_deltas_f32_le: pack_f32_array_le(mt.normal_deltas),
          tangent_deltas_f32_le: pack_f32_array_le(mt.tangent_deltas),
        })
      }
      decoded_prims.push({
        vertex_count: p.vertex_count,
        index_count: p.index_count,
        triangle_count: p.triangle_count,
        is_indexed: p.is_indexed,
        material_index: p.material_index,
        mode: p.mode,
        is_skinned: p.is_skinned,
        bounds_min: p.bounds_min,
        bounds_max: p.bounds_max,
        positions: p.positions,
        normals: p.normals,
        tangents: p.tangents,
        uv0: p.texcoords,
        uv1: p.texcoords_1,
        color0: p.colors,
        joints0: p.joints,
        weights0: p.weights,
        indices: p.indices,
        positions_f32_le: pack_f32_array_le(p.positions),
        normals_f32_le: pack_f32_array_le(p.normals),
        tangents_f32_le: pack_f32_array_le(p.tangents),
        uv0_f32_le: pack_f32_array_le(p.texcoords),
        uv1_f32_le: pack_f32_array_le(p.texcoords_1),
        color0_f32_le: pack_f32_array_le(p.colors),
        joints0_u16_le: pack_u16_array_le(p.joints),
        weights0_f32_le: pack_f32_array_le(p.weights),
        indices_u32_le: pack_u32_array_le(p.indices),
        morph_targets: decoded_morphs,
      })
    }
    decoded_meshes.push({
      name: m.name,
      default_morph_weights: m.default_morph_weights,
      default_morph_weights_f32_le: pack_f32_array_le(m.default_morph_weights),
      primitives: decoded_prims,
    })
  }

  let decoded_nodes : Array[V6DecodedNode] = Array(
    capacity=asset.nodes.length(),
  )
  for n in asset.nodes {
    let (instance_count, instance_transforms, instance_matrices_f32_le) = match
      n.gpu_instancing {
      None => (0, [], Bytes::from_array([]))
      Some(gi) => {
        let flat_mats : Array[Float] = Array(capacity=gi.instance_count * 16)
        for trs in gi.transforms {
          let mat = v6_trs_to_mat4(trs)
          for k = 0; k < mat.length(); k = k + 1 {
            flat_mats.push(mat[k])
          }
        }
        (gi.instance_count, gi.transforms, pack_f32_array_le(flat_mats))
      }
    }
    decoded_nodes.push({
      index: n.index,
      name: n.name,
      parent: n.parent,
      children: n.children,
      mesh: n.mesh,
      skin: n.skin,
      light: n.light,
      has_explicit_matrix: n.has_explicit_matrix,
      trs: n.trs,
      matrix: n.local_matrix,
      matrix_f32_le: pack_f32_array_le(n.local_matrix),
      morph_weights: n.morph_weights,
      instance_count,
      instance_transforms,
      instance_matrices_f32_le,
    })
  }

  let decoded_skins : Array[V6DecodedSkin] = Array(
    capacity=asset.skins.length(),
  )
  for s in asset.skins {
    decoded_skins.push({
      name: s.name,
      skeleton: s.skeleton,
      joints: s.joints,
      inverse_bind_matrices: s.inverse_bind_matrices,
      inverse_bind_matrices_f32_le: pack_f32_array_le(s.inverse_bind_matrices),
    })
  }

  let decoded_animations : Array[V6DecodedAnimation] = Array(
    capacity=asset.clips.length(),
  )
  for clip in asset.clips {
    let decoded_samplers : Array[V6DecodedAnimSampler] = Array(
      capacity=clip.samplers.length(),
    )
    for smp in clip.samplers {
      decoded_samplers.push({
        interpolation: smp.interpolation,
        interpolation_str: v4_interpolation_as_str(smp.interpolation),
        stride_floats: smp.stride_floats,
        input_times: smp.timestamps,
        input_times_f32_le: pack_f32_array_le(smp.timestamps),
        output_values: smp.values,
        output_values_f32_le: pack_f32_array_le(smp.values),
      })
    }
    let decoded_channels : Array[V6DecodedAnimChannel] = Array(
      capacity=clip.channels.length(),
    )
    for ch in clip.channels {
      decoded_channels.push({
        sampler_index: ch.sampler_index,
        target_node: ch.target_node,
        path: ch.path,
        path_str: v4_anim_path_as_str(ch.path),
      })
    }
    decoded_animations.push({
      clip_id: clip.clip_id,
      gltf_index: clip.gltf_index,
      duration_sec: clip.duration_sec,
      samplers: decoded_samplers,
      channels: decoded_channels,
    })
  }

  let decoded_images : Array[V6DecodedImage] = Array(
    capacity=asset.images.length(),
  )
  for img in asset.images {
    decoded_images.push({
      index: img.index,
      name: img.name,
      mime_type: img.mime_type,
      uri: img.uri,
      buffer_view: img.buffer_view,
      byte_length: img.byte_length,
      data: img.data,
    })
  }

  {
    canonical_digest: asset.canonical_digest,
    artifact_digest: asset.artifact_digest,
    root_nodes: asset.root_nodes,
    topological_order: asset.topological_order,
    buffer_views: asset.buffer_views,
    meshes: decoded_meshes,
    nodes: decoded_nodes,
    skins: decoded_skins,
    animations: decoded_animations,
    images: decoded_images,
  }
}

///|
/// Convenience method returning the canonical decoded payload for `self` (`SWB6-073`, `SWB6-074`).
pub fn V6NormalizedAsset::decoded_payload(
  self : V6NormalizedAsset,
) -> V6DecodedPayload {
  extract_v6_decoded_payload(self)
}
