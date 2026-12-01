// Native MoonBit tests for the Scoped `explicit_bzero` Secret Arena (`libs/crypto_ffi`)

///|
priv suberror TestScopeBoom {
  IntentionalAbort
}

///|
fn make_secret_bytes(len : Int, seed : Byte) -> Bytes {
  let arr = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = ((seed.to_int() ^ (i * 19 + 7)) & 0xFF).to_byte()
  }
  Bytes::from_array(arr)
}

///|
test "secret_arena: alloc, load, read, wipe_free, volatile zero verify, stale & double-free fail closed" {
  @agentic_crypto_ffi.secret_arena_wipe_all()
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  let wipes_before = @agentic_crypto_ffi.secret_arena_wipe_count()

  let scalar32 = make_secret_bytes(32, b'\xA5')
  let buf = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(scalar32)
  assert_eq(buf.len(), 32)
  assert_true(buf.is_live())
  assert_true(buf.raw_handle() != 0UL)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 1U)
  assert_false(buf.is_backing_wiped())
  // mlocked is best-effort boolean; reading it must not fail regardless of RLIMIT_MEMLOCK
  let _mlocked = buf.is_mlocked()

  // Exact readback
  let roundtrip = buf.read_bytes()
  assert_eq(roundtrip, scalar32)

  // Length mismatch / overflow fail closed on load
  let too_long = make_secret_bytes(33, b'\x11')
  let mut got_oob = false
  try {
    buf.load(too_long)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      got_oob = code == @agentic_crypto_ffi.MBCRYPTO_ERR_OUT_OF_BOUNDS
  }
  assert_true(got_oob)

  let too_short = make_secret_bytes(16, b'\x22')
  let mut got_len_err = false
  try {
    buf.load(too_short)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      got_len_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(got_len_err)

  // Wipe and free: verify backing slot all-zero via volatile readback
  buf.wipe_free()
  assert_false(buf.is_live())
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes_before + 1UL)
  assert_true(buf.is_backing_wiped())

  // Stale handle read rejected
  let mut stale_read = false
  try {
    let _ = buf.read_bytes()
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      stale_read = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(stale_read)

  // Double-free rejected
  let mut double_free = false
  try {
    buf.wipe_free()
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      double_free = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(double_free)
}

///|
test "secret_arena: alloc rejects 0 and >256 lengths" {
  let mut zero_err = false
  try {
    let _ = @agentic_crypto_ffi.ScopedSecretBuffer::alloc(0)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      zero_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(zero_err)

  let mut over_err = false
  try {
    let _ = @agentic_crypto_ffi.ScopedSecretBuffer::alloc(
      @agentic_crypto_ffi.MBCRYPTO_SECRET_ARENA_MAX_LEN + 1,
    )
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      over_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(over_err)
}

///|
test "secret_arena: with_scoped_secret wipes deterministically on normal return AND error path" {
  @agentic_crypto_ffi.secret_arena_wipe_all()
  let wipes0 = @agentic_crypto_ffi.secret_arena_wipe_count()
  let secret64 = make_secret_bytes(64, b'\x5A')

  // 1. Normal return path: escaped handle must be dead & backing slot verified all-zero
  let mut escaped_ok : @agentic_crypto_ffi.ScopedSecretBuffer? = None
  let seen = @agentic_crypto_ffi.with_scoped_secret(secret64, buf => {
    escaped_ok = Some(buf)
    assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 1U)
    buf.read_bytes()
  })
  assert_eq(seen, secret64)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes0 + 1UL)
  match escaped_ok {
    Some(b) => {
      assert_false(b.is_live())
      assert_true(b.is_backing_wiped())
      let mut escaped_rejected = false
      try {
        let _ = b.read_bytes()
      } catch {
        @agentic_crypto_ffi.StatusError(code~, ..) =>
          escaped_rejected = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
      }
      assert_true(escaped_rejected)
    }
    None => fail("expected escaped_ok handle")
  }

  // 2. Error path: callback raises custom error -> slot STILL deterministically wiped & freed!
  let mut escaped_err : @agentic_crypto_ffi.ScopedSecretBuffer? = None
  let mut caught_boom = false
  try {
    let _ : Unit = @agentic_crypto_ffi.with_scoped_secret(secret64, buf => {
      escaped_err = Some(buf)
      assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 1U)
      raise IntentionalAbort
    })
  } catch {
    IntentionalAbort => caught_boom = true
    _ => fail("unexpected error variant")
  }
  assert_true(caught_boom)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes0 + 2UL)
  match escaped_err {
    Some(b) => {
      assert_false(b.is_live())
      assert_true(b.is_backing_wiped())
    }
    None => fail("expected escaped_err handle")
  }
}

