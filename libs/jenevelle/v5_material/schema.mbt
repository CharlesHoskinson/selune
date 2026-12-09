///|
/// Frozen glTF 2.0 material schema constants, channel specifications,
/// MikkTSpace tangent contract, `KHR_texture_transform` math, and pure
/// pre-cache validation / admission for Jenevelle v5 (`design.md:32-66`).

///|
/// Schema contract version string pinned in Wave 1/2 receipts.
pub const MATERIAL_SCHEMA_VERSION : String = "jenevelle-v5-material-schema/1"

///|
/// Pinned SHA-256 digest of frozen `N02-A` `tools/jenevelle-v5-qa/shader/abi-descriptor.json`.
pub const FROZEN_ABI_DESCRIPTOR_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
/// Pinned SHA-256 digest of frozen `N02-A` `tools/jenevelle-v5-qa/shader/abi-vectors.json`.
pub const FROZEN_ABI_VECTORS_SHA256 : String = "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c"

///|
/// Canonical 256-byte little-endian material UBO payload size (`design.md:47`).
pub const MATERIAL_UBO_BYTES : Int32 = 256

///|
/// Required vector alignment in bytes (one 4-component 32-bit row).
pub const MATERIAL_UBO_ALIGN_BYTES : Int32 = 16

///|
/// Total number of 16-byte rows in the canonical material payload.
pub const MATERIAL_UBO_ROW_COUNT : Int32 = 16

///|
/// Default portable WebGPU `minUniformBufferOffsetAlignment` in bytes (`design.md:66`).
pub const MATERIAL_UBO_PORTABLE_DYNAMIC_ALIGN_BYTES : Int32 = 256

///|
/// Canonical per-slot UV table entry size in bytes: two f32 vec4 + one u32 vec4 (`design.md:66`).
pub const UV_ENTRY_BYTES : Int32 = 48

///|
/// Maximum admitted UV table entries per material (`0..13` local indices, `design.md:66`).
pub const MAX_UV_ENTRIES_PER_MATERIAL : Int32 = 14

///|
/// Maximum UV UBO payload per material before dynamic alignment (`14 * 48 = 672 B`).
pub const MAX_UV_TABLE_BYTES_PER_MATERIAL : Int32 = 672

///|
/// WGSL bind group for material & UV UBOs (`design.md:66, 71`).
pub const WGSL_MATERIAL_GROUP : UInt32 = 1U

///|
/// WGSL binding index for the 256 B material record UBO (`group(1) binding(0)`).
pub const WGSL_MATERIAL_UBO_BINDING : UInt32 = 0U

///|
/// WGSL binding index for the bounded per-material UV table UBO (`group(1) binding(1)`).
pub const WGSL_UV_UBO_BINDING : UInt32 = 1U

///|
/// GLSL ES 3.00 uniform-block binding point for the material record UBO (`design.md:66, 71`).
pub const GLSL_MATERIAL_UBO_BINDING : UInt32 = 4U

///|
/// GLSL ES 3.00 uniform-block binding point for the bounded UV table UBO (`design.md:66, 71`).
pub const GLSL_UV_UBO_BINDING : UInt32 = 5U

///|
/// Pinned `u32` absent texture-slot sentinel (`design.md:47`).
pub const ABSENT_SLOT_SENTINEL : UInt32 = 0xFFFF_FFFFU

///|
/// Canonical zero value for reserved `u32` UBO fields (`design.md:47`).
pub const RESERVED_U32_ZERO : UInt32 = 0U

///|
/// Canonical zero value for reserved `f32` UBO fields (`design.md:47`).
pub const RESERVED_F32_ZERO : Float = 0.0

///|
/// Canonical byte offsets inside the 256-byte material UBO (`design.md:49-65`).
pub const UBO_OFF_BASE_COLOR : Int32 = 0

///|
pub const UBO_OFF_EMISSIVE : Int32 = 16

///|
pub const UBO_OFF_PBR_FACTORS : Int32 = 32

///|
pub const UBO_OFF_ALPHA_IOR_TRANS_THICK : Int32 = 48

///|
pub const UBO_OFF_ATTENUATION : Int32 = 64

///|
pub const UBO_OFF_COAT_SPECULAR : Int32 = 80

///|
pub const UBO_OFF_SPECULAR_COLOR_SHEEN_ROUGH : Int32 = 96

///|
pub const UBO_OFF_SHEEN_COLOR : Int32 = 112

///|
pub const UBO_OFF_FLAGS_META : Int32 = 128

///|
pub const UBO_OFF_SLOTS_0_3 : Int32 = 144

///|
pub const UBO_OFF_SLOTS_4_7 : Int32 = 160

///|
pub const UBO_OFF_SLOTS_8_11 : Int32 = 176

///|
pub const UBO_OFF_SLOTS_12_13_RES : Int32 = 192

///|
pub const UBO_OFF_RESERVED_0 : Int32 = 208

///|
pub const UBO_OFF_RESERVED_1 : Int32 = 224

///|
pub const UBO_OFF_RESERVED_2 : Int32 = 240

///|
/// Supported glTF 2.0 material extension names (`design.md:36-45`).
pub const EXT_KHR_TEXTURE_TRANSFORM : String = "KHR_texture_transform"

///|
pub const EXT_KHR_MATERIALS_CLEARCOAT : String = "KHR_materials_clearcoat"

///|
pub const EXT_KHR_MATERIALS_TRANSMISSION : String = "KHR_materials_transmission"

///|
pub const EXT_KHR_MATERIALS_VOLUME : String = "KHR_materials_volume"

///|
pub const EXT_KHR_MATERIALS_IOR : String = "KHR_materials_ior"

///|
pub const EXT_KHR_MATERIALS_SPECULAR : String = "KHR_materials_specular"

///|
pub const EXT_KHR_MATERIALS_SHEEN : String = "KHR_materials_sheen"

///|
pub const EXT_KHR_MATERIALS_EMISSIVE_STRENGTH : String = "KHR_materials_emissive_strength"

///|
pub const EXT_KHR_MATERIALS_UNLIT : String = "KHR_materials_unlit"

///|
/// Bitmask flags for `ExtensionFlags` (`bits 0..8`).
pub const EXT_FLAG_NONE : UInt32 = 0x0000_0000U

///|
pub const EXT_FLAG_TEXTURE_TRANSFORM : UInt32 = 0x0000_0001U

///|
pub const EXT_FLAG_CLEARCOAT : UInt32 = 0x0000_0002U

///|
pub const EXT_FLAG_TRANSMISSION : UInt32 = 0x0000_0004U

///|
pub const EXT_FLAG_VOLUME : UInt32 = 0x0000_0008U

///|
pub const EXT_FLAG_IOR : UInt32 = 0x0000_0010U

///|
pub const EXT_FLAG_SPECULAR : UInt32 = 0x0000_0020U

///|
pub const EXT_FLAG_SHEEN : UInt32 = 0x0000_0040U

///|
pub const EXT_FLAG_EMISSIVE_STRENGTH : UInt32 = 0x0000_0080U

///|
pub const EXT_FLAG_UNLIT : UInt32 = 0x0000_0100U

