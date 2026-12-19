///| Native OS process execution & live replay tests for `DbosReplayAdapter` (`W2-06`).
/// Executes real commands through `@hp.real_process_service()` (no fabricated logs!).

///|
test "w2_06_native_real_process_execution_and_live_replay_closes_cell_and_rejects_divergence" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let tc = @ev.sha256_utf8_hex("toolchain-lock-v1")
  let real_cmd = ["/bin/sh", "-c", "printf 'silverfire-real-replay-ok\\n'"]
  let (verified_ev, verified_parent, issuers, _trust, store, appr_sha, ev_bytes) = build_verified_evidence_and_parent(
    tree,
    tc,
    command=real_cmd,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
  )
  let ev_sha = verified_ev.receipt().receipt_sha256()

  let adapter = DbosReplayAdapter::with_process_service(
    agenda_id="native-real-replay-agenda",
    process_service=@hp.real_process_service(),
  )
  let spec : @rt.CellRunSpec = {
    workflow_id: "wf-native-real-001",
    cell_id: "cell-native-real",
    subject: "Q06-09",
    command: real_cmd,
    cwd: None,
    env: Map([]),
    timeout_ms: 10000L,
  }

  // Real OS execution via CellRunner + ArtifactStore
  let entry = match
    adapter.execute_and_record(
      spec,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      tree_oid=tree,
      toolchain_digest=tc,
      raw_receipt_bytes=ev_bytes,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Ok(e) => e
    Err(msg) => abort("real OS execute_and_record failed: " + msg)
  }
  assert_eq(entry.exit_code, 0)
  assert_true(entry.completed)

  // Real live replay through all 3 core ReplayVerifier interfaces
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
      command: real_cmd,
      host: "tyr",
    },
    attachment_store=store,
  )
  assert_true(gate_res is Ok(_))

  let cell : @coord.UnifiedCell = {
    cell_id: "cell-native-real",
    role: @coord.CellRole::Worker,
    plan_state: @coord.CellState::Active,
    runtime_state: @coord.RuntimeCellState::Submitted,
    owned_paths: ["libs/adapter/dbos"],
    assigned_task: "T09",
    repair_for: None,
    blocked_by: [],
    last_progress_s: 1797683400L,
    memory_cap_mb: 16384,
    write_lease_fence: 1L,
  }
  match
    @coord.close_unified_cell_with_verifier(
      cell,
      @coord.AuditApproval::Approved(audit_receipt_sha256=appr_sha),
      adapter,
      tree,
      tc,
    ) {
    Ok(closed) => assert_eq(closed.plan_state, @coord.CellState::Done)
    Err(e) => abort("real OS replay cell closure failed: " + e)
  }

  let claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: real_cmd,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha,
  }
  assert_true(@rt.verify_replay_via_interface(adapter, claim) is Ok(_))

  // Negative native control: entry with fabricated literal log text disagrees with real OS execution output
  let fab_adapter = DbosReplayAdapter::with_process_service(
    agenda_id="native-fab-check",
    process_service=@hp.real_process_service(),
  )
  let fab_bytes = b"fabricated literal log that real_cmd never prints"
  let fab_entry : DbosAgendaEntry = {
    ..entry,
    workflow_id: "wf-native-fab",
    cell_id: "cell-native-fab",
    replay_log_bytes: fab_bytes,
    replay_log_sha256: @ev.sha256_bytes_hex(fab_bytes),
  }
  assert_true(fab_adapter.record_entry(fab_entry) is Ok(_))
  match @rt.ReplayVerifier::verify_replay_claim(fab_adapter, claim) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "observations")
    other => abort("expected ReplayDiverged(observations), got: " + @debug.to_string(other))
  }
}
