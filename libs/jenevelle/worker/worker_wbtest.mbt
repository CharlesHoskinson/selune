///|
/// Whitebox tests for `libs/jenevelle/worker` (`SWB3-048`..`SWB3-057`) across
/// `native`, `js`, and `wasm-gc`.

///|
fn valid_test_config() -> WorkerModuleConfig {
  {
    pinned_url: "./selunecraft_worker.mjs?v=20261205v3",
    expected_digest: "sha256-test-digest-v3",
    abi_version: WORKER_ABI_VERSION,
    schema_version: WORKER_SCHEMA_VERSION,
  }
}

///|
test "SWB3-048 worker entry eligibility and handshake negative controls" {
  let cfg = valid_test_config()
  assert_eq(validate_module_config(cfg), Ok(()))

  // Unversioned URL rejected.
  let unversioned = { ..cfg, pinned_url: "./selunecraft_worker.mjs" }
  assert_true(validate_module_config(unversioned) is Err(InvalidModuleUrl(_)))

  // Dynamic blob:/data:/cross-origin URLs rejected.
  let blob_cfg = { ..cfg, pinned_url: "blob:https://example.com/abc?v=1" }
  assert_true(validate_module_config(blob_cfg) is Err(InvalidModuleUrl(_)))
  let cross_cfg = {
    ..cfg,
    pinned_url: "https://evil.example/worker.mjs?v=1",
  }
  assert_true(validate_module_config(cross_cfg) is Err(InvalidModuleUrl(_)))

  // Wrong handshake digest fails in typed startup path and terminates worker.
  let mock = MockWorkerPort::new(auto_handshake=false)
  let pool = WorkerPool::new(mock, cfg)
  assert_eq(pool.start(), Ok(()))
  assert_eq(pool.lifecycle(), Starting)
  mock.deliver_handshake(1U, {
    abi_version: WORKER_ABI_VERSION,
    module_id: "selunecraft_worker",
    bundle_digest: "sha256-WRONG-DIGEST",
    schema_version: WORKER_SCHEMA_VERSION,
  })
  let _ = pool.tick()
  assert_true(pool.lifecycle() is Unavailable(_))
  assert_eq(mock.terminated_generations(), [1U])
}

///|
test "SWB3-049 worker dispatch cap 4 across 289-chunk sweep with zero timeouts" {
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()
  assert_eq(pool.lifecycle(), Ready)

  // Queue 17x17 = 289 chunks (seed 42).
  for cx in -8..<=8 {
    for cz in -8..<=8 {
      let res = pool.enqueue_chunk(cx, cz, 1UL, 42, 0, 1)
      assert_eq(res, Ok(true))
    }
  }
  assert_eq(pool.in_flight_count(), 4)
  assert_eq(pool.pending_count(), 285)
  assert_eq(pool.metrics().peak_in_flight, 4)

  let mut cursor = 0
  let mut published = 0
  while published < 289 {
    let posted = mock.posted_requests()
    assert_true(pool.in_flight_count() <= 4)
    while cursor < posted.length() {
      let req = posted[cursor]
      cursor = cursor + 1
      mock.deliver_valid_chunk(req.worker_gen, req.tag)
    }
    mock.advance_ms(10L)
    let settled = pool.tick()
    for s in settled {
      if s is Published(_, _) {
        published = published + 1
      }
    }
  }
  assert_eq(published, 289)
  assert_eq(pool.metrics().peak_in_flight, 4)
  assert_eq(pool.metrics().completed, 289)
  assert_eq(pool.metrics().timed_out, 0)
  assert_eq(pool.metrics().targeted_fallbacks, 0)
  assert_eq(pool.metrics().bounded_dead_fallbacks, 0)
  assert_eq(pool.in_flight_count(), 0)
  assert_eq(pool.pending_count(), 0)
}