///|
/// Mask of all defined `ExtensionFlags` bits (`bits 0..8`); upper bits are reserved zero.
pub const EXT_FLAG_ALL_MASK : UInt32 = 0x0000_01FFU

///|
/// Frozen `N02-A` `abi-descriptor.json` feature_flags bit layout at UBO offset 128.
pub const ABI_FEATURE_DOUBLE_SIDED : UInt32 = 0x0000_0001U

///|
pub const ABI_FEATURE_UNLIT : UInt32 = 0x0000_0002U

///|
pub const ABI_FEATURE_CLEARCOAT : UInt32 = 0x0000_0004U

///|
pub const ABI_FEATURE_TRANSMISSION : UInt32 = 0x0000_0008U

///|
pub const ABI_FEATURE_VOLUME : UInt32 = 0x0000_0010U

///|
pub const ABI_FEATURE_IOR : UInt32 = 0x0000_0020U

///|
pub const ABI_FEATURE_SPECULAR : UInt32 = 0x0000_0040U

///|
pub const ABI_FEATURE_SHEEN : UInt32 = 0x0000_0080U

///|
pub const ABI_FEATURE_EMISSIVE_STRENGTH : UInt32 = 0x0000_0100U

///|
pub const ABI_FEATURE_PACKED_AO_IN_MR_R : UInt32 = 0x0000_0200U

///|
pub const ABI_FEATURE_PACKED_SHEEN_ROUGH_IN_COLOR_A : UInt32 = 0x0000_0400U

///|
pub const ABI_FEATURE_PACKED_SPECULAR_FACTOR_IN_COLOR_A : UInt32 = 0x0000_0800U

///|
pub const ABI_FEATURE_SSAO_RECEIVER : UInt32 = 0x0000_1000U

///|
pub const ABI_FEATURE_ALL_MASK : UInt32 = 0x0000_1FFFU

///|
/// Feature-flag bit for `doubleSided` in UBO offset 128 (`N02-A` `DOUBLE_SIDED = 0x0001`).
pub const FEATURE_FLAG_DOUBLE_SIDED : UInt32 = 0x0000_0001U

///|
/// Explicit presence-flag bit indicating infinite / absent attenuation distance (`design.md:43, 66`).
/// Slots 0..13 occupy bits `0..13`; bit `14` pins infinite attenuation distance; bit `15` pins tangents.
pub const PRESENCE_INFINITE_ATTENUATION_DISTANCE : UInt32 = 0x0000_4000U

///|
/// Presence-flag bit indicating verified supplied or MikkTSpace tangents (`N02-A` `HAS_TANGENTS = 0x8000`).
pub const PRESENCE_HAS_TANGENTS : UInt32 = 0x0000_8000U

///|
/// Per-slot UV encoding flags aligned bit-for-bit with frozen `N02-A` `abi-descriptor.json`.
pub const UV_ENC_LINEAR : UInt32 = 0x0000_0000U

///|
pub const UV_ENC_SRGB_RGB : UInt32 = 0x0000_0001U

///|
pub const UV_ENC_NORMAL_TANGENT_SPACE : UInt32 = 0x0000_0002U

///|
pub const UV_ENC_NORMAL_MAP : UInt32 = 0x0000_0002U

///|
pub const UV_ENC_CHANNEL_R : UInt32 = 0x0000_0004U

///|
pub const UV_ENC_CHANNEL_G : UInt32 = 0x0000_0008U

///|
pub const UV_ENC_CHANNEL_B : UInt32 = 0x0000_0010U

///|
pub const UV_ENC_CHANNEL_A : UInt32 = 0x0000_0020U

///|
pub const UV_ENC_PACKED_SHARED : UInt32 = 0x0000_0040U

///|
pub const UV_ENC_RENDER_TARGET_V_FLIP_GL_FORBIDDEN : UInt32 = 0x0000_0080U

///|
pub const UV_ENC_CHANNEL_RGB : UInt32 = 0x0000_001CU

///|
pub const UV_ENC_CHANNEL_RGBA : UInt32 = 0x0000_003CU

///|
/// glTF 2.0 / WebGL sampler addressing and filter enum codes (`design.md:40`).
pub const GLTF_WRAP_CLAMP_TO_EDGE : Int32 = 33071

///|
pub const GLTF_WRAP_MIRRORED_REPEAT : Int32 = 33648

///|
pub const GLTF_WRAP_REPEAT : Int32 = 10497

///|
pub const GLTF_FILTER_NEAREST : Int32 = 9728

///|
pub const GLTF_FILTER_LINEAR : Int32 = 9729

///|
pub const GLTF_FILTER_NEAREST_MIPMAP_NEAREST : Int32 = 9984

///|
pub const GLTF_FILTER_LINEAR_MIPMAP_NEAREST : Int32 = 9985

///|
pub const GLTF_FILTER_NEAREST_MIPMAP_LINEAR : Int32 = 9986

///|
pub const GLTF_FILTER_LINEAR_MIPMAP_LINEAR : Int32 = 9987

///|
/// glTF 2.0 core & extension default values (`design.md:36-45`).
pub const DEFAULT_BASE_COLOR_R : Double = 1.0

///|
pub const DEFAULT_BASE_COLOR_G : Double = 1.0

///|
pub const DEFAULT_BASE_COLOR_B : Double = 1.0

///|
pub const DEFAULT_BASE_COLOR_A : Double = 1.0

///|
pub const DEFAULT_EMISSIVE_R : Double = 0.0

///|
pub const DEFAULT_EMISSIVE_G : Double = 0.0

///|
pub const DEFAULT_EMISSIVE_B : Double = 0.0

///|
pub const DEFAULT_EMISSIVE_STRENGTH : Double = 1.0

///|
pub const DEFAULT_METALLIC_FACTOR : Double = 1.0

///|
pub const DEFAULT_ROUGHNESS_FACTOR : Double = 1.0

///|
pub const DEFAULT_NORMAL_SCALE : Double = 1.0

///|
pub const DEFAULT_OCCLUSION_STRENGTH : Double = 1.0

///|
pub const DEFAULT_ALPHA_CUTOFF : Double = 0.5

///|
pub const DEFAULT_DOUBLE_SIDED : Bool = false

///|
pub const DEFAULT_IOR : Double = 1.5

///|
pub const DEFAULT_DIELECTRIC_F0 : Double = 0.04

///|
pub const DEFAULT_CLEARCOAT_FACTOR : Double = 0.0

///|
pub const DEFAULT_CLEARCOAT_ROUGHNESS : Double = 0.0

///|
pub const DEFAULT_CLEARCOAT_NORMAL_SCALE : Double = 1.0

///|
pub const DEFAULT_TRANSMISSION_FACTOR : Double = 0.0

///|
pub const DEFAULT_THICKNESS_FACTOR : Double = 0.0

///|
pub const DEFAULT_ATTENUATION_COLOR_R : Double = 1.0

///|
pub const DEFAULT_ATTENUATION_COLOR_G : Double = 1.0

///|
pub const DEFAULT_ATTENUATION_COLOR_B : Double = 1.0

///|
pub const DEFAULT_SPECULAR_FACTOR : Double = 1.0

