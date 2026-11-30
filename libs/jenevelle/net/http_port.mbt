///|
/// Typed `HttpPort`, single-terminal-outcome lifecycle, total deadline,
/// bounded retry engine, progress capability checks, and `BrowserHttpPort`
/// (`SWB2-007`–`SWB2-011`).

///|
/// Low-level validated single-attempt HTTP request passed to a transport adapter.
#derive(Eq, Debug)
pub(all) struct RawHttpRequest {
  request_id : RequestId
  attempt_id : AttemptId
  http_method : HttpMethod
  url : String
  redacted_url : String
  headers : Array[HttpHeader]
  body_bytes : Bytes
  has_body : Bool
  credentials : CredentialsMode
  redirect_policy : RedirectPolicy
  max_response_bytes : Int
  progress_mode : ProgressMode
  adapter : HttpAdapterChoice
}

///|
/// Low-level raw HTTP response returned by a single transport attempt.
#derive(Eq, Debug)
pub(all) struct RawHttpResponse {
  status : Int
  headers : Array[HttpHeader]
  body : Bytes
  final_url : String
}

///|
/// Typed HTTP port trait (`SWB2-007`–`SWB2-011`).
/// Use `http_send` with any `ResponseDecoder[T]` to decode typed payloads while keeping
/// status, protocol, codec, and transport failures strictly distinct.
pub(open) trait HttpPort {
  send_raw(
    Self,
    req : HttpRequest,
    on_progress : (TransferProgress) -> Unit,
    on_complete : (Result[HttpResponse[Bytes], HttpError]) -> Unit,
  ) -> @web.AbortHandle
}

///|
/// Submits `req` over any `HttpPort` and decodes its body with `decoder` (`SWB2-007`).
pub fn[P : HttpPort, T] http_send(
  port : P,
  req : HttpRequest,
  decoder : ResponseDecoder[T],
  on_progress~ : (TransferProgress) -> Unit = fn(_) { () },
  on_complete : (Result[HttpResponse[T], HttpError]) -> Unit,
) -> @web.AbortHandle {
  port.send_raw(req, on_progress, fn(res) {
    match res {
      Err(err) => on_complete(Err(err))
      Ok(raw) =>
        match (decoder.decode)(raw.body) {
          Ok(val) =>
            on_complete(
              Ok({
                status: raw.status,
                headers: raw.headers,
                body: val,
                attempt_id: raw.attempt_id,
                url: raw.url,
              }),
            )
          Err(msg) => on_complete(Err(CodecError(msg)))
        }
    }
  })
}

///|
fn int_array_contains(arr : Array[Int], needle : Int) -> Bool {
  for v in arr {
    if v == needle {
      return true
    }
  }
  false
}

///|
fn adapter_trace_name(adapter : HttpAdapterChoice) -> String {
  match adapter {
    StrictFetch => "fetch"
    PolicyGatedXhr => "xhr"
  }
}

///|
/// Determines whether `req` is replay-safe for retry (`SWB2-009`):
/// - Non-replayable bodies (`NonReplayableStream`) are NEVER retried.
/// - Safe reads (`GET`, `HEAD`, `OPTIONS`) are retryable by default.
/// - Writes (`POST`, `PUT`, `PATCH`, `DELETE`) require an explicit non-empty
///   `IdempotencyContract`, and any caller-supplied wire header matching the
///   contract header name (case-insensitive) must normalize to the exact key.
pub fn is_request_replayable(req : HttpRequest) -> Bool {
  if !req.body.is_replayable() {
    return false
  }
  if req.http_method.is_safe_read() {
    return true
  }
  match req.idempotency {
    Some(contract) => {
      let norm_key = trim_ascii_ows(contract.key)
      if norm_key.length() == 0 ||
        !is_valid_header_name(contract.header_name) ||
        !is_valid_header_value(norm_key) {
        return false
      }
      let lower_idemp = ascii_lower(contract.header_name)
      if is_forbidden_request_header(lower_idemp) {
        return false
      }
      let mut seen = 0
      for h in req.headers {
        if ascii_lower(h.name) == lower_idemp {
          seen += 1
          if seen > 1 || trim_ascii_ows(h.value) != norm_key {
            return false
          }
        }
      }
      true
    }
    None => false
  }
}

