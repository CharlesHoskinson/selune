///|
test "T13 agentic CLI: pipeline-check and pipeline-run execute live tree check, strict gate verification, and Q13 fixtures" {
  let (rc_run, out_run) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-run", "--target", "all",
  ])
  assert_eq(rc_run, 0)
  assert_true(out_run.contains("\"execution_mode\": \"simulated-fixture\""))
  assert_true(out_run.contains("\"result\": \"passed\""))
  assert_true(out_run.contains("\"q13-44\""))
  assert_true(out_run.contains("\"resolved_tree\""))

  let (rc_chk, out_chk) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check", "--target", "q13-47",
  ])
  assert_eq(rc_chk, 0)
  assert_true(out_chk.contains("\"execution_mode\": \"simulated-fixture\""))
  assert_true(out_chk.contains("\"q13-47\""))

  // Build real chained master-coordinator gate sequence on live HEAD^{tree}
  let live_tree = @coord.resolve_repo_tree_oid("..").unwrap()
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
    catalog_name="agentic-cli-cat",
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
    tool: "agentic",
    command: ["agentic", "pipeline-run"],
    host: "tyr",
  }
  let (_st0, ro) = @coord.open_pipeline_run(
    run_id="agentic-run-1",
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
    row="AGENTIC-ROW",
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
    approval_id: "appr-ag",
    subject: "AGENTIC-ROW",
    tree_oid: live_tree,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 1,
    report_sha256: hex64,
  }).unwrap().sha256
  let g1 = @coord.issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=@coord.Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev],
    parent_receipt=prev_v,
    audit_approval_sha256=appr,
    row="AGENTIC-ROW",
    checker_digest=chk,
    limits=lim,
    provenance=prov,
    attachment_store=store,
    run_id="agentic-run-1",
  ).unwrap()
  let g1_raw = g1.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_raw)
  let g1_env = @ev.sha256_bytes_hex(g1_raw)
  prev_v = gv.ingest_receipt_bytes(
    g1_raw,
    attachment_store=store,
    expected_envelope_sha256=g1_env,
  ).unwrap()
  let g1_json = g1.to_canonical_json()
  let chain_json = "[" + ro.to_canonical_json() + "," + g1_json + "]"
  let att_dir = match mkdtemp(scratch_tmp_root(), "wb-q13-cli-att-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(att_dir))
  let gb1 = g1.gate_binding().unwrap()
  match store.get_raw(gb1.audit_approval_sha256) {
    Some(bs) => @fs.write_bytes_to_file(path_join(att_dir, gb1.audit_approval_sha256 + ".bin"), bs) catch { _ => () }
    None => ()
  }
  match store.get_raw(gb1.replay_log_sha256) {
    Some(bs) => @fs.write_bytes_to_file(path_join(att_dir, gb1.replay_log_sha256 + ".bin"), bs) catch { _ => () }
    None => ()
  }
  for att_ref in g1.attachments() {
    match store.get_raw(att_ref.sha256) {
      Some(bs) => @fs.write_bytes_to_file(path_join(att_dir, att_ref.sha256 + ".bin"), bs) catch { _ => () }
      None => ()
    }
  }

  // Positive: valid Stage 1 gate + chain + Q01 pins & verified stores on live HEAD^{tree}
  let (rc_gate_ok, out_gate_ok) = dispatch_cli([
    "--repo",
    "..",
    "--read-only",
    "pipeline-check",
    "--receipt-json",
    g1_json,
    "--chain-json",
    chain_json,
    "--expected-stage",
    "stage-1",
    "--trusted-issuer",
    "coordinator:mc",
    "--trusted-issuer",
    "backend:wk",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelope",
    ro_env,
    "--expected-chain-envelope",
    g1_env,
    "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_gate_ok, 0)
  assert_true(out_gate_ok.contains("\"execution_mode\": \"receipt-verification\""))
  assert_true(out_gate_ok.contains("\"kind\": \"gate\""))
  assert_true(out_gate_ok.contains("\"stage\": \"stage-1\""))

  // Negative SF90-04: omitting trusted issuers / envelope pins / artifact store MUST reject!
  let (rc_no_q01, _) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g1_json, "--chain-json", chain_json, "--expected-stage", "stage-1",
  ])
  assert_eq(rc_no_q01, 1)

  // Negative SF90-04: unregistered issuer preserving master-coordinator role MUST reject!
  let (rc_unreg, _) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g1_json, "--chain-json", chain_json, "--expected-stage", "stage-1",
    "--trusted-issuer", "coordinator:other-mc",
    "--expected-envelope", g1_env,
    "--expected-chain-envelope", ro_env,
    "--expected-chain-envelope", g1_env,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_unreg, 1)

  // Negative SF90-04: altered replay bytes in artifact store MUST reject!
  let bad_att_dir = match mkdtemp(scratch_tmp_root(), "wb-q13-cli-badatt-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(bad_att_dir))
  match store.get_raw(gb1.audit_approval_sha256) {
    Some(bs) => @fs.write_bytes_to_file(path_join(bad_att_dir, gb1.audit_approval_sha256 + ".bin"), bs) catch { _ => () }
    None => ()
  }
  @fs.write_bytes_to_file(path_join(bad_att_dir, gb1.replay_log_sha256 + ".bin"), @utf8.encode("TAMPERED_REPLAY")) catch { _ => () }
  let (rc_bad_replay, _) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g1_json, "--chain-json", chain_json, "--expected-stage", "stage-1",
    "--trusted-issuer", "coordinator:mc",
    "--expected-envelope", g1_env,
    "--expected-chain-envelope", ro_env,
    "--expected-chain-envelope", g1_env,
    "--attachments-dir", bad_att_dir,
  ])
  assert_eq(rc_bad_replay, 1)

  // Negative W3-10: kind=evidence receipt rejected!
  let (rc_ev_bad, _) = dispatch_cli([
    "--repo",
    "..",
    "--read-only",
    "pipeline-check",
    "--receipt-json",
    ev_r.to_canonical_json(),
    "--chain-json",
    chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--trusted-issuer",
    "backend:wk",
    "--expected-envelope",
    @ev.sha256_bytes_hex(ev_raw),
    "--expected-chain-envelope",
    ro_env,
    "--expected-chain-envelope",
    g1_env,
    "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_ev_bad, 1)

  // Negative W3-10: mismatched --expected-stage rejected!
  let (rc_stage_bad, _) = dispatch_cli([
    "--repo",
    "..",
    "--read-only",
    "pipeline-check",
    "--receipt-json",
    g1_json,
    "--chain-json",
    chain_json,
    "--expected-stage",
    "stage-2",
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelope",
    ro_env,
    "--expected-chain-envelope",
    g1_env,
    "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_stage_bad, 1)

  // Negative W3-10: missing chain rejected!
  let (rc_nochain_bad, _) = dispatch_cli([
    "--repo",
    "..",
    "--read-only",
    "pipeline-check",
    "--receipt-json",
    g1_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g1_env,
    "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_nochain_bad, 1)

  // Negative W3-10: independent stop state soundness_block=true rejected!
  let (rc_sb_bad, _) = dispatch_cli([
    "--repo",
    "..",
    "--read-only",
    "pipeline-check",
    "--receipt-json",
    g1_json,
    "--chain-json",
    chain_json,
    "--trusted-issuer",
    "coordinator:mc",
    "--expected-envelope",
    g1_env,
    "--expected-chain-envelope",
    ro_env,
    "--expected-chain-envelope",
    g1_env,
    "--attachments-dir",
    att_dir,
    "--stop-state-json",
    "{\"soundness_block\":true,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  assert_eq(rc_sb_bad, 1)

  // Negative control: unknown fixture target fails cleanly
  let (rc_bad, _) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-run", "--target", "no-such-q13",
  ])
  assert_eq(rc_bad, 1)
}

///|
test "W3-03 r3: agentic pipeline-check Stage 2 verifies unmodified MARS link-release receipt and rejects mutations" {
  let live_tree = @coord.resolve_repo_tree_oid("..").unwrap()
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
  let s2_sha = @coord.compute_stage2_contract_graph_digest(nodes, "REL-AGENTIC-1")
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
    row="REL-AGENTIC-1",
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
      command: ["mars1", "link-release", "REL-AGENTIC-1"],
      host: "local",
    },
    extensions=[
      { key: "x-link.target", value: @ev.ExtString("REL-AGENTIC-1") },
      { key: "x-link.verdict", value: @ev.ExtString("passed") },
      { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
      { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
      { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
      { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
      { key: "x-release.target", value: @ev.ExtString("REL-AGENTIC-1") },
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

  // Positive: unmodified MARS link-release receipt passes via --repo-root and file flags
  let rcpt_path = "/tmp/w3r3_agentic_s2_rcpt.json"
  let nodes_path = "/tmp/w3r3_agentic_s2_nodes.json"
  @fs.write_string_to_file(rcpt_path, rcpt_json)
  @fs.write_string_to_file(nodes_path, nodes_json)
  let (rc_file_ok, out_file_ok) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
    "--stage2-link-receipt-file",
    rcpt_path,
    "--stage2-nodes-file",
    nodes_path,
    "--stage2-target",
    "REL-AGENTIC-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  @fs.remove_file(rcpt_path) catch { _ => () }
  @fs.remove_file(nodes_path) catch { _ => () }
  assert_eq(rc_file_ok, 0)
  assert_true(out_file_ok.contains("\"execution_mode\": \"stage2-link-verification\""))
  assert_true(out_file_ok.contains(s2_sha))

  // Positive: unmodified MARS link-release receipt passes via --repo-root and inline JSON flags
  let (rc_ok, out_ok) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    nodes_json,
    "--stage2-target",
    "REL-AGENTIC-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"execution_mode\": \"stage2-link-verification\""))
  assert_true(out_ok.contains(s2_sha))

  // Negative: mutated target rejected
  let (rc_bad_t, _) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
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
  assert_eq(rc_bad_t, 1)

  // Negative: mutated graph rejected
  let alt_nodes_json = nodes_json.replace(
    old="[\"GIVEN-ASSUMED-1\"]",
    new="[]",
  )
  let (rc_bad_g, _) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
    "--stage2-link-receipt-json",
    rcpt_json,
    "--stage2-nodes-json",
    alt_nodes_json,
    "--stage2-target",
    "REL-AGENTIC-1",
    "--stage2-level",
    "L3",
    "--stage2-toolchain",
    tc,
    "--stage2-assumptions",
    "GIVEN-ASSUMED-1",
  ])
  assert_eq(rc_bad_g, 1)
}

///|
test "W3-03 fu: agentic pipeline-check Stage 2 rejects Astra paired expected/observed-contracts substitution, forged symbol, and missing symbol_name" {
  let live_tree = @coord.resolve_repo_tree_oid("..").unwrap()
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
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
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
  assert_true(out_ok.contains("\"execution_mode\": \"stage2-link-verification\""))

  // Negative #1 (Astra exact bypass): paired substitution BOTH x=b*64 while T=a*64 -> REJECTED!
  let paired_json = make_rcpt_json(["x=" + dig_b], ["x=" + dig_b])
  let (rc_paired, out_paired) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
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
  assert_true(out_paired.contains("error"))

  // Negative #2: forged symbol name wrong_sym=a*64 -> REJECTED!
  let forged_json = make_rcpt_json(["wrong_sym=" + dig_a], ["wrong_sym=" + dig_a])
  let (rc_forged, _) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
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

  // Negative #3: node with contract_digest omitting symbol_name -> REJECTED fail-closed!
  let missing_sym_nodes = "[{\"row_id\":\"T\",\"backend\":\"lean\",\"backend_cap\":\"L3\",\"pack_floor\":\"L2\",\"plain_uses\":[],\"uses_any_groups\":[],\"is_named_assumption\":false,\"is_provisional_stage5_foreign\":false,\"requires_proved\":true,\"observed_verdict\":\"proved\",\"observed_level\":\"L3\",\"polarity_matches\":true,\"contract_digest\":\"" +
    dig_a +
    "\"}]"
  let (rc_ms, out_ms) = dispatch_cli([
    "--read-only",
    "pipeline-check",
    "--repo-root",
    "..",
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
}

///|
test "W3-10 r3: agentic pipeline-check rejects tainted stage-4a soundness-block entry in full chain and done/target-met with unsatisfied rows or u/row mismatch" {
  let live_tree = @coord.resolve_repo_tree_oid("..").unwrap()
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
      approval_id: "appr-cli-w310-r3",
      subject: "W310-CLI-ROW",
      tree_oid: live_tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 3,
      report_sha256: hex64,
    })
    .unwrap()
  let appr_rec : @ev.AuditApprovalRecord = {
    approval_id: "appr-cli-w310-r3",
    subject: "W310-CLI-ROW",
    tree_oid: live_tree,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 3,
    report_sha256: hex64,
  }
  let replay_bytes = @utf8.encode("replay-log-cli-w310-r3")
  let replay_sha = @ev.sha256_bytes_hex(replay_bytes)
  let att_dir = match mkdtemp(scratch_tmp_root(), "wb-w310-cli-att-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(att_dir))
  @fs.write_bytes_to_file(path_join(att_dir, replay_sha + ".bin"), replay_bytes) catch { _ => () }
  @fs.write_bytes_to_file(path_join(att_dir, appr.sha256 + ".bin"), appr_rec.to_canonical_bytes()) catch { _ => () }
  let gb : @ev.GateBinding = {
    evidence_digests: [hex64],
    replay_log_sha256: replay_sha,
    audit_approval_sha256: appr.sha256,
    audit_approval: appr_rec,
  }
  let (_st0, ro) = @coord.open_pipeline_run(
    run_id="run-cli-w310-r3",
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
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-cli-w310-r3") },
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
      row="W310-CLI-ROW",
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

  // Astra exact example #1 on agentic pipeline-check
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
  let env_of = fn(r : @ev.ReceiptV2) -> String {
    @ev.sha256_bytes_hex(r.to_canonical_bytes())
  }
  let (rc_ex1, out_ex1) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g4b_after_tainted.to_canonical_json(),
    "--chain-json", tainted_chain,
    "--expected-stage", "stage-4b",
    "--trusted-issuer", "coordinator:mc",
    "--expected-envelope", env_of(g4b_after_tainted),
    "--expected-chain-envelope", env_of(ro),
    "--expected-chain-envelope", env_of(g1),
    "--expected-chain-envelope", env_of(g2),
    "--expected-chain-envelope", env_of(g3),
    "--expected-chain-envelope", env_of(g4a_tainted),
    "--expected-chain-envelope", env_of(g4b_after_tainted),
    "--attachments-dir", att_dir,
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  assert_eq(rc_ex1, 1)
  assert_true(out_ex1.contains("Q13-37/W3-10"))

  // Astra exact example #2 on agentic pipeline-check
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
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g4a_owed.to_canonical_json(),
    "--chain-json", owed_chain,
    "--expected-stage", "stage-4a",
    "--trusted-issuer", "coordinator:mc",
    "--expected-envelope", env_of(g4a_owed),
    "--expected-chain-envelope", env_of(ro),
    "--expected-chain-envelope", env_of(g1),
    "--expected-chain-envelope", env_of(g2),
    "--expected-chain-envelope", env_of(g3),
    "--expected-chain-envelope", env_of(g4a_owed),
    "--attachments-dir", att_dir,
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[\"R_OWED\"]}",
  ])
  assert_eq(rc_ex2, 1)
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
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g4a_clean.to_canonical_json(),
    "--chain-json", clean_4a_chain,
    "--expected-stage", "stage-4a",
    "--trusted-issuer", "coordinator:mc",
    "--expected-envelope", env_of(g4a_clean),
    "--expected-chain-envelope", env_of(ro),
    "--expected-chain-envelope", env_of(g1),
    "--expected-chain-envelope", env_of(g2),
    "--expected-chain-envelope", env_of(g3),
    "--expected-chain-envelope", env_of(g4a_clean),
    "--attachments-dir", att_dir,
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":false,\"plateau_holds\":false,\"unsatisfied_rows\":[\"R_OWED\"]}",
  ])
  assert_eq(rc_ex2b, 1)
  assert_true(out_ex2b.contains("Q13[unsatisfied-count-row-mismatch]"))

  // Positive control: clean full chain through stage-4b passes on agentic pipeline-check!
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
  let (rc_ok, out_ok) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check",
    "--receipt-json", g4b_budget.to_canonical_json(),
    "--chain-json", clean_4b_chain,
    "--expected-stage", "stage-4b",
    "--trusted-issuer", "coordinator:mc",
    "--expected-envelope", env_of(g4b_budget),
    "--expected-chain-envelope", env_of(ro),
    "--expected-chain-envelope", env_of(g1),
    "--expected-chain-envelope", env_of(g2),
    "--expected-chain-envelope", env_of(g3),
    "--expected-chain-envelope", env_of(g4a_clean),
    "--expected-chain-envelope", env_of(g4b_budget),
    "--attachments-dir", att_dir,
    "--stop-state-json",
    "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":false,\"unsatisfied_rows\":[]}",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"result\": \"passed\""))
}
