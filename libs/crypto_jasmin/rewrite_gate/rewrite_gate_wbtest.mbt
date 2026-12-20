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
fn wb_ref_asm() -> String {
  let s =
    #|.text
    #|.globl sfj_noncrypto_adler16_step
    #|sfj_noncrypto_adler16_step:
    #|  movq %rsi, %rax
    #|  addq %rcx, %rax
    #|  cmpq $502, %rax
    #|  ret
  s
}

///|
fn wb_cand_asm_same_instr() -> String {
  let s =
    #|.text
    #|.globl sfj_noncrypto_adler16_step
    #|sfj_noncrypto_adler16_step:
    #|  movq %rcx, %rax
    #|  addq %rsi, %rax
    #|  cmpq $502, %rax
    #|  ret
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
  attachments? : Array[@ev.AttachmentRef] = [],
  parent_digests? : Array[String] = [],
  exit_code? : Int = 0,
  started_at? : String = "2026-12-20T03:00:00Z",
  issuer_id? : String = "jasmin-lane-v1",
  tool_override? : String? = None,
  command_override? : Array[String]? = None,
) -> (Bytes, String) {
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-jasmin.candidate_sha256", value: @ev.ExtString(candidate_sha256) },
  ]
  if parent_digests.length() > 0 {
    exts.push({
      key: "x-jasmin.parent_digests",
      value: @ev.ExtStringArray(parent_digests),
    })
  }
  for e in extra_extensions {
    exts.push(e)
  }
  let base_prov = wb_prov(backend)
  let prov_tool = match tool_override {
    Some(t) => t
    None => base_prov.tool
  }
  let prov_cmd = match command_override {
    Some(c) => c
    None => base_prov.command
  }
  let prov : @ev.ReceiptProvenance = {
    ..base_prov,
    tool: prov_tool,
    command: prov_cmd,
    started_at,
    exit_code,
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
    attachments~,
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: issuer_id, role: @ev.BackendLane },
    provenance=prov,
    reference_subject~,
    extensions=exts,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  (raw, @ev.sha256_bytes_hex(raw))
}

///|
fn wb_make_build_receipt(
  tree~ : String,
  toolchain_digest~ : String,
  candidate_sha256~ : String,
  cand_jazz_entry : @ev.ReadEntry,
  jasminc_bin_entry : @ev.ReadEntry,
  build_env_id~ : String,
  stack_zero_mode~ : String,
  compile_flags~ : Array[String],
  emitted_asm_sha256~ : String,
  emitted_binary_sha256~ : String,
  run_id~ : String,
  nonce~ : String,
  started_at~ : String,
  attachments? : Array[@ev.AttachmentRef] = [],
  tool_override? : String? = None,
  command_override? : Array[String]? = None,
) -> (Bytes, String) {
  wb_make_obs_receipt(
    row="Q12-12",
    backend="jasminc",
    method_name="jasminc-repro-build",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    toolchain_digest~,
    candidate_sha256~,
    reads=[cand_jazz_entry, jasminc_bin_entry],
    attachments~,
    started_at~,
    tool_override~,
    command_override~,
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env_id) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString(stack_zero_mode) },
      {
        key: "x-jasmin.compile-flags",
        value: @ev.ExtStringArray(compile_flags),
      },
      {
        key: "x-jasmin.emitted-asm-sha256",
        value: @ev.ExtString(emitted_asm_sha256),
      },
      {
        key: "x-jasmin.emitted-binary-sha256",
        value: @ev.ExtString(emitted_binary_sha256),
      },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString(run_id) },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString(nonce) },
    ],
  )
}

