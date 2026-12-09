///|
/// Frozen domain types for Jenevelle v5 PBR materials and glTF 2.0 extensions
/// (`SWB5-001`..`SWB5-003`, `SWB5-005`..`SWB5-008`, `SWB5-010`, and shared
/// contracts consumed by `v5_shader` and `v5_render`).
///
/// Every public IR type is strictly immutable (zero `mut` fields; `MaterialIR`
/// is opaque externally and constructible only through validated admission).

///|
/// Canonicalizes IEEE 754 negative zero (`-0.0`) to positive zero (`+0.0`) for
/// deterministic binary32 UBO bytes across `js`, `native`, and `wasm-gc`.
fn canonicalize_f32(v : Float) -> Float {
  if v == (0.0 : Float) {
    (0.0 : Float)
  } else {
    v
  }
}

///|
/// Canonicalizes a finite `Double` into a rounded binary32 `Float` with `-0.0`
/// normalized to `+0.0`.
fn double_to_canonical_f32(v : Double) -> Float {
  canonicalize_f32(Float::from_double(v))
}

///|
/// Immutable 3-component IEEE 754 binary32 vector (linear RGB or direction).
#derive(Debug, Eq)
pub(all) struct Vec3F32 {
  x : Float
  y : Float
  z : Float
}

///|
/// Constructs a canonicalized `Vec3F32` (normalizing `-0.0` to `+0.0`).
pub fn Vec3F32::new(x : Float, y : Float, z : Float) -> Vec3F32 {
  {
    x: canonicalize_f32(x),
    y: canonicalize_f32(y),
    z: canonicalize_f32(z),
  }
}

///|
/// Constructs a canonicalized `Vec3F32` from `Double` components.
pub fn Vec3F32::from_doubles(x : Double, y : Double, z : Double) -> Vec3F32 {
  {
    x: double_to_canonical_f32(x),
    y: double_to_canonical_f32(y),
    z: double_to_canonical_f32(z),
  }
}

///|
/// Immutable 4-component IEEE 754 binary32 vector aligned to a 16-byte UBO row.
#derive(Debug, Eq)
pub(all) struct Vec4F32 {
  x : Float
  y : Float
  z : Float
  w : Float
}

///|
/// Constructs a canonicalized `Vec4F32` (normalizing `-0.0` to `+0.0`).
pub fn Vec4F32::new(x : Float, y : Float, z : Float, w : Float) -> Vec4F32 {
  {
    x: canonicalize_f32(x),
    y: canonicalize_f32(y),
    z: canonicalize_f32(z),
    w: canonicalize_f32(w),
  }
}

///|
/// Constructs a canonicalized `Vec4F32` from `Double` components.
pub fn Vec4F32::from_doubles(
  x : Double,
  y : Double,
  z : Double,
  w : Double,
) -> Vec4F32 {
  {
    x: double_to_canonical_f32(x),
    y: double_to_canonical_f32(y),
    z: double_to_canonical_f32(z),
    w: double_to_canonical_f32(w),
  }
}

///|
/// glTF 2.0 material alpha coverage mode (`design.md:41, 59`).
#derive(Debug, Eq)
pub(all) enum AlphaMode {
  Opaque
  Mask
  Blend
}

///|
/// Returns the canonical `u32` ABI ordinal for `AlphaMode` (`0`, `1`, `2`).
pub fn AlphaMode::as_u32(self : AlphaMode) -> UInt32 {
  match self {
    Opaque => 0U
    Mask => 1U
    Blend => 2U
  }
}

///|
/// Returns the exact glTF 2.0 specification string for `AlphaMode`.
pub fn AlphaMode::as_gltf_str(self : AlphaMode) -> String {
  match self {
    Opaque => "OPAQUE"
    Mask => "MASK"
    Blend => "BLEND"
  }
}

///|
/// Parses a glTF 2.0 `alphaMode` string or returns a field-path refusal.
pub fn AlphaMode::from_gltf_str(
  raw : String,
  field_path~ : String,
) -> Result[AlphaMode, MaterialRefusal] {
  match raw {
    "OPAQUE" => Ok(Opaque)
    "MASK" => Ok(Mask)
    "BLEND" => Ok(Blend)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidEnumValue,
          field_path~,
          message="Invalid glTF alphaMode '" +
            raw +
            "' (expected OPAQUE, MASK, or BLEND)",
        ),
      )
  }
}

///|
/// Decodes an `AlphaMode` from its canonical `u32` ABI ordinal.
pub fn AlphaMode::from_u32(
  code : UInt32,
  field_path~ : String,
) -> Result[AlphaMode, MaterialRefusal] {
  if code == 0U {
    Ok(Opaque)
  } else if code == 1U {
    Ok(Mask)
  } else if code == 2U {
    Ok(Blend)
  } else {
    Err(
      MaterialRefusal::new(
        kind=InvalidEnumValue,
        field_path~,
        message="Invalid AlphaMode ordinal (expected 0, 1, or 2)",
      ),
    )
  }
}

///|
/// Color-space transfer function for texture texel decoding (`design.md:38-45`).
#derive(Debug, Eq)
pub(all) enum TransferFunction {
  Linear
  Srgb
}

///|
/// Returns the canonical lowercase name of `TransferFunction`.
pub fn TransferFunction::as_str(self : TransferFunction) -> String {
  match self {
    Linear => "linear"
    Srgb => "srgb"
  }
}

///|
/// Active texture channel mask specified by glTF 2.0 and its extensions.
#derive(Debug, Eq)
pub(all) enum ChannelMask {
  R
  G
  B
  A
  Gb
  Rgb
  Rgba
}

///|
/// Returns the canonical channel string for `ChannelMask`.
pub fn ChannelMask::as_str(self : ChannelMask) -> String {
  match self {
    R => "R"
    G => "G"
    B => "B"
    A => "A"
    Gb => "GB"
    Rgb => "RGB"
    Rgba => "RGBA"
  }
}

///|
/// Returns the `UV_ENC_CHANNEL_*` bitmask for `ChannelMask`.
pub fn ChannelMask::encoding_bits(self : ChannelMask) -> UInt32 {
  match self {
    R => UV_ENC_CHANNEL_R
    G => UV_ENC_CHANNEL_G
    B => UV_ENC_CHANNEL_B
    A => UV_ENC_CHANNEL_A
    Gb => UV_ENC_CHANNEL_G | UV_ENC_CHANNEL_B
    Rgb => UV_ENC_CHANNEL_RGB
    Rgba => UV_ENC_CHANNEL_RGBA
  }
}

