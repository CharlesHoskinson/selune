///|
/// Jenevelle v2 live browser acceptance harness (`hoskinson/jenevelle/browser_e2e`).
/// Runs alongside untouched v1 `main.mbt` (12/12 v1 suites preserved) and exposes
/// target-independent ESM entrypoints (0-byte `.mbti` diff across `native`, `js`,
/// `wasm-gc`) driven by `browser_e2e/run_v2_e2e.mjs` in live strict-CSP Chromium:
/// - Wasm-GC bridge handle ownership / retirement / abort contract (`SWB2-004`–`005`)
/// - Live HTTP, WebSocket, and Fetch SSE ports (`SWB2-007`–`015`)
/// - Live pure-TEA `QueryCache` over `BrowserHttpPort` (`SWB2-016`–`023`)
/// - Live transactional `IndexedDB`, 8 MiB offline binary persistence, two-tab
///   reconciliation, Web Locks, and SHA-256 backup/restore (`SWB2-024`–`030`).

///|
let v2_async_results : Map[String, String] = Map([])

///|
let v2_lock_held : Ref[Bool] = Ref(false)

///|
let v2_lock_release_fn : Ref[(() -> Unit)?] = Ref(None)

///|
#export_name("v2_poll_result")
pub fn v2_poll_result(slot : String) -> String {
  match v2_async_results.get(slot) {
    Some(s) => s
    None => ""
  }
}

///|
fn v2_clear_slot(slot : String) -> Unit {
  v2_async_results.remove(slot)
}

///|
fn v2_store_slot(slot : String, res : String) -> Unit {
  v2_async_results.set(slot, res)
}

///|
fn v2_json_result(ok : Bool, details : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(ok))
  for pair in details {
    m.set(pair.0, pair.1)
  }
  Json::object(m).stringify()
}

///|
fn v2_make_deterministic_bytes(size : Int, seed : Int) -> Bytes {
  Bytes::makei(size, fn(i) {
    let v = (i * 31 + (i >> 8) * 17 + (i >> 16) * 7 + seed) & 0xff
    v.to_byte()
  })
}

