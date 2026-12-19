///|
/// Whitebox tests for `W1-04` (`Q02-55`, `Q02-56`): moon-prove runner verdict
/// conversion in `libs/mars/cmd/backends.mbt`.

///|
fn w104_mk_live_out(
  symbol : String,
  goal_id : String,
  verdict : @receipts.ProofGoalVerdict,
  raw_log : String,
  prove_exit_code : Int,
  failure_task_pretty_by_goal? : Map[String, String] = Map([]),
) -> (LiveProofReceiptOutput, @receipts.ProofGatePolicy) {
  let sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let valid_cnt = if verdict == @receipts.Proved { 1 } else { 0 }
  let fail_cnt = if verdict == @receipts.Proved { 0 } else { 1 }
  let goals : Array[@receipts.GoalVerdictRecord] = [
    {
      symbol,
      goal_id,
      source_span: "probe.mbt:1-8",
      contract_digest: sha,
      verdict,
      assumptions: [],
    },
  ]
  let live_out : LiveProofReceiptOutput = {
    receipt: {
      package_name: "hoskinson/w104_probe",
      package_config_digest: sha,
      target: @receipts.Native,
      prelude: @receipts.MachineInt,
      prelude_digest: sha,
      toolchain_version: "moonc v1.0.0-rc2",
      core_library_version: "1.0.0-rc2",
      why3_driver_version: "why3 1.7.2",
      solver_version: "z3 5.3.3",
      whyml_digest: sha,
      candidate_digest: sha,
      summary: { valid: valid_cnt, failed: fail_cnt },
      dependencies: [],
      imported_contracts: [],
      goals,
      parent_leaf_sets: @receipts.derive_parent_leaf_sets(goals),
    },
    prove_exit_code,
    raw_log,
    solver_path: "/usr/bin/z3",
    solver_sha256: sha,
    leaf_goal_count: 1,
    failure_task_pretty_by_goal,
  }
  let pol : @receipts.ProofGatePolicy = {
    required_prelude: @receipts.MachineInt,
    expected_prelude_digest: sha,
    known_unbounded_prelude_digest: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    expected_package_config_digest: sha,
    expected_candidate_digest: sha,
    expected_whyml_digest: sha,
    expected_target: @receipts.Native,
    expected_toolchain_version: "moonc v1.0.0-rc2",
    expected_core_library_version: "1.0.0-rc2",
    expected_why3_driver_version: "why3 1.7.2",
    expected_solver_version: "z3 5.3.3",
    required_symbols: [symbol],
    expected_goal_ids: [goal_id],
    expected_contract_digests: [{ symbol, contract_digest: sha }],
    required_dependencies: [],
    required_imported_contracts: [],
    allow_assumptions: false,
    require_transitive_closure: false,
  }
  (live_out, pol)
}