///|
fn wb_make_valid_pair(
  cand_jazz : String,
  cand_asm? : String = wb_cand_asm_same_instr(),
) -> (
  AuthoritativeReferenceConfig,
  CandidateSubmission,
  @ev.GateVerifier,
  @ev.AttachmentStore,
  @ev.ReadStore,
) {
  let (_issuers, gv, att) = wb_make_verifier()
  let rs = @ev.ReadStore::new()
  let tree = wb_tree40("a")
  let tc = "tc:sha256:" + wb_sha64("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz = wb_ref_jazz()
  let ref_jazz_sha = @ev.sha256_utf8_hex(ref_jazz)
  let ref_ec_src = "theory NonCrypto_bounded_checksum_spec.\n"
  let ref_ec_bytes = @utf8.encode(ref_ec_src)
  let ref_ec_entry = rs.store_bytes(
    path="proofs/jasmin/proofs/NonCrypto_bounded_checksum_spec.ec",
    ref_ec_bytes,
  )
  let ref_ec_sha = ref_ec_entry.sha256
  let ref_bin_bytes = @utf8.encode("compiled-frozen-reference-object-elf")
  let ref_bin_entry = rs.store_bytes(
    path="reference/noncrypto_bounded_checksum.o",
    ref_bin_bytes,
  )
  let cand_jazz_entry = rs.store_utf8(path="candidate/rewrite.jazz", cand_jazz)
  let cand_src_sha = cand_jazz_entry.sha256
  let cand_asm_entry = rs.store_utf8(path="candidate/rewrite.s", cand_asm)
  let cand_asm_sha = cand_asm_entry.sha256
  let extracted_ec_src = "module CandExtracted = { (* extracted from " +
    cand_src_sha +
    " *) }.\n"
  let extracted_ec_entry = rs.store_utf8(
    path="candidate/extracted.ec",
    extracted_ec_src,
  )
  let extracted_ec_sha = extracted_ec_entry.sha256
  let jasminc_bin_bytes = @utf8.encode("pinned-jasminc-2026.09.1-x86_64-elf")
  let jasminc_bin_entry = rs.store_bytes(
    path="toolchains/jasminc-2026.09.1",
    jasminc_bin_bytes,
  )
  let jasmin2ec_bin_bytes = @utf8.encode("pinned-jasmin2ec-2026.09.1-elf-bytes")
  let jasmin2ec_bin_entry = rs.store_bytes(
    path="toolchains/jasmin2ec-2026.09.1",
    jasmin2ec_bin_bytes,
  )
  let easycrypt_bin_bytes = @utf8.encode("pinned-easycrypt-2026.10-elf-bytes")
  let easycrypt_bin_entry = rs.store_bytes(
    path="toolchains/easycrypt-2026.10",
    easycrypt_bin_bytes,
  )
  let cand_art_bytes = @utf8.encode("compiled-candidate-object-" + cand_src_sha)
  let cand_art_entry = rs.store_bytes(
    path="candidate/rewrite.o",
    cand_art_bytes,
  )
  let cand_art_sha = cand_art_entry.sha256
  let goal_name = "noncrypto_bounded_checksum_step_equiv"
  let equiv_thm_src =
    #|require import NonCrypto_bounded_checksum_spec CandExtracted.
    #|equiv noncrypto_bounded_checksum_step_equiv :
    #|  NonCryptoChecksumRef.sfj_noncrypto_adler16_step ~ CandExtracted.sfj_noncrypto_adler16_step :
    #|    ={s1_in, s2_in, byte_in} ==> ={res}.
    #|proof.
    #|  proc; wp; skip; smt().
    #|qed.
  let equiv_thm_entry = rs.store_utf8(
    path="candidate/equiv_proof.ec",
    equiv_thm_src,
  )
  let goal_thm_sha = equiv_thm_entry.sha256
  let j2ec_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec (sha256:" +
    extracted_ec_sha +
    ")",
  )
  let ec_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "easycrypt: checked candidate/equiv_proof.ec — proved " +
    goal_name +
    " (0 admits)",
  )
  let build1_log_ref = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)",
  )
  let build2_log_ref = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)",
  )
  let doit_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-ct: --doit candidate/rewrite.jazz constant-time passed",
  )
  let sct_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-ct: --sct candidate/rewrite.jazz speculative constant-time passed",
  )
  let safety_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-checksafety: candidate/rewrite.jazz memory safety passed",
  )
  let erasure_log_ref = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "binary-erasure: candidate/rewrite.o stack erasure verified",
  )
  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = [
    "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
    "candidate/rewrite.s", "candidate/rewrite.jazz",
  ]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: "libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz",
    sha256: ref_jazz_sha,
    kind: "jasmin-reference",
  }
  let (b1_raw, b1_env) = wb_make_build_receipt(
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
    cand_jazz_entry,
    jasminc_bin_entry,
    build_env_id=build_env,
    stack_zero_mode="loopSCT",
    compile_flags=flags,
    emitted_asm_sha256=cand_asm_sha,
    emitted_binary_sha256=cand_art_sha,
    run_id="build-run-001",
    nonce="nonce-alpha-01",
    started_at="2026-12-20T03:00:01Z",
    attachments=[build1_log_ref],
    tool_override=Some("jasminc"),
    command_override=Some(jasminc_cmd),
  )
  let (b2_raw, b2_env) = wb_make_build_receipt(
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
    cand_jazz_entry,
    jasminc_bin_entry,
    build_env_id=build_env,
    stack_zero_mode="loopSCT",
    compile_flags=flags,
    emitted_asm_sha256=cand_asm_sha,
    emitted_binary_sha256=cand_art_sha,
    run_id="build-run-002",
    nonce="nonce-beta-02",
    started_at="2026-12-20T03:00:09Z",
    attachments=[build2_log_ref],
    tool_override=Some("jasminc"),
    command_override=Some(jasminc_cmd),
  )
  let (ext_raw, ext_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="jasmin2ec",
    method_name="jasmin2ec-extract",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
    reads=[cand_jazz_entry, jasmin2ec_bin_entry],
    attachments=[j2ec_log_ref],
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
  let (ec_raw, ec_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="easycrypt",
    method_name="easycrypt-equiv-proof",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_src_sha,
    reference_subject=Some(ref_sub),
    reads=[
      ref_ec_entry, extracted_ec_entry, equiv_thm_entry, easycrypt_bin_entry,
    ],
    attachments=[ec_log_ref],
    parent_digests=[ext_env],
    tool_override=Some("easycrypt"),
    command_override=Some(["easycrypt", "-check", "candidate/equiv_proof.ec"]),
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(goal_thm_sha),
      },
    ],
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
    reads=[cand_jazz_entry],
    attachments=[doit_log_ref],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--doit", "candidate/rewrite.jazz"]),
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
    reads=[cand_jazz_entry],
    attachments=[sct_log_ref],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--sct", "candidate/rewrite.jazz"]),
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
    reads=[cand_jazz_entry],
    attachments=[safety_log_ref],
    tool_override=Some("jasmin-checksafety"),
    command_override=Some(["jasmin-checksafety", "candidate/rewrite.jazz"]),
  )
  let (erase_raw, erase_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure-check",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_art_sha,
    reads=[cand_art_entry],
    attachments=[erasure_log_ref],
    tool_override=Some("binary-erasure"),
    command_override=Some(["binary-erasure", "--check", "candidate/rewrite.o"]),
  )
  let cfg : AuthoritativeReferenceConfig = {
    target_arch: "x86-64",
    jasminc_version: "2026.09.1",
    pinned_jasminc_sha256: jasminc_bin_entry.sha256,
    pinned_jasminc_binary_path: "toolchains/jasminc-2026.09.1",
    pinned_jasminc_binary_bytes: Some(jasminc_bin_bytes),
    pinned_jasmin2ec_sha256: jasmin2ec_bin_entry.sha256,
    pinned_jasmin2ec_binary_path: "toolchains/jasmin2ec-2026.09.1",
    pinned_jasmin2ec_binary_bytes: Some(jasmin2ec_bin_bytes),
    pinned_easycrypt_sha256: easycrypt_bin_entry.sha256,
    pinned_easycrypt_binary_path: "toolchains/easycrypt-2026.10",
    pinned_easycrypt_binary_bytes: Some(easycrypt_bin_bytes),
    expected_tree_oid: tree,
    expected_toolchain_digest: tc,
    frozen_reference_jazz_path: "libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz",
    frozen_reference_jazz_sha256: ref_jazz_sha,
    frozen_reference_ec_path: "proofs/jasmin/proofs/NonCrypto_bounded_checksum_spec.ec",
    frozen_reference_ec_sha256: ref_ec_sha,
    frozen_reference_ec_bytes: Some(ref_ec_bytes),
    frozen_reference_binary_path: "reference/noncrypto_bounded_checksum.o",
    frozen_reference_binary_sha256: ref_bin_entry.sha256,
    frozen_reference_binary_bytes: Some(ref_bin_bytes),
    expected_equiv_goal_name: goal_name,
    expected_equiv_theorem_sha256: goal_thm_sha,
    frozen_reference_jazz_source: ref_jazz,
    frozen_reference_asm_source: wb_ref_asm(),
    reference_stack_zero_mode: "loopSCT",
    reference_compile_flags: flags,
    build_env_id: build_env,
    expected_envelopes: {
      jasmin2ec_extract: ext_env,
      easycrypt_equiv: ec_env,
      jasmin_ct_doit: doit_env,
      jasmin_ct_sct: sct_env,
      jasmin_checksafety: safe_env,
      build_1: b1_env,
      build_2: b2_env,
      binary_erasure: erase_env,
      hw_diff_test: "",
    },
  }
  let cand : CandidateSubmission = {
    candidate_id: "cand-001",
    candidate_jazz_source: cand_jazz,
    candidate_asm_source: cand_asm,
    candidate_artifact_sha256: cand_art_sha,
    candidate_stack_zero_mode: "loopSCT",
    candidate_compile_flags: flags,
    build_env_id_1: build_env,
    build_artifact_sha256_1: cand_art_sha,
    build_env_id_2: build_env,
    build_artifact_sha256_2: cand_art_sha,
    build_receipt_1: Some(b1_raw),
    build_receipt_2: Some(b2_raw),
    jasmin2ec_extract_receipt: Some(ext_raw),
    easycrypt_equiv_receipt: Some(ec_raw),
    jasmin_ct_doit_receipt: Some(doit_raw),
    jasmin_ct_sct_receipt: Some(sct_raw),
    jasmin_checksafety_receipt: Some(safe_raw),
    binary_erasure_receipt: Some(erase_raw),
    hw_diff_test_receipt: None,
  }
  (cfg, cand, gv, att, rs)
}