///|
/// All 14 canonical logical texture slots matching `design.md:60-63` in exact
/// UBO slot order (`0..13`), bounded by `MAX_UV_ENTRIES_PER_MATERIAL = 14`.
#derive(Debug, Eq)
pub(all) enum TextureSlot {
  BaseColor
  MetallicRoughness
  Normal
  Occlusion
  Emissive
  Clearcoat
  ClearcoatRoughness
  ClearcoatNormal
  Transmission
  Thickness
  SpecularFactor
  SpecularColor
  SheenColor
  SheenRoughness
}

///|
/// Returns the `0..13` integer slot ordinal for `TextureSlot`.
pub fn TextureSlot::index(self : TextureSlot) -> Int32 {
  match self {
    BaseColor => 0
    MetallicRoughness => 1
    Normal => 2
    Occlusion => 3
    Emissive => 4
    Clearcoat => 5
    ClearcoatRoughness => 6
    ClearcoatNormal => 7
    Transmission => 8
    Thickness => 9
    SpecularFactor => 10
    SpecularColor => 11
    SheenColor => 12
    SheenRoughness => 13
  }
}

///|
/// Returns the `0U..13U` unsigned ordinal for `TextureSlot`.
pub fn TextureSlot::as_u32(self : TextureSlot) -> UInt32 {
  self.index().reinterpret_as_uint()
}

///|
/// Returns the single-bit mask (`1U << ordinal`) in `presence_flags`.
pub fn TextureSlot::presence_bit(self : TextureSlot) -> UInt32 {
  1U << self.index()
}

///|
/// Returns the canonical glTF slot identifier string.
pub fn TextureSlot::as_str(self : TextureSlot) -> String {
  match self {
    BaseColor => "baseColorTexture"
    MetallicRoughness => "metallicRoughnessTexture"
    Normal => "normalTexture"
    Occlusion => "occlusionTexture"
    Emissive => "emissiveTexture"
    Clearcoat => "clearcoatTexture"
    ClearcoatRoughness => "clearcoatRoughnessTexture"
    ClearcoatNormal => "clearcoatNormalTexture"
    Transmission => "transmissionTexture"
    Thickness => "thicknessTexture"
    SpecularFactor => "specularTexture"
    SpecularColor => "specularColorTexture"
    SheenColor => "sheenColorTexture"
    SheenRoughness => "sheenRoughnessTexture"
  }
}

///|
/// Decodes a `TextureSlot` from its `0U..13U` ordinal or returns a refusal.
pub fn TextureSlot::from_u32(
  ordinal : UInt32,
  field_path~ : String,
) -> Result[TextureSlot, MaterialRefusal] {
  match ordinal {
    0U => Ok(BaseColor)
    1U => Ok(MetallicRoughness)
    2U => Ok(Normal)
    3U => Ok(Occlusion)
    4U => Ok(Emissive)
    5U => Ok(Clearcoat)
    6U => Ok(ClearcoatRoughness)
    7U => Ok(ClearcoatNormal)
    8U => Ok(Transmission)
    9U => Ok(Thickness)
    10U => Ok(SpecularFactor)
    11U => Ok(SpecularColor)
    12U => Ok(SheenColor)
    13U => Ok(SheenRoughness)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidOrdinal,
          field_path~,
          message="Invalid texture slot ordinal (expected 0..13)",
        ),
      )
  }
}

///|
/// Returns all 14 `TextureSlot` variants in canonical UBO order (`0..13`).
pub fn TextureSlot::all() -> Array[TextureSlot] {
  [
    BaseColor,
    MetallicRoughness,
    Normal,
    Occlusion,
    Emissive,
    Clearcoat,
    ClearcoatRoughness,
    ClearcoatNormal,
    Transmission,
    Thickness,
    SpecularFactor,
    SpecularColor,
    SheenColor,
    SheenRoughness,
  ]
}

///|
/// Frozen glTF 2.0 channel, color-space, and UBO offset contract for one slot.
#derive(Debug, Eq)
pub(all) struct SlotChannelSpec {
  slot : TextureSlot
  slot_ordinal : UInt32
  gltf_field : String
  rgb_transfer : TransferFunction
  alpha_transfer : TransferFunction
  channel_mask : ChannelMask
  base_encoding_flags : UInt32
  ubo_slot_byte_offset : Int32
  extension_name : String?
}

///|
/// glTF 2.0 texture sampler wrapping mode (`design.md:40`).
#derive(Debug, Eq)
pub(all) enum SamplerWrapMode {
  ClampToEdge
  MirroredRepeat
  Repeat
}

///|
/// Returns the glTF 2.0 / WebGL enum integer code for `SamplerWrapMode`.
pub fn SamplerWrapMode::as_gltf_code(self : SamplerWrapMode) -> Int32 {
  match self {
    ClampToEdge => GLTF_WRAP_CLAMP_TO_EDGE
    MirroredRepeat => GLTF_WRAP_MIRRORED_REPEAT
    Repeat => GLTF_WRAP_REPEAT
  }
}

///|
/// Decodes a glTF 2.0 sampler wrap code or refuses with `InvalidEnumValue`.
pub fn SamplerWrapMode::from_gltf_code(
  code : Int32,
  field_path~ : String,
) -> Result[SamplerWrapMode, MaterialRefusal] {
  if code == GLTF_WRAP_CLAMP_TO_EDGE {
    Ok(ClampToEdge)
  } else if code == GLTF_WRAP_MIRRORED_REPEAT {
    Ok(MirroredRepeat)
  } else if code == GLTF_WRAP_REPEAT {
    Ok(Repeat)
  } else {
    Err(
      MaterialRefusal::new(
        kind=InvalidEnumValue,
        field_path~,
        message="Invalid glTF sampler wrap mode (expected 33071, 33648, or 10497)",
      ),
    )
  }
}

///|
/// glTF 2.0 texture sampler magnification filter.
#derive(Debug, Eq)
pub(all) enum SamplerMagFilter {
  Nearest
  Linear
}

///|
/// Returns the glTF 2.0 / WebGL enum integer code for `SamplerMagFilter`.
pub fn SamplerMagFilter::as_gltf_code(self : SamplerMagFilter) -> Int32 {
  match self {
    Nearest => GLTF_FILTER_NEAREST
    Linear => GLTF_FILTER_LINEAR
  }
}

