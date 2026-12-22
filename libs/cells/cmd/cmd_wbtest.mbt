///|
/// Native whitebox integration & regression tests for `libs/cells/cmd`.
/// Verifies canonical lexicographical JSON sorting, live SQLite + Git GC R01b fixes
/// (W7.3/W5.2, W9.6, W9.4, W7.2, W9.2), and Dogfood #169/#170/#190/#193 fixes.

///|
test "lexicographical_json_sorting_not_shortlex" {
  // MoonBit String::compare is shortlex ("z" < "aa"); json_obj MUST sort lexicographically ("aa" < "z")!
  let j = json_obj([("z", "1"), ("aa", "2"), ("b", "3")])
  assert_eq(j, "{\"aa\":2,\"b\":3,\"z\":1}")
}

///|
test "live_gc_r01b_all_5_gc_regressions_and_dogfood_fixes" {
  match verify_opus_01b_gc_regressions() {
    Ok(res) => assert_true(str_index_of(res, "\"status\":\"PASS\"") >= 0)
    Err(e) => fail("GC R01b regressions failed: " + e.tag() + ": " + e.message())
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

  // Only one member was recorded before interruption. A subsequent
  // submission for the other cell must never inherit its predecessor's landing.
  let tip = mgr.head_oid().unwrap()
  let conn = mgr.db.connect().unwrap()
  conn.exec("UPDATE queue_entries SET status='pending', commit_oid='" + oid1 +
    "' WHERE cell='" + c2.cell + "'").unwrap()
  conn.close()
  mgr.db.record_journal(op_id="land-" + str_prefix(tip, 12), op_type="land",
    cell=c1.cell + "," + c2.cell, phase="git_landed").unwrap()
  let recovered = WorktreeCellsManager::new(lab)
  recovered.recover_landed_queue().unwrap()
  assert_eq(mgr.db.get_queue_entry(c1.cell).unwrap().unwrap().status, "landed")
  assert_eq(mgr.db.get_queue_entry(c2.cell).unwrap().unwrap().status, "pending")
  let restore = mgr.db.connect().unwrap()
  restore.exec("UPDATE queue_entries SET commit_oid='" + oid2 +
    "' WHERE cell='" + c2.cell + "'").unwrap()
  restore.close()
  recovered.recover_landed_queue().unwrap()
  recovered.recover_landed_queue().unwrap()
  assert_eq(mgr.db.get_queue_entry(c2.cell).unwrap().unwrap().status, "landed")
  assert_eq(mgr.head_oid().unwrap(), tip)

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

///|
test "dogfood_f1_create_batch_forwards_lease_ms_and_golden_build" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-df1-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let root = path_join(lab, "hub-root")
  let golden = path_join(lab, "golden")
  ignore(host_mkdir_p(path_join(golden, "_build")))
  ignore(host_mkdir_p(path_join(golden, ".mooncakes")))
  ignore(host_write_file_strict(path_join(path_join(golden, "_build"), "artifact.txt"), "golden-build-ok\n"))
  ignore(host_write_file_strict(path_join(path_join(golden, ".mooncakes"), "deps.txt"), "golden-mooncakes-ok\n"))

  let mgr = WorktreeCellsManager::new(root)
  ignore(mgr.init_hub(default_lease_ms=600_000L).unwrap())
  let base = seed_hub_files(mgr, [("lib.mbt", "pub fn ok() -> Int { 1 }\n")]).unwrap()

  let rc = run_cli([
    "cells_ctl", "--root", root, "create-batch",
    "--base", base,
    "--prefix", "batch-df-",
    "--count", "2",
    "--lease-ms", "45000",
    "--golden-build", golden,
  ])
  assert_eq(rc, 0)

  let rows = mgr.db.list_cells().unwrap()
  assert_eq(rows.length(), 2)
  for row in rows {
    let ttl = row.lease_expires_ms - row.created_ms
    assert_true(ttl >= 40_000L && ttl <= 50_000L)
    assert_true(path_is_file(path_join(path_join(row.path, "_build"), "artifact.txt")))
    assert_true(path_is_file(path_join(path_join(row.path, ".mooncakes"), "deps.txt")))
  }

  cleanup()
}

///|
test "dogfood_f2_land_batch_preserves_failure_receipts_on_bisection" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-df2-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [
    ("good.mbt", "pub fn g() -> Int { 0 }\n"),
    ("bad.mbt", "pub fn b() -> Int { 0 }\n"),
  ]).unwrap()

  let c_good = mgr.create_cell(task="df2-good", base=Some(base)).unwrap()
  let c_bad = mgr.create_cell(task="df2-bad", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr, c_good, "good.mbt", "pub fn g() -> Int { 42 }\n", "good").unwrap())
  ignore(cell_commit_file(mgr, c_bad, "bad.mbt", "// FAIL_VALIDATION_MARKER\n", "bad").unwrap())
  ignore(mgr.supervisor_publish(c_good.cell).unwrap())
  ignore(mgr.supervisor_publish(c_bad.cell).unwrap())

  let bres = mgr.converge_batch(
    [c_good.cell, c_bad.cell],
    validator_cmd=[
      "bash", "-c",
      "if grep -q FAIL_VALIDATION_MARKER bad.mbt 2>/dev/null; then echo 'DIAGNOSTIC_BROKEN_SYNTAX' >&2; exit 42; fi",
    ],
  ).unwrap()

  assert_eq(bres.landed, [c_good.cell])
  assert_eq(bres.validation_failed, [c_bad.cell])
  // `receipts` stays backward-compatible (passed receipts only)
  assert_eq(bres.receipts.length(), 1)
  assert_true(bres.receipts[0].passed)
  // `failure_receipts` preserves the passed=false HostValidationReceipt with diagnostic output
  assert_eq(bres.failure_receipts.length(), 1)
  let fr = bres.failure_receipts[0]
  assert_true(!fr.passed)
  assert_eq(fr.returncode, 42)
  assert_eq(fr.member_cells, [c_bad.cell])
  assert_eq(fr.commit_oid.length(), 40)
  assert_eq(fr.tree_oid.length(), 40)
  assert_true(str_index_of(fr.output, "DIAGNOSTIC_BROKEN_SYNTAX") >= 0)

  let bjson = bres.to_json()
  assert_true(str_index_of(bjson, "\"failure_receipts\":[{") >= 0)
  assert_true(str_index_of(bjson, "DIAGNOSTIC_BROKEN_SYNTAX") >= 0)
  assert_true(str_index_of(bjson, "\"returncode\":42") >= 0)

  cleanup()
}

