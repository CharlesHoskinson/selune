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
  run_id? : String = "run-q14-wb",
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
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString(run_id) },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, r.receipt_sha256())
}

///|
fn q14_wb_default_moon_pin() -> String {
  q14_wb_sha64("pinned-moon-linux-x86_64")
}

///|
fn q14_wb_make_t08_prereqs(
  tree : String,
  tc_dig : String,
  moon_pin : String,
) -> Array[FrozenBuildReceipt] {
  let lock_sha = q14_wb_sha64("pinned-lock-bytes")
  let mt = make_frozen_build_receipt(
    CANONICAL_SILVERFIRE_MT_MOD,
    CANONICAL_SILVERFIRE_MT_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", ".", "cmd/selune_mcw", "cmd/sfmt_bench"],
    lock_sha,
    lock_sha,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_pin,
    built_targets=[".", "cmd/selune_mcw", "cmd/sfmt_bench"],
  )
  let web = make_frozen_build_receipt(
    CANONICAL_SILVERFIRE_MT_WEB_MOD,
    CANONICAL_SILVERFIRE_MT_WEB_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", "--target", "js", ".", "js_export"],
    lock_sha,
    lock_sha,
    0,
    0,
    Passed,
    moon_binary_sha256=moon_pin,
    built_targets=[".", "js_export", "wasm_export"],
    extra_command_argvs=[
      ["moon", "build", "--frozen", "--target", "wasm-gc", "wasm_export"],
    ],
  )
  [mt, web]
}

///|
fn q14_wb_make_evidence_receipt(
  row : String,
  tree : String,
  dirty_count : Int,
  tc_digest : String,
  result : @ev.EvidenceStatus,
  run_open_env? : String = "",
  read_store? : @ev.ReadStore? = None,
  extensions? : Array[@ev.ExtensionSlot] = [],
  moon_binary_sha256? : String = q14_wb_default_moon_pin(),
) -> (Bytes, String, String) {
  let is_mt = row == "Q14-14"
  let is_mt_web = row == "Q14-15"
  let method_name = if is_mt || is_mt_web { "frozen-build" } else { "check-row" }
  let read_path = if is_mt {
    "libs/silverfire_mt/moon.mod"
  } else if is_mt_web {
    "libs/silverfire_mt_web/moon.mod"
  } else {
    "spec/SILVERFIRE.mars"
  }
  let read_content = if is_mt {
    "name = \"hoskinson/silverfire_mt\"\n"
  } else if is_mt_web {
    "name = \"hoskinson/silverfire_mt_web\"\n"
  } else {
    "mars 1.0\nmodule Silverfire\n"
  }
  let read_entry : @ev.ReadEntry = match read_store {
    Some(rs) => rs.store_utf8(path=read_path, read_content)
    None => { path: read_path, sha256: q14_wb_sha64(read_content) }
  }
  let reads : Array[@ev.ReadEntry] = [read_entry]
  let all_ext : Array[@ev.ExtensionSlot] = [
    { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + row) },
    {
      key: "x-v1.check-command",
      value: @ev.ExtString(
        if is_mt {
          "moon build --frozen libs/silverfire_mt"
        } else if is_mt_web {
          "moon build --frozen libs/silverfire_mt_web"
        } else {
          "mars1 check " + row
        },
      ),
    },
  ]
  if run_open_env != "" {
    all_ext.push({
      key: "x-v1.run-open-envelope",
      value: @ev.ExtString(run_open_env),
    })
  }
  if is_mt {
    all_ext.push({
      key: "x-build.package",
      value: @ev.ExtString("libs/silverfire_mt"),
    })
    all_ext.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
    if moon_binary_sha256 != "" {
      all_ext.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_binary_sha256),
      })
    }
  } else if is_mt_web {
    all_ext.push({
      key: "x-build.package",
      value: @ev.ExtString("libs/silverfire_mt_web"),
    })
    all_ext.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
    if moon_binary_sha256 != "" {
      all_ext.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_binary_sha256),
      })
    }
  }
  for ex in extensions {
    all_ext.push(ex)
  }
  let prov = if is_mt {
    {
      ..q14_wb_prov("moon"),
      command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
    }
  } else if is_mt_web {
    {
      ..q14_wb_prov("moon"),
      command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
    }
  } else {
    { ..q14_wb_prov("mars1"), command: ["mars1", "check", row] }
  }
  let r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result~,
    evidence_level=@ev.L1,
    tree~,
    dirty_count~,
    row~,
    method_name~,
    backend=if is_mt || is_mt_web { "moon-build" } else { "mars1" },
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_digest,
    limits=q14_wb_limits(),
    reads~,
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance=prov,
    extensions=all_ext,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let env_sha = @ev.sha256_bytes_hex(raw)
  (raw, env_sha, r.receipt_sha256())
}

///|
fn q14_wb_stage_backend_tool_crypto(stage_id : String) -> (String, String) {
  match stage_id {
    "stage-1" => ("differential-test", "differential-test")
    "stage-2" => ("cbmc", "cbmc")
    "stage-3" => ("moon_prove", "moon")
    "stage-4a" => ("moon_prove", "moon")
    "stage-4b" => ("benchmark", "sfmt_bench")
    "stage-5" => ("easycrypt", "easycrypt")
    "stage-6" => ("benchmark", "sfmt_bench")
    _ => ("mars1", "mars1")
  }
}

///|
fn q14_wb_stage_backend_tool_noncrypto(stage_id : String) -> (String, String) {
  match stage_id {
    "stage-1" => ("moon-test", "moon")
    "stage-2" => ("mars1", "mars1")
    "stage-3" => ("moon_prove", "moon")
    "stage-4a" => ("moon_prove", "moon")
    "stage-4b" => ("benchmark", "sfmt_bench")
    _ => ("mars1", "mars1")
  }
}

///|
fn q14_wb_make_stage_gate_receipt(
  stage_id : String,
  parent_digest : String,
  ev_digest : String,
  tree : String,
  tc_digest : String,
  att : @ev.AttachmentStore,
  subject_id? : String = "",
  subject_sha256? : String = "",
  run_open_env? : String = "",
  parent_env? : String = "",
  backend? : String = "mars1",
  tool? : String = "mars1",
  reads? : Array[@ev.ReadEntry] = [],
  evidence_level? : @ev.EvidenceLevel = @ev.L1,
  result? : @ev.EvidenceStatus = @ev.Passed,
  command? : Array[String] = [],
  run_id? : String = "run-q14-wb",
  advancing? : Bool = true,
  applied_stop_reason? : String? = None,
  holding_triggers? : Array[String]? = None,
  unsatisfied_rows? : Array[String] = [],
) -> (Bytes, String, String) {
  let row = "STAGE-" + stage_id
  let report_bytes = @utf8.encode(
    "audit-report-" + subject_id + "-" + stage_id,
  )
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
  let replay_bytes = @utf8.encode("replay-log-" + subject_id + "-" + stage_id)
  let replay_ref = att.store_bytes(
    name="replay_log",
    media_type="text/plain",
    replay_bytes,
  )
  let replay_sha = replay_ref.sha256
  ignore((backend, tool, command))
  let ev_self_sha = match att.get_raw(ev_digest) {
    Some(ev_raw) =>
      match @ev.parse_receipt_v2_bytes(ev_raw) {
        Ok(ev_r) => ev_r.receipt_sha256()
        Err(_) => @ev.sha256_utf8_hex("unparseable-ev-" + ev_digest)
      }
    None =>
      if ev_digest != "" {
        @ev.sha256_utf8_hex("missing-ev-" + ev_digest)
      } else {
        ""
      }
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-pipeline.stage", value: @ev.ExtString(stage_id) },
    { key: "x-pipeline.run-id", value: @ev.ExtString(run_id) },
    { key: "x-pipeline.advancing", value: @ev.ExtBool(advancing) },
    { key: "x-pipeline.stop_reason", value: @ev.ExtString("done") },
  ]
  let default_applied = match stage_id {
    "stage-4a" => "done"
    "stage-4b" | "stage-6" => "budget"
    _ => ""
  }
  let eff_applied = match applied_stop_reason {
    Some(s) => s
    None => default_applied
  }
  let eff_holds = match holding_triggers {
    Some(h) => h
    None =>
      if default_applied != "" {
        [default_applied]
      } else {
        []
      }
  }
  if eff_applied != "" {
    exts.push({
      key: "x-pipeline.applied-stop-reason",
      value: @ev.ExtString(eff_applied),
    })
  }
  if !eff_holds.is_empty() {
    exts.push({
      key: "x-pipeline.holding-triggers",
      value: @ev.ExtStringArray(eff_holds),
    })
  }
  if !unsatisfied_rows.is_empty() {
    exts.push({
      key: "x-pipeline.unsatisfied-rows",
      value: @ev.ExtStringArray(unsatisfied_rows),
    })
  }
  if subject_id != "" {
    exts.push({ key: "x-stage.subject-id", value: @ev.ExtString(subject_id) })
  }
  if subject_sha256 != "" {
    exts.push({
      key: "x-stage.subject-sha256",
      value: @ev.ExtString(subject_sha256),
    })
  }
  if run_open_env != "" {
    exts.push({
      key: "x-stage.run-open-envelope",
      value: @ev.ExtString(run_open_env),
    })
  }
  if parent_env != "" {
    exts.push({
      key: "x-stage.parent-envelope",
      value: @ev.ExtString(parent_env),
    })
  }
  if ev_digest != "" && ev_self_sha != "" {
    exts.push({
      key: "x-stage.evidence-sha256",
      value: @ev.ExtString(ev_self_sha),
    })
    exts.push({
      key: "x-stage.evidence-envelopes",
      value: @ev.ExtStringArray([ev_self_sha + "=" + ev_digest]),
    })
  }
  let prov = {
    ..q14_wb_prov("coordinator"),
    command: ["coordinator", "stage-gate", stage_id],
  }
  let r = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result~,
    evidence_level~,
    tree~,
    dirty_count=0,
    row~,
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_digest,
    limits=q14_wb_limits(),
    reads~,
    attachments=[appr_ref, replay_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    provenance=prov,
    extensions=exts,
    parent_digests=[parent_digest],
    gate_binding=Some({
      evidence_digests: [ev_self_sha],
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
  let ids : Array[String] = [
    "Q01-01", "Q01-10", "Q02-01", "Q02-02", "Q02-03", "Q02-04", "Q02-05", "Q02-06",
    "Q02-07", "Q02-08", "Q02-09", "Q02-10", "Q02-11", "Q02-12", "Q02-13", "Q02-14",
    "Q02-15", "Q02-16", "Q02-17", "Q02-18", "Q02-19", "Q02-20", "Q02-21", "Q02-22",
    "Q02-23", "Q02-24", "Q02-25", "Q02-26", "Q02-27", "Q02-28", "Q02-29", "Q02-30",
    "Q02-31", "Q02-32", "Q02-33", "Q02-34", "Q02-35", "Q02-36", "Q02-37", "Q02-38",
    "Q02-39", "Q02-40", "Q02-41", "Q02-42", "Q02-43", "Q02-44", "Q02-45", "Q02-46",
    "Q02-47", "Q02-48", "Q02-49", "Q02-50", "Q02-51", "Q02-52", "Q02-53", "Q02-54",
    "Q02-55", "Q02-56", "Q03-05", "Q03-06", "Q03-07", "Q03-08", "Q03-09", "Q03-11",
    "Q03-15", "Q04-01", "Q05-01", "Q05-02", "Q05-04", "Q05-05", "Q08-01", "Q08-02",
    "Q08-05", "Q08-06", "Q08-07", "Q08-08", "Q08-09", "Q08-10", "Q08-11", "Q08-12",
    "Q08-13", "Q08-14", "Q08-15", "Q08-16", "Q08-17", "Q08-18", "Q08-19", "Q08-20",
    "Q08-21", "Q08-22", "Q08-23", "Q08-24", "Q08-25", "Q08-27", "Q08-28", "Q08-29",
    "Q10-08", "Q10-09", "Q10-10", "Q10-11", "Q12-02", "Q12-03", "Q14-12", "Q14-13",
    "Q14-14", "Q14-15", "Q14-16", "Q14-17", "Q14-18", "Q14-19", "Q14-20", "Q14-21",
    "Q14-22", "Q14-23", "Q14-24", "Q14-25", "Q14-26", "Q14-27", "Q14-28", "Q14-29",
    "Q14-30",
  ]
  let sb = StringBuilder(capacity=1024)
  for id in ids {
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
    if id != "Q14-30" {
      omitted.push(id)
    }
  }
  let miss_res = check_v1_release_plan_completeness(ids, omitted)
  assert_false(miss_res.ok)
  assert_eq(miss_res.verdict, Failed)
  assert_eq(miss_res.missing_ids, ["Q14-30"])
  // Duplicate ID in release plan -> fail closed!
  let dup_plan = ids.copy()
  dup_plan.push("Q01-01")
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
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  assert_eq(set_sha, V1_CANONICAL_MIN_REQ_SET_SHA256)
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let rs = @ev.ReadStore::new()

  let subs_ok : Array[V1RequirementReceiptSubmission] = []
  let mut r1 = b""
  let mut e1 = ""
  let mut r3 = b""
  let mut e3 = ""
  let mut idx_q14_12 = 0
  for idx, id in min_ids {
    let verdict = if id == "Q01-10" { @ev.Proved } else { @ev.Passed }
    let (rb, env, _) = q14_wb_make_evidence_receipt(
      id,
      tree,
      0,
      tc_dig,
      verdict,
      run_open_env=ro_env,
      read_store=Some(rs),
    )
    if id == "Q01-01" {
      r1 = rb
      e1 = env
    }
    if id == "Q14-12" {
      r3 = rb
      e3 = env
      idx_q14_12 = idx
    }
    subs_ok.push({
      expected_req_id: id,
      receipt_bytes: rb,
      expected_envelope_sha256: env,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }

  // Positive: all 121 verified on current clean tree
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
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_true(ok_fg.ok)
  assert_eq(ok_fg.verdict, Passed)
  assert_eq(ok_fg.verified_passed_ids.length(), 121)

  // Q14-04 negative control: stale receipt from older tree for Q14-12
  let (r3_stale, e3_stale, _) = q14_wb_make_evidence_receipt(
    "Q14-12",
    old_tree,
    0,
    tc_dig,
    @ev.Passed,
    run_open_env=ro_env,
    read_store=Some(rs),
  )
  let subs_stale = subs_ok.copy()
  subs_stale[idx_q14_12] = {
    expected_req_id: "Q14-12",
    receipt_bytes: r3_stale,
    expected_envelope_sha256: e3_stale,
    path_id: "active-lane",
    disabled: false,
    stubbed: false,
    omitted_from_active: false,
  }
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
    read_store=Some(rs),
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
    "Q14-12",
    tree,
    0,
    tc_dig,
    @ev.Failed,
    run_open_env=ro_env,
    read_store=Some(rs),
  )
  let subs_fail = subs_ok.copy()
  subs_fail[idx_q14_12] = {
    expected_req_id: "Q14-12",
    receipt_bytes: r3_fail,
    expected_envelope_sha256: e3_fail,
    path_id: "active-lane",
    disabled: false,
    stubbed: false,
    omitted_from_active: false,
  }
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
    read_store=Some(rs),
  )
  assert_false(fail_fg.ok)
  assert_true(fail_fg.missing_or_failed_ids.contains("Q14-12"))
  assert_true(
    fail_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[missing-passed-receipt]") }),
  )

  // Q14-04 negative control: duplicate receipt submission for Q01-01 -> REJECTED fail-closed!
  let subs_dup = subs_ok.copy()
  subs_dup.push(subs_ok[0])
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
    read_store=Some(rs),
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
    read_store=Some(rs),
  )
  assert_false(dirty_fg.ok)
  assert_true(
    dirty_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[missing-passed-receipt]") }),
  )

  // Q14-05 negative control: disabled path awards ZERO credit and blocks freeze!
  let subs_disabled = subs_ok.copy()
  subs_disabled[idx_q14_12] = {
    ..subs_ok[idx_q14_12],
    path_id: "native-disabled",
    disabled: true,
  }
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
    read_store=Some(rs),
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
    read_store=Some(rs),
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
    {
      rel_dir: "libs/identity",
      module_name: "hoskinson/agentic_identity",
      moon_mod_content: "name = \"hoskinson/agentic_identity\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/toolchain",
      module_name: "hoskinson/agentic_toolchain",
      moon_mod_content: "name = \"hoskinson/agentic_toolchain\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/formal_bridge",
      module_name: "hoskinson/formal_bridge",
      moon_mod_content: "name = \"hoskinson/formal_bridge\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/coordinator",
      module_name: "hoskinson/selune_coordinator",
      moon_mod_content: "name = \"hoskinson/selune_coordinator\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/cells",
      module_name: "hoskinson/agentic_cells",
      moon_mod_content: "name = \"hoskinson/agentic_cells\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_mt",
      module_name: "hoskinson/silverfire_mt",
      moon_mod_content: "name = \"hoskinson/silverfire_mt\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_ct",
      module_name: "hoskinson/silverfire_ct",
      moon_mod_content: "name = \"hoskinson/silverfire_ct\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_cat",
      module_name: "hoskinson/silverfire_cat",
      moon_mod_content: "name = \"hoskinson/silverfire_cat\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "vendor/moonbitlang_x",
      module_name: "moonbitlang/x",
      moon_mod_content: "name = \"moonbitlang/x\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
  ]
  let clean_res = check_v1_core_zero_crypto_closure(
    default_v1_shipped_core_dirs(),
    clean_nodes,
  )
  assert_true(clean_res.ok)
  assert_eq(clean_res.verdict, Passed)
  assert_eq(clean_res.checked_core_modules.length(), 10)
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
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    q14_wb_sha64("min-set"),
  )

  let ec_sha = @ev.sha256_utf8_hex(q14_wb_nontrivial_stage5_ec)
  let pack_prefix =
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
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "proofs/jasmin/proofs/Secp256k1_fp_proof.ec", "contract_sha256": "
  let pack_suffix =
    #|", "expected_goal": "sfj_k1_fp_mul_spec" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix + ec_sha + pack_suffix

  let rs = @ev.ReadStore::new()
  let pack_rd = rs.store_utf8(path="crypto-domain-pack.json", pack_json)
  let ec_rd = rs.store_utf8(
    path="proofs/jasmin/proofs/Secp256k1_fp_proof.ec",
    q14_wb_nontrivial_stage5_ec,
  )
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)
  let subs : Array[V1StageReceiptSubmission] = []
  let mut parent = ro_dig
  let mut parent_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let ev_reads = if st == "stage-5" { [pack_rd, ec_rd] } else { [pack_rd] }
    let ev_cmd = if st == "stage-5" {
      ["easycrypt", "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"]
    } else {
      []
    }
    let stage_ev = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      ev_reads,
      lvl,
      res_st,
      command=ev_cmd,
      equiv_goal=if st == "stage-5" { Some("sfj_k1_fp_mul_spec") } else { None },
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      parent,
      stage_ev,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env~,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs.push({
      stage_id: st,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
    })
    parent = dig
    parent_env = env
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
    read_store=Some(rs),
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
    read_store=Some(rs),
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
    read_store=Some(rs),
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

  let rs = @ev.ReadStore::new()
  let subj_bytes = compute_v1_noncrypto_subject_manifest_bytes(clean_ex)
  let subj_rd = rs.store_bytes(path="subject-manifest", subj_bytes)
  let subj_sha = compute_v1_noncrypto_subject_digest(clean_ex)
  let subs : Array[V1StageReceiptSubmission] = []
  let mut parent = ro_dig
  let mut parent_env = ro_env
  for st in v1_noncrypto_stage1to4_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_noncrypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_noncrypto(st)
    let stage_ev = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune/silverfire_noncrypto",
      subj_sha,
      ro_env,
      bk,
      tl,
      [subj_rd],
      lvl,
      res_st,
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      parent,
      stage_ev,
      tree,
      tc_dig,
      att,
      subject_id="selune/silverfire_noncrypto",
      subject_sha256=subj_sha,
      run_open_env=ro_env,
      parent_env~,
      backend=bk,
      tool=tl,
      reads=[subj_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs.push({
      stage_id: st,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
    })
    parent = dig
    parent_env = env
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
    read_store=Some(rs),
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
    read_store=Some(rs),
  )
  assert_false(bad_nc.ok)
  assert_true(
    bad_nc.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-08[noncrypto-imports-crypto]") }),
  )

  // Q14-10 acceptance: structured uncommented EasyCrypt functional spec bound to adler16_step
  let ec_src = "require import AllCore IntDiv.\nop adler16_step (s1 s2 b : int) : int * int = ((s1 + b) %% 251, (s2 + ((s1 + b) %% 251)) %% 251).\nmodule BoundedChecksumRef = {\n  proc adler16_step (s1 : int, s2 : int, b : int) : int * int = {\n    return adler16_step s1 s2 b;\n  }\n}.\nlemma adler16_step_bounds (s1 s2 b : int) : adler16_step s1 s2 b = adler16_step s1 s2 b.\nproof. trivial. qed.\n"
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

///|
test "W4-01: reject joint 1-line substitution of minimum requirement set even when all supplied digests agree" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("d")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let one_line_raw = @utf8.encode("Q01-01\n")
  let one_line_sha = @ev.sha256_bytes_hex(one_line_raw)
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(
    issuers, tree, tc_dig, one_line_sha,
  )
  let (r1, e1, _) = q14_wb_make_evidence_receipt(
    "Q01-01", tree, 0, tc_dig, @ev.Passed,
  )
  let subs : Array[V1RequirementReceiptSubmission] = [
    {
      expected_req_id: "Q01-01",
      receipt_bytes: r1,
      expected_envelope_sha256: e1,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    },
  ]

  let min_res = verify_v1_min_requirement_set(
    Some(one_line_raw),
    Some(ro_raw),
    ro_env,
    one_line_sha,
    gv,
    att,
  )
  assert_false(min_res.ok)
  assert_true(
    min_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-02[unapproved-min-req-set-anchor]") }),
  )
  assert_true(
    min_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-01[min-req-set-count-mismatch]") }),
  )

  let fg = evaluate_v1_freeze_gate(
    Some(one_line_raw),
    Some(ro_raw),
    ro_env,
    one_line_sha,
    ["Q01-01"],
    subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(fg.ok)
  assert_true(
    fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-02[unapproved-min-req-set-anchor]") }),
  )
  assert_true(
    fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-01[min-req-set-count-mismatch]") }),
  )
}

///|
test "W4-02: reject failed run-open, empty-read generic smoke receipts, unbound Q14-14/15 frozen builds, and x-v1.path-state disabled" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("e")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()

  // 1. Failed run-open (result == Failed, matching envelope and min_requirements_sha256) -> REJECTED!
  let failed_ro = @ev.ReceiptV2::create(
    kind=@ev.RunOpen,
    result=@ev.Failed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="RUN-OPEN-V1",
    method_name="run-open",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    provenance={ ..q14_wb_prov("mars1"), exit_code: 1 },
    run_open_binding=Some({
      target: "silverfire-v1.0.0",
      claim: "v1-scope-freeze",
      budget: "fixed-v1-budget",
      min_requirements_sha256: set_sha,
    }),
  ).unwrap()
  let failed_ro_raw = failed_ro.to_canonical_bytes()
  let failed_ro_env = @ev.sha256_bytes_hex(failed_ro_raw)
  let failed_ro_res = verify_v1_min_requirement_set(
    Some(raw_set),
    Some(failed_ro_raw),
    failed_ro_env,
    set_sha,
    gv,
    att,
  )
  assert_false(failed_ro_res.ok)
  assert_true(
    failed_ro_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[failed-run-open]") }),
  )

  // 2. 121 generic backend="test" empty-read smoke receipts -> REJECTED!
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let smoke_subs : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let smoke_r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count=0,
      row=id,
      method_name="smoke",
      backend="test",
      checker_digest=q14_wb_sha64("test"),
      toolchain_digest=tc_dig,
      limits=q14_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=q14_wb_prov("test"),
    ).unwrap()
    let sb = smoke_r.to_canonical_bytes()
    smoke_subs.push({
      expected_req_id: id,
      receipt_bytes: sb,
      expected_envelope_sha256: @ev.sha256_bytes_hex(sb),
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }
  let smoke_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    smoke_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(smoke_fg.ok)
  assert_eq(smoke_fg.verified_passed_ids.length(), 0)
  assert_true(
    smoke_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[unbound-obligation-receipt]") }),
  )

  // 3. Bound non-empty-read receipts EXCEPT Q14-14 and Q14-15 lack frozen-build package binding -> REJECTED!
  let rs_w402 = @ev.ReadStore::new()
  let mars_rd = rs_w402.store_utf8(
    path="spec/SILVERFIRE.mars",
    "mars 1.0\nmodule Silverfire\n",
  )
  let missing_frozen_subs : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=id,
      method_name="mars-check-row",
      backend="mars1",
      checker_digest=q14_wb_sha64("mars1-checker"),
      toolchain_digest=tc_dig,
      limits=q14_wb_limits(),
      reads=[mars_rd],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=q14_wb_prov("mars1"),
      extensions=[
        { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
        {
          key: "x-v1.check-subject",
          value: @ev.ExtString("requirement:" + id),
        },
        { key: "x-v1.check-command", value: @ev.ExtString("mars1 check " + id) },
      ],
    ).unwrap()
    let rb = r.to_canonical_bytes()
    missing_frozen_subs.push({
      expected_req_id: id,
      receipt_bytes: rb,
      expected_envelope_sha256: @ev.sha256_bytes_hex(rb),
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }
  let no_frozen_fg = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    missing_frozen_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs_w402),
  )
  assert_false(no_frozen_fg.ok)
  assert_true(
    no_frozen_fg.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-14[missing-silverfire-mt-frozen-receipt]") }),
  )
  assert_true(
    no_frozen_fg.reasons
    .iter()
    .any(fn(r) {
      r.contains("Q14-15[missing-silverfire-mt-web-frozen-receipt]")
    }),
  )

  // 4. x-v1.path-state == "disabled" on receipt refuses credit -> Q14-05[disabled-path-credit-refused]
  let dis_ext_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="mars-check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance=q14_wb_prov("mars1"),
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 check Q01-01") },
      { key: "x-v1.path-state", value: @ev.ExtString("disabled") },
    ],
  ).unwrap()
  let dis_ext_raw = dis_ext_r.to_canonical_bytes()
  let dis_ext_env = @ev.sha256_bytes_hex(dis_ext_raw)
  let dis_ext_res = evaluate_v1_release_path_credits(
    [
      {
        path_id: "active-pretender",
        obligations: ["Q01-01"],
        disabled: false,
        stubbed: false,
        omitted_from_active: false,
        receipt_bytes: Some(dis_ext_raw),
        expected_envelope_sha256: dis_ext_env,
      },
    ],
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs_w402),
  )
  assert_false(dis_ext_res.ok)
  assert_eq(dis_ext_res.credited_obligations.length(), 0)
  assert_true(
    dis_ext_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-05[disabled-path-credit-refused]") }),
  )

  // 5. Path obligation row mismatch in evaluate_v1_release_path_credits -> REJECTED!
  let (ok_r1, ok_e1, _) = q14_wb_make_evidence_receipt(
    "Q01-01",
    tree,
    0,
    tc_dig,
    @ev.Passed,
    run_open_env=ro_env,
    read_store=Some(rs_w402),
  )
  let row_mismatch_res = evaluate_v1_release_path_credits(
    [
      {
        path_id: "cross-row-attempt",
        obligations: ["Q01-10"],
        disabled: false,
        stubbed: false,
        omitted_from_active: false,
        receipt_bytes: Some(ok_r1),
        expected_envelope_sha256: ok_e1,
      },
    ],
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs_w402),
  )
  assert_false(row_mismatch_res.ok)
  assert_eq(row_mismatch_res.credited_obligations.length(), 0)
  assert_true(
    row_mismatch_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-05[path-receipt-row-mismatch]") }),
  )
}

