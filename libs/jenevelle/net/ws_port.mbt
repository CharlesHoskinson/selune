///|
/// Typed `WebSocketPort`, independently bounded inbound/outbound FIFO queues,
/// `StreamEpoch` callback scoping, application-level heartbeat, and bounded reconnect
/// without silent replay (`SWB2-012`, `SWB2-013`).

///|
#derive(Eq, Debug)
pub(all) enum WsMessage {
  Text(String)
  Binary(Bytes)
}

///|
pub fn WsMessage::encoded_byte_len(self : WsMessage) -> Int {
  match self {
    Text(s) => net_utf8_byte_len(s)
    Binary(b) => b.length()
  }
}

///|
/// Typed WebSocket frame codec (`SWB2-012`).
pub(all) struct WsCodec[T] {
  encode : (T) -> Result[WsMessage, String]
  decode : (WsMessage) -> Result[T, String]
}

///|
pub fn WsCodec::text() -> WsCodec[String] {
  {
    encode: fn(s) { Ok(Text(s)) },
    decode: fn(m) {
      match m {
        Text(s) => Ok(s)
        Binary(_) => Err("expected text WebSocket frame, got binary")
      }
    },
  }
}

///|
pub fn WsCodec::binary() -> WsCodec[Bytes] {
  {
    encode: fn(b) { Ok(Binary(b)) },
    decode: fn(m) {
      match m {
        Binary(b) => Ok(b)
        Text(_) => Err("expected binary WebSocket frame, got text")
      }
    },
  }
}

///|
pub fn WsCodec::json() -> WsCodec[Json] {
  {
    encode: fn(j) { Ok(Text(j.stringify())) },
    decode: fn(m) {
      match m {
        Text(s) =>
          try Ok(@json.parse(s)) catch {
            err => Err("malformed JSON WebSocket frame: " + err.to_string())
          }
        Binary(_) => Err("expected JSON text WebSocket frame, got binary")
      }
    },
  }
}

///|
/// Independent count, byte, frame, and host-buffer watermarks (`SWB2-012`).
#derive(Eq, Debug)
pub(all) struct WsQueueLimits {
  max_outbound_messages : Int
  max_outbound_bytes : Int
  max_inbound_messages : Int
  max_inbound_bytes : Int
  max_frame_bytes : Int
  outbound_high_water_bytes : Int
  outbound_low_water_bytes : Int
}

///|
pub fn WsQueueLimits::default() -> WsQueueLimits {
  {
    max_outbound_messages: 128,
    max_outbound_bytes: 1048576,
    max_inbound_messages: 128,
    max_inbound_bytes: 1048576,
    max_frame_bytes: 262144,
    outbound_high_water_bytes: 524288,
    outbound_low_water_bytes: 131072,
  }
}

///|
/// Application-level heartbeat configuration (`SWB2-013`).
#derive(Eq, Debug)
pub(all) struct WsHeartbeatConfig {
  enabled : Bool
  interval_ms : Int
  timeout_ms : Int
  ping_payload : WsMessage
  expected_pong : WsMessage
}

///|
pub fn WsHeartbeatConfig::disabled() -> WsHeartbeatConfig {
  {
    enabled: false,
    interval_ms: 0,
    timeout_ms: 0,
    ping_payload: Text("ping"),
    expected_pong: Text("pong"),
  }
}

///|
pub fn WsHeartbeatConfig::app_level(
  interval_ms~ : Int = 15000,
  timeout_ms~ : Int = 5000,
  ping_payload~ : WsMessage = Text("{\"type\":\"ping\"}"),
  expected_pong~ : WsMessage = Text("{\"type\":\"pong\"}"),
) -> WsHeartbeatConfig {
  { enabled: true, interval_ms, timeout_ms, ping_payload, expected_pong }
}

///|
/// Bounded reconnect backoff policy (`SWB2-013`).
#derive(Eq, Debug)
pub(all) struct WsReconnectConfig {
  enabled : Bool
  max_attempts : Int
  initial_delay_ms : Int
  max_delay_ms : Int
  jitter_percent : Int
}

