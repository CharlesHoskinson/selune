///|
/// Tests for `ReplayLog` eviction-boundary snapshotting, `TestHarness` deterministic settle &
/// DOM interaction helpers, and opt-in untrusted-input `McpDevtoolsBridge` (`SWB-017`, `SWB-027`).

///|
#derive(Eq, Debug)
priv struct CounterModel {
  count : Int
  label : String
}

///|
priv enum CounterMsg {
  Inc(Int)
  SetLabel(String)
  KeyPressed(String)
  TriggerLoop
}

///|
fn encode_counter_model(m : CounterModel) -> String {
  "{\"count\":" +
  m.count.to_string() +
  ",\"label\":" +
  json_quote(m.label) +
  "}"
}

///|
fn decode_counter_msg(j : Json) -> Result[CounterMsg, String] {
  match j {
    Object(obj) =>
      match obj.get("tag") {
        Some(String("Inc")) =>
          match obj.get("by") {
            Some(Number(n, ..)) => Ok(Inc(n.to_int()))
            _ => Err("Inc requires numeric by")
          }
        Some(String("SetLabel")) =>
          match obj.get("value") {
            Some(String(s)) => Ok(SetLabel(s))
            _ => Err("SetLabel requires string value")
          }
        Some(String("TriggerLoop")) => Ok(TriggerLoop)
        Some(String(other)) => Err("unknown msg tag: " + other)
        _ => Err("missing msg tag")
      }
    _ => Err("payload must be JSON object")
  }
}

///|
test "SWB-027 ReplayLog enforces 1..=1024 domain and snapshots base_model across ring eviction" {
  // Invalid capacities fail explicitly with OutOfRange instead of silent truncation
  let bad0 : Result[ReplayLog[Int, Int], ReplayError] = ReplayLog::new(
    0,
    capacity=0,
  )
  match bad0 {
    Err(OutOfRange(_)) => ()
    _ => fail("expected OutOfRange for capacity 0")
  }
  let bad_neg : Result[ReplayLog[Int, Int], ReplayError] = ReplayLog::new(
    0,
    capacity=-5,
  )
  match bad_neg {
    Err(OutOfRange(_)) => ()
    _ => fail("expected OutOfRange for negative capacity")
  }
  let bad_big : Result[ReplayLog[Int, Int], ReplayError] = ReplayLog::new(
    0,
    capacity=1025,
  )
  match bad_big {
    Err(OutOfRange(_)) => ()
    _ => fail("expected OutOfRange for capacity 1025")
  }
  let log : ReplayLog[Int, Int] = match ReplayLog::new(10, capacity=3) {
    Ok(l) => l
    Err(_) => fail("valid capacity 3 must succeed")
  }
  let apply = fn(m : Int, delta : Int) -> Int { m + delta }
  // Record [m1=+1, m2=+2, m3=+4, m4=+8] -> m1 evicted!
  assert_eq(log.record(1, apply), false)
  assert_eq(log.record(2, apply), false)
  assert_eq(log.record(4, apply), false)
  assert_eq(log.count(), 3)
  assert_eq(log.head(), 0)
  assert_eq(log.evicted_count(), 0)
  assert_eq(log.base_model(), 10)
  // 4th message evicts m1 (+1), advancing base_model from 10 -> 11
  assert_eq(log.record(8, apply), true)
  assert_eq(log.count(), 3)
  assert_eq(log.head(), 1)
  assert_eq(log.evicted_count(), 1)
  assert_eq(log.base_model(), 11)
  assert_eq(log.retained_messages(), [2, 4, 8])
  // Cursor 0 yields post-m1 baseline; 1..3 reconstruct post-m2..m4 deterministically
  assert_eq(log.reconstruct_at(0, apply), Ok(11))
  assert_eq(log.reconstruct_at(1, apply), Ok(13))
  assert_eq(log.reconstruct_at(2, apply), Ok(17))
  assert_eq(log.reconstruct_at(3, apply), Ok(25))
  // Wrap full circle (evict m2 and m3 as well)
  assert_eq(log.record(16, apply), true)
  assert_eq(log.head(), 2)
  assert_eq(log.base_model(), 13)
  assert_eq(log.record(32, apply), true)
  assert_eq(log.head(), 0)
  assert_eq(log.base_model(), 17)
  assert_eq(log.reconstruct_at(0, apply), Ok(17))
  assert_eq(log.reconstruct_at(3, apply), Ok(73))
  // Out-of-bounds cursor fails explicitly
  match log.seek(-1) {
    Err(OutOfRange(_)) => ()
    _ => fail("negative cursor must fail")
  }
  match log.seek(4) {
    Err(OutOfRange(_)) => ()
    _ => fail("cursor > count must fail")
  }
}

