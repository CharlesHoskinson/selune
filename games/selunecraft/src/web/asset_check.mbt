///|
/// Asset pipeline contract errors (`SC3-D-001`..`SC3-D-004`, `SC3-D-006`,
/// `SC3-D-009`..`SC3-D-011`, `SC3-D-015`).
#derive(Eq, Debug)
pub(all) enum AssetError {
  NonFinite
  ColourRange
  WrongScale
  WrongAxis
  TexelDensityOutOfRange
  OverBudget(Int32, Int32)
  BadPackage(String)
  BannedColour(Int32)
  WrongOrigin(String)
  MetadataMismatch(String)
  BadViewmodel(String)
}

///|
/// Asset geometry and placement classification shared by package and origin checks.
#derive(Eq, Debug)
pub(all) enum AssetKind {
  StaticGround
  StaticFloating
  RigidGround
  RigidFloating
  Viewmodel
}

///|
/// Moonglow twin design pole (`SC3-D-006`).
#derive(Eq, Debug)
pub(all) enum Pole {
  Solar
  Lunar
}

///|
/// Asset card constraints evaluated against imported runtime geometry.
#derive(Eq, Debug)
pub(all) struct AssetCard {
  id : String
  kind : AssetKind
  max_triangles : Int32
  min_bounds : (Double, Double, Double)
  max_bounds : (Double, Double, Double)
  bounds_tolerance : Double
  textured : Bool
}

///|
/// Construct an asset card with explicit triangle budget and rest bounds.
pub fn AssetCard::new(
  id : String,
  kind : AssetKind,
  max_triangles : Int32,
  min_bounds : (Double, Double, Double),
  max_bounds : (Double, Double, Double),
  bounds_tolerance? : Double = 0.0,
  textured? : Bool = false,
) -> AssetCard {
  { id, kind, max_triangles, min_bounds, max_bounds, bounds_tolerance, textured }
}

///|
/// Shipping card for Citrine Solar Orb (`SC3-DA-012`): 96 tris within [-0.40, 0.40]^3.
pub fn citrine_solar_orb_card() -> AssetCard {
  AssetCard::new(
    "SC3-DA-012",
    StaticFloating,
    96,
    (-0.40, -0.40, -0.40),
    (0.40, 0.40, 0.40),
    bounds_tolerance=0.001,
  )
}

