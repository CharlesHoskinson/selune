///| Positive and negative tests for Q06-08 & Q06-09 in-tree DBOS adapter
/// (`CellRunner`, `ArtifactStore`, and all three `ReplayVerifier` interfaces).

///|
fn build_verified_evidence_and_parent(
  tree : String,
  toolchain_digest : String,
  command? : Array[String] = ["moon", "test", "--deny-warn"],
  exit_code? : Int = 0,
  result? : @ev.EvidenceStatus = @ev.EvidenceStatus::Passed,
  row? : String = "Q06-09",
  method_name? : String = "unit-test",
  backend? : String = "moon-test",
  finished_at? : String = "2026-12-19T12:00:03Z",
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
    finished_at,
    exit_code,
    tool: backend,
    command,
    host: "tyr",
  }

  let run_open = match
    @ev.issue_run_open_receipt(
      issuer={ id: "master-coord", role: @ev.IssuerRole::MasterCoordinator },
      registry=issuers,
      tree~,
      toolchain_digest~,
      checker_digest=@ev.sha256_utf8_hex("checker-v1"),
      row~,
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
      result~,
      evidence_level=@ev.EvidenceLevel::L0,
      tree~,
      dirty_count=0,
      row~,
      method_name~,
      backend~,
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
    subject: row,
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
fn make_deterministic_process_service(
  expected_prog : String,
  exit_code : Ref[Int],
  stdout_ref : Ref[String],
  call_count : Ref[Int],
  tree_ref : Ref[String],
  lock_content_ref : Ref[String],
) -> @rt.ProcessService {
  {
    exec: fn(req : @rt.ProcessRequest) {
      if req.program == "git" &&
        req.args.length() == 2 &&
        req.args[0] == "rev-parse" &&
        req.args[1] == "HEAD^{tree}" {
        return @rt.Outcome::Success({
          exit_code: 0,
          stdout: tree_ref.val + "\n",
          stderr: "",
          duration_ms: 1L,
        })
      }
      if req.program == "git" &&
        req.args.length() == 2 &&
        req.args[0] == "rev-parse" &&
        req.args[1] == "--show-toplevel" {
        return @rt.Outcome::Success({
          exit_code: 0,
          stdout: "/sim/repo\n",
          stderr: "",
          duration_ms: 1L,
        })
      }
      if req.program == "cat" &&
        req.args.length() == 1 &&
        req.args[0] == "/sim/repo/toolchain.lock" {
        return @rt.Outcome::Success({
          exit_code: 0,
          stdout: lock_content_ref.val,
          stderr: "",
          duration_ms: 1L,
        })
      }
      call_count.val = call_count.val + 1
      if req.program != expected_prog {
        return @rt.Outcome::Failure({
          message: "unexpected program: " + req.program,
          timed_out: false,
        })
      }
      @rt.Outcome::Success({
        exit_code: exit_code.val,
        stdout: stdout_ref.val,
        stderr: "",
        duration_ms: 5L,
      })
    },
  }
}

///|
test "q06_09_dbos_adapter_executes_cell_runner_stores_artifacts_and_replays_all_three_verifiers" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let lock_content = "toolchain-lock-v1\n"
  let tc = @ev.sha256_utf8_hex(lock_content)
  let cmd = ["moon", "test", "--deny-warn"]
  let (verified_ev, verified_parent, issuers, _trust, store, appr_sha, ev_bytes) = build_verified_evidence_and_parent(
    tree,
    tc,
    command=cmd,
  )
  let ev_sha = verified_ev.receipt().receipt_sha256()

  let exit_ref : Ref[Int] = Ref(0)
  let stdout_ref : Ref[String] = Ref("Total tests: 12, passed: 12, failed: 0.\n")
  let exec_calls : Ref[Int] = Ref(0)
  let tree_ref : Ref[String] = Ref(tree)
  let lock_ref : Ref[String] = Ref(lock_content)
  let proc_svc = make_deterministic_process_service(
    "moon", exit_ref, stdout_ref, exec_calls, tree_ref, lock_ref,
  )

  let adapter = DbosReplayAdapter::with_process_service(
    agenda_id="silverfire-v1-agenda",
    process_service=proc_svc,
  )
  let spec : @rt.CellRunSpec = {
    workflow_id: "wf-t09-001",
    cell_id: "cell-platform",
    subject: "Q06-09",
    command: cmd,
    cwd: None,
    env: Map([]),
    timeout_ms: 60000L,
    execution_receipt_sha256: ev_sha,
  }

  // Execute via CellRunner + persist receipt & log via ArtifactStore (tree & tc captured live, NOT caller-supplied!)
  let recorded = match
    adapter.execute_and_record(
      spec,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Ok(e) => e
    Err(err) => abort("execute_and_record failed: " + err.message())
  }
  assert_eq(exec_calls.val, 1)
  assert_eq(recorded.tree_oid, tree)
  assert_eq(recorded.toolchain_digest, tc)
  // ArtifactStore interface holds both receipt bytes and execution log bytes
  let raw_rcpt_sha = @ev.sha256_bytes_hex(ev_bytes)
  assert_true(@rt.ArtifactStore::has_artifact(adapter, raw_rcpt_sha))
  assert_true(@rt.ArtifactStore::has_artifact(adapter, recorded.replay_log_sha256))
  assert_true(@rt.ArtifactStore::get_artifact(adapter, raw_rcpt_sha) is Ok(_))

  // 1. Positive: `@ev.issue_gate_receipt` performs live replay via `@ev.ReplayVerifier`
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
  assert_eq(exec_calls.val, 2)

  // 2. Positive: `@coord.close_unified_cell_with_verifier` performs live replay via `@coord.ReplayVerifier`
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
  assert_eq(exec_calls.val, 3)

  // 3. Positive: `@rt.verify_replay_via_interface` performs live replay via `@rt.ReplayVerifier`
  let rt_claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: cmd,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha,
  }
  assert_true(@rt.verify_replay_via_interface(adapter, rt_claim) is Ok(_))
  assert_eq(exec_calls.val, 4)

  // 4. Negative live divergence: if replay command now exits non-zero, ALL 3 interfaces MUST reject!
  exit_ref.val = 1
  assert_true(@rt.verify_replay_via_interface(adapter, rt_claim) is Err(_))
  assert_true(
    @coord.ReplayVerifier::verify_replay(adapter, "cell-platform", tree, tc)
    is @coord.ReplayOutcome::Diverged(..),
  )
  let ev_req : @ev.ReplayRequest = {
    tree,
    toolchain_digest: tc,
    row: "Q06-09",
    method_name: "unit-test",
    backend: "moon-test",
    evidence_receipt_sha256: ev_sha,
    expected_result: @ev.EvidenceStatus::Passed,
    expected_level: @ev.EvidenceLevel::L0,
  }
  assert_true(@ev.ReplayVerifier::replay(adapter, ev_req) is Err(_))

  // 5. Negative observation divergence: exit 0 but different stdout -> Diverged!
  exit_ref.val = 0
  stdout_ref.val = "DIFFERENT OUTPUT ON REPLAY\n"
  match @rt.ReplayVerifier::verify_replay_claim(adapter, rt_claim) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-observations-divergence")
    other =>
      abort(
        "expected ReplayDiverged(replay-observations-divergence), got: " +
        @debug.to_string(other),
      )
  }
}

