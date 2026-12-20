///|
/// Native CLI integration whitebox tests for T16 (`mars1 qa-suite`):
/// exercises `mars1 qa-suite` end-to-end via `exec_mars_inproc` on a live clean
/// git workspace with real `toolchain.lock`, out-of-band `--expected-envelope`,
/// `--trusted-receipt`, `--trusted-issuer`, `--manifest`, `--repo-root`,
/// `--run-ci-oracle`, and `--format json|text`.

///|
fn q16_cli_wb_tool_command(tool : String, target : String) -> (String, Array[String]) {
  match tool {
    "moon-prove" => ("moon", ["moon", "prove", "--frozen", target])
    "quint" => ("quint", ["quint", "verify", "--invariant=inv_all", target])
    "lean4" => ("lean", ["lean", "-R", "qa/lean4", target])
    "mars" => ("mars1", ["mars1", "check", target])
    "drwatt" => ("drwatt", ["drwatt", "check", target])
    "openspec" => ("openspec", ["openspec", "validate", target])
    "z3" => ("z3", ["z3", "-smt2", target])
    "cvc5" => ("cvc5", ["cvc5", "--lang", "smt2", target])
    "bitwuzla" => ("bitwuzla", ["bitwuzla", "--smt2", target])
    "cbmc" => ("cbmc", ["cbmc", "--bounds-check", target])
    _ => (tool, [tool, "check", target])
  }
}

///|
fn q16_cli_wb_expected_neg_diag(tool : String) -> String {
  match tool {
    "moon-prove" => "Failed goals: 2"
    "quint" => "[violation] Found an issue (29ms at 34 traces/second)."
    "lean4" => "qa/lean4/negative.lean:4:0: error: MARS NEG: forbidden sorryAx"
    "mars" =>
      "<input>:1:1: error[MARS-E091]: Q14-19: obligation ledger 'SilverfireV1' must import a versioned TrustCatalog by name and sha256 digest"
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "z3" => "(error \"line 34 column 10: check annotation that says unsat\")"
    "cvc5" => "(error \"Expected result unsat but got sat\")"
    "bitwuzla" =>
      "[error] qa/bitwuzla/negative.smt2:34:11: 'sat' but status is 'unsat'"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => "TOOL-NEG-DIAG"
  }
}

///|
fn q16_cli_wb_observed_neg_diag(tool : String) -> String {
  match tool {
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => q16_cli_wb_expected_neg_diag(tool)
  }
}

///|
fn q16_cli_wb_expected_neg_exit(tool : String) -> Int {
  if tool == "cbmc" { 10 } else { 1 }
}

///|
fn q16_cli_wb_init_repo(tmp : String) -> (String, String) {
  let lock_bytes = @fs.read_file_to_bytes("../../toolchain.lock") catch {
    _ => @utf8.encode("q16-fallback-lock\n")
  }
  @fs.write_bytes_to_file(tmp + "/toolchain.lock", lock_bytes) catch {
    _ => ()
  }
  // Commit measured positive + negative QA fixture inputs for all 10 installed tools
  for tool in @checker.q16_required_installed_tools() {
    let qa_dir = tmp + "/qa/" + tool
    ignore(run_capture(["mkdir", "-p", qa_dir], ".", []))
    @fs.write_string_to_file(
      qa_dir + "/positive.txt",
      "measured positive fixture for " + tool + "\n",
    ) catch {
      _ => ()
    }
    @fs.write_string_to_file(
      qa_dir + "/negative.txt",
      "measured negative planted-fault fixture for " + tool + "\n",
    ) catch {
      _ => ()
    }
  }
  ignore(run_capture(["git", "init", "-q"], tmp, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], tmp, []))
  ignore(
    run_capture(["git", "config", "user.email", "test@example.com"], tmp, []),
  )
  ignore(run_capture(["git", "add", "toolchain.lock", "qa"], tmp, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "init"], tmp, []))
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let tc_dig = match t08_compute_toolchain_digest(tmp + "/toolchain.lock") {
    Ok(d) => d
    Err(e) => abort("q16_cli_wb_init_repo toolchain digest: " + e)
  }
  (tree, tc_dig)
}

