///| Native OS process execution & live replay tests for `DbosReplayAdapter` (`W2-06`).
/// Executes real commands in a real temporary git repository through
/// `@hp.real_process_service()`, capturing live `git rev-parse HEAD^{tree}` and
/// live `toolchain.lock` SHA-256 at run time (never hardcoded commit IDs or fabricated logs).

///|
fn native_run_or_abort(
  proc : @rt.ProcessService,
  program : String,
  args : Array[String],
  cwd : String?,
) -> String {
  match (proc.exec)({ program, args, cwd, env: Map([]), timeout_ms: 10000L }) {
    @rt.Outcome::Success(out) => {
      if out.exit_code != 0 {
        abort(
          "native helper failed: " +
          program +
          " exit=" +
          out.exit_code.to_string() +
          " stderr=" +
          out.stderr,
        )
      }
      out.stdout
    }
    other => abort("native helper exec error: " + @debug.to_string(other))
  }
}

///|
fn native_trim(s : String) -> String {
  let mut end = s.length()
  while end > 0 {
    let c = s.code_unit_at(end - 1).to_int()
    if c == 10 || c == 13 || c == 32 || c == 9 {
      end = end - 1
    } else {
      break
    }
  }
  s[:end].to_owned()
}

///|
fn setup_temp_git_repo(
  proc : @rt.ProcessService,
  tc_content : String,
  app_content : String,
) -> (String, String, String) {
  let repo = native_trim(
    native_run_or_abort(proc, "mktemp", ["-d", "/tmp/sf-w206-repo-XXXXXX"], None),
  )
  ignore(native_run_or_abort(proc, "git", ["init", "-q"], Some(repo)))
  ignore(native_run_or_abort(proc, "git", ["config", "user.name", "Test Runner"], Some(repo)))
  ignore(native_run_or_abort(proc, "git", ["config", "user.email", "test@example.com"], Some(repo)))
  ignore(
    native_run_or_abort(
      proc,
      "/bin/sh",
      [
        "-c",
        "printf '%s' \"$1\" > toolchain.lock && printf '%s' \"$2\" > app.txt",
        "sh",
        tc_content,
        app_content,
      ],
      Some(repo),
    ),
  )
  ignore(native_run_or_abort(proc, "git", ["add", "toolchain.lock", "app.txt"], Some(repo)))
  ignore(native_run_or_abort(proc, "git", ["commit", "-q", "-m", "initial"], Some(repo)))
  let tree = native_trim(
    native_run_or_abort(proc, "git", ["rev-parse", "HEAD^{tree}"], Some(repo)),
  )
  let tc = @ev.sha256_utf8_hex(tc_content)
  (repo, tree, tc)
}

///|
test "w2_06_native_real_process_execution_and_live_replay_closes_cell_and_rejects_divergence" {
  let proc = @hp.real_process_service()
  let tc_content = "# test toolchain lock v1\nmoon = \"1.0.0-rc2\"\n"
  let (repo, tree, tc) = setup_temp_git_repo(proc, tc_content, "v1\n")
  defer {
    ignore(
      (proc.exec)({
        program: "rm",
        args: ["-rf", repo],
        cwd: None,
        env: Map([]),
        timeout_ms: 5000L,
      }),
    )
  }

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
    process_service=proc,
    cwd=Some(repo),
  )
  let spec : @rt.CellRunSpec = {
    workflow_id: "wf-native-real-001",
    cell_id: "cell-native-real",
    subject: "Q06-09",
    command: real_cmd,
    cwd: Some(repo),
    env: Map([]),
    timeout_ms: 10000L,
    execution_receipt_sha256: ev_sha,
  }

  // Real OS execution via CellRunner + ArtifactStore capturing live HEAD^{tree} and toolchain.lock
  let entry = match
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
    Err(err) => abort("real OS execute_and_record failed: " + err.message())
  }
  assert_eq(entry.exit_code, 0)
  assert_true(entry.completed)
  assert_eq(entry.tree_oid, tree)
  assert_eq(entry.toolchain_digest, tc)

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
    process_service=proc,
    cwd=Some(repo),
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
      assert_eq(field, "replay-observations-divergence")
    other =>
      abort(
        "expected ReplayDiverged(replay-observations-divergence), got: " +
        @debug.to_string(other),
      )
  }
}

