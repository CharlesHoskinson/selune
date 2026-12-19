///|
/// Q04 MARS-side comprehensive test suite (`Q04-01`..`Q04-09`, positive + negative
/// controls wired directly against T01's Q02 evidence lattice).
///
/// Test #1 was written and verified failing against unmodified `11376c35`
/// BEFORE any production file edits.

///|
test "Q04 MARS pre-fix failing test: manifest cap clamping to Q02, NEEDS-RUN gate block, evidence-only, and dirty-tree release rejection" {
  let manifest : Q04PluginManifest = {
    tool_id: "quint-unified",
    backend: BackendKind::Quint,
    declared_max_level: Some(EvidenceLevel::L3),
    supports_exhaustive: false,
    supported_modes: ["simulation", "witness", "mutants"],
  }
  let clamped = match validate_and_clamp_q04_plugin(manifest) {
    Ok(c) => c
    Err(e) => fail("unexpected clamp error: " + e)
  }
  assert_eq(clamped.effective_max, EvidenceLevel::L1)
  assert_true(clamped.was_clamped)

  let plugins : Map[String, Q04ClampedPlugin] = Map([("quint-unified", clamped)])
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"

  // Q04-06: NEEDS-RUN blocks Gate
  let gate_nr = evaluate_q04_gate(
    tree,
    [("Q04-09", "quint-unified")],
    [("Q04-09", "quint-unified", Q04CoordinatorRowReport::NeedsRun("unexecuted"))],
    plugins,
    true,
  )
  assert_false(gate_nr.gate_passes)
  assert_eq(gate_nr.needs_run_rows, ["Q04-09"])

  // Q04-08: Dirty receipt blocks Release Gate
  let dirty_rec = Q04BackendReceiptCheck::new(
    row="Q04-09",
    tool_id="quint-unified",
    receipt_id="rcpt-dirty-1",
    backend=BackendKind::Quint,
    tree_sha=tree,
    dirty_count=1,
    dirty_paths=["libs/mars/src/checker/q04_backend_gate.mbt"],
    result_word_raw="passed",
    claimed_level=EvidenceLevel::L1,
  )
  let gate_dirty = evaluate_q04_gate(
    tree,
    [("Q04-09", "quint-unified")],
    [("Q04-09", "quint-unified", Q04CoordinatorRowReport::HasReceipt(dirty_rec))],
    plugins,
    true,
  )
  assert_false(gate_dirty.gate_passes)
  assert_eq(gate_dirty.dirty_rejected_rows, ["Q04-09"])
}