///|
test "SWB3-050 monotonic 4000ms deadline settlement and late reply rejection" {
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()

  assert_eq(pool.enqueue_chunk(3, 4, 10UL, 42, 0, 1), Ok(true))
  assert_eq(pool.in_flight_count(), 1)
  let first_tag = mock.posted_requests()[0].tag

  // At 3999 ms, request must still be in-flight.
  mock.advance_ms(3999L)
  assert_eq(pool.tick().length(), 0)
  assert_eq(pool.in_flight_count(), 1)

  // At 4000 ms, request settles ONCE with TimedOut, automatically requeues via
  // handle_key_failure (zero permanent terrain holes!), and immediately reuses the slot.
  mock.advance_ms(1L)
  let s1 = pool.tick()
  assert_eq(s1, [TimedOut(first_tag, false), Requeued(first_tag, 1)])
  assert_eq(pool.take_requeue_keys(), [({ cx: 3, cz: 4 }, 10UL)])
  assert_eq(pool.in_flight_count(), 1)
  let second_tag = mock.posted_requests()[1].tag
  assert_true(second_tag.req_id != first_tag.req_id)

  // Deliver LATE reply for first_tag -> discarded as stale without corrupting retry.
  mock.deliver_valid_chunk(first_tag.worker_gen, first_tag)
  let s2 = pool.tick()
  assert_true(s2.length() == 1 && s2[0] is DiscardedStale(_, _))
  assert_eq(pool.in_flight_count(), 1)

  // Now deliver the real replacement reply.
  mock.deliver_valid_chunk(second_tag.worker_gen, second_tag)
  let s3 = pool.tick()
  assert_true(s3.length() == 1 && s3[0] is Published(_, _))
  assert_eq(pool.in_flight_count(), 0)
  assert_eq(pool.consecutive_timeouts(), 0)
}

///|
test "SWB3-048 Starting handshake 4000ms deadline latches Unavailable and fences late handshake" {
  let mock = MockWorkerPort::new(auto_handshake=false)
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  assert_eq(pool.lifecycle(), Starting)
  assert_eq(pool.enqueue_chunk(7, 8, 1UL, 42, 0, 1), Ok(true))

  // At 3999 ms, still waiting for startup handshake.
  mock.advance_ms(3999L)
  let _ = pool.tick()
  assert_eq(pool.lifecycle(), Starting)

  // At 4000 ms, silent worker latches Unavailable, terminates gen 1, and serves bounded dead fallback.
  mock.advance_ms(1L)
  let _ = pool.tick()
  assert_true(pool.lifecycle() is Unavailable(_))
  assert_eq(mock.terminated_generations(), [1U])
  let fb = pool.take_dead_worker_fallbacks(4)
  assert_eq(fb.length(), 1)
  assert_eq(fb[0].cx, 7)

  // Late handshake from old terminated gen 1 cannot flip Unavailable back to Ready.
  mock.deliver_handshake(1U, {
    abi_version: WORKER_ABI_VERSION,
    module_id: "selunecraft_worker",
    bundle_digest: "sha256-test-digest-v3",
    schema_version: WORKER_SCHEMA_VERSION,
  })
  let _ = pool.tick()
  assert_true(pool.lifecycle() is Unavailable(_))
}

