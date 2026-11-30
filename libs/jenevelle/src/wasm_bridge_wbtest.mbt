///|
/// Cross-target whitebox tests for Jenevelle v2 Wasm-GC Direct Browser DOM Bridge
/// (`SWB2-001`..`SWB2-006`). Runs identically on `native`, `js`, and `wasm-gc`.

///|
priv struct MockStringHost {
  strs : Map[Int, String]
  mut next_sid : Int
  write_txs : Map[Int, Array[Int]]
  read_txs : Map[Int, Array[Int]]
  mut next_tx : Int
  max_units : Int
}

///|
fn MockStringHost::new(max_units : Int) -> MockStringHost {
  {
    strs: Map([]),
    next_sid: 1,
    write_txs: Map([]),
    read_txs: Map([]),
    next_tx: 1,
    max_units,
  }
}

///|
fn MockStringHost::builtin_adapter(self : MockStringHost) -> WasmStringAdapter {
  make_js_builtin_string_adapter(
    max_units=self.max_units,
    fn(s) {
      if s.length() > self.max_units {
        return -1
      }
      let sid = self.next_sid
      self.next_sid += 1
      self.strs[sid] = s
      sid
    },
    fn(sid) {
      match self.strs.get(sid) {
        Some(s) => {
          self.strs.remove(sid)
          s
        }
        None => ""
      }
    },
  )
}

///|
fn MockStringHost::chunked_adapter(
  self : MockStringHost,
  chunk_units : Int,
) -> WasmStringAdapter {
  make_chunked_utf16_string_adapter(
    max_units=self.max_units,
    chunk_units~,
    fn(total) {
      if total < 0 || total > self.max_units {
        return -1
      }
      let tx = self.next_tx
      self.next_tx += 1
      self.write_txs[tx] = Array::make(total, 0)
      tx
    },
    fn(tx, off, cnt, packed) {
      match self.write_txs.get(tx) {
        Some(buf) => {
          if off < 0 || cnt < 1 || cnt > 2 || off + cnt > buf.length() {
            return -3
          }
          buf[off] = packed & 0xFFFF
          if cnt == 2 {
            buf[off + 1] = (packed.reinterpret_as_uint() >> 16).reinterpret_as_int() &
              0xFFFF
          }
          0
        }
        None => -3
      }
    },
    fn(tx) {
      match self.write_txs.get(tx) {
        Some(buf) => {
          self.write_txs.remove(tx)
          let s = string_from_utf16_units(buf)
          let sid = self.next_sid
          self.next_sid += 1
          self.strs[sid] = s
          sid
        }
        None => -3
      }
    },
    fn(tx) { self.write_txs.remove(tx) },
    fn(sid) {
      match self.strs.get(sid) {
        Some(s) => {
          self.strs.remove(sid)
          if s.length() > self.max_units {
            return -1
          }
          let tx = self.next_tx
          self.next_tx += 1
          self.read_txs[tx] = string_to_utf16_units(s)
          tx
        }
        None => -3
      }
    },
    fn(tx) {
      match self.read_txs.get(tx) {
        Some(buf) => buf.length()
        None => -3
      }
    },
    fn(tx, off) {
      match self.read_txs.get(tx) {
        Some(buf) => {
          if off < 0 || off >= buf.length() {
            return 0
          }
          let u0 = buf[off] & 0xFFFF
          let u1 = if off + 1 < buf.length() { buf[off + 1] & 0xFFFF } else { 0 }
          u0 | (u1 << 16)
        }
        None => 0
      }
    },
    fn(tx) { self.read_txs.remove(tx) },
  )
}

///|
test "SWB2-001 unbootstrapped headless default parity across all targets" {
  teardown_wasm_gc_bridge()
  assert_eq(is_wasm_gc_bridge_active(), false)
  assert_eq(active_wasm_gc_bridge() is None, true)
  assert_eq(is_browser(), false)
  assert_eq(dom_head(), None)
  assert_eq(dom_body(), None)
  assert_eq(dom_get("app"), None)
  let mut err_seen : Result[Unit, TargetError]? = None
  let h = web_lock_request("selune:headless", fn(r) { err_seen = Some(r) })
  assert_eq(err_seen, Some(Err(UnsupportedTarget("web_lock_request"))))
  h.abort()
}

///|
test "SWB2-002 ABI version mismatch fails closed before any DOM mutation" {
  teardown_wasm_gc_bridge()
  let mut dom_mutations = 0
  let str_host = MockStringHost::new(256)
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(abi, _mode) {
      // Simulate host running older ABI v1 rejecting v2 module
      if abi == 1 {
        1
      } else {
        -1
      }
    },
    el_set_text: fn(_inst, _el, _txt) {
      dom_mutations += 1
      true
    },
  }
  // 1. Host handshake rejects v2 -> AbiMismatch, zero DOM mutations, stays headless
  match
    bootstrap_wasm_gc_bridge(
      WasmBridgeConfig::default(),
      str_host.builtin_adapter(),
      transport,
    ) {
    Err(AbiMismatch(expected=2, actual=1)) => ()
    _ => fail("expected AbiMismatch(expected=2, actual=1)")
  }
  assert_eq(dom_mutations, 0)
  assert_eq(is_wasm_gc_bridge_active(), false)

  // 2. Client config requesting wrong ABI version rejected before handshake even runs
  let bad_cfg : WasmBridgeConfig = {
    ..WasmBridgeConfig::default(),
    expected_abi_version: 99,
  }
  match
    WasmBridgeInstance::create(
      bad_cfg,
      str_host.builtin_adapter(),
      WasmHostTransport::noop(),
    ) {
    Err(AbiMismatch(expected=2, actual=99)) => ()
    _ => fail("expected AbiMismatch(expected=2, actual=99)")
  }
  assert_eq(dom_mutations, 0)
}