///|
/// Shipping card for Bluish-White Lunar Orb (`SC3-DA-013`): 104 tris within [-0.40, 0.40]^3.
pub fn bluish_white_lunar_orb_card() -> AssetCard {
  AssetCard::new(
    "SC3-DA-013",
    StaticFloating,
    104,
    (-0.40, -0.40, -0.40),
    (0.40, 0.40, 0.40),
    bounds_tolerance=0.001,
  )
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn abs_double(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
fn round_to_byte(v : Double) -> Int32 {
  let scaled = v * 255.0 + 0.5
  let i = scaled.to_int()
  if i < 0 {
    0
  } else if i > 255 {
    255
  } else {
    i
  }
}

///|
fn check_buf_finite_and_colour(buf : FixedArray[Float]) -> Result[Unit, AssetError] {
  // Step 1 (SC3-D-015): Reject ANY non-finite component BEFORE colour, bounds, or metadata checks.
  for i in 0..<buf.length() {
    if !is_finite_double(buf[i].to_double()) {
      return Err(NonFinite)
    }
  }
  // Step 2 (SC3-D-015): Reject ANY finite RGB colour component outside [0.0, 1.0].
  let verts = buf.length() / 6
  for v in 0..<verts {
    let base = v * 6
    let r = buf[base + 3].to_double()
    let g = buf[base + 4].to_double()
    let b = buf[base + 5].to_double()
    if r < 0.0 || r > 1.0 || g < 0.0 || g > 1.0 || b < 0.0 || b > 1.0 {
      return Err(ColourRange)
    }
  }
  Ok(())
}

///|
fn parse_vec3_json(j : Json) -> Result[(Double, Double, Double), AssetError] {
  match j {
    Array(arr) if arr.length() == 3 =>
      match (arr[0], arr[1], arr[2]) {
        (Number(x, ..), Number(y, ..), Number(z, ..)) => {
          if !is_finite_double(x) || !is_finite_double(y) || !is_finite_double(z) {
            return Err(NonFinite)
          }
          Ok((x, y, z))
        }
        _ => Err(MetadataMismatch("bounds"))
      }
    _ => Err(MetadataMismatch("bounds"))
  }
}

///|
fn parse_exact_int_json(j : Json, field : String) -> Result[Int32, AssetError] {
  match j {
    Number(n, ..) => {
      if !is_finite_double(n) {
        return Err(NonFinite)
      }
      let i = n.to_int()
      if abs_double(n - i.to_double()) > 1.0e-9 {
        return Err(MetadataMismatch(field))
      }
      Ok(i)
    }
    _ => Err(MetadataMismatch(field))
  }
}

///|
fn is_valid_meter_unit(s : String) -> Bool {
  s == "m" ||
  s == "M" ||
  s == "metre" ||
  s == "metres" ||
  s == "meter" ||
  s == "meters"
}

///|
fn is_valid_plus_y_axis(s : String) -> Bool {
  s == "+Y" || s == "+y" || s == "Y" || s == "y"
}

///|
fn check_scale_and_axis(obj : Map[String, Json]) -> Result[Unit, AssetError] {
  let is_tri6_schema = match obj.get("schema") {
    Some(String("selunecraft-tri6-v1")) => true
    _ => false
  }
  let mut has_scale_field = false
  match obj.get("units") {
    Some(String(u)) => {
      has_scale_field = true
      if !is_valid_meter_unit(u) {
        return Err(WrongScale)
      }
    }
    Some(_) => return Err(WrongScale)
    None => ()
  }
  match obj.get("unit_scale") {
    Some(Number(s, ..)) => {
      has_scale_field = true
      if !is_finite_double(s) {
        return Err(NonFinite)
      }
      if abs_double(s - 1.0) > 1.0e-6 {
        return Err(WrongScale)
      }
    }
    Some(_) => return Err(WrongScale)
    None => ()
  }
  match obj.get("meters_per_block") {
    Some(Number(s, ..)) => {
      has_scale_field = true
      if !is_finite_double(s) {
        return Err(NonFinite)
      }
      if abs_double(s - 1.0) > 1.0e-6 {
        return Err(WrongScale)
      }
    }
    Some(_) => return Err(WrongScale)
    None => ()
  }
  if !is_tri6_schema && !has_scale_field {
    return Err(WrongScale)
  }

  let mut has_axis_field = false
  match obj.get("up_axis") {
    Some(String(a)) => {
      has_axis_field = true
      if !is_valid_plus_y_axis(a) {
        return Err(WrongAxis)
      }
    }
    Some(_) => return Err(WrongAxis)
    None => ()
  }
  match obj.get("up") {
    Some(String(a)) => {
      has_axis_field = true
      if !is_valid_plus_y_axis(a) {
        return Err(WrongAxis)
      }
    }
    Some(_) => return Err(WrongAxis)
    None => ()
  }
  if !is_tri6_schema && !has_axis_field {
    return Err(WrongAxis)
  }
  Ok(())
}

///|
fn recompute_bounds(
  buf : FixedArray[Float],
) -> ((Double, Double, Double), (Double, Double, Double)) {
  let verts = buf.length() / 6
  if verts == 0 {
    return ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0))
  }
  let mut min_x = buf[0].to_double()
  let mut min_y = buf[1].to_double()
  let mut min_z = buf[2].to_double()
  let mut max_x = min_x
  let mut max_y = min_y
  let mut max_z = min_z
  for v in 1..<verts {
    let base = v * 6
    let x = buf[base].to_double()
    let y = buf[base + 1].to_double()
    let z = buf[base + 2].to_double()
    if x < min_x {
      min_x = x
    }
    if x > max_x {
      max_x = x
    }
    if y < min_y {
      min_y = y
    }
    if y > max_y {
      max_y = y
    }
    if z < min_z {
      min_z = z
    }
    if z > max_z {
      max_z = z
    }
  }
  ((min_x, min_y, min_z), (max_x, max_y, max_z))
}

///|
fn vec3_close(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
  tol : Double,
) -> Bool {
  abs_double(a.0 - b.0) <= tol &&
  abs_double(a.1 - b.1) <= tol &&
  abs_double(a.2 - b.2) <= tol
}

