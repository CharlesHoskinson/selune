///|
/// Comprehensive positive and negative unit tests for Silverfire T10
/// FFI Foreign Contracts and Same-Tree EasyCrypt Discharge (`Q12-01`..`Q12-03`).

///|
fn q12_test_spec() -> ForeignContractSpec {
  {
    abi_calling_convention: "sysv-amd64",
    representation_layout: "rp:u64[4]_le_canonical;ap:u64[4]_le_canonical;bp:u64[4]_le_canonical",
    alias_discipline: "out_may_alias_inputs",
    memory_footprint: "read:ap[0..32],bp[0..32];write:rp[0..32];stack_zero:loopSCT",
    result_contract: "rp == (ap * bp) mod p_secp256k1 && 0 <= rp < p_secp256k1; return:void",
  }
}

///|
fn q12_test_boundary() -> FFIBoundary {
  make_ffi_boundary(
    "fc.sfj_k1_fp_mul",
    "hoskinson/crypto_jasmin",
    "ffi_sfj_k1_fp_mul",
    "sfj_k1_fp_mul",
    "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
    JASMIN_LANE_TARGET_ARCH_X86_64,
    q12_test_spec(),
  )
}

///|
fn q12_test_tree() -> String {
  "0123456789abcdef0123456789abcdef01234567"
}

///|
fn q12_test_other_tree() -> String {
  "fedcba9876543210fedcba9876543210fedcba98"
}

///|
fn q12_test_tc_digest() -> String {
  "tc:sha256:1111111111111111111111111111111111111111111111111111111111111111"
}

///|
fn q12_test_jasminc_sha() -> String {
  "2222222222222222222222222222222222222222222222222222222222222222"
}

///|
fn q12_test_expected_theorem() -> String {
  "sfj_k1_fp_mul_correct"
}

///|
fn q12_test_proof_digest() -> String {
  t08_sha256_utf8_hex("(* fixture easycrypt proof secp256k1_fp_mul *)")
}

///|
fn q12_test_source_digest() -> String {
  q12_test_linked_symbol().moonbit_decl.source_sha256
}

///|
fn q12_test_artifact_digest() -> String {
  q12_test_linked_symbol().artifact.artifact_sha256
}

///|
fn q12_test_linked_symbol() -> LinkedSymbolEvidence {
  let mbt_src =
    #|///|
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let decls = parse_moonbit_ffi_declarations("test_ffi.mbt", mbt_src)
  let jazz_src =
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) {
    #|  reg u64 t;
    #|  t = [ap + 0];
    #|  [rp + 0] = t;
    #|}
  let art = match
    parse_linked_artifact_symbol(
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      jazz_src,
      "sfj_k1_fp_mul",
    ) {
    Ok(a) => a
    Err(_) => abort("test jazz fixture must parse")
  }
  { moonbit_decl: decls[0], artifact: art }
}

///|
fn q12_test_gate_ctx() -> ForeignDischargeGateContext {
  ForeignDischargeGateContext::x86_64_clean(
    q12_test_tree(),
    q12_test_tc_digest(),
    q12_test_jasminc_sha(),
    expected_easycrypt_theorem=q12_test_expected_theorem(),
    expected_source_digest=q12_test_source_digest(),
    expected_proof_digest=q12_test_proof_digest(),
    linked_symbol=Some(q12_test_linked_symbol()),
  )
}

///|
fn q12_test_valid_receipt(b : FFIBoundary) -> EasyCryptDischargeReceipt {
  make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    q12_test_expected_theorem(),
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
    artifact_path=b.jasmin_source,
    artifact_digest=q12_test_artifact_digest(),
    declaration_path="test_ffi.mbt",
    declaration_digest=q12_test_source_digest(),
    proof_digest=q12_test_proof_digest(),
  )
}

