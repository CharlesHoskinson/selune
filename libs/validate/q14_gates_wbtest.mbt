///| Positive and negative control tests covering `Q14-16`, `Q14-17`, `Q14-18`,
/// and `Q14-23`..`Q14-27` in `libs/validate`.

///|
fn build_q14_test_receipt(
  tree : String,
  metric_key : String,
  metric_count : Int,
  reads? : Array[@ev.ReadEntry] = [],
  extra_extensions? : Array[@ev.ExtensionSlot] = [],
) -> (Bytes, String, String, @ev.IssuerRegistry, @ev.TrustCatalog) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("lane-manual")
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  let extensions : Array[@ev.ExtensionSlot] = [
    { key: metric_key, value: @ev.ExtensionValue::ExtInt(metric_count) },
  ]
  for ext in extra_extensions {
    extensions.push(ext)
  }
  let rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L2,
      tree~,
      dirty_count=0,
      row="Q14-16",
      method_name="moon-prove",
      backend="moon-prove",
      checker_digest=@ev.sha256_utf8_hex("checker-v1"),
      toolchain_digest=@ev.sha256_utf8_hex("toolchain-v1"),
      limits={ timeout_s: 60, memory_mb: Some(2048), cpu_cores: Some(4) },
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-manual", role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:04Z",
        exit_code: 0,
        tool: "moon-prove",
        command: ["moon", "prove", "--deny-warn"],
        host: "tyr",
      },
      extensions~,
    ) {
    Ok(r) => r
    Err(e) => abort("failed to build Q14 receipt: " + @debug.to_string(e))
  }
  let raw = rec.to_canonical_bytes()
  (raw, @ev.sha256_bytes_hex(raw), rec.receipt_sha256(), issuers, trust)
}

