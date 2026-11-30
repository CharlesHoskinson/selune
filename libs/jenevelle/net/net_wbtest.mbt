///|
/// Comprehensive white-box test suite covering ALL 9 requirements (`SWB2-007`–`SWB2-015`)
/// and ALL 21 OpenSpec scenarios identically across `native`, `js`, and `wasm-gc`.

///|
fn test_utf8(s : String) -> Bytes {
  @utf8.encode(s[:])
}

///|
fn test_policy(
  allowed_origins~ : Array[String] = [],
  credentialed_origins~ : Array[String] = [],
  allow_insecure_http~ : Bool = false,
  allow_insecure_ws~ : Bool = false,
  redirect_policy~ : RedirectPolicy = Deny,
  allow_xhr_upload_adapter~ : Bool = false,
  connect_src_origins~ : Array[String] = [],
) -> OriginPolicy {
  OriginPolicy::strict(
    "https://app.example.com",
    allowed_origins~,
    credentialed_origins~,
    allow_insecure_http~,
    allow_insecure_ws~,
    redirect_policy~,
    allow_xhr_upload_adapter~,
    connect_src_origins~,
  )
}

// ============================================================================
// Pure-Int proof mirrors & explicit lexical string comparison
// ============================================================================

///|
test "proof mirrors: v2_grow_retry_delay and v2_admit_charged_bytes overflow safety" {
  assert_eq(v2_grow_retry_delay(0, 1000), 0)
  assert_eq(v2_grow_retry_delay(100, 1000), 200)
  assert_eq(v2_grow_retry_delay(600, 1000), 1000)
  assert_eq(v2_grow_retry_delay(1000, 1000), 1000)
  // Overflow boundary: near Int32 max (2147483647) must never wrap negative.
  assert_eq(v2_grow_retry_delay(1500000000, 2147483647), 2147483647)
  assert_eq(v2_grow_retry_delay(1073741823, 2147483647), 2147483646)
  assert_eq(v2_grow_retry_delay(1073741824, 2147483647), 2147483647)

  assert_eq(v2_admit_charged_bytes(0, 100, 40), (true, 40))
  assert_eq(v2_admit_charged_bytes(40, 100, 60), (true, 100))
  assert_eq(v2_admit_charged_bytes(40, 100, 61), (false, 40))
  // Overflow boundary: used + incoming would overflow Int32 if summed naively.
  assert_eq(v2_admit_charged_bytes(2000000000, 2147483647, 200000000), (false, 2000000000))
  assert_eq(v2_admit_charged_bytes(2000000000, 2147483647, 147483647), (true, 2147483647))
}

///|
test "explicit UTF-16 lexical comparison avoids RC1 shortlex ordering" {
  // In shortlex, "z" < "aa" (shorter wins); in true lexical order, "aa" < "z".
  assert_eq(net_lexical_compare("aa", "z") < 0, true)
  assert_eq(net_lexical_compare("z", "aa") > 0, true)
  assert_eq(net_lexical_compare("abc", "abc"), 0)
  assert_eq(net_lexical_compare("ab", "abc") < 0, true)
  let sorted = net_sort_strings_lexical(["z", "aa", "b", "aaa"])
  assert_eq(sorted, ["aa", "aaa", "b", "z"])
  let hdrs = net_sort_headers_lexical([
    { name: "z-tag", value: "1" },
    { name: "accept", value: "text/plain" },
    { name: "accept", value: "application/json" },
  ])
  assert_eq(hdrs[0], { name: "accept", value: "application/json" })
  assert_eq(hdrs[1], { name: "accept", value: "text/plain" })
  assert_eq(hdrs[2], { name: "z-tag", value: "1" })
}

// ============================================================================
// SWB2-007: Typed HTTP Requests (Payload, Status, Codec & Transport Fixtures)
// ============================================================================

///|
test "SWB2-007: typed JSON, text, bytes codecs, status error, and codec error fixtures" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)

  // 1. JSON success preserving response headers
  port.push_script(
    Respond(
      status=200,
      headers=[
        { name: "content-type", value: "application/json" },
        { name: "x-request-id", value: "req-42" },
      ],
      chunks=[test_utf8("{\"ok\":true,\"count\":7}")],
      initial_delay_ms=10,
      chunk_delay_ms=0,
      total_bytes=Some(21),
      upload_steps=[],
    ),
  )
  let mut json_res : Result[HttpResponse[Json], HttpError]? = None
  ignore(
    http_send(
      port,
      HttpRequest::new(
        Post,
        "/api/items",
        body=Json(Json::object(Map([("name", Json::string("demo"))]))),
      ),
      ResponseDecoder::json(),
      fn(r) { json_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(20))
  match json_res {
    Some(Ok(resp)) => {
      assert_eq(resp.status, 200)
      assert_eq(resp.headers.length(), 2)
      assert_eq(resp.headers[1], { name: "x-request-id", value: "req-42" })
      assert_eq(resp.body.stringify(), "{\"ok\":true,\"count\":7}")
    }
    _ => fail("expected Ok JSON response")
  }

  // 2. Text success
  port.push_script(
    Respond(
      status=200,
      headers=[{ name: "content-type", value: "text/plain" }],
      chunks=[test_utf8("hello selune")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=Some(12),
      upload_steps=[],
    ),
  )
  let mut text_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    http_send(
      port,
      HttpRequest::new(Get, "/api/greeting"),
      ResponseDecoder::text(),
      fn(r) { text_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match text_res {
    Some(Ok(resp)) => assert_eq(resp.body, "hello selune")
    _ => fail("expected Ok text response")
  }

  // 3. Binary success
  let bin = Bytes::from_array([b'\x00', b'\xFF', b'\x42', b'\x7F'])
  port.push_script(
    Respond(
      status=200,
      headers=[{ name: "content-type", value: "application/octet-stream" }],
      chunks=[bin],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=Some(4),
      upload_steps=[],
    ),
  )
  let mut bin_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    http_send(
      port,
      HttpRequest::new(Put, "/api/blob", body=BytesBody(bin)),
      ResponseDecoder::bytes(),
      fn(r) { bin_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match bin_res {
    Some(Ok(resp)) => assert_eq(resp.body, bin)
    _ => fail("expected Ok bytes response")
  }

  // 4. Declared non-success HTTP 404 status preserves headers and body
  port.push_script(
    Respond(
      status=404,
      headers=[{ name: "x-err", value: "not-found" }],
      chunks=[test_utf8("missing")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=Some(7),
      upload_steps=[],
    ),
  )
  let mut status_res : Result[HttpResponse[Json], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/missing"),
      ResponseDecoder::json(),
      fn(r) { status_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match status_res {
    Some(Err(HttpStatus(code=404, headers~, body~))) => {
      assert_eq(headers, [{ name: "x-err", value: "not-found" }])
      assert_eq(body, test_utf8("missing"))
    }
    _ => fail("expected HttpStatus(404)")
  }

  // 5. Malformed 200 JSON payload -> distinct CodecError
  port.push_script(
    Respond(
      status=200,
      headers=[{ name: "content-type", value: "application/json" }],
      chunks=[test_utf8("{not valid json")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let mut codec_res : Result[HttpResponse[Json], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/corrupt"),
      ResponseDecoder::json(),
      fn(r) { codec_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match codec_res {
    Some(Err(CodecError(_))) => ()
    _ => fail("expected CodecError for malformed 200 JSON")
  }
}

///|
test "SWB2-007: transport error before headers is distinct from status and codec errors" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  port.push_script(FailTransport(delay_ms=15, message="ECONNRESET"))
  let mut res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/down"),
      ResponseDecoder::text(),
      fn(r) { res = Some(r) },
    ),
  )
  ignore(clock.advance_by(20))
  assert_eq(res, Some(Err(TransportError("ECONNRESET"))))

  // Interrupted mid-stream body failure also surfaces as TransportError
  port.push_script(
    FailBodyMidStream(
      headers=[],
      initial_chunks=[test_utf8("partial")],
      chunk_delay_ms=5,
      fail_delay_ms=10,
      message="stream truncated",
    ),
  )
  let mut mid_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/trunc", progress_mode=DownloadOnly),
      ResponseDecoder::text(),
      fn(r) { mid_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(30))
  assert_eq(mid_res, Some(Err(TransportError("stream truncated"))))
}

// ============================================================================
// SWB2-008: HTTP Cancellation and Deadline
// ============================================================================

///|
test "SWB2-008: abort race - deadline emits Timeout once, cancels reader, ignores late success" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  // Chunk 1 at t=10, chunk 2 (completion) at t=100; deadline is t=50.
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("part1"), test_utf8("part2")],
      initial_delay_ms=10,
      chunk_delay_ms=90,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let outcomes : Array[Result[HttpResponse[String], HttpError]] = []
  let progresses : Array[TransferProgress] = []
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "/api/slow",
        deadline_ms=50,
        progress_mode=DownloadOnly,
      ),
      ResponseDecoder::text(),
      on_progress=fn(p) { progresses.push(p) },
      fn(r) { outcomes.push(r) },
    ),
  )
  // At t=20: first chunk received, reader still active.
  ignore(clock.advance_to(20))
  assert_eq(progresses.length(), 1)
  assert_eq(port.active_reader_count(), 1)
  assert_eq(outcomes.length(), 0)

  // At t=50: deadline fires -> Timeout emitted ONCE, host reader cancelled.
  ignore(clock.advance_to(50))
  assert_eq(outcomes, [Err(Timeout)])
  assert_eq(port.active_reader_count(), 0)
  assert_eq(port.disposed_reader_count(), 1)
  assert_eq(clock.pending_count(), 0)

  // Inject late host success & late progress AFTER deadline -> must be completely ignored!
  assert_eq(
    port.inject_stale_completion(
      1,
      Ok({
        status: 200,
        headers: [],
        body: test_utf8("late"),
        final_url: "https://app.example.com/api/slow",
      }),
    ),
    true,
  )
  assert_eq(
    port.inject_stale_progress(
      1,
      "download",
      { loaded_bytes: 99, total_bytes: None, attempt_id: 1 },
    ),
    true,
  )
  ignore(clock.advance_to(200))
  assert_eq(outcomes.length(), 1)
  assert_eq(progresses.length(), 1)
}

///|
test "SWB2-008: retry wait cancellation clears timer and prevents new transport attempt" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  port.push_script(FailTransport(delay_ms=10, message="transient"))
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("should-not-run")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let outcomes : Array[Result[HttpResponse[String], HttpError]] = []
  let abort_h = port.send(
    HttpRequest::new(
      Get,
      "/api/retry-cancel",
      deadline_ms=5000,
      retry_policy=RetryPolicy::bounded(
        max_attempts=3,
        initial_delay_ms=200,
        max_delay_ms=1000,
      ),
    ),
    ResponseDecoder::text(),
    fn(r) { outcomes.push(r) },
  )
  // Attempt 1 fails at t=10 -> retry scheduled for t=210.
  ignore(clock.advance_to(50))
  assert_eq(port.dispatched_requests().length(), 1)
  assert_eq(outcomes.length(), 0)
  // Cancel while waiting for retry timer!
  abort_h.abort()
  // Repeated abort is idempotent.
  abort_h.abort()
  assert_eq(outcomes, [Err(Cancelled)])
  assert_eq(clock.pending_count(), 0)
  // Advancing far past t=210 starts ZERO new attempts.
  ignore(clock.advance_to(1000))
  assert_eq(port.dispatched_requests().length(), 1)
  assert_eq(outcomes.length(), 1)
}

// ============================================================================
// SWB2-009: HTTP Retry Policy
// ============================================================================

///|
test "SWB2-009: replayable GET retries with bounded backoff and shared total deadline" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  // Attempt 1: 503 with Retry-After: 1 (1000ms) at t=10
  port.push_script(
    Respond(
      status=503,
      headers=[{ name: "Retry-After", value: "1" }],
      chunks=[test_utf8("busy")],
      initial_delay_ms=10,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  // Attempt 2: 200 OK at t=1010 + 15 = 1025
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("recovered")],
      initial_delay_ms=15,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let mut res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "/api/data",
        deadline_ms=1500,
        retry_policy=RetryPolicy::bounded(
          max_attempts=3,
          initial_delay_ms=100,
          max_delay_ms=2000,
          honor_retry_after=true,
          max_retry_after_ms=2000,
        ),
      ),
      ResponseDecoder::text(),
      fn(r) { res = Some(r) },
    ),
  )
  ignore(clock.advance_to(500))
  // Still waiting for Retry-After=1000ms (until t=1010).
  assert_eq(port.dispatched_requests().length(), 1)
  assert_eq(res, None)
  ignore(clock.advance_to(1010))
  assert_eq(port.dispatched_requests().length(), 2)
  ignore(clock.advance_to(1025))
  match res {
    Some(Ok(resp)) => {
      assert_eq(resp.body, "recovered")
      assert_eq(resp.attempt_id.value, 2)
    }
    _ => fail("expected retry attempt 2 to succeed")
  }
  assert_eq(clock.pending_count(), 0)

  // Verify shared total deadline expires BEFORE attempt 3 can fire.
  let clock2 = FakeNetClock::new()
  let port2 = MockHttpPort::new(test_policy(), clock2)
  port2.push_script(FailTransport(delay_ms=20, message="net1"))
  port2.push_script(FailTransport(delay_ms=20, message="net2"))
  port2.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("too-late")],
      initial_delay_ms=10,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let mut dl_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port2.send(
      HttpRequest::new(
        Get,
        "/api/budget",
        deadline_ms=250,
        retry_policy=RetryPolicy::bounded(
          max_attempts=3,
          initial_delay_ms=100,
          max_delay_ms=1000,
        ),
      ),
      ResponseDecoder::text(),
      fn(r) { dl_res = Some(r) },
    ),
  )
  // t=20 fail -> retry1 at t=120 -> t=140 fail -> retry2 would be at t=340 (> deadline 250)!
  ignore(clock2.advance_to(500))
  assert_eq(dl_res, Some(Err(Timeout)))
  assert_eq(port2.dispatched_requests().length(), 2)
  assert_eq(clock2.pending_count(), 0)
}