///|
test "Q12-04..Q12-14: valid candidate accepted and every single-field negative control fails on exact diagnostic" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let ok_res = evaluate_rewrite_gate(cfg, cand, gv, att, read_store=Some(rs))
  assert_true(ok_res.accepted)
  assert_eq(ok_res.status, GateAccepted)
  assert_eq(ok_res.diagnostics.length(), 0)

  // Q12-04 negative: diff-test-only L0 Passed receipt (instead of L2 Proved EasyCrypt equiv)
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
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
    reads=[cand_rd],
  )
  let cfg_q04 = {
    ..cfg,
    expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: diff_env },
  }
  let cand_q04 = { ..cand, easycrypt_equiv_receipt: Some(diff_raw) }
  let res_q04 = evaluate_rewrite_gate(
    cfg_q04,
    cand_q04,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q04.accepted)
  assert_eq(res_q04.status, GateRejected)
  assert_true(
    has_diagnostic_prefix(
      res_q04.diagnostics,
      "Q12-04[missing-easycrypt-equivalence]",
    ),
  )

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
    reads=[cand_rd],
  )
  let res_q05 = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_doit: doit_bad_env,
      },
    },
    { ..cand, jasmin_ct_doit_receipt: Some(doit_bad) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q05.accepted)
  assert_true(
    has_diagnostic_prefix(res_q05.diagnostics, "Q12-05[jasmin-ct-doit-failed]"),
  )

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
    reads=[cand_rd],
  )
  let res_q06 = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_sct: sct_bad_env,
      },
    },
    { ..cand, jasmin_ct_sct_receipt: Some(sct_bad) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q06.accepted)
  assert_true(
    has_diagnostic_prefix(res_q06.diagnostics, "Q12-06[jasmin-ct-sct-failed]"),
  )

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
    reads=[cand_rd],
  )
  let res_q07 = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_checksafety: safe_bad_env,
      },
    },
    { ..cand, jasmin_checksafety_receipt: Some(safe_bad) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q07.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_q07.diagnostics,
      "Q12-07[jasmin-checksafety-failed]",
    ),
  )

  // Q12-08 negative: candidate drops #protect SLH operator (present only in comment)
  let (cfg_slh, cand_slh, gv_slh, att_slh, rs_slh) = wb_make_valid_pair(
    wb_cand_jazz_dropped_slh(),
  )
  let res_q08 = evaluate_rewrite_gate(
    cfg_slh,
    cand_slh,
    gv_slh,
    att_slh,
    read_store=Some(rs_slh),
  )
  assert_false(res_q08.accepted)
  assert_true(
    has_diagnostic_prefix(res_q08.diagnostics, "Q12-08[missing-slh-operator]"),
  )

  // Q12-09 negative: mismatched -stack-zero mode
  let res_q09 = evaluate_rewrite_gate(
    cfg,
    { ..cand, candidate_stack_zero_mode: "loop" },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q09.accepted)
  assert_true(
    has_diagnostic_prefix(res_q09.diagnostics, "Q12-09[stack-zero-mismatch]"),
  )

  // Q12-10 negative: failed binary erasure
  let art_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand.candidate_artifact_sha256,
  }
  let (erase_bad, erase_bad_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure-check",
    result=@ev.Failed,
    evidence_level=@ev.L0,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand.candidate_artifact_sha256,
    reads=[art_rd],
  )
  let res_q10 = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        binary_erasure: erase_bad_env,
      },
    },
    { ..cand, binary_erasure_receipt: Some(erase_bad) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q10.accepted)
  assert_true(
    has_diagnostic_prefix(res_q10.diagnostics, "Q12-10[binary-erasure-failed]"),
  )

  // Q12-11 negative: mutated compile flag vector
  let res_q11 = evaluate_rewrite_gate(
    cfg,
    {
      ..cand,
      candidate_compile_flags: [
        "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-O3",
      ],
    },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q11.accepted)
  assert_true(
    has_diagnostic_prefix(res_q11.diagnostics, "Q12-11[compile-flags-mismatch]"),
  )

  // Q12-12 negative: two builds produce diverging SHA-256 digests
  let res_q12 = evaluate_rewrite_gate(
    cfg,
    { ..cand, build_artifact_sha256_2: wb_sha64("diverging-second-build") },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q12.accepted)
  assert_true(
    has_diagnostic_prefix(res_q12.diagnostics, "Q12-12[non-reproducible-build]"),
  )

  // Q12-13 negative: missing binary erasure observation -> explicit NEEDS-RUN
  let res_q13 = evaluate_rewrite_gate(
    cfg,
    { ..cand, binary_erasure_receipt: None },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_q13.accepted)
  assert_eq(res_q13.status, GateNeedsRun)
  assert_eq(res_q13.status.as_str(), "NEEDS-RUN")
  assert_true(
    has_diagnostic_prefix(
      res_q13.diagnostics,
      "Q12-13[missing-observation-needs-run]",
    ),
  )

  // Q12-14 negative: new instruction (#RORX_64) without hw diff test -> NEEDS-RUN + Q12-14
  let (cfg_ni, cand_ni, gv_ni, att_ni, rs_ni) = wb_make_valid_pair(
    wb_cand_jazz_new_instr(),
  )
  let res_q14_miss = evaluate_rewrite_gate(
    cfg_ni,
    cand_ni,
    gv_ni,
    att_ni,
    read_store=Some(rs_ni),
  )
  assert_false(res_q14_miss.accepted)
  assert_eq(res_q14_miss.status, GateNeedsRun)
  assert_true(
    has_diagnostic_prefix(res_q14_miss.diagnostics, "Q12-14[missing-hw-diff-test]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res_q14_miss.diagnostics,
      "Q12-13[missing-observation-needs-run]",
    ),
  )

  // Q12-14 positive: attach passed hardware diff test covering RORX_64 and reading BOTH measured ref binary + emitted cand binary
  let ni_ref_bin_rd : @ev.ReadEntry = {
    path: cfg_ni.frozen_reference_binary_path,
    sha256: cfg_ni.frozen_reference_binary_sha256,
  }
  let ni_art_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_ni.candidate_artifact_sha256,
  }
  let hw_log_ok = att_ni.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "hardware-diff-test: reference/noncrypto_bounded_checksum.o vs candidate/rewrite.o passed (RORX_64)",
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
    reads=[ni_ref_bin_rd, ni_art_rd],
    attachments=[hw_log_ok],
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
  let res_q14_ok = evaluate_rewrite_gate(
    {
      ..cfg_ni,
      expected_envelopes: { ..cfg_ni.expected_envelopes, hw_diff_test: hw_env },
    },
    { ..cand_ni, hw_diff_test_receipt: Some(hw_raw) },
    gv_ni,
    att_ni,
    read_store=Some(rs_ni),
  )
  assert_true(res_q14_ok.accepted)
  assert_eq(res_q14_ok.status, GateAccepted)
}

