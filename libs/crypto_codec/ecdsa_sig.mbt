///|
/// Strict BIP-66 ASN.1 DER and fixed 64-byte IEEE P1363 / CIP-49 ECDSA
/// signature codecs (`ECDSA-008`, `ECDSA-009`, `SCR-008`, `SCR-017`).
///
/// Curve-agnostic structural layer: enforces exact 32-byte non-zero unsigned
/// big-endian `(r, s)` components and exact bijective round-trip for both
/// BIP-66 strict DER (`encode_ecdsa_der(decode_ecdsa_der_strict(b)) == b`)
/// and fixed 64-byte P1363 (`encode_ecdsa_p1363(decode_ecdsa_p1363_exact(b)) == b`).
/// Curve-specific range checks (`r, s < n`) and low-S policy (`s <= floor(n/2)`)
/// are enforced by the ECDSA curve profile layer.

///|
const ECDSA_SCALAR_BYTES : Int32 = 32

///|
const ECDSA_P1363_BYTES : Int32 = 64

///|
const ASN1_TAG_SEQUENCE : Byte = b'\x30'

///|
const ASN1_TAG_INTEGER : Byte = b'\x02'

///|
/// Raw ECDSA signature `(r, s)` with each component encoded as exact 32-byte
/// big-endian unsigned integer bytes.
#derive(Eq, Debug)
pub(all) struct RawEcdsaSignature {
  r : Bytes
  s : Bytes
}

///|
fn first_nonzero_byte_index(src : Bytes) -> Int32 {
  let n = src.length()
  for i = 0; i < n; i = i + 1 {
    if src[i] != b'\x00' {
      return i
    }
  }
  n
}

///|
fn validate_ecdsa_component_32(
  comp : Bytes,
  offset : Int32,
  label : String,
) -> Int32 raise CodecError {
  if comp.length() != ECDSA_SCALAR_BYTES {
    raise CodecError::invalid_encoding(
      offset,
      "ECDSA " + label + " component must be exactly 32 bytes",
    )
  }
  let first_nz = first_nonzero_byte_index(comp)
  if first_nz == ECDSA_SCALAR_BYTES {
    raise CodecError::invalid_encoding(
      offset,
      "ECDSA " + label + " component must be non-zero",
    )
  }
  first_nz
}

///|
fn append_der_uint256(
  out : Array[Byte],
  comp : Bytes,
  first_nz : Int32,
) -> Unit {
  let sig_len = ECDSA_SCALAR_BYTES - first_nz
  let needs_zero_pad = (comp[first_nz].to_int() & 0x80) != 0
  let der_len = sig_len + (if needs_zero_pad { 1 } else { 0 })
  out.push(ASN1_TAG_INTEGER)
  out.push(der_len.to_byte())
  if needs_zero_pad {
    out.push(b'\x00')
  }
  for i = first_nz; i < ECDSA_SCALAR_BYTES; i = i + 1 {
    out.push(comp[i])
  }
}

///|
/// Encode a 32-byte `(r, s)` ECDSA signature into minimal strict BIP-66 ASN.1
/// DER (`0x30 <len> 0x02 <rlen> <r> 0x02 <slen> <s>`).
/// Rejects non-32-byte or all-zero `r`/`s` components with `InvalidEncoding`.
pub fn encode_ecdsa_der(sig : RawEcdsaSignature) -> Bytes raise CodecError {
  let r_first_nz = validate_ecdsa_component_32(sig.r, 0, "r")
  let s_first_nz = validate_ecdsa_component_32(sig.s, ECDSA_SCALAR_BYTES, "s")
  let r_sig_len = ECDSA_SCALAR_BYTES - r_first_nz
  let r_pad = if (sig.r[r_first_nz].to_int() & 0x80) != 0 { 1 } else { 0 }
  let r_der_len = r_sig_len + r_pad
  let s_sig_len = ECDSA_SCALAR_BYTES - s_first_nz
  let s_pad = if (sig.s[s_first_nz].to_int() & 0x80) != 0 { 1 } else { 0 }
  let s_der_len = s_sig_len + s_pad
  let body_len = 2 + r_der_len + 2 + s_der_len
  let out : Array[Byte] = Array(capacity=2 + body_len)
  out.push(ASN1_TAG_SEQUENCE)
  out.push(body_len.to_byte())
  append_der_uint256(out, sig.r, r_first_nz)
  append_der_uint256(out, sig.s, s_first_nz)
  Bytes::from_array(out)
}