///|
test "SWB2-009: unsafe replay - unguarded writes and non-replayable bodies never retry" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  let retry = RetryPolicy::bounded(max_attempts=3, initial_delay_ms=50, max_delay_ms=200)

  // 1. POST without IdempotencyContract -> must send ONCE.
  port.push_script(FailTransport(delay_ms=5, message="drop"))
  let mut post_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Post,
        "/api/orders",
        body=Text("{\"amt\":10}"),
        retry_policy=retry,
      ),
      ResponseDecoder::text(),
      fn(r) { post_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(500))
  assert_eq(post_res, Some(Err(TransportError("drop"))))
  assert_eq(port.dispatched_requests().length(), 1)

  // 2. POST WITH IdempotencyContract BUT NonReplayableStream -> must send ONCE.
  port.push_script(FailTransport(delay_ms=5, message="stream-drop"))
  let mut stream_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Post,
        "/api/upload",
        body=NonReplayableStream(1024),
        idempotency=Some(IdempotencyContract::new("idem-1")),
        retry_policy=retry,
      ),
      ResponseDecoder::text(),
      fn(r) { stream_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(500))
  assert_eq(stream_res, Some(Err(TransportError("stream-drop"))))
  assert_eq(port.dispatched_requests().length(), 2)

  // 3. POST WITH IdempotencyContract AND replayable JSON body -> DOES retry and sends key header!
  port.push_script(FailTransport(delay_ms=5, message="retry-me"))
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("created")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let mut idem_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Post,
        "/api/orders",
        body=Json(Json::object(Map([("item", Json::string("book"))]))),
        idempotency=Some(IdempotencyContract::new("idem-key-99")),
        retry_policy=retry,
      ),
      ResponseDecoder::text(),
      fn(r) { idem_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(500))
  match idem_res {
    Some(Ok(resp)) => {
      assert_eq(resp.body, "created")
      assert_eq(resp.attempt_id.value, 2)
    }
    _ => fail("expected idempotency-protected replayable POST to succeed on retry")
  }
  let reqs = port.dispatched_requests()
  assert_eq(reqs.length(), 4)
  assert_eq(
    reqs[3].headers.contains({ name: "idempotency-key", value: "idem-key-99" }),
    true,
  )
}

// ============================================================================
// SWB2-010: Network Origin, Header, Credentials, Redirect & Native Egress Policy
// ============================================================================

///|
test "SWB2-010: browser policy matrix rejects disallowed origins, URLs, headers, credentials before I/O" {
  let policy = test_policy(
    allowed_origins=["HTTPS://API.PARTNER.EXAMPLE:443"],
    credentialed_origins=["https://api.partner.example"],
  )
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(policy, clock)

  // Allowed canonicalized cross-origin & relative URL parse cleanly
  match parse_and_resolve_url("HTTPS://API.PARTNER.EXAMPLE:443/v1/x?tok=secret", policy.base_url) {
    Ok(p) => {
      assert_eq(p.origin, "https://api.partner.example")
      assert_eq(p.redacted_url, "https://api.partner.example/v1/x")
    }
    Err(e) => fail("unexpected parse error: " + e)
  }

  let denied_urls = [
    "https://evil.example.com/steal",
    "http://app.example.com/insecure",
    "javascript:alert(1)",
    "https://user:pass@app.example.com/auth",
    "https://app.example.com\\@evil.example.com",
    "//evil.example.com/network-path",
    "https://app.example.com/ctrl\nline",
  ]
  for u in denied_urls {
    let mut r : Result[HttpResponse[Bytes], HttpError]? = None
    ignore(
      port.send(
        HttpRequest::new(Get, u),
        ResponseDecoder::bytes(),
        fn(x) { r = Some(x) },
      ),
    )
    match r {
      Some(Err(PolicyDenied(_))) => ()
      _ => fail("expected PolicyDenied for URL: " + u)
    }
  }

  // Malformed, control-containing, forbidden, and duplicate singleton headers fail before I/O
  let bad_header_sets : Array[Array[HttpHeader]] = [
    [{ name: "Bad Header", value: "x" }],
    [{ name: "X-Inject", value: "ok\r\nEvil: 1" }],
    [{ name: "X-Null", value: "a\u{0000}b" }],
    [{ name: "Host", value: "evil.example.com" }],
    [{ name: "Origin", value: "https://evil.example.com" }],
    [{ name: "Cookie", value: "sid=123" }],
    [{ name: "Sec-Fetch-Site", value: "same-origin" }],
    [{ name: "Proxy-Authorization", value: "Basic x" }],
    [{ name: "Content-Length", value: "99" }],
    [{ name: "Transfer-Encoding", value: "chunked" }],
    [
      { name: "Content-Type", value: "text/plain" },
      { name: "content-type", value: "application/json" },
    ],
  ]
  for hs in bad_header_sets {
    let mut r : Result[HttpResponse[Bytes], HttpError]? = None
    ignore(
      port.send(
        HttpRequest::new(Get, "/api/ok", headers=hs),
        ResponseDecoder::bytes(),
        fn(x) { r = Some(x) },
      ),
    )
    match r {
      Some(Err(PolicyDenied(_))) => ()
      _ => fail("expected PolicyDenied for invalid/forbidden headers")
    }
  }

  // Cross-origin Include with mismatched approved_origin fails before I/O
  let mut cred_mismatch : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "https://api.partner.example/me",
        credentials=Include(approved_origin="https://other.example"),
      ),
      ResponseDecoder::bytes(),
      fn(x) { cred_mismatch = Some(x) },
    ),
  )
  match cred_mismatch {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied for mismatched approved_origin")
  }

  // Zero I/O dispatched across ALL denied cases!
  assert_eq(port.dispatched_requests().length(), 0)

  // Authorized cross-origin credentialed request succeeds, and OpaqueResponse returns typed failure
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("authed")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let mut cred_ok : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "https://api.partner.example/me",
        credentials=Include(approved_origin="https://api.partner.example"),
      ),
      ResponseDecoder::text(),
      fn(x) { cred_ok = Some(x) },
    ),
  )
  port.push_script(FailOpaque(delay_ms=5))
  let mut opaque_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "https://api.partner.example/opaque"),
      ResponseDecoder::text(),
      fn(x) { opaque_res = Some(x) },
    ),
  )
  ignore(clock.advance_by(20))
  match cred_ok {
    Some(Ok(resp)) => assert_eq(resp.body, "authed")
    _ => fail("expected authorized credentialed CORS request to succeed")
  }
  assert_eq(opaque_res, Some(Err(OpaqueResponse)))
}

///|
test "SWB2-010: strict redirect denial and zero live native/headless egress" {
  let policy = test_policy(redirect_policy=Deny)
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(policy, clock)

  // Request cannot weaken OriginPolicy::Deny to AllowBrowserManaged
  let mut weaken_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "/api/redir",
        redirect_policy=Some(AllowBrowserManaged),
      ),
      ResponseDecoder::bytes(),
      fn(x) { weaken_res = Some(x) },
    ),
  )
  match weaken_res {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied when weakening RedirectPolicy::Deny")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // Strict redirect denial refuses redirect with typed RedirectDenied
  port.push_script(FailRedirect(delay_ms=5, location="https://evil.example.com"))
  let mut redir_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/redir"),
      ResponseDecoder::bytes(),
      fn(x) { redir_res = Some(x) },
    ),
  )
  ignore(clock.advance_by(10))
  assert_eq(redir_res, Some(Err(RedirectDenied("https://evil.example.com"))))

  // BrowserHttpPort / BrowserWebSocketPort / BrowserSsePort enforce pre-I/O policy on all targets
  let live_http = BrowserHttpPort::new(policy)
  let mut live_denied : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    live_http.send(
      HttpRequest::new(Get, "https://evil.example.com/blocked"),
      ResponseDecoder::bytes(),
      fn(x) { live_denied = Some(x) },
    ),
  )
  match live_denied {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected BrowserHttpPort PolicyDenied before egress")
  }

  // On native and headless wasm-gc, live ports MUST return UnsupportedTarget without connecting!
  if !is_live_js_net_target() {
    let mut http_unsup : Result[HttpResponse[Bytes], HttpError]? = None
    ignore(
      live_http.send(
        HttpRequest::new(Get, "/api/live"),
        ResponseDecoder::bytes(),
        fn(x) { http_unsup = Some(x) },
      ),
    )
    match http_unsup {
      Some(Err(UnsupportedTarget(_))) => ()
      _ => fail("expected UnsupportedTarget on native/wasm-gc BrowserHttpPort")
    }

    let live_ws = BrowserWebSocketPort::new(policy)
    let ws_events : Array[WsEvent] = []
    ignore(
      live_ws.connect(WsConfig::new("/ws/live"), fn(ev) { ws_events.push(ev) }),
    )
    match ws_events {
      [Closed(reason=UnsupportedTarget(_), ..)] => ()
      _ => fail("expected UnsupportedTarget on native/wasm-gc BrowserWebSocketPort")
    }

    let live_sse = BrowserSsePort::new(policy)
    let sse_events : Array[SseSessionEvent] = []
    ignore(
      live_sse.open(SseRequest::new("/sse/live"), fn(ev) { sse_events.push(ev) }),
    )
    match sse_events {
      [SseStoppedEvent(reason=UnsupportedTarget(_), ..)] => ()
      _ => fail("expected UnsupportedTarget on native/wasm-gc BrowserSsePort")
    }
  }
}

// ============================================================================
// SWB2-011: Transfer Progress Capabilities
// ============================================================================

///|
test "SWB2-011: stream download progress is monotone with absent untrustworthy total" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  port.push_script(
    Respond(
      status=200,
      headers=[{ name: "content-encoding", value: "gzip" }],
      chunks=[test_utf8("aaaa"), test_utf8("bbbbb"), test_utf8("cccccc")],
      initial_delay_ms=10,
      chunk_delay_ms=10,
      total_bytes=None,
      upload_steps=[],
    ),
  )
  let seen : Array[TransferProgress] = []
  let mut res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/stream", progress_mode=DownloadOnly),
      ResponseDecoder::text(),
      on_progress=fn(p) { seen.push(p) },
      fn(r) { res = Some(r) },
    ),
  )
  ignore(clock.advance_by(100))
  assert_eq(seen, [
    { loaded_bytes: 4, total_bytes: None, attempt_id: 1 },
    { loaded_bytes: 9, total_bytes: None, attempt_id: 1 },
    { loaded_bytes: 15, total_bytes: None, attempt_id: 1 },
  ])
  match res {
    Some(Ok(r)) => assert_eq(r.body, "aaaabbbbbcccccc")
    _ => fail("expected Ok streamed download")
  }
}

///|
test "SWB2-011: upload capability matrix - StrictFetch fails, XHR reports bytes, Deny+Upload rejected" {
  // 1. StrictFetch rejects UploadRequired before sending
  let strict_policy = test_policy(redirect_policy=Deny)
  let clock1 = FakeNetClock::new()
  let fetch_port = MockHttpPort::new(strict_policy, clock1)
  let mut fetch_up : Result[HttpResponse[String], HttpError]? = None
  ignore(
    fetch_port.send(
      HttpRequest::new(
        Post,
        "/api/upload",
        body=BytesBody(Bytes::make(64, b'\x41')),
        progress_mode=UploadRequired,
        adapter=StrictFetch,
      ),
      ResponseDecoder::text(),
      fn(r) { fetch_up = Some(r) },
    ),
  )
  match fetch_up {
    Some(Err(UnsupportedCapability(_))) => ()
    _ => fail("expected StrictFetch to reject UploadRequired before dispatch")
  }
  assert_eq(fetch_port.dispatched_requests().length(), 0)

  // 2. Incompatible progress policy: UploadRequired + RedirectPolicy::Deny on XHR fails before upload
  let deny_xhr_policy = test_policy(
    redirect_policy=Deny,
    allow_xhr_upload_adapter=true,
    connect_src_origins=["'self'"],
  )
  let clock2 = FakeNetClock::new()
  let bad_xhr_port = MockHttpPort::new(deny_xhr_policy, clock2)
  let mut incompat_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    bad_xhr_port.send(
      HttpRequest::new(
        Post,
        "/api/upload",
        body=BytesBody(Bytes::make(64, b'\x41')),
        progress_mode=UploadRequired,
        adapter=PolicyGatedXhr,
      ),
      ResponseDecoder::text(),
      fn(r) { incompat_res = Some(r) },
    ),
  )
  match incompat_res {
    Some(Err(UnsupportedCapability(_))) => ()
    _ => fail("expected UnsupportedCapability for UploadRequired + RedirectPolicy::Deny")
  }
  assert_eq(bad_xhr_port.dispatched_requests().length(), 0)

  // 3. Policy-conforming same-origin XHR with AllowBrowserManaged + connect-src reports upload bytes & 1 outcome
  let xhr_policy = test_policy(
    redirect_policy=AllowBrowserManaged,
    allow_xhr_upload_adapter=true,
    connect_src_origins=["'self'"],
  )
  let clock3 = FakeNetClock::new()
  let xhr_port = MockHttpPort::new(xhr_policy, clock3)
  xhr_port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("uploaded")],
      initial_delay_ms=5,
      chunk_delay_ms=10,
      total_bytes=Some(8),
      upload_steps=[16, 48, 64],
    ),
  )
  let up_prog : Array[TransferProgress] = []
  let outcomes : Array[Result[HttpResponse[String], HttpError]] = []
  ignore(
    xhr_port.send(
      HttpRequest::new(
        Post,
        "/api/upload",
        body=BytesBody(Bytes::make(64, b'\x41')),
        progress_mode=UploadRequired,
        adapter=PolicyGatedXhr,
      ),
      ResponseDecoder::text(),
      on_progress=fn(p) { up_prog.push(p) },
      fn(r) { outcomes.push(r) },
    ),
  )
  ignore(clock3.advance_by(100))
  assert_eq(up_prog, [
    { loaded_bytes: 16, total_bytes: Some(64), attempt_id: 1 },
    { loaded_bytes: 48, total_bytes: Some(64), attempt_id: 1 },
    { loaded_bytes: 64, total_bytes: Some(64), attempt_id: 1 },
  ])
  assert_eq(outcomes.length(), 1)
  match outcomes[0] {
    Ok(resp) => assert_eq(resp.body, "uploaded")
    Err(_) => fail("expected XHR upload Ok")
  }
}

// ============================================================================
// SWB2-012: WebSocket Session, Bounded FIFO Queues & Close Lifecycle
// ============================================================================

