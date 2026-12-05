// Curve- & Generation-Tagged Opaque ECDSA Vault Handles (`A7`, `D6`) and
// `mbcrypto.c` Compile-Time / Runtime Build Stamp Bindings (`B6.6`).
//
// `VaultHandleSecp256k1` and `VaultHandleP256` hold private CSPRNG capability
// tokens bound to `MBCRYPTO_DOMAIN_ECDSA_VAULT`, a fixed curve tag, and a
// monotonic process-wide generation epoch (`slot->gen_epoch`).
//
// Both types deliberately omit `Debug`, `Show`, `Eq`, `ToJson`, `Clone`, and
// raw-token extraction so external packages cannot forge, swap across curves,
// log, or pass raw `UInt64` handles across the custody boundary.

///|
pub const MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH : UInt = 33U

///|
/// Opaque, curve-tagged, generation-bound capability handle for a `secp256k1`
/// private scalar stored in the C11 guarded `MBCRYPTO_DOMAIN_ECDSA_VAULT` arena.
pub struct VaultHandleSecp256k1 {
  priv raw_token : UInt64
  priv generation : UInt64
}

///|
/// Opaque, curve-tagged, generation-bound capability handle for a NIST `P-256`
/// private scalar stored in the C11 guarded `MBCRYPTO_DOMAIN_ECDSA_VAULT` arena.
pub struct VaultHandleP256 {
  priv raw_token : UInt64
  priv generation : UInt64
}

