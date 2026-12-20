///|
/// Wave 4 follow-up whitebox tests for `gate.mbt` (`W4-05`, `W4-06`):
/// strict checker-owned log-outcome validation across EasyCrypt and all
/// Jasmin observation slots.

///|
test "W4-05 fu negative controls: reject failed EasyCrypt execution_log, multi-line failure, missing discharge marker, missing theorem path, and non-zero admits" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let extracted_ec_sha = match rs.get_raw("candidate/extracted.ec") {
    Some(b) => @ev.sha256_bytes_hex(b)
    None => abort("missing candidate/extracted.ec in fixture")
  }
  let ref_ec_rd : @ev.ReadEntry = {
    path: cfg.frozen_reference_ec_path,
    sha256: cfg.frozen_reference_ec_sha256,
  }
  let extracted_ec_rd : @ev.ReadEntry = {
    path: "candidate/extracted.ec",
    sha256: extracted_ec_sha,
  }
  let equiv_thm_rd : @ev.ReadEntry = {
    path: "candidate/equiv_proof.ec",
    sha256: cfg.expected_equiv_theorem_sha256,
  }
  let ec_bin_rd : @ev.ReadEntry = {
    path: cfg.pinned_easycrypt_binary_path,
    sha256: cfg.pinned_easycrypt_sha256,
  }
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: cfg.frozen_reference_jazz_path,
    sha256: cfg.frozen_reference_jazz_sha256,
    kind: "jasmin-reference",
  }

  let run_with_ec_log = fn(log_text : String) -> RewriteGateResult {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      log_text,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-04",
      backend="easycrypt",
      method_name="easycrypt-equiv-proof",
      result=@ev.Proved,
      evidence_level=@ev.L2,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reference_subject=Some(ref_sub),
      reads=[ref_ec_rd, extracted_ec_rd, equiv_thm_rd, ec_bin_rd],
      attachments=[log_ref],
      parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
      tool_override=Some("easycrypt"),
      command_override=Some(["easycrypt", "-check", "candidate/equiv_proof.ec"]),
      extra_extensions=[
        {
          key: "x-jasmin.equiv-goal-name",
          value: @ev.ExtString(cfg.expected_equiv_goal_name),
        },
        {
          key: "x-jasmin.equiv-theorem-sha256",
          value: @ev.ExtString(cfg.expected_equiv_theorem_sha256),
        },
      ],
    )
    evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: env },
      },
      { ..cand, easycrypt_equiv_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
  }

  // 1. Astra exact W4-05 probe: "PROOF FAILED: noncrypto_bounded_checksum_step_equiv"
  let res_astra = run_with_ec_log(
    "PROOF FAILED: " + cfg.expected_equiv_goal_name,
  )
  assert_false(res_astra.accepted)
  assert_eq(res_astra.status, GateRejected)
  assert_eq(res_astra.verdict, @ev.Failed)
  assert_eq(res_astra.evidence_level, @ev.L0)
  assert_true(
    has_diagnostic_prefix(res_astra.diagnostics, "Q12-04[failed-execution-log]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res_astra.diagnostics,
      "Q12-04[missing-execution-attestation]",
    ),
  )

  // 2. Multi-line EasyCrypt logs: valid header line + failure/unsoundness/non-zero-exit line
  let valid_line = "easycrypt: checked candidate/equiv_proof.ec — proved " +
    cfg.expected_equiv_goal_name
  let bad_lines : Array[String] = [
    valid_line + "\nERROR: proof check aborted",
    valid_line + "\nerr: subgoal unclosed",
    valid_line + "\nadmitted goal",
    valid_line + "\nsorry",
    valid_line + "\naxiom bypassed",
    valid_line + "\ntimed out after 120s",
    valid_line + "\nno proof ran",
    valid_line + "\ndid not run",
    valid_line + "\nnot proved",
    valid_line + "\ncounterexample found",
    valid_line + "\nexit 1",
    valid_line + "\nexit_code=1",
    valid_line + "\nrc=2",
    valid_line + "\nstatus=1",
    valid_line + "\n(10 admits)",
    valid_line + "\n0 errors, 1 failure",
    valid_line + "\nPROOF_FAILED",
  ]
  for bad_log in bad_lines {
    let res = run_with_ec_log(bad_log)
    assert_false(res.accepted)
    assert_eq(res.status, GateRejected)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[failed-execution-log]"),
    )
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // 3. Missing positive discharge marker (mentions .ec path and goal name, but no proved/qed/verified/checked/discharged)
  let res_no_discharge = run_with_ec_log(
    "easycrypt: candidate/equiv_proof.ec " + cfg.expected_equiv_goal_name,
  )
  assert_false(res_no_discharge.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_no_discharge.diagnostics,
      "Q12-04[failed-execution-log]",
    ),
  )
  assert_true(
    has_diagnostic_prefix(
      res_no_discharge.diagnostics,
      "Q12-04[missing-execution-attestation]",
    ),
  )

  // 4. Missing .ec theorem path/basename (mentions goal and proved, but never references equiv_proof.ec)
  let res_no_path = run_with_ec_log(
    "easycrypt: proved " + cfg.expected_equiv_goal_name,
  )
  assert_false(res_no_path.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_no_path.diagnostics,
      "Q12-04[failed-execution-log]",
    ),
  )
  assert_true(
    has_diagnostic_prefix(
      res_no_path.diagnostics,
      "Q12-04[missing-execution-attestation]",
    ),
  )

  // 5. Positive control: valid discharge with zero-count summaries + exit_code=0 passes at L2
  let res_ok = run_with_ec_log(
    "easycrypt: checked candidate/equiv_proof.ec — proved " +
    cfg.expected_equiv_goal_name +
    " (0 admits, 0 errors, exit_code=0)",
  )
  assert_true(res_ok.accepted)
  assert_eq(res_ok.status, GateAccepted)
  assert_eq(res_ok.verdict, @ev.Proved)
  assert_eq(res_ok.evidence_level, @ev.L2)
}