///|
/// Verifies that the final normalized wire headers carry exactly one header
/// matching `contract.header_name` (case-insensitive) with the exact non-empty
/// normalized contract key before retries are enabled (`SWB2-009`).
fn wire_headers_satisfy_idempotency(
  validated_headers : Array[HttpHeader],
  contract : IdempotencyContract,
) -> Bool {
  let norm_key = trim_ascii_ows(contract.key)
  let lower_idemp = ascii_lower(contract.header_name)
  if norm_key.length() == 0 || lower_idemp.length() == 0 {
    return false
  }
  let mut matches = 0
  for h in validated_headers {
    if ascii_lower(h.name) == lower_idemp {
      if h.value.length() == 0 || h.value != norm_key {
        return false
      }
      matches += 1
    }
  }
  matches == 1
}

///|
fn header_list_has_name(headers : Array[HttpHeader], lower_name : String) -> Bool {
  for h in headers {
    if ascii_lower(h.name) == lower_name {
      return true
    }
  }
  false
}

///|
/// Shared pure-MoonBit HTTP execution engine enforcing:
/// - Pre-I/O URL, origin, credentials, header, and capability-policy validation (`SWB2-010`, `SWB2-011`)
/// - Exactly one terminal outcome across abort / deadline / reader completion races (`SWB2-008`)
/// - Bounded retry only for replayable requests under `max_attempts` and shared total `deadline_ms` (`SWB2-009`)
/// - Monotonic per-attempt progress with `total_bytes = None` when untrustworthy (`SWB2-011`)
pub fn[T, C : NetClock] execute_http_request(
  request_id : Int,
  req : HttpRequest,
  decoder : ResponseDecoder[T],
  policy : OriginPolicy,
  clock : C,
  jitter : SeededJitter,
  trace : NetTraceRecorder?,
  start_attempt : (
    RawHttpRequest,
    (String, TransferProgress) -> Unit,
    (Result[RawHttpResponse, HttpError]) -> Unit,
  ) -> @web.AbortHandle,
  on_progress : (TransferProgress) -> Unit,
  on_complete : (Result[HttpResponse[T], HttpError]) -> Unit,
) -> @web.AbortHandle {
  let rec = fn(ev : NetTraceEvent) -> Unit {
    match trace {
      Some(t) => t.record(ev)
      None => ()
    }
  }
  // 1. Pre-I/O URL & exact-origin check.
  let parsed = match authorize_http_url(req.url, policy) {
    Ok(p) => p
    Err(err) => {
      rec(
        HttpTerminal(
          request_id~,
          attempt_id=0,
          outcome=err.trace_tag(),
          at_ms=clock.now_ms(),
        ),
      )
      on_complete(Err(err))
      return @web.AbortHandle::noop()
    }
  }
  // 2. Pre-I/O credentials check.
  match authorize_credentials(req.credentials, parsed, policy) {
    Ok(_) => ()
    Err(err) => {
      rec(
        HttpTerminal(
          request_id~,
          attempt_id=0,
          outcome=err.trace_tag(),
          at_ms=clock.now_ms(),
        ),
      )
      on_complete(Err(err))
      return @web.AbortHandle::noop()
    }
  }
  // 3. Pre-I/O capability-policy check (XHR vs Fetch, UploadRequired + RedirectPolicy::Deny).
  let (chosen_adapter, eff_redirect) = match
    validate_http_capabilities(req, policy, parsed) {
    Ok(v) => v
    Err(err) => {
      rec(
        HttpTerminal(
          request_id~,
          attempt_id=0,
          outcome=err.trace_tag(),
          at_ms=clock.now_ms(),
        ),
      )
      on_complete(Err(err))
      return @web.AbortHandle::noop()
    }
  }
  // 4. Assemble headers (including IdempotencyContract & default Content-Type) and validate RFC 9110.
  let combined_headers : Array[HttpHeader] = []
  for h in req.headers {
    combined_headers.push(h)
  }
  match req.idempotency {
    Some(contract) => {
      let norm_key = trim_ascii_ows(contract.key)
      if norm_key.length() == 0 || !is_valid_header_name(contract.header_name) {
        let err = HttpError::PolicyDenied(
          "IdempotencyContract requires non-empty valid header_name and key",
        )
        rec(
          HttpTerminal(
            request_id~,
            attempt_id=0,
            outcome=err.trace_tag(),
            at_ms=clock.now_ms(),
          ),
        )
        on_complete(Err(err))
        return @web.AbortHandle::noop()
      }
      let lower_idemp = ascii_lower(contract.header_name)
      let mut existing_count = 0
      for h in combined_headers {
        if ascii_lower(h.name) == lower_idemp {
          existing_count += 1
          let existing_val = trim_ascii_ows(h.value)
          if existing_val.length() == 0 || existing_val != norm_key {
            let err = HttpError::PolicyDenied(
              "existing " +
              lower_idemp +
              " header is empty or conflicts with IdempotencyContract",
            )
            rec(
              HttpTerminal(
                request_id~,
                attempt_id=0,
                outcome=err.trace_tag(),
                at_ms=clock.now_ms(),
              ),
            )
            on_complete(Err(err))
            return @web.AbortHandle::noop()
          }
        }
      }
      if existing_count == 0 {
        combined_headers.push({ name: contract.header_name, value: norm_key })
      }
    }
    None => ()
  }
  match req.body.default_content_type() {
    Some(ct) =>
      if !header_list_has_name(combined_headers, "content-type") {
        combined_headers.push({ name: "content-type", value: ct })
      }
    None => ()
  }
  let validated_headers = match validate_request_headers(combined_headers, policy) {
    Ok(hs) => hs
    Err(err) => {
      rec(
        HttpTerminal(
          request_id~,
          attempt_id=0,
          outcome=err.trace_tag(),
          at_ms=clock.now_ms(),
        ),
      )
      on_complete(Err(err))
      return @web.AbortHandle::noop()
    }
  }
  let body_bytes = req.body.encode_bytes()
  let has_body = match req.body {
    Empty => false
    _ => true
  }
  let replayable = is_request_replayable(req) &&
    (if req.http_method.is_safe_read() {
      true
    } else {
      match req.idempotency {
        Some(contract) =>
          wire_headers_satisfy_idempotency(validated_headers, contract)
        None => false
      }
    })
  let max_attempts = if req.retry_policy.max_attempts < 1 {
    1
  } else {
    req.retry_policy.max_attempts
  }
  let max_delay_cap = if req.retry_policy.max_delay_ms < 0 {
    0
  } else {
    req.retry_policy.max_delay_ms
  }
  let init_delay = if req.retry_policy.initial_delay_ms < 0 {
    0
  } else if req.retry_policy.initial_delay_ms > max_delay_cap {
    max_delay_cap
  } else {
    req.retry_policy.initial_delay_ms
  }

  // Mutable shared execution state guarded by `settled` and `active_attempt`.
  let mut settled = false
  let mut active_attempt = 0
  let mut next_backoff_delay = init_delay
  let mut deadline_timer_id = 0
  let mut retry_timer_id = 0
  let mut active_transport_abort : @web.AbortHandle? = None
  let mut max_down_loaded = 0
  let mut max_up_loaded = 0

  let clear_timers = fn() -> Unit {
    if deadline_timer_id != 0 {
      clock.clear_timeout(deadline_timer_id)
      deadline_timer_id = 0
    }
    if retry_timer_id != 0 {
      clock.clear_timeout(retry_timer_id)
      retry_timer_id = 0
    }
  }

  let abort_active_transport = fn(reason : String) -> Unit {
    match active_transport_abort {
      Some(h) => {
        active_transport_abort = None
        h.abort()
        rec(
          HttpResourceDisposed(
            request_id~,
            attempt_id=active_attempt,
            reason~,
            at_ms=clock.now_ms(),
          ),
        )
      }
      None => ()
    }
  }

  let settle = fn(
    result : Result[HttpResponse[T], HttpError],
    dispose_reason : String,
  ) -> Unit {
    if settled {
      return
    }
    settled = true
    let final_attempt = active_attempt
    let had_retry = retry_timer_id != 0
    clear_timers()
    if had_retry {
      rec(HttpRetryCancelled(request_id~, at_ms=clock.now_ms()))
    }
    abort_active_transport(dispose_reason)
    active_attempt = -1
    let tag = match result {
      Ok(r) => "Ok(" + r.status.to_string() + ")"
      Err(e) => e.trace_tag()
    }
    rec(
      HttpTerminal(
        request_id~,
        attempt_id=final_attempt,
        outcome=tag,
        at_ms=clock.now_ms(),
      ),
    )
    on_complete(result)
  }

  // Arm shared total deadline timer once across ALL attempts (`SWB2-008`, `SWB2-009`).
  if req.deadline_ms > 0 {
    deadline_timer_id = clock.set_timeout(req.deadline_ms, fn() {
      deadline_timer_id = 0
      settle(Err(Timeout), "deadline_timeout")
    })
  }

  let rec_launch_ref : Ref[(Int) -> Unit] = { val: fn(_) { () } }

  let schedule_retry = fn(
    next_attempt_num : Int,
    retry_after_opt : Int?,
  ) -> Unit {
    if settled {
      return
    }
    let base_delay = next_backoff_delay
    // Advance next backoff via formally verified `@proofs.grow_retry_delay` (`KernelRetryDelayGrowth`).
    let safe_cap = if max_delay_cap < 0 { 0 } else { max_delay_cap }
    let safe_delay = if base_delay < 0 {
      0
    } else if base_delay > safe_cap {
      safe_cap
    } else {
      base_delay
    }
    next_backoff_delay = @proofs.grow_retry_delay(safe_delay, safe_cap)
    let jittered = jitter.apply_jitter(
      base_delay,
      req.retry_policy.jitter_percent,
      max_delay_cap,
    )
    let delay = match retry_after_opt {
      Some(ra_ms) => if ra_ms > jittered { ra_ms } else { jittered }
      None => jittered
    }
    rec(
      HttpRetryScheduled(
        request_id~,
        next_attempt=next_attempt_num,
        delay_ms=delay,
        at_ms=clock.now_ms(),
      ),
    )
    retry_timer_id = clock.set_timeout(delay, fn() {
      retry_timer_id = 0
      if !settled {
        (rec_launch_ref.val)(next_attempt_num)
      }
    })
  }

  let launch_attempt = fn(attempt_num : Int) -> Unit {
    if settled {
      return
    }
    active_attempt = attempt_num
    max_down_loaded = 0
    max_up_loaded = 0
    let raw_req : RawHttpRequest = {
      request_id: { value: request_id },
      attempt_id: { value: attempt_num },
      http_method: req.http_method,
      url: parsed.canonical_url,
      redacted_url: parsed.redacted_url,
      headers: validated_headers,
      body_bytes,
      has_body,
      credentials: req.credentials,
      redirect_policy: eff_redirect,
      max_response_bytes: req.max_response_bytes,
      progress_mode: req.progress_mode,
      adapter: chosen_adapter,
    }
    rec(
      HttpDispatched(
        request_id~,
        attempt_id=attempt_num,
        http_method=req.http_method.to_wire_string(),
        url=parsed.redacted_url,
        adapter=adapter_trace_name(chosen_adapter),
        at_ms=clock.now_ms(),
      ),
    )
    let handle = start_attempt(
      raw_req,
      fn(direction, prog) {
        if settled || active_attempt != attempt_num {
          return
        }
        let clamped_loaded = if direction == "upload" {
          let v = if prog.loaded_bytes < max_up_loaded {
            max_up_loaded
          } else {
            prog.loaded_bytes
          }
          max_up_loaded = v
          v
        } else {
          let v = if prog.loaded_bytes < max_down_loaded {
            max_down_loaded
          } else {
            prog.loaded_bytes
          }
          max_down_loaded = v
          v
        }
        // Only expose total_bytes when positive and consistent with loaded_bytes.
        let safe_total : Int? = match prog.total_bytes {
          Some(t) => if t > 0 && t >= clamped_loaded { Some(t) } else { None }
          None => None
        }
        let clean_prog : TransferProgress = {
          loaded_bytes: clamped_loaded,
          total_bytes: safe_total,
          attempt_id: attempt_num,
        }
        rec(
          HttpProgress(
            request_id~,
            attempt_id=attempt_num,
            direction~,
            loaded_bytes=clamped_loaded,
            total_bytes=safe_total,
            at_ms=clock.now_ms(),
          ),
        )
        on_progress(clean_prog)
      },
      fn(outcome) {
        if settled || active_attempt != attempt_num {
          return
        }
        // Release active transport reference before retry or decode.
        active_transport_abort = None
        match outcome {
          Ok(raw_resp) => {
            // Re-validate final post-redirect URL against OriginPolicy & credentials
            // (critical under AllowBrowserManaged so disallowed redirects fail closed).
            let response_url = if raw_resp.final_url.length() > 0 {
              match authorize_http_url(raw_resp.final_url, policy) {
                Ok(final_parsed) =>
                  match
                    authorize_credentials(
                      req.credentials,
                      final_parsed,
                      policy,
                    ) {
                    Ok(_) => final_parsed.canonical_url
                    Err(cred_err) => {
                      settle(
                        Err(
                          RedirectDenied(
                            "redirect target denied by credentials policy: " +
                            cred_err.trace_tag(),
                          ),
                        ),
                        "redirect_policy_denied",
                      )
                      return
                    }
                  }
                Err(url_err) => {
                  settle(
                    Err(
                      RedirectDenied(
                        "redirect target denied by OriginPolicy: " +
                        url_err.trace_tag(),
                      ),
                    ),
                    "redirect_policy_denied",
                  )
                  return
                }
              }
            } else {
              parsed.canonical_url
            }
            if req.max_response_bytes > 0 &&
              raw_resp.body.length() > req.max_response_bytes {
              settle(
                Err(
                  ProtocolError(
                    "response body exceeds max_response_bytes (" +
                    raw_resp.body.length().to_string() +
                    " > " +
                    req.max_response_bytes.to_string() +
                    ")",
                  ),
                ),
                "size_limit_exceeded",
              )
              return
            }
            if raw_resp.status >= 200 && raw_resp.status < 300 {
              match (decoder.decode)(raw_resp.body) {
                Ok(decoded) =>
                  settle(
                    Ok({
                      status: raw_resp.status,
                      headers: raw_resp.headers,
                      body: decoded,
                      attempt_id: { value: attempt_num },
                      url: response_url,
                    }),
                    "completed",
                  )
                Err(msg) => settle(Err(CodecError(msg)), "codec_error")
              }
            } else {
              let status_err = HttpError::HttpStatus(
                code=raw_resp.status,
                headers=raw_resp.headers,
                body=raw_resp.body,
              )
              let can_retry = replayable &&
                attempt_num < max_attempts &&
                int_array_contains(
                  req.retry_policy.retryable_statuses,
                  raw_resp.status,
                )
              if can_retry {
                let ra_opt = if req.retry_policy.honor_retry_after {
                  parse_retry_after_ms(
                    raw_resp.headers,
                    req.retry_policy.max_retry_after_ms,
                  )
                } else {
                  None
                }
                schedule_retry(attempt_num + 1, ra_opt)
              } else {
                settle(Err(status_err), "http_status")
              }
            }
          }
          Err(err) => {
            let retryable_err = match err {
              TransportError(_) => req.retry_policy.retry_on_transport_error
              Timeout => req.retry_policy.retry_on_timeout
              _ => false
            }
            if replayable && retryable_err && attempt_num < max_attempts {
              schedule_retry(attempt_num + 1, None)
            } else {
              settle(Err(err), "attempt_error")
            }
          }
        }
      },
    )
    if settled {
      handle.abort()
    } else if active_attempt == attempt_num {
      active_transport_abort = Some(handle)
    }
  }

  rec_launch_ref.val = launch_attempt
  launch_attempt(1)

  @web.AbortHandle::new(fn() { settle(Err(Cancelled), "caller_abort") })
}