///|
test "SWB2-003 exact UTF-16 parity across builtins and chunked fallback + limits + USVString" {
  let max_u = 64
  let host_fast = MockStringHost::new(max_u)
  let host_base = MockStringHost::new(max_u)
  let fast = host_fast.builtin_adapter()
  let base = host_base.chunked_adapter(8) // tiny 8-unit chunk forces multi-chunk spanning!

  // All 7 UTF-16 edge fixtures + chunk-boundary spanning string
  let fixtures : Array[Array[Int]] = [
    [], // 1. empty
    [0x61, 0x0000, 0x62, 0x0000, 0x63], // 2. embedded NULs
    [0x48, 0x69, 0x20, 0x00E9, 0x65E5, 0x672C], // 3. BMP
    [0xD83D, 0xDE80, 0xD834, 0xDD1E], // 4. non-BMP surrogate pairs
    [0xD800], // 5. isolated high surrogate
    [0xDC00], // 6. isolated low surrogate
    [0xDC00, 0xD800], // 7. reversed surrogate pair
    [
      // 8. 19 units spanning two 8-unit chunk boundaries with NUL & surrogates across indices 7..9
      0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0xD83D, 0xDE00, 0x0000, 0xD800,
      0xDC00, 0xDC01, 0xD801, 0x5A, 0x59, 0x58, 0x57, 0x56,
    ],
  ]

  for fx in fixtures {
    let s = string_from_utf16_units(fx)
    let sid_fast = match (fast.to_host)(s) {
      Ok(id) => id
      Err(e) => fail("fast to_host failed: " + e.format())
    }
    let out_fast = match (fast.from_host)(sid_fast) {
      Ok(r) => r
      Err(e) => fail("fast from_host failed: " + e.format())
    }
    let sid_base = match (base.to_host)(s) {
      Ok(id) => id
      Err(e) => fail("base to_host failed: " + e.format())
    }
    let out_base = match (base.from_host)(sid_base) {
      Ok(r) => r
      Err(e) => fail("base from_host failed: " + e.format())
    }
    assert_eq(string_to_utf16_units(out_fast), fx)
    assert_eq(string_to_utf16_units(out_base), fx)
    assert_eq(out_fast, out_base)
  }
  // All transfer buffers and transfer string slots must be released cleanly!
  assert_eq(host_fast.strs.length(), 0)
  assert_eq(host_base.strs.length(), 0)
  assert_eq(host_base.write_txs.length(), 0)
  assert_eq(host_base.read_txs.length(), 0)

  // Over-limit string produces the EXACT same StringLimitExceeded error on both paths!
  let over_units = Array::make(max_u + 1, 0x61)
  let over_str = string_from_utf16_units(over_units)
  let err_fast = (fast.to_host)(over_str)
  let err_base = (base.to_host)(over_str)
  assert_eq(err_fast, Err(StringLimitExceeded(actual_units=65, max_units=64)))
  assert_eq(err_base, Err(StringLimitExceeded(actual_units=65, max_units=64)))
  assert_eq(err_fast, err_base)

  // Nested callback transfer isolation: open an outer transfer, run inner roundtrip inside it
  let outer_sid = match (base.to_host)("outer\u0000value") {
    Ok(id) => id
    Err(e) => fail(e.format())
  }
  let inner_sid = match (base.to_host)("inner\u0000nested") {
    Ok(id) => id
    Err(e) => fail(e.format())
  }
  assert_eq((base.from_host)(inner_sid), Ok("inner\u0000nested"))
  assert_eq((base.from_host)(outer_sid), Ok("outer\u0000value"))
  assert_eq(host_base.strs.length(), 0)
  assert_eq(host_base.write_txs.length(), 0)
  assert_eq(host_base.read_txs.length(), 0)

  // USVString normalization applies ONLY when explicitly called, never to DOMString
  let lone_high = string_from_utf16_units([0x61, 0xD800, 0x62])
  let rev_pair = string_from_utf16_units([0xDC00, 0xD800])
  let valid_pair = string_from_utf16_units([0xD83D, 0xDE80, 0x0000])
  assert_eq(string_to_utf16_units(normalize_usv_string(lone_high)), [0x61, 0xFFFD, 0x62])
  assert_eq(string_to_utf16_units(normalize_usv_string(rev_pair)), [0xFFFD, 0xFFFD])
  assert_eq(
    string_to_utf16_units(normalize_usv_string(valid_pair)),
    [0xD83D, 0xDE80, 0x0000],
  )
}

