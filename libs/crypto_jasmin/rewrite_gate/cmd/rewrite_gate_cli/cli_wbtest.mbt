///|
/// Whitebox tests for `rewrite_gate_cli` subcommands (`Q12-08`, `Q12-14`, `Q12-15`,
/// `Q12-16`, `Q12-17`, `Q12-18`, `Q12-19`, `Q12-20`).

///|
test "rewrite_gate_cli: --help, check-pack, check-slh, diff-instr, and unknown subcommand" {
  let (rc_help, out_help) = run_cli(["rewrite_gate_cli", "--help"])
  assert_eq(rc_help, 0)
  assert_true(out_help.contains("check-ro"))
  assert_true(out_help.contains("check-pack"))

  let (rc_pack, out_pack) = run_cli([
    "rewrite_gate_cli", "check-pack", "--pack", "../../silverfire_mt/crypto-domain-pack.json",
  ])
  assert_eq(rc_pack, 0)
  assert_true(out_pack.contains("\"ok\":true"))
  assert_true(out_pack.contains("\"selune-crypto-mt\""))

  let (rc_slh, out_slh) = run_cli([
    "rewrite_gate_cli", "check-slh", "--ref-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
    "--cand-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
  ])
  assert_eq(rc_slh, 0)
  assert_true(out_slh.contains("\"ok\":true"))

  // diff-instr MUST reject omitted --cand-asm (W4-06 mandatory assembly)
  let (rc_diff_no_asm, out_diff_no_asm) = run_cli([
    "rewrite_gate_cli", "diff-instr", "--ref-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
    "--cand-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
  ])
  assert_eq(rc_diff_no_asm, 1)
  assert_true(out_diff_no_asm.contains("Q12-14[missing-candidate-asm]"))

  let (rc_unk, out_unk) = run_cli(["rewrite_gate_cli", "bogus-sub"])
  assert_eq(rc_unk, 2)
  assert_true(out_unk.contains("unknown subcommand"))
  assert_true(out_help.contains("check-candidate"))
}

///|
fn cli_test_rm_rec(path : String) -> Unit {
  if (@fs.is_dir(path) catch { _ => false }) {
    let entries = @fs.read_dir(path) catch { _ => [] }
    for name in entries {
      cli_test_rm_rec(path + "/" + name)
    }
    let _ = @fs.remove_dir(path) catch { _ => () }
  } else if (@fs.is_file(path) catch { _ => false }) {
    let _ = @fs.remove_file(path) catch { _ => () }
  }
}

///|
fn cli_test_mkdir(path : String) -> Unit {
  let _ = @fs.create_dir(path) catch { _ => () }
}

///|
fn cli_test_write_utf8(path : String, content : String) -> String {
  @fs.write_string_to_file(path, content) catch {
    _ => abort("failed to write test file " + path)
  }
  @ev.sha256_utf8_hex(content)
}

///|
fn cli_test_write_att(
  att_dir : String,
  file_name : String,
  att_name : String,
  content : String,
) -> @ev.AttachmentRef {
  let bytes = @utf8.encode(content)
  let sha = @ev.sha256_bytes_hex(bytes)
  @fs.write_bytes_to_file(att_dir + "/" + file_name, bytes) catch {
    _ => abort("failed to write attachment " + file_name)
  }
  {
    name: att_name,
    media_type: "text/plain",
    sha256: sha,
    byte_length: bytes.length(),
  }
}

///|
fn cli_test_make_receipt(
  out_path : String,
  row~ : String,
  backend~ : String,
  method_name~ : String,
  result~ : @ev.EvidenceStatus,
  evidence_level~ : @ev.EvidenceLevel,
  tree~ : String,
  toolchain_digest~ : String,
  candidate_sha256~ : String,
  reads~ : Array[@ev.ReadEntry],
  attachments~ : Array[@ev.AttachmentRef],
  tool~ : String,
  command~ : Array[String],
  reference_subject? : @ev.ReferenceSubject? = None,
  parent_digests? : Array[String] = [],
  extra_extensions? : Array[@ev.ExtensionSlot] = [],
  started_at? : String = "2026-12-20T04:00:00Z",
) -> String {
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
  let r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result~,
    evidence_level~,
    tree~,
    dirty_count=0,
    row~,
    method_name~,
    backend~,
    checker_digest=@ev.sha256_utf8_hex("cli-checker-" + backend),
    toolchain_digest~,
    limits={ timeout_s: 120, memory_mb: Some(2048), cpu_cores: Some(2) },
    reads~,
    attachments~,
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "jasmin-lane-v1", role: @ev.BackendLane },
    provenance={
      started_at,
      finished_at: "2026-12-20T04:00:02Z",
      exit_code: 0,
      tool,
      command,
      host: "tyr-cli-wbtest",
    },
    reference_subject~,
    extensions=exts,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  @fs.write_bytes_to_file(out_path, raw) catch {
    _ => abort("failed to write receipt " + out_path)
  }
  @ev.sha256_bytes_hex(raw)
}