///|
test "Q12-15 and Q12-16: bound counterexample replay (general + noncrypto adler16_ref) and proof goal diagnostic classification" {
  let (_issuers, gv, att) = wb_make_verifier()
  let rs = @ev.ReadStore::new()
  let tree = wb_tree40("c")
  let tc = "tc:sha256:" + wb_sha64("toolchain.lock-jasmin-2026.09.1")
  let ref_art = rs.store_utf8(
    path="reference/noncrypto_bounded_checksum.o",
    "ref-binary-bytes-v1",
  )
  let cand_art = rs.store_utf8(
    path="candidate/buggy_checksum.o",
    "cand-binary-bytes-buggy",
  )
  // s1=247 (0xf7), s2=0 (0x00), b=255 (0xff) => n1=(247+255)%251=0, n2=0 => packed 0x0000 ("0000")
  let input_hex = "f700ff"
  let ref_out_hex = "0000"
  let cand_out_hex = "00fb"
  let (replay_raw, replay_env) = wb_make_obs_receipt(
    row="Q12-15",
    backend="hardware-diff-test",
    method_name="hardware-diff-test",
    result=@ev.Counterexample,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_art.sha256,
    reads=[ref_art, cand_art],
    extra_extensions=[
      { key: "x-diff.input-hex", value: @ev.ExtString(input_hex) },
      { key: "x-diff.ref-output-hex", value: @ev.ExtString(ref_out_hex) },
      { key: "x-diff.cand-output-hex", value: @ev.ExtString(cand_out_hex) },
      { key: "x-diff.diverged", value: @ev.ExtBool(true) },
    ],
  )
  let replay_json = @utf8.decode(replay_raw) catch {
    _ => abort("replay receipt utf8 decode failed")
  }
  let ctx : FeedbackReplayContext = {
    verifier: gv,
    attachment_store: att,
    read_store: rs,
    expected_tree_oid: tree,
    expected_toolchain_digest: tc,
    expected_replay_envelope_sha256: replay_env,
  }

  // Positive 1: General bound counterexample with verified replay receipt + both artifacts in reads
  let valid_ce : SearchFeedbackPayload = {
    origin: DifferentialTest,
    kind: FeedbackCounterexample,
    reproduced: true,
    input_hex,
    ref_output_hex: ref_out_hex,
    cand_output_hex: cand_out_hex,
    ref_artifact_sha256: ref_art.sha256,
    cand_artifact_sha256: cand_art.sha256,
    replay_receipt_json: replay_json,
    expected_replay_envelope_sha256: replay_env,
    target_kernel: "",
    detail: "reproduced diverging L0 test",
  }
  let ok_ce = validate_feedback_payload(valid_ce, replay_ctx=Some(ctx))
  assert_true(ok_ce.valid)

  // Positive 2: Deterministic noncrypto_bounded_checksum adler16_ref replay + verified candidate replay receipt
  let det_ce = { ..valid_ce, target_kernel: "noncrypto_bounded_checksum" }
  assert_true(validate_feedback_payload(det_ce, replay_ctx=Some(ctx)).valid)

  // Negative: wrong ref_output_hex against deterministic adler16_ref (claims 0001 instead of 0000) MUST fail
  let (bad_det_raw, bad_det_env) = wb_make_obs_receipt(
    row="Q12-15",
    backend="hardware-diff-test",
    method_name="hardware-diff-test",
    result=@ev.Counterexample,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    candidate_sha256=cand_art.sha256,
    reads=[ref_art, cand_art],
    extra_extensions=[
      { key: "x-diff.input-hex", value: @ev.ExtString(input_hex) },
      { key: "x-diff.ref-output-hex", value: @ev.ExtString("0001") },
      { key: "x-diff.cand-output-hex", value: @ev.ExtString(cand_out_hex) },
      { key: "x-diff.diverged", value: @ev.ExtBool(true) },
    ],
  )
  let bad_det_json = @utf8.decode(bad_det_raw) catch { _ => "" }
  let bad_det_res = validate_feedback_payload(
    {
      ..det_ce,
      ref_output_hex: "0001",
      replay_receipt_json: bad_det_json,
      expected_replay_envelope_sha256: bad_det_env,
    },
    replay_ctx=Some({ ..ctx, expected_replay_envelope_sha256: bad_det_env }),
  )
  assert_false(bad_det_res.valid)
  assert_true(
    has_diagnostic_prefix(bad_det_res.diagnostics, "Q12-15[missing-replay-binding]"),
  )

  // Negative: valid hex + reproduced=true WITHOUT replay context MUST fail closed
  let unbound_res = validate_feedback_payload(valid_ce, replay_ctx=None)
  assert_false(unbound_res.valid)
  assert_true(
    has_diagnostic_prefix(unbound_res.diagnostics, "Q12-15[missing-replay-binding]"),
  )

  // Negative: equal hex outputs ("0000" vs "0000") MUST fail closed
  let eq_res = validate_feedback_payload(
    { ..valid_ce, cand_output_hex: "0000" },
    replay_ctx=Some(ctx),
  )
  assert_false(eq_res.valid)
  assert_true(
    has_diagnostic_prefix(
      eq_res.diagnostics,
      "Q12-15[unparseable-or-nondiverging-output]",
    ),
  )

  // Q12-15 negative: unreproduced tagged as counterexample
  let bad_ce = { ..valid_ce, reproduced: false }
  let res_q15 = validate_feedback_payload(bad_ce, replay_ctx=Some(ctx))
  assert_false(res_q15.valid)
  assert_true(
    has_diagnostic_prefix(res_q15.diagnostics, "Q12-15[unreproduced-counterexample]"),
  )

  // Q12-16 positive: failed EasyCrypt proof goal classified as diagnostic
  let ok_goal = classify_search_feedback(
    origin=EasyCryptProofGoal,
    reproduced=false,
    input_hex="",
    ref_output_hex="",
    cand_output_hex="",
    detail="unclosed subgoal: smt() timeout on goal 2",
  )
  assert_eq(ok_goal.kind, FeedbackDiagnostic)
  assert_true(validate_feedback_payload(ok_goal).valid)

  // Q12-16 negative: failed EasyCrypt proof goal misclassified as counterexample
  let bad_goal : SearchFeedbackPayload = {
    ..valid_ce,
    origin: EasyCryptProofGoal,
    kind: FeedbackCounterexample,
    detail: "failed tactic subgoal",
  }
  let res_q16 = validate_feedback_payload(bad_goal, replay_ctx=Some(ctx))
  assert_false(res_q16.valid)
  assert_true(
    has_diagnostic_prefix(res_q16.diagnostics, "Q12-16[proof-goal-misclassified]"),
  )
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

  // Q12-20: Honest AArch64 L1 non-rewrite entry passes; L2 or rewrite lane fails with exact codes
  let pack_ok =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "jasmin_lanes": [
    #|    { "lane_id": "jasmin-aarch64", "arch": "aarch64", "level": "L1", "enabled": true, "rewrite_lane_enabled": false }
    #|  ],
    #|  "evidence_kinds": [
    #|    { "name": "x-jasmin.aarch64-ct", "backend": "jasmin-ct", "level": "L1", "arch": "aarch64", "compatible_lanes": ["jasmin-ct"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-ARM64-01", "description": "AArch64 Jasmin L1 gate", "backend": "jasmin-ct", "lattice_floor": "L1", "arch": "aarch64", "rewrite_lane_enabled": false }
    #|  ]
    #|}
  let r20_ok = validate_crypto_pack_aarch64_cap(pack_ok)
  assert_true(r20_ok.ok)
  assert_eq(r20_ok.aarch64_entries_checked, 3)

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
  assert_true(has_diagnostic_prefix(r20_l2.diagnostics, "Q12-20[aarch64-level-cap-exceeded]"))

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
  assert_true(has_diagnostic_prefix(r20_rw.diagnostics, "Q12-20[aarch64-rewrite-lane-forbidden]"))
}

///|
test "W4-05 negative controls: no self-derived envelopes, mandatory toolchain pin, non-empty reads, exact methods, no extraction-without-proof" {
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
  let ec_cmd_ok = ["easycrypt", "-check", "candidate/equiv_proof.ec"]
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: cfg.frozen_reference_jazz_path,
    sha256: cfg.frozen_reference_jazz_sha256,
    kind: "jasmin-reference",
  }

  // 1. Missing/empty expected_envelope MUST fail closed (never self-derived sha256(raw))
  let res_no_env = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: "" },
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_no_env.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_no_env.diagnostics,
      "Q12-04[missing-expected-envelope]",
    ),
  )

  // 2a. Empty expected_toolchain_digest MUST fail closed (never optional)
  let res_no_tc = evaluate_rewrite_gate(
    { ..cfg, expected_toolchain_digest: "" },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_no_tc.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_no_tc.diagnostics,
      "Q12-04[missing-or-mismatched-toolchain]",
    ),
  )

  // 2b. Non-prefixed raw hex toolchain (missing `tc:sha256:`) MUST fail closed
  let res_raw_tc = evaluate_rewrite_gate(
    { ..cfg, expected_toolchain_digest: wb_sha64("toolchain.lock-jasmin-2026.09.1") },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_raw_tc.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_raw_tc.diagnostics,
      "Q12-04[missing-or-mismatched-toolchain]",
    ),
  )

  // 3. Observation receipt with reads.length() == 0 MUST fail closed (`Q12-04[empty-reads]`)
  let (empty_rd_raw, empty_rd_env) = wb_make_obs_receipt(
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reads=[],
  )
  let res_empty_reads = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_ct_doit: empty_rd_env,
      },
    },
    { ..cand, jasmin_ct_doit_receipt: Some(empty_rd_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_empty_reads.accepted)
  assert_true(
    has_diagnostic_prefix(res_empty_reads.diagnostics, "Q12-04[empty-reads]"),
  )

  // 3b. Missing ReadStore (`read_store=None`) MUST fail closed when receipts carry reads
  let res_no_rs = evaluate_rewrite_gate(cfg, cand, gv, att, read_store=None)
  assert_false(res_no_rs.accepted)

  // 4. Substring-spoofed method name ("spoof-easycrypt-nop") MUST fail closed
  let (spoof_raw, spoof_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="easycrypt",
    method_name="spoof-easycrypt-nop",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reference_subject=Some(ref_sub),
    reads=[ref_ec_rd, extracted_ec_rd, equiv_thm_rd, ec_bin_rd],
    attachments=[ec_log_ok],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
    tool_override=Some("easycrypt"),
    command_override=Some(ec_cmd_ok),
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
  let res_spoof = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: spoof_env },
    },
    { ..cand, easycrypt_equiv_receipt: Some(spoof_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_spoof.accepted)

  // 5a. Extraction alone (jasmin2ec present, easycrypt_equiv_receipt = None) MUST fail closed
  let res_ext_only_none = evaluate_rewrite_gate(
    cfg,
    { ..cand, easycrypt_equiv_receipt: None },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ext_only_none.accepted)
  assert_eq(res_ext_only_none.status, GateNeedsRun)
  assert_true(
    has_diagnostic_prefix(
      res_ext_only_none.diagnostics,
      "Q12-04[extraction-without-proof]",
    ),
  )

  // 5b. Extraction receipt stuffed into easycrypt_equiv_receipt slot MUST fail closed
  let (ext_slot_raw, ext_slot_env) = wb_make_obs_receipt(
    row="Q12-04",
    backend="jasmin2ec",
    method_name="jasmin2ec-extract",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    reference_subject=Some(ref_sub),
    reads=[cand_rd, ref_ec_rd, extracted_ec_rd, ec_bin_rd],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
  )
  let res_ext_only = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: ext_slot_env,
      },
    },
    { ..cand, easycrypt_equiv_receipt: Some(ext_slot_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ext_only.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_ext_only.diagnostics,
      "Q12-04[extraction-without-proof]",
    ),
  )

  // 6. EasyCrypt proof missing parent_digests link to extraction envelope MUST fail closed
  let (unlinked_raw, unlinked_env) = wb_make_obs_receipt(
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
    attachments=[ec_log_ok],
    parent_digests=[],
    tool_override=Some("easycrypt"),
    command_override=Some(ec_cmd_ok),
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
  let res_unlinked = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: unlinked_env,
      },
    },
    { ..cand, easycrypt_equiv_receipt: Some(unlinked_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_unlinked.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_unlinked.diagnostics,
      "Q12-04[missing-easycrypt-equivalence]",
    ),
  )

  // 7. EasyCrypt proof with non-zero exit_code MUST fail closed
  let (nonzero_raw, nonzero_env) = wb_make_obs_receipt(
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
    attachments=[ec_log_ok],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
    exit_code=1,
    tool_override=Some("easycrypt"),
    command_override=Some(ec_cmd_ok),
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
  let res_nonzero = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: nonzero_env,
      },
    },
    { ..cand, easycrypt_equiv_receipt: Some(nonzero_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_nonzero.accepted)

  // 8. EasyCrypt proof with wrong goal name MUST fail closed
  let (bad_goal_raw, bad_goal_env) = wb_make_obs_receipt(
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
    attachments=[ec_log_ok],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
    tool_override=Some("easycrypt"),
    command_override=Some(ec_cmd_ok),
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString("trivial_true") },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(cfg.expected_equiv_theorem_sha256),
      },
    ],
  )
  let res_bad_goal = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: bad_goal_env,
      },
    },
    { ..cand, easycrypt_equiv_receipt: Some(bad_goal_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_goal.accepted)
}

