///|
/// Whitebox unit tests for the pure-MoonBit native MCP 2026-07-28 server (`libs/mcp/cmd/server`).

///|
test "URL/Origin/Referer/Host parsing and DNS-rebinding defenses" {
  assert_true(is_origin_allowed("http://127.0.0.1:3000", []))
  assert_true(is_origin_allowed("http://localhost:8787", []))
  assert_true(is_origin_allowed("https://[::1]:8443", []))
  assert_eq(is_origin_allowed("https://evil.example", []), false)
  assert_eq(is_origin_allowed("null", []), false)
  assert_eq(is_origin_allowed("http://127.0.0.1.evil.com", []), false)
  assert_eq(is_origin_allowed("http://127.0.0.1@evil.com", []), false)
  assert_eq(is_origin_allowed("javascript:alert(1)", []), false)
  assert_true(
    is_origin_allowed("https://app.selune.dev:443", ["https://app.selune.dev"]),
  )
  assert_eq(extract_host_hostname("127.0.0.1:8787"), Some("127.0.0.1"))
  assert_eq(extract_host_hostname("localhost"), Some("localhost"))
  assert_eq(extract_host_hostname("[::1]:8787"), Some("[::1]"))
  assert_eq(extract_host_hostname("evil.example:8787"), Some("evil.example"))
}

///|
test "CLI flag parsing supports all flags including --bearer-token, --allowed-origins, --help" {
  let opts = match parse_cli_opts(
    [
      "--transport", "http", "--host", "127.0.0.1", "--port", "0", "--bearer-token",
      "tok-xyz", "--allowed-origins", "https://a.example, https://b.example",
      "--require-origin", "--principal-role", "read_only", "--exec-timeout-ms",
      "45000", "--instance-id", "unit-replica",
    ],
    42,
  ) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  assert_eq(opts.transport, "http")
  assert_eq(opts.port, 0)
  assert_eq(opts.require_origin, true)
  assert_eq(opts.allow_origins.length(), 2)
  assert_eq(opts.allow_origins[0], "https://a.example")
  assert_eq(opts.allow_origins[1], "https://b.example")
  assert_eq(opts.default_principal.mcp.grants[0].role, @mcp.ReadOnly)
  assert_eq(opts.exec_timeout_ms, 45000L)
  assert_eq(opts.instance_id, "unit-replica")
  assert_eq(opts.auth_principals.length(), 1)
  assert_true(authenticate_bearer_header(Some("Bearer tok-xyz"), opts) is Some(_))
  assert_true(authenticate_bearer_header(Some("Bearer wrong"), opts) is None)

  // Missing Origin rejected when --require-origin is set
  let empty_hdrs : Map[String, String] = Map([])
  assert_true(validate_http_origin(empty_hdrs, opts) is Err(_))
  let ok_hdrs : Map[String, String] = Map([("origin", "https://a.example")])
  assert_true(validate_http_origin(ok_hdrs, opts) is Ok(_))

  let help_opts = match parse_cli_opts(["--help"], 42) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  assert_true(help_opts.show_help)
  assert_true(usage_text().contains("--bearer-token"))
  assert_true(usage_text().contains("--allowed-origins"))
}

///|
test "Strict recursive JSON Schema validation covers EditPlan and all 21 tools" {
  let list_json = build_tools_list_json()
  match list_json {
    Array(items) => assert_eq(items.length(), 21)
    _ => fail("expected array")
  }
  let propose_schema = match input_schema_for_tool("agentic_propose") {
    Some(s) => s
    None => fail("missing agentic_propose schema")
  }
  // Valid EditPlan passes
  let valid_args = j_obj([
    (
      "plan",
      j_obj([
        (
          "operations",
          j_arr([
            j_obj([
              ("op", j_str("Rename")),
              ("symbol", j_str("def:a/b")),
              ("new_name", j_str("c")),
            ]),
          ]),
        ),
        ("read_set", j_arr([])),
      ]),
    ),
  ])
  assert_eq(validate_against_schema(valid_args, propose_schema, "arguments"), None)
  // Invalid op enum fails
  let bad_op = j_obj([
    (
      "plan",
      j_obj([("operations", j_arr([j_obj([("op", j_str("BogusOp"))])]))]),
    ),
  ])
  assert_true(validate_against_schema(bad_op, propose_schema, "arguments") is Some(_))
  // Empty operations fails
  let empty_ops = j_obj([("plan", j_obj([("operations", j_arr([]))]))])
  assert_true(
    validate_against_schema(empty_ops, propose_schema, "arguments") is Some(_),
  )
  // agentic_wiki_sim_show schema rejects unexpected args and accepts valid args
  let sim_schema = match input_schema_for_tool("agentic_wiki_sim_show") {
    Some(s) => s
    None => fail("missing agentic_wiki_sim_show schema")
  }
  assert_eq(
    validate_against_schema(j_obj([("id", j_str("moon-mod-manifest-syntax"))]), sim_schema, "arguments"),
    None,
  )
  assert_true(
    validate_against_schema(j_obj([("unknown_key", j_bool(true))]), sim_schema, "arguments")
    is Some(_),
  )
}