///|
test "w2_06_negative_controls_reject_absent_run_missing_receipt_literal_log_changed_cmd_subject_bad_exit_and_receipt_identity_mismatch" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let lock_content = "toolchain-lock-v1\n"
  let tc = @ev.sha256_utf8_hex(lock_content)
  let cmd = ["moon", "test", "--deny-warn"]
  let (verified_ev, _verified_parent, _issuers, _trust, _store, _appr_sha, ev_bytes) = build_verified_evidence_and_parent(
    tree,
    tc,
    command=cmd,
  )
  let ev_sha = verified_ev.receipt().receipt_sha256()
  let log_bytes = b"fabricated literal log never executed"
  let log_sha = @ev.sha256_bytes_hex(log_bytes)

  // 0. Absent run returns Unavailable / NotReplayed / Err across all 3 ReplayVerifier interfaces
  let empty_adapter = DbosReplayAdapter::new(agenda_id="w2-06-empty")
  assert_true(
    @coord.ReplayVerifier::verify_replay(empty_adapter, "missing-cell", tree, tc)
    is @coord.ReplayOutcome::NotReplayed,
  )
  let absent_claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: cmd,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha,
  }
  assert_true(
    @rt.ReplayVerifier::verify_replay_claim(empty_adapter, absent_claim)
    is @rt.ReplayCheckOutcome::ReplayUnavailable(..),
  )
  assert_true(
    @ev.ReplayVerifier::replay(empty_adapter, {
      tree,
      toolchain_digest: tc,
      row: "Q06-09",
      method_name: "unit-test",
      backend: "moon-test",
      evidence_receipt_sha256: ev_sha,
      expected_result: @ev.EvidenceStatus::Passed,
      expected_level: @ev.EvidenceLevel::L0,
    })
    is Err(_),
  )

  // 1. Missing raw_receipt_bytes MUST be rejected by record_entry, parse_dbos_entry_json, and all 3 ReplayVerifier interfaces
  let missing_rcpt = DbosReplayAdapter::new(agenda_id="w2-06-neg")
  let missing_entry : DbosAgendaEntry = {
    workflow_id: "wf-no-rcpt",
    cell_id: "cell-no-rcpt",
    row: "Q06-09",
    subject: "Q06-09",
    command: cmd,
    method_name: "unit-test",
    backend: "moon-test",
    tree_oid: tree,
    toolchain_digest: tc,
    evidence_receipt_sha256: ev_sha,
    raw_receipt_bytes: None,
    observed_result: @ev.EvidenceStatus::Passed,
    observed_level: @ev.EvidenceLevel::L0,
    replay_log_bytes: log_bytes,
    replay_log_sha256: log_sha,
    exit_code: 0,
    completed: true,
  }
  assert_true(missing_rcpt.record_entry(missing_entry) is Err(_))
  missing_rcpt.record_unverified_entry_for_test(missing_entry)
  assert_true(
    @coord.ReplayVerifier::verify_replay(missing_rcpt, "cell-no-rcpt", tree, tc)
    is @coord.ReplayOutcome::NotReplayed,
  )
  assert_true(
    @rt.ReplayVerifier::verify_replay_claim(missing_rcpt, absent_claim)
    is @rt.ReplayCheckOutcome::ReplayUnavailable(..),
  )
  assert_true(parse_dbos_entry_json("{}", None) is Err(_))

  // 2. Caller-supplied literal log with NO runner/live replay MUST NOT match (Unavailable / NotReplayed / Err)
  let literal_only = DbosReplayAdapter::new(agenda_id="w2-06-literal")
  let literal_entry : DbosAgendaEntry = {
    workflow_id: "wf-literal",
    cell_id: "cell-literal",
    row: "Q06-09",
    subject: "Q06-09",
    command: cmd,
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
    completed: true,
  }
  assert_true(literal_only.record_entry(literal_entry) is Ok(_))
  assert_true(
    @coord.ReplayVerifier::verify_replay(literal_only, "cell-literal", tree, tc)
    is @coord.ReplayOutcome::NotReplayed,
  )
  assert_true(
    @rt.ReplayVerifier::verify_replay_claim(literal_only, absent_claim)
    is @rt.ReplayCheckOutcome::ReplayUnavailable(..),
  )
  assert_true(@rt.verify_replay_via_interface(literal_only, absent_claim) is Err(_))

  // 3. Contradictory exit_code (exit_code=1 with Passed) MUST be rejected
  let bad_exit = DbosReplayAdapter::new(agenda_id="w2-06-exit")
  let bad_exit_entry : DbosAgendaEntry = { ..literal_entry, exit_code: 1 }
  assert_true(bad_exit.record_entry(bad_exit_entry) is Err(_))
  bad_exit.record_unverified_entry_for_test(bad_exit_entry)
  assert_true(
    @coord.ReplayVerifier::verify_replay(bad_exit, "cell-literal", tree, tc)
    is @coord.ReplayOutcome::Diverged(..),
  )
  match @rt.ReplayVerifier::verify_replay_claim(bad_exit, absent_claim) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-exit-code-divergence")
    other =>
      abort(
        "expected ReplayDiverged(replay-exit-code-divergence), got: " +
        @debug.to_string(other),
      )
  }

  // 4. Mismatched row / method_name / backend against raw_receipt_bytes MUST be rejected
  let bad_row = DbosReplayAdapter::new(agenda_id="w2-06-row")
  let bad_row_entry : DbosAgendaEntry = { ..literal_entry, row: "Q99-99", subject: "Q99-99" }
  assert_true(bad_row.record_entry(bad_row_entry) is Err(_))
  bad_row.record_unverified_entry_for_test(bad_row_entry)
  assert_true(
    @coord.ReplayVerifier::verify_replay(bad_row, "cell-literal", tree, tc)
    is @coord.ReplayOutcome::Diverged(..),
  )
  let bad_method = DbosReplayAdapter::new(agenda_id="w2-06-method")
  let bad_method_entry : DbosAgendaEntry = { ..literal_entry, method_name: "wrong-method" }
  assert_true(bad_method.record_entry(bad_method_entry) is Err(_))
  let bad_backend = DbosReplayAdapter::new(agenda_id="w2-06-backend")
  let bad_backend_entry : DbosAgendaEntry = { ..literal_entry, backend: "wrong-backend" }
  assert_true(bad_backend.record_entry(bad_backend_entry) is Err(_))

  // 5. Changed command or changed subject in ReplayClaim MUST return exact typed ReplayDiverged
  let exit_ref : Ref[Int] = Ref(0)
  let stdout_ref : Ref[String] = Ref("ok\n")
  let calls : Ref[Int] = Ref(0)
  let tree_ref : Ref[String] = Ref(tree)
  let lock_ref : Ref[String] = Ref(lock_content)
  let runner_adapter = DbosReplayAdapter::with_process_service(
    agenda_id="w2-06-cmd-subj",
    process_service=make_deterministic_process_service(
      "moon", exit_ref, stdout_ref, calls, tree_ref, lock_ref,
    ),
  )
  assert_true(
    runner_adapter.execute_and_record(
      {
        workflow_id: "wf-cmd-subj",
        cell_id: "cell-cmd-subj",
        subject: "Q06-09",
        command: cmd,
        cwd: None,
        env: Map([]),
        timeout_ms: 60000L,
        execution_receipt_sha256: ev_sha,
      },
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    )
    is Ok(_),
  )
  let bad_claim_cmd : @rt.ReplayClaim = {
    ..absent_claim,
    command: ["completely-different-command", "--bogus"],
  }
  match @rt.ReplayVerifier::verify_replay_claim(runner_adapter, bad_claim_cmd) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-command-divergence")
    other =>
      abort(
        "expected ReplayDiverged(replay-command-divergence), got: " +
        @debug.to_string(other),
      )
  }
  let bad_claim_subj : @rt.ReplayClaim = {
    ..absent_claim,
    subject: "WRONG-SUBJECT",
  }
  match @rt.ReplayVerifier::verify_replay_claim(runner_adapter, bad_claim_subj) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-subject-divergence")
    other =>
      abort(
        "expected ReplayDiverged(replay-subject-divergence), got: " +
        @debug.to_string(other),
      )
  }

  // 6. Corrupt ArtifactStore bytes MUST fail closed
  let corrupt_store = DbosArtifactStore::new()
  let real_sha = match @rt.ArtifactStore::put_artifact(corrupt_store, ev_bytes) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  corrupt_store.put_corrupt_for_test(real_sha, b"corrupted bytes")
  assert_true(@rt.ArtifactStore::get_artifact(corrupt_store, real_sha) is Err(_))
}