///|
test "SWB2-012: outbound QueueFull, FIFO drain on host recovery, and inbound overflow close" {
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol="selune.v1"))
  let events : Array[WsEvent] = []
  let limits : WsQueueLimits = {
    max_outbound_messages: 2,
    max_outbound_bytes: 10,
    max_inbound_messages: 2,
    max_inbound_bytes: 10,
    max_frame_bytes: 10,
    outbound_high_water_bytes: 5,
    outbound_low_water_bytes: 2,
  }
  let session = ws_port.connect(
    WsConfig::new("/ws/chat", subprotocols=["selune.v1"], limits~),
    fn(ev) { events.push(ev) },
  )
  // Cannot send before open
  assert_eq(session.send(Text("hi")), NotOpen)
  ignore(clock.advance_to(10))
  assert_eq(session.state(), Open)

  // Freeze host buffer above high-water so outbound sends queue locally!
  ws_port.set_buffered_amount(session.session_id(), 8)
  assert_eq(session.send(Text("abcd")), Accepted) // 4 bytes (count=1, bytes=4)
  assert_eq(session.send(Text("efgh")), Accepted) // 4 bytes (count=2, bytes=8)
  // At message count cap (2) -> QueueFull without mutating queues!
  assert_eq(session.send(Text("x")), QueueFull)
  assert_eq(session.outbound_queue_len(), 2)
  assert_eq(session.outbound_queued_bytes(), 8)
  assert_eq(ws_port.recorded_sent_frames(session.session_id()).length(), 0)

  // Oversized frame returns FrameTooLarge
  assert_eq(session.send(Text("01234567890")), FrameTooLarge)

  // Host drains below low-water -> flush sends accepted messages in exact FIFO order!
  ws_port.set_buffered_amount(session.session_id(), 0)
  assert_eq(session.flush_outbound(), 2)
  assert_eq(session.outbound_queue_len(), 0)
  assert_eq(session.outbound_queued_bytes(), 0)
  assert_eq(ws_port.recorded_sent_frames(session.session_id()), [
    (1, Text("abcd")),
    (1, Text("efgh")),
  ])

  // Test typed JSON codec
  let jcodec = WsCodec::json()
  assert_eq(
    session.send_typed(jcodec, Json::object(Map([("k", Json::number(1.0))]))),
    Accepted,
  )

  // Inbound queue overflow closes session with typed InboundQueueOverflow!
  session.set_inbound_paused(true)
  assert_eq(ws_port.inject_inbound(session.session_id(), 1, Text("1234")), true)
  assert_eq(ws_port.inject_inbound(session.session_id(), 1, Text("5678")), true)
  assert_eq(session.inbound_queue_len(), 2)
  assert_eq(session.inbound_queued_bytes(), 8)
  // 3rd message exceeds max_inbound_messages (2) -> immediate InboundQueueOverflow close!
  assert_eq(ws_port.inject_inbound(session.session_id(), 1, Text("9")), true)
  assert_eq(session.state(), Closed)
  match events[events.length() - 1] {
    Closed(reason=InboundQueueOverflow, ..) => ()
    _ => fail("expected Closed(InboundQueueOverflow)")
  }
}

///|
test "SWB2-012: close lifecycle emits one close outcome and ignores stale epoch callbacks" {
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  let events : Array[WsEvent] = []
  let session = ws_port.connect(
    WsConfig::new(
      "/ws/stale",
      reconnect=WsReconnectConfig::bounded(
        max_attempts=3,
        initial_delay_ms=50,
        max_delay_ms=200,
      ),
    ),
    fn(ev) { events.push(ev) },
  )
  ignore(clock.advance_to(5))
  assert_eq(session.current_epoch().value, 1)
  // Retryable disconnect on epoch 1 -> reconnects to epoch 2
  ignore(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      TransportError("reset"),
      true,
    ),
  )
  ignore(clock.advance_to(70))
  assert_eq(session.current_epoch().value, 2)
  assert_eq(session.state(), Open)

  // Stale message & stale disconnect from epoch 1 MUST NOT affect epoch 2!
  let before_len = events.length()
  ignore(ws_port.inject_inbound(session.session_id(), 1, Text("ghost")))
  ignore(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      TransportError("ghost-close"),
      false,
    ),
  )
  assert_eq(events.length(), before_len)
  assert_eq(session.state(), Open)

  // Explicit close emits ONE Closed(ExplicitClose); stale epoch-2 message after close ignored
  session.close()
  session.close()
  let mut close_count = 0
  for ev in events {
    match ev {
      Closed(reason=ExplicitClose, ..) => close_count += 1
      _ => ()
    }
  }
  assert_eq(close_count, 1)
  ignore(ws_port.inject_inbound(session.session_id(), 2, Text("after-close")))
  assert_eq(events.length(), before_len + 1)
}

// ============================================================================
// SWB2-013: WebSocket Heartbeat & Reconnect
// ============================================================================

///|
test "SWB2-013: missing heartbeat triggers bounded reconnect and discards old-session messages" {
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol=""))
  let events : Array[WsEvent] = []
  let limits : WsQueueLimits = {
    max_outbound_messages: 8,
    max_outbound_bytes: 1024,
    max_inbound_messages: 8,
    max_inbound_bytes: 1024,
    max_frame_bytes: 256,
    outbound_high_water_bytes: 10,
    outbound_low_water_bytes: 5,
  }
  let session = ws_port.connect(
    WsConfig::new(
      "/ws/hb",
      limits~,
      heartbeat=WsHeartbeatConfig::app_level(
        interval_ms=100,
        timeout_ms=40,
        ping_payload=Text("PING"),
        expected_pong=Text("PONG"),
      ),
      reconnect=WsReconnectConfig::bounded(
        max_attempts=3,
        initial_delay_ms=50,
        max_delay_ms=400,
      ),
    ),
    fn(ev) { events.push(ev) },
  )
  // Opens at t=10
  ignore(clock.advance_to(10))
  assert_eq(session.state(), Open)

  // Queue an accepted message on epoch 1 while host buffer is full
  ws_port.set_buffered_amount(session.session_id(), 100)
  assert_eq(session.send(Text("old-session-msg")), Accepted)
  assert_eq(session.outbound_queue_len(), 1)

  // At t=110: PING sent; no PONG arrives -> at t=150 heartbeat expires!
  // Old-session message is discarded (NOT replayed!) and reconnect is scheduled for t=200.
  ignore(clock.advance_to(150))
  assert_eq(session.state(), ReconnectWait)
  assert_eq(session.outbound_queue_len(), 0)

  // Unfreeze host buffer; reconnect opens epoch 2 at t=210
  ws_port.set_buffered_amount(session.session_id(), 0)
  ignore(clock.advance_to(210))
  assert_eq(session.state(), Open)
  assert_eq(session.current_epoch().value, 2)

  // Verify ZERO old-session messages were sent on epoch 2!
  let sent = ws_port.recorded_sent_frames(session.session_id())
  assert_eq(sent, [(1, Text("PING"))])

  // Verify live PONG keeps epoch 2 alive cleanly
  ignore(clock.advance_to(310)) // PING on epoch 2
  assert_eq(ws_port.inject_inbound(session.session_id(), 2, Text("PONG")), true)
  ignore(clock.advance_to(370)) // Past would-be timeout 350 -> still Open!
  assert_eq(session.state(), Open)
  assert_eq(session.current_epoch().value, 2)
}

///|
test "SWB2-013: explicit close cancels reconnect timer and suppresses queued heartbeat expiry" {
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  let events : Array[WsEvent] = []
  let session = ws_port.connect(
    WsConfig::new(
      "/ws/close-hb",
      heartbeat=WsHeartbeatConfig::app_level(interval_ms=50, timeout_ms=20),
      reconnect=WsReconnectConfig::bounded(
        max_attempts=5,
        initial_delay_ms=100,
        max_delay_ms=1000,
      ),
    ),
    fn(ev) { events.push(ev) },
  )
  ignore(clock.advance_to(5))
  // Trigger disconnect so reconnect timer is pending for t=105
  ignore(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      TransportError("drop"),
      true,
    ),
  )
  assert_eq(session.state(), ReconnectWait)
  assert_eq(clock.pending_count(), 1)

  // Caller closes port explicitly while reconnect timer is pending
  session.close()
  assert_eq(session.state(), Closed)
  assert_eq(clock.pending_count(), 0)

  // Queued expired heartbeat callback from old epoch fires -> complete no-op!
  ignore(ws_port.inject_heartbeat_expiry(session.session_id(), 1))
  ignore(clock.advance_to(5000))
  assert_eq(ws_port.connect_attempts(session.session_id()), 1)
  assert_eq(session.state(), Closed)
}

// ============================================================================
// SWB2-014: SSE Framing, Last-Event-ID Resume, Reset, 204 & Adapter Capabilities
// ============================================================================

///|
test "SWB2-014: split UTF-8, split CRLF, comments, multiline data, ID-only block, EOF discard & resume" {
  let clock = FakeNetClock::new()
  let sse_port = MockSsePort::new(test_policy(), clock)

  // Build chunks that split:
  // - Leading UTF-8 BOM (EF BB BF) across chunk 0 & chunk 1
  // - A 4-byte emoji 🚀 (F0 9F 9A 80) across chunks
  // - A \r\n line break across chunks
  // - Comments (:keepalive), multiline data:, named event:, ID-only block, and incomplete trailing block!
  let bom_part1 = Bytes::from_array([b'\xEF'])
  let bom_part2_and_comment = Bytes::from_array([b'\xBB', b'\xBF']) +
    test_utf8(":comment line\r")
  let crlf_and_event_part1 = test_utf8("\nevent: update\nid: ev-1\ndata: hi ") +
    Bytes::from_array([b'\xF0', b'\x9F'])
  let event_part2_and_multiline = Bytes::from_array([b'\x9A', b'\x80']) +
    test_utf8("\ndata: line2\r\n\r\nid: cursor-2\n\nid: partial-dropped\ndata: incomplete")

  sse_port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream; charset=utf-8",
      chunks=[
        bom_part1,
        bom_part2_and_comment,
        crlf_and_event_part1,
        event_part2_and_multiline,
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=true,
    ),
  )
  // Attempt 2 responds 204 so session terminates cleanly after verifying Last-Event-ID!
  sse_port.push_attempt_script(Respond204(delay_ms=5))

  let received : Array[SseEvent] = []
  let mut stopped_reason : SseError? = None
  let session = sse_port.open(
    SseRequest::new(
      "/sse/feed",
      retry_policy=SseRetryPolicy::bounded(
        max_attempts=3,
        initial_delay_ms=100,
        max_retry_ms=500,
      ),
    ),
    fn(ev) {
      match ev {
        SseMessage(event~, ..) => received.push(event)
        SseStoppedEvent(reason~, ..) => stopped_reason = Some(reason)
        _ => ()
      }
    },
  )
  ignore(clock.advance_to(300))

  // Received exact decoded multiline event with split 4-byte emoji 🚀; incomplete trailing event discarded!
  assert_eq(received.length(), 1)
  assert_eq(received[0].event_type, "update")
  assert_eq(received[0].data, "hi 🚀\nline2")
  assert_eq(received[0].id, Some("ev-1"))

  // Cursor advanced to ID-only block "cursor-2" (NOT "partial-dropped"!) and Fetch sent Last-Event-ID!
  assert_eq(session.committed_last_event_id(), Some("cursor-2"))
  let attempts = sse_port.recorded_attempts()
  assert_eq(attempts.length(), 2)
  assert_eq(attempts[0].last_event_id, None)
  assert_eq(attempts[1].last_event_id, Some("cursor-2"))
  assert_eq(
    attempts[1].headers.contains({ name: "last-event-id", value: "cursor-2" }),
    true,
  )
  assert_eq(stopped_reason, Some(NoContent204))
}

///|
test "SWB2-014: empty ID reset suppresses Last-Event-ID, NUL ID ignored, retry clamped, 204 stops" {
  let clock = FakeNetClock::new()
  let sse_port = MockSsePort::new(test_policy(), clock)

  // Attempt 1: sets id=e1, ignores NUL id, ignores non-digit retry, clamps retry=50000 -> 1000,
  // then resets cursor via empty `id:`!
  let payload1 = test_utf8(
    "id: e1\ndata: first\n\nid: bad\u{0000}id\nretry: abc\nretry: 50000\nid:\ndata: reset\n\n",
  )
  sse_port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[payload1],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=true,
    ),
  )
  // Attempt 2: 204 No Content -> terminal stop, zero further retries!
  sse_port.push_attempt_script(Respond204(delay_ms=5))
  sse_port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[test_utf8("data: unreachable\n\n")],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )

  let mut reconn_delay = -1
  let mut stop_err : SseError? = None
  let session = sse_port.open(
    SseRequest::new(
      "/sse/reset",
      retry_policy=SseRetryPolicy::bounded(
        max_attempts=5,
        initial_delay_ms=200,
        min_retry_ms=100,
        max_retry_ms=1000,
      ),
    ),
    fn(ev) {
      match ev {
        SseReconnecting(delay_ms~, ..) => reconn_delay = delay_ms
        SseStoppedEvent(reason~, ..) => stop_err = Some(reason)
        _ => ()
      }
    },
  )
  ignore(clock.advance_to(3000))
  // retry: 50000 was clamped to max_retry_ms = 1000
  assert_eq(reconn_delay, 1000)
  // Empty `id:` cleared cursor -> attempt 2 sent NO Last-Event-ID header!
  assert_eq(session.committed_last_event_id(), None)
  let attempts = sse_port.recorded_attempts()
  assert_eq(attempts.length(), 2)
  assert_eq(attempts[1].last_event_id, None)
  for h in attempts[1].headers {
    assert_eq(h.name == "last-event-id", false)
  }
  assert_eq(stop_err, Some(NoContent204))
  assert_eq(session.is_stopped(), true)
}

