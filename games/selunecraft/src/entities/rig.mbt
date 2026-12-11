///|
/// SelûneCraft v3 rigid-part creature rig & animation clip pose composer (`SC3-D-005`).

///|
const DEG_TO_RAD : Double = 0.017453292519943295

///|
#derive(Eq, Debug)
pub(all) struct Mat4x4 {
  m : FixedArray[Double]
}

///|
pub fn Mat4x4::identity() -> Mat4x4 {
  let m = FixedArray::make(16, 0.0)
  m[0] = 1.0
  m[5] = 1.0
  m[10] = 1.0
  m[15] = 1.0
  { m, }
}

///|
/// Column-major 4x4 matrix multiplication (`self * other`).
pub fn Mat4x4::mul(self : Mat4x4, other : Mat4x4) -> Mat4x4 {
  let out = FixedArray::make(16, 0.0)
  for c in 0..<4 {
    for r in 0..<4 {
      let mut sum = 0.0
      for k in 0..<4 {
        sum = sum + self.m[k * 4 + r] * other.m[c * 4 + k]
      }
      out[c * 4 + r] = sum
    }
  }
  { m: out }
}

///|
/// Builds a column-major TRS matrix from translation `(tx, ty, tz)`, Euler angles in
/// degrees `(pitch_deg, yaw_deg, roll_deg)` (`Rz * Ry * Rx`), and scale `(sx, sy, sz)`.
pub fn Mat4x4::from_trs(
  tx : Double,
  ty : Double,
  tz : Double,
  pitch_deg : Double,
  yaw_deg : Double,
  roll_deg : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Mat4x4 {
  let rx = pitch_deg * DEG_TO_RAD
  let ry = yaw_deg * DEG_TO_RAD
  let rz = roll_deg * DEG_TO_RAD
  let cx = @math.cos(rx)
  let s_x = @math.sin(rx)
  let cy = @math.cos(ry)
  let s_y = @math.sin(ry)
  let cz = @math.cos(rz)
  let s_z = @math.sin(rz)

  // R = Rz * Ry * Rx
  let r00 = cz * cy
  let r01 = cz * s_y * s_x - s_z * cx
  let r02 = cz * s_y * cx + s_z * s_x

  let r10 = s_z * cy
  let r11 = s_z * s_y * s_x + cz * cx
  let r12 = s_z * s_y * cx - cz * s_x

  let r20 = -s_y
  let r21 = cy * s_x
  let r22 = cy * cx

  let m = FixedArray::make(16, 0.0)
  // Column 0
  m[0] = r00 * sx
  m[1] = r10 * sx
  m[2] = r20 * sx
  m[3] = 0.0
  // Column 1
  m[4] = r01 * sy
  m[5] = r11 * sy
  m[6] = r21 * sy
  m[7] = 0.0
  // Column 2
  m[8] = r02 * sz
  m[9] = r12 * sz
  m[10] = r22 * sz
  m[11] = 0.0
  // Column 3 (translation)
  m[12] = tx
  m[13] = ty
  m[14] = tz
  m[15] = 1.0
  { m, }
}

///|
pub fn Mat4x4::translation(self : Mat4x4) -> (Double, Double, Double) {
  (self.m[12], self.m[13], self.m[14])
}

///|
pub fn Mat4x4::transform_point(
  self : Mat4x4,
  x : Double,
  y : Double,
  z : Double,
) -> (Double, Double, Double) {
  let ox = self.m[0] * x + self.m[4] * y + self.m[8] * z + self.m[12]
  let oy = self.m[1] * x + self.m[5] * y + self.m[9] * z + self.m[13]
  let oz = self.m[2] * x + self.m[6] * y + self.m[10] * z + self.m[14]
  (ox, oy, oz)
}

///|
#derive(Eq, Debug)
pub(all) struct PartDef {
  name : String
  parent : Int32
  rest_x : Double
  rest_y : Double
  rest_z : Double
}

///|
#derive(Eq, Debug)
pub(all) struct KeyframePose {
  part_index : Int32
  tx : Double
  ty : Double
  tz : Double
  pitch_deg : Double
  yaw_deg : Double
  roll_deg : Double
  sx : Double
  sy : Double
  sz : Double
}

///|
#derive(Eq, Debug)
pub(all) struct ClipDef {
  name : String
  frame_count : Int32
  looping : Bool
  keyframes : Array[(Int32, KeyframePose)]
}

///|
pub(all) struct PartsManifest {
  asset_id : String
  parts : Array[PartDef]
  clips : Array[ClipDef]
  max_parts : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum RigError {
  TooManyParts(Int32, Int32)
  InvalidParent(Int32, Int32)
  CycleDetected(Int32)
  UnknownClip(String)
  InvalidFrame(Int32, Int32)
  MissingRequiredPart(String)
  MissingRequiredClip(String)
  ClipFrameCountMismatch(String, Int32, Int32)
}

///|
fn validate_hierarchy(m : PartsManifest) -> Result[Unit, RigError] {
  let n = m.parts.length()
  if m.max_parts > 0 && n > m.max_parts {
    return Err(TooManyParts(n, m.max_parts))
  }
  for i in 0..<n {
    let p = m.parts[i].parent
    if p < -1 || p >= n || p == i {
      if p == i {
        return Err(CycleDetected(i))
      }
      return Err(InvalidParent(i, p))
    }
  }
  // Cycle detection via 3-state walk (0=unvisited, 1=visiting, 2=done)
  let state = FixedArray::make(n, 0)
  for i in 0..<n {
    if state[i] != 0 {
      continue
    }
    let mut cur = i
    let trail : Array[Int32] = []
    while cur >= 0 {
      if state[cur] == 1 {
        return Err(CycleDetected(cur))
      }
      if state[cur] == 2 {
        break
      }
      state[cur] = 1
      trail.push(cur)
      cur = m.parts[cur].parent
    }
    for idx in trail {
      state[idx] = 2
    }
  }
  Ok(())
}

///|
/// Validates a rig manifest against its asset card's required parts and clip frame
/// counts (`SC3-D-005`).
pub fn validate_rig_card(
  m : PartsManifest,
  required_parts : Array[String],
  required_clips : Array[(String, Int32)],
) -> Result[Unit, RigError] {
  match validate_hierarchy(m) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  for req_part in required_parts {
    let mut found = false
    for p in m.parts {
      if p.name == req_part {
        found = true
        break
      }
    }
    if !found {
      return Err(MissingRequiredPart(req_part))
    }
  }
  for req_clip in required_clips {
    let (cname, expected_frames) = req_clip
    let mut found : ClipDef? = None
    for c in m.clips {
      if c.name == cname {
        found = Some(c)
        break
      }
    }
    match found {
      None => return Err(MissingRequiredClip(cname))
      Some(c) =>
        if c.frame_count != expected_frames {
          return Err(ClipFrameCountMismatch(cname, expected_frames, c.frame_count))
        }
    }
  }
  Ok(())
}

///|
fn lerp_f64(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
fn sample_part_pose(
  clip : ClipDef,
  part_index : Int32,
  frame : Int32,
) -> (Double, Double, Double, Double, Double, Double, Double, Double, Double) {
  let mut before_f : Int32 = -1
  let mut before_p : KeyframePose? = None
  let mut after_f : Int32 = 2147483647
  let mut after_p : KeyframePose? = None

  for entry in clip.keyframes {
    let (kf, pose) = entry
    if pose.part_index != part_index {
      continue
    }
    if kf == frame {
      return (
        pose.tx,
        pose.ty,
        pose.tz,
        pose.pitch_deg,
        pose.yaw_deg,
        pose.roll_deg,
        pose.sx,
        pose.sy,
        pose.sz,
      )
    }
    if kf < frame && kf > before_f {
      before_f = kf
      before_p = Some(pose)
    }
    if kf > frame && kf < after_f {
      after_f = kf
      after_p = Some(pose)
    }
  }

  match (before_p, after_p) {
    (Some(a), Some(b)) => {
      let span = (after_f - before_f).to_double()
      let t = if span > 0.0 { (frame - before_f).to_double() / span } else { 0.0 }
      (
        lerp_f64(a.tx, b.tx, t),
        lerp_f64(a.ty, b.ty, t),
        lerp_f64(a.tz, b.tz, t),
        lerp_f64(a.pitch_deg, b.pitch_deg, t),
        lerp_f64(a.yaw_deg, b.yaw_deg, t),
        lerp_f64(a.roll_deg, b.roll_deg, t),
        lerp_f64(a.sx, b.sx, t),
        lerp_f64(a.sy, b.sy, t),
        lerp_f64(a.sz, b.sz, t),
      )
    }
    (Some(a), None) =>
      (a.tx, a.ty, a.tz, a.pitch_deg, a.yaw_deg, a.roll_deg, a.sx, a.sy, a.sz)
    (None, Some(b)) =>
      (b.tx, b.ty, b.tz, b.pitch_deg, b.yaw_deg, b.roll_deg, b.sx, b.sy, b.sz)
    (None, None) => (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
  }
}

///|
/// Composes hierarchical parent->child world transforms for every part of `m` at
/// `(clip, frame)` (`SC3-D-005`).
pub fn compose_pose(
  m : PartsManifest,
  clip : String,
  frame : Int32,
) -> Result[Array[Mat4x4], RigError] {
  match validate_hierarchy(m) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut clip_opt : ClipDef? = None
  for c in m.clips {
    if c.name == clip {
      clip_opt = Some(c)
      break
    }
  }
  let clip_def = match clip_opt {
    Some(c) => c
    None => return Err(UnknownClip(clip))
  }
  if clip_def.frame_count <= 0 ||
    frame < 0 ||
    (!clip_def.looping && frame >= clip_def.frame_count) {
    return Err(InvalidFrame(frame, clip_def.frame_count))
  }
  let f = if clip_def.looping { frame % clip_def.frame_count } else { frame }

  let n = m.parts.length()
  let locals : Array[Mat4x4] = []
  for i in 0..<n {
    let p = m.parts[i]
    let (tx, ty, tz, pitch, yaw, roll, sx, sy, sz) = sample_part_pose(
      clip_def, i, f,
    )
    locals.push(
      Mat4x4::from_trs(
        p.rest_x + tx,
        p.rest_y + ty,
        p.rest_z + tz,
        pitch,
        yaw,
        roll,
        sx,
        sy,
        sz,
      ),
    )
  }

  let computed = FixedArray::make(n, false)
  let worlds = FixedArray::makei(n, fn(_) { Mat4x4::identity() })

  fn resolve(idx : Int32) -> Mat4x4 {
    if computed[idx] {
      return worlds[idx]
    }
    let parent = m.parts[idx].parent
    let mat = if parent < 0 {
      locals[idx]
    } else {
      resolve(parent).mul(locals[idx])
    }
    worlds[idx] = mat
    computed[idx] = true
    mat
  }

  let out : Array[Mat4x4] = []
  for i in 0..<n {
    out.push(resolve(i))
  }
  Ok(out)
}

///|
/// Canonical GlowSheep rig & clip manifest matching asset card `SC3-DA-002`
/// (8 parts, 6 clips including pitch in `graze` and roll in `death`).
pub fn glow_sheep_manifest() -> PartsManifest {
  {
    asset_id: "glowsheep",
    max_parts: 8,
    parts: [
      { name: "root", parent: -1, rest_x: 0.0, rest_y: 0.0, rest_z: 0.0 },
      { name: "body", parent: 0, rest_x: 0.0, rest_y: 0.55, rest_z: 0.0 },
      {
        name: "fleece_tips",
        parent: 1,
        rest_x: 0.0,
        rest_y: 0.12,
        rest_z: 0.0,
      },
      { name: "head", parent: 1, rest_x: 0.0, rest_y: 0.27, rest_z: 0.56 },
      { name: "leg_fl", parent: 0, rest_x: -0.22, rest_y: 0.35, rest_z: 0.30 },
      { name: "leg_fr", parent: 0, rest_x: 0.22, rest_y: 0.35, rest_z: 0.30 },
      { name: "leg_bl", parent: 0, rest_x: -0.22, rest_y: 0.35, rest_z: -0.30 },
      { name: "leg_br", parent: 0, rest_x: 0.22, rest_y: 0.35, rest_z: -0.30 },
    ],
    clips: [
      {
        name: "idle",
        frame_count: 90,
        looping: true,
        keyframes: [
          (
            0,
            {
              part_index: 1,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 0.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
          (
            45,
            {
              part_index: 1,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 0.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.02,
              sy: 1.02,
              sz: 1.02,
            },
          ),
        ],
      },
      {
        name: "walk",
        frame_count: 24,
        looping: true,
        keyframes: [
          (
            0,
            {
              part_index: 4,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 20.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
          (
            12,
            {
              part_index: 4,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: -20.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
        ],
      },
      {
        name: "graze",
        frame_count: 60,
        looping: true,
        keyframes: [
          (
            0,
            {
              part_index: 3,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 0.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
          (
            30,
            {
              part_index: 3,
              tx: 0.0,
              ty: -0.10,
              tz: 0.0,
              pitch_deg: 35.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
        ],
      },
      {
        name: "flee",
        frame_count: 16,
        looping: true,
        keyframes: [
          (
            0,
            {
              part_index: 4,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 35.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
          (
            8,
            {
              part_index: 4,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: -35.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
        ],
      },
      {
        name: "hurt",
        frame_count: 8,
        looping: false,
        keyframes: [
          (
            4,
            {
              part_index: 1,
              tx: 0.0,
              ty: 0.05,
              tz: -0.05,
              pitch_deg: -10.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
        ],
      },
      {
        name: "death",
        frame_count: 20,
        looping: false,
        keyframes: [
          (
            0,
            {
              part_index: 1,
              tx: 0.0,
              ty: 0.0,
              tz: 0.0,
              pitch_deg: 0.0,
              yaw_deg: 0.0,
              roll_deg: 0.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
          (
            19,
            {
              part_index: 1,
              tx: 0.0,
              ty: -0.20,
              tz: 0.0,
              pitch_deg: 0.0,
              yaw_deg: 0.0,
              roll_deg: 90.0,
              sx: 1.0,
              sy: 1.0,
              sz: 1.0,
            },
          ),
        ],
      },
    ],
  }
}
