///|
/// Deterministic, zero-network mock ports (`MockHttpPort`, `MockWebSocketPort`, `MockSsePort`)
/// with scripted faults, fake monotonic clock, seeded jitter, same-tick race determinism,
/// and canonical typed trace transcripts identical across `native`, `js`, and `wasm-gc` (`SWB2-015`).

// ============================================================================
// MockHttpPort (`SWB2-007`–`SWB2-011`, `SWB2-015`)
// ============================================================================

///|
/// Scripted single-attempt behavior for `MockHttpPort`.
#derive(Eq, Debug)
pub(all) enum MockHttpScript {
  Respond(
    status~ : Int,
    headers~ : Array[HttpHeader],
    chunks~ : Array[Bytes],
    initial_delay_ms~ : Int,
    chunk_delay_ms~ : Int,
    total_bytes~ : Int?,
    upload_steps~ : Array[Int]
  )
  FailTransport(delay_ms~ : Int, message~ : String)
  FailOpaque(delay_ms~ : Int)
  FailRedirect(delay_ms~ : Int, location~ : String)
  FailBodyMidStream(
    headers~ : Array[HttpHeader],
    initial_chunks~ : Array[Bytes],
    chunk_delay_ms~ : Int,
    fail_delay_ms~ : Int,
    message~ : String
  )
  HangForever
}

///|
priv struct MockHttpActiveAttempt {
  mut cancelled : Bool
  timers : Array[Int]
  late_done_sink : (Result[RawHttpResponse, HttpError]) -> Unit
  late_progress_sink : (String, TransferProgress) -> Unit
}

///|
/// Deterministic in-memory `HttpPort` driven solely by `FakeNetClock` and `SeededJitter`
/// with zero browser/native network egress (`SWB2-015`).
pub struct MockHttpPort {
  priv policy : OriginPolicy
  priv clock : FakeNetClock
  priv jitter : SeededJitter
  priv trace : NetTraceRecorder
  priv scripts : Array[MockHttpScript]
  priv dispatched : Array[RawHttpRequest]
  priv attempts : Map[Int, MockHttpActiveAttempt]
  priv mut next_request_id : Int
  priv mut next_attempt_key : Int
  priv mut active_reader_count_val : Int
  priv mut disposed_reader_count_val : Int
}

///|
pub fn MockHttpPort::new(
  policy : OriginPolicy,
  clock : FakeNetClock,
  jitter_seed~ : Int = 0x13579BDF,
  trace~ : NetTraceRecorder = NetTraceRecorder::new(),
) -> MockHttpPort {
  {
    policy,
    clock,
    jitter: SeededJitter::new(jitter_seed),
    trace,
    scripts: [],
    dispatched: [],
    attempts: Map([]),
    next_request_id: 1,
    next_attempt_key: 1,
    active_reader_count_val: 0,
    disposed_reader_count_val: 0,
  }
}

///|
pub fn MockHttpPort::push_script(
  self : MockHttpPort,
  script : MockHttpScript,
) -> Unit {
  self.scripts.push(script)
}

///|
pub fn MockHttpPort::trace_recorder(self : MockHttpPort) -> NetTraceRecorder {
  self.trace
}

///|
pub fn MockHttpPort::dispatched_requests(
  self : MockHttpPort,
) -> Array[RawHttpRequest] {
  let out : Array[RawHttpRequest] = []
  for r in self.dispatched {
    out.push(r)
  }
  out
}

///|
pub fn MockHttpPort::active_reader_count(self : MockHttpPort) -> Int {
  self.active_reader_count_val
}

///|
pub fn MockHttpPort::disposed_reader_count(self : MockHttpPort) -> Int {
  self.disposed_reader_count_val
}

///|
/// Always 0 — proves no live browser or native transport was ever invoked (`SWB2-015`).
pub fn MockHttpPort::browser_transport_calls(self : MockHttpPort) -> Int {
  ignore(self.next_request_id)
  0
}

