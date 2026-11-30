///|
/// Comprehensive Milestone 1 tests for normalized event payloads and fault-injectable
/// browser ports (`SWB-003`, `SWB-012`, `SWB-013`, `SWB-014`, `SWB-019`, `SWB-020`).

///|
test "SWB-003 normalized event payload decoder produces plain immutable MoonBit structs" {
  let key_json = "{\"type\":\"keydown\",\"key\":\"Enter\",\"code\":\"Enter\",\"ctrl\":true,\"alt\":false,\"shift\":true,\"meta\":false,\"repeat\":false,\"composing\":false}"
  assert_eq(
    decode_normalized_event("keydown", key_json),
    Key({
      key: "Enter",
      code: "Enter",
      ctrl: true,
      alt: false,
      shift: true,
      meta: false,
      repeat: false,
      composing: false,
    }),
  )

  let ptr_json = "{\"type\":\"pointerdown\",\"clientX\":120.5,\"clientY\":84.25,\"button\":0,\"buttons\":1,\"pointerId\":7}"
  assert_eq(
    decode_normalized_event("pointerdown", ptr_json),
    Pointer({
      client_x: 120.5,
      client_y: 84.25,
      button: 0,
      buttons: 1,
      pointer_id: 7,
    }),
  )

  let inp_json = "{\"type\":\"input\",\"value\":\"selune\",\"selectionStart\":6,\"selectionEnd\":6,\"composing\":true}"
  assert_eq(
    decode_normalized_event("input", inp_json),
    Input({
      value: "selune",
      selection_start: 6,
      selection_end: 6,
      composing: true,
    }),
  )

  let custom_json = "{\"type\":\"selune:ready\",\"detail\":\"{\\\"ok\\\":true}\"}"
  assert_eq(
    decode_normalized_event("selune:ready", custom_json),
    Custom({ event_type: "selune:ready", detail: "{\"ok\":true}" }),
  )
}

///|
test "SWB-020 single tagged storage read distinguishes empty string, absent, denied, and unsupported" {
  assert_eq(decode_tagged_storage_read("F:"), Found(""))
  assert_eq(decode_tagged_storage_read("F:hello"), Found("hello"))
  assert_eq(decode_tagged_storage_read("F:F:nested"), Found("F:nested"))
  assert_eq(decode_tagged_storage_read("A"), Absent)
  assert_eq(decode_tagged_storage_read("D"), Denied)
  assert_eq(decode_tagged_storage_read("U"), Unsupported)

  let store = MockStorage::new(ns="app")
  store.put_raw("empty", "")
  assert_eq(StoragePort::read_raw(store, "empty"), Found(""))
  assert_eq(StoragePort::read_raw(store, "missing"), Absent)
  store.set_raw_read_fault(SecurityDenied)
  assert_eq(StoragePort::read_raw(store, "empty"), Denied)
  // Fault is one-shot; subsequent read succeeds
  assert_eq(StoragePort::read_raw(store, "empty"), Found(""))
}

///|
test "SWB-020 FNV-1a checksum envelope verifies intact payloads and falls back to backup on corruption" {
  // Empty string and unicode round-trip cleanly
  let env_empty = envelope_encode("")
  assert_eq(env_empty.has_prefix("v1:"), true)
  assert_eq(envelope_decode(env_empty), Some(""))
  let env_uni = envelope_encode("{\"name\":\"Selûne 🌍\"}")
  assert_eq(envelope_decode(env_uni), Some("{\"name\":\"Selûne 🌍\"}"))
  // Tampered payload fails checksum
  assert_eq(envelope_decode(env_uni + "!"), None)
  assert_eq(envelope_decode("v1:deadbeef:tampered"), None)
  assert_eq(envelope_decode("garbage"), None)

  // Real in-place byte corruption of active slot falls back to intact rev 1 backup
  let store = MockStorage::new(ns="app")
  match StoragePort::write_record(store, "save", 0, "payload-rev-1") {
    Committed(rev=1, key~) =>
      assert_eq(key.has_prefix("jv2/w/3/app/4/save/1/"), true)
    _ => fail("expected rev 1 commit")
  }
  match StoragePort::write_record(store, "save", 1, "payload-rev-2") {
    Committed(rev=2, key~) =>
      assert_eq(key.has_prefix("jv2/w/3/app/4/save/2/"), true)
    _ => fail("expected rev 2 commit")
  }
  assert_eq(StoragePort::read_record(store, "save"), Found("payload-rev-2"))
  assert_eq(store.corrupt_active_bytes("save"), true)
  assert_eq(
    StoragePort::read_record(store, "save"),
    Corrupt(fallback=Some("payload-rev-1")),
  )
}