///|
fn q16_cli_wb_write_tool_receipt(
  dir : String,
  repo_dir : String,
  tool : String,
  kind : String,
  res : @ev.EvidenceStatus,
  tree : String,
  tc_dig : String,
  dirty_count? : Int = 0,
  exit_code? : Int = 0,
  file_suffix? : String = "",
  empty_reads? : Bool = false,
  command_override? : Array[String]? = None,
  fault_id_override? : String? = None,
  expected_diag_override? : String? = None,
  observed_diag_override? : String? = None,
  expected_exit_override? : Int? = None,
) -> (String, String) {
  let target_rel = "qa/" + tool + "/" + kind + ".txt"
  let target_bytes = @fs.read_file_to_bytes(repo_dir + "/" + target_rel) catch {
    _ => @utf8.encode("missing")
  }
  let reads : Array[@ev.ReadEntry] = if empty_reads {
    []
  } else {
    [
      {
        path: target_rel,
        sha256: @ev.sha256_bytes_hex(target_bytes),
      },
    ]
  }
  let (exe, default_cmd) = q16_cli_wb_tool_command(tool, target_rel)
  let cmd = match command_override {
    Some(xs) => xs
    None => default_cmd
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-qa.control_kind", value: @ev.ExtString(kind) },
    { key: "x-qa.target_path", value: @ev.ExtString(target_rel) },
  ]
  if kind == "positive" {
    exts.push({ key: "x-qa.expected-exit-code", value: @ev.ExtInt(0) })
  } else {
    let fid = match fault_id_override {
      Some(s) => s
      None => @checker.q16_expected_negative_fault_id(tool)
    }
    let exp_diag = match expected_diag_override {
      Some(s) => s
      None => q16_cli_wb_expected_neg_diag(tool)
    }
    let obs_diag = match observed_diag_override {
      Some(s) => s
      None =>
        match expected_diag_override {
          Some(e) => e
          None => q16_cli_wb_observed_neg_diag(tool)
        }
    }
    let exp_exit = match expected_exit_override {
      Some(n) => n
      None => q16_cli_wb_expected_neg_exit(tool)
    }
    exts.push({ key: "x-qa.fault-id", value: @ev.ExtString(fid) })
    exts.push({ key: "x-qa.expected-exit-code", value: @ev.ExtInt(exp_exit) })
    exts.push({
      key: "x-qa.expected-diagnostic",
      value: @ev.ExtString(exp_diag),
    })
    exts.push({
      key: "x-qa.observed-diagnostic",
      value: @ev.ExtString(obs_diag),
    })
    exts.push({
      key: "x-qa.expected-verdict",
      value: @ev.ExtString(res.to_wire_string()),
    })
  }
  let r = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=res,
      evidence_level=if tool == "lean4" { @ev.L3 } else { @ev.L2 },
      tree~,
      dirty_count~,
      row=@checker.q16_expected_control_row(tool, kind),
      method_name=@checker.q16_expected_control_method(tool, kind),
      backend=tool,
      checker_digest=@ev.sha256_utf8_hex("mars1-q16-cli"),
      toolchain_digest=tc_dig,
      limits={ timeout_s: 120, memory_mb: Some(8192), cpu_cores: Some(4) },
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "qa-cli-lane", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-20T04:00:00Z",
        finished_at: "2026-12-20T04:00:02Z",
        exit_code,
        tool: exe,
        command: cmd,
        host: "tyr-cli-wbtest",
      },
      extensions=exts,
    ) {
    Ok(v) => v
    Err(e) => abort("q16_cli_wb_write_tool_receipt failed: " + @debug.to_string(e))
  }
  let raw = r.to_canonical_bytes()
  let path = dir + "/" + tool + "_" + kind + file_suffix + ".json"
  @fs.write_bytes_to_file(path, raw) catch {
    _ => ()
  }
  (path, @ev.sha256_bytes_hex(raw))
}

