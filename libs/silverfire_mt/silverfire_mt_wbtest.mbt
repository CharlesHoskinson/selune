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
  let bdig = sfmt_sha256_bytes(b"test-worker-exe-sha256-vector")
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
    sfmt_bytes_to_hex(r_serial.verdicts[0].payload),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sfmt_bytes_to_hex(r_serial.verdicts[1].payload),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  // W=1 pool runs directly in-process with identical canonical_digest and monotonic epochs.
  clear_op_handlers()
  let pool = match MtPool::open(MtBatchConfig::default(workers=1, chunk_size=8)) {
    Ok(p) => p
    Err(_) => fail("W=1 pool open failed")
  }
  let r1 = match pool.run_batch(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("W=1 run_batch 1 failed")
  }
  // Unregistered domain opcode MUST fail closed cleanly with VERDICT_NOT_LINKED_YET!
  let r2 = match pool.run_batch(EcdsaSecp256k1Cip49, [b"item0", b"item1"]) {
    Ok(r) => r
    Err(_) => fail("W=1 run_batch 2 failed")
  }
  assert_eq(r1.epoch, 1UL)
  assert_eq(r2.epoch, 2UL)
  assert_eq(r1.canonical_digest, r_serial.canonical_digest)
  assert_eq(r1.verdicts, r_serial.verdicts)
  assert_eq(r2.first_error_slot, 0)
  assert_eq(r2.verdicts[0].code, VERDICT_NOT_LINKED_YET)
  assert_eq(r2.verdicts[1].code, VERDICT_NOT_LINKED_YET)
  pool.close()
  pool.close() // idempotent close
  match pool.run_batch(Sha256, items) {
    Err(InvalidConfig(_)) => ()
    _ => fail("run_batch on closed pool must fail")
  }
}

///|
fn wb_mock_triple_eval_item(item : Bytes) -> (Int, Bytes) {
  match decode_verify_triple_item(item) {
    Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, msg, sig)) => {
      if pk.length() == 0 || sig.length() != 32 {
        return (VERDICT_MALFORMED_CRYPTO, b"mock_malformed")
      }
      let h = Sha256Hasher::new()
      h.update(pk)
      h.update(msg)
      if h.finalize_bytes() == sig {
        (VERDICT_OK, b"valid")
      } else {
        (VERDICT_INVALID_SIG, b"mock_invalid")
      }
    }
  }
}

///|
fn wb_make_mock_triple(pk : Bytes, msg : Bytes, valid : Bool) -> Bytes {
  let h = Sha256Hasher::new()
  h.update(pk)
  h.update(msg)
  let expected_sig = h.finalize_bytes()
  let sig = if valid { expected_sig } else { flip_first_byte(expected_sig) }
  encode_verify_triple_item(pk, msg, sig)
}