///|
test "SWB-012 SWB-019 deterministic two-writer interleaving, loser isolation, mid-stage crash, exhaustion, and fail-closed lock" {
  let store = MockStorage::new(ns="worlds")
  // Initial commit rev 1
  match StoragePort::write_record(store, "slot1", 0, "payload_1") {
    Committed(rev=1, ..) => ()
    _ => fail("expected initial rev 1 commit")
  }
  assert_eq(StoragePort::current_rev(store, "slot1"), Ok(1))

  // Two independent writer instances sharing one backing store (modeling 2 browser tabs)
  let writer_a = store.fork_writer(writer_id="tab-A")
  let writer_b = store.fork_writer(writer_id="tab-B")
  assert_eq(writer_a.writer_id() != writer_b.writer_id(), true)
  let staged_a = match writer_a.begin_write("slot1", 1, "payload_A") {
    Ok(s) => s
    Err(_) => fail("writer A begin_write failed")
  }
  let staged_b = match writer_b.begin_write("slot1", 1, "payload_B") {
    Ok(s) => s
    Err(_) => fail("writer B begin_write failed")
  }
  // Both start at nonce 1 yet produce strictly distinct staging keys via writer_id!
  assert_eq(staged_a.nonce, 1)
  assert_eq(staged_b.nonce, 1)
  assert_eq(staged_a.staged_key != staged_b.staged_key, true)
  assert_eq(staged_a.staged_key.has_prefix("jv2/w/6/worlds/5/slot1/2/"), true)
  assert_eq(staged_a.staged_key.contains("tab-A-"), true)
  assert_eq(staged_b.staged_key.has_prefix("jv2/w/6/worlds/5/slot1/2/"), true)
  assert_eq(staged_b.staged_key.contains("tab-B-"), true)
  // Before either writer commits, readers still see complete rev 1
  assert_eq(StoragePort::read_record(store, "slot1"), Found("payload_1"))

  // Writer A wins CAS -> rev 2
  assert_eq(
    writer_a.commit_staged(staged_a),
    Committed(rev=2, key=staged_a.staged_key),
  )
  assert_eq(StoragePort::current_rev(store, "slot1"), Ok(2))
  assert_eq(StoragePort::read_record(writer_b, "slot1"), Found("payload_A"))

  // Writer B loses CAS -> Conflict(2), deletes ONLY B's staging key, leaves A's key intact
  assert_eq(writer_b.commit_staged(staged_b), Conflict(current_rev=2))
  assert_eq(store.get_raw(staged_b.staged_key), None)
  assert_eq(store.get_raw(staged_a.staged_key) is Some(_), true)
  assert_eq(StoragePort::read_record(store, "slot1"), Found("payload_A"))

  // Mid-stage writer crash: stage a write and drop it without committing -> rev 2 remains intact
  let _crashed = match writer_b.begin_write("slot1", 2, "crashed_payload") {
    Ok(s) => s
    Err(_) => fail("crash staging failed")
  }
  assert_eq(StoragePort::current_rev(store, "slot1"), Ok(2))
  assert_eq(StoragePort::read_record(store, "slot1"), Found("payload_A"))

  // Reader overlapping concurrent reclamation retries cleanly and sees complete committed payload!
  store.set_on_read_hook(
    Some(fn() {
      // While reader is mid-read of rev 2, tab-B commits rev 3 and rev 4 (reclaiming rev 2!)
      ignore(StoragePort::write_record(writer_b, "slot1", 2, "payload_3"))
      ignore(StoragePort::write_record(writer_b, "slot1", 3, "payload_4"))
    }),
  )
  assert_eq(StoragePort::read_record(store, "slot1"), Found("payload_4"))
  assert_eq(StoragePort::current_rev(store, "slot1"), Ok(4))

  // Unavailable cross-tab lock fails closed BEFORE staging or mutating any key
  let keys_before = store.raw_key_count()
  store.set_lock_supported(false)
  assert_eq(StoragePort::can_write_concurrent(store), false)
  assert_eq(
    StoragePort::write_record(store, "slot1", 4, "must_not_stage"),
    Unsupported,
  )
  assert_eq(store.raw_key_count(), keys_before)
  store.set_lock_supported(true)

  // Revision exhaustion at active_rev == 1_000_000 fails closed via @proofs.storage_cas_commit
  store.set_rev_for_test("slot1", 1000000)
  assert_eq(
    StoragePort::write_record(store, "slot1", 1000000, "overflow"),
    RevisionExhausted,
  )
  assert_eq(StoragePort::current_rev(store, "slot1"), Ok(1000000))

  // BrowserStorage outside browser fails closed on async write before mutating anything
  let browser_store = BrowserStorage::new(ns="test")
  let browser_store_2 = BrowserStorage::new(ns="test")
  assert_eq(browser_store.writer_id() != browser_store_2.writer_id(), true)
  assert_eq(StoragePort::read_raw(browser_store, "k"), Unsupported)
  assert_eq(StoragePort::can_write_concurrent(browser_store), false)
  let mut async_outcome : StorageWriteOutcome? = None
  let _ = StoragePort::write_record_async(browser_store, "s", 0, "p", fn(o) {
    async_outcome = Some(o)
  })
  assert_eq(async_outcome, Some(Unsupported))
}

