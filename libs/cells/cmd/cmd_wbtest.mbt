///|
/// Native whitebox integration & regression tests for `libs/cells/cmd`.
/// Verifies canonical lexicographical JSON sorting, live SQLite + Git Opus 01b GC fixes
/// (W7.3/W5.2, W9.6, W9.4, W7.2, W9.2), and Dogfood #169/#170/#190/#193 fixes.

///|
test "lexicographical_json_sorting_not_shortlex" {
  // MoonBit String::compare is shortlex ("z" < "aa"); json_obj MUST sort lexicographically ("aa" < "z")!
  let j = json_obj([("z", "1"), ("aa", "2"), ("b", "3")])
  assert_eq(j, "{\"aa\":2,\"b\":3,\"z\":1}")
}

///|
test "live_opus_01b_all_5_gc_regressions_and_dogfood_fixes" {
  match verify_opus_01b_gc_regressions() {
    Ok(res) => assert_true(str_index_of(res, "\"status\":\"PASS\"") >= 0)
    Err(e) => fail("Opus 01b GC regressions failed: " + e.tag() + ": " + e.message())
  }
}

///|
test "live_gate_12_positive_cgroup_observation_fail_closed" {
  match verify_gate_12_positive_proc_observation() {
    Ok(res) => assert_true(str_index_of(res, "\"status\":\"PASS\"") >= 0)
    Err(e) => fail("Gate 12 failed: " + e.tag() + ": " + e.message())
  }
}

///|
test "init_hub_refuses_git_checkout_and_nonempty_allows_empty_and_idempotent_reinit" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-init-guard-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }

  // 1. Existing Git checkout (.git directory with HEAD) must be refused without creating hub files
  let git_dir_repo = path_join(lab, "git-dir-checkout")
  ignore(host_mkdir_p(path_join(git_dir_repo, ".git")))
  ignore(host_write_file_strict(path_join(path_join(git_dir_repo, ".git"), "HEAD"), "ref: refs/heads/main\n", mode=0o644))
  let mgr_git = WorktreeCellsManager::new(git_dir_repo)
  match mgr_git.init_hub() {
    Ok(_) => {
      cleanup()
      fail("init_hub unexpectedly accepted a .git directory checkout")
    }
    Err(e) => {
      assert_eq(e.tag(), "InvalidPath")
      assert_true(str_index_of(e.message(), "~/.cache/selune-cells") >= 0)
      assert_true(str_index_of(e.message(), "--allow-nonempty") >= 0)
      assert_true(!path_exists(path_join(git_dir_repo, "hub.git")))
      assert_true(!path_exists(path_join(git_dir_repo, "cells")))
      assert_true(!path_exists(path_join(git_dir_repo, "registry.db")))
    }
  }

  // 2. Nested subdirectory inside a Git checkout must also be refused
  let git_nested = path_join(git_dir_repo, "nested/hub")
  let mgr_nested = WorktreeCellsManager::new(git_nested)
  match mgr_nested.init_hub() {
    Ok(_) => {
      cleanup()
      fail("init_hub unexpectedly accepted a nested subdir inside a Git working tree")
    }
    Err(e) => {
      assert_eq(e.tag(), "InvalidPath")
      assert_true(!path_exists(git_nested))
    }
  }

  // 3. Git worktree checkout (.git file) must also be refused
  let git_wt_repo = path_join(lab, "git-file-worktree")
  ignore(host_mkdir_p(git_wt_repo))
  ignore(host_write_file_strict(path_join(git_wt_repo, ".git"), "gitdir: /tmp/fake\n", mode=0o644))
  let mgr_wt = WorktreeCellsManager::new(git_wt_repo)
  match mgr_wt.init_hub() {
    Ok(_) => {
      cleanup()
      fail("init_hub unexpectedly accepted a .git file worktree checkout")
    }
    Err(e) => {
      assert_eq(e.tag(), "InvalidPath")
      assert_true(!path_exists(path_join(git_wt_repo, "hub.git")))
    }
  }

  // 4. Non-empty non-Git directory with stray files must be refused unless --allow-nonempty is set
  let stray_dir = path_join(lab, "nonempty-dir")
  ignore(host_mkdir_p(stray_dir))
  ignore(host_write_file_strict(path_join(stray_dir, "README.md"), "# stray\n", mode=0o644))
  let mgr_stray = WorktreeCellsManager::new(stray_dir)
  match mgr_stray.init_hub() {
    Ok(_) => {
      cleanup()
      fail("init_hub unexpectedly accepted non-empty dir with README.md")
    }
    Err(e) => {
      assert_eq(e.tag(), "InvalidPath")
      assert_true(str_index_of(e.message(), "README.md") >= 0)
      assert_true(!path_exists(path_join(stray_dir, "hub.git")))
    }
  }
  match mgr_stray.init_hub(allow_nonempty=true) {
    Ok(info) => assert_true(path_is_dir(info.hub_path))
    Err(e) => {
      cleanup()
      fail("init_hub(allow_nonempty=true) failed: " + e.tag() + ": " + e.message())
    }
  }

  // 5. Empty directory must be accepted, and idempotent re-init on the valid hub must succeed
  let clean_hub = path_join(lab, "clean-hub")
  ignore(host_mkdir_p(clean_hub))
  let mgr_clean = WorktreeCellsManager::new(clean_hub)
  match mgr_clean.init_hub() {
    Ok(info) => {
      assert_true(path_is_dir(info.hub_path))
      assert_true(path_is_dir(info.cells_root))
      assert_true(path_is_file(info.registry_path))
    }
    Err(e) => {
      cleanup()
      fail("init_hub on empty dir failed: " + e.tag() + ": " + e.message())
    }
  }
  match mgr_clean.init_hub() {
    Ok(info2) => assert_true(path_is_dir(info2.hub_path))
    Err(e) => {
      cleanup()
      fail("idempotent re-init on existing valid hub failed: " + e.tag() + ": " + e.message())
    }
  }

  cleanup()
}