///|
/// Validate an imported tri6 asset buffer against its pinned export metadata and card.
///
/// Strict validation order (`SC3-D-015`, `SC3-D-001`, `SC3-D-010`, `SC3-D-003`):
/// 1. Finite float check (NaN and +/-Infinity rejected before any colour or bounds check)
/// 2. RGB colour range check ([0.0, 1.0] inclusive)
/// 3. Scale/axis contract and exact recomputed count & bounds vs pinned export metadata
/// 4. Card triangle budget check
pub fn check_asset(
  meta : Json,
  buf : FixedArray[Float],
  card : AssetCard,
) -> Result[Unit, AssetError] {
  // 1 & 2: NonFinite first, then ColourRange — strictly before any metadata or bounds checks.
  match check_buf_finite_and_colour(buf) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let obj = match meta {
    Object(m) => m
    _ => return Err(MetadataMismatch("root"))
  }
  // 3a: Scale and axis contract (SC3-D-001).
  match check_scale_and_axis(obj) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // 3b: Exact recomputed triangle count and bounds against pinned export metadata (SC3-D-010).
  if buf.length() % 18 != 0 {
    return Err(MetadataMismatch("floats"))
  }
  let actual_floats : Int32 = buf.length()
  let actual_verts : Int32 = actual_floats / 6
  let actual_tris : Int32 = actual_floats / 18
  match obj.get("triangles") {
    Some(j) =>
      match parse_exact_int_json(j, "triangles") {
        Err(e) => return Err(e)
        Ok(expected) =>
          if expected != actual_tris {
            return Err(MetadataMismatch("triangles"))
          }
      }
    None => return Err(MetadataMismatch("triangles"))
  }
  match obj.get("vertices") {
    Some(j) =>
      match parse_exact_int_json(j, "vertices") {
        Err(e) => return Err(e)
        Ok(expected) =>
          if expected != actual_verts {
            return Err(MetadataMismatch("vertices"))
          }
      }
    None => ()
  }
  match obj.get("floats") {
    Some(j) =>
      match parse_exact_int_json(j, "floats") {
        Err(e) => return Err(e)
        Ok(expected) =>
          if expected != actual_floats {
            return Err(MetadataMismatch("floats"))
          }
      }
    None => ()
  }
  match obj.get("stride_bytes") {
    Some(j) =>
      match parse_exact_int_json(j, "stride_bytes") {
        Err(e) => return Err(e)
        Ok(expected) =>
          if expected != 24 {
            return Err(MetadataMismatch("stride_bytes"))
          }
      }
    None => ()
  }
  let (actual_min, actual_max) = recompute_bounds(buf)
  let bounds_tol = 1.0e-5
  match obj.get("bounds_min") {
    Some(j) =>
      match parse_vec3_json(j) {
        Err(e) => return Err(e)
        Ok(expected_min) =>
          if !vec3_close(actual_min, expected_min, bounds_tol) {
            return Err(MetadataMismatch("bounds_min"))
          }
      }
    None => return Err(MetadataMismatch("bounds_min"))
  }
  match obj.get("bounds_max") {
    Some(j) =>
      match parse_vec3_json(j) {
        Err(e) => return Err(e)
        Ok(expected_max) =>
          if !vec3_close(actual_max, expected_max, bounds_tol) {
            return Err(MetadataMismatch("bounds_max"))
          }
      }
    None => return Err(MetadataMismatch("bounds_max"))
  }
  // 4: Triangle budget against the asset card (SC3-D-003).
  if actual_tris > card.max_triangles {
    return Err(OverBudget(actual_tris, card.max_triangles))
  }
  // 5: Card rest bounds check (when tolerance >= 0 and non-empty geometry).
  if actual_verts > 0 && card.bounds_tolerance >= 0.0 {
    let t = card.bounds_tolerance
    if actual_min.0 < card.min_bounds.0 - t ||
      actual_min.1 < card.min_bounds.1 - t ||
      actual_min.2 < card.min_bounds.2 - t ||
      actual_max.0 > card.max_bounds.0 + t ||
      actual_max.1 > card.max_bounds.1 + t ||
      actual_max.2 > card.max_bounds.2 + t {
      return Err(MetadataMismatch("card_bounds"))
    }
  }
  Ok(())
}

