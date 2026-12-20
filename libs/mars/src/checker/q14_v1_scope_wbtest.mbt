///|
/// Whitebox tests for T14 (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`):
/// - `Q14-01`: Freeze gate reads 121-ID minimum requirement set from ONE on-disk file
///   and verifies its SHA-256 against `run_open_binding.min_requirements_sha256`
///   inside an independently `libs/evidence` `GateVerifier`-verified run-open `ReceiptV2`.
/// - `Q14-02`: Compares both file SHA-256 and run-open receipt SHA-256 against an
///   out-of-band council-approved digest (`Q14-02[unapproved-min-set-digest]`).
/// - `Q14-03`: Rejects release plans omitting even 1 ID (`Q14-03[plan-missing-req-id]`);
///   accepts exact 121 or superset `121 + 2`.
/// - `Q14-04`: Requires every minimum requirement ID to have a verified `passed`/`proved`
///   `ReceiptV2` on the exact current git `HEAD^{tree}` with `dirty_count == 0`
///   (`Q14-04[missing-passed-receipt]`).
/// - `Q14-05`: Awards ZERO discharge credit to any disabled/stubbed/omitted path
///   (`Q14-05[disabled-path-no-credit]`), crediting enabled verified paths normally.
/// - `Q14-06`: Clean-install build verification gate (`Q14-06[clean-install-build-failed]`).
/// - `Q14-07`: Crypto pack 6-stage pipeline wireup (`stage-1`..`stage-6`,
///   `Q14-07[incomplete-stage-chain]`).
/// - `Q14-08`: Non-crypto example stages 1-4 + zero-crypto-import enforcement
///   (`Q14-08[noncrypto-imports-crypto]`).
/// - `Q14-10`: Non-crypto Stage 5 EasyCrypt functional specification gate governed by
///   `@proofs.non_crypto_stage5_easycrypt_spec_ok` (`Q14-10[missing-easycrypt-spec]`).
/// - `Q14-11`: Core zero-crypto transitive closure check (`Q14-11[core-crypto-edge]`).

///|
fn q14_wb_tree40(ch : String) -> String {
  let sb = StringBuilder(capacity=40)
  for _ in 0..<40 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn q14_wb_sha64(label : String) -> String {
  @ev.sha256_utf8_hex(label)
}

///|
fn q14_wb_limits() -> @ev.ReceiptLimits {
  { timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(2) }
}

///|
fn q14_wb_prov(tool : String) -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-19T22:00:00Z",
    finished_at: "2026-12-19T22:00:01Z",
    exit_code: 0,
    tool,
    command: [tool, "check"],
    host: "tyr-wbtest",
  }
}

///|
fn q14_wb_make_verifier() -> (
  @ev.IssuerRegistry,
  @ev.GateVerifier,
  @ev.AttachmentStore,
) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let tc = @ev.TrustCatalog::new(
    catalog_name="q14-wb-strict",
    catalog_sha256=q14_wb_sha64("q14-wb-strict"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=tc)
  let att = @ev.AttachmentStore::new()
  (issuers, gv, att)
}

///|
fn q14_wb_make_run_open(
  issuers : @ev.IssuerRegistry,
  tree : String,
  tc_digest : String,
  min_req_sha : String,
) -> (Bytes, String, String) {
  let r = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_digest,
    checker_digest=q14_wb_sha64("mars1-checker"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-scope-freeze",
    budget="fixed-v1-budget",
    min_requirements_sha256=min_req_sha,
    limits=q14_wb_limits(),
    provenance=q14_wb_prov("mars1"),
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, r.receipt_sha256())
}

///|
fn q14_wb_make_evidence_receipt(
  row : String,
  tree : String,
  dirty_count : Int,
  tc_digest : String,
  result : @ev.EvidenceStatus,
  extensions? : Array[@ev.ExtensionSlot] = [],
) -> (Bytes, String, String) {
  let r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result~,
    evidence_level=@ev.L1,
    tree~,
    dirty_count~,
    row~,
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_digest,
    limits=q14_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance=q14_wb_prov("mars1"),
    extensions~,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, r.receipt_sha256())
}