///|
test "SWB-017 SWB-027 TestHarness click/input/keydown, eviction time-travel with effects suppressed, and SettleLimitExceeded" {
  let effect_runs = Ref(0)
  let update = fn(
    m : CounterModel,
    msg : CounterMsg,
  ) -> (CounterModel, Array[Command[CounterMsg]]) {
    match msg {
      Inc(by) =>
        (
          { ..m, count: m.count + by },
          [
            Command::perform("audit", Concurrent, fn(_done) {
              effect_runs.val += 1
              AbortHandle::noop()
            }),
          ],
        )
      SetLabel(s) => ({ ..m, label: s }, [])
      KeyPressed(k) => ({ ..m, label: "key:" + k }, [])
      TriggerLoop =>
        (
          { ..m, count: m.count + 1 },
          [
            Command::perform("loop", Concurrent, fn(done) {
              done(TriggerLoop)
              AbortHandle::noop()
            }),
          ],
        )
    }
  }
  let view = fn(m : CounterModel) -> VNode[CounterMsg] {
    vel(
      "section",
      attrs=[("id", "app"), ("data-role", "counter")],
      children=[
        vel(
          "button",
          attrs=[("id", "inc-btn"), ("data-action", "inc")],
          ref_id=Some("inc-btn"),
          handlers=[on_event("click", fn(_) { Some(Inc(1)) })],
          children=[vtext("Count: " + m.count.to_string())],
        ),
        vel(
          "input",
          attrs=[("id", "label-input"), ("type", "text")],
          props=[StrProp("value", m.label)],
          handlers=[
            on_event("input", fn(ev) {
              match ev {
                Input(p) => Some(SetLabel(p.value))
                _ => None
              }
            }),
            on_event("keydown", fn(ev) {
              match ev {
                Key(kp) => Some(KeyPressed(kp.key))
                _ => None
              }
            }),
          ],
        ),
      ],
    )
  }
  let h : TestHarness[CounterModel, CounterMsg] = match
    TestHarness::mount({ count: 0, label: "init" }, update, view, log_capacity=3) {
    Ok(harness) => harness
    Err(_) => fail("mount failed")
  }
  // Query by id and by attr
  let btn = match h.query_by_id("inc-btn") {
    Some(n) => n
    None => fail("inc-btn not found")
  }
  let inp = match h.query_by_id("label-input") {
    Some(n) => n
    None => fail("label-input not found")
  }
  assert_eq(h.query_by_attr("data-action", "inc").length(), 1)
  // Fire 4 clicks -> log capacity 3 evicts click #1 (post-click1 baseline = count 1)
  for _i = 0; _i < 4; _i = _i + 1 {
    match h.click(btn) {
      Ok(_) => ()
      Err(e) => fail("click failed: " + e)
    }
  }
  assert_eq(h.model().count, 4)
  assert_eq(effect_runs.val, 4)
  assert_eq(h.replay_log().evicted_count(), 1)
  assert_eq(h.replay_log().count(), 3)
  // Seek to cursor 0 (eviction baseline = count 1), cursor 1 (= count 2), cursor 3 (= count 4)
  // Effects MUST remain strictly suppressed during replay (effect_runs stays 4!)
  assert_eq(h.seek_time_travel(0), Ok({ count: 1, label: "init" }))
  assert_eq(h.model().count, 1)
  assert_eq(h.render_html().contains("Count: 1"), true)
  assert_eq(effect_runs.val, 4)
  assert_eq(h.seek_time_travel(1), Ok({ count: 2, label: "init" }))
  assert_eq(h.render_html().contains("Count: 2"), true)
  assert_eq(effect_runs.val, 4)
  assert_eq(h.seek_time_travel(3), Ok({ count: 4, label: "init" }))
  assert_eq(h.render_html().contains("Count: 4"), true)
  assert_eq(effect_runs.val, 4)
  // Input and keydown helpers work deterministically
  match h.input(inp, "selune") {
    Ok(_) => ()
    Err(e) => fail("input failed: " + e)
  }
  assert_eq(h.model().label, "selune")
  match h.keydown(inp, "Enter") {
    Ok(_) => ()
    Err(e) => fail("keydown failed: " + e)
  }
  assert_eq(h.model().label, "key:Enter")
  // Verify bundled mock ports are live
  assert_eq(ClockPort::now_ms(h.clock()), 0.0)
  assert_eq(h.raf().now_ms(), 0.0)
  assert_eq(h.storage().active_rev(), 0)
  assert_eq(h.audio().is_unlocked(), false)
  // Runaway command loop terminates cleanly with typed SettleLimitExceeded
  h.runtime().dispatch(TriggerLoop)
  assert_eq(h.settle(max_steps=32), Err(SettleLimitExceeded(max_steps=32)))
  match h.dispatch_and_settle(TriggerLoop, max_steps=8) {
    Err(msg) => assert_eq(msg, "SettleLimitExceeded(max_steps=8)")
    Ok(_) => fail("expected SettleLimitExceeded error")
  }
}

