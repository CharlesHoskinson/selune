///|
/// Q04 Auditor / Backend Plugin Interface comprehensive test suite
/// (`Q04-01`..`Q04-09`, positive + negative controls for every requirement).
///
/// Pre-fix test #1 was written and verified failing against unmodified `11376c35`
/// BEFORE any production code edits.

///|
/// Reusable mock Backend plugin for deterministic Q04 testing (supports both
/// compliant formal/empirical plugins and adversarial rogue negative controls).
priv struct StubBackendPlugin {
  plugin_manifest : BackendPluginManifest
  emit_kind : BackendReceiptKind
  emit_role : BackendIssuerRole
  emit_verdict : EvidenceVerdict
  emit_level : LatticeLevel
  override_row : String?
  override_tree : String?
  override_backend : String?
  emit_per_goal_axioms : Array[BackendGoalAxioms]
  emit_extensions : Array[BackendExtensionSlot]
}

///|
impl Backend for StubBackendPlugin with manifest(self) {
  self.plugin_manifest
}

///|
impl Backend for StubBackendPlugin with invoke(self, req) {
  let row = match self.override_row {
    Some(r) => r
    None => req.row
  }
  let tree = match self.override_tree {
    Some(t) => t
    None => req.tree
  }
  let backend_name = match self.override_backend {
    Some(b) => b
    None => self.plugin_manifest.tool_id
  }
  BackendReceipt::create(
    kind=self.emit_kind,
    result=self.emit_verdict,
    evidence_level=self.emit_level,
    tree~,
    dirty_count=req.dirty_count,
    dirty_paths=req.dirty_paths,
    row~,
    method_name=req.method_name,
    backend=backend_name,
    checker_digest=req.checker_digest,
    toolchain_digest=req.toolchain_digest,
    limits=req.limits,
    reads=req.reads,
    per_goal_axioms=self.emit_per_goal_axioms,
    issuer={ id: self.plugin_manifest.tool_id, role: self.emit_role },
    provenance={
      started_at: "2026-12-19T06:00:00Z",
      finished_at: "2026-12-19T06:00:01Z",
      exit_code: if self.emit_verdict.is_passing() { 0 } else { 1 },
      tool: self.plugin_manifest.tool_id,
      command: [self.plugin_manifest.tool_id, req.target_path],
      host: "tyr",
    },
    extensions=self.emit_extensions,
  )
}

///|
fn q04_make_stub(
  tool_id : String,
  family : BackendFamily,
  declared_max : LatticeLevel?,
  modes : Array[BackendMode],
  emit_verdict? : EvidenceVerdict = VerdictProved,
  emit_level? : LatticeLevel = TierL2,
  emit_kind? : BackendReceiptKind = Evidence,
  emit_role? : BackendIssuerRole = BackendLane,
  override_row? : String? = None,
  override_tree? : String? = None,
  override_backend? : String? = None,
  emit_per_goal_axioms? : Array[BackendGoalAxioms] = [],
  emit_extensions? : Array[BackendExtensionSlot] = [],
) -> StubBackendPlugin {
  {
    plugin_manifest: {
      tool_id,
      backend_family: family,
      max_evidence_level: declared_max,
      supported_modes: modes,
      plugin_version: "1.0.0",
    },
    emit_kind,
    emit_role,
    emit_verdict,
    emit_level,
    override_row,
    override_tree,
    override_backend,
    emit_per_goal_axioms,
    emit_extensions,
  }
}

///|
fn q04_sample_request(
  row : String,
  tool_id : String,
  tree : String,
  dirty_count? : Int = 0,
  dirty_paths? : Array[String] = [],
) -> BackendRequest {
  {
    row,
    backend_tool_id: tool_id,
    tree,
    dirty_count,
    dirty_paths,
    method_name: "formal-check",
    mode: ModeExhaustive,
    checker_digest: sha256_utf8_hex("checker-v1"),
    toolchain_digest: sha256_utf8_hex("toolchain-v1"),
    target_path: "libs/formal_bridge/backend_interface.mbt",
    limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
    reads: [
      {
        path: "libs/formal_bridge/backend_interface.mbt",
        sha256: sha256_utf8_hex("src-v1"),
      },
    ],
  }
}

