///|
/// Production normal-map tangent basis compiler (`SWB5-002`, `design.md:39`).
///
/// Implements:
/// - Strict validation and Gram-Schmidt orthonormalization of supplied glTF `TANGENT`
///   vec4 attributes with handedness `w in {-1.0, +1.0}` (refusing NaN/Inf/zero-length/bad `w`).
/// - MikkTSpace-compatible fallback tangent generation using the normal texture's
///   effective UV set (honoring `KHR_texture_transform.texCoord` override) with
///   explicit mirrored-handedness UV seam vertex splitting so `+1` and `-1` UV islands
///   never cancel out.
/// - Deterministic neutral fallback tangent with an observable `DegenerateUvNeutralTangent`
///   diagnostic when primitive UVs are degenerate.
/// - Skin + model linear transform tangent/normal orthonormal basis reconstruction.

///|
/// Immutable signed orthonormal tangent frame `(N, T, B, handedness)`.
#derive(Debug, Eq)
pub(all) struct OrthonormalTangentFrame {
  normal : Vec3F32
  tangent : Vec3F32
  bitangent : Vec3F32
  handedness : TangentSign
}

///|
/// Compiled tangent output for a triangle mesh primitive (`SWB5-002`).
#derive(Debug, Eq)
pub(all) struct CompiledMeshTangents {
  source_mode : TangentSourceMode
  tangents : Array[Vec4F32]
  output_indices : Array[Int32]
  split_seam_vertices : Array[(Int32, Int32)]
  degradation_notes : Array[DegradationNote]
}

///|
fn vec3_dot(
  ax : Double,
  ay : Double,
  az : Double,
  bx : Double,
  by : Double,
  bz : Double,
) -> Double {
  ax * bx + ay * by + az * bz
}

///|
fn vec3_cross(
  ax : Double,
  ay : Double,
  az : Double,
  bx : Double,
  by : Double,
  bz : Double,
) -> (Double, Double, Double) {
  (ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx)
}

///|
fn normalize_vec3_checked(
  x : Double,
  y : Double,
  z : Double,
) -> (Double, Double, Double)? {
  if !is_finite_double(x) || !is_finite_double(y) || !is_finite_double(z) {
    return None
  }
  let len_sq = x * x + y * y + z * z
  if !is_finite_double(len_sq) || len_sq < TANGENT_MIN_LENGTH_SQ {
    return None
  }
  let inv = 1.0 / len_sq.sqrt()
  Some((x * inv, y * inv, z * inv))
}

///|
/// Builds a signed Gram-Schmidt orthonormal frame `(N, T', B = sign * cross(N, T'))`.
fn gram_schmidt_frame(
  nx : Double,
  ny : Double,
  nz : Double,
  tx : Double,
  ty : Double,
  tz : Double,
  sign : TangentSign,
) -> OrthonormalTangentFrame? {
  let (nnx, nny, nnz) = match normalize_vec3_checked(nx, ny, nz) {
    None => return None
    Some(v) => v
  }
  let d = vec3_dot(nnx, nny, nnz, tx, ty, tz)
  let ox = tx - nnx * d
  let oy = ty - nny * d
  let oz = tz - nnz * d
  let (ntx, nty, ntz) = match normalize_vec3_checked(ox, oy, oz) {
    None => return None
    Some(v) => v
  }
  let (cx, cy, cz) = vec3_cross(nnx, nny, nnz, ntx, nty, ntz)
  let s = sign.as_f32().to_double()
  Some({
    normal: Vec3F32::from_doubles(nnx, nny, nnz),
    tangent: Vec3F32::from_doubles(ntx, nty, ntz),
    bitangent: Vec3F32::from_doubles(cx * s, cy * s, cz * s),
    handedness: sign,
  })
}

