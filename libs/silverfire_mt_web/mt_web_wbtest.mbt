///|
/// Portable whitebox tests for `hoskinson/silverfire_mt_web@0.3.0` (ALL 4 targets:
/// `native`, `wasm`, `wasm-gc`, `js`):
/// - SFMT binary wire framing encode/decode & untrusted-input fuzz rejection
/// - READY handshake validation & digest mismatch rejection
/// - Poison-initialized SlotAccumulator (stale-epoch ignore, duplicate/overlap/gap rejection)
/// - W-invariant & chunk-size-invariant parity (`chunk ∈ {1, 8, 16, 32}`) vs serial reference
/// - Pluggable `verify_fn` with non-zero deterministic error codes & exact `first_error_slot`
/// - Binary `merge_response_bundle_binary` & `SFMR` receipt roundtrip

///|
fn make_synthetic_item(idx : Int32, size : Int32) -> Bytes {
  let out = FixedArray::make(size, b'\x00')
  for i = 0; i < size; i = i + 1 {
    out[i] = ((idx * 37 + i * 13 + 7) & 0xFF).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn flip_byte(src : Bytes, idx : Int32, mask : Int32) -> Bytes {
  let out = FixedArray::make(src.length(), b'\x00')
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out[idx] = (out[idx].to_int() ^ mask).to_byte()
  Bytes::from_array(out)
}

///|
test "config validation enforces bounded workers, chunk_size, and deadline" {
  assert_true(MtBatchConfig::default().validate() is Ok(_))
  assert_eq(
    MtBatchConfig::default(deadline_ms=0).validate().unwrap().deadline_ms,
    30_000,
  )
  assert_true(
    MtBatchConfig::default(workers=0).validate() is Err(InvalidConfig(_)),
  )
  assert_true(
    MtBatchConfig::default(workers=33).validate() is Err(InvalidConfig(_)),
  )
  assert_true(
    MtBatchConfig::default(chunk_size=0).validate() is Err(InvalidConfig(_)),
  )
  assert_true(
    MtBatchConfig::default(chunk_size=257).validate() is Err(InvalidConfig(_)),
  )
  assert_true(
    MtBatchConfig::default(deadline_ms=-1).validate() is Err(InvalidConfig(_)),
  )
}

///|
test "SFMT header, READY handshake, SHUTDOWN, and ERROR framing roundtrip + untrusted rejection" {
  // READY handshake roundtrip & verification
  let ready_bytes = worker_warmup_ready_frame(7UL, 3U, 4242U).unwrap()
  assert_eq(ready_bytes.length(), SFMT_HEADER_BYTES + SFMT_READY_PAYLOAD_BYTES)
  let hs = decode_ready_frame(ready_bytes).unwrap()
  assert_eq(hs.epoch, 7UL)
  assert_eq(hs.worker_id, 3U)
  assert_eq(hs.pid, 4242U)
  assert_eq(hs.build_digest, kernel_build_digest())
  assert_eq(hs.table_digest, kernel_table_digest())
  assert_true(
    verify_ready_handshake(hs, kernel_build_digest(), kernel_table_digest())
    is Ok(_),
  )

  // Digest mismatch MUST return typed HandshakeMismatch
  assert_true(
    verify_ready_handshake(
      hs,
      flip_byte(kernel_build_digest(), 0, 1),
      kernel_table_digest(),
    )
    is Err(HandshakeMismatch(_)),
  )
  assert_true(
    verify_ready_handshake(
      hs,
      kernel_build_digest(),
      flip_byte(kernel_table_digest(), 31, 1),
    )
    is Err(HandshakeMismatch(_)),
  )

  // Corrupt magic, version, msg_type, truncation, trailing bytes -> ProtocolError
  assert_true(
    decode_ready_frame(flip_byte(ready_bytes, 0, 1)) is Err(ProtocolError(_)),
  )
  assert_true(
    decode_ready_frame(flip_byte(ready_bytes, 4, 1)) is Err(ProtocolError(_)),
  )
  assert_true(
    decode_ready_frame(flip_byte(ready_bytes, 6, 0xFF)) is Err(ProtocolError(_)),
  )
  assert_true(
    decode_ready_frame(slice_bytes(ready_bytes, 0, 20)) is Err(ProtocolError(_)),
  )
  assert_true(
    decode_ready_frame(slice_bytes(ready_bytes, 0, ready_bytes.length() - 1))
    is Err(ProtocolError(_)),
  )
  let with_trailing : Array[Byte] = []
  push_raw_bytes(with_trailing, ready_bytes)
  with_trailing.push(b'\xAA')
  assert_true(
    decode_ready_frame(Bytes::from_array(with_trailing))
    is Err(ProtocolError(_)),
  )

  // Oversized payload_len (> 4 MiB) rejected at header decode
  let fake_hdr_arr : Array[Byte] = []
  push_u32_le(fake_hdr_arr, SFMT_MAGIC)
  push_u16_le(fake_hdr_arr, SFMT_VERSION)
  push_u16_le(fake_hdr_arr, MtMsgType::ChunkReq.to_wire_u16())
  push_u64_le(fake_hdr_arr, 1UL)
  push_u32_le(fake_hdr_arr, Sha256.to_wire_u32())
  push_u32_le(fake_hdr_arr, 0U)
  push_u32_le(fake_hdr_arr, 1U)
  push_u32_le(fake_hdr_arr, (MAX_FRAME_BYTES + 1).reinterpret_as_uint())
  assert_true(
    decode_header(Bytes::from_array(fake_hdr_arr)) is Err(ProtocolError(_)),
  )

  // SHUTDOWN & ERROR roundtrip
  let shut = encode_shutdown_frame(99UL)
  assert_eq(shut.length(), SFMT_HEADER_BYTES)
  assert_eq(decode_shutdown_frame(shut).unwrap(), 99UL)

  let err_f : WorkerErrorFrame = {
    epoch: 12UL,
    worker_id: 4,
    start_slot: 32,
    item_count: 16,
    error_code: 9,
    message: "worker crashed cleanly",
  }
  let err_bytes = encode_error_frame(err_f).unwrap()
  assert_eq(decode_error_frame(err_bytes).unwrap(), err_f)
}

///|
test "CHUNK_REQ / CHUNK_RESP framing and out-of-order W/chunk-invariant merge match serial reference" {
  let items : Array[Bytes] = []
  for i = 0; i < 67; i = i + 1 {
    items.push(make_synthetic_item(i, i * 19 % 128))
  }
  let serial = run_batch_serial(Sha256, items).unwrap()
  assert_eq(serial.item_count, 67)
  assert_eq(serial.first_error_slot, -1)
  assert_eq(serial.canonical_digest.length(), 32)
  assert_eq(serial.verdicts[0].payload, @codec.sha256_bytes(items[0]))

  // Test chunk sizes 1, 8, 16, 32 delivered in REVERSE order (simulating out-of-order workers)
  let chunk_sizes = [1, 8, 16, 32]
  for ci = 0; ci < chunk_sizes.length(); ci = ci + 1 {
    let cs = chunk_sizes[ci]
    let resp_frames : Array[Bytes] = []
    let mut start = 0
    while start < items.length() {
      let end_idx = if start + cs < items.length() {
        start + cs
      } else {
        items.length()
      }
      let slice : Array[Bytes] = []
      for k = start; k < end_idx; k = k + 1 {
        slice.push(items[k])
      }
      let req_frame = encode_chunk_request_frame({
        epoch: 42UL,
        op: Sha256,
        start_slot: start,
        items: slice,
      }).unwrap()
      let resp_frame = execute_chunk_frame_binary(req_frame)
      resp_frames.push(resp_frame)
      start = end_idx
    }
    // Reverse frames to prove merge order is strictly slot-ordered, not arrival-ordered!
    let reversed : Array[Bytes] = []
    for ri = resp_frames.length() - 1; ri >= 0; ri = ri - 1 {
      reversed.push(resp_frames[ri])
    }
    // Inject a stale-epoch frame (epoch 41 < 42) — MUST be safely ignored!
    let stale_req = encode_chunk_request_frame({
      epoch: 41UL,
      op: Sha256,
      start_slot: 0,
      items: [b"stale-data"],
    }).unwrap()
    reversed.push(execute_chunk_frame_binary(stale_req))

    let merged = merge_chunk_response_frames(
      42UL,
      Sha256,
      items.length(),
      8,
      cs,
      reversed,
    ).unwrap()
    assert_eq(merged.first_error_slot, serial.first_error_slot)
    assert_eq(merged.canonical_digest, serial.canonical_digest)
    assert_eq(merged.verdicts, serial.verdicts)

    // Also verify binary merge bundle + SFMR receipt roundtrip!
    let bundle : Array[Byte] = []
    push_u64_le(bundle, 42UL)
    push_u32_le(bundle, Sha256.to_wire_u32())
    push_u32_le(bundle, items.length().reinterpret_as_uint())
    push_u32_le(bundle, 8U)
    push_u32_le(bundle, cs.reinterpret_as_uint())
    push_u32_le(bundle, reversed.length().reinterpret_as_uint())
    for k = 0; k < reversed.length(); k = k + 1 {
      push_u32_le(bundle, reversed[k].length().reinterpret_as_uint())
      push_raw_bytes(bundle, reversed[k])
    }
    let sfmr = merge_response_bundle_binary(Bytes::from_array(bundle))
    let decoded_receipt = decode_batch_receipt_bytes(sfmr).unwrap()
    assert_eq(decoded_receipt, merged)
  }
}

///|
test "poison slot table rejects missing slots, duplicate slots, wrong op, and future epoch" {
  let req0 = encode_chunk_request_frame({
    epoch: 5UL,
    op: Sha256,
    start_slot: 0,
    items: [b"a", b"b"],
  }).unwrap()
  let resp0 = execute_chunk_frame_binary(req0)

  // Missing slots 2..4 -> ProtocolError
  assert_true(
    merge_chunk_response_frames(5UL, Sha256, 4, 2, 2, [resp0])
    is Err(ProtocolError(_)),
  )

  // Duplicate chunk for slots 0..2 -> ProtocolError
  assert_true(
    merge_chunk_response_frames(5UL, Sha256, 2, 2, 2, [resp0, resp0])
    is Err(ProtocolError(_)),
  )

  // Wrong op_kind -> ProtocolError
  assert_true(
    merge_chunk_response_frames(5UL, Ed25519Verify, 2, 2, 2, [resp0])
    is Err(ProtocolError(_)),
  )

  // Future epoch (6 > 5) -> ProtocolError
  let req_future = encode_chunk_request_frame({
    epoch: 6UL,
    op: Sha256,
    start_slot: 0,
    items: [b"a", b"b"],
  }).unwrap()
  let resp_future = execute_chunk_frame_binary(req_future)
  assert_true(
    merge_chunk_response_frames(5UL, Sha256, 2, 2, 2, [resp_future])
    is Err(ProtocolError(_)),
  )
}

///|
test "pluggable verify_fn preserves exact first_error_slot and canonical_digest across out-of-order chunks" {
  let items : Array[Bytes] = []
  for i = 0; i < 40; i = i + 1 {
    items.push(make_synthetic_item(i, 32))
  }
  // Custom verifier: fail slots where byte[0] % 7 == 0 (deterministic app error code 17)
  let custom_verify = fn(_op : MtOpKind, item : Bytes) -> (Int32, Bytes) {
    if item.length() > 0 && item[0].to_int() % 7 == 0 {
      (17, b"bad_sig")
    } else {
      (0, @codec.sha256_bytes(item))
    }
  }
  let serial = run_batch_serial_with(EcdsaSecp256k1Cip49, items, custom_verify).unwrap()
  assert_true(serial.first_error_slot >= 0)
  // Verify first_error_slot really is the lowest failing slot
  for i = 0; i < serial.first_error_slot; i = i + 1 {
    assert_eq(serial.verdicts[i].code, 0)
  }
  assert_eq(serial.verdicts[serial.first_error_slot].code, 17)

  // Execute in reversed 10-item chunks via execute_chunk_frame_with and merge
  let frames : Array[Bytes] = []
  for c = 3; c >= 0; c = c - 1 {
    let start = c * 10
    let sub : Array[Bytes] = []
    for k = 0; k < 10; k = k + 1 {
      sub.push(items[start + k])
    }
    let req = encode_chunk_request_frame({
      epoch: 100UL,
      op: EcdsaSecp256k1Cip49,
      start_slot: start,
      items: sub,
    }).unwrap()
    let resp = execute_chunk_frame_with(req, custom_verify).unwrap()
    frames.push(resp)
  }
  let merged = merge_chunk_response_frames(
    100UL,
    EcdsaSecp256k1Cip49,
    40,
    4,
    10,
    frames,
  ).unwrap()
  assert_eq(merged.first_error_slot, serial.first_error_slot)
  assert_eq(merged.canonical_digest, serial.canonical_digest)
  assert_eq(merged.verdicts, serial.verdicts)
}

///|
test "zero-copy Sha256 chunk fast path matches general path and rejects malformed frames" {
  let req = encode_chunk_request_frame({
    epoch: 77UL,
    op: Sha256,
    start_slot: 12,
    items: [b"", b"a", b"abc", make_synthetic_item(5, 513)],
  }).unwrap()
  let fast_resp = execute_chunk_frame_binary(req)
  let gen_resp = execute_chunk_frame_with(req, execute_item_builtin).unwrap()
  assert_eq(fast_resp, gen_resp)

  // Truncated CHUNK_REQ -> SFMT ERROR frame
  let err_trunc = execute_chunk_frame_binary(
    slice_bytes(req, 0, req.length() - 3),
  )
  assert_true(decode_error_frame(err_trunc) is Ok(_))

  // Trailing byte -> SFMT ERROR frame
  let extra : Array[Byte] = []
  push_raw_bytes(extra, req)
  extra.push(b'\x01')
  let err_trail = execute_chunk_frame_binary(Bytes::from_array(extra))
  assert_true(decode_error_frame(err_trail) is Ok(_))
}

///|
test "32-byte SFMT v1 wire header cross-check matches libs/silverfire_mt/wire.mbt byte-for-byte" {
  // Vector 1: exact golden header from libs/silverfire_mt/silverfire_mt_wbtest.mbt
  // (MSG_CHUNK_REQ=2, epoch=42UL, op=Sha256(1), start_slot=16, item_count=4, payload_len=15)
  let h1 = encode_header({
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: ChunkReq,
    epoch: 42UL,
    op_kind_raw: Sha256.to_wire_u32(),
    start_slot: 16U,
    item_count: 4U,
    payload_len: 15U,
  }).unwrap()
  assert_eq(h1.length(), 32)
  let expected1 : Bytes = Bytes::from_array([
    b'\x54', b'\x4D', b'\x46', b'\x53', // magic 0x53464D54 LE
     b'\x01', b'\x00', // version = 1 u16 LE
     b'\x02', b'\x00', // msg_type = ChunkReq (2) u16 LE
     b'\x2A', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', // epoch = 42 u64 LE
     b'\x01', b'\x00', b'\x00', b'\x00', // op_kind = Sha256 (1) u32 LE
     b'\x10', b'\x00', b'\x00', b'\x00', // start_slot = 16 u32 LE
     b'\x04', b'\x00', b'\x00', b'\x00', // item_count = 4 u32 LE
     b'\x0F', b'\x00', b'\x00', b'\x00', // payload_len = 15 u32 LE
  ])
  assert_eq(h1, expected1)
  let d1 = decode_header(expected1).unwrap()
  assert_eq(d1.epoch, 42UL)
  assert_eq(d1.op_kind_raw, 1U)
  assert_eq(d1.start_slot, 16U)
  assert_eq(d1.item_count, 4U)
  assert_eq(d1.payload_len, 15U)

  // Vector 2: high-entropy multi-byte LE lanes across all 32 bytes
  let h2 = encode_header({
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: ChunkResp,
    epoch: 0x0123456789ABCDEFUL,
    op_kind_raw: EcdsaP256Der.to_wire_u32(),
    start_slot: 0x00010203U,
    item_count: 0x00000040U,
    payload_len: 0x00001234U,
  }).unwrap()
  let expected2 : Bytes = Bytes::from_array([
    b'\x54', b'\x4D', b'\x46', b'\x53', // magic
     b'\x01', b'\x00', // version = 1
     b'\x03', b'\x00', // ChunkResp = 3
     b'\xEF', b'\xCD', b'\xAB', b'\x89', b'\x67', b'\x45', b'\x23', b'\x01', // epoch LE
     b'\x05', b'\x00', b'\x00', b'\x00', // EcdsaP256Der = 5
     b'\x03', b'\x02', b'\x01', b'\x00', // start_slot = 0x00010203 LE
     b'\x40', b'\x00', b'\x00', b'\x00', // item_count = 64 LE
     b'\x34', b'\x12', b'\x00', b'\x00', // payload_len = 0x1234 LE
  ])
  assert_eq(h2, expected2)

  // All 8 header mutation rejections matching libs/silverfire_mt/silverfire_mt_wbtest.mbt
  let mutations : Array[(Int32, Byte)] = [
    (0, b'\x00'), // corrupt magic
    (4, b'\x02'), // bad version = 2
    (6, b'\x09'), // bad msg_type = 9
    (16, b'\x7F'), // unknown op_kind = 127 on ChunkResp
    (23, b'\x80'), // start_slot Int31 sign bit overflow
    (27, b'\x80'), // item_count Int31 sign bit overflow
    (31, b'\x7F'), // huge payload_len (2 GiB > 4 MiB)
    (31, b'\xFF'), // 0xFF000000 wraparound payload_len
  ]
  for m = 0; m < mutations.length(); m = m + 1 {
    let (idx, val) = mutations[m]
    let arr = FixedArray::make(32, b'\x00')
    for i = 0; i < 32; i = i + 1 {
      arr[i] = expected2[i]
    }
    arr[idx] = val
    assert_true(decode_header(Bytes::from_array(arr)) is Err(ProtocolError(_)))
  }
}

///|
test "built-in ECDSA secp256k1 (CIP-49 & DER) and P-256 (DER) kernel parity and error codes" {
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
  let p256_pub = hex_lit(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = hex_lit(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = hex_lit(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )

  // Verify-triple codec round-trip + malformed rejection
  let k1_cip49_ok = encode_verify_triple_item(k1_pub, k1_dig, k1_sig64)
  let (d_pk, d_dig, d_sig) = decode_verify_triple_item(k1_cip49_ok).unwrap()
  assert_eq(d_pk, k1_pub)
  assert_eq(d_dig, k1_dig)
  assert_eq(d_sig, k1_sig64)
  assert_true(
    decode_verify_triple_item(
      slice_bytes(k1_cip49_ok, 0, k1_cip49_ok.length() - 1),
    )
    is Err(ProtocolError(_)),
  )

  // Valid signatures return VERDICT_OK (0)
  let (c1, p1) = execute_item_builtin(EcdsaSecp256k1Cip49, k1_cip49_ok)
  assert_eq(c1, VERDICT_OK)
  assert_eq(p1, b"valid")

  let k1_der_ok = encode_verify_triple_item(k1_pub, k1_dig, k1_der)
  let (c2, p2) = execute_item_builtin(EcdsaSecp256k1Der, k1_der_ok)
  assert_eq(c2, VERDICT_OK)
  assert_eq(p2, b"valid")

  let p256_der_ok = encode_verify_triple_item(p256_pub, p256_dig, p256_der)
  let (c3, p3) = execute_item_builtin(EcdsaP256Der, p256_der_ok)
  assert_eq(c3, VERDICT_OK)
  assert_eq(p3, b"valid")

  // Invalid signature (flipped digest byte) -> VERDICT_INVALID_SIG (1)
  let bad_dig = flip_byte(k1_dig, 0, 1)
  let k1_der_bad = encode_verify_triple_item(k1_pub, bad_dig, k1_der)
  assert_eq(
    execute_item_builtin(EcdsaSecp256k1Der, k1_der_bad).0,
    VERDICT_INVALID_SIG,
  )

  let bad_p256_dig = flip_byte(p256_dig, 0, 1)
  let p256_der_bad = encode_verify_triple_item(p256_pub, bad_p256_dig, p256_der)
  assert_eq(
    execute_item_builtin(EcdsaP256Der, p256_der_bad).0,
    VERDICT_INVALID_SIG,
  )

  // Malformed crypto encoding -> VERDICT_MALFORMED_CRYPTO (2)
  let k1_der_mal = encode_verify_triple_item(k1_pub, k1_dig, b"\x30\x00")
  assert_eq(
    execute_item_builtin(EcdsaSecp256k1Der, k1_der_mal).0,
    VERDICT_MALFORMED_CRYPTO,
  )

  // Malformed verify-triple wire item -> VERDICT_INVALID_ITEM (251)
  assert_eq(
    execute_item_builtin(EcdsaP256Der, b"\x01\x02").0,
    VERDICT_INVALID_ITEM,
  )

  // End-to-end binary CHUNK_REQ -> CHUNK_RESP + out-of-order merge parity with serial
  let batch = [
    k1_der_ok, k1_der_ok, k1_der_bad, k1_der_ok, k1_der_mal, k1_der_ok,
  ]
  let serial = run_batch_serial(EcdsaSecp256k1Der, batch).unwrap()
  assert_eq(serial.first_error_slot, 2)
  let f1 = execute_chunk_frame_binary(
    encode_chunk_request_frame({
      epoch: 19UL,
      op: EcdsaSecp256k1Der,
      start_slot: 3,
      items: [k1_der_ok, k1_der_mal, k1_der_ok],
    }).unwrap(),
  )
  let f0 = execute_chunk_frame_binary(
    encode_chunk_request_frame({
      epoch: 19UL,
      op: EcdsaSecp256k1Der,
      start_slot: 0,
      items: [k1_der_ok, k1_der_ok, k1_der_bad],
    }).unwrap(),
  )
  let merged = merge_chunk_response_frames(19UL, EcdsaSecp256k1Der, 6, 2, 3, [
    f1, f0,
  ]).unwrap()
  assert_eq(merged.first_error_slot, 2)
  assert_eq(merged.canonical_digest, serial.canonical_digest)
  assert_eq(merged.verdicts, serial.verdicts)
}

///|
test "D2-03 cross-package KAT: canonical digest matches native libs/silverfire_mt byte-for-byte" {
  let rec = run_batch_serial(Sha256, [b"a", b"b", b"c"]).unwrap()
  assert_eq(rec.first_error_slot, -1)
  let expected_native = hex_lit(
    "29b284b78fa71992a3dd695b25b2cecbcee21b3cba70ffba95610df8bc1dec98",
  )
  assert_eq(rec.canonical_digest, expected_native)

  // Op binding: identical verdict tuples under different ops MUST produce distinct digests.
  let d_sha = compute_canonical_digest(Sha256, rec.verdicts)
  let d_p256 = compute_canonical_digest(EcdsaP256Der, rec.verdicts)
  assert_eq(d_sha, expected_native)
  assert_true(d_sha != d_p256)

  // Built-in op support contract: unsupported web ops fail closed with ProtocolError / ERROR frame.
  assert_true(is_builtin_op_supported(Sha256))
  assert_true(is_builtin_op_supported(EcdsaSecp256k1Cip49))
  assert_true(is_builtin_op_supported(EcdsaSecp256k1Der))
  assert_true(is_builtin_op_supported(EcdsaP256Der))
  assert_true(!is_builtin_op_supported(Ed25519Verify))
  assert_true(!is_builtin_op_supported(ConwayUtxoPrecheck))
  assert_true(run_batch_serial(Ed25519Verify, [b"x"]) is Err(ProtocolError(_)))
  assert_true(
    run_batch_serial(ConwayUtxoPrecheck, [b"x"]) is Err(ProtocolError(_)),
  )
  let req_conway = encode_chunk_request_frame({
    epoch: 5UL,
    op: ConwayUtxoPrecheck,
    start_slot: 0,
    items: [b"x"],
  }).unwrap()
  let err_resp = execute_chunk_frame_binary(req_conway)
  assert_true(decode_error_frame(err_resp) is Ok(_))
}

///|
test "D2-04 & D2-05 overflow-free merge and bounded caps return ProtocolError without panics" {
  // 1. start_slot = 0x7FFFFFFF with n >= 1 MUST fail cleanly with ProtocolError (no Int32 wrap).
  let acc = SlotAccumulator::new(7UL, Sha256, 8, 2, 4).unwrap()
  let overflow_resp1 : ChunkResponse = {
    epoch: 7UL,
    op: Sha256,
    start_slot: 0x7FFF_FFFF,
    verdicts: [{ slot: 0x7FFF_FFFF, code: 0, payload: b"", }],
  }
  assert_true(acc.admit_chunk_response(overflow_resp1) is Err(ProtocolError(_)))
  let overflow_resp2 : ChunkResponse = {
    epoch: 7UL,
    op: Sha256,
    start_slot: 0x7FFF_FFFF,
    verdicts: [
      { slot: 0x7FFF_FFFF, code: 0, payload: b"", },
      { slot: 0, code: 0, payload: b"", },
    ],
  }
  assert_true(acc.admit_chunk_response(overflow_resp2) is Err(ProtocolError(_)))
  assert_eq(acc.filled(), 0)

  // 2. Huge total_items (> MAX_BATCH_ITEMS) rejected BEFORE FixedArray allocation.
  assert_true(
    SlotAccumulator::new(7UL, Sha256, 0x7FFF_FFFF, 2, 4)
    is Err(ProtocolError(_)),
  )
  assert_true(
    SlotAccumulator::new(7UL, Sha256, MAX_BATCH_ITEMS + 1, 2, 4)
    is Err(ProtocolError(_)),
  )
  assert_true(
    SlotAccumulator::new(7UL, Sha256, -1, 2, 4) is Err(ProtocolError(_)),
  )

  // 3. merge_response_bundle_binary rejects huge total_items, huge frame_count, flen=0x7FFFFFFF, flen=0xFFFFFFFF.
  let make_bundle = fn(
    total_items : UInt32,
    frame_count : UInt32,
    trailing_flen : UInt32?,
  ) -> Bytes {
    let buf : Array[Byte] = Array(capacity=36)
    push_u64_le(buf, 1UL)
    push_u32_le(buf, Sha256.to_wire_u32())
    push_u32_le(buf, total_items)
    push_u32_le(buf, 2U)
    push_u32_le(buf, 4U)
    push_u32_le(buf, frame_count)
    match trailing_flen {
      Some(fl) => {
        push_u32_le(buf, fl)
        buf.push(b'\x00')
      }
      None => ()
    }
    Bytes::from_array(buf)
  }
  assert_true(
    decode_error_frame(
      merge_response_bundle_binary(make_bundle(0x7FFF_FFFFU, 0U, None)),
    )
    is Ok(_),
  )
  assert_true(
    decode_error_frame(
      merge_response_bundle_binary(make_bundle(1U, 0x7FFF_FFFFU, None)),
    )
    is Ok(_),
  )
  assert_true(
    decode_error_frame(
      merge_response_bundle_binary(make_bundle(1U, 1U, Some(0x7FFF_FFFFU))),
    )
    is Ok(_),
  )
  assert_true(
    decode_error_frame(
      merge_response_bundle_binary(make_bundle(1U, 1U, Some(0xFFFF_FFFFU))),
    )
    is Ok(_),
  )

  // 4. decode_batch_receipt_bytes rejects huge item_count and plen=0x7FFFFFFF without OOM/overflow.
  let bad_rec_count : Array[Byte] = Array(capacity=60)
  push_u32_le(bad_rec_count, SFMR_RECEIPT_MAGIC)
  push_u32_le(bad_rec_count, 1U)
  push_u32_le(bad_rec_count, 1U)
  push_u64_le(bad_rec_count, 1UL)
  push_u32_le(bad_rec_count, 0x7FFF_FFFFU)
  push_u32_le(bad_rec_count, 0xFFFF_FFFFU)
  for _i = 0; _i < 32; _i = _i + 1 {
    bad_rec_count.push(b'\x00')
  }
  assert_true(
    decode_batch_receipt_bytes(Bytes::from_array(bad_rec_count))
    is Err(ProtocolError(_)),
  )

  let bad_rec_plen : Array[Byte] = Array(capacity=69)
  push_u32_le(bad_rec_plen, SFMR_RECEIPT_MAGIC)
  push_u32_le(bad_rec_plen, 1U)
  push_u32_le(bad_rec_plen, 1U)
  push_u64_le(bad_rec_plen, 1UL)
  push_u32_le(bad_rec_plen, 1U)
  push_u32_le(bad_rec_plen, 0xFFFF_FFFFU)
  for _i = 0; _i < 32; _i = _i + 1 {
    bad_rec_plen.push(b'\x00')
  }
  push_u32_le(bad_rec_plen, 0U)
  bad_rec_plen.push(b'\x00')
  push_u32_le(bad_rec_plen, 0x7FFF_FFFFU)
  assert_true(
    decode_batch_receipt_bytes(Bytes::from_array(bad_rec_plen))
    is Err(ProtocolError(_)),
  )

  // 5. CHUNK_RESP with start_slot = 0x7FFFFFFF and item_count = 2 fails closed (no slot wrap).
  let bad_chunk : Array[Byte] = Array(capacity=42)
  push_header(bad_chunk, {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: ChunkResp,
    epoch: 1UL,
    op_kind_raw: Sha256.to_wire_u32(),
    start_slot: 0x7FFF_FFFFU,
    item_count: 2U,
    payload_len: 10U,
  })
  for _i = 0; _i < 2; _i = _i + 1 {
    bad_chunk.push(b'\x00')
    push_u32_le(bad_chunk, 0U)
  }
  assert_true(
    decode_chunk_response_frame(Bytes::from_array(bad_chunk))
    is Err(ProtocolError(_)),
  )
}

///|
test "Finding #20: verify_kernel_tables_and_digest asserts positive+negative KATs deterministically" {
  let d1 = verify_kernel_tables_and_digest().unwrap()
  let d2 = kernel_table_digest()
  assert_eq(d1.length(), 32)
  assert_eq(d1, d2)
  let mut non_zero = 0
  for i = 0; i < 32; i = i + 1 {
    non_zero = non_zero | d1[i].to_int()
  }
  assert_true(non_zero != 0)
}

///|
test "e2: direction-indexed HostToWorkerMsg & WorkerToHostMsg exhaustive decoding on web kernel" {
  let req = HostToWorkerMsg::ChunkReq({
    epoch: 3UL,
    op: Sha256,
    start_slot: 0,
    items: [b"hello"],
  })
  let req_raw = encode_host_to_worker_msg(req).unwrap()
  assert_eq(decode_host_to_worker_frame(req_raw), Ok(req))

  let shut = HostToWorkerMsg::Shutdown(4UL)
  let shut_raw = encode_host_to_worker_msg(shut).unwrap()
  assert_eq(decode_host_to_worker_frame(shut_raw), Ok(shut))

  let ready = WorkerToHostMsg::Ready({
    epoch: 0UL,
    worker_id: 1U,
    pid: 0U,
    build_digest: Bytes::make(32, b'\xaa'),
    table_digest: Bytes::make(32, b'\xbb'),
  })
  let ready_raw = encode_worker_to_host_msg(ready).unwrap()
  assert_eq(decode_worker_to_host_frame(ready_raw), Ok(ready))

  let resp = WorkerToHostMsg::ChunkResp({
    epoch: 3UL,
    op: Sha256,
    start_slot: 0,
    verdicts: [{ slot: 0, code: VERDICT_OK, payload: Bytes::make(32, b'\x11') }],
  })
  let resp_raw = encode_worker_to_host_msg(resp).unwrap()
  assert_eq(decode_worker_to_host_frame(resp_raw), Ok(resp))

  let err_msg = WorkerToHostMsg::Error({
    epoch: 3UL,
    worker_id: 1,
    start_slot: 0,
    item_count: 1,
    error_code: VERDICT_INVALID_ITEM,
    message: "malformed_channel_msg",
  })
  let err_raw = encode_worker_to_host_msg(err_msg).unwrap()
  assert_eq(decode_worker_to_host_frame(err_raw), Ok(err_msg))

  // Cross-direction rejection
  assert_true(decode_host_to_worker_frame(ready_raw) is Err(ProtocolError(_)))
  assert_true(decode_host_to_worker_frame(resp_raw) is Err(ProtocolError(_)))
  assert_true(decode_host_to_worker_frame(err_raw) is Err(ProtocolError(_)))
  assert_true(decode_worker_to_host_frame(req_raw) is Err(ProtocolError(_)))
  assert_true(decode_worker_to_host_frame(shut_raw) is Err(ProtocolError(_)))

  // Unknown verdict code rejected fail-closed
  let bad_resp_raw = encode_chunk_response_frame({
    epoch: 3UL,
    op: Sha256,
    start_slot: 0,
    verdicts: [{ slot: 0, code: 17, payload: b"" }],
  }).unwrap()
  assert_true(decode_worker_to_host_frame(bad_resp_raw) is Err(ProtocolError(_)))
}
