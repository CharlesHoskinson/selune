///|
/// Whitebox verification tests for `libs/jenevelle/opfs` (`SWB3-033`..`SWB3-047`).

///|
fn make_sc3c_payload(fill : Byte) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(CANONICAL_CHUNK_BYTES, fill)
  // "SC3C" little-endian (0x53433343)
  buf[0] = b'\x43'
  buf[1] = b'\x33'
  buf[2] = b'\x43'
  buf[3] = b'\x53'
  Bytes::from_array(buf)
}

///|
test "SWB3-033 SCR3/SCC3 canonical region encoding, 24592 data offset, 24588 SC3C, and CRC32 quarantine" {
  let p0 = make_sc3c_payload(b'\x11')
  let p1 = make_sc3c_payload(b'\x22')
  assert_true(is_canonical_sc3c_payload(p0))
  assert_false(is_canonical_sc3c_payload(b"short"))

  let encoded = match
    encode_region(0, 0, [
      { cx: 0, cz: 0, revision: 3UL, payload: p0 },
      { cx: 5, cz: 7, revision: 9UL, payload: p1 },
    ]) {
    Ok(b) => b
    Err(e) => fail("encode_region failed: " + @debug.to_string(e))
  }
  assert_eq(encoded.length(), DATA_START_OFFSET + 2 * (CHUNK_HEADER_BYTES + CANONICAL_CHUNK_BYTES))
  assert_eq(DATA_START_OFFSET, 24592)

  // Decode intact region
  let decoded = match decode_region(encoded, expected_rx=Some(0), expected_rz=Some(0)) {
    Ok(r) => r
    Err(e) => fail("decode_region failed: " + @debug.to_string(e))
  }
  assert_eq(decoded.chunks.length(), 2)
  assert_eq(decoded.quarantined.length(), 0)
  assert_eq(decoded.chunks[0].revision, 3UL)
  assert_true(bytes_equal(decoded.chunks[0].payload, p0))
  assert_eq(decoded.chunks[1].revision, 9UL)
  assert_true(bytes_equal(decoded.chunks[1].payload, p1))

  // Corrupt 1 byte in chunk (0,0) payload -> chunk (0,0) quarantined while healthy peer (5,7) loads!
  let tampered : FixedArray[Byte] = FixedArray::make(encoded.length(), b'\x00')
  for i = 0; i < encoded.length(); i = i + 1 {
    tampered[i] = encoded[i]
  }
  tampered[DATA_START_OFFSET + CHUNK_HEADER_BYTES + 10] = b'\xFF'
  let decoded_bad = match
    decode_region(Bytes::from_array(tampered), expected_rx=Some(0), expected_rz=Some(0)) {
    Ok(r) => r
    Err(e) => fail("expected quarantine, got error: " + @debug.to_string(e))
  }
  assert_eq(decoded_bad.chunks.length(), 1)
  assert_eq(decoded_bad.chunks[0].cx, 5)
  assert_eq(decoded_bad.chunks[0].cz, 7)
  assert_eq(decoded_bad.quarantined.length(), 1)
  assert_eq(decoded_bad.quarantined[0].cx, 0)
  assert_eq(decoded_bad.quarantined[0].reason, "crc32_mismatch")
}

///|
test "SWB3-034 signed 32-bit chunk coordinate floor division and local slot bounds" {
  assert_eq(region_of(0, 0), { rx: 0, rz: 0 })
  assert_eq(region_of(31, 31), { rx: 0, rz: 0 })
  assert_eq(region_of(32, 32), { rx: 1, rz: 1 })
  assert_eq(region_of(-1, -1), { rx: -1, rz: -1 })
  assert_eq(local_coords_of(-1, -1), (31, 31))
  assert_eq(region_of(-32, -32), { rx: -1, rz: -1 })
  assert_eq(local_coords_of(-32, -32), (0, 0))
  assert_eq(region_of(-33, -33), { rx: -2, rz: -2 })
  assert_eq(local_coords_of(-33, -33), (31, 31))
  assert_eq(region_of(-2147483648, 2147483647), { rx: -67108864, rz: 67108863 })
  assert_eq(local_coords_of(-2147483648, 2147483647), (0, 31))
  assert_eq(chunk_slot_index(-1, -1), 1023)
  assert_eq(region_file_name(-1, 2), "r.-1.2.screg")
}

