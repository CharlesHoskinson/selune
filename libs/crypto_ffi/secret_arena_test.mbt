// Native MoonBit tests for the Domain-Isolated Scoped Secret Arena &
// Constant-Time C11 Guarded ECDSA Scalar Signing (`libs/crypto_ffi`).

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
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  let wipes_before = @agentic_crypto_ffi.secret_arena_wipe_count()
  let epoch_before = @agentic_crypto_ffi.global_gen_epoch()

  let scalar32 = make_secret_bytes(32, b'\xA5')
  let buf = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(scalar32)
  assert_eq(buf.len(), 32)
  assert_true(buf.is_live())
  assert_true(@agentic_crypto_ffi.global_gen_epoch() > epoch_before)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 1U)
  assert_eq(
    @agentic_crypto_ffi.secret_arena_domain_active_count(
      @agentic_crypto_ffi.MBCRYPTO_DOMAIN_GENERAL,
    ),
    1U,
  )
  assert_eq(
    @agentic_crypto_ffi.secret_arena_domain_active_count(
      @agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT,
    ),
    0U,
  )
  assert_false(buf.is_backing_wiped())
  // mlocked is best-effort boolean; reading it must not fail regardless of RLIMIT_MEMLOCK
  let _mlocked = buf.is_mlocked()

  // Exact readback into mutable caller buffer + explicit wipe_byte_array
  let roundtrip = buf.read()
  assert_eq(roundtrip.length(), scalar32.length())
  for i = 0; i < scalar32.length(); i = i + 1 {
    assert_eq(roundtrip[i], scalar32[i])
  }
  @agentic_crypto_ffi.wipe_byte_array(roundtrip)
  for i = 0; i < roundtrip.length(); i = i + 1 {
    assert_eq(roundtrip[i], b'\x00')
  }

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
    let _ = buf.read()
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
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  let wipes0 = @agentic_crypto_ffi.secret_arena_wipe_count()
  let secret64 = make_secret_bytes(64, b'\x5A')

  // 1. Normal return path: escaped handle must be dead & backing slot verified all-zero
  let mut escaped_ok : @agentic_crypto_ffi.ScopedSecretBuffer? = None
  let matched = @agentic_crypto_ffi.with_scoped_secret(secret64, buf => {
    escaped_ok = Some(buf)
    assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 1U)
    let out = buf.read()
    let mut eq = out.length() == secret64.length()
    if eq {
      for i = 0; i < secret64.length(); i = i + 1 {
        if out[i] != secret64[i] {
          eq = false
        }
      }
    }
    @agentic_crypto_ffi.wipe_byte_array(out)
    for i = 0; i < out.length(); i = i + 1 {
      assert_eq(out[i], b'\x00')
    }
    eq
  })
  assert_true(matched)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes0 + 1UL)
  match escaped_ok {
    Some(b) => {
      assert_false(b.is_live())
      assert_true(b.is_backing_wiped())
      let mut escaped_rejected = false
      try {
        let _ = b.read()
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
test "secret_arena: with_scoped_secret_crypto RAII & multiple scoped slots wipe cleanly" {
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  let s1 = make_secret_bytes(32, b'\x33')
  let s2 = make_secret_bytes(64, b'\x77')

  // Typed CryptoError RAII path
  let (len_seen, wiped_ok) = @agentic_crypto_ffi.with_scoped_secret_crypto(s1, buf => {
    let data = buf.read()
    let n = data.length()
    @agentic_crypto_ffi.wipe_byte_array(data)
    let mut all_zero = true
    for i = 0; i < n; i = i + 1 {
      if data[i] != b'\x00' {
        all_zero = false
      }
    }
    (n, all_zero)
  })
  assert_eq(len_seen, 32)
  assert_true(wiped_ok)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)

  // Multiple live slots wiped individually through opaque ScopedSecretBuffer capabilities
  let b1 = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(s1)
  let b2 = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes(s2)
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 2U)
  b1.wipe_free()
  b2.wipe_free()
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
  assert_true(b1.is_backing_wiped())
  assert_true(b2.is_backing_wiped())

  let mut b1_stale = false
  try {
    let _ = b1.read()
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
test "secret_arena: guarded HMAC key arena policy (D1-F5) & strict guarded alloc (SOL-03, #19)" {
  // Exercise HMAC key creation alongside strict secret allocation within the 64 KiB mlock budget
  let hk = @agentic_crypto_ffi.hmac_key_new_utf8("mlock-order-check")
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
  let strict_matched = @agentic_crypto_ffi.with_scoped_secret_strict(
    secret32,
    buf => {
      escaped = Some(buf)
      assert_true(buf.is_mlocked())
      let out = buf.read()
      let mut eq = out.length() == secret32.length()
      if eq {
        for i = 0; i < secret32.length(); i = i + 1 {
          if out[i] != secret32[i] {
            eq = false
          }
        }
      }
      @agentic_crypto_ffi.wipe_byte_array(out)
      for i = 0; i < out.length(); i = i + 1 {
        assert_eq(out[i], b'\x00')
      }
      eq
    },
  )
  assert_true(strict_matched)
  match escaped {
    Some(b) => {
      assert_false(b.is_live())
      assert_true(b.is_backing_wiped())
    }
    None => fail("expected strict scoped buffer")
  }
  let _ = hk.free()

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
fn bytes_to_hex_str(b : Bytes) -> String {
  let arr : FixedArray[Byte] = FixedArray::make(b.length(), b'\x00')
  for i = 0; i < b.length(); i = i + 1 {
    arr[i] = b[i]
  }
  @agentic_crypto_ffi.bytes_to_hex(arr)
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
test "secret_arena: ScopedSecretBuffer::read_u64_le4 limb order, read_count, and wipe_u64_array (SOL-03)" {
  let pat = decode_hex_bytes(
    "0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20",
  )
  let buf = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes_strict(pat)
  let reads_before = @agentic_crypto_ffi.secret_arena_read_count()
  let wipes_before = @agentic_crypto_ffi.secret_arena_wipe_count()

  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  buf.read_u64_le4(limbs)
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
    buf.read_u64_le4(short_arr)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      bad_len = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(bad_len)

  buf.wipe_free()
  assert_eq(@agentic_crypto_ffi.secret_arena_wipe_count(), wipes_before + 1UL)

  // Stale handle after wipe_free fails closed on read & double-free
  let mut stale_read = false
  try {
    buf.read_u64_le4(limbs)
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
  let dig_p256_rej = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000094695db3",
  )

  let b_rfc = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes_strict(x_rfc)
  let b_one = @agentic_crypto_ffi.ScopedSecretBuffer::from_bytes_strict(x_one)
  let wipes0 = @agentic_crypto_ffi.secret_arena_wipe_count()

  let cases : Array[
    (@agentic_crypto_ffi.ScopedSecretBuffer, Bytes, Bytes, UInt, String),
  ] = [
    // P-256 RFC 6979 A.2.5 "sample"
    (b_rfc, dig_sample, p256_n, 0U, "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60"),
    (b_rfc, dig_sample, p256_n, 1U, "8e83dc490bc5fc4d5992bd63cd87f254adffcb930f8a8011702a88870f638fdb"),
    (b_rfc, dig_sample, p256_n, 2U, "7b8dc9ad8ce159abca1b9915fc1470e91d5ad2443b3032557e78f47e180ab702"),
    // P-256 RFC 6979 A.2.5 "test"
    (b_rfc, dig_test, p256_n, 0U, "d16b6ae827f17175e040871a1c7ec3500192c4c92677336ec2537acaee0008e0"),
    (b_rfc, dig_test, p256_n, 1U, "ed6fc87dcb558274e84d7d3799f12f8f279c07fa5301a7cd33f0ad9866cd8ca0"),
    (b_rfc, dig_test, p256_n, 2U, "10a9228c3b8f4976949c8375c3a49fb658c3283afe7280e492708e56c5e653df"),
    // P-256 digest >= order (bits2octets reduction)
    (b_rfc, dig_ff, p256_n, 0U, "a2d7ccca091233c3888120593a491e2281e641361334223e6e5c3c7a217b7c8d"),
    // secp256k1 priv=1 "sample"
    (b_one, dig_sample, secp_n, 0U, "0f23d7a2ba580b716ff2a03d43e26b3148eea2eb3a1fc6e7abf7cef3877b35be"),
    (b_one, dig_sample, secp_n, 1U, "58156259476fb9ff5093bd38a8277da74e2e8ef3234b3558707bdc3feb46d99d"),
    (b_one, dig_sample, secp_n, 2U, "690a246dcb65c9233435209a56481d30ada2119b3dd11d0ddfcd2134c54926f0"),
    // secp256k1 digest >= order (bits2octets reduction)
    (b_one, dig_ff, secp_n, 0U, "71139aac71b52f7d5961915af1b30f94baf35e39b0043c33d41a57d476a8905c"),
    (b_one, dig_ff, secp_n, 1U, "19cc9347ed732f3767db0ada1223abd6e4aa4a164499f28b9f373eb957054dc9"),
    (b_one, dig_ff, secp_n, 2U, "5ef6c90e521ded31fae9a687d3fbbf9039816c6e77ed053290477c28547750c6"),
    // SF-01: natural P-256 first-candidate rejection fixture (d=1, digest=0x00..0094695db3)
    (b_one, dig_p256_rej, p256_n, 0U, "3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988"),
    (b_one, dig_p256_rej, p256_n, 1U, "848559d3ade62332edff8132394d0ee85fa9388675b91a19a6936cad1015806e"),
  ]

  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  for c in cases {
    let (sbuf, dig, ord, retry, want_hex) = c
    let kbuf = sbuf.derive_rfc6979_k_strict(dig, ord, retry_idx=retry)
    kbuf.read_u64_le4(limbs)
    let got_hex = u64_le4_to_be_hex(limbs)
    @agentic_crypto_ffi.wipe_u64_array(limbs)
    assert_eq(limbs[0], 0UL)
    assert_eq(limbs[1], 0UL)
    assert_eq(limbs[2], 0UL)
    assert_eq(limbs[3], 0UL)
    assert_eq(got_hex, want_hex)
    assert_true(
      got_hex !=
      "ffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4",
    )
    kbuf.wipe_free()
    assert_true(kbuf.is_backing_wiped())
  }
  assert_eq(
    @agentic_crypto_ffi.secret_arena_wipe_count(),
    wipes0 + cases.length().to_uint64(),
  )

  // Negative checks: retry_idx > 16, bad order MSB == 0, bad digest length
  let mut retry_err = false
  try {
    let _ = b_rfc.derive_rfc6979_k_strict(dig_sample, p256_n, retry_idx=17U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) =>
      retry_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_OUT_OF_BOUNDS &&
        detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_RETRY_LIMIT
  }
  assert_true(retry_err)

  let bad_orders : Array[Bytes] = [
    decode_hex_bytes(
      "7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    ),
    decode_hex_bytes(
      "8000000000000000000000000000000000000000000000000000000000000001",
    ),
    decode_hex_bytes(
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    ),
    decode_hex_bytes(
      "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550",
    ),
  ]
  for bad_ord in bad_orders {
    let mut ord_err = false
    try {
      let _ = b_rfc.derive_rfc6979_k_strict(dig_sample, bad_ord, retry_idx=0U)
    } catch {
      @agentic_crypto_ffi.StatusError(code~, detail~) =>
        ord_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN &&
          detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_ORDER
    }
    assert_true(ord_err)
  }

  let mut short_dig_err = false
  try {
    let _ = b_rfc.derive_rfc6979_k_strict(b"\x01\x02\x03", p256_n, retry_idx=0U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) =>
      short_dig_err = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
  }
  assert_true(short_dig_err)

  b_rfc.wipe_free()
  b_one.wipe_free()
  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
}

///|
test "secret_arena: C11 guarded arena ECDSA scalar signing s = k^-1(z + r*d) mod n (#7)" {
  let p256_n = decode_hex_bytes(
    "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
  )
  let secp_n = decode_hex_bytes(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
  )
  let d_p256 = decode_hex_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let d_k1 = decode_hex_bytes(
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
  let r_p2_sample = decode_hex_bytes(
    "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
  )
  let r_p2_test = decode_hex_bytes(
    "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
  )
  let r_k1_sample = decode_hex_bytes(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
  )
  let r_one = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let r_two = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000000000002",
  )

  // 1. P-256 RFC 6979 A.2.5 "sample" & "test" (explicit k_buf + one-shot RFC 6979)
  let _ = @agentic_crypto_ffi.with_scoped_secret_strict(d_p256, d_buf => {
    let k_buf = d_buf.derive_rfc6979_k_strict(dig_sample, p256_n)
    let raw_res = d_buf.ecdsa_sign_s_p256(
      k_buf,
      r_p2_sample,
      dig_sample,
      normalize_low_s=false,
    )
    assert_true(raw_res.was_high_s)
    assert_eq(
      bytes_to_hex_str(raw_res.s_bytes),
      "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    )
    let low_res = d_buf.ecdsa_sign_s_p256(
      k_buf,
      r_p2_sample,
      dig_sample,
      normalize_low_s=true,
    )
    assert_true(low_res.was_high_s)
    assert_eq(
      bytes_to_hex_str(low_res.s_bytes),
      "0834e36ad29a83bf2bc9385e491d6099c8fdf9d1ed67aa7ea5f51f93782857a9",
    )
    k_buf.wipe_free()
    assert_true(k_buf.is_backing_wiped())

    let test_res = d_buf.ecdsa_sign_s_rfc6979_p256(r_p2_test, dig_test)
    assert_false(test_res.was_high_s)
    assert_eq(
      bytes_to_hex_str(test_res.s_bytes),
      "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    )

    // P-256 digest >= n reduction + high-S normalization
    let ff_raw = d_buf.ecdsa_sign_s_rfc6979_p256(
      r_two,
      dig_ff,
      normalize_low_s=false,
    )
    assert_true(ff_raw.was_high_s)
    assert_eq(
      bytes_to_hex_str(ff_raw.s_bytes),
      "d310bf8e0631b8042591fb7de03ca0dfec2013a3ce4128abb372b707dbada761",
    )
    let ff_low = d_buf.ecdsa_sign_s_rfc6979_p256(
      r_two,
      dig_ff,
      normalize_low_s=true,
    )
    assert_true(ff_low.was_high_s)
    assert_eq(
      bytes_to_hex_str(ff_low.s_bytes),
      "2cef4070f9ce47fcda6e04821fc35f1fd0c6e709d8d675d9404713bb20b57df0",
    )
    ()
  })

  // 2. secp256k1 d=1 "sample", digest >= n high-S/low-S, and zero-s / invalid-r rejection
  let _ = @agentic_crypto_ffi.with_scoped_secret_strict(d_k1, d_buf => {
    let k_buf = d_buf.derive_rfc6979_k_strict(dig_sample, secp_n)
    let res = d_buf.ecdsa_sign_s_secp256k1(k_buf, r_k1_sample, dig_sample)
    assert_false(res.was_high_s)
    assert_eq(
      bytes_to_hex_str(res.s_bytes),
      "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    )
    k_buf.wipe_free()

    let ff_raw = d_buf.ecdsa_sign_s_rfc6979_secp256k1(
      r_one,
      dig_ff,
      normalize_low_s=false,
    )
    assert_true(ff_raw.was_high_s)
    assert_eq(
      bytes_to_hex_str(ff_raw.s_bytes),
      "adcf7691f81607111b1fe45d3d098f74a4e29ac1ad54a2f39659ec2dc53b2a38",
    )
    let ff_low = d_buf.ecdsa_sign_s_rfc6979_secp256k1(
      r_one,
      dig_ff,
      normalize_low_s=true,
    )
    assert_true(ff_low.was_high_s)
    assert_eq(
      bytes_to_hex_str(ff_low.s_bytes),
      "5230896e07e9f8eee4e01ba2c2f6708a15cc422501f3fd482978725f0afb1709",
    )

    // Zero-s rejection: z + r*1 == 0 mod n_secp256k1
    let z_zero = decode_hex_bytes(
      "123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0",
    )
    let r_zero = decode_hex_bytes(
      "edcba9876543210fedcba9876543210ea87a866e148bc14bad9e081435796251",
    )
    let mut got_zero_s = false
    try {
      let _ = d_buf.ecdsa_sign_s_rfc6979_secp256k1(r_zero, z_zero)
    } catch {
      @agentic_crypto_ffi.StatusError(code~, detail~) =>
        got_zero_s = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INTERNAL &&
          detail == @agentic_crypto_ffi.MBCRYPTO_DETAIL_ZERO_SCALAR
    }
    assert_true(got_zero_s)

    // r == 0 rejected fail-closed
    let zero32 = Bytes::make(32, b'\x00')
    let mut got_bad_r = false
    try {
      let _ = d_buf.ecdsa_sign_s_rfc6979_secp256k1(zero32, dig_sample)
    } catch {
      @agentic_crypto_ffi.StatusError(code~, ..) =>
        got_bad_r = code == @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN
    }
    assert_true(got_bad_r)
    ()
  })

  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
}

///|
test "guarded C11 vault SafeGCD62: extreme nonces k=1, k=2, k=n-1 on secp256k1 & P-256" {
  // With d = 1, r = 1, z = 1 => z + r*d = 2:
  //   k = 1     => s = 2
  //   k = 2     => s = 1
  //   k = n - 1 => s = n - 2 (high-S; normalized low-S => 2)
  let one32 = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let two32 = decode_hex_bytes(
    "0000000000000000000000000000000000000000000000000000000000000002",
  )
  let secp_nm1 = decode_hex_bytes(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
  )
  let secp_nm2_hex = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f"
  let p256_nm1 = decode_hex_bytes(
    "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550",
  )
  let p256_nm2_hex = "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc63254f"
  let one_hex = "0000000000000000000000000000000000000000000000000000000000000001"
  let two_hex = "0000000000000000000000000000000000000000000000000000000000000002"

  let _ = @agentic_crypto_ffi.with_scoped_secret_strict(one32, d_buf => {
    // secp256k1 k=1 => s=2
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(one32, k1 => {
      let r1 = d_buf.ecdsa_sign_s_secp256k1(k1, one32, one32, normalize_low_s=false)
      assert_false(r1.was_high_s)
      assert_eq(bytes_to_hex_str(r1.s_bytes), two_hex)
      ()
    })
    // secp256k1 k=2 => s=1
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(two32, k2 => {
      let r2 = d_buf.ecdsa_sign_s_secp256k1(k2, one32, one32, normalize_low_s=false)
      assert_false(r2.was_high_s)
      assert_eq(bytes_to_hex_str(r2.s_bytes), one_hex)
      ()
    })
    // secp256k1 k=n-1 => raw s=n-2 (high-S), normalized low-S => s=2
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(secp_nm1, knm1 => {
      let raw = d_buf.ecdsa_sign_s_secp256k1(knm1, one32, one32, normalize_low_s=false)
      assert_true(raw.was_high_s)
      assert_eq(bytes_to_hex_str(raw.s_bytes), secp_nm2_hex)
      let low = d_buf.ecdsa_sign_s_secp256k1(knm1, one32, one32, normalize_low_s=true)
      assert_true(low.was_high_s)
      assert_eq(bytes_to_hex_str(low.s_bytes), two_hex)
      ()
    })
    // P-256 k=1 => s=2, k=2 => s=1, k=n-1 => raw s=n-2 / low-S s=2
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(one32, k1 => {
      let r1 = d_buf.ecdsa_sign_s_p256(k1, one32, one32, normalize_low_s=false)
      assert_false(r1.was_high_s)
      assert_eq(bytes_to_hex_str(r1.s_bytes), two_hex)
      ()
    })
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(two32, k2 => {
      let r2 = d_buf.ecdsa_sign_s_p256(k2, one32, one32, normalize_low_s=false)
      assert_false(r2.was_high_s)
      assert_eq(bytes_to_hex_str(r2.s_bytes), one_hex)
      ()
    })
    let _ = @agentic_crypto_ffi.with_scoped_secret_strict(p256_nm1, knm1 => {
      let raw = d_buf.ecdsa_sign_s_p256(knm1, one32, one32, normalize_low_s=false)
      assert_true(raw.was_high_s)
      assert_eq(bytes_to_hex_str(raw.s_bytes), p256_nm2_hex)
      let low = d_buf.ecdsa_sign_s_p256(knm1, one32, one32, normalize_low_s=true)
      assert_true(low.was_high_s)
      assert_eq(bytes_to_hex_str(low.s_bytes), two_hex)
      ()
    })
    ()
  })

  assert_eq(@agentic_crypto_ffi.secret_arena_active_count(), 0U)
}

///|
test "secret_arena: wipe_byte_array zeroes mutable byte buffers and tolerates empty arrays" {
  let empty : FixedArray[Byte] = FixedArray::make(0, b'\x00')
  @agentic_crypto_ffi.wipe_byte_array(empty)

  let buf : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = ((i * 29 + 0xA5) & 0xFF).to_byte()
  }
  @agentic_crypto_ffi.wipe_byte_array(buf)
  for i = 0; i < buf.length(); i = i + 1 {
    assert_eq(buf[i], b'\x00')
  }
  assert_eq(@agentic_crypto_ffi.MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED, 20U)
  assert_eq(@agentic_crypto_ffi.MBCRYPTO_DETAIL_ARENA_INIT_FAILED, 21U)
}
