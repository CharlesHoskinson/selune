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

///|
#borrow(out4)
extern "c" fn wb_ffi_vault_handle_read_u64_le4(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  out4 : FixedArray[UInt64],
  out4_len : Int,
) -> UInt64 = "moonbit_mbcrypto_vault_handle_read_u64_le4"

///|
test "wb: A7/D6 VaultHandle generation tampering and cross-curve forgery fail closed in C" {
  let d_arr = FixedArray::make(32, b'\x00')
  d_arr[31] = b'\x2a'
  let d = Bytes::from_array(d_arr)
  let r_arr = FixedArray::make(32, b'\x00')
  r_arr[31] = b'\x17'
  let r = Bytes::from_array(r_arr)
  let digest = Bytes::make(32, b'\x3c')

  let live_k1 = VaultHandleSecp256k1::alloc_from_bytes(d)
  assert_true(live_k1.is_live())

  // Whitebox-only C11 limb check verifies exact scalar & rejects mismatched length/curve
  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let ok_rd = unpack_status(
    wb_ffi_vault_handle_read_u64_le4(
      MBCRYPTO_CURVE_SECP256K1,
      live_k1.raw_token,
      live_k1.generation,
      limbs,
      limbs.length(),
    ),
  )
  assert_eq(ok_rd.code, MBCRYPTO_OK)
  assert_eq(limbs[0], 0x2aUL)
  wipe_u64_array(limbs)
  assert_eq(limbs[0], 0UL)
  let bad_limbs : FixedArray[UInt64] = FixedArray::make(2, 0UL)
  let bad_rd = unpack_status(
    wb_ffi_vault_handle_read_u64_le4(
      MBCRYPTO_CURVE_SECP256K1,
      live_k1.raw_token,
      live_k1.generation,
      bad_limbs,
      bad_limbs.length(),
    ),
  )
  assert_eq(bad_rd.code, MBCRYPTO_ERR_INVALID_LEN)
  let live_p256 = VaultHandleP256::alloc_from_bytes(d)
  let p_limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let p_rd = unpack_status(
    wb_ffi_vault_handle_read_u64_le4(
      MBCRYPTO_CURVE_P256,
      live_p256.raw_token,
      live_p256.generation,
      p_limbs,
      p_limbs.length(),
    ),
  )
  assert_eq(p_rd.code, MBCRYPTO_OK)
  assert_eq(p_limbs[0], 0x2aUL)
  wipe_u64_array(p_limbs)
  live_p256.wipe_and_free()

  // 1. Tampered/stale generation epoch on live token must fail closed without wiping slot
  let stale_gen_k1 : VaultHandleSecp256k1 = {
    raw_token: live_k1.raw_token,
    generation: live_k1.generation - 1UL,
  }
  assert_eq(stale_gen_k1.is_live(), false)
  let stale_sign_code = try {
    let _ = stale_gen_k1.sign_s_rfc6979_ct(r, digest)
    0U
  } catch {
    StatusError(code~, ..) => code
  }
  assert_eq(stale_sign_code, MBCRYPTO_ERR_STALE_HANDLE)
  let stale_wipe_code = try {
    stale_gen_k1.wipe_and_free()
    0U
  } catch {
    StatusError(code~, ..) => code
  }
  assert_eq(stale_wipe_code, MBCRYPTO_ERR_STALE_HANDLE)
  // Original live handle is still completely intact!
  assert_true(live_k1.is_live())

  // 2. Cross-curve token forgery (re-wrapping secp256k1 token+gen as P-256) fails closed in C
  let forged_p256 : VaultHandleP256 = {
    raw_token: live_k1.raw_token,
    generation: live_k1.generation,
  }
  assert_eq(forged_p256.is_live(), false)
  let cross_sign_detail = try {
    let _ = forged_p256.sign_s_rfc6979_ct(r, digest)
    0U
  } catch {
    StatusError(code~, detail~) => {
      assert_eq(code, MBCRYPTO_ERR_INVALID_HANDLE)
      detail
    }
  }
  assert_eq(cross_sign_detail, MBCRYPTO_DETAIL_INVALID_CURVE)
  let cross_wipe_detail = try {
    forged_p256.wipe_and_free()
    0U
  } catch {
    StatusError(code~, detail~) => {
      assert_eq(code, MBCRYPTO_ERR_INVALID_HANDLE)
      detail
    }
  }
  assert_eq(cross_wipe_detail, MBCRYPTO_DETAIL_INVALID_CURVE)
  assert_true(live_k1.is_live())

  // 3. Untyped general-domain raw FFI cannot read or wipe the vault handle
  let out4 : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let raw_read = unpack_status(ffi_secret_read_u64_le4(live_k1.raw_token, out4, 4))
  assert_eq(raw_read.code, MBCRYPTO_ERR_INVALID_HANDLE)
  let raw_wipe = unpack_status(ffi_secret_wipe_free(live_k1.raw_token))
  assert_eq(raw_wipe.code, MBCRYPTO_ERR_INVALID_HANDLE)
  assert_true(live_k1.is_live())

  live_k1.wipe_and_free()
  assert_eq(live_k1.is_live(), false)
  assert_eq(secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT), 0U)
}