///|
/// Suite 1 helper: verifies `WasmBridgeInstance` handle ownership, double-release
/// idempotency, stale & foreign handle rejection, generation retirement at limit
/// via `@proofs.advance_dom_slot_generation`, `AbortHandle` listener cancellation
/// & late callback suppression, and deterministic `dispose()` zero counts.
#export_name("v2_wasm_bridge_contract_check")
pub fn v2_wasm_bridge_contract_check() -> String {
  let cfg : @web.WasmBridgeConfig = {
    ..@web.WasmBridgeConfig::default(),
    generation_limit: 2,
  }
  let captured_cb : Ref[((Int) -> Bool)?] = Ref(None)
  let removed_listeners : Ref[Int] = Ref(0)
  let released_refs : Ref[Int] = Ref(0)
  let tr1 : @web.WasmHostTransport = {
    ..@web.WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 101 },
    handle_release: fn(_, _) { released_refs.val += 1 },
    el_add_event_listener: fn(_, _, _, _, _, cb) {
      captured_cb.val = Some(cb)
      77
    },
    el_remove_event_listener: fn(_, _) { removed_listeners.val += 1 },
  }
  let tr2 : @web.WasmHostTransport = {
    ..@web.WasmHostTransport::noop(),
    bridge_handshake: fn(_, _) { 202 },
  }
  let adapter = @web.make_js_builtin_string_adapter(
    fn(_) { 1 },
    fn(sid) { if sid == 99 { "{\"kind\":\"click\"}" } else { "" } },
  )
  let b1 = match @web.WasmBridgeInstance::create(cfg, adapter, tr1) {
    Ok(b) => b
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  let b2 = match @web.WasmBridgeInstance::create(cfg, adapter, tr2) {
    Ok(b) => b
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  let tok1 = match b1.alloc_handle(DomElKind, Retained, 5001) {
    Ok(t) => t
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  let tok_foreign = match b2.alloc_handle(DomElKind, Retained, 6001) {
    Ok(t) => t
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  // Foreign handle rejected on resolve and release.
  let foreign_rejected = match b1.resolve_handle(tok_foreign, DomElKind) {
    Err(ForeignInstanceHandle(..)) =>
      match b1.release_handle(tok_foreign) {
        Err(ForeignInstanceHandle(..)) => true
        _ => false
      }
    _ => false
  }
  // Listener registration, abort, and late callback suppression.
  let callback_hits : Ref[Int] = Ref(0)
  let sub = match
    b1.subscribe_dom_event(
      tok1,
      "click",
      false,
      { prevent_default: false, passive: false },
      fn(_) {
        callback_hits.val += 1
        true
      },
    ) {
    Ok(h) => h
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  let live_before_abort = b1.live_listener_count()
  match captured_cb.val {
    Some(cb) => ignore(cb(99))
    None => ()
  }
  let hits_active = callback_hits.val
  sub.abort()
  let live_after_abort = b1.live_listener_count()
  // Late host callback after abort MUST be suppressed!
  match captured_cb.val {
    Some(cb) => ignore(cb(99))
    None => ()
  }
  let hits_after_abort = callback_hits.val

  // First release advances generation 1 -> 2; double release is idempotent Ok(false).
  let first_rel = match b1.release_handle(tok1) {
    Ok(true) => true
    _ => false
  }
  let double_rel = match b1.release_handle(tok1) {
    Ok(false) => true
    _ => false
  }
  // Re-allocating reuses slot 1 at generation 2; stale tok1 is rejected.
  let tok1_gen2 = match b1.alloc_handle(DomElKind, Retained, 5002) {
    Ok(t) => t
    Err(e) =>
      return v2_json_result(false, [("error", Json::string(@debug.to_string(e)))])
  }
  let stale_rejected = match b1.resolve_handle(tok1, DomElKind) {
    Err(StaleHandle(..)) => true
    _ => false
  }
  // Releasing at generation == limit (2) retires slot permanently.
  let second_rel = match b1.release_handle(tok1_gen2) {
    Ok(true) => true
    _ => false
  }
  let slot_retired = b1.is_slot_retired(tok1_gen2.slot) &&
    b1.retired_slot_count() == 1

  // Allocate another live handle and verify dispose() zeroes all counts.
  ignore(b1.alloc_handle(DomElKind, Retained, 5003))
  b1.dispose()
  b2.dispose()
  let disposed_zero = b1.is_disposed() &&
    b1.live_handle_count() == 0 &&
    b1.live_listener_count() == 0 &&
    b1.live_async_count() == 0

  let all_ok = foreign_rejected &&
    live_before_abort == 1 &&
    hits_active == 1 &&
    live_after_abort == 0 &&
    removed_listeners.val == 1 &&
    hits_after_abort == 1 &&
    first_rel &&
    double_rel &&
    tok1_gen2.slot == tok1.slot &&
    tok1_gen2.generation == 2 &&
    stale_rejected &&
    second_rel &&
    slot_retired &&
    disposed_zero
  v2_json_result(all_ok, [
    ("foreign_rejected", Json::boolean(foreign_rejected)),
    ("hits_active", Json::number(hits_active.to_double())),
    ("hits_after_abort", Json::number(hits_after_abort.to_double())),
    ("first_rel", Json::boolean(first_rel)),
    ("double_rel", Json::boolean(double_rel)),
    ("stale_rejected", Json::boolean(stale_rejected)),
    ("slot_retired", Json::boolean(slot_retired)),
    ("disposed_zero", Json::boolean(disposed_zero)),
  ])
}

///|
/// Suite 2A: Live browser `BrowserHttpPort` suite (`SWB2-007`–`011`).
/// Exercises JSON/text/bytes codecs, HttpStatus/CodecError/TransportError distinction,
/// live cancel & deadline abort, replayable GET retry vs non-replayable POST no-retry,
/// cross-origin credential/forbidden-header/redirect policy denials, Fetch download
/// progress, and policy-gated same-origin XHR upload progress.
pub fn v2_run_http_suite(
  origin : String,
  alt_origin : String,
  on_done : (String) -> Unit,
) -> Unit {
  let policy_fetch = @net.OriginPolicy::strict(
    origin,
    allowed_origins=[origin, alt_origin],
    credentialed_origins=[],
    allow_insecure_http=true,
    allow_insecure_ws=true,
    redirect_policy=Deny,
    allow_xhr_upload_adapter=false,
    connect_src_origins=[origin, alt_origin],
  )
  let policy_xhr = @net.OriginPolicy::strict(
    origin,
    allowed_origins=[origin],
    credentialed_origins=[],
    allow_insecure_http=true,
    allow_insecure_ws=true,
    redirect_policy=AllowBrowserManaged,
    allow_xhr_upload_adapter=true,
    connect_src_origins=[origin],
  )
  let http_fetch = @net.BrowserHttpPort::new(policy_fetch, jitter_seed=11)
  let http_xhr = @net.BrowserHttpPort::new(policy_xhr, jitter_seed=13)
  let checks : Array[(String, Bool)] = []
  let notes : Array[String] = []

  let finish = fn() {
    let mut all_ok = true
    let fields : Array[(String, Json)] = []
    for c in checks {
      if !c.1 {
        all_ok = false
      }
      fields.push((c.0, Json::boolean(c.1)))
    }
    let note_arr : Array[Json] = []
    for n in notes {
      note_arr.push(Json::string(n))
    }
    fields.push(("notes", Json::array(note_arr)))
    on_done(v2_json_result(all_ok, fields))
  }

  // Step 15: Policy-gated XHR upload progress (allowed on same-origin when enabled).
  let step15 = fn() {
    let payload = v2_make_deterministic_bytes(16384, 7)
    let up_events : Ref[Int] = Ref(0)
    let up_max : Ref[Int] = Ref(0)
    let req = @net.HttpRequest::new(
      Post,
      origin + "/api/upload",
      body=BytesBody(payload),
      progress_mode=UploadRequired,
      adapter=PolicyGatedXhr,
    )
    ignore(
      @net.http_send(
        http_xhr,
        req,
        @net.ResponseDecoder::text(),
        on_progress=fn(p) {
          up_events.val += 1
          if p.loaded_bytes > up_max.val {
            up_max.val = p.loaded_bytes
          }
        },
        fn(res) {
          let ok = match res {
            Ok(r) => r.status == 200 && r.body == "uploaded:16384" && up_events.val >= 1 && up_max.val >= 16384
            Err(e) => {
              notes.push("step15_err:" + e.trace_tag())
              false
            }
          }
          checks.push(("xhr_upload_progress_ok", ok))
          finish()
        },
      ),
    )
  }

  // Step 14: Policy-gated XHR upload denied when allow_xhr_upload_adapter=false.
  let step14 = fn() {
    let req = @net.HttpRequest::new(
      Post,
      origin + "/api/upload",
      body=Text("denied"),
      progress_mode=UploadRequired,
      adapter=PolicyGatedXhr,
    )
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(PolicyDenied(_)) | Err(UnsupportedCapability(_)) => true
          Err(e) => {
            notes.push("step14_unexpected:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("xhr_upload_policy_denied", ok))
        step15()
      }),
    )
  }

  // Step 13: Fetch download progress streaming 32 KiB.
  let step13 = fn() {
    let dl_events : Ref[Int] = Ref(0)
    let dl_max : Ref[Int] = Ref(0)
    let dl_mono : Ref[Bool] = Ref(true)
    let req = @net.HttpRequest::new(
      Get,
      origin + "/api/download-progress",
      progress_mode=DownloadOnly,
    )
    ignore(
      @net.http_send(
        http_fetch,
        req,
        @net.ResponseDecoder::bytes(),
        on_progress=fn(p) {
          dl_events.val += 1
          if p.loaded_bytes < dl_max.val {
            dl_mono.val = false
          }
          dl_max.val = p.loaded_bytes
        },
        fn(res) {
          let ok = match res {
            Ok(r) =>
              r.status == 200 &&
              r.body.length() == 32768 &&
              dl_events.val >= 1 &&
              dl_mono.val &&
              dl_max.val == 32768
            Err(e) => {
              notes.push("step13_err:" + e.trace_tag())
              false
            }
          }
          checks.push(("fetch_download_progress_ok", ok))
          step14()
        },
      ),
    )
  }

  // Step 12: Strict redirect denial (302 -> typed RedirectDenied).
  let step12 = fn() {
    let req = @net.HttpRequest::new(
      Get,
      origin + "/api/redirect",
      redirect_policy=Some(Deny),
    )
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(RedirectDenied(_)) => true
          Err(e) => {
            notes.push("step12_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("strict_redirect_denied", ok))
        step13()
      }),
    )
  }

  // Step 11: Forbidden header denial & cross-origin credentials denial before I/O.
  let step11 = fn() {
    let req_hdr = @net.HttpRequest::new(
      Get,
      origin + "/api/text",
      headers=[{ name: "Cookie", value: "x=1" }],
    )
    ignore(
      @net.http_send(http_fetch, req_hdr, @net.ResponseDecoder::text(), fn(r1) {
        let hdr_denied = match r1 {
          Err(PolicyDenied(_)) => true
          _ => false
        }
        checks.push(("forbidden_header_denied", hdr_denied))
        let req_cred = @net.HttpRequest::new(
          Get,
          alt_origin + "/api/cors",
          credentials=Include(approved_origin=alt_origin),
        )
        ignore(
          @net.http_send(http_fetch, req_cred, @net.ResponseDecoder::text(), fn(
            r2,
          ) {
            let cred_denied = match r2 {
              Err(PolicyDenied(_)) => true
              _ => false
            }
            checks.push(("cross_origin_cred_denied", cred_denied))
            step12()
          }),
        )
      }),
    )
  }

  // Step 10: Non-replayable POST write MUST NOT retry even with retry policy.
  let step10 = fn() {
    let req = @net.HttpRequest::new(
      Post,
      origin + "/api/no-retry-post",
      body=Text("write-once"),
      retry_policy=@net.RetryPolicy::bounded(
        max_attempts=3,
        initial_delay_ms=15,
        max_delay_ms=60,
        jitter_percent=0,
      ),
    )
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(HttpStatus(code=503, ..)) => true
          Err(e) => {
            notes.push("step10_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("post_no_retry_ok", ok))
        step11()
      }),
    )
  }

  // Step 9: Replayable GET retry succeeds on 3rd attempt (after 503 + Retry-After: 0 and 503).
  let step9 = fn() {
    let req = @net.HttpRequest::new(
      Get,
      origin + "/api/retry-get",
      retry_policy=@net.RetryPolicy::bounded(
        max_attempts=3,
        initial_delay_ms=15,
        max_delay_ms=60,
        jitter_percent=0,
      ),
    )
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Ok(r) =>
            r.status == 200 && r.body == "recovered-attempt-3" && r.attempt_id.value == 3
          Err(e) => {
            notes.push("step9_err:" + e.trace_tag())
            false
          }
        }
        checks.push(("get_retry_ok", ok))
        step10()
      }),
    )
  }

  // Step 8: Deadline timeout aborts live slow request.
  let step8 = fn() {
    let req = @net.HttpRequest::new(
      Get,
      origin + "/api/slow-deadline",
      deadline_ms=120,
    )
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(Timeout) => true
          Err(e) => {
            notes.push("step8_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("deadline_timeout_ok", ok))
        step9()
      }),
    )
  }

  // Step 7: Explicit AbortHandle cancellation aborts live streaming reader.
  let step7 = fn() {
    let req = @net.HttpRequest::new(
      Get,
      origin + "/api/slow-cancel",
      progress_mode=DownloadOnly,
    )
    let handle_ref : Ref[@web.AbortHandle?] = Ref(None)
    let aborted : Ref[Bool] = Ref(false)
    let h = @net.http_send(
      http_fetch,
      req,
      @net.ResponseDecoder::bytes(),
      on_progress=fn(p) {
        if !aborted.val && p.loaded_bytes > 0 {
          aborted.val = true
          match handle_ref.val {
            Some(ah) => ah.abort()
            None => ()
          }
        }
      },
      fn(res) {
        let ok = match res {
          Err(Cancelled) => true
          Err(e) => {
            notes.push("step7_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("live_cancel_ok", ok))
        step8()
      },
    )
    handle_ref.val = Some(h)
    if aborted.val {
      h.abort()
    }
  }

  // Step 6: TransportError on broken/dropped server socket.
  let step6 = fn() {
    let req = @net.HttpRequest::new(Get, origin + "/api/drop-conn")
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(TransportError(_)) => true
          Err(e) => {
            notes.push("step6_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("transport_error_ok", ok))
        step7()
      }),
    )
  }

  // Step 5: CodecError on malformed JSON.
  let step5 = fn() {
    let req = @net.HttpRequest::new(Get, origin + "/api/bad-json")
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::json(), fn(res) {
        let ok = match res {
          Err(CodecError(_)) => true
          Err(e) => {
            notes.push("step5_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("codec_error_ok", ok))
        step6()
      }),
    )
  }

  // Step 4: HttpStatus(404) distinct from CodecError / TransportError.
  let step4 = fn() {
    let req = @net.HttpRequest::new(Get, origin + "/api/status-404")
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Err(HttpStatus(code=404, ..)) => true
          Err(e) => {
            notes.push("step4_err:" + e.trace_tag())
            false
          }
          Ok(_) => false
        }
        checks.push(("status_404_ok", ok))
        step5()
      }),
    )
  }

  // Step 3: Bytes decode.
  let step3 = fn() {
    let req = @net.HttpRequest::new(Get, origin + "/api/bytes")
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::bytes(), fn(res) {
        let ok = match res {
          Ok(r) =>
            r.status == 200 &&
            r.body.length() == 5 &&
            r.body[0] == b'\x00' &&
            r.body[1] == b'\x01' &&
            r.body[2] == b'\x7f' &&
            r.body[3] == b'\x80' &&
            r.body[4] == b'\xff'
          Err(e) => {
            notes.push("step3_err:" + e.trace_tag())
            false
          }
        }
        checks.push(("bytes_ok", ok))
        step4()
      }),
    )
  }

  // Step 2: UTF-8 text decode.
  let step2 = fn() {
    let req = @net.HttpRequest::new(Get, origin + "/api/text")
    ignore(
      @net.http_send(http_fetch, req, @net.ResponseDecoder::text(), fn(res) {
        let ok = match res {
          Ok(r) => r.status == 200 && r.body == "hello-v2-🌍"
          Err(e) => {
            notes.push("step2_err:" + e.trace_tag())
            false
          }
        }
        checks.push(("text_ok", ok))
        step3()
      }),
    )
  }

  // Step 1: JSON decode.
  let req1 = @net.HttpRequest::new(Get, origin + "/api/json")
  ignore(
    @net.http_send(http_fetch, req1, @net.ResponseDecoder::json(), fn(res) {
      let ok = match res {
        Ok(r) => r.status == 200 && r.body.stringify() == "{\"ok\":true,\"n\":42}"
        Err(e) => {
          notes.push("step1_err:" + e.trace_tag())
          false
        }
      }
      checks.push(("json_ok", ok))
      step2()
    }),
  )
}