///|
test "SWB2-004 handle ownership, slot reuse, double release, stale/foreign rejection, and generation retirement" {
  // Pure-Int generation kernel boundaries (matching obligations_v2.mars)
  assert_eq(v1_advance_dom_slot_generation(0, 1), (1, false))
  assert_eq(v1_advance_dom_slot_generation(1, 1), (1, true))
  assert_eq(v1_advance_dom_slot_generation(1, 2), (2, false))
  assert_eq(v1_advance_dom_slot_generation(2, 2), (2, true))
  assert_eq(
    v1_advance_dom_slot_generation(2147483646, 2147483647),
    (2147483647, false),
  )
  assert_eq(
    v1_advance_dom_slot_generation(2147483647, 2147483647),
    (2147483647, true),
  )

  let host_refs_1 : Map[Int, Bool] = Map([])
  let mut releases_1 = 0
  let t1 : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 101 },
    handle_release: fn(_inst, href) {
      releases_1 += 1
      host_refs_1.remove(href)
    },
  }
  let t2 : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 202 },
  }
  let cfg : WasmBridgeConfig = {
    ..WasmBridgeConfig::default(),
    max_handles: 2,
    generation_limit: 2,
  }
  let sh = MockStringHost::new(256)
  let inst1 = match WasmBridgeInstance::create(cfg, sh.builtin_adapter(), t1) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  let inst2 = match WasmBridgeInstance::create(cfg, sh.builtin_adapter(), t2) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }

  // Slot 0 / absent ref rejected
  assert_eq(inst1.alloc_handle(DomElKind, Retained, 0) is Err(_), true)

  // Allocate h1 in slot 1, gen 1
  host_refs_1[10] = true
  let h1 = match inst1.alloc_handle(DomElKind, Retained, 10) {
    Ok(tok) => tok
    Err(e) => fail(e.format())
  }
  assert_eq(h1.slot, 1)
  assert_eq(h1.generation, 1)
  assert_eq(inst1.resolve_handle(h1, DomElKind), Ok(10))
  // Kind mismatch fails
  assert_eq(
    inst1.resolve_handle(h1, AudioContextKind),
    Err(HandleKindMismatch(expected=AudioContextKind, actual=DomElKind)),
  )
  // Foreign instance fails without disturbing h1
  assert_eq(
    inst2.resolve_handle(h1, DomElKind),
    Err(
      ForeignInstanceHandle(
        expected_instance=inst2.instance_id(),
        actual_instance=inst1.instance_id(),
      ),
    ),
  )
  assert_eq(
    inst2.release_handle(h1),
    Err(
      ForeignInstanceHandle(
        expected_instance=inst2.instance_id(),
        actual_instance=inst1.instance_id(),
      ),
    ),
  )
  assert_eq(inst1.resolve_handle(h1, DomElKind), Ok(10))

  // Release h1 twice -> 1st succeeds (host_release once), 2nd is idempotent no-op!
  assert_eq(inst1.release_handle(h1), Ok(true))
  assert_eq(releases_1, 1)
  assert_eq(host_refs_1.length(), 0)
  assert_eq(inst1.release_handle(h1), Ok(false))
  assert_eq(releases_1, 1)

  // Reuse slot 1 -> h2 gets slot 1, gen 2!
  host_refs_1[20] = true
  let h2 = match inst1.alloc_handle(DomElKind, Borrowed, 20) {
    Ok(tok) => tok
    Err(e) => fail(e.format())
  }
  assert_eq(h2.slot, 1)
  assert_eq(h2.generation, 2)
  assert_eq(inst1.handle_lifetime(h2), Ok(Borrowed))
  // Promote Borrowed -> Retained
  let h2_ret = match inst1.retain_handle(h2) {
    Ok(tok) => tok
    Err(e) => fail(e.format())
  }
  assert_eq(h2_ret.lifetime, Retained)
  assert_eq(inst1.handle_lifetime(h2_ret), Ok(Retained))

  // Stale h1 fails resolution & its release is a no-op leaving replacement h2 LIVE!
  assert_eq(
    inst1.resolve_handle(h1, DomElKind),
    Err(StaleHandle(slot=1, expected_gen=2, actual_gen=1)),
  )
  assert_eq(inst1.release_handle(h1), Ok(false))
  assert_eq(inst1.resolve_handle(h2_ret, DomElKind), Ok(20))

  // Releasing h2 at generation == generation_limit (2) RETIRES slot 1 permanently!
  assert_eq(inst1.release_handle(h2_ret), Ok(true))
  assert_eq(inst1.is_slot_retired(1), true)
  assert_eq(inst1.retired_slot_count(), 1)
  assert_eq(inst1.live_handle_count(), 0)

  // Next allocation MUST use slot 2 (never reusing retired slot 1)
  host_refs_1[30] = true
  let h3 = match inst1.alloc_handle(DomElKind, Retained, 30) {
    Ok(tok) => tok
    Err(e) => fail(e.format())
  }
  assert_eq(h3.slot, 2)
  assert_eq(h3.generation, 1)

  // Capacity exceeded (max_handles=2, slot 1 retired, slot 2 occupied)
  assert_eq(
    inst1.alloc_handle(DomElKind, Retained, 40),
    Err(HandleCapacityExceeded(max_handles=2)),
  )

  inst1.dispose()
  inst2.dispose()
}

