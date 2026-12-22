///|
/// Native CLI integration whitebox tests for T14 (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`):
/// exercises `mars1 check-v1-freeze` and `mars1 check-v1-scope` end-to-end via
/// `exec_mars_inproc` on real `spec/minimum-requirement-set.txt` (121 IDs), real
/// `libs/silverfire_mt/crypto-domain-pack.json`, real `examples/silverfire-noncrypto/`,
/// and live clean git workspaces with out-of-band trusted digests and `GateVerifier`.

///|
fn q14_cli_wb_init_clean_git_repo(
  tmp : String,
  lock_src_path : String,
  commit_min_req_set? : Bool = true,
) -> (String, String) {
  let lock_bytes = @fs.read_file_to_bytes(lock_src_path) catch {
    _ => @utf8.encode("fallback-lock\n")
  }
  @fs.write_bytes_to_file(tmp + "/toolchain.lock", lock_bytes) catch {
    _ => ()
  }
  if commit_min_req_set {
    ignore(
      run_capture(
        [
          "mkdir", "-p", tmp + "/spec", tmp + "/libs/silverfire_mt", tmp + "/libs/silverfire_mt_web",
        ],
        ".",
        [],
      ),
    )
    let min_set_bytes = @fs.read_file_to_bytes(
      "../../spec/minimum-requirement-set.txt",
    ) catch {
      _ => b""
    }
    if min_set_bytes.length() > 0 {
      @fs.write_bytes_to_file(
        tmp + "/spec/minimum-requirement-set.txt",
        min_set_bytes,
      ) catch {
        _ => ()
      }
    }
    @fs.write_string_to_file(
      tmp + "/spec/SILVERFIRE.mars",
      "mars 1.0\nmodule Silverfire\n",
    ) catch {
      _ => ()
    }
    @fs.write_string_to_file(
      tmp + "/libs/silverfire_mt/moon.mod",
      "name = \"hoskinson/silverfire_mt\"\n",
    ) catch {
      _ => ()
    }
    @fs.write_string_to_file(
      tmp + "/libs/silverfire_mt_web/moon.mod",
      "name = \"hoskinson/silverfire_mt_web\"\n",
    ) catch {
      _ => ()
    }
  }
  ignore(run_capture(["git", "init", "-q"], tmp, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], tmp, []))
  ignore(
    run_capture(["git", "config", "user.email", "test@example.com"], tmp, []),
  )
  ignore(run_capture(["git", "add", "toolchain.lock"], tmp, []))
  if commit_min_req_set {
    ignore(
      run_capture(
        [
          "git", "add", "spec/minimum-requirement-set.txt", "spec/SILVERFIRE.mars",
          "libs/silverfire_mt/moon.mod", "libs/silverfire_mt_web/moon.mod",
        ],
        tmp,
        [],
      ),
    )
  }
  ignore(run_capture(["git", "commit", "-q", "-m", "init"], tmp, []))
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let tc_dig = match t08_compute_toolchain_digest(tmp + "/toolchain.lock") {
    Ok(d) => d
    Err(e) => abort("q14_cli_wb_init_clean_git_repo toolchain digest: " + e)
  }
  (tree, tc_dig)
}

///|
fn q14_cli_wb_init_pinned_git_repo(
  tmp : String,
  lock_src_path : String,
  moon_pin : String,
  commit_min_req_set? : Bool = true,
) -> (String, String) {
  let (_, _) = q14_cli_wb_init_clean_git_repo(
    tmp,
    lock_src_path,
    commit_min_req_set~,
  )
  let raw_lock = @fs.read_file_to_string(tmp + "/toolchain.lock") catch {
    _ => ""
  }
  let pinned_lock = raw_lock.replace(
    old="[moonbit]\n",
    new="[moonbit]\nmoon_binary_sha256_linux_x86_64 = \"" +
      moon_pin +
      "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
      moon_pin +
      "\"\n",
  )
  @fs.write_string_to_file(tmp + "/toolchain.lock", pinned_lock) catch {
    _ => ()
  }
  ignore(run_capture(["git", "add", "toolchain.lock"], tmp, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "pin moon binary sha256"], tmp, []))
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let tc_dig = match t08_compute_toolchain_digest(tmp + "/toolchain.lock") {
    Ok(d) => d
    Err(e) => abort("q14_cli_wb_init_pinned_git_repo toolchain digest: " + e)
  }
  (tree, tc_dig)
}

///|
fn q14_cli_wb_write_t08_prereqs(
  out_dir : String,
  tree : String,
  tc_dig : String,
  moon_pin : String,
) -> (String, String) {
  let lock_sha = @ev.sha256_utf8_hex("cli-pinned-lock")
  let mt = @checker.make_frozen_build_receipt(
    @checker.CANONICAL_SILVERFIRE_MT_MOD,
    @checker.CANONICAL_SILVERFIRE_MT_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", ".", "cmd/selune_mcw", "cmd/sfmt_bench"],
    lock_sha,
    lock_sha,
    0,
    0,
    @checker.Passed,
    moon_binary_sha256=moon_pin,
    built_targets=[".", "cmd/selune_mcw", "cmd/sfmt_bench"],
  )
  let web = @checker.make_frozen_build_receipt(
    @checker.CANONICAL_SILVERFIRE_MT_WEB_MOD,
    @checker.CANONICAL_SILVERFIRE_MT_WEB_DIR,
    tree,
    tc_dig,
    "0.1.20261207",
    ["moon", "build", "--frozen", "--target", "js", ".", "js_export"],
    lock_sha,
    lock_sha,
    0,
    0,
    @checker.Passed,
    moon_binary_sha256=moon_pin,
    built_targets=[".", "js_export", "wasm_export"],
    extra_command_argvs=[
      ["moon", "build", "--frozen", "--target", "wasm-gc", "wasm_export"],
    ],
  )
  let mt_path = out_dir + "/t08_silverfire_mt.json"
  let web_path = out_dir + "/t08_silverfire_mt_web.json"
  @fs.write_string_to_file(mt_path, @checker.encode_frozen_build_receipt_json(mt)) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    web_path,
    @checker.encode_frozen_build_receipt_json(web),
  ) catch {
    _ => ()
  }
  (mt_path, web_path)
}

///|
fn q14_cli_wb_limits() -> @ev.ReceiptLimits {
  { timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(2) }
}

///|
fn q14_cli_wb_prov(tool : String) -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool,
    command: [tool, "check"],
    host: "tyr-cli-wbtest",
  }
}

///|
fn q14_cli_wb_crypto_backend_tool(stage_id : String) -> (String, String) {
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
fn q14_cli_wb_noncrypto_backend_tool(stage_id : String) -> (String, String) {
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
fn q14_cli_wb_crypto_stage_floor(
  stage_id : String,
) -> (@ev.EvidenceLevel, @ev.EvidenceStatus) {
  match stage_id {
    "stage-3" | "stage-4a" | "stage-5" => (@ev.L2, @ev.Proved)
    _ => (@ev.L1, @ev.Passed)
  }
}

///|
fn q14_cli_wb_noncrypto_stage_floor(
  stage_id : String,
) -> (@ev.EvidenceLevel, @ev.EvidenceStatus) {
  match stage_id {
    "stage-3" | "stage-4a" => (@ev.L2, @ev.Proved)
    _ => (@ev.L1, @ev.Passed)
  }
}

///|
fn q14_cli_wb_write_stage_evidence(
  att_dir : String,
  stage_id : String,
  tree : String,
  tc_dig : String,
  subject_id : String,
  subject_sha256 : String,
  run_open_env : String,
  backend : String,
  tool : String,
  read_path : String,
  evidence_level : @ev.EvidenceLevel,
  result : @ev.EvidenceStatus,
  extra_reads? : Array[@ev.ReadEntry] = [],
  command? : Array[String] = [],
  equiv_goal? : String? = None,
) -> String {
  let reads : Array[@ev.ReadEntry] = [
    { path: read_path, sha256: subject_sha256 },
  ]
  for er in extra_reads {
    reads.push(er)
  }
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
    method_name=q14_cli_wb_stage_method(stage_id, backend),
    backend~,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli-ev-" + stage_id),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads~,
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_cli_wb_prov(tool), command: cmd },
    extensions=exts,
  ).unwrap()
  let raw = r.to_canonical_bytes()
  let ev_sha = @ev.sha256_bytes_hex(raw)
  @fs.write_bytes_to_file(att_dir + "/" + ev_sha + ".bin", raw) catch {
    _ => ()
  }
  ev_sha
}

///|
fn q14_cli_wb_write_stage_gate(
  out_dir : String,
  att_dir : String,
  file_prefix : String,
  stage_id : String,
  parent_digest : String,
  ev_digest : String,
  tree : String,
  tc_dig : String,
  subject_id : String,
  subject_sha256 : String,
  run_open_env : String,
  parent_env : String,
  backend : String,
  tool : String,
  read_path : String,
  evidence_level? : @ev.EvidenceLevel = @ev.L1,
  result? : @ev.EvidenceStatus = @ev.Passed,
  run_id? : String = "run-q14-cli",
  advancing? : Bool = true,
  applied_stop_reason? : String? = None,
  holding_triggers? : Array[String]? = None,
  unsatisfied_rows? : Array[String] = [],
) -> (String, String, String) {
  let row = "STAGE-" + stage_id
  let report_bytes = @utf8.encode(
    "audit-report-" + file_prefix + "-" + stage_id,
  )
  let approval : @ev.AuditApprovalRecord = {
    approval_id: "appr-" + file_prefix + "-" + stage_id,
    subject: row,
    tree_oid: tree,
    decision: @ev.Approved,
    auditor_id: "auditor-v1",
    round: 1,
    report_sha256: @ev.sha256_bytes_hex(report_bytes),
  }
  let appr_bytes = approval.to_canonical_bytes()
  let appr_sha = approval.digest_sha256()
  let replay_bytes = @utf8.encode("replay-log-" + file_prefix + "-" + stage_id)
  let replay_sha = @ev.sha256_bytes_hex(replay_bytes)
  @fs.write_bytes_to_file(att_dir + "/" + appr_sha + ".bin", appr_bytes) catch {
    _ => ()
  }
  @fs.write_bytes_to_file(att_dir + "/" + replay_sha + ".bin", replay_bytes) catch {
    _ => ()
  }
  ignore((backend, tool))
  let ev_self_sha = {
    let ev_file_bin = att_dir + "/" + ev_digest + ".bin"
    let ev_file_json = att_dir + "/" + ev_digest + ".json"
    let ev_file = if (@fs.is_file(ev_file_bin) catch { _ => false }) {
      ev_file_bin
    } else if (@fs.is_file(ev_file_json) catch { _ => false }) {
      ev_file_json
    } else {
      ""
    }
    if ev_file != "" {
      let ev_raw = @fs.read_file_to_bytes(ev_file) catch { _ => b"" }
      match @ev.parse_receipt_v2_bytes(ev_raw) {
        Ok(ev_r) => ev_r.receipt_sha256()
        Err(_) => @ev.sha256_utf8_hex("unparseable-ev-" + ev_digest)
      }
    } else {
      @ev.sha256_utf8_hex("missing-ev-" + ev_digest)
    }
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
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[{ path: read_path, sha256: subject_sha256 }],
    attachments=[
      {
        name: "audit_approval",
        media_type: "application/json",
        sha256: appr_sha,
        byte_length: appr_bytes.length(),
      },
      {
        name: "replay_log",
        media_type: "text/plain",
        sha256: replay_sha,
        byte_length: replay_bytes.length(),
      },
    ],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    provenance={
      ..q14_cli_wb_prov("coordinator"),
      command: ["coordinator", "stage-gate", stage_id],
    },
    extensions={
      let exts : Array[@ev.ExtensionSlot] = [
        { key: "x-pipeline.stage", value: @ev.ExtString(stage_id) },
        { key: "x-pipeline.run-id", value: @ev.ExtString(run_id) },
        { key: "x-pipeline.advancing", value: @ev.ExtBool(advancing) },
        { key: "x-pipeline.stop_reason", value: @ev.ExtString("done") },
        { key: "x-stage.subject-id", value: @ev.ExtString(subject_id) },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(subject_sha256) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(run_open_env) },
        { key: "x-stage.parent-envelope", value: @ev.ExtString(parent_env) },
        { key: "x-stage.evidence-sha256", value: @ev.ExtString(ev_self_sha) },
        {
          key: "x-stage.evidence-envelopes",
          value: @ev.ExtStringArray([ev_self_sha + "=" + ev_digest]),
        },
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
      exts
    },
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
  let path = out_dir + "/" + file_prefix + "_" + stage_id + ".json"
  @fs.write_bytes_to_file(path, raw) catch {
    _ => ()
  }
  (path, env_sha, r.receipt_sha256())
}

///|
test "T14 CLI: check-v1-freeze and check-v1-scope subcommands are wired and fail closed on missing args" {
  let (rc1, out1) = exec_mars_inproc(["mars1", "check-v1-freeze"])
  assert_true(rc1 != 0)
  assert_false(out1.contains("unknown subcommand"))

  let (rc2, out2) = exec_mars_inproc(["mars1", "check-v1-scope"])
  assert_true(rc2 != 0)
  assert_false(out2.contains("unknown subcommand"))
}

///|
test "T14 CLI (Q14-01..Q14-05): real 121-ID minimum-requirement-set freeze gate + all negative controls" {
  let tmp = match host_mkdtemp("mars-t14-freeze-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let moon_pin = @ev.sha256_utf8_hex("t14-cli-pinned-moon")
  let (tree, tc_dig) = q14_cli_wb_init_pinned_git_repo(
    repo_dir, "../../toolchain.lock", moon_pin,
  )
  let (t08_mt_path, t08_web_path) = q14_cli_wb_write_t08_prereqs(
    tmp, tree, tc_dig, moon_pin,
  )

  let min_set_path = "../../spec/minimum-requirement-set.txt"
  let min_set_bytes = @fs.read_file_to_bytes(min_set_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read spec/minimum-requirement-set.txt")
    }
  }
  let (ids, actual_sha) = match
    @checker.parse_v1_min_requirement_set_bytes(min_set_bytes) {
    Ok(v) => v
    Err(e) => {
      host_rm_rf(tmp)
      fail(e)
    }
  }
  assert_eq(ids.length(), 121)
  assert_eq(actual_sha, @checker.V1_CANONICAL_MIN_REQ_SET_SHA256)

  // Issue real run-open ReceiptV2 binding the exact 121-ID SHA-256
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-freeze-121",
    budget="fixed-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch {
    _ => ()
  }

  // Generate 121 verified Evidence ReceiptV2 files + out-of-band trusted envelopes TSV
  let env_tsv = StringBuilder(capacity=8192)
  let plan_sb = StringBuilder(capacity=2048)
  for id in ids {
    plan_sb.write_string(id + "\n")
    let is_mt = id == "Q14-14"
    let is_mt_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_mt_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_mt_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    } else if is_mt_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_mt_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_mt_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_mt_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    let env_sha = @ev.sha256_bytes_hex(raw)
    @fs.write_bytes_to_file(rcpt_dir + "/" + id + ".json", raw) catch {
      _ => ()
    }
    env_tsv.write_string(id + "\t" + env_sha + "\n")
  }
  let plan_exact_path = tmp + "/plan_121.txt"
  let plan_super_path = tmp + "/plan_123.txt"
  let plan_omit_path = tmp + "/plan_120.txt"
  let env_tsv_path = tmp + "/trusted_envelopes.tsv"
  @fs.write_string_to_file(plan_exact_path, plan_sb.to_string()) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    plan_super_path,
    plan_sb.to_string() + "PROJ-EXTRA-1\nPROJ-EXTRA-2\n",
  ) catch {
    _ => ()
  }
  let omit_sb = StringBuilder(capacity=2048)
  for id in ids {
    if id != "Q14-30" {
      omit_sb.write_string(id + "\n")
    }
  }
  @fs.write_string_to_file(plan_omit_path, omit_sb.to_string()) catch {
    _ => ()
  }
  @fs.write_string_to_file(env_tsv_path, env_tsv.to_string()) catch {
    _ => ()
  }

  // 1. Positive (Q14-01..Q14-05): exact 121-ID plan + all 121 verified receipts on clean live tree -> PASS!
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env, "--plan",
    plan_exact_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--frozen-build-receipt", t08_mt_path,
    "--frozen-build-receipt", t08_web_path, "--repo-root", repo_dir,
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("Q14 121-ID freeze positive failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"ok\":true"))
  assert_true(out_ok.contains("\"verified_passed_count\":121"))

  // 2. Positive (Q14-03): superset 121 + 2 plan -> PASS!
  let (rc_sup, out_sup) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env, "--plan",
    plan_super_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--frozen-build-receipt", t08_mt_path,
    "--frozen-build-receipt", t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_sup, 0)
  assert_true(out_sup.contains("\"ok\":true"))

  // 3. Negative control (Q14-02): edited min-req-set file + matching rogue run-open vs out-of-band approved digest -> REJECT!
  let edited_set = tmp + "/edited_min_set.txt"
  @fs.write_string_to_file(edited_set, "Q01-01\nQ01-10\n") catch { _ => () }
  let edited_sha = @ev.sha256_bytes_hex(@utf8.encode("Q01-01\nQ01-10\n"))
  let rogue_ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-freeze-rogue",
    budget="fixed-budget",
    min_requirements_sha256=edited_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let rogue_bytes = rogue_ro.to_canonical_bytes()
  let rogue_env = @ev.sha256_bytes_hex(rogue_bytes)
  let rogue_path = tmp + "/rogue_ro.json"
  @fs.write_bytes_to_file(rogue_path, rogue_bytes) catch { _ => () }
  let (rc_q02, out_q02) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", edited_set,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", rogue_path, "--expected-run-open-envelope", rogue_env,
    "--plan", plan_exact_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_q02, 1)
  assert_true(out_q02.contains("Q14-02[unapproved-min-set-digest]"))

  // 4. Negative control (Q14-03): plan omitting 1 ID (Q14-30) -> REJECT!
  let (rc_q03, out_q03) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env, "--plan",
    plan_omit_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_q03, 1)
  assert_true(out_q03.contains("Q14-03[plan-missing-req-id]"))
  assert_true(out_q03.contains("Q14-30"))

  // 5. Negative control (Q14-05): disabled path flag awards ZERO credit -> REJECT!
  let (rc_q05, out_q05) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env, "--plan",
    plan_exact_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--disabled-path",
    "native-disabled=Q14-12", "--repo-root", repo_dir,
  ])
  assert_eq(rc_q05, 1)
  assert_true(out_q05.contains("Q14-05[disabled-path-no-credit]"))
  assert_true(out_q05.contains("Q14-12"))

  // 6. Negative control (Q14-04): dirty git workspace (dirty_count == 1) -> REJECT!
  @fs.write_string_to_file(repo_dir + "/untracked_dirty.txt", "dirty\n") catch {
    _ => ()
  }
  let (rc_dirty, out_dirty) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", @checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env, "--plan",
    plan_exact_path, "--trusted-issuer", "coordinator:coord-v1",
    "--trusted-issuer", "backend:lane-v1", "--receipt-dir", rcpt_dir,
    "--expected-envelopes", env_tsv_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_dirty, 1)
  assert_true(out_dirty.contains("Q14-04[missing-passed-receipt]"))
  assert_true(out_dirty.contains("\"dirty_count\":1"))

  host_rm_rf(tmp)
}

