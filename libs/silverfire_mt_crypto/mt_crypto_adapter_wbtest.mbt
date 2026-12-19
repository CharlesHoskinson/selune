///|
/// Comprehensive behavioral test suite for `hoskinson/silverfire_mt_crypto` (W2-18).
/// Explicitly exercises BOTH:
/// 1. The deliberately unconfigured core route (`@mt.clear_op_handlers()` ->
///    `VERDICT_NOT_LINKED_YET` for all 7 crypto/Conway domain opcodes while
///    built-in `Sha256` continues to succeed); AND
/// 2. The configured domain-adapter route (`register_crypto_domain_ops()` ->
///    all original live vector, mutated-signature, malformed-input, Montgomery
///    batch inversion, probabilistic BIP-340 batch MSM fallback, lying-worker
///    re-verification, and Conway UTXO precheck controls ported from `e02c77eb`).

///|
fn wb_hex(h : String) -> Bytes {
  @crypto_codec.hex_to_bytes(h) catch {
    _ => b""
  }
}

///|
fn wb_flip_first_byte(b : Bytes) -> Bytes {
  if b.length() == 0 {
    return b
  }
  let arr : FixedArray[Byte] = FixedArray::make(b.length(), b'\x00')
  arr.blit_from_bytes(0, b, 0, b.length())
  arr[0] = (arr[0].to_int() ^ 0x01).to_byte()
  arr.unsafe_reinterpret_as_bytes()
}

///|
fn wb_slice(b : Bytes, start : Int, len : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  out.blit_from_bytes(0, b, start, len)
  out.unsafe_reinterpret_as_bytes()
}

