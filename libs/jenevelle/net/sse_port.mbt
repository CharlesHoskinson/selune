///|
/// Pure MoonBit incremental WHATWG `text/event-stream` UTF-8 parser,
/// `SsePort`, `Last-Event-ID` resume semantics, HTTP 204 terminal stop,
/// bounded pending event queue with committed-cursor retention,
/// and Fetch-SSE vs `EventSource` capability gating (`SWB2-014`).

// ============================================================================
// Incremental UTF-8 Decoder (handles arbitrary byte-split code points + BOM)
// ============================================================================

///|
/// Pure MoonBit streaming UTF-8 decoder safe across arbitrary chunk splits
/// (including multi-byte characters split 1 byte per chunk) and leading BOM removal.
pub struct IncrementalUtf8Decoder {
  priv mut started : Bool
  priv mut bom_stage : Int
  priv pending : Array[Int]
  priv mut expected_len : Int
}

///|
pub fn IncrementalUtf8Decoder::new() -> IncrementalUtf8Decoder {
  { started: false, bom_stage: 0, pending: [], expected_len: 0 }
}

///|
fn utf8_emit_char(out : StringBuilder, cp : Int) -> Unit {
  if cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF) {
    out.write_char(cp.unsafe_to_char())
  } else {
    out.write_char('\u{FFFD}')
  }
}

///|
fn IncrementalUtf8Decoder::push_byte(
  self : IncrementalUtf8Decoder,
  b : Int,
  out : StringBuilder,
) -> Unit {
  // Handle optional leading UTF-8 BOM (0xEF 0xBB 0xBF) at stream start.
  if !self.started {
    if self.bom_stage == 0 {
      if b == 0xEF {
        self.bom_stage = 1
        return
      } else {
        self.started = true
      }
    } else if self.bom_stage == 1 {
      if b == 0xBB {
        self.bom_stage = 2
        return
      } else {
        self.started = true
        self.bom_stage = 0
        // Replay buffered 0xEF as normal byte before processing b.
        self.push_byte(0xEF, out)
      }
    } else if self.bom_stage == 2 {
      self.started = true
      self.bom_stage = 0
      if b == 0xBF {
        // Complete leading BOM consumed silently!
        return
      } else {
        self.push_byte(0xEF, out)
        self.push_byte(0xBB, out)
      }
    }
  }

  if self.expected_len == 0 {
    if b < 0x80 {
      utf8_emit_char(out, b)
    } else if b >= 0xC2 && b <= 0xDF {
      self.pending.clear()
      self.pending.push(b)
      self.expected_len = 2
    } else if b >= 0xE0 && b <= 0xEF {
      self.pending.clear()
      self.pending.push(b)
      self.expected_len = 3
    } else if b >= 0xF0 && b <= 0xF4 {
      self.pending.clear()
      self.pending.push(b)
      self.expected_len = 4
    } else {
      // Invalid lead byte or stray continuation byte.
      out.write_char('\u{FFFD}')
    }
    return
  }

  // Expecting continuation byte `10xxxxxx` (`0x80..=0xBF`), with WHATWG lead-byte range checks.
  let b0 = self.pending[0]
  let valid_cont = if self.pending.length() == 1 {
    if b0 == 0xE0 {
      b >= 0xA0 && b <= 0xBF
    } else if b0 == 0xED {
      b >= 0x80 && b <= 0x9F
    } else if b0 == 0xF0 {
      b >= 0x90 && b <= 0xBF
    } else if b0 == 0xF4 {
      b >= 0x80 && b <= 0x8F
    } else {
      b >= 0x80 && b <= 0xBF
    }
  } else {
    b >= 0x80 && b <= 0xBF
  }

  if !valid_cont {
    // Emit replacement for invalid prefix and reprocess `b` as a fresh lead byte.
    out.write_char('\u{FFFD}')
    self.pending.clear()
    self.expected_len = 0
    self.push_byte(b, out)
    return
  }

  self.pending.push(b)
  if self.pending.length() == self.expected_len {
    let cp = if self.expected_len == 2 {
      ((self.pending[0] & 0x1F) << 6) | (self.pending[1] & 0x3F)
    } else if self.expected_len == 3 {
      ((self.pending[0] & 0x0F) << 12) |
      ((self.pending[1] & 0x3F) << 6) |
      (self.pending[2] & 0x3F)
    } else {
      ((self.pending[0] & 0x07) << 18) |
      ((self.pending[1] & 0x3F) << 12) |
      ((self.pending[2] & 0x3F) << 6) |
      (self.pending[3] & 0x3F)
    }
    self.pending.clear()
    self.expected_len = 0
    utf8_emit_char(out, cp)
  }
}

///|
/// Decodes an incoming byte chunk into complete Unicode text, buffering trailing partial UTF-8 bytes.
pub fn IncrementalUtf8Decoder::feed(
  self : IncrementalUtf8Decoder,
  chunk : Bytes,
) -> String {
  let out = StringBuilder()
  let n = chunk.length()
  for i = 0; i < n; i = i + 1 {
    self.push_byte(chunk[i].to_int(), out)
  }
  out.to_string()
}

///|
/// Flushes any trailing incomplete multi-byte UTF-8 sequence at EOF as U+FFFD.
pub fn IncrementalUtf8Decoder::finish(self : IncrementalUtf8Decoder) -> String {
  let out = StringBuilder()
  if !self.started && self.bom_stage > 0 {
    self.started = true
    self.bom_stage = 0
    out.write_char('\u{FFFD}')
  }
  if self.pending.length() > 0 {
    self.pending.clear()
    self.expected_len = 0
    out.write_char('\u{FFFD}')
  }
  out.to_string()
}

// ============================================================================
// Pure MoonBit Incremental WHATWG SSE Parser (`SWB2-014`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum SseIdUpdate {
  NoIdUpdate
  SetId(String)
  ClearId
}

///|
#derive(Eq, Debug)
pub(all) struct SseEvent {
  event_type : String
  data : String
  id : String?
  retry_ms : Int?
}

///|
pub fn SseEvent::charged_bytes(self : SseEvent) -> Int {
  let id_bytes = match self.id {
    Some(s) => net_utf8_byte_len(s)
    None => 0
  }
  net_utf8_byte_len(self.event_type) + net_utf8_byte_len(self.data) + id_bytes
}

///|
/// Complete event-block output emitted strictly at blank-line boundaries.
#derive(Eq, Debug)
pub(all) enum SseParsedBlock {
  EventBlock(event~ : SseEvent, id_update~ : SseIdUpdate)
  IdOnlyBlock(id_update~ : SseIdUpdate, retry_ms~ : Int?)
}