///|
test "T14 CLI (Q14-11): live core zero-crypto closure passes 10 shipped core modules and rejects crypto/cardano edges" {
  // Positive: 10 shipped core modules on the live Selune repo -> PASS!
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", "../..",
  ])
  if rc_ok != 0 {
    fail("Q14-11 live core closure failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"ok\":true"))
  assert_true(out_ok.contains("hoskinson/agentic_mars"))
  assert_true(out_ok.contains("hoskinson/silverfire_mt"))
  assert_true(out_ok.contains("hoskinson/silverfire_ct"))
  assert_true(out_ok.contains("hoskinson/silverfire_cat"))

  // Live negative control: libs/silverfire_mt_web (outside core per SILVERFIRE.mars:3327)
  // imports hoskinson/agentic_crypto_* -> MUST REJECT with Q14-11[core-crypto-edge]!
  let (rc_web, out_web) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", "../..",
    "--core-dir", "libs/silverfire_mt_web",
  ])
  assert_eq(rc_web, 1)
  assert_true(out_web.contains("Q14-11[core-crypto-edge]"))
  assert_true(out_web.contains("hoskinson/agentic_crypto"))

  // Synthetic negative control: core module with transitive 2-hop crypto edge
  let tmp = match host_mkdtemp("mars-t14-closure-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  ignore(
    run_capture(
      ["mkdir", "-p", tmp + "/libs/core_a", tmp + "/libs/core_b"],
      ".",
      [],
    ),
  )
  @fs.write_string_to_file(
    tmp + "/libs/core_a/moon.mod",
    "name = \"selune/core_a\"\nversion = \"1.0.0\"\nimport {\n  \"selune/core_b@1.0.0\",\n}\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    tmp + "/libs/core_a/moon.work",
    "members = [\".\", \"../core_b\"]\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    tmp + "/libs/core_b/moon.mod",
    "name = \"selune/core_b\"\nversion = \"1.0.0\"\nimport {\n  \"hoskinson/cardano_cek@0.1.0\",\n}\n",
  ) catch {
    _ => ()
  }
  let (rc_syn, out_syn) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp,
    "--core-dir", "libs/core_a",
  ])
  assert_eq(rc_syn, 1)
  assert_true(out_syn.contains("Q14-11[core-crypto-edge]"))
  assert_true(out_syn.contains("selune/core_a -> selune/core_b -> hoskinson/cardano_cek"))
  host_rm_rf(tmp)
}

///|
test "T14 CLI (Q14-06): live cacheless clean-install passes silverfire_mt & noncrypto example and rejects local-cache-dependent package" {
  // Positive: live cacheless clean-install build of BOTH libs/silverfire_mt and examples/silverfire-noncrypto
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--clean-install", "--repo-root", "../..",
    "--target", "libs/silverfire_mt", "--target",
    "examples/silverfire-noncrypto",
  ])
  if rc_ok != 0 {
    fail("Q14-06 live clean-install failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"ok\":true"))
  assert_true(out_ok.contains("\"targets_checked\":2"))

  // Negative control: package relying on uncommitted local .mooncakes cache absent from clean install -> REJECT!
  let tmp = match host_mkdtemp("mars-t14-cleanneg-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let bad_pkg = tmp + "/pkg_cache_only"
  ignore(
    run_capture(
      ["mkdir", "-p", bad_pkg + "/.mooncakes/local/ghost"],
      ".",
      [],
    ),
  )
  @fs.write_string_to_file(
    bad_pkg + "/moon.mod",
    "name = \"selune/cache_only\"\nversion = \"0.1.0\"\nimport {\n  \"local/ghost@0.1.0\",\n}\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    bad_pkg + "/moon.pkg",
    "import {\n  \"local/ghost\",\n}\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    bad_pkg + "/lib.mbt",
    "pub fn x() -> Int { 1 }\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    bad_pkg + "/.mooncakes/local/ghost/moon.mod",
    "name = \"local/ghost\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => ()
  }
  let (rc_bad, out_bad) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--clean-install", "--repo-root", tmp,
    "--target", "pkg_cache_only",
  ])
  assert_eq(rc_bad, 1)
  assert_true(out_bad.contains("Q14-06[clean-install-build-failed]"))
  host_rm_rf(tmp)
}

///|
test "T14 CLI (Q14-07, Q14-08, Q14-10): live crypto 6-stage pack, non-crypto stages 1-4, and Stage 5 EasyCrypt spec gate" {
  let tmp = match host_mkdtemp("mars-t14-stages-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let stages_dir = tmp + "/stages"
  let att_dir = tmp + "/atts"
  ignore(
    run_capture(
      [
        "mkdir", "-p", repo_dir + "/libs/silverfire_mt",
        repo_dir + "/proofs/jasmin/proofs", stages_dir, att_dir,
      ],
      ".",
      [],
    ),
  )
  let pack_rel_live = "libs/silverfire_mt/crypto-domain-pack.json"
  let pack_path_live = "../silverfire_mt/crypto-domain-pack.json"
  let pack_bytes_live = @fs.read_file_to_bytes(pack_path_live) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read crypto-domain-pack.json")
    }
  }
  @fs.write_bytes_to_file(repo_dir + "/" + pack_rel_live, pack_bytes_live) catch {
    _ => ()
  }
  let stage5_ec_rel = "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"
  let stage5_ec_bytes = @fs.read_file_to_bytes("../../" + stage5_ec_rel) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read committed Secp256k1_fp_proof.ec")
    }
  }
  @fs.write_bytes_to_file(repo_dir + "/" + stage5_ec_rel, stage5_ec_bytes) catch {
    _ => ()
  }
  let stage5_ec_sha = @ev.sha256_bytes_hex(stage5_ec_bytes)
  let (init_tree, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir, "../../toolchain.lock",
  )
  ignore(init_tree)
  ignore(
    run_capture(["git", "add", pack_rel_live, stage5_ec_rel], repo_dir, []),
  )
  ignore(
    run_capture(
      ["git", "commit", "-q", "-m", "add canonical pack and stage5 ec"],
      repo_dir,
      [],
    ),
  )
  let (_, tree_b, _) = run_capture(
    ["git", "rev-parse", "HEAD^{tree}"],
    repo_dir,
    [],
  )
  let tree = trim_str(@utf8.decode_lossy(tree_b))

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-STAGES",
    target="silverfire-v1.0.0",
    claim="stages-chain",
    budget="fixed-budget",
    min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-q14-cli") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  // Measure real crypto pack subject digest and build DISTINCT crypto-pack stage receipts
  let pack_sha_live = @ev.sha256_bytes_hex(pack_bytes_live)

  let stage_triples : Array[String] = []
  let stage_triples_no_4b : Array[String] = []
  let stage_triples_no_6 : Array[String] = []
  let crypto_s1_to_4b_replay : Array[String] = []
  let mut parent = ro.receipt_sha256()
  let mut parent_env = ro_env
  for st in @checker.v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
    let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
    let ev_extra_reads : Array[@ev.ReadEntry] = if st == "stage-5" {
      [{ path: stage5_ec_rel, sha256: stage5_ec_sha }]
    } else {
      []
    }
    let ev_cmd : Array[String] = if st == "stage-5" {
      ["easycrypt", stage5_ec_rel]
    } else {
      []
    }
    let ev_dig = q14_cli_wb_write_stage_evidence(
      att_dir,
      st,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha_live,
      ro_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      lvl,
      res_st,
      extra_reads=ev_extra_reads,
      command=ev_cmd,
      equiv_goal=if st == "stage-5" { Some("sfj_k1_fp_mul_spec") } else { None },
    )
    let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
      stages_dir,
      att_dir,
      "crypto",
      st,
      parent,
      ev_dig,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha_live,
      ro_env,
      parent_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      evidence_level=lvl,
      result=res_st,
    )
    let triple = st + "=" + sp + "=" + senv
    stage_triples.push(triple)
    if st != "stage-4b" {
      stage_triples_no_4b.push(triple)
    }
    if st != "stage-6" {
      stage_triples_no_6.push(triple)
    }
    if st != "stage-5" && st != "stage-6" {
      crypto_s1_to_4b_replay.push(triple)
    }
    parent = sdig
    parent_env = senv
  }

  // Measure real non-crypto example subject digest and build SEPARATE non-crypto stage receipts
  let nc_pkg_dir = "../../examples/silverfire-noncrypto"
  let nc_node_live = match q14_cli_read_module_node(nc_pkg_dir, ".") {
    Some(n) => { ..n, rel_dir: nc_pkg_dir }
    None => {
      host_rm_rf(tmp)
      fail("cannot read examples/silverfire-noncrypto/moon.mod")
    }
  }
  let nc_srcs_live : Array[(String, Bytes)] = []
  q14_cli_collect_package_sources_rec(nc_pkg_dir, "", nc_srcs_live, 0)
  let nc_subj_sha = @checker.compute_v1_noncrypto_subject_digest(
    nc_node_live,
    source_files=nc_srcs_live,
  )
  let nc_triples : Array[String] = []
  let mut nc_parent = ro.receipt_sha256()
  let mut nc_parent_env = ro_env
  for st in @checker.v1_noncrypto_stage1to4_ids() {
    let (bk, tl) = q14_cli_wb_noncrypto_backend_tool(st)
    let (lvl, res_st) = q14_cli_wb_noncrypto_stage_floor(st)
    let ev_dig = q14_cli_wb_write_stage_evidence(
      att_dir,
      st,
      tree,
      tc_dig,
      nc_node_live.module_name,
      nc_subj_sha,
      ro_env,
      bk,
      tl,
      "subject-manifest",
      lvl,
      res_st,
    )
    let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
      stages_dir,
      att_dir,
      "noncrypto",
      st,
      nc_parent,
      ev_dig,
      tree,
      tc_dig,
      nc_node_live.module_name,
      nc_subj_sha,
      ro_env,
      nc_parent_env,
      bk,
      tl,
      "subject-manifest",
      evidence_level=lvl,
      result=res_st,
    )
    nc_triples.push(st + "=" + sp + "=" + senv)
    nc_parent = sdig
    nc_parent_env = senv
  }

  // Q14-07 positive: live libs/silverfire_mt/crypto-domain-pack.json + all 7 stages -> PASS!
  let args_q07_ok : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    "../silverfire_mt/crypto-domain-pack.json", "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--trusted-issuer", "backend:lane-v1",
    "--attachments-dir", att_dir, "--repo-root", repo_dir,
  ]
  for tr in stage_triples {
    args_q07_ok.push("--stage-receipt")
    args_q07_ok.push(tr)
  }
  let (rc_07_ok, out_07_ok) = exec_mars_inproc(args_q07_ok)
  if rc_07_ok != 0 {
    host_rm_rf(tmp)
    fail("Q14-07 live crypto pack 6-stage failed: " + out_07_ok)
  }
  assert_true(out_07_ok.contains("\"ok\":true"))

  // Q14-07 negative control: omit stage-4b -> REJECT!
  let args_q07_no4b : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    "../silverfire_mt/crypto-domain-pack.json", "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--attachments-dir", att_dir, "--repo-root",
    repo_dir,
  ]
  for tr in stage_triples_no_4b {
    args_q07_no4b.push("--stage-receipt")
    args_q07_no4b.push(tr)
  }
  let (rc_no4b, out_no4b) = exec_mars_inproc(args_q07_no4b)
  assert_eq(rc_no4b, 1)
  assert_true(out_no4b.contains("Q14-07[incomplete-stage-chain]"))

  // Q14-07 negative control: omit stage-6 -> REJECT!
  let args_q07_no6 : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    "../silverfire_mt/crypto-domain-pack.json", "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--attachments-dir", att_dir, "--repo-root",
    repo_dir,
  ]
  for tr in stage_triples_no_6 {
    args_q07_no6.push("--stage-receipt")
    args_q07_no6.push(tr)
  }
  let (rc_no6, out_no6) = exec_mars_inproc(args_q07_no6)
  assert_eq(rc_no6, 1)
  assert_true(out_no6.contains("Q14-07[incomplete-stage-chain]"))

  // Q14-08 positive: live examples/silverfire-noncrypto + stages 1..4b -> PASS!
  let args_q08_ok : Array[String] = [
    "mars1", "check-v1-scope", "--check-noncrypto-stages", "--package",
    "../../examples/silverfire-noncrypto", "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--trusted-issuer", "backend:lane-v1",
    "--attachments-dir", att_dir, "--repo-root", repo_dir,
  ]
  for tr in nc_triples {
    args_q08_ok.push("--stage-receipt")
    args_q08_ok.push(tr)
  }
  let (rc_08_ok, out_08_ok) = exec_mars_inproc(args_q08_ok)
  if rc_08_ok != 0 {
    host_rm_rf(tmp)
    fail("Q14-08 live noncrypto stages 1-4 failed: " + out_08_ok)
  }
  assert_true(out_08_ok.contains("\"ok\":true"))

  // W4-04 negative control: replaying crypto-pack stages 1..4b onto non-crypto example MUST REJECT!
  let args_q08_replay : Array[String] = [
    "mars1", "check-v1-scope", "--check-noncrypto-stages", "--package",
    "../../examples/silverfire-noncrypto", "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--attachments-dir", att_dir, "--repo-root",
    repo_dir,
  ]
  for tr in crypto_s1_to_4b_replay {
    args_q08_replay.push("--stage-receipt")
    args_q08_replay.push(tr)
  }
  let (rc_08_replay, out_08_replay) = exec_mars_inproc(args_q08_replay)
  assert_eq(rc_08_replay, 1)
  assert_true(out_08_replay.contains("Q14-08[cross-subject-stage-replay]"))

  // Q14-08 negative control: example moon.mod adds crypto import -> REJECT!
  let bad_ex = tmp + "/tainted_noncrypto"
  ignore(run_capture(["mkdir", "-p", bad_ex], ".", []))
  @fs.write_string_to_file(
    bad_ex + "/moon.mod",
    "name = \"selune/tainted\"\nversion = \"1.0.0\"\nimport {\n  \"hoskinson/agentic_crypto_core@0.3.0\",\n}\n",
  ) catch {
    _ => ()
  }
  let args_q08_bad : Array[String] = [
    "mars1", "check-v1-scope", "--check-noncrypto-stages", "--package", bad_ex,
    "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
    "--trusted-issuer", "coordinator:coord-v1", "--attachments-dir", att_dir,
    "--repo-root", repo_dir,
  ]
  for tr in nc_triples {
    args_q08_bad.push("--stage-receipt")
    args_q08_bad.push(tr)
  }
  let (rc_08_bad, out_08_bad) = exec_mars_inproc(args_q08_bad)
  assert_eq(rc_08_bad, 1)
  assert_true(out_08_bad.contains("Q14-08[noncrypto-imports-crypto]"))

  // Q14-10 positive: live examples/silverfire-noncrypto Stage 5 EasyCrypt spec -> PASS!
  let (rc_10_ok, out_10_ok) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-stage5-ec", "--package",
    "../../examples/silverfire-noncrypto", "--kernel-name", "adler16_step",
  ])
  if rc_10_ok != 0 {
    host_rm_rf(tmp)
    fail("Q14-10 live Stage 5 EasyCrypt spec failed: " + out_10_ok)
  }
  assert_true(out_10_ok.contains("\"ok\":true"))
  assert_true(out_10_ok.contains("\"stage5_gate_allowed\":true"))

  // Q14-10 negative control: non-crypto package WITHOUT .ec file -> blocks Stage 5 gate!
  let no_ec_dir = tmp + "/noncrypto_no_ec"
  ignore(run_capture(["mkdir", "-p", no_ec_dir], ".", []))
  @fs.write_string_to_file(
    no_ec_dir + "/moon.mod",
    "name = \"selune/noncrypto_no_ec\"\nversion = \"1.0.0\"\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    no_ec_dir + "/checksum.mbt",
    "pub fn adler16_step(s1 : Int, s2 : Int, b : Int) -> (Int, Int) { (s1, s2 + b) }\n",
  ) catch {
    _ => ()
  }
  let (rc_10_bad, out_10_bad) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-stage5-ec", "--package", no_ec_dir,
    "--kernel-name", "adler16_step",
  ])
  assert_eq(rc_10_bad, 1)
  assert_true(out_10_bad.contains("\"stage5_gate_allowed\":false"))
  assert_true(out_10_bad.contains("Q14-10[missing-easycrypt-spec]"))

  host_rm_rf(tmp)
}