///|
/// Decodes a glTF 2.0 magnification filter code or refuses with `InvalidEnumValue`.
pub fn SamplerMagFilter::from_gltf_code(
  code : Int32,
  field_path~ : String,
) -> Result[SamplerMagFilter, MaterialRefusal] {
  if code == GLTF_FILTER_NEAREST {
    Ok(Nearest)
  } else if code == GLTF_FILTER_LINEAR {
    Ok(Linear)
  } else {
    Err(
      MaterialRefusal::new(
        kind=InvalidEnumValue,
        field_path~,
        message="Invalid glTF sampler magFilter (expected 9728 or 9729)",
      ),
    )
  }
}

///|
/// glTF 2.0 texture sampler minification filter.
#derive(Debug, Eq)
pub(all) enum SamplerMinFilter {
  Nearest
  Linear
  NearestMipmapNearest
  LinearMipmapNearest
  NearestMipmapLinear
  LinearMipmapLinear
}

///|
/// Returns the glTF 2.0 / WebGL enum integer code for `SamplerMinFilter`.
pub fn SamplerMinFilter::as_gltf_code(self : SamplerMinFilter) -> Int32 {
  match self {
    Nearest => GLTF_FILTER_NEAREST
    Linear => GLTF_FILTER_LINEAR
    NearestMipmapNearest => GLTF_FILTER_NEAREST_MIPMAP_NEAREST
    LinearMipmapNearest => GLTF_FILTER_LINEAR_MIPMAP_NEAREST
    NearestMipmapLinear => GLTF_FILTER_NEAREST_MIPMAP_LINEAR
    LinearMipmapLinear => GLTF_FILTER_LINEAR_MIPMAP_LINEAR
  }
}

///|
/// Decodes a glTF 2.0 minification filter code or refuses with `InvalidEnumValue`.
pub fn SamplerMinFilter::from_gltf_code(
  code : Int32,
  field_path~ : String,
) -> Result[SamplerMinFilter, MaterialRefusal] {
  if code == GLTF_FILTER_NEAREST {
    Ok(Nearest)
  } else if code == GLTF_FILTER_LINEAR {
    Ok(Linear)
  } else if code == GLTF_FILTER_NEAREST_MIPMAP_NEAREST {
    Ok(NearestMipmapNearest)
  } else if code == GLTF_FILTER_LINEAR_MIPMAP_NEAREST {
    Ok(LinearMipmapNearest)
  } else if code == GLTF_FILTER_NEAREST_MIPMAP_LINEAR {
    Ok(NearestMipmapLinear)
  } else if code == GLTF_FILTER_LINEAR_MIPMAP_LINEAR {
    Ok(LinearMipmapLinear)
  } else {
    Err(
      MaterialRefusal::new(
        kind=InvalidEnumValue,
        field_path~,
        message="Invalid glTF sampler minFilter (expected 9728, 9729, or 9984..9987)",
      ),
    )
  }
}

///|
/// Immutable resolved texture sampler descriptor (`design.md:40`).
#derive(Debug, Eq)
pub(all) struct SamplerDescriptor {
  wrap_s : SamplerWrapMode
  wrap_t : SamplerWrapMode
  mag_filter : SamplerMagFilter
  min_filter : SamplerMinFilter
}

///|
/// Returns the glTF 2.0 default sampler descriptor (`REPEAT`, `REPEAT`, `LINEAR`, `LINEAR_MIPMAP_LINEAR`).
pub fn SamplerDescriptor::default_gltf() -> SamplerDescriptor {
  {
    wrap_s: Repeat,
    wrap_t: Repeat,
    mag_filter: Linear,
    min_filter: LinearMipmapLinear,
  }
}

///|
/// Immutable bitmask of active glTF 2.0 material extensions (`bits 0..8`).
#derive(Debug, Eq)
pub(all) struct ExtensionFlags {
  bits : UInt32
}

///|
/// Returns an empty `ExtensionFlags` bitmask (`0U`).
pub fn ExtensionFlags::none() -> ExtensionFlags {
  { bits: EXT_FLAG_NONE }
}

///|
/// Validates that no reserved upper bits are set and returns `ExtensionFlags`.
pub fn ExtensionFlags::from_bits(
  bits : UInt32,
  field_path~ : String,
) -> Result[ExtensionFlags, MaterialRefusal] {
  if (bits & EXT_FLAG_ALL_MASK) != bits {
    Err(
      MaterialRefusal::new(
        kind=InvalidReservedBits,
        field_path~,
        message="Reserved bits set in ExtensionFlags bitmask",
      ),
    )
  } else {
    Ok({ bits, })
  }
}

///|
/// Returns a new `ExtensionFlags` with `flag` set (clamped to valid mask).
pub fn ExtensionFlags::with_flag(
  self : ExtensionFlags,
  flag : UInt32,
) -> ExtensionFlags {
  { bits: (self.bits | flag) & EXT_FLAG_ALL_MASK }
}

///|
/// Returns `true` when all bits in `flag` are set.
pub fn ExtensionFlags::has(self : ExtensionFlags, flag : UInt32) -> Bool {
  (self.bits & flag) == flag
}

///|
/// Returns `true` when zero reserved bits are set in `self.bits`.
pub fn ExtensionFlags::is_valid(self : ExtensionFlags) -> Bool {
  (self.bits & EXT_FLAG_ALL_MASK) == self.bits
}

///|
pub fn ExtensionFlags::has_texture_transform(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_TEXTURE_TRANSFORM)
}

///|
pub fn ExtensionFlags::has_clearcoat(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_CLEARCOAT)
}

///|
pub fn ExtensionFlags::has_transmission(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_TRANSMISSION)
}

///|
pub fn ExtensionFlags::has_volume(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_VOLUME)
}

///|
pub fn ExtensionFlags::has_ior(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_IOR)
}

///|
pub fn ExtensionFlags::has_specular(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_SPECULAR)
}

///|
pub fn ExtensionFlags::has_sheen(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_SHEEN)
}

///|
pub fn ExtensionFlags::has_emissive_strength(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_EMISSIVE_STRENGTH)
}

///|
pub fn ExtensionFlags::has_unlit(self : ExtensionFlags) -> Bool {
  self.has(EXT_FLAG_UNLIT)
}

///|
/// Signed handedness of a glTF tangent frame (`B = sign * cross(N, T)`).
#derive(Debug, Eq)
pub(all) enum TangentSign {
  Positive
  Negative
}

///|
/// Returns `+1.0` for `Positive` and `-1.0` for `Negative`.
pub fn TangentSign::as_f32(self : TangentSign) -> Float {
  match self {
    Positive => (1.0 : Float)
    Negative => (-1.0 : Float)
  }
}