///|
test "q14_16_17_18_manual_generator_and_release_gate_anchor_and_metric_checks" {
  let tree = "b5f10ec886d15707169e7e2fdc0ae9d45add8738"
  let reg_src = "///| Header\npub struct WardenCheckRegistry {\n  priv definitions : Map[String, CheckDefinitionRecord]\n}\n"
  let repo_files : Map[String, String] = Map([
    ("libs/warden/q09_registry.mbt", reg_src),
  ])
  let (raw, raw_sha, _rcpt_sha, issuers, trust) = build_q14_test_receipt(
    tree,
    "x-sf.goals_proved",
    11,
    reads=[
      {
        path: "libs/warden/q09_registry.mbt",
        sha256: @ev.sha256_utf8_hex(reg_src),
      },
    ],
  )
  let store = @ev.AttachmentStore::new()

  // Q14-16 positive: builds manual from resolved source anchors and verified Receipt bytes
  let manual_md = match
    generate_release_manual({
      title: "Silverfire v1.0.0 Generated Release Manual",
      release_version: "1.0.0",
      tree_oid: tree,
      anchors: [
        {
          id: "ANCHOR-WARDEN-REG",
          rel_path: "libs/warden/q09_registry.mbt",
          line_no: 2,
          symbol: "WardenCheckRegistry",
          description: "Unified Warden check registry struct",
        },
      ],
      metrics: [
        {
          id: "METRIC-PROOFS",
          label: "Dual-prelude proof goals",
          metric_key: "x-sf.goals_proved",
          expected_envelope_sha256: raw_sha,
          raw_receipt_bytes: raw,
        },
      ],
      hand_typed_metrics: [],
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: store,
      read_store: None,
    }) {
    Ok(md) => md
    Err(e) => abort("expected manual generation to succeed: " + @debug.to_string(e))
  }
  assert_true(manual_md.contains("sf-anchor"))
  assert_true(manual_md.contains("sf-metric"))
  assert_true(manual_md.contains("count=`11`"))
  assert_true(manual_md.contains("verdict=`proved`"))
  assert_true(manual_md.contains("level=`L2`"))

  // Q14-16 negative control: hand-typed counts detached from any Receipt are rejected
  assert_true(
    generate_release_manual({
      title: "Bad Manual",
      release_version: "1.0.0",
      tree_oid: tree,
      anchors: [],
      metrics: [],
      hand_typed_metrics: ["goals_proved=999 (from memory)"],
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: store,
      read_store: None,
    })
    is Err(UnbackedHandTypedMetric(_)),
  )

  // Q14-17 & Q14-18 negative controls (passing case): valid anchors + verified receipt pass release gate
  let receipts_map : Map[String, Bytes] = Map([(raw_sha, raw)])
  let rep_ok = verify_release_manual_gate(
    manual_md,
    tree,
    repo_files,
    receipts_map,
    issuers,
    trust,
    store,
    None,
  )
  assert_true(rep_ok.passed)
  assert_eq(rep_ok.anchors_verified, 1)
  assert_eq(rep_ok.metrics_verified, 1)

  // Q14-17 acceptance: deleted file / broken anchor rejected by release gate
  let deleted_files : Map[String, String] = Map([])
  let rep_broken_anchor = verify_release_manual_gate(
    manual_md,
    tree,
    deleted_files,
    receipts_map,
    issuers,
    trust,
    store,
    None,
  )
  assert_false(rep_broken_anchor.passed)
  assert_true(rep_broken_anchor.violations.length() >= 1)

  // Q14-18 acceptance 1: missing receipt rejected by release gate
  let empty_receipts : Map[String, Bytes] = Map([])
  let rep_missing_rcpt = verify_release_manual_gate(
    manual_md,
    tree,
    repo_files,
    empty_receipts,
    issuers,
    trust,
    store,
    None,
  )
  assert_false(rep_missing_rcpt.passed)

  // Q14-18 acceptance 2: receipt from a stale tree rejected by release gate
  let rep_stale_tree = verify_release_manual_gate(
    manual_md,
    "0000000000000000000000000000000000000000",
    repo_files,
    receipts_map,
    issuers,
    trust,
    store,
    None,
  )
  assert_false(rep_stale_tree.passed)

  // Q14-18 acceptance 3: plain prose count/verdict/level without verified Receipt rejected
  let prose_only_md = manual_md +
    "\n- Unverified claim: count=42 verdict=proved level=L3\n"
  let rep_unbacked_prose = verify_release_manual_gate(
    prose_only_md,
    tree,
    repo_files,
    receipts_map,
    issuers,
    trust,
    store,
    None,
  )
  assert_false(rep_unbacked_prose.passed)
}

