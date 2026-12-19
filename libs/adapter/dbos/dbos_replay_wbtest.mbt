///| Positive and negative tests for Q06-08 & Q06-09 in-tree DBOS ReplayVerifier adapter.

///|
fn build_verified_evidence_and_parent(
  tree : String,
  toolchain_digest : String,
) -> (
  @ev.VerifiedReceipt,
  @ev.VerifiedReceipt,
  @ev.IssuerRegistry,
  @ev.TrustCatalog,
  @ev.AttachmentStore,
  String,
  Bytes,
) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("lane-impl")
  issuers.register_master_coordinator("master-coord")
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  let store = @ev.AttachmentStore::new()
  let limits : @ev.ReceiptLimits = {
    timeout_s: 60,
    memory_mb: Some(2048),
    cpu_cores: Some(4),
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:03Z",
    exit_code: 0,
    tool: "moon-test",
    command: ["moon", "test", "--deny-warn"],
    host: "tyr",
  }

  let run_open = match
    @ev.issue_run_open_receipt(
      issuer={ id: "master-coord", role: @ev.IssuerRole::MasterCoordinator },
      registry=issuers,
      tree~,
      toolchain_digest~,
      checker_digest=@ev.sha256_utf8_hex("checker-v1"),
      row="Q06-09",
      target="silverfire-v1",
      claim="replay-test",
      budget="16G",
      min_requirements_sha256=@ev.sha256_utf8_hex("min-reqs-v1"),
      limits~,
      provenance=prov,
    ) {
    Ok(r) => r
    Err(e) => abort("run_open failed: " + @debug.to_string(e))
  }
  let run_open_bytes = run_open.to_canonical_bytes()
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog=trust)
  let verified_parent = match
    verifier.ingest_receipt_bytes(
      run_open_bytes,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(run_open_bytes),
    ) {
    Ok(v) => v
    Err(e) => abort("parent ingest failed: " + @debug.to_string(e))
  }

  let ev_rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Passed,
      evidence_level=@ev.EvidenceLevel::L0,
      tree~,
      dirty_count=0,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      checker_digest=@ev.sha256_utf8_hex("checker-v1"),
      toolchain_digest~,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-impl", role: @ev.IssuerRole::BackendLane },
      provenance=prov,
    ) {
    Ok(r) => r
    Err(e) => abort("ev create failed: " + @debug.to_string(e))
  }
  let ev_bytes = ev_rec.to_canonical_bytes()
  let verified_ev = match
    verifier.ingest_receipt_bytes(
      ev_bytes,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_bytes),
    ) {
    Ok(v) => v
    Err(e) => abort("ev ingest failed: " + @debug.to_string(e))
  }

  let approval : @ev.AuditApprovalRecord = {
    approval_id: "appr-q06-09",
    subject: "Q06-09",
    tree_oid: tree,
    decision: @ev.AuditDecision::Approved,
    auditor_id: "sf-astra-audit",
    round: 1,
    report_sha256: @ev.sha256_utf8_hex("audit-report-1"),
  }
  let appr_ref = match store.store_audit_approval(approval) {
    Ok(r) => r
    Err(e) => abort("store approval failed: " + @debug.to_string(e))
  }
  (
    verified_ev,
    verified_parent,
    issuers,
    trust,
    store,
    appr_ref.sha256,
    ev_bytes,
  )
}

///|
test "q06_09_dbos_adapter_implements_evidence_coordinator_and_runtime_replay_verifiers" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let tc = @ev.sha256_utf8_hex("toolchain-lock-v1")
  let (verified_ev, verified_parent, issuers, _trust, store, appr_sha, ev_bytes) = build_verified_evidence_and_parent(
    tree, tc,
  )
  let ev_sha = verified_ev.receipt().receipt_sha256()
  let log_bytes = b"dbos replay log: MATCHES EXPECTED on 48f29a35"
  let log_sha = @ev.sha256_bytes_hex(log_bytes)

  let adapter = DbosReplayAdapter::new(agenda_id="silverfire-v1-agenda")
  assert_true(
    adapter.record_entry({
      workflow_id: "wf-t09-001",
      cell_id: "cell-platform",
      row: "Q06-09",
      method_name: "unit-test",
      backend: "moon-test",
      tree_oid: tree,
      toolchain_digest: tc,
      evidence_receipt_sha256: ev_sha,
      raw_receipt_bytes: Some(ev_bytes),
      observed_result: @ev.EvidenceStatus::Passed,
      observed_level: @ev.EvidenceLevel::L0,
      replay_log_bytes: log_bytes,
      replay_log_sha256: log_sha,
      exit_code: 0,
    })
    is Ok(_),
  )

  // 1. Positive: `@ev.issue_gate_receipt` accepts `DbosReplayAdapter` via core `@ev.ReplayVerifier`
  let gate_res = @ev.issue_gate_receipt(
    verifier=adapter,
    issuer={ id: "master-coord", role: @ev.IssuerRole::MasterCoordinator },
    registry=issuers,
    evidence_receipts=[verified_ev],
    parent_receipt=verified_parent,
    audit_approval_sha256=appr_sha,
    row="Q06-09",
    method_name="unit-test",
    backend="moon-test",
    checker_digest=@ev.sha256_utf8_hex("checker-v1"),
    limits={ timeout_s: 60, memory_mb: Some(2048), cpu_cores: Some(4) },
    provenance={
      started_at: "2026-12-19T12:00:04Z",
      finished_at: "2026-12-19T12:00:05Z",
      exit_code: 0,
      tool: "dbos-replay",
      command: ["dbos-replay", "verify"],
      host: "tyr",
    },
    attachment_store=store,
  )
  assert_true(gate_res is Ok(_))

  // 2. Positive: `@coord.close_unified_cell_with_verifier` accepts `DbosReplayAdapter` via `@coord.ReplayVerifier`
  let cell : @coord.UnifiedCell = {
    cell_id: "cell-platform",
    role: @coord.CellRole::Worker,
    plan_state: @coord.CellState::Active,
    runtime_state: @coord.RuntimeCellState::Submitted,
    owned_paths: ["libs/warden"],
    assigned_task: "T09",
    repair_for: None,
    blocked_by: [],
    last_progress_s: 1797683400L,
    memory_cap_mb: 16384,
    write_lease_fence: 1L,
  }
  let closed = @coord.close_unified_cell_with_verifier(
    cell,
    @coord.AuditApproval::Approved(audit_receipt_sha256=appr_sha),
    adapter,
    tree,
    tc,
  )
  match closed {
    Ok(c) => assert_eq(c.plan_state, @coord.CellState::Done)
    Err(e) => abort("expected cell closure to succeed: " + e)
  }

  // 3. Positive: `@rt.verify_replay_via_interface` accepts `DbosReplayAdapter` via `@rt.ReplayVerifier`
  let rt_claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: ["moon", "test", "--deny-warn"],
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha,
  }
  assert_true(@rt.verify_replay_via_interface(adapter, rt_claim) is Ok(_))
}

