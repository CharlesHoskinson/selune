///|
/// Complete Pure MoonBit Native Acceptance Gate Suite (ALL 15 Live Host Gates from
/// `verify_gates.py`) + ALL 5 Opus 01b GC Regression Tests (`W7.3`/`W5.2`, `W9.6`,
/// `W9.4`, `W7.2`, `W9.2`) + Dogfood #169/#170/#190/#193 Verification.

///|
fn gate_scratch_base() -> String {
  path_join(choose_scratch_parent(), "worktree-cells/gate-labs-" + ffi_getpid().to_string())
}

///|
fn gate_cow_lab() -> String {
  path_join(home_dir(), ".cache/worktree-cells-cow-lab-" + ffi_getpid().to_string())
}

///|
fn clean_gate_dir(path : String) -> Unit {
  let sp = choose_scratch_parent()
  if path.length() > 12 && (
      str_starts_with(path, "/mnt/ai-scratch/") ||
      str_starts_with(path, "/tmp/") ||
      (sp.length() > 1 && str_starts_with(path, sp + "/")) ||
      str_starts_with(path, path_join(home_dir(), ".cache/worktree-cells"))
    ) {
    if path_exists(path) {
      ignore(host_rm_rf(path))
    }
  }
}

///|
fn require_true(cond : Bool, msg : String) -> Result[Unit, HostError] {
  if cond { Ok(()) } else { Err(CellErr("ASSERTION FAILED: " + msg)) }
}

///|
fn seed_hub_files(mgr : WorktreeCellsManager, files : Array[(String, String)]) -> Result[String, HostError] {
  let seed_dir = path_join(mgr.root_dir, "_seed")
  ignore(host_mkdir_p(seed_dir))
  match run_cmd_checked(["git", "init", "-q", "-b", "main", seed_dir]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  for kv in files {
    let full = path_join(seed_dir, kv.0)
    ignore(host_mkdir_p(path_dirname(full)))
    ignore(host_write_file_strict(full, kv.1, mode=0o644))
  }
  let env = [
    ("GIT_AUTHOR_NAME", "seed"), ("GIT_AUTHOR_EMAIL", "seed@local"),
    ("GIT_COMMITTER_NAME", "seed"), ("GIT_COMMITTER_EMAIL", "seed@local"),
    ("CELL_ROLE", "queue"),
  ]
  match run_cmd_checked(["git", "-C", seed_dir, "add", "."], env~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", seed_dir, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "init"], env~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", seed_dir, "remote", "add", "origin", mgr.hub_path]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", seed_dir, "push", "-q", "origin", "main"], env~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ignore(host_rm_rf(seed_dir))
  mgr.head_oid()
}

///|
fn cell_commit_file(
  mgr : WorktreeCellsManager,
  rec : DbCellRow,
  rel : String,
  text : String,
  msg : String,
) -> Result[String, HostError] {
  let full = path_join(rec.path, rel)
  ignore(host_mkdir_p(path_dirname(full)))
  ignore(host_write_file_strict(full, text, mode=0o644))
  let env = mgr.cell_object_env(rec.path)
  env.push(("GIT_AUTHOR_NAME", "agent"))
  env.push(("GIT_AUTHOR_EMAIL", "a@local"))
  env.push(("GIT_COMMITTER_NAME", "agent"))
  env.push(("GIT_COMMITTER_EMAIL", "a@local"))
  match run_cmd_checked(["git", "-C", rec.path, "add", rel], env~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", rec.path, "-c", "core.hooksPath=/dev/null", "commit", "-qm", msg], env~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", rec.path, "rev-parse", "HEAD"], env~) {
    Ok(r) => Ok(str_trim(r.stdout))
    Err(e) => Err(e)
  }
}

///|
fn parse_kv_stdout(stdout : String) -> Map[String, String] {
  let m : Map[String, String] = Map([])
  for ln in str_split_lines(stdout) {
    let eq = str_index_of(ln, "=")
    if eq > 0 {
      m.set(str_slice(ln, 0, eq), str_slice(ln, eq + 1, ln.length()))
    }
  }
  m
}

///|
fn cgroup_pid_count(cell_id : String, unit_namespace : String) -> Int {
  match observe_cgroup(cell_id, unit_namespace~) {
    @cells.Populated(n) => n
    _ => 0
  }
}

///|
fn make_bytes(ch : Byte, count : Int) -> Bytes {
  Bytes::makei(count, fn(_) { ch })
}

///|
fn find_file_ge_4k(root : String, rel_prefix : String) -> String? {
  match host_listdir(root) {
    Err(_) => None
    Ok(entries) => {
      for name in entries {
        let full = path_join(root, name)
        let rel = if rel_prefix.length() > 0 { rel_prefix + "/" + name } else { name }
        match host_lstat(full) {
          Found(st) =>
            if st.kind == 1 && st.size >= 4096L {
              return Some(rel)
            } else if st.kind == 2 {
              match find_file_ge_4k(full, rel) {
                Some(f) => return Some(f)
                None => ()
              }
            }
          _ => ()
        }
      }
      None
    }
  }
}

// ============================================================================
// Appendix Verified Walk-Through (PDF pp.16-17)
// ============================================================================

///|
fn verify_appendix_walkthrough() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "appendix")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "fn a() {}\n\n\n\n\nfn b() {}\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let c1 = match mgr.create_cell(task="a1", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c2 = match mgr.create_cell(task="a2", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c3 = match mgr.create_cell(task="a3", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  ignore(match cell_commit_file(mgr, c1, "lib.mbt", "fn a() { 1 }\n\n\n\n\nfn b() {}\n", "c1") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  ignore(match cell_commit_file(mgr, c2, "lib.mbt", "fn a() {}\n\n\n\n\nfn b() { 2 }\n", "c2") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  let c3_oid = match cell_commit_file(mgr, c3, "lib.mbt", "fn a() { 3 }\n\n\n\n\nfn b() {}\n", "c3") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  for rec in [c1, c2, c3] {
    match mgr.supervisor_publish(rec.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  }
  let rm_try = run_cmd(["git", "-C", mgr.hub_path, "worktree", "remove", "--force", c1.path])
  match require_true(rm_try.returncode != 0 && (str_index_of(rm_try.stderr, "unlock") >= 0 || str_index_of(rm_try.stderr, "-f -f") >= 0), "locked worktree refused remove --force") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  match mgr.reclaim_cell(c1.cell, reason="appendix_reclaim_before_land") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  match require_true(!path_exists(c1.path), "c1 reclaimed dir removed") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let r1 = match mgr.land_candidate(c1.cell, validator_cmd=["true"]) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let r2 = match mgr.land_candidate(c2.cell, validator_cmd=["true"]) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let r3 = match mgr.land_candidate(c3.cell, validator_cmd=["true"]) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(r1.status == "landed" && r2.status == "landed" && r3.status == "conflict", "r1/r2 landed, r3 conflict") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let stale_try = run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", base, base], env=[("CELL_ROLE", "queue")])
  match require_true(stale_try.returncode != 0, "stale CAS refused") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let head_now = mgr.head_oid().unwrap_or(base)
  let cs = match mgr.create_cell(task="salvage-demo", base=Some(head_now)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let old_lib = host_read_text_full(path_join(cs.path, "lib.mbt")).unwrap_or("")
  ignore(host_write_file_strict(path_join(cs.path, "lib.mbt"), old_lib + "// scratch\n"))
  ignore(host_write_file_strict(path_join(cs.path, "untracked.txt"), "note\n"))
  let cs_ab = match mgr.db.transition(role="supervisor", cell_id=cs.cell, expected_version=cs.version, target_state="abandoned", reason="killed") {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let s_res = match mgr.reclaim_cell(cs_ab.cell, reason="appendix_salvage") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(s_res.salvage_ref == Some("refs/salvage/" + cs.cell), "salvage ref created") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let show_s = run_cmd(["git", "-C", mgr.hub_path, "show", "refs/salvage/" + cs.cell + ":untracked.txt"])
  match require_true(str_trim(show_s.stdout) == "note", "salvaged untracked.txt matches") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  ignore(run_cmd(["git", "-C", mgr.hub_path, "update-ref", "-d", "refs/candidates/" + c3.cell], env=[("CELL_ROLE", "collector")]))
  // No created/running cells remain (c2 & c3 are submitted, c1 & cs reclaimed), so prune_now succeeds!
  match mgr.run_hub_gc(prune_now=true) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let alive_chk = run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-t", c3_oid])
  match require_true(alive_chk.returncode == 0 && str_trim(alive_chk.stdout) == "commit", "c3 commit still reachable via locked worktree HEAD") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  match mgr.reclaim_cell(c3.cell, reason="appendix_reclaim_c3") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  match mgr.run_hub_gc(prune_now=true) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let gone_chk = run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-t", c3_oid])
  match require_true(gone_chk.returncode != 0, "c3 commit pruned after reclaim") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([("all_appendix_rows_verified", "true"), ("status", @cells.json_str("PASS"))]))
}

// ============================================================================
// Btrfs Copy-on-Write `_build/` + `.mooncakes/` Seeding Proof (on ~ btrfs)
// ============================================================================

