///|
/// Synchronized round-trip pose & silhouette verifier (`SWB4-244`).
///
/// Compares paired Blender reference and browser runtime captures at the exact same
/// rational clock `(scene_revision, artifact_digest, clip_id, frame_num / rate_den)`.
///
/// Hard invariants:
/// - Rejects mismatched pairing (revision, digest, clip, or rational time) BEFORE any
///   joint or silhouette comparison.
/// - Reports joint position error (meters) and quaternion orientation error (radians).
/// - Reports silhouette IoU, edge chamfer (px), and bounding-box delta (px) with
///   renderer-specific shading (`shading_tag`) explicitly excluded.

///|
fn abs_f64(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
fn max_f64(a : Double, b : Double) -> Double {
  if a >= b {
    a
  } else {
    b
  }
}

///|
fn joint_position_distance(a : JointSample, b : JointSample) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  let dz = a.z - b.z
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
fn normalize_quat(
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
) -> (Double, Double, Double, Double) {
  let len = (qx * qx + qy * qy + qz * qz + qw * qw).sqrt()
  if len <= 1.0e-12 {
    (0.0, 0.0, 0.0, 1.0)
  } else {
    (qx / len, qy / len, qz / len, qw / len)
  }
}

///|
fn joint_rotation_angle_rad(a : JointSample, b : JointSample) -> Double {
  let (ax, ay, az, aw) = normalize_quat(a.qx, a.qy, a.qz, a.qw)
  let (bx, by, bz, bw) = normalize_quat(b.qx, b.qy, b.qz, b.qw)
  let mut dot = abs_f64(ax * bx + ay * by + az * bz + aw * bw)
  if dot > 1.0 {
    dot = 1.0
  }
  2.0 * @math.acos(dot)
}

///|
fn find_joint_by_name(joints : Array[JointSample], name : String) -> JointSample? {
  for j in joints {
    if j.name == name {
      return Some(j)
    }
  }
  None
}

///|
/// Verifies pairing identity first, then compares joint transforms and silhouette metrics.
/// Renderer-specific shading (`shading_tag`) is explicitly excluded from the silhouette comparator.
pub fn compare_round_trip(
  blender : CaptureSample,
  browser : CaptureSample,
  tol : RoundTripTolerances,
) -> Result[RoundTripReceipt, RoundTripError] {
  // 1. Capture source role check
  if blender.source_kind != BlenderReference {
    return Err(
      InvalidCaptureSourceOrder("first sample must be BlenderReference"),
    )
  }
  if browser.source_kind != BrowserRuntime {
    return Err(InvalidCaptureSourceOrder("second sample must be BrowserRuntime"))
  }

  // 2. Rational clock validity check
  if !blender.identity.clock.is_valid() {
    return Err(InvalidRationalClock("blender rational clock is invalid"))
  }
  if !browser.identity.clock.is_valid() {
    return Err(InvalidRationalClock("browser rational clock is invalid"))
  }

  // 3. Pairing identity gate BEFORE any geometric or visual comparison (SWB4-244 negative control)
  if blender.identity.scene_revision != browser.identity.scene_revision {
    return Err(
      PairingMismatch(
        "scene_revision mismatch: blender=" +
        blender.identity.scene_revision.to_string() + ", browser=" +
        browser.identity.scene_revision.to_string(),
      ),
    )
  }
  if blender.identity.artifact_digest != browser.identity.artifact_digest {
    return Err(
      PairingMismatch(
        "artifact_digest mismatch: blender=" + blender.identity.artifact_digest +
        ", browser=" + browser.identity.artifact_digest,
      ),
    )
  }
  if blender.identity.clip_id != browser.identity.clip_id {
    return Err(
      PairingMismatch(
        "clip_id mismatch: blender=" + blender.identity.clip_id + ", browser=" +
        browser.identity.clip_id,
      ),
    )
  }
  if !blender.identity.clock.equals_rational(browser.identity.clock) {
    return Err(
      PairingMismatch(
        "rational clock mismatch: blender=" +
        blender.identity.clock.frame_num.to_string() + "/" +
        blender.identity.clock.rate_den.to_string() + ", browser=" +
        browser.identity.clock.frame_num.to_string() + "/" +
        browser.identity.clock.rate_den.to_string(),
      ),
    )
  }

  // 4. Joint set & pose comparison (meters and radians)
  if blender.joints.length() == 0 ||
    blender.joints.length() != browser.joints.length() {
    return Err(
      JointSetMismatch(
        "joint count mismatch: blender=" + blender.joints.length().to_string() +
        ", browser=" + browser.joints.length().to_string(),
      ),
    )
  }

  let diffs : Array[JointDiff] = []
  let mut max_pos_err = 0.0
  let mut max_rot_err = 0.0
  let mut worst_joint = ""

  for bj in blender.joints {
    let rj = match find_joint_by_name(browser.joints, bj.name) {
      Some(found) => found
      None =>
        return Err(
          JointSetMismatch("browser capture missing joint: " + bj.name),
        )
    }
    let pos_err = joint_position_distance(bj, rj)
    let rot_err = joint_rotation_angle_rad(bj, rj)
    diffs.push({ name: bj.name, pos_err_m: pos_err, rot_err_rad: rot_err })
    if pos_err > max_pos_err {
      max_pos_err = pos_err
      worst_joint = bj.name
    }
    if rot_err > max_rot_err {
      max_rot_err = rot_err
      if worst_joint == "" {
        worst_joint = bj.name
      }
    }
  }

  // 5. Silhouette metrics comparison (shading explicitly excluded)
  let bs = blender.silhouette
  let rs = browser.silhouette
  let bbox_delta = max_f64(
    max_f64(abs_f64(bs.bbox_min_x - rs.bbox_min_x), abs_f64(bs.bbox_min_y - rs.bbox_min_y)),
    max_f64(abs_f64(bs.bbox_max_x - rs.bbox_max_x), abs_f64(bs.bbox_max_y - rs.bbox_max_y)),
  )
  let iou = rs.iou_against_reference
  let chamfer = rs.edge_chamfer_px

  let failure_reasons : Array[String] = []
  if max_pos_err > tol.max_joint_pos_err_m {
    failure_reasons.push(
      "joint_pos_err_exceeded:" + worst_joint + ":" + max_pos_err.to_string(),
    )
  }
  if max_rot_err > tol.max_joint_rot_err_rad {
    failure_reasons.push(
      "joint_rot_err_exceeded:" + worst_joint + ":" + max_rot_err.to_string(),
    )
  }
  if iou < tol.min_silhouette_iou {
    failure_reasons.push("silhouette_iou_below_threshold:" + iou.to_string())
  }
  if chamfer > tol.max_silhouette_chamfer_px {
    failure_reasons.push(
      "silhouette_chamfer_exceeded:" + chamfer.to_string(),
    )
  }
  if bbox_delta > tol.max_bbox_delta_px {
    failure_reasons.push("silhouette_bbox_delta_exceeded:" + bbox_delta.to_string())
  }

  let verdict : EvidenceVerdict = if failure_reasons.length() == 0 {
    Passed
  } else {
    Failed
  }

  Ok({
    identity: blender.identity,
    blender_capture_digest: blender.capture_digest,
    browser_capture_digest: browser.capture_digest,
    tolerances: tol,
    joint_diffs: diffs,
    max_joint_pos_err_m: max_pos_err,
    max_joint_rot_err_rad: max_rot_err,
    worst_joint_name: worst_joint,
    silhouette_iou: iou,
    silhouette_chamfer_px: chamfer,
    silhouette_bbox_delta_px: bbox_delta,
    shading_excluded: true,
    verdict,
    failure_reasons,
  })
}
