///|
/// Jenevelle v5 Canonical Shader ABI (`N02-A` frozen interface).
///
/// Freezes the 256 B little-endian all-`vec4` material UBO layout (offsets 0..240),
/// 48 B UV table entry (max 14 entries = 672 B at WGSL group 1 binding 1 /
/// GLSL binding point 5; material UBO at WGSL group 1 binding 0 / GLSL point 4),
/// 80 B light record (5 `vec4`), logical binding groups 0..3, absent-slot sentinel,
/// dynamic alignment checks, and reflected WGSL/GLSL layout validation (`SWB5-011`,
/// `SWB5-121`).

///|
pub const ABI_SCHEMA_VERSION : String = "jenevelle-v5-shader-abi/1"

///|
pub const ABI_DESCRIPTOR_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
pub const ABI_VECTORS_SHA256 : String = "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c"

///|
pub const ABI_ENDIANNESS : String = "little"

///|
pub const VEC4_BYTES : Int = 16

///|
pub const PORTABLE_UNIFORM_OFFSET_ALIGNMENT : Int = 256

///|
pub const ABSENT_SLOT_SENTINEL : UInt = 0xFFFFFFFFU

///|
pub const ABSENT_SHADOW_SLOT_SENTINEL : UInt = 0xFFFFFFFFU

///|
pub const MATERIAL_UBO_BYTES : Int = 256

///|
pub const MATERIAL_UBO_VEC4_COUNT : Int = 16

///|
pub const MATERIAL_UBO_WGSL_GROUP : Int = 1

///|
pub const MATERIAL_UBO_WGSL_BINDING : Int = 0

///|
pub const MATERIAL_UBO_GLSL_BINDING_POINT : Int = 4

///|
pub const UV_ENTRY_BYTES : Int = 48

///|
pub const UV_ENTRY_VEC4_COUNT : Int = 3

///|
pub const UV_TABLE_MAX_ENTRIES : Int = 14

///|
pub const UV_TABLE_MAX_BYTES : Int = 672

///|
pub const UV_TABLE_ALIGNED_DYNAMIC_STRIDE_256 : Int = 768

///|
pub const UV_TABLE_WGSL_GROUP : Int = 1

///|
pub const UV_TABLE_WGSL_BINDING : Int = 1

///|
pub const UV_TABLE_GLSL_BINDING_POINT : Int = 5

///|
pub const LIGHT_RECORD_BYTES : Int = 80

///|
pub const LIGHT_RECORD_VEC4_COUNT : Int = 5

///|
pub const LIGHT_HEADER_BYTES : Int = 32

///|
pub const LIGHT_HEADER_VEC4_COUNT : Int = 2

///|
pub const LIGHT_HEADER_OFF_META : Int = 0

///|
pub const LIGHT_HEADER_OFF_AMBIENT : Int = 16

///|
pub const LIGHT_MAX_COUNT : Int = 64

///|
pub const LIGHT_FIRST_RECORD_OFFSET : Int = 32

///|
pub const LIGHT_FINAL_RECORD_OFFSET : Int = 5072

///|
pub const LIGHT_BUFFER_TOTAL_BYTES : Int = 5152

///|
pub const LIGHT_BUFFER_WGSL_GROUP : Int = 0

///|
pub const LIGHT_BUFFER_WGSL_BINDING : Int = 1

///|
pub const LIGHT_BUFFER_GLSL_BINDING_POINT : Int = 2

///|
pub const V6_MAX_JOINTS : Int = 256

///|
pub const V6_JOINT_PALETTE_BYTES : Int = 16384

///|
pub const V6_MAX_MORPH_TARGETS : Int = 32

///|
pub const LOGICAL_GROUP_COUNT : Int = 4

// Material UBO canonical byte offsets (all 16 B aligned vec4/uvec4 rows)

///|
pub const MAT_OFF_BASE_COLOR_FACTOR : Int = 0

///|
pub const MAT_OFF_EMISSIVE_RGB_STRENGTH : Int = 16

///|
pub const MAT_OFF_PBR_PARAMS : Int = 32

///|
pub const MAT_OFF_ALPHA_IOR_TRANS_THICK : Int = 48

///|
pub const MAT_OFF_ATTENUATION_RGB_DISTANCE : Int = 64

///|
pub const MAT_OFF_COAT_SPECULAR : Int = 80

///|
pub const MAT_OFF_SPECULAR_COLOR_SHEEN_ROUGH : Int = 96

///|
pub const MAT_OFF_SHEEN_COLOR_RESERVED : Int = 112

///|
pub const MAT_OFF_FLAGS_AND_UV_BASE : Int = 128

///|
pub const MAT_OFF_SLOTS_0 : Int = 144

///|
pub const MAT_OFF_SLOTS_1 : Int = 160

///|
pub const MAT_OFF_SLOTS_2 : Int = 176

///|
pub const MAT_OFF_SLOTS_3 : Int = 192

///|
pub const MAT_OFF_RESERVED_0 : Int = 208

///|
pub const MAT_OFF_RESERVED_1 : Int = 224

///|
pub const MAT_OFF_RESERVED_2 : Int = 240

// UV Table entry canonical byte offsets (48 B = 3 vec4 rows)

///|
pub const UV_OFF_AFFINE_ROW0 : Int = 0

///|
pub const UV_OFF_AFFINE_ROW1 : Int = 16

///|
pub const UV_OFF_RESOURCE_META : Int = 32

// Light record canonical byte offsets (80 B = 5 vec4 rows)

///|
pub const LIGHT_OFF_POSITION_RANGE : Int = 0

///|
pub const LIGHT_OFF_COLOR_INTENSITY : Int = 16

///|
pub const LIGHT_OFF_DIRECTION_OUTER_COS : Int = 32

///|
pub const LIGHT_OFF_INNER_COS_RESERVED : Int = 48

///|
pub const LIGHT_OFF_META : Int = 64

// Alpha modes (offset 132 u32)

///|
pub const ALPHA_MODE_OPAQUE : UInt = 0U

///|
pub const ALPHA_MODE_MASK : UInt = 1U

///|
pub const ALPHA_MODE_BLEND : UInt = 2U

// Material feature flags bitmask (offset 128 u32)

///|
pub const FEATURE_DOUBLE_SIDED : UInt = 0x0001U

///|
pub const FEATURE_UNLIT : UInt = 0x0002U

///|
pub const FEATURE_CLEARCOAT : UInt = 0x0004U

///|
pub const FEATURE_TRANSMISSION : UInt = 0x0008U

///|
pub const FEATURE_VOLUME : UInt = 0x0010U

///|
pub const FEATURE_IOR : UInt = 0x0020U

///|
pub const FEATURE_SPECULAR : UInt = 0x0040U

///|
pub const FEATURE_SHEEN : UInt = 0x0080U

///|
pub const FEATURE_EMISSIVE_STRENGTH : UInt = 0x0100U

///|
pub const FEATURE_PACKED_AO_IN_MR_R : UInt = 0x0200U

///|
pub const FEATURE_PACKED_SHEEN_ROUGH_IN_COLOR_A : UInt = 0x0400U

///|
pub const FEATURE_PACKED_SPECULAR_FACTOR_IN_COLOR_A : UInt = 0x0800U

///|
pub const FEATURE_SSAO_RECEIVER : UInt = 0x1000U

// Material presence flags bitmask (offset 136 u32)

///|
pub const PRESENCE_BASE_COLOR_TEX : UInt = 0x0001U

///|
pub const PRESENCE_METALLIC_ROUGHNESS_TEX : UInt = 0x0002U

///|
pub const PRESENCE_NORMAL_TEX : UInt = 0x0004U

///|
pub const PRESENCE_OCCLUSION_TEX : UInt = 0x0008U

///|
pub const PRESENCE_EMISSIVE_TEX : UInt = 0x0010U

///|
pub const PRESENCE_CLEARCOAT_TEX : UInt = 0x0020U

///|
pub const PRESENCE_CLEARCOAT_ROUGHNESS_TEX : UInt = 0x0040U

///|
pub const PRESENCE_CLEARCOAT_NORMAL_TEX : UInt = 0x0080U

///|
pub const PRESENCE_TRANSMISSION_TEX : UInt = 0x0100U

///|
pub const PRESENCE_THICKNESS_TEX : UInt = 0x0200U

///|
pub const PRESENCE_SPECULAR_FACTOR_TEX : UInt = 0x0400U

///|
pub const PRESENCE_SPECULAR_COLOR_TEX : UInt = 0x0800U

///|
pub const PRESENCE_SHEEN_COLOR_TEX : UInt = 0x1000U

///|
pub const PRESENCE_SHEEN_ROUGHNESS_TEX : UInt = 0x2000U

///|
pub const PRESENCE_INFINITE_ATTENUATION_DISTANCE : UInt = 0x4000U

///|
pub const PRESENCE_HAS_TANGENTS : UInt = 0x8000U

// UV entry encoding flags bitmask (UV entry offset 44 u32)

///|
pub const UV_ENC_LINEAR : UInt = 0x0000U

///|
pub const UV_ENC_SRGB_RGB : UInt = 0x0001U

///|
pub const UV_ENC_NORMAL_TANGENT_SPACE : UInt = 0x0002U

///|
pub const UV_ENC_CHANNEL_R : UInt = 0x0004U

///|
pub const UV_ENC_CHANNEL_G : UInt = 0x0008U

///|
pub const UV_ENC_CHANNEL_B : UInt = 0x0010U

///|
pub const UV_ENC_CHANNEL_A : UInt = 0x0020U

///|
pub const UV_ENC_PACKED_SHARED : UInt = 0x0040U

///|
pub const UV_ENC_RENDER_TARGET_V_FLIP_GL : UInt = 0x0080U

// Light type ordinals (light record offset 64 u32)

///|
pub const LIGHT_TYPE_DIRECTIONAL : UInt = 0U

///|
pub const LIGHT_TYPE_POINT : UInt = 1U

///|
pub const LIGHT_TYPE_SPOT : UInt = 2U

///|
pub const LIGHT_TYPE_AMBIENT : UInt = 3U

///|
pub const LIGHT_TYPE_HEMISPHERE : UInt = 4U

///|
pub const LIGHT_TYPE_RECT_AREA : UInt = 5U

// Light record flags (light record offset 76 u32)

///|
pub const LIGHT_FLAG_CASTS_SHADOW : UInt = 0x0001U

