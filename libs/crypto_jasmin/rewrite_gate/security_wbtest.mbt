///|
/// Additional Wave 1-3 security, boundary, assembly-diff, and live OS `Q12-17`
/// whitebox tests for `hoskinson/crypto_jasmin_rewrite_gate`.

///|
#borrow(path_buf)
extern "c" fn wb_sf_q12_chmod_path(
  path_buf : Bytes,
  path_len : Int,
  mode : Int,
) -> Int = "sf_q12_chmod_path"

///|
fn wb_chmod_path(path : String, mode : Int) -> Bool {
  let b = @utf8.encode(path)
  wb_sf_q12_chmod_path(b, b.length(), mode) == 0
}

///|
test "Wave 1-3 security negative controls: envelope mismatch, untrusted issuer, stale/dirty tree, cross-slot replay, wrong candidate/ref digest, SLH count drop, asm new instr" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
  let ref_ec_rd : @ev.ReadEntry = {
    path: cfg.frozen_reference_ec_path,
    sha256: cfg.frozen_reference_ec_sha256,
  }
  let extracted_ec_sha = @ev.sha256_utf8_hex(
    "module CandExtracted = { (* extracted from " + cand_src_sha + " *) }.\n",
  )
  let extracted_ec_rd : @ev.ReadEntry = {
    path: "candidate/extracted.ec",
    sha256: extracted_ec_sha,
  }
  let ec_bin_rd : @ev.ReadEntry = {
    path: "toolchains/easycrypt-2026.10",
    sha256: cfg.pinned_easycrypt_sha256,
  }

  // 1. Out-of-band expected envelope SHA-256 mismatch rejected by GateVerifier
  let res_env = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: wb_sha64("different-expected-envelope"),
      },
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_env.accepted)
  assert_true(
    has_diagnostic_prefix(res_env.diagnostics, "Q12-04[missing-expected-envelope]"),
  )
  assert_true(
    has_diagnostic_prefix(res_env.diagnostics, "Q12-04[missing-easycrypt-equivalence]"),
  )

  // 2. Untrusted issuer rejected by GateVerifier before payload read
  let (untrusted_raw, untrusted_env) = wb_make_obs_receipt(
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
    issuer_id="rogue-untrusted-lane",
  )
  let res_issuer = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_doit: untrusted_env,
      },
    },
    { ..cand, jasmin_ct_doit_receipt: Some(untrusted_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_issuer.accepted)
  assert_true(has_diagnostic_prefix(res_issuer.diagnostics, "Q12-05[jasmin-ct-doit-failed]"))

  // 3. Stale git tree OID rejected
  let (stale_raw, stale_env) = wb_make_obs_receipt(
    row="Q12-06",
    backend="jasmin-ct",
    method_name="jasmin-ct-sct",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=wb_tree40("b"),
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reads=[cand_rd],
  )
  let res_stale = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_sct: stale_env } },
    { ..cand, jasmin_ct_sct_receipt: Some(stale_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_stale.accepted)
  assert_true(has_diagnostic_prefix(res_stale.diagnostics, "Q12-06[jasmin-ct-sct-failed]"))

  // 4. Dirty tree (dirty_count == 1) rejected
  let (dirty_raw, dirty_env) = wb_make_obs_receipt(
    row="Q12-07",
    backend="jasmin-checksafety",
    method_name="jasmin-checksafety",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=1,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reads=[cand_rd],
  )
  let res_dirty = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, jasmin_checksafety: dirty_env } },
    { ..cand, jasmin_checksafety_receipt: Some(dirty_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_dirty.accepted)
  assert_true(
    has_diagnostic_prefix(res_dirty.diagnostics, "Q12-07[jasmin-checksafety-failed]"),
  )

  // 5. Cross-slot replay: jasmin-ct-doit receipt submitted into jasmin-ct-sct slot rejected
  let res_replay = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_sct: cfg.expected_envelopes.jasmin_ct_doit,
      },
    },
    { ..cand, jasmin_ct_sct_receipt: cand.jasmin_ct_doit_receipt },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_replay.accepted)
  assert_true(has_diagnostic_prefix(res_replay.diagnostics, "Q12-06[jasmin-ct-sct-failed]"))

  // 6. Wrong reference_subject SHA-256 on EasyCrypt equivalence rejected
  let bad_ref_sub : @ev.ReferenceSubject = {
    artifact_id: "other.jazz",
    sha256: wb_sha64("wrong-reference-jazz"),
    kind: "jasmin-reference",
  }
  let equiv_thm_rd : @ev.ReadEntry = {
    path: "candidate/equiv_proof.ec",
    sha256: cfg.expected_equiv_theorem_sha256,
  }
  let ec_log_ok = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "easycrypt: checked candidate/equiv_proof.ec — proved " +
    cfg.expected_equiv_goal_name +
    " (0 admits)",
  )
  let (bad_ec, bad_ec_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="easycrypt",
    method_name="easycrypt-equiv-proof",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reference_subject=Some(bad_ref_sub),
    reads=[ref_ec_rd, extracted_ec_rd, equiv_thm_rd, ec_bin_rd],
    attachments=[ec_log_ok],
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
  let res_ref = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: bad_ec_env } },
    { ..cand, easycrypt_equiv_receipt: Some(bad_ec) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ref.accepted)
  assert_true(
    has_diagnostic_prefix(res_ref.diagnostics, "Q12-04[missing-easycrypt-equivalence]"),
  )

  // 7. Wrong candidate digest on binary erasure receipt rejected
  let other_bin_rd = rs.store_utf8(path="candidate/other.o", "some-other-binary")
  let er_log_ok = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "binary-erasure: candidate/other.o erasure verified",
  )
  let (bad_er, bad_er_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure-check",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=other_bin_rd.sha256,
    reads=[other_bin_rd],
    attachments=[er_log_ok],
    tool_override=Some("binary-erasure"),
    command_override=Some(["binary-erasure", "--check", "candidate/other.o"]),
  )
  let res_er = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, binary_erasure: bad_er_env } },
    { ..cand, binary_erasure_receipt: Some(bad_er) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_er.accepted)
  assert_true(has_diagnostic_prefix(res_er.diagnostics, "Q12-10[binary-erasure-failed]"))

  // 8. Q12-14 .s assembly new instruction detection + wrong covered instruction rejected
  let ref_asm =
    #|.text
    #|.globl f
    #|f:
    #|  movq %rsi, %rax
    #|  addq %rdx, %rax
    #|  ret
  let cand_asm =
    #|.text
    #|.globl f
    #|f:
    #|  movq %rsi, %rax
    #|  vpaddq %xmm0, %xmm1, %xmm2
    #|  ret
  let added_asm = compute_new_instructions("", ref_asm, "", cand_asm)
  assert_eq(added_asm, ["VPADDQ"])
  let (cfg_asm, cand_asm_sub, gv_asm, att_asm, rs_asm) = wb_make_valid_pair(
    wb_cand_jazz_same_instr(),
    cand_asm~,
  )
  let ref_bin_rd_asm : @ev.ReadEntry = {
    path: cfg_asm.frozen_reference_binary_path,
    sha256: cfg_asm.frozen_reference_binary_sha256,
  }
  let art_rd_asm : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_asm_sub.candidate_artifact_sha256,
  }
  let hw_w_log = att_asm.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "hardware-diff-test: reference/noncrypto_bounded_checksum.o vs candidate/rewrite.o passed",
  )
  let (hw_wrong, hw_wrong_env) = wb_make_obs_receipt(
    row="Q12-14",
    backend="hardware-diff-test",
    method_name="hardware-diff-test",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg_asm.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg_asm.expected_toolchain_digest,
    candidate_sha256=cand_asm_sub.candidate_artifact_sha256,
    reads=[ref_bin_rd_asm, art_rd_asm],
    attachments=[hw_w_log],
    tool_override=Some("hardware-diff-test"),
    command_override=Some([
      "hardware-diff-test",
      cfg_asm.frozen_reference_binary_path,
      "candidate/rewrite.o",
    ]),
    extra_extensions=[
      { key: "x-jasmin.covered_instructions", value: @ev.ExtStringArray(["MULX"]) },
    ],
  )
  let res_asm_uncov = evaluate_rewrite_gate(
    {
      ..cfg_asm,
      frozen_reference_asm_source: ref_asm,
      expected_envelopes: { ..cfg_asm.expected_envelopes, hw_diff_test: hw_wrong_env },
    },
    { ..cand_asm_sub, hw_diff_test_receipt: Some(hw_wrong) },
    gv_asm,
    att_asm,
    read_store=Some(rs_asm),
  )
  assert_false(res_asm_uncov.accepted)
  assert_eq(res_asm_uncov.status, GateRejected)
  assert_true(
    has_diagnostic_prefix(res_asm_uncov.diagnostics, "Q12-14[missing-hw-diff-test]"),
  )

  // 9. Q12-08 SLH count shortfall (reference has 2 #protect, candidate has only 1)
  let (miss_s, short_s) = diff_slh_operators(
    "msf = #init_msf(); a = #protect(a, msf); b = #protect(b, msf);",
    "msf = #init_msf(); a = #protect(a, msf);",
  )
  assert_eq(miss_s.length(), 0)
  assert_eq(short_s, ["#protect"])

  // 10. Q12-15/Q12-16 JSON validation + abstract solver failure refusal
  let abs_ce = classify_search_feedback(
    origin=AbstractSolverFailure,
    reproduced=false,
    input_hex="",
    ref_output_hex="",
    cand_output_hex="",
    detail="z3 unknown",
  )
  assert_eq(abs_ce.kind, FeedbackDiagnostic)
  let bad_json_q16 =
    #|{"origin":"easycrypt-proof-goal","kind":"counterexample","reproduced":true,"concrete_input":"x=1","reference_output":"0","candidate_output":"1","detail":"subgoal failed"}
  let r_json16 = validate_feedback_json(bad_json_q16)
  assert_false(r_json16.valid)
  assert_true(has_diagnostic_prefix(r_json16.diagnostics, "Q12-16[proof-goal-misclassified]"))

  // 11. ReadStore content-addressed verification through GateVerifier: tampered bytes rejected
  let rs_bad = @ev.ReadStore::new()
  rs_bad.put_unverified_raw("candidate/rewrite.jazz", @utf8.encode("tampered"))
  rs_bad.put_unverified_raw(cfg.frozen_reference_ec_path, @utf8.encode("tampered"))
  rs_bad.put_unverified_raw("candidate/extracted.ec", @utf8.encode("tampered"))
  rs_bad.put_unverified_raw("toolchains/jasmin2ec-2026.09.1", @utf8.encode("tampered"))
  rs_bad.put_unverified_raw("toolchains/easycrypt-2026.10", @utf8.encode("tampered"))
  rs_bad.put_unverified_raw("candidate/rewrite.o", @utf8.encode("tampered"))
  let res_rs_bad = evaluate_rewrite_gate(
    cfg,
    cand,
    gv,
    att,
    read_store=Some(rs_bad),
  )
  assert_false(res_rs_bad.accepted)
  assert_true(
    has_diagnostic_prefix(res_rs_bad.diagnostics, "Q12-04[missing-easycrypt-equivalence]"),
  )
}

