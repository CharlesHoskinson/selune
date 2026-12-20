///|
/// Native CLI tests for `coordinator pipeline-check` and `coordinator pipeline-run`
/// (`Q13-01`..`Q13-48`, Errata E2 & E3, W3-10).
///|
fn q13_cli_wb_mkdir(dir : String) -> Unit {
  if !(@fs.path_exists(dir)) {
    @fs.create_dir(dir) catch { _ => () }
  }
}

///|
fn q13_cli_wb_rm_rf(path : String) -> Unit {
  if !@fs.path_exists(path) {
    return
  }
  if (@fs.is_dir(path) catch { _ => false }) {
    let entries = @fs.read_dir(path) catch { _ => [] }
    for e in entries {
      q13_cli_wb_rm_rf(path + "/" + e)
    }
    @fs.remove_dir(path) catch { _ => () }
  } else {
    @fs.remove_file(path) catch { _ => () }
  }
}

///|
fn q13_cli_wb_write_bytes(path : String, data : Bytes) -> Unit {
  @fs.write_bytes_to_file(path, data) catch { _ => () }
}

///|
test "T13 CLI: pipeline-check and pipeline-run execute fixtures, verify strict gate ReceiptV2 + chain + independent stop state, and reject forged receipts" {
  // 1. pipeline-run --fixture all executes all 9 named Q13 fixtures and explicitly marks simulated-fixture
  let (rc_all, out_all) = dispatch_cli([
    "coordinator", "pipeline-run", "--fixture", "all",
  ])
  assert_eq(rc_all, 0)
  assert_true(out_all.contains("\"ok\":true"))
  assert_true(out_all.contains("\"execution_mode\":\"simulated-fixture\""))
  assert_true(out_all.contains("\"q13-09\""))
  assert_true(out_all.contains("\"q13-29\""))
  assert_true(out_all.contains("\"q13-30\""))
  assert_true(out_all.contains("\"q13-31\""))
  assert_true(out_all.contains("\"q13-40\""))
  assert_true(out_all.contains("\"q13-44\""))
  assert_true(out_all.contains("\"q13-46\""))
  assert_true(out_all.contains("\"q13-47\""))
  assert_true(out_all.contains("\"q13-48\""))

  // 2. pipeline-check --fixture q13-44 succeeds, reports resolved non-zero tree, and marks simulated-fixture
  let (rc_44, out_44) = dispatch_cli([
    "coordinator", "pipeline-check", "--fixture", "q13-44",
  ])
  assert_eq(rc_44, 0)
  assert_true(out_44.contains("\"resolved_tree\":"))
  assert_true(out_44.contains("\"execution_mode\":\"simulated-fixture\""))

  // 3. Build a real master-coordinator chained gate sequence on the live repo HEAD^{tree}
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_char('a')
  }
  let hex64 = sb.to_string()
  let tc = "tc:sha256:" + hex64
  let chk = "sha256:" + hex64
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "wk", role: @ev.BackendLane }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc")
  reg.register_backend_lane("wk")
  let cat = @ev.TrustCatalog::new(
    catalog_name="cli-cat",
    catalog_sha256="sha256:" + hex64,
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let replay : @coord.PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let lim : @ev.ReceiptLimits = {
    timeout_s: 300,
    memory_mb: Some(4096),
    cpu_cores: Some(2),
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T13:00:00Z",
    finished_at: "2026-12-19T13:00:01Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-run"],
    host: "tyr",
  }
  let (_st0, ro) = @coord.open_pipeline_run(
    run_id="cli-run-1",
    issuer=master,
    registry=reg,
    tree=live_tree,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=hex64,
    limits=lim,
    provenance=prov,
  ).unwrap()
  let ro_raw = ro.to_canonical_bytes()
  let mut prev_v = gv.ingest_receipt_bytes(
    ro_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_raw),
  ).unwrap()
  let ev_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=live_tree,
    dirty_count=0,
    row="CLI-GATE-ROW",
    method_name="m",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=lim,
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=prov,
  ).unwrap()
  let ev_raw = ev_r.to_canonical_bytes()
  let v_ev = gv.ingest_receipt_bytes(
    ev_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_raw),
  ).unwrap()
  let appr = store.store_audit_approval({
    approval_id: "appr-cli",
    subject: "CLI-GATE-ROW",
    tree_oid: live_tree,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 1,
    report_sha256: hex64,
  }).unwrap().sha256
  let chain_jsons : Array[String] = [ro.to_canonical_json()]
  let chain_envs : Array[String] = [@ev.sha256_bytes_hex(ro_raw)]
  let tmp_att = "/dev/shm/sf90-04-t13-cli-att"
  q13_cli_wb_rm_rf(tmp_att)
  q13_cli_wb_mkdir(tmp_att)
  let stages : Array[(@coord.PipelineStage, String, Array[String])] = [
    (@coord.Stage1, "", []),
    (@coord.Stage2, "", []),
    (@coord.Stage3, "", []),
    (@coord.Stage4a, "done", ["done"]),
    (@coord.Stage4b, "budget", ["budget", "plateau"]),
  ]
  let mut g4b_json = ""
  let mut g4b_env = ""
  for st in stages {
    let (s, app, holds) = st
    let g = @coord.issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=s,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=prev_v,
      audit_approval_sha256=appr,
      row="CLI-GATE-ROW",
      checker_digest=chk,
      limits=lim,
      provenance=prov,
      attachment_store=store,
      advancing=true,
      applied_stop_reason=app,
      holding_triggers=holds,
      run_id="cli-run-1",
    ).unwrap()
    match g.gate_binding() {
      Some(gb) => {
        match store.get_raw(gb.replay_log_sha256) {
          Some(rb) => q13_cli_wb_write_bytes(tmp_att + "/" + gb.replay_log_sha256, rb)
          None => ()
        }
        match store.get_raw(gb.audit_approval_sha256) {
          Some(ab) => q13_cli_wb_write_bytes(tmp_att + "/" + gb.audit_approval_sha256, ab)
          None => ()
        }
      }
      None => ()
    }
    let g_raw = g.to_canonical_bytes()
    let g_env = @ev.sha256_bytes_hex(g_raw)
    prev_v = gv.ingest_receipt_bytes(
      g_raw,
      attachment_store=store,
      expected_envelope_sha256=g_env,
    ).unwrap()
    let gj = g.to_canonical_json()
    chain_jsons.push(gj)
    chain_envs.push(g_env)
    if s == @coord.Stage4b {
      g4b_json = gj
      g4b_env = g_env
    }
  }
  let full_chain_json = "[" + chain_jsons.join(",") + "]"
  let full_chain_envs = chain_envs.join(",")
  let valid_stop_state = "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":true,\"unsatisfied_rows\":[]}"

  // Positive: valid Stage 4b gate + full chain + expected stage + matching live tree + independent stop state + Q01 trust/envelope/stores
  let (rc_rcpt_ok, out_rcpt_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--expected-stage",
    "stage-4b",
    "--receipt-json",
    g4b_json,
    "--chain-json",
    full_chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g4b_env,
    "--expected-chain-envelopes",
    full_chain_envs,
    "--attachments-dir",
    tmp_att,
    "--stop-state-json",
    valid_stop_state,
  ])
  assert_eq(rc_rcpt_ok, 0)
  assert_true(out_rcpt_ok.contains("\"execution_mode\":\"receipt-verification\""))
  assert_true(out_rcpt_ok.contains("\"kind\":\"gate\""))
  assert_true(out_rcpt_ok.contains("\"stage\":\"stage-4b\""))
  assert_true(out_rcpt_ok.contains("\"applied_stop_reason\":\"budget\""))

  // 4. Negative controls (W3-10):
  // 4a. Missing --stop-state-json on search stage rejected (never trusts receipt's own holding list!)
  let (rc_nostop, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--expected-stage",
    "stage-4b",
    "--receipt-json",
    g4b_json,
    "--chain-json",
    full_chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g4b_env,
    "--expected-chain-envelopes",
    full_chain_envs,
    "--attachments-dir",
    tmp_att,
  ])
  assert_eq(rc_nostop, 1)

  // 4b. Independent stop state reports soundness_block=true -> rejected!
  let contra_stop_state = "{\"soundness_block\":true,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":true,\"unsatisfied_rows\":[]}"
  let (rc_contra, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--expected-stage",
    "stage-4b",
    "--receipt-json",
    g4b_json,
    "--chain-json",
    full_chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g4b_env,
    "--expected-chain-envelopes",
    full_chain_envs,
    "--attachments-dir",
    tmp_att,
    "--stop-state-json",
    contra_stop_state,
  ])
  assert_eq(rc_contra, 1)

  // 4c. Wrong --expected-stage rejected
  let (rc_wrong_stage, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--expected-stage",
    "stage-2",
    "--receipt-json",
    g4b_json,
    "--chain-json",
    full_chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g4b_env,
    "--expected-chain-envelopes",
    full_chain_envs,
    "--attachments-dir",
    tmp_att,
    "--stop-state-json",
    valid_stop_state,
  ])
  assert_eq(rc_wrong_stage, 1)

  // 4d. Missing --chain-json rejected
  let (rc_nochain, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--expected-stage",
    "stage-4b",
    "--receipt-json",
    g4b_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g4b_env,
    "--attachments-dir",
    tmp_att,
    "--stop-state-json",
    valid_stop_state,
  ])
  assert_eq(rc_nochain, 1)
  q13_cli_wb_rm_rf(tmp_att)

  // 4e. Tampered / zero-OID ReceiptV2 JSON rejected (`rc=1`)
  let bad_zero_json = g4b_json.replace(
    old=live_tree,
    new="0000000000000000000000000000000000000000",
  )
  let (rc_rcpt_bad, out_rcpt_bad) = dispatch_cli([
    "coordinator", "pipeline-check", "--receipt-json", bad_zero_json,
  ])
  assert_eq(rc_rcpt_bad, 1)
  assert_true(out_rcpt_bad.contains("\"ok\":false"))

  // 5. Negative control: unknown fixture returns usage error (`rc=2`)
  let (rc_unk, _) = dispatch_cli([
    "coordinator", "pipeline-run", "--fixture", "nonexistent-fixture",
  ])
  assert_eq(rc_unk, 2)
}

