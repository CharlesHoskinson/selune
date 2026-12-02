// Blackbox tests for curve- & generation-tagged opaque `VaultHandleSecp256k1`
// and `VaultHandleP256` (`A7`, `D6`) plus `mbcrypto.c` build stamp (`B6.6`).

///|
fn vh_test_scalar(lsb : Byte) -> Bytes {
  let arr = FixedArray::make(32, b'\x00')
  arr[31] = lsb
  Bytes::from_array(arr)
}

///|
fn vh_test_hex32(hex : String) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    let hi = vh_hex_nibble(hex.code_unit_at(i * 2).to_int())
    let lo = vh_hex_nibble(hex.code_unit_at(i * 2 + 1).to_int())
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn vh_hex_nibble(cu : Int) -> Int {
  if cu >= 0x30 && cu <= 0x39 {
    cu - 0x30
  } else if cu >= 0x61 && cu <= 0x66 {
    cu - 0x61 + 10
  } else {
    cu - 0x41 + 10
  }
}

///|
test "a7_d6: VaultHandleSecp256k1 lifecycle, sign, derive_k, read, wipe, stale rejection" {
  let d = vh_test_scalar(b'\x07')
  // Exact ([k]G).x mod n for secp256k1 d=7, digest=0x5a*32 (RFC 6979 retry 0)
  let r = vh_test_hex32(
    "84225b41c3b82a775528ac7bea626cbe33e57eb4fe498a9b7400682757273450",
  )
  let bad_r = vh_test_scalar(b'\x13')
  let digest = Bytes::make(32, b'\x5a')
  let bad_digest = Bytes::make(32, b'\x5b')

  let ep_before = @agentic_crypto_ffi.global_gen_epoch()
  let h1 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d)
  let h2 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(vh_test_scalar(b'\x09'))
  assert_true(h1.generation() > ep_before)
  assert_true(h2.generation() > h1.generation())
  assert_true(h1.is_live())
  assert_true(h2.is_live())
  assert_eq(@agentic_crypto_ffi.secret_arena_domain_active_count(@agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT), 2U)

  // Constant-time RFC 6979 signing matches explicit bound derive_k + sign_scalar_ct
  let res_oneshot = h1.sign_s_rfc6979_ct(r, digest)
  assert_eq(res_oneshot.s_bytes.length(), 32)
  let kh = h1.derive_rfc6979_k_strict(digest)
  assert_true(kh.is_live())
  assert_true(kh.generation() > h2.generation())
  // R1-H7a / F-03: digest mismatch rejected before consuming k
  let dig_mismatch_code = try {
    let _ = h1.sign_scalar_ct(kh, r, bad_digest)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(dig_mismatch_code, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  let res_split = h1.sign_scalar_ct(kh, r, digest)
  assert_eq(res_split.s_bytes, res_oneshot.s_bytes)
  assert_eq(res_split.was_high_s, res_oneshot.was_high_s)
  // R1-H7a / F-03: second use of bound k rejected fail-closed
  let second_use_code = try {
    let _ = h1.sign_scalar_ct(kh, r, digest)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(second_use_code, @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE)
  kh.wipe_and_free()
  assert_eq(kh.is_live(), false)

  // R1-H7a / F-03: mismatched caller-supplied r rejected by in-vault [k]G check
  let kh_bad_r = h1.derive_rfc6979_k_strict(digest)
  let bad_r_code = try {
    let _ = h1.sign_scalar_ct(kh_bad_r, bad_r, digest)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(bad_r_code, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  kh_bad_r.wipe_and_free()

  // V032-H-014 / C04-R01: VaultHandleSecp256k1::sign_s_rfc6979_ct rejects forged r
  let oneshot_bad_r = try {
    let _ = h1.sign_s_rfc6979_ct(bad_r, digest)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => {
      assert_eq(detail, @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_SECRET)
      code
    }
  }
  assert_eq(oneshot_bad_r, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  // V032-H-005: VaultHandleSecp256k1::sign_s_rfc6979_ct rejects retry_idx > 16
  let oneshot_retry_over = try {
    let _ = h1.sign_s_rfc6979_ct(r, digest, retry_idx=17U)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => {
      assert_eq(detail, @agentic_crypto_ffi.MBCRYPTO_DETAIL_RETRY_LIMIT)
      code
    }
  }
  assert_eq(oneshot_retry_over, @agentic_crypto_ffi.MBCRYPTO_ERR_OUT_OF_BOUNDS)

  // Wipe and free retires the handle; subsequent sign / double-free fail closed
  h1.wipe_and_free()
  assert_eq(h1.is_live(), false)
  let sign_after_wipe = try {
    let _ = h1.sign_s_rfc6979_ct(r, digest)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(sign_after_wipe, @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE)
  let double_free = try {
    h1.wipe_and_free()
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(double_free, @agentic_crypto_ffi.MBCRYPTO_ERR_STALE_HANDLE)

  h2.wipe_and_free()
  assert_eq(@agentic_crypto_ffi.secret_arena_domain_active_count(@agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT), 0U)
}

///|
test "a7_d6: VaultHandleP256 lifecycle and invalid scalar rejection" {
  let d = vh_test_scalar(b'\x11')
  // Exact ([k]G).x mod n for P-256 d=0x11, digest=0xa5*32 (RFC 6979 retry 0)
  let r = vh_test_hex32(
    "32b50c346ac0361b703fef24165155f133e73590eb8497b3dbc1cf107bae2a08",
  )
  let digest = Bytes::make(32, b'\xa5')

  let hp = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(d)
  assert_true(hp.is_live())
  assert_true(hp.generation() > 0UL)
  let res = hp.sign_s_rfc6979_ct(r, digest)
  assert_eq(res.s_bytes.length(), 32)
  let kp = hp.derive_rfc6979_k_strict(digest)
  let res2 = hp.sign_scalar_ct(kp, r, digest)
  assert_eq(res2, res)
  kp.wipe_and_free()
  hp.wipe_and_free()
  assert_eq(hp.is_live(), false)

  // Reject zero scalar and scalar >= n on both curves
  let zero32 = Bytes::make(32, b'\x00')
  let max32 = Bytes::make(32, b'\xff')
  let k1_zero = try {
    let _ = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(zero32)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(k1_zero, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  let p256_max = try {
    let _ = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(max32)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(p256_max, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  let short_err = try {
    let _ = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(Bytes::make(31, b'\x01'))
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, ..) => code
  }
  assert_eq(short_err, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  assert_eq(@agentic_crypto_ffi.secret_arena_domain_active_count(@agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT), 0U)
}

///|
test "b6_6: mbcrypto_c_source_sha256 and sf_mbcrypto_build_fingerprint verify live source" {
  let sha = @agentic_crypto_ffi.mbcrypto_c_source_sha256()
  let fp = @agentic_crypto_ffi.sf_mbcrypto_build_fingerprint()
  assert_eq(sha.length(), 64)
  assert_true(fp.has_prefix("mbcrypto-v1:abi=1:sha256="))
  assert_true(fp.contains(sha))

  // Verify live mbcrypto.c on disk matches compiled-in stamp
  let verified = @agentic_crypto_ffi.verify_mbcrypto_source_sha256("csrc/mbcrypto.c")
  assert_eq(verified, sha)

  // Negative control: mismatched file on disk (mbcrypto.h != mbcrypto.c) fails closed
  let mismatch_detail = try {
    let _ = @agentic_crypto_ffi.verify_mbcrypto_source_sha256("csrc/mbcrypto.h")
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => {
      assert_eq(code, @agentic_crypto_ffi.MBCRYPTO_ERR_INTERNAL)
      detail
    }
  }
  assert_eq(mismatch_detail, @agentic_crypto_ffi.MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH)
}

///|
test "r1_01_a1_02: VaultHandleSecp256k1 handle-only BIP-340 Schnorr and in-vault pubkey+fp derivation" {
  // BIP-340 Vector 0: d = 3, aux = 0^32, msg = 0^32
  let d0 = vh_test_scalar(b'\x03')
  let msg0 = Bytes::make(32, b'\x00')
  let aux0 = Bytes::make(32, b'\x00')
  let want_pk0 = vh_test_hex32(
    "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
  )
  let want_r0 = vh_test_hex32(
    "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca8215",
  )
  let want_s0 = vh_test_hex32(
    "25f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
  )

  let h = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d0)
  let pub_fp = h.derive_pub_and_fp_ct()
  let pub_comp = pub_fp.pubkey
  let fp = pub_fp.fingerprint
  assert_eq(pub_comp.length(), 33)
  assert_eq(fp.length(), 32)
  // x-coordinate of compressed SEC1 pubkey matches BIP-340 Vector 0 x-only pk
  for i = 0; i < 32; i = i + 1 {
    assert_eq(pub_comp[1 + i], want_pk0[i])
  }

  let sig0_res = h.sign_schnorr_bip340_ct(msg0, aux0, want_pk0)
  let sig0 = sig0_res.sig64
  assert_eq(sig0.length(), 64)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(sig0[i], want_r0[i])
    assert_eq(sig0[32 + i], want_s0[i])
  }

  // Mismatched expected_pub_xonly32 fails closed with MBCRYPTO_DETAIL_PUBKEY_MISMATCH
  let bad_pk = Bytes::make(32, b'\x11')
  let bad_detail = try {
    let _ = h.sign_schnorr_bip340_ct(msg0, aux0, bad_pk)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => {
      assert_eq(code, @agentic_crypto_ffi.MBCRYPTO_ERR_INTERNAL)
      detail
    }
  }
  assert_eq(bad_detail, @agentic_crypto_ffi.MBCRYPTO_DETAIL_PUBKEY_MISMATCH)
  h.wipe_and_free()

  // P-256 in-vault derive_pub_and_fp_ct
  let hp = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(vh_test_scalar(b'\x11'))
  let p2_pub_fp = hp.derive_pub_and_fp_ct()
  let p2_pub = p2_pub_fp.pubkey
  let p2_fp = p2_pub_fp.fingerprint
  assert_eq(p2_pub.length(), 33)
  assert_true(p2_pub[0] == b'\x02' || p2_pub[0] == b'\x03')
  assert_eq(p2_fp.length(), 32)
  hp.wipe_and_free()
  assert_eq(
    @agentic_crypto_ffi.secret_arena_domain_active_count(
      @agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT,
    ),
    0U,
  )
}

///|
test "sf02_regression: two-call chosen-r (r=1, r=2, same z & retry_idx) rejected on both VaultHandleSecp256k1 and VaultHandleP256 while valid r passes" {
  let r_one = vh_test_scalar(b'\x01')
  let r_two = vh_test_scalar(b'\x02')

  // 1. secp256k1: d = 7, z = 0x5a*32, retry_idx = 0
  let k1_d = vh_test_scalar(b'\x07')
  let k1_z = Bytes::make(32, b'\x5a')
  let k1_valid_r = vh_test_hex32(
    "84225b41c3b82a775528ac7bea626cbe33e57eb4fe498a9b7400682757273450",
  )
  let hk1 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(k1_d)
  let k1_call1 = try {
    let _ = hk1.sign_s_rfc6979_ct(r_one, k1_z, retry_idx=0U)
    (0U, 0U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => (code, detail)
  }
  assert_eq(k1_call1.0, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  assert_eq(k1_call1.1, @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_SECRET)
  let k1_call2 = try {
    let _ = hk1.sign_s_rfc6979_ct(r_two, k1_z, retry_idx=0U)
    (0U, 0U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => (code, detail)
  }
  assert_eq(k1_call2.0, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  assert_eq(k1_call2.1, @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_SECRET)
  let k1_ok = hk1.sign_s_rfc6979_ct(k1_valid_r, k1_z, retry_idx=0U)
  assert_eq(k1_ok.s_bytes.length(), 32)
  hk1.wipe_and_free()

  // 2. P-256: d = 0x11, z = 0xa5*32, retry_idx = 0
  let p2_d = vh_test_scalar(b'\x11')
  let p2_z = Bytes::make(32, b'\xa5')
  let p2_valid_r = vh_test_hex32(
    "32b50c346ac0361b703fef24165155f133e73590eb8497b3dbc1cf107bae2a08",
  )
  let hp2 = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(p2_d)
  let p2_call1 = try {
    let _ = hp2.sign_s_rfc6979_ct(r_one, p2_z, retry_idx=0U)
    (0U, 0U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => (code, detail)
  }
  assert_eq(p2_call1.0, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  assert_eq(p2_call1.1, @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_SECRET)
  let p2_call2 = try {
    let _ = hp2.sign_s_rfc6979_ct(r_two, p2_z, retry_idx=0U)
    (0U, 0U)
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => (code, detail)
  }
  assert_eq(p2_call2.0, @agentic_crypto_ffi.MBCRYPTO_ERR_INVALID_LEN)
  assert_eq(p2_call2.1, @agentic_crypto_ffi.MBCRYPTO_DETAIL_INVALID_SECRET)
  let p2_ok = hp2.sign_s_rfc6979_ct(p2_valid_r, p2_z, retry_idx=0U)
  assert_eq(p2_ok.s_bytes.length(), 32)
  hp2.wipe_and_free()

  assert_eq(
    @agentic_crypto_ffi.secret_arena_domain_active_count(
      @agentic_crypto_ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT,
    ),
    0U,
  )
}
