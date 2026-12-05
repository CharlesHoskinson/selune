// Scoped `explicit_bzero` Native Secret Arena Wrapper (`libs/crypto_ffi`)
//
// Holds ephemeral secret scalars and nonces (1..=256 bytes) inside a domain-isolated,
// CSPRNG-capability-handle C arena backed by `explicit_bzero` + volatile write/readback
// verification + guarded `mmap` + `mlock` + `MADV_DONTFORK` + `MADV_DONTDUMP`,
// paired with RAII-style `with_scoped_secret` helpers and zero-heap-copy C11 guarded
// ECDSA scalar signing (`s = k^-1 * (z + r * d) mod n`).
//
// Raw-handle escape functions (`secret_read_u64_le4`, `secret_free`,
// `secret_arena_wipe_all`, `raw_handle`) are intentionally omitted from the public API:
// callers interact with general secrets strictly through opaque `ScopedSecretBuffer`
// capabilities in `MBCRYPTO_DOMAIN_GENERAL`, isolated from `MBCRYPTO_DOMAIN_ECDSA_VAULT`.

///|
pub const MBCRYPTO_SECRET_ARENA_MIN_LEN : Int = 1

///|
pub const MBCRYPTO_SECRET_ARENA_MAX_LEN : Int = 256

///|
pub const MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS : Int = 64

///|
pub const MBCRYPTO_SECRET_ARENA_MAX_SLOTS : Int = 128

///|
pub const MBCRYPTO_DOMAIN_GENERAL : UInt = 1U

///|
pub const MBCRYPTO_DOMAIN_ECDSA_VAULT : UInt = 2U

///|
pub const MBCRYPTO_CURVE_SECP256K1 : UInt = 1U

///|
pub const MBCRYPTO_CURVE_P256 : UInt = 2U

///|
pub const MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED : UInt = 1U

///|
pub const MBCRYPTO_ARENA_FLAG_GUARD_PAGES : UInt = 2U

///|
pub const MBCRYPTO_ARENA_FLAG_DONTFORK : UInt = 4U

///|
pub const MBCRYPTO_ARENA_FLAG_DONTDUMP : UInt = 8U

///|
pub const MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE : UInt = 16U

///|
pub const MBCRYPTO_ALLOC_BEST_EFFORT : UInt = 0U

///|
pub const MBCRYPTO_ALLOC_REQUIRE_MLOCK : UInt = 1U

///|
pub const MBCRYPTO_ALLOC_STRICT_GUARDED : UInt = 3U

///|
pub const MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED : UInt = 20U

///|
pub const MBCRYPTO_DETAIL_ARENA_INIT_FAILED : UInt = 21U

///|
pub const MBCRYPTO_DETAIL_FORKED_CHILD : UInt = 22U

///|
pub const MBCRYPTO_DETAIL_MLOCK_REQUIRED : UInt = 23U

///|
pub const MBCRYPTO_DETAIL_POLICY_REQUIRED : UInt = 24U

///|
pub const MBCRYPTO_DETAIL_RETRY_LIMIT : UInt = 25U

///|
pub const MBCRYPTO_DETAIL_INVALID_ORDER : UInt = 26U

///|
pub const MBCRYPTO_DETAIL_INVALID_SECRET : UInt = 27U

///|
pub const MBCRYPTO_DETAIL_DOMAIN_MISMATCH : UInt = 28U

///|
pub const MBCRYPTO_DETAIL_ENTROPY_FAILED : UInt = 29U

///|
pub const MBCRYPTO_DETAIL_SHUTTING_DOWN : UInt = 30U

///|
pub const MBCRYPTO_DETAIL_INVALID_CURVE : UInt = 31U

///|
pub const MBCRYPTO_DETAIL_ZERO_SCALAR : UInt = 32U

///|
pub const MBCRYPTO_DETAIL_PUBKEY_MISMATCH : UInt = 37U

///|
pub const MBCRYPTO_RFC6979_MAX_RETRIES : UInt = 16U

///|
/// Read-only hardening status snapshot for a guarded `mmap` native arena.
#derive(Eq, Debug)
pub(all) struct SecretArenaPolicy {
  page_aligned : Bool
  guard_pages : Bool
  dontfork_active : Bool
  dontdump_active : Bool
  mlock_active : Bool
}

