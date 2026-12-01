// Agent Worktree Cells — Single-Collector Mark-and-Sweep GC, Reconciliation & Eviction
// Authoritative spec: Sec 9 (pp.11-14) & Sec 11 (pp.14-15)

///|
/// Snapshot of what the collector observes on disk, in git metadata, cgroups, and refs.
#derive(Eq, Debug)
pub(all) struct ObservedWorktree {
  path : String
  cell_id : String?
  has_cell_marker : Bool
  locked : Bool
  dir_exists : Bool
  metadata_exists : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ObservedCgroup {
  cell_id : String
  observation : CgroupObservation
}

///|
#derive(Eq, Debug)
pub(all) struct ObservedCandidateRef {
  cell_id : String
  ref_name : String
  in_queue : Bool
  age_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct QuarantinedDirInfo {
  name : String
  disk_bytes : Int64
  age_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HostInventory {
  worktrees : Array[ObservedWorktree]
  cell_dirs_without_metadata : Array[String]
  cgroups : Array[ObservedCgroup]
  candidate_refs : Array[ObservedCandidateRef]
  quarantined_dirs : Array[QuarantinedDirInfo]
}

///|
/// Root set computed during the Mark phase (Sec 9, p.11, Gap 24 hardened):
/// active leases, waiting queued candidates, retention holds, and main-history refs.
#derive(Eq, Debug)
pub(all) struct LiveRoots {
  live_lease_cells : Map[String, Bool]
  queued_candidate_refs : Map[String, Bool]
  held_cells : Map[String, Bool]
  main_history_refs : Map[String, Bool]
}

///|
/// True when a cell is protected from automatic GC/reconciliation reclaim by an active lease,
/// an active retention/debug hold, or a waiting queued candidate entry.
pub fn LiveRoots::is_cell_protected(self : LiveRoots, cell_id : String) -> Bool {
  (match self.live_lease_cells.get(cell_id) {
    Some(true) => true
    _ => false
  }) ||
  (match self.held_cells.get(cell_id) {
    Some(true) => true
    _ => false
  }) ||
  (match self.queued_candidate_refs.get(cell_id) {
    Some(true) => true
    _ => false
  })
}

///|
/// True when a Git ref is rooted by main history or a waiting queued candidate.
pub fn LiveRoots::is_ref_protected(self : LiveRoots, ref_name : String) -> Bool {
  if (match self.main_history_refs.get(ref_name) {
      Some(true) => true
      _ => false
    }) {
    return true
  }
  let cand_prefix = "refs/candidates/"
  if has_prefix(ref_name, cand_prefix) && ref_name.length() > cand_prefix.length() {
    let buf = StringBuilder()
    let mut i = cand_prefix.length()
    while i < ref_name.length() {
      buf.write_char(ref_name[i].to_int().unsafe_to_char())
      i = i + 1
    }
    let cid = buf.to_string()
    return match self.queued_candidate_refs.get(cid) {
      Some(true) => true
      _ => false
    }
  }
  false
}

///|
pub fn compute_roots(
  registry : CellRegistry,
  queued_candidates : Array[String],
  main_history_roots? : Array[String] = ["refs/heads/main"],
) -> Result[LiveRoots, CellError] {
  if !registry.is_healthy() {
    return Err(RegistryUnreachable("fail-closed: collector cannot mark without fresh registry"))
  }
  let live_lease_cells : Map[String, Bool] = Map([])
  let held_cells : Map[String, Bool] = Map([])
  let queued_candidate_refs : Map[String, Bool] = Map([])
  let main_history_refs : Map[String, Bool] = Map([])
  registry.records.each(fn(cid, rec) {
    if registry.is_lease_live(rec) {
      live_lease_cells.set(cid, true)
    }
    if registry.has_active_hold(rec) {
      held_cells.set(cid, true)
    }
  })
  let mut i = 0
  while i < queued_candidates.length() {
    queued_candidate_refs.set(queued_candidates[i], true)
    i = i + 1
  }
  let mut mi = 0
  while mi < main_history_roots.length() {
    if main_history_roots[mi].length() > 0 {
      main_history_refs.set(main_history_roots[mi], true)
    }
    mi = mi + 1
  }
  Ok({ live_lease_cells, queued_candidate_refs, held_cells, main_history_refs })
}

///|
/// A single planned step in the 8-step reclaim sequence.
#derive(Eq, Debug)
pub(all) struct PlannedReclaimAction {
  cell : String
  step : ReclaimStep
  reason : String
  dry_run : Bool
}

///|
/// Build the exact fixed-order 8-step idempotent reclaim plan for a single cell (Sec 9, p.11).
/// Never uses globs, never deletes before sealing, always salvages unsubmitted changes first.
pub fn plan_reclaim(
  registry : CellRegistry,
  role : CellRole,
  cell_id : String,
  has_unsubmitted_changes : Bool,
  has_live_processes : Bool,
  has_worktree_dir : Bool,
  has_worktree_meta : Bool,
  is_locked : Bool,
  drop_candidate_ref : Bool,
  dry_run : Bool,
  reason : String,
) -> Result[Array[PlannedReclaimAction], CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="plan_reclaim"))
  }
  if !registry.is_healthy() {
    return Err(RegistryUnreachable("fail-closed: collector refuses reclaim while registry unhealthy"))
  }
  let rec = match registry.get(cell_id) {
    None => return Err(CellNotFound(cell_id))
    Some(r) => r
  }
  // Never touch a cell with a live lease!
  if registry.is_lease_live(rec) {
    return Err(
      InvalidTransition(cell=cell_id, from=rec.state, to=Sealed),
    )
  }
  let plan : Array[PlannedReclaimAction] = []
  // Step 1: Kill cgroup (always first if processes might exist or cell not yet Sealed/Reclaimed)
  if has_live_processes || (rec.state != Sealed && rec.state != Reclaimed) {
    plan.push({ cell: cell_id, step: KillCgroup, reason, dry_run })
  }
  // Step 2: Salvage unsubmitted changes (only if never submitted and directory has changes)
  let was_submitted = rec.candidate is Some(_) || rec.state == Submitted
  if !was_submitted && has_unsubmitted_changes && has_worktree_dir && rec.salvage_ref is None {
    plan.push({ cell: cell_id, step: Salvage, reason: "salvage_unsubmitted:" + reason, dry_run })
  }
  // Step 3: Unlock worktree (collector unlocks deliberately; never `remove -f -f`)
  if is_locked && has_worktree_meta {
    plan.push({ cell: cell_id, step: Unlock, reason, dry_run })
  }
  // Step 4: Atomic quarantine rename on same volume
  if has_worktree_dir {
    plan.push({ cell: cell_id, step: Quarantine, reason, dry_run })
  }
  // Step 5: Drop metadata (`git worktree prune`)
  if has_worktree_meta {
    plan.push({ cell: cell_id, step: PruneMetadata, reason, dry_run })
  }
  // Step 6: Delete quarantined directory in background
  if has_worktree_dir {
    plan.push({ cell: cell_id, step: DeleteTrash, reason, dry_run })
  }
  // Step 7: Drop refs (candidate ref once landed/rejected)
  if drop_candidate_ref {
    plan.push({ cell: cell_id, step: DropRefs, reason, dry_run })
  }
  // Step 8: Mark Reclaimed in registry
  if rec.state != Reclaimed {
    plan.push({ cell: cell_id, step: MarkReclaimed, reason, dry_run })
  }
  Ok(plan)
}

