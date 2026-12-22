///|
/// Pure MoonBit 1.0 RC1 Host Orchestrator for Agent Worktree Cells.
/// Directly wired into the verified `@cells` model & `@proofs` kernels (closing W1.2).
/// Implements all P0-03, P0-09, P0-10, P0-12, P1-02 hardening + ALL 5 Opus 01b GC bug fixes
/// (`W7.3`/`W5.2`, `W9.6`, `W9.4`, `W7.2`, `W9.2`) + Dogfood #169 & #170.

///|
const DEFAULT_EXCLUDES_LEN : Int = 6

///|
fn default_excludes() -> Array[String] {
  [".cell_home/", ".cell_tmp/", ".cell_objects/", "_build/", "target/", ".mooncakes/"]
}

///|
fn is_excluded_relpath(rel : String) -> Bool {
  let exs = default_excludes()
  let mut i = 0
  while i < DEFAULT_EXCLUDES_LEN {
    let ex = exs[i]
    let bare = str_slice(ex, 0, ex.length() - 1)
    if rel == bare || str_starts_with(rel, ex) {
      return true
    }
    i = i + 1
  }
  false
}

// ============================================================================
// Positive Cgroup v2 Observation & Termination (P0-12 / F03)
// ============================================================================

///|
fn user_app_slice_cgroup_dir() -> String {
  let uid = ffi_getuid().to_string()
  "/sys/fs/cgroup/user.slice/user-" + uid + ".slice/user@" + uid + ".service/app.slice"
}

///|
fn cell_cgroup_path(
  cell_id : String,
  app_slice_dir? : String? = None,
  unit_namespace? : String = "",
) -> String {
  let base = match app_slice_dir {
    Some(d) => d
    None => user_app_slice_cgroup_dir()
  }
  path_join(base, @cells.cell_cgroup_unit(cell_id, unit_namespace~))
}

///|
/// Positively observe a cell's cgroup v2 directory (P0-12 / F03).
/// Returns verified `@cells.CgroupObservation` directly!
/// NEVER conflates missing/truncated/malformed/unreadable `cgroup.events` or `cgroup.procs`
/// with confirmed dead/empty!
fn observe_cgroup(
  cell_id : String,
  app_slice_dir? : String? = None,
  unit_namespace? : String = "",
) -> @cells.CgroupObservation {
  let app_slice = match app_slice_dir {
    Some(d) => d
    None => user_app_slice_cgroup_dir()
  }
  match host_lstat(app_slice) {
    Found(_) => ()
    NotFound => return @cells.ObservationError("app.slice missing: " + app_slice)
    OsErr(e) => return @cells.ObservationError("app.slice inaccessible errno=" + e.to_string())
  }

  let cg_path = cell_cgroup_path(cell_id, app_slice_dir=Some(app_slice), unit_namespace~)
  match host_lstat(cg_path) {
    NotFound => return @cells.ConfirmedAbsent
    OsErr(e) => return @cells.ObservationError("stat " + cg_path + " failed errno=" + e.to_string())
    Found(_) => ()
  }

  let procs_file = path_join(cg_path, "cgroup.procs")
  let raw_procs = match host_read_file_strict(procs_file) {
    ReadOk(s) => s
    ReadNoEnt =>
      if !path_exists(cg_path) {
        return @cells.ConfirmedAbsent
      } else {
        return @cells.ObservationError("cgroup.procs missing in live dir " + cg_path)
      }
    ReadErr(e) =>
      return @cells.ObservationError("read " + procs_file + " failed errno=" + e.to_string())
  }

  let mut pid_count = 0
  for raw_line in str_split_lines(raw_procs) {
    let tok = str_trim(raw_line)
    if tok.length() == 0 {
      continue
    }
    match parse_i64_strict(tok) {
      Some(pid) if pid > 0L => pid_count = pid_count + 1
      _ =>
        return @cells.ObservationError(
          "malformed cgroup.procs entry in " + procs_file + ": " + raw_line
        )
    }
  }
  if pid_count > 0 {
    return @cells.Populated(pid_count)
  }

  // P0-12: Require explicit `populated 0` in cgroup.events on existing cgroup dir!
  let events_file = path_join(cg_path, "cgroup.events")
  let raw_events = match host_read_file_strict(events_file) {
    ReadOk(s) => s
    ReadNoEnt =>
      if !path_exists(cg_path) {
        return @cells.ConfirmedAbsent
      } else {
        return @cells.ObservationError("cgroup.events missing in live dir " + cg_path)
      }
    ReadErr(e) =>
      return @cells.ObservationError("read " + events_file + " failed errno=" + e.to_string())
  }

  let mut populated_val : String? = None
  for raw_line in str_split_lines(raw_events) {
    let parts = str_split_ws(raw_line)
    if parts.length() == 0 {
      continue
    }
    if parts[0] == "populated" {
      if parts.length() != 2 || (parts[1] != "0" && parts[1] != "1") {
        return @cells.ObservationError(
          "malformed populated field in " + events_file + ": " + raw_line
        )
      }
      populated_val = Some(parts[1])
      break
    }
  }

  match populated_val {
    Some("1") => @cells.Populated(1)
    Some("0") => @cells.ConfirmedEmpty
    _ =>
      if !path_exists(cg_path) {
        @cells.ConfirmedAbsent
      } else {
        @cells.ObservationError("incomplete cgroup.events (missing explicit 'populated 0') in " + events_file)
      }
  }
}

///|
fn kill_cell_cgroup(
  cell_id : String,
  timeout_ms? : Int = 10_000,
  observer? : ((String) -> @cells.CgroupObservation)? = None,
  unit_namespace? : String = "",
  app_slice_dir? : String? = None,
) -> @cells.CgroupObservation {
  let obs_fn : (String) -> @cells.CgroupObservation = match observer {
    Some(f) => f
    None => fn(cid) { observe_cgroup(cid, app_slice_dir~, unit_namespace~) }
  }
  let cg_path = cell_cgroup_path(cell_id, app_slice_dir~, unit_namespace~)
  let unit = @cells.cell_cgroup_unit(cell_id, unit_namespace~)
  let kill_file = path_join(cg_path, "cgroup.kill")
  let deadline = ffi_mono_now_ms() + timeout_ms.to_int64()
  while true {
    let obs = obs_fn(cell_id)
    match obs {
      @cells.ObservationError(_) => return obs
      @cells.ConfirmedAbsent | @cells.ConfirmedEmpty => {
        if obs == @cells.ConfirmedEmpty && path_exists(cg_path) {
          ignore(host_rmdir(cg_path))
        }
        return obs
      }
      @cells.Populated(_) => ()
    }
    if path_exists(kill_file) {
      ignore(host_write_file_strict(kill_file, "1\n", mode=0o600))
    } else {
      ignore(run_cmd(["systemctl", "--user", "kill", "--signal=SIGKILL", unit], timeout_ms=5_000))
    }
    if ffi_mono_now_ms() >= deadline {
      return obs_fn(cell_id)
    }
    ffi_sleep_ms(50)
  }
  obs_fn(cell_id)
}

// ============================================================================
// Structured Result Types
// ============================================================================

///|
pub struct PorcelainWorktree {
  path : String
  bare : Bool
  locked : Bool
  lock_reason : String
  prunable : Bool
}

///|
pub struct HostFinding {
  kind : String
  target : String
  action : String
  repaired : Bool
  detail : String?
  age_ms : Int64?
}

///|
fn HostFinding::to_json(self : HostFinding) -> String {
  let fields : Array[(String, String)] = [
    ("action", @cells.json_str(self.action)),
    ("kind", @cells.json_str(self.kind)),
    ("repaired", json_bool(self.repaired)),
    ("target", @cells.json_str(self.target)),
  ]
  match self.detail {
    Some(d) => fields.push(("detail", @cells.json_str(d)))
    None => ()
  }
  match self.age_ms {
    Some(a) => fields.push(("age_ms", a.to_string()))
    None => ()
  }
  json_obj(fields)
}

///|
pub struct ReconcileReport {
  dry_run : Bool
  findings : Array[HostFinding]
  expired_salvage_refs : Array[String]
}

///|
fn ReconcileReport::to_json(self : ReconcileReport) -> String {
  let fs : Array[String] = []
  for f in self.findings {
    fs.push(f.to_json())
  }
  json_obj([
    ("dry_run", json_bool(self.dry_run)),
    ("expired_salvage_refs", json_str_arr(self.expired_salvage_refs)),
    ("finding_count", self.findings.length().to_string()),
    ("findings", json_raw_arr(fs)),
  ])
}

///|
pub struct ReclaimResult {
  cell : String
  dry_run : Bool
  salvage_ref : String?
  collector_fence : Int64?
  steps : Array[String]
  state : String
}

///|
fn ReclaimResult::to_json(self : ReclaimResult) -> String {
  json_obj([
    ("cell", @cells.json_str(self.cell)),
    ("collector_fence", @cells.json_opt_i64(self.collector_fence)),
    ("dry_run", json_bool(self.dry_run)),
    ("salvage_ref", @cells.json_opt_str(self.salvage_ref)),
    ("state", @cells.json_str(self.state)),
    ("steps", json_str_arr(self.steps)),
  ])
}

///|
pub struct HostValidationReceipt {
  commit_oid : String
  tree_oid : String
  member_cells : Array[String]
  member_commits : Array[(String, String)]
  validator_cmd : Array[String]
  sandboxed : Bool
  passed : Bool
  timed_out : Bool
  returncode : Int
  slot_id : String
  lease_token : String
  receipt_digest : String
  output : String
}

///|
fn HostValidationReceipt::canonical_payload_json(self : HostValidationReceipt) -> String {
  let mc_arr : Array[String] = []
  for pair in self.member_commits {
    mc_arr.push("[" + @cells.json_str(pair.0) + "," + @cells.json_str(pair.1) + "]")
  }
  json_obj([
    ("commit_oid", @cells.json_str(self.commit_oid)),
    ("lease_token", @cells.json_str(self.lease_token)),
    ("member_cells", json_str_arr(self.member_cells)),
    ("member_commits", json_raw_arr(mc_arr)),
    ("passed", json_bool(self.passed)),
    ("returncode", self.returncode.to_string()),
    ("sandboxed", json_bool(self.sandboxed)),
    ("slot_id", @cells.json_str(self.slot_id)),
    ("timed_out", json_bool(self.timed_out)),
    ("tree_oid", @cells.json_str(self.tree_oid)),
    ("validator_cmd", json_str_arr(self.validator_cmd)),
  ])
}

///|
fn HostValidationReceipt::to_json(self : HostValidationReceipt) -> String {
  let mc_arr : Array[String] = []
  for pair in self.member_commits {
    mc_arr.push("[" + @cells.json_str(pair.0) + "," + @cells.json_str(pair.1) + "]")
  }
  json_obj([
    ("commit_oid", @cells.json_str(self.commit_oid)),
    ("lease_token", @cells.json_str(self.lease_token)),
    ("member_cells", json_str_arr(self.member_cells)),
    ("member_commits", json_raw_arr(mc_arr)),
    ("output", @cells.json_str(self.output)),
    ("passed", json_bool(self.passed)),
    ("receipt_digest", @cells.json_str(self.receipt_digest)),
    ("returncode", self.returncode.to_string()),
    ("sandboxed", json_bool(self.sandboxed)),
    ("slot_id", @cells.json_str(self.slot_id)),
    ("timed_out", json_bool(self.timed_out)),
    ("tree_oid", @cells.json_str(self.tree_oid)),
    ("validator_cmd", json_str_arr(self.validator_cmd)),
  ])
}

///|
pub struct LandResult {
  cell : String
  status : String
  head : String?
  detail : String?
  receipt : HostValidationReceipt?
  recreate_cell : String?
}

///|
fn LandResult::to_json(self : LandResult) -> String {
  let fields : Array[(String, String)] = [
    ("cell", @cells.json_str(self.cell)),
    ("status", @cells.json_str(self.status)),
  ]
  match self.head {
    Some(h) => fields.push(("head", @cells.json_str(h)))
    None => ()
  }
  match self.detail {
    Some(d) => fields.push(("detail", @cells.json_str(d)))
    None => ()
  }
  match self.receipt {
    Some(r) => fields.push(("receipt", r.to_json()))
    None => ()
  }
  match self.recreate_cell {
    Some(rc) => fields.push(("recreate_cell", @cells.json_str(rc)))
    None => ()
  }
  json_obj(fields)
}

///|
pub struct BatchResult {
  head : String
  landed : Array[String]
  conflicts : Array[String]
  validation_failed : Array[String]
  receipts : Array[HostValidationReceipt]
  failure_receipts : Array[HostValidationReceipt]
  frozen_members : Array[(String, String)]
  recreated_cells : Array[(String, String)]
}

///|
fn BatchResult::to_json(self : BatchResult) -> String {
  let rs : Array[String] = []
  for r in self.receipts {
    rs.push(r.to_json())
  }
  let frs : Array[String] = []
  for fr in self.failure_receipts {
    frs.push(fr.to_json())
  }
  let fms : Array[String] = []
  for pair in self.frozen_members {
    fms.push(
      json_obj([
        ("candidate_id", @cells.json_str(pair.0)),
        ("commit_sha", @cells.json_str(pair.1)),
      ])
    )
  }
  let recs : Array[String] = []
  for pair in self.recreated_cells {
    recs.push(
      json_obj([
        ("conflict_cell", @cells.json_str(pair.0)),
        ("fresh_cell", @cells.json_str(pair.1)),
      ])
    )
  }
  let fields : Array[(String, String)] = [
    ("conflicts", json_str_arr(self.conflicts)),
    ("failure_receipts", json_raw_arr(frs)),
    ("frozen_batch_receipt", json_raw_arr(fms)),
    ("head", @cells.json_str(self.head)),
    ("landed", json_str_arr(self.landed)),
    ("receipts", json_raw_arr(rs)),
    ("validation_failed", json_str_arr(self.validation_failed)),
  ]
  if recs.length() > 0 {
    fields.push(("recreated_cells", json_raw_arr(recs)))
  }
  json_obj(fields)
}

///|
pub struct EvictedItem {
  tier : String
  target : String
  bytes : Int64
  state : String?
}

///|
pub struct EvictReport {
  evicted : Array[EvictedItem]
  disk_before : Int64
  disk_after : Int64
  high_water : Int64
}

///|
fn EvictReport::to_json(self : EvictReport) -> String {
  let es : Array[String] = []
  for e in self.evicted {
    let fields : Array[(String, String)] = [
      ("bytes", e.bytes.to_string()),
      ("target", @cells.json_str(e.target)),
      ("tier", @cells.json_str(e.tier)),
    ]
    match e.state {
      Some(s) => fields.push(("state", @cells.json_str(s)))
      None => ()
    }
    es.push(json_obj(fields))
  }
  json_obj([
    ("disk_after", self.disk_after.to_string()),
    ("disk_before", self.disk_before.to_string()),
    ("evicted", json_raw_arr(es)),
    ("high_water", self.high_water.to_string()),
  ])
}

///|
pub struct SupervisedRunResult {
  cell : String
  returncode : Int
  state : String
  candidate : String?
  reason : String?
  stdout : String
  stderr : String
}

///|
fn SupervisedRunResult::to_json(self : SupervisedRunResult) -> String {
  let fields : Array[(String, String)] = [
    ("candidate", @cells.json_opt_str(self.candidate)),
    ("cell", @cells.json_str(self.cell)),
    ("returncode", self.returncode.to_string()),
    ("state", @cells.json_str(self.state)),
    ("stderr", @cells.json_str(self.stderr)),
    ("stdout", @cells.json_str(self.stdout)),
  ]
  match self.reason {
    Some(r) => fields.push(("reason", @cells.json_str(r)))
    None => ()
  }
  json_obj(fields)
}

///|
pub struct BoundaryInfo {
  verified : Bool
  supervisor_uid : Int
  supervisor_gid : Int
  worker_uid : Int
  worker_gid : Int
  boundary_mode : String
}

///|
fn BoundaryInfo::to_json(self : BoundaryInfo) -> String {
  json_obj([
    ("boundary_mode", @cells.json_str(self.boundary_mode)),
    ("supervisor_gid", self.supervisor_gid.to_string()),
    ("supervisor_uid", self.supervisor_uid.to_string()),
    ("verified", json_bool(self.verified)),
    ("worker_gid", self.worker_gid.to_string()),
    ("worker_uid", self.worker_uid.to_string()),
  ])
}

///|
pub struct InitHubInfo {
  hub_path : String
  cells_root : String
  trash_root : String
  registry_path : String
  unit_namespace : String
  boundary : BoundaryInfo
}

///|
fn InitHubInfo::to_json(self : InitHubInfo) -> String {
  json_obj([
    ("boundary", self.boundary.to_json()),
    ("cells_root", @cells.json_str(self.cells_root)),
    ("hub_path", @cells.json_str(self.hub_path)),
    ("registry_path", @cells.json_str(self.registry_path)),
    ("trash_root", @cells.json_str(self.trash_root)),
    ("unit_namespace", @cells.json_str(self.unit_namespace)),
  ])
}

// ============================================================================
// WorktreeCellsManager
// ============================================================================

///|
pub struct WorktreeCellsManager {
  root_dir : String
  hub_path : String
  cells_root : String
  trash_root : String
  validation_root : String
  registry_path : String
  collector_id : String
  mut explicit_unit_namespace : String
  default_unit_namespace : String
  custom_cgroup_observer : ((String) -> @cells.CgroupObservation)?
  worker_uid : Int?
  worker_gid : Int?
  use_userns : Bool
  db : CellRegistryDB
  supervisors : @cells.SupervisorMap
}

///|
fn WorktreeCellsManager::new(
  root_dir : String,
  collector_id? : String? = None,
  cgroup_observer? : ((String) -> @cells.CgroupObservation)? = None,
  unit_namespace? : String = "",
  worker_uid? : Int? = None,
  worker_gid? : Int? = None,
  use_userns? : Bool = true,
) -> WorktreeCellsManager {
  let abs_root = path_abs(root_dir)
  let hub_path = path_join(abs_root, "hub.git")
  let cells_root = path_join(abs_root, "cells")
  let trash_root = path_join(cells_root, ".trash")
  let validation_root = path_join(abs_root, "validation")
  let registry_path = path_join(abs_root, "registry.db")
  let cid = match collector_id {
    Some(c) if c.length() > 0 => c
    _ => "collector-" + ffi_getpid().to_string() + "-" + host_random_hex(4)
  }
  let def_ns = if unit_namespace.length() > 0 {
    unit_namespace
  } else {
    str_prefix(sha256_hex(hub_path), 10)
  }
  {
    root_dir: abs_root,
    hub_path,
    cells_root,
    trash_root,
    validation_root,
    registry_path,
    collector_id: cid,
    explicit_unit_namespace: unit_namespace,
    default_unit_namespace: def_ns,
    custom_cgroup_observer: cgroup_observer,
    worker_uid,
    worker_gid,
    use_userns,
    db: CellRegistryDB::new(registry_path),
    supervisors: @cells.SupervisorMap::new(),
  }
}

///|
/// Build a synchronized `@cells.CellRegistry` mirror from SQLite state so the CLI shares
/// `@cells.compute_roots`, `@cells.plan_reclaim`, `@cells.plan_eviction`,
/// `@cells.can_run_prune_now`, and `@cells.collect_metrics` (Gap 24 & Gap 83).
fn WorktreeCellsManager::build_model_registry(
  self : WorktreeCellsManager,
  cfg : Map[String, String],
  now_ms : Int64,
  recs : Array[DbCellRow],
  seed : String,
) -> @cells.CellRegistry {
  let model_cfg : @cells.HubConfig = {
    ..self.hub_config(),
    default_lease_ms: meta_get_i64(cfg, "default_lease_ms", 600_000L),
    startup_grace_ms: meta_get_i64(cfg, "startup_grace_ms", 3_000L),
    salvage_ttl_ms: meta_get_i64(cfg, "salvage_ttl_ms", 259_200_000L),
    candidate_orphan_grace_ms: meta_get_i64(cfg, "candidate_orphan_grace_ms", 300_000L),
    high_water_bytes: meta_get_i64(cfg, "high_water_bytes", 10_737_418_240L),
    max_cells: meta_get_i64(cfg, "max_cells", 2000L).to_int(),
    per_cell_max_bytes: meta_get_i64(cfg, "per_cell_max_bytes", 2_147_483_648L),
    max_salvage_bytes: meta_get_i64(cfg, "max_salvage_bytes", 52_428_800L),
  }
  let reg = @cells.CellRegistry::new(model_cfg, now_ms, seed)
  reg.set_healthy(meta_get(cfg, "healthy", "0") == "1")
  for r in recs {
    reg.records.set(r.cell, r.to_cell_record())
  }
  reg
}