///|
test "dogfood_f3_sandbox_auto_binds_moon_home_and_prepends_path" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-df3-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  let prev_moon_home = host_getenv("MOON_HOME")
  fn restore_env() -> Unit {
    match prev_moon_home {
      Some(v) => host_setenv("MOON_HOME", v)
      None => host_unsetenv("MOON_HOME")
    }
  }
  fn cleanup() -> Unit {
    restore_env()
    ignore(host_rm_rf(lab))
  }
  let root = path_join(lab, "hub-root")
  let mgr = WorktreeCellsManager::new(root)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [("lib.mbt", "pub fn m() -> Int { 1 }\n")]).unwrap()
  let c1 = mgr.create_cell(task="df3-moon-path", base=Some(base)).unwrap()

  // 1. Custom MOON_HOME env var is auto-bound RO and prepended to PATH in BOTH cell & validation sandboxes
  let fake_mh = path_join(lab, "custom-moon")
  ignore(host_mkdir_p(path_join(fake_mh, "bin")))
  host_setenv("MOON_HOME", fake_mh)
  let cell_argv_env = mgr.build_sandbox_argv(c1.cell, c1.path, ["moon", "version"])
  assert_true(cell_argv_env.contains(fake_mh))
  assert_true(cell_argv_env.contains("MOON_HOME"))
  assert_true(cell_argv_env.contains(fake_mh + "/bin:/usr/bin:/bin"))
  assert_true(@cells.verify_sandbox_argv_hermetic(cell_argv_env) is Ok(_))

  let val_argv_env = mgr.build_validation_sandbox_argv(
    path_join(mgr.validation_root, "slot-0"),
    "val-df3-env",
    ["moon", "version"],
  )
  assert_true(val_argv_env.contains(fake_mh))
  assert_true(val_argv_env.contains("MOON_HOME"))
  assert_true(val_argv_env.contains(fake_mh + "/bin:/usr/bin:/bin"))
  assert_true(@cells.verify_sandbox_argv_hermetic(val_argv_env) is Ok(_))

  // 2. With MOON_HOME unset, host $HOME/.moon/bin is auto-detected & works live in both sandboxes!
  host_unsetenv("MOON_HOME")
  let default_mh = path_norm(path_join(home_dir(), ".moon"))
  if path_is_dir(path_join(default_mh, "bin")) {
    let cell_argv_def = mgr.build_sandbox_argv(c1.cell, c1.path, ["moon", "version"])
    assert_true(cell_argv_def.contains(default_mh + "/bin:/usr/bin:/bin"))
    let val_argv_def = mgr.build_validation_sandbox_argv(
      path_join(mgr.validation_root, "slot-0"),
      "val-df3-def",
      ["moon", "version"],
    )
    assert_true(val_argv_def.contains(default_mh + "/bin:/usr/bin:/bin"))

    // Live cell sandbox execution finds `moon` on PATH without manual export
    let run_res = mgr.run_supervised_cell(
      c1.cell,
      ["bash", "-c", "echo PATH=$PATH; command -v moon >/dev/null && moon version >/dev/null && echo 'pub fn m() -> Int { 2 }' > lib.mbt && git add lib.mbt && git commit -qm 'moon-ok'"],
      auto_submit=true,
    ).unwrap()
    assert_eq(run_res.returncode, 0)
    assert_true(str_index_of(run_res.stdout, default_mh + "/bin:") >= 0)

    // Live validation sandbox finds `moon` on PATH without manual export
    let lres = mgr.land_candidate(
      c1.cell,
      validator_cmd=["bash", "-c", "command -v moon >/dev/null && moon version >/dev/null"],
    ).unwrap()
    assert_eq(lres.status, "landed")
  }

  cleanup()
}