///|
test "W4-03: reject narrowed core root list, unresolved intermediary dependency, unreadable manifest, and ambiguous module" {
  // 1. Narrowed root list omitting 9 required core roots -> Q14-11[missing-required-core-root]
  let only_ev : Array[V1ModuleGraphNode] = [
    {
      rel_dir: "libs/evidence",
      module_name: "hoskinson/agentic_evidence",
      moon_mod_content: "name = \"hoskinson/agentic_evidence\"\nimport {\n  \"moonbitlang/x@0.5.9\",\n}\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
  ]
  let shrunk = check_v1_core_zero_crypto_closure(["libs/evidence"], only_ev)
  assert_false(shrunk.ok)
  assert_true(
    shrunk.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-11[missing-required-core-root]") }),
  )

  // 2. All 10 mandatory core roots present, but libs/mars imports a missing intermediary -> Q14-11[unresolved-core-dependency]
  let all_10_with_missing : Array[V1ModuleGraphNode] = [
    {
      rel_dir: "libs/mars",
      module_name: "hoskinson/agentic_mars",
      moon_mod_content: "name = \"hoskinson/agentic_mars\"\nimport {\n  \"hoskinson/missing_intermediary@0.1.0\",\n}\n",
      moon_work_content: "members = [\".\", \"../missing_intermediary\"]\n",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/evidence",
      module_name: "hoskinson/agentic_evidence",
      moon_mod_content: "name = \"hoskinson/agentic_evidence\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/identity",
      module_name: "hoskinson/agentic_identity",
      moon_mod_content: "name = \"hoskinson/agentic_identity\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/toolchain",
      module_name: "hoskinson/agentic_toolchain",
      moon_mod_content: "name = \"hoskinson/agentic_toolchain\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/formal_bridge",
      module_name: "hoskinson/formal_bridge",
      moon_mod_content: "name = \"hoskinson/formal_bridge\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/coordinator",
      module_name: "hoskinson/selune_coordinator",
      moon_mod_content: "name = \"hoskinson/selune_coordinator\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/cells",
      module_name: "hoskinson/agentic_cells",
      moon_mod_content: "name = \"hoskinson/agentic_cells\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_mt",
      module_name: "hoskinson/silverfire_mt",
      moon_mod_content: "name = \"hoskinson/silverfire_mt\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_ct",
      module_name: "hoskinson/silverfire_ct",
      moon_mod_content: "name = \"hoskinson/silverfire_ct\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
    {
      rel_dir: "libs/silverfire_cat",
      module_name: "hoskinson/silverfire_cat",
      moon_mod_content: "name = \"hoskinson/silverfire_cat\"\n",
      moon_work_content: "",
      moon_pkg_contents: [],
    },
  ]
  let missing_dep = check_v1_core_zero_crypto_closure(
    default_v1_shipped_core_dirs(),
    all_10_with_missing,
  )
  assert_false(missing_dep.ok)
  assert_true(
    missing_dep.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-11[unresolved-core-dependency]") }),
  )

  // 3. Unreadable/invalid manifest (empty moon.mod) -> Q14-11[unreadable-core-module]
  let bad_manifest_nodes = all_10_with_missing.copy()
  bad_manifest_nodes[0] = {
    rel_dir: "libs/mars",
    module_name: "",
    moon_mod_content: "",
    moon_work_content: "",
    moon_pkg_contents: [],
  }
  let unreadable_res = check_v1_core_zero_crypto_closure(
    default_v1_shipped_core_dirs(),
    bad_manifest_nodes,
  )
  assert_false(unreadable_res.ok)
  assert_true(
    unreadable_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-11[unreadable-core-module]") }),
  )

  // 4. Ambiguous module name (two directories claim hoskinson/agentic_evidence) -> Q14-11[unresolved-core-dependency]
  let ambig_nodes = all_10_with_missing.copy()
  ambig_nodes[0] = {
    rel_dir: "libs/mars",
    module_name: "hoskinson/agentic_mars",
    moon_mod_content: "name = \"hoskinson/agentic_mars\"\nimport {\n  \"hoskinson/agentic_evidence@0.1.0\",\n}\n",
    moon_work_content: "",
    moon_pkg_contents: [],
  }
  ambig_nodes.push({
    rel_dir: "libs/evidence_dup",
    module_name: "hoskinson/agentic_evidence",
    moon_mod_content: "name = \"hoskinson/agentic_evidence\"\n",
    moon_work_content: "",
    moon_pkg_contents: [],
  })
  let ambig_res = check_v1_core_zero_crypto_closure(
    default_v1_shipped_core_dirs(),
    ambig_nodes,
  )
  assert_false(ambig_res.ok)
  assert_true(
    ambig_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-11[unresolved-core-dependency]") }),
  )
}

///|
test "W4-04: reject cross-subject stage replay, reused stage evidence digest, and comment-only or admit Stage 5 EasyCrypt contracts" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("f")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-v1")
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
  )
  let reused_ev = q14_wb_sha64("single-reused-stage-evidence")
  let reused_subs : Array[V1StageReceiptSubmission] = []
  let mut parent = ro_dig
  for st in v1_noncrypto_stage1to4_ids() {
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st, parent, reused_ev, tree, tc_dig, att,
    )
    reused_subs.push({
      stage_id: st,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
    })
    parent = dig
  }
  let clean_ex : V1ModuleGraphNode = {
    rel_dir: "examples/silverfire-noncrypto",
    module_name: "selune/silverfire_noncrypto",
    moon_mod_content: "name = \"selune/silverfire_noncrypto\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\n",
    moon_work_content: "",
    moon_pkg_contents: ["proof_enabled = true\n"],
  }
  let replay_res = check_v1_noncrypto_stages_1_to_4(
    clean_ex,
    Some(ro_raw),
    ro_env,
    reused_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
  )
  assert_false(replay_res.ok)
  assert_true(
    replay_res.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-08[cross-subject-stage-replay]") }),
  )

  // Comment-only .ec contract with nested (* (* ... *) *) containing all old substring fragments -> REJECTED!
  let comment_only_ec = "(* (* require import AllCore.\nop adler16_step (x : int) : int = x.\nmodule M = { proc adler16_step(s1 s2 b : int) : int * int = { return (s1, s2); } }.\nlemma adler16_step_ok : true. *) *)\n"
  let bad_comment = check_v1_noncrypto_stage5_easycrypt_spec(
    "examples/silverfire-noncrypto",
    "adler16_step",
    true,
    "stage5/bounded_checksum_spec.ec",
    Some(comment_only_ec),
    clean_ex,
  )
  assert_false(bad_comment.ok)
  assert_false(bad_comment.stage5_gate_allowed)
  assert_true(
    bad_comment.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-10[comment-only-or-empty-ec-contract]") }),
  )

  // .ec contract with uncommented `admit.` -> REJECTED!
  let admit_ec = "require import AllCore IntDiv.\nmodule M = {\n  proc adler16_step (s1 s2 b : int) : int * int = {\n    return (s1, s2);\n  }\n}.\nlemma adler16_step_bounds : true.\nproof.\n  admit.\nqed.\n"
  let bad_admit = check_v1_noncrypto_stage5_easycrypt_spec(
    "examples/silverfire-noncrypto",
    "adler16_step",
    true,
    "stage5/bounded_checksum_spec.ec",
    Some(admit_ec),
    clean_ex,
  )
  assert_false(bad_admit.ok)
  assert_false(bad_admit.stage5_gate_allowed)
  assert_true(
    bad_admit.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-10[ec-contract-admit-or-sorry]") }),
  )
}