///|
test "SWB-017 SWB-027 McpDevtoolsBridge disabled by default and rejects untrusted payloads safely" {
  let update = fn(
    m : CounterModel,
    msg : CounterMsg,
  ) -> (CounterModel, Array[Command[CounterMsg]]) {
    match msg {
      Inc(by) => ({ ..m, count: m.count + by }, [Command::focus("inc-btn")])
      SetLabel(s) => ({ ..m, label: s }, [])
      KeyPressed(k) => ({ ..m, label: k }, [])
      TriggerLoop =>
        (
          { ..m, count: m.count + 1 },
          [
            Command::perform("loop", Concurrent, fn(done) {
              done(TriggerLoop)
              AbortHandle::noop()
            }),
          ],
        )
    }
  }
  let view = fn(m : CounterModel) -> VNode[CounterMsg] {
    vel(
      "button",
      attrs=[("id", "inc-btn")],
      ref_id=Some("inc-btn"),
      children=[vtext(m.label + ":" + m.count.to_string())],
    )
  }
  let h : TestHarness[CounterModel, CounterMsg] = match
    TestHarness::mount({ count: 0, label: "ok" }, update, view, log_capacity=64) {
    Ok(harness) => harness
    Err(_) => fail("mount failed")
  }
  // 1. Default bridge is DISABLED and refuses both snapshot and inbound requests
  let default_bridge = McpDevtoolsBridge::new()
  assert_eq(default_bridge.is_enabled(), false)
  assert_eq(
    default_bridge.snapshot_json(h, encode_counter_model),
    Err(Disabled),
  )
  assert_eq(
    default_bridge.handle_mcp_request(
      h,
      "{\"action\":\"dispatch\",\"payload\":{\"tag\":\"Inc\",\"by\":1}}",
      decode_counter_msg,
      encode_counter_model,
    ),
    Err(Disabled),
  )
  assert_eq(h.model().count, 0)
  // 2. Explicitly enabled bridge with auth token and bounded size
  let bridge = McpDevtoolsBridge::new(
    enabled=true,
    max_payload_bytes=256,
    auth_token=Some("sec-42"),
  )
  // Rejects missing/wrong token without mutating state
  match
    bridge.handle_mcp_request(
      h,
      "{\"action\":\"snapshot\"}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(Unauthorized(_)) => ()
    _ => fail("missing token must be Unauthorized")
  }
  // Rejects oversized payload
  let huge = StringBuilder()
  huge.write_string("{\"token\":\"sec-42\",\"action\":\"snapshot\",\"pad\":\"")
  for _i = 0; _i < 300; _i = _i + 1 {
    huge.write_char('x')
  }
  huge.write_string("\"}")
  match
    bridge.handle_mcp_request(
      h,
      huge.to_string(),
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(PayloadTooLarge(..)) => ()
    _ => fail("oversized payload must fail")
  }
  // Rejects malformed JSON without panicking
  match
    bridge.handle_mcp_request(
      h,
      "{bad json!!!",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(MalformedJson(_)) => ()
    _ => fail("malformed JSON must return MalformedJson")
  }
  // Rejects unknown action
  assert_eq(
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"eval_js\"}",
      decode_counter_msg,
      encode_counter_model,
    ),
    Err(UnknownAction("eval_js")),
  )
  // Rejects unknown message tag without mutating state
  match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"dispatch\",\"payload\":{\"tag\":\"DropDatabase\"}}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(InvalidMessage(_)) => ()
    _ => fail("unknown msg tag must return InvalidMessage")
  }
  assert_eq(h.model().count, 0)
  // Valid dispatch succeeds, settles, focuses button, and returns valid selune-web-devtools/1 JSON
  let snap1 = match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"schema\":\"selune-web-devtools/1\",\"action\":\"dispatch\",\"payload\":{\"tag\":\"Inc\",\"by\":3}}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Ok(s) => s
    Err(_) => fail("valid dispatch failed")
  }
  assert_eq(h.model().count, 3)
  assert_eq(snap1.contains("\"schema\":\"selune-web-devtools/1\""), true)
  assert_eq(snap1.contains("\"cursor\":1,\"count\":1,\"head\":0"), true)
  assert_eq(snap1.contains("\"focused_id\":\"inc-btn\""), true)
  assert_eq(snap1.contains("\"modal_depth\":0"), true)
  // Parse emitted snapshot back as valid JSON
  let parsed_snap = try @json.parse(snap1) catch {
    e => fail("snapshot JSON invalid: " + e.to_string())
  }
  match parsed_snap {
    Object(m) => {
      assert_eq(m.get("schema"), Some(Json::string("selune-web-devtools/1")))
      assert_eq(m.get("focused_id"), Some(Json::string("inc-btn")))
    }
    _ => fail("snapshot must parse as JSON object")
  }
  // Seek via MCP works and rejects out-of-range / fractional cursors
  let snap_seek = match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"seek\",\"cursor\":0}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Ok(s) => s
    Err(_) => fail("valid seek failed")
  }
  assert_eq(snap_seek.contains("\"cursor\":0"), true)
  assert_eq(h.model().count, 0)
  match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"seek\",\"cursor\":1.5}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(InvalidCursor(_)) => ()
    _ => fail("fractional cursor must fail")
  }
  // Dispatch while rewound at a historical cursor (cursor=0 < count=1) MUST be rejected!
  match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"dispatch\",\"payload\":{\"tag\":\"Inc\",\"by\":1}}",
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(SettleFailed(msg)) =>
      assert_eq(msg, "HistoricalCursorReadOnly(cursor=0,count=1)")
    _ => fail("dispatch from historical cursor must fail with HistoricalCursorReadOnly")
  }
  assert_eq(h.model().count, 0)
  assert_eq(h.replay_log().count(), 1)
  // Multibyte UTF-8 payload exceeding max_payload_bytes (even when UTF-16 length < max) is rejected!
  let small_bridge = McpDevtoolsBridge::new(
    enabled=true,
    max_payload_bytes=64,
    auth_token=Some("sec-42"),
  )
  // 20 x "🌍" = 40 UTF-16 code units, 80 UTF-8 bytes (> 64 bytes!)
  let emoji_buf = StringBuilder()
  emoji_buf.write_string("{\"token\":\"sec-42\",\"action\":\"")
  for _i = 0; _i < 12; _i = _i + 1 {
    emoji_buf.write_string("🌍")
  }
  emoji_buf.write_string("\"}")
  let multibyte_req = emoji_buf.to_string()
  assert_eq(multibyte_req.length() < 64, true)
  assert_eq(utf8_byte_len(multibyte_req) > 64, true)
  match
    small_bridge.handle_mcp_request(
      h,
      multibyte_req,
      decode_counter_msg,
      encode_counter_model,
    ) {
    Err(PayloadTooLarge(size~, max_bytes=64)) =>
      assert_eq(size, utf8_byte_len(multibyte_req))
    _ => fail("multibyte UTF-8 payload exceeding byte limit must fail with PayloadTooLarge")
  }
  // Explicitly truncating history to cursor allows branching consistently, and runaway loop hits SettleLimitExceeded
  assert_eq(h.truncate_to_cursor(), 1)
  assert_eq(h.replay_log().count(), 0)
  assert_eq(h.replay_log().cursor(), 0)
  match
    bridge.handle_mcp_request(
      h,
      "{\"token\":\"sec-42\",\"action\":\"dispatch\",\"payload\":{\"tag\":\"TriggerLoop\"}}",
      decode_counter_msg,
      encode_counter_model,
      max_steps=8,
    ) {
    Err(SettleFailed(msg)) => assert_eq(msg, "SettleLimitExceeded(max_steps=8)")
    _ => fail("runaway loop via MCP must return SettleFailed")
  }
}