///|
test "W1-04 (Q02-55 & Q02-56): moon-prove runner verdict conversion enforces witness replay and in_bounds reason_code" {
  let mismatches : Array[String] = []

  // (1) Q02-55: Disproved goal with ABSENT witness -> MUST emit `failed` (NOT `counterexample`!)
  let (out_absent, pol_absent) = w104_mk_live_out(
    "add_safe",
    "add_safe'vc.0",
    @receipts.Disproved,
    "goal add_safe'vc.0: disproved",
    1,
  )
  let v_absent = convert_moon_prove_runner_outcome(
    out_absent, pol_absent, "add_safe",
  )
  if v_absent.live_status != "failed" ||
    v_absent.reason_code != "unconfirmed-counterexample" ||
    v_absent.witness_input is Some(_) ||
    v_absent.witness_replay_confirmed {
    mismatches.push(
      "(1) absent-witness: got status=" +
      v_absent.live_status +
      " reason=" +
      v_absent.reason_code +
      " (want failed / unconfirmed-counterexample)",
    )
  }

  // (2) Q02-55: Disproved goal with UNREPRODUCED witness -> MUST emit `failed` (NOT `counterexample`!)
  let v_unrepro = convert_moon_prove_runner_outcome(
    out_absent,
    pol_absent,
    "add_safe",
    witness_replays=[
      {
        goal_id: "add_safe'vc.0",
        task_pretty: "goal add_safe'vc.0",
        witness_input: Some("a = 10, b = 20"),
        replay_reproduced_violation: false,
      },
    ],
  )
  if v_unrepro.live_status != "failed" ||
    v_unrepro.reason_code != "unconfirmed-counterexample" ||
    v_unrepro.witness_input is Some(_) ||
    v_unrepro.witness_replay_confirmed {
    mismatches.push(
      "(2) unreproduced-witness: got status=" +
      v_unrepro.live_status +
      " reason=" +
      v_unrepro.reason_code +
      " (want failed / unconfirmed-counterexample)",
    )
  }

  // (3) Q02-55: Disproved goal with REPLAY-CONFIRMED concrete witness -> MUST emit `counterexample` + attached witness!
  let v_replayed = convert_moon_prove_runner_outcome(
    out_absent,
    pol_absent,
    "add_safe",
    witness_replays=[
      {
        goal_id: "add_safe'vc.0",
        task_pretty: "goal add_safe'vc.0",
        witness_input: Some("a = 2147483647, b = 1"),
        replay_reproduced_violation: true,
      },
    ],
  )
  if v_replayed.live_status != "counterexample" ||
    v_replayed.witness_input != Some("a = 2147483647, b = 1") ||
    !v_replayed.witness_replay_confirmed {
    mismatches.push(
      "(3) replayed-witness: got status=" +
      v_replayed.live_status +
      " replay=" +
      v_replayed.witness_replay_confirmed.to_string() +
      " (want counterexample + confirmed witness)",
    )
  }

  // (4) Q02-56: Witnessless `in_bounds` timeout -> MUST emit `timeout` + `reason_code: "machine-int-in-bounds"`!
  let (out_ib, pol_ib) = w104_mk_live_out(
    "unchecked_inc",
    "unchecked_inc'vc.0",
    @receipts.Timeout,
    "task_pretty: goal unchecked_inc'vc.0: in_bounds (x + 1) -> Timeout (5.00s)",
    1,
  )
  let v_ib = convert_moon_prove_runner_outcome(out_ib, pol_ib, "unchecked_inc")
  if v_ib.live_status != "timeout" ||
    v_ib.reason_code != "machine-int-in-bounds" ||
    v_ib.witness_input is Some(_) ||
    v_ib.witness_replay_confirmed {
    mismatches.push(
      "(4) in_bounds-timeout: got status=" +
      v_ib.live_status +
      " reason=" +
      v_ib.reason_code +
      " (want timeout / machine-int-in-bounds)",
    )
  }

  if !mismatches.is_empty() {
    fail("W1-04 runner verdict mismatches: " + join_sep(mismatches, " | "))
  }

  // Verify every emitted outcome passes Q02-55 / Q02-56 gate conformance validation
  assert_eq(v_absent.outcomes.length(), 1)
  assert_true(
    @checker.validate_moon_prove_runner_outcome(v_absent.outcomes[0], "")
    is Ok(_),
  )
  assert_eq(v_unrepro.outcomes.length(), 1)
  assert_true(
    @checker.validate_moon_prove_runner_outcome(
      v_unrepro.outcomes[0], "goal add_safe'vc.0",
    )
    is Ok(_),
  )
  assert_eq(v_replayed.outcomes.length(), 1)
  assert_true(
    @checker.validate_moon_prove_runner_outcome(
      v_replayed.outcomes[0], "goal add_safe'vc.0",
    )
    is Ok(_),
  )
  assert_eq(v_ib.outcomes.length(), 1)
  assert_true(
    @checker.validate_moon_prove_runner_outcome(
      v_ib.outcomes[0],
      "task_pretty: goal unchecked_inc'vc.0: in_bounds (x + 1)",
    )
    is Ok(_),
  )
  assert_true(v_ib.detail.contains("reason_code=machine-int-in-bounds"))

  // (5) Blank/whitespace-only witness even with replay=true MUST STILL emit `failed` (Q02-55)
  let v_blank = convert_moon_prove_runner_outcome(
    out_absent,
    pol_absent,
    "add_safe",
    witness_replays=[
      {
        goal_id: "add_safe'vc.0",
        task_pretty: "goal add_safe'vc.0",
        witness_input: Some("   \t\n  "),
        replay_reproduced_violation: true,
      },
    ],
  )
  assert_eq(v_blank.live_status, "failed")
  assert_eq(v_blank.reason_code, "unconfirmed-counterexample")
  assert_eq(v_blank.witness_input, None)
  assert_false(v_blank.witness_replay_confirmed)

  // (6) `in_bounds` in goal_id with empty raw_log -> still `timeout` + `machine-int-in-bounds` (Q02-56)
  let (out_ib_gid, pol_ib_gid) = w104_mk_live_out(
    "mul_checked",
    "mul_checked'vc.in_bounds.0",
    @receipts.Timeout,
    "",
    1,
  )
  let v_ib_gid = convert_moon_prove_runner_outcome(
    out_ib_gid, pol_ib_gid, "mul_checked",
  )
  assert_eq(v_ib_gid.live_status, "timeout")
  assert_eq(v_ib_gid.reason_code, "machine-int-in-bounds")
  assert_true(v_ib_gid.detail.contains("reason_code=machine-int-in-bounds"))

  // (7) Non-in_bounds timeout -> `timeout` with empty reason_code (no spurious machine-int-in-bounds)
  let (out_to, pol_to) = w104_mk_live_out(
    "nonlinear_inv",
    "nonlinear_inv'vc.0",
    @receipts.Timeout,
    "Timeout (5.00s)",
    1,
  )
  let v_to = convert_moon_prove_runner_outcome(out_to, pol_to, "nonlinear_inv")
  assert_eq(v_to.live_status, "timeout")
  assert_eq(v_to.reason_code, "")

  // (8) Valid proved receipt + exit 0 -> `proved` with clean outcome
  let (out_ok, pol_ok) = w104_mk_live_out(
    "safe_ok",
    "safe_ok'vc.0",
    @receipts.Proved,
    "All goals proved",
    0,
  )
  let v_ok = convert_moon_prove_runner_outcome(out_ok, pol_ok, "safe_ok")
  assert_eq(v_ok.live_status, "proved")
  assert_eq(v_ok.reason_code, "")
  assert_eq(v_ok.goals_proved, 1)
  assert_eq(v_ok.outcomes.length(), 1)
  assert_eq(v_ok.outcomes[0].verdict, @checker.Proved)
}

