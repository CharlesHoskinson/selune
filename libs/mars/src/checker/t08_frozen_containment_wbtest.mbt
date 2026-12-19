///|
/// Whitebox positive & negative unit tests for T08 requirements:
/// - `Q14-12`, `Q14-13`: `--frozen` builds & release gate rejection
/// - `Q14-14`, `Q14-15`: freeze gate `silverfire_mt` & `silverfire_mt_web` receipts
/// - `Q14-19`, `Q14-20`: versioned `TrustCatalog` digest import & inline copy rejection
/// - `Q14-21`, `Q14-22`: per-row-case coverage & named-case-only proof credit
/// - `Q14-28`, `Q14-29`: `moon prove` Bool-lowering `tool-error` classification & containment

///|
fn t08_wb_hex64(ch : String) -> String {
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn t08_wb_tree40(ch : String) -> String {
  let sb = StringBuilder()
  for _ in 0..<40 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
test "T08 (Q14-12 & Q14-13): frozen build receipts, tampering rejection, and release gate enforcement" {
  let tc = "tc:sha256:" + t08_wb_hex64("a")
  let tree = t08_wb_tree40("b")
  let lock_h = t08_wb_hex64("c")
  let lock_mut = t08_wb_hex64("d")
  let moon_sha = t08_wb_hex64("e")

  let ok_mars = make_frozen_build_receipt(
    "hoskinson/agentic_mars",
    "libs/mars",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn", "."],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let ok_mt = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "native", ".",
      "cmd/selune_mcw", "cmd/sfmt_bench",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )

  // Round-trip JSON encode/decode verifies canonical SHA-256 sealing
  let encoded = encode_frozen_build_receipt_json(ok_mars)
  let decoded = match decode_frozen_build_receipt_json(encoded) {
    Ok(r) => r
    Err(e) => fail("unexpected decode failure: " + e)
  }
  assert_eq(decoded, ok_mars)

  // Tampered JSON bytes MUST fail decode closed
  let tampered = encoded.replace(old="\"exit_code\":0", new="\"exit_code\":1")
  assert_true(decode_frozen_build_receipt_json(tampered) is Err(_))

  // Q14-12 positive & Q14-13 negative control: all shipped packages pass --frozen
  let rel_ok = evaluate_release_frozen_builds(
    ["hoskinson/agentic_mars", "hoskinson/silverfire_mt"],
    [ok_mars, ok_mt],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_true(rel_ok.ok)
  assert_eq(rel_ok.verdict, Passed)
  assert_eq(rel_ok.accepted_packages.length(), 2)
  assert_true(rel_ok.rejected_packages.is_empty())
  assert_true(rel_ok.missing_packages.is_empty())

  // Q14-12 negative control: build omits --frozen and mutates lock state -> REJECTED
  let unfrozen_mutated = make_frozen_build_receipt(
    "hoskinson/agentic_mars",
    "libs/mars",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--deny-warn"],
    lock_h,
    lock_mut,
    1,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let rel_unfrozen = evaluate_release_frozen_builds(
    ["hoskinson/agentic_mars"],
    [unfrozen_mutated],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(rel_unfrozen.ok)
  assert_eq(rel_unfrozen.verdict, Failed)
  assert_eq(rel_unfrozen.rejected_packages.length(), 1)
  assert_true(rel_unfrozen.reasons.join(" ").contains("--frozen"))

  // Q14-13 acceptance: failed --frozen build rejected by release gate
  let failed_pkg = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    1,
    Failed,
    moon_binary_sha256=moon_sha,
  )
  let rel_fail = evaluate_release_frozen_builds(
    ["hoskinson/agentic_mars", "hoskinson/silverfire_mt"],
    [ok_mars, failed_pkg],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(rel_fail.ok)
  assert_eq(rel_fail.verdict, Failed)
  assert_eq(rel_fail.accepted_packages, ["hoskinson/agentic_mars"])
  assert_eq(rel_fail.rejected_packages.length(), 1)

  // Mismatched toolchain digest or NEEDS-RUN rejected
  let rel_wrong_tc = evaluate_release_frozen_builds(
    ["hoskinson/agentic_mars"],
    [ok_mars],
    "NEEDS-RUN",
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(rel_wrong_tc.ok)
}

///|
test "T08 (Q14-14 & Q14-15): freeze gate requires passing --frozen receipts for silverfire_mt and silverfire_mt_web" {
  let tc = "tc:sha256:" + t08_wb_hex64("1")
  let tree = t08_wb_tree40("2")
  let lock_h = t08_wb_hex64("3")
  let moon_sha = t08_wb_hex64("4")

  let mt_pass = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "native", ".",
      "cmd/selune_mcw", "cmd/sfmt_bench",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let web_pass = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "wasm-gc", ".",
      "wasm_export",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
    extra_command_argvs=[
      [
        "moon", "build", "--frozen", "--deny-warn", "--target", "js", ".",
        "js_export",
      ],
    ],
  )

  // Positive: both silverfire_mt and silverfire_mt_web carry passing --frozen build receipts
  let fg_ok = evaluate_freeze_gate_mt_prereqs(
    [mt_pass, web_pass],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_true(fg_ok.ok)
  assert_eq(fg_ok.verdict, Passed)
  assert_eq(fg_ok.silverfire_mt_verdict, Passed)
  assert_eq(fg_ok.silverfire_mt_web_verdict, Passed)

  // Q14-14 negative control: missing silverfire_mt receipt -> blocks freeze
  let fg_no_mt = evaluate_freeze_gate_mt_prereqs(
    [web_pass],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_no_mt.ok)
  assert_eq(fg_no_mt.silverfire_mt_verdict, Failed)
  assert_eq(fg_no_mt.silverfire_mt_web_verdict, Passed)

  // Q14-14 negative control: silverfire_mt carrying `unknown` -> blocks freeze
  let mt_unknown = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    Unknown,
    moon_binary_sha256=moon_sha,
  )
  let fg_mt_unk = evaluate_freeze_gate_mt_prereqs(
    [mt_unknown, web_pass],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_mt_unk.ok)
  assert_eq(fg_mt_unk.silverfire_mt_verdict, Failed)

  // Q14-15 negative control: missing silverfire_mt_web receipt -> blocks freeze
  let fg_no_web = evaluate_freeze_gate_mt_prereqs(
    [mt_pass],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_no_web.ok)
  assert_eq(fg_no_web.silverfire_mt_verdict, Passed)
  assert_eq(fg_no_web.silverfire_mt_web_verdict, Failed)

  // Q14-15 negative control: silverfire_mt_web carrying `failed` -> blocks freeze
  let web_fail = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    1,
    Failed,
    moon_binary_sha256=moon_sha,
  )
  let fg_web_fail = evaluate_freeze_gate_mt_prereqs(
    [mt_pass, web_fail],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_web_fail.ok)
  assert_eq(fg_web_fail.silverfire_mt_web_verdict, Failed)

  // Wrong tree OID blocks both
  let fg_stale = evaluate_freeze_gate_mt_prereqs(
    [mt_pass, web_pass],
    tc,
    t08_wb_tree40("9"),
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_stale.ok)
}

///|
test "T08 (Q14-19 & Q14-20): versioned TrustCatalog digest import required and inline copy rejected" {
  let cat_src =
    #|mars 1.0
    #|module LeanRuntimeCatalog version 4.35.0
    #|trust LeanRuntime:
    #|  flag extern `Nat.add`
    #|end
  let cat_doc = @syntax.parse_mars("LeanRuntime-v4.35.0.mars", cat_src)
  let cat_sha = t08_sha256_utf8_hex(cat_src)
  let cat_doc_pinned : @syntax.MarsDocument = { ..cat_doc, source_sha256: cat_sha }
  let imported_cat : ImportedModule = {
    alias_name: "LeanRuntimeCatalog",
    prefix: "LeanRuntimeCatalog.",
    module_name: "LeanRuntimeCatalog",
    declared_path: "LeanRuntime-v4.35.0.mars",
    sha256: cat_sha,
    doc: cat_doc_pinned,
  }

  // Q14-19 positive & Q14-20 negative control: external versioned TrustCatalog import, zero inline trust blocks
  let good_src =
    "mars 1.0\nmodule GoodLedger version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    cat_sha +
    "\"\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Good obligation.\"\nend\n"
  let good_doc = @syntax.parse_mars("good.mars", good_src)
  let good_ctx : CheckContext = {
    ..CheckContext::empty(),
    imported_modules: [imported_cat],
    strict_trust_catalog: true,
  }
  let good_tc = validate_ledger_trust_catalog(good_doc, good_ctx)
  if !good_tc.ok {
    fail(
      "good_tc failed: reasons=" +
      good_tc.reasons.join(" | ") +
      " cat_blocks=" +
      cat_doc.blocks.length().to_string() +
      " cat_diags=" +
      cat_doc.diagnostics.length().to_string() +
      " good_dirs=" +
      good_doc.directives.length().to_string() +
      " good_diags=" +
      good_doc.diagnostics.length().to_string(),
    )
  }
  assert_eq(good_tc.verdict, Passed)
  assert_eq(good_tc.resolved_catalogs.length(), 1)
  assert_true(good_tc.inline_trust_blocks.is_empty())
  let good_check = check_document(good_doc, good_ctx)
  assert_true(good_check.ok)

  // Q14-19 negative control 1: ledger omits TrustCatalog import -> REJECTED (MARS-E091)
  let no_imp_src =
    #|mars 1.0
    #|module NoImportLedger version 1.0.0
    #|requirement R1:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  THE `f` SHALL PROVE "Missing trust catalog import."
    #|end
  let no_imp_doc = @syntax.parse_mars("no_imp.mars", no_imp_src)
  let no_imp_res = validate_ledger_trust_catalog(no_imp_doc, CheckContext::empty())
  assert_false(no_imp_res.ok)
  assert_eq(no_imp_res.verdict, Failed)
  assert_true(no_imp_res.diagnostics.any(fn(d) { d.code == "MARS-E091" }))

  // Q14-19 negative control 2: pinned digest mismatches actual resolved catalog -> REJECTED (MARS-E091)
  let wrong_sha = t08_wb_hex64("f")
  let mismatch_src =
    "mars 1.0\nmodule BadDigestLedger version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    wrong_sha +
    "\"\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Bad digest.\"\nend\n"
  let mismatch_doc = @syntax.parse_mars("mismatch.mars", mismatch_src)
  let mismatch_res = validate_ledger_trust_catalog(mismatch_doc, good_ctx)
  assert_false(mismatch_res.ok)
  assert_true(mismatch_res.diagnostics.any(fn(d) { d.code == "MARS-E091" }))

  // Q14-20 acceptance: inline copy of TrustCatalog rows -> REJECTED (MARS-E092) even WITH valid external import!
  let inline_src =
    "mars 1.0\nmodule InlineCopyLedger version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    cat_sha +
    "\"\ntrust LeanRuntime:\n  flag extern `Nat.add`\nend\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Inline copy.\"\nend\n"
  let inline_doc = @syntax.parse_mars("inline.mars", inline_src)
  let inline_res = validate_ledger_trust_catalog(inline_doc, good_ctx)
  assert_false(inline_res.ok)
  assert_eq(inline_res.inline_trust_blocks, ["LeanRuntime"])
  assert_true(inline_res.diagnostics.any(fn(d) { d.code == "MARS-E092" }))
  let strict_check = check_document(inline_doc, good_ctx)
  assert_false(strict_check.ok)

  // Compatibility control: legacy mode (`strict_trust_catalog: false`) preserves existing Selune ledgers
  let legacy_check = check_document(
    inline_doc,
    { ..CheckContext::empty(), imported_modules: [imported_cat] },
  )
  assert_true(legacy_check.ok)
}

///|
test "T08 (Q14-21 & Q14-22): per-row-case coverage and named-case-only proof credit" {
  // Q14-21 acceptance: 3 named cases, 2 covered, 1 left open -> incomplete
  let three_cases : Array[RowCase] = [
    { row_id: "Row3", case_name: "case_a", description: "first" },
    { row_id: "Row3", case_name: "case_b", description: "second" },
    { row_id: "Row3", case_name: "case_c", description: "third" },
  ]
  let two_proofs : Array[CoveringProofCredit] = [
    {
      proof_id: "thm_a",
      target_row_id: "Row3",
      named_cases: ["case_a"],
      verified: true,
    },
    {
      proof_id: "thm_b",
      target_row_id: "Row3",
      named_cases: ["case_b"],
      verified: true,
    },
  ]
  let partial_rep = compute_case_coverage(three_cases, two_proofs)
  assert_false(partial_rep.ok)
  assert_eq(partial_rep.verdict, Failed)
  assert_eq(partial_rep.total_cases, 3)
  assert_eq(partial_rep.covered_cases, 2)
  assert_eq(partial_rep.uncovered_cases, [("Row3", "case_c")])
  assert_eq(partial_rep.incomplete_rows, ["Row3"])
  assert_false(partial_rep.row_summaries[0].complete)

  // Q14-21 negative control: all 3 cases covered by verified proofs -> 3-of-3 complete
  let three_proofs = two_proofs.copy()
  three_proofs.push({
    proof_id: "thm_c",
    target_row_id: "Row3",
    named_cases: ["case_c"],
    verified: true,
  })
  let full_rep = compute_case_coverage(three_cases, three_proofs)
  assert_true(full_rep.ok)
  assert_eq(full_rep.verdict, Passed)
  assert_eq(full_rep.total_cases, 3)
  assert_eq(full_rep.covered_cases, 3)
  assert_true(full_rep.uncovered_cases.is_empty())
  assert_true(full_rep.row_summaries[0].complete)
  assert_true(audit_case_coverage_credit(three_cases, three_proofs, full_rep) is Ok(_))

  // Q14-22 acceptance: row with cases A and B, proof naming only A -> credits A only, leaves B uncovered
  let ab_cases : Array[RowCase] = [
    { row_id: "RowAB", case_name: "A", description: "" },
    { row_id: "RowAB", case_name: "B", description: "" },
  ]
  let only_a_proofs : Array[CoveringProofCredit] = [
    {
      proof_id: "thm_only_a",
      target_row_id: "RowAB",
      named_cases: ["A"],
      verified: true,
    },
  ]
  let ab_rep = compute_case_coverage(ab_cases, only_a_proofs)
  assert_false(ab_rep.ok)
  assert_eq(ab_rep.covered_cases, 1)
  assert_eq(ab_rep.uncovered_cases, [("RowAB", "B")])
  assert_true(ab_rep.row_summaries[0].cases[0].covered)
  assert_false(ab_rep.row_summaries[0].cases[1].covered)

  // Q14-22 negative control: defective checker tries to credit whole row / unnamed case B -> audit FAILS
  let defective_report : CaseCoverageReport = {
    ok: true,
    verdict: Passed,
    total_rows: 1,
    complete_rows: 1,
    incomplete_rows: [],
    total_cases: 2,
    covered_cases: 2,
    uncovered_cases: [],
    row_summaries: [
      {
        row_id: "RowAB",
        total_cases: 2,
        covered_cases: 2,
        uncovered_cases: [],
        complete: true,
        cases: [
          { row_id: "RowAB", case_name: "A", covered: true, covering_proofs: ["thm_only_a"] },
          { row_id: "RowAB", case_name: "B", covered: true, covering_proofs: ["thm_only_a"] },
        ],
      },
    ],
    rejected_claims: [],
  }
  match audit_case_coverage_credit(ab_cases, only_a_proofs, defective_report) {
    Ok(_) => fail("audit_case_coverage_credit MUST reject unauthorized credit for unnamed case B")
    Err(msg) => assert_true(msg.contains("RowAB::B"))
  }

  // Wildcard / blank / empty / unverified proof claims grant ZERO credit
  let bad_proofs : Array[CoveringProofCredit] = [
    { proof_id: "thm_wild", target_row_id: "RowAB", named_cases: ["*"], verified: true },
    { proof_id: "thm_all", target_row_id: "RowAB", named_cases: ["all"], verified: true },
    { proof_id: "thm_empty", target_row_id: "RowAB", named_cases: [], verified: true },
    { proof_id: "thm_unverified", target_row_id: "RowAB", named_cases: ["A", "B"], verified: false },
  ]
  let bad_rep = compute_case_coverage(ab_cases, bad_proofs)
  assert_false(bad_rep.ok)
  assert_eq(bad_rep.covered_cases, 0)
  assert_false(bad_rep.rejected_claims.is_empty())
}

///|
test "T08 (Q14-28 & Q14-29): moon prove Bool-lowering error strictly maps to tool-error and containment rejects illegal verdicts" {
  let real_why3_err = "\"/tmp/verif/pkg.mlw\", line 7, characters 5-6: This expression has type bool, but is expected to have type int"
  let term_why3_err = "\"/tmp/verif/pkg.mlw\", line 9, characters 10-11: This term has type bool, but is expected to have type int32"

  assert_true(is_moon_prove_bool_lowering_error(real_why3_err))
  assert_true(is_moon_prove_bool_lowering_error(term_why3_err))
  assert_false(is_moon_prove_bool_lowering_error("goal add'vc.0: Timeout (5.00s)"))

  // Q14-28 acceptance: Bool-lowering error maps strictly to `tool-error` (NEVER `passed`/`proved`/`unknown`/`failed`)
  let o1 = classify_moon_prove_goal_output("eq_bool'vc.0", "failed", real_why3_err, None, false)
  assert_eq(o1.verdict, ToolError)
  assert_eq(o1.reason_code, MOON_PROVE_BOOL_LOWERING_REASON)
  assert_true(validate_moon_prove_runner_outcome(o1, real_why3_err) is Ok(_))

  let o2 = classify_moon_prove_bool_lowering_outcome("eq_bool'vc.0", term_why3_err, false, Passed)
  assert_eq(o2.verdict, ToolError)
  assert_eq(o2.reason_code, MOON_PROVE_BOOL_LOWERING_REASON)

  // Empty prover exit without goals also maps strictly to `tool-error`
  let o_empty = classify_moon_prove_bool_lowering_outcome("eq_bool'vc.0", "", true, Proved)
  assert_eq(o_empty.verdict, ToolError)
  assert_eq(o_empty.reason_code, MOON_PROVE_EMPTY_EXIT_REASON)

  // Q14-28 negative controls: illegal positive or unknown verdicts on Bool-lowering MUST FAIL validation
  let bad_verdicts : Array[EvidenceVerdict] = [
    EvidenceVerdict::Proved,
    EvidenceVerdict::Passed,
    EvidenceVerdict::Unknown,
    EvidenceVerdict::Failed,
  ]
  for bad_v in bad_verdicts {
    let bad_outcome : MoonProveGoalOutcome = {
      goal_id: "eq_bool'vc.0",
      verdict: bad_v,
      reason_code: MOON_PROVE_BOOL_LOWERING_REASON,
      witness_input: None,
      witness_replay_confirmed: false,
    }
    assert_true(validate_moon_prove_runner_outcome(bad_outcome, real_why3_err) is Err(_))
  }

  // Q14-29 acceptance: containment fixture passes iff defect triggered, goal executed, and `tool-error` observed
  let cf_ok = evaluate_bool_lowering_containment_fixture(
    real_why3_err,
    true,
    ToolError,
    MOON_PROVE_BOOL_LOWERING_REASON,
  )
  assert_true(cf_ok.ok)
  assert_eq(cf_ok.verdict, Passed)
  assert_true(cf_ok.defect_detected)

  // Q14-29 negative controls: proved / passed / unknown / skipped goal / untriggered defect MUST FAIL
  assert_false(
    evaluate_bool_lowering_containment_fixture(
      real_why3_err, true, Proved, MOON_PROVE_BOOL_LOWERING_REASON,
    ).ok,
  )
  assert_false(
    evaluate_bool_lowering_containment_fixture(
      real_why3_err, true, Passed, MOON_PROVE_BOOL_LOWERING_REASON,
    ).ok,
  )
  assert_false(
    evaluate_bool_lowering_containment_fixture(
      real_why3_err, true, Unknown, MOON_PROVE_BOOL_LOWERING_REASON,
    ).ok,
  )
  assert_false(
    evaluate_bool_lowering_containment_fixture(
      real_why3_err, false, ToolError, MOON_PROVE_BOOL_LOWERING_REASON,
    ).ok,
  )
  assert_false(
    evaluate_bool_lowering_containment_fixture(
      "0 goals proved (no type error)", true, ToolError, MOON_PROVE_BOOL_LOWERING_REASON,
    ).ok,
  )
}

///|
test "W2-10: Reject conflicting MT identity, unpinned moon binary, moon check/test receipts, and require two distinct canonical-bound build receipts" {
  let tc = "tc:sha256:" + t08_wb_hex64("1")
  let tree = t08_wb_tree40("2")
  let lock_h = t08_wb_hex64("3")
  let moon_sha = t08_wb_hex64("4")
  let wrong_moon_sha = t08_wb_hex64("5")

  // Negative control 1: SINGLE receipt claiming hoskinson/silverfire_mt in libs/silverfire_mt_web
  // MUST REJECT as conflicting identity and NEVER satisfy either or both MT lists!
  let hybrid_rec = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let fg_hybrid = evaluate_freeze_gate_mt_prereqs(
    [hybrid_rec],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_hybrid.ok)
  assert_eq(fg_hybrid.silverfire_mt_verdict, Failed)
  assert_eq(fg_hybrid.silverfire_mt_web_verdict, Failed)
  assert_true(fg_hybrid.reasons.join(" ").contains("conflicting"))

  // Also rejected in release gate!
  let rel_hybrid = evaluate_release_frozen_builds(
    ["silverfire_mt", "silverfire_mt_web"],
    [hybrid_rec],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(rel_hybrid.ok)

  // Negative control 2: unpinned / missing / mismatched moon executable SHA-256 -> MUST REJECT!
  assert_true(
    parse_pinned_moon_binary_sha256("[moonbit]\nmoon = \"0.1.20261207\"\n") is Err(_),
  )
  assert_true(
    parse_pinned_moon_binary_sha256(
      "[moonbit]\nmoon_binary_sha256_linux_x86_64 = \"NEEDS-RUN\"\n",
    )
    is Err(_),
  )
  let unpinned_rec = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256="",
  )
  assert_false(evaluate_frozen_build_receipt(unpinned_rec, tc, tree).ok)

  let valid_mt = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "native", ".",
      "cmd/selune_mcw", "cmd/sfmt_bench",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  assert_false(
    evaluate_frozen_build_receipt(
      valid_mt,
      tc,
      tree,
      expected_moon_binary_sha256=wrong_moon_sha,
    ).ok,
  )

  // Negative control 3: receipt from `moon check --frozen` or `moon test --frozen`
  // (or passing check followed by failing build) MUST REJECT!
  let check_mt = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "check", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let test_mt = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "test", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  assert_false(
    evaluate_frozen_build_receipt(
      check_mt,
      tc,
      tree,
      expected_moon_binary_sha256=moon_sha,
    ).ok,
  )
  assert_false(
    evaluate_frozen_build_receipt(
      test_mt,
      tc,
      tree,
      expected_moon_binary_sha256=moon_sha,
    ).ok,
  )
  let failed_build_web = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn", "--target", "wasm-gc"],
    lock_h,
    lock_h,
    0,
    1,
    Failed,
    moon_binary_sha256=moon_sha,
  )
  let fg_check_then_fail = evaluate_freeze_gate_mt_prereqs(
    [check_mt, failed_build_web],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(fg_check_then_fail.ok)

  // Negative control 4 (W2-10 r3): omitting cmd/selune_mcw (or cmd/sfmt_bench) from silverfire_mt,
  // or omitting wasm_export or js_export from silverfire_mt_web, or claiming forged built_targets -> MUST REJECT!
  let mt_root_only = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn", "--target", "native", "."],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let chk_mt_root = evaluate_frozen_build_receipt(
    mt_root_only,
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(chk_mt_root.ok)
  assert_true(chk_mt_root.reasons.join(" ").contains("missing-required-build-target"))
  assert_true(chk_mt_root.reasons.join(" ").contains("cmd/selune_mcw"))

  let mt_forged_targets = make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt",
    tree,
    tc,
    "moon 0.1.20261207",
    ["moon", "build", "--frozen", "--deny-warn", "--target", "native", "."],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
    built_targets=[".", "cmd/selune_mcw", "cmd/sfmt_bench"],
  )
  let chk_mt_forged = evaluate_frozen_build_receipt(
    mt_forged_targets,
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(chk_mt_forged.ok)
  assert_true(chk_mt_forged.reasons.join(" ").contains("built-target-not-in-command"))

  let web_no_js = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "wasm-gc", ".",
      "wasm_export",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let chk_web_no_js = evaluate_frozen_build_receipt(
    web_no_js,
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(chk_web_no_js.ok)
  assert_true(chk_web_no_js.reasons.join(" ").contains("missing-required-build-target"))
  assert_true(chk_web_no_js.reasons.join(" ").contains("js_export"))

  let web_no_wasm = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "js", ".",
      "js_export",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
  )
  let chk_web_no_wasm = evaluate_frozen_build_receipt(
    web_no_wasm,
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_false(chk_web_no_wasm.ok)
  assert_true(chk_web_no_wasm.reasons.join(" ").contains("missing-required-build-target"))
  assert_true(chk_web_no_wasm.reasons.join(" ").contains("wasm_export"))

  // Positive control: two distinct pinned `moon build --frozen` receipts covering ALL required targets for MT & MT_WEB -> PASS!
  let valid_web = make_frozen_build_receipt(
    "hoskinson/silverfire_mt_web",
    "libs/silverfire_mt_web",
    tree,
    tc,
    "moon 0.1.20261207",
    [
      "moon", "build", "--frozen", "--deny-warn", "--target", "wasm-gc", ".",
      "wasm_export",
    ],
    lock_h,
    lock_h,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_sha,
    extra_command_argvs=[
      [
        "moon", "build", "--frozen", "--deny-warn", "--target", "js", ".",
        "js_export",
      ],
    ],
  )
  assert_true(valid_mt.receipt_sha256 != valid_web.receipt_sha256)
  let fg_ok = evaluate_freeze_gate_mt_prereqs(
    [valid_mt, valid_web],
    tc,
    tree,
    expected_moon_binary_sha256=moon_sha,
  )
  assert_true(fg_ok.ok)
  assert_eq(fg_ok.silverfire_mt_verdict, Passed)
  assert_eq(fg_ok.silverfire_mt_web_verdict, Passed)
}

///|
test "W2-11: Reject cross-proof borrowing on same audited row and cross-row proof-name reuse" {
  // Ledger with Row1 (proof A audited for case_a; unverified proof B naming case_b)
  // and Row2 (reusing proof A's name without verified evidence bound to Row2!)
  let src =
    #|mars 1.0
    #|module BorrowLedger version 1.0.0
    #|requirement Row1:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  x-case.name "case_a"
    #|  x-case.name "case_b"
    #|  x-case.proof "Mod.proofA:case_a"
    #|  x-case.proof "Mod.proofB:case_b"
    #|  THE `row1` SHALL PROVE "Two-case row 1."
    #|end
    #|requirement Row2:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  x-case.name "case_x"
    #|  x-case.proof "Mod.proofA:case_x"
    #|  THE `row2` SHALL PROVE "Row 2 trying to borrow proofA by name."
    #|end
  let doc = @syntax.parse_mars("borrow.mars", src)
  let src_digest = t08_sha256_utf8_hex(src)
  let base_res = check_document(doc, CheckContext::empty())
  // Simulate Row1 having audited proof Mod.proofA (ONLY Row1 + Mod.proofA audited, NOT Mod.proofB, NOT Row2!)
  let rows_with_audit : Array[RowStatus] = []
  for r in base_res.rows {
    if r.id == "Row1" {
      rows_with_audit.push({
        ..r,
        closure: "model-proved",
        proof_target: "Mod.proofA",
      })
    } else {
      rows_with_audit.push(r)
    }
  }
  let audited_res : CheckResult = {
    ..base_res,
    audited_rows: ["Row1"],
    rows: rows_with_audit,
  }
  let tree = t08_wb_tree40("a")
  let tc_dig = "tc:sha256:" + t08_sha256_utf8_hex("real-toolchain-lock-bytes-wb-v1")
  let proof_src =
    #|namespace Mod
    #|theorem proofA : 1 + 1 = 2 := rfl
    #|theorem proofB : 2 + 2 = 4 := rfl
    #|end Mod
    #|
  let proof_dig = t08_sha256_utf8_hex(proof_src)
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("selune-lean4-prover")
  let trust_cat = @ev.TrustCatalog::new(
    catalog_name="wb-strict-zero-axiom",
    catalog_sha256=t08_sha256_utf8_hex("wb-strict-zero-axiom"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
  let rs = @ev.ReadStore::new()
  ignore(rs.store_utf8(path="borrow.mars", src))
  ignore(rs.store_utf8(path="BorrowProofs.lean", proof_src))
  let att = @ev.AttachmentStore::new()
  let mk_ev = fn(
    row : String,
    target : String,
    cases : Array[String],
    tr : String,
    sdig : String,
  ) {
    wb_t08_make_gate_evidence(
      row,
      target,
      cases,
      tr,
      "borrow.mars",
      sdig,
      "BorrowProofs.lean",
      proof_dig,
      tc_dig,
      "selune-lean4-prover",
      "2026-12-19T19:00:00Z",
      "2026-12-19T19:00:01Z",
    )
  }
  let ev_a = mk_ev("Row1", "Mod.proofA", ["case_a"], tree, src_digest)
  let run_a : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_a.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "BorrowProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["case_a"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  // Negative control 1 (W2-11 r3): audit-only fallback is GONE -> audited_res with NO verified evidence covers 0!
  let rep_audit_only = extract_document_case_coverage(
    audited_res,
    expected_tree_sha=tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_audit_only.ok)
  assert_eq(rep_audit_only.covered_cases, 0)

  // Negative control 2: verified evidence for (Row1, Mod.proofA, ["case_a"]) covers ONLY case_a,
  // NOT case_b on Row1 and NOT case_x on Row2 (no cross-row borrowing)!
  let rep = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_a],
    expected_tree_sha=tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_a],
  )
  assert_false(rep.ok)
  assert_eq(rep.covered_cases, 1)
  assert_eq(rep.total_cases, 3)
  assert_true(rep.uncovered_cases.contains(("Row1", "case_b")))
  assert_true(rep.uncovered_cases.contains(("Row2", "case_x")))

  // Negative control 3: Sealed VerifiedCaseProofEvidence round-trips cleanly and tampered JSON fails decode closed!
  let ev_json = encode_verified_case_evidence_json(ev_a)
  assert_eq(decode_verified_case_evidence_json(ev_json), Ok(ev_a))
  let ev_tampered = ev_json.replace(old="case_a", new="case_b")
  assert_true(decode_verified_case_evidence_json(ev_tampered) is Err(_))

  let rep_ev_only_a = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_a],
    expected_tree_sha=tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_a],
  )
  assert_false(rep_ev_only_a.ok)
  assert_eq(rep_ev_only_a.covered_cases, 1)
  assert_true(rep_ev_only_a.uncovered_cases.contains(("Row1", "case_b")))
  assert_true(rep_ev_only_a.uncovered_cases.contains(("Row2", "case_x")))

  // Positive control: sealed verified evidence explicitly bound to EVERY (row_id, proof_target, cases),
  // current tree, current source digest, real toolchain.lock digest, proof source ReadStore,
  // independent GateVerifier, and independent prover runs covers cleanly!
  let ev_b = mk_ev("Row1", "Mod.proofB", ["case_b"], tree, src_digest)
  let ev_r2 = mk_ev("Row2", "Mod.proofA", ["case_x"], tree, src_digest)
  let run_b : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_b.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofB",
    proof_source_path: "BorrowProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["case_b"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let run_r2 : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_r2.proof_run_envelope_sha256,
    row_id: "Row2",
    proof_target: "Mod.proofA",
    proof_source_path: "BorrowProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["case_x"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_full = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_a, ev_b, ev_r2],
    expected_tree_sha=tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_a, run_b, run_r2],
  )
  assert_true(rep_full.ok)
  assert_eq(rep_full.covered_cases, 3)
  assert_eq(rep_full.complete_rows, 2)
  assert_true(rep_full.uncovered_cases.is_empty())
}