///|
test "gap22_unresolvable_conflict_creates_fresh_recell_without_mutating_active" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap22-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub() {
    Err(e) => { cleanup(); fail("init_hub failed: " + e.message()) }
    Ok(_) => ()
  }
  let base = match seed_hub_files(mgr, [
    ("shared.mbt", "pub fn x() -> Int { 0 }\n"),
    ("other.mbt", "pub fn y() -> Int { 0 }\n"),
  ]) {
    Ok(b) => b
    Err(e) => { cleanup(); fail("seed failed: " + e.message()) }
  }

  let c1 = mgr.create_cell(task="edit-shared-1", base=Some(base)).unwrap()
  let c2 = mgr.create_cell(task="edit-shared-2", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr, c1, "shared.mbt", "pub fn x() -> Int { 1 }\n", "c1").unwrap())
  ignore(cell_commit_file(mgr, c2, "shared.mbt", "pub fn x() -> Int { 2 }\n", "c2").unwrap())
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  ignore(mgr.supervisor_publish(c2.cell).unwrap())

  let r1 = mgr.land_candidate(c1.cell, validator_cmd=["true"]).unwrap()
  assert_eq(r1.status, "landed")
  let head1 = r1.head.unwrap()

  // Unresolvable merge conflict on c2 with recreate_on_conflict=true must create a fresh cell
  // from updated target HEAD without mutating c2!
  let r2 = mgr.land_candidate(c2.cell, validator_cmd=["true"], recreate_on_conflict=true).unwrap()
  assert_eq(r2.status, "conflict")
  let fresh1_id = match r2.recreate_cell {
    Some(id) => id
    None => { cleanup(); fail("expected recreate_cell on conflict") }
  }
  assert_true(fresh1_id != c2.cell && str_starts_with(fresh1_id, "c-"))
  // Verify original c2 was NOT mutated
  assert_true(path_is_dir(c2.path))
  let c2_src = host_read_text_full(path_join(c2.path, "shared.mbt")).unwrap_or("")
  assert_true(str_index_of(c2_src, "{ 2 }") >= 0)
  let c2_row = mgr.db.get_cell(c2.cell).unwrap().unwrap()
  assert_eq(c2_row.state, "submitted")
  assert_eq(c2_row.base, base)
  // Verify fresh cell is based on updated target HEAD (head1)
  let fresh1_row = mgr.db.get_cell(fresh1_id).unwrap().unwrap()
  assert_eq(fresh1_row.state, "created")
  assert_eq(fresh1_row.base, head1)
  assert_true(path_is_dir(fresh1_row.path))
  let fresh1_src = host_read_text_full(path_join(fresh1_row.path, "shared.mbt")).unwrap_or("")
  assert_true(str_index_of(fresh1_src, "{ 1 }") >= 0)
  let fresh1_head = str_trim(run_cmd(["git", "-C", fresh1_row.path, "rev-parse", "HEAD"], env=mgr.cell_object_env(fresh1_row.path)).stdout)
  assert_eq(fresh1_head, head1)

  // Now verify converge_batch(..., recreate_on_conflict=true) creates re-cell at updated HEAD AFTER clean sibling lands!
  let c3 = mgr.create_cell(task="clean-other", base=Some(base)).unwrap()
  let c4 = mgr.create_cell(task="conflict-batch", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr, c3, "other.mbt", "pub fn y() -> Int { 42 }\n", "c3").unwrap())
  ignore(cell_commit_file(mgr, c4, "shared.mbt", "pub fn x() -> Int { 99 }\n", "c4").unwrap())
  ignore(mgr.supervisor_publish(c3.cell).unwrap())
  ignore(mgr.supervisor_publish(c4.cell).unwrap())

  let bres = mgr.converge_batch([c3.cell, c4.cell], validator_cmd=["true"], recreate_on_conflict=true).unwrap()
  assert_eq(bres.landed, [c3.cell])
  assert_eq(bres.conflicts, [c4.cell])
  assert_eq(bres.recreated_cells.length(), 1)
  assert_eq(bres.recreated_cells[0].0, c4.cell)
  let fresh2_id = bres.recreated_cells[0].1
  let fresh2_row = mgr.db.get_cell(fresh2_id).unwrap().unwrap()
  assert_eq(fresh2_row.base, bres.head)
  assert_true(bres.head != head1)
  assert_true(str_index_of(host_read_text_full(path_join(fresh2_row.path, "other.mbt")).unwrap_or(""), "42") >= 0)
  assert_true(str_index_of(host_read_text_full(path_join(c4.path, "shared.mbt")).unwrap_or(""), "99") >= 0)

  cleanup()
}