///|
/// Public result of constant-time C11 guarded arena ECDSA scalar signing
/// (`s = k^-1 * (z + r * d) mod n`). Only the public 32-byte big-endian `s`
/// and low-S normalization flag leave the C11 mlocked workspace.
#derive(Eq, Debug)
pub(all) struct GuardedSignScalarResult {
  s_bytes : Bytes
  was_high_s : Bool
}

///|
/// Public result of handle-only constant-time C11 BIP-340 Schnorr signing (`R1-01`).
/// Only the public 64-byte signature `(R.x || s)` leaves the mlocked C11 workspace.
#derive(Eq, Debug)
pub(all) struct GuardedSchnorrSigResult {
  sig64 : Bytes
}

///|
/// Public result of handle-only in-vault public key and key-material fingerprint
/// derivation (`A1-02`). Only the public 33-byte compressed SEC1 public key `Q = [d]G`
/// and 32-byte domain-separated SHA-256 material fingerprint leave the C11 vault.
#derive(Eq, Debug)
pub(all) struct GuardedPubkeyFingerprintResult {
  pubkey : Bytes
  fingerprint : Bytes
}

///|
/// Opaque CSPRNG-capability handle to a native C general-domain secret-arena slot.
/// Intentionally omits `Eq`, `Debug`, `Show`, `ToJson`, `Clone`, and raw handle
/// extraction so callers cannot forge, serialize, log, or clone secret handles.
pub struct ScopedSecretBuffer {
  priv raw : UInt64
  priv len : Int
  priv mlocked : Bool
  priv mut live : Bool
}

