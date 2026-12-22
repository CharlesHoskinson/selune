///|
/// Pure MoonBit Live Stepwise Conformance Suite:
/// Real `libs/cells/cmd/` Native Controller <-> `spec/cell_lifecycle.qnt` (P1-03).
/// Replaces `libs/cells/runner/test_cell_conformance.py` with zero Python dependency!
///
/// Covers:
/// - Restart-fresh `HostStateProjector` reading ONLY durable Git + SQLite RO + FS + Cgroup state
/// - Exact 1:1 evaluation of all 10 named safety invariants + `invAllSafety`
/// - Part A: 5 live controller scenarios (Scenarios 1-4 verified inside `quint test --out-itf`;
///   Scenario 5 monolithic `run_supervised_cell` + `land_candidate` + crash-mid-reclaim + `reconcile`)
/// - Part B: 8 real `quint run --mbt --out-itf` traces (5 witnesses + 3 random seeds) replayed live
/// - Part C: 3 negative controls proving BOTH MoonBit invariants AND `quint test` reject injected bugs!

///|
const CONF_UNMANAGED_WT : Int = 99
///|
const CONF_LEASE_TTL : Int = 2
///|
const CONF_SALVAGE_TTL : Int = 2
///|
const CONF_MAX_CLOCK : Int = 8
///|
const CONF_TICK_MS : Int64 = 600_000L

///|
fn find_spec_file(explicit_spec : String?) -> Result[String, HostError] {
  match explicit_spec {
    Some(p) if p.length() > 0 && path_is_file(p) => return Ok(path_abs(p))
    _ => ()
  }
  // Walk upward from CWD and from /proc/self/exe looking for spec/cell_lifecycle.qnt
  let starts = [host_getcwd(), path_dirname(host_self_exe())]
  for start in starts {
    let mut cur = path_abs(start)
    let mut depth = 0
    while depth < 12 {
      let cand = path_join(cur, "spec/cell_lifecycle.qnt")
      if path_is_file(cand) {
        return Ok(cand)
      }
      let parent = path_dirname(cur)
      if parent == cur {
        break
      }
      cur = parent
      depth = depth + 1
    }
  }
  Err(CellErr("could not locate spec/cell_lifecycle.qnt; pass --spec <path>"))
}

///|
fn mk_conf_lab(prefix : String) -> Result[String, HostError] {
  host_mkdtemp(choose_scratch_parent(), prefix)
}