///|
pub const DEFAULT_SPECULAR_COLOR_R : Double = 1.0

///|
pub const DEFAULT_SPECULAR_COLOR_G : Double = 1.0

///|
pub const DEFAULT_SPECULAR_COLOR_B : Double = 1.0

///|
pub const DEFAULT_SHEEN_COLOR_R : Double = 0.0

///|
pub const DEFAULT_SHEEN_COLOR_G : Double = 0.0

///|
pub const DEFAULT_SHEEN_COLOR_B : Double = 0.0

///|
pub const DEFAULT_SHEEN_ROUGHNESS : Double = 0.0

///|
pub const DEFAULT_UV_OFFSET_U : Double = 0.0

///|
pub const DEFAULT_UV_OFFSET_V : Double = 0.0

///|
pub const DEFAULT_UV_ROTATION : Double = 0.0

///|
pub const DEFAULT_UV_SCALE_U : Double = 1.0

///|
pub const DEFAULT_UV_SCALE_V : Double = 1.0

///|
pub const DEFAULT_TEXCOORD : UInt32 = 0U

///|
/// MikkTSpace and supplied-tangent validation thresholds (`design.md:39`).
pub const TANGENT_MIN_LENGTH_SQ : Double = 1.0e-12

///|
pub const TANGENT_HANDEDNESS_TOL : Double = 1.0e-4

///|
pub const TANGENT_COLLINEAR_DOT_MAX : Double = 0.999

///|
/// Mathematical constants for cross-target bit-exact `KHR_texture_transform` trig.
const MAT_PI : Double = 3.14159265358979323846

///|
const MAT_TWO_PI : Double = 6.28318530717958647692

///|
const MAT_HALF_PI : Double = 1.57079632679489661923

///|
/// Deterministic pure-arithmetic `sin(x)` in `Double` over `[-pi/2, pi/2]`
/// (13th-order Taylor polynomial, max error < 1e-11, zero libm drift across
/// `js`, `native`, and `wasm-gc`).
pub fn det_sin(x : Double) -> Double {
  let inv_two_pi = 1.0 / MAT_TWO_PI
  let scaled = x * inv_two_pi
  let k = if scaled >= 0.0 {
    (scaled + 0.5).trunc()
  } else {
    (scaled - 0.5).trunc()
  }
  let mut r = x - k * MAT_TWO_PI
  if r > MAT_HALF_PI {
    r = MAT_PI - r
  } else if r < -MAT_HALF_PI {
    r = -MAT_PI - r
  }
  let r2 = r * r
  let c3 = -1.0 / 6.0
  let c5 = 1.0 / 120.0
  let c7 = -1.0 / 5040.0
  let c9 = 1.0 / 362880.0
  let c11 = -1.0 / 39916800.0
  let c13 = 1.0 / 6227020800.0
  r *
  (1.0 + r2 * (c3 + r2 * (c5 + r2 * (c7 + r2 * (c9 + r2 * (c11 + r2 * c13))))))
}

///|
/// Deterministic pure-arithmetic `cos(x)` in `Double`.
pub fn det_cos(x : Double) -> Double {
  det_sin(x + MAT_HALF_PI)
}