///|
test "A13 historical cursor branching truncation enforced at common ReplayLog::record, runtime dispatch, and effect completion boundaries" {
  let update_pure = fn(m : Int, delta : Int) -> Int { m + delta }
  // 1. Direct ReplayLog: record 1, 2 -> seek(1) -> record(4) MUST reconstruct 5 (NEVER 7!)
  let log = match ReplayLog::new(0, capacity=16) {
    Ok(l) => l
    Err(_) => fail("replay log new")
  }
  ignore(log.record(1, update_pure))
  ignore(log.record(2, update_pure))
  assert_eq(log.reconstruct_at(2, update_pure), Ok(3))
  assert_eq(log.seek(1), Ok(1))
  ignore(log.record(4, update_pure))
  assert_eq(log.count(), 2)
  assert_eq(log.cursor(), 2)
  assert_eq(log.reconstruct_at(2, update_pure), Ok(5))

  // 2. Exposed TestHarness::runtime().dispatch + effect completion after seek_time_travel(1)
  let pending_done : Ref[((Int) -> Unit)?] = Ref(None)
  let update = fn(m : Int, delta : Int) -> (Int, Array[Command[Int]]) {
    if delta == 1 {
      (
        m + 1,
        [
          Command::perform("eff", Concurrent, fn(done) {
            pending_done.val = Some(done)
            AbortHandle::noop()
          }),
        ],
      )
    } else {
      (m + delta, [])
    }
  }
  let view = fn(m : Int) -> VNode[Int] {
    vel("div", children=[vtext(m.to_string())])
  }
  let h1 = match TestHarness::mount(0, update, view, log_capacity=16) {
    Ok(h) => h
    Err(_) => fail("mount h1")
  }
  assert_eq(h1.dispatch_and_settle(1), Ok(1))
  assert_eq(h1.dispatch_and_settle(2), Ok(1))
  assert_eq(h1.model(), 3)
  assert_eq(h1.seek_time_travel(1), Ok(1))
  assert_eq(h1.model(), 1)
  // Direct runtime dispatch bypasses harness guard -> recording callback MUST truncate future `2`!
  h1.runtime().dispatch(4)
  assert_eq(h1.runtime().flush(), Ok(1))
  assert_eq(h1.model(), 5)
  assert_eq(h1.replay_log().count(), 2)
  assert_eq(h1.replay_log().cursor(), 2)
  assert_eq(h1.replay_log().reconstruct_at(2, update_pure), Ok(5))

  // 3. Async effect completion firing after seek_time_travel(1) MUST also truncate cleanly to 5!
  let h2 = match TestHarness::mount(0, update, view, log_capacity=16) {
    Ok(h) => h
    Err(_) => fail("mount h2")
  }
  pending_done.val = None
  assert_eq(h2.dispatch_and_settle(1), Ok(1))
  assert_eq(h2.dispatch_and_settle(2), Ok(1))
  assert_eq(h2.seek_time_travel(1), Ok(1))
  match pending_done.val {
    Some(done) => done(4)
    None => fail("expected pending effect callback")
  }
  assert_eq(h2.settle(), Ok(1))
  assert_eq(h2.model(), 5)
  assert_eq(h2.replay_log().count(), 2)
  assert_eq(h2.replay_log().reconstruct_at(2, update_pure), Ok(5))
  // Fable Low #2: even direct `harness.replay_log().seek(...)` keeps harness runtime model synced!
  assert_eq(h2.replay_log().seek(1), Ok(1))
  assert_eq(h2.model(), 1)
  assert_eq(h2.seek_time_travel(2), Ok(5))
  assert_eq(h2.model(), 5)
}