///|
test "W4-01 CLI: reject joint 1-line substitution and reject unpinned disk file mismatching HEAD:spec/minimum-requirement-set.txt" {
  let tmp = match host_mkdtemp("mars-w401-freeze-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir,
    "../../toolchain.lock",
    commit_min_req_set=false,
  )
  let sub_set_path = tmp + "/one_line_min_set.txt"
  let one_line_raw = @utf8.encode("Q01-01\n")
  let one_line_sha = @ev.sha256_bytes_hex(one_line_raw)
  @fs.write_bytes_to_file(sub_set_path, one_line_raw) catch { _ => () }
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-freeze-joint-sub",
    budget="fixed-budget",
    min_requirements_sha256=one_line_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/ro_joint.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  let r1 = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-v1",
    backend="mars1",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let r1_raw = r1.to_canonical_bytes()
  let r1_env = @ev.sha256_bytes_hex(r1_raw)
  @fs.write_bytes_to_file(rcpt_dir + "/Q01-01.json", r1_raw) catch { _ => () }
  let env_tsv = tmp + "/joint_envelopes.tsv"
  @fs.write_string_to_file(env_tsv, "Q01-01\t" + r1_env + "\n") catch { _ => () }
  let plan_path = tmp + "/plan_1.txt"
  @fs.write_string_to_file(plan_path, "Q01-01\n") catch { _ => () }

  let (rc_sub, out_sub) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", sub_set_path,
    "--expected-min-set-sha256", one_line_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir, "--expected-envelopes",
    env_tsv, "--repo-root", repo_dir,
  ])
  assert_eq(rc_sub, 1)
  assert_true(out_sub.contains("Q14-02[unapproved-min-req-set-anchor]"))
  assert_true(out_sub.contains("Q14-01[min-req-set-count-mismatch]"))

  // Part B: Repo without committed HEAD:spec/minimum-requirement-set.txt -> MUST FAIL!
  let real_min_set_path = "../../spec/minimum-requirement-set.txt"
  let real_bytes = @fs.read_file_to_bytes(real_min_set_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read spec/minimum-requirement-set.txt")
    }
  }
  let (real_ids, real_sha) = @checker.parse_v1_min_requirement_set_bytes(
    real_bytes,
  ).unwrap()
  let ro_real = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-freeze-no-head-blob",
    budget="fixed-budget",
    min_requirements_sha256=real_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ro_real_bytes = ro_real.to_canonical_bytes()
  let ro_real_env = @ev.sha256_bytes_hex(ro_real_bytes)
  let ro_real_path = tmp + "/ro_real.json"
  @fs.write_bytes_to_file(ro_real_path, ro_real_bytes) catch { _ => () }
  let plan_real_sb = StringBuilder(capacity=2048)
  let tsv_real_sb = StringBuilder(capacity=8192)
  let rcpt_real_dir = tmp + "/receipts_real"
  ignore(run_capture(["mkdir", "-p", rcpt_real_dir], ".", []))
  for id in real_ids {
    plan_real_sb.write_string(id + "\n")
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=id,
      method_name="check-v1",
      backend="mars1",
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=q14_cli_wb_prov("mars1"),
    ).unwrap()
    let rb = r.to_canonical_bytes()
    @fs.write_bytes_to_file(rcpt_real_dir + "/" + id + ".json", rb) catch {
      _ => ()
    }
    tsv_real_sb.write_string(id + "\t" + @ev.sha256_bytes_hex(rb) + "\n")
  }
  let plan_real_path = tmp + "/plan_real.txt"
  let tsv_real_path = tmp + "/tsv_real.tsv"
  @fs.write_string_to_file(plan_real_path, plan_real_sb.to_string()) catch {
    _ => ()
  }
  @fs.write_string_to_file(tsv_real_path, tsv_real_sb.to_string()) catch {
    _ => ()
  }
  let (rc_nogit, out_nogit) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", real_min_set_path,
    "--expected-min-set-sha256", real_sha, "--run-open", ro_real_path,
    "--expected-run-open-envelope", ro_real_env, "--plan", plan_real_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_real_dir, "--expected-envelopes",
    tsv_real_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_nogit, 1)
  assert_true(out_nogit.contains("Q14-02[unapproved-min-req-set-anchor]"))
  assert_true(out_nogit.contains("HEAD:spec/minimum-requirement-set.txt"))

  host_rm_rf(tmp)
}

///|
test "W4-02 CLI: reject malformed --disabled-path =Q01-01, failed run-open, generic smoke receipts, and unbound Q14-14/15" {
  // 1. Malformed --disabled-path =Q01-01 and foo= -> exit 2 + Q14-05[malformed-path-mapping]
  let (rc_mal1, out_mal1) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--disabled-path", "=Q01-01",
  ])
  assert_eq(rc_mal1, 2)
  assert_true(out_mal1.contains("Q14-05[malformed-path-mapping]"))

  let (rc_mal2, out_mal2) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--disabled-path", "native-path=",
  ])
  assert_eq(rc_mal2, 2)
  assert_true(out_mal2.contains("Q14-05[malformed-path-mapping]"))

  let (rc_mal3, out_mal3) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--stubbed-path", "=Q01-01",
  ])
  assert_eq(rc_mal3, 2)
  assert_true(out_mal3.contains("Q14-05[malformed-path-mapping]"))

  let (rc_mal4, out_mal4) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--omitted-path", "=Q01-01",
  ])
  assert_eq(rc_mal4, 2)
  assert_true(out_mal4.contains("Q14-05[malformed-path-mapping]"))

  // 2. End-to-end CLI negative: failed run-open + 121 generic backend="test" empty-read smoke receipts -> REJECT!
  let tmp = match host_mkdtemp("mars-w402-freeze-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir, "../../toolchain.lock",
  )
  let min_set_path = "../../spec/minimum-requirement-set.txt"
  let min_set_bytes = @fs.read_file_to_bytes(min_set_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read spec/minimum-requirement-set.txt")
    }
  }
  let (ids, actual_sha) = @checker.parse_v1_min_requirement_set_bytes(
    min_set_bytes,
  ).unwrap()
  let failed_ro = @ev.ReceiptV2::create(
    kind=@ev.RunOpen,
    result=@ev.Failed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="RUN-OPEN-V1",
    method_name="run-open",
    backend="mars1",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    provenance={ ..q14_cli_wb_prov("mars1"), exit_code: 1 },
    run_open_binding=Some({
      target: "silverfire-v1.0.0",
      claim: "v1-freeze-failed-ro",
      budget: "fixed-budget",
      min_requirements_sha256: actual_sha,
    }),
  ).unwrap()
  let failed_ro_bytes = failed_ro.to_canonical_bytes()
  let failed_ro_env = @ev.sha256_bytes_hex(failed_ro_bytes)
  let failed_ro_path = tmp + "/failed_ro.json"
  @fs.write_bytes_to_file(failed_ro_path, failed_ro_bytes) catch { _ => () }

  let plan_sb = StringBuilder(capacity=2048)
  let tsv_sb = StringBuilder(capacity=8192)
  for id in ids {
    plan_sb.write_string(id + "\n")
    let smoke_r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count=0,
      row=id,
      method_name="smoke",
      backend="test",
      checker_digest=@ev.sha256_utf8_hex("test"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=q14_cli_wb_prov("test"),
    ).unwrap()
    let rb = smoke_r.to_canonical_bytes()
    @fs.write_bytes_to_file(rcpt_dir + "/" + id + ".json", rb) catch { _ => () }
    tsv_sb.write_string(id + "\t" + @ev.sha256_bytes_hex(rb) + "\n")
  }
  let plan_path = tmp + "/plan.txt"
  let tsv_path = tmp + "/tsv.tsv"
  @fs.write_string_to_file(plan_path, plan_sb.to_string()) catch { _ => () }
  @fs.write_string_to_file(tsv_path, tsv_sb.to_string()) catch { _ => () }

  let (rc_smoke, out_smoke) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", failed_ro_path,
    "--expected-run-open-envelope", failed_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir, "--expected-envelopes",
    tsv_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_smoke, 1)
  assert_true(out_smoke.contains("Q14-04[failed-run-open]"))
  assert_true(out_smoke.contains("Q14-04[unbound-obligation-receipt]"))
  assert_true(out_smoke.contains("\"verified_passed_count\":0"))
  host_rm_rf(tmp)
}

///|
test "W4-03 CLI: --core-dir cannot shrink below 10 mandatory core roots and missing intermediary fails closed" {
  // 1. Passing --core-dir libs/evidence on live repo MUST still check ALL 10 mandatory core modules!
  let (rc_live, out_live) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", "../..",
    "--core-dir", "libs/evidence",
  ])
  assert_eq(rc_live, 0)
  assert_true(out_live.contains("hoskinson/agentic_evidence"))
  assert_true(out_live.contains("hoskinson/agentic_mars"))
  assert_true(out_live.contains("hoskinson/silverfire_cat"))

  // 2. Temp workspace containing only libs/evidence (missing 9 mandatory core roots) MUST FAIL!
  let tmp = match host_mkdtemp("mars-w403-closure-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  ignore(run_capture(["mkdir", "-p", tmp + "/libs/evidence"], ".", []))
  @fs.write_string_to_file(
    tmp + "/libs/evidence/moon.mod",
    "name = \"hoskinson/agentic_evidence\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => ()
  }
  let (rc_shrink, out_shrink) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp,
    "--core-dir", "libs/evidence",
  ])
  assert_eq(rc_shrink, 1)
  assert_true(
    out_shrink.contains("Q14-11[unreadable-core-module]") ||
    out_shrink.contains("Q14-11[missing-required-core-root]") ||
    out_shrink.contains("Q14-11[unresolved-core-dependency]"),
  )

  // 3. Temp workspace with all 10 mandatory core roots, where libs/mars has a missing intermediary dep -> MUST FAIL with Q14-11[unresolved-core-dependency]!
  let core_mods : Array[(String, String)] = [
    ("libs/mars", "hoskinson/agentic_mars"),
    ("libs/evidence", "hoskinson/agentic_evidence"),
    ("libs/identity", "hoskinson/agentic_identity"),
    ("libs/toolchain", "hoskinson/agentic_toolchain"),
    ("libs/formal_bridge", "hoskinson/formal_bridge"),
    ("libs/coordinator", "hoskinson/selune_coordinator"),
    ("libs/cells", "hoskinson/agentic_cells"),
    ("libs/silverfire_mt", "hoskinson/silverfire_mt"),
    ("libs/silverfire_ct", "hoskinson/silverfire_ct"),
    ("libs/silverfire_cat", "hoskinson/silverfire_cat"),
  ]
  for entry in core_mods {
    let (dir, name) = entry
    ignore(run_capture(["mkdir", "-p", tmp + "/" + dir], ".", []))
    let content = if dir == "libs/mars" {
      "name = \"" + name + "\"\nversion = \"1.0.0\"\nimport {\n  \"hoskinson/missing_mid@0.1.0\",\n}\n"
    } else {
      "name = \"" + name + "\"\nversion = \"1.0.0\"\n"
    }
    @fs.write_string_to_file(tmp + "/" + dir + "/moon.mod", content) catch {
      _ => ()
    }
  }
  let (rc_mid, out_mid) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp,
  ])
  assert_eq(rc_mid, 1)
  assert_true(out_mid.contains("Q14-11[unresolved-core-dependency]"))
  assert_true(out_mid.contains("hoskinson/missing_mid"))
  host_rm_rf(tmp)
}

///|
test "W4-04 CLI: reject comment-only Stage 5 EasyCrypt contract and reject cross-subject stage replay" {
  let tmp = match host_mkdtemp("mars-w404-ec-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let bad_ec_dir = tmp + "/comment_only_ec"
  ignore(run_capture(["mkdir", "-p", bad_ec_dir + "/stage5"], ".", []))
  @fs.write_string_to_file(
    bad_ec_dir + "/moon.mod",
    "name = \"selune/comment_only_ec\"\nversion = \"1.0.0\"\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    bad_ec_dir + "/checksum.mbt",
    "pub fn adler16_step(s1 : Int, s2 : Int, b : Int) -> (Int, Int) { (s1, s2 + b) }\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    bad_ec_dir + "/stage5/bounded_checksum_spec.ec",
    "(* require import AllCore. op adler16_step = 0. module M = { proc adler16_step() = {} }. lemma adler16_step_ok : true. *)\n",
  ) catch {
    _ => ()
  }
  let (rc_ec, out_ec) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-stage5-ec", "--package", bad_ec_dir,
    "--kernel-name", "adler16_step",
  ])
  assert_eq(rc_ec, 1)
  assert_true(out_ec.contains("Q14-10[comment-only-or-empty-ec-contract]"))
  host_rm_rf(tmp)
}

///|
test "W4-02 r3 CLI: reject Q14-14 provenance.command ['moon','version'] and Q01-01 mismatched x-v1.check-subject" {
  let tmp = match host_mkdtemp("mars-w402-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let moon_pin = @ev.sha256_utf8_hex("t14-cli-pinned-moon")
  let (tree, tc_dig) = q14_cli_wb_init_pinned_git_repo(
    repo_dir, "../../toolchain.lock", moon_pin,
  )
  let (t08_mt_path, t08_web_path) = q14_cli_wb_write_t08_prereqs(
    tmp, tree, tc_dig, moon_pin,
  )
  let min_set_path = repo_dir + "/spec/minimum-requirement-set.txt"
  let raw_set = @fs.read_file_to_bytes(min_set_path) catch { _ => b"" }
  let (ids, actual_sha) = match
    @checker.parse_v1_min_requirement_set_bytes(raw_set) {
    Ok(v) => v
    Err(e) => {
      host_rm_rf(tmp)
      fail(e)
    }
  }
  assert_eq(actual_sha, @checker.V1_CANONICAL_MIN_REQ_SET_SHA256)
  assert_eq(ids.length(), 121)

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-scope-freeze",
    budget="fixed-v1-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  let plan_sb = StringBuilder(capacity=2048)
  let base_envs : Map[String, String] = Map([])
  for id in ids {
    plan_sb.write_string(id + "\n")
    let is_mt = id == "Q14-14"
    let is_mt_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_mt_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_mt_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    } else if is_mt_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_mt_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_mt_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_mt_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    let env_sha = @ev.sha256_bytes_hex(raw)
    @fs.write_bytes_to_file(rcpt_dir + "/" + id + ".json", raw) catch {
      _ => ()
    }
    base_envs[id] = env_sha
  }
  let plan_path = tmp + "/plan_121.txt"
  @fs.write_string_to_file(plan_path, plan_sb.to_string()) catch { _ => () }

  // 1. Astra reproducer 1: mutate ONLY Q14-14 provenance.command to ["moon", "version"]
  let bad_14 = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[
      {
        path: "libs/silverfire_mt/moon.mod",
        sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
      },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={ ..q14_cli_wb_prov("moon"), command: ["moon", "version"] },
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
  let bad_14_raw = bad_14.to_canonical_bytes()
  let bad_14_env = @ev.sha256_bytes_hex(bad_14_raw)
  let rcpt_dir_1 = tmp + "/receipts_bad14"
  ignore(run_capture(["cp", "-r", rcpt_dir, rcpt_dir_1], ".", []))
  @fs.write_bytes_to_file(rcpt_dir_1 + "/Q14-14.json", bad_14_raw) catch {
    _ => ()
  }
  let tsv_1 = StringBuilder(capacity=8192)
  for id in ids {
    let e = if id == "Q14-14" { bad_14_env } else { base_envs.get(id).unwrap() }
    tsv_1.write_string(id + "\t" + e + "\n")
  }
  let tsv_1_path = tmp + "/tsv_bad14.tsv"
  @fs.write_string_to_file(tsv_1_path, tsv_1.to_string()) catch { _ => () }
  let (rc_14, out_14) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir_1, "--expected-envelopes",
    tsv_1_path, "--frozen-build-receipt", t08_mt_path, "--frozen-build-receipt",
    t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_14, 1)
  assert_true(out_14.contains("Q14-14[missing-silverfire-mt-frozen-receipt]"))
  assert_true(out_14.contains("\"verified_passed_count\":120"))

  // 2. Astra reproducer 2: mutate ONLY Q01-01 x-v1.check-subject to "requirement:Q01-02"
  let bad_subj = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-v1",
    backend="mars1",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[
      {
        path: "spec/SILVERFIRE.mars",
        sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
      },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_cli_wb_prov("mars1"),
      command: ["mars1", "check", "Q01-01"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-02") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 check Q01-01") },
    ],
  ).unwrap()
  let bad_subj_raw = bad_subj.to_canonical_bytes()
  let bad_subj_env = @ev.sha256_bytes_hex(bad_subj_raw)
  let rcpt_dir_2 = tmp + "/receipts_badsubj"
  ignore(run_capture(["cp", "-r", rcpt_dir, rcpt_dir_2], ".", []))
  @fs.write_bytes_to_file(rcpt_dir_2 + "/Q01-01.json", bad_subj_raw) catch {
    _ => ()
  }
  let tsv_2 = StringBuilder(capacity=8192)
  for id in ids {
    let e = if id == "Q01-01" {
      bad_subj_env
    } else {
      base_envs.get(id).unwrap()
    }
    tsv_2.write_string(id + "\t" + e + "\n")
  }
  let tsv_2_path = tmp + "/tsv_badsubj.tsv"
  @fs.write_string_to_file(tsv_2_path, tsv_2.to_string()) catch { _ => () }
  let (rc_subj, out_subj) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir_2, "--expected-envelopes",
    tsv_2_path, "--frozen-build-receipt", t08_mt_path, "--frozen-build-receipt",
    t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_subj, 1)
  assert_true(out_subj.contains("Q14-04[unbound-obligation-receipt]"))
  assert_true(out_subj.contains("requirement:Q01-02"))
  assert_true(out_subj.contains("\"verified_passed_count\":120"))
  host_rm_rf(tmp)
}