///|
fn verify_btrfs_cow_seeding() -> Result[String, HostError] {
  let lab = gate_cow_lab()
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [
    ("moon.mod", "name = \"test/cow_demo\"\nversion = \"0.1.0\"\npreferred_target = \"wasm\"\n"),
    ("moon.pkg", ""),
    ("lib.mbt", "pub fn add(a : Int, b : Int) -> Int { a + b }\n"),
  ]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let golden = match mgr.create_cell(task="golden", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let t0 = ffi_mono_now_ms()
  match run_cmd_checked(["moon", "check"], cwd=golden.path) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let cold_ms = ffi_mono_now_ms() - t0

  // Also test Dogfood #169: `.mooncakes/` alongside `_build/` gets reflink-seeded too!
  let golden_mc = path_join(golden.path, ".mooncakes")
  ignore(host_mkdir_p(golden_mc))
  ignore(host_write_bytes_strict(path_join(golden_mc, "sentinel.bin"), make_bytes(b'M', 8192)))

  let golden_build = path_join(golden.path, "_build")
  let seeded = match mgr.create_cell(task="warm-cell", base=Some(base), golden_build_dir=Some(golden_build)) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let seeded_build = path_join(seeded.path, "_build")
  let seeded_mc_file = path_join(path_join(seeded.path, ".mooncakes"), "sentinel.bin")
  match require_true(path_is_file(seeded_mc_file), "Dogfood #169: .mooncakes seeded via reflink alongside _build") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let sample = find_file_ge_4k(golden_build, "")
  let mut shared_extents = false
  match (sample, host_which("filefrag")) {
    (Some(rel), Some(_)) => {
      let ff = run_cmd(["filefrag", "-v", path_join(golden_build, rel), path_join(seeded_build, rel)])
      shared_extents = str_index_of(ff.stdout, "shared") >= 0
    }
    _ => ()
  }
  match require_true(shared_extents, "Expected btrfs shared physical extents via filefrag") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let t1 = ffi_mono_now_ms()
  match run_cmd_checked(["moon", "check"], cwd=seeded.path) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let warm_ms = ffi_mono_now_ms() - t1

  clean_gate_dir(lab)
  Ok(json_obj([
    ("btrfs_shared_extents_verified", "true"),
    ("cold_check_ms", cold_ms.to_string()),
    ("mooncakes_cow_seeded", "true"),
    ("status", @cells.json_str("PASS")),
    ("warm_seeded_check_ms", warm_ms.to_string()),
  ]))
}

// ============================================================================
// Gate 1: 1,000 Concurrent Detached Locked Cells (16 Parallel OS Processes!)
// ============================================================================

///|
fn verify_gate_1(count? : Int = 1000) -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate1")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(max_cells=count + 100) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn v() -> Int { 42 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }

  let exe = host_self_exe()
  if exe.length() == 0 {
    clean_gate_dir(lab)
    return Err(CellErr("cannot resolve /proc/self/exe for parallel Gate 1 workers"))
  }

  let t0 = ffi_mono_now_ms()
  let workers = 16
  let per_w = count / workers
  let rem = count % workers
  let pids : Array[Int] = []
  let err_files : Array[String] = []
  let mut w = 0
  while w < workers {
    let n = per_w + (if w < rem { 1 } else { 0 })
    if n > 0 {
      let ef = path_join(lab, ".w" + w.to_string() + ".err")
      err_files.push(ef)
      let pid = spawn_cmd_async(
        [
          exe, "--root", lab, "create-batch",
          "--base", base, "--prefix", "t-w" + w.to_string() + "-", "--count", n.to_string(),
        ],
        out_path="/dev/null",
        err_path=ef,
      )
      if pid <= 0 {
        clean_gate_dir(lab)
        return Err(SubprocessFailed("failed spawning Gate 1 worker"))
      }
      pids.push(pid)
    }
    w = w + 1
  }

  let mut failures = 0
  let mut first_err = ""
  let mut wi = 0
  while wi < pids.length() {
    let rc = ffi_proc_wait(pids[wi], 180_000)
    if rc != 0 {
      failures = failures + 1
      if first_err.length() == 0 {
        first_err = host_read_text_full(err_files[wi]).unwrap_or("rc=" + rc.to_string())
      }
    }
    ignore(host_unlink(err_files[wi]))
    wi = wi + 1
  }
  let elapsed_ms = ffi_mono_now_ms() - t0
  match require_true(failures == 0, "Gate 1 worker failures=" + failures.to_string() + " err=" + first_err) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let cells = match mgr.db.list_cells() { Ok(c) => c; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(cells.length() == count, "expected " + count.to_string() + " cells, got " + cells.length().to_string()) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let heads = run_cmd(["git", "-C", mgr.hub_path, "for-each-ref", "--format=%(refname)", "refs/heads/"])
  match require_true(str_trim(heads.stdout) == "refs/heads/main", "only refs/heads/main exists") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let wts = match mgr.parse_porcelain_worktrees() { Ok(l) => l; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let mut locked_cells = 0
  let mut non_bare = 0
  for wt in wts {
    if !wt.bare {
      non_bare = non_bare + 1
      if wt.locked && str_starts_with(wt.lock_reason, "cell=") {
        locked_cells = locked_cells + 1
      }
    }
  }
  match require_true(non_bare == count && locked_cells == count, "all 1000 worktrees locked with cell= reason") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("cells_created", count.to_string()),
    ("elapsed_ms", elapsed_ms.to_string()),
    ("failures", "0"),
    ("status", @cells.json_str("PASS")),
  ]))
}

// ============================================================================
// Gate 2: Sandbox with RO Hub, Hidden Siblings, Cgroup & Hook (Zero Python!)
// ============================================================================

///|
fn verify_gate_2() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate2")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn x() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let c1 = match mgr.create_cell(task="iso-1", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c2 = match mgr.create_cell(task="iso-2", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let probe =
    "set +e\n" +
    "echo '// agent edit' >> lib.mbt\n" +
    "git commit -qam 'sandbox-commit'\n" +
    "COMMIT_RC=$?\n" +
    "touch \"" + mgr.hub_path + "/objects/poison\" 2>/tmp/err_obj\n" +
    "OBJ_WRITE_RC=$?\n" +
    "git update-ref refs/heads/main HEAD 2>/tmp/err_main\n" +
    "MAIN_RC=$?\n" +
    "git branch scratch 2>/tmp/err_branch\n" +
    "BRANCH_RC=$?\n" +
    "ls \"" + c2.path + "\" 2>/tmp/err_c2\n" +
    "LS_C2_RC=$?\n" +
    "WT_LIST=$(ls \"" + mgr.hub_path + "/worktrees\" | tr '\\n' ',')\n" +
    "git gc --prune=now 2>/tmp/err_gc\n" +
    "GC_RC=$?\n" +
    "if (exec 3<>/dev/tcp/1.1.1.1/80) 2>/dev/null; then echo 'NET=OPEN'; else echo 'NET=BLOCKED'; fi\n" +
    "PID_COUNT=$(ls -d /proc/[0-9]* 2>/dev/null | wc -l)\n" +
    "echo \"COMMIT_RC=$COMMIT_RC\"\n" +
    "echo \"OBJ_WRITE_RC=$OBJ_WRITE_RC\"\n" +
    "echo \"MAIN_RC=$MAIN_RC\"\n" +
    "echo \"BRANCH_RC=$BRANCH_RC\"\n" +
    "echo \"LS_C2_RC=$LS_C2_RC\"\n" +
    "echo \"WT_LIST=$WT_LIST\"\n" +
    "echo \"GC_RC=$GC_RC\"\n" +
    "echo \"PID_COUNT=$PID_COUNT\"\n" +
    "exit 0\n"

  let res = match mgr.run_supervised_cell(c1.cell, ["bash", "-c", probe], auto_submit=false) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let kv = parse_kv_stdout(res.stdout)
  let ok_all = kv.get("COMMIT_RC") == Some("0") &&
    kv.get("OBJ_WRITE_RC") != Some("0") &&
    kv.get("MAIN_RC") != Some("0") &&
    kv.get("BRANCH_RC") != Some("0") &&
    kv.get("LS_C2_RC") != Some("0") &&
    kv.get("WT_LIST") == Some(c1.cell + ",") &&
    kv.get("GC_RC") != Some("0") &&
    kv.get("NET") == Some("BLOCKED") &&
    parse_int_strict(kv.get("PID_COUNT").unwrap_or("999")).unwrap_or(999) <= 15
  match require_true(ok_all, "Gate 2 sandbox probe failed: " + res.stdout + " stderr=" + res.stderr) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c1_head = str_trim(run_cmd(["git", "-C", c1.path, "rev-parse", "HEAD"], env=mgr.cell_object_env(c1.path)).stdout)
  match require_true(c1_head != base && run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-e", c1_head]).returncode != 0, "commit stayed private before import") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  match mgr.import_cell_objects_to_hub(c1.path, c1_head, base) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let veto_a = run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env=[("CELL_ROLE", "agent")]).returncode != 0
  let veto_s = run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env=[("CELL_ROLE", "supervisor")]).returncode != 0
  let allow_q = run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env=[("CELL_ROLE", "queue")]).returncode == 0
  // Dogfood #193: verify AUTO_MERGE ref update/cleanup is allowed for agent!
  let allow_am = run_cmd(["git", "-C", mgr.hub_path, "update-ref", "AUTO_MERGE", c1_head], env=[("CELL_ROLE", "agent")]).returncode == 0
  ignore(run_cmd(["git", "-C", mgr.hub_path, "update-ref", "-d", "AUTO_MERGE"], env=[("CELL_ROLE", "agent")]))
  match require_true(veto_a && veto_s && allow_q && allow_am, "reference-transaction hook policy + AUTO_MERGE") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("auto_merge_allowed", "true"),
    ("commit_absent_from_hub_before_supervisor_import", "true"),
    ("hook_vetoed_agent_and_supervisor_allowed_queue", "true"),
    ("hub_objects_readonly_enforced", "true"),
    ("status", @cells.json_str("PASS")),
  ]))
}

// ============================================================================
// Gate 3: Registry, Leases, Supervisor SIGKILL -> Clean Expiry & Fail-Closed
// ============================================================================

///|
fn verify_gate_3() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate3")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(default_lease_ms=1500L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn f() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let c1 = match mgr.create_cell(task="sup-kill-test", base=Some(base), lease_ms=Some(1500L)) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }

  // Spawn OUR OWN native binary as the real supervisor process!
  let exe = host_self_exe()
  let sup_pid = spawn_cmd_async(
    [
      exe, "--root", lab, "run", "--cell", c1.cell,
      "--renew-interval-ms", "300", "--lease-ms", "1500", "--no-submit",
      "--", "sleep", "60",
    ],
    out_path="/dev/null",
    err_path="/dev/null",
  )
  let dl = ffi_mono_now_ms() + 10_000L
  while ffi_mono_now_ms() < dl {
    let rec = mgr.db.get_cell(c1.cell).unwrap_or(None)
    match rec {
      Some(r) if r.state == "running" && cgroup_pid_count(c1.cell, mgr.unit_namespace()) > 0 => break
      _ => ffi_sleep_ms(50)
    }
  }
  let cur_r = mgr.db.get_cell(c1.cell).unwrap_or(None)
  match require_true(match cur_r { Some(r) => r.state == "running"; None => false }, "cell reached running before SIGKILL") {
    Err(e) => { ignore(ffi_proc_kill(sup_pid, SIGKILL)); ignore(ffi_proc_wait(sup_pid, 3000)); clean_gate_dir(lab); return Err(e) }
    Ok(_) => ()
  }

  ignore(ffi_proc_kill(sup_pid, SIGKILL))
  ignore(ffi_proc_wait(sup_pid, 5_000))

  ignore(mgr.db.set_meta("healthy", "0"))
  let fail_closed = match mgr.reconcile() {
    Err(RegistryUnreachable(_)) => true
    _ => false
  }
  ignore(mgr.db.set_meta("healthy", "1"))
  match require_true(fail_closed, "collector failed closed on healthy=0") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  ffi_sleep_ms(1800)
  let rec_pre = mgr.db.get_cell(c1.cell).unwrap_or(None).unwrap()
  let late_refused = match mgr.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=rec_pre.version) {
    Err(LeaseExpired(_)) => true
    _ => false
  }
  match require_true(late_refused, "late renewal refused after lease expiry") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  match mgr.reclaim_cell(c1.cell, reason="gate3_expired") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let dead_ok = mgr.observe_cell_cgroup(c1.cell).is_confirmed_dead()
  let dir_gone = !path_exists(c1.path)
  let st_ok = match mgr.db.get_cell(c1.cell) { Ok(Some(r)) => r.state == "reclaimed"; _ => false }
  match require_true(dead_ok && dir_gone && st_ok, "cell cleanly reclaimed after supervisor SIGKILL") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("fail_closed", "true"),
    ("late_renewal_refused", "true"),
    ("status", @cells.json_str("PASS")),
    ("supervisor_sigkilled", "true"),
  ]))
}