///|
test "gap23_cli_land_batch_emits_frozen_batch_receipt_and_lands_ordered_candidates" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap23-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [
    ("a.mbt", "pub fn a() -> Int { 0 }\n"),
    ("b.mbt", "pub fn b() -> Int { 0 }\n"),
  ]).unwrap()

  let c1 = mgr.create_cell(task="batch-a", base=Some(base)).unwrap()
  let c2 = mgr.create_cell(task="batch-b", base=Some(base)).unwrap()
  let oid1 = cell_commit_file(mgr, c1, "a.mbt", "pub fn a() -> Int { 10 }\n", "c1").unwrap()
  let oid2 = cell_commit_file(mgr, c2, "b.mbt", "pub fn b() -> Int { 20 }\n", "c2").unwrap()
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  ignore(mgr.supervisor_publish(c2.cell).unwrap())

  // Exercise real CLI `land-batch` subcommand end-to-end
  let rc = run_cli([
    "cells_ctl", "--root", lab, "land-batch",
    "--cells", c1.cell + "," + c2.cell,
    "--validator", "true",
  ])
  assert_eq(rc, 0)
  let q1 = mgr.db.get_queue_entry(c1.cell).unwrap().unwrap()
  let q2 = mgr.db.get_queue_entry(c2.cell).unwrap().unwrap()
  assert_eq(q1.status, "landed")
  assert_eq(q2.status, "landed")
  let main_a = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:a.mbt"]).stdout
  let main_b = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:b.mbt"]).stdout
  assert_true(str_index_of(main_a, "10") >= 0 && str_index_of(main_b, "20") >= 0)

  // Verify BatchResult JSON contains ordered frozen_batch_receipt (candidate_id, commit_sha)
  let c3 = mgr.create_cell(task="batch-c", base=Some(mgr.head_oid().unwrap())).unwrap()
  let oid3 = cell_commit_file(mgr, c3, "c.mbt", "pub fn c() -> Int { 30 }\n", "c3").unwrap()
  ignore(mgr.supervisor_publish(c3.cell).unwrap())
  let br = mgr.converge_batch([c3.cell], validator_cmd=["true"]).unwrap()
  let bjson = br.to_json()
  assert_true(str_index_of(bjson, "\"frozen_batch_receipt\":[{\"candidate_id\":\"" + c3.cell + "\",\"commit_sha\":\"" + oid3 + "\"}]") >= 0)
  assert_true(oid1.length() == 40 && oid2.length() == 40)

  cleanup()
}

