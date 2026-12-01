///|
/// Portable 4-target (`native`, `wasm`, `wasm-gc`, `js`) unit & security
/// regression tests for `hoskinson/formal_bridge`.

///|
test "sha256 matches FIPS 180-4 vectors" {
  assert_eq(
    sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "receipt canonical json and fail-closed verification" {
  let digest = sha256_utf8_hex("target-source-v2")
  let ok_receipt : ImplProofReceipt = {
    obligation_id: "OB-1",
    backend: LeanBvDecide,
    status: Proved,
    target_path: "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean",
    target_sha256: digest,
    solver_version: "Lean (version 4.35.0)",
    property_kind: "bv_functional_soundness",
    counterexample_summary: "",
    timestamp_utc: "2026-12-01T00:00:00Z",
  }
  assert_true(verify_impl_proof_receipt(ok_receipt, digest) is Ok(_))
  let json1 = ok_receipt.to_canonical_json()
  let json2 = ok_receipt.to_canonical_json()
  assert_eq(json1, json2)
  assert_true(str_contains(json1, "\"backend\":\"lean_bv_decide\""))
  assert_true(str_contains(json1, "\"status\":\"proved\""))

  // Reject SHA-256 mismatch, all-zero hash, malformed/uppercase hash, empty version
  assert_true(
    verify_impl_proof_receipt(ok_receipt, sha256_utf8_hex("other")) is Err(_),
  )
  let zero_hash = "0000000000000000000000000000000000000000000000000000000000000000"
  let zero_receipt : ImplProofReceipt = { ..ok_receipt, target_sha256: zero_hash }
  assert_true(verify_impl_proof_receipt(zero_receipt, zero_hash) is Err(_))
  assert_true(verify_impl_proof_receipt(ok_receipt, "deadbeef") is Err(_))
  let empty_ver : ImplProofReceipt = { ..ok_receipt, solver_version: "   " }
  assert_true(verify_impl_proof_receipt(empty_ver, digest) is Err(_))

  // Reject Refuted, Unsupported, ToolUnavailable, BudgetExceeded (fail-closed)
  assert_true(
    verify_impl_proof_receipt(
      { ..ok_receipt, status: Refuted("ce") },
      digest,
    )
    is Err(_),
  )
  assert_true(
    verify_impl_proof_receipt(
      { ..ok_receipt, status: Unsupported("opaque call") },
      digest,
    )
    is Err(_),
  )
  assert_true(
    verify_impl_proof_receipt(
      tool_unavailable_receipt(
        "OB-2",
        Cbmc,
        "kernel.c",
        digest,
        "c_bounded_model_check",
        "cbmc missing",
        "2026-12-01T00:00:00Z",
      ),
      digest,
    )
    is Err(_),
  )
  assert_true(
    verify_impl_proof_receipt(
      { ..ok_receipt, status: BudgetExceeded("timeout") },
      digest,
    )
    is Err(_),
  )
}

///|
test "lean emitter emits #print axioms and axiom auditor enforces L3 vs L2" {
  let ob32 = make_ct_select_bv_obligation(32, "GEN-32", "fixtures/ct32.lean")
  let src32 = emit_lean_bv_file(ob32)
  assert_true(str_contains(src32, "BitVec 32"))
  assert_true(str_contains(src32, "#print axioms ct_select_bv32_sound"))
  assert_true(!str_contains(src32, "import Std.Tactic.BVDecide"))

  let ob256 = make_add_carry_bv_obligation(256, "GEN-256", "fixtures/adc256.lean")
  let src256 = emit_lean_bv_file(ob256)
  assert_true(str_contains(src256, "import Std.Tactic.BVDecide"))
  assert_true(str_contains(src256, "#print axioms add_carry_bv256_exact"))

  // Kernel-only axioms => Proved at L3
  let (st_l3, _, lvl_l3, ax_l3) = parse_lean_output_with_axioms(
    0,
    false,
    "'demo_thm' depends on axioms: [propext, Classical.choice, Quot.sound]\n",
    "",
    "demo_thm",
  )
  assert_eq(st_l3, Proved)
  assert_eq(lvl_l3, L3)
  assert_true(ax_l3.is_kernel_only_l3())

  // Zero axioms => Proved at L3
  let (st_zero, _, lvl_zero, ax_zero) = parse_lean_output_with_axioms(
    0,
    false,
    "'demo_thm' does not depend on any axioms\n",
    "",
    "demo_thm",
  )
  assert_eq(st_zero, Proved)
  assert_eq(lvl_zero, L3)
  assert_true(ax_zero.is_kernel_only_l3())

  // Native bv_decide axiom => capped at L2 (NEVER L3!)
  let (st_bv, _, lvl_bv, ax_bv) = parse_lean_output_with_axioms(
    0,
    false,
    "'demo_thm' depends on axioms: [propext, Classical.choice, Quot.sound, demo_thm._native.bv_decide.ax_1_5]\n",
    "",
    "demo_thm",
  )
  assert_eq(st_bv, Proved)
  assert_eq(lvl_bv, L2)
  assert_true(ax_bv.has_native_bv_axiom)
  assert_true(!ax_bv.is_kernel_only_l3())

  // sorryAx => Refuted
  let (st_sorry, _, _, _) = parse_lean_output_with_axioms(
    0,
    false,
    "'demo_thm' depends on axioms: [propext, sorryAx, Quot.sound]\n",
    "",
    "demo_thm",
  )
  assert_true(st_sorry is Refuted(_))

  // Untrusted custom axiom => Refuted
  let (st_custom, _, _, _) = parse_lean_output_with_axioms(
    0,
    false,
    "'demo_thm' depends on axioms: [propext, my_fake_axiom]\n",
    "",
    "demo_thm",
  )
  assert_true(st_custom is Refuted(_))

  // Missing #print axioms output => fail-closed Refuted
  let (st_missing_ax, _, _, _) = parse_lean_output_with_axioms(
    0,
    false,
    "",
    "",
    "demo_thm",
  )
  assert_true(st_missing_ax is Refuted(_))
}

///|
test "llvm ir ct analyzer accepts closed-subset read-only fe9_eq_mask" {
  let clean_ir =
    #|define dso_local i64 @sf_fe9_eq_mask(ptr nofree noundef readonly captures(none) %0, ptr nofree noundef readonly captures(none) %1) {
    #|  %3 = load i64, ptr %0, align 8, !tbaa !16
    #|  %4 = load i64, ptr %1, align 8, !tbaa !16
    #|  %5 = getelementptr inbounds nuw i8, ptr %0, i64 8
    #|  %6 = load i64, ptr %5, align 8, !tbaa !16
    #|  %7 = getelementptr inbounds nuw i8, ptr %1, i64 8
    #|  %8 = load i64, ptr %7, align 8, !tbaa !16
    #|  %9 = icmp ne i64 %3, %4
    #|  %10 = icmp ne i64 %6, %8
    #|  %11 = or i1 %9, %10
    #|  %12 = xor i1 %11, true
    #|  %13 = sext i1 %12 to i64
    #|  ret i64 %13
    #|}
  let res = analyze_llvm_ir_ct(clean_ir, "sf_fe9_eq_mask", [0, 1])
  assert_true(res.is_clean())
  assert_eq(res.violations.length(), 0)
  assert_eq(res.unsupported_reasons.length(), 0)
  // Soundness check: loads MUST NOT emit `(= r_3_a r_3_b)` in SMT!
  assert_true(!str_contains(res.smt2_query, "(= r_3_a r_3_b)"))
  assert_true(!str_contains(res.smt2_query, "(= r_4_a r_4_b)"))
  assert_true(str_contains(res.smt2_query, "(set-logic QF_BV)"))
  assert_true(str_contains(res.smt2_query, "(check-sat)"))
}

///|
test "llvm ir ct analyzer detects all 3 CT leak classes" {
  let ir_br =
    #|define i64 @leak_branch(i64 %secret, i64 %pub) {
    #|entry:
    #|  %t = and i64 %secret, 1
    #|  %cond = icmp eq i64 %t, 0
    #|  br i1 %cond, label %then, label %else
    #|then:
    #|  ret i64 %pub
    #|else:
    #|  ret i64 0
    #|}
  let r_br = analyze_llvm_ir_ct(ir_br, "leak_branch", [0])
  assert_true(!r_br.is_clean())
  assert_eq(r_br.violations.length(), 1)
  assert_eq(r_br.violations[0].kind, SecretDependentBranch)

  let ir_gep =
    #|define i64 @leak_gep(i64 %secret, ptr %table) {
    #|entry:
    #|  %idx = and i64 %secret, 15
    #|  %slot = getelementptr inbounds [8 x i8], ptr %table, i64 %idx
    #|  %val = load i64, ptr %slot, align 8
    #|  ret i64 %val
    #|}
  let r_gep = analyze_llvm_ir_ct(ir_gep, "leak_gep", [0])
  assert_true(!r_gep.is_clean())
  assert_eq(r_gep.violations.length(), 1)
  assert_eq(r_gep.violations[0].kind, SecretDependentMemoryAddress)

  let ir_div =
    #|define i64 @leak_div_pub(i64 %secret, i64 %pub_a, i64 %pub_b) {
    #|entry:
    #|  %d = or i64 %pub_b, 1
    #|  %q = udiv i64 %pub_a, %d
    #|  %out = xor i64 %q, %secret
    #|  ret i64 %out
    #|}
  let r_div = analyze_llvm_ir_ct(ir_div, "leak_div_pub", [0])
  assert_true(!r_div.is_clean())
  assert_eq(r_div.violations.length(), 1)
  assert_eq(r_div.violations[0].kind, VariableTimeDivision)
}

///|
test "llvm ir ct analyzer fails closed on opaque-call, alias, indirectbr, garbage-ir, and bad secrets" {
  // Attack 1 (C-opaque-call): secret passed to unmodeled external function call
  let ir_opaque_call =
    #|define i64 @atk_opaque_call(i64 %secret) {
    #|entry:
    #|  %r = call i64 @external_leaky_helper(i64 %secret)
    #|  ret i64 %r
    #|}
  let r_call = analyze_llvm_ir_ct(ir_opaque_call, "atk_opaque_call", [0])
  assert_true(!r_call.is_supported())
  assert_true(!r_call.is_clean())
  assert_eq(r_call.smt2_query, "")

  // Attack 2 (D-alias): store secret via ptr %a, load via potentially-aliasing ptr %b, branch!
  let ir_alias =
    #|define i64 @atk_alias(ptr %a, ptr %b, i64 %secret) {
    #|entry:
    #|  store i64 %secret, ptr %a, align 8
    #|  %v = load i64, ptr %b, align 8
    #|  %c = icmp eq i64 %v, 0
    #|  br i1 %c, label %t, label %f
    #|t:
    #|  ret i64 1
    #|f:
    #|  ret i64 0
    #|}
  let r_alias = analyze_llvm_ir_ct(ir_alias, "atk_alias", [2])
  assert_true(!r_alias.is_supported())
  assert_true(!r_alias.is_clean())
  assert_true(r_alias.unsupported_reasons.length() >= 2)
  assert_eq(r_alias.smt2_query, "")

  // Attack 3 (D-indirectbr): indirect branch jump table
  let ir_indirectbr =
    #|define i64 @atk_indirectbr(i64 %secret, ptr %target) {
    #|entry:
    #|  indirectbr ptr %target, [label %a, label %b]
    #|a:
    #|  ret i64 %secret
    #|b:
    #|  ret i64 0
    #|}
  let r_ind = analyze_llvm_ir_ct(ir_indirectbr, "atk_indirectbr", [0])
  assert_true(!r_ind.is_supported())
  assert_true(!r_ind.is_clean())
  assert_eq(r_ind.smt2_query, "")

  // Attack 4 (D-garbage-ir): garbage text, unknown opcode, empty body, unterminated body, vector op, cyclic phi
  let r_garb1 = analyze_llvm_ir_ct("!!! total garbage text !!!", "foo", [0])
  assert_true(!r_garb1.is_supported())
  assert_eq(r_garb1.smt2_query, "")

  let r_garb2 = analyze_llvm_ir_ct(
    "define i64 @g(i64 %0) {\n  %1 = nonsense_opcode i64 %0, 1\n  ret i64 %1\n}",
    "g",
    [0],
  )
  assert_true(!r_garb2.is_supported())
  assert_eq(r_garb2.smt2_query, "")

  let r_empty = analyze_llvm_ir_ct("define i64 @empty(i64 %0) {\n}", "empty", [0])
  assert_true(!r_empty.is_supported())
  assert_eq(r_empty.smt2_query, "")

  let r_unclosed = analyze_llvm_ir_ct("define i64 @unclosed(i64 %0) {\n  ret i64 %0\n", "unclosed", [0])
  assert_true(!r_unclosed.is_supported())
  assert_eq(r_unclosed.smt2_query, "")

  let r_vec = analyze_llvm_ir_ct(
    "define i64 @vec_fn(ptr %0) {\n  %1 = load <16 x i8>, ptr %0\n  ret i64 0\n}",
    "vec_fn",
    [0],
  )
  assert_true(!r_vec.is_supported())
  assert_eq(r_vec.smt2_query, "")

  let r_cyc = analyze_llvm_ir_ct(
    "define i64 @loop_phi(i64 %0) {\nentry:\n  br label %loop\nloop:\n  %i = phi i64 [ 0, %entry ], [ %next, %loop ]\n  %next = add i64 %i, 1\n  %done = icmp eq i64 %next, 32\n  br i1 %done, label %exit, label %loop\nexit:\n  ret i64 %0\n}",
    "loop_phi",
    [0],
  )
  assert_true(!r_cyc.is_supported())
  assert_eq(r_cyc.smt2_query, "")

  // Empty and out-of-range secret_param_indices must fail closed
  let clean_min = "define i64 @clean(i64 %0, i64 %1) {\n  %2 = xor i64 %0, %1\n  ret i64 %2\n}"
  assert_true(!analyze_llvm_ir_ct(clean_min, "clean", []).is_supported())
  assert_true(!analyze_llvm_ir_ct(clean_min, "clean", [-1]).is_supported())
  assert_true(!analyze_llvm_ir_ct(clean_min, "clean", [2]).is_supported())
  assert_true(analyze_llvm_ir_ct(clean_min, "clean", [0]).is_clean())
}

///|
test "external backend command builders and fail-closed parsers" {
  let cbmc_cmd = build_external_command(Cbmc, "fe9.c", "fe9_mul", ["--unwind", "10"])
  assert_eq(cbmc_cmd[0], "cbmc")
  assert_true(cbmc_cmd.contains("--unsigned-overflow-check"))
  let (cbmc_ok, _) = parse_external_backend_output(Cbmc, 0, false, "VERIFICATION SUCCESSFUL\n", "")
  assert_eq(cbmc_ok, Proved)
  let (cbmc_inc, _) = parse_external_backend_output(Cbmc, 0, false, "done\n", "")
  assert_true(cbmc_inc is Refuted(_))

  let (bin_ok, _) = parse_external_backend_output(BinsecRel, 0, false, "Program status is : secure\n", "")
  assert_eq(bin_ok, Proved)
  let (bin_bad, _) = parse_external_backend_output(BinsecRel, 0, false, "Program status is : insecure\n", "")
  assert_true(bin_bad is Refuted(_))

  let (cl_ok, _) = parse_external_backend_output(CryptoLine, 0, false, "Verification result: true\n", "")
  assert_eq(cl_ok, Proved)
  let (saw_ok, _) = parse_external_backend_output(Saw, 0, false, "Proof succeeded!\n", "")
  assert_eq(saw_ok, Proved)
  let (bz_ok, _) = parse_external_backend_output(Bitwuzla, 0, false, "unsat\n", "")
  assert_eq(bz_ok, Proved)
}

///|
test "receipt bundle enforces real disk hashes and honest L2 vs L3 lattice" {
  let p_lean = "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean"
  let p_c = "libs/formal_bridge/fixtures/silverfire_ct_kernels.c"
  let p_neg_lean = "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean"
  let p_neg_c = "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c"

  let h_lean = sha256_utf8_hex("real-lean-bytes")
  let h_c = sha256_utf8_hex("real-c-bytes")
  let h_neg_lean = sha256_utf8_hex("real-neg-lean-bytes")
  let h_neg_c = sha256_utf8_hex("real-neg-c-bytes")

  let disk_map : Map[String, String] = Map([
    (p_lean, h_lean),
    (p_c, h_c),
    (p_neg_lean, h_neg_lean),
    (p_neg_c, h_neg_c),
  ])
  let resolver = fn(path : String) -> Result[String, String] {
    match disk_map.get(path) {
      Some(h) => Ok(h)
      None => Err("file not found: \{path}")
    }
  }

  let valid_bundle : ImplReceiptBundle = {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: "2026-12-01T00:00:00Z",
    manifest_sha256: sha256_utf8_hex("test-manifest-v1"),
    shipped_symbols_covered: [],
    tool_probes: [
      { tool: "lean", backend: LeanBvDecide, binary: "lean", available: true, version: "Lean 4.35.0" },
      { tool: "z3", backend: LlvmCtSmt, binary: "z3", available: true, version: "Z3 5.3.3" },
      { tool: "cbmc", backend: Cbmc, binary: "cbmc", available: false, version: "" },
    ],
    positive_proofs: [
      {
        evidence_level: L3,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "silverfire_ct_select_u64_sound",
        solver_name: "lean",
        axioms_audit: "kernel-only: [propext, Classical.choice, Quot.sound]",
        receipt: {
          obligation_id: "POS-LEAN",
          backend: LeanBvDecide,
          status: Proved,
          target_path: p_lean,
          target_sha256: h_lean,
          solver_version: "Lean 4.35.0",
          property_kind: "bv_functional_soundness",
          counterexample_summary: "",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
      {
        evidence_level: L2,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_ct_select_u64",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "POS-LLVM",
          backend: LlvmCtSmt,
          status: Proved,
          target_path: p_c,
          target_sha256: h_c,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_kernel_model",
          counterexample_summary: "",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
    ],
    negative_controls: [
      {
        evidence_level: L2,
        expected_outcome: "refuted",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "silverfire_ct_select_broken_mask_neg",
        solver_name: "lean",
        axioms_audit: "missing",
        receipt: {
          obligation_id: "NEG-LEAN",
          backend: LeanBvDecide,
          status: Refuted("counterexample"),
          target_path: p_neg_lean,
          target_sha256: h_neg_lean,
          solver_version: "Lean 4.35.0",
          property_kind: "bv_negative_control",
          counterexample_summary: "c = 1#64",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
      {
        evidence_level: L2,
        expected_outcome: "refuted",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_leaky_kernel",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "NEG-LLVM",
          backend: LlvmCtSmt,
          status: Refuted("secret_dependent_branch"),
          target_path: p_neg_c,
          target_sha256: h_neg_c,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_negative_control",
          counterexample_summary: "sat counterexample",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
    ],
    external_backend_probes: [
      {
        evidence_level: L2,
        expected_outcome: "tool_unavailable_or_verified",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_ct_select_u64",
        solver_name: "cbmc",
        axioms_audit: "",
        receipt: tool_unavailable_receipt(
          "EXT-CBMC",
          Cbmc,
          p_c,
          h_c,
          "c_bounded_model_check",
          "cbmc absent",
          "2026-12-01T00:00:00Z",
        ),
      },
    ],
  }

  let valid_json = valid_bundle.to_canonical_json()
  let summary = match verify_receipt_bundle_with_hashes(valid_json, resolver) {
    Ok(s) => s
    Err(e) => fail("expected valid bundle to verify, got: \{e}")
  }
  assert_eq(summary.lean_l3_proved, 1)
  assert_eq(summary.llvm_ct_l2_proved, 1)
  assert_eq(summary.disk_hashes_verified, 5)

  // 1. 1-byte target mutation on disk => REJECTED!
  let mutated_resolver = fn(path : String) -> Result[String, String] {
    if path == p_c {
      Ok(sha256_utf8_hex("real-c-bytes-mutated-1-byte"))
    } else {
      resolver(path)
    }
  }
  assert_true(verify_receipt_bundle_with_hashes(valid_json, mutated_resolver) is Err(_))

  // 2. Missing / forged disk path => REJECTED!
  let missing_resolver = fn(_path : String) -> Result[String, String] {
    Err("file not found")
  }
  assert_true(verify_receipt_bundle_with_hashes(valid_json, missing_resolver) is Err(_))

  // 3. SMT/LLVM-IR proof dishonestly upgraded to L3 => REJECTED!
  let smt_l3_bundle : ImplReceiptBundle = {
    ..valid_bundle,
    positive_proofs: [
      valid_bundle.positive_proofs[0],
      { ..valid_bundle.positive_proofs[1], evidence_level: L3 },
    ],
  }
  assert_true(
    verify_receipt_bundle_with_hashes(smt_l3_bundle.to_canonical_json(), resolver)
    is Err(_),
  )

  // 4. Lean proof with native bv_decide axiom dishonestly stamped L3 => REJECTED!
  let native_ax_l3 : ImplReceiptBundle = {
    ..valid_bundle,
    positive_proofs: [
      {
        ..valid_bundle.positive_proofs[0],
        axioms_audit: "native-bv-L2: [propext, thm._native.bv_decide.ax_1_5]",
      },
      valid_bundle.positive_proofs[1],
    ],
  }
  assert_true(
    verify_receipt_bundle_with_hashes(native_ax_l3.to_canonical_json(), resolver)
    is Err(_),
  )

  // 5. Path traversal `../` => REJECTED!
  let trav_bundle : ImplReceiptBundle = {
    ..valid_bundle,
    positive_proofs: [
      {
        ..valid_bundle.positive_proofs[0],
        receipt: {
          ..valid_bundle.positive_proofs[0].receipt,
          target_path: "../outside.lean",
        },
      },
      valid_bundle.positive_proofs[1],
    ],
  }
  assert_true(
    verify_receipt_bundle_with_hashes(trav_bundle.to_canonical_json(), resolver)
    is Err(_),
  )

  // 6. Zeroed hash => REJECTED!
  let z64 = "0000000000000000000000000000000000000000000000000000000000000000"
  let zero_bundle : ImplReceiptBundle = {
    ..valid_bundle,
    positive_proofs: [
      {
        ..valid_bundle.positive_proofs[0],
        receipt: { ..valid_bundle.positive_proofs[0].receipt, target_sha256: z64 },
      },
      valid_bundle.positive_proofs[1],
    ],
  }
  assert_true(
    verify_receipt_bundle_with_hashes(zero_bundle.to_canonical_json(), resolver)
    is Err(_),
  )

  // 7. Duplicate obligation_id cross-obligation replay => REJECTED!
  let dup_bundle : ImplReceiptBundle = {
    ..valid_bundle,
    external_backend_probes: [
      {
        ..valid_bundle.external_backend_probes[0],
        receipt: {
          ..valid_bundle.external_backend_probes[0].receipt,
          obligation_id: "POS-LEAN",
        },
      },
    ],
  }
  assert_true(
    verify_receipt_bundle_with_hashes(dup_bundle.to_canonical_json(), resolver)
    is Err(_),
  )
}

///|
test "independent release manifest blocks cross-obligation swap, forged property, forged symbol, and missing obligation" {
  let p_lean1 = "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean"
  let p_lean2 = "libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean"
  let p_c = "libs/formal_bridge/fixtures/silverfire_ct_kernels.c"
  let p_neg_lean = "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean"
  let p_neg_c = "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c"

  let h_lean1 = sha256_utf8_hex("lean1")
  let h_lean2 = sha256_utf8_hex("lean2")
  let h_c = sha256_utf8_hex("c-src")
  let h_nl = sha256_utf8_hex("neg-lean")
  let h_nc = sha256_utf8_hex("neg-c")
  let p_prod_fe9 = "libs/crypto_field/fe9.mbt"
  let p_prod_sign = "libs/crypto_ecdsa/sign.mbt"
  let h_prod_fe9 = sha256_utf8_hex("pub fn fe9_secp_mul() -> Unit { () }")
  let h_prod_sign = sha256_utf8_hex("pub fn sign_prehashed() -> Unit { () }")
  let disk_map : Map[String, String] = Map([
    (p_lean1, h_lean1),
    (p_lean2, h_lean2),
    (p_c, h_c),
    (p_neg_lean, h_nl),
    (p_neg_c, h_nc),
    (p_prod_fe9, h_prod_fe9),
    (p_prod_sign, h_prod_sign),
  ])
  let resolver = fn(path : String) -> Result[String, String] {
    match disk_map.get(path) {
      Some(h) => Ok(h)
      None => Err("missing: \{path}")
    }
  }

  let manifest_json =
    "{\n" +
    "  \"schema_version\": \"selune.formal_bridge.release_manifest.v1\",\n" +
    "  \"positive_obligations\": [\n" +
    "    {\n" +
    "      \"obligation_id\": \"OB-LEAN-1\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean\",\n" +
    "      \"expected_target_sha256\": \"\{h_lean1}\",\n" +
    "      \"target_symbol\": \"silverfire_ct_select_u64_sound\",\n" +
    "      \"expected_theorem_type\": \"∀ (c if_true if_false : BitVec 64), (c = 0#64 ∨ c = 1#64) → True\",\n" +
    "      \"lane\": \"lean_bv_decide\",\n" +
    "      \"solver\": \"lean\",\n" +
    "      \"secret_param_indices\": [],\n" +
    "      \"required_property\": \"bv_functional_soundness\",\n" +
    "      \"max_evidence_level\": \"L3\",\n" +
    "      \"require_zero_custom_axioms\": true,\n" +
    "      \"require_ir_only\": false\n" +
    "    },\n" +
    "    {\n" +
    "      \"obligation_id\": \"OB-LEAN-2\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean\",\n" +
    "      \"expected_target_sha256\": \"\{h_lean2}\",\n" +
    "      \"target_symbol\": \"silverfire_adc_u64_exact\",\n" +
    "      \"expected_theorem_type\": \"∀ (a b carry_in : BitVec 64), True\",\n" +
    "      \"lane\": \"lean_bv_decide\",\n" +
    "      \"solver\": \"lean\",\n" +
    "      \"secret_param_indices\": [],\n" +
    "      \"required_property\": \"bv_carry_exactness\",\n" +
    "      \"max_evidence_level\": \"L3\",\n" +
    "      \"require_zero_custom_axioms\": true,\n" +
    "      \"require_ir_only\": false\n" +
    "    },\n" +
    "    {\n" +
    "      \"obligation_id\": \"OB-LLVM-1\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/silverfire_ct_kernels.c\",\n" +
    "      \"expected_target_sha256\": \"\{h_c}\",\n" +
    "      \"target_symbol\": \"sf_ct_select_u64\",\n" +
    "      \"expected_theorem_type\": \"\",\n" +
    "      \"lane\": \"llvm_ct_smt\",\n" +
    "      \"solver\": \"z3\",\n" +
    "      \"secret_param_indices\": [0, 1, 2],\n" +
    "      \"required_property\": \"llvm_ir_relational_ct_kernel_model\",\n" +
    "      \"max_evidence_level\": \"L2\",\n" +
    "      \"require_zero_custom_axioms\": false,\n" +
    "      \"require_ir_only\": true\n" +
    "    }\n" +
    "  ],\n" +
    "  \"negative_controls\": [\n" +
    "    {\n" +
    "      \"obligation_id\": \"NEG-LEAN-1\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean\",\n" +
    "      \"expected_target_sha256\": \"\{h_nl}\",\n" +
    "      \"target_symbol\": \"silverfire_ct_select_broken_mask_neg\",\n" +
    "      \"lane\": \"lean_bv_decide\",\n" +
    "      \"solver\": \"lean\",\n" +
    "      \"secret_param_indices\": [],\n" +
    "      \"required_property\": \"bv_negative_control\",\n" +
    "      \"expected_status\": \"refuted\"\n" +
    "    },\n" +
    "    {\n" +
    "      \"obligation_id\": \"NEG-LLVM-1\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c\",\n" +
    "      \"expected_target_sha256\": \"\{h_nc}\",\n" +
    "      \"target_symbol\": \"sf_leaky_kernel\",\n" +
    "      \"lane\": \"llvm_ct_smt\",\n" +
    "      \"solver\": \"z3\",\n" +
    "      \"secret_param_indices\": [0],\n" +
    "      \"required_property\": \"llvm_ir_relational_ct_negative_control\",\n" +
    "      \"expected_status\": \"refuted\"\n" +
    "    }\n" +
    "  ],\n" +
    "  \"external_probes\": [\n" +
    "    {\n" +
    "      \"obligation_id\": \"EXT-CBMC-1\",\n" +
    "      \"target_path\": \"libs/formal_bridge/fixtures/silverfire_ct_kernels.c\",\n" +
    "      \"expected_target_sha256\": \"\{h_c}\",\n" +
    "      \"lane\": \"cbmc\",\n" +
    "      \"max_evidence_level\": \"L2\"\n" +
    "    }\n" +
    "  ],\n" +
    "  \"production_sources\": [\n" +
    "    {\n" +
    "      \"source_id\": \"PROD-FE9\",\n" +
    "      \"target_path\": \"\{p_prod_fe9}\",\n" +
    "      \"expected_sha256\": \"\{h_prod_fe9}\",\n" +
    "      \"covered_by_obligations\": [\"OB-LEAN-1\", \"OB-LLVM-1\"],\n" +
    "      \"description\": \"Production Fe9 field arithmetic\"\n" +
    "    },\n" +
    "    {\n" +
    "      \"source_id\": \"PROD-SIGN\",\n" +
    "      \"target_path\": \"\{p_prod_sign}\",\n" +
    "      \"expected_sha256\": \"\{h_prod_sign}\",\n" +
    "      \"covered_by_obligations\": [\"OB-LEAN-2\", \"OB-LLVM-1\"],\n" +
    "      \"description\": \"Production ECDSA signing\"\n" +
    "    }\n" +
    "  ]\n" +
    "}"
  let manifest = match parse_release_manifest_json(manifest_json) {
    Ok(m) => m
    Err(e) => fail("manifest parse failed: \{e}")
  }

  let e_lean1 : BundleReceiptEntry = {
    evidence_level: L3,
    expected_outcome: "proved",
    upgradable_to_l3: false,
    ir_only: false,
    target_symbol: "silverfire_ct_select_u64_sound",
    solver_name: "lean",
    axioms_audit: "kernel-only: [propext, Classical.choice, Quot.sound]",
    receipt: {
      obligation_id: "OB-LEAN-1",
      backend: LeanBvDecide,
      status: Proved,
      target_path: p_lean1,
      target_sha256: h_lean1,
      solver_version: "Lean 4.35.0",
      property_kind: "bv_functional_soundness",
      counterexample_summary: "",
      timestamp_utc: "2026-12-01T00:00:00Z",
    },
  }
  let e_lean2 : BundleReceiptEntry = {
    evidence_level: L3,
    expected_outcome: "proved",
    upgradable_to_l3: false,
    ir_only: false,
    target_symbol: "silverfire_adc_u64_exact",
    solver_name: "lean",
    axioms_audit: "kernel-only: [propext, Classical.choice, Quot.sound]",
    receipt: {
      obligation_id: "OB-LEAN-2",
      backend: LeanBvDecide,
      status: Proved,
      target_path: p_lean2,
      target_sha256: h_lean2,
      solver_version: "Lean 4.35.0",
      property_kind: "bv_carry_exactness",
      counterexample_summary: "",
      timestamp_utc: "2026-12-01T00:00:00Z",
    },
  }
  let e_llvm : BundleReceiptEntry = {
    evidence_level: L2,
    expected_outcome: "proved",
    upgradable_to_l3: false,
    ir_only: true,
    target_symbol: "sf_ct_select_u64",
    solver_name: "z3",
    axioms_audit: "",
    receipt: {
      obligation_id: "OB-LLVM-1",
      backend: LlvmCtSmt,
      status: Proved,
      target_path: p_c,
      target_sha256: h_c,
      solver_version: "clang 23 + Z3 5.3.3",
      property_kind: "llvm_ir_relational_ct_kernel_model",
      counterexample_summary: "",
      timestamp_utc: "2026-12-01T00:00:00Z",
    },
  }
  let bundle : ImplReceiptBundle = {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: "2026-12-01T00:00:00Z",
    manifest_sha256: sha256_utf8_hex(manifest_json),
    shipped_symbols_covered: [],
    tool_probes: [
      { tool: "lean", backend: LeanBvDecide, binary: "lean", available: true, version: "Lean 4.35.0" },
      { tool: "z3", backend: LlvmCtSmt, binary: "z3", available: true, version: "Z3 5.3.3" },
      { tool: "cbmc", backend: Cbmc, binary: "cbmc", available: false, version: "" },
    ],
    positive_proofs: [e_lean1, e_lean2, e_llvm],
    negative_controls: [
      {
        evidence_level: L2,
        expected_outcome: "refuted",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "silverfire_ct_select_broken_mask_neg",
        solver_name: "lean",
        axioms_audit: "missing",
        receipt: {
          obligation_id: "NEG-LEAN-1",
          backend: LeanBvDecide,
          status: Refuted("ce"),
          target_path: p_neg_lean,
          target_sha256: h_nl,
          solver_version: "Lean 4.35.0",
          property_kind: "bv_negative_control",
          counterexample_summary: "c = 1#64",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
      {
        evidence_level: L2,
        expected_outcome: "refuted",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_leaky_kernel",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "NEG-LLVM-1",
          backend: LlvmCtSmt,
          status: Refuted("leak"),
          target_path: p_neg_c,
          target_sha256: h_nc,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_negative_control",
          counterexample_summary: "sat counterexample",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
    ],
    external_backend_probes: [
      {
        evidence_level: L2,
        expected_outcome: "tool_unavailable_or_verified",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_ct_select_u64",
        solver_name: "cbmc",
        axioms_audit: "",
        receipt: tool_unavailable_receipt(
          "EXT-CBMC-1",
          Cbmc,
          p_c,
          h_c,
          "c_bounded_model_check",
          "cbmc absent",
          "2026-12-01T00:00:00Z",
        ),
      },
    ],
  }

  // Valid bundle passes manifest verification
  let ok_sum = match verify_receipt_bundle_against_manifest(
    bundle.to_canonical_json(),
    manifest,
    resolver,
  ) {
    Ok(s) => s
    Err(e) => fail("expected manifest verify ok, got: \{e}")
  }
  assert_eq(ok_sum.manifest_obligations_verified, 6)
  assert_eq(ok_sum.production_sources_verified, 2)

  // Attack G (Finding #14): Mutate a real production source file while ALL fixture
  // obligations and receipts stay 100% untouched — manifest verification MUST FAIL CLOSED!
  let h_prod_fe9_mutated = sha256_utf8_hex("pub fn fe9_secp_mul() -> Unit { /* mutated! */ }")
  let mutated_prod_resolver = fn(path : String) -> Result[String, String] {
    if path == p_prod_fe9 { Ok(h_prod_fe9_mutated) } else { resolver(path) }
  }
  match verify_receipt_bundle_against_manifest(
    bundle.to_canonical_json(),
    manifest,
    mutated_prod_resolver,
  ) {
    Ok(_) => fail("mutated production source file MUST fail manifest verification")
    Err(e) => assert_true(e.contains("production_sources violation"))
  }

  // Refresh production pins updates ONLY production_sources[*].expected_sha256
  let (refreshed_json, refreshed_pins) = match refresh_manifest_production_pins_json(
    manifest_json,
    mutated_prod_resolver,
  ) {
    Ok(pair) => pair
    Err(e) => fail("refresh_manifest_production_pins_json failed: \{e}")
  }
  assert_eq(refreshed_pins.length(), 2)
  assert_eq(refreshed_pins[0].expected_sha256, h_prod_fe9_mutated)
  assert_eq(refreshed_pins[1].expected_sha256, h_prod_sign)
  let refreshed_manifest = match parse_release_manifest_json(refreshed_json) {
    Ok(m) => m
    Err(e) => fail("refreshed manifest failed to parse: \{e}")
  }
  assert_true(
    verify_receipt_bundle_against_manifest(
      bundle.to_canonical_json(),
      refreshed_manifest,
      mutated_prod_resolver,
    )
    is Ok(_),
  )

  // Attack H (Finding #14): Missing, empty, or fixture-path production_sources MUST be rejected!
  let bad_manifest_no_prod =
    "{\n" +
    "  \"schema_version\": \"selune.formal_bridge.release_manifest.v1\",\n" +
    "  \"positive_obligations\": [{\"obligation_id\":\"X\",\"target_path\":\"a.lean\",\"expected_target_sha256\":\"\{h_lean1}\",\"target_symbol\":\"thm\",\"expected_theorem_type\":\"True\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_functional_soundness\",\"max_evidence_level\":\"L3\",\"require_zero_custom_axioms\":true,\"require_ir_only\":false}],\n" +
    "  \"negative_controls\": [{\"obligation_id\":\"N\",\"target_path\":\"b.lean\",\"expected_target_sha256\":\"\{h_nl}\",\"target_symbol\":\"neg\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_negative_control\",\"expected_status\":\"refuted\"}],\n" +
    "  \"external_probes\": []\n" +
    "}"
  assert_true(parse_release_manifest_json(bad_manifest_no_prod) is Err(_))
  let bad_manifest_fixture_in_prod =
    "{\n" +
    "  \"schema_version\": \"selune.formal_bridge.release_manifest.v1\",\n" +
    "  \"positive_obligations\": [{\"obligation_id\":\"X\",\"target_path\":\"a.lean\",\"expected_target_sha256\":\"\{h_lean1}\",\"target_symbol\":\"thm\",\"expected_theorem_type\":\"True\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_functional_soundness\",\"max_evidence_level\":\"L3\",\"require_zero_custom_axioms\":true,\"require_ir_only\":false}],\n" +
    "  \"negative_controls\": [{\"obligation_id\":\"N\",\"target_path\":\"b.lean\",\"expected_target_sha256\":\"\{h_nl}\",\"target_symbol\":\"neg\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_negative_control\",\"expected_status\":\"refuted\"}],\n" +
    "  \"external_probes\": [],\n" +
    "  \"production_sources\": [{\"source_id\":\"BAD-FIX\",\"target_path\":\"libs/formal_bridge/fixtures/silverfire_ct_kernels.c\",\"expected_sha256\":\"\{h_c}\",\"covered_by_obligations\":[\"X\"],\"description\":\"disallowed fixture\"}]\n" +
    "}"
  assert_true(parse_release_manifest_json(bad_manifest_fixture_in_prod) is Err(_))

  // Attack A: Cross-obligation substitution (swap OB-LEAN-1 and OB-LEAN-2 receipts!)
  let swapped : ImplReceiptBundle = {
    ..bundle,
    positive_proofs: [
      { ..e_lean2, receipt: { ..e_lean2.receipt, obligation_id: "OB-LEAN-1" } },
      { ..e_lean1, receipt: { ..e_lean1.receipt, obligation_id: "OB-LEAN-2" } },
      e_llvm,
    ],
  }
  assert_true(
    verify_receipt_bundle_against_manifest(swapped.to_canonical_json(), manifest, resolver)
    is Err(_),
  )

  // Attack B: Modify property_kind away from manifest
  let forged_prop : ImplReceiptBundle = {
    ..bundle,
    positive_proofs: [
      {
        ..e_lean1,
        receipt: { ..e_lean1.receipt, property_kind: "bv_weakened_property" },
      },
      e_lean2,
      e_llvm,
    ],
  }
  assert_true(
    verify_receipt_bundle_against_manifest(forged_prop.to_canonical_json(), manifest, resolver)
    is Err(_),
  )

  // Attack C: Modify target_symbol away from manifest
  let forged_sym : ImplReceiptBundle = {
    ..bundle,
    positive_proofs: [
      e_lean1,
      e_lean2,
      { ..e_llvm, target_symbol: "sf_fe9_eq_mask" },
    ],
  }
  assert_true(
    verify_receipt_bundle_against_manifest(forged_sym.to_canonical_json(), manifest, resolver)
    is Err(_),
  )

  // Attack D: Missing required obligation from manifest
  let missing_ob : ImplReceiptBundle = {
    ..bundle,
    positive_proofs: [e_lean1, e_llvm],
  }
  assert_true(
    verify_receipt_bundle_against_manifest(missing_ob.to_canonical_json(), manifest, resolver)
    is Err(_),
  )

  // Attack E (F-03): Mutate file on disk AND bump receipt hash to match — manifest expected_target_sha256 MUST REJECT!
  let h_trivial = sha256_utf8_hex("theorem silverfire_ct_select_u64_sound : True := trivial")
  let trivial_bundle : ImplReceiptBundle = {
    ..bundle,
    positive_proofs: [
      { ..e_lean1, receipt: { ..e_lean1.receipt, target_sha256: h_trivial } },
      e_lean2,
      e_llvm,
    ],
  }
  let trivial_resolver = fn(path : String) -> Result[String, String] {
    if path == p_lean1 { Ok(h_trivial) } else { resolver(path) }
  }
  assert_true(
    verify_receipt_bundle_against_manifest(
      trivial_bundle.to_canonical_json(),
      manifest,
      trivial_resolver,
    )
    is Err(_),
  )

  // Attack F: Manifest missing expected_theorem_type on Lean L3 MUST be rejected by parser!
  let bad_manifest_no_type =
    "{\n" +
    "  \"schema_version\": \"selune.formal_bridge.release_manifest.v1\",\n" +
    "  \"positive_obligations\": [{\"obligation_id\":\"X\",\"target_path\":\"a.lean\",\"expected_target_sha256\":\"\{h_lean1}\",\"target_symbol\":\"thm\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_functional_soundness\",\"max_evidence_level\":\"L3\",\"require_zero_custom_axioms\":true,\"require_ir_only\":false}],\n" +
    "  \"negative_controls\": [{\"obligation_id\":\"N\",\"target_path\":\"b.lean\",\"expected_target_sha256\":\"\{h_nl}\",\"target_symbol\":\"neg\",\"lane\":\"lean_bv_decide\",\"solver\":\"lean\",\"secret_param_indices\":[],\"required_property\":\"bv_negative_control\",\"expected_status\":\"refuted\"}],\n" +
    "  \"external_probes\": []\n" +
    "}"
  assert_true(parse_release_manifest_json(bad_manifest_no_type) is Err(_))
}

///|
test "B6.4 & F4: all_gates_passed false on unavailable external engine, 10-word status, new schema fields" {
  let p_lean = "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean"
  let p_c = "libs/formal_bridge/fixtures/silverfire_ct_kernels.c"
  let p_nl = "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean"
  let p_nc = "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c"
  let h_lean = sha256_utf8_hex("lean-b64")
  let h_c = sha256_utf8_hex("c-b64")
  let h_nl = sha256_utf8_hex("nl-b64")
  let h_nc = sha256_utf8_hex("nc-b64")
  let m_sha = sha256_utf8_hex("manifest-b64")
  let disk_map : Map[String, String] = Map::from_array([
    (p_lean, h_lean),
    (p_c, h_c),
    (p_nl, h_nl),
    (p_nc, h_nc),
  ])
  let resolver = fn(path : String) -> Result[String, String] {
    match disk_map.get(path) {
      Some(h) => Ok(h)
      None => Err("missing: \{path}")
    }
  }

  // Canonical 10-word vocabulary check on every ImplProofStatus variant
  assert_true(is_canonical_evidence_word(Proved.canonical_tag()))
  assert_true(is_canonical_evidence_word(Refuted("x").canonical_tag()))
  assert_true(is_canonical_evidence_word(Unsupported("x").canonical_tag()))
  assert_true(is_canonical_evidence_word(ToolUnavailable("x").canonical_tag()))
  assert_true(is_canonical_evidence_word(BudgetExceeded("x").canonical_tag()))
  assert_eq(Refuted("x").canonical_tag(), "disproved")
  assert_eq(ToolUnavailable("x").canonical_tag(), "tool-error")
  assert_eq(BudgetExceeded("x").canonical_tag(), "timeout")
  assert_eq(Refuted("x").legacy_tag(), "refuted")
  assert_eq(ToolUnavailable("x").legacy_tag(), "tool_unavailable")

  let bundle : ImplReceiptBundle = {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: "2026-12-01T12:00:00Z",
    manifest_sha256: m_sha,
    shipped_symbols_covered: [],
    tool_probes: [
      { tool: "lean", backend: LeanBvDecide, binary: "lean", available: true, version: "Lean (version 4.35.0)" },
      { tool: "z3", backend: LlvmCtSmt, binary: "z3", available: true, version: "Z3 version 5.3.3" },
      { tool: "cbmc", backend: Cbmc, binary: "cbmc", available: false, version: "" },
    ],
    positive_proofs: [
      {
        evidence_level: L3,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "silverfire_ct_select_u64_sound",
        solver_name: "lean",
        axioms_audit: "kernel-only: [propext, Classical.choice, Quot.sound]",
        receipt: {
          obligation_id: "POS-L",
          backend: LeanBvDecide,
          status: Proved,
          target_path: p_lean,
          target_sha256: h_lean,
          solver_version: "Lean (version 4.35.0)",
          property_kind: "bv_functional_soundness",
          counterexample_summary: "",
          timestamp_utc: "2026-12-01T12:00:00Z",
        },
      },
      {
        evidence_level: L2,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_ct_select_u64",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "POS-C",
          backend: LlvmCtSmt,
          status: Proved,
          target_path: p_c,
          target_sha256: h_c,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_kernel_model",
          counterexample_summary: "",
          timestamp_utc: "2026-12-01T12:00:00Z",
        },
      },
    ],
    negative_controls: [
      {
        evidence_level: L2,
        expected_outcome: "disproved",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "silverfire_ct_select_broken_mask_neg",
        solver_name: "lean",
        axioms_audit: "missing",
        receipt: {
          obligation_id: "NEG-L",
          backend: LeanBvDecide,
          status: Refuted("type mismatch"),
          target_path: p_nl,
          target_sha256: h_nl,
          solver_version: "Lean (version 4.35.0)",
          property_kind: "bv_negative_control",
          counterexample_summary: "type mismatch",
          timestamp_utc: "2026-12-01T12:00:00Z",
        },
      },
      {
        evidence_level: L2,
        expected_outcome: "disproved",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_leaky_kernel",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "NEG-C",
          backend: LlvmCtSmt,
          status: Refuted("CT leak"),
          target_path: p_nc,
          target_sha256: h_nc,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_negative_control",
          counterexample_summary: "sat: secret branch",
          timestamp_utc: "2026-12-01T12:00:00Z",
        },
      },
    ],
    external_backend_probes: [
      {
        evidence_level: L2,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: true,
        target_symbol: "sf_ct_select_u64",
        solver_name: "cbmc",
        axioms_audit: "",
        receipt: tool_unavailable_receipt(
          "EXT-CBMC",
          Cbmc,
          p_c,
          h_c,
          "c_bounded_model_check",
          "cbmc absent",
          "2026-12-01T12:00:00Z",
        ),
      },
    ],
  }

  let json = bundle.to_canonical_json()
  assert_true(json.contains("\"all_gates_passed\": false"))
  assert_true(json.contains("\"core_gates_passed\": true"))
  assert_true(json.contains("\"shipped_symbols_covered\": []"))
  assert_true(json.contains("\"tool_versions\": {"))
  assert_true(json.contains("\"manifest_sha256\": \"\{m_sha}\""))
  assert_true(json.contains("\"status\":\"disproved\""))
  assert_true(json.contains("\"raw_status\":\"refuted\""))
  assert_true(json.contains("\"status\":\"tool-error\""))
  assert_true(json.contains("\"raw_status\":\"tool_unavailable\""))

  let summary = match verify_receipt_bundle_with_hashes(json, resolver) {
    Ok(s) => s
    Err(e) => fail("expected B6.4 bundle to verify cleanly, got: \{e}")
  }
  assert_eq(summary.all_gates_passed, false)
  assert_eq(summary.external_unavailable, 1)

  // Dishonest `"all_gates_passed": true` while external_unavailable > 0 MUST be rejected!
  let forged_all_true = json.replace(
    old="\"all_gates_passed\": false",
    new="\"all_gates_passed\": true",
  )
  assert_true(verify_receipt_bundle_with_hashes(forged_all_true, resolver) is Err(_))

  // 07 M9: Setting a positive proof's status to `"unknown"` fails closed as non-proved
  let m9_unknown = json.replace(
    old="\"status\":\"proved\"",
    new="\"status\":\"unknown\"",
  )
  match verify_receipt_bundle_with_hashes(m9_unknown, resolver) {
    Ok(_) => fail("07 M9: positive proof with status=unknown MUST be rejected")
    Err(msg) => assert_true(!msg.contains("unknown receipt status"))
  }

  // Manifest SHA-256 verification catches mismatched manifest digest
  assert_true(verify_receipt_manifest_sha256(json, m_sha) is Ok(_))
  assert_true(
    verify_receipt_manifest_sha256(json, sha256_utf8_hex("wrong-manifest")) is Err(_),
  )

  // Semver extraction for 07 M10 tool-version binding
  assert_eq(
    extract_semver_token("Lean (version 4.35.0, aarch64-unknown-linux-gnu, Release)"),
    "4.35.0",
  )
  assert_eq(
    extract_semver_token("Lean (version 0.0.1, fake-arch)"),
    "0.0.1",
  )

  // ToolPaths::default never hardcodes /mnt/ai-scratch
  assert_true(!ToolPaths::default().work_dir.contains("/mnt/ai-scratch"))
}
