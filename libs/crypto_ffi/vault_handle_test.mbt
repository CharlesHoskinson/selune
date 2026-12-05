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
fn vh_test_hex_bytes(hex : String) -> Bytes {
  let n = hex.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = vh_hex_nibble(hex.code_unit_at(i * 2).to_int())
    let lo = vh_hex_nibble(hex.code_unit_at(i * 2 + 1).to_int())
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Independent reference computation of the public-key-only fingerprint (`A1-02`):
/// `SHA-256("selune:pubkey-fp:v1\0" (20B) || be32(curve_id) (4B) || pub_compressed33 (33B))`.
fn vh_expected_pubkey_fp(curve_id : UInt, pub_comp33 : Bytes) -> Bytes {
  let domain = b"selune:pubkey-fp:v1\x00"
  let buf = FixedArray::make(20 + 4 + 33, b'\x00')
  for i = 0; i < 20; i = i + 1 {
    buf[i] = domain[i]
  }
  buf[20] = ((curve_id >> 24) & 0xFFU).to_byte()
  buf[21] = ((curve_id >> 16) & 0xFFU).to_byte()
  buf[22] = ((curve_id >> 8) & 0xFFU).to_byte()
  buf[23] = (curve_id & 0xFFU).to_byte()
  for i = 0; i < 33; i = i + 1 {
    buf[24 + i] = pub_comp33[i]
  }
  Bytes::from_array(@crypto.sha256(buf))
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
test "r1_01_a1_02: VaultHandleSecp256k1 official BIP-340 vectors 0-3, variable-length msgs, and public-key-only pubkey+fp derivation" {
  // Official BIP-340 Vector 0: d = 3 (even P.y), aux = 0^32, msg = 0^32
  let d0 = vh_test_scalar(b'\x03')
  let msg0 = Bytes::make(32, b'\x00')
  let aux0 = Bytes::make(32, b'\x00')
  let want_pk0 = vh_test_hex32(
    "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
  )
  let want_sig0 = vh_test_hex_bytes(
    "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
  )

  // Official BIP-340 Vector 1: even P.y (0x02 compressed prefix) + nonzero aux = 1
  let d1 = vh_test_hex32(
    "b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef",
  )
  let msg1 = vh_test_hex32(
    "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
  )
  let aux1 = vh_test_scalar(b'\x01')
  let want_pk1 = vh_test_hex32(
    "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
  )
  let want_sig1 = vh_test_hex_bytes(
    "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
  )

  // Official BIP-340 Vector 2: odd R.y (exercises branchless k negation) + explicit nonzero aux
  let d2 = vh_test_hex32(
    "c90fdaa22168c234c4c6628b80dc1cd129024e088a67cc74020bbea63b14e5c9",
  )
  let msg2 = vh_test_hex32(
    "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
  )
  let aux2 = vh_test_hex32(
    "c87aa53824b4d7ae2eb035a2b5bbbccc080e76cdc6d1692c4b0b62d798e6d906",
  )
  let want_pk2 = vh_test_hex32(
    "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8",
  )
  let want_sig2 = vh_test_hex_bytes(
    "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7",
  )

  // Official BIP-340 Vector 3: odd P.y (0x03 compressed prefix, exercises branchless d negation),
  // all-0xFF aux_rand & all-0xFF message
  let d3 = vh_test_hex32(
    "0b432b2677937381aef05bb02a66ecd012773062cf3fa2549e44f58ed2401710",
  )
  let msg3 = Bytes::make(32, b'\xff')
  let aux3 = Bytes::make(32, b'\xff')
  let want_pk3 = vh_test_hex32(
    "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
  )
  let want_sig3 = vh_test_hex_bytes(
    "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
  )

  let h0 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d0)
  let h1 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d1)
  let h2 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d2)
  let h3 = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d3)

  // A1-02 / A1-02-T: verify exact secp256k1 compressed pubkey bytes (including pub_comp[0]),
  // deterministic public-key-only SHA-256 fingerprint, and distinctness across keys.
  let pub_fp0 = h0.derive_pub_and_fp_ct()
  let pub_fp0_repeat = h0.derive_pub_and_fp_ct()
  let pub_comp0 = pub_fp0.pubkey
  let fp0 = pub_fp0.fingerprint
  assert_eq(pub_comp0.length(), 33)
  assert_eq(pub_comp0[0], b'\x02')
  assert_eq(fp0.length(), 32)
  assert_eq(fp0, pub_fp0_repeat.fingerprint)
  assert_eq(pub_comp0, pub_fp0_repeat.pubkey)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(pub_comp0[1 + i], want_pk0[i])
  }
  assert_eq(
    fp0,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_SECP256K1, pub_comp0),
  )

  let pub_fp1 = h1.derive_pub_and_fp_ct()
  let pub_comp1 = pub_fp1.pubkey
  let fp1 = pub_fp1.fingerprint
  assert_eq(pub_comp1.length(), 33)
  assert_eq(pub_comp1[0], b'\x02') // Vector 1 has even P.y -> 0x02 compressed SEC1 prefix
  for i = 0; i < 32; i = i + 1 {
    assert_eq(pub_comp1[1 + i], want_pk1[i])
  }
  assert_eq(
    fp1,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_SECP256K1, pub_comp1),
  )
  assert_true(fp0 != fp1)

  let pub_fp2 = h2.derive_pub_and_fp_ct()
  let pub_comp2 = pub_fp2.pubkey
  let fp2 = pub_fp2.fingerprint
  assert_eq(pub_comp2.length(), 33)
  assert_eq(pub_comp2[0], b'\x02') // Vector 2 has even P.y -> 0x02 compressed SEC1 prefix
  for i = 0; i < 32; i = i + 1 {
    assert_eq(pub_comp2[1 + i], want_pk2[i])
  }
  assert_eq(
    fp2,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_SECP256K1, pub_comp2),
  )
  assert_true(fp2 != fp0 && fp2 != fp1)

  let pub_fp3 = h3.derive_pub_and_fp_ct()
  let pub_comp3 = pub_fp3.pubkey
  let fp3 = pub_fp3.fingerprint
  assert_eq(pub_comp3.length(), 33)
  assert_eq(pub_comp3[0], b'\x03') // Vector 3 has odd P.y -> 0x03 compressed SEC1 prefix (exercises d negation)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(pub_comp3[1 + i], want_pk3[i])
  }
  assert_eq(
    fp3,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_SECP256K1, pub_comp3),
  )
  assert_true(fp3 != fp0 && fp3 != fp1 && fp3 != fp2)

  // R1-01-T: exact official BIP-340 vectors 0, 1, 2, 3
  assert_eq(h0.sign_schnorr_bip340_ct(msg0, aux0, want_pk0).sig64, want_sig0)
  assert_eq(h1.sign_schnorr_bip340_ct(msg1, aux1, want_pk1).sig64, want_sig1)
  assert_eq(h2.sign_schnorr_bip340_ct(msg2, aux2, want_pk2).sig64, want_sig2)
  assert_eq(h3.sign_schnorr_bip340_ct(msg3, aux3, want_pk3).sig64, want_sig3)

  // R1-01-T: official BIP-340 variable-length KAT vectors 15, 16, 17, 18 from
  // `bip-0340/test-vectors.csv` (0B, 1B, 17B, 100B exact 64-byte signatures)
  let d_var = vh_test_hex32(
    "0340034003400340034003400340034003400340034003400340034003400340",
  )
  let pk_var = vh_test_hex32(
    "778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117",
  )
  let h_var = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d_var)
  let var_pub_fp = h_var.derive_pub_and_fp_ct()
  assert_eq(var_pub_fp.pubkey[0], b'\x02')
  for i = 0; i < 32; i = i + 1 {
    assert_eq(var_pub_fp.pubkey[1 + i], pk_var[i])
  }
  let msg_v15_0 = b""
  let msg_v16_1 = vh_test_hex_bytes("11")
  let msg_v17_17 = vh_test_hex_bytes("0102030405060708090a0b0c0d0e0f1011")
  let msg_v18_100 = Bytes::make(100, b'\x99')
  let want_sig15 = vh_test_hex_bytes(
    "71535db165ecd9fbbc046e5ffaea61186bb6ad436732fccc25291a55895464cf6069ce26bf03466228f19a3a62db8a649f2d560fac652827d1af0574e427ab63",
  )
  let want_sig16 = vh_test_hex_bytes(
    "08a20a0afef64124649232e0693c583ab1b9934ae63b4c3511f3ae1134c6a303ea3173bfea6683bd101fa5aa5dbc1996fe7cacfc5a577d33ec14564cec2bacbf",
  )
  let want_sig17 = vh_test_hex_bytes(
    "5130f39a4059b43bc7cac09a19ece52b5d8699d1a71e3c52da9afdb6b50ac370c4a482b77bf960f8681540e25b6771ece1e5a37fd80e5a51897c5566a97ea5a5",
  )
  let want_sig18 = vh_test_hex_bytes(
    "403b12b0d8555a344175ea7ec746566303321e5dbfa8be6f091635163eca79a8585ed3e3170807e7c03b720fc54c7b23897fcba0e9d0b4a06894cfd249f22367",
  )
  assert_eq(h_var.sign_schnorr_bip340_ct(msg_v15_0, aux0, pk_var).sig64, want_sig15)
  assert_eq(h_var.sign_schnorr_bip340_ct(msg_v16_1, aux0, pk_var).sig64, want_sig16)
  assert_eq(h_var.sign_schnorr_bip340_ct(msg_v17_17, aux0, pk_var).sig64, want_sig17)
  assert_eq(h_var.sign_schnorr_bip340_ct(msg_v18_100, aux0, pk_var).sig64, want_sig18)
  h_var.wipe_and_free()

  // R1-01-T: variable-length messages (0B empty, 1B, 12B short, 17B, 32B, 200B multi-block)
  // under odd-Y key negation (d = n - 1 -> P = -G has odd y, x-only pk = G.x)
  // verified against exact independently-verified 64-byte BIP-340 KATs
  // (also verified via `verify_schnorr_secp256k1` in `libs/crypto_ecdsa/sign_native_wbtest.mbt`)
  let d_odd_neg_g = vh_test_hex32(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
  )
  let pk_g_xonly = vh_test_hex32(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let h_odd = @agentic_crypto_ffi.VaultHandleSecp256k1::alloc_from_bytes(d_odd_neg_g)
  let odd_pub_fp = h_odd.derive_pub_and_fp_ct()
  assert_eq(odd_pub_fp.pubkey[0], b'\x03')
  for i = 0; i < 32; i = i + 1 {
    assert_eq(odd_pub_fp.pubkey[1 + i], pk_g_xonly[i])
  }
  let msg_empty = b""
  let msg_1 = vh_test_hex_bytes("11")
  let msg_short = b"hello bip340"
  let msg_17 = vh_test_hex_bytes("0102030405060708090a0b0c0d0e0f1011")
  let msg_32 = msg1
  let msg_200 = Bytes::make(200, b'\x5a')
  let want_odd_empty = vh_test_hex_bytes(
    "54986e09bbd5ee8730ce6dfd65f6647c2a3b14843dc731c3c76c283c032fed8bd6b6e0d8b0dfb20513cc7ecd02e072309f0f7b261fc97bd7c7953c9c9f8e241e",
  )
  let want_odd_1 = vh_test_hex_bytes(
    "8b9eeeea587c4ead2b80ca4abc0313405945bf8d805db9c1920e807a1bb38ef459b3589ccc45908defcde213a2fb1c57061c9eb9431e7ac74a2d2f16dafee2ab",
  )
  let want_odd_short = vh_test_hex_bytes(
    "9c419f3db3a992682fd3eb2152e5843015cc230d808256f39bce334c86bb8aad01176a14de50cf231aaa2d603bff96b5bc8c1c07d2dba42ce121f9109d821a1d",
  )
  let want_odd_17 = vh_test_hex_bytes(
    "484f043bb7aae050341b84e48fef3579ca71bd87b38d81c66eb977eb5b2f8abafaaea9d1884185e6ccc2cb13d461d3bdebdf65b4c2dc8c437304ab4864a301db",
  )
  let want_odd_32 = vh_test_hex_bytes(
    "959a2d72f08f50c4be0fbee0f890d5752d14ff998dc0b7354964d1691b2b73456e200057171144d55c25d6f591855e4c63a97f0965fd14fd56acfca7f4f91d0b",
  )
  let want_odd_200 = vh_test_hex_bytes(
    "ccf0d7d4694ee4c78f2504bb7750db2bc7ddedd753448b62188e0bd9b154f4feb7bea09d664d1bf0a61afc529b2f1d55ac04e0786d5554c38c8c5579fbb94c21",
  )
  let sig_empty = h_odd.sign_schnorr_bip340_ct(msg_empty, aux1, pk_g_xonly).sig64
  let sig_empty_rep = h_odd.sign_schnorr_bip340_ct(msg_empty, aux1, pk_g_xonly).sig64
  let sig_1 = h_odd.sign_schnorr_bip340_ct(msg_1, aux1, pk_g_xonly).sig64
  let sig_short = h_odd.sign_schnorr_bip340_ct(msg_short, aux1, pk_g_xonly).sig64
  let sig_17 = h_odd.sign_schnorr_bip340_ct(msg_17, aux2, pk_g_xonly).sig64
  let sig_32 = h_odd.sign_schnorr_bip340_ct(msg_32, aux2, pk_g_xonly).sig64
  let sig_200 = h_odd.sign_schnorr_bip340_ct(msg_200, aux2, pk_g_xonly).sig64
  assert_eq(sig_empty, want_odd_empty)
  assert_eq(sig_empty, sig_empty_rep)
  assert_eq(sig_1, want_odd_1)
  assert_eq(sig_short, want_odd_short)
  assert_eq(sig_17, want_odd_17)
  assert_eq(sig_32, want_odd_32)
  assert_eq(sig_200, want_odd_200)

  // Mismatched expected_pub_xonly32 fails closed with MBCRYPTO_DETAIL_PUBKEY_MISMATCH
  // (exact 64-byte all-zero output buffer verification also asserted in whitebox FFI test)
  let bad_pk = Bytes::make(32, b'\x11')
  let bad_detail = try {
    let _ = h0.sign_schnorr_bip340_ct(msg0, aux0, bad_pk)
    0U
  } catch {
    @agentic_crypto_ffi.StatusError(code~, detail~) => {
      assert_eq(code, @agentic_crypto_ffi.MBCRYPTO_ERR_INTERNAL)
      detail
    }
  }
  assert_eq(bad_detail, @agentic_crypto_ffi.MBCRYPTO_DETAIL_PUBKEY_MISMATCH)
  h_odd.wipe_and_free()
  h0.wipe_and_free()
  h1.wipe_and_free()
  h2.wipe_and_free()
  h3.wipe_and_free()

  // A1-02 / A1-02-T: P-256 in-vault derive_pub_and_fp_ct against known RFC 6979 A.2.5
  // compressed SEC1 key AND NIST P-256 generator G (d = 1), plus cross-curve distinctness
  // for the identical scalar d = 3 across secp256k1 vs P-256.
  let d_p2_rfc = vh_test_hex32(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let want_p2_rfc_pub = vh_test_hex_bytes(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let d_p2_one = vh_test_scalar(b'\x01')
  let want_p2_one_pub = vh_test_hex_bytes(
    "036b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
  )
  let hp_rfc = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(d_p2_rfc)
  let hp_one = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(d_p2_one)
  let hp_d0 = @agentic_crypto_ffi.VaultHandleP256::alloc_from_bytes(d0)

  let p2_rfc_res = hp_rfc.derive_pub_and_fp_ct()
  let p2_rfc_rep = hp_rfc.derive_pub_and_fp_ct()
  assert_eq(p2_rfc_res.pubkey.length(), 33)
  assert_eq(p2_rfc_res.pubkey[0], b'\x03')
  assert_eq(p2_rfc_res.pubkey, want_p2_rfc_pub)
  assert_eq(p2_rfc_res.fingerprint.length(), 32)
  assert_eq(p2_rfc_res.fingerprint, p2_rfc_rep.fingerprint)
  assert_eq(
    p2_rfc_res.fingerprint,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_P256, want_p2_rfc_pub),
  )

  let p2_one_res = hp_one.derive_pub_and_fp_ct()
  assert_eq(p2_one_res.pubkey.length(), 33)
  assert_eq(p2_one_res.pubkey[0], b'\x03')
  assert_eq(p2_one_res.pubkey, want_p2_one_pub)
  assert_eq(
    p2_one_res.fingerprint,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_P256, want_p2_one_pub),
  )
  // Distinct fingerprints across different P-256 keys
  assert_true(p2_rfc_res.fingerprint != p2_one_res.fingerprint)

  // Distinct fingerprints across curves for the SAME scalar d0 = 3 (secp256k1 vs P-256)
  let p2_d0_res = hp_d0.derive_pub_and_fp_ct()
  assert_eq(
    p2_d0_res.fingerprint,
    vh_expected_pubkey_fp(@agentic_crypto_ffi.MBCRYPTO_CURVE_P256, p2_d0_res.pubkey),
  )
  assert_true(p2_d0_res.fingerprint != fp0)
  assert_true(p2_d0_res.fingerprint != p2_rfc_res.fingerprint)

  hp_rfc.wipe_and_free()
  hp_one.wipe_and_free()
  hp_d0.wipe_and_free()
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