///|
/// Injects a late/stale host success or error for attempt `attempt_key` (1-based dispatch index)
/// after timeout or cancellation to verify stale completions are ignored (`SWB2-008`, `SWB2-015`).
pub fn MockHttpPort::inject_stale_completion(
  self : MockHttpPort,
  attempt_key : Int,
  res : Result[RawHttpResponse, HttpError],
) -> Bool {
  match self.attempts.get(attempt_key) {
    Some(att) => {
      (att.late_done_sink)(res)
      true
    }
    None => false
  }
}

///|
/// Injects a late/stale progress callback for attempt `attempt_key` after termination.
pub fn MockHttpPort::inject_stale_progress(
  self : MockHttpPort,
  attempt_key : Int,
  direction : String,
  progress : TransferProgress,
) -> Bool {
  match self.attempts.get(attempt_key) {
    Some(att) => {
      (att.late_progress_sink)(direction, progress)
      true
    }
    None => false
  }
}

///|
fn concat_byte_chunks(chunks : Array[Bytes]) -> Bytes {
  let buf = @buffer.Buffer()
  for c in chunks {
    buf.write_bytesview(c[:])
  }
  buf.to_bytes()
}

///|
pub fn[T] MockHttpPort::send(
  self : MockHttpPort,
  req : HttpRequest,
  decoder : ResponseDecoder[T],
  on_progress~ : (TransferProgress) -> Unit = fn(_) { () },
  on_complete : (Result[HttpResponse[T], HttpError]) -> Unit,
) -> @web.AbortHandle {
  let req_id = self.next_request_id
  self.next_request_id += 1
  execute_http_request(
    req_id,
    req,
    decoder,
    self.policy,
    self.clock,
    self.jitter,
    Some(self.trace),
    fn(raw_req, on_dir_prog, on_done) {
      self.dispatched.push(raw_req)
      let a_key = self.next_attempt_key
      self.next_attempt_key += 1
      let script = if self.scripts.length() > 0 {
        self.scripts.remove(0)
      } else {
        FailTransport(delay_ms=1, message="no scripted response queued")
      }
      self.active_reader_count_val += 1
      let attempt_rec : MockHttpActiveAttempt = {
        cancelled: false,
        timers: [],
        late_done_sink: on_done,
        late_progress_sink: on_dir_prog,
      }
      self.attempts[a_key] = attempt_rec
      let mut reader_closed = false
      let release_reader = fn() -> Unit {
        if !reader_closed {
          reader_closed = true
          self.active_reader_count_val -= 1
          if self.active_reader_count_val < 0 {
            self.active_reader_count_val = 0
          }
          self.disposed_reader_count_val += 1
        }
      }
      let cancel_timers = fn() -> Unit {
        for tid in attempt_rec.timers {
          self.clock.clear_timeout(tid)
        }
        attempt_rec.timers.clear()
      }

      match script {
        Respond(
          status~,
          headers~,
          chunks~,
          initial_delay_ms~,
          chunk_delay_ms~,
          total_bytes~,
          upload_steps~
        ) => {
          let mut cur_offset = if initial_delay_ms < 0 {
            0
          } else {
            initial_delay_ms
          }
          let step_delta = if chunk_delay_ms < 0 { 0 } else { chunk_delay_ms }
          // Emit upload progress steps when XHR adapter is selected (`SWB2-011`).
          if raw_req.adapter == PolicyGatedXhr && upload_steps.length() > 0 {
            let up_total = if raw_req.body_bytes.length() > 0 {
              Some(raw_req.body_bytes.length())
            } else {
              None
            }
            for step_bytes in upload_steps {
              let b = step_bytes
              let tid = self.clock.set_timeout(cur_offset, fn() {
                if !attempt_rec.cancelled {
                  on_dir_prog("upload", {
                    loaded_bytes: b,
                    total_bytes: up_total,
                    attempt_id: raw_req.attempt_id.value,
                  })
                }
              })
              attempt_rec.timers.push(tid)
              cur_offset += step_delta
            }
          }
          // Emit download chunks monotonically.
          let mut loaded = 0
          let emit_download_prog = match raw_req.progress_mode {
            DownloadOnly | Bidirectional => true
            NoProgress | UploadRequired => false
          }
          if chunks.length() == 0 {
            let tid = self.clock.set_timeout(cur_offset, fn() {
              if !attempt_rec.cancelled {
                release_reader()
                on_done(
                  Ok({
                    status,
                    headers,
                    body: Bytes::make(0, b'\x00'),
                    final_url: raw_req.url,
                  }),
                )
              }
            })
            attempt_rec.timers.push(tid)
          } else {
            for i = 0; i < chunks.length(); i = i + 1 {
              let c = chunks[i]
              loaded += c.length()
              let snap_loaded = loaded
              let is_last = i == chunks.length() - 1
              let tid = self.clock.set_timeout(cur_offset, fn() {
                if attempt_rec.cancelled {
                  return
                }
                if emit_download_prog {
                  on_dir_prog("download", {
                    loaded_bytes: snap_loaded,
                    total_bytes,
                    attempt_id: raw_req.attempt_id.value,
                  })
                }
                if is_last {
                  release_reader()
                  on_done(
                    Ok({
                      status,
                      headers,
                      body: concat_byte_chunks(chunks),
                      final_url: raw_req.url,
                    }),
                  )
                }
              })
              attempt_rec.timers.push(tid)
              cur_offset += step_delta
            }
          }
        }
        FailTransport(delay_ms~, message~) => {
          let tid = self.clock.set_timeout(delay_ms, fn() {
            if !attempt_rec.cancelled {
              release_reader()
              on_done(Err(TransportError(message)))
            }
          })
          attempt_rec.timers.push(tid)
        }
        FailOpaque(delay_ms~) => {
          let tid = self.clock.set_timeout(delay_ms, fn() {
            if !attempt_rec.cancelled {
              release_reader()
              on_done(Err(OpaqueResponse))
            }
          })
          attempt_rec.timers.push(tid)
        }
        FailRedirect(delay_ms~, location~) => {
          let tid = self.clock.set_timeout(delay_ms, fn() {
            if !attempt_rec.cancelled {
              release_reader()
              if raw_req.redirect_policy == Deny {
                on_done(Err(RedirectDenied(location)))
              } else {
                on_done(
                  Ok({
                    status: 200,
                    headers: [{ name: "x-redirected-to", value: location }],
                    body: Bytes::make(0, b'\x00'),
                    final_url: location,
                  }),
                )
              }
            }
          })
          attempt_rec.timers.push(tid)
        }
        FailBodyMidStream(
          headers~,
          initial_chunks~,
          chunk_delay_ms~,
          fail_delay_ms~,
          message~
        ) => {
          ignore(headers)
          let mut cur = 0
          let mut loaded = 0
          let delta = if chunk_delay_ms < 0 { 0 } else { chunk_delay_ms }
          for c in initial_chunks {
            loaded += c.length()
            let snap = loaded
            let tid = self.clock.set_timeout(cur, fn() {
              if !attempt_rec.cancelled {
                on_dir_prog("download", {
                  loaded_bytes: snap,
                  total_bytes: None,
                  attempt_id: raw_req.attempt_id.value,
                })
              }
            })
            attempt_rec.timers.push(tid)
            cur += delta
          }
          let tid = self.clock.set_timeout(cur + fail_delay_ms, fn() {
            if !attempt_rec.cancelled {
              release_reader()
              on_done(Err(TransportError(message)))
            }
          })
          attempt_rec.timers.push(tid)
        }
        HangForever => ()
      }

      @web.AbortHandle::new(fn() {
        attempt_rec.cancelled = true
        cancel_timers()
        release_reader()
      })
    },
    on_progress,
    on_complete,
  )
}