///|
/// Selected tangent basis source for normal mapping (`design.md:39`, `SWB5-002`).
#derive(Debug, Eq)
pub(all) enum TangentSourceMode {
  NotRequired
  SuppliedGltfTangent
  MikkTSpaceGenerated(effective_uv_set~ : UInt32)
  NeutralTangentFallback
}

///|
/// Frozen MikkTSpace and supplied-tangent basis contract (`design.md:39`).
#derive(Debug, Eq)
pub(all) struct TangentBasisContract {
  prefer_supplied_gltf_tangents : Bool
  split_mirrored_handedness_seams : Bool
  rebuild_signed_orthonormal_basis_after_skinning : Bool
  neutral_fallback_tangent : Vec4F32
  neutral_fallback_alt_tangent : Vec4F32
  min_length_sq : Double
  handedness_tolerance : Double
}

///|
/// Raw `KHR_texture_transform` parameters prior to affine row baking.
#derive(Debug, Eq)
pub(all) struct UvTransformParams {
  offset_u : Double
  offset_v : Double
  rotation_rad : Double
  scale_u : Double
  scale_v : Double
  texcoord_override : Int32?
}

///|
/// Returns the identity `KHR_texture_transform` parameters (`offset=[0,0]`, `rotation=0`, `scale=[1,1]`, no `texCoord` override).
pub fn UvTransformParams::identity() -> UvTransformParams {
  {
    offset_u: DEFAULT_UV_OFFSET_U,
    offset_v: DEFAULT_UV_OFFSET_V,
    rotation_rad: DEFAULT_UV_ROTATION,
    scale_u: DEFAULT_UV_SCALE_U,
    scale_v: DEFAULT_UV_SCALE_V,
    texcoord_override: None,
  }
}

///|
/// Frozen immutable per-slot UV binding entry (`design.md:40, 66`).
///
/// Packs directly into the canonical 48-byte UV UBO entry:
/// - `affine_row0`: `(sx * cos(r), sy * sin(r), offset_u, 0.0)` (16 B)
/// - `affine_row1`: `(-sx * sin(r), sy * cos(r), offset_v, 0.0)` (16 B)
/// - `uvec4(uv_set, texture_index, sampler_index, encoding_flags)` (16 B)
#derive(Debug, Eq)
pub(all) struct UvBinding {
  slot : TextureSlot
  uv_set : UInt32
  texture_index : UInt32
  sampler_index : UInt32
  encoding_flags : UInt32
  offset_u : Float
  offset_v : Float
  rotation_rad : Float
  scale_u : Float
  scale_v : Float
  affine_row0 : Vec4F32
  affine_row1 : Vec4F32
  has_transform : Bool
  texcoord_overridden : Bool
  sampler : SamplerDescriptor
}

///|
/// Evaluates the canonical Khronos `KHR_texture_transform` affine rows on `(u, v)`:
/// `u' = row0.x * u + row0.y * v + row0.z`
/// `v' = row1.x * u + row1.y * v + row1.z`
pub fn UvBinding::apply_uv(
  self : UvBinding,
  u : Double,
  v : Double,
) -> (Double, Double) {
  let out_u = self.affine_row0.x.to_double() * u +
    self.affine_row0.y.to_double() * v +
    self.affine_row0.z.to_double()
  let out_v = self.affine_row1.x.to_double() * u +
    self.affine_row1.y.to_double() * v +
    self.affine_row1.z.to_double()
  (out_u, out_v)
}

///|
/// Typed refusal categories emitted by material validation (`SWB5-010`).
#derive(Debug, Eq)
pub(all) enum MaterialRefusalKind {
  UnsupportedRequiredExtension
  MalformedKnownExtension
  NonFiniteNumber
  OutOfRangeValue
  InvalidEnumValue
  InvalidOrdinal
  MissingTextureResource
  MissingSamplerResource
  MissingUvSet
  UvTableLimitExceeded
  DuplicateRequiredSlot
  InvalidFieldType
  InvalidTangentBasis
  InvalidReservedBits
  SchemaViolation
}

///|
/// Returns the canonical snake_case identifier for `MaterialRefusalKind`.
pub fn MaterialRefusalKind::as_str(self : MaterialRefusalKind) -> String {
  match self {
    UnsupportedRequiredExtension => "unsupported_required_extension"
    MalformedKnownExtension => "malformed_known_extension"
    NonFiniteNumber => "non_finite_number"
    OutOfRangeValue => "out_of_range_value"
    InvalidEnumValue => "invalid_enum_value"
    InvalidOrdinal => "invalid_ordinal"
    MissingTextureResource => "missing_texture_resource"
    MissingSamplerResource => "missing_sampler_resource"
    MissingUvSet => "missing_uv_set"
    UvTableLimitExceeded => "uv_table_limit_exceeded"
    DuplicateRequiredSlot => "duplicate_required_slot"
    InvalidFieldType => "invalid_field_type"
    InvalidTangentBasis => "invalid_tangent_basis"
    InvalidReservedBits => "invalid_reserved_bits"
    SchemaViolation => "schema_violation"
  }
}

///|
/// Typed field-path refusal diagnostic emitted before material allocation or
/// cache insertion (`design.md:34`, `SWB5-010`).
#derive(Debug, Eq)
pub(all) struct MaterialRefusal {
  kind : MaterialRefusalKind
  field_path : String
  extension_name : String?
  message : String
}

///|
/// Constructs a `MaterialRefusal` carrying a stable field path and optional
/// rejected extension name.
pub fn MaterialRefusal::new(
  kind~ : MaterialRefusalKind,
  field_path~ : String,
  message~ : String,
  extension_name? : String? = None,
) -> MaterialRefusal {
  { kind, field_path, extension_name, message }
}

///|
/// Observable non-fatal degradation categories (`design.md:34, 39`).
#derive(Debug, Eq)
pub(all) enum DegradationKind {
  UnknownOptionalExtension
  DegenerateUvNeutralTangent
}

///|
/// Returns the canonical snake_case identifier for `DegradationKind`.
pub fn DegradationKind::as_str(self : DegradationKind) -> String {
  match self {
    UnknownOptionalExtension => "unknown_optional_extension"
    DegenerateUvNeutralTangent => "degenerate_uv_neutral_tangent"
  }
}

///|
/// Observable degradation record attached to an admitted `MaterialIR`.
#derive(Debug, Eq)
pub(all) struct DegradationNote {
  kind : DegradationKind
  field_path : String
  extension_name : String?
  detail : String
}