///|
test "rewrite_gate_cli check-candidate: passing L2 bundle + Astra version-only probes (easycrypt, jasmin-ct, jasminc) + missing log + NEEDS-RUN" {
  let env_vars = @env.get_env_vars()
  let scratch_base = match env_vars.get("TMPDIR") {
    Some(d) => if d != "" { d } else { "/tmp" }
    None => "/tmp"
  }
  let root = scratch_base + "/rg_cli_check_candidate_wbtest"
  cli_test_rm_rec(root)
  cli_test_mkdir(root)
  let reads_dir = root + "/reads"
  let att_dir = root + "/attachments"
  let rcpt_dir = root + "/receipts"
  cli_test_mkdir(reads_dir)
  cli_test_mkdir(reads_dir + "/reference")
  cli_test_mkdir(reads_dir + "/candidate")
  cli_test_mkdir(reads_dir + "/toolchains")
  cli_test_mkdir(att_dir)
  cli_test_mkdir(rcpt_dir)

  let tree = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let tc = "tc:sha256:" + @ev.sha256_utf8_hex("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz =
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let cand_jazz =
    #|// candidate
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let ref_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let cand_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let ref_ec = "theory RefSpec.\n"
  let goal_name = "noncrypto_bounded_checksum_step_equiv"

  let ref_jazz_sha = cli_test_write_utf8(
    reads_dir + "/reference/ref.jazz",
    ref_jazz,
  )
  let _ = cli_test_write_utf8(reads_dir + "/reference/ref.s", ref_asm)
  let ref_ec_sha = cli_test_write_utf8(reads_dir + "/reference/ref.ec", ref_ec)
  let ref_bin_sha = cli_test_write_utf8(
    reads_dir + "/reference/ref.o",
    "reference-elf-bytes",
  )
  let cand_jazz_sha = cli_test_write_utf8(
    reads_dir + "/candidate/rewrite.jazz",
    cand_jazz,
  )
  let cand_asm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/rewrite.s",
    cand_asm,
  )
  let cand_bin_sha = cli_test_write_utf8(
    reads_dir + "/candidate/rewrite.o",
    "candidate-elf-bytes",
  )
  let ext_ec_sha = cli_test_write_utf8(
    reads_dir + "/candidate/extracted.ec",
    "module CandExtracted = {}.\n",
  )
  let equiv_thm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/equiv_proof.ec",
    "equiv " + goal_name + " : true. proof. trivial. qed.\n",
  )
  let jasminc_sha = cli_test_write_utf8(
    reads_dir + "/toolchains/jasminc",
    "pinned-jasminc-2026.09.1",
  )
  let jasmin2ec_sha = cli_test_write_utf8(
    reads_dir + "/toolchains/jasmin2ec",
    "pinned-jasmin2ec-2026.09.1",
  )
  let easycrypt_sha = cli_test_write_utf8(
    reads_dir + "/toolchains/easycrypt",
    "pinned-easycrypt-2026.10",
  )

  let rd_cand_jazz : @ev.ReadEntry = {
    path: "candidate/rewrite.jazz",
    sha256: cand_jazz_sha,
  }
  let rd_cand_bin : @ev.ReadEntry = {
    path: "candidate/rewrite.o",
    sha256: cand_bin_sha,
  }
  let rd_ref_ec : @ev.ReadEntry = {
    path: "reference/ref.ec",
    sha256: ref_ec_sha,
  }
  let rd_ext_ec : @ev.ReadEntry = {
    path: "candidate/extracted.ec",
    sha256: ext_ec_sha,
  }
  let rd_equiv_thm : @ev.ReadEntry = {
    path: "candidate/equiv_proof.ec",
    sha256: equiv_thm_sha,
  }
  let rd_jasminc : @ev.ReadEntry = {
    path: "toolchains/jasminc",
    sha256: jasminc_sha,
  }
  let rd_jasmin2ec : @ev.ReadEntry = {
    path: "toolchains/jasmin2ec",
    sha256: jasmin2ec_sha,
  }
  let rd_easycrypt : @ev.ReadEntry = {
    path: "toolchains/easycrypt",
    sha256: easycrypt_sha,
  }

  let att_j2ec = cli_test_write_att(
    att_dir, "j2ec.log", "execution_log", "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec",
  )
  let att_ec = cli_test_write_att(
    att_dir,
    "ec.log",
    "execution_log",
    "easycrypt: checked candidate/equiv_proof.ec proved " + goal_name,
  )
  let att_doit = cli_test_write_att(
    att_dir, "doit.log", "execution_log", "jasmin-ct --doit candidate/rewrite.jazz constant-time passed",
  )
  let att_sct = cli_test_write_att(
    att_dir, "sct.log", "execution_log", "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed",
  )
  let att_safe = cli_test_write_att(
    att_dir, "safe.log", "execution_log", "jasmin-checksafety candidate/rewrite.jazz safety passed",
  )
  let att_erase = cli_test_write_att(
    att_dir, "erase.log", "execution_log", "binary-erasure candidate/rewrite.o erasure verified",
  )
  let att_b1 = cli_test_write_att(
    att_dir, "b1.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)",
  )
  let att_b2 = cli_test_write_att(
    att_dir, "b2.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)",
  )

  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = [
    "jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o",
    "candidate/rewrite.s", "candidate/rewrite.jazz",
  ]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = {
    artifact_id: "reference/ref.jazz",
    sha256: ref_jazz_sha,
    kind: "jasmin-reference",
  }

  let ext_env = cli_test_make_receipt(
    rcpt_dir + "/j2ec.json",
    row="Q12-04",
    backend="jasmin2ec",
    method_name="jasmin2ec-extract",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasmin2ec],
    attachments=[att_j2ec],
    tool="jasmin2ec",
    command=[
      "jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz",
    ],
    extra_extensions=[
      {
        key: "x-jasmin.extracted-ec-sha256",
        value: @ev.ExtString(ext_ec_sha),
      },
    ],
  )
  let ec_env = cli_test_make_receipt(
    rcpt_dir + "/ec.json",
    row="Q12-04",
    backend="easycrypt",
    method_name="easycrypt-equiv-proof",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt],
    attachments=[att_ec],
    tool="easycrypt",
    command=["easycrypt", "-check", "candidate/equiv_proof.ec"],
    reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(equiv_thm_sha),
      },
    ],
  )
  let doit_env = cli_test_make_receipt(
    rcpt_dir + "/doit.json",
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz],
    attachments=[att_doit],
    tool="jasmin-ct",
    command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
  )
  let sct_env = cli_test_make_receipt(
    rcpt_dir + "/sct.json",
    row="Q12-06",
    backend="jasmin-ct",
    method_name="jasmin-ct-sct",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz],
    attachments=[att_sct],
    tool="jasmin-ct",
    command=["jasmin-ct", "--sct", "candidate/rewrite.jazz"],
  )
  let safe_env = cli_test_make_receipt(
    rcpt_dir + "/safe.json",
    row="Q12-07",
    backend="jasmin-checksafety",
    method_name="jasmin-checksafety",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz],
    attachments=[att_safe],
    tool="jasmin-checksafety",
    command=["jasmin-checksafety", "candidate/rewrite.jazz"],
  )
  let erase_env = cli_test_make_receipt(
    rcpt_dir + "/erase.json",
    row="Q12-10",
    backend="binary-erasure",
    method_name="binary-erasure-check",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_bin_sha,
    reads=[rd_cand_bin],
    attachments=[att_erase],
    tool="binary-erasure",
    command=["binary-erasure", "--check", "candidate/rewrite.o"],
  )
  let b1_env = cli_test_make_receipt(
    rcpt_dir + "/b1.json",
    row="Q12-12",
    backend="jasminc",
    method_name="jasminc-repro-build",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc],
    attachments=[att_b1],
    tool="jasminc",
    command=jasminc_cmd,
    started_at="2026-12-20T04:00:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      {
        key: "x-jasmin.emitted-asm-sha256",
        value: @ev.ExtString(cand_asm_sha),
      },
      {
        key: "x-jasmin.emitted-binary-sha256",
        value: @ev.ExtString(cand_bin_sha),
      },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1") },
    ],
  )
  let b2_env = cli_test_make_receipt(
    rcpt_dir + "/b2.json",
    row="Q12-12",
    backend="jasminc",
    method_name="jasminc-repro-build",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc],
    attachments=[att_b2],
    tool="jasminc",
    command=jasminc_cmd,
    started_at="2026-12-20T04:00:09Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      {
        key: "x-jasmin.emitted-asm-sha256",
        value: @ev.ExtString(cand_asm_sha),
      },
      {
        key: "x-jasmin.emitted-binary-sha256",
        value: @ev.ExtString(cand_bin_sha),
      },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-2") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-2") },
    ],
  )

  let write_bundle_and_policy = fn(
    policy_path : String,
    bundle_path : String,
    ec_p : String,
    ec_e : String,
    doit_p : String,
    doit_e : String,
    b1_p : String,
    b1_e : String,
    b2_p : String,
    b2_e : String,
  ) {
    let policy_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-policy/1\"," +
      "\"trusted_issuers\":{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) +
      "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\"," +
      "\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + "," +
      "\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + "," +
      "\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + "," +
      "\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + "," +
      "\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\"," +
      "\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\"," +
      "\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\"," +
      "\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + "," +
      "\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\"," +
      "\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_env) + "," +
      "\"easycrypt_equiv\":" + json_escape(ec_e) + "," +
      "\"jasmin_ct_doit\":" + json_escape(doit_e) + "," +
      "\"jasmin_ct_sct\":" + json_escape(sct_env) + "," +
      "\"jasmin_checksafety\":" + json_escape(safe_env) + "," +
      "\"build_1\":" + json_escape(b1_e) + "," +
      "\"build_2\":" + json_escape(b2_e) + "," +
      "\"binary_erasure\":" + json_escape(erase_env) + "," +
      "\"hw_diff_test\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(policy_path, policy_json)
    let bundle_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-bundle/1\"," +
      "\"candidate\":{" +
      "\"candidate_id\":\"cand-cli-001\"," +
      "\"candidate_jazz_path\":\"candidate/rewrite.jazz\"," +
      "\"candidate_asm_path\":\"candidate/rewrite.s\"," +
      "\"candidate_artifact_sha256\":" + json_escape(cand_bin_sha) + "," +
      "\"candidate_stack_zero_mode\":\"loopSCT\"," +
      "\"candidate_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id_1\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_1\":" + json_escape(cand_bin_sha) + "," +
      "\"build_env_id_2\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_2\":" + json_escape(cand_bin_sha) + "," +
      "\"receipts\":{" +
      "\"build_1_path\":" + json_escape(b1_p) + "," +
      "\"build_2_path\":" + json_escape(b2_p) + "," +
      "\"jasmin2ec_extract_path\":\"receipts/j2ec.json\"," +
      "\"easycrypt_equiv_path\":" + json_escape(ec_p) + "," +
      "\"jasmin_ct_doit_path\":" + json_escape(doit_p) + "," +
      "\"jasmin_ct_sct_path\":\"receipts/sct.json\"," +
      "\"jasmin_checksafety_path\":\"receipts/safe.json\"," +
      "\"binary_erasure_path\":\"receipts/erase.json\"," +
      "\"hw_diff_test_path\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(bundle_path, bundle_json)
  }

  // 1. Valid disk-measured bundle passes with rc=0, accepted=true, awarded_level=L2
  let ok_policy = root + "/policy_ok.json"
  let ok_bundle = root + "/bundle_ok.json"
  write_bundle_and_policy(
    ok_policy, ok_bundle, "receipts/ec.json", ec_env, "receipts/doit.json", doit_env,
    "receipts/b1.json", b1_env, "receipts/b2.json", b2_env,
  )
  let (rc_ok, out_ok) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", ok_policy, "--bundle",
    ok_bundle, "--reads-dir", reads_dir, "--attachments-dir", att_dir,
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"accepted\":true"))
  assert_true(out_ok.contains("\"awarded_level\":\"L2\""))

  // 2. Astra W4-05 probe via CLI: ["easycrypt", "--version"] -> rc=1, L0, Q12-04[invalid-observation-command]
  let ec_ver_env = cli_test_make_receipt(
    rcpt_dir + "/ec_ver.json",
    row="Q12-04",
    backend="easycrypt",
    method_name="easycrypt-equiv-proof",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt],
    attachments=[att_ec],
    tool="easycrypt",
    command=["easycrypt", "--version"],
    reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(equiv_thm_sha),
      },
    ],
  )
  let ec_ver_policy = root + "/policy_ec_ver.json"
  let ec_ver_bundle = root + "/bundle_ec_ver.json"
  write_bundle_and_policy(
    ec_ver_policy, ec_ver_bundle, "receipts/ec_ver.json", ec_ver_env,
    "receipts/doit.json", doit_env, "receipts/b1.json", b1_env,
    "receipts/b2.json", b2_env,
  )
  let (rc_ec_ver, out_ec_ver) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", ec_ver_policy,
    "--bundle", ec_ver_bundle, "--reads-dir", reads_dir, "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_ec_ver, 1)
  assert_true(out_ec_ver.contains("\"accepted\":false"))
  assert_true(out_ec_ver.contains("\"awarded_level\":\"L0\""))
  assert_true(out_ec_ver.contains("Q12-04[invalid-observation-command]"))

  // 3. Astra W4-06 probe 1 via CLI: ["jasmin-ct", "--version"] -> rc=1, L0, Q12-07[invalid-ct-command]
  let doit_ver_env = cli_test_make_receipt(
    rcpt_dir + "/doit_ver.json",
    row="Q12-05",
    backend="jasmin-ct",
    method_name="jasmin-ct-doit",
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz],
    attachments=[att_doit],
    tool="jasmin-ct",
    command=["jasmin-ct", "--version"],
  )
  let ct_ver_policy = root + "/policy_ct_ver.json"
  let ct_ver_bundle = root + "/bundle_ct_ver.json"
  write_bundle_and_policy(
    ct_ver_policy, ct_ver_bundle, "receipts/ec.json", ec_env,
    "receipts/doit_ver.json", doit_ver_env, "receipts/b1.json", b1_env,
    "receipts/b2.json", b2_env,
  )
  let (rc_ct_ver, out_ct_ver) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", ct_ver_policy,
    "--bundle", ct_ver_bundle, "--reads-dir", reads_dir, "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_ct_ver, 1)
  assert_true(out_ct_ver.contains("\"accepted\":false"))
  assert_true(out_ct_ver.contains("Q12-07[invalid-ct-command]"))

  // 4. Astra W4-06 probe 2 via CLI: ["jasminc", "--version"] on both builds -> rc=1, L0, Q12-12[invalid-build-command]
  let b1_ver_env = cli_test_make_receipt(
    rcpt_dir + "/b1_ver.json",
    row="Q12-12",
    backend="jasminc",
    method_name="jasminc-repro-build",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc],
    attachments=[att_b1],
    tool="jasminc",
    command=["jasminc", "--version"],
    started_at="2026-12-20T04:01:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      {
        key: "x-jasmin.emitted-asm-sha256",
        value: @ev.ExtString(cand_asm_sha),
      },
      {
        key: "x-jasmin.emitted-binary-sha256",
        value: @ev.ExtString(cand_bin_sha),
      },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-ver-1") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-ver-1") },
    ],
  )
  let b2_ver_env = cli_test_make_receipt(
    rcpt_dir + "/b2_ver.json",
    row="Q12-12",
    backend="jasminc",
    method_name="jasminc-repro-build",
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc],
    attachments=[att_b2],
    tool="jasminc",
    command=["jasminc", "--version"],
    started_at="2026-12-20T04:01:09Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      {
        key: "x-jasmin.emitted-asm-sha256",
        value: @ev.ExtString(cand_asm_sha),
      },
      {
        key: "x-jasmin.emitted-binary-sha256",
        value: @ev.ExtString(cand_bin_sha),
      },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-ver-2") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-ver-2") },
    ],
  )
  let b_ver_policy = root + "/policy_b_ver.json"
  let b_ver_bundle = root + "/bundle_b_ver.json"
  write_bundle_and_policy(
    b_ver_policy, b_ver_bundle, "receipts/ec.json", ec_env,
    "receipts/doit.json", doit_env, "receipts/b1_ver.json", b1_ver_env,
    "receipts/b2_ver.json", b2_ver_env,
  )
  let (rc_b_ver, out_b_ver) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", b_ver_policy, "--bundle",
    b_ver_bundle, "--reads-dir", reads_dir, "--attachments-dir", att_dir,
  ])
  assert_eq(rc_b_ver, 1)
  assert_true(out_b_ver.contains("\"accepted\":false"))
  assert_true(out_b_ver.contains("Q12-12[invalid-build-command]"))

  // 5. Missing execution_log attachment on EasyCrypt -> rc=1, Q12-04[missing-execution-attestation]
  let ec_nolog_env = cli_test_make_receipt(
    rcpt_dir + "/ec_nolog.json",
    row="Q12-04",
    backend="easycrypt",
    method_name="easycrypt-equiv-proof",
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    toolchain_digest=tc,
    candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt],
    attachments=[],
    tool="easycrypt",
    command=["easycrypt", "-check", "candidate/equiv_proof.ec"],
    reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      {
        key: "x-jasmin.equiv-theorem-sha256",
        value: @ev.ExtString(equiv_thm_sha),
      },
    ],
  )
  let ec_nolog_policy = root + "/policy_ec_nolog.json"
  let ec_nolog_bundle = root + "/bundle_ec_nolog.json"
  write_bundle_and_policy(
    ec_nolog_policy, ec_nolog_bundle, "receipts/ec_nolog.json", ec_nolog_env,
    "receipts/doit.json", doit_env, "receipts/b1.json", b1_env,
    "receipts/b2.json", b2_env,
  )
  let (rc_nolog, out_nolog) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", ec_nolog_policy,
    "--bundle", ec_nolog_bundle, "--reads-dir", reads_dir, "--attachments-dir",
    att_dir,
  ])
  assert_eq(rc_nolog, 1)
  assert_true(out_nolog.contains("\"accepted\":false"))
  assert_true(out_nolog.contains("Q12-04[missing-execution-attestation]"))

  // 6. Missing EasyCrypt receipt -> honest NEEDS-RUN (rc=1, status=NEEDS-RUN, verdict=unknown)
  let nr_policy = root + "/policy_needs_run.json"
  let nr_bundle = root + "/bundle_needs_run.json"
  write_bundle_and_policy(
    nr_policy, nr_bundle, "", "", "receipts/doit.json", doit_env,
    "receipts/b1.json", b1_env, "receipts/b2.json", b2_env,
  )
  let (rc_nr, out_nr) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", nr_policy, "--bundle",
    nr_bundle, "--reads-dir", reads_dir, "--attachments-dir", att_dir,
  ])
  assert_eq(rc_nr, 1)
  assert_true(out_nr.contains("\"status\":\"NEEDS-RUN\""))
  assert_true(out_nr.contains("\"verdict\":\"unknown\""))
  assert_true(out_nr.contains("\"awarded_level\":\"L0\""))
  assert_true(out_nr.contains("Q12-13[missing-observation-needs-run]"))

  cli_test_rm_rec(root)
}