///|
fn wb_t08_seal_case_evidence(
  row_id : String,
  proof_target : String,
  named_cases : Array[String],
  verdict : EvidenceVerdict,
  tree_sha : String,
  source_digest : String,
  proof_run_receipt_json : String,
) -> VerifiedCaseProofEvidence {
  let run_sha = match @ev.parse_receipt_v2_json(proof_run_receipt_json) {
    Ok(r) => r.receipt_sha256()
    Err(_) => ""
  }
  let env_sha = t08_sha256_utf8_hex(proof_run_receipt_json)
  let base : VerifiedCaseProofEvidence = {
    schema: Q04_EVIDENCE_SCHEMA_V2,
    row_id,
    proof_target,
    named_cases,
    verdict,
    tree_sha,
    source_digest,
    proof_run_receipt_sha256: run_sha,
    proof_run_envelope_sha256: env_sha,
    proof_run_receipt_json,
    evidence_sha256: "",
  }
  { ..base, evidence_sha256: compute_verified_case_evidence_sha256(base) }
}

///|
fn wb_t08_make_gate_evidence(
  row_id : String,
  proof_target : String,
  named_cases : Array[String],
  tree_sha : String,
  ledger_path : String,
  ledger_digest : String,
  proof_src_path : String,
  proof_src_digest : String,
  toolchain_digest : String,
  issuer_id : String,
  started_at : String,
  finished_at : String,
  per_goal_axioms? : Array[@ev.GoalAxioms] = [],
) -> VerifiedCaseProofEvidence {
  let reads : Array[@ev.ReadEntry] = [{ path: ledger_path, sha256: ledger_digest }]
  if proof_src_path != "" {
    reads.push({ path: proof_src_path, sha256: proof_src_digest })
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-case-proof-target", value: @ev.ExtString(proof_target) },
    { key: "x-case-source-digest", value: @ev.ExtString(ledger_digest) },
    { key: "x-case-verified-cases", value: @ev.ExtStringArray(named_cases) },
  ]
  if proof_src_path != "" {
    exts.push({ key: "x-case-proof-source", value: @ev.ExtString(proof_src_path) })
    exts.push({
      key: "x-case-proof-source-digest",
      value: @ev.ExtString(proof_src_digest),
    })
  }
  let rec_json = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L3,
      tree=tree_sha,
      dirty_count=0,
      row=row_id,
      method_name="lean4-case-proof-audit",
      backend="lean4",
      checker_digest=t08_sha256_utf8_hex("silverfire-mars-case-coverage-v2"),
      toolchain_digest~,
      limits={ timeout_s: 300, memory_mb: None, cpu_cores: None },
      reads~,
      attachments=[],
      per_goal_axioms~,
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at,
        finished_at,
        exit_code: 0,
        tool: "lean",
        command: ["elan", "run", "leanprover/lean4:v4.36.0", "lean", proof_src_path],
        host: "tyr",
      },
      extensions=exts,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => abort("wb ReceiptV2::create failed")
  }
  wb_t08_seal_case_evidence(
    row_id, proof_target, named_cases, Proved, tree_sha, ledger_digest, rec_json,
  )
}