///|
test "W4-06 negative controls: measured ref .ec and jasminc binary, mandatory candidate .s, dual observed build receipts, bound erasure and hw-diff artifacts" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_jazz_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
  let jasminc_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasminc_binary_path,
    sha256: cfg.pinned_jasminc_sha256,
  }

  // 1a. Missing/unmeasured reference .ec bytes MUST fail closed (never hardcoded true)
  let res_unmeas_ec = evaluate_rewrite_gate(
    {
      ..cfg,
      frozen_reference_ec_path: "unmeasured/missing_ref.ec",
      frozen_reference_ec_bytes: None,
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_unmeas_ec.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_unmeas_ec.diagnostics,
      "Q12-18[reference-digest-mismatch]",
    ),
  )

  // 1b. Tampered reference .ec bytes MUST fail closed
  let res_tamper_ec = evaluate_rewrite_gate(
    {
      ..cfg,
      frozen_reference_ec_bytes: Some(@utf8.encode("(* tampered reference ec *)")),
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_tamper_ec.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_tamper_ec.diagnostics,
      "Q12-18[reference-digest-mismatch]",
    ),
  )

  // 2a. Missing/unmeasured jasminc compiler binary bytes MUST fail closed (never reuse hex validity)
  let res_unmeas_bin = evaluate_rewrite_gate(
    {
      ..cfg,
      pinned_jasminc_binary_path: "unmeasured/missing_jasminc",
      pinned_jasminc_binary_bytes: None,
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_unmeas_bin.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_unmeas_bin.diagnostics,
      "Q12-19[unsupported-arch-or-jasminc-pin]",
    ),
  )

  // 2b. Tampered jasminc compiler binary bytes MUST fail closed
  let res_tamper_bin = evaluate_rewrite_gate(
    {
      ..cfg,
      pinned_jasminc_binary_bytes: Some(@utf8.encode("rogue-jasminc-binary")),
    },
    cand,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_tamper_bin.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_tamper_bin.diagnostics,
      "Q12-19[unsupported-arch-or-jasminc-pin]",
    ),
  )

  // 3a. Empty candidate_asm_source MUST fail closed (mandatory candidate .s for Q12-08/09/12/14)
  let res_no_asm = evaluate_rewrite_gate(
    cfg,
    { ..cand, candidate_asm_source: "" },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_no_asm.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_no_asm.diagnostics,
      "Q12-12[missing-or-mismatched-candidate-asm]",
    ),
  )
  assert_true(
    has_diagnostic_prefix(res_no_asm.diagnostics, "Q12-08[missing-candidate-asm]"),
  )
  assert_true(
    has_diagnostic_prefix(res_no_asm.diagnostics, "Q12-14[missing-candidate-asm]"),
  )

  // 3b. Tampered candidate_asm_source (different from emitted .s digest in builds 1 & 2) MUST fail closed
  let res_bad_asm = evaluate_rewrite_gate(
    cfg,
    {
      ..cand,
      candidate_asm_source: ".text\n.globl f\nf:\n  xorq %rax, %rax\n  ret\n",
    },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_asm.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_bad_asm.diagnostics,
      "Q12-12[missing-or-mismatched-candidate-asm]",
    ),
  )

  // 4a. Missing second build receipt MUST yield NEEDS-RUN (`Q12-13`)
  let res_miss_b2 = evaluate_rewrite_gate(
    cfg,
    { ..cand, build_receipt_2: None },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_miss_b2.accepted)
  assert_eq(res_miss_b2.status, GateNeedsRun)
  assert_true(
    has_diagnostic_prefix(
      res_miss_b2.diagnostics,
      "Q12-13[missing-observation-needs-run]",
    ),
  )

  // 4b. Replayed identical build receipt 1 as build receipt 2 (non-distinct builds) MUST fail closed
  let res_dup_b = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        build_2: cfg.expected_envelopes.build_1,
      },
    },
    { ..cand, build_receipt_2: cand.build_receipt_1 },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_dup_b.accepted)
  assert_true(
    has_diagnostic_prefix(res_dup_b.diagnostics, "Q12-12[non-reproducible-build]"),
  )

  // 4c. Observed build 2 recorded wrong -stack-zero mode (even though CandidateSubmission claims loopSCT) MUST fail closed
  let cand_asm_sha = @ev.sha256_utf8_hex(cand.candidate_asm_source)
  let b2_sz_log = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s",
  )
  let (b2_bad_sz, b2_bad_sz_env) = wb_make_build_receipt(
    tree=cfg.expected_tree_oid,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand_src_sha,
    cand_jazz_rd,
    jasminc_rd,
    build_env_id=cfg.build_env_id,
    stack_zero_mode="loop",
    compile_flags=cfg.reference_compile_flags,
    emitted_asm_sha256=cand_asm_sha,
    emitted_binary_sha256=cand.candidate_artifact_sha256,
    run_id="build-run-bad-sz",
    nonce="nonce-bad-sz",
    started_at="2026-12-20T03:00:25Z",
    attachments=[b2_sz_log],
    tool_override=Some("jasminc"),
    command_override=Some([
      "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
      "candidate/rewrite.s", "candidate/rewrite.jazz",
    ]),
  )
  let res_b2_sz = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: { ..cfg.expected_envelopes, build_2: b2_bad_sz_env },
    },
    { ..cand, build_receipt_2: Some(b2_bad_sz) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_b2_sz.accepted)
  assert_true(
    has_diagnostic_prefix(res_b2_sz.diagnostics, "Q12-09[stack-zero-mismatch]"),
  )

  // 5. Q12-14 hardware diff-test omitting measured reference binary from reads MUST fail closed
  let (cfg_ni, cand_ni, gv_ni, att_ni, rs_ni) = wb_make_valid_pair(
    wb_cand_jazz_new_instr(),
  )
  let ni_art_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_ni.candidate_artifact_sha256,
  }
  let hw_nr_log = att_ni.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "hardware-diff-test: candidate/rewrite.o passed (RORX_64)",
  )
  let (hw_no_ref, hw_no_ref_env) = wb_make_obs_receipt(
    row="Q12-14",
    backend="hardware-diff-test",
    method_name="hardware-diff-test",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg_ni.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg_ni.expected_toolchain_digest,
    candidate_sha256=cand_ni.candidate_artifact_sha256,
    reads=[ni_art_rd],
    attachments=[hw_nr_log],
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
  let res_hw_no_ref = evaluate_rewrite_gate(
    {
      ..cfg_ni,
      expected_envelopes: {
        ..cfg_ni.expected_envelopes,
        hw_diff_test: hw_no_ref_env,
      },
    },
    { ..cand_ni, hw_diff_test_receipt: Some(hw_no_ref) },
    gv_ni,
    att_ni,
    read_store=Some(rs_ni),
  )
  assert_false(res_hw_no_ref.accepted)
  assert_true(
    has_diagnostic_prefix(res_hw_no_ref.diagnostics, "Q12-14[missing-hw-diff-test]"),
  )
}

///|
test "W4-07 neg (a): Q12-20 jasmin_lanes aarch64 L1 entry with lane_id=rewrite rejected" {
  let pack =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "neg-w407-a",
    #|  "jasmin_lanes": [
    #|    { "lane_id": "rewrite", "arch": "aarch64", "level": "L1", "enabled": true }
    #|  ]
    #|}
  let res = validate_crypto_pack_aarch64_cap(pack)
  assert_false(res.ok)
  assert_true(
    has_diagnostic_prefix(res.diagnostics, "Q12-20[aarch64-rewrite-lane-forbidden]"),
  )
}

