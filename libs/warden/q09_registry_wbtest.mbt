///| Comprehensive executable positive and negative control test suite for
/// Silverfire `Q09-01`..`Q09-08` (unified Warden check registry, core check
/// immunity, generated Markdown/JSON catalogs, CI drift detection, gate-cited
/// native WD-SF execution over verified ReceiptV2 bytes, unbacked overlay
/// unknown/L0 cap, tick Receipt pack/check/skip-reason inventory, and
/// backward compatibility with `selune.warden.tick.v1` consumers).

///|
fn make_q09_test_receipt_bytes(
  tree : String,
  backend : String,
  result : @ev.EvidenceStatus,
  level : @ev.EvidenceLevel,
  dirty_count : Int,
  per_goal_axioms : Array[@ev.GoalAxioms],
  extensions : Array[@ev.ExtensionSlot],
  reads : Array[@ev.ReadEntry],
) -> (Bytes, String, @ev.IssuerRegistry, @ev.TrustCatalog) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("lane-w2-t09")
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=sha256_utf8_hex("silverfire-v1-trust"),
  )
  trust.add_entry(
    goal="q09_goal",
    allowed_axioms=["propext", "Classical.choice", "Quot.sound"],
    allowed_assumptions=[],
  )
  let rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result~,
      evidence_level=level,
      tree~,
      dirty_count~,
      row="Q09-05",
      method_name="native-check",
      backend~,
      checker_digest=sha256_utf8_hex("checker-v1"),
      toolchain_digest=sha256_utf8_hex("toolchain-v1"),
      limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(2) },
      reads~,
      attachments=[],
      per_goal_axioms~,
      named_assumptions=[],
      issuer={ id: "lane-w2-t09", role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:05Z",
        exit_code: 0,
        tool: backend,
        command: [backend, "verify"],
        host: "tyr",
      },
      extensions~,
    ) {
    Ok(r) => r
    Err(e) => abort("failed to build test receipt: " + @debug.to_string(e))
  }
  let raw = rec.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, issuers, trust)
}

///|
test "q09_pre_fix_tick_json_inventory_and_wdsf_overlay_contract" {
  let rep = build_tick_report(
    "2026-12-19T12:00:00Z",
    1,
    "/repo",
    HostSnapshot::clean(),
    [],
  )
  let js = render_json_report(rep)
  // Q09-07 & Q09-08: tick Receipt must list enabled_packs, executed_checks, skipped_checks
  assert_true(js.contains("\"enabled_packs\":"))
  assert_true(js.contains("\"executed_checks\":"))
  assert_true(js.contains("\"skipped_checks\":"))
  // Q09-06: tick Receipt must expose overlay_records carrying unknown/L0 when unbacked
  assert_true(js.contains("\"overlay_records\":"))
  // Validate via strict inventory parser
  match validate_tick_receipt_inventory_json(js) {
    Ok(inv) => {
      assert_true(inv.enabled_packs.contains("core"))
      assert_true(inv.executed_checks.length() > 0)
      assert_true(inv.overlay_records.length() > 0)
    }
    Err(e) => abort("expected valid default tick inventory: " + e)
  }
}

///|
test "q09_01_unified_registry_loads_core_and_packs_and_flags_bypass" {
  let reg = WardenCheckRegistry::default_registry()
  let packs = reg.list_packs()
  assert_true(packs.contains("core"))
  assert_true(packs.contains("crypto"))
  assert_true(packs.contains("selune-product"))
  assert_true(packs.contains("silverfire"))

  // Positive: core + named packs load through the single registry
  let plan = match
    reg.resolve_active_checks([
      { name: "core", enabled: true, disabled_checks: [] },
      { name: "crypto", enabled: true, disabled_checks: [] },
      { name: "silverfire", enabled: true, disabled_checks: [] },
    ]) {
    Ok(p) => p
    Err(e) => abort("unexpected resolve failure: " + e.to_string())
  }
  assert_true(plan.enabled_packs.contains("core"))
  assert_true(plan.enabled_packs.contains("crypto"))
  assert_true(plan.enabled_packs.contains("silverfire"))
  let ids = plan.active_checks.map(fn(d) { d.id })
  assert_true(ids.contains("WD-HOST-STOP"))
  assert_true(ids.contains("WD-CAG-001"))
  assert_true(ids.contains("WD-SF-004"))
  assert_true(reg.audit_registered_check_ids(ids) is Ok(_))

  // Negative control: check wired through hard-coded side filter bypassing registry
  match reg.audit_registered_check_ids(["WD-HOST-STOP", "WD-SIDE-BYPASS-999"]) {
    Err(BypassedCheckPath(check_id~, ..)) =>
      assert_eq(check_id, "WD-SIDE-BYPASS-999")
    _ => abort("expected BypassedCheckPath for unregistered side-filtered check")
  }
}

