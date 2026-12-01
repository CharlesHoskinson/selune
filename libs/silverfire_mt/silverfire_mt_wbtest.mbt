///|
/// Portable 4-target (`native`, `wasm`, `wasm-gc`, `js`) test suite for
/// `hoskinson/silverfire_mt`: SFMT binary framing, untrusted-input fuzz &
/// truncation/overflow rejection, config validation, and serial parity.

///|
test "sfmt wire header and frame round-trip across all message types" {
  let payload = b"hello-sfmt-wire"
  let encoded = match
    encode_frame(MSG_CHUNK_REQ, 42UL, MtOpKind::Sha256.wire_tag(), 16, 4, payload) {
    Ok(b) => b
    Err(_) => fail("encode_frame failed")
  }
  assert_eq(encoded.length(), SFMT_HEADER_BYTES + payload.length())
  // Verify exact little-endian magic 0x53464D54 = [0x54, 0x4D, 0x46, 0x53].
  assert_eq(encoded[0], b'\x54')
  assert_eq(encoded[1], b'\x4D')
  assert_eq(encoded[2], b'\x46')
  assert_eq(encoded[3], b'\x53')
  // Verify version = 1 (u16 LE) and msg_type = 2 (u16 LE).
  assert_eq(encoded[4], b'\x01')
  assert_eq(encoded[5], b'\x00')
  assert_eq(encoded[6], b'\x02')
  assert_eq(encoded[7], b'\x00')

  let decoded = match decode_frame(encoded) {
    Ok(f) => f
    Err(_) => fail("decode_frame failed")
  }
  assert_eq(decoded.header.version, SFMT_VERSION)
  assert_eq(decoded.header.msg_type, MSG_CHUNK_REQ)
  assert_eq(decoded.header.epoch, 42UL)
  assert_eq(decoded.header.op_kind, MtOpKind::Sha256.wire_tag())
  assert_eq(decoded.header.start_slot, 16)
  assert_eq(decoded.header.item_count, 4)
  assert_eq(decoded.header.payload_len, payload.length())
  assert_eq(decoded.payload, payload)

  // READY payload exact 72-byte round-trip.
  let bdig = @crypto_codec.sha256_bytes(b"test-worker-exe-sha256-vector")
  let tdig = match verify_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => fail("verify_public_tables_and_digest failed: \{e}")
  }
  assert_eq(tdig, sfmt_table_digest())
  assert_eq(bdig.length(), 32)
  assert_eq(tdig.length(), 32)
  let rbytes = match encode_ready_payload(7, 12345, bdig, tdig) {
    Ok(b) => b
    Err(_) => fail("encode_ready_payload failed")
  }
  assert_eq(rbytes.length(), SFMT_READY_PAYLOAD_BYTES)
  let rdec = match decode_ready_payload(rbytes) {
    Ok(r) => r
    Err(_) => fail("decode_ready_payload failed")
  }
  assert_eq(rdec.worker_id, 7)
  assert_eq(rdec.pid, 12345)
  assert_eq(rdec.build_digest, bdig)
  assert_eq(rdec.table_digest, tdig)
}