///|
test "SWB2-014: wrong MIME rejected and paused consumer queue limit retains last admitted cursor" {
  // 1. Invalid media type rejected before parsing
  let clock1 = FakeNetClock::new()
  let port1 = MockSsePort::new(test_policy(), clock1)
  port1.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="application/json",
      chunks=[test_utf8("data: should-not-parse\n\n")],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let mut bad_mime_err : SseError? = None
  let mut msg_count = 0
  ignore(
    port1.open(SseRequest::new("/sse/wrong-mime"), fn(ev) {
      match ev {
        SseMessage(..) => msg_count += 1
        SseStoppedEvent(reason~, ..) => bad_mime_err = Some(reason)
        _ => ()
      }
    }),
  )
  ignore(clock1.advance_to(50))
  assert_eq(bad_mime_err, Some(InvalidMediaType("application/json")))
  assert_eq(msg_count, 0)

  // 2. Paused consumer hits max_pending_events=2 -> cursor stays at "ev-2", reader pauses (no chunk 2 read!)
  let clock2 = FakeNetClock::new()
  let port2 = MockSsePort::new(test_policy(), clock2)
  port2.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8("id: ev-1\ndata: a\n\nid: ev-2\ndata: b\n\n"),
        test_utf8("id: ev-3\ndata: c\n\nid: ev-4\ndata: d\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=10,
      end_with_eof=false,
    ),
  )
  let limits : SseLimits = {
    max_line_bytes: 1024,
    max_event_bytes: 1024,
    max_pending_events: 2,
    max_pending_bytes: 1024,
  }
  let session = port2.open(SseRequest::new("/sse/bounded", limits~), fn(_) { () })
  session.set_consumer_paused(true)
  ignore(clock2.advance_to(100))
  // Only chunk 1 was read; events 1 & 2 admitted; reader paused at capacity; cursor stays strictly at "ev-2"!
  assert_eq(port2.chunks_delivered(), 1)
  assert_eq(session.pending_event_count(), 2)
  assert_eq(session.committed_last_event_id(), Some("ev-2"))

  // Drain admitted events -> pending drops to 0 (0 bytes), reader resumes for chunk 2!
  let drained = session.drain_pending()
  assert_eq(drained.length(), 2)
  assert_eq(drained[0].data, "a")
  assert_eq(drained[1].data, "b")
  assert_eq(session.pending_event_bytes(), 0)
  assert_eq(session.committed_last_event_id(), Some("ev-2"))

  // Unpause consumer -> chunk 2 arrives and delivers ev-3 & ev-4!
  session.set_consumer_paused(false)
  ignore(clock2.advance_to(200))
  assert_eq(session.committed_last_event_id(), Some("ev-4"))
  assert_eq(session.pending_event_bytes(), 0)
  session.cancel()
  assert_eq(session.is_stopped(), true)
}

///|
test "SWB2-014: SSE adapter capability gating selects Fetch SSE or returns Unsupported before opening" {
  let strict_policy = test_policy(redirect_policy=Deny)
  let clock = FakeNetClock::new()
  let sse_port = MockSsePort::new(strict_policy, clock)

  // Case A: NativeEventSource requested with custom header & fallback enabled -> selects FetchStream!
  sse_port.push_attempt_script(Respond204(delay_ms=5))
  let mut opened_adapter : SseAdapterKind? = None
  let s1 = sse_port.open(
    SseRequest::new(
      "/sse/auto-fetch",
      headers=[{ name: "X-Trace", value: "1" }],
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=true,
    ),
    fn(_) { () },
  )
  opened_adapter = s1.selected_adapter()
  assert_eq(opened_adapter, Some(FetchStream))
  ignore(clock.advance_by(20))

  // Case B: NativeEventSource requested with RedirectPolicy::Deny & fallback disabled -> UnsupportedCapability BEFORE opening!
  let before_attempts = sse_port.recorded_attempts().length()
  let mut err_seen : SseError? = None
  let s2 = sse_port.open(
    SseRequest::new(
      "/sse/no-fallback",
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=false,
    ),
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => err_seen = Some(reason)
        _ => ()
      }
    },
  )
  assert_eq(s2.selected_adapter(), None)
  match err_seen {
    Some(UnsupportedCapability(_)) => ()
    _ => fail("expected UnsupportedCapability when EventSource cannot enforce Deny")
  }
  // Zero sessions opened!
  assert_eq(sse_port.recorded_attempts().length(), before_attempts)
}

// ============================================================================
// SWB2-015: Deterministic Cross-Target Transcripts & Same-Tick Race Determinism
// ============================================================================

///|
fn run_canonical_cross_target_scenario() -> (String, Int) {
  let clock = FakeNetClock::new(start_ms=0)
  let trace = NetTraceRecorder::new()
  let policy = test_policy()
  let http = MockHttpPort::new(policy, clock, jitter_seed=12345, trace~)
  let ws = MockWebSocketPort::new(policy, clock, jitter_seed=12345, trace~)
  let sse = MockSsePort::new(policy, clock, jitter_seed=12345, trace~)

  // Queue HTTP scripts in exact dispatch order:
  // Dispatch 1 (t=0, req=1 att=1): transport fail -> retry
  // Dispatch 2 (t=0, req=2 att=1): hang -> deadline timeout at t=30
  // Dispatch 3 (t=0, req=3 att=1): hang -> explicit cancel at t=20
  // Dispatch 4 (t=67, req=1 att=2): 200 OK normal delivery
  http.push_script(FailTransport(delay_ms=10, message="e1"))
  http.push_script(HangForever)
  http.push_script(HangForever)
  http.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("ok")],
      initial_delay_ms=10,
      chunk_delay_ms=0,
      total_bytes=Some(2),
      upload_steps=[],
    ),
  )
  // 1. HTTP: transport fail -> retry -> 200 OK
  ignore(
    http.send(
      HttpRequest::new(
        Get,
        "/api/ping?token=redacted-secret",
        deadline_ms=500,
        retry_policy=RetryPolicy::bounded(
          max_attempts=3,
          initial_delay_ms=50,
          max_delay_ms=200,
          jitter_percent=20,
        ),
      ),
      ResponseDecoder::text(),
      fn(_) { () },
    ),
  )
  // 2. HTTP: timeout at t=30
  ignore(
    http.send(
      HttpRequest::new(Get, "/api/hang", deadline_ms=30),
      ResponseDecoder::text(),
      fn(_) { () },
    ),
  )
  // 3. HTTP: cancellation at t=20
  let cancel_h = http.send(
    HttpRequest::new(Get, "/api/cancel-me", deadline_ms=500),
    ResponseDecoder::text(),
    fn(_) { () },
  )
  ignore(clock.schedule_at(20, fn() { cancel_h.abort() }))

  // 4. WebSocket: open, send, inbound recv, inbound overflow close
  ws.push_attempt_script(OpenWith(delay_ms=5, subprotocol="v1"))
  let ws_sess = ws.connect(
    WsConfig::new(
      "/ws/live",
      subprotocols=["v1"],
      limits={
        max_outbound_messages: 4,
        max_outbound_bytes: 64,
        max_inbound_messages: 1,
        max_inbound_bytes: 8,
        max_frame_bytes: 16,
        outbound_high_water_bytes: 64,
        outbound_low_water_bytes: 16,
      },
    ),
    fn(_) { () },
  )
  ignore(clock.advance_to(10))
  ignore(ws_sess.send(Text("hi")))
  ws_sess.set_inbound_paused(true)
  ignore(ws.inject_inbound(ws_sess.session_id(), 1, Text("1234")))
  ignore(ws.inject_inbound(ws_sess.session_id(), 1, Text("overflow")))

  // 5. SSE: event -> EOF -> reconnect -> 204
  sse.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[test_utf8("id: s1\ndata: hello\n\n")],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=true,
    ),
  )
  sse.push_attempt_script(Respond204(delay_ms=5))
  ignore(
    sse.open(
      SseRequest::new(
        "/sse/events",
        retry_policy=SseRetryPolicy::bounded(
          max_attempts=3,
          initial_delay_ms=40,
          max_retry_ms=200,
          jitter_percent=10,
        ),
      ),
      fn(_) { () },
    ),
  )
  ignore(clock.advance_to(400))
  let total_browser_calls = http.browser_transport_calls() +
    ws.browser_transport_calls() +
    sse.browser_transport_calls()
  (trace.to_canonical_transcript(), total_browser_calls)
}

///|
test "SWB2-015: cross-target canonical transcripts are bit-identical with zero browser transport calls" {
  let (t1, calls1) = run_canonical_cross_target_scenario()
  let (t2, calls2) = run_canonical_cross_target_scenario()
  assert_eq(calls1, 0)
  assert_eq(calls2, 0)
  assert_eq(t1, t2)
  // Query secret must be redacted from trace transcript!
  assert_eq(t1.contains("redacted-secret"), false)
  // Pin exact canonical transcript so native, js, and wasm-gc MUST all produce the exact same bytes!
  let expected =
    #|@0:http.dispatch:req=1:att=1:GET:https://app.example.com/api/ping:fetch
    #|@0:http.dispatch:req=2:att=1:GET:https://app.example.com/api/hang:fetch
    #|@0:http.dispatch:req=3:att=1:GET:https://app.example.com/api/cancel-me:fetch
    #|@0:ws.connect:sid=1:ep=1:wss://app.example.com/ws/live
    #|@5:ws.open:sid=1:ep=1:v1
    #|@10:http.retry_sched:req=1:next=2:delay=57
    #|@10:ws.sent:sid=1:ep=1:bytes=2
    #|@10:ws.recv:sid=1:ep=1:bytes=4
    #|@10:ws.close:sid=1:ep=1:InboundQueueOverflow
    #|@10:sse.connect:sid=1:ep=1:https://app.example.com/sse/events:id=none:fetch-sse
    #|@15:sse.open:sid=1:ep=1:text/event-stream
    #|@20:http.dispose:req=3:att=1:caller_abort
    #|@20:http.terminal:req=3:att=1:Cancelled
    #|@20:sse.event:sid=1:ep=1:message:id=s1:bytes=5
    #|@25:sse.reconn:sid=1:next=2:delay=38:id=s1
    #|@30:http.dispose:req=2:att=1:deadline_timeout
    #|@30:http.terminal:req=2:att=1:Timeout
    #|@63:sse.connect:sid=1:ep=2:https://app.example.com/sse/events:id=s1:fetch-sse
    #|@67:http.dispatch:req=1:att=2:GET:https://app.example.com/api/ping:fetch
    #|@68:sse.stop:sid=1:ep=2:NoContent204
    #|@77:http.terminal:req=1:att=2:Ok(200)
  assert_eq(t1, expected)
}

///|
test "edge cases: HTTP max_response_bytes, WS subprotocol/credentials, SSE limits & UTF-8 replacement" {
  // 1. HTTP response body size cap -> ProtocolError
  let clock = FakeNetClock::new()
  let http = MockHttpPort::new(test_policy(), clock)
  http.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[Bytes::make(32, b'\x41')],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=Some(32),
      upload_steps=[],
    ),
  )
  let mut size_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    http.send(
      HttpRequest::new(Get, "/api/big", max_response_bytes=16),
      ResponseDecoder::bytes(),
      fn(r) { size_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match size_res {
    Some(Err(ProtocolError(_))) => ()
    _ => fail("expected ProtocolError when response exceeds max_response_bytes")
  }

  // 2. WebSocket credential & subprotocol checks
  let ws_policy = test_policy(
    allowed_origins=["wss://peer.example.com"],
    credentialed_origins=["wss://peer.example.com"],
  )
  let ws = MockWebSocketPort::new(ws_policy, clock)
  let ws_ev1 : Array[WsEvent] = []
  ignore(
    ws.connect(
      WsConfig::new("/ws/omit", credentials=Omit),
      fn(e) { ws_ev1.push(e) },
    ),
  )
  match ws_ev1 {
    [Closed(reason=PolicyDenied(_), ..)] => ()
    _ => fail("expected PolicyDenied for WebSocket CredentialsMode::Omit")
  }
  let ws_ev2 : Array[WsEvent] = []
  ws.push_attempt_script(OpenWith(delay_ms=5, subprotocol="wrong.v2"))
  ignore(
    ws.connect(
      WsConfig::new(
        "wss://peer.example.com/ws",
        subprotocols=["expected.v1"],
        credentials=Include(approved_origin="wss://peer.example.com"),
      ),
      fn(e) { ws_ev2.push(e) },
    ),
  )
  ignore(clock.advance_by(10))
  match ws_ev2 {
    [Closed(reason=SubprotocolMismatch(..), ..)] => ()
    _ => fail("expected SubprotocolMismatch on unapproved negotiated subprotocol")
  }

  // 3. SSE line-byte limit and invalid UTF-8 replacement
  let parser = SseStreamParser::new(
    limits={
      max_line_bytes: 16,
      max_event_bytes: 64,
      max_pending_events: 8,
      max_pending_bytes: 128,
    },
  )
  // Valid split 3-byte UTF-8 (€ = E2 82 AC) + invalid byte 0xFF -> U+FFFD
  let ok1 = parser.feed_chunk(
    test_utf8("data: ") + Bytes::from_array([b'\xE2']),
  )
  let ok2 = parser.feed_chunk(
    Bytes::from_array([b'\x82', b'\xAC', b'\xFF']) + test_utf8("\r\r"),
  )
  match (ok1, ok2) {
    (Ok([]), Ok([EventBlock(event~, ..)])) =>
      assert_eq(event.data, "€\u{FFFD}")
    _ => fail("expected split 3-byte UTF-8 + U+FFFD + standalone CR event")
  }
  // Line exceeding max_line_bytes (16) -> Err
  match parser.feed_chunk(test_utf8("data: 01234567890123456789\n\n")) {
    Err(_) => ()
    Ok(_) => fail("expected Err for SSE line exceeding max_line_bytes")
  }
}

///|
fn run_same_tick_race(cancel_first : Bool) -> (Result[HttpResponse[String], HttpError]?, String, Int, Int) {
  let clock = FakeNetClock::new(start_ms=0)
  let trace = NetTraceRecorder::new()
  let port = MockHttpPort::new(test_policy(), clock, trace~)
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("race-ok")],
      initial_delay_ms=50,
      chunk_delay_ms=0,
      total_bytes=Some(7),
      upload_steps=[],
    ),
  )
  let abort_ref : Ref[@web.AbortHandle?] = { val: None }
  let mut result : Result[HttpResponse[String], HttpError]? = None
  if cancel_first {
    // Schedule cancellation at tick 50 BEFORE scheduling completion at tick 50.
    ignore(
      clock.schedule_at(50, fn() {
        match abort_ref.val {
          Some(h) => h.abort()
          None => ()
        }
      }),
    )
    let h = port.send(
      HttpRequest::new(Get, "/api/race", deadline_ms=500),
      ResponseDecoder::text(),
      fn(r) { result = Some(r) },
    )
    abort_ref.val = Some(h)
  } else {
    // Schedule completion at tick 50 BEFORE scheduling cancellation at tick 50.
    let h = port.send(
      HttpRequest::new(Get, "/api/race", deadline_ms=500),
      ResponseDecoder::text(),
      fn(r) { result = Some(r) },
    )
    abort_ref.val = Some(h)
    ignore(
      clock.schedule_at(50, fn() {
        match abort_ref.val {
          Some(handle) => handle.abort()
          None => ()
        }
      }),
    )
  }
  ignore(clock.advance_to(100))
  (
    result,
    trace.to_canonical_transcript(),
    clock.pending_count(),
    port.active_reader_count(),
  )
}