///|
test "W4-05 fu CLI: require independent --policy, ignore bundle config/envelopes, and reject failed EasyCrypt log" {
  let env_vars = @env.get_env_vars()
  let scratch_base = match env_vars.get("TMPDIR") {
    Some(d) => if d != "" { d } else { "/tmp" }
    None => "/tmp"
  }
  let root = scratch_base + "/rg_cli_w405_fu_wbtest"
  cli_test_rm_rec(root)
  cli_test_mkdir(root)
  let reads_dir = root + "/reads"
  let att_dir = root + "/attachments"
  let rcpt_dir = root + "/receipts"
  cli_test_mkdir(reads_dir)
  cli_test_mkdir(reads_dir + "/reference")
  cli_test_mkdir(reads_dir + "/candidate")
  cli_test_mkdir(reads_dir + "/toolchains")
  cli_test_mkdir(att_dir)
  cli_test_mkdir(rcpt_dir)

  let tree = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let tc = "tc:sha256:" + @ev.sha256_utf8_hex("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz =
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let cand_jazz =
    #|// candidate w4-05 fu
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let ref_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let cand_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let ref_ec = "theory RefSpec.\n"
  let goal_name = "noncrypto_bounded_checksum_step_equiv"

  let ref_jazz_sha = cli_test_write_utf8(reads_dir + "/reference/ref.jazz", ref_jazz)
  let _ = cli_test_write_utf8(reads_dir + "/reference/ref.s", ref_asm)
  let ref_ec_sha = cli_test_write_utf8(reads_dir + "/reference/ref.ec", ref_ec)
  let ref_bin_sha = cli_test_write_utf8(reads_dir + "/reference/ref.o", "reference-elf-bytes")
  let cand_jazz_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.jazz", cand_jazz)
  let cand_asm_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.s", cand_asm)
  let cand_bin_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.o", "candidate-elf-bytes")
  let ext_ec_sha = cli_test_write_utf8(reads_dir + "/candidate/extracted.ec", "module CandExtracted = {}.\n")
  let equiv_thm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/equiv_proof.ec",
    "equiv " + goal_name + " : true. proof. trivial. qed.\n",
  )
  let jasminc_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasminc", "pinned-jasminc-2026.09.1")
  let jasmin2ec_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasmin2ec", "pinned-jasmin2ec-2026.09.1")
  let easycrypt_sha = cli_test_write_utf8(reads_dir + "/toolchains/easycrypt", "pinned-easycrypt-2026.10")

  let rd_cand_jazz : @ev.ReadEntry = { path: "candidate/rewrite.jazz", sha256: cand_jazz_sha }
  let rd_cand_bin : @ev.ReadEntry = { path: "candidate/rewrite.o", sha256: cand_bin_sha }
  let rd_ref_ec : @ev.ReadEntry = { path: "reference/ref.ec", sha256: ref_ec_sha }
  let rd_ext_ec : @ev.ReadEntry = { path: "candidate/extracted.ec", sha256: ext_ec_sha }
  let rd_equiv_thm : @ev.ReadEntry = { path: "candidate/equiv_proof.ec", sha256: equiv_thm_sha }
  let rd_jasminc : @ev.ReadEntry = { path: "toolchains/jasminc", sha256: jasminc_sha }
  let rd_jasmin2ec : @ev.ReadEntry = { path: "toolchains/jasmin2ec", sha256: jasmin2ec_sha }
  let rd_easycrypt : @ev.ReadEntry = { path: "toolchains/easycrypt", sha256: easycrypt_sha }

  let att_j2ec = cli_test_write_att(att_dir, "j2ec.log", "execution_log", "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec")
  let att_ec_ok = cli_test_write_att(att_dir, "ec_ok.log", "execution_log", "easycrypt: checked candidate/equiv_proof.ec proved " + goal_name)
  let att_ec_failed = cli_test_write_att(att_dir, "ec_failed.log", "execution_log", "PROOF FAILED: " + goal_name)
  let att_doit = cli_test_write_att(att_dir, "doit.log", "execution_log", "jasmin-ct --doit candidate/rewrite.jazz constant-time passed")
  let att_sct = cli_test_write_att(att_dir, "sct.log", "execution_log", "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed")
  let att_safe = cli_test_write_att(att_dir, "safe.log", "execution_log", "jasmin-checksafety candidate/rewrite.jazz safety passed")
  let att_erase = cli_test_write_att(att_dir, "erase.log", "execution_log", "binary-erasure candidate/rewrite.o erasure verified")
  let att_b1 = cli_test_write_att(att_dir, "b1.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)")
  let att_b2 = cli_test_write_att(att_dir, "b2.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)")

  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = ["jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o", "candidate/rewrite.s", "candidate/rewrite.jazz"]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = { artifact_id: "reference/ref.jazz", sha256: ref_jazz_sha, kind: "jasmin-reference" }

  let ext_env = cli_test_make_receipt(
    rcpt_dir + "/j2ec.json", row="Q12-04", backend="jasmin2ec", method_name="jasmin2ec-extract",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasmin2ec], attachments=[att_j2ec], tool="jasmin2ec",
    command=["jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz"],
    extra_extensions=[{ key: "x-jasmin.extracted-ec-sha256", value: @ev.ExtString(ext_ec_sha) }],
  )
  let ec_ok_env = cli_test_make_receipt(
    rcpt_dir + "/ec_ok.json", row="Q12-04", backend="easycrypt", method_name="easycrypt-equiv-proof",
    result=@ev.Proved, evidence_level=@ev.L2, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt], attachments=[att_ec_ok], tool="easycrypt",
    command=["easycrypt", "-check", "candidate/equiv_proof.ec"], reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      { key: "x-jasmin.equiv-theorem-sha256", value: @ev.ExtString(equiv_thm_sha) },
    ],
  )
  let ec_fail_env = cli_test_make_receipt(
    rcpt_dir + "/ec_fail.json", row="Q12-04", backend="easycrypt", method_name="easycrypt-equiv-proof",
    result=@ev.Proved, evidence_level=@ev.L2, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt], attachments=[att_ec_failed], tool="easycrypt",
    command=["easycrypt", "-check", "candidate/equiv_proof.ec"], reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      { key: "x-jasmin.equiv-theorem-sha256", value: @ev.ExtString(equiv_thm_sha) },
    ],
  )
  let doit_env = cli_test_make_receipt(
    rcpt_dir + "/doit.json", row="Q12-05", backend="jasmin-ct", method_name="jasmin-ct-doit",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_doit], tool="jasmin-ct",
    command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
  )
  let sct_env = cli_test_make_receipt(
    rcpt_dir + "/sct.json", row="Q12-06", backend="jasmin-ct", method_name="jasmin-ct-sct",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_sct], tool="jasmin-ct",
    command=["jasmin-ct", "--sct", "candidate/rewrite.jazz"],
  )
  let safe_env = cli_test_make_receipt(
    rcpt_dir + "/safe.json", row="Q12-07", backend="jasmin-checksafety", method_name="jasmin-checksafety",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_safe], tool="jasmin-checksafety",
    command=["jasmin-checksafety", "candidate/rewrite.jazz"],
  )
  let erase_env = cli_test_make_receipt(
    rcpt_dir + "/erase.json", row="Q12-10", backend="binary-erasure", method_name="binary-erasure-check",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_bin_sha,
    reads=[rd_cand_bin], attachments=[att_erase], tool="binary-erasure",
    command=["binary-erasure", "--check", "candidate/rewrite.o"],
  )
  let b1_env = cli_test_make_receipt(
    rcpt_dir + "/b1.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b1], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T04:00:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1") },
    ],
  )
  let b2_env = cli_test_make_receipt(
    rcpt_dir + "/b2.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b2], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T04:00:09Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-2") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-2") },
    ],
  )

  let write_policy = fn(path : String, ec_e : String, issuers_json : String) {
    let json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-policy/1\"," +
      "\"trusted_issuers\":" + issuers_json + "," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) + "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\"," +
      "\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + "," +
      "\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + "," +
      "\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + "," +
      "\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + "," +
      "\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\"," +
      "\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\"," +
      "\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\"," +
      "\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + "," +
      "\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\"," +
      "\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_env) + "," +
      "\"easycrypt_equiv\":" + json_escape(ec_e) + "," +
      "\"jasmin_ct_doit\":" + json_escape(doit_env) + "," +
      "\"jasmin_ct_sct\":" + json_escape(sct_env) + "," +
      "\"jasmin_checksafety\":" + json_escape(safe_env) + "," +
      "\"build_1\":" + json_escape(b1_env) + "," +
      "\"build_2\":" + json_escape(b2_env) + "," +
      "\"binary_erasure\":" + json_escape(erase_env) + "," +
      "\"hw_diff_test\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(path, json)
  }

  let write_candidate_bundle = fn(path : String, ec_p : String, embed_spoof_config : Bool, spoof_ec_e : String) {
    let spoof_prefix = if embed_spoof_config {
      "\"trusted_issuers\":{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) + "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\"," +
      "\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + "," +
      "\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + "," +
      "\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + "," +
      "\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + "," +
      "\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\"," +
      "\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\"," +
      "\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\"," +
      "\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + "," +
      "\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\"," +
      "\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_env) + "," +
      "\"easycrypt_equiv\":" + json_escape(spoof_ec_e) + "," +
      "\"jasmin_ct_doit\":" + json_escape(doit_env) + "," +
      "\"jasmin_ct_sct\":" + json_escape(sct_env) + "," +
      "\"jasmin_checksafety\":" + json_escape(safe_env) + "," +
      "\"build_1\":" + json_escape(b1_env) + "," +
      "\"build_2\":" + json_escape(b2_env) + "," +
      "\"binary_erasure\":" + json_escape(erase_env) + "," +
      "\"hw_diff_test\":\"\"" +
      "}" +
      "},"
    } else {
      ""
    }
    let json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-bundle/1\"," +
      spoof_prefix +
      "\"candidate\":{" +
      "\"candidate_id\":\"cand-w405-fu\"," +
      "\"candidate_jazz_path\":\"candidate/rewrite.jazz\"," +
      "\"candidate_asm_path\":\"candidate/rewrite.s\"," +
      "\"candidate_artifact_sha256\":" + json_escape(cand_bin_sha) + "," +
      "\"candidate_stack_zero_mode\":\"loopSCT\"," +
      "\"candidate_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id_1\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_1\":" + json_escape(cand_bin_sha) + "," +
      "\"build_env_id_2\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_2\":" + json_escape(cand_bin_sha) + "," +
      "\"receipts\":{" +
      "\"build_1_path\":\"receipts/b1.json\"," +
      "\"build_2_path\":\"receipts/b2.json\"," +
      "\"jasmin2ec_extract_path\":\"receipts/j2ec.json\"," +
      "\"easycrypt_equiv_path\":" + json_escape(ec_p) + "," +
      "\"jasmin_ct_doit_path\":\"receipts/doit.json\"," +
      "\"jasmin_ct_sct_path\":\"receipts/sct.json\"," +
      "\"jasmin_checksafety_path\":\"receipts/safe.json\"," +
      "\"binary_erasure_path\":\"receipts/erase.json\"," +
      "\"hw_diff_test_path\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(path, json)
  }

  let good_issuers = "{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}"
  let policy_ok = root + "/policy_ok.json"
  write_policy(policy_ok, ec_ok_env, good_issuers)
  let policy_ec_fail = root + "/policy_ec_fail.json"
  write_policy(policy_ec_fail, ec_fail_env, good_issuers)
  let policy_mismatched_env = root + "/policy_mismatched_env.json"
  write_policy(
    policy_mismatched_env,
    "0000000000000000000000000000000000000000000000000000000000000001",
    good_issuers,
  )
  let policy_other_issuer = root + "/policy_other_issuer.json"
  write_policy(
    policy_other_issuer,
    ec_ok_env,
    "{\"backend_lanes\":[\"other-trusted-lane\"],\"master_coordinators\":[\"coord-v1\"]}",
  )

  let bundle_with_self_cfg = root + "/bundle_self_cfg.json"
  write_candidate_bundle(bundle_with_self_cfg, "receipts/ec_ok.json", true, ec_ok_env)
  let bundle_pure_cand = root + "/bundle_pure_cand.json"
  write_candidate_bundle(bundle_pure_cand, "receipts/ec_ok.json", false, "")
  let bundle_ec_failed = root + "/bundle_ec_failed.json"
  write_candidate_bundle(bundle_ec_failed, "receipts/ec_fail.json", true, ec_fail_env)
  let bundle_needs_run = root + "/bundle_needs_run.json"
  write_candidate_bundle(bundle_needs_run, "", false, "")

  // 1. Missing --policy MUST fail closed with exit 1 and Q12-04[missing-checker-policy]
  let (rc_nopol, out_nopol) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--bundle", bundle_with_self_cfg,
    "--reads-dir", reads_dir, "--attachments-dir", att_dir,
  ])
  assert_eq(rc_nopol, 1)
  assert_true(out_nopol.contains("\"ok\":false"))
  assert_true(out_nopol.contains("\"accepted\":false"))
  assert_true(out_nopol.contains("Q12-04[missing-checker-policy]"))

  // 2. Astra exact W4-05 CLI probe: "PROOF FAILED: noncrypto_bounded_checksum_step_equiv" MUST fail closed even with matching --policy envelope
  let (rc_fail, out_fail) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", policy_ec_fail,
    "--bundle", bundle_ec_failed, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_fail, 1)
  assert_true(out_fail.contains("\"accepted\":false"))
  assert_true(out_fail.contains("\"awarded_level\":\"L0\""))
  assert_true(out_fail.contains("Q12-04[failed-execution-log]"))
  assert_true(out_fail.contains("Q12-04[missing-execution-attestation]"))

  // 3. Mismatched --policy expected envelope MUST fail closed even when --bundle embeds self-matching expected_envelopes
  let (rc_mism, out_mism) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", policy_mismatched_env,
    "--bundle", bundle_with_self_cfg, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_mism, 1)
  assert_true(out_mism.contains("\"accepted\":false"))
  assert_true(out_mism.contains("\"awarded_level\":\"L0\""))
  assert_true(out_mism.contains("Q12-04[missing-expected-envelope]"))
  assert_true(out_mism.contains("envelope digest mismatch"))

  // 4. --policy trusted_issuers governs exclusively (self-supplied bundle trusted_issuers is ignored)
  let (rc_iss, out_iss) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", policy_other_issuer,
    "--bundle", bundle_with_self_cfg, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_iss, 1)
  assert_true(out_iss.contains("\"accepted\":false"))

  // 5. Passing --bundle as --policy MUST be rejected fail-closed
  let (rc_alias, out_alias) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", bundle_with_self_cfg,
    "--bundle", bundle_with_self_cfg, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_alias, 1)
  assert_true(out_alias.contains("\"accepted\":false"))
  assert_true(out_alias.contains("Q12-04[missing-checker-policy]"))

  // 6. Valid independent --policy + pure candidate-only bundle (zero config in bundle) passes at L2
  let (rc_ok, out_ok) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", policy_ok,
    "--bundle", bundle_pure_cand, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"accepted\":true"))
  assert_true(out_ok.contains("\"awarded_level\":\"L2\""))

  // 7. Honest NEEDS-RUN preserved with valid --policy when EasyCrypt receipt is absent
  let (rc_nr, out_nr) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", policy_ok,
    "--bundle", bundle_needs_run, "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_nr, 1)
  assert_true(out_nr.contains("\"status\":\"NEEDS-RUN\""))
  assert_true(out_nr.contains("\"verdict\":\"unknown\""))
  assert_true(out_nr.contains("\"awarded_level\":\"L0\""))
  assert_true(out_nr.contains("Q12-13[missing-observation-needs-run]"))

  cli_test_rm_rec(root)
}