///|
fn q14_wb_make_stage_gate_receipt(
  stage_id : String,
  parent_digest : String,
  ev_digest : String,
  tree : String,
  tc_digest : String,
  att : @ev.AttachmentStore,
) -> (Bytes, String, String) {
  let row = "STAGE-" + stage_id
  let report_bytes = @utf8.encode("audit-report-" + stage_id)
  let approval : @ev.AuditApprovalRecord = {
    approval_id: "appr-" + stage_id,
    subject: row,
    tree_oid: tree,
    decision: @ev.Approved,
    auditor_id: "auditor-v1",
    round: 1,
    report_sha256: @ev.sha256_bytes_hex(report_bytes),
  }
  let appr_ref = att.store_audit_approval(approval).unwrap()
  let appr_sha = approval.digest_sha256()
  let replay_bytes = @utf8.encode("replay-log-" + stage_id)
  let replay_ref = att.store_bytes(
    name="replay_log",
    media_type="text/plain",
    replay_bytes,
  )
  let replay_sha = replay_ref.sha256
  let r = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row~,
    method_name="stage-gate",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_digest,
    limits=q14_wb_limits(),
    reads=[],
    attachments=[appr_ref, replay_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    provenance=q14_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString(stage_id) },
      { key: "x-pipeline.stop_reason", value: @ev.ExtString("done") },
    ],
    parent_digests=[parent_digest],
    gate_binding=Some({
      evidence_digests: [ev_digest],
      replay_log_sha256: replay_sha,
      audit_approval: approval,
      audit_approval_sha256: appr_sha,
    }),
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, r.receipt_sha256())
}

///|
fn q14_wb_make_min_set_121() -> (Array[String], Bytes, String) {
  let ids : Array[String] = []
  let sb = StringBuilder(capacity=1024)
  for i = 1; i <= 121; i = i + 1 {
    let id = "Q14-REQ-" + i.to_string()
    ids.push(id)
    sb.write_string(id)
    sb.write_char('\n')
  }
  let raw = @utf8.encode(sb.to_string())
  let sha = @ev.sha256_bytes_hex(raw)
  (ids, raw, sha)
}

///|
test "Q14-01 & Q14-02: min requirement set binding and out-of-band approved digest enforcement" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("a")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let (ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)

  // Acceptance: valid file + verified run-open + matching out-of-band approved digest
  let ok_res = verify_v1_min_requirement_set(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    gv,
    att,
  )
  assert_true(ok_res.ok)
  assert_eq(ok_res.verdict, Passed)
  assert_eq(ok_res.req_ids.length(), ids.length())
  assert_eq(ok_res.file_sha256, set_sha)

  // Q14-01 negative control: missing file
  let no_file = verify_v1_min_requirement_set(
    None,
    Some(ro_raw),
    ro_env,
    set_sha,
    gv,
    att,
  )
  assert_false(no_file.ok)
  assert_true(
    no_file.reasons.iter().any(fn(r) { r.contains("Q14-01[missing-min-req-file]") }),
  )

  // Q14-01 negative control: wrong outer envelope digest rejected by GateVerifier
  let bad_env = verify_v1_min_requirement_set(
    Some(raw_set),
    Some(ro_raw),
    q14_wb_sha64("wrong-envelope"),
    set_sha,
    gv,
    att,
  )
  assert_false(bad_env.ok)
  assert_true(
    bad_env.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-01[run-open-receipt-unverified]") }),
  )

  // Q14-02 acceptance: file edited (and even re-pinned in a rogue run-open!) without
  // matching the out-of-band council-approved digest -> REJECTED!
  let edited_raw = @utf8.encode("Q14-REQ-1\nQ14-REQ-2\n")
  let edited_sha = @ev.sha256_bytes_hex(edited_raw)
  let (rogue_ro, rogue_env, _) = q14_wb_make_run_open(
    issuers, tree, tc_dig, edited_sha,
  )
  let unapproved = verify_v1_min_requirement_set(
    Some(edited_raw),
    Some(rogue_ro),
    rogue_env,
    set_sha,
    gv,
    att,
  )
  assert_false(unapproved.ok)
  assert_eq(unapproved.verdict, Failed)
  assert_true(
    unapproved.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-02[unapproved-min-set-digest]") }),
  )
}

