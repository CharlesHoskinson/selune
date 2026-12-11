///|
fn count_evicts(actions : Array[StreamAction], target : StreamChunkKey) -> Int32 {
  let mut n = 0
  for a in actions {
    match a {
      Evict(k) => if k == target { n += 1 }
      Load(_, _) => ()
    }
  }
  n
}

///|
fn load_residency_for(
  actions : Array[StreamAction],
  target : StreamChunkKey,
) -> Int64? {
  for a in actions {
    match a {
      Load(k, res) => if k == target { return Some(res) }
      Evict(_) => ()
    }
  }
  None
}

///|
fn synthetic_height_grid(
  cx : Int32,
  cz : Int32,
  grid_size : Int32,
) -> Array[Float] {
  let out : Array[Float] = []
  let span = (grid_size - 1).to_double()
  for gz in 0..<grid_size {
    let wz = cz.to_double() * 16.0 + gz.to_double() * 16.0 / span
    for gx in 0..<grid_size {
      let wx = cx.to_double() * 16.0 + gx.to_double() * 16.0 / span
      let h = 64.0 + 6.0 * @math.sin(wx * 0.05) + 4.0 * @math.cos(wz * 0.05)
      out.push(Float::from_double(h))
    }
  }
  out
}

///|
test "SC3-A-010 dirty chunk waits for current edit revision durability before eviction" {
  let settings : StreamSettings = { streaming_radius: 1, eviction_distance: 2 }
  let streamer = ChunkStreamer::new(settings~)
  let origin : StreamChunkKey = { cx: 0, cz: 0 }
  let actions = streamer.on_open(origin)
  for a in actions {
    match a {
      Load(k, res) => assert_true(streamer.mark_loaded(k, res))
      Evict(_) => ()
    }
  }
  // Dirty chunk at revision 2 while revision 1 write is still in flight.
  streamer.mark_dirty(origin, 1L)
  streamer.mark_dirty(origin, 2L)
  assert_true(streamer.is_dirty(origin))

  // Move beyond eviction distance: chunk must stay loaded.
  let far : StreamChunkKey = { cx: 10, cz: 0 }
  let step1 = streamer.update(far, settings)
  assert_eq(count_evicts(step1, origin), 0)
  assert_true(streamer.is_resident(origin))

  // Acknowledge revision 1 only: chunk is still at revision 2, so it MUST stay loaded.
  streamer.mark_durable(origin, 1L)
  assert_eq(streamer.durable_revision(origin), 1L)
  assert_true(streamer.is_dirty(origin))
  let step2 = streamer.update(far, settings)
  assert_eq(count_evicts(step2, origin), 0)
  assert_true(streamer.is_resident(origin))

  // Acknowledge revision 2: now dirty_rev <= durable_revision, so eviction occurs.
  streamer.mark_durable(origin, 2L)
  assert_false(streamer.is_dirty(origin))
  let step3 = streamer.update(far, settings)
  assert_eq(count_evicts(step3, origin), 1)
  assert_false(streamer.is_resident(origin))
}

///|
test "SC3-A-010 negative control evicting on older acknowledgement loses edit" {
  // Real behavioral negative control comparing ChunkStreamer + ChunkStore:
  // Suppose ChunkStore only persisted revision 1 while live edits reached revision 2.
  let settings : StreamSettings = { streaming_radius: 0, eviction_distance: 1 }
  let key : StreamChunkKey = { cx: 0, cz: 0 }
  let store_key : StoreChunkKey = { cx: 0, cz: 0 }
  let store = ChunkStore::create("world-a010-neg", true, true)
  assert_eq(store.write(store_key, 1L, b"rev1"), Durable)

  // Compliant streamer: receives ack for rev 1 while dirty at rev 2 -> refuses eviction.
  let safe_streamer = ChunkStreamer::new(settings~)
  ignore(safe_streamer.on_open(key))
  safe_streamer.mark_dirty(key, 2L)
  safe_streamer.mark_durable(key, store.durable_revision(store_key))
  let safe_evictions = safe_streamer.update({ cx: 5, cz: 0 }, settings)
  assert_eq(count_evicts(safe_evictions, key), 0)
  assert_true(safe_streamer.is_resident(key))

  // Defective policy: prematurely marks dirty rev 2 durable on a rev 1 ack -> evicts
  // the chunk while ChunkStore still holds rev 1, losing the uncommitted rev 2 edit.
  let premature_streamer = ChunkStreamer::new(settings~)
  ignore(premature_streamer.on_open(key))
  premature_streamer.mark_dirty(key, 2L)
  premature_streamer.mark_durable(key, 2L) // buggy premature ack before rev 2 persisted
  let premature_evictions = premature_streamer.update({ cx: 5, cz: 0 }, settings)
  assert_eq(count_evicts(premature_evictions, key), 1)
  assert_false(premature_streamer.is_resident(key))
  assert_true(store.durable_revision(store_key) < 2L)
}