///|
test "w2_06_r3_native_single_field_divergence_in_real_git_repo_command_tree_toolchain_receipt" {
  let proc = @hp.real_process_service()
  let tc1_content = "# silverfire lock v1\nmoon = \"1.0.0-rc2\"\n"
  let tc2_content = "# silverfire lock v2\nmoon = \"1.0.0-rc3\"\n"
  let (repo, tree1, tc1) = setup_temp_git_repo(proc, tc1_content, "v1\n")
  defer {
    ignore(
      (proc.exec)({
        program: "rm",
        args: ["-rf", repo],
        cwd: None,
        env: Map([]),
        timeout_ms: 5000L,
      }),
    )
  }
  let tc2 = @ev.sha256_utf8_hex(tc2_content)
  let cmd1 = ["/bin/sh", "-c", "printf 'w206-single-field-ok\\n'"]
  let cmd2 = ["/bin/sh", "-c", "printf 'w206-other-cmd\\n'"]

  // Build ONE valid receipt for (tree1, tc1, cmd1)
  let (verified_ev1, _, _, _, _, _, ev_bytes1) = build_verified_evidence_and_parent(
    tree1,
    tc1,
    command=cmd1,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
  )
  let ev_sha1 = verified_ev1.receipt().receipt_sha256()

  // Execute ONCE in repo at (tree1, tc1, cmd1) -> captures live execution identity at run time!
  let runner = DbosCellRunner::new(process_service=proc)
  let store = DbosArtifactStore::new()
  let completed1 = match
    runner.execute_completed(
      {
        workflow_id: "wf-single-001",
        cell_id: "cell-single-001",
        subject: "Q06-09",
        command: cmd1,
        cwd: Some(repo),
        env: Map([]),
        timeout_ms: 10000L,
        execution_receipt_sha256: ev_sha1,
      },
      store,
    ) {
    Ok(c) => c
    Err(e) => abort("execute_completed failed: " + e)
  }
  assert_eq(completed1.record().execution_tree_oid, tree1)
  assert_eq(completed1.record().execution_toolchain_digest, tc1)
  assert_eq(completed1.record().execution_command, cmd1)
  assert_eq(completed1.record().execution_receipt_sha256, ev_sha1)

  // 1. Untouched valid entry -> PASSES (both completed-run adapter and live-replay adapter)
  let ok_adapter = DbosReplayAdapter::with_process_service(
    agenda_id="w206-ok",
    process_service=proc,
    cwd=Some(repo),
  )
  assert_true(
    ok_adapter.record_completed_run(
      completed1,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes1,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    )
    is Ok(_),
  )
  let valid_claim : @rt.ReplayClaim = {
    tree_oid: tree1,
    toolchain_digest: tc1,
    subject: "Q06-09",
    command: cmd1,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha1,
  }
  assert_true(@rt.verify_replay_via_interface(ok_adapter, valid_claim) is Ok(_))

  // 2. Vary ONLY command -> exact replay-command-divergence (both import & live replay claim)
  let (_ev_cmd2, _, _, _, _, _, ev_bytes_cmd2) = build_verified_evidence_and_parent(
    tree1,
    tc1,
    command=cmd2,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
  )
  let cmd_adapter = DbosReplayAdapter::new(agenda_id="w206-var-cmd")
  match
    cmd_adapter.record_completed_run(
      completed1,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_cmd2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) =>
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayCommandDivergence)
    other => abort("expected ReplayCommandDivergence, got: " + @debug.to_string(other))
  }
  match
    @rt.ReplayVerifier::verify_replay_claim(ok_adapter, { ..valid_claim, command: cmd2 }) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-command-divergence")
    other =>
      abort(
        "expected replay-command-divergence, got: " + @debug.to_string(other),
      )
  }

  // 3. Vary ONLY tree (commit 2 changes only app.txt -> new live tree2, same tc1, same cmd1)
  ignore(
    native_run_or_abort(
      proc,
      "/bin/sh",
      ["-c", "printf 'v2\n' > app.txt"],
      Some(repo),
    ),
  )
  ignore(native_run_or_abort(proc, "git", ["add", "app.txt"], Some(repo)))
  ignore(native_run_or_abort(proc, "git", ["commit", "-q", "-m", "commit2"], Some(repo)))
  let tree2 = native_trim(
    native_run_or_abort(proc, "git", ["rev-parse", "HEAD^{tree}"], Some(repo)),
  )
  assert_true(tree2 != tree1)
  let (verified_ev2, _, _, _, _, _, ev_bytes_tree2) = build_verified_evidence_and_parent(
    tree2,
    tc1,
    command=cmd1,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
  )
  let ev_sha2 = verified_ev2.receipt().receipt_sha256()

  // 3a. Pairing completed run from tree1 with consistent receipt for tree2 MUST fail with exact replay-tree-divergence!
  let tree_adapter = DbosReplayAdapter::new(agenda_id="w206-var-tree")
  match
    tree_adapter.record_completed_run(
      completed1,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_tree2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) =>
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayTreeDivergence)
    other => abort("expected ReplayTreeDivergence, got: " + @debug.to_string(other))
  }
  // 3b. Live replay on repo (now at tree2) against tree1 entry MUST fail with exact replay-tree-divergence!
  match @rt.ReplayVerifier::verify_replay_claim(ok_adapter, valid_claim) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-tree-divergence")
    other =>
      abort("expected replay-tree-divergence on live repo move, got: " + @debug.to_string(other))
  }

  // 4. Vary ONLY toolchain (record valid run at tree2+tc1, then modify toolchain.lock in working tree -> live tc2, same tree2)
  let tc_live_adapter = DbosReplayAdapter::with_process_service(
    agenda_id="w206-var-tc-live",
    process_service=proc,
    cwd=Some(repo),
  )
  assert_true(
    tc_live_adapter.execute_and_record(
      {
        workflow_id: "wf-tree2-tc1",
        cell_id: "cell-tree2-tc1",
        subject: "Q06-09",
        command: cmd1,
        cwd: Some(repo),
        env: Map([]),
        timeout_ms: 10000L,
        execution_receipt_sha256: ev_sha2,
      },
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_tree2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    )
    is Ok(_),
  )
  // 4a. Pairing completed run from tc1 with consistent receipt for tc2 -> exact replay-toolchain-divergence!
  let (_ev_tc2, _, _, _, _, _, ev_bytes_tc2) = build_verified_evidence_and_parent(
    tree1,
    tc2,
    command=cmd1,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
  )
  let tc_import_adapter = DbosReplayAdapter::new(agenda_id="w206-var-tc-import")
  match
    tc_import_adapter.record_completed_run(
      completed1,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_tc2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) =>
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayToolchainDivergence)
    other =>
      abort("expected ReplayToolchainDivergence, got: " + @debug.to_string(other))
  }
  // 4b. Edit toolchain.lock in working tree (HEAD^{tree} stays tree2!) -> live replay fails with exact replay-toolchain-divergence!
  ignore(
    native_run_or_abort(
      proc,
      "/bin/sh",
      ["-c", "printf '%s' \"$1\" > toolchain.lock", "sh", tc2_content],
      Some(repo),
    ),
  )
  let tree2_claim : @rt.ReplayClaim = {
    tree_oid: tree2,
    toolchain_digest: tc1,
    subject: "Q06-09",
    command: cmd1,
    expected_result: @rt.EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: ev_sha2,
  }
  match @rt.ReplayVerifier::verify_replay_claim(tc_live_adapter, tree2_claim) {
    @rt.ReplayCheckOutcome::ReplayDiverged(field~, ..) =>
      assert_eq(field, "replay-toolchain-divergence")
    other =>
      abort(
        "expected replay-toolchain-divergence on live lock edit, got: " +
        @debug.to_string(other),
      )
  }

  // 5. Vary ONLY receipt (same tree1, tc1, cmd1, different finished_at -> different receipt_sha256)
  let (_ev_rcpt2, _, _, _, _, _, ev_bytes_rcpt2) = build_verified_evidence_and_parent(
    tree1,
    tc1,
    command=cmd1,
    exit_code=0,
    result=@ev.EvidenceStatus::Passed,
    finished_at="2026-12-19T12:00:59Z",
  )
  let rcpt_adapter = DbosReplayAdapter::new(agenda_id="w206-var-rcpt")
  match
    rcpt_adapter.record_completed_run(
      completed1,
      row="Q06-09",
      method_name="unit-test",
      backend="moon-test",
      raw_receipt_bytes=ev_bytes_rcpt2,
      observed_result=@ev.EvidenceStatus::Passed,
      observed_level=@ev.EvidenceLevel::L0,
    ) {
    Err(DbosReplayError::Diverged(kind~, ..)) =>
      assert_eq(kind, @rt.ReplayDivergenceKind::ReplayReceiptDivergence)
    other =>
      abort("expected ReplayReceiptDivergence, got: " + @debug.to_string(other))
  }

  // Restore toolchain.lock to tc1 -> live replay on (tree2, tc1, cmd1) passes again!
  ignore(
    native_run_or_abort(
      proc,
      "/bin/sh",
      ["-c", "printf '%s' \"$1\" > toolchain.lock", "sh", tc1_content],
      Some(repo),
    ),
  )
  assert_true(@rt.verify_replay_via_interface(tc_live_adapter, tree2_claim) is Ok(_))
}