///|
test "q06_09_dbos_adapter_rejects_diverging_tree_verdict_and_tampered_log" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let other_tree = "1111111111111111111111111111111111111111"
  let tc = @ev.sha256_utf8_hex("toolchain-lock-v1")
  let (verified_ev, verified_parent, issuers, _trust, store, appr_sha, _ev_bytes) = build_verified_evidence_and_parent(
    tree, tc,
  )
  let ev_sha = verified_ev.receipt().receipt_sha256()
  let log_bytes = b"dbos replay log: diverged verdict"
  let log_sha = @ev.sha256_bytes_hex(log_bytes)

  // Diverged verdict (observed Failed vs expected Passed)
  let div_adapter = DbosReplayAdapter::new(agenda_id="silverfire-v1-agenda")
  assert_true(
    div_adapter.record_entry({
      workflow_id: "wf-t09-bad",
      cell_id: "cell-platform",
      row: "Q06-09",
      method_name: "unit-test",
      backend: "moon-test",
      tree_oid: tree,
      toolchain_digest: tc,
      evidence_receipt_sha256: ev_sha,
      raw_receipt_bytes: None,
      observed_result: @ev.EvidenceStatus::Failed,
      observed_level: @ev.EvidenceLevel::L0,
      replay_log_bytes: log_bytes,
      replay_log_sha256: log_sha,
      exit_code: 1,
    })
    is Ok(_),
  )

  // Gate issuance MUST fail on diverging replay
  let bad_gate = @ev.issue_gate_receipt(
    verifier=div_adapter,
    issuer={ id: "master-coord", role: @ev.IssuerRole::MasterCoordinator },
    registry=issuers,
    evidence_receipts=[verified_ev],
    parent_receipt=verified_parent,
    audit_approval_sha256=appr_sha,
    row="Q06-09",
    method_name="unit-test",
    backend="moon-test",
    checker_digest=@ev.sha256_utf8_hex("checker-v1"),
    limits={ timeout_s: 60, memory_mb: Some(2048), cpu_cores: Some(4) },
    provenance={
      started_at: "2026-12-19T12:00:04Z",
      finished_at: "2026-12-19T12:00:05Z",
      exit_code: 0,
      tool: "dbos-replay",
      command: ["dbos-replay", "verify"],
      host: "tyr",
    },
    attachment_store=store,
  )
  assert_true(bad_gate is Err(_))

  // Coordinator cell closure MUST fail on diverging tree or non-positive verdict
  let cell : @coord.UnifiedCell = {
    cell_id: "cell-platform",
    role: @coord.CellRole::Worker,
    plan_state: @coord.CellState::Active,
    runtime_state: @coord.RuntimeCellState::Submitted,
    owned_paths: ["libs/warden"],
    assigned_task: "T09",
    repair_for: None,
    blocked_by: [],
    last_progress_s: 1797683400L,
    memory_cap_mb: 16384,
    write_lease_fence: 1L,
  }
  assert_true(
    @coord.close_unified_cell_with_verifier(
      cell,
      @coord.AuditApproval::Approved(audit_receipt_sha256=appr_sha),
      div_adapter,
      tree,
      tc,
    )
    is Err(_),
  )
  assert_true(
    @coord.close_unified_cell_with_verifier(
      cell,
      @coord.AuditApproval::Approved(audit_receipt_sha256=appr_sha),
      div_adapter,
      other_tree,
      tc,
    )
    is Err(_),
  )

  // Tampered replay log bytes MUST be rejected even when stored directly
  let tamper_adapter = DbosReplayAdapter::new(agenda_id="tamper-agenda")
  tamper_adapter.record_unverified_entry_for_test({
    workflow_id: "wf-tamper",
    cell_id: "cell-platform",
    row: "Q06-09",
    method_name: "unit-test",
    backend: "moon-test",
    tree_oid: tree,
    toolchain_digest: tc,
    evidence_receipt_sha256: ev_sha,
    raw_receipt_bytes: None,
    observed_result: @ev.EvidenceStatus::Passed,
    observed_level: @ev.EvidenceLevel::L0,
    replay_log_bytes: b"tampered bytes",
    replay_log_sha256: log_sha,
    exit_code: 0,
  })
  let rt_claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: ["moon", "test"],
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha,
  }
  assert_true(@rt.verify_replay_via_interface(tamper_adapter, rt_claim) is Err(_))
}