///|
test "dogfood_f4_init_hub_seeds_author_identity_into_hub_config" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-df4-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }

  // 1. Explicit --author-name and --author-email on CLI init-hub
  let root_explicit = path_join(lab, "explicit")
  let rc = run_cli([
    "cells_ctl", "--root", root_explicit, "init-hub",
    "--author-name", "Selune Builder",
    "--author-email", "builder@selune.local",
  ])
  assert_eq(rc, 0)
  let mgr_exp = WorktreeCellsManager::new(root_explicit)
  let got_name = str_trim(run_cmd(["git", "-C", mgr_exp.hub_path, "config", "--local", "--get", "user.name"]).stdout)
  let got_email = str_trim(run_cmd(["git", "-C", mgr_exp.hub_path, "config", "--local", "--get", "user.email"]).stdout)
  assert_eq(got_name, "Selune Builder")
  assert_eq(got_email, "builder@selune.local")

  // Commit in a cell worktree with empty HOME (no global .gitconfig) succeeds and inherits hub.git/config identity!
  let base = seed_hub_files(mgr_exp, [("lib.mbt", "pub fn id() -> Int { 1 }\n")]).unwrap()
  let c1 = mgr_exp.create_cell(task="df4-author", base=Some(base)).unwrap()
  let empty_home = path_join(lab, "empty-home")
  ignore(host_mkdir_p(empty_home))
  ignore(host_write_file_strict(path_join(c1.path, "lib.mbt"), "pub fn id() -> Int { 2 }\n"))
  let c1_env = mgr_exp.cell_object_env(c1.path)
  c1_env.push(("HOME", empty_home))
  let add_r = run_cmd_checked(
    ["git", "-C", c1.path, "add", "lib.mbt"],
    env=c1_env,
  )
  assert_true(add_r is Ok(_))
  let cmt_r = run_cmd_checked(
    ["git", "-C", c1.path, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "no-env-author"],
    env=c1_env,
  )
  assert_true(cmt_r is Ok(_))
  let fmt = str_trim(run_cmd(["git", "-C", c1.path, "log", "-1", "--format=%an<%ae>"], env=c1_env).stdout)
  assert_eq(fmt, "Selune Builder<builder@selune.local>")

  // 2. Default init-hub falls back to current `git config --global user.name/user.email` when present
  let root_def = path_join(lab, "default")
  let mgr_def = WorktreeCellsManager::new(root_def)
  ignore(mgr_def.init_hub().unwrap())
  let global_name_r = run_cmd(["git", "config", "--global", "--get", "user.name"])
  let global_email_r = run_cmd(["git", "config", "--global", "--get", "user.email"])
  if global_name_r.returncode == 0 && str_trim(global_name_r.stdout).length() > 0 {
    let hub_name = str_trim(run_cmd(["git", "-C", mgr_def.hub_path, "config", "--local", "--get", "user.name"]).stdout)
    assert_eq(hub_name, str_trim(global_name_r.stdout))
  }
  if global_email_r.returncode == 0 && str_trim(global_email_r.stdout).length() > 0 {
    let hub_email = str_trim(run_cmd(["git", "-C", mgr_def.hub_path, "config", "--local", "--get", "user.email"]).stdout)
    assert_eq(hub_email, str_trim(global_email_r.stdout))
  }

  cleanup()
}

