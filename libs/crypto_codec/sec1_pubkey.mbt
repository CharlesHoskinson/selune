///|
/// Strict SEC1 v2.0 public-key decoder and encoder for `secp256k1` and `P-256`
/// (`CAG-05`, `CAG-09`, `C13`).
///
/// Enforces:
/// - Rejects empty input, point at infinity (`0x00`), hybrid encodings (`0x06`/`0x07`),
///   and any unknown prefix byte (`0x01`, `0x05`, `0x08..0xFF`).
/// - Rejects truncated and trailing-byte encodings for both compressed (exact 33 bytes)
///   and uncompressed (exact 65 bytes) encodings with distinct error classes.
/// - Rejects non-canonical coordinates (`x >= p` or `y >= p`).
/// - Verifies the curve equation `y^2 == x^3 + a*x + b (mod p)` for uncompressed points
///   and quadratic-residue existence + exact parity for compressed points.
/// - Public-key inputs only (no secret scalars touch this module).

///|
const SEC1_COMPRESSED_BYTES : Int32 = 33

///|
const SEC1_UNCOMPRESSED_BYTES : Int32 = 65

///|
const SEC1_COORD_BYTES : Int32 = 32

///|
/// Supported NIST/Bitcoin ECDSA curves for strict SEC1 public-key decoding.
#derive(Eq, Debug)
pub(all) enum Sec1Curve {
  Secp256k1
  P256
}

///|
/// Exact rejection cause for strict SEC1 public-key decoding (`CAG-05`, `CAG-09`, `C13`).
#derive(Eq, Debug)
pub(all) enum Sec1RejectClass {
  EmptyInput
  PointAtInfinity
  HybridEncodingUnsupported
  UnknownPrefixByte
  TruncatedCompressed
  TrailingBytesCompressed
  TruncatedUncompressed
  TrailingBytesUncompressed
  CoordinateXOutOfRange
  CoordinateYOutOfRange
  CompressedNonResidue
  PointNotOnCurve
}

///|
/// Validated affine public key decoded from a strict SEC1 encoding.
/// Fields are read-only outside `crypto_codec` so callers cannot construct
/// an unvalidated point.
#derive(Eq, Debug)
pub struct DecodedSec1Pubkey {
  curve : Sec1Curve
  x : Bytes
  y : Bytes
  was_compressed : Bool
}

///|
let k_sec1_zero : @bigint.BigInt = @bigint.BigInt::from_int(0)

///|
let k_sec1_one : @bigint.BigInt = @bigint.BigInt::from_int(1)

///|
let k_sec1_three : @bigint.BigInt = @bigint.BigInt::from_int(3)

///|
let k_sec1_byte_mask : @bigint.BigInt = @bigint.BigInt::from_int(0xFF)

///|
/// Immutable validated curve parameters cached once at module load so repeated
/// SEC 1 decodes perform zero curve-parameter re-parsing or re-allocation (`V032-H-008`).
priv struct Sec1CurveParams {
  p : @bigint.BigInt
  a : @bigint.BigInt
  b : @bigint.BigInt
  sqrt_exp : @bigint.BigInt
}

///|
let k_sec1_param_init_count : Ref[Int] = Ref(0)

///|
fn sec1_bytes_to_bigint_be(src : Bytes, start : Int32, len : Int32) -> @bigint.BigInt {
  let mut acc = k_sec1_zero
  for i = 0; i < len; i = i + 1 {
    acc = (acc << 8) + @bigint.BigInt::from_int(src[start + i].to_int())
  }
  acc
}

///|
fn sec1_bigint_to_bytes32_be(v : @bigint.BigInt) -> Bytes {
  let out = FixedArray::make(SEC1_COORD_BYTES, b'\x00')
  let mut cur = v
  for i = SEC1_COORD_BYTES - 1; i >= 0; i = i - 1 {
    let byte_val = (cur & k_sec1_byte_mask).to_int()
    out[i] = byte_val.to_byte()
    cur = cur >> 8
  }
  Bytes::from_array(out)
}

///|
fn sec1_hex_to_bigint(hex : String) -> @bigint.BigInt {
  let mut acc = k_sec1_zero
  let n = hex.length()
  for i = 0; i < n; i = i + 1 {
    let ch = hex.code_unit_at(i).to_int()
    let digit = if ch >= 48 && ch <= 57 {
      ch - 48
    } else if ch >= 97 && ch <= 102 {
      ch - 97 + 10
    } else if ch >= 65 && ch <= 70 {
      ch - 65 + 10
    } else {
      abort("invalid hex constant in sec1_pubkey")
    }
    acc = (acc << 4) + @bigint.BigInt::from_int(digit)
  }
  acc
}

///|
fn build_validated_sec1_curve_params(
  p_hex : String,
  a_val : @bigint.BigInt,
  b_val : @bigint.BigInt,
) -> Sec1CurveParams {
  let p = sec1_hex_to_bigint(p_hex)
  if p <= k_sec1_three || (p & k_sec1_three) != k_sec1_three {
    abort("invalid SEC1 curve prime modulus (expected p == 3 mod 4)")
  }
  let sqrt_exp = (p + k_sec1_one) >> 2
  k_sec1_param_init_count.val = k_sec1_param_init_count.val + 1
  { p, a: a_val, b: b_val, sqrt_exp }
}