///|
fn[S : StoragePort] trait_generic_async_roundtrip(
  port : S,
  slot : String,
  expected_rev : Int,
  payload : String,
) -> (StorageWriteOutcome?, StorageReadResult?) {
  let mut w_out : StorageWriteOutcome? = None
  let mut r_out : StorageReadResult? = None
  let _ = StoragePort::write_record_async(port, slot, expected_rev, payload, fn(
    o,
  ) {
    w_out = Some(o)
  })
  let _ = StoragePort::read_record_consistent(port, slot, fn(r) {
    r_out = Some(r)
  })
  (w_out, r_out)
}

///|
test "SWB-012 SWB-019 SWB-020 corrupt index fails closed without overwriting data slots and trait async write works generically" {
  let tab1 = MockStorage::new(ns="safe", writer_id="tab-1")
  let tab2 = tab1.fork_writer(writer_id="tab-2")

  // Trait-generic write_record_async & read_record_consistent work identically through StoragePort
  let (w1, r1) = trait_generic_async_roundtrip(tab1, "rec", 0, "first-commit")
  let key1 = match w1 {
    Some(Committed(rev=1, key~)) => key
    _ => fail("expected rev 1 commit via trait write_record_async")
  }
  assert_eq(r1, Some(Found("first-commit")))
  let (w2, r2) = trait_generic_async_roundtrip(tab2, "rec", 1, "second-commit")
  let key2 = match w2 {
    Some(Committed(rev=2, key~)) => key
    _ => fail("expected rev 2 commit from tab2")
  }
  assert_eq(r2, Some(Found("second-commit")))
  assert_eq(key1 != key2, true)

  // Corrupt the persisted slot index directly
  tab1.corrupt_index_bytes("rec")
  let keys_before_write = tab1.raw_key_count()
  let idx_key = slot_index_key("safe", "rec")
  let raw_idx_before = tab1.get_raw(idx_key)
  let slot1_before = tab1.get_raw(key1)
  let slot2_before = tab1.get_raw(key2)

  // current_rev MUST return Err(CorruptIndex), NEVER Ok(0)!
  assert_eq(StoragePort::current_rev(tab1, "rec"), Err(CorruptIndex))
  assert_eq(StoragePort::current_rev(tab2, "rec"), Err(CorruptIndex))
  assert_eq(StoragePort::read_record(tab1, "rec"), Corrupt(fallback=None))

  // Writing with expected_rev=0 (or expected_rev=2) MUST fail closed with CorruptIndex
  // BEFORE staging, leaving the corrupt index and BOTH data slots completely untouched!
  assert_eq(
    StoragePort::write_record(tab2, "rec", 0, "must-not-overwrite"),
    CorruptIndex,
  )
  assert_eq(
    StoragePort::write_record(tab1, "rec", 2, "must-not-overwrite-2"),
    CorruptIndex,
  )
  let mut async_corrupt : StorageWriteOutcome? = None
  let _ = StoragePort::write_record_async(
    tab2,
    "rec",
    0,
    "async-must-not-overwrite",
    fn(o) { async_corrupt = Some(o) },
  )
  assert_eq(async_corrupt, Some(CorruptIndex))
  assert_eq(tab1.raw_key_count(), keys_before_write)
  assert_eq(tab1.get_raw(idx_key), raw_idx_before)
  assert_eq(tab1.get_raw(key1), slot1_before)
  assert_eq(tab1.get_raw(key2), slot2_before)
}

