///|
/// Native CLI integration whitebox tests for T16 (`mars1 qa-suite`):
/// exercises `mars1 qa-suite` end-to-end via `exec_mars_inproc` on a live clean
/// git workspace with real `toolchain.lock`, out-of-band `--expected-envelope`,
/// `--trusted-receipt`, `--trusted-issuer`, `--manifest`, `--repo-root`,
/// `--run-ci-oracle`, and `--format json|text`.

///|
fn q16_cli_wb_init_repo(tmp : String) -> (String, String) {
  let lock_bytes = @fs.read_file_to_bytes("../../toolchain.lock") catch {
    _ => @utf8.encode("q16-fallback-lock\n")
  }
  @fs.write_bytes_to_file(tmp + "/toolchain.lock", lock_bytes) catch {
    _ => ()
  }
  ignore(run_capture(["git", "init", "-q"], tmp, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], tmp, []))
  ignore(
    run_capture(["git", "config", "user.email", "test@example.com"], tmp, []),
  )
  ignore(run_capture(["git", "add", "toolchain.lock"], tmp, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "init"], tmp, []))
  let (_, tree_b, _) = run_capture(["git", "rev-parse", "HEAD^{tree}"], tmp, [])
  let tree = trim_str(@utf8.decode_lossy(tree_b))
  let tc_dig = "tc:sha256:" + @ev.sha256_bytes_hex(lock_bytes)
  (tree, tc_dig)
}

///|
fn q16_cli_wb_write_tool_receipt(
  dir : String,
  tool : String,
  kind : String,
  res : @ev.EvidenceStatus,
  tree : String,
  tc_dig : String,
  dirty_count? : Int = 0,
  exit_code? : Int = 0,
) -> (String, String) {
  let r = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=res,
      evidence_level=if tool == "lean4" { @ev.L3 } else { @ev.L2 },
      tree~,
      dirty_count~,
      row="QA-" + tool + "-" + kind,
      method_name="formal-qa-" + kind,
      backend=tool,
      checker_digest=@ev.sha256_utf8_hex("mars1-q16-cli"),
      toolchain_digest=tc_dig,
      limits={ timeout_s: 120, memory_mb: Some(8192), cpu_cores: Some(4) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "qa-cli-lane", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-20T04:00:00Z",
        finished_at: "2026-12-20T04:00:02Z",
        exit_code,
        tool,
        command: [tool, "--qa", kind],
        host: "tyr-cli-wbtest",
      },
      extensions=[
        { key: "x-qa.control_kind", value: @ev.ExtString(kind) },
        { key: "x-qa.target_path", value: @ev.ExtString("qa/" + tool + "/" + kind) },
      ],
    ) {
    Ok(v) => v
    Err(e) => abort("q16_cli_wb_write_tool_receipt failed: " + @debug.to_string(e))
  }
  let raw = r.to_canonical_bytes()
  let path = dir + "/" + tool + "_" + kind + ".json"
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
test "T16 CLI: mars1 qa-suite passes on 10 installed tools + live Q11-19..22 and rejects forged T-OWN-02 credit, bad envelope, missing --run-ci-oracle, and poisoned cache" {
  let tmp = "/home/charl/.cache/ai-scratch/w4-t16-cache/cli-wb-qa-suite"
  let repo_dir = tmp + "/repo"
  let rcpt_dir = tmp + "/receipts"
  ignore(run_capture(["rm", "-rf", tmp], ".", []))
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
      tool,
      "positive",
      @ev.Passed,
      tree,
      tc_dig,
      exit_code=0,
    )
    let (np, ne) = q16_cli_wb_write_tool_receipt(
      rcpt_dir,
      tool,
      "negative",
      @ev.Failed,
      tree,
      tc_dig,
      exit_code=1,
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

  // 1. Positive end-to-end JSON pass
  let (rc_ok, out_ok) = exec_mars_inproc(base_args)
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"verdict\":\"passed\""))
  assert_true(out_ok.contains("\"installed_verified_count\":10"))
  assert_true(out_ok.contains("\"uninstalled_falsely_credited\":0"))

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

  // 4. Negative: injected poisoned cache in Q11-21 oracle rejected (rc=1)
  let args_poison = base_args.copy()
  args_poison.push("--inject-poisoned-cache")
  let (rc_poison, out_poison) = exec_mars_inproc(args_poison)
  assert_eq(rc_poison, 1)
  assert_true(out_poison.contains("\"cached_vs_fresh_ok\":false"))

  // 5. Negative: omitting --run-ci-oracle fails closed (rc=1)
  let args_no_ci = base_args.filter(fn(a) { a != "--run-ci-oracle" })
  let (rc_noci, out_noci) = exec_mars_inproc(args_no_ci)
  assert_eq(rc_noci, 1)
  assert_true(out_noci.contains("Q16[ci-oracle-not-run]"))

  // 6. Positive text format output
  let args_text = base_args.copy()
  args_text[10] = "text"
  let (rc_txt, out_txt) = exec_mars_inproc(args_text)
  assert_eq(rc_txt, 0)
  assert_true(out_txt.contains("mars1 qa-suite: passed"))
  assert_true(out_txt.contains("uninstalled jasminc [T-OWN-02]: status=NEEDS-RUN release_credit=false"))

  // 7. Negative: --inject-unguarded (Q11-22) fails closed (rc=1)
  let args_ung = base_args.copy()
  args_ung.push("--inject-unguarded")
  args_ung.push("PF-CLI-UNGUARDED")
  let (rc_ung, out_ung) = exec_mars_inproc(args_ung)
  assert_eq(rc_ung, 1)
  assert_true(out_ung.contains("\"ci_matrix_ok\":false"))

  // 8. Negative: missing --expected-envelope (ZERO self-hash fallback) fails closed (rc=1)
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

  // 9. Negative: dirty git workspace fails closed (rc=1)
  @fs.write_string_to_file(repo_dir + "/dirty.txt", "dirty\n") catch {
    _ => ()
  }
  let (rc_dirty, out_dirty) = exec_mars_inproc(base_args)
  assert_eq(rc_dirty, 1)
  assert_true(out_dirty.contains("Q16[dirty-tree-rejected]"))

  ignore(run_capture(["rm", "-rf", tmp], ".", []))
}