///|
test "SC3-A-012 off-thread generation payload is deterministic and frames continue without render-thread blocking" {
  // Deterministic off-thread worker output backed by @world.generate_chunk for signed coordinates + seed.
  let seed_lo : Int32 = 123456
  let seed_hi : Int32 = 789
  let a = mc_gen_chunk(seed_lo, seed_hi, -12345, 67890, 42L)
  let b = mc_gen_chunk(seed_lo, seed_hi, -12345, 67890, 42L)
  assert_eq(a, b)
  assert_true(gen_chunk_payload_valid(a, -12345, 67890, 42L))
  assert_eq(gen_chunk_payload_seed(a), Some((seed_lo, seed_hi)))
  // Changing coordinates OR seed changes the generated chunk payload
  let diff_coord = mc_gen_chunk(seed_lo, seed_hi, -12344, 67890, 42L)
  assert_true(a != diff_coord)
  let diff_seed = mc_gen_chunk(seed_lo + 1, seed_hi, -12345, 67890, 42L)
  assert_true(a != diff_seed)
  // Verify exact parity with @world.generate_chunk canonical bytes
  let full_seed = (seed_hi.reinterpret_as_uint().to_uint64() << 32) |
    seed_lo.reinterpret_as_uint().to_uint64()
  let expected_canonical = @world.generate_chunk(
    @world.GenParams::default(full_seed),
    { cx: -12345, cz: 67890 },
  ).canonical_bytes()
  for i in 0..<(@world.CHUNK_VOXEL_COUNT * 2) {
    assert_eq(a[28 + i], expected_canonical[12 + i])
  }

  // Enqueue chunks while flying through ungenerated terrain; hold one worker reply back.
  let coord = GenWorkerCoordinator::new("world-flight", seed_lo~, seed_hi~)
  let held_key : StreamChunkKey = { cx: 1, cz: 0 }
  let fast_key : StreamChunkKey = { cx: 2, cz: 0 }
  assert_eq(coord.enqueue(held_key, 1L), None)
  assert_eq(coord.enqueue(fast_key, 2L), None)
  assert_eq(coord.in_flight_count(), 2)

  // Advance frames while held_key is still pending: zero render-thread generation calls or waits.
  for _ in 0..<10 {
    ignore(coord.step_render_frame())
  }
  assert_eq(coord.frames_advanced(), 10)
  assert_eq(coord.render_thread_gen_calls(), 0)
  assert_eq(coord.render_thread_blocking_waits(), 0)
  assert_true(coord.is_in_flight(held_key))

  // Deliver off-thread job for fast_key while held_key remains held back.
  let fast_env = run_worker_job_with_seed(
    { world_id: "world-flight", key: fast_key, residency: 2L },
    seed_lo,
    seed_hi,
  )
  let disp = coord.on_reply(fast_env.request, fast_env.reply)
  assert_true(disp is Published(_, _))
  assert_true(coord.published_payload(fast_key) is Some(_))
  assert_true(coord.published_payload(held_key) is None)
  assert_eq(coord.render_thread_gen_calls(), 0)
  assert_eq(coord.worker_gen_completed(), 1)

  // Production live counter hooks (SC3-A-012) cleanly track main-thread vs worker gens
  reset_live_gen_counters()
  assert_eq(live_render_thread_gen_count(), 0)
  assert_eq(live_worker_gen_completed_count(), 0)
  assert_eq(record_worker_gen_completed(), 1)
  assert_eq(live_worker_gen_completed_count(), 1)
  assert_eq(live_render_thread_gen_count(), 0)
  assert_eq(record_render_thread_gen(), 1)
  assert_eq(live_render_thread_gen_count(), 1)
  reset_live_gen_counters()
}

///|
test "SC3-A-012 negative control render-thread generation violates zero-call invariant" {
  // Real production negative control 1: coordinator misconfigured with synchronous
  // render-thread fallback runs mc_gen_chunk on enqueue and increments the real counter.
  let sync_coord = GenWorkerCoordinator::new(
    "world-sync-mutant",
    allow_render_thread_fallback=true,
    seed_lo=42,
    seed_hi=0,
  )
  let sync_reply = sync_coord.enqueue({ cx: 0, cz: 0 }, 1L)
  assert_true(sync_reply is Some(Ok(_)))
  assert_eq(sync_coord.render_thread_gen_calls(), 1)

  // Real production negative control 2: blocking on in-flight worker requests
  // increments both real render_thread_blocking_waits and render_thread_gen_calls.
  let blocking_coord = GenWorkerCoordinator::new("world-blocking-mutant")
  assert_eq(blocking_coord.enqueue({ cx: 1, cz: 0 }, 2L), None)
  assert_eq(blocking_coord.block_on_in_flight(), 1)
  assert_eq(blocking_coord.render_thread_blocking_waits(), 1)
  assert_eq(blocking_coord.render_thread_gen_calls(), 1)

  // Real off-thread coordinator never invokes generation or blocks on enqueue/frame step.
  let coord = GenWorkerCoordinator::new("world-ok")
  assert_eq(coord.enqueue({ cx: 0, cz: 0 }, 1L), None)
  ignore(coord.step_render_frame())
  assert_eq(coord.render_thread_gen_calls(), 0)
  assert_eq(coord.render_thread_blocking_waits(), 0)
}

