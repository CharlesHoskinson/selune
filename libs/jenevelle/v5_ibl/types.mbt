///|
/// Core frozen Wave 1 (`N04-A`) domain types, half-float clamp/conversion,
/// generation identity, preflight resource accounting, analytic hemisphere
/// fallback, and deferred chunk manifest verification for Jenevelle v5 IBL &
/// PMREM environments (`SWB5-041`..`SWB5-048`).
///
/// Pure MoonBit 1.0 RC1 with identical semantics across `js`, `native`, and `wasm-gc`.

///|
/// Maximum finite IEEE-754 binary16 (half-float) value (`DataUtils.js:147-156`).
pub const V5_HALF_FLOAT_MAX : Double = 65504.0

///|
/// Minimum finite IEEE-754 binary16 (half-float) value (`DataUtils.js:147-156`).
pub const V5_HALF_FLOAT_MIN : Double = -65504.0

///|
/// Bit pattern for `+65504.0` in IEEE-754 binary16 (`0x7BFF`).
pub const V5_HALF_FLOAT_MAX_BITS : UInt = 0x7BFFU

///|
/// Bit pattern for `-65504.0` in IEEE-754 binary16 (`0xFBFF`).
pub const V5_HALF_FLOAT_MIN_BITS : UInt = 0xFBFFU

///|
/// Bit pattern for `+1.0` in IEEE-754 binary16 (`0x3C00`).
pub const V5_HALF_FLOAT_ONE_BITS : UInt = 0x3C00U

///|
/// Bit pattern for `+0.0` in IEEE-754 binary16 (`0x0000`).
pub const V5_HALF_FLOAT_ZERO_BITS : UInt = 0x0000U

///|
/// Pinned Three.js half-float reference (`openspec/changes/jenevelle-v5/design.md:100`).
pub const V5_THREEJS_DATAUTILS_PIN : String = "mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4:src/extras/DataUtils.js:147-156"

///|
/// Pinned Three.js HDRLoader reference (`openspec/changes/jenevelle-v5/proposal.md:37`).
pub const V5_THREEJS_HDRLOADER_PIN : String = "mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4:examples/jsm/loaders/HDRLoader.js"

///|
/// Number of cube faces in canonical right-handed order (`+X, -X, +Y, -Y, +Z, -Z`).
pub const V5_IBL_CUBE_FACES : Int = 6

///|
/// Reserved fragment sampler units for IBL bindings (`design.md:75`).
pub const V5_IBL_UNIT_IRRADIANCE : Int = 11

///|
pub const V5_IBL_UNIT_SPECULAR_PMREM : Int = 12

///|
pub const V5_IBL_UNIT_BRDF_LUT : Int = 13

///|
/// Portable default RGBE admission bounds.
pub const V5_IBL_DEFAULT_MAX_ENCODED_BYTES : Int = 67108864

///|
pub const V5_IBL_DEFAULT_MAX_HEADER_BYTES : Int = 65536

///|
pub const V5_IBL_DEFAULT_MAX_DIMENSION : Int = 8192

///|
pub const V5_IBL_DEFAULT_MAX_DECODED_LINEAR_BYTES : Int64 = 134217728L

///|
pub const V5_IBL_DEFAULT_MAX_HALF_FLOAT_BYTES : Int64 = 67108864L