///|
test "Q04 pre-fix failing test: uniform Backend interface, cap clamping, prove-all NEEDS-RUN, evidence-only, dirty-tree rejection, and Quint plugin" {
  let tree_sha = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let tc_digest = sha256_utf8_hex("toolchain-v1")
  let chk_digest = sha256_utf8_hex("checker-v1")

  // Q04-02 + Q04-03 + Q04-09: Unified Quint plugin claiming L3 MUST clamp to L1
  let quint_cfg = QuintPluginConfig::new(
    model_path="libs/formal_bridge/spec/backend_interface.qnt",
    main_module="backend_interface",
    invariants=["inv_all"],
    reachability_witnesses=["not_wit_q04_lifecycle"],
    mutant_paths=[
      "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
      "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
    ],
  )
  let quint_plugin = QuintBackendPlugin::new(
    tool_id="quint-unified",
    config=quint_cfg,
    declared_max=LatticeLevel::TierL3,
    executor=fn(cfg, _req) {
      QuintPhaseOutcome::from_steps(
        typecheck_step=Some({
          phase: PhaseTypecheck,
          target_name: cfg.model_path,
          exit_code: 0,
          stdout: "",
          stderr: "",
          timed_out: false,
        }),
        invariant_steps=[
          {
            phase: PhaseInvariant,
            target_name: "inv_all",
            exit_code: 0,
            stdout: "[ok] No violation found",
            stderr: "",
            timed_out: false,
          },
        ],
        witness_steps=[
          {
            phase: PhaseWitness,
            target_name: "not_wit_q04_lifecycle",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
        ],
        mutant_steps=[
          {
            phase: PhaseMutant,
            target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
          {
            phase: PhaseMutant,
            target_name: "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
        ],
        started_at="2026-12-19T06:00:00Z",
        finished_at="2026-12-19T06:00:01Z",
        host="tyr",
      )
    },
  )
  let registry = BackendRegistry::new()
  let reg = match registry.register(quint_plugin) {
    Ok(r) => r
    Err(e) => fail("unexpected registration error: " + e.to_string())
  }
  assert_eq(reg.effective_max, LatticeLevel::TierL1)
  assert_true(reg.was_clamped)

  // Q04-01 + Q04-04 + Q04-05 + Q04-06: prove-all with one executed row and one unrun row
  let plan : ProveAllPlan = {
    tree: tree_sha,
    dirty_count: 0,
    dirty_paths: [],
    toolchain_digest: tc_digest,
    items: [
      {
        row: "Q04-09",
        backend_tool_id: "quint-unified",
        method_name: "quint-sim-witness-mutant",
        mode: BackendMode::ModeSimulation,
        target_path: "libs/formal_bridge/spec/backend_interface.qnt",
        checker_digest: chk_digest,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads: [],
      },
      {
        row: "Q04-01",
        backend_tool_id: "lean-strict-unregistered",
        method_name: "lean-kernel",
        mode: BackendMode::ModeExhaustive,
        target_path: "spec/Q04.lean",
        checker_digest: chk_digest,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads: [],
      },
    ],
  }
  let report = match run_prove_all(registry, plan) {
    Ok(r) => r
    Err(e) => fail("unexpected prove-all error: " + e.to_string())
  }
  assert_eq(report.entries.length(), 2)
  assert_eq(report.entries[0].status.status_label(), "passed")
  assert_eq(report.entries[1].status.status_label(), "NEEDS-RUN")

  // Q04-06: Gate MUST NOT pass when NEEDS-RUN is present
  let gate = evaluate_stage_gate(
    report,
    [("Q04-09", "quint-unified"), ("Q04-01", "lean-strict-unregistered")],
    registry,
  )
  assert_false(gate.gate_passes)
  assert_eq(gate.needs_run_rows, ["Q04-01"])

  // Q04-05 negative control: NEEDS-RUN is NEVER accepted as a Receipt verdict word
  assert_true(
    parse_evidence_verdict_strict("NEEDS-RUN") is Err(BackendError::NeedsRunForbiddenInReceipt),
  )

  // Q04-07 + Q04-08: Dirty tree receipt rejected at Release Gate
  let dirty_plan : ProveAllPlan = {
    tree: tree_sha,
    dirty_count: 1,
    dirty_paths: ["libs/formal_bridge/backend_interface.mbt"],
    toolchain_digest: tc_digest,
    items: [plan.items[0]],
  }
  let dirty_report = match run_prove_all(registry, dirty_plan) {
    Ok(r) => r
    Err(e) => fail("unexpected dirty prove-all error: " + e.to_string())
  }
  let rel_gate = evaluate_release_gate(
    dirty_report,
    [("Q04-09", "quint-unified")],
    registry,
  )
  assert_false(rel_gate.gate_passes)
  assert_eq(rel_gate.dirty_rejected_rows, ["Q04-09"])
}

///|
test "Q04-01: uniform Backend interface returns silverfire-evidence/2 receipt and rejects bespoke/multi-row responses" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let registry = BackendRegistry::new()
  let lean_bv = q04_make_stub(
    "lean-bv-plugin",
    FamilyLeanBvDecide,
    Some(TierL2),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL2,
    emit_per_goal_axioms=[
      {
        goal: "Silverfire.bv_goal",
        axioms: ["propext", "Silverfire.bv_goal._native.bv_decide.ax_1_1"],
      },
    ],
  )
  let fuzz = q04_make_stub(
    "fuzz-plugin",
    FamilyFuzz,
    Some(TierL0),
    [ModeEmpirical],
    emit_verdict=VerdictPassed,
    emit_level=TierL0,
  )
  let reg_bv = match registry.register(lean_bv) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(registry.register(fuzz) is Ok(_))

  // Positive: formal and empirical plugins both return valid silverfire-evidence/2 Receipts
  let req_bv = q04_sample_request("Q04-01", "lean-bv-plugin", tree)
  let inv_bv = match registry.invoke(req_bv) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_eq(inv_bv.receipt.schema, SILVERFIRE_EVIDENCE_SCHEMA_V2)
  assert_eq(inv_bv.receipt.kind, Evidence)
  assert_eq(inv_bv.receipt.row, "Q04-01")
  assert_eq(inv_bv.receipt.backend, "lean-bv-plugin")
  assert_eq(inv_bv.receipt.tree, tree)
  assert_eq(inv_bv.receipt.result, VerdictProved)
  assert_true(inv_bv.receipt.verify_self_digest() is Ok(_))

  // Round-trip canonical JSON parsing
  let json_bv = inv_bv.receipt.to_canonical_json()
  let parsed_bv = match validate_raw_backend_response_json(req_bv, reg_bv, json_bv) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_eq(parsed_bv.receipt, inv_bv.receipt)

  // All 10 canonical evidence verdict words parse; non-canonical words fail
  let all_words = [
    "proved", "passed", "failed", "disproved", "counterexample", "timeout",
    "unknown", "unsupported", "cancelled", "tool-error",
  ]
  for w in all_words {
    assert_true(parse_evidence_verdict_strict(w) is Ok(_))
  }
  assert_true(parse_evidence_verdict_strict("waived") is Err(InvalidVerdictWord(_)))
  assert_true(parse_evidence_verdict_strict("NEEDS-RUN") is Err(NeedsRunForbiddenInReceipt))

  // Negative control 1: bespoke verdict object rejected
  let bespoke_json = "{\"verdict\":\"green\",\"ok\":true}"
  assert_true(
    validate_raw_backend_response_json(req_bv, reg_bv, bespoke_json)
      is Err(NonConformingResponse(_)),
  )

  // Negative control 2: multi-row aggregate payload rejected
  let multi_row_json = "{\"schema\":\"silverfire-evidence/2\",\"rows\":[\"Q04-01\",\"Q04-02\"],\"result\":\"proved\"}"
  assert_true(
    validate_raw_backend_response_json(req_bv, reg_bv, multi_row_json)
      is Err(NonConformingResponse(_)),
  )

  // Negative control 3: comma-joined multi-row key rejected
  assert_true(
    registry.invoke(q04_sample_request("Q04-01,Q04-02", "lean-bv-plugin", tree))
      is Err(InvalidField(field="row", ..)),
  )

  // Negative control 4: mismatched row or tree in returned receipt rejected
  let wrong_row_plugin = q04_make_stub(
    "wrong-row",
    FamilyMoonProve,
    Some(TierL2),
    [ModeExhaustive],
    override_row=Some("Q04-99"),
  )
  assert_true(registry.register(wrong_row_plugin) is Ok(_))
  assert_true(
    registry.invoke(q04_sample_request("Q04-01", "wrong-row", tree))
      is Err(RequestReceiptMismatch(field="row", ..)),
  )

  // Negative control 5: tampered self-digest rejected
  let tampered = json_bv.replace(old="\"proved\"", new="\"passed\"")
  assert_true(
    validate_raw_backend_response_json(req_bv, reg_bv, tampered)
      is Err(DigestMismatch(..)),
  )
}

///|
test "Q04-02: plugin manifest requires valid max_evidence_level and rejects missing/unknown levels" {
  // Positive: valid JSON manifest declaring L2
  let valid_json = "{\"tool_id\":\"moon-prove-v1\",\"backend_family\":\"moon_prove\",\"max_evidence_level\":\"L2\",\"supported_modes\":[\"exhaustive\"],\"plugin_version\":\"1.0.0\"}"
  let parsed = match parse_backend_plugin_manifest_json(valid_json) {
    Ok(m) => m
    Err(e) => fail(e.to_string())
  }
  assert_eq(parsed.max_evidence_level, Some(TierL2))
  let reg = match validate_and_clamp_plugin_manifest(parsed) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(reg.declared_max, TierL2)
  assert_eq(reg.effective_max, TierL2)
  assert_false(reg.was_clamped)

  // Negative control 1: JSON manifest omitting max_evidence_level rejected
  let missing_lvl_json = "{\"tool_id\":\"bad-plugin\",\"backend_family\":\"quint\",\"supported_modes\":[\"simulation\"]}"
  assert_true(
    parse_backend_plugin_manifest_json(missing_lvl_json)
      is Err(MissingMaxEvidenceLevel("bad-plugin")),
  )

  // Negative control 2: struct manifest with None max_evidence_level rejected
  let missing_struct : BackendPluginManifest = {
    tool_id: "missing-struct",
    backend_family: FamilyQuint,
    max_evidence_level: None,
    supported_modes: [ModeSimulation],
    plugin_version: "1.0.0",
  }
  assert_true(
    validate_and_clamp_plugin_manifest(missing_struct)
      is Err(MissingMaxEvidenceLevel("missing-struct")),
  )

  // Negative control 3: invalid / unknown evidence levels rejected
  let bad_l4 = "{\"tool_id\":\"bad-l4\",\"backend_family\":\"lean\",\"max_evidence_level\":\"L4\",\"supported_modes\":[\"exhaustive\"]}"
  assert_true(
    parse_backend_plugin_manifest_json(bad_l4)
      is Err(InvalidEvidenceLevel("L4")),
  )
  let bad_word = "{\"tool_id\":\"bad-word\",\"backend_family\":\"lean\",\"max_evidence_level\":\"high\",\"supported_modes\":[\"exhaustive\"]}"
  assert_true(
    parse_backend_plugin_manifest_json(bad_word)
      is Err(InvalidEvidenceLevel("high")),
  )

  // Negative control 4: unknown backend family rejected
  let bad_fam = "{\"tool_id\":\"magic\",\"backend_family\":\"magic_oracle\",\"max_evidence_level\":\"L3\",\"supported_modes\":[\"exhaustive\"]}"
  assert_true(
    parse_backend_plugin_manifest_json(bad_fam)
      is Err(InvalidBackendFamily("magic_oracle")),
  )
}

///|
test "Q04-03: core unconditionally clamps plugin max_evidence_level to Q02 Backend cap" {
  // Positive 1: Quint declaring L3 clamps to L1
  let r_quint = match
    validate_and_clamp_plugin_manifest({
      tool_id: "quint-l3",
      backend_family: FamilyQuint,
      max_evidence_level: Some(TierL3),
      supported_modes: [ModeSimulation],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_quint.core_cap, TierL1)
  assert_eq(r_quint.effective_max, TierL1)
  assert_true(r_quint.was_clamped)

  // Positive 2: Empirical fuzz declaring L2 clamps to L0
  let r_fuzz = match
    validate_and_clamp_plugin_manifest({
      tool_id: "fuzz-l2",
      backend_family: FamilyFuzz,
      max_evidence_level: Some(TierL2),
      supported_modes: [ModeEmpirical],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_fuzz.core_cap, TierL0)
  assert_eq(r_fuzz.effective_max, TierL0)
  assert_true(r_fuzz.was_clamped)

  // Positive 3: lean_bv_decide and moon_prove declaring L3 clamp to L2 (NEVER L3)
  let r_bv = match
    validate_and_clamp_plugin_manifest({
      tool_id: "bv-l3",
      backend_family: FamilyLeanBvDecide,
      max_evidence_level: Some(TierL3),
      supported_modes: [ModeExhaustive],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_bv.effective_max, TierL2)
  assert_true(r_bv.was_clamped)

  let r_mp = match
    validate_and_clamp_plugin_manifest({
      tool_id: "mp-l3",
      backend_family: FamilyMoonProve,
      max_evidence_level: Some(TierL3),
      supported_modes: [ModeExhaustive],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_mp.effective_max, TierL2)
  assert_true(r_mp.was_clamped)

  // Positive 4: Bounded-only CBMC declaring L3 clamps to L1; exhaustive CBMC clamps to L2
  let r_cbmc_b = match
    validate_and_clamp_plugin_manifest({
      tool_id: "cbmc-b",
      backend_family: FamilyCbmc,
      max_evidence_level: Some(TierL3),
      supported_modes: [ModeBounded],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_cbmc_b.effective_max, TierL1)
  let r_cbmc_e = match
    validate_and_clamp_plugin_manifest({
      tool_id: "cbmc-e",
      backend_family: FamilyCbmc,
      max_evidence_level: Some(TierL3),
      supported_modes: [ModeExhaustive],
      plugin_version: "1.0.0",
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(r_cbmc_e.effective_max, TierL2)

  // Negative control 1: defective registry accepting fuzz at L2 fails cap verification
  let defective_fuzz_reg : RegisteredBackendPlugin = {
    ..r_fuzz,
    effective_max: TierL2,
    was_clamped: false,
  }
  assert_true(
    verify_registered_plugin_cap(defective_fuzz_reg)
      is Err(PluginCapViolation(_)),
  )
  assert_true(verify_registered_plugin_cap(r_fuzz) is Ok(_))

  // Negative control 2: plugin returning receipt above clamped effective_max rejected
  let registry = BackendRegistry::new()
  let rogue_bv = q04_make_stub(
    "rogue-bv",
    FamilyLeanBvDecide,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[
      {
        goal: "Silverfire.rogue_bv",
        axioms: ["propext", "Silverfire.rogue_bv._native.bv_decide.ax_1_1"],
      },
    ],
  )
  let reg_rogue = match registry.register(rogue_bv) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(reg_rogue.effective_max, TierL2)
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  assert_true(
    registry.invoke(q04_sample_request("Q04-03", "rogue-bv", tree))
      is Err(EvidenceLevelExceedsCap(claimed=TierL3, effective_cap=TierL2)),
  )
}

///|
test "Q04-04 & Q04-05 & Q04-06: prove-all uniform orchestration, NEEDS-RUN reporting, and fail-closed Gate" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let stale_tree = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let tc = sha256_utf8_hex("tc-v1")
  let chk = sha256_utf8_hex("chk-v1")

  let registry = BackendRegistry::new()
  let lean_p = q04_make_stub(
    "lean-strict",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[
      { goal: "Silverfire.r1", axioms: ["propext", "Quot.sound"] },
    ],
    emit_extensions=[
      { key: "x-q04.strict_axiom_audit", value: ExtBool(true) },
    ],
  )
  let mp_p = q04_make_stub(
    "moon-prove",
    FamilyMoonProve,
    Some(TierL2),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL2,
  )
  assert_true(registry.register(lean_p) is Ok(_))
  assert_true(registry.register(mp_p) is Ok(_))

  let plan : ProveAllPlan = {
    tree,
    dirty_count: 0,
    dirty_paths: [],
    toolchain_digest: tc,
    items: [
      {
        row: "R-1",
        backend_tool_id: "lean-strict",
        method_name: "lean-kernel",
        mode: ModeExhaustive,
        target_path: "spec/R1.lean",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads: [],
      },
      {
        row: "R-2",
        backend_tool_id: "moon-prove",
        method_name: "moon-prove-dual",
        mode: ModeExhaustive,
        target_path: "libs/formal_bridge/proofs/kernel.mbt",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads: [],
      },
    ],
  }

  // Positive: full multi-Backend prove-all passes audit and release Gate
  let full_rep = match run_prove_all(registry, plan) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(
    audit_coordinator_status_report(
      full_rep,
      [("R-1", "lean-strict"), ("R-2", "moon-prove")],
      tree,
    )
      is Ok(_),
  )
  assert_true(audit_prove_all_raw_json(full_rep.to_canonical_json(), tree) is Ok(_))
  let rel_ok = evaluate_release_gate(
    full_rep,
    [("R-1", "lean-strict"), ("R-2", "moon-prove")],
    registry,
  )
  assert_true(rel_ok.gate_passes)
  assert_eq(rel_ok.passed_count, 2)

  // Q04-04 negative control: bespoke aggregate verdict JSON rejected
  let custom_json = "{\"custom_verdict\":\"ALL_GREEN\",\"rows\":2}"
  assert_true(
    audit_prove_all_raw_json(custom_json, tree)
      is Err(CoordinatorAuditFailed(_)),
  )

  // Q04-04 negative control: bypassed uniform interface rejected
  let bypassed_rep : CoordinatorStatusReport = {
    ..full_rep,
    invoked_via_uniform_interface: false,
  }
  assert_true(
    audit_coordinator_status_report(
      bypassed_rep,
      [("R-1", "lean-strict"), ("R-2", "moon-prove")],
      tree,
    )
      is Err(CoordinatorAuditFailed(_)),
  )
  let gate_bypass = evaluate_stage_gate(
    bypassed_rep,
    [("R-1", "lean-strict"), ("R-2", "moon-prove")],
    registry,
  )
  assert_false(gate_bypass.gate_passes)

  // Q04-05 positive: receipt only on stale_tree => active tree reports NEEDS-RUN
  let stale_inv = match
    registry.invoke(q04_sample_request("R-1", "lean-strict", stale_tree)) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  let stale_report = match
    build_coordinator_status_report(
      tree,
      [("R-1", "lean-strict")],
      [stale_inv.receipt],
      registry,
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(stale_report.entries.length(), 1)
  assert_true(stale_report.entries[0].status.is_needs_run())
  assert_eq(stale_report.entries[0].status.status_label(), "NEEDS-RUN")

  // Q04-05 negative control: omitting required check fails audit AND blocks Gate
  let omitted_report : CoordinatorStatusReport = {
    tree,
    entries: [full_rep.entries[0]],
    invoked_via_uniform_interface: true,
  }
  assert_true(
    audit_coordinator_status_report(
      omitted_report,
      [("R-1", "lean-strict"), ("R-2", "moon-prove")],
      tree,
    )
      is Err(CoordinatorAuditFailed(_)),
  )
  let gate_omitted = evaluate_stage_gate(
    omitted_report,
    [("R-1", "lean-strict"), ("R-2", "moon-prove")],
    registry,
  )
  assert_false(gate_omitted.gate_passes)
  assert_eq(gate_omitted.needs_run_rows, ["R-2"])

  // Q04-06 negative control: deferred run -> NEEDS-RUN blocks stage Gate
  let partial_rep = match
    run_prove_all(registry, plan, execute_tools=Some(["lean-strict"])) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let gate_partial = evaluate_stage_gate(
    partial_rep,
    [("R-1", "lean-strict"), ("R-2", "moon-prove")],
    registry,
  )
  assert_false(gate_partial.gate_passes)
  assert_eq(gate_partial.needs_run_rows, ["R-2"])

  // Q04-06 negative control: inconclusive verdict (timeout) NEVER passes Gate
  let timeout_p = q04_make_stub(
    "slow-solver",
    FamilyCbmc,
    Some(TierL1),
    [ModeBounded],
    emit_verdict=VerdictTimeout,
    emit_level=TierL1,
  )
  assert_true(registry.register(timeout_p) is Ok(_))
  let timeout_rep = match
    run_prove_all(registry, {
      tree,
      dirty_count: 0,
      dirty_paths: [],
      toolchain_digest: tc,
      items: [
        {
          row: "R-TO",
          backend_tool_id: "slow-solver",
          method_name: "cbmc",
          mode: ModeBounded,
          target_path: "c.c",
          checker_digest: chk,
          limits: { timeout_s: 10, memory_mb: None, cpu_cores: None },
          reads: [],
        },
      ],
    }) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let gate_to = evaluate_stage_gate(
    timeout_rep,
    [("R-TO", "slow-solver")],
    registry,
  )
  assert_false(gate_to.gate_passes)
  assert_eq(gate_to.failed_rows, ["R-TO"])
}

///|
test "Q04-07: Backend interface strictly prohibits gate and run-open receipts" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let registry = BackendRegistry::new()

  let rogue_gate = q04_make_stub(
    "rogue-gate-plugin",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_kind=Gate,
    emit_role=BackendLane,
  )
  let rogue_run_open = q04_make_stub(
    "rogue-runopen-plugin",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_kind=RunOpen,
    emit_role=BackendLane,
  )
  let rogue_coord_role = q04_make_stub(
    "rogue-coord-role",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_kind=Evidence,
    emit_role=MasterCoordinator,
  )
  assert_true(registry.register(rogue_gate) is Ok(_))
  assert_true(registry.register(rogue_run_open) is Ok(_))
  assert_true(registry.register(rogue_coord_role) is Ok(_))

  // Negative controls: Gate, RunOpen, and MasterCoordinator receipts rejected immediately
  assert_true(
    registry.invoke(q04_sample_request("Q04-07", "rogue-gate-plugin", tree))
      is Err(ForbiddenReceiptKind(kind="gate", ..)),
  )
  assert_true(
    registry.invoke(q04_sample_request("Q04-07", "rogue-runopen-plugin", tree))
      is Err(ForbiddenReceiptKind(kind="run-open", ..)),
  )
  assert_true(
    registry.invoke(q04_sample_request("Q04-07", "rogue-coord-role", tree))
      is Err(ForbiddenReceiptKind(kind="evidence", issuer_role="master-coordinator")),
  )
}

///|
test "Q04-08: release Gate accepts clean tree (dirty_count == 0) and rejects dirty count > 0 or non-empty dirty paths" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let registry = BackendRegistry::new()
  let mp = q04_make_stub(
    "mp-clean",
    FamilyMoonProve,
    Some(TierL2),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL2,
  )
  assert_true(registry.register(mp) is Ok(_))

  // Positive: dirty_count == 0 and dirty_paths == []
  let clean_inv = match
    registry.invoke(q04_sample_request("Q04-08", "mp-clean", tree, dirty_count=0)) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_true(verify_release_receipt_clean_tree(clean_inv.receipt) is Ok(_))

  // Negative control 1: dirty_count == 1 rejected at release Gate
  let dirty_count_req = q04_sample_request(
    "Q04-08",
    "mp-clean",
    tree,
    dirty_count=1,
  )
  let dirty_count_inv = match registry.invoke(dirty_count_req) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_true(
    verify_release_receipt_clean_tree(dirty_count_inv.receipt)
      is Err(DirtyTreeRejected(dirty_count=1, ..)),
  )
  let rep_dirty = match
    build_coordinator_status_report(
      tree,
      [("Q04-08", "mp-clean")],
      [dirty_count_inv.receipt],
      registry,
      planned_requests=Map([("Q04-08\u0000mp-clean", dirty_count_req)]),
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let rel_dirty = evaluate_release_gate(
    rep_dirty,
    [("Q04-08", "mp-clean")],
    registry,
  )
  assert_false(rel_dirty.gate_passes)
  assert_eq(rel_dirty.dirty_rejected_rows, ["Q04-08"])

  // Negative control 2: dirty_count == 0 with non-empty dirty_paths rejected at release Gate
  let dirty_path_inv = match
    registry.invoke(
      q04_sample_request(
        "Q04-08",
        "mp-clean",
        tree,
        dirty_count=0,
        dirty_paths=["libs/formal_bridge/receipt.mbt"],
      ),
    ) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_true(dirty_path_inv.receipt.dirty_count >= 1)
  assert_true(
    verify_release_receipt_clean_tree(dirty_path_inv.receipt)
      is Err(DirtyTreeRejected(..)),
  )

  // Negative control 3: negative dirty_count rejected at receipt creation
  assert_true(
    registry.invoke(q04_sample_request("Q04-08", "mp-clean", tree, dirty_count=-1))
      is Err(InvalidField(field="dirty_count", ..)),
  )
}

///|
test "Q04-09: unified Quint plugin config shares seed/bounds, caps at L1, enforces strict mutants, and rejects legacy runners" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let cfg = QuintPluginConfig::new(
    model_path="libs/formal_bridge/spec/backend_interface.qnt",
    main_module="backend_interface",
    invariants=["inv_all"],
    reachability_witnesses=["not_wit_q04_lifecycle"],
    mutant_paths=[
      "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
      "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
    ],
    seed=1337,
    max_samples=250,
    max_steps=15,
    strict_mutants=true,
  )
  assert_true(cfg.validate() is Ok(_))

  // Positive: simulation, witness, and mutant argv builders share identical seed & bounds
  let sim_argv = build_quint_simulation_argv(cfg, "inv_all")
  let wit_argv = build_quint_witness_argv(cfg, "not_wit_q04_lifecycle")
  let mut_argv = build_quint_mutant_argv(
    cfg,
    "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
    "mutant_q04_03_unclamped_cap",
    "inv_all",
  )
  assert_eq(sim_argv[7], "1337")
  assert_eq(wit_argv[7], "1337")
  assert_eq(mut_argv[7], "1337")
  assert_eq(sim_argv[9], "250")
  assert_eq(wit_argv[9], "250")
  assert_eq(mut_argv[9], "250")
  assert_eq(sim_argv[11], "15")
  assert_eq(wit_argv[11], "15")
  assert_eq(mut_argv[11], "15")

  // Positive: unified plugin output passes audit_quint_runner_output and stays <= L1
  let registry = BackendRegistry::new()
  let q_ok = QuintBackendPlugin::new(
    tool_id="quint-unified",
    config=cfg,
    declared_max=TierL3,
    executor=fn(c, _r) {
      QuintPhaseOutcome::from_steps(
        typecheck_step=Some({
          phase: PhaseTypecheck,
          target_name: c.model_path,
          exit_code: 0,
          stdout: "",
          stderr: "",
          timed_out: false,
        }),
        invariant_steps=[
          {
            phase: PhaseInvariant,
            target_name: "inv_all",
            exit_code: 0,
            stdout: "[ok] No violation found",
            stderr: "",
            timed_out: false,
          },
        ],
        witness_steps=[
          {
            phase: PhaseWitness,
            target_name: "not_wit_q04_lifecycle",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
        ],
        mutant_steps=[
          {
            phase: PhaseMutant,
            target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
          {
            phase: PhaseMutant,
            target_name: "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
            exit_code: 1,
            stdout: "[violation] Found an issue",
            stderr: "error: Invariant violated",
            timed_out: false,
          },
        ],
        started_at="2026-12-19T06:00:00Z",
        finished_at="2026-12-19T06:00:02Z",
        host="tyr",
      )
    },
  )
  let reg = match registry.register(q_ok) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_eq(reg.effective_max, TierL1)
  let inv = match
    registry.invoke(q04_sample_request("Q04-09", "quint-unified", tree)) {
    Ok(v) => v
    Err(e) => fail(e.to_string())
  }
  assert_eq(inv.receipt.result, VerdictPassed)
  assert_eq(inv.receipt.evidence_level, TierL1)
  assert_true(
    audit_quint_runner_output(cfg, inv.receipt.to_canonical_json()) is Ok(_),
  )

  let ok_tc : QuintStepOutcome = {
    phase: PhaseTypecheck,
    target_name: cfg.model_path,
    exit_code: 0,
    stdout: "",
    stderr: "",
    timed_out: false,
  }
  let ok_inv : QuintStepOutcome = {
    phase: PhaseInvariant,
    target_name: "inv_all",
    exit_code: 0,
    stdout: "[ok] No violation found",
    stderr: "",
    timed_out: false,
  }
  let ok_wit : QuintStepOutcome = {
    phase: PhaseWitness,
    target_name: "not_wit_q04_lifecycle",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }
  let mut1_killed : QuintStepOutcome = {
    phase: PhaseMutant,
    target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }
  let mut2_killed : QuintStepOutcome = {
    phase: PhaseMutant,
    target_name: "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }

  // Negative control 1: surviving mutant under strict_mutants => Failed
  let v_surv = classify_quint_phase_verdict(
    cfg,
    QuintPhaseOutcome::from_steps(
      typecheck_step=Some(ok_tc),
      invariant_steps=[ok_inv],
      witness_steps=[ok_wit],
      mutant_steps=[
        mut1_killed,
        {
          phase: PhaseMutant,
          target_name: "libs/formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
          exit_code: 0,
          stdout: "[ok] No violation found",
          stderr: "",
          timed_out: false,
        },
      ],
      started_at="2026-12-19T06:00:00Z",
      finished_at="2026-12-19T06:00:02Z",
      host="tyr",
    ),
  )
  assert_eq(v_surv, VerdictFailed)

  // Negative control 2: unreached witness => Failed
  let v_unreached = classify_quint_phase_verdict(
    cfg,
    QuintPhaseOutcome::from_steps(
      typecheck_step=Some(ok_tc),
      invariant_steps=[ok_inv],
      witness_steps=[
        {
          phase: PhaseWitness,
          target_name: "not_wit_q04_lifecycle",
          exit_code: 0,
          stdout: "[ok] No violation found",
          stderr: "",
          timed_out: false,
        },
      ],
      mutant_steps=[mut1_killed, mut2_killed],
      started_at="2026-12-19T06:00:00Z",
      finished_at="2026-12-19T06:00:02Z",
      host="tyr",
    ),
  )
  assert_eq(v_unreached, VerdictFailed)

  // Negative control 3: invariant counterexample => Counterexample
  let v_cex = classify_quint_phase_verdict(
    cfg,
    QuintPhaseOutcome::from_steps(
      typecheck_step=Some(ok_tc),
      invariant_steps=[
        {
          phase: PhaseInvariant,
          target_name: "inv_all",
          exit_code: 1,
          stdout: "[violation] Found an issue",
          stderr: "error: Invariant violated",
          timed_out: false,
        },
      ],
      witness_steps=[ok_wit],
      mutant_steps=[mut1_killed, mut2_killed],
      started_at="2026-12-19T06:00:00Z",
      finished_at="2026-12-19T06:00:02Z",
      host="tyr",
    ),
  )
  assert_eq(v_cex, VerdictCounterexample)

  // Negative control 4: legacy duplicate Quint runner with divergent seed rejected
  let divergent_cfg = QuintPluginConfig::new(
    model_path=cfg.model_path,
    main_module=cfg.main_module,
    invariants=cfg.invariants,
    seed=9999,
    max_samples=250,
    max_steps=15,
  )
  assert_true(
    audit_quint_runner_output(divergent_cfg, inv.receipt.to_canonical_json())
      is Err(LegacyQuintRunnerRejected(_)),
  )

  // Negative control 5: bespoke legacy Quint JSON rejected
  let legacy_json = "{\"runner\":\"old_quint.sh\",\"seed\":123,\"ok\":true}"
  assert_true(
    audit_quint_runner_output(cfg, legacy_json)
      is Err(LegacyQuintRunnerRejected(_)),
  )

  // Negative control 6: invalid config rejected
  let bad_cfg = QuintPluginConfig::new(
    model_path="",
    main_module="m",
    invariants=["inv"],
  )
  assert_true(bad_cfg.validate() is Err(QuintConfigInvalid(_)))
}

///|
test "W2-01 pre-fix failing test: per-run evidence cap rejects bounded CBMC L2, unaudited Lean L3, and plan/receipt mode mismatch" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let registry = BackendRegistry::new()

  // Negative control 1: CBMC plugin registered as supporting BOTH bounded & exhaustive
  // submits L2 on a bounded run with NO exhaustive fields -> MUST REJECT!
  let cbmc_dual_bounded = q04_make_stub(
    "cbmc-dual-bounded",
    FamilyCbmc,
    Some(TierL2),
    [ModeBounded, ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL2,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("bounded") },
    ],
  )
  assert_true(registry.register(cbmc_dual_bounded) is Ok(_))
  let req_cbmc_bounded : BackendRequest = {
    ..q04_sample_request("Q04-03", "cbmc-dual-bounded", tree),
    mode: ModeBounded,
  }
  assert_true(
    registry.invoke(req_cbmc_bounded)
      is Err(EvidenceLevelExceedsCap(claimed=TierL2, effective_cap=TierL1)),
  )

  // Negative control 2a: Lean plugin submits L3 WITHOUT strict axiom audit -> MUST REJECT!
  let lean_no_audit = q04_make_stub(
    "lean-no-audit",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[{ goal: "FormalBridgeProofs.coreClampPluginMaxLevel", axioms: ["propext"] }],
  )
  assert_true(registry.register(lean_no_audit) is Ok(_))
  assert_true(
    registry.invoke(q04_sample_request("Q04-03", "lean-no-audit", tree))
      is Err(EvidenceLevelExceedsCap(claimed=TierL3, effective_cap=TierL0)),
  )

  // Negative control 2b: Lean plugin submits L3 WITH strict audit flag but EMPTY audited goals -> MUST REJECT!
  let lean_empty_goals = q04_make_stub(
    "lean-empty-goals",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[],
    emit_extensions=[
      { key: "x-q04.strict_axiom_audit", value: ExtBool(true) },
    ],
  )
  assert_true(registry.register(lean_empty_goals) is Ok(_))
  assert_true(
    registry.invoke(q04_sample_request("Q04-03", "lean-empty-goals", tree))
      is Err(EvidenceLevelExceedsCap(claimed=TierL3, effective_cap=TierL0)),
  )

  // Negative control 2c: Lean plugin submits L3 with sorryAx in audited goals -> MUST REJECT!
  let lean_sorry = q04_make_stub(
    "lean-sorry",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[{ goal: "FormalBridgeProofs.bad", axioms: ["sorryAx"] }],
    emit_extensions=[
      { key: "x-q04.strict_axiom_audit", value: ExtBool(true) },
    ],
  )
  assert_true(registry.register(lean_sorry) is Ok(_))
  assert_true(
    registry.invoke(q04_sample_request("Q04-03", "lean-sorry", tree))
      is Err(EvidenceLevelExceedsCap(claimed=TierL3, effective_cap=TierL0)),
  )

  // Negative control 3: Plan requests ModeBounded while CBMC receipt claims exhaustive L2 -> MUST REJECT!
  let cbmc_claims_exh = q04_make_stub(
    "cbmc-plan-bounded",
    FamilyCbmc,
    Some(TierL2),
    [ModeBounded, ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL2,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("exhaustive") },
      { key: "x-q02.unwinding_assertions_enabled", value: ExtBool(true) },
      { key: "x-q02.unwinding_assertions_passed", value: ExtBool(true) },
    ],
  )
  assert_true(registry.register(cbmc_claims_exh) is Ok(_))
  let req_plan_bounded : BackendRequest = {
    ..q04_sample_request("Q04-03", "cbmc-plan-bounded", tree),
    mode: ModeBounded,
  }
  assert_true(
    registry.invoke(req_plan_bounded)
      is Err(EvidenceLevelExceedsCap(claimed=TierL2, effective_cap=TierL1)),
  )

  // Positive control 1: CBMC exhaustive run with all exhaustive fields -> L2 ACCEPTED!
  let req_plan_exh : BackendRequest = {
    ..q04_sample_request("Q04-03", "cbmc-plan-bounded", tree),
    mode: ModeExhaustive,
  }
  let ok_cbmc = match registry.invoke(req_plan_exh) {
    Ok(v) => v
    Err(e) => fail("expected exhaustive CBMC L2 to succeed, got: " + e.to_string())
  }
  assert_eq(ok_cbmc.effective_cap, TierL2)
  assert_eq(ok_cbmc.receipt.evidence_level, TierL2)

  // Positive control 2: Lean strict run with strict axiom audit & non-empty audited goals -> L3 ACCEPTED!
  let lean_ok = q04_make_stub(
    "lean-strict-ok",
    FamilyLean,
    Some(TierL3),
    [ModeExhaustive],
    emit_verdict=VerdictProved,
    emit_level=TierL3,
    emit_per_goal_axioms=[
      {
        goal: "FormalBridgeProofs.coreClampPluginMaxLevel",
        axioms: ["propext", "Quot.sound"],
      },
    ],
    emit_extensions=[
      { key: "x-q04.strict_axiom_audit", value: ExtBool(true) },
    ],
  )
  assert_true(registry.register(lean_ok) is Ok(_))
  let ok_lean = match registry.invoke(q04_sample_request("Q04-03", "lean-strict-ok", tree)) {
    Ok(v) => v
    Err(e) => fail("expected strict audited Lean L3 to succeed, got: " + e.to_string())
  }
  assert_eq(ok_lean.effective_cap, TierL3)
  assert_eq(ok_lean.receipt.evidence_level, TierL3)

  // Negative control 4 (imported receipt path): imported bounded CBMC L2 and unaudited Lean L3 rejected at Gate!
  let imported_cbmc_bad = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL2,
      tree~,
      dirty_count=0,
      row="Q04-IMP-1",
      method_name="cbmc",
      backend="cbmc-dual-bounded",
      checker_digest=sha256_utf8_hex("chk"),
      toolchain_digest=sha256_utf8_hex("tc"),
      limits={ timeout_s: 60, memory_mb: None, cpu_cores: None },
      issuer={ id: "cbmc-dual-bounded", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "cbmc",
        command: ["cbmc"],
        host: "tyr",
      },
      extensions=[
        { key: "x-q04.recorded_mode", value: ExtString("bounded") },
      ],
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let imported_lean_bad = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL3,
      tree~,
      dirty_count=0,
      row="Q04-IMP-2",
      method_name="lean",
      backend="lean-no-audit",
      checker_digest=sha256_utf8_hex("chk"),
      toolchain_digest=sha256_utf8_hex("tc"),
      limits={ timeout_s: 60, memory_mb: None, cpu_cores: None },
      issuer={ id: "lean-no-audit", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "lean",
        command: ["lean"],
        host: "tyr",
      },
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let imp_req_cbmc : BackendRequest = {
    row: "Q04-IMP-1",
    backend_tool_id: "cbmc-dual-bounded",
    tree,
    dirty_count: 0,
    dirty_paths: [],
    method_name: "cbmc",
    mode: ModeBounded,
    checker_digest: sha256_utf8_hex("chk"),
    toolchain_digest: sha256_utf8_hex("tc"),
    target_path: "src/kernel.c",
    limits: { timeout_s: 60, memory_mb: None, cpu_cores: None },
    reads: [],
  }
  let imp_req_lean : BackendRequest = {
    row: "Q04-IMP-2",
    backend_tool_id: "lean-no-audit",
    tree,
    dirty_count: 0,
    dirty_paths: [],
    method_name: "lean",
    mode: ModeExhaustive,
    checker_digest: sha256_utf8_hex("chk"),
    toolchain_digest: sha256_utf8_hex("tc"),
    target_path: "src/Proof.lean",
    limits: { timeout_s: 60, memory_mb: None, cpu_cores: None },
    reads: [],
  }
  // Importer itself rejects over-capped receipts when independent planned requests are supplied
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-IMP-1", "cbmc-dual-bounded"), ("Q04-IMP-2", "lean-no-audit")],
      [imported_cbmc_bad, imported_lean_bad],
      registry,
      planned_requests=Map([
        ("Q04-IMP-1\u0000cbmc-dual-bounded", imp_req_cbmc),
        ("Q04-IMP-2\u0000lean-no-audit", imp_req_lean),
      ]),
    )
      is Err(EvidenceLevelExceedsCap(..)),
  )
  // Gate itself also rejects over-capped imported entries with planned_request bound
  let imp_rep : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-IMP-1",
        backend_tool_id: "cbmc-dual-bounded",
        tree,
        status: Recorded(imported_cbmc_bad),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: Some(imp_req_cbmc),
      },
      {
        row: "Q04-IMP-2",
        backend_tool_id: "lean-no-audit",
        tree,
        status: Recorded(imported_lean_bad),
        effective_cap: Some(TierL2),
        planned_mode: ModeExhaustive,
        planned_request: Some(imp_req_lean),
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let imp_gate = evaluate_release_gate(
    imp_rep,
    [("Q04-IMP-1", "cbmc-dual-bounded"), ("Q04-IMP-2", "lean-no-audit")],
    registry,
  )
  assert_false(imp_gate.gate_passes)
  assert_eq(imp_gate.cap_rejected_rows, ["Q04-IMP-1", "Q04-IMP-2"])
}

///|
test "W2-02 pre-fix failing test: exact tool_id binding, unique receipt consumption, live registration, no dirty/input mismatch, no ambiguous duplicates" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let chk = sha256_utf8_hex("checker-v1")
  let tc = sha256_utf8_hex("toolchain-v1")
  let reads : Array[BackendReadEntry] = [
    { path: "src/kernel.c", sha256: sha256_utf8_hex("kernel-c-v1") },
  ]
  let registry = BackendRegistry::new()
  let cbmc_a = q04_make_stub(
    "cbmc-a",
    FamilyCbmc,
    Some(TierL1),
    [ModeBounded],
    emit_verdict=VerdictProved,
    emit_level=TierL1,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("bounded") },
    ],
  )
  let cbmc_b = q04_make_stub(
    "cbmc-b",
    FamilyCbmc,
    Some(TierL1),
    [ModeBounded],
    emit_verdict=VerdictProved,
    emit_level=TierL1,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("bounded") },
    ],
  )
  let reg_a = match registry.register(cbmc_a) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(registry.register(cbmc_b) is Ok(_))

  // Negative control 1: ONE family-named receipt ("cbmc") MUST NOT satisfy cbmc-a or cbmc-b!
  let family_rec = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL1,
      tree~,
      dirty_count=0,
      row="Q04-W2-02",
      method_name="cbmc-bounded",
      backend="cbmc",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
      reads~,
      issuer={ id: "cbmc", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "cbmc",
        command: ["cbmc", "src/kernel.c"],
        host: "tyr",
      },
      extensions=[
        { key: "x-q04.recorded_mode", value: ExtString("bounded") },
      ],
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let fam_report = match
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
      [family_rec],
      registry,
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(fam_report.entries[0].status.is_needs_run())
  assert_true(fam_report.entries[1].status.is_needs_run())
  let fam_gate = evaluate_release_gate(
    fam_report,
    [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
    registry,
  )
  assert_false(fam_gate.gate_passes)
  assert_eq(fam_gate.passed_count, 0)
  assert_eq(fam_gate.needs_run_rows.length(), 2)

  // Family alias also rejected directly at request validation
  let req_a : BackendRequest = {
    row: "Q04-W2-02",
    backend_tool_id: "cbmc-a",
    tree,
    dirty_count: 0,
    dirty_paths: [],
    method_name: "cbmc-bounded",
    mode: ModeBounded,
    checker_digest: chk,
    toolchain_digest: tc,
    target_path: "src/kernel.c",
    limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
    reads,
  }
  assert_true(
    validate_backend_receipt_for_request(req_a, reg_a, family_rec)
      is Err(RequestReceiptMismatch(field="backend", ..)),
  )

  // Negative control 2: unregistered tool with entry-supplied cap MUST BE REJECTED at Gate!
  let unreg_rec = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL2,
      tree~,
      dirty_count=0,
      row="Q04-UNREG",
      method_name="moon-prove",
      backend="unregistered-tool",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: None, cpu_cores: None },
      issuer={ id: "unregistered-tool", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "unregistered-tool",
        command: ["unregistered-tool"],
        host: "tyr",
      },
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let unreg_report : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-UNREG",
        backend_tool_id: "unregistered-tool",
        tree,
        status: Recorded(unreg_rec),
        effective_cap: Some(TierL2),
        planned_mode: ModeExhaustive,
        planned_request: None,
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let unreg_gate = evaluate_stage_gate(
    unreg_report,
    [("Q04-UNREG", "unregistered-tool")],
    registry,
  )
  assert_false(unreg_gate.gate_passes)

  // Negative control 3: ambiguous duplicate receipts matching ONE planned invocation MUST REJECT!
  let rec_a_1 = match registry.invoke(req_a) {
    Ok(v) => v.receipt
    Err(e) => fail(e.to_string())
  }
  let rec_a_2 = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL1,
      tree~,
      dirty_count=0,
      row="Q04-W2-02",
      method_name="cbmc-bounded",
      backend="cbmc-a",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
      reads~,
      issuer={ id: "cbmc-a", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:02Z",
        finished_at: "2026-12-19T06:00:03Z",
        exit_code: 0,
        tool: "cbmc-a",
        command: ["cbmc-a", "src/kernel.c"],
        host: "tyr",
      },
      extensions=[
        { key: "x-q04.recorded_mode", value: ExtString("bounded") },
      ],
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02", "cbmc-a")],
      [rec_a_1, rec_a_2],
      registry,
    )
      is Err(CoordinatorAuditFailed(_)),
  )

  // Negative control 4: dirty request paired with clean receipt metadata MUST REJECT!
  let dirty_req : BackendRequest = {
    ..req_a,
    dirty_count: 1,
    dirty_paths: ["src/kernel.c"],
  }
  assert_true(
    validate_backend_receipt_for_request(dirty_req, reg_a, rec_a_1)
      is Err(RequestReceiptMismatch(field="dirty_state", ..)),
  )

  // Negative control 5: mismatched checker, method, toolchain, or reads MUST REJECT!
  assert_true(
    validate_backend_receipt_for_request(
      { ..req_a, checker_digest: sha256_utf8_hex("checker-v2") },
      reg_a,
      rec_a_1,
    )
      is Err(RequestReceiptMismatch(field="checker_digest", ..)),
  )
  assert_true(
    validate_backend_receipt_for_request(
      { ..req_a, method_name: "other-method" },
      reg_a,
      rec_a_1,
    )
      is Err(RequestReceiptMismatch(field="method", ..)),
  )
  assert_true(
    validate_backend_receipt_for_request(
      { ..req_a, toolchain_digest: sha256_utf8_hex("toolchain-v2") },
      reg_a,
      rec_a_1,
    )
      is Err(RequestReceiptMismatch(field="toolchain_digest", ..)),
  )
  assert_true(
    validate_backend_receipt_for_request(
      {
        ..req_a,
        reads: [
          { path: "src/kernel.c", sha256: sha256_utf8_hex("kernel-c-v2") },
        ],
      },
      reg_a,
      rec_a_1,
    )
      is Err(RequestReceiptMismatch(field="reads", ..)),
  )

  // Positive control: two distinct tools in the same family with two distinct uniquely bound clean receipts
  // and independent planned requests -> BOTH credited cleanly!
  let req_b : BackendRequest = { ..req_a, backend_tool_id: "cbmc-b" }
  let rec_b = match registry.invoke(req_b) {
    Ok(v) => v.receipt
    Err(e) => fail(e.to_string())
  }
  // Without independent planned_requests, importer MUST fail closed!
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
      [rec_a_1, rec_b],
      registry,
    )
      is Err(MissingPlannedRequest(..)),
  )
  let ok_rep = match
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
      [rec_a_1, rec_b],
      registry,
      planned_requests=Map([
        ("Q04-W2-02\u0000cbmc-a", req_a),
        ("Q04-W2-02\u0000cbmc-b", req_b),
      ]),
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let ok_gate = evaluate_release_gate(
    ok_rep,
    [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
    registry,
  )
  assert_true(ok_gate.gate_passes)
  assert_eq(ok_gate.passed_count, 2)

  // Negative control 6: dirty plan paired with clean receipt rejected at import AND release Gate!
  let dirty_plan : ProveAllPlan = {
    tree,
    dirty_count: 1,
    dirty_paths: ["src/kernel.c"],
    toolchain_digest: tc,
    items: [
      {
        row: "Q04-W2-02",
        backend_tool_id: "cbmc-a",
        method_name: "cbmc-bounded",
        mode: ModeBounded,
        target_path: "src/kernel.c",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads,
      },
    ],
  }
  assert_true(
    build_coordinator_status_report_for_plan(dirty_plan, [rec_a_1], registry)
      is Err(RequestReceiptMismatch(field="dirty_state", ..)),
  )
  // Also direct Gate evaluation with dirty planned_request paired with clean receipt MUST reject!
  let forged_dirty_req_report : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-W2-02",
        backend_tool_id: "cbmc-a",
        tree,
        status: Recorded(rec_a_1),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: Some(dirty_req),
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let forged_dirty_gate = evaluate_release_gate(
    forged_dirty_req_report,
    [("Q04-W2-02", "cbmc-a")],
    registry,
  )
  assert_false(forged_dirty_gate.gate_passes)
  assert_eq(forged_dirty_gate.dirty_rejected_rows, ["Q04-W2-02"])

  // Negative control 7: ONE receipt reused across two report entries MUST NOT credit both at Gate!
  let dup_use_report : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-W2-02",
        backend_tool_id: "cbmc-a",
        tree,
        status: Recorded(rec_a_1),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: Some(req_a),
      },
      {
        row: "Q04-W2-02",
        backend_tool_id: "cbmc-b",
        tree,
        status: Recorded(rec_a_1),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: Some(req_b),
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let dup_use_gate = evaluate_release_gate(
    dup_use_report,
    [("Q04-W2-02", "cbmc-a"), ("Q04-W2-02", "cbmc-b")],
    registry,
  )
  assert_false(dup_use_gate.gate_passes)
  assert_eq(dup_use_gate.passed_count, 1)
}