///|
test "HTTP/1.1 head parsing, chunked decoding, wiki markdown index parsing, and JSON-RPC batch" {
  let raw_head = "POST /mcp?x=1 HTTP/1.1\r\nHost: 127.0.0.1:8787\r\nMCP-Protocol-Version: 2026-07-28\r\nMcp-Method: ping"
  let head = match parse_http_head(raw_head, []) {
    Ok(h) => h
    Err(e) => fail(e)
  }
  assert_eq(head.http_method, "POST")
  assert_eq(head.url_path, "/mcp")
  assert_eq(head.headers.get("mcp-protocol-version"), Some("2026-07-28"))
  assert_eq(head.headers.get("mcp-method"), Some("ping"))

  let chunked = @utf8.encode("5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n")
  let chunked_arr : Array[Byte] = []
  for i = 0; i < chunked.length(); i = i + 1 {
    chunked_arr.push(chunked[i])
  }
  match decode_chunked_bytes(chunked_arr, 1024) {
    Ok(decoded) => assert_eq(utf8_decode_lossy(decoded), "hello world")
    Err((_, msg)) => fail(msg)
  }
  // Enforces max_bytes -> 413
  match decode_chunked_bytes(chunked_arr, 4) {
    Err((413, _)) => ()
    _ => fail("expected 413 for oversized chunked body")
  }

  let idx_md = "# Index\n\n## Entities (2)\n\n- [Foo](entities/Foo.md): Foo summary.\n- [Bar](entities/Bar.md)\n"
  let entries = parse_wiki_index_markdown(idx_md)
  assert_eq(entries.length(), 2)
  assert_eq(entries[0].section, "entities")
  assert_eq(entries[0].title, "Foo")
  assert_eq(entries[0].summary, "Foo summary.")
  assert_eq(entries[1].rel_path, "entities/Bar.md")

  let opts = match parse_cli_opts(["--transport", "stdio"], 99) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  // Gap L7: default unconfigured stdio principal role MUST be least-privilege `read_only`!
  assert_eq(opts.default_principal.mcp.grants[0].role, @mcp.ReadOnly)
  // JSON-RPC batch with ping + notification returns 1-element array
  let batch = j_arr([
    j_obj([("jsonrpc", j_str("2.0")), ("id", j_int(1)), ("method", j_str("ping"))]),
    j_obj([("jsonrpc", j_str("2.0")), ("method", j_str("notifications/initialized"))]),
  ])
  match handle_json_rpc(opts, batch, None, 99) {
    Response(200, Array(items)) => assert_eq(items.length(), 1)
    _ => fail("expected 200 array with 1 response for batch")
  }
}

///|
test "Audit P1 #4: MCP handle_tool_call passes --read-only iff caller role is read_only" {
  let ro_opts = match
    parse_cli_opts(
      [
        "--transport", "stdio", "--repo", "/tmp", "--allow-repo", "/tmp",
        "--principal-role", "read_only", "--agentic-bin", "/bin/echo",
      ],
      101,
    ) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  let ro_res = match
    execute_tool_call(
      ro_opts,
      "agentic_find",
      Some(j_obj([("repo", j_str("/tmp")), ("name", j_str("foo"))])),
      None,
      Some(ro_opts.default_principal),
    ) {
    Ok(r) => r
    Err(e) => fail(e.message)
  }
  let ro_raw = match j_get(ro_res, "structuredContent") {
    Some(sc) => j_get_str(sc, "raw_output").unwrap_or("")
    None => ""
  }
  assert_true(ro_raw.contains("--read-only"))
  assert_true(ro_raw.contains(" find "))

  let pub_opts = match
    parse_cli_opts(
      [
        "--transport", "stdio", "--repo", "/tmp", "--allow-repo", "/tmp",
        "--principal-role", "publisher", "--agentic-bin", "/bin/echo",
      ],
      102,
    ) {
    Ok(o) => o
    Err(e) => fail(e)
  }
  let pub_res = match
    execute_tool_call(
      pub_opts,
      "agentic_find",
      Some(j_obj([("repo", j_str("/tmp")), ("name", j_str("foo"))])),
      None,
      Some(pub_opts.default_principal),
    ) {
    Ok(r) => r
    Err(e) => fail(e.message)
  }
  let pub_raw = match j_get(pub_res, "structuredContent") {
    Some(sc) => j_get_str(sc, "raw_output").unwrap_or("")
    None => ""
  }
  assert_false(pub_raw.contains("--read-only"))
  assert_true(pub_raw.contains(" find "))
}