///|
test "Q12-01: FFIBoundary manifest codec, MoonBit extern binding, and negative controls" {
  let b = q12_test_boundary()
  assert_eq(b.status, ProvisionalGiven)
  assert_false(b.is_release_obligation)
  assert_eq(b.contract_digest.length(), 64)

  let manifest : FFIBoundaryManifest = {
    schema: FFI_CONTRACTS_MANIFEST_SCHEMA_V1,
    manifest_name: "test-jasmin-ffi",
    target_arch: JASMIN_LANE_TARGET_ARCH_X86_64,
    required_jasminc_version: JASMIN_LANE_PINNED_VERSION,
    boundaries: [b],
  }
  let encoded = encode_ffi_boundary_manifest_json(manifest)
  let decoded = match decode_ffi_boundary_manifest_json(encoded) {
    Ok(m) => m
    Err(e) => fail("expected valid FFIBoundaryManifest decode, got: " + e)
  }
  assert_eq(decoded, manifest)

  // Positive control: MoonBit extern declaration carrying @foreign-contract binds cleanly
  let good_mbt =
    #|///|
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let good_rep = check_moonbit_ffi_source("good_ffi.mbt", good_mbt, decoded)
  assert_true(good_rep.ok)
  assert_eq(good_rep.verdict, Passed)
  assert_eq(good_rep.decl_count, 1)
  assert_eq(good_rep.bound_count, 1)
  assert_eq(good_rep.rejected_count, 0)
  assert_true(good_rep.results[0].bound_boundary == Some(b))

  // Negative control 1 (Q12-01): MoonBit extern declaration WITHOUT named foreign contract -> REJECTED
  let missing_fc_mbt =
    #|///|
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let miss_rep = check_moonbit_ffi_source(
    "missing_fc.mbt", missing_fc_mbt, decoded,
  )
  assert_false(miss_rep.ok)
  assert_eq(miss_rep.verdict, Failed)
  assert_eq(miss_rep.rejected_count, 1)
  assert_true(miss_rep.results[0].bound_boundary is None)
  assert_true(miss_rep.reasons[0].contains("missing a named foreign contract"))

  // Negative control 2: Unknown foreign contract reference -> REJECTED
  let unknown_fc_mbt =
    #|/// @foreign-contract fc.nonexistent
    #|extern "C" fn ffi_other() -> Unit = "sfj_k1_fp_mul"
  let unk_rep = check_moonbit_ffi_source("unk.mbt", unknown_fc_mbt, decoded)
  assert_false(unk_rep.ok)
  assert_true(unk_rep.reasons[0].contains("not found"))

  // Negative control 3: Symbol mismatch between extern and contract -> REJECTED
  let sym_mis_mbt =
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|extern "c" fn ffi_wrong_sym() -> Unit = "sfj_k1_fp_sqr"
  let sym_rep = check_moonbit_ffi_source("sym.mbt", sym_mis_mbt, decoded)
  assert_false(sym_rep.ok)
  assert_true(sym_rep.reasons[0].contains("links symbol"))

  // Negative control 4: Static manifest claiming pre-discharged status -> REJECTED
  let forged_manifest = encoded.replace(
    old="\"status\":\"provisional-given\"",
    new="\"status\":\"discharged-l2\"",
  )
  match decode_ffi_boundary_manifest_json(forged_manifest) {
    Ok(_) => fail("forged discharged-l2 static manifest must fail closed")
    Err(e) => assert_true(e.contains("provisional-given"))
  }

  // Negative control 5: Tampered contract_digest in static manifest -> REJECTED
  let tampered_manifest = encoded.replace(
    old="\"abi_calling_convention\":\"sysv-amd64\"",
    new="\"abi_calling_convention\":\"win64\"",
  )
  match decode_ffi_boundary_manifest_json(tampered_manifest) {
    Ok(_) => fail("tampered contract_digest in manifest must fail closed")
    Err(e) => assert_true(e.contains("contract_digest mismatch"))
  }

  // MARS row binding via core x-ffi.contract & x-ffi.symbol
  let mars_src =
    #|mars 1.0
    #|module FfiRowTest version 1.0.0
    #|requirement FfiMulRow:
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  x-ffi.contract "fc.sfj_k1_fp_mul"
    #|  x-ffi.symbol "sfj_k1_fp_mul"
    #|  THE `k1FpMul` SHALL PROVE "Bind secp256k1 Fp mul foreign contract."
    #|end
  let doc = @syntax.parse_mars("ffi_row.mars", mars_src)
  assert_true(doc.diagnostics.is_empty())
  let cres = check_document(doc, CheckContext::empty())
  assert_true(cres.ok)
  let mrep = check_mars_ffi_contract_rows(cres, decoded)
  assert_true(mrep.ok)
  assert_eq(mrep.bound_count, 1)
}