///|
test "q09_02_core_checks_immune_to_pack_disable_and_optional_pack_check_skips" {
  let reg = WardenCheckRegistry::default_registry()

  // Acceptance: named pack attempting to disable a core check id is rejected
  match
    reg.resolve_active_checks([
      {
        name: "silverfire",
        enabled: true,
        disabled_checks: [("WD-HOST-STOP", "attempt to bypass host stop")],
      },
    ]) {
    Err(CoreCheckDisableForbidden(pack~, check_id~)) => {
      assert_eq(pack, "silverfire")
      assert_eq(check_id, "WD-HOST-STOP")
    }
    _ => abort("expected CoreCheckDisableForbidden for WD-HOST-STOP")
  }

  // Attempting to disable core pack itself is also rejected
  match
    reg.resolve_active_checks([
      { name: "core", enabled: false, disabled_checks: [] },
    ]) {
    Err(CoreCheckDisableForbidden(..)) => ()
    _ => abort("expected CoreCheckDisableForbidden when disabling core pack")
  }

  // Negative control: named pack disabling one of its own optional pack checks
  let plan = match
    reg.resolve_active_checks([
      { name: "core", enabled: true, disabled_checks: [] },
      {
        name: "silverfire",
        enabled: true,
        disabled_checks: [
          ("WD-SF-016", "pre-freeze bug-hunt deferred until wave 3"),
        ],
      },
    ]) {
    Ok(p) => p
    Err(e) => abort("expected optional pack check disable to succeed: " + e.to_string())
  }
  let active_ids = plan.active_checks.map(fn(d) { d.id })
  assert_true(active_ids.contains("WD-HOST-STOP"))
  assert_true(active_ids.contains("WD-ATTR-001"))
  assert_false(active_ids.contains("WD-SF-016"))
  let mut found_skip = false
  for sk in plan.skipped_checks {
    if sk.id == "WD-SF-016" {
      found_skip = true
      assert_eq(sk.pack, "silverfire")
      assert_eq(sk.reason, "pre-freeze bug-hunt deferred until wave 3")
    }
  }
  assert_true(found_skip)
}

///|
test "q09_03_and_q09_04_generated_catalogs_and_ci_drift_detection" {
  let reg = WardenCheckRegistry::default_registry()
  let md = render_check_catalog_markdown(reg)
  let js = render_check_catalog_json(reg)

  // Q09-03: generated MD and JSON contain registered metadata fields
  assert_true(md.contains("WD-HOST-STOP"))
  assert_true(md.contains("WD-SF-004"))
  assert_true(md.contains("halt_all_dispatch"))
  assert_true(js.contains("\"schema\": \"selune.warden.check-catalog.v1\""))
  assert_true(js.contains("\"handler_version\""))
  assert_true(js.contains("\"hold_action\""))
  assert_true(js.contains("\"fixture\""))
  assert_true(is_valid_json_object(js))

  // Q09-04 negative control: exact byte-for-byte match reports passed
  let clean_drift = check_catalog_drift(reg, md, js)
  assert_true(clean_drift.passed)
  assert_true(clean_drift.md_matches)
  assert_true(clean_drift.json_matches)
  assert_eq(clean_drift.differences.length(), 0)
  assert_eq(
    check_catalog_drift_findings(reg, true, md, true, js).length(),
    0,
  )

  // Q09-03 negative control + Q09-04 acceptance: newly registered check omitted
  // from hand-edited catalog exposes drift and fails CI check
  let reg2 = WardenCheckRegistry::default_registry()
  match
    reg2.register_check({
      id: "WD-CUSTOM-001",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::Medium,
      scope: "silverfire",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::custom",
      title: "Custom test check",
      description: "Verifies catalog drift detection on newly registered check.",
    }) {
    Ok(_) => ()
    Err(e) => abort("failed to register custom check: " + e.to_string())
  }
  let gen_md2 = render_check_catalog_markdown(reg2)
  let gen_js2 = render_check_catalog_json(reg2)
  assert_true(gen_md2.contains("WD-CUSTOM-001"))
  assert_true(gen_js2.contains("WD-CUSTOM-001"))

  let drifted = check_catalog_drift(reg2, md, js)
  assert_false(drifted.passed)
  assert_false(drifted.md_matches)
  assert_false(drifted.json_matches)
  assert_eq(drifted.differences.length(), 2)
  let findings = check_catalog_drift_findings(reg2, true, md, true, js)
  assert_eq(findings.length(), 2)
  assert_eq(findings[0].id, "WD-CAT-001")
  assert_eq(findings[0].severity, Severity::High)
}

