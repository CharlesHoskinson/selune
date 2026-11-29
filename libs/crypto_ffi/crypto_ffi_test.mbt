///|
test "abi version and RFC 4231 vectors via MoonBit native C-FFI" {
  assert_eq(@agentic_crypto_ffi.abi_version(), 1U)
  let key = @agentic_crypto_ffi.hmac_key_new_utf8("Jefe")
  let digest = key.hmac_sha256_hex(@utf8.encode("what do ya want for nothing?"))
  assert_eq(
    digest,
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  let st = key.free()
  assert_eq(st.code, @agentic_crypto_ffi.MBCRYPTO_OK)
}

///|
test "RFC 4231 Case 6 long key (131 bytes > 64-byte block) via native C-FFI" {
  let long_key = Bytes::make(131, b'\xaa')
  let key = @agentic_crypto_ffi.hmac_key_new(long_key)
  let msg = @utf8.encode(
    "Test Using Larger Than Block-Size Key - Hash Key First",
  )
  let digest = key.hmac_sha256_hex(msg)
  assert_eq(
    digest,
    "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
  )
  let _ = key.free()
}

///|
test "use-after-free and double-free rejected by generation counter" {
  let key = @agentic_crypto_ffi.hmac_key_new_utf8("ephemeral-secret")
  let _ = key.free()
  let mut stale_hmac_rejected = false
  try {
    let _ = key.hmac_sha256(@utf8.encode("after-free"))
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      stale_hmac_rejected = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(stale_hmac_rejected)
  let mut double_free_rejected = false
  try {
    let _ = key.free()
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      double_free_rejected = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(double_free_rejected)
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}

///|
test "constant-time equality check" {
  let k = @agentic_crypto_ffi.hmac_key_new_utf8("key")
  let d1 = k.hmac_sha256(@utf8.encode("hello"))
  let d2 = k.hmac_sha256(@utf8.encode("hello"))
  let d3 = k.hmac_sha256(@utf8.encode("world"))
  assert_true(@agentic_crypto_ffi.ct_equal32(d1, d2))
  assert_false(@agentic_crypto_ffi.ct_equal32(d1, d3))
  let _ = k.free()
}
