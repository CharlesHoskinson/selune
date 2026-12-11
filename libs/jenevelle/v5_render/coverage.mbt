///|
/// `SWB5-004` Material coverage (`OPAQUE`, `MASK`, `BLEND`) and sidedness
/// (`singleSided` back-face cull vs `doubleSided` with fragment normal/tangent flip)
/// admission, depth-write policy, stable back-to-front blend sorting with ID tie-break,
/// and negative-control defect detection.

///|
#derive(Eq, Debug)
pub(all) enum AlphaMode {
  Opaque
  Mask
  Blend
}

///|
pub fn AlphaMode::label(self : AlphaMode) -> String {
  match self {
    Opaque => "OPAQUE"
    Mask => "MASK"
    Blend => "BLEND"
  }
}

///|
pub fn AlphaMode::abi_code(self : AlphaMode) -> UInt {
  match self {
    Opaque => 0U
    Mask => 1U
    Blend => 2U
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CullMode {
  Back
  None
}

///|
#derive(Eq, Debug)
pub(all) enum RenderPassBucket {
  OpaqueMaskedPass
  TransmissiveBlendPass
}

///|
#derive(Eq, Debug)
pub(all) enum BlendPath {
  NoBlend
  StraightSourceIntoLinear
}

///|
#derive(Eq, Debug)
pub(all) struct PrimitiveCoverageRequest {
  primitive_id : Int
  alpha_mode : AlphaMode
  alpha_cutoff : Double
  double_sided : Bool
  has_transmission : Bool
  view_depth : Double
}

///|
#derive(Eq, Debug)
pub(all) struct AssignedCoveragePolicy {
  primitive_id : Int
  alpha_mode : AlphaMode
  pass_bucket : RenderPassBucket
  depth_test : Bool
  depth_write : Bool
  cull_mode : CullMode
  flip_backface_normal_and_tangent : Bool
  discard_below_cutoff : Bool
  alpha_cutoff : Double
  blend_path : BlendPath
  view_depth : Double
}

///|
#derive(Eq, Debug)
pub(all) enum CoverageError {
  NegativePrimitiveId(Int)
  NonFiniteAlphaCutoff(Double)
  AlphaCutoffOutOfRange(Double)
  NonFiniteViewDepth(Double)
}

///|
fn is_finite_double(x : Double) -> Bool {
  x == x && x != 1.0 / 0.0 && x != -1.0 / 0.0
}

///|
/// Assigns the profiled `SWB5-004` coverage, depth-write, blend-path, and
/// sidedness policy for a primitive before draw admission.
pub fn admit_primitive_coverage(
  req : PrimitiveCoverageRequest,
) -> Result[AssignedCoveragePolicy, CoverageError] {
  if req.primitive_id < 0 {
    return Err(NegativePrimitiveId(req.primitive_id))
  }
  if !is_finite_double(req.alpha_cutoff) {
    return Err(NonFiniteAlphaCutoff(req.alpha_cutoff))
  }
  if req.alpha_cutoff < 0.0 || req.alpha_cutoff > 1.0 {
    return Err(AlphaCutoffOutOfRange(req.alpha_cutoff))
  }
  if !is_finite_double(req.view_depth) {
    return Err(NonFiniteViewDepth(req.view_depth))
  }
  let cull_mode : CullMode = if req.double_sided { None } else { Back }
  let flip_backface = req.double_sided
  match req.alpha_mode {
    Opaque =>
      if req.has_transmission {
        Ok({
          primitive_id: req.primitive_id,
          alpha_mode: Opaque,
          pass_bucket: TransmissiveBlendPass,
          depth_test: true,
          depth_write: false,
          cull_mode,
          flip_backface_normal_and_tangent: flip_backface,
          discard_below_cutoff: false,
          alpha_cutoff: req.alpha_cutoff,
          blend_path: StraightSourceIntoLinear,
          view_depth: req.view_depth,
        })
      } else {
        Ok({
          primitive_id: req.primitive_id,
          alpha_mode: Opaque,
          pass_bucket: OpaqueMaskedPass,
          depth_test: true,
          depth_write: true,
          cull_mode,
          flip_backface_normal_and_tangent: flip_backface,
          discard_below_cutoff: false,
          alpha_cutoff: req.alpha_cutoff,
          blend_path: NoBlend,
          view_depth: req.view_depth,
        })
      }
    Mask =>
      Ok({
        primitive_id: req.primitive_id,
        alpha_mode: Mask,
        pass_bucket: OpaqueMaskedPass,
        depth_test: true,
        depth_write: true,
        cull_mode,
        flip_backface_normal_and_tangent: flip_backface,
        discard_below_cutoff: true,
        alpha_cutoff: req.alpha_cutoff,
        blend_path: NoBlend,
        view_depth: req.view_depth,
      })
    Blend =>
      Ok({
        primitive_id: req.primitive_id,
        alpha_mode: Blend,
        pass_bucket: TransmissiveBlendPass,
        depth_test: true,
        depth_write: false,
        cull_mode,
        flip_backface_normal_and_tangent: flip_backface,
        discard_below_cutoff: false,
        alpha_cutoff: req.alpha_cutoff,
        blend_path: StraightSourceIntoLinear,
        view_depth: req.view_depth,
      })
  }
}

///|
/// Evaluates `MASK` fragment survival (`alpha >= alpha_cutoff`).
/// Fragments strictly below `alpha_cutoff` are discarded and must NOT write depth.
pub fn evaluate_mask_fragment_survives(
  alpha : Double,
  alpha_cutoff : Double,
) -> Bool {
  is_finite_double(alpha) &&
  is_finite_double(alpha_cutoff) &&
  alpha >= alpha_cutoff
}

///|
/// Evaluates single-sided culling vs double-sided back-face normal/tangent flip
/// for a viewing side. Returns `None` when a single-sided back-face is culled,
/// `Some(-normal_z)` for a double-sided back-face, and `Some(normal_z)` for front faces.
pub fn evaluate_sided_normal_z(
  normal_z : Double,
  front_facing : Bool,
  double_sided : Bool,
) -> Double? {
  if !is_finite_double(normal_z) {
    return None
  }
  if !front_facing {
    if double_sided {
      Some(-normal_z)
    } else {
      None
    }
  } else {
    Some(normal_z)
  }
}

///|
/// Partitions and orders admitted primitives into:
/// - `opaque_masked`: deterministic `primitive_id` ascending order
/// - `transmissive_blend`: stable back-to-front (`view_depth` descending),
///   with `primitive_id` ascending tie-break.
pub fn plan_coverage_draw_order(
  requests : Array[PrimitiveCoverageRequest],
) -> Result[(Array[AssignedCoveragePolicy], Array[AssignedCoveragePolicy]), CoverageError] {
  let opaque_masked : Array[AssignedCoveragePolicy] = []
  let blend : Array[AssignedCoveragePolicy] = []
  for i = 0; i < requests.length(); i = i + 1 {
    match admit_primitive_coverage(requests[i]) {
      Err(e) => return Err(e)
      Ok(policy) =>
        match policy.pass_bucket {
          OpaqueMaskedPass => opaque_masked.push(policy)
          TransmissiveBlendPass => blend.push(policy)
        }
    }
  }
  // Stable insertion sort for opaque/masked by primitive_id ascending
  for i = 1; i < opaque_masked.length(); i = i + 1 {
    let key = opaque_masked[i]
    let mut j = i - 1
    while j >= 0 && opaque_masked[j].primitive_id > key.primitive_id {
      opaque_masked[j + 1] = opaque_masked[j]
      j = j - 1
    }
    opaque_masked[j + 1] = key
  }
  // Stable insertion sort for blend/transmissive back-to-front (view_depth descending),
  // tie-broken by primitive_id ascending.
  for i = 1; i < blend.length(); i = i + 1 {
    let key = blend[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            blend[j].view_depth < key.view_depth ||
            (
              blend[j].view_depth == key.view_depth &&
              blend[j].primitive_id > key.primitive_id
            )
          ) {
      blend[j + 1] = blend[j]
      j = j - 1
    }
    blend[j + 1] = key
  }
  Ok((opaque_masked, blend))
}

///|
/// `SWB5-004` negative-control verifier: detects masked depth written below
/// `alpha_cutoff`, `BLEND` assigned into the opaque depth pass or writing depth,
/// or opaque/masked draws missing depth test/write.
pub fn validate_coverage_observation(
  policy : AssignedCoveragePolicy,
  fragment_alpha : Double,
  wrote_depth : Bool,
) -> Result[Unit, String] {
  match policy.alpha_mode {
    Blend => {
      if policy.pass_bucket == OpaqueMaskedPass {
        return Err("blend_written_into_opaque_depth_pass")
      }
      if policy.depth_write || wrote_depth {
        return Err("blend_depth_write_forbidden")
      }
      if !policy.depth_test {
        return Err("blend_missing_depth_test")
      }
      Ok(())
    }
    Mask => {
      if policy.pass_bucket != OpaqueMaskedPass {
        return Err("mask_wrong_pass_bucket")
      }
      if !policy.depth_test || !policy.depth_write {
        return Err("mask_missing_depth_policy")
      }
      let survives = evaluate_mask_fragment_survives(
        fragment_alpha,
        policy.alpha_cutoff,
      )
      if !survives && wrote_depth {
        return Err("masked_depth_written_below_cutoff")
      }
      if survives && !wrote_depth {
        return Err("masked_surviving_fragment_skipped_depth")
      }
      Ok(())
    }
    Opaque => {
      if !policy.depth_test {
        return Err("opaque_missing_depth_test")
      }
      if policy.pass_bucket == OpaqueMaskedPass && (!policy.depth_write || !wrote_depth) {
        return Err("opaque_missing_depth_write")
      }
      if policy.pass_bucket == TransmissiveBlendPass && (policy.depth_write || wrote_depth) {
        return Err("transmissive_depth_write_forbidden")
      }
      Ok(())
    }
  }
}