///|
test "q09_05_gate_cited_wdsf_native_execution_over_verified_receipt_bytes" {
  let reg = WardenCheckRegistry::default_registry()
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"

  // Acceptance 1: WD-SF-004 native execution over real verified ReceiptV2 bytes
  let (raw004, sha004, issuers004, trust004) = make_q09_test_receipt_bytes(
    tree,
    "moon-test",
    @ev.EvidenceStatus::Passed,
    @ev.EvidenceLevel::L0,
    0,
    [],
    [],
    [],
  )
  let out004 = reg.evaluate_wdsf_check("WD-SF-004", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha004,
    raw_receipt_bytes: raw004,
    issuers: issuers004,
    trust_catalog: trust004,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out004.verdict, @ev.EvidenceStatus::Passed)
  assert_eq(out004.level, @ev.EvidenceLevel::L0)
  assert_true(out004.has_native_handler)
  assert_true(out004.credited_gate_proof)

  // Tampered Receipt bytes MUST fail cryptographic verification
  let out004_tampered = reg.evaluate_wdsf_check("WD-SF-004", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha256_utf8_hex("wrong-digest"),
    raw_receipt_bytes: raw004,
    issuers: issuers004,
    trust_catalog: trust004,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out004_tampered.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out004_tampered.credited_gate_proof)

  // Acceptance 2: WD-SF-007 dual-prelude moon-prove native check
  let (raw007, sha007, issuers007, trust007) = make_q09_test_receipt_bytes(
    tree,
    "moon-prove",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L2,
    0,
    [],
    [
      {
        key: "x-sf.prelude_math_proved",
        value: @ev.ExtensionValue::ExtBool(true),
      },
      {
        key: "x-sf.prelude_machine_int_proved",
        value: @ev.ExtensionValue::ExtBool(true),
      },
      { key: "x-sf.goals_proved", value: @ev.ExtensionValue::ExtInt(7) },
    ],
    [],
  )
  let out007 = reg.evaluate_wdsf_check("WD-SF-007", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha007,
    raw_receipt_bytes: raw007,
    issuers: issuers007,
    trust_catalog: trust007,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out007.verdict, @ev.EvidenceStatus::Proved)
  assert_eq(out007.level, @ev.EvidenceLevel::L2)
  assert_true(out007.credited_gate_proof)

  // Acceptance 3: WD-SF-015 rejects verdict/level upgrade over verified bytes
  let out015_upgrade = reg.evaluate_wdsf_check("WD-SF-015", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha004,
    raw_receipt_bytes: raw004,
    issuers: issuers004,
    trust_catalog: trust004,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: Some(@ev.EvidenceStatus::Proved),
    claimed_level: Some(@ev.EvidenceLevel::L2),
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out015_upgrade.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out015_upgrade.credited_gate_proof)

  // Acceptance 4: WD-SF-012 rejects non-standard Lean axiom (sorryAx)
  let (raw012_bad, sha012_bad, issuers012_bad, trust012_bad) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [{ goal: "q09_goal", axioms: ["propext", "sorryAx"] }],
    [],
    [],
  )
  let out012_bad = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha012_bad,
    raw_receipt_bytes: raw012_bad,
    issuers: issuers012_bad,
    trust_catalog: trust012_bad,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["q09_goal"],
  })
  assert_eq(out012_bad.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out012_bad.credited_gate_proof)

  // Negative control (Q09-05): gate citing unbacked overlay check WD-SF-001 MUST FAIL
  let out_unbacked_gate = reg.evaluate_wdsf_check("WD-SF-001", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha004,
    raw_receipt_bytes: raw004,
    issuers: issuers004,
    trust_catalog: trust004,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out_unbacked_gate.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_unbacked_gate.has_native_handler)
  assert_false(out_unbacked_gate.credited_gate_proof)
}

