///| Regression tests for Gaps M1, M2, V2-5 (O1), V2-2 (O3), and V2-1 (O2)
/// on the `libs/cli/cmd` production path.

///|
fn make_signed_mandatory_ev_set(
  repo : String,
  cand_id : String,
  closure : String,
  tc_digest : String,
  tree_sha : String,
  proof_status : String?,
) -> Array[String] {
  let assumps = [sandbox_policy_id, "git_tree:" + tree_sha]
  let defs = ["def:pkg/fn/f1"]
  let ids : Array[String] = []
  let specs : Array[(String, String, String)] = [
    ("integrity_gate", "policy-gate", "passed"),
    ("whole_program_check", "moon-check", "passed"),
    ("unit_tests", "moon-test", "passed"),
  ]
  for pair in specs {
    let (ob, meth, st) = pair
    let ev = make_immutable_evidence_record(
      cand_id,
      closure,
      defs,
      ob,
      meth,
      tc_digest,
      st,
      60,
      default_memory_mb,
      assumps,
      jobj([("ok", jbool(true))]),
      spec_digest=Some(expected_obligation_spec_digest(ob)),
      repo=Some(repo),
    ).unwrap()
    ignore(save_immutable_evidence(repo, ev).unwrap())
    ids.push(jget_str_or(ev, "evidence_id", ""))
  }
  match proof_status {
    Some(pst) => {
      let pev = make_immutable_evidence_record(
        cand_id,
        closure,
        defs,
        "proof_contracts",
        "moon-prove",
        tc_digest,
        pst,
        60,
        default_memory_mb,
        assumps,
        jobj([("status", jstr(pst))]),
        spec_digest=Some(expected_obligation_spec_digest("proof_contracts")),
        repo=Some(repo),
      ).unwrap()
      ignore(save_immutable_evidence(repo, pev).unwrap())
      ids.push(jget_str_or(pev, "evidence_id", ""))
    }
    None => ()
  }
  ids
}

///|
test "Gap M1: CLI CommitQueue bridge runs worktree:<cand_id> bracket for external_verdicts and persists traces" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-m1-cli-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(tmp))
  ignore(ensure_agentic_dir(tmp))

  let cand_id = "cand:sha256:m1cli00000000001"
  let closure = "cl:sha256:m1closure"
  let tc = "tc:sha256:m1tc"
  let tree = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let ev_ids = make_signed_mandatory_ev_set(tmp, cand_id, closure, tc, tree, None)
  let (ok_ev, err_ev, loaded_ev) = verify_mandatory_evidence(
    tmp,
    cand_id,
    closure,
    tc,
    ev_ids,
    Some(tree),
    false,
  )
  assert_true(ok_ev)
  assert_eq(err_ev, None)

  let created_wts : Array[String] = []
  let removed_wts : Array[String] = []
  let base_svcs = @rt.ValidationServices::deterministic_mock("rev:base0", Map([]), tc)
  let trace = @rt.TraceService::in_memory()
  let svcs : @rt.ValidationServices = {
    ..base_svcs,
    trace,
    store: {
      ..base_svcs.store,
      create_worktree: (cid, base) => {
        created_wts.push(cid)
        Ok({ id: "wt-\{cid}", path: "/tmp/m1-cli/\{cid}", base_rev: base })
      },
      remove_worktree: wt => {
        removed_wts.push(wt.id)
        Ok(())
      },
    },
  }

  let res = run_commit_queue_bridge_with_services(
    tmp,
    cand_id,
    "rev:base0",
    closure,
    tc,
    loaded_ev,
    [],
    svcs,
    "rev:landed1",
    false,
  )
  assert_eq(res, Ok("rev:landed1"))
  // BOTH the candidate `worktree:<cand_id>` bracket AND the `batch-1` bracket MUST have executed!
  assert_true(array_contains_str(created_wts, cand_id))
  assert_true(array_contains_str(removed_wts, "wt-" + cand_id))
  assert_true(array_contains_str(created_wts, "batch-1"))
  assert_true(array_contains_str(removed_wts, "wt-batch-1"))

  // Verify persisted trace file `.agentic/traces/commit_queue.jsonl` records `worktree:<cand_id>`!
  let trace_file = path_join(tmp, ".agentic/traces/commit_queue.jsonl")
  assert_true(is_file_follow(trace_file))
  let trace_txt = read_file_str(trace_file).unwrap()
  assert_true(trace_txt.contains("resource=worktree:" + cand_id))
}

