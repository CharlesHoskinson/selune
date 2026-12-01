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