///|
test "F-15 McpDevtoolsBridge honors byte limits below 64 and rejects negative config explicitly" {
  let h : TestHarness[CounterModel, CounterMsg] = match
    TestHarness::mount(
      { count: 0, label: "ok" },
      fn(m, _msg) { (m, []) },
      fn(m) { vel("div", children=[vtext(m.label)]) },
    ) {
    Ok(harness) => harness
    Err(_) => fail("mount")
  }
  // Caller cap of 20 bytes MUST NOT be silently raised to 64!
  let tiny = McpDevtoolsBridge::new(enabled=true, max_payload_bytes=20)
  assert_eq(tiny.max_payload_bytes(), 20)
  let req = "{\"action\":\"snapshot\"}" // 21 UTF-8 bytes > 20!
  assert_eq(utf8_byte_len(req), 21)
  assert_eq(
    tiny.handle_mcp_request(h, req, decode_counter_msg, encode_counter_model),
    Err(PayloadTooLarge(size=21, max_bytes=20)),
  )
  // Exact boundary (21 bytes with cap 21) succeeds!
  let exact21 = McpDevtoolsBridge::new(enabled=true, max_payload_bytes=21)
  assert_eq(
    exact21.handle_mcp_request(h, req, decode_counter_msg, encode_counter_model)
    is Ok(_),
    true,
  )
  // Negative cap is rejected explicitly as InvalidConfig
  match McpDevtoolsBridge::try_new(enabled=true, max_payload_bytes=-1) {
    Err(InvalidConfig(_)) => ()
    _ => fail("expected InvalidConfig for negative max_payload_bytes")
  }
  let bad = McpDevtoolsBridge::new(enabled=true, max_payload_bytes=-5)
  match bad.handle_mcp_request(h, req, decode_counter_msg, encode_counter_model) {
    Err(InvalidConfig(_)) => ()
    _ => fail("expected InvalidConfig on negative bridge cap")
  }
}