///|
test "Gap M2: CLI CommitQueue bridge reports BOTH validation failure FIRST and cleanup failure SECOND and persists traces" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-m2-cli-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(tmp))
  ignore(ensure_agentic_dir(tmp))

  let cand_id = "cand:sha256:m2cli00000000002"
  let closure = "cl:sha256:m2closure"
  let tc = "tc:sha256:m2tc"
  let tree = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let ev_ids = make_signed_mandatory_ev_set(tmp, cand_id, closure, tc, tree, None)
  let (ok_ev, _, loaded_ev) = verify_mandatory_evidence(
    tmp,
    cand_id,
    closure,
    tc,
    ev_ids,
    Some(tree),
    false,
  )
  assert_true(ok_ev)

  let base_svcs = @rt.ValidationServices::deterministic_mock("rev:base0", Map([]), tc)
  let trace = @rt.TraceService::in_memory()
  let svcs : @rt.ValidationServices = {
    ..base_svcs,
    trace,
    store: {
      ..base_svcs.store,
      create_worktree: (cid, base) =>
        Ok({ id: "wt-\{cid}", path: "/tmp/m2-cli/\{cid}", base_rev: base }),
      remove_worktree: wt =>
        if wt.id == "wt-batch-1" {
          Err({ code: "EBUSY", message: "CLI batch worktree removal failed: EBUSY" })
        } else {
          Ok(())
        },
    },
    compiler: {
      ..base_svcs.compiler,
      check_whole_program: (_wt, _cids, batch_cl) => {
        status: Failed,
        subject_candidate: cand_id,
        closure_digest: batch_cl,
        toolchain_digest: tc,
        receipt_digest: "rcpt:m2-fail",
        diagnostics: ["CLI whole-program check failed: unresolved symbol foo"],
        duration_ms: 2L,
      },
    },
  }

  match
    run_commit_queue_bridge_with_services(
      tmp,
      cand_id,
      "rev:base0",
      closure,
      tc,
      loaded_ev,
      [],
      svcs,
      "rev:landed2",
      false,
    ) {
    Ok(r) => abort("expected M2 dual failure, got Ok(\{r})")
    Err(err_msg) => {
      let val_idx = str_find(err_msg, "CLI whole-program check failed: unresolved symbol foo")
      let cln_idx = str_find(err_msg, "CLI batch worktree removal failed: EBUSY")
      assert_true(val_idx >= 0)
      assert_true(cln_idx >= 0)
      // Primary validation failure MUST appear BEFORE cleanup failure!
      assert_true(val_idx < cln_idx)
    }
  }

  // Persisted traces MUST exist on disk and contain both batch failure and cleanup failure!
  let trace_file = path_join(tmp, ".agentic/traces/commit_queue.jsonl")
  assert_true(is_file_follow(trace_file))
  let trace_txt = read_file_str(trace_file).unwrap()
  assert_true(trace_txt.contains("CLI whole-program check failed: unresolved symbol foo"))
  assert_true(trace_txt.contains("CLI batch worktree removal failed: EBUSY"))
}

///|
test "Gap V2-5 / O1: verify_mandatory_evidence ALWAYS rejects failed/disproved/counterexample proofs even in advisory mode" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-v25-proof-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(tmp))
  ignore(ensure_agentic_dir(tmp))

  let closure = "cl:sha256:v25closure"
  let tc = "tc:sha256:v25tc"
  let tree = "cccccccccccccccccccccccccccccccccccccccc"

  // 1. Refutations & execution faults MUST BE REJECTED in BOTH advisory (strict=false) AND strict (strict=true) modes!
  for bad_st in ["failed", "disproved", "counterexample", "cancelled", "tool-error", "passed"] {
    let cid = "cand:sha256:v25bad_" + bad_st
    let ids = make_signed_mandatory_ev_set(tmp, cid, closure, tc, tree, Some(bad_st))
    let (ok_adv, err_adv, _) = verify_mandatory_evidence(
      tmp,
      cid,
      closure,
      tc,
      ids,
      Some(tree),
      false,
      strict_proof_gate=false,
    )
    assert_false(ok_adv)
    assert_true(err_adv.unwrap_or("").contains("unacceptable_proof_status"))

    let (ok_strict, err_strict, _) = verify_mandatory_evidence(
      tmp,
      cid,
      closure,
      tc,
      ids,
      Some(tree),
      false,
      strict_proof_gate=true,
    )
    assert_false(ok_strict)
    assert_true(err_strict.unwrap_or("").contains("unacceptable_proof_status_strict"))
  }

  // 2. Inconclusive statuses (`unknown`, `timeout`, `unsupported`) are advisory ONLY when strict=false,
  //    and REJECTED when strict=true!
  for adv_st in ["unknown", "timeout", "unsupported"] {
    let cid = "cand:sha256:v25adv_" + adv_st
    let ids = make_signed_mandatory_ev_set(tmp, cid, closure, tc, tree, Some(adv_st))
    let (ok_adv, err_adv, _) = verify_mandatory_evidence(
      tmp,
      cid,
      closure,
      tc,
      ids,
      Some(tree),
      false,
      strict_proof_gate=false,
    )
    assert_true(ok_adv)
    assert_eq(err_adv, None)

    let (ok_strict, err_strict, _) = verify_mandatory_evidence(
      tmp,
      cid,
      closure,
      tc,
      ids,
      Some(tree),
      false,
      strict_proof_gate=true,
    )
    assert_false(ok_strict)
    assert_true(err_strict.unwrap_or("").contains("unacceptable_proof_status_strict"))
  }

  // 3. `proved` is ACCEPTED in BOTH advisory and strict modes!
  let cid_ok = "cand:sha256:v25proved"
  let ids_ok = make_signed_mandatory_ev_set(tmp, cid_ok, closure, tc, tree, Some("proved"))
  let (ok_adv_p, err_adv_p, _) = verify_mandatory_evidence(
    tmp,
    cid_ok,
    closure,
    tc,
    ids_ok,
    Some(tree),
    false,
    strict_proof_gate=false,
  )
  assert_true(ok_adv_p)
  assert_eq(err_adv_p, None)
  let (ok_strict_p, err_strict_p, _) = verify_mandatory_evidence(
    tmp,
    cid_ok,
    closure,
    tc,
    ids_ok,
    Some(tree),
    false,
    strict_proof_gate=true,
  )
  assert_true(ok_strict_p)
  assert_eq(err_strict_p, None)
}

