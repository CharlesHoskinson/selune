///|
/// Native CLI tests for `coordinator pipeline-check` and `coordinator pipeline-run`
/// (`Q13-01`..`Q13-48`, Errata E2 & E3, W3-10).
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
  let stages : Array[(@coord.PipelineStage, String, Array[String])] = [
    (@coord.Stage1, "", []),
    (@coord.Stage2, "", []),
    (@coord.Stage3, "", []),
    (@coord.Stage4a, "done", ["done"]),
    (@coord.Stage4b, "budget", ["budget", "plateau"]),
  ]
  let mut g4b_json = ""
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
    let g_raw = g.to_canonical_bytes()
    prev_v = gv.ingest_receipt_bytes(
      g_raw,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g_raw),
    ).unwrap()
    let gj = g.to_canonical_json()
    chain_jsons.push(gj)
    if s == @coord.Stage4b {
      g4b_json = gj
    }
  }
  let full_chain_json = "[" + chain_jsons.join(",") + "]"
  let valid_stop_state = "{\"soundness_block\":false,\"unsatisfied_u\":0,\"target_met\":false,\"budget_exhausted\":true,\"plateau_holds\":true,\"unsatisfied_rows\":[]}"

  // Positive: valid Stage 4b gate + full chain + expected stage + matching live tree + independent stop state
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
    "--stop-state-json",
    valid_stop_state,
  ])
  assert_eq(rc_nochain, 1)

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
  let (rc_ev_live, out_ev_live) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--repo-root",
    ".",
    "--receipt-json",
    ev_live.to_canonical_json(),
  ])
  assert_eq(rc_ev_live, 1)
  assert_true(out_ev_live.contains("kind='gate'"))
}
