///|
/// Pure-MoonBit rigid-part glTF rig binding & zero-allocation pose composition
/// (`SC3-D-005`, `SWB3-018`, `SWB3-077`, `#269` `GLTF-MOONBIT-BLUEPRINT.md`).

///|
/// Maximum parts per rigid creature/prop rig (largest asset `astrolabe_custodian` has 11 parts).
pub const MAX_RIG_PARTS : Int = 16

///|
const RIG_DEG_TO_RAD : Double = 0.017453292519943295

///|
/// Bound mapping from `@entities.PartsManifest` part index -> GLB node index & mesh index (`-1` for `pivot_only` sockets).
pub(all) struct BoundRig {
  asset_id : String
  part_count : Int
  part_node_indices : FixedArray[Int]
  part_mesh_indices : FixedArray[Int]
  part_parents : FixedArray[Int]
  part_pivot_only : FixedArray[Bool]
}

///|
/// Pre-allocated fixed-capacity scratch buffers for zero-allocation hierarchical pose evaluation (`SWB3-018`).
pub struct RigPoseScratch {
  local_mats : FixedArray[Double]
  world_mats : FixedArray[Double]
  computed : FixedArray[Bool]
}

///|
pub fn RigPoseScratch::new() -> RigPoseScratch {
  {
    local_mats: FixedArray::make(MAX_RIG_PARTS * 16, 0.0),
    world_mats: FixedArray::make(MAX_RIG_PARTS * 16, 0.0),
    computed: FixedArray::make(MAX_RIG_PARTS, false),
  }
}

///|
/// Binds a parsed `@webgl2.GlbAsset` against `@entities.PartsManifest`, validating part names,
/// parent links, `rest_offset` parity (`<= 1e-4`), and `pivot_only` sockets (`SWB3-077`).
pub fn bind_rig_manifest(
  asset : @webgl2.GlbAsset,
  manifest : @entities.PartsManifest,
  pivot_only_parts? : Array[String] = [],
) -> Result[BoundRig, @webgl2.GlbError] {
  let n = manifest.parts.length()
  if n <= 0 || n > MAX_RIG_PARTS {
    return Err(
      @webgl2.GlbError::RigMismatch(
        "\{manifest.asset_id}: part count \{n} outside 1..\{MAX_RIG_PARTS}",
      ),
    )
  }
  let specs : Array[@webgl2.GlbRigPartSpec] = []
  for i = 0; i < n; i = i + 1 {
    let p = manifest.parts[i]
    let parent_name = if p.parent < 0 {
      "root"
    } else if p.parent < n {
      manifest.parts[p.parent].name
    } else {
      return Err(
        @webgl2.GlbError::RigMismatch(
          "\{manifest.asset_id}.\{p.name}: invalid parent index \{p.parent}",
        ),
      )
    }
    let mut is_pivot = false
    for pn in pivot_only_parts {
      if pn == p.name {
        is_pivot = true
        break
      }
    }
    specs.push({
      name: p.name,
      parent: parent_name,
      rest_offset: (
        Float::from_double(p.rest_x),
        Float::from_double(p.rest_y),
        Float::from_double(p.rest_z),
      ),
      pivot_only: is_pivot,
    })
  }

  let mapped = match
    @webgl2.validate_rig_nodes(asset, manifest.asset_id, specs) {
    Ok(m) => m
    Err(e) => return Err(e)
  }

  let part_node_indices = FixedArray::make(MAX_RIG_PARTS, -1)
  let part_mesh_indices = FixedArray::make(MAX_RIG_PARTS, -1)
  let part_parents = FixedArray::make(MAX_RIG_PARTS, -1)
  let part_pivot_only = FixedArray::make(MAX_RIG_PARTS, false)

  for i = 0; i < n; i = i + 1 {
    let ni = mapped[i]
    part_node_indices[i] = ni
    part_mesh_indices[i] = asset.nodes[ni].mesh
    part_parents[i] = manifest.parts[i].parent
    part_pivot_only[i] = specs[i].pivot_only || asset.nodes[ni].mesh < 0
  }

  Ok({
    asset_id: manifest.asset_id,
    part_count: n,
    part_node_indices,
    part_mesh_indices,
    part_parents,
    part_pivot_only,
  })
}