///|
/// Pre-validation input binding for a single texture slot.
#derive(Debug, Eq)
pub(all) struct TextureSlotBindingInput {
  slot : TextureSlot
  texture_index : Int32
  sampler_index : Int32
  base_texcoord : Int32
  sampler : SamplerDescriptor
  transform : UvTransformParams?
}

///|
/// Resource bounds and primitive tangent state used during material admission.
#derive(Debug, Eq)
pub(all) struct MaterialResourceContext {
  texture_count : Int32
  sampler_count : Int32
  available_uv_set_count : Int32
  has_valid_gltf_tangents : Bool
  normal_uv_degenerate : Bool
}

///|
/// Returns an empty resource context (`0` textures, `0` samplers, `1` UV set).
pub fn MaterialResourceContext::default_empty() -> MaterialResourceContext {
  {
    texture_count: 0,
    sampler_count: 0,
    available_uv_set_count: 1,
    has_valid_gltf_tangents: false,
    normal_uv_degenerate: false,
  }
}

///|
/// Unvalidated material descriptor passed into `validate_and_build_material`.
///
/// Numeric fields use `Double` so callers and tests can feed raw JSON numbers
/// (including `NaN`, `+/-Inf`, and out-of-range values) for strict refusal.
#derive(Debug, Eq)
pub(all) struct MaterialDescriptorInput {
  material_index : Int32
  name : String
  extensions_required : Array[String]
  optional_extensions : Array[String]
  malformed_known_extensions : Array[(String, String)]
  base_color_r : Double
  base_color_g : Double
  base_color_b : Double
  base_color_a : Double
  emissive_r : Double
  emissive_g : Double
  emissive_b : Double
  emissive_strength : Double
  has_emissive_strength_ext : Bool
  metallic_factor : Double
  roughness_factor : Double
  normal_scale : Double
  occlusion_strength : Double
  alpha_mode_raw : String
  alpha_cutoff : Double
  double_sided : Bool
  ior : Double
  has_ior_ext : Bool
  clearcoat_factor : Double
  clearcoat_roughness : Double
  clearcoat_normal_scale : Double
  has_clearcoat_ext : Bool
  transmission_factor : Double
  has_transmission_ext : Bool
  thickness_factor : Double
  attenuation_color_r : Double
  attenuation_color_g : Double
  attenuation_color_b : Double
  attenuation_distance : Double?
  has_volume_ext : Bool
  specular_factor : Double
  specular_color_r : Double
  specular_color_g : Double
  specular_color_b : Double
  has_specular_ext : Bool
  sheen_color_r : Double
  sheen_color_g : Double
  sheen_color_b : Double
  sheen_roughness : Double
  has_sheen_ext : Bool
  is_unlit : Bool
  uv_table_base : UInt32
  texture_slots : Array[TextureSlotBindingInput]
}

///|
/// Constructs a `MaterialDescriptorInput` populated with exact glTF 2.0 core
/// and extension schema defaults (`design.md:36-45`).
pub fn MaterialDescriptorInput::default_core() -> MaterialDescriptorInput {
  {
    material_index: 0,
    name: "",
    extensions_required: [],
    optional_extensions: [],
    malformed_known_extensions: [],
    base_color_r: DEFAULT_BASE_COLOR_R,
    base_color_g: DEFAULT_BASE_COLOR_G,
    base_color_b: DEFAULT_BASE_COLOR_B,
    base_color_a: DEFAULT_BASE_COLOR_A,
    emissive_r: DEFAULT_EMISSIVE_R,
    emissive_g: DEFAULT_EMISSIVE_G,
    emissive_b: DEFAULT_EMISSIVE_B,
    emissive_strength: DEFAULT_EMISSIVE_STRENGTH,
    has_emissive_strength_ext: false,
    metallic_factor: DEFAULT_METALLIC_FACTOR,
    roughness_factor: DEFAULT_ROUGHNESS_FACTOR,
    normal_scale: DEFAULT_NORMAL_SCALE,
    occlusion_strength: DEFAULT_OCCLUSION_STRENGTH,
    alpha_mode_raw: "OPAQUE",
    alpha_cutoff: DEFAULT_ALPHA_CUTOFF,
    double_sided: DEFAULT_DOUBLE_SIDED,
    ior: DEFAULT_IOR,
    has_ior_ext: false,
    clearcoat_factor: DEFAULT_CLEARCOAT_FACTOR,
    clearcoat_roughness: DEFAULT_CLEARCOAT_ROUGHNESS,
    clearcoat_normal_scale: DEFAULT_CLEARCOAT_NORMAL_SCALE,
    has_clearcoat_ext: false,
    transmission_factor: DEFAULT_TRANSMISSION_FACTOR,
    has_transmission_ext: false,
    thickness_factor: DEFAULT_THICKNESS_FACTOR,
    attenuation_color_r: DEFAULT_ATTENUATION_COLOR_R,
    attenuation_color_g: DEFAULT_ATTENUATION_COLOR_G,
    attenuation_color_b: DEFAULT_ATTENUATION_COLOR_B,
    attenuation_distance: None,
    has_volume_ext: false,
    specular_factor: DEFAULT_SPECULAR_FACTOR,
    specular_color_r: DEFAULT_SPECULAR_COLOR_R,
    specular_color_g: DEFAULT_SPECULAR_COLOR_G,
    specular_color_b: DEFAULT_SPECULAR_COLOR_B,
    has_specular_ext: false,
    sheen_color_r: DEFAULT_SHEEN_COLOR_R,
    sheen_color_g: DEFAULT_SHEEN_COLOR_G,
    sheen_color_b: DEFAULT_SHEEN_COLOR_B,
    sheen_roughness: DEFAULT_SHEEN_ROUGHNESS,
    has_sheen_ext: false,
    is_unlit: false,
    uv_table_base: 0U,
    texture_slots: [],
  }
}

///|
/// Canonical 14-slot local UV index table plus 2 reserved zero words matching
/// byte offsets `144..204` of the 256-byte material UBO (`design.md:60-63`).
#derive(Debug, Eq)
pub(all) struct SlotIndexTable {
  base_color : UInt32
  metallic_roughness : UInt32
  normal : UInt32
  occlusion : UInt32
  emissive : UInt32
  clearcoat : UInt32
  clearcoat_roughness : UInt32
  clearcoat_normal : UInt32
  transmission : UInt32
  thickness : UInt32
  specular_factor : UInt32
  specular_color : UInt32
  sheen_color : UInt32
  sheen_roughness : UInt32
  reserved_0 : UInt32
  reserved_1 : UInt32
}

