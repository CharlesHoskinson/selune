///|
/// Whitebox tests for `libs/jenevelle/idb/chunk_v3.mbt` (`SC3-A-013`, `SWB3-039..041`, `SWB3-044`).

///|
fn open_mock_chunk_v3_port() -> MockIndexedDbPort {
  let port = MockIndexedDbPort::new(client_id="v3-chunk-test")
  let schema = chunk_v3_schema()
  let opened : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, schema, fn(_st) { () }, fn(r) {
    opened.val = Some(r)
  })
  match opened.val {
    Some(Ok(_)) => port
    _ => abort("failed to open mock chunk_v3 idb")
  }
}

///|
test "SC3-A-013 SWB3-044 separate probe transaction and atomic read-compare-put with fresh readback" {
  let port = open_mock_chunk_v3_port()

  // Separate probe transaction
  let probe_res : Ref[Result[Unit, IdbError]?] = { val: None }
  let _ = chunk_v3_probe_writable(port, "init-1", fn(r) { probe_res.val = Some(r) })
  assert_eq(probe_res.val, Some(Ok(())))

  // Atomic write + fresh readback verification
  let wr : Ref[ChunkV3WriteOutcome?] = { val: None }
  let _ = chunk_v3_write_atomic(port, "w1", -3, 17, 2UL, b"chunk-v2", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(ChunkV3Durable(revision=2UL, unchanged=false)))

  // Stale rev rejected (`SWB3-040`)
  let _ = chunk_v3_write_atomic(port, "w1", -3, 17, 1UL, b"chunk-v1", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(ChunkV3RejectedStale(durable_revision=2UL)))

  // Repeated rev same bytes -> Durable(unchanged=true) (`SWB3-041`)
  let _ = chunk_v3_write_atomic(port, "w1", -3, 17, 2UL, b"chunk-v2", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(ChunkV3Durable(revision=2UL, unchanged=true)))

  // Repeated rev different bytes -> RejectedConflict (`SWB3-041`)
  let _ = chunk_v3_write_atomic(port, "w1", -3, 17, 2UL, b"DIFF", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(ChunkV3RejectedConflict(durable_revision=2UL)))

  // Higher rev commits and reads back cleanly
  let _ = chunk_v3_write_atomic(port, "w1", -3, 17, 3UL, b"chunk-v3", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(ChunkV3Durable(revision=3UL, unchanged=false)))

  let rd : Ref[Result[ChunkV3Record?, IdbError]?] = { val: None }
  let _ = chunk_v3_read(port, "w1", -3, 17, fn(r) { rd.val = Some(r) })
  match rd.val {
    Some(Ok(Some(rec))) => {
      assert_eq(rec.revision, 3UL)
      assert_eq(rec.payload, b"chunk-v3")
      assert_eq(rec.sha256, sha256_bytes(b"chunk-v3"))
    }
    _ => fail("expected rev 3 record")
  }
}

///|
test "SC3-A-013 negative control rejects 1-byte tampered chunk record sha256" {
  let encoded = encode_chunk_v3_record(4, -5, 7UL, b"authentic-bytes")
  let tampered : FixedArray[Byte] = FixedArray::make(encoded.length(), b'\x00')
  for i = 0; i < encoded.length(); i = i + 1 {
    tampered[i] = encoded[i]
  }
  tampered[CHUNK_V3_HEADER_BYTES] = b'\xFF'
  match
    decode_chunk_v3_record(
      "w-tamper",
      Bytes::from_array(tampered),
      expected_cx=Some(4),
      expected_cz=Some(-5),
    ) {
    Err(TxAborted(_)) => ()
    _ => fail("expected integrity mismatch error")
  }
}

///|
test "SC3-A-013 IndexedDB fallback retains >= 1024 distinct chunks without eviction" {
  let port = open_mock_chunk_v3_port()
  port.set_revision_limit(10000)
  for i = 0; i < CHUNK_V3_MIN_RETENTION; i = i + 1 {
    let cx = (i % 32) - 16
    let cz = (i / 32) - 16
    let payload = string_to_utf8_bytes("chunk-" + i.to_string())
    let wr : Ref[ChunkV3WriteOutcome?] = { val: None }
    let _ = chunk_v3_write_atomic(port, "world-1024", cx, cz, 1UL, payload, fn(o) {
      wr.val = Some(o)
    })
    assert_eq(wr.val, Some(ChunkV3Durable(revision=1UL, unchanged=false)))
  }
  let cnt : Ref[Result[Int, IdbError]?] = { val: None }
  let _ = chunk_v3_count_all(port, fn(r) { cnt.val = Some(r) })
  assert_eq(cnt.val, Some(Ok(1024)))

  // Spot-check first, middle, and last chunk payloads after full 1024-chunk fill
  let checks = [(0, -16, -16), (512, -16, 0), (1023, 15, 15)]
  for k = 0; k < checks.length(); k = k + 1 {
    let (idx, cx, cz) = checks[k]
    let expected = string_to_utf8_bytes("chunk-" + idx.to_string())
    let rd : Ref[Result[ChunkV3Record?, IdbError]?] = { val: None }
    let _ = chunk_v3_read(port, "world-1024", cx, cz, fn(r) { rd.val = Some(r) })
    match rd.val {
      Some(Ok(Some(rec))) => {
        assert_eq(rec.revision, 1UL)
        assert_eq(rec.payload, expected)
      }
      _ => fail("spot-check failed for idx=" + idx.to_string())
    }
  }
}