///|
fn conf_seed_repo(hub_path : String) -> Result[String, HostError] {
  let tmp_seed = match mk_conf_lab("cell-conf-seed-") {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let res : Result[String, HostError] = {
    match run_cmd_checked(["git", "init", "-q", "-b", "main", tmp_seed]) {
      Err(e) => Err(e)
      Ok(_) => {
        ignore(run_cmd(["git", "-C", tmp_seed, "config", "user.name", "conformance-seed"]))
        ignore(run_cmd(["git", "-C", tmp_seed, "config", "user.email", "seed@local"]))
        ignore(host_write_file_strict(path_join(tmp_seed, "README.md"), "# Conformance Repo\n"))
        ignore(host_write_file_strict(path_join(tmp_seed, "shared.mbt"), "pub fn shared() -> Int { 0 }\n"))
        ignore(run_cmd(["git", "-C", tmp_seed, "add", "."]))
        ignore(run_cmd(["git", "-C", tmp_seed, "commit", "-q", "-m", "initial"]))
        match run_cmd_checked(["git", "-C", tmp_seed, "push", "-q", hub_path, "main:refs/heads/main"], env=[("CELL_ROLE", "queue")]) {
          Err(e) => Err(e)
          Ok(_) =>
            match run_cmd_checked(["git", "-C", hub_path, "rev-parse", "refs/heads/main"]) {
              Ok(r) => Ok(str_trim(r.stdout))
              Err(e) => Err(e)
            }
        }
      }
    }
  }
  ignore(host_rm_rf(tmp_seed))
  res
}

///|
fn add_unmanaged_human_worktree(hub_path : String, wt_path : String, base_oid : String) -> Result[Unit, HostError] {
  match run_cmd_checked(
    ["git", "-c", "core.hooksPath=/dev/null", "-C", hub_path, "worktree", "add", "-q", "--detach", wt_path, base_oid],
    env=[("CELL_ROLE", "supervisor")],
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ignore(host_write_file_strict(path_join(wt_path, "human_notes.txt"), "do not touch\n"))
  Ok(())
}

// ============================================================================
// Real On-Disk Cgroup v2 Fixture FS
// ============================================================================

///|
struct CgroupFixtureFS {
  app_slice_dir : String
  unit_namespace : String
}

///|
fn CgroupFixtureFS::new(base_dir : String, unit_namespace : String) -> CgroupFixtureFS {
  let d = path_join(base_dir, "fake_app.slice")
  ignore(host_mkdir_p(d))
  { app_slice_dir: d, unit_namespace }
}

///|
fn CgroupFixtureFS::unit_dir(self : CgroupFixtureFS, cell_id : String) -> String {
  path_join(self.app_slice_dir, @cells.cell_cgroup_unit(cell_id, unit_namespace=self.unit_namespace))
}

///|
fn CgroupFixtureFS::set_populated(self : CgroupFixtureFS, cell_id : String, pid? : Int = 99991) -> Unit {
  let d = self.unit_dir(cell_id)
  ignore(host_mkdir_p(d))
  ignore(host_write_file_strict(path_join(d, "cgroup.procs"), pid.to_string() + "\n"))
  ignore(host_write_file_strict(path_join(d, "cgroup.events"), "populated 1\nfrozen 0\n"))
}

///|
fn CgroupFixtureFS::set_empty(self : CgroupFixtureFS, cell_id : String) -> Unit {
  let d = self.unit_dir(cell_id)
  ignore(host_mkdir_p(d))
  ignore(host_write_file_strict(path_join(d, "cgroup.procs"), ""))
  ignore(host_write_file_strict(path_join(d, "cgroup.events"), "populated 0\nfrozen 0\n"))
}

///|
fn CgroupFixtureFS::set_absent(self : CgroupFixtureFS, cell_id : String) -> Unit {
  let d = self.unit_dir(cell_id)
  if path_is_dir(d) {
    ignore(host_rm_rf(d))
  }
}

///|
fn CgroupFixtureFS::set_malformed_error(self : CgroupFixtureFS, cell_id : String) -> Unit {
  let d = self.unit_dir(cell_id)
  ignore(host_mkdir_p(d))
  ignore(host_write_file_strict(path_join(d, "cgroup.procs"), ""))
  ignore(host_write_file_strict(path_join(d, "cgroup.events"), "populated \n"))
}

///|
fn CgroupFixtureFS::make_observer(self : CgroupFixtureFS) -> (String) -> @cells.CgroupObservation {
  fn(cell_id : String) -> @cells.CgroupObservation {
    observe_cgroup(cell_id, app_slice_dir=Some(self.app_slice_dir), unit_namespace=self.unit_namespace)
  }
}

// ============================================================================
// Projected Quint State Schema & 10 Safety Invariants
// ============================================================================

///|
#derive(Eq, Debug)
struct ProjHostWt {
  exists : Bool
  meta_exists : Bool
  locked : Bool
  has_marker : Bool
  quarantined : Bool
}

///|
#derive(Eq, Debug)
struct ProjCell {
  state : String
  version : Int
  collector_claimed : Bool
  collector_fence : Int
  base_rev : Int
  lease_expires : Int
  procs_alive : Bool
  proc_obs : String
  has_unsubmitted_edits : Bool
  committed_oid : Int
  candidate_ref_set : Bool
  salvage_ref_set : Bool
  salvage_expires : Int
  in_queue : Bool
  hold_active : Bool
  prep_head : Int
  validated_tree : Int
  git_landed : Bool
  landed : Bool
  conflict_returned : Bool
}

///|
fn empty_proj_wt() -> ProjHostWt {
  { exists: false, meta_exists: false, locked: false, has_marker: false, quarantined: false }
}

///|
fn empty_proj_cell() -> ProjCell {
  {
    state: "Unused", version: 0, collector_claimed: false, collector_fence: 0,
    base_rev: 0, lease_expires: 0, procs_alive: false, proc_obs: "ObsUnknown",
    has_unsubmitted_edits: false, committed_oid: 0, candidate_ref_set: false,
    salvage_ref_set: false, salvage_expires: 0, in_queue: false, hold_active: false,
    prep_head: 0, validated_tree: 0, git_landed: false, landed: false, conflict_returned: false,
  }
}

///|
#derive(Eq, Debug)
struct ProjectedState {
  clock : Int
  registry_healthy : Bool
  disk_pressure : Bool
  main_rev : Int
  main_history : Array[Int]
  val_slot_holder : Int
  submitted_work_ids : Array[Int]
  stale_cas_refusals : Int
  cells : Map[Int, ProjCell]
  host_wts : Map[Int, ProjHostWt]
}

///|
fn map_wire_state_to_quint(s : String) -> String {
  if s == "created" { "Created" }
  else if s == "running" { "Running" }
  else if s == "submitted" { "Submitted" }
  else if s == "abandoned" { "Abandoned" }
  else if s == "sealed" { "Sealed" }
  else if s == "reclaimed" { "Reclaimed" }
  else { "Unused" }
}

///|
fn quantize_ts(ts_ms : Int64?, base_wall_ms : Int64) -> Int {
  match ts_ms {
    None => 0
    Some(ts) => {
      let diff = ts - base_wall_ms
      if diff <= 0L {
        0
      } else {
        ((diff + CONF_TICK_MS / 2L) / CONF_TICK_MS).to_int()
      }
    }
  }
}

///|
fn sort_ints(arr : Array[Int]) -> Unit {
  let mut i = 1
  while i < arr.length() {
    let k = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > k {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = k
    i = i + 1
  }
}

///|
struct HostStateProjector {
  root_dir : String
  unmanaged_wt_path : String
  cgroup_fs : CgroupFixtureFS
  base_wall_ms : Int64
  slot_to_cell : Map[Int, String?]
  extra_hold_tx : Map[Int, Int]
}

///|
fn HostStateProjector::project(self : HostStateProjector) -> Result[ProjectedState, HostError] {
  // Brand-new manager instance simulating full restart with zero in-memory state!
  let mgr = WorktreeCellsManager::new(self.root_dir, cgroup_observer=Some(self.cgroup_fs.make_observer()))
  let snap = match mgr.db.read_ro_snapshot() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let meta = snap.meta
  let clock_off = meta_get_i64(meta, "clock_offset_ms", 0L)
  let clock = if clock_off <= 0L { 0 } else { ((clock_off + CONF_TICK_MS / 2L) / CONF_TICK_MS).to_int() }
  let now_ms = ffi_time_now_ms() + clock_off
  let registry_healthy = meta_get(meta, "healthy", "0") == "1"
  let disk_pressure = meta_get_i64(meta, "high_water_bytes", 10_737_418_240L) <= 1024L

  let rev_out = match run_cmd_checked(["git", "-C", mgr.hub_path, "rev-list", "--first-parent", "--reverse", "refs/heads/main"]) {
    Ok(r) => r.stdout
    Err(e) => return Err(e)
  }
  let oid_to_rev : Map[String, Int] = Map([])
  let mut main_rev = 0
  for ln in str_split_lines(rev_out) {
    let t = str_trim(ln)
    if t.length() > 0 {
      main_rev = main_rev + 1
      oid_to_rev.set(t, main_rev)
    }
  }
  let main_history : Array[Int] = []
  let mut ri = 1
  while ri <= main_rev { main_history.push(ri); ri = ri + 1 }

  let porcelain_by_path : Map[String, PorcelainWorktree] = Map([])
  for wt in mgr.parse_porcelain_worktrees().unwrap_or([]) {
    if !wt.bare {
      porcelain_by_path.set(path_norm(wt.path), wt)
    }
  }
  let trash_entries = if path_is_dir(mgr.trash_root) {
    host_listdir(mgr.trash_root).unwrap_or([])
  } else {
    []
  }

  let cell_to_slot : Map[String, Int] = Map([])
  for slot in [1, 2, 3] {
    match self.slot_to_cell.get(slot) {
      Some(Some(cid)) => cell_to_slot.set(cid, slot)
      _ => ()
    }
  }

  let mut val_slot_holder = 0
  for s in snap.slots {
    match s.holder {
      Some(h) if s.lease_expires_ms > now_ms && str_starts_with(h, "cell:") => {
        let h_cid = str_slice(h, 5, h.length())
        match cell_to_slot.get(h_cid) {
          Some(sl) => val_slot_holder = sl
          None => ()
        }
      }
      _ => ()
    }
  }

  let submitted_set : Map[Int, Bool] = Map([])
  let ever_started : Map[String, Bool] = Map([])
  for row in snap.audits {
    if row.action == "transition:submitted" {
      match cell_to_slot.get(row.cell) {
        Some(sl) => submitted_set.set(sl, true)
        None => ()
      }
    }
    if row.action == "transition:running" {
      ever_started.set(row.cell, true)
    }
  }
  let submitted_work_ids : Array[Int] = []
  submitted_set.each(fn(k, _) { submitted_work_ids.push(k) })
  sort_ints(submitted_work_ids)

  let mut stale_cas_refusals = 0
  let journal_by_key : Map[String, JournalOpRow] = Map([])
  for j in snap.journals {
    if j.op_type == "land" && j.phase == "cas_refused" {
      stale_cas_refusals = stale_cas_refusals + 1
    }
    journal_by_key.set(j.op_type + "|" + j.cell, j)
  }

  let projected_cells : Map[Int, ProjCell] = Map([])
  let projected_wts : Map[Int, ProjHostWt] = Map([])

  for slot in [1, 2, 3] {
    let cid_opt = match self.slot_to_cell.get(slot) {
      Some(o) => o
      None => None
    }
    let rec_opt = match cid_opt {
      Some(cid) => snap.cells.get(cid)
      None => None
    }
    match (cid_opt, rec_opt) {
      (Some(cid), Some(rec)) => {
        let q_entry = snap.queue.get(cid)
        let wt_path = path_norm(rec.path)
        let wt_meta_dir = path_join(path_join(mgr.hub_path, "worktrees"), cid)
        let wt_exists = path_is_dir(wt_path)
        let wt_meta_exists = path_is_dir(wt_meta_dir)
        let wt_locked = if wt_meta_exists { path_exists(path_join(wt_meta_dir, "locked")) } else { false }
        let wt_has_marker = path_exists(path_join(wt_meta_dir, "cell.marker.json")) ||
          (!wt_meta_exists && (rec.state == "sealed" || rec.state == "reclaimed"))
        let mut wt_quarantined = false
        for te in trash_entries {
          if str_starts_with(te, cid + ".") { wt_quarantined = true }
        }
        projected_wts.set(slot, {
          exists: wt_exists, meta_exists: wt_meta_exists, locked: wt_locked,
          has_marker: wt_has_marker, quarantined: wt_quarantined,
        })

        let q_state = map_wire_state_to_quint(rec.state)
        let sql_ver = rec.version.to_int() - self.extra_hold_tx.get(slot).unwrap_or(0)
        let collector_claimed = rec.collector_owner is Some(_)
        let collector_fence = rec.collector_fence.to_int()
        let base_rev = oid_to_rev.get(rec.base).unwrap_or(1)
        let lease_expires = quantize_ts(Some(rec.lease_expires_ms), self.base_wall_ms)

        let cand_res = run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "--verify", "refs/candidates/" + cid + "^{commit}"])
        let cand_ref_oid : String? = if cand_res.returncode == 0 { Some(str_trim(cand_res.stdout)) } else { None }
        let cand_ref_set = cand_ref_oid is Some(_)

        let salv_res = run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "--verify", "refs/salvage/" + cid + "^{commit}"])
        let salv_ref_oid : String? = if salv_res.returncode == 0 { Some(str_trim(salv_res.stdout)) } else { None }
        let salvage_ref_set = salv_ref_oid is Some(_)
        let salvage_expires = match rec.salvage_expires_ms {
          Some(s) if s > 0L => quantize_ts(Some(s), self.base_wall_ms)
          _ => 0
        }

        let mut real_commit_oid : String? = None
        match q_entry {
          Some(qe) if qe.commit_oid.length() > 0 => real_commit_oid = Some(qe.commit_oid)
          _ =>
            match rec.candidate {
              Some(c) if c.length() > 0 => real_commit_oid = Some(c)
              _ =>
                match cand_ref_oid {
                  Some(o) => real_commit_oid = Some(o)
                  None =>
                    if wt_exists {
                      let hr = run_cmd(["git", "-C", wt_path, "rev-parse", "HEAD"], env=mgr.cell_object_env(wt_path))
                      if hr.returncode == 0 {
                        let h = str_trim(hr.stdout)
                        if h.length() > 0 && h != rec.base && Some(h) != salv_ref_oid {
                          real_commit_oid = Some(h)
                        }
                      }
                    }
                }
            }
        }
        let has_commit = match real_commit_oid {
          Some(o) => o != rec.base
          None => false
        }
        let git_landed = match real_commit_oid {
          Some(o) if has_commit =>
            run_cmd(["git", "-C", mgr.hub_path, "merge-base", "--is-ancestor", o, "refs/heads/main"]).returncode == 0
          _ => false
        }
        let in_queue = match q_entry { Some(q) => q.status == "pending"; None => false }
        let landed = match q_entry { Some(q) => q.status == "landed"; None => false }
        let conflict_returned = match q_entry { Some(q) => q.status == "conflict"; None => false }

        let mut has_unsubmitted_edits = false
        if wt_exists && q_state != "Submitted" && q_state != "Sealed" && q_state != "Reclaimed" && !salvage_ref_set {
          let st = run_cmd(["git", "-C", wt_path, "status", "--porcelain", "--untracked-files=all"], env=mgr.cell_object_env(wt_path))
          if st.returncode == 0 {
            for ln in str_split_lines(st.stdout) {
              if ln.length() >= 4 {
                let mut rel = str_trim(str_slice(ln, 3, ln.length()))
                if rel.length() >= 2 && rel[0].to_int() == 34 && rel[rel.length() - 1].to_int() == 34 {
                  rel = str_slice(rel, 1, rel.length() - 1)
                }
                if rel.length() > 0 && !is_excluded_relpath(rel) {
                  has_unsubmitted_edits = true
                  break
                }
              }
            }
          }
        }

        let cg_obs = mgr.observe_cell_cgroup(cid)
        let r_phase = match journal_by_key.get("reclaim|" + cid) { Some(j) => j.phase; None => "" }
        let was_started = ever_started.get(cid) is Some(true)
        let (proc_obs, procs_alive) = match cg_obs {
          @cells.ObservationError(_) =>
            ("ObsError", was_started && q_state != "Submitted" && q_state != "Sealed" && q_state != "Reclaimed")
          _ if r_phase == "blocked_obs_error" =>
            ("ObsError", was_started && q_state != "Submitted" && q_state != "Sealed" && q_state != "Reclaimed")
          @cells.Populated(_) => ("ObsPopulated", true)
          _ =>
            if r_phase == "killed" || r_phase == "sealed" || r_phase == "quarantined" ||
              r_phase == "pruned" || r_phase == "completed" || q_state == "Sealed" || q_state == "Reclaimed" {
              ("ObsConfirmedDead", false)
            } else if !was_started {
              ("ObsUnknown", false)
            } else {
              ("ObsPopulated", false)
            }
        }

        let hold_active = match rec.hold_expires_ms {
          Some(exp) => now_ms < exp && wt_meta_exists && !wt_quarantined && q_state != "Reclaimed"
          None => false
        }

        let mut prep_head = 0
        let mut validated_tree_present = false
        match journal_by_key.get("prep|" + cid) {
          Some(pj) => {
            if pj.phase == "validating" || pj.phase == "validated" {
              match pj.expected_head {
                Some(eh) => prep_head = oid_to_rev.get(eh).unwrap_or(0)
                None => ()
              }
            }
            if (pj.phase == "validated" || pj.phase == "completed") {
              match pj.validated_tree {
                Some(vt) if vt.length() > 0 => validated_tree_present = true
                _ => ()
              }
            }
          }
          None => ()
        }

        projected_cells.set(slot, {
          state: q_state,
          version: sql_ver,
          collector_claimed,
          collector_fence,
          base_rev,
          lease_expires,
          procs_alive,
          proc_obs,
          has_unsubmitted_edits,
          committed_oid: if has_commit { slot * 100 + 1 } else { 0 },
          candidate_ref_set: cand_ref_set,
          salvage_ref_set,
          salvage_expires,
          in_queue,
          hold_active,
          prep_head,
          validated_tree: if validated_tree_present { slot * 100 + prep_head } else { 0 },
          git_landed,
          landed,
          conflict_returned,
        })
      }
      _ => {
        projected_cells.set(slot, empty_proj_cell())
        projected_wts.set(slot, empty_proj_wt())
      }
    }
  }

  let u_norm = path_norm(self.unmanaged_wt_path)
  let u_wt = porcelain_by_path.get(u_norm)
  let u_exists = path_is_dir(u_norm)
  let u_meta_name = path_basename(u_norm)
  let u_meta_dir = path_join(path_join(mgr.hub_path, "worktrees"), u_meta_name)
  let u_meta_exists = path_is_dir(u_meta_dir) || u_wt is Some(_)
  let u_locked = (match u_wt { Some(w) => w.locked; None => false }) ||
    (if path_is_dir(u_meta_dir) { path_exists(path_join(u_meta_dir, "locked")) } else { false })
  let u_has_marker = path_exists(path_join(u_meta_dir, "cell.marker.json"))
  let mut u_quarantined = false
  for te in trash_entries {
    if str_starts_with(te, u_meta_name + ".") { u_quarantined = true }
  }
  projected_wts.set(CONF_UNMANAGED_WT, {
    exists: u_exists, meta_exists: u_meta_exists, locked: u_locked,
    has_marker: u_has_marker, quarantined: u_quarantined,
  })

  Ok({
    clock,
    registry_healthy,
    disk_pressure,
    main_rev,
    main_history,
    val_slot_holder,
    submitted_work_ids,
    stale_cas_refusals,
    cells: projected_cells,
    host_wts: projected_wts,
  })
}

///|
fn proj_is_lease_live(rec : ProjCell, clock : Int) -> Bool {
  (rec.state == "Created" || rec.state == "Running") && !rec.collector_claimed && clock < rec.lease_expires
}