///|
/// Action emitted by bidirectional reconciliation (Sec 9, p.12 — all 7 rows).
#derive(Eq, Debug)
pub(all) struct ReconcileFinding {
  kind : ReconcileKind
  target : String
  recommended_action : String
  destructive : Bool
  dry_run : Bool
}

///|
/// Bidirectional reconciliation comparing host inventory against registry state.
/// Implements ALL 7 rows of the PDF p.12 reconciliation table verbatim:
///   1. Marked worktree without live lease -> reclaim
///   2. Worktree with NO cell marker -> leave alone & report (destructive = false!)
///   3. Directory under cells volume without worktree metadata -> quarantine & delete
///   4. Worktree metadata without directory -> git worktree prune
///   5. Cgroup named for a cell without live lease -> kill & remove
///   6. refs/candidates/* without queue entry -> report; delete once age >= grace period
///   7. Lease in Running without cgroup with processes -> mark Abandoned
pub fn reconcile(
  registry : CellRegistry,
  role : CellRole,
  inventory : HostInventory,
  dry_run : Bool,
) -> Result[Array[ReconcileFinding], CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="reconcile"))
  }
  if !registry.is_healthy() {
    return Err(RegistryUnreachable("fail-closed: collector refuses reconciliation while registry unhealthy"))
  }
  let queued_cands : Array[String] = []
  let mut qci = 0
  while qci < inventory.candidate_refs.length() {
    if inventory.candidate_refs[qci].in_queue {
      queued_cands.push(inventory.candidate_refs[qci].cell_id)
    }
    qci = qci + 1
  }
  let roots = match compute_roots(registry, queued_cands) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  let findings : Array[ReconcileFinding] = []
  let active_cgroups_with_procs : Map[String, Bool] = Map([])
  let confirmed_empty_cgroups : Map[String, Bool] = Map([])
  let cgroup_obs_errors : Map[String, Bool] = Map([])
  let mut ci = 0
  while ci < inventory.cgroups.length() {
    let cg = inventory.cgroups[ci]
    match cg.observation {
      Populated(_) => active_cgroups_with_procs.set(cg.cell_id, true)
      ConfirmedEmpty => confirmed_empty_cgroups.set(cg.cell_id, true)
      ObservationError(_) => cgroup_obs_errors.set(cg.cell_id, true)
      ConfirmedAbsent => ()
    }
    let has_live = match roots.live_lease_cells.get(cg.cell_id) {
      Some(true) => true
      _ => false
    }
    // Row 5: Control group named for a cell without a live lease (skip destructive action on obs error)
    if !has_live {
      match cg.observation {
        ObservationError(_) => ()
        _ =>
          findings.push({
            kind: OrphanCgroup,
            target: cg.cell_id,
            recommended_action: "kill_and_remove_cgroup",
            destructive: true,
            dry_run,
          })
      }
    }
    ci = ci + 1
  }

  // Rows 1, 2, 4: Inspect worktrees
  let mut wi = 0
  while wi < inventory.worktrees.length() {
    let wt = inventory.worktrees[wi]
    if !wt.has_cell_marker {
      // Row 2: Worktree with NO cell marker -> STRICTLY leave alone and report!
      findings.push({
        kind: UnmanagedWorktreeUntouched,
        target: wt.path,
        recommended_action: "leave_alone_and_report",
        destructive: false,
        dry_run,
      })
    } else if wt.metadata_exists && !wt.dir_exists {
      // Row 4: Worktree metadata without a directory -> git worktree prune
      findings.push({
        kind: OrphanWorktreeMeta,
        target: match wt.cell_id {
          Some(cid) => cid
          None => wt.path
        },
        recommended_action: "git_worktree_prune",
        destructive: true,
        dry_run,
      })
    } else {
      // Row 1: Marked worktree not covered by live lease, active retention hold, or waiting candidate root
      let is_protected = match wt.cell_id {
        Some(cid) => roots.is_cell_protected(cid)
        None => false
      }
      if !is_protected {
        findings.push({
          kind: OrphanWorktreeMarked,
          target: match wt.cell_id {
            Some(cid) => cid
            None => wt.path
          },
          recommended_action: "run_reclaim_sequence",
          destructive: true,
          dry_run,
        })
      }
    }
    wi = wi + 1
  }

  // Row 3: Directory under cells volume without worktree metadata -> quarantine and delete
  // W9.6: NEVER quarantine a directory whose path belongs to a non-reclaimed cell in registry!
  let registered_live_paths : Map[String, Bool] = Map([])
  registry.records.each(fn(_cid, rec) {
    if rec.state != Reclaimed {
      registered_live_paths.set(rec.path, true)
    }
  })
  let mut di = 0
  while di < inventory.cell_dirs_without_metadata.length() {
    let d = inventory.cell_dirs_without_metadata[di]
    let in_registry = match registered_live_paths.get(d) {
      Some(true) => true
      _ => false
    }
    if @proofs.can_quarantine_row3_dir(in_registry, false) {
      findings.push({
        kind: OrphanCellDir,
        target: d,
        recommended_action: "quarantine_and_delete",
        destructive: true,
        dry_run,
      })
    }
    di = di + 1
  }

  // Row 6: refs/candidates/* not protected by main history or waiting queue root -> report, then delete after grace period
  let mut ri = 0
  while ri < inventory.candidate_refs.length() {
    let cref = inventory.candidate_refs[ri]
    if !cref.in_queue && !roots.is_ref_protected(cref.ref_name) {
      let action = if cref.age_ms >= registry.config.candidate_orphan_grace_ms {
        "delete_orphan_candidate_ref"
      } else {
        "report_orphan_candidate_ref_in_grace"
      }
      findings.push({
        kind: OrphanCandidateRef,
        target: cref.ref_name,
        recommended_action: action,
        destructive: cref.age_ms >= registry.config.candidate_orphan_grace_ms,
        dry_run,
      })
    }
    ri = ri + 1
  }

  // Row 7: Lease in state Running without a control group with processes -> Mark Abandoned
  // P0-12 / F03 & W7.3 / W5.2: NEVER mark abandoned on cgroup observation error OR while a
  // starting cell is within its startup grace window before cgroup creation is observed!
  let now = registry.clock_ms()
  registry.records.each(fn(cid, rec) {
    if rec.state == Running {
      let is_err = match cgroup_obs_errors.get(cid) {
        Some(true) => true
        _ => false
      }
      let is_pop = match active_cgroups_with_procs.get(cid) {
        Some(true) => true
        _ => false
      }
      let is_empty = match confirmed_empty_cgroups.get(cid) {
        Some(true) => true
        _ => false
      }
      let started = match rec.started_ms {
        Some(s) => s
        None => rec.updated_ms
      }
      let safe_started = if started <= now { started } else { now }
      if @proofs.can_mark_stale_running(
          rec.cgroup_observed,
          now,
          safe_started,
          registry.config.startup_grace_ms,
          is_err,
          is_pop,
          is_empty,
        ) {
        findings.push({
          kind: StaleRunningLease,
          target: cid,
          recommended_action: "mark_abandoned",
          destructive: false,
          dry_run,
        })
      }
    }
  })

  Ok(findings)
}