///|
test "SWB2-015: reproducible same-tick completion vs cancellation race selects first transition" {
  // Order 1: cancel scheduled before completion at tick 50 -> Cancelled wins deterministically.
  let (r1a, tr1a, pend1a, act1a) = run_same_tick_race(true)
  let (r1b, tr1b, pend1b, act1b) = run_same_tick_race(true)
  assert_eq(r1a, Some(Err(Cancelled)))
  assert_eq(r1a, r1b)
  assert_eq(tr1a, tr1b)
  assert_eq(pend1a, 0)
  assert_eq(pend1b, 0)
  assert_eq(act1a, 0)
  assert_eq(act1b, 0)

  // Order 2: completion scheduled before cancel at tick 50 -> Ok(200) wins deterministically.
  let (r2a, tr2a, pend2a, act2a) = run_same_tick_race(false)
  let (r2b, tr2b, pend2b, act2b) = run_same_tick_race(false)
  match r2a {
    Some(Ok(resp)) => assert_eq(resp.body, "race-ok")
    _ => fail("expected Ok when completion precedes cancel at same tick")
  }
  assert_eq(r2a, r2b)
  assert_eq(tr2a, tr2b)
  assert_eq(pend2a, 0)
  assert_eq(pend2b, 0)
  assert_eq(act2a, 0)
  assert_eq(act2b, 0)
}

// ============================================================================
// V6-B Audit-Hardening Regression Tests (Astra H1/H2/H11/M2/M3, Fable H1/M1/M4/M5/L5/L6/L7/L11)
// ============================================================================

///|
test "V6-B Astra H1 + Fable M5 (SWB2-010): PolicyGatedXhr rejects CredentialsMode::Omit before I/O" {
  let xhr_policy = test_policy(
    redirect_policy=AllowBrowserManaged,
    allow_xhr_upload_adapter=true,
    connect_src_origins=["'self'"],
  )
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(xhr_policy, clock)

  // 1. UploadRequired + PolicyGatedXhr + Omit -> UnsupportedCapability before any I/O
  let mut up_omit_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Post,
        "/api/upload",
        body=BytesBody(Bytes::make(32, b'\x42')),
        credentials=Omit,
        progress_mode=UploadRequired,
        adapter=PolicyGatedXhr,
      ),
      ResponseDecoder::text(),
      fn(r) { up_omit_res = Some(r) },
    ),
  )
  match up_omit_res {
    Some(Err(UnsupportedCapability(_))) => ()
    _ => fail("expected UnsupportedCapability for PolicyGatedXhr + UploadRequired + Omit")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 2. NoProgress + PolicyGatedXhr + Omit -> also UnsupportedCapability before any I/O
  let mut plain_omit_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "/api/data",
        credentials=Omit,
        progress_mode=NoProgress,
        adapter=PolicyGatedXhr,
      ),
      ResponseDecoder::text(),
      fn(r) { plain_omit_res = Some(r) },
    ),
  )
  match plain_omit_res {
    Some(Err(UnsupportedCapability(_))) => ()
    _ => fail("expected UnsupportedCapability for PolicyGatedXhr + NoProgress + Omit")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 3. StrictFetch + Omit still succeeds
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("fetch-omit-ok")],
      initial_delay_ms=1,
      chunk_delay_ms=0,
      total_bytes=Some(13),
      upload_steps=[],
    ),
  )
  let mut fetch_omit_res : Result[HttpResponse[String], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/data", credentials=Omit, adapter=StrictFetch),
      ResponseDecoder::text(),
      fn(r) { fetch_omit_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match fetch_omit_res {
    Some(Ok(resp)) => assert_eq(resp.body, "fetch-omit-ok")
    _ => fail("expected StrictFetch + Omit to succeed")
  }
  assert_eq(port.dispatched_requests().length(), 1)
}

///|
test "V6-B Astra H2 (SWB2-009): validate normalized wire Idempotency-Key before enabling POST retries" {
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(test_policy(), clock)
  let retry = RetryPolicy::bounded(max_attempts=3, initial_delay_ms=20, max_delay_ms=100)

  // 1. Existing empty Idempotency-Key header conflicts with contract -> non-replayable & rejected before I/O
  let empty_hdr_req = HttpRequest::new(
    Post,
    "/api/charge",
    headers=[{ name: "Idempotency-Key", value: "" }],
    body=Text("{\"amt\":10}"),
    idempotency=Some(IdempotencyContract::new("idem-real-1")),
    retry_policy=retry,
  )
  assert_eq(is_request_replayable(empty_hdr_req), false)
  let mut res1 : Result[HttpResponse[String], HttpError]? = None
  ignore(port.send(empty_hdr_req, ResponseDecoder::text(), fn(r) { res1 = Some(r) }))
  match res1 {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied for empty existing Idempotency-Key header")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 2. Existing whitespace-only lowercase header -> rejected before I/O
  let ws_hdr_req = HttpRequest::new(
    Post,
    "/api/charge",
    headers=[{ name: "idempotency-key", value: " \t " }],
    body=Text("{\"amt\":10}"),
    idempotency=Some(IdempotencyContract::new("idem-real-2")),
    retry_policy=retry,
  )
  assert_eq(is_request_replayable(ws_hdr_req), false)
  let mut res2 : Result[HttpResponse[String], HttpError]? = None
  ignore(port.send(ws_hdr_req, ResponseDecoder::text(), fn(r) { res2 = Some(r) }))
  match res2 {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied for whitespace-only idempotency-key header")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 3. Existing conflicting uppercase header -> rejected before I/O
  let conflict_req = HttpRequest::new(
    Post,
    "/api/charge",
    headers=[{ name: "IDEMPOTENCY-KEY", value: "wrong-key" }],
    body=Text("{\"amt\":10}"),
    idempotency=Some(IdempotencyContract::new("idem-real-3")),
    retry_policy=retry,
  )
  assert_eq(is_request_replayable(conflict_req), false)
  let mut res3 : Result[HttpResponse[String], HttpError]? = None
  ignore(port.send(conflict_req, ResponseDecoder::text(), fn(r) { res3 = Some(r) }))
  match res3 {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied for conflicting IDEMPOTENCY-KEY header")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 4. Whitespace-only contract key -> rejected before I/O
  let blank_contract_req = HttpRequest::new(
    Post,
    "/api/charge",
    body=Text("{\"amt\":10}"),
    idempotency=Some(IdempotencyContract::new("   ")),
    retry_policy=retry,
  )
  assert_eq(is_request_replayable(blank_contract_req), false)
  let mut res4 : Result[HttpResponse[String], HttpError]? = None
  ignore(port.send(blank_contract_req, ResponseDecoder::text(), fn(r) { res4 = Some(r) }))
  match res4 {
    Some(Err(PolicyDenied(_))) => ()
    _ => fail("expected PolicyDenied for whitespace-only IdempotencyContract key")
  }
  assert_eq(port.dispatched_requests().length(), 0)

  // 5. Matching case-insensitive header (with OWS) normalizes cleanly and allows bounded retry
  port.push_script(FailTransport(delay_ms=5, message="transient"))
  port.push_script(
    Respond(
      status=200,
      headers=[],
      chunks=[test_utf8("charged")],
      initial_delay_ms=5,
      chunk_delay_ms=0,
      total_bytes=Some(7),
      upload_steps=[],
    ),
  )
  let matching_req = HttpRequest::new(
    Post,
    "/api/charge",
    headers=[{ name: "idempotency-key", value: " idem-real-4 " }],
    body=Text("{\"amt\":10}"),
    idempotency=Some(IdempotencyContract::new("idem-real-4")),
    retry_policy=retry,
  )
  assert_eq(is_request_replayable(matching_req), true)
  let mut res5 : Result[HttpResponse[String], HttpError]? = None
  ignore(port.send(matching_req, ResponseDecoder::text(), fn(r) { res5 = Some(r) }))
  ignore(clock.advance_by(200))
  match res5 {
    Some(Ok(resp)) => {
      assert_eq(resp.body, "charged")
      assert_eq(resp.attempt_id.value, 2)
    }
    _ => fail("expected matching Idempotency-Key POST to retry and succeed")
  }
  let dispatched = port.dispatched_requests()
  assert_eq(dispatched.length(), 2)
  assert_eq(
    dispatched[1].headers.contains({ name: "idempotency-key", value: "idem-real-4" }),
    true,
  )
}

///|
test "V6-B Fable H1 (SWB2-013): expiring heartbeat socket close(1000) and late 1006 never cancel reconnect" {
  // Part A: Asynchronous peer NormalClose(1000) and late 1006 during ReconnectWait
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=10, subprotocol=""))
  let events : Array[WsEvent] = []
  let session = ws_port.connect(
    WsConfig::new(
      "/ws/hb-race",
      heartbeat=WsHeartbeatConfig::app_level(interval_ms=100, timeout_ms=40),
      reconnect=WsReconnectConfig::bounded(
        max_attempts=1,
        initial_delay_ms=50,
        max_delay_ms=200,
      ),
    ),
    fn(ev) { events.push(ev) },
  )
  // Epoch 1 opens at t=10; heartbeat expires at t=150 -> ReconnectWait (reconnect at t=200)
  ignore(clock.advance_to(150))
  assert_eq(session.state(), ReconnectWait)
  assert_eq(session.current_epoch().value, 1)

  // Peer completes close handshake on epoch 1 with NormalClose(1000) BEFORE t=200!
  assert_eq(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      NormalClose(code=1000, reason=""),
      false,
    ),
    true,
  )
  // Also inject a late 1006 transport close on epoch 1 during ReconnectWait:
  // with max_attempts=1, spending a second attempt would exhaust reconnect!
  assert_eq(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      TransportError("late 1006"),
      true,
    ),
    true,
  )
  assert_eq(session.state(), ReconnectWait)

  // Advance to t=210 -> Epoch 2 opens cleanly!
  ignore(clock.advance_to(210))
  assert_eq(session.state(), Open)
  assert_eq(session.current_epoch().value, 2)
  for ev in events {
    match ev {
      Closed(..) => fail("unexpected terminal Closed during heartbeat reconnect")
      _ => ()
    }
  }

  // Part B: Synchronous on_close(1000) fired INSIDE tr.close() during heartbeat expiry
  let clock2 = FakeNetClock::new()
  let mut opened_epochs = 0
  let sync_events : Array[WsEvent] = []
  let sync_sess = run_ws_session(
    99,
    WsConfig::new(
      "/ws/sync-close",
      heartbeat=WsHeartbeatConfig::app_level(interval_ms=50, timeout_ms=20),
      reconnect=WsReconnectConfig::bounded(
        max_attempts=2,
        initial_delay_ms=30,
        max_delay_ms=100,
      ),
    ),
    test_policy(),
    clock2,
    SeededJitter::new(7),
    None,
    fn(_epoch, _url, _subs, cbs) {
      ignore(clock2.set_timeout(5, fn() { (cbs.on_open)("") }))
      {
        send: fn(_) { true },
        buffered_amount: fn() { 0 },
        close: fn(_code, _reason) {
          // Simulate synchronous close callback fired while tearing down expired socket
          (cbs.on_close)(NormalClose(code=1000, reason="sync-close"), false)
        },
      }
    },
    fn(ev) {
      sync_events.push(ev)
      match ev {
        Opened(..) => opened_epochs += 1
        _ => ()
      }
    },
  )
  // Opens ep 1 at t=5; PING at t=55; expires at t=75 -> schedules reconnect at t=105 -> ep 2 opens at t=110
  ignore(clock2.advance_to(115))
  assert_eq(sync_sess.state(), Open)
  assert_eq(sync_sess.current_epoch().value, 2)
  assert_eq(opened_epochs, 2)
  sync_sess.close()
}

///|
test "V6-B Astra M2 (SWB2-012/013): disconnect clears buffered inbound frames and byte charges" {
  let clock = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock)
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  let received : Array[(Int, WsMessage)] = []
  let session = ws_port.connect(
    WsConfig::new(
      "/ws/inbound-clear",
      reconnect=WsReconnectConfig::bounded(
        max_attempts=3,
        initial_delay_ms=20,
        max_delay_ms=100,
      ),
    ),
    fn(ev) {
      match ev {
        Message(epoch~, message~) => received.push((epoch.value, message))
        _ => ()
      }
    },
  )
  ignore(clock.advance_to(5))
  assert_eq(session.state(), Open)
  assert_eq(session.current_epoch().value, 1)

  // Pause inbound delivery and buffer frames on epoch 1
  session.set_inbound_paused(true)
  assert_eq(ws_port.inject_inbound(session.session_id(), 1, Text("old-1")), true)
  assert_eq(ws_port.inject_inbound(session.session_id(), 1, Text("old-2")), true)
  assert_eq(session.inbound_queue_len(), 2)
  assert_eq(session.inbound_queued_bytes(), 10)

  // Retryable disconnect on epoch 1 MUST clear inbound queue and reset byte charge
  assert_eq(
    ws_port.inject_disconnect(
      session.session_id(),
      1,
      TransportError("network-drop"),
      true,
    ),
    true,
  )
  assert_eq(session.inbound_queue_len(), 0)
  assert_eq(session.inbound_queued_bytes(), 0)

  // Reconnect opens epoch 2; unpausing MUST NOT deliver epoch 1 frames under epoch 2!
  ignore(clock.advance_to(50))
  assert_eq(session.state(), Open)
  assert_eq(session.current_epoch().value, 2)
  session.set_inbound_paused(false)
  assert_eq(session.drain_inbound().length(), 0)
  assert_eq(received.length(), 0)

  // Fresh frame on epoch 2 delivers normally with epoch 2
  assert_eq(ws_port.inject_inbound(session.session_id(), 2, Text("fresh-2")), true)
  assert_eq(received, [(2, Text("fresh-2"))])
}

