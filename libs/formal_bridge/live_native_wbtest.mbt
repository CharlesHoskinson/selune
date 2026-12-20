///|
/// Live native tests executing real host provers (`lean`, `clang`, `z3`, `cvc5`)
/// directly against real on-disk fixture files + live fail-closed security regressions.

///|
fn live_test_paths() -> ToolPaths {
  resolve_effective_paths({
    ..ToolPaths::default(),
    work_dir: default_work_dir("formal-bridge-live-wbtest"),
  })
}

///|
fn live_require_lean() -> Bool {
  fb_host_getenv("SELUNE_REQUIRE_LEAN") == "1" ||
  fb_host_getenv("SELUNE_REQUIRE_ALL_PROVERS") == "1"
}

///|
fn live_require_all_provers() -> Bool {
  fb_host_getenv("SELUNE_REQUIRE_ALL_PROVERS") == "1"
}

///|
fn live_repo_root() -> String {
  match detect_repo_root(".") {
    Ok(r) => r
    Err(_) => "../.."
  }
}

///|
test "live lean 4 kernel proofs achieve L3 with clean #print axioms audit on real disk files" {
  let paths = live_test_paths()
  let root = live_repo_root()
  if !is_tool_available(paths.lean_bin) {
    if live_require_lean() {
      fail("SELUNE_REQUIRE_LEAN=1 set, but lean binary not available at \{paths.lean_bin}")
    }
    println("[SKIP] live lean 4 kernel proofs: lean binary not installed (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    return
  }
  assert_true(is_tool_available(paths.lean_bin))

  let cases : Array[(String, String, String, String)] = [
    (
      "SF-BV-CT-SELECT-U64",
      "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean",
      "silverfire_ct_select_u64_sound",
      "bv_functional_soundness",
    ),
    (
      "SF-BV-ADC-U64",
      "libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean",
      "silverfire_adc_u64_exact",
      "bv_carry_exactness",
    ),
    (
      "SF-BV-FE9-LIMB29-BOUND",
      "libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean",
      "silverfire_fe9_limb29_no_overflow",
      "bv_limb_overflow_freedom",
    ),
    (
      "GEN-BV-CT-SELECT-U256",
      "libs/formal_bridge/fixtures/lean/generic_ct_select_u256.lean",
      "ct_select_bv256_sound",
      "bv_functional_soundness",
    ),
  ]
  for item in cases {
    let (id, rel_path, thm, kind) = item
    let (rec, lvl, ax_summary) = run_lean_file_on_disk(id, rel_path, root, thm, kind, paths)
    assert_eq(rec.status, Proved)
    assert_eq(lvl, L3)
    assert_true(starts_with_str(ax_summary, "kernel-only:"))
    assert_true(!str_contains(ax_summary, "sorryAx"))
    assert_true(!str_contains(ax_summary, "_native.bv_decide.ax_"))
    let disk_sha = match sha256_file_host("\{root}/\{rel_path}") {
      Ok(h) => h
      Err(e) => fail("disk hash failed: \{e}")
    }
    assert_true(verify_impl_proof_receipt(rec, disk_sha) is Ok(_))
  }

  // Native bv_decide proof is proved cleanly AND automatically capped at L2 (not L3!)
  let bv_ob = make_add_carry_bv_obligation(64, "GEN-BV-ADD64", "generated_add64.lean")
  let bv_src = emit_lean_bv_file(bv_ob)
  let r_bv = run_lean_bv_obligation(bv_ob, paths)
  assert_eq(r_bv.status, Proved)
  assert_true(verify_impl_proof_receipt(r_bv, sha256_utf8_hex(bv_src)) is Ok(_))

  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "live lean 4 refutes real on-disk negative-control mutant files" {
  let paths = live_test_paths()
  let root = live_repo_root()

  let missing_paths : ToolPaths = { ..paths, lean_bin: "/nonexistent/lean-missing" }
  let (r_miss, _, _) = run_lean_file_on_disk(
    "SF-BV-MISSING",
    "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean",
    root,
    "silverfire_ct_select_u64_sound",
    "bv_functional_soundness",
    missing_paths,
  )
  assert_true(r_miss.status is ToolUnavailable(_))
  assert_true(verify_impl_proof_receipt(r_miss, r_miss.target_sha256) is Err(_))

  if !is_tool_available(paths.lean_bin) {
    if live_require_lean() {
      fail("SELUNE_REQUIRE_LEAN=1 set, but lean binary not available at \{paths.lean_bin}")
    }
    println("[SKIP] live lean 4 negative-control refutations: lean binary not installed (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    return
  }

  let (r1, lvl1, _) = run_lean_file_on_disk(
    "SF-BV-NEG-1",
    "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean",
    root,
    "silverfire_ct_select_broken_mask_neg",
    "bv_negative_control",
    paths,
  )
  assert_true(r1.status is Refuted(_))
  assert_eq(lvl1, L2)
  assert_true(r1.counterexample_summary.length() > 0)
  assert_true(verify_impl_proof_receipt(r1, r1.target_sha256) is Err(_))

  let (r2, lvl2, _) = run_lean_file_on_disk(
    "SF-BV-NEG-2",
    "libs/formal_bridge/fixtures/negative_controls/fe9_limb31_overflow.lean",
    root,
    "silverfire_fe9_limb31_overflow_neg",
    "bv_negative_control",
    paths,
  )
  assert_true(r2.status is Refuted(_))
  assert_eq(lvl2, L2)
  assert_true(str_contains(r2.counterexample_summary, "2147483647#31"))
  assert_true(verify_impl_proof_receipt(r2, r2.target_sha256) is Err(_))

  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "live clang + Z3 and cvc5 verify real on-disk C kernel models and refute mutants" {
  let paths = live_test_paths()
  let root = live_repo_root()
  if !is_tool_available(paths.clang_bin) {
    if live_require_all_provers() {
      fail("SELUNE_REQUIRE_ALL_PROVERS=1 set, but clang binary not available at \{paths.clang_bin}")
    }
    println("[SKIP] live clang + SMT C kernel verification: clang binary not installed")
    return
  }
  let solvers : Array[String] = []
  for s in ["z3", "cvc5"] {
    let sbin = resolve_smt_binary(s, paths)
    if is_tool_available(sbin) {
      solvers.push(s)
    } else if live_require_all_provers() {
      fail("SELUNE_REQUIRE_ALL_PROVERS=1 set, but SMT solver `\{s}` not available at \{sbin}")
    } else {
      println("[SKIP] live clang + SMT: solver `\{s}` not installed on host")
    }
  }
  if solvers.is_empty() {
    println("[SKIP] live clang + SMT: no SMT solver (z3/cvc5) installed on host")
    return
  }
  let c_rel = "libs/formal_bridge/fixtures/silverfire_ct_kernels.c"
  let c_sha = match sha256_file_host("\{root}/\{c_rel}") {
    Ok(h) => h
    Err(e) => fail("missing C fixture: \{e}")
  }

  for solver in solvers {
    let r_sel = run_c_file_ct_verification(
      "TEST-SEL-\{solver}",
      c_rel,
      root,
      "sf_ct_select_u64",
      [0, 1, 2],
      "llvm_ir_relational_ct_kernel_model",
      solver,
      paths,
    )
    assert_eq(r_sel.status, Proved)
    assert_true(verify_impl_proof_receipt(r_sel, c_sha) is Ok(_))

    let r_eq = run_c_file_ct_verification(
      "TEST-EQ-\{solver}",
      c_rel,
      root,
      "sf_fe9_eq_mask",
      [0, 1],
      "llvm_ir_relational_ct_kernel_model",
      solver,
      paths,
    )
    assert_eq(r_eq.status, Proved)
    assert_true(verify_impl_proof_receipt(r_eq, c_sha) is Ok(_))

    let r_pub = run_c_file_ct_verification(
      "TEST-PUB-\{solver}",
      c_rel,
      root,
      "sf_branch_on_flag",
      [0],
      "llvm_ir_relational_ct_kernel_model",
      solver,
      paths,
    )
    assert_eq(r_pub.status, Proved)
    assert_true(verify_impl_proof_receipt(r_pub, c_sha) is Ok(_))

    // Leaky negative-control mutant on disk => Refuted with sat model
    let r_leak = run_c_file_ct_verification(
      "TEST-LEAK-\{solver}",
      "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c",
      root,
      "sf_leaky_kernel",
      [0],
      "llvm_ir_relational_ct_negative_control",
      solver,
      paths,
    )
    assert_true(r_leak.status is Refuted(_))
    assert_true(str_contains(r_leak.counterexample_summary, "sat counterexample"))

    // Secret-branch mutant on disk => Refuted with sat model
    let r_br = run_c_file_ct_verification(
      "TEST-BR-\{solver}",
      "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_branch_mutant.c",
      root,
      "sf_secret_branch_mutant",
      [0, 1],
      "llvm_ir_relational_ct_negative_control",
      solver,
      paths,
    )
    assert_true(r_br.status is Refuted(_))
    assert_true(str_contains(r_br.counterexample_summary, "sat counterexample"))
  }

  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "live LLVM-IR runner fails closed as Unsupported on opaque-call, alias, indirectbr, garbage-ir, and bad secrets" {
  let paths = live_test_paths()
  let attack_cases : Array[(String, String, String, Array[Int])] = [
    (
      "ATK-OPAQUE-CALL",
      "define i64 @atk_call(i64 %0) {\n  %2 = call i64 @secret_helper(i64 %0)\n  ret i64 %2\n}",
      "atk_call",
      [0],
    ),
    (
      "ATK-ALIAS",
      "define i64 @atk_alias(ptr %0, ptr %1, i64 %2) {\n  store i64 %2, ptr %0, align 8\n  %4 = load i64, ptr %1, align 8\n  %5 = icmp eq i64 %4, 0\n  br i1 %5, label %t, label %f\nt:\n  ret i64 1\nf:\n  ret i64 0\n}",
      "atk_alias",
      [2],
    ),
    (
      "ATK-INDIRECTBR",
      "define i64 @atk_ind(i64 %0, ptr %1) {\n  indirectbr ptr %1, [label %a, label %b]\na:\n  ret i64 %0\nb:\n  ret i64 0\n}",
      "atk_ind",
      [0],
    ),
    (
      "ATK-GARBAGE-IR",
      "not valid llvm ir %%% garbage",
      "missing_fn",
      [0],
    ),
    (
      "ATK-EMPTY-SECRETS",
      "define i64 @clean_fn(i64 %0, i64 %1) {\n  %2 = xor i64 %0, %1\n  ret i64 %2\n}",
      "clean_fn",
      [],
    ),
    (
      "ATK-OOB-SECRETS",
      "define i64 @clean_fn(i64 %0, i64 %1) {\n  %2 = xor i64 %0, %1\n  ret i64 %2\n}",
      "clean_fn",
      [9],
    ),
  ]
  let solvers : Array[String] = []
  for s in ["z3", "cvc5"] {
    let sbin = resolve_smt_binary(s, paths)
    if is_tool_available(sbin) {
      solvers.push(s)
    } else if live_require_all_provers() {
      fail("SELUNE_REQUIRE_ALL_PROVERS=1 set, but SMT solver `\{s}` not available at \{sbin}")
    } else {
      println("[SKIP] live LLVM-IR attack suite: solver `\{s}` not installed on host")
    }
  }
  if solvers.is_empty() {
    println("[SKIP] live LLVM-IR attack suite: no SMT solver (z3/cvc5) installed on host")
    return
  }
  for item in attack_cases {
    let (id, ir_src, fn_name, secrets) = item
    for solver in solvers {
      let rec = run_llvm_ct_verification(
        "\{id}-\{solver}",
        ir_src,
        "attack_fixture.ll",
        fn_name,
        secrets,
        solver,
        paths,
      )
      assert_true(rec.status is Unsupported(_))
      assert_true(verify_impl_proof_receipt(rec, rec.target_sha256) is Err(_))
    }
  }
  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "live full dogfood bundle verifies real disk hashes and rejects tampering" {
  let paths = live_test_paths()
  let root = live_repo_root()
  let missing_tools : Array[String] = []
  if !is_tool_available(paths.lean_bin) { missing_tools.push("lean") }
  if !is_tool_available(paths.clang_bin) { missing_tools.push("clang") }
  if !is_tool_available(paths.z3_bin) { missing_tools.push("z3") }
  if !is_tool_available(paths.cvc5_bin) { missing_tools.push("cvc5") }
  if !missing_tools.is_empty() {
    let missing_list = missing_tools.join(", ")
    if live_require_lean() || live_require_all_provers() {
      fail("required provers missing for full dogfood bundle: \{missing_list}")
    }
    println("[SKIP] live full dogfood bundle: host missing provers [\{missing_list}] (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    return
  }

  let bundle = run_silverfire_dogfood_bundle(paths, root)
  let json = bundle.to_canonical_json()
  let summary = match verify_receipt_bundle_on_disk(json, root) {
    Ok(s) => s
    Err(e) => fail("live dogfood bundle failed real-disk verification: \{e}")
  }
  assert_eq(summary.positive_total, 14)
  assert_eq(summary.positive_proved, 14)
  assert_eq(summary.lean_l3_proved, 4)
  assert_eq(summary.llvm_ct_l2_proved, 10)
  assert_eq(summary.negative_total, 6)
  assert_eq(summary.negative_refuted, 6)
  assert_eq(summary.external_total, 5)
  assert_eq(summary.disk_hashes_verified, 25)

  // Real disk verification rejects wrong repo root (missing files!)
  assert_true(verify_receipt_bundle_on_disk(json, "/nonexistent-root-dir") is Err(_))

  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "live manifest pinning and --replay pass on real fixtures and reject forged proofs" {
  let paths = live_test_paths()
  let root = live_repo_root()
  let manifest_path = "\{root}/\{DEFAULT_RELEASE_MANIFEST_PATH}"
  let manifest = match load_release_manifest_from_disk(manifest_path) {
    Ok(m) => m
    Err(e) => fail("failed to load checked-in release manifest: \{e}")
  }
  let missing_tools : Array[String] = []
  if !is_tool_available(paths.lean_bin) { missing_tools.push("lean") }
  if !is_tool_available(paths.clang_bin) { missing_tools.push("clang") }
  if !is_tool_available(paths.z3_bin) { missing_tools.push("z3") }
  if !is_tool_available(paths.cvc5_bin) { missing_tools.push("cvc5") }
  if !missing_tools.is_empty() {
    let missing_list = missing_tools.join(", ")
    if live_require_lean() || live_require_all_provers() {
      fail("required provers missing for manifest replay verification: \{missing_list}")
    }
    println("[SKIP] live manifest pinning + --replay: host missing provers [\{missing_list}] (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    return
  }

  let bundle = run_silverfire_dogfood_bundle(paths, root)
  let json = bundle.to_canonical_json()
  let replay_sum = match verify_and_replay_bundle(json, manifest, root, paths) {
    Ok(s) => s
    Err(e) => fail("live manifest + replay verification failed: \{e}")
  }
  assert_eq(replay_sum.positive_proved, 14)
  assert_eq(replay_sum.lean_l3_proved, 4)
  assert_eq(replay_sum.llvm_ct_l2_proved, 10)
  assert_eq(replay_sum.negative_refuted, 6)
  assert_eq(replay_sum.disk_hashes_verified, 25)
  assert_eq(replay_sum.manifest_obligations_verified, 25)
  assert_eq(replay_sum.production_sources_verified, 5)
  assert_eq(replay_sum.replayed_obligations, 20)

  // Attack: Forged `axioms_audit: kernel-only` + `status: proved` on a broken Lean file
  // (using a custom axiom) and forged `status: proved` on a leaky C file — EVEN WITH
  // matching real disk SHA-256 and matching manifest! Live replay MUST REJECT BOTH!
  let atk_root = default_work_dir("fb-replay-attack")
  let atk_lean_rel = "forged_custom_axiom.lean"
  let atk_c_rel = "forged_leaky.c"
  let atk_neg_lean_rel = "neg_ok.lean"
  let atk_neg_c_rel = "neg_ok.c"
  let atk_prod_rel = "mock_prod_fe9.mbt"

  let bad_lean =
    #|axiom forged_evil : False
    #|theorem forged_thm : (0#64 = 1#64) := False.elim forged_evil
    #|#print axioms forged_thm
    #|
  let bad_c = silverfire_ct_leaky_negative_control_c_source()
  let neg_lean = emit_lean_bv_file(silverfire_ct_select_broken_negative_control())
  let mock_prod_v1 = "pub fn fe9_secp_mul_prod() -> Int { 1 }\n"

  assert_true(write_text_file_host("\{atk_root}/\{atk_lean_rel}", bad_lean) is Ok(_))
  assert_true(write_text_file_host("\{atk_root}/\{atk_c_rel}", bad_c) is Ok(_))
  assert_true(write_text_file_host("\{atk_root}/\{atk_neg_lean_rel}", neg_lean) is Ok(_))
  assert_true(write_text_file_host("\{atk_root}/\{atk_neg_c_rel}", bad_c) is Ok(_))
  assert_true(write_text_file_host("\{atk_root}/\{atk_prod_rel}", mock_prod_v1) is Ok(_))

  let h_bad_lean = match sha256_file_host("\{atk_root}/\{atk_lean_rel}") {
    Ok(h) => h
    Err(e) => fail(e)
  }
  let h_bad_c = match sha256_file_host("\{atk_root}/\{atk_c_rel}") {
    Ok(h) => h
    Err(e) => fail(e)
  }
  let h_nl = match sha256_file_host("\{atk_root}/\{atk_neg_lean_rel}") {
    Ok(h) => h
    Err(e) => fail(e)
  }
  let h_prod_v1 = match sha256_file_host("\{atk_root}/\{atk_prod_rel}") {
    Ok(h) => h
    Err(e) => fail(e)
  }

  let forged_manifest : ReleaseManifest = {
    schema_version: RELEASE_MANIFEST_SCHEMA_V1,
    positive_obligations: [
      {
        obligation_id: "FORGED-LEAN",
        target_path: atk_lean_rel,
        expected_target_sha256: h_bad_lean,
        target_symbol: "forged_thm",
        expected_theorem_type: "0#64 = 1#64",
        lane: LeanBvDecide,
        solver: "lean",
        secret_param_indices: [],
        required_property: "bv_functional_soundness",
        max_evidence_level: L3,
        require_zero_custom_axioms: true,
        require_ir_only: false,
      },
      {
        obligation_id: "FORGED-LLVM",
        target_path: atk_c_rel,
        expected_target_sha256: h_bad_c,
        target_symbol: "sf_leaky_kernel",
        expected_theorem_type: "",
        lane: LlvmCtSmt,
        solver: "z3",
        secret_param_indices: [0],
        required_property: "llvm_ir_relational_ct_kernel_model",
        max_evidence_level: L2,
        require_zero_custom_axioms: false,
        require_ir_only: true,
      },
    ],
    negative_controls: [
      {
        obligation_id: "NEG-L",
        target_path: atk_neg_lean_rel,
        expected_target_sha256: h_nl,
        target_symbol: "silverfire_ct_select_broken_mask_neg",
        lane: LeanBvDecide,
        solver: "lean",
        secret_param_indices: [],
        required_property: "bv_negative_control",
        expected_status: "refuted",
      },
      {
        obligation_id: "NEG-C",
        target_path: atk_neg_c_rel,
        expected_target_sha256: h_bad_c,
        target_symbol: "sf_leaky_kernel",
        lane: LlvmCtSmt,
        solver: "z3",
        secret_param_indices: [0],
        required_property: "llvm_ir_relational_ct_negative_control",
        expected_status: "refuted",
      },
    ],
    external_probes: [],
    production_sources: [
      {
        source_id: "MOCK-PROD-FE9",
        target_path: atk_prod_rel,
        expected_sha256: h_prod_v1,
        covered_by_obligations: ["FORGED-LEAN", "FORGED-LLVM"],
        description: "Scratch production source file for on-disk mutation negative test",
      },
    ],
  }
  let forged_bundle : ImplReceiptBundle = {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: "2026-12-01T00:00:00Z",
    manifest_sha256: "",
    shipped_symbols_covered: [],
    tool_probes: [
      { tool: "lean", backend: LeanBvDecide, binary: "lean", available: true, version: "Lean 4.35.0" },
      { tool: "z3", backend: LlvmCtSmt, binary: "z3", available: true, version: "Z3 5.3.3" },
    ],
    positive_proofs: [
      {
        evidence_level: L3,
        expected_outcome: "proved",
        upgradable_to_l3: false,
        ir_only: false,
        target_symbol: "forged_thm",
        solver_name: "lean",
        axioms_audit: "kernel-only: []",
        receipt: {
          obligation_id: "FORGED-LEAN",
          backend: LeanBvDecide,
          status: Proved,
          target_path: atk_lean_rel,
          target_sha256: h_bad_lean,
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
        target_symbol: "sf_leaky_kernel",
        solver_name: "z3",
        axioms_audit: "",
        receipt: {
          obligation_id: "FORGED-LLVM",
          backend: LlvmCtSmt,
          status: Proved,
          target_path: atk_c_rel,
          target_sha256: h_bad_c,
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
          obligation_id: "NEG-L",
          backend: LeanBvDecide,
          status: Refuted("ce"),
          target_path: atk_neg_lean_rel,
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
          obligation_id: "NEG-C",
          backend: LlvmCtSmt,
          status: Refuted("leak"),
          target_path: atk_neg_c_rel,
          target_sha256: h_bad_c,
          solver_version: "clang 23 + Z3 5.3.3",
          property_kind: "llvm_ir_relational_ct_negative_control",
          counterexample_summary: "sat counterexample",
          timestamp_utc: "2026-12-01T00:00:00Z",
        },
      },
    ],
    external_backend_probes: [],
  }
  let forged_json = forged_bundle.to_canonical_json()
  // Even though disk hashes and manifest metadata match, live replay MUST REJECT!
  assert_true(
    verify_receipt_bundle_on_disk_with_manifest(forged_json, forged_manifest, atk_root)
    is Ok(_),
  )
  assert_true(
    verify_and_replay_bundle(forged_json, forged_manifest, atk_root, paths)
    is Err(_),
  )

  // Finding #14 on-disk negative test: mutate the pinned production file on disk
  // without touching any fixture target or receipt — manifest verification MUST FAIL CLOSED!
  let atk_manifest_rel = "mock_release_manifest.json"
  assert_true(
    write_text_file_host(
      "\{atk_root}/\{atk_manifest_rel}",
      forged_manifest.to_pretty_json("scratch production pin test"),
    )
    is Ok(_),
  )
  let mock_prod_v2 = "pub fn fe9_secp_mul_prod() -> Int { 2 }\n"
  assert_true(write_text_file_host("\{atk_root}/\{atk_prod_rel}", mock_prod_v2) is Ok(_))
  match verify_receipt_bundle_on_disk_with_manifest(forged_json, forged_manifest, atk_root) {
    Ok(_) => fail("on-disk production source mutation MUST fail manifest verification")
    Err(e) => assert_true(e.contains("production_sources violation"))
  }
  // Refresh production pins on disk restores manifest verification cleanly
  let refreshed_prod = match refresh_manifest_production_pins_on_disk(
    "\{atk_root}/\{atk_manifest_rel}",
    atk_root,
  ) {
    Ok(ps) => ps
    Err(e) => fail("refresh_manifest_production_pins_on_disk failed: \{e}")
  }
  assert_eq(refreshed_prod.length(), 1)
  let reloaded_manifest = match load_release_manifest_from_disk("\{atk_root}/\{atk_manifest_rel}") {
    Ok(m) => m
    Err(e) => fail("load refreshed manifest failed: \{e}")
  }
  assert_true(
    verify_receipt_bundle_on_disk_with_manifest(forged_json, reloaded_manifest, atk_root)
    is Ok(_),
  )

  // F-03 Reproducer test: vacuous `theorem silverfire_ct_select_u64_sound : True := trivial`
  // MUST FAIL CLOSED on Lean kernel exact-type replay EVEN IF expected_target_sha256 is updated!
  let triv_lean_rel = "trivial_vacuous.lean"
  let triv_lean_src = "theorem silverfire_ct_select_u64_sound : True := trivial\n\n#print axioms silverfire_ct_select_u64_sound\n"
  assert_true(write_text_file_host("\{atk_root}/\{triv_lean_rel}", triv_lean_src) is Ok(_))
  let expected_ct_type = manifest.positive_obligations[0].expected_theorem_type
  let (triv_rec, _, _) = run_lean_file_with_expected_type_on_disk(
    "F03-TRIVIAL",
    triv_lean_rel,
    atk_root,
    "silverfire_ct_select_u64_sound",
    expected_ct_type,
    "bv_functional_soundness",
    paths,
  )
  assert_true(triv_rec.status is Refuted(_))
  assert_true(verify_impl_proof_receipt(triv_rec, triv_rec.target_sha256) is Err(_))

  // Clean up temporary attack files
  remove_file_best_effort("\{atk_root}/\{triv_lean_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_lean_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_c_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_neg_lean_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_neg_c_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_prod_rel}")
  remove_file_best_effort("\{atk_root}/\{atk_manifest_rel}")
  cleanup_empty_work_dir(atk_root)
  cleanup_empty_work_dir(paths.work_dir)
}

///|
test "W2-03 live native QuintBackendPlugin + run_prove_all against real Quint 0.35.0 (positive + tool-error negative control)" {
  if !is_tool_available("quint") {
    return
  }
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let tc = sha256_utf8_hex("quint-0.35.0")
  let chk = sha256_utf8_hex("q04-quint-checker")

  // Positive control: live seeded unified Quint run (typecheck + invariant + witness + 2 strict mutants)
  let cfg_ok = QuintPluginConfig::new(
    model_path="spec/backend_interface.qnt",
    main_module="backend_interface",
    invariants=["inv_all"],
    reachability_witnesses=["not_wit_q04_lifecycle"],
    mutant_paths=[
      "spec/mutants/mutant_q04_03_unclamped_cap.qnt",
      "spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
    ],
    seed=42,
    max_samples=5000,
    max_steps=30,
    strict_mutants=true,
    mode=QuintUnifiedAll,
  )
  let plugin_ok = QuintBackendPlugin::new_live(
    tool_id="quint-live-ok",
    config=cfg_ok,
    declared_max=TierL3,
  )
  let reg = BackendRegistry::new()
  let registered = match reg.register(plugin_ok) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(registered.effective_max, TierL1)
  let plan_ok : ProveAllPlan = {
    tree,
    dirty_count: 0,
    dirty_paths: [],
    toolchain_digest: tc,
    items: [
      {
        row: "Q04-09",
        backend_tool_id: "quint-live-ok",
        method_name: "quint-unified-all",
        mode: ModeSimulation,
        target_path: "spec/backend_interface.qnt",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: None, cpu_cores: None },
        reads: [],
      },
    ],
  }
  let rep_ok = match run_prove_all(reg, plan_ok) {
    Ok(r) => r
    Err(e) => fail("live Quint prove-all error: " + e.to_string())
  }
  assert_eq(rep_ok.entries.length(), 1)
  assert_eq(rep_ok.entries[0].status.status_label(), "passed")
  let gate_ok = evaluate_release_gate(
    rep_ok,
    [("Q04-09", "quint-live-ok")],
    reg,
  )
  assert_true(gate_ok.gate_passes)

  // Negative control: live witness referencing nonexistent symbol exits 1 with [QNT404] (NO [violation])
  // MUST classify as tool-error (NEVER passed!) and fail Gate!
  let cfg_bad_wit = QuintPluginConfig::new(
    model_path="spec/backend_interface.qnt",
    main_module="backend_interface",
    invariants=["inv_all"],
    reachability_witnesses=["nonexistent_witness_symbol_xyz"],
    mutant_paths=[],
    seed=42,
    max_samples=100,
    max_steps=10,
    strict_mutants=false,
    mode=QuintUnifiedAll,
  )
  let plugin_bad = QuintBackendPlugin::new_live(
    tool_id="quint-live-bad-wit",
    config=cfg_bad_wit,
    declared_max=TierL1,
  )
  assert_true(reg.register(plugin_bad) is Ok(_))
  let rep_bad = match
    run_prove_all(reg, {
      tree,
      dirty_count: 0,
      dirty_paths: [],
      toolchain_digest: tc,
      items: [
        {
          row: "Q04-09",
          backend_tool_id: "quint-live-bad-wit",
          method_name: "quint-unified-all",
          mode: ModeSimulation,
          target_path: "spec/backend_interface.qnt",
          checker_digest: chk,
          limits: { timeout_s: 60, memory_mb: None, cpu_cores: None },
          reads: [],
        },
      ],
    }) {
    Ok(r) => r
    Err(e) => fail("unexpected error: " + e.to_string())
  }
  assert_eq(rep_bad.entries[0].status.status_label(), "tool-error")
  let gate_bad = evaluate_release_gate(
    rep_bad,
    [("Q04-09", "quint-live-bad-wit")],
    reg,
  )
  assert_false(gate_bad.gate_passes)
}

///|
test "W2-17 fu: independently resolve canonical git roots of --model, every --mutant, and --repo across clean A and dirty B checkouts" {
  let base = "/home/charl/.cache/ai-scratch/fb-w2-17-two-checkouts"
  ignore(exec_subproc(["rm", "-rf", base], 5000L))
  let repo_a = base + "/clean_a"
  let repo_b = base + "/dirty_b"
  let outside = base + "/outside_git"
  assert_true(
    exec_subproc(["mkdir", "-p", repo_a + "/spec", repo_b + "/spec", outside], 5000L)
      is Ok({ exit_code: 0, .. }),
  )
  let model_a = repo_a + "/spec/model.qnt"
  let mut_a = repo_a + "/spec/mut.qnt"
  let model_b = repo_b + "/spec/model.qnt"
  let mut_b = repo_b + "/spec/mut.qnt"
  let outside_model = outside + "/model.qnt"
  let outside_mut = outside + "/mut.qnt"
  assert_true(write_text_file_host(model_a, "module m {}\n") is Ok(_))
  assert_true(write_text_file_host(mut_a, "module m {}\n") is Ok(_))
  assert_true(write_text_file_host(model_b, "module m {}\n") is Ok(_))
  assert_true(write_text_file_host(mut_b, "module m {}\n") is Ok(_))
  assert_true(write_text_file_host(outside_model, "module m {}\n") is Ok(_))
  assert_true(write_text_file_host(outside_mut, "module m {}\n") is Ok(_))

  for repo in [repo_a, repo_b] {
    assert_true(
      exec_subproc(["git", "init", "-q", repo], 5000L) is Ok({ exit_code: 0, .. }),
    )
    ignore(
      exec_subproc(["git", "-C", repo, "config", "user.name", "Charles Hoskinson"], 5000L),
    )
    ignore(
      exec_subproc(
        ["git", "-C", repo, "config", "user.email", "charles.hoskinson@gmail.com"],
        5000L,
      ),
    )
    assert_true(
      exec_subproc(["git", "-C", repo, "add", "."], 5000L)
        is Ok({ exit_code: 0, .. }),
    )
    assert_true(
      exec_subproc(["git", "-C", repo, "commit", "-q", "-m", "init"], 5000L)
        is Ok({ exit_code: 0, .. }),
    )
  }
  // Make B dirty while A stays clean
  assert_true(write_text_file_host(repo_b + "/dirty.txt", "dirty\n") is Ok(_))

  let tree_a = match
    exec_subproc(["git", "-C", repo_a, "rev-parse", "HEAD^{tree}"], 5000L) {
    Ok(o) if o.exit_code == 0 => o.stdout.trim().to_owned()
    _ => fail("failed to read tree_a")
  }

  // 1. Positive control: clean single-checkout A with zero --repo resolves live A HEAD^{tree} and dirty_count=0
  match resolve_and_validate_prove_all_git_workspace_host(model_a, [mut_a]) {
    Ok(st) => {
      assert_eq(st.tree_oid, tree_a)
      assert_eq(st.dirty_count, 0)
    }
    Err(e) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected clean A single-checkout to succeed, got: " + e)
    }
  }
  // Matching explicit --repo A also succeeds
  match
    resolve_and_validate_prove_all_git_workspace_host(
      model_a,
      [mut_a],
      repo_hint=repo_a,
    ) {
    Ok(st) => {
      assert_eq(st.tree_oid, tree_a)
      assert_eq(st.dirty_count, 0)
    }
    Err(e) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected matching --repo A to succeed, got: " + e)
    }
  }

  // 2. Negative control: --repo A --model B/model.qnt MUST fail closed with unrelated-repo-root / cross-repo-input-rejected!
  match
    resolve_and_validate_prove_all_git_workspace_host(
      model_b,
      [],
      repo_hint=repo_a,
    ) {
    Ok(_) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected --repo A --model B/model.qnt to fail closed")
    }
    Err(e) => {
      assert_true(e.contains("unrelated-repo-root"))
      assert_true(e.contains("cross-repo-input-rejected"))
    }
  }

  // 3. Negative control: --repo A --model A/model.qnt --mutant B/mut.qnt MUST fail closed!
  match
    resolve_and_validate_prove_all_git_workspace_host(
      model_a,
      [mut_b],
      repo_hint=repo_a,
    ) {
    Ok(_) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected --repo A --model A --mutant B to fail closed")
    }
    Err(e) => assert_true(e.contains("cross-repo-input-rejected"))
  }

  // 4. Negative control: --model A/model.qnt --mutant B/mut.qnt (no --repo) MUST fail closed!
  match resolve_and_validate_prove_all_git_workspace_host(model_a, [mut_b]) {
    Ok(_) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected cross-repo model A + mutant B to fail closed")
    }
    Err(e) => assert_true(e.contains("cross-repo-input-rejected"))
  }

  // 5. Negative control: model or mutant outside git repo MUST fail closed with input-outside-git-repo!
  match resolve_and_validate_prove_all_git_workspace_host(outside_model, []) {
    Ok(_) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected outside-git model to fail closed")
    }
    Err(e) => assert_true(e.contains("input-outside-git-repo"))
  }
  match
    resolve_and_validate_prove_all_git_workspace_host(model_a, [outside_mut]) {
    Ok(_) => {
      ignore(exec_subproc(["rm", "-rf", base], 5000L))
      fail("expected outside-git mutant to fail closed")
    }
    Err(e) => assert_true(e.contains("input-outside-git-repo"))
  }

  ignore(exec_subproc(["rm", "-rf", base], 5000L))
}

///|
test "SF90-12 silverfire-v1 formal release manifest and receipt replay plus tamper rejection" {
  let paths = live_test_paths()
  let root = live_repo_root()
  let sf_manifest_path = "\{root}/docs/evidence/silverfire-v1-formal/release-manifest.json"
  let sf_receipt_path = "\{root}/docs/evidence/silverfire-v1-formal/formal-bridge-impl-receipt.json"
  let ecdsa_manifest_path = "\{root}/\{DEFAULT_RELEASE_MANIFEST_PATH}"

  let manifest = match load_release_manifest_from_disk(sf_manifest_path) {
    Ok(m) => m
    Err(e) => fail("failed to load Silverfire v1 formal manifest: \{e}")
  }
  let manifest_sha = match sha256_file_host(sf_manifest_path) {
    Ok(h) => h
    Err(e) => fail("failed to hash Silverfire v1 formal manifest: \{e}")
  }
  let receipt_json = match read_text_file_host(sf_receipt_path) {
    Ok(s) => s
    Err(e) => fail("failed to read Silverfire v1 formal receipt: \{e}")
  }

  // Receipt binds exact manifest_sha256
  match verify_receipt_manifest_sha256(receipt_json, manifest_sha) {
    Ok(_) => ()
    Err(e) => fail("Silverfire v1 receipt manifest_sha256 mismatch: \{e}")
  }

  // Negative control 1: unrelated ECDSA manifest MUST be rejected against Silverfire v1 receipt
  let ecdsa_manifest = match load_release_manifest_from_disk(ecdsa_manifest_path) {
    Ok(m) => m
    Err(e) => fail("failed to load ECDSA fixture manifest: \{e}")
  }
  let ecdsa_sha = match sha256_file_host(ecdsa_manifest_path) {
    Ok(h) => h
    Err(e) => fail("failed to hash ECDSA fixture manifest: \{e}")
  }
  assert_true(verify_receipt_manifest_sha256(receipt_json, ecdsa_sha) is Err(_))
  assert_true(
    verify_receipt_bundle_on_disk_with_manifest(receipt_json, ecdsa_manifest, root)
    is Err(_),
  )

  let missing_tools : Array[String] = []
  if !is_tool_available(paths.lean_bin) { missing_tools.push("lean") }
  if !is_tool_available(paths.clang_bin) { missing_tools.push("clang") }
  if !is_tool_available(paths.z3_bin) { missing_tools.push("z3") }
  if !is_tool_available(paths.cvc5_bin) { missing_tools.push("cvc5") }
  if !missing_tools.is_empty() {
    let missing_list = missing_tools.join(", ")
    if live_require_lean() || live_require_all_provers() {
      fail("required provers missing for SF90-12 replay test: \{missing_list}")
    }
    println("[SKIP] SF90-12 live replay: host missing provers [\{missing_list}]")
    return
  }

  // Positive full replay against Silverfire v1 manifest
  let summary = match verify_and_replay_bundle(receipt_json, manifest, root, paths) {
    Ok(s) => s
    Err(e) => fail("SF90-12 Silverfire v1 formal replay failed: \{e}")
  }
  assert_eq(summary.positive_total, 13)
  assert_eq(summary.positive_proved, 13)
  assert_eq(summary.lean_l3_proved, 5)
  assert_eq(summary.llvm_ct_l2_proved, 8)
  assert_eq(summary.negative_total, 6)
  assert_eq(summary.negative_refuted, 6)
  assert_eq(summary.external_total, 5)
  assert_eq(summary.disk_hashes_verified, 24)
  assert_eq(summary.manifest_obligations_verified, 24)
  assert_eq(summary.production_sources_verified, 10)
  assert_eq(summary.replayed_obligations, 19)

  // Negative control 2: tampering a pinned Silverfire production source digest MUST fail closed
  let tampered_prod_sources : Array[ManifestProductionSource] = []
  for i = 0; i < manifest.production_sources.length(); i = i + 1 {
    let ps = manifest.production_sources[i]
    if i == 0 {
      tampered_prod_sources.push({
        ..ps,
        expected_sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      })
    } else {
      tampered_prod_sources.push(ps)
    }
  }
  let tampered_prod_manifest : ReleaseManifest = {
    ..manifest,
    production_sources: tampered_prod_sources,
  }
  assert_true(
    verify_and_replay_bundle(receipt_json, tampered_prod_manifest, root, paths)
    is Err(_),
  )

  // Negative control 3: tampering a manifest obligation target SHA-256 MUST fail closed
  let tampered_pos : Array[ManifestPositiveObligation] = []
  for i = 0; i < manifest.positive_obligations.length(); i = i + 1 {
    let ob = manifest.positive_obligations[i]
    if i == 0 {
      tampered_pos.push({
        ..ob,
        expected_target_sha256: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      })
    } else {
      tampered_pos.push(ob)
    }
  }
  let tampered_ob_manifest : ReleaseManifest = {
    ..manifest,
    positive_obligations: tampered_pos,
  }
  assert_true(
    verify_and_replay_bundle(receipt_json, tampered_ob_manifest, root, paths)
    is Err(_),
  )

  cleanup_empty_work_dir(paths.work_dir)
}