///|
#derive(Eq, Debug)
pub(all) struct SseLimits {
  max_line_bytes : Int
  max_event_bytes : Int
  max_pending_events : Int
  max_pending_bytes : Int
}

///|
pub fn SseLimits::default() -> SseLimits {
  {
    max_line_bytes: 65536,
    max_event_bytes: 262144,
    max_pending_events: 128,
    max_pending_bytes: 1048576,
  }
}

///|
/// Pure MoonBit incremental WHATWG `text/event-stream` parser.
/// Handles split UTF-8, split `\r\n` / `\r` / `\n`, comments, multiline `data:`,
/// `event:`, `id:` (NUL ignore + empty reset + ID-only blocks), and digits-only clamped `retry:`.
pub struct SseStreamParser {
  priv utf8 : IncrementalUtf8Decoder
  priv limits : SseLimits
  priv min_retry_ms : Int
  priv max_retry_ms : Int
  priv mut saw_cr : Bool
  priv mut line_buf : StringBuilder
  priv mut line_bytes : Int
  priv mut data_buf : StringBuilder
  priv mut has_data : Bool
  priv mut event_bytes : Int
  priv mut event_type : String
  priv mut block_id_update : SseIdUpdate
  priv mut block_retry_ms : Int?
}

///|
pub fn SseStreamParser::new(
  limits~ : SseLimits = SseLimits::default(),
  min_retry_ms~ : Int = 100,
  max_retry_ms~ : Int = 30000,
) -> SseStreamParser {
  {
    utf8: IncrementalUtf8Decoder::new(),
    limits,
    min_retry_ms: if min_retry_ms < 0 { 0 } else { min_retry_ms },
    max_retry_ms: if max_retry_ms < 0 { 0 } else { max_retry_ms },
    saw_cr: false,
    line_buf: StringBuilder(),
    line_bytes: 0,
    data_buf: StringBuilder(),
    has_data: false,
    event_bytes: 0,
    event_type: "",
    block_id_update: NoIdUpdate,
    block_retry_ms: None,
  }
}

///|
fn parse_sse_retry_digits(
  value : String,
  min_ms : Int,
  max_ms : Int,
) -> Int? {
  let n = value.length()
  if n == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  for i = 0; i < n; i = i + 1 {
    let cu = value.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    acc = acc * 10L + (cu - 48).to_int64()
    if acc > 2147483647L {
      acc = 2147483647L
    }
  }
  let raw = acc.to_int()
  let clamped_low = if raw < min_ms { min_ms } else { raw }
  let clamped = if max_ms >= min_ms && clamped_low > max_ms {
    max_ms
  } else {
    clamped_low
  }
  Some(clamped)
}

///|
fn string_contains_nul(s : String) -> Bool {
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    if s.code_unit_at(i).to_int() == 0 {
      return true
    }
  }
  false
}

///|
fn SseStreamParser::reset_block(self : SseStreamParser) -> Unit {
  self.data_buf = StringBuilder()
  self.has_data = false
  self.event_bytes = 0
  self.event_type = ""
  self.block_id_update = NoIdUpdate
  self.block_retry_ms = None
}

///|
fn SseStreamParser::process_line(
  self : SseStreamParser,
  line : String,
  out : Array[SseParsedBlock],
) -> Result[Unit, String] {
  if line.length() == 0 {
    // Blank line: complete event block boundary!
    if self.has_data {
      let raw_data = self.data_buf.to_string()
      // Strip single trailing LF added after the last `data:` line (per WHATWG).
      let final_data = if raw_data.length() > 0 &&
        raw_data.code_unit_at(raw_data.length() - 1).to_int() == 10 {
        raw_data[0:raw_data.length() - 1].to_owned()
      } else {
        raw_data
      }
      let ev_type = if self.event_type.length() == 0 {
        "message"
      } else {
        self.event_type
      }
      let ev_id : String? = match self.block_id_update {
        SetId(id) => Some(id)
        ClearId => Some("")
        NoIdUpdate => None
      }
      out.push(
        EventBlock(
          event={
            event_type: ev_type,
            data: final_data,
            id: ev_id,
            retry_ms: self.block_retry_ms,
          },
          id_update=self.block_id_update,
        ),
      )
    } else if self.block_id_update != NoIdUpdate || self.block_retry_ms is Some(_) {
      // ID-only or retry-only complete block (`SWB2-014`).
      out.push(
        IdOnlyBlock(id_update=self.block_id_update, retry_ms=self.block_retry_ms),
      )
    }
    self.reset_block()
    return Ok(())
  }

  // Comment line (`:...`) -> ignore.
  if line.code_unit_at(0).to_int() == 58 {
    return Ok(())
  }

  let colon_idx = find_char_from(line, 58, 0)
  let (field, value) = if colon_idx < 0 {
    (line, "")
  } else {
    let f = line[0:colon_idx].to_owned()
    let val_start = if colon_idx + 1 < line.length() &&
      line.code_unit_at(colon_idx + 1).to_int() == 32 {
      colon_idx + 2
    } else {
      colon_idx + 1
    }
    (f, line[val_start:line.length()].to_owned())
  }

  if field == "data" {
    let added_bytes = net_utf8_byte_len(value) + 1
    if self.limits.max_event_bytes > 0 &&
      self.event_bytes + added_bytes > self.limits.max_event_bytes {
      return Err("SSE event exceeds max_event_bytes")
    }
    self.event_bytes += added_bytes
    self.data_buf.write_string(value)
    self.data_buf.write_char('\n')
    self.has_data = true
  } else if field == "event" {
    let added = net_utf8_byte_len(value)
    if self.limits.max_event_bytes > 0 &&
      self.event_bytes + added > self.limits.max_event_bytes {
      return Err("SSE event exceeds max_event_bytes")
    }
    self.event_type = value
  } else if field == "id" {
    // Per WHATWG SSE: ignore `id` field if value contains U+0000 NUL.
    if !string_contains_nul(value) {
      if value.length() == 0 {
        self.block_id_update = ClearId
      } else {
        self.block_id_update = SetId(value)
      }
    }
  } else if field == "retry" {
    match parse_sse_retry_digits(value, self.min_retry_ms, self.max_retry_ms) {
      Some(ms) => self.block_retry_ms = Some(ms)
      None => ()
    }
  }
  Ok(())
}

