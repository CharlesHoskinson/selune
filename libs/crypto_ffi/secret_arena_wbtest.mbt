// Whitebox MoonBit tests verifying CSPRNG capability handles (#6) and
// monotonic global generation epoch (#18) while raw handle escape hatches
// remain absent from the public API.

///|
test "wb: CSPRNG capability tokens are unpredictable and forged handles fail closed (#6)" {
  let seen : Array[UInt64] = []
  let bufs : Array[ScopedSecretBuffer] = []
  let mut hi_or = 0UL
  let mut lo_or = 0UL
  let secret32 = Bytes::make(32, b'\x7E')

  for i = 0; i < 16; i = i + 1 {
    let b = ScopedSecretBuffer::from_bytes_strict(secret32)
    let h = b.raw
    assert_true(h != 0UL)
    assert_true(h != 0x100000001UL)
    assert_true(h != 0x100000002UL)
    assert_true(h != 0x200000001UL)
    // Low 32 bits must not be small sequential slot indices 1..64 across all tokens
    hi_or = hi_or | (h >> 32)
    lo_or = lo_or | (h & 0xFFFF_FFFFUL)
    for prev in seen {
      assert_true(prev != h)
    }
    seen.push(h)
    bufs.push(b)
  }
  assert_true(hi_or != 0UL)
  assert_true((lo_or >> 16) != 0UL)

  // Forged predictable handles & 1-bit flips of live handles fail closed on raw FFI
  let out4 : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let forged : Array[UInt64] = [
    0x100000001UL,
    0x200000001UL,
    bufs[0].raw ^ 1UL,
    bufs[0].raw ^ (1UL << 63),
  ]
  for fh in forged {
    let st_r = unpack_status(ffi_secret_read_u64_le4(fh, out4, 4))
    assert_eq(st_r.code, MBCRYPTO_ERR_INVALID_HANDLE)
    assert_eq(out4[0], 0UL)
    assert_eq(out4[3], 0UL)
    let st_f = unpack_status(ffi_secret_wipe_free(fh))
    assert_eq(st_f.code, MBCRYPTO_ERR_INVALID_HANDLE)
  }

  for b in bufs {
    b.wipe_free()
  }

  // HMAC key handles are also unpredictable 64-bit CSPRNG tokens
  let ep0 = global_gen_epoch()
  let hk1 = hmac_key_new_utf8("csprng-hmac-1")
  let hk2 = hmac_key_new_utf8("csprng-hmac-2")
  assert_true(hk1.raw != 0UL && hk1.raw != 0x100000001UL)
  assert_true(hk2.raw != 0UL && hk2.raw != 0x100000002UL && hk2.raw != hk1.raw)
  assert_true(global_gen_epoch() > ep0)
  let _ = hk1.free()
  let _ = hk2.free()
  assert_eq(secret_arena_active_count(), 0U)
  assert_eq(active_slots_count(), 0U)
}