///|
test "SWB3-035 canonical lock key shared across independent tab handles" {
  assert_eq(canonical_lock_key("moon-1", -1, 2), "opfs:moon-1:-1:2")
  let cluster = MockOpfsCluster::new()
  let tab1 = cluster.open_handle("tab-1")
  let tab2 = cluster.open_handle("tab-2")
  let r1 : Ref[ChunkWriteOutcome?] = { val: None }
  let r2 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk("moon-1", -1, 64, 1UL, b"aa", fn(o) { r1.val = Some(o) })
  let _ = tab2.write_chunk("moon-1", -2, 65, 1UL, b"bb", fn(o) { r2.val = Some(o) })
  assert_eq(r1.val, Some(Durable(revision=1UL, unchanged=false)))
  assert_eq(r2.val, Some(Durable(revision=1UL, unchanged=false)))
  let keys = cluster.lock_keys_seen()
  assert_eq(keys.length(), 2)
  assert_eq(keys[0], "opfs:moon-1:-1:2")
  assert_eq(keys[1], "opfs:moon-1:-1:2")
}

///|
test "SWB3-036 pre-commit timeout aborts tentative write so late resume never clobbers newer rev" {
  let cluster = MockOpfsCluster::new(pre_commit_deadline_ms=15000L)
  let tab1 = cluster.open_handle("tab-1")
  let tab2 = cluster.open_handle("tab-2")
  cluster.pause_next_before_commit(true)

  let r1 : Ref[ChunkWriteOutcome?] = { val: None }
  let r2 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk("w36", 0, 0, 1UL, b"old-rev-1", fn(o) { r1.val = Some(o) })
  assert_eq(r1.val, None)
  assert_true(cluster.is_region_locked("w36", 0, 0))

  // Pre-commit deadline fires -> rev 1 aborted, lock released
  cluster.advance_time(15000L)
  match r1.val {
    Some(Failed(LockTimeout(_))) => ()
    other => fail("expected LockTimeout, got " + @debug.to_string(other))
  }
  assert_eq(cluster.abort_count(), 1)

  // Tab 2 commits rev 2 cleanly
  let _ = tab2.write_chunk("w36", 0, 0, 2UL, b"durable-rev-2", fn(o) { r2.val = Some(o) })
  assert_eq(r2.val, Some(Durable(revision=2UL, unchanged=false)))

  // Late resume of paused rev 1 MUST NOT close or overwrite rev 2
  assert_true(cluster.resume_oldest_paused_write())
  let read_res : Ref[Result[ChunkReadOutcome, OpfsError]?] = { val: None }
  let _ = tab2.read_chunk("w36", 0, 0, fn(r) { read_res.val = Some(r) })
  match read_res.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 2UL)
      assert_true(bytes_equal(rec.payload, b"durable-rev-2"))
    }
    other => fail("expected durable rev 2 preserved, got " + @debug.to_string(other))
  }
}

