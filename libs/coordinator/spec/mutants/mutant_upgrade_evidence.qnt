// Selune Coordinator formal state-machine model (Quint 0.35.0).
//
// Scope: models the bounded multi-cell coordinator lifecycle across Wave0, Wave1,
// Backfill, and Audit:
//   1. Fleet and queue conservation (`active_workers + idle_workers == TOTAL_WORKERS`).
//   2. Backfill saturation (`unblocked_queue > 0 => idle_workers <= 2` in Wave1/Backfill).
//   3. Tick-0 Warden arming and GATE-0 lint before Wave >= 1 admission.
//   4. Disjoint write-path ownership across active workers.
//   5. Exact 30-minute (1800s) hang cutoff detection.
//   6. Non-upgradable L0..L3 evidence level and 10-value EvidenceStatus verdict meet.
//
// Out of scope: filesystem symlink traversal, live JSON parsing, host OS process signals
// (covered by runtime unit tests in libs/coordinator/ and shell controls in gameplan_lint.sh).
module mutant_upgrade_evidence {
  pure val TOTAL_WORKERS = 6
  pure val MAX_IDLE_BACKFILL = 2
  pure val HANG_CUTOFF_S = 1800
  pure val MAX_EVIDENCE_LEVEL = 3
  pure val MAX_VERDICT = 9
  pure val WORKER_IDS = Set(0, 1, 2, 3, 4, 5)
  pure val ALL_PATHS = Set(1, 2, 3, 4, 5, 6)
  pure val DT_STEPS = Set(300, 600, 900)
  pure val ENQUEUE_DELTAS = Set(1, 2, 3)
  pure val LEVELS = Set(0, 1, 2, 3)
  pure val VERDICTS = Set(0, 4, 7, 8, 9)

  var phase: str
  var gameplan_lint_ok: bool
  var warden_armed_tick0: bool
  var warden_healthy: bool
  var active_workers: int
  var idle_workers: int
  var unblocked_queue: int
  var active_set: Set[int]
  var owned_paths: int -> Set[int]
  var now_s: int
  var worker_last_progress_s: int -> int
  var hung_detected: Set[int]
  var proven_level: int
  var claimed_level: int
  var effective_level: int
  var lhs_verdict: int
  var rhs_verdict: int
  var joined_verdict: int
  var audit_passed: bool

  pure def minInt(a: int, b: int): int = if (a <= b) a else b

  pure def pathForWorker(w: int): Set[int] = Set(w + 1)

  pure def pickFirstN(s: Set[int], n: int): Set[int] =
    s.filter(w => s.filter(u => u < w).size() < n)

  pure def assignPaths(active: Set[int]): int -> Set[int] =
    WORKER_IDS.mapBy(w => if (active.contains(w)) pathForWorker(w) else Set())

  action init = all {
    phase' = "Wave0",
    gameplan_lint_ok' = false,
    warden_armed_tick0' = false,
    warden_healthy' = false,
    active_workers' = 0,
    idle_workers' = TOTAL_WORKERS,
    unblocked_queue' = 4,
    active_set' = Set(),
    owned_paths' = WORKER_IDS.mapBy(_ => Set()),
    now_s' = 0,
    worker_last_progress_s' = WORKER_IDS.mapBy(_ => 0),
    hung_detected' = Set(),
    proven_level' = 1,
    claimed_level' = 1,
    effective_level' = 1,
    lhs_verdict' = 7,
    rhs_verdict' = 8,
    joined_verdict' = 7,
    audit_passed' = false,
  }

  action pass_gate0_and_arm_warden = all {
    phase == "Wave0",
    not(warden_armed_tick0),
    gameplan_lint_ok' = true,
    warden_armed_tick0' = true,
    warden_healthy' = true,
    phase' = phase,
    active_workers' = active_workers,
    idle_workers' = idle_workers,
    unblocked_queue' = unblocked_queue,
    active_set' = active_set,
    owned_paths' = owned_paths,
    now_s' = now_s,
    worker_last_progress_s' = worker_last_progress_s,
    hung_detected' = hung_detected,
    proven_level' = proven_level,
    claimed_level' = claimed_level,
    effective_level' = effective_level,
    lhs_verdict' = lhs_verdict,
    rhs_verdict' = rhs_verdict,
    joined_verdict' = joined_verdict,
    audit_passed' = audit_passed,
  }