///|
test "W4-06 fu CLI: reject Astra failed doit and build_1 logs with independent --policy" {
  let env_vars = @env.get_env_vars()
  let scratch_base = match env_vars.get("TMPDIR") {
    Some(d) => if d != "" { d } else { "/tmp" }
    None => "/tmp"
  }
  let root = scratch_base + "/rg_cli_w406_fu_wbtest"
  cli_test_rm_rec(root)
  cli_test_mkdir(root)
  let reads_dir = root + "/reads"
  let att_dir = root + "/attachments"
  let rcpt_dir = root + "/receipts"
  cli_test_mkdir(reads_dir)
  cli_test_mkdir(reads_dir + "/reference")
  cli_test_mkdir(reads_dir + "/candidate")
  cli_test_mkdir(reads_dir + "/toolchains")
  cli_test_mkdir(att_dir)
  cli_test_mkdir(rcpt_dir)

  let tree = "cccccccccccccccccccccccccccccccccccccccc"
  let tc = "tc:sha256:" + @ev.sha256_utf8_hex("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz =
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let cand_jazz =
    #|// candidate w4-06 fu
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let ref_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let cand_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let ref_ec = "theory RefSpec.\n"
  let goal_name = "noncrypto_bounded_checksum_step_equiv"

  let ref_jazz_sha = cli_test_write_utf8(reads_dir + "/reference/ref.jazz", ref_jazz)
  let _ = cli_test_write_utf8(reads_dir + "/reference/ref.s", ref_asm)
  let ref_ec_sha = cli_test_write_utf8(reads_dir + "/reference/ref.ec", ref_ec)
  let ref_bin_sha = cli_test_write_utf8(reads_dir + "/reference/ref.o", "reference-elf-bytes")
  let cand_jazz_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.jazz", cand_jazz)
  let cand_asm_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.s", cand_asm)
  let cand_bin_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.o", "candidate-elf-bytes")
  let ext_ec_sha = cli_test_write_utf8(reads_dir + "/candidate/extracted.ec", "module CandExtracted = {}.\n")
  let equiv_thm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/equiv_proof.ec",
    "equiv " + goal_name + " : true. proof. trivial. qed.\n",
  )
  let jasminc_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasminc", "pinned-jasminc-2026.09.1")
  let jasmin2ec_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasmin2ec", "pinned-jasmin2ec-2026.09.1")
  let easycrypt_sha = cli_test_write_utf8(reads_dir + "/toolchains/easycrypt", "pinned-easycrypt-2026.10")

  let rd_cand_jazz : @ev.ReadEntry = { path: "candidate/rewrite.jazz", sha256: cand_jazz_sha }
  let rd_cand_bin : @ev.ReadEntry = { path: "candidate/rewrite.o", sha256: cand_bin_sha }
  let rd_ref_ec : @ev.ReadEntry = { path: "reference/ref.ec", sha256: ref_ec_sha }
  let rd_ext_ec : @ev.ReadEntry = { path: "candidate/extracted.ec", sha256: ext_ec_sha }
  let rd_equiv_thm : @ev.ReadEntry = { path: "candidate/equiv_proof.ec", sha256: equiv_thm_sha }
  let rd_jasminc : @ev.ReadEntry = { path: "toolchains/jasminc", sha256: jasminc_sha }
  let rd_jasmin2ec : @ev.ReadEntry = { path: "toolchains/jasmin2ec", sha256: jasmin2ec_sha }
  let rd_easycrypt : @ev.ReadEntry = { path: "toolchains/easycrypt", sha256: easycrypt_sha }

  let att_j2ec = cli_test_write_att(att_dir, "j2ec.log", "execution_log", "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec")
  let att_ec = cli_test_write_att(att_dir, "ec.log", "execution_log", "easycrypt: checked candidate/equiv_proof.ec proved " + goal_name)
  let att_doit_ok = cli_test_write_att(att_dir, "doit_ok.log", "execution_log", "jasmin-ct --doit candidate/rewrite.jazz constant-time passed")
  let att_doit_fail = cli_test_write_att(att_dir, "doit_fail.log", "execution_log", "FAILED: no check ran")
  let att_sct = cli_test_write_att(att_dir, "sct.log", "execution_log", "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed")
  let att_safe = cli_test_write_att(att_dir, "safe.log", "execution_log", "jasmin-checksafety candidate/rewrite.jazz safety passed")
  let att_erase = cli_test_write_att(att_dir, "erase.log", "execution_log", "binary-erasure candidate/rewrite.o erasure verified")
  let att_b1_ok = cli_test_write_att(att_dir, "b1_ok.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)")
  let att_b1_fail = cli_test_write_att(att_dir, "b1_fail.log", "build_log", "FAILED: no build ran")
  let att_b2 = cli_test_write_att(att_dir, "b2.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)")

  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = ["jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o", "candidate/rewrite.s", "candidate/rewrite.jazz"]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = { artifact_id: "reference/ref.jazz", sha256: ref_jazz_sha, kind: "jasmin-reference" }

  let ext_env = cli_test_make_receipt(
    rcpt_dir + "/j2ec.json", row="Q12-04", backend="jasmin2ec", method_name="jasmin2ec-extract",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasmin2ec], attachments=[att_j2ec], tool="jasmin2ec",
    command=["jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz"],
    extra_extensions=[{ key: "x-jasmin.extracted-ec-sha256", value: @ev.ExtString(ext_ec_sha) }],
  )
  let ec_env = cli_test_make_receipt(
    rcpt_dir + "/ec.json", row="Q12-04", backend="easycrypt", method_name="easycrypt-equiv-proof",
    result=@ev.Proved, evidence_level=@ev.L2, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt], attachments=[att_ec], tool="easycrypt",
    command=["easycrypt", "-check", "candidate/equiv_proof.ec"], reference_subject=Some(ref_sub),
    parent_digests=[ext_env],
    extra_extensions=[
      { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
      { key: "x-jasmin.equiv-theorem-sha256", value: @ev.ExtString(equiv_thm_sha) },
    ],
  )
  let doit_ok_env = cli_test_make_receipt(
    rcpt_dir + "/doit_ok.json", row="Q12-05", backend="jasmin-ct", method_name="jasmin-ct-doit",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_doit_ok], tool="jasmin-ct",
    command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
  )
  let doit_fail_env = cli_test_make_receipt(
    rcpt_dir + "/doit_fail.json", row="Q12-05", backend="jasmin-ct", method_name="jasmin-ct-doit",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_doit_fail], tool="jasmin-ct",
    command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
  )
  let sct_env = cli_test_make_receipt(
    rcpt_dir + "/sct.json", row="Q12-06", backend="jasmin-ct", method_name="jasmin-ct-sct",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_sct], tool="jasmin-ct",
    command=["jasmin-ct", "--sct", "candidate/rewrite.jazz"],
  )
  let safe_env = cli_test_make_receipt(
    rcpt_dir + "/safe.json", row="Q12-07", backend="jasmin-checksafety", method_name="jasmin-checksafety",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_safe], tool="jasmin-checksafety",
    command=["jasmin-checksafety", "candidate/rewrite.jazz"],
  )
  let erase_env = cli_test_make_receipt(
    rcpt_dir + "/erase.json", row="Q12-10", backend="binary-erasure", method_name="binary-erasure-check",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_bin_sha,
    reads=[rd_cand_bin], attachments=[att_erase], tool="binary-erasure",
    command=["binary-erasure", "--check", "candidate/rewrite.o"],
  )
  let b1_ok_env = cli_test_make_receipt(
    rcpt_dir + "/b1_ok.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b1_ok], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T04:00:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1") },
    ],
  )
  let b1_fail_env = cli_test_make_receipt(
    rcpt_dir + "/b1_fail.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b1_fail], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T04:00:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1-fail") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1-fail") },
    ],
  )
  let b2_env = cli_test_make_receipt(
    rcpt_dir + "/b2.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b2], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T04:00:09Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-2") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-2") },
    ],
  )

  let write_pair = fn(pol_p : String, bun_p : String, doit_p : String, doit_e : String, b1_p : String, b1_e : String) {
    let pol_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-policy/1\"," +
      "\"trusted_issuers\":{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) + "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\"," +
      "\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + "," +
      "\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + "," +
      "\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + "," +
      "\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + "," +
      "\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\"," +
      "\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\"," +
      "\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\"," +
      "\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + "," +
      "\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\"," +
      "\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_env) + "," +
      "\"easycrypt_equiv\":" + json_escape(ec_env) + "," +
      "\"jasmin_ct_doit\":" + json_escape(doit_e) + "," +
      "\"jasmin_ct_sct\":" + json_escape(sct_env) + "," +
      "\"jasmin_checksafety\":" + json_escape(safe_env) + "," +
      "\"build_1\":" + json_escape(b1_e) + "," +
      "\"build_2\":" + json_escape(b2_env) + "," +
      "\"binary_erasure\":" + json_escape(erase_env) + "," +
      "\"hw_diff_test\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(pol_p, pol_json)
    let bun_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-bundle/1\"," +
      "\"candidate\":{" +
      "\"candidate_id\":\"cand-w406-fu\"," +
      "\"candidate_jazz_path\":\"candidate/rewrite.jazz\"," +
      "\"candidate_asm_path\":\"candidate/rewrite.s\"," +
      "\"candidate_artifact_sha256\":" + json_escape(cand_bin_sha) + "," +
      "\"candidate_stack_zero_mode\":\"loopSCT\"," +
      "\"candidate_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id_1\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_1\":" + json_escape(cand_bin_sha) + "," +
      "\"build_env_id_2\":" + json_escape(build_env) + "," +
      "\"build_artifact_sha256_2\":" + json_escape(cand_bin_sha) + "," +
      "\"receipts\":{" +
      "\"build_1_path\":" + json_escape(b1_p) + "," +
      "\"build_2_path\":\"receipts/b2.json\"," +
      "\"jasmin2ec_extract_path\":\"receipts/j2ec.json\"," +
      "\"easycrypt_equiv_path\":\"receipts/ec.json\"," +
      "\"jasmin_ct_doit_path\":" + json_escape(doit_p) + "," +
      "\"jasmin_ct_sct_path\":\"receipts/sct.json\"," +
      "\"jasmin_checksafety_path\":\"receipts/safe.json\"," +
      "\"binary_erasure_path\":\"receipts/erase.json\"," +
      "\"hw_diff_test_path\":\"\"" +
      "}" +
      "}" +
      "}"
    let _ = cli_test_write_utf8(bun_p, bun_json)
  }

  // 1. Astra W4-06 CLI probe 1: doit log = "FAILED: no check ran" MUST fail closed
  write_pair(
    root + "/pol_doit_fail.json", root + "/bun_doit_fail.json",
    "receipts/doit_fail.json", doit_fail_env, "receipts/b1_ok.json", b1_ok_env,
  )
  let (rc_doit, out_doit) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", root + "/pol_doit_fail.json",
    "--bundle", root + "/bun_doit_fail.json", "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_doit, 1)
  assert_true(out_doit.contains("\"accepted\":false"))
  assert_true(out_doit.contains("\"awarded_level\":\"L0\""))
  assert_true(out_doit.contains("Q12-05[failed-ct-log]"))
  assert_true(out_doit.contains("Q12-04[missing-execution-attestation]"))

  // 2. Astra W4-06 CLI probe 2: build_1 log = "FAILED: no build ran" MUST fail closed
  write_pair(
    root + "/pol_b1_fail.json", root + "/bun_b1_fail.json",
    "receipts/doit_ok.json", doit_ok_env, "receipts/b1_fail.json", b1_fail_env,
  )
  let (rc_b1, out_b1) = run_cli([
    "rewrite_gate_cli", "check-candidate", "--policy", root + "/pol_b1_fail.json",
    "--bundle", root + "/bun_b1_fail.json", "--reads-dir", reads_dir,
    "--attachments-dir", att_dir,
  ])
  assert_eq(rc_b1, 1)
  assert_true(out_b1.contains("\"accepted\":false"))
  assert_true(out_b1.contains("\"awarded_level\":\"L0\""))
  assert_true(out_b1.contains("Q12-12[failed-build-log]"))
  assert_true(out_b1.contains("Q12-12[missing-build-attestation]"))

  cli_test_rm_rec(root)
}

