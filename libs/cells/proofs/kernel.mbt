///|
/// Pure `moon prove`-verified safety kernels for Agent Worktree Cells GC & Fencing.
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Covers Opus 01b findings W7.3/W5.2, W9.6, W9.4, W9.2 and Dogfood #170 duration bounds.

///|
/// Monotonic collector fence advancement (W9.4 / P1-02):
/// strictly advances `old_fence` without overflow so displaced collectors are permanently fenced.
pub fn next_collector_fence(old_fence : Int64) -> Int64 where {
  proof_require: old_fence >= 0L && old_fence < 9223372036854775807L,
  proof_ensure: res => res == old_fence + 1L && res > old_fence && res >= 1L,
} {
  old_fence + 1L
}

///|
/// Collector reclaim admission guard (W9.4 / P1-02 / I1):
/// - NEVER allows reclaiming a live leased cell (`is_live_state && lease_expires_ms > now_ms`)
/// - NEVER allows displacing a different collector whose collector lease has not expired
/// - NEVER allows displacing an expired collector without explicit `takeover == true`
pub fn can_reclaim_cell(
  is_live_state : Bool,
  lease_expires_ms : Int64,
  now_ms : Int64,
  has_other_owner : Bool,
  collector_lease_expires_ms : Int64,
  takeover : Bool,
) -> Bool where {
  proof_ensure: res => (!(is_live_state && now_ms < lease_expires_ms) || !res) &&
    (!(has_other_owner && now_ms < collector_lease_expires_ms) || !res) &&
    (!(has_other_owner && !takeover) || !res),
} {
  if is_live_state && now_ms < lease_expires_ms {
    false
  } else if has_other_owner {
    if now_ms < collector_lease_expires_ms {
      false
    } else {
      takeover
    }
  } else {
    true
  }
}

///|
/// Actual GC reclaim duration computation (Dogfood #170):
/// Uses `reclaimed_ms - reclaim_started_ms` when `reclaim_started_ms > 0`,
/// else falls back to `reclaimed_ms - sealed_ms` when `sealed_ms > 0`,
/// never subtracting `lease_expires_ms` and always guaranteeing non-negative duration.
pub fn reclaim_duration_ms(
  reclaimed_ms : Int64,
  reclaim_started_ms : Int64,
  sealed_ms : Int64,
) -> Int64 where {
  proof_require: reclaimed_ms >= 0L && reclaim_started_ms >= 0L && sealed_ms >= 0L,
  proof_ensure: res => res >= 0L &&
    (!(reclaim_started_ms > 0L && reclaimed_ms >= reclaim_started_ms) ||
      res == reclaimed_ms - reclaim_started_ms) &&
    (!(reclaim_started_ms == 0L && sealed_ms > 0L && reclaimed_ms >= sealed_ms) ||
      res == reclaimed_ms - sealed_ms),
} {
  if reclaim_started_ms > 0L && reclaimed_ms >= reclaim_started_ms {
    reclaimed_ms - reclaim_started_ms
  } else if sealed_ms > 0L && reclaimed_ms >= sealed_ms {
    reclaimed_ms - sealed_ms
  } else {
    0L
  }
}

///|
/// Row-7 stale-running lease guard (W7.3 / W5.2 / P0-12):
/// - NEVER marks a cell abandoned when cgroup observation errored or saw live processes
/// - NEVER marks a starting cell abandoned on missing cgroup during the startup grace window
///   before cgroup creation has ever been observed
pub fn can_mark_stale_running(
  cgroup_observed : Bool,
  now_ms : Int64,
  started_ms : Int64,
  startup_grace_ms : Int64,
  is_obs_error : Bool,
  is_populated : Bool,
  is_confirmed_empty : Bool,
) -> Bool where {
  proof_require: now_ms >= 0L && started_ms >= 0L && startup_grace_ms >= 0L &&
    started_ms <= now_ms &&
    started_ms <= 9223372036854775807L - startup_grace_ms,
  proof_ensure: res => (!is_obs_error || !res) &&
    (!is_populated || !res) &&
    (!(!cgroup_observed && !is_confirmed_empty && now_ms < started_ms + startup_grace_ms) ||
      !res),
} {
  if is_obs_error || is_populated {
    false
  } else if is_confirmed_empty || cgroup_observed {
    true
  } else {
    now_ms >= started_ms + startup_grace_ms
  }
}

