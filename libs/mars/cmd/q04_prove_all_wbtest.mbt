///|
/// End-to-end tests for `mars1 prove-all` unified Quint production wiring
/// (`W2-03` / `W2-17` / `Q04-04` / `Q04-09`).
/// Routes `mars1 prove-all` -> `selune_formal prove-all` (`QuintBackendPlugin::new`
/// + `run_prove_all`) with live git `HEAD^{tree}` + `git status --porcelain`
/// resolution, and independently verifies the returned `silverfire-evidence/2`
/// receipt via `@checker.evaluate_q04_gate`.

///|
fn q04_setup_temp_git_quint_repo(
  tag : String,
) -> (String, String, String, String, String) {
  let root = match host_mkdtemp("q04-prove-all-" + tag + "-") {
    Some(d) => d
    None => abort("cannot create temp git repo for " + tag)
  }
  ignore(run_capture(["mkdir", "-p", root + "/spec/mutants"], "", []))
  let src_model = host_realpath("../formal_bridge/spec/backend_interface.qnt")
  let src_mut1 = host_realpath(
    "../formal_bridge/spec/mutants/mutant_q04_03_unclamped_cap.qnt",
  )
  let src_mut2 = host_realpath(
    "../formal_bridge/spec/mutants/mutant_q04_07_backend_emits_gate.qnt",
  )
  let dst_model = root + "/spec/backend_interface.qnt"
  let dst_mut1 = root + "/spec/mutants/mutant_q04_03_unclamped_cap.qnt"
  let dst_mut2 = root + "/spec/mutants/mutant_q04_07_backend_emits_gate.qnt"
  let (c1, _, e1) = run_capture(["cp", src_model, dst_model], "", [])
  let (c2, _, e2) = run_capture(["cp", src_mut1, dst_mut1], "", [])
  let (c3, _, e3) = run_capture(["cp", src_mut2, dst_mut2], "", [])
  if c1 != 0 || c2 != 0 || c3 != 0 {
    abort("failed copying quint fixtures: " + e1 + " " + e2 + " " + e3)
  }
  let (gi, _, gie) = run_capture(["git", "init", "-q", root], "", [])
  if gi != 0 {
    abort("git init failed: " + gie)
  }
  ignore(
    run_capture(
      ["git", "-C", root, "config", "user.name", "Charles Hoskinson"],
      "",
      [],
    ),
  )
  ignore(
    run_capture(
      [
        "git", "-C", root, "config", "user.email", "charles.hoskinson@gmail.com",
      ],
      "",
      [],
    ),
  )
  let (ga, _, gae) = run_capture(["git", "-C", root, "add", "."], "", [])
  if ga != 0 {
    abort("git add failed: " + gae)
  }
  let (gc, _, gce) = run_capture(
    ["git", "-C", root, "commit", "-q", "-m", "fixture commit"],
    "",
    [],
  )
  if gc != 0 {
    abort("git commit failed: " + gce)
  }
  let (trc, tout, terr) = run_capture(
    ["git", "-C", root, "rev-parse", "HEAD^{tree}"],
    "",
    [],
  )
  if trc != 0 {
    abort("git rev-parse HEAD^{tree} failed: " + terr)
  }
  let live_tree = trim_str(bytes_to_string_lossy(tout))
  (root, dst_model, dst_mut1, dst_mut2, live_tree)
}