///|
test "dogfood_f5_allow_mbti_theirs_resolves_mbti_only_conflicts_and_rejects_source_conflicts" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-df5-") {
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
    ("pkg.generated.mbti", "// Generated\npub fn base() -> Int\n"),
    ("sub/pkg.generated.mbti", "// Generated\npub fn sbase() -> Int\n"),
  ]).unwrap()

  // 1. Default (allow_mbti_theirs=false): conflicting pkg.generated.mbti still reports conflict
  let c1 = mgr.create_cell(task="df5-strict-1", base=Some(base)).unwrap()
  let c2 = mgr.create_cell(task="df5-strict-2", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr, c1, "pkg.generated.mbti", "// Generated\npub fn a() -> Int\npub fn base() -> Int\n", "c1-mbti").unwrap())
  ignore(cell_commit_file(mgr, c2, "pkg.generated.mbti", "// Generated\npub fn b() -> Int\npub fn base() -> Int\n", "c2-mbti").unwrap())
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  ignore(mgr.supervisor_publish(c2.cell).unwrap())

  let strict_res = mgr.converge_batch([c1.cell, c2.cell], validator_cmd=["true"]).unwrap()
  assert_eq(strict_res.landed, [c1.cell])
  assert_eq(strict_res.conflicts, [c2.cell])

  // 2. With --allow-mbti-theirs via CLI land-batch: disjoint .mbt + conflicting root & nested .mbti BOTH land!
  let base2 = mgr.head_oid().unwrap()
  let c3 = mgr.create_cell(task="df5-theirs-1", base=Some(base2)).unwrap()
  let c4 = mgr.create_cell(task="df5-theirs-2", base=Some(base2)).unwrap()
  ignore(host_write_file_strict(path_join(c3.path, "a.mbt"), "pub fn a() -> Int { 101 }\n"))
  ignore(host_write_file_strict(path_join(c3.path, "pkg.generated.mbti"), "// Generated\npub fn c3() -> Int\npub fn base() -> Int\n"))
  ignore(host_write_file_strict(path_join(c3.path, "sub/pkg.generated.mbti"), "// Generated\npub fn sc3() -> Int\npub fn sbase() -> Int\n"))
  let c3_env = mgr.cell_object_env(c3.path)
  ignore(run_cmd_checked(["git", "-C", c3.path, "add", "."], env=c3_env).unwrap())
  ignore(run_cmd_checked(["git", "-C", c3.path, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "c3"], env=c3_env).unwrap())

  ignore(host_write_file_strict(path_join(c4.path, "b.mbt"), "pub fn b() -> Int { 202 }\n"))
  ignore(host_write_file_strict(path_join(c4.path, "pkg.generated.mbti"), "// Generated\npub fn c4() -> Int\npub fn base() -> Int\n"))
  ignore(host_write_file_strict(path_join(c4.path, "sub/pkg.generated.mbti"), "// Generated\npub fn sc4() -> Int\npub fn sbase() -> Int\n"))
  let c4_env = mgr.cell_object_env(c4.path)
  ignore(run_cmd_checked(["git", "-C", c4.path, "add", "."], env=c4_env).unwrap())
  ignore(run_cmd_checked(["git", "-C", c4.path, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "c4"], env=c4_env).unwrap())

  ignore(mgr.supervisor_publish(c3.cell).unwrap())
  ignore(mgr.supervisor_publish(c4.cell).unwrap())

  let rc = run_cli([
    "cells_ctl", "--root", lab, "land-batch",
    "--allow-mbti-theirs",
    "--cells", c3.cell + "," + c4.cell,
    "--validator", "true",
  ])
  assert_eq(rc, 0)
  let main_a = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:a.mbt"]).stdout
  let main_b = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:b.mbt"]).stdout
  let main_mbti = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:pkg.generated.mbti"]).stdout
  let main_sub_mbti = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:sub/pkg.generated.mbti"]).stdout
  assert_true(str_index_of(main_a, "101") >= 0)
  assert_true(str_index_of(main_b, "202") >= 0)
  assert_true(str_index_of(main_mbti, "<<<<<<<") < 0 && str_index_of(main_mbti, "pub fn c4()") >= 0)
  assert_true(str_index_of(main_sub_mbti, "<<<<<<<") < 0 && str_index_of(main_sub_mbti, "pub fn sc4()") >= 0)

  // 3. Safety check: a conflict touching BOTH a.mbt AND pkg.generated.mbti is NEVER auto-resolved!
  let c5 = mgr.create_cell(task="df5-real-conflict", base=Some(base2)).unwrap()
  ignore(host_write_file_strict(path_join(c5.path, "a.mbt"), "pub fn a() -> Int { 999 }\n"))
  ignore(host_write_file_strict(path_join(c5.path, "pkg.generated.mbti"), "// Generated\npub fn c5() -> Int\n"))
  let c5_env = mgr.cell_object_env(c5.path)
  ignore(run_cmd_checked(["git", "-C", c5.path, "add", "."], env=c5_env).unwrap())
  ignore(run_cmd_checked(["git", "-C", c5.path, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "c5-conflict"], env=c5_env).unwrap())
  ignore(mgr.supervisor_publish(c5.cell).unwrap())

  let lres = mgr.land_candidate(
    c5.cell,
    validator_cmd=["true"],
    allow_mbti_theirs=true,
  ).unwrap()
  assert_eq(lres.status, "conflict")

  cleanup()
}