///|
test "F-04 direct ReplayLog::seek surfaces sync/render failure as Err and preserves cursor, model, and view" {
  let fail_at_one = Ref(false)
  let update = fn(m : Int, delta : Int) -> (Int, Array[Command[Int]]) {
    (m + delta, [])
  }
  let view = fn(m : Int) -> VNode[Int] {
    if m == 1 && fail_at_one.val {
      vel("div", children=[
        vel("span", key=Some("dup"), children=[vtext("a")]),
        vel("span", key=Some("dup"), children=[vtext("b")]),
      ])
    } else {
      vel("div", children=[vtext("m=" + m.to_string())])
    }
  }
  let h = match TestHarness::mount(0, update, view, log_capacity=16) {
    Ok(harness) => harness
    Err(_) => fail("mount failed")
  }
  assert_eq(h.dispatch_and_settle(1), Ok(1))
  assert_eq(h.dispatch_and_settle(1), Ok(1))
  assert_eq(h.model(), 2)
  assert_eq(h.replay_log().cursor(), 2)
  let read_rendered_text = fn() -> String {
    match Host::children_of(h.host(), h.root_node()) {
      Ok(top) =>
        if top.length() == 1 {
          match Host::children_of(h.host(), top[0]) {
            Ok(kids) =>
              if kids.length() == 1 {
                match Host::get_text(h.host(), kids[0]) {
                  Ok(t) => t
                  Err(_) => ""
                }
              } else {
                ""
              }
            Err(_) => ""
          }
        } else {
          ""
        }
      Err(_) => ""
    }
  }
  assert_eq(read_rendered_text(), "m=2")

  // Arm render failure when seeking back to model=1:
  // direct ReplayLog::seek(1) MUST surface Err(HostFailure(...)), NOT return Ok(1)
  // with an advanced/diverged cursor and stale view!
  fail_at_one.val = true
  assert_eq(
    h.replay_log().seek(1),
    Err(HostFailure(DuplicateSiblingKey("dup"))),
  )
  assert_eq(h.replay_log().cursor(), 2)
  assert_eq(h.model(), 2)
  assert_eq(read_rendered_text(), "m=2")
  assert_eq(h.runtime().is_flushing(), false)

  // Canonical TestHarness::seek_time_travel(1) also surfaces Err and rolls back cursor/model!
  assert_eq(
    h.seek_time_travel(1),
    Err(HostFailure(DuplicateSiblingKey("dup"))),
  )
  assert_eq(h.replay_log().cursor(), 2)
  assert_eq(h.model(), 2)
  assert_eq(read_rendered_text(), "m=2")

  // Once the render fault clears, direct ReplayLog::seek(1) succeeds and syncs view to "m=1"!
  fail_at_one.val = false
  assert_eq(h.replay_log().seek(1), Ok(1))
  assert_eq(h.replay_log().cursor(), 1)
  assert_eq(h.model(), 1)
  assert_eq(read_rendered_text(), "m=1")
}

