///|
test "MCP 2026-07-28 tool catalog is sorted, stateless, and maps all 21 tools" {
  let tools = @agentic_mcp.tool_catalog()
  assert_eq(tools.length(), 21)
  assert_true(@agentic_mcp.is_catalog_sorted())
  assert_eq(@agentic_mcp.MCP_ERR_HEADER_VALIDATION, -32020)
  match @agentic_mcp.find_tool("agentic_validate") {
    Some(t) => {
      assert_true(t.returns_poll_handle)
      assert_true(t.idempotent)
      assert_eq(t.cli_command, "validate")
    }
    None => fail("expected agentic_validate tool")
  }
  for pair in [
    ("agentic_wiki_index", "wiki index"),
    ("agentic_wiki_lint", "wiki lint"),
    ("agentic_wiki_query", "wiki query"),
    ("agentic_wiki_sim_show", "wiki sim show"),
  ] {
    let (tname, expected_cmd) = pair
    match @agentic_mcp.find_tool(tname) {
      Some(t) => {
        assert_eq(t.returns_poll_handle, false)
        assert_true(t.idempotent)
        assert_eq(t.cli_command, expected_cmd)
      }
      None => fail("expected wiki tool: " + tname)
    }
  }
  assert_true(@agentic_mcp.find_tool("nonexistent_tool") is None)
  assert_true(@agentic_mcp.is_supported_protocol_version("2026-07-28"))
  assert_true(@agentic_mcp.is_supported_protocol_version("2025-03-26"))
  assert_eq(@agentic_mcp.is_supported_protocol_version("1999-01-01"), false)
  assert_eq(@agentic_mcp.parse_role("read_only"), Some(@agentic_mcp.ReadOnly))
  assert_eq(@agentic_mcp.parse_role("publisher"), Some(@agentic_mcp.Publisher))
  assert_eq(@agentic_mcp.default_stdio_role(), @agentic_mcp.ReadOnly)
  assert_eq(@agentic_mcp.parse_role("superadmin"), None)
  assert_eq(@agentic_mcp.role_to_string(@agentic_mcp.ReadOnly), "read_only")
  assert_eq(@agentic_mcp.role_to_string(@agentic_mcp.Publisher), "publisher")
}

///|
test "MCP 2026-07-28 strict required header validation (SEP-2243)" {
  let ok_hdr : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "2026-07-28",
    mcp_method: "tools/call",
    mcp_name: Some("agentic_find"),
    traceparent: Some("00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
  }
  assert_eq(
    @agentic_mcp.validate_http_headers(ok_hdr, "tools/call", Some("agentic_find")),
    Ok(()),
  )

  let missing_ver : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "",
    mcp_method: "tools/list",
    mcp_name: None,
    traceparent: None,
  }
  assert_true(
    @agentic_mcp.validate_http_headers(missing_ver, "tools/list", None) is Err(_),
  )

  let missing_method : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "2026-07-28",
    mcp_method: "",
    mcp_name: None,
    traceparent: None,
  }
  assert_true(
    @agentic_mcp.validate_http_headers(missing_method, "tools/list", None) is Err(_),
  )

  let missing_name : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "2026-07-28",
    mcp_method: "tools/call",
    mcp_name: None,
    traceparent: None,
  }
  assert_true(
    @agentic_mcp.validate_http_headers(missing_name, "tools/call", Some("agentic_find"))
    is Err(_),
  )

  let bad_method : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "2026-07-28",
    mcp_method: "tools/list",
    mcp_name: None,
    traceparent: None,
  }
  assert_true(
    @agentic_mcp.validate_http_headers(bad_method, "tools/call", None) is Err(_),
  )

  let bad_name : @agentic_mcp.McpHttpHeaders = {
    protocol_version: "2026-07-28",
    mcp_method: "tools/call",
    mcp_name: Some("agentic_commit"),
    traceparent: None,
  }
  assert_true(
    @agentic_mcp.validate_http_headers(bad_name, "tools/call", Some("agentic_find"))
    is Err(_),
  )
}