///|
test "W4-03 r3 CLI: catch crypto import at depth 6 and depth 7 and fail closed above safety cap 64" {
  let core_mods : Array[(String, String)] = [
    ("libs/mars", "hoskinson/agentic_mars"),
    ("libs/evidence", "hoskinson/agentic_evidence"),
    ("libs/identity", "hoskinson/agentic_identity"),
    ("libs/toolchain", "hoskinson/agentic_toolchain"),
    ("libs/formal_bridge", "hoskinson/formal_bridge"),
    ("libs/coordinator", "hoskinson/selune_coordinator"),
    ("libs/cells", "hoskinson/agentic_cells"),
    ("libs/silverfire_mt", "hoskinson/silverfire_mt"),
    ("libs/silverfire_ct", "hoskinson/silverfire_ct"),
    ("libs/silverfire_cat", "hoskinson/silverfire_cat"),
  ]
  let make_clean_core_ws = fn(prefix : String) -> String {
    let tmp = match host_mkdtemp(prefix) {
      Some(p) => p
      None => abort("host_mkdtemp failed")
    }
    for entry in core_mods {
      let (dir, name) = entry
      ignore(run_capture(["mkdir", "-p", tmp + "/" + dir], ".", []))
      @fs.write_string_to_file(
        tmp + "/" + dir + "/moon.mod",
        "name = \"" + name + "\"\nversion = \"1.0.0\"\n",
      ) catch {
        _ => ()
      }
    }
    tmp
  }

  // 0. Clean 10-module core baseline -> PASS (rc == 0)
  let tmp0 = make_clean_core_ws("mars-w403-clean-")
  let (rc0, _) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp0,
  ])
  host_rm_rf(tmp0)
  assert_eq(rc0, 0)

  // 1. Depth 6: libs/mars/a/b/c/d/e/f/moon.pkg imports hoskinson/crypto_jasmin -> FAIL with Q14-11[core-crypto-edge]
  let tmp6 = make_clean_core_ws("mars-w403-d6-")
  let d6 = tmp6 + "/libs/mars/a/b/c/d/e/f"
  ignore(run_capture(["mkdir", "-p", d6], ".", []))
  @fs.write_string_to_file(
    d6 + "/moon.pkg",
    "import {\n  \"hoskinson/crypto_jasmin\",\n}\n",
  ) catch {
    _ => ()
  }
  let (rc6, out6) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp6,
  ])
  host_rm_rf(tmp6)
  assert_eq(rc6, 1)
  assert_true(out6.contains("Q14-11[core-crypto-edge]"))
  assert_true(out6.contains("hoskinson/crypto_jasmin"))

  // 2. Depth 7 (Astra reproducer): libs/mars/a/b/c/d/e/f/g/moon.pkg imports hoskinson/crypto_jasmin -> MUST FAIL with Q14-11[core-crypto-edge]
  let tmp7 = make_clean_core_ws("mars-w403-d7-")
  let d7 = tmp7 + "/libs/mars/a/b/c/d/e/f/g"
  ignore(run_capture(["mkdir", "-p", d7], ".", []))
  @fs.write_string_to_file(
    d7 + "/moon.pkg",
    "import {\n  \"hoskinson/crypto_jasmin\",\n}\n",
  ) catch {
    _ => ()
  }
  let (rc7, out7) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp7,
  ])
  host_rm_rf(tmp7)
  assert_eq(rc7, 1)
  assert_true(out7.contains("Q14-11[core-crypto-edge]"))
  assert_true(out7.contains("hoskinson/crypto_jasmin"))

  // 3. Exceeding safety recursion cap (>64): MUST fail closed with Q14-11[incomplete-package-discovery]
  let tmp66 = make_clean_core_ws("mars-w403-d66-")
  let sb_deep = StringBuilder(capacity=256)
  sb_deep.write_string(tmp66 + "/libs/mars")
  for _ in 0..<66 {
    sb_deep.write_string("/d")
  }
  let deep_dir = sb_deep.to_string()
  ignore(run_capture(["mkdir", "-p", deep_dir], ".", []))
  let (rc66, out66) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--check-core-closure", "--repo-root", tmp66,
  ])
  host_rm_rf(tmp66)
  assert_eq(rc66, 1)
  assert_true(out66.contains("Q14-11[incomplete-package-discovery]"))
}

///|
test "W4-04 r3 CLI: reject all-L1 crypto chain, Stage 5 jasmin2ec extraction-only tool, and arbitrary missing stage Evidence bytes" {
  let tmp = match host_mkdtemp("mars-w404-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let stages_dir = tmp + "/stages"
  let att_dir = tmp + "/attachments"
  ignore(
    run_capture(
      [
        "mkdir", "-p", repo_dir + "/libs/silverfire_mt", stages_dir, att_dir,
      ],
      ".",
      [],
    ),
  )
  let pack_path = "../silverfire_mt/crypto-domain-pack.json"
  let pack_bytes = @fs.read_file_to_bytes(pack_path) catch { _ => b"" }
  @fs.write_bytes_to_file(
    repo_dir + "/libs/silverfire_mt/crypto-domain-pack.json",
    pack_bytes,
  ) catch {
    _ => ()
  }
  let (init_tree, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir, "../../toolchain.lock",
  )
  ignore(init_tree)
  ignore(
    run_capture(
      ["git", "add", "libs/silverfire_mt/crypto-domain-pack.json"],
      repo_dir,
      [],
    ),
  )
  ignore(
    run_capture(
      ["git", "commit", "-q", "-m", "commit canonical crypto pack"],
      repo_dir,
      [],
    ),
  )
  let (_, tree_b, _) = run_capture(
    ["git", "rev-parse", "HEAD^{tree}"],
    repo_dir,
    [],
  )
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-W404",
    target="silverfire-v1.0.0",
    claim="v1-stages-w404",
    budget="fixed-budget",
    min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-q14-cli") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  let pack_sha = @ev.sha256_bytes_hex(pack_bytes)

  // 1. All-L1 chain -> FAIL with Q14-07[stage-level-floor-not-met]
  let l1_triples : Array[String] = []
  let mut p1 = ro.receipt_sha256()
  let mut p1_env = ro_env
  for st in @checker.v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
    let ev_dig = q14_cli_wb_write_stage_evidence(
      att_dir,
      st,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      @ev.L1,
      @ev.Passed,
    )
    let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
      stages_dir,
      att_dir,
      "l1",
      st,
      p1,
      ev_dig,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      p1_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      evidence_level=@ev.L1,
      result=@ev.Passed,
    )
    l1_triples.push(st + "=" + sp + "=" + senv)
    p1 = sdig
    p1_env = senv
  }
  let args_l1 : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    pack_path, "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--attachments-dir", att_dir, "--repo-root", repo_dir,
  ]
  for tr in l1_triples {
    args_l1.push("--stage-receipt")
    args_l1.push(tr)
  }
  let (rc_l1, out_l1) = exec_mars_inproc(args_l1)
  assert_eq(rc_l1, 1)
  assert_true(out_l1.contains("Q14-07[stage-level-floor-not-met]"))

  // 2. Stage 5 tool == jasmin2ec -> FAIL with Q14-07[stage-tool-backend-mismatch]
  let j2ec_triples : Array[String] = []
  let mut p2 = ro.receipt_sha256()
  let mut p2_env = ro_env
  for st in @checker.v1_crypto_six_stage_ids() {
    let (bk, base_tl) = q14_cli_wb_crypto_backend_tool(st)
    let tl = if st == "stage-5" { "jasmin2ec" } else { base_tl }
    let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
    let ev_dig = q14_cli_wb_write_stage_evidence(
      att_dir,
      st,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      lvl,
      res_st,
    )
    let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
      stages_dir,
      att_dir,
      "j2ec",
      st,
      p2,
      ev_dig,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      p2_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      evidence_level=lvl,
      result=res_st,
    )
    j2ec_triples.push(st + "=" + sp + "=" + senv)
    p2 = sdig
    p2_env = senv
  }
  let args_j2ec : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    pack_path, "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--attachments-dir", att_dir, "--repo-root", repo_dir,
  ]
  for tr in j2ec_triples {
    args_j2ec.push("--stage-receipt")
    args_j2ec.push(tr)
  }
  let (rc_j2ec, out_j2ec) = exec_mars_inproc(args_j2ec)
  assert_eq(rc_j2ec, 1)
  assert_true(out_j2ec.contains("Q14-07[stage-tool-backend-mismatch]"))

  // 3. Missing stage Evidence bytes (arbitrary label hash) -> FAIL with Q14-07[missing-stage-evidence-bytes]
  let noev_triples : Array[String] = []
  let mut p3 = ro.receipt_sha256()
  let mut p3_env = ro_env
  for st in @checker.v1_crypto_six_stage_ids() {
    let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
    let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
    let fake_ev = @ev.sha256_utf8_hex("unbacked-label:" + st)
    let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
      stages_dir,
      att_dir,
      "noev",
      st,
      p3,
      fake_ev,
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      p3_env,
      bk,
      tl,
      "crypto-domain-pack.json",
      evidence_level=lvl,
      result=res_st,
    )
    noev_triples.push(st + "=" + sp + "=" + senv)
    p3 = sdig
    p3_env = senv
  }
  let args_noev : Array[String] = [
    "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
    pack_path, "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--attachments-dir", att_dir, "--repo-root", repo_dir,
  ]
  for tr in noev_triples {
    args_noev.push("--stage-receipt")
    args_noev.push(tr)
  }
  let (rc_noev, out_noev) = exec_mars_inproc(args_noev)
  assert_eq(rc_noev, 1)
  assert_true(out_noev.contains("Q14-07[missing-stage-evidence-bytes]"))
  host_rm_rf(tmp)
}

///|
test "W4-02 fu CLI: reject Q01-01 cross-row command Q01-02 and Q14-14 libs/silverfire_mt/../silverfire_mt_web" {
  let tmp = match host_mkdtemp("mars-w402-fu-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let moon_pin = @ev.sha256_utf8_hex("t14-cli-pinned-moon")
  let (tree, tc_dig) = q14_cli_wb_init_pinned_git_repo(
    repo_dir, "../../toolchain.lock", moon_pin,
  )
  let (t08_mt_path, t08_web_path) = q14_cli_wb_write_t08_prereqs(
    tmp, tree, tc_dig, moon_pin,
  )
  let min_set_path = repo_dir + "/spec/minimum-requirement-set.txt"
  let raw_set = @fs.read_file_to_bytes(min_set_path) catch { _ => b"" }
  let (ids, actual_sha) = match
    @checker.parse_v1_min_requirement_set_bytes(raw_set) {
    Ok(v) => v
    Err(e) => {
      host_rm_rf(tmp)
      fail(e)
    }
  }
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-V1",
    target="silverfire-v1.0.0",
    claim="v1-scope-freeze",
    budget="fixed-v1-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  let plan_sb = StringBuilder(capacity=2048)
  let base_envs : Map[String, String] = Map([])
  for id in ids {
    plan_sb.write_string(id + "\n")
    let is_mt = id == "Q14-14"
    let is_mt_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_mt_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_mt_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    } else if is_mt_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_mt_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_mt_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_mt_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    let env_sha = @ev.sha256_bytes_hex(raw)
    @fs.write_bytes_to_file(rcpt_dir + "/" + id + ".json", raw) catch {
      _ => ()
    }
    base_envs[id] = env_sha
  }
  let plan_path = tmp + "/plan_121.txt"
  @fs.write_string_to_file(plan_path, plan_sb.to_string()) catch { _ => () }

  // Astra probe 1: Q01-01 subject intact, BOTH commands set to mars1 check Q01-02
  let bad_q01 = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q01-01",
    method_name="check-v1",
    backend="mars1",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[
      {
        path: "spec/SILVERFIRE.mars",
        sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
      },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_cli_wb_prov("mars1"),
      command: ["mars1", "check", "Q01-02"],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q01-01") },
      { key: "x-v1.check-command", value: @ev.ExtString("mars1 check Q01-02") },
    ],
  ).unwrap()
  let bad_q01_raw = bad_q01.to_canonical_bytes()
  let bad_q01_env = @ev.sha256_bytes_hex(bad_q01_raw)
  let rcpt_dir_1 = tmp + "/receipts_cross"
  ignore(run_capture(["cp", "-r", rcpt_dir, rcpt_dir_1], ".", []))
  @fs.write_bytes_to_file(rcpt_dir_1 + "/Q01-01.json", bad_q01_raw) catch {
    _ => ()
  }
  let tsv_1 = StringBuilder(capacity=8192)
  for id in ids {
    let e = if id == "Q01-01" {
      bad_q01_env
    } else {
      base_envs.get(id).unwrap()
    }
    tsv_1.write_string(id + "\t" + e + "\n")
  }
  let tsv_1_path = tmp + "/tsv_cross.tsv"
  @fs.write_string_to_file(tsv_1_path, tsv_1.to_string()) catch { _ => () }
  let (rc_cross, out_cross) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir_1, "--expected-envelopes",
    tsv_1_path, "--frozen-build-receipt", t08_mt_path, "--frozen-build-receipt",
    t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_cross, 1)
  assert_true(out_cross.contains("Q14-04[unbound-obligation-receipt]"))
  assert_true(out_cross.contains("\"verified_passed_count\":120"))

  // Astra probe 2: Q14-14 BOTH commands targeting libs/silverfire_mt/../silverfire_mt_web
  let bad_trav = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[
      {
        path: "libs/silverfire_mt/moon.mod",
        sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
      },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_cli_wb_prov("moon"),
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
  let bad_trav_raw = bad_trav.to_canonical_bytes()
  let bad_trav_env = @ev.sha256_bytes_hex(bad_trav_raw)
  let rcpt_dir_2 = tmp + "/receipts_trav"
  ignore(run_capture(["cp", "-r", rcpt_dir, rcpt_dir_2], ".", []))
  @fs.write_bytes_to_file(rcpt_dir_2 + "/Q14-14.json", bad_trav_raw) catch {
    _ => ()
  }
  let tsv_2 = StringBuilder(capacity=8192)
  for id in ids {
    let e = if id == "Q14-14" {
      bad_trav_env
    } else {
      base_envs.get(id).unwrap()
    }
    tsv_2.write_string(id + "\t" + e + "\n")
  }
  let tsv_2_path = tmp + "/tsv_trav.tsv"
  @fs.write_string_to_file(tsv_2_path, tsv_2.to_string()) catch { _ => () }
  let (rc_trav, out_trav) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir_2, "--expected-envelopes",
    tsv_2_path, "--frozen-build-receipt", t08_mt_path, "--frozen-build-receipt",
    t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_trav, 1)
  assert_true(out_trav.contains("Q14-14[missing-silverfire-mt-frozen-receipt]"))
  assert_true(out_trav.contains("\"verified_passed_count\":120"))

  // Astra W4-02 fu2 exact probe: --target-dir libs/silverfire_mt examples/silverfire-noncrypto
  let bad_tdir = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q14-14",
    method_name="frozen-build",
    backend="moon-build",
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    toolchain_digest=tc_dig,
    limits=q14_cli_wb_limits(),
    reads=[
      {
        path: "libs/silverfire_mt/moon.mod",
        sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
      },
    ],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-v1", role: @ev.BackendLane },
    provenance={
      ..q14_cli_wb_prov("moon"),
      command: [
        "moon", "build", "--frozen", "--target-dir", "libs/silverfire_mt",
        "examples/silverfire-noncrypto",
      ],
    },
    extensions=[
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:Q14-14") },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          "moon build --frozen --target-dir libs/silverfire_mt examples/silverfire-noncrypto",
        ),
      },
      { key: "x-build.package", value: @ev.ExtString("libs/silverfire_mt") },
      { key: "x-build.frozen", value: @ev.ExtBool(true) },
    ],
  ).unwrap()
  let bad_tdir_raw = bad_tdir.to_canonical_bytes()
  let bad_tdir_env = @ev.sha256_bytes_hex(bad_tdir_raw)
  let rcpt_dir_3 = tmp + "/receipts_tdir"
  ignore(run_capture(["cp", "-r", rcpt_dir, rcpt_dir_3], ".", []))
  @fs.write_bytes_to_file(rcpt_dir_3 + "/Q14-14.json", bad_tdir_raw) catch {
    _ => ()
  }
  let tsv_3 = StringBuilder(capacity=8192)
  for id in ids {
    let e = if id == "Q14-14" {
      bad_tdir_env
    } else {
      base_envs.get(id).unwrap()
    }
    tsv_3.write_string(id + "\t" + e + "\n")
  }
  let tsv_3_path = tmp + "/tsv_tdir.tsv"
  @fs.write_string_to_file(tsv_3_path, tsv_3.to_string()) catch { _ => () }
  let (rc_tdir, out_tdir) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set", min_set_path,
    "--expected-min-set-sha256", actual_sha, "--run-open", ro_path,
    "--expected-run-open-envelope", ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_dir_3, "--expected-envelopes",
    tsv_3_path, "--frozen-build-receipt", t08_mt_path, "--frozen-build-receipt",
    t08_web_path, "--repo-root", repo_dir,
  ])
  assert_eq(rc_tdir, 1)
  assert_true(out_tdir.contains("Q14-14[missing-silverfire-mt-frozen-receipt]"))
  assert_true(out_tdir.contains("\"verified_passed_count\":120"))
  host_rm_rf(tmp)
}