///|
test "W2-03 pre-fix failing test: Quint partial execution, omitted phases, and non-zero tool errors MUST fail" {
  let cfg = QuintPluginConfig::new(
    model_path="libs/formal_bridge/spec/backend_interface.qnt",
    main_module="backend_interface",
    invariants=["inv_all", "inv_cap"],
    reachability_witnesses=["not_wit_q04_lifecycle"],
    mutant_paths=[
      "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
    ],
    seed=42,
    max_samples=1000,
    max_steps=20,
    strict_mutants=true,
    mode=QuintUnifiedAll,
  )
  let ok_tc : QuintStepOutcome = {
    phase: PhaseTypecheck,
    target_name: cfg.model_path,
    exit_code: 0,
    stdout: "",
    stderr: "",
    timed_out: false,
  }
  let ok_inv1 : QuintStepOutcome = {
    phase: PhaseInvariant,
    target_name: "inv_all",
    exit_code: 0,
    stdout: "[ok] No violation found",
    stderr: "",
    timed_out: false,
  }
  let ok_inv2 : QuintStepOutcome = {
    phase: PhaseInvariant,
    target_name: "inv_cap",
    exit_code: 0,
    stdout: "[ok] No violation found",
    stderr: "",
    timed_out: false,
  }
  let ok_wit : QuintStepOutcome = {
    phase: PhaseWitness,
    target_name: "not_wit_q04_lifecycle",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }
  let ok_mut : QuintStepOutcome = {
    phase: PhaseMutant,
    target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
    exit_code: 1,
    stdout: "[violation] Found an issue",
    stderr: "error: Invariant violated",
    timed_out: false,
  }

  // Negative control 1: config requires 2 invariants + 1 witness + 1 mutant,
  // but only 1 invariant checked and passed (0 witnesses, 0 mutants) -> MUST FAIL!
  let partial_outcome = QuintPhaseOutcome::from_steps(
    typecheck_step=Some(ok_tc),
    invariant_steps=[ok_inv1],
    witness_steps=[],
    mutant_steps=[],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, partial_outcome), VerdictFailed)

  // Negative control 2a: witness exits 1 with parse/tool error (NO [violation] diagnostic) -> tool-error, NEVER passed!
  let bad_wit_outcome = QuintPhaseOutcome::from_steps(
    typecheck_step=Some(ok_tc),
    invariant_steps=[ok_inv1, ok_inv2],
    witness_steps=[
      {
        phase: PhaseWitness,
        target_name: "not_wit_q04_lifecycle",
        exit_code: 1,
        stdout: "",
        stderr: "error: [QNT404] Name 'not_wit_q04_lifecycle' not found\nerror: Argument error",
        timed_out: false,
      },
    ],
    mutant_steps=[ok_mut],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, bad_wit_outcome), VerdictToolError)

  // Negative control 2b: mutant exits 1 with parse/file error (NO [violation] diagnostic) -> tool-error, NEVER killed!
  let bad_mut_outcome = QuintPhaseOutcome::from_steps(
    typecheck_step=Some(ok_tc),
    invariant_steps=[ok_inv1, ok_inv2],
    witness_steps=[ok_wit],
    mutant_steps=[
      {
        phase: PhaseMutant,
        target_name: "libs/formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
        exit_code: 1,
        stdout: "",
        stderr: "error: file does not exist",
        timed_out: false,
      },
    ],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, bad_mut_outcome), VerdictToolError)

  // Negative control 3a: omitted typecheck phase -> MUST FAIL!
  let no_tc_outcome = QuintPhaseOutcome::from_steps(
    typecheck_step=None,
    invariant_steps=[ok_inv1, ok_inv2],
    witness_steps=[ok_wit],
    mutant_steps=[ok_mut],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, no_tc_outcome), VerdictFailed)

  // Negative control 3b: omitted mutant phase -> MUST FAIL!
  let no_mut_outcome = QuintPhaseOutcome::from_steps(
    typecheck_step=Some(ok_tc),
    invariant_steps=[ok_inv1, ok_inv2],
    witness_steps=[ok_wit],
    mutant_steps=[],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, no_mut_outcome), VerdictFailed)

  // Negative control 3c: aggregate non-zero exit_code even with passing steps -> tool-error!
  let nonzero_agg : QuintPhaseOutcome = {
    ..QuintPhaseOutcome::from_steps(
      typecheck_step=Some(ok_tc),
      invariant_steps=[ok_inv1, ok_inv2],
      witness_steps=[ok_wit],
      mutant_steps=[ok_mut],
      started_at="2026-12-19T06:00:00Z",
      finished_at="2026-12-19T06:00:01Z",
      host="tyr",
    ),
    exit_code: 1,
  }
  assert_eq(classify_quint_phase_verdict(cfg, nonzero_agg), VerdictToolError)

  // Positive control: full seeded Quint run with all configured phases, invariants,
  // witnesses, and strict mutants present and matching expected diagnostics -> VerdictPassed!
  let full_ok = QuintPhaseOutcome::from_steps(
    typecheck_step=Some(ok_tc),
    invariant_steps=[ok_inv1, ok_inv2],
    witness_steps=[ok_wit],
    mutant_steps=[ok_mut],
    started_at="2026-12-19T06:00:00Z",
    finished_at="2026-12-19T06:00:01Z",
    host="tyr",
  )
  assert_eq(classify_quint_phase_verdict(cfg, full_ok), VerdictPassed)
}