///|
test "cp1_cas_resubmit_idempotent_fix_land_batch_and_fail_closed" {
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-cp1-resubmit-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [("status.txt", "INIT\n")]).unwrap()

  // 1. Create cell, commit initial failing version, submit via CLI
  let c1 = mgr.create_cell(task="cp1-fix-loop", base=Some(base)).unwrap()
  let oid1 = cell_commit_file(mgr, c1, "status.txt", "BROKEN\n", "initial-broken").unwrap()
  assert_eq(run_cli(["cells_ctl", "--root", lab, "submit", "--cell", c1.cell]), 0)

  let sub1 = mgr.db.get_cell(c1.cell).unwrap().unwrap()
  assert_eq(sub1.state, "submitted")
  assert_eq(sub1.candidate, Some(oid1))
  let ref1 = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "refs/candidates/" + c1.cell]).stdout)
  assert_eq(ref1, oid1)

  // 2. Double-submit on unchanged HEAD is idempotent (same candidate OID & unchanged version)
  let sub_idem = mgr.supervisor_publish(c1.cell).unwrap()
  assert_eq(sub_idem.candidate, Some(oid1))
  assert_eq(sub_idem.version, sub1.version)
  assert_eq(run_cli(["cells_ctl", "--root", lab, "submit", "--cell", c1.cell]), 0)
  let sub_idem2 = mgr.db.get_cell(c1.cell).unwrap().unwrap()
  assert_eq(sub_idem2.candidate, Some(oid1))
  assert_eq(sub_idem2.version, sub1.version)

  // 3. First land-batch fails validation (validator requires "FIXED")
  let bad_batch = mgr.converge_batch([c1.cell], validator_cmd=["grep", "-q", "FIXED", "status.txt"]).unwrap()
  assert_eq(bad_batch.landed, [])
  assert_eq(bad_batch.validation_failed, [c1.cell])
  let qe_failed = mgr.db.get_queue_entry(c1.cell).unwrap().unwrap()
  assert_eq(qe_failed.status, "validation_failed")

  // 4. Commit fix in the already-submitted cell and re-run submit -> atomic CAS advance!
  let oid2 = cell_commit_file(mgr, c1, "status.txt", "FIXED\n", "apply-fix").unwrap()
  assert_true(oid2 != oid1)
  let sub2 = mgr.supervisor_publish(c1.cell).unwrap()
  assert_eq(sub2.state, "submitted")
  assert_eq(sub2.candidate, Some(oid2))
  assert_eq(sub2.version, sub1.version + 1L)
  let ref2 = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "refs/candidates/" + c1.cell]).stdout)
  assert_eq(ref2, oid2)
  let qe_resub = mgr.db.get_queue_entry(c1.cell).unwrap().unwrap()
  assert_eq(qe_resub.commit_oid, oid2)
  assert_eq(qe_resub.status, "pending")

  // A stale validation and publication for oid1 must not affect oid2.
  assert_true(mgr.db.set_queue_status(c1.cell, "validation_failed", oid1) is Err(_))
  assert_true(mgr.db.set_queue_status(c1.cell, "conflict", oid1) is Err(_))
  assert_true(mgr.db.set_queue_status(c1.cell, "landed", oid1) is Err(_))
  assert_true(publish_frozen_batch(mgr.hub_path, base, oid1, [(c1.cell, oid1)]).returncode != 0)
  assert_eq(mgr.head_oid().unwrap(), base)
  assert_eq(mgr.head_oid(git_ref="refs/candidates/" + c1.cell).unwrap(), oid2)
  assert_eq(mgr.db.get_queue_entry(c1.cell).unwrap().unwrap().status, "pending")

  // 5. Re-submitted fix lands cleanly via CLI `land-batch`!
  let land_rc = run_cli([
    "cells_ctl", "--root", lab, "land-batch",
    "--cells", c1.cell,
    "--timeout-ms", "30000",
    "--tasks-max", "512",
    "--validator", "grep", "-q", "FIXED", "status.txt",
  ])
  assert_eq(land_rc, 0)
  let main_status = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/heads/main:status.txt"]).stdout
  assert_eq(main_status, "FIXED\n")
  let qe_landed = mgr.db.get_queue_entry(c1.cell).unwrap().unwrap()
  assert_eq(qe_landed.status, "landed")

  // Simulate interruption on both sides of the journal phase update.
  let landed_tip = mgr.head_oid().unwrap()
  for phase in ["cas_pending", "git_landed"] {
    let conn = mgr.db.connect().unwrap()
    conn.exec("UPDATE queue_entries SET status='pending' WHERE cell='" + c1.cell + "'").unwrap()
    conn.close()
    mgr.db.record_journal(op_id="land-" + str_prefix(landed_tip, 12), op_type="land", cell=c1.cell, phase~).unwrap()
    let restarted = WorktreeCellsManager::new(lab)
    restarted.recover_landed_queue().unwrap()
    restarted.recover_landed_queue().unwrap()
    assert_eq(restarted.db.get_queue_entry(c1.cell).unwrap().unwrap().status, "landed")
    assert_eq(restarted.head_oid().unwrap(), landed_tip)
    assert_true(restarted.db.set_queue_status(c1.cell, "conflict", oid2) is Err(_))
  }

  // 6. Re-submitting an already-landed cell MUST fail closed with InvalidTransition!
  assert_true(mgr.supervisor_publish(c1.cell) is Err(InvalidTransition(_)))
  ignore(cell_commit_file(mgr, c1, "status.txt", "POST_LAND\n", "post-land").unwrap())
  assert_true(mgr.supervisor_publish(c1.cell) is Err(InvalidTransition(_)))

  // 7. Reclaim c1, then verify re-submitting a reclaimed cell STILL fails closed with InvalidTransition!
  ignore(mgr.reclaim_cell(c1.cell, reason="post_land_gc").unwrap())
  let rec_reclaimed = mgr.db.get_cell(c1.cell).unwrap().unwrap()
  assert_eq(rec_reclaimed.state, "reclaimed")
  assert_true(mgr.supervisor_publish(c1.cell) is Err(InvalidTransition(_)))

  // 8. Re-submitting a submitted cell with an expired lease MUST fail closed with LeaseExpired!
  let c_exp = mgr.create_cell(task="cp1-expired-resubmit", base=Some(base), lease_ms=Some(1000L)).unwrap()
  ignore(cell_commit_file(mgr, c_exp, "exp.txt", "v1\n", "exp-v1").unwrap())
  ignore(mgr.supervisor_publish(c_exp.cell).unwrap())
  // Implicit created -> running refreshes lease to default_lease_ms (600_000ms), so advance past it!
  ignore(mgr.db.advance_clock_ms(605_000L).unwrap())
  assert_true(mgr.supervisor_publish(c_exp.cell) is Err(LeaseExpired(_)))
  ignore(cell_commit_file(mgr, c_exp, "exp.txt", "v2\n", "exp-v2").unwrap())
  assert_true(mgr.supervisor_publish(c_exp.cell) is Err(LeaseExpired(_)))

  // 9. CAS safety: if candidate ref drifted out-of-band, re-submit MUST NOT force-overwrite!
  let c_cas = mgr.create_cell(task="cp1-cas-drift", base=Some(base), lease_ms=Some(600_000L)).unwrap()
  let cas_oid1 = cell_commit_file(mgr, c_cas, "cas.txt", "v1\n", "cas-v1").unwrap()
  ignore(mgr.supervisor_publish(c_cas.cell).unwrap())
  let cas_oid2 = cell_commit_file(mgr, c_cas, "cas.txt", "v2\n", "cas-v2").unwrap()
  // Simulate external ref drift (point candidate ref at base instead of cas_oid1)
  ignore(
    run_cmd_checked(
      ["git", "-C", mgr.hub_path, "update-ref", "refs/candidates/" + c_cas.cell, base, cas_oid1],
      env=[("CELL_ROLE", "supervisor")],
    ).unwrap(),
  )
  assert_true(mgr.supervisor_publish(c_cas.cell) is Err(SubprocessFailed(_)))
  // Verify drifted ref was NOT force-overwritten to cas_oid2
  let ref_after = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "refs/candidates/" + c_cas.cell]).stdout)
  assert_eq(ref_after, base)
  assert_true(ref_after != cas_oid2)

  cleanup()
}