///|
#borrow(secret32, out_token, out_generation)
extern "c" fn ffi_vault_handle_alloc_from_bytes(
  curve_id : UInt,
  secret32 : Bytes,
  secret_len : Int,
  alloc_flags : UInt,
  out_token : FixedArray[UInt64],
  out_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_vault_handle_alloc_from_bytes"

///|
#borrow(r_be32, digest32, out_s_be32, out_was_high_s)
extern "c" fn ffi_vault_handle_sign_s_rfc6979_ct(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  r_be32 : Bytes,
  r_len : Int,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  normalize_low_s : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_mbcrypto_vault_handle_sign_s_rfc6979_ct"

///|
#borrow(r_be32, digest32, out_s_be32, out_was_high_s)
extern "c" fn ffi_vault_handle_sign_scalar_ct(
  curve_id : UInt,
  d_token : UInt64,
  d_expected_generation : UInt64,
  k_token : UInt64,
  k_expected_generation : UInt64,
  r_be32 : Bytes,
  r_len : Int,
  digest32 : Bytes,
  digest_len : Int,
  normalize_low_s : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_mbcrypto_vault_handle_sign_scalar_ct"

///|
#borrow(digest32, out_k_token, out_k_generation)
extern "c" fn ffi_vault_handle_derive_rfc6979_k(
  curve_id : UInt,
  d_token : UInt64,
  d_expected_generation : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  alloc_flags : UInt,
  out_k_token : FixedArray[UInt64],
  out_k_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_vault_handle_derive_rfc6979_k"

///|
extern "c" fn ffi_vault_handle_wipe_and_free(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
) -> UInt64 = "moonbit_mbcrypto_vault_handle_wipe_and_free"

///|
extern "c" fn ffi_vault_handle_is_live(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
) -> Int = "moonbit_mbcrypto_vault_handle_is_live"

///|
#borrow(msg, aux32, expected_pub_xonly32, out_sig64)
extern "c" fn ffi_vault_handle_sign_schnorr_bip340_ct(
  token : UInt64,
  expected_generation : UInt64,
  msg : Bytes,
  msg_len : Int,
  aux32 : Bytes,
  aux_len : Int,
  expected_pub_xonly32 : Bytes,
  pub_len : Int,
  out_sig64 : FixedArray[Byte],
  out_sig_len : Int,
) -> UInt64 = "moonbit_mbcrypto_vault_handle_sign_schnorr_bip340_ct"

///|
#borrow(out_pub_sec1_33, out_fp32)
extern "c" fn ffi_vault_handle_derive_pub_and_fp_ct(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  out_pub_sec1_33 : FixedArray[Byte],
  out_pub_len : Int,
  out_fp32 : FixedArray[Byte],
  out_fp_len : Int,
) -> UInt64 = "moonbit_mbcrypto_vault_handle_derive_pub_and_fp_ct"

///|
#borrow(out_buf)
extern "c" fn ffi_mbcrypto_c_source_sha256(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "moonbit_mbcrypto_c_source_sha256"

///|
#borrow(out_buf)
extern "c" fn ffi_mbcrypto_build_fingerprint(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "moonbit_mbcrypto_build_fingerprint"

///|
#borrow(path_utf8, out_live_hex64)
extern "c" fn ffi_mbcrypto_verify_source_file_sha256(
  path_utf8 : Bytes,
  path_len : Int,
  out_live_hex64 : FixedArray[Byte],
  out_cap : Int,
) -> UInt64 = "moonbit_mbcrypto_verify_source_file_sha256"

///|
fn ascii_fixed_to_string(buf : FixedArray[Byte], len : Int) -> String {
  let sb = StringBuilder(capacity=len)
  for i = 0; i < len; i = i + 1 {
    sb.write_char(buf[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn vault_alloc_pair(
  curve_id : UInt,
  secret32 : Bytes,
  strict : Bool,
) -> (UInt64, UInt64) raise CryptoError {
  let out_tok : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let out_gen : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let flags = if strict {
    MBCRYPTO_ALLOC_STRICT_GUARDED
  } else {
    MBCRYPTO_ALLOC_BEST_EFFORT
  }
  let st = unpack_status(
    ffi_vault_handle_alloc_from_bytes(
      curve_id,
      secret32,
      secret32.length(),
      flags,
      out_tok,
      out_gen,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  (out_tok[0], out_gen[0])
}

///|
fn vault_sign_s_rfc6979_pair(
  curve_id : UInt,
  token : UInt64,
  generation : UInt64,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx : UInt,
  normalize_low_s : Bool,
) -> GuardedSignScalarResult raise CryptoError {
  let out_s : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let was_high : FixedArray[Int] = FixedArray::make(1, 0)
  let st = unpack_status(
    ffi_vault_handle_sign_s_rfc6979_ct(
      curve_id,
      token,
      generation,
      r_be32,
      r_be32.length(),
      digest32,
      digest32.length(),
      retry_idx,
      if normalize_low_s { 1 } else { 0 },
      out_s,
      out_s.length(),
      was_high,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { s_bytes: Bytes::from_array(out_s), was_high_s: was_high[0] != 0 }
}

///|
fn vault_sign_scalar_pair(
  curve_id : UInt,
  d_token : UInt64,
  d_generation : UInt64,
  k_token : UInt64,
  k_generation : UInt64,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> GuardedSignScalarResult raise CryptoError {
  let out_s : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let was_high : FixedArray[Int] = FixedArray::make(1, 0)
  let st = unpack_status(
    ffi_vault_handle_sign_scalar_ct(
      curve_id,
      d_token,
      d_generation,
      k_token,
      k_generation,
      r_be32,
      r_be32.length(),
      digest32,
      digest32.length(),
      if normalize_low_s { 1 } else { 0 },
      out_s,
      out_s.length(),
      was_high,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { s_bytes: Bytes::from_array(out_s), was_high_s: was_high[0] != 0 }
}

///|
fn vault_derive_k_pair(
  curve_id : UInt,
  d_token : UInt64,
  d_generation : UInt64,
  digest32 : Bytes,
  retry_idx : UInt,
  strict : Bool,
) -> (UInt64, UInt64) raise CryptoError {
  let out_tok : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let out_gen : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let flags = if strict {
    MBCRYPTO_ALLOC_STRICT_GUARDED
  } else {
    MBCRYPTO_ALLOC_BEST_EFFORT
  }
  let st = unpack_status(
    ffi_vault_handle_derive_rfc6979_k(
      curve_id,
      d_token,
      d_generation,
      digest32,
      digest32.length(),
      retry_idx,
      flags,
      out_tok,
      out_gen,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  (out_tok[0], out_gen[0])
}

///|
fn vault_wipe_and_free_pair(
  curve_id : UInt,
  token : UInt64,
  generation : UInt64,
) -> Unit raise CryptoError {
  let st = unpack_status(
    ffi_vault_handle_wipe_and_free(curve_id, token, generation),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
}

// ============================================================================
// VaultHandleSecp256k1
// ============================================================================

///|
/// Allocate and load a 32-byte big-endian `secp256k1` scalar (`1 <= d < n`)
/// into the isolated `MBCRYPTO_DOMAIN_ECDSA_VAULT` guarded arena, tagged with
/// curve `MBCRYPTO_CURVE_SECP256K1` and a monotonic generation epoch.
pub fn VaultHandleSecp256k1::alloc_from_bytes(
  secret32 : Bytes,
  strict? : Bool = true,
) -> VaultHandleSecp256k1 raise CryptoError {
  let (raw_token, generation) = vault_alloc_pair(
    MBCRYPTO_CURVE_SECP256K1, secret32, strict,
  )
  { raw_token, generation }
}

///|
/// One-shot constant-time C11 RFC 6979 nonce derivation + `secp256k1` scalar
/// signing, verifying both curve tag and monotonic generation epoch before use.
pub fn VaultHandleSecp256k1::sign_s_rfc6979_ct(
  self : VaultHandleSecp256k1,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  vault_sign_s_rfc6979_pair(
    MBCRYPTO_CURVE_SECP256K1,
    self.raw_token,
    self.generation,
    r_be32,
    digest32,
    retry_idx,
    normalize_low_s,
  )
}

///|
/// Constant-time C11 `secp256k1` scalar signing with an explicit `secp256k1`
/// nonce handle, verifying curve tag and generation epoch on both handles.
pub fn VaultHandleSecp256k1::sign_scalar_ct(
  self : VaultHandleSecp256k1,
  k_handle : VaultHandleSecp256k1,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  vault_sign_scalar_pair(
    MBCRYPTO_CURVE_SECP256K1,
    self.raw_token,
    self.generation,
    k_handle.raw_token,
    k_handle.generation,
    r_be32,
    digest32,
    normalize_low_s,
  )
}

///|
/// Derive a `secp256k1` RFC 6979 nonce `k` directly into a fresh curve- and
/// generation-tagged `VaultHandleSecp256k1` inside `MBCRYPTO_DOMAIN_ECDSA_VAULT`.
pub fn VaultHandleSecp256k1::derive_rfc6979_k_strict(
  self : VaultHandleSecp256k1,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
) -> VaultHandleSecp256k1 raise CryptoError {
  let (raw_token, generation) = vault_derive_k_pair(
    MBCRYPTO_CURVE_SECP256K1,
    self.raw_token,
    self.generation,
    digest32,
    retry_idx,
    true,
  )
  { raw_token, generation }
}

///|
/// Deterministically wipe (`explicit_bzero` + volatile readback) and release
/// this `secp256k1` vault slot after verifying curve tag and generation epoch.
pub fn VaultHandleSecp256k1::wipe_and_free(
  self : VaultHandleSecp256k1,
) -> Unit raise CryptoError {
  vault_wipe_and_free_pair(
    MBCRYPTO_CURVE_SECP256K1,
    self.raw_token,
    self.generation,
  )
}

///|
/// Return the monotonic process-wide generation epoch bound to this handle.
pub fn VaultHandleSecp256k1::generation(self : VaultHandleSecp256k1) -> UInt64 {
  self.generation
}

///|
/// Query C whether this `(token, generation, secp256k1)` vault handle is live.
/// Returns `false` after `wipe_and_free` or arena teardown/re-initialization.
pub fn VaultHandleSecp256k1::is_live(self : VaultHandleSecp256k1) -> Bool {
  ffi_vault_handle_is_live(
    MBCRYPTO_CURVE_SECP256K1,
    self.raw_token,
    self.generation,
  ) !=
  0
}

///|
/// Handle-only constant-time C11 BIP-340 Schnorr signing (`R1-01`) inside the
/// mlocked `MBCRYPTO_DOMAIN_ECDSA_VAULT` workspace (zero secret egress).
pub fn VaultHandleSecp256k1::sign_schnorr_bip340_ct(
  self : VaultHandleSecp256k1,
  msg : Bytes,
  aux32 : Bytes,
  expected_pub_xonly32 : Bytes,
) -> GuardedSchnorrSigResult raise CryptoError {
  let out_sig : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  let st = unpack_status(
    ffi_vault_handle_sign_schnorr_bip340_ct(
      self.raw_token,
      self.generation,
      msg,
      msg.length(),
      aux32,
      aux32.length(),
      expected_pub_xonly32,
      expected_pub_xonly32.length(),
      out_sig,
      out_sig.length(),
    ),
  )
  if st.code != MBCRYPTO_OK {
    for i = 0; i < out_sig.length(); i = i + 1 {
      out_sig[i] = b'\x00'
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
  { sig64: Bytes::from_array(out_sig) }
}

///|
/// Derive compressed 33-byte SEC1 public key `Q = [d]G` and 32-byte
/// public-key-only domain-separated fingerprint
/// `SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)`
/// strictly inside the mlocked C vault (`A1-02`: ZERO hash of private scalar `d`).
pub fn VaultHandleSecp256k1::derive_pub_and_fp_ct(
  self : VaultHandleSecp256k1,
) -> GuardedPubkeyFingerprintResult raise CryptoError {
  let out_pub : FixedArray[Byte] = FixedArray::make(33, b'\x00')
  let out_fp : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let st = unpack_status(
    ffi_vault_handle_derive_pub_and_fp_ct(
      MBCRYPTO_CURVE_SECP256K1,
      self.raw_token,
      self.generation,
      out_pub,
      33,
      out_fp,
      32,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { pubkey: Bytes::from_array(out_pub), fingerprint: Bytes::from_array(out_fp) }
}

// ============================================================================
// VaultHandleP256
// ============================================================================

///|
/// Allocate and load a 32-byte big-endian NIST `P-256` scalar (`1 <= d < n`)
/// into the isolated `MBCRYPTO_DOMAIN_ECDSA_VAULT` guarded arena, tagged with
/// curve `MBCRYPTO_CURVE_P256` and a monotonic generation epoch.
pub fn VaultHandleP256::alloc_from_bytes(
  secret32 : Bytes,
  strict? : Bool = true,
) -> VaultHandleP256 raise CryptoError {
  let (raw_token, generation) = vault_alloc_pair(
    MBCRYPTO_CURVE_P256, secret32, strict,
  )
  { raw_token, generation }
}

///|
/// One-shot constant-time C11 RFC 6979 nonce derivation + NIST `P-256` scalar
/// signing, verifying both curve tag and monotonic generation epoch before use.
pub fn VaultHandleP256::sign_s_rfc6979_ct(
  self : VaultHandleP256,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  vault_sign_s_rfc6979_pair(
    MBCRYPTO_CURVE_P256,
    self.raw_token,
    self.generation,
    r_be32,
    digest32,
    retry_idx,
    normalize_low_s,
  )
}

///|
/// Constant-time C11 NIST `P-256` scalar signing with an explicit `P-256`
/// nonce handle, verifying curve tag and generation epoch on both handles.
pub fn VaultHandleP256::sign_scalar_ct(
  self : VaultHandleP256,
  k_handle : VaultHandleP256,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  vault_sign_scalar_pair(
    MBCRYPTO_CURVE_P256,
    self.raw_token,
    self.generation,
    k_handle.raw_token,
    k_handle.generation,
    r_be32,
    digest32,
    normalize_low_s,
  )
}

///|
/// Derive a NIST `P-256` RFC 6979 nonce `k` directly into a fresh curve- and
/// generation-tagged `VaultHandleP256` inside `MBCRYPTO_DOMAIN_ECDSA_VAULT`.
pub fn VaultHandleP256::derive_rfc6979_k_strict(
  self : VaultHandleP256,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
) -> VaultHandleP256 raise CryptoError {
  let (raw_token, generation) = vault_derive_k_pair(
    MBCRYPTO_CURVE_P256,
    self.raw_token,
    self.generation,
    digest32,
    retry_idx,
    true,
  )
  { raw_token, generation }
}

///|
/// Deterministically wipe (`explicit_bzero` + volatile readback) and release
/// this `P-256` vault slot after verifying curve tag and generation epoch.
pub fn VaultHandleP256::wipe_and_free(
  self : VaultHandleP256,
) -> Unit raise CryptoError {
  vault_wipe_and_free_pair(
    MBCRYPTO_CURVE_P256,
    self.raw_token,
    self.generation,
  )
}

///|
/// Return the monotonic process-wide generation epoch bound to this handle.
pub fn VaultHandleP256::generation(self : VaultHandleP256) -> UInt64 {
  self.generation
}

///|
/// Query C whether this `(token, generation, P-256)` vault handle is live.
/// Returns `false` after `wipe_and_free` or arena teardown/re-initialization.
pub fn VaultHandleP256::is_live(self : VaultHandleP256) -> Bool {
  ffi_vault_handle_is_live(
    MBCRYPTO_CURVE_P256,
    self.raw_token,
    self.generation,
  ) !=
  0
}

///|
/// Derive compressed 33-byte SEC1 public key `Q = [d]G` and 32-byte
/// public-key-only domain-separated fingerprint
/// `SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)`
/// strictly inside the mlocked C vault (`A1-02`: ZERO hash of private scalar `d`).
pub fn VaultHandleP256::derive_pub_and_fp_ct(
  self : VaultHandleP256,
) -> GuardedPubkeyFingerprintResult raise CryptoError {
  let out_pub : FixedArray[Byte] = FixedArray::make(33, b'\x00')
  let out_fp : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let st = unpack_status(
    ffi_vault_handle_derive_pub_and_fp_ct(
      MBCRYPTO_CURVE_P256,
      self.raw_token,
      self.generation,
      out_pub,
      33,
      out_fp,
      32,
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { pubkey: Bytes::from_array(out_pub), fingerprint: Bytes::from_array(out_fp) }
}

// ============================================================================
// B6.6: mbcrypto.c Build Stamp & Live Source SHA-256 Verification
// ============================================================================

///|
/// Return the 64-char lowercase hex SHA-256 of `libs/crypto_ffi/csrc/mbcrypto.c`
/// baked into the linked C object at compile time (`B6.6`).
pub fn mbcrypto_c_source_sha256() -> String {
  let buf : FixedArray[Byte] = FixedArray::make(80, b'\x00')
  let n = ffi_mbcrypto_c_source_sha256(buf, buf.length())
  ascii_fixed_to_string(buf, n)
}

///|
/// Return the canonical compile-time build fingerprint string for the linked
/// `mbcrypto.c` C object (`B6.6`).
pub fn sf_mbcrypto_build_fingerprint() -> String {
  let buf : FixedArray[Byte] = FixedArray::make(256, b'\x00')
  let n = ffi_mbcrypto_build_fingerprint(buf, buf.length())
  ascii_fixed_to_string(buf, n)
}

///|
/// Hash the live `mbcrypto.c` source file on disk at `source_path` and verify
/// in constant time that it matches the compile-time `mbcrypto_c_source_sha256()`
/// baked into the linked C object (`B6.6`). Fails closed on stale `.o` reuse.
pub fn verify_mbcrypto_source_sha256(
  source_path : String,
) -> String raise CryptoError {
  let path_bytes = @utf8.encode(source_path)
  let live_buf : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  let st = unpack_status(
    ffi_mbcrypto_verify_source_file_sha256(
      path_bytes,
      path_bytes.length(),
      live_buf,
      live_buf.length(),
    ),
  )
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  ascii_fixed_to_string(live_buf, 64)
}