///|
fn wb_bip340_valid_items() -> Array[Bytes] {
  // Official BIP-340 test vectors 0..4 (all 5 valid, distinct keys & messages).
  let vecs : Array[(String, String, String)] = [
    (
      "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
    (
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
    ),
    (
      "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8",
      "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
      "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7",
    ),
    (
      "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
    ),
    (
      "d69c3509bb99e412e68b0fe8544e72837dfa30746d8be2aa65975f29d22dc7b9",
      "4df3c3f68fcc83b27e9d42c90431a72499f17875c81a599b566c9889b9696703",
      "00000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c6376afb1548af603b3eb45c9f8207dee1060cb71c04e80f593060b07d28308d7f4",
    ),
  ]
  let out : Array[Bytes] = []
  for i = 0; i < vecs.length(); i = i + 1 {
    let (pk, msg, sig) = vecs[i]
    out.push(@mt.encode_verify_triple_item(wb_hex(pk), wb_hex(msg), wb_hex(sig)))
  }
  out
}

///|
fn assert_chunk_matches_serial_itemwise(
  op : @mt.MtOpKind,
  items : Array[Bytes],
) -> Unit raise {
  let chunk_res = @mt.eval_op_chunk(op, items)
  assert_eq(chunk_res.length(), items.length())
  for i = 0; i < items.length(); i = i + 1 {
    let expected = @mt.eval_op_item(op, items[i])
    assert_eq(chunk_res[i], expected)
  }
}

///|
test "W2-18 unconfigured core route: clear_op_handlers fails closed with VERDICT_NOT_LINKED_YET while built-in Sha256 succeeds" {
  @mt.clear_op_handlers()
  assert_false(crypto_domain_ops_registered())
  assert_true(@mt.has_op_handler(@mt.MtOpKind::Sha256))

  // Build REAL valid vectors for all 7 non-built-in opcodes so failure proves
  // unconfigured core protection (never malformed inputs).
  let ed_pub = wb_hex(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let ed_sig = wb_hex(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  let k1_pub = wb_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = wb_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = wb_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let p256_pub = wb_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = wb_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = wb_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let conway_items = @cardano_ledger.make_conway_precheck_benchmark_items(
    1, 25, 7UL,
  )
  let bip340_items = wb_bip340_valid_items()

  let cases : Array[(@mt.MtOpKind, Bytes)] = [
    (
      @mt.MtOpKind::Ed25519Verify,
      @mt.encode_verify_triple_item(ed_pub, b"", ed_sig),
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Der,
      @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_der),
    ),
    (
      @mt.MtOpKind::EcdsaP256Der,
      @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_der),
    ),
    (@mt.MtOpKind::ConwayUtxoPrecheck, conway_items[0]),
    (@mt.MtOpKind::Bip340SchnorrVerify, bip340_items[0]),
    (@mt.MtOpKind::Bip340SchnorrBatchProbabilistic, bip340_items[0]),
  ]

  for i = 0; i < cases.length(); i = i + 1 {
    let (op, item) = cases[i]
    assert_false(@mt.has_op_handler(op))
    let (item_code, item_payload) = @mt.eval_op_item(op, item)
    assert_eq(item_code, @mt.VERDICT_NOT_LINKED_YET)
    assert_eq(item_payload, b"op_handler_not_registered")

    let chunk_res = @mt.eval_op_chunk(op, [item])
    assert_eq(chunk_res.length(), 1)
    assert_eq(chunk_res[0].0, @mt.VERDICT_NOT_LINKED_YET)
    assert_eq(chunk_res[0].1, b"op_handler_not_registered")

    let rec = @mt.run_batch_serial(op, [item]).unwrap()
    assert_eq(rec.first_error_slot, 0)
    assert_eq(rec.verdicts[0].code, @mt.VERDICT_NOT_LINKED_YET)
  }

  // Built-in Sha256 MUST still succeed when domain handlers are cleared.
  let sha_rec = @mt.run_batch_serial(@mt.MtOpKind::Sha256, [b"", b"abc"]).unwrap()
  assert_eq(sha_rec.first_error_slot, -1)
  assert_eq(
    @crypto_codec.bytes_to_hex(sha_rec.verdicts[0].payload),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @crypto_codec.bytes_to_hex(sha_rec.verdicts[1].payload),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "W2-18 registration lifecycle and 10-KAT crypto public-table digest verification (k1+p256+bip340+ed25519)" {
  @mt.clear_op_handlers()
  assert_false(crypto_domain_ops_registered())

  assert_eq(register_crypto_domain_ops(), Ok(()))
  assert_true(crypto_domain_ops_registered())
  for op in [
    @mt.MtOpKind::Sha256,
    @mt.MtOpKind::Ed25519Verify,
    @mt.MtOpKind::EcdsaSecp256k1Cip49,
    @mt.MtOpKind::EcdsaSecp256k1Der,
    @mt.MtOpKind::EcdsaP256Der,
    @mt.MtOpKind::ConwayUtxoPrecheck,
    @mt.MtOpKind::Bip340SchnorrVerify,
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
  ] {
    assert_true(@mt.has_op_handler(op))
  }

  let dig1 = match verify_crypto_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => fail("verify_crypto_public_tables_and_digest failed: \{e}")
  }
  assert_eq(dig1.length(), 32)
  let dig2 = match verify_crypto_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => fail("cached verify_crypto_public_tables_and_digest failed: \{e}")
  }
  assert_eq(dig1, dig2)
  assert_eq(
    @crypto_codec.bytes_to_hex(dig1),
    "aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974",
  )
  let ext_dig = match verify_crypto_public_tables_extended_digest() {
    Ok(d) => d
    Err(e) => fail("verify_crypto_public_tables_extended_digest failed: \{e}")
  }
  assert_eq(ext_dig.length(), 32)
  assert_true(ext_dig != dig1)

  // Unregister restores clean fail-closed state for all 7 domain opcodes while retaining Sha256.
  unregister_crypto_domain_ops()
  assert_false(crypto_domain_ops_registered())
  assert_true(@mt.has_op_handler(@mt.MtOpKind::Sha256))
  assert_eq(
    @mt.eval_op_item(@mt.MtOpKind::Ed25519Verify, b"").0,
    @mt.VERDICT_NOT_LINKED_YET,
  )
  assert_eq(register_crypto_domain_ops(), Ok(()))
}

///|
test "W2-18 configured route: all 7 live domain opcodes verify KATs and reject forged/malformed inputs deterministically" {
  @mt.clear_op_handlers()
  assert_eq(register_crypto_domain_ops(), Ok(()))

  // 1. Verify triple encode/decode round-trip + negative controls.
  let t = @mt.encode_verify_triple_item(b"pk", b"msg", b"sig")
  match @mt.decode_verify_triple_item(t) {
    Ok((pk, msg, sig)) => {
      assert_eq(pk, b"pk")
      assert_eq(msg, b"msg")
      assert_eq(sig, b"sig")
    }
    Err(_) => fail("decode_verify_triple_item failed")
  }
  match @mt.decode_verify_triple_item(wb_slice(t, 0, t.length() - 1)) {
    Err(ProtocolError(_)) => ()
    _ => fail("truncated triple must fail")
  }

  // 2. Ed25519Verify (valid RFC 8032 + derived keypair + flipped signature byte + malformed framing).
  let ed_seed = @crypto_exec.derive_ed25519_seed("sfmt-ed25519-kat-v1")
  let ed_pk = @crypto_exec.ed25519_public_key_from_seed(ed_seed).unwrap()
  let ed_msg = b"silverfire-mt-ed25519-verify"
  let ed_sig = @crypto_exec.ed25519_sign(ed_seed, ed_msg).unwrap()
  let bad_ed_sig = wb_flip_first_byte(ed_sig)
  let rfc_ed_pk = wb_hex(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let rfc_ed_sig = wb_hex(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  let ed_rec = @mt.run_batch_serial(@mt.MtOpKind::Ed25519Verify, [
    @mt.encode_verify_triple_item(ed_pk, ed_msg, ed_sig),
    @mt.encode_verify_triple_item(ed_pk, ed_msg, bad_ed_sig),
    @mt.encode_verify_triple_item(rfc_ed_pk, b"", rfc_ed_sig),
    b"\xff\x00",
  ]).unwrap()
  assert_eq(ed_rec.verdicts[0].code, @mt.VERDICT_OK)
  assert_eq(ed_rec.verdicts[1].code, @mt.VERDICT_INVALID_SIG)
  assert_eq(ed_rec.verdicts[2].code, @mt.VERDICT_OK)
  assert_eq(ed_rec.verdicts[3].code, @mt.VERDICT_INVALID_ITEM)
  assert_eq(ed_rec.first_error_slot, 1)

  // 3. EcdsaSecp256k1Cip49 & EcdsaSecp256k1Der (frozen k1-priv1-sample).
  let k1_pub = wb_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = wb_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = wb_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let bad_k1_dig = Bytes::make(32, b'\x01')

  let cip49_rec = @mt.run_batch_serial(@mt.MtOpKind::EcdsaSecp256k1Cip49, [
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
    @mt.encode_verify_triple_item(k1_pub, bad_k1_dig, k1_sig64),
    @mt.encode_verify_triple_item(b"\x00", k1_dig, k1_sig64),
    b"item0",
  ]).unwrap()
  assert_eq(cip49_rec.verdicts[0].code, @mt.VERDICT_OK)
  assert_eq(cip49_rec.verdicts[1].code, @mt.VERDICT_INVALID_SIG)
  assert_eq(cip49_rec.verdicts[2].code, @mt.VERDICT_MALFORMED_CRYPTO)
  assert_eq(cip49_rec.verdicts[3].code, @mt.VERDICT_INVALID_ITEM)
  assert_eq(cip49_rec.first_error_slot, 1)

  let k1_der_rec = @mt.run_batch_serial(@mt.MtOpKind::EcdsaSecp256k1Der, [
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_der),
    @mt.encode_verify_triple_item(k1_pub, bad_k1_dig, k1_der),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, b"\x30\x00"),
  ]).unwrap()
  assert_eq(k1_der_rec.verdicts[0].code, @mt.VERDICT_OK)
  assert_eq(k1_der_rec.verdicts[1].code, @mt.VERDICT_INVALID_SIG)
  assert_eq(k1_der_rec.verdicts[2].code, @mt.VERDICT_MALFORMED_CRYPTO)

  // 4. EcdsaP256Der (frozen p256-rfc6979-a25-test).
  let p256_pub = wb_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = wb_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = wb_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let p256_rec = @mt.run_batch_serial(@mt.MtOpKind::EcdsaP256Der, [
    @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_der),
    @mt.encode_verify_triple_item(p256_pub, bad_k1_dig, p256_der),
    @mt.encode_verify_triple_item(b"\x04\x00", p256_dig, p256_der),
  ]).unwrap()
  assert_eq(p256_rec.verdicts[0].code, @mt.VERDICT_OK)
  assert_eq(p256_rec.verdicts[1].code, @mt.VERDICT_INVALID_SIG)
  assert_eq(p256_rec.verdicts[2].code, @mt.VERDICT_MALFORMED_CRYPTO)

  // 5. ConwayUtxoPrecheck (live 4-tx Conway benchmark items + malformed frame negative control).
  let conway_items = @cardano_ledger.make_conway_precheck_benchmark_items(
    4, 25, 7UL,
  )
  let cw_rec = @mt.run_batch_serial(
    @mt.MtOpKind::ConwayUtxoPrecheck,
    conway_items,
  ).unwrap()
  assert_eq(cw_rec.first_error_slot, -1)
  assert_eq(cw_rec.item_count, 4)
  for i = 0; i < 4; i = i + 1 {
    assert_eq(cw_rec.verdicts[i].code, @mt.VERDICT_OK)
  }
  let cw_bad = @mt.eval_op_item(
    @mt.MtOpKind::ConwayUtxoPrecheck,
    b"bad-conway-frame",
  )
  assert_true(cw_bad.0 != @mt.VERDICT_OK)
  assert_true(cw_bad.0 != @mt.VERDICT_NOT_LINKED_YET)

  // 6 & 7. Bip340SchnorrVerify & Bip340SchnorrBatchProbabilistic via W=1 MtPool::open_serial.
  let pool = @mt.MtPool::open_serial(chunk_size=8).unwrap()
  let b340 = wb_bip340_valid_items()
  let r_exact = pool.run_batch(@mt.MtOpKind::Bip340SchnorrVerify, b340).unwrap()
  let r_prob = pool.run_batch(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    b340,
  ).unwrap()
  assert_eq(r_exact.first_error_slot, -1)
  assert_eq(r_prob.first_error_slot, -1)
  assert_eq(r_exact.verdicts, r_prob.verdicts)
  assert_eq(r_exact.route, @mt.MtExecutionRoute::Serial)
  assert_eq(r_exact.epoch, 1UL)
  assert_eq(r_prob.epoch, 2UL)
  pool.close()
}

