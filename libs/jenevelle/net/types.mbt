///|
/// Core typed networking contracts for Selûne Web v2 (`SWB2-007`–`SWB2-015`).
/// All public types are target-independent and produce byte-identical `.mbti`
/// across `native`, `js`, and `wasm-gc`.

// ============================================================================
// Pure-Int proof mirrors (Wave-2 V5 swaps directly to `@proofs.*`)
// ============================================================================

///|
/// Wave-2 V5 swaps to `@proofs.grow_retry_delay`.
/// Precondition: `0 <= delay <= cap <= 2147483647`.
fn v2_grow_retry_delay(delay : Int, cap : Int) -> Int {
  if delay <= cap - delay {
    delay + delay
  } else {
    cap
  }
}

///|
/// Wave-2 V5 swaps to `@proofs.admit_charged_bytes`.
/// Precondition: `0 <= used <= capacity <= 2147483647`, `0 <= incoming <= 2147483647`.
fn v2_admit_charged_bytes(
  used : Int,
  capacity : Int,
  incoming : Int,
) -> (Bool, Int) {
  if incoming <= capacity - used {
    (true, used + incoming)
  } else {
    (false, used)
  }
}

///|
/// Safe bounded caller wrapper around `v2_grow_retry_delay` guaranteeing preconditions.
pub fn grow_retry_delay_clamped(delay : Int, cap : Int) -> Int {
  let safe_cap = if cap < 0 { 0 } else { cap }
  let safe_delay = if delay < 0 {
    0
  } else if delay > safe_cap {
    safe_cap
  } else {
    delay
  }
  v2_grow_retry_delay(safe_delay, safe_cap)
}

///|
/// Safe bounded caller wrapper around `v2_admit_charged_bytes` guaranteeing preconditions.
pub fn admit_charged_bytes_clamped(
  used : Int,
  capacity : Int,
  incoming : Int,
) -> (Bool, Int) {
  if capacity < 0 || used < 0 || incoming < 0 || used > capacity {
    return (false, used)
  }
  v2_admit_charged_bytes(used, capacity, incoming)
}

// ============================================================================
// Explicit UTF-16 lexical comparison & UTF-8 helpers (RC1 String::compare is shortlex)
// ============================================================================