///|
test "gap24_reconcile_retains_live_held_waiting_candidates_and_reclaims_expired_unheld" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap24-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub(default_lease_ms=1000L).unwrap())
  let base = seed_hub_files(mgr, [
    ("a.mbt", "pub fn a() -> Int { 0 }\n"),
    ("b.mbt", "pub fn b() -> Int { 0 }\n"),
  ]).unwrap()

  // 1. Active lease cell -> MUST be retained
  let c_live = mgr.create_cell(task="gc-live", base=Some(base), lease_ms=Some(600_000L)).unwrap()

  // 2. Retention-held abandoned cell -> MUST be retained
  let c_held = mgr.create_cell(task="gc-held", base=Some(base), lease_ms=Some(500L)).unwrap()
  let c_held_ab = mgr.abandon_cell(c_held.cell, reason="debug").unwrap()
  ignore(mgr.db.set_debug_hold(role="collector", cell_id=c_held_ab.cell, expected_version=c_held_ab.version, hold_ms=600_000L).unwrap())

  // 3. Waiting submitted candidate in queue -> MUST be retained by reconcile
  let c_wait = mgr.create_cell(task="gc-waiting", base=Some(base), lease_ms=Some(500L)).unwrap()
  ignore(cell_commit_file(mgr, c_wait, "a.mbt", "pub fn a() -> Int { 7 }\n", "wait").unwrap())
  ignore(mgr.supervisor_publish(c_wait.cell).unwrap())

  // 4. Expired unheld cell -> MUST be reclaimed
  let c_exp = mgr.create_cell(task="gc-expired", base=Some(base), lease_ms=Some(500L)).unwrap()

  // 5. Already-landed submitted cell (no longer waiting in queue) -> MUST be reclaimed
  let c_landed = mgr.create_cell(task="gc-landed", base=Some(base), lease_ms=Some(500L)).unwrap()
  ignore(cell_commit_file(mgr, c_landed, "b.mbt", "pub fn b() -> Int { 8 }\n", "landed").unwrap())
  ignore(mgr.supervisor_publish(c_landed.cell).unwrap())
  let lr = mgr.land_candidate(c_landed.cell, validator_cmd=["true"]).unwrap()
  assert_eq(lr.status, "landed")

  // Dry-run reclaim wired via `@cells.plan_reclaim` refuses live leased cell
  assert_true(mgr.reclaim_cell(c_live.cell, dry_run=true) is Err(InvalidTransition(_)))

  // Advance clock past 500ms lease expiry (live & held still valid at 600_000ms)
  ignore(mgr.db.advance_clock_ms(2_000L))
  ignore(mgr.reconcile(dry_run=false).unwrap())

  // Active lease, retention hold, waiting candidate, and main history MUST survive
  assert_true(path_is_dir(c_live.path))
  assert_true(path_is_dir(c_held.path))
  assert_true(path_is_dir(c_wait.path))
  assert_eq(run_cmd(["git", "-C", mgr.hub_path, "show-ref", "--verify", "--quiet", "refs/heads/main"]).returncode, 0)
  assert_eq(run_cmd(["git", "-C", mgr.hub_path, "show-ref", "--verify", "--quiet", "refs/candidates/" + c_wait.cell]).returncode, 0)

  // Expired unheld worktree & already-landed worktree MUST be reclaimed
  assert_true(!path_exists(c_exp.path))
  assert_eq(mgr.db.get_cell(c_exp.cell).unwrap().unwrap().state, "reclaimed")
  assert_true(!path_exists(c_landed.path))
  assert_eq(mgr.db.get_cell(c_landed.cell).unwrap().unwrap().state, "reclaimed")

  cleanup()
}

