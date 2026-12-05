///|
/// Whitebox tests for Cardano CIP-49 BIP-340 Schnorr (`verify_schnorr_secp256k1` /
/// `verifySchnorrSecp256k1Signature`), native-only hardened BIP-340 deterministic signing,
/// managed-target signing policy rejection, and SEC 1 / Ethereum `ecrecover` on `secp256k1`.

///|
test "bip340 tag hashes match sha256 of tag strings" {
  assert_eq(k_bip340_tag_challenge, @codec.sha256_bytes(b"BIP0340/challenge"))
  assert_eq(k_bip340_tag_aux, @codec.sha256_bytes(b"BIP0340/aux"))
  assert_eq(k_bip340_tag_nonce, @codec.sha256_bytes(b"BIP0340/nonce"))
}

///|
test "bip340 private wipeable tagged nonce hash matches codec Sha256Hasher across message lengths" {
  let t_bytes = must_hex(
    "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  )
  let p_bytes = must_hex(
    "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
  )
  let t_fixed = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    t_fixed[i] = t_bytes[i]
  }
  let out_fixed = FixedArray::make(32, b'\x00')
  for msg_len in [0, 1, 23, 24, 32, 55, 56, 63, 64, 65, 99, 128] {
    let msg = Bytes::make(msg_len, (msg_len & 0xFF).to_byte())
    schnorr_tagged_nonce_hash_fixed(
      k_bip340_tag_nonce,
      t_fixed,
      p_bytes,
      msg,
      out_fixed,
    )
    let expected = bip340_tagged_hash(
      k_bip340_tag_nonce,
      [t_bytes, p_bytes, msg],
    )
    assert_eq(Bytes::from_array(out_fixed), expected)
  }
  schnorr_wipe_bytes(t_fixed)
  schnorr_wipe_bytes(out_fixed)
}

///|
test "bip340 constant-time ZeroNonce policy detects 0 and n without secret branching" {
  let (k_zero, is_zero_0) = schnorr_reduce_nonce_ct(@core.U256::zero())
  assert_eq(k_zero, @core.U256::zero())
  assert_true(is_zero_0.to_bool())

  let n_u = @field.secp256k1_n()
  let (k_n, is_zero_n) = schnorr_reduce_nonce_ct(n_u)
  assert_eq(k_n, @core.U256::zero())
  assert_true(is_zero_n.to_bool())

  let n_plus_1 = n_u.adc(@core.U256::from_u64(1UL), 0UL).value
  let (k_np1, is_zero_np1) = schnorr_reduce_nonce_ct(n_plus_1)
  assert_eq(k_np1, @core.U256::from_u64(1UL))
  assert_false(is_zero_np1.to_bool())

  let n_minus_1 = n_u.sbb(@core.U256::from_u64(1UL), 0UL).value
  let (k_nm1, is_zero_nm1) = schnorr_reduce_nonce_ct(n_minus_1)
  assert_eq(k_nm1, n_minus_1)
  assert_false(is_zero_nm1.to_bool())
}