///|
test "W4-02 r3: reject Q14-14 ['moon','version'], Q14-15 ['moon','version'], Q01-01 mismatched check-subject, and version-only commands" {
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  let tree = q14_wb_tree40("c")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("tc-w402-r3")
  let (issuers, gv, att) = q14_wb_make_verifier()
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let rs = @ev.ReadStore::new()
  let base_subs : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let (rb, eb, _) = q14_wb_make_evidence_receipt(
      id,
      tree,
      0,
      tc_dig,
      @ev.Passed,
      run_open_env=ro_env,
      read_store=Some(rs),
    )
    base_subs.push({
      expected_req_id: id,
      receipt_bytes: rb,
      expected_envelope_sha256: eb,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }
  let mt_rd = rs.store_utf8(
    path="libs/silverfire_mt/moon.mod",
    "name = \"hoskinson/silverfire_mt\"\n",
  )
  let mt_web_rd = rs.store_utf8(
    path="libs/silverfire_mt_web/moon.mod",
    "name = \"hoskinson/silverfire_mt_web\"\n",
  )
  let mars_rd = rs.store_utf8(
    path="spec/SILVERFIRE.mars",
    "mars 1.0\nmodule Silverfire\n",
  )

  // Reproducer 1: Change ONLY Q14-14 provenance.command to ["moon", "version"]
  let bad_q14_14_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov("moon"), command: ["moon", "version"] },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-14") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("moon build --frozen libs/silverfire_mt"),
      },
      { key: "x-build.package", value: @ev.ExtString("libs/silverfire_mt") },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_q14_14_raw = bad_q14_14_r.to_canonical_bytes()
  let bad_q14_14_env = @ev.sha256_bytes_hex(bad_q14_14_raw)
  let subs_bad_14 : Array[V1RequirementReceiptSubmission] = base_subs.map(fn(s) {
    if s.expected_req_id == "Q14-14" {
      {
        ..s,
        receipt_bytes: bad_q14_14_raw,
        expected_envelope_sha256: bad_q14_14_env,
      }
    } else {
      s
    }
  })
  let fg_bad_14 = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_bad_14,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_bad_14.ok)
  assert_eq(fg_bad_14.verified_passed_ids.length(), 120)
  assert_true(
    fg_bad_14.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-14[missing-silverfire-mt-frozen-receipt]") }),
  )

  // Reproducer 1b: Change ONLY Q14-15 provenance.command to ["moon", "version"]
  let bad_q14_15_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-15",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_web_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov("moon"), command: ["moon", "version"] },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-15") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("moon build --frozen libs/silverfire_mt_web"),
      },
      {
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_q14_15_raw = bad_q14_15_r.to_canonical_bytes()
  let bad_q14_15_env = @ev.sha256_bytes_hex(bad_q14_15_raw)
  let subs_bad_15 : Array[V1RequirementReceiptSubmission] = base_subs.map(fn(s) {
    if s.expected_req_id == "Q14-15" {
      {
        ..s,
        receipt_bytes: bad_q14_15_raw,
        expected_envelope_sha256: bad_q14_15_env,
      }
    } else {
      s
    }
  })
  let fg_bad_15 = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_bad_15,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_bad_15.ok)
  assert_eq(fg_bad_15.verified_passed_ids.length(), 120)
  assert_true(
    fg_bad_15.reasons
    .iter()
    .any(fn(r) {
      r.contains("Q14-15[missing-silverfire-mt-web-frozen-receipt]")
    }),
  )

  // Reproducer 2: Change ONLY Q01-01 x-v1.check-subject to "requirement:Q01-02"
  let bad_subj_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov("mars1"), command: ["mars1", "check", "Q01-01"] },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-02") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 check Q01-01") },
    ],
  ).unwrap()
  let bad_subj_raw = bad_subj_r.to_canonical_bytes()
  let bad_subj_env = @ev.sha256_bytes_hex(bad_subj_raw)
  let subs_bad_subj : Array[V1RequirementReceiptSubmission] = base_subs.map(
    fn(s) {
      if s.expected_req_id == "Q01-01" {
        {
          ..s,
          receipt_bytes: bad_subj_raw,
          expected_envelope_sha256: bad_subj_env,
        }
      } else {
        s
      }
    },
  )
  let fg_bad_subj = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_bad_subj,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_bad_subj.ok)
  assert_eq(fg_bad_subj.verified_passed_ids.length(), 120)
  assert_true(
    fg_bad_subj.reasons
    .iter()
    .any(fn(r) {
      r.contains("Q14-04[unbound-obligation-receipt]") &&
      r.contains("Q01-01") &&
      r.contains("requirement:Q01-02")
    }),
  )

  // Reproducer 3: Change Q01-01 provenance.command to ["mars1", "--version"] even if check-command matches
  let bad_ver_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov("mars1"), command: ["mars1", "--version"] },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 --version") },
    ],
  ).unwrap()
  let bad_ver_raw = bad_ver_r.to_canonical_bytes()
  let bad_ver_env = @ev.sha256_bytes_hex(bad_ver_raw)
  let subs_bad_ver : Array[V1RequirementReceiptSubmission] = base_subs.map(
    fn(s) {
      if s.expected_req_id == "Q01-01" {
        {
          ..s,
          receipt_bytes: bad_ver_raw,
          expected_envelope_sha256: bad_ver_env,
        }
      } else {
        s
      }
    },
  )
  let fg_bad_ver = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_bad_ver,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_bad_ver.ok)
  assert_eq(fg_bad_ver.verified_passed_ids.length(), 120)
  assert_true(
    fg_bad_ver.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[unbound-obligation-receipt]") }),
  )
}

///|
fn q14_wb_stage_floor_crypto(stage_id : String) -> (@ev.EvidenceLevel, @ev.EvidenceStatus) {
  match stage_id {
    "stage-3" | "stage-4a" | "stage-5" => (@ev.L2, @ev.Proved)
    _ => (@ev.L1, @ev.Passed)
  }
}

///|
fn q14_wb_stage_floor_noncrypto(stage_id : String) -> (@ev.EvidenceLevel, @ev.EvidenceStatus) {
  match stage_id {
    "stage-3" | "stage-4a" => (@ev.L2, @ev.Proved)
    _ => (@ev.L1, @ev.Passed)
  }
}

///|
fn q14_wb_make_stage_evidence_receipt(
  stage_id : String,
  tree : String,
  tc_digest : String,
  att : @ev.AttachmentStore,
  subject_id : String,
  subject_sha256 : String,
  run_open_env : String,
  backend : String,
  tool : String,
  reads : Array[@ev.ReadEntry],
  evidence_level : @ev.EvidenceLevel,
  result : @ev.EvidenceStatus,
  command? : Array[String] = [],
  equiv_goal? : String? = None,
) -> String {
  let cmd = if command.is_empty() { [tool, "verify", stage_id] } else { command }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-pipeline.stage", value: @ev.ExtString(stage_id) },
    { key: "x-stage.subject-id", value: @ev.ExtString(subject_id) },
    { key: "x-stage.subject-sha256", value: @ev.ExtString(subject_sha256) },
    { key: "x-stage.run-open-envelope", value: @ev.ExtString(run_open_env) },
  ]
  match equiv_goal {
    Some(g) => exts.push({ key: "x-stage.equiv-goal", value: @ev.ExtString(g) })
    None => ()
  }
  let r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result~,
    evidence_level~,
    tree~,
    dirty_count=0,
    row="STAGE-EV-" + stage_id,
    method_name=q14_wb_stage_method(stage_id, backend),
    backend~,
    checker_digest=q14_wb_sha64("stage-checker-" + stage_id),
    toolchain_digest=tc_digest,
    limits=q14_wb_limits(),
    reads~,
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov(tool), command: cmd },
    extensions=exts,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let ev_sha = @ev.sha256_bytes_hex(raw)
  att.put_unverified_raw(ev_sha, raw)
  ev_sha
}

///|
test "W4-04 r3: reject L1 stage floor bypass, Stage 5 jasmin2ec extraction-only tool, missing stage Evidence bytes, and unverified/version-only stage Evidence" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("a")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-w404-r3")
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
  )
  let pack_json =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-parity", "backend": "differential-test", "level": "L0", "compatible_lanes": ["sim-parity"] },
    #|    { "name": "x-ecdsa.mt-cbmc", "backend": "cbmc", "level": "L1", "compatible_lanes": ["cbmc"] },
    #|    { "name": "x-ecdsa.mt-stage3-prove", "backend": "moon_prove", "level": "L2", "compatible_lanes": ["moon-prove"] },
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["easycrypt"] },
    #|    { "name": "x-ecdsa.mt-stage6-bench", "backend": "benchmark", "level": "L0", "compatible_lanes": ["benchmark"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-parity"] },
    #|    { "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "required_evidence_kinds": ["x-ecdsa.mt-cbmc"] },
    #|    { "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] },
    #|    { "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"] },
    #|    { "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] }
    #|  ],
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
  let rs = @ev.ReadStore::new()
  let pack_rd = rs.store_utf8(path="crypto-domain-pack.json", pack_json)
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)

  // Reproducer 1 (Astra): ALL stages at L1 (with real L1 Evidence receipts in AttachmentStore) -> MUST FAIL with Q14-07[stage-level-floor-not-met]
  let subs_all_l1 : Array[V1StageReceiptSubmission] = []
  let mut p1 = ro_dig
  let mut p1_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let ev_sha = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      [pack_rd],
      @ev.L1,
      @ev.Passed,
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p1,
      ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env=p1_env,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
    )
    subs_all_l1.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p1 = dig
    p1_env = env
  }
  let res_l1 = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs_all_l1,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_l1.ok)
  assert_true(
    res_l1.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-level-floor-not-met]") }),
  )

  // Reproducer 2 (Astra): Stage 5 tool == "jasmin2ec" (extraction alone) -> MUST FAIL with Q14-07[stage-tool-backend-mismatch]
  let subs_j2ec : Array[V1StageReceiptSubmission] = []
  let mut p2 = ro_dig
  let mut p2_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, base_tl) = q14_wb_stage_backend_tool_crypto(st)
    let tl = if st == "stage-5" { "jasmin2ec" } else { base_tl }
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let ev_sha = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      [pack_rd],
      lvl,
      res_st,
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p2,
      ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env=p2_env,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs_j2ec.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p2 = dig
    p2_env = env
  }
  let res_j2ec = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs_j2ec,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_j2ec.ok)
  assert_true(
    res_j2ec.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-tool-backend-mismatch]") }),
  )

  // Reproducer 3 (Astra): arbitrary label hash (missing stage Evidence bytes in AttachmentStore) -> MUST FAIL with Q14-07[missing-stage-evidence-bytes]
  let subs_no_ev : Array[V1StageReceiptSubmission] = []
  let mut p3 = ro_dig
  let mut p3_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let fake_ev_sha = q14_wb_sha64("arbitrary-unbacked-label:" + st)
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p3,
      fake_ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env=p3_env,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs_no_ev.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p3 = dig
    p3_env = env
  }
  let res_no_ev = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs_no_ev,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_no_ev.ok)
  assert_true(
    res_no_ev.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[missing-stage-evidence-bytes]") }),
  )

  // Reproducer 4: garbage non-receipt bytes stored under ev_sha -> MUST FAIL with Q14-07[unverified-stage-evidence]
  let garbage_raw = @utf8.encode("{\"not\":\"a-receipt\"}")
  let garbage_sha = @ev.sha256_bytes_hex(garbage_raw)
  att.put_unverified_raw(garbage_sha, garbage_raw)
  let subs_garbage : Array[V1StageReceiptSubmission] = []
  let mut p4 = ro_dig
  let mut p4_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let ev_sha = if st == "stage-5" {
      garbage_sha
    } else {
      q14_wb_make_stage_evidence_receipt(
        st,
        tree,
        tc_dig,
        att,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        bk,
        tl,
        [pack_rd],
        lvl,
        res_st,
      )
    }
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p4,
      ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env=p4_env,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs_garbage.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p4 = dig
    p4_env = env
  }
  let res_garbage = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs_garbage,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_garbage.ok)
  assert_true(
    res_garbage.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[unverified-stage-evidence]") }),
  )

  // Reproducer 5: non-crypto stage-3 at L1 (below L2+Proved floor) -> MUST FAIL with Q14-08[stage-level-floor-not-met]
  let nc_ex : V1ModuleGraphNode = {
    rel_dir: "examples/silverfire-noncrypto",
    module_name: "selune/silverfire_noncrypto",
    moon_mod_content: "name = \"selune/silverfire_noncrypto\"\nversion = \"1.0.0\"\n",
    moon_work_content: "",
    moon_pkg_contents: ["proof_enabled = true\n"],
  }
  let nc_subj_bytes = compute_v1_noncrypto_subject_manifest_bytes(nc_ex)
  let nc_subj_rd = rs.store_bytes(path="subject-manifest", nc_subj_bytes)
  let nc_subj_sha = compute_v1_noncrypto_subject_digest(nc_ex)
  let subs_nc_l1 : Array[V1StageReceiptSubmission] = []
  let mut p5 = ro_dig
  let mut p5_env = ro_env
  for st in v1_noncrypto_stage1to4_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_noncrypto(st)
    let (base_lvl, base_res) = q14_wb_stage_floor_noncrypto(st)
    let (lvl, res_st) = if st == "stage-3" {
      (@ev.L1, @ev.Passed)
    } else {
      (base_lvl, base_res)
    }
    let ev_sha = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune/silverfire_noncrypto",
      nc_subj_sha,
      ro_env,
      bk,
      tl,
      [nc_subj_rd],
      lvl,
      res_st,
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p5,
      ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune/silverfire_noncrypto",
      subject_sha256=nc_subj_sha,
      run_open_env=ro_env,
      parent_env=p5_env,
      backend=bk,
      tool=tl,
      reads=[nc_subj_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs_nc_l1.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p5 = dig
    p5_env = env
  }
  let res_nc_l1 = check_v1_noncrypto_stages_1_to_4(
    nc_ex,
    Some(ro_raw),
    ro_env,
    subs_nc_l1,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_nc_l1.ok)
  assert_true(
    res_nc_l1.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-08[stage-level-floor-not-met]") }),
  )

  // Reproducer 6: version-only command ["easycrypt", "--version"] on Stage 5 Evidence receipt -> MUST FAIL!
  let subs_ver_ev : Array[V1StageReceiptSubmission] = []
  let mut p6 = ro_dig
  let mut p6_env = ro_env
  for st in v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let ev_cmd = if st == "stage-5" { ["easycrypt", "--version"] } else { [] }
    let ev_sha = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      [pack_rd],
      lvl,
      res_st,
      command=ev_cmd,
    )
    let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
      st,
      p6,
      ev_sha,
      tree,
      tc_dig,
      att,
      subject_id="selune-crypto-mt",
      subject_sha256=pack_sha,
      run_open_env=ro_env,
      parent_env=p6_env,
      backend=bk,
      tool=tl,
      reads=[pack_rd],
      evidence_level=lvl,
      result=res_st,
    )
    subs_ver_ev.push({ stage_id: st, receipt_bytes: raw, expected_envelope_sha256: env })
    p6 = dig
    p6_env = env
  }
  let res_ver_ev = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    subs_ver_ev,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_ver_ev.ok)
  assert_true(
    res_ver_ev.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-tool-backend-mismatch]") }),
  )
}

///|
test "W4-02 fu: reject Q01-01 cross-row command Q01-02, untargeted command, and Q14-14/15 path traversal" {
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  let tree = q14_wb_tree40("d")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("tc-w402-fu")
  let (issuers, gv, att) = q14_wb_make_verifier()
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let rs = @ev.ReadStore::new()
  let base_subs : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let (rb, eb, _) = q14_wb_make_evidence_receipt(
      id,
      tree,
      0,
      tc_dig,
      @ev.Passed,
      run_open_env=ro_env,
      read_store=Some(rs),
    )
    base_subs.push({
      expected_req_id: id,
      receipt_bytes: rb,
      expected_envelope_sha256: eb,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }
  let mt_rd = rs.store_utf8(
    path="libs/silverfire_mt/moon.mod",
    "name = \"hoskinson/silverfire_mt\"\n",
  )
  let mt_web_rd = rs.store_utf8(
    path="libs/silverfire_mt_web/moon.mod",
    "name = \"hoskinson/silverfire_mt_web\"\n",
  )
  let mars_rd = rs.store_utf8(
    path="spec/SILVERFIRE.mars",
    "mars 1.0\nmodule Silverfire\n",
  )

  // Baseline passes all 121 rows
  let fg_base = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    base_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_true(fg_base.ok)
  assert_eq(fg_base.verified_passed_ids.length(), 121)

  // Astra probe 1: keep Q01-01 subject requirement:Q01-01, set BOTH commands to mars1 check Q01-02
  let bad_cross_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_wb_prov("mars1"), command: ["mars1", "check", "Q01-02"] },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 check Q01-02") },
    ],
  ).unwrap()
  let bad_cross_raw = bad_cross_r.to_canonical_bytes()
  let bad_cross_env = @ev.sha256_bytes_hex(bad_cross_raw)
  let subs_cross = base_subs.map(fn(s) {
    if s.expected_req_id == "Q01-01" {
      {
        ..s,
        receipt_bytes: bad_cross_raw,
        expected_envelope_sha256: bad_cross_env,
      }
    } else {
      s
    }
  })
  let fg_cross = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_cross,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_cross.ok)
  assert_eq(fg_cross.verified_passed_ids.length(), 120)
  assert_true(
    fg_cross.reasons
    .iter()
    .any(fn(r) {
      r.contains("Q14-04[unbound-obligation-receipt]") &&
      r.contains("Q01-01") &&
      r.contains("Q01-02")
    }),
  )

  // Probe 1b: flag-embedded foreign req ID --row=Q01-02
  let bad_flag_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("mars1"),
      command: ["mars1", "check", "--row=Q01-02"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("mars1 check --row=Q01-02"),
      },
    ],
  ).unwrap()
  let bad_flag_raw = bad_flag_r.to_canonical_bytes()
  let bad_flag_env = @ev.sha256_bytes_hex(bad_flag_raw)
  let subs_flag = base_subs.map(fn(s) {
    if s.expected_req_id == "Q01-01" {
      {
        ..s,
        receipt_bytes: bad_flag_raw,
        expected_envelope_sha256: bad_flag_env,
      }
    } else {
      s
    }
  })
  let fg_flag = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_flag,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_flag.ok)
  assert_eq(fg_flag.verified_passed_ids.length(), 120)
  assert_true(
    fg_flag.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[unbound-obligation-receipt]") }),
  )

  // Probe 1c: untargeted command naming neither Q01-01 nor another requirement ID
  let bad_untargeted_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-row",
    backend="mars1",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mars_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("mars1"),
      command: ["mars1", "check", "spec/SILVERFIRE.mars"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("mars1 check spec/SILVERFIRE.mars"),
      },
    ],
  ).unwrap()
  let bad_untargeted_raw = bad_untargeted_r.to_canonical_bytes()
  let bad_untargeted_env = @ev.sha256_bytes_hex(bad_untargeted_raw)
  let subs_untargeted = base_subs.map(fn(s) {
    if s.expected_req_id == "Q01-01" {
      {
        ..s,
        receipt_bytes: bad_untargeted_raw,
        expected_envelope_sha256: bad_untargeted_env,
      }
    } else {
      s
    }
  })
  let fg_untargeted = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_untargeted,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_untargeted.ok)
  assert_eq(fg_untargeted.verified_passed_ids.length(), 120)
  assert_true(
    fg_untargeted.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-04[unbound-obligation-receipt]") }),
  )

  // Astra probe 2: Q14-14 with BOTH commands targeting libs/silverfire_mt/../silverfire_mt_web
  let bad_trav14_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("moon"),
      command: [
        "moon", "build", "--frozen", "libs/silverfire_mt/../silverfire_mt_web",
      ],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-14") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          "moon build --frozen libs/silverfire_mt/../silverfire_mt_web",
        ),
      },
      { key: "x-build.package", value: @ev.ExtString("libs/silverfire_mt") },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_trav14_raw = bad_trav14_r.to_canonical_bytes()
  let bad_trav14_env = @ev.sha256_bytes_hex(bad_trav14_raw)
  let subs_trav14 = base_subs.map(fn(s) {
    if s.expected_req_id == "Q14-14" {
      {
        ..s,
        receipt_bytes: bad_trav14_raw,
        expected_envelope_sha256: bad_trav14_env,
      }
    } else {
      s
    }
  })
  let fg_trav14 = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_trav14,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_trav14.ok)
  assert_eq(fg_trav14.verified_passed_ids.length(), 120)
  assert_true(
    fg_trav14.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-14[missing-silverfire-mt-frozen-receipt]") }),
  )

  // Symmetric probe 2b: Q14-15 targeting libs/silverfire_mt_web/../silverfire_mt
  let bad_trav15_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-15",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_web_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("moon"),
      command: [
        "moon", "build", "--frozen", "libs/silverfire_mt_web/../silverfire_mt",
      ],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-15") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          "moon build --frozen libs/silverfire_mt_web/../silverfire_mt",
        ),
      },
      {
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_trav15_raw = bad_trav15_r.to_canonical_bytes()
  let bad_trav15_env = @ev.sha256_bytes_hex(bad_trav15_raw)
  let subs_trav15 = base_subs.map(fn(s) {
    if s.expected_req_id == "Q14-15" {
      {
        ..s,
        receipt_bytes: bad_trav15_raw,
        expected_envelope_sha256: bad_trav15_env,
      }
    } else {
      s
    }
  })
  let fg_trav15 = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_trav15,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_trav15.ok)
  assert_eq(fg_trav15.verified_passed_ids.length(), 120)
  assert_true(
    fg_trav15.reasons
    .iter()
    .any(fn(r) {
      r.contains("Q14-15[missing-silverfire-mt-web-frozen-receipt]")
    }),
  )

  // Probe 2c: raw .. traversal resolving back to libs/silverfire_mt still rejected
  let bad_self_trav_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_rd],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("moon"),
      command: [
        "moon", "build", "--frozen", "libs/silverfire_mt/../silverfire_mt",
      ],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-14") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          "moon build --frozen libs/silverfire_mt/../silverfire_mt",
        ),
      },
      { key: "x-build.package", value: @ev.ExtString("libs/silverfire_mt") },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_self_trav_raw = bad_self_trav_r.to_canonical_bytes()
  let bad_self_trav_env = @ev.sha256_bytes_hex(bad_self_trav_raw)
  let subs_self_trav = base_subs.map(fn(s) {
    if s.expected_req_id == "Q14-14" {
      {
        ..s,
        receipt_bytes: bad_self_trav_raw,
        expected_envelope_sha256: bad_self_trav_env,
      }
    } else {
      s
    }
  })
  let fg_self_trav = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_self_trav,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=q14_wb_default_moon_pin(),
    frozen_build_receipts=q14_wb_make_t08_prereqs(
      tree,
      tc_dig,
      q14_wb_default_moon_pin(),
    ),
  )
  assert_false(fg_self_trav.ok)
  assert_eq(fg_self_trav.verified_passed_ids.length(), 120)
  assert_true(
    fg_self_trav.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-14[missing-silverfire-mt-frozen-receipt]") }),
  )
}