///|
test "W2-12 (Q14-19 & Q14-20): Silverfire obligation ledgers enforce TrustCatalog import, digest, and no-inline BY DEFAULT" {
  let cat_src =
    #|mars 1.0
    #|module LeanRuntime version 4.35.0
    #|trust LeanRuntime:
    #|  flag extern `Nat.add`
    #|end
  let cat_sha = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(cat_src)))
  let cat_doc = {
    ..@syntax.parse_mars("LeanRuntime-v4.35.0.mars", cat_src),
    source_sha256: cat_sha,
  }
  let imported_cat : ImportedModule = {
    alias_name: "LeanRuntimeCatalog",
    prefix: "LeanRuntimeCatalog.",
    module_name: "LeanRuntime",
    declared_path: "LeanRuntime-v4.35.0.mars",
    sha256: cat_sha,
    doc: cat_doc,
  }

  // Negative control 1 (change-root path): missing TrustCatalog import -> REJECTED with CheckContext::empty() (NO strict_trust_catalog flag!)
  let chg_missing_src =
    #|mars 1.1
    #|module ChangeRootMissing version 1.0.0
    #|requirement R1:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  THE `f` SHALL PROVE "Change-root ledger missing TrustCatalog import."
    #|end
  let chg_missing_doc = @syntax.parse_mars(
    "openspec/changes/demo-change/obligations.mars",
    chg_missing_src,
  )
  let chg_missing_res = check_document(chg_missing_doc, CheckContext::empty())
  assert_false(chg_missing_res.ok)
  assert_true(chg_missing_res.diagnostics.any(fn(d) { d.code == "MARS-E091" }))

  // Negative control 2 (SILVERFIRE.mars / Silverfire module): inline TrustCatalog copy -> REJECTED BY DEFAULT (MARS-E092) even WITH valid external import!
  let sf_inline_src =
    "mars 1.1\nmodule SilverfireInline version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    cat_sha +
    "\"\ntrust InlineCopy:\n  flag extern `Nat.add`\nend\nrequirement Q14_20:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-20\"\n  THE `f` SHALL PROVE \"Inline copy forbidden by default.\"\nend\n"
  let sf_inline_doc = @syntax.parse_mars("spec/SILVERFIRE.mars", sf_inline_src)
  let default_ctx_with_cat : CheckContext = {
    ..CheckContext::empty(),
    imported_modules: [imported_cat],
  }
  let sf_inline_res = check_document(sf_inline_doc, default_ctx_with_cat)
  assert_false(sf_inline_res.ok)
  assert_true(sf_inline_res.diagnostics.any(fn(d) { d.code == "MARS-E092" }))

  // Negative control 3: Silverfire ledger with wrong TrustCatalog sha256 digest -> REJECTED BY DEFAULT (MARS-E091)
  let wrong_sha = t08_wb_hex64("e")
  let sf_bad_digest_src =
    "mars 1.1\nmodule SilverfireBadDigest version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    wrong_sha +
    "\"\nrequirement Q14_19:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-19\"\n  THE `f` SHALL PROVE \"Digest mismatch forbidden by default.\"\nend\n"
  let sf_bad_digest_doc = @syntax.parse_mars(
    "openspec/changes/silverfire-demo/obligations.mars",
    sf_bad_digest_src,
  )
  let sf_bad_digest_res = check_document(
    sf_bad_digest_doc,
    {
      ..CheckContext::empty(),
      file_digests: [
        {
          path: "LeanRuntime-v4.35.0.mars",
          actual_sha256: cat_sha,
          exists: true,
        },
      ],
    },
  )
  assert_false(sf_bad_digest_res.ok)
  assert_true(
    sf_bad_digest_res.diagnostics.any(fn(d) {
      d.code == "MARS-E091" && d.message.contains("digest mismatch")
    }),
  )

  // Positive control: valid Silverfire change-root ledger with pinned versioned TrustCatalog and zero inline trust -> PASSES BY DEFAULT!
  let sf_good_src =
    "mars 1.1\nmodule SilverfireGood version 1.0.0\nimport LeanRuntimeCatalog from \"LeanRuntime-v4.35.0.mars\" sha256 \"" +
    cat_sha +
    "\"\nrequirement Q14_19:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-19\"\n  THE `f` SHALL PROVE \"Valid pinned TrustCatalog import.\"\nend\n"
  let sf_good_doc = @syntax.parse_mars(
    "openspec/changes/silverfire-demo/obligations.mars",
    sf_good_src,
  )
  let sf_good_res = check_document(sf_good_doc, default_ctx_with_cat)
  assert_true(sf_good_res.ok)
}