///|
/// Locate the native `libs/validate/cmd` binary for optional delegated hermetic validation (Gap 25).
fn resolve_validate_runner_bin(override_bin? : String? = None) -> String? {
  match override_bin {
    Some(p) if p.length() > 0 && path_is_file(p) => return Some(p)
    _ => ()
  }
  match host_getenv("SELUNE_VALIDATE_BIN") {
    Some(p) if p.length() > 0 && path_is_file(p) => return Some(p)
    _ => ()
  }
  let rel_candidates = [
    "libs/validate/_build/native/release/build/hoskinson/agentic_validate/cmd/cmd.exe",
    "libs/validate/_build/native/debug/build/hoskinson/agentic_validate/cmd/cmd.exe",
    "../validate/_build/native/release/build/hoskinson/agentic_validate/cmd/cmd.exe",
    "../validate/_build/native/debug/build/hoskinson/agentic_validate/cmd/cmd.exe",
  ]
  let cwd = host_getcwd()
  for rel in rel_candidates {
    let p = path_norm(path_join(cwd, rel))
    if path_is_file(p) {
      return Some(p)
    }
  }
  let exe = host_self_exe()
  if exe.length() > 0 {
    let mut cur = path_dirname(exe)
    let mut depth = 0
    while depth < 8 && cur.length() > 1 {
      let cand_rel = path_norm(path_join(cur, "validate/_build/native/release/build/hoskinson/agentic_validate/cmd/cmd.exe"))
      if path_is_file(cand_rel) {
        return Some(cand_rel)
      }
      let cand_dbg = path_norm(path_join(cur, "validate/_build/native/debug/build/hoskinson/agentic_validate/cmd/cmd.exe"))
      if path_is_file(cand_dbg) {
        return Some(cand_dbg)
      }
      cur = path_dirname(cur)
      depth = depth + 1
    }
  }
  None
}

///|
fn WorktreeCellsManager::unit_namespace(self : WorktreeCellsManager) -> String {
  if self.explicit_unit_namespace.length() > 0 {
    return self.explicit_unit_namespace
  }
  match self.db.get_config() {
    Ok(cfg) => {
      let ns = meta_get(cfg, "unit_namespace", "")
      if ns.length() > 0 { ns } else { self.default_unit_namespace }
    }
    Err(_) => self.default_unit_namespace
  }
}

///|
fn WorktreeCellsManager::cgroup_unit_for(self : WorktreeCellsManager, cell_id : String) -> String {
  @cells.cell_cgroup_unit(cell_id, unit_namespace=self.unit_namespace())
}

///|
fn WorktreeCellsManager::observe_cell_cgroup(
  self : WorktreeCellsManager,
  cell_id : String,
) -> @cells.CgroupObservation {
  match self.custom_cgroup_observer {
    Some(f) => f(cell_id)
    None => observe_cgroup(cell_id, unit_namespace=self.unit_namespace())
  }
}

///|
fn WorktreeCellsManager::hub_config(self : WorktreeCellsManager) -> @cells.HubConfig {
  let base = @cells.HubConfig::default(self.hub_path, self.cells_root, self.trash_root)
  match self.db.get_config() {
    Ok(cfg) => {
      ..base,
      default_lease_ms: meta_get_i64(cfg, "default_lease_ms", base.default_lease_ms),
      renew_interval_ms: meta_get_i64(cfg, "renew_interval_ms", base.renew_interval_ms),
      startup_grace_ms: meta_get_i64(cfg, "startup_grace_ms", base.startup_grace_ms),
      salvage_ttl_ms: meta_get_i64(cfg, "salvage_ttl_ms", base.salvage_ttl_ms),
      candidate_orphan_grace_ms: meta_get_i64(cfg, "candidate_orphan_grace_ms", base.candidate_orphan_grace_ms),
      high_water_bytes: meta_get_i64(cfg, "high_water_bytes", base.high_water_bytes),
      max_cells: meta_get_i64(cfg, "max_cells", base.max_cells.to_int64()).to_int(),
      per_cell_max_bytes: meta_get_i64(cfg, "per_cell_max_bytes", base.per_cell_max_bytes),
      max_salvage_bytes: meta_get_i64(cfg, "max_salvage_bytes", base.max_salvage_bytes),
    }
    Err(_) => base
  }
}

///|
fn WorktreeCellsManager::provision_supervisor_boundary(
  self : WorktreeCellsManager,
  supervisor_uid? : Int = -1,
  supervisor_gid? : Int = -1,
  worker_uid? : Int = -1,
  worker_gid? : Int = -1,
) -> Result[BoundaryInfo, HostError] {
  let sup_u = if supervisor_uid < 0 { ffi_geteuid() } else { supervisor_uid }
  let sup_g = if supervisor_gid < 0 { ffi_getegid() } else { supervisor_gid }
  let wrk_u = if worker_uid >= 0 {
    worker_uid
  } else {
    match self.worker_uid {
      Some(w) => w
      None => if sup_u != 65534 { 65534 } else { 65533 }
    }
  }
  let wrk_g = if worker_gid >= 0 {
    worker_gid
  } else {
    match self.worker_gid {
      Some(w) => w
      None => if sup_g != 65534 { 65534 } else { 65533 }
    }
  }
  if wrk_u == sup_u {
    return Err(
      SupervisorBoundaryError(
        "worker_uid (" + wrk_u.to_string() + ") must differ from supervisor_uid (" + sup_u.to_string() + ")"
      )
    )
  }
  let mode_name = if self.use_userns { "userns_and_ro_bind" } else { "unix_account_and_ro_bind" }
  let protected_dirs = [
    self.hub_path,
    path_join(self.hub_path, "objects"),
    path_join(self.hub_path, "refs"),
    path_join(self.hub_path, "hooks"),
  ]
  for d in protected_dirs {
    if path_is_dir(d) && !path_is_symlink(d) {
      ignore(host_chmod(d, 0o700))
    }
  }
  let db_files = [self.registry_path, self.registry_path + "-wal", self.registry_path + "-shm"]
  for f in db_files {
    if path_is_file(f) && !path_is_symlink(f) {
      ignore(host_chmod(f, 0o600))
    }
  }
  if path_is_file(self.registry_path) {
    ignore(self.db.set_meta("supervisor_uid", sup_u.to_string()))
    ignore(self.db.set_meta("supervisor_gid", sup_g.to_string()))
    ignore(self.db.set_meta("worker_uid", wrk_u.to_string()))
    ignore(self.db.set_meta("worker_gid", wrk_g.to_string()))
    ignore(self.db.set_meta("boundary_mode", mode_name))
  }
  Ok({
    verified: true,
    supervisor_uid: sup_u,
    supervisor_gid: sup_g,
    worker_uid: wrk_u,
    worker_gid: wrk_g,
    boundary_mode: mode_name,
  })
}

///|
fn WorktreeCellsManager::verify_supervisor_boundary(
  self : WorktreeCellsManager,
  cell_id? : String? = None,
  expected_supervisor_uid? : Int? = None,
  require_distinct_worker_uid? : Bool = true,
) -> Result[BoundaryInfo, HostError] {
  match host_getenv("CELL_ROLE") {
    Some("agent") =>
      return Err(SupervisorBoundaryError("refusing supervisor operation from CELL_ROLE=agent context"))
    _ => ()
  }
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let uid = ffi_getuid()
  let euid = ffi_geteuid()
  let rec_sup_u = meta_get_i64(cfg, "supervisor_uid", euid.to_int64()).to_int()
  let rec_sup_g = meta_get_i64(cfg, "supervisor_gid", ffi_getegid().to_int64()).to_int()
  let rec_wrk_u = meta_get_i64(cfg, "worker_uid", -1L).to_int()
  let rec_wrk_g = meta_get_i64(cfg, "worker_gid", -1L).to_int()
  match expected_supervisor_uid {
    Some(exp_u) if uid != exp_u || euid != exp_u =>
      return Err(
        SupervisorBoundaryError(
          "UID " + uid.to_string() + "/euid " + euid.to_string() + " != expected " + exp_u.to_string()
        )
      )
    _ => ()
  }
  if uid != rec_sup_u || euid != rec_sup_u {
    return Err(
      SupervisorBoundaryError(
        "UID " + uid.to_string() + "/euid " + euid.to_string() + " != supervisor_uid " + rec_sup_u.to_string()
      )
    )
  }
  if require_distinct_worker_uid && (rec_wrk_u < 0 || rec_wrk_u == rec_sup_u) {
    return Err(SupervisorBoundaryError("worker_uid is not distinct from supervisor_uid"))
  }

  let targets : Array[(String, String)] = [
    ("hub.git", self.hub_path),
    ("hub.git/objects", path_join(self.hub_path, "objects")),
    ("hub.git/refs", path_join(self.hub_path, "refs")),
    ("registry.db", self.registry_path),
  ]
  for pair in targets {
    let (label, target) = pair
    match host_lstat(target) {
      NotFound => return Err(SupervisorBoundaryError("protected path missing: " + label))
      OsErr(e) => return Err(SupervisorBoundaryError("protected path lstat error (" + label + "): " + e.to_string()))
      Found(st) => {
        if st.kind == 3 {
          return Err(SupervisorBoundaryError("protected path MUST NOT be a symlink: " + target))
        }
        if st.uid != rec_sup_u {
          return Err(SupervisorBoundaryError("protected path " + label + " owned by wrong UID"))
        }
        if (st.mode & 0o022) != 0 {
          return Err(SupervisorBoundaryError("protected path " + label + " has unsafe group/world write bits"))
        }
      }
    }
  }

  match cell_id {
    Some(cid) => {
      let rec = match self.db.get_cell(cid) {
        Ok(Some(r)) => r
        Ok(None) => return Err(CellErr("cell not found: " + cid))
        Err(e) => return Err(e)
      }
      match validate_host_cell_path(rec.path, self.cells_root, self.hub_path) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let cell_obj = path_join(rec.path, ".cell_objects")
      if !path_is_dir(cell_obj) || path_is_symlink(cell_obj) {
        return Err(SupervisorBoundaryError("invalid private object dir for " + cid + ": " + cell_obj))
      }
      let real_cell = match host_realpath(rec.path) {
        Some(p) => p
        None => return Err(SupervisorBoundaryError("realpath failed for " + rec.path))
      }
      let real_obj = match host_realpath(cell_obj) {
        Some(p) => p
        None => return Err(SupervisorBoundaryError("realpath failed for " + cell_obj))
      }
      let real_hub_obj = match host_realpath(path_join(self.hub_path, "objects")) {
        Some(p) => p
        None => return Err(SupervisorBoundaryError("realpath failed for hub objects"))
      }
      if real_obj == real_hub_obj || !str_starts_with(real_obj, real_cell + "/") {
        return Err(SupervisorBoundaryError("private .cell_objects escapes cell boundary: " + real_obj))
      }
      let alt_file = path_join(path_join(cell_obj, "info"), "alternates")
      if !path_is_file(alt_file) || path_is_symlink(alt_file) {
        return Err(SupervisorBoundaryError("missing/invalid alternates file in " + cid))
      }
      let alt_txt = match host_read_text_full(alt_file) {
        Ok(s) => s
        Err(e) => return Err(SupervisorBoundaryError("read alternates failed: " + e))
      }
      let alt_lines : Array[String] = []
      for ln in str_split_lines(alt_txt) {
        let t = str_trim(ln)
        if t.length() > 0 { alt_lines.push(t) }
      }
      if alt_lines.length() != 1 {
        return Err(SupervisorBoundaryError("alternates line count != 1 in " + cid))
      }
      match host_realpath(alt_lines[0]) {
        Some(rp) if rp == real_hub_obj => ()
        _ => return Err(SupervisorBoundaryError("alternates mismatch in " + cid))
      }
    }
    None => ()
  }
  Ok({
    verified: true,
    supervisor_uid: rec_sup_u,
    supervisor_gid: rec_sup_g,
    worker_uid: rec_wrk_u,
    worker_gid: rec_wrk_g,
    boundary_mode: meta_get(cfg, "boundary_mode", "userns_and_ro_bind"),
  })
}

///|
fn is_allowed_hub_entry(name : String) -> Bool {
  name == "hub.git" ||
    name == "cells" ||
    name == "registry.db" ||
    name == "registry.db-wal" ||
    name == "registry.db-shm" ||
    name == "registry.db-journal" ||
    name == ".trash" ||
    name == "validation" ||
    name == "validation_slots"
}

///|
fn is_real_git_marker(dot_git : String) -> Bool {
  match host_lstat(dot_git) {
    Found(st) =>
      if st.kind == 2 {
        // Real .git directory contains HEAD (ignores empty mount stubs without HEAD)
        path_is_file(path_join(dot_git, "HEAD"))
      } else if st.kind == 1 {
        // Git worktree or submodule .git file points to gitdir
        match host_read_file_strict(dot_git) {
          ReadOk(txt) => str_starts_with(str_trim(txt), "gitdir:")
          _ => false
        }
      } else if st.kind == 3 {
        match host_realpath(dot_git) {
          Some(rp) =>
            if path_is_dir(rp) {
              path_is_file(path_join(rp, "HEAD"))
            } else if path_is_file(rp) {
              match host_read_file_strict(rp) {
                ReadOk(txt) => str_starts_with(str_trim(txt), "gitdir:")
                _ => false
              }
            } else {
              false
            }
          None => false
        }
      } else {
        false
      }
    _ => false
  }
}

///|
fn walk_ancestors_for_git(start : String, match_any_at_start : Bool) -> String? {
  let mut cur = path_norm(start)
  let mut steps = 0
  while steps < 256 {
    let dot_git = path_join(cur, ".git")
    // Directly at target root, refuse any .git entry; in ancestors, require a real Git repo/worktree marker
    if (match_any_at_start && steps == 0 && path_exists(dot_git)) || is_real_git_marker(dot_git) {
      return Some(cur)
    }
    let parent = path_dirname(cur)
    if parent == cur || parent.length() == 0 {
      break
    }
    cur = parent
    steps = steps + 1
  }
  None
}

///|
fn find_enclosing_git_worktree(root_dir : String) -> String? {
  match walk_ancestors_for_git(root_dir, true) {
    Some(g) => return Some(g)
    None => ()
  }
  let mut cur = path_norm(root_dir)
  let mut steps = 0
  while steps < 256 {
    if path_exists(cur) {
      match host_realpath(cur) {
        Some(rp) if rp != cur => return walk_ancestors_for_git(rp, steps == 0)
        _ => return None
      }
    }
    let parent = path_dirname(cur)
    if parent == cur || parent.length() == 0 {
      break
    }
    cur = parent
    steps = steps + 1
  }
  None
}

///|
fn validate_init_hub_root(root_dir : String, allow_nonempty : Bool) -> Result[Unit, HostError] {
  let inspect_dir : String? = match host_lstat(root_dir) {
    NotFound => None
    OsErr(e) =>
      return Err(
        InvalidPath(
          "cannot inspect hub root '" + root_dir + "' (errno=" + e.to_string() + ")"
        )
      )
    Found(st) =>
      if st.kind == 2 {
        Some(root_dir)
      } else if st.kind == 3 {
        match host_realpath(root_dir) {
          Some(rp) if path_is_dir(rp) => Some(rp)
          _ =>
            return Err(
              InvalidPath(
                "refusing to initialize cells hub at '" +
                root_dir +
                "': symlink target is not a directory. Use a dedicated external hub path (e.g. ~/.cache/selune-cells)."
              )
            )
        }
      } else {
        return Err(
          InvalidPath(
            "refusing to initialize cells hub at '" +
            root_dir +
            "': path exists and is not a directory. Use a dedicated external hub path (e.g. ~/.cache/selune-cells)."
          )
        )
      }
  }
  if allow_nonempty {
    return Ok(())
  }
  match find_enclosing_git_worktree(root_dir) {
    Some(git_root) =>
      return Err(
        InvalidPath(
          "refusing to initialize cells hub inside existing Git working tree '" +
          git_root +
          "' (target --root '" +
          root_dir +
          "'). Use a dedicated external hub path outside any Git checkout (e.g. ~/.cache/selune-cells), or pass --allow-nonempty to override."
        )
      )
    None => ()
  }
  match inspect_dir {
    None => Ok(())
    Some(dir_to_list) =>
      match host_listdir(dir_to_list) {
        Err(e) =>
          Err(
            InvalidPath(
              "cannot list hub root directory '" +
              root_dir +
              "' (errno=" +
              e.to_string() +
              ")"
            )
          )
        Ok(entries) => {
          let unexpected : Array[String] = []
          for name in entries {
            if !is_allowed_hub_entry(name) {
              unexpected.push(name)
            }
          }
          if unexpected.is_empty() {
            Ok(())
          } else {
            let preview : Array[String] = []
            let limit = if unexpected.length() < 5 { unexpected.length() } else { 5 }
            let mut i = 0
            while i < limit {
              preview.push(unexpected[i])
              i = i + 1
            }
            let suffix = if unexpected.length() > 5 {
              " (+" + (unexpected.length() - 5).to_string() + " more)"
            } else {
              ""
            }
            Err(
              InvalidPath(
                "refusing to initialize cells hub in non-empty directory '" +
                root_dir +
                "' containing non-hub entries: " +
                str_join(preview, ", ") +
                suffix +
                ". Use a dedicated external hub path (e.g. ~/.cache/selune-cells), or pass --allow-nonempty to override."
              )
            )
          }
        }
      }
  }
}

