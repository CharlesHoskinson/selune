///|
/// Core skinned GLB 2.0 profile decoder (`SWB4-043`) and deterministic clip sampler oracle.
/// Delegates GLB admission through the unified canonical decoder in `v6_unified.mbt`
/// under `Profile::V4Core` so core and unified v6 admission share a single audited core.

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
  match
    decode_glb_v6(
      bytes,
      profile=Profile::V4Core,
      ext_profile=profile,
      scene_revision~,
      clip_map~,
      weight_tolerance~,
      quat_tolerance~,
    ) {
    Ok(v6) => Ok(v6.to_v4_asset())
    Err(e) => Err(e)
  }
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