///|
test "SWB3-037 SWB3-039 lock stays held through delayed close and fresh readback past deadline; premature-release mutant caught" {
  // 1. Safe behavior: rev 7 pauses in close AND readback past 15,000ms while tab 2 queues rev 8
  let cluster = MockOpfsCluster::new(waiter_deadline_ms=60000L, pre_commit_deadline_ms=15000L)
  let tab1 = cluster.open_handle("tab-1")
  let tab2 = cluster.open_handle("tab-2")
  cluster.pause_next_in_close(true)
  cluster.pause_next_in_readback(true)

  let r7 : Ref[ChunkWriteOutcome?] = { val: None }
  let r8 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk("w37", 0, 0, 7UL, b"rev7-bytes", fn(o) { r7.val = Some(o) })
  let _ = tab2.write_chunk("w37", 0, 0, 8UL, b"rev8-bytes", fn(o) { r8.val = Some(o) })

  // Advance well past 15,000ms pre-commit deadline while rev 7 is inside close()
  cluster.advance_time(30000L)
  assert_eq(r7.val, None)
  assert_eq(r8.val, None)
  assert_true(cluster.is_region_locked("w37", 0, 0))

  // Finish close() -> enters paused readback; lock MUST STILL be held!
  assert_true(cluster.resume_oldest_paused_write())
  cluster.advance_time(10000L)
  assert_eq(r7.val, None)
  assert_eq(r8.val, None)
  assert_true(cluster.is_region_locked("w37", 0, 0))

  // Finish fresh readback -> rev 7 acks Durable, lock hands off to rev 8, rev 8 commits cleanly!
  assert_true(cluster.resume_oldest_paused_write())
  assert_eq(r7.val, Some(Durable(revision=7UL, unchanged=false)))
  assert_eq(r8.val, Some(Durable(revision=8UL, unchanged=false)))
  assert_eq(cluster.readback_verifications(), 2)

  let final_read : Ref[Result[ChunkReadOutcome, OpfsError]?] = { val: None }
  let _ = tab2.read_chunk("w37", 0, 0, fn(r) { final_read.val = Some(r) })
  match final_read.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 8UL)
      assert_true(bytes_equal(rec.payload, b"rev8-bytes"))
    }
    other => fail("expected rev 8, got " + @debug.to_string(other))
  }

  // 2. Readback mismatch negative control (`SWB3-039`): never acknowledges Durable
  cluster.set_fail_next_readback(true)
  let r9 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk("w37", 0, 0, 9UL, b"rev9-bad-rb", fn(o) { r9.val = Some(o) })
  match r9.val {
    Some(Failed(ReadbackMismatch(_))) => ()
    other => fail("expected ReadbackMismatch, got " + @debug.to_string(other))
  }

  // 3. Premature-release mutant negative control (`SWB3-037`): releasing lock during close allows rev 7 to roll back rev 8!
  let mutant = MockOpfsCluster::new(waiter_deadline_ms=60000L, pre_commit_deadline_ms=15000L)
  mutant.set_premature_release_mutant(true)
  let mt1 = mutant.open_handle("tab-1")
  let mt2 = mutant.open_handle("tab-2")
  mutant.pause_next_in_close(true)
  let mr7 : Ref[ChunkWriteOutcome?] = { val: None }
  let mr8 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = mt1.write_chunk("w37m", 0, 0, 7UL, b"rev7", fn(o) { mr7.val = Some(o) })
  let _ = mt2.write_chunk("w37m", 0, 0, 8UL, b"rev8", fn(o) { mr8.val = Some(o) })
  // Mutant drops lock at 15,000ms -> tab 2 writes rev 8 early, then rev 7 closes on top and rolls back disk to rev 7!
  mutant.advance_time(15000L)
  assert_eq(mr8.val, Some(Durable(revision=8UL, unchanged=false)))
  assert_true(mutant.resume_oldest_paused_write())
  let mread : Ref[Result[ChunkReadOutcome, OpfsError]?] = { val: None }
  let _ = mt2.read_chunk("w37m", 0, 0, fn(r) { mread.val = Some(r) })
  match mread.val {
    Some(Ok(Found(rec))) => assert_eq(rec.revision, 7UL) // Rollback proven -> mutant caught!
    other => fail("mutant should reproduce rollback to rev 7, got " + @debug.to_string(other))
  }
}

///|
test "SWB3-038 waiter reaching queue deadline during hung close is cancelled and skipped" {
  let cluster = MockOpfsCluster::new(waiter_deadline_ms=15000L, pre_commit_deadline_ms=15000L)
  let tab1 = cluster.open_handle("tab-1")
  let tab2 = cluster.open_handle("tab-2")
  let tab3 = cluster.open_handle("tab-3")
  cluster.pause_next_in_close(true)

  let r1 : Ref[ChunkWriteOutcome?] = { val: None }
  let r2 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk("w38", 0, 0, 1UL, b"v1", fn(o) { r1.val = Some(o) })
  let _ = tab2.write_chunk("w38", 0, 0, 2UL, b"v2", fn(o) { r2.val = Some(o) })

  // Waiter tab2 hits 15,000ms deadline while tab1 holds lock inside close()
  cluster.advance_time(15000L)
  assert_eq(r1.val, None)
  match r2.val {
    Some(Failed(WaiterTimeout(_))) => ()
    other => fail("expected WaiterTimeout, got " + @debug.to_string(other))
  }

  // Resume tab1 close -> tab2 MUST stay skipped (disk stays v1), then tab3 succeeds with v3!
  assert_true(cluster.resume_oldest_paused_write())
  assert_eq(r1.val, Some(Durable(revision=1UL, unchanged=false)))
  let mid : Ref[Result[ChunkReadOutcome, OpfsError]?] = { val: None }
  let _ = tab3.read_chunk("w38", 0, 0, fn(r) { mid.val = Some(r) })
  match mid.val {
    Some(Ok(Found(rec))) => assert_eq(rec.revision, 1UL)
    other => fail("expected rev 1 intact after cancelled waiter, got " + @debug.to_string(other))
  }
  let r3 : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = tab3.write_chunk("w38", 0, 0, 3UL, b"v3", fn(o) { r3.val = Some(o) })
  assert_eq(r3.val, Some(Durable(revision=3UL, unchanged=false)))
}