///|
fn q14_cli_wb_stage_method(stage_id : String, backend : String) -> String {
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
test "W4-04 fu CLI: reject Stage 5 Evidence row STAGE-EV-stage-2 and command ['easycrypt','unrelated.ec']" {
  let tmp = match host_mkdtemp("mars-w404-fu-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let stages_dir = tmp + "/stages"
  let att_dir = tmp + "/att"
  ignore(
    run_capture(
      [
        "mkdir", "-p", repo_dir + "/libs/silverfire_mt",
        repo_dir + "/proofs/jasmin/proofs", repo_dir + "/stage5", stages_dir,
        att_dir,
      ],
      ".",
      [],
    ),
  )
  let pack_rel = "libs/silverfire_mt/crypto-domain-pack.json"
  let pack_path = "../silverfire_mt/crypto-domain-pack.json"
  let pack_bytes = @fs.read_file_to_bytes(pack_path) catch { _ => b"" }
  @fs.write_bytes_to_file(repo_dir + "/" + pack_rel, pack_bytes) catch {
    _ => ()
  }
  let stage5_ec_rel = "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"
  let real_ec_bytes = @fs.read_file_to_bytes("../../" + stage5_ec_rel) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read committed Secp256k1_fp_proof.ec")
    }
  }
  @fs.write_bytes_to_file(repo_dir + "/" + stage5_ec_rel, real_ec_bytes) catch {
    _ => ()
  }
  let unrelated_ec = "lemma unrelated_subject : true. proof. trivial. qed.\n"
  @fs.write_string_to_file(
    repo_dir + "/stage5/unrelated_subject.ec",
    unrelated_ec,
  ) catch {
    _ => ()
  }
  let (tree, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir, "../../toolchain.lock",
  )
  // Commit canonical pack, real Secp256k1_fp_proof.ec, and Astra's stage5/unrelated_subject.ec cleanly
  ignore(
    run_capture(
      ["git", "add", pack_rel, stage5_ec_rel, "stage5/unrelated_subject.ec"],
      repo_dir,
      [],
    ),
  )
  ignore(
    run_capture(
      ["git", "commit", "-q", "-m", "add canonical pack and stage5 ec"],
      repo_dir,
      [],
    ),
  )
  let (_, tree_b, _) = run_capture(
    ["git", "rev-parse", "HEAD^{tree}"],
    repo_dir,
    [],
  )
  let clean_tree = trim_str(@utf8.decode_lossy(tree_b))
  ignore(tree)
  let ec_sha = @ev.sha256_bytes_hex(real_ec_bytes)
  let unrelated_ec_sha = @ev.sha256_utf8_hex(unrelated_ec)

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree=clean_tree,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-W404-FU",
    target="silverfire-v1.0.0",
    claim="v1-stages-w404-fu",
    budget="fixed-budget",
    min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-q14-cli") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_path = tmp + "/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }

  let pack_sha = @ev.sha256_bytes_hex(pack_bytes)

  let run_variant = fn(
    prefix : String,
    s5_row : String,
    s5_cmd : Array[String],
    s5_extra_reads : Array[@ev.ReadEntry],
    s5_goal : String?,
  ) -> (Int, String) {
    let triples : Array[String] = []
    let mut parent = ro.receipt_sha256()
    let mut parent_env = ro_env
    for st in @checker.v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
      let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
      let ev_row = if st == "stage-5" { s5_row } else { "STAGE-EV-" + st }
      let ev_cmd = if st == "stage-5" { s5_cmd } else { [tl, "verify", st] }
      let ev_reads : Array[@ev.ReadEntry] = [
        { path: "crypto-domain-pack.json", sha256: pack_sha },
      ]
      if st == "stage-5" {
        for er in s5_extra_reads {
          ev_reads.push(er)
        }
      }
      let ev_exts : Array[@ev.ExtensionSlot] = [
        { key: "x-pipeline.stage", value: @ev.ExtString(st) },
        {
          key: "x-stage.subject-id",
          value: @ev.ExtString("selune-crypto-mt"),
        },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
      ]
      if st == "stage-5" {
        match s5_goal {
          Some(g) =>
            ev_exts.push({
              key: "x-stage.equiv-goal",
              value: @ev.ExtString(g),
            })
          None => ()
        }
      }
      let ev_r = @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=res_st,
        evidence_level=lvl,
        tree=clean_tree,
        dirty_count=0,
        row=ev_row,
        method_name=q14_cli_wb_stage_method(st, bk),
        backend=bk,
        checker_digest=@ev.sha256_utf8_hex("mars1-cli-ev-" + prefix + "-" + st),
        toolchain_digest=tc_dig,
        limits=q14_cli_wb_limits(),
        reads=ev_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer={ id: "lane-v1", role: @ev.BackendLane },
        provenance={ ..q14_cli_wb_prov(tl), command: ev_cmd },
        extensions=ev_exts,
      ).unwrap()
      let ev_raw = ev_r.to_canonical_bytes()
      let ev_sha = @ev.sha256_bytes_hex(ev_raw)
      @fs.write_bytes_to_file(att_dir + "/" + ev_sha + ".bin", ev_raw) catch {
        _ => ()
      }
      let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
        stages_dir,
        att_dir,
        prefix,
        st,
        parent,
        ev_sha,
        clean_tree,
        tc_dig,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        parent_env,
        bk,
        tl,
        "crypto-domain-pack.json",
        evidence_level=lvl,
        result=res_st,
      )
      triples.push(st + "=" + sp + "=" + senv)
      parent = sdig
      parent_env = senv
    }
    let args : Array[String] = [
      "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
      pack_path, "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
      "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
      "backend:lane-v1", "--attachments-dir", att_dir, "--repo-root", repo_dir,
    ]
    for tr in triples {
      args.push("--stage-receipt")
      args.push(tr)
    }
    exec_mars_inproc(args)
  }

  let real_ec_rd : @ev.ReadEntry = { path: stage5_ec_rel, sha256: ec_sha }
  let unrelated_ec_rd : @ev.ReadEntry = {
    path: "stage5/unrelated_subject.ec",
    sha256: unrelated_ec_sha,
  }

  // Positive baseline passes on real committed Secp256k1_fp_proof.ec + sfj_k1_fp_mul_spec
  let (rc_ok, out_ok) = run_variant(
    "ok",
    "STAGE-EV-stage-5",
    ["easycrypt", stage5_ec_rel],
    [real_ec_rd],
    Some("sfj_k1_fp_mul_spec"),
  )
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))

  // Astra probe 1: Stage 5 Evidence row changed to STAGE-EV-stage-2
  let (rc_row, out_row) = run_variant(
    "badrow",
    "STAGE-EV-stage-2",
    ["easycrypt", stage5_ec_rel],
    [real_ec_rd],
    Some("sfj_k1_fp_mul_spec"),
  )
  assert_eq(rc_row, 1)
  assert_true(out_row.contains("Q14-07[stage-evidence-row-mismatch]"))

  // Astra probe 2: Stage 5 Evidence command ["easycrypt", "unrelated.ec"] with sole read crypto-domain-pack.json
  let (rc_inp, out_inp) = run_variant(
    "badinp",
    "STAGE-EV-stage-5",
    ["easycrypt", "unrelated.ec"],
    [],
    Some("sfj_k1_fp_mul_spec"),
  )
  assert_eq(rc_inp, 1)
  assert_true(out_inp.contains("Q14-07[stage-evidence-input-mismatch]"))

  // Astra W4-04 fu2 EXACT probe: committed stage5/unrelated_subject.ec with valid digest in reads
  let (rc_unrel, out_unrel) = run_variant(
    "unrel",
    "STAGE-EV-stage-5",
    ["easycrypt", "stage5/unrelated_subject.ec"],
    [unrelated_ec_rd],
    Some("sfj_k1_fp_mul_spec"),
  )
  assert_eq(rc_unrel, 1)
  assert_true(out_unrel.contains("Q14-07[stage-evidence-input-mismatch]"))

  // Missing x-stage.equiv-goal on Stage 5 Evidence -> rejected
  let (rc_nogoal, out_nogoal) = run_variant(
    "nogoal",
    "STAGE-EV-stage-5",
    ["easycrypt", stage5_ec_rel],
    [real_ec_rd],
    None,
  )
  assert_eq(rc_nogoal, 1)
  assert_true(out_nogoal.contains("Q14-07[stage-evidence-input-mismatch]"))
  host_rm_rf(tmp)
}

///|
test "W4-04 fu3 CLI: reject uncommitted replacement --pack and git repo missing committed crypto-domain-pack.json" {
  let tmp = match host_mkdtemp("mars-w404-fu3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let repo_missing = tmp + "/repo-missing"
  let stages_dir = tmp + "/stages"
  let att_dir = tmp + "/att"
  ignore(
    run_capture(
      [
        "mkdir", "-p", repo_dir + "/libs/silverfire_mt",
        repo_dir + "/proofs/jasmin/proofs", repo_dir + "/stage5",
        repo_missing + "/proofs/jasmin/proofs", stages_dir, att_dir,
      ],
      ".",
      [],
    ),
  )
  let pack_rel = "libs/silverfire_mt/crypto-domain-pack.json"
  let stage5_ec_rel = "proofs/jasmin/proofs/Secp256k1_fp_proof.ec"
  let canonical_pack_bytes = @fs.read_file_to_bytes("../silverfire_mt/crypto-domain-pack.json") catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read canonical crypto-domain-pack.json")
    }
  }
  let real_ec_bytes = @fs.read_file_to_bytes("../../" + stage5_ec_rel) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read committed Secp256k1_fp_proof.ec")
    }
  }
  let unrelated_ec = "lemma unrelated_subject : 1 = 1. proof. trivial. qed.\n"
  @fs.write_bytes_to_file(repo_dir + "/" + pack_rel, canonical_pack_bytes) catch {
    _ => ()
  }
  @fs.write_bytes_to_file(repo_dir + "/" + stage5_ec_rel, real_ec_bytes) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    repo_dir + "/stage5/unrelated_subject.ec",
    unrelated_ec,
  ) catch {
    _ => ()
  }
  let (_, tc_dig) = q14_cli_wb_init_clean_git_repo(
    repo_dir, "../../toolchain.lock",
  )
  ignore(
    run_capture(
      ["git", "add", pack_rel, stage5_ec_rel, "stage5/unrelated_subject.ec"],
      repo_dir,
      [],
    ),
  )
  ignore(
    run_capture(
      ["git", "commit", "-q", "-m", "commit canonical pack and stage5 files"],
      repo_dir,
      [],
    ),
  )
  let (_, tree_b, _) = run_capture(
    ["git", "rev-parse", "HEAD^{tree}"],
    repo_dir,
    [],
  )
  let clean_tree = trim_str(@utf8.decode_lossy(tree_b))

  let real_ec_sha = @ev.sha256_bytes_hex(real_ec_bytes)
  let unrelated_ec_sha = @ev.sha256_utf8_hex(unrelated_ec)

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")

  let build_and_run = fn(
    prefix : String,
    target_repo : String,
    target_tree : String,
    target_tc : String,
    pack_file : String,
    pack_raw : Bytes,
    s5_rel : String,
    s5_sha : String,
    s5_goal : String,
  ) -> (Int, String) {
    let ro = @ev.issue_run_open_receipt(
      issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
      registry=issuers,
      tree=target_tree,
      toolchain_digest=target_tc,
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      row="RUN-OPEN-W404-FU3-" + prefix,
      target="silverfire-v1.0.0",
      claim="v1-stages-w404-fu3-" + prefix,
      budget="fixed-budget",
      min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
      limits=q14_cli_wb_limits(),
      provenance=q14_cli_wb_prov("mars1"),
      extensions=[
        { key: "x-pipeline.run-id", value: @ev.ExtString("run-q14-cli") },
        { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
      ],
    ).unwrap()
    let ro_bytes = ro.to_canonical_bytes()
    let ro_env = @ev.sha256_bytes_hex(ro_bytes)
    let ro_path = tmp + "/run_open_" + prefix + ".json"
    @fs.write_bytes_to_file(ro_path, ro_bytes) catch { _ => () }
    let pack_sha = @ev.sha256_bytes_hex(pack_raw)
    let triples : Array[String] = []
    let mut parent = ro.receipt_sha256()
    let mut parent_env = ro_env
    for st in @checker.v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
      let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
      let ev_cmd = if st == "stage-5" {
        ["easycrypt", s5_rel]
      } else {
        [tl, "verify", st]
      }
      let ev_reads : Array[@ev.ReadEntry] = [
        { path: "crypto-domain-pack.json", sha256: pack_sha },
      ]
      if st == "stage-5" {
        ev_reads.push({ path: s5_rel, sha256: s5_sha })
      }
      let ev_exts : Array[@ev.ExtensionSlot] = [
        { key: "x-pipeline.stage", value: @ev.ExtString(st) },
        {
          key: "x-stage.subject-id",
          value: @ev.ExtString("selune-crypto-mt"),
        },
        { key: "x-stage.subject-sha256", value: @ev.ExtString(pack_sha) },
        { key: "x-stage.run-open-envelope", value: @ev.ExtString(ro_env) },
      ]
      if st == "stage-5" {
        ev_exts.push({
          key: "x-stage.equiv-goal",
          value: @ev.ExtString(s5_goal),
        })
      }
      let ev_rec = @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=res_st,
        evidence_level=lvl,
        tree=target_tree,
        dirty_count=0,
        row="STAGE-EV-" + st,
        method_name=q14_cli_wb_stage_method(st, bk),
        backend=bk,
        checker_digest=@ev.sha256_utf8_hex("stage-ev-w404-fu3-" + prefix + "-" + st),
        toolchain_digest=target_tc,
        limits=q14_cli_wb_limits(),
        reads=ev_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer={ id: "lane-v1", role: @ev.BackendLane },
        provenance={ ..q14_cli_wb_prov(tl), command: ev_cmd },
        extensions=ev_exts,
      ).unwrap()
      let ev_raw = ev_rec.to_canonical_bytes()
      let ev_sha = @ev.sha256_bytes_hex(ev_raw)
      @fs.write_bytes_to_file(att_dir + "/" + ev_sha + ".json", ev_raw) catch {
        _ => ()
      }
      let (sp, senv, sdig) = q14_cli_wb_write_stage_gate(
        stages_dir,
        att_dir,
        prefix,
        st,
        parent,
        ev_sha,
        target_tree,
        target_tc,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        parent_env,
        bk,
        tl,
        "crypto-domain-pack.json",
        evidence_level=lvl,
        result=res_st,
      )
      triples.push(st + "=" + sp + "=" + senv)
      parent = sdig
      parent_env = senv
    }
    let args : Array[String] = [
      "mars1", "check-v1-scope", "--check-crypto-pack-stages", "--pack",
      pack_file, "--run-open", ro_path, "--expected-run-open-envelope", ro_env,
      "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
      "backend:lane-v1", "--attachments-dir", att_dir, "--repo-root", target_repo,
    ]
    for tr in triples {
      args.push("--stage-receipt")
      args.push(tr)
    }
    exec_mars_inproc(args)
  }

  // 1. Positive baseline: canonical committed pack passes (rc=0)
  let (rc_pos, out_pos) = build_and_run(
    "pos",
    repo_dir,
    clean_tree,
    tc_dig,
    repo_dir + "/" + pack_rel,
    canonical_pack_bytes,
    stage5_ec_rel,
    real_ec_sha,
    "sfj_k1_fp_mul_spec",
  )
  assert_eq(rc_pos, 0)
  assert_true(out_pos.contains("\"ok\":true"))

  // 2. Astra W4-04 fu2 reproduction: uncommitted replacement --pack outside git tree
  // changing ONLY Stage 5 contract_path, contract_sha256, and expected_goal to stage5/unrelated_subject.ec
  let canonical_pack_json = @utf8.decode_lossy(canonical_pack_bytes)
  let replacement_pack_json = canonical_pack_json
    .replace(old=stage5_ec_rel, new="stage5/unrelated_subject.ec")
    .replace(old=real_ec_sha, new=unrelated_ec_sha)
    .replace(old="sfj_k1_fp_mul_spec", new="unrelated_subject")
  assert_true(replacement_pack_json != canonical_pack_json)
  let replacement_pack_bytes = @utf8.encode(replacement_pack_json)
  let replacement_pack_path = tmp + "/replacement-crypto-domain-pack.json"
  @fs.write_bytes_to_file(replacement_pack_path, replacement_pack_bytes) catch {
    _ => ()
  }
  let (rc_repl, out_repl) = build_and_run(
    "repl",
    repo_dir,
    clean_tree,
    tc_dig,
    replacement_pack_path,
    replacement_pack_bytes,
    "stage5/unrelated_subject.ec",
    unrelated_ec_sha,
    "unrelated_subject",
  )
  assert_eq(rc_repl, 1)
  assert_true(out_repl.contains("Q14-07[pack-git-tree-mismatch]"))
  assert_true(out_repl.contains("\"declared_stages\":[]"))
  assert_true(out_repl.contains("\"verified_stages\":[]"))

  // 3. Clean temp git repo missing libs/silverfire_mt/crypto-domain-pack.json -> fail closed
  @fs.write_bytes_to_file(repo_missing + "/" + stage5_ec_rel, real_ec_bytes) catch {
    _ => ()
  }
  let (_, tc_missing) = q14_cli_wb_init_clean_git_repo(
    repo_missing, "../../toolchain.lock",
  )
  ignore(run_capture(["git", "add", stage5_ec_rel], repo_missing, []))
  ignore(
    run_capture(
      ["git", "commit", "-q", "-m", "commit stage5 ec without pack"],
      repo_missing,
      [],
    ),
  )
  let (_, tree_mb, _) = run_capture(
    ["git", "rev-parse", "HEAD^{tree}"],
    repo_missing,
    [],
  )
  let missing_tree = trim_str(@utf8.decode_lossy(tree_mb))
  let (rc_miss, out_miss) = build_and_run(
    "miss",
    repo_missing,
    missing_tree,
    tc_missing,
    "../silverfire_mt/crypto-domain-pack.json",
    canonical_pack_bytes,
    stage5_ec_rel,
    real_ec_sha,
    "sfj_k1_fp_mul_spec",
  )
  assert_eq(rc_miss, 1)
  assert_true(out_miss.contains("Q14-07[pack-git-tree-missing]"))
  assert_true(out_miss.contains("\"declared_stages\":[]"))
  assert_true(out_miss.contains("\"verified_stages\":[]"))
  host_rm_rf(tmp)
}

