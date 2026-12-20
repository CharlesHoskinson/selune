///|
/// Test-first whitebox test suite for Silverfire v1.0.0 Stage 5/6 Jasmin Rewrite Gate
/// and AArch64 L1 Cap (`Q12-04`..`Q12-20`).
///
/// Every negative control begins from a valid canonical payload/receipt, mutates
/// ONLY the targeted field, recomputes `receipt_sha256` where applicable, and
/// asserts the exact semantic diagnostic code (never accidental parse/missing-field errors).

///|
fn wb_tree40(ch : String) -> String {
  let sb = StringBuilder(capacity=40)
  for _ in 0..<40 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn wb_sha64(label : String) -> String {
  @ev.sha256_utf8_hex(label)
}

///|
fn wb_limits() -> @ev.ReceiptLimits {
  { timeout_s: 120, memory_mb: Some(2048), cpu_cores: Some(2) }
}

///|
fn wb_prov(tool : String) -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-20T03:00:00Z",
    finished_at: "2026-12-20T03:00:02Z",
    exit_code: 0,
    tool,
    command: [tool, "--verify"],
    host: "tyr-wbtest",
  }
}

///|
fn wb_make_verifier() -> (
  @ev.IssuerRegistry,
  @ev.GateVerifier,
  @ev.AttachmentStore,
) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("jasmin-lane-v1")
  issuers.register_master_coordinator("coord-v1")
  let catalog = @ev.TrustCatalog::new(
    catalog_name="jasmin-rewrite-v1",
    catalog_sha256=wb_sha64("jasmin-rewrite-v1-catalog"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=catalog)
  let att = @ev.AttachmentStore::new()
  (issuers, gv, att)
}

///|
fn wb_ref_jazz() -> String {
  let s =
    #|param int ADLER16_MOD = 251;
    #|export fn sfj_noncrypto_adler16_step(reg u64 outp, reg u64 s1, reg u64 s2, reg u64 b) -> reg u64 {
    #|  reg u64 msf raw1 n1 sub1 raw2 n2 sub2 packed;
    #|  reg bool cf;
    #|  msf = #init_msf();
    #|  outp = #protect(outp, msf);
    #|  raw1 = s1 + b;
    #|  n1 = raw1;
    #|  _, cf, _, _, _ = #CMP_64(raw1, 502);
    #|  sub1 = raw1 - 502;
    #|  n1 = sub1 if !cf;
    #|  packed = n1;
    #|  [outp + 0] = n1;
    #|  return packed;
    #|}
  s
}

///|
fn wb_cand_jazz_same_instr() -> String {
  let s =
    #|// Rewritten candidate preserving all SLH operators and reference instruction set
    #|param int ADLER16_MOD = 251;
    #|export fn sfj_noncrypto_adler16_step(reg u64 outp, reg u64 s1, reg u64 s2, reg u64 b) -> reg u64 {
    #|  reg u64 msf raw1 n1 sub1 packed;
    #|  reg bool cf;
    #|  msf = #init_msf();
    #|  outp = #protect(outp, msf);
    #|  raw1 = b + s1;
    #|  n1 = raw1;
    #|  _, cf, _, _, _ = #CMP_64(raw1, 502);
    #|  sub1 = raw1 - 502;
    #|  n1 = sub1 if !cf;
    #|  packed = n1;
    #|  [outp + 0] = n1;
    #|  return packed;
    #|}
  s
}

///|
fn wb_cand_jazz_new_instr() -> String {
  let s =
    #|// Rewritten candidate introducing a new BMI2/ADX instruction (#RORX) absent from reference
    #|param int ADLER16_MOD = 251;
    #|export fn sfj_noncrypto_adler16_step(reg u64 outp, reg u64 s1, reg u64 s2, reg u64 b) -> reg u64 {
    #|  reg u64 msf raw1 n1 sub1 packed rot;
    #|  reg bool cf;
    #|  msf = #init_msf();
    #|  outp = #protect(outp, msf);
    #|  raw1 = b + s1;
    #|  rot = #RORX_64(raw1, 0);
    #|  n1 = rot;
    #|  _, cf, _, _, _ = #CMP_64(raw1, 502);
    #|  sub1 = raw1 - 502;
    #|  n1 = sub1 if !cf;
    #|  packed = n1;
    #|  [outp + 0] = n1;
    #|  return packed;
    #|}
  s
}