///|
test "SWB-013 deterministic MockClock, MockRaf, MockMediaQuery, and MockFilePort across all targets" {
  // 1. MockClock: exact timestamps, same-time (fire_at, id) FIFO order, cancellation, nested schedule
  let clock = MockClock::new(start_ms=100.0)
  let log : Array[String] = []
  let _ = ClockPort::set_timeout(clock, 20, fn() {
    log.push("t20-a@" + ClockPort::now_ms(clock).to_int().to_string())
  })
  let t_cancel = ClockPort::set_timeout(clock, 20, fn() {
    log.push("cancelled")
  })
  let _ = ClockPort::set_timeout(clock, 20, fn() {
    log.push("t20-b@" + ClockPort::now_ms(clock).to_int().to_string())
    let _ = ClockPort::set_timeout(clock, 10, fn() {
      log.push("nested@" + ClockPort::now_ms(clock).to_int().to_string())
    })
  })
  let _ = ClockPort::set_timeout(clock, 5, fn() {
    log.push("t5@" + ClockPort::now_ms(clock).to_int().to_string())
  })
  ClockPort::clear_timeout(clock, t_cancel)
  assert_eq(clock.pending_count(), 3)
  let fired = clock.advance_by(35.0)
  assert_eq(fired, 4)
  assert_eq(ClockPort::now_ms(clock), 135.0)
  assert_eq(log, ["t5@105", "t20-a@120", "t20-b@120", "nested@130"])

  // 2. MockRaf: 3 x 16ms frames, same-frame FIFO ordering, cancellation, next-frame deferral
  let raf = MockRaf::new(start_ms=0.0)
  let frames : Array[String] = []
  let _ = RafPort::request_frame(raf, fn(ts) {
    frames.push("f1-a:" + ts.to_int().to_string())
    let _ = RafPort::request_frame(raf, fn(ts2) {
      frames.push("f2-next:" + ts2.to_int().to_string())
      let _ = RafPort::request_frame(raf, fn(ts3) {
        frames.push("f3-next:" + ts3.to_int().to_string())
      })
    })
  })
  let cancel_id = RafPort::request_frame(raf, fn(ts) {
    frames.push("cancelled:" + ts.to_int().to_string())
  })
  let _ = RafPort::request_frame(raf, fn(ts) {
    frames.push("f1-b:" + ts.to_int().to_string())
  })
  RafPort::cancel_frame(raf, cancel_id)
  let total_raf = raf.step_frames(3, 16.0)
  assert_eq(total_raf, 4)
  assert_eq(raf.now_ms(), 48.0)
  assert_eq(frames, ["f1-a:16", "f1-b:16", "f2-next:32", "f3-next:48"])

  // 3. MockMediaQuery: state query, change notifications, no-op on same value, unsubscribe
  let mq = MockMediaQuery::new()
  let q = "(prefers-reduced-motion: reduce)"
  assert_eq(MediaQueryPort::matches(mq, q), false)
  let transitions : Array[Bool] = []
  let sid = MediaQueryPort::subscribe(mq, q, fn(m) { transitions.push(m) })
  mq.set_match(q, true)
  mq.set_match(q, true) // no change -> no duplicate notification
  mq.set_match(q, false)
  MediaQueryPort::unsubscribe(mq, sid)
  mq.set_match(q, true)
  assert_eq(transitions, [true, false])
  assert_eq(MediaQueryPort::matches(mq, q), true)

  // 4. MockFilePort: valid read, missing, denied, async callback, deterministic JSON export + fault
  let files = MockFilePort::new()
  files.put_file("world.json", "{\"seed\":42}")
  files.deny_file("secret.json")
  assert_eq(FilePort::read_text(files, "world.json"), Ok("{\"seed\":42}"))
  assert_eq(
    FilePort::read_text(files, "missing.json"),
    Err(NotFound("missing.json")),
  )
  assert_eq(
    FilePort::read_text(files, "secret.json"),
    Err(PermissionDenied("secret.json")),
  )
  let mut async_read : Result[String, FileError]? = None
  let _ = FilePort::read_text_async(files, "world.json", fn(r) {
    async_read = Some(r)
  })
  assert_eq(async_read, Some(Ok("{\"seed\":42}")))
  assert_eq(
    FilePort::export_json(files, "out.json", "{\"ok\":true}"),
    Ok(()),
  )
  assert_eq(files.exported_files(), [("out.json", "{\"ok\":true}")])
  files.set_export_error(Some(PermissionDenied("out2.json")))
  assert_eq(
    FilePort::export_json(files, "out2.json", "{}"),
    Err(PermissionDenied("out2.json")),
  )
}