///|
priv suberror WbCallbackBoom {
  CallbackFailed
}

///|
test "wb: ScopedSecretBuffer::wipe_free preserves live on non-terminal errors and clears only on terminal statuses" {
  // 1. Non-terminal statuses MUST preserve live == true so caller can retry
  let non_terminal : Array[CryptoStatus] = [
    { code: MBCRYPTO_ERR_INTERNAL, detail: MBCRYPTO_DETAIL_FORKED_CHILD },
    { code: MBCRYPTO_ERR_INTERNAL, detail: MBCRYPTO_DETAIL_ARENA_INIT_FAILED },
    { code: MBCRYPTO_ERR_INTERNAL, detail: MBCRYPTO_DETAIL_SHUTTING_DOWN },
    { code: MBCRYPTO_ERR_INVALID_HANDLE, detail: MBCRYPTO_DETAIL_DOMAIN_MISMATCH },
  ]
  for st in non_terminal {
    let b : ScopedSecretBuffer = { raw: 0UL, len: 32, mlocked: false, live: true }
    let mut caught_code = 0U
    let mut caught_detail = 0U
    try {
      b.wipe_free_with_status(st)
    } catch {
      StatusError(code~, detail~) => {
        caught_code = code
        caught_detail = detail
      }
    }
    assert_eq(caught_code, st.code)
    assert_eq(caught_detail, st.detail)
    assert_true(b.is_live())
  }

  // End-to-end C FFI check: invalid/forged handle returns INVALID_HANDLE (non-terminal) -> live preserved
  let forged_buf : ScopedSecretBuffer = {
    raw: 0x100000001UL,
    len: 32,
    mlocked: false,
    live: true,
  }
  let mut forged_code = 0U
  try {
    forged_buf.wipe_free()
  } catch {
    StatusError(code~, ..) => forged_code = code
  }
  assert_eq(forged_code, MBCRYPTO_ERR_INVALID_HANDLE)
  assert_true(forged_buf.is_live())

  // 2. Terminal statuses MUST clear live == false
  let b_ok : ScopedSecretBuffer = { raw: 0UL, len: 32, mlocked: false, live: true }
  b_ok.wipe_free_with_status({ code: MBCRYPTO_OK, detail: 0U })
  assert_false(b_ok.is_live())

  let b_stale : ScopedSecretBuffer = {
    raw: 0UL,
    len: 32,
    mlocked: false,
    live: true,
  }
  let mut stale_code = 0U
  try {
    b_stale.wipe_free_with_status({ code: MBCRYPTO_ERR_STALE_HANDLE, detail: 6U })
  } catch {
    StatusError(code~, ..) => stale_code = code
  }
  assert_eq(stale_code, MBCRYPTO_ERR_STALE_HANDLE)
  assert_false(b_stale.is_live())

  let b_wvf : ScopedSecretBuffer = {
    raw: 0UL,
    len: 32,
    mlocked: false,
    live: true,
  }
  let mut wvf_code = 0U
  let mut wvf_detail = 0U
  try {
    b_wvf.wipe_free_with_status({
      code: MBCRYPTO_ERR_INTERNAL,
      detail: MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED,
    })
  } catch {
    StatusError(code~, detail~) => {
      wvf_code = code
      wvf_detail = detail
    }
  }
  assert_eq(wvf_code, MBCRYPTO_ERR_INTERNAL)
  assert_eq(wvf_detail, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED)
  assert_false(b_wvf.is_live())
}