///|
/// Shared proof-enabled ASN.1 DER INTEGER framing kernel (`V032-H-011`, `C02-F03`).
/// Guards TLV header and payload cursor bounds through `@proof_kernels` (`moon prove`),
/// while delegating canonical zero-integer admission (`02 01 00`) to the caller profile:
/// - `allow_canonical_zero == false`: strict non-zero DER (`decode_ecdsa_der_strict`)
/// - `allow_canonical_zero == true`: Bitcoin BIP-66 DER (`decode_ecdsa_der_bip66`),
///   leaving `r == 0` / `s == 0`, scalar range `< n`, and BIP-146 low-S checks at the
///   profile boundary.
fn decode_der_uint256_at(
  der : Bytes,
  pos : Int32,
  end : Int32,
  label : String,
  allow_canonical_zero : Bool,
) -> (Bytes, Int32) raise CodecError {
  if !@proof_kernels.der_header_bounds_ok(pos, end) {
    raise CodecError::invalid_encoding(
      pos,
      "truncated DER INTEGER header for ECDSA " + label,
    )
  }
  if der[pos] != ASN1_TAG_INTEGER {
    raise CodecError::invalid_encoding(
      pos,
      "expected ASN.1 INTEGER tag 0x02 for ECDSA " + label,
    )
  }
  let int_len = der[pos + 1].to_int()
  let val_start = pos + 2
  let (cursor_ok, next_pos) = @proof_kernels.der_uint256_advance_cursor(
    int_len, val_start, end,
  )
  if !cursor_ok || !@proof_kernels.der_uint256_bounds_ok(int_len, val_start, end) {
    if int_len >= 0x80 {
      raise CodecError::non_minimal_length(
        pos + 1,
        "ECDSA " + label + " DER INTEGER length must use short form (< 0x80)",
      )
    }
    if int_len <= 0 {
      raise CodecError::invalid_encoding(
        pos + 1,
        "ECDSA " + label + " DER INTEGER length must be >= 1",
      )
    }
    raise CodecError::invalid_encoding(
      pos + 1,
      "truncated DER INTEGER payload for ECDSA " + label,
    )
  }
  let b0 = der[val_start].to_int()
  if (b0 & 0x80) != 0 {
    raise CodecError::invalid_encoding(
      val_start,
      "negative DER INTEGER (MSB >= 0x80) for ECDSA " + label,
    )
  }
  if b0 == 0 && int_len == 1 {
    if allow_canonical_zero {
      return (Bytes::make(ECDSA_SCALAR_BYTES, b'\x00'), next_pos)
    }
    raise CodecError::invalid_encoding(
      val_start,
      "ECDSA " + label + " component must be non-zero",
    )
  }
  let unsigned_start = if b0 == 0 {
    let b1 = der[val_start + 1].to_int()
    if (b1 & 0x80) == 0 {
      raise CodecError::non_minimal_length(
        val_start,
        "unnecessary leading 0x00 padding in DER INTEGER for ECDSA " + label,
      )
    }
    val_start + 1
  } else {
    val_start
  }
  let unsigned_len = next_pos - unsigned_start
  if unsigned_len > ECDSA_SCALAR_BYTES {
    raise CodecError::invalid_encoding(
      pos + 1,
      "ECDSA " + label + " DER INTEGER exceeds 32-byte unsigned width",
    )
  }
  let out = FixedArray::make(ECDSA_SCALAR_BYTES, b'\x00')
  let dst_offset = ECDSA_SCALAR_BYTES - unsigned_len
  for i = 0; i < unsigned_len; i = i + 1 {
    out[dst_offset + i] = der[unsigned_start + i]
  }
  (Bytes::from_array(out), next_pos)
}

///|
fn decode_ecdsa_der_framed(
  der : Bytes,
  allow_canonical_zero : Bool,
) -> RawEcdsaSignature raise CodecError {
  let total = der.length()
  if !@proof_kernels.der_header_bounds_ok(0, total) {
    raise CodecError::invalid_encoding(0, "truncated ECDSA DER signature")
  }
  if der[0] != ASN1_TAG_SEQUENCE {
    raise CodecError::invalid_encoding(
      0, "expected ASN.1 SEQUENCE tag 0x30 for ECDSA signature",
    )
  }
  let seq_len = der[1].to_int()
  if seq_len >= 0x80 {
    raise CodecError::non_minimal_length(
      1, "ECDSA DER SEQUENCE length must use short form (< 0x80)",
    )
  }
  let expected_total = 2 + seq_len
  if expected_total > total {
    raise CodecError::invalid_encoding(1, "truncated ECDSA DER SEQUENCE body")
  }
  if expected_total < total {
    raise CodecError::trailing_bytes(
      expected_total, "trailing bytes after ECDSA DER SEQUENCE",
    )
  }
  let (r, pos_after_r) = decode_der_uint256_at(
    der, 2, expected_total, "r", allow_canonical_zero,
  )
  let (s, pos_after_s) = decode_der_uint256_at(
    der, pos_after_r, expected_total, "s", allow_canonical_zero,
  )
  if pos_after_s != expected_total {
    raise CodecError::trailing_bytes(
      pos_after_s, "trailing bytes inside ECDSA DER SEQUENCE after s",
    )
  }
  { r, s, }
}