///|
/// W9.2: Live-cell guard for `git gc --prune=now` / `git prune --expire=now`.
/// Refuses to run immediate object pruning while registry is unhealthy OR any cell is Created/Running.
pub fn can_run_prune_now(registry : CellRegistry) -> Result[Unit, CellError] {
  if !registry.is_healthy() {
    return Err(RegistryUnreachable("fail-closed: cannot prune_now while registry unhealthy"))
  }
  let mut created_n = 0
  let mut running_n = 0
  registry.records.each(fn(_cid, rec) {
    match rec.state {
      Created => created_n = created_n + 1
      Running => running_n = running_n + 1
      _ => ()
    }
  })
  if !@proofs.can_run_prune_now(created_n, running_n, true) {
    return Err(
      LiveCellsActive(
        "refusing prune_now while live cells exist (created=" +
        created_n.to_string() +
        ", running=" +
        running_n.to_string() +
        ")",
      ),
    )
  }
  Ok(())
}

///|
/// W9.4: Returns true if another collector currently holds a non-expired exclusive collector lease.
pub fn is_owned_by_active_other_collector(
  rec : CellRecord,
  collector_id : String,
  now_ms : Int64,
) -> Bool {
  match rec.collector_owner {
    Some(owner) => owner != collector_id && now_ms < rec.collector_lease_expires_ms
    None => false
  }
}