///|
/// Measure UV texel density in texels per world-space metre (`SC3-D-002`).
/// `uv` holds 2 doubles (u, v) per vertex; `pos` holds 3 doubles (x, y, z) per vertex,
/// grouped as non-indexed triangles (3 vertices per triangle).
pub fn texel_density(
  uv : Array[Double],
  pos : Array[Double],
  atlas_w : Int32,
  atlas_h : Int32,
) -> Double {
  if atlas_w <= 0 || atlas_h <= 0 {
    return 0.0
  }
  let uv_verts = uv.length() / 2
  let pos_verts = pos.length() / 3
  if uv.length() % 6 != 0 || pos.length() % 9 != 0 || uv_verts != pos_verts {
    return 0.0
  }
  let tris = uv_verts / 3
  if tris == 0 {
    return 0.0
  }
  let aw = atlas_w.to_double()
  let ah = atlas_h.to_double()
  let mut total_world_area = 0.0
  let mut total_texel_area = 0.0
  for t in 0..<tris {
    let p_base = t * 9
    let x0 = pos[p_base]
    let y0 = pos[p_base + 1]
    let z0 = pos[p_base + 2]
    let x1 = pos[p_base + 3]
    let y1 = pos[p_base + 4]
    let z1 = pos[p_base + 5]
    let x2 = pos[p_base + 6]
    let y2 = pos[p_base + 7]
    let z2 = pos[p_base + 8]
    if !is_finite_double(x0) ||
      !is_finite_double(y0) ||
      !is_finite_double(z0) ||
      !is_finite_double(x1) ||
      !is_finite_double(y1) ||
      !is_finite_double(z1) ||
      !is_finite_double(x2) ||
      !is_finite_double(y2) ||
      !is_finite_double(z2) {
      return 0.0 / 0.0
    }
    let ux = x1 - x0
    let uy = y1 - y0
    let uz = z1 - z0
    let vx = x2 - x0
    let vy = y2 - y0
    let vz = z2 - z0
    let cx = uy * vz - uz * vy
    let cy = uz * vx - ux * vz
    let cz = ux * vy - uy * vx
    let world_area = 0.5 * (cx * cx + cy * cy + cz * cz).sqrt()

    let u_base = t * 6
    let u0 = uv[u_base]
    let v0 = uv[u_base + 1]
    let u1 = uv[u_base + 2]
    let v1 = uv[u_base + 3]
    let u2 = uv[u_base + 4]
    let v2 = uv[u_base + 5]
    if !is_finite_double(u0) ||
      !is_finite_double(v0) ||
      !is_finite_double(u1) ||
      !is_finite_double(v1) ||
      !is_finite_double(u2) ||
      !is_finite_double(v2) {
      return 0.0 / 0.0
    }
    let du1 = (u1 - u0) * aw
    let dv1 = (v1 - v0) * ah
    let du2 = (u2 - u0) * aw
    let dv2 = (v2 - v0) * ah
    let texel_area = 0.5 * abs_double(du1 * dv2 - du2 * dv1)

    total_world_area = total_world_area + world_area
    total_texel_area = total_texel_area + texel_area
  }
  if total_world_area <= 0.0 {
    return 0.0
  }
  (total_texel_area / total_world_area).sqrt()
}

///|
/// Enforce the 16 +/- 1 texels per metre contract (`SC3-D-002`).
pub fn check_texel_density(
  uv : Array[Double],
  pos : Array[Double],
  atlas_w : Int32,
  atlas_h : Int32,
) -> Result[Double, AssetError] {
  let d = texel_density(uv, pos, atlas_w, atlas_h)
  if !is_finite_double(d) {
    return Err(NonFinite)
  }
  if abs_double(d - 16.0) > 1.0 + 1.0e-9 {
    return Err(TexelDensityOutOfRange)
  }
  Ok(d)
}