///|
/// Canonical 10-value verification/refusal evidence vocabulary.
#derive(Debug, Eq)
pub(all) enum V5EvidenceVerdict {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
/// Exact lowercase string representation for `V5EvidenceVerdict`.
pub fn V5EvidenceVerdict::as_str(self : V5EvidenceVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
/// Typed refusal errors emitted across `SWB5-041`..`SWB5-048`.
#derive(Debug, Eq)
pub(all) enum V5IblError {
  EmptyInput
  EncodedSizeExceeded(actual~ : Int, limit~ : Int)
  MalformedHeader(String)
  UnsupportedFormat(String)
  InvalidAxisOrientation(String)
  InvalidDimensions(width~ : Int, height~ : Int, reason~ : String)
  DecodedBytesBudgetExceeded(required_bytes~ : Int64, limit_bytes~ : Int64)
  ArithmeticOverflow(String)
  TruncatedScanline(scanline~ : Int, expected_bytes~ : Int, actual_bytes~ : Int)
  MalformedScanline(scanline~ : Int, reason~ : String)
  TrailingData(extra_bytes~ : Int)
  NonFiniteComponent(component_index~ : Int, bits~ : UInt)
  InvalidExposure(String)
  InvalidGamma(String)
  InvalidProfile(String)
  InvalidBudget(String)
  MipAllocationBudgetExceeded(required_bytes~ : Int64, budget_bytes~ : Int64)
  UnsupportedCapability(String)
  InvalidGenerationKey(String)
  StaleGeneration(expected~ : Int, actual~ : Int)
  IncompleteBake(String)
  InvalidChunkManifest(String)
  ChunkDigestMismatch(expected~ : String, actual~ : String)
  ChunkSizeMismatch(expected~ : Int, actual~ : Int)
  UnexpectedEagerChunkRequest(chunk_id~ : String, phase~ : String)
  ClampAuditMismatch(String)
}

///|
pub impl Show for V5IblError with output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// All 8 legal Radiance RGBE resolution axis orientations (`SWB5-041`).
#derive(Debug, Eq)
pub(all) enum RgbeOrientation {
  MinusYPlusX
  MinusYMinusX
  PlusYPlusX
  PlusYMinusX
  PlusXMinusY
  PlusXPlusY
  MinusXMinusY
  MinusXPlusY
}

///|
/// Canonical Radiance resolution axis pair string for `RgbeOrientation`.
pub fn RgbeOrientation::as_str(self : RgbeOrientation) -> String {
  match self {
    MinusYPlusX => "-Y +X"
    MinusYMinusX => "-Y -X"
    PlusYPlusX => "+Y +X"
    PlusYMinusX => "+Y -X"
    PlusXMinusY => "+X -Y"
    PlusXPlusY => "+X +Y"
    MinusXMinusY => "-X -Y"
    MinusXPlusY => "-X +Y"
  }
}

///|
/// Returns true if the scanlines run along vertical columns (`+X`/`-X` major).
pub fn RgbeOrientation::is_column_major(self : RgbeOrientation) -> Bool {
  match self {
    PlusXMinusY | PlusXPlusY | MinusXMinusY | MinusXPlusY => true
    MinusYPlusX | MinusYMinusX | PlusYPlusX | PlusYMinusX => false
  }
}

///|
/// Parses a Radiance major/minor axis token pair into a legal `RgbeOrientation`.
pub fn parse_rgbe_orientation(
  major : String,
  minor : String,
) -> Result[RgbeOrientation, V5IblError] {
  match (major, minor) {
    ("-Y", "+X") => Ok(MinusYPlusX)
    ("-Y", "-X") => Ok(MinusYMinusX)
    ("+Y", "+X") => Ok(PlusYPlusX)
    ("+Y", "-X") => Ok(PlusYMinusX)
    ("+X", "-Y") => Ok(PlusXMinusY)
    ("+X", "+Y") => Ok(PlusXPlusY)
    ("-X", "-Y") => Ok(MinusXMinusY)
    ("-X", "+Y") => Ok(MinusXPlusY)
    _ =>
      Err(
        V5IblError::InvalidAxisOrientation(
          "illegal Radiance axis pair '\{major} \{minor}'",
        ),
      )
  }
}

///|
/// Radiance RGBE scanline encoding form observed during decode.
#derive(Debug, Eq)
pub(all) enum RgbeEncodingForm {
  UncompressedFlat
  RunLengthEncoded
}

///|
pub fn RgbeEncodingForm::as_str(self : RgbeEncodingForm) -> String {
  match self {
    UncompressedFlat => "uncompressed_flat"
    RunLengthEncoded => "rle"
  }
}

///|
/// Supported v5 render backends participating in `EnvironmentGenerationKey`.
#derive(Debug, Eq)
pub(all) enum IblBackend {
  WebGpu
  WebGl2
}

///|
pub fn IblBackend::as_str(self : IblBackend) -> String {
  match self {
    WebGpu => "webgpu"
    WebGl2 => "webgl2"
  }
}

///|
/// Fixed canonical right-handed cube face order (`design.md:129-132`).
#derive(Debug, Eq)
pub(all) enum CubeFace {
  PosX
  NegX
  PosY
  NegY
  PosZ
  NegZ
}

///|
pub fn CubeFace::as_str(self : CubeFace) -> String {
  match self {
    PosX => "+X"
    NegX => "-X"
    PosY => "+Y"
    NegY => "-Y"
    PosZ => "+Z"
    NegZ => "-Z"
  }
}

///|
/// Returns the fixed 6-face storage order `+X, -X, +Y, -Y, +Z, -Z`.
pub fn canonical_cube_face_order() -> Array[CubeFace] {
  [PosX, NegX, PosY, NegY, PosZ, NegZ]
}

///|
/// Canonical right-handed unnormalized face direction for `s` right, `t` down
/// in `[-1, 1]` (`design.md:132`).
pub fn CubeFace::direction_for_st(
  self : CubeFace,
  s : Double,
  t : Double,
) -> (Double, Double, Double) {
  match self {
    PosX => (1.0, -t, -s)
    NegX => (-1.0, -t, s)
    PosY => (s, 1.0, t)
    NegY => (s, -1.0, -t)
    PosZ => (s, -t, 1.0)
    NegZ => (-s, -t, -1.0)
  }
}

///|
/// Cube/PMREM sampling mode selected from observed format filterability (`design.md:102`).
#derive(Debug, Eq)
pub(all) enum CubeSamplingMode {
  HardwareLinearFilter
  ManualBilinearFilter
}

///|
pub fn CubeSamplingMode::as_str(self : CubeSamplingMode) -> String {
  match self {
    HardwareLinearFilter => "hardware_linear_filter"
    ManualBilinearFilter => "manual_bilinear_filter"
  }
}

///|
/// Active environment mode (`SWB5-046`: never blank; always verified HDR or deterministic analytic fallback).
#derive(Debug, Eq)
pub(all) enum EnvironmentMode {
  BakedHdr
  AnalyticHemisphereFallback
}

///|
pub fn EnvironmentMode::as_str(self : EnvironmentMode) -> String {
  match self {
    BakedHdr => "baked_hdr"
    AnalyticHemisphereFallback => "analytic_hemisphere_fallback"
  }
}

///|
/// Startup/loading phase for deferred HDR chunk request ordering audits (`SWB5-048`).
#derive(Debug, Eq)
pub(all) enum ChunkRequestPhase {
  InitialSsrResponse
  InitialShellHydration
  DeferredEnvironmentRequest
}

///|
pub fn ChunkRequestPhase::as_str(self : ChunkRequestPhase) -> String {
  match self {
    InitialSsrResponse => "initial_ssr_response"
    InitialShellHydration => "initial_shell_hydration"
    DeferredEnvironmentRequest => "deferred_environment_request"
  }
}

///|
/// Strict lowercase 64-hex SHA-256 validator.
pub fn is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let ch = s[i]
    let is_digit = ch >= '0' && ch <= '9'
    let is_lower_hex = ch >= 'a' && ch <= 'f'
    if !is_digit && !is_lower_hex {
      return false
    }
  }
  true
}

///|
/// Constant-scan string equality for digest verification.
pub fn constant_scan_hex_equal(a : String, b : String) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      diff = diff | 1
    }
  }
  diff == 0
}

///|
/// Computes canonical lowercase 64-hex SHA-256 of raw bytes via pure MoonBit `@idb.sha256_bytes`.
pub fn compute_sha256_bytes(payload : Bytes) -> String {
  @idb.sha256_bytes(payload)
}

///|
/// Computes canonical lowercase 64-hex SHA-256 of UTF-8 encoded text.
pub fn compute_sha256_utf8(text : String) -> String {
  @idb.sha256_bytes(@utf8.encode(text))
}