///|
test "SF90-06: MARS Q11/Q14/Q16/T08 ToolchainDigest matches Q05 doctor resolver for core-only and multi-lock + rejects mutated lane" {
  let tmp_a = match host_mkdtemp("sf90-06-mars-a-") {
    Some(d) => d
    None => fail("mkdtemp a failed")
  }
  let tmp_b = match host_mkdtemp("sf90-06-mars-b-") {
    Some(d) => d
    None => {
      host_rm_rf(tmp_a)
      fail("mkdtemp b failed")
    }
  }
  let z3_sha = "22c543de90fc2b0b46f41677bd06e1c1404ea3ba844b3e8c3f4c18eecd5434c9"
  let core_only_toml = "[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"" +
    z3_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"NEEDS-RUN\"\n"
  let lock_a = tmp_a + "/toolchain.lock"
  let lock_b = tmp_b + "/toolchain.lock"
  @fs.write_string_to_file(lock_a, core_only_toml) catch {
    _ => fail("write lock_a")
  }
  @fs.write_string_to_file(lock_b, core_only_toml) catch {
    _ => fail("write lock_b")
  }
  // 1. Core-only: Q05 doctor resolver == T08 == Q14 == Q11 across two different scratch dirs!
  let doc_a = try! @tc.load_and_resolve_lock_set(host_realpath(lock_a), [])
  let doc_b = try! @tc.load_and_resolve_lock_set(host_realpath(lock_b), [])
  let t08_a = match t08_compute_toolchain_digest(lock_a) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let q14_a = match q14_cli_resolve_toolchain_digest(lock_a, tmp_a) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let q14_b = match q14_cli_resolve_toolchain_digest(lock_b, tmp_b) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let (_, q11_a) = match
    q11_cli_measure_tool_digests(
      tmp_a,
      "1111111111111111111111111111111111111111",
      toolchain_lock_opt=lock_a,
    ) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(doc_a.toolchain_digest, doc_b.toolchain_digest)
  assert_eq(doc_a.toolchain_digest, t08_a)
  assert_eq(doc_a.toolchain_digest, q14_a)
  assert_eq(doc_a.toolchain_digest, q14_b)
  assert_eq(doc_a.toolchain_digest, q11_a)
  // Must NOT equal raw file hash!
  let raw_dig = "tc:sha256:" + @ev.sha256_utf8_hex(core_only_toml)
  assert_true(doc_a.toolchain_digest != raw_dig)

  // 2. Multi-lock: core + lanes/ec.lock agrees across doctor, T08, Q14, Q11; lane mutation fails closed!
  ignore(run_capture(["mkdir", "-p", tmp_a + "/lanes"], ".", []))
  ignore(run_capture(["mkdir", "-p", tmp_b + "/lanes"], ".", []))
  let lane_toml = "[lane]\nname = \"ec\"\nreferenced_tools = [\"z3\"]\n"
  let lane_sha = @ev.sha256_utf8_hex(lane_toml)
  let lane_a = tmp_a + "/lanes/ec.lock"
  let lane_b = tmp_b + "/lanes/ec.lock"
  @fs.write_string_to_file(lane_a, lane_toml) catch { _ => fail("write lane_a") }
  @fs.write_string_to_file(lane_b, lane_toml) catch { _ => fail("write lane_b") }
  let multi_toml = core_only_toml +
    "\n[lane_bindings.ec]\npath = \"lanes/ec.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n"
  @fs.write_string_to_file(lock_a, multi_toml) catch {
    _ => fail("write multi lock_a")
  }
  @fs.write_string_to_file(lock_b, multi_toml) catch {
    _ => fail("write multi lock_b")
  }
  let mdoc_a = try! @tc.load_and_resolve_lock_set(
    host_realpath(lock_a),
    [host_realpath(lane_a)],
  )
  let mq14_a = match
    q14_cli_resolve_toolchain_digest(lock_a, tmp_a, lane_locks=[lane_a]) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let mq14_b = match
    q14_cli_resolve_toolchain_digest(lock_b, tmp_b, lane_locks=[lane_b]) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let (_, mq11_a) = match
    q11_cli_measure_tool_digests(
      tmp_a,
      "1111111111111111111111111111111111111111",
      toolchain_lock_opt=lock_a,
      lane_locks=[lane_a],
    ) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(mdoc_a.toolchain_digest, mq14_a)
  assert_eq(mdoc_a.toolchain_digest, mq14_b)
  assert_eq(mdoc_a.toolchain_digest, mq11_a)
  assert_true(mq14_a != q14_a)

  // Mutate 1 byte in lane_a -> Q14 / T08 / Q11 MUST reject!
  @fs.write_string_to_file(lane_a, lane_toml + "\n") catch {
    _ => fail("mutate lane_a")
  }
  assert_true(
    q14_cli_resolve_toolchain_digest(lock_a, tmp_a, lane_locks=[lane_a])
    is Err(_),
  )
  assert_true(
    q11_cli_measure_tool_digests(
      tmp_a,
      "1111111111111111111111111111111111111111",
      toolchain_lock_opt=lock_a,
      lane_locks=[lane_a],
    )
    is Err(_),
  )
  host_rm_rf(tmp_a)
  host_rm_rf(tmp_b)
}

///|
test "SF90-01 CLI: --check-crypto-pack-stages and --check-noncrypto-stages reject stopped stage-4a and mixed stage-3 run-id with zero downstream stages credited" {
  let tmp = "/dev/shm/mars1_sf90_01_cli_test"
  let scratch = "/dev/shm/mars1_sf90_01_cli_scratch"
  host_rm_rf(tmp)
  host_rm_rf(scratch)
  ignore(
    run_capture(
      [
        "mkdir", "-p", tmp + "/libs/silverfire_mt/proofs", tmp + "/examples/sf90_01_nc",
        scratch + "/att", scratch + "/out",
      ],
      ".",
      [],
    ),
  )
  let ec_rel = "libs/silverfire_mt/proofs/sf90_01_cli.ec"
  let ec_str = "require import AllCore.\nlemma sf90_01_cli_goal (x y : int) : x + y = y + x.\nproof. smt(). qed.\n"
  let ec_sha = @ev.sha256_utf8_hex(ec_str)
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
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "libs/silverfire_mt/proofs/sf90_01_cli.ec", "contract_sha256": "__EC_SHA__", "expected_goal": "sf90_01_cli_goal" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix.replace_all(old="__EC_SHA__", new=ec_sha)
  let pack_sha = @checker.compute_v1_crypto_pack_subject_digest(pack_json)
  let nc_mod = "name = \"hoskinson/sf90_01_nc\"\nversion = \"0.1.0\"\n"
  let nc_pkg = "proof_enabled = true\n"
  let (_, tc_dig) = q14_cli_wb_init_clean_git_repo(tmp, "../../toolchain.lock")
  @fs.write_string_to_file(
    tmp + "/libs/silverfire_mt/crypto-domain-pack.json",
    pack_json,
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(tmp + "/" + ec_rel, ec_str) catch {
    _ => ()
  }
  @fs.write_string_to_file(tmp + "/examples/sf90_01_nc/moon.mod", nc_mod) catch {
    _ => ()
  }
  @fs.write_string_to_file(tmp + "/examples/sf90_01_nc/moon.pkg", nc_pkg) catch {
    _ => ()
  }
  ignore(
    run_capture(
      [
        "git", "add", "libs/silverfire_mt/crypto-domain-pack.json", ec_rel, "examples/sf90_01_nc/moon.mod",
        "examples/sf90_01_nc/moon.pkg",
      ],
      tmp,
      [],
    ),
  )
  ignore(run_capture(["git", "commit", "-q", "-m", "add sf90-01 fixtures"], tmp, []))
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-SF90-01",
    target="silverfire-v1.0.0",
    claim="sf90-01-cli",
    budget="fixed-budget",
    min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-01-cli") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_dig = ro.receipt_sha256()
  let ro_path = scratch + "/out/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch {
    _ => ()
  }
  let att_dir = scratch + "/att"

  fn run_crypto_case(
    prefix : String,
    stop_4a : Bool,
    bad_run_s3 : Bool,
  ) -> (Int, String) {
    let args : Array[String] = [
      "mars1",
      "check-v1-scope",
      "--repo-root",
      tmp,
      "--toolchain-lock",
      tmp + "/toolchain.lock",
      "--check-crypto-pack-stages",
      "--pack",
      tmp + "/libs/silverfire_mt/crypto-domain-pack.json",
      "--run-open",
      ro_path,
      "--expected-run-open-envelope",
      ro_env,
      "--attachments-dir",
      att_dir,
      "--trusted-issuer",
      "coordinator:coord-v1",
      "--trusted-issuer",
      "backend:lane-v1",
    ]
    let mut prev_dig = ro_dig
    let mut prev_env = ro_env
    for st in @checker.v1_crypto_six_stage_ids() {
      let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
      let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
      let extra_rds : Array[@ev.ReadEntry] = if st == "stage-5" {
        [{ path: ec_rel, sha256: ec_sha }]
      } else {
        []
      }
      let cmd = if st == "stage-5" {
        ["easycrypt", "check", ec_rel]
      } else {
        [tl, "verify", st]
      }
      let eq_goal : String? = if st == "stage-5" {
        Some("sf90_01_cli_goal")
      } else {
        None
      }
      let ev_env = q14_cli_wb_write_stage_evidence(
        att_dir,
        st,
        tree,
        tc_dig,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        bk,
        tl,
        "libs/silverfire_mt/crypto-domain-pack.json",
        lvl,
        res_st,
        extra_reads=extra_rds,
        command=cmd,
        equiv_goal=eq_goal,
      )
      let (g_path, g_env, g_dig) = q14_cli_wb_write_stage_gate(
        scratch + "/out",
        att_dir,
        prefix,
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        prev_env,
        bk,
        tl,
        "libs/silverfire_mt/crypto-domain-pack.json",
        evidence_level=lvl,
        result=res_st,
        run_id=if bad_run_s3 && st == "stage-3" {
          "run-sf90-01-foreign"
        } else {
          "run-sf90-01-cli"
        },
        advancing=!(stop_4a && st == "stage-4a"),
        applied_stop_reason=if stop_4a && st == "stage-4a" {
          Some("budget")
        } else {
          None
        },
        holding_triggers=if stop_4a && st == "stage-4a" {
          Some(["budget"])
        } else {
          None
        },
        unsatisfied_rows=if stop_4a && st == "stage-4a" { ["R1"] } else { [] },
      )
      args.push("--stage-receipt")
      args.push(st + "=" + g_path + "=" + g_env)
      prev_dig = g_dig
      prev_env = g_env
    }
    exec_mars_inproc(args)
  }

  let (rc_c_ok, out_c_ok) = run_crypto_case("c_ok", false, false)
  if rc_c_ok != 0 {
    fail("SF90-01 CLI rc_c_ok=" + rc_c_ok.to_string() + " out=" + out_c_ok)
  }
  assert_true(out_c_ok.contains("\"stage-6\""))

  let (rc_c_stop, out_c_stop) = run_crypto_case("c_stop", true, false)
  assert_true(rc_c_stop != 0)
  assert_true(
    out_c_stop.contains("\"verified_stages\":[\"stage-1\",\"stage-2\",\"stage-3\"]"),
  )

  let (rc_c_mix, out_c_mix) = run_crypto_case("c_mix", false, true)
  assert_true(rc_c_mix != 0)
  assert_true(out_c_mix.contains("\"verified_stages\":[\"stage-1\",\"stage-2\"]"))

  // Non-crypto CLI path
  let nc_node : @checker.V1ModuleGraphNode = {
    rel_dir: "examples/sf90_01_nc",
    module_name: "hoskinson/sf90_01_nc",
    moon_mod_content: nc_mod,
    moon_work_content: "",
    moon_pkg_contents: [nc_pkg],
  }
  let nc_subj_sha = @checker.compute_v1_noncrypto_subject_digest(nc_node)

  fn run_nc_case(
    prefix : String,
    stop_4a : Bool,
    bad_run_s3 : Bool,
  ) -> (Int, String) {
    let args : Array[String] = [
      "mars1",
      "check-v1-scope",
      "--repo-root",
      tmp,
      "--toolchain-lock",
      tmp + "/toolchain.lock",
      "--check-noncrypto-stages",
      "--package",
      tmp + "/examples/sf90_01_nc",
      "--run-open",
      ro_path,
      "--expected-run-open-envelope",
      ro_env,
      "--attachments-dir",
      att_dir,
      "--trusted-issuer",
      "coordinator:coord-v1",
      "--trusted-issuer",
      "backend:lane-v1",
    ]
    let mut prev_dig = ro_dig
    let mut prev_env = ro_env
    for st in ["stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b"] {
      let (bk, tl) = q14_cli_wb_noncrypto_backend_tool(st)
      let (lvl, res_st) = q14_cli_wb_noncrypto_stage_floor(st)
      let ev_env = q14_cli_wb_write_stage_evidence(
        att_dir,
        st,
        tree,
        tc_dig,
        "hoskinson/sf90_01_nc",
        nc_subj_sha,
        ro_env,
        bk,
        tl,
        "subject-manifest",
        lvl,
        res_st,
        command=[tl, "verify", "hoskinson/sf90_01_nc"],
      )
      let (g_path, g_env, g_dig) = q14_cli_wb_write_stage_gate(
        scratch + "/out",
        att_dir,
        prefix,
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        "hoskinson/sf90_01_nc",
        nc_subj_sha,
        ro_env,
        prev_env,
        bk,
        tl,
        "subject-manifest",
        evidence_level=lvl,
        result=res_st,
        run_id=if bad_run_s3 && st == "stage-3" {
          "run-sf90-01-foreign"
        } else {
          "run-sf90-01-cli"
        },
        advancing=!(stop_4a && st == "stage-4a"),
        applied_stop_reason=if stop_4a && st == "stage-4a" {
          Some("budget")
        } else {
          None
        },
        holding_triggers=if stop_4a && st == "stage-4a" {
          Some(["budget"])
        } else {
          None
        },
        unsatisfied_rows=if stop_4a && st == "stage-4a" { ["R1"] } else { [] },
      )
      args.push("--stage-receipt")
      args.push(st + "=" + g_path + "=" + g_env)
      prev_dig = g_dig
      prev_env = g_env
    }
    exec_mars_inproc(args)
  }

  let (rc_nc_ok, out_nc_ok) = run_nc_case("nc_ok", false, false)
  if rc_nc_ok != 0 {
    fail("SF90-01 CLI rc_nc_ok=" + rc_nc_ok.to_string() + " out=" + out_nc_ok)
  }
  assert_true(out_nc_ok.contains("\"stage-4b\""))

  let (rc_nc_stop, out_nc_stop) = run_nc_case("nc_stop", true, false)
  assert_true(rc_nc_stop != 0)
  assert_true(
    out_nc_stop.contains("\"verified_stages\":[\"stage-1\",\"stage-2\",\"stage-3\"]"),
  )

  let (rc_nc_mix, out_nc_mix) = run_nc_case("nc_mix", false, true)
  assert_true(rc_nc_mix != 0)
  assert_true(out_nc_mix.contains("\"verified_stages\":[\"stage-1\",\"stage-2\"]"))
  host_rm_rf(tmp)
  host_rm_rf(scratch)
}

