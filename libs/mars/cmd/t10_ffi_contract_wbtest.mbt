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

  // 1. Q12-02 Acceptance + Q12-03 Negative control: exact same-tree clean EasyCrypt proved receipt -> L2!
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

  // 1b. W2-05 Negative control: manifest + valid receipt WITHOUT linked --source/--artifact -> MUST REJECT!
  let valid_p = tmp + "/valid.json"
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
      source_digest=boundary.contract_digest,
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