///|
test "W2-02 r3: planned_request=None and wrong-method/wrong-toolchain receipts strictly refused at gate credit" {
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let chk = sha256_utf8_hex("checker-v1")
  let tc = sha256_utf8_hex("toolchain-v1")
  let other_tc = sha256_utf8_hex("toolchain-v2-stale")
  let reads : Array[BackendReadEntry] = [
    { path: "src/kernel.c", sha256: sha256_utf8_hex("kernel-c-v1") },
  ]
  let registry = BackendRegistry::new()
  let cbmc_a = q04_make_stub(
    "cbmc-a",
    FamilyCbmc,
    Some(TierL1),
    [ModeBounded],
    emit_verdict=VerdictProved,
    emit_level=TierL1,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("bounded") },
    ],
  )
  let cbmc_b = q04_make_stub(
    "cbmc-b",
    FamilyCbmc,
    Some(TierL1),
    [ModeBounded],
    emit_verdict=VerdictProved,
    emit_level=TierL1,
    emit_extensions=[
      { key: "x-q04.recorded_mode", value: ExtString("bounded") },
    ],
  )
  assert_true(registry.register(cbmc_a) is Ok(_))
  assert_true(registry.register(cbmc_b) is Ok(_))

  let req_a : BackendRequest = {
    row: "Q04-W2-02-R3",
    backend_tool_id: "cbmc-a",
    tree,
    dirty_count: 0,
    dirty_paths: [],
    method_name: "cbmc-bounded",
    mode: ModeBounded,
    checker_digest: chk,
    toolchain_digest: tc,
    target_path: "src/kernel.c",
    limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
    reads,
  }
  let req_b : BackendRequest = { ..req_a, backend_tool_id: "cbmc-b" }
  let rec_a = match registry.invoke(req_a) {
    Ok(v) => v.receipt
    Err(e) => fail(e.to_string())
  }
  let rec_b = match registry.invoke(req_b) {
    Ok(v) => v.receipt
    Err(e) => fail(e.to_string())
  }

  // Clean same-row/same-tool/same-tree receipt for a DIFFERENT method and DIFFERENT toolchain
  let wrong_method_rec = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL1,
      tree~,
      dirty_count=0,
      row="Q04-W2-02-R3",
      method_name="cbmc-wrong-method",
      backend="cbmc-a",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
      reads~,
      issuer={ id: "cbmc-a", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "cbmc",
        command: ["cbmc", "src/kernel.c"],
        host: "tyr",
      },
      extensions=[
        { key: "x-q04.recorded_mode", value: ExtString("bounded") },
      ],
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  let wrong_tc_rec = match
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictProved,
      evidence_level=TierL1,
      tree~,
      dirty_count=0,
      row="Q04-W2-02-R3",
      method_name="cbmc-bounded",
      backend="cbmc-a",
      checker_digest=chk,
      toolchain_digest=other_tc,
      limits={ timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
      reads~,
      issuer={ id: "cbmc-a", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "cbmc",
        command: ["cbmc", "src/kernel.c"],
        host: "tyr",
      },
      extensions=[
        { key: "x-q04.recorded_mode", value: ExtString("bounded") },
      ],
    ) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }

  // Negative 1: planned_request=None in CoordinatorStatusReport MUST be refused at release & stage gate!
  let unplanned_report : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-W2-02-R3",
        backend_tool_id: "cbmc-a",
        tree,
        status: Recorded(wrong_method_rec),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: None,
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let rel_unplanned = evaluate_release_gate(
    unplanned_report,
    [("Q04-W2-02-R3", "cbmc-a")],
    registry,
  )
  assert_false(rel_unplanned.gate_passes)
  assert_eq(rel_unplanned.passed_count, 0)
  assert_true(
    rel_unplanned.reasons
    .iter()
    .any(fn(r) { r.contains("missing-planned-request") }),
  )
  let stage_unplanned = evaluate_stage_gate(
    unplanned_report,
    [("Q04-W2-02-R3", "cbmc-a")],
    registry,
  )
  assert_false(stage_unplanned.gate_passes)
  assert_eq(stage_unplanned.passed_count, 0)

  // Negative 1b: audit_coordinator_status_report MUST also refuse planned_request=None!
  assert_true(
    audit_coordinator_status_report(
      unplanned_report,
      [("Q04-W2-02-R3", "cbmc-a")],
      tree,
    )
      is Err(MissingPlannedRequest(..)),
  )

  // Negative 2: build_coordinator_status_report without independent planned_requests MUST fail closed!
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02-R3", "cbmc-a")],
      [wrong_method_rec],
      registry,
    )
      is Err(MissingPlannedRequest(..)),
  )
  // Even with independent planned_requests, wrong-method and wrong-toolchain receipts MUST fail!
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02-R3", "cbmc-a"), ("Q04-W2-02-R3", "cbmc-b")],
      [wrong_method_rec, rec_b],
      registry,
      planned_requests=Map([
        ("Q04-W2-02-R3\u0000cbmc-a", req_a),
        ("Q04-W2-02-R3\u0000cbmc-b", req_b),
      ]),
    )
      is Err(RequestReceiptMismatch(field="method", ..)),
  )
  assert_true(
    build_coordinator_status_report(
      tree,
      [("Q04-W2-02-R3", "cbmc-a"), ("Q04-W2-02-R3", "cbmc-b")],
      [wrong_tc_rec, rec_b],
      registry,
      planned_requests=Map([
        ("Q04-W2-02-R3\u0000cbmc-a", req_a),
        ("Q04-W2-02-R3\u0000cbmc-b", req_b),
      ]),
    )
      is Err(RequestReceiptMismatch(field="toolchain_digest", ..)),
  )
  // Also direct evaluate_release_gate with mismatched method in planned_request MUST refuse!
  let wrong_method_gate_report : CoordinatorStatusReport = {
    tree,
    entries: [
      {
        row: "Q04-W2-02-R3",
        backend_tool_id: "cbmc-a",
        tree,
        status: Recorded(wrong_method_rec),
        effective_cap: Some(TierL1),
        planned_mode: ModeBounded,
        planned_request: Some(req_a),
      },
    ],
    invoked_via_uniform_interface: true,
  }
  let wrong_method_gate = evaluate_release_gate(
    wrong_method_gate_report,
    [("Q04-W2-02-R3", "cbmc-a")],
    registry,
  )
  assert_false(wrong_method_gate.gate_passes)
  assert_eq(wrong_method_gate.passed_count, 0)

  // Negative 3: wrong-method and wrong-toolchain receipts rejected against independent plan!
  let plan_two : ProveAllPlan = {
    tree,
    dirty_count: 0,
    dirty_paths: [],
    toolchain_digest: tc,
    items: [
      {
        row: "Q04-W2-02-R3",
        backend_tool_id: "cbmc-a",
        method_name: "cbmc-bounded",
        mode: ModeBounded,
        target_path: "src/kernel.c",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads,
      },
      {
        row: "Q04-W2-02-R3",
        backend_tool_id: "cbmc-b",
        method_name: "cbmc-bounded",
        mode: ModeBounded,
        target_path: "src/kernel.c",
        checker_digest: chk,
        limits: { timeout_s: 60, memory_mb: Some(4096), cpu_cores: Some(2) },
        reads,
      },
    ],
  }
  assert_true(
    build_coordinator_status_report_for_plan(
      plan_two,
      [wrong_method_rec, rec_b],
      registry,
    )
      is Err(RequestReceiptMismatch(field="method", ..)),
  )
  assert_true(
    build_coordinator_status_report_for_plan(
      plan_two,
      [wrong_tc_rec, rec_b],
      registry,
    )
      is Err(RequestReceiptMismatch(field="toolchain_digest", ..)),
  )

  // Positive control: two-tool fixture with independent matching planned requests passes cleanly!
  let ok_plan_rep = match
    build_coordinator_status_report_for_plan(plan_two, [rec_a, rec_b], registry) {
    Ok(r) => r
    Err(e) => fail(e.to_string())
  }
  assert_true(
    audit_coordinator_status_report(
      ok_plan_rep,
      [("Q04-W2-02-R3", "cbmc-a"), ("Q04-W2-02-R3", "cbmc-b")],
      tree,
    )
      is Ok(_),
  )
  let ok_plan_gate = evaluate_release_gate(
    ok_plan_rep,
    [("Q04-W2-02-R3", "cbmc-a"), ("Q04-W2-02-R3", "cbmc-b")],
    registry,
  )
  assert_true(ok_plan_gate.gate_passes)
  assert_eq(ok_plan_gate.passed_count, 2)
}