///|
test "Q12-02: Same-tree clean EasyCrypt proved Receipt discharges to L2; stale/dirty/wrong-backend/non-proved/wrong-pin rejected" {
  let b = q12_test_boundary()
  let ctx = q12_test_gate_ctx()
  let rec = q12_test_valid_receipt(b)
  let raw_json = encode_easycrypt_discharge_receipt_json(rec)

  // Acceptance (Q12-02): Exact same-tree clean EasyCrypt proved receipt -> DischargedL2 (L2)
  let res_ok = discharge_foreign_contract_from_json(b, raw_json, ctx)
  assert_true(res_ok.ok)
  assert_eq(res_ok.verdict, Proved)
  assert_eq(res_ok.status, DischargedL2)
  assert_eq(res_ok.evidence_level, L2)
  assert_eq(res_ok.target_level, L2)
  assert_true(res_ok.is_release_obligation)
  assert_eq(res_ok.boundary.status, DischargedL2)
  assert_true(res_ok.boundary.is_release_obligation)
  assert_true(res_ok.rejection_codes.is_empty())

  // Q02 graph bridge check: discharged foreign contract preserves verified identity and is L2 release obligation; L3 GIVEN caller stays L3
  assert_eq(res_ok.verified_tree_sha, q12_test_tree())
  assert_eq(res_ok.verified_source_digest, q12_test_source_digest())
  assert_eq(res_ok.verified_proof_declaration, q12_test_expected_theorem())
  assert_eq(res_ok.verified_proof_file, "proofs/ec/secp256k1_fp_mul.ec")
  assert_eq(res_ok.verified_evidence_level, L2)
  assert_eq(res_ok.verified_toolchain_digest, q12_test_tc_digest())
  let q02_fc = foreign_contract_to_q02_row(
    res_ok,
    q12_test_tree(),
    q12_test_source_digest(),
    q12_test_expected_theorem(),
  )
  assert_eq(q02_fc.declared_proof_target, q12_test_expected_theorem())
  match q02_fc.receipt {
    Some(qr) => {
      assert_eq(qr.tree_sha, q12_test_tree())
      assert_eq(qr.source_digest, q12_test_source_digest())
      assert_eq(qr.declaration_name, q12_test_expected_theorem())
      assert_true(qr.declaration_name != b.symbol_name)
      assert_eq(qr.claimed_level, Some(L2))
    }
    None => fail("expected preserved Q02EvidenceReceipt on matching identity")
  }
  let caller_l3 : Q02RowInput = {
    ..Q02RowInput::formal("R_CallerL3", ModelScope, Lean),
    written_status: "stubbed",
    has_any_binding: true,
    receipt: Some({
      ..Q02EvidenceReceipt::default(
        Lean,
        Proved,
        q12_test_tree(),
        q12_test_source_digest(),
      ),
      axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
    }),
    current_tree_sha: q12_test_tree(),
    current_source_digest: q12_test_source_digest(),
    given: [b.contract_name],
    target_level: L3,
  }
  let gres = evaluate_q02_graph([q02_fc, caller_l3], [b.contract_name, "R_CallerL3"])
  assert_true(gres.ok)
  assert_false(gres.release_blocked)
  assert_eq(gres.rows[0].closure, ImplementationProved)
  assert_eq(gres.rows[0].evidence_level, L2)
  assert_true(gres.rows[0].satisfied)
  assert_eq(gres.rows[1].evidence_level, L3)

  // Negative control 1 (Q12-02): Stale / other-tree receipt -> REJECTED, stays ProvisionalGiven (L0)
  let rec_stale = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_other_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let res_stale = discharge_foreign_contract(b, rec_stale, ctx)
  assert_false(res_stale.ok)
  assert_eq(res_stale.verdict, Failed)
  assert_eq(res_stale.status, ProvisionalGiven)
  assert_eq(res_stale.evidence_level, L0)
  assert_false(res_stale.is_release_obligation)
  assert_true(res_stale.rejection_codes.contains(TreeOidMismatch))

  // Negative control 2: Dirty tree receipt (dirty_count > 0) -> REJECTED
  let rec_dirty = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    1,
    ["libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz"],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let res_dirty = discharge_foreign_contract(b, rec_dirty, ctx)
  assert_false(res_dirty.ok)
  assert_eq(res_dirty.status, ProvisionalGiven)
  assert_true(res_dirty.rejection_codes.contains(DirtyWorkingTree))

  // Negative control 3: Gate reports dirty working tree even if receipt says 0 -> REJECTED
  let res_gate_dirty = discharge_foreign_contract(b, rec, {
    ..ctx,
    gate_dirty_count: 1,
  })
  assert_false(res_gate_dirty.ok)
  assert_true(res_gate_dirty.rejection_codes.contains(DirtyWorkingTree))

  // Negative control 4: Non-EasyCrypt backend (MoonProve / UnitTest) -> REJECTED
  let rec_wrong_be = make_easycrypt_discharge_receipt(
    MoonProve,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let res_wrong_be = discharge_foreign_contract(b, rec_wrong_be, ctx)
  assert_false(res_wrong_be.ok)
  assert_eq(res_wrong_be.status, ProvisionalGiven)
  assert_true(res_wrong_be.rejection_codes.contains(InvalidBackend))

  // Negative control 5: Non-proved verdicts (`passed`, `failed`, `unknown`, `tool-error`) -> REJECTED
  for bad_v in [Passed, Failed, Unknown, Timeout, ToolError, Disproved] {
    let rec_bad_v = make_easycrypt_discharge_receipt(
      EasyCrypt,
      bad_v,
      L2,
      q12_test_tree(),
      0,
      [],
      q12_test_tc_digest(),
      JASMIN_LANE_TARGET_ARCH_X86_64,
      JASMIN_LANE_PINNED_VERSION,
      q12_test_jasminc_sha(),
      "proofs/ec/secp256k1_fp_mul.ec",
      "sfj_k1_fp_mul_correct",
      b.contract_name,
      b.symbol_name,
      b.contract,
      source_digest=q12_test_source_digest(),
    )
    let r = discharge_foreign_contract(b, rec_bad_v, ctx)
    assert_false(r.ok)
    assert_eq(r.status, ProvisionalGiven)
    assert_true(r.rejection_codes.contains(NonProvedVerdict))
  }

  // Negative control 6: jasminc 2026.09.0 (non-2026.09.1) or binary sha256 mismatch or AArch64 -> REJECTED
  let rec_old_jasmin = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    "2026.09.0",
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let r_old_j = discharge_foreign_contract(b, rec_old_jasmin, ctx)
  assert_false(r_old_j.ok)
  assert_true(r_old_j.rejection_codes.contains(JasminPinMismatch))

  let rec_bad_sha = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    "3333333333333333333333333333333333333333333333333333333333333333",
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let r_bad_sha = discharge_foreign_contract(b, rec_bad_sha, ctx)
  assert_false(r_bad_sha.ok)
  assert_true(r_bad_sha.rejection_codes.contains(JasminPinMismatch))

  // NEEDS-RUN in gate jasminc pin or ToolchainDigest -> REJECTED fail-closed
  let r_needs_run_pin = discharge_foreign_contract(b, rec, {
    ..ctx,
    expected_jasminc_binary_sha256: "NEEDS-RUN",
  })
  assert_false(r_needs_run_pin.ok)
  assert_true(r_needs_run_pin.rejection_codes.contains(JasminPinMismatch))

  // Claiming L3 on EasyCrypt receipt -> REJECTED
  let rec_l3 = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L3,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let r_l3 = discharge_foreign_contract(b, rec_l3, ctx)
  assert_false(r_l3.ok)
  assert_true(r_l3.rejection_codes.contains(ClaimedLevelExceedsL2))

  // Tampered JSON bytes (fails canonical ReceiptV2 seal verification before discharge) -> REJECTED
  let tampered_json = raw_json.replace(
    old="\"x-foreign-contract-theorem\":{\"type\":\"string\",\"value\":\"sfj_k1_fp_mul_correct\"}",
    new="\"x-foreign-contract-theorem\":{\"type\":\"string\",\"value\":\"forged_thm\"}",
  )
  let r_tamp = discharge_foreign_contract_from_json(b, tampered_json, ctx)
  assert_false(r_tamp.ok)
  assert_eq(r_tamp.status, ProvisionalGiven)
  assert_true(r_tamp.rejection_codes.contains(InvalidSeal))
  assert_true(r_tamp.rejection_codes.contains(InvalidReceiptDigest))

  // W2-14: Verify identical bytes decode cleanly through shared @ev.parse_receipt_v2_json
  assert_true(@ev.parse_receipt_v2_json(raw_json) is Ok(_))
  assert_false(raw_json.contains("foreign_contract."))

  // W2-14: Mutate ONLY tree in the exact valid ReceiptV2 JSON and re-seal cleanly -> passes @ev decode/seal AND fails specifically with TreeOidMismatch!
  let resealed_stale_json = match
    reseal_receipt_v2_json(
      raw_json.replace(old=q12_test_tree(), new=q12_test_other_tree()),
    ) {
    Ok(s) => s
    Err(e) => fail("reseal_receipt_v2_json failed: " + e)
  }
  assert_true(@ev.parse_receipt_v2_json(resealed_stale_json) is Ok(_))
  let r_resealed_stale = discharge_foreign_contract_from_json(
    b, resealed_stale_json, ctx,
  )
  assert_false(r_resealed_stale.ok)
  assert_eq(r_resealed_stale.status, ProvisionalGiven)
  assert_eq(r_resealed_stale.evidence_level, L0)
  assert_eq(r_resealed_stale.rejection_codes, [TreeOidMismatch])

  // W2-14: Legacy untyped foreign_contract.* key receipt MUST be rejected by BOTH @ev AND discharge!
  let legacy_body = "{\"attachments\":[],\"backend\":\"easycrypt\",\"checker_digest\":\"" +
    t08_sha256_utf8_hex("silverfire-mars-q12-foreign-discharge-v2") +
    "\",\"dirty_count\":0,\"evidence_level\":\"L2\",\"extensions\":{\"foreign_contract.contract_name\":\"fc.sfj_k1_fp_mul\",\"foreign_contract.easycrypt_theorem\":\"sfj_k1_fp_mul_correct\"},\"issuer\":{\"id\":\"backend-lane:easycrypt\",\"role\":\"backend-lane\"},\"kind\":\"evidence\",\"limits\":{\"timeout_s\":300},\"method\":\"easycrypt-foreign-discharge\",\"named_assumptions\":[],\"parent_digests\":[],\"per_goal_axioms\":[],\"provenance\":{\"command\":[\"easycrypt\"],\"exit_code\":0,\"finished_at\":\"1970-01-01T00:00:00Z\",\"host\":\"silverfire-lane\",\"started_at\":\"1970-01-01T00:00:00Z\",\"tool\":\"easycrypt\"},\"reads\":[{\"path\":\"proofs/ec/secp256k1_fp_mul.ec\",\"sha256\":\"" +
    q12_test_source_digest() +
    "\"}],\"result\":\"proved\",\"row\":\"fc.sfj_k1_fp_mul\",\"schema\":\"silverfire-evidence/2\",\"toolchain_digest\":\"" +
    q12_test_tc_digest() +
    "\",\"tree\":\"" +
    q12_test_tree() +
    "\"}"
  let legacy_sha = t08_sha256_utf8_hex(legacy_body)
  let legacy_sealed = legacy_body.replace(
    old="\"result\":\"proved\"",
    new="\"receipt_sha256\":\"" + legacy_sha + "\",\"result\":\"proved\"",
  )
  assert_true(
    @ev.parse_receipt_v2_json(legacy_sealed)
      is Err(@ev.UntypedExtensionSlot(..)),
  )
  let r_legacy = discharge_foreign_contract_from_json(b, legacy_sealed, ctx)
  assert_false(r_legacy.ok)
  assert_eq(r_legacy.evidence_level, L0)
  assert_true(r_legacy.rejection_codes.contains(MalformedReceipt))
}

///|
test "Q12-03: Reject foreign discharge fail-closed on ANY single mismatch in ABI, representation, alias, memory, or result" {
  let b = q12_test_boundary()
  let ctx = q12_test_gate_ctx()
  let base_spec = b.contract

  // 1. ABI mismatch (all other 4 fields & tree/toolchain/EasyCrypt/proved match)
  let rec_abi = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    { ..base_spec, abi_calling_convention: "win64-ms-abi" },
    source_digest=q12_test_source_digest(),
  )
  let r_abi = discharge_foreign_contract(b, rec_abi, ctx)
  assert_false(r_abi.ok)
  assert_eq(r_abi.status, ProvisionalGiven)
  assert_eq(r_abi.evidence_level, L0)
  assert_true(r_abi.rejection_codes.contains(AbiMismatch))

  // 2. Representation layout mismatch
  let rec_rep = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    {
      ..base_spec,
      representation_layout: "rp:u64[4]_be_montgomery;ap:u64[4]_be_montgomery;bp:u64[4]_be_montgomery",
    },
    source_digest=q12_test_source_digest(),
  )
  let r_rep = discharge_foreign_contract(b, rec_rep, ctx)
  assert_false(r_rep.ok)
  assert_eq(r_rep.status, ProvisionalGiven)
  assert_true(r_rep.rejection_codes.contains(RepresentationMismatch))

  // 3. Pointer-alias discipline mismatch
  let rec_alias = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    { ..base_spec, alias_discipline: "strictly_disjoint_pointers_only" },
    source_digest=q12_test_source_digest(),
  )
  let r_alias = discharge_foreign_contract(b, rec_alias, ctx)
  assert_false(r_alias.ok)
  assert_eq(r_alias.status, ProvisionalGiven)
  assert_true(r_alias.rejection_codes.contains(AliasMismatch))

  // 4. Memory read/write footprint mismatch
  let rec_mem = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    {
      ..base_spec,
      memory_footprint: "read:ap[0..32],bp[0..32];write:rp[0..64];stack_zero:none",
    },
    source_digest=q12_test_source_digest(),
  )
  let r_mem = discharge_foreign_contract(b, rec_mem, ctx)
  assert_false(r_mem.ok)
  assert_eq(r_mem.status, ProvisionalGiven)
  assert_true(r_mem.rejection_codes.contains(MemoryMismatch))

  // 5. Result / postcondition contract mismatch
  let rec_res = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "sfj_k1_fp_mul_correct",
    b.contract_name,
    b.symbol_name,
    {
      ..base_spec,
      result_contract: "rp == (ap * bp) mod p_secp256k1; non-canonical allowed",
    },
    source_digest=q12_test_source_digest(),
  )
  let r_res = discharge_foreign_contract(b, rec_res, ctx)
  assert_false(r_res.ok)
  assert_eq(r_res.status, ProvisionalGiven)
  assert_true(r_res.rejection_codes.contains(ResultMismatch))

  // 6. Forged receipt with matching boundary contract_digest but mismatched ABI field -> STILL REJECTED!
  let forged_abi_base : EasyCryptDischargeReceipt = {
    ..rec_abi,
    contract_digest: b.contract_digest,
    receipt_sha256: "",
  }
  let forged_abi : EasyCryptDischargeReceipt = {
    ..forged_abi_base,
    receipt_sha256: compute_easycrypt_discharge_receipt_sha256(forged_abi_base),
  }
  let r_forged = discharge_foreign_contract(b, forged_abi, ctx)
  assert_false(r_forged.ok)
  assert_eq(r_forged.status, ProvisionalGiven)
  assert_true(r_forged.rejection_codes.contains(AbiMismatch))
  assert_true(r_forged.rejection_codes.contains(ContractDigestMismatch))

  // 7. Negative control (Q12-03): Exact 5-field match + valid same-tree EasyCrypt receipt -> ACCEPTED at L2!
  let r_match = discharge_foreign_contract(b, q12_test_valid_receipt(b), ctx)
  assert_true(r_match.ok)
  assert_eq(r_match.status, DischargedL2)
  assert_eq(r_match.evidence_level, L2)
}