///|
fn q16_cli_wb_write_manifest(
  path : String,
  tree : String,
  forge_jasminc_credit : Bool,
) -> Unit {
  let jasminc_status = if forge_jasminc_credit { "passed" } else { "NEEDS-RUN" }
  let jasminc_credit = if forge_jasminc_credit { "true" } else { "false" }
  let json =
    "{\"schema\":\"silverfire-formal-qa-manifest/1\",\"tree_oid\":\"" +
    tree +
    "\",\"dirty_count\":0,\"uninstalled_disclosures\":[" +
    "{\"tool_id\":\"jasminc\",\"owner_gate\":\"T-OWN-02\",\"status\":\"" +
    jasminc_status +
    "\",\"release_credit\":" +
    jasminc_credit +
    ",\"claimed_installed\":" +
    jasminc_credit +
    ",\"reason\":\"T-OWN-02 owner-gated\"}," +
    "{\"tool_id\":\"jasmin-ct\",\"owner_gate\":\"T-OWN-02\",\"status\":\"NEEDS-RUN\",\"release_credit\":false,\"claimed_installed\":false,\"reason\":\"T-OWN-02 owner-gated\"}," +
    "{\"tool_id\":\"jasmin2ec\",\"owner_gate\":\"T-OWN-02\",\"status\":\"NEEDS-RUN\",\"release_credit\":false,\"claimed_installed\":false,\"reason\":\"T-OWN-02 owner-gated\"}," +
    "{\"tool_id\":\"easycrypt\",\"owner_gate\":\"T-OWN-02\",\"status\":\"NEEDS-RUN\",\"release_credit\":false,\"claimed_installed\":false,\"reason\":\"T-OWN-02 owner-gated\"}" +
    "]}"
  @fs.write_string_to_file(path, json) catch {
    _ => ()
  }
}