///|
test "V6-B Astra H11 (SWB2-014): bounded blocked_blocks and overflow-close on non-pausable EventSource" {
  // Part A: Non-pausable EventSourceNative overflows count cap -> immediate typed LimitExceeded stop
  let es_policy = test_policy(redirect_policy=AllowBrowserManaged)
  let clock1 = FakeNetClock::new()
  let mut es_aborted = false
  let mut es_adapter : SseAdapterKind? = None
  let mut es_cbs_opt : SseEpochCallbacks? = None
  let mut es_stop_reason : SseError? = None
  let es_limits : SseLimits = {
    max_line_bytes: 1024,
    max_event_bytes: 1024,
    max_pending_events: 2,
    max_pending_bytes: 1024,
  }
  let es_sess = run_sse_session(
    1,
    SseRequest::new(
      "/sse/native-overflow",
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=false,
      require_app_retry_control=false,
      limits=es_limits,
    ),
    es_policy,
    clock1,
    SeededJitter::new(11),
    None,
    fn(_epoch, adapter, _url, _hdrs, _creds, _redir, _id, cbs) {
      es_adapter = Some(adapter)
      es_cbs_opt = Some(cbs)
      (cbs.on_open)(200, "text/event-stream")
      {
        set_paused: fn(_) { () },
        abort: @web.AbortHandle::new(fn() { es_aborted = true }),
      }
    },
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => es_stop_reason = Some(reason)
        _ => ()
      }
    },
  )
  assert_eq(es_adapter, Some(EventSourceNative))
  es_sess.set_consumer_paused(true)
  match es_cbs_opt {
    Some(cbs) => {
      (cbs.on_native_event)("message", "a", Some("e1"))
      (cbs.on_native_event)("message", "b", Some("e2"))
      assert_eq(es_sess.pending_event_count(), 2)
      assert_eq(es_sess.committed_last_event_id(), Some("e2"))
      assert_eq(es_sess.is_stopped(), false)
      // 3rd event overflows non-pausable adapter -> immediate typed overflow close!
      (cbs.on_native_event)("message", "c", Some("e3"))
    }
    None => fail("expected EventSource callbacks")
  }
  assert_eq(es_sess.is_stopped(), true)
  assert_eq(es_aborted, true)
  assert_eq(es_sess.pending_event_count(), 2)
  assert_eq(es_sess.committed_last_event_id(), Some("e2"))
  match es_stop_reason {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected LimitExceeded on non-pausable EventSource queue overflow")
  }

  // Part B: Non-pausable EventSourceNative overflows byte cap -> immediate LimitExceeded stop
  let clock2 = FakeNetClock::new()
  let mut es2_aborted = false
  let mut es2_cbs_opt : SseEpochCallbacks? = None
  let mut es2_stop : SseError? = None
  let es2_sess = run_sse_session(
    2,
    SseRequest::new(
      "/sse/native-bytes",
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=false,
      require_app_retry_control=false,
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 10,
        max_pending_bytes: 20,
      },
    ),
    es_policy,
    clock2,
    SeededJitter::new(13),
    None,
    fn(_epoch, _adapter, _url, _hdrs, _creds, _redir, _id, cbs) {
      es2_cbs_opt = Some(cbs)
      (cbs.on_open)(200, "text/event-stream")
      {
        set_paused: fn(_) { () },
        abort: @web.AbortHandle::new(fn() { es2_aborted = true }),
      }
    },
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => es2_stop = Some(reason)
        _ => ()
      }
    },
  )
  es2_sess.set_consumer_paused(true)
  match es2_cbs_opt {
    Some(cbs) => {
      (cbs.on_native_event)("message", "12345", Some("k1")) // 7+5+2=14 <= 20
      assert_eq(es2_sess.is_stopped(), false)
      (cbs.on_native_event)("message", "67890", Some("k2")) // +14 > 20 -> overflow!
    }
    None => fail("expected EventSource callbacks for byte cap test")
  }
  assert_eq(es2_sess.is_stopped(), true)
  assert_eq(es2_aborted, true)
  match es2_stop {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected LimitExceeded on non-pausable EventSource byte overflow")
  }

  // Part C: Pausable FetchStream also bounds blocked_blocks against configured caps
  let clock3 = FakeNetClock::new()
  let port3 = MockSsePort::new(test_policy(), clock3)
  port3.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8(
          "id: 1\ndata: a\n\nid: 2\ndata: b\n\nid: 3\ndata: c\n\nid: 4\ndata: d\n\nid: 5\ndata: e\n\n",
        ),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let mut fetch_stop : SseError? = None
  let fetch_sess = port3.open(
    SseRequest::new(
      "/sse/fetch-blocked-cap",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 2,
        max_pending_bytes: 1024,
      },
    ),
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => fetch_stop = Some(reason)
        _ => ()
      }
    },
  )
  fetch_sess.set_consumer_paused(true)
  ignore(clock3.advance_to(50))
  assert_eq(fetch_sess.is_stopped(), true)
  match fetch_stop {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected LimitExceeded when FetchStream blocked_blocks exceeds cap")
  }
}

///|
test "V6-B Astra M3 + V7 H11 (SWB2-014): unified pending+blocked cap, inherited-ID byte accounting, and ID-only head advance" {
  // Unified cap: max_pending_events=4, max_pending_bytes=60.
  // - ev-1: type="message"(7) + data="a"(1) + id="01234567890123456789"(20) = 28 bytes -> pending(1, 28B)
  // - ev-2: no id: line -> inherits 20B id; effective=7+10+20=37B -> 28+37=65 > 60 so CANNOT admit;
  //         raw block=7+10=17B -> unified total=1+1=2<=4, 28+17=45<=60 -> enters blocked_blocks!
  // - IdOnlyBlock("cur3", retry=333): raw=4B -> unified total=1+2=3<=4, 28+17+4=49<=60 -> blocked behind ev-2!
  // Total retained across pending+blocked is 3 <= 4 and 49 <= 60 (NEVER double-budgeted!).
  let clock = FakeNetClock::new()
  let port = MockSsePort::new(test_policy(), clock)
  port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8(
          "id: 01234567890123456789\ndata: a\n\ndata: 1234567890\n\nid: cur3\nretry: 333\n\n",
        ),
        test_utf8("id: ev-4\ndata: four\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=10,
      end_with_eof=false,
    ),
  )
  let session = port.open(
    SseRequest::new(
      "/sse/id-only-head",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 4,
        max_pending_bytes: 60,
      },
    ),
    fn(_) { () },
  )
  session.set_consumer_paused(true)
  ignore(clock.advance_to(50))
  assert_eq(port.chunks_delivered(), 1)
  assert_eq(session.is_stopped(), false)
  assert_eq(session.pending_event_count(), 1)
  assert_eq(session.pending_event_bytes(), 28)
  assert_eq(session.committed_last_event_id(), Some("01234567890123456789"))

  // Drain pending -> ev-2 admits with exact inherited-ID byte charge (37B),
  // then IdOnlyBlock("cur3") reaches head of blocked_blocks and advances cursor without deadlock!
  let batch1 = session.drain_pending()
  assert_eq(batch1.length(), 1)
  assert_eq(batch1[0].data, "a")
  assert_eq(session.pending_event_count(), 1)
  // Exact byte accounting INCLUDING inherited 20-byte Last-Event-ID: 7 + 10 + 20 = 37
  assert_eq(session.pending_event_bytes(), 37)
  assert_eq(session.committed_last_event_id(), Some("cur3"))

  // Reader resumed cleanly (not deadlocked on IdOnlyBlock) -> chunk 2 arrives (7+4+4=15B, 37+15=52 <= 60)!
  ignore(clock.advance_to(150))
  assert_eq(port.chunks_delivered(), 2)
  assert_eq(session.committed_last_event_id(), Some("ev-4"))
  assert_eq(session.pending_event_bytes(), 52)
  let batch2 = session.drain_pending()
  assert_eq(batch2.length(), 2)
  assert_eq(batch2[0].data, "1234567890")
  assert_eq(batch2[0].id, Some("01234567890123456789"))
  assert_eq(batch2[1].data, "four")
  assert_eq(batch2[1].id, Some("ev-4"))
  // ZERO byte drift after full drain!
  assert_eq(session.pending_event_count(), 0)
  assert_eq(session.pending_event_bytes(), 0)
  session.cancel()
}

///|
test "V6-B Fable M1 (SWB2-014): non-Latin-1 SSE Last-Event-ID encodes UTF-8 bytes as ISO-8859-1" {
  // Direct wire-encoding check for U+2713 '✓' (UTF-8: E2 9C 93) + "42"
  let wire = encode_sse_last_event_id_wire("✓42")
  assert_eq(wire.length(), 5)
  assert_eq(wire.code_unit_at(0).to_int(), 0xE2)
  assert_eq(wire.code_unit_at(1).to_int(), 0x9C)
  assert_eq(wire.code_unit_at(2).to_int(), 0x93)
  assert_eq(wire.code_unit_at(3).to_int(), 0x34)
  assert_eq(wire.code_unit_at(4).to_int(), 0x32)
  for i = 0; i < wire.length(); i = i + 1 {
    assert_eq(wire.code_unit_at(i).to_int() <= 0xFF, true)
  }

  // End-to-end SSE reconnect with non-Latin-1 event id "✓42"
  let clock = FakeNetClock::new()
  let port = MockSsePort::new(test_policy(), clock)
  port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[test_utf8("id: ✓42\ndata: check\n\n")],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=true,
    ),
  )
  port.push_attempt_script(Respond204(delay_ms=5))
  let mut stopped_reason : SseError? = None
  let session = port.open(
    SseRequest::new(
      "/sse/unicode-id",
      retry_policy=SseRetryPolicy::bounded(
        max_attempts=3,
        initial_delay_ms=20,
        min_retry_ms=10,
        max_retry_ms=100,
      ),
    ),
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => stopped_reason = Some(reason)
        _ => ()
      }
    },
  )
  ignore(clock.advance_to(200))
  assert_eq(session.committed_last_event_id(), Some("✓42"))
  assert_eq(stopped_reason, Some(NoContent204))
  let attempts = port.recorded_attempts()
  assert_eq(attempts.length(), 2)
  assert_eq(attempts[1].last_event_id, Some("✓42"))
  assert_eq(
    attempts[1].headers.contains({ name: "last-event-id", value: wire }),
    true,
  )

  // Defense in depth on JS target: raw non-Latin-1 header passed to host_sse_fetch_start
  // is caught cleanly by try/catch around Headers.append and routed to on_error (zero hang, zero leak).
  if is_live_js_net_target() {
    let mut host_err : SseError? = None
    let (h, abort_h) = host_sse_fetch_start(
      "https://app.example.com/sse/bad-header",
      [{ name: "last-event-id", value: "✓42" }],
      SameOrigin,
      Deny,
      fn(_, _) { () },
      fn(_) { () },
      fn() { () },
      fn(err) { host_err = Some(err) },
    )
    abort_h.abort()
    assert_eq(h, 0)
    match host_err {
      Some(PolicyDenied(_)) => ()
      _ => fail("expected PolicyDenied from JS Headers.append catch on raw non-Latin-1 header")
    }
  }
}

///|
test "V6-B Fable M4 (SWB2-014): SSE pull mode drain_pending never deadlocks after queue saturation" {
  let clock = FakeNetClock::new()
  let port = MockSsePort::new(test_policy(), clock)
  port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8("id: 1\ndata: e1\n\nid: 2\ndata: e2\n\n"),
        test_utf8("id: 3\ndata: e3\n\nid: 4\ndata: e4\n\n"),
        test_utf8("id: 5\ndata: e5\n\nid: 6\ndata: e6\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=10,
      end_with_eof=false,
    ),
  )
  let session = port.open(
    SseRequest::new(
      "/sse/pull-mode",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 2,
        max_pending_bytes: 1024,
      },
    ),
    fn(_) { () },
  )
  // Pure pull mode: consumer stays paused for the entire session!
  session.set_consumer_paused(true)
  ignore(clock.advance_to(50))
  assert_eq(port.chunks_delivered(), 1)
  assert_eq(session.pending_event_count(), 2)

  let collected : Array[String] = []
  for ev in session.drain_pending() {
    collected.push(ev.data)
  }
  assert_eq(session.pending_event_bytes(), 0)
  // Queue drained (0/2 headroom), so reader resumed even while consumer_paused=true!
  ignore(clock.advance_to(100))
  assert_eq(port.chunks_delivered(), 2)
  for ev in session.drain_pending() {
    collected.push(ev.data)
  }
  // Reader resumed again for chunk 3!
  ignore(clock.advance_to(150))
  assert_eq(port.chunks_delivered(), 3)
  for ev in session.drain_pending() {
    collected.push(ev.data)
  }
  assert_eq(collected, ["e1", "e2", "e3", "e4", "e5", "e6"])
  assert_eq(session.pending_event_bytes(), 0)
  session.cancel()
}

