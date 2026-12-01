// Scoped `explicit_bzero` Native Secret Arena Wrapper (`libs/crypto_ffi`)
//
// Holds ephemeral secret scalars and nonces (1..=256 bytes) inside a fixed-capacity,
// generation-tagged C arena backed by `explicit_bzero` + volatile write/readback
// verification + best-effort `mlock`, paired with RAII-style `with_scoped_secret`
// helpers that deterministically wipe on both normal return and error paths.

///|
pub const MBCRYPTO_SECRET_ARENA_MIN_LEN : Int = 1

///|
pub const MBCRYPTO_SECRET_ARENA_MAX_LEN : Int = 256

///|
pub const MBCRYPTO_SECRET_ARENA_MAX_SLOTS : Int = 256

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
pub const MBCRYPTO_RFC6979_MAX_RETRIES : UInt = 16U

///|
/// Read-only hardening status snapshot for the guarded `mmap` native secret arena.
#derive(Eq, Debug)
pub(all) struct SecretArenaPolicy {
  page_aligned : Bool
  guard_pages : Bool
  dontfork_active : Bool
  dontdump_active : Bool
  mlock_active : Bool
}

///|
/// Opaque generation-tagged handle to a native C secret-arena slot.
/// Intentionally omits `Eq`, `Debug`, `Show`, `ToJson`, and `Clone` so callers
/// cannot accidentally serialize, log, or clone secret handles.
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
extern "c" fn ffi_secret_arena_read_count() -> UInt64 = "moonbit_mbcrypto_secret_arena_read_count"

///|
extern "c" fn ffi_secret_wipe_free(handle : UInt64) -> UInt64 = "moonbit_mbcrypto_secret_wipe_free"

///|
extern "c" fn ffi_secret_wipe_all() -> UInt64 = "moonbit_mbcrypto_secret_wipe_all"

///|
extern "c" fn ffi_secret_arena_active_count() -> UInt = "moonbit_mbcrypto_secret_arena_active_count"

///|
extern "c" fn ffi_secret_arena_wipe_count() -> UInt64 = "moonbit_mbcrypto_secret_arena_wipe_count"

///|
extern "c" fn ffi_secret_slot_is_wiped(handle : UInt64) -> Int = "moonbit_mbcrypto_secret_slot_is_wiped"

///|
extern "c" fn ffi_secret_arena_policy_flags() -> UInt = "moonbit_mbcrypto_secret_arena_policy_flags"

///|
extern "c" fn ffi_key_arena_policy_flags() -> UInt = "moonbit_mbcrypto_key_arena_policy_flags"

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
/// Return the number of currently live slots in the native secret arena.
pub fn secret_arena_active_count() -> UInt {
  ffi_secret_arena_active_count()
}

///|
/// Return the monotonic count of completed verified `explicit_bzero` slot wipes.
pub fn secret_arena_wipe_count() -> UInt64 {
  ffi_secret_arena_wipe_count()
}

///|
/// Return the monotonic count of secret-arena read operations (bytes, u64 limbs,
/// and internal RFC 6979 key reads).
pub fn secret_arena_read_count() -> UInt64 {
  ffi_secret_arena_read_count()
}

///|
/// Allocate a strict guarded secret slot (`MBCRYPTO_ALLOC_STRICT_GUARDED`),
/// copy `secret` into it, and return the opaque generation-tagged handle.
/// Fails closed and wipes the slot if loading fails.
pub fn secret_alloc_strict(secret : Bytes) -> UInt64 raise CryptoError {
  let mlocked_arr : FixedArray[Int] = FixedArray::make(1, 0)
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let raw = ffi_secret_alloc_with_flags(
    secret.length(),
    MBCRYPTO_ALLOC_STRICT_GUARDED,
    mlocked_arr,
    st_arr,
  )
  let st_alloc = unpack_status(st_arr[0])
  if st_alloc.code != MBCRYPTO_OK {
    raise StatusError(code=st_alloc.code, detail=st_alloc.detail)
  }
  let st_load = unpack_status(ffi_secret_load(raw, secret, secret.length()))
  if st_load.code != MBCRYPTO_OK {
    let _ = ffi_secret_wipe_free(raw)
    raise StatusError(code=st_load.code, detail=st_load.detail)
  }
  raw
}