///|
test "SWB2-004 arena shutdown deterministically zeroes live handles, listeners, and async ops" {
  let host_refs : Map[Int, Bool] = Map([])
  let mut host_disposed = 0
  let mut removed_listeners = 0
  let mut cancelled_asyncs = 0
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 55 },
    handle_release: fn(_, href) { host_refs.remove(href) },
    el_remove_event_listener: fn(_, _) { removed_listeners += 1 },
    cancel_async: fn(_, _) { cancelled_asyncs += 1 },
    bridge_dispose: fn(_) { host_disposed += 1 },
  }
  let sh = MockStringHost::new(256)
  // generation_limit = 1 means every live handle slot retires on dispose!
  let cfg : WasmBridgeConfig = {
    ..WasmBridgeConfig::default(),
    generation_limit: 1,
  }
  let inst = match WasmBridgeInstance::create(cfg, sh.builtin_adapter(), transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  host_refs[1] = true
  host_refs[2] = true
  let _ = inst.alloc_handle(DomElKind, Retained, 1)
  let _ = inst.alloc_handle(DomElKind, Retained, 2)
  let lid = inst.register_listener(0)
  ignore(inst.bind_listener_host_id(lid, 77))
  let aid = inst.register_async_op()
  inst.bind_async_host_id(aid, 88)

  assert_eq(inst.live_handle_count(), 2)
  assert_eq(inst.live_listener_count(), 1)
  assert_eq(inst.live_async_count(), 1)

  inst.dispose()
  assert_eq(inst.is_disposed(), true)
  assert_eq(inst.live_handle_count(), 0)
  assert_eq(inst.live_listener_count(), 0)
  assert_eq(inst.live_async_count(), 0)
  assert_eq(inst.retired_slot_count(), 2)
  assert_eq(host_refs.length(), 0)
  assert_eq(removed_listeners, 1)
  assert_eq(cancelled_asyncs, 1)
  assert_eq(host_disposed, 1)

  // Second dispose is idempotent
  inst.dispose()
  assert_eq(host_disposed, 1)
  assert_eq(removed_listeners, 1)
}

///|
test "SWB2-005 AbortHandle single-removal, late-callback suppression, and FIFO reentrant dispatch" {
  let sh = MockStringHost::new(1024)
  let adapter = sh.builtin_adapter()
  let mut host_remove_calls = 0
  let host_cbs : Map[Int, (Int) -> Bool] = Map([])
  let mut next_hlid = 1
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 7 },
    el_add_event_listener: fn(_inst, _el, _ev_sid, _cap, _pas, cb) {
      let id = next_hlid
      next_hlid += 1
      host_cbs[id] = cb
      id
    },
    el_remove_event_listener: fn(_inst, hlid) {
      host_remove_calls += 1
      host_cbs.remove(hlid)
    },
  }
  let inst = match
    WasmBridgeInstance::create(WasmBridgeConfig::default(), adapter, transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  let target = match inst.alloc_handle(DomElKind, Retained, 1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }

  // Passive + prevent_default rejected per v1 SWB-025 rules
  assert_eq(
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: true },
      fn(_) { true },
    )
    is Err(_),
    true,
  )

  // 1. Dispatch + AbortHandle single removal + late queued callback suppression
  let received : Array[NormalizedEvent] = []
  let abort = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: false },
      fn(ev) {
        received.push(ev)
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }
  let captured_trampoline = match host_cbs.get(1) {
    Some(f) => f
    None => fail("missing registered host trampoline")
  }
  let payload_sid = match (adapter.to_host)(
    "{\"type\":\"keydown\",\"key\":\"Enter\",\"code\":\"Enter\",\"ctrl\":true}",
  ) {
    Ok(id) => id
    Err(e) => fail(e.format())
  }
  let prevented = captured_trampoline(payload_sid)
  assert_eq(prevented, true)
  assert_eq(received.length(), 1)
  match received[0] {
    Key(k) => {
      assert_eq(k.key, "Enter")
      assert_eq(k.ctrl, true)
    }
    _ => fail("expected KeyPayload")
  }

  // Abort twice -> host listener removed EXACTLY ONCE!
  abort.abort()
  abort.abort()
  assert_eq(host_remove_calls, 1)
  assert_eq(inst.live_listener_count(), 0)

  // Late queued callback after abort MUST be suppressed (no delivery, returns false)!
  let late_sid = match (adapter.to_host)("{\"type\":\"keydown\",\"key\":\"Escape\"}") {
    Ok(id) => id
    Err(e) => fail(e.format())
  }
  assert_eq(captured_trampoline(late_sid), false)
  assert_eq(received.length(), 1)

  // 2. Reentrant FIFO dispatch & queued-callback suppression on abort during outer dispatch
  let trace : Array[String] = []
  let lid_a = inst.register_listener(0)
  let lid_b = inst.register_listener(0)
  let lid_c = inst.register_listener(0)
  ignore(inst.bind_listener_host_id(lid_a, 10))
  ignore(inst.bind_listener_host_id(lid_b, 11))
  ignore(inst.bind_listener_host_id(lid_c, 12))

  inst.dispatch_fifo(lid_a, fn() {
    trace.push("enter:A")
    // Request reentrant dispatches B and C while A is updating
    inst.dispatch_fifo(lid_b, fn() { trace.push("run:B") })
    inst.dispatch_fifo(lid_c, fn() { trace.push("run:C") })
    // Abort B before A finishes -> B must be suppressed, C runs in FIFO order after A exits!
    inst.remove_listener(lid_b)
    trace.push("exit:A")
  })
  assert_eq(trace, ["enter:A", "exit:A", "run:C"])

  inst.dispose()
}