///|
/// IEC 61966-2-1 sRGB to scene-linear transfer for a normalized `[0, 1]` channel
/// (`SWB5-001`, `SWB5-007`, `SWB5-008`).
pub fn srgb_channel_to_linear(c : Double) -> Double {
  if c <= 0.0 {
    0.0
  } else if c <= 0.04045 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
/// IEC 61966-2-1 scene-linear to sRGB transfer for a normalized `[0, 1]` channel.
pub fn linear_channel_to_srgb(c : Double) -> Double {
  if c <= 0.0 {
    0.0
  } else if c <= 0.0031308 {
    c * 12.92
  } else {
    1.055 * @math.pow(c, 1.0 / 2.4) - 0.055
  }
}

///|
/// Returns the finite check predicate (`!is_nan && !is_inf`).
pub fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Validates that `v` is finite; refuses with `NonFiniteNumber` otherwise.
fn check_finite(
  v : Double,
  field_path : String,
  extension_name : String?,
) -> Result[Double, MaterialRefusal] {
  if is_finite_double(v) {
    Ok(v)
  } else {
    Err(
      MaterialRefusal::new(
        kind=NonFiniteNumber,
        field_path~,
        extension_name~,
        message="Expected finite numeric value (NaN/Inf refused)",
      ),
    )
  }
}

///|
/// Validates `lo <= v <= hi` for a finite number.
fn check_range_closed(
  v : Double,
  lo : Double,
  hi : Double,
  field_path : String,
  extension_name : String?,
) -> Result[Double, MaterialRefusal] {
  match check_finite(v, field_path, extension_name) {
    Err(e) => Err(e)
    Ok(x) =>
      if x < lo || x > hi {
        Err(
          MaterialRefusal::new(
            kind=OutOfRangeValue,
            field_path~,
            extension_name~,
            message="Value outside allowed closed glTF range",
          ),
        )
      } else {
        Ok(x)
      }
  }
}

///|
/// Validates `v >= lo` for a finite number.
fn check_min_inclusive(
  v : Double,
  lo : Double,
  field_path : String,
  extension_name : String?,
) -> Result[Double, MaterialRefusal] {
  match check_finite(v, field_path, extension_name) {
    Err(e) => Err(e)
    Ok(x) =>
      if x < lo {
        Err(
          MaterialRefusal::new(
            kind=OutOfRangeValue,
            field_path~,
            extension_name~,
            message="Value below glTF inclusive minimum",
          ),
        )
      } else {
        Ok(x)
      }
  }
}

///|
/// Validates `v > lo` for a finite number (used for `attenuationDistance > 0`).
fn check_min_exclusive(
  v : Double,
  lo : Double,
  field_path : String,
  extension_name : String?,
) -> Result[Double, MaterialRefusal] {
  match check_finite(v, field_path, extension_name) {
    Err(e) => Err(e)
    Ok(x) =>
      if x <= lo {
        Err(
          MaterialRefusal::new(
            kind=OutOfRangeValue,
            field_path~,
            extension_name~,
            message="Value must be strictly greater than glTF exclusive minimum",
          ),
        )
      } else {
        Ok(x)
      }
  }
}

///|
/// Validates a Khronos `KHR_materials_ior` value (`ior == 0.0 || ior >= 1.0`,
/// rejecting `NaN`, `Inf`, `< 0.0`, and `(0.0, 1.0)`) and computes dielectric
/// `F0 = ((ior - 1) / (ior + 1))^2` (`design.md:43`, `SWB5-006`).
pub fn dielectric_f0_from_ior(
  ior : Double,
  field_path~ : String,
) -> Result[Double, MaterialRefusal] {
  match check_finite(ior, field_path, Some(EXT_KHR_MATERIALS_IOR)) {
    Err(e) => Err(e)
    Ok(x) =>
      if x == 0.0 || x >= 1.0 {
        let ratio = (x - 1.0) / (x + 1.0)
        Ok(ratio * ratio)
      } else {
        Err(
          MaterialRefusal::new(
            kind=OutOfRangeValue,
            field_path~,
            extension_name=Some(EXT_KHR_MATERIALS_IOR),
            message="KHR_materials_ior.ior must be 0.0 or >= 1.0",
          ),
        )
      }
  }
}

///|
/// Returns the frozen list of all 9 supported glTF 2.0 material extensions.
pub fn supported_material_extensions() -> Array[String] {
  [
    EXT_KHR_TEXTURE_TRANSFORM,
    EXT_KHR_MATERIALS_CLEARCOAT,
    EXT_KHR_MATERIALS_TRANSMISSION,
    EXT_KHR_MATERIALS_VOLUME,
    EXT_KHR_MATERIALS_IOR,
    EXT_KHR_MATERIALS_SPECULAR,
    EXT_KHR_MATERIALS_SHEEN,
    EXT_KHR_MATERIALS_EMISSIVE_STRENGTH,
    EXT_KHR_MATERIALS_UNLIT,
  ]
}

///|
/// Maps a supported glTF 2.0 material extension name to its `EXT_FLAG_*` bit.
pub fn extension_flag_for_name(name : String) -> UInt32? {
  match name {
    "KHR_texture_transform" => Some(EXT_FLAG_TEXTURE_TRANSFORM)
    "KHR_materials_clearcoat" => Some(EXT_FLAG_CLEARCOAT)
    "KHR_materials_transmission" => Some(EXT_FLAG_TRANSMISSION)
    "KHR_materials_volume" => Some(EXT_FLAG_VOLUME)
    "KHR_materials_ior" => Some(EXT_FLAG_IOR)
    "KHR_materials_specular" => Some(EXT_FLAG_SPECULAR)
    "KHR_materials_sheen" => Some(EXT_FLAG_SHEEN)
    "KHR_materials_emissive_strength" => Some(EXT_FLAG_EMISSIVE_STRENGTH)
    "KHR_materials_unlit" => Some(EXT_FLAG_UNLIT)
    _ => None
  }
}

///|
/// Returns `true` when `name` is one of the 9 frozen Jenevelle v5 material extensions.
pub fn is_supported_material_extension(name : String) -> Bool {
  match extension_flag_for_name(name) {
    Some(_) => true
    None => false
  }
}

///|
/// Resolves `extensionsRequired` before allocating any material resources
/// (`design.md:34`, `SWB5-010`). Rejects the first unsupported required extension
/// with a stable `extensionsRequired[i]` field path and named `extension_name`.
pub fn validate_required_extensions(
  extensions_required : Array[String],
) -> Result[Unit, MaterialRefusal] {
  for i = 0; i < extensions_required.length(); i = i + 1 {
    let ext = extensions_required[i]
    if !is_supported_material_extension(ext) {
      return Err(
        MaterialRefusal::new(
          kind=UnsupportedRequiredExtension,
          field_path="extensionsRequired[" + i.to_string() + "]",
          extension_name=Some(ext),
          message="Unsupported required glTF material extension: " + ext,
        ),
      )
    }
  }
  Ok(())
}

///|
/// Classifies optional material extensions (`extensionsUsed` / material `extensions`
/// NOT listed in `extensionsRequired`): unknown optional extensions degrade
/// gracefully to the interoperable core material with an observable `DegradationNote`
/// (`design.md:34`, `SWB5-010`).
pub fn classify_optional_extensions(
  optional_extensions : Array[String],
  material_field_prefix : String,
) -> Array[DegradationNote] {
  let notes : Array[DegradationNote] = []
  for i = 0; i < optional_extensions.length(); i = i + 1 {
    let ext = optional_extensions[i]
    if !is_supported_material_extension(ext) {
      notes.push({
        kind: UnknownOptionalExtension,
        field_path: material_field_prefix + ".extensions." + ext,
        extension_name: Some(ext),
        detail: "Unknown optional extension ignored; using interoperable core material",
      })
    }
  }
  notes
}

///|
/// Returns the frozen glTF 2.0 channel, transfer-function, and UBO offset
/// specification for `slot` (`design.md:38-45, 60-63`).
pub fn slot_channel_spec(slot : TextureSlot) -> SlotChannelSpec {
  match slot {
    BaseColor =>
      {
        slot: BaseColor,
        slot_ordinal: 0U,
        gltf_field: "pbrMetallicRoughness.baseColorTexture",
        rgb_transfer: Srgb,
        alpha_transfer: Linear,
        channel_mask: Rgba,
        base_encoding_flags: UV_ENC_SRGB_RGB,
        ubo_slot_byte_offset: 144,
        extension_name: None,
      }
    MetallicRoughness =>
      {
        slot: MetallicRoughness,
        slot_ordinal: 1U,
        gltf_field: "pbrMetallicRoughness.metallicRoughnessTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: Gb,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_G | UV_ENC_CHANNEL_B,
        ubo_slot_byte_offset: 148,
        extension_name: None,
      }
    Normal =>
      {
        slot: Normal,
        slot_ordinal: 2U,
        gltf_field: "normalTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: Rgb,
        base_encoding_flags: UV_ENC_NORMAL_TANGENT_SPACE,
        ubo_slot_byte_offset: 152,
        extension_name: None,
      }
    Occlusion =>
      {
        slot: Occlusion,
        slot_ordinal: 3U,
        gltf_field: "occlusionTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: R,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_R,
        ubo_slot_byte_offset: 156,
        extension_name: None,
      }
    Emissive =>
      {
        slot: Emissive,
        slot_ordinal: 4U,
        gltf_field: "emissiveTexture",
        rgb_transfer: Srgb,
        alpha_transfer: Linear,
        channel_mask: Rgb,
        base_encoding_flags: UV_ENC_SRGB_RGB,
        ubo_slot_byte_offset: 160,
        extension_name: None,
      }
    Clearcoat =>
      {
        slot: Clearcoat,
        slot_ordinal: 5U,
        gltf_field: "extensions.KHR_materials_clearcoat.clearcoatTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: R,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_R,
        ubo_slot_byte_offset: 164,
        extension_name: Some(EXT_KHR_MATERIALS_CLEARCOAT),
      }
    ClearcoatRoughness =>
      {
        slot: ClearcoatRoughness,
        slot_ordinal: 6U,
        gltf_field: "extensions.KHR_materials_clearcoat.clearcoatRoughnessTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: G,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_G,
        ubo_slot_byte_offset: 168,
        extension_name: Some(EXT_KHR_MATERIALS_CLEARCOAT),
      }
    ClearcoatNormal =>
      {
        slot: ClearcoatNormal,
        slot_ordinal: 7U,
        gltf_field: "extensions.KHR_materials_clearcoat.clearcoatNormalTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: Rgb,
        base_encoding_flags: UV_ENC_NORMAL_TANGENT_SPACE,
        ubo_slot_byte_offset: 172,
        extension_name: Some(EXT_KHR_MATERIALS_CLEARCOAT),
      }
    Transmission =>
      {
        slot: Transmission,
        slot_ordinal: 8U,
        gltf_field: "extensions.KHR_materials_transmission.transmissionTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: R,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_R,
        ubo_slot_byte_offset: 176,
        extension_name: Some(EXT_KHR_MATERIALS_TRANSMISSION),
      }
    Thickness =>
      {
        slot: Thickness,
        slot_ordinal: 9U,
        gltf_field: "extensions.KHR_materials_volume.thicknessTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: G,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_G,
        ubo_slot_byte_offset: 180,
        extension_name: Some(EXT_KHR_MATERIALS_VOLUME),
      }
    SpecularFactor =>
      {
        slot: SpecularFactor,
        slot_ordinal: 10U,
        gltf_field: "extensions.KHR_materials_specular.specularTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: A,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_A,
        ubo_slot_byte_offset: 184,
        extension_name: Some(EXT_KHR_MATERIALS_SPECULAR),
      }
    SpecularColor =>
      {
        slot: SpecularColor,
        slot_ordinal: 11U,
        gltf_field: "extensions.KHR_materials_specular.specularColorTexture",
        rgb_transfer: Srgb,
        alpha_transfer: Linear,
        channel_mask: Rgb,
        base_encoding_flags: UV_ENC_SRGB_RGB,
        ubo_slot_byte_offset: 188,
        extension_name: Some(EXT_KHR_MATERIALS_SPECULAR),
      }
    SheenColor =>
      {
        slot: SheenColor,
        slot_ordinal: 12U,
        gltf_field: "extensions.KHR_materials_sheen.sheenColorTexture",
        rgb_transfer: Srgb,
        alpha_transfer: Linear,
        channel_mask: Rgb,
        base_encoding_flags: UV_ENC_SRGB_RGB,
        ubo_slot_byte_offset: 192,
        extension_name: Some(EXT_KHR_MATERIALS_SHEEN),
      }
    SheenRoughness =>
      {
        slot: SheenRoughness,
        slot_ordinal: 13U,
        gltf_field: "extensions.KHR_materials_sheen.sheenRoughnessTexture",
        rgb_transfer: Linear,
        alpha_transfer: Linear,
        channel_mask: A,
        base_encoding_flags: UV_ENC_LINEAR | UV_ENC_CHANNEL_A,
        ubo_slot_byte_offset: 196,
        extension_name: Some(EXT_KHR_MATERIALS_SHEEN),
      }
  }
}

///|
/// Returns all 14 frozen `SlotChannelSpec` entries in canonical `0..13` order.
pub fn all_slot_channel_specs() -> Array[SlotChannelSpec] {
  let slots = TextureSlot::all()
  let out : Array[SlotChannelSpec] = Array(capacity=slots.length())
  for i = 0; i < slots.length(); i = i + 1 {
    out.push(slot_channel_spec(slots[i]))
  }
  out
}

///|
/// Returns the frozen MikkTSpace and supplied-tangent contract (`design.md:39`).
pub fn tangent_basis_contract() -> TangentBasisContract {
  {
    prefer_supplied_gltf_tangents: true,
    split_mirrored_handedness_seams: true,
    rebuild_signed_orthonormal_basis_after_skinning: true,
    neutral_fallback_tangent: Vec4F32::new(
      (1.0 : Float),
      (0.0 : Float),
      (0.0 : Float),
      (1.0 : Float),
    ),
    neutral_fallback_alt_tangent: Vec4F32::new(
      (0.0 : Float),
      (0.0 : Float),
      (1.0 : Float),
      (1.0 : Float),
    ),
    min_length_sq: TANGENT_MIN_LENGTH_SQ,
    handedness_tolerance: TANGENT_HANDEDNESS_TOL,
  }
}

///|
/// Validates a supplied glTF `TANGENT` vec4 `(tx, ty, tz, tw)`: requires finite
/// components, non-degenerate xyz length (`>= TANGENT_MIN_LENGTH_SQ`), and
/// signed handedness `tw` within `TANGENT_HANDEDNESS_TOL` of `+1.0` or `-1.0`.
pub fn validate_supplied_tangent(
  tx : Double,
  ty : Double,
  tz : Double,
  tw : Double,
  field_path~ : String,
) -> Result[TangentSign, MaterialRefusal] {
  if !is_finite_double(tx) ||
    !is_finite_double(ty) ||
    !is_finite_double(tz) ||
    !is_finite_double(tw) {
    return Err(
      MaterialRefusal::new(
        kind=NonFiniteNumber,
        field_path~,
        message="Supplied glTF TANGENT contains NaN or Inf",
      ),
    )
  }
  let len_sq = tx * tx + ty * ty + tz * tz
  if len_sq < TANGENT_MIN_LENGTH_SQ {
    return Err(
      MaterialRefusal::new(
        kind=InvalidTangentBasis,
        field_path~,
        message="Supplied glTF TANGENT vector is degenerate (zero length)",
      ),
    )
  }
  let diff_pos = (tw - 1.0).abs()
  let diff_neg = (tw + 1.0).abs()
  if diff_pos <= TANGENT_HANDEDNESS_TOL {
    Ok(Positive)
  } else if diff_neg <= TANGENT_HANDEDNESS_TOL {
    Ok(Negative)
  } else {
    Err(
      MaterialRefusal::new(
        kind=InvalidTangentBasis,
        field_path~,
        message="Supplied glTF TANGENT.w handedness must be +1.0 or -1.0",
      ),
    )
  }
}

///|
/// Returns the deterministic neutral fallback tangent for degenerate UVs
/// (`(1, 0, 0, +1)` unless nearly collinear with `normal`, then `(0, 0, 1, +1)`).
pub fn neutral_tangent_for_normal(
  nx : Double,
  ny : Double,
  nz : Double,
) -> Vec4F32 {
  let len_sq = nx * nx + ny * ny + nz * nz
  if !is_finite_double(len_sq) || len_sq < TANGENT_MIN_LENGTH_SQ {
    return Vec4F32::new(
      (1.0 : Float),
      (0.0 : Float),
      (0.0 : Float),
      (1.0 : Float),
    )
  }
  let inv_len = 1.0 / len_sq.sqrt()
  let dot_x = (nx * inv_len).abs()
  if dot_x > TANGENT_COLLINEAR_DOT_MAX {
    Vec4F32::new((0.0 : Float), (0.0 : Float), (1.0 : Float), (1.0 : Float))
  } else {
    Vec4F32::new((1.0 : Float), (0.0 : Float), (0.0 : Float), (1.0 : Float))
  }
}

///|
/// Selects the tangent-basis generation policy for a normal-mapped primitive
/// (`design.md:39`, `SWB5-002`): prefers valid glTF tangents, otherwise runs
/// MikkTSpace on the normal texture's **effective UV set** (including any
/// `KHR_texture_transform.texCoord` override), or emits an observable
/// `DegenerateUvNeutralTangent` degradation diagnostic when UVs are degenerate.
pub fn select_tangent_source(
  normal_uv_binding : UvBinding?,
  has_valid_gltf_tangents : Bool,
  normal_uv_degenerate : Bool,
  field_path~ : String,
) -> (TangentSourceMode, DegradationNote?) {
  match normal_uv_binding {
    None => (NotRequired, None)
    Some(binding) =>
      if has_valid_gltf_tangents {
        (SuppliedGltfTangent, None)
      } else if normal_uv_degenerate {
        (
          NeutralTangentFallback,
          Some({
            kind: DegenerateUvNeutralTangent,
            field_path,
            extension_name: None,
            detail: "Degenerate UVs on normal map effective UV set " +
              binding.uv_set.to_string() +
              "; using neutral tangent fallback",
          }),
        )
      } else {
        (MikkTSpaceGenerated(effective_uv_set=binding.uv_set), None)
      }
  }
}

///|
/// Computes the canonical Khronos `KHR_texture_transform` affine rows (`T * R * S`)
/// matching `design.md:40, 66` and `GLTFLoader.js`:
/// - `row0 = (scale_u * cos(r), scale_v * sin(r), offset_u, 0.0)`
/// - `row1 = (-scale_u * sin(r), scale_v * cos(r), offset_v, 0.0)`
///
/// Rejects any non-finite input with `NonFiniteNumber`.
pub fn compute_khr_texture_transform_rows(
  offset_u : Double,
  offset_v : Double,
  rotation_rad : Double,
  scale_u : Double,
  scale_v : Double,
  field_path~ : String,
) -> Result[(Vec4F32, Vec4F32), MaterialRefusal] {
  let ext = Some(EXT_KHR_TEXTURE_TRANSFORM)
  match check_finite(offset_u, field_path + ".offset[0]", ext) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_finite(offset_v, field_path + ".offset[1]", ext) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_finite(rotation_rad, field_path + ".rotation", ext) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_finite(scale_u, field_path + ".scale[0]", ext) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_finite(scale_v, field_path + ".scale[1]", ext) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let c = det_cos(rotation_rad)
  let s = det_sin(rotation_rad)
  let row0 = Vec4F32::from_doubles(scale_u * c, scale_v * s, offset_u, 0.0)
  let row1 = Vec4F32::from_doubles(-scale_u * s, scale_v * c, offset_v, 0.0)
  Ok((row0, row1))
}

///|
/// Validates one texture slot binding against `MaterialResourceContext` and
/// computes its frozen 48 B `UvBinding` (`design.md:34, 40, 66`, `SWB5-003`).
pub fn validate_and_build_uv_binding(
  binding : TextureSlotBindingInput,
  ctx : MaterialResourceContext,
  field_path~ : String,
) -> Result[UvBinding, MaterialRefusal] {
  if binding.texture_index < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path=field_path + ".index",
        message="Negative glTF texture ordinal",
      ),
    )
  }
  if binding.texture_index >= ctx.texture_count {
    return Err(
      MaterialRefusal::new(
        kind=MissingTextureResource,
        field_path=field_path + ".index",
        message="Texture index exceeds available glTF texture resource count",
      ),
    )
  }
  if binding.sampler_index < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path=field_path + ".sampler",
        message="Negative glTF sampler ordinal",
      ),
    )
  }
  if binding.sampler_index >= ctx.sampler_count {
    return Err(
      MaterialRefusal::new(
        kind=MissingSamplerResource,
        field_path=field_path + ".sampler",
        message="Sampler index exceeds available glTF sampler resource count",
      ),
    )
  }
  if binding.base_texcoord < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path=field_path + ".texCoord",
        message="Negative base texCoord ordinal",
      ),
    )
  }
  let spec = slot_channel_spec(binding.slot)
  let enc_flags = spec.base_encoding_flags
  let mut effective_texcoord = binding.base_texcoord
  let mut has_transform = false
  let mut texcoord_overridden = false
  let mut offset_u = DEFAULT_UV_OFFSET_U
  let mut offset_v = DEFAULT_UV_OFFSET_V
  let mut rotation_rad = DEFAULT_UV_ROTATION
  let mut scale_u = DEFAULT_UV_SCALE_U
  let mut scale_v = DEFAULT_UV_SCALE_V
  match binding.transform {
    None => ()
    Some(tr) => {
      has_transform = true
      offset_u = tr.offset_u
      offset_v = tr.offset_v
      rotation_rad = tr.rotation_rad
      scale_u = tr.scale_u
      scale_v = tr.scale_v
      match tr.texcoord_override {
        None => ()
        Some(ov) => {
          if ov < 0 {
            return Err(
              MaterialRefusal::new(
                kind=InvalidOrdinal,
                field_path=field_path +
                  ".extensions.KHR_texture_transform.texCoord",
                extension_name=Some(EXT_KHR_TEXTURE_TRANSFORM),
                message="Negative KHR_texture_transform.texCoord ordinal",
              ),
            )
          }
          effective_texcoord = ov
          texcoord_overridden = true
        }
      }
    }
  }
  let slot_ext_supported = match spec.extension_name {
    None => true
    Some(ext_name) => is_supported_material_extension(ext_name)
  }
  let transform_ext_supported = if has_transform {
    is_supported_material_extension(EXT_KHR_TEXTURE_TRANSFORM)
  } else {
    true
  }
  let ext_supported = slot_ext_supported && transform_ext_supported
  if !@v6p.material_uv_slot_admitted(
      effective_texcoord,
      ctx.available_uv_set_count,
      ext_supported,
    ) {
    if !ext_supported {
      let ext_name = match spec.extension_name {
        Some(name) => name
        None => EXT_KHR_TEXTURE_TRANSFORM
      }
      return Err(
        MaterialRefusal::new(
          kind=UnsupportedRequiredExtension,
          field_path~,
          extension_name=Some(ext_name),
          message="Material texture slot extension is not supported",
        ),
      )
    }
    let tc_path = if texcoord_overridden {
      field_path + ".extensions.KHR_texture_transform.texCoord"
    } else {
      field_path + ".texCoord"
    }
    let ext_opt = if texcoord_overridden {
      Some(EXT_KHR_TEXTURE_TRANSFORM)
    } else {
      None
    }
    return Err(
      MaterialRefusal::new(
        kind=MissingUvSet,
        field_path=tc_path,
        extension_name=ext_opt,
        message="Selected effective UV set exceeds primitive available UV sets",
      ),
    )
  }
  let transform_path = field_path + ".extensions.KHR_texture_transform"
  let (row0, row1) = match
    compute_khr_texture_transform_rows(
      offset_u,
      offset_v,
      rotation_rad,
      scale_u,
      scale_v,
      field_path=transform_path,
    ) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  Ok({
    slot: binding.slot,
    uv_set: effective_texcoord.reinterpret_as_uint(),
    texture_index: binding.texture_index.reinterpret_as_uint(),
    sampler_index: binding.sampler_index.reinterpret_as_uint(),
    encoding_flags: enc_flags,
    offset_u: double_to_canonical_f32(offset_u),
    offset_v: double_to_canonical_f32(offset_v),
    rotation_rad: double_to_canonical_f32(rotation_rad),
    scale_u: double_to_canonical_f32(scale_u),
    scale_v: double_to_canonical_f32(scale_v),
    affine_row0: row0,
    affine_row1: row1,
    has_transform,
    texcoord_overridden,
    sampler: binding.sampler,
  })
}

