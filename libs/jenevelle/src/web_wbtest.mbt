///|
/// Cross-target tests for Jenevelle (`libs/jenevelle/src`), exercising all 9 strengthened
/// proved kernels through their scaffold callers plus `TestHost`, `MockStorage`, and `MockAudioPort`.

///|
test "SWB-005 keyed diff conserves prev and next counts" {
  let diff = match compute_keyed_diff(["a", "b", "c"], ["b", "c", "d", "e"]) {
    Ok(d) => d
    Err(_) => fail("expected valid keyed diff")
  }
  assert_eq(diff.kept, 2)
  assert_eq(diff.inserted, 2)
  assert_eq(diff.removed, 1)
}

///|
test "SWB-006 SWB-024 Latest command switch gate rejects unissued, stale, wrapped, and unmounted completions" {
  let gate = CommandSwitchGate::new()
  // Fresh unissued gate must reject generation 0
  assert_eq(gate.accept(0, 0), false)
  let g1 = gate.next_gen()
  assert_eq(g1, Some((0, 1)))
  let g2 = gate.next_gen()
  assert_eq(g2, Some((0, 2)))
  assert_eq(gate.accept(0, 1), false)
  assert_eq(gate.accept(0, 2), true)
  // Unmount discards even the previously active generation
  gate.unmount()
  assert_eq(gate.accept(0, 2), false)
  assert_eq(gate.next_gen(), None)
  // Direct kernel verification of epoch wrap and fail-closed exhaustion
  assert_eq(@proofs.command_gen_step(0, 1000000), (1, 1, 0))
  assert_eq(@proofs.command_gen_step(1000000, 1000000), (1000000, 1000000, 1))
}

///|
test "SWB-008 SWB-025 delegated capture dispatch rejects passive prevent_default and never stops propagation" {
  let opts_pd : EventOptions = { prevent_default: true, passive: false }
  let d1 = decide_event_dispatch(true, opts_pd)
  assert_eq(d1.prevent_default, true)
  assert_eq(d1.stop_propagation, false)
  let d2 = decide_event_dispatch(false, opts_pd)
  assert_eq(d2.prevent_default, false)
  assert_eq(d2.stop_propagation, false)
  // Passive handler must never preventDefault
  let opts_passive : EventOptions = { prevent_default: true, passive: true }
  let d3 = decide_event_dispatch(true, opts_passive)
  assert_eq(d3.prevent_default, false)
  assert_eq(d3.stop_propagation, false)
}

///|
test "SWB-009 controlled input suppresses DOM write during IME and preserves selection direction" {
  let r_ime = reconcile_controlled_input(true, "hello", 2, 10)
  assert_eq(r_ime.write_dom, false)
  assert_eq(r_ime.selection_start, 2)
  assert_eq(r_ime.selection_end, 5)
  assert_eq(r_ime.reversed, false)

  // Backward selection (9 -> 1) clamped to "hi" preserves anchor=2, focus=1, reversed=true
  let r_back = reconcile_controlled_input(false, "hi", 9, 1)
  assert_eq(r_back.write_dom, true)
  assert_eq(r_back.selection_start, 2)
  assert_eq(r_back.selection_end, 1)
  assert_eq(r_back.reversed, true)

  // Direct kernel handles offsets > 100,000 without silent 100k truncation
  assert_eq(@proofs.controlled_caret_clamp(0, 150000, 120000, 120000), (1, 120000, 120000, 0))
}

///|
test "SWB-010 SWB-011 modal LIFO stack supports non-top removal, overflow, and modal_hold shortcuts" {
  let modals = ModalStack::new()
  assert_eq(modals.shortcut_allowed(false), true)
  // Explicit modal_hold gates shortcuts even at depth 0
  modals.acquire_hold()
  assert_eq(modals.shortcut_allowed(false), false)
  assert_eq(modals.shortcut_allowed(true), true)
  modals.release_hold()
  assert_eq(modals.shortcut_allowed(false), true)

  assert_eq(modals.open("outer"), true)
  assert_eq(modals.open("middle"), true)
  assert_eq(modals.open("top"), true)
  assert_eq(modals.depth(), 3)
  assert_eq(modals.shortcut_allowed(false), false)
  // Non-top removal decrements depth without closing top
  assert_eq(modals.remove_non_top("middle"), true)
  assert_eq(modals.depth(), 2)
  let (c1, rf1) = modals.close_top()
  assert_eq(c1, Some("top"))
  assert_eq(rf1, true)
  let (c2, rf2) = modals.close_top()
  assert_eq(c2, Some("outer"))
  assert_eq(rf2, true)
  let (c3, rf3) = modals.close_top()
  assert_eq(c3, None)
  assert_eq(rf3, false)
  assert_eq(modals.shortcut_allowed(false), true)
  // Direct kernel rejects depth overflow cleanly
  assert_eq(@proofs.modal_stack_step(32, 1), (32, 0, 0))
}