///|
test "SWB2-001 live Wasm-GC bootstrap drives DOM lookups, mutations, and disposal cleanly" {
  teardown_wasm_gc_bridge()
  let sh = MockStringHost::new(4096)
  let adapter = sh.chunked_adapter(16)
  let texts : Map[Int, String] = Map([])
  let mut next_ref = 1
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(abi, _m) { if abi == 2 { 42 } else { -1 } },
    is_browser: fn(_) { true },
    dom_get: fn(_inst, id_sid) {
      match (adapter.from_host)(id_sid) {
        Ok(id) =>
          if id == "app" {
            let r = next_ref
            next_ref += 1
            texts[r] = ""
            r
          } else {
            0
          }
        Err(_) => 0
      }
    },
    el_set_text: fn(_inst, href, txt_sid) {
      match (adapter.from_host)(txt_sid) {
        Ok(t) =>
          if texts.contains(href) {
            texts[href] = t
            true
          } else {
            false
          }
        Err(_) => false
      }
    },
    el_get_text: fn(_inst, href) {
      let t = match texts.get(href) {
        Some(v) => v
        None => ""
      }
      match (adapter.to_host)(t) {
        Ok(sid) => sid
        Err(_) => 0
      }
    },
    handle_release: fn(_inst, href) { texts.remove(href) },
  }

  let bridge = match
    bootstrap_wasm_gc_bridge(WasmBridgeConfig::default(), adapter, transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  assert_eq(is_wasm_gc_bridge_active(), true)
  // Exercise direct WasmBridgeInstance handle + string roundtrip on all targets,
  // and live web_api_wasm_gc.mbt routing on wasm-gc target!
  let el_tok = match bridge.alloc_handle(DomElKind, Retained, 999) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  assert_eq(bridge.resolve_handle(el_tok, DomElKind), Ok(999))
  assert_eq(bridge.release_handle(el_tok), Ok(true))
  assert_eq(bridge.live_handle_count(), 0)

  // On wasm-gc, is_browser()/dom_get()/el_set_text()/el_get_text() route live through bridge!
  if is_browser() {
    assert_eq(dom_get("missing"), None)
    match dom_get("app") {
      Some(el) => {
        let edge = string_from_utf16_units([0x61, 0x0000, 0xD83D, 0xDE80, 0xD800])
        assert_eq(el_set_text(el, edge), true)
        assert_eq(string_to_utf16_units(el_get_text(el)), [0x61, 0x0000, 0xD83D, 0xDE80, 0xD800])
        dom_release(el)
        assert_eq(bridge.live_handle_count(), 0)
      }
      None => fail("expected live dom_get(\"app\") to return Some")
    }
  }

  teardown_wasm_gc_bridge()
  assert_eq(is_wasm_gc_bridge_active(), false)
  assert_eq(is_browser(), false)
  assert_eq(dom_get("app"), None)
}

///|
priv struct MockHostSlot {
  mut alive : Bool
  mut temp : Bool
  mut gen : Int
  mut tag : String
}