///|
/// Validate the runtime package file layout (`SC3-D-004`).
/// Static assets require `.glb`, exactly one `.tri6.bin`, and its `.tri6.json`.
/// Rigid-part assets require `.glb`, one or more part `.tri6.bin` files, and a `.parts.json` manifest.
pub fn check_package(
  files : Array[String],
  kind : AssetKind,
) -> Result[Unit, AssetError] {
  let mut glb_count = 0
  let mut tri6_bin_count = 0
  let mut tri6_json_count = 0
  let mut parts_json_count = 0
  for f in files {
    if f.has_suffix(".glb") {
      glb_count = glb_count + 1
    } else if f.has_suffix(".tri6.bin") {
      tri6_bin_count = tri6_bin_count + 1
    } else if f.has_suffix(".tri6.json") {
      tri6_json_count = tri6_json_count + 1
    } else if f.has_suffix(".parts.json") {
      parts_json_count = parts_json_count + 1
    }
  }
  if glb_count == 0 {
    return Err(BadPackage("missing .glb source"))
  }
  match kind {
    StaticGround | StaticFloating | Viewmodel => {
      if tri6_bin_count == 0 {
        return Err(BadPackage("missing .tri6.bin"))
      }
      if tri6_bin_count > 1 {
        return Err(BadPackage("static model must have exactly one .tri6.bin"))
      }
      if tri6_json_count == 0 {
        return Err(BadPackage("missing .tri6.json"))
      }
      Ok(())
    }
    RigidGround | RigidFloating => {
      if parts_json_count == 0 {
        return Err(BadPackage("missing .parts.json manifest"))
      }
      if tri6_bin_count == 0 {
        return Err(BadPackage("missing part .tri6.bin"))
      }
      Ok(())
    }
  }
}

///|
/// Validate a rigid-part `.parts.json` manifest has version, parts (parent, rest_offset), and clips.
pub fn check_parts_manifest(
  manifest : Json,
  files : Array[String],
) -> Result[Unit, AssetError] {
  let obj = match manifest {
    Object(m) => m
    _ => return Err(BadPackage("manifest must be a JSON object"))
  }
  match obj.get("version") {
    Some(Number(v, ..)) if is_finite_double(v) && v >= 1.0 => ()
    Some(String(s)) if s.length() > 0 => ()
    _ => return Err(BadPackage("missing manifest version"))
  }
  let parts = match obj.get("parts") {
    Some(Array(arr)) if arr.length() > 0 => arr
    _ => return Err(BadPackage("missing manifest parts"))
  }
  for part in parts {
    let pobj = match part {
      Object(m) => m
      _ => return Err(BadPackage("invalid part entry"))
    }
    match pobj.get("name") {
      Some(String(s)) if s.length() > 0 => ()
      _ => return Err(BadPackage("part missing name"))
    }
    match pobj.get("parent") {
      Some(String(_)) | Some(Null) => ()
      _ => return Err(BadPackage("part missing parent"))
    }
    match pobj.get("rest_offset") {
      Some(j) =>
        match parse_vec3_json(j) {
          Ok(_) => ()
          Err(_) => return Err(BadPackage("part missing valid rest_offset"))
        }
      None => return Err(BadPackage("part missing rest_offset"))
    }
    match pobj.get("file") {
      Some(String(fname)) if fname.length() > 0 => {
        let mut found = false
        for f in files {
          if f == fname {
            found = true
            break
          }
        }
        if !found {
          return Err(BadPackage("missing part geometry file: " + fname))
        }
      }
      _ => ()
    }
  }
  match obj.get("clips") {
    Some(Array(arr)) if arr.length() > 0 => Ok(())
    _ => Err(BadPackage("missing manifest clips"))
  }
}

///|
fn is_allowed_solar_token(c : Int32) -> Bool {
  // Citrine Solar Orb waxing tokens (design/tokens.json ref.palette.waxing + core #FFFFFF).
  c == 0xFFFFFF ||
  c == 0xFEF0C7 ||
  c == 0xFDE68A ||
  c == 0xFBBF24 ||
  c == 0x8A3B0B ||
  c == 0x422B05 ||
  c == 0x451A03 ||
  c == 0x2A1A02
}

