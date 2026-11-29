// MoonBit Agentic Platform — OpenTelemetry W3C Trace Propagation & Fleet Metrics (Sec 18)
//
// Provides:
// 1. W3C Trace Context `traceparent` parsing, validation, and deterministic child span derivation
// 2. OpenTelemetry-compatible JSONL span exporter (agent -> tool -> validation -> commit)
// 3. Fleet economics metrics collector: commits/hr, abort & retry rates, wasted validation compute,
//    queue latency p50/p95, evidence-cache hit rate, and human-review minutes per accepted change.

///|
#derive(Eq, Debug)
pub struct TraceContext {
  version : String
  trace_id : String
  span_id : String
  trace_flags : String
}

///|
#derive(Eq, Debug)
pub(all) enum SpanStatus {
  Unset
  Ok
  Error(String)
}

///|
#derive(Eq, Debug)
pub struct Span {
  trace_id : String
  span_id : String
  parent_span_id : String?
  trace_flags : String
  name : String
  kind : String
  start_time_ms : Int64
  end_time_ms : Int64
  status : SpanStatus
  attributes : Array[(String, String)]
}

///|
fn is_lower_hex_char(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn is_hex_string(s : String, expected_len : Int) -> Bool {
  if s.length() != expected_len {
    return false
  }
  for i = 0; i < s.length(); i = i + 1 {
    if !is_lower_hex_char(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_all_zeros(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    if s[i].to_int() != 48 {
      return false
    }
  }
  true
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn slice_str(s : String, start : Int, end : Int) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < end && i < s.length() {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn split_by_dash(s : String) -> Array[String] {
  let parts : Array[String] = []
  let mut start = 0
  for i = 0; i < s.length(); i = i + 1 {
    if s[i].to_int() == 45 {
      parts.push(slice_str(s, start, i))
      start = i + 1
    }
  }
  parts.push(slice_str(s, start, s.length()))
  parts
}

///|
/// Parse a W3C Trace Context `traceparent` header:
/// `00-<32-hex-trace-id>-<16-hex-span-id>-<2-hex-flags>`
pub fn parse_traceparent(header : String) -> TraceContext? {
  let lower = ascii_lower(header)
  let parts = split_by_dash(lower)
  if parts.length() != 4 {
    return None
  }
  let version = parts[0]
  let trace_id = parts[1]
  let span_id = parts[2]
  let trace_flags = parts[3]
  if version != "00" {
    return None
  }
  if !is_hex_string(trace_id, 32) || is_all_zeros(trace_id) {
    return None
  }
  if !is_hex_string(span_id, 16) || is_all_zeros(span_id) {
    return None
  }
  if !is_hex_string(trace_flags, 2) {
    return None
  }
  Some({ version, trace_id, span_id, trace_flags })
}

///|
pub fn TraceContext::to_header(self : TraceContext) -> String {
  "\{self.version}-\{self.trace_id}-\{self.span_id}-\{self.trace_flags}"
}

///|
/// Deterministically derive a non-zero 32-hex trace id or 16-hex span id via UTF-8 SHA-256.
pub fn derive_trace_id(seed : String) -> String {
  let hex = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(seed)))
  let candidate = slice_str(hex, 0, 32)
  if is_all_zeros(candidate) {
    "00000000000000000000000000000001"
  } else {
    candidate
  }
}

///|
pub fn derive_span_id(seed : String) -> String {
  let hex = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(seed)))
  let candidate = slice_str(hex, 0, 16)
  if is_all_zeros(candidate) {
    "0000000000000001"
  } else {
    candidate
  }
}

///|
pub fn root_context(seed : String) -> TraceContext {
  {
    version: "00",
    trace_id: derive_trace_id("trace:" + seed),
    span_id: derive_span_id("span:" + seed),
    trace_flags: "01",
  }
}

///|
pub fn TraceContext::child(self : TraceContext, child_seed : String) -> TraceContext {
  {
    version: self.version,
    trace_id: self.trace_id,
    span_id: derive_span_id(self.trace_id + ":" + self.span_id + ":" + child_seed),
    trace_flags: self.trace_flags,
  }
}

///|
pub fn make_span(
  ctx : TraceContext,
  parent_span_id : String?,
  name : String,
  kind : String,
  start_time_ms : Int64,
  end_time_ms : Int64,
  status : SpanStatus,
  attributes : Array[(String, String)],
) -> Span {
  {
    trace_id: ctx.trace_id,
    span_id: ctx.span_id,
    parent_span_id,
    trace_flags: ctx.trace_flags,
    name,
    kind,
    start_time_ms,
    end_time_ms,
    status,
    attributes,
  }
}

///|
pub fn Span::duration_ms(self : Span) -> Int64 {
  if self.end_time_ms >= self.start_time_ms {
    self.end_time_ms - self.start_time_ms
  } else {
    0L
  }
}

///|
pub fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 34 {
      buf.write_string("\\\"")
    } else if c == 92 {
      buf.write_string("\\\\")
    } else if c == 10 {
      buf.write_string("\\n")
    } else if c == 13 {
      buf.write_string("\\r")
    } else if c == 9 {
      buf.write_string("\\t")
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
/// Serialize a single span as one OpenTelemetry-compatible JSONL line.
pub fn Span::to_jsonl(self : Span) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":\"moonbit-otel-span/1\"")
  buf.write_string(",\"trace_id\":\"")
  buf.write_string(json_escape(self.trace_id))
  buf.write_string("\",\"span_id\":\"")
  buf.write_string(json_escape(self.span_id))
  buf.write_string("\",\"parent_span_id\":")
  match self.parent_span_id {
    Some(pid) => {
      buf.write_string("\"")
      buf.write_string(json_escape(pid))
      buf.write_string("\"")
    }
    None => buf.write_string("null")
  }
  buf.write_string(",\"trace_flags\":\"")
  buf.write_string(json_escape(self.trace_flags))
  buf.write_string("\",\"name\":\"")
  buf.write_string(json_escape(self.name))
  buf.write_string("\",\"kind\":\"")
  buf.write_string(json_escape(self.kind))
  buf.write_string("\",\"start_time_ms\":")
  buf.write_string(self.start_time_ms.to_string())
  buf.write_string(",\"end_time_ms\":")
  buf.write_string(self.end_time_ms.to_string())
  buf.write_string(",\"duration_ms\":")
  buf.write_string(self.duration_ms().to_string())
  match self.status {
    Unset => buf.write_string(",\"status\":\"unset\"")
    Ok => buf.write_string(",\"status\":\"ok\"")
    Error(msg) => {
      buf.write_string(",\"status\":\"error\",\"error_message\":\"")
      buf.write_string(json_escape(msg))
      buf.write_string("\"")
    }
  }
  buf.write_string(",\"attributes\":{")
  for i = 0; i < self.attributes.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(",")
    }
    let (k, v) = self.attributes[i]
    buf.write_string("\"")
    buf.write_string(json_escape(k))
    buf.write_string("\":\"")
    buf.write_string(json_escape(v))
    buf.write_string("\"")
  }
  buf.write_string("}}")
  buf.to_string()
}