///|
test "T16 CLI: mars1 qa-suite passes on 10 measured installed tools + live Q11-19..22 and rejects forged credit, bad envelope, missing oracle, empty reads, nominal --qa, wrong diagnostic, and swapped fault-id" {
  let tmp = match host_mkdtemp("mars-t16-qa-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q16_cli_wb_init_repo(repo_dir)
  let manifest_ok = tmp + "/manifest_ok.json"
  let manifest_forged = tmp + "/manifest_forged.json"
  q16_cli_wb_write_manifest(manifest_ok, tree, false)
  q16_cli_wb_write_manifest(manifest_forged, tree, true)

  let base_args : Array[String] = [
    "mars1",
    "qa-suite",
    "--manifest",
    manifest_ok,
    "--trusted-issuer",
    "backend:qa-cli-lane",
    "--repo-root",
    repo_dir,
    "--run-ci-oracle",
    "--format",
    "json",
  ]
  let receipt_paths : Array[String] = []
  let receipt_envs : Array[String] = []
  for tool in @checker.q16_required_installed_tools() {
    let (pp, pe) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "positive",
      @ev.Passed,
      tree,
      tc_dig,
      exit_code=0,
    )
    let neg_res = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      neg_res,
      tree,
      tc_dig,
      exit_code=q16_cli_wb_expected_neg_exit(tool),
    )
    receipt_paths.push(pp)
    receipt_envs.push(pe)
    receipt_paths.push(np)
    receipt_envs.push(ne)
  }
  for idx in 0..<receipt_paths.length() {
    base_args.push("--trusted-receipt")
    base_args.push(receipt_paths[idx])
    base_args.push("--expected-envelope")
    base_args.push(receipt_envs[idx])
  }

  // 1. Positive end-to-end JSON pass (all 20 receipts measured with reads/commands/diagnostics)
  let (rc_ok, out_ok) = exec_mars_inproc(base_args)
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"verdict\":\"passed\""))
  assert_true(out_ok.contains("\"installed_verified_count\":10"))
  assert_true(out_ok.contains("\"uninstalled_falsely_credited\":0"))
  assert_true(out_ok.contains("\"cached_vs_fresh_ok\":true"))

  // 2. Negative: forged T-OWN-02 uninstalled tool credit rejected (rc=1)
  let args_forged = base_args.copy()
  args_forged[3] = manifest_forged
  let (rc_forged, out_forged) = exec_mars_inproc(args_forged)
  assert_eq(rc_forged, 1)
  assert_true(out_forged.contains("Q16[uninstalled-tool-credit-rejected]"))

  // 3. Negative: mismatched out-of-band --expected-envelope rejected (rc=1)
  let args_bad_env = base_args.copy()
  args_bad_env[args_bad_env.length() - 1] = @ev.sha256_utf8_hex("wrong-env")
  let (rc_env, out_env) = exec_mars_inproc(args_bad_env)
  assert_eq(rc_env, 1)
  assert_true(out_env.contains("Q16[receipt-verification-failed]"))

  // 4. Negative: omitting --run-ci-oracle fails closed (rc=1)
  let args_no_ci = base_args.filter(fn(a) { a != "--run-ci-oracle" })
  let (rc_noci, out_noci) = exec_mars_inproc(args_no_ci)
  assert_eq(rc_noci, 1)
  assert_true(out_noci.contains("Q16[ci-oracle-not-run]"))

  // 5. Positive text format output
  let args_text = base_args.copy()
  args_text[10] = "text"
  let (rc_txt, out_txt) = exec_mars_inproc(args_text)
  assert_eq(rc_txt, 0)
  assert_true(out_txt.contains("mars1 qa-suite: passed"))
  assert_true(
    out_txt.contains(
      "uninstalled jasminc [T-OWN-02]: status=NEEDS-RUN release_credit=false",
    ),
  )

  // 6. W4-08 Negative: empty-read negative control rejected (rc=1)
  let (emp_p, emp_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "cbmc",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=10,
    file_suffix="_empty_reads",
    empty_reads=true,
  )
  let args_empty = base_args.copy()
  args_empty[args_empty.length() - 3] = emp_p
  args_empty[args_empty.length() - 1] = emp_e
  let (rc_emp, out_emp) = exec_mars_inproc(args_empty)
  assert_eq(rc_emp, 1)
  assert_true(out_emp.contains("Q16[empty-control-reads]"))

  // 7. W4-08 Negative: nominal `--qa` command rejected (rc=1)
  let (qa_p, qa_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "cbmc",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=10,
    file_suffix="_nominal_qa",
    command_override=Some(["cbmc", "--qa", "negative"]),
  )
  let args_qa = base_args.copy()
  args_qa[args_qa.length() - 3] = qa_p
  args_qa[args_qa.length() - 1] = qa_e
  let (rc_qa, out_qa) = exec_mars_inproc(args_qa)
  assert_eq(rc_qa, 1)
  assert_true(out_qa.contains("Q16[nominal-or-missing-command]"))

  // 8. W4-08 Negative: incidental tool crash (wrong exit code & diagnostic) rejected (rc=1)
  let (inc_p, inc_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "cbmc",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=127,
    file_suffix="_incidental",
    observed_diag_override=Some("sh: cbmc: command not found"),
  )
  let args_inc = base_args.copy()
  args_inc[args_inc.length() - 3] = inc_p
  args_inc[args_inc.length() - 1] = inc_e
  let (rc_inc, out_inc) = exec_mars_inproc(args_inc)
  assert_eq(rc_inc, 1)
  assert_true(out_inc.contains("Q16[negative-control-diagnostic-mismatch]"))

  // 9. W4-08 Negative: swapped fault-id across tools rejected (rc=1)
  let (sw_p, sw_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "cbmc",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=10,
    file_suffix="_swapped",
    fault_id_override=Some("Q16-NEG-Z3"),
  )
  let args_sw = base_args.copy()
  args_sw[args_sw.length() - 3] = sw_p
  args_sw[args_sw.length() - 1] = sw_e
  let (rc_sw, out_sw) = exec_mars_inproc(args_sw)
  assert_eq(rc_sw, 1)
  assert_true(out_sw.contains("Q16[swapped-control-case]"))

  // 10. Negative: missing --expected-envelope (ZERO self-hash fallback) fails closed (rc=1)
  let args_noenv : Array[String] = [
    "mars1",
    "qa-suite",
    "--manifest",
    manifest_ok,
    "--trusted-issuer",
    "qa-cli-lane",
    "--repo-root",
    repo_dir,
    "--run-ci-oracle",
    "--format",
    "json",
  ]
  for p in receipt_paths {
    args_noenv.push("--trusted-receipt")
    args_noenv.push(p)
  }
  let (rc_noenv, out_noenv) = exec_mars_inproc(args_noenv)
  assert_eq(rc_noenv, 1)
  assert_true(out_noenv.contains("Q16[missing-expected-envelope]"))

  // 11. Negative: dirty git workspace fails closed (rc=1)
  @fs.write_string_to_file(repo_dir + "/dirty.txt", "dirty\n") catch {
    _ => ()
  }
  let (rc_dirty, out_dirty) = exec_mars_inproc(base_args)
  assert_eq(rc_dirty, 1)
  assert_true(out_dirty.contains("Q16[dirty-tree-rejected]"))

  ignore(run_capture(["rm", "-rf", tmp], ".", []))
}