///|
/// Exact 1:1 MoonBit evaluator of all 10 named safety invariants + `invAllSafety` from `spec/cell_lifecycle.qnt`.
fn check_all_invariants(st : ProjectedState) -> (Bool, Array[String]) {
  let failed : Array[String] = []
  let mut inv1 = true
  let mut inv2 = true
  let mut inv3 = true
  let mut inv4 = true
  let mut inv8 = true
  let mut inv10 = true
  for c in [1, 2, 3] {
    let rc = st.cells.get(c).unwrap_or(empty_proj_cell())
    let wt = st.host_wts.get(c).unwrap_or(empty_proj_wt())
    if proj_is_lease_live(rc, st.clock) {
      if !(wt.exists && wt.meta_exists && wt.locked && !wt.quarantined) { inv1 = false }
    }
    if rc.state == "Created" || rc.state == "Running" || rc.state == "Submitted" || rc.state == "Abandoned" {
      if !(wt.meta_exists && !wt.quarantined) { inv2 = false }
    }
    if rc.state == "Sealed" || rc.state == "Reclaimed" {
      if !(rc.collector_claimed && rc.proc_obs == "ObsConfirmedDead" && !rc.procs_alive) { inv3 = false }
    }
    if rc.state == "Reclaimed" {
      if !(!rc.procs_alive && !wt.exists && !wt.meta_exists && !wt.locked && !wt.quarantined) { inv4 = false }
    }
    if rc.state == "Submitted" || rc.git_landed || rc.landed {
      if !(rc.committed_oid > 0) { inv8 = false }
    }
    if rc.collector_claimed {
      if !(rc.state != "Created" && rc.state != "Running" && rc.collector_fence >= 1) { inv10 = false }
    }
  }
  let hwt = st.host_wts.get(CONF_UNMANAGED_WT).unwrap_or(empty_proj_wt())
  let inv5 = hwt.exists && hwt.meta_exists && !hwt.has_marker && !hwt.quarantined
  let mut inv6 = true
  for c in st.submitted_work_ids {
    let rc = st.cells.get(c).unwrap_or(empty_proj_cell())
    if !(rc.candidate_ref_set || rc.git_landed || rc.landed || rc.conflict_returned) { inv6 = false }
  }
  let inv7 = st.main_rev == st.main_history.length() && st.main_rev >= 1
  let inv9 = st.val_slot_holder == 0 || (
    (st.val_slot_holder == 1 || st.val_slot_holder == 2 || st.val_slot_holder == 3) &&
    st.cells.get(st.val_slot_holder).unwrap_or(empty_proj_cell()).prep_head > 0 &&
    st.cells.get(st.val_slot_holder).unwrap_or(empty_proj_cell()).validated_tree == 0
  )

  if !inv1 { failed.push("invNeverDeleteLiveLease") }
  if !inv2 { failed.push("invNoDeleteBeforeSeal") }
  if !inv3 { failed.push("invProcsDeadOnceSealed") }
  if !inv4 { failed.push("invReclaimedClean") }
  if !inv5 { failed.push("invUnmanagedUntouched") }
  if !inv6 { failed.push("invSubmittedNeverLost") }
  if !inv7 { failed.push("invMonotonicMainCas") }
  if !inv8 { failed.push("invSubmittedHasCommit") }
  if !inv9 { failed.push("invExclusiveValSlot") }
  if !inv10 { failed.push("invFencedExcludesLiveLease") }
  (failed.length() == 0, failed)
}

// ============================================================================
// ITF JSON Decoding & Host-vs-Quint State Equality
// ============================================================================

///|
fn itf_int(j : Json) -> Int {
  match j {
    Number(n, ..) => n.to_int()
    Object(obj) =>
      match obj.get("#bigint") {
        Some(String(s)) => parse_int_strict(s).unwrap_or(0)
        _ => 0
      }
    _ => 0
  }
}

///|
fn itf_bool(j : Json) -> Bool {
  match j {
    True => true
    _ => false
  }
}

///|
fn itf_tag(j : Json) -> String {
  match j {
    String(s) => s
    Object(obj) =>
      match obj.get("tag") {
        Some(String(t)) => t
        _ => ""
      }
    _ => ""
  }
}

