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

  // 2. Multi-line EasyCrypt logs: valid terminal line + trailing failure/unsoundness/non-zero-exit line
  let valid_line = "easycrypt: checked candidate/equiv_proof.ec proved " +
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

  // 5. Positive control: exact canonical discharge with optional exit_code=0 passes at L2
  let res_ok = run_with_ec_log(
    "easycrypt: checked candidate/equiv_proof.ec proved " +
    cfg.expected_equiv_goal_name +
    " exit_code=0",
  )
  assert_true(res_ok.accepted)
  assert_eq(res_ok.status, GateAccepted)
  assert_eq(res_ok.verdict, @ev.Proved)
  assert_eq(res_ok.evidence_level, @ev.L2)
}

///|
test "W4-06 fu negative controls: reject failed/unattested logs across doit, build_1, build_2, sct, checksafety, erasure, jasmin2ec, and hardware-diff-test" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_asm_sha = @ev.sha256_utf8_hex(cand.candidate_asm_source)
  let extracted_ec_sha = match rs.get_raw("candidate/extracted.ec") {
    Some(b) => @ev.sha256_bytes_hex(b)
    None => abort("missing candidate/extracted.ec in fixture")
  }
  let cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
  let cand_bin_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand.candidate_artifact_sha256,
  }
  let jasminc_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasminc_binary_path,
    sha256: cfg.pinned_jasminc_sha256,
  }
  let j2ec_bin_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasmin2ec_binary_path,
    sha256: cfg.pinned_jasmin2ec_sha256,
  }
  let ok_build_cmd = [
    "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
    "candidate/rewrite.s", "candidate/rewrite.jazz",
  ]

  // 1. Astra exact W4-06 probe 1: jasmin-ct --doit log = "FAILED: no check ran" (+ command-echo, negation & wrong path)
  for bad_doit_txt in [
    "FAILED: no check ran",
    "jasmin-ct --doit candidate/rewrite.jazz",
    "jasmin-ct: --doit candidate/rewrite.jazz not ok",
    "jasmin-ct: --doit candidate/other.jazz constant-time passed",
    "jasmin-ct: --doit candidate/rewrite.jazz constant-time passed\nexit_code=1",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_doit_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-05",
      backend="jasmin-ct",
      method_name="jasmin-ct-doit",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-ct"),
      command_override=Some(["jasmin-ct", "--doit", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_doit: env },
      },
      { ..cand, jasmin_ct_doit_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_eq(res.status, GateRejected)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(has_diagnostic_prefix(res.diagnostics, "Q12-05[failed-ct-log]"))
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // 1b. Multi-attachment log smuggling (passing execution_log + failing execution_log.txt) MUST fail closed
  let ok_doit_att = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-ct --doit candidate/rewrite.jazz constant-time passed",
  )
  let bad_doit_att2 = att.store_utf8(
    name="execution_log.txt",
    media_type="text/plain",
    "FAILED: no check ran",
  )
  let (smug_raw, smug_env) = wb_make_obs_receipt(
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reads=[cand_rd],
    attachments=[ok_doit_att, bad_doit_att2],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--doit", "candidate/rewrite.jazz"]),
  )
  let res_smug = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_doit: smug_env,
      },
    },
    { ..cand, jasmin_ct_doit_receipt: Some(smug_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_smug.accepted)
  assert_true(
    has_diagnostic_prefix(res_smug.diagnostics, "Q12-05[failed-ct-log]"),
  )

  // 2. Astra exact W4-06 probe 2: build_1 log = "FAILED: no build ran" (+ command-echo & wrong path)
  for bad_b1_txt in [
    "FAILED: no build ran",
    "jasminc -o candidate/rewrite.s candidate/rewrite.jazz",
    "jasminc: compiled candidate/other.jazz -> candidate/other.s",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s\nERROR: abort",
  ] {
    let log_ref = att.store_utf8(
      name="build_log",
      media_type="text/plain",
      bad_b1_txt,
    )
    let (raw, env) = wb_make_build_receipt(
      tree=cfg.expected_tree_oid,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      cand_rd,
      jasminc_rd,
      build_env_id=cfg.build_env_id,
      stack_zero_mode=cfg.reference_stack_zero_mode,
      compile_flags=cfg.reference_compile_flags,
      emitted_asm_sha256=cand_asm_sha,
      emitted_binary_sha256=cand.candidate_artifact_sha256,
      run_id="build-1-bad-log",
      nonce="nonce-b1-bad",
      started_at="2026-12-20T04:10:01Z",
      attachments=[log_ref],
      tool_override=Some("jasminc"),
      command_override=Some(ok_build_cmd),
    )
    let res = evaluate_rewrite_gate(
      { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, build_1: env } },
      { ..cand, build_receipt_1: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_eq(res.status, GateRejected)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-12[failed-build-log]"),
    )
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-12[missing-build-attestation]",
      ),
    )
  }

  // 3. build_2 failed log -> Q12-12[failed-build-log] + Q12-12[missing-build-attestation]
  let bad_b2_log = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s\nexit 1",
  )
  let (b2_raw, b2_env) = wb_make_build_receipt(
    tree=cfg.expected_tree_oid,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    cand_rd,
    jasminc_rd,
    build_env_id=cfg.build_env_id,
    stack_zero_mode=cfg.reference_stack_zero_mode,
    compile_flags=cfg.reference_compile_flags,
    emitted_asm_sha256=cand_asm_sha,
    emitted_binary_sha256=cand.candidate_artifact_sha256,
    run_id="build-2-bad-log",
    nonce="nonce-b2-bad",
    started_at="2026-12-20T04:10:09Z",
    attachments=[bad_b2_log],
    tool_override=Some("jasminc"),
    command_override=Some(ok_build_cmd),
  )
  let res_b2 = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, build_2: b2_env } },
    { ..cand, build_receipt_2: Some(b2_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_b2.accepted)
  assert_true(
    has_diagnostic_prefix(res_b2.diagnostics, "Q12-12[failed-build-log]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res_b2.diagnostics,
      "Q12-12[missing-build-attestation]",
    ),
  )

  // 4. jasmin-ct --sct failed/unattested logs -> Q12-06[failed-sct-log] + Q12-04[missing-execution-attestation]
  for bad_sct_txt in [
    "FAILED: speculative leak violation",
    "jasmin-ct --sct candidate/rewrite.jazz",
    "jasmin-ct: --sct candidate/other.jazz speculative passed",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_sct_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-06",
      backend="jasmin-ct",
      method_name="jasmin-ct-sct",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-ct"),
      command_override=Some(["jasmin-ct", "--sct", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_sct: env },
      },
      { ..cand, jasmin_ct_sct_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_true(has_diagnostic_prefix(res.diagnostics, "Q12-06[failed-sct-log]"))
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // 5. jasmin-checksafety failed/unattested logs -> Q12-07[failed-safety-log] + Q12-04[missing-execution-attestation]
  for bad_safe_txt in [
    "FAILED: out-of-bounds memory violation",
    "jasmin-checksafety candidate/rewrite.jazz",
    "jasmin-checksafety: candidate/other.jazz safety passed",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_safe_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-07",
      backend="jasmin-checksafety",
      method_name="jasmin-checksafety",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-checksafety"),
      command_override=Some(["jasmin-checksafety", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin_checksafety: env,
        },
      },
      { ..cand, jasmin_checksafety_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-07[failed-safety-log]"),
    )
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // 6. binary-erasure-check failed/unattested logs -> Q12-10[failed-erasure-log] + Q12-04[missing-execution-attestation]
  for bad_erase_txt in [
    "ERROR: stack secret not erased",
    "binary-erasure candidate/rewrite.o",
    "binary-erasure: candidate/other.o erasure verified",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_erase_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-10",
      backend="binary-erasure",
      method_name="binary-erasure-check",
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand.candidate_artifact_sha256,
      reads=[cand_bin_rd],
      attachments=[log_ref],
      tool_override=Some("binary-erasure"),
      command_override=Some(["binary-erasure", "--check", "candidate/rewrite.o"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, binary_erasure: env },
      },
      { ..cand, binary_erasure_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-10[failed-erasure-log]"),
    )
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // 7. jasmin2ec-extract failed/unattested logs -> Q12-04[failed-execution-log]
  for bad_j2ec_txt in [
    "FAILED: extraction aborted",
    "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec\nerr: exit 1",
    "jasmin2ec candidate/rewrite.jazz",
    "jasmin2ec: extracted candidate/other.jazz -> candidate/other.ec",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_j2ec_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-04",
      backend="jasmin2ec",
      method_name="jasmin2ec-extract",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd, j2ec_bin_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin2ec"),
      command_override=Some([
        "jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz",
      ]),
      extra_extensions=[
        {
          key: "x-jasmin.extracted-ec-sha256",
          value: @ev.ExtString(extracted_ec_sha),
        },
      ],
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin2ec_extract: env,
        },
      },
      { ..cand, jasmin2ec_extract_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res.accepted)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[failed-execution-log]"),
    )
  }

  // 8. hardware-diff-test failed/unattested logs -> Q12-11[failed-diff-log]
  let (cfg_ni, cand_ni, gv_ni, att_ni, rs_ni) = wb_make_valid_pair(
    wb_cand_jazz_new_instr(),
  )
  let ni_ref_rd : @ev.ReadEntry = {
    path: cfg_ni.frozen_reference_binary_path,
    sha256: cfg_ni.frozen_reference_binary_sha256,
  }
  let ni_cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_ni.candidate_artifact_sha256,
  }
  for bad_hw_txt in [
    "FAILED: counterexample mismatch on RORX_64",
    "hardware-diff-test candidate/rewrite.o",
    "hardware-diff-test: passed 10000 vectors\nstatus=1",
  ] {
    let hw_log = att_ni.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_hw_txt,
    )
    let (hw_raw, hw_env) = wb_make_obs_receipt(
      row="Q12-14",
      backend="hardware-diff-test",
      method_name="hardware-diff-test",
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=cfg_ni.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg_ni.expected_toolchain_digest,
      candidate_sha256=cand_ni.candidate_artifact_sha256,
      reads=[ni_ref_rd, ni_cand_rd],
      attachments=[hw_log],
      tool_override=Some("hardware-diff-test"),
      command_override=Some([
        "hardware-diff-test",
        cfg_ni.frozen_reference_binary_path,
        "candidate/rewrite.o",
      ]),
      extra_extensions=[
        {
          key: "x-jasmin.covered_instructions",
          value: @ev.ExtStringArray(["RORX_64"]),
        },
      ],
    )
    let res_hw = evaluate_rewrite_gate(
      {
        ..cfg_ni,
        expected_envelopes: {
          ..cfg_ni.expected_envelopes,
          hw_diff_test: hw_env,
        },
      },
      { ..cand_ni, hw_diff_test_receipt: Some(hw_raw) },
      gv_ni,
      att_ni,
      read_store=Some(rs_ni),
    )
    assert_false(res_hw.accepted)
    assert_true(
      has_diagnostic_prefix(res_hw.diagnostics, "Q12-11[failed-diff-log]"),
    )
  }

  // 9. hardware-diff-test positive control passes at L2
  let hw_ok_log = att_ni.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "hardware-diff reference/noncrypto_bounded_checksum.o vs candidate/rewrite.o diff passed",
  )
  let (hw_ok_raw, hw_ok_env) = wb_make_obs_receipt(
    row="Q12-14",
    backend="hardware-diff-test",
    method_name="hardware-diff-test",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg_ni.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg_ni.expected_toolchain_digest,
    candidate_sha256=cand_ni.candidate_artifact_sha256,
    reads=[ni_ref_rd, ni_cand_rd],
    attachments=[hw_ok_log],
    tool_override=Some("hardware-diff-test"),
    command_override=Some([
      "hardware-diff-test",
      cfg_ni.frozen_reference_binary_path,
      "candidate/rewrite.o",
    ]),
    extra_extensions=[
      {
        key: "x-jasmin.covered_instructions",
        value: @ev.ExtStringArray(["RORX_64"]),
      },
    ],
  )
  let res_hw_ok = evaluate_rewrite_gate(
    {
      ..cfg_ni,
      expected_envelopes: {
        ..cfg_ni.expected_envelopes,
        hw_diff_test: hw_ok_env,
      },
    },
    { ..cand_ni, hw_diff_test_receipt: Some(hw_ok_raw) },
    gv_ni,
    att_ni,
    read_store=Some(rs_ni),
  )
  assert_true(res_hw_ok.accepted)
  assert_eq(res_hw_ok.evidence_level, @ev.L2)
}