///|
pub struct TraceRecorder {
  spans : Array[Span]
}

///|
pub fn TraceRecorder::new() -> TraceRecorder {
  { spans: [] }
}

///|
pub fn TraceRecorder::record(self : TraceRecorder, span : Span) -> Unit {
  self.spans.push(span)
}

///|
pub fn TraceRecorder::export_jsonl(self : TraceRecorder) -> String {
  let buf = StringBuilder()
  for i = 0; i < self.spans.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('\n')
    }
    buf.write_string(self.spans[i].to_jsonl())
  }
  buf.to_string()
}

// --------------------------------------------------------------------------
// Fleet Economics Metrics Collector (Architecture Sec 18)
// --------------------------------------------------------------------------

///|
#derive(Eq, Debug)
pub(all) enum CandidateOutcomeKind {
  Landed
  Aborted
  Retried
  Reverted
}

///|
#derive(Eq, Debug)
pub struct FleetMetricsSnapshot {
  window_seconds : Double
  total_submissions : Int
  accepted_commits : Int
  aborted_candidates : Int
  retried_candidates : Int
  reverted_commits : Int
  commits_per_hour : Double
  abort_rate : Double
  retry_rate : Double
  total_validation_compute_ms : Int64
  wasted_validation_compute_ms : Int64
  wasted_compute_ratio : Double
  queue_latency_p50_ms : Int64
  queue_latency_p95_ms : Int64
  cache_hits : Int
  cache_misses : Int
  evidence_cache_hit_rate : Double
  total_review_minutes : Double
  human_review_minutes_per_accepted : Double
}