///|
test "Q10-07 pluggable opcode registry: built-in Sha256, unregistered fail-closed, and custom registered handlers" {
  clear_op_handlers()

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

  // 2. Built-in Sha256 is always registered and cannot be overridden.
  assert_true(has_op_handler(Sha256))
  assert_true(
    register_op_handler(Sha256, MtOpHandler::from_item_fn(wb_mock_triple_eval_item))
    is Err(InvalidConfig(_)),
  )

  // 3. Every unregistered domain opcode fails closed with VERDICT_NOT_LINKED_YET (never VERDICT_OK!).
  for op in [
    MtOpKind::Ed25519Verify,
    MtOpKind::EcdsaSecp256k1Cip49,
    MtOpKind::EcdsaSecp256k1Der,
    MtOpKind::EcdsaP256Der,
    MtOpKind::ConwayUtxoPrecheck,
    MtOpKind::Bip340SchnorrVerify,
    MtOpKind::Bip340SchnorrBatchProbabilistic,
  ] {
    assert_false(has_op_handler(op))
    let (c, _) = eval_op_item(op, b"any-payload")
    assert_eq(c, VERDICT_NOT_LINKED_YET)
    let rec = run_batch_serial(op, [b"a", b"b"]).unwrap()
    assert_eq(rec.first_error_slot, 0)
    assert_eq(rec.verdicts[0].code, VERDICT_NOT_LINKED_YET)
    assert_eq(rec.verdicts[1].code, VERDICT_NOT_LINKED_YET)
  }

  // 4. Registering a domain-neutral custom handler enables item + chunk + serial batch evaluation.
  assert_true(
    register_op_handler(
      Ed25519Verify,
      MtOpHandler::from_item_fn(wb_mock_triple_eval_item),
    )
      is Ok(_),
  )
  assert_true(has_op_handler(Ed25519Verify))
  let ok_item = wb_make_mock_triple(b"pk-1", b"hello-mt", true)
  let bad_item = wb_make_mock_triple(b"pk-1", b"hello-mt", false)
  let mal_item = encode_verify_triple_item(b"", b"hello-mt", b"short")
  let bad_frame = b"\xff\x00"
  let rec = run_batch_serial(
    Ed25519Verify,
    [ok_item, bad_item, mal_item, bad_frame],
  ).unwrap()
  assert_eq(rec.verdicts[0].code, VERDICT_OK)
  assert_eq(rec.verdicts[1].code, VERDICT_INVALID_SIG)
  assert_eq(rec.verdicts[2].code, VERDICT_MALFORMED_CRYPTO)
  assert_eq(rec.verdicts[3].code, VERDICT_INVALID_ITEM)
  assert_eq(rec.first_error_slot, 1)

  // 5. Unregistering restores fail-closed VERDICT_NOT_LINKED_YET behavior immediately.
  unregister_op_handler(Ed25519Verify)
  assert_false(has_op_handler(Ed25519Verify))
  assert_eq(eval_op_item(Ed25519Verify, ok_item).0, VERDICT_NOT_LINKED_YET)
  clear_op_handlers()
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
test "a8: verify_worker_ok_policy catches forged lying-worker OK verdict on registered opcode and SHA-256" {
  clear_op_handlers()
  let _ = register_op_handler(
    EcdsaSecp256k1Cip49,
    MtOpHandler::from_item_fn(wb_mock_triple_eval_item),
  ).unwrap()

  let valid_item = wb_make_mock_triple(b"pk-a8", b"msg-a8", true)
  let invalid_item = wb_make_mock_triple(b"pk-a8", b"msg-a8", false)
  let items = [valid_item, invalid_item]

  // Honest worker verdicts pass both FullReverify and SpotCheckEvery(1)
  let honest_verdicts : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: b"valid" },
    { slot: 1, code: VERDICT_INVALID_SIG, payload: b"mock_invalid" },
  ]
  assert_eq(
    verify_worker_ok_policy(FullReverify, EcdsaSecp256k1Cip49, 1UL, items, honest_verdicts),
    Ok(()),
  )
  assert_eq(
    verify_worker_ok_policy(SpotCheckEvery(1), EcdsaSecp256k1Cip49, 1UL, items, honest_verdicts),
    Ok(()),
  )

  // Lying worker (Quint C8 `lyingReply`): claims VERDICT_OK on slot 1 (invalid item!)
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

  // Unregistered opcode: lying worker claiming VERDICT_OK MUST be caught by FullReverify!
  let lying_unreg : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: b"valid" },
  ]
  assert_true(
    verify_worker_ok_policy(FullReverify, EcdsaSecp256k1Der, 1UL, [valid_item], lying_unreg)
    is Err(ProtocolError(_)),
  )
  // Tampered SHA-256 payload MUST be caught by FullReverify!
  let lying_sha : Array[MtSlotVerdict] = [
    { slot: 0, code: VERDICT_OK, payload: Bytes::make(32, b'\x00') },
  ]
  assert_true(
    verify_worker_ok_policy(FullReverify, Sha256, 1UL, [b"abc"], lying_sha)
    is Err(ProtocolError(_)),
  )
  clear_op_handlers()
}