///|
/// Formats a `UInt64` as 16 lowercase hexadecimal digits.
fn uint64_to_hex16(v : UInt64) -> String {
  let digits = "0123456789abcdef"
  let buf = StringBuilder()
  for shift = 60; shift >= 0; shift = shift - 4 {
    let nib = ((v >> shift) & 0xFUL).to_int()
    buf.write_char(digits[nib].unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Canonical IEEE-754 bit encoding for a finite `Double`, normalizing `-0.0` to `+0.0`.
pub fn canonical_finite_double_bits(v : Double) -> UInt64 {
  if v == 0.0 {
    0UL
  } else {
    v.reinterpret_as_uint64()
  }
}

///|
/// Checked positive `Int64` multiplication preventing overflow.
fn checked_mul_i64(a : Int64, b : Int64, ctx : String) -> Result[Int64, V5IblError] {
  if a < 0L || b < 0L {
    return Err(V5IblError::ArithmeticOverflow("\{ctx}: negative operand"))
  }
  if a == 0L || b == 0L {
    return Ok(0L)
  }
  let max_i64 : Int64 = 9223372036854775807L
  if a > max_i64 / b {
    return Err(V5IblError::ArithmeticOverflow("\{ctx}: Int64 multiplication overflow"))
  }
  Ok(a * b)
}

///|
/// Checked nonnegative `Int64` addition preventing overflow.
fn checked_add_i64(a : Int64, b : Int64, ctx : String) -> Result[Int64, V5IblError] {
  if a < 0L || b < 0L {
    return Err(V5IblError::ArithmeticOverflow("\{ctx}: negative operand"))
  }
  let max_i64 : Int64 = 9223372036854775807L
  if a > max_i64 - b {
    return Err(V5IblError::ArithmeticOverflow("\{ctx}: Int64 addition overflow"))
  }
  Ok(a + b)
}

///|
/// Bounds applied BEFORE allocation when decoding Radiance RGBE inputs (`design.md:100`).
#derive(Debug, Eq)
pub(all) struct RgbeDecodeLimits {
  max_encoded_bytes : Int
  max_header_bytes : Int
  max_dimension : Int
  max_decoded_linear_bytes : Int64
  max_half_float_bytes : Int64
}

///|
pub fn RgbeDecodeLimits::default() -> RgbeDecodeLimits {
  {
    max_encoded_bytes: V5_IBL_DEFAULT_MAX_ENCODED_BYTES,
    max_header_bytes: V5_IBL_DEFAULT_MAX_HEADER_BYTES,
    max_dimension: V5_IBL_DEFAULT_MAX_DIMENSION,
    max_decoded_linear_bytes: V5_IBL_DEFAULT_MAX_DECODED_LINEAR_BYTES,
    max_half_float_bytes: V5_IBL_DEFAULT_MAX_HALF_FLOAT_BYTES,
  }
}

///|
pub fn RgbeDecodeLimits::validate(
  self : RgbeDecodeLimits,
) -> Result[Unit, V5IblError] {
  if self.max_encoded_bytes <= 0 ||
    self.max_header_bytes <= 0 ||
    self.max_dimension <= 0 ||
    self.max_decoded_linear_bytes <= 0L ||
    self.max_half_float_bytes <= 0L {
    return Err(
      V5IblError::InvalidBudget("RGBE decode limits must all be strictly positive"),
    )
  }
  Ok(())
}

///|
/// Exact counted clamp statistics for half-float upload encoding (`SWB5-041`).
/// Matches `three.js/src/extras/DataUtils.js:147-156` inclusive clamp `[-65504, 65504]`.
#derive(Debug, Eq)
pub(all) struct HalfFloatClampStats {
  total_components : Int
  clamped_count : Int
  clamped_high_count : Int
  clamped_low_count : Int
  first_clamped_index : Int?
  clamp_min : Double
  clamp_max : Double
  min_input : Double
  max_input : Double
  max_abs_input : Double
}

///|
pub fn HalfFloatClampStats::reference_pin() -> String {
  V5_THREEJS_DATAUTILS_PIN
}

///|
/// Encoded half-float RGBA upload payload paired with exact clamp counts and SHA-256 digest.
#derive(Debug, Eq)
pub(all) struct HalfFloatUpload {
  half_rgba : Array[UInt]
  upload_bytes : Bytes
  upload_sha256 : String
  clamp_stats : HalfFloatClampStats
}

///|
/// Converts a single finite FP32 component to IEEE-754 binary16 bit pattern
/// matching `three.js/src/extras/DataUtils.js:147-163` (`toHalfFloat`) bit-for-bit,
/// clamping finite values to `[-65504, 65504]` and returning `(fp16_bits, clamp_dir)`
/// where `clamp_dir` is `-1` (clamped low), `0` (unchanged), or `1` (clamped high).
/// Refuses `NaN` and `+/-Infinity` with `V5IblError::NonFiniteComponent`.
pub fn to_half_float_checked(
  val : Float,
  component_index? : Int = 0,
) -> Result[(UInt, Int), V5IblError] {
  if val.is_nan() || val.is_inf() {
    return Err(
      V5IblError::NonFiniteComponent(
        component_index~,
        bits=val.reinterpret_as_uint(),
      ),
    )
  }
  let d = val.to_double()
  let (clamped_f, clamp_dir) = if d > V5_HALF_FLOAT_MAX {
    (Float::from_double(V5_HALF_FLOAT_MAX), 1)
  } else if d < V5_HALF_FLOAT_MIN {
    (Float::from_double(V5_HALF_FLOAT_MIN), -1)
  } else {
    (val, 0)
  }
  let bits = fp32_bits_to_half_bits_datautils(clamped_f.reinterpret_as_uint())
  Ok((bits, clamp_dir))
}

///|
/// Exact pure integer implementation of Three.js `DataUtils.js` `_generateTables`
/// + `toHalfFloat` bit conversion (lines 19-70, 158-161).
pub fn fp32_bits_to_half_bits_datautils(f : UInt) -> UInt {
  let e_idx = (f >> 23) & 0x1FFU
  let sign16 = if (e_idx & 0x100U) != 0U { 0x8000U } else { 0U }
  let exp_biased = (e_idx & 0xFFU).reinterpret_as_int()
  let exp = exp_biased - 127
  let mant = f & 0x007FFFFFU
  if exp < -27 {
    sign16 + (mant >> 24)
  } else if exp < -14 {
    let base = (0x0400U >> (-exp - 14)) | sign16
    let shift = -exp - 1
    base + (mant >> shift)
  } else if exp <= 15 {
    let base = (((exp + 15).reinterpret_as_uint()) << 10) | sign16
    base + (mant >> 13)
  } else if exp < 128 {
    let base = 0x7C00U | sign16
    base + (mant >> 24)
  } else {
    let base = 0x7C00U | sign16
    base + (mant >> 13)
  }
}

///|
/// Exact pure integer implementation of Three.js `DataUtils.js:172-178` (`fromHalfFloat`).
pub fn from_half_float_bits(bits : UInt) -> Float {
  let h = bits & 0xFFFFU
  let sign = (h & 0x8000U) << 16
  let exp = (h >> 10) & 0x1FU
  let mant = h & 0x03FFU
  if exp == 0U {
    if mant == 0U {
      Float::reinterpret_from_uint(sign)
    } else {
      let mut m = mant << 13
      let mut e : UInt = 0U
      while (m & 0x00800000U) == 0U {
        m = m << 1
        e = e - 0x00800000U
      }
      m = m & 0x007FFFFFU
      e = e + 0x38800000U
      Float::reinterpret_from_uint(sign | e | m)
    }
  } else if exp == 31U {
    Float::reinterpret_from_uint(sign | 0x7F800000U | (mant << 13))
  } else {
    Float::reinterpret_from_uint(sign | ((exp + 112U) << 23) | (mant << 13))
  }
}

///|
/// Encodes scene-linear FP32 RGBA components into half-float (`RGBA16F` little-endian
/// `Uint16` upload bytes) with exact inclusive `[-65504, 65504]` clamping and exact
/// clamp counts (`SWB5-041`). Refuses any `NaN` or `+/-Infinity` component.
pub fn encode_linear_rgba_to_half_float(
  linear_rgba : Array[Float],
) -> Result[HalfFloatUpload, V5IblError] {
  let n = linear_rgba.length()
  if n == 0 || n % 4 != 0 {
    return Err(
      V5IblError::InvalidDimensions(
        width=n,
        height=0,
        reason="linear RGBA component count must be positive and divisible by 4",
      ),
    )
  }
  let half_rgba : Array[UInt] = Array::make(n, 0U)
  let raw_bytes = FixedArray::make(n * 2, b'\x00')
  let mut clamped_high = 0
  let mut clamped_low = 0
  let mut first_clamped : Int? = None
  let mut min_in = 0.0
  let mut max_in = 0.0
  let mut max_abs = 0.0
  for i = 0; i < n; i = i + 1 {
    let f = linear_rgba[i]
    let (h_bits, dir) = match to_half_float_checked(f, component_index=i) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    let d = f.to_double()
    let abs_d = if d < 0.0 { -d } else { d }
    if i == 0 {
      min_in = d
      max_in = d
      max_abs = abs_d
    } else {
      if d < min_in {
        min_in = d
      }
      if d > max_in {
        max_in = d
      }
      if abs_d > max_abs {
        max_abs = abs_d
      }
    }
    if dir > 0 {
      clamped_high = clamped_high + 1
      match first_clamped {
        None => first_clamped = Some(i)
        Some(_) => ()
      }
    } else if dir < 0 {
      clamped_low = clamped_low + 1
      match first_clamped {
        None => first_clamped = Some(i)
        Some(_) => ()
      }
    }
    half_rgba[i] = h_bits
    raw_bytes[i * 2] = (h_bits & 0xFFU).to_byte()
    raw_bytes[i * 2 + 1] = ((h_bits >> 8) & 0xFFU).to_byte()
  }
  let upload_bytes = Bytes::from_array(raw_bytes)
  let upload_sha256 = compute_sha256_bytes(upload_bytes)
  let stats : HalfFloatClampStats = {
    total_components: n,
    clamped_count: clamped_high + clamped_low,
    clamped_high_count: clamped_high,
    clamped_low_count: clamped_low,
    first_clamped_index: first_clamped,
    clamp_min: V5_HALF_FLOAT_MIN,
    clamp_max: V5_HALF_FLOAT_MAX,
    min_input: min_in,
    max_input: max_in,
    max_abs_input: max_abs,
  }
  Ok({ half_rgba, upload_bytes, upload_sha256, clamp_stats: stats })
}

///|
/// Audits a candidate `HalfFloatUpload` against the pinned `DataUtils.js:147-156`
/// reference behavior for `linear_rgba`. Detects omitted clamping, non-finite FP16
/// bit patterns (`0x7C00`/`0xFC00`/NaN), bit mismatches, digest mismatches, and
/// misreported clamp counts (`SWB5-041` negative controls).
pub fn audit_half_float_upload(
  linear_rgba : Array[Float],
  candidate : HalfFloatUpload,
) -> Result[Unit, V5IblError] {
  let expected = match encode_linear_rgba_to_half_float(linear_rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  if candidate.half_rgba.length() != expected.half_rgba.length() {
    return Err(
      V5IblError::ClampAuditMismatch(
        "half_rgba length mismatch: expected \{expected.half_rgba.length()}, actual \{candidate.half_rgba.length()}",
      ),
    )
  }
  for i = 0; i < expected.half_rgba.length(); i = i + 1 {
    if candidate.half_rgba[i] != expected.half_rgba[i] {
      return Err(
        V5IblError::ClampAuditMismatch(
          "component \{i} FP16 bit mismatch: expected \{expected.half_rgba[i]}, actual \{candidate.half_rgba[i]}",
        ),
      )
    }
  }
  if candidate.clamp_stats.clamped_count != expected.clamp_stats.clamped_count ||
    candidate.clamp_stats.clamped_high_count !=
    expected.clamp_stats.clamped_high_count ||
    candidate.clamp_stats.clamped_low_count !=
    expected.clamp_stats.clamped_low_count ||
    candidate.clamp_stats.first_clamped_index !=
    expected.clamp_stats.first_clamped_index {
    return Err(
      V5IblError::ClampAuditMismatch(
        "clamp_stats mismatch: expected count=\{expected.clamp_stats.clamped_count}, actual count=\{candidate.clamp_stats.clamped_count}",
      ),
    )
  }
  if candidate.upload_bytes != expected.upload_bytes ||
    !constant_scan_hex_equal(candidate.upload_sha256, expected.upload_sha256) {
    return Err(
      V5IblError::ClampAuditMismatch(
        "upload bytes or SHA-256 digest mismatch against reference",
      ),
    )
  }
  Ok(())
}

///|
/// Frozen Wave 1 `EnvironmentSource` preserving Radiance RGBE header identity,
/// orientation, exposure, dimensions, byte counts, linear/half digests, and
/// counted clamp statistics (`design.md:100`, `SWB5-041`).
#derive(Debug, Eq)
pub(all) struct EnvironmentSource {
  source_id : String
  hdr_sha256 : String
  encoded_byte_length : Int
  program_type : String
  format : String
  encoding_form : RgbeEncodingForm
  orientation : RgbeOrientation
  exposure : Double
  gamma : Double
  width : Int
  height : Int
  linear_byte_length : Int64
  half_float_byte_length : Int64
  clamp_stats : HalfFloatClampStats
  linear_sha256 : String
  half_float_sha256 : String
}

///|
/// Validates structural and identity invariants of an `EnvironmentSource`.
pub fn EnvironmentSource::validate(
  self : EnvironmentSource,
) -> Result[Unit, V5IblError] {
  if self.source_id.is_empty() {
    return Err(V5IblError::MalformedHeader("source_id must not be empty"))
  }
  if !is_valid_sha256_hex(self.hdr_sha256) ||
    !is_valid_sha256_hex(self.linear_sha256) ||
    !is_valid_sha256_hex(self.half_float_sha256) {
    return Err(
      V5IblError::MalformedHeader("source digests must be 64 lowercase hex"),
    )
  }
  if self.encoded_byte_length <= 0 {
    return Err(V5IblError::EmptyInput)
  }
  if self.format != "32-bit_rle_rgbe" {
    return Err(V5IblError::UnsupportedFormat(self.format))
  }
  if self.exposure.is_nan() || self.exposure.is_inf() || self.exposure <= 0.0 {
    return Err(V5IblError::InvalidExposure("exposure must be finite and > 0"))
  }
  if self.gamma.is_nan() || self.gamma.is_inf() || self.gamma <= 0.0 {
    return Err(V5IblError::InvalidGamma("gamma must be finite and > 0"))
  }
  if self.width <= 0 || self.height <= 0 {
    return Err(
      V5IblError::InvalidDimensions(
        width=self.width,
        height=self.height,
        reason="dimensions must be positive",
      ),
    )
  }
  let pixels = match
    checked_mul_i64(
      self.width.to_int64(),
      self.height.to_int64(),
      "source pixel count",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let expected_linear = match checked_mul_i64(pixels, 16L, "linear byte len") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let expected_half = match checked_mul_i64(pixels, 8L, "half byte len") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if self.linear_byte_length != expected_linear ||
    self.half_float_byte_length != expected_half {
    return Err(
      V5IblError::InvalidDimensions(
        width=self.width,
        height=self.height,
        reason="declared linear or half byte length disagrees with width*height",
      ),
    )
  }
  Ok(())
}

///|
/// Retained decoded Radiance RGBE image with both scene-linear FP32 pixels
/// and counted clamped half-float upload (`design.md:100`, `SWB5-041`).
#derive(Debug, Eq)
pub(all) struct DecodedRgbeImage {
  source : EnvironmentSource
  linear_rgba : Array[Float]
  upload : HalfFloatUpload
}

///|
/// Frozen Wave 1 `EnvironmentGenerationKey` (`design.md:104`, `SWB5-045`).
/// Covers HDR digest, orientation, exposure, cube resolution, sample-table digest,
/// BRDF LUT digest, backend, and device generation.
#derive(Debug, Eq)
pub(all) struct EnvironmentGenerationKey {
  hdr_sha256 : String
  orientation : RgbeOrientation
  exposure : Double
  exposure_bits : UInt64
  cube_resolution : Int
  sample_table_sha256 : String
  brdf_lut_sha256 : String
  backend : IblBackend
  device_generation : Int
}

///|
fn is_power_of_two_positive(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
/// Constructs and validates an `EnvironmentGenerationKey`.
pub fn EnvironmentGenerationKey::new(
  hdr_sha256~ : String,
  orientation~ : RgbeOrientation,
  exposure~ : Double,
  cube_resolution~ : Int,
  sample_table_sha256~ : String,
  brdf_lut_sha256~ : String,
  backend~ : IblBackend,
  device_generation~ : Int,
) -> Result[EnvironmentGenerationKey, V5IblError] {
  let key : EnvironmentGenerationKey = {
    hdr_sha256,
    orientation,
    exposure,
    exposure_bits: canonical_finite_double_bits(exposure),
    cube_resolution,
    sample_table_sha256,
    brdf_lut_sha256,
    backend,
    device_generation,
  }
  match key.validate() {
    Ok(_) => Ok(key)
    Err(e) => Err(e)
  }
}

///|
/// Validates all identity fields of `EnvironmentGenerationKey`.
pub fn EnvironmentGenerationKey::validate(
  self : EnvironmentGenerationKey,
) -> Result[Unit, V5IblError] {
  if !is_valid_sha256_hex(self.hdr_sha256) {
    return Err(
      V5IblError::InvalidGenerationKey("hdr_sha256 must be 64 lowercase hex"),
    )
  }
  if !is_valid_sha256_hex(self.sample_table_sha256) {
    return Err(
      V5IblError::InvalidGenerationKey(
        "sample_table_sha256 must be 64 lowercase hex",
      ),
    )
  }
  if !is_valid_sha256_hex(self.brdf_lut_sha256) {
    return Err(
      V5IblError::InvalidGenerationKey(
        "brdf_lut_sha256 must be 64 lowercase hex",
      ),
    )
  }
  if self.exposure.is_nan() || self.exposure.is_inf() || self.exposure <= 0.0 {
    return Err(
      V5IblError::InvalidGenerationKey("exposure must be finite and > 0"),
    )
  }
  if self.exposure_bits != canonical_finite_double_bits(self.exposure) {
    return Err(
      V5IblError::InvalidGenerationKey(
        "exposure_bits must match canonical IEEE-754 bits of exposure",
      ),
    )
  }
  if !is_power_of_two_positive(self.cube_resolution) ||
    self.cube_resolution > V5_IBL_DEFAULT_MAX_DIMENSION {
    return Err(
      V5IblError::InvalidGenerationKey(
        "cube_resolution \{self.cube_resolution} must be a positive power of two <= \{V5_IBL_DEFAULT_MAX_DIMENSION}",
      ),
    )
  }
  if self.device_generation <= 0 {
    return Err(
      V5IblError::InvalidGenerationKey(
        "device_generation \{self.device_generation} must be positive",
      ),
    )
  }
  Ok(())
}

///|
/// Computes the deterministic SHA-256 identity digest across ALL 8 fields of
/// `EnvironmentGenerationKey`. Mutating any single field changes this digest.
pub fn EnvironmentGenerationKey::canonical_digest(
  self : EnvironmentGenerationKey,
) -> String {
  let canonical = "v5_ibl_env_key/1|" +
    "hdr=" + self.hdr_sha256 + "|" +
    "orient=" + self.orientation.as_str() + "|" +
    "exp_bits=" + uint64_to_hex16(self.exposure_bits) + "|" +
    "cube_res=" + self.cube_resolution.to_string() + "|" +
    "sample_tbl=" + self.sample_table_sha256 + "|" +
    "brdf_lut=" + self.brdf_lut_sha256 + "|" +
    "backend=" + self.backend.as_str() + "|" +
    "dev_gen=" + self.device_generation.to_string()
  compute_sha256_utf8(canonical)
}

///|
/// Checks whether this generation key matches `active_device_generation` (`SWB5-045`).
/// Delegates directly to the dual-prelude proved kernel `@v5_proofs.generation_equal` (`WD-SF-008`).
pub fn EnvironmentGenerationKey::matches_device_generation(
  self : EnvironmentGenerationKey,
  active_device_generation : Int,
) -> Bool {
  @v5_proofs.generation_equal(active_device_generation, self.device_generation)
}

///|
/// Deterministic analytic hemisphere fallback profile (`design.md:104`, `SWB5-046`).
/// Selected whenever no verified HDR bake is admitted (absent HDR or refused HDR).
#derive(Debug, Eq)
pub(all) struct AnalyticHemisphereProfile {
  profile_id : String
  sky_color_linear : (Double, Double, Double)
  ground_color_linear : (Double, Double, Double)
  intensity : Double
  up_axis : (Double, Double, Double)
  canonical_sha256 : String
}

///|
fn is_finite_nonneg(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v >= 0.0
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn compute_analytic_profile_digest(
  profile_id : String,
  sky : (Double, Double, Double),
  ground : (Double, Double, Double),
  intensity : Double,
  up : (Double, Double, Double),
) -> String {
  let (sr, sg, sb) = sky
  let (gr, gg, gb) = ground
  let (ux, uy, uz) = up
  let s = "v5_ibl_analytic_hemi/1|" +
    "id=" + profile_id + "|" +
    "sky=" +
    uint64_to_hex16(canonical_finite_double_bits(sr)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(sg)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(sb)) + "|" +
    "ground=" +
    uint64_to_hex16(canonical_finite_double_bits(gr)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(gg)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(gb)) + "|" +
    "intensity=" + uint64_to_hex16(canonical_finite_double_bits(intensity)) + "|" +
    "up=" +
    uint64_to_hex16(canonical_finite_double_bits(ux)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(uy)) + "," +
    uint64_to_hex16(canonical_finite_double_bits(uz))
  compute_sha256_utf8(s)
}

///|
/// Constructs and validates an `AnalyticHemisphereProfile`.
pub fn AnalyticHemisphereProfile::new(
  profile_id~ : String,
  sky_color_linear~ : (Double, Double, Double),
  ground_color_linear~ : (Double, Double, Double),
  intensity~ : Double,
  up_axis? : (Double, Double, Double) = (0.0, 1.0, 0.0),
) -> Result[AnalyticHemisphereProfile, V5IblError] {
  if profile_id.is_empty() {
    return Err(V5IblError::InvalidProfile("profile_id must not be empty"))
  }
  let (sr, sg, sb) = sky_color_linear
  let (gr, gg, gb) = ground_color_linear
  let (ux, uy, uz) = up_axis
  if !is_finite_nonneg(sr) ||
    !is_finite_nonneg(sg) ||
    !is_finite_nonneg(sb) ||
    !is_finite_nonneg(gr) ||
    !is_finite_nonneg(gg) ||
    !is_finite_nonneg(gb) ||
    !is_finite_nonneg(intensity) {
    return Err(
      V5IblError::InvalidProfile(
        "analytic hemisphere colors and intensity must be finite and >= 0",
      ),
    )
  }
  if !is_finite_double(ux) || !is_finite_double(uy) || !is_finite_double(uz) {
    return Err(V5IblError::InvalidProfile("up_axis must be finite"))
  }
  let len_sq = ux * ux + uy * uy + uz * uz
  let len_err = if len_sq > 1.0 { len_sq - 1.0 } else { 1.0 - len_sq }
  if len_err > 1.0e-5 {
    return Err(V5IblError::InvalidProfile("up_axis must be unit length"))
  }
  // Ensure the fallback is visibly non-blank (`SWB5-046` negative control).
  if intensity == 0.0 ||
    (sr + sg + sb + gr + gg + gb) <= 0.0 {
    return Err(
      V5IblError::InvalidProfile(
        "analytic hemisphere fallback must have non-zero radiance (no blank fallback)",
      ),
    )
  }
  let canonical_sha256 = compute_analytic_profile_digest(
    profile_id,
    sky_color_linear,
    ground_color_linear,
    intensity,
    up_axis,
  )
  Ok({
    profile_id,
    sky_color_linear,
    ground_color_linear,
    intensity,
    up_axis,
    canonical_sha256,
  })
}

///|
/// Default deterministic neutral studio analytic hemisphere fallback (`SWB5-046`).
pub fn AnalyticHemisphereProfile::default_profile() -> AnalyticHemisphereProfile {
  let sky = (0.62, 0.72, 0.88)
  let ground = (0.18, 0.16, 0.14)
  let intensity = 1.0
  let up = (0.0, 1.0, 0.0)
  let canonical_sha256 = compute_analytic_profile_digest(
    "jenevelle.v5.analytic-hemisphere.studio-neutral.v1",
    sky,
    ground,
    intensity,
    up,
  )
  {
    profile_id: "jenevelle.v5.analytic-hemisphere.studio-neutral.v1",
    sky_color_linear: sky,
    ground_color_linear: ground,
    intensity,
    up_axis: up,
    canonical_sha256,
  }
}

///|
/// Evaluates hemisphere diffuse contribution for a unit world normal (`design.md:90`).
pub fn AnalyticHemisphereProfile::evaluate_diffuse(
  self : AnalyticHemisphereProfile,
  nx : Double,
  ny : Double,
  nz : Double,
) -> Result[(Double, Double, Double), V5IblError] {
  if !is_finite_double(nx) || !is_finite_double(ny) || !is_finite_double(nz) {
    return Err(V5IblError::InvalidProfile("normal vector must be finite"))
  }
  let (ux, uy, uz) = self.up_axis
  let raw_dot = nx * ux + ny * uy + nz * uz
  let clamped_dot = if raw_dot > 1.0 {
    1.0
  } else if raw_dot < -1.0 {
    -1.0
  } else {
    raw_dot
  }
  let t = 0.5 * clamped_dot + 0.5
  let (sr, sg, sb) = self.sky_color_linear
  let (gr, gg, gb) = self.ground_color_linear
  let r = (gr + (sr - gr) * t) * self.intensity
  let g = (gg + (sg - gg) * t) * self.intensity
  let b = (gb + (sb - gb) * t) * self.intensity
  Ok((r, g, b))
}

///|
/// Observed GPU format/storage capability probe required before preflighting an
/// `EnvironmentPlan` (`design.md:102`).
#derive(Debug, Eq)
pub(all) struct EnvironmentCapabilities {
  color_renderable : Bool
  float_linear_filterable : Bool
  storage_write_supported : Bool
  max_cube_resolution : Int
}

///|
/// Frozen Wave 1 `EnvironmentPlan` capturing preflighted mip allocation,
/// capability choices, canonical face order, and strict byte budget (`SWB5-047`).
#derive(Debug, Eq)
pub(all) struct EnvironmentPlan {
  key : EnvironmentGenerationKey
  scene_ticket : Int
  irradiance_resolution : Int
  specular_base_resolution : Int
  specular_mip_count : Int
  brdf_lut_resolution : Int
  cube_bytes_per_texel : Int
  lut_bytes_per_texel : Int
  sampling_mode : CubeSamplingMode
  color_renderable : Bool
  float_linear_filterable : Bool
  storage_write_supported : Bool
  irradiance_bytes : Int64
  specular_mip_bytes : Array[Int64]
  specular_total_bytes : Int64
  brdf_lut_bytes : Int64
  total_allocation_bytes : Int64
  used_budget_bytes : Int64
  memory_budget_bytes : Int64
  face_order : Array[CubeFace]
  required_staged_faces : Int
  pi_normalization_shared : Bool
}

///|
fn compute_max_mip_levels(resolution : Int) -> Int {
  let mut r = resolution
  let mut levels = 1
  while r > 1 {
    r = r >> 1
    levels = levels + 1
  }
  levels
}

///|
/// Preflights an `EnvironmentPlan` with overflow-safe `Int64` mip pyramid byte
/// accumulation, explicit per-mip accounting (preventing zero-cost omitted levels),
/// capability checks, and strict memory budget admission (`SWB5-047`).
pub fn EnvironmentPlan::preflight(
  key~ : EnvironmentGenerationKey,
  scene_ticket~ : Int,
  capabilities~ : EnvironmentCapabilities,
  irradiance_resolution~ : Int,
  specular_mip_count~ : Int,
  brdf_lut_resolution~ : Int,
  used_budget_bytes~ : Int64,
  memory_budget_bytes~ : Int64,
  cube_bytes_per_texel? : Int = 8,
  lut_bytes_per_texel? : Int = 4,
) -> Result[EnvironmentPlan, V5IblError] {
  match key.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if scene_ticket <= 0 {
    return Err(
      V5IblError::InvalidGenerationKey("scene_ticket must be positive"),
    )
  }
  if !capabilities.color_renderable {
    return Err(
      V5IblError::UnsupportedCapability(
        "IBL target format is not color-renderable",
      ),
    )
  }
  if key.cube_resolution > capabilities.max_cube_resolution ||
    capabilities.max_cube_resolution <= 0 {
    return Err(
      V5IblError::UnsupportedCapability(
        "cube_resolution \{key.cube_resolution} exceeds observed max_cube_resolution \{capabilities.max_cube_resolution}",
      ),
    )
  }
  if !is_power_of_two_positive(irradiance_resolution) ||
    !is_power_of_two_positive(brdf_lut_resolution) {
    return Err(
      V5IblError::InvalidDimensions(
        width=irradiance_resolution,
        height=brdf_lut_resolution,
        reason="irradiance_resolution and brdf_lut_resolution must be positive powers of two",
      ),
    )
  }
  let max_mips = compute_max_mip_levels(key.cube_resolution)
  if specular_mip_count <= 0 || specular_mip_count > max_mips {
    return Err(
      V5IblError::InvalidBudget(
        "specular_mip_count \{specular_mip_count} out of valid range 1..\{max_mips}",
      ),
    )
  }
  if cube_bytes_per_texel <= 0 || lut_bytes_per_texel <= 0 {
    return Err(
      V5IblError::InvalidBudget("bytes_per_texel values must be positive"),
    )
  }
  let max_i32_i64 : Int64 = 2147483647L
  let min_i32_i64 : Int64 = -2147483648L
  if used_budget_bytes > max_i32_i64 ||
    used_budget_bytes < min_i32_i64 ||
    memory_budget_bytes > max_i32_i64 ||
    memory_budget_bytes < min_i32_i64 {
    return Err(
      V5IblError::ArithmeticOverflow(
        "budget parameters exceed 32-bit signed kernel domain",
      ),
    )
  }
  let faces_i64 = V5_IBL_CUBE_FACES.to_int64()
  let cube_bpt_i64 = cube_bytes_per_texel.to_int64()
  let lut_bpt_i64 = lut_bytes_per_texel.to_int64()

  // Irradiance cube: 6 * irr_res * irr_res * cube_bpt
  let irr_side = irradiance_resolution.to_int64()
  let irr_face_texels = match checked_mul_i64(irr_side, irr_side, "irradiance face texels") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let irr_all_texels = match checked_mul_i64(irr_face_texels, faces_i64, "irradiance cube texels") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let irradiance_bytes = match checked_mul_i64(irr_all_texels, cube_bpt_i64, "irradiance bytes") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // Specular PMREM mip chain: sum_{m=0..specular_mip_count-1} 6 * max(1, res >> m)^2 * cube_bpt
  let specular_mip_bytes : Array[Int64] = Array::make(specular_mip_count, 0L)
  let mut specular_total_bytes = 0L
  for m = 0; m < specular_mip_count; m = m + 1 {
    let raw_side = key.cube_resolution >> m
    let side = if raw_side > 0 { raw_side.to_int64() } else { 1L }
    let face_texels = match checked_mul_i64(side, side, "specular mip face texels") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let cube_texels = match checked_mul_i64(face_texels, faces_i64, "specular mip cube texels") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let level_bytes = match checked_mul_i64(cube_texels, cube_bpt_i64, "specular mip bytes") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    specular_mip_bytes[m] = level_bytes
    specular_total_bytes = match
      checked_add_i64(specular_total_bytes, level_bytes, "specular total bytes") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }

  // BRDF split-sum LUT: lut_res * lut_res * lut_bpt
  let lut_side = brdf_lut_resolution.to_int64()
  let lut_texels = match checked_mul_i64(lut_side, lut_side, "brdf lut texels") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let brdf_lut_bytes = match checked_mul_i64(lut_texels, lut_bpt_i64, "brdf lut bytes") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let env_cubes_bytes = match
    checked_add_i64(irradiance_bytes, specular_total_bytes, "irradiance + specular") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let total_allocation_bytes = match
    checked_add_i64(env_cubes_bytes, brdf_lut_bytes, "total environment allocation") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if total_allocation_bytes > max_i32_i64 {
    return Err(
      V5IblError::ArithmeticOverflow(
        "total_allocation_bytes exceeds 32-bit signed kernel domain",
      ),
    )
  }
  // Sole byte-budget admission gate: delegates directly to dual-prelude proved
  // kernel `@v5_proofs.fits_byte_budget` (`SWB5-047`, `WD-SF-008`).
  if !@v5_proofs.fits_byte_budget(
      used_budget_bytes.to_int(),
      total_allocation_bytes.to_int(),
      memory_budget_bytes.to_int(),
    ) {
    let required_bytes = match
      checked_add_i64(used_budget_bytes, total_allocation_bytes, "reported required") {
      Ok(v) => v
      Err(_) => max_i32_i64
    }
    return Err(
      V5IblError::MipAllocationBudgetExceeded(
        required_bytes~,
        budget_bytes=memory_budget_bytes,
      ),
    )
  }

  let sampling_mode = if capabilities.float_linear_filterable {
    CubeSamplingMode::HardwareLinearFilter
  } else {
    CubeSamplingMode::ManualBilinearFilter
  }
  Ok({
    key,
    scene_ticket,
    irradiance_resolution,
    specular_base_resolution: key.cube_resolution,
    specular_mip_count,
    brdf_lut_resolution,
    cube_bytes_per_texel,
    lut_bytes_per_texel,
    sampling_mode,
    color_renderable: capabilities.color_renderable,
    float_linear_filterable: capabilities.float_linear_filterable,
    storage_write_supported: capabilities.storage_write_supported,
    irradiance_bytes,
    specular_mip_bytes,
    specular_total_bytes,
    brdf_lut_bytes,
    total_allocation_bytes,
    used_budget_bytes,
    memory_budget_bytes,
    face_order: canonical_cube_face_order(),
    required_staged_faces: V5_IBL_CUBE_FACES,
    pi_normalization_shared: true,
  })
}

///|
/// Staged environment bake readiness record checked before atomic publication
/// (`design.md:104`, `SWB5-045`).
#derive(Debug, Eq)
pub(all) struct StagedEnvironmentRecord {
  plan : EnvironmentPlan
  staged_faces : Int
  staged_specular_mips : Int
  irradiance_staged : Bool
  brdf_lut_staged : Bool
}

///|
pub fn StagedEnvironmentRecord::is_complete(
  self : StagedEnvironmentRecord,
) -> Bool {
  self.staged_faces == self.plan.required_staged_faces &&
  self.staged_specular_mips == self.plan.specular_mip_count &&
  self.irradiance_staged &&
  self.brdf_lut_staged
}

///|
/// Active environment binding with atomic swap and preserved fallback/active bake
/// (`design.md:104`, `SWB5-045`, `SWB5-046`).
#derive(Debug, Eq)
pub(all) struct ActiveEnvironmentBinding {
  mode : EnvironmentMode
  active_key : EnvironmentGenerationKey?
  active_ticket : Int?
  fallback : AnalyticHemisphereProfile
  last_refusal_digest : String?
  last_refusal_reason : String?
}

///|
pub fn ActiveEnvironmentBinding::initial(
  fallback? : AnalyticHemisphereProfile = AnalyticHemisphereProfile::default_profile(),
) -> ActiveEnvironmentBinding {
  {
    mode: AnalyticHemisphereFallback,
    active_key: None,
    active_ticket: None,
    fallback,
    last_refusal_digest: None,
    last_refusal_reason: None,
  }
}

///|
/// Atomically publishes a staged bake ONLY if all faces/mips/irradiance/LUT are
/// staged AND the bake's `device_generation` and `scene_ticket` match the current
/// active generation and ticket. On refusal, preserves the existing active binding.
pub fn ActiveEnvironmentBinding::publish_staged(
  self : ActiveEnvironmentBinding,
  staged : StagedEnvironmentRecord,
  active_device_generation~ : Int,
  current_scene_ticket~ : Int,
) -> Result[ActiveEnvironmentBinding, V5IblError] {
  if !staged.is_complete() {
    return Err(
      V5IblError::IncompleteBake(
        "cannot publish incomplete bake (faces=\{staged.staged_faces}/\{staged.plan.required_staged_faces}, mips=\{staged.staged_specular_mips}/\{staged.plan.specular_mip_count})",
      ),
    )
  }
  if !@v5_proofs.generation_equal(
      active_device_generation,
      staged.plan.key.device_generation,
    ) {
    return Err(
      V5IblError::StaleGeneration(
        expected=active_device_generation,
        actual=staged.plan.key.device_generation,
      ),
    )
  }
  if staged.plan.scene_ticket != current_scene_ticket {
    return Err(
      V5IblError::StaleGeneration(
        expected=current_scene_ticket,
        actual=staged.plan.scene_ticket,
      ),
    )
  }
  Ok({
    mode: BakedHdr,
    active_key: Some(staged.plan.key),
    active_ticket: Some(staged.plan.scene_ticket),
    fallback: self.fallback,
    last_refusal_digest: None,
    last_refusal_reason: None,
  })
}

///|
/// Records a refusal diagnostic (input digest + reason) while preserving the
/// existing verified active bake or deterministic analytic fallback (`design.md:104`).
pub fn ActiveEnvironmentBinding::with_refusal(
  self : ActiveEnvironmentBinding,
  input_digest : String,
  reason : String,
) -> ActiveEnvironmentBinding {
  {
    mode: self.mode,
    active_key: self.active_key,
    active_ticket: self.active_ticket,
    fallback: self.fallback,
    last_refusal_digest: Some(input_digest),
    last_refusal_reason: Some(reason),
  }
}

///|
/// Deferred HDR environment chunk identity manifest (`SWB5-048`).
#derive(Debug, Eq)
pub(all) struct EnvironmentChunkManifest {
  chunk_id : String
  filename : String
  expected_sha256 : String
  expected_byte_length : Int
  deferred_only : Bool
  required_after_phase : ChunkRequestPhase
  orientation : RgbeOrientation
  exposure : Double
}

///|
/// Recorded network/loader event for deferred chunk ordering checks (`SWB5-048`).
#derive(Debug, Eq)
pub(all) struct ChunkRequestEvent {
  chunk_id : String
  filename : String
  phase : ChunkRequestPhase
  seq : Int
}

///|
/// Verified deferred HDR environment chunk admitted ONLY after SHA-256 and byte
/// length verification (`SWB5-048`).
#derive(Debug, Eq)
pub(all) struct VerifiedEnvironmentChunk {
  manifest : EnvironmentChunkManifest
  verified_sha256 : String
  payload : Bytes
}

///|
/// Validates a deferred `EnvironmentChunkManifest` before accepting any bytes.
pub fn validate_chunk_manifest(
  manifest : EnvironmentChunkManifest,
) -> Result[Unit, V5IblError] {
  if manifest.chunk_id.is_empty() {
    return Err(V5IblError::InvalidChunkManifest("chunk_id must not be empty"))
  }
  if manifest.filename.is_empty() {
    return Err(V5IblError::InvalidChunkManifest("filename must not be empty"))
  }
  if !is_valid_sha256_hex(manifest.expected_sha256) {
    return Err(
      V5IblError::InvalidChunkManifest(
        "expected_sha256 must be 64 lowercase hex characters",
      ),
    )
  }
  if manifest.expected_byte_length <= 0 {
    return Err(
      V5IblError::InvalidChunkManifest(
        "expected_byte_length must be strictly positive",
      ),
    )
  }
  if !manifest.deferred_only {
    return Err(
      V5IblError::InvalidChunkManifest(
        "HDR environment chunks must have deferred_only=true",
      ),
    )
  }
  if manifest.required_after_phase != DeferredEnvironmentRequest {
    return Err(
      V5IblError::InvalidChunkManifest(
        "HDR environment chunks must require DeferredEnvironmentRequest phase",
      ),
    )
  }
  if manifest.exposure.is_nan() ||
    manifest.exposure.is_inf() ||
    manifest.exposure <= 0.0 {
    return Err(
      V5IblError::InvalidChunkManifest("manifest exposure must be finite and > 0"),
    )
  }
  Ok(())
}

///|
/// Verifies deferred chunk bytes against `manifest` (SHA-256 + byte length)
/// BEFORE any RGBE decode or PMREM bake (`SWB5-048`).
pub fn verify_deferred_chunk_bytes(
  manifest : EnvironmentChunkManifest,
  payload : Bytes,
) -> Result[VerifiedEnvironmentChunk, V5IblError] {
  match validate_chunk_manifest(manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if payload.length() != manifest.expected_byte_length {
    return Err(
      V5IblError::ChunkSizeMismatch(
        expected=manifest.expected_byte_length,
        actual=payload.length(),
      ),
    )
  }
  let actual = compute_sha256_bytes(payload)
  if !constant_scan_hex_equal(manifest.expected_sha256, actual) {
    return Err(
      V5IblError::ChunkDigestMismatch(
        expected=manifest.expected_sha256,
        actual~,
      ),
    )
  }
  Ok({ manifest, verified_sha256: actual, payload })
}

///|
/// Audits recorded chunk request events to guarantee the deferred HDR chunk is
/// excluded from the initial SSR response and initial shell hydration (`SWB5-048`).
pub fn audit_deferred_chunk_request_order(
  manifest : EnvironmentChunkManifest,
  events : Array[ChunkRequestEvent],
) -> Result[Unit, V5IblError] {
  match validate_chunk_manifest(manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let mut saw_deferred_request = false
  for i = 0; i < events.length(); i = i + 1 {
    let ev = events[i]
    let matches_chunk = ev.chunk_id == manifest.chunk_id ||
      ev.filename == manifest.filename
    if matches_chunk {
      match ev.phase {
        InitialSsrResponse | InitialShellHydration =>
          return Err(
            V5IblError::UnexpectedEagerChunkRequest(
              chunk_id=manifest.chunk_id,
              phase=ev.phase.as_str(),
            ),
          )
        DeferredEnvironmentRequest => saw_deferred_request = true
      }
    }
  }
  if !saw_deferred_request {
    return Err(
      V5IblError::InvalidChunkManifest(
        "expected at least one DeferredEnvironmentRequest event for \{manifest.chunk_id}",
      ),
    )
  }
  Ok(())
}