///|
test "W4-05 fu2 CLI: reject Astra ExitCode: 1, Proof unsuccessful, signal 9, duplicate terminal, and unrecognized trailing EasyCrypt lines" {
  let env_vars = @env.get_env_vars()
  let scratch_base = match env_vars.get("TMPDIR") {
    Some(d) => if d != "" { d } else { "/tmp" }
    None => "/tmp"
  }
  let root = scratch_base + "/rg_cli_w405_fu2_wbtest"
  cli_test_rm_rec(root)
  cli_test_mkdir(root)
  let reads_dir = root + "/reads"
  let att_dir = root + "/attachments"
  let rcpt_dir = root + "/receipts"
  cli_test_mkdir(reads_dir)
  cli_test_mkdir(reads_dir + "/reference")
  cli_test_mkdir(reads_dir + "/candidate")
  cli_test_mkdir(reads_dir + "/toolchains")
  cli_test_mkdir(att_dir)
  cli_test_mkdir(rcpt_dir)

  let tree = "dddddddddddddddddddddddddddddddddddddddd"
  let tc = "tc:sha256:" + @ev.sha256_utf8_hex("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz =
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let cand_jazz =
    #|// candidate w4-05 fu2
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let ref_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let cand_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let ref_ec = "theory RefSpec.\n"
  let goal_name = "noncrypto_bounded_checksum_step_equiv"

  let ref_jazz_sha = cli_test_write_utf8(reads_dir + "/reference/ref.jazz", ref_jazz)
  let _ = cli_test_write_utf8(reads_dir + "/reference/ref.s", ref_asm)
  let ref_ec_sha = cli_test_write_utf8(reads_dir + "/reference/ref.ec", ref_ec)
  let ref_bin_sha = cli_test_write_utf8(reads_dir + "/reference/ref.o", "reference-elf-bytes")
  let cand_jazz_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.jazz", cand_jazz)
  let cand_asm_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.s", cand_asm)
  let cand_bin_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.o", "candidate-elf-bytes")
  let ext_ec_sha = cli_test_write_utf8(reads_dir + "/candidate/extracted.ec", "module CandExtracted = {}.\n")
  let equiv_thm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/equiv_proof.ec",
    "equiv " + goal_name + " : true. proof. trivial. qed.\n",
  )
  let jasminc_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasminc", "pinned-jasminc-2026.09.1")
  let jasmin2ec_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasmin2ec", "pinned-jasmin2ec-2026.09.1")
  let easycrypt_sha = cli_test_write_utf8(reads_dir + "/toolchains/easycrypt", "pinned-easycrypt-2026.10")

  let rd_cand_jazz : @ev.ReadEntry = { path: "candidate/rewrite.jazz", sha256: cand_jazz_sha }
  let rd_cand_bin : @ev.ReadEntry = { path: "candidate/rewrite.o", sha256: cand_bin_sha }
  let rd_ref_ec : @ev.ReadEntry = { path: "reference/ref.ec", sha256: ref_ec_sha }
  let rd_ext_ec : @ev.ReadEntry = { path: "candidate/extracted.ec", sha256: ext_ec_sha }
  let rd_equiv_thm : @ev.ReadEntry = { path: "candidate/equiv_proof.ec", sha256: equiv_thm_sha }
  let rd_jasminc : @ev.ReadEntry = { path: "toolchains/jasminc", sha256: jasminc_sha }
  let rd_jasmin2ec : @ev.ReadEntry = { path: "toolchains/jasmin2ec", sha256: jasmin2ec_sha }
  let rd_easycrypt : @ev.ReadEntry = { path: "toolchains/easycrypt", sha256: easycrypt_sha }

  let att_j2ec = cli_test_write_att(att_dir, "j2ec.log", "execution_log", "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec")
  let att_doit = cli_test_write_att(att_dir, "doit.log", "execution_log", "jasmin-ct --doit candidate/rewrite.jazz constant-time passed")
  let att_sct = cli_test_write_att(att_dir, "sct.log", "execution_log", "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed")
  let att_safe = cli_test_write_att(att_dir, "safe.log", "execution_log", "jasmin-checksafety candidate/rewrite.jazz safety passed")
  let att_erase = cli_test_write_att(att_dir, "erase.log", "execution_log", "binary-erasure candidate/rewrite.o erasure verified")
  let att_b1 = cli_test_write_att(att_dir, "b1.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)")
  let att_b2 = cli_test_write_att(att_dir, "b2.log", "build_log", "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)")

  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = ["jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o", "candidate/rewrite.s", "candidate/rewrite.jazz"]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = { artifact_id: "reference/ref.jazz", sha256: ref_jazz_sha, kind: "jasmin-reference" }

  let ext_env = cli_test_make_receipt(
    rcpt_dir + "/j2ec.json", row="Q12-04", backend="jasmin2ec", method_name="jasmin2ec-extract",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasmin2ec], attachments=[att_j2ec], tool="jasmin2ec",
    command=["jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz"],
    extra_extensions=[{ key: "x-jasmin.extracted-ec-sha256", value: @ev.ExtString(ext_ec_sha) }],
  )
  let doit_env = cli_test_make_receipt(
    rcpt_dir + "/doit.json", row="Q12-05", backend="jasmin-ct", method_name="jasmin-ct-doit",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_doit], tool="jasmin-ct",
    command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
  )
  let sct_env = cli_test_make_receipt(
    rcpt_dir + "/sct.json", row="Q12-06", backend="jasmin-ct", method_name="jasmin-ct-sct",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_sct], tool="jasmin-ct",
    command=["jasmin-ct", "--sct", "candidate/rewrite.jazz"],
  )
  let safe_env = cli_test_make_receipt(
    rcpt_dir + "/safe.json", row="Q12-07", backend="jasmin-checksafety", method_name="jasmin-checksafety",
    result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz], attachments=[att_safe], tool="jasmin-checksafety",
    command=["jasmin-checksafety", "candidate/rewrite.jazz"],
  )
  let erase_env = cli_test_make_receipt(
    rcpt_dir + "/erase.json", row="Q12-10", backend="binary-erasure", method_name="binary-erasure-check",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_bin_sha,
    reads=[rd_cand_bin], attachments=[att_erase], tool="binary-erasure",
    command=["binary-erasure", "--check", "candidate/rewrite.o"],
  )
  let b1_env = cli_test_make_receipt(
    rcpt_dir + "/b1.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b1], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T05:00:01Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1") },
    ],
  )
  let b2_env = cli_test_make_receipt(
    rcpt_dir + "/b2.json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
    result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
    reads=[rd_cand_jazz, rd_jasminc], attachments=[att_b2], tool="jasminc", command=jasminc_cmd,
    started_at="2026-12-20T05:00:09Z",
    extra_extensions=[
      { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
      { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
      { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
      { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
      { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
      { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-2") },
      { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-2") },
    ],
  )

  let run_ec_case = fn(tag : String, ec_log_text : String) -> (Int, String) {
    let att_ec = cli_test_write_att(att_dir, "ec_" + tag + ".log", "execution_log", ec_log_text)
    let ec_env = cli_test_make_receipt(
      rcpt_dir + "/ec_" + tag + ".json", row="Q12-04", backend="easycrypt", method_name="easycrypt-equiv-proof",
      result=@ev.Proved, evidence_level=@ev.L2, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt], attachments=[att_ec], tool="easycrypt",
      command=["easycrypt", "-check", "candidate/equiv_proof.ec"], reference_subject=Some(ref_sub),
      parent_digests=[ext_env],
      extra_extensions=[
        { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
        { key: "x-jasmin.equiv-theorem-sha256", value: @ev.ExtString(equiv_thm_sha) },
      ],
    )
    let pol_p = root + "/pol_" + tag + ".json"
    let bun_p = root + "/bun_" + tag + ".json"
    let pol_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-policy/1\"," +
      "\"trusted_issuers\":{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) + "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\",\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + ",\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + ",\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + ",\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + ",\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\",\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\",\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\",\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + ",\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\",\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_env) + ",\"easycrypt_equiv\":" + json_escape(ec_env) + "," +
      "\"jasmin_ct_doit\":" + json_escape(doit_env) + ",\"jasmin_ct_sct\":" + json_escape(sct_env) + "," +
      "\"jasmin_checksafety\":" + json_escape(safe_env) + ",\"build_1\":" + json_escape(b1_env) + "," +
      "\"build_2\":" + json_escape(b2_env) + ",\"binary_erasure\":" + json_escape(erase_env) + ",\"hw_diff_test\":\"\"}" +
      "}}"
    let _ = cli_test_write_utf8(pol_p, pol_json)
    let bun_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-bundle/1\"," +
      "\"candidate\":{" +
      "\"candidate_id\":\"cand-w405-fu2\",\"candidate_jazz_path\":\"candidate/rewrite.jazz\"," +
      "\"candidate_asm_path\":\"candidate/rewrite.s\",\"candidate_artifact_sha256\":" + json_escape(cand_bin_sha) + "," +
      "\"candidate_stack_zero_mode\":\"loopSCT\",\"candidate_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id_1\":" + json_escape(build_env) + ",\"build_artifact_sha256_1\":" + json_escape(cand_bin_sha) + "," +
      "\"build_env_id_2\":" + json_escape(build_env) + ",\"build_artifact_sha256_2\":" + json_escape(cand_bin_sha) + "," +
      "\"receipts\":{" +
      "\"build_1_path\":\"receipts/b1.json\",\"build_2_path\":\"receipts/b2.json\"," +
      "\"jasmin2ec_extract_path\":\"receipts/j2ec.json\",\"easycrypt_equiv_path\":" + json_escape("receipts/ec_" + tag + ".json") + "," +
      "\"jasmin_ct_doit_path\":\"receipts/doit.json\",\"jasmin_ct_sct_path\":\"receipts/sct.json\"," +
      "\"jasmin_checksafety_path\":\"receipts/safe.json\",\"binary_erasure_path\":\"receipts/erase.json\",\"hw_diff_test_path\":\"\"}" +
      "}}"
    let _ = cli_test_write_utf8(bun_p, bun_json)
    run_cli([
      "rewrite_gate_cli", "check-candidate", "--policy", pol_p,
      "--bundle", bun_p, "--reads-dir", reads_dir, "--attachments-dir", att_dir,
    ])
  }

  let canon = "easycrypt: checked candidate/equiv_proof.ec proved " + goal_name
  // Positive control passes at L2
  let (rc_ok, out_ok) = run_ec_case("ok", canon)
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"accepted\":true"))
  assert_true(out_ok.contains("\"awarded_level\":\"L2\""))

  // Astra exact W4-05 fu2 probes MUST all reject fail-closed at L0
  let cases : Array[(String, String)] = [
    ("exitcode1", canon + "\nExitCode: 1"),
    ("unsucc", canon + "\nProof unsuccessful"),
    ("sig9", canon + "\nProcess terminated by signal 9"),
    ("dup", canon + "\n" + canon),
    ("status", canon + "\nStatus: something"),
  ]
  for pair in cases {
    let (rc, out) = run_ec_case(pair.0, pair.1)
    assert_eq(rc, 1)
    assert_true(out.contains("\"accepted\":false"))
    assert_true(out.contains("\"awarded_level\":\"L0\""))
    assert_true(out.contains("Q12-04[failed-execution-log]"))
    assert_true(out.contains("Q12-04[unrecognized-log-record]"))
  }

  cli_test_rm_rec(root)
}

///|
test "W4-06 fu2 CLI: reject Astra ExitCode: 1 and signal 9 across all 8 remaining observation slots" {
  let env_vars = @env.get_env_vars()
  let scratch_base = match env_vars.get("TMPDIR") {
    Some(d) => if d != "" { d } else { "/tmp" }
    None => "/tmp"
  }
  let root = scratch_base + "/rg_cli_w406_fu2_wbtest"
  cli_test_rm_rec(root)
  cli_test_mkdir(root)
  let reads_dir = root + "/reads"
  let att_dir = root + "/attachments"
  let rcpt_dir = root + "/receipts"
  cli_test_mkdir(reads_dir)
  cli_test_mkdir(reads_dir + "/reference")
  cli_test_mkdir(reads_dir + "/candidate")
  cli_test_mkdir(reads_dir + "/toolchains")
  cli_test_mkdir(att_dir)
  cli_test_mkdir(rcpt_dir)

  let tree = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  let tc = "tc:sha256:" + @ev.sha256_utf8_hex("toolchain.lock-jasmin-2026.09.1")
  let ref_jazz =
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  return x;
    #|}
  let cand_jazz =
    #|// candidate w4-06 fu2 with new instruction RORX_64
    #|export fn f(reg u64 p, reg u64 x) -> reg u64 {
    #|  reg u64 msf;
    #|  msf = #init_msf();
    #|  p = #protect(p, msf);
    #|  x = #RORX_64(x, 3);
    #|  return x;
    #|}
  let ref_asm = ".text\n.globl f\nf:\n  movq %rsi, %rax\n  ret\n"
  let cand_asm = ".text\n.globl f\nf:\n  rorxq $3, %rsi, %rax\n  ret\n"
  let ref_ec = "theory RefSpec.\n"
  let goal_name = "noncrypto_bounded_checksum_step_equiv"

  let ref_jazz_sha = cli_test_write_utf8(reads_dir + "/reference/ref.jazz", ref_jazz)
  let _ = cli_test_write_utf8(reads_dir + "/reference/ref.s", ref_asm)
  let ref_ec_sha = cli_test_write_utf8(reads_dir + "/reference/ref.ec", ref_ec)
  let ref_bin_sha = cli_test_write_utf8(reads_dir + "/reference/ref.o", "reference-elf-bytes")
  let cand_jazz_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.jazz", cand_jazz)
  let cand_asm_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.s", cand_asm)
  let cand_bin_sha = cli_test_write_utf8(reads_dir + "/candidate/rewrite.o", "candidate-elf-bytes")
  let ext_ec_sha = cli_test_write_utf8(reads_dir + "/candidate/extracted.ec", "module CandExtracted = {}.\n")
  let equiv_thm_sha = cli_test_write_utf8(
    reads_dir + "/candidate/equiv_proof.ec",
    "equiv " + goal_name + " : true. proof. trivial. qed.\n",
  )
  let jasminc_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasminc", "pinned-jasminc-2026.09.1")
  let jasmin2ec_sha = cli_test_write_utf8(reads_dir + "/toolchains/jasmin2ec", "pinned-jasmin2ec-2026.09.1")
  let easycrypt_sha = cli_test_write_utf8(reads_dir + "/toolchains/easycrypt", "pinned-easycrypt-2026.10")

  let rd_cand_jazz : @ev.ReadEntry = { path: "candidate/rewrite.jazz", sha256: cand_jazz_sha }
  let rd_ref_bin : @ev.ReadEntry = { path: "reference/ref.o", sha256: ref_bin_sha }
  let rd_cand_bin : @ev.ReadEntry = { path: "candidate/rewrite.o", sha256: cand_bin_sha }
  let rd_ref_ec : @ev.ReadEntry = { path: "reference/ref.ec", sha256: ref_ec_sha }
  let rd_ext_ec : @ev.ReadEntry = { path: "candidate/extracted.ec", sha256: ext_ec_sha }
  let rd_equiv_thm : @ev.ReadEntry = { path: "candidate/equiv_proof.ec", sha256: equiv_thm_sha }
  let rd_jasminc : @ev.ReadEntry = { path: "toolchains/jasminc", sha256: jasminc_sha }
  let rd_jasmin2ec : @ev.ReadEntry = { path: "toolchains/jasmin2ec", sha256: jasmin2ec_sha }
  let rd_easycrypt : @ev.ReadEntry = { path: "toolchains/easycrypt", sha256: easycrypt_sha }

  let flags = ["-arch", "x86-64", "-stack-zero", "loopSCT", "-wall"]
  let jasminc_cmd = ["jasminc", "-arch", "x86-64", "-stack-zero", "loopSCT", "-wall", "-o", "candidate/rewrite.s", "candidate/rewrite.jazz"]
  let build_env = "x86_64-linux-jasmin-2026.09.1"
  let ref_sub : @ev.ReferenceSubject = { artifact_id: "reference/ref.jazz", sha256: ref_jazz_sha, kind: "jasmin-reference" }

  let j2ec_ok_txt = "jasmin2ec: extracted candidate/rewrite.jazz -> candidate/extracted.ec"
  let ec_ok_txt = "easycrypt: checked candidate/equiv_proof.ec proved " + goal_name
  let doit_ok_txt = "jasmin-ct --doit candidate/rewrite.jazz constant-time passed"
  let sct_ok_txt = "jasmin-ct --sct candidate/rewrite.jazz speculative constant-time passed"
  let safe_ok_txt = "jasmin-checksafety candidate/rewrite.jazz safety passed"
  let erase_ok_txt = "binary-erasure candidate/rewrite.o erasure verified"
  let b1_ok_txt = "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 1)"
  let b2_ok_txt = "jasminc: compiled candidate/rewrite.jazz -> candidate/rewrite.s (run 2)"
  let hw_ok_txt = "hardware-diff candidate/rewrite.o diff passed"

  let run_slot_case = fn(
    tag : String,
    slot_name : String,
    override_log : String,
  ) -> (Int, String) {
    let j2_txt = if slot_name == "j2ec" { override_log } else { j2ec_ok_txt }
    let d_txt = if slot_name == "doit" { override_log } else { doit_ok_txt }
    let s_txt = if slot_name == "sct" { override_log } else { sct_ok_txt }
    let sf_txt = if slot_name == "safe" { override_log } else { safe_ok_txt }
    let er_txt = if slot_name == "erase" { override_log } else { erase_ok_txt }
    let u1_txt = if slot_name == "b1" { override_log } else { b1_ok_txt }
    let u2_txt = if slot_name == "b2" { override_log } else { b2_ok_txt }
    let hw_txt = if slot_name == "hw" { override_log } else { hw_ok_txt }

    let a_j2 = cli_test_write_att(att_dir, "j2_" + tag + ".log", "execution_log", j2_txt)
    let a_ec = cli_test_write_att(att_dir, "ec_" + tag + ".log", "execution_log", ec_ok_txt)
    let a_d = cli_test_write_att(att_dir, "d_" + tag + ".log", "execution_log", d_txt)
    let a_s = cli_test_write_att(att_dir, "s_" + tag + ".log", "execution_log", s_txt)
    let a_sf = cli_test_write_att(att_dir, "sf_" + tag + ".log", "execution_log", sf_txt)
    let a_er = cli_test_write_att(att_dir, "er_" + tag + ".log", "execution_log", er_txt)
    let a_u1 = cli_test_write_att(att_dir, "u1_" + tag + ".log", "build_log", u1_txt)
    let a_u2 = cli_test_write_att(att_dir, "u2_" + tag + ".log", "build_log", u2_txt)
    let a_hw = cli_test_write_att(att_dir, "hw_" + tag + ".log", "execution_log", hw_txt)

    let ext_e = cli_test_make_receipt(
      rcpt_dir + "/j2_" + tag + ".json", row="Q12-04", backend="jasmin2ec", method_name="jasmin2ec-extract",
      result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz, rd_jasmin2ec], attachments=[a_j2], tool="jasmin2ec",
      command=["jasmin2ec", "-o", "candidate/extracted.ec", "candidate/rewrite.jazz"],
      extra_extensions=[{ key: "x-jasmin.extracted-ec-sha256", value: @ev.ExtString(ext_ec_sha) }],
    )
    let ec_e = cli_test_make_receipt(
      rcpt_dir + "/ec_" + tag + ".json", row="Q12-04", backend="easycrypt", method_name="easycrypt-equiv-proof",
      result=@ev.Proved, evidence_level=@ev.L2, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_ref_ec, rd_ext_ec, rd_equiv_thm, rd_easycrypt], attachments=[a_ec], tool="easycrypt",
      command=["easycrypt", "-check", "candidate/equiv_proof.ec"], reference_subject=Some(ref_sub),
      parent_digests=[ext_e],
      extra_extensions=[
        { key: "x-jasmin.equiv-goal-name", value: @ev.ExtString(goal_name) },
        { key: "x-jasmin.equiv-theorem-sha256", value: @ev.ExtString(equiv_thm_sha) },
      ],
    )
    let d_e = cli_test_make_receipt(
      rcpt_dir + "/d_" + tag + ".json", row="Q12-05", backend="jasmin-ct", method_name="jasmin-ct-doit",
      result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz], attachments=[a_d], tool="jasmin-ct",
      command=["jasmin-ct", "--doit", "candidate/rewrite.jazz"],
    )
    let s_e = cli_test_make_receipt(
      rcpt_dir + "/s_" + tag + ".json", row="Q12-06", backend="jasmin-ct", method_name="jasmin-ct-sct",
      result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz], attachments=[a_s], tool="jasmin-ct",
      command=["jasmin-ct", "--sct", "candidate/rewrite.jazz"],
    )
    let sf_e = cli_test_make_receipt(
      rcpt_dir + "/sf_" + tag + ".json", row="Q12-07", backend="jasmin-checksafety", method_name="jasmin-checksafety",
      result=@ev.Passed, evidence_level=@ev.L1, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz], attachments=[a_sf], tool="jasmin-checksafety",
      command=["jasmin-checksafety", "candidate/rewrite.jazz"],
    )
    let er_e = cli_test_make_receipt(
      rcpt_dir + "/er_" + tag + ".json", row="Q12-10", backend="binary-erasure", method_name="binary-erasure-check",
      result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_bin_sha,
      reads=[rd_cand_bin], attachments=[a_er], tool="binary-erasure",
      command=["binary-erasure", "--check", "candidate/rewrite.o"],
    )
    let u1_e = cli_test_make_receipt(
      rcpt_dir + "/u1_" + tag + ".json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
      result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz, rd_jasminc], attachments=[a_u1], tool="jasminc", command=jasminc_cmd,
      started_at="2026-12-20T05:20:01Z",
      extra_extensions=[
        { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
        { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
        { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
        { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
        { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
        { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-1") },
        { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-1") },
      ],
    )
    let u2_e = cli_test_make_receipt(
      rcpt_dir + "/u2_" + tag + ".json", row="Q12-12", backend="jasminc", method_name="jasminc-repro-build",
      result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_jazz_sha,
      reads=[rd_cand_jazz, rd_jasminc], attachments=[a_u2], tool="jasminc", command=jasminc_cmd,
      started_at="2026-12-20T05:20:09Z",
      extra_extensions=[
        { key: "x-jasmin.build-env-id", value: @ev.ExtString(build_env) },
        { key: "x-jasmin.stack-zero-mode", value: @ev.ExtString("loopSCT") },
        { key: "x-jasmin.compile-flags", value: @ev.ExtStringArray(flags) },
        { key: "x-jasmin.emitted-asm-sha256", value: @ev.ExtString(cand_asm_sha) },
        { key: "x-jasmin.emitted-binary-sha256", value: @ev.ExtString(cand_bin_sha) },
        { key: "x-jasmin.build-run-id", value: @ev.ExtString("run-2") },
        { key: "x-jasmin.build-nonce", value: @ev.ExtString("nonce-2") },
      ],
    )
    let hw_e = cli_test_make_receipt(
      rcpt_dir + "/hw_" + tag + ".json", row="Q12-14", backend="hardware-diff-test", method_name="hardware-diff-test",
      result=@ev.Passed, evidence_level=@ev.L0, tree~, toolchain_digest=tc, candidate_sha256=cand_bin_sha,
      reads=[rd_ref_bin, rd_cand_bin], attachments=[a_hw], tool="hardware-diff-test",
      command=["hardware-diff-test", "reference/ref.o", "candidate/rewrite.o"],
      extra_extensions=[
        { key: "x-jasmin.covered_instructions", value: @ev.ExtStringArray(["RORX_64", "RORXQ"]) },
      ],
    )
    let pol_p = root + "/pol_" + tag + ".json"
    let bun_p = root + "/bun_" + tag + ".json"
    let pol_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-policy/1\"," +
      "\"trusted_issuers\":{\"backend_lanes\":[\"jasmin-lane-v1\"],\"master_coordinators\":[\"coord-v1\"]}," +
      "\"trust_catalog\":{\"catalog_name\":\"jasmin-rewrite-v1\",\"catalog_sha256\":" +
      json_escape(@ev.sha256_utf8_hex("jasmin-rewrite-v1")) + "}," +
      "\"config\":{" +
      "\"target_arch\":\"x86-64\",\"jasminc_version\":\"2026.09.1\"," +
      "\"pinned_jasminc_sha256\":" + json_escape(jasminc_sha) + ",\"pinned_jasminc_binary_path\":\"toolchains/jasminc\"," +
      "\"pinned_jasmin2ec_sha256\":" + json_escape(jasmin2ec_sha) + ",\"pinned_jasmin2ec_binary_path\":\"toolchains/jasmin2ec\"," +
      "\"pinned_easycrypt_sha256\":" + json_escape(easycrypt_sha) + ",\"pinned_easycrypt_binary_path\":\"toolchains/easycrypt\"," +
      "\"expected_tree_oid\":" + json_escape(tree) + ",\"expected_toolchain_digest\":" + json_escape(tc) + "," +
      "\"frozen_reference_jazz_path\":\"reference/ref.jazz\",\"frozen_reference_jazz_sha256\":" + json_escape(ref_jazz_sha) + "," +
      "\"frozen_reference_ec_path\":\"reference/ref.ec\",\"frozen_reference_ec_sha256\":" + json_escape(ref_ec_sha) + "," +
      "\"frozen_reference_binary_path\":\"reference/ref.o\",\"frozen_reference_binary_sha256\":" + json_escape(ref_bin_sha) + "," +
      "\"frozen_reference_asm_path\":\"reference/ref.s\"," +
      "\"expected_equiv_goal_name\":" + json_escape(goal_name) + ",\"expected_equiv_theorem_sha256\":" + json_escape(equiv_thm_sha) + "," +
      "\"reference_stack_zero_mode\":\"loopSCT\",\"reference_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id\":" + json_escape(build_env) + "," +
      "\"expected_envelopes\":{" +
      "\"jasmin2ec_extract\":" + json_escape(ext_e) + ",\"easycrypt_equiv\":" + json_escape(ec_e) + "," +
      "\"jasmin_ct_doit\":" + json_escape(d_e) + ",\"jasmin_ct_sct\":" + json_escape(s_e) + "," +
      "\"jasmin_checksafety\":" + json_escape(sf_e) + ",\"build_1\":" + json_escape(u1_e) + "," +
      "\"build_2\":" + json_escape(u2_e) + ",\"binary_erasure\":" + json_escape(er_e) + "," +
      "\"hw_diff_test\":" + json_escape(hw_e) + "}" +
      "}}"
    let _ = cli_test_write_utf8(pol_p, pol_json)
    let bun_json =
      "{" +
      "\"schema\":\"silverfire-jasmin-rewrite-bundle/1\"," +
      "\"candidate\":{" +
      "\"candidate_id\":\"cand-w406-fu2\",\"candidate_jazz_path\":\"candidate/rewrite.jazz\"," +
      "\"candidate_asm_path\":\"candidate/rewrite.s\",\"candidate_artifact_sha256\":" + json_escape(cand_bin_sha) + "," +
      "\"candidate_stack_zero_mode\":\"loopSCT\",\"candidate_compile_flags\":[\"-arch\",\"x86-64\",\"-stack-zero\",\"loopSCT\",\"-wall\"]," +
      "\"build_env_id_1\":" + json_escape(build_env) + ",\"build_artifact_sha256_1\":" + json_escape(cand_bin_sha) + "," +
      "\"build_env_id_2\":" + json_escape(build_env) + ",\"build_artifact_sha256_2\":" + json_escape(cand_bin_sha) + "," +
      "\"receipts\":{" +
      "\"build_1_path\":" + json_escape("receipts/u1_" + tag + ".json") + "," +
      "\"build_2_path\":" + json_escape("receipts/u2_" + tag + ".json") + "," +
      "\"jasmin2ec_extract_path\":" + json_escape("receipts/j2_" + tag + ".json") + "," +
      "\"easycrypt_equiv_path\":" + json_escape("receipts/ec_" + tag + ".json") + "," +
      "\"jasmin_ct_doit_path\":" + json_escape("receipts/d_" + tag + ".json") + "," +
      "\"jasmin_ct_sct_path\":" + json_escape("receipts/s_" + tag + ".json") + "," +
      "\"jasmin_checksafety_path\":" + json_escape("receipts/sf_" + tag + ".json") + "," +
      "\"binary_erasure_path\":" + json_escape("receipts/er_" + tag + ".json") + "," +
      "\"hw_diff_test_path\":" + json_escape("receipts/hw_" + tag + ".json") + "}" +
      "}}"
    let _ = cli_test_write_utf8(bun_p, bun_json)
    run_cli([
      "rewrite_gate_cli", "check-candidate", "--policy", pol_p,
      "--bundle", bun_p, "--reads-dir", reads_dir, "--attachments-dir", att_dir,
    ])
  }

  // Positive control with all 9 slots passes at L2
  let (rc_ok, out_ok) = run_slot_case("ok", "", "")
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"accepted\":true"))
  assert_true(out_ok.contains("\"awarded_level\":\"L2\""))

  // Astra W4-06 probes: ExitCode: 1 AND Process terminated by signal 9 across EVERY remaining slot
  let slot_specs : Array[(String, String, String)] = [
    ("j2ec", j2ec_ok_txt, "Q12-04[failed-execution-log]"),
    ("doit", doit_ok_txt, "Q12-05[failed-ct-log]"),
    ("sct", sct_ok_txt, "Q12-06[failed-sct-log]"),
    ("safe", safe_ok_txt, "Q12-07[failed-safety-log]"),
    ("b1", b1_ok_txt, "Q12-12[failed-build-log]"),
    ("b2", b2_ok_txt, "Q12-12[failed-build-log]"),
    ("erase", erase_ok_txt, "Q12-10[failed-erasure-log]"),
    ("hw", hw_ok_txt, "Q12-11[failed-diff-log]"),
  ]
  for spec in slot_specs {
    let (rc1, out1) = run_slot_case(spec.0 + "_ec1", spec.0, spec.1 + "\nExitCode: 1")
    assert_eq(rc1, 1)
    assert_true(out1.contains("\"accepted\":false"))
    assert_true(out1.contains("\"awarded_level\":\"L0\""))
    assert_true(out1.contains(spec.2))
    assert_true(out1.contains("Q12-04[unrecognized-log-record]"))

    let (rc2, out2) = run_slot_case(spec.0 + "_sig9", spec.0, spec.1 + "\nProcess terminated by signal 9")
    assert_eq(rc2, 1)
    assert_true(out2.contains("\"accepted\":false"))
    assert_true(out2.contains("\"awarded_level\":\"L0\""))
    assert_true(out2.contains(spec.2))
    assert_true(out2.contains("Q12-04[unrecognized-log-record]"))
  }

  cli_test_rm_rec(root)
}