///|
/// Strictly decode a BIP-66 ASN.1 DER ECDSA signature into left-padded 32-byte
/// big-endian `(r, s)`.
///
/// Enforces:
/// - exact `0x30` SEQUENCE tag and short-form exact length (`< 0x80`)
/// - zero truncation and zero trailing bytes (outside or inside SEQUENCE)
/// - exact `0x02` INTEGER tags for both `r` and `s`, short-form length `1..=33`
/// - positive minimal encoding (no MSB >= 0x80, no redundant leading `0x00`)
/// - non-zero `r` and `s` fitting strictly within 32 unsigned bytes
pub fn decode_ecdsa_der_strict(
  der : Bytes,
) -> RawEcdsaSignature raise CodecError {
  decode_ecdsa_der_framed(der, false)
}

///|
/// Decode a Bitcoin Core BIP-66 ASN.1 DER ECDSA signature through the shared
/// `@proof_kernels`-verified framing kernel (`V032-H-011`, `C02-F03`).
///
/// Identical to `decode_ecdsa_der_strict` on all structural BIP-66 framing rules
/// (tags, short-form lengths, negative MSB, redundant leading `0x00`, trailing bytes,
/// and 32-byte unsigned width), while admitting canonical zero integers `02 01 00`
/// so profile-specific scalar range, BIP-146 low-S, and `ZeroComponent` policies
/// execute at the `BitcoinDerSecp256k1` verification boundary.
pub fn decode_ecdsa_der_bip66(
  der : Bytes,
) -> RawEcdsaSignature raise CodecError {
  decode_ecdsa_der_framed(der, true)
}

///|
/// Encode a 32-byte `(r, s)` ECDSA signature into exact 64-byte IEEE P1363 /
/// Cardano CIP-49 format (`r || s`).
/// Rejects non-32-byte or all-zero `r`/`s` components with `InvalidEncoding`.
pub fn encode_ecdsa_p1363(sig : RawEcdsaSignature) -> Bytes raise CodecError {
  let _ = validate_ecdsa_component_32(sig.r, 0, "r")
  let _ = validate_ecdsa_component_32(sig.s, ECDSA_SCALAR_BYTES, "s")
  let out = FixedArray::make(ECDSA_P1363_BYTES, b'\x00')
  for i = 0; i < ECDSA_SCALAR_BYTES; i = i + 1 {
    out[i] = sig.r[i]
    out[ECDSA_SCALAR_BYTES + i] = sig.s[i]
  }
  Bytes::from_array(out)
}

///|
/// Strictly decode an exact 64-byte IEEE P1363 / CIP-49 ECDSA signature (`r || s`).
/// Rejects any length other than 64 bytes and any all-zero `r` or `s` component
/// with `InvalidEncoding`.
pub fn decode_ecdsa_p1363_exact(
  raw : Bytes,
) -> RawEcdsaSignature raise CodecError {
  if raw.length() != ECDSA_P1363_BYTES {
    raise CodecError::invalid_encoding(
      raw.length(),
      "ECDSA P1363 signature must be exactly 64 bytes",
    )
  }
  let r_arr = FixedArray::make(ECDSA_SCALAR_BYTES, b'\x00')
  let s_arr = FixedArray::make(ECDSA_SCALAR_BYTES, b'\x00')
  for i = 0; i < ECDSA_SCALAR_BYTES; i = i + 1 {
    r_arr[i] = raw[i]
    s_arr[i] = raw[ECDSA_SCALAR_BYTES + i]
  }
  let r = Bytes::from_array(r_arr)
  let s = Bytes::from_array(s_arr)
  let _ = validate_ecdsa_component_32(r, 0, "r")
  let _ = validate_ecdsa_component_32(s, ECDSA_SCALAR_BYTES, "s")
  { r, s, }
}