///|
/// Suite 2B: Live browser `BrowserWebSocketPort` suite (`SWB2-012`–`013`).
/// Tests FIFO text & binary echo, frame-size & outbound-queue rejection, app-level
/// heartbeat ping/pong, server-drop reconnect without replaying old queued messages,
/// and clean explicit close.
pub fn v2_run_ws_suite(
  origin : String,
  ws_url : String,
  on_done : (String) -> Unit,
) -> Unit {
  let ws_origin = match @net.parse_absolute_url(ws_url) {
    Ok(p) => p.origin
    Err(_) => origin
  }
  let policy = @net.OriginPolicy::strict(
    origin,
    allowed_origins=[origin, ws_origin],
    allow_insecure_http=true,
    allow_insecure_ws=true,
    connect_src_origins=[origin, ws_origin],
  )
  let ws_port = @net.BrowserWebSocketPort::new(policy, jitter_seed=19)
  let limits : @net.WsQueueLimits = {
    ..@net.WsQueueLimits::default(),
    max_outbound_messages: 4,
    max_outbound_bytes: 128,
    max_inbound_messages: 8,
    max_inbound_bytes: 512,
    max_frame_bytes: 64,
  }
  let cfg = @net.WsConfig::new(
    ws_url,
    subprotocols=["selune.v2"],
    limits~,
    heartbeat=@net.WsHeartbeatConfig::app_level(
      interval_ms=60,
      timeout_ms=500,
      ping_payload=Text("PING"),
      expected_pong=Text("PONG"),
    ),
    reconnect=@net.WsReconnectConfig::bounded(
      max_attempts=2,
      initial_delay_ms=40,
      max_delay_ms=120,
      jitter_percent=0,
    ),
  )

  let session_ref : Ref[@net.WsSession?] = Ref(None)
  let opened_epochs : Array[Int] = []
  let subproto_ok : Ref[Bool] = Ref(false)
  let frame_too_large_ok : Ref[Bool] = Ref(false)
  let fifo_msgs : Array[String] = []
  let bin_ok : Ref[Bool] = Ref(false)
  let reconnecting_seen : Ref[Bool] = Ref(false)
  let epoch2_echo_ok : Ref[Bool] = Ref(false)
  let done_fired : Ref[Bool] = Ref(false)
  let close_reason : Ref[String] = Ref("")

  let emit_result = fn() {
    if done_fired.val {
      return
    }
    done_fired.val = true
    let fifo_ok = fifo_msgs.length() >= 2 &&
      fifo_msgs[0] == "echo:msg-1" &&
      fifo_msgs[1] == "echo:msg-2"
    let reconnected = opened_epochs.length() >= 2 &&
      opened_epochs[0] == 1 &&
      opened_epochs[1] == 2 &&
      reconnecting_seen.val
    let all_ok = subproto_ok.val &&
      frame_too_large_ok.val &&
      fifo_ok &&
      bin_ok.val &&
      reconnected &&
      epoch2_echo_ok.val
    on_done(
      v2_json_result(all_ok, [
        ("subproto_ok", Json::boolean(subproto_ok.val)),
        ("frame_too_large_ok", Json::boolean(frame_too_large_ok.val)),
        ("fifo_ok", Json::boolean(fifo_ok)),
        ("bin_ok", Json::boolean(bin_ok.val)),
        ("reconnected", Json::boolean(reconnected)),
        ("epoch2_echo_ok", Json::boolean(epoch2_echo_ok.val)),
        ("close_reason", Json::string(close_reason.val)),
      ]),
    )
  }

  let s = ws_port.connect(cfg, fn(ev) {
    match ev {
      Opened(epoch~, subprotocol~) => {
        opened_epochs.push(epoch.value)
        if epoch.value == 1 {
          subproto_ok.val = subprotocol == "selune.v2"
          match session_ref.val {
            Some(sess) => {
              // Oversized frame (> 64 bytes) rejected before send.
              let big = "012345678901234567890123456789012345678901234567890123456789012345"
              frame_too_large_ok.val = sess.send(Text(big)) == FrameTooLarge
              ignore(sess.send(Text("msg-1")))
              ignore(sess.send(Text("msg-2")))
              ignore(
                sess.send(
                  Binary(
                    Bytes::from_array([b'\x0a', b'\x0b', b'\x0c', b'\x0d']),
                  ),
                ),
              )
            }
            None => ()
          }
        } else if epoch.value == 2 {
          match session_ref.val {
            Some(sess) => ignore(sess.send(Text("after-reconnect")))
            None => ()
          }
        }
      }
      Message(epoch~, message~) =>
        match message {
          Text(t) =>
            if epoch.value == 1 {
              fifo_msgs.push(t)
              if fifo_msgs.length() == 2 && bin_ok.val {
                match session_ref.val {
                  Some(sess) => ignore(sess.send(Text("TRIGGER_DROP")))
                  None => ()
                }
              }
            } else if epoch.value == 2 && t == "echo:after-reconnect" {
              epoch2_echo_ok.val = true
              match session_ref.val {
                Some(sess) => sess.close()
                None => ()
              }
            }
          Binary(b) =>
            if epoch.value == 1 {
              bin_ok.val = b.length() == 4 &&
                b[0] == b'\x0a' &&
                b[1] == b'\x0b' &&
                b[2] == b'\x0c' &&
                b[3] == b'\x0d'
              if fifo_msgs.length() >= 2 && bin_ok.val {
                match session_ref.val {
                  Some(sess) => ignore(sess.send(Text("TRIGGER_DROP")))
                  None => ()
                }
              }
            }
        }
      Reconnecting(..) => reconnecting_seen.val = true
      Closed(reason~, ..) => {
        close_reason.val = reason.trace_tag()
        emit_result()
      }
    }
  })
  session_ref.val = Some(s)
}

///|
/// Suite 2C: Live browser `BrowserSsePort` Fetch-streaming suite (`SWB2-014`).
/// Verifies split multi-byte UTF-8 + CRLF framing, `Last-Event-ID` reconnect resume,
/// empty-ID reset clearing cursor, and HTTP 204 permanent stop.
pub fn v2_run_sse_suite(
  origin : String,
  sse_url : String,
  on_done : (String) -> Unit,
) -> Unit {
  let policy = @net.OriginPolicy::strict(
    origin,
    allowed_origins=[origin],
    allow_insecure_http=true,
    allow_insecure_ws=true,
    connect_src_origins=[origin],
  )
  let sse_port = @net.BrowserSsePort::new(policy, jitter_seed=23)
  let req = @net.SseRequest::new(
    sse_url,
    preferred_adapter=FetchStreamSse,
    retry_policy=@net.SseRetryPolicy::bounded(
      max_attempts=4,
      initial_delay_ms=25,
      min_retry_ms=20,
      max_retry_ms=100,
      jitter_percent=0,
    ),
  )
  let events : Array[String] = []
  let reconnect_ids : Array[String] = []
  let fetch_adapter_used : Ref[Bool] = Ref(false)
  let done_fired : Ref[Bool] = Ref(false)

  ignore(
    sse_port.open(req, fn(ev) {
      match ev {
        SseOpenedEvent(adapter~, ..) =>
          if adapter == FetchStream {
            fetch_adapter_used.val = true
          }
        SseMessage(event~, ..) => {
          let id_str = match event.id {
            Some(s) => s
            None => ""
          }
          events.push(event.event_type + "|" + id_str + "|" + event.data)
        }
        SseReconnecting(last_event_id~, ..) => {
          let id_str = match last_event_id {
            Some(s) => s
            None => "<none>"
          }
          reconnect_ids.push(id_str)
        }
        SseStoppedEvent(reason~, ..) =>
          if !done_fired.val {
            done_fired.val = true
            let stopped_204 = reason == NoContent204
            let ev_ok = events.length() == 3 &&
              events[0] == "update|evt-1|hi-🚀" &&
              events[1] == "message|evt-2|resumed-ok" &&
              events[2] == "message||reset-id"
            let resume_ok = reconnect_ids.length() == 2 &&
              reconnect_ids[0] == "evt-1" &&
              reconnect_ids[1] == "<none>"
            let all_ok = fetch_adapter_used.val &&
              ev_ok &&
              resume_ok &&
              stopped_204
            let ev_json : Array[Json] = []
            for e in events {
              ev_json.push(Json::string(e))
            }
            let rec_json : Array[Json] = []
            for r in reconnect_ids {
              rec_json.push(Json::string(r))
            }
            on_done(
              v2_json_result(all_ok, [
                ("fetch_adapter_used", Json::boolean(fetch_adapter_used.val)),
                ("ev_ok", Json::boolean(ev_ok)),
                ("resume_ok", Json::boolean(resume_ok)),
                ("stopped_204", Json::boolean(stopped_204)),
                ("events", Json::array(ev_json)),
                ("reconnect_ids", Json::array(rec_json)),
                ("stop_reason", Json::string(reason.trace_tag())),
              ]),
            )
          }
      }
    }),
  )
}

