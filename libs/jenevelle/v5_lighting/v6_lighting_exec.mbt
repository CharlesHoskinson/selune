///|
/// Jenevelle v6 canonical multi-type light admission, deterministic 64-light
/// 5,152-byte UBO packer, canonical point inverse-square attenuation evaluator,
/// LTC rectangular area light evaluator, directional 3–4 cascade CSM, layered
/// spot and 6-face point shadows, and deterministic shadow layer budget
/// degradation (`SWB6-046`..`SWB6-053`).

///|
/// Light type discriminator for rectangular area lights packed in Row 4 lane 0 (`SWB6-047`).
pub const LIGHT_TYPE_RECT_AREA : UInt = 5U

///|
/// Canonical maximum admitted lights in the v6 std140 light uniform block (`SWB6-046`).
pub const V6_MAX_LIGHTS : Int = 64

///|
/// Canonical fixed v6 light UBO size in bytes: `32 + 64 * 80 = 5,152` (`SWB6-046`).
pub const V6_LIGHT_UBO_TOTAL_BYTES : Int = 5152

///|
/// Strict v6 directional CSM cascade bounds (`SWB6-050`: 3 to 4 cascades).
pub const V6_CSM_MIN_CASCADES : Int = 3

///|
pub const V6_CSM_MAX_CASCADES : Int = 4

///|
/// Exhaustive set of the six admitted v6 light types (`SWB6-047`).
#derive(Eq, Debug)
pub(all) enum LightKindTag {
  Directional
  Point
  Spot
  Ambient
  Hemisphere
  RectArea
}

///|
pub fn LightKindTag::type_code(self : LightKindTag) -> UInt {
  match self {
    Directional => LIGHT_TYPE_DIRECTIONAL
    Point => LIGHT_TYPE_POINT
    Spot => LIGHT_TYPE_SPOT
    Ambient => LIGHT_TYPE_AMBIENT
    Hemisphere => LIGHT_TYPE_HEMISPHERE
    RectArea => LIGHT_TYPE_RECT_AREA
  }
}

///|
pub fn LightKindTag::canonical_tag(self : LightKindTag) -> String {
  match self {
    Directional => "directional"
    Point => "point"
    Spot => "spot"
    Ambient => "ambient"
    Hemisphere => "hemisphere"
    RectArea => "rect_area"
  }
}

///|
/// Rectangular area emitter descriptor for LTC shading (`SWB6-047`, `SWB6-049`).
#derive(Eq, Debug)
pub(all) struct RectAreaLight {
  stable_id : UInt
  position : Vec3
  emission_direction : Vec3
  up_direction : Vec3
  width : Double
  height : Double
  color_linear : Vec3
  intensity : Double
}

///|
/// Unified v6 light sum covering all six admitted light types (`SWB6-046`, `SWB6-047`).
#derive(Eq, Debug)
pub(all) enum V6Light {
  Directional(DirectionalLight)
  Point(PointLight)
  Spot(SpotLight)
  Ambient(AmbientLight)
  Hemisphere(HemisphereLight)
  RectArea(RectAreaLight)
}

///|
pub fn V6Light::from_v5(light : Light) -> V6Light {
  match light {
    Directional(l) => Directional(l)
    Point(l) => Point(l)
    Spot(l) => Spot(l)
    Ambient(l) => Ambient(l)
    Hemisphere(l) => Hemisphere(l)
  }
}

///|
pub fn V6Light::stable_id(self : V6Light) -> UInt {
  match self {
    Directional(l) => l.stable_id
    Point(l) => l.stable_id
    Spot(l) => l.stable_id
    Ambient(l) => l.stable_id
    Hemisphere(l) => l.stable_id
    RectArea(l) => l.stable_id
  }
}

///|
pub fn V6Light::kind_tag(self : V6Light) -> LightKindTag {
  match self {
    Directional(_) => Directional
    Point(_) => Point
    Spot(_) => Spot
    Ambient(_) => Ambient
    Hemisphere(_) => Hemisphere
    RectArea(_) => RectArea
  }
}

///|
pub fn V6Light::type_code(self : V6Light) -> UInt {
  self.kind_tag().type_code()
}

///|
pub fn V6Light::casts_shadow(self : V6Light) -> Bool {
  match self {
    Directional(l) => l.casts_shadow
    Point(l) => l.casts_shadow
    Spot(l) => l.casts_shadow
    Ambient(_) | Hemisphere(_) | RectArea(_) => false
  }
}

///|
// ============================================================================
// SWB6-047: Strict Typed Light Admission & Unknown-Type Refusal
// ============================================================================

///|
/// Typed frame refusal emitted when a light descriptor names an unknown or
/// mismatched light type or fails numeric validation (`SWB6-047`).
#derive(Eq, Debug)
pub(all) struct LightAdmissionRefusal {
  reason_code : String
  detail : String
  rejected_type_tag : String
  rejected_type_code : UInt?
  stable_id : UInt
}

///|
/// Raw light descriptor pairing a caller-supplied type tag with a typed payload
/// for strict admission checking (`SWB6-047`).
#derive(Eq, Debug)
pub(all) struct V6LightDescriptor {
  type_tag : String
  light : V6Light
  declared_priority : Int
  importance_score : Double
  enabled : Bool
}

///|
/// Admits ONLY the six canonical light type tags (`Directional`, `Point`, `Spot`,
/// `Ambient`, `Hemisphere`, `RectArea`) and refuses every other tag without
/// aliasing to directional shading (`SWB6-047`).
pub fn admit_light_type_tag(
  type_tag : String,
  stable_id? : UInt = 0U,
) -> Result[LightKindTag, LightAdmissionRefusal] {
  match type_tag {
    "directional" | "Directional" => Ok(Directional)
    "point" | "Point" => Ok(Point)
    "spot" | "Spot" => Ok(Spot)
    "ambient" | "Ambient" => Ok(Ambient)
    "hemisphere" | "Hemisphere" => Ok(Hemisphere)
    "rect_area" | "RectArea" | "rectArea" => Ok(RectArea)
    _ =>
      Err({
        reason_code: "UNKNOWN_LIGHT_TYPE_TAG",
        detail: "light type tag is outside admitted {Directional, Point, Spot, Ambient, Hemisphere, RectArea} set",
        rejected_type_tag: type_tag,
        rejected_type_code: None,
        stable_id,
      })
  }
}

///|
/// Admits ONLY numeric light type codes `0..=5` and refuses any unknown code (`SWB6-047`).
pub fn admit_light_type_code(
  type_code : UInt,
  stable_id? : UInt = 0U,
) -> Result[LightKindTag, LightAdmissionRefusal] {
  if type_code == LIGHT_TYPE_DIRECTIONAL {
    Ok(Directional)
  } else if type_code == LIGHT_TYPE_POINT {
    Ok(Point)
  } else if type_code == LIGHT_TYPE_SPOT {
    Ok(Spot)
  } else if type_code == LIGHT_TYPE_AMBIENT {
    Ok(Ambient)
  } else if type_code == LIGHT_TYPE_HEMISPHERE {
    Ok(Hemisphere)
  } else if type_code == LIGHT_TYPE_RECT_AREA {
    Ok(RectArea)
  } else {
    Err({
      reason_code: "UNKNOWN_LIGHT_TYPE_CODE",
      detail: "light type code is outside admitted 0..=5 range",
      rejected_type_tag: "code:" + type_code.to_string(),
      rejected_type_code: Some(type_code),
      stable_id,
    })
  }
}