///|
test "W2-18 a8: verify_worker_ok_policy catches forged lying-worker OK verdict on invalid ECDSA signature" {
  @mt.clear_op_handlers()
  assert_eq(register_crypto_domain_ops(), Ok(()))

  // Real secp256k1 valid signature + 1-bit tampered invalid signature
  let k1_pub = wb_hex(
    "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
  )
  let k1_dig = wb_hex(
    "68e1e1c508c5328f049a312702dc07846d12e07d2bd9aadc7a83ea944a5eb8e7",
  )
  let bad_k1_dig = wb_hex(
    "68e1e1c508c5328f049a312702dc07846d12e07d2bd9aadc7a83ea944a5eb8e6",
  )
  let k1_sig64 = wb_hex(
    "a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e2265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7",
  )
  let k1_der = wb_hex(
    "3045022100a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e02202265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7",
  )

  let valid_item = @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64)
  let invalid_item = @mt.encode_verify_triple_item(k1_pub, bad_k1_dig, k1_sig64)
  let items = [valid_item, invalid_item]

  // Honest worker verdicts pass both FullReverify and SpotCheckEvery(1)
  let honest_verdicts : Array[@mt.MtSlotVerdict] = [
    { slot: 0, code: @mt.VERDICT_OK, payload: b"valid" },
    { slot: 1, code: @mt.VERDICT_INVALID_SIG, payload: b"cip49_invalid" },
  ]
  assert_eq(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::FullReverify,
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      honest_verdicts,
    ),
    Ok(()),
  )
  assert_eq(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::SpotCheckEvery(1),
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      honest_verdicts,
    ),
    Ok(()),
  )

  // Lying worker claims VERDICT_OK on slot 1 (invalid signature!)
  let lying_verdicts : Array[@mt.MtSlotVerdict] = [
    { slot: 0, code: @mt.VERDICT_OK, payload: b"valid" },
    { slot: 1, code: @mt.VERDICT_OK, payload: b"valid" },
  ]
  assert_eq(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::TrustWorker,
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      lying_verdicts,
    ),
    Ok(()),
  )
  match
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::FullReverify,
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      lying_verdicts,
    ) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("lying worker"))
    Ok(_) => fail("expected ProtocolError under FullReverify, got Ok")
    Err(e) => fail("expected ProtocolError under FullReverify, got \{e}")
  }
  match
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::SpotCheckEvery(1),
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      lying_verdicts,
    ) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("lying worker"))
    Ok(_) => fail("expected ProtocolError under SpotCheckEvery(1), got Ok")
    Err(e) => fail("expected ProtocolError under SpotCheckEvery(1), got \{e}")
  }
  assert_true(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::SpotCheckEvery(0),
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      1UL,
      items,
      honest_verdicts,
    )
    is Err(InvalidConfig(_)),
  )

  // Forged lying worker OK on EcdsaSecp256k1Der and tampered SHA-256 payload!
  let der_items = [@mt.encode_verify_triple_item(k1_pub, bad_k1_dig, k1_der)]
  let lying_der : Array[@mt.MtSlotVerdict] = [
    { slot: 0, code: @mt.VERDICT_OK, payload: b"valid" },
  ]
  assert_true(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::FullReverify,
      @mt.MtOpKind::EcdsaSecp256k1Der,
      1UL,
      der_items,
      lying_der,
    )
    is Err(ProtocolError(_)),
  )
  let lying_sha : Array[@mt.MtSlotVerdict] = [
    { slot: 0, code: @mt.VERDICT_OK, payload: Bytes::make(32, b'\x00') },
  ]
  assert_true(
    @mt.verify_worker_ok_policy(
      @mt.WorkerOkVerifyPolicy::FullReverify,
      @mt.MtOpKind::Sha256,
      1UL,
      [b"abc"],
      lying_sha,
    )
    is Err(ProtocolError(_)),
  )
}