///|
/// Deterministically wipe (`explicit_bzero` + volatile readback) and free an
/// opaque secret-arena handle. Double-free and stale handles fail closed.
pub fn secret_free(handle : UInt64) -> Unit raise CryptoError {
  let st = unpack_status(ffi_secret_wipe_free(handle))
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// Read a 32-byte big-endian secret directly into 4 little-endian `U256` limbs
/// (`out4[0]=l0` bits 0..63 .. `out4[3]=l3` bits 192..255) with ZERO managed
/// `Bytes` allocation. Fails closed on forked child, stale handle, or length != 4.
pub fn secret_read_u64_le4(
  handle : UInt64,
  out4 : FixedArray[UInt64],
) -> Unit raise CryptoError {
  let st = unpack_status(ffi_secret_read_u64_le4(handle, out4, out4.length()))
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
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
/// Constant-time, zero-division RFC 6979 Sec 3.2 HMAC-SHA-256 nonce derivation
/// executing entirely inside C stack/guarded `mmap` memory (`SOL-03`).
/// Reads the 32-byte private scalar from `secret_handle`, derives the
/// `retry_idx`-th valid `1 <= k < order`, stores `k` directly in a new guarded
/// secret-arena slot (`MBCRYPTO_ALLOC_STRICT_GUARDED` by default), wipes all
/// intermediate `x`/`h1`/`K`/`V`/`k` stack buffers, and returns the new handle.
pub fn rfc6979_sha256_derive_k_guarded(
  secret_handle : UInt64,
  digest32 : Bytes,
  order_be32 : Bytes,
  retry_idx : UInt,
  alloc_flags? : UInt = MBCRYPTO_ALLOC_STRICT_GUARDED,
) -> UInt64 raise CryptoError {
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let k_handle = ffi_rfc6979_sha256_derive_k(
    secret_handle,
    digest32,
    digest32.length(),
    order_be32,
    order_be32.length(),
    retry_idx,
    alloc_flags,
    st_arr,
  )
  let st = unpack_status(st_arr[0])
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  k_handle
}

///|
/// Deterministically wipe and release every live slot in the native secret arena
/// (for panic / scope teardown boundaries).
pub fn secret_arena_wipe_all() -> Unit raise CryptoError {
  let st = unpack_status(ffi_secret_wipe_all())
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// Allocate a zero-initialized generation-tagged secret slot of `len` bytes (`1..=256`).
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
/// Allocate a secret slot with explicit hardening policy flags (`SOL-03`).
/// Fails closed if `MBCRYPTO_ALLOC_REQUIRE_MLOCK` or `MBCRYPTO_ALLOC_STRICT_GUARDED`
/// cannot be satisfied on the host.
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
/// Allocate a strict guarded secret slot requiring `mlock` + guard pages + `MADV_DONTFORK` + `MADV_DONTDUMP`.
pub fn ScopedSecretBuffer::alloc_strict(
  len : Int,
) -> ScopedSecretBuffer raise CryptoError {
  ScopedSecretBuffer::alloc_with_flags(len, MBCRYPTO_ALLOC_STRICT_GUARDED)
}

///|
/// Allocate a secret slot and immediately copy `secret` into it.
/// Fails closed and wipes the slot if loading fails.
pub fn ScopedSecretBuffer::from_bytes(
  secret : Bytes,
) -> ScopedSecretBuffer raise CryptoError {
  let buf = ScopedSecretBuffer::alloc(secret.length())
  errdefer {
    let _ = ffi_secret_wipe_free(buf.raw)
    buf.live = false
  }
  buf.load(secret)
  buf
}

///|
/// Allocate a strict guarded secret slot (`MBCRYPTO_ALLOC_STRICT_GUARDED`) and load `secret`.
pub fn ScopedSecretBuffer::from_bytes_strict(
  secret : Bytes,
) -> ScopedSecretBuffer raise CryptoError {
  let buf = ScopedSecretBuffer::alloc_strict(secret.length())
  errdefer {
    let _ = ffi_secret_wipe_free(buf.raw)
    buf.live = false
  }
  buf.load(secret)
  buf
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
/// Opaque generation-tagged slot identifier (never a raw C pointer).
pub fn ScopedSecretBuffer::raw_handle(self : ScopedSecretBuffer) -> UInt64 {
  self.raw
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
/// Copy the secret bytes out of the native slot into a caller-allocated buffer.
/// Fails closed if the handle was wiped, freed, or stale.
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
/// Copy the secret bytes out as an immutable `Bytes` snapshot when needed.
pub fn ScopedSecretBuffer::read_bytes(
  self : ScopedSecretBuffer,
) -> Bytes raise CryptoError {
  Bytes::from_array(self.read())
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
  let k_handle = rfc6979_sha256_derive_k_guarded(
    self.raw,
    digest32,
    order_be32,
    retry_idx,
    alloc_flags=MBCRYPTO_ALLOC_STRICT_GUARDED,
  )
  { raw: k_handle, len: 32, mlocked: true, live: true }
}

///|
/// Deterministically wipe (`explicit_bzero` + volatile readback), unlock, and
/// release the native slot. Double-free and stale handles fail closed.
pub fn ScopedSecretBuffer::wipe_free(
  self : ScopedSecretBuffer,
) -> Unit raise CryptoError {
  self.live = false
  let st = unpack_status(ffi_secret_wipe_free(self.raw))
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
}

///|
/// RAII-style scoped secret helper supporting arbitrary error types (`raise`).
/// Allocates a native secret slot, loads `secret`, runs `f(buf)`, and
/// UNCONDITIONALLY wipes & frees the native slot on both normal return and error.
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
  match outcome {
    Ok(val) =>
      match wipe_err {
        Some(e) => raise e
        None => val
      }
    Err(err) => raise err
  }
}

///|
/// RAII-style scoped secret helper strictly enforcing `MBCRYPTO_ALLOC_STRICT_GUARDED` (`SOL-03`).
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
  match outcome {
    Ok(val) =>
      match wipe_err {
        Some(e) => raise e
        None => val
      }
    Err(err) => raise err
  }
}

///|
/// RAII-style scoped secret helper strictly typed to `CryptoError`.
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
  match outcome {
    Ok(val) =>
      match wipe_err {
        Some(e) => raise e
        None => val
      }
    Err(err) => raise err
  }
}