///|
pub const LIGHT_FLAG_INFINITE_RANGE : UInt = 0x0002U

///|
pub const LIGHT_FLAG_CSM_ENABLED : UInt = 0x0004U

///|
#derive(Eq, Debug)
pub(all) enum AbiError {
  NonFiniteFloat(field~ : String)
  InvalidAlphaMode(mode~ : UInt)
  InvalidSlotIndex(field~ : String, value~ : UInt)
  InconsistentInfiniteAttenuation(finite_distance~ : Double)
  InvalidByteLength(expected~ : Int, actual~ : Int)
  NonZeroReservedPadding(byte_offset~ : Int, value~ : UInt)
  UvTableOverflow(count~ : Int, max~ : Int)
  LightCountOverflow(count~ : Int, max~ : Int)
  MaterialUvFlipForbidden(entry_index~ : Int)
  InvalidUnitReference(entry_index~ : Int, field~ : String, unit~ : UInt)
  InvalidLightType(light_type~ : UInt)
  InvalidAlignment(alignment~ : Int)
  AlignmentLimitExceeded(aligned~ : Int, max_limit~ : Int)
  OffsetOutOfBounds(reason~ : String)
  UnalignedDynamicOffset(offset~ : Int, alignment~ : Int)
  ReflectedSizeMismatch(record~ : String, expected~ : Int, actual~ : Int)
  ReflectedOffsetMismatch(field~ : String, expected~ : Int, actual~ : Int)
  ReflectedStrideMismatch(record~ : String, expected~ : Int, actual~ : Int)
  ReflectedBindingMismatch(resource~ : String, expected~ : String, actual~ : String)
  SentinelMismatch(expected~ : UInt, actual~ : UInt)
}

///|
#derive(Eq, Debug)
pub(all) struct MaterialUboRecord {
  // Offset 0: Base color factor RGBA
  base_color_r : Double
  base_color_g : Double
  base_color_b : Double
  base_color_a : Double
  // Offset 16: Emissive RGB and emissive strength
  emissive_r : Double
  emissive_g : Double
  emissive_b : Double
  emissive_strength : Double
  // Offset 32: Metallic, roughness, normal scale, occlusion strength
  metallic_factor : Double
  roughness_factor : Double
  normal_scale : Double
  occlusion_strength : Double
  // Offset 48: Alpha cutoff, IOR, transmission factor, thickness
  alpha_cutoff : Double
  ior : Double
  transmission_factor : Double
  thickness_factor : Double
  // Offset 64: Attenuation RGB and finite distance (0.0 when infinite flag set)
  attenuation_r : Double
  attenuation_g : Double
  attenuation_b : Double
  finite_attenuation_distance : Double
  // Offset 80: Coat factor, coat roughness, coat normal scale, specular factor
  coat_factor : Double
  coat_roughness : Double
  coat_normal_scale : Double
  specular_factor : Double
  // Offset 96: Specular color RGB and sheen roughness
  specular_color_r : Double
  specular_color_g : Double
  specular_color_b : Double
  sheen_roughness_factor : Double
  // Offset 112: Sheen color RGB (w is reserved 0.0)
  sheen_color_r : Double
  sheen_color_g : Double
  sheen_color_b : Double
  // Offset 128: Feature flags, alpha mode, presence flags, UV table base
  feature_flags : UInt
  alpha_mode : UInt
  presence_flags : UInt
  uv_table_base : UInt
  // Offset 144: Base color, metallic roughness, normal, AO slot indices
  base_color_slot : UInt
  metallic_roughness_slot : UInt
  normal_slot : UInt
  occlusion_slot : UInt
  // Offset 160: Emissive, clearcoat, clearcoat roughness, clearcoat normal indices
  emissive_slot : UInt
  clearcoat_slot : UInt
  clearcoat_roughness_slot : UInt
  clearcoat_normal_slot : UInt
  // Offset 176: Transmission, thickness, specular factor, specular color indices
  transmission_slot : UInt
  thickness_slot : UInt
  specular_factor_slot : UInt
  specular_color_slot : UInt
  // Offset 192: Sheen color, sheen roughness (z, w reserved 0U; 208..255 reserved 0U)
  sheen_color_slot : UInt
  sheen_roughness_slot : UInt
}

///|
#derive(Eq, Debug)
pub(all) struct UvTableEntry {
  // Offset 0: (m00, m01, offset_u, reserved 0.0)
  m00 : Double
  m01 : Double
  offset_u : Double
  // Offset 16: (m10, m11, offset_v, reserved 0.0)
  m10 : Double
  m11 : Double
  offset_v : Double
  // Offset 32: (uv_set, texture_resource_index, sampler_resource_index, encoding_flags)
  uv_set : UInt
  texture_resource_index : UInt
  sampler_resource_index : UInt
  encoding_flags : UInt
}

///|
#derive(Eq, Debug)
pub(all) struct LightRecord {
  // Offset 0: Position XYZ and range
  pos_x : Double
  pos_y : Double
  pos_z : Double
  range : Double
  // Offset 16: Color RGB and intensity
  color_r : Double
  color_g : Double
  color_b : Double
  intensity : Double
  // Offset 32: Direction XYZ and outer-cone cosine
  dir_x : Double
  dir_y : Double
  dir_z : Double
  outer_cone_cos : Double
  // Offset 48: Inner-cone cosine (y, z, w reserved 0.0)
  inner_cone_cos : Double
  // Offset 64: Type, stable ID, shadow slot, flags
  light_type : UInt
  stable_id : UInt
  shadow_slot : UInt
  flags : UInt
}

///|
#derive(Eq, Debug)
pub(all) struct LogicalGroupBinding {
  group_index : Int
  name : String
  wgsl_placement : String
  glsl_mapping : String
  glsl_ubo_points : Array[Int]
  fixed_fragment_units : Array[Int]
}