///|
test "q09_06_unbacked_overlay_emits_unknown_l0_and_validator_rejects_inflation" {
  let reg = WardenCheckRegistry::default_registry()
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let (raw, sha, issuers, trust) = make_q09_test_receipt_bytes(
    tree,
    "moon-test",
    @ev.EvidenceStatus::Passed,
    @ev.EvidenceLevel::L1,
    0,
    [],
    [],
    [],
  )

  // Acceptance: unbacked overlay evaluated during tick yields result=unknown and level=L0
  let out = reg.evaluate_wdsf_check("WD-SF-001", false, {
    expected_tree: tree,
    expected_envelope_sha256: sha,
    raw_receipt_bytes: raw,
    issuers,
    trust_catalog: trust,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out.verdict, @ev.EvidenceStatus::Unknown)
  assert_eq(out.level, @ev.EvidenceLevel::L0)
  assert_false(out.credited_gate_proof)

  let ov = match reg.unbacked_overlay_record("WD-SF-001") {
    Ok(r) => r
    Err(e) => abort("unexpected error: " + e.to_string())
  }
  assert_eq(ov.result, "unknown")
  assert_eq(ov.level, "L0")
  assert_false(ov.credited_gate_proof)
  assert_true(validate_overlay_tick_record(ov) is Ok(_))

  // Negative control: unbacked overlay reporting passed or L1 MUST be rejected
  assert_true(
    validate_overlay_tick_record({ ..ov, result: "passed" }) is Err(_),
  )
  assert_true(validate_overlay_tick_record({ ..ov, level: "L1" }) is Err(_))
  assert_true(
    validate_overlay_tick_record({ ..ov, credited_gate_proof: true }) is Err(_),
  )
}

///|
test "q09_07_and_q09_08_tick_inventory_validation_and_coord_compat" {
  let inv = default_tick_inventory_for_scope("project")
  let rep = build_tick_report_with_inventory(
    "2026-12-19T12:30:00Z",
    42,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    inv,
  )
  let raw_json = render_json_report(rep)

  // Q09-07 & Q09-08 positive: parses cleanly, has enabled_packs, executed_checks, skipped_checks with non-empty reasons
  let parsed = match validate_tick_receipt_inventory_json(raw_json) {
    Ok(v) => v
    Err(e) => abort("expected valid project tick inventory: " + e)
  }
  assert_eq(parsed.enabled_packs, ["core"])
  assert_true(parsed.executed_checks.length() > 0)
  assert_true(parsed.skipped_checks.length() > 0)
  for sk in parsed.skipped_checks {
    assert_true(sk.reason.length() > 0)
  }

  // Backward compatibility check: libs/coordinator `lint_tick0_receipt_json`
  // accepts the emitted `selune.warden.tick.v1` JSON verbatim!
  let tick_sha = sha256_utf8_hex(raw_json)
  let tree_oid = "48f29a350e97422f970f8ea41545cc1a38c01d8a"
  let now_s = 1797683460L // 2026-12-19T12:31:00Z (60s after 2026-12-19T12:30:00Z)
  let tick0_json = "{\"schema\":\"selune-coordinator-tick0/2\",\"run_id\":\"run-q09\",\"warden_id\":\"warden\",\"observed_at_s\":1797683400,\"ok\":true,\"warden_tick\":{\"path\":\"warden/tick0.json\",\"sha256\":\"" +
    tick_sha +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"scope\":\"project\",\"tree\":\"" +
    tree_oid +
    "\"}}"
  let tick0_sha = sha256_utf8_hex(tick0_json)
  match
    @coord.lint_tick0_receipt_json(
      tick0_json,
      tick0_sha,
      raw_json,
      tree_oid,
      now_s,
    ) {
    Ok(tr) => {
      assert_true(tr.gate_pass)
      assert_eq(tr.scope, "project")
    }
    Err(errs) =>
      abort(
        "selune.warden.tick.v1 backward compatibility broken in libs/coordinator: " +
        @debug.to_string(errs),
      )
  }

  // Q09-07 negative control: tick Receipt omitting skipped_checks or enabled_packs rejected
  let missing_skipped = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\"],\"executed_checks\":[\"WD-HOST-STOP\"]}"
  assert_true(validate_tick_receipt_inventory_json(missing_skipped) is Err(_))
  let missing_packs = "{\"schema\":\"selune.warden.tick.v1\",\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[]}"
  assert_true(validate_tick_receipt_inventory_json(missing_packs) is Err(_))

  // Q09-08 negative control: skipped check with empty or missing reason rejected
  let empty_reason = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\"],\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[{\"id\":\"WD-SF-016\",\"pack\":\"silverfire\",\"reason\":\"\"}]}"
  assert_true(validate_tick_receipt_inventory_json(empty_reason) is Err(_))
  let missing_reason = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\"],\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[{\"id\":\"WD-SF-016\",\"pack\":\"silverfire\"}]}"
  assert_true(validate_tick_receipt_inventory_json(missing_reason) is Err(_))

  // Q09-06 negative control inside tick JSON: unbacked overlay claiming passed/L1 rejected
  let inflated_overlay = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\",\"silverfire\"],\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[],\"overlay_records\":[{\"id\":\"WD-SF-001\",\"pack\":\"silverfire\",\"has_native_handler\":false,\"result\":\"passed\",\"level\":\"L1\",\"credited_gate_proof\":false,\"receipt_sha256\":\"\",\"detail\":\"bad\"}]}"
  assert_true(validate_tick_receipt_inventory_json(inflated_overlay) is Err(_))
}

///|
test "w2_07_negative_controls_reject_wrong_backend_empty_goals_and_spoofed_has_native_handler" {
  let reg = WardenCheckRegistry::default_registry()
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"

  // Probe 1 (Astra exact probe): WD-SF-012 gate-cited on moon-prove receipt with empty per_goal_axioms
  // MUST reject even with matching tree, exact byte hash, and registered issuer!
  let (raw_mp, sha_mp, issuers_mp, trust_mp) = make_q09_test_receipt_bytes(
    tree,
    "moon-prove",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L2,
    0,
    [],
    [],
    [],
  )
  let out_mp = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_mp,
    raw_receipt_bytes: raw_mp,
    issuers: issuers_mp,
    trust_catalog: trust_mp,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["WardenRegistryProofs.registryProtectsCoreChecks"],
  })
  assert_eq(out_mp.verdict, @ev.EvidenceStatus::Failed)
  assert_eq(out_mp.level, @ev.EvidenceLevel::L0)
  assert_false(out_mp.credited_gate_proof)

  // Probe 1b: WD-SF-012 on lean4 receipt with EMPTY per_goal_axioms MUST fail closed!
  let (raw_empty_goals, sha_eg, issuers_eg, trust_eg) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [],
    [],
    [],
  )
  let out_eg = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_eg,
    raw_receipt_bytes: raw_empty_goals,
    issuers: issuers_eg,
    trust_catalog: trust_eg,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["WardenRegistryProofs.registryProtectsCoreChecks"],
  })
  assert_eq(out_eg.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_eg.credited_gate_proof)

  // Probe 2 (Astra exact probe): validate-tick on inflated overlay WD-SF-001 with caller-supplied has_native_handler=true
  let spoofed_tick = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\",\"silverfire\"],\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[],\"overlay_records\":[{\"id\":\"WD-SF-001\",\"pack\":\"silverfire\",\"has_native_handler\":true,\"result\":\"passed\",\"level\":\"L2\",\"credited_gate_proof\":true,\"receipt_sha256\":\"\",\"detail\":\"spoofed\"}]}"
  assert_true(validate_tick_receipt_inventory_json(spoofed_tick) is Err(_))

  // Also direct validate_overlay_tick_record with spoofed has_native_handler=true on WD-SF-001 MUST reject!
  assert_true(
    validate_overlay_tick_record({
      id: "WD-SF-001",
      pack: "silverfire",
      has_native_handler: true,
      result: "passed",
      level: "L2",
      credited_gate_proof: true,
      receipt_sha256: "",
      detail: "spoofed",
    })
    is Err(_),
  )

  // Probe 3: WD-SF-012 on moon-prove WITH non-empty goals STILL rejected (wrong backend)
  let (raw_mp_g, sha_mp_g, issuers_mp_g, trust_mp_g) = make_q09_test_receipt_bytes(
    tree,
    "moon-prove",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L2,
    0,
    [{ goal: "Warden.q09_goal", axioms: [] }],
    [],
    [],
  )
  let out_mp_g = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_mp_g,
    raw_receipt_bytes: raw_mp_g,
    issuers: issuers_mp_g,
    trust_catalog: trust_mp_g,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["Warden.q09_goal"],
  })
  assert_eq(out_mp_g.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_mp_g.credited_gate_proof)

  // Probe 4: WD-SF-012 with blank goal name or Passed (non-Proved) verdict rejected
  let (raw_blank, sha_blank, issuers_blank, trust_blank) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [{ goal: "   ", axioms: [] }],
    [],
    [],
  )
  let out_blank = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_blank,
    raw_receipt_bytes: raw_blank,
    issuers: issuers_blank,
    trust_catalog: trust_blank,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["Warden.q09_goal"],
  })
  assert_eq(out_blank.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_blank.credited_gate_proof)

  // Positive control (W2-07): genuine WD-SF-012 Lean receipt with matching backend,
  // independent required_goals covered in audited goals (axiom-free + standard axioms only),
  // matching tree/hash -> PASS
  let (raw_ok, sha_ok, issuers_ok, trust_ok) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [
      { goal: "WardenRegistryProofs.registryProtectsCoreChecks", axioms: [] },
      {
        goal: "WardenRegistryProofs.registryProtectsCoreChecks_witness",
        axioms: ["propext", "Classical.choice", "Quot.sound"],
      },
    ],
    [],
    [],
  )
  trust_ok.add_entry(
    goal="WardenRegistryProofs.registryProtectsCoreChecks",
    allowed_axioms=["propext", "Classical.choice", "Quot.sound"],
    allowed_assumptions=[],
  )
  trust_ok.add_entry(
    goal="WardenRegistryProofs.registryProtectsCoreChecks_witness",
    allowed_axioms=["propext", "Classical.choice", "Quot.sound"],
    allowed_assumptions=[],
  )
  let out_ok = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_ok,
    raw_receipt_bytes: raw_ok,
    issuers: issuers_ok,
    trust_catalog: trust_ok,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [
      "WardenRegistryProofs.registryProtectsCoreChecks",
      "WardenRegistryProofs.registryProtectsCoreChecks_witness",
    ],
  })
  assert_eq(out_ok.verdict, @ev.EvidenceStatus::Proved)
  assert_eq(out_ok.level, @ev.EvidenceLevel::L3)
  assert_true(out_ok.has_native_handler)
  assert_true(out_ok.credited_gate_proof)
}