///|
/// Feeds a raw UTF-8 byte chunk into the incremental SSE parser and returns
/// all complete event blocks terminated in this chunk.
pub fn SseStreamParser::feed_chunk(
  self : SseStreamParser,
  chunk : Bytes,
) -> Result[Array[SseParsedBlock], String] {
  let decoded = self.utf8.feed(chunk)
  let blocks : Array[SseParsedBlock] = []
  for ch in decoded {
    let cp = ch.to_int()
    if self.saw_cr {
      self.saw_cr = false
      if cp == 10 {
        // Second half of `\r\n` split across or within chunks.
        continue
      }
    }
    if cp == 13 {
      let line = self.line_buf.to_string()
      self.line_buf = StringBuilder()
      self.line_bytes = 0
      self.saw_cr = true
      match self.process_line(line, blocks) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if cp == 10 {
      let line = self.line_buf.to_string()
      self.line_buf = StringBuilder()
      self.line_bytes = 0
      match self.process_line(line, blocks) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else {
      let ch_bytes = if cp < 0x80 {
        1
      } else if cp < 0x800 {
        2
      } else if cp < 0x10000 {
        3
      } else {
        4
      }
      if self.limits.max_line_bytes > 0 &&
        self.line_bytes + ch_bytes > self.limits.max_line_bytes {
        return Err("SSE line exceeds max_line_bytes")
      }
      self.line_bytes += ch_bytes
      self.line_buf.write_char(ch)
    }
  }
  Ok(blocks)
}

///|
/// Discards any incomplete trailing event block at EOF (`SWB2-014`).
pub fn SseStreamParser::finish_eof(self : SseStreamParser) -> Unit {
  ignore(self.utf8.finish())
  self.saw_cr = false
  self.line_buf = StringBuilder()
  self.line_bytes = 0
  self.reset_block()
}

// ============================================================================
// SSE Session, Adapter Capability Selection, Resume & Backpressure (`SWB2-014`)
// ============================================================================

///|
/// Preferred SSE transport adapter (`SWB2-014`).
/// - `FetchStreamSse` (default via `AutoSelect`): supports custom headers, strict
///   redirect policies, `CredentialsMode::Omit`, reader backpressure, custom retry
///   control, reserved event names (`"open"`, `"error"`), and arbitrary
///   server-discovered named `event:` types.
/// - `NativeEventSource`: uses browser `EventSource` for unnamed `"message"` events
///   plus explicitly declared non-reserved `SseRequest.event_names` via
///   `addEventListener`. Requesting `"open"` or `"error"` is never silently dropped:
///   `AutoSelect` (or `NativeEventSource` with `allow_fetch_fallback=true`) routes to
///   `FetchStream`, while forced `NativeEventSource` (`allow_fetch_fallback=false`)
///   fails closed with `UnsupportedCapability`. Arbitrary server-discovered
///   (undeclared) named `event:` types also require `FetchStreamSse` because browser
///   `EventSource` provides no wildcard event API.
#derive(Eq, Debug)
pub(all) enum SseAdapterPreference {
  AutoSelect
  FetchStreamSse
  NativeEventSource
}

///|
/// Concrete selected SSE transport adapter (`SWB2-014`).
/// `EventSourceNative` delivers `"message"` plus declared non-reserved
/// `SseRequest.event_names`; `"open"`, `"error"`, and arbitrary server-discovered
/// (undeclared) named events require `FetchStream` (`FetchStreamSse`).
#derive(Eq, Debug)
pub(all) enum SseAdapterKind {
  FetchStream
  EventSourceNative
}

///|
pub fn SseAdapterKind::trace_name(self : SseAdapterKind) -> String {
  match self {
    FetchStream => "fetch-sse"
    EventSourceNative => "eventsource"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SseRetryPolicy {
  max_attempts : Int
  initial_delay_ms : Int
  min_retry_ms : Int
  max_retry_ms : Int
  jitter_percent : Int
  idle_timeout_ms : Int
}

///|
pub fn SseRetryPolicy::bounded(
  max_attempts~ : Int = 5,
  initial_delay_ms~ : Int = 250,
  min_retry_ms~ : Int = 100,
  max_retry_ms~ : Int = 10000,
  jitter_percent~ : Int = 0,
  idle_timeout_ms~ : Int = 0,
) -> SseRetryPolicy {
  {
    max_attempts: if max_attempts < 1 { 1 } else { max_attempts },
    initial_delay_ms: if initial_delay_ms < 0 { 0 } else { initial_delay_ms },
    min_retry_ms: if min_retry_ms < 0 { 0 } else { min_retry_ms },
    max_retry_ms: if max_retry_ms < 0 { 0 } else { max_retry_ms },
    jitter_percent,
    idle_timeout_ms: if idle_timeout_ms < 0 { 0 } else { idle_timeout_ms },
  }
}

///|
/// Typed SSE connection request (`SWB2-014`).
/// `event_names` declares explicit named `event:` types to register via
/// `EventSource.addEventListener` when `EventSourceNative` is used. Reserved
/// lifecycle names (`"open"`, `"error"`) are never silently dropped: `AutoSelect`
/// routes to `FetchStreamSse`, while forced `NativeEventSource` without fallback
/// fails closed with `UnsupportedCapability`. Arbitrary server-discovered
/// (undeclared) named events also require `FetchStreamSse`.
#derive(Eq, Debug)
pub(all) struct SseRequest {
  url : String
  headers : Array[HttpHeader]
  credentials : CredentialsMode
  redirect_policy : RedirectPolicy?
  initial_last_event_id : String?
  preferred_adapter : SseAdapterPreference
  allow_fetch_fallback : Bool
  require_app_retry_control : Bool
  retry_policy : SseRetryPolicy
  limits : SseLimits
  event_names : Array[String]
}

///|
pub fn SseRequest::new(
  url : String,
  headers~ : Array[HttpHeader] = [],
  credentials~ : CredentialsMode = SameOrigin,
  redirect_policy~ : RedirectPolicy? = None,
  initial_last_event_id~ : String? = None,
  preferred_adapter~ : SseAdapterPreference = AutoSelect,
  allow_fetch_fallback~ : Bool = true,
  require_app_retry_control~ : Bool = true,
  retry_policy~ : SseRetryPolicy = SseRetryPolicy::bounded(),
  limits~ : SseLimits = SseLimits::default(),
  event_names~ : Array[String] = [],
) -> SseRequest {
  {
    url,
    headers,
    credentials,
    redirect_policy,
    initial_last_event_id,
    preferred_adapter,
    allow_fetch_fallback,
    require_app_retry_control,
    retry_policy,
    limits,
    event_names,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SseError {
  NoContent204
  Cancelled
  InvalidMediaType(String)
  HttpStatus(Int)
  PolicyDenied(String)
  UnsupportedCapability(String)
  UnsupportedTarget(String)
  TransportError(String)
  LimitExceeded(String)
  IdleTimeout
  ReconnectExhausted
}

///|
pub fn SseError::trace_tag(self : SseError) -> String {
  match self {
    NoContent204 => "NoContent204"
    Cancelled => "Cancelled"
    InvalidMediaType(ct) => "InvalidMediaType(" + ct + ")"
    HttpStatus(code) => "HttpStatus(" + code.to_string() + ")"
    PolicyDenied(msg) => "PolicyDenied(" + msg + ")"
    UnsupportedCapability(msg) => "UnsupportedCapability(" + msg + ")"
    UnsupportedTarget(msg) => "UnsupportedTarget(" + msg + ")"
    TransportError(msg) => "TransportError(" + msg + ")"
    LimitExceeded(msg) => "LimitExceeded(" + msg + ")"
    IdleTimeout => "IdleTimeout"
    ReconnectExhausted => "ReconnectExhausted"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SseSessionEvent {
  SseOpenedEvent(epoch~ : StreamEpoch, adapter~ : SseAdapterKind)
  SseMessage(epoch~ : StreamEpoch, event~ : SseEvent)
  SseReconnecting(
    epoch~ : StreamEpoch,
    delay_ms~ : Int,
    last_event_id~ : String?
  )
  SseStoppedEvent(epoch~ : StreamEpoch, reason~ : SseError)
}

///|
/// Returns `true` when `event_names` contains `"open"` or `"error"`, which
/// collide with native `EventSource` lifecycle handlers (`onopen` / `onerror`)
/// and therefore require `FetchStreamSse` (`SWB2-014`). Empty strings (`""`)
/// normalize to default `"message"` delivery via `onmessage`.
fn sse_has_reserved_native_event_name(event_names : Array[String]) -> Bool {
  for name in event_names {
    if name == "open" || name == "error" {
      return true
    }
  }
  false
}

///|
/// Selects policy-conforming SSE adapter BEFORE opening (`SWB2-014`).
/// Native `EventSource` cannot enforce custom headers, strict redirect denial,
/// `CredentialsMode::Omit`, custom retry control, reader backpressure pause, or
/// server-sent `"open"` / `"error"` named events (which collide with `EventSource`
/// lifecycle callbacks).
/// For named events, `EventSourceNative` delivers `"message"` (and `""`) via
/// `onmessage` plus every non-reserved event type explicitly listed in
/// `req.event_names` via `addEventListener`. Requesting `"open"` or `"error"` is
/// never silently dropped: `AutoSelect` (or `NativeEventSource` with
/// `allow_fetch_fallback=true`) routes to `FetchStream`, while forced
/// `NativeEventSource` (`allow_fetch_fallback=false`) fails closed with
/// `UnsupportedCapability` before opening. Arbitrary server-discovered (undeclared)
/// named events also require `FetchStreamSse` because browser `EventSource` has no
/// wildcard event API. On error or abort, `EventSourceNative` detaches all listeners
/// and closes `EventSource` immediately so browser auto-reconnect never races
/// `SsePort`'s retry policy.
pub fn select_sse_adapter(
  req : SseRequest,
  policy : OriginPolicy,
) -> Result[(SseAdapterKind, RedirectPolicy), SseError] {
  let eff_redirect = match resolve_redirect_policy(req.redirect_policy, policy) {
    Ok(r) => r
    Err(PolicyDenied(msg)) => return Err(PolicyDenied(msg))
    Err(e) => return Err(PolicyDenied(e.trace_tag()))
  }
  let has_reserved_name = sse_has_reserved_native_event_name(req.event_names)
  let needs_fetch = req.headers.length() > 0 ||
    eff_redirect == Deny ||
    req.require_app_retry_control ||
    req.credentials == Omit ||
    has_reserved_name
  match req.preferred_adapter {
    FetchStreamSse => Ok((FetchStream, eff_redirect))
    AutoSelect =>
      if needs_fetch {
        Ok((FetchStream, eff_redirect))
      } else {
        Ok((FetchStream, eff_redirect))
      }
    NativeEventSource =>
      if needs_fetch {
        if req.allow_fetch_fallback {
          Ok((FetchStream, eff_redirect))
        } else if has_reserved_name {
          Err(
            UnsupportedCapability(
              "Native EventSource cannot safely register reserved lifecycle event names (\"open\" or \"error\"); use FetchStreamSse",
            ),
          )
        } else {
          Err(
            UnsupportedCapability(
              "Native EventSource cannot enforce custom headers, strict RedirectPolicy::Deny, CredentialsMode::Omit, or application retry control",
            ),
          )
        }
      } else {
        Ok((EventSourceNative, eff_redirect))
      }
  }
}

///|
/// Low-level transport hooks for one SSE attempt epoch.
pub(all) struct SseEpochTransport {
  set_paused : (Bool) -> Unit
  abort : @web.AbortHandle
}

///|
/// Callbacks driven by an SSE transport (Fetch streaming or Native EventSource or Mock).
pub(all) struct SseEpochCallbacks {
  on_open : (Int, String) -> Unit
  on_chunk : (Bytes) -> Unit
  on_native_event : (String, String, String?) -> Unit
  on_eof : () -> Unit
  on_error : (SseError) -> Unit
}

///|
/// Active SSE session handle exposing cursor inspection, pause/resume backpressure, and cancellation.
pub struct SseSession {
  priv session_id : Int
  priv adapter_val : SseAdapterKind?
  priv get_last_event_id : () -> String?
  priv get_epoch : () -> StreamEpoch
  priv is_stopped_fn : () -> Bool
  priv set_paused_fn : (Bool) -> Unit
  priv drain_pending_fn : () -> Array[SseEvent]
  priv pending_count_fn : () -> Int
  priv pending_bytes_fn : () -> Int
  priv abort_handle_val : @web.AbortHandle
}

///|
pub fn SseSession::session_id(self : SseSession) -> Int {
  self.session_id
}

///|
pub fn SseSession::selected_adapter(self : SseSession) -> SseAdapterKind? {
  self.adapter_val
}

///|
pub fn SseSession::committed_last_event_id(self : SseSession) -> String? {
  (self.get_last_event_id)()
}

///|
pub fn SseSession::current_epoch(self : SseSession) -> StreamEpoch {
  (self.get_epoch)()
}

///|
pub fn SseSession::is_stopped(self : SseSession) -> Bool {
  (self.is_stopped_fn)()
}

///|
pub fn SseSession::set_consumer_paused(self : SseSession, paused : Bool) -> Unit {
  (self.set_paused_fn)(paused)
}

///|
pub fn SseSession::drain_pending(self : SseSession) -> Array[SseEvent] {
  (self.drain_pending_fn)()
}

///|
pub fn SseSession::pending_event_count(self : SseSession) -> Int {
  (self.pending_count_fn)()
}

///|
pub fn SseSession::pending_event_bytes(self : SseSession) -> Int {
  (self.pending_bytes_fn)()
}

///|
pub fn SseSession::cancel(self : SseSession) -> Unit {
  self.abort_handle_val.abort()
}

///|
pub fn SseSession::abort_handle(self : SseSession) -> @web.AbortHandle {
  self.abort_handle_val
}

///|
/// Typed SSE port trait (`SWB2-014`).
pub(open) trait SsePort {
  open(Self, req : SseRequest, on_event : (SseSessionEvent) -> Unit) -> SseSession
}

///|
fn apply_id_update(current : String?, upd : SseIdUpdate) -> String? {
  match upd {
    NoIdUpdate => current
    SetId(id) => if id.length() == 0 { None } else { Some(id) }
    ClearId => None
  }
}

///|
fn string_contains_nul_or_crlf(s : String) -> Bool {
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 0 || cu == 10 || cu == 13 {
      return true
    }
  }
  false
}

///|
/// Encodes an SSE `Last-Event-ID` Unicode string as UTF-8 bytes mapped 1-to-1 to
/// ISO-8859-1 code units (`0x00..=0xFF`), matching WHATWG `EventSource`
/// reconnection header encoding so non-Latin-1 IDs never throw in Fetch `Headers` (`SWB2-014`).
fn encode_sse_last_event_id_wire(id : String) -> String {
  let utf8 = @utf8.encode(id[:])
  let out = StringBuilder()
  let n = utf8.length()
  for i = 0; i < n; i = i + 1 {
    out.write_char(utf8[i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
fn sse_block_charged_bytes(blk : SseParsedBlock) -> Int {
  match blk {
    EventBlock(event~, ..) => event.charged_bytes()
    IdOnlyBlock(id_update~, ..) =>
      match id_update {
        SetId(id) => net_utf8_byte_len(id)
        NoIdUpdate | ClearId => 0
      }
  }
}

///|
/// Shared pure-MoonBit SSE session runner enforcing MIME check, HTTP 204 terminal stop,
/// incremental UTF-8/CRLF framing, bounded queue backpressure with committed-cursor retention,
/// `Last-Event-ID` resume (and empty-ID suppression), and bounded retry (`SWB2-014`).
pub fn[C : NetClock] run_sse_session(
  session_id : Int,
  req : SseRequest,
  policy : OriginPolicy,
  clock : C,
  jitter : SeededJitter,
  trace : NetTraceRecorder?,
  start_epoch : (
    Int,
    SseAdapterKind,
    String,
    Array[HttpHeader],
    CredentialsMode,
    RedirectPolicy,
    String?,
    SseEpochCallbacks,
  ) -> SseEpochTransport,
  on_event : (SseSessionEvent) -> Unit,
) -> SseSession {
  let rec = fn(ev : NetTraceEvent) -> Unit {
    match trace {
      Some(t) => t.record(ev)
      None => ()
    }
  }
  let make_failed_session = fn(err : SseError) -> SseSession {
    rec(
      SseStopped(
        session_id~,
        epoch=0,
        reason=err.trace_tag(),
        at_ms=clock.now_ms(),
      ),
    )
    on_event(SseStoppedEvent(epoch={ value: 0 }, reason=err))
    {
      session_id,
      adapter_val: None,
      get_last_event_id: fn() { None },
      get_epoch: fn() { { value: 0 } },
      is_stopped_fn: fn() { true },
      set_paused_fn: fn(_) { () },
      drain_pending_fn: fn() { [] },
      pending_count_fn: fn() { 0 },
      pending_bytes_fn: fn() { 0 },
      abort_handle_val: @web.AbortHandle::noop(),
    }
  }

  // 1. Pre-I/O URL, origin, credentials, header, and adapter capability checks.
  let parsed = match authorize_http_url(req.url, policy) {
    Ok(p) => p
    Err(e) => return make_failed_session(PolicyDenied(e.trace_tag()))
  }
  match authorize_credentials(req.credentials, parsed, policy) {
    Ok(_) => ()
    Err(e) => return make_failed_session(PolicyDenied(e.trace_tag()))
  }
  let base_headers = match
    validate_request_headers(req.headers, policy, extra_forbidden=[
      "last-event-id",
    ]) {
    Ok(hs) => hs
    Err(e) => return make_failed_session(PolicyDenied(e.trace_tag()))
  }
  let (adapter, eff_redirect) = match select_sse_adapter(req, policy) {
    Ok(v) => v
    Err(e) => return make_failed_session(e)
  }

  let mut stopped = false
  let mut current_epoch = 0
  let mut attempt_count = 0
  let mut committed_last_event_id : String? = match req.initial_last_event_id {
    Some(s) =>
      if s.length() > 0 && !string_contains_nul_or_crlf(s) {
        Some(s)
      } else {
        None
      }
    None => None
  }
  let max_retry_cap = if req.retry_policy.max_retry_ms < 0 {
    0
  } else {
    req.retry_policy.max_retry_ms
  }
  let init_backoff_delay = if req.retry_policy.initial_delay_ms < 0 {
    0
  } else if req.retry_policy.initial_delay_ms > max_retry_cap {
    max_retry_cap
  } else {
    req.retry_policy.initial_delay_ms
  }
  let mut next_backoff_delay = init_backoff_delay
  let mut server_retry_hint : Int? = None
  let mut reconnect_timer = 0
  let mut idle_timer = 0
  let mut active_transport : SseEpochTransport? = None
  let mut consumer_paused = false
  let mut reader_paused = false
  let can_pause = adapter == FetchStream
  let pending_events : Array[SseEvent] = []
  let mut pending_bytes = 0
  // Overflow blocks already parsed from the current chunk while queue is full;
  // their cursor is NOT committed until actually admitted into `pending_events`,
  // and their count & bytes are strictly bounded (`SWB2-014`).
  let blocked_blocks : Array[SseParsedBlock] = []
  let mut blocked_bytes = 0

  let clear_timers = fn() -> Unit {
    if reconnect_timer != 0 {
      clock.clear_timeout(reconnect_timer)
      reconnect_timer = 0
    }
    if idle_timer != 0 {
      clock.clear_timeout(idle_timer)
      idle_timer = 0
    }
  }

  let clear_blocked_blocks = fn() -> Unit {
    blocked_blocks.clear()
    blocked_bytes = 0
  }

  let abort_transport = fn() -> Unit {
    match active_transport {
      Some(tr) => {
        active_transport = None
        tr.abort.abort()
      }
      None => ()
    }
  }

  let stop_terminal = fn(reason : SseError) -> Unit {
    if stopped {
      return
    }
    stopped = true
    clear_timers()
    abort_transport()
    clear_blocked_blocks()
    rec(
      SseStopped(
        session_id~,
        epoch=current_epoch,
        reason=reason.trace_tag(),
        at_ms=clock.now_ms(),
      ),
    )
    on_event(SseStoppedEvent(epoch={ value: current_epoch }, reason~))
  }

  let set_reader_paused = fn(paused : Bool) -> Unit {
    if reader_paused != paused {
      reader_paused = paused
      match active_transport {
        Some(tr) => (tr.set_paused)(paused)
        None => ()
      }
    }
  }

  let has_queue_headroom = fn() -> Bool {
    pending_events.length() + blocked_blocks.length() <
    req.limits.max_pending_events &&
    pending_bytes + blocked_bytes < req.limits.max_pending_bytes
  }

  let try_admit_block = fn(
    epoch : Int,
    block : SseParsedBlock,
    from_blocked_head : Bool,
    releasing_blocked_bytes : Int,
  ) -> Bool {
    match block {
      IdOnlyBlock(id_update~, retry_ms~) => {
        // Advance cursor when no preceding blocks remain queued ahead of this block.
        if !from_blocked_head && blocked_blocks.length() > 0 {
          return false
        }
        committed_last_event_id = apply_id_update(
          committed_last_event_id, id_update,
        )
        match retry_ms {
          Some(ms) => server_retry_hint = Some(ms)
          None => ()
        }
        true
      }
      EventBlock(event~, id_update~) => {
        // Attach inherited Last-Event-ID BEFORE computing charged bytes so the byte charge
        // added at admission ALWAYS equals the exact byte charge subtracted at drain (`SWB2-014`).
        let next_last_id = apply_id_update(committed_last_event_id, id_update)
        let effective_ev : SseEvent = {
          event_type: event.event_type,
          data: event.data,
          id: next_last_id,
          retry_ms: event.retry_ms,
        }
        let ev_bytes = effective_ev.charged_bytes()
        // Enforce ONE unified count & byte cap across `pending_events + blocked_blocks`.
        let retained_count_without_head = if from_blocked_head {
          pending_events.length() + blocked_blocks.length() - 1
        } else {
          pending_events.length() + blocked_blocks.length()
        }
        if retained_count_without_head >= req.limits.max_pending_events {
          return false
        }
        let rem_blocked_bytes = if from_blocked_head {
          if releasing_blocked_bytes >= blocked_bytes {
            0
          } else {
            blocked_bytes - releasing_blocked_bytes
          }
        } else {
          blocked_bytes
        }
        let (unified_admitted, _) = admit_charged_bytes_clamped(
          pending_bytes + rem_blocked_bytes,
          req.limits.max_pending_bytes,
          ev_bytes,
        )
        if !unified_admitted {
          return false
        }
        let (pending_admitted, next_bytes) = admit_charged_bytes_clamped(
          pending_bytes,
          req.limits.max_pending_bytes,
          ev_bytes,
        )
        if !pending_admitted {
          return false
        }
        // Commit cursor ONLY once admitted into the bounded delivery queue (`SWB2-014`).
        committed_last_event_id = next_last_id
        match event.retry_ms {
          Some(ms) => server_retry_hint = Some(ms)
          None => ()
        }
        pending_events.push(effective_ev)
        pending_bytes = next_bytes
        rec(
          SseEventAdmitted(
            session_id~,
            epoch~,
            event_type=effective_ev.event_type,
            id=committed_last_event_id,
            data_bytes=net_utf8_byte_len(effective_ev.data),
            at_ms=clock.now_ms(),
          ),
        )
        true
      }
    }
  }

  let deliver_if_unpaused = fn(epoch : Int) -> Unit {
    if consumer_paused || stopped {
      return
    }
    while pending_events.length() > 0 && !consumer_paused && !stopped {
      let ev = pending_events.remove(0)
      let b = ev.charged_bytes()
      pending_bytes -= b
      if pending_bytes < 0 {
        pending_bytes = 0
      }
      on_event(SseMessage(epoch={ value: epoch }, event=ev))
    }
  }

  let pause_reader_if_saturated = fn(epoch : Int) -> Unit {
    if can_pause && !stopped && !has_queue_headroom() && !reader_paused {
      set_reader_paused(true)
      rec(
        SseQueuePaused(
          session_id~,
          epoch~,
          committed_id=committed_last_event_id,
          at_ms=clock.now_ms(),
        ),
      )
    }
  }

  let enqueue_blocked_or_overflow = fn(
    epoch : Int,
    blk : SseParsedBlock,
  ) -> Unit {
    if !can_pause {
      // Non-pausable adapter (native EventSource) cannot apply reader backpressure:
      // close cleanly with a typed overflow stop outcome instead of retaining unbounded memory.
      stop_terminal(
        LimitExceeded(
          "SSE pending queue overflow on non-pausable EventSource adapter",
        ),
      )
      return
    }
    // If both `pending_events` and `blocked_blocks` are empty, `try_admit_block` already
    // checked this block's exact effective byte charge (including inherited Last-Event-ID)
    // against `max_pending_bytes` and rejected it. Fail immediately instead of pausing the
    // Fetch reader waiting for a consumer pump that will never occur (`SWB2-014`).
    if pending_events.length() == 0 && blocked_blocks.length() == 0 {
      stop_terminal(
        LimitExceeded(
          "SSE retained event exceeds max_pending_bytes with inherited Last-Event-ID",
        ),
      )
      return
    }
    // Enforce ONE unified count & byte cap across `pending_events + blocked_blocks` (`SWB2-014`).
    if pending_events.length() + blocked_blocks.length() >=
      req.limits.max_pending_events {
      stop_terminal(
        LimitExceeded(
          "SSE retained queue overflow: max_pending_events exceeded",
        ),
      )
      return
    }
    let blk_bytes = sse_block_charged_bytes(blk)
    let (unified_admitted, _) = admit_charged_bytes_clamped(
      pending_bytes + blocked_bytes,
      req.limits.max_pending_bytes,
      blk_bytes,
    )
    if !unified_admitted {
      stop_terminal(
        LimitExceeded("SSE retained queue overflow: max_pending_bytes exceeded"),
      )
      return
    }
    let (_, next_blocked_bytes) = admit_charged_bytes_clamped(
      blocked_bytes,
      req.limits.max_pending_bytes,
      blk_bytes,
    )
    let was_paused = reader_paused
    blocked_blocks.push(blk)
    blocked_bytes = next_blocked_bytes
    if !was_paused {
      set_reader_paused(true)
      rec(
        SseQueuePaused(
          session_id~,
          epoch~,
          committed_id=committed_last_event_id,
          at_ms=clock.now_ms(),
        ),
      )
    }
  }

  let pump_blocked_blocks = fn(epoch : Int) -> Unit {
    while blocked_blocks.length() > 0 && !stopped {
      let blk = blocked_blocks[0]
      let blk_bytes = sse_block_charged_bytes(blk)
      if try_admit_block(epoch, blk, true, blk_bytes) {
        ignore(blocked_blocks.remove(0))
        blocked_bytes -= blk_bytes
        if blocked_bytes < 0 {
          blocked_bytes = 0
        }
        deliver_if_unpaused(epoch)
      } else if pending_events.length() == 0 {
        // Blocked event (with inherited Last-Event-ID) cannot fit even in an empty queue.
        stop_terminal(
          LimitExceeded(
            "SSE retained event exceeds max_pending_bytes with inherited Last-Event-ID",
          ),
        )
        return
      } else {
        if !reader_paused {
          set_reader_paused(true)
          rec(
            SseQueuePaused(
              session_id~,
              epoch~,
              committed_id=committed_last_event_id,
              at_ms=clock.now_ms(),
            ),
          )
        }
        return
      }
    }
    // Resume the underlying reader whenever blocked_blocks is empty AND the unified
    // retained queue has headroom, regardless of consumer_paused, so pull-mode
    // drain_pending() callers never deadlock after queue saturation (`SWB2-014`).
    if !stopped && blocked_blocks.length() == 0 && has_queue_headroom() {
      set_reader_paused(false)
    }
  }

  let open_attempt_ref : Ref[() -> Unit] = { val: fn() { () } }

  let schedule_reconnect = fn(from_epoch : Int, fallback_err : SseError) -> Unit {
    if stopped || from_epoch != current_epoch {
      return
    }
    clear_timers()
    abort_transport()
    // Discard any un-admitted overflow blocks from the broken connection;
    // already-admitted events remain intact and `committed_last_event_id` stays at last admitted block!
    clear_blocked_blocks()
    reader_paused = false
    if attempt_count >= req.retry_policy.max_attempts {
      stop_terminal(fallback_err)
      return
    }
    let delay = match server_retry_hint {
      Some(ms) => ms
      None => {
        let base_delay = next_backoff_delay
        next_backoff_delay = v2_grow_retry_delay(base_delay, max_retry_cap)
        jitter.apply_jitter(
          base_delay,
          req.retry_policy.jitter_percent,
          max_retry_cap,
        )
      }
    }
    let next_ep = current_epoch + 1
    rec(
      SseReconnectScheduled(
        session_id~,
        next_epoch=next_ep,
        delay_ms=delay,
        last_event_id=committed_last_event_id,
        at_ms=clock.now_ms(),
      ),
    )
    on_event(
      SseReconnecting(
        epoch={ value: next_ep },
        delay_ms=delay,
        last_event_id=committed_last_event_id,
      ),
    )
    reconnect_timer = clock.set_timeout(delay, fn() {
      reconnect_timer = 0
      if !stopped && current_epoch == from_epoch {
        (open_attempt_ref.val)()
      }
    })
  }

  let reset_idle_timer = fn(epoch : Int) -> Unit {
    if idle_timer != 0 {
      clock.clear_timeout(idle_timer)
      idle_timer = 0
    }
    if req.retry_policy.idle_timeout_ms > 0 && !stopped {
      idle_timer = clock.set_timeout(req.retry_policy.idle_timeout_ms, fn() {
        idle_timer = 0
        if !stopped && epoch == current_epoch {
          schedule_reconnect(epoch, IdleTimeout)
        }
      })
    }
  }

  let open_attempt = fn() -> Unit {
    if stopped {
      return
    }
    current_epoch += 1
    attempt_count += 1
    let epoch = current_epoch
    let mut header_opened = false
    let parser = SseStreamParser::new(
      limits=req.limits,
      min_retry_ms=req.retry_policy.min_retry_ms,
      max_retry_ms=req.retry_policy.max_retry_ms,
    )
    // Build per-attempt headers: Accept, Cache-Control, and Last-Event-ID (ONLY if non-empty!).
    let attempt_headers : Array[HttpHeader] = []
    for h in base_headers {
      attempt_headers.push(h)
    }
    if !header_list_has_name(attempt_headers, "accept") {
      attempt_headers.push({ name: "accept", value: "text/event-stream" })
    }
    if !header_list_has_name(attempt_headers, "cache-control") {
      attempt_headers.push({ name: "cache-control", value: "no-cache" })
    }
    match committed_last_event_id {
      Some(id) =>
        if id.length() > 0 && !string_contains_nul_or_crlf(id) {
          attempt_headers.push({
            name: "last-event-id",
            value: encode_sse_last_event_id_wire(id),
          })
        }
      None => ()
    }
    rec(
      SseConnecting(
        session_id~,
        epoch~,
        url=parsed.redacted_url,
        last_event_id=committed_last_event_id,
        adapter=adapter.trace_name(),
        at_ms=clock.now_ms(),
      ),
    )
    reset_idle_timer(epoch)

    let callbacks : SseEpochCallbacks = {
      on_open: fn(status, content_type) {
        if stopped || epoch != current_epoch {
          return
        }
        reset_idle_timer(epoch)
        if status == 204 {
          // HTTP 204 No Content is strictly terminal — NEVER reconnect (`SWB2-014`).
          stop_terminal(NoContent204)
          return
        }
        if status != 200 {
          let retryable_status = status == 408 ||
            status == 429 ||
            (status >= 500 && status <= 599)
          if retryable_status {
            schedule_reconnect(epoch, HttpStatus(status))
          } else {
            stop_terminal(HttpStatus(status))
          }
          return
        }
        if !is_valid_sse_content_type(content_type) {
          stop_terminal(InvalidMediaType(content_type))
          return
        }
        header_opened = true
        // Reset reconnect budget and backoff on a healthy open so lifetime
        // server recycles do not exhaust the reconnect budget (`SWB2-014`).
        // Keeping `attempt_count = 1` preserves `max_attempts == 1` as no retries.
        attempt_count = 1
        next_backoff_delay = init_backoff_delay
        rec(
          SseOpened(
            session_id~,
            epoch~,
            content_type~,
            at_ms=clock.now_ms(),
          ),
        )
        on_event(SseOpenedEvent(epoch={ value: epoch }, adapter~))
      },
      on_chunk: fn(chunk) {
        if stopped || epoch != current_epoch || !header_opened {
          return
        }
        reset_idle_timer(epoch)
        let blocks = match parser.feed_chunk(chunk) {
          Ok(bs) => bs
          Err(msg) => {
            stop_terminal(LimitExceeded(msg))
            return
          }
        }
        for blk in blocks {
          if stopped || epoch != current_epoch {
            return
          }
          if blocked_blocks.length() > 0 {
            enqueue_blocked_or_overflow(epoch, blk)
          } else if try_admit_block(epoch, blk, false, 0) {
            deliver_if_unpaused(epoch)
            pause_reader_if_saturated(epoch)
          } else {
            enqueue_blocked_or_overflow(epoch, blk)
          }
        }
      },
      on_native_event: fn(event_type, data, last_id_opt) {
        if stopped || epoch != current_epoch {
          return
        }
        reset_idle_timer(epoch)
        let id_upd = match last_id_opt {
          Some(id) =>
            if string_contains_nul(id) {
              NoIdUpdate
            } else if id.length() == 0 {
              ClearId
            } else {
              SetId(id)
            }
          None => NoIdUpdate
        }
        let blk = EventBlock(
          event={
            event_type: if event_type.length() == 0 {
              "message"
            } else {
              event_type
            },
            data,
            id: last_id_opt,
            retry_ms: None,
          },
          id_update=id_upd,
        )
        if blocked_blocks.length() > 0 {
          enqueue_blocked_or_overflow(epoch, blk)
        } else if try_admit_block(epoch, blk, false, 0) {
          deliver_if_unpaused(epoch)
          pause_reader_if_saturated(epoch)
        } else {
          enqueue_blocked_or_overflow(epoch, blk)
        }
      },
      on_eof: fn() {
        if stopped || epoch != current_epoch {
          return
        }
        // Discard incomplete event block at EOF (`SWB2-014`).
        parser.finish_eof()
        schedule_reconnect(epoch, ReconnectExhausted)
      },
      on_error: fn(err) {
        if stopped || epoch != current_epoch {
          return
        }
        parser.finish_eof()
        match err {
          TransportError(_) => schedule_reconnect(epoch, err)
          _ => stop_terminal(err)
        }
      },
    }

    let tr = start_epoch(
      epoch,
      adapter,
      parsed.canonical_url,
      attempt_headers,
      req.credentials,
      eff_redirect,
      committed_last_event_id,
      callbacks,
    )
    if stopped || epoch != current_epoch {
      tr.abort.abort()
    } else {
      active_transport = Some(tr)
    }
  }

  open_attempt_ref.val = open_attempt
  open_attempt()

  let abort_h = @web.AbortHandle::new(fn() { stop_terminal(Cancelled) })

  {
    session_id,
    adapter_val: Some(adapter),
    get_last_event_id: fn() { committed_last_event_id },
    get_epoch: fn() { { value: current_epoch } },
    is_stopped_fn: fn() { stopped },
    set_paused_fn: fn(paused) {
      consumer_paused = paused
      if !paused && !stopped {
        deliver_if_unpaused(current_epoch)
        pump_blocked_blocks(current_epoch)
      }
    },
    drain_pending_fn: fn() {
      let out : Array[SseEvent] = []
      while pending_events.length() > 0 {
        let ev = pending_events.remove(0)
        let b = ev.charged_bytes()
        pending_bytes -= b
        if pending_bytes < 0 {
          pending_bytes = 0
        }
        out.push(ev)
      }
      if !stopped {
        pump_blocked_blocks(current_epoch)
      }
      out
    },
    pending_count_fn: fn() { pending_events.length() },
    pending_bytes_fn: fn() { pending_bytes },
    abort_handle_val: abort_h,
  }
}

// ============================================================================
// Live BrowserSsePort (delegates to `net_js.mbt` / `net_other.mbt`)
// ============================================================================

///|
/// Live browser SSE port using Fetch-streaming (or policy-gated `EventSource`) on `js`,
/// and deterministic `UnsupportedTarget` with zero egress on `native` and headless `wasm-gc`.
pub struct BrowserSsePort {
  priv policy : OriginPolicy
  priv clock : BrowserNetClock
  priv jitter : SeededJitter
  priv mut next_session_id : Int
}

///|
pub fn BrowserSsePort::new(
  policy : OriginPolicy,
  jitter_seed~ : Int = 0xB7E15162,
) -> BrowserSsePort {
  {
    policy,
    clock: BrowserNetClock::new(),
    jitter: SeededJitter::new(jitter_seed),
    next_session_id: 1,
  }
}

///|
pub fn BrowserSsePort::open(
  self : BrowserSsePort,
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
    None,
    fn(
      _epoch,
      adapter,
      url,
      headers,
      credentials,
      redirect_policy,
      _last_event_id,
      callbacks,
    ) {
      match adapter {
        FetchStream => {
          let (stream_handle, abort_h) = host_sse_fetch_start(
            url,
            headers,
            credentials,
            redirect_policy,
            callbacks.on_open,
            callbacks.on_chunk,
            callbacks.on_eof,
            callbacks.on_error,
          )
          {
            set_paused: fn(p) { host_sse_fetch_set_paused(stream_handle, p) },
            abort: abort_h,
          }
        }
        EventSourceNative => {
          let with_creds = match credentials {
            Include(..) => true
            SameOrigin | Omit => false
          }
          let abort_h = host_sse_eventsource_start(
            url,
            with_creds,
            req.event_names,
            fn() { (callbacks.on_open)(200, "text/event-stream") },
            callbacks.on_native_event,
            callbacks.on_error,
          )
          { set_paused: fn(_) { () }, abort: abort_h }
        }
      }
    },
    on_event,
  )
}

///|
pub impl SsePort for BrowserSsePort with open(self, req, on_event) {
  self.open(req, on_event)
}