// ============================================================================
// Gate 4: 8-Step Reclaim Sequence & Idempotency
// ============================================================================

///|
fn verify_gate_4() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate4")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(default_lease_ms=1000L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn f() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let c1 = match mgr.create_cell(task="daemon-reclaim", base=Some(base), lease_ms=Some(1000L)) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let argv = mgr.build_sandbox_argv(c1.cell, c1.path, ["bash", "-c", "(setsid sleep 120 </dev/null >/dev/null 2>&1 &); sleep 120"])
  ignore(mgr.db.transition(role="supervisor", cell_id=c1.cell, expected_version=c1.version, target_state="running", cgroup_observed=true))
  let pid = spawn_cmd_async(argv, out_path="/dev/null", err_path="/dev/null")

  let dl = ffi_mono_now_ms() + 8_000L
  while ffi_mono_now_ms() < dl && cgroup_pid_count(c1.cell, mgr.unit_namespace()) < 2 {
    ffi_sleep_ms(50)
  }
  let pids_before = cgroup_pid_count(c1.cell, mgr.unit_namespace())
  match require_true(pids_before >= 2, "expected >= 2 pids in cgroup, got " + pids_before.to_string()) {
    Err(e) => { ignore(kill_cell_cgroup(c1.cell, unit_namespace=mgr.unit_namespace())); ignore(ffi_proc_wait(pid, 3000)); clean_gate_dir(lab); return Err(e) }
    Ok(_) => ()
  }

  ignore(mgr.db.advance_clock_ms(5000L))
  let dry = match mgr.reclaim_cell(c1.cell, dry_run=true, reason="gate4_dry") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(dry.dry_run && path_exists(c1.path), "dry run preserves worktree") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  match mgr.reclaim_cell(c1.cell, reason="gate4_real") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  ignore(ffi_proc_wait(pid, 5_000))
  match require_true(
    mgr.observe_cell_cgroup(c1.cell).is_confirmed_dead() &&
    !path_exists(c1.path) &&
    !path_exists(path_join(path_join(mgr.hub_path, "worktrees"), c1.cell)) &&
    (match mgr.db.get_cell(c1.cell) { Ok(Some(r)) => r.state == "reclaimed"; _ => false }),
    "reclaim removed daemon procs, worktree, metadata, marked reclaimed"
  ) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let r2 = match mgr.reclaim_cell(c1.cell, reason="repeat2") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let r3 = match mgr.reclaim_cell(c1.cell, reason="repeat3") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(r2.state == "reclaimed" && r3.state == "reclaimed", "idempotent 3x reclaim") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([("idempotent_3x", "true"), ("pids_after", "0"), ("pids_before", pids_before.to_string()), ("status", @cells.json_str("PASS"))]))
}

// ============================================================================
// Gate 5: Inject ALL 7 Reconciliation Fault Rows + Hand-Made Worktree Untouched
// ============================================================================