///|
fn is_allowed_lunar_token(c : Int32) -> Bool {
  // Bluish-White Lunar Orb tokens (design/tokens.json silverfire, silver, midnight + core #FFFFFF).
  // Explicitly excludes moonglow aquamarine (#38E8C6, #A8F9E7, #08665E) and purple/amethyst (#B79CFF, etc.).
  c == 0xFFFFFF ||
  // silverfire
  c == 0x042235 ||
  c == 0x072E4A ||
  c == 0x0C334D ||
  c == 0x035E91 ||
  c == 0x38BDF8 ||
  c == 0xBAE6FD ||
  c == 0xD6F0FD ||
  // silver
  c == 0x0F172A ||
  c == 0x1E293B ||
  c == 0x182744 ||
  c == 0xDCE7F5 ||
  c == 0xDFE7F2 ||
  c == 0xE6EFFA ||
  // midnight
  c == 0x050811 ||
  c == 0x070B16 ||
  c == 0x0B1222 ||
  c == 0x101A30 ||
  c == 0x162340 ||
  c == 0x1D2D4F ||
  c == 0x2A3E63 ||
  c == 0x748EB5 ||
  c == 0x9BB0CF ||
  c == 0xB8C8DF ||
  c == 0xF0F5FC
}

///|
/// Check that every colour token belongs strictly to the declared Moonglow pole (`SC3-D-006`).
/// Solar allows only waxing tokens (+ core #FFFFFF); Lunar allows only silverfire/silver/midnight (+ #FFFFFF).
pub fn check_palette(
  colors : Array[Int32],
  pole : Pole,
) -> Result[Unit, AssetError] {
  for c in colors {
    if c < 0 || c > 0xFFFFFF {
      return Err(BannedColour(c))
    }
    let ok = match pole {
      Solar => is_allowed_solar_token(c)
      Lunar => is_allowed_lunar_token(c)
    }
    if !ok {
      return Err(BannedColour(c))
    }
  }
  Ok(())
}

///|
/// Extract deduplicated 24-bit sRGB hex colours (0xRRGGBB) from a tri6 buffer.
pub fn extract_palette_hex(
  buf : FixedArray[Float],
) -> Result[Array[Int32], AssetError] {
  match check_buf_finite_and_colour(buf) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let seen : Map[Int32, Bool] = Map([])
  let out : Array[Int32] = []
  let verts = buf.length() / 6
  for v in 0..<verts {
    let base = v * 6
    let r = round_to_byte(buf[base + 3].to_double())
    let g = round_to_byte(buf[base + 4].to_double())
    let b = round_to_byte(buf[base + 5].to_double())
    let hex : Int32 = (r << 16) | (g << 8) | b
    if !seen.contains(hex) {
      seen[hex] = true
      out.push(hex)
    }
  }
  Ok(out)
}