///|
test "w2_07_r3_independent_required_goals_rejects_empty_missing_and_unrelated_and_accepts_full_coverage" {
  let reg = WardenCheckRegistry::default_registry()
  let tree = "48f29a350e97422f970f8ea41545cc1a38c01d8a"

  // Build valid Lean receipt covering ONLY ["A"]
  let (raw_a, sha_a, issuers_a, trust_a) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [{ goal: "A", axioms: [] }],
    [],
    [],
  )
  trust_a.add_entry(goal="A", allowed_axioms=[], allowed_assumptions=[])

  // Negative 1: empty required_goals MUST fail closed even with non-empty audited goals
  let out_empty_req = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_a,
    raw_receipt_bytes: raw_a,
    issuers: issuers_a,
    trust_catalog: trust_a,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: [],
  })
  assert_eq(out_empty_req.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_empty_req.credited_gate_proof)
  assert_true(out_empty_req.detail.contains("missing-required-goal"))

  // Negative 2: required_goals=["A", "B"], audited_goals=["A"] (missing goal "B") -> REJECTED!
  let out_missing_b = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_a,
    raw_receipt_bytes: raw_a,
    issuers: issuers_a,
    trust_catalog: trust_a,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["A", "B"],
  })
  assert_eq(out_missing_b.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_missing_b.credited_gate_proof)
  assert_true(out_missing_b.detail.contains("missing-required-goal"))
  assert_true(out_missing_b.detail.contains("'B'"))

  // Negative 3: required_goals=["A", "B"], audited_goals=["Z"] (unrelated non-empty goal) -> REJECTED!
  let (raw_z, sha_z, issuers_z, trust_z) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [{ goal: "Z", axioms: [] }],
    [],
    [],
  )
  trust_z.add_entry(goal="Z", allowed_axioms=[], allowed_assumptions=[])
  let out_unrelated = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_z,
    raw_receipt_bytes: raw_z,
    issuers: issuers_z,
    trust_catalog: trust_z,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["A", "B"],
  })
  assert_eq(out_unrelated.verdict, @ev.EvidenceStatus::Failed)
  assert_false(out_unrelated.credited_gate_proof)
  assert_true(out_unrelated.detail.contains("missing-required-goal"))

  // Positive: required_goals=["A", "B"], audited_goals=["A", "B"] -> ACCEPTED!
  let (raw_ab, sha_ab, issuers_ab, trust_ab) = make_q09_test_receipt_bytes(
    tree,
    "lean4",
    @ev.EvidenceStatus::Proved,
    @ev.EvidenceLevel::L3,
    0,
    [
      { goal: "A", axioms: [] },
      { goal: "B", axioms: ["propext", "Quot.sound"] },
    ],
    [],
    [],
  )
  trust_ab.add_entry(goal="A", allowed_axioms=[], allowed_assumptions=[])
  trust_ab.add_entry(
    goal="B",
    allowed_axioms=["propext", "Quot.sound"],
    allowed_assumptions=[],
  )
  let out_ab = reg.evaluate_wdsf_check("WD-SF-012", true, {
    expected_tree: tree,
    expected_envelope_sha256: sha_ab,
    raw_receipt_bytes: raw_ab,
    issuers: issuers_ab,
    trust_catalog: trust_ab,
    attachment_store: @ev.AttachmentStore::new(),
    read_store: None,
    claimed_verdict: None,
    claimed_level: None,
    require_clean_tree: true,
    required_goals: ["A", "B"],
  })
  assert_eq(out_ab.verdict, @ev.EvidenceStatus::Proved)
  assert_eq(out_ab.level, @ev.EvidenceLevel::L3)
  assert_true(out_ab.has_native_handler)
  assert_true(out_ab.credited_gate_proof)
}