///|
test "W4-08 CLI negative: removed injection flags exit 2 (unknown-arg)" {
  for
    bad_args in [
      ["mars1", "qa-suite", "--simulate-forged-pass", "witness"],
      ["mars1", "qa-suite", "--inject-unguarded", "PF-CLI-UNGUARDED"],
      ["mars1", "qa-suite", "--inject-poisoned-cache"],
    ] {
    let (rc, out) = exec_mars_inproc(bad_args)
    assert_eq(rc, 2)
    assert_true(out.contains("unknown-arg"))
  }
}

///|
test "W4-08 r3 CLI: reject joint unrelated diagnostic relabeling and unauthorized exit code (2 on z3)" {
  let tmp = match host_mkdtemp("mars-w408-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q16_cli_wb_init_repo(repo_dir)
  let manifest_ok = tmp + "/manifest_ok.json"
  q16_cli_wb_write_manifest(manifest_ok, tree, false)

  let base_args : Array[String] = [
    "mars1", "qa-suite", "--manifest", manifest_ok, "--trusted-issuer",
    "backend:qa-cli-lane", "--repo-root", repo_dir, "--run-ci-oracle",
    "--format", "json",
  ]
  let mut z3_neg_path_idx = -1
  let mut z3_neg_env_idx = -1
  for tool in @checker.q16_required_installed_tools() {
    let (pp, pe) = q16_cli_wb_write_tool_receipt(
      rcpt_dir, repo_dir, tool, "positive", @ev.Passed, tree, tc_dig,
      exit_code=0,
    )
    let neg_res = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      neg_res,
      tree,
      tc_dig,
      exit_code=q16_cli_wb_expected_neg_exit(tool),
    )
    base_args.push("--trusted-receipt")
    base_args.push(pp)
    base_args.push("--expected-envelope")
    base_args.push(pe)
    base_args.push("--trusted-receipt")
    if tool == "z3" {
      z3_neg_path_idx = base_args.length()
    }
    base_args.push(np)
    base_args.push("--expected-envelope")
    if tool == "z3" {
      z3_neg_env_idx = base_args.length()
    }
    base_args.push(ne)
  }
  assert_true(z3_neg_path_idx > 0 && z3_neg_env_idx > 0)

  // 1. Astra reproducer: BOTH expected-diagnostic and observed-diagnostic set to "unrelated configuration mismatch" on z3 -> FAIL!
  let (rel_p, rel_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "z3",
    "negative",
    @ev.Counterexample,
    tree,
    tc_dig,
    exit_code=1,
    file_suffix="_relabel",
    expected_diag_override=Some("unrelated configuration mismatch"),
    observed_diag_override=Some("unrelated configuration mismatch"),
  )
  let args_rel = base_args.copy()
  args_rel[z3_neg_path_idx] = rel_p
  args_rel[z3_neg_env_idx] = rel_e
  let (rc_rel, out_rel) = exec_mars_inproc(args_rel)
  assert_eq(rc_rel, 1)
  assert_true(out_rel.contains("Q16[negative-control-diagnostic-mismatch]"))
  assert_true(out_rel.contains("\"installed_verified_count\":9"))

  // 2. Unauthorized exit code: BOTH expected-exit-code and exit_code set to 2 on z3 -> FAIL with Q16[negative-control-exit-mismatch]!
  let (ex2_p, ex2_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "z3",
    "negative",
    @ev.Counterexample,
    tree,
    tc_dig,
    exit_code=2,
    file_suffix="_exit2",
    expected_exit_override=Some(2),
  )
  let args_ex2 = base_args.copy()
  args_ex2[z3_neg_path_idx] = ex2_p
  args_ex2[z3_neg_env_idx] = ex2_e
  let (rc_ex2, out_ex2) = exec_mars_inproc(args_ex2)
  assert_eq(rc_ex2, 1)
  assert_true(out_ex2.contains("Q16[negative-control-exit-mismatch]"))
  assert_true(out_ex2.contains("\"installed_verified_count\":9"))

  host_rm_rf(tmp)
}