///|
test "SWB-014 AudioPort delivers directional captions to subscribers while muted or when unlock rejects" {
  let audio = MockAudioPort::new(muted=true)
  let seen : Array[AudioCueEvent] = []
  let sub_id = audio.subscribe(fn(ev) { seen.push(ev) })

  // Emit directional warning cue while muted and before gesture unlock
  let c1 = audio.emit("warn-1", "Enemy approaching left", Left, 0.9)
  assert_eq(c1.played, false)
  assert_eq(c1.direction, Left)
  assert_eq(audio.playback_count(), 0)
  assert_eq(seen.length(), 1)
  assert_eq(seen[0], c1)

  // Rejected AudioContext.resume() reports UnlockRejected cleanly without disrupting captions
  audio.set_unlock_should_fail(true, reason="NotAllowedError")
  assert_eq(audio.unlock_gesture(), Err(UnlockRejected("NotAllowedError")))
  assert_eq(audio.unlock_failed(), true)
  assert_eq(audio.is_unlocked(), false)

  let c2 = audio.emit("step-2", "Door ahead", Ahead, 0.7)
  assert_eq(c2.played, false)
  assert_eq(c2.direction, Ahead)
  assert_eq(audio.playback_count(), 0)
  assert_eq(seen.length(), 2)
  assert_eq(seen[1], c2)

  // Succeed unlock + unmute -> now audio plays AND captions continue
  audio.set_unlock_should_fail(false)
  assert_eq(audio.unlock_gesture(), Ok(()))
  assert_eq(audio.unlock_failed(), false)
  audio.set_muted(false)
  let c3 = audio.emit("alert-3", "Alert behind", Behind, 0.6)
  assert_eq(c3.played, true)
  assert_eq(audio.playback_count(), 1)
  assert_eq(seen.length(), 3)

  // Unsubscribe stops further delivery to that subscriber
  audio.unsubscribe(sub_id)
  let _ = audio.emit("alert-4", "Chime right", Right, 0.5)
  assert_eq(seen.length(), 3)
  assert_eq(audio.captions().length(), 4)

  // BrowserAudioPort outside browser still delivers captions and reports UnsupportedTarget on unlock
  let baudio = BrowserAudioPort::new(muted=true)
  let bseen : Array[AudioCueEvent] = []
  let _ = AudioPort::subscribe(baudio, fn(ev) { bseen.push(ev) })
  let bc1 = AudioPort::emit(baudio, "b1", "Muted cue", Left, 0.8)
  assert_eq(bc1.played, false)
  assert_eq(bseen, [bc1])
  assert_eq(
    AudioPort::unlock_gesture(baudio),
    Err(UnsupportedTarget("audio_unlock_async")),
  )
  assert_eq(baudio.unlock_failed(), true)
}

