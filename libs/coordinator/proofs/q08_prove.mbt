///|
/// Formally verified pure-integer Silverfire Q08 control-plane kernels for
/// `hoskinson/selune_coordinator` (`proofs/q08_prove.mbt`).
///
/// Discharged via `moon prove --deny-warn` under BOTH:
///   1. Default mathematical-Int prelude, AND
///   2. 32-bit signed machine-Int prelude (`prelude_proof_machine_int`).
///
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Directly imported and called by production code in `libs/coordinator` (`Q08-29`).

///|
/// Q08-01 / Q08-02: Total typed map relating the 5 plan states
/// (`0=Idle, 1=Active, 2=Done, 3=Hung, 4=Killed`) to the 6 runtime states
/// (`0=Created, 1=Running, 2=Submitted, 3=Abandoned, 4=Sealed, 5=Reclaimed`).
///
/// Canonical deadlock-free mapping:
///   - Idle   (0): {Created(0)}
///   - Active (1): {Created(0), Running(1), Submitted(2), Sealed(4), Reclaimed(5)}
///   - Done   (2): {Submitted(2), Sealed(4), Reclaimed(5)}
///   - Hung   (3): {Created(0), Running(1), Abandoned(3), Sealed(4), Reclaimed(5)}
///   - Killed (4): {Abandoned(3), Sealed(4), Reclaimed(5)}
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
    (if plan_code == 2 &&
      (runtime_code == 0 || runtime_code == 1 || runtime_code == 3) {
      !res
    } else {
      true
    }) &&
    (if plan_code == 1 &&
      (runtime_code == 2 || runtime_code == 4 || runtime_code == 5) {
      res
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
/// Q08-02 totality witness: every plan state in `0..4` maps to a valid runtime
/// state in `0..5` permitted by `q08_cell_state_pair_allowed`.
pub fn q08_canonical_runtime_for_plan(plan_code : Int32) -> Int32 where {
  proof_require: 0 <= plan_code && plan_code <= 4,
  proof_ensure: rt => {
    0 <= rt &&
    rt <= 5 &&
    (if plan_code == 0 { rt == 0 } else { true }) &&
    (if plan_code == 1 { rt == 1 } else { true }) &&
    (if plan_code == 2 { rt == 5 } else { true }) &&
    (if plan_code == 3 { rt == 3 } else { true }) &&
    (if plan_code == 4 { rt == 5 } else { true })
  },
} {
  if plan_code == 0 {
    0
  } else if plan_code == 1 {
    1
  } else if plan_code == 2 {
    5
  } else if plan_code == 3 {
    3
  } else {
    5
  }
}

///|
/// Q08-03 / Q08-04: Cell closure gate (`Active -> Done`).
/// Refuses closure whenever APPROVED audit is absent OR matching ReplayVerifier
/// replay is absent, regardless of runtime cleanup state (`Submitted`, `Sealed`,
/// or `Reclaimed`). Also refuses closure of non-Active or unsubmitted/abandoned cells.
pub fn q08_can_close_cell(
  plan_code : Int32,
  runtime_code : Int32,
  audit_approved : Bool,
  replay_matched : Bool,
) -> Bool where {
  proof_require: 0 <= plan_code &&
  plan_code <= 4 &&
  0 <= runtime_code &&
  runtime_code <= 5,
  proof_ensure: res => {
    (if !audit_approved { !res } else { true }) &&
    (if !replay_matched { !res } else { true }) &&
    (if plan_code != 1 { !res } else { true }) &&
    (if runtime_code == 0 || runtime_code == 1 || runtime_code == 3 {
      !res
    } else {
      true
    }) &&
    res ==
    (
      plan_code == 1 &&
      (runtime_code == 2 || runtime_code == 4 || runtime_code == 5) &&
      audit_approved &&
      replay_matched
    )
  },
} {
  plan_code == 1 &&
  (runtime_code == 2 || runtime_code == 4 || runtime_code == 5) &&
  audit_approved &&
  replay_matched
}

///|
/// Q08-20 / Q08-21: Fail-closed run scope classification.
/// `scope_flag`: `0 = OutOfScope`, `1 = InScope`, `2 = UnknownScope`.
/// Unknown scope is ALWAYS treated as in-scope.
pub fn q08_effective_in_scope(scope_flag : Int32) -> Bool where {
  proof_require: 0 <= scope_flag && scope_flag <= 2,
  proof_ensure: res => {
    (if scope_flag == 2 { res } else { true }) &&
    (if scope_flag == 1 { res } else { true }) &&
    (if scope_flag == 0 { !res } else { true }) &&
    res == (scope_flag != 0)
  },
} {
  scope_flag != 0
}

///|
/// Q08-08..Q08-13, Q08-17, Q08-18: Strict ordered dispatch predicate (Tests 1-5).
/// Return codes:
///   1 = Deny (Test 1: host STOP denies all cells, repair included)
///   2 = Deny (Test 2: invalid arming denies all cells, repair included)
///   3 = Deny (Test 3: global CRITICAL denies all except <= 1 ruling-authorized repair cell)
///   4 = Deny (Test 4: in-scope non-global CRITICAL/HIGH holds affected non-repair cells)
///   5 = Allow (Test 3: single designated repair cell under global CRITICAL + ruling Receipt)
///   6 = Allow (Test 4: designated repair cell under scoped hold)
///   7 = Allow (Test 5: normal dispatch)
pub fn q08_dispatch_decision(
  host_stop : Bool,
  arming_valid : Bool,
  has_open_global_critical : Bool,
  global_ruling_valid_for_cell : Bool,
  active_global_repair_count : Int32,
  has_blocking_scoped_finding : Bool,
  is_scoped_repair_for_all_blocking : Bool,
) -> Int32 where {
  proof_require: 0 <= active_global_repair_count &&
  active_global_repair_count <= 2147483647,
  proof_ensure: res => {
    1 <= res &&
    res <= 7 &&
    (if host_stop { res == 1 } else { true }) &&
    (if !host_stop && !arming_valid { res == 2 } else { true }) &&
    (if !host_stop && arming_valid && has_open_global_critical {
      if global_ruling_valid_for_cell && active_global_repair_count == 0 {
        res == 5
      } else {
        res == 3
      }
    } else {
      true
    }) &&
    (if has_open_global_critical && active_global_repair_count >= 1 {
      res <= 4
    } else {
      true
    }) &&
    (if !host_stop &&
      arming_valid &&
      !has_open_global_critical &&
      has_blocking_scoped_finding {
      if is_scoped_repair_for_all_blocking {
        res == 6
      } else {
        res == 4
      }
    } else {
      true
    }) &&
    (if !host_stop &&
      arming_valid &&
      !has_open_global_critical &&
      !has_blocking_scoped_finding {
      res == 7
    } else {
      true
    })
  },
} {
  if host_stop {
    1
  } else if !arming_valid {
    2
  } else if has_open_global_critical {
    if global_ruling_valid_for_cell && active_global_repair_count == 0 {
      5
    } else {
      3
    }
  } else if has_blocking_scoped_finding {
    if is_scoped_repair_for_all_blocking {
      6
    } else {
      4
    }
  } else {
    7
  }
}

///|
/// Q08-14 / Q08-15 / Q08-19: Stop and hold clearing soundness.
/// Clears iff a fresh tick started strictly after the fix, finished at or before
/// coordinator clock, verified bytes/tree/ToolchainDigest, and no longer reports
/// the finding. Explicitly does NOT require a new tree (same-tree clearing).
pub fn q08_can_clear_hold(
  tick_started_s : Int64,
  fix_applied_s : Int64,
  tick_finished_s : Int64,
  clock_now_s : Int64,
  bytes_verified : Bool,
  tree_verified : Bool,
  toolchain_verified : Bool,
  finding_still_reported : Bool,
) -> Bool where {
  proof_require: tick_started_s >= 0L &&
  fix_applied_s >= 0L &&
  tick_finished_s >= 0L &&
  clock_now_s >= 0L,
  proof_ensure: res => {
    (if tick_started_s <= fix_applied_s { !res } else { true }) &&
    (if tick_finished_s < tick_started_s || tick_finished_s > clock_now_s {
      !res
    } else {
      true
    }) &&
    (if !bytes_verified || !tree_verified || !toolchain_verified {
      !res
    } else {
      true
    }) &&
    (if finding_still_reported { !res } else { true }) &&
    res ==
    (
      tick_started_s > fix_applied_s &&
      tick_finished_s >= tick_started_s &&
      tick_finished_s <= clock_now_s &&
      bytes_verified &&
      tree_verified &&
      toolchain_verified &&
      !finding_still_reported
    )
  },
} {
  tick_started_s > fix_applied_s &&
  tick_finished_s >= tick_started_s &&
  tick_finished_s <= clock_now_s &&
  bytes_verified &&
  tree_verified &&
  toolchain_verified &&
  !finding_still_reported
}

///|
/// Q08-25: Overflow-safe 64-bit epoch hang cutoff predicate (`elapsed_s >= 1800L`,
/// supporting post-2038 `Int64` timestamps cleanly).
pub fn q08_hang_cutoff_exact_i64(
  last_progress_s : Int64,
  now_s : Int64,
) -> Bool where {
  proof_require: last_progress_s >= 0L && now_s >= last_progress_s,
  proof_ensure: res => {
    (if now_s - last_progress_s >= 1800L { res } else { !res }) &&
    res == (now_s - last_progress_s >= 1800L)
  },
} {
  now_s - last_progress_s >= 1800L
}

///|
/// Q08-25: Overflow-safe 64-bit epoch heartbeat staleness predicate
/// (`elapsed_s > 300L`, supporting post-2038 `Int64` timestamps cleanly).
pub fn q08_heartbeat_overdue_exact_i64(
  last_heartbeat_s : Int64,
  now_s : Int64,
) -> Bool where {
  proof_require: last_heartbeat_s >= 0L && now_s >= last_heartbeat_s,
  proof_ensure: res => {
    (if now_s - last_heartbeat_s > 300L { res } else { !res }) &&
    res == (now_s - last_heartbeat_s > 300L)
  },
} {
  now_s - last_heartbeat_s > 300L
}

///|
/// Q08-10 / Q08-16: Warden heartbeat freshness predicate (`<= 300s` and non-future).
pub fn q08_warden_heartbeat_fresh(
  last_heartbeat_s : Int64,
  clock_now_s : Int64,
) -> Bool where {
  proof_require: last_heartbeat_s >= 0L && clock_now_s >= 0L,
  proof_ensure: res => {
    (if last_heartbeat_s > clock_now_s { !res } else { true }) &&
    (if clock_now_s >= last_heartbeat_s &&
      clock_now_s - last_heartbeat_s > 300L {
      !res
    } else {
      true
    }) &&
    res ==
    (
      last_heartbeat_s <= clock_now_s &&
      clock_now_s - last_heartbeat_s <= 300L
    )
  },
} {
  last_heartbeat_s <= clock_now_s && clock_now_s - last_heartbeat_s <= 300L
}

///|
/// Q08-16: Invalid arming clearing criteria.
/// Clears iff a new Tick-0 Receipt accepted by native lint exists AND Warden is live.
pub fn q08_can_clear_invalid_arming(
  tick0_lint_accepted : Bool,
  warden_live : Bool,
) -> Bool where {
  proof_ensure: res => {
    (if !tick0_lint_accepted { !res } else { true }) &&
    (if !warden_live { !res } else { true }) &&
    res == (tick0_lint_accepted && warden_live)
  },
} {
  tick0_lint_accepted && warden_live
}

///|
/// Q08-23 / Q08-27: Ruling Receipt expiry check against the coordinator's own
/// authoritative Int64 epoch clock.
pub fn q08_ruling_unexpired(
  expires_at_s : Int64,
  coordinator_clock_s : Int64,
) -> Bool where {
  proof_require: expires_at_s >= 0L && coordinator_clock_s >= 0L,
  proof_ensure: res => {
    (if expires_at_s <= coordinator_clock_s { !res } else { true }) &&
    res == (expires_at_s > coordinator_clock_s)
  },
} {
  expires_at_s > coordinator_clock_s
}

///|
/// Q08-22 / Q08-23: Out-of-scope merge hold release criteria.
/// Releases iff a fix verified by a fresh tick exists OR an unexpired ruling
/// Receipt bound to the current tree, finding, and affected paths exists.
pub fn q08_can_release_merge_hold(
  fix_verified_by_fresh_tick : Bool,
  ruling_matches_finding : Bool,
  ruling_matches_tree : Bool,
  ruling_unexpired : Bool,
  ruling_covers_paths : Bool,
) -> Bool where {
  proof_ensure: res => {
    (if fix_verified_by_fresh_tick { res } else { true }) &&
    (if !fix_verified_by_fresh_tick && !ruling_unexpired { !res } else { true }) &&
    (if !fix_verified_by_fresh_tick && !ruling_matches_tree {
      !res
    } else {
      true
    }) &&
    (if !fix_verified_by_fresh_tick && !ruling_matches_finding {
      !res
    } else {
      true
    }) &&
    (if !fix_verified_by_fresh_tick && !ruling_covers_paths {
      !res
    } else {
      true
    }) &&
    res ==
    (
      fix_verified_by_fresh_tick ||
      (
        ruling_matches_finding &&
        ruling_matches_tree &&
        ruling_unexpired &&
        ruling_covers_paths
      )
    )
  },
} {
  fix_verified_by_fresh_tick ||
  (
    ruling_matches_finding &&
    ruling_matches_tree &&
    ruling_unexpired &&
    ruling_covers_paths
  )
}

///|
/// Q08-28: Self-blocking hold rejection predicate.
/// Rejects any hold that declares designated repair cell(s) when zero of them
/// are free of dependencies on held work.
pub fn q08_hold_repair_viable(
  designated_repair_count : Int32,
  viable_repair_count : Int32,
) -> Bool where {
  proof_require: 0 <= designated_repair_count &&
  0 <= viable_repair_count &&
  viable_repair_count <= designated_repair_count,
  proof_ensure: res => {
    (if designated_repair_count > 0 && viable_repair_count == 0 {
      !res
    } else {
      true
    }) &&
    (if viable_repair_count > 0 { res } else { true }) &&
    res == (designated_repair_count == 0 || viable_repair_count > 0)
  },
} {
  designated_repair_count == 0 || viable_repair_count > 0
}
