///|
/// RFC 6979 §3.2 deterministic nonce derivation using HMAC-SHA-256 (`ECDSA-011`, `ECDSA-012`)
/// for `secp256k1` and `P-256` (`qlen = hlen = 256`, `rlen = 32`).

///|
/// Default retry ceiling for RFC 6979 zero-component (`r == 0` or `s == 0`) retries (`ECDSA-012`).
pub const MAX_RFC6979_RETRIES : Int = 16

///|
const MAX_DRBG_LOOP_STEPS : Int = 128

///|
/// Typed zero-component (`r == 0` or `s == 0`) handling policy (`ECDSA-012`, `profile-matrix.md`).
#derive(Eq, Debug)
pub(all) enum ZeroComponentPolicy {
  /// Advance RFC 6979 DRBG state up to `max_retries` (clamped by `MAX_RFC6979_RETRIES`).
  Rfc6979Retry(Int)
  /// FIPS 186-5 §6.4.1 fail-closed: abort without releasing or retrying.
  FipsFailClosed
}

///|
fn wipe_byte_array(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
fn concat_rfc6979_seed(
  v : Bytes,
  marker : Byte,
  x_octets : Bytes,
  h_octets : Bytes,
) -> Bytes {
  let out = FixedArray::make(32 + 1 + 32 + 32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = v[i]
    out[33 + i] = x_octets[i]
    out[65 + i] = h_octets[i]
  }
  out[32] = marker
  let res = Bytes::from_array(out)
  wipe_byte_array(out)
  res
}

///|
fn concat_v_zero(v : Bytes) -> Bytes {
  let out = FixedArray::make(33, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = v[i]
  }
  out[32] = b'\x00'
  let res = Bytes::from_array(out)
  wipe_byte_array(out)
  res
}

///|
/// Core RFC 6979 §3.2 HMAC-SHA-256 DRBG loop returning the `retry_idx`-th valid
/// candidate `k` satisfying `1 <= k < order`.
///
/// Honest zeroization note (`SOL-03`, `D1-F8`): mutable `FixedArray[Byte]` staging buffers
/// (`concat_rfc6979_seed`, `concat_v_zero`) are zeroized in place via `wipe_byte_array`.
/// Immutable MoonBit `Bytes` values (`v`, `k`, `x_octets`) reside on the managed heap and
/// cannot be overwritten in place; `target_ecdsa_capability` therefore truthfully reports
/// `native_zeroization_status: "unsupported"` on pure-MoonBit managed-heap paths.
fn derive_k_bytes_rfc6979(
  x_octets : Bytes,
  h_octets : Bytes,
  order : @core.U256,
  retry_idx : Int,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  if retry_idx < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if retry_idx > MAX_RFC6979_RETRIES {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  if x_octets.length() != 32 || h_octets.length() != 32 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }

  // Step b & c
  let mut v = Bytes::make(32, b'\x01')
  let mut k = Bytes::make(32, b'\x00')

  // Step d & e
  k = @codec.hmac_sha256_bytes(k, concat_rfc6979_seed(v, b'\x00', x_octets, h_octets))
  v = @codec.hmac_sha256_bytes(k, v)

  // Step f & g
  k = @codec.hmac_sha256_bytes(k, concat_rfc6979_seed(v, b'\x01', x_octets, h_octets))
  v = @codec.hmac_sha256_bytes(k, v)

  // Step h: generate candidates until `retry_idx`-th valid `1 <= cand < order`
  let mut accepted = 0
  for _step = 0; _step < MAX_DRBG_LOOP_STEPS; _step = _step + 1 {
    v = @codec.hmac_sha256_bytes(k, v)
    let cand = match @core.U256::from_be_bytes(v) {
      Ok(u) => u
      Err(e) => return Err(e)
    }
    let is_nonzero = @core.ct_is_zero_u256(cand).not()
    let is_lt_order = @core.ct_lt_u256(cand, order)
    if is_nonzero.bit_and(is_lt_order).to_bool() {
      if accepted == retry_idx {
        return Ok(v)
      }
      accepted = accepted + 1
    }
    // Step h.3: update K and V
    k = @codec.hmac_sha256_bytes(k, concat_v_zero(v))
    v = @codec.hmac_sha256_bytes(k, v)
  }
  Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
}

///|
/// Portable pure-MoonBit RFC 6979 §3.2 reference nonce derivation for `secp256k1` (`HMAC-SHA-256`).
/// NOTE (`SOL-03`): Intended for 4-target deterministic vector verification and tests;
/// production `EcdsaCustodySigner` NEVER calls this function and instead routes nonce derivation
/// strictly through `GuardedSecretVault::derive_k_rfc6979` inside guarded native memory.
pub fn derive_k_secp256k1(
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[@field.SecretScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  let x_octets = d.to_nonzero_for_signing().to_be_bytes()
  let h_octets = @field.bits2int_mod_n_secp256k1(digest).to_be_bytes()
  match derive_k_bytes_rfc6979(x_octets, h_octets, @field.secp256k1_n(), retry_idx) {
    Ok(k_bytes) => @field.SecretScalarSecp256k1::from_be_bytes(k_bytes)
    Err(e) => Err(e)
  }
}

///|
/// Portable pure-MoonBit RFC 6979 §3.2 reference nonce derivation for `P-256` (`HMAC-SHA-256`).
/// NOTE (`SOL-03`): Intended for 4-target deterministic vector verification and tests;
/// production `EcdsaCustodySigner` NEVER calls this function and instead routes nonce derivation
/// strictly through `GuardedSecretVault::derive_k_rfc6979` inside guarded native memory.
pub fn derive_k_p256(
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[@field.SecretScalarP256, @crypto_types.ProtocolErrorCode] {
  let x_octets = d.to_nonzero_for_signing().to_be_bytes()
  let h_octets = @field.bits2int_mod_n_p256(digest).to_be_bytes()
  match derive_k_bytes_rfc6979(x_octets, h_octets, @field.p256_n(), retry_idx) {
    Ok(k_bytes) => @field.SecretScalarP256::from_be_bytes(k_bytes)
    Err(e) => Err(e)
  }
}

///|
/// Package-private whitebox-testable zero-component injection seam (`D1-F9`).
/// Not part of the public production API.
#warnings("-unused_constructor")
priv enum ZeroInjectionSeam {
  None
  ForceZeroRAtRetry(Int)
  ForceZeroSAtRetry(Int)
}

///|
/// Raw `(r, s, retry_idx_used, was_high_s)` output of core ECDSA signing.
#derive(Eq, Debug)
pub(all) struct RawSignedSecp256k1 {
  r : @field.NonZeroScalarSecp256k1
  s : @field.NonZeroScalarSecp256k1
  retry_idx_used : Int
  was_high_s : Bool
}

///|
/// Raw `(r, s, retry_idx_used, was_high_s)` output of core `P-256` ECDSA signing.
#derive(Eq, Debug)
pub(all) struct RawSignedP256 {
  r : @field.NonZeroScalarP256
  s : @field.NonZeroScalarP256
  retry_idx_used : Int
  was_high_s : Bool
}

///|
priv enum RawAttemptSecp256k1 {
  Signed(RawSignedSecp256k1, @curve.AffinePointSecp256k1?)
  ZeroR
  ZeroS
}

///|
priv enum RawAttemptP256 {
  Signed(RawSignedP256, @curve.AffinePointP256?)
  ZeroR
  ZeroS
}