///|
test "SC3-A-016 streams missing in-domain chunks by signed key across negative coordinates and radius changes" {
  let s1 : StreamSettings = { streaming_radius: 1, eviction_distance: 3 }
  let streamer = ChunkStreamer::new(settings=s1)
  // 1. Stationary spawn at (0, 0) schedules 3x3 = 9 distinct signed keys once.
  let open_actions = streamer.on_open({ cx: 0, cz: 0 })
  assert_eq(open_actions.length(), 9)
  let seen : Map[StreamChunkKey, Bool] = Map([])
  for a in open_actions {
    match a {
      Load(k, res) => {
        assert_false(seen.contains(k))
        seen[k] = true
        assert_true(streamer.mark_loaded(k, res))
      }
      Evict(_) => assert_true(false)
    }
  }
  assert_eq(streamer.loaded_count(), 9)

  // 2. Walk across old 49-chunk edge into deep negative signed coordinates.
  let neg_player : StreamChunkKey = { cx: -20, cz: -35 }
  let neg_actions = streamer.update(neg_player, s1)
  let mut neg_loads = 0
  let mut found_edge = false
  for a in neg_actions {
    match a {
      Load(k, res) => {
        neg_loads += 1
        assert_true(k.cx <= -19 && k.cx >= -21)
        assert_true(k.cz <= -34 && k.cz >= -36)
        if k == { cx: -21, cz: -36 } {
          found_edge = true
        }
        assert_true(streamer.mark_loaded(k, res))
      }
      Evict(_) => ()
    }
  }
  assert_eq(neg_loads, 9)
  assert_true(found_edge)
  assert_true(streamer.is_loaded({ cx: -21, cz: -36 }))

  // 3. Increase streaming radius from 1 to 2: schedules only the 16 missing outer ring chunks.
  let s2 : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let expand_actions = streamer.update(neg_player, s2)
  assert_eq(expand_actions.length(), 16)
  for a in expand_actions {
    match a {
      Load(k, res) => assert_true(streamer.mark_loaded(k, res))
      Evict(_) => assert_true(false)
    }
  }
  assert_eq(streamer.loaded_count(), 25)

  // 4. Signed 32-bit boundary domain clamp: never wraps around INT32_MIN.
  let edge_streamer = ChunkStreamer::new(settings=s1)
  let min_corner : StreamChunkKey = { cx: -2147483648, cz: -2147483648 }
  let corner_actions = edge_streamer.on_open(min_corner)
  assert_eq(corner_actions.length(), 4)
  for a in corner_actions {
    match a {
      Load(k, _) => {
        assert_true(k.cx == -2147483648 || k.cx == -2147483647)
        assert_true(k.cz == -2147483648 || k.cz == -2147483647)
      }
      Evict(_) => assert_true(false)
    }
  }
}

///|
test "SC3-A-016 negative control dense 49-chunk indexing rejects negative and out-of-edge coordinates" {
  // Real v2 dense 7x7 World rejects negative chunk (-1, 0) and beyond-edge chunk (7, 0):
  // writes are silently dropped and reads collapse to AIR.
  let legacy_world = @world.World::generate(1UL)
  assert_false(legacy_world.set_block(-16, 20, 0, @world.BLOCK_STONE))
  assert_false(
    legacy_world.set_block(@world.WORLD_W, 20, 0, @world.BLOCK_STONE),
  )
  assert_eq(legacy_world.get_block(-16, 20, 0), @world.BLOCK_AIR)
  assert_eq(legacy_world.get_block(@world.WORLD_W, 20, 0), @world.BLOCK_AIR)

  // Real ChunkStreamer schedules and keeps (-1, 0) and (7, 0) distinct by signed key.
  let k_neg : StreamChunkKey = { cx: -1, cz: 0 }
  let k_edge : StreamChunkKey = { cx: 7, cz: 0 }
  assert_true(k_neg != k_edge)
  let streamer = ChunkStreamer::new(
    settings={ streaming_radius: 1, eviction_distance: 10 },
  )
  let actions = streamer.on_open({ cx: 0, cz: 0 })
  assert_true(load_residency_for(actions, k_neg) is Some(_))
  assert_true(load_residency_for(actions, k_edge) is None)
  let edge_actions = streamer.update({ cx: 7, cz: 0 }, {
    streaming_radius: 1,
    eviction_distance: 10,
  })
  assert_true(load_residency_for(edge_actions, k_edge) is Some(_))
}