///|
/// Returns a `SlotIndexTable` with all 14 slots set to `ABSENT_SLOT_SENTINEL`
/// and both reserved slots set strictly to `0U`.
pub fn SlotIndexTable::all_absent() -> SlotIndexTable {
  {
    base_color: ABSENT_SLOT_SENTINEL,
    metallic_roughness: ABSENT_SLOT_SENTINEL,
    normal: ABSENT_SLOT_SENTINEL,
    occlusion: ABSENT_SLOT_SENTINEL,
    emissive: ABSENT_SLOT_SENTINEL,
    clearcoat: ABSENT_SLOT_SENTINEL,
    clearcoat_roughness: ABSENT_SLOT_SENTINEL,
    clearcoat_normal: ABSENT_SLOT_SENTINEL,
    transmission: ABSENT_SLOT_SENTINEL,
    thickness: ABSENT_SLOT_SENTINEL,
    specular_factor: ABSENT_SLOT_SENTINEL,
    specular_color: ABSENT_SLOT_SENTINEL,
    sheen_color: ABSENT_SLOT_SENTINEL,
    sheen_roughness: ABSENT_SLOT_SENTINEL,
    reserved_0: RESERVED_U32_ZERO,
    reserved_1: RESERVED_U32_ZERO,
  }
}

///|
/// Looks up the local UV index (`0U..13U` or `ABSENT_SLOT_SENTINEL`) for `slot`.
pub fn SlotIndexTable::slot_index(
  self : SlotIndexTable,
  slot : TextureSlot,
) -> UInt32 {
  match slot {
    BaseColor => self.base_color
    MetallicRoughness => self.metallic_roughness
    Normal => self.normal
    Occlusion => self.occlusion
    Emissive => self.emissive
    Clearcoat => self.clearcoat
    ClearcoatRoughness => self.clearcoat_roughness
    ClearcoatNormal => self.clearcoat_normal
    Transmission => self.transmission
    Thickness => self.thickness
    SpecularFactor => self.specular_factor
    SpecularColor => self.specular_color
    SheenColor => self.sheen_color
    SheenRoughness => self.sheen_roughness
  }
}

///|
/// Canonical 16-row (256-byte) logical UBO payload view (`design.md:47-65`).
/// Reserved components are guaranteed zero.
#derive(Debug, Eq)
pub(all) struct MaterialUboFields {
  row0_base_color : Vec4F32
  row1_emissive_and_strength : Vec4F32
  row2_pbr_factors : Vec4F32
  row3_alpha_ior_trans_thick : Vec4F32
  row4_attenuation : Vec4F32
  row5_coat_and_specular : Vec4F32
  row6_specular_color_sheen_rough : Vec4F32
  row7_sheen_color_and_reserved : Vec4F32
  row8_feature_flags : UInt32
  row8_alpha_mode : UInt32
  row8_presence_flags : UInt32
  row8_uv_table_base : UInt32
  slots : SlotIndexTable
  row13_reserved : Vec4F32
  row14_reserved : Vec4F32
  row15_reserved : Vec4F32
}

///|
/// Frozen immutable validated Material Intermediate Representation (`design.md:17`).
///
/// Externally opaque: constructible only via `MaterialIR::default_core()` or
/// `validate_and_build_material(...)`, ensuring every field is finite, within
/// glTF 2.0 bounds, with canonical slot indices and `<= 14` UV bindings.
#derive(Debug, Eq)
pub struct MaterialIR {
  priv name : String
  priv base_color_factor : Vec4F32
  priv emissive_factor : Vec3F32
  priv emissive_strength : Float
  priv metallic_factor : Float
  priv roughness_factor : Float
  priv normal_scale : Float
  priv occlusion_strength : Float
  priv alpha_mode : AlphaMode
  priv alpha_cutoff : Float
  priv double_sided : Bool
  priv ior : Float
  priv clearcoat_factor : Float
  priv clearcoat_roughness : Float
  priv clearcoat_normal_scale : Float
  priv transmission_factor : Float
  priv thickness_factor : Float
  priv attenuation_color : Vec3F32
  priv attenuation_distance : Float?
  priv specular_factor : Float
  priv specular_color_factor : Vec3F32
  priv sheen_color_factor : Vec3F32
  priv sheen_roughness_factor : Float
  priv extension_flags : ExtensionFlags
  priv presence_flags : UInt32
  priv uv_table_base : UInt32
  priv slot_indices : SlotIndexTable
  priv uv_bindings : Array[UvBinding]
  priv tangent_source : TangentSourceMode
  priv degradation_notes : Array[DegradationNote]
}

///|
/// Returns the immutable glTF 2.0 default core metallic-roughness `MaterialIR`.
pub fn MaterialIR::default_core() -> MaterialIR {
  {
    name: "",
    base_color_factor: Vec4F32::from_doubles(
      DEFAULT_BASE_COLOR_R,
      DEFAULT_BASE_COLOR_G,
      DEFAULT_BASE_COLOR_B,
      DEFAULT_BASE_COLOR_A,
    ),
    emissive_factor: Vec3F32::from_doubles(
      DEFAULT_EMISSIVE_R,
      DEFAULT_EMISSIVE_G,
      DEFAULT_EMISSIVE_B,
    ),
    emissive_strength: double_to_canonical_f32(DEFAULT_EMISSIVE_STRENGTH),
    metallic_factor: double_to_canonical_f32(DEFAULT_METALLIC_FACTOR),
    roughness_factor: double_to_canonical_f32(DEFAULT_ROUGHNESS_FACTOR),
    normal_scale: double_to_canonical_f32(DEFAULT_NORMAL_SCALE),
    occlusion_strength: double_to_canonical_f32(DEFAULT_OCCLUSION_STRENGTH),
    alpha_mode: Opaque,
    alpha_cutoff: double_to_canonical_f32(DEFAULT_ALPHA_CUTOFF),
    double_sided: DEFAULT_DOUBLE_SIDED,
    ior: double_to_canonical_f32(DEFAULT_IOR),
    clearcoat_factor: double_to_canonical_f32(DEFAULT_CLEARCOAT_FACTOR),
    clearcoat_roughness: double_to_canonical_f32(DEFAULT_CLEARCOAT_ROUGHNESS),
    clearcoat_normal_scale: double_to_canonical_f32(
      DEFAULT_CLEARCOAT_NORMAL_SCALE,
    ),
    transmission_factor: double_to_canonical_f32(DEFAULT_TRANSMISSION_FACTOR),
    thickness_factor: double_to_canonical_f32(DEFAULT_THICKNESS_FACTOR),
    attenuation_color: Vec3F32::from_doubles(
      DEFAULT_ATTENUATION_COLOR_R,
      DEFAULT_ATTENUATION_COLOR_G,
      DEFAULT_ATTENUATION_COLOR_B,
    ),
    attenuation_distance: None,
    specular_factor: double_to_canonical_f32(DEFAULT_SPECULAR_FACTOR),
    specular_color_factor: Vec3F32::from_doubles(
      DEFAULT_SPECULAR_COLOR_R,
      DEFAULT_SPECULAR_COLOR_G,
      DEFAULT_SPECULAR_COLOR_B,
    ),
    sheen_color_factor: Vec3F32::from_doubles(
      DEFAULT_SHEEN_COLOR_R,
      DEFAULT_SHEEN_COLOR_G,
      DEFAULT_SHEEN_COLOR_B,
    ),
    sheen_roughness_factor: double_to_canonical_f32(DEFAULT_SHEEN_ROUGHNESS),
    extension_flags: ExtensionFlags::none(),
    presence_flags: PRESENCE_INFINITE_ATTENUATION_DISTANCE,
    uv_table_base: 0U,
    slot_indices: SlotIndexTable::all_absent(),
    uv_bindings: [],
    tangent_source: NotRequired,
    degradation_notes: [],
  }
}