///|
fn wb_bip340_sample_items() -> Array[Bytes] {
  [
    wb_make_mock_triple(b"pk-0", b"msg-0", true),
    wb_make_mock_triple(b"pk-1", b"msg-1", true),
    wb_make_mock_triple(b"pk-2", b"msg-2", true),
    wb_make_mock_triple(b"pk-3", b"msg-3", true),
    wb_make_mock_triple(b"pk-4", b"msg-4", true),
  ]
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
  // Wire roundtrip of HostToWorker ChunkReq for both exact 7U and probabilistic 8U ops.
  let v = wb_bip340_sample_items()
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
test "R9 pluggable chunk evaluator: exact vs probabilistic flags, localization, arity guard, and portable parity" {
  clear_op_handlers()
  let observed_flags : Array[Int] = []
  let chunk_eval = fn(items : Array[Bytes], flags : Int) -> Array[(Int, Bytes)] {
    observed_flags.push(flags)
    items.map(wb_mock_triple_eval_item)
  }
  let handler = MtOpHandler::from_chunk_and_item(wb_mock_triple_eval_item, chunk_eval)
  let _ = register_op_handler(Bip340SchnorrVerify, handler).unwrap()
  let _ = register_op_handler(Bip340SchnorrBatchProbabilistic, handler).unwrap()

  let base = wb_bip340_sample_items()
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
  // Bip340SchnorrVerify forces SFJ_BATCH_FLAG_EXACT_ONLY (1); probabilistic passes 0.
  assert_eq(observed_flags[0], SFJ_BATCH_FLAG_EXACT_ONLY)
  assert_eq(observed_flags[1], 0)
  assert_eq(observed_flags[2], 0)

  // Canonical digest domain-separates exact (7U) from opt-in probabilistic (8U) receipts.
  let ser_exact = run_batch_serial(Bip340SchnorrVerify, valid32).unwrap()
  let ser_prob = run_batch_serial(Bip340SchnorrBatchProbabilistic, valid32).unwrap()
  assert_eq(ser_exact.verdicts, ser_prob.verdicts)
  assert_true(ser_exact.canonical_digest != ser_prob.canonical_digest)

  // Exact index localization across mixed valid, invalid, malformed, and truncated items.
  let bad_item = wb_make_mock_triple(b"pk-bad", b"msg-bad", false)
  let mal_item = encode_verify_triple_item(b"", b"msg", b"short")
  let mixed : Array[Bytes] = [
    base[0],
    bad_item,
    base[1],
    mal_item,
    b"\xde\xad",
    base[2],
  ]
  assert_chunk_matches_serial_itemwise(Bip340SchnorrVerify, mixed)
  assert_chunk_matches_serial_itemwise(Bip340SchnorrBatchProbabilistic, mixed)
  assert_eq(
    eval_op_chunk_with_flags(
      Bip340SchnorrBatchProbabilistic,
      mixed,
      SFJ_BATCH_FLAG_EXACT_ONLY,
    ),
    eval_op_chunk(Bip340SchnorrVerify, mixed),
  )

  // Negative control: buggy chunk handler returning wrong arity fails closed!
  let _ = register_op_handler(
    EcdsaP256Der,
    MtOpHandler::from_chunk_and_item(
      wb_mock_triple_eval_item,
      fn(_items, _flags) { [] },
    ),
  ).unwrap()
  let bad_arity = eval_op_chunk(EcdsaP256Der, [base[0], base[1]])
  assert_eq(bad_arity.length(), 2)
  assert_eq(bad_arity[0].0, VERDICT_INVALID_ITEM)
  assert_eq(bad_arity[1].0, VERDICT_INVALID_ITEM)

  clear_op_handlers()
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

///|
test "Q14-07: sfmt_crypto_domain_pack_json wires complete 6-stage pipeline (stage-1..stage-6)" {
  let raw = sfmt_crypto_domain_pack_json()
  let stages = sfmt_crypto_pipeline_stage_ids()
  assert_eq(stages.length(), 7)
  assert_eq(
    stages,
    [
      "stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6",
    ],
  )
  assert_true(raw.contains("\"pipeline_stages\""))
  for st in stages {
    assert_true(raw.contains("\"stage_id\": \"" + st + "\""))
  }
  assert_true(raw.contains("\"parent_stage\": \"run-open\""))
  assert_true(raw.contains("\"parent_stage\": \"stage-4a\""))
  assert_true(raw.contains("\"parent_stage\": \"stage-4b\""))
  assert_true(raw.contains("\"parent_stage\": \"stage-5\""))
  assert_true(raw.contains("\"control_id\": \"NC-MT-OMIT-STAGE-4B\""))
  assert_true(raw.contains("\"control_id\": \"NC-MT-OMIT-STAGE-6\""))
  assert_true(raw.contains("\"jasmin_lanes\""))
  assert_true(raw.contains("\"lane_id\": \"jasmin-x86_64-rewrite\""))
  assert_true(raw.contains("\"lane_id\": \"jasmin-aarch64-l1\""))
  assert_true(raw.contains("\"arch\": \"aarch64\""))
  assert_true(raw.contains("\"max_level\": \"L1\""))
  assert_true(raw.contains("\"rewrite_lane_enabled\": false"))
  assert_false(raw.contains("\"level\": \"L3\""))
}