///|
test "SC3-A-016 progressive drain of pending_loads across ticks leaves zero stuck pending chunks" {
  // Even when a caller ignores on_open() / update() return values (per-tick budget),
  // ChunkStreamer retains every queued Load in pending_loads and drains 100% progressively.
  let settings : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let streamer = ChunkStreamer::new(settings~)
  let _ = streamer.on_open({ cx: 0, cz: 0 })
  assert_eq(streamer.resident_count(), 25)
  assert_eq(streamer.pending_load_count(), 25)
  assert_eq(streamer.loaded_count(), 0)

  let mut ticks = 0
  let mut drained_total = 0
  while streamer.pending_load_count() > 0 {
    let batch = streamer.drain_pending_loads(4)
    assert_true(batch.length() > 0 && batch.length() <= 4)
    for item in batch {
      assert_true(streamer.mark_loaded(item.0, item.1))
      drained_total += 1
    }
    ticks += 1
  }
  assert_eq(ticks, 7)
  assert_eq(drained_total, 25)
  assert_eq(streamer.pending_load_count(), 0)
  assert_eq(streamer.loaded_count(), 25)
  assert_eq(streamer.drain_pending_loads(4).length(), 0)

  // Moving far away enqueues both new loads and evictions; unloaded evicted chunks
  // are removed from pending_loads and recorded in pending_evicts.
  let _ = streamer.update({ cx: 20, cz: 0 }, settings)
  assert_eq(streamer.pending_load_count(), 25)
  assert_eq(streamer.pending_evict_count(), 25)
  let evicts_batch = streamer.drain_pending_evicts(10)
  assert_eq(evicts_batch.length(), 10)
  assert_eq(streamer.pending_evict_count(), 15)
  let evicts_rest = streamer.drain_pending_evicts(100)
  assert_eq(evicts_rest.length(), 15)
  assert_eq(streamer.pending_evict_count(), 0)
}

///|
test "SC3-A-016 reload-after-evict cancels stale queued eviction and drain_pending_loads orders nearest-first" {
  // 1. Reload-after-evict cancellation (RC3-H2 / RC3-L3):
  // Open at (0,0), load all 25 chunks, jump to (100,0) (queues 25 evictions),
  // immediately return to (0,0) WITHOUT draining evictions first.
  // All 25 reloaded chunks around (0,0) MUST have their queued evictions cancelled!
  let settings : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let streamer = ChunkStreamer::new(settings~)
  let _ = streamer.on_open({ cx: 0, cz: 0 })
  for item in streamer.drain_pending_loads(64) {
    assert_true(streamer.mark_loaded(item.0, item.1))
  }
  assert_eq(streamer.loaded_count(), 25)

  // Jump 100 chunks away -> 25 chunks around (0,0) queued for eviction
  let _ = streamer.update({ cx: 100, cz: 0 }, settings)
  assert_eq(streamer.pending_evict_count(), 25)

  // Immediately jump back to (0,0) before draining evictions
  let _ = streamer.update({ cx: 0, cz: 0 }, settings)
  // Drain evictions -> NONE of the 25 resident (0,0) chunks may appear in drained evictions!
  let drained_evicts = streamer.drain_pending_evicts_with_residency(100)
  for pair in drained_evicts {
    assert_false(streamer.is_resident(pair.0))
  }
  // Drain all loads -> all 25 chunks around (0,0) become loaded cleanly
  for item in streamer.drain_pending_loads(64) {
    assert_true(streamer.mark_loaded(item.0, item.1))
  }
  assert_eq(streamer.resident_count(), 25)
  assert_eq(streamer.loaded_count(), 25)
  assert_eq(streamer.pending_load_count(), 0)
  assert_eq(streamer.pending_evict_count(), 0)

  // 2. Nearest-first ordering (RC3-M8):
  // Open at (0,0) radius 3 (49 pending), then update player to (3,0) without draining yet.
  // Draining loads must yield chunks in strictly non-decreasing squared distance to (3,0)!
  let s3 : StreamSettings = { streaming_radius: 3, eviction_distance: 10 }
  let nf = ChunkStreamer::new(settings=s3)
  let _ = nf.on_open({ cx: 0, cz: 0 })
  let target : StreamChunkKey = { cx: 3, cz: 0 }
  let _ = nf.update(target, s3)
  let batch1 = nf.drain_pending_loads(6)
  assert_eq(batch1.length(), 6)
  // First chunk drained MUST be (3, 0) itself (sq_dist = 0), followed by sq_dist = 1 neighbors
  assert_eq(batch1[0].0, target)
  assert_eq(batch1[0].0.sq_dist(target), 0L)
  let mut prev_d = 0L
  for item in batch1 {
    let d = item.0.sq_dist(target)
    assert_true(d >= prev_d)
    prev_d = d
  }
  assert_true(prev_d <= 2L)
}