  action enter_wave1 = {
    val dispatched = minInt(idle_workers, unblocked_queue)
    val idle_pool = WORKER_IDS.exclude(active_set)
    val chosen = pickFirstN(idle_pool, dispatched)
    val next_active_set = active_set.union(chosen)
    all {
      phase == "Wave0",
      gameplan_lint_ok,
      warden_armed_tick0,
      warden_healthy,
      phase' = "Wave1",
      active_workers' = active_workers + dispatched,
      idle_workers' = idle_workers - dispatched,
      unblocked_queue' = unblocked_queue - dispatched,
      active_set' = next_active_set,
      owned_paths' = assignPaths(next_active_set),
      worker_last_progress_s' = WORKER_IDS.mapBy(w =>
        if (chosen.contains(w)) now_s else worker_last_progress_s.get(w)
      ),
      gameplan_lint_ok' = gameplan_lint_ok,
      warden_armed_tick0' = warden_armed_tick0,
      warden_healthy' = warden_healthy,
      now_s' = now_s,
      hung_detected' = hung_detected,
      proven_level' = proven_level,
      claimed_level' = claimed_level,
      effective_level' = effective_level,
      lhs_verdict' = lhs_verdict,
      rhs_verdict' = rhs_verdict,
      joined_verdict' = joined_verdict,
      audit_passed' = audit_passed,
    }
  }

  action enqueue_and_backfill = {
    nondet delta = oneOf(ENQUEUE_DELTAS)
    val q_after_enq = minInt(8, unblocked_queue + delta)
    val dispatched = minInt(idle_workers, q_after_enq)
    val idle_pool = WORKER_IDS.exclude(active_set)
    val chosen = pickFirstN(idle_pool, dispatched)
    val next_active_set = active_set.union(chosen)
    all {
      phase == "Wave1" or phase == "Backfill",
      phase' = "Backfill",
      active_workers' = active_workers + dispatched,
      idle_workers' = idle_workers - dispatched,
      unblocked_queue' = q_after_enq - dispatched,
      active_set' = next_active_set,
      owned_paths' = assignPaths(next_active_set),
      worker_last_progress_s' = WORKER_IDS.mapBy(w =>
        if (chosen.contains(w)) now_s else worker_last_progress_s.get(w)
      ),
      gameplan_lint_ok' = gameplan_lint_ok,
      warden_armed_tick0' = warden_armed_tick0,
      warden_healthy' = warden_healthy,
      now_s' = now_s,
      hung_detected' = hung_detected,
      proven_level' = proven_level,
      claimed_level' = claimed_level,
      effective_level' = effective_level,
      lhs_verdict' = lhs_verdict,
      rhs_verdict' = rhs_verdict,
      joined_verdict' = joined_verdict,
      audit_passed' = audit_passed,
    }
  }

  action worker_complete = {
    nondet done_w = oneOf(active_set)
    val after_release = active_set.exclude(Set(done_w))
    val idle_after_release = idle_workers + 1
    val dispatched = minInt(idle_after_release, unblocked_queue)
    val idle_pool = WORKER_IDS.exclude(after_release)
    val chosen = pickFirstN(idle_pool, dispatched)
    val next_active_set = after_release.union(chosen)
    all {
      phase == "Wave1" or phase == "Backfill",
      active_set.size() > 0,
      phase' = "Backfill",
      active_workers' = active_workers - 1 + dispatched,
      idle_workers' = idle_after_release - dispatched,
      unblocked_queue' = unblocked_queue - dispatched,
      active_set' = next_active_set,
      owned_paths' = assignPaths(next_active_set),
      worker_last_progress_s' = WORKER_IDS.mapBy(w =>
        if (chosen.contains(w)) now_s else worker_last_progress_s.get(w)
      ),
      hung_detected' = hung_detected.exclude(Set(done_w)),
      gameplan_lint_ok' = gameplan_lint_ok,
      warden_armed_tick0' = warden_armed_tick0,
      warden_healthy' = warden_healthy,
      now_s' = now_s,
      proven_level' = proven_level,
      claimed_level' = claimed_level,
      effective_level' = effective_level,
      lhs_verdict' = lhs_verdict,
      rhs_verdict' = rhs_verdict,
      joined_verdict' = joined_verdict,
      audit_passed' = audit_passed,
    }
  }

  action tick_clock_and_check_hangs = {
    nondet dt = oneOf(DT_STEPS)
    val next_now = now_s + dt
    val next_hung = active_set.filter(w => next_now - worker_last_progress_s.get(w) >= HANG_CUTOFF_S)
    all {
      phase == "Wave1" or phase == "Backfill",
      now_s <= 7200,
      now_s' = next_now,
      hung_detected' = next_hung,
      phase' = phase,
      gameplan_lint_ok' = gameplan_lint_ok,
      warden_armed_tick0' = warden_armed_tick0,
      warden_healthy' = warden_healthy,
      active_workers' = active_workers,
      idle_workers' = idle_workers,
      unblocked_queue' = unblocked_queue,
      active_set' = active_set,
      owned_paths' = owned_paths,
      worker_last_progress_s' = worker_last_progress_s,
      proven_level' = proven_level,
      claimed_level' = claimed_level,
      effective_level' = effective_level,
      lhs_verdict' = lhs_verdict,
      rhs_verdict' = rhs_verdict,
      joined_verdict' = joined_verdict,
      audit_passed' = audit_passed,
    }
  }

  action record_evidence = {
    nondet p_lvl = oneOf(LEVELS)
    nondet c_lvl = oneOf(LEVELS)
    nondet v_lhs = oneOf(VERDICTS)
    nondet v_rhs = oneOf(VERDICTS)
    val eff = if (p_lvl >= c_lvl) p_lvl else c_lvl
    val jv = minInt(v_lhs, v_rhs)
    all {
      phase == "Wave1" or phase == "Backfill",
      proven_level' = p_lvl,
      claimed_level' = c_lvl,
      effective_level' = eff,
      lhs_verdict' = v_lhs,
      rhs_verdict' = v_rhs,
      joined_verdict' = jv,
      phase' = phase,
      gameplan_lint_ok' = gameplan_lint_ok,
      warden_armed_tick0' = warden_armed_tick0,
      warden_healthy' = warden_healthy,
      active_workers' = active_workers,
      idle_workers' = idle_workers,
      unblocked_queue' = unblocked_queue,
      active_set' = active_set,
      owned_paths' = owned_paths,
      now_s' = now_s,
      worker_last_progress_s' = worker_last_progress_s,
      hung_detected' = hung_detected,
      audit_passed' = audit_passed,
    }
  }

  action close_audit = all {
    phase == "Backfill",
    warden_armed_tick0,
    warden_healthy,
    effective_level <= proven_level,
    phase' = "Audit",
    audit_passed' = joined_verdict >= 8,
    gameplan_lint_ok' = gameplan_lint_ok,
    warden_armed_tick0' = warden_armed_tick0,
    warden_healthy' = warden_healthy,
    active_workers' = active_workers,
    idle_workers' = idle_workers,
    unblocked_queue' = unblocked_queue,
    active_set' = active_set,
    owned_paths' = owned_paths,
    now_s' = now_s,
    worker_last_progress_s' = worker_last_progress_s,
    hung_detected' = hung_detected,
    proven_level' = proven_level,
    claimed_level' = claimed_level,
    effective_level' = effective_level,
    lhs_verdict' = lhs_verdict,
    rhs_verdict' = rhs_verdict,
    joined_verdict' = joined_verdict,
  }

  action step = any {
    pass_gate0_and_arm_warden,
    enter_wave1,
    enqueue_and_backfill,
    worker_complete,
    tick_clock_and_check_hangs,
    record_evidence,
    close_audit,
  }

  // ---- State Invariants (parameter-free Boolean predicates) ----

  val inv_fleet_conserved: bool =
    active_workers >= 0 and
    idle_workers >= 0 and
    active_workers + idle_workers == TOTAL_WORKERS and
    active_set.size() == active_workers and
    unblocked_queue >= 0

  val inv_backfill_saturated: bool =
    (phase == "Wave1" or phase == "Backfill") implies
      (unblocked_queue > 0 implies idle_workers <= MAX_IDLE_BACKFILL)

  val inv_warden_before_wave1: bool =
    (phase != "Wave0") implies (gameplan_lint_ok and warden_armed_tick0 and warden_healthy)

  val inv_disjoint_ownership: bool =
    WORKER_IDS.forall(w1 =>
      WORKER_IDS.forall(w2 =>
        (w1 != w2) implies (owned_paths.get(w1).intersect(owned_paths.get(w2)) == Set())
      )
    )

  val inv_hang_cutoff_exact: bool =
    hung_detected.forall(w => now_s - worker_last_progress_s.get(w) >= HANG_CUTOFF_S)

  val inv_evidence_monotone: bool =
    0 <= effective_level and
    effective_level <= MAX_EVIDENCE_LEVEL and
    effective_level <= proven_level and
    effective_level <= claimed_level and
    0 <= joined_verdict and
    joined_verdict <= MAX_VERDICT and
    joined_verdict <= lhs_verdict and
    joined_verdict <= rhs_verdict and
    (joined_verdict >= 8 implies (lhs_verdict >= 8 and rhs_verdict >= 8)) and
    (joined_verdict == 9 implies (lhs_verdict == 9 and rhs_verdict == 9))

  val inv_all: bool =
    inv_fleet_conserved and
    inv_backfill_saturated and
    inv_warden_before_wave1 and
    inv_disjoint_ownership and
    inv_hang_cutoff_exact and
    inv_evidence_monotone

  // Reachability witness: coordinator reaches Audit with L3 proved evidence & armed Warden.
  val wit_audit_closed: bool =
    phase == "Audit" and
    audit_passed and
    warden_armed_tick0 and
    effective_level == 3 and
    joined_verdict == 9
}