// ============================================================================
// Live BrowserHttpPort (delegates to `net_js.mbt` / `net_other.mbt`)
// ============================================================================

///|
/// Live browser HTTP port backed by `fetch` + `AbortController` + `ReadableStream`
/// (and policy-gated `XMLHttpRequest` for opt-in upload progress) on `js`,
/// and deterministic `UnsupportedTarget` with zero egress on `native` and headless `wasm-gc`.
pub struct BrowserHttpPort {
  priv policy : OriginPolicy
  priv clock : BrowserNetClock
  priv jitter : SeededJitter
  priv mut next_request_id : Int
}

///|
pub fn BrowserHttpPort::new(
  policy : OriginPolicy,
  jitter_seed~ : Int = 0x517CC1B7,
) -> BrowserHttpPort {
  {
    policy,
    clock: BrowserNetClock::new(),
    jitter: SeededJitter::new(jitter_seed),
    next_request_id: 1,
  }
}

///|
pub fn[T] BrowserHttpPort::send(
  self : BrowserHttpPort,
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
    None,
    fn(raw_req, on_dir_prog, on_done) {
      let prog_cb = fn(p : TransferProgress) -> Unit {
        let dir = match raw_req.adapter {
          PolicyGatedXhr =>
            match raw_req.progress_mode {
              UploadRequired => "upload"
              _ => "download"
            }
          StrictFetch => "download"
        }
        on_dir_prog(dir, p)
      }
      match raw_req.adapter {
        StrictFetch => host_http_fetch_start(raw_req, prog_cb, on_done)
        PolicyGatedXhr => host_http_xhr_start(raw_req, prog_cb, on_done)
      }
    },
    on_progress,
    on_complete,
  )
}

///|
pub impl HttpPort for BrowserHttpPort with send_raw(
  self,
  req,
  on_progress,
  on_complete,
) {
  self.send(req, ResponseDecoder::bytes(), on_progress~, on_complete)
}