///|
test "q06_09_dbos_adapter_supports_independently_obtained_completed_run_and_rejects_single_field_divergences" {
  let tree1 = "1111111111111111111111111111111111111111"
  let tree2 = "2222222222222222222222222222222222222222"
  let lock1 = "toolchain-lock-v1\n"
  let lock2 = "toolchain-lock-v2\n"
  let tc1 = @ev.sha256_utf8_hex(lock1)
  let tc2 = @ev.sha256_utf8_hex(lock2)
  let cmd1 = ["moon", "test", "--deny-warn"]
  let cmd2 = ["moon", "test", "--target", "js"]
  let (verified_ev1, _p1, _i1, _t1, _s1, appr_sha1, ev_bytes1) = build_verified_evidence_and_parent(
    tree1,
    tc1,
    command=cmd1,
  )
  let ev_sha1 = verified_ev1.receipt().receipt_sha256()

  // Independently run through DbosCellRunner + DbosArtifactStore capturing live tree1 & tc1
  let exit_ref : Ref[Int] = Ref(0)
  let stdout_ref : Ref[String] = Ref("real runner output\n")
  let calls : Ref[Int] = Ref(0)
  let tree_ref : Ref[String] = Ref(tree1)
  let lock_ref : Ref[String] = Ref(lock1)
  let runner = DbosCellRunner::new(
    process_service=make_deterministic_process_service(
      "moon", exit_ref, stdout_ref, calls, tree_ref, lock_ref,
    ),
  )
  let ext_store = DbosArtifactStore::new()
  let completed = match
    runner.execute_completed(
      {
        workflow_id: "wf-ext-001",
        cell_id: "cell-ext",
        subject: "Q06-09",
        command: cmd1,
        cwd: None,
        env: Map([]),
        timeout_ms: 60000L,
        execution_receipt_sha256: ev_sha1,
      },
      ext_store,
    ) {
    Ok(c) => c
    Err(e) => abort(e)
  }
  assert_eq(calls.val, 1)
  assert_eq(completed.record().execution_tree_oid, tree1)
  assert_eq(completed.record().execution_toolchain_digest, tc1)
  assert_eq(completed.record().execution_command, cmd1)
  assert_eq(completed.record().execution_receipt_sha256, ev_sha1)

  // Vary ONLY command (consistent receipt for cmd2, same tree1 & tc1) -> exact replay-command-divergence
  let (_ev_cmd2, _, _, _, _, _, ev_bytes_cmd2) = build_verified_evidence_and_parent(
    tree1, tc1, command=cmd2,
  )
  let bad_cmd_adapter = DbosReplayAdapter::new(agenda_id="w2-06-cmd-div")
  match
    bad_cmd_adapter.record_completed_run(
      completed,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_cmd2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) => {
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayCommandDivergence)
      assert_eq(kind.code(), "replay-command-divergence")
    }
    other => abort("expected ReplayCommandDivergence, got: " + @debug.to_string(other))
  }

  // Vary ONLY tree (consistent receipt for tree2, same tc1 & cmd1) -> exact replay-tree-divergence
  let (_ev_tree2, _, _, _, _, _, ev_bytes_tree2) = build_verified_evidence_and_parent(
    tree2, tc1, command=cmd1,
  )
  let bad_tree_adapter = DbosReplayAdapter::new(agenda_id="w2-06-tree-div")
  match
    bad_tree_adapter.record_completed_run(
      completed,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_tree2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) => {
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayTreeDivergence)
      assert_eq(kind.code(), "replay-tree-divergence")
    }
    other => abort("expected ReplayTreeDivergence, got: " + @debug.to_string(other))
  }

  // Vary ONLY toolchain (consistent receipt for tc2, same tree1 & cmd1) -> exact replay-toolchain-divergence
  let (_ev_tc2, _, _, _, _, _, ev_bytes_tc2) = build_verified_evidence_and_parent(
    tree1, tc2, command=cmd1,
  )
  let bad_tc_adapter = DbosReplayAdapter::new(agenda_id="w2-06-tc-div")
  match
    bad_tc_adapter.record_completed_run(
      completed,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_tc2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) => {
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayToolchainDivergence)
      assert_eq(kind.code(), "replay-toolchain-divergence")
    }
    other => abort("expected ReplayToolchainDivergence, got: " + @debug.to_string(other))
  }

  // Vary ONLY receipt (same tree1, tc1, cmd1, different timestamp -> different receipt_sha256) -> exact replay-receipt-divergence
  let (_ev_rcpt2, _, _, _, _, _, ev_bytes_rcpt2) = build_verified_evidence_and_parent(
    tree1, tc1, command=cmd1, finished_at="2026-12-19T12:00:59Z",
  )
  let bad_rcpt_adapter = DbosReplayAdapter::new(agenda_id="w2-06-rcpt-div")
  match
    bad_rcpt_adapter.record_completed_run(
      completed,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_rcpt2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) => {
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayReceiptDivergence)
      assert_eq(kind.code(), "replay-receipt-divergence")
    }
    other => abort("expected ReplayReceiptDivergence, got: " + @debug.to_string(other))
  }

  // Untouched valid entry succeeds and verifies across interfaces
  let adapter = DbosReplayAdapter::new(agenda_id="completed-store-agenda")
  assert_true(
    adapter.record_completed_run(
      completed,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes1,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    )
    is Ok(_),
  )
  let cell : @coord.UnifiedCell = {
    cell_id: "cell-ext",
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
  assert_true(
    @coord.close_unified_cell_with_verifier(
      cell,
      @coord.AuditApproval::Approved(audit_receipt_sha256=appr_sha1),
      adapter,
      tree1,
      tc1,
    )
    is Ok(_),
  )
  let claim : @rt.ReplayClaim = {
    tree_oid: tree1,
    toolchain_digest: tc1,
    subject: "Q06-09",
    command: cmd1,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha1,
  }
  assert_true(@rt.verify_replay_via_interface(adapter, claim) is Ok(_))
}
