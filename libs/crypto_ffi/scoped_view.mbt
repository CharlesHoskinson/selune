// Synchronous Scoped Foreign Byte View Guards (SCR-016)
//
// Confines every borrowed byte view to its synchronous foreign call:
// - Checks non-negative offset/length and `len <= total - offset` before any
//   pointer arithmetic (both in MoonBit and inside the native C shim).
// - Keeps the raw zero-copy FFI entry point strictly private (`extern "c" fn`).
// - Invalidates every `BorrowedByteSlice` on scope exit (normal return or error)
//   and enforces thread-bound liveness + non-reentrancy in both MoonBit and C.
// - Explicit `to_owned_bytes` copies bytes when caller retention is needed.

///|
pub const MBCRYPTO_ERR_OUT_OF_BOUNDS : UInt = 8U

///|
pub const MBCRYPTO_ERR_REENTRANT_CALL : UInt = 9U

///|
pub const MBCRYPTO_ERR_ESCAPED_VIEW : UInt = 10U

///|
#derive(Eq, Debug)
pub suberror BorrowedViewError {
  NegativeOffset(offset~ : Int)
  NegativeLength(length~ : Int)
  OutOfBounds(offset~ : Int, length~ : Int, total~ : Int)
  ViewEscaped(scope_id~ : UInt64)
  ReentrantCallback(scope_id~ : UInt64)
  ForeignCallFailed(code~ : UInt, detail~ : UInt)
}

///|
/// Opaque scoped foreign byte view confined to its synchronous callback.
/// Intentionally omits Eq/Debug/Show/ToJson/Clone so callers cannot silently
/// format, compare, or clone borrowed views across boundaries (`SCR-016`).
pub struct BorrowedByteSlice {
  priv backing : Bytes
  priv offset : Int
  priv len : Int
  priv scope_id : UInt64
  priv mut live : Bool
}

///|
#borrow(out_status)
extern "c" fn ffi_scope_enter(out_status : FixedArray[UInt64]) -> UInt64 = "moonbit_mbcrypto_scope_enter"

///|
extern "c" fn ffi_scope_validate(scope_id : UInt64) -> UInt64 = "moonbit_mbcrypto_scope_validate"

///|
extern "c" fn ffi_scope_exit(scope_id : UInt64) -> UInt64 = "moonbit_mbcrypto_scope_exit"

///|
extern "c" fn ffi_active_scopes_count() -> UInt = "moonbit_mbcrypto_active_scopes_count"

///|
/// Internal zero-copy native entry point kept private until scoped guard wraps it (`SCR-016`).
#borrow(backing, out32)
extern "c" fn ffi_hmac_sha256_slice(
  handle : UInt64,
  scope_id : UInt64,
  backing : Bytes,
  total : Int,
  offset : Int,
  len : Int,
  out32 : FixedArray[Byte],
) -> UInt64 = "moonbit_mbcrypto_hmac_sha256_slice"

///|
#borrow(backing, other, out_eq)
extern "c" fn ffi_ct_equal_slice(
  scope_id : UInt64,
  backing : Bytes,
  total : Int,
  offset : Int,
  len : Int,
  other : Bytes,
  other_len : Int,
  out_eq : FixedArray[Int],
) -> UInt64 = "moonbit_mbcrypto_ct_equal_slice"

///|
pub fn active_scopes_count() -> UInt {
  ffi_active_scopes_count()
}

///|
fn validate_slice_bounds(
  total : Int,
  offset : Int,
  len : Int,
) -> Unit raise BorrowedViewError {
  if offset < 0 {
    raise NegativeOffset(offset~)
  }
  if len < 0 {
    raise NegativeLength(length=len)
  }
  // SCR-016: check len against total minus offset (never `offset + len`) to avoid overflow.
  if offset > total || len > total - offset {
    raise OutOfBounds(offset~, length=len, total~)
  }
}

///|
fn map_foreign_status(
  st : CryptoStatus,
  scope_id : UInt64,
  offset : Int,
  len : Int,
  total : Int,
) -> Unit raise BorrowedViewError {
  if st.code == MBCRYPTO_OK {
    return
  }
  if st.code == MBCRYPTO_ERR_REENTRANT_CALL {
    raise ReentrantCallback(scope_id~)
  }
  if st.code == MBCRYPTO_ERR_ESCAPED_VIEW {
    raise ViewEscaped(scope_id~)
  }
  if st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS {
    raise OutOfBounds(offset~, length=len, total~)
  }
  raise ForeignCallFailed(code=st.code, detail=st.detail)
}

///|
fn BorrowedByteSlice::ensure_live(
  self : BorrowedByteSlice,
) -> Unit raise BorrowedViewError {
  if !self.live {
    raise ViewEscaped(scope_id=self.scope_id)
  }
  let st = unpack_status(ffi_scope_validate(self.scope_id))
  if st.code != MBCRYPTO_OK {
    self.live = false
    raise ViewEscaped(scope_id=self.scope_id)
  }
}