///|
/// Suite 3: Pure-TEA `QueryCache[String]` wired to live loopback HTTP (`SWB2-016`–`023`).
/// Exercises shared single-flight deduplication across 2 observers, SWR stale refresh,
/// tag & prefix invalidation, optimistic mutation rollback on HTTP 500, focus/visibility
/// coalesced refresh, and bounded eviction.
pub fn v2_run_query_suite(origin : String, on_done : (String) -> Unit) -> Unit {
  let policy = @net.OriginPolicy::strict(
    origin,
    allowed_origins=[origin],
    allow_insecure_http=true,
    allow_insecure_ws=true,
    connect_src_origins=[origin],
  )
  let http_port = @net.BrowserHttpPort::new(policy, jitter_seed=29)
  let cache : @query.QueryCache[String] = @query.QueryCache::new()
  let key_items = @query.QueryKey::new(
    partition="v2-e2e",
    schema="items",
    [StrSeg("list")],
  )
  let tag_items = @query.QueryTag::new(partition="v2-e2e", name="items")
  let prefix_items = @query.QueryKeyPrefix::new(
    partition="v2-e2e",
    schema="items",
    [],
  )
  let opts : @query.QueryOptions = {
    ..@query.QueryOptions::default(),
    stale_time_ms: 500,
    gc_time_ms: 5000,
    refetch_on_focus: true,
    refetch_on_reconnect: true,
    refetch_on_invalidate: true,
    tags: [tag_items],
  }

  let phase : Ref[Int] = Ref(0)
  let dedup_flights : Ref[Int] = Ref(0)
  let dedup_ok : Ref[Bool] = Ref(false)
  let swr_cached_immediate : Ref[Bool] = Ref(false)
  let swr_refreshed_ok : Ref[Bool] = Ref(false)
  let invalidation_ok : Ref[Bool] = Ref(false)
  let optimistic_seen : Ref[Bool] = Ref(false)
  let rollback_ok : Ref[Bool] = Ref(false)
  let focus_coalesced_flights : Ref[Int] = Ref(0)
  let focus_ok : Ref[Bool] = Ref(false)
  let notes : Array[String] = []

  let run_effects_ref : Ref[(Array[@query.QueryEffect[String]]) -> Unit] = Ref(
    fn(_) { () },
  )
  let mono_ms : Ref[Int] = Ref(100)
  let tick_ms = fn(step : Int) -> Int {
    mono_ms.val += step
    mono_ms.val
  }

  let finish_with_eviction = fn() {
    // Bounded eviction check (max_entries=2, max_charged_bytes=120).
    let bcfg : @query.CacheConfig = {
      ..@query.CacheConfig::default(),
      max_entries: 2,
      max_charged_bytes: 120,
    }
    let bounded : @query.QueryCache[String] = @query.QueryCache::new(
      config=bcfg,
    )
    let k1 = @query.QueryKey::new(partition="ev", schema="s", [IntSeg(1)])
    let k2 = @query.QueryKey::new(partition="ev", schema="s", [IntSeg(2)])
    let k3 = @query.QueryKey::new(partition="ev", schema="s", [IntSeg(3)])
    let w1 = @query.WaiterId::new("w1")
    let w2 = @query.WaiterId::new("w2")
    let w3 = @query.WaiterId::new("w3")
    ignore(bounded.add_waiter(k1, w1, now_ms=10))
    ignore(bounded.flight_succeeded(k1, 1, 1, "a", charged_bytes=50, now_ms=11))
    ignore(bounded.remove_waiter(k1, w1, now_ms=12))
    ignore(bounded.add_waiter(k2, w2, now_ms=20))
    ignore(bounded.flight_succeeded(k2, 1, 2, "b", charged_bytes=50, now_ms=21))
    ignore(bounded.remove_waiter(k2, w2, now_ms=22))
    ignore(bounded.add_waiter(k3, w3, now_ms=30))
    ignore(bounded.flight_succeeded(k3, 1, 3, "c", charged_bytes=50, now_ms=31))
    ignore(bounded.remove_waiter(k3, w3, now_ms=32))
    let st = bounded.stats()
    let eviction_ok = st.entry_count <= 2 &&
      st.used_charged_bytes <= 120 &&
      bounded.peek(k1) == None &&
      bounded.peek(k3) != None
    let all_ok = dedup_flights.val == 1 &&
      dedup_ok.val &&
      swr_cached_immediate.val &&
      swr_refreshed_ok.val &&
      invalidation_ok.val &&
      optimistic_seen.val &&
      rollback_ok.val &&
      focus_coalesced_flights.val == 1 &&
      focus_ok.val &&
      eviction_ok
    let note_arr : Array[Json] = []
    for n in notes {
      note_arr.push(Json::string(n))
    }
    on_done(
      v2_json_result(all_ok, [
        ("dedup_flights", Json::number(dedup_flights.val.to_double())),
        ("dedup_ok", Json::boolean(dedup_ok.val)),
        ("swr_cached_immediate", Json::boolean(swr_cached_immediate.val)),
        ("swr_refreshed_ok", Json::boolean(swr_refreshed_ok.val)),
        ("invalidation_ok", Json::boolean(invalidation_ok.val)),
        ("optimistic_seen", Json::boolean(optimistic_seen.val)),
        ("rollback_ok", Json::boolean(rollback_ok.val)),
        (
          "focus_coalesced_flights",
          Json::number(focus_coalesced_flights.val.to_double()),
        ),
        ("focus_ok", Json::boolean(focus_ok.val)),
        ("eviction_ok", Json::boolean(eviction_ok)),
        ("notes", Json::array(note_arr)),
      ]),
    )
  }

  let on_query_msg = fn(msg : @query.QueryMsg[String]) -> Unit {
    match cache.dispatch_msg(msg) {
      Ok(more) => (run_effects_ref.val)(more)
      Err(e) => notes.push("dispatch_err:" + @debug.to_string(e))
    }
    match msg {
      FlightSucceeded(value~, ..) =>
        if phase.val == 1 {
          dedup_ok.val = value == "items-v1"
          // Phase 2: SWR stale refresh (advance > stale_time_ms=500).
          phase.val = 2
          let t = tick_ms(1000)
          match cache.read(key_items, now_ms=t) {
            Ok((snap_opt, effs)) => {
              swr_cached_immediate.val = match snap_opt {
                Some(s) => s.data == Some("items-v1") && s.is_stale
                None => false
              }
              (run_effects_ref.val)(effs)
            }
            Err(_) => ()
          }
        } else if phase.val == 2 {
          swr_refreshed_ok.val = value == "items-v2"
          // Phase 3: Combined Tag + Prefix invalidation in one call -> items-v3.
          phase.val = 3
          let t = tick_ms(50)
          match
            cache.invalidate(
              [Tag(tag_items), Prefix(prefix_items)],
              now_ms=t,
            ) {
            Ok(effs) => (run_effects_ref.val)(effs)
            Err(_) => ()
          }
        } else if phase.val == 3 {
          invalidation_ok.val = value == "items-v3"
          // Phase 4: Optimistic mutation rolled back on HTTP 500.
          phase.val = 4
          let t = tick_ms(50)
          let patch = @query.OptimisticKeyPatch::set_value(
            key_items,
            "optimistic-draft",
            charged_bytes=32,
          )
          match
            cache.begin_optimistic_mutation(
              [patch],
              tag="update-items",
              now_ms=t,
            ) {
            Ok((_, effs)) => {
              optimistic_seen.val = match cache.peek(key_items, now_ms=t) {
                Some(s) =>
                  s.data == Some("optimistic-draft") &&
                  s.pending_patch_count == 1
                None => false
              }
              (run_effects_ref.val)(effs)
            }
            Err(_) => ()
          }
        } else if phase.val == 5 {
          focus_ok.val = value == "items-v4"
          finish_with_eviction()
        }
      MutationFailed(..) =>
        if phase.val == 4 {
          let t_check = tick_ms(10)
          rollback_ok.val = match cache.peek(key_items, now_ms=t_check) {
            Some(s) =>
              s.data == Some("items-v3") && s.pending_patch_count == 0
            None => false
          }
          // Phase 5: Focus + visibility coalesced refresh (advance > stale_time_ms=500).
          phase.val = 5
          let t_hide = tick_ms(100)
          ignore(cache.set_visibility(Hidden, now_ms=t_hide))
          let t_vis = tick_ms(1000)
          let e_vis = match cache.set_visibility(Visible, now_ms=t_vis) {
            Ok(e) => e
            Err(_) => []
          }
          let e_foc = match cache.on_focus(now_ms=t_vis) {
            Ok(e) => e
            Err(_) => []
          }
          let combined : Array[@query.QueryEffect[String]] = []
          for e in e_vis {
            combined.push(e)
          }
          for e in e_foc {
            combined.push(e)
          }
          (run_effects_ref.val)(combined)
        }
      _ => ()
    }
  }

  let run_effects = fn(effects : Array[@query.QueryEffect[String]]) {
    // Also exercise TEA `effects_to_command` wiring so it stays covered on the live path.
    let interp : @query.QueryEffectInterpreter[String, @query.QueryMsg[String]] = {
      owner: "v2-query-e2e",
      start_flight: fn(key, entry_gen, flight_id, _reason, dispatch) {
        if phase.val == 1 {
          dedup_flights.val += 1
        } else if phase.val == 5 {
          focus_coalesced_flights.val += 1
        }
        let req = @net.HttpRequest::new(Get, origin + "/api/query/items")
        @net.http_send(http_port, req, @net.ResponseDecoder::text(), fn(res) {
          let t_now = tick_ms(10)
          match res {
            Ok(r) =>
              dispatch(
                FlightSucceeded(
                  key~,
                  entry_gen~,
                  flight_id~,
                  value=r.body,
                  charged_bytes=r.body.length(),
                  now_ms=t_now,
                ),
              )
            Err(e) =>
              dispatch(
                FlightFailed(
                  key~,
                  entry_gen~,
                  flight_id~,
                  error=e.trace_tag(),
                  now_ms=t_now,
                ),
              )
          }
        })
      },
      start_page_flight: fn(_, _, _, _, _) { @web.AbortHandle::noop() },
      dispatch_mutation: fn(mutation_id, _keys, _tag, dispatch) {
        let req = @net.HttpRequest::new(
          Post,
          origin + "/api/query/mutate-fail",
          body=Text("mutate"),
        )
        @net.http_send(http_port, req, @net.ResponseDecoder::text(), fn(res) {
          let t_now = tick_ms(10)
          match res {
            Ok(_) =>
              dispatch(
                MutationSucceeded(mutation_id~, confirmed=[], now_ms=t_now),
              )
            Err(e) =>
              dispatch(
                MutationFailed(
                  mutation_id~,
                  error=e.trace_tag(),
                  now_ms=t_now,
                ),
              )
          }
        })
      },
      on_cancel_flight: fn(_, _, _) { () },
      on_cancel_page_flight: fn(_, _, _, _) { () },
      on_notify_observers: fn(_, _, _) { () },
      lift: fn(m) { m },
    }
    let cmd = @query.effects_to_command(effects, interp)
    // Execute the TEA Command's task closures directly via a minimal local runner.
    run_tea_cmd(cmd, on_query_msg)
  }
  run_effects_ref.val = run_effects

  // Phase 1: Two observers observe the exact same key -> single shared HTTP flight!
  phase.val = 1
  let eff1 = match
    cache.observe(key_items, @query.ObserverId::new("obs-1"), options=opts, now_ms=mono_ms.val) {
    Ok((_, e)) => e
    Err(_) => []
  }
  let eff2 = match
    cache.observe(key_items, @query.ObserverId::new("obs-2"), options=opts, now_ms=mono_ms.val) {
    Ok((_, e)) => e
    Err(_) => []
  }
  let init_effs : Array[@query.QueryEffect[String]] = []
  for e in eff1 {
    init_effs.push(e)
  }
  for e in eff2 {
    init_effs.push(e)
  }
  run_effects(init_effs)
}