///|
test "A03 storage contention never returns unvalidated payload or false Corrupt and returns atomic (rev, payload)" {
  let writer = MockStorage::new(ns="contend")
  let reader = writer.fork_writer()
  assert_eq(
    StoragePort::write_record(writer, "s", 0, "v1") is Committed(rev=1, ..),
    true,
  )
  assert_eq(
    StoragePort::write_record(writer, "s", 1, "v2") is Committed(rev=2, ..),
    true,
  )
  // Atomic versioned read returns (rev, payload) together
  assert_eq(
    StoragePort::read_versioned(reader, "s"),
    VersionedFound(rev=2, payload="v2"),
  )
  let mut v_cons : StorageVersionedResult? = None
  let _ = StoragePort::read_versioned_consistent(reader, "s", fn(r) {
    v_cons = Some(r)
  })
  assert_eq(v_cons, Some(VersionedFound(rev=2, payload="v2")))

  // 4 consecutive mid-read concurrent index changes (including active-key reclamation!)
  // MUST return Contended / VersionedContended, NEVER false Corrupt or unvalidated data!
  let rev_counter = Ref(2)
  fn arm_reclaiming_hook(r : MockStorage, w : MockStorage, rc : Ref[Int]) -> Unit {
    r.set_on_read_hook(
      Some(fn() {
        // Two writes advance active + reclaim the key the reader was about to read!
        let r1 = rc.val
        ignore(StoragePort::write_record(w, "s", r1, "v" + (r1 + 1).to_string()))
        ignore(
          StoragePort::write_record(w, "s", r1 + 1, "v" + (r1 + 2).to_string()),
        )
        rc.val = r1 + 2
        if rc.val < 12 {
          arm_reclaiming_hook(r, w, rc)
        }
      }),
    )
  }
  arm_reclaiming_hook(reader, writer, rev_counter)
  assert_eq(StoragePort::read_versioned(reader, "s"), VersionedContended)
  // Also via read_record
  rev_counter.val = match StoragePort::current_rev(writer, "s") {
    Ok(r) => r
    Err(_) => fail("rev")
  }
  let limit = rev_counter.val + 10
  fn arm_reclaiming_hook2(
    r : MockStorage,
    w : MockStorage,
    rc : Ref[Int],
    lim : Int,
  ) -> Unit {
    r.set_on_read_hook(
      Some(fn() {
        let r1 = rc.val
        ignore(StoragePort::write_record(w, "s", r1, "p" + (r1 + 1).to_string()))
        ignore(
          StoragePort::write_record(w, "s", r1 + 1, "p" + (r1 + 2).to_string()),
        )
        rc.val = r1 + 2
        if rc.val < lim {
          arm_reclaiming_hook2(r, w, rc, lim)
        }
      }),
    )
  }
  arm_reclaiming_hook2(reader, writer, rev_counter, limit)
  assert_eq(StoragePort::read_record(reader, "s"), Contended)

  // Lock contention during consistent read returns Contended / VersionedContended (never unlocked fallback!)
  reader.set_fault(LockUnavailable)
  let mut lock_v : StorageVersionedResult? = None
  let _ = StoragePort::read_versioned_consistent(reader, "s", fn(r) {
    lock_v = Some(r)
  })
  assert_eq(lock_v, Some(VersionedContended))

  reader.set_fault(LockUnavailable)
  let mut lock_r : StorageReadResult? = None
  let _ = StoragePort::read_record_consistent(reader, "s", fn(r) {
    lock_r = Some(r)
  })
  assert_eq(lock_r, Some(Contended))

  // Headless BrowserStorage consistent read fails closed with Unsupported
  let bs = BrowserStorage::new(ns="contend")
  let mut bs_v : StorageVersionedResult? = None
  let _ = bs.read_versioned_consistent("s", fn(r) { bs_v = Some(r) })
  assert_eq(bs_v, Some(VersionedUnsupported))
}

///|
test "F-13 custom writer_id labels always include per-instance unique component to prevent staging collisions" {
  let b1 = BrowserStorage::new(ns="app", writer_id="shared-label")
  let b2 = BrowserStorage::new(ns="app", writer_id="shared-label")
  assert_eq(b1.writer_id().has_prefix("shared-label-"), true)
  assert_eq(b2.writer_id().has_prefix("shared-label-"), true)
  assert_eq(b1.writer_id() != b2.writer_id(), true)

  let m1 = MockStorage::new(ns="app", writer_id="dup")
  let m2 = m1.fork_writer(writer_id="dup")
  assert_eq(m1.writer_id() != m2.writer_id(), true)
  let st1 = match m1.begin_write("slot", 0, "from-m1") {
    Ok(s) => s
    Err(_) => fail("m1 begin_write")
  }
  let st2 = match m2.begin_write("slot", 0, "from-m2") {
    Ok(s) => s
    Err(_) => fail("m2 begin_write")
  }
  assert_eq(st1.nonce, 1)
  assert_eq(st2.nonce, 1)
  assert_eq(st1.staged_key != st2.staged_key, true)
}