///|
/// Explicit UTF-16 code-unit lexicographical comparison (`-1`, `0`, `1`).
/// Avoids MoonBit RC1's shortlex `String::compare` / `<`.
pub fn net_lexical_compare(a : String, b : String) -> Int {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// Exact UTF-8 encoded byte length of `s` across all 3 targets.
pub fn net_utf8_byte_len(s : String) -> Int {
  @utf8.encode(s[:]).length()
}

///|
/// Insertion sort of `Array[String]` using explicit lexical ordering (`net_lexical_compare`).
pub fn net_sort_strings_lexical(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for s in items {
    out.push(s)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && net_lexical_compare(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
/// Insertion sort of `Array[HttpHeader]` by lexical `(name, value)` ordering.
pub fn net_sort_headers_lexical(
  headers : Array[HttpHeader],
) -> Array[HttpHeader] {
  let out : Array[HttpHeader] = []
  for h in headers {
    out.push(h)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 {
      let cmp_name = net_lexical_compare(out[j].name, key.name)
      let gt = if cmp_name != 0 {
        cmp_name > 0
      } else {
        net_lexical_compare(out[j].value, key.value) > 0
      }
      if gt {
        out[j + 1] = out[j]
        j = j - 1
      } else {
        break
      }
    }
    out[j + 1] = key
  }
  out
}

// ============================================================================
// Identifiers & Generations
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct RequestId {
  value : Int
}

///|
#derive(Eq, Debug)
pub(all) struct AttemptId {
  value : Int
}

///|
#derive(Eq, Debug)
pub(all) struct StreamEpoch {
  value : Int
}

// ============================================================================
// Injectable Monotonic Clock (`NetClock`) & Deterministic Jitter (`SeededJitter`)
// ============================================================================

///|
/// Injectable monotonic millisecond clock & timer port for network deadlines,
/// retries, heartbeats, and deterministic testing (`SWB2-008`, `SWB2-009`, `SWB2-013`, `SWB2-015`).
pub(open) trait NetClock {
  now_ms(Self) -> Int
  set_timeout(Self, delay_ms : Int, cb : () -> Unit) -> Int
  clear_timeout(Self, timer_id : Int) -> Unit
}

///|
priv struct FakeNetTimer {
  id : Int
  fire_at : Int
  cb : () -> Unit
  mut cancelled : Bool
}

///|
/// Pure MoonBit monotonic millisecond clock with deterministic `(fire_at, id)` timer ordering.
/// Produces identical schedules across `native`, `js`, and `wasm-gc`.
pub struct FakeNetClock {
  priv mut current_ms : Int
  priv mut next_id : Int
  priv timers : Array[FakeNetTimer]
}

///|
pub fn FakeNetClock::new(start_ms~ : Int = 0) -> FakeNetClock {
  { current_ms: if start_ms < 0 { 0 } else { start_ms }, next_id: 1, timers: [] }
}

///|
pub fn FakeNetClock::pending_count(self : FakeNetClock) -> Int {
  let mut count = 0
  for t in self.timers {
    if !t.cancelled {
      count += 1
    }
  }
  count
}

///|
pub fn FakeNetClock::next_deadline_ms(self : FakeNetClock) -> Int? {
  let mut best : Int? = None
  for t in self.timers {
    if t.cancelled {
      continue
    }
    match best {
      None => best = Some(t.fire_at)
      Some(b) => if t.fire_at < b { best = Some(t.fire_at) }
    }
  }
  best
}

///|
/// Reports whether live JS browser networking APIs are compiled in for this target.
/// Returns `false` on `native` and headless `wasm-gc` where live egress is disabled (`SWB2-010`).
pub fn is_live_js_net_target() -> Bool {
  host_is_js_target()
}

///|
pub fn FakeNetClock::now_ms(self : FakeNetClock) -> Int {
  self.current_ms
}

///|
pub fn FakeNetClock::set_timeout(
  self : FakeNetClock,
  delay_ms : Int,
  cb : () -> Unit,
) -> Int {
  let safe_delay = if delay_ms < 0 { 0 } else { delay_ms }
  let id = self.next_id
  self.next_id += 1
  let max_int = 2147483647
  let fire_at = if safe_delay <= max_int - self.current_ms {
    self.current_ms + safe_delay
  } else {
    max_int
  }
  self.timers.push({ id, fire_at, cb, cancelled: false })
  id
}

///|
pub fn FakeNetClock::clear_timeout(self : FakeNetClock, timer_id : Int) -> Unit {
  for t in self.timers {
    if t.id == timer_id {
      t.cancelled = true
    }
  }
}

///|
pub impl NetClock for FakeNetClock with now_ms(self) {
  self.now_ms()
}

///|
pub impl NetClock for FakeNetClock with set_timeout(self, delay_ms, cb) {
  self.set_timeout(delay_ms, cb)
}

///|
pub impl NetClock for FakeNetClock with clear_timeout(self, timer_id) {
  self.clear_timeout(timer_id)
}

///|
/// Schedules a callback at an exact logical tick `fire_at` (clamped to `>= now_ms`)
/// with the next FIFO sequence ID. Used for reproducible same-tick race scripts (`SWB2-015`).
pub fn FakeNetClock::schedule_at(
  self : FakeNetClock,
  fire_at : Int,
  cb : () -> Unit,
) -> Int {
  let target = if fire_at < self.current_ms { self.current_ms } else { fire_at }
  let id = self.next_id
  self.next_id += 1
  self.timers.push({ id, fire_at: target, cb, cancelled: false })
  id
}

///|
/// Fires at most one due timer at or before `max_ms` in strict `(fire_at, id)` order.
pub fn FakeNetClock::step_until(self : FakeNetClock, max_ms : Int) -> Bool {
  let mut best_idx = -1
  for i = 0; i < self.timers.length(); i = i + 1 {
    let t = self.timers[i]
    if t.cancelled || t.fire_at > max_ms {
      continue
    }
    if best_idx < 0 {
      best_idx = i
    } else {
      let best = self.timers[best_idx]
      if t.fire_at < best.fire_at ||
        (t.fire_at == best.fire_at && t.id < best.id) {
        best_idx = i
      }
    }
  }
  if best_idx < 0 {
    return false
  }
  let entry = self.timers.remove(best_idx)
  if entry.cancelled {
    return self.step_until(max_ms)
  }
  self.current_ms = entry.fire_at
  (entry.cb)()
  true
}

///|
/// Fires up to `max_steps` scheduled timers in exact `(fire_at, id)` order,
/// advancing `current_ms` to each fired timer's tick.
pub fn FakeNetClock::step(self : FakeNetClock, max_steps : Int) -> Int {
  let mut fired = 0
  while fired < max_steps {
    if !self.step_until(2147483647) {
      break
    }
    fired += 1
  }
  fired
}

///|
/// Advances clock to `target_ms`, firing every non-cancelled timer with
/// `fire_at <= target_ms` in exact `(fire_at, id)` ascending order.
pub fn FakeNetClock::advance_to(self : FakeNetClock, target_ms : Int) -> Int {
  if target_ms < self.current_ms {
    return 0
  }
  let mut fired = 0
  while self.step_until(target_ms) {
    fired += 1
  }
  self.current_ms = target_ms
  fired
}

///|
/// Advances clock by `delta_ms` milliseconds.
pub fn FakeNetClock::advance_by(self : FakeNetClock, delta_ms : Int) -> Int {
  if delta_ms < 0 {
    return 0
  }
  let max_int = 2147483647
  let target = if delta_ms <= max_int - self.current_ms {
    self.current_ms + delta_ms
  } else {
    max_int
  }
  self.advance_to(target)
}

///|
/// Live browser `NetClock` delegating to `@web.BrowserClock`.
pub struct BrowserNetClock {
  priv inner : @web.BrowserClock
}

///|
pub fn BrowserNetClock::new() -> BrowserNetClock {
  { inner: @web.BrowserClock::new() }
}

///|
pub impl NetClock for BrowserNetClock with now_ms(self) {
  @web.ClockPort::now_ms(self.inner).to_int()
}

///|
pub impl NetClock for BrowserNetClock with set_timeout(self, delay_ms, cb) {
  @web.ClockPort::set_timeout(self.inner, delay_ms, cb)
}

///|
pub impl NetClock for BrowserNetClock with clear_timeout(self, timer_id) {
  @web.ClockPort::clear_timeout(self.inner, timer_id)
}

///|
/// Deterministic seeded xorshift32 PRNG for retry/reconnect jitter.
/// Uses pure 32-bit unsigned arithmetic for identical sequences across `native`, `js`, and `wasm-gc`.
pub struct SeededJitter {
  priv mut state : UInt
}

///|
pub fn SeededJitter::new(seed : Int) -> SeededJitter {
  let u = seed.reinterpret_as_uint()
  let init = if u == 0U { 0x9E3779B9U } else { u }
  { state: init }
}

///|
pub fn SeededJitter::next_u32(self : SeededJitter) -> UInt {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// Returns a deterministic integer in `[0, bound)` (or `0` when `bound <= 1`).
pub fn SeededJitter::next_int_bound(self : SeededJitter, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  let b = bound.reinterpret_as_uint()
  (self.next_u32() % b).reinterpret_as_int()
}

///|
/// Applies bounded deterministic jitter `jitter_percent` (`0..=100`) around `base_delay_ms`,
/// clamping the resulting delay to `[0, cap_ms]`.
pub fn SeededJitter::apply_jitter(
  self : SeededJitter,
  base_delay_ms : Int,
  jitter_percent : Int,
  cap_ms : Int,
) -> Int {
  let safe_cap = if cap_ms < 0 { 0 } else { cap_ms }
  let safe_base = if base_delay_ms < 0 {
    0
  } else if base_delay_ms > safe_cap {
    safe_cap
  } else {
    base_delay_ms
  }
  let pct = if jitter_percent < 0 {
    0
  } else if jitter_percent > 100 {
    100
  } else {
    jitter_percent
  }
  if pct == 0 || safe_base == 0 {
    return safe_base
  }
  // Compute span = floor(safe_base * pct / 100) without 32-bit overflow using Int64.
  let span64 = safe_base.to_int64() * pct.to_int64() / 100L
  let span = if span64 <= 0L {
    0
  } else if span64 > 1073741823L {
    1073741823
  } else {
    span64.to_int()
  }
  if span == 0 {
    return safe_base
  }
  // Symmetric offset in [-span, +span] clamped to [0, safe_cap].
  let offset = self.next_int_bound(span * 2 + 1) - span
  let candidate64 = safe_base.to_int64() + offset.to_int64()
  if candidate64 < 0L {
    0
  } else if candidate64 > safe_cap.to_int64() {
    safe_cap
  } else {
    candidate64.to_int()
  }
}

// ============================================================================
// Core HTTP Contracts (`SWB2-007`–`SWB2-011`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum HttpMethod {
  Get
  Head
  Post
  Put
  Patch
  Delete
  Options
}

///|
pub fn HttpMethod::to_wire_string(self : HttpMethod) -> String {
  match self {
    Get => "GET"
    Head => "HEAD"
    Post => "POST"
    Put => "PUT"
    Patch => "PATCH"
    Delete => "DELETE"
    Options => "OPTIONS"
  }
}

///|
/// Safe read-only methods retryable by default when body is replayable (`SWB2-009`).
/// Mutating writes (`Post`, `Put`, `Patch`, `Delete`) require an explicit `IdempotencyContract`.
pub fn HttpMethod::is_safe_read(self : HttpMethod) -> Bool {
  match self {
    Get | Head | Options => true
    Post | Put | Patch | Delete => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HttpHeader {
  name : String
  value : String
}

///|
#derive(Eq, Debug)
pub(all) enum HttpBody {
  Empty
  Text(String)
  Json(Json)
  BytesBody(Bytes)
  NonReplayableStream(Int)
}

///|
pub fn HttpBody::is_replayable(self : HttpBody) -> Bool {
  match self {
    NonReplayableStream(_) => false
    Empty | Text(_) | Json(_) | BytesBody(_) => true
  }
}

///|
/// Encodes body into exact UTF-8 or raw bytes.
pub fn HttpBody::encode_bytes(self : HttpBody) -> Bytes {
  match self {
    Empty => Bytes::make(0, b'\x00')
    Text(s) => @utf8.encode(s[:])
    Json(j) => @utf8.encode(j.stringify()[:])
    BytesBody(b) => b
    NonReplayableStream(n) => Bytes::make(if n < 0 { 0 } else { n }, b'\x00')
  }
}

///|
pub fn HttpBody::encoded_byte_len(self : HttpBody) -> Int {
  match self {
    Empty => 0
    Text(s) => net_utf8_byte_len(s)
    Json(j) => net_utf8_byte_len(j.stringify())
    BytesBody(b) => b.length()
    NonReplayableStream(n) => if n < 0 { 0 } else { n }
  }
}

///|
pub fn HttpBody::default_content_type(self : HttpBody) -> String? {
  match self {
    Empty => None
    Text(_) => Some("text/plain; charset=utf-8")
    Json(_) => Some("application/json")
    BytesBody(_) | NonReplayableStream(_) => Some("application/octet-stream")
  }
}

///|
/// Explicit server-backed idempotency contract required before retrying a write (`SWB2-009`).
#derive(Eq, Debug)
pub(all) struct IdempotencyContract {
  key : String
  header_name : String
}

///|
pub fn IdempotencyContract::new(
  key : String,
  header_name~ : String = "Idempotency-Key",
) -> IdempotencyContract {
  { key, header_name }
}

///|
#derive(Eq, Debug)
pub(all) enum ResponseDecoderKind {
  DecodeJson
  DecodeText
  DecodeBytes
}

///|
/// Typed response body decoder separating codec errors from transport/status errors (`SWB2-007`).
pub(all) struct ResponseDecoder[T] {
  kind : ResponseDecoderKind
  decode : (Bytes) -> Result[T, String]
}

///|
pub fn ResponseDecoder::bytes() -> ResponseDecoder[Bytes] {
  { kind: DecodeBytes, decode: fn(b) { Ok(b) } }
}

///|
pub fn ResponseDecoder::text() -> ResponseDecoder[String] {
  {
    kind: DecodeText,
    decode: fn(b) {
      try Ok(@utf8.decode(b[:])) catch {
        _ => Err("invalid UTF-8 text payload")
      }
    },
  }
}

///|
pub fn ResponseDecoder::json() -> ResponseDecoder[Json] {
  {
    kind: DecodeJson,
    decode: fn(b) {
      let text = try @utf8.decode(b[:]) catch {
        _ => return Err("invalid UTF-8 in JSON payload")
      }
      try Ok(@json.parse(text)) catch {
        err => Err("malformed JSON payload: " + err.to_string())
      }
    },
  }
}

///|
pub fn[T] ResponseDecoder::json_with(
  mapper : (Json) -> Result[T, String],
) -> ResponseDecoder[T] {
  {
    kind: DecodeJson,
    decode: fn(b) {
      let text = try @utf8.decode(b[:]) catch {
        _ => return Err("invalid UTF-8 in JSON payload")
      }
      let parsed = try @json.parse(text) catch {
        err => return Err("malformed JSON payload: " + err.to_string())
      }
      mapper(parsed)
    },
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ProgressMode {
  NoProgress
  DownloadOnly
  UploadRequired
  Bidirectional
}

///|
#derive(Eq, Debug)
pub(all) enum HttpAdapterChoice {
  StrictFetch
  PolicyGatedXhr
}

///|
/// Per-attempt byte transfer observation (`SWB2-011`).
#derive(Eq, Debug)
pub(all) struct TransferProgress {
  loaded_bytes : Int
  total_bytes : Int?
  attempt_id : Int
}

///|
/// Fetch/XHR/WS/SSE credentials policy (`SWB2-010`).
/// Defaults to `SameOrigin`; cross-origin credentials require explicit `Include(approved_origin~)`.
#derive(Eq, Debug)
pub(all) enum CredentialsMode {
  SameOrigin
  Omit
  Include(approved_origin~ : String)
}

///|
/// Strict `Deny` (Fetch `redirect: "error"`) vs explicit `AllowBrowserManaged` (needed for XHR upload).
#derive(Eq, Debug)
pub(all) enum RedirectPolicy {
  Deny
  AllowBrowserManaged
}

///|
/// Exact origin, scheme, credential, header, and capability policy (`SWB2-010`, `SWB2-011`).
#derive(Eq, Debug)
pub(all) struct OriginPolicy {
  base_url : String
  allowed_origins : Array[String]
  allowed_schemes : Array[String]
  allow_insecure_http : Bool
  allow_insecure_ws : Bool
  credentialed_origins : Array[String]
  redirect_policy : RedirectPolicy
  allowed_duplicate_headers : Array[String]
  allow_xhr_upload_adapter : Bool
  connect_src_origins : Array[String]
}

///|
/// Strict production-safe default origin policy anchored at `base_url`.
pub fn OriginPolicy::strict(
  base_url : String,
  allowed_origins~ : Array[String] = [],
  credentialed_origins~ : Array[String] = [],
  allow_insecure_http~ : Bool = false,
  allow_insecure_ws~ : Bool = false,
  redirect_policy~ : RedirectPolicy = Deny,
  allow_xhr_upload_adapter~ : Bool = false,
  connect_src_origins~ : Array[String] = [],
) -> OriginPolicy {
  let schemes : Array[String] = ["https", "wss"]
  if allow_insecure_http {
    schemes.push("http")
  }
  if allow_insecure_ws {
    schemes.push("ws")
  }
  {
    base_url,
    allowed_origins,
    allowed_schemes: schemes,
    allow_insecure_http,
    allow_insecure_ws,
    credentialed_origins,
    redirect_policy,
    allowed_duplicate_headers: [
      "accept", "accept-language", "cache-control", "if-none-match", "pragma",
    ],
    allow_xhr_upload_adapter,
    connect_src_origins,
  }
}

///|
/// Bounded retry policy shared across attempts under a single total deadline (`SWB2-009`).
#derive(Eq, Debug)
pub(all) struct RetryPolicy {
  max_attempts : Int
  initial_delay_ms : Int
  max_delay_ms : Int
  jitter_percent : Int
  retryable_statuses : Array[Int]
  retry_on_transport_error : Bool
  retry_on_timeout : Bool
  honor_retry_after : Bool
  max_retry_after_ms : Int
}

///|
pub fn RetryPolicy::none() -> RetryPolicy {
  {
    max_attempts: 1,
    initial_delay_ms: 0,
    max_delay_ms: 0,
    jitter_percent: 0,
    retryable_statuses: [],
    retry_on_transport_error: false,
    retry_on_timeout: false,
    honor_retry_after: false,
    max_retry_after_ms: 0,
  }
}

///|
pub fn RetryPolicy::bounded(
  max_attempts~ : Int = 3,
  initial_delay_ms~ : Int = 100,
  max_delay_ms~ : Int = 2000,
  jitter_percent~ : Int = 0,
  retryable_statuses~ : Array[Int] = [408, 429, 500, 502, 503, 504],
  retry_on_transport_error~ : Bool = true,
  retry_on_timeout~ : Bool = false,
  honor_retry_after~ : Bool = true,
  max_retry_after_ms~ : Int = 5000,
) -> RetryPolicy {
  {
    max_attempts: if max_attempts < 1 { 1 } else { max_attempts },
    initial_delay_ms: if initial_delay_ms < 0 { 0 } else { initial_delay_ms },
    max_delay_ms: if max_delay_ms < 0 { 0 } else { max_delay_ms },
    jitter_percent,
    retryable_statuses,
    retry_on_transport_error,
    retry_on_timeout,
    honor_retry_after,
    max_retry_after_ms: if max_retry_after_ms < 0 {
      0
    } else {
      max_retry_after_ms
    },
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HttpRequest {
  http_method : HttpMethod
  url : String
  headers : Array[HttpHeader]
  body : HttpBody
  credentials : CredentialsMode
  redirect_policy : RedirectPolicy?
  deadline_ms : Int
  max_response_bytes : Int
  retry_policy : RetryPolicy
  idempotency : IdempotencyContract?
  progress_mode : ProgressMode
  adapter : HttpAdapterChoice
}

///|
pub fn HttpRequest::new(
  http_method : HttpMethod,
  url : String,
  headers~ : Array[HttpHeader] = [],
  body~ : HttpBody = Empty,
  credentials~ : CredentialsMode = SameOrigin,
  redirect_policy~ : RedirectPolicy? = None,
  deadline_ms~ : Int = 30000,
  max_response_bytes~ : Int = 16777216,
  retry_policy~ : RetryPolicy = RetryPolicy::none(),
  idempotency~ : IdempotencyContract? = None,
  progress_mode~ : ProgressMode = NoProgress,
  adapter~ : HttpAdapterChoice = StrictFetch,
) -> HttpRequest {
  {
    http_method,
    url,
    headers,
    body,
    credentials,
    redirect_policy,
    deadline_ms,
    max_response_bytes,
    retry_policy,
    idempotency,
    progress_mode,
    adapter,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HttpResponse[T] {
  status : Int
  headers : Array[HttpHeader]
  body : T
  attempt_id : AttemptId
  url : String
}

///|
/// Distinct typed HTTP outcomes (`SWB2-007`–`SWB2-011`).
#derive(Eq, Debug)
pub(all) enum HttpError {
  HttpStatus(code~ : Int, headers~ : Array[HttpHeader], body~ : Bytes)
  ProtocolError(String)
  CodecError(String)
  TransportError(String)
  OpaqueResponse
  RedirectDenied(String)
  PolicyDenied(String)
  Timeout
  Cancelled
  UnsupportedCapability(String)
  UnsupportedTarget(String)
}

///|
/// Stable human-readable tag for canonical trace transcripts without leaking payloads.
pub fn HttpError::trace_tag(self : HttpError) -> String {
  match self {
    HttpStatus(code~, ..) => "HttpStatus(" + code.to_string() + ")"
    ProtocolError(msg) => "ProtocolError(" + msg + ")"
    CodecError(msg) => "CodecError(" + msg + ")"
    TransportError(msg) => "TransportError(" + msg + ")"
    OpaqueResponse => "OpaqueResponse"
    RedirectDenied(msg) => "RedirectDenied(" + msg + ")"
    PolicyDenied(msg) => "PolicyDenied(" + msg + ")"
    Timeout => "Timeout"
    Cancelled => "Cancelled"
    UnsupportedCapability(msg) => "UnsupportedCapability(" + msg + ")"
    UnsupportedTarget(msg) => "UnsupportedTarget(" + msg + ")"
  }
}

// ============================================================================
// Canonical Cross-Target Trace Events (`SWB2-015`)
// ============================================================================

///|
/// Canonical typed trace event for deterministic cross-target transcript verification.
/// Never records raw request/response bodies or credential header values.
#derive(Eq, Debug)
pub(all) enum NetTraceEvent {
  HttpDispatched(
    request_id~ : Int,
    attempt_id~ : Int,
    http_method~ : String,
    url~ : String,
    adapter~ : String,
    at_ms~ : Int
  )
  HttpProgress(
    request_id~ : Int,
    attempt_id~ : Int,
    direction~ : String,
    loaded_bytes~ : Int,
    total_bytes~ : Int?,
    at_ms~ : Int
  )
  HttpRetryScheduled(
    request_id~ : Int,
    next_attempt~ : Int,
    delay_ms~ : Int,
    at_ms~ : Int
  )
  HttpRetryCancelled(request_id~ : Int, at_ms~ : Int)
  HttpTerminal(request_id~ : Int, attempt_id~ : Int, outcome~ : String, at_ms~ : Int)
  HttpResourceDisposed(
    request_id~ : Int,
    attempt_id~ : Int,
    reason~ : String,
    at_ms~ : Int
  )
  WsConnecting(session_id~ : Int, epoch~ : Int, url~ : String, at_ms~ : Int)
  WsOpened(session_id~ : Int, epoch~ : Int, subprotocol~ : String, at_ms~ : Int)
  WsSent(session_id~ : Int, epoch~ : Int, bytes~ : Int, at_ms~ : Int)
  WsSendRejected(session_id~ : Int, reason~ : String, at_ms~ : Int)
  WsReceived(session_id~ : Int, epoch~ : Int, bytes~ : Int, at_ms~ : Int)
  WsStaleIgnored(
    session_id~ : Int,
    stale_epoch~ : Int,
    current_epoch~ : Int,
    kind~ : String,
    at_ms~ : Int
  )
  WsHeartbeatSent(session_id~ : Int, epoch~ : Int, at_ms~ : Int)
  WsHeartbeatExpired(session_id~ : Int, epoch~ : Int, at_ms~ : Int)
  WsReconnectScheduled(
    session_id~ : Int,
    next_epoch~ : Int,
    delay_ms~ : Int,
    at_ms~ : Int
  )
  WsOldMessagesDiscarded(
    session_id~ : Int,
    epoch~ : Int,
    count~ : Int,
    at_ms~ : Int
  )
  WsClosed(session_id~ : Int, epoch~ : Int, reason~ : String, at_ms~ : Int)
  SseConnecting(
    session_id~ : Int,
    epoch~ : Int,
    url~ : String,
    last_event_id~ : String?,
    adapter~ : String,
    at_ms~ : Int
  )
  SseOpened(
    session_id~ : Int,
    epoch~ : Int,
    content_type~ : String,
    at_ms~ : Int
  )
  SseEventAdmitted(
    session_id~ : Int,
    epoch~ : Int,
    event_type~ : String,
    id~ : String?,
    data_bytes~ : Int,
    at_ms~ : Int
  )
  SseQueuePaused(
    session_id~ : Int,
    epoch~ : Int,
    committed_id~ : String?,
    at_ms~ : Int
  )
  SseReconnectScheduled(
    session_id~ : Int,
    next_epoch~ : Int,
    delay_ms~ : Int,
    last_event_id~ : String?,
    at_ms~ : Int
  )
  SseStopped(session_id~ : Int, epoch~ : Int, reason~ : String, at_ms~ : Int)
}

///|
fn opt_int_str(v : Int?) -> String {
  match v {
    None => "none"
    Some(n) => n.to_string()
  }
}

///|
fn opt_str_str(v : String?) -> String {
  match v {
    None => "none"
    Some(s) => s
  }
}

///|
/// Deterministic single-line canonical serialization of a `NetTraceEvent`.
pub fn NetTraceEvent::to_canonical_line(self : NetTraceEvent) -> String {
  match self {
    HttpDispatched(request_id~, attempt_id~, http_method~, url~, adapter~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.dispatch:req=" +
      request_id.to_string() +
      ":att=" +
      attempt_id.to_string() +
      ":" +
      http_method +
      ":" +
      url +
      ":" +
      adapter
    HttpProgress(request_id~, attempt_id~, direction~, loaded_bytes~, total_bytes~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.progress:req=" +
      request_id.to_string() +
      ":att=" +
      attempt_id.to_string() +
      ":" +
      direction +
      ":" +
      loaded_bytes.to_string() +
      "/" +
      opt_int_str(total_bytes)
    HttpRetryScheduled(request_id~, next_attempt~, delay_ms~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.retry_sched:req=" +
      request_id.to_string() +
      ":next=" +
      next_attempt.to_string() +
      ":delay=" +
      delay_ms.to_string()
    HttpRetryCancelled(request_id~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.retry_cancel:req=" +
      request_id.to_string()
    HttpTerminal(request_id~, attempt_id~, outcome~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.terminal:req=" +
      request_id.to_string() +
      ":att=" +
      attempt_id.to_string() +
      ":" +
      outcome
    HttpResourceDisposed(request_id~, attempt_id~, reason~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":http.dispose:req=" +
      request_id.to_string() +
      ":att=" +
      attempt_id.to_string() +
      ":" +
      reason
    WsConnecting(session_id~, epoch~, url~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.connect:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      url
    WsOpened(session_id~, epoch~, subprotocol~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.open:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      subprotocol
    WsSent(session_id~, epoch~, bytes~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.sent:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":bytes=" +
      bytes.to_string()
    WsSendRejected(session_id~, reason~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.send_reject:sid=" +
      session_id.to_string() +
      ":" +
      reason
    WsReceived(session_id~, epoch~, bytes~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.recv:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":bytes=" +
      bytes.to_string()
    WsStaleIgnored(session_id~, stale_epoch~, current_epoch~, kind~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.stale:sid=" +
      session_id.to_string() +
      ":stale=" +
      stale_epoch.to_string() +
      ":cur=" +
      current_epoch.to_string() +
      ":" +
      kind
    WsHeartbeatSent(session_id~, epoch~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.hb_sent:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string()
    WsHeartbeatExpired(session_id~, epoch~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.hb_expired:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string()
    WsReconnectScheduled(session_id~, next_epoch~, delay_ms~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.reconn:sid=" +
      session_id.to_string() +
      ":next=" +
      next_epoch.to_string() +
      ":delay=" +
      delay_ms.to_string()
    WsOldMessagesDiscarded(session_id~, epoch~, count~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.discard:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":count=" +
      count.to_string()
    WsClosed(session_id~, epoch~, reason~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":ws.close:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      reason
    SseConnecting(session_id~, epoch~, url~, last_event_id~, adapter~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.connect:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      url +
      ":id=" +
      opt_str_str(last_event_id) +
      ":" +
      adapter
    SseOpened(session_id~, epoch~, content_type~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.open:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      content_type
    SseEventAdmitted(session_id~, epoch~, event_type~, id~, data_bytes~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.event:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      event_type +
      ":id=" +
      opt_str_str(id) +
      ":bytes=" +
      data_bytes.to_string()
    SseQueuePaused(session_id~, epoch~, committed_id~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.paused:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":cursor=" +
      opt_str_str(committed_id)
    SseReconnectScheduled(session_id~, next_epoch~, delay_ms~, last_event_id~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.reconn:sid=" +
      session_id.to_string() +
      ":next=" +
      next_epoch.to_string() +
      ":delay=" +
      delay_ms.to_string() +
      ":id=" +
      opt_str_str(last_event_id)
    SseStopped(session_id~, epoch~, reason~, at_ms~) =>
      "@" +
      at_ms.to_string() +
      ":sse.stop:sid=" +
      session_id.to_string() +
      ":ep=" +
      epoch.to_string() +
      ":" +
      reason
  }
}

///|
/// Shared deterministic trace recorder across HTTP, WebSocket, and SSE mocks (`SWB2-015`).
pub struct NetTraceRecorder {
  priv events : Array[NetTraceEvent]
}

///|
pub fn NetTraceRecorder::new() -> NetTraceRecorder {
  { events: [] }
}

///|
pub fn NetTraceRecorder::record(
  self : NetTraceRecorder,
  ev : NetTraceEvent,
) -> Unit {
  self.events.push(ev)
}

///|
pub fn NetTraceRecorder::events(self : NetTraceRecorder) -> Array[NetTraceEvent] {
  let out : Array[NetTraceEvent] = []
  for e in self.events {
    out.push(e)
  }
  out
}

///|
pub fn NetTraceRecorder::clear(self : NetTraceRecorder) -> Unit {
  self.events.clear()
}

///|
pub fn NetTraceRecorder::to_canonical_lines(
  self : NetTraceRecorder,
) -> Array[String] {
  let out : Array[String] = []
  for e in self.events {
    out.push(e.to_canonical_line())
  }
  out
}

///|
pub fn NetTraceRecorder::to_canonical_transcript(
  self : NetTraceRecorder,
) -> String {
  let buf = StringBuilder()
  let n = self.events.length()
  for i = 0; i < n; i = i + 1 {
    if i > 0 {
      buf.write_char('\n')
    }
    buf.write_string(self.events[i].to_canonical_line())
  }
  buf.to_string()
}
