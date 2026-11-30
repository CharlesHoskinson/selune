///|
test "SCR-016: scoped foreign byte view HMAC matches RFC 4231 and supports empty/aliased slices" {
  let key = @agentic_crypto_ffi.hmac_key_new_utf8("Jefe")
  let backing = @utf8.encode("PREFIX|what do ya want for nothing?|SUFFIX")
  // "PREFIX|" is 7 bytes; "what do ya want for nothing?" is 28 bytes
  let mut live_inside = false
  let mut off_inside = -1
  let mut len_inside = -1
  let mut first_byte = b'\x00'
  let mut ct_eq_match = false
  let mut ct_eq_diff = true
  let digest_hex = @agentic_crypto_ffi.with_borrowed_byte_slice(
    backing,
    7,
    28,
    view => {
      live_inside = view.is_live()
      off_inside = view.checked_offset()
      len_inside = view.checked_len()
      first_byte = view.byte_at(0)
      ct_eq_match = view.ct_equal_bytes(
        @utf8.encode("what do ya want for nothing?"),
      )
      ct_eq_diff = view.ct_equal_bytes(
        @utf8.encode("what do ya want for nothing!"),
      )
      view.hmac_sha256_hex(key)
    },
  )
  assert_true(live_inside)
  assert_eq(off_inside, 7)
  assert_eq(len_inside, 28)
  assert_eq(first_byte, b'w')
  assert_true(ct_eq_match)
  assert_false(ct_eq_diff)
  assert_eq(
    digest_hex,
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)

  // Convenience zero-copy helper produces exact same digest
  let direct = key.hmac_sha256_slice(backing, 7, 28)
  assert_eq(
    @agentic_crypto_ffi.bytes_to_hex(direct),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )

  // Empty views at start, middle, and exact end (offset == total, len == 0)
  let empty_expected = key.hmac_sha256_hex(b"")
  for off in [0, 7, backing.length()] {
    let mut empty_len = -1
    let mut empty_owned = b"x"
    let empty_hex = @agentic_crypto_ffi.with_borrowed_byte_slice(
      backing,
      off,
      0,
      v => {
        empty_len = v.checked_len()
        empty_owned = v.to_owned_bytes()
        v.hmac_sha256_hex(key)
      },
    )
    assert_eq(empty_len, 0)
    assert_eq(empty_owned, b"")
    assert_eq(empty_hex, empty_expected)
  }

  // Aliased overlapping slices over the same backing buffer across sequential scopes
  let d_left = key.hmac_sha256_slice(backing, 0, 12)
  let d_overlap = key.hmac_sha256_slice(backing, 6, 12)
  assert_false(@agentic_crypto_ffi.ct_equal32(d_left, d_overlap))
  let owned = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, 0, 6, v => {
    v.to_owned_bytes()
  })
  assert_eq(owned, @utf8.encode("PREFIX"))

  let _ = key.free()
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}

///|
test "SCR-016: rejects negative offsets, negative lengths, out-of-bounds, and overflow bounds" {
  let backing = @utf8.encode("0123456789")
  let mut saw_neg_off = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, -1, 4, v => {
      v.checked_len()
    })
  } catch {
    @agentic_crypto_ffi.NegativeOffset(offset~) => saw_neg_off = offset == -1
    _ => ()
  }
  assert_true(saw_neg_off)

  let mut saw_neg_len = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, 2, -3, v => {
      v.checked_len()
    })
  } catch {
    @agentic_crypto_ffi.NegativeLength(length~) => saw_neg_len = length == -3
    _ => ()
  }
  assert_true(saw_neg_len)

  let mut saw_oob = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, 8, 3, v => {
      v.checked_len()
    })
  } catch {
    @agentic_crypto_ffi.OutOfBounds(offset~, length~, total~) =>
      saw_oob = offset == 8 && length == 3 && total == 10
    _ => ()
  }
  assert_true(saw_oob)

  // Int max overflow trap: offset = 2147483640, len = 100 would overflow `offset + len`
  let mut saw_overflow_oob = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(
      backing,
      2147483640,
      100,
      v => v.checked_len(),
    )
  } catch {
    @agentic_crypto_ffi.OutOfBounds(..) => saw_overflow_oob = true
    _ => ()
  }
  assert_true(saw_overflow_oob)

  let mut saw_past_end_empty = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, 11, 0, v => {
      v.checked_len()
    })
  } catch {
    @agentic_crypto_ffi.OutOfBounds(..) => saw_past_end_empty = true
    _ => ()
  }
  assert_true(saw_past_end_empty)
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)
}

///|
test "SCR-016: rejects retained/escaped views (via storage or return) and reentrant callbacks" {
  let key = @agentic_crypto_ffi.hmac_key_new_utf8("scope-secret")
  let backing = @utf8.encode("hello-scoped-world")

  // Attempt 1: retain view in outer mutable cell
  let retained : Array[@agentic_crypto_ffi.BorrowedByteSlice] = []
  let mut saw_reentry = false
  let returned_view = @agentic_crypto_ffi.with_borrowed_byte_slice(
    backing,
    6,
    6,
    view => {
      retained.push(view)
      // Attempt 2: reentrant nested scoped callback MUST fail!
      try {
        let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(
          backing,
          0,
          5,
          inner => inner.checked_len(),
        )
      } catch {
        @agentic_crypto_ffi.ReentrantCallback(..) => saw_reentry = true
        _ => ()
      }
      // Attempt 3: return the view out of the synchronous callback
      view
    },
  )
  assert_true(saw_reentry)
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)

  // Both the stored reference AND the returned reference MUST be dead
  assert_false(retained[0].is_live())
  assert_false(returned_view.is_live())

  let mut escaped_hmac = false
  try {
    let _ = retained[0].hmac_sha256(key)
  } catch {
    @agentic_crypto_ffi.ViewEscaped(..) => escaped_hmac = true
    _ => ()
  }
  assert_true(escaped_hmac)

  let mut escaped_copy = false
  try {
    let _ = returned_view.to_owned_bytes()
  } catch {
    @agentic_crypto_ffi.ViewEscaped(..) => escaped_copy = true
    _ => ()
  }
  assert_true(escaped_copy)

  let mut escaped_len = false
  try {
    let _ = returned_view.checked_len()
  } catch {
    @agentic_crypto_ffi.ViewEscaped(..) => escaped_len = true
    _ => ()
  }
  assert_true(escaped_len)

  // Scope cleanup also runs cleanly when callback raises an error
  let escaped_on_err : Array[@agentic_crypto_ffi.BorrowedByteSlice] = []
  let mut callback_errored = false
  try {
    let _ = @agentic_crypto_ffi.with_borrowed_byte_slice(backing, 0, 5, v => {
      escaped_on_err.push(v)
      // trigger out-of-bounds byte_at error inside callback
      let _ = v.byte_at(99)
      ()
    })
  } catch {
    @agentic_crypto_ffi.OutOfBounds(..) => callback_errored = true
    _ => ()
  }
  assert_true(callback_errored)
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)
  assert_false(escaped_on_err[0].is_live())

  let _ = key.free()
  // Stale key inside scoped view must fail cleanly AND release the scope
  let mut stale_inside_scope = false
  try {
    let _ = key.hmac_sha256_slice(backing, 0, 5)
  } catch {
    @agentic_crypto_ffi.ForeignCallFailed(code~, ..) =>
      stale_inside_scope = code == @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE
    _ => ()
  }
  assert_true(stale_inside_scope)
  assert_eq(@agentic_crypto_ffi.active_scopes_count(), 0U)
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}