///|
fn rect_area_basis(
  light : RectAreaLight,
) -> Result[(Vec3, Vec3, Vec3), LightingError] {
  let normal = match vec3_normalize(light.emission_direction) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let up_hint = match vec3_normalize(light.up_direction) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let right = match vec3_normalize(vec3_cross(up_hint, normal)) {
    Ok(r) => r
    Err(_) =>
      return Err(
        ZeroLengthVector(
          "RectAreaLight up_direction must not be collinear with emission_direction",
        ),
      )
  }
  let up = vec3_cross(normal, right)
  Ok((right, up, normal))
}

///|
/// Validates all numeric fields, dimensions, and orthonormal frame constraints
/// of a `RectAreaLight` (`SWB6-047`, `SWB6-049`).
pub fn validate_rect_area_light(
  light : RectAreaLight,
) -> Result[Unit, LightingError] {
  if !vec3_is_finite(light.position) ||
    !vec3_is_finite(light.emission_direction) ||
    !vec3_is_finite(light.up_direction) ||
    !vec3_is_finite(light.color_linear) ||
    !double_is_finite(light.width) ||
    !double_is_finite(light.height) ||
    !double_is_finite(light.intensity) {
    return Err(NonFiniteInput("RectAreaLight"))
  }
  if light.width <= 0.0 || light.height <= 0.0 {
    return Err(InvalidRange("RectAreaLight width and height must be > 0"))
  }
  if light.color_linear.x < 0.0 ||
    light.color_linear.y < 0.0 ||
    light.color_linear.z < 0.0 ||
    light.intensity < 0.0 {
    return Err(InvalidRange("RectAreaLight color and intensity must be >= 0"))
  }
  match rect_area_basis(light) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
/// Validates any `V6Light` variant (`SWB6-047`).
pub fn validate_v6_light(light : V6Light) -> Result[Unit, LightingError] {
  match light {
    Directional(l) => validate_light(Directional(l))
    Point(l) => validate_light(Point(l))
    Spot(l) => validate_light(Spot(l))
    Ambient(l) => validate_light(Ambient(l))
    Hemisphere(l) => validate_light(Hemisphere(l))
    RectArea(l) => validate_rect_area_light(l)
  }
}

///|
/// Admits a single `V6LightDescriptor`, verifying the tag is in the 6-type set,
/// matches the payload variant (preventing directional aliasing), and passes validation (`SWB6-047`).
pub fn admit_v6_light_descriptor(
  desc : V6LightDescriptor,
) -> Result[V6LightEntry, LightAdmissionRefusal] {
  let id = desc.light.stable_id()
  let tag = match admit_light_type_tag(desc.type_tag, stable_id=id) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if tag != desc.light.kind_tag() {
    return Err({
      reason_code: "LIGHT_TYPE_TAG_MISMATCH",
      detail: "declared light type tag does not match light payload variant",
      rejected_type_tag: desc.type_tag,
      rejected_type_code: Some(desc.light.type_code()),
      stable_id: id,
    })
  }
  match validate_v6_light(desc.light) {
    Ok(_) => ()
    Err(_) =>
      return Err({
        reason_code: "INVALID_LIGHT_DESCRIPTOR",
        detail: "light descriptor failed numeric or geometric validation",
        rejected_type_tag: desc.type_tag,
        rejected_type_code: Some(desc.light.type_code()),
        stable_id: id,
      })
  }
  if !double_is_finite(desc.importance_score) || desc.importance_score < 0.0 {
    return Err({
      reason_code: "INVALID_IMPORTANCE_SCORE",
      detail: "importance_score must be finite and >= 0",
      rejected_type_tag: desc.type_tag,
      rejected_type_code: Some(desc.light.type_code()),
      stable_id: id,
    })
  }
  Ok({
    light: desc.light,
    declared_priority: desc.declared_priority,
    importance_score: desc.importance_score,
    enabled: desc.enabled,
  })
}

///|
/// Admits an entire frame batch of light descriptors atomically (`SWB6-047`).
/// Refuses the entire frame on the first unknown tag, variant mismatch, or invalid descriptor.
pub fn admit_frame_lights(
  descriptors : Array[V6LightDescriptor],
) -> Result[Array[V6LightEntry], LightAdmissionRefusal] {
  let admitted : Array[V6LightEntry] = []
  for desc in descriptors {
    match admit_v6_light_descriptor(desc) {
      Ok(entry) => admitted.push(entry)
      Err(refusal) => return Err(refusal)
    }
  }
  Ok(admitted)
}

///|
// ============================================================================
// SWB6-046: Deterministic 64-Light Selection & 5,152-Byte UBO Packer
// ============================================================================

///|
/// Admitted light candidate submitted to the v6 bounded light selector (`SWB6-046`).
#derive(Eq, Debug)
pub(all) struct V6LightEntry {
  light : V6Light
  declared_priority : Int
  importance_score : Double
  enabled : Bool
}

///|
/// Ranked light slot emitted into the canonical 64-slot UBO (`SWB6-046`).
#derive(Eq, Debug)
pub(all) struct V6SelectedLight {
  light : V6Light
  declared_priority : Int
  quantized_importance : UInt
  shadow_slot : UInt
}

///|
/// Deterministic 64-light selection result with exact `5,152`-byte packed UBO (`SWB6-046`).
#derive(Eq, Debug)
pub(all) struct V6LightList {
  active_generation : Int
  owner_generation : Int
  selected : Array[V6SelectedLight]
  selected_ids : Array[UInt]
  effective_capacity : Int
  visible_count : Int
  culled_count : Int
  overflow_count : Int
  shadow_layer_count : Int
  ambient_sum_linear : Vec3
  header_bytes : Int
  record_stride_bytes : Int
  total_ubo_bytes : Int
  packed_ubo : Bytes
}

///|
/// Unpacked representation of the 32-byte header and 64 light slots in a 5,152-byte UBO (`SWB6-046`).
#derive(Eq, Debug)
pub(all) struct UnpackedV6LightUbo {
  active_count : UInt
  overflow_count : UInt
  shadow_layer_count : UInt
  flags : UInt
  ambient_r : Float
  ambient_g : Float
  ambient_b : Float
  records : Array[PackedLightRecord]
}

///|
/// Packs one validated `V6Light` into the canonical 80-byte (`5 vec4`) little-endian record (`SWB6-046`).
pub fn pack_v6_light_record_80b(
  light : V6Light,
  shadow_slot : UInt,
) -> Result[Bytes, LightingError] {
  match light {
    Directional(l) => pack_light_record_80b(Directional(l), shadow_slot)
    Point(l) => pack_light_record_80b(Point(l), shadow_slot)
    Spot(l) => pack_light_record_80b(Spot(l), shadow_slot)
    Ambient(l) => pack_light_record_80b(Ambient(l), shadow_slot)
    Hemisphere(l) => pack_light_record_80b(Hemisphere(l), shadow_slot)
    RectArea(l) => {
      match validate_rect_area_light(l) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let (right, _, normal) = match rect_area_basis(l) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let buf = Array::make(LIGHT_RECORD_BYTES, b'\x00')
      // Row 0 (offset 0): position.xyz, width
      put_f32_le(buf, 0, l.position.x)
      put_f32_le(buf, 4, l.position.y)
      put_f32_le(buf, 8, l.position.z)
      put_f32_le(buf, 12, l.width)
      // Row 1 (offset 16): color_linear.rgb, intensity
      put_f32_le(buf, 16, l.color_linear.x)
      put_f32_le(buf, 20, l.color_linear.y)
      put_f32_le(buf, 24, l.color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      // Row 2 (offset 32): emission_direction.xyz (normalized), height
      put_f32_le(buf, 32, normal.x)
      put_f32_le(buf, 36, normal.y)
      put_f32_le(buf, 40, normal.z)
      put_f32_le(buf, 44, l.height)
      // Row 3 (offset 48): right_axis.xyz (orthonormal), reserved 0.0
      put_f32_le(buf, 48, right.x)
      put_f32_le(buf, 52, right.y)
      put_f32_le(buf, 56, right.z)
      put_f32_le(buf, 60, 0.0)
      // Row 4 (offset 64): type, stable_id, SHADOW_SLOT_NONE, flags(0)
      put_u32_le(buf, 64, LIGHT_TYPE_RECT_AREA)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, SHADOW_SLOT_NONE)
      put_u32_le(buf, 76, 0U)
      Ok(Bytes::from_array(buf))
    }
  }
}

///|
fn v6_light_visible_in_frustum(
  light : V6Light,
  frustum : CameraFrustum?,
) -> Bool {
  match frustum {
    None => true
    Some(f) =>
      match light {
        Directional(_) | Ambient(_) | Hemisphere(_) => true
        Point(l) =>
          if l.range <= 0.0 {
            true
          } else {
            sphere_visible_in_frustum(f, l.position, l.range)
          }
        Spot(l) =>
          if l.range <= 0.0 {
            true
          } else {
            sphere_visible_in_frustum(f, l.position, l.range)
          }
        RectArea(_) => true
      }
  }
}

///|
/// Total deterministic order for v6 lights (`SWB6-046`):
/// 1. `declared_priority` descending
/// 2. `quantized_importance` descending
/// 3. `stable_id` ascending
pub fn v6_selected_light_comes_before(
  a : V6SelectedLight,
  b : V6SelectedLight,
) -> Bool {
  if a.declared_priority != b.declared_priority {
    return a.declared_priority > b.declared_priority
  }
  if a.quantized_importance != b.quantized_importance {
    return a.quantized_importance > b.quantized_importance
  }
  a.light.stable_id() < b.light.stable_id()
}

///|
fn sort_v6_selected_lights(items : Array[V6SelectedLight]) -> Unit {
  let n = items.length()
  for i = 1; i < n; i = i + 1 {
    let key = items[i]
    let mut j = i
    while j > 0 && v6_selected_light_comes_before(key, items[j - 1]) {
      items[j] = items[j - 1]
      j = j - 1
    }
    items[j] = key
  }
}

///|
fn pack_v6_ubo_bytes_5152(
  selected : Array[V6SelectedLight],
  overflow_count : Int,
  shadow_layer_count : Int,
  ambient_sum : Vec3,
  active_generation : Int,
  owner_generation : Int,
) -> Result[Bytes, LightingError] {
  if selected.length() > V6_MAX_LIGHTS {
    return Err(
      ByteBudgetExceeded(
        LIGHT_HEADER_BYTES + selected.length() * LIGHT_RECORD_BYTES,
        0,
        V6_LIGHT_UBO_TOTAL_BYTES,
      ),
    )
  }
  // Verify header and all 64 record slots fit and are pairwise disjoint via v5_proofs.
  if !@v5_proofs.fits_byte_budget(
      0,
      V6_LIGHT_UBO_TOTAL_BYTES,
      V6_LIGHT_UBO_TOTAL_BYTES,
    ) {
    return Err(
      ByteBudgetExceeded(0, V6_LIGHT_UBO_TOTAL_BYTES, V6_LIGHT_UBO_TOTAL_BYTES),
    )
  }
  for i = 0; i < V6_MAX_LIGHTS; i = i + 1 {
    let (off_ok, off_i) = @v6p.light_ubo_record_offset_checked(i)
    if !off_ok {
      return Err(
        ByteBudgetExceeded(off_i, LIGHT_RECORD_BYTES, V6_LIGHT_UBO_TOTAL_BYTES),
      )
    }
    if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      owner_generation,
      owner_generation,
      0,
      LIGHT_HEADER_BYTES,
      off_i,
      LIGHT_RECORD_BYTES,
      V6_LIGHT_UBO_TOTAL_BYTES,
    ) {
      return Err(SliceOwnershipViolation(0, off_i))
    }
  }
  let buf = Array::make(V6_LIGHT_UBO_TOTAL_BYTES, b'\x00')
  put_u32_le(buf, 0, selected.length().reinterpret_as_uint())
  put_u32_le(buf, 4, overflow_count.reinterpret_as_uint())
  put_u32_le(buf, 8, shadow_layer_count.reinterpret_as_uint())
  put_u32_le(buf, 12, 0U)
  put_f32_le(buf, 16, ambient_sum.x)
  put_f32_le(buf, 20, ambient_sum.y)
  put_f32_le(buf, 24, ambient_sum.z)
  put_f32_le(buf, 28, 0.0)
  for i = 0; i < selected.length(); i = i + 1 {
    let rec = match
      pack_v6_light_record_80b(selected[i].light, selected[i].shadow_slot) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let (dst_ok, dst_base) = @v6p.light_ubo_record_offset_checked(i)
    if !dst_ok {
      return Err(
        ByteBudgetExceeded(
          dst_base, LIGHT_RECORD_BYTES, V6_LIGHT_UBO_TOTAL_BYTES,
        ),
      )
    }
    for b = 0; b < LIGHT_RECORD_BYTES; b = b + 1 {
      buf[dst_base + b] = rec[b]
    }
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Selects up to 64 lights in deterministic priority + importance + stable_id order,
/// reports exact `overflow_count`, and packs the fixed `32 + 64 * 80 = 5,152`-byte
/// little-endian std140 UBO buffer (`SWB6-046`).
pub fn select_and_pack_v6_lights_5152b(
  entries : Array[V6LightEntry],
  frustum? : CameraFrustum? = None,
  profile? : LightBudgetProfile = LightBudgetProfile::webgpu_portable(),
  active_generation? : Int = 1,
  owner_generation? : Int = 1,
) -> Result[V6LightList, LightingError] {
  let profile_cap = match compute_effective_light_capacity(profile) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let effective_capacity = if profile_cap > V6_MAX_LIGHTS {
    V6_MAX_LIGHTS
  } else {
    profile_cap
  }
  let seen_ids : Array[UInt] = []
  for entry in entries {
    match validate_v6_light(entry.light) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let id = entry.light.stable_id()
    for prev_id in seen_ids {
      if prev_id == id {
        return Err(DuplicateStableId(id))
      }
    }
    seen_ids.push(id)
    match
      quantize_importance(entry.importance_score, profile.importance_quant_scale) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let visible : Array[V6SelectedLight] = []
  let mut culled_count = 0
  for entry in entries {
    if !entry.enabled || !v6_light_visible_in_frustum(entry.light, frustum) {
      culled_count = culled_count + 1
    } else {
      let q = match
        quantize_importance(
          entry.importance_score,
          profile.importance_quant_scale,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      visible.push({
        light: entry.light,
        declared_priority: entry.declared_priority,
        quantized_importance: q,
        shadow_slot: SHADOW_SLOT_NONE,
      })
    }
  }
  sort_v6_selected_lights(visible)
  let visible_count = visible.length()
  let (cap_ok, max64_selected, max64_overflow) = @v6p.light_selection_cap_checked(
    visible_count,
  )
  if !cap_ok {
    return Err(
      InvalidRange("visible light candidate count failed 64-light cap kernel"),
    )
  }
  let take_count = if max64_selected > effective_capacity {
    effective_capacity
  } else {
    max64_selected
  }
  let selected : Array[V6SelectedLight] = []
  let selected_ids : Array[UInt] = []
  let mut ambient_sum = vec3_zero()
  for i = 0; i < take_count; i = i + 1 {
    let item = visible[i]
    selected.push(item)
    selected_ids.push(item.light.stable_id())
    match item.light {
      Ambient(a) =>
        ambient_sum = vec3_add(
          ambient_sum,
          vec3_scale(a.color_linear, a.intensity),
        )
      _ => ()
    }
  }
  let overflow_count = max64_overflow + (max64_selected - take_count)
  let packed_ubo = match
    pack_v6_ubo_bytes_5152(
      selected, overflow_count, 0, ambient_sum, active_generation, owner_generation,
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({
    active_generation,
    owner_generation,
    selected,
    selected_ids,
    effective_capacity,
    visible_count,
    culled_count,
    overflow_count,
    shadow_layer_count: 0,
    ambient_sum_linear: ambient_sum,
    header_bytes: LIGHT_HEADER_BYTES,
    record_stride_bytes: LIGHT_RECORD_BYTES,
    total_ubo_bytes: V6_LIGHT_UBO_TOTAL_BYTES,
    packed_ubo,
  })
}

///|
/// Unpacks a canonical `5,152`-byte v6 light UBO into header fields and all 64 `PackedLightRecord`s (`SWB6-046`).
pub fn unpack_v6_light_ubo_5152b(
  bytes : Bytes,
) -> Result[UnpackedV6LightUbo, LightingError] {
  if bytes.length() != V6_LIGHT_UBO_TOTAL_BYTES {
    return Err(InvalidRecordLength(bytes.length()))
  }
  let active_count = get_u32_le(bytes, 0)
  let overflow_count = get_u32_le(bytes, 4)
  let shadow_layer_count = get_u32_le(bytes, 8)
  let flags = get_u32_le(bytes, 12)
  let ambient_r = get_f32_le(bytes, 16)
  let ambient_g = get_f32_le(bytes, 20)
  let ambient_b = get_f32_le(bytes, 24)
  let records : Array[PackedLightRecord] = []
  for i = 0; i < V6_MAX_LIGHTS; i = i + 1 {
    let (off_ok, off_i) = @v6p.light_ubo_record_offset_checked(i)
    if !off_ok {
      return Err(
        ByteBudgetExceeded(off_i, LIGHT_RECORD_BYTES, V6_LIGHT_UBO_TOTAL_BYTES),
      )
    }
    let rec = match unpack_light_record_80b(bytes, off_i) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    records.push(rec)
  }
  Ok({
    active_count,
    overflow_count,
    shadow_layer_count,
    flags,
    ambient_r,
    ambient_g,
    ambient_b,
    records,
  })
}

///|
// ============================================================================
// SWB6-048: Canonical Point-Light Inverse-Square Falloff Reference Evaluator
// ============================================================================

///|
/// Canonical pure MoonBit point-light inverse-square attenuation evaluator (`SWB6-048`):
/// `falloff = 1 / max(d * d, min_dist_sq)`, multiplied by Frostbite smooth range window
/// `clamp(1 - (d / range)^4, 0, 1)^2` when `range > 0`.
/// Matches the emitted WGSL and GLSL ES 3.00 shader formula.
pub fn canonical_point_distance_attenuation(
  distance : Double,
  range : Double,
  min_dist_sq? : Double = DISTANCE_ATTENUATION_MIN_DIST_SQ,
) -> Result[Double, LightingError] {
  if !double_is_finite(distance) ||
    !double_is_finite(range) ||
    !double_is_finite(min_dist_sq) {
    return Err(NonFiniteInput("canonical_point_distance_attenuation"))
  }
  if distance < 0.0 || range < 0.0 || min_dist_sq <= 0.0 {
    return Err(
      InvalidRange(
        "canonical_point_distance_attenuation requires distance >= 0, range >= 0, min_dist_sq > 0",
      ),
    )
  }
  let d2 = distance * distance
  let denom = if d2 > min_dist_sq { d2 } else { min_dist_sq }
  let falloff = 1.0 / denom
  if range > 0.0 {
    let ratio = distance / range
    let ratio2 = ratio * ratio
    let ratio4 = ratio2 * ratio2
    let win = clamp01(1.0 - ratio4)
    Ok(falloff * win * win)
  } else {
    Ok(falloff)
  }
}

///|
/// Evaluates canonical point-light scene-linear irradiance at `sample_pos` (`SWB6-048`).
pub fn evaluate_canonical_point_irradiance(
  light : PointLight,
  sample_pos : Vec3,
  min_dist_sq? : Double = DISTANCE_ATTENUATION_MIN_DIST_SQ,
) -> Result[Vec3, LightingError] {
  if !vec3_is_finite(sample_pos) {
    return Err(NonFiniteInput("evaluate_canonical_point_irradiance"))
  }
  match validate_light(Point(light)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let dist = vec3_length(vec3_sub(sample_pos, light.position))
  let atten = match
    canonical_point_distance_attenuation(dist, light.range, min_dist_sq~) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  Ok(vec3_scale(light.color_linear, light.intensity * atten))
}

///|
// ============================================================================
// SWB6-049: LTC Rectangular Area Light Reference Evaluator
// ============================================================================

///|
/// CPU reference evaluation output for a rectangular area light via LTC (`SWB6-049`).
#derive(Eq, Debug)
pub(all) struct LtcSurfaceEval {
  form_factor_diffuse : Double
  form_factor_specular : Double
  diffuse_irradiance : Vec3
  specular_radiance : Vec3
  total_radiance : Vec3
}

///|
/// Returns the 4 world-space corners of `RectAreaLight` in CCW order facing `emission_direction`.
pub fn rect_area_light_corners(
  light : RectAreaLight,
) -> Result[FixedArray[Vec3], LightingError] {
  match validate_rect_area_light(light) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (right, up, _) = match rect_area_basis(light) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let half_w = vec3_scale(right, light.width * 0.5)
  let half_h = vec3_scale(up, light.height * 0.5)
  let p0 = vec3_sub(vec3_sub(light.position, half_w), half_h)
  let p1 = vec3_sub(vec3_add(light.position, half_w), half_h)
  let p2 = vec3_add(vec3_add(light.position, half_w), half_h)
  let p3 = vec3_add(vec3_sub(light.position, half_w), half_h)
  Ok([p0, p1, p2, p3])
}

///|
fn clip_polygon_upper_hemisphere(verts : Array[Vec3]) -> Array[Vec3] {
  let out : Array[Vec3] = []
  let n = verts.length()
  if n == 0 {
    return out
  }
  for i = 0; i < n; i = i + 1 {
    let cur = verts[i]
    let nxt = verts[(i + 1) % n]
    let cur_in = cur.z >= 0.0
    let nxt_in = nxt.z >= 0.0
    if cur_in && nxt_in {
      out.push(nxt)
    } else if cur_in && !nxt_in {
      let denom = cur.z - nxt.z
      if denom.abs() > 1.0e-12 {
        let t = cur.z / denom
        out.push(vec3_lerp(cur, nxt, t))
      }
    } else if !cur_in && nxt_in {
      let denom = nxt.z - cur.z
      if denom.abs() > 1.0e-12 {
        let t = -cur.z / denom
        out.push(vec3_lerp(cur, nxt, t))
      }
      out.push(nxt)
    }
  }
  out
}

///|
/// Analytical Heitz (2016) Stokes-theorem polygon irradiance integration over
/// transformed upper-hemisphere vertices, returning the normalized cosine form factor in `[0, 1]`.
fn ltc_integrate_clipped_polygon(transformed_corners : Array[Vec3]) -> Double {
  let clipped = clip_polygon_upper_hemisphere(transformed_corners)
  let m = clipped.length()
  if m < 3 {
    return 0.0
  }
  let unit_verts : Array[Vec3] = []
  for v in clipped {
    match vec3_normalize(v) {
      Ok(u) => unit_verts.push(u)
      Err(_) => return 0.0
    }
  }
  let mut vsum = vec3_zero()
  for i = 0; i < m; i = i + 1 {
    let u0 = unit_verts[i]
    let u1 = unit_verts[(i + 1) % m]
    let cos_t = clamp(vec3_dot(u0, u1), -1.0, 1.0)
    let theta = @math.acos(cos_t)
    let sin_t = @math.sin(theta)
    let factor = if sin_t.abs() > 1.0e-8 { theta / sin_t } else { 1.0 }
    let edge = vec3_scale(vec3_cross(u0, u1), factor)
    vsum = vec3_add(vsum, edge)
  }
  clamp01(vsum.z.abs() / (2.0 * PI))
}

///|
fn build_ltc_tangent_frame(normal : Vec3, view_dir : Vec3) -> (Vec3, Vec3, Vec3) {
  let ndotv = vec3_dot(normal, view_dir)
  let proj = vec3_sub(view_dir, vec3_scale(normal, ndotv))
  let t1 = match vec3_normalize(proj) {
    Ok(v) => v
    Err(_) => {
      let fallback = if normal.y.abs() > 0.99 {
        vec3(1.0, 0.0, 0.0)
      } else {
        vec3(0.0, 1.0, 0.0)
      }
      match vec3_normalize(vec3_cross(fallback, normal)) {
        Ok(v) => v
        Err(_) => vec3(1.0, 0.0, 0.0)
      }
    }
  }
  let t2 = vec3_cross(normal, t1)
  (t1, t2, normal)
}

///|
/// Evaluates the Heitz (2016) LTC diffuse and GGX specular shading for an admitted
/// `RectAreaLight` across width, height, orientation, and surface roughness (`SWB6-049`).
pub fn evaluate_rect_area_ltc(
  light : RectAreaLight,
  surface_pos : Vec3,
  surface_normal : Vec3,
  view_dir : Vec3,
  roughness : Double,
  f0 : Vec3,
  albedo : Vec3,
) -> Result[LtcSurfaceEval, LightingError] {
  if !vec3_is_finite(surface_pos) ||
    !vec3_is_finite(surface_normal) ||
    !vec3_is_finite(view_dir) ||
    !vec3_is_finite(f0) ||
    !vec3_is_finite(albedo) ||
    !double_is_finite(roughness) {
    return Err(NonFiniteInput("evaluate_rect_area_ltc"))
  }
  if roughness < 0.0 || roughness > 1.0 {
    return Err(InvalidRange("roughness must be in [0, 1]"))
  }
  if f0.x < 0.0 ||
    f0.y < 0.0 ||
    f0.z < 0.0 ||
    albedo.x < 0.0 ||
    albedo.y < 0.0 ||
    albedo.z < 0.0 {
    return Err(InvalidRange("f0 and albedo components must be >= 0"))
  }
  let corners = match rect_area_light_corners(light) {
    Ok(cs) => cs
    Err(e) => return Err(e)
  }
  let (_, _, light_normal) = match rect_area_basis(light) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let n = match vec3_normalize(surface_normal) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let v = match vec3_normalize(view_dir) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  // One-sided rectangular emitter radiates only into the half-space facing emission_direction.
  let to_surface = vec3_sub(surface_pos, light.position)
  if vec3_dot(to_surface, light_normal) <= 0.0 {
    return Ok({
      form_factor_diffuse: 0.0,
      form_factor_specular: 0.0,
      diffuse_irradiance: vec3_zero(),
      specular_radiance: vec3_zero(),
      total_radiance: vec3_zero(),
    })
  }
  let (t1, t2, t3) = build_ltc_tangent_frame(n, v)
  let local_diff : Array[Vec3] = []
  for i = 0; i < 4; i = i + 1 {
    let d = vec3_sub(corners[i], surface_pos)
    local_diff.push(vec3(vec3_dot(d, t1), vec3_dot(d, t2), vec3_dot(d, t3)))
  }
  // Diffuse LTC uses Minv = Identity.
  let ff_diff = ltc_integrate_clipped_polygon(local_diff)

  // Specular GGX LTC: align clamped cosine lobe toward reflection axis with roughness-controlled width.
  let alpha = clamp(roughness * roughness, 0.04, 1.0)
  let ndotv = clamp01(vec3_dot(n, v))
  let sin_v = (1.0 - ndotv * ndotv).max(0.0).sqrt()
  // Lobe peak tilts from normal (alpha=1) to mirror reflection (-sin_v, 0, ndotv) (alpha->0).
  let peak_x = -(1.0 - alpha) * sin_v
  let peak_z = ndotv + alpha * (1.0 - ndotv)
  let peak_len = (peak_x * peak_x + peak_z * peak_z).sqrt()
  let cos_b = if peak_len > 1.0e-12 { peak_z / peak_len } else { 1.0 }
  let sin_b = if peak_len > 1.0e-12 { -peak_x / peak_len } else { 0.0 }
  let inv_alpha = 1.0 / alpha
  let local_spec : Array[Vec3] = []
  for lc in local_diff {
    // Rotate around T2 so peak maps to +Z, then scale tangential axes by 1/alpha.
    let rx = (cos_b * lc.x + sin_b * lc.z) * inv_alpha
    let ry = lc.y * inv_alpha
    let rz = -sin_b * lc.x + cos_b * lc.z
    local_spec.push(vec3(rx, ry, rz))
  }
  let ff_spec = ltc_integrate_clipped_polygon(local_spec)

  // Schlick-integrated LTC norm/Fresnel factor (ltc_2 pair: t2_norm, t2_fresnel).
  let one_minus_nv = 1.0 - ndotv
  let f_schlick = one_minus_nv *
    one_minus_nv *
    one_minus_nv *
    one_minus_nv *
    one_minus_nv
  let t2_norm = 1.0 - 0.15 * alpha * (1.0 - ndotv)
  let t2_fresnel = f_schlick * (1.0 - 0.5 * roughness)
  let spec_brdf : Vec3 = {
    x: f0.x * t2_norm + (1.0 - f0.x) * t2_fresnel,
    y: f0.y * t2_norm + (1.0 - f0.y) * t2_fresnel,
    z: f0.z * t2_norm + (1.0 - f0.z) * t2_fresnel,
  }
  let light_rad = vec3_scale(light.color_linear, light.intensity)
  let diffuse_irradiance = vec3_scale(light_rad, ff_diff * PI)
  let diffuse_out : Vec3 = {
    x: light_rad.x * albedo.x * ff_diff,
    y: light_rad.y * albedo.y * ff_diff,
    z: light_rad.z * albedo.z * ff_diff,
  }
  let specular_radiance : Vec3 = {
    x: light_rad.x * spec_brdf.x * ff_spec,
    y: light_rad.y * spec_brdf.y * ff_spec,
    z: light_rad.z * spec_brdf.z * ff_spec,
  }
  let total_radiance = vec3_add(diffuse_out, specular_radiance)
  Ok({
    form_factor_diffuse: ff_diff,
    form_factor_specular: ff_spec,
    diffuse_irradiance,
    specular_radiance,
    total_radiance,
  })
}

///|
/// Convenience CPU reference diffuse irradiance helper for a `RectAreaLight` (`SWB6-049`).
pub fn evaluate_rect_area_irradiance(
  light : RectAreaLight,
  surface_pos : Vec3,
  surface_normal : Vec3,
) -> Result[Vec3, LightingError] {
  match
    evaluate_rect_area_ltc(
      light,
      surface_pos,
      surface_normal,
      surface_normal,
      1.0,
      vec3(0.04, 0.04, 0.04),
      vec3(1.0, 1.0, 1.0),
    ) {
    Ok(ev) => Ok(ev.diffuse_irradiance)
    Err(e) => Err(e)
  }
}

///|
/// Evaluates total scene-linear illumination across all 6 admitted light types in a
/// `V6LightList` at a surface point, including slot 64 (index 63) (`SWB6-046`, `SWB6-047`, `SWB6-049`).
pub fn evaluate_v6_scene_lighting_at_surface(
  light_list : V6LightList,
  surface_pos : Vec3,
  surface_normal : Vec3,
  view_dir : Vec3,
  roughness : Double,
  f0 : Vec3,
  albedo : Vec3,
  shadow_visibilities : Array[Double],
) -> Result[SurfaceLightingResult, LightingError] {
  if !vec3_is_finite(surface_pos) ||
    !vec3_is_finite(surface_normal) ||
    !vec3_is_finite(view_dir) {
    return Err(NonFiniteInput("evaluate_v6_scene_lighting_at_surface"))
  }
  let n = match vec3_normalize(surface_normal) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let count = light_list.selected.length()
  if shadow_visibilities.length() != count {
    return Err(MaskLengthMismatch(count, shadow_visibilities.length()))
  }
  let mut direct = vec3_zero()
  let mut ambient = vec3_zero()
  let mut hemi = vec3_zero()
  for i = 0; i < count; i = i + 1 {
    let vis = shadow_visibilities[i]
    if !double_is_finite(vis) || vis < 0.0 || vis > 1.0 {
      return Err(InvalidRange("shadow visibility must be in [0, 1]"))
    }
    match light_list.selected[i].light {
      Directional(l) => {
        let irr = match evaluate_directional_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let dir = match vec3_normalize(l.emission_direction) {
          Ok(d) => d
          Err(e) => return Err(e)
        }
        let ndotl = clamp01(vec3_dot(n, vec3_scale(dir, -1.0)))
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Point(l) => {
        let irr = match evaluate_canonical_point_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let to_light = vec3_sub(l.position, surface_pos)
        let dist = vec3_length(to_light)
        let ndotl = if dist > 1.0e-12 {
          clamp01(vec3_dot(n, vec3_scale(to_light, 1.0 / dist)))
        } else {
          1.0
        }
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Spot(l) => {
        let irr = match evaluate_spot_irradiance(l, surface_pos) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let to_light = vec3_sub(l.position, surface_pos)
        let dist = vec3_length(to_light)
        let ndotl = if dist > 1.0e-12 {
          clamp01(vec3_dot(n, vec3_scale(to_light, 1.0 / dist)))
        } else {
          1.0
        }
        direct = vec3_add(direct, vec3_scale(irr, ndotl * vis))
      }
      Ambient(l) => {
        let fill = match evaluate_ambient_fill(l) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        ambient = vec3_add(ambient, fill)
      }
      Hemisphere(l) => {
        let fill = match evaluate_hemisphere_fill(l, n) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        hemi = vec3_add(hemi, fill)
      }
      RectArea(l) => {
        let ev = match
          evaluate_rect_area_ltc(l, surface_pos, n, view_dir, roughness, f0, albedo) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        direct = vec3_add(direct, vec3_scale(ev.total_radiance, vis))
      }
    }
  }
  let total = vec3_add(vec3_add(direct, ambient), hemi)
  Ok({
    direct_punctual_linear: direct,
    ambient_fill_linear: ambient,
    hemisphere_fill_linear: hemi,
    total_linear: total,
  })
}

///|
// ============================================================================
// SWB6-050..053: Directional 3-4 CSM, Spot, 6-Face Point & Budget Degradation
// ============================================================================

///|
/// Fits 3 or 4 texel-snapped directional CSM cascades for a camera (`SWB6-050`).
/// Enforces the v6 3–4 cascade contract strictly (refusing `< 3` or `> 4`).
pub fn fit_v6_csm_cascades(
  profile : CsmProfile,
  camera : CameraPose,
  light_dir : Vec3,
  casters : Array[ShadowCasterDesc],
  backend : GraphicsBackend,
) -> Result[Array[CascadeFit], LightingError] {
  if profile.cascade_count < V6_CSM_MIN_CASCADES ||
    profile.cascade_count > V6_CSM_MAX_CASCADES {
    return Err(
      InvalidCascadeProfile(
        "v6 directional CSM requires 3 or 4 cascades (got " +
        profile.cascade_count.to_string() +
        ")",
      ),
    )
  }
  fit_csm_cascades_for_camera(profile, camera, light_dir, casters, backend)
}

///|
/// Contiguous depth-array layer span allocated to an admitted shadow caster (`SWB6-050`..`SWB6-053`).
#derive(Eq, Debug)
pub(all) struct ShadowLayerAllocation {
  light_stable_id : UInt
  light_kind : LightKindTag
  declared_priority : Int
  start_layer : Int
  layer_count : Int
}

///|
/// Typed degradation record emitted when a shadow-casting light cannot fit atomically
/// inside the remaining depth-array layer or memory budget (`SWB6-053`).
#derive(Eq, Debug)
pub(all) struct ShadowDegradationRecord {
  light_stable_id : UInt
  light_kind : LightKindTag
  declared_priority : Int
  requested_layers : Int
  remaining_layers : Int
  reason_code : String
  detail : String
}

///|
/// Complete v6 shadow allocation plan pairing disjoint live layer spans and concrete
/// passes with explicit degradation records (`SWB6-050`..`SWB6-053`).
#derive(Eq, Debug)
pub(all) struct V6ShadowBudgetPlan {
  active_generation : Int
  owner_generation : Int
  backend : GraphicsBackend
  depth_format : ShadowDepthFormat
  map_resolution : Int
  layer_budget : Int
  used_layers : Int
  remaining_layers : Int
  estimated_shadow_bytes : Int
  live_allocations : Array[ShadowLayerAllocation]
  degradations : Array[ShadowDegradationRecord]
  passes : Array[ShadowPassDescriptor]
  consumers : Array[ShadowConsumerEdge]
}

///|
fn required_v6_shadow_layers(light : V6Light, csm : CsmProfile) -> Int {
  match light {
    Directional(l) =>
      if l.casts_shadow {
        if l.csm_enabled { csm.cascade_count } else { 1 }
      } else {
        0
      }
    Spot(l) => if l.casts_shadow { 1 } else { 0 }
    Point(l) => if l.casts_shadow { POINT_SHADOW_FACE_COUNT } else { 0 }
    Ambient(_) | Hemisphere(_) | RectArea(_) => 0
  }
}

///|
/// Allocates pairwise-disjoint contiguous depth-array layer spans for directional CSM
/// (3–4 texel-snapped cascades), layered spot shadows (1 layer), and 6-face point
/// shadows (6 contiguous layers) in deterministic priority order (`SWB6-050`..`SWB6-053`).
///
/// Atomic all-or-nothing per caster: if only 5 layers remain and a 6-face point shadow
/// is requested, refuses partial allocation, preserves all prior disjoint spans intact,
/// and records an explicit typed `ShadowDegradationRecord`.
pub fn plan_v6_shadow_budget(
  light_list : V6LightList,
  backend : GraphicsBackend,
  budget : LightBudgetProfile,
  csm : CsmProfile,
  casters : Array[ShadowCasterDesc],
  sample_num : Int,
  sample_den : Int,
  scene_bounds : Aabb,
  active_generation? : Int = 1,
  owner_generation? : Int = 1,
) -> Result[V6ShadowBudgetPlan, LightingError] {
  if budget.max_shadow_layers < 0 || budget.max_shadow_map_resolution < 0 {
    return Err(InvalidBudgetProfile(budget.profile_id))
  }
  let pose_casters = match
    select_pose_casters(casters, sample_num, sample_den, scene_bounds) {
    Ok(cs) => cs
    Err(e) => return Err(e)
  }
  let caster_ids : Array[UInt] = []
  let mut masked_count = 0
  let mut skinned_count = 0
  for pc in pose_casters {
    caster_ids.push(pc.caster_id)
    if pc.alpha_mask_enabled {
      masked_count = masked_count + 1
    }
    if pc.is_skinned {
      skinned_count = skinned_count + 1
    }
  }
  let map_res = csm.map_resolution
  let bpp = budget.depth_format.aligned_bytes_per_texel()
  let bytes_per_layer = if map_res > 0 { map_res * map_res * bpp } else { 0 }

  // Pre-validate CSM splits when any directional CSM caster is present.
  let mut has_csm_light = false
  for sel in light_list.selected {
    match sel.light {
      Directional(l) if l.casts_shadow && l.csm_enabled => has_csm_light = true
      _ => ()
    }
  }
  let splits = if has_csm_light {
    if csm.cascade_count < V6_CSM_MIN_CASCADES ||
      csm.cascade_count > V6_CSM_MAX_CASCADES {
      return Err(
        InvalidCascadeProfile(
          "v6 directional CSM requires 3 or 4 cascades",
        ),
      )
    }
    match compute_csm_breaks(csm) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
  } else {
    []
  }

  let live_allocations : Array[ShadowLayerAllocation] = []
  let degradations : Array[ShadowDegradationRecord] = []
  let passes : Array[ShadowPassDescriptor] = []
  let read_layers : Array[Int] = []
  let dep_indices : Array[Int] = []
  let mut next_layer = 0
  let mut used_bytes = 0
  let layer_budget = budget.max_shadow_layers

  let resolution_allowed = map_res > 0 &&
    map_res <= 8192 &&
    @v5_proofs.fits_byte_budget(0, map_res, budget.max_shadow_map_resolution)

  let span_disjoint_from_live = fn(start : Int, count : Int) -> Bool {
    if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      owner_generation,
      active_generation,
      start,
      count,
      layer_budget,
      1,
      layer_budget + 1,
    ) {
      return false
    }
    for alloc in live_allocations {
      if !@v5_proofs.owns_disjoint_slice(
        active_generation,
        owner_generation,
        owner_generation,
        alloc.start_layer,
        alloc.layer_count,
        start,
        count,
        layer_budget,
      ) {
        return false
      }
    }
    true
  }

  // Selected lights are already in deterministic priority desc -> importance desc -> stable_id asc order.
  for sel in light_list.selected {
    let needed = required_v6_shadow_layers(sel.light, csm)
    if needed == 0 {
      continue
    }
    let remaining = layer_budget - next_layer
    let light_id = sel.light.stable_id()
    let kind = sel.light.kind_tag()

    if !resolution_allowed {
      degradations.push({
        light_stable_id: light_id,
        light_kind: kind,
        declared_priority: sel.declared_priority,
        requested_layers: needed,
        remaining_layers: remaining,
        reason_code: "SHADOW_RESOLUTION_EXCEEDS_PROFILE",
        detail: "requested shadow resolution exceeds active backend budget",
      })
      continue
    }
    let (span_ok, span_start, span_end) = @v6p.shadow_layer_span_alloc_checked(
      next_layer, needed, layer_budget,
    )
    if !span_ok ||
      !@v5_proofs.fits_byte_budget(next_layer, needed, layer_budget) {
      degradations.push({
        light_stable_id: light_id,
        light_kind: kind,
        declared_priority: sel.declared_priority,
        requested_layers: needed,
        remaining_layers: remaining,
        reason_code: "INSUFFICIENT_SHADOW_LAYERS",
        detail: "remaining shadow depth-array layers cannot satisfy atomic caster span",
      })
      continue
    }
    let mut mem_ok = true
    let mut trial_bytes = used_bytes
    for _k = 0; _k < needed; _k = _k + 1 {
      if !@v5_proofs.fits_byte_budget(
          trial_bytes,
          bytes_per_layer,
          budget.max_shadow_bytes,
        ) ||
        !@v5_proofs.fits_byte_budget(
          trial_bytes,
          bytes_per_layer,
          budget.max_allocation_bytes,
        ) {
        mem_ok = false
        break
      }
      trial_bytes = trial_bytes + bytes_per_layer
    }
    if !mem_ok {
      degradations.push({
        light_stable_id: light_id,
        light_kind: kind,
        declared_priority: sel.declared_priority,
        requested_layers: needed,
        remaining_layers: remaining,
        reason_code: "SHADOW_MEMORY_EXCEEDS_PROFILE",
        detail: "remaining shadow memory budget cannot admit atomic caster span",
      })
      continue
    }
    if !span_disjoint_from_live(span_start, needed) {
      degradations.push({
        light_stable_id: light_id,
        light_kind: kind,
        declared_priority: sel.declared_priority,
        requested_layers: needed,
        remaining_layers: remaining,
        reason_code: "SHADOW_SLICE_OWNERSHIP_REFUSED",
        detail: "shadow layer span failed v5_proofs::owns_disjoint_slice admission",
      })
      continue
    }

    match sel.light {
      Directional(l) => {
        let count = if l.csm_enabled { splits.length() } else { 1 }
        let single_split : CascadeSplit = {
          cascade_index: 0,
          near_distance: csm.camera_near,
          far_distance: csm.max_shadow_distance,
          break_fraction: 1.0,
        }
        for c = 0; c < count; c = c + 1 {
          let sp = if l.csm_enabled { splits[c] } else { single_split }
          let fit = match
            fit_csm_cascade(
              csm,
              sp,
              l.emission_direction,
              scene_bounds,
              scene_bounds,
              backend,
            ) {
            Ok(f) => f
            Err(e) => return Err(e)
          }
          let layer = span_start + c
          let pass_idx = passes.length()
          passes.push({
            pass_index: pass_idx,
            light_stable_id: l.stable_id,
            kind: DirectionalCascade(c, count),
            owner_generation,
            target_layer: layer,
            map_resolution: map_res,
            depth_format: budget.depth_format,
            near_plane: fit.near_plane,
            far_plane: fit.far_plane,
            view_matrix: fit.view_matrix,
            projection_matrix: fit.projection_matrix,
            pose_sample_num: sample_num,
            pose_sample_den: sample_den,
            caster_ids,
            masked_caster_count: masked_count,
            skinned_caster_count: skinned_count,
            depends_on_skin_stage: skinned_count > 0,
          })
          read_layers.push(layer)
          dep_indices.push(pass_idx)
        }
      }
      Spot(l) => {
        let proj = match build_spot_shadow_projection(l, backend) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
        let pass_idx = passes.length()
        passes.push({
          pass_index: pass_idx,
          light_stable_id: l.stable_id,
          kind: SpotPerspective,
          owner_generation,
          target_layer: span_start,
          map_resolution: map_res,
          depth_format: budget.depth_format,
          near_plane: proj.near_plane,
          far_plane: proj.far_plane,
          view_matrix: proj.view_matrix,
          projection_matrix: proj.projection_matrix,
          pose_sample_num: sample_num,
          pose_sample_den: sample_den,
          caster_ids,
          masked_caster_count: masked_count,
          skinned_caster_count: skinned_count,
          depends_on_skin_stage: skinned_count > 0,
        })
        read_layers.push(span_start)
        dep_indices.push(pass_idx)
      }
      Point(l) => {
        let cube = match build_point_cube_projection(l, backend) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
        for f = 0; f < POINT_SHADOW_FACE_COUNT; f = f + 1 {
          let fp = cube.faces[f]
          let layer = span_start + f
          let pass_idx = passes.length()
          passes.push({
            pass_index: pass_idx,
            light_stable_id: l.stable_id,
            kind: PointCubeFace(fp.face),
            owner_generation,
            target_layer: layer,
            map_resolution: map_res,
            depth_format: budget.depth_format,
            near_plane: cube.near_plane,
            far_plane: cube.far_plane,
            view_matrix: fp.view_matrix,
            projection_matrix: fp.projection_matrix,
            pose_sample_num: sample_num,
            pose_sample_den: sample_den,
            caster_ids,
            masked_caster_count: masked_count,
            skinned_caster_count: skinned_count,
            depends_on_skin_stage: skinned_count > 0,
          })
          read_layers.push(layer)
          dep_indices.push(pass_idx)
        }
      }
      Ambient(_) | Hemisphere(_) | RectArea(_) => ()
    }
    live_allocations.push({
      light_stable_id: light_id,
      light_kind: kind,
      declared_priority: sel.declared_priority,
      start_layer: span_start,
      layer_count: needed,
    })
    next_layer = span_end
    used_bytes = trial_bytes
  }

  let consumers : Array[ShadowConsumerEdge] = if passes.length() > 0 {
    [
      {
        consumer_pass_name: "opaque_masked_color",
        consumer_order_index: passes.length(),
        read_layers,
        depends_on_pass_indices: dep_indices,
      },
    ]
  } else {
    []
  }

  Ok({
    active_generation,
    owner_generation,
    backend,
    depth_format: budget.depth_format,
    map_resolution: if next_layer > 0 { map_res } else { 0 },
    layer_budget,
    used_layers: next_layer,
    remaining_layers: layer_budget - next_layer,
    estimated_shadow_bytes: used_bytes,
    live_allocations,
    degradations,
    passes,
    consumers,
  })
}

///|
/// Verifies that every live shadow allocation in `V6ShadowBudgetPlan` is contiguous,
/// pairwise disjoint within `[0, layer_budget)` via `v5_proofs::owns_disjoint_slice`,
/// atomic (6 faces for point, 1 layer for spot, 3–4 cascades for CSM), and completely
/// disjoint from the degraded caster set (`SWB6-050`..`SWB6-053`).
pub fn verify_v6_shadow_allocations_disjoint(
  plan : V6ShadowBudgetPlan,
) -> Result[Unit, ShadowPlanError] {
  if plan.active_generation != plan.owner_generation {
    return Err(StaleGeneration(plan.active_generation, plan.owner_generation))
  }
  let mut sum_layers = 0
  for i = 0; i < plan.live_allocations.length(); i = i + 1 {
    let a = plan.live_allocations[i]
    if a.start_layer < 0 ||
      a.layer_count <= 0 ||
      a.start_layer + a.layer_count > plan.layer_budget {
      return Err(LayerOutOfBounds(a.start_layer, plan.layer_budget))
    }
    match a.light_kind {
      Point =>
        if a.layer_count != POINT_SHADOW_FACE_COUNT {
          return Err(
            IncompleteLightSlices(
              a.light_stable_id,
              POINT_SHADOW_FACE_COUNT,
              a.layer_count,
            ),
          )
        }
      Spot =>
        if a.layer_count != 1 {
          return Err(IncompleteLightSlices(a.light_stable_id, 1, a.layer_count))
        }
      Directional =>
        if a.layer_count != 1 &&
          (a.layer_count < V6_CSM_MIN_CASCADES ||
          a.layer_count > V6_CSM_MAX_CASCADES) {
          return Err(
            IncompleteLightSlices(
              a.light_stable_id,
              V6_CSM_MIN_CASCADES,
              a.layer_count,
            ),
          )
        }
      Ambient | Hemisphere | RectArea =>
        return Err(IncompleteLightSlices(a.light_stable_id, 0, a.layer_count))
    }
    for j = 0; j < i; j = j + 1 {
      let b = plan.live_allocations[j]
      if !@v5_proofs.owns_disjoint_slice(
        plan.active_generation,
        plan.owner_generation,
        plan.owner_generation,
        b.start_layer,
        b.layer_count,
        a.start_layer,
        a.layer_count,
        plan.layer_budget,
      ) {
        return Err(SliceOwnershipOrOverlapViolation(b.start_layer, a.start_layer))
      }
    }
    for deg in plan.degradations {
      if deg.light_stable_id == a.light_stable_id {
        return Err(
          SliceOwnershipOrOverlapViolation(a.start_layer, a.layer_count),
        )
      }
    }
    sum_layers = sum_layers + a.layer_count
  }
  if sum_layers != plan.used_layers ||
    plan.used_layers + plan.remaining_layers != plan.layer_budget {
    return Err(LayerOutOfBounds(plan.used_layers, plan.layer_budget))
  }
  // Verify concrete passes cover exact unique layers and canonical point face order.
  let seen_layers : Array[Int] = []
  let mut idx = 0
  while idx < plan.passes.length() {
    let p = plan.passes[idx]
    if p.pass_index != idx {
      return Err(NonCanonicalPassOrder(idx))
    }
    if p.target_layer < 0 || p.target_layer >= plan.layer_budget {
      return Err(LayerOutOfBounds(p.target_layer, plan.layer_budget))
    }
    for prev in seen_layers {
      if prev == p.target_layer {
        return Err(DuplicateLayerWrite(p.target_layer))
      }
    }
    seen_layers.push(p.target_layer)
    match p.kind {
      PointCubeFace(face) => {
        // Verify 6 consecutive passes with canonical face indices 0..5.
        if face.index() == 0 {
          if idx + POINT_SHADOW_FACE_COUNT > plan.passes.length() {
            return Err(
              IncompleteLightSlices(
                p.light_stable_id,
                POINT_SHADOW_FACE_COUNT,
                plan.passes.length() - idx,
              ),
            )
          }
          for f = 1; f < POINT_SHADOW_FACE_COUNT; f = f + 1 {
            let pf = plan.passes[idx + f]
            if pf.light_stable_id != p.light_stable_id {
              return Err(
                IncompleteLightSlices(
                  p.light_stable_id,
                  POINT_SHADOW_FACE_COUNT,
                  f,
                ),
              )
            }
            match pf.kind {
              PointCubeFace(ff) =>
                if ff.index() != f {
                  return Err(WrongPointFaceOrder(p.light_stable_id, f, ff.index()))
                }
              _ =>
                return Err(
                  IncompleteLightSlices(
                    p.light_stable_id,
                    POINT_SHADOW_FACE_COUNT,
                    f,
                  ),
                )
            }
          }
        }
      }
      _ => ()
    }
    idx = idx + 1
  }
  Ok(())
}

///|
/// Binds allocated shadow base layers from `V6ShadowBudgetPlan` into `V6LightList`
/// (leaving degraded or unshadowed lights at `SHADOW_SLOT_NONE`) and repacks the
/// exact `5,152`-byte UBO (`SWB6-046`, `SWB6-053`).
pub fn bind_v6_shadow_plan_to_ubo(
  light_list : V6LightList,
  shadow_plan : V6ShadowBudgetPlan,
) -> Result[V6LightList, LightingError] {
  if light_list.active_generation != shadow_plan.active_generation ||
    light_list.owner_generation != shadow_plan.owner_generation {
    return Err(
      SliceOwnershipViolation(
        light_list.active_generation,
        shadow_plan.active_generation,
      ),
    )
  }
  let updated : Array[V6SelectedLight] = []
  for sel in light_list.selected {
    let mut slot = SHADOW_SLOT_NONE
    let id = sel.light.stable_id()
    for alloc in shadow_plan.live_allocations {
      if alloc.light_stable_id == id {
        slot = alloc.start_layer.reinterpret_as_uint()
        break
      }
    }
    updated.push({ ..sel, shadow_slot: slot })
  }
  let packed_ubo = match
    pack_v6_ubo_bytes_5152(
      updated,
      light_list.overflow_count,
      shadow_plan.used_layers,
      light_list.ambient_sum_linear,
      light_list.active_generation,
      light_list.owner_generation,
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({
    ..light_list,
    selected: updated,
    shadow_layer_count: shadow_plan.used_layers,
    packed_ubo,
  })
}