///|
test "V6-B Fable L6 (SWB2-013/014): WS and SSE reset reconnect attempt budget on healthy open" {
  // 1. WebSocket: max_attempts=2 survives 3 healthy recycles, then exhausts on 2 consecutive connect failures
  let clock_ws = FakeNetClock::new()
  let ws_port = MockWebSocketPort::new(test_policy(), clock_ws)
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(OpenWith(delay_ms=5, subprotocol=""))
  ws_port.push_attempt_script(FailConnect(delay_ms=5, message="down-1"))
  ws_port.push_attempt_script(FailConnect(delay_ms=5, message="down-2"))
  let mut ws_closed_reason : WsCloseReason? = None
  let ws_sess = ws_port.connect(
    WsConfig::new(
      "/ws/recycle",
      reconnect=WsReconnectConfig::bounded(
        max_attempts=2,
        initial_delay_ms=10,
        max_delay_ms=100,
      ),
    ),
    fn(ev) {
      match ev {
        Closed(reason~, ..) => ws_closed_reason = Some(reason)
        _ => ()
      }
    },
  )
  // Cycle through 4 healthy opens (3 recycles > max_attempts=2!)
  ignore(clock_ws.advance_by(10))
  assert_eq(ws_sess.current_epoch().value, 1)
  assert_eq(ws_sess.state(), Open)
  for ep = 1; ep <= 3; ep = ep + 1 {
    assert_eq(
      ws_port.inject_disconnect(
        ws_sess.session_id(),
        ep,
        TransportError("server-recycle"),
        true,
      ),
      true,
    )
    ignore(clock_ws.advance_by(30))
    assert_eq(ws_sess.state(), Open)
    assert_eq(ws_sess.current_epoch().value, ep + 1)
  }
  // Now server stays down: 2 failed reconnect attempts exhaust max_attempts=2!
  assert_eq(
    ws_port.inject_disconnect(
      ws_sess.session_id(),
      4,
      TransportError("outage"),
      true,
    ),
    true,
  )
  ignore(clock_ws.advance_by(500))
  assert_eq(ws_sess.state(), Closed)
  assert_eq(ws_closed_reason, Some(ReconnectExhausted))

  // 2. SSE: max_attempts=2 survives 4 healthy recycles, then stops on consecutive failure
  let clock_sse = FakeNetClock::new()
  let sse_port = MockSsePort::new(test_policy(), clock_sse)
  for i = 1; i <= 4; i = i + 1 {
    sse_port.push_attempt_script(
      StreamChunks(
        status=200,
        content_type="text/event-stream",
        chunks=[test_utf8("id: r" + i.to_string() + "\ndata: ok\n\n")],
        open_delay_ms=5,
        chunk_delay_ms=5,
        end_with_eof=true,
      ),
    )
  }
  sse_port.push_attempt_script(FailTransport(delay_ms=5, message="outage"))
  let sse_ids : Array[String] = []
  let mut sse_stop : SseError? = None
  ignore(
    sse_port.open(
      SseRequest::new(
        "/sse/recycle",
        retry_policy=SseRetryPolicy::bounded(
          max_attempts=2,
          initial_delay_ms=10,
          min_retry_ms=10,
          max_retry_ms=100,
        ),
      ),
      fn(ev) {
        match ev {
          SseMessage(event~, ..) =>
            match event.id {
              Some(id) => sse_ids.push(id)
              None => ()
            }
          SseStoppedEvent(reason~, ..) => sse_stop = Some(reason)
          _ => ()
        }
      },
    ),
  )
  ignore(clock_sse.advance_by(500))
  assert_eq(sse_ids, ["r1", "r2", "r3", "r4"])
  assert_eq(sse_stop, Some(TransportError("outage")))

  // 3. SSE with max_attempts=1 still disables retries even after healthy open
  let clock_sse1 = FakeNetClock::new()
  let sse_port1 = MockSsePort::new(test_policy(), clock_sse1)
  sse_port1.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[test_utf8("id: one\ndata: once\n\n")],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=true,
    ),
  )
  let mut stop1 : SseError? = None
  ignore(
    sse_port1.open(
      SseRequest::new(
        "/sse/no-retry",
        retry_policy=SseRetryPolicy::bounded(
          max_attempts=1,
          initial_delay_ms=10,
          min_retry_ms=10,
          max_retry_ms=100,
        ),
      ),
      fn(ev) {
        match ev {
          SseStoppedEvent(reason~, ..) => stop1 = Some(reason)
          _ => ()
        }
      },
    ),
  )
  ignore(clock_sse1.advance_by(200))
  assert_eq(sse_port1.recorded_attempts().length(), 1)
  assert_eq(stop1, Some(ReconnectExhausted))
}

///|
test "V6-B Fable L7: WebSocket close reason truncates to at most 123 UTF-8 bytes" {
  // 150 ASCII chars -> 123 bytes
  let ascii_buf = StringBuilder()
  for i = 0; i < 150; i = i + 1 {
    ignore(i)
    ascii_buf.write_char('a')
  }
  let t_ascii = host_truncate_ws_close_reason(ascii_buf.to_string())
  assert_eq(net_utf8_byte_len(t_ascii), 123)
  assert_eq(t_ascii.length(), 123)

  // 50 copies of 3-byte '✓' (150 UTF-8 bytes, 50 UTF-16 code units!) -> 41 * 3 = 123 bytes
  let check_buf = StringBuilder()
  for i = 0; i < 50; i = i + 1 {
    ignore(i)
    check_buf.write_char('✓')
  }
  let t_check = host_truncate_ws_close_reason(check_buf.to_string())
  assert_eq(net_utf8_byte_len(t_check), 123)
  assert_eq(t_check.length(), 41)

  // 40 copies of 4-byte '🚀' (160 UTF-8 bytes, 80 UTF-16 units) -> 30 * 4 = 120 bytes (no split surrogate!)
  let emoji_buf = StringBuilder()
  for i = 0; i < 40; i = i + 1 {
    ignore(i)
    emoji_buf.write_char('🚀')
  }
  let t_emoji = host_truncate_ws_close_reason(emoji_buf.to_string())
  assert_eq(net_utf8_byte_len(t_emoji), 120)

  // Mixed 3-byte ASCII prefix + 31 copies of 4-byte '🚀' -> 3 + 30*4 = 123 bytes exact!
  let mixed_buf = StringBuilder()
  mixed_buf.write_string("ok:")
  for i = 0; i < 31; i = i + 1 {
    ignore(i)
    mixed_buf.write_char('🚀')
  }
  let t_mixed = host_truncate_ws_close_reason(mixed_buf.to_string())
  assert_eq(net_utf8_byte_len(t_mixed), 123)
}

///|
test "V6-B Fable L11: AllowBrowserManaged validates post-redirect final URL and populates response.url" {
  let policy = test_policy(
    allowed_origins=["https://cdn.example.com"],
    credentialed_origins=["https://cdn.example.com"],
    redirect_policy=AllowBrowserManaged,
    connect_src_origins=["'self'", "https://cdn.example.com"],
  )
  let clock = FakeNetClock::new()
  let port = MockHttpPort::new(policy, clock)

  // 1. Disallowed cross-origin redirect target -> fails closed with RedirectDenied!
  port.push_script(
    FailRedirect(delay_ms=5, location="https://evil.example.com/exfil"),
  )
  let mut bad_origin_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/redir-evil"),
      ResponseDecoder::bytes(),
      fn(r) { bad_origin_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match bad_origin_res {
    Some(Err(RedirectDenied(_))) => ()
    _ => fail("expected RedirectDenied for disallowed cross-origin redirect under AllowBrowserManaged")
  }

  // 2. Disallowed scheme downgrade (https -> http) -> fails closed with RedirectDenied!
  port.push_script(
    FailRedirect(delay_ms=5, location="http://app.example.com/downgraded"),
  )
  let mut downgrade_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/redir-http"),
      ResponseDecoder::bytes(),
      fn(r) { downgrade_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match downgrade_res {
    Some(Err(RedirectDenied(_))) => ()
    _ => fail("expected RedirectDenied for scheme downgrade under AllowBrowserManaged")
  }

  // 3. Credentials approved_origin mismatch after redirect -> fails closed with RedirectDenied!
  port.push_script(
    FailRedirect(delay_ms=5, location="https://app.example.com/other"),
  )
  let mut cred_mismatch_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(
        Get,
        "https://cdn.example.com/start",
        credentials=Include(approved_origin="https://cdn.example.com"),
      ),
      ResponseDecoder::bytes(),
      fn(r) { cred_mismatch_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match cred_mismatch_res {
    Some(Err(RedirectDenied(_))) => ()
    _ => fail("expected RedirectDenied when post-redirect origin mismatches CredentialsMode::Include")
  }

  // 4. Allowed redirect target succeeds and populates HttpResponse.url with final URL!
  port.push_script(
    FailRedirect(delay_ms=5, location="https://cdn.example.com/final/asset.bin"),
  )
  let mut allowed_res : Result[HttpResponse[Bytes], HttpError]? = None
  ignore(
    port.send(
      HttpRequest::new(Get, "/api/redir-cdn"),
      ResponseDecoder::bytes(),
      fn(r) { allowed_res = Some(r) },
    ),
  )
  ignore(clock.advance_by(10))
  match allowed_res {
    Some(Ok(resp)) => assert_eq(resp.url, "https://cdn.example.com/final/asset.bin")
    _ => fail("expected Ok with final redirected URL for allowed redirect target")
  }
}

///|
test "V6-B Fable L5 (SWB2-014): native EventSource error closes cleanly and lets SsePort control retry" {
  let es_policy = test_policy(redirect_policy=AllowBrowserManaged)
  let clock = FakeNetClock::new()
  let aborted_epochs : Array[Int] = []
  let open_epochs : Array[Int] = []
  let adapters_seen : Array[SseAdapterKind] = []
  let mut stop_err : SseError? = None
  ignore(
    run_sse_session(
      55,
      SseRequest::new(
        "/sse/es-err",
        preferred_adapter=NativeEventSource,
        allow_fetch_fallback=false,
        require_app_retry_control=false,
        retry_policy=SseRetryPolicy::bounded(
          max_attempts=2,
          initial_delay_ms=25,
          min_retry_ms=10,
          max_retry_ms=100,
        ),
      ),
      es_policy,
      clock,
      SeededJitter::new(3),
      None,
      fn(epoch, adapter, _url, _hdrs, _creds, _redir, _id, cbs) {
        adapters_seen.push(adapter)
        open_epochs.push(epoch)
        // Simulate immediate EventSource error after transport closes native handle
        ignore(
          clock.set_timeout(5, fn() {
            (cbs.on_error)(TransportError("EventSource error"))
          }),
        )
        {
          set_paused: fn(_) { () },
          abort: @web.AbortHandle::new(fn() { aborted_epochs.push(epoch) }),
        }
      },
      fn(ev) {
        match ev {
          SseStoppedEvent(reason~, ..) => stop_err = Some(reason)
          _ => ()
        }
      },
    ),
  )
  ignore(clock.advance_by(200))
  assert_eq(adapters_seen, [EventSourceNative, EventSourceNative])
  assert_eq(open_epochs, [1, 2])
  assert_eq(aborted_epochs, [1, 2])
  assert_eq(stop_err, Some(TransportError("EventSource error")))
}

///|
test "V7 Astra H11 (SWB2-014): unified pending+blocked count & byte caps never double-budget and inherited-ID bytes never drift" {
  // 1. Unified count cap: max_pending_events=2 MUST reject a 3rd block in the same chunk
  //    (NEVER retaining 2 pending + 1 or 2 blocked = 3..4 blocks at configured count 2!)
  let clock1 = FakeNetClock::new()
  let port1 = MockSsePort::new(test_policy(), clock1)
  port1.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8("id: 1\ndata: a\n\nid: 2\ndata: b\n\nid: 3\ndata: c\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let mut stop1 : SseError? = None
  let s1 = port1.open(
    SseRequest::new(
      "/sse/unified-count",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 2,
        max_pending_bytes: 1024,
      },
    ),
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => stop1 = Some(reason)
        _ => ()
      }
    },
  )
  s1.set_consumer_paused(true)
  ignore(clock1.advance_to(50))
  assert_eq(s1.is_stopped(), true)
  match stop1 {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected LimitExceeded when 3rd block exceeds unified max_pending_events=2")
  }

  // 2. Inherited Last-Event-ID byte charging: ev-1 sets a 20-byte ID, ev-2 omits id:
  //    (inheriting 20 bytes). Both admitted under cap=100; byte counter matches exact sum
  //    and drains to EXACTLY 0 with zero drift!
  let clock2 = FakeNetClock::new()
  let port2 = MockSsePort::new(test_policy(), clock2)
  port2.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8(
          "id: 12345678901234567890\ndata: hi\n\ndata: yo\n\n",
        ),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let s2 = port2.open(
    SseRequest::new(
      "/sse/inherited-id-bytes",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 4,
        max_pending_bytes: 100,
      },
    ),
    fn(_) { () },
  )
  s2.set_consumer_paused(true)
  ignore(clock2.advance_to(50))
  // ev-1: 7+2+20=29B; ev-2: 7+2+20(inherited)=29B -> total MUST be 58B (NOT 38B!)
  assert_eq(s2.pending_event_count(), 2)
  assert_eq(s2.pending_event_bytes(), 58)
  let drained2 = s2.drain_pending()
  assert_eq(drained2.length(), 2)
  assert_eq(drained2[1].id, Some("12345678901234567890"))
  assert_eq(s2.pending_event_count(), 0)
  assert_eq(s2.pending_event_bytes(), 0)
  s2.cancel()

  // 3. Single event whose data + inherited Last-Event-ID exceeds max_pending_bytes
  //    MUST fail closed (LimitExceeded) instead of deadlocking in blocked_blocks!
  let clock3 = FakeNetClock::new()
  let port3 = MockSsePort::new(test_policy(), clock3)
  port3.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8(
          "id: 123456789012345678901234567890\ndata: a\n\ndata: 12345678901234567890\n\n",
        ),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let mut stop3 : SseError? = None
  let s3 = port3.open(
    SseRequest::new(
      "/sse/inherited-too-large",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 4,
        max_pending_bytes: 50,
      },
    ),
    fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => stop3 = Some(reason)
        _ => ()
      }
    },
  )
  s3.set_consumer_paused(true)
  ignore(clock3.advance_to(50))
  // ev-1 (7+1+30=38B) admitted; ev-2 raw=27B -> 38+27=65 > 50 -> LimitExceeded immediately!
  assert_eq(s3.is_stopped(), true)
  match stop3 {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected LimitExceeded when unified pending+blocked bytes exceed cap")
  }
}