///|
fn write_trs_into(
  buf : FixedArray[Double],
  base : Int,
  tx : Double,
  ty : Double,
  tz : Double,
  pitch_deg : Double,
  yaw_deg : Double,
  roll_deg : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Unit {
  let rx = pitch_deg * RIG_DEG_TO_RAD
  let ry = yaw_deg * RIG_DEG_TO_RAD
  let rz = roll_deg * RIG_DEG_TO_RAD
  let cx = @math.cos(rx)
  let s_x = @math.sin(rx)
  let cy = @math.cos(ry)
  let s_y = @math.sin(ry)
  let cz = @math.cos(rz)
  let s_z = @math.sin(rz)

  let r00 = cz * cy
  let r01 = cz * s_y * s_x - s_z * cx
  let r02 = cz * s_y * cx + s_z * s_x
  let r10 = s_z * cy
  let r11 = s_z * s_y * s_x + cz * cx
  let r12 = s_z * s_y * cx - cz * s_x
  let r20 = -s_y
  let r21 = cy * s_x
  let r22 = cy * cx

  buf[base + 0] = r00 * sx
  buf[base + 1] = r10 * sx
  buf[base + 2] = r20 * sx
  buf[base + 3] = 0.0
  buf[base + 4] = r01 * sy
  buf[base + 5] = r11 * sy
  buf[base + 6] = r21 * sy
  buf[base + 7] = 0.0
  buf[base + 8] = r02 * sz
  buf[base + 9] = r12 * sz
  buf[base + 10] = r22 * sz
  buf[base + 11] = 0.0
  buf[base + 12] = tx
  buf[base + 13] = ty
  buf[base + 14] = tz
  buf[base + 15] = 1.0
}

///|
fn mul_mat4_into(
  dst : FixedArray[Double],
  dst_base : Int,
  a : FixedArray[Double],
  a_base : Int,
  b : FixedArray[Double],
  b_base : Int,
) -> Unit {
  for col = 0; col < 4; col = col + 1 {
    for row = 0; row < 4; row = row + 1 {
      let mut sum = 0.0
      for k = 0; k < 4; k = k + 1 {
        sum = sum + a[a_base + k * 4 + row] * b[b_base + col * 4 + k]
      }
      dst[dst_base + col * 4 + row] = sum
    }
  }
}

///|
fn lerp_d(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
fn sample_part_trs_noalloc(
  clip : @entities.ClipDef,
  part_idx : Int,
  frame : Int,
) -> (Double, Double, Double, Double, Double, Double, Double, Double, Double) {
  let mut before_f = -1
  let mut before_i = -1
  let mut after_f = 2147483647
  let mut after_i = -1

  for i = 0; i < clip.keyframes.length(); i = i + 1 {
    let (kf, pose) = clip.keyframes[i]
    if pose.part_index != part_idx {
      continue
    }
    if kf <= frame && kf >= before_f {
      before_f = kf
      before_i = i
    }
    if kf > frame && kf < after_f {
      after_f = kf
      after_i = i
    }
  }

  if before_i >= 0 && after_i >= 0 {
    let (_, a) = clip.keyframes[before_i]
    let (_, b) = clip.keyframes[after_i]
    let span = (after_f - before_f).to_double()
    let t = if span > 0.0 { (frame - before_f).to_double() / span } else { 0.0 }
    (
      lerp_d(a.tx, b.tx, t),
      lerp_d(a.ty, b.ty, t),
      lerp_d(a.tz, b.tz, t),
      lerp_d(a.pitch_deg, b.pitch_deg, t),
      lerp_d(a.yaw_deg, b.yaw_deg, t),
      lerp_d(a.roll_deg, b.roll_deg, t),
      lerp_d(a.sx, b.sx, t),
      lerp_d(a.sy, b.sy, t),
      lerp_d(a.sz, b.sz, t),
    )
  } else if before_i >= 0 {
    let (_, a) = clip.keyframes[before_i]
    (a.tx, a.ty, a.tz, a.pitch_deg, a.yaw_deg, a.roll_deg, a.sx, a.sy, a.sz)
  } else if after_i >= 0 {
    let (_, b) = clip.keyframes[after_i]
    (b.tx, b.ty, b.tz, b.pitch_deg, b.yaw_deg, b.roll_deg, b.sx, b.sy, b.sz)
  } else {
    (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
  }
}

///|
/// Zero-allocation in-place hierarchical rig pose composition into `scratch` (`SC3-D-005`, `SWB3-018`).
/// Matches `@entities.compose_pose` exactly while allocating zero heap arrays/structs per frame.
pub fn compose_pose_into(
  manifest : @entities.PartsManifest,
  clip_index : Int,
  frame : Int,
  scratch : RigPoseScratch,
) -> Result[Int, @entities.RigError] {
  let n = manifest.parts.length()
  if n > MAX_RIG_PARTS {
    return Err(@entities.RigError::TooManyParts(n, MAX_RIG_PARTS))
  }
  if clip_index < 0 || clip_index >= manifest.clips.length() {
    return Err(@entities.RigError::UnknownClip("clip[\{clip_index}]"))
  }
  let clip = manifest.clips[clip_index]
  if clip.frame_count <= 0 ||
    frame < 0 ||
    (!clip.looping && frame >= clip.frame_count) {
    return Err(@entities.RigError::InvalidFrame(frame, clip.frame_count))
  }
  let f = if clip.looping { frame % clip.frame_count } else { frame }

  for i = 0; i < n; i = i + 1 {
    let p = manifest.parts[i]
    let (tx, ty, tz, pitch, yaw, roll, sx, sy, sz) = sample_part_trs_noalloc(
      clip, i, f,
    )
    write_trs_into(
      scratch.local_mats,
      i * 16,
      p.rest_x + tx,
      p.rest_y + ty,
      p.rest_z + tz,
      pitch,
      yaw,
      roll,
      sx,
      sy,
      sz,
    )
    scratch.computed[i] = false
  }

  // Iterative parent-first resolution (at most n passes, zero recursion/allocs)
  let mut remaining = n
  for _pass = 0; _pass < n; _pass = _pass + 1 {
    if remaining == 0 {
      break
    }
    let mut progressed = false
    for i = 0; i < n; i = i + 1 {
      if scratch.computed[i] {
        continue
      }
      let parent = manifest.parts[i].parent
      if parent < 0 {
        let base = i * 16
        for k = 0; k < 16; k = k + 1 {
          scratch.world_mats[base + k] = scratch.local_mats[base + k]
        }
        scratch.computed[i] = true
        remaining = remaining - 1
        progressed = true
      } else if parent < n && scratch.computed[parent] {
        mul_mat4_into(
          scratch.world_mats,
          i * 16,
          scratch.world_mats,
          parent * 16,
          scratch.local_mats,
          i * 16,
        )
        scratch.computed[i] = true
        remaining = remaining - 1
        progressed = true
      }
    }
    if !progressed {
      return Err(@entities.RigError::CycleDetected(0))
    }
  }
  Ok(n)
}

///|
/// Reads the composed world translation `(x, y, z)` of `part_idx` from `scratch`.
pub fn RigPoseScratch::part_translation(
  self : RigPoseScratch,
  part_idx : Int,
) -> (Double, Double, Double) {
  let b = part_idx * 16
  (self.world_mats[b + 12], self.world_mats[b + 13], self.world_mats[b + 14])
}

///|
/// Packs part `part_idx`'s 16-float (`64 B`) column-major `mat4` into `dst` at `dst_off` (little-endian `f32`).
pub fn RigPoseScratch::pack_part_mat4_le(
  self : RigPoseScratch,
  part_idx : Int,
  dst : @webgl2.FrameScratch,
  dst_off : Int,
) -> Result[Unit, @webgl2.GlError] {
  let b = part_idx * 16
  for k = 0; k < 16; k = k + 1 {
    match dst.write_f32_le(dst_off + k * 4, Float::from_double(self.world_mats[b + k])) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(())
}