///|
fn itf_int_list(j : Json) -> Array[Int] {
  let out : Array[Int] = []
  match j {
    Array(arr) => for x in arr { out.push(itf_int(x)) }
    Object(obj) =>
      match obj.get("#set") {
        Some(Array(arr)) => {
          for x in arr { out.push(itf_int(x)) }
          sort_ints(out)
        }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
fn decode_itf_cell(j : Json) -> ProjCell {
  match j {
    Object(m) => {
      let gi = fn(k : String) -> Int { match m.get(k) { Some(v) => itf_int(v); None => 0 } }
      let gb = fn(k : String) -> Bool { match m.get(k) { Some(v) => itf_bool(v); None => false } }
      let gt = fn(k : String) -> String { match m.get(k) { Some(v) => itf_tag(v); None => "" } }
      {
        state: gt("state"),
        version: gi("version"),
        collector_claimed: gb("collectorClaimed"),
        collector_fence: gi("collectorFence"),
        base_rev: gi("baseRev"),
        lease_expires: gi("leaseExpires"),
        procs_alive: gb("procsAlive"),
        proc_obs: gt("procObs"),
        has_unsubmitted_edits: gb("hasUnsubmittedEdits"),
        committed_oid: gi("committedOid"),
        candidate_ref_set: gb("candidateRefSet"),
        salvage_ref_set: gb("salvageRefSet"),
        salvage_expires: gi("salvageExpires"),
        in_queue: gb("inQueue"),
        hold_active: gb("holdActive"),
        prep_head: gi("prepHead"),
        validated_tree: gi("validatedTree"),
        git_landed: gb("gitLanded"),
        landed: gb("landed"),
        conflict_returned: gb("conflictReturned"),
      }
    }
    _ => empty_proj_cell()
  }
}

///|
fn decode_itf_wt(j : Json) -> ProjHostWt {
  match j {
    Object(m) => {
      let gb = fn(k : String) -> Bool { match m.get(k) { Some(v) => itf_bool(v); None => false } }
      {
        exists: gb("exists"),
        meta_exists: gb("metaExists"),
        locked: gb("locked"),
        has_marker: gb("hasMarker"),
        quarantined: gb("quarantined"),
      }
    }
    _ => empty_proj_wt()
  }
}

///|
fn extract_quint_state(raw_state : Json) -> ProjectedState {
  let marker = "::cell_lifecycle_param::"
  let fields : Map[String, Json] = Map([])
  match raw_state {
    Object(m) =>
      m.each(fn(k, v) {
        let idx = str_index_of(k, marker)
        if idx >= 0 {
          fields.set(str_slice(k, idx + marker.length(), k.length()), v)
        }
      })
    _ => ()
  }
  let gi = fn(k : String) -> Int { match fields.get(k) { Some(v) => itf_int(v); None => 0 } }
  let gb = fn(k : String) -> Bool { match fields.get(k) { Some(v) => itf_bool(v); None => false } }
  let cells : Map[Int, ProjCell] = Map([])
  match fields.get("cells") {
    Some(Object(cm)) =>
      match cm.get("#map") {
        Some(Array(pairs)) =>
          for p in pairs {
            match p {
              Array(kv) if kv.length() == 2 => cells.set(itf_int(kv[0]), decode_itf_cell(kv[1]))
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  let host_wts : Map[Int, ProjHostWt] = Map([])
  match fields.get("hostWts") {
    Some(Object(wm)) =>
      match wm.get("#map") {
        Some(Array(pairs)) =>
          for p in pairs {
            match p {
              Array(kv) if kv.length() == 2 => host_wts.set(itf_int(kv[0]), decode_itf_wt(kv[1]))
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  let main_history = match fields.get("mainHistory") { Some(v) => itf_int_list(v); None => [] }
  let submitted_work_ids = match fields.get("submittedWorkIds") { Some(v) => itf_int_list(v); None => [] }
  {
    clock: gi("clock"),
    registry_healthy: gb("registryHealthy"),
    disk_pressure: gb("diskPressure"),
    main_rev: gi("mainRev"),
    main_history,
    val_slot_holder: gi("valSlotHolder"),
    submitted_work_ids,
    stale_cas_refusals: gi("staleCasRefusals"),
    cells,
    host_wts,
  }
}

///|
fn states_equal_for_conformance(proj : ProjectedState, qst : ProjectedState) -> Array[String] {
  let diffs : Array[String] = []
  if proj.clock != qst.clock { diffs.push("clock:" + proj.clock.to_string() + "!=" + qst.clock.to_string()) }
  if proj.registry_healthy != qst.registry_healthy { diffs.push("registryHealthy") }
  if proj.disk_pressure != qst.disk_pressure { diffs.push("diskPressure") }
  if proj.main_rev != qst.main_rev { diffs.push("mainRev:" + proj.main_rev.to_string() + "!=" + qst.main_rev.to_string()) }
  if proj.main_history != qst.main_history { diffs.push("mainHistory") }
  if proj.val_slot_holder != qst.val_slot_holder { diffs.push("valSlotHolder:" + proj.val_slot_holder.to_string() + "!=" + qst.val_slot_holder.to_string()) }
  if proj.submitted_work_ids != qst.submitted_work_ids { diffs.push("submittedWorkIds") }
  if proj.stale_cas_refusals != qst.stale_cas_refusals { diffs.push("staleCasRefusals") }
  for c in [1, 2, 3] {
    let pc = proj.cells.get(c).unwrap_or(empty_proj_cell())
    let qc = qst.cells.get(c).unwrap_or(empty_proj_cell())
    let pre = "cells[" + c.to_string() + "]."
    if pc.state != qc.state { diffs.push(pre + "state:" + pc.state + "!=" + qc.state) }
    if pc.version != qc.version { diffs.push(pre + "version:" + pc.version.to_string() + "!=" + qc.version.to_string()) }
    if pc.collector_claimed != qc.collector_claimed { diffs.push(pre + "collectorClaimed") }
    if pc.collector_fence != qc.collector_fence { diffs.push(pre + "collectorFence") }
    if pc.base_rev != qc.base_rev { diffs.push(pre + "baseRev") }
    if pc.lease_expires != qc.lease_expires { diffs.push(pre + "leaseExpires:" + pc.lease_expires.to_string() + "!=" + qc.lease_expires.to_string()) }
    if pc.procs_alive != qc.procs_alive { diffs.push(pre + "procsAlive") }
    if pc.proc_obs != qc.proc_obs { diffs.push(pre + "procObs:" + pc.proc_obs + "!=" + qc.proc_obs) }
    if pc.has_unsubmitted_edits != qc.has_unsubmitted_edits { diffs.push(pre + "hasUnsubmittedEdits") }
    if (pc.committed_oid > 0) != (qc.committed_oid > 0) { diffs.push(pre + "committedOid>0") }
    if pc.candidate_ref_set != qc.candidate_ref_set { diffs.push(pre + "candidateRefSet") }
    if pc.salvage_ref_set != qc.salvage_ref_set { diffs.push(pre + "salvageRefSet") }
    if pc.salvage_expires != qc.salvage_expires { diffs.push(pre + "salvageExpires") }
    if pc.in_queue != qc.in_queue { diffs.push(pre + "inQueue") }
    if pc.hold_active != qc.hold_active { diffs.push(pre + "holdActive") }
    if pc.prep_head != qc.prep_head { diffs.push(pre + "prepHead") }
    if (pc.validated_tree > 0) != (qc.validated_tree > 0) { diffs.push(pre + "validatedTree>0") }
    if pc.git_landed != qc.git_landed { diffs.push(pre + "gitLanded") }
    if pc.landed != qc.landed { diffs.push(pre + "landed") }
    if pc.conflict_returned != qc.conflict_returned { diffs.push(pre + "conflictReturned") }
  }
  for w in [1, 2, 3, CONF_UNMANAGED_WT] {
    let pw = proj.host_wts.get(w).unwrap_or(empty_proj_wt())
    let qw = qst.host_wts.get(w).unwrap_or(empty_proj_wt())
    if pw != qw {
      diffs.push("hostWts[" + w.to_string() + "]")
    }
  }
  diffs
}

// ============================================================================
// Direct `quint test` Verification
// ============================================================================

///|
struct ConformanceStep {
  action_expr : String
  projected_state : ProjectedState
  label : String
}

///|
fn verify_traces_with_quint(
  spec_file : String,
  traces : Array[(String, Array[ConformanceStep])],
  expect_pass? : Bool = true,
) -> Result[Bool, HostError] {
  let tmp_dir = match mk_conf_lab("cell-conf-qnt-") {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let res : Result[Bool, HostError] = {
    let spec_txt = match host_read_text_full(spec_file) {
      Ok(s) => s
      Err(e) => return { ignore(host_rm_rf(tmp_dir)); Err(CellErr("read spec failed: " + e)) }
    }
    ignore(host_write_file_strict(path_join(tmp_dir, "cell_lifecycle.qnt"), spec_txt))
    let lines : Array[String] = [
      "module live_cell_conformance_test {",
      "  import cell_lifecycle_param(",
      "    CELLS = Set(1, 2, 3),",
      "    UNMANAGED_WT = " + CONF_UNMANAGED_WT.to_string() + ",",
      "    LEASE_TTL = " + CONF_LEASE_TTL.to_string() + ",",
      "    SALVAGE_TTL = " + CONF_SALVAGE_TTL.to_string() + ",",
      "    MAX_CLOCK = " + CONF_MAX_CLOCK.to_string() + ",",
      "  ).* from \"./cell_lifecycle\"",
      "",
    ]
    for pair in traces {
      let (tname, steps) = pair
      lines.push("  run " + tname + "Test =")
      let mut idx = 0
      while idx < steps.length() {
        if idx == 0 {
          lines.push("    init.expect(invAllSafety)")
        } else {
          lines.push("      .then(" + steps[idx].action_expr + ").expect(invAllSafety)")
        }
        idx = idx + 1
      }
      lines.push("")
    }
    lines.push("}")
    let qnt_path = path_join(tmp_dir, "live_cell_conformance_test.qnt")
    let itf_pattern = path_join(tmp_dir, "out_{test}_{seq}.itf.json")
    ignore(host_write_file_strict(qnt_path, str_join(lines, "\n")))

    let cmd_res = run_cmd(
      ["quint", "test", "--backend=typescript", "--max-samples=1", "--out-itf=" + itf_pattern, qnt_path],
      timeout_ms=60_000,
    )
    if cmd_res.returncode != 0 {
      if expect_pass {
        Err(CellErr("quint test FAILED:\n" + cmd_res.stdout + "\n" + cmd_res.stderr))
      } else {
        Ok(false)
      }
    } else {
      let entries = host_listdir(tmp_dir).unwrap_or([])
      let mismatches : Array[String] = []
      for pair in traces {
        let (tname, steps) = pair
        let pref = "out_" + tname + "Test_"
        let mut found_file : String? = None
        for ent in entries {
          if str_starts_with(ent, pref) && str_ends_with(ent, ".itf.json") {
            found_file = Some(path_join(tmp_dir, ent))
            break
          }
        }
        match found_file {
          None => mismatches.push(tname + ": quint did not emit ITF trace")
          Some(fp) => {
            let txt = host_read_text_full(fp).unwrap_or("")
            try {
              let doc = @json.parse(txt)
              match doc {
                Object(obj) =>
                  match obj.get("states") {
                    Some(Array(q_states)) =>
                      if q_states.length() != steps.length() {
                        mismatches.push(tname + ": state count mismatch")
                      } else {
                        let mut idx = 0
                        while idx < steps.length() {
                          let qst = extract_quint_state(q_states[idx])
                          let diffs = states_equal_for_conformance(steps[idx].projected_state, qst)
                          if diffs.length() > 0 {
                            mismatches.push(tname + "[" + idx.to_string() + " " + steps[idx].label + " | " + steps[idx].action_expr + "]: " + str_join(diffs, "; "))
                          }
                          idx = idx + 1
                        }
                      }
                    _ => mismatches.push(tname + ": missing states array in ITF")
                  }
                _ => mismatches.push(tname + ": ITF root not object")
              }
            } catch {
              e => mismatches.push(tname + ": ITF parse error " + e.to_string())
            }
          }
        }
      }
      let ok = mismatches.length() == 0
      if expect_pass && !ok {
        Err(CellErr("Host-vs-Quint divergence:\n" + str_join(mismatches, "\n")))
      } else if !expect_pass && ok {
        Err(CellErr("Negative control unexpectedly passed Quint verification"))
      } else {
        Ok(ok)
      }
    }
  }
  ignore(host_rm_rf(tmp_dir))
  res
}

// ============================================================================
// LiveCellControllerDriver
// ============================================================================

///|
struct PrepInfo {
  expected_head : String
  new_commit : String
  tree_oid : String
  frozen : Array[(String, String)]
  mut receipt : HostValidationReceipt?
  mut land_op_id : String
}

///|
struct LiveCellControllerDriver {
  root_dir : String
  unmanaged_wt_path : String
  collector_id : String
  cgroup_fs : CgroupFixtureFS
  slot_to_cell : Map[Int, String?]
  extra_hold_tx : Map[Int, Int]
  slot_leases : Map[Int, ValidationSlotRow]
  prep_commits : Map[Int, PrepInfo]
  trash_paths : Map[Int, String]
  projector : HostStateProjector
  steps : Array[ConformanceStep]
}

///|
fn LiveCellControllerDriver::new(
  lab_dir : String,
  validation_pool_size? : Int = 1,
) -> Result[LiveCellControllerDriver, HostError] {
  let root_dir = path_join(lab_dir, "platform_root")
  let unmanaged_wt_path = path_join(lab_dir, "human_hand_wt")
  let collector_id = "collector-conformance-primary"
  ignore(host_mkdir_p(root_dir))
  let base_wall_ms = ffi_time_now_ms()
  let init_mgr = WorktreeCellsManager::new(root_dir, collector_id=Some(collector_id))
  let info = match init_mgr.init_hub(
    default_lease_ms=CONF_LEASE_TTL.to_int64() * CONF_TICK_MS,
    salvage_ttl_ms=CONF_SALVAGE_TTL.to_int64() * CONF_TICK_MS,
    validation_pool_size~,
    high_water_bytes=10_737_418_240L,
    max_cells=100,
  ) { Ok(i) => i; Err(e) => return Err(e) }
  let base_oid = match conf_seed_repo(init_mgr.hub_path) { Ok(b) => b; Err(e) => return Err(e) }
  match add_unmanaged_human_worktree(init_mgr.hub_path, unmanaged_wt_path, base_oid) { Err(e) => return Err(e); Ok(_) => () }
  let cgroup_fs = CgroupFixtureFS::new(lab_dir, info.unit_namespace)
  let slot_to_cell : Map[Int, String?] = Map([(1, None), (2, None), (3, None)])
  let extra_hold_tx : Map[Int, Int] = Map([(1, 0), (2, 0), (3, 0)])
  let projector : HostStateProjector = {
    root_dir, unmanaged_wt_path, cgroup_fs, base_wall_ms, slot_to_cell, extra_hold_tx,
  }
  let drv : LiveCellControllerDriver = {
    root_dir, unmanaged_wt_path, collector_id, cgroup_fs, slot_to_cell, extra_hold_tx,
    slot_leases: Map([]), prep_commits: Map([]), trash_paths: Map([]), projector, steps: [],
  }
  match drv.record("init", "init") { Err(e) => return Err(e); Ok(_) => () }
  Ok(drv)
}

///|
fn LiveCellControllerDriver::fresh_mgr(self : LiveCellControllerDriver) -> WorktreeCellsManager {
  WorktreeCellsManager::new(
    self.root_dir,
    collector_id=Some(self.collector_id),
    cgroup_observer=Some(self.cgroup_fs.make_observer()),
  )
}

///|
fn LiveCellControllerDriver::record(self : LiveCellControllerDriver, action_expr : String, label : String) -> Result[ProjectedState, HostError] {
  let proj = match self.projector.project() { Ok(p) => p; Err(e) => return Err(e) }
  let (ok, failed) = check_all_invariants(proj)
  if !ok {
    return Err(CellErr("Invariant violation after " + action_expr + " (" + label + "): " + str_join(failed, ",")))
  }
  self.steps.push({ action_expr, projected_state: proj, label })
  Ok(proj)
}

///|
fn LiveCellControllerDriver::cid(self : LiveCellControllerDriver, c : Int) -> String {
  match self.slot_to_cell.get(c) {
    Some(Some(id)) => id
    _ => ""
  }
}

///|
fn LiveCellControllerDriver::supervisor_create_cell(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let rec = match mgr.create_cell(task="conf-cell-" + c.to_string(), lease_ms=Some(CONF_LEASE_TTL.to_int64() * CONF_TICK_MS)) {
    Ok(r) => r; Err(e) => return Err(e)
  }
  self.slot_to_cell.set(c, Some(rec.cell))
  self.record("supervisorCreateCell(" + c.to_string() + ")", "create " + rec.cell)
}

///|
fn LiveCellControllerDriver::supervisor_start_running(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.transition(
    role="supervisor", cell_id=cid, expected_version=rec.version, target_state="running",
    lease_ms=Some(CONF_LEASE_TTL.to_int64() * CONF_TICK_MS), reason="start_running", cgroup_observed=true,
  ) { Err(e) => return Err(e); Ok(_) => () }
  self.cgroup_fs.set_populated(cid, pid=90000 + c)
  self.record("supervisorStartRunning(" + c.to_string() + ")", "running " + cid)
}

///|
fn LiveCellControllerDriver::supervisor_renew_lease(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.renew_lease(role="supervisor", cell_id=cid, expected_version=rec.version, lease_ms=Some(CONF_LEASE_TTL.to_int64() * CONF_TICK_MS)) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  self.record("supervisorRenewLease(" + c.to_string() + ")", "renew " + cid)
}

///|
fn LiveCellControllerDriver::agent_write_edits(
  self : LiveCellControllerDriver,
  c : Int,
  filename? : String? = None,
  body? : String? = None,
) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  let fname = filename.unwrap_or("unsubmitted_" + c.to_string() + ".mbt")
  let content = body.unwrap_or("// unsubmitted work for cell " + c.to_string() + "\npub fn draft_" + c.to_string() + "() -> Int { " + c.to_string() + " }\n")
  ignore(host_write_file_strict(path_join(rec.path, fname), content))
  self.record("agentWriteEdits(" + c.to_string() + ")", "edit " + cid)
}

///|
fn LiveCellControllerDriver::agent_local_commit(
  self : LiveCellControllerDriver,
  c : Int,
  conflict_shared? : Bool = false,
) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  if conflict_shared {
    ignore(host_write_file_strict(path_join(rec.path, "shared.mbt"), "pub fn shared() -> Int { " + (c * 111).to_string() + " }\n"))
  } else {
    ignore(host_write_file_strict(path_join(rec.path, "mod_" + c.to_string() + ".mbt"), "pub fn cell_" + c.to_string() + "() -> Int { " + c.to_string() + " }\n"))
  }
  let env = mgr.cell_object_env(rec.path)
  env.push(("GIT_AUTHOR_NAME", "cell-agent"))
  env.push(("GIT_AUTHOR_EMAIL", "agent@local"))
  env.push(("GIT_COMMITTER_NAME", "cell-agent"))
  env.push(("GIT_COMMITTER_EMAIL", "agent@local"))
  env.push(("CELL_ROLE", "agent"))
  match run_cmd_checked(["git", "-C", rec.path, "add", "-A"], env~) { Err(e) => return Err(e); Ok(_) => () }
  match run_cmd_checked(["git", "-C", rec.path, "-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "commit " + cid], env~) { Err(e) => return Err(e); Ok(_) => () }
  self.record("agentLocalCommit(" + c.to_string() + ")", "local_commit " + cid)
}

///|
fn LiveCellControllerDriver::supervisor_publish_ref(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  match mgr.verify_supervisor_boundary(cell_id=Some(cid)) { Err(e) => return Err(e); Ok(_) => () }
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  let commit_oid = str_trim(run_cmd(["git", "-C", rec.path, "rev-parse", "HEAD"], env=mgr.cell_object_env(rec.path)).stdout)
  ignore(mgr.db.record_journal(op_id="submit-" + cid, op_type="submit", cell=cid, phase="importing", target_commit=Some(commit_oid)))
  match mgr.import_cell_objects_to_hub(rec.path, commit_oid, rec.base) { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="submit-" + cid, op_type="submit", cell=cid, phase="ref_publishing", target_commit=Some(commit_oid)))
  match run_cmd_checked(@cells.build_publish_candidate_args(mgr.hub_path, cid, commit_oid), env=[("CELL_ROLE", "supervisor")]) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  self.record("supervisorPublishRef(" + c.to_string() + ")", "publish_ref " + cid)
}

///|
fn LiveCellControllerDriver::supervisor_commit_submit(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  let commit_oid = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", "refs/candidates/" + cid]).stdout)
  match mgr.db.transition(
    role="supervisor", cell_id=cid, expected_version=rec.version, target_state="submitted",
    candidate=Some(commit_oid), candidate_ref=Some("refs/candidates/" + cid), reason="supervisor_commit_submit",
  ) { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="submit-" + cid, op_type="submit", cell=cid, phase="completed", target_commit=Some(commit_oid)))
  self.cgroup_fs.set_empty(cid)
  self.record("supervisorCommitSubmit(" + c.to_string() + ")", "commit_submit " + cid)
}

///|
fn LiveCellControllerDriver::supervisor_abandon_on_crash(
  self : LiveCellControllerDriver,
  c : Int,
  place_hold? : Bool = false,
) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  let upd = match mgr.db.transition(role="supervisor", cell_id=cid, expected_version=rec.version, target_state="abandoned", reason="agent_crash") {
    Ok(u) => u; Err(e) => return Err(e)
  }
  if place_hold {
    match mgr.db.set_debug_hold(role="supervisor", cell_id=cid, expected_version=upd.version, hold_ms=20L * CONF_TICK_MS) {
      Err(e) => return Err(e); Ok(_) => ()
    }
    self.extra_hold_tx.set(c, self.extra_hold_tx.get(c).unwrap_or(0) + 1)
  }
  self.record("supervisorAbandonOnCrash(" + c.to_string() + ", " + (if place_hold { "true" } else { "false" }) + ")", "abandon " + cid)
}

///|
fn LiveCellControllerDriver::collector_claim_fence(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.claim_for_reclaim(role="collector", cell_id=cid, expected_version=rec.version, collector_id=mgr.collector_id, reason="collector_claim_fence") {
    Err(e) => return Err(e); Ok(_) => ()
  }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="claimed"))
  self.record("collectorClaimFence(" + c.to_string() + ")", "claim_fence " + cid)
}

///|
fn LiveCellControllerDriver::collector_observe_error(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  self.cgroup_fs.set_malformed_error(cid)
  let obs = kill_cell_cgroup(cid, observer=Some(fn(x) { mgr.observe_cell_cgroup(x) }), unit_namespace=mgr.unit_namespace())
  match require_true(obs is @cells.ObservationError(_), "expected observation_error") { Err(e) => return Err(e); Ok(_) => () }
  let blocked = match mgr.db.transition(
    role="collector", cell_id=cid, expected_version=rec.version, target_state="sealed",
    cgroup_observation=Some(obs), expected_fence=Some(rec.collector_fence), collector_id=Some(mgr.collector_id), reason="probe",
  ) { Err(ProcessObservationError(_)) => true; _ => false }
  match require_true(blocked, "seal MUST fail with ProcessObservationError") { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="blocked_obs_error"))
  self.record("collectorObserveError(" + c.to_string() + ")", "obs_error " + cid)
}

///|
fn LiveCellControllerDriver::collector_observe_dead(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  self.cgroup_fs.set_empty(cid)
  let obs = kill_cell_cgroup(cid, observer=Some(fn(x) { mgr.observe_cell_cgroup(x) }), unit_namespace=mgr.unit_namespace())
  match require_true(obs.is_confirmed_dead(), "expected confirmed dead") { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="killed"))
  self.record("collectorObserveDead(" + c.to_string() + ")", "obs_dead " + cid)
}

///|
fn LiveCellControllerDriver::collector_seal(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  let cfg = mgr.db.get_config().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  let obs = mgr.observe_cell_cgroup(cid)
  match require_true(obs.is_confirmed_dead(), "seal requires confirmed dead") { Err(e) => return Err(e); Ok(_) => () }
  let mut sref : String? = None
  let was_sub = rec.candidate is Some(_) || rec.state == "submitted"
  if !was_sub && rec.salvage_ref is None && path_is_dir(rec.path) {
    let (sr, _) = match mgr.salvage_cell(cid, rec.path, rec.base, meta_get_i64(cfg, "max_salvage_bytes", 52_428_800L)) {
      Ok(p) => p; Err(e) => return Err(e)
    }
    sref = sr
  }
  match mgr.db.transition(
    role="collector", cell_id=cid, expected_version=rec.version, target_state="sealed",
    cgroup_observation=Some(obs), expected_fence=Some(rec.collector_fence),
    collector_id=Some(mgr.collector_id), salvage_ref=sref, reason="collector_seal",
  ) { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="sealed"))
  self.record("collectorSeal(" + c.to_string() + ")", "seal " + cid)
}

///|
fn LiveCellControllerDriver::collector_quarantine(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  let wt_meta = path_join(path_join(mgr.hub_path, "worktrees"), cid)
  let lock_f = path_join(wt_meta, "locked")
  if path_exists(lock_f) {
    ignore(run_cmd(["git", "-C", mgr.hub_path, "worktree", "unlock", rec.path]))
    if path_exists(lock_f) { ignore(host_unlink(lock_f)) }
  }
  ignore(host_mkdir_p(mgr.trash_root))
  let dst = path_join(mgr.trash_root, cid + "." + ffi_getpid().to_string() + "." + ffi_time_now_ns().to_string())
  ignore(host_rename(rec.path, dst))
  self.trash_paths.set(c, dst)
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="quarantined"))
  self.record("collectorQuarantine(" + c.to_string() + ")", "quarantine " + cid)
}

///|
fn LiveCellControllerDriver::collector_prune_meta(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  let lock_f = path_join(path_join(path_join(mgr.hub_path, "worktrees"), cid), "locked")
  if path_exists(lock_f) { ignore(host_unlink(lock_f)) }
  match run_cmd_checked(["git", "-C", mgr.hub_path, "worktree", "prune"]) { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="pruned"))
  self.record("collectorPruneMeta(" + c.to_string() + ")", "prune_meta " + cid)
}

///|
fn LiveCellControllerDriver::collector_finish_reclaim(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=rec.collector_fence) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  match self.trash_paths.get(c) {
    Some(dst) => {
      self.trash_paths.remove(c)
      if path_exists(dst) { ignore(host_rm_rf(dst)) }
    }
    None =>
      for entry in host_listdir(mgr.trash_root).unwrap_or([]) {
        if str_starts_with(entry, cid + ".") {
          ignore(host_rm_rf(path_join(mgr.trash_root, entry)))
        }
      }
  }
  match mgr.db.transition(
    role="collector", cell_id=cid, expected_version=rec.version, target_state="reclaimed",
    expected_fence=Some(rec.collector_fence), collector_id=Some(mgr.collector_id), reason="collector_finish_reclaim",
  ) { Err(e) => return Err(e); Ok(_) => () }
  ignore(mgr.db.record_journal(op_id="reclaim-" + cid, op_type="reclaim", cell=cid, phase="completed"))
  self.cgroup_fs.set_absent(cid)
  self.record("collectorFinishReclaim(" + c.to_string() + ")", "reclaimed " + cid)
}