///|
/// Live-cell guard for `git gc --prune=now` (W9.2):
/// Refuses immediate object pruning whenever registry is unhealthy or ANY cell is Created or Running.
pub fn can_run_prune_now(
  created_count : Int,
  running_count : Int,
  registry_healthy : Bool,
) -> Bool where {
  proof_require: created_count >= 0 && running_count >= 0,
  proof_ensure: res => res == (registry_healthy && created_count == 0 && running_count == 0),
} {
  registry_healthy && created_count == 0 && running_count == 0
}

///|
/// Row-3 orphan cell directory quarantine guard (W9.6):
/// Refuses quarantining/deleting any directory that is registered as a non-reclaimed cell
/// in SQLite or has worktree metadata in hub.git.
pub fn can_quarantine_row3_dir(
  in_registry_non_reclaimed : Bool,
  has_worktree_meta : Bool,
) -> Bool where {
  proof_ensure: res => res == (!in_registry_non_reclaimed && !has_worktree_meta),
} {
  !in_registry_non_reclaimed && !has_worktree_meta
}

///|
/// Q08-01 / Q08-02: Total typed map relating the 5 plan states
/// (`0=Idle, 1=Active, 2=Done, 3=Hung, 4=Killed`) to the 6 runtime states
/// (`0=Created, 1=Running, 2=Submitted, 3=Abandoned, 4=Sealed, 5=Reclaimed`).
pub fn q08_cell_state_pair_allowed(
  plan_code : Int32,
  runtime_code : Int32,
) -> Bool where {
  proof_require: 0 <= plan_code &&
  plan_code <= 4 &&
  0 <= runtime_code &&
  runtime_code <= 5,
  proof_ensure: res => {
    (if plan_code == 0 { res == (runtime_code == 0) } else { true }) &&
    (if plan_code == 1 { res == (runtime_code != 3) } else { true }) &&
    (if plan_code == 2 {
      res == (runtime_code == 2 || runtime_code == 4 || runtime_code == 5)
    } else {
      true
    }) &&
    (if plan_code == 3 { res == (runtime_code != 2) } else { true }) &&
    (if plan_code == 4 {
      res == (runtime_code == 3 || runtime_code == 4 || runtime_code == 5)
    } else {
      true
    }) &&
    (if plan_code == 2 && (runtime_code == 0 || runtime_code == 1 || runtime_code == 3) {
      !res
    } else {
      true
    })
  },
} {
  if plan_code == 0 {
    runtime_code == 0
  } else if plan_code == 1 {
    runtime_code != 3
  } else if plan_code == 2 {
    runtime_code == 2 || runtime_code == 4 || runtime_code == 5
  } else if plan_code == 3 {
    runtime_code != 2
  } else {
    runtime_code == 3 || runtime_code == 4 || runtime_code == 5
  }
}

///|
/// Q08 write-lease fencing guard:
/// Displaced/stale write leases (`lease_fence < active_fence`) or inactive write
/// grants are strictly refused; only an active write grant holding the exact
/// current fence token may write.
pub fn q08_write_lease_fenced(
  lease_fence : Int64,
  active_fence : Int64,
  write_grant_live : Bool,
) -> Bool where {
  proof_require: lease_fence >= 0L && active_fence >= 0L,
  proof_ensure: res => {
    (if !write_grant_live { !res } else { true }) &&
    (if lease_fence < active_fence { !res } else { true }) &&
    (if lease_fence != active_fence { !res } else { true }) &&
    res == (write_grant_live && lease_fence == active_fence)
  },
} {
  write_grant_live && lease_fence == active_fence
}