///|
test "Med #7 unambiguous length-prefixed storage keys prevent (ns, slot) collisions and migrate legacy v1 records" {
  // ("a:b", "c") vs ("a", "b:c") MUST have completely distinct index, lock, and staging keys!
  assert_eq(slot_index_key("a:b", "c") != slot_index_key("a", "b:c"), true)
  assert_eq(slot_lock_name("a:b", "c") != slot_lock_name("a", "b:c"), true)

  let s_ab = MockStorage::new(ns="a:b")
  let s_a = s_ab.fork_writer(ns=Some("a"))
  let k_ab = match StoragePort::write_record(s_ab, "c", 0, "val-from-ab-c") {
    Committed(rev=1, key~) => key
    _ => fail("write a:b / c failed")
  }
  let k_a = match StoragePort::write_record(s_a, "b:c", 0, "val-from-a-bc") {
    Committed(rev=1, key~) => key
    _ => fail("write a / b:c failed")
  }
  assert_eq(k_ab != k_a, true)
  assert_eq(StoragePort::read_record(s_ab, "c"), Found("val-from-ab-c"))
  assert_eq(StoragePort::read_record(s_a, "b:c"), Found("val-from-a-bc"))
  assert_eq(StoragePort::current_rev(s_ab, "c"), Ok(1))
  assert_eq(StoragePort::current_rev(s_a, "b:c"), Ok(1))

  // Legacy v1 index migration: record written under old "legacyapp:prefs:idx" is read
  // transparently and migrated cleanly to v2 index key on the next write!
  let mig = MockStorage::new(ns="legacyapp")
  let leg_data_key = "legacyapp:prefs:w:1:oldtab:1"
  mig.put_raw(leg_data_key, envelope_encode("legacy-v1-data"))
  let leg_idx = encode_slot_index({
    active_rev: 1,
    active_buf: 1,
    active_key: leg_data_key,
    backup_key: "",
  })
  mig.put_raw("legacyapp:prefs:idx", leg_idx)
  assert_eq(StoragePort::current_rev(mig, "prefs"), Ok(1))
  assert_eq(
    StoragePort::read_versioned(mig, "prefs"),
    VersionedFound(rev=1, payload="legacy-v1-data"),
  )
  // Next write migrates index to v2 key and removes legacy index key while preserving backup!
  assert_eq(
    StoragePort::write_record(mig, "prefs", 1, "migrated-v2-data")
    is Committed(rev=2, ..),
    true,
  )
  assert_eq(mig.get_raw("legacyapp:prefs:idx"), None)
  assert_eq(mig.get_raw(slot_index_key("legacyapp", "prefs")) is Some(_), true)
  assert_eq(
    StoragePort::read_versioned(mig, "prefs"),
    VersionedFound(rev=2, payload="migrated-v2-data"),
  )
  // Backup still points to legacy v1 payload for checksum fallback!
  assert_eq(mig.corrupt_active_bytes("prefs"), true)
  assert_eq(
    StoragePort::read_record(mig, "prefs"),
    Corrupt(fallback=Some("legacy-v1-data")),
  )
}