///|
fn LiveCellControllerDriver::collector_expire_salvage(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let dropped = match mgr.expire_salvage_refs() { Ok(d) => d; Err(e) => return Err(e) }
  match require_true(dropped.contains("refs/salvage/" + cid), "expected refs/salvage/" + cid + " dropped") {
    Err(e) => return Err(e); Ok(_) => ()
  }
  self.record("collectorExpireSalvage(" + c.to_string() + ")", "expire_salvage " + cid)
}

///|
fn LiveCellControllerDriver::queue_acquire_val_slot(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let frozen = match mgr.freeze_member_commits([cid]) { Ok(f) => f; Err(e) => return Err(e) }
  let frozen_oid = frozen[0].1
  let head = mgr.head_oid().unwrap()
  let mt = run_cmd(@cells.build_merge_tree_args(mgr.hub_path, head, frozen_oid))
  match require_true(mt.returncode == 0, "unexpected merge conflict preparing " + cid) { Err(e) => return Err(e); Ok(_) => () }
  let tree_oid = str_trim(str_split_lines(mt.stdout)[0])
  let q_env = [("GIT_AUTHOR_NAME", "merge-queue"), ("GIT_AUTHOR_EMAIL", "queue@local"), ("GIT_COMMITTER_NAME", "merge-queue"), ("GIT_COMMITTER_EMAIL", "queue@local")]
  let new_commit = str_trim(run_cmd(["git", "-C", mgr.hub_path, "commit-tree", tree_oid, "-p", head, "-p", frozen_oid, "-m", "land " + cid], env=q_env).stdout)
  let slot = match mgr.db.acquire_validation_slot(holder="cell:" + cid, commit_oid=new_commit, tree_oid~, lease_ms=10L * CONF_TICK_MS) {
    Ok(s) => s; Err(e) => return Err(e)
  }
  self.slot_leases.set(c, slot)
  self.prep_commits.set(c, { expected_head: head, new_commit, tree_oid, frozen, receipt: None, land_op_id: "" })
  ignore(mgr.db.record_journal(
    op_id="prep-" + cid, op_type="prep", cell=cid, phase="validating",
    expected_head=Some(head), target_commit=Some(new_commit), validated_tree=Some(""),
    members_json=Some(json_str_arr([cid])),
  ))
  self.record("queueAcquireValSlot(" + c.to_string() + ")", "acquire_val_slot " + cid)
}

///|
fn LiveCellControllerDriver::queue_finish_validation(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let slot = self.slot_leases.get(c).unwrap()
  self.slot_leases.remove(c)
  let prep = self.prep_commits.get(c).unwrap()
  ignore(mgr.db.release_validation_slot(slot_id=slot.slot_id, lease_token=slot.lease_token.unwrap_or("")))
  let receipt = match mgr.validate_commit_in_pool(
    prep.new_commit, ["/bin/sh", "-c", "test -f README.md"],
    member_cells=[cid], member_commits=Some(prep.frozen), holder=Some("cell:" + cid),
  ) { Ok(r) => r; Err(e) => return Err(e) }
  match require_true(receipt.sandboxed && receipt.passed, "validation failed: " + receipt.to_json()) { Err(e) => return Err(e); Ok(_) => () }
  prep.receipt = Some(receipt)
  ignore(mgr.db.record_journal(
    op_id="prep-" + cid, op_type="prep", cell=cid, phase="validated",
    expected_head=Some(prep.expected_head), target_commit=Some(prep.new_commit),
    validated_tree=Some(receipt.tree_oid), members_json=Some(json_str_arr([cid])),
    receipt_json=Some(receipt.to_json()),
  ))
  self.record("queueFinishValidation(" + c.to_string() + ")", "finish_val " + cid)
}