///|
test "SWB-012 SWB-019 SWB-020 MockStorage CAS commit preserves prior slot across all faults" {
  let store = MockStorage::new()
  let r1 = store.write_atomic(0, "{\"v\":1}")
  assert_eq(r1.committed, true)
  assert_eq(r1.rev, 1)
  assert_eq(store.read_active(), Some("{\"v\":1}"))

  // Stale expected_rev fails CAS cleanly
  let r_stale = store.write_atomic(0, "{\"v\":99}")
  assert_eq(r_stale.committed, false)
  assert_eq(r_stale.fault, RaceConflict)
  assert_eq(r_stale.rev, 1)
  assert_eq(store.read_active(), Some("{\"v\":1}"))

  store.set_fault(QuotaExceeded)
  let r2 = store.write_atomic(1, "{\"v\":2}")
  assert_eq(r2.committed, false)
  assert_eq(r2.rev, 1)
  assert_eq(store.read_active(), Some("{\"v\":1}"))

  store.set_fault(SecurityDenied)
  let r_sec = store.write_atomic(1, "{\"v\":2b}")
  assert_eq(r_sec.committed, false)
  assert_eq(r_sec.fault, SecurityDenied)

  store.set_fault(LockUnavailable)
  let r_lock = store.write_atomic(1, "{\"v\":2c}")
  assert_eq(r_lock.committed, false)
  assert_eq(r_lock.fault, LockUnavailable)

  store.set_fault(ReadCorrupt)
  let r_corrupt = store.write_atomic(1, "{\"v\":2d}")
  assert_eq(r_corrupt.committed, false)
  assert_eq(r_corrupt.fault, ReadCorrupt)

  store.set_fault(RaceConflict)
  let r3 = store.write_atomic(1, "{\"v\":3}")
  assert_eq(r3.committed, false)
  assert_eq(r3.rev, 1)
  assert_eq(store.read_active(), Some("{\"v\":1}"))

  // Successful commit at rev 2; backup slot holds rev 1
  let r4 = store.write_atomic(1, "{\"v\":4}")
  assert_eq(r4.committed, true)
  assert_eq(r4.rev, 2)
  assert_eq(store.read_active(), Some("{\"v\":4}"))

  // One-shot ReadCorrupt falls back to intact backup slot
  store.set_fault(ReadCorrupt)
  assert_eq(store.read_active(), Some("{\"v\":1}"))
  assert_eq(store.read_active(), Some("{\"v\":4}"))

  // Direct kernel rejects revision exhaustion without leaving [0, 1000000]
  assert_eq(@proofs.storage_cas_commit(0, 1000000, 1000000, 1, 1, 1, 0), (0, 0, 1000000, 1))
}

///|
test "SWB-014 MockAudioPort delivers structured directional captions while muted or gesture-locked" {
  let audio = MockAudioPort::new()
  let e1 = audio.emit("alert", "Dialog opened", Center, 0.8)
  assert_eq(e1.played, false)
  assert_eq(e1.direction, Center)
  assert_eq(audio.captions().length(), 1)

  assert_eq(audio.unlock_gesture(), Ok(()))
  audio.set_muted(true)
  let e2 = audio.emit("save", "Document saved", Left, 0.8)
  assert_eq(e2.played, false)
  assert_eq(audio.captions()[1].direction, Left)

  audio.set_muted(false)
  let e3 = audio.emit("chime", "Ready", Right, 0.5)
  assert_eq(e3.played, true)
  assert_eq(audio.captions()[2].caption, "Ready")
}

///|
test "SWB-017 SWB-027 MessageLog tracks head wrap, eviction count, and time-travel cursor" {
  let log : MessageLog[String] = MessageLog::new(3)
  log.record("m1")
  log.record("m2")
  log.record("m3")
  assert_eq(log.head(), 0)
  assert_eq(log.evicted_count(), 0)
  log.record("m4")
  assert_eq(log.count(), 3)
  assert_eq(log.head(), 1)
  assert_eq(log.evicted_count(), 1)
  assert_eq(log.at(0), Some("m2"))
  assert_eq(log.at(2), Some("m4"))
  assert_eq(log.seek(99), 3)
  assert_eq(log.seek(1), 1)
  assert_eq(log.cursor(), 1)
}

///|
test "SWB-018 VirtualList computes exact overscan bounds including large lists > 100k" {
  let r = virtual_window(10, 50, 12, 4)
  assert_eq(r.start_idx, 6)
  assert_eq(r.end_idx, 26)
  let r_end = virtual_window(48, 50, 12, 4)
  assert_eq(r_end.start_idx, 44)
  assert_eq(r_end.end_idx, 50)
  // Large list > 100,000 rows must not silently truncate
  let r_big = virtual_window(200000, 250000, 12, 3)
  assert_eq(r_big.start_idx, 199997)
  assert_eq(r_big.end_idx, 200015)
}