///|
test "A03 Storage disjoint physical v2 keys, explicit ambiguous legacy migration conflict, and concurrent migration v2 recheck" {
  // 1. Physical v2 key format is 100% disjoint from every legacy `<ns>:<slot>:idx` key!
  assert_eq(slot_index_key("a", "b").has_suffix(":idx"), false)
  assert_eq(slot_index_key("a", "b:idx").has_suffix(":idx"), false)
  assert_eq(slot_index_key("a", "b") != "v2:1:a:1:b:idx", true)
  assert_eq(slot_index_key("a", "b") != slot_index_key("v2", "1:a:1:b"), true)
  assert_eq(slot_lock_name("a", "b") != slot_lock_name("v2", "1:a:1:b"), true)

  // Seeding legacy `"v2:1:a:1:b:idx"` NEVER collides with v2 logical slot `("a", "b")`!
  let dis = MockStorage::new(ns="a")
  dis.put_raw("v2:1:a:1:b:w:1:t:1", envelope_encode("other-legacy-data"))
  dis.put_raw(
    "v2:1:a:1:b:idx",
    encode_slot_index({
      active_rev: 1,
      active_buf: 1,
      active_key: "v2:1:a:1:b:w:1:t:1",
      backup_key: "",
    }),
  )
  assert_eq(StoragePort::read_versioned(dis, "b"), VersionedAbsent)
  assert_eq(StoragePort::current_rev(dis, "b"), Ok(0))
  assert_eq(
    StoragePort::write_record(dis, "b", 0, "fresh-a-b") is Committed(rev=1, ..),
    true,
  )
  // Legacy `"v2:1:a:1:b:idx"` remained completely untouched!
  assert_eq(dis.get_raw("v2:1:a:1:b:idx") is Some(_), true)
  assert_eq(
    StoragePort::read_versioned(dis, "b"),
    VersionedFound(rev=1, payload="fresh-a-b"),
  )

  // 2. Ambiguous legacy tuple containing `:` returns explicit MigrationConflict instead of silently reading empty!
  let amb_ab = MockStorage::new(ns="a:b")
  let amb_a = amb_ab.fork_writer(ns=Some("a"))
  amb_ab.put_raw("a:b:c:w:1:old:1", envelope_encode("ambiguous-legacy"))
  amb_ab.put_raw(
    "a:b:c:idx",
    encode_slot_index({
      active_rev: 1,
      active_buf: 1,
      active_key: "a:b:c:w:1:old:1",
      backup_key: "",
    }),
  )
  assert_eq(StoragePort::read_versioned(amb_ab, "c"), VersionedMigrationConflict)
  assert_eq(StoragePort::read_record(amb_ab, "c"), MigrationConflict)
  assert_eq(StoragePort::current_rev(amb_ab, "c"), Err(MigrationConflict))
  assert_eq(
    StoragePort::write_record(amb_ab, "c", 0, "overwrite"),
    MigrationConflict,
  )
  assert_eq(StoragePort::read_versioned(amb_a, "b:c"), VersionedMigrationConflict)
  assert_eq(StoragePort::current_rev(amb_a, "b:c"), Err(MigrationConflict))
  assert_eq(
    StoragePort::write_record(amb_a, "b:c", 0, "overwrite"),
    MigrationConflict,
  )
  // Legacy key was never silently deleted or overwritten
  assert_eq(amb_ab.get_raw("a:b:c:idx") is Some(_), true)

  // 3. A03 concurrent migration during read: v2 misses -> writer migrates legacy to v2 & deletes legacy ->
  //    legacy probe misses -> reader MUST recheck v2 and return VersionedFound (NEVER false VersionedAbsent)!
  let reader = MockStorage::new(ns="migapp")
  let writer = reader.fork_writer(writer_id="migrator")
  let leg_data_key = "migapp:prefs:w:1:oldtab:1"
  reader.put_raw(leg_data_key, envelope_encode("v1-before-migration"))
  reader.put_raw(
    "migapp:prefs:idx",
    encode_slot_index({
      active_rev: 1,
      active_buf: 1,
      active_key: leg_data_key,
      backup_key: "",
    }),
  )
  reader.set_on_legacy_probe_hook(
    Some(fn() {
      ignore(StoragePort::write_record(writer, "prefs", 1, "v2-after-migration"))
    }),
  )
  assert_eq(
    StoragePort::read_versioned(reader, "prefs"),
    VersionedFound(rev=2, payload="v2-after-migration"),
  )

  // 4. A03 continuous churn across all 4 attempts returns VersionedContended (never false Absent)!
  let churn_r = MockStorage::new(ns="churnmig")
  let churn_w = churn_r.fork_writer(writer_id="churn-w")
  let c_leg_data = "churnmig:s:w:1:old:1"
  churn_r.put_raw(c_leg_data, envelope_encode("v1-init"))
  churn_r.put_raw(
    "churnmig:s:idx",
    encode_slot_index({
      active_rev: 1,
      active_buf: 1,
      active_key: c_leg_data,
      backup_key: "",
    }),
  )
  let rev_ref = Ref(2)
  fn arm_churn_read(r : MockStorage, w : MockStorage, rv : Ref[Int]) -> Unit {
    r.set_on_read_hook(
      Some(fn() {
        let cur = rv.val
        ignore(StoragePort::write_record(w, "s", cur, "v2-" + (cur + 1).to_string()))
        rv.val = cur + 1
        arm_churn_read(r, w, rv)
      }),
    )
  }
  churn_r.set_on_legacy_probe_hook(
    Some(fn() {
      ignore(StoragePort::write_record(churn_w, "s", 1, "v2-2"))
      arm_churn_read(churn_r, churn_w, rev_ref)
    }),
  )
  assert_eq(StoragePort::read_versioned(churn_r, "s"), VersionedContended)
}
