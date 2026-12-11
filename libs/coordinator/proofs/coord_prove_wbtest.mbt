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
