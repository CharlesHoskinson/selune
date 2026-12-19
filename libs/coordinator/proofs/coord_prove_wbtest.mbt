///|
test "coord_prove concrete boundary witnesses" {
  // 1. Backfill saturation
  assert_eq(backfill_saturates_fleet(2, 8, 12), (10, 0, 4))
  assert_eq(backfill_saturates_fleet(4, 6, 3), (7, 3, 0))
  assert_eq(backfill_saturates_to_reserve(2, 8, 10, 2), (8, 2, 4))

  // 2. Wave 1 requires Tick-0 Warden + GATE-0 lint
  assert_true(wave1_requires_warden_tick0(false, false, false, 0))
  assert_false(wave1_requires_warden_tick0(true, false, true, 1))
  assert_false(wave1_requires_warden_tick0(false, true, true, 1))
  assert_false(wave1_requires_warden_tick0(true, true, false, 1))
  assert_true(wave1_requires_warden_tick0(true, true, true, 1))

  // 3. Non-upgradable L0..L3 and 10-value EvidenceStatus lattice
  assert_eq(evidence_level_monotone(1, 3), (1, false))
  assert_eq(evidence_level_monotone(3, 2), (2, true))
  assert_eq(evidence_verdict_monotone(9, 7), (7, false))
  assert_eq(evidence_verdict_monotone(9, 8), (8, true))
  assert_eq(evidence_verdict_monotone(9, 9), (9, true))

  // 4. Exact 1800s hang & 300s heartbeat boundaries
  assert_false(hang_cutoff_exact(1000, 2799))
  assert_true(hang_cutoff_exact(1000, 2800))
  assert_false(heartbeat_overdue_exact(500, 799))
  assert_false(heartbeat_overdue_exact(500, 800))
  assert_true(heartbeat_overdue_exact(500, 801))

  // 5. Overflow-safe RAM budget including max 32-bit Int inputs
  assert_true(ram_budget_safe(12, 4096, 65536))
  assert_false(ram_budget_safe(12, 4096, 65535))
  assert_false(ram_budget_safe(2147483647, 2147483647, 2147483647))
  assert_true(ram_budget_safe(1, 1610612735, 2147483647))
  assert_false(ram_budget_safe(1, 1610612736, 2147483647))
  assert_true(ram_budget_safe_equiv_direct(12, 4096, 65536))
  assert_false(ram_budget_safe_equiv_direct(12, 4096, 65535))
}

///|
test "q08_prove concrete witnesses match dual-prelude contracts" {
  // Total state map & canonical runtime witness
  assert_true(q08_cell_state_pair_allowed(0, 0))
  assert_false(q08_cell_state_pair_allowed(0, 1))
  assert_true(q08_cell_state_pair_allowed(1, 5))
  assert_false(q08_cell_state_pair_allowed(1, 3))
  assert_true(q08_cell_state_pair_allowed(2, 5))
  assert_false(q08_cell_state_pair_allowed(2, 0))
  for p in 0..<=4 {
    let rt = q08_canonical_runtime_for_plan(p)
    assert_true(q08_cell_state_pair_allowed(p, rt))
  }
  // Cell closure requires audit AND replay
  assert_false(q08_can_close_cell(1, 5, false, true))
  assert_false(q08_can_close_cell(1, 5, true, false))
  assert_true(q08_can_close_cell(1, 5, true, true))
  // Unknown scope defaults to in-scope
  assert_false(q08_effective_in_scope(0))
  assert_true(q08_effective_in_scope(1))
  assert_true(q08_effective_in_scope(2))
  // Ordered dispatch Tests 1-5 precedence & single global repair uniqueness
  assert_eq(q08_dispatch_decision(true, true, true, true, 0, true, true), 1)
  assert_eq(q08_dispatch_decision(false, false, true, true, 0, true, true), 2)
  assert_eq(q08_dispatch_decision(false, true, true, true, 0, false, false), 5)
  assert_eq(q08_dispatch_decision(false, true, true, true, 1, false, false), 3)
  assert_eq(q08_dispatch_decision(false, true, true, false, 0, true, true), 3)
  assert_eq(q08_dispatch_decision(false, true, false, false, 0, true, false), 4)
  assert_eq(q08_dispatch_decision(false, true, false, false, 0, true, true), 6)
  assert_eq(q08_dispatch_decision(false, true, false, false, 0, false, false), 7)
  // Clearing holds, invalid arming, ruling expiry, merge hold, self-blocking hold
  assert_true(q08_can_clear_hold(120L, 100L, 150L, 200L, true, true, true, false))
  assert_false(q08_can_clear_hold(100L, 100L, 150L, 200L, true, true, true, false))
  assert_false(q08_can_clear_hold(120L, 100L, 150L, 200L, true, true, true, true))
  assert_true(q08_can_clear_invalid_arming(true, true))
  assert_false(q08_can_clear_invalid_arming(true, false))
  assert_true(q08_ruling_unexpired(201L, 200L))
  assert_false(q08_ruling_unexpired(200L, 200L))
  assert_true(q08_can_release_merge_hold(true, false, false, false, false))
  assert_true(q08_can_release_merge_hold(false, true, true, true, true))
  assert_false(q08_can_release_merge_hold(false, true, false, true, true))
  assert_false(q08_hold_repair_viable(1, 0))
  assert_true(q08_hold_repair_viable(1, 1))
}