///|
fn wb_cand_jazz_dropped_slh() -> String {
  let s =
    #|// Buggy rewrite dropping #protect(outp, msf) (even if mentioned in a comment: #protect)
    #|param int ADLER16_MOD = 251;
    #|export fn sfj_noncrypto_adler16_step(reg u64 outp, reg u64 s1, reg u64 s2, reg u64 b) -> reg u64 {
    #|  reg u64 msf raw1 n1 sub1 packed;
    #|  reg bool cf;
    #|  msf = #init_msf();
    #|  raw1 = b + s1;
    #|  n1 = raw1;
    #|  _, cf, _, _, _ = #CMP_64(raw1, 502);
    #|  sub1 = raw1 - 502;
    #|  n1 = sub1 if !cf;
    #|  packed = n1;
    #|  [outp + 0] = n1;
    #|  return packed;
    #|}
  s
}

///|
fn wb_make_obs_receipt(
  row~ : String,
  backend~ : String,
  method_name~ : String,
  result~ : @ev.EvidenceStatus,
  evidence_level~ : @ev.EvidenceLevel,
  tree~ : String,
  dirty_count~ : Int,
  toolchain_digest~ : String,
  candidate_sha256~ : String,
  reference_subject? : @ev.ReferenceSubject? = None,
  extra_extensions? : Array[@ev.ExtensionSlot] = [],
  reads? : Array[@ev.ReadEntry] = [],
  issuer_id? : String = "jasmin-lane-v1",
) -> (Bytes, String) {
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-jasmin.candidate_sha256", value: @ev.ExtString(candidate_sha256) },
  ]
  for e in extra_extensions {
    exts.push(e)
  }
  let r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result~,
    evidence_level~,
    tree~,
    dirty_count~,
    row~,
    method_name~,
    backend~,
    checker_digest=wb_sha64("checker-" + backend),
    toolchain_digest~,
    limits=wb_limits(),
    reads~,
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: issuer_id, role: @ev.BackendLane },
    provenance=wb_prov(backend),
    reference_subject~,
    extensions=exts,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  (raw, @ev.sha256_bytes_hex(raw))
}