///|
test "gap25_live_unshare_all_rlimits_and_validate_runner_integration" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap25-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [
    ("moon.mod", "name = \"test/sb_demo\"\nversion = \"0.1.0\"\npreferred_target = \"wasm\"\n"),
    ("moon.pkg", ""),
    ("lib.mbt", "pub fn v() -> Int { 1 }\n"),
  ]).unwrap()

  let c1 = mgr.create_cell(task="sb-probe", base=Some(base)).unwrap()
  let probe =
    "set +e\n" +
    "echo \"HOST=$(hostname)\"\n" +
    "echo \"NOFILE=$(ulimit -n)\"\n" +
    "echo \"CORE=$(ulimit -c)\"\n" +
    "echo \"FSIZE=$(ulimit -f)\"\n" +
    "if touch /cannot_write_root 2>/dev/null; then echo 'ROOT_RO=0'; else echo 'ROOT_RO=1'; fi\n" +
    "echo 'pub fn v() -> Int { 2 }' > lib.mbt\n" +
    "git commit -qam 'sb-edit'\n" +
    "echo \"COMMIT_RC=$?\"\n"
  let run_res = mgr.run_supervised_cell(c1.cell, ["bash", "-c", probe], auto_submit=false).unwrap()
  let kv = parse_kv_stdout(run_res.stdout)
  assert_eq(kv.get("HOST"), Some("cell-sandbox"))
  assert_eq(kv.get("NOFILE"), Some("1024"))
  assert_eq(kv.get("CORE"), Some("0"))
  assert_eq(kv.get("FSIZE"), Some("1048576"))
  assert_eq(kv.get("ROOT_RO"), Some("1"))
  assert_eq(kv.get("COMMIT_RC"), Some("0"))

  // Verify validation sandbox enforces --unshare-all, rlimits, and runs `moon check`
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  let l1 = mgr.land_candidate(
    c1.cell,
    validator_cmd=[
      "bash", "-c",
      "test \"$(hostname)\" = cell-validator && test \"$(ulimit -n)\" = 1024 && test \"$(ulimit -c)\" = 0 && moon check",
    ],
  ).unwrap()
  assert_eq(l1.status, "landed")
  assert_true(l1.receipt.unwrap().sandboxed)

  // Verify optional delegation to `libs/validate/cmd` native binary when built
  match resolve_validate_runner_bin() {
    Some(vbin) => {
      let c2 = mgr.create_cell(task="sb-val-cli", base=Some(mgr.head_oid().unwrap())).unwrap()
      ignore(cell_commit_file(mgr, c2, "lib.mbt", "pub fn v() -> Int { 3 }\n", "c2").unwrap())
      ignore(mgr.supervisor_publish(c2.cell).unwrap())
      let l2 = mgr.land_candidate(
        c2.cell,
        validator_cmd=["/usr/bin/true"],
        use_validate_runner=true,
        validate_runner_bin=Some(vbin),
      ).unwrap()
      assert_eq(l2.status, "landed")
      assert_true(l2.receipt.unwrap().sandboxed)
    }
    None => ()
  }

  cleanup()
}