///|
fn make_cli_adapter_manifest_json(check_cmd_json : String, test_cmd_json : String) -> String {
  "{\"schema\":\"selune-language-adapter/1\"," +
  "\"adapter_id\":\"lang:clitest\"," +
  "\"language\":\"clitest\"," +
  "\"display_name\":\"CLI Test Adapter\"," +
  "\"version\":\"1.0.0\"," +
  "\"extensions\":[\".txt\"]," +
  "\"manifest_files\":[\"marker.txt\"]," +
  "\"trust_tier\":\"tier_b_lsp_scip\"," +
  "\"default_provenance\":\"compiler_resolved\"," +
  "\"identity_mapping\":{" +
  "\"logical_def_id\":{\"scheme\":\"def:<mod>/<fn>\",\"example\":\"def:m/f\",\"deterministic\":true}," +
  "\"interface_digest\":{\"prefix\":\"if:sha256:\",\"source\":\"ast\",\"canonicalization\":\"utf8\"}," +
  "\"body_digest\":{\"prefix\":\"body:sha256:\",\"source\":\"ast\",\"ignores_whitespace_comments\":true,\"preserves_nominal_types\":true}" +
  "}," +
  "\"tooling\":{" +
  "\"lsp\":{\"command\":\"true\",\"args\":[],\"optional\":true}," +
  "\"fact_extractor\":{\"kind\":\"scip_bridge\",\"command\":\"true\",\"args\":[]}," +
  "\"validator\":{\"check_cmd\":" + check_cmd_json + ",\"test_cmd\":" + test_cmd_json + "}" +
  "}," +
  "\"edit_capabilities\":{\"supported_ops\":[\"ReplaceBody\"],\"read_set_supported\":true,\"structural_ast_edits\":true}," +
  "\"evidence_mapping\":{\"pass_status\":\"passed\",\"fail_status\":\"failed\",\"timeout_status\":\"timeout\",\"missing_tool_status\":\"tool-error\",\"no_silent_upgrades\":true}," +
  "\"wit_interface\":\"moonbit:agentic/language-adapter@1.0.0\"}"
}

///|
test "Gap V2-2 / O3: agentic validate --adapter runs manifest check & test in bwrap and writes HMAC-signed 10-verdict Evidence" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-v22-adapter-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer {
    cleanup_workspace_cmd_built_bins()
    ignore(rmtree(tmp))
  }
  ignore(write_file_str_atomic(path_join(tmp, "marker.txt"), "hello-adapter\n"))

  // 1. Passing manifest -> state=completed, result=passed, HMAC-signed evidence written on disk
  let pass_m = path_join(tmp, "pass.adapter.json")
  ignore(
    write_file_str_atomic(
      pass_m,
      make_cli_adapter_manifest_json(
        "[\"sh\",\"-c\",\"test -f marker.txt\"]",
        "[\"sh\",\"-c\",\"grep -q hello-adapter marker.txt\"]",
      ),
    ),
  )
  let (code_ok, out_ok) = dispatch_cli([
    "--repo", tmp, "validate", "--adapter", pass_m, "--timeout-s", "20",
  ])
  assert_eq(code_ok, 0)
  let j_ok = parse_json_str(out_ok).unwrap()
  assert_eq(jget_str(j_ok, "state"), Some("completed"))
  assert_eq(jget_str(j_ok, "result"), Some("passed"))
  assert_eq(jget_str(j_ok, "adapter_id"), Some("lang:clitest"))
  let ev_ids_ok = jget_str_arr(j_ok, "evidence_ids")
  assert_eq(ev_ids_ok.length(), 3)
  let adir = ensure_agentic_dir(tmp)
  assert_true(is_file_follow(path_join(adir, "fact_store/index.sqlite")))
  assert_false(path_exists_any(path_join(adir, "evidence")))
  for eid in ev_ids_ok {
    let ev = sqlite_load_evidence(tmp, eid).unwrap()
    assert_true(verify_immutable_evidence_id(ev))
    assert_true(verify_evidence_attestation_mac(tmp, ev))
    assert_eq(jget_str(ev, "result"), Some("passed"))
  }

  // 2. Failing manifest -> state=failed, result=failed, HMAC-signed evidence written with honest "failed" verdict
  let fail_m = path_join(tmp, "fail.adapter.json")
  ignore(
    write_file_str_atomic(
      fail_m,
      make_cli_adapter_manifest_json(
        "[\"sh\",\"-c\",\"test -f marker.txt\"]",
        "[\"sh\",\"-c\",\"exit 1\"]",
      ),
    ),
  )
  let (code_bad, out_bad) = dispatch_cli([
    "--repo", tmp, "validate", "--adapter", fail_m, "--timeout-s", "20",
  ])
  assert_eq(code_bad, 0)
  let j_bad = parse_json_str(out_bad).unwrap()
  assert_eq(jget_str(j_bad, "state"), Some("failed"))
  assert_eq(jget_str(j_bad, "result"), Some("failed"))
  let ev_bad_arr = jget_arr(j_bad, "evidence")
  assert_eq(ev_bad_arr.length(), 3)
  assert_eq(jget_str(ev_bad_arr[0], "result"), Some("passed"))
  assert_eq(jget_str(ev_bad_arr[1], "result"), Some("failed"))
  assert_eq(jget_str(ev_bad_arr[2], "result"), Some("failed"))
  for ev in ev_bad_arr {
    assert_true(verify_immutable_evidence_id(ev))
    assert_true(verify_evidence_attestation_mac(tmp, ev))
  }
}