///|
pub fn MaterialIR::name(self : MaterialIR) -> String {
  self.name
}

///|
pub fn MaterialIR::base_color_factor(self : MaterialIR) -> Vec4F32 {
  self.base_color_factor
}

///|
pub fn MaterialIR::emissive_factor(self : MaterialIR) -> Vec3F32 {
  self.emissive_factor
}

///|
pub fn MaterialIR::emissive_strength(self : MaterialIR) -> Float {
  self.emissive_strength
}

///|
/// Computes unclamped scene-linear HDR emissive RGB (`emissive_factor * emissive_strength`).
pub fn MaterialIR::effective_emissive_linear(self : MaterialIR) -> Vec3F32 {
  let s = self.emissive_strength.to_double()
  Vec3F32::from_doubles(
    self.emissive_factor.x.to_double() * s,
    self.emissive_factor.y.to_double() * s,
    self.emissive_factor.z.to_double() * s,
  )
}

///|
pub fn MaterialIR::metallic_factor(self : MaterialIR) -> Float {
  self.metallic_factor
}

///|
pub fn MaterialIR::roughness_factor(self : MaterialIR) -> Float {
  self.roughness_factor
}

///|
pub fn MaterialIR::normal_scale(self : MaterialIR) -> Float {
  self.normal_scale
}

///|
pub fn MaterialIR::occlusion_strength(self : MaterialIR) -> Float {
  self.occlusion_strength
}

///|
pub fn MaterialIR::alpha_mode(self : MaterialIR) -> AlphaMode {
  self.alpha_mode
}

///|
pub fn MaterialIR::alpha_cutoff(self : MaterialIR) -> Float {
  self.alpha_cutoff
}

///|
pub fn MaterialIR::double_sided(self : MaterialIR) -> Bool {
  self.double_sided
}

///|
pub fn MaterialIR::ior(self : MaterialIR) -> Float {
  self.ior
}

///|
/// Computes dielectric `F0 = ((ior - 1) / (ior + 1))^2` from the validated IOR.
/// For `ior = 1.5` returns `0.04`; for `ior = 1.0` returns `0.0`; for `ior = 0.0` returns `1.0`.
pub fn MaterialIR::dielectric_f0(self : MaterialIR) -> Float {
  let ior_d = self.ior.to_double()
  let ratio = (ior_d - 1.0) / (ior_d + 1.0)
  double_to_canonical_f32(ratio * ratio)
}

///|
pub fn MaterialIR::clearcoat_factor(self : MaterialIR) -> Float {
  self.clearcoat_factor
}

///|
pub fn MaterialIR::clearcoat_roughness(self : MaterialIR) -> Float {
  self.clearcoat_roughness
}

///|
pub fn MaterialIR::clearcoat_normal_scale(self : MaterialIR) -> Float {
  self.clearcoat_normal_scale
}

///|
pub fn MaterialIR::transmission_factor(self : MaterialIR) -> Float {
  self.transmission_factor
}

///|
pub fn MaterialIR::thickness_factor(self : MaterialIR) -> Float {
  self.thickness_factor
}

///|
pub fn MaterialIR::attenuation_color(self : MaterialIR) -> Vec3F32 {
  self.attenuation_color
}

///|
pub fn MaterialIR::attenuation_distance(self : MaterialIR) -> Float? {
  self.attenuation_distance
}

///|
/// Returns `true` when attenuation distance is absent/infinite (`design.md:43, 66`).
pub fn MaterialIR::has_infinite_attenuation_distance(self : MaterialIR) -> Bool {
  (self.presence_flags & PRESENCE_INFINITE_ATTENUATION_DISTANCE) != 0U
}

///|
pub fn MaterialIR::specular_factor(self : MaterialIR) -> Float {
  self.specular_factor
}

///|
pub fn MaterialIR::specular_color_factor(self : MaterialIR) -> Vec3F32 {
  self.specular_color_factor
}

///|
pub fn MaterialIR::sheen_color_factor(self : MaterialIR) -> Vec3F32 {
  self.sheen_color_factor
}

///|
pub fn MaterialIR::sheen_roughness_factor(self : MaterialIR) -> Float {
  self.sheen_roughness_factor
}

///|
pub fn MaterialIR::extension_flags(self : MaterialIR) -> ExtensionFlags {
  self.extension_flags
}