///|
test "wb: WIPE_VERIFY_FAILED is never silently swallowed on Ok or Err paths" {
  let wvf : CryptoError = StatusError(
    code=MBCRYPTO_ERR_INTERNAL,
    detail=MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED,
  )
  let other_wipe : CryptoError = StatusError(
    code=MBCRYPTO_ERR_INTERNAL,
    detail=MBCRYPTO_DETAIL_FORKED_CHILD,
  )
  let load_err : CryptoError = StatusError(
    code=MBCRYPTO_ERR_INVALID_LEN,
    detail=19U,
  )

  // 1. resolve_scoped_outcome on Err(callback_err) + Some(WIPE_VERIFY_FAILED) raises WIPE_VERIFY_FAILED
  let mut saw_wvf_on_err = false
  try {
    let _ : Int = resolve_scoped_outcome(Err(CallbackFailed), Some(wvf))
  } catch {
    StatusError(code~, detail~) =>
      saw_wvf_on_err = code == MBCRYPTO_ERR_INTERNAL &&
        detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
    _ => fail("expected StatusError(WIPE_VERIFY_FAILED)")
  }
  assert_true(saw_wvf_on_err)

  // 2. resolve_scoped_outcome on Ok(val) + Some(WIPE_VERIFY_FAILED) raises WIPE_VERIFY_FAILED
  let mut saw_wvf_on_ok = false
  try {
    let _ : Int = resolve_scoped_outcome(Ok(42), Some(wvf))
  } catch {
    StatusError(code~, detail~) =>
      saw_wvf_on_ok = code == MBCRYPTO_ERR_INTERNAL &&
        detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
    _ => fail("expected StatusError(WIPE_VERIFY_FAILED)")
  }
  assert_true(saw_wvf_on_ok)

  // 3. resolve_scoped_outcome on Err(callback_err) + non-wipe-verify error preserves callback_err
  let mut saw_cb_err = false
  try {
    let _ : Int = resolve_scoped_outcome(Err(CallbackFailed), Some(other_wipe))
  } catch {
    CallbackFailed => saw_cb_err = true
    _ => fail("expected CallbackFailed")
  }
  assert_true(saw_cb_err)

  // 4. resolve_scoped_crypto_outcome on Err(load_err) + Some(WIPE_VERIFY_FAILED) raises WIPE_VERIFY_FAILED
  let mut saw_crypto_wvf = false
  try {
    let _ : Int = resolve_scoped_crypto_outcome(Err(load_err), Some(wvf))
  } catch {
    StatusError(code~, detail~) =>
      saw_crypto_wvf = code == MBCRYPTO_ERR_INTERNAL &&
        detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
  }
  assert_true(saw_crypto_wvf)

  // 5. resolve_load_and_wipe_error surfaces WIPE_VERIFY_FAILED over load_err
  assert_eq(resolve_load_and_wipe_error(load_err, Some(wvf)), wvf)
  assert_eq(resolve_load_and_wipe_error(load_err, Some(other_wipe)), load_err)
  assert_eq(resolve_load_and_wipe_error(load_err, None), load_err)
}

///|
test "wb: R1-01-T BIP-340 PUBKEY_MISMATCH unconditionally zeroes pre-poisoned 64-byte output buffer" {
  let d_arr = FixedArray::make(32, b'\x00')
  d_arr[31] = b'\x03'
  let d = Bytes::from_array(d_arr)
  let msg = Bytes::make(32, b'\x00')
  let aux = Bytes::make(32, b'\x00')
  let wrong_pk = Bytes::make(32, b'\x11')

  // 1. VaultHandleSecp256k1 raw FFI entry point zeroes pre-poisoned 0xEE output buffer on PUBKEY_MISMATCH
  let h = VaultHandleSecp256k1::alloc_from_bytes(d)
  let out_sig : FixedArray[Byte] = FixedArray::make(64, b'\xee')
  let st = unpack_status(
    ffi_vault_handle_sign_schnorr_bip340_ct(
      h.raw_token,
      h.generation,
      msg,
      msg.length(),
      aux,
      aux.length(),
      wrong_pk,
      wrong_pk.length(),
      out_sig,
      out_sig.length(),
    ),
  )
  assert_eq(st.code, MBCRYPTO_ERR_INTERNAL)
  assert_eq(st.detail, MBCRYPTO_DETAIL_PUBKEY_MISMATCH)
  for i = 0; i < 64; i = i + 1 {
    assert_eq(out_sig[i], b'\x00')
  }
  h.wipe_and_free()

  // 2. General-domain ScopedSecretBuffer raw FFI entry point also zeroes pre-poisoned output on PUBKEY_MISMATCH
  let sb = ScopedSecretBuffer::from_bytes_strict(d)
  let out_sig2 : FixedArray[Byte] = FixedArray::make(64, b'\xdd')
  let st2 = unpack_status(
    ffi_schnorr_sign_bip340_ct(
      sb.raw,
      msg,
      msg.length(),
      aux,
      aux.length(),
      wrong_pk,
      wrong_pk.length(),
      out_sig2,
      out_sig2.length(),
    ),
  )
  assert_eq(st2.code, MBCRYPTO_ERR_INTERNAL)
  assert_eq(st2.detail, MBCRYPTO_DETAIL_PUBKEY_MISMATCH)
  for i = 0; i < 64; i = i + 1 {
    assert_eq(out_sig2[i], b'\x00')
  }
  sb.wipe_free()
  assert_eq(secret_arena_active_count(), 0U)
}