///|
test "Gap V2-1 / O2: agentic propose --cell-hub + validate + commit routes through real libs/cells worktree cell and cleans up" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-v21-repo-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer {
    cleanup_workspace_cmd_built_bins()
    ignore(rmtree(tmp))
  }
  let hub_dir = match mkdtemp(scratch_tmp_root(), "wb-v21-hub-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer ignore(rmtree(hub_dir))

  ignore(write_file_str_atomic(path_join(tmp, "moon.mod"), "name = \"demo/v21\"\nversion = \"0.1.0\"\n"))
  ignore(write_file_str_atomic(path_join(tmp, "moon.pkg"), "\n"))
  ignore(write_file_str_atomic(path_join(tmp, "main.mbt"), "///|\npub fn calc(x : Int) -> Int {\n  x + 1\n}\n"))
  ignore(write_file_str_atomic(path_join(tmp, "main_test.mbt"), "///|\ntest \"calc\" { assert_true(calc(1) >= 2) }\n"))
  ignore(write_file_str_atomic(path_join(tmp, "toolchain.lock"), "[moonbit]\ntoolchain = \"1.0.0\"\n"))
  let base_rev = wb_git_init_and_commit(tmp, "base")
  let base_snap = load_or_publish_snapshot(tmp, revision=Some(base_rev)).unwrap()
  let calc_def = wb_find_json_def(base_snap, "calc")
  let calc_lid = jget_str_or(calc_def, "logical_id", "")

  let plan_path = path_join(tmp, ".agentic/cell_plan.json")
  ignore(
    write_json_atomic(
      plan_path,
      jobj([
        ("base", jstr(base_rev)),
        (
          "operations",
          jarr([
            jobj([
              ("op", jstr("ReplaceBody")),
              ("symbol", jstr(calc_lid)),
              ("new_body", jstr("x + 2")),
            ]),
          ]),
        ),
        ("read_set", jarr([])),
      ]),
    ),
  )

  // 1. Propose inside a real `libs/cells` worktree cell via `--cell-hub`!
  let (c_prop, out_prop) = dispatch_cli([
    "--repo", tmp, "propose", "--base", base_rev, "--plan", plan_path, "--cell-hub", hub_dir,
  ])
  if c_prop != 0 {
    fail("propose --cell-hub failed (exit=\{c_prop}): \{out_prop}")
  }
  let j_prop = parse_json_str(out_prop).unwrap()
  let cid = jget_str_or(j_prop, "candidate_id", "")
  let cell_id = jget_str_or(j_prop, "cell_id", "")
  let cell_wt = jget_str_or(j_prop, "worktree", "")
  assert_true(!cid.is_empty())
  assert_true(!cell_id.is_empty())
  assert_true(cell_wt.contains("/cells/"))
  assert_true(is_dir_follow(path_join(cell_wt, ".cell_objects")))

  // 2. Validate inside the cell's supervised `bwrap --unshare-all` sandbox + submit to hub!
  let (c_val, out_val) = dispatch_cli([
    "--repo", tmp, "validate", "--candidate", cid, "--timeout-s", "120",
  ])
  if c_val != 0 {
    fail("validate cell failed (exit=\{c_val}): \{out_val}")
  }
  let j_val = parse_json_str(out_val).unwrap()
  assert_eq(jget_str(j_val, "state"), Some("completed"))
  assert_eq(jget_bool(j_val, "cell_sandbox_verified"), Some(true))
  assert_eq(jget_str(j_val, "cell_state"), Some("submitted"))
  assert_eq(jget_str(j_val, "cell_candidate_ref"), Some("refs/candidates/" + cell_id))

  // 3. Commit via verified CommitQueue + land & reclaim the `libs/cells` cell!
  let (c_cm, out_cm) = dispatch_cli([
    "--repo", tmp, "commit", "--candidate", cid,
  ])
  if c_cm != 0 {
    fail("commit cell failed (exit=\{c_cm}): \{out_cm}")
  }
  let j_cm = parse_json_str(out_cm).unwrap()
  assert_eq(jget_str(j_cm, "status"), Some("committed"))
  assert_eq(jget_bool(j_cm, "commit_queue_verified"), Some(true))
  assert_eq(jget_bool(j_cm, "cell_landed"), Some(true))
  assert_eq(jget_bool(j_cm, "cell_reclaimed"), Some(true))
  // Cell worktree was reclaimed cleanly!
  assert_false(is_dir_follow(cell_wt))
  // And the repo working tree now carries the landed edit!
  let landed_src = read_file_str(path_join(tmp, "main.mbt")).unwrap()
  assert_true(landed_src.contains("x + 2"))
  // Import both the earlier and current project revisions after landing.
  // Neither may replace the hub's merge commit, including on repeated import.
  let hub = path_join(hub_dir, "hub.git")
  let before = git_run_ok(hub, ["rev-parse", "refs/heads/main"]).unwrap()
  for rev in [base_rev, get_head_revision(tmp), base_rev] {
    let (_, imported) = ensure_cells_hub_synced(tmp, hub_dir, rev).unwrap()
    assert_eq(git_run_ok(hub, ["rev-parse", "refs/heads/main"]).unwrap(), before)
    assert_eq(git_run_ok(hub, ["rev-parse", "--verify", imported + "^{commit}"]).unwrap().trim().to_owned(), imported)
  }
  assert_true(ensure_cells_hub_synced(tmp, hub_dir, "missing-base") is Err(_))
  assert_eq(git_run_ok(hub, ["rev-parse", "refs/heads/main"]).unwrap(), before)
  // Keep an unsubmitted private HEAD live during the next base import.
  let pending = provision_worktree_cell(tmp, hub_dir, "pending", base_rev).unwrap()
  let private_oid = commit_cell_changes(hub_dir, pending.cell_path, "unpublished").unwrap()
  assert_true(git_run_ok(hub, ["cat-file", "-e", private_oid]) is Err(_))
  // A project-only commit changes the tree without changing calc. The
  // previous hub landing is still the correct common state for calc.
  assert_true(write_file_str_atomic(path_join(tmp, "note.txt"), "outside\n") is Ok(_))
  assert_true(git_run_ok(tmp, ["add", "note.txt"]) is Ok(_))
  assert_true(git_run_ok(tmp, ["commit", "-q", "-m", "outside"]) is Ok(_))
  let second_base = get_head_revision(tmp)
  let plan2 = jobj([
    ("base", jstr(second_base)),
    ("operations", jarr([jobj([("op", jstr("ReplaceBody")), ("symbol", jstr(calc_lid)), ("new_body", jstr("x + 3"))])])),
    ("read_set", jarr([])),
  ])
  assert_true(write_json_atomic(plan_path, plan2) is Ok(_))
  let (pc, po) = dispatch_cli(["--repo", tmp, "propose", "--base", second_base, "--plan", plan_path, "--cell-hub", hub_dir])
  if pc != 0 { fail(po) }
  assert_eq(git_run_ok(hub, ["rev-parse", "refs/heads/main"]).unwrap(), before)
  assert_true(git_run_ok(hub, ["cat-file", "-e", private_oid]) is Err(_))
  let next = jget_str_or(parse_json_str(po).unwrap(), "candidate_id", "")
  let (vc, vo) = dispatch_cli(["--repo", tmp, "validate", "--candidate", next, "--timeout-s", "120"])
  if vc != 0 { fail(vo) }
  let (cc, co) = dispatch_cli(["--repo", tmp, "commit", "--candidate", next])
  if cc != 0 { fail(co) }
  assert_eq(jget_bool(parse_json_str(co).unwrap(), "cell_landed"), Some(true))
  assert_eq(jget_str(parse_json_str(co).unwrap(), "cell_sync_status"), Some("landed"))
  assert_eq(git_run_ok(hub, ["show", "main:note.txt"]).unwrap().trim().to_owned(), "outside")
  assert_eq(git_run_ok(hub, ["rev-parse", "refs/heads/main^1"]).unwrap(), before)
  assert_eq(git_run_ok(hub, ["rev-parse", "refs/heads/main^{tree}"]).unwrap(), git_run_ok(tmp, ["rev-parse", "HEAD^{tree}"]).unwrap())
  // And M1 trace file proves `worktree:<cid>` bracket ran on the real CLI commit path!
  let cq_traces = read_file_str(path_join(tmp, ".agentic/traces/commit_queue.jsonl")).unwrap()
  assert_true(cq_traces.contains("resource=worktree:" + cid))
}