///|
test "W4-08 fu CLI: reject MARS-E001: unrelated parse error and MARS-E0910 on mars negative control" {
  let tmp = match host_mkdtemp("mars-q16-w408-fu-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q16_cli_wb_init_repo(repo_dir)
  let manifest_path = tmp + "/qa_manifest.json"
  q16_cli_wb_write_manifest(manifest_path, tree, false)
  let base_args : Array[String] = [
    "mars1", "qa-suite", "--manifest", manifest_path, "--trusted-issuer",
    "backend:qa-cli-lane", "--repo-root", repo_dir, "--run-ci-oracle",
    "--format", "json",
  ]
  let mut mars_neg_path_idx = -1
  let mut mars_neg_env_idx = -1
  for tool in @checker.q16_required_installed_tools() {
    let pos_res = if tool == "moon-prove" ||
      tool == "lean4" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Proved
    } else {
      @ev.Passed
    }
    let neg_res = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let (pp, pe) = q16_cli_wb_write_tool_receipt(
      rcpt_dir, repo_dir, tool, "positive", pos_res, tree, tc_dig,
    )
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      neg_res,
      tree,
      tc_dig,
      exit_code=q16_cli_wb_expected_neg_exit(tool),
    )
    base_args.push("--trusted-receipt")
    base_args.push(pp)
    base_args.push("--expected-envelope")
    base_args.push(pe)
    base_args.push("--trusted-receipt")
    if tool == "mars" {
      mars_neg_path_idx = base_args.length()
    }
    base_args.push(np)
    base_args.push("--expected-envelope")
    if tool == "mars" {
      mars_neg_env_idx = base_args.length()
    }
    base_args.push(ne)
  }
  assert_true(mars_neg_path_idx > 0 && mars_neg_env_idx > 0)

  // Baseline passes with rc=0 and 10/10 verified
  let (rc_base, out_base) = exec_mars_inproc(base_args)
  assert_eq(rc_base, 0)
  assert_true(out_base.contains("\"installed_verified_count\":10"))

  // Astra exact probe: BOTH expected and observed on mars set to "MARS-E001: unrelated parse error"
  let (e001_p, e001_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "mars",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=1,
    file_suffix="_e001",
    expected_diag_override=Some("MARS-E001: unrelated parse error"),
    observed_diag_override=Some("MARS-E001: unrelated parse error"),
  )
  let args_e001 = base_args.copy()
  args_e001[mars_neg_path_idx] = e001_p
  args_e001[mars_neg_env_idx] = e001_e
  let (rc_e001, out_e001) = exec_mars_inproc(args_e001)
  assert_eq(rc_e001, 1)
  assert_true(out_e001.contains("Q16[negative-control-diagnostic-mismatch]"))
  assert_true(out_e001.contains("\"installed_verified_count\":9"))

  // Digit boundary probe: MARS-E0910 must NOT match MARS-E091
  let (e0910_p, e0910_e) = q16_cli_wb_write_tool_receipt(
    rcpt_dir,
    repo_dir,
    "mars",
    "negative",
    @ev.Failed,
    tree,
    tc_dig,
    exit_code=1,
    file_suffix="_e0910",
    expected_diag_override=Some("MARS-E0910: wrong code"),
    observed_diag_override=Some("MARS-E0910: wrong code"),
  )
  let args_e0910 = base_args.copy()
  args_e0910[mars_neg_path_idx] = e0910_p
  args_e0910[mars_neg_env_idx] = e0910_e
  let (rc_e0910, out_e0910) = exec_mars_inproc(args_e0910)
  assert_eq(rc_e0910, 1)
  assert_true(out_e0910.contains("Q16[negative-control-diagnostic-mismatch]"))
  assert_true(out_e0910.contains("\"installed_verified_count\":9"))

  host_rm_rf(tmp)
}