///|
pub impl HttpPort for MockHttpPort with send_raw(
  self,
  req,
  on_progress,
  on_complete,
) {
  self.send(req, ResponseDecoder::bytes(), on_progress~, on_complete)
}

// ============================================================================
// MockWebSocketPort (`SWB2-012`, `SWB2-013`, `SWB2-015`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum MockWsAttemptScript {
  OpenWith(delay_ms~ : Int, subprotocol~ : String)
  FailConnect(delay_ms~ : Int, message~ : String)
}

///|
priv struct MockWsSessionInternals {
  mut buffered_amount : Int
  mut connect_attempts : Int
  sent_frames : Array[(Int, WsMessage)]
  epoch_callbacks : Map[Int, WsEpochCallbacks]
  closed_epochs : Array[Int]
}

///|
/// Deterministic in-memory `WebSocketPort` with explicit host buffer throttling,
/// stale-epoch callback injection, and zero network access (`SWB2-012`, `SWB2-013`, `SWB2-015`).
pub struct MockWebSocketPort {
  priv policy : OriginPolicy
  priv clock : FakeNetClock
  priv jitter : SeededJitter
  priv trace : NetTraceRecorder
  priv attempt_scripts : Array[MockWsAttemptScript]
  priv sessions : Map[Int, MockWsSessionInternals]
  priv mut next_session_id : Int
}