///|
fn[Msg] run_tea_cmd(cmd : @web.Command[Msg], dispatch : (Msg) -> Unit) -> Unit {
  match cmd {
    NoCmd => ()
    Batch(list) =>
      for c in list {
        run_tea_cmd(c, dispatch)
      }
    Perform(run~, ..) => ignore(run(dispatch))
    PerformScoped(run~, ..) => ignore(run(dispatch))
    _ => ()
  }
}

///|
/// Suite 4A: Core transactional IndexedDB suite (`SWB2-024`–`029`):
/// schema v1 -> v2 upgrade, failed v3 migration rollback, atomic multi-store
/// dependent `ThenStep` tx + commit-time abort rollback, secondary-index range
/// pagination (duplicate keys, asc/desc), StorageManager estimate/persist, and
/// SHA-256 backup export + corrupt/stale-revision rejection + atomic restore.
pub fn v2_idb_core_suite(db_name : String, on_done : (String) -> Unit) -> Unit {
  let db = @idb.BrowserIndexedDb::new(client_id="core-tab")
  let checks : Array[(String, Bool)] = []
  let notes : Array[String] = []

  let items_v1 : @idb.StoreSpec = { name: "items", key_path: None, indexes: [] }
  let tag_idx : @idb.IndexSpec = {
    name: "by_tag",
    key_path: "tag",
    unique: false,
    multi_entry: false,
  }
  let items_v2 : @idb.StoreSpec = {
    name: "items",
    key_path: None,
    indexes: [tag_idx],
  }
  let audit_v2 : @idb.StoreSpec = { name: "audit", key_path: None, indexes: [] }

  let schema_v1 : @idb.IdbSchema = {
    db_name,
    version: 1,
    stores: [items_v1],
    migrations: [],
  }
  let schema_v2 : @idb.IdbSchema = {
    db_name,
    version: 2,
    stores: [items_v2, audit_v2],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          CreateIndex(store="items", index=tag_idx),
          CreateStore(audit_v2),
        ],
      },
    ],
  }
  let schema_v3_fail : @idb.IdbSchema = {
    db_name,
    version: 3,
    stores: [items_v2, audit_v2],
    migrations: [
      {
        from_version: 2,
        to_version: 3,
        ops: [
          PutRecord(
            store="items",
            key=StringKey("should-rollback"),
            value=TextVal("bad"),
          ),
          FailMigration("intentional_v3_rollback"),
        ],
      },
    ],
  }

  let finish = fn() {
    @idb.IndexedDbPort::close(db)
    let mut all_ok = true
    let fields : Array[(String, Json)] = []
    for c in checks {
      if !c.1 {
        all_ok = false
      }
      fields.push((c.0, Json::boolean(c.1)))
    }
    let note_arr : Array[Json] = []
    for n in notes {
      note_arr.push(Json::string(n))
    }
    fields.push(("notes", Json::array(note_arr)))
    on_done(v2_json_result(all_ok, fields))
  }

  // Step 7: Backup export -> mutate -> corrupt reject -> stale rev reject -> atomic restore.
  let step7_backup = fn() {
    ignore(
      @idb.IndexedDbPort::export_backup(db, fn(exp_res) {
        match exp_res {
          Err(e) => {
            notes.push("export_err:" + @debug.to_string(e))
            checks.push(("backup_roundtrip_ok", false))
            finish()
          }
          Ok(backup) => {
            let export_ok = backup.sha256.length() == 64 &&
              backup.encoded.length() > 0
            checks.push(("backup_export_ok", export_ok))
            let pre_rev = backup.envelope.revision
            // Mutate DB so revision advances beyond pre_rev.
            let mut_plan = @idb.TxPlan::new(
              ["items"],
              ReadWrite,
              [Put(store="items", key=StringKey("post_backup"), value=TextVal("temp"))],
            )
            ignore(
              @idb.IndexedDbPort::run_tx(db, mut_plan, fn(m_res) {
                match m_res {
                  Err(e) => {
                    notes.push("mut_err:" + @debug.to_string(e))
                    checks.push(("backup_roundtrip_ok", false))
                    finish()
                  }
                  Ok(m_out) => {
                    let cur_rev = m_out.revision
                    // 1) Corrupt backup (flip 1 byte) MUST fail with CorruptBackup.
                    let tampered = Bytes::makei(backup.encoded.length(), fn(i) {
                      if i == backup.encoded.length() - 2 {
                        (backup.encoded[i].to_int() ^ 0x55).to_byte()
                      } else {
                        backup.encoded[i]
                      }
                    })
                    ignore(
                      @idb.IndexedDbPort::import_backup(db, tampered, cur_rev, fn(
                        c_res,
                      ) {
                        let corrupt_rejected = match c_res {
                          Err(CorruptBackup(_)) => true
                          _ => false
                        }
                        checks.push(("corrupt_backup_rejected", corrupt_rejected))
                        // 2) Stale revision MUST fail with RevisionConflict.
                        ignore(
                          @idb.IndexedDbPort::import_backup(
                            db,
                            backup.encoded,
                            pre_rev,
                            fn(s_res) {
                              let stale_rejected = match s_res {
                                Err(RevisionConflict(..)) => true
                                _ => false
                              }
                              checks.push(
                                ("stale_revision_rejected", stale_rejected),
                              )
                              // 3) Valid restore at cur_rev succeeds & removes post_backup.
                              ignore(
                                @idb.IndexedDbPort::import_backup(
                                  db,
                                  backup.encoded,
                                  cur_rev,
                                  fn(ok_res) {
                                    match ok_res {
                                      Err(e) => {
                                        notes.push("restore_err:" + @debug.to_string(e))
                                        checks.push(
                                          ("backup_restore_ok", false),
                                        )
                                        finish()
                                      }
                                      Ok(restored) => {
                                        let verify_plan = @idb.TxPlan::new(
                                          ["items"],
                                          ReadOnly,
                                          [
                                            Get(
                                              store="items",
                                              key=StringKey("post_backup"),
                                            ),
                                            Get(
                                              store="items",
                                              key=StringKey("k2"),
                                            ),
                                          ],
                                        )
                                        ignore(
                                          @idb.IndexedDbPort::run_tx(
                                            db,
                                            verify_plan,
                                            fn(v_res) {
                                              let restored_ok = match v_res {
                                                Ok(v) =>
                                                  restored.restored_records >= 5 &&
                                                  v.results.length() == 2 &&
                                                  v.results[0] == ValueResult(None) &&
                                                  v.results[1] ==
                                                  ValueResult(
                                                    Some(TextVal("derived:v1-seed")),
                                                  )
                                                Err(_) => false
                                              }
                                              checks.push(
                                                ("backup_restore_ok", restored_ok),
                                              )
                                              finish()
                                            },
                                          ),
                                        )
                                      }
                                    }
                                  },
                                ),
                              )
                            },
                          ),
                        )
                      }),
                    )
                  }
                }
              }),
            )
          }
        }
      }),
    )
  }

  // Step 6: StorageManager estimate + persistence typed outcomes.
  let step6_storage_mgr = fn() {
    ignore(
      @idb.IndexedDbPort::storage_estimate(db, fn(est) {
        let est_ok = match est {
          EstimateAvailable(quota_bytes~, ..) => quota_bytes > 0L
          EstimateUnavailable(_) => true
          EstimateFailed(_) => false
        }
        checks.push(("storage_estimate_typed", est_ok))
        ignore(
          @idb.IndexedDbPort::request_persistence(db, fn(pers) {
            let pers_ok = match pers {
              PersistenceGranted | PersistenceDenied | PersistenceUnavailable(_) =>
                true
              PersistenceFailed(_) => false
            }
            checks.push(("storage_persist_typed", pers_ok))
            step7_backup()
          }),
        )
      }),
    )
  }

  // Step 5: Secondary-index pagination (duplicate keys "a","a","b","b","c", asc + desc).
  let step5_pagination = fn() {
    let make_doc = fn(tag : String, label : String) -> @idb.IdbValue {
      JsonVal(
        Json::object(
          Map([("tag", Json::string(tag)), ("label", Json::string(label))]),
        ),
      )
    }
    let ins_plan = @idb.TxPlan::new(
      ["items"],
      ReadWrite,
      [
        Put(store="items", key=StringKey("p1"), value=make_doc("a", "one")),
        Put(store="items", key=StringKey("p2"), value=make_doc("a", "two")),
        Put(store="items", key=StringKey("p3"), value=make_doc("b", "three")),
        Put(store="items", key=StringKey("p4"), value=make_doc("b", "four")),
        Put(store="items", key=StringKey("p5"), value=make_doc("c", "five")),
      ],
    )
    ignore(
      @idb.IndexedDbPort::run_tx(db, ins_plan, fn(ins_res) {
        match ins_res {
          Err(e) => {
            notes.push("ins_idx_err:" + @debug.to_string(e))
            checks.push(("index_pagination_ok", false))
            step6_storage_mgr()
          }
          Ok(_) => {
            let asc_keys : Array[@idb.IdbKey] = []
            let desc_keys : Array[@idb.IdbKey] = []
            let read_desc_ref : Ref[(@idb.CursorContinuation?) -> Unit] = Ref(
              fn(_) { () },
            )
            let read_desc = fn(cont : @idb.CursorContinuation?) {
              let q : @idb.RangeQuery = {
                store: "items",
                index: Some("by_tag"),
                range: Unbounded,
                direction: Prev,
                limit: 2,
                continuation: cont,
              }
              ignore(
                @idb.IndexedDbPort::read_range(db, q, fn(res) {
                  match res {
                    Err(e) => {
                      notes.push("desc_err:" + @debug.to_string(e))
                      checks.push(("index_pagination_ok", false))
                      step6_storage_mgr()
                    }
                    Ok(page) => {
                      for r in page.records {
                        desc_keys.push(r.primary_key)
                      }
                      match page.next_continuation {
                        Some(next_c) => (read_desc_ref.val)(Some(next_c))
                        None => {
                          let asc_ok = asc_keys.length() == 5 &&
                            asc_keys[0] == StringKey("p1") &&
                            asc_keys[1] == StringKey("p2") &&
                            asc_keys[2] == StringKey("p3") &&
                            asc_keys[3] == StringKey("p4") &&
                            asc_keys[4] == StringKey("p5")
                          let desc_ok = desc_keys.length() == 5 &&
                            desc_keys[0] == StringKey("p5") &&
                            desc_keys[1] == StringKey("p4") &&
                            desc_keys[2] == StringKey("p3") &&
                            desc_keys[3] == StringKey("p2") &&
                            desc_keys[4] == StringKey("p1")
                          checks.push(
                            ("index_pagination_ok", asc_ok && desc_ok),
                          )
                          step6_storage_mgr()
                        }
                      }
                    }
                  }
                }),
              )
            }
            read_desc_ref.val = read_desc

            let read_asc_ref : Ref[(@idb.CursorContinuation?) -> Unit] = Ref(
              fn(_) { () },
            )
            let read_asc = fn(cont : @idb.CursorContinuation?) {
              let q : @idb.RangeQuery = {
                store: "items",
                index: Some("by_tag"),
                range: Unbounded,
                direction: Next,
                limit: 2,
                continuation: cont,
              }
              ignore(
                @idb.IndexedDbPort::read_range(db, q, fn(res) {
                  match res {
                    Err(e) => {
                      notes.push("asc_err:" + @debug.to_string(e))
                      checks.push(("index_pagination_ok", false))
                      step6_storage_mgr()
                    }
                    Ok(page) => {
                      for r in page.records {
                        asc_keys.push(r.primary_key)
                      }
                      match page.next_continuation {
                        Some(next_c) => (read_asc_ref.val)(Some(next_c))
                        None => read_desc(None)
                      }
                    }
                  }
                }),
              )
            }
            read_asc_ref.val = read_asc
            read_asc(None)
          }
        }
      }),
    )
  }

  // Step 4: Atomic multi-store dependent ThenStep tx + abort rollback.
  let step4_atomic_tx = fn() {
    let dep_plan = @idb.TxPlan::new(
      ["items", "audit"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="items", key=StringKey("k1")),
          next=fn(res) {
            match res {
              ValueResult(Some(TextVal(s))) =>
                Ok([
                  Put(
                    store="items",
                    key=StringKey("k2"),
                    value=TextVal("derived:" + s),
                  ),
                  Put(
                    store="audit",
                    key=StringKey("a1"),
                    value=TextVal("logged:" + s),
                  ),
                ])
              _ => Err(TxAborted("missing_k1"))
            }
          },
        ),
      ],
    )
    ignore(
      @idb.IndexedDbPort::run_tx(db, dep_plan, fn(d_res) {
        let dep_ok = match d_res {
          Ok(o) => o.committed && o.revision.revision >= 1
          Err(e) => {
            notes.push("dep_tx_err:" + @debug.to_string(e))
            false
          }
        }
        checks.push(("atomic_dependent_tx_ok", dep_ok))
        // Now trigger an abort mid-transaction after writing to both stores.
        let abort_plan = @idb.TxPlan::new(
          ["items", "audit"],
          ReadWrite,
          [
            ThenStep(
              first=Put(
                store="items",
                key=StringKey("rollback_me"),
                value=TextVal("ghost"),
              ),
              next=fn(_) {
                Ok([
                  ThenStep(
                    first=Put(
                      store="audit",
                      key=StringKey("rollback_audit"),
                      value=TextVal("ghost"),
                    ),
                    next=fn(_) { Err(TxAborted("force_rollback")) },
                  ),
                ])
              },
            ),
          ],
        )
        ignore(
          @idb.IndexedDbPort::run_tx(db, abort_plan, fn(a_res) {
            let aborted = match a_res {
              Err(TxAborted(_)) => true
              _ => false
            }
            let verify_rb = @idb.TxPlan::new(
              ["items", "audit"],
              ReadOnly,
              [
                Get(store="items", key=StringKey("rollback_me")),
                Get(store="audit", key=StringKey("rollback_audit")),
              ],
            )
            ignore(
              @idb.IndexedDbPort::run_tx(db, verify_rb, fn(v_res) {
                let rb_clean = match v_res {
                  Ok(v) =>
                    aborted &&
                    v.results.length() == 2 &&
                    v.results[0] == ValueResult(None) &&
                    v.results[1] == ValueResult(None)
                  Err(_) => false
                }
                checks.push(("tx_abort_rollback_ok", rb_clean))
                step5_pagination()
              }),
            )
          }),
        )
      }),
    )
  }

  // Step 3: Failed v3 migration rolls back cleanly, v2 remains intact.
  let step3_fail_v3 = fn() {
    @idb.IndexedDbPort::close(db)
    ignore(
      @idb.IndexedDbPort::open(db, schema_v3_fail, fn(_) { () }, fn(v3_res) {
        let v3_failed = match v3_res {
          Err(MigrationFailed(_)) | Err(TxAborted(_)) => true
          _ => false
        }
        ignore(
          @idb.IndexedDbPort::open(db, schema_v2, fn(_) { () }, fn(reopen_res) {
            let reopen_ok = match reopen_res {
              Ok(o) => v3_failed && o.version == 2
              Err(e) => {
                notes.push("reopen_v2_err:" + @debug.to_string(e))
                false
              }
            }
            checks.push(("migration_rollback_ok", reopen_ok))
            step4_atomic_tx()
          }),
        )
      }),
    )
  }

  // Step 1 -> Step 2: Open v1, seed k1, close, upgrade to v2.
  ignore(
    @idb.IndexedDbPort::open(db, schema_v1, fn(_) { () }, fn(v1_res) {
      match v1_res {
        Err(e) => {
          notes.push("open_v1_err:" + @debug.to_string(e))
          checks.push(("schema_upgrade_ok", false))
          finish()
        }
        Ok(_) => {
          let seed = @idb.TxPlan::new(
            ["items"],
            ReadWrite,
            [Put(store="items", key=StringKey("k1"), value=TextVal("v1-seed"))],
          )
          ignore(
            @idb.IndexedDbPort::run_tx(db, seed, fn(_) {
              @idb.IndexedDbPort::close(db)
              ignore(
                @idb.IndexedDbPort::open(db, schema_v2, fn(_) { () }, fn(
                  v2_res,
                ) {
                  let up_ok = match v2_res {
                    Ok(o) => o.version == 2 && o.upgraded_from == Some(1)
                    Err(e) => {
                      notes.push("upgrade_v2_err:" + @debug.to_string(e))
                      false
                    }
                  }
                  checks.push(("schema_upgrade_ok", up_ok))
                  step3_fail_v3()
                }),
              )
            }),
          )
        }
      }
    }),
  )
}