///|
test "W2-18 R9 ECDSA chunked Montgomery batch verify: all-valid, s=0, r=0, high-S, malformed, portable parity" {
  @mt.clear_op_handlers()
  assert_eq(register_crypto_domain_ops(), Ok(()))

  let k1_pub = wb_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = wb_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = wb_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_s_zero_64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65010000000000000000000000000000000000000000000000000000000000000000",
  )
  let k1_r_zero_64 = wb_hex(
    "00000000000000000000000000000000000000000000000000000000000000003a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  // High-S (n - s): valid equation on curve, rejected by strict low-S.
  let k1_high_s_64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501c58718c2700754aab1ec3ef09c6f27e4327f4b5252462af28750072b5f8006ea",
  )
  let k1_high_s_der = wb_hex(
    "3045022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501022100c58718c2700754aab1ec3ef09c6f27e4327f4b5252462af28750072b5f8006ea",
  )
  let k1_s_zero_der = wb_hex(
    "3025022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501020100",
  )
  let k1_s_ge_n_64 = wb_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
  )

  let cip49_items : Array[Bytes] = [
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_s_zero_64),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_r_zero_64),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_high_s_64),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_s_ge_n_64),
    @mt.encode_verify_triple_item(k1_pub, wb_flip_first_byte(k1_dig), k1_sig64),
    @mt.encode_verify_triple_item(b"\x02\x00", k1_dig, k1_sig64),
    b"\xff\x00", // malformed verify triple
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
  ]
  assert_chunk_matches_serial_itemwise(
    @mt.MtOpKind::EcdsaSecp256k1Cip49,
    cip49_items,
  )
  assert_eq(
    eval_chunk_crypto_portable(@mt.MtOpKind::EcdsaSecp256k1Cip49, cip49_items),
    @mt.eval_op_chunk(@mt.MtOpKind::EcdsaSecp256k1Cip49, cip49_items),
  )

  let der_items : Array[Bytes] = [
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_der),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_s_zero_der),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_high_s_der),
    @mt.encode_verify_triple_item(k1_pub, wb_flip_first_byte(k1_dig), k1_der),
    @mt.encode_verify_triple_item(k1_pub, k1_dig, b"\x30\x00"),
    b"\x01\x02",
    @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_der),
  ]
  assert_chunk_matches_serial_itemwise(
    @mt.MtOpKind::EcdsaSecp256k1Der,
    der_items,
  )
  assert_eq(
    eval_chunk_crypto_portable(@mt.MtOpKind::EcdsaSecp256k1Der, der_items),
    @mt.eval_op_chunk(@mt.MtOpKind::EcdsaSecp256k1Der, der_items),
  )

  let p256_pub = wb_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = wb_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = wb_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let p256_s_zero_der = wb_hex(
    "3026022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367020100",
  )
  let p256_items : Array[Bytes] = [
    @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_der),
    @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_s_zero_der),
    @mt.encode_verify_triple_item(p256_pub, wb_flip_first_byte(p256_dig), p256_der),
    @mt.encode_verify_triple_item(p256_pub, p256_dig, b"\x30\x01\x00"),
    @mt.encode_verify_triple_item(b"\x04\x00", p256_dig, p256_der),
    b"\xaa",
    @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_der),
  ]
  assert_chunk_matches_serial_itemwise(@mt.MtOpKind::EcdsaP256Der, p256_items)
  assert_eq(
    eval_chunk_crypto_portable(@mt.MtOpKind::EcdsaP256Der, p256_items),
    @mt.eval_op_chunk(@mt.MtOpKind::EcdsaP256Der, p256_items),
  )
}