///|
test "gap81_renew_lease_enforces_real_supervisor_uid_boundary" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap81-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    host_unsetenv("CELL_ROLE")
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [("lib.mbt", "pub fn x() -> Int { 1 }\n")]).unwrap()
  let c1 = mgr.create_cell(task="uid-renew", base=Some(base), lease_ms=Some(10_000L)).unwrap()

  // 1. Real supervisor UID succeeds via API and CLI
  let ok_r = mgr.renew_cell_lease(c1.cell, ttl_ms=Some(120_000L)).unwrap()
  assert_true(ok_r.version > c1.version)
  assert_eq(run_cli(["cells_ctl", "--root", lab, "renew-lease", "--cell", c1.cell, "--ttl-ms", "120000"]), 0)

  // 2. Wrong expected_supervisor_uid rejected
  let cur = mgr.db.get_cell(c1.cell).unwrap().unwrap()
  assert_true(
    mgr.renew_cell_lease(c1.cell, expected_supervisor_uid=Some(ffi_getuid() + 9999))
    is Err(SupervisorBoundaryError(_))
  )

  // 3. Direct DB call with non-supervisor caller_uid rejected even with role="supervisor"
  assert_true(
    mgr.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=cur.version, caller_uid=Some(65534))
    is Err(SupervisorBoundaryError(_))
  )

  // 4. CELL_ROLE=agent rejected at both manager and DB layers
  host_setenv("CELL_ROLE", "agent")
  assert_true(mgr.renew_cell_lease(c1.cell) is Err(SupervisorBoundaryError(_)))
  assert_true(
    mgr.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=cur.version)
    is Err(SupervisorBoundaryError(_))
  )
  host_unsetenv("CELL_ROLE")

  // 5. Recorded supervisor_uid != current OS getuid() rejected in API, DB, and CLI!
  let fake_sup = ffi_getuid() + 42
  ignore(mgr.db.set_meta("supervisor_uid", fake_sup.to_string()))
  assert_true(mgr.renew_cell_lease(c1.cell) is Err(SupervisorBoundaryError(_)))
  assert_true(
    mgr.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=cur.version)
    is Err(SupervisorBoundaryError(_))
  )
  assert_eq(run_cli(["cells_ctl", "--root", lab, "renew-lease", "--cell", c1.cell]), 1)

  cleanup()
}

///|
test "gap84_real_os_hostname_not_hardcoded_and_gap83_shared_model_wiring" {
  // Pure resolution never hardcodes "muninn"
  assert_eq(resolve_cell_host("", "worker-box-7", Some("env-box")), "worker-box-7")
  assert_eq(resolve_cell_host("", "", Some("env-box")), "env-box")
  assert_eq(resolve_cell_host("", "", None), "localhost")
  assert_eq(resolve_cell_host("explicit-host", "worker-box-7", None), "explicit-host")

  // FFI gethostname matches real OS hostname
  let real_os = str_trim(run_cmd(["hostname"]).stdout)
  let got_os = host_hostname()
  assert_true(got_os.length() > 0)
  if real_os.length() > 0 {
    assert_eq(got_os, real_os)
  }

  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-gap84-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [("lib.mbt", "pub fn h() -> Int { 1 }\n")]).unwrap()

  let c_def = mgr.create_cell(task="host-default", base=Some(base)).unwrap()
  assert_eq(c_def.host, got_os)
  let c_custom = mgr.create_cell(task="host-custom", base=Some(base), host="node-alpha-9").unwrap()
  assert_eq(c_custom.host, "node-alpha-9")

  // Gap 83: shared `@cells.collect_metrics`, `@cells.can_run_prune_now`, and `@cells.SupervisorMap`
  let mjson = mgr.collect_metrics_json().unwrap()
  assert_true(str_index_of(mjson, "\"created\":2") >= 0)
  assert_true(str_index_of(mjson, "\"worktree_count\":2") >= 0)
  assert_true(mgr.run_hub_gc(prune_now=true) is Err(LiveCellsActive(_)))
  assert_eq(mgr.supervisors.active_count(), 0)

  cleanup()
}