///|
test "SWB3-040 SWB3-041 stale rejection and repeated-revision exact payload classification" {
  let cluster = MockOpfsCluster::new()
  let tab1 = cluster.open_handle("tab-1")
  let tab2 = cluster.open_handle("tab-2")
  let out : Ref[ChunkWriteOutcome?] = { val: None }

  let _ = tab1.write_chunk("w40", 2, 3, 5UL, b"payload-5", fn(o) { out.val = Some(o) })
  assert_eq(out.val, Some(Durable(revision=5UL, unchanged=false)))

  // Below durable -> RejectedStale
  let _ = tab2.write_chunk("w40", 2, 3, 4UL, b"payload-4", fn(o) { out.val = Some(o) })
  assert_eq(out.val, Some(RejectedStale(durable_revision=5UL)))

  // Equal rev + identical payload -> Durable(unchanged=true)
  let _ = tab2.write_chunk("w40", 2, 3, 5UL, b"payload-5", fn(o) { out.val = Some(o) })
  assert_eq(out.val, Some(Durable(revision=5UL, unchanged=true)))

  // Equal rev + different payload -> RejectedConflict
  let _ = tab2.write_chunk("w40", 2, 3, 5UL, b"DIFFERENT", fn(o) { out.val = Some(o) })
  assert_eq(out.val, Some(RejectedConflict(durable_revision=5UL)))
}