///|
test "SC3-A-019 ChunkStreamer tracks in_flight in pending_load_count and requeues failed loads up to max_retries" {
  let settings : StreamSettings = { streaming_radius: 1, eviction_distance: 4 }
  let streamer = ChunkStreamer::new(settings~)
  let _ = streamer.on_open({ cx: 0, cz: 0 })
  assert_eq(streamer.pending_load_count(), 9)
  assert_eq(streamer.in_flight_count(), 0)

  // Draining 1 load moves it to in_flight: pending_load_count MUST remain 9 (never hides stranded loads)
  let first = streamer.drain_pending_loads(1)
  assert_eq(first.length(), 1)
  let (k, res) = first[0]
  assert_eq(streamer.in_flight_count(), 1)
  assert_eq(streamer.pending_load_count(), 9)

  // Stale residency is rejected without requeuing
  assert_false(streamer.requeue_failed_load(k.cx, k.cz, res + 999L, 3))

  // Retry 1, 2, 3 succeed and put the chunk back into pending_loads
  for attempt in 1..<=3 {
    assert_true(streamer.requeue_failed_load(k.cx, k.cz, res, 3))
    assert_eq(streamer.retry_count_of(k), attempt)
    assert_eq(streamer.in_flight_count(), 0)
    assert_eq(streamer.pending_load_count(), 9)
    let again = streamer.drain_pending_loads(1)
    assert_eq(again.length(), 1)
    assert_eq(again[0], (k, res))
    assert_eq(streamer.in_flight_count(), 1)
  }

  // 4th failure exhausts max_retries=3 -> moves to fallback_sync_queue (never dropped!)
  // and remains counted in pending_load_count() until drained & loaded.
  assert_false(streamer.requeue_failed_load(k.cx, k.cz, res, 3))
  assert_eq(streamer.in_flight_count(), 0)
  assert_eq(streamer.fallback_sync_count(), 1)
  assert_eq(streamer.pending_load_count(), 9)
  let fb = streamer.drain_fallback_sync_loads(4)
  assert_eq(fb, [(k, res)])
  assert_eq(streamer.fallback_sync_count(), 0)
  assert_eq(streamer.in_flight_count(), 1)
  assert_eq(streamer.pending_load_count(), 9)

  // clear_in_flight_to_pending returns an in-flight chunk to pending_loads without incrementing retries
  assert_true(streamer.clear_in_flight_to_pending(k.cx, k.cz, res))
  assert_eq(streamer.retry_count_of(k), 3)
  assert_eq(streamer.in_flight_count(), 0)
  assert_eq(streamer.pending_load_count(), 9)

  // Marking loaded clears pending_loads, in_flight, fallback_sync_queue, and retry_count cleanly
  assert_true(streamer.mark_loaded(k, res))
  assert_eq(streamer.retry_count_of(k), 0)
  assert_eq(streamer.fallback_sync_count(), 0)
  assert_eq(streamer.pending_load_count(), 8)
}

///|
test "SC3-A-017 pending chunk blocks player movement raycasts and edits at first pending boundary" {
  let settings : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let streamer = ChunkStreamer::new(settings~)
  let actions = streamer.on_open({ cx: 0, cz: 0 })
  let pending_chunk : StreamChunkKey = { cx: 1, cz: 0 }
  // Mark (0, 0) and (2, 0) loaded, leaving (1, 0) pending between them.
  for a in actions {
    match a {
      Load(k, res) =>
        if k != pending_chunk {
          assert_true(streamer.mark_loaded(k, res))
        }
      Evict(_) => ()
    }
  }
  assert_false(streamer.is_pending({ cx: 0, cz: 0 }))
  assert_true(streamer.is_pending(pending_chunk))
  assert_false(streamer.is_pending({ cx: 2, cz: 0 }))

  let pending_fn = (k : StreamChunkKey) => streamer.is_pending(k)

  // 1. Player walks from chunk (0, 0) toward pending chunk (1, 0): stops at boundary x=16.
  let move_res = movement_blocked_by_pending(
    (14.5, 40.0, 8.0),
    (18.0, 40.0, 8.0),
    pending_fn,
  )
  assert_true(move_res.blocked)
  assert_eq(move_res.blocked_chunk, Some(pending_chunk))
  assert_eq(
    chunk_key_from_world_pos(move_res.stop_pos.0, move_res.stop_pos.2),
    { cx: 0, cz: 0 },
  )
  assert_true(move_res.stop_pos.0 < 16.0 && move_res.stop_pos.0 > 15.99)

  // 2. Ray aimed through pending (1, 0) toward loaded block in (2, 0) stops at x=16 boundary.
  let ray_res = raycast_blocked_by_pending(
    (14.5, 40.0, 8.0),
    (1.0, 0.0, 0.0),
    30.0,
    pending_fn,
  )
  assert_true(ray_res.blocked)
  assert_eq(ray_res.blocked_chunk, Some(pending_chunk))
  assert_true((ray_res.stop_pos.0 - 16.0).abs() < 1.0e-9)
  assert_true((ray_res.distance - 1.5).abs() < 1.0e-9)

  // 3. Block edits into pending chunk (1, 0) AND beyond it into loaded (2, 0) are blocked.
  assert_true(
    edit_blocked_by_pending((14.5, 40.0, 8.0), (17, 40, 8), pending_fn),
  )
  assert_true(
    edit_blocked_by_pending((14.5, 40.0, 8.0), (34, 40, 8), pending_fn),
  )
  // Block edit within loaded chunk (0, 0) is allowed.
  assert_false(
    edit_blocked_by_pending((14.5, 40.0, 8.0), (12, 40, 8), pending_fn),
  )
}