///|
test "W2-11 r3: reject audit-only fallback for added case C2, old tree reuse, source-digest mismatch, and unverified proof run" {
  let src =
    #|mars 1.0
    #|module AuditFallbackTest version 1.0.0
    #|requirement Row1:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  x-case.name "C1"
    #|  x-case.name "C2"
    #|  x-case.proof "Mod.proofA:C1,C2"
    #|  THE `row1` SHALL PROVE "Two-case row claiming both C1 and C2 on already-audited proofA."
    #|end
  let doc = @syntax.parse_mars("audit_fallback.mars", src)
  let src_digest = t08_sha256_utf8_hex(src)
  let other_src_digest = t08_sha256_utf8_hex(src + "\n// edited\n")
  let cur_tree = t08_wb_tree40("b")
  let old_tree = t08_wb_tree40("a")
  let base_res = check_document(doc, CheckContext::empty())
  let rows_with_audit : Array[RowStatus] = []
  for r in base_res.rows {
    rows_with_audit.push({ ..r, closure: "model-proved", proof_target: "Mod.proofA" })
  }
  let audited_res : CheckResult = {
    ..base_res,
    audited_rows: ["Row1"],
    rows: rows_with_audit,
  }
  let tc_dig = "tc:sha256:" + t08_sha256_utf8_hex("real-toolchain-lock-bytes-wb-v2")
  let synthetic_tc = "tc:sha256:" +
    t08_sha256_utf8_hex("silverfire-mars-case-audit-toolchain-v1")
  let proof_src =
    #|namespace Mod
    #|theorem proofA : 1 + 1 = 2 := rfl
    #|end Mod
    #|
  let proof_dig = t08_sha256_utf8_hex(proof_src)
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("selune-lean4-prover")
  let trust_cat = @ev.TrustCatalog::new(
    catalog_name="wb-strict-zero-axiom",
    catalog_sha256=t08_sha256_utf8_hex("wb-strict-zero-axiom"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
  let rs = @ev.ReadStore::new()
  ignore(rs.store_utf8(path="audit_fallback.mars", src))
  ignore(rs.store_utf8(path="AuditProofs.lean", proof_src))
  let att = @ev.AttachmentStore::new()

  // 1. Audit-only fallback deleted: ZERO evidence -> covers 0!
  let rep_no_ev = extract_document_case_coverage(
    audited_res,
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_no_ev.ok)
  assert_eq(rep_no_ev.covered_cases, 0)
  assert_true(rep_no_ev.uncovered_cases.contains(("Row1", "C1")))
  assert_true(rep_no_ev.uncovered_cases.contains(("Row1", "C2")))

  // 2. Adding second case C2 to already-audited proof covering ONLY [C1] -> C2 MUST fail!
  let ev_c1_only = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let run_c1_only : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_c1_only.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_c1_only = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_c1_only],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_c1_only],
  )
  assert_false(rep_c1_only.ok)
  assert_eq(rep_c1_only.covered_cases, 1)
  assert_true(rep_c1_only.uncovered_cases.contains(("Row1", "C2")))

  // 3. Reusing old tree's verified record against new current tree -> REJECTED!
  let ev_old_tree = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    old_tree,
    "audit_fallback.mars",
    src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let rep_old_tree = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_old_tree],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_old_tree.ok)
  assert_eq(rep_old_tree.covered_cases, 0)
  assert_true(rep_old_tree.rejected_claims.join(" ").contains("tree-oid-mismatch"))

  // 4. Source-digest mismatch -> REJECTED!
  let ev_stale_src = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    other_src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let rep_stale_src = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_stale_src],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_stale_src.ok)
  assert_eq(rep_stale_src.covered_cases, 0)
  assert_true(
    rep_stale_src.rejected_claims.join(" ").contains("source-digest-mismatch"),
  )

  // 5. Raw self-attested record lacking verified ReceiptV2 proof run -> REJECTED!
  let ev_unverified = wb_t08_seal_case_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    Proved,
    cur_tree,
    src_digest,
    "{}",
  )
  assert_true(
    decode_verified_case_evidence_json(
      encode_verified_case_evidence_json(ev_unverified),
    )
      is Err(_),
  )
  let rep_unver = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_unverified],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_unver.ok)
  assert_eq(rep_unver.covered_cases, 0)
  assert_true(
    rep_unver.rejected_claims.join(" ").contains("unverified-proof-run"),
  )

  // 6. W2-11 fu negative controls: old constructed self-sealed positive (even when ALL seals agree!),
  //    unregistered issuer, synthetic literal toolchain, epoch 1970 timestamp, undeclared sorryAx,
  //    and missing proof-source ReadStore entry -> ALL REJECTED FAIL-CLOSED!
  let ev_legacy_constructed = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "",
    "",
    synthetic_tc,
    "backend-lane:lean4",
    "1970-01-01T00:00:00Z",
    "1970-01-01T00:00:00Z",
  )
  let run_legacy : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_legacy_constructed.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_legacy_unreg = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_legacy_constructed],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_legacy],
  )
  assert_false(rep_legacy_unreg.ok)
  assert_eq(rep_legacy_unreg.covered_cases, 0)
  assert_true(
    rep_legacy_unreg.rejected_claims.join(" ").contains("unauthorized-issuer"),
  )

  // Even if someone registers "backend-lane:lean4", synthetic toolchain / epoch / missing proof-source STILL rejected!
  let issuers_legacy = @ev.IssuerRegistry::new()
  issuers_legacy.register_backend_lane("backend-lane:lean4")
  let gv_legacy = @ev.GateVerifier::new(
    issuers=issuers_legacy,
    trust_catalog=trust_cat,
  )
  let rep_legacy_tc = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_legacy_constructed],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv_legacy),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_legacy],
  )
  assert_false(rep_legacy_tc.ok)
  assert_eq(rep_legacy_tc.covered_cases, 0)
  assert_true(
    rep_legacy_tc.rejected_claims.join(" ").contains("toolchain-digest-mismatch"),
  )

  // Synthetic epoch 1970 timestamp rejected even with valid issuer & toolchain
  let ev_epoch = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "1970-01-01T00:00:00Z",
    "1970-01-01T00:00:00Z",
  )
  let run_epoch : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_epoch.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_epoch = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_epoch],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_epoch],
  )
  assert_false(rep_epoch.ok)
  assert_eq(rep_epoch.covered_cases, 0)
  assert_true(
    rep_epoch.rejected_claims.join(" ").contains("synthetic-provenance"),
  )

  // Undeclared sorryAx rejected by libs/evidence TrustCatalog inside GateVerifier!
  let ev_sorry = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
    per_goal_axioms=[{ goal: "Mod.proofA", axioms: ["sorryAx"] }],
  )
  let run_sorry : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_sorry.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_sorry = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_sorry],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_sorry],
  )
  assert_false(rep_sorry.ok)
  assert_eq(rep_sorry.covered_cases, 0)
  assert_true(
    rep_sorry.rejected_claims.join(" ").contains("trust-catalog-rejected"),
  )

  // Missing proof-source read rejected fail-closed!
  let ev_no_proof_src = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "",
    "",
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let run_no_ps : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_no_proof_src.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_no_ps = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_no_proof_src],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_no_ps],
  )
  assert_false(rep_no_ps.ok)
  assert_eq(rep_no_ps.covered_cases, 0)
  assert_true(
    rep_no_ps.rejected_claims.join(" ").contains("missing-proof-source-read"),
  )

  // Missing GateVerifier rejected fail-closed!
  let ev_full = wb_t08_make_gate_evidence(
    "Row1",
    "Mod.proofA",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "AuditProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let run_full : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_full.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "Mod.proofA",
    proof_source_path: "AuditProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_no_gv = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_full],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    independent_prover_runs=[run_full],
  )
  assert_false(rep_no_gv.ok)
  assert_eq(rep_no_gv.covered_cases, 0)
  assert_true(
    rep_no_gv.rejected_claims.join(" ").contains("missing-gate-verifier"),
  )

  // 7. Positive control: exact matching current tree + real source & proof-source ReadStore
  //    + real toolchain.lock digest + independent GateVerifier + independent prover run [C1, C2] -> PASSES!
  let rep_ok = extract_document_case_coverage(
    audited_res,
    verified_evidence=[ev_full],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_full],
  )
  assert_true(rep_ok.ok)
  assert_eq(rep_ok.covered_cases, 2)
  assert_true(rep_ok.uncovered_cases.is_empty())
}