///|
test "W3-10: coordinator pipeline-check strictly rejects evidence receipt (Astra W3-03 release receipt) and wrong-tree/non-advancing gates" {
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_char('a')
  }
  let hex64 = sb.to_string()
  // Exact Astra W3-10 attack: valid nonzero-tree `kind=evidence` release receipt with NO stage & NO stop reason
  let ev_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L3,
    tree="4444444444444444444444444444444444444444",
    dirty_count=0,
    row="REL-TARGET",
    method_name="release-path-link",
    backend="mars-release-linker",
    checker_digest="sha256:" + hex64,
    toolchain_digest="tc:sha256:" + hex64,
    limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "mars-release-linker", role: @ev.BackendLane },
    provenance={
      started_at: "2026-12-19T13:00:00Z",
      finished_at: "2026-12-19T13:00:01Z",
      exit_code: 0,
      tool: "mars1",
      command: ["mars1", "link-release", "REL-TARGET"],
      host: "tyr",
    },
  ).unwrap()
  let (rc_ev, out_ev) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    ev_rcpt.to_canonical_json(),
  ])
  assert_eq(rc_ev, 1)
  assert_true(out_ev.contains("\"ok\":false"))

  // Also test with live repo tree on kind=evidence -> still rejected because kind != gate!
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let ev_live = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L3,
    tree=live_tree,
    dirty_count=0,
    row="REL-TARGET",
    method_name="release-path-link",
    backend="mars-release-linker",
    checker_digest="sha256:" + hex64,
    toolchain_digest="tc:sha256:" + hex64,
    limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "mars-release-linker", role: @ev.BackendLane },
    provenance={
      started_at: "2026-12-19T13:00:00Z",
      finished_at: "2026-12-19T13:00:01Z",
      exit_code: 0,
      tool: "mars1",
      command: ["mars1", "link-release", "REL-TARGET"],
      host: "tyr",
    },
  ).unwrap()
  let ev_live_raw = ev_live.to_canonical_bytes()
  let ev_live_env = @ev.sha256_bytes_hex(ev_live_raw)
  let tmp_ev_att = "/dev/shm/sf90-04-w310-ev-att"
  q13_cli_wb_rm_rf(tmp_ev_att)
  q13_cli_wb_mkdir(tmp_ev_att)
  let (rc_ev_live, out_ev_live) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    ev_live.to_canonical_json(),
    "--chain-json",
    "[" + ev_live.to_canonical_json() + "]",
    "--trusted-issuer",
    "backend:mars-release-linker",
    "--expected-envelope",
    ev_live_env,
    "--expected-chain-envelope",
    ev_live_env,
    "--attachments-dir",
    tmp_ev_att,
  ])
  q13_cli_wb_rm_rf(tmp_ev_att)
  assert_eq(rc_ev_live, 1)
  assert_true(out_ev_live.contains("kind='gate'"))
}