///|
test "SWB3-042 SWB3-043 SWB3-046 SWB3-047 edit controller opening queue, epoch fence, dirty pin, retry, and unsaved indicator" {
  let ctrl = ChunkEditController::new("world-a")
  // Record edit while store is still opening (`SWB3-043`)
  let e1 = match ctrl.record_edit(1, 2, b"edit-1", 100L) {
    Ok(e) => e
    Err(err) => fail(@debug.to_string(err))
  }
  assert_eq(e1.target_revision, 1UL)
  assert_eq(ctrl.ready_edits(100L).length(), 0)
  assert_true(ctrl.is_chunk_pinned_dirty(1, 2)) // `SWB3-046`

  // Open completes -> pending edit becomes ready, unsaved indicator clears
  assert_true(ctrl.on_store_opened(1UL, Ok(OpfsAuthority)))
  assert_false(ctrl.unsaved_indicator_visible())
  assert_eq(ctrl.ready_edits(100L).length(), 1)

  // Marking in-flight prevents ready_edits re-dispatch storm (`Audit P1-8`)
  ctrl.set_edit_in_flight(1, 2, e1.edit_seq)
  assert_eq(ctrl.ready_edits(100L).length(), 0)
  ctrl.set_edit_in_flight(1, 2, 0UL)
  assert_eq(ctrl.ready_edits(100L).length(), 1)

  // Transient write failure -> edit retained for retry & unsaved indicator turns ON (`SWB3-042`, `SWB3-047`)
  let a_fail = ctrl.on_write_outcome(
    1UL,
    1,
    2,
    1UL,
    Failed(IoFailure("transient")),
    100L,
  )
  assert_eq(a_fail, ScheduleBackoffRetry(delay_ms=500L, retry_count=1))
  assert_true(ctrl.is_chunk_pinned_dirty(1, 2))
  assert_true(ctrl.unsaved_indicator_visible())

  // Hydrate + divergent stale/conflict -> NEVER silently overwrites disk; preserves conflict (`Audit P1-3`, `Audit P2-13`)
  assert_true(ctrl.mark_hydrated(1UL, 1, 2, 4UL))
  let a_conf = ctrl.on_write_outcome(
    1UL,
    1,
    2,
    1UL,
    RejectedStale(durable_revision=4UL),
    600L,
  )
  assert_eq(a_conf, PreserveDiskAndWarn(disk_revision=4UL))
  assert_true(ctrl.is_chunk_pinned_dirty(1, 2))
  assert_true(ctrl.has_conflicts())
  assert_eq(ctrl.conflict_count(), 1)
  assert_eq(ctrl.active_non_conflicted_pending_count(), 0)
  assert_eq(ctrl.ready_edits(10000L).length(), 0) // blocked until explicit resolution!

  // Subsequent record_edit on conflicted chunk MUST refuse & preserve conflict (`Audit P1-2`, `Audit P1-1`)!
  assert_eq(ctrl.record_edit(1, 2, b"silent-bypass", 610L), Err(ConflictPreserved(4UL)))
  assert_true(ctrl.has_conflicts())
  assert_eq(ctrl.active_non_conflicted_pending_count(), 0)

  // Explicit overwrite resolution advances target rev to 5 with fresh live payload (`Audit P1-3`)
  assert_eq(
    ctrl.resolve_conflict_overwrite(1, 2, b"fresh-live-overwrite-v5", 620L),
    Ok(5UL),
  )
  assert_false(ctrl.has_conflicts())
  assert_eq(ctrl.active_non_conflicted_pending_count(), 1)
  let ready_ov = ctrl.ready_edits(620L)
  assert_eq(ready_ov.length(), 1)
  assert_true(bytes_equal(ready_ov[0].payload, b"fresh-live-overwrite-v5"))

  // Stale ack (rev 1 < target 5) must NOT release dirty pin (`SWB3-046`)
  let _ = ctrl.on_write_outcome(1UL, 1, 2, 1UL, Durable(revision=1UL, unchanged=false), 650L)
  assert_true(ctrl.is_chunk_pinned_dirty(1, 2))

  // Matching durable ack rev 5 releases pin and clears unsaved indicator
  let a_ok = ctrl.on_write_outcome(1UL, 1, 2, 5UL, Durable(revision=5UL, unchanged=false), 700L)
  assert_eq(a_ok, AcknowledgedDurable(5UL))
  assert_false(ctrl.is_chunk_pinned_dirty(1, 2))
  assert_eq(ctrl.active_non_conflicted_pending_count(), 0)
  assert_false(ctrl.unsaved_indicator_visible())

  // Retry cap at MAX_RETRY_ATTEMPTS = 5 transitions to TerminalFailure (`Audit P1-3`)
  let _ = ctrl.record_edit(9, 9, b"flaky-chunk", 710L)
  assert_eq(ctrl.active_non_conflicted_pending_count(), 1)
  for attempt = 1; attempt <= MAX_RETRY_ATTEMPTS; attempt = attempt + 1 {
    let act = ctrl.on_write_outcome(
      1UL,
      9,
      9,
      1UL,
      Failed(IoFailure("disk-err-" + attempt.to_string())),
      710L + attempt.to_int64() * 5000L,
    )
    if attempt < MAX_RETRY_ATTEMPTS {
      match act {
        ScheduleBackoffRetry(retry_count~, ..) => assert_eq(retry_count, attempt)
        other => fail("expected ScheduleBackoffRetry, got " + @debug.to_string(other))
      }
      assert_eq(ctrl.active_non_conflicted_pending_count(), 1)
    } else {
      assert_eq(act, TerminalFailure(IoFailure("disk-err-5")))
      assert_eq(ctrl.active_non_conflicted_pending_count(), 0)
      assert_true(ctrl.has_terminal_failures())
      assert_eq(ctrl.terminal_failure_count(), 1)
      assert_true(ctrl.unsaved_indicator_visible())
      assert_eq(ctrl.ready_edits(999999L).length(), 0)
    }
  }

  // World switch fences stale-epoch callbacks (`SWB3-043`)
  let ep2 = ctrl.switch_world("world-b")
  assert_eq(ep2, 2UL)
  assert_false(ctrl.on_store_opened(1UL, Ok(OpfsAuthority)))
  assert_eq(
    ctrl.on_write_outcome(1UL, 1, 2, 5UL, Durable(revision=5UL, unchanged=false), 800L),
    IgnoredStaleEpoch,
  )

  // Queued pre-open edits fail permanently on open_world Err so active_non_conflicted_pending_count drops to 0 (`Audit P2-4`)
  let _ = ctrl.record_edit(3, 3, b"queued-before-open-err", 810L)
  assert_eq(ctrl.active_non_conflicted_pending_count(), 1)
  assert_true(
    ctrl.on_store_opened(
      ep2,
      Err(AuthorityMetadataUnavailable("open failed")),
    ),
  )
  assert_eq(ctrl.active_non_conflicted_pending_count(), 0)
  assert_true(ctrl.has_terminal_failures())
  assert_eq(ctrl.terminal_failure_count(), 1)
  assert_true(ctrl.unsaved_indicator_visible())
  assert_eq(ctrl.ready_edits(900L).length(), 0)
}