///|
fn verify_gate_5() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate5")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(default_lease_ms=1000L, candidate_orphan_grace_ms=1000L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn f() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }

  let c_row1 = match mgr.create_cell(task="row1", base=Some(base), lease_ms=Some(500L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let manual_wt = path_join(lab, "human-manual-wt")
  ignore(run_cmd_checked(["git", "-c", "core.hooksPath=/dev/null", "-C", mgr.hub_path, "worktree", "add", "-q", "--detach", manual_wt, base]))
  let sentinel = path_join(manual_wt, "precious-human-work.txt")
  ignore(host_write_file_strict(sentinel, "DO NOT TOUCH\n"))

  let stray_dir = path_join(mgr.cells_root, "c-stray-no-meta")
  ignore(host_mkdir_p(stray_dir))
  ignore(host_write_file_strict(path_join(stray_dir, "junk.txt"), "orphan\n"))

  let c_row4 = match mgr.create_cell(task="row4", base=Some(base), lease_ms=Some(500L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(host_rm_rf(c_row4.path))

  let orphan_cg = "c-orphan-cg"
  let orphan_pid = spawn_cmd_async(
    ["systemd-run", "--user", "--scope", "--unit=" + mgr.cgroup_unit_for(orphan_cg), "-p", "MemoryMax=128M", "--", "sleep", "60"],
    out_path="/dev/null", err_path="/dev/null",
  )
  let tw = ffi_mono_now_ms() + 5_000L
  while ffi_mono_now_ms() < tw && cgroup_pid_count(orphan_cg, mgr.unit_namespace()) == 0 {
    ffi_sleep_ms(50)
  }

  let orphan_cand_ref = "refs/candidates/c-orphan-cand"
  ignore(run_cmd_checked(["git", "-C", mgr.hub_path, "update-ref", orphan_cand_ref, base, ""], env=[("CELL_ROLE", "supervisor")]))

  let c_row7 = match mgr.create_cell(task="row7", base=Some(base), lease_ms=Some(600_000L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c_row7.cell, expected_version=c_row7.version, target_state="running", lease_ms=Some(600_000L)))

  // Advance past startup_grace_ms (3000ms) + lease (500ms) + candidate orphan grace (1000ms)
  ignore(mgr.db.advance_clock_ms(5000L))
  let pass1 = match mgr.reconcile(dry_run=false) { Ok(p) => p; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(ffi_proc_wait(orphan_pid, 5_000))

  let kinds : Map[String, Bool] = Map([])
  for f in pass1.findings { kinds.set(f.kind, true) }
  let expected = [
    "orphan_worktree_marked", "unmanaged_worktree_untouched", "orphan_cell_dir",
    "orphan_worktree_meta", "orphan_cgroup", "orphan_candidate_ref", "stale_running_lease",
  ]
  for k in expected {
    match require_true(kinds.get(k) is Some(true), "Gate 5 missing finding kind: " + k) {
      Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
    }
  }
  let ok_post = !path_exists(c_row1.path) &&
    !path_exists(stray_dir) &&
    !path_exists(path_join(path_join(mgr.hub_path, "worktrees"), c_row4.cell)) &&
    mgr.observe_cell_cgroup(orphan_cg).is_confirmed_dead() &&
    run_cmd(["git", "-C", mgr.hub_path, "show-ref", "--verify", "--quiet", orphan_cand_ref]).returncode != 0 &&
    (match mgr.db.get_cell(c_row7.cell) { Ok(Some(r)) => r.state == "abandoned"; _ => false }) &&
    host_read_text_full(sentinel).unwrap_or("") == "DO NOT TOUCH\n"
  match require_true(ok_post, "Gate 5 post-reconcile checks failed") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  match mgr.reclaim_cell(c_row7.cell, reason="cleanup_row7") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let pass2 = match mgr.reconcile(dry_run=true) { Ok(p) => p; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let mut remaining_non_unmanaged = 0
  for f in pass2.findings {
    if f.kind != "unmanaged_worktree_untouched" {
      remaining_non_unmanaged = remaining_non_unmanaged + 1
    }
  }
  match require_true(remaining_non_unmanaged == 0, "pass2 has 0 managed findings") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([("all_7_rows_repaired_in_1_pass", "true"), ("handmade_untouched", "true"), ("status", @cells.json_str("PASS"))]))
}

// ============================================================================
// Gate 6: Object-Store Merging (Zero Worktrees Alive), Batch Bisection + Sandboxed `moon check`
// ============================================================================

///|
fn verify_gate_6() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate6")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [
    ("moon.mod", "name = \"test/conv_demo\"\nversion = \"0.1.0\"\npreferred_target = \"wasm\"\n"),
    ("moon.pkg", ""),
    ("a.mbt", "pub fn shared() -> Int { 0 }\n"),
    ("b.mbt", "pub fn helper() -> Int { 1 }\n"),
  ]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let c1 = match mgr.create_cell(task="clean-1", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c2 = match mgr.create_cell(task="clean-2", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c3 = match mgr.create_cell(task="conflict-with-c1", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c4 = match mgr.create_cell(task="bad-typecheck", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  ignore(match cell_commit_file(mgr, c1, "a.mbt", "pub fn shared() -> Int { 10 }\n", "c1") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  ignore(match cell_commit_file(mgr, c2, "b.mbt", "pub fn helper() -> Int { 20 }\n", "c2") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  ignore(match cell_commit_file(mgr, c3, "a.mbt", "pub fn shared() -> Int { 99 }\n", "c3-conflict") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  ignore(match cell_commit_file(mgr, c4, "bad.mbt", "pub fn broken() -> Int { \"not-an-int\" }\n", "c4-bad-types") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })

  for rec in [c1, c2, c3, c4] {
    match mgr.supervisor_publish(rec.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
    match mgr.reclaim_cell(rec.cell, reason="disposable_after_submit") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  }
  let alive_wts = match mgr.parse_porcelain_worktrees() { Ok(l) => l; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let mut non_bare = 0
  for w in alive_wts { if !w.bare { non_bare = non_bare + 1 } }
  match require_true(non_bare == 0, "zero worktrees alive before landing") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let batch = match mgr.converge_batch([c1.cell, c2.cell, c3.cell, c4.cell], validator_cmd=["moon", "check"]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let mut all_rcpt_ok = batch.receipts.length() > 0
  for r in batch.receipts { if !r.sandboxed || !r.passed { all_rcpt_ok = false } }
  let ok_batch = batch.landed.length() == 2 &&
    batch.landed.contains(c1.cell) && batch.landed.contains(c2.cell) &&
    batch.conflicts == [c3.cell] &&
    batch.validation_failed == [c4.cell] &&
    all_rcpt_ok
  match require_true(ok_batch, "Gate 6 batch convergence mismatch: " + batch.to_json()) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c5 = match mgr.create_cell(task="stale-cas", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(match cell_commit_file(mgr, c5, "c5.mbt", "pub fn extra() -> Int { 5 }\n", "c5") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  match mgr.supervisor_publish(c5.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  match mgr.reclaim_cell(c5.cell, reason="disposable") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let stale_refused = match mgr.land_candidate(c5.cell, validator_cmd=["moon", "check"], expected_head=Some(base)) {
    Err(StaleHeadCas(_)) => true
    _ => false
  }
  match require_true(stale_refused, "stale CAS refused on c5") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("alive_agent_worktrees_before_landing", "0"),
    ("batch_bisected_sandboxed_moon_check_failures", "1"),
    ("batch_conflicts", "1"),
    ("batch_landed", "2"),
    ("stale_cas_refused", "true"),
    ("status", @cells.json_str("PASS")),
  ]))
}

// ============================================================================
// Gate 7: Salvage (Excluding _build/ & Capped Size) & Retention Expiry
// ============================================================================

///|
fn verify_gate_7() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate7")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(salvage_ttl_ms=5000L, max_salvage_bytes=65_536L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn s() -> Int { 1 }\n")]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let c1 = match mgr.create_cell(task="salvage-test", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(host_write_file_strict(path_join(c1.path, "lib.mbt"), "pub fn s() -> Int { 777 }\n"))
  ignore(host_write_file_strict(path_join(c1.path, "draft.mbt"), "pub fn draft() -> Int { 888 }\n"))
  ignore(host_mkdir_p(path_join(c1.path, "_build")))
  ignore(host_write_bytes_strict(path_join(path_join(c1.path, "_build"), "artifact.o"), make_bytes(b'X', 16384)))
  ignore(host_write_bytes_strict(path_join(c1.path, "huge_dump.bin"), make_bytes(b'Y', 200000)))

  ignore(mgr.db.transition(role="supervisor", cell_id=c1.cell, expected_version=c1.version, target_state="abandoned", reason="killed"))
  let rec_res = match mgr.reclaim_cell(c1.cell, reason="gate7_salvage") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let sref = rec_res.salvage_ref.unwrap_or("")
  match require_true(sref == "refs/salvage/" + c1.cell && !path_exists(c1.path), "salvage ref set and dir reclaimed") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let salvage_oid = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", sref]).stdout)
  let show_lib = run_cmd(["git", "-C", mgr.hub_path, "show", sref + ":lib.mbt"]).stdout
  let show_draft = run_cmd(["git", "-C", mgr.hub_path, "show", sref + ":draft.mbt"]).stdout
  let ls_out = run_cmd(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", sref]).stdout
  let ok_s = str_index_of(show_lib, "777") >= 0 &&
    str_index_of(show_draft, "888") >= 0 &&
    str_index_of(ls_out, "_build/artifact.o") < 0 &&
    str_index_of(ls_out, "huge_dump.bin") < 0 &&
    str_index_of(ls_out, ".cell_objects") < 0
  match require_true(ok_s, "salvage contents & exclusions verified") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  ignore(mgr.db.advance_clock_ms(10_000L))
  let dropped = match mgr.expire_salvage_refs() { Ok(d) => d; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(dropped.contains(sref), "salvage ref expired") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  match mgr.run_hub_gc(prune_now=true) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  match require_true(run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-e", salvage_oid]).returncode != 0, "expired salvage commit pruned by GC") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([("salvage_recovered_capped_and_expired", "true"), ("status", @cells.json_str("PASS"))]))
}

// ============================================================================
// Gate 8: Admission Control & Disk-Pressure Eviction Order (Never Evict Running)
// ============================================================================

///|
fn verify_gate_8() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate8")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(high_water_bytes=400_000L, max_cells=20) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn e() -> Int { 1 }\n")]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let pad_buf = make_bytes(b'A', 100_000)
  let c_run = match mgr.create_cell(task="running-cell", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c_run.cell, expected_version=c_run.version, target_state="running"))
  ignore(host_write_bytes_strict(path_join(c_run.path, "payload.bin"), pad_buf))
  ignore(mgr.db.update_disk_bytes(c_run.cell, 100_000L))

  ignore(mgr.db.advance_clock_ms(100L))
  let c_ab_old = match mgr.create_cell(task="ab-old", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c_ab_old.cell, expected_version=c_ab_old.version, target_state="abandoned"))
  ignore(host_write_bytes_strict(path_join(c_ab_old.path, "payload.bin"), pad_buf))
  ignore(mgr.db.update_disk_bytes(c_ab_old.cell, 100_000L))

  ignore(mgr.db.advance_clock_ms(100L))
  let c_ab_new = match mgr.create_cell(task="ab-new", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c_ab_new.cell, expected_version=c_ab_new.version, target_state="abandoned"))
  ignore(host_write_bytes_strict(path_join(c_ab_new.path, "payload.bin"), pad_buf))
  ignore(mgr.db.update_disk_bytes(c_ab_new.cell, 100_000L))

  ignore(mgr.db.advance_clock_ms(100L))
  let c_sealed = match mgr.create_cell(task="sealed-cell", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c_s_ab = mgr.db.transition(role="supervisor", cell_id=c_sealed.cell, expected_version=c_sealed.version, target_state="abandoned").unwrap()
  let c_s_cl = mgr.db.claim_for_reclaim(role="collector", cell_id=c_sealed.cell, expected_version=c_s_ab.version, collector_id=mgr.collector_id).unwrap()
  ignore(mgr.db.transition(
    role="collector", cell_id=c_sealed.cell, expected_version=c_s_cl.version,
    target_state="sealed", expected_fence=Some(c_s_cl.collector_fence),
    cgroup_observation=Some(@cells.ConfirmedAbsent),
  ))
  ignore(host_write_bytes_strict(path_join(c_sealed.path, "payload.bin"), pad_buf))
  ignore(mgr.db.update_disk_bytes(c_sealed.cell, 100_000L))

  let qdir = path_join(mgr.trash_root, "q-old-1")
  ignore(host_mkdir_p(qdir))
  ignore(host_write_bytes_strict(path_join(qdir, "q.bin"), make_bytes(b'Q', 100_000)))

  let blocked = match mgr.create_cell(task="blocked-task", base=Some(base)) {
    Err(AdmissionRejected(_)) => true
    _ => false
  }
  match require_true(blocked, "admission rejected at high-water") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  ignore(mgr.db.set_meta("high_water_bytes", "250000"))
  let ev = match mgr.evict_under_pressure() { Ok(e) => e; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let tiers : Array[String] = []
  let tgts : Array[String] = []
  for item in ev.evicted { tiers.push(item.tier); tgts.push(item.target) }
  let ok_ev = tiers == ["quarantined", "sealed", "abandoned"] &&
    tgts == ["q-old-1", c_sealed.cell, c_ab_old.cell] &&
    ev.disk_after < 250_000L &&
    (match mgr.db.get_cell(c_run.cell) { Ok(Some(r)) => r.state == "running"; _ => false }) &&
    path_is_dir(c_run.path)
  match require_true(ok_ev, "eviction order & running cell protection verified: " + ev.to_json()) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let adm = match mgr.create_cell(task="admitted-after-evict", base=Some(base)) { Ok(r) => r.state == "created"; Err(_) => false }
  match require_true(adm, "admission succeeds after eviction") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([("eviction_order", json_str_arr(tiers)), ("running_untouched", "true"), ("status", @cells.json_str("PASS"))]))
}

// ============================================================================
// Gate 9: Randomized Fault Campaign (36 Tasks, 0 Lost Submitted Work, 0 Orphans)
// ============================================================================

///|
fn next_prng(state : Ref[Int64]) -> Int {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x.reinterpret_as_uint64() >> 7).reinterpret_as_int64()
  x = x ^ (x << 17)
  state.val = x
  let pos = if x < 0L { -x } else { x }
  (pos % 1000L).to_int()
}

///|
fn verify_gate_9(num_tasks? : Int = 36) -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate9")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(default_lease_ms=2000L, candidate_orphan_grace_ms=2000L, max_cells=200) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  ignore(match seed_hub_files(mgr, [("shared.mbt", "pub fn shared() -> Int { 0 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  })

  let rng : Ref[Int64] = { val: 20261128L }
  let submitted_cells : Array[String] = []
  let disjoint_submitted : Array[(String, Int)] = []
  let mut outages = 0

  let mut i = 0
  while i < num_tasks {
    let head = mgr.head_oid().unwrap()
    let rec0 = match mgr.create_cell(task="camp-" + i.to_string(), base=Some(head)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
    let rec = match mgr.db.transition(role="supervisor", cell_id=rec0.cell, expected_version=rec0.version, target_state="running", cgroup_observed=true) {
      Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
    }
    let r = next_prng(rng)
    if r < 500 {
      ignore(match cell_commit_file(mgr, rec, "mod_" + i.to_string() + ".mbt", "pub fn f_" + i.to_string() + "() -> Int { " + i.to_string() + " }\n", "mod " + i.to_string()) {
        Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) }
      })
      match mgr.supervisor_publish(rec.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
      submitted_cells.push(rec.cell)
      disjoint_submitted.push((rec.cell, i))
    } else if r < 650 {
      ignore(match cell_commit_file(mgr, rec, "shared.mbt", "pub fn shared() -> Int { " + (i + 1).to_string() + " }\n", "conflict " + i.to_string()) {
        Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) }
      })
      match mgr.supervisor_publish(rec.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
      submitted_cells.push(rec.cell)
    } else if r < 800 {
      ignore(host_write_file_strict(path_join(rec.path, "unsub_" + i.to_string() + ".mbt"), "// unsaved\n"))
      ignore(mgr.db.transition(role="supervisor", cell_id=rec.cell, expected_version=rec.version, target_state="abandoned", reason="agent_crash"))
    } else {
      ignore(host_write_file_strict(path_join(rec.path, "supkill_" + i.to_string() + ".mbt"), "// supkill\n"))
    }

    let chaos = next_prng(rng)
    if chaos < 150 {
      let all_c = mgr.db.list_cells().unwrap_or([])
      let cands : Array[DbCellRow] = []
      for x in all_c {
        if (x.state == "submitted" || x.state == "abandoned") && path_is_dir(x.path) { cands.push(x) }
      }
      if cands.length() > 0 {
        let v = cands[next_prng(rng) % cands.length()]
        ignore(run_cmd(["git", "-C", mgr.hub_path, "worktree", "unlock", v.path]))
        ignore(host_mkdir_p(mgr.trash_root))
        ignore(host_rename(v.path, path_join(mgr.trash_root, "partial-" + v.cell + "." + i.to_string())))
      }
    } else if chaos < 250 {
      ignore(mgr.db.set_meta("healthy", "0"))
      let blocked = match mgr.reconcile() { Err(RegistryUnreachable(_)) => true; _ => false }
      ignore(mgr.db.set_meta("healthy", "1"))
      match require_true(blocked, "collector acted during outage") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
      outages = outages + 1
    } else if chaos < 350 {
      ignore(host_mkdir_p(path_join(mgr.cells_root, "stray-" + i.to_string())))
    } else if chaos < 450 {
      let all_c = mgr.db.list_cells().unwrap_or([])
      let cands : Array[DbCellRow] = []
      for x in all_c {
        if x.state == "abandoned" && path_is_dir(x.path) { cands.push(x) }
      }
      if cands.length() > 0 {
        let v = cands[next_prng(rng) % cands.length()]
        ignore(host_rm_rf(v.path))
      }
    }

    if i % 6 == 5 {
      ignore(mgr.db.advance_clock_ms(3000L))
      match mgr.reconcile() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
      let pending : Array[String] = []
      for q in mgr.db.list_queue_entries(status=Some("pending")).unwrap_or([]) { pending.push(q.cell) }
      if pending.length() > 0 {
        match mgr.converge_batch(pending, validator_cmd=["true"]) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
      }
    }
    i = i + 1
  }

  ignore(mgr.db.advance_clock_ms(10_000L))
  let pend_end : Array[String] = []
  for q in mgr.db.list_queue_entries(status=Some("pending")).unwrap_or([]) { pend_end.push(q.cell) }
  if pend_end.length() > 0 {
    match mgr.converge_batch(pend_end, validator_cmd=["true"]) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  }
  match mgr.reconcile() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  ignore(mgr.db.set_meta("high_water_bytes", "1"))
  match mgr.evict_under_pressure() { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  ignore(mgr.db.set_meta("high_water_bytes", "10737418240"))

  let final_rec = match mgr.reconcile(dry_run=true) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(final_rec.findings.length() == 0, "0 findings after campaign") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let wts = mgr.parse_porcelain_worktrees().unwrap_or([])
  let mut alive_agent_wts = 0
  for w in wts {
    if !w.bare && !str_starts_with(w.lock_reason, "validation-pool=") { alive_agent_wts = alive_agent_wts + 1 }
  }
  let stray_cells : Array[String] = []
  for d in host_listdir(mgr.cells_root).unwrap_or([]) {
    if d != ".trash" && d != ".validation" { stray_cells.push(d) }
  }
  let trash_left = host_listdir(mgr.trash_root).unwrap_or([])
  match require_true(alive_agent_wts == 0 && stray_cells.length() == 0 && trash_left.length() == 0, "0 worktrees, 0 stray cells, 0 trash") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let q_map : Map[String, String] = Map([])
  for q in mgr.db.list_queue_entries(status=None).unwrap_or([]) { q_map.set(q.cell, q.status) }
  for cid in submitted_cells {
    let st = q_map.get(cid).unwrap_or("")
    match require_true(st == "landed" || st == "conflict", "submitted cell " + cid + " has status " + st) {
      Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
    }
  }
  let main_files = run_cmd(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", "main"]).stdout
  for pair in disjoint_submitted {
    let fname = "mod_" + pair.1.to_string() + ".mbt"
    match require_true(str_index_of(main_files, fname) >= 0, "missing landed file " + fname) {
      Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
    }
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("lost_submitted_work", "0"),
    ("orphans", "0"),
    ("outages_blocked", outages.to_string()),
    ("status", @cells.json_str("PASS")),
    ("submitted", submitted_cells.length().to_string()),
    ("tasks", num_tasks.to_string()),
  ]))
}

// ============================================================================
// Gate 10 (P0-09): Private Objects, UserNS Worker UID & Supervisor Boundary
// ============================================================================

///|
fn verify_gate_10_private_objects() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate10")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  let init_info = match mgr.init_hub() { Ok(i) => i; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let base = match seed_hub_files(mgr, [("app.mbt", "pub fn m() -> Int { 1 }\n")]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let hub_mode = match host_lstat(mgr.hub_path) { Found(s) => s.mode; _ => -1 }
  let obj_mode = match host_lstat(path_join(mgr.hub_path, "objects")) { Found(s) => s.mode; _ => -1 }
  let reg_mode = match host_lstat(mgr.registry_path) { Found(s) => s.mode; _ => -1 }
  let binfo = match mgr.verify_supervisor_boundary() { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(hub_mode == 0o700 && obj_mode == 0o700 && reg_mode == 0o600 && binfo.verified && binfo.supervisor_uid != binfo.worker_uid && init_info.boundary.worker_uid == binfo.worker_uid, "0700/0600 permissions & distinct worker UID") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c1 = match mgr.create_cell(task="priv-obj", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let script =
    "set +e\n" +
    "WORKER_UID=$(id -u)\n" +
    "echo 'pub fn n() -> Int { 2 }' >> app.mbt\n" +
    "git commit -qam 'private-commit'\n" +
    "COMMIT_RC=$?\n" +
    "touch \"" + mgr.hub_path + "/objects/pack/tamper.pack\" 2>/dev/null\n" +
    "TAMPER_RC=$?\n" +
    "echo \"WORKER_UID=$WORKER_UID\"\n" +
    "echo \"COMMIT_RC=$COMMIT_RC\"\n" +
    "echo \"TAMPER_RC=$TAMPER_RC\"\n" +
    "exit 0\n"
  let res = match mgr.run_supervised_cell(c1.cell, ["bash", "-c", script], auto_submit=false) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let kv = parse_kv_stdout(res.stdout)
  let wuid = parse_int_strict(kv.get("WORKER_UID").unwrap_or("-1")).unwrap_or(-1)
  match require_true(kv.get("COMMIT_RC") == Some("0") && kv.get("TAMPER_RC") != Some("0") && wuid == binfo.worker_uid && wuid != ffi_geteuid(), "distinct userns worker UID & RO hub objects") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let priv_oid = str_trim(run_cmd(["git", "-C", c1.path, "rev-parse", "HEAD"], env=mgr.cell_object_env(c1.path)).stdout)
  match require_true(run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-e", priv_oid]).returncode != 0, "private commit absent from hub") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Negative checks
  host_setenv("CELL_ROLE", "agent")
  let neg1 = match mgr.supervisor_publish(c1.cell) { Err(SupervisorBoundaryError(_)) => true; _ => false }
  host_unsetenv("CELL_ROLE")
  let neg2 = match mgr.supervisor_publish(c1.cell, expected_supervisor_uid=Some(ffi_geteuid() + 9999)) {
    Err(SupervisorBoundaryError(_)) => true; _ => false
  }
  ignore(host_chmod(mgr.hub_path, 0o777))
  let neg3 = match mgr.supervisor_publish(c1.cell) { Err(SupervisorBoundaryError(_)) => true; _ => false }
  ignore(host_chmod(mgr.hub_path, 0o700))

  let c_sym = match mgr.create_cell(task="sym-obj", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let sym_obj = path_join(c_sym.path, ".cell_objects")
  ignore(host_rm_rf(sym_obj))
  ignore(host_symlink(path_join(mgr.hub_path, "objects"), sym_obj))
  let neg4 = match mgr.supervisor_publish(c_sym.cell) { Err(SupervisorBoundaryError(_)) => true; _ => false }
  match require_true(neg1 && neg2 && neg3 && neg4, "all 4 negative boundary checks refused") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c2 = match mgr.create_cell(task="clean-sup-pub", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c2_oid = match cell_commit_file(mgr, c2, "app.mbt", "pub fn m() -> Int { 1 }\npub fn n() -> Int { 2 }\n", "c2") {
    Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let pub_rec = match mgr.supervisor_publish(c2.cell) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let ok_pub = pub_rec.state == "submitted" && pub_rec.candidate == Some(c2_oid) &&
    str_trim(run_cmd(["git", "-C", mgr.hub_path, "cat-file", "-t", c2_oid]).stdout) == "commit"
  match require_true(ok_pub, "clean supervisor_publish verified") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("agent_role_wrong_uid_permissive_symlink_refused", "true"),
    ("distinct_worker_uid_verified", "true"),
    ("fresh_install_0700_0600_verified", "true"),
    ("hub_objects_tamper_blocked", "true"),
    ("status", @cells.json_str("PASS")),
    ("strict_supervisor_publish_verified", "true"),
  ]))
}

// ============================================================================
// Gate 11 (P0-03 & P0-10): Mandatory Sandboxed Validation, Slot Lock & Pre-CAS SHA Checks
// ============================================================================

///|
fn verify_gate_11_validation_and_slot_lock() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate11")
  clean_gate_dir(lab)
  let mgr = WorktreeCellsManager::new(lab)
  match mgr.init_hub(validation_pool_size=1) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn x() -> Int { 1 }\n"), ("b.mbt", "pub fn y() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }

  let c1 = match mgr.create_cell(task="val-test", base=Some(base)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(match cell_commit_file(mgr, c1, "lib.mbt", "pub fn x() -> Int { 2 }\n", "c1") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } })
  match mgr.supervisor_publish(c1.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let ref_s = match mgr.land_candidate(c1.cell, validator_cmd=[]) { Err(ValidationRequired(_)) => true; _ => false }
  let ref_b = match mgr.converge_batch([c1.cell], validator_cmd=[]) { Err(ValidationRequired(_)) => true; _ => false }
  match require_true(ref_s && ref_b, "validator-free landing refused") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let s1 = match mgr.db.acquire_validation_slot(holder="val-A", commit_oid=base, tree_oid="t1", lease_ms=60_000L) {
    Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let busy = match mgr.db.acquire_validation_slot(holder="val-B", commit_oid=base, tree_oid="t2", lease_ms=60_000L) {
    Err(ValidationSlotBusy(_)) => true; _ => false
  }
  let wrong_rel = mgr.db.release_validation_slot(slot_id=s1.slot_id, lease_token="wrong-tok").unwrap_or(true)
  let right_rel = mgr.db.release_validation_slot(slot_id=s1.slot_id, lease_token=s1.lease_token.unwrap_or("")).unwrap_or(false)
  match require_true(busy && !wrong_rel && right_rel, "exclusive validation slot lock enforced") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  host_setenv("HOST_SECRET_CANARY", "TOP_SECRET_DO_NOT_LEAK")
  let landed = mgr.land_candidate(
    c1.cell,
    validator_cmd=["bash", "-c", "test -z \"${HOST_SECRET_CANARY:-}\" && ! touch \"" + mgr.hub_path + "/validator_escape\" 2>/dev/null"],
  )
  host_unsetenv("HOST_SECRET_CANARY")
  let l1 = match landed { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match require_true(l1.status == "landed", "sandboxed validator stripped canary & blocked hub writes") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c2 = match mgr.create_cell(task="tree-tamper", base=Some(mgr.head_oid().unwrap())) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c2_oid = match cell_commit_file(mgr, c2, "lib.mbt", "pub fn x() -> Int { 3 }\n", "c2") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  match mgr.supervisor_publish(c2.cell) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let head = mgr.head_oid().unwrap()
  let mt_t = str_trim(str_split_lines(run_cmd(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", head, c2_oid]).stdout)[0])
  let q_env = [("GIT_AUTHOR_NAME", "q"), ("GIT_AUTHOR_EMAIL", "q@l"), ("GIT_COMMITTER_NAME", "q"), ("GIT_COMMITTER_EMAIL", "q@l")]
  let new_c = str_trim(run_cmd(["git", "-C", mgr.hub_path, "commit-tree", mt_t, "-p", head, "-p", c2_oid, "-m", "t"], env=q_env).stdout)
  let bad_rcpt : HostValidationReceipt = {
    commit_oid: new_c, tree_oid: "0000000000000000000000000000000000000000",
    member_cells: [c2.cell], member_commits: [(c2.cell, c2_oid)], validator_cmd: ["true"],
    sandboxed: true, passed: true, timed_out: false, returncode: 0,
    slot_id: "val-slot-0", lease_token: "tok", receipt_digest: "", output: "",
  }
  let tamper_caught = match mgr.verify_and_cas_land(expected_head=head, new_commit=new_c, member_cells=[c2.cell], receipt=bad_rcpt) {
    Err(TreeMismatch(_)) => true; _ => false
  }
  match require_true(tamper_caught, "tampered tree_oid rejected") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let c3 = match mgr.create_cell(task="batch-a", base=Some(head)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c4 = match mgr.create_cell(task="batch-b", base=Some(head)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c3_oid = match cell_commit_file(mgr, c3, "b.mbt", "pub fn y() -> Int { 10 }\n", "c3") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c4_oid = match cell_commit_file(mgr, c4, "extra.mbt", "pub fn z() -> Int { 20 }\n", "c4") { Ok(s) => s; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.supervisor_publish(c3.cell))
  ignore(mgr.supervisor_publish(c4.cell))

  let mt1 = str_trim(str_split_lines(run_cmd(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", head, c3_oid]).stdout)[0])
  let m1 = str_trim(run_cmd(["git", "-C", mgr.hub_path, "commit-tree", mt1, "-p", head, "-p", c3_oid, "-m", "m1"], env=q_env).stdout)
  let mt2 = str_trim(str_split_lines(run_cmd(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", m1, c4_oid]).stdout)[0])
  let batch_c = str_trim(run_cmd(["git", "-C", mgr.hub_path, "commit-tree", mt2, "-p", head, "-p", c3_oid, "-p", c4_oid, "-m", "batch"], env=q_env).stdout)
  let rcpt = match mgr.validate_commit_in_pool(
    batch_c, ["true"], member_cells=[c3.cell, c4.cell], member_commits=Some([(c3.cell, c3_oid), (c4.cell, c4_oid)])
  ) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  // Mutate candidate ref AFTER validation, BEFORE CAS
  ignore(run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/candidates/" + c4.cell, c2_oid], env=[("CELL_ROLE", "supervisor")]))
  let ref_drift = match mgr.verify_and_cas_land(expected_head=head, new_commit=batch_c, member_cells=[c3.cell, c4.cell], receipt=rcpt) {
    Err(MemberCommitMismatch(_)) => true; _ => false
  }
  // Restore ref, mutate queue_entries AFTER validation, BEFORE CAS
  ignore(run_cmd(["git", "-C", mgr.hub_path, "update-ref", "refs/candidates/" + c4.cell, c4_oid], env=[("CELL_ROLE", "supervisor")]))
  ignore(mgr.db.exec_raw_param_text2("UPDATE queue_entries SET commit_oid = ? WHERE cell = ?", c2_oid, c4.cell))
  let db_drift = match mgr.verify_and_cas_land(expected_head=head, new_commit=batch_c, member_cells=[c3.cell, c4.cell], receipt=rcpt) {
    Err(MemberCommitMismatch(_)) => true; _ => false
  }
  ignore(mgr.db.exec_raw_param_text2("UPDATE queue_entries SET commit_oid = ? WHERE cell = ?", c4_oid, c4.cell))
  let landed_b = match mgr.verify_and_cas_land(expected_head=head, new_commit=batch_c, member_cells=[c3.cell, c4.cell], receipt=rcpt) {
    Ok(h) => h == batch_c; Err(_) => false
  }
  match require_true(ref_drift && db_drift && landed_b, "pre-CAS ref & DB drift caught; clean batch landed") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("clean_frozen_batch_landed", "true"),
    ("exclusive_slot_lock_enforced", "true"),
    ("member_db_sha_drift_refused_at_cas", "true"),
    ("member_ref_sha_drift_refused_at_cas", "true"),
    ("status", @cells.json_str("PASS")),
    ("tree_mismatch_refused_at_cas", "true"),
    ("validator_free_refused", "true"),
  ]))
}

// ============================================================================
// Gate 12 (P0-12): Positive Cgroup Observation, Truncated Events & I/O Error
// ============================================================================

///|
fn verify_gate_12_positive_proc_observation() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate12")
  clean_gate_dir(lab)
  let fake_slice = path_join(lab, "fake_app_slice")
  ignore(host_mkdir_p(fake_slice))
  let ns = "gate12ns"

  let obs_abs = observe_cgroup("c-absent", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  let cg_empty = cell_cgroup_path("c-empty", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  ignore(host_mkdir_p(cg_empty))
  ignore(host_write_file_strict(path_join(cg_empty, "cgroup.procs"), ""))
  ignore(host_write_file_strict(path_join(cg_empty, "cgroup.events"), "populated 0\nfrozen 0\n"))
  let obs_emp = observe_cgroup("c-empty", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  let cg_no_ev = cell_cgroup_path("c-no-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  ignore(host_mkdir_p(cg_no_ev))
  ignore(host_write_file_strict(path_join(cg_no_ev, "cgroup.procs"), ""))
  let obs_no_ev = observe_cgroup("c-no-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  let cg_trunc = cell_cgroup_path("c-trunc-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  ignore(host_mkdir_p(cg_trunc))
  ignore(host_write_file_strict(path_join(cg_trunc, "cgroup.procs"), ""))
  ignore(host_write_file_strict(path_join(cg_trunc, "cgroup.events"), "frozen 0\n"))
  let obs_trunc = observe_cgroup("c-trunc-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  ignore(host_write_file_strict(path_join(cg_trunc, "cgroup.events"), "populated \n"))
  let obs_mal = observe_cgroup("c-trunc-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  let cg_mal_p = cell_cgroup_path("c-mal-procs", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  ignore(host_mkdir_p(cg_mal_p))
  ignore(host_write_file_strict(path_join(cg_mal_p, "cgroup.procs"), "123corrupt\n"))
  ignore(host_write_file_strict(path_join(cg_mal_p, "cgroup.events"), "populated 0\n"))
  let obs_mal_p = observe_cgroup("c-mal-procs", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  ignore(host_write_file_strict(path_join(cg_trunc, "cgroup.events"), "populated 1\nfrozen 0\n"))
  let obs_pop1 = observe_cgroup("c-trunc-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)

  let ev_unr = path_join(cg_trunc, "cgroup.events")
  ignore(host_chmod(ev_unr, 0o000))
  let obs_eacces = observe_cgroup("c-trunc-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)
  ignore(host_chmod(ev_unr, 0o600))

  let p1_ok = obs_abs == @cells.ConfirmedAbsent &&
    obs_emp == @cells.ConfirmedEmpty &&
    (obs_no_ev is @cells.ObservationError(_)) &&
    (obs_trunc is @cells.ObservationError(_)) &&
    (obs_mal is @cells.ObservationError(_)) &&
    (obs_mal_p is @cells.ObservationError(_)) &&
    (obs_pop1 is @cells.Populated(_)) &&
    (obs_eacces is @cells.ObservationError(_))
  match require_true(p1_ok, "Gate 12 Part 1 real observe_cgroup checks failed") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  let mode : Ref[String] = { val: "truncated_real" }
  let fault_obs = fn(_cid : String) -> @cells.CgroupObservation {
    if mode.val == "truncated_real" {
      observe_cgroup("c-no-events", app_slice_dir=Some(fake_slice), unit_namespace=ns)
    } else if mode.val == "io_error" {
      @cells.ObservationError("EACCES reading cgroup.procs")
    } else if mode.val == "populated" {
      @cells.Populated(1)
    } else {
      observe_cgroup("c-empty", app_slice_dir=Some(fake_slice), unit_namespace=ns)
    }
  }
  let mgr = WorktreeCellsManager::new(path_join(lab, "hub"), cgroup_observer=Some(fault_obs))
  match mgr.init_hub(default_lease_ms=500L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr, [("lib.mbt", "pub fn p() -> Int { 1 }\n")]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let c1 = match mgr.create_cell(task="trunc-ev-reclaim", base=Some(base), lease_ms=Some(500L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c1.cell, expected_version=c1.version, target_state="abandoned", reason="crash"))
  let trunc_blocked = match mgr.reclaim_cell(c1.cell, reason="should_fail_closed") {
    Err(ProcessObservationError(_)) => true; _ => false
  }
  match require_true(trunc_blocked && path_is_dir(c1.path), "truncated cgroup.events blocked reclaim & kept dir") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let c2 = match mgr.create_cell(task="missing-dir-live", base=Some(base), lease_ms=Some(600_000L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  ignore(mgr.db.transition(role="supervisor", cell_id=c2.cell, expected_version=c2.version, target_state="running", lease_ms=Some(600_000L), cgroup_observed=true))
  ignore(host_rm_rf(c2.path))
  mode.val = "populated"
  ignore(mgr.reconcile(dry_run=false))
  let ok_b = (match mgr.db.get_cell(c2.cell) { Ok(Some(r)) => r.state == "running"; _ => false }) &&
    path_is_dir(path_join(path_join(mgr.hub_path, "worktrees"), c2.cell))

  mode.val = "io_error"
  let rec_err = match mgr.reconcile(dry_run=false) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let mut saw_obs_err = false
  for f in rec_err.findings { if f.kind == "process_observation_error" { saw_obs_err = true } }
  let ok_c = (match mgr.db.get_cell(c2.cell) { Ok(Some(r)) => r.state == "running"; _ => false }) && saw_obs_err

  mode.val = "empty"
  match mgr.reclaim_cell(c1.cell, reason="healed_obs") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let ok_d = match mgr.db.get_cell(c1.cell) { Ok(Some(r)) => r.state == "reclaimed"; _ => false }
  match require_true(ok_b && ok_c && ok_d, "Gate 12 Part 2 failed") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("healed_positive_observation_reclaimed", "true"),
    ("missing_dir_with_live_procs_retained", "true"),
    ("ordinary_absent_and_explicit_populated_zero_confirmed", "true"),
    ("row7_io_error_retained_running", "true"),
    ("status", @cells.json_str("PASS")),
    ("truncated_events_blocked_reclaim", "true"),
  ]))
}

// ============================================================================
// Gate 13 (P1-02): Collector Fencing, Takeover, Journal & Unit Namespace Isolation
// ============================================================================

///|
fn verify_gate_13_collector_fencing_and_journal() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "gate13")
  let lab_other = path_join(gate_scratch_base(), "gate13_other_reg")
  clean_gate_dir(lab)
  clean_gate_dir(lab_other)
  let mgr_a = WorktreeCellsManager::new(lab, collector_id=Some("collector-A"))
  let mgr_b = WorktreeCellsManager::new(lab, collector_id=Some("collector-B"))
  match mgr_a.init_hub(default_lease_ms=1000L, collector_lease_ms=10_000L) { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }
  let base = match seed_hub_files(mgr_a, [("lib.mbt", "pub fn f() -> Int { 1 }\n")]) { Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) } }

  let c1 = match mgr_a.create_cell(task="fence-race", base=Some(base), lease_ms=Some(1000L)) { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let c1_run = mgr_a.db.transition(role="supervisor", cell_id=c1.cell, expected_version=c1.version, target_state="running").unwrap()
  let obs_ver = c1_run.version

  ignore(mgr_a.db.advance_clock_ms(2000L))
  let claimed = match mgr_a.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=obs_ver, collector_id="collector-A", reason="expired") {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let ok1 = claimed.collector_owner == Some("collector-A") && claimed.collector_fence == 1L &&
    (mgr_a.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=obs_ver) is Err(CasVersionMismatch(_))) &&
    (mgr_a.db.renew_lease(role="supervisor", cell_id=c1.cell, expected_version=claimed.version) is Err(CollectorFenceMismatch(_))) &&
    (mgr_b.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=obs_ver, collector_id="collector-B") is Err(CasVersionMismatch(_))) &&
    (mgr_b.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=claimed.version, collector_id="collector-B", takeover=false) is Err(CollectorFenceMismatch(_))) &&
    (mgr_b.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=claimed.version, collector_id="collector-B", takeover=true) is Err(CollectorFenceMismatch(_)))
  match require_true(ok1, "Gate 13 active collector fencing checks failed") { Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => () }

  ignore(mgr_a.db.advance_clock_ms(15_000L))
  let imp_blk = mgr_b.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=claimed.version, collector_id="collector-B", takeover=false) is Err(CollectorFenceMismatch(_))
  let taken = match mgr_b.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=claimed.version, collector_id="collector-B", takeover=true) {
    Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }
  let disp_v = mgr_a.db.verify_collector_ownership(cell_id=c1.cell, collector_id="collector-A", expected_fence=1L) is Err(CollectorFenceMismatch(_))
  let disp_s = mgr_a.db.transition(
    role="collector", cell_id=c1.cell, expected_version=taken.version, target_state="sealed",
    expected_fence=Some(1L), collector_id=Some("collector-A"), cgroup_observation=Some(@cells.ConfirmedAbsent),
  ) is Err(CollectorFenceMismatch(_))
  match require_true(imp_blk && taken.collector_fence == 2L && disp_v && disp_s, "Gate 13 post-expiry takeover failed") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  let res = match mgr_b.reclaim_cell(c1.cell, reason="fenced_reclaim") { Ok(r) => r; Err(e) => { clean_gate_dir(lab); return Err(e) } }
  let jops = mgr_b.db.list_journal_ops(incomplete_only=false).unwrap_or([])
  let mut j_ok = false
  for j in jops { if j.op_type == "reclaim" && j.cell == c1.cell && j.phase == "completed" { j_ok = true } }
  match require_true(res.state == "reclaimed" && j_ok, "fenced reclaim & durable journal completed") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Per-registry unique systemd unit namespace isolation
  let mgr_other = WorktreeCellsManager::new(lab_other)
  match mgr_other.init_hub() { Err(e) => { clean_gate_dir(lab); clean_gate_dir(lab_other); return Err(e) }; Ok(_) => () }
  let other_cid = "c-other-live"
  let opid = spawn_cmd_async(
    ["systemd-run", "--user", "--scope", "--unit=" + mgr_other.cgroup_unit_for(other_cid), "-p", "MemoryMax=64M", "--", "sleep", "60"],
    out_path="/dev/null", err_path="/dev/null",
  )
  let tw = ffi_mono_now_ms() + 5_000L
  while ffi_mono_now_ms() < tw && cgroup_pid_count(other_cid, mgr_other.unit_namespace()) == 0 {
    ffi_sleep_ms(50)
  }
  let rec_a = mgr_a.reconcile(dry_run=false).unwrap()
  let mut touched_other = false
  for f in rec_a.findings { if f.target == other_cid { touched_other = true } }
  let still_alive = cgroup_pid_count(other_cid, mgr_other.unit_namespace()) > 0
  ignore(kill_cell_cgroup(other_cid, unit_namespace=mgr_other.unit_namespace()))
  ignore(ffi_proc_wait(opid, 5_000))
  clean_gate_dir(lab_other)
  clean_gate_dir(lab)
  match require_true(!touched_other && still_alive, "per-registry unit namespace isolation") {
    Err(e) => return Err(e); Ok(_) => ()
  }
  Ok(json_obj([
    ("active_collector_current_version_takeover_rejected", "true"),
    ("durable_journal_completed", "true"),
    ("explicit_post_expiry_monotonic_takeover_verified", "true"),
    ("per_registry_unit_namespace_isolated", "true"),
    ("status", @cells.json_str("PASS")),
  ]))
}

// ============================================================================
// Opus 01b Live GC Regression Gates (W7.3/W5.2, W9.6, W9.4, W7.2, W9.2 + Dogfood #169/#170/#190)
// ============================================================================

///|
fn verify_opus_01b_gc_regressions() -> Result[String, HostError] {
  let lab = path_join(gate_scratch_base(), "opus_01b_gc_regressions")
  clean_gate_dir(lab)
  let mgr_a = WorktreeCellsManager::new(lab, collector_id=Some("col-A"))
  let mgr_b = WorktreeCellsManager::new(lab, collector_id=Some("col-B"))
  match mgr_a.init_hub(default_lease_ms=10_000L, startup_grace_ms=3_000L, collector_lease_ms=5_000L, salvage_ttl_ms=5_000L) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let base = match seed_hub_files(mgr_a, [("lib.mbt", "pub fn x() -> Int { 1 }\n")]) {
    Ok(b) => b; Err(e) => { clean_gate_dir(lab); return Err(e) }
  }

  // 1. W7.3 / W5.2 (Starting cell race):
  //    a) Cell in `created` (awaiting cgroup creation) + cell in `running` with cgroup_observed=false
  //       inside startup_grace_ms (3000ms) MUST NOT be abandoned on ConfirmedAbsent!
  let c_w73_created = mgr_a.create_cell(task="w73-created", base=Some(base)).unwrap()
  let c_w73_starting = mgr_a.create_cell(task="w73-starting", base=Some(base)).unwrap()
  ignore(mgr_a.db.transition(
    role="supervisor", cell_id=c_w73_starting.cell, expected_version=c_w73_starting.version,
    target_state="running", cgroup_observed=false,
  ).unwrap())
  let r_grace = mgr_a.reconcile(dry_run=false).unwrap()
  let w73_protected =
    (mgr_a.db.get_cell(c_w73_created.cell).unwrap().unwrap().state == "created") &&
    (mgr_a.db.get_cell(c_w73_starting.cell).unwrap().unwrap().state == "running") &&
    r_grace.findings.length() == 0
  match require_true(w73_protected, "W7.3/W5.2: starting cells must NOT be abandoned within startup_grace_ms") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  //    b) Once past startup_grace_ms (3500ms) with cgroup still ConfirmedAbsent -> c_w73_starting is abandoned,
  //       while c_w73_created (still in created with live lease) stays created!
  ignore(mgr_a.db.advance_clock_ms(3500L))
  ignore(mgr_a.reconcile(dry_run=false).unwrap())
  let w73_after =
    (mgr_a.db.get_cell(c_w73_created.cell).unwrap().unwrap().state == "created") &&
    (mgr_a.db.get_cell(c_w73_starting.cell).unwrap().unwrap().state == "abandoned")
  match require_true(w73_after, "W7.3: past grace window abandons dead starting cell, retains created cell") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // 2. W9.2 (Live-cell guard on prune_now):
  //    While c_w73_created is still `created`, run_hub_gc(prune_now=true) MUST refuse with LiveCellsActive!
  let w92_refused_created = match mgr_a.run_hub_gc(prune_now=true) {
    Err(LiveCellsActive(_)) => true
    _ => false
  }
  match require_true(w92_refused_created, "W9.2: prune_now MUST refuse while Created cell exists") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  // Test Dogfood #169 renew-lease & abandon subcommands on c_w73_created!
  let renewed = mgr_a.renew_cell_lease(c_w73_created.cell, ttl_ms=Some(30_000L)).unwrap()
  match require_true(renewed.version == c_w73_created.version + 1L, "Dogfood #169 renew-lease bumped version") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  let abandoned_w73 = mgr_a.abandon_cell(c_w73_created.cell, reason="dogfood_169_abandon").unwrap()
  match require_true(abandoned_w73.state == "abandoned", "Dogfood #169 abandon transitioned to abandoned") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  // Now ZERO created/running cells exist -> prune_now MUST succeed!
  match mgr_a.run_hub_gc(prune_now=true) {
    Ok(_) => ()
    Err(e) => { clean_gate_dir(lab); return Err(CellErr("W9.2: prune_now failed with 0 live cells: " + e.message())) }
  }

  // 3. W9.6 (Reconcile Row 3 concurrent-create race):
  //    Allocate a SQLite record & create its directory WITHOUT git worktree metadata (simulating
  //    mid-creation between directory listing and worktree add) + create a genuine unregistered stray dir.
  //    Row 3 reconcile MUST protect the registered cell dir and delete ONLY the unregistered stray dir!
  let c_w96 = mgr_a.db.allocate_cell_record(role="supervisor", task="w96-race", host="test", base=base).unwrap()
  ignore(host_mkdir_p(c_w96.path))
  ignore(host_write_file_strict(path_join(c_w96.path, "fresh.txt"), "live concurrent create\n"))
  let stray_w96 = path_join(mgr_a.cells_root, "c-genuine-stray-w96")
  ignore(host_mkdir_p(stray_w96))
  ignore(mgr_a.reconcile(dry_run=false).unwrap())
  let w96_ok = path_is_dir(c_w96.path) && path_is_file(path_join(c_w96.path, "fresh.txt")) && !path_exists(stray_w96)
  match require_true(w96_ok, "W9.6: Row 3 MUST NOT delete registered cell dir without git meta, while deleting genuine stray") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  ignore(mgr_a.abandon_cell(c_w96.cell, reason="cleanup_w96"))
  ignore(mgr_a.reclaim_cell(c_w96.cell, reason="cleanup_w96"))

  // 4. W9.4 (Crashed collector takeover via reconcile) + W7.2 (Crash after salvage update-ref) + Dogfood #170 (Actual GC latency):
  //    Create a cell with dirty edits, abandon it, let Collector A claim it AND write refs/salvage/<cell>
  //    (committing the worktree so git status is clean!), then CRASH Collector A BEFORE sealing in SQLite!
  let c_crash = mgr_a.create_cell(task="w94-w72-crash", base=Some(base)).unwrap()
  ignore(host_write_file_strict(path_join(c_crash.path, "rescued.mbt"), "pub fn saved() -> Int { 999 }\n"))
  let c_cr_ab = mgr_a.abandon_cell(c_crash.cell, reason="agent_died").unwrap()
  // Advance 10 hours to also prove Dogfood #170 (reclaim latency != 10 hours!)
  ignore(mgr_a.db.advance_clock_ms(36_000_000L))
  let c_cr_cl = mgr_a.db.claim_for_reclaim(
    role="collector", cell_id=c_cr_ab.cell, expected_version=c_cr_ab.version,
    collector_id="col-A", reason="col_a_started", collector_lease_ms=Some(5_000L),
  ).unwrap()
  // Simulate Collector A running salvage (writing refs/salvage/<cell>) then crashing BEFORE SQLite seal!
  let (sref_a, _) = mgr_a.salvage_cell(c_crash.cell, c_crash.path, base, 52_428_800L).unwrap()
  match require_true(sref_a == Some("refs/salvage/" + c_crash.cell), "W7.2 setup: salvage ref created on disk") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  // Confirm SQLite still has salvage_ref=None and state=abandoned (crash before seal!)
  let pre_tk = mgr_a.db.get_cell(c_crash.cell).unwrap().unwrap()
  match require_true(pre_tk.state == "abandoned" && pre_tk.salvage_ref is None, "W7.2 setup: crash before SQLite seal") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // While col-A's collector lease is STILL LIVE, col-B's reconcile() MUST NOT steal or crash!
  let rec_live = mgr_b.reconcile(dry_run=false).unwrap()
  let still_a = mgr_b.db.get_cell(c_crash.cell).unwrap().unwrap()
  let w94_no_steal = still_a.collector_owner == Some("col-A") && still_a.collector_fence == c_cr_cl.collector_fence && still_a.state == "abandoned"
  match require_true(w94_no_steal, "W9.4: col-B reconcile must not displace active col-A: " + rec_live.to_json()) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Advance clock past col-A's 5s collector lease -> col-B's reconcile() MUST pass takeover=true,
  // advance monotonic fence (1 -> 2), recover refs/salvage/<cell> (W7.2!), and reclaim cleanly!
  ignore(mgr_b.db.advance_clock_ms(6_000L))
  let rec_tk = mgr_b.reconcile(dry_run=false).unwrap()
  let post_tk = mgr_b.db.get_cell(c_crash.cell).unwrap().unwrap()
  let w94_w72_ok = post_tk.state == "reclaimed" &&
    post_tk.collector_owner == Some("col-B") &&
    post_tk.collector_fence == 2L &&
    post_tk.salvage_ref == Some("refs/salvage/" + c_crash.cell) &&
    post_tk.salvage_expires_ms is Some(_) &&
    !path_exists(c_crash.path)
  match require_true(w94_w72_ok, "W9.4 + W7.2 recovery failed: " + post_tk.to_json() + " rec=" + rec_tk.to_json()) {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Verify W7.2 recovered salvage ref is STILL readable in hub AND properly expires after salvage TTL!
  let show_r = run_cmd(["git", "-C", mgr_b.hub_path, "show", "refs/salvage/" + c_crash.cell + ":rescued.mbt"]).stdout
  match require_true(str_index_of(show_r, "999") >= 0, "W7.2 recovered salvage ref intact in hub") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }
  ignore(mgr_b.db.advance_clock_ms(6_000L))
  let dropped_w72 = mgr_b.expire_salvage_refs().unwrap()
  let ref_gone = run_cmd(["git", "-C", mgr_b.hub_path, "show-ref", "--verify", "--quiet", "refs/salvage/" + c_crash.cell]).returncode != 0
  match require_true(dropped_w72.contains("refs/salvage/" + c_crash.cell) && ref_gone, "W7.2 recovered salvage ref expired & deleted cleanly") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Verify Dogfood #170: reclaim latency is ~6000ms (actual GC duration), NOT 36,000,000ms (10h lease age)!
  let counters = mgr_b.db.get_counters().unwrap()
  let max_lat = counters.get("reclaim_latency_max_ms").unwrap_or(999_999_999L)
  match require_true(max_lat >= 0L && max_lat < 60_000L, "Dogfood #170: max_latency_ms=" + max_lat.to_string() + " must reflect actual GC duration, not 10h lease age") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  // Verify Dogfood #190: immediate reclaim right after `land` succeeds without manual lease expiry!
  let c_land = mgr_b.create_cell(task="dogfood-190-land", base=Some(base)).unwrap()
  ignore(cell_commit_file(mgr_b, c_land, "landed.mbt", "pub fn ok() -> Int { 1 }\n", "landed").unwrap())
  ignore(mgr_b.supervisor_publish(c_land.cell).unwrap())
  let lr = mgr_b.land_candidate(c_land.cell, validator_cmd=["true"]).unwrap()
  let rec_imm = mgr_b.reclaim_cell(c_land.cell, reason="immediate_after_land").unwrap()
  match require_true(lr.status == "landed" && rec_imm.state == "reclaimed", "Dogfood #190: immediate reclaim after land") {
    Err(e) => { clean_gate_dir(lab); return Err(e) }; Ok(_) => ()
  }

  clean_gate_dir(lab)
  Ok(json_obj([
    ("dogfood_169_abandon_renew_verified", "true"),
    ("dogfood_170_actual_gc_latency_ms", max_lat.to_string()),
    ("dogfood_190_immediate_reclaim_after_land", "true"),
    ("status", @cells.json_str("PASS")),
    ("w7_2_salvage_crash_recovery_and_expiry", "true"),
    ("w7_3_starting_cell_grace_verified", "true"),
    ("w9_2_live_cell_prune_now_guard", "true"),
    ("w9_4_crashed_collector_takeover_fence_2", "true"),
    ("w9_6_row3_concurrent_create_protected", "true"),
  ]))
}

///|
fn run_verify_gates_cli(include_opus_regressions? : Bool = true) -> Int {
  let base_dir = gate_scratch_base()
  ignore(host_mkdir_p(base_dir))

  let suite : Array[(String, () -> Result[String, HostError])] = [
    ("appendix_walkthrough", verify_appendix_walkthrough),
    ("btrfs_cow_seeding", verify_btrfs_cow_seeding),
    ("gate_1_1000_concurrent_cells", fn() { verify_gate_1(count=1000) }),
    ("gate_2_sandbox_isolation_and_hook", verify_gate_2),
    ("gate_3_registry_lease_supervisor_kill", verify_gate_3),
    ("gate_4_reclaim_idempotency_daemon_kill", verify_gate_4),
    ("gate_5_reconciliation_all_7_rows", verify_gate_5),
    ("gate_6_object_store_convergence_and_cas", verify_gate_6),
    ("gate_7_salvage_and_retention_expiry", verify_gate_7),
    ("gate_8_admission_and_eviction_order", verify_gate_8),
    ("gate_9_randomized_fault_campaign", fn() { verify_gate_9(num_tasks=36) }),
    ("gate_10_p0_09_private_objects_strict_import", verify_gate_10_private_objects),
    ("gate_11_p0_03_p0_10_sandbox_val_slot_lock_tree_cas", verify_gate_11_validation_and_slot_lock),
    ("gate_12_p0_12_positive_cgroup_obs_and_io_error", verify_gate_12_positive_proc_observation),
    ("gate_13_p1_02_collector_fencing_and_journal", verify_gate_13_collector_fencing_and_journal),
  ]
  if include_opus_regressions {
    suite.push(("gate_14_opus_01b_gc_regressions_w73_w96_w94_w72_w92", verify_opus_01b_gc_regressions))
  }

  let t_all = ffi_mono_now_ms()
  let mut failed = 0
  let res_fields : Array[(String, String)] = []
  for pair in suite {
    let (name, func) = pair
    let t0 = ffi_mono_now_ms()
    match func() {
      Ok(rjson) => {
        let dt = ffi_mono_now_ms() - t0
        res_fields.push((name, rjson))
        println("[PASS] " + name + " (" + dt.to_string() + "ms)")
      }
      Err(e) => {
        failed = failed + 1
        let dt = ffi_mono_now_ms() - t0
        res_fields.push((name, json_obj([("error", @cells.json_str(e.tag() + ": " + e.message())), ("status", @cells.json_str("FAIL"))])))
        println("[FAIL] " + name + " (" + dt.to_string() + "ms): " + e.tag() + ": " + e.message())
      }
    }
  }

  clean_gate_dir(base_dir)
  clean_gate_dir(gate_cow_lab())

  let summary = json_obj([
    ("failed", failed.to_string()),
    ("passed", (suite.length() - failed).to_string()),
    ("results", json_obj(res_fields)),
    ("total", suite.length().to_string()),
    ("total_wall_ms", (ffi_mono_now_ms() - t_all).to_string()),
  ])
  println(summary)
  if failed == 0 { 0 } else { 1 }
}