///|
fn LiveCellControllerDriver::queue_land_cas(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let prep = self.prep_commits.get(c).unwrap()
  let receipt = prep.receipt.unwrap()
  let actual_tree = str_trim(run_cmd(["git", "-C", mgr.hub_path, "rev-parse", prep.new_commit + "^{tree}"]).stdout)
  match require_true(actual_tree == receipt.tree_oid && actual_tree == prep.tree_oid, "tree mismatch") { Err(e) => return Err(e); Ok(_) => () }
  let op_id = "land-" + str_prefix(prep.new_commit, 12)
  ignore(mgr.db.record_journal(
    op_id~, op_type="land", cell=cid, phase="cas_pending",
    expected_head=Some(prep.expected_head), target_commit=Some(prep.new_commit),
    validated_tree=Some(actual_tree), members_json=Some(json_str_arr([cid])), receipt_json=Some(receipt.to_json()),
  ))
  let cas = run_cmd(@cells.build_cas_land_args(mgr.hub_path, prep.new_commit, prep.expected_head), env=[("CELL_ROLE", "queue")])
  if cas.returncode != 0 {
    ignore(mgr.db.record_journal(op_id~, op_type="land", cell=cid, phase="cas_refused"))
    return Err(StaleHeadCas("stale CAS on " + cid))
  }
  ignore(mgr.db.record_journal(op_id~, op_type="land", cell=cid, phase="git_landed", expected_head=Some(prep.expected_head), target_commit=Some(prep.new_commit), validated_tree=Some(actual_tree)))
  ignore(mgr.db.record_journal(op_id="prep-" + cid, op_type="prep", cell=cid, phase="completed", validated_tree=Some(actual_tree)))
  prep.land_op_id = op_id
  self.record("queueLandCas(" + c.to_string() + ")", "land_cas " + cid)
}

///|
fn LiveCellControllerDriver::queue_finalize_land(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let prep = self.prep_commits.get(c).unwrap()
  self.prep_commits.remove(c)
  let frozen_oid = prep.frozen[0].1
  match run_cmd_checked(["git", "-C", mgr.hub_path, "update-ref", "-d", "refs/candidates/" + cid, frozen_oid], env=[("CELL_ROLE", "queue")]) {
    Err(e) => return Err(e); Ok(_) => ()
  }
  ignore(mgr.db.set_queue_status(cid, "landed", frozen_oid))
  ignore(mgr.db.record_journal(op_id=prep.land_op_id, op_type="land", cell=cid, phase="completed"))
  self.record("queueFinalizeLand(" + c.to_string() + ")", "finalize_land " + cid)
}

///|
fn LiveCellControllerDriver::queue_stale_cas_refused(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let prep = self.prep_commits.get(c).unwrap()
  self.prep_commits.remove(c)
  match self.slot_leases.get(c) {
    Some(slot) => {
      self.slot_leases.remove(c)
      ignore(mgr.db.release_validation_slot(slot_id=slot.slot_id, lease_token=slot.lease_token.unwrap_or("")))
    }
    None => ()
  }
  match prep.receipt {
    Some(rcpt) => {
      let refused = match mgr.verify_and_cas_land(expected_head=prep.expected_head, new_commit=prep.new_commit, member_cells=[cid], receipt=rcpt) {
        Err(StaleHeadCas(_)) => true; _ => false
      }
      match require_true(refused, "expected StaleHeadCas") { Err(e) => return Err(e); Ok(_) => () }
    }
    None => {
      let cas = run_cmd(@cells.build_cas_land_args(mgr.hub_path, prep.new_commit, prep.expected_head), env=[("CELL_ROLE", "queue")])
      match require_true(cas.returncode != 0, "expected stale git update-ref refusal") { Err(e) => return Err(e); Ok(_) => () }
      ignore(mgr.db.record_journal(
        op_id="land-stale-" + cid + "-" + ffi_time_now_ns().to_string(), op_type="land", cell=cid, phase="cas_refused",
        expected_head=Some(prep.expected_head), target_commit=Some(prep.new_commit),
      ))
    }
  }
  ignore(mgr.db.record_journal(op_id="prep-" + cid, op_type="prep", cell=cid, phase="cleared"))
  self.record("queueStaleCasRefused(" + c.to_string() + ")", "stale_cas_refused " + cid)
}

///|
fn LiveCellControllerDriver::queue_reject_conflict(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  match self.slot_leases.get(c) {
    Some(slot) => {
      self.slot_leases.remove(c)
      ignore(mgr.db.release_validation_slot(slot_id=slot.slot_id, lease_token=slot.lease_token.unwrap_or("")))
    }
    None => ()
  }
  self.prep_commits.remove(c)
  ignore(mgr.db.record_journal(op_id="prep-" + cid, op_type="prep", cell=cid, phase="cleared"))
  let qe = mgr.db.get_queue_entry(cid).unwrap().unwrap()
  ignore(run_cmd(["git", "-C", mgr.hub_path, "update-ref", "-d", "refs/candidates/" + cid, qe.commit_oid], env=[("CELL_ROLE", "queue")]))
  ignore(mgr.db.set_queue_status(cid, "conflict", qe.commit_oid))
  self.record("queueRejectConflict(" + c.to_string() + ")", "reject_conflict " + cid)
}

///|
fn LiveCellControllerDriver::host_missing_dir_fault(self : LiveCellControllerDriver, c : Int) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  let cid = self.cid(c)
  let rec = mgr.db.get_cell(cid).unwrap().unwrap()
  ignore(host_rm_rf(rec.path))
  self.record("hostMissingDirFault(" + c.to_string() + ")", "missing_dir_fault " + cid)
}

///|
fn LiveCellControllerDriver::tick_clock(self : LiveCellControllerDriver) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  ignore(mgr.db.advance_clock_ms(CONF_TICK_MS))
  self.record("tickClock", "tick_clock")
}

///|
fn LiveCellControllerDriver::set_registry_health(self : LiveCellControllerDriver, healthy : Bool) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  ignore(mgr.db.set_meta("healthy", if healthy { "1" } else { "0" }))
  self.record("setRegistryHealth(" + (if healthy { "true" } else { "false" }) + ")", "healthy")
}

///|
fn LiveCellControllerDriver::set_disk_pressure(self : LiveCellControllerDriver, pressure : Bool) -> Result[ProjectedState, HostError] {
  let mgr = self.fresh_mgr()
  ignore(mgr.db.set_meta("high_water_bytes", if pressure { "1" } else { "10737418240" }))
  self.record("setDiskPressure(" + (if pressure { "true" } else { "false" }) + ")", "pressure")
}

///|
fn LiveCellControllerDriver::run_hub_gc_and_check(self : LiveCellControllerDriver) -> Result[Unit, HostError] {
  let before = match self.projector.project() { Ok(p) => p; Err(e) => return Err(e) }
  let mgr = self.fresh_mgr()
  match mgr.run_hub_gc(prune_now=true) { Err(e) => return Err(e); Ok(_) => () }
  let after = match self.projector.project() { Ok(p) => p; Err(e) => return Err(e) }
  let (ok, failed) = check_all_invariants(after)
  match require_true(ok, "invAllSafety failed after GC: " + str_join(failed, ",")) { Err(e) => return Err(e); Ok(_) => () }
  match require_true(after == before, "hub gc perturbed projected state") { Err(e) => return Err(e); Ok(_) => () }
  Ok(())
}

// ============================================================================
// Part A: 5 Live Controller Conformance Scenarios
// ============================================================================