///|
test "MCP server/discover, trace propagation, and stateless task handle alignment" {
  let disc = @agentic_mcp.server_discover_json()
  assert_true(disc.contains("\"protocolVersion\":\"2026-07-28\""))
  assert_true(disc.contains("\"stateless\":true"))
  assert_true(disc.contains("\"cacheScope\":\"global\""))

  let (ctx, parent) = @agentic_mcp.trace_for_mcp_request(
    "tools/call",
    Some("agentic_validate"),
    Some("00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
    "req-42",
  )
  assert_eq(ctx.trace_id, "4bf92f3577b34da6a3ce929d0e0e4736")
  assert_eq(parent, Some("00f067aa0ba902b7"))

  let h = @agentic_mcp.derive_mcp_task_handle("cand:sha256:111", "cl:sha256:222", "tc:sha256:333")
  assert_true(h.has_prefix("hnd:val:"))
}

///|
test "P0-13 per-principal RBAC enforces read_only vs publisher on the same repo" {
  let reader : @agentic_mcp.McpPrincipal = {
    id: "ci-reader",
    grants: [{ repo: "/srv/repos/ledgerflow", role: @agentic_mcp.ReadOnly }],
  }
  let publisher : @agentic_mcp.McpPrincipal = {
    id: "release-bot",
    grants: [
      { repo: "/srv/repos/ledgerflow", role: @agentic_mcp.Publisher },
      { repo: "/srv/repos/other", role: @agentic_mcp.ReadOnly },
    ],
  }

  // Same repo: reader can read, cannot mutate
  assert_eq(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_find"),
      false,
    ),
    Ok(@agentic_mcp.ReadOnly),
  )
  assert_eq(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_wiki_query"),
      false,
    ),
    Ok(@agentic_mcp.ReadOnly),
  )
  assert_eq(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_wiki_sim_show"),
      false,
    ),
    Ok(@agentic_mcp.ReadOnly),
  )
  assert_eq(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tasks/get",
      None,
      false,
    ),
    Ok(@agentic_mcp.ReadOnly),
  )
  for mut_tool in [
    "agentic_commit", "agentic_propose", "agentic_publish", "agentic_revert",
    "agentic_validate", "agentic_edit", "agentic_apply",
  ] {
    assert_true(
      @agentic_mcp.authorize_principal(
        reader,
        "/srv/repos/ledgerflow",
        "tools/call",
        Some(mut_tool),
        false,
      )
      is Err(_),
    )
  }
  assert_true(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tasks/update",
      None,
      false,
    )
    is Err(_),
  )
  // Export with out file requires publisher; without out file allowed for reader
  assert_eq(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_export_ogs"),
      false,
    ),
    Ok(@agentic_mcp.ReadOnly),
  )
  assert_true(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_export_ogs"),
      true,
    )
    is Err(_),
  )

  // Same repo: publisher can commit and cancel tasks
  assert_eq(
    @agentic_mcp.authorize_principal(
      publisher,
      "/srv/repos/ledgerflow",
      "tools/call",
      Some("agentic_commit"),
      false,
    ),
    Ok(@agentic_mcp.Publisher),
  )
  assert_eq(
    @agentic_mcp.authorize_principal(
      publisher,
      "/srv/repos/ledgerflow",
      "tasks/update",
      None,
      false,
    ),
    Ok(@agentic_mcp.Publisher),
  )
  // Different repo: publisher only has ReadOnly on /srv/repos/other, and none on /srv/repos/secret
  assert_true(
    @agentic_mcp.authorize_principal(
      publisher,
      "/srv/repos/other",
      "tools/call",
      Some("agentic_commit"),
      false,
    )
    is Err(_),
  )
  assert_true(
    @agentic_mcp.authorize_principal(
      reader,
      "/srv/repos/secret",
      "tools/call",
      Some("agentic_find"),
      false,
    )
    is Err(_),
  )
}

///|
test "P1-09 strict JSON Schema argument type validation rejects mismatched types" {
  assert_eq(
    @agentic_mcp.MCP_ERR_INVALID_PARAMS,
    -32602,
  )
  assert_eq(
    @agentic_mcp.validate_arg_value(
      "token_budget",
      @agentic_mcp.ValInt(2048),
      @agentic_mcp.ArgInt,
    ),
    Ok(()),
  )
  assert_true(
    @agentic_mcp.validate_arg_value(
      "token_budget",
      @agentic_mcp.ValString("2048"),
      @agentic_mcp.ArgInt,
    )
    is Err(_),
  )
  assert_true(
    @agentic_mcp.validate_arg_value(
      "token_budget",
      @agentic_mcp.ValFloat(12.5),
      @agentic_mcp.ArgInt,
    )
    is Err(_),
  )
  assert_true(
    @agentic_mcp.validate_arg_value(
      "no_cache",
      @agentic_mcp.ValString("true"),
      @agentic_mcp.ArgBool,
    )
    is Err(_),
  )
  assert_eq(
    @agentic_mcp.validate_arg_value(
      "handles",
      @agentic_mcp.ValArray([@agentic_mcp.ValString("h1")]),
      @agentic_mcp.ArgStringArray,
    ),
    Ok(()),
  )
  assert_true(
    @agentic_mcp.validate_arg_value(
      "handles",
      @agentic_mcp.ValArray([@agentic_mcp.ValInt(7)]),
      @agentic_mcp.ArgStringArray,
    )
    is Err(_),
  )
  assert_true(
    @agentic_mcp.validate_arg_value(
      "plan",
      @agentic_mcp.ValNull,
      @agentic_mcp.ArgObject,
    )
    is Err(_),
  )
}