///|
fn wb_make_valid_pair(
  cand_jazz : String,
) -> (
  AuthoritativeReferenceConfig,
  CandidateSubmission,
  @ev.GateVerifier,
  @ev.AttachmentStore,
) {
  let (_issuers, gv, att) = wb_make_verifier()
  let tree = wb_tree40("a")
  let tc = wb_sha64("toolchain-jasmin-2026.09.1")
  let ref_jazz = wb_ref_jazz()
  let ref_jazz_sha = @ev.sha256_utf8_hex(ref_jazz)
  let ref_ec_sha = wb_sha64("NonCrypto_bounded_checksum_spec.ec")
  let cand_src_sha = @ev.sha256_utf8_hex(cand_jazz)
  let cand_art_sha = wb_sha64("compiled-candidate-object-" + cand_src_sha)
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: "libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz",
    sha256: ref_jazz_sha,
    kind: "jasmin-reference",
  }
  let (ec_raw, ec_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="easycrypt",
    method_name="jasmin2ec-equiv",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
    reference_subject=Some(ref_sub),
  )
  let (doit_raw, doit_env) = wb_make_obs_receipt(
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
  )
  let (sct_raw, sct_env) = wb_make_obs_receipt(
    row="Q12-06",
    backend="jasmin-ct",
    method_name="jasmin-ct-sct",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
  )
  let (safe_raw, safe_env) = wb_make_obs_receipt(
    row="Q12-07",
    backend="jasmin-checksafety",
    method_name="jasmin-checksafety",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
  )
  let (erase_raw, erase_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_art_sha,
  )
  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let cfg : AuthoritativeReferenceConfig = {
    target_arch: "x86-64",
    jasminc_version: "2026.09.1",
    pinned_jasminc_sha256: wb_sha64("jasminc-2026.09.1-x86_64-bin"),
    expected_tree_oid: tree,
    expected_toolchain_digest: tc,
    frozen_reference_jazz_path: "libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz",
    frozen_reference_jazz_sha256: ref_jazz_sha,
    frozen_reference_ec_path: "proofs/jasmin/proofs/NonCrypto_bounded_checksum_spec.ec",
    frozen_reference_ec_sha256: ref_ec_sha,
    frozen_reference_jazz_source: ref_jazz,
    frozen_reference_asm_source: "",
    reference_stack_zero_mode: "loopSCT",
    reference_compile_flags: flags,
    build_env_id: "x86_64-linux-jasmin-2026.09.1",
    expected_envelopes: {
      easycrypt_equiv: ec_env,
      jasmin_ct_doit: doit_env,
      jasmin_ct_sct: sct_env,
      jasmin_checksafety: safe_env,
      binary_erasure: erase_env,
      hw_diff_test: "",
    },
  }
  let cand : CandidateSubmission = {
    candidate_id: "cand-001",
    candidate_jazz_source: cand_jazz,
    candidate_asm_source: "",
    candidate_artifact_sha256: cand_art_sha,
    candidate_stack_zero_mode: "loopSCT",
    candidate_compile_flags: flags,
    build_env_id_1: "x86_64-linux-jasmin-2026.09.1",
    build_artifact_sha256_1: cand_art_sha,
    build_env_id_2: "x86_64-linux-jasmin-2026.09.1",
    build_artifact_sha256_2: cand_art_sha,
    easycrypt_equiv_receipt: Some(ec_raw),
    jasmin_ct_doit_receipt: Some(doit_raw),
    jasmin_ct_sct_receipt: Some(sct_raw),
    jasmin_checksafety_receipt: Some(safe_raw),
    binary_erasure_receipt: Some(erase_raw),
    hw_diff_test_receipt: None,
  }
  (cfg, cand, gv, att)
}

