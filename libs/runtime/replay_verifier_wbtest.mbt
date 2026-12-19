///| Unit tests for core `ReplayVerifier` interface in `libs/runtime` (`Q06-09`).

///|
priv struct StubCoreReplayVerifier {
  outcome : ReplayCheckOutcome
}

///|
impl ReplayVerifier for StubCoreReplayVerifier with verify_replay_claim(
  self,
  _claim,
) {
  self.outcome
}

///|
test "q06_09_core_replay_verifier_accepts_verified_match_and_rejects_divergence_or_tamper" {
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let tc = replay_sha256_bytes_hex(b"toolchain-lock-v1")
  let rcpt_sha = replay_sha256_bytes_hex(b"receipt-bytes-v1")
  let log_bytes = b"replay stdout: Total tests: 56, passed: 56, failed: 0."
  let log_sha = replay_sha256_bytes_hex(log_bytes)

  let claim : ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: tc,
    subject: "Q06-09",
    command: ["moon", "test", "--deny-warn"],
    expected_result: EvidenceStatus::Passed,
    expected_level: "L0",
    evidence_receipt_sha256: rcpt_sha,
  }

  // Positive: matching replay with authentic SHA-256 log bytes
  let ok_v : StubCoreReplayVerifier = {
    outcome: ReplayMatched(
      tree_oid=tree,
      toolchain_digest=tc,
      result=EvidenceStatus::Passed,
      evidence_level="L0",
      replay_log_bytes=log_bytes,
      replay_log_sha256=log_sha,
    ),
  }
  assert_true(verify_replay_via_interface(ok_v, claim) is Ok(_))

  // Negative 1: tampered replay_log_sha256 rejected independently
  let tampered_v : StubCoreReplayVerifier = {
    outcome: ReplayMatched(
      tree_oid=tree,
      toolchain_digest=tc,
      result=EvidenceStatus::Passed,
      evidence_level="L0",
      replay_log_bytes=b"tampered log bytes",
      replay_log_sha256=log_sha,
    ),
  }
  assert_true(verify_replay_via_interface(tampered_v, claim) is Err(_))

  // Negative 2: diverged tree_oid rejected
  let bad_tree_v : StubCoreReplayVerifier = {
    outcome: ReplayMatched(
      tree_oid="0000000000000000000000000000000000000000",
      toolchain_digest=tc,
      result=EvidenceStatus::Passed,
      evidence_level="L0",
      replay_log_bytes=log_bytes,
      replay_log_sha256=log_sha,
    ),
  }
  assert_true(verify_replay_via_interface(bad_tree_v, claim) is Err(_))

  // Negative 3: explicit ReplayDiverged rejected
  let div_v : StubCoreReplayVerifier = {
    outcome: ReplayDiverged(
      field="result",
      expected="passed",
      actual="failed",
      replay_log_sha256=log_sha,
    ),
  }
  assert_true(verify_replay_via_interface(div_v, claim) is Err(_))

  // Negative 4: empty subject or empty command rejected before match
  let empty_subj_claim : ReplayClaim = { ..claim, subject: "" }
  assert_true(verify_replay_via_interface(ok_v, empty_subj_claim) is Err(_))
  let empty_cmd_claim : ReplayClaim = { ..claim, command: [] }
  assert_true(verify_replay_via_interface(ok_v, empty_cmd_claim) is Err(_))
}

///|
test "w2_06_cell_run_record_identity_checks_report_exact_single_field_divergences" {
  let tree1 = "1111111111111111111111111111111111111111"
  let tree2 = "2222222222222222222222222222222222222222"
  let tc1 = replay_sha256_bytes_hex(b"toolchain-lock-v1")
  let tc2 = replay_sha256_bytes_hex(b"toolchain-lock-v2")
  let rcpt1 = replay_sha256_bytes_hex(b"receipt-1")
  let rcpt2 = replay_sha256_bytes_hex(b"receipt-2")
  let cmd1 = ["moon", "test", "--deny-warn"]
  let cmd2 = ["moon", "test", "--target", "js"]
  let log_bytes = b"run log"
  let log_sha = replay_sha256_bytes_hex(log_bytes)

  let rec : CellRunRecord = {
    workflow_id: "wf-1",
    cell_id: "cell-1",
    subject: "Q06-09",
    execution_command: cmd1,
    execution_tree_oid: tree1,
    execution_toolchain_digest: tc1,
    execution_receipt_sha256: rcpt1,
    exit_code: 0,
    stdout: "ok\n",
    stderr: "",
    log_bytes,
    log_sha256: log_sha,
    completed: true,
  }

  // Untouched valid record passes (both raw and tc:sha256:-prefixed toolchain)
  assert_true(
    verify_cell_run_identity(
      rec,
      expected_command=cmd1,
      expected_tree_oid=tree1,
      expected_toolchain_digest=tc1,
      expected_receipt_sha256=rcpt1,
    )
    is Ok(_),
  )
  assert_true(
    verify_cell_run_identity(
      rec,
      expected_command=cmd1,
      expected_tree_oid=tree1,
      expected_toolchain_digest="tc:sha256:" + tc1,
      expected_receipt_sha256=rcpt1,
    )
    is Ok(_),
  )

  // Vary ONLY command -> exact replay-command-divergence
  match
    verify_cell_run_identity(
      rec,
      expected_command=cmd2,
      expected_tree_oid=tree1,
      expected_toolchain_digest=tc1,
      expected_receipt_sha256=rcpt2,
    ) {
    Err(k) => {
      assert_eq(k, ReplayDivergenceKind::ReplayCommandDivergence)
      assert_eq(k.code(), "replay-command-divergence")
    }
    Ok(_) => abort("expected ReplayCommandDivergence")
  }

  // Vary ONLY tree -> exact replay-tree-divergence
  match
    verify_cell_run_identity(
      rec,
      expected_command=cmd1,
      expected_tree_oid=tree2,
      expected_toolchain_digest=tc1,
      expected_receipt_sha256=rcpt2,
    ) {
    Err(k) => {
      assert_eq(k, ReplayDivergenceKind::ReplayTreeDivergence)
      assert_eq(k.code(), "replay-tree-divergence")
    }
    Ok(_) => abort("expected ReplayTreeDivergence")
  }

  // Vary ONLY toolchain -> exact replay-toolchain-divergence
  match
    verify_cell_run_identity(
      rec,
      expected_command=cmd1,
      expected_tree_oid=tree1,
      expected_toolchain_digest=tc2,
      expected_receipt_sha256=rcpt2,
    ) {
    Err(k) => {
      assert_eq(k, ReplayDivergenceKind::ReplayToolchainDivergence)
      assert_eq(k.code(), "replay-toolchain-divergence")
    }
    Ok(_) => abort("expected ReplayToolchainDivergence")
  }

  // Vary ONLY receipt -> exact replay-receipt-divergence
  match
    verify_cell_run_identity(
      rec,
      expected_command=cmd1,
      expected_tree_oid=tree1,
      expected_toolchain_digest=tc1,
      expected_receipt_sha256=rcpt2,
    ) {
    Err(k) => {
      assert_eq(k, ReplayDivergenceKind::ReplayReceiptDivergence)
      assert_eq(k.code(), "replay-receipt-divergence")
    }
    Ok(_) => abort("expected ReplayReceiptDivergence")
  }
}