///|
let k_sec1_secp256k1_params : Sec1CurveParams = build_validated_sec1_curve_params(
  "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
  k_sec1_zero,
  @bigint.BigInt::from_int(7),
)

///|
let k_sec1_p256_params : Sec1CurveParams = {
  let p = sec1_hex_to_bigint(
    "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
  )
  build_validated_sec1_curve_params(
    "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
    p - k_sec1_three,
    sec1_hex_to_bigint(
      "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b",
    ),
  )
}

///|
fn sec1_cached_curve_params(curve : Sec1Curve) -> Sec1CurveParams {
  match curve {
    Secp256k1 => k_sec1_secp256k1_params
    P256 => k_sec1_p256_params
  }
}

///|
fn sec1_curve_params(
  curve : Sec1Curve,
) -> (@bigint.BigInt, @bigint.BigInt, @bigint.BigInt) {
  let params = sec1_cached_curve_params(curve)
  (params.p, params.a, params.b)
}

///|
fn sec1_mod_pos(v : @bigint.BigInt, p : @bigint.BigInt) -> @bigint.BigInt {
  let r = v % p
  if r < k_sec1_zero {
    r + p
  } else {
    r
  }
}

///|
fn sec1_mod_pow(
  base : @bigint.BigInt,
  exp : @bigint.BigInt,
  modulus : @bigint.BigInt,
) -> @bigint.BigInt {
  let mut res = k_sec1_one
  let mut b = sec1_mod_pos(base, modulus)
  let mut e = exp
  while e > k_sec1_zero {
    if (e & k_sec1_one) == k_sec1_one {
      res = (res * b) % modulus
    }
    b = (b * b) % modulus
    e = e >> 1
  }
  res
}

///|
fn sec1_curve_rhs(
  x : @bigint.BigInt,
  p : @bigint.BigInt,
  a : @bigint.BigInt,
  b : @bigint.BigInt,
) -> @bigint.BigInt {
  let x2 = (x * x) % p
  let x3 = (x2 * x) % p
  let ax = (a * x) % p
  sec1_mod_pos(x3 + ax + b, p)
}

///|
fn sec1_slice_32(src : Bytes, start : Int32) -> Bytes {
  let out = FixedArray::make(SEC1_COORD_BYTES, b'\x00')
  for i = 0; i < SEC1_COORD_BYTES; i = i + 1 {
    out[i] = src[start + i]
  }
  Bytes::from_array(out)
}

///|
/// Strictly decode and validate a SEC1 v2.0 public key (`0x02`/`0x03` compressed
/// or `0x04` uncompressed), returning the exact `Sec1RejectClass` on any malformed
/// or invalid-point input.
pub fn classify_sec1_pubkey_strict(
  curve : Sec1Curve,
  raw : Bytes,
) -> Result[DecodedSec1Pubkey, Sec1RejectClass] {
  let n = raw.length()
  if n == 0 {
    return Err(Sec1RejectClass::EmptyInput)
  }
  let tag = raw[0]
  if tag == b'\x00' {
    return Err(Sec1RejectClass::PointAtInfinity)
  }
  if tag == b'\x06' || tag == b'\x07' {
    return Err(Sec1RejectClass::HybridEncodingUnsupported)
  }
  let (p, a, b) = sec1_curve_params(curve)
  if tag == b'\x02' || tag == b'\x03' {
    if n < SEC1_COMPRESSED_BYTES {
      return Err(Sec1RejectClass::TruncatedCompressed)
    }
    if n > SEC1_COMPRESSED_BYTES {
      return Err(Sec1RejectClass::TrailingBytesCompressed)
    }
    let x = sec1_bytes_to_bigint_be(raw, 1, SEC1_COORD_BYTES)
    if x >= p {
      return Err(Sec1RejectClass::CoordinateXOutOfRange)
    }
    let rhs = sec1_curve_rhs(x, p, a, b)
    // Both secp256k1 and P-256 satisfy p ≡ 3 (mod 4), using cached sqrt_exp = (p + 1) / 4.
    let y_cand = sec1_mod_pow(rhs, sec1_cached_curve_params(curve).sqrt_exp, p)
    if (y_cand * y_cand) % p != rhs {
      return Err(Sec1RejectClass::CompressedNonResidue)
    }
    let want_odd = tag == b'\x03'
    let cand_odd = (y_cand & k_sec1_one) == k_sec1_one
    let y = if cand_odd == want_odd {
      y_cand
    } else if y_cand == k_sec1_zero {
      // Unreachable on prime-order curves, fail closed regardless.
      return Err(Sec1RejectClass::CompressedNonResidue)
    } else {
      p - y_cand
    }
    Ok({
      curve,
      x: sec1_slice_32(raw, 1),
      y: sec1_bigint_to_bytes32_be(y),
      was_compressed: true,
    })
  } else if tag == b'\x04' {
    if n < SEC1_UNCOMPRESSED_BYTES {
      return Err(Sec1RejectClass::TruncatedUncompressed)
    }
    if n > SEC1_UNCOMPRESSED_BYTES {
      return Err(Sec1RejectClass::TrailingBytesUncompressed)
    }
    let x = sec1_bytes_to_bigint_be(raw, 1, SEC1_COORD_BYTES)
    if x >= p {
      return Err(Sec1RejectClass::CoordinateXOutOfRange)
    }
    let y = sec1_bytes_to_bigint_be(raw, 1 + SEC1_COORD_BYTES, SEC1_COORD_BYTES)
    if y >= p {
      return Err(Sec1RejectClass::CoordinateYOutOfRange)
    }
    let lhs = (y * y) % p
    let rhs = sec1_curve_rhs(x, p, a, b)
    if lhs != rhs {
      return Err(Sec1RejectClass::PointNotOnCurve)
    }
    Ok({
      curve,
      x: sec1_slice_32(raw, 1),
      y: sec1_slice_32(raw, 1 + SEC1_COORD_BYTES),
      was_compressed: false,
    })
  } else {
    Err(Sec1RejectClass::UnknownPrefixByte)
  }
}