///|
test "W4-05 fu2 closed allow-list EasyCrypt log negative and positive controls" {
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

  let run_with_ec_atts = fn(
    atts : Array[@ev.AttachmentRef],
  ) -> RewriteGateResult {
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
      attachments=atts,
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

  let run_with_ec_log = fn(log_text : String) -> RewriteGateResult {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      log_text,
    )
    run_with_ec_atts([log_ref])
  }

  let canon = "easycrypt: checked candidate/equiv_proof.ec proved " +
    cfg.expected_equiv_goal_name

  // Astra exact W4-05 fu2 probes + closed allow-list boundary controls
  let bad_logs : Array[String] = [
    canon + "\nExitCode: 1",
    canon + "\nProof unsuccessful",
    canon + "\nProcess terminated by signal 9",
    canon + "\n" + canon,
    canon + "\nStatus: something",
    canon + "\nexit_code: 0",
    canon + "\ntool: easycrypt",
    canon + " extra",
    canon + " (0 admits)",
    canon + " exit_code=0 exit_code=0",
    canon + " exit_code=1",
    "easycrypt: checked equiv_proof.ec proved " + cfg.expected_equiv_goal_name,
    "easycrypt: checked candidate/other.ec proved " +
    cfg.expected_equiv_goal_name,
    "tool: wrong_tool\n" + canon,
    "target: candidate/other.ec\n" + canon,
    "command: easycrypt --version\n" + canon,
    "exit_code: 1\n" + canon,
    "exit_code: 0",
    "   \n\t\n",
  ]
  for bad_log in bad_logs {
    let res = run_with_ec_log(bad_log)
    assert_false(res.accepted)
    assert_eq(res.status, GateRejected)
    assert_eq(res.verdict, @ev.Failed)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[failed-execution-log]"),
    )
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[unrecognized-log-record]"),
    )
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // Multi-attachment smuggling: valid execution_log + ExitCode: 1 or duplicate terminal in execution_log.txt
  let att_ok = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    canon,
  )
  let att_exit1 = att.store_utf8(
    name="execution_log.txt",
    media_type="text/plain",
    "ExitCode: 1",
  )
  let att_dup = att.store_utf8(
    name="execution_log.txt",
    media_type="text/plain",
    canon,
  )
  for pair in [[att_ok, att_exit1], [att_ok, att_dup]] {
    let res = run_with_ec_atts(pair)
    assert_false(res.accepted)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[failed-execution-log]"),
    )
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[unrecognized-log-record]"),
    )
  }

  // Positive controls: exact canonical line, optional exit_code=0, and structured AllowedHeaders before terminal
  for ok_log in [
    canon,
    canon + " exit_code=0",
    "tool: easycrypt\ntarget: candidate/equiv_proof.ec\ncommand: easycrypt -check candidate/equiv_proof.ec\nexit_code: 0\n" +
    canon,
    "tool: easycrypt\ntarget: candidate/equiv_proof.ec\ncommand: easycrypt -check candidate/equiv_proof.ec\nexit_code: 0\n" +
    canon +
    " exit_code=0\n",
  ] {
    let res_ok = run_with_ec_log(ok_log)
    assert_true(res_ok.accepted)
    assert_eq(res_ok.status, GateAccepted)
    assert_eq(res_ok.verdict, @ev.Proved)
    assert_eq(res_ok.evidence_level, @ev.L2)
  }
}

