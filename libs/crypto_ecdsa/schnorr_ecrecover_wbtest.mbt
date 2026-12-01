///|
/// Whitebox tests for Cardano CIP-49 BIP-340 Schnorr (`verifySchnorrSecp256k1Signature`),
/// BIP-340 deterministic signing, and SEC 1 / Ethereum `ecrecover` on `secp256k1`.

///|
test "bip340 tag hashes match sha256 of tag strings" {
  assert_eq(k_bip340_tag_challenge, @codec.sha256_bytes(b"BIP0340/challenge"))
  assert_eq(k_bip340_tag_aux, @codec.sha256_bytes(b"BIP0340/aux"))
  assert_eq(k_bip340_tag_nonce, @codec.sha256_bytes(b"BIP0340/nonce"))
}

///|
test "bip340 schnorr verification matches all 19 official BIP-340 / Plutus conformance vectors" {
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
    let outcome = verify_secp256k1_schnorr_cip49(
      must_hex(pk_hex),
      must_hex(msg_hex),
      must_hex(sig_hex),
    )
    if exp == 0 {
      if outcome != Valid {
        abort("expected Valid for " + label)
      }
    } else if exp == 1 {
      match outcome {
        InvalidSignature(_) => ()
        _ => abort("expected InvalidSignature for " + label)
      }
    } else {
      match outcome {
        MalformedInputError(_, _) => ()
        _ => abort("expected MalformedInputError for " + label)
      }
    }
  }
}

///|
test "bip340 deterministic signing matches vector 0 and round-trips across keys & msg lengths" {
  // BIP-340 Vector 0: sk=3, aux=0, msg=0^32
  let sk0 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000003",
  )
  let aux0 = Bytes::make(32, b'\x00')
  let msg0 = Bytes::make(32, b'\x00')
  let pk0 = bip340_xonly_pubkey_from_seckey(sk0).unwrap()
  assert_eq(
    pk0,
    must_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
  )
  let sig0 = sign_schnorr_secp256k1_bip340_with_aux(sk0, msg0, aux0).unwrap()
  assert_eq(
    sig0,
    must_hex(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
  )

  // Odd-y secret key test (sk = n - 1 -> P = -G has odd y, exercises key negation branch)
  let sk_odd = must_hex(
    "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
  )
  let pk_odd = bip340_xonly_pubkey_from_seckey(sk_odd).unwrap()
  assert_eq(pk_odd, @curve.generator_secp256k1().to_xonly_bytes())
  for msg in [b"", b"hello bip340", Bytes::make(99, b'\xab')] {
    let sig = sign_schnorr_secp256k1_bip340_with_aux(sk_odd, msg, aux0).unwrap()
    assert_eq(verify_schnorr_secp256k1_bip340(pk_odd, msg, sig), Valid)
    // Flip 1 bit of msg if non-empty and ensure rejection
    if msg.length() > 0 {
      let bad_arr = FixedArray::make(msg.length(), b'\x00')
      for i = 0; i < msg.length(); i = i + 1 {
        bad_arr[i] = msg[i]
      }
      bad_arr[0] = (bad_arr[0].to_int() ^ 1).to_byte()
      match verify_schnorr_secp256k1_bip340(pk_odd, Bytes::from_array(bad_arr), sig) {
        InvalidSignature(_) => ()
        _ => abort("bit-flipped message must fail verification")
      }
    }
  }
}