///|
test "SWB3-044 SWB3-045 immutable authority probe and unavailable reopen refusal" {
  let cluster = MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  cluster.set_idb_available(true)
  let h1 = cluster.open_handle("tab-1")
  let auth : Ref[Result[StorageAuthority, OpfsError]?] = { val: None }
  let _ = h1.open_world("idb-world", fn(r) { auth.val = Some(r) })
  assert_eq(auth.val, Some(Ok(IndexedDbAuthority)))
  assert_eq(cluster.recorded_authority("idb-world"), Some(IndexedDbAuthority))

  // Reopen when recorded IDB authority is unavailable -> refuse writable access (`SWB3-045`)
  cluster.set_idb_available(false)
  let h2 = cluster.open_handle("tab-2")
  let reopen : Ref[Result[StorageAuthority, OpfsError]?] = { val: None }
  let _ = h2.open_world("idb-world", fn(r) { reopen.val = Some(r) })
  match reopen.val {
    Some(Err(AuthorityUnavailable(_))) => ()
    other => fail("expected AuthorityUnavailable on reopen, got " + @debug.to_string(other))
  }
  let ctrl = ChunkEditController::new("idb-world")
  let _ = ctrl.on_store_opened(1UL, reopen.val.unwrap())
  assert_true(ctrl.is_writable_refused())
  assert_true(ctrl.unsaved_indicator_visible())
  match ctrl.record_edit(0, 0, b"nope", 0L) {
    Err(AuthorityUnavailable(_)) => ()
    other => fail("expected writable refusal, got " + @debug.to_string(other))
  }
}

///|
test "BrowserOpfsPort defaults headless NotBootstrapped and enforces lifecycle across all targets" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(e) => fail("arena init failed: " + @debug.to_string(e))
  }
  let port = BrowserOpfsPort::new_headless(arena)
  assert_false(port.is_live())
  assert_eq(port.waiter_deadline_ms(), DEFAULT_WAITER_DEADLINE_MS)
  assert_eq(port.pre_commit_deadline_ms(), DEFAULT_PRE_COMMIT_DEADLINE_MS)

  // Before bootstrap, open_world fails cleanly with NotBootstrapped
  let r0 : Ref[Result[StorageAuthority, OpfsError]?] = { val: None }
  let _ = port.open_world("headless-w", fn(r) { r0.val = Some(r) })
  match r0.val {
    Some(Err(UnsupportedTarget("NotBootstrapped"))) => ()
    other => fail("expected NotBootstrapped, got " + @debug.to_string(other))
  }

  port.bootstrap(7)
  assert_true(port.is_live())
  port.close()
  assert_false(port.is_live())
  arena.dispose()
}