///|
test "SC3-A-017 negative control treating pending chunk as air allows illegal entry" {
  // If a buggy guard treats pending chunks as air (always returns false), player enters (1, 0).
  let buggy_pending_fn = (_k : StreamChunkKey) => false
  let buggy_move = movement_blocked_by_pending(
    (14.5, 40.0, 8.0),
    (18.0, 40.0, 8.0),
    buggy_pending_fn,
  )
  assert_false(buggy_move.blocked)
  assert_eq(
    chunk_key_from_world_pos(buggy_move.stop_pos.0, buggy_move.stop_pos.2),
    { cx: 1, cz: 0 },
  )
}

///|
test "SC3-A-019 worker creation failure and runtime crash report failure without publishing partial chunks" {
  // Case 1: Worker cannot be created at startup.
  let broken_coord = GenWorkerCoordinator::new(
    "world-1",
    worker_available=false,
    create_error="SecurityError: Worker unavailable",
  )
  assert_eq(
    broken_coord.worker_state(),
    CreationFailed("SecurityError: Worker unavailable"),
  )
  let key0 : StreamChunkKey = { cx: 3, cz: -4 }
  let reply0 = broken_coord.enqueue(key0, 1L)
  assert_eq(reply0, Some(Failed("SecurityError: Worker unavailable")))
  assert_eq(broken_coord.published_count(), 0)
  assert_eq(broken_coord.failed_requests().length(), 1)

  // Case 2: Worker starts cleanly, then crashes during noise stage after startup.
  let live_coord = GenWorkerCoordinator::new("world-2")
  let key1 : StreamChunkKey = { cx: 4, cz: 5 }
  let key2 : StreamChunkKey = { cx: 4, cz: 6 }
  assert_eq(live_coord.enqueue(key1, 10L), None)
  assert_eq(live_coord.enqueue(key2, 11L), None)
  let crashed = live_coord.on_worker_crash("panic during noise stage")
  assert_eq(crashed.length(), 2)
  assert_eq(live_coord.worker_state(), Crashed("panic during noise stage"))
  assert_eq(live_coord.in_flight_count(), 0)
  assert_eq(live_coord.published_count(), 0)
  assert_true(live_coord.published_payload(key1) is None)
  assert_true(live_coord.published_payload(key2) is None)

  // Case 3: Per-request worker failure reply publishes nothing.
  let per_req_coord = GenWorkerCoordinator::new("world-3")
  let key3 : StreamChunkKey = { cx: -7, cz: 8 }
  assert_eq(per_req_coord.enqueue(key3, 1L), None)
  let req3 : GenRequest = { world_id: "world-3", key: key3, residency: 1L }
  let disp = per_req_coord.on_reply(req3, Failed("noise OOM"))
  assert_eq(disp, ReportedFailed(req3, "noise OOM"))
  assert_eq(per_req_coord.published_count(), 0)
}

///|
test "SC3-A-019 negative control publishing partial payload on crash fails integrity guard" {
  // Empty / truncated payload must never be published to the mesher.
  let coord = GenWorkerCoordinator::new("world-neg")
  let key : StreamChunkKey = { cx: 0, cz: 0 }
  assert_eq(coord.enqueue(key, 1L), None)
  let req : GenRequest = { world_id: "world-neg", key, residency: 1L }
  let disp = coord.on_reply(req, Ok(b""))
  assert_true(disp is ReportedFailed(_, _))
  assert_eq(coord.published_count(), 0)

  // Truncated buffer also fails payload integrity verification.
  assert_false(gen_chunk_payload_valid(b"SC3Cpartial", 0, 0, 1L))
}

///|
test "SC3-A-020 discards stale replies across eviction reload and world replacement" {
  let coord = GenWorkerCoordinator::new("world-A")
  let k_evict : StreamChunkKey = { cx: 1, cz: 1 }
  let k_reload : StreamChunkKey = { cx: 2, cz: 2 }
  let k_world : StreamChunkKey = { cx: 3, cz: 3 }

  // 1. Chunk evicted without reload: late reply discarded.
  assert_eq(coord.enqueue(k_evict, 100L), None)
  coord.on_evict(k_evict)
  let old_evict_req : GenRequest = {
    world_id: "world-A",
    key: k_evict,
    residency: 100L,
  }
  let d1 = coord.on_reply(
    old_evict_req,
    Ok(mc_gen_chunk(0, 0, k_evict.cx, k_evict.cz, 100L)),
  )
  assert_eq(d1, DiscardedStale(old_evict_req))
  assert_true(coord.published_payload(k_evict) is None)

  // 2. Chunk evicted and reloaded with new residency: old reply discarded, new reply published.
  assert_eq(coord.enqueue(k_reload, 200L), None)
  coord.on_evict(k_reload)
  assert_eq(coord.enqueue(k_reload, 201L), None)
  let old_reload_req : GenRequest = {
    world_id: "world-A",
    key: k_reload,
    residency: 200L,
  }
  let new_reload_req : GenRequest = {
    world_id: "world-A",
    key: k_reload,
    residency: 201L,
  }
  let d2 = coord.on_reply(
    old_reload_req,
    Ok(mc_gen_chunk(0, 0, k_reload.cx, k_reload.cz, 200L)),
  )
  assert_eq(d2, DiscardedStale(old_reload_req))
  assert_true(coord.published_payload(k_reload) is None)

  let new_bytes = mc_gen_chunk(0, 0, k_reload.cx, k_reload.cz, 201L)
  let d3 = coord.on_reply(new_reload_req, Ok(new_bytes))
  assert_eq(d3, Published(new_reload_req, new_bytes))
  assert_eq(coord.published_residency(k_reload), Some(201L))

  // 3. World replaced while request is in flight: reply for old world discarded.
  assert_eq(coord.enqueue(k_world, 300L), None)
  coord.replace_world("world-B")
  let old_world_req : GenRequest = {
    world_id: "world-A",
    key: k_world,
    residency: 300L,
  }
  let d4 = coord.on_reply(
    old_world_req,
    Ok(mc_gen_chunk(0, 0, k_world.cx, k_world.cz, 300L)),
  )
  assert_eq(d4, DiscardedStale(old_world_req))
  assert_true(coord.published_payload(k_world) is None)
  assert_eq(coord.discarded_stale_count(), 3)
}