///|
fn q14_wb_stage_method(stage_id : String, backend : String) -> String {
  match backend {
    "differential-test" => "differential-test"
    "cbmc" => "cbmc-verify"
    "moon-test" => "moon-test"
    "mars1" => "mars-check"
    "moon_prove" | "moon-prove" => "moon-prove"
    "easycrypt" => "easycrypt-equiv"
    "benchmark" => "abba-benchmark"
    _ => stage_id + "-" + backend
  }
}

///|
let q14_wb_valid_stage5_ec : String =
  #|require import AllCore IntDiv.
  #|module M = {
  #|  proc verify_step(x : int) : int = {
  #|    return x;
  #|  }
  #|}.
  #|lemma verify_step_equiv (x0 : int) :
  #|  phoare [ M.verify_step : x = x0 ==> res = x0 ] = 1%r.
  #|proof.
  #|  proc; skip => />; done.
  #|qed.
  #|

///|
test "W4-04 fu: reject Stage 5 row STAGE-EV-stage-2, unrelated.ec command, foreign/generic method, and admit/comment-only .ec read" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("f")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-w404-fu")
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
  )
  let valid_ec_sha = @ev.sha256_utf8_hex(q14_wb_valid_stage5_ec)
  let pack_prefix =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-parity", "backend": "differential-test", "level": "L0", "compatible_lanes": ["sim-parity"] },
    #|    { "name": "x-ecdsa.mt-cbmc", "backend": "cbmc", "level": "L1", "compatible_lanes": ["cbmc"] },
    #|    { "name": "x-ecdsa.mt-stage3-prove", "backend": "moon_prove", "level": "L2", "compatible_lanes": ["moon-prove"] },
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["easycrypt"] },
    #|    { "name": "x-ecdsa.mt-stage6-bench", "backend": "benchmark", "level": "L0", "compatible_lanes": ["benchmark"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-parity"] },
    #|    { "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "required_evidence_kinds": ["x-ecdsa.mt-cbmc"] },
    #|    { "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] },
    #|    { "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"] },
    #|    { "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] }
    #|  ],
    #|  "pipeline_stages": [
    #|    { "stage_id": "stage-1", "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "parent_stage": "run-open", "required": true },
    #|    { "stage_id": "stage-2", "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "parent_stage": "stage-1", "required": true },
    #|    { "stage_id": "stage-3", "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-2", "required": true },
    #|    { "stage_id": "stage-4a", "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-3", "required": true },
    #|    { "stage_id": "stage-4b", "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-4a", "required": true },
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "stage5/crypto_equiv.ec", "contract_sha256": "
  let pack_suffix =
    #|", "expected_goal": "verify_step_equiv" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix + valid_ec_sha + pack_suffix
  let rs = @ev.ReadStore::new()
  let pack_rd = rs.store_utf8(path="crypto-domain-pack.json", pack_json)
  let ec_rd = rs.store_utf8(
    path="stage5/crypto_equiv.ec",
    q14_wb_valid_stage5_ec,
  )
  let admit_ec_rd = rs.store_utf8(
    path="stage5/admit_equiv.ec",
    "require import AllCore.\nlemma bad : true.\nproof.\n  admit.\nqed.\n",
  )
  let comment_ec_rd = rs.store_utf8(
    path="stage5/comment_equiv.ec",
    "(* lemma only_comment : true. *)\n",
  )
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)

  let build_chain = fn(
    s5_row : String,
    s5_method : String,
    s5_cmd : Array[String],
    s5_reads : Array[@ev.ReadEntry],
  ) -> Array[V1StageReceiptSubmission] {
    let subs : Array[V1StageReceiptSubmission] = []
    let mut parent = ro_dig
    let mut parent_env = ro_env
    for st in v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
      let ev_row = if st == "stage-5" { s5_row } else { "STAGE-EV-" + st }
      let ev_method = if st == "stage-5" {
        s5_method
      } else {
        q14_wb_stage_method(st, bk)
      }
      let ev_cmd = if st == "stage-5" { s5_cmd } else { [tl, "verify", st] }
      let ev_reads = if st == "stage-5" { s5_reads } else { [pack_rd] }
      let ev_r = @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=res_st,
        evidence_level=lvl,
        tree~,
        dirty_count=0,
        row=ev_row,
        method_name=ev_method,
        backend=bk,
        checker_digest=q14_wb_sha64("stage-checker-fu-" + st),
        toolchain_digest=tc_dig,
        limits=q14_wb_limits(),
        reads=ev_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer={ id: "lane-v1", role: @ev.BackendLane },
        provenance={ ..q14_wb_prov(tl), command: ev_cmd },
        extensions=if st == "stage-5" {
          [
            { key: "x-pipeline.stage", value: @ev.ExtString(st) },
            {
              key: "x-stage.subject-id",
              value: @ev.ExtString("selune-crypto-mt"),
            },
            { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
            { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
            {
              key: "x-stage.equiv-goal",
              value: @ev.ExtString("verify_step_equiv"),
            },
          ]
        } else {
          [
            { key: "x-pipeline.stage", value: @ev.ExtString(st) },
            {
              key: "x-stage.subject-id",
              value: @ev.ExtString("selune-crypto-mt"),
            },
            { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
            { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
          ]
        },
      ).unwrap()
      let ev_raw = ev_r.to_canonical_bytes()
      let ev_sha = @ev.sha256_bytes_hex(ev_raw)
      att.put_unverified_raw(ev_sha, ev_raw)
      let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
        st,
        parent,
        ev_sha,
        tree,
        tc_dig,
        att,
        subject_id="selune-crypto-mt",
        subject_sha256=pack_sha,
        run_open_env=ro_env,
        parent_env~,
        backend=bk,
        tool=tl,
        reads=[pack_rd],
        evidence_level=lvl,
        result=res_st,
      )
      subs.push({
        stage_id: st,
        receipt_bytes: raw,
        expected_envelope_sha256: env,
      })
      parent = dig
      parent_env = env
    }
    subs
  }

  // Positive baseline with real ReadStore-verified .ec contract
  let base_subs = build_chain(
    "STAGE-EV-stage-5",
    "easycrypt-equiv",
    ["easycrypt", "stage5/crypto_equiv.ec"],
    [pack_rd, ec_rd],
  )
  let res_base = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    base_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_true(res_base.ok)
  assert_eq(res_base.verified_stages.length(), 7)

  // Astra probe 1: change ONLY Stage 5 Evidence row to STAGE-EV-stage-2
  let bad_row_subs = build_chain(
    "STAGE-EV-stage-2",
    "easycrypt-equiv",
    ["easycrypt", "stage5/crypto_equiv.ec"],
    [pack_rd, ec_rd],
  )
  let res_bad_row = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_row_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_row.ok)
  assert_true(
    res_bad_row.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-row-mismatch]") }),
  )

  // Astra probe 2: Stage 5 Evidence command ["easycrypt", "unrelated.ec"] with sole read crypto-domain-pack.json
  let bad_input_subs = build_chain(
    "STAGE-EV-stage-5",
    "easycrypt-equiv",
    ["easycrypt", "unrelated.ec"],
    [pack_rd],
  )
  let res_bad_input = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_input_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_input.ok)
  assert_true(
    res_bad_input.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // Probe 3: Stage 5 carrying Stage 2's method ("cbmc-verify") or generic "stage-evidence"
  let bad_method_subs = build_chain(
    "STAGE-EV-stage-5",
    "cbmc-verify",
    ["easycrypt", "stage5/crypto_equiv.ec"],
    [pack_rd, ec_rd],
  )
  let res_bad_method = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_method_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_method.ok)
  assert_true(
    res_bad_method.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-tool-backend-mismatch]") }),
  )

  // Probe 4: Stage 5 ReadStore-verified .ec containing uncommented admit
  let bad_admit_subs = build_chain(
    "STAGE-EV-stage-5",
    "easycrypt-equiv",
    ["easycrypt", "stage5/admit_equiv.ec"],
    [pack_rd, admit_ec_rd],
  )
  let res_bad_admit = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_admit_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_admit.ok)
  assert_true(
    res_bad_admit.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // Probe 5: Stage 5 ReadStore-verified comment-only .ec
  let bad_comment_subs = build_chain(
    "STAGE-EV-stage-5",
    "easycrypt-equiv",
    ["easycrypt", "stage5/comment_equiv.ec"],
    [pack_rd, comment_ec_rd],
  )
  let res_bad_comment = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_comment_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_comment.ok)
  assert_true(
    res_bad_comment.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // Probe 6: Stage 5 referencing foreign stage token stage-2 in command
  let bad_foreign_st_subs = build_chain(
    "STAGE-EV-stage-5",
    "easycrypt-equiv",
    ["easycrypt", "--tag=stage-2", "stage5/crypto_equiv.ec"],
    [pack_rd, ec_rd],
  )
  let res_bad_foreign_st = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_raw),
    ro_env,
    bad_foreign_st_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_bad_foreign_st.ok)
  assert_true(
    res_bad_foreign_st.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )
}