///|
test "SWB2-004 Astra H4: retaining borrowed doc-event target transfers host slot ownership and prevents aliasing" {
  // Simulate the JS bridge slot arena (allocTemp, retain, releaseTemp on callback return, alloc reusing freeSlots)
  let slots : Array[MockHostSlot] = [
    { alive: false, temp: false, gen: 0, tag: "" },
  ]
  let free_slots : Array[Int] = []
  let alloc_slot = fn(tag : String, temp : Bool) -> Int {
    if !free_slots.is_empty() {
      match free_slots.pop() {
        Some(idx) => {
          slots[idx].alive = true
          slots[idx].temp = temp
          slots[idx].tag = tag
          return idx
        }
        None => ()
      }
    }
    slots.push({ alive: true, temp, gen: 1, tag })
    slots.length() - 1
  }
  let release_slot = fn(h : Int) -> Unit {
    if h > 0 && h < slots.length() && slots[h].alive {
      slots[h].alive = false
      slots[h].tag = ""
      slots[h].gen += 1
      free_slots.push(h)
    }
  }
  let release_temp = fn(h : Int, expected_gen : Int) -> Unit {
    if h > 0 &&
      h < slots.length() &&
      slots[h].alive &&
      slots[h].temp &&
      slots[h].gen == expected_gen {
      release_slot(h)
    }
  }
  let mut retain_calls = 0
  let mut refuse_retain = false
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 33 },
    handle_release: fn(_, href) { release_slot(href) },
    handle_retain: fn(_, href) {
      retain_calls += 1
      if refuse_retain || href <= 0 || href >= slots.length() || !slots[href].alive {
        0
      } else {
        slots[href].temp = false
        href
      }
    },
  }
  let sh = MockStringHost::new(256)
  let inst = match
    WasmBridgeInstance::create(WasmBridgeConfig::default(), sh.builtin_adapter(), transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }

  // 1. Borrowed doc-event target that IS retained inside the callback:
  let th1 = alloc_slot("target-button", true)
  let th1_gen = slots[th1].gen
  let tok1 = match inst.alloc_handle(DomElKind, Borrowed, th1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  let retained1 = match inst.retain_handle(tok1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  assert_eq(retained1.lifetime, Retained)
  assert_eq(retain_calls, 1)
  // Double retain is idempotent and does not call host handle_retain again
  assert_eq(inst.retain_handle(retained1), Ok(retained1))
  assert_eq(retain_calls, 1)

  // JS callback returns -> finally { rt.releaseTemp(th1, th1_gen) } MUST NOT free retained slot!
  release_temp(th1, th1_gen)
  assert_eq(slots[th1].alive, true)
  assert_eq(slots[th1].temp, false)
  assert_eq(slots[th1].tag, "target-button")

  // Subsequent host slot allocation MUST allocate a NEW slot and CANNOT alias retained target!
  let other_slot = alloc_slot("unrelated-div", false)
  assert_eq(other_slot == th1, false)
  let resolved_ref = match inst.resolve_handle(retained1, DomElKind) {
    Ok(r) => r
    Err(e) => fail(e.format())
  }
  assert_eq(resolved_ref, th1)
  assert_eq(slots[resolved_ref].tag, "target-button")
  assert_eq(slots[other_slot].tag, "unrelated-div")

  // Releasing retained1 frees slot th1 cleanly; releasing again is a no-op
  assert_eq(inst.release_handle(retained1), Ok(true))
  assert_eq(slots[th1].alive, false)
  assert_eq(inst.live_handle_count(), 0)

  // 2. Unretained borrowed doc-event target IS released on callback return (zero leak)
  let th2 = alloc_slot("ephemeral-span", true)
  let th2_gen = slots[th2].gen
  let tok2 = match inst.alloc_handle(DomElKind, Borrowed, th2) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  // Host refuses retain -> retain_handle fails closed and keeps Borrowed lifetime!
  refuse_retain = true
  assert_eq(inst.retain_handle(tok2) is Err(_), true)
  assert_eq(inst.handle_lifetime(tok2), Ok(Borrowed))
  refuse_retain = false
  // Callback returns without retaining -> release_handle + release_temp cleanly free th2
  assert_eq(inst.release_handle(tok2), Ok(true))
  release_temp(th2, th2_gen)
  assert_eq(slots[th2].alive, false)
  assert_eq(inst.live_handle_count(), 0)
  inst.dispose()

  // 3. Independent retained-slot allocation variant: host returns a distinct new slot on handle_retain
  let ind_slots : Map[Int, String] = Map([])
  let mut ind_next = 100
  let ind_transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 34 },
    handle_release: fn(_, href) { ind_slots.remove(href) },
    handle_retain: fn(_, href) {
      match ind_slots.get(href) {
        Some(tag) => {
          let new_slot = ind_next
          ind_next += 1
          ind_slots[new_slot] = tag
          new_slot
        }
        None => 0
      }
    },
  }
  let ind_inst = match
    WasmBridgeInstance::create(
      WasmBridgeConfig::default(),
      sh.builtin_adapter(),
      ind_transport,
    ) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  ind_slots[1] = "original-input"
  let ind_tok = match ind_inst.alloc_handle(DomElKind, Borrowed, 1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  let ind_ret = match ind_inst.retain_handle(ind_tok) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }
  // Callback return unconditionally releases temporary slot 1 and reuses slot 1 for a new element!
  ind_slots.remove(1)
  ind_slots[1] = "reused-modal"
  // Retained handle now resolves to the independent slot 100 -> still points to "original-input"!
  let ind_ref = match ind_inst.resolve_handle(ind_ret, DomElKind) {
    Ok(r) => r
    Err(e) => fail(e.format())
  }
  assert_eq(ind_ref, 100)
  assert_eq(ind_slots.get(ind_ref), Some("original-input"))
  assert_eq(ind_slots.get(1), Some("reused-modal"))
  ind_inst.dispose()
  assert_eq(ind_slots.get(100), None)
}