///|
test "OPFS GA fixes: Web Locks probe required, whole-region bad-header quarantine-and-rewrite, v3_next_revision ceiling, edit_seq superseding, and app_namespace" {
  // 1. Injected app_namespace (no hardcoded game name in libs/jenevelle/opfs)
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(e) => fail("arena init: " + @debug.to_string(e))
  }
  let p_default = BrowserOpfsPort::new_headless(arena)
  assert_eq(p_default.app_namespace(), DEFAULT_APP_NAMESPACE)
  let p_custom = BrowserOpfsPort::new_headless(arena, app_namespace="custom-app-v3")
  assert_eq(p_custom.app_namespace(), "custom-app-v3")
  arena.dispose()

  // 2. Web Locks unavailable -> OPFS authority rejected (falls back to IDB, never admits single-tab OPFS)
  let c1 = MockOpfsCluster::new()
  c1.set_opfs_available(true)
  c1.set_web_locks_available(false)
  c1.set_idb_available(true)
  let h1 = c1.open_handle("tab-no-locks")
  let auth1 : Ref[Result[StorageAuthority, OpfsError]?] = { val: None }
  let _ = h1.open_world("w-nolocks", fn(r) { auth1.val = Some(r) })
  assert_eq(auth1.val, Some(Ok(IndexedDbAuthority)))
  assert_eq(c1.probe_count(), 0)

  // 3. Whole-region bad-header quarantine-and-rewrite
  let c2 = MockOpfsCluster::new()
  let h2 = c2.open_handle("tab-corrupt")
  c2.put_raw_region_bytes("w-corrupt", 0, 0, b"GARBAGE_BAD_HEADER")
  let wr : Ref[ChunkWriteOutcome?] = { val: None }
  let _ = h2.write_chunk("w-corrupt", 1, 2, 1UL, b"clean-rewrite", fn(o) {
    wr.val = Some(o)
  })
  assert_eq(wr.val, Some(Durable(revision=1UL, unchanged=false)))
  let wq = c2.whole_region_quarantined("w-corrupt")
  assert_eq(wq.length(), 1)
  assert_true(bytes_equal(wq[0].raw_bytes, b"GARBAGE_BAD_HEADER"))
  let rd : Ref[Result[ChunkReadOutcome, OpfsError]?] = { val: None }
  let _ = h2.read_chunk("w-corrupt", 1, 2, fn(r) { rd.val = Some(r) })
  match rd.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 1UL)
      assert_true(bytes_equal(rec.payload, b"clean-rewrite"))
    }
    other => fail("expected clean rewritten chunk, got " + @debug.to_string(other))
  }

  // 4. @proofs.v3_next_revision ceiling guard
  assert_eq(next_chunk_revision(5UL, ceiling=10), Ok(6UL))
  assert_eq(next_chunk_revision(10UL, ceiling=10), Err(RevisionExhausted(10UL)))

  // 5. edit_seq superseding + Unsaved outcome + when_persists_idle
  let ctrl = ChunkEditController::new("w-seq")
  let _ = ctrl.on_store_opened(1UL, Ok(OpfsAuthority))
  let ea = match ctrl.record_edit(0, 0, b"edit-A", 10L) {
    Ok(e) => e
    Err(err) => fail(@debug.to_string(err))
  }
  let eb = match ctrl.record_edit(0, 0, b"edit-B", 20L) {
    Ok(e) => e
    Err(err) => fail(@debug.to_string(err))
  }
  assert_true(eb.edit_seq > ea.edit_seq)
  // Stale edit A finishes/fails AFTER edit B superseded it -> SupersededByNewerEdit, dirty pin stays held!
  let sup = ctrl.on_write_outcome(
    1UL,
    0,
    0,
    ea.target_revision,
    Failed(IoFailure("stale-A-fail")),
    25L,
    attempted_seq=ea.edit_seq,
  )
  assert_eq(sup, SupersededByNewerEdit(latest_seq=eb.edit_seq))
  assert_true(ctrl.is_chunk_pinned_dirty(0, 0))
  // when_persists_idle fires when in_flight drops to 0
  let idle_fired : Ref[Bool] = { val: false }
  ctrl.begin_persist_inflight()
  ctrl.when_persists_idle(fn() { idle_fired.val = true })
  assert_false(idle_fired.val)
  ctrl.end_persist_inflight()
  assert_true(idle_fired.val)
  // Unsaved outcome keeps unsaved_indicator_visible ON for UnsavedAuthority
  let uctrl = ChunkEditController::new("w-unsaved")
  let _ = uctrl.on_store_opened(1UL, Ok(UnsavedAuthority))
  let ue = match uctrl.record_edit(0, 0, b"mem", 0L) {
    Ok(e) => e
    Err(err) => fail(@debug.to_string(err))
  }
  let ua = uctrl.on_write_outcome(
    1UL,
    0,
    0,
    ue.target_revision,
    Unsaved(revision=1UL, unchanged=false),
    5L,
    attempted_seq=ue.edit_seq,
  )
  assert_eq(ua, AcknowledgedUnsaved(1UL))
  assert_true(uctrl.unsaved_indicator_visible())
}