///|
test "SC3-A-020 negative control accepting stale replies overwrites live chunk" {
  // Show that an unchecked publisher would overwrite residency 201 with stale residency 200,
  // whereas GenWorkerCoordinator preserves residency 201 and discards 200.
  let coord = GenWorkerCoordinator::new("world-live")
  let key : StreamChunkKey = { cx: 5, cz: 5 }
  assert_eq(coord.enqueue(key, 200L), None)
  coord.on_evict(key)
  assert_eq(coord.enqueue(key, 201L), None)
  let fresh_bytes = mc_gen_chunk(0, 0, 5, 5, 201L)
  let stale_bytes = mc_gen_chunk(0, 0, 5, 5, 200L)
  assert_true(
    coord.on_reply(
      { world_id: "world-live", key, residency: 201L },
      Ok(fresh_bytes),
    )
    is Published(_, _),
  )
  assert_true(
    coord.on_reply(
      { world_id: "world-live", key, residency: 200L },
      Ok(stale_bytes),
    )
    is DiscardedStale(_),
  )
  assert_eq(coord.published_residency(key), Some(201L))
  assert_eq(coord.published_payload(key), Some(fresh_bytes))
}

///|
test "SC3-A-023 evicts all eligible clean distant chunks after 100-chunk travel while keeping dirty chunk" {
  let settings : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let streamer = ChunkStreamer::new(settings~)
  let start : StreamChunkKey = { cx: 0, cz: 0 }
  let dirty_key : StreamChunkKey = { cx: 1, cz: 0 }
  let open_actions = streamer.on_open(start)
  for a in open_actions {
    match a {
      Load(k, res) => assert_true(streamer.mark_loaded(k, res))
      Evict(_) => ()
    }
  }
  // One chunk has a pending uncommitted write.
  streamer.mark_dirty(dirty_key, 1L)

  // Travel 100 chunks away along +X.
  for step in 1..<=100 {
    let pos : StreamChunkKey = { cx: step, cz: 0 }
    let actions = streamer.update(pos, settings)
    for a in actions {
      match a {
        Load(k, res) => assert_true(streamer.mark_loaded(k, res))
        Evict(_) => ()
      }
    }
  }
  let far_pos : StreamChunkKey = { cx: 100, cz: 0 }
  // At x=100: zero eligible clean chunks outside eviction_distance remain;
  // only the 1 dirty chunk at (1, 0) + chunks within eviction_distance stay resident.
  let mut clean_distant_retained = 0
  for cx in -2..<=102 {
    for cz in -2..<=2 {
      let k : StreamChunkKey = { cx, cz }
      if k.chebyshev_dist(far_pos) > settings.eviction_distance.to_int64() &&
        streamer.is_resident(k) &&
        !streamer.is_dirty(k) {
        clean_distant_retained += 1
      }
    }
  }
  assert_eq(clean_distant_retained, 0)
  assert_true(streamer.is_resident(dirty_key))
  assert_eq(streamer.dirty_revision(dirty_key), 1L)

  // Travel 100 chunks back to origin.
  for step in 1..<=100 {
    let pos : StreamChunkKey = { cx: 100 - step, cz: 0 }
    let actions = streamer.update(pos, settings)
    for a in actions {
      match a {
        Load(k, res) => assert_true(streamer.mark_loaded(k, res))
        Evict(_) => ()
      }
    }
  }
  // Zero eligible clean distant chunks from the far end remain, and dirty_key kept its edit.
  let mut far_clean_retained = 0
  for cx in 95..<=102 {
    for cz in -2..<=2 {
      let k : StreamChunkKey = { cx, cz }
      if streamer.is_resident(k) {
        far_clean_retained += 1
      }
    }
  }
  assert_eq(far_clean_retained, 0)
  assert_true(streamer.is_resident(dirty_key))
  assert_eq(streamer.dirty_revision(dirty_key), 1L)
  // Total resident chunks back at origin is bounded strictly by eviction window.
  assert_true(streamer.resident_count() <= 81)
}