///|
pub fn WsReconnectConfig::disabled() -> WsReconnectConfig {
  {
    enabled: false,
    max_attempts: 0,
    initial_delay_ms: 0,
    max_delay_ms: 0,
    jitter_percent: 0,
  }
}

///|
pub fn WsReconnectConfig::bounded(
  max_attempts~ : Int = 5,
  initial_delay_ms~ : Int = 250,
  max_delay_ms~ : Int = 10000,
  jitter_percent~ : Int = 0,
) -> WsReconnectConfig {
  {
    enabled: true,
    max_attempts: if max_attempts < 0 { 0 } else { max_attempts },
    initial_delay_ms: if initial_delay_ms < 0 { 0 } else { initial_delay_ms },
    max_delay_ms: if max_delay_ms < 0 { 0 } else { max_delay_ms },
    jitter_percent,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct WsConfig {
  url : String
  subprotocols : Array[String]
  credentials : CredentialsMode
  limits : WsQueueLimits
  heartbeat : WsHeartbeatConfig
  reconnect : WsReconnectConfig
}

///|
pub fn WsConfig::new(
  url : String,
  subprotocols~ : Array[String] = [],
  credentials~ : CredentialsMode = SameOrigin,
  limits~ : WsQueueLimits = WsQueueLimits::default(),
  heartbeat~ : WsHeartbeatConfig = WsHeartbeatConfig::disabled(),
  reconnect~ : WsReconnectConfig = WsReconnectConfig::disabled(),
) -> WsConfig {
  { url, subprotocols, credentials, limits, heartbeat, reconnect }
}

///|
#derive(Eq, Debug)
pub(all) enum WsState {
  Connecting
  Open
  Closing
  ReconnectWait
  Closed
}

///|
#derive(Eq, Debug)
pub(all) enum WsSendResult {
  Accepted
  QueueFull
  FrameTooLarge
  NotOpen
  CodecError(String)
}

///|
#derive(Eq, Debug)
pub(all) enum WsCloseReason {
  NormalClose(code~ : Int, reason~ : String)
  ExplicitClose
  InboundQueueOverflow
  HeartbeatTimeout
  SubprotocolMismatch(expected~ : Array[String], actual~ : String)
  CodecError(String)
  PolicyDenied(String)
  TransportError(String)
  ReconnectExhausted
  UnsupportedTarget(String)
}

///|
pub fn WsCloseReason::trace_tag(self : WsCloseReason) -> String {
  match self {
    NormalClose(code~, ..) => "NormalClose(" + code.to_string() + ")"
    ExplicitClose => "ExplicitClose"
    InboundQueueOverflow => "InboundQueueOverflow"
    HeartbeatTimeout => "HeartbeatTimeout"
    SubprotocolMismatch(actual~, ..) => "SubprotocolMismatch(" + actual + ")"
    CodecError(msg) => "CodecError(" + msg + ")"
    PolicyDenied(msg) => "PolicyDenied(" + msg + ")"
    TransportError(msg) => "TransportError(" + msg + ")"
    ReconnectExhausted => "ReconnectExhausted"
    UnsupportedTarget(msg) => "UnsupportedTarget(" + msg + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum WsEvent {
  Opened(epoch~ : StreamEpoch, subprotocol~ : String)
  Message(epoch~ : StreamEpoch, message~ : WsMessage)
  Reconnecting(epoch~ : StreamEpoch, delay_ms~ : Int)
  Closed(epoch~ : StreamEpoch, reason~ : WsCloseReason)
}

///|
/// Low-level transport operations for one WebSocket connection epoch.
pub(all) struct WsEpochTransport {
  send : (WsMessage) -> Bool
  buffered_amount : () -> Int
  close : (Int, String) -> Unit
}

///|
/// Epoch-scoped callback sink exposed to a WebSocket transport (live or mock).
pub(all) struct WsEpochCallbacks {
  on_open : (String) -> Unit
  on_message : (WsMessage) -> Unit
  on_close : (WsCloseReason, Bool) -> Unit
  on_heartbeat_timeout_inject : () -> Unit
}

///|
/// Active WebSocket session handle owning bounded FIFO queues, heartbeat, and reconnect (`SWB2-012`, `SWB2-013`).
pub struct WsSession {
  priv session_id : Int
  priv get_state : () -> WsState
  priv get_epoch : () -> StreamEpoch
  priv send_fn : (WsMessage) -> WsSendResult
  priv close_fn : () -> Unit
  priv flush_outbound_fn : () -> Int
  priv set_inbound_paused_fn : (Bool) -> Unit
  priv drain_inbound_fn : () -> Array[WsMessage]
  priv outbound_len_fn : () -> Int
  priv outbound_bytes_fn : () -> Int
  priv inbound_len_fn : () -> Int
  priv inbound_bytes_fn : () -> Int
  priv abort_handle_val : @web.AbortHandle
}

///|
pub fn WsSession::session_id(self : WsSession) -> Int {
  self.session_id
}

///|
pub fn WsSession::state(self : WsSession) -> WsState {
  (self.get_state)()
}

///|
pub fn WsSession::current_epoch(self : WsSession) -> StreamEpoch {
  (self.get_epoch)()
}

///|
pub fn WsSession::send(self : WsSession, msg : WsMessage) -> WsSendResult {
  (self.send_fn)(msg)
}

///|
pub fn[T] WsSession::send_typed(
  self : WsSession,
  codec : WsCodec[T],
  value : T,
) -> WsSendResult {
  match (codec.encode)(value) {
    Ok(msg) => (self.send_fn)(msg)
    Err(e) => CodecError(e)
  }
}

///|
pub fn WsSession::close(self : WsSession) -> Unit {
  (self.close_fn)()
}

///|
/// Attempts to drain queued outbound FIFO frames into the host transport respecting `bufferedAmount`.
pub fn WsSession::flush_outbound(self : WsSession) -> Int {
  (self.flush_outbound_fn)()
}

///|
pub fn WsSession::set_inbound_paused(self : WsSession, paused : Bool) -> Unit {
  (self.set_inbound_paused_fn)(paused)
}

///|
pub fn WsSession::drain_inbound(self : WsSession) -> Array[WsMessage] {
  (self.drain_inbound_fn)()
}

///|
pub fn WsSession::outbound_queue_len(self : WsSession) -> Int {
  (self.outbound_len_fn)()
}

///|
pub fn WsSession::outbound_queued_bytes(self : WsSession) -> Int {
  (self.outbound_bytes_fn)()
}

///|
pub fn WsSession::inbound_queue_len(self : WsSession) -> Int {
  (self.inbound_len_fn)()
}

///|
pub fn WsSession::inbound_queued_bytes(self : WsSession) -> Int {
  (self.inbound_bytes_fn)()
}

///|
pub fn WsSession::abort_handle(self : WsSession) -> @web.AbortHandle {
  self.abort_handle_val
}

///|
/// Typed WebSocket port trait (`SWB2-012`, `SWB2-013`).
pub(open) trait WebSocketPort {
  connect(Self, config : WsConfig, on_event : (WsEvent) -> Unit) -> WsSession
}

///|
/// Shared pure-MoonBit WebSocket session state machine used by both `BrowserWebSocketPort`
/// and `MockWebSocketPort`.
pub fn[C : NetClock] run_ws_session(
  session_id : Int,
  config : WsConfig,
  policy : OriginPolicy,
  clock : C,
  jitter : SeededJitter,
  trace : NetTraceRecorder?,
  open_epoch : (Int, String, Array[String], WsEpochCallbacks) -> WsEpochTransport,
  on_event : (WsEvent) -> Unit,
) -> WsSession {
  let rec = fn(ev : NetTraceEvent) -> Unit {
    match trace {
      Some(t) => t.record(ev)
      None => ()
    }
  }
  let mut state : WsState = Connecting
  let mut current_epoch = 0
  let mut explicitly_closed = false
  let mut terminal_emitted = false
  let mut reconnect_attempts_used = 0
  let max_delay_cap = if config.reconnect.max_delay_ms < 0 {
    0
  } else {
    config.reconnect.max_delay_ms
  }
  let mut next_reconnect_delay = if config.reconnect.initial_delay_ms < 0 {
    0
  } else if config.reconnect.initial_delay_ms > max_delay_cap {
    max_delay_cap
  } else {
    config.reconnect.initial_delay_ms
  }
  let mut hb_interval_timer = 0
  let mut hb_timeout_timer = 0
  let mut reconnect_timer = 0
  let mut active_transport : WsEpochTransport? = None
  let mut outbound_throttled = false
  let outbound_queue : Array[WsMessage] = []
  let mut outbound_bytes = 0
  let inbound_queue : Array[WsMessage] = []
  let mut inbound_bytes = 0
  let mut inbound_paused = false

  let clear_all_timers = fn() -> Unit {
    if hb_interval_timer != 0 {
      clock.clear_timeout(hb_interval_timer)
      hb_interval_timer = 0
    }
    if hb_timeout_timer != 0 {
      clock.clear_timeout(hb_timeout_timer)
      hb_timeout_timer = 0
    }
    if reconnect_timer != 0 {
      clock.clear_timeout(reconnect_timer)
      reconnect_timer = 0
    }
  }

  let discard_outbound_queue = fn(epoch : Int) -> Unit {
    let n = outbound_queue.length()
    if n > 0 {
      outbound_queue.clear()
      outbound_bytes = 0
      outbound_throttled = false
      rec(WsOldMessagesDiscarded(session_id~, epoch~, count=n, at_ms=clock.now_ms()))
    }
  }

  let discard_inbound_queue = fn() -> Unit {
    if inbound_queue.length() > 0 || inbound_bytes != 0 {
      inbound_queue.clear()
      inbound_bytes = 0
    }
  }

  let close_active_transport = fn(code : Int, reason : String) -> Unit {
    match active_transport {
      Some(tr) => {
        active_transport = None
        (tr.close)(code, reason)
      }
      None => ()
    }
  }

  let emit_terminal_close = fn(reason : WsCloseReason) -> Unit {
    if terminal_emitted {
      return
    }
    terminal_emitted = true
    state = Closed
    clear_all_timers()
    discard_outbound_queue(current_epoch)
    discard_inbound_queue()
    close_active_transport(1000, reason.trace_tag())
    rec(
      WsClosed(
        session_id~,
        epoch=current_epoch,
        reason=reason.trace_tag(),
        at_ms=clock.now_ms(),
      ),
    )
    on_event(Closed(epoch={ value: current_epoch }, reason~))
  }

  // Pre-I/O URL, origin, and credential authorization (`SWB2-010`).
  let parsed = match
    authorize_ws_url(config.url, config.credentials, policy) {
    Ok(p) => p
    Err(err_msg) => {
      emit_terminal_close(PolicyDenied(err_msg))
      return {
        session_id,
        get_state: fn() { Closed },
        get_epoch: fn() { { value: 0 } },
        send_fn: fn(_) { NotOpen },
        close_fn: fn() { () },
        flush_outbound_fn: fn() { 0 },
        set_inbound_paused_fn: fn(_) { () },
        drain_inbound_fn: fn() { [] },
        outbound_len_fn: fn() { 0 },
        outbound_bytes_fn: fn() { 0 },
        inbound_len_fn: fn() { 0 },
        inbound_bytes_fn: fn() { 0 },
        abort_handle_val: @web.AbortHandle::noop(),
      }
    }
  }

  let flush_outbound = fn() -> Int {
    if state != Open || explicitly_closed || terminal_emitted {
      return 0
    }
    let tr = match active_transport {
      Some(t) => t
      None => return 0
    }
    let mut sent_count = 0
    while outbound_queue.length() > 0 && state == Open {
      let buffered = (tr.buffered_amount)()
      if outbound_throttled {
        if buffered > config.limits.outbound_low_water_bytes {
          break
        }
        outbound_throttled = false
      }
      let next_msg = outbound_queue[0]
      let next_bytes = next_msg.encoded_byte_len()
      if config.limits.outbound_high_water_bytes > 0 &&
        buffered > 0 &&
        buffered + next_bytes > config.limits.outbound_high_water_bytes {
        outbound_throttled = true
        break
      }
      let msg = outbound_queue.remove(0)
      outbound_bytes -= next_bytes
      if outbound_bytes < 0 {
        outbound_bytes = 0
      }
      let ok = (tr.send)(msg)
      if ok {
        sent_count += 1
        rec(
          WsSent(
            session_id~,
            epoch=current_epoch,
            bytes=next_bytes,
            at_ms=clock.now_ms(),
          ),
        )
      } else {
        // Put frame back at front if transport momentarily refused send.
        outbound_queue.insert(0, msg)
        outbound_bytes += next_bytes
        outbound_throttled = true
        break
      }
    }
    sent_count
  }

  let drain_inbound_to_caller = fn() -> Array[WsMessage] {
    let delivered : Array[WsMessage] = []
    while inbound_queue.length() > 0 {
      let msg = inbound_queue.remove(0)
      let m_bytes = msg.encoded_byte_len()
      inbound_bytes -= m_bytes
      if inbound_bytes < 0 {
        inbound_bytes = 0
      }
      delivered.push(msg)
    }
    delivered
  }

  let connect_next_ref : Ref[() -> Unit] = { val: fn() { () } }
  let arm_heartbeat_ref : Ref[(Int) -> Unit] = { val: fn(_) { () } }

  let handle_disconnect = fn(
    epoch : Int,
    reason : WsCloseReason,
    retryable : Bool,
  ) -> Unit {
    if explicitly_closed || terminal_emitted {
      rec(
        WsStaleIgnored(
          session_id~,
          stale_epoch=epoch,
          current_epoch~,
          kind="close_after_terminal",
          at_ms=clock.now_ms(),
        ),
      )
      return
    }
    if epoch != current_epoch {
      rec(
        WsStaleIgnored(
          session_id~,
          stale_epoch=epoch,
          current_epoch~,
          kind="close",
          at_ms=clock.now_ms(),
        ),
      )
      return
    }
    // Guard against stale close events from a socket already superseded by heartbeat
    // expiry / reconnect scheduling (`SWB2-013`).
    if state == ReconnectWait || state == Closing || state == Closed {
      rec(
        WsStaleIgnored(
          session_id~,
          stale_epoch=epoch,
          current_epoch~,
          kind="close_during_reconnect_wait",
          at_ms=clock.now_ms(),
        ),
      )
      return
    }
    let eligible_reason = match reason {
      ExplicitClose
      | InboundQueueOverflow
      | PolicyDenied(_)
      | SubprotocolMismatch(..)
      | UnsupportedTarget(_)
      | NormalClose(..) => false
      HeartbeatTimeout | TransportError(_) | CodecError(_) | ReconnectExhausted =>
        retryable
    }
    let will_reconnect = config.reconnect.enabled &&
      eligible_reason &&
      reconnect_attempts_used < config.reconnect.max_attempts
    // Transition state BEFORE closing active transport so even a synchronous close
    // callback cannot cancel the scheduled reconnect or spend an extra attempt.
    state = if will_reconnect { ReconnectWait } else { Closing }
    clear_all_timers()
    close_active_transport(1006, reason.trace_tag())
    // Zero silent replay: discard old-session queued outbound messages on disconnect (`SWB2-013`).
    discard_outbound_queue(epoch)
    // Clear paused inbound frames & charges so old-epoch frames never leak onto the next epoch (`SWB2-012`).
    discard_inbound_queue()

    if will_reconnect {
      reconnect_attempts_used += 1
      let base_delay = next_reconnect_delay
      let safe_cap = if max_delay_cap < 0 { 0 } else { max_delay_cap }
      let safe_delay = if base_delay < 0 {
        0
      } else if base_delay > safe_cap {
        safe_cap
      } else {
        base_delay
      }
      next_reconnect_delay = @proofs.grow_retry_delay(safe_delay, safe_cap)
      let delay = jitter.apply_jitter(
        base_delay,
        config.reconnect.jitter_percent,
        max_delay_cap,
      )
      let next_ep = current_epoch + 1
      rec(
        WsReconnectScheduled(
          session_id~,
          next_epoch=next_ep,
          delay_ms=delay,
          at_ms=clock.now_ms(),
        ),
      )
      on_event(Reconnecting(epoch={ value: next_ep }, delay_ms=delay))
      let scheduled_from_epoch = current_epoch
      reconnect_timer = clock.set_timeout(delay, fn() {
        reconnect_timer = 0
        if explicitly_closed ||
          terminal_emitted ||
          current_epoch != scheduled_from_epoch {
          rec(
            WsStaleIgnored(
              session_id~,
              stale_epoch=scheduled_from_epoch,
              current_epoch~,
              kind="reconnect_timer",
              at_ms=clock.now_ms(),
            ),
          )
          return
        }
        (connect_next_ref.val)()
      })
    } else if config.reconnect.enabled && eligible_reason {
      emit_terminal_close(ReconnectExhausted)
    } else {
      emit_terminal_close(reason)
    }
  }

  let on_heartbeat_expired = fn(epoch : Int) -> Unit {
    if explicitly_closed || terminal_emitted || epoch != current_epoch || state != Open {
      rec(
        WsStaleIgnored(
          session_id~,
          stale_epoch=epoch,
          current_epoch~,
          kind="heartbeat_timeout",
          at_ms=clock.now_ms(),
        ),
      )
      return
    }
    rec(WsHeartbeatExpired(session_id~, epoch~, at_ms=clock.now_ms()))
    handle_disconnect(epoch, HeartbeatTimeout, true)
  }

  let arm_heartbeat = fn(epoch : Int) -> Unit {
    if !config.heartbeat.enabled ||
      explicitly_closed ||
      terminal_emitted ||
      epoch != current_epoch ||
      state != Open {
      return
    }
    if hb_interval_timer != 0 {
      clock.clear_timeout(hb_interval_timer)
      hb_interval_timer = 0
    }
    let interval = if config.heartbeat.interval_ms < 1 {
      1
    } else {
      config.heartbeat.interval_ms
    }
    hb_interval_timer = clock.set_timeout(interval, fn() {
      hb_interval_timer = 0
      if explicitly_closed || terminal_emitted || epoch != current_epoch || state != Open {
        rec(
          WsStaleIgnored(
            session_id~,
            stale_epoch=epoch,
            current_epoch~,
            kind="heartbeat_interval",
            at_ms=clock.now_ms(),
          ),
        )
        return
      }
      match active_transport {
        Some(tr) => {
          ignore((tr.send)(config.heartbeat.ping_payload))
          rec(WsHeartbeatSent(session_id~, epoch~, at_ms=clock.now_ms()))
          let hb_to = if config.heartbeat.timeout_ms < 1 {
            1
          } else {
            config.heartbeat.timeout_ms
          }
          hb_timeout_timer = clock.set_timeout(hb_to, fn() {
            hb_timeout_timer = 0
            on_heartbeat_expired(epoch)
          })
        }
        None => ()
      }
    })
  }
  arm_heartbeat_ref.val = arm_heartbeat

  let connect_next = fn() -> Unit {
    if explicitly_closed || terminal_emitted {
      return
    }
    current_epoch += 1
    let epoch = current_epoch
    state = Connecting
    outbound_throttled = false
    rec(
      WsConnecting(
        session_id~,
        epoch~,
        url=parsed.redacted_url,
        at_ms=clock.now_ms(),
      ),
    )
    let callbacks : WsEpochCallbacks = {
      on_open: fn(negotiated_subprotocol) {
        if explicitly_closed || terminal_emitted || epoch != current_epoch {
          rec(
            WsStaleIgnored(
              session_id~,
              stale_epoch=epoch,
              current_epoch~,
              kind="open",
              at_ms=clock.now_ms(),
            ),
          )
          return
        }
        if config.subprotocols.length() > 0 &&
          !string_array_contains(config.subprotocols, negotiated_subprotocol) {
          emit_terminal_close(
            SubprotocolMismatch(
              expected=config.subprotocols,
              actual=negotiated_subprotocol,
            ),
          )
          return
        }
        state = Open
        // Reset reconnect attempt counter and backoff on clean open so healthy
        // lifetime recycles do not exhaust the reconnect budget (`SWB2-013`).
        reconnect_attempts_used = 0
        next_reconnect_delay = if config.reconnect.initial_delay_ms < 0 {
          0
        } else if config.reconnect.initial_delay_ms > max_delay_cap {
          max_delay_cap
        } else {
          config.reconnect.initial_delay_ms
        }
        rec(
          WsOpened(
            session_id~,
            epoch~,
            subprotocol=negotiated_subprotocol,
            at_ms=clock.now_ms(),
          ),
        )
        on_event(Opened(epoch={ value: epoch }, subprotocol=negotiated_subprotocol))
        (arm_heartbeat_ref.val)(epoch)
      },
      on_message: fn(msg) {
        if explicitly_closed ||
          terminal_emitted ||
          epoch != current_epoch ||
          state != Open {
          rec(
            WsStaleIgnored(
              session_id~,
              stale_epoch=epoch,
              current_epoch~,
              kind="message",
              at_ms=clock.now_ms(),
            ),
          )
          return
        }
        // Intercept application-level heartbeat reply before consuming inbound app budget.
        if config.heartbeat.enabled && msg == config.heartbeat.expected_pong {
          if hb_timeout_timer != 0 {
            clock.clear_timeout(hb_timeout_timer)
            hb_timeout_timer = 0
          }
          (arm_heartbeat_ref.val)(epoch)
          return
        }
        let msg_bytes = msg.encoded_byte_len()
        if config.limits.max_frame_bytes > 0 &&
          msg_bytes > config.limits.max_frame_bytes {
          emit_terminal_close(InboundQueueOverflow)
          return
        }
        if inbound_queue.length() >= config.limits.max_inbound_messages {
          emit_terminal_close(InboundQueueOverflow)
          return
        }
        let (admitted, next_in_bytes) = if config.limits.max_inbound_bytes < 0 ||
          inbound_bytes < 0 ||
          msg_bytes < 0 ||
          inbound_bytes > config.limits.max_inbound_bytes {
          (false, inbound_bytes)
        } else {
          @proofs.admit_charged_bytes(
            inbound_bytes,
            config.limits.max_inbound_bytes,
            msg_bytes,
          )
        }
        if !admitted {
          emit_terminal_close(InboundQueueOverflow)
          return
        }
        inbound_queue.push(msg)
        inbound_bytes = next_in_bytes
        rec(
          WsReceived(
            session_id~,
            epoch~,
            bytes=msg_bytes,
            at_ms=clock.now_ms(),
          ),
        )
        if !inbound_paused {
          let batch = drain_inbound_to_caller()
          for m in batch {
            if explicitly_closed || terminal_emitted || epoch != current_epoch {
              break
            }
            on_event(Message(epoch={ value: epoch }, message=m))
          }
        }
      },
      on_close: fn(reason, retryable) {
        handle_disconnect(epoch, reason, retryable)
      },
      on_heartbeat_timeout_inject: fn() { on_heartbeat_expired(epoch) },
    }
    let tr = open_epoch(epoch, parsed.canonical_url, config.subprotocols, callbacks)
    if explicitly_closed || terminal_emitted || epoch != current_epoch {
      (tr.close)(1000, "superseded")
    } else {
      active_transport = Some(tr)
    }
  }
  connect_next_ref.val = connect_next
  connect_next()

  let do_send = fn(msg : WsMessage) -> WsSendResult {
    if state != Open || explicitly_closed || terminal_emitted {
      rec(WsSendRejected(session_id~, reason="NotOpen", at_ms=clock.now_ms()))
      return NotOpen
    }
    let msg_bytes = msg.encoded_byte_len()
    if config.limits.max_frame_bytes > 0 &&
      msg_bytes > config.limits.max_frame_bytes {
      rec(
        WsSendRejected(session_id~, reason="FrameTooLarge", at_ms=clock.now_ms()),
      )
      return FrameTooLarge
    }
    if outbound_queue.length() >= config.limits.max_outbound_messages {
      rec(WsSendRejected(session_id~, reason="QueueFull", at_ms=clock.now_ms()))
      return QueueFull
    }
    let (admitted, next_out_bytes) = if config.limits.max_outbound_bytes < 0 ||
      outbound_bytes < 0 ||
      msg_bytes < 0 ||
      outbound_bytes > config.limits.max_outbound_bytes {
      (false, outbound_bytes)
    } else {
      @proofs.admit_charged_bytes(
        outbound_bytes,
        config.limits.max_outbound_bytes,
        msg_bytes,
      )
    }
    if !admitted {
      rec(WsSendRejected(session_id~, reason="QueueFull", at_ms=clock.now_ms()))
      return QueueFull
    }
    outbound_queue.push(msg)
    outbound_bytes = next_out_bytes
    ignore(flush_outbound())
    Accepted
  }

  let do_close = fn() -> Unit {
    if explicitly_closed {
      return
    }
    explicitly_closed = true
    if !terminal_emitted {
      state = Closing
      emit_terminal_close(ExplicitClose)
    } else {
      clear_all_timers()
      close_active_transport(1000, "ExplicitClose")
    }
  }

  let abort_h = @web.AbortHandle::new(do_close)

  {
    session_id,
    get_state: fn() { state },
    get_epoch: fn() { { value: current_epoch } },
    send_fn: do_send,
    close_fn: do_close,
    flush_outbound_fn: flush_outbound,
    set_inbound_paused_fn: fn(paused) {
      inbound_paused = paused
      if !paused && !explicitly_closed && !terminal_emitted && state == Open {
        let ep = current_epoch
        let batch = drain_inbound_to_caller()
        for m in batch {
          if explicitly_closed || terminal_emitted || ep != current_epoch {
            break
          }
          on_event(Message(epoch={ value: ep }, message=m))
        }
      }
    },
    drain_inbound_fn: drain_inbound_to_caller,
    outbound_len_fn: fn() { outbound_queue.length() },
    outbound_bytes_fn: fn() { outbound_bytes },
    inbound_len_fn: fn() { inbound_queue.length() },
    inbound_bytes_fn: fn() { inbound_bytes },
    abort_handle_val: abort_h,
  }
}

// ============================================================================
// Live BrowserWebSocketPort (delegates to `net_js.mbt` / `net_other.mbt`)
// ============================================================================

///|
/// Live browser WebSocket port on `js`; deterministic `UnsupportedTarget` with
/// zero egress on `native` and headless `wasm-gc`.
pub struct BrowserWebSocketPort {
  priv policy : OriginPolicy
  priv clock : BrowserNetClock
  priv jitter : SeededJitter
  priv mut next_session_id : Int
}

///|
pub fn BrowserWebSocketPort::new(
  policy : OriginPolicy,
  jitter_seed~ : Int = 0x243F6A88,
) -> BrowserWebSocketPort {
  {
    policy,
    clock: BrowserNetClock::new(),
    jitter: SeededJitter::new(jitter_seed),
    next_session_id: 1,
  }
}

///|
pub fn BrowserWebSocketPort::connect(
  self : BrowserWebSocketPort,
  config : WsConfig,
  on_event : (WsEvent) -> Unit,
) -> WsSession {
  let sid = self.next_session_id
  self.next_session_id += 1
  run_ws_session(
    sid,
    config,
    self.policy,
    self.clock,
    self.jitter,
    None,
    fn(_epoch, url, subprotocols, callbacks) {
      let handle = host_ws_connect(
        url,
        subprotocols,
        callbacks.on_open,
        callbacks.on_message,
        callbacks.on_close,
      )
      {
        send: fn(m) { host_ws_send(handle, m) },
        buffered_amount: fn() { host_ws_buffered_amount(handle) },
        close: fn(code, reason) { host_ws_close(handle, code, reason) },
      }
    },
    on_event,
  )
}

///|
pub impl WebSocketPort for BrowserWebSocketPort with connect(
  self,
  config,
  on_event,
) {
  self.connect(config, on_event)
}