///|
test "W4-02 fu2: strict allow-list moon build parser rejects output-dir spoof, non-libs positional, unknown flags, and requires approved build input" {
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("a")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-w402-fu2")
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let rs = @ev.ReadStore::new()
  let mt_rd = rs.store_utf8(
    path="libs/silverfire_mt/moon.mod",
    "name = \"hoskinson/silverfire_mt\"\n",
  )
  let mt_web_rd = rs.store_utf8(
    path="libs/silverfire_mt_web/moon.mod",
    "name = \"hoskinson/silverfire_mt_web\"\n",
  )
  let base_subs : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let (raw, env, _) = q14_wb_make_evidence_receipt(
      id,
      tree,
      0,
      tc_dig,
      @ev.Passed,
      run_open_env=ro_env,
      read_store=Some(rs),
    )
    base_subs.push({
      expected_req_id: id,
      receipt_bytes: raw,
      expected_envelope_sha256: env,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }

  let run_with_build_cmd = fn(
    target_row : String,
    pkg_dir : String,
    pkg_rd : @ev.ReadEntry,
    cmd_argv : Array[String],
    check_cmd : String,
  ) -> V1FreezeGateResult {
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=target_row,
      method_name="frozen-build",
      backend="moon-build",
      checker_digest=q14_wb_sha64("mars1-checker"),
      toolchain_digest=tc_dig,
      limits=q14_wb_limits(),
      reads=[pkg_rd],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance={ ..q14_wb_prov("moon"), command: cmd_argv },
      extensions=[
        { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
        {
          key: "x-v1.check-subject",
          value: @ev.ExtString("requirement:" + target_row),
        },
        { key: "x-v1.check-command", value: @ev.ExtString(check_cmd) },
        { key: "x-build.package", value: @ev.ExtString(pkg_dir) },
        { key: "x-build.frozen", value: @ev.ExtBool(true) },
        {
          key: "x-build.moon-binary-sha256",
          value: @ev.ExtString(q14_wb_default_moon_pin()),
        },
      ],
    ).unwrap()
    let raw = r.to_canonical_bytes()
    let env = @ev.sha256_bytes_hex(raw)
    let subs = base_subs.map(fn(s) {
      if s.expected_req_id == target_row {
        { ..s, receipt_bytes: raw, expected_envelope_sha256: env }
      } else {
        s
      }
    })
    evaluate_v1_freeze_gate(
      Some(raw_set),
      Some(ro_raw),
      ro_env,
      set_sha,
      min_ids,
      subs,
      tree,
      0,
      tc_dig,
      gv,
      att,
      read_store=Some(rs),
      expected_moon_binary_sha256=q14_wb_default_moon_pin(),
      frozen_build_receipts=q14_wb_make_t08_prereqs(
        tree,
        tc_dig,
        q14_wb_default_moon_pin(),
      ),
    )
  }

  // Negative probes on Q14-14 (starting with Astra's exact output-directory probe)
  let bad_mt_cmds : Array[(Array[String], String)] = [
    (
      [
        "moon", "build", "--frozen", "--target-dir", "libs/silverfire_mt",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen --target-dir libs/silverfire_mt examples/silverfire-noncrypto",
    ),
    (
      [
        "moon", "build", "--frozen", "--target-dir=libs/silverfire_mt",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen --target-dir=libs/silverfire_mt examples/silverfire-noncrypto",
    ),
    (
      ["moon", "build", "--frozen", "--target-dir", "libs/silverfire_mt"],
      "moon build --frozen --target-dir libs/silverfire_mt",
    ),
    (
      [
        "moon", "build", "--frozen", "libs/silverfire_mt",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen libs/silverfire_mt examples/silverfire-noncrypto",
    ),
    (
      ["moon", "build", "--frozen", "--target-dir", "_build/out"],
      "moon build --frozen --target-dir _build/out",
    ),
    (
      ["moon", "build", "--frozen", "--dry-run", "libs/silverfire_mt"],
      "moon build --frozen --dry-run libs/silverfire_mt",
    ),
    (
      ["moon", "build", "--frozen", "libs/silverfire_mt", "--target-dir"],
      "moon build --frozen libs/silverfire_mt --target-dir",
    ),
    (
      [
        "moon", "build", "--frozen", "-p", "hoskinson/silverfire_mt_web",
        "libs/silverfire_mt",
      ],
      "moon build --frozen -p hoskinson/silverfire_mt_web libs/silverfire_mt",
    ),
    (
      ["moon", "build", "--frozen", "-C", "libs/silverfire_mt_web"],
      "moon build --frozen -C libs/silverfire_mt_web",
    ),
    (
      [
        "moon", "build", "--frozen", "--manifest-path",
        "libs/silverfire_mt_web/moon.mod",
      ],
      "moon build --frozen --manifest-path libs/silverfire_mt_web/moon.mod",
    ),
    (
      ["moon", "build", "--frozen", "-p", "hoskinson/silverfire_mt"],
      "moon build --frozen -p hoskinson/silverfire_mt",
    ),
  ]
  for pair in bad_mt_cmds {
    let (argv, chk) = pair
    let res = run_with_build_cmd(
      "Q14-14", "libs/silverfire_mt", mt_rd, argv, chk,
    )
    assert_false(res.ok)
    assert_eq(res.verified_passed_ids.length(), 120)
    assert_true(
      res.reasons
      .iter()
      .any(fn(r) { r.contains("Q14-14[missing-silverfire-mt-frozen-receipt]") }),
    )
  }

  // Symmetric negative probes on Q14-15 (libs/silverfire_mt_web)
  let bad_web_cmds : Array[(Array[String], String)] = [
    (
      [
        "moon", "build", "--frozen", "--target-dir", "libs/silverfire_mt_web",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen --target-dir libs/silverfire_mt_web examples/silverfire-noncrypto",
    ),
    (
      [
        "moon", "build", "--frozen", "--target-dir=libs/silverfire_mt_web",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen --target-dir=libs/silverfire_mt_web examples/silverfire-noncrypto",
    ),
    (
      ["moon", "build", "--frozen", "--target-dir", "libs/silverfire_mt_web"],
      "moon build --frozen --target-dir libs/silverfire_mt_web",
    ),
    (
      [
        "moon", "build", "--frozen", "libs/silverfire_mt_web",
        "examples/silverfire-noncrypto",
      ],
      "moon build --frozen libs/silverfire_mt_web examples/silverfire-noncrypto",
    ),
  ]
  for pair in bad_web_cmds {
    let (argv, chk) = pair
    let res = run_with_build_cmd(
      "Q14-15", "libs/silverfire_mt_web", mt_web_rd, argv, chk,
    )
    assert_false(res.ok)
    assert_eq(res.verified_passed_ids.length(), 120)
    assert_true(
      res.reasons
      .iter()
      .any(fn(r) {
        r.contains("Q14-15[missing-silverfire-mt-web-frozen-receipt]")
      }),
    )
  }

  // Positive approved build commands (positional, -C, --directory=, --manifest-path, -p + dir, --target-dir outside libs/)
  let good_mt_cmds : Array[(Array[String], String)] = [
    (
      [
        "moon", "build", "--frozen", "--deny-warn", "--target", "native",
        "--target-dir", "_build/mt", "libs/silverfire_mt",
      ],
      "moon build --frozen --deny-warn --target native --target-dir _build/mt libs/silverfire_mt",
    ),
    (
      ["moon", "build", "--frozen", "-C", "libs/silverfire_mt"],
      "moon build --frozen -C libs/silverfire_mt",
    ),
    (
      [
        "moon", "build", "--frozen", "--directory=libs/silverfire_mt", "-p",
        "hoskinson/silverfire_mt",
      ],
      "moon build --frozen --directory=libs/silverfire_mt -p hoskinson/silverfire_mt",
    ),
    (
      [
        "moon", "build", "--frozen", "--manifest-path",
        "libs/silverfire_mt/moon.mod", "--release", "-j", "4",
      ],
      "moon build --frozen --manifest-path libs/silverfire_mt/moon.mod --release -j 4",
    ),
  ]
  for pair in good_mt_cmds {
    let (argv, chk) = pair
    let res = run_with_build_cmd(
      "Q14-14", "libs/silverfire_mt", mt_rd, argv, chk,
    )
    assert_true(res.ok)
    assert_eq(res.verified_passed_ids.length(), 121)
  }
  let res_web_ok = run_with_build_cmd(
    "Q14-15",
    "libs/silverfire_mt_web",
    mt_web_rd,
    [
      "moon", "build", "--frozen", "--target=wasm-gc",
      "--directory=libs/silverfire_mt_web", "--package=hoskinson/silverfire_mt_web",
    ],
    "moon build --frozen --target=wasm-gc --directory=libs/silverfire_mt_web --package=hoskinson/silverfire_mt_web",
  )
  assert_true(res_web_ok.ok)
  assert_eq(res_web_ok.verified_passed_ids.length(), 121)
}

///|
let q14_wb_nontrivial_stage5_ec : String =
  #|require import AllCore IntDiv.
  #|module M = {
  #|  proc sfj_k1_fp_mul(x : int, y : int) : int = {
  #|    return x * y;
  #|  }
  #|}.
  #|lemma sfj_k1_fp_mul_spec (x0 y0 : int) :
  #|  phoare [ M.sfj_k1_fp_mul : x = x0 /\ y = y0 ==> res = x0 * y0 ] = 1%r.
  #|proof.
  #|  proc; skip => />; done.
  #|qed.
  #|

///|
test "W4-04 fu2: Stage 5 binds contract_path, contract_sha256, and expected_goal to committed pack and rejects Astra unrelated_subject.ec" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("b")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-w404-fu2")
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
  )
  let contract_path = "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"
  let contract_sha = @ev.sha256_utf8_hex(q14_wb_nontrivial_stage5_ec)
  let expected_goal = "sfj_k1_fp_mul_spec"

  let make_pack = fn(stage5_extra : String) -> String {
    "{\n" +
    "  \"schema\": \"silverfire-domain-pack/1\",\n" +
    "  \"pack_name\": \"selune-crypto-mt\",\n" +
    "  \"version\": \"1.0.0\",\n" +
    "  \"license\": \"Apache-2.0\",\n" +
    "  \"pipeline_stages\": [\n" +
    "    { \"stage_id\": \"stage-1\", \"gate_id\": \"CAG-MT-01\", \"backend\": \"differential-test\", \"lattice_floor\": \"L0\", \"parent_stage\": \"run-open\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-2\", \"gate_id\": \"CAG-MT-02\", \"backend\": \"cbmc\", \"lattice_floor\": \"L1\", \"parent_stage\": \"stage-1\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-3\", \"gate_id\": \"CAG-MT-03\", \"backend\": \"moon_prove\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-2\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-4a\", \"gate_id\": \"CAG-MT-04A\", \"backend\": \"moon_prove\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-3\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-4b\", \"gate_id\": \"CAG-MT-04B\", \"backend\": \"benchmark\", \"lattice_floor\": \"L0\", \"parent_stage\": \"stage-4a\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-5\", \"gate_id\": \"CAG-MT-05\", \"backend\": \"easycrypt\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-4b\", \"required\": true" +
    stage5_extra +
    " },\n" +
    "    { \"stage_id\": \"stage-6\", \"gate_id\": \"CAG-MT-06\", \"backend\": \"benchmark\", \"lattice_floor\": \"L0\", \"parent_stage\": \"stage-5\", \"required\": true }\n" +
    "  ]\n" +
    "}\n"
  }

  let bound_pack = make_pack(
    ", \"contract_path\": \"" +
    contract_path +
    "\", \"contract_sha256\": \"" +
    contract_sha +
    "\", \"expected_goal\": \"" +
    expected_goal +
    "\"",
  )
  let unbound_pack = make_pack("")

  let rs = @ev.ReadStore::new()
  let pack_rd = rs.store_utf8(path="crypto-domain-pack.json", bound_pack)
  let unbound_pack_rd = rs.store_utf8(
    path="unbound-crypto-domain-pack.json",
    unbound_pack,
  )
  let real_ec_rd = rs.store_utf8(path=contract_path, q14_wb_nontrivial_stage5_ec)
  // Astra's EXACT W4-04 probe file:
  let unrelated_ec_src = "lemma unrelated_subject : true. proof. trivial. qed.\n"
  let unrelated_ec_rd = rs.store_utf8(
    path="stage5/unrelated_subject.ec",
    unrelated_ec_src,
  )
  let trivial_goal_ec_src = "require import AllCore.\nlemma sfj_k1_fp_mul_spec : true.\nproof. trivial. qed.\n"
  let trivial_ec_rd = rs.store_utf8(
    path="stage5/trivial_goal.ec",
    trivial_goal_ec_src,
  )
  let axiom_ec_src = "require import AllCore.\naxiom bad_ax : false.\nlemma sfj_k1_fp_mul_spec (x : int) : x = x + 0.\nproof. smt(). qed.\n"
  let axiom_ec_rd = rs.store_utf8(path="stage5/axiom_goal.ec", axiom_ec_src)
  let wrong_goal_ec_src = "require import AllCore.\nlemma other_lemma (x : int) : x + 0 = x.\nproof. smt(). qed.\n"
  let wrong_goal_ec_rd = rs.store_utf8(
    path="stage5/wrong_goal.ec",
    wrong_goal_ec_src,
  )

  let build_chain = fn(
    pack_str : String,
    p_rd : @ev.ReadEntry,
    s5_cmd : Array[String],
    s5_reads : Array[@ev.ReadEntry],
    s5_goal_ext : String?,
  ) -> Array[V1StageReceiptSubmission] {
    let pack_sha = compute_v1_crypto_pack_subject_digest(pack_str)
    let subs : Array[V1StageReceiptSubmission] = []
    let mut parent = ro_dig
    let mut parent_env = ro_env
    for st in v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
      let ev_cmd = if st == "stage-5" { s5_cmd } else { [tl, "verify", st] }
      let ev_reads = if st == "stage-5" { s5_reads } else { [p_rd] }
      let exts : Array[@ev.ExtensionSlot] = [
        { key: "x-pipeline.stage", value: @ev.ExtString(st) },
        {
          key: "x-stage.subject-id",
          value: @ev.ExtString("selune-crypto-mt"),
        },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
      ]
      if st == "stage-5" {
        match s5_goal_ext {
          Some(g) =>
            exts.push({ key: "x-stage.equiv-goal", value: @ev.ExtString(g) })
          None => ()
        }
      }
      let ev_r = @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=res_st,
        evidence_level=lvl,
        tree~,
        dirty_count=0,
        row="STAGE-EV-" + st,
        method_name=q14_wb_stage_method(st, bk),
        backend=bk,
        checker_digest=q14_wb_sha64("stage-checker-w404-fu2-" + st),
        toolchain_digest=tc_dig,
        limits=q14_wb_limits(),
        reads=ev_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer={ id: "lane-v1", role: @ev.BackendLane },
        provenance={ ..q14_wb_prov(tl), command: ev_cmd },
        extensions=exts,
      ).unwrap()
      let ev_raw = ev_r.to_canonical_bytes()
      let ev_sha = @ev.sha256_bytes_hex(ev_raw)
      att.put_unverified_raw(ev_sha, ev_raw)
      let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
        st,
        parent,
        ev_sha,
        tree,
        tc_dig,
        att,
        subject_id="selune-crypto-mt",
        subject_sha256=pack_sha,
        run_open_env=ro_env,
        parent_env~,
        backend=bk,
        tool=tl,
        reads=[p_rd],
        evidence_level=lvl,
        result=res_st,
      )
      subs.push({
        stage_id: st,
        receipt_bytes: raw,
        expected_envelope_sha256: env,
      })
      parent = dig
      parent_env = env
    }
    subs
  }

  // 1. Astra's EXACT W4-04 probe: stage5/unrelated_subject.ec with valid digest in reads
  let res_unrelated = check_v1_crypto_pack_six_stages(
    bound_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      bound_pack,
      pack_rd,
      ["easycrypt", "stage5/unrelated_subject.ec"],
      [pack_rd, unrelated_ec_rd],
      Some(expected_goal),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_unrelated.ok)
  assert_true(
    res_unrelated.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 2. Pack omitting contract_path/contract_sha256/expected_goal on stage-5 -> Q14-07[stage-contract-binding-missing]
  let res_unbound = check_v1_crypto_pack_six_stages(
    unbound_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      unbound_pack,
      unbound_pack_rd,
      ["easycrypt", contract_path],
      [unbound_pack_rd, real_ec_rd],
      Some(expected_goal),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_unbound.ok)
  assert_true(
    res_unbound.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-contract-binding-missing]") }),
  )

  // 3. Missing or wrong x-stage.equiv-goal extension -> Q14-07[stage-evidence-input-mismatch]
  let res_no_goal_ext = check_v1_crypto_pack_six_stages(
    bound_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      bound_pack,
      pack_rd,
      ["easycrypt", contract_path],
      [pack_rd, real_ec_rd],
      None,
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_no_goal_ext.ok)
  assert_true(
    res_no_goal_ext.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 4. Extra .ec file smuggled alongside pinned contract_path -> Q14-07[stage-evidence-input-mismatch]
  let res_extra_ec = check_v1_crypto_pack_six_stages(
    bound_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      bound_pack,
      pack_rd,
      ["easycrypt", contract_path, "stage5/unrelated_subject.ec"],
      [pack_rd, real_ec_rd, unrelated_ec_rd],
      Some(expected_goal),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_extra_ec.ok)
  assert_true(
    res_extra_ec.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 5. Pack pinning trivial `: true.` lemma -> Q14-07[stage-evidence-input-mismatch]
  let trivial_pack = make_pack(
    ", \"contract_path\": \"stage5/trivial_goal.ec\", \"contract_sha256\": \"" +
    @ev.sha256_utf8_hex(trivial_goal_ec_src) +
    "\", \"expected_goal\": \"sfj_k1_fp_mul_spec\"",
  )
  let trivial_pack_rd = rs.store_utf8(
    path="trivial-pack.json",
    trivial_pack,
  )
  let res_trivial = check_v1_crypto_pack_six_stages(
    trivial_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      trivial_pack,
      trivial_pack_rd,
      ["easycrypt", "stage5/trivial_goal.ec"],
      [trivial_pack_rd, trivial_ec_rd],
      Some("sfj_k1_fp_mul_spec"),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_trivial.ok)
  assert_true(
    res_trivial.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 6. Pack pinning .ec with uncommented axiom -> Q14-07[stage-evidence-input-mismatch]
  let axiom_pack = make_pack(
    ", \"contract_path\": \"stage5/axiom_goal.ec\", \"contract_sha256\": \"" +
    @ev.sha256_utf8_hex(axiom_ec_src) +
    "\", \"expected_goal\": \"sfj_k1_fp_mul_spec\"",
  )
  let axiom_pack_rd = rs.store_utf8(path="axiom-pack.json", axiom_pack)
  let res_axiom = check_v1_crypto_pack_six_stages(
    axiom_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      axiom_pack,
      axiom_pack_rd,
      ["easycrypt", "stage5/axiom_goal.ec"],
      [axiom_pack_rd, axiom_ec_rd],
      Some("sfj_k1_fp_mul_spec"),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_axiom.ok)
  assert_true(
    res_axiom.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 7. Pack pinning .ec lacking the declared expected_goal -> Q14-07[stage-evidence-input-mismatch]
  let wrong_goal_pack = make_pack(
    ", \"contract_path\": \"stage5/wrong_goal.ec\", \"contract_sha256\": \"" +
    @ev.sha256_utf8_hex(wrong_goal_ec_src) +
    "\", \"expected_goal\": \"sfj_k1_fp_mul_spec\"",
  )
  let wrong_goal_pack_rd = rs.store_utf8(
    path="wrong-goal-pack.json",
    wrong_goal_pack,
  )
  let res_wrong_goal = check_v1_crypto_pack_six_stages(
    wrong_goal_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      wrong_goal_pack,
      wrong_goal_pack_rd,
      ["easycrypt", "stage5/wrong_goal.ec"],
      [wrong_goal_pack_rd, wrong_goal_ec_rd],
      Some("sfj_k1_fp_mul_spec"),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_wrong_goal.ok)
  assert_true(
    res_wrong_goal.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[stage-evidence-input-mismatch]") }),
  )

  // 8. Positive: exact pack-bound contract_path, contract_sha256, expected_goal, non-trivial lemma -> PASS!
  let res_pos = check_v1_crypto_pack_six_stages(
    bound_pack,
    Some(ro_raw),
    ro_env,
    build_chain(
      bound_pack,
      pack_rd,
      ["easycrypt", "-check", contract_path],
      [pack_rd, real_ec_rd],
      Some(expected_goal),
    ),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_true(res_pos.ok)
  assert_eq(res_pos.verified_stages.length(), 7)
}

///|
test "W4-04 fu3 pure: bind pack bytes to committed Git tree before deriving Stage 5 expectations" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("c")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("toolchain-w404-fu3")
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
  )
  let contract_path = "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"
  let contract_sha = @ev.sha256_utf8_hex(q14_wb_nontrivial_stage5_ec)
  let expected_goal = "sfj_k1_fp_mul_spec"
  let unrelated_ec = "lemma unrelated_subject : 1 = 1. proof. trivial. qed.\n"
  let unrelated_sha = @ev.sha256_utf8_hex(unrelated_ec)

  let make_pack = fn(c_path : String, c_sha : String, c_goal : String) -> String {
    "{\n" +
    "  \"schema\": \"silverfire-domain-pack/1\",\n" +
    "  \"pack_name\": \"selune-crypto-mt\",\n" +
    "  \"version\": \"1.0.0\",\n" +
    "  \"license\": \"Apache-2.0\",\n" +
    "  \"pipeline_stages\": [\n" +
    "    { \"stage_id\": \"stage-1\", \"gate_id\": \"CAG-MT-01\", \"backend\": \"differential-test\", \"lattice_floor\": \"L0\", \"parent_stage\": \"run-open\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-2\", \"gate_id\": \"CAG-MT-02\", \"backend\": \"cbmc\", \"lattice_floor\": \"L1\", \"parent_stage\": \"stage-1\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-3\", \"gate_id\": \"CAG-MT-03\", \"backend\": \"moon_prove\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-2\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-4a\", \"gate_id\": \"CAG-MT-04A\", \"backend\": \"moon_prove\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-3\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-4b\", \"gate_id\": \"CAG-MT-04B\", \"backend\": \"benchmark\", \"lattice_floor\": \"L0\", \"parent_stage\": \"stage-4a\", \"required\": true },\n" +
    "    { \"stage_id\": \"stage-5\", \"gate_id\": \"CAG-MT-05\", \"backend\": \"easycrypt\", \"lattice_floor\": \"L2\", \"parent_stage\": \"stage-4b\", \"required\": true, \"contract_path\": \"" +
    c_path +
    "\", \"contract_sha256\": \"" +
    c_sha +
    "\", \"expected_goal\": \"" +
    c_goal +
    "\" },\n" +
    "    { \"stage_id\": \"stage-6\", \"gate_id\": \"CAG-MT-06\", \"backend\": \"benchmark\", \"lattice_floor\": \"L0\", \"parent_stage\": \"stage-5\", \"required\": true }\n" +
    "  ]\n" +
    "}\n"
  }

  let canonical_pack = make_pack(contract_path, contract_sha, expected_goal)
  let canonical_bytes = @utf8.encode(canonical_pack)
  let replacement_pack = make_pack(
    "stage5/unrelated_subject.ec", unrelated_sha, "unrelated_subject",
  )
  let replacement_bytes = @utf8.encode(replacement_pack)

  let rs = @ev.ReadStore::new()
  let canon_rd = rs.store_utf8(path="crypto-domain-pack.json", canonical_pack)
  let repl_rd = rs.store_utf8(
    path="replacement-pack.json",
    replacement_pack,
  )
  let real_ec_rd = rs.store_utf8(path=contract_path, q14_wb_nontrivial_stage5_ec)
  let unrel_ec_rd = rs.store_utf8(
    path="stage5/unrelated_subject.ec",
    unrelated_ec,
  )

  let build_chain = fn(
    pack_str : String,
    p_rd : @ev.ReadEntry,
    s5_rel : String,
    s5_rd : @ev.ReadEntry,
    s5_goal : String,
  ) -> Array[V1StageReceiptSubmission] {
    let pack_sha = compute_v1_crypto_pack_subject_digest(pack_str)
    let subs : Array[V1StageReceiptSubmission] = []
    let mut parent = ro_dig
    let mut parent_env = ro_env
    for st in v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
      let ev_cmd = if st == "stage-5" {
        ["easycrypt", s5_rel]
      } else {
        [tl, "verify", st]
      }
      let ev_reads = if st == "stage-5" { [p_rd, s5_rd] } else { [p_rd] }
      let exts : Array[@ev.ExtensionSlot] = [
        { key: "x-pipeline.stage", value: @ev.ExtString(st) },
        {
          key: "x-stage.subject-id",
          value: @ev.ExtString("selune-crypto-mt"),
        },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
      ]
      if st == "stage-5" {
        exts.push({ key: "x-stage.equiv-goal", value: @ev.ExtString(s5_goal) })
      }
      let ev_r = @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=res_st,
        evidence_level=lvl,
        tree~,
        dirty_count=0,
        row="STAGE-EV-" + st,
        method_name=q14_wb_stage_method(st, bk),
        backend=bk,
        checker_digest=q14_wb_sha64("stage-checker-w404-fu3-" + st),
        toolchain_digest=tc_dig,
        limits=q14_wb_limits(),
        reads=ev_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer={ id: "lane-v1", role: @ev.BackendLane },
        provenance={ ..q14_wb_prov(tl), command: ev_cmd },
        extensions=exts,
      ).unwrap()
      let ev_raw = ev_r.to_canonical_bytes()
      let ev_sha = @ev.sha256_bytes_hex(ev_raw)
      att.put_unverified_raw(ev_sha, ev_raw)
      let (raw, env, dig) = q14_wb_make_stage_gate_receipt(
        st,
        parent,
        ev_sha,
        tree,
        tc_dig,
        att,
        subject_id="selune-crypto-mt",
        subject_sha256=pack_sha,
        run_open_env=ro_env,
        parent_env~,
        backend=bk,
        tool=tl,
        reads=[p_rd],
        evidence_level=lvl,
        result=res_st,
      )
      subs.push({
        stage_id: st,
        receipt_bytes: raw,
        expected_envelope_sha256: env,
      })
      parent = dig
      parent_env = env
    }
    subs
  }

  let canon_chain = build_chain(
    canonical_pack, canon_rd, contract_path, real_ec_rd, expected_goal,
  )
  let repl_chain = build_chain(
    replacement_pack, repl_rd, "stage5/unrelated_subject.ec", unrel_ec_rd, "unrelated_subject",
  )

  // 1. Positive: matching committed Git pack bytes passes
  let res_ok = check_v1_crypto_pack_six_stages(
    canonical_pack,
    Some(ro_raw),
    ro_env,
    canon_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(canonical_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(canonical_bytes),
  )
  assert_true(res_ok.ok)
  assert_eq(res_ok.verified_stages.length(), 7)

  // 2. Replacement pack with Stage 5 changed -> fail closed BEFORE deriving Stage 5 expectations
  let res_repl = check_v1_crypto_pack_six_stages(
    replacement_pack,
    Some(ro_raw),
    ro_env,
    repl_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(canonical_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(replacement_bytes),
  )
  assert_false(res_repl.ok)
  assert_eq(res_repl.verdict, Failed)
  assert_eq(res_repl.declared_stages.length(), 0)
  assert_eq(res_repl.verified_stages.length(), 0)
  assert_eq(res_repl.missing_stages.length(), 7)
  assert_true(
    res_repl.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[pack-git-tree-mismatch]") }),
  )

  // 3. Even with require_committed_git_pack=false, supplying committed_git_pack_bytes enforces equality
  let res_repl_opt = check_v1_crypto_pack_six_stages(
    replacement_pack,
    Some(ro_raw),
    ro_env,
    repl_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(canonical_bytes),
  )
  assert_false(res_repl_opt.ok)
  assert_eq(res_repl_opt.declared_stages.length(), 0)
  assert_true(
    res_repl_opt.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[pack-git-tree-mismatch]") }),
  )

  // 4. Raw supplied_pack_bytes mismatch even if pack_json matches -> fail closed
  let res_raw_diff = check_v1_crypto_pack_six_stages(
    canonical_pack,
    Some(ro_raw),
    ro_env,
    canon_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(canonical_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(replacement_bytes),
  )
  assert_false(res_raw_diff.ok)
  assert_true(
    res_raw_diff.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[pack-git-tree-mismatch]") }),
  )

  // 5. Missing committed Git pack with require_committed_git_pack=true -> Q14-07[pack-git-tree-missing]
  let res_missing = check_v1_crypto_pack_six_stages(
    canonical_pack,
    Some(ro_raw),
    ro_env,
    canon_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=None,
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(canonical_bytes),
  )
  assert_false(res_missing.ok)
  assert_eq(res_missing.declared_stages.length(), 0)
  assert_eq(res_missing.verified_stages.length(), 0)
  assert_eq(res_missing.missing_stages.length(), 7)
  assert_true(
    res_missing.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[pack-git-tree-missing]") }),
  )

  // 6. Empty committed Git pack bytes -> Q14-07[pack-git-tree-missing]
  let res_empty = check_v1_crypto_pack_six_stages(
    canonical_pack,
    Some(ro_raw),
    ro_env,
    canon_chain,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(b""),
    require_committed_git_pack=false,
    supplied_pack_bytes=Some(canonical_bytes),
  )
  assert_false(res_empty.ok)
  assert_true(
    res_empty.reasons
    .iter()
    .any(fn(r) { r.contains("Q14-07[pack-git-tree-missing]") }),
  )
}

///|
test "SF90-05: positive round-trip from REAL coordinator gate issuer through BOTH Q14 crypto and non-crypto stage checks + reject swapped/mismatched evidence and worker gate backend" {
  let issuers = @ev.IssuerRegistry::new()
  let master : @ev.ReceiptIssuer = {
    id: "coord-v1",
    role: @ev.MasterCoordinator,
  }
  let worker : @ev.ReceiptIssuer = { id: "lane-v1", role: @ev.BackendLane }
  issuers.register_master_coordinator(master.id)
  issuers.register_backend_lane(worker.id)
  let gv = @ev.GateVerifier::new(
    issuers~,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="sf90-05",
      catalog_sha256=q14_wb_sha64("sf90-05-cat"),
    ),
  )
  let att = @ev.AttachmentStore::new()
  let replay : @coord.PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let tree = q14_wb_tree40("5")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("sf90-05-tc")
  let chk = q14_wb_sha64("sf90-05-chk")
  let coord_prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-gate"],
    host: "tyr",
  }

  // --- A. REAL coordinator issuer -> Q14 crypto 6-stage check (all 7 stages!) ---
  let (st_c0, ro_c) = @coord.open_pipeline_run(
    run_id="sf90-05-crypto-run",
    issuer=master,
    registry=issuers,
    tree~,
    dirty_count=0,
    toolchain_digest=tc_dig,
    checker_digest=chk,
    target="selune-crypto-mt",
    claim="Q14-07",
    budget="4h",
    min_requirements_sha256=V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_wb_limits(),
    provenance=coord_prov,
  ).unwrap()
  let ro_c_raw = ro_c.to_canonical_bytes()
  let ro_c_env = @ev.sha256_bytes_hex(ro_c_raw)
  let mut prev_c_vr = gv
    .ingest_receipt_bytes(
      ro_c_raw,
      attachment_store=att,
      expected_envelope_sha256=ro_c_env,
    )
    .unwrap()
  let mut prev_c_env = ro_c_env
  let mut g4b_raw_for_s5 = b""

  let mt_bytes = @utf8.encode("pub fn mt_mul(x : Int) -> Int { x }\n")
  let ec_bytes = @utf8.encode(
    "lemma sfj_mt_mul_spec (x y : int) : x * y = y * x.\nproof. smt(). qed.\n",
  )
  let ec_sha = @ev.sha256_bytes_hex(ec_bytes)
  let pack_prefix =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-parity", "backend": "differential-test", "level": "L0", "compatible_lanes": ["sim-parity"] },
    #|    { "name": "x-ecdsa.mt-cbmc", "backend": "cbmc", "level": "L1", "compatible_lanes": ["cbmc"] },
    #|    { "name": "x-ecdsa.mt-stage3-prove", "backend": "moon_prove", "level": "L2", "compatible_lanes": ["moon-prove"] },
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["easycrypt"] },
    #|    { "name": "x-ecdsa.mt-stage6-bench", "backend": "benchmark", "level": "L0", "compatible_lanes": ["benchmark"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-parity"] },
    #|    { "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "required_evidence_kinds": ["x-ecdsa.mt-cbmc"] },
    #|    { "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] },
    #|    { "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"] },
    #|    { "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] }
    #|  ],
    #|  "pipeline_stages": [
    #|    { "stage_id": "stage-1", "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "parent_stage": "run-open", "required": true },
    #|    { "stage_id": "stage-2", "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "parent_stage": "stage-1", "required": true },
    #|    { "stage_id": "stage-3", "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-2", "required": true },
    #|    { "stage_id": "stage-4a", "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-3", "required": true },
    #|    { "stage_id": "stage-4b", "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-4a", "required": true },
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "libs/silverfire_mt/proofs/ec/mt.ec", "contract_sha256": "
  let pack_json = pack_prefix +
    ec_sha +
    "\", \"expected_goal\": \"sfj_mt_mul_spec\" },\n" +
    "    { \"stage_id\": \"stage-6\", \"gate_id\": \"CAG-MT-06\", \"backend\": \"benchmark\", \"lattice_floor\": \"L0\", \"parent_stage\": \"stage-5\", \"required\": true }\n  ]\n}\n"
  let pack_bytes = @utf8.encode(pack_json)
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)
  let rs = @ev.ReadStore::new()
  rs.put_unverified_raw("libs/silverfire_mt/crypto-domain-pack.json", pack_bytes)
  rs.put_unverified_raw("libs/silverfire_mt/mt.mbt", mt_bytes)
  rs.put_unverified_raw("libs/silverfire_mt/proofs/ec/mt.ec", ec_bytes)

  let crypto_specs : Array[(@coord.PipelineStage, String, String, Array[String])] = [
    (@coord.Stage1, "stage-1", "", []),
    (@coord.Stage2, "stage-2", "", []),
    (@coord.Stage3, "stage-3", "", []),
    (@coord.Stage4a, "stage-4a", "done", ["done"]),
    (@coord.Stage4b, "stage-4b", "budget", ["budget"]),
    (@coord.Stage5, "stage-5", "", []),
    (@coord.Stage6, "stage-6", "budget", ["budget"]),
  ]
  let crypto_subs : Array[V1StageReceiptSubmission] = []
  let mut stage1_ev_vr_opt : @ev.VerifiedReceipt? = None
  let mut stage2_ev_vr_opt : @ev.VerifiedReceipt? = None
  let mut stage1_appr_sha = ""
  for sp in crypto_specs {
    let (pstage, st, app, holds) = sp
    let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
    let cpath = if st == "stage-5" {
      "libs/silverfire_mt/proofs/ec/mt.ec"
    } else {
      "libs/silverfire_mt/mt.mbt"
    }
    let csha = if st == "stage-5" {
      @ev.sha256_bytes_hex(ec_bytes)
    } else {
      @ev.sha256_bytes_hex(mt_bytes)
    }
    let cmd = match st {
      "stage-1" => ["differential-test", "--subject", "selune-crypto-mt", cpath]
      "stage-2" => ["cbmc", "--unwind", "8", cpath]
      "stage-3" | "stage-4a" => ["moon", "prove", cpath]
      "stage-4b" | "stage-6" => ["sfmt_bench", "--abba", "selune-crypto-mt", cpath]
      "stage-5" => ["easycrypt", "-check", cpath]
      _ => [tl, "verify", cpath]
    }
    let ev_env = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_c_env,
      bk,
      tl,
      [
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
        { path: cpath, sha256: csha },
      ],
      lvl,
      res_st,
      command=cmd,
      equiv_goal=if st == "stage-5" { Some("sfj_mt_mul_spec") } else { None },
    )
    let ev_raw = att.get_raw(ev_env).unwrap()
    let ev_vr = gv
      .ingest_receipt_bytes(
        ev_raw,
        attachment_store=att,
        expected_envelope_sha256=ev_env,
        read_store=Some(rs),
      )
      .unwrap()
    if st == "stage-1" {
      stage1_ev_vr_opt = Some(ev_vr)
    } else if st == "stage-2" {
      stage2_ev_vr_opt = Some(ev_vr)
    }
    let appr_ref = att
      .store_audit_approval({
        approval_id: "sf90-05-appr-" + st,
        subject: "STAGE-" + st,
        tree_oid: tree,
        decision: @ev.Approved,
        auditor_id: "auditor-sf90-05",
        round: 1,
        report_sha256: q14_wb_sha64("rep-" + st),
      })
      .unwrap()
    if st == "stage-1" {
      stage1_appr_sha = appr_ref.sha256
    }
    let s5_pair : (@coord.PipelineRunState, @coord.Stage5GateInputs)? = if pstage ==
      @coord.Stage5 {
      Some(
        (
          { ..st_c0, current_stage: @coord.Stage5, last_gate_digest: prev_c_vr.receipt().receipt_sha256() },
          {
            stage4b_gate_receipt_bytes: g4b_raw_for_s5,
            jazz_sources: ["libs/silverfire_mt/mt.jazz"],
            jasminc_version: "2026.09.1",
            safe_x86_reference_sha256: q14_wb_sha64("s5-x86"),
            q12_observations_sha256: q14_wb_sha64("s5-q12"),
            linked_artifact_manifest_sha256: q14_wb_sha64("s5-manifest"),
            required_foreign_contracts: [],
            discharges: [],
          },
        ),
      )
    } else {
      None
    }
    let g = match
      @coord.issue_pipeline_stage_gate_receipt(
        verifier=replay,
        stage=pstage,
        issuer=master,
        registry=issuers,
        evidence_receipts=[ev_vr],
        parent_receipt=prev_c_vr,
        audit_approval_sha256=appr_ref.sha256,
        row="STAGE-" + st,
        checker_digest=chk,
        limits=q14_wb_limits(),
        provenance=coord_prov,
        attachment_store=att,
        advancing=true,
        applied_stop_reason=app,
        holding_triggers=holds,
        run_id="sf90-05-crypto-run",
        stage5_state_and_inputs=s5_pair,
        gate_verifier=Some(gv),
        extra_extensions=[
          { key: "x-stage.subject-id", value: @ev.ExtString("selune-crypto-mt") },
          { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
          { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_c_env) },
          { key: "x-stage.parent-envelope", value: @ev.ExtString(prev_c_env) },
        ],
      ) {
      Ok(v) => v
      Err(e) => fail("SF90-05 crypto stage " + st + " issuance failed: " + e)
    }
    // Producer convention verified: gate backend=="master-coordinator" and gate_binding binds receipt_sha256!
    assert_eq(g.backend(), "master-coordinator")
    assert_eq(g.gate_binding().unwrap().evidence_digests, [ev_vr.receipt().receipt_sha256()])
    let g_raw = g.to_canonical_bytes()
    if pstage == @coord.Stage4b {
      g4b_raw_for_s5 = g_raw
    }
    let g_env = @ev.sha256_bytes_hex(g_raw)
    prev_c_vr = gv
      .ingest_receipt_bytes(
        g_raw,
        attachment_store=att,
        expected_envelope_sha256=g_env,
        read_store=Some(rs),
      )
      .unwrap()
    prev_c_env = g_env
    crypto_subs.push({
      stage_id: st,
      receipt_bytes: g_raw,
      expected_envelope_sha256: g_env,
    })
  }
  let res_crypto = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    crypto_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  if !res_crypto.ok {
    fail("SF90-05 res_crypto failed: " + res_crypto.reasons.join(" | "))
  }
  assert_eq(res_crypto.verified_stages.length(), 7)

  // --- B. REAL coordinator issuer -> Q14 non-crypto 5-stage check ---
  let (_, ro_nc) = @coord.open_pipeline_run(
    run_id="sf90-05-noncrypto-run",
    issuer=master,
    registry=issuers,
    tree~,
    dirty_count=0,
    toolchain_digest=tc_dig,
    checker_digest=chk,
    target="hoskinson/noncrypto_ex",
    claim="Q14-08",
    budget="4h",
    min_requirements_sha256=V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_wb_limits(),
    provenance=coord_prov,
  ).unwrap()
  let ro_nc_raw = ro_nc.to_canonical_bytes()
  let ro_nc_env = @ev.sha256_bytes_hex(ro_nc_raw)
  let mut prev_nc_vr = gv
    .ingest_receipt_bytes(
      ro_nc_raw,
      attachment_store=att,
      expected_envelope_sha256=ro_nc_env,
    )
    .unwrap()
  let mut prev_nc_env = ro_nc_env
  let nc_mod = "name = \"hoskinson/noncrypto_ex\"\nversion = \"0.1.0\"\n"
  let nc_node : V1ModuleGraphNode = {
    rel_dir: "examples/noncrypto_ex",
    module_name: "hoskinson/noncrypto_ex",
    moon_mod_content: nc_mod,
    moon_work_content: "",
    moon_pkg_contents: ["proof_enabled = true\n"],
  }
  let nc_subj_bytes = compute_v1_noncrypto_subject_manifest_bytes(nc_node)
  let nc_mod_sha = compute_v1_noncrypto_subject_digest(nc_node)
  rs.put_unverified_raw("subject-manifest", nc_subj_bytes)
  let nc_specs : Array[(@coord.PipelineStage, String, String, Array[String])] = [
    (@coord.Stage1, "stage-1", "", []),
    (@coord.Stage2, "stage-2", "", []),
    (@coord.Stage3, "stage-3", "", []),
    (@coord.Stage4a, "stage-4a", "done", ["done"]),
    (@coord.Stage4b, "stage-4b", "budget", ["budget"]),
  ]
  let nc_subs : Array[V1StageReceiptSubmission] = []
  for sp in nc_specs {
    let (pstage, st, app, holds) = sp
    let (bk, tl) = q14_wb_stage_backend_tool_noncrypto(st)
    let (lvl, res_st) = q14_wb_stage_floor_noncrypto(st)
    let cmd = match st {
      "stage-1" => ["moon", "test", "hoskinson/noncrypto_ex"]
      "stage-2" => ["mars1", "check", "hoskinson/noncrypto_ex"]
      "stage-3" | "stage-4a" => ["moon", "prove", "hoskinson/noncrypto_ex"]
      "stage-4b" => ["sfmt_bench", "--abba", "hoskinson/noncrypto_ex"]
      _ => [tl, "verify", st]
    }
    let ev_env = q14_wb_make_stage_evidence_receipt(
      st,
      tree,
      tc_dig,
      att,
      "hoskinson/noncrypto_ex",
      nc_mod_sha,
      ro_nc_env,
      bk,
      tl,
      [{ path: "subject-manifest", sha256: nc_mod_sha }],
      lvl,
      res_st,
      command=cmd,
    )
    let ev_raw = att.get_raw(ev_env).unwrap()
    let ev_vr = gv
      .ingest_receipt_bytes(
        ev_raw,
        attachment_store=att,
        expected_envelope_sha256=ev_env,
        read_store=Some(rs),
      )
      .unwrap()
    let appr_ref = att
      .store_audit_approval({
        approval_id: "sf90-05-nc-appr-" + st,
        subject: "STAGE-" + st,
        tree_oid: tree,
        decision: @ev.Approved,
        auditor_id: "auditor-sf90-05",
        round: 1,
        report_sha256: q14_wb_sha64("nc-rep-" + st),
      })
      .unwrap()
    let g = @coord.issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=pstage,
      issuer=master,
      registry=issuers,
      evidence_receipts=[ev_vr],
      parent_receipt=prev_nc_vr,
      audit_approval_sha256=appr_ref.sha256,
      row="STAGE-" + st,
      checker_digest=chk,
      limits=q14_wb_limits(),
      provenance=coord_prov,
      attachment_store=att,
      advancing=true,
      applied_stop_reason=app,
      holding_triggers=holds,
      run_id="sf90-05-noncrypto-run",
      extra_extensions=[
        {
          key: "x-stage.subject-id",
          value: @ev.ExtString("hoskinson/noncrypto_ex"),
        },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(nc_mod_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_nc_env) },
        { key: "x-stage.parent-envelope", value: @ev.ExtString(prev_nc_env) },
      ],
    ).unwrap()
    let g_raw = g.to_canonical_bytes()
    let g_env = @ev.sha256_bytes_hex(g_raw)
    prev_nc_vr = gv
      .ingest_receipt_bytes(
        g_raw,
        attachment_store=att,
        expected_envelope_sha256=g_env,
        read_store=Some(rs),
      )
      .unwrap()
    prev_nc_env = g_env
    nc_subs.push({
      stage_id: st,
      receipt_bytes: g_raw,
      expected_envelope_sha256: g_env,
    })
  }
  let res_nc = check_v1_noncrypto_stages_1_to_4(
    nc_node,
    Some(ro_nc_raw),
    ro_nc_env,
    nc_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  if !res_nc.ok {
    fail("SF90-05 res_nc failed: " + res_nc.reasons.join(" | "))
  }
  assert_eq(res_nc.verified_stages.length(), 5)

  // --- C. Negative controls: swapped envelope-to-receipt association & old worker-on-gate convention REJECTED! ---
  let ev1 = stage1_ev_vr_opt.unwrap()
  let ev2 = stage2_ev_vr_opt.unwrap()
  let replay1_ref = att.store_bytes(
    name="replay-swap",
    media_type="text/plain",
    @utf8.encode("replay-swap"),
  )
  let appr1_rec : @ev.AuditApprovalRecord = {
    approval_id: "sf90-05-appr-stage-1",
    subject: "STAGE-stage-1",
    tree_oid: tree,
    decision: @ev.Approved,
    auditor_id: "auditor-sf90-05",
    round: 1,
    report_sha256: q14_wb_sha64("rep-stage-1"),
  }
  // C1: Swapped evidence association (binds ev1.receipt_sha256 paired with ev2's envelope hash)
  let g1_swapped = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="STAGE-stage-1",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=ev1.receipt().reads(),
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=coord_prov,
    parent_digests=[ro_c.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [ev1.receipt().receipt_sha256()],
      replay_log_sha256: replay1_ref.sha256,
      audit_approval_sha256: stage1_appr_sha,
      audit_approval: appr1_rec,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("sf90-05-crypto-run") },
      { key: "x-stage.subject-id", value: @ev.ExtString("selune-crypto-mt") },
      { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
      { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_c_env) },
      { key: "x-stage.parent-envelope", value: @ev.ExtString(ro_c_env) },
      {
        key: "x-stage.evidence-envelopes",
        value: @ev.ExtStringArray([
          ev1.receipt().receipt_sha256() + "=" + ev2.raw_bytes_sha256(),
        ]),
      },
    ],
  ).unwrap()
  let g1_swap_raw = g1_swapped.to_canonical_bytes()
  let swap_subs : Array[V1StageReceiptSubmission] = [
    {
      stage_id: "stage-1",
      receipt_bytes: g1_swap_raw,
      expected_envelope_sha256: @ev.sha256_bytes_hex(g1_swap_raw),
    },
  ]
  let res_swap = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    swap_subs,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  assert_false(res_swap.ok)
  assert_true(
    res_swap.reasons
    .iter()
    .any(fn(r) { r.contains("evidence-digest-envelope-mismatch") }),
  )

  // C2: Old broken convention (gate backend == worker backend, envelope hash in gate_binding) -> REJECTED!
  let g1_old = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="STAGE-stage-1",
    method_name="stage-gate",
    backend="differential-test",
    checker_digest=chk,
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=ev1.receipt().reads(),
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance={
      ..coord_prov,
      tool: "differential-test",
      command: ["differential-test", "check"],
    },
    parent_digests=[ro_c.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [ev1.raw_bytes_sha256()],
      replay_log_sha256: replay1_ref.sha256,
      audit_approval_sha256: stage1_appr_sha,
      audit_approval: appr1_rec,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-stage.subject-id", value: @ev.ExtString("selune-crypto-mt") },
      { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
      { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_c_env) },
      { key: "x-stage.parent-envelope", value: @ev.ExtString(ro_c_env) },
      {
        key: "x-stage.evidence-sha256",
        value: @ev.ExtString(ev1.raw_bytes_sha256()),
      },
    ],
  ).unwrap()
  let g1_old_raw = g1_old.to_canonical_bytes()
  let res_old = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    [
      {
        stage_id: "stage-1",
        receipt_bytes: g1_old_raw,
        expected_envelope_sha256: @ev.sha256_bytes_hex(g1_old_raw),
      },
    ],
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  assert_false(res_old.ok)
  assert_true(
    res_old.reasons
    .iter()
    .any(fn(r) { r.contains("stage-tool-backend-mismatch") }),
  )
  assert_true(
    res_old.reasons
    .iter()
    .any(fn(r) { r.contains("evidence-envelope-association") }),
  )
}