///|
#borrow(key, val)
extern "C" fn c_test_setenv(key : Bytes, val : Bytes) -> Int = "mbt_cli_setenv"

///|
#borrow(key)
extern "C" fn c_test_unsetenv(key : Bytes) -> Int = "mbt_cli_unsetenv"

///|
test "SF90-13: scratch_tmp_root falls back to /tmp when TMPDIR or default scratch dir is unwritable" {
  let base = match mkdtemp(scratch_tmp_root(), "wb-sf90-13-tmpdir-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  let ro_dir = path_join(base, "ro-scratch")
  assert_true(mkdir_p(ro_dir))
  let reg_file = path_join(base, "not-a-dir")
  ignore(write_file_str_atomic(reg_file, "x"))
  let orig_tmpdir = get_env_opt("TMPDIR")
  defer {
    match orig_tmpdir {
      Some(v) => ignore(c_test_setenv(cstr("TMPDIR"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("TMPDIR")))
    }
    ignore(chmod_path(ro_dir, 0o700))
    ignore(rmtree(base))
  }

  // Writable directory is accepted for both TMPDIR and fallback candidate.
  assert_true(is_writable_dir(ro_dir))
  assert_eq(c_test_setenv(cstr("TMPDIR"), cstr(ro_dir)), 0)
  assert_eq(scratch_tmp_root(), ro_dir)
  assert_eq(scratch_tmp_root_for(None, ro_dir), ro_dir)

  // Unwritable (0500) directory must fall back to /tmp for non-root users.
  assert_true(chmod_path(ro_dir, 0o500))
  if get_uid() != 0 {
    assert_false(is_writable_dir(ro_dir))
    assert_eq(scratch_tmp_root(), "/tmp")
    assert_eq(scratch_tmp_root_for(None, ro_dir), "/tmp")
    let fallback_probe = match mkdtemp(scratch_tmp_root(), "wb-sf90-13-ok-") {
      Ok(d) => d
      Err(e) => abort(e)
    }
    defer ignore(rmtree(fallback_probe))
    assert_true(is_dir_follow(fallback_probe))
  }
  assert_true(chmod_path(ro_dir, 0o700))

  // Regular file, missing directory, and empty TMPDIR all fall back to /tmp.
  assert_eq(c_test_setenv(cstr("TMPDIR"), cstr(reg_file)), 0)
  assert_eq(scratch_tmp_root(), "/tmp")
  assert_eq(c_test_setenv(cstr("TMPDIR"), cstr(path_join(base, "missing"))), 0)
  assert_eq(scratch_tmp_root(), "/tmp")
  assert_eq(c_test_setenv(cstr("TMPDIR"), cstr("")), 0)
  assert_eq(scratch_tmp_root(), "/tmp")
}

///|
test "SF90-13 r3: resolve_workspace_cmd_bin rejects unscoped scratch cache and inert files, requiring executable workspace or override binary" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-sf90-13-adapter-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  defer {
    cleanup_workspace_cmd_built_bins()
    ignore(rmtree(tmp))
  }
  let fake_root = path_join(tmp, "repo")
  let fake_scratch = path_join(tmp, "scratch")
  assert_true(mkdir_p(fake_root))
  assert_true(mkdir_p(fake_scratch))

  // No prebuilt binary and no libs/adapter/moon.mod -> Err.
  assert_true(
    resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) is Err(_),
  )

  // Unscoped shared scratch cache paths (both inert regular files AND executable hijack scripts)
  // MUST NEVER be selected for either adapter or cells!
  let shared_adapter_rc2 = path_join(
    fake_scratch,
    "selune-adapter-bin-cache/native/release/build/hoskinson/agentic_adapter/cmd/cmd.exe",
  )
  let shared_adapter_legacy = path_join(
    fake_scratch,
    "selune-adapter-bin-cache/native/release/build/cmd/cmd.exe",
  )
  let shared_cells_rc2 = path_join(
    fake_scratch,
    "selune-cells-bin-cache/native/release/build/hoskinson/agentic_cells/cmd/cmd.exe",
  )
  let shared_cells_legacy = path_join(
    fake_scratch,
    "selune-cells-bin-cache/native/release/build/cmd/cmd.exe",
  )
  for p in [
    shared_adapter_rc2, shared_adapter_legacy, shared_cells_rc2, shared_cells_legacy,
  ] {
    ignore(write_file_str_atomic(p, "#!/bin/sh\nexit 99\n"))
    assert_true(chmod_path(p, 0o644))
  }
  assert_true(
    resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) is Err(_),
  )
  assert_true(
    resolve_workspace_cmd_bin(
      "libs/cells controller",
      "libs/cells",
      "hoskinson/agentic_cells",
      "selune-cells-bin-cache",
      fake_root,
      None,
      fake_scratch,
    )
    is Err(_),
  )
  for p in [
    shared_adapter_rc2, shared_adapter_legacy, shared_cells_rc2, shared_cells_legacy,
  ] {
    assert_true(chmod_path(p, 0o755))
  }
  assert_true(
    resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) is Err(_),
  )
  assert_true(
    resolve_workspace_cmd_bin(
      "libs/cells controller",
      "libs/cells",
      "hoskinson/agentic_cells",
      "selune-cells-bin-cache",
      fake_root,
      None,
      fake_scratch,
    )
    is Err(_),
  )

  // Inert (non-executable) file inside workspace _build MUST NOT be selected.
  let legacy_dbg = path_join(
    fake_root,
    "libs/adapter/_build/native/debug/build/cmd/cmd.exe",
  )
  ignore(write_file_str_atomic(legacy_dbg, "inert"))
  assert_true(chmod_path(legacy_dbg, 0o644))
  assert_true(
    resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) is Err(_),
  )

  // SF90-13 fu: Without a verified workspace module, chmod +x alone on ANY
  // conventional `_build` candidate or env override MUST be rejected with
  // `[workspace-bin-unverified]` — never accepted on path + permission alone.
  assert_true(chmod_path(legacy_dbg, 0o755))
  match resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for unverified legacy_dbg, got \{p}")
  }
  let legacy_rel = path_join(
    fake_root,
    "libs/adapter/_build/native/release/build/cmd/cmd.exe",
  )
  ignore(write_file_str_atomic(legacy_rel, "#!/bin/sh\nexit 0\n"))
  assert_true(chmod_path(legacy_rel, 0o755))
  match resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for unverified legacy_rel, got \{p}")
  }
  let rc2_dbg = path_join(
    fake_root,
    "libs/adapter/_build/native/debug/build/hoskinson/agentic_adapter/cmd/cmd.exe",
  )
  ignore(write_file_str_atomic(rc2_dbg, "#!/bin/sh\nexit 0\n"))
  assert_true(chmod_path(rc2_dbg, 0o755))
  match resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for unverified rc2_dbg, got \{p}")
  }
  let rc2_rel = path_join(
    fake_root,
    "libs/adapter/_build/native/release/build/hoskinson/agentic_adapter/cmd/cmd.exe",
  )
  ignore(write_file_str_atomic(rc2_rel, "#!/bin/sh\nexit 0\n"))
  assert_true(chmod_path(rc2_rel, 0o755))
  match resolve_adapter_runner_bin_with(fake_root, None, fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for unverified rc2_rel, got \{p}")
  }

  // Explicit SELUNE_ADAPTER_BIN override (both inert and chmod +x unverified script,
  // plus /usr/bin/false and /usr/bin/true) MUST be rejected before execution.
  let env_override = path_join(tmp, "override-adapter.exe")
  ignore(write_file_str_atomic(env_override, "#!/bin/sh\nexit 0\n"))
  assert_true(chmod_path(env_override, 0o644))
  match
    resolve_adapter_runner_bin_with(fake_root, Some(env_override), fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for inert override, got \{p}")
  }
  assert_true(chmod_path(env_override, 0o755))
  match
    resolve_adapter_runner_bin_with(fake_root, Some(env_override), fake_scratch) {
    Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
    Ok(p) => abort("expected rejection for unverified chmod+x override, got \{p}")
  }
  for sys_bin in ["/usr/bin/false", "/usr/bin/true"] {
    match
      resolve_adapter_runner_bin_with(fake_root, Some(sys_bin), fake_scratch) {
      Err(e) => assert_true(e.contains("[workspace-bin-unverified]"))
      Ok(p) => abort("expected rejection for \{sys_bin}, got \{p}")
    }
  }
}