///|
test "W4-07 neg (b): Q12-20 evidence_kinds L2 with compatible_lanes=[jasmin-aarch64] rejected" {
  let pack =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "neg-w407-b",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["jasmin-aarch64"] }
    #|  ]
    #|}
  let res = validate_crypto_pack_aarch64_cap(pack)
  assert_false(res.ok)
  assert_true(
    has_diagnostic_prefix(res.diagnostics, "Q12-20[aarch64-level-cap-exceeded]"),
  )
}

///|
test "W4-07 neg (c): Q12-20 aarch64 L2 target rejected" {
  let pack =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "neg-w407-c",
    #|  "targets": [
    #|    { "arch": "aarch64", "max_level": "L2", "rewrite_lane_enabled": false }
    #|  ]
    #|}
  let res = validate_crypto_pack_aarch64_cap(pack)
  assert_false(res.ok)
  assert_true(
    has_diagnostic_prefix(res.diagnostics, "Q12-20[aarch64-level-cap-exceeded]"),
  )
}

///|
test "W4-07 neg (d): Q12-15 unparseable counterexample (not an input / yes / no) with reproduced=true rejected" {
  let bad_json =
    #|{"origin":"differential-test","kind":"counterexample","reproduced":true,"concrete_input":"not an input","reference_output":"yes","candidate_output":"no","detail":"fake"}
  let res = validate_feedback_json(bad_json)
  assert_false(res.valid)
  assert_true(
    has_diagnostic_prefix(res.diagnostics, "Q12-15[unparseable-counterexample-input]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res.diagnostics,
      "Q12-15[unparseable-or-nondiverging-output]",
    ),
  )

  // Also test normalized extra pack sections (`lanes`, `backends`, `stages`, `rewrite_lanes`)
  for extra_pack in [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p1\",\"lanes\":[{\"id\":\"rewrite\",\"arch\":\"aarch64\",\"level\":\"L1\"}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p2\",\"backends\":[{\"kind\":\"rewrite\",\"arch\":\"arm64\",\"level\":\"L1\"}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p3\",\"stages\":[{\"lane_type\":\"rewrite\",\"arch\":\"aarch64\",\"level\":\"L1\"}]}",
  ] {
    let rp = validate_crypto_pack_aarch64_cap(extra_pack)
    assert_false(rp.ok)
    assert_true(
      has_diagnostic_prefix(
        rp.diagnostics,
        "Q12-20[aarch64-rewrite-lane-forbidden]",
      ),
    )
  }
}

///|
test "W4-07 neg (e): Q12-16 EasyCrypt proof goal disguised as counterexample rejected" {
  let bad_goal_json =
    #|{"origin":"easycrypt-proof-goal","kind":"counterexample","reproduced":true,"input_hex":"f700ff","ref_output_hex":"0000","cand_output_hex":"00fb","detail":"failed tactic goal"}
  let res = validate_feedback_json(bad_goal_json)
  assert_false(res.valid)
  assert_true(
    has_diagnostic_prefix(res.diagnostics, "Q12-16[proof-goal-misclassified]"),
  )
}