///|
test "SF90-01: Q14 crypto and non-crypto stage checks enforce coordinator Q13 transitions and credit zero downstream stages on stopped 4a or mixed run-id at stage 3" {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let tree = q14_wb_tree40("1")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("sf90-01-tc")
  let att = @ev.AttachmentStore::new()
  let rs = @ev.ReadStore::new()
  let gv = @ev.GateVerifier::new(
    issuers~,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="sf90-01",
      catalog_sha256=q14_wb_sha64("sf90-01-cat"),
    ),
  )

  // --- Crypto 7-stage fixture ---
  let ec_path = "libs/silverfire_mt/proofs/sf90_01_equiv.ec"
  let ec_bytes = @utf8.encode(
    "require import AllCore.\nlemma sf90_01_goal (x y : int) : x + y = y + x.\nproof. smt(). qed.\n",
  )
  let ec_sha = @ev.sha256_bytes_hex(ec_bytes)
  rs.put_unverified_raw(ec_path, ec_bytes)
  let pack_prefix =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-parity", "backend": "differential-test", "level": "L0", "compatible_lanes": ["sim-parity"] },
    #|    { "name": "x-ecdsa.mt-cbmc", "backend": "cbmc", "level": "L1", "compatible_lanes": ["cbmc"] },
    #|    { "name": "x-ecdsa.mt-stage3-prove", "backend": "moon_prove", "level": "L2", "compatible_lanes": ["moon-prove"] },
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["easycrypt"] },
    #|    { "name": "x-ecdsa.mt-stage6-bench", "backend": "benchmark", "level": "L0", "compatible_lanes": ["benchmark"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-parity"] },
    #|    { "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "required_evidence_kinds": ["x-ecdsa.mt-cbmc"] },
    #|    { "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] },
    #|    { "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"] },
    #|    { "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] }
    #|  ],
    #|  "pipeline_stages": [
    #|    { "stage_id": "stage-1", "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "parent_stage": "run-open", "required": true },
    #|    { "stage_id": "stage-2", "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "parent_stage": "stage-1", "required": true },
    #|    { "stage_id": "stage-3", "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-2", "required": true },
    #|    { "stage_id": "stage-4a", "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-3", "required": true },
    #|    { "stage_id": "stage-4b", "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-4a", "required": true },
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "libs/silverfire_mt/proofs/sf90_01_equiv.ec", "contract_sha256": "__EC_SHA__", "expected_goal": "sf90_01_goal" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix.replace_all(old="__EC_SHA__", new=ec_sha)
  let pack_bytes = @utf8.encode(pack_json)
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)
  rs.put_unverified_raw("libs/silverfire_mt/crypto-domain-pack.json", pack_bytes)
  let (ro_c_raw, ro_c_env, ro_c_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
    run_id="sf90-01-crypto-run",
  )

  fn build_crypto_chain(
    stop_4a : Bool,
    bad_run_s3 : Bool,
  ) -> Array[V1StageReceiptSubmission] {
    let subs : Array[V1StageReceiptSubmission] = []
    let mut prev_dig = ro_c_dig
    let mut prev_env = ro_c_env
    for st in v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
      let rds : Array[@ev.ReadEntry] = [
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
      ]
      let mut cmd = [tl, "verify", st]
      let mut eq_goal : String? = None
      if st == "stage-5" {
        rds.push({ path: ec_path, sha256: ec_sha })
        cmd = ["easycrypt", "check", ec_path]
        eq_goal = Some("sf90_01_goal")
      }
      let ev_env = q14_wb_make_stage_evidence_receipt(
        st,
        tree,
        tc_dig,
        att,
        "selune-crypto-mt",
        pack_sha,
        ro_c_env,
        bk,
        tl,
        rds,
        lvl,
        res_st,
        command=cmd,
        equiv_goal=eq_goal,
      )
      let st_run_id = if bad_run_s3 && st == "stage-3" {
        "sf90-01-foreign-run"
      } else {
        "sf90-01-crypto-run"
      }
      let st_adv = !(stop_4a && st == "stage-4a")
      let st_app : String? = if stop_4a && st == "stage-4a" {
        Some("budget")
      } else {
        None
      }
      let st_holds : Array[String]? = if stop_4a && st == "stage-4a" {
        Some(["budget"])
      } else {
        None
      }
      let st_unsat : Array[String] = if stop_4a && st == "stage-4a" {
        ["R1"]
      } else {
        []
      }
      let (g_raw, g_env, g_dig) = q14_wb_make_stage_gate_receipt(
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        att,
        subject_id="selune-crypto-mt",
        subject_sha256=pack_sha,
        run_open_env=ro_c_env,
        parent_env=prev_env,
        reads=rds,
        evidence_level=lvl,
        result=res_st,
        run_id=st_run_id,
        advancing=st_adv,
        applied_stop_reason=st_app,
        holding_triggers=st_holds,
        unsatisfied_rows=st_unsat,
      )
      subs.push({
        stage_id: st,
        receipt_bytes: g_raw,
        expected_envelope_sha256: g_env,
      })
      prev_dig = g_dig
      prev_env = g_env
    }
    subs
  }

  let res_c_ok = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    build_crypto_chain(false, false),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  if !res_c_ok.ok {
    fail("SF90-01 res_c_ok failed: " + res_c_ok.reasons.join(" | "))
  }
  assert_eq(res_c_ok.verified_stages.length(), 7)

  // Crypto: stage-4a stopped -> reject BEFORE counting stage-4a, stage-4b, stage-5, stage-6
  let res_c_stop = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    build_crypto_chain(true, false),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  assert_false(res_c_stop.ok)
  assert_eq(res_c_stop.verified_stages, ["stage-1", "stage-2", "stage-3"])
  assert_false(res_c_stop.verified_stages.contains("stage-4a"))
  assert_false(res_c_stop.verified_stages.contains("stage-4b"))
  assert_false(res_c_stop.verified_stages.contains("stage-5"))
  assert_false(res_c_stop.verified_stages.contains("stage-6"))

  // Crypto: stage-3 mixed run-id -> reject BEFORE counting stage-3..stage-6
  let res_c_mix = check_v1_crypto_pack_six_stages(
    pack_json,
    Some(ro_c_raw),
    ro_c_env,
    build_crypto_chain(false, true),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    committed_git_pack_bytes=Some(pack_bytes),
    require_committed_git_pack=true,
    supplied_pack_bytes=Some(pack_bytes),
  )
  assert_false(res_c_mix.ok)
  assert_eq(res_c_mix.verified_stages, ["stage-1", "stage-2"])
  assert_false(res_c_mix.verified_stages.contains("stage-3"))
  assert_false(res_c_mix.verified_stages.contains("stage-4a"))
  assert_false(res_c_mix.verified_stages.contains("stage-4b"))
  assert_false(res_c_mix.verified_stages.contains("stage-5"))
  assert_false(res_c_mix.verified_stages.contains("stage-6"))

  // --- Non-crypto 5-stage fixture ---
  let nc_node : V1ModuleGraphNode = {
    rel_dir: "examples/sf90_01_nc",
    module_name: "hoskinson/sf90_01_nc",
    moon_mod_content: "name = \"hoskinson/sf90_01_nc\"\nversion = \"0.1.0\"\n",
    moon_work_content: "",
    moon_pkg_contents: ["proof_enabled = true\n"],
  }
  let nc_subj_bytes = compute_v1_noncrypto_subject_manifest_bytes(nc_node)
  let nc_subj_sha = compute_v1_noncrypto_subject_digest(nc_node)
  rs.put_unverified_raw("subject-manifest", nc_subj_bytes)
  let (ro_nc_raw, ro_nc_env, ro_nc_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
    run_id="sf90-01-nc-run",
  )

  fn build_nc_chain(
    stop_4a : Bool,
    bad_run_s3 : Bool,
  ) -> Array[V1StageReceiptSubmission] {
    let subs : Array[V1StageReceiptSubmission] = []
    let mut prev_dig = ro_nc_dig
    let mut prev_env = ro_nc_env
    for st in ["stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b"] {
      let (bk, tl) = q14_wb_stage_backend_tool_noncrypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_noncrypto(st)
      let rds : Array[@ev.ReadEntry] = [
        { path: "subject-manifest", sha256: nc_subj_sha },
      ]
      let ev_env = q14_wb_make_stage_evidence_receipt(
        st,
        tree,
        tc_dig,
        att,
        "hoskinson/sf90_01_nc",
        nc_subj_sha,
        ro_nc_env,
        bk,
        tl,
        rds,
        lvl,
        res_st,
        command=[tl, "verify", "hoskinson/sf90_01_nc"],
      )
      let st_run_id = if bad_run_s3 && st == "stage-3" {
        "sf90-01-nc-foreign"
      } else {
        "sf90-01-nc-run"
      }
      let st_adv = !(stop_4a && st == "stage-4a")
      let st_app : String? = if stop_4a && st == "stage-4a" {
        Some("budget")
      } else {
        None
      }
      let st_holds : Array[String]? = if stop_4a && st == "stage-4a" {
        Some(["budget"])
      } else {
        None
      }
      let st_unsat : Array[String] = if stop_4a && st == "stage-4a" {
        ["R1"]
      } else {
        []
      }
      let (g_raw, g_env, g_dig) = q14_wb_make_stage_gate_receipt(
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        att,
        subject_id="hoskinson/sf90_01_nc",
        subject_sha256=nc_subj_sha,
        run_open_env=ro_nc_env,
        parent_env=prev_env,
        reads=rds,
        evidence_level=lvl,
        result=res_st,
        run_id=st_run_id,
        advancing=st_adv,
        applied_stop_reason=st_app,
        holding_triggers=st_holds,
        unsatisfied_rows=st_unsat,
      )
      subs.push({
        stage_id: st,
        receipt_bytes: g_raw,
        expected_envelope_sha256: g_env,
      })
      prev_dig = g_dig
      prev_env = g_env
    }
    subs
  }

  let res_nc_ok = check_v1_noncrypto_stages_1_to_4(
    nc_node,
    Some(ro_nc_raw),
    ro_nc_env,
    build_nc_chain(false, false),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_true(res_nc_ok.ok)
  assert_eq(res_nc_ok.verified_stages.length(), 5)

  let res_nc_stop = check_v1_noncrypto_stages_1_to_4(
    nc_node,
    Some(ro_nc_raw),
    ro_nc_env,
    build_nc_chain(true, false),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_nc_stop.ok)
  assert_eq(res_nc_stop.verified_stages, ["stage-1", "stage-2", "stage-3"])
  assert_false(res_nc_stop.verified_stages.contains("stage-4a"))
  assert_false(res_nc_stop.verified_stages.contains("stage-4b"))

  let res_nc_mix = check_v1_noncrypto_stages_1_to_4(
    nc_node,
    Some(ro_nc_raw),
    ro_nc_env,
    build_nc_chain(false, true),
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
  )
  assert_false(res_nc_mix.ok)
  assert_eq(res_nc_mix.verified_stages, ["stage-1", "stage-2"])
  assert_false(res_nc_mix.verified_stages.contains("stage-3"))
  assert_false(res_nc_mix.verified_stages.contains("stage-4a"))
  assert_false(res_nc_mix.verified_stages.contains("stage-4b"))
}