///|
test "W2-03 & W2-17 MARS CLI prove-all: live git tree/dirtiness resolution, contradiction rejection, placeholder rejection, and full live seeded Quint run" {
  if !host_is_native() {
    return
  }
  let (repo_root, model, mut1, mut2, live_tree) = q04_setup_temp_git_quint_repo(
    "main",
  )
  let zero40 = "0000000000000000000000000000000000000000"
  let wrong_tree = "11376c352d6cd61039acbb25cefbb80403c0ff12"

  // Verify `selune_formal` binary is discoverable
  let sf_bin = match
    find_selune_formal_bin(
      "",
      host_realpath("../formal_bridge/spec/backend_interface.qnt"),
    ) {
    Some(p) => p
    None =>
      fail(
        "expected built selune_formal binary via SELUNE_FORMAL_BIN or libs/formal_bridge/_build",
      )
  }

  // Negative control 1 (W2-03): missing explicit --seed MUST fail with usage error (rc == 2)
  let (no_seed_rc, no_seed_out) = exec_mars_inproc([
    "mars1", "prove-all", "--model", model, "--main", "backend_interface",
    "--invariant", "inv_all", "--mutant", mut1,
  ])
  assert_eq(no_seed_rc, 2)
  assert_true(no_seed_out.contains("--seed"))

  // Negative control 2 (W2-17): all-zero placeholder --tree MUST be rejected fail-closed!
  let (zero_rc, zero_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--no-strict-mutants",
    "--seed", "42", "--tree", zero40,
  ])
  assert_eq(zero_rc, 2)
  assert_true(zero_out.contains("placeholder"))

  // Also direct selune_formal with all-zero --tree MUST reject fail-closed!
  let (sf_zero_rc, _, sf_zero_err) = run_capture(
    [
      sf_bin, "prove-all", "--model", model, "--main", "backend_interface",
      "--invariant", "inv_all", "--no-strict-mutants", "--seed", "42",
      "--tree", zero40,
    ],
    "",
    [],
  )
  assert_true(sf_zero_rc != 0)
  assert_true(sf_zero_err.contains("placeholder"))

  // Negative control 3 (W2-17): contradictory --tree on clean git checkout MUST reject fail-closed!
  let (bad_tree_rc, bad_tree_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--no-strict-mutants",
    "--seed", "42", "--tree", wrong_tree,
  ])
  assert_eq(bad_tree_rc, 2)
  assert_true(bad_tree_out.contains("tree-override-contradiction"))

  // Direct selune_formal contradictory --tree MUST ALSO reject fail-closed!
  let (sf_bad_tree_rc, _, sf_bad_tree_err) = run_capture(
    [
      sf_bin, "prove-all", "--model", model, "--main", "backend_interface",
      "--invariant", "inv_all", "--no-strict-mutants", "--seed", "42",
      "--tree", wrong_tree,
    ],
    "",
    [],
  )
  assert_true(sf_bad_tree_rc != 0)
  assert_true(sf_bad_tree_err.contains("tree-override-contradiction"))

  // Negative control 4 (W2-03): witness referencing nonexistent symbol exits 1 with [QNT404] (no [violation])
  // MUST classify as tool-error (NOT passed!) and fail CLI (rc != 0)!
  let (bad_wit_rc, bad_wit_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "nonexistent_witness_symbol_xyz", "--no-strict-mutants", "--seed", "42",
    "--max-samples", "50", "--max-steps", "10", "--row", "Q04-09",
  ])
  assert_true(bad_wit_rc != 0)
  assert_true(bad_wit_out.contains("\"tool-error\""))
  assert_false(bad_wit_out.contains("\"status\":\"passed\""))

  // Positive control (W2-03 + W2-17): clean git checkout with NO --tree / --dirty flags!
  // MUST resolve live HEAD^{tree} (non-zero, equal to git rev-parse HEAD^{tree}) and succeed at release gate!
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "not_wit_q04_lifecycle", "--mutant", mut1, "--mutant", mut2, "--seed", "42",
    "--max-samples", "5000", "--max-steps", "30", "--row", "Q04-09",
    "--release-gate",
  ])
  if ok_rc != 0 {
    fail(
      "expected live mars1 prove-all on clean checkout with zero tree/dirty flags to pass, got rc=" +
      ok_rc.to_string() +
      " out=" +
      ok_out,
    )
  }
  assert_true(ok_out.contains("\"schema\":\"silverfire-coordinator-report/1\""))
  assert_true(ok_out.contains("\"tree\":\"" + live_tree + "\""))
  assert_false(ok_out.contains(zero40))
  assert_true(ok_out.contains("\"dirty_count\":0"))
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

  // Now dirty the real git checkout!
  assert_true(
    write_text_checked(repo_root + "/uncommitted_dirty.txt", "dirty\n") is Ok(_),
  )

  // Negative control 5 (W2-17): dirty checkout with NO --tree/--dirty flags -> rejected fail-closed by release gate!
  let (dirty_noflags_rc, dirty_noflags_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "not_wit_q04_lifecycle", "--mutant", mut1, "--mutant", mut2, "--seed", "42",
    "--max-samples", "5000", "--max-steps", "30", "--row", "Q04-09",
    "--release-gate",
  ])
  assert_true(dirty_noflags_rc != 0)
  assert_true(dirty_noflags_out.contains("\"tree\":\"" + live_tree + "\""))
  assert_true(dirty_noflags_out.contains("\"dirty_count\":1"))
  assert_true(dirty_noflags_out.contains("uncommitted_dirty.txt"))

  // Direct selune_formal on dirty checkout with NO flags MUST ALSO be rejected by release gate!
  let (sf_dirty_rc, sf_dirty_out_b, sf_dirty_err) = run_capture(
    [
      sf_bin, "prove-all", "--model", model, "--main", "backend_interface",
      "--invariant", "inv_all", "--no-strict-mutants", "--seed", "42",
      "--max-samples", "50", "--max-steps", "10", "--row", "Q04-09",
    ],
    "",
    [],
  )
  let sf_dirty_out = bytes_to_string_lossy(sf_dirty_out_b)
  assert_true(sf_dirty_rc != 0)
  assert_true(sf_dirty_out.contains("\"dirty_count\":1"))
  assert_true(sf_dirty_err.contains("GATE REJECT"))

  // Negative control 6 (W2-17): contradictory --dirty 0 / --dirty-count 0 on dirty checkout -> rejected fail-closed!
  let (contradict_dirty_rc, contradict_dirty_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model, "--main",
    "backend_interface", "--invariant", "inv_all", "--no-strict-mutants",
    "--seed", "42", "--dirty", "0",
  ])
  assert_eq(contradict_dirty_rc, 2)
  assert_true(contradict_dirty_out.contains("dirty-override-contradiction"))

  let (sf_contradict_dirty_rc, _, sf_contradict_dirty_err) = run_capture(
    [
      sf_bin, "prove-all", "--model", model, "--main", "backend_interface",
      "--invariant", "inv_all", "--no-strict-mutants", "--seed", "42",
      "--dirty=0",
    ],
    "",
    [],
  )
  assert_true(sf_contradict_dirty_rc != 0)
  assert_true(sf_contradict_dirty_err.contains("dirty-override-contradiction"))

  // Cleanup temp git repo
  ignore(run_capture(["rm", "-rf", repo_root], "", []))
}