///|
test "W4-05 r3 negative controls: reject version-only easycrypt/jasmin2ec commands, commented/admitted .ec theorems, and missing execution_log attestation" {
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
    path: cfg.pinned_easycrypt_binary_path,
    sha256: cfg.pinned_easycrypt_sha256,
  }
  let j2ec_bin_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasmin2ec_binary_path,
    sha256: cfg.pinned_jasmin2ec_sha256,
  }
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: cfg.frozen_reference_jazz_path,
    sha256: cfg.frozen_reference_jazz_sha256,
    kind: "jasmin-reference",
  }

  // Astra exact W4-05 reproducer: changing ONLY EasyCrypt provenance.command to
  // ["easycrypt", "--version"] (reissuing envelope) MUST be rejected (NEVER accepted / L2)!
  let ec_log_ok = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "easycrypt: checked candidate/equiv_proof.ec — proved " +
    cfg.expected_equiv_goal_name,
  )
  let equiv_thm_rd : @ev.ReadEntry = {
    path: "candidate/equiv_proof.ec",
    sha256: cfg.expected_equiv_theorem_sha256,
  }
  let ec_reads : Array[@ev.ReadEntry] = match rs.get_raw("candidate/equiv_proof.ec") {
    Some(_) => [ref_ec_rd, extracted_ec_rd, equiv_thm_rd, ec_bin_rd]
    None => [ref_ec_rd, extracted_ec_rd, ec_bin_rd]
  }
  let (ver_ec_raw, ver_ec_env) = wb_make_obs_receipt(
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
    reads=ec_reads,
    attachments=[ec_log_ok],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
    tool_override=Some("easycrypt"),
    command_override=Some(["easycrypt", "--version"]),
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
  let res_ec_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        easycrypt_equiv: ver_ec_env,
      },
    },
    { ..cand, easycrypt_equiv_receipt: Some(ver_ec_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ec_ver.accepted)
  assert_eq(res_ec_ver.status, GateRejected)
  assert_eq(res_ec_ver.verdict, @ev.Failed)
  assert_true(res_ec_ver.evidence_level != @ev.L2)
  assert_true(
    has_diagnostic_prefix(
      res_ec_ver.diagnostics,
      "Q12-04[invalid-observation-command]",
    ),
  )

  // jasmin2ec version-only command MUST fail with Q12-04[invalid-observation-command]
  let j2ec_log_ok = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec",
  )
  let (ver_ext_raw, ver_ext_env) = wb_make_obs_receipt(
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
    attachments=[j2ec_log_ok],
    tool_override=Some("jasmin2ec"),
    command_override=Some(["jasmin2ec", "--version"]),
    extra_extensions=[
      {
        key: "x-jasmin.extracted-ec-sha256",
        value: @ev.ExtString(extracted_ec_sha),
      },
    ],
  )
  let res_ext_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin2ec_extract: ver_ext_env,
      },
    },
    { ..cand, jasmin2ec_extract_receipt: Some(ver_ext_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ext_ver.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_ext_ver.diagnostics,
      "Q12-04[invalid-observation-command]",
    ),
  )

  // Additional version/help/short-command variants on easycrypt MUST fail with Q12-04[invalid-observation-command]
  for bad_cmd in [
    ["easycrypt"],
    ["easycrypt", "-V"],
    ["easycrypt", "-v"],
    ["easycrypt", "-version"],
    ["easycrypt", "version"],
    ["easycrypt", "--help"],
    ["easycrypt", "-h"],
    ["easycrypt", "-?"],
    ["easycrypt", "-check"],
    ["/usr/bin/true", "candidate/equiv_proof.ec"],
  ] {
    let (bad_cmd_raw, bad_cmd_env) = wb_make_obs_receipt(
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
      reads=ec_reads,
      attachments=[ec_log_ok],
      parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
      tool_override=Some("easycrypt"),
      command_override=Some(bad_cmd),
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
    let r_bad = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          easycrypt_equiv: bad_cmd_env,
        },
      },
      { ..cand, easycrypt_equiv_receipt: Some(bad_cmd_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(r_bad.accepted)
    assert_true(
      has_diagnostic_prefix(
        r_bad.diagnostics,
        "Q12-04[invalid-observation-command]",
      ),
    )
  }

  // EasyCrypt .ec theorem with goal ONLY inside nested (* ... *) comment MUST fail closed
  let commented_ec_entry = rs.store_utf8(
    path="candidate/commented_equiv.ec",
    "(* outer (* nested *) equiv " +
    cfg.expected_equiv_goal_name +
    " : true. proof. trivial. qed. *)\nlemma other_lemma : true by trivial.\n",
  )
  let (cm_raw, cm_env) = wb_make_obs_receipt(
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
    reads=[ref_ec_rd, extracted_ec_rd, commented_ec_entry, ec_bin_rd],
    attachments=[ec_log_ok],
    parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
    tool_override=Some("easycrypt"),
    command_override=Some(["easycrypt", "-check", "candidate/commented_equiv.ec"]),
    extra_extensions=[
      {
        key: "x-jasmin.equiv-goal-name",
        value: @ev.ExtString(cfg.expected_equiv_goal_name),
      },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(commented_ec_entry.sha256),
      },
    ],
  )
  let res_commented = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_equiv_theorem_sha256: commented_ec_entry.sha256,
      expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: cm_env },
    },
    { ..cand, easycrypt_equiv_receipt: Some(cm_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_commented.accepted)
  assert_true(
    has_diagnostic_prefix(res_commented.diagnostics, "Q12-04[invalid-equiv-theorem]"),
  )

  // EasyCrypt .ec theorem containing `admit.` or `sorry.` MUST fail closed
  for bad_thm in [
    (
      "candidate/admit_equiv.ec",
      "equiv " + cfg.expected_equiv_goal_name + " : true. proof. admit. qed.\n",
    ),
    (
      "candidate/sorry_equiv.ec",
      "equiv " + cfg.expected_equiv_goal_name + " : true. proof. sorry. qed.\n",
    ),
  ] {
    let thm_rd = rs.store_utf8(path=bad_thm.0, bad_thm.1)
    let (ad_raw, ad_env) = wb_make_obs_receipt(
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
      reads=[ref_ec_rd, extracted_ec_rd, thm_rd, ec_bin_rd],
      attachments=[ec_log_ok],
      parent_digests=[cfg.expected_envelopes.jasmin2ec_extract],
      tool_override=Some("easycrypt"),
      command_override=Some(["easycrypt", "-check", bad_thm.0]),
      extra_extensions=[
        {
          key: "x-jasmin.equiv-goal-name",
          value: @ev.ExtString(cfg.expected_equiv_goal_name),
        },
        {
          key: "x-jasmin.equiv-theorem-sha256",
          value: @ev.ExtString(thm_rd.sha256),
        },
      ],
    )
    let res_ad = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_equiv_theorem_sha256: thm_rd.sha256,
        expected_envelopes: { ..cfg.expected_envelopes, easycrypt_equiv: ad_env },
      },
      { ..cand, easycrypt_equiv_receipt: Some(ad_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res_ad.accepted)
    assert_true(
      has_diagnostic_prefix(res_ad.diagnostics, "Q12-04[invalid-equiv-theorem]"),
    )
  }

  // EasyCrypt missing execution_log attachment or version-only log MUST fail with Q12-04[missing-execution-attestation]
  let ver_only_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "EasyCrypt 2026.10",
  )
  let wrong_goal_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "easycrypt: checked candidate/equiv_proof.ec — proved unrelated_lemma",
  )
  for bad_atts in [[], [ver_only_log], [wrong_goal_log]] {
    let (nolog_raw, nolog_env) = wb_make_obs_receipt(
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
      reads=ec_reads,
      attachments=bad_atts,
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
    let res_nolog = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          easycrypt_equiv: nolog_env,
        },
      },
      { ..cand, easycrypt_equiv_receipt: Some(nolog_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res_nolog.accepted)
    assert_true(
      has_diagnostic_prefix(
        res_nolog.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }

  // jasmin2ec missing execution_log or version-only log MUST fail with Q12-04[missing-execution-attestation]
  let j2ec_ver_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin2ec version 2026.09.1",
  )
  for bad_j2ec_atts in [[], [j2ec_ver_log]] {
    let (j_raw, j_env) = wb_make_obs_receipt(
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
      attachments=bad_j2ec_atts,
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
    let res_j = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: {
          ..cfg.expected_envelopes,
          jasmin2ec_extract: j_env,
        },
      },
      { ..cand, jasmin2ec_extract_receipt: Some(j_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res_j.accepted)
    assert_true(
      has_diagnostic_prefix(
        res_j.diagnostics,
        "Q12-04[missing-execution-attestation]",
      ),
    )
  }
}

///|
test "W4-06 r3 negative controls: reject version-only jasmin-ct, jasminc dual builds, checksafety, erasure, hw-diff commands, missing build flags, and missing logs" {
  let (cfg, cand, gv, att, rs) = wb_make_valid_pair(wb_cand_jazz_same_instr())
  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let cand_asm_sha = @ev.sha256_utf8_hex(cand.candidate_asm_source)
  let cand_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_src_sha,
  }
  let jasminc_rd : @ev.ReadEntry = {
    path: cfg.pinned_jasminc_binary_path,
    sha256: cfg.pinned_jasminc_sha256,
  }
  let ct_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-ct: candidate/rewrite.jazz constant-time passed",
  )
  let build_log = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s",
  )

  // Astra exact W4-06 reproducer (1): jasmin-ct-doit with ["jasmin-ct", "--version"]
  let (ct_ver_raw, ct_ver_env) = wb_make_obs_receipt(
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
    attachments=[ct_log],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--version"]),
  )
  let res_ct_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_doit: ct_ver_env },
    },
    { ..cand, jasmin_ct_doit_receipt: Some(ct_ver_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ct_ver.accepted)
  assert_eq(res_ct_ver.status, GateRejected)
  assert_true(res_ct_ver.evidence_level != @ev.L2)
  assert_true(
    has_diagnostic_prefix(res_ct_ver.diagnostics, "Q12-07[invalid-ct-command]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res_ct_ver.diagnostics,
      "Q12-04[invalid-observation-command]",
    ),
  )

  // Astra exact W4-06 reproducer (2): BOTH jasminc builds with ["jasminc", "--version"]
  let (b1_ver_raw, b1_ver_env) = wb_make_build_receipt(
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
    run_id="build-ver-1",
    nonce="nonce-ver-1",
    started_at="2026-12-20T03:01:01Z",
    attachments=[build_log],
    tool_override=Some("jasminc"),
    command_override=Some(["jasminc", "--version"]),
  )
  let (b2_ver_raw, b2_ver_env) = wb_make_build_receipt(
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
    run_id="build-ver-2",
    nonce="nonce-ver-2",
    started_at="2026-12-20T03:01:09Z",
    attachments=[build_log],
    tool_override=Some("jasminc"),
    command_override=Some(["jasminc", "--version"]),
  )
  let res_b_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        build_1: b1_ver_env,
        build_2: b2_ver_env,
      },
    },
    {
      ..cand,
      build_receipt_1: Some(b1_ver_raw),
      build_receipt_2: Some(b2_ver_raw),
    },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_b_ver.accepted)
  assert_eq(res_b_ver.status, GateRejected)
  assert_true(res_b_ver.evidence_level != @ev.L2)
  assert_true(
    has_diagnostic_prefix(res_b_ver.diagnostics, "Q12-12[invalid-build-command]"),
  )
  assert_true(
    has_diagnostic_prefix(
      res_b_ver.diagnostics,
      "Q12-04[invalid-observation-command]",
    ),
  )

  // jasmin-ct-sct with ["jasmin-ct", "--version"] MUST fail with Q12-07[invalid-ct-command]
  let (sct_ver_raw, sct_ver_env) = wb_make_obs_receipt(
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
    attachments=[ct_log],
    tool_override=Some("jasmin-ct"),
    command_override=Some(["jasmin-ct", "--version"]),
  )
  let res_sct_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: { ..cfg.expected_envelopes, jasmin_ct_sct: sct_ver_env },
    },
    { ..cand, jasmin_ct_sct_receipt: Some(sct_ver_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_sct_ver.accepted)
  assert_true(
    has_diagnostic_prefix(res_sct_ver.diagnostics, "Q12-07[invalid-ct-command]"),
  )

  // jasminc build missing required compile flags (`-wall`) or `-o <.s>` MUST fail with Q12-12[invalid-build-command]
  for bad_build_cmd in [
    [
      "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-o",
      "candidate/rewrite.s", "candidate/rewrite.jazz",
    ],
    [
      "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall",
      "candidate/rewrite.jazz",
    ],
    [
      "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
      "candidate/rewrite.s",
    ],
  ] {
    let (bf_raw, bf_env) = wb_make_build_receipt(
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
      run_id="build-bad-flags",
      nonce="nonce-bf",
      started_at="2026-12-20T03:02:01Z",
      attachments=[build_log],
      tool_override=Some("jasminc"),
      command_override=Some(bad_build_cmd),
    )
    let res_bf = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, build_1: bf_env },
      },
      { ..cand, build_receipt_1: Some(bf_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res_bf.accepted)
    assert_true(
      has_diagnostic_prefix(res_bf.diagnostics, "Q12-12[invalid-build-command]"),
    )
  }

  // jasminc build missing build_log / version-only build_log MUST fail with Q12-12[missing-build-attestation]
  let ver_build_log = att.store_utf8(
    name="build_log",
    media_type="text/plain",
    "The Jasmin compiler, version 2026.09.1",
  )
  let ok_build_cmd = [
    "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
    "candidate/rewrite.s", "candidate/rewrite.jazz",
  ]
  for bad_blog in [[], [ver_build_log]] {
    let (bn_raw, bn_env) = wb_make_build_receipt(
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
      run_id="build-no-log",
      nonce="nonce-nl",
      started_at="2026-12-20T03:03:01Z",
      attachments=bad_blog,
      tool_override=Some("jasminc"),
      command_override=Some(ok_build_cmd),
    )
    let res_bn = evaluate_rewrite_gate(
      {
        ..cfg,
        expected_envelopes: { ..cfg.expected_envelopes, build_1: bn_env },
      },
      { ..cand, build_receipt_1: Some(bn_raw) },
      gv,
      att,
      read_store=Some(rs),
    )
    assert_false(res_bn.accepted)
    assert_true(
      has_diagnostic_prefix(
        res_bn.diagnostics,
        "Q12-12[missing-build-attestation]",
      ),
    )
  }

  // jasmin-checksafety version-only -> Q12-07[invalid-safety-command] & missing log -> Q12-04[missing-execution-attestation]
  let safe_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "jasmin-checksafety: candidate/rewrite.jazz safety passed",
  )
  let (sf_ver_raw, sf_ver_env) = wb_make_obs_receipt(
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
    attachments=[safe_log],
    tool_override=Some("jasmin-checksafety"),
    command_override=Some(["jasmin-checksafety", "--version"]),
  )
  let res_sf_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_checksafety: sf_ver_env,
      },
    },
    { ..cand, jasmin_checksafety_receipt: Some(sf_ver_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_sf_ver.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_sf_ver.diagnostics,
      "Q12-07[invalid-safety-command]",
    ),
  )

  let (sf_nolog_raw, sf_nolog_env) = wb_make_obs_receipt(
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
    attachments=[],
    tool_override=Some("jasmin-checksafety"),
    command_override=Some(["jasmin-checksafety", "candidate/rewrite.jazz"]),
  )
  let res_sf_nolog = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        jasmin_checksafety: sf_nolog_env,
      },
    },
    { ..cand, jasmin_checksafety_receipt: Some(sf_nolog_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_sf_nolog.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_sf_nolog.diagnostics,
      "Q12-04[missing-execution-attestation]",
    ),
  )

  // binary-erasure-check version-only -> Q12-10[invalid-erasure-command]
  let er_log = att.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "binary-erasure: candidate/rewrite.o erasure verified",
  )
  let cand_art_rd : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand.candidate_artifact_sha256,
  }
  let (er_ver_raw, er_ver_env) = wb_make_obs_receipt(
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure-check",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=cfg.expected_tree_oid,
    dirty_count=0,
    toolchain_digest=cfg.expected_toolchain_digest,
    candidate_sha256=cand.candidate_artifact_sha256,
    reads=[cand_art_rd],
    attachments=[er_log],
    tool_override=Some("binary-erasure"),
    command_override=Some(["binary-erasure", "--version"]),
  )
  let res_er_ver = evaluate_rewrite_gate(
    {
      ..cfg,
      expected_envelopes: {
        ..cfg.expected_envelopes,
        binary_erasure: er_ver_env,
      },
    },
    { ..cand, binary_erasure_receipt: Some(er_ver_raw) },
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_er_ver.accepted)
  assert_true(
    has_diagnostic_prefix(
      res_er_ver.diagnostics,
      "Q12-10[invalid-erasure-command]",
    ),
  )

  // hardware-diff-test version-only & missing ref binary path -> Q12-14[invalid-hw-diff-command]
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
  let hw_log = att_ni.store_utf8(
    name="execution_log",
    media_type="text/plain",
    "hardware-diff-test: passed 10000 vectors (RORX_64)",
  )
  for bad_hw_cmd in [
    ["hardware-diff-test", "--version"],
    ["hardware-diff-test", "candidate/rewrite.o"],
  ] {
    let (hw_bad_raw, hw_bad_env) = wb_make_obs_receipt(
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
      command_override=Some(bad_hw_cmd),
      extra_extensions=[
        {
          key: "x-jasmin.covered_instructions",
          value: @ev.ExtStringArray(["RORX_64"]),
        },
      ],
    )
    let res_hw_bad = evaluate_rewrite_gate(
      {
        ..cfg_ni,
        expected_envelopes: {
          ..cfg_ni.expected_envelopes,
          hw_diff_test: hw_bad_env,
        },
      },
      { ..cand_ni, hw_diff_test_receipt: Some(hw_bad_raw) },
      gv_ni,
      att_ni,
      read_store=Some(rs_ni),
    )
    assert_false(res_hw_bad.accepted)
    assert_true(
      has_diagnostic_prefix(
        res_hw_bad.diagnostics,
        "Q12-14[invalid-hw-diff-command]",
      ),
    )
  }
}