///|
test "Q14-03: release plan completeness rejects missing ID and accepts exact 121 or 121+2 superset" {
  let (ids, _, _) = q14_wb_make_min_set_121()

  // Exact 121 -> pass
  let exact = check_v1_release_plan_completeness(ids, ids)
  assert_true(exact.ok)
  assert_eq(exact.missing_ids.length(), 0)

  // Superset 121 + 2 -> pass
  let superset = ids.copy()
  superset.push("PROJ-EXTRA-1")
  superset.push("PROJ-EXTRA-2")
  let sup_res = check_v1_release_plan_completeness(ids, superset)
  assert_true(sup_res.ok)
  assert_eq(sup_res.missing_ids.length(), 0)
  assert_eq(sup_res.extra_ids.length(), 2)

  // Missing 1 ID -> fail closed naming it
  let omitted : Array[String] = []
  for id in ids {
    if id != "Q14-REQ-42" {
      omitted.push(id)
    }
  }
  let miss_res = check_v1_release_plan_completeness(ids, omitted)
  assert_false(miss_res.ok)
  assert_eq(miss_res.verdict, Failed)
  assert_eq(miss_res.missing_ids, ["Q14-REQ-42"])
  // Duplicate ID in release plan -> fail closed!
  let dup_plan = ids.copy()
  dup_plan.push("Q14-REQ-1")
  let dup_res = check_v1_release_plan_completeness(ids, dup_plan)
  assert_false(dup_res.ok)
  assert_true(
    dup_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-03[duplicate-plan-req-id]") }),
  )
}