///|
test "Q04-02 & Q04-03 MARS: manifest validation, unconditional Q02 clamping across all Backend families, and negative control" {
  // Missing max_evidence_level rejected (Q04-02)
  assert_true(
    validate_and_clamp_q04_plugin({
      tool_id: "missing-lvl",
      backend: BackendKind::Quint,
      declared_max_level: None,
      supports_exhaustive: false,
      supported_modes: ["simulation"],
    })
      is Err(_),
  )

  // Empirical fuzz claiming L2 clamps to L0 (Q04-03)
  let fuzz = match
    validate_and_clamp_q04_plugin({
      tool_id: "fuzz-1",
      backend: BackendKind::Fuzz,
      declared_max_level: Some(EvidenceLevel::L2),
      supports_exhaustive: false,
      supported_modes: ["empirical"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  assert_eq(fuzz.core_cap, EvidenceLevel::L0)
  assert_eq(fuzz.effective_max, EvidenceLevel::L0)
  assert_true(fuzz.was_clamped)

  // Negative control: defective unclamped fuzz plugin fails verification
  let bad_fuzz : Q04ClampedPlugin = {
    ..fuzz,
    effective_max: EvidenceLevel::L2,
    was_clamped: false,
  }
  assert_true(verify_q04_clamped_plugin(bad_fuzz) is Err(_))
  assert_true(verify_q04_clamped_plugin(fuzz) is Ok(_))

  // lean_bv_decide and moon_prove claiming L3 clamp to L2 (NEVER L3)
  assert_eq(
    clamp_plugin_max_to_q02_cap(
      EvidenceLevel::L3,
      BackendKind::LeanBvDecide,
      SmtMode::Exhaustive,
      Some({
        ..Q02EvidenceReceipt::default(
          BackendKind::LeanBvDecide,
          EvidenceVerdict::Proved,
          "t",
          "s",
        ),
        declaration_name: "Foo.bar",
        axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
      }),
    ),
    EvidenceLevel::L2,
  )
  assert_eq(
    clamp_plugin_max_to_q02_cap(
      EvidenceLevel::L3,
      BackendKind::MoonProve,
      SmtMode::Unspecified,
      None,
    ),
    EvidenceLevel::L2,
  )
  assert_eq(
    clamp_plugin_max_to_q02_cap(
      EvidenceLevel::L3,
      BackendKind::Quint,
      SmtMode::Unspecified,
      None,
    ),
    EvidenceLevel::L1,
  )
}

///|
test "Q04-01, Q04-04..Q04-08 MARS: uniform receipt validation, NEEDS-RUN forbidden in Receipt, Gate/RunOpen prohibited, dirty tree rejected" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let mp = match
    validate_and_clamp_q04_plugin({
      tool_id: "moon-prove",
      backend: BackendKind::MoonProve,
      declared_max_level: Some(EvidenceLevel::L2),
      supports_exhaustive: true,
      supported_modes: ["exhaustive"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let plugins : Map[String, Q04ClampedPlugin] = Map([("moon-prove", mp)])

  // Clean passing receipt passes release Gate
  let ok_rec = Q04BackendReceiptCheck::new(
    row="Q04-01",
    tool_id="moon-prove",
    receipt_id="rcpt-mp-1",
    backend=BackendKind::MoonProve,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L2,
  )
  assert_eq(
    validate_q04_backend_receipt(ok_rec, "Q04-01", tree, mp),
    Ok(EvidenceVerdict::Proved),
  )
  let gate_ok = evaluate_q04_gate(
    tree,
    [("Q04-01", "moon-prove")],
    [("Q04-01", "moon-prove", Q04CoordinatorRowReport::HasReceipt(ok_rec))],
    plugins,
    true,
  )
  assert_true(gate_ok.gate_passes)

  // Q04-05 negative control: NEEDS-RUN inside Receipt result word rejected
  assert_true(
    validate_q04_backend_receipt(
      { ..ok_rec, result_word_raw: "NEEDS-RUN" },
      "Q04-01",
      tree,
      mp,
    )
      is Err(_),
  )

  // Q04-07 negative controls: Gate and RunOpen receipts rejected immediately
  assert_true(
    validate_q04_backend_receipt(
      { ..ok_rec, kind: Q04ReceiptKind::Gate },
      "Q04-01",
      tree,
      mp,
    )
      is Err(_),
  )
  assert_true(
    validate_q04_backend_receipt(
      { ..ok_rec, kind: Q04ReceiptKind::RunOpen },
      "Q04-01",
      tree,
      mp,
    )
      is Err(_),
  )
  let gate_bad_kind = evaluate_q04_gate(
    tree,
    [("Q04-01", "moon-prove")],
    [
      (
        "Q04-01",
        "moon-prove",
        Q04CoordinatorRowReport::HasReceipt({ ..ok_rec, kind: Q04ReceiptKind::Gate }),
      ),
    ],
    plugins,
    true,
  )
  assert_false(gate_bad_kind.gate_passes)
  assert_eq(gate_bad_kind.kind_rejected_rows, ["Q04-01"])

  // Q04-03 negative control: receipt escalating level to L3 on L2 plugin rejected
  let gate_escalated = evaluate_q04_gate(
    tree,
    [("Q04-01", "moon-prove")],
    [
      (
        "Q04-01",
        "moon-prove",
        Q04CoordinatorRowReport::HasReceipt({
          ..ok_rec,
          claimed_level: EvidenceLevel::L3,
        }),
      ),
    ],
    plugins,
    true,
  )
  assert_false(gate_escalated.gate_passes)
  assert_eq(gate_escalated.cap_rejected_rows, ["Q04-01"])

  // Q04-08 negative control: dirty_paths non-empty even when dirty_count == 0 rejected at release Gate
  let gate_dirty_paths = evaluate_q04_gate(
    tree,
    [("Q04-01", "moon-prove")],
    [
      (
        "Q04-01",
        "moon-prove",
        Q04CoordinatorRowReport::HasReceipt({
          ..ok_rec,
          dirty_count: 0,
          dirty_paths: ["dirty.mbt"],
        }),
      ),
    ],
    plugins,
    true,
  )
  assert_false(gate_dirty_paths.gate_passes)
  assert_eq(gate_dirty_paths.dirty_rejected_rows, ["Q04-01"])
}

///|
test "Q04-09 MARS: unified Quint plugin config validates and caps strictly at L1" {
  let ok_cfg : Q04QuintConfigSpec = {
    model_path: "libs/formal_bridge/spec/backend_interface.qnt",
    main_module: "backend_interface",
    invariants: ["inv_all"],
    reachability_witnesses: ["not_wit_q04_lifecycle"],
    mutant_paths: [
      "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
      "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
    ],
    seed: 42,
    max_samples: 1000,
    max_steps: 20,
    strict_mutants: true,
  }
  assert_eq(
    validate_q04_quint_config(ok_cfg, EvidenceLevel::L3),
    Ok(EvidenceLevel::L1),
  )
  assert_eq(
    validate_q04_quint_config(ok_cfg, EvidenceLevel::L0),
    Ok(EvidenceLevel::L0),
  )

  // Negative control: strict_mutants with empty mutant_paths rejected
  assert_true(
    validate_q04_quint_config(
      { ..ok_cfg, mutant_paths: [] },
      EvidenceLevel::L1,
    )
      is Err(_),
  )
  // Negative control: negative seed or non-positive steps rejected
  assert_true(
    validate_q04_quint_config({ ..ok_cfg, seed: -1 }, EvidenceLevel::L1)
      is Err(_),
  )
  assert_true(
    validate_q04_quint_config({ ..ok_cfg, max_steps: 0 }, EvidenceLevel::L1)
      is Err(_),
  )
}

///|
test "W2-01 MARS pre-fix failing test: per-run cap rejects bounded CBMC L2 and unaudited Lean L3" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let cbmc = match
    validate_and_clamp_q04_plugin({
      tool_id: "cbmc-dual",
      backend: BackendKind::Cbmc,
      declared_max_level: Some(EvidenceLevel::L2),
      supports_exhaustive: true,
      supported_modes: ["bounded", "exhaustive"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let lean = match
    validate_and_clamp_q04_plugin({
      tool_id: "lean-strict",
      backend: BackendKind::Lean,
      declared_max_level: Some(EvidenceLevel::L3),
      supports_exhaustive: true,
      supported_modes: ["exhaustive"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let plugins : Map[String, Q04ClampedPlugin] = Map([
    ("cbmc-dual", cbmc),
    ("lean-strict", lean),
  ])

  // Negative control 1: bounded CBMC receipt with NO exhaustive fields claiming L2 MUST be rejected
  let cbmc_bounded_rec = Q04BackendReceiptCheck::new(
    row="Q04-03",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L2,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Bounded,
  )
  assert_true(
    validate_q04_backend_receipt(cbmc_bounded_rec, "Q04-03", tree, cbmc)
      is Err(_),
  )
  let gate_cbmc_bounded = evaluate_q04_gate(
    tree,
    [("Q04-03", "cbmc-dual")],
    [("Q04-03", "cbmc-dual", Q04CoordinatorRowReport::HasReceipt(cbmc_bounded_rec))],
    plugins,
    true,
  )
  assert_false(gate_cbmc_bounded.gate_passes)
  assert_eq(gate_cbmc_bounded.cap_rejected_rows, ["Q04-03"])

  // Negative control 2: Lean receipt without strict axiom audit or audited goals claiming L3 MUST be rejected
  let lean_unaudited_rec = Q04BackendReceiptCheck::new(
    row="Q04-03",
    backend=BackendKind::Lean,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L3,
    plan_mode=SmtMode::Exhaustive,
    recorded_mode=SmtMode::Exhaustive,
  )
  assert_true(
    validate_q04_backend_receipt(lean_unaudited_rec, "Q04-03", tree, lean)
      is Err(_),
  )
  let lean_empty_goals_rec = Q04BackendReceiptCheck::new(
    row="Q04-03",
    backend=BackendKind::Lean,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L3,
    strict_axiom_audit_passed=true,
    audited_goals=[],
    axioms_audit=Some(["propext"]),
  )
  assert_true(
    validate_q04_backend_receipt(lean_empty_goals_rec, "Q04-03", tree, lean)
      is Err(_),
  )

  // Negative control 3: plan requests Bounded while CBMC receipt claims Exhaustive with all fields -> MUST reject L2!
  let exh_cbmc_fields : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    cbmc_unwinding_assertions_enabled: Some(true),
    cbmc_unwinding_assertions_passed: Some(true),
  }
  let cbmc_plan_mismatch = Q04BackendReceiptCheck::new(
    row="Q04-03",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L2,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Exhaustive,
    smt_fields=exh_cbmc_fields,
  )
  assert_true(
    validate_q04_backend_receipt(cbmc_plan_mismatch, "Q04-03", tree, cbmc)
      is Err(_),
  )

  // Positive control 1: CBMC exhaustive run with all exhaustive fields -> L2 accepted!
  let cbmc_exh_ok = Q04BackendReceiptCheck::new(
    row="Q04-03",
    tool_id="cbmc-dual",
    receipt_id="rcpt-cbmc-exh-1",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L2,
    plan_mode=SmtMode::Exhaustive,
    recorded_mode=SmtMode::Exhaustive,
    smt_fields=exh_cbmc_fields,
  )
  assert_eq(
    validate_q04_backend_receipt(cbmc_exh_ok, "Q04-03", tree, cbmc),
    Ok(EvidenceVerdict::Proved),
  )

  // Positive control 2: Lean strict run with strict axiom audit & non-empty audited goals -> L3 accepted!
  let lean_ok = Q04BackendReceiptCheck::new(
    row="Q04-03",
    tool_id="lean-strict",
    receipt_id="rcpt-lean-ok-1",
    backend=BackendKind::Lean,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L3,
    strict_axiom_audit_passed=true,
    audited_goals=["FormalBridgeProofs.coreClampPluginMaxLevel"],
    axioms_audit=Some(["propext", "Quot.sound"]),
  )
  assert_eq(
    validate_q04_backend_receipt(lean_ok, "Q04-03", tree, lean),
    Ok(EvidenceVerdict::Proved),
  )
}

///|
test "W2-02 MARS pre-fix failing test: unique receipt binding and exact tool_id match reject reused receipt across two same-family plugins" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let cbmc_a = match
    validate_and_clamp_q04_plugin({
      tool_id: "cbmc-a",
      backend: BackendKind::Cbmc,
      declared_max_level: Some(EvidenceLevel::L1),
      supports_exhaustive: false,
      supported_modes: ["bounded"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let cbmc_b = match
    validate_and_clamp_q04_plugin({
      tool_id: "cbmc-b",
      backend: BackendKind::Cbmc,
      declared_max_level: Some(EvidenceLevel::L1),
      supports_exhaustive: false,
      supported_modes: ["bounded"],
    }) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  let plugins : Map[String, Q04ClampedPlugin] = Map([
    ("cbmc-a", cbmc_a),
    ("cbmc-b", cbmc_b),
  ])
  let shared_rec = Q04BackendReceiptCheck::new(
    row="Q04-W2-02",
    tool_id="cbmc",
    receipt_id="rcpt-shared-1",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L1,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Bounded,
  )
  // Reusing one family-named receipt across both cbmc-a and cbmc-b MUST NOT pass gate!
  let gate_dup = evaluate_q04_gate(
    tree,
    [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
    [
      ("Q04-W2-02", "cbmc-a", Q04CoordinatorRowReport::HasReceipt(shared_rec)),
      ("Q04-W2-02", "cbmc-b", Q04CoordinatorRowReport::HasReceipt(shared_rec)),
    ],
    plugins,
    true,
  )
  assert_false(gate_dup.gate_passes)
  assert_eq(gate_dup.passed_count, 0)

  // Dirty request paired with clean receipt metadata MUST be rejected at release Gate!
  let dirty_req_clean_rec = Q04BackendReceiptCheck::new(
    row="Q04-W2-02",
    tool_id="cbmc-a",
    receipt_id="rcpt-dirty-req-1",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    dirty_count=0,
    dirty_paths=[],
    request_dirty_count=1,
    request_dirty_paths=["dirty.c"],
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L1,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Bounded,
  )
  let gate_dirty_req = evaluate_q04_gate(
    tree,
    [("Q04-W2-02", "cbmc-a")],
    [
      (
        "Q04-W2-02",
        "cbmc-a",
        Q04CoordinatorRowReport::HasReceipt(dirty_req_clean_rec),
      ),
    ],
    plugins,
    true,
  )
  assert_false(gate_dirty_req.gate_passes)
  assert_eq(gate_dirty_req.dirty_rejected_rows, ["Q04-W2-02"])

  // Positive control: two distinct uniquely bound clean receipts -> BOTH pass!
  let rec_a = Q04BackendReceiptCheck::new(
    row="Q04-W2-02",
    tool_id="cbmc-a",
    receipt_id="rcpt-cbmc-a-1",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L1,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Bounded,
  )
  let rec_b = Q04BackendReceiptCheck::new(
    row="Q04-W2-02",
    tool_id="cbmc-b",
    receipt_id="rcpt-cbmc-b-1",
    backend=BackendKind::Cbmc,
    tree_sha=tree,
    result_word_raw="proved",
    claimed_level=EvidenceLevel::L1,
    plan_mode=SmtMode::Bounded,
    recorded_mode=SmtMode::Bounded,
  )
  let gate_ok = evaluate_q04_gate(
    tree,
    [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
    [
      ("Q04-W2-02", "cbmc-a", Q04CoordinatorRowReport::HasReceipt(rec_a)),
      ("Q04-W2-02", "cbmc-b", Q04CoordinatorRowReport::HasReceipt(rec_b)),
    ],
    plugins,
    true,
  )
  assert_true(gate_ok.gate_passes)
  assert_eq(gate_ok.passed_count, 2)
}

///|
test "W2-03 MARS: verify_q04_quint_execution rejects partial execution, omitted phases, and tool errors" {
  let cfg : Q04QuintConfigSpec = {
    model_path: "libs/formal_bridge/spec/backend_interface.qnt",
    main_module: "backend_interface",
    invariants: ["inv_all", "inv_cap"],
    reachability_witnesses: ["not_wit_q04_lifecycle"],
    mutant_paths: ["libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt"],
    seed: 42,
    max_samples: 1000,
    max_steps: 20,
    strict_mutants: true,
  }
  let ok_tc : Q04QuintStepRecord = {
    target_name: cfg.model_path,
    exit_code: 0,
    stdout: "",
    stderr: "",
    timed_out: false,
  }
  let ok_inv1 : Q04QuintStepRecord = {
    target_name: "inv_all",
    exit_code: 0,
    stdout: "[ok] No violation found",
    stderr: "",
    timed_out: false,
  }
  let ok_inv2 : Q04QuintStepRecord = {
    target_name: "inv_cap",
    exit_code: 0,
    stdout: "[ok] No violation found",
    stderr: "",
    timed_out: false,
  }
  let ok_wit : Q04QuintStepRecord = {
    target_name: "not_wit_q04_lifecycle",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }
  let ok_mut : Q04QuintStepRecord = {
    target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }
  // Partial execution (only 1 invariant, 0 witnesses, 0 mutants) -> Err!
  assert_true(
    verify_q04_quint_execution(cfg, Some(ok_tc), [ok_inv1], [], []) is Err(_),
  )
  // Omitted typecheck phase -> Err!
  assert_true(
    verify_q04_quint_execution(cfg, None, [ok_inv1, ok_inv2], [ok_wit], [ok_mut])
      is Err(_),
  )
  // Witness exit 1 with parse/tool error (no [violation]) -> ToolError!
  let bad_wit : Q04QuintStepRecord = {
    target_name: "not_wit_q04_lifecycle",
    exit_code: 1,
    stdout: "",
    stderr: "error: [QNT404] Name not found",
    timed_out: false,
  }
  assert_eq(
    verify_q04_quint_execution(
      cfg,
      Some(ok_tc),
      [ok_inv1, ok_inv2],
      [bad_wit],
      [ok_mut],
    ),
    Ok(EvidenceVerdict::ToolError),
  )
  // Full complete seeded run -> Passed!
  assert_eq(
    verify_q04_quint_execution(
      cfg,
      Some(ok_tc),
      [ok_inv1, ok_inv2],
      [ok_wit],
      [ok_mut],
    ),
    Ok(EvidenceVerdict::Passed),
  )
}