///|
/// Suite 4B Phase 1: Commits ONE 8 MiB `Blob` (`8_388_608` bytes) AND ONE 8 MiB
/// `Uint8Array` (`8_388_608` bytes) into live IndexedDB and returns their SHA-256
/// checksums for verification after a genuine offline full-page reload (`SWB2-027`).
pub fn v2_idb_binary_write_8mib(
  db_name : String,
  on_done : (String) -> Unit,
) -> Unit {
  let eight_mib = 8388608
  let blob_bytes = v2_make_deterministic_bytes(eight_mib, 0x3a)
  let u8_bytes = v2_make_deterministic_bytes(eight_mib, 0xc5)
  let blob_sha = @idb.sha256_bytes(blob_bytes)
  let u8_sha = @idb.sha256_bytes(u8_bytes)

  let db = @idb.BrowserIndexedDb::new(client_id="offline-writer")
  let schema : @idb.IdbSchema = {
    db_name,
    version: 1,
    stores: [{ name: "blobs", key_path: None, indexes: [] }],
    migrations: [],
  }
  ignore(
    @idb.IndexedDbPort::open(db, schema, fn(_) { () }, fn(open_res) {
      match open_res {
        Err(e) =>
          on_done(
            v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
          )
        Ok(_) => {
          let plan = @idb.TxPlan::new(
            ["blobs"],
            ReadWrite,
            [
              Put(
                store="blobs",
                key=StringKey("blob_8m"),
                value=BlobVal(mime="application/octet-stream", data=blob_bytes),
              ),
              Put(
                store="blobs",
                key=StringKey("u8_8m"),
                value=BytesVal(u8_bytes),
              ),
            ],
            durability=StrictDurability,
          )
          ignore(
            @idb.IndexedDbPort::run_tx(db, plan, fn(tx_res) {
              @idb.IndexedDbPort::close(db)
              match tx_res {
                Err(e) =>
                  on_done(
                    v2_json_result(false, [
                      ("error", Json::string(@debug.to_string(e))),
                    ]),
                  )
                Ok(out) =>
                  on_done(
                    v2_json_result(out.committed, [
                      ("blob_len", Json::number(eight_mib.to_double())),
                      ("blob_sha256", Json::string(blob_sha)),
                      ("u8_len", Json::number(eight_mib.to_double())),
                      ("u8_sha256", Json::string(u8_sha)),
                      (
                        "revision",
                        Json::number(out.revision.revision.to_double()),
                      ),
                    ]),
                  )
              }
            }),
          )
        }
      }
    }),
  )
}