///|
test "bip340 schnorr verification matches all official BIP-340 / Plutus conformance vectors (typed and wire)" {
  // (label, pk_hex, msg_hex, sig_hex, expected_outcome_kind)
  // expected_outcome_kind: 0 = Valid, 1 = InvalidSignature, 2 = MalformedInputError
  let vectors : Array[(String, String, String, String, Int)] = [
    (
      "test-vector-00",
      "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
      0,
    ),
    (
      "test-vector-01",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
      0,
    ),
    (
      "test-vector-02",
      "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8",
      "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
      "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7",
      0,
    ),
    (
      "test-vector-03",
      "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
      0,
    ),
    (
      "test-vector-04",
      "d69c3509bb99e412e68b0fe8544e72837dfa30746d8be2aa65975f29d22dc7b9",
      "4df3c3f68fcc83b27e9d42c90431a72499f17875c81a599b566c9889b9696703",
      "00000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c6376afb1548af603b3eb45c9f8207dee1060cb71c04e80f593060b07d28308d7f4",
      0,
    ),
    (
      "test-vector-05-pk-off-curve",
      "eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
      2,
    ),
    (
      "test-vector-06-odd-r-y",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "fff97bd5755eeea420453a14355235d382f6472f8568a18b2f057a14602975563cc27944640ac607cd107ae10923d9ef7a73c643e166be5ebeafa34b1ac553e2",
      1,
    ),
    (
      "test-vector-07-neg-msg",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "1fa62e331edbc21c394792d2ab1100a7b432b013df3f6ff4f99fcb33e0e1515f28890b3edb6e7189b630448b515ce4f8622a954cfe545735aaea5134fccdb2bd",
      1,
    ),
    (
      "test-vector-08-neg-s",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e177769961764b3aa9b2ffcb6ef947b6887a226e8d7c93e00c5ed0c1834ff0d0c2e6da6",
      1,
    ),
    (
      "test-vector-09-inf-x0",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "0000000000000000000000000000000000000000000000000000000000000000123dda8328af9c23a94c1feecfd123ba4fb73476f0d594dcb65c6425bd186051",
      1,
    ),
    (
      "test-vector-10-inf-x1",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "00000000000000000000000000000000000000000000000000000000000000017615fbaf5ae28864013c099742deadb4dba87f11ac6754f93780d5a1837cf197",
      1,
    ),
    (
      "test-vector-11-r-off-curve",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "4a298dacae57395a15d0795ddbfd1dcb564da82b0f269bc70a74f8220429ba1d69e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
      1,
    ),
    (
      "test-vector-12-r-eq-p",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f69e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
      1,
    ),
    (
      "test-vector-13-s-eq-n",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e177769fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
      1,
    ),
    (
      "test-vector-14-pk-gt-p",
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc30",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
      2,
    ),
    (
      "test-vector-15-msg-0",
      "778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117",
      "",
      "71535db165ecd9fbbc046e5ffaea61186bb6ad436732fccc25291a55895464cf6069ce26bf03466228f19a3a62db8a649f2d560fac652827d1af0574e427ab63",
      0,
    ),
    (
      "test-vector-16-msg-1",
      "778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117",
      "11",
      "08a20a0afef64124649232e0693c583ab1b9934ae63b4c3511f3ae1134c6a303ea3173bfea6683bd101fa5aa5dbc1996fe7cacfc5a577d33ec14564cec2bacbf",
      0,
    ),
    (
      "test-vector-17-msg-17",
      "778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117",
      "0102030405060708090a0b0c0d0e0f1011",
      "5130f39a4059b43bc7cac09a19ece52b5d8699d1a71e3c52da9afdb6b50ac370c4a482b77bf960f8681540e25b6771ece1e5a37fd80e5a51897c5566a97ea5a5",
      0,
    ),
    (
      "test-vector-18-msg-100",
      "778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117",
      "99999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999",
      "403b12b0d8555a344175ea7ec746566303321e5dbfa8be6f091635163eca79a8585ed3e3170807e7c03b720fc54c7b23897fcba0e9d0b4a06894cfd249f22367",
      0,
    ),
    (
      "short-key",
      "e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f",
      "18b6bec097",
      "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c09",
      2,
    ),
    (
      "long-key",
      "e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f0101",
      "18b6bec097",
      "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c09",
      2,
    ),
    (
      "short-sig",
      "e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f01",
      "18b6bec097",
      "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c",
      2,
    ),
    (
      "long-sig",
      "e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f01",
      "18b6bec097",
      "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c0909",
      2,
    ),
  ]

  for entry in vectors {
    let (label, pk_hex, msg_hex, sig_hex, exp) = entry
    let pk = must_hex(pk_hex)
    let msg = must_hex(msg_hex)
    let sig = must_hex(sig_hex)
    let typed = verify_schnorr_secp256k1(pk, msg, sig)
    let wire = verify_secp256k1_schnorr_cip49(pk, msg, sig)
    assert_eq(typed.to_wire_outcome(), wire)
    if exp == 0 {
      assert_true(typed.is_valid())
      if wire != Valid {
        abort("expected Valid for " + label)
      }
    } else if exp == 1 {
      assert_false(typed.is_valid())
      match typed {
        InvalidSignature(_) => ()
        _ => abort("expected typed InvalidSignature for " + label)
      }
      match wire {
        InvalidSignature(_) => ()
        _ => abort("expected wire InvalidSignature for " + label)
      }
    } else {
      assert_false(typed.is_valid())
      match typed {
        MalformedInputError(_) => ()
        _ => abort("expected typed MalformedInputError for " + label)
      }
      match wire {
        MalformedInputError(_, _) => ()
        _ => abort("expected wire MalformedInputError for " + label)
      }
    }
  }
  // Exact typed reject reasons for boundary vectors 12 (r==p) and 13 (s==n)
  assert_eq(
    verify_schnorr_secp256k1(
      must_hex("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659"),
      must_hex("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
      must_hex("fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f69e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b"),
    ),
    InvalidSignature(OutOfRangeR),
  )
  assert_eq(
    verify_schnorr_secp256k1(
      must_hex("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659"),
      must_hex("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
      must_hex("6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e177769fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141"),
    ),
    InvalidSignature(OutOfRangeS),
  )
}

///|
test "bip340 deterministic signing: native passes official KATs 0..3; managed targets reject fail-closed" {
  let sk0 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000003",
  )
  let aux0 = Bytes::make(32, b'\x00')
  let msg0 = Bytes::make(32, b'\x00')

  if !compile_time_signing_allowed() {
    // Managed targets (wasm, wasm-gc, js): ZERO raw-key signing permitted!
    assert_eq(
      sign_schnorr_secp256k1_typed(sk0, msg0, aux0),
      Err(UnsupportedTarget),
    )
    assert_eq(
      sign_schnorr_secp256k1_bip340_with_aux(sk0, msg0, aux0),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
    assert_eq(
      bip340_xonly_pubkey_from_seckey(sk0),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
    return
  }

  // Native target: verify official BIP-340 KATs 0, 1, 2, 3 (covering both even & odd P.y and R.y)
  let kats : Array[(String, String, String, String, String)] = [
    (
      "0000000000000000000000000000000000000000000000000000000000000003",
      "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
    (
      "b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
    ),
    (
      "c90fdaa22168c234c4c6628b80dc1cd129024e088a67cc74020bbea63b14e5c9",
      "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8",
      "c87aa53824b4d7ae2eb035a2b5bbbccc080e76cdc6d1692c4b0b62d798e6d906",
      "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
      "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7",
    ),
    (
      "0b432b2677937381aef05bb02a66ecd012773062cf3fa2549e44f58ed2401710",
      "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
    ),
  ]
  for kat in kats {
    let (sk_h, pk_h, aux_h, msg_h, sig_h) = kat
    let sk = must_hex(sk_h)
    let aux = must_hex(aux_h)
    let msg = must_hex(msg_h)
    assert_eq(bip340_xonly_pubkey_from_seckey(sk).unwrap(), must_hex(pk_h))
    let sig = sign_schnorr_secp256k1_bip340_with_aux(sk, msg, aux).unwrap()
    assert_eq(sig, must_hex(sig_h))
    assert_eq(verify_schnorr_secp256k1(must_hex(pk_h), msg, sig), Valid)
  }

  // Odd-y secret key test (sk = n - 1 -> P = -G has odd y, exercises CT key parity ct_select)
  let sk_odd = must_hex(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
  )
  let pk_odd = bip340_xonly_pubkey_from_seckey(sk_odd).unwrap()
  assert_eq(pk_odd, @curve.generator_secp256k1().to_xonly_bytes())
  for msg in [b"", b"hello bip340", Bytes::make(99, b'\xab')] {
    let sig = sign_schnorr_secp256k1_bip340_with_aux(sk_odd, msg, aux0).unwrap()
    assert_eq(verify_schnorr_secp256k1(pk_odd, msg, sig), Valid)
    if msg.length() > 0 {
      let bad_arr = FixedArray::make(msg.length(), b'\x00')
      for i = 0; i < msg.length(); i = i + 1 {
        bad_arr[i] = msg[i]
      }
      bad_arr[0] = (bad_arr[0].to_int() ^ 1).to_byte()
      match verify_schnorr_secp256k1(pk_odd, Bytes::from_array(bad_arr), sig) {
        InvalidSignature(_) => ()
        _ => abort("bit-flipped message must fail verification")
      }
    }
  }

  // Invalid inputs rejected cleanly on native
  assert_eq(
    sign_schnorr_secp256k1_typed(Bytes::make(32, b'\x00'), msg0, aux0),
    Err(InvalidSecretKey),
  )
  assert_eq(
    sign_schnorr_secp256k1_typed(sk0, msg0, Bytes::make(31, b'\x00')),
    Err(InvalidInputEncoding),
  )
}

///|
test "ecrecover_secp256k1 and ecrecover_ethereum enforce LowSPolicy and cover all boundary vectors" {
  // 1. Frozen secp256k1 vectors + s <-> n - s parity flip symmetry
  let vectors = frozen_secp256k1_vectors()
  for v in vectors {
    let dig = must_hex(v.sha256_hex)
    let r = must_hex(v.r_hex)
    let s_low = must_hex(v.s_low_hex)
    let s_high = must_hex(v.s_high_hex)
    let expected_q = @curve.AffinePointSecp256k1::from_sec1_bytes(
      must_hex(v.pub_comp_hex),
    ).unwrap()

    let mut low_recid = -1
    let mut high_recid = -1
    let mut found_low = 0
    let mut found_high = 0
    for recid = 0; recid < 4; recid = recid + 1 {
      match ecrecover_secp256k1(dig, r, s_low, recid) {
        Ok(q) =>
          if q == expected_q {
            found_low = found_low + 1
            low_recid = recid
          }
        Err(_) => ()
      }
      match ecrecover_secp256k1(dig, r, s_high, recid) {
        Ok(q) =>
          if q == expected_q {
            found_high = found_high + 1
            high_recid = recid
          }
        Err(_) => ()
      }
    }
    assert_eq(found_low, 1)
    assert_eq(found_high, 1)
    // Malleability parity-flip invariant: (r, n - s) recovers exact same Q with recid ^ 1
    assert_eq(high_recid, low_recid ^ 1)

    if low_recid < 2 {
      // StrictLowS accepts s_low on v=recid and v=27+recid
      assert_eq(
        ecrecover_ethereum(dig, r, s_low, low_recid, StrictLowS),
        Ok(expected_q),
      )
      assert_eq(
        ecrecover_ethereum(dig, r, s_low, 27 + low_recid, StrictLowS),
        Ok(expected_q),
      )
      // StrictLowS rejects high-S counterpart; AllowHighS recovers exact same Q with flipped v!
      assert_eq(
        ecrecover_ethereum(dig, r, s_high, high_recid, StrictLowS),
        Err(@crypto_types.ProtocolErrorCode::InvalidProof),
      )
      assert_eq(
        ecrecover_ethereum(dig, r, s_high, 27 + high_recid, StrictLowS),
        Err(@crypto_types.ProtocolErrorCode::InvalidProof),
      )
      assert_eq(
        ecrecover_ethereum(dig, r, s_high, high_recid, AllowHighS),
        Ok(expected_q),
      )
      assert_eq(
        ecrecover_ethereum(dig, r, s_high, 27 + high_recid, AllowHighS),
        Ok(expected_q),
      )
      // 65-byte blob tests for both StrictLowS and AllowHighS
      let blob_low = FixedArray::make(65, b'\x00')
      let blob_high = FixedArray::make(65, b'\x00')
      for i = 0; i < 32; i = i + 1 {
        blob_low[i] = r[i]
        blob_low[32 + i] = s_low[i]
        blob_high[i] = r[i]
        blob_high[32 + i] = s_high[i]
      }
      blob_low[64] = (27 + low_recid).to_byte()
      blob_high[64] = (27 + high_recid).to_byte()
      assert_eq(
        ecrecover_ethereum_65(dig, Bytes::from_array(blob_low), StrictLowS),
        Ok(expected_q),
      )
      assert_eq(
        ecrecover_ethereum_65(dig, Bytes::from_array(blob_high), StrictLowS),
        Err(@crypto_types.ProtocolErrorCode::InvalidProof),
      )
      assert_eq(
        ecrecover_ethereum_65(dig, Bytes::from_array(blob_high), AllowHighS),
        Ok(expected_q),
      )
    }
  }

  let v0 = vectors[0]
  let dig0 = must_hex(v0.sha256_hex)
  let r0 = must_hex(v0.r_hex)
  let s0 = must_hex(v0.s_low_hex)
  let n_u = @field.secp256k1_n()
  let p_u = @field.secp256k1_p()
  let n_bytes = n_u.to_be_bytes()
  let max_u256_bytes = Bytes::make(32, b'\xff')
  let zero_32 = Bytes::make(32, b'\x00')

  // 2. Invalid Ethereum v, invalid recovery_id, wrong lengths, zero and out-of-range r / s
  for bad_v in [-1, 2, 3, 26, 29, 35, 255] {
    assert_eq(
      ecrecover_ethereum(dig0, r0, s0, bad_v, StrictLowS),
      Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
    )
    assert_eq(
      ecrecover_ethereum(dig0, r0, s0, bad_v, AllowHighS),
      Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
    )
  }
  assert_eq(
    ecrecover_ethereum_65(dig0, Bytes::make(64, b'\x01'), StrictLowS),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r0, s0, -1),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r0, s0, 4),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(Bytes::make(31, b'\x01'), r0, s0, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Zero / out-of-range r and s
  assert_eq(
    ecrecover_secp256k1(dig0, zero_32, s0, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r0, zero_32, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, n_bytes, s0, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r0, n_bytes, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, max_u256_bytes, s0, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r0, max_u256_bytes, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // 3. Non-liftable x (quadratic non-residue off-curve x from BIP-340 vector 5)
  let off_curve_x = must_hex(
    "eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34",
  )
  assert_eq(
    ecrecover_secp256k1(dig0, off_curve_x, s0, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, off_curve_x, s0, 1),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )

  // 4. Infinity result Q = O: R = G (r = G.x, G.y is even => recid = 0), z = s = 1 => s*R - z*G = O
  let g_pt = @curve.generator_secp256k1()
  assert_false(g_pt.y().is_odd_choice().to_bool())
  let r_gx = g_pt.x().to_be_bytes()
  let one_32 = @core.U256::from_u64(1UL).to_be_bytes()
  assert_eq(
    ecrecover_secp256k1(one_32, r_gx, one_32, 0),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  // Flipping parity to recid = 1 yields R = -G => s*R - z*G = -2*G != O, recovers valid Q!
  let q_non_inf = ecrecover_secp256k1(one_32, r_gx, one_32, 1).unwrap()
  assert_eq(
    verify_core_secp256k1(
      q_non_inf,
      @crypto_types.Digest32::from_bytes(one_32).unwrap(),
      @field.FnSecp256k1::from_be_bytes(r_gx).unwrap(),
      @field.FnSecp256k1::from_be_bytes(one_32).unwrap(),
      AllowHighS,
    ),
    Valid,
  )

  // 5. Overflow recovery IDs 2 (even R.y) & 3 (odd R.y) AND r + n at field modulus boundary
  // Boundary 5a: r = p - n => x = r + n == p (MUST reject)
  let p_minus_n = p_u.sbb(n_u, 0UL).value
  let r_eq_p_minus_n = p_minus_n.to_be_bytes()
  assert_eq(
    ecrecover_secp256k1(dig0, r_eq_p_minus_n, s0, 2),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r_eq_p_minus_n, s0, 3),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  // Boundary 5b: r = p - n + 1 => x = r + n == p + 1 (MUST reject)
  let r_gt_p_minus_n = p_minus_n.adc(@core.U256::from_u64(1UL), 0UL).value.to_be_bytes()
  assert_eq(
    ecrecover_secp256k1(dig0, r_gt_p_minus_n, s0, 2),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  // Boundary 5c: r = n - 1 => r + n = 2n - 1 overflows 256 bits (carry == 1, MUST reject)
  let r_n_minus_1 = n_u.sbb(@core.U256::from_u64(1UL), 0UL).value.to_be_bytes()
  assert_eq(
    ecrecover_secp256k1(dig0, r_n_minus_1, s0, 2),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  assert_eq(
    ecrecover_secp256k1(dig0, r_n_minus_1, s0, 3),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  // Boundary 5d: largest liftable x = r + n < p near p - 1 (tests upper overflow boundary)
  let mut found_upper_boundary = false
  for delta = 1UL; delta < 32UL && !found_upper_boundary; delta = delta + 1UL {
    let r_cand = p_minus_n.sbb(@core.U256::from_u64(delta), 0UL).value
    let x_u = r_cand.adc(n_u, 0UL).value
    let x_fp = @field.FpSecp256k1::from_u256_checked(x_u).unwrap()
    if @curve.AffinePointSecp256k1::from_x_with_parity(x_fp, false) is Some(_) {
      found_upper_boundary = true
      let r_bytes = r_cand.to_be_bytes()
      let q2 = ecrecover_secp256k1(dig0, r_bytes, s0, 2).unwrap()
      let q3 = ecrecover_secp256k1(dig0, r_bytes, s0, 3).unwrap()
      assert_true(q2 != q3)
      let r_fn = @field.FnSecp256k1::from_be_bytes(r_bytes).unwrap()
      let s_fn = @field.FnSecp256k1::from_be_bytes(s0).unwrap()
      let d_32 = @crypto_types.Digest32::from_bytes(dig0).unwrap()
      assert_eq(verify_core_secp256k1(q2, d_32, r_fn, s_fn, AllowHighS), Valid)
      assert_eq(verify_core_secp256k1(q3, d_32, r_fn, s_fn, AllowHighS), Valid)
    }
  }
  assert_true(found_upper_boundary)

  // Boundary 5e: low overflow r = k (x = n + k < p) with BOTH recid = 2 (even R.y) and recid = 3 (odd R.y)
  let mut found_overflow = false
  for k = 1UL; k < 32UL && !found_overflow; k = k + 1UL {
    let x_u = n_u.adc(@core.U256::from_u64(k), 0UL).value
    let x_fp = @field.FpSecp256k1::from_u256_checked(x_u).unwrap()
    match @curve.AffinePointSecp256k1::from_x_with_parity(x_fp, false) {
      Some(r_pt_even) => {
        found_overflow = true
        let r_pt_odd = @curve.AffinePointSecp256k1::from_x_with_parity(
          x_fp,
          true,
        ).unwrap()
        let r_bytes = @field.NonZeroScalarSecp256k1::from_u256_checked(
          @core.U256::from_u64(k),
        ).unwrap().to_be_bytes()
        let r_fn = @field.FnSecp256k1::from_be_bytes(r_bytes).unwrap()
        let s_fn = @field.FnSecp256k1::from_be_bytes(s0).unwrap()
        let s_neg_bytes = s_fn.neg().to_be_bytes()
        let d_32 = @crypto_types.Digest32::from_bytes(dig0).unwrap()
        let q_even = ecrecover_secp256k1(dig0, r_bytes, s0, 2).unwrap()
        let q_odd = ecrecover_secp256k1(dig0, r_bytes, s0, 3).unwrap()
        assert_eq(
          verify_core_secp256k1(q_even, d_32, r_fn, s_fn, AllowHighS),
          Valid,
        )
        assert_eq(
          verify_core_secp256k1(q_odd, d_32, r_fn, s_fn, AllowHighS),
          Valid,
        )
        // Parity flip with s -> n - s on overflow recovery IDs 2 <-> 3
        assert_eq(ecrecover_secp256k1(dig0, r_bytes, s_neg_bytes, 3), Ok(q_even))
        assert_eq(ecrecover_secp256k1(dig0, r_bytes, s_neg_bytes, 2), Ok(q_odd))
        assert_false(r_pt_even.y().is_odd_choice().to_bool())
        assert_true(r_pt_odd.y().is_odd_choice().to_bool())
      }
      None => ()
    }
  }
  assert_true(found_overflow)
}