///|
test "w2_08_negative_controls_crypto_attr_and_complete_disjoint_tick_partition" {
  // (a) Crypto-scope MUST preserve core WD-ATTR-001 and WD-ATTR-002 attribution leak findings!
  let attr_findings : Array[Finding] = [
    {
      id: "WD-ATTR-001",
      category: "ai-attribution",
      severity: Severity::Critical,
      title: "AI co-author trailer leak",
      evidence: "libs/crypto_field/foo.mbt:1",
      remediation: "remove trailer",
    },
    {
      id: "WD-ATTR-002",
      category: "ai-attribution",
      severity: Severity::High,
      title: "Model/brand attribution token",
      evidence: "libs/crypto_field/bar.mbt:2",
      remediation: "scrub token",
    },
  ]
  let kept_crypto = filter_findings_by_scope(attr_findings, "crypto")
  assert_eq(kept_crypto.length(), 2)
  assert_eq(kept_crypto[0].id, "WD-ATTR-001")
  assert_eq(kept_crypto[1].id, "WD-ATTR-002")

  // (b) Missing active IDs from tick inventory MUST be rejected!
  let incomplete_tick = "{\"schema\":\"selune.warden.tick.v1\",\"enabled_packs\":[\"core\"],\"executed_checks\":[\"WD-HOST-STOP\"],\"skipped_checks\":[]}"
  assert_true(validate_tick_receipt_inventory_json(incomplete_tick) is Err(_))

  // Build a real complete baseline inventory from project scope, then inject faults:
  let base_inv = default_tick_inventory_for_scope("project")
  let base_rep = build_tick_report_with_inventory(
    "2026-12-19T12:45:00Z",
    7,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    base_inv,
  )
  assert_true(validate_tick_receipt_inventory_json(render_json_report(base_rep)) is Ok(_))

  // (b2) Removing a single active core ID (WD-ATTR-001) MUST fail completeness!
  let dropped_exec = base_inv.executed_checks.filter(fn(id) { id != "WD-ATTR-001" })
  let missing_one_rep = build_tick_report_with_inventory(
    "2026-12-19T12:45:00Z",
    8,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    { ..base_inv, executed_checks: dropped_exec },
  )
  assert_true(
    validate_tick_receipt_inventory_json(render_json_report(missing_one_rep))
    is Err(_),
  )

  // (c) Duplicated ID in BOTH executed_checks and skipped_checks MUST fail disjointness!
  let dup_skipped : Array[SkippedCheckEntry] = []
  for sk in base_inv.skipped_checks {
    dup_skipped.push(sk)
  }
  dup_skipped.push({
    id: "WD-ATTR-001",
    pack: "core",
    reason: "contradictorily marked both executed and skipped",
  })
  let dup_rep = build_tick_report_with_inventory(
    "2026-12-19T12:45:00Z",
    9,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    { ..base_inv, skipped_checks: dup_skipped },
  )
  assert_true(
    validate_tick_receipt_inventory_json(render_json_report(dup_rep)) is Err(_),
  )

  // (c2) Unexpected ghost check ID in executed_checks MUST fail!
  let ghost_exec : Array[String] = []
  for id in base_inv.executed_checks {
    ghost_exec.push(id)
  }
  ghost_exec.push("WD-GHOST-999")
  let ghost_rep = build_tick_report_with_inventory(
    "2026-12-19T12:45:00Z",
    10,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    { ..base_inv, executed_checks: ghost_exec },
  )
  assert_true(
    validate_tick_receipt_inventory_json(render_json_report(ghost_rep)) is Err(_),
  )

  // (d) Skipped check with blank/whitespace reason MUST fail!
  let blank_skipped : Array[SkippedCheckEntry] = []
  for i = 0; i < base_inv.skipped_checks.length(); i = i + 1 {
    let sk = base_inv.skipped_checks[i]
    if i == 0 {
      blank_skipped.push({ ..sk, reason: "   " })
    } else {
      blank_skipped.push(sk)
    }
  }
  let blank_rep = build_tick_report_with_inventory(
    "2026-12-19T12:45:00Z",
    11,
    "/downstream/proj",
    HostSnapshot::clean(),
    [],
    { ..AuditMetrics::empty(), scope: "project" },
    { ..base_inv, skipped_checks: blank_skipped },
  )
  assert_true(
    validate_tick_receipt_inventory_json(render_json_report(blank_rep)) is Err(_),
  )

  // (e) TickExecutionRecorder fails closed if any active check is omitted, and
  // succeeds only when every active check is recorded as executed or skipped!
  let reg = WardenCheckRegistry::default_registry()
  let plan = match
    reg.resolve_active_checks([
      { name: "core", enabled: true, disabled_checks: [] },
      { name: "crypto", enabled: true, disabled_checks: [] },
      { name: "selune-product", enabled: false, disabled_checks: [] },
      { name: "silverfire", enabled: false, disabled_checks: [] },
    ]) {
    Ok(p) => p
    Err(e) => abort(e.to_string())
  }
  let incomplete_rec = TickExecutionRecorder::new(reg, plan)
  incomplete_rec.record_executed("WD-ATTR-001")
  assert_true(incomplete_rec.finalize() is Err(_))

  let complete_rec = TickExecutionRecorder::new(reg, plan)
  for def in plan.active_checks {
    if def.id.has_prefix("WD-HOST-") || def.id == "WD-GIT-001" {
      complete_rec.record_skipped(def.id, "scope=crypto skips host/git checks")
    } else {
      complete_rec.record_executed(def.id)
    }
  }
  match complete_rec.finalize() {
    Ok(inv) => {
      assert_true(inv.executed_checks.contains("WD-ATTR-001"))
      assert_true(inv.executed_checks.contains("WD-ATTR-002"))
      assert_true(validate_tick_inventory_partition(reg, inv) is Ok(_))
    }
    Err(msg) => abort("expected complete TickExecutionRecorder to succeed: " + msg)
  }

  // (f) W2-08 r3: TickExecutionRecorder::record_conditional records checks with 0 applicable
  // inputs in skipped_checks with reason "no-applicable-inputs" (NOT executed_checks), and
  // records checks with >= 1 applicable inputs in executed_checks, preserving complete disjoint partition!
  let cond_rec = TickExecutionRecorder::new(reg, plan)
  for def in plan.active_checks {
    if def.id.has_prefix("WD-HOST-") || def.id == "WD-GIT-001" {
      cond_rec.record_skipped(def.id, "scope=crypto skips host/git checks")
    } else if def.id == "WD-API-001" ||
      def.id == "WD-CAG-004" ||
      def.id == "WD-ERR-001" ||
      def.id == "WD-CAG-006" ||
      def.id == "WD-ARENA-001" {
      cond_rec.record_conditional(def.id, 0)
    } else {
      cond_rec.record_conditional(def.id, 1)
    }
  }
  match cond_rec.finalize() {
    Ok(inv) => {
      assert_true(validate_tick_inventory_partition(reg, inv) is Ok(_))
      assert_false(inv.executed_checks.contains("WD-API-001"))
      assert_false(inv.executed_checks.contains("WD-CAG-004"))
      assert_false(inv.executed_checks.contains("WD-ERR-001"))
      assert_false(inv.executed_checks.contains("WD-CAG-006"))
      assert_false(inv.executed_checks.contains("WD-ARENA-001"))
      assert_true(inv.executed_checks.contains("WD-ATTR-001"))
      let mut found_api_skip = false
      for sk in inv.skipped_checks {
        if sk.id == "WD-API-001" {
          assert_eq(sk.reason, NO_APPLICABLE_INPUTS_REASON)
          found_api_skip = true
        }
      }
      assert_true(found_api_skip)
    }
    Err(msg) =>
      abort("expected conditional TickExecutionRecorder to succeed: " + msg)
  }
}