///|
test "SF90-02: Q14 resolves EVERY bound evidence digest via Q01 aggregator and rejects inconclusive siblings (timeout/unknown/unsupported/cancelled as self or envelope digest), overstated levels, and missing sibling bytes" {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let tree = q14_wb_tree40("2")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("sf90-02-tc")
  let att = @ev.AttachmentStore::new()
  let rs = @ev.ReadStore::new()
  let gv = @ev.GateVerifier::new(
    issuers~,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="sf90-02",
      catalog_sha256=q14_wb_sha64("sf90-02-cat"),
    ),
  )

  let ec_path = "libs/silverfire_mt/proofs/sf90_02_equiv.ec"
  let ec_bytes = @utf8.encode(
    "require import AllCore.\nlemma sf90_02_goal (x y : int) : x + y = y + x.\nproof. smt(). qed.\n",
  )
  let ec_sha = @ev.sha256_bytes_hex(ec_bytes)
  rs.put_unverified_raw(ec_path, ec_bytes)
  let pack_prefix =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selune-crypto-mt",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    { "name": "x-ecdsa.mt-parity", "backend": "differential-test", "level": "L0", "compatible_lanes": ["sim-parity"] },
    #|    { "name": "x-ecdsa.mt-cbmc", "backend": "cbmc", "level": "L1", "compatible_lanes": ["cbmc"] },
    #|    { "name": "x-ecdsa.mt-stage3-prove", "backend": "moon_prove", "level": "L2", "compatible_lanes": ["moon-prove"] },
    #|    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["easycrypt"] },
    #|    { "name": "x-ecdsa.mt-stage6-bench", "backend": "benchmark", "level": "L0", "compatible_lanes": ["benchmark"] }
    #|  ],
    #|  "gates": [
    #|    { "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-parity"] },
    #|    { "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "required_evidence_kinds": ["x-ecdsa.mt-cbmc"] },
    #|    { "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage3-prove"] },
    #|    { "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] },
    #|    { "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "required_evidence_kinds": ["x-ecdsa.mt-stage5-ec"] },
    #|    { "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "required_evidence_kinds": ["x-ecdsa.mt-stage6-bench"] }
    #|  ],
    #|  "pipeline_stages": [
    #|    { "stage_id": "stage-1", "gate_id": "CAG-MT-01", "backend": "differential-test", "lattice_floor": "L0", "parent_stage": "run-open", "required": true },
    #|    { "stage_id": "stage-2", "gate_id": "CAG-MT-02", "backend": "cbmc", "lattice_floor": "L1", "parent_stage": "stage-1", "required": true },
    #|    { "stage_id": "stage-3", "gate_id": "CAG-MT-03", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-2", "required": true },
    #|    { "stage_id": "stage-4a", "gate_id": "CAG-MT-04A", "backend": "moon_prove", "lattice_floor": "L2", "parent_stage": "stage-3", "required": true },
    #|    { "stage_id": "stage-4b", "gate_id": "CAG-MT-04B", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-4a", "required": true },
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "libs/silverfire_mt/proofs/sf90_02_equiv.ec", "contract_sha256": "__EC_SHA__", "expected_goal": "sf90_02_goal" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix.replace_all(old="__EC_SHA__", new=ec_sha)
  let pack_bytes = @utf8.encode(pack_json)
  let pack_sha = compute_v1_crypto_pack_subject_digest(pack_json)
  rs.put_unverified_raw("libs/silverfire_mt/crypto-domain-pack.json", pack_bytes)
  let (ro_raw, ro_env, ro_dig) = q14_wb_make_run_open(
    issuers,
    tree,
    tc_dig,
    V1_CANONICAL_MIN_REQ_SET_SHA256,
    run_id="sf90-02-run",
  )

  // Helper: build full 7-stage chain with custom stage-1 gate binding (primary + optional extra sibling)
  fn run_with_stage1_sibling(
    tag : String,
    extra_ev_digests : Array[String],
    extra_ev_env_pairs : Array[String],
    gate1_level : @ev.EvidenceLevel,
    gate1_result : @ev.EvidenceStatus,
  ) -> V1CryptoPackStagesResult {
    let subs : Array[V1StageReceiptSubmission] = []
    let rds_base : Array[@ev.ReadEntry] = [
      { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
    ]
    // Build primary passing L1 stage-1 evidence
    let ev1_env = q14_wb_make_stage_evidence_receipt(
      "stage-1",
      tree,
      tc_dig,
      att,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      "differential-test",
      "differential-test",
      rds_base,
      @ev.L1,
      @ev.Passed,
      command=["differential-test", "verify", "stage-1", "--tag=" + tag],
    )
    let ev1_raw = att.get_raw(ev1_env).unwrap()
    let ev1_self = @ev.parse_receipt_v2_bytes(ev1_raw).unwrap().receipt_sha256()

    // Build custom stage-1 gate binding ev1_self + extra_ev_digests
    let report_b = @utf8.encode("sf90-02-rep-" + tag)
    let appr : @ev.AuditApprovalRecord = {
      approval_id: "sf90-02-appr-" + tag,
      subject: "STAGE-stage-1",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "auditor-v1",
      round: 1,
      report_sha256: @ev.sha256_bytes_hex(report_b),
    }
    let appr_ref = att.store_audit_approval(appr).unwrap()
    let replay_ref = att.store_bytes(
      name="replay_log",
      media_type="text/plain",
      @utf8.encode("sf90-02-replay-" + tag),
    )
    let gb_digs : Array[String] = [ev1_self]
    for d in extra_ev_digests {
      gb_digs.push(d)
    }
    let env_pairs : Array[String] = [ev1_self + "=" + ev1_env]
    for p in extra_ev_env_pairs {
      env_pairs.push(p)
    }
    let g1 = @ev.ReceiptV2::create(
      kind=@ev.Gate,
      result=gate1_result,
      evidence_level=gate1_level,
      tree~,
      dirty_count=0,
      row="STAGE-stage-1",
      method_name="pipeline-stage-gate",
      backend="master-coordinator",
      checker_digest=q14_wb_sha64("mars1-checker"),
      toolchain_digest=tc_dig,
      limits=q14_wb_limits(),
      reads=rds_base,
      attachments=[appr_ref, replay_ref],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
      provenance={
        ..q14_wb_prov("coordinator"),
        command: ["coordinator", "stage-gate", "stage-1"],
      },
      parent_digests=[ro_dig],
      gate_binding=Some({
        evidence_digests: gb_digs,
        replay_log_sha256: replay_ref.sha256,
        audit_approval: appr,
        audit_approval_sha256: appr.digest_sha256(),
      }),
      extensions=[
        { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
        { key: "x-pipeline.run-id", value: @ev.ExtString("sf90-02-run") },
        { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
        { key: "x-stage.subject-id", value: @ev.ExtString("selune-crypto-mt") },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
        { key: "x-stage.parent-envelope", value: @ev.ExtString(ro_env) },
        { key: "x-stage.evidence-sha256", value: @ev.ExtString(ev1_self) },
        {
          key: "x-stage.evidence-envelopes",
          value: @ev.ExtStringArray(env_pairs),
        },
      ],
    ).unwrap()
    let g1_raw = g1.to_canonical_bytes()
    let g1_env = @ev.sha256_bytes_hex(g1_raw)
    subs.push({
      stage_id: "stage-1",
      receipt_bytes: g1_raw,
      expected_envelope_sha256: g1_env,
    })
    let mut prev_dig = g1.receipt_sha256()
    let mut prev_env = g1_env
    for st in ["stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6"] {
      let (bk, tl) = q14_wb_stage_backend_tool_crypto(st)
      let (lvl, res_st) = q14_wb_stage_floor_crypto(st)
      let rds : Array[@ev.ReadEntry] = [
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
      ]
      let mut cmd = [tl, "verify", st, "--tag=" + tag]
      let mut eq_goal : String? = None
      if st == "stage-5" {
        rds.push({ path: ec_path, sha256: ec_sha })
        cmd = ["easycrypt", "check", ec_path]
        eq_goal = Some("sf90_02_goal")
      }
      let ev_env = q14_wb_make_stage_evidence_receipt(
        st,
        tree,
        tc_dig,
        att,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        bk,
        tl,
        rds,
        lvl,
        res_st,
        command=cmd,
        equiv_goal=eq_goal,
      )
      let (g_raw, g_env, g_dig) = q14_wb_make_stage_gate_receipt(
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        att,
        subject_id="selune-crypto-mt",
        subject_sha256=pack_sha,
        run_open_env=ro_env,
        parent_env=prev_env,
        reads=rds,
        evidence_level=lvl,
        result=res_st,
        run_id="sf90-02-run",
      )
      subs.push({
        stage_id: st,
        receipt_bytes: g_raw,
        expected_envelope_sha256: g_env,
      })
      prev_dig = g_dig
      prev_env = g_env
    }
    check_v1_crypto_pack_six_stages(
      pack_json,
      Some(ro_raw),
      ro_env,
      subs,
      tree,
      0,
      tc_dig,
      gv,
      att,
      read_store=Some(rs),
      committed_git_pack_bytes=Some(pack_bytes),
      require_committed_git_pack=true,
      supplied_pack_bytes=Some(pack_bytes),
    )
  }

  // Helper to create a sibling Evidence receipt with arbitrary status/level/exit_code
  fn make_sibling(
    tag : String,
    status : @ev.EvidenceStatus,
    level : @ev.EvidenceLevel,
    exit_code : Int,
  ) -> (String, String) {
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=status,
      evidence_level=level,
      tree~,
      dirty_count=0,
      row="STAGE-EV-stage-1-sibling-" + tag,
      method_name="differential-test",
      backend="differential-test",
      checker_digest=q14_wb_sha64("sib-chk-" + tag),
      toolchain_digest=tc_dig,
      limits=q14_wb_limits(),
      reads=[
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance={
        ..q14_wb_prov("differential-test"),
        exit_code,
        command: ["differential-test", "verify", "stage-1", "--sib=" + tag],
      },
      extensions=[
        { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
        { key: "x-stage.subject-id", value: @ev.ExtString("selune-crypto-mt") },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
      ],
    ).unwrap()
    let raw = r.to_canonical_bytes()
    let ref_att = att.store_bytes(
      name="sib-" + tag + ".json",
      media_type="application/json",
      raw,
    )
    (r.receipt_sha256(), ref_att.sha256)
  }

  // 1. Positive control: TWO passing L1 exit-0 receipts on stage-1 -> PASS!
  let (pos_self, pos_env) = make_sibling("pos-l1", @ev.Passed, @ev.L1, 0)
  let res_pos = run_with_stage1_sibling(
    "pos-multi",
    [pos_self],
    [pos_self + "=" + pos_env],
    @ev.L1,
    @ev.Passed,
  )
  if !res_pos.ok {
    fail("SF90-02 multi-passing positive failed: " + res_pos.reasons.join(" | "))
  }
  assert_eq(res_pos.verified_stages.length(), 7)

  // 2. All 4 Astra negative controls (timeout, unknown, unsupported, cancelled at L0 exit 1)
  // tested BOTH when bound as self-digest AND when bound as envelope-digest!
  let bad_statuses : Array[(String, @ev.EvidenceStatus)] = [
    ("timeout", @ev.Timeout),
    ("unknown", @ev.Unknown),
    ("unsupported", @ev.Unsupported),
    ("cancelled", @ev.Cancelled),
  ]
  for pair in bad_statuses {
    let (sname, st_val) = pair
    let (bad_self, bad_env) = make_sibling("self-" + sname, st_val, @ev.L0, 1)
    let res_self = run_with_stage1_sibling(
      "bad-self-" + sname,
      [bad_self],
      [bad_self + "=" + bad_env],
      @ev.L1,
      @ev.Passed,
    )
    assert_false(res_self.ok)
    assert_eq(res_self.verified_stages.length(), 0)

    let (bad_self2, bad_env2) = make_sibling("env-" + sname, st_val, @ev.L0, 1)
    let res_env = run_with_stage1_sibling(
      "bad-env-" + sname,
      [bad_env2],
      [bad_self2 + "=" + bad_env2],
      @ev.L1,
      @ev.Passed,
    )
    assert_false(res_env.ok)
    assert_eq(res_env.verified_stages.length(), 0)
  }

  // 3. Overstated level: passing L1 primary + passing L0 sibling, gate claims L1 -> REJECT!
  let (low_self, low_env) = make_sibling("low-l0", @ev.Passed, @ev.L0, 0)
  let res_over = run_with_stage1_sibling(
    "overstated-level",
    [low_self],
    [low_self + "=" + low_env],
    @ev.L1,
    @ev.Passed,
  )
  assert_false(res_over.ok)
  assert_eq(res_over.verified_stages.length(), 0)
  assert_true(
    res_over.reasons
    .iter()
    .any(fn(r) { r.contains("gate-evidence-aggregation-failed") }),
  )

  // 4. Missing sibling bytes in AttachmentStore -> REJECT!
  let miss_self = q14_wb_sha64("missing-sib-self")
  let miss_env = q14_wb_sha64("missing-sib-env")
  let res_miss = run_with_stage1_sibling(
    "missing-sib-bytes",
    [miss_self],
    [miss_self + "=" + miss_env],
    @ev.L1,
    @ev.Passed,
  )
  assert_false(res_miss.ok)
  assert_eq(res_miss.verified_stages.length(), 0)
  assert_true(
    res_miss.reasons
    .iter()
    .any(fn(r) { r.contains("missing-stage-evidence-bytes") }),
  )
}

///|
test "SF90-07: freeze gate invokes T08 frozen-build verifier and keeps Q14-14/Q14-15 uncredited when moon_binary_sha256 pin is missing, mismatched, or T08 targets fail; passes with pinned T08 builds" {
  let (issuers, gv, att) = q14_wb_make_verifier()
  let tree = q14_wb_tree40("7")
  let tc_dig = "tc:sha256:" + q14_wb_sha64("sf90-07-tc")
  let moon_pin = q14_wb_sha64("sf90-07-moon-x86-64")
  let (min_ids, raw_set, set_sha) = q14_wb_make_min_set_121()
  let (ro_raw, ro_env, _) = q14_wb_make_run_open(issuers, tree, tc_dig, set_sha)
  let rs = @ev.ReadStore::new()
  let t08_ok = q14_wb_make_t08_prereqs(tree, tc_dig, moon_pin)

  let subs_base : Array[V1RequirementReceiptSubmission] = []
  for id in min_ids {
    let (rb, env, _) = q14_wb_make_evidence_receipt(
      id,
      tree,
      0,
      tc_dig,
      @ev.Passed,
      run_open_env=ro_env,
      read_store=Some(rs),
      moon_binary_sha256=moon_pin,
    )
    subs_base.push({
      expected_req_id: id,
      receipt_bytes: rb,
      expected_envelope_sha256: env,
      path_id: "active-lane",
      disabled: false,
      stubbed: false,
      omitted_from_active: false,
    })
  }

  // 1. Missing active-architecture pin (as on frozen toolchain.lock) -> REJECT, Q14-14 & Q14-15 uncredited!
  let res_unpinned = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_base,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256="",
    moon_binary_pin_error="W2-10: toolchain.lock is missing required pinned [moonbit].moon_binary_sha256_linux_x86_64",
    frozen_build_receipts=t08_ok,
  )
  assert_false(res_unpinned.ok)
  assert_eq(res_unpinned.verified_passed_ids.length(), 119)
  assert_true(res_unpinned.missing_or_failed_ids.contains("Q14-14"))
  assert_true(res_unpinned.missing_or_failed_ids.contains("Q14-15"))

  // 2. Positive: pinned moon_binary_sha256 + separate valid T08 receipts (passed via frozen_build_receipts) -> PASS 121/121!
  let res_pinned = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_base,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=moon_pin,
    frozen_build_receipts=t08_ok,
  )
  assert_true(res_pinned.ok)
  assert_eq(res_pinned.verified_passed_ids.length(), 121)

  // 3. Positive: T08 receipts attached directly on Q14-14 / Q14-15 ReceiptV2 via AttachmentStore -> PASS 121/121!
  let mt_att_ref = att.store_bytes(
    name="frozen_build_receipt",
    media_type="application/json",
    @utf8.encode(encode_frozen_build_receipt_json(t08_ok[0])),
  )
  let web_att_ref = att.store_bytes(
    name="frozen_build_receipt",
    media_type="application/json",
    @utf8.encode(encode_frozen_build_receipt_json(t08_ok[1])),
  )
  let mt_rd = rs.store_utf8(
    path="libs/silverfire_mt/moon.mod",
    "name = \"hoskinson/silverfire_mt\"\n",
  )
  let web_rd = rs.store_utf8(
    path="libs/silverfire_mt_web/moon.mod",
    "name = \"hoskinson/silverfire_mt_web\"\n",
  )
  let r14_att = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[mt_rd],
    attachments=[mt_att_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("moon"),
      command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-14") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("moon build --frozen libs/silverfire_mt"),
      },
      { key: "x-build.package", value: @ev.ExtString("libs/silverfire_mt") },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
      { key: "x-build.moon-binary-sha256", value: @ev.ExtString(moon_pin) },
      {
        key: "x-build.frozen-receipt-sha256",
        value: @ev.ExtString(t08_ok[0].receipt_sha256),
      },
    ],
  ).unwrap()
  let r15_att = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-15",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=q14_wb_sha64("mars1-checker"),
    toolchain_digest=tc_dig,
    limits=q14_wb_limits(),
    reads=[web_rd],
    attachments=[web_att_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_wb_prov("moon"),
      command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-15") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString("moon build --frozen libs/silverfire_mt_web"),
      },
      {
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
      { key: "x-build.moon-binary-sha256", value: @ev.ExtString(moon_pin) },
      {
        key: "x-build.frozen-receipt-sha256",
        value: @ev.ExtString(t08_ok[1].receipt_sha256),
      },
    ],
  ).unwrap()
  let r14_raw = r14_att.to_canonical_bytes()
  let r15_raw = r15_att.to_canonical_bytes()
  let subs_att = subs_base.map(fn(s) {
    if s.expected_req_id == "Q14-14" {
      {
        ..s,
        receipt_bytes: r14_raw,
        expected_envelope_sha256: @ev.sha256_bytes_hex(r14_raw),
      }
    } else if s.expected_req_id == "Q14-15" {
      {
        ..s,
        receipt_bytes: r15_raw,
        expected_envelope_sha256: @ev.sha256_bytes_hex(r15_raw),
      }
    } else {
      s
    }
  })
  let res_att = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_att,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=moon_pin,
  )
  assert_true(res_att.ok)
  assert_eq(res_att.verified_passed_ids.length(), 121)

  // 4. Negative: T08 receipt has wrong moon_binary_sha256 -> Q14-14 uncredited!
  let wrong_pin = q14_wb_sha64("wrong-moon-bin")
  let bad_mt_t08 = make_frozen_build_receipt(
    CANONICAL_SILVERFIRE_MT_MOD,
    CANONICAL_SILVERFIRE_MT_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", ".", "cmd/selune_mcw", "cmd/sfmt_bench"],
    q14_wb_sha64("lock"),
    q14_wb_sha64("lock"),
    0,
    0,
    Passed,
    moon_binary_sha256=wrong_pin,
    built_targets=[".", "cmd/selune_mcw", "cmd/sfmt_bench"],
  )
  let res_bad_pin = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_base,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=moon_pin,
    frozen_build_receipts=[bad_mt_t08, t08_ok[1]],
  )
  assert_false(res_bad_pin.ok)
  assert_eq(res_bad_pin.verified_passed_ids.length(), 120)
  assert_true(res_bad_pin.missing_or_failed_ids.contains("Q14-14"))

  // 5. Negative: silverfire_mt_web T08 receipt omits wasm-gc target -> Q14-15 uncredited!
  let bad_web_t08 = make_frozen_build_receipt(
    CANONICAL_SILVERFIRE_MT_WEB_MOD,
    CANONICAL_SILVERFIRE_MT_WEB_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", "--target", "js", ".", "js_export"],
    q14_wb_sha64("lock"),
    q14_wb_sha64("lock"),
    0,
    0,
    Passed,
    moon_binary_sha256=moon_pin,
    built_targets=[".", "js_export"],
  )
  let res_bad_web = evaluate_v1_freeze_gate(
    Some(raw_set),
    Some(ro_raw),
    ro_env,
    set_sha,
    min_ids,
    subs_base,
    tree,
    0,
    tc_dig,
    gv,
    att,
    read_store=Some(rs),
    expected_moon_binary_sha256=moon_pin,
    frozen_build_receipts=[t08_ok[0], bad_web_t08],
  )
  assert_false(res_bad_web.ok)
  assert_eq(res_bad_web.verified_passed_ids.length(), 120)
  assert_true(res_bad_web.missing_or_failed_ids.contains("Q14-15"))
}