///|
test "cp1_timeout_ms_and_tasks_max_cli_parsing_argv_and_enforcement" {
  // 1. Default values preserved when flags omitted
  let l_def = parse_land_args(["--cell", "c-1", "--validator", "true"]).unwrap()
  assert_eq(l_def.timeout_ms, 120_000)
  assert_eq(l_def.tasks_max, 256)

  let lb_def = parse_land_batch_args(["--cells", "c-1,c-2", "--validator", "true"]).unwrap()
  assert_eq(lb_def.timeout_ms, 120_000)
  assert_eq(lb_def.tasks_max, 256)

  let r_def = parse_run_args(["--cell", "c-1", "--", "true"]).unwrap()
  assert_eq(r_def.timeout_ms, 120_000)
  assert_eq(r_def.tasks_max, 256)

  // 2. Explicit valid values (both space-separated and = forms)
  let l_ok = parse_land_args([
    "--cell", "c-1", "--timeout-ms", "300000", "--tasks-max", "512", "--validator", "moon", "test",
  ]).unwrap()
  assert_eq(l_ok.timeout_ms, 300_000)
  assert_eq(l_ok.tasks_max, 512)
  assert_eq(l_ok.validator, ["moon", "test"])

  let lb_ok = parse_land_batch_args([
    "--cells", "c-1,c-2", "--timeout-ms=1800000", "--tasks-max=2048", "--validator", "echo", "--timeout-ms", "1",
  ]).unwrap()
  assert_eq(lb_ok.timeout_ms, 1_800_000)
  assert_eq(lb_ok.tasks_max, 2048)
  assert_eq(lb_ok.validator, ["echo", "--timeout-ms", "1"])

  let r_ok = parse_run_args([
    "--cell", "c-1", "--timeout-ms", "1000", "--tasks-max", "64", "--", "echo", "--tasks-max", "99999",
  ]).unwrap()
  assert_eq(r_ok.timeout_ms, 1_000)
  assert_eq(r_ok.tasks_max, 64)
  assert_eq(r_ok.inner, ["echo", "--tasks-max", "99999"])

  // 3. Invalid / out-of-range / missing values rejected with UsageError on land, land-batch, and run
  assert_true(parse_land_args(["--cell", "c-1", "--timeout-ms", "0", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--timeout-ms", "999", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--timeout-ms", "1800001", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--timeout-ms", "abc", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--timeout-ms"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--tasks-max", "63", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--tasks-max", "2049", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--tasks-max", "-10", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_args(["--cell", "c-1", "--tasks-max"]) is Err(UsageError(_)))

  assert_true(parse_land_batch_args(["--cells", "c-1", "--timeout-ms", "500", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_batch_args(["--cells", "c-1", "--timeout-ms=nope", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_batch_args(["--cells", "c-1", "--tasks-max", "32", "--validator", "true"]) is Err(UsageError(_)))
  assert_true(parse_land_batch_args(["--cells", "c-1", "--tasks-max=4096", "--validator", "true"]) is Err(UsageError(_)))

  assert_true(parse_run_args(["--cell", "c-1", "--timeout-ms", "50", "--", "true"]) is Err(UsageError(_)))
  assert_true(parse_run_args(["--cell", "c-1", "--tasks-max", "16", "--", "true"]) is Err(UsageError(_)))

  // 4. Verify systemd-run argv wiring, CLI exit code 2 on UsageError, and real timeout enforcement
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-cp1-limits-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let mgr = WorktreeCellsManager::new(lab)
  ignore(mgr.init_hub().unwrap())
  let base = seed_hub_files(mgr, [("x.txt", "0\n")]).unwrap()

  let val_argv = mgr.build_validation_sandbox_argv(
    path_join(mgr.validation_root, "slot-0"),
    "val-cp1-tasks",
    ["true"],
    tasks_max=512,
  )
  assert_true(val_argv.contains("TasksMax=512"))
  assert_true(@cells.verify_sandbox_argv_hermetic(val_argv) is Ok(_))

  let run_argv = mgr.build_sandbox_argv(
    "c-cp1-tasks",
    path_join(mgr.cells_root, "c-cp1-tasks"),
    ["true"],
    tasks_max=1024,
  )
  assert_true(run_argv.contains("TasksMax=1024"))
  assert_true(@cells.verify_sandbox_argv_hermetic(run_argv) is Ok(_))

  // CLI UsageError returns exit code 2
  assert_eq(
    run_cli(["cells_ctl", "--root", lab, "land", "--cell", "c-1", "--timeout-ms", "100", "--validator", "true"]),
    2,
  )
  assert_eq(
    run_cli(["cells_ctl", "--root", lab, "land-batch", "--cells", "c-1", "--tasks-max", "9999", "--validator", "true"]),
    2,
  )
  assert_eq(
    run_cli(["cells_ctl", "--root", lab, "run", "--cell", "c-1", "--tasks-max", "10", "--", "true"]),
    2,
  )

  // Real validator timeout enforcement + valid custom timeout/tasks-max landing
  let c1 = mgr.create_cell(task="cp1-timeout-check", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr, c1, "x.txt", "1\n", "x1").unwrap())
  ignore(mgr.supervisor_publish(c1.cell).unwrap())

  // Manager rejects out-of-range values with UsageError
  assert_true(mgr.land_candidate(c1.cell, validator_cmd=["true"], timeout_ms=500) is Err(UsageError(_)))
  assert_true(mgr.converge_batch([c1.cell], validator_cmd=["true"], tasks_max=16) is Err(UsageError(_)))

  // 1000ms timeout kills a 5s validator cleanly
  let timed = mgr.land_candidate(c1.cell, validator_cmd=["sleep", "5"], timeout_ms=1000, tasks_max=512).unwrap()
  assert_eq(timed.status, "validation_failed")
  assert_true(timed.receipt.unwrap().timed_out)

  // Now land cleanly via CLI `land` with explicit --timeout-ms and --tasks-max
  assert_eq(
    run_cli([
      "cells_ctl", "--root", lab, "land",
      "--cell", c1.cell,
      "--timeout-ms", "30000",
      "--tasks-max", "512",
      "--validator", "true",
    ]),
    0,
  )

  cleanup()
}

///|
test "cp1_subcommand_help_flag_exits_zero_without_root" {
  // `<subcommand> --help` and `-h` print usage and exit 0 cleanly without requiring --root
  assert_eq(run_cli(["cells_ctl", "--help"]), 0)
  assert_eq(run_cli(["cells_ctl", "-h"]), 0)
  assert_eq(run_cli(["cells_ctl", "land-batch", "--help"]), 0)
  assert_eq(run_cli(["cells_ctl", "land-batch", "-h"]), 0)
  assert_eq(run_cli(["cells_ctl", "land", "--help"]), 0)
  assert_eq(run_cli(["cells_ctl", "land", "-h"]), 0)
  assert_eq(run_cli(["cells_ctl", "submit", "--help"]), 0)
  assert_eq(run_cli(["cells_ctl", "run", "--help"]), 0)
  assert_eq(run_cli(["cells_ctl", "init-hub", "-h"]), 0)
  assert_eq(run_cli(["cells_ctl", "verify-gates", "--help"]), 0)

  // Help flags after `--validator` or `--` belong to the inner command, not cells_ctl
  assert_false(has_help_flag("land-batch", ["--cells", "c-1", "--validator", "echo", "--help"]))
  assert_false(has_help_flag("land", ["--cell", "c-1", "--validator", "echo", "-h"]))
  assert_false(has_help_flag("run", ["--cell", "c-1", "--", "echo", "--help"]))
  assert_false(has_help_flag("run", ["--cell", "c-1", "echo", "--help"]))
  assert_true(has_help_flag("run", ["--cell", "c-1", "--help"]))
  assert_true(has_help_flag("land-batch", ["--cells", "c-1", "--help"]))

  // Usage text documents both new flags on run, land, and land-batch
  let u = usage_text()
  assert_true(str_index_of(u, "--timeout-ms N") >= 0)
  assert_true(str_index_of(u, "--tasks-max N") >= 0)
  assert_true(str_index_of(u, "--elan-home DIR") >= 0)
  assert_true(str_index_of(u, "--ro-bind PATH") >= 0)
}

///|
test "v071_cli_ro_bind_elan_home_and_no_submit_keeps_running_on_nonzero_exit" {
  // 1. CLI parsing for repeatable --ro-bind and --elan-home on run, land, land-batch
  let r_args = parse_run_args([
    "--cell", "c-1", "--no-submit",
    "--ro-bind", "/opt/a", "--ro-bind=/opt/b",
    "--elan-home", "/opt/elan",
    "--", "true",
  ]).unwrap()
  assert_eq(r_args.elan_home, Some("/opt/elan"))
  assert_eq(r_args.ro_binds, ["/opt/a", "/opt/b"])

  let l_args = parse_land_args([
    "--cell", "c-1",
    "--ro-bind", "/opt/a", "--elan-home=/opt/elan",
    "--validator", "true",
  ]).unwrap()
  assert_eq(l_args.elan_home, Some("/opt/elan"))
  assert_eq(l_args.ro_binds, ["/opt/a"])

  let lb_args = parse_land_batch_args([
    "--cells", "c-1,c-2",
    "--ro-bind=/opt/a", "--elan-home", "/opt/elan",
    "--validator", "true",
  ]).unwrap()
  assert_eq(lb_args.elan_home, Some("/opt/elan"))
  assert_eq(lb_args.ro_binds, ["/opt/a"])

  // 2. Live sandbox: --ro-bind external dir (read succeeds, write denied), --elan-home,
  //    and --no-submit keeps cell `running` across a non-zero exit so caller can iterate!
  let lab = match host_mkdtemp(choose_scratch_parent(), "cells-v071-") {
    Ok(d) => d
    Err(e) => fail("mkdtemp failed: " + e.tag() + ": " + e.message())
  }
  fn cleanup() -> Unit {
    ignore(host_rm_rf(lab))
  }
  let root = path_join(lab, "hub-root")
  let ext_ro = path_join(lab, "external-corpus")
  let fake_elan = path_join(lab, "fake-elan")
  ignore(host_mkdir_p(ext_ro))
  ignore(host_mkdir_p(path_join(fake_elan, "bin")))
  ignore(host_write_file_strict(path_join(ext_ro, "data.txt"), "corpus-ok\n"))
  ignore(host_write_file_strict(path_join(fake_elan, "bin/fake-lean"), "#!/usr/bin/env bash\necho LEAN_OK:$ELAN_HOME\n", mode=0o755))

  let mgr = WorktreeCellsManager::new(root)
  ignore(mgr.init_hub(author_name=Some("Selune Test"), author_email=Some("test@selune.local")).unwrap())
  let base = seed_hub_files(mgr, [("lib.txt", "v1\n")]).unwrap()
  let c1 = mgr.create_cell(task="v071-ro-iter", base=Some(base)).unwrap()
  let c2 = mgr.create_cell(task="v071-sibling", base=Some(base)).unwrap()

  // Symlink escape attempts targeting hub.git and sibling cell MUST be rejected on resolved realpath
  let sym_hub = path_join(lab, "sym-to-hub")
  let sym_sib = path_join(lab, "sym-to-sib")
  let sym_home = path_join(lab, "sym-to-home")
  ignore(run_cmd(["ln", "-s", mgr.hub_path, sym_hub]))
  ignore(run_cmd(["ln", "-s", c2.path, sym_sib]))
  ignore(run_cmd(["ln", "-s", home_dir(), sym_home]))

  // Reject forbidden / nonexistent / overlapping / symlink-escape ro-bind paths before launch
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=["/nonexistent/path/xyz"]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[c1.path]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[c2.path]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[root]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[lab]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[sym_hub]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[sym_sib]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=[sym_home]) is Err(_),
  )
  assert_true(
    mgr.run_supervised_cell(c1.cell, ["true"], auto_submit=false, extra_ro_binds=["/home"]) is Err(_),
  )

  // Non-zero exit under --no-submit MUST keep cell `running`, NOT `abandoned`
  let fail_res = mgr.run_supervised_cell(
    c1.cell,
    ["bash", "-c", "exit 7"],
    auto_submit=false,
    extra_ro_binds=[ext_ro],
    elan_home=Some(fake_elan),
  ).unwrap()
  assert_eq(fail_res.returncode, 7)
  assert_eq(fail_res.state, "running")
  assert_eq(fail_res.reason, Some("no_submit_exit_7"))

  // Follow-up command in the SAME cell succeeds, reads RO corpus, refuses RO write, finds fake-lean
  let probe =
    "DATA=$(cat \"" + path_join(ext_ro, "data.txt") + "\")\n" +
    "if touch \"" + path_join(ext_ro, "tamper.txt") + "\" 2>/dev/null; then echo RO_W=0; else echo RO_W=1; fi\n" +
    "LEAN_OUT=$(fake-lean)\n" +
    "echo \"DATA=$DATA\"\n" +
    "echo \"LEAN_OUT=$LEAN_OUT\"\n" +
    "echo 'v2' > lib.txt && git add lib.txt && git commit -qm 'v2'\n"
  let ok_res = mgr.run_supervised_cell(
    c1.cell,
    ["bash", "-c", probe],
    auto_submit=false,
    extra_ro_binds=[ext_ro],
    elan_home=Some(fake_elan),
  ).unwrap()
  if ok_res.returncode != 0 {
    fail("ok_res rc=" + ok_res.returncode.to_string() + " state=" + ok_res.state + " reason=" + ok_res.reason.unwrap_or("") + " stdout=" + ok_res.stdout + " stderr=" + ok_res.stderr)
  }
  assert_eq(ok_res.returncode, 0)
  assert_eq(ok_res.state, "running")
  let kv = parse_kv_stdout(ok_res.stdout)
  assert_eq(kv.get("DATA"), Some("corpus-ok"))
  assert_eq(kv.get("RO_W"), Some("1"))
  assert_eq(kv.get("LEAN_OUT"), Some("LEAN_OK:" + fake_elan))

  // Submit and land with extra_ro_binds + elan_home in validation sandbox
  ignore(mgr.supervisor_publish(c1.cell).unwrap())
  let lres = mgr.land_candidate(
    c1.cell,
    validator_cmd=["bash", "-c", "test \"$(cat '" + path_join(ext_ro, "data.txt") + "')\" = 'corpus-ok' && fake-lean >/dev/null"],
    extra_ro_binds=[ext_ro],
    elan_home=Some(fake_elan),
  ).unwrap()
  assert_eq(lres.status, "landed")

  cleanup()
}