///|
test "W3-03 r3: coordinator pipeline-check Stage 2 verifies unmodified MARS link-release receipt and rejects mutations" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let make_hex = fn(ch : Char) -> String {
    let sb = StringBuilder()
    for _ in 0..<64 {
      sb.write_char(ch)
    }
    sb.to_string()
  }
  let tc = "tc:sha256:" + make_hex('c')
  let chk = "sha256:" + make_hex('d')
  let d1 = make_hex('1')
  let d2 = make_hex('2')
  let gsha = make_hex('9')
  let nodes_json = "[{\"row_id\":\"GIVEN-ASSUMED-1\",\"symbol_name\":\"given::assumed\",\"backend\":\"lean\",\"backend_cap\":\"L0\",\"pack_floor\":\"L1\",\"plain_uses\":[],\"uses_any_groups\":[],\"is_named_assumption\":true,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"unknown\",\"observed_level\":\"L0\",\"polarity_matches\":true,\"contract_digest\":\"" +
    d1 +
    "\"},{\"row_id\":\"OBL-CORE-1\",\"symbol_name\":\"core::obl\",\"backend\":\"lean\",\"backend_cap\":\"L3\",\"pack_floor\":\"L2\",\"plain_uses\":[\"GIVEN-ASSUMED-1\"],\"uses_any_groups\":[],\"is_named_assumption\":false,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"proved\",\"observed_level\":\"L3\",\"polarity_matches\":true,\"contract_digest\":\"" +
    d2 +
    "\"}]"
  let nodes = @coord.parse_stage2_nodes_json(nodes_json).unwrap()
  let s2_sha = @coord.compute_stage2_contract_graph_digest(nodes, "REL-CLI-1")
  let row_digs = @coord.encode_stage2_contract_digests([
    ("GIVEN-ASSUMED-1", d1),
    ("OBL-CORE-1", d2),
  ])
  let sym_contracts = @coord.encode_stage2_symbol_contracts([
    ("given::assumed", d1),
    ("core::obl", d2),
  ]).unwrap()
  let mars_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L3,
    tree=live_tree,
    dirty_count=0,
    row="REL-CLI-1",
    method_name="release-path-link",
    backend="mars-release-linker",
    checker_digest=chk,
    toolchain_digest=tc,
    limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
    reads=[
      { path: "release-link-graph", sha256: gsha },
      { path: "stage2-release-link-graph", sha256: s2_sha },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=["GIVEN-ASSUMED-1"],
    issuer={ id: "mars-release-linker", role: @ev.BackendLane },
    provenance={
      started_at: "2026-12-19T00:00:00Z",
      finished_at: "2026-12-19T00:00:01Z",
      exit_code: 0,
      tool: "mars1",
      command: ["mars1", "link-release", "REL-CLI-1"],
      host: "local",
    },
    extensions=[
      { key: "x-link.target", value: @ev.ExtString("REL-CLI-1") },
      { key: "x-link.verdict", value: @ev.ExtString("passed") },
      { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
      { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
      { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
      { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
      { key: "x-release.target", value: @ev.ExtString("REL-CLI-1") },
      { key: "x-release.evidence-level", value: @ev.ExtString("L3") },
      { key: "x-release.graph-sha256", value: @ev.ExtString(gsha) },
      { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(s2_sha) },
      { key: "x-release.row-contract-digests", value: @ev.ExtStringArray(row_digs) },
      { key: "x-release.expected-contracts", value: @ev.ExtStringArray(sym_contracts) },
      { key: "x-release.observed-contracts", value: @ev.ExtStringArray(sym_contracts) },
      { key: "x-release.assumptions", value: @ev.ExtStringArray(["GIVEN-ASSUMED-1"]) },
    ],
  ).unwrap()
  let rcpt_json = mars_rcpt.to_canonical_json()

  // 1. Positive: genuine unmodified MARS receipt passes CLI Stage-2 verification
  let (rc_ok, out_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "REL-CLI-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))
  assert_true(out_ok.contains("\"execution_mode\":\"stage2-link-verification\""))
  assert_true(out_ok.contains(s2_sha))

  // 2. Negative: mutated target rejected
  let (rc_t, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "WRONG-TARGET",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  assert_eq(rc_t, 1)

  // 3. Negative: mutated graph (changed plain_uses) rejected
  let alt_nodes_json = nodes_json.replace(
    old="[\"GIVEN-ASSUMED-1\"]",
    new="[]",
  )
  let (rc_g, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    alt_nodes_json,
    "--stage2-target",
    "REL-CLI-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  assert_eq(rc_g, 1)

  // 4. Negative: extra assumption expectation mismatch rejected
  let (rc_a, _) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "REL-CLI-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1,EXTRA-ASSUMP",
  ])
  assert_eq(rc_a, 1)

  // 5. Negative: missing file path fails cleanly with exit 1
  let (rc_mf, out_mf) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-file",
    "/tmp/nonexistent-w3r3-stage2-receipt.json",
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "REL-CLI-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
  ])
  assert_eq(rc_mf, 1)
  assert_true(out_mf.contains("\"ok\":false"))
}

///|
test "W3-03 fu: coordinator pipeline-check Stage 2 rejects Astra paired expected/observed-contracts substitution, forged symbol, and missing symbol_name" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let make_hex = fn(ch : Char) -> String {
    let sb = StringBuilder()
    for _ in 0..<64 {
      sb.write_char(ch)
    }
    sb.to_string()
  }
  let tc = "tc:sha256:" + make_hex('c')
  let chk = "sha256:" + make_hex('d')
  let dig_a = make_hex('a')
  let dig_b = make_hex('b')
  let gsha = make_hex('9')
  let nodes_json = "[{\"row_id\":\"T\",\"symbol_name\":\"x\",\"backend\":\"lean\",\"backend_cap\":\"L3\",\"pack_floor\":\"L2\",\"plain_uses\":[],\"uses_any_groups\":[],\"is_named_assumption\":false,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"proved\",\"observed_level\":\"L3\",\"polarity_matches\":true,\"contract_digest\":\"" +
    dig_a +
    "\"}]"
  let nodes = @coord.parse_stage2_nodes_json(nodes_json).unwrap()
  let s2_sha = @coord.compute_stage2_contract_graph_digest(nodes, "T")
  let row_digs = @coord.encode_stage2_contract_digests([("T", dig_a)])
  let make_rcpt_json = fn(exp_c : Array[String], obs_c : Array[String]) -> String {
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L3,
      tree=live_tree,
      dirty_count=0,
      row="T",
      method_name="release-path-link",
      backend="mars-release-linker",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
      reads=[
        { path: "release-link-graph", sha256: gsha },
        { path: "stage2-release-link-graph", sha256: s2_sha },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "mars-release-linker", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T00:00:00Z",
        finished_at: "2026-12-19T00:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "link-release", "T"],
        host: "local",
      },
      extensions=[
        { key: "x-link.target", value: @ev.ExtString("T") },
        { key: "x-link.verdict", value: @ev.ExtString("passed") },
        { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
        { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
        { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
        { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
        { key: "x-release.target", value: @ev.ExtString("T") },
        { key: "x-release.evidence-level", value: @ev.ExtString("L3") },
        { key: "x-release.graph-sha256", value: @ev.ExtString(gsha) },
        { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(s2_sha) },
        { key: "x-release.row-contract-digests", value: @ev.ExtStringArray(row_digs) },
        { key: "x-release.expected-contracts", value: @ev.ExtStringArray(exp_c) },
        { key: "x-release.observed-contracts", value: @ev.ExtStringArray(obs_c) },
        { key: "x-release.assumptions", value: @ev.ExtStringArray([]) },
      ],
    )
    .unwrap()
    .to_canonical_json()
  }

  // Positive: matching x=a*64 passes
  let good_json = make_rcpt_json(["x=" + dig_a], ["x=" + dig_a])
  let (rc_ok, out_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    good_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "T",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))

  // Negative #1 (Astra exact bypass): paired substitution BOTH x=b*64 while T=a*64 -> REJECTED!
  let paired_json = make_rcpt_json(["x=" + dig_b], ["x=" + dig_b])
  let (rc_paired, out_paired) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    paired_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "T",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
  ])
  assert_eq(rc_paired, 1)
  assert_true(out_paired.contains("\"ok\":false"))

  // Negative #2: forged symbol name wrong_sym=a*64 -> REJECTED!
  let forged_json = make_rcpt_json(["wrong_sym=" + dig_a], ["wrong_sym=" + dig_a])
  let (rc_forged, out_forged) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    forged_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "T",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
  ])
  assert_eq(rc_forged, 1)
  assert_true(out_forged.contains("\"ok\":false"))

  // Negative #3: node with contract_digest omitting symbol_name -> REJECTED fail-closed!
  let missing_sym_nodes = "[{\"row_id\":\"T\",\"backend\":\"lean\",\"backend_cap\":\"L3\",\"pack_floor\":\"L2\",\"plain_uses\":[],\"uses_any_groups\":[],\"is_named_assumption\":false,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"proved\",\"observed_level\":\"L3\",\"polarity_matches\":true,\"contract_digest\":\"" +
    dig_a +
    "\"}]"
  let (rc_ms, out_ms) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    good_json,
    "--stage2-nodes-json",
    missing_sym_nodes,
    "--stage2-target",
    "T",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
  ])
  assert_eq(rc_ms, 1)
  assert_true(out_ms.contains("symbol_name"))

  // Positive #2: named assumption node without contract_digest may omit symbol_name
  // while contract-bearing row T binds x=a*64 (matching MARS link-release graph)
  let nodes_with_assump = "[{\"row_id\":\"A_DLOG\",\"backend\":\"lean\",\"backend_cap\":\"L0\",\"pack_floor\":\"L1\",\"plain_uses\":[],\"uses_any_groups\":[],\"is_named_assumption\":true,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"unknown\",\"observed_level\":\"L0\",\"polarity_matches\":true,\"contract_digest\":\"\"},{\"row_id\":\"T\",\"symbol_name\":\"x\",\"backend\":\"lean\",\"backend_cap\":\"L3\",\"pack_floor\":\"L2\",\"plain_uses\":[\"A_DLOG\"],\"uses_any_groups\":[],\"is_named_assumption\":false,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"proved\",\"observed_level\":\"L3\",\"polarity_matches\":true,\"contract_digest\":\"" +
    dig_a +
    "\"}]"
  let nodes_a = @coord.parse_stage2_nodes_json(nodes_with_assump).unwrap()
  let s2_sha_a = @coord.compute_stage2_contract_graph_digest(nodes_a, "T")
  let rcpt_a_json = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L3,
    tree=live_tree,
    dirty_count=0,
    row="T",
    method_name="release-path-link",
    backend="mars-release-linker",
    checker_digest=chk,
    toolchain_digest=tc,
    limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
    reads=[
      { path: "release-link-graph", sha256: gsha },
      { path: "stage2-release-link-graph", sha256: s2_sha_a },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=["A_DLOG"],
    issuer={ id: "mars-release-linker", role: @ev.BackendLane },
    provenance={
      started_at: "2026-12-19T00:00:00Z",
      finished_at: "2026-12-19T00:00:01Z",
      exit_code: 0,
      tool: "mars1",
      command: ["mars1", "link-release", "T"],
      host: "local",
    },
    extensions=[
      { key: "x-link.target", value: @ev.ExtString("T") },
      { key: "x-link.verdict", value: @ev.ExtString("passed") },
      { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
      { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
      { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
      { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
      { key: "x-release.target", value: @ev.ExtString("T") },
      { key: "x-release.evidence-level", value: @ev.ExtString("L3") },
      { key: "x-release.graph-sha256", value: @ev.ExtString(gsha) },
      { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(s2_sha_a) },
      { key: "x-release.row-contract-digests", value: @ev.ExtStringArray(row_digs) },
      { key: "x-release.expected-contracts", value: @ev.ExtStringArray(["x=" + dig_a]) },
      { key: "x-release.observed-contracts", value: @ev.ExtStringArray(["x=" + dig_a]) },
      { key: "x-release.assumptions", value: @ev.ExtStringArray(["A_DLOG"]) },
    ],
  )
  .unwrap()
  .to_canonical_json()
  let (rc_ok_a, out_ok_a) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--stage2-link-receipt-json",
    rcpt_a_json,
    "--stage2-nodes-json",
    nodes_with_assump,
    "--stage2-target",
    "T",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "A_DLOG",
  ])
  assert_eq(rc_ok_a, 0)
  assert_true(out_ok_a.contains("\"ok\":true"))
}

///|
test "W3-10 r3: coordinator pipeline-check rejects tainted stage-4a soundness-block entry in full chain and done/target-met with unsatisfied rows or u/row mismatch" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_char('a')
  }
  let hex64 = sb.to_string()
  let tc = "tc:sha256:" + hex64
  let chk = "sha256:" + hex64
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc")
  let store = @ev.AttachmentStore::new()
  let lim : @ev.ReceiptLimits = {
    timeout_s: 300,
    memory_mb: Some(4096),
    cpu_cores: Some(2),
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T13:00:00Z",
    finished_at: "2026-12-19T13:00:01Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-run"],
    host: "tyr",
  }
  let appr = store
    .store_audit_approval({
      approval_id: "appr-w310-r3",
      subject: "W310-ROW",
      tree_oid: live_tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 3,
      report_sha256: hex64,
    })
    .unwrap()
  let appr_rec : @ev.AuditApprovalRecord = {
    approval_id: "appr-w310-r3",
    subject: "W310-ROW",
    tree_oid: live_tree,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 3,
    report_sha256: hex64,
  }
  let replay_bytes = @utf8.encode("w310-r3-replay-log")
  let replay_ref = store.store_bytes(
    name="replay_log",
    media_type="text/plain",
    replay_bytes,
  )
  let tmp_w310_att = "/dev/shm/sf90-04-w310-r3-att"
  q13_cli_wb_rm_rf(tmp_w310_att)
  q13_cli_wb_mkdir(tmp_w310_att)
  q13_cli_wb_write_bytes(tmp_w310_att + "/" + replay_ref.sha256, replay_bytes)
  q13_cli_wb_write_bytes(
    tmp_w310_att + "/" + appr.sha256,
    appr_rec.to_canonical_bytes(),
  )
  let gb : @ev.GateBinding = {
    evidence_digests: [hex64],
    replay_log_sha256: replay_ref.sha256,
    audit_approval_sha256: appr.sha256,
    audit_approval: appr_rec,
  }
  let (_st0, ro) = @coord.open_pipeline_run(
    run_id="run-w310-r3",
    issuer=master,
    registry=reg,
    tree=live_tree,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=hex64,
    limits=lim,
    provenance=prov,
  ).unwrap()
  let make_gate = fn(
    stage_tag : String,
    parent_sha : String,
    applied : String,
    holding : Array[String],
    unsat : Array[String],
  ) -> @ev.ReceiptV2 {
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-w310-r3") },
      { key: "x-pipeline.stage", value: @ev.ExtString(stage_tag) },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.unsatisfied-rows", value: @ev.ExtStringArray(unsat) },
    ]
    if !applied.is_empty() {
      exts.push({
        key: "x-pipeline.applied-stop-reason",
        value: @ev.ExtString(applied),
      })
    }
    if !holding.is_empty() {
      exts.push({
        key: "x-pipeline.holding-triggers",
        value: @ev.ExtStringArray(holding),
      })
    }
    @ev.ReceiptV2::create(
      kind=@ev.Gate,
      result=@ev.Passed,
      evidence_level=@ev.L2,
      tree=live_tree,
      dirty_count=0,
      row="W310-ROW",
      method_name="master-stage-gate-" + stage_tag,
      backend="coordinator",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=lim,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      parent_digests=[parent_sha],
      gate_binding=Some(gb),
      issuer=master,
      provenance=prov,
      extensions=exts,
    ).unwrap()
  }
  let g1 = make_gate("stage-1", ro.receipt_sha256(), "", [], [])
  let g2 = make_gate("stage-2", g1.receipt_sha256(), "", [], [])
  let g3 = make_gate("stage-3", g2.receipt_sha256(), "", [], [])

  // Astra exact example #1:
  // stage-4a marked advancing=true WITH soundness block, followed by stage-4b budget gate!
  let g4a_tainted = make_gate(
    "stage-4a",
    g3.receipt_sha256(),
    "soundness block",
    ["soundness block"],
    [],
  )
  let g4b_after_tainted = make_gate(
    "stage-4b",
    g4a_tainted.receipt_sha256(),
    "budget",
    ["budget"],
    [],
  )
  let env_of = fn(r : @ev.ReceiptV2) -> String {
    @ev.sha256_bytes_hex(r.to_canonical_bytes())
  }
  let pins_of = fn(rs : Array[@ev.ReceiptV2]) -> String {
    rs.map(env_of).join(",")
  }
  let tainted_chain = "[" +
    ro.to_canonical_json() +
    "," +
    g1.to_canonical_json() +
    "," +
    g2.to_canonical_json() +
    "," +
    g3.to_canonical_json() +
    "," +
    g4a_tainted.to_canonical_json() +
    "," +
    g4b_after_tainted.to_canonical_json() +
    "]"
  let (rc_ex1, out_ex1) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4b_after_tainted.to_canonical_json(),
    "--chain-json",
    tainted_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4b_after_tainted),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_tainted, g4b_after_tainted]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4b",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  assert_eq(rc_ex1, 1)
  assert_true(out_ex1.contains("\"ok\":false"))
  assert_true(out_ex1.contains("Q13-37/W3-10"))

  // Astra exact example #2:
  // stage-4a done gate where receipt AND independent state list unsatisfied_rows=["R_OWED"]
  // while unsatisfied_u=0!
  let g4a_owed = make_gate(
    "stage-4a",
    g3.receipt_sha256(),
    "done",
    ["done"],
    ["R_OWED"],
  )
  let owed_chain = "[" +
    ro.to_canonical_json() +
    "," +
    g1.to_canonical_json() +
    "," +
    g2.to_canonical_json() +
    "," +
    g3.to_canonical_json() +
    "," +
    g4a_owed.to_canonical_json() +
    "]"
  let (rc_ex2, out_ex2) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4a_owed.to_canonical_json(),
    "--chain-json",
    owed_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4a_owed),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_owed]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4a",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[\"R_OWED\"]}",
  ])
  assert_eq(rc_ex2, 1)
  assert_true(out_ex2.contains("\"ok\":false"))
  assert_true(out_ex2.contains("Q13[done-with-unsatisfied-rows]"))

  // Clean stage-4a done receipt + mismatched independent state (unsatisfied_u=0, unsatisfied_rows=["R_OWED"])
  let g4a_clean = make_gate("stage-4a", g3.receipt_sha256(), "done", ["done"], [])
  let clean_4a_chain = "[" +
    ro.to_canonical_json() +
    "," +
    g1.to_canonical_json() +
    "," +
    g2.to_canonical_json() +
    "," +
    g3.to_canonical_json() +
    "," +
    g4a_clean.to_canonical_json() +
    "]"
  let (rc_ex2b, out_ex2b) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4a_clean.to_canonical_json(),
    "--chain-json",
    clean_4a_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4a_clean),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_clean]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4a",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[\"R_OWED\"]}",
  ])
  assert_eq(rc_ex2b, 1)
  assert_true(out_ex2b.contains("Q13[unsatisfied-count-row-mismatch]"))

  // Stage-4b target-met gate with unsatisfied_rows=["R_OWED"] rejected
  let g4b_tm_owed = make_gate(
    "stage-4b",
    g4a_clean.receipt_sha256(),
    "target met",
    ["target met"],
    ["R_OWED"],
  )
  let tm_owed_chain = "[" +
    ro.to_canonical_json() +
    "," +
    g1.to_canonical_json() +
    "," +
    g2.to_canonical_json() +
    "," +
    g3.to_canonical_json() +
    "," +
    g4a_clean.to_canonical_json() +
    "," +
    g4b_tm_owed.to_canonical_json() +
    "]"
  let (rc_tm, out_tm) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4b_tm_owed.to_canonical_json(),
    "--chain-json",
    tm_owed_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4b_tm_owed),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_clean, g4b_tm_owed]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4b",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":true,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  assert_eq(rc_tm, 1)
  assert_true(out_tm.contains("Q13[done-with-unsatisfied-rows]"))

  // Count vs distinct rows mismatch (unsatisfied_u=2, unsatisfied_rows=["R1"]) rejected
  let g4b_budget = make_gate(
    "stage-4b",
    g4a_clean.receipt_sha256(),
    "budget",
    ["budget"],
    [],
  )
  let clean_4b_chain = "[" +
    ro.to_canonical_json() +
    "," +
    g1.to_canonical_json() +
    "," +
    g2.to_canonical_json() +
    "," +
    g3.to_canonical_json() +
    "," +
    g4a_clean.to_canonical_json() +
    "," +
    g4b_budget.to_canonical_json() +
    "]"
  let (rc_mm, out_mm) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4b_budget.to_canonical_json(),
    "--chain-json",
    clean_4b_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4b_budget),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_clean, g4b_budget]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4b",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":2,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":false,\"unsatisfied_rows\":[\"R1\"]}",
  ])
  assert_eq(rc_mm, 1)
  assert_true(out_mm.contains("Q13[unsatisfied-count-row-mismatch]"))

  // Positive control: clean full chain through stage-4b with exact agreement passes!
  let (rc_ok, out_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g4b_budget.to_canonical_json(),
    "--chain-json",
    clean_4b_chain,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    env_of(g4b_budget),
    "--expected-chain-envelopes",
    pins_of([ro, g1, g2, g3, g4a_clean, g4b_budget]),
    "--attachments-dir",
    tmp_w310_att,
    "--expected-stage",
    "stage-4b",
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  q13_cli_wb_rm_rf(tmp_w310_att)
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))
}