///|
test "W2-11 fu2: C2 forgery, out-of-band envelope digest, independent prover run, and exact qualified declaration controls" {
  // Unit controls for strict exact qualified declaration parser (ZERO substring / last-component!)
  let ns_src =
    #|namespace CaseProofs
    #|theorem thm_c1 : (1 : Nat) + 1 = 2 := rfl
    #|namespace Sub
    #|theorem thm_nested : (2 : Nat) + 2 = 4 := rfl
    #|end Sub
    #|end CaseProofs
    #|
  let ns_bytes = @utf8.encode(ns_src)
  assert_true(
    t08_proof_source_declares_exact_qualified_target(
      ns_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  assert_true(
    t08_proof_source_declares_exact_qualified_target(
      ns_bytes, "CaseProofs.lean", "CaseProofs.Sub.thm_nested",
    ),
  )
  // Negative control 1: bare last-component rejected!
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      ns_bytes, "CaseProofs.lean", "thm_c1",
    ),
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      ns_bytes, "CaseProofs.lean", "Sub.thm_nested",
    ),
  )
  // Negative control 2: bare decl in source cannot match qualified target!
  let bare_bytes = @utf8.encode("theorem thm_c1 : (1 : Nat) + 1 = 2 := rfl\n")
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      bare_bytes, "AuditProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      bare_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // Negative control 3: wrong namespace rejected!
  let wrong_ns_bytes = @utf8.encode(
    "namespace WrongMod\ntheorem thm_c1 : (1 : Nat) + 1 = 2 := rfl\nend WrongMod\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      wrong_ns_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // Negative control 4: comment & string literal mentions rejected!
  let comment_bytes = @utf8.encode(
    "-- namespace CaseProofs\n-- theorem CaseProofs.thm_c1 : True := trivial\n/- namespace CaseProofs\ntheorem thm_c1 : True := trivial\nend CaseProofs -/\ndef note := \"theorem CaseProofs.thm_c1 : True := trivial\"\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      comment_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // Negative control 5: substring match rejected!
  let substr_bytes = @utf8.encode(
    "namespace CaseProofs\ntheorem other_thm_c1 : True := trivial\ntheorem thm_c1_extra : True := trivial\nend CaseProofs\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      substr_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // Negative control 6: axiom declaration explicitly rejected!
  let axiom_bytes = @utf8.encode(
    "namespace CaseProofs\naxiom thm_c1 : True\nend CaseProofs\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      axiom_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // Negative control 7: private theorem & closed namespace rejected!
  let priv_bytes = @utf8.encode(
    "namespace CaseProofs\nprivate theorem thm_c1 : True := trivial\nend CaseProofs\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      priv_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  let closed_ns_bytes = @utf8.encode(
    "namespace CaseProofs\nend CaseProofs\ntheorem thm_c1 : True := trivial\n",
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      closed_ns_bytes, "CaseProofs.lean", "CaseProofs.thm_c1",
    ),
  )
  // MoonBit .mbt exact declaration positive & negative controls
  let mbt_bytes = @utf8.encode(
    "// pub fn fake_fn() -> Bool { true }\npub fn thm_mbt() -> Bool { true }\n",
  )
  assert_true(
    t08_proof_source_declares_exact_qualified_target(
      mbt_bytes, "CaseProofs.mbt", "CaseProofs.thm_mbt",
    ),
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      mbt_bytes, "CaseProofs.mbt", "WrongMod.thm_mbt",
    ),
  )
  assert_false(
    t08_proof_source_declares_exact_qualified_target(
      mbt_bytes, "CaseProofs.mbt", "CaseProofs.fake_fn",
    ),
  )

  // End-to-end checker fixture controls (Astra C2 forgery, envelope mismatch, missing run,
  // prover exit != 0, axioms_clean = false, exact target mismatch)
  let src =
    #|mars 1.0
    #|module AuditFallbackTest version 1.0.0
    #|requirement Row1:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  x-case.name "C1"
    #|  x-case.name "C2"
    #|  x-case.proof "CaseProofs.thm_c1:C1,C2"
    #|  THE `row1` SHALL PROVE "Two-case row claiming both C1 and C2 on C1-only thm_c1."
    #|end
  let doc = @syntax.parse_mars("audit_fallback.mars", src)
  let src_digest = t08_sha256_utf8_hex(src)
  let cur_tree = t08_wb_tree40("b")
  let base_res = check_document(doc, CheckContext::empty())
  let tc_dig = "tc:sha256:" + t08_sha256_utf8_hex("real-toolchain-lock-bytes-wb-v2")
  let proof_dig = t08_sha256_utf8_hex(ns_src)
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("selune-lean4-prover")
  let trust_cat = @ev.TrustCatalog::new(
    catalog_name="wb-strict-zero-axiom",
    catalog_sha256=t08_sha256_utf8_hex("wb-strict-zero-axiom"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
  let rs = @ev.ReadStore::new()
  ignore(rs.store_utf8(path="audit_fallback.mars", src))
  ignore(rs.store_utf8(path="CaseProofs.lean", ns_src))
  let att = @ev.AttachmentStore::new()

  let ev_forged_c2 = wb_t08_make_gate_evidence(
    "Row1",
    "CaseProofs.thm_c1",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "CaseProofs.lean",
    proof_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )

  // A. Missing IndependentCaseProverRun -> fail-closed 0/2 with W2-11[missing-independent-prover-run]!
  let rep_no_run = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_forged_c2],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
  )
  assert_false(rep_no_run.ok)
  assert_eq(rep_no_run.covered_cases, 0)
  assert_true(
    rep_no_run.rejected_claims
      .join(" ")
      .contains("W2-11[missing-independent-prover-run]"),
  )

  // B. Out-of-band envelope digest mismatch -> rejected by GateVerifier with W2-11[envelope-digest-mismatch]!
  let wrong_env = t08_sha256_utf8_hex("different-out-of-band-envelope")
  let run_wrong_env : IndependentCaseProverRun = {
    expected_envelope_sha256: wrong_env,
    row_id: "Row1",
    proof_target: "CaseProofs.thm_c1",
    proof_source_path: "CaseProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_wrong_env = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_forged_c2],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_wrong_env],
  )
  assert_false(rep_wrong_env.ok)
  assert_eq(rep_wrong_env.covered_cases, 0)
  assert_true(
    rep_wrong_env.rejected_claims
      .join(" ")
      .contains("W2-11[envelope-digest-mismatch]"),
  )

  // C. Astra's C2 forgery: submitted record claims ["C1", "C2"] in BOTH named_cases and
  //    x-case-verified-cases with valid out-of-band envelope & timestamps, while independent
  //    prover run only established ["C1"] -> C2 REJECTED with W2-11[unverified-case-claim],
  //    leaving C2 uncovered (1/2, ok=false)!
  let run_c1_only : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_forged_c2.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "CaseProofs.thm_c1",
    proof_source_path: "CaseProofs.lean",
    proof_source_sha256: proof_dig,
    verified_cases: ["C1"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_forged_c2 = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_forged_c2],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_c1_only],
  )
  assert_false(rep_forged_c2.ok)
  assert_eq(rep_forged_c2.covered_cases, 1)
  assert_eq(rep_forged_c2.total_cases, 2)
  assert_true(rep_forged_c2.uncovered_cases.contains(("Row1", "C2")))
  assert_true(
    rep_forged_c2.rejected_claims
      .join(" ")
      .contains("W2-11[unverified-case-claim]"),
  )

  // D. Independent prover run with exit_code != 0 or axioms_clean = false -> REJECTED 0/2!
  let run_bad_rc : IndependentCaseProverRun = { ..run_c1_only, prover_exit_code: 1, verified_cases: ["C1", "C2"] }
  let rep_bad_rc = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_forged_c2],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_bad_rc],
  )
  assert_false(rep_bad_rc.ok)
  assert_eq(rep_bad_rc.covered_cases, 0)
  assert_true(
    rep_bad_rc.rejected_claims
      .join(" ")
      .contains("W2-11[missing-independent-prover-run]"),
  )

  let run_dirty_ax : IndependentCaseProverRun = { ..run_c1_only, axioms_clean: false, verified_cases: ["C1", "C2"] }
  let rep_dirty_ax = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_forged_c2],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs),
    attachment_store=Some(att),
    independent_prover_runs=[run_dirty_ax],
  )
  assert_false(rep_dirty_ax.ok)
  assert_eq(rep_dirty_ax.covered_cases, 0)
  assert_true(
    rep_dirty_ax.rejected_claims
      .join(" ")
      .contains("trust-catalog-rejected"),
  )

  // E. Exact target negative control through extract_document_case_coverage:
  //    source with axiom thm_c1 or wrong namespace -> W2-11[proof-target-not-in-source]!
  let ax_src = "namespace CaseProofs\naxiom thm_c1 : True\nend CaseProofs\n"
  let ax_dig = t08_sha256_utf8_hex(ax_src)
  let rs_ax = @ev.ReadStore::new()
  ignore(rs_ax.store_utf8(path="audit_fallback.mars", src))
  ignore(rs_ax.store_utf8(path="CaseProofs.lean", ax_src))
  let ev_ax = wb_t08_make_gate_evidence(
    "Row1",
    "CaseProofs.thm_c1",
    ["C1", "C2"],
    cur_tree,
    "audit_fallback.mars",
    src_digest,
    "CaseProofs.lean",
    ax_dig,
    tc_dig,
    "selune-lean4-prover",
    "2026-12-19T19:00:00Z",
    "2026-12-19T19:00:01Z",
  )
  let run_ax : IndependentCaseProverRun = {
    expected_envelope_sha256: ev_ax.proof_run_envelope_sha256,
    row_id: "Row1",
    proof_target: "CaseProofs.thm_c1",
    proof_source_path: "CaseProofs.lean",
    proof_source_sha256: ax_dig,
    verified_cases: ["C1", "C2"],
    prover_exit_code: 0,
    axioms_clean: true,
  }
  let rep_ax = extract_document_case_coverage(
    base_res,
    verified_evidence=[ev_ax],
    expected_tree_sha=cur_tree,
    expected_source_digest=src_digest,
    expected_toolchain_digest=tc_dig,
    gate_verifier=Some(gv),
    read_store=Some(rs_ax),
    attachment_store=Some(att),
    independent_prover_runs=[run_ax],
  )
  assert_false(rep_ax.ok)
  assert_eq(rep_ax.covered_cases, 0)
  assert_true(
    rep_ax.rejected_claims
      .join(" ")
      .contains("W2-11[proof-target-not-in-source]"),
  )
}