///|
test "secret_arena: with_scoped_secret_crypto + secret_arena_wipe_all clears all live slots" {
  @agentic_crypto_ffi.secret_arena_wipe_all()
  let s1 = make_secret_bytes(32, b'\x33')
  let s2 = make_secret_bytes(64, b'\x77')

  // Typed CryptoError RAII path
  let len_seen = @agentic_crypto_ffi.with_scoped_secret_crypto(s1, buf => {
    let data = buf.read()
    data.length()
  })
  assert_eq(len_seen, 32)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)

  // Multiple live slots wiped by wipe_all
  let b1 = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(s1)
  let b2 = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(s2)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 2U)
  @agentic_crypto_ffi.secret_arena_wipe_all()
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_true(b1.is_backing_wiped())
  assert_true(b2.is_backing_wiped())

  let mut b1_stale = false
  try {
    let _ = b1.read_bytes()
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      b1_stale = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(b1_stale)
}

///|
test "secret_arena: guarded mmap policy flags active (page_aligned, guard_pages, dontfork, dontdump)" {
  let raw = @agentic_crypto_ffi.secret_arena_policy_flags()
  let policy = @agentic_crypto_ffi.secret_arena_policy()
  assert_true(policy.page_aligned)
  assert_true(policy.guard_pages)
  assert_true(policy.dontfork_active)
  assert_true(policy.dontdump_active)
  let required = @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_GUARD_PAGES |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_DONTFORK |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_DONTDUMP
  assert_eq(raw & required, required)
  // Best-effort mlock flag matches structured boolean
  assert_eq(
    policy.mlock_active,
    (raw & @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE) != 0U,
  )
}

///|
test "secret_arena: guarded HMAC key arena policy (D1-F5) & strict guarded alloc (SOL-03)" {
  let k_raw = @agentic_crypto_ffi.key_arena_policy_flags()
  let k_pol = @agentic_crypto_ffi.key_arena_policy()
  assert_true(k_pol.page_aligned)
  assert_true(k_pol.guard_pages)
  assert_true(k_pol.dontfork_active)
  assert_true(k_pol.dontdump_active)
  let required = @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_GUARD_PAGES |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_DONTFORK |
    @agentic_crypto_ffi.MBCRYPTO_ARENA_FLAG_DONTDUMP
  assert_eq(k_raw & required, required)

  let secret32 = make_secret_bytes(32, b'\x9C')
  let mut escaped : @agentic_crypto_ffi.ScopedSecretBuffer? = None
  let roundtrip = @agentic_crypto_ffi.with_scoped_secret_strict(secret32, buf => {
    escaped = Some(buf)
    assert_true(buf.is_mlocked())
    buf.read_bytes()
  })
  assert_eq(roundtrip, secret32)
  match escaped {
    Some(b) => {
      assert_false(b.is_live())
      assert_true(b.is_backing_wiped())
    }
    None => fail("expected strict scoped buffer")
  }

  // Unknown policy bits fail closed
  let mut bad_flag_rejected = false
  try {
    let _ = @agentic_crypto_ffi.ScopedSecretBuffer::alloc_with_flags(32, 0x8000U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) =>
      bad_flag_rejected = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INTERNAL &&
        detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_POLICY_REQUIRED
  }
  assert_true(bad_flag_rejected)
}

///|
fn hex_nibble(b : Byte) -> Int {
  let c = b.to_int()
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 87
  } else if c >= 65 && c <= 70 {
    c - 55
  } else {
    abort("invalid hex char")
  }
}

