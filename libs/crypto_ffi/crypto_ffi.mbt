// Optional Keyed Crypto C-ABI v1 MoonBit Native Wrapper (Architecture Sec 16)
//
// Secrets never leave the C foreign library slot table; MoonBit only holds
// opaque generation-counted UInt64 handles.

///|
#derive(Eq, Debug)
pub struct CryptoStatus {
  code : UInt
  detail : UInt
}

///|
#derive(Eq, Debug)
pub suberror CryptoError {
  StatusError(code~ : UInt, detail~ : UInt)
}

///|
#derive(Eq, Debug)
pub struct HmacKeyHandle {
  raw : UInt64
}

///|
pub const MBCRYPTO_OK : UInt = 0U

///|
pub const MBCRYPTO_ERR_NULL_ARG : UInt = 1U

///|
pub const MBCRYPTO_ERR_INVALID_HANDLE : UInt = 2U

///|
pub const MBCRYPTO_ERR_STALE_HANDLE : UInt = 3U

///|
pub const MBCRYPTO_ERR_CAPACITY : UInt = 4U

///|
pub const MBCRYPTO_ERR_INVALID_LEN : UInt = 5U

///|
pub const MBCRYPTO_ERR_INTERNAL : UInt = 6U

///|
pub const MBCRYPTO_ERR_PANIC_CONTAINED : UInt = 7U

///|
#borrow(key, out_status)
extern "c" fn ffi_key_new(
  key : Bytes,
  key_len : Int,
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_mbcrypto_key_new"

///|
#borrow(msg, out32)
extern "c" fn ffi_hmac_sha256(
  handle : UInt64,
  msg : Bytes,
  msg_len : Int,
  out32 : FixedArray[Byte],
) -> UInt64 = "moonbit_mbcrypto_hmac_sha256"

///|
extern "c" fn ffi_key_free(handle : UInt64) -> UInt64 = "moonbit_mbcrypto_key_free"

///|
extern "c" fn ffi_abi_version() -> UInt = "moonbit_mbcrypto_abi_version"

///|
#borrow(a, b)
extern "c" fn ffi_ct_equal32(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
) -> Int = "moonbit_mbcrypto_ct_equal32"

///|
extern "c" fn ffi_active_slots_count() -> UInt = "moonbit_mbcrypto_active_slots_count"

///|
fn unpack_status(packed : UInt64) -> CryptoStatus {
  let code = (packed >> 32).to_uint()
  let detail = (packed & 0xFFFFFFFFUL).to_uint()
  { code, detail }
}

///|
pub fn abi_version() -> UInt {
  ffi_abi_version()
}

///|
pub fn active_slots_count() -> UInt {
  ffi_active_slots_count()
}

///|
pub fn hmac_key_new(key : Bytes) -> HmacKeyHandle raise CryptoError {
  let st_arr : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let raw = ffi_key_new(key, key.length(), st_arr)
  let st = unpack_status(st_arr[0])
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  { raw, }
}

///|
pub fn hmac_key_new_utf8(key : String) -> HmacKeyHandle raise CryptoError {
  hmac_key_new(@utf8.encode(key))
}

///|
pub fn HmacKeyHandle::hmac_sha256(
  self : HmacKeyHandle,
  msg : Bytes,
) -> FixedArray[Byte] raise CryptoError {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let packed = ffi_hmac_sha256(self.raw, msg, msg.length(), out)
  let st = unpack_status(packed)
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  out
}

///|
pub fn HmacKeyHandle::hmac_sha256_hex(
  self : HmacKeyHandle,
  msg : Bytes,
) -> String raise CryptoError {
  let digest = self.hmac_sha256(msg)
  bytes_to_hex(digest)
}

///|
pub fn HmacKeyHandle::free(self : HmacKeyHandle) -> CryptoStatus raise CryptoError {
  let st = unpack_status(ffi_key_free(self.raw))
  if st.code != MBCRYPTO_OK {
    raise StatusError(code=st.code, detail=st.detail)
  }
  st
}

///|
pub fn ct_equal32(a : FixedArray[Byte], b : FixedArray[Byte]) -> Bool {
  if a.length() != 32 || b.length() != 32 {
    return false
  }
  ffi_ct_equal32(a, b) == 1
}

///|
pub fn bytes_to_hex(data : FixedArray[Byte]) -> String {
  let hex_chars : FixedArray[Char] = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e',
    'f',
  ]
  let buf = StringBuilder()
  for i = 0; i < data.length(); i = i + 1 {
    let v = data[i].to_int()
    buf.write_char(hex_chars[(v >> 4) & 0xF])
    buf.write_char(hex_chars[v & 0xF])
  }
  buf.to_string()
}
