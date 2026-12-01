///|
test "parse all 16 agentic CLI commands deterministically" {
  let c1 = @agentic_cli.parse_args([
    "context", "build", "--task", "migrate verify", "--revision", "rev:abc123",
    "--repo", "/tmp/repo",
  ])
  assert_eq(c1.repo, "/tmp/repo")
  assert_eq(c1.command.command_name(), "context.build")
  assert_eq(c1.command.mcp_tool_name(), "agentic_context_build")

  let c2 = @agentic_cli.parse_args([
    "context", "expand", "--pack", "ctx:sha256:111", "--handles", "h1,h2",
  ])
  assert_eq(c2.command.mcp_tool_name(), "agentic_context_expand")

  let c3 = @agentic_cli.parse_args(["find", "--name", "auth.verify"])
  assert_eq(c3.command.mcp_tool_name(), "agentic_find")

  let c4 = @agentic_cli.parse_args(["deps", "--def", "def:auth/fn/verify", "--depth", "2"])
  assert_eq(c4.command.mcp_tool_name(), "agentic_deps")

  let c5 = @agentic_cli.parse_args(["dependents", "--def", "def:auth/fn/verify"])
  assert_eq(c5.command.mcp_tool_name(), "agentic_dependents")

  let c6 = @agentic_cli.parse_args(["impact", "--def", "def:auth/fn/verify", "--depth", "4"])
  assert_eq(c6.command.mcp_tool_name(), "agentic_impact")

  let c7 = @agentic_cli.parse_args(["evidence", "--subject", "def:auth/fn/verify"])
  assert_eq(c7.command.mcp_tool_name(), "agentic_evidence")

  let c8 = @agentic_cli.parse_args(["propose", "--base", "rev:aaa", "--plan", "plan.json"])
  assert_eq(c8.command.mcp_tool_name(), "agentic_propose")

  let c9 = @agentic_cli.parse_args(["validate", "--candidate", "cand:sha256:0001"])
  assert_eq(c9.command.mcp_tool_name(), "agentic_validate")

  let c10 = @agentic_cli.parse_args(["status", "--handle", "hnd:val:0001"])
  assert_eq(c10.command.mcp_tool_name(), "agentic_status")

  let c11 = @agentic_cli.parse_args(["commit", "--candidate", "cand:sha256:0001"])
  assert_eq(c11.command.mcp_tool_name(), "agentic_commit")

  let c12 = @agentic_cli.parse_args(["revert", "--revision", "rev:deadbeef"])
  assert_eq(c12.command.mcp_tool_name(), "agentic_revert")

  let c13 = @agentic_cli.parse_args(["publish"])
  assert_eq(c13.command.mcp_tool_name(), "agentic_publish")

  let c14 = @agentic_cli.parse_args(["lock"])
  assert_eq(c14.command.mcp_tool_name(), "agentic_lock")

  let c15 = @agentic_cli.parse_args(["export-ogs", "--out", "graph.ogs.json"])
  assert_eq(c15.command.mcp_tool_name(), "agentic_export_ogs")

  let c16 = @agentic_cli.parse_args(["export-scip", "--out", "index.scip.json"])
  assert_eq(c16.command.mcp_tool_name(), "agentic_export_scip")
}

///|
test "idempotent candidate and validation handle derivation + traceparent propagation" {
  let cid1 = @agentic_cli.derive_candidate_id("rev:abc", "{\"ops\":[]}")
  let cid2 = @agentic_cli.derive_candidate_id("rev:abc", "{\"ops\":[]}")
  assert_eq(cid1, cid2)
  assert_true(cid1.has_prefix("cand:sha256:"))

  let h1 = @agentic_cli.derive_validation_handle(cid1, "cl:sha256:123", "tc:sha256:456")
  let h2 = @agentic_cli.derive_validation_handle(cid1, "cl:sha256:123", "tc:sha256:456")
  assert_eq(h1, h2)
  assert_true(h1.has_prefix("hnd:val:"))

  let rev_cand = @agentic_cli.derive_revert_candidate_id("rev:deadbeef")
  assert_true(rev_cand.has_prefix("cand:revert:"))

  let inv = @agentic_cli.parse_args([
    "validate", "--candidate", cid1, "--traceparent",
    "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01",
  ])
  let (ctx, parent) = inv.start_trace("run1")
  assert_eq(ctx.trace_id, "4bf92f3577b34da6a3ce929d0e0e4736")
  assert_eq(parent, Some("00f067aa0ba902b7"))
  let env = @agentic_cli.wrap_json_envelope("validate", true, ctx, "{\"handle\":\"\{h1}\"}")
  assert_true(env.contains("\"schema\":\"moonbit-agentic-cli/1\""))
  assert_true(env.contains("4bf92f3577b34da6a3ce929d0e0e4736"))
}

///|
test "context build supports --budget alias and leading --repo flag" {
  let inv = @agentic_cli.parse_args([
    "--repo", "/tmp/monorepo", "context", "build", "--task", "test", "--budget", "4000",
  ])
  assert_eq(inv.repo, "/tmp/monorepo")
  assert_eq(
    inv.command,
    @agentic_cli.AgenticCommand::ContextBuild(
      task="test",
      revision="HEAD",
      token_budget=4000,
    ),
  )
}

///|
test "dreamscape sync parses identically with --state-dir before, between, or after subcommand" {
  let sd = "/tmp/selune-cli-state"
  let before = @agentic_cli.parse_args([
    "--state-dir", sd, "dreamscape", "sync", "--workspace", "ws-ecdsa",
    "--cell-id", "cell-04", "--wave", "w1", "--status", "passed", "--artifact",
    "libs/cli/cli.mbt", "--receipt", "sha256:cafe", "--timestamp",
    "1700000000000", "--summary", "done", "--hydrate",
  ])
  let between = @agentic_cli.parse_args([
    "dreamscape", "--state-dir=" + sd, "sync", "--workspace", "ws-ecdsa",
    "--cell-id", "cell-04", "--wave", "w1", "--status", "passed", "--artifact",
    "libs/cli/cli.mbt", "--receipt", "sha256:cafe", "--timestamp",
    "1700000000000", "--summary", "done", "--hydrate",
  ])
  let after = @agentic_cli.parse_args([
    "dreamscape", "sync", "--workspace", "ws-ecdsa", "--cell-id", "cell-04",
    "--wave", "w1", "--status", "passed", "--artifact", "libs/cli/cli.mbt",
    "--receipt", "sha256:cafe", "--timestamp", "1700000000000", "--summary",
    "done", "--state-dir", sd, "--hydrate",
  ])
  let alias_cmd = @agentic_cli.parse_args([
    "--state-dir=" + sd, "dreamscape-sync", "--workspace", "ws-ecdsa",
    "--cell", "cell-04", "--wave", "w1", "--status", "passed", "--artifact",
    "libs/cli/cli.mbt", "--receipt", "sha256:cafe", "--timestamp",
    "1700000000000", "--summary", "done", "--hydrate",
  ])
  assert_eq(before, after)
  assert_eq(between, after)
  assert_eq(alias_cmd, after)
  assert_eq(after.command.command_name(), "dreamscape.sync")
  assert_eq(after.command.mcp_tool_name(), "agentic_dreamscape_sync")
}