///|
/// W9.4: Returns true if a previous collector's lease has expired so reconcile must pass `takeover=true`.
pub fn needs_collector_takeover(
  rec : CellRecord,
  collector_id : String,
  now_ms : Int64,
) -> Bool {
  match rec.collector_owner {
    Some(owner) => owner != collector_id && now_ms >= rec.collector_lease_expires_ms
    None => false
  }
}

///|
/// Eviction candidate ordered strictly per Sec 9 p.13:
///   1. Quarantined directories first
///   2. Sealed cells
///   3. Abandoned cells oldest first
///   4. Debugging holds (oldest first)
/// Running and Created cells are NEVER included!
#derive(Eq, Debug)
pub(all) struct EvictionCandidate {
  tier : EvictionTier
  target : String
  created_ms : Int64
  disk_bytes : Int64
}

///|
/// Plan disk-pressure evictions until projected disk drops below `high_water_bytes`.
/// Guarantees: Running cells are NEVER evicted.
pub fn plan_eviction(
  registry : CellRegistry,
  quarantined_dirs : Array[QuarantinedDirInfo],
  current_total_disk_bytes : Int64,
) -> Result[Array[EvictionCandidate], CellError] {
  if !registry.is_healthy() {
    return Err(RegistryUnreachable("fail-closed: cannot plan eviction while registry unhealthy"))
  }
  if current_total_disk_bytes < registry.config.high_water_bytes {
    return Ok([])
  }
  let pool : Array[EvictionCandidate] = []
  // Tier 1: Quarantined directories
  let mut qi = 0
  while qi < quarantined_dirs.length() {
    let q = quarantined_dirs[qi]
    pool.push({
      tier: QuarantinedDir,
      target: q.name,
      created_ms: registry.clock_ms() - q.age_ms,
      disk_bytes: q.disk_bytes,
    })
    qi = qi + 1
  }
  // Tiers 2, 3, 4 from registry (NEVER Running or Created!)
  registry.records.each(fn(cid, rec) {
    match rec.state {
      Running | Created | Reclaimed => ()
      Sealed =>
        if registry.has_active_hold(rec) {
          pool.push({ tier: DebugHold, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        } else {
          pool.push({ tier: SealedCell, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        }
      Submitted =>
        if registry.has_active_hold(rec) {
          pool.push({ tier: DebugHold, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        } else {
          // Submitted cell worktrees are immediately disposable once sealed
          pool.push({ tier: SealedCell, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        }
      Abandoned =>
        if registry.has_active_hold(rec) {
          pool.push({ tier: DebugHold, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        } else {
          pool.push({ tier: AbandonedCell, target: cid, created_ms: rec.created_ms, disk_bytes: rec.disk_bytes })
        }
    }
  })

  // Sort by (tier.priority(), created_ms asc, target asc) — simple insertion sort (deterministic, zero deps)
  let mut i = 1
  while i < pool.length() {
    let key = pool[i]
    let mut j = i - 1
    while j >= 0 {
      let cur = pool[j]
      let cur_gt = if cur.tier.priority() != key.tier.priority() {
        cur.tier.priority() > key.tier.priority()
      } else if cur.created_ms != key.created_ms {
        cur.created_ms > key.created_ms
      } else {
        cur.target > key.target
      }
      if cur_gt {
        pool[j + 1] = cur
        j = j - 1
      } else {
        break
      }
    }
    pool[j + 1] = key
    i = i + 1
  }

  let selected : Array[EvictionCandidate] = []
  let mut remaining = current_total_disk_bytes
  let mut k = 0
  while k < pool.length() && remaining >= registry.config.high_water_bytes {
    let cand = pool[k]
    selected.push(cand)
    remaining = remaining - cand.disk_bytes
    k = k + 1
  }
  Ok(selected)
}

///|
/// Build a complete Section 11 metrics snapshot from registry + reconciliation findings + queue stats.
pub fn collect_metrics(
  registry : CellRegistry,
  findings : Array[ReconcileFinding],
  salvage_count : Int,
  salvage_bytes : Int64,
  hub_size_bytes : Int64,
  unreachable_objects : Int,
  maintenance_duration_ms : Int64,
  queue_clean_merges : Int,
  queue_textual_conflicts : Int,
  queue_validation_failures : Int,
) -> MetricsSnapshot {
  let now = registry.clock_ms()
  let mut created_count = 0
  let mut running_count = 0
  let mut submitted_count = 0
  let mut abandoned_count = 0
  let mut sealed_count = 0
  let mut reclaimed_count = 0
  let mut oldest_created = 0L
  let mut oldest_running = 0L
  let mut oldest_submitted = 0L
  let mut oldest_abandoned = 0L
  let mut oldest_sealed = 0L
  let mut total_disk = 0L
  let mut wt_count = 0
  let mut tasks_in_prog = 0

  registry.records.each(fn(_cid, rec) {
    let age = if now > rec.created_ms { now - rec.created_ms } else { 0L }
    match rec.state {
      Created => {
        created_count = created_count + 1
        wt_count = wt_count + 1
        tasks_in_prog = tasks_in_prog + 1
        total_disk = total_disk + rec.disk_bytes
        if age > oldest_created { oldest_created = age }
      }
      Running => {
        running_count = running_count + 1
        wt_count = wt_count + 1
        tasks_in_prog = tasks_in_prog + 1
        total_disk = total_disk + rec.disk_bytes
        if age > oldest_running { oldest_running = age }
      }
      Submitted => {
        submitted_count = submitted_count + 1
        wt_count = wt_count + 1
        total_disk = total_disk + rec.disk_bytes
        if age > oldest_submitted { oldest_submitted = age }
      }
      Abandoned => {
        abandoned_count = abandoned_count + 1
        wt_count = wt_count + 1
        total_disk = total_disk + rec.disk_bytes
        if age > oldest_abandoned { oldest_abandoned = age }
      }
      Sealed => {
        sealed_count = sealed_count + 1
        wt_count = wt_count + 1
        total_disk = total_disk + rec.disk_bytes
        if age > oldest_sealed { oldest_sealed = age }
      }
      Reclaimed => reclaimed_count = reclaimed_count + 1
    }
  })

  let mut owm = 0
  let mut oun = 0
  let mut ocd = 0
  let mut owmeta = 0
  let mut ocg = 0
  let mut ocref = 0
  let mut osr = 0
  let mut fi = 0
  while fi < findings.length() {
    match findings[fi].kind {
      OrphanWorktreeMarked => owm = owm + 1
      UnmanagedWorktreeUntouched => oun = oun + 1
      OrphanCellDir => ocd = ocd + 1
      OrphanWorktreeMeta => owmeta = owmeta + 1
      OrphanCgroup => ocg = ocg + 1
      OrphanCandidateRef => ocref = ocref + 1
      StaleRunningLease => osr = osr + 1
    }
    fi = fi + 1
  }

  let rcount = registry.reclaim_latencies_ms.length()
  let mut rmax = 0L
  let mut rsum = 0L
  let mut ri = 0
  while ri < rcount {
    let v = registry.reclaim_latencies_ms[ri]
    if v > rmax { rmax = v }
    rsum = rsum + v
    ri = ri + 1
  }
  let ravg = if rcount > 0 { rsum / rcount.to_int64() } else { 0L }

  {
    timestamp_ms: now,
    created_count,
    running_count,
    submitted_count,
    abandoned_count,
    sealed_count,
    reclaimed_count,
    oldest_created_age_ms: oldest_created,
    oldest_running_age_ms: oldest_running,
    oldest_submitted_age_ms: oldest_submitted,
    oldest_abandoned_age_ms: oldest_abandoned,
    oldest_sealed_age_ms: oldest_sealed,
    orphans_worktree_marked: owm,
    orphans_unmanaged_reported: oun,
    orphans_cell_dir: ocd,
    orphans_worktree_meta: owmeta,
    orphans_cgroup: ocg,
    orphans_candidate_ref: ocref,
    orphans_stale_running: osr,
    reclaim_count: rcount,
    reclaim_latency_max_ms: rmax,
    reclaim_latency_avg_ms: ravg,
    total_disk_bytes: total_disk,
    high_water_bytes: registry.config.high_water_bytes,
    salvage_count,
    salvage_bytes,
    hub_size_bytes,
    unreachable_objects,
    maintenance_duration_ms,
    worktree_count: wt_count,
    tasks_in_progress: tasks_in_prog,
    queue_clean_merges,
    queue_textual_conflicts,
    queue_validation_failures,
  }
}

///|
/// Build a verified lane-end `CellCompletionRecord` combining a finalized cell record
/// (`Submitted`, `Sealed`, or `Reclaimed`), validated `ScratchAccounting`, and statically
/// checked literal-path `rm` cleanup commands for every non-deliverable scratch path.
pub fn build_cell_completion_record(
  rec : CellRecord,
  scratch : ScratchAccounting,
  completed_ms : Int64,
) -> Result[CellCompletionRecord, CellError] {
  match rec.state {
    Submitted | Sealed | Reclaimed => ()
    _ =>
      return Err(
        InvalidTransition(cell=rec.cell, from=rec.state, to=Submitted),
      )
  }
  if completed_ms < rec.created_ms {
    return Err(
      InvalidScratchAccounting(
        reason="completed_ms precedes cell created_ms",
      ),
    )
  }
  let cleanup_commands = match scratch.cleanup_commands() {
    Err(e) => return Err(e)
    Ok(cmds) => cmds
  }
  Ok({
    cell: rec.cell,
    task: rec.task,
    state: rec.state,
    candidate: rec.candidate,
    completed_ms,
    scratch,
    cleanup_commands,
  })
}

///|
/// Aggregate `(total_bytes_created, total_bytes_freed, total_net_retained)` across
/// all cell records carrying `ScratchAccounting`.
pub fn aggregate_scratch_accounting(
  records : Array[CellRecord],
) -> (Int64, Int64, Int64) {
  let mut created = 0L
  let mut freed = 0L
  let mut i = 0
  while i < records.length() {
    match records[i].scratch_accounting {
      Some(acct) => {
        created = created + acct.bytes_created
        freed = freed + acct.bytes_freed
      }
      None => ()
    }
    i = i + 1
  }
  (created, freed, created - freed)
}