///|
test "gap_n4_unified_defaults_and_l5_live_held_out_tests_hidden_in_cell_sandbox" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-n4-l5-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [
    ("moon.mod", "name = \"test/l5_demo\"\nversion = \"0.1.0\"\npreferred_target = \"wasm\"\n"),
    ("moon.pkg", ""),
    ("lib.mbt", "pub fn answer() -> Int { 41 }\n"),
    ("held_out_tests/secret_eval.mbt", "// SECRET_HELD_OUT_TOKEN_L5\ntest \"secret\" { assert_eq(answer(), 42) }\n"),
  ]).unwrap()

  let c1 = mgr.create_cell(task="l5-hide-probe", base=Some(base)).unwrap()

  // N4: verify manager build_sandbox_argv uses the exact canonical SandboxPolicy::default() values
  let def_pol = @cells.SandboxPolicy::default()
  let argv = mgr.build_sandbox_argv(c1.cell, c1.path, ["ls", "held_out_tests"])
  assert_true(argv.contains("MemoryMax=" + def_pol.memory_max_mb.to_string() + "M"))
  assert_true(argv.contains("MemorySwapMax=" + def_pol.memory_swap_max_mb.to_string() + "M"))
  assert_true(argv.contains("TasksMax=" + def_pol.tasks_max.to_string()))
  assert_true(argv.contains("CPUQuota=" + def_pol.cpu_quota_pct.to_string() + "%"))
  assert_true(argv.contains(c1.path + "/held_out_tests"))

  // L5 live test: inside agent cell bwrap sandbox, `ls held_out_tests` sees an empty directory
  // and `held_out_tests/secret_eval.mbt` is unreadable!
  let probe =
    "set +e\n" +
    "HO_LIST=$(ls -A held_out_tests 2>&1)\n" +
    "HO_LS_RC=$?\n" +
    "cat held_out_tests/secret_eval.mbt >/dev/null 2>&1\n" +
    "HO_CAT_RC=$?\n" +
    "echo 'pub fn answer() -> Int { 42 }' > lib.mbt\n" +
    "git add lib.mbt && git commit -qm 'fix-answer'\n" +
    "COMMIT_RC=$?\n" +
    "echo \"HO_LS_RC=$HO_LS_RC\"\n" +
    "echo \"HO_LIST=$HO_LIST\"\n" +
    "echo \"HO_CAT_RC=$HO_CAT_RC\"\n" +
    "echo \"COMMIT_RC=$COMMIT_RC\"\n"
  let run_res = mgr.run_supervised_cell(c1.cell, ["bash", "-c", probe], auto_submit=false).unwrap()
  let kv = parse_kv_stdout(run_res.stdout)
  assert_eq(kv.get("HO_LS_RC"), Some("0"))
  assert_eq(kv.get("HO_LIST"), Some(""))
  assert_true(kv.get("HO_CAT_RC") != Some("0"))
  assert_eq(kv.get("COMMIT_RC"), Some("0"))

  // Validation sandbox MUST still be able to read held_out_tests/!
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  let land_res = mgr.land_candidate(
    c1.cell,
    validator_cmd=[
      "bash", "-c",
      "grep -q SECRET_HELD_OUT_TOKEN_L5 held_out_tests/secret_eval.mbt && grep -q '42' lib.mbt",
    ],
  ).unwrap()
  assert_eq(land_res.status, "landed")
  assert_true(land_res.receipt.unwrap().sandboxed)

  cleanup()
}