///|
test "Q12-04..Q12-14: valid candidate accepted and every single-field negative control fails on exact diagnostic" {
  let (cfg, cand, gv, att) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let ok_res = evaluate_rewrite_gate(cfg, cand, gv, att)
  assert_true(ok_res.accepted)
  assert_eq(ok_res.status, GateAccepted)
  assert_eq(ok_res.diagnostics.length(), 0)

  // Q12-04 negative: diff-test-only L0 Passed receipt (instead of L2 Proved EasyCrypt jasmin2ec)
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let (diff_raw, diff_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="differential-test",
    method_name="diff-test-only",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
  )
  let cfg_q04 = {
    ..cfg,
    expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: diff_env },
  }
  let cand_q04 = { ..cand, easycrypt_equiv_receipt: Some(diff_raw) }
  let res_q04 = evaluate_rewrite_gate(cfg_q04, cand_q04, gv, att)
  assert_false(res_q04.accepted)
  assert_eq(res_q04.status, GateRejected)
  assert_true(has_diagnostic_prefix(res_q04.diagnostics, "Q12-04[missing-easycrypt-equivalence]"))

  // Q12-05 negative: failed jasmin-ct --doit
  let (doit_bad, doit_bad_env) = wb_make_obs_receipt(
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Failed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
  )
  let res_q05 = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_doit: doit_bad_env } },
    { ..cand, jasmin_ct_doit_receipt: Some(doit_bad) },
    gv,
    att,
  )
  assert_false(res_q05.accepted)
  assert_true(has_diagnostic_prefix(res_q05.diagnostics, "Q12-05[jasmin-ct-doit-failed]"))

  // Q12-06 negative: failed jasmin-ct --sct
  let (sct_bad, sct_bad_env) = wb_make_obs_receipt(
    row="Q12-06",
    backend="jasmin-ct",
    method_name="jasmin-ct-sct",
    result=@ev.Failed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
  )
  let res_q06 = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_sct: sct_bad_env } },
    { ..cand, jasmin_ct_sct_receipt: Some(sct_bad) },
    gv,
    att,
  )
  assert_false(res_q06.accepted)
  assert_true(has_diagnostic_prefix(res_q06.diagnostics, "Q12-06[jasmin-ct-sct-failed]"))

  // Q12-07 negative: tool-error jasmin-checksafety
  let (safe_bad, safe_bad_env) = wb_make_obs_receipt(
    row="Q12-07",
    backend="jasmin-checksafety",
    method_name="jasmin-checksafety",
    result=@ev.ToolError,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
  )
  let res_q07 = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, jasmin_checksafety: safe_bad_env } },
    { ..cand, jasmin_checksafety_receipt: Some(safe_bad) },
    gv,
    att,
  )
  assert_false(res_q07.accepted)
  assert_true(has_diagnostic_prefix(res_q07.diagnostics, "Q12-07[jasmin-checksafety-failed]"))

  // Q12-08 negative: candidate drops #protect SLH operator (present only in comment)
  let (cfg_slh, cand_slh, gv_slh, att_slh) = wb_make_valid_pair(wb_cand_jazz_dropped_slh())
  let res_q08 = evaluate_rewrite_gate(cfg_slh, cand_slh, gv_slh, att_slh)
  assert_false(res_q08.accepted)
  assert_true(has_diagnostic_prefix(res_q08.diagnostics, "Q12-08[missing-slh-operator]"))

  // Q12-09 negative: mismatched -stack-zero mode
  let res_q09 = evaluate_rewrite_gate(
    cfg,
    { ..cand, candidate_stack_zero_mode: "loop" },
    gv,
    att,
  )
  assert_false(res_q09.accepted)
  assert_true(has_diagnostic_prefix(res_q09.diagnostics, "Q12-09[stack-zero-mismatch]"))

  // Q12-10 negative: failed binary erasure
  let (erase_bad, erase_bad_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure",
    result=@ev.Failed,
    evidence_level=@ev.L0,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand.candidate_artifact_sha256,
  )
  let res_q10 = evaluate_rewrite_gate(
    { ..cfg, expected_envelopes: { ..cfg.expected_envelopes, binary_erasure: erase_bad_env } },
    { ..cand, binary_erasure_receipt: Some(erase_bad) },
    gv,
    att,
  )
  assert_false(res_q10.accepted)
  assert_true(has_diagnostic_prefix(res_q10.diagnostics, "Q12-10[binary-erasure-failed]"))

  // Q12-11 negative: mutated compile flag vector
  let res_q11 = evaluate_rewrite_gate(
    cfg,
    { ..cand, candidate_compile_flags: ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-O3"] },
    gv,
    att,
  )
  assert_false(res_q11.accepted)
  assert_true(has_diagnostic_prefix(res_q11.diagnostics, "Q12-11[compile-flags-mismatch]"))

  // Q12-12 negative: two builds produce diverging SHA-256 digests
  let res_q12 = evaluate_rewrite_gate(
    cfg,
    { ..cand, build_artifact_sha256_2: wb_sha64("diverging-second-build") },
    gv,
    att,
  )
  assert_false(res_q12.accepted)
  assert_true(has_diagnostic_prefix(res_q12.diagnostics, "Q12-12[non-reproducible-build]"))

  // Q12-13 negative: missing binary erasure observation -> explicit NEEDS-RUN
  let res_q13 = evaluate_rewrite_gate(
    cfg,
    { ..cand, binary_erasure_receipt: None },
    gv,
    att,
  )
  assert_false(res_q13.accepted)
  assert_eq(res_q13.status, GateNeedsRun)
  assert_eq(res_q13.status.as_str(), "NEEDS-RUN")
  assert_true(has_diagnostic_prefix(res_q13.diagnostics, "Q12-13[missing-observation-needs-run]"))

  // Q12-14 negative: new instruction (#RORX_64) without hw diff test -> NEEDS-RUN + Q12-14
  let (cfg_ni, cand_ni, gv_ni, att_ni) = wb_make_valid_pair(wb_cand_jazz_new_instr())
  let res_q14_miss = evaluate_rewrite_gate(cfg_ni, cand_ni, gv_ni, att_ni)
  assert_false(res_q14_miss.accepted)
  assert_eq(res_q14_miss.status, GateNeedsRun)
  assert_true(has_diagnostic_prefix(res_q14_miss.diagnostics, "Q12-14[missing-hw-diff-test]"))
  assert_true(has_diagnostic_prefix(res_q14_miss.diagnostics, "Q12-13[missing-observation-needs-run]"))

  // Q12-14 positive: attach passed hardware diff test covering RORX_64
  let (hw_raw, hw_env) = wb_make_obs_receipt(
    row="Q12-14",
    backend="hardware-diff-test",
    method_name="hw-diff-test",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg_ni.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg_ni.expected_toolchain_digest,
    candidate_sha256=cand_ni.candidate_artifact_sha256,
    extra_extensions=[
      { key: "x-jasmin.covered_instructions", value: @ev.ExtStringArray(["RORX_64"]) },
    ],
  )
  let res_q14_ok = evaluate_rewrite_gate(
    { ..cfg_ni, expected_envelopes: { ..cfg_ni.expected_envelopes, hw_diff_test: hw_env } },
    { ..cand_ni, hw_diff_test_receipt: Some(hw_raw) },
    gv_ni,
    att_ni,
  )
  assert_true(res_q14_ok.accepted)
  assert_eq(res_q14_ok.status, GateAccepted)
}