///|
test "W2-04: Reject cross-tree reuse, changed source digest, unrelated theorem, and L0/L1 promotion" {
  let b = q12_test_boundary()
  let ctx = q12_test_gate_ctx()
  let rec = q12_test_valid_receipt(b)
  let res_ok = discharge_foreign_contract(b, rec, ctx)
  assert_true(res_ok.ok)
  assert_eq(res_ok.verified_tree_sha, q12_test_tree())
  assert_eq(res_ok.verified_source_digest, q12_test_source_digest())
  assert_eq(res_ok.verified_proof_declaration, q12_test_expected_theorem())
  assert_eq(res_ok.verified_proof_file, "proofs/ec/secp256k1_fp_mul.ec")
  assert_eq(res_ok.verified_evidence_level, L2)
  assert_eq(res_ok.verified_toolchain_digest, q12_test_tc_digest())
  assert_eq(res_ok.receipt_sha256, rec.receipt_sha256)

  // (a) Valid discharge on tree A passed into foreign_contract_to_q02_row with tree B + digest B -> MUST REJECT (L0)
  let digest_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let q02_cross_tree = foreign_contract_to_q02_row(
    res_ok,
    q12_test_other_tree(),
    digest_b,
    q12_test_expected_theorem(),
  )
  assert_true(q02_cross_tree.receipt is None)
  let gres_cross = evaluate_q02_graph([q02_cross_tree], [b.contract_name])
  assert_false(gres_cross.rows[0].satisfied)
  assert_eq(gres_cross.rows[0].evidence_level, L0)
  assert_true(gres_cross.rows[0].closure != ImplementationProved)

  // (b) Changed source digest (both in Q02 bridge and in discharge_foreign_contract) -> MUST REJECT (L0)
  let q02_changed_src = foreign_contract_to_q02_row(
    res_ok,
    q12_test_tree(),
    digest_b,
    q12_test_expected_theorem(),
  )
  assert_true(q02_changed_src.receipt is None)
  let gres_src = evaluate_q02_graph([q02_changed_src], [b.contract_name])
  assert_false(gres_src.rows[0].satisfied)
  assert_eq(gres_src.rows[0].evidence_level, L0)

  let r_changed_src = discharge_foreign_contract(b, rec, {
    ..ctx,
    expected_source_digest: digest_b,
  })
  assert_false(r_changed_src.ok)
  assert_eq(r_changed_src.status, ProvisionalGiven)
  assert_eq(r_changed_src.evidence_level, L0)
  assert_true(r_changed_src.rejection_codes.contains(SourceDigestMismatch))

  // (c) Re-sealed receipt proving an unrelated theorem name -> MUST REJECT in discharge AND Q02 bridge
  let rec_unrelated_thm = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    "unrelated_trivial_lemma",
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
  )
  let r_unrel = discharge_foreign_contract(b, rec_unrelated_thm, ctx)
  assert_false(r_unrel.ok)
  assert_eq(r_unrel.status, ProvisionalGiven)
  assert_eq(r_unrel.evidence_level, L0)
  assert_true(r_unrel.rejection_codes.contains(TheoremMismatch))
  assert_eq(r_unrel.verified_proof_declaration, "")

  let q02_wrong_thm = foreign_contract_to_q02_row(
    res_ok,
    q12_test_tree(),
    q12_test_source_digest(),
    "different_expected_theorem",
  )
  assert_true(q02_wrong_thm.receipt is None)
  let gres_thm = evaluate_q02_graph([q02_wrong_thm], [b.contract_name])
  assert_false(gres_thm.rows[0].satisfied)
  assert_eq(gres_thm.rows[0].evidence_level, L0)

  // Blank expected_theorem MUST also fail closed (never accept non-blank wildcard)
  let r_blank_thm = discharge_foreign_contract(b, rec, {
    ..ctx,
    expected_easycrypt_theorem: "",
  })
  assert_false(r_blank_thm.ok)
  assert_true(r_blank_thm.rejection_codes.contains(TheoremMismatch))

  // (d) L0 and L1 input receipts -> MUST REJECT (never promoted to L2!)
  for low_lvl in [L0, L1] {
    let rec_low = make_easycrypt_discharge_receipt(
      EasyCrypt,
      Proved,
      low_lvl,
      q12_test_tree(),
      0,
      [],
      q12_test_tc_digest(),
      JASMIN_LANE_TARGET_ARCH_X86_64,
      JASMIN_LANE_PINNED_VERSION,
      q12_test_jasminc_sha(),
      "proofs/ec/secp256k1_fp_mul.ec",
      q12_test_expected_theorem(),
      b.contract_name,
      b.symbol_name,
      b.contract,
      source_digest=q12_test_source_digest(),
    )
    let r_low = discharge_foreign_contract(b, rec_low, ctx)
    assert_false(r_low.ok)
    assert_eq(r_low.status, ProvisionalGiven)
    assert_eq(r_low.evidence_level, L0)
    assert_true(r_low.rejection_codes.contains(ClaimedLevelBelowL2))
    let q02_low = foreign_contract_to_q02_row(
      r_low,
      q12_test_tree(),
      q12_test_source_digest(),
      q12_test_expected_theorem(),
    )
    let gres_low = evaluate_q02_graph([q02_low], [b.contract_name])
    assert_false(gres_low.rows[0].satisfied)
    assert_eq(gres_low.rows[0].evidence_level, L0)
  }

  // Positive control: exact same tree, source digest, expected theorem, L2, proved -> discharges at L2
  let q02_ok = foreign_contract_to_q02_row(
    res_ok,
    q12_test_tree(),
    q12_test_source_digest(),
    q12_test_expected_theorem(),
  )
  let gres_ok = evaluate_q02_graph([q02_ok], [b.contract_name])
  assert_true(gres_ok.ok)
  assert_true(gres_ok.rows[0].satisfied)
  assert_eq(gres_ok.rows[0].closure, ImplementationProved)
  assert_eq(gres_ok.rows[0].evidence_level, L2)
}