///|
test "sfmt untrusted decoder rejects truncated, malformed, oversized, and trailing inputs (Trap 4)" {
  let valid = match
    encode_frame(MSG_CHUNK_RESP, 9UL, MtOpKind::Sha256.wire_tag(), 0, 1, b"\x00\x00\x00\x00\x00") {
    Ok(b) => b
    Err(_) => fail("encode_frame failed")
  }

  // Every strict prefix (0 ..< valid.length()) must fail cleanly with ProtocolError.
  for cut = 0; cut < valid.length(); cut = cut + 1 {
    let prefix = slice_bytes_safe(valid, 0, cut)
    match decode_frame(prefix) {
      Err(ProtocolError(_)) => ()
      _ => fail("expected ProtocolError for truncated prefix len=\{cut}")
    }
  }

  // Trailing byte must be rejected.
  let with_trail : Array[Byte] = []
  for i = 0; i < valid.length(); i = i + 1 {
    with_trail.push(valid[i])
  }
  with_trail.push(b'\x00')
  match decode_frame(Bytes::from_array(with_trail)) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected ProtocolError for trailing bytes")
  }

  // Bad magic, bad version, bad msg_type, bad op_kind, payload_len > 4MiB, 0xFFFFFFFF wraparound.
  let mutations : Array[(Int, Byte)] = [
    (0, b'\x00'), // corrupt magic
    (4, b'\x02'), // bad version = 2
    (6, b'\x09'), // bad msg_type = 9
    (16, b'\x7F'), // unknown op_kind = 127
    (23, b'\x80'), // start_slot sign bit overflow
    (27, b'\x80'), // item_count sign bit overflow
    (31, b'\x7F'), // huge payload_len (2 GiB > 4 MiB)
    (31, b'\xFF'), // 0xFF000000 wraparound payload_len
  ]
  for m = 0; m < mutations.length(); m = m + 1 {
    let (idx, val) = mutations[m]
    let arr : FixedArray[Byte] = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
    for i = 0; i < SFMT_HEADER_BYTES; i = i + 1 {
      arr[i] = valid[i]
    }
    arr[idx] = val
    match decode_header(Bytes::from_array(arr)) {
      Err(ProtocolError(_)) => ()
      _ => fail("expected ProtocolError for mutated header offset=\{idx}")
    }
  }

  // Exact MAX_FRAME_BYTES + 1 boundary must fail.
  let over_arr : FixedArray[Byte] = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  for i = 0; i < SFMT_HEADER_BYTES; i = i + 1 {
    over_arr[i] = valid[i]
  }
  let over = (MAX_FRAME_BYTES + 1).reinterpret_as_uint()
  over_arr[28] = (over & 0xFFU).to_byte()
  over_arr[29] = ((over >> 8) & 0xFFU).to_byte()
  over_arr[30] = ((over >> 16) & 0xFFU).to_byte()
  over_arr[31] = ((over >> 24) & 0xFFU).to_byte()
  match decode_header(Bytes::from_array(over_arr)) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected ProtocolError for MAX_FRAME_BYTES + 1")
  }

  // Chunk req/resp payload truncation and trailing bytes.
  let req_p = match encode_chunk_req_payload([b"abc", b"defg"], 0, 2) {
    Ok(b) => b
    Err(_) => fail("encode_chunk_req_payload failed")
  }
  let dec_req = match decode_chunk_req_payload(req_p, 2) {
    Ok(xs) => xs
    Err(_) => fail("decode_chunk_req_payload failed")
  }
  assert_eq(dec_req, [b"abc", b"defg"])
  match decode_chunk_req_payload(slice_bytes_safe(req_p, 0, req_p.length() - 1), 2) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected ProtocolError for truncated chunk_req")
  }
  match decode_chunk_req_payload(req_p, 1) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected ProtocolError for trailing chunk_req bytes")
  }

  let resp_p = match
    encode_chunk_resp_payload([
      { slot: 10, code: 0, payload: b"ok" },
      { slot: 11, code: 250, payload: b"err" },
    ]) {
    Ok(b) => b
    Err(_) => fail("encode_chunk_resp_payload failed")
  }
  let dec_resp = match decode_chunk_resp_payload(resp_p, 10, 2) {
    Ok(vs) => vs
    Err(_) => fail("decode_chunk_resp_payload failed")
  }
  assert_eq(dec_resp.length(), 2)
  assert_eq(dec_resp[0].slot, 10)
  assert_eq(dec_resp[0].code, 0)
  assert_eq(dec_resp[0].payload, b"ok")
  assert_eq(dec_resp[1].slot, 11)
  assert_eq(dec_resp[1].code, 250)
  assert_eq(dec_resp[1].payload, b"err")
  match decode_chunk_resp_payload(slice_bytes_safe(resp_p, 0, resp_p.length() - 1), 10, 2) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected ProtocolError for truncated chunk_resp")
  }
}