///|
/// Builds a `SlotIndexTable` from the 14 canonical slot local indices.
fn build_slot_index_table(indices : Array[UInt32]) -> SlotIndexTable {
  {
    base_color: indices[0],
    metallic_roughness: indices[1],
    normal: indices[2],
    occlusion: indices[3],
    emissive: indices[4],
    clearcoat: indices[5],
    clearcoat_roughness: indices[6],
    clearcoat_normal: indices[7],
    transmission: indices[8],
    thickness: indices[9],
    specular_factor: indices[10],
    specular_color: indices[11],
    sheen_color: indices[12],
    sheen_roughness: indices[13],
    reserved_0: RESERVED_U32_ZERO,
    reserved_1: RESERVED_U32_ZERO,
  }
}

///|
/// Complete pre-cache material admission and canonical normalization
/// (`design.md:34-66`, `SWB5-001`..`SWB5-003`, `SWB5-005`..`SWB5-008`, `SWB5-010`).
///
/// Order of checks:
/// 1. Resolve `extensionsRequired` BEFORE allocating any material state.
/// 2. Refuse malformed known extensions (never silently fall back to core).
/// 3. Validate context & material ordinals, enum values, finite numbers, and glTF ranges.
/// 4. Enforce `<= 14` UV entries, distinct texture slots, valid texture/sampler/UV ordinals,
///    and canonical slot-order compaction (`0..13`) independent of input slot order.
/// 5. Record observable `DegradationNote` entries for unknown optional extensions or
///    degenerate-UV neutral tangent fallback.
pub fn validate_and_build_material(
  input : MaterialDescriptorInput,
  ctx : MaterialResourceContext,
) -> Result[MaterialIR, MaterialRefusal] {
  // 1. Resolve extensionsRequired BEFORE any allocation.
  match validate_required_extensions(input.extensions_required) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if input.material_index < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="materials",
        message="Negative glTF material index ordinal",
      ),
    )
  }
  if ctx.texture_count < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="textures",
        message="Negative texture resource count",
      ),
    )
  }
  if ctx.sampler_count < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="samplers",
        message="Negative sampler resource count",
      ),
    )
  }
  if ctx.available_uv_set_count < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="primitive.attributes",
        message="Negative available UV set count",
      ),
    )
  }
  let prefix = "materials[" + input.material_index.to_string() + "]"
  // 2. Refuse any malformed known extension rather than silently falling back.
  if input.malformed_known_extensions.length() > 0 {
    let (ext_name, detail) = input.malformed_known_extensions[0]
    return Err(
      MaterialRefusal::new(
        kind=MalformedKnownExtension,
        field_path=prefix + ".extensions." + ext_name,
        extension_name=Some(ext_name),
        message="Malformed known extension '" + ext_name + "': " + detail,
      ),
    )
  }
  // 3. Enforce UV table cap before slot allocation.
  if input.texture_slots.length() > MAX_UV_ENTRIES_PER_MATERIAL {
    return Err(
      MaterialRefusal::new(
        kind=UvTableLimitExceeded,
        field_path=prefix + ".textures",
        message="Material exceeds maximum 14 UV table entries",
      ),
    )
  }
  // 4. Validate alphaMode & alphaCutoff.
  let alpha_mode = match
    AlphaMode::from_gltf_str(input.alpha_mode_raw, field_path=prefix + ".alphaMode") {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  let alpha_cutoff = match
    check_min_inclusive(input.alpha_cutoff, 0.0, prefix + ".alphaCutoff", None) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  // 5. Validate core PBR metallic-roughness factors & scales.
  let bc_r = match
    check_range_closed(
      input.base_color_r,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.baseColorFactor[0]",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let bc_g = match
    check_range_closed(
      input.base_color_g,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.baseColorFactor[1]",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let bc_b = match
    check_range_closed(
      input.base_color_b,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.baseColorFactor[2]",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let bc_a = match
    check_range_closed(
      input.base_color_a,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.baseColorFactor[3]",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let metallic_factor = match
    check_range_closed(
      input.metallic_factor,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.metallicFactor",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let roughness_factor = match
    check_range_closed(
      input.roughness_factor,
      0.0,
      1.0,
      prefix + ".pbrMetallicRoughness.roughnessFactor",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let normal_scale = match
    check_finite(input.normal_scale, prefix + ".normalTexture.scale", None) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let occlusion_strength = match
    check_range_closed(
      input.occlusion_strength,
      0.0,
      1.0,
      prefix + ".occlusionTexture.strength",
      None,
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let em_r = match
    check_range_closed(input.emissive_r, 0.0, 1.0, prefix + ".emissiveFactor[0]", None) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let em_g = match
    check_range_closed(input.emissive_g, 0.0, 1.0, prefix + ".emissiveFactor[1]", None) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let em_b = match
    check_range_closed(input.emissive_b, 0.0, 1.0, prefix + ".emissiveFactor[2]", None) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  // 6. Validate extension factors (emissive_strength, ior, clearcoat, transmission, volume, specular, sheen).
  let emissive_strength = match
    check_min_inclusive(
      input.emissive_strength,
      0.0,
      prefix + ".extensions.KHR_materials_emissive_strength.emissiveStrength",
      Some(EXT_KHR_MATERIALS_EMISSIVE_STRENGTH),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  match
    dielectric_f0_from_ior(
      input.ior,
      field_path=prefix + ".extensions.KHR_materials_ior.ior",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ior_f32 = double_to_canonical_f32(input.ior)
  let clearcoat_factor = match
    check_range_closed(
      input.clearcoat_factor,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_clearcoat.clearcoatFactor",
      Some(EXT_KHR_MATERIALS_CLEARCOAT),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let clearcoat_roughness = match
    check_range_closed(
      input.clearcoat_roughness,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_clearcoat.clearcoatRoughnessFactor",
      Some(EXT_KHR_MATERIALS_CLEARCOAT),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let clearcoat_normal_scale = match
    check_finite(
      input.clearcoat_normal_scale,
      prefix + ".extensions.KHR_materials_clearcoat.clearcoatNormalTexture.scale",
      Some(EXT_KHR_MATERIALS_CLEARCOAT),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let transmission_factor = match
    check_range_closed(
      input.transmission_factor,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_transmission.transmissionFactor",
      Some(EXT_KHR_MATERIALS_TRANSMISSION),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let thickness_factor = match
    check_min_inclusive(
      input.thickness_factor,
      0.0,
      prefix + ".extensions.KHR_materials_volume.thicknessFactor",
      Some(EXT_KHR_MATERIALS_VOLUME),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  let att_r = match
    check_range_closed(
      input.attenuation_color_r,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_volume.attenuationColor[0]",
      Some(EXT_KHR_MATERIALS_VOLUME),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let att_g = match
    check_range_closed(
      input.attenuation_color_g,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_volume.attenuationColor[1]",
      Some(EXT_KHR_MATERIALS_VOLUME),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let att_b = match
    check_range_closed(
      input.attenuation_color_b,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_volume.attenuationColor[2]",
      Some(EXT_KHR_MATERIALS_VOLUME),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let attenuation_distance : Float? = match input.attenuation_distance {
    None => None
    Some(d) =>
      match
        check_min_exclusive(
          d,
          0.0,
          prefix + ".extensions.KHR_materials_volume.attenuationDistance",
          Some(EXT_KHR_MATERIALS_VOLUME),
        ) {
        Err(e) => return Err(e)
        Ok(v) => Some(double_to_canonical_f32(v))
      }
  }
  let specular_factor = match
    check_range_closed(
      input.specular_factor,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_specular.specularFactor",
      Some(EXT_KHR_MATERIALS_SPECULAR),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  // Per Khronos KHR_materials_specular schema, specularColorFactor components have minimum 0.0 (unbounded above).
  let spec_r = match
    check_min_inclusive(
      input.specular_color_r,
      0.0,
      prefix + ".extensions.KHR_materials_specular.specularColorFactor[0]",
      Some(EXT_KHR_MATERIALS_SPECULAR),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let spec_g = match
    check_min_inclusive(
      input.specular_color_g,
      0.0,
      prefix + ".extensions.KHR_materials_specular.specularColorFactor[1]",
      Some(EXT_KHR_MATERIALS_SPECULAR),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let spec_b = match
    check_min_inclusive(
      input.specular_color_b,
      0.0,
      prefix + ".extensions.KHR_materials_specular.specularColorFactor[2]",
      Some(EXT_KHR_MATERIALS_SPECULAR),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sheen_r = match
    check_range_closed(
      input.sheen_color_r,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_sheen.sheenColorFactor[0]",
      Some(EXT_KHR_MATERIALS_SHEEN),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sheen_g = match
    check_range_closed(
      input.sheen_color_g,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_sheen.sheenColorFactor[1]",
      Some(EXT_KHR_MATERIALS_SHEEN),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sheen_b = match
    check_range_closed(
      input.sheen_color_b,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_sheen.sheenColorFactor[2]",
      Some(EXT_KHR_MATERIALS_SHEEN),
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sheen_roughness = match
    check_range_closed(
      input.sheen_roughness,
      0.0,
      1.0,
      prefix + ".extensions.KHR_materials_sheen.sheenRoughnessFactor",
      Some(EXT_KHR_MATERIALS_SHEEN),
    ) {
    Err(e) => return Err(e)
    Ok(v) => double_to_canonical_f32(v)
  }
  // 7. Validate and canonicalize per-slot UV bindings into fixed 0..13 slot order.
  let slot_map : Array[UvBinding?] = Array::make(
    MAX_UV_ENTRIES_PER_MATERIAL,
    None,
  )
  let mut ext_flags = ExtensionFlags::none()
  if input.has_emissive_strength_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_EMISSIVE_STRENGTH)
  }
  if input.has_ior_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_IOR)
  }
  if input.has_clearcoat_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_CLEARCOAT)
  }
  if input.has_transmission_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_TRANSMISSION)
  }
  if input.has_volume_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_VOLUME)
  }
  if input.has_specular_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_SPECULAR)
  }
  if input.has_sheen_ext {
    ext_flags = ext_flags.with_flag(EXT_FLAG_SHEEN)
  }
  if input.is_unlit {
    ext_flags = ext_flags.with_flag(EXT_FLAG_UNLIT)
  }
  for i = 0; i < input.texture_slots.length(); i = i + 1 {
    let raw_slot = input.texture_slots[i]
    let spec = slot_channel_spec(raw_slot.slot)
    let slot_ord = raw_slot.slot.index()
    let slot_path = prefix + "." + spec.gltf_field
    match slot_map[slot_ord] {
      Some(_) =>
        return Err(
          MaterialRefusal::new(
            kind=DuplicateRequiredSlot,
            field_path=slot_path,
            extension_name=spec.extension_name,
            message="Duplicate texture binding for slot " + raw_slot.slot.as_str(),
          ),
        )
      None => ()
    }
    let built = match
      validate_and_build_uv_binding(raw_slot, ctx, field_path=slot_path) {
      Err(e) => return Err(e)
      Ok(b) => b
    }
    slot_map[slot_ord] = Some(built)
    if built.has_transform {
      ext_flags = ext_flags.with_flag(EXT_FLAG_TEXTURE_TRANSFORM)
    }
    match spec.extension_name {
      None => ()
      Some(ext_n) =>
        match extension_flag_for_name(ext_n) {
          Some(bit) => ext_flags = ext_flags.with_flag(bit)
          None => ()
        }
    }
  }
  // Compact in canonical slot order 0..13 (key-order invariant per SWB5-011).
  let canonical_indices : Array[UInt32] = Array::make(
    MAX_UV_ENTRIES_PER_MATERIAL,
    ABSENT_SLOT_SENTINEL,
  )
  let uv_bindings : Array[UvBinding] = []
  let mut presence_flags : UInt32 = 0U
  for ord = 0; ord < MAX_UV_ENTRIES_PER_MATERIAL; ord = ord + 1 {
    match slot_map[ord] {
      None => ()
      Some(binding) => {
        let local_idx = uv_bindings.length().reinterpret_as_uint()
        uv_bindings.push(binding)
        canonical_indices[ord] = local_idx
        presence_flags = presence_flags | binding.slot.presence_bit()
      }
    }
  }
  match attenuation_distance {
    None => presence_flags = presence_flags | PRESENCE_INFINITE_ATTENUATION_DISTANCE
    Some(_) => ()
  }
  if ctx.has_valid_gltf_tangents {
    presence_flags = presence_flags | PRESENCE_HAS_TANGENTS
  }
  // 8. Collect observable degradation notes (unknown optional extensions + tangent fallback).
  let degradation_notes = classify_optional_extensions(
    input.optional_extensions,
    prefix,
  )
  let (tangent_source, tangent_note) = select_tangent_source(
    slot_map[TextureSlot::Normal.index()],
    ctx.has_valid_gltf_tangents,
    ctx.normal_uv_degenerate,
    field_path=prefix + ".normalTexture",
  )
  match tangent_note {
    None => ()
    Some(n) => degradation_notes.push(n)
  }
  Ok({
    name: input.name,
    base_color_factor: Vec4F32::from_doubles(bc_r, bc_g, bc_b, bc_a),
    emissive_factor: Vec3F32::from_doubles(em_r, em_g, em_b),
    emissive_strength,
    metallic_factor,
    roughness_factor,
    normal_scale,
    occlusion_strength,
    alpha_mode,
    alpha_cutoff,
    double_sided: input.double_sided,
    ior: ior_f32,
    clearcoat_factor,
    clearcoat_roughness,
    clearcoat_normal_scale,
    transmission_factor,
    thickness_factor,
    attenuation_color: Vec3F32::from_doubles(att_r, att_g, att_b),
    attenuation_distance,
    specular_factor,
    specular_color_factor: Vec3F32::from_doubles(spec_r, spec_g, spec_b),
    sheen_color_factor: Vec3F32::from_doubles(sheen_r, sheen_g, sheen_b),
    sheen_roughness_factor: sheen_roughness,
    extension_flags: ext_flags,
    presence_flags,
    uv_table_base: input.uv_table_base,
    slot_indices: build_slot_index_table(canonical_indices),
    uv_bindings,
    tangent_source,
    degradation_notes,
  })
}
