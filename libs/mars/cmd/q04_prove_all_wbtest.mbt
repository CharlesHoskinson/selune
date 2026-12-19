///|
/// End-to-end tests for `mars1 prove-all` unified Quint production wiring (`W2-03` / `Q04-04` / `Q04-09`).
/// Routes `mars1 prove-all` -> `selune_formal prove-all` (`QuintBackendPlugin::new` + `run_prove_all`)
/// and independently verifies the returned `silverfire-evidence/2` receipt via `@checker.evaluate_q04_gate`.

///|
test "W2-03 MARS CLI prove-all: requires explicit seed, rejects tool errors and dirty release gate, and passes full live seeded Quint run" {
  if !host_is_native() {
    return
  }
  let model = host_realpath("../formal_bridge/spec/backend_interface.qnt")
  let mut1 = host_realpath(
    "../formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
  )
  let mut2 = host_realpath(
    "../formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
  )
  let tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"

  // Negative control 1: missing explicit --seed MUST fail with usage error (rc == 2)
  let (no_seed_rc, no_seed_out) = exec_mars_inproc([
    "mars1", "prove-all", "--model", model, "--main", "backend_interface",
    "--invariant", "inv_all", "--mutant", mut1,
  ])
  assert_eq(no_seed_rc, 2)
  assert_true(no_seed_out.contains("--seed"))

  // Verify `selune_formal` binary is discoverable from this repo checkout
  let sf_bin = match find_selune_formal_bin("", model) {
    Some(p) => p
    None =>
      fail("expected built selune_formal binary under libs/formal_bridge/_build")
  }

  // Negative control 2: witness referencing nonexistent symbol exits 1 with [QNT404] (no [violation])
  // MUST classify as tool-error (NOT passed!) and fail CLI (rc != 0)!
  let (bad_wit_rc, bad_wit_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "nonexistent_witness_symbol_xyz", "--no-strict-mutants", "--seed", "42",
    "--max-samples", "50", "--max-steps", "10", "--row", "Q04-09", "--tree",
    tree,
  ])
  assert_true(bad_wit_rc != 0)
  assert_true(bad_wit_out.contains("\"tool-error\""))
  assert_false(bad_wit_out.contains("\"status\":\"passed\""))

  // Negative control 3: dirty tree (--dirty-count 1) at release gate MUST be rejected!
  let (dirty_rc, dirty_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "not_wit_q04_lifecycle", "--mutant", mut1, "--mutant", mut2, "--seed", "42",
    "--max-samples", "5000", "--max-steps", "30", "--row", "Q04-09", "--tree",
    tree, "--dirty-count", "1", "--release-gate",
  ])
  assert_true(dirty_rc != 0)
  assert_true(dirty_out.contains("\"dirty_count\":1"))

  // Positive control: full live seeded unified Quint run (typecheck + invariant + witness + 2 strict mutants)
  // through `mars1 prove-all` -> `selune_formal prove-all` (`QuintBackendPlugin::new` + `run_prove_all`)
  // and verified by MARS `@checker.evaluate_q04_gate` -> rc == 0, passed, L1!
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "not_wit_q04_lifecycle", "--mutant", mut1, "--mutant", mut2, "--seed", "42",
    "--max-samples", "5000", "--max-steps", "30", "--row", "Q04-09", "--tree",
    tree, "--release-gate",
  ])
  if ok_rc != 0 {
    fail("expected live mars1 prove-all to pass, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }
  assert_true(ok_out.contains("\"schema\":\"silverfire-coordinator-report/1\""))
  assert_true(ok_out.contains("\"status\":\"passed\""))
  assert_true(ok_out.contains("\"evidence_level\":\"L1\""))
  assert_true(
    ok_out.contains(
      "\"x-q04.quint_typecheck_passed\":{\"type\":\"bool\",\"value\":true}",
    ),
  )
  assert_true(
    ok_out.contains("\"x-q04.quint_seed\":{\"type\":\"int\",\"value\":42}"),
  )
}