///|
/// Map a `Sec1RejectClass` into its canonical `CodecError` (`ProtocolErrorCode`,
/// byte offset, and diagnostic detail).
pub fn sec1_reject_to_codec_error(
  reject : Sec1RejectClass,
) -> CodecError {
  match reject {
    EmptyInput => CodecError::invalid_encoding(0, "empty SEC1 public key")
    PointAtInfinity =>
      CodecError::invalid_encoding(0, "SEC1 point at infinity (0x00) rejected")
    HybridEncodingUnsupported =>
      CodecError::invalid_encoding(
        0, "SEC1 hybrid encoding (0x06/0x07) unsupported",
      )
    UnknownPrefixByte =>
      CodecError::invalid_encoding(0, "unknown SEC1 public-key prefix byte")
    TruncatedCompressed =>
      CodecError::invalid_encoding(
        0, "truncated compressed SEC1 public key (expected 33 bytes)",
      )
    TrailingBytesCompressed =>
      CodecError::trailing_bytes(
        SEC1_COMPRESSED_BYTES,
        "trailing bytes after compressed SEC1 public key",
      )
    TruncatedUncompressed =>
      CodecError::invalid_encoding(
        0, "truncated uncompressed SEC1 public key (expected 65 bytes)",
      )
    TrailingBytesUncompressed =>
      CodecError::trailing_bytes(
        SEC1_UNCOMPRESSED_BYTES,
        "trailing bytes after uncompressed SEC1 public key",
      )
    CoordinateXOutOfRange =>
      CodecError::invalid_encoding(1, "SEC1 public-key x coordinate >= p")
    CoordinateYOutOfRange =>
      CodecError::invalid_encoding(33, "SEC1 public-key y coordinate >= p")
    CompressedNonResidue =>
      CodecError::invalid_encoding(
        1, "SEC1 compressed x has no square root on curve (twist/off-curve)",
      )
    PointNotOnCurve =>
      CodecError::invalid_encoding(
        1, "SEC1 uncompressed point (x, y) does not satisfy curve equation",
      )
  }
}

///|
/// Strictly decode a SEC1 v2.0 public key (`0x02`/`0x03` compressed or `0x04`
/// uncompressed), raising `CodecError` (`TrailingBytes` on trailing bytes,
/// `InvalidEncoding` on all other invalid-point or framing errors).
pub fn decode_sec1_pubkey_strict(
  curve : Sec1Curve,
  raw : Bytes,
) -> DecodedSec1Pubkey raise CodecError {
  match classify_sec1_pubkey_strict(curve, raw) {
    Ok(pk) => pk
    Err(reject) => raise sec1_reject_to_codec_error(reject)
  }
}

///|
/// Encode a validated `DecodedSec1Pubkey` into canonical 33-byte compressed SEC1.
pub fn encode_sec1_compressed(pk : DecodedSec1Pubkey) -> Bytes {
  let out = FixedArray::make(SEC1_COMPRESSED_BYTES, b'\x00')
  let y_is_odd = (pk.y[SEC1_COORD_BYTES - 1].to_int() & 1) != 0
  out[0] = if y_is_odd { b'\x03' } else { b'\x02' }
  for i = 0; i < SEC1_COORD_BYTES; i = i + 1 {
    out[1 + i] = pk.x[i]
  }
  Bytes::from_array(out)
}

///|
/// Encode a validated `DecodedSec1Pubkey` into canonical 65-byte uncompressed SEC1.
pub fn encode_sec1_uncompressed(pk : DecodedSec1Pubkey) -> Bytes {
  let out = FixedArray::make(SEC1_UNCOMPRESSED_BYTES, b'\x00')
  out[0] = b'\x04'
  for i = 0; i < SEC1_COORD_BYTES; i = i + 1 {
    out[1 + i] = pk.x[i]
    out[1 + SEC1_COORD_BYTES + i] = pk.y[i]
  }
  Bytes::from_array(out)
}