///|
test "W2-17 r3: reject all-zero placeholder tree OIDs and contradictory live git overrides" {
  let zero40 = "0000000000000000000000000000000000000000"
  let zero64 = "0000000000000000000000000000000000000000000000000000000000000000"
  let live_tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"
  let other_tree = "22376c352d6cd61039acbb25cefbb80403c0ff99"
  let chk = sha256_utf8_hex("checker-v1")
  let tc = sha256_utf8_hex("toolchain-v1")
  assert_false(is_valid_git_tree_sha(zero40))
  assert_false(is_valid_git_tree_sha(zero64))
  assert_true(is_valid_git_tree_sha(live_tree))
  assert_true(
    BackendReceipt::create(
      kind=Evidence,
      result=VerdictPassed,
      evidence_level=TierL1,
      tree=zero40,
      dirty_count=0,
      row="Q04-W2-17",
      method_name="quint-unified-all",
      backend="quint-unified",
      checker_digest=chk,
      toolchain_digest=tc,
      limits={ timeout_s: 60, memory_mb: None, cpu_cores: None },
      issuer={ id: "quint-unified", role: BackendLane },
      provenance={
        started_at: "2026-12-19T06:00:00Z",
        finished_at: "2026-12-19T06:00:01Z",
        exit_code: 0,
        tool: "quint",
        command: ["quint"],
        host: "tyr",
      },
    )
      is Err(InvalidField(field="tree", ..)),
  )
  let dirty_live : LiveGitWorkspaceState = {
    repo_root: "/tmp/repo",
    tree_oid: live_tree,
    dirty_count: 1,
    dirty_paths: ["spec/model.qnt"],
  }
  // Contradictory --tree override rejected
  match
    reconcile_live_git_overrides(
      dirty_live,
      tree_override=Some(other_tree),
      dirty_count_override=None,
      dirty_paths_override=None,
    ) {
    Err(InvalidField(field="tree", detail~)) =>
      assert_true(detail.contains("tree-override-contradiction"))
    Err(e) => fail("expected tree-override-contradiction, got: " + e.to_string())
    Ok(_) => fail("expected tree-override-contradiction, got Ok")
  }
  // All-zero --tree override rejected
  assert_true(
    reconcile_live_git_overrides(
      dirty_live,
      tree_override=Some(zero40),
      dirty_count_override=None,
      dirty_paths_override=None,
    )
      is Err(InvalidField(field="tree", ..)),
  )
  // Contradictory --dirty 0 on dirty checkout rejected
  match
    reconcile_live_git_overrides(
      dirty_live,
      tree_override=None,
      dirty_count_override=Some(0),
      dirty_paths_override=None,
    ) {
    Err(InvalidField(field="dirty_count", detail~)) =>
      assert_true(detail.contains("dirty-override-contradiction"))
    Err(e) =>
      fail("expected dirty-override-contradiction, got: " + e.to_string())
    Ok(_) => fail("expected dirty-override-contradiction, got Ok")
  }
  // Contradictory empty --dirty-paths on dirty checkout rejected
  match
    reconcile_live_git_overrides(
      dirty_live,
      tree_override=None,
      dirty_count_override=None,
      dirty_paths_override=Some([]),
    ) {
    Err(InvalidField(field="dirty_paths", detail~)) =>
      assert_true(detail.contains("dirty-override-contradiction"))
    Err(e) =>
      fail("expected dirty-override-contradiction, got: " + e.to_string())
    Ok(_) => fail("expected dirty-override-contradiction, got Ok")
  }
  // Matching overrides (or no overrides) preserve exact live git state
  let ok_dirty = match
    reconcile_live_git_overrides(
      dirty_live,
      tree_override=Some(live_tree),
      dirty_count_override=Some(1),
      dirty_paths_override=Some(["spec/model.qnt"]),
    ) {
    Ok(s) => s
    Err(e) => fail(e.to_string())
  }
  assert_eq(ok_dirty.tree_oid, live_tree)
  assert_eq(ok_dirty.dirty_count, 1)
  assert_eq(ok_dirty.dirty_paths, ["spec/model.qnt"])
}