///|
/// Rebuilds a signed orthonormal tangent basis after applying a 3x3 skin*model
/// linear transform `m` (row-major 9-element array `[m00, m01, m02, m10, m11, m12, m20, m21, m22]`)
/// (`design.md:39`, `SWB5-002`).
///
/// Transforms the normal by the cofactor (adjugate transpose) of `m` so non-uniform
/// scale preserves surface orthogonality, transforms tangent by `m`, adjusts handedness
/// sign if `det(m) < 0` (reflection), and re-orthonormalizes via Gram-Schmidt.
pub fn rebuild_orthonormal_basis_transformed(
  normal : Vec3F32,
  tangent : Vec4F32,
  linear_mat3x3 : FixedArray[Double],
  field_path~ : String,
) -> Result[OrthonormalTangentFrame, MaterialRefusal] {
  if linear_mat3x3.length() != 9 {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path~,
        message="Expected 9-element row-major 3x3 linear transform matrix",
      ),
    )
  }
  for i = 0; i < 9; i = i + 1 {
    if !is_finite_double(linear_mat3x3[i]) {
      return Err(
        MaterialRefusal::new(
          kind=NonFiniteNumber,
          field_path~,
          message="Non-finite entry in skin/model 3x3 transform",
        ),
      )
    }
  }
  let nx = normal.x.to_double()
  let ny = normal.y.to_double()
  let nz = normal.z.to_double()
  if !is_finite_double(nx) || !is_finite_double(ny) || !is_finite_double(nz) {
    return Err(
      MaterialRefusal::new(
        kind=NonFiniteNumber,
        field_path=field_path + ".NORMAL",
        message="Non-finite normal component",
      ),
    )
  }
  let sign0 = match
    validate_supplied_tangent(
      tangent.x.to_double(),
      tangent.y.to_double(),
      tangent.z.to_double(),
      tangent.w.to_double(),
      field_path=field_path + ".TANGENT",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let m00 = linear_mat3x3[0]
  let m01 = linear_mat3x3[1]
  let m02 = linear_mat3x3[2]
  let m10 = linear_mat3x3[3]
  let m11 = linear_mat3x3[4]
  let m12 = linear_mat3x3[5]
  let m20 = linear_mat3x3[6]
  let m21 = linear_mat3x3[7]
  let m22 = linear_mat3x3[8]
  // Cofactor matrix C = det(M) * (M^-1)^T
  let c00 = m11 * m22 - m12 * m21
  let c01 = -(m10 * m22 - m12 * m20)
  let c02 = m10 * m21 - m11 * m20
  let c10 = -(m01 * m22 - m02 * m21)
  let c11 = m00 * m22 - m02 * m20
  let c12 = -(m00 * m21 - m01 * m20)
  let c20 = m01 * m12 - m02 * m11
  let c21 = -(m00 * m12 - m02 * m10)
  let c22 = m00 * m11 - m01 * m10
  let det = m00 * c00 + m01 * c01 + m02 * c02
  if det.abs() < TANGENT_MIN_LENGTH_SQ {
    return Err(
      MaterialRefusal::new(
        kind=InvalidTangentBasis,
        field_path~,
        message="Singular skin/model 3x3 transform cannot preserve tangent basis",
      ),
    )
  }
  let inv_det = 1.0 / det
  let wnx = (c00 * nx + c01 * ny + c02 * nz) * inv_det
  let wny = (c10 * nx + c11 * ny + c12 * nz) * inv_det
  let wnz = (c20 * nx + c21 * ny + c22 * nz) * inv_det
  let tx = tangent.x.to_double()
  let ty = tangent.y.to_double()
  let tz = tangent.z.to_double()
  let wtx = m00 * tx + m01 * ty + m02 * tz
  let wty = m10 * tx + m11 * ty + m12 * tz
  let wtz = m20 * tx + m21 * ty + m22 * tz
  let effective_sign = if det < 0.0 {
    match sign0 {
      Positive => TangentSign::Negative
      Negative => TangentSign::Positive
    }
  } else {
    sign0
  }
  match gram_schmidt_frame(wnx, wny, wnz, wtx, wty, wtz, effective_sign) {
    Some(frame) => Ok(frame)
    None =>
      Err(
        MaterialRefusal::new(
          kind=InvalidTangentBasis,
          field_path~,
          message="Transformed normal and tangent became collinear or degenerate",
        ),
      )
  }
}