///|
test "F-04 mid-mutation seek failure immediately restores live DOM from committed model with zero extra flushes" {
  let fail_mid_mutation = Ref(false)
  let update = fn(m : Int, delta : Int) -> (Int, Array[Command[Int]]) {
    (m + delta, [])
  }
  let view = fn(m : Int) -> VNode[Int] {
    let stage = if m == 1 && fail_mid_mutation.val {
      "target"
    } else {
      "origin-" + m.to_string()
    }
    let file_val = if m == 1 && fail_mid_mutation.val {
      "C:\\fakepath\\bad.txt"
    } else {
      ""
    }
    vel("div", attrs=[("data-stage", stage)], children=[
      vel(
        "input",
        attrs=[("type", "file")],
        props=[StrProp("value", file_val)],
      ),
    ])
  }
  let h = match TestHarness::mount(0, update, view, log_capacity=16) {
    Ok(harness) => harness
    Err(_) => fail("mount mid-mutation harness failed")
  }
  assert_eq(h.dispatch_and_settle(1), Ok(1))
  assert_eq(h.dispatch_and_settle(1), Ok(1))
  assert_eq(h.model(), 2)
  assert_eq(h.replay_log().cursor(), 2)

  let read_stage_and_val = fn() -> (String?, String) {
    match Host::children_of(h.host(), h.root_node()) {
      Ok(top) =>
        if top.length() == 1 {
          let div_id = top[0]
          let stage = match Host::get_attr(h.host(), div_id, "data-stage") {
            Ok(v) => v
            Err(_) => None
          }
          let val = match Host::children_of(h.host(), div_id) {
            Ok(kids) =>
              if kids.length() == 1 {
                match Host::get_property_str(h.host(), kids[0], "value") {
                  Ok(v) => v
                  Err(_) => "ERR"
                }
              } else {
                "NO_KID"
              }
            Err(_) => "ERR_KIDS"
          }
          (stage, val)
        } else {
          (None, "NO_TOP")
        }
      Err(_) => (None, "ERR_TOP")
    }
  }
  assert_eq(read_stage_and_val(), (Some("origin-2"), ""))

  // Arm mid-mutation failure: patching updates `data-stage="target"` FIRST, then fails
  // on `<input type="file" value="C:\\fakepath\\bad.txt">`.
  // Direct ReplayLog::seek(1) MUST return Err, roll back cursor, keep model=2,
  // AND immediately restore live DOM `data-stage="origin-2"` with ZERO extra flush calls!
  fail_mid_mutation.val = true
  assert_eq(
    h.replay_log().seek(1),
    Err(HostFailure(DomMutationFailed("set_property_str"))),
  )
  assert_eq(h.replay_log().cursor(), 2)
  assert_eq(h.model(), 2)
  assert_eq(h.runtime().is_flushing(), false)
  assert_eq(read_stage_and_val(), (Some("origin-2"), ""))

  // Canonical TestHarness::seek_time_travel(1) also immediately restores live DOM!
  assert_eq(
    h.seek_time_travel(1),
    Err(HostFailure(DomMutationFailed("set_property_str"))),
  )
  assert_eq(h.replay_log().cursor(), 2)
  assert_eq(h.model(), 2)
  assert_eq(h.runtime().is_flushing(), false)
  assert_eq(read_stage_and_val(), (Some("origin-2"), ""))

  // After clearing the fault, direct ReplayLog::seek(1) succeeds cleanly!
  fail_mid_mutation.val = false
  assert_eq(h.replay_log().seek(1), Ok(1))
  assert_eq(h.replay_log().cursor(), 1)
  assert_eq(h.model(), 1)
  assert_eq(read_stage_and_val(), (Some("origin-1"), ""))
}