///|
test "W4-08 fu2 CLI: reject Astra OpenSpec ScenarioUnrelated, Moon Failed goals: 0, CBMC VERIFICATION FAILED_OTHER, 0 of N failed, and Quint [violation]_OTHER" {
  let tmp = match host_mkdtemp("mars-w408-fu2-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q16_cli_wb_init_repo(repo_dir)
  let manifest_path = tmp + "/qa_manifest.json"
  q16_cli_wb_write_manifest(manifest_path, tree, false)
  let base_args : Array[String] = [
    "mars1", "qa-suite", "--manifest", manifest_path, "--trusted-issuer",
    "backend:qa-cli-lane", "--repo-root", repo_dir, "--run-ci-oracle",
    "--format", "json",
  ]
  let neg_path_idx : Map[String, Int] = Map([])
  let neg_env_idx : Map[String, Int] = Map([])
  for tool in @checker.q16_required_installed_tools() {
    let pos_v = if tool == "moon-prove" ||
      tool == "lean4" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Proved
    } else {
      @ev.Passed
    }
    let neg_v = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let (pp, pe) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "positive",
      pos_v,
      tree,
      tc_dig,
    )
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      neg_v,
      tree,
      tc_dig,
      exit_code=q16_cli_wb_expected_neg_exit(tool),
    )
    base_args.push("--trusted-receipt")
    base_args.push(pp)
    base_args.push("--expected-envelope")
    base_args.push(pe)
    base_args.push("--trusted-receipt")
    neg_path_idx[tool] = base_args.length()
    base_args.push(np)
    base_args.push("--expected-envelope")
    neg_env_idx[tool] = base_args.length()
    base_args.push(ne)
  }

  let (rc_base, out_base) = exec_mars_inproc(base_args)
  assert_eq(rc_base, 0)
  assert_true(out_base.contains("\"installed_verified_count\":10"))

  let probes : Array[(String, String, String, @ev.EvidenceStatus, Int)] = [
    ("openspec", "os_unrel", "ScenarioUnrelated", @ev.Failed, 1),
    ("moon-prove", "mp_zero", "Failed goals: 0", @ev.Disproved, 1),
    ("cbmc", "cbmc_other", "VERIFICATION FAILED_OTHER", @ev.Counterexample, 10),
    (
      "cbmc",
      "cbmc_zero",
      "** 0 of 10 failed | VERIFICATION FAILED",
      @ev.Counterexample,
      10,
    ),
    ("quint", "quint_other", "[violation]_OTHER", @ev.Counterexample, 1),
  ]
  for item in probes {
    let (tool, sfx, diag, verdict, ec) = item
    let (bp, be) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      verdict,
      tree,
      tc_dig,
      exit_code=ec,
      file_suffix="_" + sfx,
      expected_diag_override=Some(diag),
      observed_diag_override=Some(diag),
    )
    let args = base_args.copy()
    args[neg_path_idx.get(tool).unwrap()] = bp
    args[neg_env_idx.get(tool).unwrap()] = be
    let (rc, out) = exec_mars_inproc(args)
    assert_eq(rc, 1)
    assert_true(out.contains("Q16[negative-control-diagnostic-mismatch]"))
    assert_true(out.contains("\"installed_verified_count\":9"))
  }

  host_rm_rf(tmp)
}