///|
/// Compiles per-vertex tangents for a triangle mesh primitive (`SWB5-002`, `design.md:39`).
///
/// - When `normal_uv_binding` is `None`, returns `NotRequired`.
/// - When `supplied_tangents` is `Some(tangs)`, validates every tangent (finite,
///   non-zero length, `w in {-1, +1}`) and Gram-Schmidt orthonormalizes against `normals`.
/// - When `supplied_tangents` is `None`, runs MikkTSpace-compatible face-weighted
///   tangent accumulation using `uv_sets[normal_uv_binding.uv_set]` and splits any
///   shared vertex that straddles mirrored (`+1` vs `-1`) handedness UV islands.
/// - Vertices with degenerate UVs receive `neutral_tangent_for_normal(N)` plus an
///   observable `DegradationNote(DegenerateUvNeutralTangent)`.
pub fn compile_primitive_tangents(
  positions : Array[Vec3F32],
  normals : Array[Vec3F32],
  uv_sets : Array[Array[(Double, Double)]],
  indices : Array[Int32],
  supplied_tangents : Array[Vec4F32]?,
  normal_uv_binding : UvBinding?,
  field_path~ : String,
) -> Result[CompiledMeshTangents, MaterialRefusal] {
  let binding = match normal_uv_binding {
    None =>
      return Ok({
        source_mode: NotRequired,
        tangents: [],
        output_indices: indices,
        split_seam_vertices: [],
        degradation_notes: [],
      })
    Some(b) => b
  }
  let vcount = positions.length()
  if normals.length() != vcount {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path=field_path + ".NORMAL",
        message="NORMAL attribute vertex count differs from POSITION count",
      ),
    )
  }
  if indices.length() % 3 != 0 {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path=field_path + ".indices",
        message="Triangle primitive index count must be a multiple of 3",
      ),
    )
  }
  // Validate finite positions and normals.
  for i = 0; i < vcount; i = i + 1 {
    let p = positions[i]
    if !is_finite_double(p.x.to_double()) ||
      !is_finite_double(p.y.to_double()) ||
      !is_finite_double(p.z.to_double()) {
      return Err(
        MaterialRefusal::new(
          kind=NonFiniteNumber,
          field_path=field_path + ".POSITION[" + i.to_string() + "]",
          message="Non-finite vertex POSITION component",
        ),
      )
    }
    let n = normals[i]
    if !is_finite_double(n.x.to_double()) ||
      !is_finite_double(n.y.to_double()) ||
      !is_finite_double(n.z.to_double()) {
      return Err(
        MaterialRefusal::new(
          kind=NonFiniteNumber,
          field_path=field_path + ".NORMAL[" + i.to_string() + "]",
          message="Non-finite vertex NORMAL component",
        ),
      )
    }
  }
  // Validate triangle indices in bounds.
  for i = 0; i < indices.length(); i = i + 1 {
    let idx = indices[i]
    if idx < 0 || idx >= vcount {
      return Err(
        MaterialRefusal::new(
          kind=InvalidOrdinal,
          field_path=field_path + ".indices[" + i.to_string() + "]",
          message="Primitive triangle index out of vertex bounds",
        ),
      )
    }
  }
  // Path A: Supplied glTF TANGENT attribute takes precedence (design.md:39).
  match supplied_tangents {
    Some(tangs) => {
      if tangs.length() != vcount {
        return Err(
          MaterialRefusal::new(
            kind=SchemaViolation,
            field_path=field_path + ".TANGENT",
            message="TANGENT attribute vertex count differs from POSITION count",
          ),
        )
      }
      let out_tangents : Array[Vec4F32] = Array(capacity=vcount)
      for i = 0; i < vcount; i = i + 1 {
        let t = tangs[i]
        let tp = field_path + ".TANGENT[" + i.to_string() + "]"
        let sign = match
          validate_supplied_tangent(
            t.x.to_double(),
            t.y.to_double(),
            t.z.to_double(),
            t.w.to_double(),
            field_path=tp,
          ) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        let n = normals[i]
        match
          gram_schmidt_frame(
            n.x.to_double(),
            n.y.to_double(),
            n.z.to_double(),
            t.x.to_double(),
            t.y.to_double(),
            t.z.to_double(),
            sign,
          ) {
          Some(frame) =>
            out_tangents.push(
              Vec4F32::new(
                frame.tangent.x,
                frame.tangent.y,
                frame.tangent.z,
                frame.handedness.as_f32(),
              ),
            )
          None =>
            return Err(
              MaterialRefusal::new(
                kind=InvalidTangentBasis,
                field_path=tp,
                message="Supplied glTF TANGENT is collinear with NORMAL or degenerate",
              ),
            )
        }
      }
      let out_indices : Array[Int32] = Array(capacity=indices.length())
      for i = 0; i < indices.length(); i = i + 1 {
        out_indices.push(indices[i])
      }
      return Ok({
        source_mode: SuppliedGltfTangent,
        tangents: out_tangents,
        output_indices: out_indices,
        split_seam_vertices: [],
        degradation_notes: [],
      })
    }
    None => ()
  }
  // Path B: MikkTSpace-compatible fallback using normal map's EFFECTIVE UV set!
  let eff_uv_set = binding.uv_set.reinterpret_as_int()
  if eff_uv_set < 0 || eff_uv_set >= uv_sets.length() {
    return Err(
      MaterialRefusal::new(
        kind=MissingUvSet,
        field_path=field_path + ".TEXCOORD_" + eff_uv_set.to_string(),
        message="Normal map effective UV set is missing on primitive",
      ),
    )
  }
  let uvs = uv_sets[eff_uv_set]
  if uvs.length() != vcount {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path=field_path + ".TEXCOORD_" + eff_uv_set.to_string(),
        message="TEXCOORD attribute vertex count differs from POSITION count",
      ),
    )
  }
  for i = 0; i < vcount; i = i + 1 {
    let (u, v) = uvs[i]
    if !is_finite_double(u) || !is_finite_double(v) {
      return Err(
        MaterialRefusal::new(
          kind=NonFiniteNumber,
          field_path=field_path +
            ".TEXCOORD_" +
            eff_uv_set.to_string() +
            "[" +
            i.to_string() +
            "]",
          message="Non-finite UV coordinate",
        ),
      )
    }
  }
  // Separate +1 and -1 accumulators per vertex so mirrored handedness seams split cleanly!
  let pos_tx = Array::make(vcount, 0.0)
  let pos_ty = Array::make(vcount, 0.0)
  let pos_tz = Array::make(vcount, 0.0)
  let pos_hit = Array::make(vcount, false)
  let neg_tx = Array::make(vcount, 0.0)
  let neg_ty = Array::make(vcount, 0.0)
  let neg_tz = Array::make(vcount, 0.0)
  let neg_hit = Array::make(vcount, false)
  let tri_count = indices.length() / 3
  let corner_is_neg = Array::make(indices.length(), false)
  for t = 0; t < tri_count; t = t + 1 {
    let base = t * 3
    let i0 = indices[base]
    let i1 = indices[base + 1]
    let i2 = indices[base + 2]
    let p0 = positions[i0]
    let p1 = positions[i1]
    let p2 = positions[i2]
    let (u0, v0) = uvs[i0]
    let (u1, v1) = uvs[i1]
    let (u2, v2) = uvs[i2]
    let e1x = p1.x.to_double() - p0.x.to_double()
    let e1y = p1.y.to_double() - p0.y.to_double()
    let e1z = p1.z.to_double() - p0.z.to_double()
    let e2x = p2.x.to_double() - p0.x.to_double()
    let e2y = p2.y.to_double() - p0.y.to_double()
    let e2z = p2.z.to_double() - p0.z.to_double()
    let du1 = u1 - u0
    let dv1 = v1 - v0
    let du2 = u2 - u0
    let dv2 = v2 - v0
    let det = du1 * dv2 - du2 * dv1
    if det.abs() < TANGENT_MIN_LENGTH_SQ {
      continue
    }
    let inv_det = 1.0 / det
    let ftx = (dv2 * e1x - dv1 * e2x) * inv_det
    let fty = (dv2 * e1y - dv1 * e2y) * inv_det
    let ftz = (dv2 * e1z - dv1 * e2z) * inv_det
    let fbx = (-du2 * e1x + du1 * e2x) * inv_det
    let fby = (-du2 * e1y + du1 * e2y) * inv_det
    let fbz = (-du2 * e1z + du1 * e2z) * inv_det
    // Area weight via |cross(e1, e2)| for MikkTSpace-style weighting.
    let (fx, fy, fz) = vec3_cross(e1x, e1y, e1z, e2x, e2y, e2z)
    let area2 = (fx * fx + fy * fy + fz * fz).sqrt()
    if area2 < TANGENT_MIN_LENGTH_SQ {
      continue
    }
    let corners : Array[Int32] = [i0, i1, i2]
    for c = 0; c < 3; c = c + 1 {
      let vi = corners[c]
      let n = normals[vi]
      let (cnx, cny, cnz) = vec3_cross(
        n.x.to_double(),
        n.y.to_double(),
        n.z.to_double(),
        ftx,
        fty,
        ftz,
      )
      let handed = vec3_dot(cnx, cny, cnz, fbx, fby, fbz)
      if handed < 0.0 {
        corner_is_neg[base + c] = true
        neg_hit[vi] = true
        neg_tx[vi] = neg_tx[vi] + ftx * area2
        neg_ty[vi] = neg_ty[vi] + fty * area2
        neg_tz[vi] = neg_tz[vi] + ftz * area2
      } else {
        pos_hit[vi] = true
        pos_tx[vi] = pos_tx[vi] + ftx * area2
        pos_ty[vi] = pos_ty[vi] + fty * area2
        pos_tz[vi] = pos_tz[vi] + ftz * area2
      }
    }
  }
  // Build final tangents, splitting mirrored seam vertices where both pos_hit and neg_hit hold.
  let out_tangents : Array[Vec4F32] = Array(capacity=vcount)
  let split_seam_vertices : Array[(Int32, Int32)] = []
  let neg_split_target = Array::make(vcount, -1)
  let mut degenerate_count = 0
  for i = 0; i < vcount; i = i + 1 {
    let n = normals[i]
    let nx = n.x.to_double()
    let ny = n.y.to_double()
    let nz = n.z.to_double()
    if pos_hit[i] {
      match
        gram_schmidt_frame(
          nx,
          ny,
          nz,
          pos_tx[i],
          pos_ty[i],
          pos_tz[i],
          Positive,
        ) {
        Some(frame) =>
          out_tangents.push(
            Vec4F32::new(
              frame.tangent.x,
              frame.tangent.y,
              frame.tangent.z,
              (1.0 : Float),
            ),
          )
        None => {
          degenerate_count = degenerate_count + 1
          out_tangents.push(neutral_tangent_for_normal(nx, ny, nz))
        }
      }
    } else if neg_hit[i] {
      match
        gram_schmidt_frame(
          nx,
          ny,
          nz,
          neg_tx[i],
          neg_ty[i],
          neg_tz[i],
          Negative,
        ) {
        Some(frame) =>
          out_tangents.push(
            Vec4F32::new(
              frame.tangent.x,
              frame.tangent.y,
              frame.tangent.z,
              (-1.0 : Float),
            ),
          )
        None => {
          degenerate_count = degenerate_count + 1
          out_tangents.push(neutral_tangent_for_normal(nx, ny, nz))
        }
      }
    } else {
      degenerate_count = degenerate_count + 1
      out_tangents.push(neutral_tangent_for_normal(nx, ny, nz))
    }
  }
  // Append split mirrored-seam vertices for shared vertices spanning +1 and -1 UV islands.
  for i = 0; i < vcount; i = i + 1 {
    if pos_hit[i] && neg_hit[i] {
      let split_idx = out_tangents.length()
      let n = normals[i]
      let nx = n.x.to_double()
      let ny = n.y.to_double()
      let nz = n.z.to_double()
      match
        gram_schmidt_frame(
          nx,
          ny,
          nz,
          neg_tx[i],
          neg_ty[i],
          neg_tz[i],
          Negative,
        ) {
        Some(frame) =>
          out_tangents.push(
            Vec4F32::new(
              frame.tangent.x,
              frame.tangent.y,
              frame.tangent.z,
              (-1.0 : Float),
            ),
          )
        None => {
          degenerate_count = degenerate_count + 1
          out_tangents.push(neutral_tangent_for_normal(nx, ny, nz))
        }
      }
      neg_split_target[i] = split_idx
      split_seam_vertices.push((i, split_idx))
    }
  }
  // Rewrite triangle indices for -1 corners on split seam vertices.
  let out_indices : Array[Int32] = Array(capacity=indices.length())
  for k = 0; k < indices.length(); k = k + 1 {
    let vi = indices[k]
    if corner_is_neg[k] && neg_split_target[vi] >= 0 {
      out_indices.push(neg_split_target[vi])
    } else {
      out_indices.push(vi)
    }
  }
  let degradation_notes : Array[DegradationNote] = []
  let source_mode = if degenerate_count == vcount && vcount > 0 {
    degradation_notes.push({
      kind: DegenerateUvNeutralTangent,
      field_path,
      extension_name: None,
      detail: "Degenerate UVs across all vertices on effective UV set " +
        binding.uv_set.to_string() +
        "; emitted neutral tangent fallback",
    })
    TangentSourceMode::NeutralTangentFallback
  } else {
    if degenerate_count > 0 {
      degradation_notes.push({
        kind: DegenerateUvNeutralTangent,
        field_path,
        extension_name: None,
        detail: "Degenerate UVs on " +
          degenerate_count.to_string() +
          " vertex(es) of effective UV set " +
          binding.uv_set.to_string() +
          "; emitted neutral tangent fallback for degenerate vertices",
      })
    }
    TangentSourceMode::MikkTSpaceGenerated(effective_uv_set=binding.uv_set)
  }
  Ok({
    source_mode,
    tangents: out_tangents,
    output_indices: out_indices,
    split_seam_vertices,
    degradation_notes,
  })
}