///|
test "config validation rejects out-of-range parameters and non-absolute worker_bin" {
  match validate_batch_config(MtBatchConfig::default(workers=0), true) {
    Err(InvalidConfig(_)) => ()
    _ => fail("workers=0 must fail")
  }
  match validate_batch_config(MtBatchConfig::default(workers=33), true) {
    Err(InvalidConfig(_)) => ()
    _ => fail("workers=33 must fail")
  }
  match validate_batch_config(MtBatchConfig::default(workers=2, chunk_size=257, worker_bin="/bin/true"), true) {
    Err(InvalidConfig(_)) => ()
    _ => fail("chunk_size=257 must fail")
  }
  match validate_batch_config(MtBatchConfig::default(workers=2, worker_bin="selune-mcw"), true) {
    Err(InvalidConfig(_)) => ()
    _ => fail("relative worker_bin must fail")
  }
  match validate_batch_config(MtBatchConfig::default(workers=1, worker_bin=""), true) {
    Ok((1, 16, 30000)) => ()
    _ => fail("workers=1 default config must succeed without worker_bin")
  }
}

///|
test "run_batch_serial and W=1 MtPool match NIST SHA-256 KATs and stub ops deterministically" {
  let items : Array[Bytes] = [b"", b"abc", b"silverfire-multicore"]
  let r_serial = match run_batch_serial(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("run_batch_serial failed")
  }
  assert_eq(r_serial.workers_used, 1)
  assert_eq(r_serial.item_count, 3)
  assert_eq(r_serial.first_error_slot, -1)
  assert_eq(r_serial.canonical_digest.length(), 32)
  // NIST SHA-256("") = e3b0c442... and SHA-256("abc") = ba7816bf...
  assert_eq(
    @crypto_codec.bytes_to_hex(r_serial.verdicts[0].payload),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @crypto_codec.bytes_to_hex(r_serial.verdicts[1].payload),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  // W=1 pool runs directly in-process with identical canonical_digest and monotonic epochs.
  let pool = match MtPool::open(MtBatchConfig::default(workers=1, chunk_size=8)) {
    Ok(p) => p
    Err(_) => fail("W=1 pool open failed")
  }
  let r1 = match pool.run_batch(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("W=1 run_batch 1 failed")
  }
  let r2 = match pool.run_batch(EcdsaSecp256k1Cip49, [b"item0", b"item1"]) {
    Ok(r) => r
    Err(_) => fail("W=1 run_batch 2 failed")
  }
  assert_eq(r1.epoch, 1UL)
  assert_eq(r2.epoch, 2UL)
  assert_eq(r1.canonical_digest, r_serial.canonical_digest)
  assert_eq(r1.verdicts, r_serial.verdicts)
  assert_eq(r2.first_error_slot, 0)
  assert_eq(r2.verdicts[0].code, VERDICT_INVALID_ITEM)
  pool.close()
  pool.close() // idempotent close
  match pool.run_batch(Sha256, items) {
    Err(InvalidConfig(_)) => ()
    _ => fail("run_batch on closed pool must fail")
  }
}

///|
test "all 6 live opcodes verify KATs and reject forged/malformed inputs deterministically" {
  // 1. Verify triple encode/decode round-trip + negative controls.
  let t = encode_verify_triple_item(b"pk", b"msg", b"sig")
  match decode_verify_triple_item(t) {
    Ok((pk, msg, sig)) => {
      assert_eq(pk, b"pk")
      assert_eq(msg, b"msg")
      assert_eq(sig, b"sig")
    }
    Err(_) => fail("decode_verify_triple_item failed")
  }
  match decode_verify_triple_item(slice_bytes_safe(t, 0, t.length() - 1)) {
    Err(ProtocolError(_)) => ()
    _ => fail("truncated triple must fail")
  }

  // 2. Ed25519Verify (valid + flipped signature byte).
  let ed_seed = @crypto_exec.derive_ed25519_seed("sfmt-ed25519-kat-v1")
  let ed_pk = @crypto_exec.ed25519_public_key_from_seed(ed_seed).unwrap()
  let ed_msg = b"silverfire-mt-ed25519-verify"
  let ed_sig = @crypto_exec.ed25519_sign(ed_seed, ed_msg).unwrap()
  let bad_ed_sig_arr : FixedArray[Byte] = FixedArray::make(ed_sig.length(), b'\x00')
  bad_ed_sig_arr.blit_from_bytes(0, ed_sig, 0, ed_sig.length())
  bad_ed_sig_arr[0] = bad_ed_sig_arr[0] ^ b'\x01'
  let ed_rec = run_batch_serial(Ed25519Verify, [
    encode_verify_triple_item(ed_pk, ed_msg, ed_sig),
    encode_verify_triple_item(ed_pk, ed_msg, bad_ed_sig_arr.unsafe_reinterpret_as_bytes()),
  ]).unwrap()
  assert_eq(ed_rec.verdicts[0].code, VERDICT_OK)
  assert_eq(ed_rec.verdicts[1].code, VERDICT_INVALID_SIG)
  assert_eq(ed_rec.first_error_slot, 1)

  // 3. EcdsaSecp256k1Cip49 & EcdsaSecp256k1Der (frozen k1-priv1-sample).
  let k1_pub = hex_lit("0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798")
  let k1_dig = hex_lit("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf")
  let k1_sig64 = hex_lit("58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57")
  let k1_der = hex_lit("3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57")
  let bad_k1_dig = Bytes::make(32, b'\x01')

  let cip49_rec = run_batch_serial(EcdsaSecp256k1Cip49, [
    encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
    encode_verify_triple_item(k1_pub, bad_k1_dig, k1_sig64),
    encode_verify_triple_item(b"\x00", k1_dig, k1_sig64),
  ]).unwrap()
  assert_eq(cip49_rec.verdicts[0].code, VERDICT_OK)
  assert_eq(cip49_rec.verdicts[1].code, VERDICT_INVALID_SIG)
  assert_eq(cip49_rec.verdicts[2].code, VERDICT_MALFORMED_CRYPTO)
  assert_eq(cip49_rec.first_error_slot, 1)

  let k1_der_rec = run_batch_serial(EcdsaSecp256k1Der, [
    encode_verify_triple_item(k1_pub, k1_dig, k1_der),
    encode_verify_triple_item(k1_pub, bad_k1_dig, k1_der),
  ]).unwrap()
  assert_eq(k1_der_rec.verdicts[0].code, VERDICT_OK)
  assert_eq(k1_der_rec.verdicts[1].code, VERDICT_INVALID_SIG)

  // 4. EcdsaP256Der (frozen p256-rfc6979-a25-test).
  let p256_pub = hex_lit("0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6")
  let p256_dig = hex_lit("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08")
  let p256_der = hex_lit("3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083")
  let p256_rec = run_batch_serial(EcdsaP256Der, [
    encode_verify_triple_item(p256_pub, p256_dig, p256_der),
    encode_verify_triple_item(p256_pub, bad_k1_dig, p256_der),
  ]).unwrap()
  assert_eq(p256_rec.verdicts[0].code, VERDICT_OK)
  assert_eq(p256_rec.verdicts[1].code, VERDICT_INVALID_SIG)

  // 5. ConwayUtxoPrecheck (live 4-tx Conway benchmark items).
  let conway_items = @cardano_ledger.make_conway_precheck_benchmark_items(4, 25, 7UL)
  let cw_rec = run_batch_serial(ConwayUtxoPrecheck, conway_items).unwrap()
  assert_eq(cw_rec.first_error_slot, -1)
  assert_eq(cw_rec.item_count, 4)
  for i = 0; i < 4; i = i + 1 {
    assert_eq(cw_rec.verdicts[i].code, VERDICT_OK)
  }
}

///|
test "e2: direction-indexed HostToWorkerMsg & WorkerToHostMsg reject cross-direction and unknown opcodes" {
  // 1. Host -> Worker round-trips (ChunkReq & Shutdown)
  let req_msg = HostToWorkerMsg::ChunkReq(
    epoch=7UL,
    op=EcdsaSecp256k1Cip49,
    start_slot=4,
    items=[b"item-a", b"item-b"],
  )
  let req_bytes = encode_host_to_worker_msg(req_msg).unwrap()
  assert_eq(decode_host_to_worker_frame(req_bytes), Ok(req_msg))

  let shut_msg = HostToWorkerMsg::Shutdown(epoch=9UL)
  let shut_bytes = encode_host_to_worker_msg(shut_msg).unwrap()
  assert_eq(decode_host_to_worker_frame(shut_bytes), Ok(shut_msg))

  // 2. Worker -> Host round-trips (Ready, ChunkResp, Error)
  let ready_payload : SfmtReadyPayload = {
    worker_id: 2,
    pid: 4242,
    build_digest: Bytes::make(32, b'\x11'),
    table_digest: Bytes::make(32, b'\x22'),
  }
  let ready_msg = WorkerToHostMsg::Ready(epoch=0UL, payload=ready_payload)
  let ready_bytes = encode_worker_to_host_msg(ready_msg).unwrap()
  assert_eq(decode_worker_to_host_frame(ready_bytes), Ok(ready_msg))

  let resp_msg = WorkerToHostMsg::ChunkResp(
    epoch=7UL,
    op=Sha256,
    start_slot=0,
    verdicts=[{ slot: 0, code: VERDICT_OK, payload: Bytes::make(32, b'\xab') }],
  )
  let resp_bytes = encode_worker_to_host_msg(resp_msg).unwrap()
  assert_eq(decode_worker_to_host_frame(resp_bytes), Ok(resp_msg))

  let err_msg = WorkerToHostMsg::Error(epoch=7UL, detail="worker_trap")
  let err_bytes = encode_worker_to_host_msg(err_msg).unwrap()
  assert_eq(decode_worker_to_host_frame(err_bytes), Ok(err_msg))

  // 3. Cross-direction rejection (direction safety):
  // Worker -> Host frames MUST fail closed on decode_host_to_worker_frame
  assert_true(decode_host_to_worker_frame(ready_bytes) is Err(ProtocolError(_)))
  assert_true(decode_host_to_worker_frame(resp_bytes) is Err(ProtocolError(_)))
  assert_true(decode_host_to_worker_frame(err_bytes) is Err(ProtocolError(_)))

  // Host -> Worker frames MUST fail closed on decode_worker_to_host_frame
  assert_true(decode_worker_to_host_frame(req_bytes) is Err(ProtocolError(_)))
  assert_true(decode_worker_to_host_frame(shut_bytes) is Err(ProtocolError(_)))

  // 4. Unknown opcode tags fail closed on both channels
  assert_eq(HostToWorkerTag::from_wire_code(0), None)
  assert_eq(HostToWorkerTag::from_wire_code(1), None)
  assert_eq(HostToWorkerTag::from_wire_code(3), None)
  assert_eq(HostToWorkerTag::from_wire_code(5), None)
  assert_eq(HostToWorkerTag::from_wire_code(99), None)
  assert_eq(WorkerToHostTag::from_wire_code(0), None)
  assert_eq(WorkerToHostTag::from_wire_code(2), None)
  assert_eq(WorkerToHostTag::from_wire_code(4), None)
  assert_eq(WorkerToHostTag::from_wire_code(6), None)
  assert_eq(WorkerToHostTag::from_wire_code(65535), None)

  // 5. Unknown verdict status code inside ChunkResp fails closed
  let bad_verdict_frame = encode_chunk_resp_frame(
    7UL,
    MtOpKind::Sha256.wire_tag(),
    0,
    [{ slot: 0, code: 99, payload: b"" }],
  ).unwrap()
  assert_true(
    decode_worker_to_host_frame(bad_verdict_frame) is Err(ProtocolError(_)),
  )
}

///|
test "a8: verify_worker_ok_policy catches forged lying-worker OK verdict on invalid ECDSA signature" {
  // Real secp256k1 valid signature + 1-bit tampered invalid signature
  let k1_pub = hex_lit("032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645")
  let k1_dig = hex_lit("68e1e1c508c5328f049a312702dc07846d12e07d2bd9aadc7a83ea944a5eb8e7")
  let bad_k1_dig = hex_lit("68e1e1c508c5328f049a312702dc07846d12e07d2bd9aadc7a83ea944a5eb8e6")
  let k1_sig64 = hex_lit("a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e2265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7")
  let k1_der = hex_lit("3045022100a9844e02b907ba2ce659270475fcb32155e413669affef15a582642a72f66d3e02202265a3ee148d422a953f3ce53812b5fb379d7def9f39f5df91f7eb4bb65bf3e7")

  let valid_item = encode_verify_triple_item(k1_pub, k1_dig, k1_sig64)
  let invalid_item = encode_verify_triple_item(k1_pub, bad_k1_dig, k1_sig64)
  let items = [valid_item, invalid_item]

  // Honest worker verdicts pass both FullReverify and SpotCheckEvery(1)
  let honest_verdicts : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: b"valid" },
    { slot: 1, code: VERDICT_INVALID_SIG, payload: b"cip49_invalid" },
  ]
  assert_eq(
    verify_worker_ok_policy(FullReverify, EcdsaSecp256k1Cip49, 1UL, items, honest_verdicts),
    Ok(()),
  )
  assert_eq(
    verify_worker_ok_policy(SpotCheckEvery(1), EcdsaSecp256k1Cip49, 1UL, items, honest_verdicts),
    Ok(()),
  )

  // Lying worker (Quint C8 `lyingReply`): claims VERDICT_OK on slot 1 (invalid signature!)
  let lying_verdicts : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: b"valid" },
    { slot: 1, code: VERDICT_OK, payload: b"valid" },
  ]
  // Under TrustWorker (explicit assumption): unchecked
  assert_eq(
    verify_worker_ok_policy(TrustWorker, EcdsaSecp256k1Cip49, 1UL, items, lying_verdicts),
    Ok(()),
  )
  // Under FullReverify: CAUGHT and rejected fail-closed!
  match verify_worker_ok_policy(FullReverify, EcdsaSecp256k1Cip49, 1UL, items, lying_verdicts) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("lying worker"))
    Ok(_) => fail("expected ProtocolError catching lying worker under FullReverify, got Ok")
    Err(e) => fail("expected ProtocolError catching lying worker under FullReverify, got \{e}")
  }
  // Under SpotCheckEvery(1): CAUGHT and rejected fail-closed!
  match verify_worker_ok_policy(SpotCheckEvery(1), EcdsaSecp256k1Cip49, 1UL, items, lying_verdicts) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("lying worker"))
    Ok(_) => fail("expected ProtocolError catching lying worker under SpotCheckEvery(1), got Ok")
    Err(e) => fail("expected ProtocolError catching lying worker under SpotCheckEvery(1), got \{e}")
  }
  // Invalid stride <= 0 fails closed with InvalidConfig
  assert_true(
    verify_worker_ok_policy(SpotCheckEvery(0), EcdsaSecp256k1Cip49, 1UL, items, honest_verdicts)
    is Err(InvalidConfig(_)),
  )

  // Also test forged lying worker OK on EcdsaSecp256k1Der and tampered SHA-256 payload!
  let der_items = [encode_verify_triple_item(k1_pub, bad_k1_dig, k1_der)]
  let lying_der : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: b"valid" },
  ]
  assert_true(
    verify_worker_ok_policy(FullReverify, EcdsaSecp256k1Der, 1UL, der_items, lying_der)
    is Err(ProtocolError(_)),
  )
  let lying_sha : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: Bytes::make(32, b'\x00') },
  ]
  assert_true(
    verify_worker_ok_policy(FullReverify, Sha256, 1UL, [b"abc"], lying_sha)
    is Err(ProtocolError(_)),
  )
}