///|
/// Confines `BorrowedByteSlice` strictly to the synchronous execution of `f`.
/// Rejects negative bounds, `len > total - offset`, reentrant nested scopes,
/// and invalidates the view unconditionally on return or error.
pub fn[T] with_borrowed_byte_slice(
  backing : Bytes,
  offset : Int,
  len : Int,
  f : (BorrowedByteSlice) -> T raise BorrowedViewError,
) -> T raise BorrowedViewError {
  let total = backing.length()
  validate_slice_bounds(total, offset, len)
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let scope_id = ffi_scope_enter(st_arr)
  let enter_st = unpack_status(st_arr[0])
  if enter_st.code != MBCRYPTO_OK {
    map_foreign_status(enter_st, scope_id, offset, len, total)
  }
  let view : BorrowedByteSlice = {
    backing,
    offset,
    len,
    scope_id,
    live: true,
  }
  let result : Result[T, BorrowedViewError] = try {
    Ok(f(view))
  } catch {
    err => Err(err)
  }
  view.live = false
  let exit_st = unpack_status(ffi_scope_exit(scope_id))
  match result {
    Ok(val) => {
      if exit_st.code != MBCRYPTO_OK {
        map_foreign_status(exit_st, scope_id, offset, len, total)
      }
      val
    }
    Err(err) => raise err
  }
}

///|
pub fn BorrowedByteSlice::is_live(self : BorrowedByteSlice) -> Bool {
  if !self.live {
    return false
  }
  let st = unpack_status(ffi_scope_validate(self.scope_id))
  st.code == MBCRYPTO_OK
}

///|
pub fn BorrowedByteSlice::checked_offset(
  self : BorrowedByteSlice,
) -> Int raise BorrowedViewError {
  self.ensure_live()
  self.offset
}

///|
pub fn BorrowedByteSlice::checked_len(
  self : BorrowedByteSlice,
) -> Int raise BorrowedViewError {
  self.ensure_live()
  self.len
}

///|
pub fn BorrowedByteSlice::byte_at(
  self : BorrowedByteSlice,
  index : Int,
) -> Byte raise BorrowedViewError {
  self.ensure_live()
  if index < 0 || index >= self.len {
    raise OutOfBounds(offset=index, length=1, total=self.len)
  }
  self.backing[self.offset + index]
}

///|
/// Explicit owned copy when retention beyond the synchronous call is required (`SCR-016`).
pub fn BorrowedByteSlice::to_owned_bytes(
  self : BorrowedByteSlice,
) -> Bytes raise BorrowedViewError {
  self.ensure_live()
  let out : FixedArray[Byte] = FixedArray::make(self.len, b'\x00')
  for i = 0; i < self.len; i = i + 1 {
    out[i] = self.backing[self.offset + i]
  }
  Bytes::from_array(out)
}

///|
/// Synchronous zero-copy native HMAC-SHA256 over the scoped borrowed byte view.
pub fn BorrowedByteSlice::hmac_sha256(
  self : BorrowedByteSlice,
  key : HmacKeyHandle,
) -> FixedArray[Byte] raise BorrowedViewError {
  self.ensure_live()
  let total = self.backing.length()
  validate_slice_bounds(total, self.offset, self.len)
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let packed = ffi_hmac_sha256_slice(
    key.raw,
    self.scope_id,
    self.backing,
    total,
    self.offset,
    self.len,
    out,
  )
  let st = unpack_status(packed)
  map_foreign_status(st, self.scope_id, self.offset, self.len, total)
  out
}

///|
pub fn BorrowedByteSlice::hmac_sha256_hex(
  self : BorrowedByteSlice,
  key : HmacKeyHandle,
) -> String raise BorrowedViewError {
  let digest = self.hmac_sha256(key)
  bytes_to_hex(digest)
}

///|
/// Constant-time comparison of the scoped borrowed slice against another buffer.
pub fn BorrowedByteSlice::ct_equal_bytes(
  self : BorrowedByteSlice,
  other : Bytes,
) -> Bool raise BorrowedViewError {
  self.ensure_live()
  let total = self.backing.length()
  validate_slice_bounds(total, self.offset, self.len)
  let eq_arr : FixedArray[Int] = FixedArray::make(1, 0)
  let packed = ffi_ct_equal_slice(
    self.scope_id,
    self.backing,
    total,
    self.offset,
    self.len,
    other,
    other.length(),
    eq_arr,
  )
  let st = unpack_status(packed)
  map_foreign_status(st, self.scope_id, self.offset, self.len, total)
  eq_arr[0] == 1
}

///|
/// Convenience synchronous slice-HMAC that never exposes a view outside its scope.
pub fn HmacKeyHandle::hmac_sha256_slice(
  self : HmacKeyHandle,
  backing : Bytes,
  offset : Int,
  len : Int,
) -> FixedArray[Byte] raise BorrowedViewError {
  with_borrowed_byte_slice(backing, offset, len, view => view.hmac_sha256(self))
}
