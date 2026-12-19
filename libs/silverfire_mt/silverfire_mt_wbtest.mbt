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
    out.push(encode_verify_triple_item(hex_lit(pk), hex_lit(msg), hex_lit(sig)))
  }
  out
}

///|
fn assert_chunk_matches_serial_itemwise(
  op : MtOpKind,
  items : Array[Bytes],
) -> Unit raise {
  let chunk_res = eval_op_chunk(op, items)
  assert_eq(chunk_res.length(), items.length())
  for i = 0; i < items.length(); i = i + 1 {
    let expected = eval_op_item(op, items[i])
    assert_eq(chunk_res[i], expected)
  }
}

///|
test "R9 wire tags 7U Bip340SchnorrVerify (exact) and 8U Bip340SchnorrBatchProbabilistic (opt-in) and default chunk sizes" {
  assert_eq(MtOpKind::Bip340SchnorrVerify.wire_tag(), 7U)
  assert_eq(MtOpKind::from_wire_tag(7U), Some(MtOpKind::Bip340SchnorrVerify))
  assert_eq(MtOpKind::Bip340SchnorrBatchProbabilistic.wire_tag(), 8U)
  assert_eq(
    MtOpKind::from_wire_tag(8U),
    Some(MtOpKind::Bip340SchnorrBatchProbabilistic),
  )
  assert_eq(MtOpKind::from_wire_tag(9U), None)
  assert_eq(SFJ_BATCH_FLAG_EXACT_ONLY, 1)
  assert_eq(effective_bip340_flags(Bip340SchnorrVerify, 0), SFJ_BATCH_FLAG_EXACT_ONLY)
  assert_eq(
    effective_bip340_flags(Bip340SchnorrVerify, SFJ_BATCH_FLAG_EXACT_ONLY),
    SFJ_BATCH_FLAG_EXACT_ONLY,
  )
  assert_eq(effective_bip340_flags(Bip340SchnorrBatchProbabilistic, 0), 0)
  assert_eq(
    effective_bip340_flags(
      Bip340SchnorrBatchProbabilistic,
      SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
    SFJ_BATCH_FLAG_EXACT_ONLY,
  )
  assert_eq(MtOpKind::EcdsaSecp256k1Cip49.default_chunk_size(), 64)
  assert_eq(MtOpKind::EcdsaSecp256k1Der.default_chunk_size(), 64)
  assert_eq(MtOpKind::EcdsaP256Der.default_chunk_size(), 64)
  assert_eq(MtOpKind::Bip340SchnorrVerify.default_chunk_size(), 128)
  assert_eq(MtOpKind::Bip340SchnorrBatchProbabilistic.default_chunk_size(), 128)
  assert_eq(MtOpKind::Sha256.default_chunk_size(), 16)
  assert_eq(MtOpKind::ConwayUtxoPrecheck.default_chunk_size(), 16)
  // Wire roundtrip of HostToWorker ChunkReq for both exact 7U and probabilistic 8U BIP-340 ops.
  let v = wb_bip340_valid_items()
  for op_kind in [
    MtOpKind::Bip340SchnorrVerify,
    MtOpKind::Bip340SchnorrBatchProbabilistic,
  ] {
    let enc = encode_host_to_worker_msg(
      HostToWorkerMsg::ChunkReq(
        epoch=99UL,
        op=op_kind,
        start_slot=12,
        items=[v[0], v[1]],
      ),
    ).unwrap()
    match decode_host_to_worker_frame(enc) {
      Ok(HostToWorkerMsg::ChunkReq(epoch~, op~, start_slot~, items~)) => {
        assert_eq(epoch, 99UL)
        assert_eq(op, op_kind)
        assert_eq(start_slot, 12)
        assert_eq(items.length(), 2)
      }
      _ => fail("unexpected decode for BIP-340 frame")
    }
  }
}

///|
test "R9 ECDSA chunked Montgomery batch verify: all-valid, s=0, r=0, high-S, malformed, portable parity" {
  let k1_pub = hex_lit(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = hex_lit(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = hex_lit(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_s_zero_64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65010000000000000000000000000000000000000000000000000000000000000000",
  )
  let k1_r_zero_64 = hex_lit(
    "00000000000000000000000000000000000000000000000000000000000000003a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  // High-S (n - s): valid equation on curve, rejected by strict low-S.
  let k1_high_s_64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501c58718c2700754aab1ec3ef09c6f27e4327f4b5252462af28750072b5f8006ea",
  )
  let k1_high_s_der = hex_lit(
    "3045022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501022100c58718c2700754aab1ec3ef09c6f27e4327f4b5252462af28750072b5f8006ea",
  )
  let k1_s_zero_der = hex_lit(
    "3025022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501020100",
  )
  let k1_s_ge_n_64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
  )

  let cip49_items : Array[Bytes] = [
    encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
    encode_verify_triple_item(k1_pub, k1_dig, k1_s_zero_64),
    encode_verify_triple_item(k1_pub, k1_dig, k1_r_zero_64),
    encode_verify_triple_item(k1_pub, k1_dig, k1_high_s_64),
    encode_verify_triple_item(k1_pub, k1_dig, k1_s_ge_n_64),
    encode_verify_triple_item(k1_pub, flip_first_byte(k1_dig), k1_sig64),
    encode_verify_triple_item(b"\x02\x00", k1_dig, k1_sig64),
    b"\xff\x00", // malformed verify triple
    encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
  ]
  assert_chunk_matches_serial_itemwise(EcdsaSecp256k1Cip49, cip49_items)
  assert_eq(
    eval_chunk_crypto_portable(EcdsaSecp256k1Cip49, cip49_items),
    eval_op_chunk(EcdsaSecp256k1Cip49, cip49_items),
  )

  let der_items : Array[Bytes] = [
    encode_verify_triple_item(k1_pub, k1_dig, k1_der),
    encode_verify_triple_item(k1_pub, k1_dig, k1_s_zero_der),
    encode_verify_triple_item(k1_pub, k1_dig, k1_high_s_der),
    encode_verify_triple_item(k1_pub, flip_first_byte(k1_dig), k1_der),
    encode_verify_triple_item(k1_pub, k1_dig, b"\x30\x00"),
    b"\x01\x02",
    encode_verify_triple_item(k1_pub, k1_dig, k1_der),
  ]
  assert_chunk_matches_serial_itemwise(EcdsaSecp256k1Der, der_items)

  let p256_pub = hex_lit(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = hex_lit(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = hex_lit(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let p256_s_zero_der = hex_lit(
    "3026022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367020100",
  )
  let p256_items : Array[Bytes] = [
    encode_verify_triple_item(p256_pub, p256_dig, p256_der),
    encode_verify_triple_item(p256_pub, p256_dig, p256_s_zero_der),
    encode_verify_triple_item(p256_pub, flip_first_byte(p256_dig), p256_der),
    encode_verify_triple_item(p256_pub, p256_dig, b"\x30\x01\x00"),
    encode_verify_triple_item(b"\x04\x00", p256_dig, p256_der),
    b"\xaa",
    encode_verify_triple_item(p256_pub, p256_dig, p256_der),
  ]
  assert_chunk_matches_serial_itemwise(EcdsaP256Der, p256_items)
  assert_eq(
    eval_chunk_crypto_portable(EcdsaP256Der, p256_items),
    eval_op_chunk(EcdsaP256Der, p256_items),
  )
}

///|
test "R9 BIP-340 exact default vs opt-in probabilistic 128-bit batch MSM: all-valid, 1-bad localization, multi-bad, s=0/malformed, entropy-failure fallback" {
  let base = wb_bip340_valid_items()

  // 1. Small chunk (< 4 -> direct serial on both exact and opt-in probabilistic ops)
  assert_chunk_matches_serial_itemwise(Bip340SchnorrVerify, [base[0], base[1], base[2]])
  assert_chunk_matches_serial_itemwise(
    Bip340SchnorrBatchProbabilistic,
    [base[0], base[1], base[2]],
  )

  // 2. All-valid chunk of 32 items:
  //    - Default Bip340SchnorrVerify runs 100% exact per-index (SFJ_BATCH_FLAG_EXACT_ONLY).
  //    - Opt-in Bip340SchnorrBatchProbabilistic / eval_op_chunk_probabilistic_bip340 runs
  //      randomized 128-bit GLV Pippenger XYZZ MSM.
  let valid32 : Array[Bytes] = []
  for i = 0; i < 32; i = i + 1 {
    valid32.push(base[i % base.length()])
  }
  let res_exact = eval_op_chunk(Bip340SchnorrVerify, valid32)
  let res_prob = eval_op_chunk(Bip340SchnorrBatchProbabilistic, valid32)
  let res_prob_helper = eval_op_chunk_probabilistic_bip340(valid32)
  assert_eq(res_exact.length(), 32)
  assert_eq(res_prob, res_exact)
  assert_eq(res_prob_helper, res_exact)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(res_exact[i], (VERDICT_OK, b"valid"))
    assert_eq(res_exact[i], eval_op_item(Bip340SchnorrVerify, valid32[i]))
  }

  // 3. Entropy-failure fallback control on opt-in probabilistic route (flags=SFJ_BATCH_FLAG_EXACT_ONLY)
  let res_prob_no_rng = eval_op_chunk_with_flags(
    Bip340SchnorrBatchProbabilistic,
    valid32,
    SFJ_BATCH_FLAG_EXACT_ONLY,
  )
  assert_eq(res_prob_no_rng, res_exact)
  // Exact op is invariant to caller flags (always exact).
  assert_eq(
    eval_op_chunk_with_flags(Bip340SchnorrVerify, valid32, 0),
    eval_op_chunk_with_flags(
      Bip340SchnorrVerify,
      valid32,
      SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
  )

  // Canonical digest domain-separates exact (7U) from opt-in probabilistic (8U) receipts.
  let ser_exact = run_batch_serial(Bip340SchnorrVerify, valid32).unwrap()
  let ser_prob = run_batch_serial(Bip340SchnorrBatchProbabilistic, valid32).unwrap()
  assert_eq(ser_exact.verdicts, ser_prob.verdicts)
  assert_true(ser_exact.canonical_digest != ser_prob.canonical_digest)

  // 4. 1-bad-sig-in-chunk exact index localization (index 0, middle 13, last 31)
  let bad_tv0 = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    flip_first_byte(
      hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    ),
    hex_lit(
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
    let got_exact = eval_op_chunk(Bip340SchnorrVerify, one_bad)
    let got_prob = eval_op_chunk_probabilistic_bip340(one_bad)
    let got_prob_no_rng = eval_op_chunk_with_flags(
      Bip340SchnorrBatchProbabilistic,
      one_bad,
      SFJ_BATCH_FLAG_EXACT_ONLY,
    )
    assert_eq(got_exact, got_prob)
    assert_eq(got_prob, got_prob_no_rng)
    for i = 0; i < 32; i = i + 1 {
      if i == bad_pos {
        assert_eq(got_exact[i], (VERDICT_INVALID_SIG, b"bip340_invalid"))
      } else {
        assert_eq(got_exact[i], (VERDICT_OK, b"valid"))
      }
    }
  }

  // 5. Multi-bad + s=0 + odd R.y (TV06) + off-curve pk (TV05) + r>=p + s>=n + malformed framing
  let tv05_offcurve = encode_verify_triple_item(
    hex_lit("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34"),
    hex_lit("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
    hex_lit(
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
    ),
  )
  let tv06_odd_ry = encode_verify_triple_item(
    hex_lit("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659"),
    hex_lit("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
    hex_lit(
      "fff97bd5755eeea420453a14355235d382f6472f8568a18b2f057a14602975563cc27944640ac607cd107ae10923d9ef7a73c643e166be5ebeafa34b1ac553e2",
    ),
  )
  let s_zero_item = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_lit(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca82150000000000000000000000000000000000000000000000000000000000000000",
    ),
  )
  let r_ge_p_item = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_lit(
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f25f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
  )
  let s_ge_n_item = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_lit(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca8215fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
    ),
  )
  let bad_pk_len = encode_verify_triple_item(b"\x01\x02", b"hi", Bytes::make(64, b'\x01'))
  let bad_sig_len = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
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
  assert_chunk_matches_serial_itemwise(Bip340SchnorrVerify, mixed)
  assert_chunk_matches_serial_itemwise(Bip340SchnorrBatchProbabilistic, mixed)
  assert_eq(
    eval_op_chunk_probabilistic_bip340(mixed),
    eval_op_chunk(Bip340SchnorrVerify, mixed),
  )
  assert_eq(
    eval_op_chunk_with_flags(
      Bip340SchnorrBatchProbabilistic,
      mixed,
      SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
    eval_op_chunk(Bip340SchnorrBatchProbabilistic, mixed),
  )
}

///|
test "SFC-016: explicit serial pool emits route=serial and clone3 failure classes are distinct" {
  match classify_clone3_spawn_error(-38, SFMT_SPAWN_FAIL_CLONE3_ENOSYS, "enosys") {
    WorkerRouteUnavailable(SyscallUnavailable, -38, _) => ()
    other => fail("expected SyscallUnavailable, got \{other}")
  }
  match classify_clone3_spawn_error(-1, SFMT_SPAWN_FAIL_CLONE3_EPERM, "eperm") {
    WorkerRouteUnavailable(PolicyDenied, -1, _) => ()
    other => fail("expected PolicyDenied, got \{other}")
  }
  match classify_clone3_spawn_error(-22, SFMT_SPAWN_FAIL_CLONE3_EINVAL, "einval") {
    WorkerRouteUnavailable(UnsupportedAbi, -22, _) => ()
    other => fail("expected UnsupportedAbi, got \{other}")
  }
  match classify_clone3_spawn_error(-13, SFMT_SPAWN_FAIL_EXEC, "eacces") {
    SpawnFailed(_) => ()
    other => fail("expected SpawnFailed for non-clone3 exec error, got \{other}")
  }

  let pool = MtPool::open_serial(chunk_size=8, deadline_ms=5000).unwrap()
  assert_eq(pool.route(), Serial)
  let rec = pool.run_batch(Sha256, [b"one", b"two"]).unwrap()
  assert_eq(rec.route, Serial)
  assert_eq(rec.route_marker(), "route=serial")
  pool.close()

  let ser = run_batch_serial(Sha256, [b"one", b"two"]).unwrap()
  assert_eq(ser.route, Serial)
  assert_eq(ser.route_marker(), "route=serial")
  assert_eq(ser.canonical_digest, rec.canonical_digest)
}

///|
test "Q10-11: sfmt_crypto_domain_pack_json declares schema, x-ecdsa.assumption, and zero L3 kinds" {
  let raw = sfmt_crypto_domain_pack_json()
  assert_eq(SFMT_CRYPTO_DOMAIN_PACK_SCHEMA, "silverfire-domain-pack/1")
  assert_eq(SFMT_CRYPTO_ECDSA_ASSUMPTION_FIELD, "x-ecdsa.assumption")
  assert_true(raw.contains("\"schema\": \"silverfire-domain-pack/1\""))
  assert_true(raw.contains("\"pack_name\": \"selune-crypto-mt\""))
  assert_true(raw.contains("\"name\": \"x-ecdsa.assumption\""))
  assert_true(raw.contains("\"type\": \"enum(A1|A2|A3|A4|A5)\""))
  assert_true(raw.contains("\"checking_effect\": \"trust-assumption-binding\""))
  assert_true(raw.contains("\"check_id\": \"WD-ABI-001\""))
  assert_false(raw.contains("\"level\": \"L3\""))
  assert_false(raw.contains("\"disables_core_check\": true"))
}