///|
fn scenario_1_submit_reclaim_validate_land_gc() -> Result[Array[ConformanceStep], HostError] {
  let lab = match mk_conf_lab("cell-conf-s1-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Array[ConformanceStep], HostError] = {
    let drv = match LiveCellControllerDriver::new(lab) { Ok(d) => d; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
    ignore(match drv.supervisor_create_cell(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.supervisor_start_running(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.supervisor_renew_lease(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.agent_write_edits(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.agent_local_commit(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.supervisor_publish_ref(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.supervisor_commit_submit(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_claim_fence(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_observe_dead(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_seal(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_quarantine(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_prune_meta(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.collector_finish_reclaim(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.queue_acquire_val_slot(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.queue_finish_validation(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.queue_land_cas(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    ignore(match drv.queue_finalize_land(1) { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    match drv.run_hub_gc_and_check() { Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => () }
    let mgr = drv.fresh_mgr()
    let files = run_cmd(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", "main"]).stdout
    match require_true(str_index_of(files, "mod_1.mbt") >= 0 && host_read_text_full(path_join(drv.unmanaged_wt_path, "human_notes.txt")).unwrap_or("") == "do not touch\n", "s1 landed & human intact") {
      Err(e) => Err(e)
      Ok(_) => Ok(drv.steps)
    }
  }
  ignore(host_rm_rf(lab))
  res
}

///|
fn scenario_2_missing_dir_obs_error_salvage_expire_gc() -> Result[Array[ConformanceStep], HostError] {
  let lab = match mk_conf_lab("cell-conf-s2-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Array[ConformanceStep], HostError] = {
    let drv = match LiveCellControllerDriver::new(lab) { Ok(d) => d; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
    ignore(drv.supervisor_create_cell(1).unwrap())
    ignore(drv.supervisor_start_running(1).unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.collector_claim_fence(1).unwrap())
    ignore(drv.host_missing_dir_fault(1).unwrap())
    ignore(drv.collector_observe_error(1).unwrap())
    ignore(drv.collector_observe_dead(1).unwrap())
    ignore(drv.collector_seal(1).unwrap())
    ignore(drv.collector_prune_meta(1).unwrap())
    ignore(drv.collector_finish_reclaim(1).unwrap())

    ignore(drv.supervisor_create_cell(2).unwrap())
    ignore(drv.supervisor_start_running(2).unwrap())
    ignore(drv.agent_write_edits(2, filename=Some("unsaved_work.mbt"), body=Some("pub fn rescued() -> Int { 777 }\n")).unwrap())
    ignore(drv.supervisor_abandon_on_crash(2, place_hold=false).unwrap())
    ignore(drv.collector_claim_fence(2).unwrap())
    ignore(drv.collector_observe_dead(2).unwrap())
    ignore(drv.collector_seal(2).unwrap())
    let mgr = drv.fresh_mgr()
    let sfiles = run_cmd(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", "refs/salvage/" + drv.cid(2)]).stdout
    match require_true(str_index_of(sfiles, "unsaved_work.mbt") >= 0, "salvage holds rescued file") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(drv.collector_quarantine(2).unwrap())
    ignore(drv.collector_prune_meta(2).unwrap())
    ignore(drv.collector_finish_reclaim(2).unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.collector_expire_salvage(2).unwrap())
    match drv.run_hub_gc_and_check() { Err(e) => Err(e); Ok(_) => Ok(drv.steps) }
  }
  ignore(host_rm_rf(lab))
  res
}

///|
fn scenario_3_registry_outage_collector_fence() -> Result[Array[ConformanceStep], HostError] {
  let lab = match mk_conf_lab("cell-conf-s3-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Array[ConformanceStep], HostError] = {
    let drv = match LiveCellControllerDriver::new(lab) { Ok(d) => d; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
    ignore(drv.supervisor_create_cell(1).unwrap())
    ignore(drv.supervisor_start_running(1).unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.tick_clock().unwrap())
    ignore(drv.set_registry_health(false).unwrap())
    let mgr = drv.fresh_mgr()
    let cid1 = drv.cid(1)
    let ok_out = (mgr.create_cell(task="blocked") is Err(RegistryUnreachable(_))) &&
      (mgr.reclaim_cell(cid1) is Err(RegistryUnreachable(_))) &&
      (mgr.reconcile() is Err(RegistryUnreachable(_)))
    match require_true(ok_out, "all mutators fail closed during outage") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(drv.set_registry_health(true).unwrap())
    ignore(drv.collector_claim_fence(1).unwrap())
    let mgr2 = drv.fresh_mgr()
    let rec1 = mgr2.db.get_cell(cid1).unwrap().unwrap()
    let blk_r = match mgr2.db.renew_lease(role="supervisor", cell_id=cid1, expected_version=rec1.version) {
      Err(CollectorFenceMismatch(_)) | Err(InvalidTransition(_)) | Err(LeaseExpired(_)) => true
      _ => false
    }
    match require_true(blk_r, "late supervisor renew blocked after fence") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(drv.collector_observe_dead(1).unwrap())
    ignore(drv.collector_seal(1).unwrap())
    ignore(drv.collector_quarantine(1).unwrap())
    ignore(drv.collector_prune_meta(1).unwrap())
    ignore(drv.collector_finish_reclaim(1).unwrap())
    match drv.run_hub_gc_and_check() { Err(e) => Err(e); Ok(_) => Ok(drv.steps) }
  }
  ignore(host_rm_rf(lab))
  res
}

///|
fn scenario_4_exclusive_val_slot_stale_cas_conflict() -> Result[Array[ConformanceStep], HostError] {
  let lab = match mk_conf_lab("cell-conf-s4-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Array[ConformanceStep], HostError] = {
    let drv = match LiveCellControllerDriver::new(lab, validation_pool_size=1) { Ok(d) => d; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
    for c in [1, 2, 3] {
      ignore(drv.supervisor_create_cell(c).unwrap())
      ignore(drv.supervisor_start_running(c).unwrap())
    }
    ignore(drv.agent_local_commit(1, conflict_shared=false).unwrap())
    ignore(drv.agent_local_commit(2, conflict_shared=true).unwrap())
    ignore(drv.agent_local_commit(3, conflict_shared=true).unwrap())
    for c in [1, 2, 3] {
      ignore(drv.supervisor_publish_ref(c).unwrap())
      ignore(drv.supervisor_commit_submit(c).unwrap())
    }
    ignore(drv.queue_acquire_val_slot(1).unwrap())
    let busy = drv.fresh_mgr().db.acquire_validation_slot(
      holder="cell:other",
      commit_oid="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      tree_oid="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    ) is Err(ValidationSlotBusy(_))
    match require_true(busy, "second concurrent acquire must fail with ValidationSlotBusy") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(drv.queue_finish_validation(1).unwrap())
    ignore(drv.queue_acquire_val_slot(2).unwrap())
    ignore(drv.queue_finish_validation(2).unwrap())
    ignore(drv.queue_land_cas(2).unwrap())
    ignore(drv.queue_finalize_land(2).unwrap())
    ignore(drv.queue_stale_cas_refused(1).unwrap())
    ignore(drv.queue_acquire_val_slot(1).unwrap())
    ignore(drv.queue_finish_validation(1).unwrap())
    ignore(drv.queue_land_cas(1).unwrap())
    ignore(drv.queue_finalize_land(1).unwrap())
    let c3_res = drv.fresh_mgr().land_candidate(drv.cid(3), validator_cmd=["/bin/sh", "-c", "test -f README.md"]).unwrap()
    match require_true(c3_res.status == "conflict", "cell 3 textual conflict expected") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(drv.queue_reject_conflict(3).unwrap())
    for c in [1, 2, 3] {
      ignore(drv.collector_claim_fence(c).unwrap())
      ignore(drv.collector_observe_dead(c).unwrap())
      ignore(drv.collector_seal(c).unwrap())
      ignore(drv.collector_quarantine(c).unwrap())
      ignore(drv.collector_prune_meta(c).unwrap())
      ignore(drv.collector_finish_reclaim(c).unwrap())
    }
    match drv.run_hub_gc_and_check() { Err(e) => Err(e); Ok(_) => Ok(drv.steps) }
  }
  ignore(host_rm_rf(lab))
  res
}

///|
fn scenario_5_monolithic_and_crash_restart_reconcile() -> Result[Int, HostError] {
  let lab = match mk_conf_lab("cell-conf-s5-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Int, HostError] = {
    let root_dir = path_join(lab, "root")
    let human_wt = path_join(lab, "human_wt")
    ignore(host_mkdir_p(root_dir))
    let base_wall_ms = ffi_time_now_ms()
    let mgr0 = WorktreeCellsManager::new(root_dir)
    let info = mgr0.init_hub(default_lease_ms=CONF_LEASE_TTL.to_int64() * CONF_TICK_MS, salvage_ttl_ms=CONF_SALVAGE_TTL.to_int64() * CONF_TICK_MS).unwrap()
    let base_oid = conf_seed_repo(mgr0.hub_path).unwrap()
    ignore(add_unmanaged_human_worktree(mgr0.hub_path, human_wt, base_oid).unwrap())
    let cg_fs = CgroupFixtureFS::new(lab, info.unit_namespace)
    let slot_map : Map[Int, String?] = Map([(1, None), (2, None), (3, None)])
    let proj : HostStateProjector = {
      root_dir, unmanaged_wt_path: human_wt, cgroup_fs: cg_fs, base_wall_ms,
      slot_to_cell: slot_map, extra_hold_tx: Map([(1, 0), (2, 0), (3, 0)]),
    }
    fn chk(tag : String) -> Result[ProjectedState, HostError] {
      let st = match proj.project() { Ok(s) => s; Err(e) => return Err(e) }
      let (ok, failed) = check_all_invariants(st)
      if !ok { return Err(CellErr("s5 invariant failure at " + tag + ": " + str_join(failed, ","))) }
      Ok(st)
    }
    ignore(match chk("init") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    let mgr1 = WorktreeCellsManager::new(root_dir)
    let c1 = mgr1.create_cell(task="mono-s5-1").unwrap()
    slot_map.set(1, Some(c1.cell))
    ignore(match chk("after_create") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    let run_res = mgr1.run_supervised_cell(
      c1.cell,
      ["/bin/sh", "-c", "printf 'pub fn mono() -> Int { 42 }\\n' > mono.mbt && git add mono.mbt && git commit -q -m 'mono commit'"],
      auto_submit=true,
    ).unwrap()
    match require_true(run_res.returncode == 0 && run_res.state == "submitted", "s5 run_supervised_cell auto_submit") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    ignore(match chk("after_run") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    let mgr2 = WorktreeCellsManager::new(root_dir)
    let lr = mgr2.land_candidate(c1.cell, validator_cmd=["/bin/sh", "-c", "test -f README.md"]).unwrap()
    match require_true(lr.status == "landed", "s5 land_candidate") { Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => () }
    ignore(match chk("after_land") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })

    let mgr3 = WorktreeCellsManager::new(root_dir, collector_id=Some("collector-s5"), cgroup_observer=Some(cg_fs.make_observer()))
    cg_fs.set_empty(c1.cell)
    let r0 = mgr3.db.get_cell(c1.cell).unwrap().unwrap()
    let r1 = mgr3.db.claim_for_reclaim(role="collector", cell_id=c1.cell, expected_version=r0.version, collector_id=mgr3.collector_id).unwrap()
    let obs = mgr3.observe_cell_cgroup(c1.cell)
    let r2 = mgr3.db.transition(
      role="collector", cell_id=c1.cell, expected_version=r1.version, target_state="sealed",
      cgroup_observation=Some(obs), expected_fence=Some(r1.collector_fence), collector_id=Some(mgr3.collector_id),
    ).unwrap()
    ignore(run_cmd(["git", "-C", mgr3.hub_path, "worktree", "unlock", r2.path]))
    ignore(host_mkdir_p(mgr3.trash_root))
    ignore(host_rename(r2.path, path_join(mgr3.trash_root, c1.cell + ".crashed.1")))
    ignore(match chk("mid_reclaim_crash") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })

    let mgr4 = WorktreeCellsManager::new(root_dir, collector_id=Some("collector-s5"), cgroup_observer=Some(cg_fs.make_observer()))
    ignore(mgr4.reconcile().unwrap())
    let st_rec = match chk("after_reconcile") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
    match require_true(st_rec.cells.get(1).unwrap().state == "Reclaimed", "s5 crash recovered to Reclaimed") {
      Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
    }
    let mgr5 = WorktreeCellsManager::new(root_dir)
    ignore(mgr5.run_hub_gc(prune_now=true).unwrap())
    ignore(match chk("after_gc") { Ok(s) => s; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } })
    Ok(6)
  }
  ignore(host_rm_rf(lab))
  res
}

// ============================================================================
// Part B: Real `quint run --mbt --out-itf` Live Replay (8 Traces)
// ============================================================================

///|
fn extract_nondet_c(raw_state : Json) -> Int? {
  match raw_state {
    Object(obj) =>
      match obj.get("mbt::nondetPicks") {
        Some(Object(picks)) =>
          match picks.get("c") {
            Some(Object(co)) =>
              if co.get("tag") == Some(Json::string("Some")) {
                match co.get("value") {
                  Some(v) => Some(itf_int(v))
                  None => None
                }
              } else {
                None
              }
            _ => None
          }
        _ => None
      }
    _ => None
  }
}

///|
fn replay_itf_trace_live(doc : Json, label : String) -> Result[Int, HostError] {
  let raw_states = match doc {
    Object(o) =>
      match o.get("states") {
        Some(Array(a)) => a
        _ => return Err(CellErr("missing states array in ITF " + label))
      }
    _ => return Err(CellErr("ITF root not object in " + label))
  }
  let lab = match mk_conf_lab("cell-conf-itf-" + label + "-") { Ok(d) => d; Err(e) => return Err(e) }
  let res : Result[Int, HostError] = {
    let drv = match LiveCellControllerDriver::new(lab, validation_pool_size=1) {
      Ok(d) => d; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }
    }
    let q0 = extract_quint_state(raw_states[0])
    let d0 = states_equal_for_conformance(drv.steps[drv.steps.length() - 1].projected_state, q0)
    if d0.length() > 0 {
      return { ignore(host_rm_rf(lab)); Err(CellErr("[" + label + "] step 0 mismatch: " + str_join(d0, "; "))) }
    }
    let mut replayed = 1
    let mut idx = 1
    while idx < raw_states.length() {
      let rs = raw_states[idx]
      let action = match rs {
        Object(o) => match o.get("mbt::actionTaken") { Some(String(s)) => s; _ => "" }
        _ => ""
      }
      let c_opt = extract_nondet_c(rs)
      let c = c_opt.unwrap_or(0)
      let q_next = extract_quint_state(rs)
      let q_prev = extract_quint_state(raw_states[idx - 1])

      if action == "hostMissingDirFault" && c_opt is Some(cc_id) && q_prev.cells.get(cc_id).unwrap_or(empty_proj_cell()).has_unsubmitted_edits {
        break
      }
      if !q_prev.registry_healthy && str_starts_with(action, "queue") {
        if action == "queueAcquireValSlot" {
          let refused = drv.queue_acquire_val_slot(c) is Err(RegistryUnreachable(_))
          match require_true(refused, "strict fail-closed RegistryUnreachable on queueAcquireValSlot") {
            Err(e) => return { ignore(host_rm_rf(lab)); Err(e) }; Ok(_) => ()
          }
        }
        break
      }

      let step_res = if action == "supervisorCreateCell" { drv.supervisor_create_cell(c) }
        else if action == "supervisorStartRunning" { drv.supervisor_start_running(c) }
        else if action == "supervisorRenewLease" { drv.supervisor_renew_lease(c) }
        else if action == "agentWriteEdits" { drv.agent_write_edits(c) }
        else if action == "agentLocalCommit" { drv.agent_local_commit(c, conflict_shared=false) }
        else if action == "supervisorPublishRef" { drv.supervisor_publish_ref(c) }
        else if action == "supervisorCommitSubmit" { drv.supervisor_commit_submit(c) }
        else if action == "supervisorAbandonOnCrash" {
          drv.supervisor_abandon_on_crash(c, place_hold=q_next.cells.get(c).unwrap_or(empty_proj_cell()).hold_active)
        }
        else if action == "collectorClaimFence" { drv.collector_claim_fence(c) }
        else if action == "collectorObserveDead" { drv.collector_observe_dead(c) }
        else if action == "collectorObserveError" { drv.collector_observe_error(c) }
        else if action == "collectorSeal" { drv.collector_seal(c) }
        else if action == "collectorQuarantine" { drv.collector_quarantine(c) }
        else if action == "collectorPruneMeta" { drv.collector_prune_meta(c) }
        else if action == "collectorFinishReclaim" { drv.collector_finish_reclaim(c) }
        else if action == "collectorExpireSalvage" { drv.collector_expire_salvage(c) }
        else if action == "queueAcquireValSlot" { drv.queue_acquire_val_slot(c) }
        else if action == "queueFinishValidation" { drv.queue_finish_validation(c) }
        else if action == "queueLandCas" { drv.queue_land_cas(c) }
        else if action == "queueFinalizeLand" { drv.queue_finalize_land(c) }
        else if action == "queueStaleCasRefused" { drv.queue_stale_cas_refused(c) }
        else if action == "queueRejectConflict" { drv.queue_reject_conflict(c) }
        else if action == "hostMissingDirFault" { drv.host_missing_dir_fault(c) }
        else if action == "tickClock" { drv.tick_clock() }
        else if action == "setRegistryHealth" { drv.set_registry_health(q_next.registry_healthy) }
        else if action == "setDiskPressure" { drv.set_disk_pressure(q_next.disk_pressure) }
        else { Err(CellErr("unhandled Quint action: " + action)) }

      let proj = match step_res { Ok(p) => p; Err(e) => return { ignore(host_rm_rf(lab)); Err(e) } }
      let diffs = states_equal_for_conformance(proj, q_next)
      if diffs.length() > 0 {
        return {
          ignore(host_rm_rf(lab))
          Err(CellErr("[" + label + "] step " + idx.to_string() + " (" + action + ") divergence: " + str_join(diffs, "; ")))
        }
      }
      replayed = replayed + 1
      idx = idx + 1
    }
    Ok(replayed)
  }
  ignore(host_rm_rf(lab))
  res
}

///|
fn run_quint_itf_replay_suite(spec_file : String) -> Result[(Int, Int), HostError] {
  let itf_dir = match mk_conf_lab("cell-conf-itfs-") { Ok(d) => d; Err(e) => return Err(e) }
  let jobs : Array[(String, Int, Int, String?)] = [
    ("wit_landed_after_reclaim", 11, 35, Some("witLandedAfterReclaim")),
    ("wit_salvaged", 22, 30, Some("witSalvaged")),
    ("wit_obs_error_blocked", 33, 30, Some("witObsErrorBlocked")),
    ("wit_conflict_returned", 44, 30, Some("witConflictReturned")),
    ("wit_stale_cas_refused", 55, 35, Some("witStaleCasRefused")),
    ("rand_seed_101", 101, 20, None),
    ("rand_seed_202", 202, 20, None),
    ("rand_seed_303", 303, 20, None),
  ]
  let mut total_states = 0
  for job in jobs {
    let (name, seed, max_steps, witness) = job
    let out_itf = path_join(itf_dir, name + ".itf.json")
    let cmd : Array[String] = [
      "quint", "run", "--main=cell_lifecycle",
      "--seed=" + seed.to_string(),
      "--max-steps=" + max_steps.to_string(),
      "--mbt",
      "--out-itf=" + out_itf,
    ]
    match witness {
      Some(w) => { cmd.push("--max-samples=2000"); cmd.push("--invariant=not(" + w + ")") }
      None => cmd.push("--max-samples=1")
    }
    cmd.push(spec_file)
    ignore(run_cmd(cmd, timeout_ms=120_000))
    if !path_is_file(out_itf) {
      ignore(host_rm_rf(itf_dir))
      return Err(CellErr("quint run did not produce ITF trace for " + name))
    }
    let txt = host_read_text_full(out_itf).unwrap_or("")
    let doc = try {
      @json.parse(txt)
    } catch {
      e => { ignore(host_rm_rf(itf_dir)); return Err(CellErr("parse ITF failed: " + e.to_string())) }
    }
    let n = match replay_itf_trace_live(doc, name) {
      Ok(k) => k; Err(e) => { ignore(host_rm_rf(itf_dir)); return Err(e) }
    }
    if n < 2 {
      ignore(host_rm_rf(itf_dir))
      return Err(CellErr("trace " + name + " replayed too few states"))
    }
    total_states = total_states + n
  }
  ignore(host_rm_rf(itf_dir))
  Ok((jobs.length(), total_states))
}

// ============================================================================
// Part C: 3 Negative Controls (MoonBit Invariants + Real `quint test`)
// ============================================================================

///|
fn run_negative_controls(spec_file : String, baseline_steps : Array[ConformanceStep]) -> Result[Int, HostError] {
  // 1. Deleted unmanaged human worktree -> rejected by BOTH check_all_invariants AND quint test
  let lab1 = match mk_conf_lab("cell-conf-neg1-") { Ok(d) => d; Err(e) => return Err(e) }
  let drv1 = LiveCellControllerDriver::new(lab1).unwrap()
  ignore(host_rm_rf(drv1.unmanaged_wt_path))
  let bad_proj1 = drv1.projector.project().unwrap()
  let (ok1, failed1) = check_all_invariants(bad_proj1)
  let q1 = verify_traces_with_quint(spec_file, [("negUnmanagedDeleted", [{ action_expr: "init", projected_state: bad_proj1, label: "neg1" }])], expect_pass=false)
  ignore(host_rm_rf(lab1))
  match (ok1, failed1.contains("invUnmanagedUntouched"), q1) {
    (false, true, Ok(false)) => ()
    _ => return Err(CellErr("Negative control 1 failed to reject deleted unmanaged worktree"))
  }

  // 2. Corrupt SQLite directly to `sealed` under malformed cgroup.events -> rejected by BOTH!
  let lab2 = match mk_conf_lab("cell-conf-neg2-") { Ok(d) => d; Err(e) => return Err(e) }
  let drv2 = LiveCellControllerDriver::new(lab2).unwrap()
  ignore(drv2.supervisor_create_cell(1).unwrap())
  ignore(drv2.supervisor_start_running(1).unwrap())
  ignore(drv2.tick_clock().unwrap())
  ignore(drv2.tick_clock().unwrap())
  ignore(drv2.collector_claim_fence(1).unwrap())
  ignore(drv2.collector_observe_error(1).unwrap())
  ignore(drv2.fresh_mgr().db.exec_raw_param_text1("UPDATE cells SET state = 'sealed', version = version + 1 WHERE cell = ?", drv2.cid(1)))
  let bad_proj2 = drv2.projector.project().unwrap()
  let (ok2, failed2) = check_all_invariants(bad_proj2)
  let bad_trace2 : Array[ConformanceStep] = []
  for s in drv2.steps { bad_trace2.push(s) }
  bad_trace2.push({ action_expr: "collectorSeal(1)", projected_state: bad_proj2, label: "neg2" })
  let q2 = verify_traces_with_quint(spec_file, [("negSealUnderObsError", bad_trace2)], expect_pass=false)
  ignore(host_rm_rf(lab2))
  match (ok2, failed2.contains("invProcsDeadOnceSealed"), q2) {
    (false, true, Ok(false)) => ()
    _ => return Err(CellErr("Negative control 2 failed to reject seal under ObsError"))
  }

  // 3. Single-field projected mainRev drift -> rejected by `quint test`!
  let drifted : Array[ConformanceStep] = []
  let mut i = 0
  while i < baseline_steps.length() {
    let s = baseline_steps[i]
    if i == baseline_steps.length() - 1 {
      drifted.push({ ..s, projected_state: { ..s.projected_state, main_rev: s.projected_state.main_rev + 1 } })
    } else {
      drifted.push(s)
    }
    i = i + 1
  }
  let q3 = verify_traces_with_quint(spec_file, [("negMainRevDrift", drifted)], expect_pass=false)
  match q3 {
    Ok(false) => ()
    _ => return Err(CellErr("Negative control 3 failed to reject mainRev drift"))
  }
  Ok(3)
}

///|
fn run_test_conformance_cli(explicit_spec : String?) -> Int {
  let t0 = ffi_mono_now_ms()
  let spec_file = match find_spec_file(explicit_spec) {
    Ok(p) => p
    Err(e) => {
      println("[FAIL] " + e.message())
      return 1
    }
  }
  let live_traces : Array[(String, Array[ConformanceStep])] = []
  let scenarios : Array[(String, () -> Result[Array[ConformanceStep], HostError])] = [
    ("scenario1SubmitReclaimValidateLandGc", scenario_1_submit_reclaim_validate_land_gc),
    ("scenario2MissingDirObsErrorSalvageExpireGc", scenario_2_missing_dir_obs_error_salvage_expire_gc),
    ("scenario3RegistryOutageCollectorFence", scenario_3_registry_outage_collector_fence),
    ("scenario4ExclusiveValSlotStaleCasConflict", scenario_4_exclusive_val_slot_stale_cas_conflict),
  ]
  let mut total_live_steps = 0
  for pair in scenarios {
    let (name, func) = pair
    let ts = ffi_mono_now_ms()
    match func() {
      Ok(steps) => {
        total_live_steps = total_live_steps + steps.length()
        live_traces.push((name, steps))
        println("  [PASS] " + name + ": " + steps.length().to_string() + " post-durable-write restarted projections (" + (ffi_mono_now_ms() - ts).to_string() + "ms)")
      }
      Err(e) => {
        println("  [FAIL] " + name + ": " + e.tag() + ": " + e.message())
        return 1
      }
    }
  }

  let tq = ffi_mono_now_ms()
  match verify_traces_with_quint(spec_file, live_traces, expect_pass=true) {
    Ok(_) =>
      println("  [PASS] quint_stepwise_verification: 4/4 traces (" + total_live_steps.to_string() + " exact states) passed `quint test` (" + (ffi_mono_now_ms() - tq).to_string() + "ms)")
    Err(e) => {
      println("  [FAIL] quint_stepwise_verification: " + e.message())
      return 1
    }
  }

  let ts5 = ffi_mono_now_ms()
  let s5_chk = match scenario_5_monolithic_and_crash_restart_reconcile() {
    Ok(n) => {
      println("  [PASS] scenario5MonolithicAndCrashRestartReconcile: " + n.to_string() + " restarted checkpoints (" + (ffi_mono_now_ms() - ts5).to_string() + "ms)")
      n
    }
    Err(e) => {
      println("  [FAIL] scenario5MonolithicAndCrashRestartReconcile: " + e.message())
      return 1
    }
  }

  let tb = ffi_mono_now_ms()
  let (itf_cnt, itf_states) = match run_quint_itf_replay_suite(spec_file) {
    Ok(p) => {
      println("  [PASS] quint_itf_live_replay: " + p.0.to_string() + "/" + p.0.to_string() + " traces (" + p.1.to_string() + " states replayed live) (" + (ffi_mono_now_ms() - tb).to_string() + "ms)")
      p
    }
    Err(e) => {
      println("  [FAIL] quint_itf_live_replay: " + e.message())
      return 1
    }
  }

  let tc = ffi_mono_now_ms()
  let neg_cnt = match run_negative_controls(spec_file, live_traces[0].1) {
    Ok(n) => {
      println("  [PASS] negative_controls: " + n.to_string() + "/3 injected violations rejected by projector + quint (" + (ffi_mono_now_ms() - tc).to_string() + "ms)")
      n
    }
    Err(e) => {
      println("  [FAIL] negative_controls: " + e.message())
      return 1
    }
  }

  let report = json_obj([
    ("negative_controls_rejected", neg_cnt.to_string()),
    ("overall", @cells.json_str("PASS")),
    ("quint_itf_states_replayed", itf_states.to_string()),
    ("quint_itf_traces_replayed", itf_cnt.to_string()),
    ("quint_stepwise_states_checked", total_live_steps.to_string()),
    ("scenario5_checkpoints", s5_chk.to_string()),
    ("spec_file", @cells.json_str(spec_file)),
    ("total_elapsed_ms", (ffi_mono_now_ms() - t0).to_string()),
  ])
  println(report)
  0
}