///|
test "Q12-15 and Q12-16: search feedback counterexample reproduction and proof goal diagnostic classification" {
  let valid_ce : SearchFeedbackPayload = {
    origin: DifferentialTest,
    kind: FeedbackCounterexample,
    reproduced: true,
    concrete_input: "s1=247,s2=10,b=255",
    reference_output: "0x0000",
    candidate_output: "0x00fb",
    detail: "reproduced diverging L0 test",
  }
  let ok_ce = validate_feedback_payload(valid_ce)
  assert_true(ok_ce.valid)

  // Q12-15 negative: unreproduced or abstract solver failure tagged as counterexample
  let bad_ce = { ..valid_ce, reproduced: false }
  let res_q15 = validate_feedback_payload(bad_ce)
  assert_false(res_q15.valid)
  assert_true(has_diagnostic_prefix(res_q15.diagnostics, "Q12-15[unreproduced-counterexample]"))

  // Q12-16 positive: failed EasyCrypt proof goal classified as diagnostic
  let ok_goal = classify_search_feedback(
    origin=EasyCryptProofGoal,
    reproduced=false,
    concrete_input="",
    reference_output="",
    candidate_output="",
    detail="unclosed subgoal: smt() timeout on goal 2",
  )
  assert_eq(ok_goal.kind, FeedbackDiagnostic)
  assert_true(validate_feedback_payload(ok_goal).valid)

  // Q12-16 negative: failed EasyCrypt proof goal misclassified as counterexample
  let bad_goal : SearchFeedbackPayload = {
    origin: EasyCryptProofGoal,
    kind: FeedbackCounterexample,
    reproduced: true,
    concrete_input: "s1=1",
    reference_output: "a",
    candidate_output: "b",
    detail: "failed tactic subgoal",
  }
  let res_q16 = validate_feedback_payload(bad_goal)
  assert_false(res_q16.valid)
  assert_true(has_diagnostic_prefix(res_q16.diagnostics, "Q12-16[proof-goal-misclassified]"))
}