///|
/// Validate model origin placement (`SC3-D-009`).
/// Grounded models place origin at base/foot centre (y_min == 0);
/// floating models place origin at core body geometric centre (excluding shards/wake when `core_bounds_*` are present).
pub fn check_origin(
  meta : Json,
  kind : AssetKind,
) -> Result[Unit, AssetError] {
  let obj = match meta {
    Object(m) => m
    _ => return Err(WrongOrigin("metadata must be a JSON object"))
  }
  let (bmin_key, bmax_key) = match (
    obj.get("core_bounds_min"),
    obj.get("core_bounds_max"),
  ) {
    (Some(_), Some(_)) => ("core_bounds_min", "core_bounds_max")
    _ => ("bounds_min", "bounds_max")
  }
  let bmin = match obj.get(bmin_key) {
    Some(j) =>
      match parse_vec3_json(j) {
        Ok(v) => v
        Err(NonFinite) => return Err(NonFinite)
        Err(_) => return Err(WrongOrigin("invalid bounds_min"))
      }
    None => return Err(WrongOrigin("missing bounds_min"))
  }
  let bmax = match obj.get(bmax_key) {
    Some(j) =>
      match parse_vec3_json(j) {
        Ok(v) => v
        Err(NonFinite) => return Err(NonFinite)
        Err(_) => return Err(WrongOrigin("invalid bounds_max"))
      }
    None => return Err(WrongOrigin("missing bounds_max"))
  }
  if bmin.0 > bmax.0 || bmin.1 > bmax.1 || bmin.2 > bmax.2 {
    return Err(WrongOrigin("inverted bounds"))
  }
  match kind {
    StaticGround | RigidGround => {
      match obj.get("origin") {
        Some(String(o)) =>
          if o != "base_center" && o != "foot_center" && o != "bottom_center" {
            return Err(WrongOrigin("grounded model origin must be base_center"))
          }
        Some(_) => return Err(WrongOrigin("invalid origin tag"))
        None => ()
      }
      if abs_double(bmin.1) > 0.02 || bmax.1 <= 0.0 {
        return Err(WrongOrigin("grounded model base plane must sit at y = 0"))
      }
      let cx = 0.5 * (bmin.0 + bmax.0)
      let cz = 0.5 * (bmin.2 + bmax.2)
      if abs_double(cx) > 0.05 || bmin.0 > 0.0 || bmax.0 < 0.0 {
        return Err(WrongOrigin("grounded model X origin not centred"))
      }
      if abs_double(cz) > 0.30 || bmin.2 > 0.0 || bmax.2 < 0.0 {
        return Err(WrongOrigin("grounded model Z origin outside foot plane"))
      }
      Ok(())
    }
    StaticFloating | RigidFloating => {
      match obj.get("origin") {
        Some(String(o)) =>
          if o != "center" && o != "core_center" && o != "geometric_center" {
            return Err(WrongOrigin("floating model origin must be core_center"))
          }
        Some(_) => return Err(WrongOrigin("invalid origin tag"))
        None => ()
      }
      let cx = 0.5 * (bmin.0 + bmax.0)
      let cy = 0.5 * (bmin.1 + bmax.1)
      let cz = 0.5 * (bmin.2 + bmax.2)
      if abs_double(cx) > 0.02 ||
        abs_double(cy) > 0.02 ||
        abs_double(cz) > 0.02 {
        return Err(WrongOrigin("floating model origin must be at core centre"))
      }
      Ok(())
    }
    Viewmodel => {
      match obj.get("origin") {
        Some(String(o)) =>
          if o != "grip_pivot" && o != "origin" && o != "item_socket" {
            return Err(WrongOrigin("viewmodel origin must be grip_pivot"))
          }
        Some(_) => return Err(WrongOrigin("invalid origin tag"))
        None => ()
      }
      if bmax.1 <= 0.05 || bmin.1 > 0.05 {
        return Err(WrongOrigin("viewmodel grip pivot not at model origin"))
      }
      Ok(())
    }
  }
}

///|
/// Validate first-person viewmodel gear-layout buffer and grip pivot at origin (`SC3-D-011`).
pub fn check_viewmodel(buf : FixedArray[Float]) -> Result[Unit, AssetError] {
  // Enforce SC3-D-015 order here as well: finite first, colour range second.
  match check_buf_finite_and_colour(buf) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if buf.length() == 0 || buf.length() % 18 != 0 {
    return Err(
      BadViewmodel("buffer length must be a positive multiple of 18 floats"),
    )
  }
  let tris : Int32 = buf.length() / 18
  if tris > 288 {
    return Err(OverBudget(tris, 288))
  }
  let (bmin, bmax) = recompute_bounds(buf)
  // Grip pivot sits at the origin (0, 0, 0): the working length extends along +Y,
  // pommel/butt stays near or below 0, and X/Z spans cross the origin.
  if bmax.1 <= 0.05 {
    return Err(
      BadViewmodel("pivot appears at blade tip (no positive +Y extent from grip)"),
    )
  }
  if bmin.1 > 0.05 {
    return Err(BadViewmodel("grip pivot disconnected below mesh"))
  }
  if bmax.1 <= -bmin.1 {
    return Err(
      BadViewmodel("pivot offset toward tip rather than grip origin"),
    )
  }
  if bmin.0 > 0.05 || bmax.0 < -0.05 || bmin.2 > 0.05 || bmax.2 < -0.05 {
    return Err(BadViewmodel("grip pivot horizontally outside viewmodel shaft"))
  }
  let span_x = bmax.0 - bmin.0
  let span_y = bmax.1 - bmin.1
  let span_z = bmax.2 - bmin.2
  if span_x > 0.70 || span_z > 0.70 || span_y > 2.0 {
    return Err(BadViewmodel("viewmodel exceeds held bounds"))
  }
  Ok(())
}