///|
test "w2_09_negative_controls_reject_edited_visible_prose_empty_reads_and_unrelated_proof_inputs" {
  let tree = "b5f10ec886d15707169e7e2fdc0ae9d45add8738"
  let kernel_src = "pub fn q09_pack_can_disable_check() -> Bool { false }\n"
  let repo_files : Map[String, String] = Map([
    ("libs/warden/proofs/kernel.mbt", kernel_src),
  ])
  let store = @ev.AttachmentStore::new()

  // Negative (b1): receipt with empty `reads` MUST be rejected
  let (raw_empty_reads, raw_sha_empty, rcpt_sha_empty, issuers, trust) = build_q14_test_receipt(
    tree, "x-sf.goals_proved", 19, reads=[],
  )
  let receipts_empty : Map[String, Bytes] = Map([(raw_sha_empty, raw_empty_reads)])
  let md_empty_reads = "# Manual\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_empty +
    "\" raw_bytes_sha256=\"" +
    raw_sha_empty +
    "\" -->\n- **`M1`** (Dual-prelude goals): count=`19`, verdict=`proved`, level=`L2`, receipt=`" +
    rcpt_sha_empty +
    "`\n"
  assert_false(
    verify_release_manual_gate(
      md_empty_reads, tree, repo_files, receipts_empty, issuers, trust, store, None,
    ).passed,
  )

  // Negative (b2): receipt citing a proof file absent from measured tree / unrelated proof input MUST be rejected
  let (raw_absent, raw_sha_absent, rcpt_sha_absent, issuers2, trust2) = build_q14_test_receipt(
    tree,
    "x-sf.goals_proved",
    19,
    reads=[
      {
        path: "libs/nonexistent/proofs/kernel.mbt",
        sha256: @ev.sha256_utf8_hex("unrelated"),
      },
    ],
  )
  let receipts_absent : Map[String, Bytes] = Map([(raw_sha_absent, raw_absent)])
  let md_absent = "# Manual\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_absent +
    "\" raw_bytes_sha256=\"" +
    raw_sha_absent +
    "\" -->\n- **`M1`** (Dual-prelude goals): count=`19`, verdict=`proved`, level=`L2`, receipt=`" +
    rcpt_sha_absent +
    "`\n"
  assert_false(
    verify_release_manual_gate(
      md_absent, tree, repo_files, receipts_absent, issuers2, trust2, store, None,
    ).passed,
  )

  // Valid receipt with concrete matched read on measured tree
  let (raw_ok, raw_sha_ok, rcpt_sha_ok, issuers3, trust3) = build_q14_test_receipt(
    tree,
    "x-sf.goals_proved",
    19,
    reads=[
      {
        path: "libs/warden/proofs/kernel.mbt",
        sha256: @ev.sha256_utf8_hex(kernel_src),
      },
    ],
  )
  let receipts_ok : Map[String, Bytes] = Map([(raw_sha_ok, raw_ok)])

  // Positive control: untouched rendered prose matches verified receipt -> PASS
  let md_valid = "# Manual\n\n> Generated deterministically on tree `" +
    tree +
    "` (`1.0.0`).\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_ok +
    "\" raw_bytes_sha256=\"" +
    raw_sha_ok +
    "\" -->\n- **`M1`** (Dual-prelude goals): count=`19`, verdict=`proved`, level=`L2`, receipt=`" +
    rcpt_sha_ok +
    "`\n"
  let rep_valid = verify_release_manual_gate(
    md_valid, tree, repo_files, receipts_ok, issuers3, trust3, store, None,
  )
  assert_true(rep_valid.passed)
  assert_eq(rep_valid.metrics_verified, 1)

  // Negative (c1): editing visible prose `19` -> `20` while keeping marker intact MUST FAIL!
  let edited_count_md = "# Manual\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_ok +
    "\" raw_bytes_sha256=\"" +
    raw_sha_ok +
    "\" -->\n- **`M1`** (Dual-prelude goals): count=`20`, verdict=`proved`, level=`L2`, receipt=`" +
    rcpt_sha_ok +
    "`\n"
  assert_false(
    verify_release_manual_gate(
      edited_count_md, tree, repo_files, receipts_ok, issuers3, trust3, store, None,
    ).passed,
  )

  // Negative (c2): editing visible level `L2` -> `L3` while keeping marker intact MUST FAIL!
  let edited_level_md = "# Manual\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_ok +
    "\" raw_bytes_sha256=\"" +
    raw_sha_ok +
    "\" -->\n- **`M1`** (Dual-prelude goals): count=`19`, verdict=`proved`, level=`L3`, receipt=`" +
    rcpt_sha_ok +
    "`\n"
  assert_false(
    verify_release_manual_gate(
      edited_level_md, tree, repo_files, receipts_ok, issuers3, trust3, store, None,
    ).passed,
  )

  // Negative (c3): editing visible table row count `19` -> `20` MUST FAIL!
  let edited_table_md = "# Manual\n\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree +
    "\" receipt_sha256=\"" +
    rcpt_sha_ok +
    "\" raw_bytes_sha256=\"" +
    raw_sha_ok +
    "\" -->\n| `M1` | `20` | `proved` | `L2` | `" +
    rcpt_sha_ok +
    "` |\n"
  assert_false(
    verify_release_manual_gate(
      edited_table_md, tree, repo_files, receipts_ok, issuers3, trust3, store, None,
    ).passed,
  )

  // Negative (c4): non-hex / invalid tree OID MUST FAIL!
  assert_false(
    verify_release_manual_gate(
      md_valid, "not-a-hex-tree-oid", repo_files, receipts_ok, issuers3, trust3, store, None,
    ).passed,
  )
}

