///|
/// Live CLI tests for `mars1 derive-proof-policy`, `mars1 prove-receipt`, and
/// `mars1 verify-proof-receipt` (`V030-02` & `RB-30`).

///|
fn locate_repo_subdir(rel : String) -> String? {
  let candidates : Array[String] = [
    "../../" + rel,
    rel,
    "../" + rel,
  ]
  for c in candidates {
    let is_d = @fs.is_dir(c) catch { _ => false }
    if is_d {
      return Some(host_realpath(c))
    }
  }
  None
}

///|
test "rb30_live_prove_receipt_proofs_crypto_both_preludes_with_independent_policy" {
  let pkg_dir = match locate_repo_subdir("proofs/crypto") {
    Some(d) => d
    None => fail("could not locate proofs/crypto package directory")
  }
  let tmp = match host_mkdtemp("mars-rb30-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  let def_rec_path = tmp + "/default.receipt.json"
  let def_pol_path = tmp + "/default.policy.json"
  let mi_rec_path = tmp + "/machine_int.receipt.json"
  let mi_pol_path = tmp + "/machine_int.policy.json"

  // Verifier independently derives BOTH policies BEFORE running SMT proving!
  let (dp_def_rc, dp_def_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", pkg_dir, "--prelude", "default",
    "--output", def_pol_path,
  ])
  if dp_def_rc != 0 || !dp_def_out.contains("\"derived_independently\":true") {
    cleanup()
    fail("derive-proof-policy (default) failed: rc=" + dp_def_rc.to_string() + " out=" + dp_def_out)
  }
  let (dp_mi_rc, dp_mi_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", pkg_dir, "--prelude",
    "machine-int", "--output", mi_pol_path,
  ])
  if dp_mi_rc != 0 || !dp_mi_out.contains("\"derived_independently\":true") {
    cleanup()
    fail("derive-proof-policy (machine-int) failed: rc=" + dp_mi_rc.to_string() + " out=" + dp_mi_out)
  }

  // 1. Live `prove-receipt` under default-unbounded prelude
  let (def_rc, def_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "default",
    "--output", def_rec_path,
  ])
  if def_rc != 0 {
    cleanup()
    fail("expected default prove-receipt rc=0, got " + def_rc.to_string() + ": " + def_out)
  }
  let def_rec = match pr_parse_receipt_json(def_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(def_rec.prelude, @receipts.DefaultUnbounded)
  assert_true(def_rec.goals.length() >= 15)
  assert_eq(def_rec.summary.valid, def_rec.goals.length())
  assert_eq(def_rec.summary.failed, 0)
  assert_true(def_rec.whyml_digest.length() == 64)
  assert_true(def_rec.prelude_digest.length() == 64)
  assert_true(def_rec.candidate_digest.length() == 64)
  assert_true(def_rec.package_config_digest.length() == 64)
  for g in def_rec.goals {
    assert_eq(g.verdict, @receipts.Proved)
    assert_true(g.contract_digest.length() == 64)
    assert_true(g.source_span.contains(".mbt:"))
    assert_true(g.assumptions.is_empty())
  }

  let (vdef_rc, vdef_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
    def_pol_path,
  ])
  if vdef_rc != 0 || !vdef_out.contains("\"ok\":true") {
    cleanup()
    fail("expected default receipt verification pass, got rc=" + vdef_rc.to_string() + " out=" + vdef_out)
  }

  // 2. Live `prove-receipt` under machine-int prelude
  let (mi_rc, mi_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "machine-int",
    "--output", mi_rec_path,
  ])
  if mi_rc != 0 {
    if host_getenv("SELUNE_REQUIRE_FULL_SOLVERS") == "1" {
      cleanup()
      fail("expected machine-int prove-receipt rc=0, got " + mi_rc.to_string() + ": " + mi_out)
    }
    // Older Z3 4.x builds (e.g. distro apt z3 4.13.3 without cvc5) can return
    // `unknown`/`timeout` on nonlinear 64-bit NIA bounds in `mont_fe9_kernels.mbt`.
    // Verify fail-closed rejection on the partial receipt and still run all
    // cross-prelude and receipt-integrity negative controls honestly.
    let partial_rec = match pr_parse_receipt_json(mi_out) {
      Ok(r) => r
      Err(e) => {
        cleanup()
        fail("expected machine-int prove-receipt rc=0 (or parseable partial receipt), got " + mi_rc.to_string() + ": " + e + " raw=" + mi_out)
      }
    }
    let mut only_unknown_or_timeout = partial_rec.summary.valid > 0 &&
      partial_rec.summary.failed > 0 &&
      partial_rec.solver_version.contains("z3 4.")
    for g in partial_rec.goals {
      match g.verdict {
        @receipts.Proved | @receipts.Unknown | @receipts.Timeout => ()
        _ => only_unknown_or_timeout = false
      }
    }
    if !only_unknown_or_timeout {
      cleanup()
      fail("expected machine-int prove-receipt rc=0, got " + mi_rc.to_string() + ": " + mi_out)
    }
    // Partial receipt MUST be rejected fail-closed by verify-proof-receipt
    let (vpart_rc, _) = exec_mars_inproc([
      "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
      mi_pol_path,
    ])
    if vpart_rc == 0 {
      cleanup()
      fail("expected incomplete machine-int receipt to fail closed under verify-proof-receipt")
    }
    // Cross-prelude negative control still runs on the real default receipt vs machine-int policy
    let (cross_rc, cross_out) = exec_mars_inproc([
      "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
      mi_pol_path,
    ])
    if cross_rc == 0 ||
      !cross_out.contains("\"PreludePolicyMismatch\"") ||
      !cross_out.contains("\"PreludeDigestMismatch\"") {
      cleanup()
      fail("expected default receipt rejected by machine-int policy, got rc=" + cross_rc.to_string() + " out=" + cross_out)
    }
    // Negative controls 4 & 5 still run on the real passing default receipt & policy
    let fake_sum_rec : @receipts.ProofReceipt = {
      ..def_rec,
      summary: { valid: def_rec.goals.length() + 17, failed: 0 },
    }
    let fake_sum_path = tmp + "/fake_sum.receipt.json"
    ignore(
      write_text_checked(
        fake_sum_path,
        pr_receipt_to_json({
          receipt: fake_sum_rec,
          prove_exit_code: 0,
          raw_log: "",
          solver_path: "",
          solver_sha256: "",
          leaf_goal_count: fake_sum_rec.goals.length(),
          failure_task_pretty_by_goal: Map([]),
        }),
      ),
    )
    let (fsum_rc, fsum_out) = exec_mars_inproc([
      "mars1", "verify-proof-receipt", "--receipt", fake_sum_path, "--policy",
      def_pol_path,
    ])
    if fsum_rc == 0 || !fsum_out.contains("\"GoalSummaryCountMismatch\"") {
      cleanup()
      fail("expected GoalSummaryCountMismatch rejection, got rc=" + fsum_rc.to_string() + " out=" + fsum_out)
    }
    let def_pol_txt = @fs.read_file_to_string(def_pol_path) catch { _ => "" }
    let (pol_pkg, def_pol_struct) = match pr_parse_policy_json(def_pol_txt) {
      Ok(x) => x
      Err(e) => {
        cleanup()
        fail(e)
      }
    }
    let extra_gids = def_pol_struct.expected_goal_ids.copy()
    extra_gids.push("missing_expected_kernel'vc")
    let stricter_pol : @receipts.ProofGatePolicy = {
      ..def_pol_struct,
      expected_goal_ids: extra_gids,
    }
    let stricter_pol_path = tmp + "/stricter.policy.json"
    ignore(
      write_text_checked(
        stricter_pol_path,
        pr_policy_to_json(pol_pkg, stricter_pol),
      ),
    )
    let (miss_rc, miss_out) = exec_mars_inproc([
      "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
      stricter_pol_path,
    ])
    if miss_rc == 0 || !miss_out.contains("\"MissingExpectedGoalId\"") {
      cleanup()
      fail("expected missing goal ID rejection, got rc=" + miss_rc.to_string() + " out=" + miss_out)
    }
    println("[NOTE] proofs/crypto machine-int nonlinear NIA had " + partial_rec.summary.failed.to_string() + " unknown/timeout goals under " + partial_rec.solver_version + "; verified fail-closed rejection and all policy negative controls")
    cleanup()
    return
  }
  let mi_rec = match pr_parse_receipt_json(mi_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(mi_rec.prelude, @receipts.MachineInt)
  assert_true(mi_rec.goals.length() >= def_rec.goals.length())
  assert_eq(mi_rec.summary.valid, mi_rec.goals.length())
  assert_eq(mi_rec.summary.failed, 0)
  assert_true(mi_rec.prelude_digest != def_rec.prelude_digest)
  assert_eq(mi_rec.whyml_digest, def_rec.whyml_digest)

  let (vmi_rc, vmi_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    mi_pol_path,
  ])
  if vmi_rc != 0 ||
    !vmi_out.contains("\"ok\":true") ||
    !vmi_out.contains("\"proved_goal_count\":" + mi_rec.goals.length().to_string()) {
    cleanup()
    fail("expected machine-int receipt verification pass, got rc=" + vmi_rc.to_string() + " out=" + vmi_out)
  }

  // 3. Negative control: presenting real default-unbounded receipt to machine-int policy -> REJECTED
  let (cross_rc, cross_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
    mi_pol_path,
  ])
  if cross_rc == 0 ||
    !cross_out.contains("\"PreludePolicyMismatch\"") ||
    !cross_out.contains("\"PreludeDigestMismatch\"") {
    cleanup()
    fail("expected default receipt rejected by machine-int policy, got rc=" + cross_rc.to_string() + " out=" + cross_out)
  }

  // 4. Negative control: summary count mismatch (summary.valid=63 vs 15 goals) -> REJECTED
  let fake_sum_rec : @receipts.ProofReceipt = {
    ..mi_rec,
    summary: { valid: 63, failed: 0 },
  }
  let fake_sum_path = tmp + "/fake_sum.receipt.json"
  ignore(
    write_text_checked(
      fake_sum_path,
      pr_receipt_to_json({
        receipt: fake_sum_rec,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: fake_sum_rec.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  let (fsum_rc, fsum_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", fake_sum_path, "--policy",
    mi_pol_path,
  ])
  if fsum_rc == 0 || !fsum_out.contains("\"GoalSummaryCountMismatch\"") {
    cleanup()
    fail("expected GoalSummaryCountMismatch rejection, got rc=" + fsum_rc.to_string() + " out=" + fsum_out)
  }

  // 5. Negative control: policy expecting one additional goal ID missing from receipt -> REJECTED
  let mi_pol_txt = @fs.read_file_to_string(mi_pol_path) catch { _ => "" }
  let (pol_pkg, mi_pol_struct) = match pr_parse_policy_json(mi_pol_txt) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let extra_gids = mi_pol_struct.expected_goal_ids.copy()
  extra_gids.push("missing_expected_kernel'vc")
  let stricter_pol : @receipts.ProofGatePolicy = {
    ..mi_pol_struct,
    expected_goal_ids: extra_gids,
  }
  let stricter_pol_path = tmp + "/stricter.policy.json"
  ignore(
    write_text_checked(
      stricter_pol_path,
      pr_policy_to_json(pol_pkg, stricter_pol),
    ),
  )
  let (miss_rc, miss_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    stricter_pol_path,
  ])
  if miss_rc == 0 || !miss_out.contains("\"MissingExpectedGoalId\"") {
    cleanup()
    fail("expected missing goal ID rejection, got rc=" + miss_rc.to_string() + " out=" + miss_out)
  }

  cleanup()
}

///|
test "v030_02_live_libs_ramdisk_proofs_default_and_machine_int_positive_goals" {
  let pkg_dir = match locate_repo_subdir("libs/ramdisk/proofs") {
    Some(d) => d
    None => fail("could not locate libs/ramdisk/proofs package directory")
  }
  let tmp = match host_mkdtemp("mars-rd-proofs-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  let def_rec_path = tmp + "/rd_default.receipt.json"
  let def_pol_path = tmp + "/rd_default.policy.json"
  let mi_rec_path = tmp + "/rd_mi.receipt.json"
  let mi_pol_path = tmp + "/rd_mi.policy.json"

  // Independently derive policies (exact Why3 leaf task inventory, ignoring verdicts)
  let (dp_def_rc, dp_def_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", pkg_dir, "--prelude", "default",
    "--output", def_pol_path,
  ])
  if dp_def_rc != 0 {
    cleanup()
    fail("ramdisk derive-proof-policy default failed: " + dp_def_out)
  }
  let (_, def_pol_struct) = match pr_parse_policy_json(dp_def_out) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let def_expected = def_pol_struct.expected_goal_ids.length()
  assert_true(def_expected >= 33)

  let (dp_mi_rc, dp_mi_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", pkg_dir, "--prelude",
    "machine-int", "--output", mi_pol_path,
  ])
  if dp_mi_rc != 0 {
    cleanup()
    fail("ramdisk derive-proof-policy machine-int failed: " + dp_mi_out)
  }
  let (_, mi_pol_struct) = match pr_parse_policy_json(dp_mi_out) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  // Why3 VC splitting can vary slightly across Z3 solver versions (e.g. 63 on Z3 5.x, 70 on Z3 4.x);
  // assert exact parity between independently derived policy, produced receipt, and verifier.
  let mi_expected = mi_pol_struct.expected_goal_ids.length()
  assert_true(mi_expected >= 63)
  assert_true(mi_expected > def_expected)

  // 1. Default prelude: all derived positive goals == summary.valid
  let (def_rc, def_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "default",
    "--output", def_rec_path,
  ])
  if def_rc != 0 {
    cleanup()
    fail("ramdisk default prove-receipt failed: " + def_out)
  }
  let def_rec = match pr_parse_receipt_json(def_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(def_rec.summary.valid, def_expected)
  assert_eq(def_rec.summary.failed, 0)
  assert_eq(def_rec.goals.length(), def_expected)
  let (vdef_rc, vdef_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
    def_pol_path,
  ])
  if vdef_rc != 0 ||
    !vdef_out.contains("\"ok\":true") ||
    !vdef_out.contains("\"proved_goal_count\":" + def_expected.to_string()) {
    cleanup()
    fail("ramdisk default verify failed: rc=" + vdef_rc.to_string() + " out=" + vdef_out)
  }

  // 2. Machine-int prelude: exact derived positive goals == summary.valid
  let (mi_rc, mi_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "machine-int",
    "--output", mi_rec_path,
  ])
  if mi_rc != 0 {
    cleanup()
    fail("ramdisk machine-int prove-receipt failed: " + mi_out)
  }
  let mi_rec = match pr_parse_receipt_json(mi_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(mi_rec.summary.valid, mi_expected)
  assert_eq(mi_rec.summary.failed, 0)
  assert_eq(mi_rec.goals.length(), mi_expected)
  let mut split_count = 0
  let mut root_proved = false
  for g in mi_rec.goals {
    assert_eq(g.verdict, @receipts.Proved)
    assert_true(g.contract_digest.length() == 64)
    if g.goal_id.has_prefix("supersede_chain_path_strict'vc.0.") {
      assert_eq(g.symbol, "supersede_chain_path_strict")
      split_count = split_count + 1
    }
    if g.goal_id == "supersede_chain_path_strict'vc" {
      assert_eq(g.symbol, "supersede_chain_path_strict")
      root_proved = true
    }
  }
  // Why3 splitting is solver-dependent: Z3 5.5 proves this goal unsplit
  // (`...'vc`), older solvers split it into >= 31 leaf subgoals. Either
  // shape is a full proof; a partial split or a missing goal is not.
  assert_true(root_proved || split_count >= 31)

  let (vmi_rc, vmi_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    mi_pol_path,
  ])
  if vmi_rc != 0 ||
    !vmi_out.contains("\"ok\":true") ||
    !vmi_out.contains("\"proved_goal_count\":" + mi_expected.to_string()) {
    cleanup()
    fail("ramdisk machine-int verify failed: rc=" + vmi_rc.to_string() + " out=" + vmi_out)
  }

  // 3. Cut-receipt negative control: drop split leaves of `supersede_chain_path_strict'vc`
  //    and adjust summary.valid accordingly -> REJECTED with MissingExpectedGoalId!
  let cut_goals : Array[@receipts.GoalVerdictRecord] = []
  for g in mi_rec.goals {
    if !g.goal_id.has_prefix("supersede_chain_path_strict") ||
      g.goal_id == "supersede_chain_path_strict'vc.0.0" {
      cut_goals.push(g)
    }
  }
  assert_true(cut_goals.length() < mi_expected)
  let cut_rec : @receipts.ProofReceipt = {
    ..mi_rec,
    summary: { valid: cut_goals.length(), failed: 0 },
    goals: cut_goals,
  }
  let cut_path = tmp + "/cut.json"
  ignore(
    write_text_checked(
      cut_path,
      pr_receipt_to_json({
        receipt: cut_rec,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: cut_rec.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  let (cut_rc, cut_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", cut_path, "--policy",
    mi_pol_path,
  ])
  if cut_rc == 0 || !cut_out.contains("\"MissingExpectedGoalId\"") {
    cleanup()
    fail("expected cut receipt rejected with MissingExpectedGoalId, got rc=" + cut_rc.to_string() + " out=" + cut_out)
  }

  // 4. Padded-receipt negative control: append `bogus'vc` and adjust summary.valid
  //    -> REJECTED with UnexpectedGoalInReceipt!
  let extra_goals = mi_rec.goals.copy()
  extra_goals.push({
    ..mi_rec.goals[0],
    symbol: "bogus",
    goal_id: "bogus'vc",
  })
  assert_eq(extra_goals.length(), mi_expected + 1)
  let extra_rec : @receipts.ProofReceipt = {
    ..mi_rec,
    summary: { valid: extra_goals.length(), failed: 0 },
    goals: extra_goals,
  }
  let extra_path = tmp + "/extra.json"
  ignore(
    write_text_checked(
      extra_path,
      pr_receipt_to_json({
        receipt: extra_rec,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: extra_rec.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  let (extra_rc, extra_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", extra_path, "--policy",
    mi_pol_path,
  ])
  if extra_rc == 0 || !extra_out.contains("\"UnexpectedGoalInReceipt\"") {
    cleanup()
    fail("expected extra receipt rejected with UnexpectedGoalInReceipt, got rc=" + extra_rc.to_string() + " out=" + extra_out)
  }

  cleanup()
}

///|
test "v030_02_end_to_end_real_imported_contract_and_negative_controls" {
  let tmp = match host_mkdtemp("mars-imp-e2e-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let dep_dir = tmp + "/dep"
  let caller_dir = tmp + "/caller"
  ignore(host_mkdir_p(dep_dir))
  ignore(host_mkdir_p(caller_dir))
  ignore(
    write_text_checked(
      tmp + "/moon.mod",
      "name = \"probe/imp_e2e\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_checked(dep_dir + "/moon.pkg", "proof_enabled = true\n"))
  ignore(
    write_text_checked(
      dep_dir + "/dep.mbt",
      "pub fn clamp_nonneg(x : Int64) -> Int64 where {\n  proof_ensure: res => res >= 0L,\n} {\n  if x < 0L { 0L } else { x }\n}\n",
    ),
  )
  ignore(
    write_text_checked(
      caller_dir + "/moon.pkg",
      "proof_enabled = true\n\nimport {\n  \"probe/imp_e2e/dep\" @dep,\n}\n",
    ),
  )
  ignore(
    write_text_checked(
      caller_dir + "/caller.mbt",
      "pub fn clamp_twice(x : Int64) -> Int64 where {\n  proof_ensure: res => res >= 0L,\n} {\n  @dep.clamp_nonneg(@dep.clamp_nonneg(x))\n}\n",
    ),
  )

  let dep_pol_path = tmp + "/dep.policy.json"
  let caller_pol_path = tmp + "/caller.policy.json"
  let dep_rec_path = tmp + "/dep.receipt.json"
  let caller_rec_path = tmp + "/caller.receipt.json"

  // Verifier independently derives BOTH dependency & caller policies!
  let (dp1_rc, dp1_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", dep_dir, "--prelude",
    "machine-int", "--output", dep_pol_path,
  ])
  if dp1_rc != 0 {
    cleanup()
    fail("dep derive-proof-policy failed: " + dp1_out)
  }
  let (dp2_rc, dp2_out) = exec_mars_inproc([
    "mars1", "derive-proof-policy", "--package", caller_dir, "--prelude",
    "machine-int", "--output", caller_pol_path,
  ])
  if dp2_rc != 0 {
    cleanup()
    fail("caller derive-proof-policy failed: " + dp2_out)
  }
  let (_, caller_pol) = match pr_parse_policy_json(dp2_out) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(caller_pol.required_dependencies, ["probe/imp_e2e/dep"])
  assert_eq(caller_pol.required_imported_contracts.length(), 1)
  assert_eq(caller_pol.required_imported_contracts[0].symbol, "clamp_nonneg")

  // Run live `prove-receipt` on `dep` and `caller`
  let (pr1_rc, pr1_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", dep_dir, "--prelude", "machine-int",
    "--output", dep_rec_path,
  ])
  if pr1_rc != 0 {
    cleanup()
    fail("dep prove-receipt failed: " + pr1_out)
  }
  let (pr2_rc, pr2_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", caller_dir, "--prelude",
    "machine-int", "--dep-receipt", dep_rec_path, "--output", caller_rec_path,
  ])
  if pr2_rc != 0 {
    cleanup()
    fail("caller prove-receipt failed: " + pr2_out)
  }
  let dep_rec = match pr_parse_receipt_json(pr1_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let caller_rec = match pr_parse_receipt_json(pr2_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // Verify producer emitted REAL non-empty `dependencies` + `imported_contracts`
  assert_eq(caller_rec.dependencies, ["probe/imp_e2e/dep"])
  assert_eq(caller_rec.imported_contracts.length(), 1)
  assert_eq(caller_rec.imported_contracts[0].package_name, "probe/imp_e2e/dep")
  assert_eq(caller_rec.imported_contracts[0].symbol, "clamp_nonneg")
  assert_eq(
    caller_rec.imported_contracts[0].contract_digest,
    dep_rec.goals[0].contract_digest,
  )
  assert_eq(
    caller_rec.imported_contracts[0].receipt_digest,
    dep_rec.canonical_digest(),
  )

  // (a) End-to-end verification with independent policies + dep receipt PASSES!
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_rec_path, "--policy",
    caller_pol_path, "--dep-receipt", dep_rec_path, "--dep-policy", dep_pol_path,
  ])
  if ok_rc != 0 || !ok_out.contains("\"ok\":true") {
    cleanup()
    fail("expected e2e imported-contract verification pass, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }

  // (b) Negative control: dropping dependency receipt -> REJECTED (`MissingDependencyReceipt`)
  let (nodr_rc, nodr_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_rec_path, "--policy",
    caller_pol_path, "--dep-policy", dep_pol_path,
  ])
  if nodr_rc == 0 || !nodr_out.contains("\"MissingDependencyReceipt\"") {
    cleanup()
    fail("expected MissingDependencyReceipt when dep receipt dropped, got rc=" + nodr_rc.to_string() + " out=" + nodr_out)
  }

  // (c) Negative control: dropping independent dependency policy -> REJECTED (`MissingDependencyPolicy`)
  let (nodp_rc, nodp_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_rec_path, "--policy",
    caller_pol_path, "--dep-receipt", dep_rec_path,
  ])
  if nodp_rc == 0 || !nodp_out.contains("\"MissingDependencyPolicy\"") {
    cleanup()
    fail("expected MissingDependencyPolicy when dep policy dropped, got rc=" + nodp_rc.to_string() + " out=" + nodp_out)
  }

  // (d) Negative control: mutating imported contract digest -> REJECTED (`ImportedContractMismatch`)
  let bad_imp : @receipts.ImportedContractRef = {
    ..caller_rec.imported_contracts[0],
    contract_digest: "0000000000000000000000000000000000000000000000000000000000000000",
  }
  let mut_caller : @receipts.ProofReceipt = {
    ..caller_rec,
    imported_contracts: [bad_imp],
  }
  let mut_caller_path = tmp + "/caller_mut.receipt.json"
  ignore(
    write_text_checked(
      mut_caller_path,
      pr_receipt_to_json({
        receipt: mut_caller,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: mut_caller.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  let (mut_rc, mut_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mut_caller_path, "--policy",
    caller_pol_path, "--dep-receipt", dep_rec_path, "--dep-policy", dep_pol_path,
  ])
  if mut_rc == 0 ||
    !mut_out.contains("\"ImportedContractMismatch\"") ||
    !mut_out.contains("\"ContractDigestMismatch\"") {
    cleanup()
    fail("expected ImportedContractMismatch on mutated contract digest, got rc=" + mut_rc.to_string() + " out=" + mut_out)
  }

  cleanup()
}

///|
test "rb30_live_overflow_probe_emits_3_leaf_goals_and_retains_timeout" {
  let tmp = match host_mkdtemp("mars-rb30-ov-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  ignore(
    write_text_checked(
      tmp + "/moon.mod",
      "name = \"probe/ov_cli\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_checked(tmp + "/moon.pkg", "proof_enabled = true\n"))
  ignore(
    write_text_checked(
      tmp + "/ov.mbt",
      "pub fn unchecked_inc(x : Int64) -> Int64 where {\n  proof_require: x >= 0L,\n  proof_ensure: res => res > x,\n} {\n  x + 1L\n}\n",
    ),
  )
  let mi_rec_path = tmp + "/ov_mi.receipt.json"
  let mi_pol_path = tmp + "/ov_mi.policy.json"
  let (mi_rc, mi_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", tmp, "--prelude", "machine-int",
    "--output", mi_rec_path, "--policy-out", mi_pol_path,
  ])
  if mi_rc == 0 {
    cleanup()
    fail("expected machine-int overflow probe to fail prove-receipt, got rc=0: " + mi_out)
  }
  let rec = match pr_parse_receipt_json(mi_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  // Exact Why3 split leaf goals: 2 valid + 1 timeout == 3 leaf goals
  assert_eq(rec.summary.valid, 2)
  assert_eq(rec.summary.failed, 1)
  assert_eq(rec.goals.length(), 3)
  let mut timeout_cnt = 0
  let mut proved_cnt = 0
  for g in rec.goals {
    assert_eq(g.symbol, "unchecked_inc")
    if g.verdict == @receipts.Timeout {
      timeout_cnt = timeout_cnt + 1
    } else if g.verdict == @receipts.Proved {
      proved_cnt = proved_cnt + 1
    }
  }
  assert_eq(proved_cnt, 2)
  assert_eq(timeout_cnt, 1)

  let (v_rc, v_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    mi_pol_path,
  ])
  if v_rc == 0 ||
    !v_out.contains("\"NonProvedVerdict\"") ||
    !v_out.contains("\"timeout\"") {
    cleanup()
    fail("expected verify-proof-receipt to reject and retain timeout, got rc=" + v_rc.to_string() + " out=" + v_out)
  }
  cleanup()
}

///|
test "rb30_session_parser_obsolete_proof_truncated_xml_and_nonempty_target_dir_refused" {
  // 1. Session XML parser MUST skip `<proof obsolete="true">` and NEVER yield Proved
  let obs_xml =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<why3session shape_version="6">
    #|<prover id="0" name="Z3" version="5.3.3" timelimit="0.2" steplimit="0" memlimit="1000"/>
    #|<file format="whyml">
    #|<path name=".."/><path name=".."/><path name="pkg_obs.mlw"/>
    #|<theory name="Pkg_obs">
    #| <goal name="clamp_nonneg&#39;vc" expl="VC for clamp_nonneg">
    #| <proof prover="0" obsolete="true"><result status="valid" time="0.005" steps="100"/></proof>
    #| </goal>
    #|</theory>
    #|</file>
    #|</why3session>
  let parsed_obs = match pr_parse_why3_session_xml(obs_xml) {
    Ok(p) => p
    Err(e) => fail("unexpected parse error on single-file obsolete xml: " + e)
  }
  assert_eq(parsed_obs.skipped_obsolete_proofs, 1)
  assert_eq(parsed_obs.leaves.length(), 1)
  assert_eq(parsed_obs.leaves[0].goal_id, "clamp_nonneg'vc")
  assert_eq(parsed_obs.leaves[0].verdict, @receipts.Unknown)
  assert_eq(parsed_obs.session_mlw_rel_path, "../../pkg_obs.mlw")

  // 2. Truncated XML (missing </why3session> / unclosed <goal>) MUST return Err
  let trunc_xml =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<why3session shape_version="6">
    #|<file format="whyml"><path name="pkg_obs.mlw"/>
    #| <goal name="clamp_nonneg&#39;vc">
    #| <proof prover="0"><result status="valid"/></proof>
  match pr_parse_why3_session_xml(trunc_xml) {
    Ok(_) => fail("expected truncated XML to fail parsing")
    Err(_) => ()
  }

  // 3. Stale multi-<file> session XML MUST return Err
  let multi_file_xml =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<why3session shape_version="6">
    #|<file format="whyml"><path name="pkg_obs.mlw"/><theory name="T"><goal name="f&#39;vc"><proof prover="0"><result status="valid"/></proof></goal></theory></file>
    #|<file format="whyml"><path name="pkg_obs.mlw"/><theory name="T"><goal name="f&#39;vc"><proof prover="0" obsolete="true"><result status="valid"/></proof></goal></theory></file>
    #|</why3session>
  match pr_parse_why3_session_xml(multi_file_xml) {
    Ok(_) => fail("expected multi-<file> stale session XML to fail parsing")
    Err(_) => ()
  }

  // 4. Live non-empty `--target-dir` MUST be refused with exit code 1 (`TargetDirNotEmpty`)
  let tmp = match host_mkdtemp("mars-rb30-tdir-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let pkg_dir = tmp + "/pkg"
  let tdir = tmp + "/target"
  ignore(host_mkdir_p(pkg_dir))
  ignore(host_mkdir_p(tdir))
  ignore(
    write_text_checked(
      pkg_dir + "/moon.mod",
      "name = \"probe/tdir_hygiene\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_checked(pkg_dir + "/moon.pkg", "proof_enabled = true\n"))
  ignore(
    write_text_checked(
      pkg_dir + "/p.mbt",
      "pub fn clamp_nonneg(x : Int64) -> Int64 where {\n  proof_ensure: res => res >= 0L,\n} {\n  if x < 0L { 0L } else { x }\n}\n",
    ),
  )

  // First run against empty `tdir` succeeds
  let (r1, out1) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "machine-int",
    "--target-dir", tdir, "--output", tmp + "/a.json",
  ])
  if r1 != 0 {
    cleanup()
    fail("expected first prove-receipt on empty target-dir to pass, got rc=" + r1.to_string() + " out=" + out1)
  }

  // Second run reusing now-non-empty `tdir` MUST fail with exit 1 (`TargetDirNotEmpty`)
  let (r2, out2) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "machine-int",
    "--target-dir", tdir, "--output", tmp + "/b.json",
  ])
  if r2 != 1 || !out2.contains("TargetDirNotEmpty") {
    cleanup()
    fail("expected reused non-empty target-dir refused with rc=1 TargetDirNotEmpty, got rc=" + r2.to_string() + " out=" + out2)
  }

  cleanup()
}

///|
test "cr06_d410_verify_proof_receipt_rejects_25_goal_receipt_against_30_goal_package" {
  let tmp = match host_mkdtemp("mars-cr06-pkg30-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  // 1. Build a synthetic package containing 30 contracted functions (25 base + 5 mont_fe9)
  let pkg_dir = tmp + "/pkg30"
  ignore(host_mkdir_p(pkg_dir))
  ignore(
    write_text_checked(
      pkg_dir + "/moon.mod",
      "name = \"probe/pkg30_completeness\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_checked(pkg_dir + "/moon.pkg", "proof_enabled = true\n"))
  let base_sb = StringBuilder()
  for k = 1; k <= 25; k = k + 1 {
    let idx = if k < 10 { "0" + k.to_string() } else { k.to_string() }
    base_sb.write_string(
      "pub fn kernel_" +
      idx +
      "(x : Int64) -> Int64 where {\n  proof_require: x >= 0L,\n  proof_ensure: res => res >= 0L,\n} {\n  x\n}\n\n",
    )
  }
  ignore(write_text_checked(pkg_dir + "/base_kernels.mbt", base_sb.to_string()))

  let mont_syms : Array[String] = [
    "fe9_secp256k1_schoolbook_max_bound",
    "fe9_secp256k1_fold261_step_bound",
    "fe9_p256_solinas_col_bound",
    "mont_cios_mac32_no_overflow",
    "low_s_canonical_involution_bound",
  ]
  let mont_sb = StringBuilder()
  for sym in mont_syms {
    mont_sb.write_string(
      "pub fn " +
      sym +
      "(x : Int64) -> Int64 where {\n  proof_require: x >= 0L,\n  proof_ensure: res => res >= 0L,\n} {\n  x\n}\n\n",
    )
  }
  ignore(
    write_text_checked(pkg_dir + "/mont_fe9_kernels.mbt", mont_sb.to_string()),
  )

  let (pkg_name, extracted_syms, live_cand_sha) = match
    pr_load_pkg_contract_surface(pkg_dir) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(pkg_name, "probe/pkg30_completeness")
  assert_eq(extracted_syms.length(), 30)

  let (_, cfg_sha) = pr_concat_file_bytes_sha256([
    pkg_dir + "/moon.mod",
    pkg_dir + "/moon.pkg",
  ])
  let whyml_sha = pr_sha256_utf8_hex("whyml-pkg30")
  let prelude_sha = pr_sha256_utf8_hex("prelude-mi")
  let unb_sha = pr_sha256_utf8_hex("prelude-def")

  // 2. Construct a self-consistent 25-goal receipt AND matching 25-goal policy (omitting all 5 mont_fe9 functions)
  let goals25 : Array[@receipts.GoalVerdictRecord] = []
  let req25 : Array[String] = []
  let gids25 : Array[String] = []
  let cdigs25 : Array[@receipts.ExpectedContractDigest] = []
  for k = 1; k <= 25; k = k + 1 {
    let idx = if k < 10 { "0" + k.to_string() } else { k.to_string() }
    let sym = "kernel_" + idx
    let gid = sym + "'vc"
    let cdig = pr_sha256_utf8_hex("contract-" + sym)
    req25.push(sym)
    gids25.push(gid)
    cdigs25.push({ symbol: sym, contract_digest: cdig })
    goals25.push({
      symbol: sym,
      goal_id: gid,
      source_span: "base_kernels.mbt:1-5",
      contract_digest: cdig,
      verdict: @receipts.Proved,
      assumptions: [],
    })
  }
  let rec25 : @receipts.ProofReceipt = {
    package_name: pkg_name,
    package_config_digest: cfg_sha,
    target: @receipts.Native,
    prelude: @receipts.MachineInt,
    prelude_digest: prelude_sha,
    toolchain_version: "moon 1.0",
    core_library_version: "core 1.0",
    why3_driver_version: "why3 1.8",
    solver_version: "z3 5.3",
    whyml_digest: whyml_sha,
    candidate_digest: live_cand_sha,
    summary: { valid: 25, failed: 0 },
    dependencies: [],
    imported_contracts: [],
    goals: goals25,
    parent_leaf_sets: @receipts.derive_parent_leaf_sets(goals25),
  }
  let pol25 : @receipts.ProofGatePolicy = {
    required_prelude: @receipts.MachineInt,
    expected_prelude_digest: prelude_sha,
    known_unbounded_prelude_digest: unb_sha,
    expected_package_config_digest: cfg_sha,
    expected_candidate_digest: live_cand_sha,
    expected_whyml_digest: whyml_sha,
    expected_target: @receipts.Native,
    expected_toolchain_version: "moon 1.0",
    expected_core_library_version: "core 1.0",
    expected_why3_driver_version: "why3 1.8",
    expected_solver_version: "z3 5.3",
    required_symbols: req25,
    expected_goal_ids: gids25,
    expected_contract_digests: cdigs25,
    required_dependencies: [],
    required_imported_contracts: [],
    allow_assumptions: false,
    require_transitive_closure: false,
  }
  let rec25_path = tmp + "/rec25.json"
  let pol25_path = tmp + "/pol25.json"
  ignore(
    write_text_checked(
      rec25_path,
      pr_receipt_to_json({
        receipt: rec25,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: rec25.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  ignore(write_text_checked(pol25_path, pr_policy_to_json(pkg_name, pol25)))

  // Without --package (and non-workspace synthetic package), policy-only check saw 25==25,
  // but WITH `--package pkg30`, `verify-proof-receipt` MUST FAIL CLOSED on all 5 missing contracted symbols!
  let (fail_rc, fail_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", rec25_path, "--policy",
    pol25_path, "--package", pkg_dir,
  ])
  if fail_rc != 1 ||
    !fail_out.contains("\"ok\":false") ||
    !fail_out.contains("\"MissingContractedSymbol\"") {
    cleanup()
    fail("expected 25-goal receipt to fail closed against 30-goal package, got rc=" + fail_rc.to_string() + " out=" + fail_out)
  }
  for sym in mont_syms {
    if !fail_out.contains(sym) {
      cleanup()
      fail("expected missing contracted symbol '" + sym + "' reported in rejection output: " + fail_out)
    }
  }

  // 3. Complete 30-goal receipt + policy MUST PASS against `--package pkg30`
  let goals30 = goals25.copy()
  let req30 = req25.copy()
  let gids30 = gids25.copy()
  let cdigs30 = cdigs25.copy()
  for sym in mont_syms {
    let gid = sym + "'vc"
    let cdig = pr_sha256_utf8_hex("contract-" + sym)
    req30.push(sym)
    gids30.push(gid)
    cdigs30.push({ symbol: sym, contract_digest: cdig })
    goals30.push({
      symbol: sym,
      goal_id: gid,
      source_span: "mont_fe9_kernels.mbt:1-5",
      contract_digest: cdig,
      verdict: @receipts.Proved,
      assumptions: [],
    })
  }
  let rec30 : @receipts.ProofReceipt = {
    ..rec25,
    summary: { valid: 30, failed: 0 },
    goals: goals30,
    parent_leaf_sets: @receipts.derive_parent_leaf_sets(goals30),
  }
  let pol30 : @receipts.ProofGatePolicy = {
    ..pol25,
    required_symbols: req30,
    expected_goal_ids: gids30,
    expected_contract_digests: cdigs30,
  }
  let rec30_path = tmp + "/rec30.json"
  let pol30_path = tmp + "/pol30.json"
  ignore(
    write_text_checked(
      rec30_path,
      pr_receipt_to_json({
        receipt: rec30,
        prove_exit_code: 0,
        raw_log: "",
        solver_path: "",
        solver_sha256: "",
        leaf_goal_count: rec30.goals.length(),
        failure_task_pretty_by_goal: Map([]),
      }),
    ),
  )
  ignore(write_text_checked(pol30_path, pr_policy_to_json(pkg_name, pol30)))
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", rec30_path, "--policy",
    pol30_path, "--package", pkg_dir,
  ])
  if ok_rc != 0 || !ok_out.contains("\"ok\":true") || !ok_out.contains("\"proved_goal_count\":30") {
    cleanup()
    fail("expected 30-goal receipt to pass against 30-goal package, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }

  // 4. Confirm live `proofs/crypto` extractor discovers all 30 contracted functions including mont_fe9_kernels.mbt
  match locate_repo_subdir("proofs/crypto") {
    Some(crypto_pkg) =>
      match pr_load_pkg_contract_surface(crypto_pkg) {
        Ok((_, crypto_syms, _)) => {
          assert_true(crypto_syms.length() >= 30)
          for sym in mont_syms {
            assert_true(crypto_syms.contains(sym))
          }
        }
        Err(e) => {
          cleanup()
          fail(e)
        }
      }
    None => ()
  }

  cleanup()
}