///|
fn decode_hex_bytes(hex : String) -> Bytes {
  let raw = FixedArray::make(hex.length(), b'\x00')
  for i = 0; i < hex.length(); i = i + 1 {
    raw[i] = hex[i].to_int().to_byte()
  }
  let n = hex.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = hex_nibble(raw[i * 2])
    let lo = hex_nibble(raw[i * 2 + 1])
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn u64_le4_to_be_hex(limbs : FixedArray[UInt64]) -> String {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for limb = 0; limb < 4; limb = limb + 1 {
    let v = limbs[3 - limb]
    for b = 0; b < 8; b = b + 1 {
      let shift = 56 - b * 8
      out[limb * 8 + b] = ((v >> shift) & 0xFFUL).to_byte()
    }
  }
  @agentic_crypto_ffi.bytes_to_hex(out)
}

///|
test "secret_arena: secret_read_u64_le4 limb order, read_count, and wipe_u64_array (SOL-03)" {
  let pat = decode_hex_bytes(
    "0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20",
  )
  let h = @agentic_crypto_ffi.secret_alloc_strict(pat)
  let reads_before = @agentic_crypto_ffi.secret_arena_read_count()
  let wipes_before = @agentic_crypto_ffi.secret_arena_wipe_count()

  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  @agentic_crypto_ffi.secret_read_u64_le4(h, limbs)
  assert_eq(limbs[3], 0x0102030405060708UL)
  assert_eq(limbs[2], 0x090a0b0c0d0e0f10UL)
  assert_eq(limbs[1], 0x1112131415161718UL)
  assert_eq(limbs[0], 0x191a1b1c1d1e1f20UL)
  assert_eq(@agentic_crypto_ffi.secret_arena_read_count(), reads_before + 1UL)

  @agentic_crypto_ffi.wipe_u64_array(limbs)
  assert_eq(limbs[0], 0UL)
  assert_eq(limbs[1], 0UL)
  assert_eq(limbs[2], 0UL)
  assert_eq(limbs[3], 0UL)

  // Wrong output array length (3 != 4) fails closed
  let short_arr : FixedArray[UInt64] = FixedArray::make(3, 0UL)
  let mut bad_len = false
  try {
    @agentic_crypto_ffi.secret_read_u64_le4(h, short_arr)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      bad_len = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(bad_len)

  @agentic_crypto_ffi.secret_free(h)
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes_before + 1UL)

  // Stale handle after secret_free fails closed on read & double-free
  let mut stale_read = false
  try {
    @agentic_crypto_ffi.secret_read_u64_le4(h, limbs)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      stale_read = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
  }
  assert_true(stale_read)
}

///|
test "secret_arena: guarded native RFC 6979 KATs for P-256 A.2.5 and secp256k1 (retry 0,1,2)" {
  let p256_n = decode_hex_bytes(
    "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
  )
  let secp_n = decode_hex_bytes(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
  )
  let x_rfc = decode_hex_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let x_one = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let dig_sample = decode_hex_bytes(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let dig_test = decode_hex_bytes(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let dig_ff = decode_hex_bytes(
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )

  let h_rfc = @agentic_crypto_ffi.secret_alloc_strict(x_rfc)
  let h_one = @agentic_crypto_ffi.secret_alloc_strict(x_one)
  let wipes0 = @agentic_crypto_ffi.secret_arena_wipe_count()

  let cases : Array[(UInt64, Bytes, Bytes, UInt, String)] = [
    // P-256 RFC 6979 A.2.5 "sample"
    (h_rfc, dig_sample, p256_n, 0U, "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60"),
    (h_rfc, dig_sample, p256_n, 1U, "8e83dc490bc5fc4d5992bd63cd87f254adffcb930f8a8011702a88870f638fdb"),
    (h_rfc, dig_sample, p256_n, 2U, "7b8dc9ad8ce159abca1b9915fc1470e91d5ad2443b3032557e78f47e180ab702"),
    // P-256 RFC 6979 A.2.5 "test"
    (h_rfc, dig_test, p256_n, 0U, "d16b6ae827f17175e040871a1c7ec3500192c4c92677336ec2537acaee0008e0"),
    (h_rfc, dig_test, p256_n, 1U, "ed6fc87dcb558274e84d7d3799f12f8f279c07fa5301a7cd33f0ad9866cd8ca0"),
    (h_rfc, dig_test, p256_n, 2U, "10a9228c3b8f4976949c8375c3a49fb658c3283afe7280e492708e56c5e653df"),
    // P-256 digest >= order (bits2octets reduction)
    (h_rfc, dig_ff, p256_n, 0U, "a2d7ccca091233c3888120593a491e2281e641361334223e6e5c3c7a217b7c8d"),
    // secp256k1 priv=1 "sample"
    (h_one, dig_sample, secp_n, 0U, "0f23d7a2ba580b716ff2a03d43e26b3148eea2eb3a1fc6e7abf7cef3877b35be"),
    (h_one, dig_sample, secp_n, 1U, "58156259476fb9ff5093bd38a8277da74e2e8ef3234b3558707bdc3feb46d99d"),
    (h_one, dig_sample, secp_n, 2U, "690a246dcb65c9233435209a56481d30ada2119b3dd11d0ddfcd2134c54926f0"),
    // secp256k1 digest >= order (bits2octets reduction)
    (h_one, dig_ff, secp_n, 0U, "71139aac71b52f7d5961915af1b30f94baf35e39b0043c33d41a57d476a8905c"),
    (h_one, dig_ff, secp_n, 1U, "19cc9347ed732f3767db0ada1223abd6e4aa4a164499f28b9f373eb957054dc9"),
    (h_one, dig_ff, secp_n, 2U, "5ef6c90e521ded31fae9a687d3fbbf9039816c6e77ed053290477c28547750c6"),
  ]

  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  for c in cases {
    let (sh, dig, ord, retry, want_hex) = c
    let kh = @agentic_crypto_ffi.rfc6979_sha256_derive_k_guarded(
      sh, dig, ord, retry,
    )
    @agentic_crypto_ffi.secret_read_u64_le4(kh, limbs)
    let got_hex = u64_le4_to_be_hex(limbs)
    @agentic_crypto_ffi.wipe_u64_array(limbs)
    assert_eq(limbs[0], 0UL)
    assert_eq(limbs[1], 0UL)
    assert_eq(limbs[2], 0UL)
    assert_eq(limbs[3], 0UL)
    assert_eq(got_hex, want_hex)
    @agentic_crypto_ffi.secret_free(kh)
  }
  assert_eq(
    @agentic_crypto_ffi.secret_arena_wipe_count(),
    wipes0 + cases.length().to_uint64(),
  )

  // ScopedSecretBuffer method ergonomics
  let scoped_ok = @agentic_crypto_ffi.with_scoped_secret_strict(x_rfc, sbuf => {
    let kbuf = sbuf.derive_rfc6979_k_strict(dig_sample, p256_n, retry_idx=0U)
    let out4 : FixedArray[UInt64] = FixedArray::make(4, 0UL)
    kbuf.read_u64_le4(out4)
    let hex = u64_le4_to_be_hex(out4)
    @agentic_crypto_ffi.wipe_u64_array(out4)
    kbuf.wipe_free()
    assert_true(kbuf.is_backing_wiped())
    hex
  })
  assert_eq(
    scoped_ok,
    "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
  )

  // Negative checks: retry_idx > 16, bad order MSB == 0, bad digest length
  let mut retry_err = false
  try {
    let _ = @agentic_crypto_ffi.rfc6979_sha256_derive_k_guarded(
      h_rfc, dig_sample, p256_n, 17U,
    )
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) =>
      retry_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_OUT_OF_BOUNDS &&
        detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_RETRY_LIMIT
  }
  assert_true(retry_err)

  let bad_ord = decode_hex_bytes(
    "7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )
  let mut ord_err = false
  try {
    let _ = @agentic_crypto_ffi.rfc6979_sha256_derive_k_guarded(
      h_rfc, dig_sample, bad_ord, 0U,
    )
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) =>
      ord_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN &&
        detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_ORDER
  }
  assert_true(ord_err)

  let mut short_dig_err = false
  try {
    let _ = @agentic_crypto_ffi.rfc6979_sha256_derive_k_guarded(
      h_rfc,
      b"\x01\x02\x03",
      p256_n,
      0U,
    )
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      short_dig_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(short_dig_err)

  @agentic_crypto_ffi.secret_free(h_rfc)
  @agentic_crypto_ffi.secret_free(h_one)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
}