///|
test "w2_09_r3_manual_derives_and_verifies_exact_package_list_and_per_package_subtotals" {
  let tree = "b5f10ec886d15707169e7e2fdc0ae9d45add8738"
  let warden_src = "pub fn q09_pack_can_disable_check() -> Bool { false }\n"
  let validate_src = "pub fn q14_ledger_layout_admissible() -> Bool { true }\n"
  let repo_files : Map[String, String] = Map([
    ("libs/warden/proofs/kernel.mbt", warden_src),
    ("libs/validate/proofs/kernel.mbt", validate_src),
  ])
  let store = @ev.AttachmentStore::new()

  // Build verified receipt strictly for subset {libs/warden/proofs (9), libs/validate/proofs (7)} (NO CLI!)
  let (raw, raw_sha, rcpt_sha, issuers, trust) = build_q14_test_receipt(
    tree,
    "x-sf.goals_proved",
    16,
    reads=[
      {
        path: "libs/warden/proofs/kernel.mbt",
        sha256: @ev.sha256_utf8_hex(warden_src),
      },
      {
        path: "libs/validate/proofs/kernel.mbt",
        sha256: @ev.sha256_utf8_hex(validate_src),
      },
    ],
    extra_extensions=[
      {
        key: "x-sf.pkg.libs/warden/proofs.goals_proved",
        value: @ev.ExtensionValue::ExtInt(9),
      },
      {
        key: "x-sf.pkg.libs/validate/proofs.goals_proved",
        value: @ev.ExtensionValue::ExtInt(7),
      },
    ],
  )
  let receipts_map : Map[String, Bytes] = Map([
    (raw_sha, raw),
    (rcpt_sha, raw),
  ])

  // Generator MUST reject hardcoded package paths in metric.label
  assert_true(
    generate_release_manual({
      title: "Bad Hardcoded Label",
      release_version: "1.0.0",
      tree_oid: tree,
      anchors: [],
      metrics: [
        {
          id: "METRIC-DUAL-PRELUDE-PROOFS",
          label: "Goals across libs/warden/proofs, libs/validate/proofs, and libs/cli/proofs",
          metric_key: "x-sf.goals_proved",
          expected_envelope_sha256: raw_sha,
          raw_receipt_bytes: raw,
        },
      ],
      hand_typed_metrics: [],
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: store,
      read_store: None,
    })
    is Err(UnverifiedManualMetric(..)),
  )

  // Positive: subset {Warden, Validate} derives ONLY those 2 packages with exact subtotals and ZERO mention of CLI!
  let manual_md = match
    generate_release_manual({
      title: "Silverfire v1.0.0 Generated Release Manual",
      release_version: "1.0.0",
      tree_oid: tree,
      anchors: [
        {
          id: "ANCHOR-WARDEN-PROOF",
          rel_path: "libs/warden/proofs/kernel.mbt",
          line_no: 1,
          symbol: "q09_pack_can_disable_check",
          description: "Warden proof kernel",
        },
      ],
      metrics: [
        {
          id: "METRIC-DUAL-PRELUDE-PROOFS",
          label: "Live dual-prelude proved goals",
          metric_key: "x-sf.goals_proved",
          expected_envelope_sha256: raw_sha,
          raw_receipt_bytes: raw,
        },
      ],
      hand_typed_metrics: [],
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: store,
      read_store: None,
    }) {
    Ok(md) => md
    Err(e) => abort("expected subset manual generation to pass: " + @debug.to_string(e))
  }
  assert_true(
    manual_md.contains(
      "packages: `libs/validate/proofs (7), libs/warden/proofs (9)`",
    ),
  )
  assert_false(manual_md.contains("cli"))
  assert_false(manual_md.contains("CLI"))
  let rep_ok = verify_release_manual_gate(
    manual_md, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_true(rep_ok.passed)
  assert_eq(rep_ok.metrics_verified, 1)

  // Helper to replace ONLY the displayed package list while keeping total `16` and sf-metric marker intact!
  let orig_pkgs = "packages: `libs/validate/proofs (7), libs/warden/proofs (9)`"

  // Negative 1: add unrun package `libs/cli/proofs (0)` (keeping total 16 and marker intact) -> MUST FAIL!
  let added_cli = manual_md.replace(
    old=orig_pkgs,
    new="packages: `libs/validate/proofs (7), libs/warden/proofs (9), libs/cli/proofs (0)`",
  )
  assert_true(added_cli != manual_md)
  let rep_added_cli = verify_release_manual_gate(
    added_cli, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_added_cli.passed)
  assert_true(
    rep_added_cli.violations.length() > 0 &&
    rep_added_cli.violations[0].contains("package-list/subtotal mismatch"),
  )

  // Negative 1b: add unrun short label `CLI (0)` (keeping total 16 and marker intact) -> MUST FAIL!
  let added_short_cli = manual_md.replace(
    old=orig_pkgs,
    new="packages: `libs/validate/proofs (7), libs/warden/proofs (9), CLI (0)`",
  )
  let rep_short_cli = verify_release_manual_gate(
    added_short_cli, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_short_cli.passed)
  assert_true(
    rep_short_cli.violations.length() > 0 &&
    rep_short_cli.violations[0].contains("package-list/subtotal mismatch"),
  )

  // Negative 2: swap package name `libs/validate/proofs` -> `libs/cli/proofs` (keeping counts 7, 9, total 16, and marker intact!) -> MUST FAIL!
  let swapped_name = manual_md.replace(
    old=orig_pkgs,
    new="packages: `libs/cli/proofs (7), libs/warden/proofs (9)`",
  )
  let rep_swapped_name = verify_release_manual_gate(
    swapped_name, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_swapped_name.passed)
  assert_true(
    rep_swapped_name.violations.length() > 0 &&
    rep_swapped_name.violations[0].contains("package-list/subtotal mismatch"),
  )

  // Negative 3: swap per-package subtotals `7 <-> 9` (keeping total 16 and marker intact!) -> MUST FAIL!
  let swapped_counts = manual_md.replace(
    old=orig_pkgs,
    new="packages: `libs/validate/proofs (9), libs/warden/proofs (7)`",
  )
  let rep_swapped_counts = verify_release_manual_gate(
    swapped_counts, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_swapped_counts.passed)
  assert_true(
    rep_swapped_counts.violations.length() > 0 &&
    rep_swapped_counts.violations[0].contains("package-list/subtotal mismatch"),
  )

  // Negative 4: omit a run package (keeping total 16 and marker intact!) -> MUST FAIL!
  let omitted_pkg = manual_md.replace(
    old=orig_pkgs,
    new="packages: `libs/warden/proofs (9)`",
  )
  let rep_omitted = verify_release_manual_gate(
    omitted_pkg, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_omitted.passed)
  assert_true(
    rep_omitted.violations.length() > 0 &&
    rep_omitted.violations[0].contains("package-list/subtotal mismatch"),
  )

  // Negative 5: inject unrun package reference in prose label outside `packages: ...` -> MUST FAIL!
  let prose_unrun = manual_md.replace(
    old="Live dual-prelude proved goals — ",
    new="Live dual-prelude proved goals (and libs/cli/proofs) — ",
  )
  let rep_prose_unrun = verify_release_manual_gate(
    prose_unrun, tree, repo_files, receipts_map, issuers, trust, store, None,
  )
  assert_false(rep_prose_unrun.passed)
  assert_true(
    rep_prose_unrun.violations.length() > 0 &&
    rep_prose_unrun.violations[0].contains("package-list/subtotal mismatch"),
  )
}

///|
test "q14_23_24_25_26_27_change_root_ledger_generator_spec_gate_fixtures_and_interop" {
  // Q14-23 acceptance: writes strictly at openspec/changes/<change>/obligations.mars
  let (out_path, mars_txt) = match
    generate_change_root_ledger("sample-change", "SampleChange", [
      {
        name: "R01",
        title: "Sample obligation",
        uid: "11111111-2222-4333-8444-555555555555",
        digest: "sha256-ears-utf8-v1:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
        statement: "The sample system shall satisfy R01.",
      },
    ]) {
    Ok(v) => v
    Err(e) => abort("expected canonical ledger generation: " + e)
  }
  assert_eq(out_path, "openspec/changes/sample-change/obligations.mars")
  assert_true(mars_txt.contains("mars 1.0"))
  assert_true(mars_txt.contains("requirement R01"))

  // Q14-23 negative control: rejects obligations.delta.mars and openspec/specs overrides
  assert_true(
    generate_change_root_ledger(
      "sample-change",
      "SampleChange",
      [],
      output_path_override="openspec/specs/sample-change/obligations.mars",
    )
    is Err(_),
  )
  assert_true(
    generate_change_root_ledger(
      "sample-change",
      "SampleChange",
      [],
      output_path_override="openspec/changes/sample-change/specs/cap/obligations.delta.mars",
    )
    is Err(_),
  )

  // Q14-24 acceptance & negative control
  let clean_layout = check_spec_gate_ledger_layout([
    "openspec/changes/sample-change/obligations.mars",
    "spec/SILVERFIRE.mars",
  ])
  assert_true(clean_layout.passed)
  assert_eq(
    clean_layout.accepted_ledgers,
    ["openspec/changes/sample-change/obligations.mars"],
  )

  let bad_specs = check_spec_gate_ledger_layout([
    "openspec/specs/sample/obligations.mars",
  ])
  assert_false(bad_specs.passed)
  assert_true(bad_specs.violations[0].contains("openspec/specs/sample/obligations.mars"))

  let bad_delta = check_spec_gate_ledger_layout([
    "openspec/changes/sample/obligations.mars",
    "openspec/changes/sample/specs/cap/obligations.delta.mars",
  ])
  assert_false(bad_delta.passed)
  assert_true(bad_delta.violations[0].contains("obligations.delta.mars"))

  // Q14-25 executable fixture
  assert_true(run_spec_gate_fixture_change_root() is Ok(_))

  // Q14-26 executable fixture (positive with real gate, negative with defective permissive gate)
  assert_true(
    run_spec_gate_fixture_specs_dir(check_spec_gate_ledger_layout) is Ok(_),
  )
  let defective_permissive_gate = fn(paths : Array[String]) -> SpecGateReport {
    { passed: true, accepted_ledgers: paths, violations: [] }
  }
  assert_true(run_spec_gate_fixture_specs_dir(defective_permissive_gate) is Err(_))

  // Q14-27 acceptance & negative control
  let good_interop =
    #|# Interop Ledger Layout
    #|
    #|The canonical change-root ledger path is `openspec/changes/<change>/obligations.mars`.
    #|The spec gate rejects any legacy ledger under `openspec/specs/<capability>/obligations.mars`
    #|and rejects any `obligations.delta.mars` file.
  assert_true(check_interop_spec_change_root_layout(good_interop) is Ok(_))

  let outdated_interop =
    #|Place the module at `openspec/specs/<capability>/obligations.mars` next to its `spec.md`.
    #|Put the delta at `openspec/changes/<change>/specs/<capability>/obligations.delta.mars`.
  assert_true(check_interop_spec_change_root_layout(outdated_interop) is Err(_))
}