///|
#derive(Eq, Debug)
pub(all) struct ReflectedFieldOffset {
  name : String
  byte_offset : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ReflectedAbiLayout {
  material_ubo_bytes : Int
  material_ubo_wgsl_group : Int
  material_ubo_wgsl_binding : Int
  material_ubo_glsl_point : Int
  uv_entry_bytes : Int
  uv_entry_stride : Int
  uv_table_max_entries : Int
  uv_table_wgsl_group : Int
  uv_table_wgsl_binding : Int
  uv_table_glsl_point : Int
  light_header_bytes : Int
  light_record_bytes : Int
  light_record_stride : Int
  light_max_count : Int
  light_first_record_offset : Int
  light_final_record_offset : Int
  light_buffer_total_bytes : Int
  light_buffer_wgsl_group : Int
  light_buffer_wgsl_binding : Int
  light_buffer_glsl_point : Int
  absent_slot_sentinel : UInt
  material_field_offsets : Array[ReflectedFieldOffset]
  dynamic_offset_example : Int
}

///|
fn double_is_finite(x : Double) -> Bool {
  !(x.is_nan() || x.is_inf())
}

///|
/// Rounds a finite Double to canonical binary32 Float (normalizing -0.0 to +0.0).
pub fn canonical_f32_from_double(
  field : String,
  v : Double,
) -> Result[Float, AbiError] {
  if !double_is_finite(v) {
    return Err(NonFiniteFloat(field~))
  }
  let f = Float::from_double(v)
  if !f.is_finite() {
    return Err(NonFiniteFloat(field~))
  }
  let norm = if f == (0.0 : Float) { (0.0 : Float) } else { f }
  Ok(norm)
}

///|
fn put_u32_le(buf : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn get_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint()
  let b1 = bytes[off + 1].to_uint()
  let b2 = bytes[off + 2].to_uint()
  let b3 = bytes[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn put_f32_checked(
  buf : FixedArray[Byte],
  off : Int,
  field : String,
  v : Double,
) -> Result[Unit, AbiError] {
  match canonical_f32_from_double(field, v) {
    Ok(f) => {
      put_u32_le(buf, off, f.reinterpret_as_uint())
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
fn get_f32_checked(
  bytes : Bytes,
  off : Int,
  field : String,
) -> Result[Double, AbiError] {
  let bits = get_u32_le(bytes, off)
  let f = Float::reinterpret_from_uint(bits)
  if !f.is_finite() {
    return Err(NonFiniteFloat(field~))
  }
  let norm = if f == (0.0 : Float) { (0.0 : Float) } else { f }
  Ok(norm.to_double())
}

///|
fn validate_slot_index(field : String, idx : UInt) -> Result[Unit, AbiError] {
  if idx == ABSENT_SLOT_SENTINEL || idx < UV_TABLE_MAX_ENTRIES.reinterpret_as_uint() {
    Ok(())
  } else {
    Err(InvalidSlotIndex(field~, value=idx))
  }
}

///|
/// Returns lowercase hexadecimal representation of a `Bytes` buffer.
pub fn bytes_to_hex(bytes : Bytes) -> String {
  let hex_chars = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i].to_int()
    let hi = (b >> 4) & 0xF
    let lo = b & 0xF
    sb.write_char(hex_chars[hi].to_int().unsafe_to_char())
    sb.write_char(hex_chars[lo].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Computes the canonical 64-lowercase-hex SHA-256 digest of a byte sequence.
pub fn sha256_bytes_hex(bytes : Bytes) -> String {
  @idb.sha256_bytes(bytes)
}

///|
/// Computes the canonical 64-lowercase-hex SHA-256 digest of a UTF-8 string.
pub fn sha256_string_hex(text : String) -> String {
  @idb.sha256_string(text)
}

///|
/// Returns the canonical glTF 2.0 default PBR material record with all texture slots absent.
pub fn default_material_ubo_record() -> MaterialUboRecord {
  {
    base_color_r: 1.0,
    base_color_g: 1.0,
    base_color_b: 1.0,
    base_color_a: 1.0,
    emissive_r: 0.0,
    emissive_g: 0.0,
    emissive_b: 0.0,
    emissive_strength: 1.0,
    metallic_factor: 1.0,
    roughness_factor: 1.0,
    normal_scale: 1.0,
    occlusion_strength: 1.0,
    alpha_cutoff: 0.5,
    ior: 1.5,
    transmission_factor: 0.0,
    thickness_factor: 0.0,
    attenuation_r: 1.0,
    attenuation_g: 1.0,
    attenuation_b: 1.0,
    finite_attenuation_distance: 0.0,
    coat_factor: 0.0,
    coat_roughness: 0.0,
    coat_normal_scale: 1.0,
    specular_factor: 1.0,
    specular_color_r: 1.0,
    specular_color_g: 1.0,
    specular_color_b: 1.0,
    sheen_roughness_factor: 0.0,
    sheen_color_r: 0.0,
    sheen_color_g: 0.0,
    sheen_color_b: 0.0,
    feature_flags: 0U,
    alpha_mode: ALPHA_MODE_OPAQUE,
    presence_flags: PRESENCE_INFINITE_ATTENUATION_DISTANCE,
    uv_table_base: 0U,
    base_color_slot: ABSENT_SLOT_SENTINEL,
    metallic_roughness_slot: ABSENT_SLOT_SENTINEL,
    normal_slot: ABSENT_SLOT_SENTINEL,
    occlusion_slot: ABSENT_SLOT_SENTINEL,
    emissive_slot: ABSENT_SLOT_SENTINEL,
    clearcoat_slot: ABSENT_SLOT_SENTINEL,
    clearcoat_roughness_slot: ABSENT_SLOT_SENTINEL,
    clearcoat_normal_slot: ABSENT_SLOT_SENTINEL,
    transmission_slot: ABSENT_SLOT_SENTINEL,
    thickness_slot: ABSENT_SLOT_SENTINEL,
    specular_factor_slot: ABSENT_SLOT_SENTINEL,
    specular_color_slot: ABSENT_SLOT_SENTINEL,
    sheen_color_slot: ABSENT_SLOT_SENTINEL,
    sheen_roughness_slot: ABSENT_SLOT_SENTINEL,
  }
}

///|
/// Packs a validated `MaterialUboRecord` into the canonical 256 B little-endian all-vec4 buffer.
pub fn pack_material_ubo(record : MaterialUboRecord) -> Result[Bytes, AbiError] {
  if record.alpha_mode > ALPHA_MODE_BLEND {
    return Err(InvalidAlphaMode(mode=record.alpha_mode))
  }
  if (record.presence_flags & PRESENCE_INFINITE_ATTENUATION_DISTANCE) != 0U &&
    record.finite_attenuation_distance != 0.0 {
    return Err(
      InconsistentInfiniteAttenuation(
        finite_distance=record.finite_attenuation_distance,
      ),
    )
  }
  // Validate all 14 local slot indices
  let slots : Array[(String, UInt)] = [
    ("base_color_slot", record.base_color_slot),
    ("metallic_roughness_slot", record.metallic_roughness_slot),
    ("normal_slot", record.normal_slot),
    ("occlusion_slot", record.occlusion_slot),
    ("emissive_slot", record.emissive_slot),
    ("clearcoat_slot", record.clearcoat_slot),
    ("clearcoat_roughness_slot", record.clearcoat_roughness_slot),
    ("clearcoat_normal_slot", record.clearcoat_normal_slot),
    ("transmission_slot", record.transmission_slot),
    ("thickness_slot", record.thickness_slot),
    ("specular_factor_slot", record.specular_factor_slot),
    ("specular_color_slot", record.specular_color_slot),
    ("sheen_color_slot", record.sheen_color_slot),
    ("sheen_roughness_slot", record.sheen_roughness_slot),
  ]
  for i = 0; i < slots.length(); i = i + 1 {
    let (name, idx) = slots[i]
    match validate_slot_index(name, idx) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let buf : FixedArray[Byte] = FixedArray::make(MATERIAL_UBO_BYTES, b'\x00')
  let floats : Array[(Int, String, Double)] = [
    // Offset 0: Base color factor RGBA
    (0, "base_color_r", record.base_color_r),
    (4, "base_color_g", record.base_color_g),
    (8, "base_color_b", record.base_color_b),
    (12, "base_color_a", record.base_color_a),
    // Offset 16: Emissive RGB and emissive strength
    (16, "emissive_r", record.emissive_r),
    (20, "emissive_g", record.emissive_g),
    (24, "emissive_b", record.emissive_b),
    (28, "emissive_strength", record.emissive_strength),
    // Offset 32: Metallic, roughness, normal scale, occlusion strength
    (32, "metallic_factor", record.metallic_factor),
    (36, "roughness_factor", record.roughness_factor),
    (40, "normal_scale", record.normal_scale),
    (44, "occlusion_strength", record.occlusion_strength),
    // Offset 48: Alpha cutoff, IOR, transmission factor, thickness
    (48, "alpha_cutoff", record.alpha_cutoff),
    (52, "ior", record.ior),
    (56, "transmission_factor", record.transmission_factor),
    (60, "thickness_factor", record.thickness_factor),
    // Offset 64: Attenuation RGB and finite distance
    (64, "attenuation_r", record.attenuation_r),
    (68, "attenuation_g", record.attenuation_g),
    (72, "attenuation_b", record.attenuation_b),
    (76, "finite_attenuation_distance", record.finite_attenuation_distance),
    // Offset 80: Coat factor, coat roughness, coat normal scale, specular factor
    (80, "coat_factor", record.coat_factor),
    (84, "coat_roughness", record.coat_roughness),
    (88, "coat_normal_scale", record.coat_normal_scale),
    (92, "specular_factor", record.specular_factor),
    // Offset 96: Specular color RGB and sheen roughness
    (96, "specular_color_r", record.specular_color_r),
    (100, "specular_color_g", record.specular_color_g),
    (104, "specular_color_b", record.specular_color_b),
    (108, "sheen_roughness_factor", record.sheen_roughness_factor),
    // Offset 112: Sheen color RGB (offset 124 reserved zero)
    (112, "sheen_color_r", record.sheen_color_r),
    (116, "sheen_color_g", record.sheen_color_g),
    (120, "sheen_color_b", record.sheen_color_b),
  ]
  for i = 0; i < floats.length(); i = i + 1 {
    let (off, name, v) = floats[i]
    match put_f32_checked(buf, off, name, v) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Offset 124: reserved float lane = 0x00000000U
  put_u32_le(buf, 124, 0U)
  // Offset 128: flags and UV table base
  put_u32_le(buf, 128, record.feature_flags)
  put_u32_le(buf, 132, record.alpha_mode)
  put_u32_le(buf, 136, record.presence_flags)
  put_u32_le(buf, 140, record.uv_table_base)
  // Offset 144..199: 14 local slot indices
  put_u32_le(buf, 144, record.base_color_slot)
  put_u32_le(buf, 148, record.metallic_roughness_slot)
  put_u32_le(buf, 152, record.normal_slot)
  put_u32_le(buf, 156, record.occlusion_slot)
  put_u32_le(buf, 160, record.emissive_slot)
  put_u32_le(buf, 164, record.clearcoat_slot)
  put_u32_le(buf, 168, record.clearcoat_roughness_slot)
  put_u32_le(buf, 172, record.clearcoat_normal_slot)
  put_u32_le(buf, 176, record.transmission_slot)
  put_u32_le(buf, 180, record.thickness_slot)
  put_u32_le(buf, 184, record.specular_factor_slot)
  put_u32_le(buf, 188, record.specular_color_slot)
  put_u32_le(buf, 192, record.sheen_color_slot)
  put_u32_le(buf, 196, record.sheen_roughness_slot)
  // Offset 200..255: reserved u32 slots and reserved vectors (208, 224, 240) MUST be zero
  let mut off = 200
  while off < MATERIAL_UBO_BYTES {
    put_u32_le(buf, off, 0U)
    off = off + 4
  }
  Ok(Bytes::makei(MATERIAL_UBO_BYTES, fn(i) { buf[i] }))
}

///|
/// Validates and unpacks a 256 B material UBO payload, refusing nonzero reserved padding,
/// non-finite floats, invalid alpha modes, or out-of-range local slot indices (`SWB5-011`).
pub fn validate_material_ubo_bytes(
  bytes : Bytes,
) -> Result[MaterialUboRecord, AbiError] {
  if bytes.length() != MATERIAL_UBO_BYTES {
    return Err(
      InvalidByteLength(expected=MATERIAL_UBO_BYTES, actual=bytes.length()),
    )
  }
  // Check all reserved u32 lanes are strictly zero: 124, 200, 204, 208..252
  let reserved_w = get_u32_le(bytes, 124)
  if reserved_w != 0U {
    return Err(NonZeroReservedPadding(byte_offset=124, value=reserved_w))
  }
  let mut r_off = 200
  while r_off < MATERIAL_UBO_BYTES {
    let rv = get_u32_le(bytes, r_off)
    if rv != 0U {
      return Err(NonZeroReservedPadding(byte_offset=r_off, value=rv))
    }
    r_off = r_off + 4
  }
  let alpha_mode = get_u32_le(bytes, 132)
  if alpha_mode > ALPHA_MODE_BLEND {
    return Err(InvalidAlphaMode(mode=alpha_mode))
  }
  let base_color_r = match get_f32_checked(bytes, 0, "base_color_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let base_color_g = match get_f32_checked(bytes, 4, "base_color_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let base_color_b = match get_f32_checked(bytes, 8, "base_color_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let base_color_a = match get_f32_checked(bytes, 12, "base_color_a") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let emissive_r = match get_f32_checked(bytes, 16, "emissive_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let emissive_g = match get_f32_checked(bytes, 20, "emissive_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let emissive_b = match get_f32_checked(bytes, 24, "emissive_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let emissive_strength = match get_f32_checked(bytes, 28, "emissive_strength") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let metallic_factor = match get_f32_checked(bytes, 32, "metallic_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let roughness_factor = match get_f32_checked(bytes, 36, "roughness_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let normal_scale = match get_f32_checked(bytes, 40, "normal_scale") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let occlusion_strength = match
    get_f32_checked(bytes, 44, "occlusion_strength") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let alpha_cutoff = match get_f32_checked(bytes, 48, "alpha_cutoff") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ior = match get_f32_checked(bytes, 52, "ior") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let transmission_factor = match
    get_f32_checked(bytes, 56, "transmission_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let thickness_factor = match get_f32_checked(bytes, 60, "thickness_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let attenuation_r = match get_f32_checked(bytes, 64, "attenuation_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let attenuation_g = match get_f32_checked(bytes, 68, "attenuation_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let attenuation_b = match get_f32_checked(bytes, 72, "attenuation_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let finite_attenuation_distance = match
    get_f32_checked(bytes, 76, "finite_attenuation_distance") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let coat_factor = match get_f32_checked(bytes, 80, "coat_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let coat_roughness = match get_f32_checked(bytes, 84, "coat_roughness") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let coat_normal_scale = match get_f32_checked(bytes, 88, "coat_normal_scale") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let specular_factor = match get_f32_checked(bytes, 92, "specular_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let specular_color_r = match get_f32_checked(bytes, 96, "specular_color_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let specular_color_g = match get_f32_checked(bytes, 100, "specular_color_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let specular_color_b = match get_f32_checked(bytes, 104, "specular_color_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sheen_roughness_factor = match
    get_f32_checked(bytes, 108, "sheen_roughness_factor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sheen_color_r = match get_f32_checked(bytes, 112, "sheen_color_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sheen_color_g = match get_f32_checked(bytes, 116, "sheen_color_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sheen_color_b = match get_f32_checked(bytes, 120, "sheen_color_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let feature_flags = get_u32_le(bytes, 128)
  let presence_flags = get_u32_le(bytes, 136)
  let uv_table_base = get_u32_le(bytes, 140)
  if (presence_flags & PRESENCE_INFINITE_ATTENUATION_DISTANCE) != 0U &&
    finite_attenuation_distance != 0.0 {
    return Err(
      InconsistentInfiniteAttenuation(
        finite_distance=finite_attenuation_distance,
      ),
    )
  }
  let slot_names : Array[(String, Int)] = [
    ("base_color_slot", 144),
    ("metallic_roughness_slot", 148),
    ("normal_slot", 152),
    ("occlusion_slot", 156),
    ("emissive_slot", 160),
    ("clearcoat_slot", 164),
    ("clearcoat_roughness_slot", 168),
    ("clearcoat_normal_slot", 172),
    ("transmission_slot", 176),
    ("thickness_slot", 180),
    ("specular_factor_slot", 184),
    ("specular_color_slot", 188),
    ("sheen_color_slot", 192),
    ("sheen_roughness_slot", 196),
  ]
  for i = 0; i < slot_names.length(); i = i + 1 {
    let (name, off) = slot_names[i]
    let v = get_u32_le(bytes, off)
    match validate_slot_index(name, v) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok({
    base_color_r,
    base_color_g,
    base_color_b,
    base_color_a,
    emissive_r,
    emissive_g,
    emissive_b,
    emissive_strength,
    metallic_factor,
    roughness_factor,
    normal_scale,
    occlusion_strength,
    alpha_cutoff,
    ior,
    transmission_factor,
    thickness_factor,
    attenuation_r,
    attenuation_g,
    attenuation_b,
    finite_attenuation_distance,
    coat_factor,
    coat_roughness,
    coat_normal_scale,
    specular_factor,
    specular_color_r,
    specular_color_g,
    specular_color_b,
    sheen_roughness_factor,
    sheen_color_r,
    sheen_color_g,
    sheen_color_b,
    feature_flags,
    alpha_mode,
    presence_flags,
    uv_table_base,
    base_color_slot: get_u32_le(bytes, 144),
    metallic_roughness_slot: get_u32_le(bytes, 148),
    normal_slot: get_u32_le(bytes, 152),
    occlusion_slot: get_u32_le(bytes, 156),
    emissive_slot: get_u32_le(bytes, 160),
    clearcoat_slot: get_u32_le(bytes, 164),
    clearcoat_roughness_slot: get_u32_le(bytes, 168),
    clearcoat_normal_slot: get_u32_le(bytes, 172),
    transmission_slot: get_u32_le(bytes, 176),
    thickness_slot: get_u32_le(bytes, 180),
    specular_factor_slot: get_u32_le(bytes, 184),
    specular_color_slot: get_u32_le(bytes, 188),
    sheen_color_slot: get_u32_le(bytes, 192),
    sheen_roughness_slot: get_u32_le(bytes, 196),
  })
}

///|
/// Builds an identity UV table entry for the given UV set, texture/sampler unit indices,
/// and encoding flags.
pub fn identity_uv_entry(
  uv_set : UInt,
  texture_resource_index : UInt,
  sampler_resource_index : UInt,
  encoding_flags : UInt,
) -> UvTableEntry {
  {
    m00: 1.0,
    m01: 0.0,
    offset_u: 0.0,
    m10: 0.0,
    m11: 1.0,
    offset_v: 0.0,
    uv_set,
    texture_resource_index,
    sampler_resource_index,
    encoding_flags,
  }
}

///|
/// Builds a `KHR_texture_transform` UV table entry implementing
/// `offset + R(rotation) * (scale * uv)` per glTF 2.0 specification.
pub fn trs_uv_entry(
  offset_u : Double,
  offset_v : Double,
  rotation_rad : Double,
  scale_u : Double,
  scale_v : Double,
  uv_set : UInt,
  texture_resource_index : UInt,
  sampler_resource_index : UInt,
  encoding_flags : UInt,
) -> Result[UvTableEntry, AbiError] {
  if !double_is_finite(offset_u) {
    return Err(NonFiniteFloat(field="offset_u"))
  }
  if !double_is_finite(offset_v) {
    return Err(NonFiniteFloat(field="offset_v"))
  }
  if !double_is_finite(rotation_rad) {
    return Err(NonFiniteFloat(field="rotation_rad"))
  }
  if !double_is_finite(scale_u) {
    return Err(NonFiniteFloat(field="scale_u"))
  }
  if !double_is_finite(scale_v) {
    return Err(NonFiniteFloat(field="scale_v"))
  }
  let c = @math.cos(rotation_rad)
  let s = @math.sin(rotation_rad)
  Ok({
    m00: c * scale_u,
    m01: s * scale_v,
    offset_u,
    m10: -s * scale_u,
    m11: c * scale_v,
    offset_v,
    uv_set,
    texture_resource_index,
    sampler_resource_index,
    encoding_flags,
  })
}

///|
/// Evaluates the 2D affine transform encoded in a `UvTableEntry` on `(u, v)`.
pub fn apply_uv_entry(entry : UvTableEntry, u : Double, v : Double) -> (Double, Double) {
  let u_out = entry.m00 * u + entry.m01 * v + entry.offset_u
  let v_out = entry.m10 * u + entry.m11 * v + entry.offset_v
  (u_out, v_out)
}

///|
/// Packs 0..14 UV table entries into a canonical little-endian byte buffer (48 B per entry,
/// max 672 B). Refuses `entries.length() > 14`, non-finite floats, forbidden render-target
/// V-flip flags on imported material UVs, or out-of-range texture/sampler unit indices (`SWB5-011`).
pub fn pack_uv_table(entries : Array[UvTableEntry]) -> Result[Bytes, AbiError] {
  let count = entries.length()
  if count > UV_TABLE_MAX_ENTRIES {
    return Err(UvTableOverflow(count~, max=UV_TABLE_MAX_ENTRIES))
  }
  let total_bytes = count * UV_ENTRY_BYTES
  let buf : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  let max_unit = FRAGMENT_MAX_TEXTURES.reinterpret_as_uint()
  for i = 0; i < count; i = i + 1 {
    let e = entries[i]
    if (e.encoding_flags & UV_ENC_RENDER_TARGET_V_FLIP_GL) != 0U {
      return Err(MaterialUvFlipForbidden(entry_index=i))
    }
    if e.texture_resource_index != ABSENT_SLOT_SENTINEL &&
      e.texture_resource_index >= max_unit {
      return Err(
        InvalidUnitReference(
          entry_index=i,
          field="texture_resource_index",
          unit=e.texture_resource_index,
        ),
      )
    }
    if e.sampler_resource_index != ABSENT_SLOT_SENTINEL &&
      e.sampler_resource_index >= max_unit {
      return Err(
        InvalidUnitReference(
          entry_index=i,
          field="sampler_resource_index",
          unit=e.sampler_resource_index,
        ),
      )
    }
    let base = i * UV_ENTRY_BYTES
    match put_f32_checked(buf, base + 0, "m00", e.m00) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    match put_f32_checked(buf, base + 4, "m01", e.m01) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    match put_f32_checked(buf, base + 8, "offset_u", e.offset_u) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    put_u32_le(buf, base + 12, 0U)
    match put_f32_checked(buf, base + 16, "m10", e.m10) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    match put_f32_checked(buf, base + 20, "m11", e.m11) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    match put_f32_checked(buf, base + 24, "offset_v", e.offset_v) {
      Ok(_) => ()
      Err(err) => return Err(err)
    }
    put_u32_le(buf, base + 28, 0U)
    put_u32_le(buf, base + 32, e.uv_set)
    put_u32_le(buf, base + 36, e.texture_resource_index)
    put_u32_le(buf, base + 40, e.sampler_resource_index)
    put_u32_le(buf, base + 44, e.encoding_flags)
  }
  Ok(Bytes::makei(total_bytes, fn(i) { buf[i] }))
}

///|
/// Validates and unpacks a canonical UV table byte buffer (multiple of 48 B, <= 672 B).
pub fn validate_uv_table_bytes(
  bytes : Bytes,
) -> Result[Array[UvTableEntry], AbiError] {
  let len = bytes.length()
  if len % UV_ENTRY_BYTES != 0 {
    return Err(
      InvalidByteLength(
        expected=(len / UV_ENTRY_BYTES) * UV_ENTRY_BYTES,
        actual=len,
      ),
    )
  }
  let count = len / UV_ENTRY_BYTES
  if count > UV_TABLE_MAX_ENTRIES {
    return Err(UvTableOverflow(count~, max=UV_TABLE_MAX_ENTRIES))
  }
  let max_unit = FRAGMENT_MAX_TEXTURES.reinterpret_as_uint()
  let out : Array[UvTableEntry] = []
  for i = 0; i < count; i = i + 1 {
    let base = i * UV_ENTRY_BYTES
    let r0w = get_u32_le(bytes, base + 12)
    if r0w != 0U {
      return Err(NonZeroReservedPadding(byte_offset=base + 12, value=r0w))
    }
    let r1w = get_u32_le(bytes, base + 28)
    if r1w != 0U {
      return Err(NonZeroReservedPadding(byte_offset=base + 28, value=r1w))
    }
    let m00 = match get_f32_checked(bytes, base + 0, "m00") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let m01 = match get_f32_checked(bytes, base + 4, "m01") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let offset_u = match get_f32_checked(bytes, base + 8, "offset_u") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let m10 = match get_f32_checked(bytes, base + 16, "m10") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let m11 = match get_f32_checked(bytes, base + 20, "m11") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let offset_v = match get_f32_checked(bytes, base + 24, "offset_v") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let uv_set = get_u32_le(bytes, base + 32)
    let texture_resource_index = get_u32_le(bytes, base + 36)
    let sampler_resource_index = get_u32_le(bytes, base + 40)
    let encoding_flags = get_u32_le(bytes, base + 44)
    if (encoding_flags & UV_ENC_RENDER_TARGET_V_FLIP_GL) != 0U {
      return Err(MaterialUvFlipForbidden(entry_index=i))
    }
    if texture_resource_index != ABSENT_SLOT_SENTINEL &&
      texture_resource_index >= max_unit {
      return Err(
        InvalidUnitReference(
          entry_index=i,
          field="texture_resource_index",
          unit=texture_resource_index,
        ),
      )
    }
    if sampler_resource_index != ABSENT_SLOT_SENTINEL &&
      sampler_resource_index >= max_unit {
      return Err(
        InvalidUnitReference(
          entry_index=i,
          field="sampler_resource_index",
          unit=sampler_resource_index,
        ),
      )
    }
    out.push({
      m00,
      m01,
      offset_u,
      m10,
      m11,
      offset_v,
      uv_set,
      texture_resource_index,
      sampler_resource_index,
      encoding_flags,
    })
  }
  Ok(out)
}

///|
/// Packs an 80 B canonical light record (5 aligned `vec4` rows).
/// Admits the six canonical light types (`0..=5`: directional, point, spot,
/// ambient, hemisphere, rectangular area) and refuses any unknown tag (`SWB6-047`).
pub fn pack_light_record(light : LightRecord) -> Result[Bytes, AbiError] {
  if light.light_type > LIGHT_TYPE_RECT_AREA {
    return Err(InvalidLightType(light_type=light.light_type))
  }
  let buf : FixedArray[Byte] = FixedArray::make(LIGHT_RECORD_BYTES, b'\x00')
  let floats : Array[(Int, String, Double)] = [
    (0, "pos_x", light.pos_x),
    (4, "pos_y", light.pos_y),
    (8, "pos_z", light.pos_z),
    (12, "range", light.range),
    (16, "color_r", light.color_r),
    (20, "color_g", light.color_g),
    (24, "color_b", light.color_b),
    (28, "intensity", light.intensity),
    (32, "dir_x", light.dir_x),
    (36, "dir_y", light.dir_y),
    (40, "dir_z", light.dir_z),
    (44, "outer_cone_cos", light.outer_cone_cos),
    (48, "inner_cone_cos", light.inner_cone_cos),
  ]
  for i = 0; i < floats.length(); i = i + 1 {
    let (off, name, v) = floats[i]
    match put_f32_checked(buf, off, name, v) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Offsets 52, 56, 60: reserved zero
  put_u32_le(buf, 52, 0U)
  put_u32_le(buf, 56, 0U)
  put_u32_le(buf, 60, 0U)
  // Offset 64: (light_type, stable_id, shadow_slot, flags)
  put_u32_le(buf, 64, light.light_type)
  put_u32_le(buf, 68, light.stable_id)
  put_u32_le(buf, 72, light.shadow_slot)
  put_u32_le(buf, 76, light.flags)
  Ok(Bytes::makei(LIGHT_RECORD_BYTES, fn(i) { buf[i] }))
}

///|
/// Validates and unpacks an 80 B light record byte buffer.
pub fn validate_light_record_bytes(
  bytes : Bytes,
) -> Result[LightRecord, AbiError] {
  if bytes.length() != LIGHT_RECORD_BYTES {
    return Err(
      InvalidByteLength(expected=LIGHT_RECORD_BYTES, actual=bytes.length()),
    )
  }
  for off = 52; off <= 60; off = off + 4 {
    let rv = get_u32_le(bytes, off)
    if rv != 0U {
      return Err(NonZeroReservedPadding(byte_offset=off, value=rv))
    }
  }
  let light_type = get_u32_le(bytes, 64)
  if light_type > LIGHT_TYPE_RECT_AREA {
    return Err(InvalidLightType(light_type~))
  }
  let pos_x = match get_f32_checked(bytes, 0, "pos_x") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pos_y = match get_f32_checked(bytes, 4, "pos_y") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pos_z = match get_f32_checked(bytes, 8, "pos_z") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let range = match get_f32_checked(bytes, 12, "range") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let color_r = match get_f32_checked(bytes, 16, "color_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let color_g = match get_f32_checked(bytes, 20, "color_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let color_b = match get_f32_checked(bytes, 24, "color_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let intensity = match get_f32_checked(bytes, 28, "intensity") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dir_x = match get_f32_checked(bytes, 32, "dir_x") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dir_y = match get_f32_checked(bytes, 36, "dir_y") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dir_z = match get_f32_checked(bytes, 40, "dir_z") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let outer_cone_cos = match get_f32_checked(bytes, 44, "outer_cone_cos") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let inner_cone_cos = match get_f32_checked(bytes, 48, "inner_cone_cos") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    pos_x,
    pos_y,
    pos_z,
    range,
    color_r,
    color_g,
    color_b,
    intensity,
    dir_x,
    dir_y,
    dir_z,
    outer_cone_cos,
    inner_cone_cos,
    light_type,
    stable_id: get_u32_le(bytes, 68),
    shadow_slot: get_u32_le(bytes, 72),
    flags: get_u32_le(bytes, 76),
  })
}

///|
/// Returns the frozen table of logical binding groups 0..3 matching `design.md` lines 68..73.
pub fn canonical_logical_groups() -> Array[LogicalGroupBinding] {
  [
    {
      group_index: 0,
      name: "frame_camera_light_env",
      wgsl_placement: "group(0): frame, camera, light header/array, environment uniforms, resolved IBL bindings",
      glsl_mapping: "Frame/Camera/Light UBO points 0..3 and fixed IBL sampler units 11..13",
      glsl_ubo_points: [0, 1, 2, 3],
      fixed_fragment_units: [11, 12, 13],
    },
    {
      group_index: 1,
      name: "material_and_uv",
      wgsl_placement: "group(1): binding 0 material UBO (256 B), binding 1 bounded UV UBO (<= 672 B), remaining fragment bindings per variant",
      glsl_mapping: "Material UBO point 4, UV UBO point 5, fragment material units 0..10, shadow array unit 14, contextual unit 15 (SSAO in opaque / opaque snapshot in transmissive)",
      glsl_ubo_points: [4, 5],
      fixed_fragment_units: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 14, 15],
    },
    {
      group_index: 2,
      name: "object_skin_instance",
      wgsl_placement: "group(2): object transform, 256-joint read-only storage palette, 32-target morph delta storage, and instance payload",
      glsl_mapping: "Object UBO point 6, vertex RGBA32F 256-joint palette & 32-target morph textures (budgeted under SWB6-021), and per-instance attributes",
      glsl_ubo_points: [6, 7],
      fixed_fragment_units: [],
    },
    {
      group_index: 3,
      name: "pass_local",
      wgsl_placement: "group(3): pass-local targets and parameters",
      glsl_mapping: "Pass UBO point 8 and declared pass input sampler units 0..3",
      glsl_ubo_points: [8],
      fixed_fragment_units: [0, 1, 2, 3],
    },
  ]
}

///|
/// Returns the canonical 16 row offsets of the 256 B Material UBO.
pub fn canonical_material_field_offsets() -> Array[ReflectedFieldOffset] {
  [
    { name: "base_color_factor", byte_offset: MAT_OFF_BASE_COLOR_FACTOR },
    { name: "emissive_rgb_strength", byte_offset: MAT_OFF_EMISSIVE_RGB_STRENGTH },
    { name: "pbr_params", byte_offset: MAT_OFF_PBR_PARAMS },
    { name: "alpha_ior_trans_thick", byte_offset: MAT_OFF_ALPHA_IOR_TRANS_THICK },
    {
      name: "attenuation_rgb_distance",
      byte_offset: MAT_OFF_ATTENUATION_RGB_DISTANCE,
    },
    { name: "coat_specular", byte_offset: MAT_OFF_COAT_SPECULAR },
    {
      name: "specular_color_sheen_rough",
      byte_offset: MAT_OFF_SPECULAR_COLOR_SHEEN_ROUGH,
    },
    { name: "sheen_color_reserved", byte_offset: MAT_OFF_SHEEN_COLOR_RESERVED },
    { name: "flags_and_uv_base", byte_offset: MAT_OFF_FLAGS_AND_UV_BASE },
    { name: "slots_0", byte_offset: MAT_OFF_SLOTS_0 },
    { name: "slots_1", byte_offset: MAT_OFF_SLOTS_1 },
    { name: "slots_2", byte_offset: MAT_OFF_SLOTS_2 },
    { name: "slots_3", byte_offset: MAT_OFF_SLOTS_3 },
    { name: "reserved_0", byte_offset: MAT_OFF_RESERVED_0 },
    { name: "reserved_1", byte_offset: MAT_OFF_RESERVED_1 },
    { name: "reserved_2", byte_offset: MAT_OFF_RESERVED_2 },
  ]
}

///|
/// Returns the canonical expected `ReflectedAbiLayout` for a given observed
/// `minUniformBufferOffsetAlignment` (default 256 B portable WebGPU alignment).
pub fn canonical_reflected_abi_layout(
  observed_min_ubo_alignment? : Int = PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
) -> ReflectedAbiLayout {
  {
    material_ubo_bytes: MATERIAL_UBO_BYTES,
    material_ubo_wgsl_group: MATERIAL_UBO_WGSL_GROUP,
    material_ubo_wgsl_binding: MATERIAL_UBO_WGSL_BINDING,
    material_ubo_glsl_point: MATERIAL_UBO_GLSL_BINDING_POINT,
    uv_entry_bytes: UV_ENTRY_BYTES,
    uv_entry_stride: UV_ENTRY_BYTES,
    uv_table_max_entries: UV_TABLE_MAX_ENTRIES,
    uv_table_wgsl_group: UV_TABLE_WGSL_GROUP,
    uv_table_wgsl_binding: UV_TABLE_WGSL_BINDING,
    uv_table_glsl_point: UV_TABLE_GLSL_BINDING_POINT,
    light_header_bytes: LIGHT_HEADER_BYTES,
    light_record_bytes: LIGHT_RECORD_BYTES,
    light_record_stride: LIGHT_RECORD_BYTES,
    light_max_count: LIGHT_MAX_COUNT,
    light_first_record_offset: LIGHT_FIRST_RECORD_OFFSET,
    light_final_record_offset: LIGHT_FINAL_RECORD_OFFSET,
    light_buffer_total_bytes: LIGHT_BUFFER_TOTAL_BYTES,
    light_buffer_wgsl_group: LIGHT_BUFFER_WGSL_GROUP,
    light_buffer_wgsl_binding: LIGHT_BUFFER_WGSL_BINDING,
    light_buffer_glsl_point: LIGHT_BUFFER_GLSL_BINDING_POINT,
    absent_slot_sentinel: ABSENT_SLOT_SENTINEL,
    material_field_offsets: canonical_material_field_offsets(),
    dynamic_offset_example: observed_min_ubo_alignment,
  }
}

///|
fn is_power_of_two(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
/// Overflow-safe checked alignment delegating directly to the dual-prelude proved
/// kernel `@v5_proofs.align_up_checked` (`SWB5-011`, `SWB5-121`, `WD-SF-008`).
/// WebGPU requires power-of-two uniform buffer offset alignments when positive.
pub fn align_up_checked_spec(
  value : Int,
  alignment : Int,
  max_limit : Int,
) -> Result[Int, AbiError] {
  if alignment > 0 && !is_power_of_two(alignment) {
    return Err(InvalidAlignment(alignment~))
  }
  let (admit, aligned) = @v5_proofs.align_up_checked(value, alignment, max_limit)
  if !admit {
    if alignment <= 0 {
      return Err(InvalidAlignment(alignment~))
    }
    if value < 0 || max_limit < 0 {
      return Err(OffsetOutOfBounds(reason="negative value or limit"))
    }
    return Err(AlignmentLimitExceeded(aligned=value, max_limit~))
  }
  Ok(aligned)
}

///|
/// Overflow-safe checked record offset delegating directly to the dual-prelude proved
/// kernel `@v5_proofs.checked_record_offset` (`SWB5-011`, `SWB5-121`, `WD-SF-008`).
pub fn checked_record_offset_spec(
  base : Int,
  index : Int,
  stride : Int,
  record_len : Int,
  capacity : Int,
) -> Result[Int, AbiError] {
  let (admit, offset) = @v5_proofs.checked_record_offset(
    base, index, stride, record_len, capacity,
  )
  if !admit {
    return Err(OffsetOutOfBounds(reason="record range exceeds buffer capacity"))
  }
  Ok(offset)
}

///|
/// Admits a reflected WGSL/GLSL ABI descriptor only when every size, field offset,
/// array stride, binding coordinate, sentinel, and dynamic alignment matches the
/// canonical frozen ABI (`SWB5-121`), calling `@v5_proofs.align_up_checked` and
/// `@v5_proofs.checked_record_offset` directly (`WD-SF-008`).
pub fn validate_reflected_abi(
  reflected : ReflectedAbiLayout,
  observed_min_ubo_alignment : Int,
) -> Result[Unit, AbiError] {
  if observed_min_ubo_alignment > 0 && !is_power_of_two(observed_min_ubo_alignment) {
    return Err(InvalidAlignment(alignment=observed_min_ubo_alignment))
  }
  if observed_min_ubo_alignment <= 0 {
    return Err(InvalidAlignment(alignment=observed_min_ubo_alignment))
  }
  if reflected.material_ubo_bytes != MATERIAL_UBO_BYTES {
    return Err(
      ReflectedSizeMismatch(
        record="material_ubo",
        expected=MATERIAL_UBO_BYTES,
        actual=reflected.material_ubo_bytes,
      ),
    )
  }
  if reflected.material_ubo_wgsl_group != MATERIAL_UBO_WGSL_GROUP ||
    reflected.material_ubo_wgsl_binding != MATERIAL_UBO_WGSL_BINDING {
    return Err(
      ReflectedBindingMismatch(
        resource="material_ubo_wgsl",
        expected="group(1) binding(0)",
        actual="group(" +
          reflected.material_ubo_wgsl_group.to_string() +
          ") binding(" +
          reflected.material_ubo_wgsl_binding.to_string() +
          ")",
      ),
    )
  }
  if reflected.material_ubo_glsl_point != MATERIAL_UBO_GLSL_BINDING_POINT {
    return Err(
      ReflectedBindingMismatch(
        resource="material_ubo_glsl",
        expected="binding=4",
        actual="binding=" + reflected.material_ubo_glsl_point.to_string(),
      ),
    )
  }
  if reflected.uv_entry_bytes != UV_ENTRY_BYTES {
    return Err(
      ReflectedSizeMismatch(
        record="uv_entry",
        expected=UV_ENTRY_BYTES,
        actual=reflected.uv_entry_bytes,
      ),
    )
  }
  if reflected.uv_entry_stride != UV_ENTRY_BYTES {
    return Err(
      ReflectedStrideMismatch(
        record="uv_entry",
        expected=UV_ENTRY_BYTES,
        actual=reflected.uv_entry_stride,
      ),
    )
  }
  if reflected.uv_table_max_entries != UV_TABLE_MAX_ENTRIES {
    return Err(
      UvTableOverflow(
        count=reflected.uv_table_max_entries,
        max=UV_TABLE_MAX_ENTRIES,
      ),
    )
  }
  let (uv_last_ok, _) = @v5_proofs.checked_record_offset(
    0,
    reflected.uv_table_max_entries - 1,
    reflected.uv_entry_stride,
    reflected.uv_entry_bytes,
    UV_TABLE_MAX_BYTES,
  )
  if !uv_last_ok {
    return Err(OffsetOutOfBounds(reason="reflected UV table exceeds 672 B bound"))
  }
  if reflected.uv_table_wgsl_group != UV_TABLE_WGSL_GROUP ||
    reflected.uv_table_wgsl_binding != UV_TABLE_WGSL_BINDING {
    return Err(
      ReflectedBindingMismatch(
        resource="uv_table_wgsl",
        expected="group(1) binding(1)",
        actual="group(" +
          reflected.uv_table_wgsl_group.to_string() +
          ") binding(" +
          reflected.uv_table_wgsl_binding.to_string() +
          ")",
      ),
    )
  }
  if reflected.uv_table_glsl_point != UV_TABLE_GLSL_BINDING_POINT {
    return Err(
      ReflectedBindingMismatch(
        resource="uv_table_glsl",
        expected="binding=5",
        actual="binding=" + reflected.uv_table_glsl_point.to_string(),
      ),
    )
  }
  if reflected.light_header_bytes != LIGHT_HEADER_BYTES {
    return Err(
      ReflectedSizeMismatch(
        record="light_header",
        expected=LIGHT_HEADER_BYTES,
        actual=reflected.light_header_bytes,
      ),
    )
  }
  if reflected.light_record_bytes != LIGHT_RECORD_BYTES {
    return Err(
      ReflectedSizeMismatch(
        record="light_record",
        expected=LIGHT_RECORD_BYTES,
        actual=reflected.light_record_bytes,
      ),
    )
  }
  if reflected.light_record_stride != LIGHT_RECORD_BYTES {
    return Err(
      ReflectedStrideMismatch(
        record="light_record",
        expected=LIGHT_RECORD_BYTES,
        actual=reflected.light_record_stride,
      ),
    )
  }
  if reflected.light_max_count != LIGHT_MAX_COUNT {
    return Err(
      ReflectedSizeMismatch(
        record="light_max_count",
        expected=LIGHT_MAX_COUNT,
        actual=reflected.light_max_count,
      ),
    )
  }
  if reflected.light_first_record_offset != LIGHT_FIRST_RECORD_OFFSET {
    return Err(
      ReflectedOffsetMismatch(
        field="lights[0]",
        expected=LIGHT_FIRST_RECORD_OFFSET,
        actual=reflected.light_first_record_offset,
      ),
    )
  }
  if reflected.light_final_record_offset != LIGHT_FINAL_RECORD_OFFSET {
    return Err(
      ReflectedOffsetMismatch(
        field="lights[63]",
        expected=LIGHT_FINAL_RECORD_OFFSET,
        actual=reflected.light_final_record_offset,
      ),
    )
  }
  if reflected.light_buffer_total_bytes != LIGHT_BUFFER_TOTAL_BYTES {
    return Err(
      ReflectedSizeMismatch(
        record="light_buffer",
        expected=LIGHT_BUFFER_TOTAL_BYTES,
        actual=reflected.light_buffer_total_bytes,
      ),
    )
  }
  let (light_first_ok, light_first_off) = @v5_proofs.checked_record_offset(
    reflected.light_header_bytes,
    0,
    reflected.light_record_stride,
    reflected.light_record_bytes,
    reflected.light_buffer_total_bytes,
  )
  if !light_first_ok || light_first_off != LIGHT_FIRST_RECORD_OFFSET {
    return Err(
      ReflectedOffsetMismatch(
        field="lights[0]",
        expected=LIGHT_FIRST_RECORD_OFFSET,
        actual=light_first_off,
      ),
    )
  }
  let (light_final_ok, light_final_off) = @v5_proofs.checked_record_offset(
    reflected.light_header_bytes,
    reflected.light_max_count - 1,
    reflected.light_record_stride,
    reflected.light_record_bytes,
    reflected.light_buffer_total_bytes,
  )
  if !light_final_ok || light_final_off != LIGHT_FINAL_RECORD_OFFSET {
    return Err(
      ReflectedOffsetMismatch(
        field="lights[63]",
        expected=LIGHT_FINAL_RECORD_OFFSET,
        actual=light_final_off,
      ),
    )
  }
  if reflected.light_buffer_wgsl_group != LIGHT_BUFFER_WGSL_GROUP ||
    reflected.light_buffer_wgsl_binding != LIGHT_BUFFER_WGSL_BINDING {
    return Err(
      ReflectedBindingMismatch(
        resource="light_buffer_wgsl",
        expected="group(0) binding(1)",
        actual="group(" +
          reflected.light_buffer_wgsl_group.to_string() +
          ") binding(" +
          reflected.light_buffer_wgsl_binding.to_string() +
          ")",
      ),
    )
  }
  if reflected.light_buffer_glsl_point != LIGHT_BUFFER_GLSL_BINDING_POINT {
    return Err(
      ReflectedBindingMismatch(
        resource="light_buffer_glsl",
        expected="binding=2",
        actual="binding=" + reflected.light_buffer_glsl_point.to_string(),
      ),
    )
  }
  if reflected.absent_slot_sentinel != ABSENT_SLOT_SENTINEL {
    return Err(
      SentinelMismatch(
        expected=ABSENT_SLOT_SENTINEL,
        actual=reflected.absent_slot_sentinel,
      ),
    )
  }
  let (dyn_ok, dyn_aligned) = @v5_proofs.align_up_checked(
    reflected.dynamic_offset_example,
    observed_min_ubo_alignment,
    reflected.dynamic_offset_example,
  )
  if !dyn_ok || dyn_aligned != reflected.dynamic_offset_example {
    return Err(
      UnalignedDynamicOffset(
        offset=reflected.dynamic_offset_example,
        alignment=observed_min_ubo_alignment,
      ),
    )
  }
  let expected_fields = canonical_material_field_offsets()
  if reflected.material_field_offsets.length() != expected_fields.length() {
    return Err(
      ReflectedSizeMismatch(
        record="material_field_offsets_count",
        expected=expected_fields.length(),
        actual=reflected.material_field_offsets.length(),
      ),
    )
  }
  for i = 0; i < expected_fields.length(); i = i + 1 {
    let exp = expected_fields[i]
    let act = reflected.material_field_offsets[i]
    if act.name != exp.name || act.byte_offset != exp.byte_offset {
      return Err(
        ReflectedOffsetMismatch(
          field=exp.name,
          expected=exp.byte_offset,
          actual=act.byte_offset,
        ),
      )
    }
  }
  Ok(())
}

///|
/// One material record plus its bounded per-material UV table (0..14 entries)
/// for upload into a dynamic-offset aligned uniform arena (`SWB5-011`, `SWB5-121`).
#derive(Eq, Debug)
pub(all) struct MaterialUploadEntry {
  record : MaterialUboRecord
  uv_entries : Array[UvTableEntry]
}

///|
/// Canonical dynamically aligned upload arena holding N material UBO records (256 B each)
/// followed by N bounded UV table blocks (<= 672 B each), with every stride and record offset
/// admitted via `@v5_proofs.align_up_checked` and `@v5_proofs.checked_record_offset`.
#derive(Eq, Debug)
pub(all) struct PackedMaterialArena {
  bytes : Bytes
  material_offsets : Array[Int]
  uv_table_offsets : Array[Int]
  material_stride : Int
  uv_table_stride : Int
  uv_section_base : Int
  total_bytes : Int
  observed_alignment : Int
  arena_sha256 : String
}

///|
fn copy_bytes_into(dst : FixedArray[Byte], dst_off : Int, src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    dst[dst_off + i] = src[i]
  }
}

///|
/// Packs an array of materials and their bounded UV tables into one aligned uniform
/// upload arena using `@v5_proofs.align_up_checked` for dynamic strides and
/// `@v5_proofs.checked_record_offset` for every material and UV table record span
/// (`SWB5-011`, `SWB5-121`, `WD-SF-008`).
pub fn pack_material_uv_arena(
  items : Array[MaterialUploadEntry],
  observed_min_ubo_alignment : Int,
  arena_capacity : Int,
) -> Result[PackedMaterialArena, AbiError] {
  if observed_min_ubo_alignment > 0 && !is_power_of_two(observed_min_ubo_alignment) {
    return Err(InvalidAlignment(alignment=observed_min_ubo_alignment))
  }
  let (mat_stride_ok, mat_stride) = @v5_proofs.align_up_checked(
    MATERIAL_UBO_BYTES,
    observed_min_ubo_alignment,
    arena_capacity,
  )
  if !mat_stride_ok {
    if observed_min_ubo_alignment <= 0 {
      return Err(InvalidAlignment(alignment=observed_min_ubo_alignment))
    }
    return Err(
      AlignmentLimitExceeded(aligned=MATERIAL_UBO_BYTES, max_limit=arena_capacity),
    )
  }
  let (uv_stride_ok, uv_stride) = @v5_proofs.align_up_checked(
    UV_TABLE_MAX_BYTES,
    observed_min_ubo_alignment,
    arena_capacity,
  )
  if !uv_stride_ok {
    return Err(
      AlignmentLimitExceeded(aligned=UV_TABLE_MAX_BYTES, max_limit=arena_capacity),
    )
  }
  let count = items.length()
  if count == 0 {
    let empty = Bytes::makei(0, fn(_) { b'\x00' })
    return Ok({
      bytes: empty,
      material_offsets: [],
      uv_table_offsets: [],
      material_stride: mat_stride,
      uv_table_stride: uv_stride,
      uv_section_base: 0,
      total_bytes: 0,
      observed_alignment: observed_min_ubo_alignment,
      arena_sha256: sha256_bytes_hex(empty),
    })
  }
  let (last_mat_ok, last_mat_off) = @v5_proofs.checked_record_offset(
    0,
    count - 1,
    mat_stride,
    mat_stride,
    arena_capacity,
  )
  if !last_mat_ok {
    return Err(OffsetOutOfBounds(reason="material section exceeds arena capacity"))
  }
  let mat_section_bytes = last_mat_off + mat_stride
  let (uv_base_ok, uv_section_base) = @v5_proofs.align_up_checked(
    mat_section_bytes,
    observed_min_ubo_alignment,
    arena_capacity,
  )
  if !uv_base_ok {
    return Err(
      AlignmentLimitExceeded(aligned=mat_section_bytes, max_limit=arena_capacity),
    )
  }
  let (last_uv_ok, last_uv_off) = @v5_proofs.checked_record_offset(
    uv_section_base,
    count - 1,
    uv_stride,
    uv_stride,
    arena_capacity,
  )
  if !last_uv_ok {
    return Err(OffsetOutOfBounds(reason="UV table section exceeds arena capacity"))
  }
  let total_bytes = last_uv_off + uv_stride
  let buf : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  let mat_offsets : Array[Int] = []
  let uv_offsets : Array[Int] = []
  for i = 0; i < count; i = i + 1 {
    let entry = items[i]
    let (m_ok, m_off) = @v5_proofs.checked_record_offset(
      0,
      i,
      mat_stride,
      MATERIAL_UBO_BYTES,
      total_bytes,
    )
    if !m_ok {
      return Err(OffsetOutOfBounds(reason="material record offset out of arena bounds"))
    }
    let uv_bytes = match pack_uv_table(entry.uv_entries) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let uv_span_len = if uv_bytes.length() > 0 {
      uv_bytes.length()
    } else {
      UV_ENTRY_BYTES
    }
    let (u_ok, u_off) = @v5_proofs.checked_record_offset(
      uv_section_base,
      i,
      uv_stride,
      uv_span_len,
      total_bytes,
    )
    if !u_ok {
      return Err(OffsetOutOfBounds(reason="UV table record offset out of arena bounds"))
    }
    // Bind material record's uv_table_base to the admitted arena byte offset of its UV table
    let bound_record = { ..entry.record, uv_table_base: u_off.reinterpret_as_uint() }
    let mat_bytes = match pack_material_ubo(bound_record) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    copy_bytes_into(buf, m_off, mat_bytes)
    copy_bytes_into(buf, u_off, uv_bytes)
    mat_offsets.push(m_off)
    uv_offsets.push(u_off)
  }
  let packed = Bytes::makei(total_bytes, fn(i) { buf[i] })
  Ok({
    bytes: packed,
    material_offsets: mat_offsets,
    uv_table_offsets: uv_offsets,
    material_stride: mat_stride,
    uv_table_stride: uv_stride,
    uv_section_base,
    total_bytes,
    observed_alignment: observed_min_ubo_alignment,
    arena_sha256: sha256_bytes_hex(packed),
  })
}

///|
/// Packs an array of 80 B canonical light records into an aligned byte buffer,
/// checking every record span through `@v5_proofs.checked_record_offset` (`WD-SF-008`).
pub fn pack_light_array_arena(
  lights : Array[LightRecord],
  base_offset : Int,
  arena_capacity : Int,
) -> Result[(Bytes, Array[Int], String), AbiError] {
  let count = lights.length()
  if count == 0 {
    let empty = Bytes::makei(0, fn(_) { b'\x00' })
    return Ok((empty, [], sha256_bytes_hex(empty)))
  }
  let (last_ok, last_off) = @v5_proofs.checked_record_offset(
    base_offset,
    count - 1,
    LIGHT_RECORD_BYTES,
    LIGHT_RECORD_BYTES,
    arena_capacity,
  )
  if !last_ok {
    return Err(OffsetOutOfBounds(reason="light array exceeds arena capacity"))
  }
  let total_bytes = last_off + LIGHT_RECORD_BYTES
  let buf : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  let offsets : Array[Int] = []
  for i = 0; i < count; i = i + 1 {
    let (ok, off) = @v5_proofs.checked_record_offset(
      base_offset,
      i,
      LIGHT_RECORD_BYTES,
      LIGHT_RECORD_BYTES,
      total_bytes,
    )
    if !ok {
      return Err(OffsetOutOfBounds(reason="light record offset out of bounds"))
    }
    let rec_bytes = match pack_light_record(lights[i]) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    copy_bytes_into(buf, off, rec_bytes)
    offsets.push(off)
  }
  let packed = Bytes::makei(total_bytes, fn(i) { buf[i] })
  Ok((packed, offsets, sha256_bytes_hex(packed)))
}

///|
/// Canonical material binding cache key per `design.md` line 75 and `SWB5-012`.
/// Includes shader variant, frozen ABI hash, material digest, effective texture and
/// sampler identities, transfer functions, format/sample profile, backend, and device
/// generation so stale or cross-sampler bindings can never alias.
#derive(Eq, Debug)
pub(all) struct MaterialBindingCacheKey {
  shader_variant : String
  abi_sha256 : String
  material_digest_sha256 : String
  texture_identities : Array[String]
  sampler_identities : Array[String]
  transfer_functions : Array[String]
  format_sample_profile : String
  backend : String
  device_generation : Int
}

///|
/// Computes the canonical 64-lowercase-hex SHA-256 digest for a `MaterialBindingCacheKey`.
pub fn material_binding_cache_key_digest(key : MaterialBindingCacheKey) -> String {
  let sb = StringBuilder()
  sb.write_string("v5-mat-bind-key/1|variant=")
  sb.write_string(key.shader_variant)
  sb.write_string("|abi=")
  sb.write_string(key.abi_sha256)
  sb.write_string("|mat=")
  sb.write_string(key.material_digest_sha256)
  sb.write_string("|tex=[")
  for i = 0; i < key.texture_identities.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(key.texture_identities[i])
  }
  sb.write_string("]|samp=[")
  for i = 0; i < key.sampler_identities.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(key.sampler_identities[i])
  }
  sb.write_string("]|xfer=[")
  for i = 0; i < key.transfer_functions.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(key.transfer_functions[i])
  }
  sb.write_string("]|fmt=")
  sb.write_string(key.format_sample_profile)
  sb.write_string("|backend=")
  sb.write_string(key.backend)
  sb.write_string("|gen=")
  sb.write_string(key.device_generation.to_string())
  sha256_string_hex(sb.to_string())
}

///|
/// Canonical 32-byte light uniform buffer header matching `v5_lighting` (`SWB6-034`, `SWB6-046`):
/// - Row 0 (offset  0): `uvec4 / vec4<u32>` `(active_count, overflow_count, shadow_layer_count, flags)`
/// - Row 1 (offset 16): `vec4 / vec4<f32>` `(ambient_r, ambient_g, ambient_b, reserved 0.0)`
#derive(Eq, Debug)
pub(all) struct LightBufferHeader {
  active_count : UInt
  overflow_count : UInt
  shadow_layer_count : UInt
  flags : UInt
  ambient_r : Double
  ambient_g : Double
  ambient_b : Double
}

///|
/// Computes the canonical byte offset (`32 + light_index * 80`) for `light_index`
/// inside the 5,152-byte `LightBuffer` via the formally verified
/// `@v6p.light_ubo_record_offset_checked` kernel (`SWB6-034`).
pub fn light_record_offset_bytes(light_index : Int) -> Result[Int, AbiError] {
  let (ok, off) = @v6p.light_ubo_record_offset_checked(light_index)
  if !ok {
    return Err(OffsetOutOfBounds(reason="light record exceeds 5152 B buffer"))
  }
  Ok(off)
}

///|
/// Packs the full canonical 5,152-byte `LightBuffer` (`32 B` header + `64 * 80 B` records)
/// matching `v5_lighting` byte-for-byte for both WGSL and GLSL ES 3.00 (`SWB6-034`, `SWB6-046`).
/// Every record span is bounds-checked via `@v6p.light_ubo_record_offset_checked`.
pub fn pack_light_buffer_5152(
  header : LightBufferHeader,
  lights : Array[LightRecord],
) -> Result[Bytes, AbiError] {
  let count = lights.length()
  if count > LIGHT_MAX_COUNT {
    return Err(LightCountOverflow(count~, max=LIGHT_MAX_COUNT))
  }
  if header.active_count > LIGHT_MAX_COUNT.reinterpret_as_uint() {
    return Err(
      LightCountOverflow(
        count=header.active_count.reinterpret_as_int(),
        max=LIGHT_MAX_COUNT,
      ),
    )
  }
  if header.active_count != count.reinterpret_as_uint() {
    return Err(
      OffsetOutOfBounds(
        reason="header.active_count must equal lights.length()",
      ),
    )
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    LIGHT_BUFFER_TOTAL_BYTES,
    b'\x00',
  )
  // Row 0 (offset 0): header_meta
  put_u32_le(buf, 0, header.active_count)
  put_u32_le(buf, 4, header.overflow_count)
  put_u32_le(buf, 8, header.shadow_layer_count)
  put_u32_le(buf, 12, header.flags)
  // Row 1 (offset 16): header_ambient (w reserved 0.0)
  match put_f32_checked(buf, 16, "ambient_r", header.ambient_r) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match put_f32_checked(buf, 20, "ambient_g", header.ambient_g) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match put_f32_checked(buf, 24, "ambient_b", header.ambient_b) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  put_u32_le(buf, 28, 0U)
  // 64 records starting at offset 32; final slot 63 starts at offset 5072
  for i = 0; i < count; i = i + 1 {
    let (v6_ok, off) = @v6p.light_ubo_record_offset_checked(i)
    if !v6_ok {
      return Err(OffsetOutOfBounds(reason="light record exceeds 5152 B buffer"))
    }
    let rec = match pack_light_record(lights[i]) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    copy_bytes_into(buf, off, rec)
  }
  Ok(Bytes::makei(LIGHT_BUFFER_TOTAL_BYTES, fn(i) { buf[i] }))
}

///|
/// Validates and unpacks a canonical 5,152-byte `LightBuffer` (`32 B` header + `64 * 80 B`),
/// checking reserved padding, light-type tags (`0..=5`), and record byte offsets `32..5072`.
pub fn validate_light_buffer_5152(
  bytes : Bytes,
) -> Result[(LightBufferHeader, Array[LightRecord]), AbiError] {
  if bytes.length() != LIGHT_BUFFER_TOTAL_BYTES {
    return Err(
      InvalidByteLength(
        expected=LIGHT_BUFFER_TOTAL_BYTES,
        actual=bytes.length(),
      ),
    )
  }
  let pad28 = get_u32_le(bytes, 28)
  if pad28 != 0U {
    return Err(NonZeroReservedPadding(byte_offset=28, value=pad28))
  }
  let active_count = get_u32_le(bytes, 0)
  if active_count > LIGHT_MAX_COUNT.reinterpret_as_uint() {
    return Err(
      LightCountOverflow(
        count=active_count.reinterpret_as_int(),
        max=LIGHT_MAX_COUNT,
      ),
    )
  }
  let ambient_r = match get_f32_checked(bytes, 16, "ambient_r") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ambient_g = match get_f32_checked(bytes, 20, "ambient_g") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ambient_b = match get_f32_checked(bytes, 24, "ambient_b") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let header : LightBufferHeader = {
    active_count,
    overflow_count: get_u32_le(bytes, 4),
    shadow_layer_count: get_u32_le(bytes, 8),
    flags: get_u32_le(bytes, 12),
    ambient_r,
    ambient_g,
    ambient_b,
  }
  let count_i = active_count.reinterpret_as_int()
  let out : Array[LightRecord] = []
  for i = 0; i < count_i; i = i + 1 {
    let (v6_ok, off) = @v6p.light_ubo_record_offset_checked(i)
    if !v6_ok {
      return Err(OffsetOutOfBounds(reason="light record exceeds 5152 B buffer"))
    }
    let slice = Bytes::makei(LIGHT_RECORD_BYTES, fn(k) { bytes[off + k] })
    match validate_light_record_bytes(slice) {
      Ok(rec) => out.push(rec)
      Err(e) => return Err(e)
    }
  }
  Ok((header, out))
}

///|
/// Reads back sentinel `stable_id` fields from the first (`offset 32 + 68 = 100`)
/// and final (`offset 5072 + 68 = 5140`) light slots of a 5,152-byte `LightBuffer`
/// to verify bit-exact cross-backend uniform ABI layout parity (`SWB6-034`).
pub fn verify_light_buffer_sentinels(
  bytes : Bytes,
  expected_first_stable_id : UInt,
  expected_final_stable_id : UInt,
) -> Result[Unit, AbiError] {
  if bytes.length() != LIGHT_BUFFER_TOTAL_BYTES {
    return Err(
      InvalidByteLength(
        expected=LIGHT_BUFFER_TOTAL_BYTES,
        actual=bytes.length(),
      ),
    )
  }
  let (first_ok, first_off) = @v6p.light_ubo_record_offset_checked(0)
  let (final_ok, final_off) = @v6p.light_ubo_record_offset_checked(
    LIGHT_MAX_COUNT - 1,
  )
  if !first_ok || !final_ok {
    return Err(OffsetOutOfBounds(reason="light sentinel offset out of bounds"))
  }
  let first_id = get_u32_le(bytes, first_off + 68)
  if first_id != expected_first_stable_id {
    return Err(
      SentinelMismatch(expected=expected_first_stable_id, actual=first_id),
    )
  }
  let final_id = get_u32_le(bytes, final_off + 68)
  if final_id != expected_final_stable_id {
    return Err(
      SentinelMismatch(expected=expected_final_stable_id, actual=final_id),
    )
  }
  Ok(())
}

///|
/// Computes a canonical SHA-256 digest of a `ReflectedAbiLayout` so WebGL2 and
/// WebGPU uniform block layouts can verify bit-exact schema agreement (`SWB6-034`).
pub fn reflected_abi_layout_digest(layout : ReflectedAbiLayout) -> String {
  let sb = StringBuilder()
  sb.write_string("jenevelle-abi-reflection/2")
  sb.write_string("|mat_bytes=" + layout.material_ubo_bytes.to_string())
  sb.write_string("|mat_wgsl=" + layout.material_ubo_wgsl_group.to_string() + ":" + layout.material_ubo_wgsl_binding.to_string())
  sb.write_string("|mat_glsl=" + layout.material_ubo_glsl_point.to_string())
  sb.write_string("|uv_bytes=" + layout.uv_entry_bytes.to_string())
  sb.write_string("|uv_stride=" + layout.uv_entry_stride.to_string())
  sb.write_string("|uv_max=" + layout.uv_table_max_entries.to_string())
  sb.write_string("|uv_wgsl=" + layout.uv_table_wgsl_group.to_string() + ":" + layout.uv_table_wgsl_binding.to_string())
  sb.write_string("|uv_glsl=" + layout.uv_table_glsl_point.to_string())
  sb.write_string("|light_hdr=" + layout.light_header_bytes.to_string())
  sb.write_string("|light_rec=" + layout.light_record_bytes.to_string())
  sb.write_string("|light_stride=" + layout.light_record_stride.to_string())
  sb.write_string("|light_max=" + layout.light_max_count.to_string())
  sb.write_string("|light_first=" + layout.light_first_record_offset.to_string())
  sb.write_string("|light_final=" + layout.light_final_record_offset.to_string())
  sb.write_string("|light_total=" + layout.light_buffer_total_bytes.to_string())
  sb.write_string("|light_wgsl=" + layout.light_buffer_wgsl_group.to_string() + ":" + layout.light_buffer_wgsl_binding.to_string())
  sb.write_string("|light_glsl=" + layout.light_buffer_glsl_point.to_string())
  sb.write_string("|sentinel=" + layout.absent_slot_sentinel.to_string())
  for i = 0; i < layout.material_field_offsets.length(); i = i + 1 {
    let f = layout.material_field_offsets[i]
    sb.write_string("|" + f.name + "=" + f.byte_offset.to_string())
  }
  sha256_string_hex(sb.to_string())
}