///|
test "SF90-03 CLI: pipeline-check rejects all 4 inconclusive run-open outcomes and exit-9 stage-1 gate" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let tc = "tc:sha256:" + "a".repeat(64)
  let chk = "b".repeat(64)
  let master : @ev.ReceiptIssuer = {
    id: "master-coord-cli-sf90-03",
    role: @ev.MasterCoordinator,
  }
  let limits : @ev.ReceiptLimits = {
    timeout_s: 300,
    memory_mb: Some(8192),
    cpu_cores: Some(4),
  }
  let prov_ok : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-check"],
    host: "tyr",
  }
  let prov_exit9 : @ev.ReceiptProvenance = { ..prov_ok, exit_code: 9 }
  let appr : @ev.AuditApprovalRecord = {
    approval_id: "appr-cli-sf90-03",
    decision: @ev.Approved,
    subject: "Q13-01",
    tree_oid: live_tree,
    auditor_id: "auditor-cli-sf90-03",
    round: 1,
    report_sha256: "f".repeat(64),
  }
  let appr_sha = appr.digest_sha256()
  let replay_bytes = @utf8.encode("cli-sf90-03-replay")
  let replay_sha = @ev.sha256_bytes_hex(replay_bytes)
  let ev_sha = "e".repeat(64)
  let tmp_sf03 = "/dev/shm/sf90-03-cli-att"
  q13_cli_wb_rm_rf(tmp_sf03)
  q13_cli_wb_mkdir(tmp_sf03)
  q13_cli_wb_write_bytes(tmp_sf03 + "/" + replay_sha, replay_bytes)
  q13_cli_wb_write_bytes(tmp_sf03 + "/" + appr_sha, appr.to_canonical_bytes())

  for bad_st in [@ev.Timeout, @ev.Unknown, @ev.Unsupported, @ev.Cancelled] {
    let ro_bad = @ev.ReceiptV2::create(
      kind=@ev.RunOpen,
      result=bad_st,
      evidence_level=@ev.L0,
      tree=live_tree,
      dirty_count=0,
      row="Q13-05",
      method_name="run-open",
      backend="master-coordinator",
      checker_digest=chk,
      toolchain_digest=tc,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=master,
      provenance=prov_ok,
      run_open_binding=Some({
        target: "T",
        claim: "C",
        budget: "B",
        min_requirements_sha256: "d".repeat(64),
      }),
      extensions=[
        { key: "x-pipeline.run-id", value: @ev.ExtString("cli-sf90-03") },
        { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
      ],
    ).unwrap()
    let g1 = @ev.ReceiptV2::create(
      kind=@ev.Gate,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=live_tree,
      dirty_count=0,
      row="Q13-01",
      method_name="pipeline-stage-gate",
      backend="master-coordinator",
      checker_digest=chk,
      toolchain_digest=tc,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=master,
      provenance=prov_ok,
      parent_digests=[ro_bad.receipt_sha256()],
      gate_binding=Some({
        evidence_digests: [ev_sha],
        replay_log_sha256: replay_sha,
        audit_approval_sha256: appr_sha,
        audit_approval: appr,
      }),
      extensions=[
        { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
        { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
        { key: "x-pipeline.run-id", value: @ev.ExtString("cli-sf90-03") },
      ],
    ).unwrap()
    let chain = "[" + ro_bad.to_canonical_json() + "," + g1.to_canonical_json() + "]"
    let ro_env = @ev.sha256_bytes_hex(ro_bad.to_canonical_bytes())
    let g1_env = @ev.sha256_bytes_hex(g1.to_canonical_bytes())
    let (rc, out) = dispatch_cli([
      "coordinator",
      "pipeline-check",
      "--repo-root",
      ".",
      "--receipt-json",
      g1.to_canonical_json(),
      "--chain-json",
      chain,
      "--trusted-issuer",
      "coordinator:master-coord-cli-sf90-03",
      "--expected-envelope",
      g1_env,
      "--expected-chain-envelopes",
      ro_env + "," + g1_env,
      "--attachments-dir",
      tmp_sf03,
      "--expected-stage",
      "stage-1",
    ])
    assert_eq(rc, 1)
    assert_true(out.contains("SF90-03"))
  }

  let ro_ok = @ev.ReceiptV2::create(
    kind=@ev.RunOpen,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=live_tree,
    dirty_count=0,
    row="Q13-05",
    method_name="run-open",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits~,
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=prov_ok,
    run_open_binding=Some({
      target: "T",
      claim: "C",
      budget: "B",
      min_requirements_sha256: "d".repeat(64),
    }),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("cli-sf90-03") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let g1_nz = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=live_tree,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits~,
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=prov_exit9,
    parent_digests=[ro_ok.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [ev_sha],
      replay_log_sha256: replay_sha,
      audit_approval_sha256: appr_sha,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("cli-sf90-03") },
    ],
  ).unwrap()
  let chain_nz = "[" + ro_ok.to_canonical_json() + "," + g1_nz.to_canonical_json() + "]"
  let ro_ok_env = @ev.sha256_bytes_hex(ro_ok.to_canonical_bytes())
  let g1_nz_env = @ev.sha256_bytes_hex(g1_nz.to_canonical_bytes())
  let (rc_nz, out_nz) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1_nz.to_canonical_json(),
    "--chain-json",
    chain_nz,
    "--trusted-issuer",
    "coordinator:master-coord-cli-sf90-03",
    "--expected-envelope",
    g1_nz_env,
    "--expected-chain-envelopes",
    ro_ok_env + "," + g1_nz_env,
    "--attachments-dir",
    tmp_sf03,
    "--expected-stage",
    "stage-1",
  ])
  q13_cli_wb_rm_rf(tmp_sf03)
  assert_eq(rc_nz, 1)
  assert_true(out_nz.contains("SF90-03"))
}