///|
pub struct FleetMetricsCollector {
  window_seconds : Double
  mut total_submissions : Int
  mut accepted_commits : Int
  mut aborted_candidates : Int
  mut retried_candidates : Int
  mut reverted_commits : Int
  mut total_validation_compute_ms : Int64
  mut wasted_validation_compute_ms : Int64
  queue_latencies_ms : Array[Int64]
  mut cache_hits : Int
  mut cache_misses : Int
  mut total_review_minutes : Double
}

///|
pub fn FleetMetricsCollector::new(window_seconds : Double) -> FleetMetricsCollector {
  {
    window_seconds,
    total_submissions: 0,
    accepted_commits: 0,
    aborted_candidates: 0,
    retried_candidates: 0,
    reverted_commits: 0,
    total_validation_compute_ms: 0L,
    wasted_validation_compute_ms: 0L,
    queue_latencies_ms: [],
    cache_hits: 0,
    cache_misses: 0,
    total_review_minutes: 0.0,
  }
}

///|
pub fn FleetMetricsCollector::record_candidate(
  self : FleetMetricsCollector,
  outcome : CandidateOutcomeKind,
  validation_compute_ms : Int64,
  queue_latency_ms : Int64,
  review_minutes : Double,
) -> Unit {
  self.total_submissions = self.total_submissions + 1
  self.total_validation_compute_ms = self.total_validation_compute_ms +
    validation_compute_ms
  self.queue_latencies_ms.push(queue_latency_ms)
  self.total_review_minutes = self.total_review_minutes + review_minutes
  match outcome {
    Landed => self.accepted_commits = self.accepted_commits + 1
    Aborted => {
      self.aborted_candidates = self.aborted_candidates + 1
      self.wasted_validation_compute_ms = self.wasted_validation_compute_ms +
        validation_compute_ms
    }
    Retried => {
      self.retried_candidates = self.retried_candidates + 1
      self.wasted_validation_compute_ms = self.wasted_validation_compute_ms +
        validation_compute_ms
    }
    Reverted => {
      self.reverted_commits = self.reverted_commits + 1
      self.wasted_validation_compute_ms = self.wasted_validation_compute_ms +
        validation_compute_ms
    }
  }
}

///|
pub fn FleetMetricsCollector::record_cache_lookup(
  self : FleetMetricsCollector,
  hit : Bool,
) -> Unit {
  if hit {
    self.cache_hits = self.cache_hits + 1
  } else {
    self.cache_misses = self.cache_misses + 1
  }
}

///|
fn sort_i64(values : Array[Int64]) -> Array[Int64] {
  let out : Array[Int64] = []
  for i = 0; i < values.length(); i = i + 1 {
    out.push(values[i])
  }
  out.sort()
  out
}

///|
pub fn percentile_i64(values : Array[Int64], pct : Int) -> Int64 {
  if values.length() == 0 {
    return 0L
  }
  let sorted = sort_i64(values)
  let n = sorted.length()
  // Nearest-rank ceiling index: ceil(pct/100 * n) - 1, clamped to [0, n-1]
  let raw_idx = (pct * n + 99) / 100 - 1
  let idx = if raw_idx < 0 {
    0
  } else if raw_idx >= n {
    n - 1
  } else {
    raw_idx
  }
  sorted[idx]
}

