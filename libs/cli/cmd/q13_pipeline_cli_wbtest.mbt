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
  prev_v = gv.ingest_receipt_bytes(
    g1_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()
  let g1_json = g1.to_canonical_json()
  let chain_json = "[" + ro.to_canonical_json() + "," + g1_json + "]"

  // Positive: valid Stage 1 gate + chain + expected stage on live HEAD^{tree}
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
  ])
  assert_eq(rc_gate_ok, 0)
  assert_true(out_gate_ok.contains("\"execution_mode\": \"receipt-verification\""))
  assert_true(out_gate_ok.contains("\"kind\": \"gate\""))
  assert_true(out_gate_ok.contains("\"stage\": \"stage-1\""))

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
