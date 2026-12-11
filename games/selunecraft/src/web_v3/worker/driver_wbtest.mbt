///|
/// 3-target parity & integration tests for the pure-MoonBit SelûneCraft v3
/// chunk worker runtime (`SWB3-048`..`SWB3-059`).

///|
fn test_worker_cfg() -> @jworker.WorkerModuleConfig {
  {
    pinned_url: "./selunecraft_worker.mjs?v=20261205v3",
    expected_digest: "sha256-sc3-worker-v3",
    abi_version: @jworker.WORKER_ABI_VERSION,
    schema_version: @jworker.WORKER_SCHEMA_VERSION,
  }
}

///|
test "SWB3-059 worker handshake and 24604B SC3C byte-exact parity with mc_gen_chunk_with_params" {
  let hs_bytes = build_handshake_bytes("sha256-sc3-worker-v3")
  match @jworker.decode_wire_reply(hs_bytes) {
    Ok(HandshakeReply(hs)) => {
      assert_eq(hs.abi_version, @jworker.WORKER_ABI_VERSION)
      assert_eq(hs.module_id, SELUNECRAFT_WORKER_MODULE_ID)
      assert_eq(hs.bundle_digest, "sha256-sc3-worker-v3")
      assert_eq(hs.schema_version, @jworker.WORKER_SCHEMA_VERSION)
    }
    _ => fail("expected HandshakeReply")
  }

  // Exact byte-for-byte parity against `@scweb.mc_gen_chunk_with_params` (legacy `gen_worker.js` format).
  let seed : UInt64 = 0x0123456789ABCDEFUL
  let (seed_lo, seed_hi) = seed_to_halves(seed)
  assert_eq(seed_from_halves(seed_lo, seed_hi), seed)
  let tag : @jworker.WorkerRequestTag = {
    worker_gen: 1U,
    req_id: 7UL,
    world_epoch: 1UL,
    cx: -3,
    cz: 5,
    residency: 42UL,
    seed_lo,
    seed_hi,
    gen_ver: @world.GEN_VERSION_V3,
  }
  let req_bytes = @jworker.encode_wire_request(tag)
  let reply_bytes = handle_wire_request_bytes(req_bytes)
  let expected = @scweb.mc_gen_chunk_with_params(
    @world.GenParams::default(seed),
    -3,
    5,
    42L,
  )
  assert_eq(expected.length(), @jworker.WORKER_ENVELOPE_BYTES)
  match @jworker.decode_wire_reply(reply_bytes) {
    Ok(ChunkPayload(rtag, tb)) => {
      assert_eq(rtag, tag)
      match tb.take_transfer() {
        Ok(payload) => {
          assert_eq(payload.length(), @jworker.WORKER_ENVELOPE_BYTES)
          assert_eq(payload, expected)
        }
        Err(_) => fail("take_transfer failed")
      }
    }
    _ => fail("expected ChunkPayload reply")
  }
}

///|
test "SWB3-055 and SWB3-059 end-to-end V3WorkerClient off-thread execution, hydration skip, and targeted fallback" {
  let mock = @jworker.MockWorkerPort::new(auto_handshake=false)
  let client = V3WorkerClient::new(mock, test_worker_cfg(), max_retries=1)
  assert_eq(client.start(), Ok(()))

  // Deliver versioned wire handshake from our pure-MoonBit worker entry.
  match @jworker.decode_wire_reply(build_handshake_bytes("sha256-sc3-worker-v3")) {
    Ok(HandshakeReply(hs)) => mock.deliver_handshake(1U, hs)
    _ => fail("handshake decode failed")
  }
  assert_eq(client.poll_completed(42UL, @world.GEN_VERSION_V3).length(), 0)
  assert_eq(client.pool().lifecycle(), Ready)

  // Authoritative OPFS/IDB hydration marks (0, 0) loaded -> request_chunk skips worker generation!
  client.mark_hydrated(0, 0, 1UL)
  assert_eq(
    client.request_chunk(0, 0, 1UL, 42UL, @world.GEN_VERSION_V3),
    Ok(false),
  )
  assert_eq(mock.posted_requests().length(), 0)

  // Request (1, 2) -> run through `handle_wire_request_bytes` -> completes off-thread!
  assert_eq(
    client.request_chunk(1, 2, 5UL, 42UL, @world.GEN_VERSION_V3),
    Ok(true),
  )
  let posted0 = mock.posted_requests()[0]
  let wire_reply = handle_wire_request_bytes(
    @jworker.encode_wire_request(posted0.tag),
  )
  match @jworker.decode_wire_reply(wire_reply) {
    Ok(ChunkPayload(rtag, tb)) =>
      mock.deliver_chunk_payload(posted0.worker_gen, rtag, tb)
    _ => fail("expected ChunkPayload")
  }
  let done = client.poll_completed(42UL, @world.GEN_VERSION_V3)
  assert_eq(done.length(), 1)
  assert_eq(done[0].cx, 1)
  assert_eq(done[0].cz, 2)
  assert_eq(done[0].residency, 5UL)
  assert_eq(done[0].from_worker, true)
  assert_eq(done[0].envelope.length(), @jworker.WORKER_ENVELOPE_BYTES)
  assert_eq(client.worker_completions(), 1)
  assert_eq(client.sync_fallbacks_executed(), 0)

  // Corrupt replies on (4, 4) exhaust max_retries=1 -> targeted sync fallback ONLY for (4, 4)!
  assert_eq(
    client.request_chunk(4, 4, 1UL, 42UL, @world.GEN_VERSION_V3),
    Ok(true),
  )
  let bad = Bytes::from_array(
    FixedArray::make(@jworker.CANONICAL_CHUNK_BYTES, b'\x00'),
  )
  let p1 = mock.posted_requests()[1]
  mock.deliver_chunk_payload(p1.worker_gen, p1.tag, @jworker.TransferBytes::new(bad))
  assert_eq(client.poll_completed(42UL, @world.GEN_VERSION_V3).length(), 0)

  let p2 = mock.posted_requests()[2]
  mock.deliver_chunk_payload(p2.worker_gen, p2.tag, @jworker.TransferBytes::new(bad))
  let fb = client.poll_completed(42UL, @world.GEN_VERSION_V3)
  assert_eq(fb.length(), 1)
  assert_eq(fb[0].cx, 4)
  assert_eq(fb[0].cz, 4)
  assert_eq(fb[0].from_worker, false)
  assert_eq(fb[0].envelope.length(), @jworker.WORKER_ENVELOPE_BYTES)
  assert_eq(client.sync_fallbacks_executed(), 1)
  assert_eq(client.pool().lifecycle(), Ready)
  assert_true(client.take_requeue_keys().length() >= 1)
}