///|
pub fn FleetMetricsCollector::snapshot(
  self : FleetMetricsCollector,
) -> FleetMetricsSnapshot {
  let commits_per_hour = if self.window_seconds > 0.0 {
    self.accepted_commits.to_double() * 3600.0 / self.window_seconds
  } else {
    0.0
  }
  let abort_rate = if self.total_submissions > 0 {
    self.aborted_candidates.to_double() / self.total_submissions.to_double()
  } else {
    0.0
  }
  let retry_rate = if self.total_submissions > 0 {
    self.retried_candidates.to_double() / self.total_submissions.to_double()
  } else {
    0.0
  }
  let wasted_compute_ratio = if self.total_validation_compute_ms > 0L {
    self.wasted_validation_compute_ms.to_double() /
    self.total_validation_compute_ms.to_double()
  } else {
    0.0
  }
  let total_cache = self.cache_hits + self.cache_misses
  let evidence_cache_hit_rate = if total_cache > 0 {
    self.cache_hits.to_double() / total_cache.to_double()
  } else {
    0.0
  }
  let human_review_minutes_per_accepted = if self.accepted_commits > 0 {
    self.total_review_minutes / self.accepted_commits.to_double()
  } else {
    0.0
  }
  {
    window_seconds: self.window_seconds,
    total_submissions: self.total_submissions,
    accepted_commits: self.accepted_commits,
    aborted_candidates: self.aborted_candidates,
    retried_candidates: self.retried_candidates,
    reverted_commits: self.reverted_commits,
    commits_per_hour,
    abort_rate,
    retry_rate,
    total_validation_compute_ms: self.total_validation_compute_ms,
    wasted_validation_compute_ms: self.wasted_validation_compute_ms,
    wasted_compute_ratio,
    queue_latency_p50_ms: percentile_i64(self.queue_latencies_ms, 50),
    queue_latency_p95_ms: percentile_i64(self.queue_latencies_ms, 95),
    cache_hits: self.cache_hits,
    cache_misses: self.cache_misses,
    evidence_cache_hit_rate,
    total_review_minutes: self.total_review_minutes,
    human_review_minutes_per_accepted,
  }
}

///|
pub fn FleetMetricsSnapshot::to_json(self : FleetMetricsSnapshot) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":\"moonbit-fleet-metrics/1\"")
  buf.write_string(",\"window_seconds\":")
  buf.write_string(self.window_seconds.to_string())
  buf.write_string(",\"total_submissions\":")
  buf.write_string(self.total_submissions.to_string())
  buf.write_string(",\"accepted_commits\":")
  buf.write_string(self.accepted_commits.to_string())
  buf.write_string(",\"aborted_candidates\":")
  buf.write_string(self.aborted_candidates.to_string())
  buf.write_string(",\"retried_candidates\":")
  buf.write_string(self.retried_candidates.to_string())
  buf.write_string(",\"reverted_commits\":")
  buf.write_string(self.reverted_commits.to_string())
  buf.write_string(",\"commits_per_hour\":")
  buf.write_string(self.commits_per_hour.to_string())
  buf.write_string(",\"abort_rate\":")
  buf.write_string(self.abort_rate.to_string())
  buf.write_string(",\"retry_rate\":")
  buf.write_string(self.retry_rate.to_string())
  buf.write_string(",\"total_validation_compute_ms\":")
  buf.write_string(self.total_validation_compute_ms.to_string())
  buf.write_string(",\"wasted_validation_compute_ms\":")
  buf.write_string(self.wasted_validation_compute_ms.to_string())
  buf.write_string(",\"wasted_compute_ratio\":")
  buf.write_string(self.wasted_compute_ratio.to_string())
  buf.write_string(",\"queue_latency_p50_ms\":")
  buf.write_string(self.queue_latency_p50_ms.to_string())
  buf.write_string(",\"queue_latency_p95_ms\":")
  buf.write_string(self.queue_latency_p95_ms.to_string())
  buf.write_string(",\"cache_hits\":")
  buf.write_string(self.cache_hits.to_string())
  buf.write_string(",\"cache_misses\":")
  buf.write_string(self.cache_misses.to_string())
  buf.write_string(",\"evidence_cache_hit_rate\":")
  buf.write_string(self.evidence_cache_hit_rate.to_string())
  buf.write_string(",\"total_review_minutes\":")
  buf.write_string(self.total_review_minutes.to_string())
  buf.write_string(",\"human_review_minutes_per_accepted\":")
  buf.write_string(self.human_review_minutes_per_accepted.to_string())
  buf.write_string("}")
  buf.to_string()
}
