///|
/// Executable positive & negative tests for Q08 unified `Cell` projection,
/// exhaustive 5x6 plan<->runtime state map, closure gating across runtime
/// cleanup states, write-lease fencing, and global CRITICAL repair-slot uniqueness.

///|
test "Q08-01/02 cells total typed plan<->runtime state map covers all 5x6 pairs" {
  let plans : Array[PlanCellState] = [Idle, Active, Done, Hung, Killed]
  let runtimes : Array[CellState] = [
    Created,
    Running,
    Submitted,
    Abandoned,
    Sealed,
    Reclaimed,
  ]
  for p in plans {
    let allowed = allowed_runtime_states_for_plan(p)
    assert_true(allowed.length() >= 1)
    for r in runtimes {
      let in_list = allowed.contains(r)
      assert_eq(plan_runtime_pair_allowed(p, r), in_list)
    }
  }
  // Negative controls: disallowed pairings rejected
  assert_false(plan_runtime_pair_allowed(Idle, Running))
  assert_false(plan_runtime_pair_allowed(Idle, Reclaimed))
  assert_false(plan_runtime_pair_allowed(Active, Abandoned))
  assert_false(plan_runtime_pair_allowed(Done, Created))
  assert_false(plan_runtime_pair_allowed(Done, Running))
  assert_false(plan_runtime_pair_allowed(Done, Abandoned))
  assert_false(plan_runtime_pair_allowed(Hung, Submitted))
  assert_false(plan_runtime_pair_allowed(Killed, Created))
  assert_false(plan_runtime_pair_allowed(Killed, Running))
  assert_false(plan_runtime_pair_allowed(Killed, Submitted))
}

///|
test "Q08-01/03/04 CellRegistry projects unified Cell across runtime cleanup without premature Done" {
  let cfg = HubConfig::default("/srv/hub.git", "/srv/cells", "/srv/cells/.trash")
  let reg = CellRegistry::new(cfg, 1000L, "q08-seed")
  let created = match
    reg.create_cell(
      Supervisor,
      "T05",
      "/srv/cells/c-1",
      "base0001",
      60000L,
      false,
    ) {
    Ok(r) => r
    Err(_) => fail("create_cell failed")
  }
  // Idle + Created is valid; Done + Created is rejected
  assert_true(reg.project_unified_cell(created.cell, Idle) is Ok(_))
  assert_true(
    reg.project_unified_cell(
      created.cell,
      Done,
      approved_audit=true,
      replay_matched=true,
    )
    is Err(_),
  )

  // Running -> Submitted -> Sealed -> Reclaimed
  let running = match reg.start_running(Supervisor, created.cell, created.version) {
    Ok(r) => r
    Err(_) => fail("start_running failed")
  }
  assert_true(reg.project_unified_cell(running.cell, Active) is Ok(_))
  assert_true(reg.project_unified_cell(running.cell, Idle) is Err(_))

  let submitted = match
    reg.submit_cell(Supervisor, running.cell, running.version, "cand0001") {
    Ok(r) => r
    Err(_) => fail("submit_cell failed")
  }
  // Even after Submitted, Done is rejected without BOTH audit and replay (Q08-03, Q08-04)
  assert_true(
    reg.project_unified_cell(
      submitted.cell,
      Done,
      approved_audit=false,
      replay_matched=true,
    )
    is Err(_),
  )
  assert_true(
    reg.project_unified_cell(
      submitted.cell,
      Done,
      approved_audit=true,
      replay_matched=false,
    )
    is Err(_),
  )
  // Active + Submitted stays valid while awaiting audit/replay
  assert_true(reg.project_unified_cell(submitted.cell, Active) is Ok(_))
  // Done + Submitted succeeds once BOTH audit and replay match
  assert_true(
    reg.project_unified_cell(
      submitted.cell,
      Done,
      approved_audit=true,
      replay_matched=true,
    )
    is Ok(_),
  )

  // Runtime cleanup to Sealed -> Reclaimed while plan_state stays Active (awaiting audit)
  let _ = reg.advance_clock(70000L)
  let claimed = match
    reg.claim_for_reclaim(
      Collector,
      submitted.cell,
      submitted.version,
      "collector-1",
      "cleanup",
    ) {
    Ok(r) => r
    Err(_) => fail("claim_for_reclaim failed")
  }
  let sealed_rec = match
    reg.seal_cell(
      Collector,
      claimed.cell,
      claimed.version,
      claimed.collector_fence,
      ConfirmedEmpty,
      None,
      "sealed",
    ) {
    Ok(r) => r
    Err(_) => fail("seal_cell failed")
  }
  let reclaimed = match
    reg.mark_reclaimed(
      Collector,
      sealed_rec.cell,
      sealed_rec.version,
      sealed_rec.collector_fence,
      "reclaimed",
    ) {
    Ok(r) => r
    Err(_) => fail("mark_reclaimed failed")
  }
  // Even after Reclaimed, Active is still valid and Done is still refused without audit+replay!
  assert_true(reg.project_unified_cell(reclaimed.cell, Active) is Ok(_))
  assert_true(
    reg.project_unified_cell(
      reclaimed.cell,
      Done,
      approved_audit=false,
      replay_matched=true,
    )
    is Err(_),
  )
  let closed = match
    reg.project_unified_cell(
      reclaimed.cell,
      Done,
      approved_audit=true,
      replay_matched=true,
    ) {
    Ok(u) => u
    Err(_) => fail("expected Done+Reclaimed valid with audit+replay")
  }
  assert_eq(closed.plan_state, Done)
  assert_eq(closed.runtime_state, Reclaimed)
}

///|
test "Q08 write-lease fencing and global CRITICAL single repair-slot uniqueness" {
  // Write-lease fencing
  let fence1 = WriteLeaseFence::new("c-alpha")
  assert_true(fence1.authorize_write(1L) is Ok(_))
  assert_true(fence1.authorize_write(0L) is Err(_))
  let fence2 = fence1.advance()
  assert_eq(fence2.active_fence, 2L)
  // Stale holder presenting fence 1 is permanently fenced
  assert_true(fence2.authorize_write(1L) is Err(_))
  assert_true(fence2.authorize_write(2L) is Ok(_))
  // Revoked lease refuses even matching fence
  let revoked = fence2.revoke()
  assert_true(revoked.authorize_write(revoked.active_fence) is Err(_))

  // Global CRITICAL single repair slot uniqueness (Q08-11)
  assert_true(admit_global_repair_slot(true, 0, true) is Ok(_))
  // Negative controls: 2nd concurrent repair cell or missing ruling Receipt refused
  assert_true(admit_global_repair_slot(true, 1, true) is Err(_))
  assert_true(admit_global_repair_slot(true, 0, false) is Err(_))
  // Non-global path allows normal slot
  assert_true(admit_global_repair_slot(false, 0, false) is Ok(_))
}