///|
test "W1-04 proof.json failure task_pretty ingestion maps split leaf timeout to machine-int-in-bounds without cross-goal bleed" {
  let proof_json =
    #|{
    #|  "result": "failure",
    #|  "summary": { "valid": 2, "invalid": 0, "timeout": 1, "oom": 0, "step_limit": 0, "unknown": 0, "failure": 0 },
    #|  "failures": [
    #|    {
    #|      "goal": "add_unbounded'vc",
    #|      "full_name": "probe.w104_live.add_unbounded'vc",
    #|      "result": "Timeout",
    #|      "task_pretty": "theory VC\n  goal add_unbounded'vc : in_bounds (x + 1)\nend"
    #|    }
    #|  ]
    #|}
  let (ok, v_cnt, f_cnt, fail_verdicts, fail_tasks) = pr_parse_proof_json_report(
    proof_json,
  )
  assert_false(ok)
  assert_eq(v_cnt, 2)
  assert_eq(f_cnt, 1)
  assert_eq(fail_verdicts.get("add_unbounded'vc"), Some(@receipts.Timeout))
  assert_true(
    fail_tasks.get("add_unbounded'vc").unwrap_or("").contains("in_bounds"),
  )

  // Split leaf goal `add_unbounded'vc.0.1` with empty raw_log matches `.proof.json` `add_unbounded'vc`
  let (out_split, pol_split) = w104_mk_live_out(
    "add_unbounded",
    "add_unbounded'vc.0.1",
    @receipts.Timeout,
    "",
    1,
    failure_task_pretty_by_goal=fail_tasks,
  )
  let v_split = convert_moon_prove_runner_outcome(
    out_split, pol_split, "add_unbounded",
  )
  assert_eq(v_split.live_status, "timeout")
  assert_eq(v_split.reason_code, "machine-int-in-bounds")
  assert_eq(v_split.outcomes.length(), 1)
  assert_eq(v_split.outcomes[0].verdict, @checker.Timeout)
  assert_eq(v_split.outcomes[0].reason_code, "machine-int-in-bounds")
  assert_true(v_split.detail.contains("reason_code=machine-int-in-bounds"))

  // Negative check: unrelated timeout goal `other_fn'vc.0` MUST NOT inherit add_unbounded's task_pretty
  let (out_other, pol_other) = w104_mk_live_out(
    "other_fn",
    "other_fn'vc.0",
    @receipts.Timeout,
    "",
    1,
    failure_task_pretty_by_goal=fail_tasks,
  )
  let v_other = convert_moon_prove_runner_outcome(
    out_other, pol_other, "other_fn",
  )
  assert_eq(v_other.live_status, "timeout")
  assert_eq(v_other.reason_code, "")
}

///|
test "W1-04 live CLI (Q02-56): mars prove --format json ingests proof.json failures task_pretty for add_unbounded in_bounds timeout" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mars-w104-live-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  ignore(
    write_text_checked(
      tmp + "/moon.mod",
      "name = \"probe/w104_live\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_checked(tmp + "/moon.pkg", "proof_enabled = true\n"))
  ignore(
    write_text_checked(
      tmp + "/probe.mbt",
      "pub fn add_unbounded(x : Int) -> Int where {\n  proof_ensure: res => res == x + 1,\n} {\n  x + 1\n}\n",
    ),
  )
  let mars_path = tmp + "/obligations.mars"
  let mars_src =
    #|mars 1.0
    #|module W104LiveProbe version 1.0.0
    #|
    #|requirement AddUnbounded:
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  intent "Machine-int in_bounds overflow probe for Q02-56"
    #|  x-moonprove.status "timeout"
    #|  x-moonprove.target "probe.mbt::add_unbounded"
    #|  x-moonprove.prelude "machine-int"
    #|end
    #|
  ignore(write_text_checked(mars_path, mars_src))
  let (rc, out) = exec_prove(["mars1", "prove", mars_path, "--format", "json"])
  cleanup()
  if rc != 0 {
    fail("expected mars prove --format json to exit 0 for matching timeout, got rc=" + rc.to_string() + " out=" + out)
  }
  if !out.contains("\"live\":\"timeout\"") ||
    !out.contains("\"reason_code\":\"machine-int-in-bounds\"") {
    fail("expected live=timeout and reason_code=machine-int-in-bounds in mars prove JSON, got: " + out)
  }
}