///|
test "SWB3-051 two timeouts + valid reply resets streak; three consecutive timeouts latches Unavailable and drains" {
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()

  // Two consecutive timeouts -> still Ready (same key auto-requeued).
  assert_eq(pool.enqueue_chunk(0, 0, 1UL, 42, 0, 1), Ok(true))
  mock.advance_ms(4000L)
  let _ = pool.tick()
  assert_eq(pool.consecutive_timeouts(), 1)
  assert_eq(pool.lifecycle(), Ready)

  // 2nd timeout hits the auto-requeued (0,0) at +4000ms -> still Ready.
  mock.advance_ms(4000L)
  let _ = pool.tick()
  assert_eq(pool.consecutive_timeouts(), 2)
  assert_eq(pool.lifecycle(), Ready)

  // One valid reply for the 3rd attempt of (0,0) resets streak to 0!
  let ok_tag = mock.posted_requests()[mock.posted_requests().length() - 1].tag
  mock.deliver_valid_chunk(ok_tag.worker_gen, ok_tag)
  let _ = pool.tick()
  assert_eq(pool.consecutive_timeouts(), 0)
  assert_eq(pool.lifecycle(), Ready)

  // Now trigger 3 consecutive timeouts (with an extra concurrent in-flight job on the 3rd).
  assert_eq(pool.enqueue_chunk(1, 0, 1UL, 42, 0, 1), Ok(true))
  mock.advance_ms(4000L)
  let _ = pool.tick()
  assert_eq(pool.consecutive_timeouts(), 1)

  mock.advance_ms(4000L)
  let _ = pool.tick()
  assert_eq(pool.consecutive_timeouts(), 2)

  // Auto-requeued (1,0) is already running at t; start (1,3) at t+1000 so (1,3) is still outstanding when (1,0) hits 3rd timeout.
  mock.advance_ms(1000L)
  assert_eq(pool.enqueue_chunk(1, 3, 1UL, 42, 0, 1), Ok(true))
  assert_eq(pool.in_flight_count(), 2)

  mock.advance_ms(3000L)
  let s_dead = pool.tick()
  assert_eq(s_dead.length(), 2)
  assert_true(s_dead[0] is TimedOut(_, true))
  assert_true(s_dead[1] is Failed(_, WorkerUnavailable(_)))
  assert_true(pool.lifecycle() is Unavailable(_))
  assert_eq(pool.in_flight_count(), 0)
  assert_eq(mock.terminated_generations(), [1U])
  // Both timed-out (1,0) and drained (1,3) are surfaced in requeue_keys + pending_queue (0 terrain holes!).
  assert_true(pool.take_requeue_keys().length() >= 2)
  let drained_fb = pool.take_dead_worker_fallbacks(4)
  assert_eq(drained_fb.length(), 2)

  // Posting to dead worker returns Err(WorkerUnavailable) and bounded dead fallback works.
  assert_true(pool.enqueue_chunk(2, 0, 1UL, 42, 0, 1) is Err(WorkerUnavailable(_)))
  let dead_fb = pool.take_dead_worker_fallbacks(1)
  assert_eq(dead_fb.length(), 1)
  assert_eq(dead_fb[0].cx, 2)

  // Bounded respawn recovers cleanly on generation 2.
  assert_eq(pool.respawn(), Ok(()))
  let _ = pool.tick()
  assert_eq(pool.lifecycle(), Ready)
  assert_eq(pool.worker_gen(), 2U)
  assert_eq(pool.metrics().respawns, 1)

  // Runtime crash also drains outstanding and terminates generation 2.
  assert_eq(pool.enqueue_chunk(2, 1, 1UL, 42, 0, 1), Ok(true))
  mock.deliver_crash(2U, "OOM in worker")
  let s_crash = pool.tick()
  assert_true(s_crash.length() == 1 && s_crash[0] is Failed(_, WorkerCrashed(_)))
  assert_true(pool.lifecycle() is Unavailable(_))
  assert_eq(pool.in_flight_count(), 0)
}

///|
test "SWB3-052 composite identity fencing rejects mismatched epoch, residency, key, and gen" {
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()

  assert_eq(pool.enqueue_chunk(5, 5, 1UL, 42, 0, 1), Ok(true))
  assert_eq(pool.enqueue_chunk(6, 6, 1UL, 42, 0, 1), Ok(true))
  let tag5 = mock.posted_requests()[0].tag
  let tag6 = mock.posted_requests()[1].tag

  // Evict (5,5) and reload it under new residency 2UL -> old reply for residency 1UL MUST be discarded.
  pool.evict_chunk(5, 5)
  assert_eq(pool.enqueue_chunk(5, 5, 2UL, 42, 0, 1), Ok(true))
  let tag5_new = mock.posted_requests()[2].tag
  mock.deliver_valid_chunk(tag5.worker_gen, tag5)

  // Wrong epoch tag for (6,6) must NOT release (6,6)'s in-flight lease!
  let bad_epoch_tag = { ..tag6, world_epoch: 999UL }
  mock.deliver_valid_chunk(tag6.worker_gen, bad_epoch_tag)

  let s = pool.tick()
  assert_eq(s.length(), 2)
  assert_true(s[0] is DiscardedStale(_, _))
  assert_true(s[1] is DiscardedStale(_, _))
  // Both (6,6) res 1 and (5,5) res 2 are still live in-flight!
  assert_eq(pool.in_flight_count(), 2)

  mock.deliver_valid_chunk(tag5_new.worker_gen, tag5_new)
  mock.deliver_valid_chunk(tag6.worker_gen, tag6)
  let s_ok = pool.tick()
  assert_eq(s_ok.length(), 2)
  assert_true(s_ok[0] is Published(_, _) && s_ok[1] is Published(_, _))
  assert_eq(pool.in_flight_count(), 0)
}