///|
test "SF90-13 fu: reject caller-selected /usr/bin/false, /usr/bin/true, and unrelated conventional _build CLI before execution; accept verified workspace build" {
  let tmp = match mkdtemp(scratch_tmp_root(), "wb-sf90-13-fu-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  let orig_adapter_bin = get_env_opt("SELUNE_ADAPTER_BIN")
  let orig_cells_bin = get_env_opt("SELUNE_CELLS_BIN")
  let orig_platform_root = get_env_opt("SELUNE_PLATFORM_ROOT")
  defer {
    cleanup_workspace_cmd_built_bins()
    match orig_adapter_bin {
      Some(v) => ignore(c_test_setenv(cstr("SELUNE_ADAPTER_BIN"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("SELUNE_ADAPTER_BIN")))
    }
    match orig_cells_bin {
      Some(v) => ignore(c_test_setenv(cstr("SELUNE_CELLS_BIN"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("SELUNE_CELLS_BIN")))
    }
    match orig_platform_root {
      Some(v) => ignore(c_test_setenv(cstr("SELUNE_PLATFORM_ROOT"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("SELUNE_PLATFORM_ROOT")))
    }
    ignore(rmtree(tmp))
  }
  ignore(c_test_unsetenv(cstr("SELUNE_ADAPTER_BIN")))
  ignore(c_test_unsetenv(cstr("SELUNE_CELLS_BIN")))
  ignore(c_test_unsetenv(cstr("SELUNE_PLATFORM_ROOT")))

  let real_root = discover_platform_root()
  let work_repo = path_join(tmp, "work-repo")
  assert_true(mkdir_p(work_repo))
  ignore(write_file_str_atomic(path_join(work_repo, "marker.txt"), "fu-ok\n"))
  let pass_m = path_join(work_repo, "pass.adapter.json")
  ignore(
    write_file_str_atomic(
      pass_m,
      make_cli_adapter_manifest_json(
        "[\"sh\",\"-c\",\"test -f marker.txt\"]",
        "[\"sh\",\"-c\",\"grep -q fu-ok marker.txt\"]",
      ),
    ),
  )

  // Probe 1 & 2: SELUNE_ADAPTER_BIN=/usr/bin/false and /usr/bin/true MUST be
  // rejected BEFORE execution (no invalid runner JSON / child exit).
  for bad_bin in ["/usr/bin/false", "/usr/bin/true"] {
    assert_eq(c_test_setenv(cstr("SELUNE_ADAPTER_BIN"), cstr(bad_bin)), 0)
    let (code_bad, out_bad) = dispatch_cli([
      "--repo", work_repo, "validate", "--adapter", pass_m, "--timeout-s", "20",
    ])
    assert_eq(code_bad, 1)
    assert_true(out_bad.contains("[workspace-bin-unverified]"))
    assert_false(out_bad.contains("invalid JSON"))
  }
  ignore(c_test_unsetenv(cstr("SELUNE_ADAPTER_BIN")))

  // Probe 4: SELUNE_CELLS_BIN=/usr/bin/false MUST be rejected BEFORE execution
  // (never reaches cells_ctl exec / child exit 1).
  assert_eq(c_test_setenv(cstr("SELUNE_CELLS_BIN"), cstr("/usr/bin/false")), 0)
  let hub_bad = path_join(tmp, "hub-bad")
  assert_true(mkdir_p(hub_bad))
  match run_cells_ctl(hub_bad, ["init-hub", "--allow-nonempty"]) {
    Err(e) => {
      assert_true(e.contains("[workspace-bin-unverified]"))
      assert_false(e.contains("cells_ctl failed (exit="))
    }
    Ok(_) => abort("expected SELUNE_CELLS_BIN=/usr/bin/false to be rejected")
  }
  ignore(c_test_unsetenv(cstr("SELUNE_CELLS_BIN")))

  // Probe 3: Unrelated executable placed at conventional `_build` path in an
  // isolated workspace checkout MUST be rejected BEFORE execution, MUST NOT
  // execute, and MUST preserve the pre-existing `_build` directory; replacing
  // it with the verified workspace binary succeeds.
  let iso_root = path_join(tmp, "iso-root")
  assert_true(mkdir_p(path_join(iso_root, "libs")))
  match
    exec_cmd([
      "cp",
      "-R",
      path_join(real_root, "libs/adapter"),
      path_join(iso_root, "libs/adapter"),
    ]) {
    Ok(r) if r.exit_code == 0 => ()
    _ => abort("failed to copy libs/adapter into isolated checkout")
  }
  ignore(rmtree(path_join(iso_root, "libs/adapter/_build")))
  match
    exec_cmd([
      "ln",
      "-s",
      path_join(real_root, "vendor"),
      path_join(iso_root, "vendor"),
    ]) {
    Ok(r) if r.exit_code == 0 => ()
    _ => abort("failed to symlink vendor into isolated checkout")
  }
  let poison_marker = path_join(tmp, "conv_build_ran.marker")
  let conv_adapter = path_join(
    iso_root,
    "libs/adapter/_build/native/release/build/hoskinson/agentic_adapter/cmd/cmd.exe",
  )
  ignore(
    write_file_str_atomic(
      conv_adapter,
      "#!/bin/sh\necho ran > '\{poison_marker}'\nexit 2\n",
    ),
  )
  assert_true(chmod_path(conv_adapter, 0o755))
  assert_eq(c_test_setenv(cstr("SELUNE_PLATFORM_ROOT"), cstr(iso_root)), 0)
  let (code_conv, out_conv) = dispatch_cli([
    "--repo", work_repo, "validate", "--adapter", pass_m, "--timeout-s", "20",
  ])
  assert_eq(code_conv, 1)
  assert_true(out_conv.contains("[workspace-bin-unverified]"))
  assert_false(out_conv.contains("invalid JSON"))
  assert_false(path_exists_any(poison_marker))
  // Pre-existing `_build` directory MUST remain intact!
  assert_true(is_file_follow(conv_adapter))

  // Positive control: replacing conventional `_build` candidate and env override
  // with the verified workspace-built binary from this checkout passes!
  ignore(rmtree(path_join(iso_root, "libs/adapter/_build")))
  let verified_bin = match
    resolve_adapter_runner_bin_with(iso_root, None, scratch_tmp_root()) {
    Ok(b) => b
    Err(e) => abort("verified workspace build failed: \{e}")
  }
  match read_file_bytes(verified_bin) {
    Ok(bytes) => {
      assert_true(mkdir_p(path_parent(conv_adapter)))
      ignore(write_file_bytes_atomic(conv_adapter, bytes))
      assert_true(chmod_path(conv_adapter, 0o755))
      let verified_override = path_join(tmp, "verified-override.exe")
      ignore(write_file_bytes_atomic(verified_override, bytes))
      assert_true(chmod_path(verified_override, 0o755))
      assert_eq(
        resolve_adapter_runner_bin_with(iso_root, None, scratch_tmp_root()),
        Ok(realpath_or(conv_adapter)),
      )
      assert_eq(
        resolve_adapter_runner_bin_with(
          iso_root,
          Some(verified_override),
          scratch_tmp_root(),
        ),
        Ok(realpath_or(verified_override)),
      )
    }
    Err(e) => abort("failed to read verified binary: \{e}")
  }
  let (code_ok, out_ok) = dispatch_cli([
    "--repo", work_repo, "validate", "--adapter", pass_m, "--timeout-s", "20",
  ])
  assert_eq(code_ok, 0)
  let j_ok = parse_json_str(out_ok).unwrap()
  assert_eq(jget_str(j_ok, "state"), Some("completed"))
  assert_eq(jget_str(j_ok, "result"), Some("passed"))
}

///|
test "SF90-13 r3: poisoned shared scratch cache (inert file and exit-99 script) cannot break or hijack agentic validate --adapter or libs/cells" {
  let poison_tmp = match mkdtemp(scratch_tmp_root(), "wb-sf90-13-poison-") {
    Ok(d) => d
    Err(e) => abort(e)
  }
  let orig_tmpdir = get_env_opt("TMPDIR")
  let orig_adapter_bin = get_env_opt("SELUNE_ADAPTER_BIN")
  let orig_cells_bin = get_env_opt("SELUNE_CELLS_BIN")
  defer {
    cleanup_workspace_cmd_built_bins()
    match orig_tmpdir {
      Some(v) => ignore(c_test_setenv(cstr("TMPDIR"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("TMPDIR")))
    }
    match orig_adapter_bin {
      Some(v) => ignore(c_test_setenv(cstr("SELUNE_ADAPTER_BIN"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("SELUNE_ADAPTER_BIN")))
    }
    match orig_cells_bin {
      Some(v) => ignore(c_test_setenv(cstr("SELUNE_CELLS_BIN"), cstr(v)))
      None => ignore(c_test_unsetenv(cstr("SELUNE_CELLS_BIN")))
    }
    ignore(rmtree(poison_tmp))
  }
  assert_eq(c_test_setenv(cstr("TMPDIR"), cstr(poison_tmp)), 0)
  ignore(c_test_unsetenv(cstr("SELUNE_ADAPTER_BIN")))
  ignore(c_test_unsetenv(cstr("SELUNE_CELLS_BIN")))

  let poison_adapter = path_join(
    poison_tmp,
    "selune-adapter-bin-cache/native/release/build/hoskinson/agentic_adapter/cmd/cmd.exe",
  )
  let poison_cells = path_join(
    poison_tmp,
    "selune-cells-bin-cache/native/release/build/hoskinson/agentic_cells/cmd/cmd.exe",
  )

  let work_repo = path_join(poison_tmp, "adapter-work")
  assert_true(mkdir_p(work_repo))
  ignore(
    write_file_str_atomic(path_join(work_repo, "marker.txt"), "sf90-13-ok\n"),
  )
  let pass_m = path_join(work_repo, "pass.adapter.json")
  ignore(
    write_file_str_atomic(
      pass_m,
      make_cli_adapter_manifest_json(
        "[\"sh\",\"-c\",\"test -f marker.txt\"]",
        "[\"sh\",\"-c\",\"grep -q sf90-13-ok marker.txt\"]",
      ),
    ),
  )

  // 1. Astra's exact probe: inert regular files at both unscoped shared cache paths.
  cleanup_workspace_cmd_built_bins()
  ignore(write_file_str_atomic(poison_adapter, "inert-adapter-poison"))
  assert_true(chmod_path(poison_adapter, 0o644))
  ignore(write_file_str_atomic(poison_cells, "inert-cells-poison"))
  assert_true(chmod_path(poison_cells, 0o644))

  let (c1, out1) = dispatch_cli([
    "--repo", work_repo, "validate", "--adapter", pass_m, "--timeout-s", "20",
  ])
  assert_eq(c1, 0)
  let j1 = parse_json_str(out1).unwrap()
  assert_eq(jget_str(j1, "state"), Some("completed"))
  assert_eq(jget_str(j1, "result"), Some("passed"))

  let hub1 = path_join(poison_tmp, "hub-inert")
  assert_true(mkdir_p(hub1))
  let cells_res1 = run_cells_ctl(hub1, ["init-hub", "--allow-nonempty"])
  assert_true(cells_res1 is Ok(_))
  assert_true(is_dir_follow(path_join(hub1, "hub.git")))

  // 2. Stronger hijack probe: executable `exit 99` scripts at both unscoped shared cache paths,
  // with cold in-process cache forced by cleanup_workspace_cmd_built_bins().
  cleanup_workspace_cmd_built_bins()
  ignore(write_file_str_atomic(poison_adapter, "#!/bin/sh\nexit 99\n"))
  assert_true(chmod_path(poison_adapter, 0o755))
  ignore(write_file_str_atomic(poison_cells, "#!/bin/sh\nexit 99\n"))
  assert_true(chmod_path(poison_cells, 0o755))

  let (c2, out2) = dispatch_cli([
    "--repo", work_repo, "validate", "--adapter", pass_m, "--timeout-s", "20",
  ])
  assert_eq(c2, 0)
  let j2 = parse_json_str(out2).unwrap()
  assert_eq(jget_str(j2, "state"), Some("completed"))
  assert_eq(jget_str(j2, "result"), Some("passed"))

  let hub2 = path_join(poison_tmp, "hub-exec99")
  assert_true(mkdir_p(hub2))
  let cells_res2 = run_cells_ctl(hub2, ["init-hub", "--allow-nonempty"])
  assert_true(cells_res2 is Ok(_))
  assert_true(is_dir_follow(path_join(hub2, "hub.git")))
}