///|
test "V8 Astra H11 (SWB2-014): Fetch SSE unpaused empty-pending oversized inherited Last-Event-ID fails immediately without stalling" {
  // 1. Two events in separate chunks with UNPAUSED consumer (`consumer_paused == false`).
  //    Event 1 (30B id + 1B data + 7B type = 38B <= 50B) is delivered immediately, leaving
  //    pending_events EMPTY (0 events, 0 bytes).
  //    Event 2 (20B data, no id line -> raw = 27B <= 50B, effective with inherited 30B id = 57B > 50B)
  //    MUST fail immediately with LimitExceeded instead of pausing the Fetch reader forever!
  let clock = FakeNetClock::new()
  let port = MockSsePort::new(test_policy(), clock)
  port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8("id: 123456789012345678901234567890\ndata: a\n\n"),
        test_utf8("data: 12345678901234567890\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let delivered : Array[SseEvent] = []
  let mut stop_err : SseError? = None
  let sess = port.open(
    SseRequest::new(
      "/sse/unpaused-inherited-overflow",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 4,
        max_pending_bytes: 50,
      },
    ),
    fn(ev) {
      match ev {
        SseMessage(event~, ..) => delivered.push(event)
        SseStoppedEvent(reason~, ..) => stop_err = Some(reason)
        _ => ()
      }
    },
  )
  // Consumer stays UNPAUSED throughout!
  ignore(clock.advance_to(10))
  assert_eq(delivered.length(), 1)
  assert_eq(delivered[0].id, Some("123456789012345678901234567890"))
  assert_eq(sess.pending_event_count(), 0)
  assert_eq(sess.pending_event_bytes(), 0)
  assert_eq(sess.is_stopped(), false)

  // Chunk 2 arrives on empty pending queue with unpaused consumer -> MUST fail closed immediately!
  ignore(clock.advance_to(20))
  assert_eq(sess.is_stopped(), true)
  assert_eq(sess.pending_event_count(), 0)
  assert_eq(sess.pending_event_bytes(), 0)
  assert_eq(delivered.length(), 1)
  match stop_err {
    Some(LimitExceeded(_)) => ()
    _ =>
      fail(
        "expected immediate LimitExceeded for unpaused empty-pending oversized inherited event",
      )
  }
  // Verify reader was NEVER left paused waiting for a consumer pump
  let mut saw_queue_paused = false
  for tr in port.trace_recorder().events() {
    match tr {
      SseQueuePaused(..) => saw_queue_paused = true
      _ => ()
    }
  }
  assert_eq(saw_queue_paused, false)

  // 2. Same scenario arriving within a single combined chunk on an unpaused consumer
  let clock2 = FakeNetClock::new()
  let port2 = MockSsePort::new(test_policy(), clock2)
  port2.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8(
          "id: 123456789012345678901234567890\ndata: a\n\ndata: 12345678901234567890\n\n",
        ),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let delivered2 : Array[SseEvent] = []
  let mut stop_err2 : SseError? = None
  let sess2 = port2.open(
    SseRequest::new(
      "/sse/unpaused-inherited-overflow-single-chunk",
      limits={
        max_line_bytes: 1024,
        max_event_bytes: 1024,
        max_pending_events: 4,
        max_pending_bytes: 50,
      },
    ),
    fn(ev) {
      match ev {
        SseMessage(event~, ..) => delivered2.push(event)
        SseStoppedEvent(reason~, ..) => stop_err2 = Some(reason)
        _ => ()
      }
    },
  )
  ignore(clock2.advance_to(20))
  assert_eq(delivered2.length(), 1)
  assert_eq(sess2.is_stopped(), true)
  assert_eq(sess2.pending_event_count(), 0)
  assert_eq(sess2.pending_event_bytes(), 0)
  match stop_err2 {
    Some(LimitExceeded(_)) => ()
    _ => fail("expected immediate LimitExceeded on single-chunk unpaused arrival")
  }
}

///|
#cfg(target="js")
extern "js" fn wb_run_eventsource_named_selftest(
  run_start : (
    String,
    (String, String, String) -> Unit,
    (String) -> Unit,
  ) -> () -> Unit,
) -> String =
  #|(runStart) => {
  #|  const prevES = globalThis.EventSource;
  #|  let lastInst = null;
  #|  let createCount = 0;
  #|  class FakeEventSource {
  #|    constructor(url, opts) {
  #|      createCount += 1;
  #|      this.url = url;
  #|      this.withCredentials = !!(opts && opts.withCredentials);
  #|      this.onopen = null;
  #|      this.onmessage = null;
  #|      this.onerror = null;
  #|      this.closed = false;
  #|      this.added = new Map();
  #|      this.removed = [];
  #|      lastInst = this;
  #|    }
  #|    addEventListener(name, fn) {
  #|      if (!this.added.has(name)) this.added.set(name, []);
  #|      this.added.get(name).push(fn);
  #|    }
  #|    removeEventListener(name, fn) {
  #|      this.removed.push(name);
  #|      const arr = this.added.get(name);
  #|      if (arr) {
  #|        const idx = arr.indexOf(fn);
  #|        if (idx >= 0) arr.splice(idx, 1);
  #|      }
  #|    }
  #|    close() { this.closed = true; }
  #|    emitNamed(name, data, lastEventId) {
  #|      const arr = (this.added.get(name) || []).slice();
  #|      for (const fn of arr) fn({ type: name, data, lastEventId });
  #|    }
  #|  }
  #|  globalThis.EventSource = FakeEventSource;
  #|  try {
  #|    // Case 1: Ordinary names deduplicated + onerror detaches all listeners and closes ES
  #|    const got = [];
  #|    const errs = [];
  #|    runStart(
  #|      "alert,tick,message,alert,",
  #|      (evType, data, idStr) => got.push(evType + ":" + data + ":" + idStr),
  #|      (e) => errs.push(e)
  #|    );
  #|    if (!lastInst) return "ERR:no_instance";
  #|    const keys = Array.from(lastInst.added.keys()).sort();
  #|    if (keys.join(",") !== "alert,tick") return "ERR:bad_keys:" + keys.join(",");
  #|    if (lastInst.added.get("alert").length !== 1) return "ERR:dup_alert";
  #|    lastInst.onmessage({ type: "message", data: "plain", lastEventId: "1" });
  #|    lastInst.emitNamed("alert", "disk-high", "2");
  #|    lastInst.emitNamed("tick", "42", "3");
  #|    lastInst.onerror();
  #|    if (!lastInst.closed) return "ERR:not_closed_on_err";
  #|    if (lastInst.removed.slice().sort().join(",") !== "alert,tick") return "ERR:not_removed:" + lastInst.removed.join(",");
  #|    if ((lastInst.added.get("alert") || []).length !== 0 || (lastInst.added.get("tick") || []).length !== 0) return "ERR:listeners_remain";
  #|    if (errs.length !== 1) return "ERR:expected_1_err";
  #|    lastInst.emitNamed("alert", "late", "4");
  #|    if (got.length !== 3) return "ERR:got_len:" + got.length;
  #|    if (got.join("|") !== "message:plain:1|alert:disk-high:2|tick:42:3") {
  #|      return "ERR:bad_got:" + got.join("|");
  #|    }
  #|
  #|    // Case 2: Explicit cancel() detaches all listeners, closes ES, and suppresses late events
  #|    lastInst = null;
  #|    const got2 = [];
  #|    const errs2 = [];
  #|    const cancel2 = runStart(
  #|      "alert,tick,message,alert,",
  #|      (evType, data, idStr) => got2.push(evType + ":" + data + ":" + idStr),
  #|      (e) => errs2.push(e)
  #|    );
  #|    if (!lastInst) return "ERR:no_instance_cancel";
  #|    lastInst.emitNamed("alert", "before-cancel", "10");
  #|    cancel2();
  #|    if (!lastInst.closed) return "ERR:not_closed_on_cancel";
  #|    if (lastInst.removed.slice().sort().join(",") !== "alert,tick") return "ERR:not_removed_on_cancel:" + lastInst.removed.join(",");
  #|    if ((lastInst.added.get("alert") || []).length !== 0 || (lastInst.added.get("tick") || []).length !== 0) return "ERR:listeners_remain_cancel";
  #|    lastInst.emitNamed("alert", "after-cancel", "11");
  #|    if (got2.join("|") !== "alert:before-cancel:10") return "ERR:bad_got_cancel:" + got2.join("|");
  #|    if (errs2.length !== 0) return "ERR:unexpected_err_cancel";
  #|
  #|    // Case 3: Reserved names ("error" / "open") MUST fail closed with UnsupportedCapability without opening EventSource
  #|    for (const badName of ["error", "open"]) {
  #|      const beforeCreates = createCount;
  #|      const badErrs = [];
  #|      runStart(
  #|        "alert," + badName,
  #|        () => {},
  #|        (e) => badErrs.push(e)
  #|      );
  #|      if (createCount !== beforeCreates) return "ERR:created_es_for_reserved_" + badName;
  #|      if (badErrs.length !== 1 || !badErrs[0].startsWith("UnsupportedCapability(")) {
  #|        return "ERR:expected_unsupported_for_" + badName + ":" + badErrs.join(",");
  #|      }
  #|    }
  #|    return "OK";
  #|  } finally {
  #|    if (prevES === undefined) delete globalThis.EventSource;
  #|    else globalThis.EventSource = prevES;
  #|  }
  #|}

///|
#cfg(target="js")
fn wb_eventsource_named_selftest() -> String {
  wb_run_eventsource_named_selftest(fn(names_csv, on_ev, on_err) {
    let names : Array[String] = []
    for seg in names_csv.split(",") {
      names.push(seg.to_owned())
    }
    let h = host_sse_eventsource_start(
      "https://example.test/sse",
      false,
      names,
      fn() { () },
      fn(t, d, id_opt) {
        on_ev(
          t,
          d,
          match id_opt {
            Some(s) => s
            None => ""
          },
        )
      },
      fn(e) { on_err(e.trace_tag()) },
    )
    fn() { h.abort() }
  })
}

///|
#cfg(not(target="js"))
fn wb_eventsource_named_selftest() -> String {
  "SKIP_NON_JS"
}

///|
test "V8 Astra + Fable L5 (SWB2-014): EventSourceNative handles ordinary named events, routes reserved open/error to FetchStream on Auto, and fails closed when forced" {
  // 1. Cross-target request & session contract for declared non-reserved named events on EventSourceNative
  let es_policy = test_policy(redirect_policy=AllowBrowserManaged)
  let req = SseRequest::new(
    "/sse/named",
    preferred_adapter=NativeEventSource,
    allow_fetch_fallback=false,
    require_app_retry_control=false,
    event_names=["alert", "tick", "message", ""],
  )
  assert_eq(sse_has_reserved_native_event_name(req.event_names), false)
  assert_eq(
    select_sse_adapter(req, es_policy),
    Ok((EventSourceNative, AllowBrowserManaged)),
  )

  let clock = FakeNetClock::new()
  let received : Array[(String, String, String?)] = []
  let mut seen_adapter : SseAdapterKind? = None
  let mut cbs_opt : SseEpochCallbacks? = None
  let sess = run_sse_session(
    77,
    req,
    es_policy,
    clock,
    SeededJitter::new(9),
    None,
    fn(_epoch, adapter, _url, _hdrs, _creds, _redir, _id, cbs) {
      seen_adapter = Some(adapter)
      cbs_opt = Some(cbs)
      (cbs.on_open)(200, "text/event-stream")
      { set_paused: fn(_) { () }, abort: @web.AbortHandle::noop() }
    },
    fn(ev) {
      match ev {
        SseMessage(event~, ..) =>
          received.push((event.event_type, event.data, event.id))
        _ => ()
      }
    },
  )
  assert_eq(seen_adapter, Some(EventSourceNative))
  match cbs_opt {
    Some(cbs) => {
      (cbs.on_native_event)("alert", "high-cpu", Some("e1"))
      (cbs.on_native_event)("tick", "99", Some("e2"))
    }
    None => fail("expected EventSourceNative callbacks")
  }
  assert_eq(
    received,
    [("alert", "high-cpu", Some("e1")), ("tick", "99", Some("e2"))],
  )
  sess.cancel()

  // 2. Reserved names ("error" / "open"): AutoSelect (and NativeEventSource with fallback) MUST route to FetchStream
  for reserved in ["error", "open"] {
    assert_eq(sse_has_reserved_native_event_name([reserved]), true)
    let auto_req = SseRequest::new(
      "/sse/reserved-auto",
      preferred_adapter=AutoSelect,
      require_app_retry_control=false,
      event_names=["alert", reserved],
    )
    assert_eq(
      select_sse_adapter(auto_req, es_policy),
      Ok((FetchStream, AllowBrowserManaged)),
    )
    let fallback_req = SseRequest::new(
      "/sse/reserved-fallback",
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=true,
      require_app_retry_control=false,
      event_names=[reserved],
    )
    assert_eq(
      select_sse_adapter(fallback_req, es_policy),
      Ok((FetchStream, AllowBrowserManaged)),
    )

    // 3. Forced NativeEventSource (allow_fetch_fallback=false) with "error" or "open" MUST fail closed BEFORE opening!
    let forced_req = SseRequest::new(
      "/sse/reserved-forced",
      preferred_adapter=NativeEventSource,
      allow_fetch_fallback=false,
      require_app_retry_control=false,
      event_names=["alert", reserved],
    )
    match select_sse_adapter(forced_req, es_policy) {
      Err(UnsupportedCapability(_)) => ()
      _ =>
        fail(
          "expected UnsupportedCapability for forced EventSourceNative with " +
          reserved,
        )
    }
    let forced_clock = FakeNetClock::new()
    let forced_port = MockSsePort::new(es_policy, forced_clock)
    let mut forced_stop : SseError? = None
    let forced_sess = forced_port.open(forced_req, fn(ev) {
      match ev {
        SseStoppedEvent(reason~, ..) => forced_stop = Some(reason)
        _ => ()
      }
    })
    assert_eq(forced_sess.is_stopped(), true)
    assert_eq(forced_port.recorded_attempts().length(), 0)
    match forced_stop {
      Some(UnsupportedCapability(_)) => ()
      _ =>
        fail(
          "expected MockSsePort::open to fail closed with UnsupportedCapability for " +
          reserved,
        )
    }
  }

  // 4. Verify FetchStream delivers real server `event: open` and `event: error` frames cleanly!
  let fetch_clock = FakeNetClock::new()
  let fetch_port = MockSsePort::new(es_policy, fetch_clock)
  fetch_port.push_attempt_script(
    StreamChunks(
      status=200,
      content_type="text/event-stream",
      chunks=[
        test_utf8("event: open\ndata: hello-open\n\nevent: error\ndata: app-err\n\n"),
      ],
      open_delay_ms=5,
      chunk_delay_ms=5,
      end_with_eof=false,
    ),
  )
  let fetch_got : Array[(String, String)] = []
  let fetch_sess = fetch_port.open(
    SseRequest::new(
      "/sse/reserved-fetch-delivery",
      preferred_adapter=AutoSelect,
      require_app_retry_control=false,
      event_names=["open", "error"],
    ),
    fn(ev) {
      match ev {
        SseMessage(event~, ..) => fetch_got.push((event.event_type, event.data))
        _ => ()
      }
    },
  )
  assert_eq(fetch_sess.selected_adapter(), Some(FetchStream))
  ignore(fetch_clock.advance_to(20))
  assert_eq(fetch_got, [("open", "hello-open"), ("error", "app-err")])
  fetch_sess.cancel()

  // 5. Live JS adapter test: verifies deduplicated ordinary names, BOTH onerror AND cancel()
  //    cleanup (removeEventListener + es.close()), and fail-closed rejection on "error"/"open"!
  let js_res = wb_eventsource_named_selftest()
  if js_res != "OK" && js_res != "SKIP_NON_JS" {
    fail("wb_eventsource_named_selftest failed: " + js_res)
  }
}
