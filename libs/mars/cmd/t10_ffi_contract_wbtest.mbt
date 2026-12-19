///|
/// T10 End-to-End Native CLI Test Suite (`Q12-01`, `Q12-02`, `Q12-03`).
/// Exercises real on-disk `libs/crypto_jasmin/ffi_contracts.json`, real MoonBit
/// FFI declaration scanning, real decoded `silverfire-evidence/2` EasyCrypt
/// discharge receipts, same-tree OID & clean-tree enforcement, x86-64
/// `jasminc 2026.09.1` binary sha256 pin checks, and all 5 Q12-03 contract
/// mismatch negative controls via `exec_mars_inproc`.

///|
test "T10 CLI (Q12-01): inspect-ffi-manifest and check-ffi-contracts validate real libs/crypto_jasmin/ffi_contracts.json and MoonBit extern bindings" {
  let manifest_path = "../crypto_jasmin/ffi_contracts.json"
  // W2-05: Static manifest inspection is separated into inspect-ffi-manifest (never claims discharge!)
  let (rc_m, out_m) = exec_mars_inproc([
    "mars1", "inspect-ffi-manifest", "--manifest", manifest_path, "--repo-root",
    "../..", "--format", "json",
  ])
  if rc_m != 0 {
    fail("inspect-ffi-manifest failed on real crypto_jasmin manifest: " + out_m)
  }
  assert_true(out_m.contains("\"mode\":\"manifest-inspection\""))
  assert_true(out_m.contains("\"ok\":true"))
  assert_true(out_m.contains("\"verdict\":\"passed\""))
  assert_true(out_m.contains("\"boundary_count\":10"))
  assert_true(out_m.contains("\"artifacts_checked\":10"))
  assert_true(out_m.contains("\"discharged\":false"))
  assert_true(out_m.contains("\"evidence_level\":\"L0\""))

  // W2-05 Negative control: check-ffi-contracts with ZERO declarations / ZERO bindings MUST FAIL!
  let (rc_zero, out_zero) = exec_mars_inproc([
    "mars1", "check-ffi-contracts", "--manifest", manifest_path, "--format", "json",
  ])
  assert_true(rc_zero != 0)
  assert_true(out_zero.contains("\"ok\":false"))
  assert_true(out_zero.contains("\"verdict\":\"failed\""))
  assert_true(out_zero.contains("\"decl_count\":0"))

  // Verify every declared jasmin_source in crypto_jasmin/ffi_contracts.json really exports its symbol
  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ => fail("cannot read real crypto_jasmin/ffi_contracts.json")
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) => fail("manifest decode failed: " + e)
  }
  assert_eq(manifest.boundaries.length(), 10)
  for b in manifest.boundaries {
    let rel_from_mars = "../../" + b.jasmin_source
    let jsrc = @fs.read_file_to_string(rel_from_mars) catch {
      _ => fail("missing real Jasmin source " + rel_from_mars)
    }
    assert_true(jsrc.contains("export fn " + b.symbol_name + "("))
  }

  let tmp = match host_mkdtemp("mars-t10-q12-01-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }

  // Positive control (Q12-01, W2-05): MoonBit extern declarations carrying named foreign contracts + exact ABI/layout/return -> PASS
  let good_mbt = tmp + "/good_jasmin_ffi.mbt"
  @fs.write_string_to_file(
    good_mbt,
    "///|\n/// @foreign-contract fc.sfj_k1_fp_mul\n#borrow(rp, ap, bp)\nextern \"c\" fn ffi_sfj_k1_fp_mul(\n  rp : FixedArray[UInt64],\n  ap : FixedArray[UInt64],\n  bp : FixedArray[UInt64],\n) -> Unit = \"sfj_k1_fp_mul\"\n\n///|\n/// @foreign-contract fc.sfj_p256_verify_x86\nextern \"C\" fn ffi_sfj_p256_verify_ecdsa(\n  inp : Bytes,\n  g_pub_table : Bytes,\n) -> UInt64 = \"sfj_p256_verify_x86\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write good_mbt failed")
    }
  }
  let (rc_good, out_good) = exec_mars_inproc([
    "mars1",
    "check-ffi-contracts",
    "--manifest",
    manifest_path,
    "--source",
    good_mbt,
    "--repo-root",
    "../..",
    "--format",
    "json",
  ])
  if rc_good != 0 {
    host_rm_rf(tmp)
    fail("expected check-ffi-contracts positive control to pass: " + out_good)
  }
  assert_true(out_good.contains("\"ok\":true"))
  assert_true(out_good.contains("\"bound_count\":2"))
  assert_true(out_good.contains("\"rejected_count\":0"))

  // Negative control (Q12-01): MoonBit extern declaration WITHOUT named foreign contract -> REJECTED
  let bad_mbt = tmp + "/missing_contract_ffi.mbt"
  @fs.write_string_to_file(
    bad_mbt,
    "///|\nextern \"c\" fn ffi_sfj_k1_fp_mul(\n  rp : FixedArray[UInt64],\n  ap : FixedArray[UInt64],\n  bp : FixedArray[UInt64],\n) -> Unit = \"sfj_k1_fp_mul\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_mbt failed")
    }
  }
  let (rc_bad, out_bad) = exec_mars_inproc([
    "mars1",
    "check-ffi-contracts",
    "--manifest",
    manifest_path,
    "--source",
    bad_mbt,
    "--format",
    "json",
  ])
  assert_true(rc_bad != 0)
  assert_true(out_bad.contains("\"ok\":false"))
  assert_true(out_bad.contains("\"verdict\":\"failed\""))
  assert_true(out_bad.contains("\"rejected_count\":1"))
  assert_true(out_bad.contains("missing a named foreign contract"))

  host_rm_rf(tmp)
}