///|
test "W4-06 fu2 closed allow-list negative and positive controls across all 8 remaining observation slots" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_asm_sha = @ev.sha256_utf8_hex(cand.candidate_asm_source)
  let extracted_ec_sha = match rs.get_raw("candidate/extracted.ec") {
    Some(b) => @ev.sha256_bytes_hex(b)
    None => abort("missing candidate/extracted.ec in fixture")
  }
  let cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
  let cand_bin_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand.candidate_artifact_sha256,
  }
  let jasminc_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasminc_binary_path,
    sha256: cfg.pinned_jasminc_sha256,
  }
  let j2ec_bin_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasmin2ec_binary_path,
    sha256: cfg.pinned_jasmin2ec_sha256,
  }
  let ok_build_cmd = [
    "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
    "candidate/rewrite.s", "candidate/rewrite.jazz",
  ]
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

  let assert_slot_rejected = fn(
    res : RewriteGateResult,
    slot_diag : String,
    is_build : Bool,
  ) raise {
    assert_false(res.accepted)
    assert_eq(res.status, GateRejected)
    assert_eq(res.verdict, @ev.Failed)
    assert_eq(res.evidence_level, @ev.L0)
    assert_true(has_diagnostic_prefix(res.diagnostics, slot_diag))
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-04[unrecognized-log-record]"),
    )
    if is_build {
      assert_true(
        has_diagnostic_prefix(
          res.diagnostics,
          "Q12-12[missing-build-attestation]",
        ),
      )
    } else {
      assert_true(
        has_diagnostic_prefix(
          res.diagnostics,
          "Q12-04[missing-execution-attestation]",
        ),
      )
    }
  }

  // 1. jasmin2ec-extract: Astra ExitCode: 1 + signal 9 + dup + trailing + post-header
  let j2ec_canon = "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec"
  for bad_txt in [
    j2ec_canon + "\nExitCode: 1",
    j2ec_canon + "\nProcess terminated by signal 9",
    j2ec_canon + "\n" + j2ec_canon,
    j2ec_canon + "\nStatus: something",
    j2ec_canon + "\nexit_code: 0",
    j2ec_canon + " (extra)",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (j2_raw, j2_env) = wb_make_obs_receipt(
      row="Q12-04",
      backend="jasmin2ec",
      method_name="jasmin2ec-extract",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd, j2ec_bin_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin2ec"),
      command_override=Some([
        "jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz",
      ]),
      extra_extensions=[
        {
          key: "x-jasmin.extracted-ec-sha256",
          value: @ev.ExtString(extracted_ec_sha),
        },
      ],
    )
    let ec_log = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      "easycrypt: checked candidate/equiv_proof.ec proved " +
      cfg.expected_equiv_goal_name,
    )
    let (ec_raw, ec_env) = wb_make_obs_receipt(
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
      attachments=[ec_log],
      parent_digests=[j2_env],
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
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin2ec_extract: j2_env,
          easycrypt_equiv: ec_env,
        },
      },
      {
        ..cand,
        jasmin2ec_extract_receipt: Some(j2_raw),
        easycrypt_equiv_receipt: Some(ec_raw),
      },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_slot_rejected(res, "Q12-04[failed-execution-log]", false)
  }

  // 2. jasmin-ct-doit: Astra ExitCode: 1 + signal 9 + dup + trailing + multi-attachment signal 9
  let doit_canon = "jasmin-ct --doit candidate/rewrite.jazz constant-time passed"
  for bad_txt in [
    doit_canon + "\nExitCode: 1",
    doit_canon + "\nProcess terminated by signal 9",
    doit_canon + "\n" + doit_canon,
    doit_canon + "\nStatus: something",
    doit_canon + "\nexit_code: 0",
    "jasmin-ct: --doit candidate/rewrite.jazz constant-time passed",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-05",
      backend="jasmin-ct",
      method_name="jasmin-ct-doit",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-ct"),
      command_override=Some(["jasmin-ct", "--doit", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_doit: env },
      },
      { ..cand, jasmin_ct_doit_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_slot_rejected(res, "Q12-05[failed-ct-log]", false)
  }
  let doit_att1 = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    doit_canon,
  )
  let doit_att2 = att.store_utf8(
    name="execution_log.txt",
    media_type="text/plain",
    "Process terminated by signal 9",
  )
  let (doit_smug_raw, doit_smug_env) = wb_make_obs_receipt(
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reads=[cand_rd],
    attachments=[doit_att1, doit_att2],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--doit", "candidate/rewrite.jazz"]),
  )
  assert_slot_rejected(
    evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin_ct_doit: doit_smug_env,
        },
      },
      { ..cand, jasmin_ct_doit_receipt: Some(doit_smug_raw) },
      gv,
      att,
      read_store=Some(rs),
    ),
    "Q12-05[failed-ct-log]",
    false,
  )

  // 3. jasmin-ct-sct: Astra ExitCode: 1 + signal 9 + dup + trailing
  let sct_canon = "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed"
  for bad_txt in [
    sct_canon + "\nExitCode: 1",
    sct_canon + "\nProcess terminated by signal 9",
    sct_canon + "\n" + sct_canon,
    sct_canon + "\nStatus: something",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-06",
      backend="jasmin-ct",
      method_name="jasmin-ct-sct",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-ct"),
      command_override=Some(["jasmin-ct", "--sct", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_sct: env },
      },
      { ..cand, jasmin_ct_sct_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_slot_rejected(res, "Q12-06[failed-sct-log]", false)
  }

  // 4. jasmin-checksafety: Astra ExitCode: 1 + signal 9 + dup + trailing
  let safe_canon = "jasmin-checksafety candidate/rewrite.jazz safety passed"
  for bad_txt in [
    safe_canon + "\nExitCode: 1",
    safe_canon + "\nProcess terminated by signal 9",
    safe_canon + "\n" + safe_canon,
    safe_canon + "\nStatus: something",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-07",
      backend="jasmin-checksafety",
      method_name="jasmin-checksafety",
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      reads=[cand_rd],
      attachments=[log_ref],
      tool_override=Some("jasmin-checksafety"),
      command_override=Some(["jasmin-checksafety", "candidate/rewrite.jazz"]),
    )
    let res = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin_checksafety: env,
        },
      },
      { ..cand, jasmin_checksafety_receipt: Some(raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_slot_rejected(res, "Q12-07[failed-safety-log]", false)
  }

  // 5 & 6. build_1 & build_2: Astra ExitCode: 1 + signal 9 + dup + invalid (run 0) + multi-attachment
  let b1_canon = "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)"
  let b2_canon = "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)"
  for bad_txt in [
    b1_canon + "\nExitCode: 1",
    b1_canon + "\nProcess terminated by signal 9",
    b1_canon + "\n" + b1_canon,
    b1_canon + "\nStatus: something",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 0)",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 01)",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run -1)",
  ] {
    let log_ref = att.store_utf8(
      name="build_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw1, env1) = wb_make_build_receipt(
      tree=cfg.expected_tree_oid,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      cand_rd,
      jasminc_rd,
      build_env_id=cfg.build_env_id,
      stack_zero_mode=cfg.reference_stack_zero_mode,
      compile_flags=cfg.reference_compile_flags,
      emitted_asm_sha256=cand_asm_sha,
      emitted_binary_sha256=cand.candidate_artifact_sha256,
      run_id="build-1-fu2-neg",
      nonce="nonce-b1-fu2-neg",
      started_at="2026-12-20T05:10:01Z",
      attachments=[log_ref],
      tool_override=Some("jasminc"),
      command_override=Some(ok_build_cmd),
    )
    assert_slot_rejected(
      evaluate_rewrite_gate(
        { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, build_1: env1 } },
        { ..cand, build_receipt_1: Some(raw1) },
        gv,
        att,
        read_store=Some(rs),
      ),
      "Q12-12[failed-build-log]",
      true,
    )
  }
  for bad_txt in [
    b2_canon + "\nExitCode: 1",
    b2_canon + "\nProcess terminated by signal 9",
    b2_canon + "\n" + b2_canon,
  ] {
    let log_ref = att.store_utf8(
      name="build_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw2, env2) = wb_make_build_receipt(
      tree=cfg.expected_tree_oid,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand_src_sha,
      cand_rd,
      jasminc_rd,
      build_env_id=cfg.build_env_id,
      stack_zero_mode=cfg.reference_stack_zero_mode,
      compile_flags=cfg.reference_compile_flags,
      emitted_asm_sha256=cand_asm_sha,
      emitted_binary_sha256=cand.candidate_artifact_sha256,
      run_id="build-2-fu2-neg",
      nonce="nonce-b2-fu2-neg",
      started_at="2026-12-20T05:10:09Z",
      attachments=[log_ref],
      tool_override=Some("jasminc"),
      command_override=Some(ok_build_cmd),
    )
    assert_slot_rejected(
      evaluate_rewrite_gate(
        { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, build_2: env2 } },
        { ..cand, build_receipt_2: Some(raw2) },
        gv,
        att,
        read_store=Some(rs),
      ),
      "Q12-12[failed-build-log]",
      true,
    )
  }

  // 7. binary-erasure-check: Astra ExitCode: 1 + signal 9 + dup + trailing
  let erase_canon = "binary-erasure candidate/rewrite.o erasure verified"
  for bad_txt in [
    erase_canon + "\nExitCode: 1",
    erase_canon + "\nProcess terminated by signal 9",
    erase_canon + "\n" + erase_canon,
    erase_canon + "\nStatus: something",
  ] {
    let log_ref = att.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (raw, env) = wb_make_obs_receipt(
      row="Q12-10",
      backend="binary-erasure",
      method_name="binary-erasure-check",
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=cfg.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg.expected_toolchain_digest,
      candidate_sha256=cand.candidate_artifact_sha256,
      reads=[cand_bin_rd],
      attachments=[log_ref],
      tool_override=Some("binary-erasure"),
      command_override=Some(["binary-erasure", "--check", "candidate/rewrite.o"]),
    )
    assert_slot_rejected(
      evaluate_rewrite_gate(
        {
          ..cfg,
          expected_envelopes: { ..cfg.expected_envelopes, binary_erasure: env },
        },
        { ..cand, binary_erasure_receipt: Some(raw) },
        gv,
        att,
        read_store=Some(rs),
      ),
      "Q12-10[failed-erasure-log]",
      false,
    )
  }

  // 8. hardware-diff-test: Astra ExitCode: 1 + signal 9 + dup + 0 vectors + wrong target
  let (cfg_ni, cand_ni, gv_ni, att_ni, rs_ni) = wb_make_valid_pair(
    wb_cand_jazz_new_instr(),
  )
  let ni_ref_rd : @ev.ReadEntry = {
    path: cfg_ni.frozen_reference_binary_path,
    sha256: cfg_ni.frozen_reference_binary_sha256,
  }
  let ni_cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_ni.candidate_artifact_sha256,
  }
  let hw_canon1 = "hardware-diff candidate/rewrite.o diff passed"
  let hw_canon2 = "hardware-diff: candidate/rewrite.o matched 10000 vectors"
  for bad_txt in [
    hw_canon1 + "\nExitCode: 1",
    hw_canon1 + "\nProcess terminated by signal 9",
    hw_canon2 + "\nExitCode: 1",
    hw_canon2 + "\nProcess terminated by signal 9",
    hw_canon1 + "\n" + hw_canon1,
    hw_canon1 + "\nStatus: something",
    "hardware-diff: candidate/rewrite.o matched 0 vectors",
    "hardware-diff candidate/other.o diff passed",
  ] {
    let hw_log = att_ni.store_utf8(
      name="execution_log",
      media_type="text/plain",
      bad_txt,
    )
    let (hw_raw, hw_env) = wb_make_obs_receipt(
      row="Q12-14",
      backend="hardware-diff-test",
      method_name="hardware-diff-test",
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=cfg_ni.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg_ni.expected_toolchain_digest,
      candidate_sha256=cand_ni.candidate_artifact_sha256,
      reads=[ni_ref_rd, ni_cand_rd],
      attachments=[hw_log],
      tool_override=Some("hardware-diff-test"),
      command_override=Some([
        "hardware-diff-test",
        cfg_ni.frozen_reference_binary_path,
        "candidate/rewrite.o",
      ]),
      extra_extensions=[
        {
          key: "x-jasmin.covered_instructions",
          value: @ev.ExtStringArray(["RORX_64"]),
        },
      ],
    )
    assert_slot_rejected(
      evaluate_rewrite_gate(
        {
          ..cfg_ni,
          expected_envelopes: {
            ..cfg_ni.expected_envelopes,
            hw_diff_test: hw_env,
          },
        },
        { ..cand_ni, hw_diff_test_receipt: Some(hw_raw) },
        gv_ni,
        att_ni,
        read_store=Some(rs_ni),
      ),
      "Q12-11[failed-diff-log]",
      false,
    )
  }

  // 9. Positive controls: AllowedHeaders + optional exit_code=0 + both hardware-diff forms + honest NEEDS-RUN
  for hw_ok_txt in [
    hw_canon1,
    hw_canon1 + " exit_code=0",
    hw_canon2,
    hw_canon2 + " exit_code=0",
    "tool: hardware-diff-test\ntarget: candidate/rewrite.o\nexit_code: 0\n" +
    "hardware-diff " +
    cfg_ni.frozen_reference_binary_path +
    " vs candidate/rewrite.o diff passed exit_code=0",
    "hardware-diff: " +
    cfg_ni.frozen_reference_binary_path +
    " vs candidate/rewrite.o matched 4096 vectors",
  ] {
    let hw_log = att_ni.store_utf8(
      name="execution_log",
      media_type="text/plain",
      hw_ok_txt,
    )
    let (hw_raw, hw_env) = wb_make_obs_receipt(
      row="Q12-14",
      backend="hardware-diff-test",
      method_name="hardware-diff-test",
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=cfg_ni.expected_tree_oid,
      dirty_count=0,
      toolchain_digest=cfg_ni.expected_toolchain_digest,
      candidate_sha256=cand_ni.candidate_artifact_sha256,
      reads=[ni_ref_rd, ni_cand_rd],
      attachments=[hw_log],
      tool_override=Some("hardware-diff-test"),
      command_override=Some([
        "hardware-diff-test",
        cfg_ni.frozen_reference_binary_path,
        "candidate/rewrite.o",
      ]),
      extra_extensions=[
        {
          key: "x-jasmin.covered_instructions",
          value: @ev.ExtStringArray(["RORX_64"]),
        },
      ],
    )
    let res_ok = evaluate_rewrite_gate(
      {
        ..cfg_ni,
        expected_envelopes: {
          ..cfg_ni.expected_envelopes,
          hw_diff_test: hw_env,
        },
      },
      { ..cand_ni, hw_diff_test_receipt: Some(hw_raw) },
      gv_ni,
      att_ni,
      read_store=Some(rs_ni),
    )
    assert_true(res_ok.accepted)
    assert_eq(res_ok.status, GateAccepted)
    assert_eq(res_ok.verdict, @ev.Proved)
    assert_eq(res_ok.evidence_level, @ev.L2)
  }

  // Honest NEEDS-RUN preserved when jasmin-ct-doit receipt is missing
  let res_nr = evaluate_rewrite_gate(
    cfg,
    { ..cand, jasmin_ct_doit_receipt: None },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_nr.accepted)
  assert_eq(res_nr.status, GateNeedsRun)
  assert_eq(res_nr.verdict, @ev.Unknown)
  assert_eq(res_nr.evidence_level, @ev.L0)
}