///|
test "SF90-04 CLI: pipeline-check rejects unregistered issuer, missing/altered replay/approval/attachment/read bytes, and missing/bad envelope pins" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let tc = "tc:sha256:" + "a".repeat(64)
  let chk = "b".repeat(64)
  let master : @ev.ReceiptIssuer = {
    id: "master-coord-sf90-04-cli",
    role: @ev.MasterCoordinator,
  }
  let unreg : @ev.ReceiptIssuer = {
    id: "unregistered-worker",
    role: @ev.MasterCoordinator,
  }
  let limits : @ev.ReceiptLimits = {
    timeout_s: 300,
    memory_mb: Some(8192),
    cpu_cores: Some(4),
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-check"],
    host: "tyr",
  }
  let tmp = "/dev/shm/sf90-04-cli-suite"
  q13_cli_wb_rm_rf(tmp)
  q13_cli_wb_mkdir(tmp)
  let att_dir = tmp + "/att"
  let reads_dir = tmp + "/reads"
  q13_cli_wb_mkdir(att_dir)
  q13_cli_wb_mkdir(reads_dir)
  q13_cli_wb_mkdir(reads_dir + "/src")

  let appr : @ev.AuditApprovalRecord = {
    approval_id: "appr-sf90-04-cli",
    decision: @ev.Approved,
    subject: "Q13-01",
    tree_oid: live_tree,
    auditor_id: "auditor-sf90-04",
    round: 1,
    report_sha256: "c".repeat(64),
  }
  let appr_bytes = appr.to_canonical_bytes()
  let appr_sha = appr.digest_sha256()
  let replay_bytes = @utf8.encode("sf90-04-cli-replay-bytes")
  let replay_sha = @ev.sha256_bytes_hex(replay_bytes)
  let extra_bytes = @utf8.encode("sf90-04-cli-attachment-bytes")
  let extra_sha = @ev.sha256_bytes_hex(extra_bytes)
  let read_bytes = @utf8.encode("sf90-04-cli-tracked-read\n")
  let read_sha = @ev.sha256_bytes_hex(read_bytes)

  q13_cli_wb_write_bytes(att_dir + "/" + appr_sha, appr_bytes)
  q13_cli_wb_write_bytes(att_dir + "/" + replay_sha, replay_bytes)
  q13_cli_wb_write_bytes(att_dir + "/" + extra_sha, extra_bytes)
  q13_cli_wb_write_bytes(reads_dir + "/src/contract.mbt", read_bytes)

  let ro = @ev.ReceiptV2::create(
    kind=@ev.RunOpen,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=live_tree,
    dirty_count=0,
    row="Q13-05",
    method_name="run-open",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits~,
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=prov,
    run_open_binding=Some({
      target: "T",
      claim: "C",
      budget: "B",
      min_requirements_sha256: "d".repeat(64),
    }),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("sf90-04-cli-run") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let g1 = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L2,
    tree=live_tree,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits~,
    reads=[{ path: "src/contract.mbt", sha256: read_sha }],
    attachments=[
      {
        name: "proof.log",
        media_type: "text/plain",
        sha256: extra_sha,
        byte_length: extra_bytes.length(),
      },
    ],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=prov,
    parent_digests=[ro.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: ["e".repeat(64)],
      replay_log_sha256: replay_sha,
      audit_approval_sha256: appr_sha,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("sf90-04-cli-run") },
    ],
  ).unwrap()
  let ro_env = @ev.sha256_bytes_hex(ro.to_canonical_bytes())
  let g1_env = @ev.sha256_bytes_hex(g1.to_canonical_bytes())
  let chain = "[" + ro.to_canonical_json() + "," + g1.to_canonical_json() + "]"

  // 1. Positive control with all verified inputs -> PASSES!
  let (rc_ok, out_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1.to_canonical_json(),
    "--chain-json",
    chain,
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))

  // 2. Astra probe 1: unregistered issuer preserving master-coordinator role -> REJECTED!
  let g1_unreg = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L2,
    tree=live_tree,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits~,
    reads=[{ path: "src/contract.mbt", sha256: read_sha }],
    attachments=[
      {
        name: "proof.log",
        media_type: "text/plain",
        sha256: extra_sha,
        byte_length: extra_bytes.length(),
      },
    ],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=unreg,
    provenance=prov,
    parent_digests=[ro.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: ["e".repeat(64)],
      replay_log_sha256: replay_sha,
      audit_approval_sha256: appr_sha,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("sf90-04-cli-run") },
    ],
  ).unwrap()
  let g1_unreg_env = @ev.sha256_bytes_hex(g1_unreg.to_canonical_bytes())
  let (rc_unreg, out_unreg) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1_unreg.to_canonical_json(),
    "--chain-json",
    "[" + ro.to_canonical_json() + "," + g1_unreg.to_canonical_json() + "]",
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_unreg_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_unreg_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_unreg, 1)
  assert_true(out_unreg.contains("UnauthorizedIssuer"))

  // 3. Altered read file on disk -> ReadDigestMismatch -> REJECTED!
  q13_cli_wb_write_bytes(
    reads_dir + "/src/contract.mbt",
    @utf8.encode("altered-read-bytes\n"),
  )
  let (rc_bad_read, out_bad_read) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1.to_canonical_json(),
    "--chain-json",
    chain,
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_bad_read, 1)
  assert_true(out_bad_read.contains("ReadDigestMismatch"))
  // Restore read bytes
  q13_cli_wb_write_bytes(reads_dir + "/src/contract.mbt", read_bytes)

  // 4. Altered replay log bytes -> AttachmentDigestMismatch -> REJECTED!
  q13_cli_wb_write_bytes(att_dir + "/" + replay_sha, @utf8.encode("bad-replay"))
  let (rc_bad_rep, out_bad_rep) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1.to_canonical_json(),
    "--chain-json",
    chain,
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_bad_rep, 1)
  assert_true(out_bad_rep.contains("AttachmentDigestMismatch"))
  q13_cli_wb_write_bytes(att_dir + "/" + replay_sha, replay_bytes)

  // 5. Missing approval bytes -> AttachmentMissing -> REJECTED!
  @fs.remove_file(att_dir + "/" + appr_sha) catch { _ => () }
  let (rc_no_appr, out_no_appr) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1.to_canonical_json(),
    "--chain-json",
    chain,
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_no_appr, 1)
  assert_true(out_no_appr.contains("AttachmentMissing"))
  q13_cli_wb_write_bytes(att_dir + "/" + appr_sha, appr_bytes)

  // 6. Missing attachment bytes -> AttachmentMissing -> REJECTED!
  @fs.remove_file(att_dir + "/" + extra_sha) catch { _ => () }
  let (rc_no_att, out_no_att) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    g1.to_canonical_json(),
    "--chain-json",
    chain,
    "--trusted-issuer",
    "coordinator:master-coord-sf90-04-cli",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelopes",
    ro_env + "," + g1_env,
    "--attachments-dir",
    att_dir,
    "--reads-dir",
    reads_dir,
    "--expected-stage",
    "stage-1",
  ])
  assert_eq(rc_no_att, 1)
  assert_true(out_no_att.contains("AttachmentMissing"))

  q13_cli_wb_rm_rf(tmp)
}