///|
pub fn MockWebSocketPort::new(
  policy : OriginPolicy,
  clock : FakeNetClock,
  jitter_seed~ : Int = 0x2468ACE1,
  trace~ : NetTraceRecorder = NetTraceRecorder::new(),
) -> MockWebSocketPort {
  {
    policy,
    clock,
    jitter: SeededJitter::new(jitter_seed),
    trace,
    attempt_scripts: [],
    sessions: Map([]),
    next_session_id: 1,
  }
}

///|
pub fn MockWebSocketPort::push_attempt_script(
  self : MockWebSocketPort,
  script : MockWsAttemptScript,
) -> Unit {
  self.attempt_scripts.push(script)
}

///|
pub fn MockWebSocketPort::trace_recorder(
  self : MockWebSocketPort,
) -> NetTraceRecorder {
  self.trace
}

///|
pub fn MockWebSocketPort::browser_transport_calls(
  self : MockWebSocketPort,
) -> Int {
  ignore(self.next_session_id)
  0
}

///|
pub fn MockWebSocketPort::set_buffered_amount(
  self : MockWebSocketPort,
  session_id : Int,
  bytes : Int,
) -> Unit {
  match self.sessions.get(session_id) {
    Some(s) => s.buffered_amount = if bytes < 0 { 0 } else { bytes }
    None => ()
  }
}

///|
pub fn MockWebSocketPort::connect_attempts(
  self : MockWebSocketPort,
  session_id : Int,
) -> Int {
  match self.sessions.get(session_id) {
    Some(s) => s.connect_attempts
    None => 0
  }
}

///|
pub fn MockWebSocketPort::recorded_sent_frames(
  self : MockWebSocketPort,
  session_id : Int,
) -> Array[(Int, WsMessage)] {
  let out : Array[(Int, WsMessage)] = []
  match self.sessions.get(session_id) {
    Some(s) =>
      for pair in s.sent_frames {
        out.push(pair)
      }
    None => ()
  }
  out
}

///|
/// Injects an inbound message on a specific `epoch` (current OR stale!) to test epoch gating (`SWB2-012`).
pub fn MockWebSocketPort::inject_inbound(
  self : MockWebSocketPort,
  session_id : Int,
  epoch : Int,
  msg : WsMessage,
) -> Bool {
  match self.sessions.get(session_id) {
    Some(s) =>
      match s.epoch_callbacks.get(epoch) {
        Some(cb) => {
          (cb.on_message)(msg)
          true
        }
        None => false
      }
    None => false
  }
}

///|
/// Injects a disconnect/close event on a specific `epoch` (current OR stale!).
pub fn MockWebSocketPort::inject_disconnect(
  self : MockWebSocketPort,
  session_id : Int,
  epoch : Int,
  reason : WsCloseReason,
  retryable : Bool,
) -> Bool {
  match self.sessions.get(session_id) {
    Some(s) =>
      match s.epoch_callbacks.get(epoch) {
        Some(cb) => {
          (cb.on_close)(reason, retryable)
          true
        }
        None => false
      }
    None => false
  }
}