///|
/// Returns the `u32` feature flags word at UBO byte offset `128` aligned with
/// the frozen `N02-A` `abi-descriptor.json` bit layout.
pub fn MaterialIR::feature_flags_u32(self : MaterialIR) -> UInt32 {
  let mut flags : UInt32 = 0U
  if self.double_sided {
    flags = flags | ABI_FEATURE_DOUBLE_SIDED
  }
  if self.extension_flags.has_unlit() {
    flags = flags | ABI_FEATURE_UNLIT
  }
  if self.extension_flags.has_clearcoat() {
    flags = flags | ABI_FEATURE_CLEARCOAT
  }
  if self.extension_flags.has_transmission() {
    flags = flags | ABI_FEATURE_TRANSMISSION
  }
  if self.extension_flags.has_volume() {
    flags = flags | ABI_FEATURE_VOLUME
  }
  if self.extension_flags.has_ior() {
    flags = flags | ABI_FEATURE_IOR
  }
  if self.extension_flags.has_specular() {
    flags = flags | ABI_FEATURE_SPECULAR
  }
  if self.extension_flags.has_sheen() {
    flags = flags | ABI_FEATURE_SHEEN
  }
  if self.extension_flags.has_emissive_strength() {
    flags = flags | ABI_FEATURE_EMISSIVE_STRENGTH
  }
  flags
}

///|
/// Returns `true` when `PRESENCE_HAS_TANGENTS` (`0x8000`) is set.
pub fn MaterialIR::has_tangents(self : MaterialIR) -> Bool {
  (self.presence_flags & PRESENCE_HAS_TANGENTS) != 0U
}

///|
/// Returns the `u32` presence flags word at UBO byte offset `136`.
pub fn MaterialIR::presence_flags_u32(self : MaterialIR) -> UInt32 {
  self.presence_flags
}

///|
/// Returns the `u32` UV table arena base offset at UBO byte offset `140`.
pub fn MaterialIR::uv_table_base(self : MaterialIR) -> UInt32 {
  self.uv_table_base
}

///|
pub fn MaterialIR::slot_indices(self : MaterialIR) -> SlotIndexTable {
  self.slot_indices
}

///|
/// Returns the local UV table index (`0U..13U`) for `slot`, or `ABSENT_SLOT_SENTINEL`.
pub fn MaterialIR::slot_index(self : MaterialIR, slot : TextureSlot) -> UInt32 {
  self.slot_indices.slot_index(slot)
}

///|
/// Returns `true` if `slot` is bound in this material.
pub fn MaterialIR::has_texture_slot(
  self : MaterialIR,
  slot : TextureSlot,
) -> Bool {
  self.slot_index(slot) != ABSENT_SLOT_SENTINEL
}

///|
/// Returns the number of bound UV table entries (`0..14`).
pub fn MaterialIR::uv_binding_count(self : MaterialIR) -> Int32 {
  self.uv_bindings.length()
}

///|
/// Returns the `UvBinding` at `local_index` (`0 <= local_index < uv_binding_count()`).
pub fn MaterialIR::uv_binding_at(
  self : MaterialIR,
  local_index : Int32,
) -> UvBinding? {
  if local_index < 0 || local_index >= self.uv_bindings.length() {
    None
  } else {
    Some(self.uv_bindings[local_index])
  }
}

///|
/// Returns the `UvBinding` bound to `slot`, or `None` when absent.
pub fn MaterialIR::uv_binding_for_slot(
  self : MaterialIR,
  slot : TextureSlot,
) -> UvBinding? {
  let idx = self.slot_index(slot)
  if idx == ABSENT_SLOT_SENTINEL {
    None
  } else {
    self.uv_binding_at(idx.reinterpret_as_int())
  }
}

///|
/// Returns a fresh immutable snapshot copy of all per-slot `UvBinding` records.
pub fn MaterialIR::uv_bindings_snapshot(self : MaterialIR) -> Array[UvBinding] {
  let out : Array[UvBinding] = Array(capacity=self.uv_bindings.length())
  for i = 0; i < self.uv_bindings.length(); i = i + 1 {
    out.push(self.uv_bindings[i])
  }
  out
}

///|
pub fn MaterialIR::tangent_source(self : MaterialIR) -> TangentSourceMode {
  self.tangent_source
}

///|
/// Returns a fresh copy of observable degradation notes attached to this material.
pub fn MaterialIR::degradation_notes_snapshot(
  self : MaterialIR,
) -> Array[DegradationNote] {
  let out : Array[DegradationNote] = Array(
    capacity=self.degradation_notes.length(),
  )
  for i = 0; i < self.degradation_notes.length(); i = i + 1 {
    out.push(self.degradation_notes[i])
  }
  out
}

///|
/// Returns the exact 16-row (256-byte) logical UBO layout values for `v5_shader`
/// (`design.md:47-65`) with all reserved fields guaranteed zero.
pub fn MaterialIR::ubo_fields(self : MaterialIR) -> MaterialUboFields {
  let zero_vec4 = Vec4F32::new(
    RESERVED_F32_ZERO,
    RESERVED_F32_ZERO,
    RESERVED_F32_ZERO,
    RESERVED_F32_ZERO,
  )
  let finite_dist = match self.attenuation_distance {
    Some(d) => canonicalize_f32(d)
    None => RESERVED_F32_ZERO
  }
  {
    row0_base_color: self.base_color_factor,
    row1_emissive_and_strength: Vec4F32::new(
      self.emissive_factor.x,
      self.emissive_factor.y,
      self.emissive_factor.z,
      self.emissive_strength,
    ),
    row2_pbr_factors: Vec4F32::new(
      self.metallic_factor,
      self.roughness_factor,
      self.normal_scale,
      self.occlusion_strength,
    ),
    row3_alpha_ior_trans_thick: Vec4F32::new(
      self.alpha_cutoff,
      self.ior,
      self.transmission_factor,
      self.thickness_factor,
    ),
    row4_attenuation: Vec4F32::new(
      self.attenuation_color.x,
      self.attenuation_color.y,
      self.attenuation_color.z,
      finite_dist,
    ),
    row5_coat_and_specular: Vec4F32::new(
      self.clearcoat_factor,
      self.clearcoat_roughness,
      self.clearcoat_normal_scale,
      self.specular_factor,
    ),
    row6_specular_color_sheen_rough: Vec4F32::new(
      self.specular_color_factor.x,
      self.specular_color_factor.y,
      self.specular_color_factor.z,
      self.sheen_roughness_factor,
    ),
    row7_sheen_color_and_reserved: Vec4F32::new(
      self.sheen_color_factor.x,
      self.sheen_color_factor.y,
      self.sheen_color_factor.z,
      RESERVED_F32_ZERO,
    ),
    row8_feature_flags: self.feature_flags_u32(),
    row8_alpha_mode: self.alpha_mode.as_u32(),
    row8_presence_flags: self.presence_flags,
    row8_uv_table_base: self.uv_table_base,
    slots: self.slot_indices,
    row13_reserved: zero_vec4,
    row14_reserved: zero_vec4,
    row15_reserved: zero_vec4,
  }
}