///|
test "Q14-04 & Q14-05: freeze gate requires fresh passed receipts on current clean tree and awards zero credit to disabled paths" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("b")
  let old_tree = q14_wb_tree40("c")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let min_ids = ["Q01-01", "Q01-10", "Q14-12"]
  let raw_set = @utf8.encode("Q01-01\nQ01-10\nQ14-12\n")
  let set_sha = @ev.sha256_bytes_hex(raw_set)
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)

  let (r1, e1, _) = q14_wb_make_evidence_receipt(
    "Q01-01", tree, 0, tc_dig, @ev.Passed,
  )
  let (r2, e2, _) = q14_wb_make_evidence_receipt(
    "Q01-10", tree, 0, tc_dig, @ev.Proved,
  )
  let (r3, e3, _) = q14_wb_make_evidence_receipt(
    "Q14-12", tree, 0, tc_dig, @ev.Passed,
  )

  let subs_ok : Array[V1RequirementReceiptSubmission] = [
    {
      expected_req_id: "Q01-01",
      receipt_bytes: r1,
      expected_envelope_sha256: e1,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
    {
      expected_req_id: "Q01-10",
      receipt_bytes: r2,
      expected_envelope_sha256: e2,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
    {
      expected_req_id: "Q14-12",
      receipt_bytes: r3,
      expected_envelope_sha256: e3,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
  ]

  // Positive: all 3 verified on current clean tree
  let ok_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_ok,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_true(ok_fg.ok)
  assert_eq(ok_fg.verdict, Passed)
  assert_eq(ok_fg.verified_passed_ids.length(), 3)

  // Q14-04 negative control: stale receipt from older tree for Q14-12
  let (r3_stale, e3_stale, _) = q14_wb_make_evidence_receipt(
    "Q14-12", old_tree, 0, tc_dig, @ev.Passed,
  )
  let subs_stale = [
    subs_ok[0],
    subs_ok[1],
    {
      expected_req_id: "Q14-12",
      receipt_bytes: r3_stale,
      expected_envelope_sha256: e3_stale,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
  ]
  let stale_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_stale,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(stale_fg.ok)
  assert_true(stale_fg.missing_or_failed_ids.contains("Q14-12"))
  assert_true(
    stale_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[missing-passed-receipt]") }),
  )

  // Q14-04 negative control: failed verdict receipt on current tree -> REJECTED!
  let (r3_fail, e3_fail, _) = q14_wb_make_evidence_receipt(
    "Q14-12", tree, 0, tc_dig, @ev.Failed,
  )
  let subs_fail = [
    subs_ok[0],
    subs_ok[1],
    {
      expected_req_id: "Q14-12",
      receipt_bytes: r3_fail,
      expected_envelope_sha256: e3_fail,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
  ]
  let fail_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_fail,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(fail_fg.ok)
  assert_true(fail_fg.missing_or_failed_ids.contains("Q14-12"))
  assert_true(
    fail_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[missing-passed-receipt]") }),
  )

  // Q14-04 negative control: duplicate receipt submission for Q01-01 -> REJECTED fail-closed!
  let subs_dup = [subs_ok[0], subs_ok[0], subs_ok[1], subs_ok[2]]
  let dup_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_dup,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(dup_fg.ok)
  assert_true(
    dup_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[duplicate-req-receipt]") }),
  )

  // Q14-04 negative control: dirty tree (dirty_count == 1) -> REJECTED!
  let dirty_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_ok,
    tree,
    1,
    tc_dig,
    gv,
    att,
  )
  assert_false(dirty_fg.ok)
  assert_true(
    dirty_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[missing-passed-receipt]") }),
  )

  // Q14-05 negative control: disabled path awards ZERO credit and blocks freeze!
  let subs_disabled = [
    subs_ok[0],
    subs_ok[1],
    { ..subs_ok[2], path_id: "native-disabled", disabled: true },
  ]
  let dis_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_disabled,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(dis_fg.ok)
  assert_true(dis_fg.missing_or_failed_ids.contains("Q14-12"))
  assert_true(
    dis_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-05[disabled-path-no-credit]") }),
  )

  // Standalone Q14-05 path credit tally check
  let path_res = evaluate_v1_release_path_credits(
    [
      {
        path_id: "enabled-path",
        obligations: ["Q01-01"],
        disabled: false,
        stubbed: false,
        omitted_from_active: false,
        receipt_bytes: Some(r1),
        expected_envelope_sha256: e1,
      },
      {
        path_id: "stubbed-path",
        obligations: ["Q14-12"],
        disabled: false,
        stubbed: true,
        omitted_from_active: false,
        receipt_bytes: Some(r3),
        expected_envelope_sha256: e3,
      },
    ],
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(path_res.ok)
  assert_eq(path_res.credited_obligations, ["Q01-01"])
  assert_eq(path_res.unsatisfied_obligations, ["Q14-12"])
  assert_true(
    path_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-05[disabled-path-no-credit]") }),
  )
}

///|
test "Q14-11: core zero-crypto transitive closure passes clean core and rejects direct or transitive crypto/cardano edges" {
  let clean_nodes : Array[V1ModuleGraphNode] = [
    {
      rel_dir: "libs/mars",
      module_name: "hoskinson/agentic_mars",
      moon_mod_content: "name = \"hoskinson/agentic_mars\"\nimport {\n  \"hoskinson/agentic_evidence@0.1.0\",\n  \"moonbitlang/x@0.5.9\",\n}\n",
      moon_work_content: "members = [\".\", \"../evidence\", \"../../vendor/moonbitlang_x\"]\n",
      moon_pkg_contents: [
        "import {\n  \"hoskinson/agentic_evidence\" @ev,\n  \"moonbitlang/x/crypto\",\n}\n",
      ],
    },
    {
      rel_dir: "libs/evidence",
      module_name: "hoskinson/agentic_evidence",
      moon_mod_content: "name = \"hoskinson/agentic_evidence\"\nimport {\n  \"moonbitlang/x@0.5.9\",\n}\n",
      moon_work_content: "",
      moon_pkg_contents: ["import {\n  \"moonbitlang/x/crypto\",\n}\n"],
    },
  ]
  let clean_res = check_v1_core_zero_crypto_closure(
    ["libs/mars", "libs/evidence"],
    clean_nodes,
  )
  assert_true(clean_res.ok)
  assert_eq(clean_res.verdict, Passed)
  assert_eq(clean_res.crypto_edges.length(), 0)
  assert_eq(clean_res.cardano_edges.length(), 0)

  // Negative control: transitive 2-hop edge libs/mars -> libs/evidence -> hoskinson/agentic_crypto_core
  let transitive_bad_nodes : Array[V1ModuleGraphNode] = [
    clean_nodes[0],
    {
      rel_dir: "libs/evidence",
      module_name: "hoskinson/agentic_evidence",
      moon_mod_content: "name = \"hoskinson/agentic_evidence\"\nimport {\n  \"hoskinson/agentic_crypto_core@0.3.0\",\n}\n",
      moon_work_content: "members = [\".\", \"../crypto_core\"]\n",
      moon_pkg_contents: [
        "import {\n  \"hoskinson/agentic_crypto_core\" @cc,\n}\n",
      ],
    },
  ]
  let bad_res = check_v1_core_zero_crypto_closure(
    ["libs/mars"],
    transitive_bad_nodes,
  )
  assert_false(bad_res.ok)
  assert_eq(bad_res.verdict, Failed)
  assert_true(bad_res.crypto_edges.length() > 0)
  assert_true(
    bad_res.reasons.iter().any(fn(r) { r.contains("Q14-11[core-crypto-edge]") }),
  )

  // Negative control: direct cardano edge
  let cardano_bad : Array[V1ModuleGraphNode] = [
    {
      rel_dir: "libs/cells",
      module_name: "hoskinson/agentic_cells",
      moon_mod_content: "name = \"hoskinson/agentic_cells\"\nimport {\n  \"hoskinson/cardano_ledger@0.1.0\",\n}\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
  ]
  let cardano_res = check_v1_core_zero_crypto_closure(
    ["libs/cells"],
    cardano_bad,
  )
  assert_false(cardano_res.ok)
  assert_true(cardano_res.cardano_edges.length() > 0)
  assert_true(
    cardano_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-11[core-crypto-edge]") }),
  )
}

///|
test "Q14-06: clean-install gate passes cacheless frozen builds and rejects local-cache failure" {
  let ok_res = evaluate_v1_clean_install_gate([
    {
      target_dir: "examples/silverfire-noncrypto",
      copied_clean: true,
      no_local_cache_copied: true,
      frozen_build_ok: true,
      network_fetch_count: 0,
      detail: "ok",
    },
  ])
  assert_true(ok_res.ok)
  assert_eq(ok_res.verdict, Passed)

  let bad_res = evaluate_v1_clean_install_gate([
    {
      target_dir: "examples/cache-reliant",
      copied_clean: true,
      no_local_cache_copied: true,
      frozen_build_ok: false,
      network_fetch_count: 0,
      detail: "missing untracked cache artifact",
    },
  ])
  assert_false(bad_res.ok)
  assert_eq(bad_res.verdict, Failed)
  assert_true(
    bad_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-06[clean-install-build-failed]") }),
  )
}

///|
test "Q14-07: crypto pack 6-stage wireup accepts full chain and rejects missing stage-4b or stage-6" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("d")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let (_, _, ev_dig) = q14_wb_make_evidence_receipt(
    "Q14-07", tree, 0, tc_dig, @ev.Passed,
  )
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    q14_wb_sha64("min-set"),
  )

  let pack_json =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "pipeline_stages": [
    #|    { "stage_id": "stage-1", "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "parent_stage": "run-open", "required": true },
    #|    { "stage_id": "stage-2", "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "parent_stage": "stage-1", "required": true },
    #|    { "stage_id": "stage-3", "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-2", "required": true },
    #|    { "stage_id": "stage-4a", "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-3", "required": true },
    #|    { "stage_id": "stage-4b", "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-4a", "required": true },
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}

  let subs : Array[V1StageReceiptSubmission] = []
  let mut parent = ro_dig
  for st in v1_crypto_six_stage_ids() {
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st, parent, ev_dig, tree, tc_dig, att,
    )
    subs.push({
      stage_id: st,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
    })
    parent = dig
  }

  let ok_res = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_true(ok_res.ok)
  assert_eq(ok_res.verified_stages.length(), 7)

  // Negative control: omit stage-6
  let without_s6 : Array[V1StageReceiptSubmission] = []
  for s in subs {
    if s.stage_id != "stage-6" {
      without_s6.push(s)
    }
  }
  let bad_s6 = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    without_s6,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(bad_s6.ok)
  assert_true(bad_s6.missing_stages.contains("stage-6"))
  assert_true(
    bad_s6.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[incomplete-stage-chain]") }),
  )

  // Negative control: omit stage-4b
  let without_s4b : Array[V1StageReceiptSubmission] = []
  for s in subs {
    if s.stage_id != "stage-4b" {
      without_s4b.push(s)
    }
  }
  let bad_s4b = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    without_s4b,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(bad_s4b.ok)
  assert_true(
    bad_s4b.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[incomplete-stage-chain]") }),
  )
}

///|
test "Q14-08 & Q14-10: non-crypto example stages 1-4 zero-crypto rule and Stage 5 EasyCrypt spec gate" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("e")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let (_, _, ev_dig) = q14_wb_make_evidence_receipt(
    "Q14-08", tree, 0, tc_dig, @ev.Passed,
  )
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    q14_wb_sha64("min-set"),
  )

  let clean_ex : V1ModuleGraphNode = {
    rel_dir: "examples/silverfire-noncrypto",
    module_name: "selune/silverfire_noncrypto",
    moon_mod_content: "name = \"selune/silverfire_noncrypto\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\n",
    moon_work_content: "",
    moon_pkg_contents: ["proof_enabled = true\n"],
  }

  let subs : Array[V1StageReceiptSubmission] = []
  let mut parent = ro_dig
  for st in v1_noncrypto_stage1to4_ids() {
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st, parent, ev_dig, tree, tc_dig, att,
    )
    subs.push({
      stage_id: st,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
    })
    parent = dig
  }

  let ok_nc = check_v1_noncrypto_stages_1_to_4(
    clean_ex,
    Some(ro_raw),
    ro_env,
    subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_true(ok_nc.ok)
  assert_eq(ok_nc.verified_stages.length(), 5)

  // Q14-08 negative control: example moon.mod adds crypto import -> REJECTED!
  let tainted_ex : V1ModuleGraphNode = {
    ..clean_ex,
    moon_mod_content: "name = \"selune/silverfire_noncrypto\"\nimport {\n  \"hoskinson/agentic_crypto_core@0.3.0\",\n}\n",
  }
  let bad_nc = check_v1_noncrypto_stages_1_to_4(
    tainted_ex,
    Some(ro_raw),
    ro_env,
    subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(bad_nc.ok)
  assert_true(
    bad_nc.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-08[noncrypto-imports-crypto]") }),
  )

  // Q14-10 acceptance: non-empty EasyCrypt functional spec bound to adler16_step
  let ec_src = "require import AllCore IntDiv.\nop adler16_step (s1 s2 b : int) : int * int = ((s1 + b) %% 251, (s2 + ((s1 + b) %% 251)) %% 251).\nmodule type BoundedChecksum = { proc step(s1 s2 b : int) : int * int }.\n"
  let ok_s5 = check_v1_noncrypto_stage5_easycrypt_spec(
    "examples/silverfire-noncrypto",
    "adler16_step",
    true,
    "stage5/bounded_checksum_spec.ec",
    Some(ec_src),
    clean_ex,
  )
  assert_true(ok_s5.ok)
  assert_true(ok_s5.stage5_gate_allowed)

  // Q14-10 negative control: missing .ec functional spec blocks Stage 5 gate receipt
  let bad_s5 = check_v1_noncrypto_stage5_easycrypt_spec(
    "examples/silverfire-noncrypto",
    "adler16_step",
    true,
    "stage5/bounded_checksum_spec.ec",
    None,
    clean_ex,
  )
  assert_false(bad_s5.ok)
  assert_false(bad_s5.stage5_gate_allowed)
  assert_true(
    bad_s5.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-10[missing-easycrypt-spec]") }),
  )
}