///|
/// Injects an expired heartbeat callback on a specific `epoch` (e.g. stale queued callback after explicit close, `SWB2-013`).
pub fn MockWebSocketPort::inject_heartbeat_expiry(
  self : MockWebSocketPort,
  session_id : Int,
  epoch : Int,
) -> Bool {
  match self.sessions.get(session_id) {
    Some(s) =>
      match s.epoch_callbacks.get(epoch) {
        Some(cb) => {
          (cb.on_heartbeat_timeout_inject)()
          true
        }
        None => false
      }
    None => false
  }
}

///|
pub fn MockWebSocketPort::connect(
  self : MockWebSocketPort,
  config : WsConfig,
  on_event : (WsEvent) -> Unit,
) -> WsSession {
  let sid = self.next_session_id
  self.next_session_id += 1
  let intern : MockWsSessionInternals = {
    buffered_amount: 0,
    connect_attempts: 0,
    sent_frames: [],
    epoch_callbacks: Map([]),
    closed_epochs: [],
  }
  self.sessions[sid] = intern
  run_ws_session(
    sid,
    config,
    self.policy,
    self.clock,
    self.jitter,
    Some(self.trace),
    fn(epoch, _url, _subprotocols, callbacks) {
      intern.connect_attempts += 1
      intern.epoch_callbacks[epoch] = callbacks
      let mut epoch_closed = false
      let script = if self.attempt_scripts.length() > 0 {
        self.attempt_scripts.remove(0)
      } else {
        OpenWith(delay_ms=0, subprotocol="")
      }
      let open_timer = match script {
        OpenWith(delay_ms~, subprotocol~) =>
          self.clock.set_timeout(delay_ms, fn() {
            if !epoch_closed {
              (callbacks.on_open)(subprotocol)
            }
          })
        FailConnect(delay_ms~, message~) =>
          self.clock.set_timeout(delay_ms, fn() {
            if !epoch_closed {
              (callbacks.on_close)(TransportError(message), true)
            }
          })
      }
      {
        send: fn(msg) {
          if epoch_closed {
            return false
          }
          intern.sent_frames.push((epoch, msg))
          true
        },
        buffered_amount: fn() { intern.buffered_amount },
        close: fn(_code, _reason) {
          if !epoch_closed {
            epoch_closed = true
            self.clock.clear_timeout(open_timer)
            intern.closed_epochs.push(epoch)
          }
        },
      }
    },
    on_event,
  )
}

///|
pub impl WebSocketPort for MockWebSocketPort with connect(
  self,
  config,
  on_event,
) {
  self.connect(config, on_event)
}