///|
test "SF90-02 CLI: --check-crypto-pack-stages rejects inconclusive sibling (timeout/unknown/unsupported/cancelled self & envelope digest), overstated level, and missing sibling bytes" {
  let tmp = "/dev/shm/mars1_sf90_02_cli_test"
  let scratch = "/dev/shm/mars1_sf90_02_cli_scratch"
  host_rm_rf(tmp)
  host_rm_rf(scratch)
  ignore(
    run_capture(
      [
        "mkdir", "-p", tmp + "/libs/silverfire_mt/proofs", scratch + "/att",
        scratch + "/out",
      ],
      ".",
      [],
    ),
  )
  let ec_rel = "libs/silverfire_mt/proofs/sf90_02_cli.ec"
  let ec_str = "require import AllCore.\nlemma sf90_02_cli_goal (x y : int) : x + y = y + x.\nproof. smt(). qed.\n"
  let ec_sha = @ev.sha256_utf8_hex(ec_str)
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
    #|    { "stage_id": "stage-5", "gate_id": "CAG-MT-05", "backend": "easycrypt", "lattice_floor": "L2", "parent_stage": "stage-4b", "required": true, "contract_path": "libs/silverfire_mt/proofs/sf90_02_cli.ec", "contract_sha256": "__EC_SHA__", "expected_goal": "sf90_02_cli_goal" },
    #|    { "stage_id": "stage-6", "gate_id": "CAG-MT-06", "backend": "benchmark", "lattice_floor": "L0", "parent_stage": "stage-5", "required": true }
    #|  ]
    #|}
  let pack_json = pack_prefix.replace_all(old="__EC_SHA__", new=ec_sha)
  let pack_sha = @checker.compute_v1_crypto_pack_subject_digest(pack_json)
  let (_, tc_dig) = q14_cli_wb_init_clean_git_repo(tmp, "../../toolchain.lock")
  @fs.write_string_to_file(
    tmp + "/libs/silverfire_mt/crypto-domain-pack.json",
    pack_json,
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(tmp + "/" + ec_rel, ec_str) catch {
    _ => ()
  }
  ignore(
    run_capture(
      ["git", "add", "libs/silverfire_mt/crypto-domain-pack.json", ec_rel],
      tmp,
      [],
    ),
  )
  ignore(
    run_capture(["git", "commit", "-q", "-m", "add sf90-02 cli fixtures"], tmp, []),
  )
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")
  let ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree~,
    toolchain_digest=tc_dig,
    checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
    row="RUN-OPEN-SF90-02",
    target="silverfire-v1.0.0",
    claim="sf90-02-cli",
    budget="fixed-budget",
    min_requirements_sha256=@checker.V1_CANONICAL_MIN_REQ_SET_SHA256,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
    extensions=[
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-02-cli") },
      { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
    ],
  ).unwrap()
  let ro_bytes = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_bytes)
  let ro_dig = ro.receipt_sha256()
  let ro_path = scratch + "/out/run_open.json"
  @fs.write_bytes_to_file(ro_path, ro_bytes) catch {
    _ => ()
  }
  let att_dir = scratch + "/att"

  fn write_sib(
    tag : String,
    st_val : @ev.EvidenceStatus,
    lvl : @ev.EvidenceLevel,
    exit_code : Int,
  ) -> (String, String) {
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=st_val,
      evidence_level=lvl,
      tree~,
      dirty_count=0,
      row="STAGE-EV-stage-1-sib-" + tag,
      method_name="differential-test",
      backend="differential-test",
      checker_digest=@ev.sha256_utf8_hex("sib-cli-" + tag),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads=[
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance={
        ..q14_cli_wb_prov("differential-test"),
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
    let env_h = @ev.sha256_bytes_hex(raw)
    @fs.write_bytes_to_file(att_dir + "/" + env_h + ".bin", raw) catch {
      _ => ()
    }
    (r.receipt_sha256(), env_h)
  }

  fn run_cli_case(
    tag : String,
    extra_digs : Array[String],
    extra_pairs : Array[String],
  ) -> (Int, String) {
    let args : Array[String] = [
      "mars1",
      "check-v1-scope",
      "--repo-root",
      tmp,
      "--toolchain-lock",
      tmp + "/toolchain.lock",
      "--check-crypto-pack-stages",
      "--pack",
      tmp + "/libs/silverfire_mt/crypto-domain-pack.json",
      "--run-open",
      ro_path,
      "--expected-run-open-envelope",
      ro_env,
      "--attachments-dir",
      att_dir,
      "--trusted-issuer",
      "coordinator:coord-v1",
      "--trusted-issuer",
      "backend:lane-v1",
    ]
    let ev1_env = q14_cli_wb_write_stage_evidence(
      att_dir,
      "stage-1",
      tree,
      tc_dig,
      "selune-crypto-mt",
      pack_sha,
      ro_env,
      "differential-test",
      "differential-test",
      "libs/silverfire_mt/crypto-domain-pack.json",
      @ev.L1,
      @ev.Passed,
      command=["differential-test", "verify", "stage-1", "--cli=" + tag],
    )
    let ev1_raw = @fs.read_file_to_bytes(att_dir + "/" + ev1_env + ".bin") catch {
      _ => b""
    }
    let ev1_self = @ev.parse_receipt_v2_bytes(ev1_raw).unwrap().receipt_sha256()
    let appr : @ev.AuditApprovalRecord = {
      approval_id: "sf90-02-cli-appr-" + tag,
      subject: "STAGE-stage-1",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "auditor-v1",
      round: 1,
      report_sha256: @ev.sha256_utf8_hex("rep-" + tag),
    }
    let appr_bytes = appr.to_canonical_bytes()
    let appr_sha = appr.digest_sha256()
    let replay_bytes = @utf8.encode("replay-cli-" + tag)
    let replay_sha = @ev.sha256_bytes_hex(replay_bytes)
    @fs.write_bytes_to_file(att_dir + "/" + appr_sha + ".bin", appr_bytes) catch {
      _ => ()
    }
    @fs.write_bytes_to_file(att_dir + "/" + replay_sha + ".bin", replay_bytes) catch {
      _ => ()
    }
    let gb_digs : Array[String] = [ev1_self]
    for d in extra_digs {
      gb_digs.push(d)
    }
    let env_pairs : Array[String] = [ev1_self + "=" + ev1_env]
    for p in extra_pairs {
      env_pairs.push(p)
    }
    let g1 = @ev.ReceiptV2::create(
      kind=@ev.Gate,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row="STAGE-stage-1",
      method_name="pipeline-stage-gate",
      backend="master-coordinator",
      checker_digest=@ev.sha256_utf8_hex("mars1-cli"),
      toolchain_digest=tc_dig,
      limits=q14_cli_wb_limits(),
      reads=[
        { path: "libs/silverfire_mt/crypto-domain-pack.json", sha256: pack_sha },
      ],
      attachments=[
        {
          name: "audit_approval",
          media_type: "application/json",
          sha256: appr_sha,
          byte_length: appr_bytes.length(),
        },
        {
          name: "replay_log",
          media_type: "text/plain",
          sha256: replay_sha,
          byte_length: replay_bytes.length(),
        },
      ],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
      provenance={
        ..q14_cli_wb_prov("coordinator"),
        command: ["coordinator", "stage-gate", "stage-1"],
      },
      parent_digests=[ro_dig],
      gate_binding=Some({
        evidence_digests: gb_digs,
        replay_log_sha256: replay_sha,
        audit_approval: appr,
        audit_approval_sha256: appr_sha,
      }),
      extensions=[
        { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
        { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-02-cli") },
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
    let g1_path = scratch + "/out/g1_" + tag + ".json"
    @fs.write_bytes_to_file(g1_path, g1_raw) catch {
      _ => ()
    }
    args.push("--stage-receipt")
    args.push("stage-1=" + g1_path + "=" + g1_env)
    let mut prev_dig = g1.receipt_sha256()
    let mut prev_env = g1_env
    for st in ["stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6"] {
      let (bk, tl) = q14_cli_wb_crypto_backend_tool(st)
      let (lvl, res_st) = q14_cli_wb_crypto_stage_floor(st)
      let extra_rds : Array[@ev.ReadEntry] = if st == "stage-5" {
        [{ path: ec_rel, sha256: ec_sha }]
      } else {
        []
      }
      let cmd = if st == "stage-5" {
        ["easycrypt", "check", ec_rel]
      } else {
        [tl, "verify", st, "--cli=" + tag]
      }
      let eq_goal : String? = if st == "stage-5" {
        Some("sf90_02_cli_goal")
      } else {
        None
      }
      let ev_env = q14_cli_wb_write_stage_evidence(
        att_dir,
        st,
        tree,
        tc_dig,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        bk,
        tl,
        "libs/silverfire_mt/crypto-domain-pack.json",
        lvl,
        res_st,
        extra_reads=extra_rds,
        command=cmd,
        equiv_goal=eq_goal,
      )
      let (gp, genv, gdig) = q14_cli_wb_write_stage_gate(
        scratch + "/out",
        att_dir,
        tag,
        st,
        prev_dig,
        ev_env,
        tree,
        tc_dig,
        "selune-crypto-mt",
        pack_sha,
        ro_env,
        prev_env,
        bk,
        tl,
        "libs/silverfire_mt/crypto-domain-pack.json",
        evidence_level=lvl,
        result=res_st,
        run_id="run-sf90-02-cli",
      )
      args.push("--stage-receipt")
      args.push(st + "=" + gp + "=" + genv)
      prev_dig = gdig
      prev_env = genv
    }
    exec_mars_inproc(args)
  }

  for pair in [
    ("timeout", @ev.Timeout),
    ("unknown", @ev.Unknown),
    ("unsupported", @ev.Unsupported),
    ("cancelled", @ev.Cancelled),
  ] {
    let (sname, st_val) = pair
    let (s_self, s_env) = write_sib("s-" + sname, st_val, @ev.L0, 1)
    let (rc1, out1) = run_cli_case(
      "self-" + sname,
      [s_self],
      [s_self + "=" + s_env],
    )
    assert_true(rc1 != 0)
    assert_true(out1.contains("\"verified_stages\":[]"))

    let (s_self2, s_env2) = write_sib("e-" + sname, st_val, @ev.L0, 1)
    let (rc2, out2) = run_cli_case(
      "env-" + sname,
      [s_env2],
      [s_self2 + "=" + s_env2],
    )
    assert_true(rc2 != 0)
    assert_true(out2.contains("\"verified_stages\":[]"))
  }

  let (low_self, low_env) = write_sib("low-l0", @ev.Passed, @ev.L0, 0)
  let (rc_over, out_over) = run_cli_case(
    "over",
    [low_self],
    [low_self + "=" + low_env],
  )
  assert_true(rc_over != 0)
  assert_true(out_over.contains("gate-evidence-aggregation-failed"))

  let (rc_miss, out_miss) = run_cli_case(
    "miss",
    [@ev.sha256_utf8_hex("miss-s")],
    [@ev.sha256_utf8_hex("miss-s") + "=" + @ev.sha256_utf8_hex("miss-e")],
  )
  assert_true(rc_miss != 0)
  assert_true(out_miss.contains("missing-stage-evidence-bytes"))

  host_rm_rf(tmp)
  host_rm_rf(scratch)
}

///|
test "SF90-07 CLI: check-v1-freeze REJECTS unpinned fixture lock (missing moon_binary_sha256_linux_x86_64, Q14-14/Q14-15 uncredited) and PASSES with pinned scratch lock + separate T08 fixture builds" {
  let tmp = "/dev/shm/mars1_sf90_07_cli_test"
  host_rm_rf(tmp)
  let repo_frozen = tmp + "/repo_frozen"
  let rcpt_frozen = tmp + "/rcpt_frozen"
  let repo_pinned = tmp + "/repo_pinned"
  let rcpt_pinned = tmp + "/rcpt_pinned"
  let att_pinned = tmp + "/att_pinned"
  ignore(
    run_capture(
      [
        "mkdir", "-p", repo_frozen, rcpt_frozen, repo_pinned, rcpt_pinned,
        att_pinned,
      ],
      ".",
      [],
    ),
  )

  let min_set_bytes = @fs.read_file_to_bytes(
    "../../spec/minimum-requirement-set.txt",
  ) catch {
    _ => fail("read min req set")
  }
  let (ids, actual_sha) = match
    @checker.parse_v1_min_requirement_set_bytes(min_set_bytes) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let plan_sb = StringBuilder(capacity=2048)
  for id in ids {
    plan_sb.write_string(id + "\n")
  }
  let plan_path = tmp + "/plan.txt"
  @fs.write_string_to_file(plan_path, plan_sb.to_string()) catch { _ => () }

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_master_coordinator("coord-v1")
  issuers.register_backend_lane("lane-v1")

  // Derive both fixtures from the same scratch input. The release lock
  // already has a Linux pin, which would invalidate the missing-pin case.
  let source_lock = @fs.read_file_to_string("../../toolchain.lock") catch {
    _ => fail("read source lock")
  }
  let unpinned = split_lines_lf(source_lock).filter(line =>
    !line.trim().to_owned().has_prefix("moon_binary_sha256_linux_x86_64 =")
  )
  let fixture_lock = tmp + "/unpinned.toml"
  @fs.write_string_to_file(fixture_lock, unpinned.join("\n")) catch {
    _ => fail("write missing-pin fixture")
  }
  let (f_tree, f_tc) = q14_cli_wb_init_clean_git_repo(
    repo_frozen, fixture_lock,
  )
  let f_ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree=f_tree,
    toolchain_digest=f_tc,
    checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07"),
    row="RUN-OPEN-SF90-07-FROZEN",
    target="silverfire-v1.0.0",
    claim="sf90-07-frozen",
    budget="fixed-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let f_ro_bytes = f_ro.to_canonical_bytes()
  let f_ro_env = @ev.sha256_bytes_hex(f_ro_bytes)
  let f_ro_path = tmp + "/ro_frozen.json"
  @fs.write_bytes_to_file(f_ro_path, f_ro_bytes) catch { _ => () }
  let f_tsv = StringBuilder(capacity=8192)
  for id in ids {
    let is_mt = id == "Q14-14"
    let is_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(f_ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
    } else if is_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=f_tree,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07"),
      toolchain_digest=f_tc,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    @fs.write_bytes_to_file(rcpt_frozen + "/" + id + ".json", raw) catch {
      _ => ()
    }
    f_tsv.write_string(id + "\t" + @ev.sha256_bytes_hex(raw) + "\n")
  }
  let f_tsv_path = tmp + "/frozen_envs.tsv"
  @fs.write_string_to_file(f_tsv_path, f_tsv.to_string()) catch { _ => () }
  let (rc_frozen, out_frozen) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_frozen + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", f_ro_path,
    "--expected-run-open-envelope", f_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_frozen, "--expected-envelopes",
    f_tsv_path, "--repo-root", repo_frozen,
  ])
  assert_eq(rc_frozen, 1)
  assert_true(out_frozen.contains("\"ok\":false"))
  assert_true(out_frozen.contains("\"verified_passed_count\":119"))
  assert_true(out_frozen.contains("Q14-14[missing-moon-binary-pin]"))
  assert_true(out_frozen.contains("Q14-15[missing-moon-binary-pin]"))

  // --- B. Pinned scratch toolchain.lock + separate valid T08 fixture builds -> PASS 121/121! ---
  let moon_pin = @ev.sha256_utf8_hex("sf90-07-real-moon-bin-pin")
  let (p_tree, p_tc) = q14_cli_wb_init_pinned_git_repo(
    repo_pinned, fixture_lock, moon_pin,
  )
  let (mt_fbr_path, web_fbr_path) = q14_cli_wb_write_t08_prereqs(
    tmp, p_tree, p_tc, moon_pin,
  )
  let mt_fbr_bytes = @fs.read_file_to_bytes(mt_fbr_path) catch { _ => b"" }
  let web_fbr_bytes = @fs.read_file_to_bytes(web_fbr_path) catch { _ => b"" }
  let mt_fbr_sha = @ev.sha256_bytes_hex(mt_fbr_bytes)
  let web_fbr_sha = @ev.sha256_bytes_hex(web_fbr_bytes)
  @fs.write_bytes_to_file(att_pinned + "/" + mt_fbr_sha + ".bin", mt_fbr_bytes) catch {
    _ => ()
  }
  @fs.write_bytes_to_file(
    att_pinned + "/" + web_fbr_sha + ".bin",
    web_fbr_bytes,
  ) catch {
    _ => ()
  }
  let p_ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree=p_tree,
    toolchain_digest=p_tc,
    checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07"),
    row="RUN-OPEN-SF90-07-PINNED",
    target="silverfire-v1.0.0",
    claim="sf90-07-pinned",
    budget="fixed-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let p_ro_bytes = p_ro.to_canonical_bytes()
  let p_ro_env = @ev.sha256_bytes_hex(p_ro_bytes)
  let p_ro_path = tmp + "/ro_pinned.json"
  @fs.write_bytes_to_file(p_ro_path, p_ro_bytes) catch { _ => () }
  let p_tsv = StringBuilder(capacity=8192)
  for id in ids {
    let is_mt = id == "Q14-14"
    let is_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let atts : Array[@ev.AttachmentRef] = if is_mt {
      [
        {
          name: "frozen_build_receipt",
          media_type: "application/json",
          sha256: mt_fbr_sha,
          byte_length: mt_fbr_bytes.length(),
        },
      ]
    } else if is_web {
      [
        {
          name: "frozen_build_receipt",
          media_type: "application/json",
          sha256: web_fbr_sha,
          byte_length: web_fbr_bytes.length(),
        },
      ]
    } else {
      []
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(p_ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    } else if is_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=p_tree,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07"),
      toolchain_digest=p_tc,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=atts,
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    @fs.write_bytes_to_file(rcpt_pinned + "/" + id + ".json", raw) catch {
      _ => ()
    }
    p_tsv.write_string(id + "\t" + @ev.sha256_bytes_hex(raw) + "\n")
  }
  let p_tsv_path = tmp + "/pinned_envs.tsv"
  @fs.write_string_to_file(p_tsv_path, p_tsv.to_string()) catch { _ => () }
  let (rc_pinned, out_pinned) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_pinned + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", p_ro_path,
    "--expected-run-open-envelope", p_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_pinned, "--expected-envelopes",
    p_tsv_path, "--attachments-dir", att_pinned, "--repo-root", repo_pinned,
  ])
  if rc_pinned != 0 {
    host_rm_rf(tmp)
    fail("SF90-07 pinned positive CLI failed: " + out_pinned)
  }
  assert_true(out_pinned.contains("\"ok\":true"))
  assert_true(out_pinned.contains("\"verified_passed_count\":121"))

  // --- C. SF90-07 r3: External pinned --toolchain-lock on unmodified repo_frozen (Astra's exact probe!) -> MUST EXIT 1! ---
  let ext_dir = tmp + "/external_lock"
  let ext_rcpt = tmp + "/rcpt_ext"
  let ext_att = tmp + "/att_ext"
  let repo_nolock = tmp + "/repo_nolock"
  ignore(
    run_capture(
      ["mkdir", "-p", ext_dir, ext_rcpt, ext_att, repo_nolock],
      ".",
      [],
    ),
  )
  let raw_frozen_lock = @fs.read_file_to_string(repo_frozen + "/toolchain.lock") catch {
    _ => fail("read repo_frozen toolchain.lock")
  }
  let ext_pinned_toml = raw_frozen_lock.replace(
    old="[moonbit]\n",
    new="[moonbit]\nmoon_binary_sha256_linux_x86_64 = \"" +
      moon_pin +
      "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
      moon_pin +
      "\"\n",
  )
  let ext_lock_path = ext_dir + "/toolchain.lock"
  @fs.write_string_to_file(ext_lock_path, ext_pinned_toml) catch {
    _ => fail("write external pinned lock")
  }
  let ext_tc = match t08_compute_toolchain_digest(ext_lock_path) {
    Ok(d) => d
    Err(e) => fail("external lock digest: " + e)
  }
  let ext_ro = @ev.issue_run_open_receipt(
    issuer={ id: "coord-v1", role: @ev.MasterCoordinator },
    registry=issuers,
    tree=f_tree,
    toolchain_digest=ext_tc,
    checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07-ext"),
    row="RUN-OPEN-SF90-07-EXT",
    target="silverfire-v1.0.0",
    claim="sf90-07-ext-probe",
    budget="fixed-budget",
    min_requirements_sha256=actual_sha,
    limits=q14_cli_wb_limits(),
    provenance=q14_cli_wb_prov("mars1"),
  ).unwrap()
  let ext_ro_bytes = ext_ro.to_canonical_bytes()
  let ext_ro_env = @ev.sha256_bytes_hex(ext_ro_bytes)
  let ext_ro_path = tmp + "/ro_ext.json"
  @fs.write_bytes_to_file(ext_ro_path, ext_ro_bytes) catch { _ => () }
  let (ext_mt_path, ext_web_path) = q14_cli_wb_write_t08_prereqs(
    ext_dir, f_tree, ext_tc, moon_pin,
  )
  let ext_mt_bytes = @fs.read_file_to_bytes(ext_mt_path) catch {
    _ => fail("read ext mt fbr")
  }
  let ext_web_bytes = @fs.read_file_to_bytes(ext_web_path) catch {
    _ => fail("read ext web fbr")
  }
  let ext_mt_sha = @ev.sha256_bytes_hex(ext_mt_bytes)
  let ext_web_sha = @ev.sha256_bytes_hex(ext_web_bytes)
  @fs.write_bytes_to_file(ext_att + "/" + ext_mt_sha + ".bin", ext_mt_bytes) catch {
    _ => ()
  }
  @fs.write_bytes_to_file(ext_att + "/" + ext_web_sha + ".bin", ext_web_bytes) catch {
    _ => ()
  }
  let ext_tsv = StringBuilder(capacity=8192)
  for id in ids {
    let is_mt = id == "Q14-14"
    let is_web = id == "Q14-15"
    let reads : Array[@ev.ReadEntry] = if is_mt {
      [
        {
          path: "libs/silverfire_mt/moon.mod",
          sha256: @ev.sha256_utf8_hex("name = \"hoskinson/silverfire_mt\"\n"),
        },
      ]
    } else if is_web {
      [
        {
          path: "libs/silverfire_mt_web/moon.mod",
          sha256: @ev.sha256_utf8_hex(
            "name = \"hoskinson/silverfire_mt_web\"\n",
          ),
        },
      ]
    } else {
      [
        {
          path: "spec/SILVERFIRE.mars",
          sha256: @ev.sha256_utf8_hex("mars 1.0\nmodule Silverfire\n"),
        },
      ]
    }
    let atts : Array[@ev.AttachmentRef] = if is_mt {
      [
        {
          name: "frozen_build_receipt",
          media_type: "application/json",
          sha256: ext_mt_sha,
          byte_length: ext_mt_bytes.length(),
        },
      ]
    } else if is_web {
      [
        {
          name: "frozen_build_receipt",
          media_type: "application/json",
          sha256: ext_web_sha,
          byte_length: ext_web_bytes.length(),
        },
      ]
    } else {
      []
    }
    let exts : Array[@ev.ExtensionSlot] = [
      { key: "x-v1.run-open-envelope", value: @ev.ExtString(ext_ro_env) },
      { key: "x-v1.check-subject", value: @ev.ExtString("requirement:" + id) },
      {
        key: "x-v1.check-command",
        value: @ev.ExtString(
          if is_mt {
            "moon build --frozen libs/silverfire_mt"
          } else if is_web {
            "moon build --frozen libs/silverfire_mt_web"
          } else {
            "mars1 check " + id
          },
        ),
      },
    ]
    if is_mt {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    } else if is_web {
      exts.push({
        key: "x-build.package",
        value: @ev.ExtString("libs/silverfire_mt_web"),
      })
      exts.push({ key: "x-build.frozen", value: @ev.ExtBool(true) })
      exts.push({
        key: "x-build.moon-binary-sha256",
        value: @ev.ExtString(moon_pin),
      })
    }
    let prov = if is_mt {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt"],
      }
    } else if is_web {
      {
        ..q14_cli_wb_prov("moon"),
        command: ["moon", "build", "--frozen", "libs/silverfire_mt_web"],
      }
    } else {
      { ..q14_cli_wb_prov("mars1"), command: ["mars1", "check", id] }
    }
    let r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree=f_tree,
      dirty_count=0,
      row=id,
      method_name=if is_mt || is_web { "frozen-build" } else { "check-v1" },
      backend=if is_mt || is_web { "moon-build" } else { "mars1" },
      checker_digest=@ev.sha256_utf8_hex("mars1-sf90-07-ext"),
      toolchain_digest=ext_tc,
      limits=q14_cli_wb_limits(),
      reads~,
      attachments=atts,
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "lane-v1", role: @ev.BackendLane },
      provenance=prov,
      extensions=exts,
    ).unwrap()
    let raw = r.to_canonical_bytes()
    @fs.write_bytes_to_file(ext_rcpt + "/" + id + ".json", raw) catch {
      _ => ()
    }
    ext_tsv.write_string(id + "\t" + @ev.sha256_bytes_hex(raw) + "\n")
  }
  let ext_tsv_path = tmp + "/ext_envs.tsv"
  @fs.write_string_to_file(ext_tsv_path, ext_tsv.to_string()) catch {
    _ => ()
  }
  // C1. check-v1-freeze with external pinned --toolchain-lock against unmodified repo_frozen -> EXIT 1, 0 credited!
  let (rc_ext_freeze, out_ext_freeze) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_frozen + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", ext_ro_path,
    "--expected-run-open-envelope", ext_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", ext_rcpt, "--expected-envelopes",
    ext_tsv_path, "--attachments-dir", ext_att, "--toolchain-lock",
    ext_lock_path, "--repo-root", repo_frozen, "--format", "json",
  ])
  assert_eq(rc_ext_freeze, 1)
  assert_true(out_ext_freeze.contains("\"ok\":false"))
  assert_true(out_ext_freeze.contains("\"verified_passed_count\":0"))
  assert_true(out_ext_freeze.contains("Q14-14[external-lock-mismatch]"))

  // C2. verify-frozen-builds with external pinned --toolchain-lock against unmodified repo_frozen -> EXIT 1, both verdicts failed!
  let (rc_ext_t08, out_ext_t08) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", repo_frozen,
    "--toolchain-lock", ext_lock_path, "--tree", f_tree, "--receipt",
    ext_mt_path, "--receipt", ext_web_path, "--freeze-gate", "--format", "json",
  ])
  assert_eq(rc_ext_t08, 1)
  assert_true(out_ext_t08.contains("\"ok\":false"))
  assert_true(out_ext_t08.contains("\"silverfire_mt_verdict\":\"failed\""))
  assert_true(out_ext_t08.contains("\"silverfire_mt_web_verdict\":\"failed\""))
  assert_true(out_ext_t08.contains("T08[external-lock-mismatch]"))

  // C3. verify-frozen-builds with --toolchain-digest / --moon-sha256 override against unmodified repo_frozen -> EXIT 1!
  let (rc_ext_t08_dig, out_ext_t08_dig) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", repo_frozen,
    "--toolchain-digest", ext_tc, "--moon-sha256", moon_pin, "--tree", f_tree,
    "--receipt", ext_mt_path, "--receipt", ext_web_path, "--freeze-gate",
    "--format", "json",
  ])
  assert_eq(rc_ext_t08_dig, 1)
  assert_true(out_ext_t08_dig.contains("\"ok\":false"))
  assert_true(out_ext_t08_dig.contains("T08[external-lock-mismatch]"))

  // C4. verify-frozen-builds on pinned-in-tree scratch repo_pinned -> PASSES (exit 0)!
  let (rc_pin_t08, out_pin_t08) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", repo_pinned, "--tree",
    p_tree, "--receipt", mt_fbr_path, "--receipt", web_fbr_path,
    "--freeze-gate", "--format", "json",
  ])
  if rc_pin_t08 != 0 {
    host_rm_rf(tmp)
    fail("SF90-07 pinned-in-tree verify-frozen-builds failed: " + out_pin_t08)
  }
  assert_true(out_pin_t08.contains("\"ok\":true"))
  assert_true(out_pin_t08.contains("\"silverfire_mt_verdict\":\"passed\""))
  assert_true(out_pin_t08.contains("\"silverfire_mt_web_verdict\":\"passed\""))

  // C5. External --lane-lock outside verified repo_pinned -> EXIT 1 with external-lock-mismatch!
  let ext_lane_path = ext_dir + "/evil.lock"
  @fs.write_string_to_file(
    ext_lane_path, "[lane]\nname = \"evil\"\nreferenced_tools = [\"z3\"]\n",
  ) catch {
    _ => ()
  }
  let (rc_ext_lane, out_ext_lane) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_pinned + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", p_ro_path,
    "--expected-run-open-envelope", p_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", rcpt_pinned, "--expected-envelopes",
    p_tsv_path, "--attachments-dir", att_pinned, "--lane-lock", ext_lane_path,
    "--repo-root", repo_pinned, "--format", "json",
  ])
  assert_eq(rc_ext_lane, 1)
  assert_true(out_ext_lane.contains("Q14-14[external-lock-mismatch]"))

  // C6. Git repo with NO committed HEAD:toolchain.lock + external --toolchain-lock -> EXIT 1!
  ignore(run_capture(["git", "init", "-q"], repo_nolock, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], repo_nolock, []))
  ignore(
    run_capture(
      ["git", "config", "user.email", "test@example.com"], repo_nolock, [],
    ),
  )
  @fs.write_string_to_file(repo_nolock + "/README.md", "no lock\n") catch {
    _ => ()
  }
  ignore(run_capture(["git", "add", "README.md"], repo_nolock, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "init"], repo_nolock, []))
  let (rc_nolock, out_nolock) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_frozen + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", ext_ro_path,
    "--expected-run-open-envelope", ext_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", ext_rcpt, "--expected-envelopes",
    ext_tsv_path, "--attachments-dir", ext_att, "--toolchain-lock",
    ext_lock_path, "--repo-root", repo_nolock, "--format", "json",
  ])
  assert_eq(rc_nolock, 1)
  assert_true(out_nolock.contains("Q14-14[external-lock-mismatch]"))

  // C8. check-v1-scope with external pinned --toolchain-lock against unmodified repo_frozen -> EXIT 1!
  let (rc_ext_scope, out_ext_scope) = exec_mars_inproc([
    "mars1", "check-v1-scope", "--repo-root", repo_frozen, "--toolchain-lock",
    ext_lock_path, "--check-noncrypto-stages", "--package",
    repo_frozen + "/libs/silverfire_mt", "--run-open", ext_ro_path,
    "--expected-run-open-envelope", ext_ro_env, "--trusted-issuer",
    "coordinator:coord-v1", "--trusted-issuer", "backend:lane-v1", "--format",
    "json",
  ])
  assert_eq(rc_ext_scope, 1)
  assert_true(out_ext_scope.contains("\"ok\":false"))
  assert_true(out_ext_scope.contains("Q14-14[external-lock-mismatch]"))

  // C7. Uncommitted edit to working-tree repo_frozen/toolchain.lock (without --toolchain-lock) -> EXIT 1!
  @fs.write_string_to_file(repo_frozen + "/toolchain.lock", ext_pinned_toml) catch {
    _ => ()
  }
  let (rc_wt_tamper, out_wt_tamper) = exec_mars_inproc([
    "mars1", "check-v1-freeze", "--min-req-set",
    repo_frozen + "/spec/minimum-requirement-set.txt",
    "--expected-min-set-sha256", actual_sha, "--run-open", ext_ro_path,
    "--expected-run-open-envelope", ext_ro_env, "--plan", plan_path,
    "--trusted-issuer", "coordinator:coord-v1", "--trusted-issuer",
    "backend:lane-v1", "--receipt-dir", ext_rcpt, "--expected-envelopes",
    ext_tsv_path, "--attachments-dir", ext_att, "--repo-root", repo_frozen,
    "--format", "json",
  ])
  assert_eq(rc_wt_tamper, 1)
  assert_true(out_wt_tamper.contains("Q14-14[external-lock-mismatch]"))

  host_rm_rf(tmp)
}