///|
test "ecrecover_secp256k1 and ecrecover_ethereum recover exact signer keys and handle edge cases" {
  // Test against frozen secp256k1 vectors
  let vectors = frozen_secp256k1_vectors()
  for v in vectors {
    let dig = must_hex(v.sha256_hex)
    let r = must_hex(v.r_hex)
    let s_low = must_hex(v.s_low_hex)
    let s_high = must_hex(v.s_high_hex)
    let expected_q = @curve.AffinePointSecp256k1::from_sec1_bytes(
      must_hex(v.pub_comp_hex),
    ).unwrap()

    // Try recovery IDs 0..=3; exactly one recovers expected_q (and passes ECDSA verify)
    let mut found_low = 0
    let mut found_high = 0
    for recid = 0; recid < 4; recid = recid + 1 {
      match ecrecover_secp256k1(dig, r, s_low, recid) {
        Ok(q) =>
          if q == expected_q {
            found_low = found_low + 1
            // Also verify Ethereum v=0/1 and v=27/28 when recid < 2
            if recid < 2 {
              assert_eq(
                ecrecover_ethereum(dig, r, s_low, recid, enforce_low_s=true),
                Ok(expected_q),
              )
              assert_eq(
                ecrecover_ethereum(
                  dig,
                  r,
                  s_low,
                  27 + recid,
                  enforce_low_s=true,
                ),
                Ok(expected_q),
              )
              let blob = FixedArray::make(65, b'\x00')
              for i = 0; i < 32; i = i + 1 {
                blob[i] = r[i]
                blob[32 + i] = s_low[i]
              }
              blob[64] = (27 + recid).to_byte()
              assert_eq(
                ecrecover_ethereum_65(
                  dig,
                  Bytes::from_array(blob),
                  enforce_low_s=true,
                ),
                Ok(expected_q),
              )
            }
          }
        Err(_) => ()
      }
      match ecrecover_secp256k1(dig, r, s_high, recid) {
        Ok(q) => if q == expected_q { found_high = found_high + 1 }
        Err(_) => ()
      }
    }
    assert_eq(found_low, 1)
    assert_eq(found_high, 1)
  }

  // Test enforce_low_s=true rejects high-S Ethereum signature (EIP-2)
  let v0 = vectors[0]
  assert_eq(
    ecrecover_ethereum(
      must_hex(v0.sha256_hex),
      must_hex(v0.r_hex),
      must_hex(v0.s_high_hex),
      27,
      enforce_low_s=true,
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )

  // Test invalid v / recovery_id / zero r or s
  assert_eq(
    ecrecover_ethereum(
      must_hex(v0.sha256_hex),
      must_hex(v0.r_hex),
      must_hex(v0.s_low_hex),
      26,
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    ecrecover_secp256k1(
      must_hex(v0.sha256_hex),
      Bytes::make(32, b'\x00'),
      must_hex(v0.s_low_hex),
      0,
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // Test recid >= 2 (overflow x_R = r + n < p):
  // Pick x_R = n + 1 (since n < p, x_R = n + 1 < p). Find smallest k >= 1 such that x = n + k is on curve.
  let n_u = @field.secp256k1_n()
  let mut found_overflow = false
  for k = 1UL; k < 32UL && !found_overflow; k = k + 1UL {
    let x_u = n_u.adc(@core.U256::from_u64(k), 0UL).value
    let x_fp = @field.FpSecp256k1::from_u256_checked(x_u).unwrap()
    match @curve.AffinePointSecp256k1::from_x_with_parity(x_fp, false) {
      Some(r_pt) => {
        found_overflow = true
        // r = x_R mod n = k
        let r_bytes = @field.NonZeroScalarSecp256k1::from_u256_checked(
          @core.U256::from_u64(k),
        ).unwrap().to_be_bytes()
        let dig = must_hex(v0.sha256_hex)
        let s_bytes = must_hex(v0.s_low_hex)
        // recid = 2 (x = r + n, y even)
        let recovered = ecrecover_secp256k1(dig, r_bytes, s_bytes, 2).unwrap()
        // Verify that recovered public key actually verifies (r, s) on dig!
        let r_fn = @field.FnSecp256k1::from_be_bytes(r_bytes).unwrap()
        let s_fn = @field.FnSecp256k1::from_be_bytes(s_bytes).unwrap()
        let d_32 = @crypto_types.Digest32::from_bytes(dig).unwrap()
        assert_eq(verify_core_secp256k1(recovered, d_32, r_fn, s_fn, false), Valid)
        // Also confirm r_pt parity matches
        assert_true(!r_pt.y().is_odd_choice().to_bool())
      }
      None => ()
    }
  }
  assert_true(found_overflow)
}