///|
test "SWB2-005 Astra M1: reentrant prevent_default is decided synchronously without premature suppression" {
  let sh = MockStringHost::new(2048)
  let adapter = sh.builtin_adapter()
  let host_cbs : Map[Int, (Int) -> Bool] = Map([])
  let mut next_hlid = 1
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 88 },
    el_add_event_listener: fn(_inst, _el, _ev_sid, _cap, _pas, cb) {
      let id = next_hlid
      next_hlid += 1
      host_cbs[id] = cb
      id
    },
    el_remove_event_listener: fn(_inst, hlid) { host_cbs.remove(hlid) },
  }
  let inst = match
    WasmBridgeInstance::create(WasmBridgeConfig::default(), adapter, transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  let target = match inst.alloc_handle(DomElKind, Retained, 1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }

  let trace : Array[String] = []
  let reentrant_prevent_results : Array[(String, Bool)] = []
  let abort_inner_cancel_ref : Ref[AbortHandle?] = Ref(None)

  // Listener 1: subscribe_dom_event with prevent_default=true whose callback returns false.
  // Reentrant arrival MUST evaluate synchronously and return false (no default suppression)!
  let sub_unhandled_ev = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: false },
      fn(_ev) {
        trace.push("run:legacy_false")
        false
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 2: subscribe_dom_event with prevent_default=true whose callback returns true.
  // Reentrant arrival MUST evaluate synchronously and return true (suppresses default action)!
  let sub_handled_ev = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: false },
      fn(_ev) {
        trace.push("run:legacy_true")
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 3: subscribe_dom_event with prevent_default=false whose callback returns true.
  // Reentrant arrival MUST NOT suppress default action and queues FIFO after outer exits!
  let sub_deferred_ev = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: false, passive: false },
      fn(_ev) {
        trace.push("run:deferred_non_pd")
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 4: subscribe_dom_handler with v1 EventHandler[String] (prevent_default=true)
  // Decodes only key=="Enter" -> Some("enter"), ignores key=="Tab" -> None!
  let key_handler : EventHandler[String] = {
    event_name: "keydown",
    options: { prevent_default: true, passive: false },
    decode: fn(ev) {
      match ev {
        Key(k) => if k.key == "Enter" { Some("enter") } else { None }
        _ => None
      }
    },
  }
  let sub_v1_handler = match
    inst.subscribe_dom_handler(target, false, key_handler, fn(msg) {
      trace.push("msg:" + msg)
    }) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 5: subscribe_dom_handler that will be aborted during outer before drain
  let cancel_handler : EventHandler[String] = {
    event_name: "keydown",
    options: { prevent_default: true, passive: false },
    decode: fn(_) { Some("should_be_suppressed") },
  }
  let sub_cancelled = match
    inst.subscribe_dom_handler(target, false, cancel_handler, fn(msg) {
      trace.push("msg:" + msg)
    }) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }
  abort_inner_cancel_ref.val = Some(sub_cancelled)

  // Listener 6 (outer): triggers reentrant events on Listeners 1..5 while updating!
  let sub_outer = match
    inst.subscribe_dom_event(
      target,
      "click",
      false,
      { prevent_default: true, passive: false },
      fn(_ev) {
        trace.push("enter:outer")
        let fire = fn(hlid : Int, label : String, json_payload : String) {
          let sid = match (adapter.to_host)(json_payload) {
            Ok(s) => s
            Err(e) => abort(e.format())
          }
          let cb = match host_cbs.get(hlid) {
            Some(f) => f
            None => abort("missing listener")
          }
          reentrant_prevent_results.push((label, cb(sid)))
        }
        // Reentrant subscribe_dom_event (prevent_default=true, returns false): MUST return false
        fire(1, "legacy_false", "{\"type\":\"keydown\",\"key\":\"a\"}")
        // Reentrant subscribe_dom_event (prevent_default=true, returns true): MUST return true
        fire(2, "legacy_true", "{\"type\":\"keydown\",\"key\":\"b\"}")
        // Reentrant subscribe_dom_event (prevent_default=false, returns true): MUST return false & queue FIFO
        fire(3, "deferred_non_pd", "{\"type\":\"keydown\",\"key\":\"c\"}")
        // Reentrant subscribe_dom_handler with Tab -> decode returns None -> MUST return false
        fire(4, "v1_none", "{\"type\":\"keydown\",\"key\":\"Tab\"}")
        // Reentrant subscribe_dom_handler with Enter -> decode returns Some("enter") -> MUST return true synchronously & queue delivery FIFO!
        fire(4, "v1_some", "{\"type\":\"keydown\",\"key\":\"Enter\"}")
        // Reentrant subscribe_dom_handler queued then aborted before outer exits -> suppressed on drain!
        fire(5, "v1_aborted", "{\"type\":\"keydown\",\"key\":\"x\"}")
        match abort_inner_cancel_ref.val {
          Some(h) => h.abort()
          None => ()
        }
        trace.push("exit:outer")
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  let outer_sid = match (adapter.to_host)("{\"type\":\"click\"}") {
    Ok(s) => s
    Err(e) => fail(e.format())
  }
  let outer_cb = match host_cbs.get(6) {
    Some(f) => f
    None => fail("missing outer listener")
  }
  assert_eq(outer_cb(outer_sid), true)

  // Synchronous prevent_default decisions computed accurately on reentrant arrival:
  assert_eq(
    reentrant_prevent_results,
    [
      ("legacy_false", false),
      ("legacy_true", true),
      ("deferred_non_pd", false),
      ("v1_none", false),
      ("v1_some", true),
      ("v1_aborted", true),
    ],
  )
  // Synchronous prevent_default callbacks ran in order; non-pd & v1_handler deliveries ran strictly FIFO AFTER outer exited, with aborted handler suppressed!
  assert_eq(
    trace,
    [
      "enter:outer",
      "run:legacy_false",
      "run:legacy_true",
      "exit:outer",
      "run:deferred_non_pd",
      "msg:enter",
    ],
  )

  sub_outer.abort()
  sub_unhandled_ev.abort()
  sub_handled_ev.abort()
  sub_deferred_ev.abort()
  sub_v1_handler.abort()
  inst.dispose()
}

///|
test "SWB2-002 Fable M6: ABI manifest SHA-256 digest words round-trip to 64-char hex digest" {
  assert_eq(wasm_bridge_abi_digest_sha256.length(), 64)
  let hex_digits = [
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e",
    "f",
  ]
  let rebuilt = StringBuilder(capacity=64)
  for wi = 0; wi < 8; wi = wi + 1 {
    let word = wasm_bridge_abi_digest_word(wi).reinterpret_as_uint()
    let mut shift = 28
    while shift >= 0 {
      let nib = ((word >> shift) & 0xFU).reinterpret_as_int()
      rebuilt.write_string(hex_digits[nib])
      shift -= 4
    }
  }
  assert_eq(rebuilt.to_string(), wasm_bridge_abi_digest_sha256)
  assert_eq(wasm_bridge_abi_digest_word(-1), 0)
  assert_eq(wasm_bridge_abi_digest_word(8), 0)
}

///|
test "V8 Astra M1 (SWB2-005): reentrant prevent_default=true evaluates synchronously at depth >= 64 while prevent_default=false stays FIFO-queued" {
  let sh = MockStringHost::new(2048)
  let adapter = sh.builtin_adapter()
  let host_cbs : Map[Int, (Int) -> Bool] = Map([])
  let mut next_hlid = 1
  let transport : WasmHostTransport = {
    ..WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 89 },
    el_add_event_listener: fn(_inst, _el, _ev_sid, _cap, _pas, cb) {
      let id = next_hlid
      next_hlid += 1
      host_cbs[id] = cb
      id
    },
    el_remove_event_listener: fn(_inst, hlid) { host_cbs.remove(hlid) },
  }
  let inst = match
    WasmBridgeInstance::create(WasmBridgeConfig::default(), adapter, transport) {
    Ok(b) => b
    Err(e) => fail(e.format())
  }
  let target = match inst.alloc_handle(DomElKind, Retained, 1) {
    Ok(t) => t
    Err(e) => fail(e.format())
  }

  let fire = fn(hlid : Int) -> Bool {
    let sid = match (adapter.to_host)("{\"type\":\"keydown\",\"key\":\"Enter\"}") {
      Ok(s) => s
      Err(_) => return false
    }
    match host_cbs.get(hlid) {
      Some(cb) => cb(sid)
      None => false
    }
  }

  let trace : Array[String] = []
  let depth_results : Array[(Int, Bool)] = []
  let mut current_nesting = 0
  let target_depth = 68

  // Listener 1: prevent_default=false -> MUST stay FIFO-queued even when fired at depth >= 65!
  let sub_fifo = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: false, passive: false },
      fn(_ev) {
        trace.push("fifo:non_pd")
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 2: prevent_default=true returning false -> MUST evaluate synchronously at depth >= 65 and return false!
  let sub_deep_false = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: false },
      fn(_ev) {
        trace.push("deep_pd_false")
        false
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Listener 3: recursive prevent_default=true listener nesting 68 levels deep!
  let mut deep_false_result = true
  let mut deep_fifo_result = true
  let sub_recursive = match
    inst.subscribe_dom_event(
      target,
      "keydown",
      false,
      { prevent_default: true, passive: false },
      fn(_ev) {
        let my_depth = current_nesting
        if my_depth < target_depth {
          current_nesting = my_depth + 1
          let res = fire(3)
          depth_results.push((my_depth + 1, res))
          if my_depth + 1 == 66 {
            // At depth >= 65, verify prevent_default=false stays FIFO-queued and prevent_default=true(false) stays sync!
            deep_fifo_result = fire(1)
            deep_false_result = fire(2)
            trace.push("after_deep_66")
          }
        }
        true
      },
    ) {
    Ok(h) => h
    Err(e) => fail(e.format())
  }

  // Fire outer dispatch (depth 0 -> recursively nests through depth 68)
  let outer_res = fire(3)
  assert_eq(outer_res, true)
  assert_eq(depth_results.length(), target_depth)
  // Every single nested depth (including 64, 65, 66, 67, 68) MUST have returned synchronous `true`!
  for pair in depth_results {
    assert_eq(pair.1, true)
  }
  assert_eq(deep_fifo_result, false)
  assert_eq(deep_false_result, false)
  // `deep_pd_false` ran synchronously BEFORE `after_deep_66`; `fifo:non_pd` ran strictly AFTER outer exited!
  assert_eq(trace, ["deep_pd_false", "after_deep_66", "fifo:non_pd"])

  sub_recursive.abort()
  sub_deep_false.abort()
  sub_fifo.abort()
  inst.dispose()
}