///|
test "Q12-17 live OS read-only checker-cell check and Q12-20 live crypto-domain-pack.json check" {
  // Q12-20 against actual tracked libs/silverfire_mt/crypto-domain-pack.json
  let live_pack = validate_crypto_pack_aarch64_cap_file(
    "../../silverfire_mt/crypto-domain-pack.json",
  )
  assert_true(live_pack.ok)
  assert_eq(live_pack.pack_name, "selune-crypto-mt")
  assert_true(live_pack.entries_inspected >= 12)

  // Q12-17 real OS read-only directory verification using scratch dir
  let base_dir = "/home/charl/.cache/ai-scratch/w4-t15-cache/q12_17_wb_cell"
  let ref_file = base_dir + "/ref.jazz"
  let _ = @fs.create_dir("/home/charl/.cache/ai-scratch/w4-t15-cache") catch {
    _ => ()
  }
  let _ = @fs.create_dir(base_dir) catch { _ => () }
  let _ = wb_chmod_path(base_dir, 0o755)
  let _ = wb_chmod_path(ref_file, 0o644)
  @fs.write_string_to_file(ref_file, wb_ref_jazz()) catch {
    _ => abort("failed to write test checker file")
  }

  // Writable checker cell MUST be rejected
  let writable_res = verify_checker_cell_readonly(base_dir)
  assert_false(writable_res.ok)
  assert_true(
    has_diagnostic_prefix(writable_res.diagnostics, "Q12-17[checker-cell-writable]"),
  )

  // Make file and directory read-only (0o444 file, 0o555 dir) -> MUST pass
  assert_true(wb_chmod_path(ref_file, 0o444))
  assert_true(wb_chmod_path(base_dir, 0o555))
  let ro_res = verify_checker_cell_readonly(base_dir)
  assert_true(ro_res.ok)
  assert_eq(ro_res.dir_write_bits, 0)
  assert_eq(ro_res.file_write_bits, 0)
  assert_true(ro_res.write_probe_denied)

  // Restore write bits and clean up temp dir
  let _ = wb_chmod_path(base_dir, 0o755)
  let _ = wb_chmod_path(ref_file, 0o644)
  let _ = @fs.remove_file(ref_file) catch { _ => () }
  let _ = @fs.remove_dir(base_dir) catch { _ => () }
}