///|
test "SWB3-053 and SWB3-054 packet admission, 24588B rejection, targeted fallback, and loaded duplicate ignore" {
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config(), max_retries=3)
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()

  // Queue bad key (9,9) and healthy key (10,10).
  assert_eq(pool.enqueue_chunk(9, 9, 1UL, 42, 0, 1), Ok(true))
  assert_eq(pool.enqueue_chunk(10, 10, 1UL, 42, 0, 1), Ok(true))

  // Healthy key (10,10) succeeds normally.
  let tag10 = mock.posted_requests()[1].tag
  mock.deliver_valid_chunk(tag10.worker_gen, tag10)

  // Attempt 1 on (9,9): deliver a 24,588-byte canonical durable chunk instead of 24,604-byte worker envelope!
  let canonical_24588 = Bytes::from_array(
    FixedArray::make(CANONICAL_CHUNK_BYTES, b'\x00'),
  )
  let tag9_1 = mock.posted_requests()[0].tag
  mock.deliver_chunk_payload(
    tag9_1.worker_gen,
    tag9_1,
    TransferBytes::new(canonical_24588),
  )
  let s1 = pool.tick()
  assert_true(s1[0] is Published(_, _))
  assert_eq(s1[1], Requeued(tag9_1, 1))
  assert_eq(pool.lifecycle(), Ready)
  assert_eq(pool.take_dead_worker_fallbacks(4).length(), 0)

  // Attempts 2, 3, and 4 (exhaustion) with bad magic -> requeued twice, then TargetedFallback ONLY for (9,9)!
  let bad_magic = Bytes::from_array(
    FixedArray::make(WORKER_ENVELOPE_BYTES, b'X'),
  )
  for attempt in 2..<=4 {
    let idx = mock.posted_requests().length() - 1
    let tag9_n = mock.posted_requests()[idx].tag
    mock.deliver_chunk_payload(
      tag9_n.worker_gen,
      tag9_n,
      TransferBytes::new(bad_magic),
    )
    let sn = pool.tick()
    if attempt <= 3 {
      assert_eq(sn, [Requeued(tag9_n, attempt)])
    } else {
      assert_eq(sn, [TargetedFallback({ cx: 9, cz: 9 }, 1UL, BadEnvelopeMagic)])
    }
  }
  assert_eq(pool.take_targeted_fallbacks(), [{ cx: 9, cz: 9 }])
  // Worker stayed healthy throughout and still handles unrelated keys off-thread!
  assert_eq(pool.lifecycle(), Ready)
  assert_eq(pool.enqueue_chunk(11, 11, 1UL, 42, 0, 1), Ok(true))
  let tag11 = mock.posted_requests()[mock.posted_requests().length() - 1].tag
  mock.deliver_valid_chunk(tag11.worker_gen, tag11)
  let s11 = pool.tick()
  assert_true(s11.length() == 1 && s11[0] is Published(_, _))

  // Corrupt duplicate for already-loaded chunk (10,10) must yield DiscardedStale, NEVER Requeued!
  mock.deliver_chunk_payload(
    tag10.worker_gen,
    tag10,
    TransferBytes::new(bad_magic),
  )
  let s_dup = pool.tick()
  assert_true(s_dup.length() == 1 && s_dup[0] is DiscardedStale(_, _))
}