///|
test "W4-07 r3 negative controls: Q12-20 full level normalization (ceiling/level_cap/cap/max_assurance_level/min_level) and contradictory flag rejection" {
  // Astra reproducer 1: targets=[{"arch":"aarch64","ceiling":"L2"}]
  let pack_ceiling =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "neg-w407-r3-ceiling",
    #|  "targets": [
    #|    { "arch": "aarch64", "ceiling": "L2" }
    #|  ]
    #|}
  let r_ceil = validate_crypto_pack_aarch64_cap(pack_ceiling)
  assert_false(r_ceil.ok)
  assert_true(
    has_diagnostic_prefix(r_ceil.diagnostics, "Q12-20[aarch64-level-cap-exceeded]"),
  )

  // Normalized level fields across all synonyms (even when enabled=false!)
  for lvl_field in [
    "level", "max_level", "assurance_level", "max_assurance_level", "ceiling",
    "level_cap", "cap", "min_level", "lattice_floor", "evidence_ceiling",
  ] {
    let p = "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p-lvl\",\"targets\":[{\"arch\":\"aarch64\",\"enabled\":false,\"" +
      lvl_field +
      "\":\"L2\"}]}"
    let res = validate_crypto_pack_aarch64_cap(p)
    assert_false(res.ok)
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-20[aarch64-level-cap-exceeded]",
      ),
    )
  }

  // Astra reproducer 2: rewrite_lanes AArch64 L1 with enabled=false AND rewrite_lane_enabled=true
  let pack_contra_arm =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "neg-w407-r3-contra-arm",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
    #|  ]
    #|}
  let r_ca = validate_crypto_pack_aarch64_cap(pack_contra_arm)
  assert_false(r_ca.ok)
  assert_true(
    has_diagnostic_prefix(
      r_ca.diagnostics,
      "Q12-20[aarch64-rewrite-lane-forbidden]",
    ),
  )

  // Additional contradictory / disabled-bypass AArch64 rewrite attempts MUST ALL fail closed
  for bad_arm in [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c1\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane\":true}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c2\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_enabled\":true}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c3\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":true,\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c4\",\"jasmin_lanes\":[{\"lane_id\":\"rewrite\",\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c5\",\"lanes\":[{\"id\":\"rewrite-arm64\",\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c6\",\"backends\":[{\"kind\":\"rewrite\",\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"c7\",\"stages\":[{\"lane_type\":\"rewrite\",\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false}]}",
  ] {
    let res = validate_crypto_pack_aarch64_cap(bad_arm)
    assert_false(res.ok)
    assert_true(
      has_diagnostic_prefix(
        res.diagnostics,
        "Q12-20[aarch64-rewrite-lane-forbidden]",
      ),
    )
  }

  // Contradictory flags on non-AArch64 entries MUST fail with Q12-20[contradictory-lane-flags]
  for bad_x86 in [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"cx1\",\"rewrite_lanes\":[{\"arch\":\"x86-64\",\"level\":\"L2\",\"enabled\":false,\"rewrite_lane_enabled\":true}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"cx2\",\"rewrite_lanes\":[{\"arch\":\"x86-64\",\"level\":\"L2\",\"enabled\":true,\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"cx3\",\"jasmin_lanes\":[{\"arch\":\"x86-64\",\"level\":\"L2\",\"enabled\":false,\"rewrite_enabled\":true}]}",
  ] {
    let res = validate_crypto_pack_aarch64_cap(bad_x86)
    assert_false(res.ok)
    assert_true(
      has_diagnostic_prefix(res.diagnostics, "Q12-20[contradictory-lane-flags]"),
    )
  }

  // Malformed level string in any level field MUST be rejected
  let r_mal = validate_crypto_pack_aarch64_cap(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"mal\",\"targets\":[{\"arch\":\"x86-64\",\"cap\":\"L9\"}]}",
  )
  assert_false(r_mal.ok)

  // Clean non-contradictory disabled AArch64 entry with level <= L1 passes
  let r_ok_dis = validate_crypto_pack_aarch64_cap(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"ok-dis\",\"rewrite_lanes\":[{\"lane_id\":\"arm64-l1\",\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":false}]}",
  )
  assert_true(r_ok_dis.ok)
}