///|
test "T10 CLI (Q12-02 & Q12-03): discharge-foreign-contract verifies same-tree EasyCrypt receipt and rejects stale/dirty/non-EasyCrypt/5-field mismatches" {
  let manifest_path = "../crypto_jasmin/ffi_contracts.json"
  let lock_path = "../../toolchain.lock"
  let tc_digest = match t08_compute_toolchain_digest(lock_path) {
    Ok(d) => d
    Err(e) => fail("cannot compute ToolchainDigest: " + e)
  }
  let tree_oid = match rm_resolve_git_tree_oid("../..") {
    Ok(t) => t
    Err(e) => fail("cannot resolve git tree OID: " + e)
  }
  let other_tree = "ffffffffffffffffffffffffffffffffffffffff"
  let pinned_jasminc_2026_09_1_sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ => fail("cannot read crypto_jasmin/ffi_contracts.json")
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) => fail("manifest decode failed: " + e)
  }
  let boundary = match manifest.find_contract("fc.sfj_k1_fp_mul") {
    Some(b) => b
    None => fail("fc.sfj_k1_fp_mul missing from manifest")
  }

  let tmp = match host_mkdtemp("mars-t10-q12-02-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }

  // Linked MoonBit extern declaration matching fc.sfj_k1_fp_mul and real secp256k1_fp.jazz
  let linked_mbt = tmp + "/linked_k1_fp_mul.mbt"
  @fs.write_string_to_file(
    linked_mbt,
    "///|\n/// @foreign-contract fc.sfj_k1_fp_mul\n#borrow(rp, ap, bp)\nextern \"c\" fn ffi_sfj_k1_fp_mul(\n  rp : FixedArray[UInt64],\n  ap : FixedArray[UInt64],\n  bp : FixedArray[UInt64],\n) -> Unit = \"sfj_k1_fp_mul\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write linked_mbt failed")
    }
  }
  let mutated_mbt = tmp + "/mutated_k1_fp_mul.mbt"
  @fs.write_string_to_file(
    mutated_mbt,
    "///|\n/// @foreign-contract fc.sfj_k1_fp_mul\n#borrow(rp, ap, bp)\nextern \"c\" fn ffi_sfj_k1_fp_mul(\n  rp : Bytes,\n  ap : FixedArray[UInt64],\n  bp : FixedArray[UInt64],\n) -> Unit = \"sfj_k1_fp_mul\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write mutated_mbt failed")
    }
  }

  // Write fixture EasyCrypt proof file (clearly separate from real production repo where .ec is untracked / NEEDS-RUN!)
  let fixture_proof_ec = tmp + "/fixture_secp256k1_fp_mul.ec"
  @fs.write_string_to_file(
    fixture_proof_ec,
    "(* fixture EasyCrypt proof for W2-05/W2-14 test only *)\nlemma sfj_k1_fp_mul_spec_eq : true. by trivial. qed.\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write fixture_proof_ec failed")
    }
  }
  let decl_sha = match sha256_file_hex(linked_mbt) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash linked_mbt failed: " + e)
    }
  }
  let real_jazz_path = "../../" + boundary.jasmin_source
  let art_sha = match sha256_file_hex(real_jazz_path) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash real jazz artifact failed: " + e)
    }
  }
  let proof_sha = match sha256_file_hex(fixture_proof_ec) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash fixture_proof_ec failed: " + e)
    }
  }

  // Helper to write a receipt JSON and invoke `mars1 discharge-foreign-contract`
  fn run_discharge(
    file_name : String,
    rec : @checker.EasyCryptDischargeReceipt,
    extra_dirty : Int,
  ) -> (Int32, String) {
    let p = tmp + "/" + file_name
    @fs.write_string_to_file(
      p,
      @checker.encode_easycrypt_discharge_receipt_json(rec),
    ) catch {
      _ => return (99, "write failed")
    }
    exec_mars_inproc([
      "mars1",
      "discharge-foreign-contract",
      "--manifest",
      manifest_path,
      "--contract",
      "fc.sfj_k1_fp_mul",
      "--source",
      linked_mbt,
      "--repo-root",
      "../..",
      "--proof-file",
      fixture_proof_ec,
      "--receipt",
      p,
      "--expected-theorem",
      "sfj_k1_fp_mul_spec_eq",
      "--toolchain-lock",
      lock_path,
      "--tree",
      tree_oid,
      "--jasminc-sha256",
      pinned_jasminc_2026_09_1_sha,
      "--dirty-count",
      extra_dirty.to_string(),
      "--format",
      "json",
    ])
  }

  // 1. Q12-02 Acceptance + Q12-03 Negative control: exact same-tree clean EasyCrypt proved receipt -> L2! (fixture evidence)
  let valid_rec = @checker.make_easycrypt_discharge_receipt(
    @checker.EasyCrypt,
    @checker.Proved,
    @checker.L2,
    tree_oid,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_2026_09_1_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let (rc_ok, out_ok) = run_discharge("valid.json", valid_rec, 0)
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("valid same-tree EasyCrypt discharge failed unexpectedly: " + out_ok)
  }
  assert_true(out_ok.contains("\"ok\":true"))
  assert_true(out_ok.contains("\"verdict\":\"proved\""))
  assert_true(out_ok.contains("\"status\":\"discharged-l2\""))
  assert_true(out_ok.contains("\"evidence_level\":\"L2\""))
  assert_true(out_ok.contains("\"is_release_obligation\":true"))
  assert_true(out_ok.contains("\"discharged\":true"))

  // 1a. W2-05 Negative control (production separation): WITHOUT --proof-file on real repo where .ec is untracked -> MUST REJECT (missing-proof-input)!
  let valid_p = tmp + "/valid.json"
  let (rc_untracked_ec, out_untracked_ec) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--receipt",
    valid_p, "--expected-theorem", "sfj_k1_fp_mul_spec_eq", "--toolchain-lock",
    lock_path, "--tree", tree_oid, "--jasminc-sha256", pinned_jasminc_2026_09_1_sha,
    "--format", "json",
  ])
  assert_true(rc_untracked_ec != 0)
  assert_true(out_untracked_ec.contains("\"discharged\":false"))
  assert_true(out_untracked_ec.contains("\"evidence_level\":\"L0\""))
  assert_true(out_untracked_ec.contains("missing-proof-input"))

  // 1a2. W2-05 Negative control: SAME-SIGNATURE 1-byte implementation body change in .jazz -> MUST REJECT fail-closed!
  let real_jazz_txt = @fs.read_file_to_string(real_jazz_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read real jazz source")
    }
  }
  let same_sig_mutated_jazz_p = tmp + "/same_sig_mutated_secp256k1_fp.jazz"
  @fs.write_string_to_file(
    same_sig_mutated_jazz_p,
    real_jazz_txt + "\n// 1-byte body/artifact change with identical export signature\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write same_sig_mutated_jazz_p failed")
    }
  }
  let (rc_same_sig, out_same_sig) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--artifact",
    same_sig_mutated_jazz_p, "--proof-file", fixture_proof_ec, "--receipt", valid_p,
    "--expected-theorem", "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path,
    "--tree", tree_oid, "--jasminc-sha256", pinned_jasminc_2026_09_1_sha, "--format",
    "json",
  ])
  assert_true(rc_same_sig != 0)
  assert_true(out_same_sig.contains("\"discharged\":false"))
  assert_true(out_same_sig.contains("\"evidence_level\":\"L0\""))
  assert_true(out_same_sig.contains("foreign-artifact-digest-mismatch"))
  assert_true(out_same_sig.contains("proof-reads-digest-mismatch"))

  // 1b. W2-05 Negative control: manifest + valid receipt WITHOUT linked --source/--artifact -> MUST REJECT!
  let (rc_nolink, out_nolink) = exec_mars_inproc([
    "mars1", "discharge-ffi", "--manifest", manifest_path, "--contract", "fc.sfj_k1_fp_mul",
    "--receipt", valid_p, "--expected-theorem", "sfj_k1_fp_mul_spec_eq", "--toolchain-lock",
    lock_path, "--tree", tree_oid, "--jasminc-sha256", pinned_jasminc_2026_09_1_sha,
    "--format", "json",
  ])
  assert_true(rc_nolink != 0)
  assert_true(out_nolink.contains("\"ok\":false"))
  assert_true(out_nolink.contains("\"discharged\":false"))
  assert_true(out_nolink.contains("\"evidence_level\":\"L0\""))
  assert_true(out_nolink.contains("missing-linked-declaration"))

  // 1c. W2-05 Negative control: SAME manifest + SAME valid receipt, mutated linked MoonBit memory contract -> MUST REJECT!
  let (rc_mut, out_mut) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", mutated_mbt, "--repo-root", "../..", "--receipt",
    valid_p, "--expected-theorem", "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path,
    "--tree", tree_oid, "--jasminc-sha256", pinned_jasminc_2026_09_1_sha, "--format",
    "json",
  ])
  assert_true(rc_mut != 0)
  assert_true(out_mut.contains("\"ok\":false"))
  assert_true(out_mut.contains("\"discharged\":false"))
  assert_true(out_mut.contains("\"evidence_level\":\"L0\""))
  assert_true(out_mut.contains("memory-mismatch"))

  // 2. Q12-02 Negative control: stale/other-tree receipt -> REJECTED, stays provisional-given
  let stale_rec = @checker.make_easycrypt_discharge_receipt(
    @checker.EasyCrypt,
    @checker.Proved,
    @checker.L2,
    other_tree,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_2026_09_1_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let (rc_stale, out_stale) = run_discharge("stale.json", stale_rec, 0)
  assert_true(rc_stale != 0)
  assert_true(out_stale.contains("\"ok\":false"))
  assert_true(out_stale.contains("\"status\":\"provisional-given\""))
  assert_true(out_stale.contains("\"evidence_level\":\"L0\""))
  assert_true(out_stale.contains("tree-oid-mismatch"))

  // 3. Q12-02 Negative control: dirty working tree -> REJECTED
  let (rc_dirty, out_dirty) = run_discharge("dirty_gate.json", valid_rec, 1)
  assert_true(rc_dirty != 0)
  assert_true(out_dirty.contains("dirty-working-tree"))
  assert_true(out_dirty.contains("\"status\":\"provisional-given\""))

  // 4. Q12-02 Negative control: non-EasyCrypt backend & non-proved verdict -> REJECTED
  let non_ec = @checker.make_easycrypt_discharge_receipt(
    @checker.Cbmc,
    @checker.Proved,
    @checker.L2,
    tree_oid,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_2026_09_1_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let (rc_be, out_be) = run_discharge("wrong_backend.json", non_ec, 0)
  assert_true(rc_be != 0)
  assert_true(out_be.contains("invalid-backend"))

  let passed_not_proved = @checker.make_easycrypt_discharge_receipt(
    @checker.EasyCrypt,
    @checker.Passed,
    @checker.L2,
    tree_oid,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_2026_09_1_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let (rc_v, out_v) = run_discharge("passed_not_proved.json", passed_not_proved, 0)
  assert_true(rc_v != 0)
  assert_true(out_v.contains("non-proved-verdict"))

  // 5. Q12-03 Acceptance: reject EVERY single mismatch in ABI, representation, alias, memory, result
  let base_c = boundary.contract
  let mismatches : Array[(String, @checker.ForeignContractSpec, String)] = [
    (
      "abi_mismatch.json",
      { ..base_c, abi_calling_convention: "aapcs64" },
      "abi-mismatch",
    ),
    (
      "rep_mismatch.json",
      { ..base_c, representation_layout: "rp:ptr(u64[4]_be)" },
      "representation-mismatch",
    ),
    (
      "alias_mismatch.json",
      { ..base_c, alias_discipline: "strict_noalias" },
      "alias-mismatch",
    ),
    (
      "mem_mismatch.json",
      { ..base_c, memory_footprint: "read:ap[0..32];write:rp[0..64];stack_zero:none" },
      "memory-mismatch",
    ),
    (
      "res_mismatch.json",
      { ..base_c, result_contract: "return:i32" },
      "result-mismatch",
    ),
  ]
  for pair in mismatches {
    let (fname, bad_spec, expected_code) = pair
    let bad_rec = @checker.make_easycrypt_discharge_receipt(
      @checker.EasyCrypt,
      @checker.Proved,
      @checker.L2,
      tree_oid,
      0,
      [],
      tc_digest,
      @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
      @checker.JASMIN_LANE_PINNED_VERSION,
      pinned_jasminc_2026_09_1_sha,
      "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
      "sfj_k1_fp_mul_spec_eq",
      boundary.contract_name,
      boundary.symbol_name,
      bad_spec,
      source_digest=decl_sha,
      artifact_path=boundary.jasmin_source,
      artifact_digest=art_sha,
      declaration_path=linked_mbt,
      declaration_digest=decl_sha,
      proof_digest=proof_sha,
    )
    let (rc_m, out_m) = run_discharge(fname, bad_rec, 0)
    assert_true(rc_m != 0)
    assert_true(out_m.contains("\"ok\":false"))
    assert_true(out_m.contains("\"status\":\"provisional-given\""))
    assert_true(out_m.contains("\"evidence_level\":\"L0\""))
    assert_true(out_m.contains(expected_code))
  }

  host_rm_rf(tmp)
}

///|
test "W2-14: Canonical sealed ReceiptV2 envelope discharges at L2, stale re-sealed tree fails specifically with tree-oid-mismatch, malformed/broken seal fails at envelope/seal" {
  let manifest_path = "../crypto_jasmin/ffi_contracts.json"
  let lock_path = "../../toolchain.lock"
  let tc_digest = match t08_compute_toolchain_digest(lock_path) {
    Ok(d) => d
    Err(e) => fail("cannot compute ToolchainDigest: " + e)
  }
  let tree_oid = match rm_resolve_git_tree_oid("../..") {
    Ok(t) => t
    Err(e) => fail("cannot resolve git tree OID: " + e)
  }
  let other_tree = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  let pinned_jasminc_sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ => fail("cannot read manifest")
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) => fail("manifest decode failed: " + e)
  }
  let boundary = match manifest.find_contract("fc.sfj_k1_fp_mul") {
    Some(b) => b
    None => fail("fc.sfj_k1_fp_mul missing")
  }

  let tmp = match host_mkdtemp("mars-t10-w2-14-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let linked_mbt = tmp + "/linked.mbt"
  @fs.write_string_to_file(
    linked_mbt,
    "///|\n/// @foreign-contract fc.sfj_k1_fp_mul\n#borrow(rp, ap, bp)\nextern \"c\" fn ffi_sfj_k1_fp_mul(\n  rp : FixedArray[UInt64],\n  ap : FixedArray[UInt64],\n  bp : FixedArray[UInt64],\n) -> Unit = \"sfj_k1_fp_mul\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write linked.mbt failed")
    }
  }
  let fixture_proof_ec = tmp + "/fixture_secp256k1_fp_mul.ec"
  @fs.write_string_to_file(
    fixture_proof_ec,
    "(* fixture EasyCrypt proof for W2-14 test only *)\nlemma sfj_k1_fp_mul_spec_eq : true. by trivial. qed.\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write fixture_proof_ec failed")
    }
  }
  let decl_sha = match sha256_file_hex(linked_mbt) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash linked_mbt failed: " + e)
    }
  }
  let art_sha = match sha256_file_hex("../../" + boundary.jasmin_source) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash jazz artifact failed: " + e)
    }
  }
  let proof_sha = match sha256_file_hex(fixture_proof_ec) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("hash fixture_proof_ec failed: " + e)
    }
  }

  let valid_rec = @checker.make_easycrypt_discharge_receipt(
    @checker.EasyCrypt,
    @checker.Proved,
    @checker.L2,
    tree_oid,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let valid_json = @checker.encode_easycrypt_discharge_receipt_json(valid_rec)

  // Assert canonical ReceiptV2 envelope keys AND shared @ev.parse_receipt_v2_json acceptance (W2-14 r3!)
  assert_true(valid_json.contains("\"schema\":\"silverfire-evidence/2\""))
  match @ev.parse_receipt_v2_json(valid_json) {
    Ok(ev_rec) => assert_true(ev_rec.verify_self_digest() is Ok(_))
    Err(_) => fail("W2-14 r3 failure: shared @ev.parse_receipt_v2_json rejected valid_json")
  }
  assert_true(valid_json.contains("\"x-foreign-contract-id\":{\"type\":\"string\",\"value\":\"fc.sfj_k1_fp_mul\"}"))
  assert_false(valid_json.contains("foreign_contract."))
  assert_true(valid_json.contains("\"kind\":\"evidence\""))
  assert_true(valid_json.contains("\"result\":\"proved\""))
  assert_true(valid_json.contains("\"evidence_level\":\"L2\""))
  assert_true(valid_json.contains("\"tree\":\"" + tree_oid + "\""))
  assert_true(valid_json.contains("\"reads\":["))
  assert_true(valid_json.contains("\"extensions\":{"))
  assert_true(valid_json.contains("\"receipt_sha256\":"))
  assert_false(valid_json.contains("\"receipt_kind\""))
  assert_false(valid_json.contains("\"claimed_level\""))

  let valid_p = tmp + "/valid_v2.json"
  @fs.write_string_to_file(valid_p, valid_json) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write valid_v2.json failed")
    }
  }
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", valid_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "json",
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("canonical ReceiptV2 positive failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"discharged\":true"))
  assert_true(out_ok.contains("\"level\":\"L2\""))

  // Negative 1: take the EXACT valid sealed ReceiptV2 JSON, change ONLY tree, and re-seal cleanly ->
  // passes shared @ev.parse_receipt_v2_json decode/seal check AND fails specifically with tree-oid-mismatch!
  let resealed_stale_json = match
    @checker.reseal_receipt_v2_json(
      valid_json.replace(old=tree_oid, new=other_tree),
    ) {
    Ok(s) => s
    Err(e) => {
      host_rm_rf(tmp)
      fail("reseal_receipt_v2_json failed: " + e)
    }
  }
  match @ev.parse_receipt_v2_json(resealed_stale_json) {
    Ok(ev_stale) => assert_true(ev_stale.verify_self_digest() is Ok(_))
    Err(_) => {
      host_rm_rf(tmp)
      fail("expected re-sealed stale ReceiptV2 to pass shared @ev decode/seal check")
    }
  }
  let stale_p = tmp + "/stale_v2.json"
  @fs.write_string_to_file(stale_p, resealed_stale_json) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write stale_v2.json failed")
    }
  }
  let (rc_stale, out_stale) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", stale_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "json",
  ])
  assert_true(rc_stale != 0)
  assert_true(out_stale.contains("\"discharged\":false"))
  assert_true(out_stale.contains("\"level\":\"L0\""))
  assert_true(out_stale.contains("\"rejection_codes\":[\"tree-oid-mismatch\"]"))
  assert_false(out_stale.contains("malformed-receipt"))
  assert_false(out_stale.contains("invalid-seal"))

  // Also verify text format emits explicit discharged=false, level=L0, tree-oid-mismatch
  let (rc_stale_txt, out_stale_txt) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", stale_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "text",
  ])
  assert_true(rc_stale_txt != 0)
  assert_true(out_stale_txt.contains("discharged: false"))
  assert_true(out_stale_txt.contains("level: L0"))
  assert_true(out_stale_txt.contains("tree-oid-mismatch"))

  // Negative 2a: broken seal (mutate tree WITHOUT re-sealing) -> invalid-seal (distinct from tree-oid-mismatch!)
  let broken_seal_p = tmp + "/broken_seal_v2.json"
  @fs.write_string_to_file(
    broken_seal_p,
    valid_json.replace(old=tree_oid, new=other_tree),
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write broken_seal_v2.json failed")
    }
  }
  let (rc_seal, out_seal) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", broken_seal_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "json",
  ])
  assert_true(rc_seal != 0)
  assert_true(out_seal.contains("\"discharged\":false"))
  assert_true(out_seal.contains("\"level\":\"L0\""))
  assert_true(out_seal.contains("invalid-seal"))

  // Negative 2b: malformed unsealed envelope -> malformed-receipt
  let malformed_p = tmp + "/malformed_v2.json"
  @fs.write_string_to_file(
    malformed_p,
    "{\"kind\":\"evidence\",\"result\":\"proved\",\"evidence_level\":\"L2\",\"tree\":\"" +
    other_tree +
    "\"}",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write malformed_v2.json failed")
    }
  }
  let (rc_mal, out_mal) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", malformed_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "json",
  ])
  assert_true(rc_mal != 0)
  assert_true(out_mal.contains("\"discharged\":false"))
  assert_true(out_mal.contains("\"level\":\"L0\""))
  assert_true(out_mal.contains("malformed-receipt"))

  // Negative 3: result="passed" instead of "proved" -> rejected with non-proved-verdict
  let passed_rec = @checker.make_easycrypt_discharge_receipt(
    @checker.EasyCrypt,
    @checker.Passed,
    @checker.L2,
    tree_oid,
    0,
    [],
    tc_digest,
    @checker.JASMIN_LANE_TARGET_ARCH_X86_64,
    @checker.JASMIN_LANE_PINNED_VERSION,
    pinned_jasminc_sha,
    "libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_spec_eq",
    boundary.contract_name,
    boundary.symbol_name,
    boundary.contract,
    source_digest=decl_sha,
    artifact_path=boundary.jasmin_source,
    artifact_digest=art_sha,
    declaration_path=linked_mbt,
    declaration_digest=decl_sha,
    proof_digest=proof_sha,
  )
  let passed_p = tmp + "/passed_v2.json"
  @fs.write_string_to_file(
    passed_p,
    @checker.encode_easycrypt_discharge_receipt_json(passed_rec),
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write passed_v2.json failed")
    }
  }
  let (rc_pass, out_pass) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--proof-file",
    fixture_proof_ec, "--receipt", passed_p, "--expected-theorem",
    "sfj_k1_fp_mul_spec_eq", "--toolchain-lock", lock_path, "--tree", tree_oid,
    "--jasminc-sha256", pinned_jasminc_sha, "--format", "json",
  ])
  assert_true(rc_pass != 0)
  assert_true(out_pass.contains("\"discharged\":false"))
  assert_true(out_pass.contains("\"level\":\"L0\""))
  assert_true(out_pass.contains("non-proved-verdict"))

  // Negative 4 (W2-14 r3): legacy untyped foreign_contract.* key receipt MUST be rejected by BOTH @ev AND discharge-foreign-contract!
  let legacy_body = "{\"attachments\":[],\"backend\":\"easycrypt\",\"checker_digest\":\"" +
    @ev.sha256_utf8_hex("silverfire-mars-q12-foreign-discharge-v2") +
    "\",\"dirty_count\":0,\"evidence_level\":\"L2\",\"extensions\":{\"foreign_contract.contract_name\":\"fc.sfj_k1_fp_mul\",\"foreign_contract.easycrypt_theorem\":\"sfj_k1_fp_mul_spec_eq\"},\"issuer\":{\"id\":\"backend-lane:easycrypt\",\"role\":\"backend-lane\"},\"kind\":\"evidence\",\"limits\":{\"timeout_s\":300},\"method\":\"easycrypt-foreign-discharge\",\"named_assumptions\":[],\"parent_digests\":[],\"per_goal_axioms\":[],\"provenance\":{\"command\":[\"easycrypt\"],\"exit_code\":0,\"finished_at\":\"1970-01-01T00:00:00Z\",\"host\":\"silverfire-lane\",\"started_at\":\"1970-01-01T00:00:00Z\",\"tool\":\"easycrypt\"},\"reads\":[{\"path\":\"libs/crypto_jasmin/proofs/ec/secp256k1_fp_mul.ec\",\"sha256\":\"" +
    boundary.contract_digest +
    "\"}],\"result\":\"proved\",\"row\":\"fc.sfj_k1_fp_mul\",\"schema\":\"silverfire-evidence/2\",\"toolchain_digest\":\"" +
    tc_digest +
    "\",\"tree\":\"" +
    tree_oid +
    "\"}"
  let legacy_sha = @ev.sha256_utf8_hex(legacy_body)
  let legacy_json = legacy_body.replace(
    old="\"result\":\"proved\"",
    new="\"receipt_sha256\":\"" + legacy_sha + "\",\"result\":\"proved\"",
  )
  assert_true(
    @ev.parse_receipt_v2_json(legacy_json)
      is Err(@ev.UntypedExtensionSlot(..)),
  )
  let legacy_p = tmp + "/legacy_untyped_v2.json"
  @fs.write_string_to_file(legacy_p, legacy_json) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write legacy_untyped_v2.json failed")
    }
  }
  let (rc_leg, out_leg) = exec_mars_inproc([
    "mars1", "discharge-foreign-contract", "--manifest", manifest_path, "--contract",
    "fc.sfj_k1_fp_mul", "--source", linked_mbt, "--repo-root", "../..", "--receipt",
    legacy_p, "--expected-theorem", "sfj_k1_fp_mul_spec_eq", "--toolchain-lock",
    lock_path, "--tree", tree_oid, "--jasminc-sha256", pinned_jasminc_sha,
    "--format", "json",
  ])
  assert_true(rc_leg != 0)
  assert_true(out_leg.contains("\"discharged\":false"))
  assert_true(out_leg.contains("\"level\":\"L0\""))
  assert_true(out_leg.contains("malformed-receipt"))

  host_rm_rf(tmp)
}