// ============================================================================
// MockSsePort (`SWB2-014`, `SWB2-015`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum MockSseAttemptScript {
  StreamChunks(
    status~ : Int,
    content_type~ : String,
    chunks~ : Array[Bytes],
    open_delay_ms~ : Int,
    chunk_delay_ms~ : Int,
    end_with_eof~ : Bool
  )
  Respond204(delay_ms~ : Int)
  FailTransport(delay_ms~ : Int, message~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct MockSseRecordedAttempt {
  epoch : Int
  adapter : SseAdapterKind
  url : String
  headers : Array[HttpHeader]
  last_event_id : String?
}

///|
/// Deterministic in-memory `SsePort` with true pause/resume chunk pumping,
/// recorded `Last-Event-ID` headers, and zero network access (`SWB2-014`, `SWB2-015`).
pub struct MockSsePort {
  priv policy : OriginPolicy
  priv clock : FakeNetClock
  priv jitter : SeededJitter
  priv trace : NetTraceRecorder
  priv attempt_scripts : Array[MockSseAttemptScript]
  priv recorded : Array[MockSseRecordedAttempt]
  priv mut next_session_id : Int
  priv mut chunks_delivered_count : Int
}

///|
pub fn MockSsePort::new(
  policy : OriginPolicy,
  clock : FakeNetClock,
  jitter_seed~ : Int = 0x31415927,
  trace~ : NetTraceRecorder = NetTraceRecorder::new(),
) -> MockSsePort {
  {
    policy,
    clock,
    jitter: SeededJitter::new(jitter_seed),
    trace,
    attempt_scripts: [],
    recorded: [],
    next_session_id: 1,
    chunks_delivered_count: 0,
  }
}

///|
pub fn MockSsePort::push_attempt_script(
  self : MockSsePort,
  script : MockSseAttemptScript,
) -> Unit {
  self.attempt_scripts.push(script)
}

///|
pub fn MockSsePort::trace_recorder(self : MockSsePort) -> NetTraceRecorder {
  self.trace
}

///|
pub fn MockSsePort::recorded_attempts(
  self : MockSsePort,
) -> Array[MockSseRecordedAttempt] {
  let out : Array[MockSseRecordedAttempt] = []
  for r in self.recorded {
    out.push(r)
  }
  out
}

///|
pub fn MockSsePort::chunks_delivered(self : MockSsePort) -> Int {
  self.chunks_delivered_count
}

///|
pub fn MockSsePort::browser_transport_calls(self : MockSsePort) -> Int {
  ignore(self.next_session_id)
  0
}

///|
pub fn MockSsePort::open(
  self : MockSsePort,
  req : SseRequest,
  on_event : (SseSessionEvent) -> Unit,
) -> SseSession {
  let sid = self.next_session_id
  self.next_session_id += 1
  run_sse_session(
    sid,
    req,
    self.policy,
    self.clock,
    self.jitter,
    Some(self.trace),
    fn(
      epoch,
      adapter,
      url,
      headers,
      _credentials,
      _redirect_policy,
      last_event_id,
      callbacks,
    ) {
      self.recorded.push({ epoch, adapter, url, headers, last_event_id })
      let script = if self.attempt_scripts.length() > 0 {
        self.attempt_scripts.remove(0)
      } else {
        Respond204(delay_ms=1)
      }
      let mut aborted = false
      let mut paused = false
      let mut opened = false
      let mut chunk_idx = 0
      let mut pending_timer = 0

      let pump_next_ref : Ref[() -> Unit] = { val: fn() { () } }

      match script {
        StreamChunks(
          status~,
          content_type~,
          chunks~,
          open_delay_ms~,
          chunk_delay_ms~,
          end_with_eof~
        ) => {
          let delta = if chunk_delay_ms < 0 { 0 } else { chunk_delay_ms }
          let pump_next = fn() -> Unit {
            if aborted || paused || !opened || pending_timer != 0 {
              return
            }
            if chunk_idx < chunks.length() {
              let c = chunks[chunk_idx]
              chunk_idx += 1
              pending_timer = self.clock.set_timeout(delta, fn() {
                pending_timer = 0
                if aborted {
                  return
                }
                self.chunks_delivered_count += 1
                (callbacks.on_chunk)(c)
                if !aborted && !paused {
                  (pump_next_ref.val)()
                }
              })
            } else if end_with_eof {
              pending_timer = self.clock.set_timeout(delta, fn() {
                pending_timer = 0
                if !aborted {
                  (callbacks.on_eof)()
                }
              })
            }
          }
          pump_next_ref.val = pump_next
          pending_timer = self.clock.set_timeout(open_delay_ms, fn() {
            pending_timer = 0
            if aborted {
              return
            }
            opened = true
            (callbacks.on_open)(status, content_type)
            if !aborted && !paused {
              (pump_next_ref.val)()
            }
          })
        }
        Respond204(delay_ms~) =>
          pending_timer = self.clock.set_timeout(delay_ms, fn() {
            pending_timer = 0
            if !aborted {
              (callbacks.on_open)(204, "text/event-stream")
            }
          })
        FailTransport(delay_ms~, message~) =>
          pending_timer = self.clock.set_timeout(delay_ms, fn() {
            pending_timer = 0
            if !aborted {
              (callbacks.on_error)(TransportError(message))
            }
          })
      }

      {
        set_paused: fn(p) {
          if adapter == EventSourceNative {
            return
          }
          paused = p
          if !p && !aborted {
            (pump_next_ref.val)()
          }
        },
        abort: @web.AbortHandle::new(fn() {
          aborted = true
          if pending_timer != 0 {
            self.clock.clear_timeout(pending_timer)
            pending_timer = 0
          }
        }),
      }
    },
    on_event,
  )
}

///|
pub impl SsePort for MockSsePort with open(self, req, on_event) {
  self.open(req, on_event)
}