///|
test "W4-08 fu3 CLI: reject unequal diagnostic counts and substring matches across moon-prove, cbmc, and quint" {
  let tmp = match host_mkdtemp("mars-w408-fu3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["mkdir", "-p", repo_dir, rcpt_dir], ".", []))
  let (tree, tc_dig) = q16_cli_wb_init_repo(repo_dir)
  let manifest_path = tmp + "/qa_manifest.json"
  q16_cli_wb_write_manifest(manifest_path, tree, false)
  let base_args : Array[String] = [
    "mars1", "qa-suite", "--manifest", manifest_path, "--trusted-issuer",
    "backend:qa-cli-lane", "--repo-root", repo_dir, "--run-ci-oracle",
    "--format", "json",
  ]
  let neg_path_idx : Map[String, Int] = Map([])
  let neg_env_idx : Map[String, Int] = Map([])
  for tool in @checker.q16_required_installed_tools() {
    let pos_v = if tool == "moon-prove" ||
      tool == "lean4" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Proved
    } else {
      @ev.Passed
    }
    let neg_v = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let (pp, pe) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "positive",
      pos_v,
      tree,
      tc_dig,
    )
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      neg_v,
      tree,
      tc_dig,
      exit_code=q16_cli_wb_expected_neg_exit(tool),
    )
    base_args.push("--trusted-receipt")
    base_args.push(pp)
    base_args.push("--expected-envelope")
    base_args.push(pe)
    base_args.push("--trusted-receipt")
    neg_path_idx[tool] = base_args.length()
    base_args.push(np)
    base_args.push("--expected-envelope")
    neg_env_idx[tool] = base_args.length()
    base_args.push(ne)
  }

  let (rc_base, out_base) = exec_mars_inproc(base_args)
  assert_eq(rc_base, 0)
  assert_true(out_base.contains("\"installed_verified_count\":10"))

  let probes : Array[(String, String, String, String, @ev.EvidenceStatus, Int)] = [
    (
      "moon-prove",
      "mp_1_vs_10",
      "Failed goals: 1",
      "Failed goals: 10",
      @ev.Disproved,
      1,
    ),
    (
      "moon-prove",
      "mp_2_vs_20",
      "Failed goals: 2",
      "Failed goals: 20",
      @ev.Disproved,
      1,
    ),
    (
      "cbmc",
      "cbmc_substr",
      "VERIFICATION FAILED",
      "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED",
      @ev.Counterexample,
      10,
    ),
    (
      "quint",
      "quint_substr",
      "[violation] Found an issue",
      "[violation] Found an issue (29ms at 34 traces/second).",
      @ev.Counterexample,
      1,
    ),
  ]
  for item in probes {
    let (tool, sfx, exp_diag, obs_diag, verdict, ec) = item
    let (bp, be) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      repo_dir,
      tool,
      "negative",
      verdict,
      tree,
      tc_dig,
      exit_code=ec,
      file_suffix="_" + sfx,
      expected_diag_override=Some(exp_diag),
      observed_diag_override=Some(obs_diag),
    )
    let args = base_args.copy()
    args[neg_path_idx.get(tool).unwrap()] = bp
    args[neg_env_idx.get(tool).unwrap()] = be
    let (rc, out) = exec_mars_inproc(args)
    assert_eq(rc, 1)
    assert_true(out.contains("Q16[negative-control-diagnostic-mismatch]"))
    assert_true(out.contains("\"installed_verified_count\":9"))
  }

  host_rm_rf(tmp)
}