///|
test "Q12-18, Q12-19, Q12-20: frozen reference digest check, x86-64 jasminc 2026.09.1 pin, and AArch64 L1 cap" {
  // Q12-18
  let jazz_bytes = @utf8.encode(wb_ref_jazz())
  let ec_bytes = @utf8.encode("theory NonCryptoSpec.")
  let jazz_sha = @ev.sha256_bytes_hex(jazz_bytes)
  let ec_sha = @ev.sha256_bytes_hex(ec_bytes)
  assert_true(
    verify_frozen_reference_bytes(Some(jazz_bytes), jazz_sha, Some(ec_bytes), ec_sha).ok,
  )
  let q18_bad = verify_frozen_reference_bytes(
    Some(@utf8.encode(wb_ref_jazz() + "\n// tampered")),
    jazz_sha,
    Some(ec_bytes),
    ec_sha,
  )
  assert_false(q18_bad.ok)
  assert_true(has_diagnostic_prefix(q18_bad.diagnostics, "Q12-18[reference-digest-mismatch]"))

  // Q12-19
  let bin_bytes = @utf8.encode("jasminc-2026.09.1-elf-bytes")
  let pinned_sha = @ev.sha256_bytes_hex(bin_bytes)
  assert_true(
    verify_rewrite_lane_config("x86-64", "2026.09.1", Some(bin_bytes), pinned_sha).ok,
  )
  for bad_arch in ["aarch64", "rv64", "thumb2"] {
    let r = verify_rewrite_lane_config(bad_arch, "2026.09.1", Some(bin_bytes), pinned_sha)
    assert_false(r.ok)
    assert_true(has_diagnostic_prefix(r.diagnostics, "Q12-19[unsupported-arch-or-jasminc-pin]"))
  }
  let r_sha = verify_rewrite_lane_config(
    "x86-64",
    "2026.09.1",
    Some(@utf8.encode("tampered-jasminc")),
    pinned_sha,
  )
  assert_false(r_sha.ok)
  assert_true(has_diagnostic_prefix(r_sha.diagnostics, "Q12-19[unsupported-arch-or-jasminc-pin]"))

  // Q12-20
  let pack_ok =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "evidence_kinds": [
    #|    { "name": "x-jasmin.aarch64-ct", "backend": "jasmin-ct", "level": "L1", "arch": "aarch64", "compatible_lanes": ["jasmin-ct"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-ARM64-01", "description": "AArch64 Jasmin L1 gate", "backend": "jasmin-ct", "lattice_floor": "L1", "arch": "aarch64", "rewrite_lane_enabled": false }
    #|  ]
    #|}
  assert_true(validate_crypto_pack_aarch64_cap(pack_ok).ok)

  let pack_bad_l2 =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "evidence_kinds": [
    #|    { "name": "x-jasmin.aarch64-ec", "backend": "easycrypt", "level": "L2", "arch": "aarch64", "compatible_lanes": ["easycrypt"] }
    #|  ],
    #|  "gates": []
    #|}
  let r20_l2 = validate_crypto_pack_aarch64_cap(pack_bad_l2)
  assert_false(r20_l2.ok)
  assert_true(has_diagnostic_prefix(r20_l2.diagnostics, "Q12-20[aarch64-exceeds-l1]"))

  let pack_bad_rw =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "evidence_kinds": [],
    #|  "gates": [
    #|    { "gate_id": "CAG-ARM64-RW", "description": "AArch64 Jasmin rewrite lane", "backend": "jasmin-rewrite", "lattice_floor": "L1", "arch": "aarch64", "rewrite_lane_enabled": true }
    #|  ]
    #|}
  let r20_rw = validate_crypto_pack_aarch64_cap(pack_bad_rw)
  assert_false(r20_rw.ok)
  assert_true(has_diagnostic_prefix(r20_rw.diagnostics, "Q12-20[aarch64-exceeds-l1]"))
}