///|
test "W2-05: Reject zero bindings and mutated linked declaration contract with unchanged manifest/receipt" {
  let b = q12_test_boundary()
  let manifest : FFIBoundaryManifest = {
    schema: FFI_CONTRACTS_MANIFEST_SCHEMA_V1,
    manifest_name: "w2-05-test",
    target_arch: JASMIN_LANE_TARGET_ARCH_X86_64,
    required_jasminc_version: JASMIN_LANE_PINNED_VERSION,
    boundaries: [b],
  }

  // (a) Zero FFI declarations -> MUST FAIL (never report passed on zero bindings!)
  let empty_rep = check_moonbit_ffi_source(
    "empty.mbt",
    "/// no extern declarations here\npub fn helper(x : Int) -> Int { x + 1 }\n",
    manifest,
  )
  assert_false(empty_rep.ok)
  assert_eq(empty_rep.verdict, Failed)
  assert_eq(empty_rep.decl_count, 0)
  assert_eq(empty_rep.bound_count, 0)

  // (a2) Zero MARS x-ffi rows -> MUST FAIL!
  let empty_mars_doc = @syntax.parse_mars(
    "no_ffi.mars",
    "mars 1.0\nmodule NoFfi version 1.0.0\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `x` SHALL PROVE \"plain row\"\nend\n",
  )
  let empty_mars_cres = check_document(empty_mars_doc, CheckContext::empty())
  let empty_mars_rep = check_mars_ffi_contract_rows(empty_mars_cres, manifest)
  assert_false(empty_mars_rep.ok)
  assert_eq(empty_mars_rep.decl_count, 0)

  // (b) Same symbol name & contract name, unchanged manifest AND unchanged receipt,
  //     but mutated linked declaration parameter layout (2 params instead of 3) -> MUST REJECT!
  let bad_arity_mbt =
    #|///|
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let arity_rep = check_moonbit_ffi_source("bad_arity.mbt", bad_arity_mbt, manifest)
  assert_false(arity_rep.ok)
  assert_eq(arity_rep.rejected_count, 1)

  // (b2) Same symbol name & 3 params, unchanged manifest & receipt, but mutated memory contract
  //      (immutable Bytes for write output rp!) -> MUST REJECT in source check AND discharge!
  let bad_mem_mbt =
    #|///|
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : Bytes,
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let mem_rep = check_moonbit_ffi_source("bad_mem.mbt", bad_mem_mbt, manifest)
  assert_false(mem_rep.ok)
  assert_eq(mem_rep.rejected_count, 1)

  let good_ctx = q12_test_gate_ctx()
  let rec = q12_test_valid_receipt(b)
  let good_linked = q12_test_linked_symbol()

  // Mutated MoonBit decl passed into discharge_foreign_contract with UNCHANGED manifest & receipt -> REJECTED!
  let bad_mem_decls = parse_moonbit_ffi_declarations("bad_mem.mbt", bad_mem_mbt)
  let r_mut_decl = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    linked_symbol: Some({ moonbit_decl: bad_mem_decls[0], artifact: good_linked.artifact }),
  })
  assert_false(r_mut_decl.ok)
  assert_eq(r_mut_decl.status, ProvisionalGiven)
  assert_eq(r_mut_decl.evidence_level, L0)
  assert_true(r_mut_decl.rejection_codes.contains(MemoryMismatch))

  // Mutated MoonBit return type (`-> UInt64` instead of `-> Unit`) with UNCHANGED manifest & receipt -> REJECTED!
  let bad_ret_mbt =
    #|///|
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> UInt64 = "sfj_k1_fp_mul"
  let bad_ret_decls = parse_moonbit_ffi_declarations("bad_ret.mbt", bad_ret_mbt)
  let r_mut_ret = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    linked_symbol: Some({ moonbit_decl: bad_ret_decls[0], artifact: good_linked.artifact }),
  })
  assert_false(r_mut_ret.ok)
  assert_true(r_mut_ret.rejection_codes.contains(ResultMismatch))

  // Mutated linked .jazz artifact (writes to read-only input `ap`!) with UNCHANGED manifest, decl & receipt -> REJECTED!
  let bad_jazz =
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) {
    #|  reg u64 t;
    #|  t = [bp + 0];
    #|  [ap + 0] = t;
    #|  [rp + 0] = t;
    #|}
  let bad_art = match
    parse_linked_artifact_symbol("bad.jazz", bad_jazz, "sfj_k1_fp_mul") {
    Ok(a) => a
    Err(e) => fail("unexpected jazz parse err: " + e)
  }
  let r_mut_art = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    linked_symbol: Some({ moonbit_decl: good_linked.moonbit_decl, artifact: bad_art }),
  })
  assert_false(r_mut_art.ok)
  assert_eq(r_mut_art.status, ProvisionalGiven)
  assert_eq(r_mut_art.evidence_level, L0)
  assert_true(r_mut_art.rejection_codes.contains(MemoryMismatch))

  // (c) Discharge from manifest + receipt alone (linked_symbol = None) -> MUST REJECT!
  let ctx_no_linked = { ..good_ctx, linked_symbol: None }
  let r_no_link = discharge_foreign_contract(b, rec, ctx_no_linked)
  assert_false(r_no_link.ok)
  assert_eq(r_no_link.status, ProvisionalGiven)
  assert_eq(r_no_link.evidence_level, L0)
  assert_true(r_no_link.rejection_codes.contains(MissingLinkedDeclaration))
  assert_true(r_no_link.rejection_codes.contains(MissingLinkedArtifact))

  // Positive control: matching linked decl + .jazz artifact + foreign contract + verified receipt -> PASS at L2!
  let r_ok = discharge_foreign_contract(b, rec, good_ctx)
  assert_true(r_ok.ok)
  assert_eq(r_ok.status, DischargedL2)
  assert_eq(r_ok.evidence_level, L2)
  assert_eq(r_ok.verified_linked_decl_path, "test_ffi.mbt")
  assert_eq(r_ok.verified_artifact_sha256, good_linked.artifact.artifact_sha256)
}