///|
fn WorktreeCellsManager::init_hub(
  self : WorktreeCellsManager,
  high_water_bytes? : Int64 = 10_737_418_240L,
  max_cells? : Int = 2000,
  default_lease_ms? : Int64 = 600_000L,
  startup_grace_ms? : Int64 = 3_000L,
  salvage_ttl_ms? : Int64 = 259_200_000L,
  candidate_orphan_grace_ms? : Int64 = 300_000L,
  max_salvage_bytes? : Int64 = 52_428_800L,
  per_cell_max_bytes? : Int64 = 2_147_483_648L,
  validation_pool_size? : Int = 2,
  collector_lease_ms? : Int64 = 60_000L,
  unit_namespace? : String = "",
  worker_uid? : Int = -1,
  worker_gid? : Int = -1,
  allow_nonempty? : Bool = false,
  author_name? : String? = None,
  author_email? : String? = None,
) -> Result[InitHubInfo, HostError] {
  match validate_init_hub_root(self.root_dir, allow_nonempty) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ignore(host_mkdir_p(self.cells_root))
  ignore(host_mkdir_p(self.trash_root))
  ignore(host_mkdir_p(self.validation_root))

  if !path_exists(self.hub_path) {
    match run_cmd_checked(["git", "init", "-q", "--bare", "-b", "main", self.hub_path]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  match run_cmd_checked(["git", "-C", self.hub_path, "config", "gc.auto", "0"]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", self.hub_path, "config", "gc.pruneExpire", "3.days.ago"]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Pre-seed author identity once into hub.git/config so parallel cells never race on hub.git/config.lock.
  let resolved_author_name : String? = match author_name {
    Some(n) if str_trim(n).length() > 0 => Some(str_trim(n))
    _ => {
      let res = run_cmd(["git", "config", "--global", "--get", "user.name"])
      let v = str_trim(res.stdout)
      if res.returncode == 0 && v.length() > 0 { Some(v) } else { None }
    }
  }
  let resolved_author_email : String? = match author_email {
    Some(e) if str_trim(e).length() > 0 => Some(str_trim(e))
    _ => {
      let res = run_cmd(["git", "config", "--global", "--get", "user.email"])
      let v = str_trim(res.stdout)
      if res.returncode == 0 && v.length() > 0 { Some(v) } else { None }
    }
  }
  match resolved_author_name {
    Some(name) =>
      match run_cmd_checked(["git", "-C", self.hub_path, "config", "user.name", name]) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  match resolved_author_email {
    Some(email) =>
      match run_cmd_checked(["git", "-C", self.hub_path, "config", "user.email", email]) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  let hooks_dir = path_join(self.hub_path, "hooks")
  ignore(host_mkdir_p(hooks_dir))
  match run_cmd_checked(["git", "-C", self.hub_path, "config", "core.hooksPath", hooks_dir]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let info_dir = path_join(self.hub_path, "info")
  ignore(host_mkdir_p(info_dir))
  let exclude_file = path_join(info_dir, "exclude")
  let existing = if path_exists(exclude_file) {
    host_read_text_full(exclude_file).unwrap_or("")
  } else {
    ""
  }
  let buf = StringBuilder()
  buf.write_string(existing)
  let mut added = false
  for ex in default_excludes() {
    if str_index_of(existing, ex) < 0 {
      if !added && existing.length() > 0 && !str_ends_with(existing, "\n") {
        buf.write_char('\n')
      }
      buf.write_string(ex)
      buf.write_char('\n')
      added = true
    }
  }
  if added {
    ignore(host_write_file_strict(exclude_file, buf.to_string(), mode=0o644))
  }

  // Install operator-owned reference-transaction hook directly from `@cells.reference_transaction_hook_script()`!
  let hook_path = path_join(hooks_dir, "reference-transaction")
  ignore(host_write_file_strict(hook_path, @cells.reference_transaction_hook_script(), mode=0o755))
  ignore(host_chmod(hook_path, 0o755))

  let ns = if unit_namespace.length() > 0 {
    self.explicit_unit_namespace = unit_namespace
    unit_namespace
  } else {
    self.default_unit_namespace
  }
  let sup_u = ffi_geteuid()
  let sup_g = ffi_getegid()
  let wrk_u = if worker_uid >= 0 {
    worker_uid
  } else {
    match self.worker_uid {
      Some(w) => w
      None => if sup_u != 65534 { 65534 } else { 65533 }
    }
  }
  let wrk_g = if worker_gid >= 0 {
    worker_gid
  } else {
    match self.worker_gid {
      Some(w) => w
      None => if sup_g != 65534 { 65534 } else { 65533 }
    }
  }

  match self.db.init_db(
    hub_path=self.hub_path,
    cells_root=self.cells_root,
    trash_root=self.trash_root,
    validation_root=self.validation_root,
    default_lease_ms~,
    startup_grace_ms~,
    salvage_ttl_ms~,
    candidate_orphan_grace_ms~,
    high_water_bytes~,
    max_cells~,
    per_cell_max_bytes~,
    max_salvage_bytes~,
    validation_pool_size~,
    unit_namespace=ns,
    collector_lease_ms~,
    supervisor_uid=sup_u,
    supervisor_gid=sup_g,
    worker_uid=wrk_u,
    worker_gid=wrk_g,
    boundary_mode=if self.use_userns { "userns_and_ro_bind" } else { "unix_account_and_ro_bind" },
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let boundary = match self.provision_supervisor_boundary(
    supervisor_uid=sup_u, supervisor_gid=sup_g, worker_uid=wrk_u, worker_gid=wrk_g,
  ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }

  Ok({
    hub_path: self.hub_path,
    cells_root: self.cells_root,
    trash_root: self.trash_root,
    registry_path: self.registry_path,
    unit_namespace: ns,
    boundary,
  })
}

///|
fn WorktreeCellsManager::head_oid(self : WorktreeCellsManager, git_ref? : String = "refs/heads/main") -> Result[String, HostError] {
  match run_cmd_checked(["git", "-C", self.hub_path, "rev-parse", git_ref]) {
    Ok(out) => Ok(str_trim(out.stdout))
    Err(e) => Err(e)
  }
}

///|
fn WorktreeCellsManager::cell_object_env(self : WorktreeCellsManager, cell_path : String) -> Array[(String, String)] {
  [
    ("GIT_OBJECT_DIRECTORY", path_join(cell_path, ".cell_objects")),
    ("GIT_ALTERNATE_OBJECT_DIRECTORIES", path_join(self.hub_path, "objects")),
  ]
}

///|
/// Strict binary-safe object import from cell private `.cell_objects` into `hub.git/objects` via `unpack-objects --strict`.
fn WorktreeCellsManager::import_cell_objects_to_hub(
  self : WorktreeCellsManager,
  cell_path : String,
  commit_oid : String,
  base_oid : String,
) -> Result[Unit, HostError] {
  let already = run_cmd(["git", "-C", self.hub_path, "cat-file", "-e", commit_oid])
  if already.returncode == 0 {
    return Ok(())
  }
  let obj_env = self.cell_object_env(cell_path)
  let rev_res = match run_cmd_checked(
    ["git", "-C", cell_path, "rev-list", "--objects", commit_oid, "--not", base_oid],
    env=obj_env,
  ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let oids : Array[String] = []
  for ln in str_split_lines(rev_res.stdout) {
    let parts = str_split_ws(ln)
    if parts.length() > 0 {
      oids.push(parts[0])
    }
  }
  if oids.length() == 0 {
    match run_cmd_checked(["git", "-C", self.hub_path, "cat-file", "-e", commit_oid]) {
      Err(e) => return Err(e)
      Ok(_) => return Ok(())
    }
  }

  let tmp_dir = choose_scratch_parent()
  let tag = "pack-" + ffi_getpid().to_string() + "-" + ffi_time_now_ns().to_string() + "-" + host_random_hex(4)
  let oids_file = path_join(tmp_dir, "." + tag + ".oids")
  let pack_file = path_join(tmp_dir, "." + tag + ".pack")
  let err_file = path_join(tmp_dir, "." + tag + ".err")
  ignore(host_write_file_strict(oids_file, str_join(oids, "\n") + "\n", mode=0o600))

  let rc_pack = run_cmd_raw_io(
    ["git", "-C", cell_path, "pack-objects", "--stdout", "-q"],
    env=obj_env,
    in_path=oids_file,
    out_path=pack_file,
    err_path=err_file,
    timeout_ms=120_000,
  )
  ignore(host_unlink(oids_file))
  if rc_pack != 0 {
    let emsg = host_read_text_full(err_file).unwrap_or("")
    ignore(host_unlink(pack_file))
    ignore(host_unlink(err_file))
    return Err(SubprocessFailed("pack-objects failed (rc=" + rc_pack.to_string() + "): " + emsg))
  }

  let rc_unpack = run_cmd_raw_io(
    ["git", "-C", self.hub_path, "unpack-objects", "--strict", "-q"],
    in_path=pack_file,
    err_path=err_file,
    timeout_ms=120_000,
  )
  let unpack_err = host_read_text_full(err_file).unwrap_or("")
  ignore(host_unlink(pack_file))
  ignore(host_unlink(err_file))
  if rc_unpack != 0 {
    return Err(SubprocessFailed("unpack-objects --strict failed (rc=" + rc_unpack.to_string() + "): " + unpack_err))
  }

  let typ = match run_cmd_checked(["git", "-C", self.hub_path, "cat-file", "-t", commit_oid]) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  if typ != "commit" {
    return Err(CellErr("imported object " + commit_oid + " is " + typ + ", expected commit"))
  }
  Ok(())
}

///|
/// Create detached locked cell using `@cells.build_worktree_add_args` & `@cells.build_cow_seed_args`.
/// Dogfood #169: `--golden-build` also reflinks `.mooncakes/` alongside `_build/` if present!
fn WorktreeCellsManager::create_cell(
  self : WorktreeCellsManager,
  task~ : String,
  base? : String? = None,
  host? : String = "",
  golden_build_dir? : String? = None,
  lease_ms? : Int64? = None,
  estimated_disk_bytes? : Int64 = 0L,
) -> Result[DbCellRow, HostError] {
  let resolved_host = resolve_cell_host(host, host_hostname(), host_getenv("HOSTNAME"))
  let base_oid = match base {
    Some(b) if b.length() > 0 => b
    _ =>
      match self.head_oid() {
        Ok(h) => h
        Err(e) => return Err(e)
      }
  }
  let rec = match self.db.allocate_cell_record(
    role="supervisor", task~, host=resolved_host, base=base_oid, estimated_disk_bytes~, lease_ms~,
  ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let cell_id = rec.cell
  let cell_path = rec.path

  // Wired directly to `@cells.build_worktree_add_args`!
  let wt_cmd = @cells.build_worktree_add_args(self.hub_path, cell_id, cell_path, base_oid)
  let mut add_ok = false
  let mut last_err = ""
  let mut attempt = 0
  while attempt < 8 {
    let res = run_cmd(wt_cmd, env=[("CELL_ROLE", "supervisor")])
    if res.returncode == 0 {
      add_ok = true
      break
    }
    last_err = str_trim(res.stderr)
    if attempt < 7 {
      ffi_sleep_ms(20 * (attempt + 1))
    }
    attempt = attempt + 1
  }
  if !add_ok {
    ignore(
      self.db.transition(
        role="supervisor", cell_id~, expected_version=rec.version,
        target_state="abandoned", reason="worktree_add_failed:" + last_err,
      )
    )
    return Err(CellErr("git worktree add failed for " + cell_id + ": " + last_err))
  }

  let wt_meta_dir = path_join(path_join(self.hub_path, "worktrees"), cell_id)
  let marker_path = path_join(wt_meta_dir, "cell.marker.json")
  let marker_json = json_obj([
    ("base", @cells.json_str(base_oid)),
    ("cell", @cells.json_str(cell_id)),
    ("created_ms", rec.created_ms.to_string()),
    ("hub", @cells.json_str(self.hub_path)),
    ("task", @cells.json_str(task)),
  ])
  ignore(host_write_file_strict(marker_path, marker_json, mode=0o644))

  // Private HOME, TMPDIR, and PRIVATE GIT OBJECT DIRECTORY (P0-09)
  let cell_home = path_join(cell_path, ".cell_home")
  let cell_tmp = path_join(cell_path, ".cell_tmp")
  let cell_obj = path_join(cell_path, ".cell_objects")
  ignore(host_mkdir_p(cell_home))
  ignore(host_mkdir_p(cell_tmp))
  ignore(host_mkdir_p(path_join(cell_obj, "info")))
  ignore(host_mkdir_p(path_join(cell_obj, "pack")))
  ignore(
    host_write_file_strict(
      path_join(path_join(cell_obj, "info"), "alternates"),
      path_join(self.hub_path, "objects") + "\n",
      mode=0o644,
    )
  )
  ignore(
    host_write_file_strict(
      path_join(cell_home, ".gitconfig"),
      "[user]\n\tname = cell-agent\n\temail = cell-agent@local\n[safe]\n\tdirectory = *\n",
      mode=0o644,
    )
  )

  // Dogfood #169: CoW reflink seed `_build/` AND `.mooncakes/` when present!
  match golden_build_dir {
    Some(gdir) if gdir.length() > 0 && path_is_dir(gdir) => {
      let gnorm = path_norm(gdir)
      let sub_build = path_join(gnorm, "_build")
      let sub_mc = path_join(gnorm, ".mooncakes")
      if path_is_dir(sub_build) || path_is_dir(sub_mc) {
        if path_is_dir(sub_build) {
          let dst_b = path_join(cell_path, "_build")
          ignore(run_cmd_checked(@cells.build_cow_seed_args(sub_build, dst_b)))
        }
        if path_is_dir(sub_mc) {
          let dst_m = path_join(cell_path, ".mooncakes")
          ignore(run_cmd_checked(@cells.build_cow_seed_args(sub_mc, dst_m)))
        }
      } else {
        // gdir itself is `_build/` -> copy into `<cell>/_build`, and also check sibling `.mooncakes/`!
        let dst_b = path_join(cell_path, "_build")
        match run_cmd_checked(@cells.build_cow_seed_args(gnorm, dst_b)) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let sib_mc = path_join(path_dirname(gnorm), ".mooncakes")
        if path_is_dir(sib_mc) {
          let dst_m = path_join(cell_path, ".mooncakes")
          ignore(run_cmd_checked(@cells.build_cow_seed_args(sib_mc, dst_m)))
        }
      }
    }
    _ => ()
  }

  let measured = host_dir_size(cell_path)
  let disk_sz = if measured > estimated_disk_bytes { measured } else { estimated_disk_bytes }
  ignore(self.db.update_disk_bytes(cell_id, disk_sz))
  Ok({ ..rec, disk_bytes: disk_sz })
}

///|
/// Resolve MoonBit toolchain home for both cell and validation sandboxes:
/// 1. Explicit `moon_home` override (if non-empty and directory exists)
/// 2. Host `MOON_HOME` environment variable (if non-empty and dir or `<dir>/bin` exists)
/// 3. Host `$HOME/.moon` (if `$HOME/.moon/bin` exists)
fn resolve_moon_home(explicit : String?) -> String? {
  match explicit {
    Some(m) if m.length() > 0 => {
      let norm = path_norm(m)
      return if path_is_dir(norm) { Some(norm) } else { None }
    }
    _ => ()
  }
  match host_getenv("MOON_HOME") {
    Some(m) if m.length() > 0 => {
      let norm = path_norm(m)
      if path_is_dir(path_join(norm, "bin")) || path_is_dir(norm) {
        return Some(norm)
      }
    }
    _ => ()
  }
  let h = home_dir()
  if h.length() > 0 {
    let def_mh = path_norm(path_join(h, ".moon"))
    if path_is_dir(path_join(def_mh, "bin")) {
      return Some(def_mh)
    }
  }
  None
}

///|
fn resolve_ro_binds(
  raw_binds : Array[String],
  root_dir~ : String,
  cell_path~ : String,
  hub_path~ : String,
) -> Result[Array[String], HostError] {
  let out : Array[String] = []
  let h = home_dir()
  let real_root = host_realpath(root_dir).unwrap_or(root_dir)
  let real_cell = host_realpath(cell_path).unwrap_or(cell_path)
  let real_hub = host_realpath(hub_path).unwrap_or(hub_path)
  let real_home = if h.length() > 0 { host_realpath(h).unwrap_or(h) } else { "" }
  for b in raw_binds {
    let clean = match @cells.validate_extra_ro_bind(b, root_dir~, cell_path~, hub_path~, home_dir=h) {
      Ok(p) => p
      Err(e) => return Err(InvalidPath(cell_err_to_string(e)))
    }
    if !path_exists(clean) {
      return Err(InvalidPath("ro-bind path does not exist: " + clean))
    }
    let real_b = match host_realpath(clean) {
      Some(rp) => rp
      None => return Err(InvalidPath("ro-bind realpath failed: " + clean))
    }
    match @cells.validate_extra_ro_bind(
      real_b,
      root_dir=real_root,
      cell_path=real_cell,
      hub_path=real_hub,
      home_dir=real_home,
    ) {
      Ok(_) => ()
      Err(e) => return Err(InvalidPath("resolved " + cell_err_to_string(e)))
    }
    out.push(clean)
  }
  Ok(out)
}

///|
fn resolve_elan_home(
  explicit : String?,
  root_dir~ : String,
  cell_path~ : String,
  hub_path~ : String,
) -> Result[String?, HostError] {
  match explicit {
    Some(e) if e.length() > 0 => {
      let h = home_dir()
      let real_root = host_realpath(root_dir).unwrap_or(root_dir)
      let real_cell = host_realpath(cell_path).unwrap_or(cell_path)
      let real_hub = host_realpath(hub_path).unwrap_or(hub_path)
      let real_home = if h.length() > 0 { host_realpath(h).unwrap_or(h) } else { "" }
      let clean = match @cells.validate_extra_ro_bind(e, root_dir~, cell_path~, hub_path~, home_dir=h) {
        Ok(p) => p
        Err(err) => return Err(InvalidPath(cell_err_to_string(err)))
      }
      if !path_is_dir(clean) {
        return Err(InvalidPath("elan-home directory does not exist: " + clean))
      }
      let real_e = match host_realpath(clean) {
        Some(rp) => rp
        None => return Err(InvalidPath("elan-home realpath failed: " + clean))
      }
      match @cells.validate_extra_ro_bind(
        real_e,
        root_dir=real_root,
        cell_path=real_cell,
        hub_path=real_hub,
        home_dir=real_home,
      ) {
        Ok(_) => Ok(Some(clean))
        Err(err) => Err(InvalidPath("resolved " + cell_err_to_string(err)))
      }
    }
    _ => Ok(None)
  }
}

///|
/// Build sandbox argv directly via `@cells.build_sandbox_exec_args` (closing W1.2, N4, L5).
/// Resource defaults derive from `@cells.SandboxPolicy::default()` (single source of truth).
/// Automatically binds `MOON_HOME` / `$HOME/.moon` RO and prepends `<moon_home>/bin` to `PATH` when present.
fn WorktreeCellsManager::build_sandbox_argv(
  self : WorktreeCellsManager,
  cell_id : String,
  cell_path : String,
  inner_cmd : Array[String],
  memory_max_mb? : Int = @cells.SandboxPolicy::default().memory_max_mb,
  memory_swap_max_mb? : Int = @cells.SandboxPolicy::default().memory_swap_max_mb,
  tasks_max? : Int = @cells.SandboxPolicy::default().tasks_max,
  cpu_quota_pct? : Int = @cells.SandboxPolicy::default().cpu_quota_pct,
  hide_held_out_tests? : Bool = @cells.SandboxPolicy::default().hide_held_out_tests,
  use_cgroup? : Bool = true,
  moon_home? : String? = None,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
) -> Array[String] {
  let (w_uid, w_gid) = match self.db.get_config() {
    Ok(cfg) => (
      meta_get_i64(cfg, "worker_uid", 65534L).to_int(),
      meta_get_i64(cfg, "worker_gid", 65534L).to_int(),
    )
    Err(_) => (self.worker_uid.unwrap_or(65534), self.worker_gid.unwrap_or(65534))
  }
  let mh = resolve_moon_home(moon_home)
  let hide_ho = hide_held_out_tests && path_is_dir(path_join(cell_path, "held_out_tests"))
  let pol : @cells.SandboxPolicy = {
    ..@cells.SandboxPolicy::default(),
    memory_max_mb,
    memory_swap_max_mb,
    tasks_max,
    cpu_quota_pct,
    hide_held_out_tests: hide_ho,
    moon_home: mh,
    elan_home,
    extra_ro_binds,
  }
  @cells.build_sandbox_exec_args(
    self.hub_config(),
    pol,
    cell_id,
    cell_path,
    inner_cmd,
    unit_namespace=self.unit_namespace(),
    use_userns=self.use_userns,
    worker_uid=w_uid,
    worker_gid=w_gid,
    use_cgroup~,
  )
}

///|
/// Build validation sandbox argv directly via `@cells.build_validation_sandbox_args`.
/// Automatically binds `MOON_HOME` / `$HOME/.moon` RO and prepends `<moon_home>/bin` to `PATH` when present.
fn WorktreeCellsManager::build_validation_sandbox_argv(
  self : WorktreeCellsManager,
  slot_path : String,
  val_unit : String,
  validator_cmd : Array[String],
  memory_max_mb? : Int = @cells.SandboxPolicy::default().memory_max_mb,
  memory_swap_max_mb? : Int = @cells.SandboxPolicy::default().memory_swap_max_mb,
  tasks_max? : Int = @cells.SandboxPolicy::default().tasks_max,
  cpu_quota_pct? : Int = @cells.SandboxPolicy::default().cpu_quota_pct,
  use_cgroup? : Bool = true,
  moon_home? : String? = None,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
) -> Array[String] {
  let (w_uid, w_gid) = match self.db.get_config() {
    Ok(cfg) => (
      meta_get_i64(cfg, "worker_uid", 65534L).to_int(),
      meta_get_i64(cfg, "worker_gid", 65534L).to_int(),
    )
    Err(_) => (self.worker_uid.unwrap_or(65534), self.worker_gid.unwrap_or(65534))
  }
  let mh_opt = resolve_moon_home(moon_home)
  let val_pol : @cells.SandboxPolicy = {
    ..@cells.SandboxPolicy::default(),
    hostname: "cell-validator",
    memory_max_mb,
    memory_swap_max_mb,
    tasks_max,
    cpu_quota_pct,
    hide_held_out_tests: false,
    moon_home: mh_opt,
    elan_home,
    extra_ro_binds,
  }
  @cells.build_validation_sandbox_args(
    self.hub_path,
    slot_path,
    val_unit,
    validator_cmd,
    policy=val_pol,
    use_userns=self.use_userns,
    worker_uid=w_uid,
    worker_gid=w_gid,
    use_cgroup~,
  )
}

///|
fn validate_policy_args(
  timeout_ms : Int,
  tasks_max : Int,
) -> Result[@cells.ValidationPolicy, HostError] {
  match @cells.ValidationPolicy::new(timeout_ms~, tasks_max~) {
    Ok(p) => Ok(p)
    Err(@cells.UsageError(msg)) => Err(UsageError(msg))
    Err(e) => Err(UsageError(cell_err_to_string(e)))
  }
}

///|
/// Supervised execution inside `systemd-run --user --scope` + `bwrap`.
/// W7.3 / W5.2 FIX: Keeps cell in `created` until cgroup creation is positively observed
/// (never transitioning `created -> running` before the cgroup exists, eliminating the
/// starting-cell race against concurrent `reconcile` Row 7!).
/// N4 FIX: Sandbox resource defaults derive directly from `@cells.SandboxPolicy::default()`.
fn WorktreeCellsManager::run_supervised_cell(
  self : WorktreeCellsManager,
  cell_id : String,
  inner_cmd : Array[String],
  renew_interval_ms? : Int = 1000,
  lease_ms? : Int64? = None,
  timeout_ms? : Int = @cells.DEFAULT_TIMEOUT_MS,
  auto_submit? : Bool = true,
  moon_home? : String? = None,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
  memory_max_mb? : Int = @cells.SandboxPolicy::default().memory_max_mb,
  memory_swap_max_mb? : Int = @cells.SandboxPolicy::default().memory_swap_max_mb,
  tasks_max? : Int = @cells.DEFAULT_TASKS_MAX,
  cpu_quota_pct? : Int = @cells.SandboxPolicy::default().cpu_quota_pct,
  hide_held_out_tests? : Bool = @cells.SandboxPolicy::default().hide_held_out_tests,
) -> Result[SupervisedRunResult, HostError] {
  match validate_policy_args(timeout_ms, tasks_max) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let init_rec = match self.db.get_cell(cell_id) {
    Ok(Some(r)) => r
    Ok(None) => return Err(CellErr("cell not found: " + cell_id))
    Err(e) => return Err(e)
  }
  let resolved_binds = match resolve_ro_binds(extra_ro_binds, root_dir=self.root_dir, cell_path=init_rec.path, hub_path=self.hub_path) {
    Ok(bs) => bs
    Err(e) => return Err(e)
  }
  let resolved_elan = match resolve_elan_home(elan_home, root_dir=self.root_dir, cell_path=init_rec.path, hub_path=self.hub_path) {
    Ok(eh) => eh
    Err(e) => return Err(e)
  }
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let per_cell_max = meta_get_i64(cfg, "per_cell_max_bytes", 2_147_483_648L)
  let argv = self.build_sandbox_argv(
    cell_id, init_rec.path, inner_cmd,
    memory_max_mb~, memory_swap_max_mb~, tasks_max~, cpu_quota_pct~,
    hide_held_out_tests~, use_cgroup=true, moon_home~,
    elan_home=resolved_elan, extra_ro_binds=resolved_binds,
  )
  match @cells.verify_sandbox_argv_hermetic(argv) {
    Err(e) => return Err(InvalidPath(cell_err_to_string(e)))
    Ok(_) => ()
  }

  let unit = self.cgroup_unit_for(cell_id)
  if init_rec.state == "running" {
    // Repeat invocation on a `--no-submit` cell: ensure any prior transient scope unit
    // with the same name is fully unloaded (`LoadState=not-found`) before reuse.
    ignore(run_cmd(["systemctl", "--user", "stop", unit], timeout_ms=2_000))
    ignore(run_cmd(["systemctl", "--user", "reset-failed", unit], timeout_ms=2_000))
    let wait_dl = ffi_mono_now_ms() + 3_000L
    while ffi_mono_now_ms() < wait_dl {
      let ls = str_trim(run_cmd(["systemctl", "--user", "show", "-p", "LoadState", "--value", unit], timeout_ms=2_000).stdout)
      if ls == "" || ls == "not-found" {
        break
      }
      ignore(run_cmd(["systemctl", "--user", "reset-failed", unit], timeout_ms=2_000))
      ffi_sleep_ms(25)
    }
  }

  let tmp_parent = choose_scratch_parent()
  let tag = "run-" + cell_id + "-" + ffi_getpid().to_string() + "-" + ffi_time_now_ns().to_string()
  let out_path = path_join(tmp_parent, "." + tag + ".out")
  let err_path = path_join(tmp_parent, "." + tag + ".err")

  let pid = spawn_cmd_async(argv, out_path~, err_path~)
  if pid <= 0 {
    return Err(SubprocessFailed("failed to spawn supervised cell " + cell_id))
  }
  match self.supervisors.attach({
    cell_id,
    pid,
    cgroup_unit: self.cgroup_unit_for(cell_id),
    started_ms: ffi_mono_now_ms(),
    active: true,
  }) {
    Err(e) => {
      ignore(ffi_proc_kill(pid, SIGKILL))
      ignore(ffi_proc_wait(pid, 3_000))
      return Err(CellErr(cell_err_to_string(e)))
    }
    Ok(_) => ()
  }

  // W7.3 / W5.2: Stay in `created` until cgroup creation is observed!
  let mut cur_ver = init_rec.version
  let mut is_running = init_rec.state == "running"
  let mut oversize = false
  let mut lease_lost = false
  let mut timed_out = false
  let mut exit_code = -1
  let start_mono = ffi_mono_now_ms()
  let deadline = start_mono + timeout_ms.to_int64()
  let mut last_hb = start_mono

  while true {
    // Check cgroup creation before transitioning Created -> Running!
    if !is_running {
      match self.observe_cell_cgroup(cell_id) {
        @cells.Populated(_) | @cells.ConfirmedEmpty => {
          match self.db.transition(
            role="supervisor", cell_id~, expected_version=cur_ver,
            target_state="running", reason="supervisor_cgroup_observed",
            lease_ms~, cgroup_observed=true,
          ) {
            Ok(r) => {
              cur_ver = r.version
              is_running = true
            }
            Err(_) => {
              lease_lost = true
              ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
              break
            }
          }
        }
        _ => ()
      }
    }

    let polled = ffi_proc_poll(pid)
    if polled != -2 {
      exit_code = polled
      break
    }

    let now_m = ffi_mono_now_ms()
    if now_m >= deadline {
      timed_out = true
      ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
      ignore(ffi_proc_kill(pid, SIGKILL))
      exit_code = ffi_proc_wait(pid, 5_000)
      break
    }

    if is_running && now_m - last_hb >= renew_interval_ms.to_int64() {
      last_hb = now_m
      let sz = host_dir_size(init_rec.path)
      if sz > per_cell_max {
        oversize = true
        ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
        exit_code = ffi_proc_wait(pid, 5_000)
        break
      }
      match self.db.renew_lease(
        role="supervisor", cell_id~, expected_version=cur_ver,
        disk_bytes=Some(sz), lease_ms~,
      ) {
        Ok(u) => cur_ver = u.version
        Err(RegistryUnreachable(_)) => ()
        Err(_) => {
          lease_lost = true
          ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
          exit_code = ffi_proc_wait(pid, 5_000)
          break
        }
      }
    }
    ffi_sleep_ms(20)
  }

  // Ensure cgroup completely dead after child exit and detach SupervisorMap handle
  ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
  ignore(run_cmd(["systemctl", "--user", "reset-failed", unit], timeout_ms=2_000))
  ignore(self.supervisors.detach(cell_id))
  let stdout = host_read_text_full(out_path).unwrap_or("")
  let stderr = host_read_text_full(err_path).unwrap_or("")
  ignore(host_unlink(out_path))
  ignore(host_unlink(err_path))

  if exit_code == 0 && !timed_out && !oversize && !lease_lost && auto_submit {
    // If short-lived command finished before cgroup poll fired, transition Created -> Running cleanly now
    if !is_running {
      match self.db.transition(
        role="supervisor", cell_id~, expected_version=cur_ver,
        target_state="running", reason="supervisor_fast_exit_completed",
        lease_ms~, cgroup_observed=true,
      ) {
        Ok(r) => cur_ver = r.version
        Err(e) => return Err(e)
      }
    }
    let final_rec = match self.supervisor_publish(
      cell_id,
      expected_version=Some(cur_ver),
      reason="clean_exit_submitted",
      disk_bytes=Some(host_dir_size(init_rec.path)),
    ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    Ok({
      cell: cell_id,
      returncode: exit_code,
      state: final_rec.state,
      candidate: final_rec.candidate,
      reason: None,
      stdout,
      stderr,
    })
  } else if !timed_out && !oversize && !lease_lost && !auto_submit {
    // `--no-submit`: keep cell `running` on normal exit (zero or non-zero) so callers can
    // iterate (edit/rebuild/re-test) and explicitly `submit --cell` or `abandon --cell`.
    let reason = if exit_code == 0 { "no_submit" } else { "no_submit_exit_" + exit_code.to_string() }
    if !is_running {
      match self.db.transition(
        role="supervisor", cell_id~, expected_version=cur_ver,
        target_state="running",
        reason=if exit_code == 0 { "supervisor_no_submit_completed" } else { "supervisor_no_submit_exit_" + exit_code.to_string() },
        lease_ms~, cgroup_observed=true,
      ) {
        Ok(r) => cur_ver = r.version
        Err(e) => return Err(e)
      }
    }
    ignore(self.db.update_disk_bytes(cell_id, host_dir_size(init_rec.path)))
    Ok({
      cell: cell_id,
      returncode: exit_code,
      state: "running",
      candidate: None,
      reason: Some(reason),
      stdout,
      stderr,
    })
  } else {
    let reason = if timed_out {
      "timeout"
    } else if oversize {
      "per_cell_disk_limit"
    } else if lease_lost {
      "lease_lost"
    } else {
      "exit_" + exit_code.to_string()
    }
    let final_state = match self.db.transition(
      role="supervisor", cell_id~, expected_version=cur_ver,
      target_state="abandoned", reason~, disk_bytes=Some(host_dir_size(init_rec.path)),
    ) {
      Ok(r) => r.state
      Err(_) =>
        match self.db.get_cell(cell_id) {
          Ok(Some(c)) => c.state
          _ => "unknown"
        }
    }
    Ok({
      cell: cell_id,
      returncode: exit_code,
      state: final_state,
      candidate: None,
      reason: Some(reason),
      stdout,
      stderr,
    })
  }
}

///|
/// Dogfood #169: Explicit `abandon --cell <id> [--reason <str>]` helper.
fn WorktreeCellsManager::abandon_cell(
  self : WorktreeCellsManager,
  cell_id : String,
  reason? : String = "cli_abandon",
) -> Result[DbCellRow, HostError] {
  let rec = match self.db.get_cell(cell_id) {
    Ok(Some(r)) => r
    Ok(None) => return Err(CellErr("cell not found: " + cell_id))
    Err(e) => return Err(e)
  }
  ignore(kill_cell_cgroup(cell_id, observer=Some(fn(c) { self.observe_cell_cgroup(c) }), unit_namespace=self.unit_namespace()))
  self.db.transition(
    role="supervisor",
    cell_id~,
    expected_version=rec.version,
    target_state="abandoned",
    reason~,
    disk_bytes=Some(host_dir_size(rec.path)),
  )
}

///|
/// Dogfood #169 + Gap 81: Supervisor UID-bound `renew-lease --cell <id> [--ttl-ms N]`.
/// Verifies the full supervisor boundary (real OS `getuid()`/`geteuid()` vs recorded `supervisor_uid`,
/// `CELL_ROLE != agent`, protected hub/registry ownership & permissions, and private `.cell_objects`)
/// before renewing the lease in SQLite.
fn WorktreeCellsManager::renew_cell_lease(
  self : WorktreeCellsManager,
  cell_id : String,
  ttl_ms? : Int64? = None,
  expected_supervisor_uid? : Int? = None,
  require_distinct_worker_uid? : Bool = true,
) -> Result[DbCellRow, HostError] {
  match self.verify_supervisor_boundary(
    cell_id=Some(cell_id),
    expected_supervisor_uid~,
    require_distinct_worker_uid~,
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rec = match self.db.get_cell(cell_id) {
    Ok(Some(r)) => r
    Ok(None) => return Err(CellErr("cell not found: " + cell_id))
    Err(e) => return Err(e)
  }
  self.db.renew_lease(
    role="supervisor",
    cell_id~,
    expected_version=rec.version,
    disk_bytes=Some(host_dir_size(rec.path)),
    lease_ms=ttl_ms,
    caller_uid=Some(ffi_getuid()),
  )
}

///|
/// Dedicated supervisor publication boundary (P0-09), using `@cells.build_publish_candidate_args`.
/// Supports initial submit (`created`/`running` -> `submitted`) as well as atomic CAS re-submit
/// on an already-`submitted` cell with a live, unfenced lease (idempotent when HEAD is unchanged;
/// `git update-ref refs/candidates/<cell> <new_oid> <old_oid>` + SQLite CAS advance when HEAD moved).
fn WorktreeCellsManager::supervisor_publish(
  self : WorktreeCellsManager,
  cell_id : String,
  expected_version? : Int64? = None,
  expected_supervisor_uid? : Int? = None,
  require_distinct_worker_uid? : Bool = true,
  reason? : String = "supervisor_publish",
  disk_bytes? : Int64? = None,
) -> Result[DbCellRow, HostError] {
  match self.verify_supervisor_boundary(
    cell_id=None,
    expected_supervisor_uid~,
    require_distinct_worker_uid~,
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.recover_landed_queue() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut rec = match self.db.get_cell(cell_id) {
    Ok(Some(r)) => r
    Ok(None) => return Err(CellErr("cell not found: " + cell_id))
    Err(e) => return Err(e)
  }
  let pre_ver = expected_version.unwrap_or(rec.version)
  if pre_ver != rec.version {
    return Err(
      CasVersionMismatch(
        "cell=" + cell_id + " expected_version=" + pre_ver.to_string() +
        " actual=" + rec.version.to_string(),
      ),
    )
  }
  // Fail closed BEFORE touching worktree or git for terminal/non-submittable states.
  if rec.state != "created" && rec.state != "running" && rec.state != "submitted" {
    return Err(InvalidTransition(rec.state + " -> submitted"))
  }
  match self.db.get_queue_entry(cell_id) {
    Ok(Some(qe)) if qe.status == "landed" =>
      return Err(InvalidTransition("landed -> submitted: " + cell_id + " already landed at " + qe.commit_oid))
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match rec.collector_owner {
    Some(o) =>
      return Err(CollectorFenceMismatch("cell=" + cell_id + " already fenced by collector=" + o))
    None => ()
  }
  let now = match self.db.now_ms() {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if now >= rec.lease_expires_ms {
    return Err(LeaseExpired("cell=" + cell_id + " lease expired before submit"))
  }
  // Now verify the live cell's private `.cell_objects` / path boundary before reading HEAD or importing objects.
  match self.verify_supervisor_boundary(
    cell_id=Some(cell_id),
    expected_supervisor_uid~,
    require_distinct_worker_uid~,
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let cand_ref = rec.candidate_ref.unwrap_or("refs/candidates/" + cell_id)

  if rec.state == "submitted" {
    let old_candidate_oid = match rec.candidate {
      Some(c) if c.length() > 0 => c
      _ => return Err(InvalidTransition("submitted cell missing candidate oid: " + cell_id))
    }
    let commit_oid = match run_cmd_checked(
      ["git", "-C", rec.path, "rev-parse", "HEAD"],
      env=self.cell_object_env(rec.path),
    ) {
      Ok(r) => str_trim(r.stdout)
      Err(e) => return Err(e)
    }
    if commit_oid == old_candidate_oid {
      let ref_check = run_cmd([
        "git", "-C", self.hub_path, "rev-parse", "--verify", cand_ref + "^{commit}",
      ])
      if ref_check.returncode != 0 || str_trim(ref_check.stdout) != old_candidate_oid {
        return Err(
          MemberCommitMismatch(
            "candidate ref " + cand_ref + " does not match recorded candidate " + old_candidate_oid,
          ),
        )
      }
      // Re-verify state/landed/fence/lease atomically inside SQLite transaction (idempotent return).
      return self.db.transition(
        role="supervisor",
        cell_id~,
        expected_version=pre_ver,
        target_state="submitted",
        candidate=Some(commit_oid),
        candidate_ref=Some(cand_ref),
        reason~,
        disk_bytes~,
      )
    }
    let op_id = "submit-" + cell_id
    ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="importing", target_commit=Some(commit_oid)))
    match self.import_cell_objects_to_hub(rec.path, commit_oid, rec.base) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="ref_publishing", target_commit=Some(commit_oid)))
    // Atomic git CAS update: NEVER force-overwrite without expected old candidate OID!
    let pub_cmd = @cells.build_publish_candidate_args(
      self.hub_path,
      cell_id,
      commit_oid,
      expected_old_oid=old_candidate_oid,
    )
    match run_cmd_checked(pub_cmd, env=[("CELL_ROLE", "supervisor")]) {
      Err(e) => {
        // Publication may have consumed the old ref after our initial read.
        match self.recover_landed_queue() {
          Err(problem) => return Err(problem)
          Ok(_) => ()
        }
        match self.db.get_queue_entry(cell_id) {
          Ok(Some(qe)) if qe.status == "landed" =>
            return Err(InvalidTransition("cell " + cell_id + " already landed at " + qe.commit_oid))
          _ => return Err(e)
        }
      }
      Ok(_) => ()
    }
    let updated = match self.db.transition(
      role="supervisor",
      cell_id~,
      expected_version=pre_ver,
      target_state="submitted",
      candidate=Some(commit_oid),
      candidate_ref=Some("refs/candidates/" + cell_id),
      reason~,
      disk_bytes~,
    ) {
      Ok(r) => r
      Err(e) => {
        // Best-effort CAS rollback so refs/candidates/<cell> never drifts ahead of SQLite on a race.
        let rb_cmd = @cells.build_publish_candidate_args(
          self.hub_path,
          cell_id,
          old_candidate_oid,
          expected_old_oid=commit_oid,
        )
        ignore(run_cmd(rb_cmd, env=[("CELL_ROLE", "supervisor")]))
        return Err(e)
      }
    }
    ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="completed", target_commit=Some(commit_oid)))
    return Ok(updated)
  }

  let obs_ver = if rec.state == "created" {
    rec = match self.db.transition(
      role="supervisor", cell_id~, expected_version=pre_ver,
      target_state="running", reason="implicit_start", cgroup_observed=true,
    ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    rec.version
  } else {
    pre_ver
  }
  let commit_oid = match run_cmd_checked(
    ["git", "-C", rec.path, "rev-parse", "HEAD"],
    env=self.cell_object_env(rec.path),
  ) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  let op_id = "submit-" + cell_id
  ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="importing", target_commit=Some(commit_oid)))
  match self.import_cell_objects_to_hub(rec.path, commit_oid, rec.base) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="ref_publishing", target_commit=Some(commit_oid)))
  // Wired directly to `@cells.build_publish_candidate_args`!
  let pub_cmd = @cells.build_publish_candidate_args(self.hub_path, cell_id, commit_oid)
  match run_cmd_checked(pub_cmd, env=[("CELL_ROLE", "supervisor")]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let updated = match self.db.transition(
    role="supervisor",
    cell_id~,
    expected_version=obs_ver,
    target_state="submitted",
    candidate=Some(commit_oid),
    candidate_ref=Some("refs/candidates/" + cell_id),
    reason~,
    disk_bytes~,
  ) {
    Ok(r) => r
    Err(e) => {
      ignore(
        run_cmd(
          ["git", "-C", self.hub_path, "update-ref", "-d", "refs/candidates/" + cell_id, commit_oid],
          env=[("CELL_ROLE", "supervisor")],
        ),
      )
      return Err(e)
    }
  }
  ignore(self.db.record_journal(op_id~, op_type="submit", cell=cell_id, phase="completed", target_commit=Some(commit_oid)))
  Ok(updated)
}

///|
fn WorktreeCellsManager::salvage_cell(
  self : WorktreeCellsManager,
  cell_id : String,
  cell_path : String,
  base_oid : String,
  max_salvage_bytes : Int64,
) -> Result[(String?, Int64), HostError] {
  if !path_is_dir(cell_path) {
    return Ok((None, 0L))
  }
  let obj_env = self.cell_object_env(cell_path)
  let st = run_cmd(["git", "-C", cell_path, "status", "--porcelain", "--untracked-files=all"], env=obj_env)
  if st.returncode != 0 || str_trim(st.stdout).length() == 0 {
    return Ok((None, 0L))
  }

  let mut staged_bytes = 0L
  let mut staged_any = false
  let skipped : Array[String] = []
  for ln in str_split_lines(st.stdout) {
    if ln.length() < 4 {
      continue
    }
    let mut rel = str_trim(str_slice(ln, 3, ln.length()))
    let arrow = str_index_of(rel, " -> ")
    if arrow >= 0 {
      rel = str_trim(str_slice(rel, arrow + 4, rel.length()))
    }
    if rel.length() >= 2 && rel[0].to_int() == 34 && rel[rel.length() - 1].to_int() == 34 {
      rel = str_slice(rel, 1, rel.length() - 1)
    }
    if is_excluded_relpath(rel) {
      continue
    }
    let full = path_join(cell_path, rel)
    match host_lstat(full) {
      Found(info) =>
        if info.kind == 1 {
          if staged_bytes + info.size > max_salvage_bytes {
            skipped.push(rel + " (" + info.size.to_string() + "B)")
            continue
          }
          staged_bytes = staged_bytes + info.size
          ignore(run_cmd(["git", "-C", cell_path, "add", "--", rel], env=obj_env))
          staged_any = true
        }
      NotFound => {
        ignore(run_cmd(["git", "-C", cell_path, "add", "-u", "--", rel], env=obj_env))
        staged_any = true
      }
      OsErr(_) => ()
    }
  }
  if !staged_any {
    return Ok((None, 0L))
  }

  let mut msg = "salvage " + cell_id
  if skipped.length() > 0 {
    let cap_n = if skipped.length() > 20 { 20 } else { skipped.length() }
    let head_sk : Array[String] = []
    let mut k = 0
    while k < cap_n { head_sk.push(skipped[k]); k = k + 1 }
    msg = msg + "\n\nskipped_oversize: " + str_join(head_sk, ", ")
  }
  let commit_env : Array[(String, String)] = []
  for kv in obj_env { commit_env.push(kv) }
  commit_env.push(("GIT_AUTHOR_NAME", "cell-collector"))
  commit_env.push(("GIT_AUTHOR_EMAIL", "collector@local"))
  commit_env.push(("GIT_COMMITTER_NAME", "cell-collector"))
  commit_env.push(("GIT_COMMITTER_EMAIL", "collector@local"))
  commit_env.push(("CELL_ROLE", "collector"))

  let c_res = run_cmd(
    ["git", "-C", cell_path, "-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", msg],
    env=commit_env,
  )
  if c_res.returncode != 0 {
    return Ok((None, 0L))
  }
  let salvage_oid = match run_cmd_checked(["git", "-C", cell_path, "rev-parse", "HEAD"], env=obj_env) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  match self.import_cell_objects_to_hub(cell_path, salvage_oid, base_oid) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let sref = "refs/salvage/" + cell_id
  match run_cmd_checked(
    ["git", "-C", self.hub_path, "update-ref", sref, salvage_oid],
    env=[("CELL_ROLE", "collector")],
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ignore(self.db.inc_counter("salvage_count", delta=1L))
  ignore(self.db.inc_counter("salvage_bytes", delta=staged_bytes))
  Ok((Some(sref), staged_bytes))
}

///|
/// Hardened 8-step idempotent reclaim sequence (P0-12, P1-02, W7.2 salvage crash recovery, W9.4 takeover).
fn WorktreeCellsManager::reclaim_cell(
  self : WorktreeCellsManager,
  cell_id : String,
  reason? : String = "reclaim",
  dry_run? : Bool = false,
  drop_candidate_ref? : Bool = false,
  allow_unregistered? : Bool = false,
  unregistered_path? : String? = None,
  expected_version? : Int64? = None,
  takeover? : Bool = false,
) -> Result[ReclaimResult, HostError] {
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if meta_get(cfg, "healthy", "0") != "1" {
    return Err(RegistryUnreachable("collector fail-closed: registry unhealthy"))
  }
  let mut rec_opt = match self.db.get_cell(cell_id) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec_opt is None && !allow_unregistered {
    return Err(CellErr("cell not found in registry: " + cell_id))
  }
  if dry_run {
    let planned_names : Array[String] = ["claim_fence"]
    match rec_opt {
      Some(r0) => {
        let now = match self.db.now_ms() {
          Ok(n) => n
          Err(e) => return Err(e)
        }
        let reg = self.build_model_registry(cfg, now, [r0], "reclaim_dry")
        let wt_meta_d = path_join(path_join(self.hub_path, "worktrees"), cell_id)
        let has_dir = path_exists(r0.path)
        let has_meta = path_is_dir(wt_meta_d)
        let is_locked = path_exists(path_join(wt_meta_d, "locked"))
        let has_live_procs = !self.observe_cell_cgroup(cell_id).is_confirmed_dead()
        let has_unsub = has_dir && r0.candidate is None && r0.state != "submitted"
        match @cells.plan_reclaim(
          reg,
          @cells.Collector,
          cell_id,
          has_unsub,
          has_live_procs,
          has_dir,
          has_meta,
          is_locked,
          drop_candidate_ref,
          true,
          reason,
        ) {
          Ok(plan) =>
            for act in plan {
              planned_names.push(act.step.as_wire_string())
            }
          Err(@cells.InvalidTransition(_)) =>
            return Err(InvalidTransition("refusing dry-run reclaim on live leased cell " + cell_id))
          Err(@cells.RegistryUnreachable(m)) => return Err(RegistryUnreachable(m))
          Err(e) => return Err(CellErr(cell_err_to_string(e)))
        }
      }
      None => {
        for s in ["kill_cgroup", "unlock", "quarantine", "prune_metadata", "delete_trash"] {
          planned_names.push(s)
        }
        if drop_candidate_ref {
          planned_names.push("drop_refs")
        }
      }
    }
    return Ok({
      cell: cell_id,
      dry_run: true,
      salvage_ref: None,
      collector_fence: None,
      steps: planned_names,
      state: match rec_opt {
        Some(r) => r.state
        None => "unregistered"
      },
    })
  }

  let steps_done : Array[String] = []
  let op_id = "reclaim-" + cell_id
  let mut fence : Int64? = None
  let mut cell_path = ""

  // Step 0 (P1-02 / W9.4): Atomically claim exclusive monotonic collector ownership BEFORE signaling or FS edits!
  match rec_opt {
    Some(r0) => {
      if r0.state == "reclaimed" {
        return Ok({
          cell: cell_id,
          dry_run: false,
          salvage_ref: r0.salvage_ref,
          collector_fence: Some(r0.collector_fence),
          steps: [],
          state: "reclaimed",
        })
      }
      let obs_ver = expected_version.unwrap_or(r0.version)
      let claimed = match self.db.claim_for_reclaim(
        role="collector",
        cell_id~,
        expected_version=obs_ver,
        collector_id=self.collector_id,
        reason~,
        takeover~,
      ) {
        Ok(c) => c
        Err(e) => return Err(e)
      }
      rec_opt = Some(claimed)
      fence = Some(claimed.collector_fence)
      cell_path = claimed.path
      steps_done.push("claim_fence:" + claimed.collector_fence.to_string())
      ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="claimed"))
    }
    None =>
      cell_path = unregistered_path.unwrap_or(path_join(self.cells_root, cell_id))
  }

  fn assert_still_owner(
    mgr : WorktreeCellsManager,
    rec_o : DbCellRow?,
    f_o : Int64?,
    cid : String,
  ) -> Result[Unit, HostError] {
    match (rec_o, f_o) {
      (Some(_), Some(f)) =>
        match mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=f) {
          Ok(_) => Ok(())
          Err(e) => Err(e)
        }
      _ => Ok(())
    }
  }

  // Step 1 (P0-12): Verify ownership, kill cgroup & require POSITIVE confirmation of dead/empty cgroup!
  match assert_still_owner(self, rec_opt, fence, cell_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let obs = kill_cell_cgroup(
    cell_id,
    observer=Some(fn(c) { self.observe_cell_cgroup(c) }),
    unit_namespace=self.unit_namespace(),
  )
  match obs {
    @cells.ObservationError(detail) => {
      ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="blocked_obs_error"))
      return Err(
        ProcessObservationError(
          "refusing to reclaim " + cell_id + ": cgroup observation error (" + detail + "); recoverable state retained"
        )
      )
    }
    @cells.Populated(n) =>
      return Err(ProcessesStillAlive("cell=" + cell_id + " still has processes in cgroup: " + n.to_string()))
    @cells.ConfirmedAbsent | @cells.ConfirmedEmpty => ()
  }
  let obs_label = match obs {
    @cells.ConfirmedAbsent => "absent"
    _ => "empty"
  }
  steps_done.push("kill_cgroup:" + obs_label)
  ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="killed"))

  // Step 2: Salvage unsubmitted changes + W7.2 crash-recovery check for existing refs/salvage/<cell> + CAS-mark Sealed!
  let mut salvage_ref : String? = None
  match rec_opt {
    Some(r1) => {
      match assert_still_owner(self, rec_opt, fence, cell_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let was_submitted = r1.candidate is Some(_) || r1.state == "submitted"
      if !was_submitted && r1.salvage_ref is None && path_is_dir(cell_path) {
        let max_sb = meta_get_i64(cfg, "max_salvage_bytes", 52_428_800L)
        match self.salvage_cell(cell_id, cell_path, r1.base, max_sb) {
          Ok((Some(sref), _)) => {
            salvage_ref = Some(sref)
            steps_done.push("salvage:" + sref)
          }
          Ok((None, _)) => ()
          Err(e) => return Err(e)
        }
      }
      // W7.2 FIX: Before sealing with salvage_ref=None, check if `refs/salvage/<cell>` ALREADY exists
      // in `hub.git` (e.g. previous collector crashed right after `update-ref` and before SQLite seal)!
      if salvage_ref is None && r1.salvage_ref is None {
        let candidate_sref = "refs/salvage/" + cell_id
        let chk = run_cmd(["git", "-C", self.hub_path, "show-ref", "--verify", "--quiet", candidate_sref])
        if chk.returncode == 0 {
          salvage_ref = Some(candidate_sref)
          steps_done.push("salvage_recovered:" + candidate_sref)
        }
      }
      if r1.state != "sealed" && r1.state != "reclaimed" {
        let sealed_rec = match self.db.transition(
          role="collector",
          cell_id~,
          expected_version=r1.version,
          target_state="sealed",
          cgroup_observation=Some(obs),
          expected_fence=fence,
          collector_id=Some(self.collector_id),
          salvage_ref~,
          reason~,
        ) {
          Ok(r) => r
          Err(e) => return Err(e)
        }
        rec_opt = Some(sealed_rec)
        steps_done.push("seal")
        ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="sealed"))
      }
    }
    None => ()
  }

  // Step 3: Verify ownership & unlock worktree deliberately (NEVER `remove -f -f`)
  match assert_still_owner(self, rec_opt, fence, cell_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let wt_meta = path_join(path_join(self.hub_path, "worktrees"), cell_id)
  if path_is_dir(wt_meta) {
    let lock_file = path_join(wt_meta, "locked")
    if path_exists(lock_file) {
      ignore(run_cmd(["git", "-C", self.hub_path, "worktree", "unlock", cell_path]))
      if path_exists(lock_file) && path_exists(path_join(wt_meta, "cell.marker.json")) {
        ignore(host_unlink(lock_file))
      }
    }
    steps_done.push("unlock")
  }

  // Step 4: Verify ownership & atomic quarantine rename into .trash on same volume
  match assert_still_owner(self, rec_opt, fence, cell_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut trash_dst : String? = None
  if path_exists(cell_path) {
    ignore(host_mkdir_p(self.trash_root))
    let qname = cell_id + "." + ffi_getpid().to_string() + "." + ffi_time_now_ns().to_string()
    let dst = path_join(self.trash_root, qname)
    let rrc = host_rename(cell_path, dst)
    if rrc != 0 {
      return Err(CellErr("atomic quarantine rename failed errno=" + (-rrc).to_string()))
    }
    trash_dst = Some(dst)
    steps_done.push("quarantine")
    ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="quarantined"))
  }

  // Step 5: Checked `git worktree prune`
  match assert_still_owner(self, rec_opt, fence, cell_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match run_cmd_checked(["git", "-C", self.hub_path, "worktree", "prune"]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  steps_done.push("prune_metadata")
  ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="pruned"))

  // Step 6: Synchronous trash deletion (incl. any prior crash leftovers) BEFORE Reclaimed
  match assert_still_owner(self, rec_opt, fence, cell_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut deleted_any = false
  match trash_dst {
    Some(dst) if path_exists(dst) => {
      let rc = host_rm_rf(dst)
      if rc != 0 {
        return Err(CellErr("trash rm_rf failed on " + dst))
      }
      deleted_any = true
    }
    _ => ()
  }
  if path_is_dir(self.trash_root) {
    let prefix = cell_id + "."
    match host_listdir(self.trash_root) {
      Ok(entries) =>
        for entry in entries {
          if str_starts_with(entry, prefix) {
            let leftover = path_join(self.trash_root, entry)
            if path_exists(leftover) {
              let rc = host_rm_rf(leftover)
              if rc != 0 {
                return Err(CellErr("trash cleanup failed on " + leftover))
              }
              deleted_any = true
            }
          }
        }
      Err(_) => ()
    }
  }
  if deleted_any {
    steps_done.push("delete_trash")
  }

  // Step 7: Drop candidate ref if requested
  if drop_candidate_ref {
    match assert_still_owner(self, rec_opt, fence, cell_id) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    ignore(
      run_cmd(
        ["git", "-C", self.hub_path, "update-ref", "-d", "refs/candidates/" + cell_id],
        env=[("CELL_ROLE", "collector")],
      )
    )
    steps_done.push("drop_refs")
  }

  // Step 8: CAS-mark Reclaimed & close journal
  match rec_opt {
    Some(r2) if r2.state != "reclaimed" => {
      let final_r = match self.db.transition(
        role="collector",
        cell_id~,
        expected_version=r2.version,
        target_state="reclaimed",
        expected_fence=fence,
        collector_id=Some(self.collector_id),
        reason~,
      ) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      rec_opt = Some(final_r)
      steps_done.push("mark_reclaimed")
    }
    _ => ()
  }
  ignore(self.db.record_journal(op_id~, op_type="reclaim", cell=cell_id, phase="completed"))

  let final_sref = match salvage_ref {
    Some(s) => Some(s)
    None =>
      match rec_opt {
        Some(r) => r.salvage_ref
        None => None
      }
  }
  let final_state = match rec_opt {
    Some(r) => r.state
    None => "unregistered_reclaimed"
  }
  Ok({
    cell: cell_id,
    dry_run: false,
    salvage_ref: final_sref,
    collector_fence: fence,
    steps: steps_done,
    state: final_state,
  })
}

///|
fn WorktreeCellsManager::expire_salvage_refs(
  self : WorktreeCellsManager,
  dry_run? : Bool = false,
) -> Result[Array[String], HostError] {
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if meta_get(cfg, "healthy", "0") != "1" {
    return Err(RegistryUnreachable("fail-closed: registry unhealthy"))
  }
  let now = match self.db.now_ms() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let recs = match self.db.list_cells() {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let dropped : Array[String] = []
  for rec in recs {
    match (rec.salvage_ref, rec.salvage_expires_ms) {
      (Some(sref), Some(sexp)) if now >= sexp => {
        if !dry_run {
          let chk = run_cmd(["git", "-C", self.hub_path, "show-ref", "--verify", "--quiet", sref])
          if chk.returncode == 0 {
            match run_cmd_checked(
              ["git", "-C", self.hub_path, "update-ref", "-d", sref],
              env=[("CELL_ROLE", "collector")],
            ) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
        }
        dropped.push(sref)
      }
      _ => ()
    }
  }
  Ok(dropped)
}

///|
/// W9.2 & Gap 83 FIX: Live-cell guard on `prune_now`!
/// Checks BOTH the SQLite atomic guard AND shared `@cells.can_run_prune_now` before `git gc --prune=now`.
fn WorktreeCellsManager::run_hub_gc(
  self : WorktreeCellsManager,
  prune_now? : Bool = false,
) -> Result[Int64, HostError] {
  let t0 = ffi_mono_now_ms()
  if prune_now {
    let cfg = match self.db.get_config() {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let now = match self.db.now_ms() {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    let recs = match self.db.list_cells() {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let reg = self.build_model_registry(cfg, now, recs, "prune_now")
    match @cells.can_run_prune_now(reg) {
      Err(@cells.RegistryUnreachable(m)) => return Err(RegistryUnreachable(m))
      Err(@cells.LiveCellsActive(m)) => return Err(LiveCellsActive(m))
      Err(e) => return Err(CellErr(cell_err_to_string(e)))
      Ok(_) => ()
    }
    match self.db.check_prune_now_guard() {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    ignore(
      run_cmd(
        ["git", "-C", self.hub_path, "reflog", "expire", "--expire-unreachable=now", "--all"],
        env=[("CELL_ROLE", "collector")],
      )
    )
    match run_cmd_checked(
      ["git", "-c", "gc.packRefs=false", "-C", self.hub_path, "gc", "-q", "--prune=now"],
      env=[("CELL_ROLE", "collector")],
    ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  } else {
    match run_cmd_checked(
      ["git", "-c", "gc.packRefs=false", "-C", self.hub_path, "gc", "-q", "--prune=3.days.ago"],
      env=[("CELL_ROLE", "collector")],
    ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let elapsed = ffi_mono_now_ms() - t0
  ignore(self.db.set_counter_max("last_maint_ms", elapsed))
  Ok(elapsed)
}

// ============================================================================
// Bidirectional Reconciliation — ALL 7 Rows + Opus 01b W7.3, W9.6, W9.4 Fixes!
// ============================================================================

///|
fn WorktreeCellsManager::parse_porcelain_worktrees(
  self : WorktreeCellsManager,
) -> Result[Array[PorcelainWorktree], HostError] {
  let res = match run_cmd_checked(["git", "-C", self.hub_path, "worktree", "list", "--porcelain"]) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let entries : Array[PorcelainWorktree] = []
  let mut has_cur = false
  let mut cur_path = ""
  let mut cur_bare = false
  let mut cur_locked = false
  let mut cur_lock_reason = ""
  let mut cur_prunable = false

  for line in str_split_lines(res.stdout) {
    if str_trim(line).length() == 0 {
      if has_cur {
        entries.push({
          path: cur_path, bare: cur_bare, locked: cur_locked,
          lock_reason: cur_lock_reason, prunable: cur_prunable,
        })
        has_cur = false
        cur_path = ""
        cur_bare = false
        cur_locked = false
        cur_lock_reason = ""
        cur_prunable = false
      }
      continue
    }
    if str_starts_with(line, "worktree ") {
      has_cur = true
      cur_path = str_trim(str_slice(line, 9, line.length()))
    } else if line == "bare" {
      cur_bare = true
    } else if line == "locked" {
      cur_locked = true
      cur_lock_reason = ""
    } else if str_starts_with(line, "locked ") {
      cur_locked = true
      cur_lock_reason = str_trim(str_slice(line, 7, line.length()))
    } else if str_starts_with(line, "prunable") {
      cur_prunable = true
    }
  }
  if has_cur {
    entries.push({
      path: cur_path, bare: cur_bare, locked: cur_locked,
      lock_reason: cur_lock_reason, prunable: cur_prunable,
    })
  }
  Ok(entries)
}

///|
fn WorktreeCellsManager::inspect_worktree_marker(
  self : WorktreeCellsManager,
  wt_path : String,
  lock_reason : String,
) -> (Bool, String?, String?) {
  let wt_meta_root = path_join(self.hub_path, "worktrees")
  let target_norm = path_norm(wt_path)
  if path_is_dir(wt_meta_root) {
    match host_listdir(wt_meta_root) {
      Ok(names) =>
        for name in names {
          let mdir = path_join(wt_meta_root, name)
          let gitdir_file = path_join(mdir, "gitdir")
          if !path_is_file(gitdir_file) {
            continue
          }
          match host_read_text_full(gitdir_file) {
            Ok(raw) => {
              let rec_path = str_trim(raw)
              if path_norm(path_dirname(rec_path)) == target_norm {
                let marker_file = path_join(mdir, "cell.marker.json")
                if path_is_file(marker_file) {
                  match host_read_text_full(marker_file) {
                    Ok(mtxt) =>
                      try {
                        let j = @json.parse(mtxt)
                        match j {
                          Object(obj) =>
                            match obj.get("cell") {
                              Some(String(cid)) => return (true, Some(cid), Some(name))
                              _ => return (true, Some(name), Some(name))
                            }
                          _ => return (true, Some(name), Some(name))
                        }
                      } catch {
                        _ => return (true, Some(name), Some(name))
                      }
                    Err(_) => return (true, Some(name), Some(name))
                  }
                }
                if str_starts_with(lock_reason, "cell=") {
                  let cid = str_trim(str_slice(lock_reason, 5, lock_reason.length()))
                  return (true, Some(cid), Some(name))
                }
                return (false, None, Some(name))
              }
            }
            Err(_) => continue
          }
        }
      Err(_) => ()
    }
  }
  if str_starts_with(lock_reason, "cell=") {
    let cid = str_trim(str_slice(lock_reason, 5, lock_reason.length()))
    return (true, Some(cid), Some(cid))
  }
  (false, None, None)
}

///|
/// One complete bidirectional reconciliation pass (ALL 7 rows + P0-12 / P1-02 + Opus 01b W7.3, W9.6, W9.4).
fn WorktreeCellsManager::reconcile(
  self : WorktreeCellsManager,
  dry_run? : Bool = false,
) -> Result[ReconcileReport, HostError] {
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if meta_get(cfg, "healthy", "0") != "1" {
    return Err(RegistryUnreachable("collector fail-closed: registry unhealthy during reconcile"))
  }
  let now = match self.db.now_ms() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let grace_ms = meta_get_i64(cfg, "candidate_orphan_grace_ms", 300_000L)
  let startup_grace_ms = meta_get_i64(cfg, "startup_grace_ms", 3_000L)

  if !dry_run {
    match self.recover_landed_queue() {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    ignore(self.db.expire_leases(role="collector"))
  }

  let rec_list = match self.db.list_cells() {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let records : Map[String, DbCellRow] = Map([])
  for r in rec_list {
    records.set(r.cell, r)
  }
  let pending_ids : Array[String] = []
  let pending_queue : Map[String, Bool] = Map([])
  match self.db.list_queue_entries(status=Some("pending")) {
    Ok(ql) =>
      for q in ql {
        pending_queue.set(q.cell, true)
        pending_ids.push(q.cell)
      }
    Err(_) => ()
  }

  // Gap 24 & Gap 83: Compute GC root set directly via shared `@cells.compute_roots`
  // covering active leases, retention/debug holds, waiting queued candidates, and main history roots!
  let main_roots : Array[String] = ["refs/heads/main"]
  match self.head_oid() {
    Ok(h) if h.length() > 0 => main_roots.push(h)
    _ => ()
  }
  let model_reg = self.build_model_registry(cfg, now, rec_list, "reconcile")
  let roots = match @cells.compute_roots(model_reg, pending_ids, main_history_roots=main_roots) {
    Ok(r) => r
    Err(@cells.RegistryUnreachable(m)) => return Err(RegistryUnreachable(m))
    Err(e) => return Err(CellErr(cell_err_to_string(e)))
  }

  fn is_live(cid_opt : String?) -> Bool {
    match cid_opt {
      None => false
      Some(cid) => roots.live_lease_cells.get(cid) is Some(true)
    }
  }

  fn is_protected_root(cid_opt : String?) -> Bool {
    match cid_opt {
      None => false
      Some(cid) => roots.is_cell_protected(cid)
    }
  }

  let findings : Array[HostFinding] = []

  // Row 5: Control groups in app.slice belonging ONLY to THIS registry's unique unit namespace (P1-02)
  let ns = self.unit_namespace()
  let ns_prefix = "cell-" + ns + "-"
  let app_slice = user_app_slice_cgroup_dir()
  if path_is_dir(app_slice) {
    match host_listdir(app_slice) {
      Ok(entries) =>
        for entry in entries {
          if str_starts_with(entry, ns_prefix) && str_ends_with(entry, ".scope") {
            let cid = str_slice(entry, ns_prefix.length(), entry.length() - 6)
            if !is_live(Some(cid)) {
              let obs = self.observe_cell_cgroup(cid)
              match obs {
                @cells.ObservationError(_) => {
                  findings.push({
                    kind: "process_observation_error",
                    target: cid,
                    action: "retain_recoverable_state",
                    repaired: false,
                    detail: None,
                    age_ms: None,
                  })
                  continue
                }
                _ => ()
              }
              findings.push({
                kind: "orphan_cgroup",
                target: cid,
                action: "kill_and_remove_cgroup",
                repaired: !dry_run,
                detail: None,
                age_ms: None,
              })
              if !dry_run {
                ignore(
                  kill_cell_cgroup(
                    cid,
                    observer=Some(fn(c) { self.observe_cell_cgroup(c) }),
                    unit_namespace=ns,
                  )
                )
              }
            }
          }
        }
      Err(_) => ()
    }
  }

  // Rows 1, 2, 4: Inspect git worktrees
  let known_wt_paths : Map[String, Bool] = Map([])
  let wt_list = match self.parse_porcelain_worktrees() {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  for wt in wt_list {
    if wt.bare {
      continue
    }
    let wpath = path_norm(wt.path)
    known_wt_paths.set(wpath, true)
    if str_starts_with(wt.lock_reason, "validation-pool=") {
      continue
    }
    let (has_marker, cid_opt, _meta_name) = self.inspect_worktree_marker(wpath, wt.lock_reason)
    let dir_exists = path_exists(wpath)

    if !has_marker {
      // Row 2: Hand-made worktree without cell marker -> STRICTLY LEAVE ALONE & REPORT!
      findings.push({
        kind: "unmanaged_worktree_untouched",
        target: wpath,
        action: "leave_alone_and_report",
        repaired: false,
        detail: None,
        age_ms: None,
      })
      continue
    }

    if !dir_exists {
      // Row 4 (P0-12 / F03 & W9.4): Worktree metadata without directory
      let tgt = cid_opt.unwrap_or(wpath)
      if dry_run {
        findings.push({
          kind: "orphan_worktree_meta",
          target: tgt,
          action: "git_worktree_prune",
          repaired: false,
          detail: None,
          age_ms: None,
        })
        continue
      }
      match cid_opt {
        Some(cid) if records.get(cid) is Some(_) => {
          let cur_opt = self.db.get_cell(cid).unwrap_or(None)
          match cur_opt {
            Some(cur) if cur.state != "reclaimed" => {
              // W9.4: Check if actively owned by another collector or needs takeover!
              let cur_model = cur.to_cell_record()
              if @cells.is_owned_by_active_other_collector(cur_model, self.collector_id, now) {
                findings.push({
                  kind: "active_other_collector_lease",
                  target: cid,
                  action: "skip_active_owner",
                  repaired: false,
                  detail: None,
                  age_ms: None,
                })
                continue
              }
              let use_takeover = @cells.needs_collector_takeover(cur_model, self.collector_id, now)
              if is_live(Some(cid)) {
                let obs = self.observe_cell_cgroup(cid)
                if !obs.is_confirmed_dead() {
                  findings.push({
                    kind: "missing_dir_with_live_or_unobservable_procs",
                    target: cid,
                    action: "retain_until_dead_or_expired",
                    repaired: false,
                    detail: None,
                    age_ms: None,
                  })
                  continue
                }
                ignore(
                  self.db.transition(
                    role="collector", cell_id=cid, expected_version=cur.version,
                    target_state="abandoned", reason="missing_dir_confirmed_dead",
                  )
                )
              }
              match self.reclaim_cell(cid, reason="reconcile_row4_missing_dir", takeover=use_takeover) {
                Ok(_) =>
                  findings.push({
                    kind: "orphan_worktree_meta",
                    target: cid,
                    action: "git_worktree_prune",
                    repaired: true,
                    detail: if use_takeover { Some("takeover=true") } else { None },
                    age_ms: None,
                  })
                Err(ProcessObservationError(m)) | Err(ProcessesStillAlive(m)) =>
                  findings.push({
                    kind: "process_observation_error",
                    target: cid,
                    action: "retain_recoverable_state",
                    repaired: false,
                    detail: Some(m),
                    age_ms: None,
                  })
                Err(CollectorFenceMismatch(m)) | Err(CasVersionMismatch(m)) =>
                  findings.push({
                    kind: "collector_race_skipped",
                    target: cid,
                    action: "retry_next_pass",
                    repaired: false,
                    detail: Some(m),
                    age_ms: None,
                  })
                Err(e) => return Err(e)
              }
            }
            _ => ()
          }
        }
        _ => {
          let obs = match cid_opt {
            Some(cid) =>
              kill_cell_cgroup(
                cid,
                observer=Some(fn(c) { self.observe_cell_cgroup(c) }),
                unit_namespace=ns,
              )
            None => @cells.ConfirmedAbsent
          }
          if obs.is_confirmed_dead() {
            match cid_opt {
              Some(cid) => {
                let lock_f = path_join(path_join(path_join(self.hub_path, "worktrees"), cid), "locked")
                if path_exists(lock_f) {
                  ignore(host_unlink(lock_f))
                }
              }
              None => ()
            }
            match run_cmd_checked(["git", "-C", self.hub_path, "worktree", "prune"]) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            findings.push({
              kind: "orphan_worktree_meta",
              target: tgt,
              action: "git_worktree_prune",
              repaired: true,
              detail: None,
              age_ms: None,
            })
          } else {
            findings.push({
              kind: "process_observation_error",
              target: tgt,
              action: "retain_recoverable_state",
              repaired: false,
              detail: None,
              age_ms: None,
            })
          }
        }
      }
      continue
    }

    // Row 1: Marked worktree not covered by live lease, retention hold, or waiting candidate root
    if !is_protected_root(cid_opt) {
      let tgt = cid_opt.unwrap_or(wpath)
      if dry_run {
        findings.push({
          kind: "orphan_worktree_marked",
          target: tgt,
          action: "run_reclaim_sequence",
          repaired: false,
          detail: None,
          age_ms: None,
        })
      } else {
        match cid_opt {
          Some(cid) => {
            // W9.4 FIX: Check persisted collector lease in SQLite!
            let (skip_active, use_takeover) = match self.db.get_cell(cid).unwrap_or(None) {
              Some(cur) => {
                let m = cur.to_cell_record()
                (
                  @cells.is_owned_by_active_other_collector(m, self.collector_id, now),
                  @cells.needs_collector_takeover(m, self.collector_id, now),
                )
              }
              None => (false, false)
            }
            if skip_active {
              findings.push({
                kind: "active_other_collector_lease",
                target: cid,
                action: "skip_active_owner",
                repaired: false,
                detail: None,
                age_ms: None,
              })
              continue
            }
            let allow_unreg = !(records.get(cid) is Some(_))
            match self.reclaim_cell(
              cid,
              reason="reconcile_row1_no_live_lease",
              allow_unregistered=allow_unreg,
              unregistered_path=Some(wpath),
              takeover=use_takeover,
            ) {
              Ok(_) =>
                findings.push({
                  kind: "orphan_worktree_marked",
                  target: cid,
                  action: "run_reclaim_sequence",
                  repaired: true,
                  detail: if use_takeover { Some("takeover=true") } else { None },
                  age_ms: None,
                })
              Err(ProcessObservationError(m)) | Err(ProcessesStillAlive(m)) =>
                findings.push({
                  kind: "process_observation_error",
                  target: cid,
                  action: "retain_recoverable_state",
                  repaired: false,
                  detail: Some(m),
                  age_ms: None,
                })
              Err(CollectorFenceMismatch(m)) | Err(CasVersionMismatch(m)) =>
                findings.push({
                  kind: "collector_race_skipped",
                  target: cid,
                  action: "retry_next_pass",
                  repaired: false,
                  detail: Some(m),
                  age_ms: None,
                })
              Err(e) => return Err(e)
            }
          }
          None => ()
        }
      }
    }
  }

  // Row 3: Directory under cells_root without worktree metadata
  // W9.6 FIX: Re-check SQLite `cells` inside a BEGIN IMMEDIATE transaction AND re-check
  // git worktree metadata BEFORE quarantining/deleting any directory so concurrently created
  // cells are NEVER deleted!
  if path_is_dir(self.cells_root) {
    match host_listdir(self.cells_root) {
      Ok(names) =>
        for name in names {
          if name == ".trash" || name == ".validation" {
            continue
          }
          let full = path_norm(path_join(self.cells_root, name))
          if !path_is_dir(full) {
            continue
          }
          if known_wt_paths.get(full) is Some(true) {
            continue
          }
          let in_reg_tx = match self.db.is_dir_registered_non_reclaimed_tx(full, name) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          let meta_now_exists = path_is_file(
            path_join(path_join(path_join(self.hub_path, "worktrees"), name), "gitdir")
          )
          if !@proofs.can_quarantine_row3_dir(in_reg_tx, meta_now_exists) {
            continue
          }
          findings.push({
            kind: "orphan_cell_dir",
            target: full,
            action: "quarantine_and_delete",
            repaired: !dry_run,
            detail: None,
            age_ms: None,
          })
          if !dry_run {
            ignore(host_mkdir_p(self.trash_root))
            let qdst = path_join(
              self.trash_root,
              "orphan-" + name + "." + ffi_getpid().to_string() + "." + ffi_time_now_ns().to_string(),
            )
            if host_rename(full, qdst) == 0 {
              ignore(host_rm_rf(qdst))
            }
          }
        }
      Err(_) => ()
    }
  }

  // Row 6: refs/candidates/* without a queue entry
  let refs_res = run_cmd([
    "git", "-C", self.hub_path, "for-each-ref",
    "--format=%(refname) %(committerdate:unix)", "refs/candidates/",
  ])
  if refs_res.returncode == 0 {
    for line in str_split_lines(refs_res.stdout) {
      let parts = str_split_ws(line)
      if parts.length() == 0 {
        continue
      }
      let refname = parts[0]
      if !str_starts_with(refname, "refs/candidates/") {
        continue
      }
      let cid = str_slice(refname, 16, refname.length())
      if pending_queue.get(cid) is Some(true) || roots.is_ref_protected(refname) {
        continue
      }
      let ref_file = path_join(self.hub_path, refname)
      let ref_ts_ms = match records.get(cid) {
        Some(r) => r.updated_ms
        None =>
          match host_lstat(ref_file) {
            Found(st) => st.mtime_ms
            _ =>
              if parts.length() > 1 {
                parse_i64_strict(parts[1]).unwrap_or(0L) * 1000L
              } else {
                0L
              }
          }
      }
      let age_ms = if now > ref_ts_ms { now - ref_ts_ms } else { 0L }
      let past_grace = age_ms >= grace_ms
      findings.push({
        kind: "orphan_candidate_ref",
        target: refname,
        action: if past_grace { "delete_orphan_candidate_ref" } else { "report_in_grace" },
        repaired: !dry_run && past_grace,
        detail: None,
        age_ms: Some(age_ms),
      })
      if !dry_run && past_grace {
        ignore(
          run_cmd(
            ["git", "-C", self.hub_path, "update-ref", "-d", refname],
            env=[("CELL_ROLE", "collector")],
          )
        )
      }
    }
  }

  // Row 7: Lease in state Running without a control group with processes -> Mark Abandoned
  // P0-12 & W7.3 / W5.2 FIX: Wired directly into `@proofs.can_mark_stale_running`!
  // NEVER abandons `created` cells, NEVER abandons on `ObservationError`, and NEVER abandons
  // a starting cell on `ConfirmedAbsent` within `startup_grace_ms` before cgroup observation!
  for rec in rec_list {
    if rec.state == "running" {
      let obs = self.observe_cell_cgroup(rec.cell)
      let (is_err, is_pop, is_empty, obs_name) = match obs {
        @cells.ObservationError(_) => (true, false, false, "observation_error")
        @cells.Populated(_) => (false, true, false, "populated")
        @cells.ConfirmedEmpty => (false, false, true, "empty")
        @cells.ConfirmedAbsent => (false, false, false, "absent")
      }
      if is_err {
        findings.push({
          kind: "process_observation_error",
          target: rec.cell,
          action: "retain_recoverable_state",
          repaired: false,
          detail: None,
          age_ms: None,
        })
        continue
      }
      let started = match rec.started_ms {
        Some(s) => s
        None => rec.updated_ms
      }
      let safe_started = if started <= now { started } else { now }
      let safe_grace = if startup_grace_ms >= 0L { startup_grace_ms } else { 0L }
      if @proofs.can_mark_stale_running(
          rec.cgroup_observed,
          now,
          safe_started,
          safe_grace,
          is_err,
          is_pop,
          is_empty,
        ) {
        findings.push({
          kind: "stale_running_lease",
          target: rec.cell,
          action: "mark_abandoned",
          repaired: !dry_run,
          detail: None,
          age_ms: None,
        })
        if !dry_run {
          match self.db.get_cell(rec.cell) {
            Ok(Some(cur)) if cur.state == "running" =>
              ignore(
                self.db.transition(
                  role="collector",
                  cell_id=rec.cell,
                  expected_version=cur.version,
                  target_state="abandoned",
                  reason="reconcile_row7_confirmed_" + obs_name,
                )
              )
            _ => ()
          }
        }
      }
    }
  }

  let expired_salvage = match self.expire_salvage_refs(dry_run~) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  Ok({ dry_run, findings, expired_salvage_refs: expired_salvage })
}

// ============================================================================
// Disk-Pressure Eviction (Sec 9 p.13) — Wired into `@cells.plan_eviction`!
// ============================================================================

///|
fn WorktreeCellsManager::evict_under_pressure(
  self : WorktreeCellsManager,
  dry_run? : Bool = false,
) -> Result[EvictReport, HostError] {
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if meta_get(cfg, "healthy", "0") != "1" {
    return Err(RegistryUnreachable("fail-closed: registry unhealthy during eviction"))
  }
  let high_water = meta_get_i64(cfg, "high_water_bytes", 10_737_418_240L)
  let now = match self.db.now_ms() {
    Ok(n) => n
    Err(e) => return Err(e)
  }

  fn current_total_disk(mgr : WorktreeCellsManager) -> Int64 {
    let mut cells_b = 0L
    match mgr.db.list_cells() {
      Ok(rs) =>
        for r in rs {
          if r.state != "reclaimed" {
            cells_b = cells_b + r.disk_bytes
          }
        }
      Err(_) => ()
    }
    cells_b + host_dir_size(mgr.trash_root)
  }

  let disk_before = current_total_disk(self)
  if disk_before < high_water {
    return Ok({ evicted: [], disk_before, disk_after: disk_before, high_water })
  }

  // Build verified `@cells.CellRegistry` mirror and call `@cells.plan_eviction`!
  let state_by_cell : Map[String, String] = Map([])
  let evict_recs = match self.db.list_cells() {
    Ok(rs) => {
      for r in rs {
        state_by_cell.set(r.cell, r.state)
      }
      rs
    }
    Err(e) => return Err(e)
  }
  let reg = self.build_model_registry(cfg, now, evict_recs, "evict")
  let qinfos : Array[@cells.QuarantinedDirInfo] = []
  if path_is_dir(self.trash_root) {
    match host_listdir(self.trash_root) {
      Ok(names) =>
        for name in names {
          let qpath = path_join(self.trash_root, name)
          qinfos.push({ name, disk_bytes: host_dir_size(qpath), age_ms: 1L })
        }
      Err(_) => ()
    }
  }
  let planned = match @cells.plan_eviction(reg, qinfos, disk_before) {
    Ok(p) => p
    Err(e) => return Err(CellErr(cell_err_to_string(e)))
  }

  let evicted : Array[EvictedItem] = []
  let mut projected = disk_before
  for cand in planned {
    let tier_name = match cand.tier {
      @cells.QuarantinedDir => "quarantined"
      @cells.SealedCell => "sealed"
      @cells.AbandonedCell => "abandoned"
      @cells.DebugHold => "debug_hold"
    }
    evicted.push({
      tier: tier_name,
      target: cand.target,
      bytes: cand.disk_bytes,
      state: state_by_cell.get(cand.target),
    })
    if !dry_run {
      match cand.tier {
        @cells.QuarantinedDir => {
          let qpath = path_join(self.trash_root, cand.target)
          if path_exists(qpath) {
            ignore(host_rm_rf(qpath))
          }
        }
        _ =>
          match self.reclaim_cell(cand.target, reason="disk_pressure_eviction:" + tier_name, takeover=true) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
      }
    }
    projected = if projected > cand.disk_bytes { projected - cand.disk_bytes } else { 0L }
  }

  let disk_after = if dry_run { projected } else { current_total_disk(self) }
  Ok({ evicted, disk_before, disk_after, high_water })
}

// ============================================================================
// Sandboxed Validation Pool & Object-Store Convergence (P0-03 & P0-10)
// ============================================================================

///|
fn WorktreeCellsManager::ensure_validation_worktree(
  self : WorktreeCellsManager,
  slot_id : String,
  slot_path : String,
) -> Result[String, HostError] {
  if !path_is_dir(slot_path) {
    let base = match self.head_oid() {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    match run_cmd_checked(
      [
        "git", "-c", "core.hooksPath=/dev/null", "-C", self.hub_path,
        "worktree", "add", "-q", "--detach", "--lock",
        "--reason", "validation-pool=" + slot_id,
        slot_path, base,
      ],
      env=[("CELL_ROLE", "queue")],
    ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(slot_path)
}

///|
fn WorktreeCellsManager::validate_commit_in_pool(
  self : WorktreeCellsManager,
  commit_oid : String,
  validator_cmd : Array[String],
  member_cells~ : Array[String],
  member_commits? : Array[(String, String)]? = None,
  holder? : String? = None,
  timeout_ms? : Int = @cells.DEFAULT_TIMEOUT_MS,
  memory_max_mb? : Int = @cells.SandboxPolicy::default().memory_max_mb,
  memory_swap_max_mb? : Int = @cells.SandboxPolicy::default().memory_swap_max_mb,
  tasks_max? : Int = @cells.DEFAULT_TASKS_MAX,
  cpu_quota_pct? : Int = @cells.SandboxPolicy::default().cpu_quota_pct,
  moon_home? : String? = None,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
  use_validate_runner? : Bool = false,
  validate_runner_bin? : String? = None,
) -> Result[HostValidationReceipt, HostError] {
  if validator_cmd.length() == 0 {
    return Err(ValidationRequired("validator_cmd is mandatory; refusing validator-free landing"))
  }
  match validate_policy_args(timeout_ms, tasks_max) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let resolved_mc : Array[(String, String)] = []
  match member_commits {
    Some(mcs) => {
      if mcs.length() != member_cells.length() {
        return Err(MemberCommitMismatch("member_commits length != member_cells length"))
      }
      let mut i = 0
      while i < mcs.length() {
        let (cid, oid) = mcs[i]
        if cid != member_cells[i] || oid.length() == 0 {
          return Err(MemberCommitMismatch("member_commits mismatch at index " + i.to_string()))
        }
        resolved_mc.push((cid, oid))
        i = i + 1
      }
    }
    None =>
      for cid in member_cells {
        match self.db.get_queue_entry(cid) {
          Ok(Some(qe)) if qe.commit_oid.length() > 0 => resolved_mc.push((cid, qe.commit_oid))
          _ => return Err(MemberCommitMismatch("unmapped member " + cid + " during validation"))
        }
      }
  }

  let tree_oid = match run_cmd_checked(["git", "-C", self.hub_path, "rev-parse", commit_oid + "^{tree}"]) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  let slot_holder = holder.unwrap_or("queue-" + ffi_getpid().to_string() + "-" + host_random_hex(4))
  let slot = match self.db.acquire_validation_slot(
    holder=slot_holder, commit_oid~, tree_oid~, lease_ms=timeout_ms.to_int64() + 30_000L,
  ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let slot_id = slot.slot_id
  let slot_path = slot.path
  let lease_token = slot.lease_token.unwrap_or("")
  let val_unit = "val-" + self.unit_namespace() + "-" + slot_id + "-" + host_random_hex(4)

  let result : Result[HostValidationReceipt, HostError] = {
    match self.ensure_validation_worktree(slot_id, slot_path) {
      Err(e) => Err(e)
      Ok(_) => {
        match run_cmd_checked(
          ["git", "-C", slot_path, "checkout", "-q", "--detach", "--force", commit_oid],
          env=[("CELL_ROLE", "queue")],
        ) {
          Err(e) => Err(e)
          Ok(_) => {
            ignore(run_cmd(["git", "-C", slot_path, "clean", "-fdx", "-e", "_build"]))
            let checked_tree = match run_cmd_checked(["git", "-C", slot_path, "rev-parse", "HEAD^{tree}"]) {
              Ok(r) => str_trim(r.stdout)
              Err(e) => return {
                ignore(self.db.release_validation_slot(slot_id~, lease_token~))
                Err(e)
              }
            }
            if checked_tree != tree_oid {
              Err(TreeMismatch("validation checkout tree " + checked_tree + " != expected " + tree_oid))
            } else {
              let mh_opt = resolve_moon_home(moon_home)
              let exec_argv_res : Result[Array[String], HostError] = if use_validate_runner {
                match resolve_validate_runner_bin(override_bin=validate_runner_bin) {
                  Some(vbin) => {
                    let t_s = if timeout_ms >= 1000 { (timeout_ms + 999) / 1000 } else { 1 }
                    Ok(
                      @cells.build_validate_cli_job_args(
                        vbin,
                        slot_path,
                        validator_cmd,
                        timeout_s=t_s,
                        memory_mb=memory_max_mb,
                        moon_home=mh_opt,
                        overlay_candidate=true,
                      )
                    )
                  }
                  None =>
                    Err(
                      ValidationRequired(
                        "libs/validate native binary not found; build libs/validate/cmd or set SELUNE_VALIDATE_BIN"
                      )
                    )
                }
              } else {
                let resolved_binds_res = resolve_ro_binds(extra_ro_binds, root_dir=self.root_dir, cell_path=slot_path, hub_path=self.hub_path)
                let resolved_elan_res = resolve_elan_home(elan_home, root_dir=self.root_dir, cell_path=slot_path, hub_path=self.hub_path)
                match (resolved_binds_res, resolved_elan_res) {
                  (Err(e), _) => Err(e)
                  (_, Err(e)) => Err(e)
                  (Ok(resolved_binds), Ok(resolved_elan)) => {
                    let bwrap = self.build_validation_sandbox_argv(
                      slot_path,
                      val_unit,
                      validator_cmd,
                      memory_max_mb~,
                      memory_swap_max_mb~,
                      tasks_max~,
                      cpu_quota_pct~,
                      use_cgroup=true,
                      moon_home=mh_opt,
                      elan_home=resolved_elan,
                      extra_ro_binds=resolved_binds,
                    )
                    match @cells.verify_sandbox_argv_hermetic(bwrap) {
                      Err(e) => Err(InvalidPath(cell_err_to_string(e)))
                      Ok(_) => Ok(bwrap)
                    }
                  }
                }
              }
              match exec_argv_res {
                Err(e) => Err(e)
                Ok(exec_argv) => {
                  let proc = run_cmd(exec_argv, timeout_ms~)
                  if proc.timed_out && !use_validate_runner {
                    ignore(run_cmd(["systemctl", "--user", "kill", "--signal=SIGKILL", val_unit + ".scope"], timeout_ms=5_000))
                  }
                  let passed = proc.returncode == 0 && !proc.timed_out
                  let out_text = str_prefix(proc.stdout + proc.stderr, 2000)
                  let draft : HostValidationReceipt = {
                    commit_oid,
                    tree_oid,
                    member_cells,
                    member_commits: resolved_mc,
                    validator_cmd,
                    sandboxed: true,
                    passed,
                    timed_out: proc.timed_out,
                    returncode: proc.returncode,
                    slot_id,
                    lease_token,
                    receipt_digest: "",
                    output: out_text,
                  }
                  let digest = "sha256:" + sha256_hex(draft.canonical_payload_json())
                  Ok({ ..draft, receipt_digest: digest })
                }
              }
            }
          }
        }
      }
    }
  }
  ignore(self.db.release_validation_slot(slot_id~, lease_token~))
  result
}

///|
fn WorktreeCellsManager::freeze_member_commits(
  self : WorktreeCellsManager,
  cell_ids : Array[String],
) -> Result[Array[(String, String)], HostError] {
  match self.recover_landed_queue() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let frozen : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for cid in cell_ids {
    if seen.get(cid) is Some(true) {
      return Err(MemberCommitMismatch("duplicate candidate in batch: " + cid))
    }
    seen.set(cid, true)
    let qe = match self.db.get_queue_entry(cid) {
      Ok(Some(q)) if q.commit_oid.length() > 0 => q
      _ => return Err(CellErr("unmapped candidate in batch: " + cid))
    }
    let q_oid = str_trim(qe.commit_oid)
    let ref_res = run_cmd(["git", "-C", self.hub_path, "rev-parse", "--verify", "refs/candidates/" + cid + "^{commit}"])
    if ref_res.returncode != 0 {
      return Err(MemberCommitMismatch("candidate ref refs/candidates/" + cid + " missing or invalid"))
    }
    let ref_oid = str_trim(ref_res.stdout)
    if ref_oid != q_oid {
      return Err(MemberCommitMismatch("candidate " + cid + " ref OID " + ref_oid + " != frozen queue commit_oid " + q_oid))
    }
    frozen.push((cid, q_oid))
  }
  Ok(frozen)
}

///|
fn WorktreeCellsManager::verify_and_cas_land(
  self : WorktreeCellsManager,
  expected_head~ : String,
  new_commit~ : String,
  member_cells~ : Array[String],
  receipt~ : HostValidationReceipt,
) -> Result[String, HostError] {
  // Verify role policy directly via `@cells.evaluate_ref_transaction`!
  match @cells.evaluate_ref_transaction(@cells.Queue, "refs/heads/main") {
    @cells.Veto(msg) => return Err(UnauthorizedRole(msg))
    @cells.Allow => ()
  }
  if !receipt.sandboxed || !receipt.passed {
    return Err(ValidationRequired("refusing unvalidated/unsandboxed landing for " + new_commit))
  }
  let actual_tree = match run_cmd_checked(["git", "-C", self.hub_path, "rev-parse", new_commit + "^{tree}"]) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  if actual_tree != receipt.tree_oid {
    return Err(TreeMismatch("CAS tree mismatch: commit tree " + actual_tree + " != validated " + receipt.tree_oid))
  }
  if receipt.commit_oid.length() > 0 && receipt.commit_oid != new_commit {
    return Err(MemberCommitMismatch("CAS commit_oid mismatch: " + new_commit + " != receipt " + receipt.commit_oid))
  }
  if receipt.receipt_digest.length() > 0 {
    let expected_dig = "sha256:" + sha256_hex(receipt.canonical_payload_json())
    if receipt.receipt_digest != expected_dig {
      return Err(MemberCommitMismatch("receipt_digest tamper detected"))
    }
  }
  if receipt.member_commits.length() != member_cells.length() {
    return Err(MemberCommitMismatch("receipt member_commits count mismatch"))
  }
  let mut idx = 0
  while idx < member_cells.length() {
    let (cid, expected_oid) = receipt.member_commits[idx]
    if cid != member_cells[idx] || expected_oid.length() == 0 {
      return Err(MemberCommitMismatch("member_commits[" + idx.to_string() + "] mismatch"))
    }
    idx = idx + 1
  }

  let parents_line = match run_cmd_checked(["git", "-C", self.hub_path, "rev-list", "--parents", "-n", "1", new_commit]) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  let p_tokens = str_split_ws(parents_line)
  let parent_oids : Array[String] = []
  let mut pi = 1
  while pi < p_tokens.length() {
    parent_oids.push(p_tokens[pi])
    pi = pi + 1
  }
  if parent_oids.length() == 0 || parent_oids[0] != expected_head {
    return Err(StaleHeadCas("commit parent != expected_head " + expected_head))
  }
  if parent_oids.length() != 1 + receipt.member_commits.length() {
    return Err(MemberCommitMismatch("commit parent count != expected [head + frozen member_commits]"))
  }
  let mut mi = 0
  while mi < receipt.member_commits.length() {
    if parent_oids[mi + 1] != receipt.member_commits[mi].1 {
      return Err(MemberCommitMismatch("commit parent mismatch for member " + receipt.member_commits[mi].0))
    }
    mi = mi + 1
  }

  // P0-10: Recheck every member's queue_entries commit_oid AND candidate ref OID right before CAS!
  for pair in receipt.member_commits {
    let (cid, expected_oid) = pair
    match self.db.get_queue_entry(cid) {
      Ok(Some(qe)) if str_trim(qe.commit_oid) == expected_oid => ()
      _ => return Err(MemberCommitMismatch("pre-CAS queue_entries SHA drift on " + cid))
    }
    let ref_res = run_cmd(["git", "-C", self.hub_path, "rev-parse", "--verify", "refs/candidates/" + cid + "^{commit}"])
    if ref_res.returncode != 0 || str_trim(ref_res.stdout) != expected_oid {
      return Err(MemberCommitMismatch("pre-CAS ref SHA drift on refs/candidates/" + cid))
    }
  }

  let op_id = "land-" + str_prefix(new_commit, 12)
  let cell_csv = str_join(member_cells, ",")
  match self.db.record_journal(
      op_id~, op_type="land", cell=cell_csv, phase="cas_pending",
      expected_head=Some(expected_head), target_commit=Some(new_commit),
      validated_tree=Some(actual_tree),
      members_json=Some(json_str_arr(member_cells)),
      receipt_json=Some(receipt.to_json()),
  ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Lock main and every evaluated candidate in a single Git transaction.
  let cas = publish_frozen_batch(self.hub_path, expected_head, new_commit, receipt.member_commits)
  if cas.returncode != 0 {
    ignore(self.db.record_journal(op_id~, op_type="land", cell=cell_csv, phase="cas_refused"))
    return Err(StaleHeadCas("stale CAS landing: " + str_trim(cas.stderr)))
  }
  ignore(self.db.record_journal(op_id~, op_type="land", cell=cell_csv, phase="git_landed"))
  let incomplete : Array[String] = []
  for pair in receipt.member_commits {
    let (cid, expected_oid) = pair
    match self.db.set_queue_status(cid, "landed", expected_oid) {
      Err(e) => incomplete.push(cid + ": " + e.message())
      Ok(_) => ()
    }
  }
  if !incomplete.is_empty() {
    return Err(MemberCommitMismatch("Git landed " + new_commit + ", queue reconciliation incomplete: " + str_join(incomplete, ", ")))
  }
  ignore(self.db.record_journal(op_id~, op_type="land", cell=cell_csv, phase="completed"))
  Ok(new_commit)
}

///|
/// Create a fresh detached locked cell from `target_head` on an unresolvable merge conflict
/// without mutating the conflicted cell or its worktree (Gap 22).
fn WorktreeCellsManager::recreate_conflicted_cell(
  self : WorktreeCellsManager,
  conflict_cell_id : String,
  target_head : String,
) -> Result[String, HostError] {
  let orig_task = match self.db.get_cell(conflict_cell_id) {
    Ok(Some(r)) if r.task.length() > 0 => r.task
    _ => conflict_cell_id
  }
  match self.create_cell(
    task=orig_task + ":recreate:" + conflict_cell_id,
    base=Some(target_head),
  ) {
    Ok(fresh) => Ok(fresh.cell)
    Err(e) => Err(e)
  }
}

///|
/// Return true iff `path` is a machine-generated MoonBit interface file (`pkg.generated.mbti`
/// at repo root or any subpackage `<dir>/pkg.generated.mbti`).
fn is_generated_mbti_path(path : String) -> Bool {
  path == "pkg.generated.mbti" || str_ends_with(path, "/pkg.generated.mbti")
}

///|
/// Pure object-store merge hygiene helper for `--allow-mbti-theirs`.
/// Given stdout from a conflicted `git merge-tree --write-tree`, verify that EVERY conflicted
/// path is a `pkg.generated.mbti` file with a stage-3 (`theirs`) blob, then patch ONLY those
/// entries in a temporary index (`GIT_INDEX_FILE`) to produce a clean tree OID.
/// Returns `Ok(None)` if any non-`.mbti` file conflicted or if output cannot be safely parsed.
fn WorktreeCellsManager::try_resolve_mbti_only_conflict(
  self : WorktreeCellsManager,
  mt_stdout : String,
) -> Result[String?, HostError] {
  let lines = str_split_lines(mt_stdout)
  if lines.length() < 2 {
    return Ok(None)
  }
  let base_tree = str_trim(lines[0])
  if base_tree.length() < 40 {
    return Ok(None)
  }
  let conflicted_paths : Array[String] = []
  let seen_path : Map[String, Bool] = Map([])
  let theirs_entries : Map[String, (String, String)] = Map([])
  let mut i = 1
  while i < lines.length() {
    let line = lines[i]
    if line.length() == 0 {
      break
    }
    let tab_idx = str_index_of(line, "\t")
    if tab_idx < 0 {
      return Ok(None)
    }
    let meta = str_trim(str_slice(line, 0, tab_idx))
    let path = str_slice(line, tab_idx + 1, line.length())
    if !is_generated_mbti_path(path) {
      return Ok(None)
    }
    let toks = str_split_ws(meta)
    if toks.length() != 3 {
      return Ok(None)
    }
    let mode = toks[0]
    let oid = toks[1]
    let stage = toks[2]
    if !(seen_path.get(path) is Some(true)) {
      seen_path.set(path, true)
      conflicted_paths.push(path)
    }
    if stage == "3" {
      theirs_entries.set(path, (mode, oid))
    }
    i = i + 1
  }
  if conflicted_paths.length() == 0 {
    return Ok(None)
  }
  // Require a stage-3 (`theirs`) blob for every conflicted .mbti path (do not auto-resolve modify/delete).
  for p in conflicted_paths {
    if theirs_entries.get(p) is None {
      return Ok(None)
    }
  }
  let tmp_idx = path_join(
    choose_scratch_parent(),
    ".cells-mbti-idx-" + ffi_getpid().to_string() + "-" + ffi_time_now_ns().to_string(),
  )
  let idx_env = [("GIT_INDEX_FILE", tmp_idx)]
  let out : Result[String?, HostError] = {
    match run_cmd_checked(["git", "-C", self.hub_path, "read-tree", base_tree], env=idx_env) {
      Err(e) => Err(e)
      Ok(_) => {
        let mut patch_err : HostError? = None
        for p in conflicted_paths {
          match theirs_entries.get(p) {
            Some((mode, oid)) =>
              match run_cmd_checked(
                ["git", "-C", self.hub_path, "update-index", "--cacheinfo", mode + "," + oid + "," + p],
                env=idx_env,
              ) {
                Err(e) => {
                  patch_err = Some(e)
                  break
                }
                Ok(_) => ()
              }
            None => ()
          }
        }
        match patch_err {
          Some(e) => Err(e)
          None =>
            match run_cmd_checked(["git", "-C", self.hub_path, "write-tree"], env=idx_env) {
              Ok(r) => {
                let resolved = str_trim(r.stdout)
                if resolved.length() > 0 { Ok(Some(resolved)) } else { Ok(None) }
              }
              Err(e) => Err(e)
            }
        }
      }
    }
  }
  ignore(host_unlink(tmp_idx))
  out
}

///|
fn WorktreeCellsManager::land_candidate(
  self : WorktreeCellsManager,
  cell_id : String,
  validator_cmd~ : Array[String],
  expected_head? : String? = None,
  recreate_on_conflict? : Bool = false,
  use_validate_runner? : Bool = false,
  validate_runner_bin? : String? = None,
  allow_mbti_theirs? : Bool = false,
  timeout_ms? : Int = @cells.DEFAULT_TIMEOUT_MS,
  tasks_max? : Int = @cells.DEFAULT_TASKS_MAX,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
) -> Result[LandResult, HostError] {
  if validator_cmd.length() == 0 {
    return Err(ValidationRequired("land_candidate requires a non-empty sandboxed validator_cmd"))
  }
  match validate_policy_args(timeout_ms, tasks_max) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let frozen = match self.freeze_member_commits([cell_id]) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let frozen_oid = frozen[0].1
  let head = match expected_head {
    Some(h) if h.length() > 0 => h
    _ =>
      match self.head_oid() {
        Ok(h) => h
        Err(e) => return Err(e)
      }
  }
  // The project and hub can have different commits for the same tree.
  // When a cell starts from that exact tree, its direct child represents
  // the full change. The landing commit still keeps both parents and must
  // pass validation and the same compare-and-swap as a three-way merge.
  let equivalent_base = match (self.head_oid(git_ref=head + "^{tree}"),
    self.head_oid(git_ref=frozen_oid + "^1^{tree}")) {
    (Ok(current), Ok(parent)) => current == parent
    _ => false
  }
  let mt = if equivalent_base {
    run_cmd(["git", "-C", self.hub_path, "rev-parse", "--verify", frozen_oid + "^{tree}"])
  } else {
    // Project and hub land through separate commits. If this exact hub
    // tip was paired with a project ancestor of the cell with the same
    // tree, use that common state even across project-only commits.
    let mapped = "refs/selune/landings/" + head
    let use_mapping = match (self.head_oid(git_ref=mapped + "^{tree}"),
      self.head_oid(git_ref=head + "^{tree}")) {
      (Ok(a), Ok(b)) if a == b =>
        run_cmd(["git", "-C", self.hub_path, "merge-base", "--is-ancestor",
          mapped, frozen_oid + "^1"]).returncode == 0
      _ => false
    }
    if use_mapping {
      run_cmd(["git", "-C", self.hub_path, "rev-parse", "--verify", frozen_oid + "^{tree}"])
    } else {
      run_cmd(@cells.build_merge_tree_args(self.hub_path, head, frozen_oid))
    }
  }
  let tree_oid : String = if mt.returncode == 0 {
    let lines = str_split_lines(mt.stdout)
    if lines.length() > 0 { str_trim(lines[0]) } else { "" }
  } else {
    let resolved_opt : String? = if allow_mbti_theirs {
      match self.try_resolve_mbti_only_conflict(mt.stdout) {
        Ok(opt) => opt
        Err(e) => return Err(e)
      }
    } else {
      None
    }
    match resolved_opt {
      Some(t) => t
      None => {
        ignore(self.db.inc_counter("textual_conflicts", delta=1L))
        ignore(self.db.set_queue_status(cell_id, "conflict", frozen_oid))
        let fresh_cell : String? = if recreate_on_conflict {
          match self.recreate_conflicted_cell(cell_id, head) {
            Ok(fid) => Some(fid)
            Err(e) => return Err(e)
          }
        } else {
          None
        }
        return Ok({
          cell: cell_id,
          status: "conflict",
          head: None,
          detail: Some(str_trim(mt.stdout)),
          receipt: None,
          recreate_cell: fresh_cell,
        })
      }
    }
  }
  ignore(self.db.inc_counter("clean_merges", delta=1L))
  let q_env = [
    ("GIT_AUTHOR_NAME", "merge-queue"),
    ("GIT_AUTHOR_EMAIL", "queue@local"),
    ("GIT_COMMITTER_NAME", "merge-queue"),
    ("GIT_COMMITTER_EMAIL", "queue@local"),
  ]
  let new_commit = match run_cmd_checked(
    ["git", "-C", self.hub_path, "commit-tree", tree_oid, "-p", head, "-p", frozen_oid, "-m", "land " + cell_id],
    env=q_env,
  ) {
    Ok(r) => str_trim(r.stdout)
    Err(e) => return Err(e)
  }
  let receipt = match self.validate_commit_in_pool(
    new_commit,
    validator_cmd,
    member_cells=[cell_id],
    member_commits=Some(frozen),
    timeout_ms~,
    tasks_max~,
    elan_home~,
    extra_ro_binds~,
    use_validate_runner~,
    validate_runner_bin~,
  ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !receipt.passed {
    ignore(self.db.inc_counter("validation_failures", delta=1L))
    ignore(self.db.set_queue_status(cell_id, "validation_failed", frozen_oid))
    return Ok({
      cell: cell_id,
      status: "validation_failed",
      head: None,
      detail: None,
      receipt: Some(receipt),
      recreate_cell: None,
    })
  }
  match self.verify_and_cas_land(expected_head=head, new_commit~, member_cells=[cell_id], receipt~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok({
    cell: cell_id,
    status: "landed",
    head: Some(new_commit),
    detail: None,
    receipt: Some(receipt),
    recreate_cell: None,
  })
}

///|
fn WorktreeCellsManager::converge_batch(
  self : WorktreeCellsManager,
  cell_ids : Array[String],
  validator_cmd~ : Array[String],
  recreate_on_conflict? : Bool = false,
  use_validate_runner? : Bool = false,
  validate_runner_bin? : String? = None,
  allow_mbti_theirs? : Bool = false,
  timeout_ms? : Int = @cells.DEFAULT_TIMEOUT_MS,
  tasks_max? : Int = @cells.DEFAULT_TASKS_MAX,
  elan_home? : String? = None,
  extra_ro_binds? : Array[String] = [],
) -> Result[BatchResult, HostError] {
  if validator_cmd.length() == 0 {
    return Err(ValidationRequired("converge_batch requires a non-empty sandboxed validator_cmd"))
  }
  match validate_policy_args(timeout_ms, tasks_max) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let frozen_all = match self.freeze_member_commits(cell_ids) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let frozen_map : Map[String, String] = Map([])
  for pair in frozen_all {
    frozen_map.set(pair.0, pair.1)
  }

  let landed : Array[String] = []
  let conflicts : Array[String] = []
  let val_failed : Array[String] = []
  let receipts : Array[HostValidationReceipt] = []
  let failure_receipts : Array[HostValidationReceipt] = []
  let q_env = [
    ("GIT_AUTHOR_NAME", "merge-queue"),
    ("GIT_AUTHOR_EMAIL", "queue@local"),
    ("GIT_COMMITTER_NAME", "merge-queue"),
    ("GIT_COMMITTER_EMAIL", "queue@local"),
  ]

  fn try_slice(items : Array[String]) -> Result[Unit, HostError] {
    if items.length() == 0 {
      return Ok(())
    }
    let start_head = match self.head_oid() {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    let mut cur_commit = start_head
    let clean_pairs : Array[(String, String)] = []
    for cid in items {
      let cand_oid = frozen_map.get(cid).unwrap_or("")
      let mt = run_cmd(@cells.build_merge_tree_args(self.hub_path, cur_commit, cand_oid))
      let tree_oid : String = if mt.returncode == 0 {
        let lines = str_split_lines(mt.stdout)
        if lines.length() > 0 { str_trim(lines[0]) } else { "" }
      } else {
        let resolved_opt : String? = if allow_mbti_theirs {
          match self.try_resolve_mbti_only_conflict(mt.stdout) {
            Ok(opt) => opt
            Err(e) => return Err(e)
          }
        } else {
          None
        }
        match resolved_opt {
          Some(t) => t
          None => {
            conflicts.push(cid)
            ignore(self.db.inc_counter("textual_conflicts", delta=1L))
            ignore(self.db.set_queue_status(cid, "conflict", cand_oid))
            continue
          }
        }
      }
      ignore(self.db.inc_counter("clean_merges", delta=1L))
      cur_commit = match run_cmd_checked(
        ["git", "-C", self.hub_path, "commit-tree", tree_oid, "-p", cur_commit, "-p", cand_oid, "-m", "land " + cid],
        env=q_env,
      ) {
        Ok(r) => str_trim(r.stdout)
        Err(e) => return Err(e)
      }
      clean_pairs.push((cid, cand_oid))
    }
    if clean_pairs.length() == 0 {
      return Ok(())
    }
    let clean_ids : Array[String] = []
    for p in clean_pairs { clean_ids.push(p.0) }

    let batch_tree = match run_cmd_checked(["git", "-C", self.hub_path, "rev-parse", cur_commit + "^{tree}"]) {
      Ok(r) => str_trim(r.stdout)
      Err(e) => return Err(e)
    }
    let ct_argv : Array[String] = ["git", "-C", self.hub_path, "commit-tree", batch_tree, "-p", start_head]
    for p in clean_pairs {
      ct_argv.push("-p")
      ct_argv.push(p.1)
    }
    ct_argv.push("-m")
    ct_argv.push("land batch " + str_join(clean_ids, ","))
    let batch_commit = match run_cmd_checked(ct_argv, env=q_env) {
      Ok(r) => str_trim(r.stdout)
      Err(e) => return Err(e)
    }

    let receipt = match self.validate_commit_in_pool(
      batch_commit,
      validator_cmd,
      member_cells=clean_ids,
      member_commits=Some(clean_pairs),
      timeout_ms~,
      tasks_max~,
      elan_home~,
      extra_ro_binds~,
      use_validate_runner~,
      validate_runner_bin~,
    ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if !receipt.passed {
      ignore(self.db.inc_counter("validation_failures", delta=1L))
      if clean_ids.length() == 1 {
        val_failed.push(clean_ids[0])
        failure_receipts.push(receipt)
        ignore(self.db.set_queue_status(clean_ids[0], "validation_failed", clean_pairs[0].1))
        return Ok(())
      }
      let mid = clean_ids.length() / 2
      let left : Array[String] = []
      let right : Array[String] = []
      let mut i = 0
      while i < clean_ids.length() {
        if i < mid { left.push(clean_ids[i]) } else { right.push(clean_ids[i]) }
        i = i + 1
      }
      match try_slice(left) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      return try_slice(right)
    }
    match self.verify_and_cas_land(expected_head=start_head, new_commit=batch_commit, member_cells=clean_ids, receipt~) {
      Ok(_) => {
        for cid in clean_ids { landed.push(cid) }
        receipts.push(receipt)
        Ok(())
      }
      Err(StaleHeadCas(_)) => try_slice(clean_ids)
      Err(e) => Err(e)
    }
  }

  match try_slice(cell_ids) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let head = self.head_oid().unwrap_or("")
  let recreated_cells : Array[(String, String)] = []
  if recreate_on_conflict && conflicts.length() > 0 && head.length() > 0 {
    let seen_conflict : Map[String, Bool] = Map([])
    for cid in conflicts {
      if seen_conflict.get(cid) is Some(true) {
        continue
      }
      seen_conflict.set(cid, true)
      match self.recreate_conflicted_cell(cid, head) {
        Ok(fresh_id) => recreated_cells.push((cid, fresh_id))
        Err(e) => return Err(e)
      }
    }
  }
  Ok({
    head,
    landed,
    conflicts,
    validation_failed: val_failed,
    receipts,
    failure_receipts,
    frozen_members: frozen_all,
    recreated_cells,
  })
}

// ============================================================================
// Section 11 Metrics Snapshot (Dogfood #170 Actual GC Duration, Gap 83 Wired)
// ============================================================================

///|
fn host_finding_to_model(f : HostFinding, dry_run : Bool) -> @cells.ReconcileFinding? {
  let kind_opt : @cells.ReconcileKind? = if f.kind == "orphan_worktree_marked" {
    Some(@cells.OrphanWorktreeMarked)
  } else if f.kind == "unmanaged_worktree_untouched" {
    Some(@cells.UnmanagedWorktreeUntouched)
  } else if f.kind == "orphan_cell_dir" {
    Some(@cells.OrphanCellDir)
  } else if f.kind == "orphan_worktree_meta" {
    Some(@cells.OrphanWorktreeMeta)
  } else if f.kind == "orphan_cgroup" {
    Some(@cells.OrphanCgroup)
  } else if f.kind == "orphan_candidate_ref" {
    Some(@cells.OrphanCandidateRef)
  } else if f.kind == "stale_running_lease" {
    Some(@cells.StaleRunningLease)
  } else {
    None
  }
  match kind_opt {
    Some(kind) =>
      Some({
        kind,
        target: f.target,
        recommended_action: f.action,
        destructive: kind != @cells.UnmanagedWorktreeUntouched,
        dry_run,
      })
    None => None
  }
}

///|
fn WorktreeCellsManager::collect_metrics_json(self : WorktreeCellsManager) -> Result[String, HostError] {
  let cfg = match self.db.get_config() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let now = match self.db.now_ms() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let recs = match self.db.list_cells() {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let counters = match self.db.get_counters() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let preview = match self.reconcile(dry_run=true) {
    Ok(p) => p
    Err(e) => return Err(e)
  }

  let per_cell_fields : Array[(String, String)] = []
  for r in recs {
    if r.state != "reclaimed" {
      per_cell_fields.push((r.cell, r.disk_bytes.to_string()))
    }
  }

  let co = run_cmd(["git", "-C", self.hub_path, "count-objects", "-v"])
  let mut loose_objs = 0L
  let mut pack_objs = 0L
  for ln in str_split_lines(co.stdout) {
    let colon = str_index_of(ln, ":")
    if colon > 0 {
      let k = str_trim(str_slice(ln, 0, colon))
      let v = str_trim(str_slice(ln, colon + 1, ln.length()))
      match parse_i64_strict(v) {
        Some(n) =>
          if k == "count" { loose_objs = n } else if k == "in-pack" { pack_objs = n }
        None => ()
      }
    }
  }

  let orphan_counts : Map[String, Int] = Map([])
  let model_findings : Array[@cells.ReconcileFinding] = []
  for f in preview.findings {
    let cur = orphan_counts.get(f.kind).unwrap_or(0)
    orphan_counts.set(f.kind, cur + 1)
    match host_finding_to_model(f, true) {
      Some(mf) => model_findings.push(mf)
      None => ()
    }
  }
  let orphan_fields : Array[(String, String)] = []
  orphan_counts.each(fn(k, v) { orphan_fields.push((k, v.to_string())) })

  // Gap 83: Compute canonical Section 11 metrics via shared `@cells.collect_metrics`!
  let model_reg = self.build_model_registry(cfg, now, recs, "metrics")
  let snap = @cells.collect_metrics(
    model_reg,
    model_findings,
    counters.get("salvage_count").unwrap_or(0L).to_int(),
    counters.get("salvage_bytes").unwrap_or(0L),
    host_dir_size(self.hub_path),
    loose_objs.to_int(),
    counters.get("last_maint_ms").unwrap_or(0L),
    counters.get("clean_merges").unwrap_or(0L).to_int(),
    counters.get("textual_conflicts").unwrap_or(0L).to_int(),
    counters.get("validation_failures").unwrap_or(0L).to_int(),
  )
  let total_disk = snap.total_disk_bytes + host_dir_size(self.trash_root)

  let rcount = counters.get("reclaim_count").unwrap_or(0L)
  let rsum = counters.get("reclaim_latency_sum_ms").unwrap_or(0L)
  let rmax = counters.get("reclaim_latency_max_ms").unwrap_or(0L)
  let ravg = if rcount > 0L { rsum / rcount } else { 0L }

  Ok(
    json_obj([
      (
        "cells_by_state",
        json_obj([
          ("abandoned", snap.abandoned_count.to_string()),
          ("created", snap.created_count.to_string()),
          ("reclaimed", snap.reclaimed_count.to_string()),
          ("running", snap.running_count.to_string()),
          ("sealed", snap.sealed_count.to_string()),
          ("submitted", snap.submitted_count.to_string()),
        ]),
      ),
      (
        "disk",
        json_obj([
          ("high_water_bytes", snap.high_water_bytes.to_string()),
          ("hub_size_bytes", snap.hub_size_bytes.to_string()),
          ("loose_objects", loose_objs.to_string()),
          ("maintenance_duration_ms", snap.maintenance_duration_ms.to_string()),
          ("pack_objects", pack_objs.to_string()),
          ("per_cell_bytes", json_obj(per_cell_fields)),
          ("total_bytes", total_disk.to_string()),
        ]),
      ),
      (
        "oldest_age_ms_by_state",
        json_obj([
          ("abandoned", snap.oldest_abandoned_age_ms.to_string()),
          ("created", snap.oldest_created_age_ms.to_string()),
          ("running", snap.oldest_running_age_ms.to_string()),
          ("sealed", snap.oldest_sealed_age_ms.to_string()),
          ("submitted", snap.oldest_submitted_age_ms.to_string()),
        ]),
      ),
      ("orphans_by_kind", json_obj(orphan_fields)),
      (
        "queue",
        json_obj([
          ("clean_merges", snap.queue_clean_merges.to_string()),
          ("textual_conflicts", snap.queue_textual_conflicts.to_string()),
          ("validation_failures", snap.queue_validation_failures.to_string()),
        ]),
      ),
      (
        "reclaim",
        json_obj([
          ("avg_latency_ms", ravg.to_string()),
          ("count", rcount.to_string()),
          ("max_latency_ms", rmax.to_string()),
        ]),
      ),
      (
        "salvage",
        json_obj([
          ("bytes", snap.salvage_bytes.to_string()),
          ("count", snap.salvage_count.to_string()),
        ]),
      ),
      ("tasks_in_progress", snap.tasks_in_progress.to_string()),
      ("timestamp_ms", snap.timestamp_ms.to_string()),
      ("worktree_count", snap.worktree_count.to_string()),
    ])
  )
}

///|
fn publish_frozen_batch(
  hub : String,
  expected_head : String,
  new_commit : String,
  members : Array[(String, String)],
) -> CmdOutput {
  // NUL framing keeps ref names and object IDs separate from commands.
  let payload = StringBuilder()
  payload.write_string("update refs/heads/main\u0000" + new_commit + "\u0000" + expected_head + "\u0000")
  for pair in members {
    let (cid, oid) = pair
    payload.write_string("delete refs/candidates/" + cid + "\u0000" + oid + "\u0000")
  }
  run_cmd(["git", "-C", hub, "update-ref", "--stdin", "-z"],
    env=[("CELL_ROLE", "queue")], stdin_text=Some(payload.to_string()))
}