///|
test "SWB3-053 and SWB3-057 single-use TransferBytes and clean world-switch shutdown" {
  // Single-use TransferBytes rejects use-after-transfer.
  let tb = TransferBytes::new(b"hello")
  assert_eq(tb.is_transferred(), false)
  assert_eq(tb.byte_length(), 5)
  assert_eq(tb.take_transfer(), Ok(b"hello"))
  assert_eq(tb.is_transferred(), true)
  assert_eq(tb.byte_length(), 0)
  assert_eq(tb.take_transfer(), Err(UseAfterTransfer))
  assert_eq(tb.peek_bytes(), Err(UseAfterTransfer))

  // World replacement settles in-flight + queued once, terminates old worker, and drops late replies.
  let mock = MockWorkerPort::new()
  let pool = WorkerPool::new(mock, valid_test_config())
  assert_eq(pool.start(), Ok(()))
  let _ = pool.tick()

  for i in 0..<6 {
    assert_eq(pool.enqueue_chunk(i, 0, 1UL, 42, 0, 1), Ok(true))
  }
  assert_eq(pool.in_flight_count(), 4)
  assert_eq(pool.pending_count(), 2)
  let old_tag = mock.posted_requests()[0].tag

  let cancelled = pool.replace_world()
  assert_eq(cancelled.length(), 6)
  for c in cancelled {
    assert_true(c is CancelledByWorldSwitch(_))
  }
  assert_eq(pool.world_epoch(), 2UL)
  assert_eq(pool.in_flight_count(), 0)
  assert_eq(pool.pending_count(), 0)
  assert_eq(pool.lifecycle(), Terminated)
  assert_eq(mock.terminated_generations(), [1U])

  // Respawn on new world; late reply from old epoch/gen is dropped and its TransferBytes released!
  assert_eq(pool.respawn(), Ok(()))
  let _ = pool.tick()
  let stale_tb = TransferBytes::new(
    Bytes::from_array(FixedArray::make(WORKER_ENVELOPE_BYTES, b'\x00')),
  )
  mock.deliver_chunk_payload(old_tag.worker_gen, old_tag, stale_tb)
  let after_switch = pool.tick()
  assert_true(
    after_switch.length() == 1 && after_switch[0] is DiscardedStale(_, _),
  )
  assert_eq(stale_tb.is_transferred(), true)
}

///|
test "SWB3-048 wire frame round-trip and BrowserWorkerPort headless contract" {
  let tag : WorkerRequestTag = {
    worker_gen: 2U,
    req_id: 77UL,
    world_epoch: 3UL,
    cx: -12,
    cz: 45,
    residency: 99UL,
    seed_lo: 42,
    seed_hi: 7,
    gen_ver: 1,
  }
  let req_bytes = encode_wire_request(tag)
  assert_eq(req_bytes.length(), WIRE_REQUEST_BYTES)
  assert_eq(decode_wire_request(req_bytes), Ok(tag))

  let hs : WorkerHandshake = {
    abi_version: WORKER_ABI_VERSION,
    module_id: "selunecraft_worker",
    bundle_digest: "sha256-test-digest-v3",
    schema_version: WORKER_SCHEMA_VERSION,
  }
  match decode_wire_reply(encode_wire_handshake(hs)) {
    Ok(HandshakeReply(decoded)) => assert_eq(decoded, hs)
    _ => fail("expected HandshakeReply")
  }

  match decode_wire_reply(encode_wire_job_error(tag, "bad é")) {
    Ok(JobError(decoded, why)) => {
      assert_eq(decoded, tag)
      assert_eq(why, "bad ?")
    }
    _ => fail("expected JobError")
  }
  assert_eq(encode_wire_crash(""), b"JV3R\x04\x00\x00\x00\x00")
  assert_eq(encode_wire_crash("Aé"), b"JV3R\x04\x02\x00\x00\x00A?")

  let voxels = Bytes::from_array(FixedArray::make(WORKER_VOXEL_BYTES, b'\x02'))
  let env = match encode_worker_envelope(-12, 45, 99L, 42, 7, voxels) {
    Ok(b) => b
    Err(_) => fail("encode_worker_envelope failed")
  }
  match decode_wire_reply(encode_wire_chunk_reply(tag, env)) {
    Ok(ChunkPayload(rtag, tb)) => {
      assert_eq(rtag, tag)
      assert_eq(tb.take_transfer(), Ok(env))
    }
    _ => fail("expected ChunkPayload")
  }

  let arena = match @arena.StagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("StagingArena::init failed")
  }
  let port = BrowserWorkerPort::new_headless(arena)
  assert_eq(port.is_live(), false)
  assert_true(
    WorkerPort::spawn(port, valid_test_config())
    is Err(WorkerUnavailable("NotBootstrapped")),
  )
  port.bootstrap(1)
  assert_eq(port.is_live(), true)
  port.dispose_port()
  assert_eq(port.is_live(), false)
  arena.dispose()
}