///|
test "W2-18 R9 BIP-340 exact default vs opt-in probabilistic 128-bit batch MSM: all-valid, 1-bad localization, multi-bad, s=0/malformed, entropy-failure fallback" {
  @mt.clear_op_handlers()
  assert_eq(register_crypto_domain_ops(), Ok(()))

  let base = wb_bip340_valid_items()

  // 1. Small chunk (< 4 -> direct serial on both exact and opt-in probabilistic ops)
  assert_chunk_matches_serial_itemwise(
    @mt.MtOpKind::Bip340SchnorrVerify,
    [base[0], base[1], base[2]],
  )
  assert_chunk_matches_serial_itemwise(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    [base[0], base[1], base[2]],
  )

  // 2. All-valid chunk of 32 items
  let valid32 : Array[Bytes] = []
  for i = 0; i < 32; i = i + 1 {
    valid32.push(base[i % base.length()])
  }
  let res_exact = @mt.eval_op_chunk(@mt.MtOpKind::Bip340SchnorrVerify, valid32)
  let res_prob = @mt.eval_op_chunk(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    valid32,
  )
  let res_prob_helper = @mt.eval_op_chunk_probabilistic_bip340(valid32)
  assert_eq(res_exact.length(), 32)
  assert_eq(res_prob, res_exact)
  assert_eq(res_prob_helper, res_exact)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(res_exact[i], (@mt.VERDICT_OK, b"valid"))
    assert_eq(
      res_exact[i],
      @mt.eval_op_item(@mt.MtOpKind::Bip340SchnorrVerify, valid32[i]),
    )
  }

  // 3. Entropy-failure fallback control on opt-in probabilistic route (flags=SFJ_BATCH_FLAG_EXACT_ONLY)
  let res_prob_no_rng = eval_crypto_op_chunk_with_flags(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    valid32,
    @mt.SFJ_BATCH_FLAG_EXACT_ONLY,
  )
  assert_eq(res_prob_no_rng, res_exact)
  assert_eq(
    eval_crypto_op_chunk_with_flags(
      @mt.MtOpKind::Bip340SchnorrVerify,
      valid32,
      @mt.SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
    res_exact,
  )

  // Canonical digest domain-separates exact (7U) from opt-in probabilistic (8U) receipts.
  let ser_exact = @mt.run_batch_serial(
    @mt.MtOpKind::Bip340SchnorrVerify,
    valid32,
  ).unwrap()
  let ser_prob = @mt.run_batch_serial(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    valid32,
  ).unwrap()
  assert_eq(ser_exact.verdicts, ser_prob.verdicts)
  assert_true(ser_exact.canonical_digest != ser_prob.canonical_digest)

  // 4. 1-bad-sig-in-chunk exact index localization (index 0, middle 13, last 31)
  let bad_tv0 = @mt.encode_verify_triple_item(
    wb_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    wb_flip_first_byte(
      wb_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    ),
    wb_hex(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
  )
  for bad_pos in [0, 13, 31] {
    let one_bad : Array[Bytes] = []
    for i = 0; i < 32; i = i + 1 {
      if i == bad_pos {
        one_bad.push(bad_tv0)
      } else {
        one_bad.push(base[i % base.length()])
      }
    }
    let got_exact = @mt.eval_op_chunk(@mt.MtOpKind::Bip340SchnorrVerify, one_bad)
    let got_prob = @mt.eval_op_chunk_probabilistic_bip340(one_bad)
    let got_prob_no_rng = eval_crypto_op_chunk_with_flags(
      @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
      one_bad,
      @mt.SFJ_BATCH_FLAG_EXACT_ONLY,
    )
    assert_eq(got_exact, got_prob)
    assert_eq(got_prob, got_prob_no_rng)
    for i = 0; i < 32; i = i + 1 {
      if i == bad_pos {
        assert_eq(got_exact[i], (@mt.VERDICT_INVALID_SIG, b"bip340_invalid"))
      } else {
        assert_eq(got_exact[i], (@mt.VERDICT_OK, b"valid"))
      }
    }
  }

  // 5. Multi-bad + s=0 + odd R.y (TV06) + off-curve pk (TV05) + r>=p + s>=n + malformed framing
  let tv05_offcurve = @mt.encode_verify_triple_item(
    wb_hex("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34"),
    wb_hex("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
    wb_hex(
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
    ),
  )
  let tv06_odd_ry = @mt.encode_verify_triple_item(
    wb_hex("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659"),
    wb_hex("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
    wb_hex(
      "fff97bd5755eeea420453a14355235d382f6472f8568a18b2f057a14602975563cc27944640ac607cd107ae10923d9ef7a73c643e166be5ebeafa34b1ac553e2",
    ),
  )
  let s_zero_item = @mt.encode_verify_triple_item(
    wb_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    wb_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    wb_hex(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca82150000000000000000000000000000000000000000000000000000000000000000",
    ),
  )
  let r_ge_p_item = @mt.encode_verify_triple_item(
    wb_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    wb_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    wb_hex(
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f25f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
  )
  let s_ge_n_item = @mt.encode_verify_triple_item(
    wb_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    wb_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    wb_hex(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca8215fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
    ),
  )
  let bad_pk_len = @mt.encode_verify_triple_item(
    b"\x01\x02",
    b"hi",
    Bytes::make(64, b'\x01'),
  )
  let bad_sig_len = @mt.encode_verify_triple_item(
    wb_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    b"hi",
    b"\x01\x02",
  )

  let mixed : Array[Bytes] = [
    base[0],
    tv05_offcurve,
    base[1],
    bad_tv0,
    base[2],
    tv06_odd_ry,
    base[3],
    s_zero_item,
    base[4],
    r_ge_p_item,
    s_ge_n_item,
    bad_pk_len,
    bad_sig_len,
    b"\xde\xad",
    base[0],
    base[1],
    base[2],
    base[3],
  ]
  assert_chunk_matches_serial_itemwise(@mt.MtOpKind::Bip340SchnorrVerify, mixed)
  assert_chunk_matches_serial_itemwise(
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    mixed,
  )
  assert_eq(
    @mt.eval_op_chunk_probabilistic_bip340(mixed),
    @mt.eval_op_chunk(@mt.MtOpKind::Bip340SchnorrVerify, mixed),
  )
  assert_eq(
    eval_crypto_op_chunk_with_flags(
      @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
      mixed,
      @mt.SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
    @mt.eval_op_chunk(@mt.MtOpKind::Bip340SchnorrBatchProbabilistic, mixed),
  )
}