///|
test "SWB-004 SWB-015 TestHost mounts VNode, manages focus, and escapes HTML" {
  let host = TestHost::new()
  let tree : VNode[Unit] = vel(
    "div",
    attrs=[("data-k", "a&\"b")],
    children=[vtext("<script>alert(1)</script>")],
  )
  let root = match mount_vnode(host, tree) {
    Ok(id) => id
    Err(_) => fail("expected valid VNode mount")
  }
  assert_eq(host.attr(root, "data-k"), Some("a&\"b"))
  assert_eq(Host::focus(host, root), Ok(()))
  assert_eq(host.focused(), Some(root))
  assert_eq(Host::blur(host, root), Ok(()))
  assert_eq(host.focused(), None)
  assert_eq(
    host.render_html(root),
    "<div data-k=\"a&amp;&quot;b\">&lt;script&gt;alert(1)&lt;/script&gt;</div>",
  )
}

///|
test "SWB-001 SWB-022 target-split WebIDL API returns nullable DomEl? and typed UnsupportedTarget outside browser" {
  assert_eq(is_browser(), false)
  assert_eq(dom_exists("nonexistent"), false)
  assert_eq(dom_head(), None)
  assert_eq(dom_body(), None)
  assert_eq(dom_get("app"), None)
  assert_eq(dom_create("div"), None)
  assert_eq(dom_create_text("hello"), None)
  assert_eq(doc_active_element(), None)
  assert_eq(canvas_create(640, 480), None)
  assert_eq(storage_read_tagged("k"), "U")
  assert_eq(storage_write_code("k", "v"), 3)
  assert_eq(storage_remove_code("k"), 3)
  assert_eq(storage_len(), -1)
  assert_eq(storage_key(0), None)
  assert_eq(web_lock_supported(), false)
  let _ = now_ms()
  // Callback + AbortHandle async bindings report UnsupportedTarget cleanly without throwing or hanging
  let mut lock_err : Result[Unit, TargetError]? = None
  let h_lock = web_lock_request("selune:test", fn(r) { lock_err = Some(r) })
  assert_eq(lock_err, Some(Err(UnsupportedTarget("web_lock_request"))))
  h_lock.abort()
  assert_eq(h_lock.is_aborted(), true)

  let mut audio_err : Result[Unit, TargetError]? = None
  let _ = audio_unlock_async(fn(r) { audio_err = Some(r) })
  assert_eq(audio_err, Some(Err(UnsupportedTarget("audio_unlock_async"))))

  let mut file_err : Result[String, TargetError]? = None
  let _ = file_read_text_async("save.json", fn(r) { file_err = Some(r) })
  assert_eq(file_err, Some(Err(UnsupportedTarget("file_read_text_async"))))
}

///|
test "SWB-017 MessageLog O(1) ring wrap at 1024 and ConnectedDomCache lifecycle" {
  let log : MessageLog[Int] = MessageLog::new(1024)
  for i = 0; i < 2048; i = i + 1 {
    log.record(i)
  }
  assert_eq(log.count(), 1024)
  assert_eq(log.evicted_count(), 1024)
  assert_eq(log.head(), 0)
  assert_eq(log.at(0), Some(1024))
  assert_eq(log.at(512), Some(1536))
  assert_eq(log.at(1023), Some(2047))
  assert_eq(log.at(1024), None)

  // ConnectedDomCache cross-target safety (headless returns None without leaking)
  let cache = ConnectedDomCache::new()
  assert_eq(cache.len(), 0)
  assert_eq(cache.get("nonexistent-node"), None)
  assert_eq(cache.misses(), 1)
  assert_eq(cache.hits(), 0)
  cache.invalidate("nonexistent-node")
  cache.clear()
  assert_eq(cache.len(), 0)
}

///|
test "A12 compute_keyed_diff rejects oversized inputs > 100000 instead of silently truncating" {
  let big : Array[String] = Array::make(100001, "k")
  assert_eq(
    compute_keyed_diff(big, ["a"]),
    Err(SiblingCountExceeded(count=100001, max=100000)),
  )
  assert_eq(
    compute_keyed_diff(["a"], big),
    Err(SiblingCountExceeded(count=100001, max=100000)),
  )
  // Exact within domain
  assert_eq(
    compute_keyed_diff(["x", "y", "z"], ["z", "w"]),
    Ok({ kept: 1, inserted: 1, removed: 2 }),
  )
}

///|
test "A09 thin Web Audio WebIDL bindings and MoonBit orchestration fail closed cleanly outside browser" {
  assert_eq(audio_unlock_supported(), false)
  assert_eq(audio_is_running(), false)
  assert_eq(audio_context_create(), None)
  assert_eq(audio_play_tone(440.0, 120, 0.5, 0.0), false)
}