///|
test "W2-17 fu: BOTH selune_formal prove-all and mars1 prove-all reject cross-repo --repo/--model/--mutant overrides across clean A and dirty B" {
  if !host_is_native() {
    return
  }
  let sf_bin = match
    find_selune_formal_bin(
      "",
      host_realpath("../formal_bridge/spec/backend_interface.qnt"),
    ) {
    Some(p) => p
    None =>
      fail(
        "expected built selune_formal binary via SELUNE_FORMAL_BIN or libs/formal_bridge/_build",
      )
  }
  // Create TWO independent real git checkouts: clean A and dirty B, plus an outside-git dir!
  let (repo_a, model_a, mut1_a, mut2_a, tree_a) = q04_setup_temp_git_quint_repo(
    "clean-a",
  )
  let (repo_b, model_b, mut1_b, _, _) = q04_setup_temp_git_quint_repo("dirty-b")
  assert_true(
    write_text_checked(repo_b + "/dirty_b_only.txt", "dirty in B\n") is Ok(_),
  )
  let outside_dir = match host_mkdtemp("q04-outside-git-") {
    Some(d) => d
    None => fail("cannot create outside-git temp dir")
  }
  let outside_model = outside_dir + "/backend_interface.qnt"
  let (cp_rc, _, cp_err) = run_capture(
    ["cp", model_a, outside_model],
    "",
    [],
  )
  assert_eq(cp_rc, 0)
  ignore(cp_err)

  // 1. NEGATIVE (both commands): --repo A --model B/model.qnt MUST be rejected fail-closed!
  let (m_rc1, m_out1) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--repo", repo_a, "--model",
    model_b, "--main", "backend_interface", "--invariant", "inv_all",
    "--no-strict-mutants", "--seed", "42",
  ])
  assert_eq(m_rc1, 2)
  assert_true(m_out1.contains("unrelated-repo-root"))
  assert_true(m_out1.contains("cross-repo-input-rejected"))

  let (sf_rc1, _, sf_err1) = run_capture(
    [
      sf_bin, "prove-all", "--repo", repo_a, "--model", model_b, "--main",
      "backend_interface", "--invariant", "inv_all", "--no-strict-mutants",
      "--seed", "42",
    ],
    "",
    [],
  )
  assert_true(sf_rc1 != 0)
  assert_true(sf_err1.contains("unrelated-repo-root"))
  assert_true(sf_err1.contains("cross-repo-input-rejected"))

  // 2. NEGATIVE (both commands): --repo A --model A/model.qnt --mutant B/mut.qnt MUST be rejected fail-closed!
  let (m_rc2, m_out2) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--repo", repo_a, "--model",
    model_a, "--main", "backend_interface", "--invariant", "inv_all",
    "--mutant", mut1_b, "--seed", "42",
  ])
  assert_eq(m_rc2, 2)
  assert_true(m_out2.contains("cross-repo-input-rejected"))

  let (sf_rc2, _, sf_err2) = run_capture(
    [
      sf_bin, "prove-all", "--repo", repo_a, "--model", model_a, "--main",
      "backend_interface", "--invariant", "inv_all", "--mutant", mut1_b,
      "--seed", "42",
    ],
    "",
    [],
  )
  assert_true(sf_rc2 != 0)
  assert_true(sf_err2.contains("cross-repo-input-rejected"))

  // 3. NEGATIVE (both commands): cross-repo --model A --mutant B WITHOUT --repo MUST ALSO be rejected!
  let (m_rc3, m_out3) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model_a, "--main",
    "backend_interface", "--invariant", "inv_all", "--mutant", mut1_b,
    "--seed", "42",
  ])
  assert_eq(m_rc3, 2)
  assert_true(m_out3.contains("cross-repo-input-rejected"))

  let (sf_rc3, _, sf_err3) = run_capture(
    [
      sf_bin, "prove-all", "--model", model_a, "--main", "backend_interface",
      "--invariant", "inv_all", "--mutant", mut1_b, "--seed", "42",
    ],
    "",
    [],
  )
  assert_true(sf_rc3 != 0)
  assert_true(sf_err3.contains("cross-repo-input-rejected"))

  // 4. NEGATIVE (both commands): --model outside any git repo MUST be rejected fail-closed!
  let (m_rc4, m_out4) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--repo", repo_a, "--model",
    outside_model, "--main", "backend_interface", "--invariant", "inv_all",
    "--no-strict-mutants", "--seed", "42",
  ])
  assert_eq(m_rc4, 2)
  assert_true(m_out4.contains("input-outside-git-repo"))

  let (sf_rc4, _, sf_err4) = run_capture(
    [
      sf_bin, "prove-all", "--repo", repo_a, "--model", outside_model, "--main",
      "backend_interface", "--invariant", "inv_all", "--no-strict-mutants",
      "--seed", "42",
    ],
    "",
    [],
  )
  assert_true(sf_rc4 != 0)
  assert_true(sf_err4.contains("input-outside-git-repo"))

  // 5. POSITIVE (clean single-checkout A with zero flags): resolves live A HEAD^{tree} and passes release gate!
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "prove-all", "--formal-bin", sf_bin, "--model", model_a, "--main",
    "backend_interface", "--invariant", "inv_all", "--witness",
    "not_wit_q04_lifecycle", "--mutant", mut1_a, "--mutant", mut2_a, "--seed",
    "42", "--max-samples", "5000", "--max-steps", "30", "--row", "Q04-09",
    "--release-gate",
  ])
  if ok_rc != 0 {
    ignore(run_capture(["rm", "-rf", repo_a], "", []))
    ignore(run_capture(["rm", "-rf", repo_b], "", []))
    ignore(run_capture(["rm", "-rf", outside_dir], "", []))
    fail("expected clean single-checkout A positive to pass, got: " + ok_out)
  }
  assert_true(ok_out.contains("\"tree\":\"" + tree_a + "\""))
  assert_true(ok_out.contains("\"dirty_count\":0"))
  assert_true(ok_out.contains("\"status\":\"passed\""))

  ignore(run_capture(["rm", "-rf", repo_a], "", []))
  ignore(run_capture(["rm", "-rf", repo_b], "", []))
  ignore(run_capture(["rm", "-rf", outside_dir], "", []))
}