///|
/// Suite 4B Phase 2: Executed AFTER a genuine offline full-page reload
/// (`context.setOffline(true)` + `page.reload()`). Reads back the persisted
/// 8 MiB `Blob` and 8 MiB `Uint8Array` and verifies exact byte lengths and SHA-256!
pub fn v2_idb_binary_verify_8mib(
  db_name : String,
  expected_blob_sha : String,
  expected_u8_sha : String,
  on_done : (String) -> Unit,
) -> Unit {
  let eight_mib = 8388608
  let db = @idb.BrowserIndexedDb::new(client_id="offline-reader")
  let schema : @idb.IdbSchema = {
    db_name,
    version: 1,
    stores: [{ name: "blobs", key_path: None, indexes: [] }],
    migrations: [],
  }
  ignore(
    @idb.IndexedDbPort::open(db, schema, fn(_) { () }, fn(open_res) {
      match open_res {
        Err(e) =>
          on_done(
            v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
          )
        Ok(_) => {
          let plan = @idb.TxPlan::new(
            ["blobs"],
            ReadOnly,
            [
              Get(store="blobs", key=StringKey("blob_8m")),
              Get(store="blobs", key=StringKey("u8_8m")),
            ],
          )
          ignore(
            @idb.IndexedDbPort::run_tx(db, plan, fn(tx_res) {
              @idb.IndexedDbPort::close(db)
              match tx_res {
                Err(e) =>
                  on_done(
                    v2_json_result(false, [
                      ("error", Json::string(@debug.to_string(e))),
                    ]),
                  )
                Ok(out) => {
                  let (blob_ok, blob_len, blob_sha, blob_mime) = if out.results.length() >=
                    1 {
                    match out.results[0] {
                      ValueResult(Some(BlobVal(mime~, data~))) => {
                        let sha = @idb.sha256_bytes(data)
                        (
                          data.length() == eight_mib &&
                          sha == expected_blob_sha &&
                          mime == "application/octet-stream",
                          data.length(),
                          sha,
                          mime,
                        )
                      }
                      _ => (false, -1, "", "")
                    }
                  } else {
                    (false, -1, "", "")
                  }
                  let (u8_ok, u8_len, u8_sha) = if out.results.length() >= 2 {
                    match out.results[1] {
                      ValueResult(Some(BytesVal(data))) => {
                        let sha = @idb.sha256_bytes(data)
                        (
                          data.length() == eight_mib && sha == expected_u8_sha,
                          data.length(),
                          sha,
                        )
                      }
                      _ => (false, -1, "")
                    }
                  } else {
                    (false, -1, "")
                  }
                  on_done(
                    v2_json_result(blob_ok && u8_ok, [
                      ("blob_ok", Json::boolean(blob_ok)),
                      ("blob_len", Json::number(blob_len.to_double())),
                      ("blob_sha256", Json::string(blob_sha)),
                      ("blob_mime", Json::string(blob_mime)),
                      ("u8_ok", Json::boolean(u8_ok)),
                      ("u8_len", Json::number(u8_len.to_double())),
                      ("u8_sha256", Json::string(u8_sha)),
                    ]),
                  )
                }
              }
            }),
          )
        }
      }
    }),
  )
}

///|
let v2_tab_idb : Ref[@idb.BrowserIndexedDb?] = Ref(None)

///|
let v2_tab_notices : Ref[Array[String]] = Ref([])

///|
let v2_tab_vc_seen : Ref[Bool] = Ref(false)

///|
let v2_tab_sub_abort : Ref[@web.AbortHandle?] = Ref(None)

///|
/// Suite 4C (Two-Tab): Opens shared IndexedDB in current tab for live two-tab
/// `versionchange`, `BroadcastChannel` notices, dropped-notice durable reconciliation,
/// and Web Locks mutual exclusion (`SWB2-024`, `SWB2-028`).
pub fn v2_idb_tab_open(
  db_name : String,
  version : Int,
  client_id : String,
  on_done : (String) -> Unit,
) -> Unit {
  v2_tab_vc_seen.val = false
  v2_tab_notices.val = []
  let db = @idb.BrowserIndexedDb::new(client_id~)
  let stores : Array[@idb.StoreSpec] = [
    { name: "shared", key_path: None, indexes: [] },
  ]
  let migrations : Array[@idb.MigrationStep] = if version >= 2 {
    [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          PutRecord(
            store="shared",
            key=StringKey("upgraded"),
            value=TextVal("v2"),
          ),
        ],
      },
    ]
  } else {
    []
  }
  let schema : @idb.IdbSchema = { db_name, version, stores, migrations }
  ignore(
    @idb.IndexedDbPort::open(
      db,
      schema,
      fn(st) {
        match st {
          OpenVersionChange(..) => v2_tab_vc_seen.val = true
          OpenBlocked(..) => ()
        }
      },
      fn(res) {
        match res {
          Err(e) =>
            on_done(
              v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
            )
          Ok(o) => {
            v2_tab_idb.val = Some(db)
            on_done(
              v2_json_result(true, [
                ("version", Json::number(o.version.to_double())),
                ("epoch", Json::number(o.revision.epoch.to_double())),
                ("revision", Json::number(o.revision.revision.to_double())),
              ]),
            )
          }
        }
      },
    ),
  )
}