///|
test "W2-05 r3: same-signature 1-byte implementation body change, declaration byte change, proof byte change, and reads omission MUST all reject fail-closed" {
  let b = q12_test_boundary()
  let good_ctx = q12_test_gate_ctx()
  let rec = q12_test_valid_receipt(b)
  let good_linked = q12_test_linked_symbol()

  // 1. Same-signature 1-byte implementation body change (identical signature & memory footprint!) -> MUST reject!
  let same_sig_mutated_jazz =
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) {
    #|  reg u64 a0 b0;
    #|  a0 = [ap + 0];
    #|  b0 = [bp + 0];
    #|  a0 ^= b0;
    #|  [rp + 0] = a0;
    #|}
  let mut_art = match
    parse_linked_artifact_symbol(
      "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz",
      same_sig_mutated_jazz,
      "sfj_k1_fp_mul",
    ) {
    Ok(a) => a
    Err(e) => fail("unexpected jazz parse err: " + e)
  }
  assert_true(mut_art.artifact_sha256 != good_linked.artifact.artifact_sha256)
  let r_same_sig = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    linked_symbol: Some({ moonbit_decl: good_linked.moonbit_decl, artifact: mut_art }),
  })
  assert_false(r_same_sig.ok)
  assert_eq(r_same_sig.status, ProvisionalGiven)
  assert_eq(r_same_sig.evidence_level, L0)
  assert_true(
    r_same_sig.rejection_codes.contains(ForeignArtifactDigestMismatch),
  )
  assert_true(r_same_sig.rejection_codes.contains(ProofReadsDigestMismatch))

  // 2. Declaration byte change (even comment-only change keeping exact signature!) -> MUST reject!
  let mutated_decl_src =
    #|///|
    #|/// mutated comment byte keeping signature identical
    #|/// @foreign-contract fc.sfj_k1_fp_mul
    #|#borrow(rp, ap, bp)
    #|extern "c" fn ffi_sfj_k1_fp_mul(
    #|  rp : FixedArray[UInt64],
    #|  ap : FixedArray[UInt64],
    #|  bp : FixedArray[UInt64],
    #|) -> Unit = "sfj_k1_fp_mul"
  let mut_decls = parse_moonbit_ffi_declarations("test_ffi.mbt", mutated_decl_src)
  let r_decl_chg = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    expected_source_digest: mut_decls[0].source_sha256,
    linked_symbol: Some({ moonbit_decl: mut_decls[0], artifact: good_linked.artifact }),
  })
  assert_false(r_decl_chg.ok)
  assert_eq(r_decl_chg.evidence_level, L0)
  assert_true(
    r_decl_chg.rejection_codes.contains(ForeignDeclarationDigestMismatch),
  )
  assert_true(r_decl_chg.rejection_codes.contains(ProofReadsDigestMismatch))

  // 3. Proof file byte change -> MUST reject!
  let r_proof_chg = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    expected_proof_digest: t08_sha256_utf8_hex("(* mutated proof bytes *)"),
  })
  assert_false(r_proof_chg.ok)
  assert_eq(r_proof_chg.evidence_level, L0)
  assert_true(r_proof_chg.rejection_codes.contains(ProofReadsDigestMismatch))

  // 4. Missing proof input on selected tree -> MUST reject!
  let r_no_proof = discharge_foreign_contract(b, rec, {
    ..good_ctx,
    expected_proof_digest: "",
  })
  assert_false(r_no_proof.ok)
  assert_eq(r_no_proof.evidence_level, L0)
  assert_true(r_no_proof.rejection_codes.contains(MissingProofInput))

  // 5. Receipt reads[] omits artifact entry even when x-foreign-contract-artifact-digest matches -> MUST reject!
  let rec_omit_art_read = make_easycrypt_discharge_receipt(
    EasyCrypt,
    Proved,
    L2,
    q12_test_tree(),
    0,
    [],
    q12_test_tc_digest(),
    JASMIN_LANE_TARGET_ARCH_X86_64,
    JASMIN_LANE_PINNED_VERSION,
    q12_test_jasminc_sha(),
    "proofs/ec/secp256k1_fp_mul.ec",
    q12_test_expected_theorem(),
    b.contract_name,
    b.symbol_name,
    b.contract,
    source_digest=q12_test_source_digest(),
    artifact_path=b.jasmin_source,
    artifact_digest=q12_test_artifact_digest(),
    declaration_path="test_ffi.mbt",
    declaration_digest=q12_test_source_digest(),
    proof_digest=q12_test_proof_digest(),
    reads=Some([
      { path: "proofs/ec/secp256k1_fp_mul.ec", sha256: q12_test_proof_digest() },
      { path: "test_ffi.mbt", sha256: q12_test_source_digest() },
    ]),
  )
  let r_omit_read = discharge_foreign_contract(b, rec_omit_art_read, good_ctx)
  assert_false(r_omit_read.ok)
  assert_eq(r_omit_read.evidence_level, L0)
  assert_true(r_omit_read.rejection_codes.contains(ProofReadsDigestMismatch))
}