///|
#borrow(out_mlocked, out_status)
extern "c" fn ffi_secret_alloc(
  len : Int,
  out_mlocked : FixedArray[Int],
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_secret_alloc"

///|
#borrow(out_mlocked, out_status)
extern "c" fn ffi_secret_alloc_with_flags(
  len : Int,
  alloc_flags : UInt,
  out_mlocked : FixedArray[Int],
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_secret_alloc_with_flags"

///|
#borrow(src)
extern "c" fn ffi_secret_load(
  handle : UInt64,
  src : Bytes,
  len : Int,
) -> UInt64 = "moonbit_mbcrypto_secret_load"

///|
#borrow(dst)
extern "c" fn ffi_secret_read(
  handle : UInt64,
  dst : FixedArray[Byte],
  len : Int,
) -> UInt64 = "moonbit_mbcrypto_secret_read"

///|
#borrow(out4)
extern "c" fn ffi_secret_read_u64_le4(
  handle : UInt64,
  out4 : FixedArray[UInt64],
  out4_len : Int,
) -> UInt64 = "moonbit_mbcrypto_secret_read_u64_le4"

///|
#borrow(buf)
extern "c" fn ffi_wipe_u64_array(
  buf : FixedArray[UInt64],
  len : Int,
) -> Unit = "moonbit_mbcrypto_wipe_u64_array"

///|
#borrow(buf)
extern "c" fn ffi_wipe_byte_array(
  buf : FixedArray[Byte],
  len : Int,
) -> Unit = "moonbit_mbcrypto_wipe_byte_array"

///|
#borrow(digest32, order_be32, out_status)
extern "c" fn ffi_rfc6979_sha256_derive_k(
  secret_handle : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  order_be32 : Bytes,
  order_len : Int,
  retry_idx : UInt,
  alloc_flags : UInt,
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_rfc6979_sha256_derive_k"

///|
#borrow(r_be32, digest32, out_s_be32, out_was_high_s)
extern "c" fn ffi_ecdsa_sign_scalar_ct(
  curve_id : UInt,
  d_handle : UInt64,
  k_handle : UInt64,
  r_be32 : Bytes,
  r_len : Int,
  digest32 : Bytes,
  digest_len : Int,
  normalize_low_s : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_mbcrypto_ecdsa_sign_scalar_ct"

///|
#borrow(r_be32, digest32, out_s_be32, out_was_high_s)
extern "c" fn ffi_ecdsa_sign_s_rfc6979_ct(
  curve_id : UInt,
  d_handle : UInt64,
  r_be32 : Bytes,
  r_len : Int,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  normalize_low_s : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_mbcrypto_ecdsa_sign_s_rfc6979_ct"

///|
#borrow(msg, aux32, expected_pub_xonly32, out_sig64)
extern "c" fn ffi_schnorr_sign_bip340_ct(
  d_handle : UInt64,
  msg : Bytes,
  msg_len : Int,
  aux32 : Bytes,
  aux_len : Int,
  expected_pub_xonly32 : Bytes,
  pub_len : Int,
  out_sig64 : FixedArray[Byte],
  out_sig_len : Int,
) -> UInt64 = "moonbit_mbcrypto_schnorr_sign_bip340_ct_domain"

///|
extern "c" fn ffi_secret_arena_read_count() -> UInt64 = "moonbit_mbcrypto_secret_arena_read_count"

///|
extern "c" fn ffi_secret_wipe_free(handle : UInt64) -> UInt64 = "moonbit_mbcrypto_secret_wipe_free"

///|
extern "c" fn ffi_secret_arena_active_count() -> UInt = "moonbit_mbcrypto_secret_arena_active_count"

///|
extern "c" fn ffi_secret_arena_domain_active_count(domain : UInt) -> UInt = "moonbit_mbcrypto_secret_arena_domain_active_count"

///|
extern "c" fn ffi_secret_arena_wipe_count() -> UInt64 = "moonbit_mbcrypto_secret_arena_wipe_count"

///|
extern "c" fn ffi_secret_slot_is_wiped(handle : UInt64) -> Int = "moonbit_mbcrypto_secret_slot_is_wiped"

///|
extern "c" fn ffi_secret_arena_policy_flags() -> UInt = "moonbit_mbcrypto_secret_arena_policy_flags"

///|
extern "c" fn ffi_key_arena_policy_flags() -> UInt = "moonbit_mbcrypto_key_arena_policy_flags"

///|
extern "c" fn ffi_global_gen_epoch() -> UInt64 = "moonbit_mbcrypto_global_gen_epoch"

///|
/// Return the raw bitmask of active native secret arena hardening policies.
pub fn secret_arena_policy_flags() -> UInt {
  ffi_secret_arena_policy_flags()
}

///|
/// Return the raw bitmask of active guarded HMAC key arena hardening policies (`D1-F5`).
pub fn key_arena_policy_flags() -> UInt {
  ffi_key_arena_policy_flags()
}

///|
fn decode_arena_policy(flags : UInt) -> SecretArenaPolicy {
  {
    page_aligned: (flags & MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED) != 0U,
    guard_pages: (flags & MBCRYPTO_ARENA_FLAG_GUARD_PAGES) != 0U,
    dontfork_active: (flags & MBCRYPTO_ARENA_FLAG_DONTFORK) != 0U,
    dontdump_active: (flags & MBCRYPTO_ARENA_FLAG_DONTDUMP) != 0U,
    mlock_active: (flags & MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE) != 0U,
  }
}

///|
/// Return the structured read-only hardening policy status for the native secret arena.
pub fn secret_arena_policy() -> SecretArenaPolicy {
  decode_arena_policy(ffi_secret_arena_policy_flags())
}

///|
/// Return the structured read-only hardening policy status for the guarded HMAC key arena (`D1-F5`).
pub fn key_arena_policy() -> SecretArenaPolicy {
  decode_arena_policy(ffi_key_arena_policy_flags())
}

///|
/// Return the total number of currently live slots across native secret & vault domains.
pub fn secret_arena_active_count() -> UInt {
  ffi_secret_arena_active_count()
}

///|
/// Return the number of currently live slots in a specific isolated arena domain
/// (`MBCRYPTO_DOMAIN_GENERAL` or `MBCRYPTO_DOMAIN_ECDSA_VAULT`).
pub fn secret_arena_domain_active_count(domain : UInt) -> UInt {
  ffi_secret_arena_domain_active_count(domain)
}

///|
/// Return the monotonic count of completed verified `explicit_bzero` slot wipes.
pub fn secret_arena_wipe_count() -> UInt64 {
  ffi_secret_arena_wipe_count()
}

///|
/// Return the monotonic count of secret-arena read operations (bytes, u64 limbs,
/// internal RFC 6979 key reads, and guarded scalar signing reads).
pub fn secret_arena_read_count() -> UInt64 {
  ffi_secret_arena_read_count()
}

///|
/// Return the process-wide monotonic generation epoch counter (never resets on teardown/re-init).
pub fn global_gen_epoch() -> UInt64 {
  ffi_global_gen_epoch()
}

///|
/// Deterministically wipe a transient MoonBit `FixedArray[UInt64]` limb buffer
/// using `explicit_bzero` + volatile uint64 sweep/readback barrier in C.
pub fn wipe_u64_array(buf : FixedArray[UInt64]) -> Unit {
  if buf.length() > 0 {
    ffi_wipe_u64_array(buf, buf.length())
  }
}

///|
/// Deterministically wipe a transient MoonBit `FixedArray[Byte]` secret buffer
/// using `explicit_bzero` + volatile byte sweep/readback barrier in C.
pub fn wipe_byte_array(buf : FixedArray[Byte]) -> Unit {
  if buf.length() > 0 {
    ffi_wipe_byte_array(buf, buf.length())
  }
}

///|
fn is_wipe_verify_failed_status(st : CryptoStatus) -> Bool {
  st.code == MBCRYPTO_ERR_INTERNAL &&
  st.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
}

///|
fn is_wipe_verify_failed_error(err : CryptoError) -> Bool {
  match err {
    StatusError(code~, detail~) =>
      code == MBCRYPTO_ERR_INTERNAL &&
      detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
  }
}

///|
fn is_terminal_wipe_status(st : CryptoStatus) -> Bool {
  st.code == MBCRYPTO_OK ||
  st.code == MBCRYPTO_ERR_STALE_HANDLE ||
  is_wipe_verify_failed_status(st)
}

///|
fn resolve_load_and_wipe_error(
  load_err : CryptoError,
  wipe_err : CryptoError?,
) -> CryptoError {
  match wipe_err {
    Some(we) => if is_wipe_verify_failed_error(we) { we } else { load_err }
    None => load_err
  }
}

///|
fn finish_load_or_wipe(
  buf : ScopedSecretBuffer,
  secret : Bytes,
) -> ScopedSecretBuffer raise CryptoError {
  let load_res : Result[Unit, CryptoError] = try {
    buf.load(secret)
    Ok(())
  } catch {
    err => Err(err)
  }
  match load_res {
    Ok(_) => buf
    Err(load_err) => {
      let mut wipe_err : CryptoError? = None
      if buf.live {
        try {
          buf.wipe_free()
        } catch {
          we => wipe_err = Some(we)
        }
      }
      raise resolve_load_and_wipe_error(load_err, wipe_err)
    }
  }
}

///|
/// Allocate a zero-initialized CSPRNG-capability secret slot of `len` bytes (`1..=256`)
/// in `MBCRYPTO_DOMAIN_GENERAL`.
pub fn ScopedSecretBuffer::alloc(
  len : Int,
) -> ScopedSecretBuffer raise CryptoError {
  let mlocked_arr : FixedArray[Int] = FixedArray::make(1, 0)
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let raw = ffi_secret_alloc(len, mlocked_arr, st_arr)
  let st = unpack_status(st_arr[0])
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { raw, len, mlocked: mlocked_arr[0] == 1, live: true }
}

///|
/// Allocate a secret slot with explicit hardening policy flags (`SOL-03`) in
/// `MBCRYPTO_DOMAIN_GENERAL`. Fails closed if `MBCRYPTO_ALLOC_REQUIRE_MLOCK`
/// or `MBCRYPTO_ALLOC_STRICT_GUARDED` cannot be satisfied on the host.
pub fn ScopedSecretBuffer::alloc_with_flags(
  len : Int,
  alloc_flags : UInt,
) -> ScopedSecretBuffer raise CryptoError {
  let mlocked_arr : FixedArray[Int] = FixedArray::make(1, 0)
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let raw = ffi_secret_alloc_with_flags(len, alloc_flags, mlocked_arr, st_arr)
  let st = unpack_status(st_arr[0])
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { raw, len, mlocked: mlocked_arr[0] == 1, live: true }
}

///|
/// Allocate a strict guarded secret slot requiring `mlock` + guard pages +
/// `MADV_DONTFORK` + `MADV_DONTDUMP`.
pub fn ScopedSecretBuffer::alloc_strict(
  len : Int,
) -> ScopedSecretBuffer raise CryptoError {
  ScopedSecretBuffer::alloc_with_flags(len, MBCRYPTO_ALLOC_STRICT_GUARDED)
}

///|
/// Allocate a secret slot and immediately copy `secret` into it.
/// Fails closed and wipes the slot if loading fails, surfacing
/// `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED` if wipe verification fails.
pub fn ScopedSecretBuffer::from_bytes(
  secret : Bytes,
) -> ScopedSecretBuffer raise CryptoError {
  let buf = ScopedSecretBuffer::alloc(secret.length())
  finish_load_or_wipe(buf, secret)
}

///|
/// Allocate a strict guarded secret slot (`MBCRYPTO_ALLOC_STRICT_GUARDED`) and load `secret`.
/// Fails closed and wipes the slot if loading fails, surfacing
/// `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED` if wipe verification fails.
pub fn ScopedSecretBuffer::from_bytes_strict(
  secret : Bytes,
) -> ScopedSecretBuffer raise CryptoError {
  let buf = ScopedSecretBuffer::alloc_strict(secret.length())
  finish_load_or_wipe(buf, secret)
}

///|
pub fn ScopedSecretBuffer::len(self : ScopedSecretBuffer) -> Int {
  self.len
}

///|
pub fn ScopedSecretBuffer::is_mlocked(self : ScopedSecretBuffer) -> Bool {
  self.mlocked
}

///|
pub fn ScopedSecretBuffer::is_live(self : ScopedSecretBuffer) -> Bool {
  self.live
}

///|
/// Return `true` iff this handle is freed/retired AND volatile readback of the
/// raw C backing slot confirms every byte is `0x00`.
pub fn ScopedSecretBuffer::is_backing_wiped(self : ScopedSecretBuffer) -> Bool {
  ffi_secret_slot_is_wiped(self.raw) == 1
}

///|
/// Overwrite the native secret slot with `src` (exact length checked in C).
pub fn ScopedSecretBuffer::load(
  self : ScopedSecretBuffer,
  src : Bytes,
) -> Unit raise CryptoError {
  let st = unpack_status(ffi_secret_load(self.raw, src, src.length()))
  if st.code != MBCRYPTO_OK {
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      self.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// Copy the secret bytes out of the native slot into a caller-owned mutable
/// `FixedArray[Byte]` buffer. Fails closed if the handle was wiped, freed, or stale.
///
/// Security requirement: the caller MUST call `wipe_byte_array(out)` immediately
/// after use so transient secret bytes do not remain on the managed heap.
pub fn ScopedSecretBuffer::read(
  self : ScopedSecretBuffer,
) -> FixedArray[Byte] raise CryptoError {
  let out : FixedArray[Byte] = FixedArray::make(self.len, b'\x00')
  let st = unpack_status(ffi_secret_read(self.raw, out, self.len))
  if st.code != MBCRYPTO_OK {
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      self.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
  out
}

///|
/// Read a 32-byte big-endian secret directly into 4 little-endian `U256` limbs
/// (`out4[0]=l0` .. `out4[3]=l3`) with zero managed `Bytes` copy (`SOL-03`).
pub fn ScopedSecretBuffer::read_u64_le4(
  self : ScopedSecretBuffer,
  out4 : FixedArray[UInt64],
) -> Unit raise CryptoError {
  let st = unpack_status(ffi_secret_read_u64_le4(self.raw, out4, out4.length()))
  if st.code != MBCRYPTO_OK {
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      self.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// Derive an RFC 6979 HMAC-SHA-256 nonce `k` directly into a new strict guarded
/// `ScopedSecretBuffer` without exposing `d`, `K`, `V`, or `k` on the managed heap.
pub fn ScopedSecretBuffer::derive_rfc6979_k_strict(
  self : ScopedSecretBuffer,
  digest32 : Bytes,
  order_be32 : Bytes,
  retry_idx? : UInt = 0U,
) -> ScopedSecretBuffer raise CryptoError {
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let k_handle = ffi_rfc6979_sha256_derive_k(
    self.raw,
    digest32,
    digest32.length(),
    order_be32,
    order_be32.length(),
    retry_idx,
    MBCRYPTO_ALLOC_STRICT_GUARDED,
    st_arr,
  )
  let st = unpack_status(st_arr[0])
  if st.code != MBCRYPTO_OK {
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      self.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
  { raw: k_handle, len: 32, mlocked: true, live: true }
}

///|
fn ecdsa_sign_scalar_ct_impl(
  curve_id : UInt,
  d_buf : ScopedSecretBuffer,
  k_buf : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> GuardedSignScalarResult raise CryptoError {
  let out_s : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let was_high : FixedArray[Int] = FixedArray::make(1, 0)
  let st = unpack_status(
    ffi_ecdsa_sign_scalar_ct(
      curve_id,
      d_buf.raw,
      k_buf.raw,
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
fn ecdsa_sign_s_rfc6979_ct_impl(
  curve_id : UInt,
  d_buf : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx : UInt,
  normalize_low_s : Bool,
) -> GuardedSignScalarResult raise CryptoError {
  let out_s : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let was_high : FixedArray[Int] = FixedArray::make(1, 0)
  let st = unpack_status(
    ffi_ecdsa_sign_s_rfc6979_ct(
      curve_id,
      d_buf.raw,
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
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      d_buf.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
  { s_bytes: Bytes::from_array(out_s), was_high_s: was_high[0] != 0 }
}

///|
/// Constant-time C11 guarded arena `secp256k1` scalar signing:
/// computes `s = k^-1 * (z + r * d) mod n` strictly inside the C11 mlocked
/// workspace using constant-time 256-bit Montgomery + 62-bit Bernstein-Yang
/// SafeGCD modular inversion (`mbcrypto_ct_modinv_u256`), enforces live-key
/// and single-use RFC 6979 attempt binding on `k_buf`, unconditionally
/// verifies `r == ([k]G).x mod n` inside the mlocked workspace, wipes every
/// intermediate scratch slot, and returns ONLY public `s`.
/// Neither `d` nor `k` ever leaves the guarded C11 arena.
pub fn ScopedSecretBuffer::ecdsa_sign_s_secp256k1(
  self : ScopedSecretBuffer,
  k_buf : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  ecdsa_sign_scalar_ct_impl(
    MBCRYPTO_CURVE_SECP256K1, self, k_buf, r_be32, digest32, normalize_low_s,
  )
}

///|
/// Constant-time C11 guarded arena NIST `P-256` scalar signing:
/// computes `s = k^-1 * (z + r * d) mod n` strictly inside the C11 mlocked
/// workspace using 62-bit SafeGCD modular inversion (`mbcrypto_ct_modinv_u256`),
/// enforces single-use RFC 6979 attempt binding on `k_buf`, and unconditionally
/// verifies `r == ([k]G).x mod n` with zero managed-heap copies of `d` or `k`.
pub fn ScopedSecretBuffer::ecdsa_sign_s_p256(
  self : ScopedSecretBuffer,
  k_buf : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  ecdsa_sign_scalar_ct_impl(
    MBCRYPTO_CURVE_P256, self, k_buf, r_be32, digest32, normalize_low_s,
  )
}

///|
/// One-shot constant-time C11 RFC 6979 nonce derivation + `secp256k1` scalar
/// signing strictly inside the mlocked arena, deterministically wiping `k`
/// and every intermediate power before returning ONLY public `s`.
pub fn ScopedSecretBuffer::ecdsa_sign_s_rfc6979_secp256k1(
  self : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  ecdsa_sign_s_rfc6979_ct_impl(
    MBCRYPTO_CURVE_SECP256K1, self, r_be32, digest32, retry_idx, normalize_low_s,
  )
}

///|
/// One-shot constant-time C11 RFC 6979 nonce derivation + NIST `P-256` scalar
/// signing strictly inside the mlocked arena, deterministically wiping `k`
/// and every intermediate power before returning ONLY public `s`.
pub fn ScopedSecretBuffer::ecdsa_sign_s_rfc6979_p256(
  self : ScopedSecretBuffer,
  r_be32 : Bytes,
  digest32 : Bytes,
  retry_idx? : UInt = 0U,
  normalize_low_s? : Bool = true,
) -> GuardedSignScalarResult raise CryptoError {
  ecdsa_sign_s_rfc6979_ct_impl(
    MBCRYPTO_CURVE_P256, self, r_be32, digest32, retry_idx, normalize_low_s,
  )
}

///|
/// Handle-only constant-time C11 BIP-340 Schnorr signing (`R1-01`):
/// executes `P = [d]G` verification against `expected_pub_xonly32`, parity
/// normalization, `H_aux`/`H_nonce` nonce derivation, `R = [k]G`, challenge
/// `e`, and `s = (k + e * d') mod n` strictly inside the mlocked native C
/// workspace with zero secret egress onto the MoonBit heap. Wipes and
/// volatile-verifies the workspace on every exit path, quarantining on fault.
pub fn ScopedSecretBuffer::sign_schnorr_bip340_ct(
  self : ScopedSecretBuffer,
  msg : Bytes,
  aux32 : Bytes,
  expected_pub_xonly32 : Bytes,
) -> GuardedSchnorrSigResult raise CryptoError {
  let out_sig : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  let st = unpack_status(
    ffi_schnorr_sign_bip340_ct(
      self.raw,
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
    if st.code == MBCRYPTO_ERR_STALE_HANDLE {
      self.live = false
    }
    raise StatusError(code=st.code, detail=st.detail)
  }
  { sig64: Bytes::from_array(out_sig) }
}

///|
fn ScopedSecretBuffer::wipe_free_with_status(
  self : ScopedSecretBuffer,
  st : CryptoStatus,
) -> Unit raise CryptoError {
  if is_terminal_wipe_status(st) {
    self.live = false
  }
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// Deterministically wipe (`explicit_bzero` + volatile readback), unlock, and
/// release the native slot. Double-free and stale handles fail closed.
/// Clears `self.live` only on terminal wipe statuses (`MBCRYPTO_OK`,
/// `MBCRYPTO_ERR_STALE_HANDLE`, or `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED`),
/// preserving `self.live == true` on non-terminal errors for retry.
pub fn ScopedSecretBuffer::wipe_free(
  self : ScopedSecretBuffer,
) -> Unit raise CryptoError {
  self.wipe_free_with_status(unpack_status(ffi_secret_wipe_free(self.raw)))
}

///|
fn[T] resolve_scoped_outcome(
  outcome : Result[T, Error],
  wipe_err : CryptoError?,
) -> T raise {
  match outcome {
    Ok(val) =>
      match wipe_err {
        Some(e) => raise e
        None => val
      }
    Err(err) =>
      match wipe_err {
        Some(we) =>
          if is_wipe_verify_failed_error(we) {
            raise we
          } else {
            raise err
          }
        None => raise err
      }
  }
}

///|
fn[T] resolve_scoped_crypto_outcome(
  outcome : Result[T, CryptoError],
  wipe_err : CryptoError?,
) -> T raise CryptoError {
  match outcome {
    Ok(val) =>
      match wipe_err {
        Some(e) => raise e
        None => val
      }
    Err(err) =>
      match wipe_err {
        Some(we) =>
          if is_wipe_verify_failed_error(we) {
            raise we
          } else {
            raise err
          }
        None => raise err
      }
  }
}

///|
/// RAII-style scoped secret helper supporting arbitrary error types (`raise`).
/// Allocates a native secret slot, loads `secret`, runs `f(buf)`, and
/// UNCONDITIONALLY wipes & frees the native slot on both normal return and error.
/// Never silently swallows `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED`.
pub fn[T] with_scoped_secret(
  secret : Bytes,
  f : (ScopedSecretBuffer) -> T raise,
) -> T raise {
  let buf = ScopedSecretBuffer::from_bytes(secret)
  let outcome : Result[T, Error] = try {
    Ok(f(buf))
  } catch {
    err => Err(err)
  }
  let mut wipe_err : CryptoError? = None
  if buf.live {
    try {
      buf.wipe_free()
    } catch {
      e => wipe_err = Some(e)
    }
  }
  resolve_scoped_outcome(outcome, wipe_err)
}

///|
/// RAII-style scoped secret helper strictly enforcing `MBCRYPTO_ALLOC_STRICT_GUARDED` (`SOL-03`).
/// Never silently swallows `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED`.
pub fn[T] with_scoped_secret_strict(
  secret : Bytes,
  f : (ScopedSecretBuffer) -> T raise,
) -> T raise {
  let buf = ScopedSecretBuffer::from_bytes_strict(secret)
  let outcome : Result[T, Error] = try {
    Ok(f(buf))
  } catch {
    err => Err(err)
  }
  let mut wipe_err : CryptoError? = None
  if buf.live {
    try {
      buf.wipe_free()
    } catch {
      e => wipe_err = Some(e)
    }
  }
  resolve_scoped_outcome(outcome, wipe_err)
}

///|
/// RAII-style scoped secret helper strictly typed to `CryptoError`.
/// Never silently swallows `MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED`.
pub fn[T] with_scoped_secret_crypto(
  secret : Bytes,
  f : (ScopedSecretBuffer) -> T raise CryptoError,
) -> T raise CryptoError {
  let buf = ScopedSecretBuffer::from_bytes(secret)
  let outcome : Result[T, CryptoError] = try {
    Ok(f(buf))
  } catch {
    err => Err(err)
  }
  let mut wipe_err : CryptoError? = None
  if buf.live {
    try {
      buf.wipe_free()
    } catch {
      e => wipe_err = Some(e)
    }
  }
  resolve_scoped_crypto_outcome(outcome, wipe_err)
}