///|
#export_name("v2_idb_tab_subscribe")
pub fn v2_idb_tab_subscribe() -> Bool {
  match v2_tab_idb.val {
    None => false
    Some(db) => {
      let h = @idb.IndexedDbPort::subscribe_revisions(db, fn(n) {
        v2_tab_notices.val.push(
          n.sender_id +
          ":" +
          n.revision.epoch.to_string() +
          ":" +
          n.revision.revision.to_string(),
        )
      })
      v2_tab_sub_abort.val = Some(h)
      true
    }
  }
}

///|
#export_name("v2_idb_tab_unsubscribe")
pub fn v2_idb_tab_unsubscribe() -> Unit {
  match v2_tab_sub_abort.val {
    Some(h) => {
      h.abort()
      v2_tab_sub_abort.val = None
    }
    None => ()
  }
}

///|
#export_name("v2_idb_tab_poll_state")
pub fn v2_idb_tab_poll_state() -> String {
  let notices : Array[Json] = []
  for n in v2_tab_notices.val {
    notices.push(Json::string(n))
  }
  let rev = match v2_tab_idb.val {
    Some(db) => db.current_revision().revision
    None => -1
  }
  let is_open = match v2_tab_idb.val {
    Some(db) => db.is_open()
    None => false
  }
  v2_json_result(true, [
    ("versionchange_seen", Json::boolean(v2_tab_vc_seen.val)),
    ("is_open", Json::boolean(is_open)),
    ("revision", Json::number(rev.to_double())),
    ("notices", Json::array(notices)),
  ])
}

///|
pub fn v2_idb_tab_write(
  key : String,
  val : String,
  on_done : (String) -> Unit,
) -> Unit {
  match v2_tab_idb.val {
    None =>
      on_done(v2_json_result(false, [("error", Json::string("not_open"))]))
    Some(db) => {
      let plan = @idb.TxPlan::new(
        ["shared"],
        ReadWrite,
        [Put(store="shared", key=StringKey(key), value=TextVal(val))],
      )
      ignore(
        @idb.IndexedDbPort::run_tx(db, plan, fn(res) {
          match res {
            Err(e) =>
              on_done(
                v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
              )
            Ok(o) =>
              on_done(
                v2_json_result(o.committed, [
                  ("epoch", Json::number(o.revision.epoch.to_double())),
                  ("revision", Json::number(o.revision.revision.to_double())),
                ]),
              )
          }
        }),
      )
    }
  }
}

///|
pub fn v2_idb_tab_reconcile(on_done : (String) -> Unit) -> Unit {
  match v2_tab_idb.val {
    None =>
      on_done(v2_json_result(false, [("error", Json::string("not_open"))]))
    Some(db) =>
      ignore(
        @idb.IndexedDbPort::reconcile_revision(db, fn(res) {
          match res {
            Err(e) =>
              on_done(
                v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
              )
            Ok(o) =>
              on_done(
                v2_json_result(true, [
                  ("changed", Json::boolean(o.changed)),
                  ("prev_rev", Json::number(o.previous.revision.to_double())),
                  ("cur_rev", Json::number(o.current.revision.to_double())),
                  ("lost_storage", Json::boolean(o.lost_storage)),
                ]),
              )
          }
        }),
      )
  }
}

///|
pub fn v2_idb_tab_with_lock(
  lock_name : String,
  on_acquired : (() -> Unit) -> Unit,
  on_done : (String) -> Unit,
) -> Unit {
  let db = match v2_tab_idb.val {
    Some(d) => d
    None => @idb.BrowserIndexedDb::new(client_id="lock-client")
  }
  ignore(
    @idb.IndexedDbPort::with_exclusive_lock(db, lock_name, on_acquired, fn(
      res,
    ) {
      match res {
        Ok(_) => on_done(v2_json_result(true, []))
        Err(e) =>
          on_done(
            v2_json_result(false, [("error", Json::string(@debug.to_string(e)))]),
          )
      }
    }),
  )
}

///|
#export_name("v2_idb_tab_close")
pub fn v2_idb_tab_close() -> Unit {
  v2_idb_tab_unsubscribe()
  match v2_tab_idb.val {
    Some(db) => {
      @idb.IndexedDbPort::close(db)
      v2_tab_idb.val = None
    }
    None => ()
  }
}

///|
/// Opens `db_name` at `version`, observes `OpenBlocked`, and immediately cancels
/// via `AbortHandle::abort()` to verify `Err(Cancelled)` settlement (`SWB2-024`).
pub fn v2_idb_open_blocked_and_cancel(
  db_name : String,
  version : Int,
  on_done : (String) -> Unit,
) -> Unit {
  let db = @idb.BrowserIndexedDb::new(client_id="blocked-opener")
  let schema : @idb.IdbSchema = {
    db_name,
    version,
    stores: [{ name: "shared", key_path: None, indexes: [] }],
    migrations: [],
  }
  let handle_ref : Ref[@web.AbortHandle?] = Ref(None)
  let blocked_seen : Ref[Bool] = Ref(false)
  let h = @idb.IndexedDbPort::open(
    db,
    schema,
    fn(st) {
      match st {
        OpenBlocked(..) => {
          blocked_seen.val = true
          match handle_ref.val {
            Some(ah) => ah.abort()
            None => ()
          }
        }
        OpenVersionChange(..) => ()
      }
    },
    fn(res) {
      let cancelled_ok = match res {
        Err(Cancelled) => true
        _ => false
      }
      on_done(
        v2_json_result(blocked_seen.val && cancelled_ok, [
          ("blocked_seen", Json::boolean(blocked_seen.val)),
          ("cancelled_ok", Json::boolean(cancelled_ok)),
        ]),
      )
    },
  )
  handle_ref.val = Some(h)
  if blocked_seen.val {
    h.abort()
  }
}

///|
#export_name("v2_start_http_suite")
pub fn v2_start_http_suite(
  slot : String,
  origin : String,
  alt_origin : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_run_http_suite(origin, alt_origin, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_ws_suite")
pub fn v2_start_ws_suite(
  slot : String,
  origin : String,
  ws_url : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_run_ws_suite(origin, ws_url, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_sse_suite")
pub fn v2_start_sse_suite(
  slot : String,
  origin : String,
  sse_url : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_run_sse_suite(origin, sse_url, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_query_suite")
pub fn v2_start_query_suite(slot : String, origin : String) -> Unit {
  v2_clear_slot(slot)
  v2_run_query_suite(origin, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_core_suite")
pub fn v2_start_idb_core_suite(slot : String, db_name : String) -> Unit {
  v2_clear_slot(slot)
  v2_idb_core_suite(db_name, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_binary_write_8mib")
pub fn v2_start_idb_binary_write_8mib(
  slot : String,
  db_name : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_idb_binary_write_8mib(db_name, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_binary_verify_8mib")
pub fn v2_start_idb_binary_verify_8mib(
  slot : String,
  db_name : String,
  expected_blob_sha : String,
  expected_u8_sha : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_idb_binary_verify_8mib(
    db_name,
    expected_blob_sha,
    expected_u8_sha,
    fn(r) { v2_store_slot(slot, r) },
  )
}

///|
#export_name("v2_start_idb_tab_open")
pub fn v2_start_idb_tab_open(
  slot : String,
  db_name : String,
  version : Int,
  client_id : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_idb_tab_open(db_name, version, client_id, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_tab_write")
pub fn v2_start_idb_tab_write(
  slot : String,
  key : String,
  val : String,
) -> Unit {
  v2_clear_slot(slot)
  v2_idb_tab_write(key, val, fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_tab_reconcile")
pub fn v2_start_idb_tab_reconcile(slot : String) -> Unit {
  v2_clear_slot(slot)
  v2_idb_tab_reconcile(fn(r) { v2_store_slot(slot, r) })
}

///|
#export_name("v2_start_idb_open_blocked_and_cancel")
pub fn v2_start_idb_open_blocked_and_cancel(
  slot : String,
  db_name : String,
  version : Int,
) -> Unit {
  v2_clear_slot(slot)
  v2_idb_open_blocked_and_cancel(db_name, version, fn(r) {
    v2_store_slot(slot, r)
  })
}

///|
#export_name("v2_start_idb_tab_lock")
pub fn v2_start_idb_tab_lock(slot : String, lock_name : String) -> Unit {
  v2_clear_slot(slot)
  v2_lock_held.val = false
  v2_lock_release_fn.val = None
  v2_idb_tab_with_lock(
    lock_name,
    fn(release) {
      v2_lock_held.val = true
      v2_lock_release_fn.val = Some(release)
    },
    fn(r) {
      v2_lock_held.val = false
      v2_lock_release_fn.val = None
      v2_store_slot(slot, r)
    },
  )
}

///|
#export_name("v2_idb_tab_lock_is_held")
pub fn v2_idb_tab_lock_is_held() -> Bool {
  v2_lock_held.val
}

///|
#export_name("v2_idb_tab_lock_release")
pub fn v2_idb_tab_lock_release() -> Bool {
  match v2_lock_release_fn.val {
    Some(rel) => {
      v2_lock_release_fn.val = None
      v2_lock_held.val = false
      rel()
      true
    }
    None => false
  }
}