///|
/// Q08-11 single repair-cell uniqueness guard under global CRITICAL finding:
/// When a global CRITICAL finding is open, at most one repair cell holding a
/// valid ruling Receipt may occupy the repair slot.
pub fn q08_repair_slot_available(
  is_global_critical : Bool,
  active_repair_count : Int32,
  has_valid_ruling : Bool,
) -> Bool where {
  proof_require: 0 <= active_repair_count && active_repair_count <= 2147483647,
  proof_ensure: res => {
    (if is_global_critical && active_repair_count >= 1 { !res } else { true }) &&
    (if is_global_critical && !has_valid_ruling { !res } else { true }) &&
    res == (!is_global_critical || (has_valid_ruling && active_repair_count == 0))
  },
} {
  !is_global_critical || (has_valid_ruling && active_repair_count == 0)
}

///|
test "verified cell GC safety kernels match runtime behavior" {
  assert_eq(next_collector_fence(0L), 1L)
  assert_eq(next_collector_fence(41L), 42L)
  // Live lease blocks reclaim
  assert_false(can_reclaim_cell(true, 2000L, 1000L, false, 0L, false))
  // Expired lease allows reclaim
  assert_true(can_reclaim_cell(true, 1000L, 1000L, false, 0L, false))
  // Active other collector blocks even with takeover=true
  assert_false(can_reclaim_cell(false, 500L, 1000L, true, 2000L, true))
  // Expired other collector blocks without takeover, allows with takeover
  assert_false(can_reclaim_cell(false, 500L, 3000L, true, 2000L, false))
  assert_true(can_reclaim_cell(false, 500L, 3000L, true, 2000L, true))
  // Reclaim duration uses reclaim_started_ms or sealed_ms, never negative
  assert_eq(reclaim_duration_ms(1500L, 1200L, 1300L), 300L)
  assert_eq(reclaim_duration_ms(1500L, 0L, 1300L), 200L)
  assert_eq(reclaim_duration_ms(1000L, 1500L, 1300L), 0L)
  // W7.3 starting-cell grace & observation error safety
  assert_false(can_mark_stale_running(false, 1050L, 1000L, 3000L, false, false, false))
  assert_true(can_mark_stale_running(false, 4000L, 1000L, 3000L, false, false, false))
  assert_false(can_mark_stale_running(true, 5000L, 1000L, 3000L, true, false, false))
  assert_false(can_mark_stale_running(true, 5000L, 1000L, 3000L, false, true, false))
  assert_true(can_mark_stale_running(false, 1050L, 1000L, 3000L, false, false, true))
  // W9.2 prune_now guard
  assert_false(can_run_prune_now(1, 0, true))
  assert_false(can_run_prune_now(0, 1, true))
  assert_false(can_run_prune_now(0, 0, false))
  assert_true(can_run_prune_now(0, 0, true))
  // W9.6 Row 3 guard
  assert_false(can_quarantine_row3_dir(true, false))
  assert_false(can_quarantine_row3_dir(false, true))
  assert_true(can_quarantine_row3_dir(false, false))
  // Q08 state map, write-lease fencing, and global CRITICAL repair-slot uniqueness
  assert_true(q08_cell_state_pair_allowed(0, 0))
  assert_false(q08_cell_state_pair_allowed(0, 1))
  assert_true(q08_cell_state_pair_allowed(1, 5))
  assert_false(q08_cell_state_pair_allowed(2, 3))
  assert_true(q08_write_lease_fenced(3L, 3L, true))
  assert_false(q08_write_lease_fenced(2L, 3L, true))
  assert_false(q08_write_lease_fenced(3L, 3L, false))
  assert_true(q08_repair_slot_available(true, 0, true))
  assert_false(q08_repair_slot_available(true, 1, true))
  assert_false(q08_repair_slot_available(true, 0, false))
}