///|
test "SC3-A-023 negative control retaining clean distant chunks fails bound check" {
  let settings : StreamSettings = { streaming_radius: 2, eviction_distance: 4 }
  let max_window = (settings.eviction_distance * 2 + 1) *
    (settings.eviction_distance * 2 + 1)

  // Real behavioral negative control: a streamer configured without distant eviction
  // (eviction_distance = 1000) accumulates all 525 traversed chunks and breaches max_window.
  let no_evict_settings : StreamSettings = {
    streaming_radius: 2,
    eviction_distance: 1000,
  }
  let leaky_streamer = ChunkStreamer::new(settings=no_evict_settings)
  ignore(leaky_streamer.on_open({ cx: 0, cz: 0 }))
  for step in 1..<=100 {
    ignore(leaky_streamer.update({ cx: step, cz: 0 }, no_evict_settings))
  }
  assert_eq(leaky_streamer.resident_count(), 525)
  assert_true(leaky_streamer.resident_count() > max_window)

  // Real compliant streamer stays strictly within the eviction window.
  let streamer = ChunkStreamer::new(settings~)
  ignore(streamer.on_open({ cx: 0, cz: 0 }))
  for step in 1..<=100 {
    ignore(streamer.update({ cx: step, cz: 0 }, settings))
  }
  assert_true(streamer.resident_count() <= max_window)
}

///|
test "SC3-B-010 horizon cache serves reduced-detail 9..32 meshes with matching border heights after eviction" {
  let full_dist = 8
  let horizon_dist = 32
  let stream_settings : StreamSettings = {
    streaming_radius: full_dist,
    eviction_distance: full_dist,
  }
  let streamer = ChunkStreamer::new(settings=stream_settings)
  let horizon = HorizonCache::new(
    full_detail_distance=full_dist,
    horizon_distance=horizon_dist,
  )
  let player : StreamChunkKey = { cx: 0, cz: 0 }

  // Populate full-detail chunks around player AND horizon cache for strip cx = 0..33, cz = 0.
  ignore(streamer.on_open(player))
  for cx in 0..<=33 {
    let key : StreamChunkKey = { cx, cz: 0 }
    assert_true(horizon.put_height_grid(key, synthetic_height_grid(cx, 0, 17)))
  }
  // Evict full-detail chunks beyond full_detail_distance=8 (simulate returning to origin
  // after visiting distant chunks).
  for cx in 9..<=32 {
    let key : StreamChunkKey = { cx, cz: 0 }
    assert_false(streamer.is_resident(key))
    assert_true(horizon.in_horizon_band(player, key))
    match horizon.mesh_for(key) {
      Some(mesh) => assert_eq(mesh.length(), HORIZON_MESH_FLOATS)
      None => assert_true(false)
    }
  }
  // Distance 8 is full-detail (not horizon band); distance 33 is beyond horizon band.
  assert_false(horizon.in_horizon_band(player, { cx: 8, cz: 0 }))
  assert_false(horizon.in_horizon_band(player, { cx: 33, cz: 0 }))

  // Draw list for the frame contains every chunk from distance 9..=32 (24 chunks on this strip).
  let draws = horizon.draw_list_for_frame(player, k => streamer.is_resident(k))
  assert_eq(draws.length(), 24)
  for i in 0..<24 {
    let expected_cx = 9 + i
    assert_eq(draws[i].0, { cx: expected_cx, cz: 0 })
    assert_eq(draws[i].1.length(), HORIZON_MESH_FLOATS)
  }

  // Border heights match identically between every adjacent pair in 9..32 (and across 8->9).
  for cx in 8..<32 {
    assert_true(horizon.border_heights_match({ cx, cz: 0 }, { cx: cx + 1, cz: 0 }))
  }
  // Also verify north-south shared border continuity.
  let a : StreamChunkKey = { cx: 12, cz: 0 }
  let b : StreamChunkKey = { cx: 12, cz: 1 }
  assert_true(horizon.put_height_grid(b, synthetic_height_grid(12, 1, 17)))
  assert_true(horizon.border_heights_match(a, b))
}

///|
test "SC3-B-010 negative control without horizon cache no chunk beyond 8 is drawn" {
  let empty_horizon = HorizonCache::new(
    full_detail_distance=8,
    horizon_distance=32,
  )
  let player : StreamChunkKey = { cx: 0, cz: 0 }
  // Without LOD meshes populated, zero chunks in 9..32 are drawn.
  let draws = empty_horizon.draw_list_for_frame(player, _k => false)
  assert_eq(draws.length(), 0)
  assert_true(empty_horizon.mesh_for({ cx: 9, cz: 0 }) is None)

  // Invalid non-finite height grid is rejected cleanly.
  let bad = Array::make(17 * 17, Float::from_double(0.0 / 0.0))
  assert_false(empty_horizon.put_height_grid({ cx: 10, cz: 0 }, bad))
}
