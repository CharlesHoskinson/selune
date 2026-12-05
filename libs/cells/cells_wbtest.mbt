// Agent Worktree Cells — Comprehensive MoonBit Test Suite (incl. Round-1 Audit Hardening)

///|
fn make_test_registry() -> CellRegistry {
  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  CellRegistry::new(cfg, 1_000_000L, "test-seed-2026")
}

///|
test "cell_id_generation_is_unique_and_opaque" {
  let id1 = generate_cell_id("seed", 1L)
  let id2 = generate_cell_id("seed", 2L)
  assert_true(id1 != id2)
  assert_true(id1.length() == 14) // "c-" + 12 hex
  assert_true(id2.length() == 14)
}

///|
test "path_validation_rejects_relative_traversal_symlinks_and_inside_hub" {
  assert_true(validate_cell_path("/lab/cells/c-1234", "/lab/cells", "/lab/hub.git", false) is Ok(_))
  assert_true(validate_cell_path("cells/c-1234", "/lab/cells", "/lab/hub.git", false) is Err(InvalidPath(_)))
  assert_true(validate_cell_path("/lab/cells/../evil", "/lab/cells", "/lab/hub.git", false) is Err(InvalidPath(_)))
  assert_true(validate_cell_path("/lab/cells/c-1234", "/lab/cells", "/lab/hub.git", true) is Err(InvalidPath(_)))
  assert_true(validate_cell_path("/lab/hub.git/c-1234", "/lab/cells", "/lab/hub.git", false) is Err(InvalidPath(_)))
}

///|
test "six_state_lifecycle_cas_collector_fencing_and_positive_observation" {
  let reg = make_test_registry()
  assert_true(reg.create_cell(Agent, "t1", "muninn", "abc123", 1024L, false) is Err(UnauthorizedRole(..)))

  let rec1 = reg.create_cell(Supervisor, "t1", "muninn", "abc123", 1024L, false).unwrap()
  assert_eq(rec1.state, Created)
  assert_eq(rec1.version, 1L)

  // Collector cannot claim or seal a live Created cell
  assert_true(reg.claim_for_reclaim(Collector, rec1.cell, 1L, "col-1", "premature") is Err(InvalidTransition(..)))

  let rec2 = reg.start_running(Supervisor, rec1.cell, 1L).unwrap()
  assert_eq(rec2.state, Running)
  assert_eq(rec2.version, 2L)

  // Stale CAS version fails
  assert_true(reg.renew_lease(Supervisor, rec1.cell, 1L, 2048L) is Err(CasVersionMismatch(..)))

  let _ = reg.advance_clock(60_000L)
  let rec3 = reg.renew_lease(Supervisor, rec1.cell, 2L, 2048L).unwrap()
  assert_eq(rec3.version, 3L)

  // Agent & Collector cannot submit
  assert_true(reg.submit_cell(Agent, rec1.cell, 3L, "deadbeef") is Err(UnauthorizedRole(..)))
  assert_true(reg.submit_cell(Collector, rec1.cell, 3L, "deadbeef") is Err(UnauthorizedRole(..)))

  let rec4 = reg.submit_cell(Supervisor, rec1.cell, 3L, "deadbeef").unwrap()
  assert_eq(rec4.state, Submitted)
  assert_eq(rec4.version, 4L)
  let rec4_again = reg.submit_cell(Supervisor, rec1.cell, 4L, "deadbeef").unwrap()
  assert_eq(rec4_again.version, 4L)

  // Collector MUST claim fence before sealing!
  assert_true(
    reg.seal_cell(Collector, rec1.cell, 4L, 0L, ConfirmedEmpty, None, "unfenced")
    is Err(CollectorFenceMismatch(..)),
  )

  let claimed = reg.claim_for_reclaim(Collector, rec1.cell, 4L, "col-1", "reclaim_submitted").unwrap()
  assert_eq(claimed.collector_fence, 1L)
  assert_eq(claimed.version, 5L)

  // Competing collector with stale version fails CAS!
  assert_true(
    reg.claim_for_reclaim(Collector, rec1.cell, 4L, "col-2", "race")
    is Err(CasVersionMismatch(..)),
  )

  // P1-02: Competing collector EVEN WITH CURRENT VERSION cannot displace active non-expired col-1!
  assert_true(
    reg.claim_for_reclaim(Collector, rec1.cell, 5L, "col-2", "steal_active")
    is Err(CollectorFenceMismatch(..)),
  )
  assert_true(
    reg.claim_for_reclaim(Collector, rec1.cell, 5L, "col-2", "steal_even_with_takeover", takeover=true)
    is Err(CollectorFenceMismatch(..)),
  )

  // Seal fails on Populated AND on ObservationError (P0-12 / F03)!
  assert_true(
    reg.seal_cell(Collector, rec1.cell, 5L, 1L, Populated(2), None, "alive")
    is Err(ProcessesStillAlive(..)),
  )
  assert_true(
    reg.seal_cell(Collector, rec1.cell, 5L, 1L, ObservationError("EACCES"), None, "io_err")
    is Err(ProcessObservationError(..)),
  )

  // Wrong fence fails!
  assert_true(
    reg.seal_cell(Collector, rec1.cell, 5L, 99L, ConfirmedEmpty, None, "wrong_fence")
    is Err(CollectorFenceMismatch(..)),
  )

  // Seal succeeds with positive ConfirmedEmpty + matching fence
  let rec5 = reg.seal_cell(Collector, rec1.cell, 5L, 1L, ConfirmedEmpty, None, "submitted_disposable").unwrap()
  assert_eq(rec5.state, Sealed)
  assert_eq(rec5.version, 6L)

  // Reclaim succeeds with matching fence
  let rec6 = reg.mark_reclaimed(Collector, rec1.cell, 6L, 1L, "quarantined_and_pruned").unwrap()
  assert_eq(rec6.state, Reclaimed)
  assert_eq(rec6.disk_bytes, 0L)
  assert_eq(rec6.version, 7L)
  let rec6_again = reg.mark_reclaimed(Collector, rec1.cell, 7L, 1L, "repeat").unwrap()
  assert_eq(rec6_again.version, 7L)
}

///|
test "lease_expiry_and_collector_claim_fences_late_supervisor" {
  let reg = make_test_registry()
  let r1 = reg.create_cell(Supervisor, "t-hang", "muninn", "base0", 4096L, false).unwrap()
  let r2 = reg.start_running(Supervisor, r1.cell, r1.version).unwrap()

  let _ = reg.advance_clock(600_001L)

  // Collector claims fence atomically on expired running cell!
  let claimed = reg.claim_for_reclaim(Collector, r2.cell, r2.version, "col-1", "expired").unwrap()
  assert_eq(claimed.state, Abandoned)
  assert_eq(claimed.collector_fence, 1L)

  // Late supervisor renewal & submission fail with CAS mismatch or expired/fenced
  assert_true(reg.renew_lease(Supervisor, r2.cell, r2.version, 4096L) is Err(CasVersionMismatch(..)))
  assert_true(reg.submit_cell(Supervisor, r2.cell, claimed.version, "latecommit") is Err(InvalidTransition(..)))

  let r4 = reg.seal_cell(Collector, claimed.cell, claimed.version, claimed.collector_fence, ConfirmedAbsent, Some("refs/salvage/" + claimed.cell), "abandoned_salvage").unwrap()
  assert_eq(r4.state, Sealed)
  assert_eq(r4.salvage_ref, Some("refs/salvage/" + claimed.cell))
  let r5 = reg.mark_reclaimed(Collector, r4.cell, r4.version, r4.collector_fence, "done").unwrap()
  assert_eq(r5.state, Reclaimed)
}

///|
test "reclaim_plan_strict_8_step_order_and_fail_closed_registry" {
  let reg = make_test_registry()
  let r1 = reg.create_cell(Supervisor, "t-crash", "muninn", "base0", 4096L, false).unwrap()
  let r2 = reg.start_running(Supervisor, r1.cell, r1.version).unwrap()
  let _ = reg.advance_clock(700_000L)
  let _ = reg.expire_leases(Collector).unwrap()

  let steps = plan_reclaim(
    reg, Collector, r2.cell, true, true, true, true, true, true, true, "lease_expired",
  ).unwrap()
  assert_eq(steps.length(), 8)
  let mut idx = 0
  while idx < steps.length() {
    assert_eq(steps[idx].step.order_index(), idx + 1)
    assert_true(steps[idx].dry_run)
    idx = idx + 1
  }

  reg.set_healthy(false)
  assert_true(compute_roots(reg, []) is Err(RegistryUnreachable(_)))
  assert_true(
    plan_reclaim(reg, Collector, r2.cell, false, false, true, true, true, false, false, "test")
    is Err(RegistryUnreachable(_)),
  )
}

///|
test "reconciliation_covers_all_7_rows_respects_obs_errors_and_leaves_handmade_untouched" {
  let reg = make_test_registry()
  let live = reg.create_cell(Supervisor, "t-live", "muninn", "base0", 1000L, false).unwrap()
  let live_r = reg.start_running(Supervisor, live.cell, live.version).unwrap()

  // Second running cell whose cgroup observation returns an I/O error -> MUST NOT be marked StaleRunningLease!
  let ioerr = reg.create_cell(Supervisor, "t-ioerr", "muninn", "base0", 1000L, false).unwrap()
  let ioerr_r = reg.start_running(Supervisor, ioerr.cell, ioerr.version).unwrap()

  let dead = reg.create_cell(Supervisor, "t-dead", "muninn", "base0", 1000L, false).unwrap()
  let _ = reg.mark_abandoned(Supervisor, dead.cell, dead.version, "crashed").unwrap()

  let inv : HostInventory = {
    worktrees: [
      { path: dead.path, cell_id: Some(dead.cell), has_cell_marker: true, locked: true, dir_exists: true, metadata_exists: true },
      { path: "/lab/my-manual-wt", cell_id: None, has_cell_marker: false, locked: false, dir_exists: true, metadata_exists: true },
      { path: "/lab/cells/c-missing-dir", cell_id: Some("c-missing-dir"), has_cell_marker: true, locked: false, dir_exists: false, metadata_exists: true },
    ],
    cell_dirs_without_metadata: ["/lab/cells/c-stray-dir"],
    cgroups: [
      { cell_id: "c-orphan-cg", observation: Populated(1) },
      { cell_id: ioerr_r.cell, observation: ObservationError("EIO reading cgroup.procs") },
    ],
    candidate_refs: [{ cell_id: "c-old-cand", ref_name: "refs/candidates/c-old-cand", in_queue: false, age_ms: 400_000L }],
    quarantined_dirs: [],
  }

  let findings = reconcile(reg, Collector, inv, false).unwrap()
  assert_eq(findings.length(), 7)

  let mut saw_r1 = false
  let mut saw_r2_safe = false
  let mut saw_r3 = false
  let mut saw_r4 = false
  let mut saw_r5 = false
  let mut saw_r6 = false
  let mut saw_r7 = false
  let mut i = 0
  while i < findings.length() {
    let f = findings[i]
    match f.kind {
      OrphanWorktreeMarked => saw_r1 = true
      UnmanagedWorktreeUntouched => {
        assert_eq(f.destructive, false)
        assert_eq(f.recommended_action, "leave_alone_and_report")
        saw_r2_safe = true
      }
      OrphanCellDir => saw_r3 = true
      OrphanWorktreeMeta => saw_r4 = true
      OrphanCgroup => saw_r5 = true
      OrphanCandidateRef => saw_r6 = true
      StaleRunningLease => {
        assert_eq(f.target, live_r.cell) // ioerr_r MUST NOT appear here!
        saw_r7 = true
      }
    }
    i = i + 1
  }
  assert_true(saw_r1 && saw_r2_safe && saw_r3 && saw_r4 && saw_r5 && saw_r6 && saw_r7)
}

///|
test "admission_control_and_eviction_order_never_evict_running" {
  let cfg : HubConfig = {
    ..HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash"),
    high_water_bytes: 1000L,
    max_cells: 10,
  }
  let reg = CellRegistry::new(cfg, 1000L, "evict-seed")

  let run_c = reg.create_cell(Supervisor, "t-run", "muninn", "b0", 300L, false).unwrap()
  let _ = reg.start_running(Supervisor, run_c.cell, run_c.version).unwrap()

  let ab_old = reg.create_cell(Supervisor, "t-ab-old", "muninn", "b0", 200L, false).unwrap()
  let _ = reg.mark_abandoned(Supervisor, ab_old.cell, ab_old.version, "dead").unwrap()

  let _ = reg.advance_clock(1000L)
  let ab_hold = reg.create_cell(Supervisor, "t-ab-hold", "muninn", "b0", 200L, false).unwrap()
  let ab_hold2 = reg.mark_abandoned(Supervisor, ab_hold.cell, ab_hold.version, "debug").unwrap()
  let _ = reg.set_debug_hold(Collector, ab_hold2.cell, ab_hold2.version, 60_000L).unwrap()

  let _ = reg.advance_clock(1000L)
  let sealed_c = reg.create_cell(Supervisor, "t-sealed", "muninn", "b0", 200L, false).unwrap()
  let sealed_c2 = reg.mark_abandoned(Supervisor, sealed_c.cell, sealed_c.version, "done").unwrap()
  let sealed_cl = reg.claim_for_reclaim(Collector, sealed_c2.cell, sealed_c2.version, "col-1", "seal").unwrap()
  let _ = reg.seal_cell(Collector, sealed_cl.cell, sealed_cl.version, sealed_cl.collector_fence, ConfirmedEmpty, None, "sealed").unwrap()

  assert_true(reg.create_cell(Supervisor, "t-over", "muninn", "b0", 200L, false) is Err(AdmissionRejected(..)))

  let evictions = plan_eviction(
    reg,
    [{ name: "q-trash-1", disk_bytes: 200L, age_ms: 500L }],
    1600L,
  ).unwrap()
  assert_eq(evictions.length(), 4)
  assert_eq(evictions[0].tier, QuarantinedDir)
  assert_eq(evictions[1].tier, SealedCell)
  assert_eq(evictions[2].tier, AbandonedCell)
  assert_eq(evictions[3].tier, DebugHold)

  let mut i = 0
  while i < evictions.length() {
    assert_true(evictions[i].target != run_c.cell)
    i = i + 1
  }
}

///|
test "convergence_mandatory_sandbox_receipt_exclusive_slot_bisection_and_cas" {
  assert_eq(evaluate_ref_transaction(Agent, "refs/heads/main"), Veto("role=agent cannot modify refs/heads/main"))
  assert_eq(evaluate_ref_transaction(Queue, "refs/heads/main"), Allow)

  let q = ConvergenceQueue::new("head0", 2, "/lab/val")
  let s1 = q.acquire_validation_slot("worker-1", 1000L, 60_000L, "tree1").unwrap()
  let s2 = q.acquire_validation_slot("worker-2", 1000L, 60_000L, "tree2").unwrap()
  assert_true(q.acquire_validation_slot("worker-3", 1000L, 60_000L, "tree3") is None)
  // Wrong lease token cannot release slot!
  assert_eq(q.release_validation_slot(s1.slot_id, "wrong-token"), false)
  assert_eq(q.release_validation_slot(s1.slot_id, s1.lease_token.unwrap()), true)
  let s1_fresh = q.invalidate_validation_slot(s1.slot_id).unwrap()
  assert_eq(s1_fresh.generation, 2)
  assert_true(q.acquire_validation_slot("worker-3", 1000L, 60_000L, "tree3") is Some(_))
  let _ = q.release_validation_slot(s2.slot_id, s2.lease_token.unwrap())

  // Unsandboxed receipt MUST be refused!
  let bad_unsandboxed : ValidationReceipt = {
    commit_oid: "new1", tree_oid: "t1", member_cells: ["c1"],
    sandboxed: false, passed: true, slot_id: "val-slot-0", lease_token: "vlease-1",
  }
  assert_true(q.cas_land(Queue, "head0", "new1", "t1", bad_unsandboxed) is Err(ValidationRequired(_)))

  // Tree mismatch MUST be refused!
  let good_rcpt : ValidationReceipt = {
    commit_oid: "new1", tree_oid: "t1", member_cells: ["c1"],
    sandboxed: true, passed: true, slot_id: "val-slot-0", lease_token: "vlease-1",
  }
  assert_true(q.cas_land(Queue, "head0", "new1", "t-DIFFERENT", good_rcpt) is Err(TreeMismatch(..)))

  // Stale CAS head MUST be refused!
  assert_true(q.cas_land(Queue, "wrong-head", "new1", "t1", good_rcpt) is Err(StaleHeadCas(..)))

  // Batch bisection with mandatory sandboxed receipts
  let batch : Array[QueuedCandidate] = [
    { cell_id: "c1", candidate_ref: "refs/candidates/c1", commit_oid: "o1", base_oid: "head0", enqueued_ms: 1L },
    { cell_id: "c2", candidate_ref: "refs/candidates/c2", commit_oid: "o2", base_oid: "head0", enqueued_ms: 2L },
    { cell_id: "c3", candidate_ref: "refs/candidates/c3", commit_oid: "o3", base_oid: "head0", enqueued_ms: 3L },
    { cell_id: "c4", candidate_ref: "refs/candidates/c4", commit_oid: "o4", base_oid: "head0", enqueued_ms: 4L },
  ]
  let res = q.converge_batch(
    Queue,
    batch,
    fn(head, c) {
      if c.cell_id == "c3" {
        TextualConflict(files=["lib.mbt"])
      } else {
        CleanTree(tree_oid=head + "+" + c.cell_id)
      }
    },
    fn(tree, _parent, ids) { "commit(" + tree + ":" + ids.length().to_string() + ")" },
    fn(tree, ids) {
      let mut has_c2 = false
      let mut i = 0
      while i < ids.length() {
        if ids[i] == "c2" { has_c2 = true }
        i = i + 1
      }
      if has_c2 {
        ValidationFailed(diagnostic="type mismatch in c2")
      } else {
        ValidationPassed(receipt={
          commit_oid: "c", tree_oid: tree, member_cells: ids,
          sandboxed: true, passed: true, slot_id: "val-slot-0", lease_token: "vlease-1",
        })
      }
    },
  ).unwrap()
  assert_eq(res.landed, ["c1", "c4"])
  assert_eq(res.textual_conflicts, ["c3"])
  assert_eq(res.validation_rejected, ["c2"])
}

///|
test "command_builders_enforce_private_object_dir_and_ro_hub_objects" {
  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let sb_args = build_sandbox_exec_args(
    cfg,
    SandboxPolicy::default(),
    "c-abc",
    "/lab/cells/c-abc",
    ["git", "status"],
  )
  assert_true(sb_args.contains("GIT_OBJECT_DIRECTORY"))
  assert_true(sb_args.contains("/lab/cells/c-abc/.cell_objects"))
  assert_true(sb_args.contains("GIT_ALTERNATE_OBJECT_DIRECTORIES"))
  // Verify hub.git/objects is NOT writable-bound via --bind!
  let mut i = 0
  while i + 1 < sb_args.length() {
    if sb_args[i] == "--bind" {
      assert_true(sb_args[i + 1] != "/lab/hub.git/objects")
    }
    i = i + 1
  }
}

///|
test "p1_02_collector_lease_expiry_and_explicit_monotonic_takeover" {
  let reg = make_test_registry()
  let r1 = reg.create_cell(Supervisor, "t-own", "muninn", "base0", 1024L, false).unwrap()
  let r2 = reg.start_running(Supervisor, r1.cell, r1.version).unwrap()
  let _ = reg.advance_clock(700_000L)

  // Collector A claims exclusive ownership with 60s collector lease
  let ca = reg.claim_for_reclaim(Collector, r2.cell, r2.version, "col-A", "expired", collector_lease_ms=60_000L).unwrap()
  assert_eq(ca.collector_owner, Some("col-A"))
  assert_eq(ca.collector_fence, 1L)

  // While active, Collector B CANNOT take over even with current version and takeover=true
  assert_true(
    reg.claim_for_reclaim(Collector, ca.cell, ca.version, "col-B", "steal", takeover=true)
    is Err(CollectorFenceMismatch(..)),
  )

  // Advance clock past collector A's collector lease
  let _ = reg.advance_clock(60_001L)

  // Still refused without explicit takeover=true!
  assert_true(
    reg.claim_for_reclaim(Collector, ca.cell, ca.version, "col-B", "implicit_steal")
    is Err(CollectorFenceMismatch(..)),
  )

  // Explicit takeover=true after expiry succeeds monotonically (fence 1 -> 2)
  let cb = reg.claim_for_reclaim(Collector, ca.cell, ca.version, "col-B", "explicit_takeover", takeover=true).unwrap()
  assert_eq(cb.collector_owner, Some("col-B"))
  assert_eq(cb.collector_fence, 2L)

  // Stale Collector A with old fence 1 is now rejected!
  assert_true(
    reg.seal_cell(Collector, cb.cell, cb.version, 1L, ConfirmedEmpty, None, "stale_A")
    is Err(CollectorFenceMismatch(..)),
  )
}

///|
test "opus_01b_w7_3_starting_cell_grace_and_obs_error_never_abandoned" {
  let reg = make_test_registry()
  // Starting cell kept in Created before cgroup observed is NEVER marked StaleRunningLease
  let c_created = reg.create_cell(Supervisor, "t-starting-created", "host", "base0", 1024L, false).unwrap()
  // Running cell with cgroup_observed=false inside startup_grace_ms (3000ms) is protected on ConfirmedAbsent
  let c_starting = reg.create_cell(Supervisor, "t-starting-grace", "host", "base0", 1024L, false).unwrap()
  let c_starting_r = reg.start_running(Supervisor, c_starting.cell, c_starting.version, cgroup_observed=false).unwrap()

  let inv : HostInventory = {
    worktrees: [],
    cell_dirs_without_metadata: [],
    cgroups: [
      { cell_id: c_created.cell, observation: ConfirmedAbsent },
      { cell_id: c_starting_r.cell, observation: ConfirmedAbsent },
    ],
    candidate_refs: [],
    quarantined_dirs: [],
  }
  let findings_in_grace = reconcile(reg, Collector, inv, false).unwrap()
  assert_eq(findings_in_grace.length(), 0)

  // ObservationError ALWAYS fails closed even after grace window elapses
  let _ = reg.advance_clock(4_000L)
  let inv_err : HostInventory = {
    worktrees: [],
    cell_dirs_without_metadata: [],
    cgroups: [{ cell_id: c_starting_r.cell, observation: ObservationError("EACCES") }],
    candidate_refs: [],
    quarantined_dirs: [],
  }
  assert_eq(reconcile(reg, Collector, inv_err, false).unwrap().length(), 0)

  // After startup_grace_ms elapses AND cgroup is ConfirmedAbsent -> StaleRunningLease fires for c_starting_r (NOT c_created!)
  let findings_after = reconcile(reg, Collector, inv, false).unwrap()
  assert_eq(findings_after.length(), 1)
  assert_eq(findings_after[0].kind, StaleRunningLease)
  assert_eq(findings_after[0].target, c_starting_r.cell)
}

///|
test "opus_01b_w9_6_row3_never_quarantines_registered_non_reclaimed_cell" {
  let reg = make_test_registry()
  let c_new = reg.create_cell(Supervisor, "t-concurrent", "host", "base0", 1024L, false).unwrap()
  let inv : HostInventory = {
    worktrees: [],
    cell_dirs_without_metadata: [c_new.path, "/lab/cells/c-true-orphan"],
    cgroups: [],
    candidate_refs: [],
    quarantined_dirs: [],
  }
  let findings = reconcile(reg, Collector, inv, false).unwrap()
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].kind, OrphanCellDir)
  assert_eq(findings[0].target, "/lab/cells/c-true-orphan")
}

///|
test "opus_01b_w9_4_w7_2_w9_2_and_dogfood_170_reclaim_duration" {
  let reg = make_test_registry()
  let c1 = reg.create_cell(Supervisor, "t-live-guard", "host", "base0", 1024L, false).unwrap()
  // W9.2: prune_now MUST refuse while any cell is Created or Running
  assert_true(can_run_prune_now(reg) is Err(LiveCellsActive(_)))
  let c1_run = reg.start_running(Supervisor, c1.cell, c1.version).unwrap()
  assert_true(can_run_prune_now(reg) is Err(LiveCellsActive(_)))

  // Advance well past lease expiry (e.g. 10 hours) to test Dogfood #170 duration!
  let _ = reg.advance_clock(36_000_000L)
  let c1_cl = reg.claim_for_reclaim(Collector, c1_run.cell, c1_run.version, "col-crashed", "expired", collector_lease_ms=5_000L).unwrap()
  // W9.2: now cell is Abandoned -> prune_now allowed!
  assert_true(can_run_prune_now(reg) is Ok(_))

  // W9.4: While col-crashed lease is live, col-new sees owned_by_active_other=true, needs_takeover=false
  assert_true(is_owned_by_active_other_collector(c1_cl, "col-new", reg.clock_ms()))
  assert_false(needs_collector_takeover(c1_cl, "col-new", reg.clock_ms()))

  // Expire col-crashed's collector lease -> col-new sees needs_takeover=true and advances fence 1 -> 2
  let _ = reg.advance_clock(6_000L)
  assert_false(is_owned_by_active_other_collector(c1_cl, "col-new", reg.clock_ms()))
  assert_true(needs_collector_takeover(c1_cl, "col-new", reg.clock_ms()))
  let c1_tk = reg.claim_for_reclaim(Collector, c1_cl.cell, c1_cl.version, "col-new", "takeover", takeover=true).unwrap()
  assert_eq(c1_tk.collector_fence, 2L)

  // W7.2: Sealing with recovered salvage ref sets BOTH salvage_ref and salvage_expires_ms!
  let _ = reg.advance_clock(250L)
  let c1_sealed = reg.seal_cell(
    Collector, c1_tk.cell, c1_tk.version, c1_tk.collector_fence, ConfirmedEmpty,
    Some("refs/salvage/" + c1_tk.cell), "recovered_after_crash",
  ).unwrap()
  assert_eq(c1_sealed.salvage_ref, Some("refs/salvage/" + c1_tk.cell))
  assert_true(c1_sealed.salvage_expires_ms is Some(_))

  // Dogfood #170: Reclaim latency is actual GC duration (reclaimed_ms - reclaim_started_ms), NOT epoch-scale lease age!
  let _ = reg.advance_clock(150L)
  let c1_rec = reg.mark_reclaimed(Collector, c1_sealed.cell, c1_sealed.version, c1_sealed.collector_fence, "done").unwrap()
  assert_eq(c1_rec.state, Reclaimed)
  assert_eq(reg.reclaim_latencies_ms.length(), 1)
  // reclaim_started_ms was set at first claim (t0), took 6000 + 250 + 150 = 6400ms (<< 36_000_000ms lease age!)
  assert_eq(reg.reclaim_latencies_ms[0], 6_400L)
}

///|
test "gap24_compute_roots_protects_live_held_waiting_and_main_history" {
  let reg = make_test_registry()
  let live = reg.create_cell(Supervisor, "t-live", "box-a", "base0", 100L, false).unwrap()
  let held = reg.create_cell(Supervisor, "t-held", "box-a", "base0", 100L, false).unwrap()
  let held_ab = reg.mark_abandoned(Supervisor, held.cell, held.version, "hold-me").unwrap()
  let _ = reg.set_debug_hold(Collector, held_ab.cell, held_ab.version, 60_000L).unwrap()

  let wait_sub = reg.create_cell(Supervisor, "t-wait", "box-a", "base0", 100L, false).unwrap()
  let wait_run = reg.start_running(Supervisor, wait_sub.cell, wait_sub.version).unwrap()
  let wait_done = reg.submit_cell(Supervisor, wait_run.cell, wait_run.version, "oid-wait").unwrap()

  let expired = reg.create_cell(Supervisor, "t-exp", "box-a", "base0", 100L, false).unwrap()
  let _ = reg.mark_abandoned(Supervisor, expired.cell, expired.version, "done").unwrap()

  let roots = compute_roots(reg, [wait_done.cell], main_history_roots=["refs/heads/main", "base0"]).unwrap()
  assert_true(roots.is_cell_protected(live.cell))
  assert_true(roots.is_cell_protected(held.cell))
  assert_true(roots.is_cell_protected(wait_done.cell))
  assert_false(roots.is_cell_protected(expired.cell))
  assert_true(roots.is_ref_protected("refs/heads/main"))
  assert_true(roots.is_ref_protected("refs/candidates/" + wait_done.cell))
  assert_false(roots.is_ref_protected("refs/candidates/" + expired.cell))

  let inv : HostInventory = {
    worktrees: [
      { path: live.path, cell_id: Some(live.cell), has_cell_marker: true, locked: true, dir_exists: true, metadata_exists: true },
      { path: held.path, cell_id: Some(held.cell), has_cell_marker: true, locked: true, dir_exists: true, metadata_exists: true },
      { path: wait_done.path, cell_id: Some(wait_done.cell), has_cell_marker: true, locked: true, dir_exists: true, metadata_exists: true },
      { path: expired.path, cell_id: Some(expired.cell), has_cell_marker: true, locked: true, dir_exists: true, metadata_exists: true },
    ],
    cell_dirs_without_metadata: [],
    cgroups: [],
    candidate_refs: [
      { cell_id: wait_done.cell, ref_name: "refs/candidates/" + wait_done.cell, in_queue: true, age_ms: 999_999L },
    ],
    quarantined_dirs: [],
  }
  let findings = reconcile(reg, Collector, inv, false).unwrap()
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].kind, OrphanWorktreeMarked)
  assert_eq(findings[0].target, expired.cell)
}

///|
test "gap25_sandbox_builders_use_unshare_all_rlimits_and_hermetic_audit" {
  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let cell_argv = build_sandbox_exec_args(
    cfg,
    SandboxPolicy::default(),
    "c-sb1",
    "/lab/cells/c-sb1",
    ["git", "status"],
    use_userns=true,
  )
  assert_true(cell_argv.contains("--unshare-all"))
  assert_true(cell_argv.contains("--unshare-net"))
  assert_true(cell_argv.contains("--die-with-parent"))
  assert_true(cell_argv.contains("--remount-ro"))
  assert_true(cell_argv.contains("/usr/bin/prlimit"))
  assert_true(cell_argv.contains("--ro-bind-try"))
  assert_true(cell_argv.contains("/lib64"))
  assert_true(cell_argv.contains("--core=0:0"))
  assert_true(verify_sandbox_argv_hermetic(cell_argv) is Ok(_))

  let val_argv = build_validation_sandbox_args(
    "/lab/hub.git",
    "/lab/validation/slot-0",
    "val-test-0",
    ["moon", "check"],
    use_userns=true,
  )
  assert_true(val_argv.contains("--unshare-all"))
  assert_true(val_argv.contains("/usr/bin/prlimit"))
  assert_true(val_argv.contains("--ro-bind-try"))
  assert_true(val_argv.contains("/lib64"))
  assert_true(verify_sandbox_argv_hermetic(val_argv) is Ok(_))

  // Non-cgroup path enforces RLIMIT_AS via prlimit as well
  let nocg_argv = build_sandbox_exec_args(
    cfg,
    SandboxPolicy::default(),
    "c-sb2",
    "/lab/cells/c-sb2",
    ["true"],
    use_cgroup=false,
  )
  assert_true(nocg_argv.contains("--as=4294967296:4294967296"))
  assert_true(verify_sandbox_argv_hermetic(nocg_argv) is Ok(_))

  // Hermetic audit rejects missing --unshare-all and forbidden credential mounts
  assert_true(verify_sandbox_argv_hermetic(["bwrap", "--unshare-net", "--clearenv"]) is Err(InvalidPath(_)))
  let bad_mount = ["bwrap", "--unshare-all", "--unshare-net", "--die-with-parent", "--clearenv", "--remount-ro", "/", "--ro-bind", "/home/u/.ssh", "/ssh", "--setenv", "LC_ALL", "C", "--setenv", "TZ", "UTC"]
  assert_true(verify_sandbox_argv_hermetic(bad_mount) is Err(InvalidPath(_)))
  let bad_try_mount = ["bwrap", "--unshare-all", "--unshare-net", "--die-with-parent", "--clearenv", "--remount-ro", "/", "--ro-bind-try", "/home/u/.ssh", "/ssh", "--setenv", "LC_ALL", "C", "--setenv", "TZ", "UTC"]
  assert_true(verify_sandbox_argv_hermetic(bad_try_mount) is Err(InvalidPath(_)))
}

///|
test "gap_n4_l5_sandbox_policy_defaults_and_hide_held_out_tests" {
  let def_pol = SandboxPolicy::default()
  assert_eq(def_pol.memory_max_mb, 4096)
  assert_eq(def_pol.memory_swap_max_mb, 512)
  assert_eq(def_pol.tasks_max, 256)
  assert_eq(def_pol.cpu_quota_pct, 200)
  assert_true(def_pol.hide_held_out_tests)

  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let cell_path = "/lab/cells/c-l5"
  let argv = build_sandbox_exec_args(cfg, def_pol, "c-l5", cell_path, ["ls", "held_out_tests"])
  assert_true(argv.contains("MemoryMax=4096M"))
  assert_true(argv.contains("MemorySwapMax=512M"))
  assert_true(argv.contains("TasksMax=256"))
  assert_true(argv.contains("CPUQuota=200%"))

  // Verify --tmpfs <cell_path>/held_out_tests appears AFTER --bind <cell_path> <cell_path>
  let mut bind_idx = -1
  let mut tmpfs_ho_idx = -1
  let mut i = 0
  while i + 1 < argv.length() {
    if argv[i] == "--bind" && argv[i + 1] == cell_path {
      bind_idx = i
    }
    if argv[i] == "--tmpfs" && argv[i + 1] == cell_path + "/held_out_tests" {
      tmpfs_ho_idx = i
    }
    i = i + 1
  }
  assert_true(bind_idx >= 0)
  assert_true(tmpfs_ho_idx > bind_idx)
  assert_true(verify_sandbox_argv_hermetic(argv) is Ok(_))

  // When hide_held_out_tests is false (e.g. directory absent), no tmpfs overlay is added
  let no_ho_argv = build_sandbox_exec_args(
    cfg,
    { ..def_pol, hide_held_out_tests: false },
    "c-l5",
    cell_path,
    ["true"],
  )
  assert_true(!no_ho_argv.contains(cell_path + "/held_out_tests"))

  // Validation sandbox NEVER hides held_out_tests so validator can execute held-out tests
  let val_argv = build_validation_sandbox_args(
    "/lab/hub.git",
    "/lab/validation/slot-0",
    "val-l5-0",
    ["ls", "held_out_tests"],
    policy=def_pol,
  )
  assert_true(!val_argv.contains("/lab/validation/slot-0/held_out_tests"))
  assert_true(verify_sandbox_argv_hermetic(val_argv) is Ok(_))
}

///|
test "dogfood_sandbox_moon_home_ro_bind_and_path_prepend" {
  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let pol : SandboxPolicy = {
    ..SandboxPolicy::default(),
    moon_home: Some("/home/tester/.moon/"),
  }
  let cell_argv = build_sandbox_exec_args(cfg, pol, "c-mh", "/lab/cells/c-mh", ["moon", "test"])
  assert_true(cell_argv.contains("/home/tester/.moon"))
  assert_true(cell_argv.contains("MOON_HOME"))
  assert_true(cell_argv.contains("/home/tester/.moon/bin:/usr/bin:/bin"))
  assert_true(verify_sandbox_argv_hermetic(cell_argv) is Ok(_))

  let val_argv = build_validation_sandbox_args(
    "/lab/hub.git",
    "/lab/validation/slot-0",
    "val-mh-0",
    ["moon", "test"],
    policy=pol,
  )
  assert_true(val_argv.contains("/home/tester/.moon"))
  assert_true(val_argv.contains("MOON_HOME"))
  assert_true(val_argv.contains("/home/tester/.moon/bin:/usr/bin:/bin"))
  assert_true(verify_sandbox_argv_hermetic(val_argv) is Ok(_))

  // Empty moon_home string degrades cleanly to /usr/bin:/bin without broken --ro-bind
  let empty_pol : SandboxPolicy = { ..SandboxPolicy::default(), moon_home: Some("") }
  let empty_argv = build_sandbox_exec_args(cfg, empty_pol, "c-mh2", "/lab/cells/c-mh2", ["true"])
  assert_true(!empty_argv.contains("MOON_HOME"))
  assert_true(empty_argv.contains("/usr/bin:/bin"))
  assert_true(verify_sandbox_argv_hermetic(empty_argv) is Ok(_))
}

///|
test "cp1_validation_policy_timeout_and_tasks_max_bounds_and_argv" {
  let def_vp = ValidationPolicy::default()
  assert_eq(def_vp.timeout_ms, 120_000)
  assert_eq(def_vp.tasks_max, 256)

  // Strict positive integer bounds for --timeout-ms [1000, 1800000]
  assert_eq(parse_timeout_ms("1000"), Ok(1_000))
  assert_eq(parse_timeout_ms("120000"), Ok(120_000))
  assert_eq(parse_timeout_ms("1800000"), Ok(1_800_000))
  assert_true(parse_timeout_ms("") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("0") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("-1000") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("999") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("1800001") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("abc") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("120000ms") is Err(UsageError(_)))
  assert_true(parse_timeout_ms(" 120000 ") is Err(UsageError(_)))
  assert_true(parse_timeout_ms("99999999999999999999") is Err(UsageError(_)))

  // Strict positive integer bounds for --tasks-max [64, 2048]
  assert_eq(parse_tasks_max("64"), Ok(64))
  assert_eq(parse_tasks_max("256"), Ok(256))
  assert_eq(parse_tasks_max("512"), Ok(512))
  assert_eq(parse_tasks_max("2048"), Ok(2048))
  assert_true(parse_tasks_max("") is Err(UsageError(_)))
  assert_true(parse_tasks_max("0") is Err(UsageError(_)))
  assert_true(parse_tasks_max("-64") is Err(UsageError(_)))
  assert_true(parse_tasks_max("63") is Err(UsageError(_)))
  assert_true(parse_tasks_max("2049") is Err(UsageError(_)))
  assert_true(parse_tasks_max("xyz") is Err(UsageError(_)))
  assert_true(parse_tasks_max("256.0") is Err(UsageError(_)))
  assert_true(parse_tasks_max("99999999999999999999") is Err(UsageError(_)))

  // ValidationPolicy::new enforces both bounds and plumbs TasksMax=<N> into systemd-run argv
  assert_true(ValidationPolicy::new(timeout_ms=999) is Err(UsageError(_)))
  assert_true(ValidationPolicy::new(timeout_ms=1_800_001) is Err(UsageError(_)))
  assert_true(ValidationPolicy::new(tasks_max=63) is Err(UsageError(_)))
  assert_true(ValidationPolicy::new(tasks_max=2049) is Err(UsageError(_)))

  let vp = ValidationPolicy::new(timeout_ms=300_000, tasks_max=1024).unwrap()
  let sb = vp.apply_to_sandbox()
  assert_eq(sb.tasks_max, 1024)

  let val_argv = build_validation_sandbox_args(
    "/lab/hub.git",
    "/lab/validation/slot-0",
    "val-cp1-0",
    ["moon", "test"],
    policy=sb,
  )
  assert_true(val_argv.contains("TasksMax=1024"))
  assert_true(verify_sandbox_argv_hermetic(val_argv) is Ok(_))

  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let cell_argv = build_sandbox_exec_args(cfg, sb, "c-cp1", "/lab/cells/c-cp1", ["true"])
  assert_true(cell_argv.contains("TasksMax=1024"))
  assert_true(verify_sandbox_argv_hermetic(cell_argv) is Ok(_))
}

///|
test "cp1_resubmit_cas_args_idempotency_and_fail_closed_transitions" {
  // Initial publish creates ref only when absent (empty expected_old_oid)
  assert_eq(
    build_publish_candidate_args("/lab/hub.git", "c-1", "oid-v1"),
    ["git", "-C", "/lab/hub.git", "update-ref", "refs/candidates/c-1", "oid-v1", ""],
  )
  // Re-submit publish uses atomic git CAS with expected_old_oid (never force-overwrites!)
  assert_eq(
    build_publish_candidate_args("/lab/hub.git", "c-1", "oid-v2", expected_old_oid="oid-v1"),
    ["git", "-C", "/lab/hub.git", "update-ref", "refs/candidates/c-1", "oid-v2", "oid-v1"],
  )

  let reg = make_test_registry()
  let r1 = reg.create_cell(Supervisor, "t-resub", "muninn", "base0", 1024L, false).unwrap()
  // Created cannot jump straight to submit_cell
  assert_true(reg.submit_cell(Supervisor, r1.cell, r1.version, "oid-v1") is Err(InvalidTransition(..)))

  let r2 = reg.start_running(Supervisor, r1.cell, r1.version).unwrap()
  let r3 = reg.submit_cell(Supervisor, r2.cell, r2.version, "oid-v1").unwrap()
  assert_eq(r3.state, Submitted)
  assert_eq(r3.candidate, Some("oid-v1"))
  assert_eq(r3.version, 3L)

  // Double-submit on unchanged OID is idempotent (same version & candidate)
  let r3_idem = reg.submit_cell(Supervisor, r3.cell, r3.version, "oid-v1").unwrap()
  assert_eq(r3_idem.version, 3L)
  assert_eq(r3_idem.candidate, Some("oid-v1"))

  // Advancing clock (lease still valid) and re-submitting a new OID atomically advances candidate & version
  let _ = reg.advance_clock(10_000L)
  let r4 = reg.submit_cell(Supervisor, r3.cell, r3.version, "oid-v2").unwrap()
  assert_eq(r4.state, Submitted)
  assert_eq(r4.candidate, Some("oid-v2"))
  assert_eq(r4.version, 4L)
  assert_eq(r4.updated_ms, reg.clock_ms())

  // Stale CAS version on re-submit fails closed
  assert_true(reg.submit_cell(Supervisor, r4.cell, r3.version, "oid-v3") is Err(CasVersionMismatch(..)))

  // Expired lease on a Submitted cell fails closed for BOTH new and unchanged OIDs
  let _ = reg.advance_clock(600_000L)
  assert_true(reg.submit_cell(Supervisor, r4.cell, r4.version, "oid-v3") is Err(LeaseExpired(..)))
  assert_true(reg.submit_cell(Supervisor, r4.cell, r4.version, "oid-v2") is Err(LeaseExpired(..)))

  // Collector-fenced -> Sealed -> Reclaimed all fail closed
  let claimed = reg.claim_for_reclaim(Collector, r4.cell, r4.version, "col-1", "reclaim").unwrap()
  assert_true(reg.submit_cell(Supervisor, claimed.cell, claimed.version, "oid-v3") is Err(CollectorFenceMismatch(..)))
  let sealed_rec = reg.seal_cell(Collector, claimed.cell, claimed.version, claimed.collector_fence, ConfirmedEmpty, None, "seal").unwrap()
  assert_true(reg.submit_cell(Supervisor, sealed_rec.cell, sealed_rec.version, "oid-v3") is Err(InvalidTransition(..)))
  let reclaimed = reg.mark_reclaimed(Collector, sealed_rec.cell, sealed_rec.version, sealed_rec.collector_fence, "done").unwrap()
  assert_true(reg.submit_cell(Supervisor, reclaimed.cell, reclaimed.version, "oid-v3") is Err(InvalidTransition(..)))
}

///|
test "systemd_scope_rejects_inline_specifiers_and_heredocs" {
  // Reject raw inline ${var} traps on direct systemd-run command strings & argv
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -p MemoryMax=16G -- bash -lc 'rm -rf \"${TMP:?}\"'",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -- bash -lc 'echo ${CELL_ID}'",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_argv([
      "systemd-run", "--user", "--scope", "--", "bash", "-lc", "echo ${VAR}",
    ]) is Err(UnsafeSystemdArg(..)),
  )

  // Reject systemd % specifier traps (%u, %h, %t, %%, date +%s)
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -- bash -lc 'echo %u'",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -- bash -lc 'date +%s'",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_argv([
      "systemd-run", "--user", "--scope", "--", "bash", "/tmp/%h/run.sh",
    ]) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_argv([
      "systemd-run", "--user", "--scope", "-p", "Description=%n", "--", "bash", "/mnt/ai-scratch/run.sh",
    ]) is Err(UnsafeSystemdArg(..)),
  )

  // Reject heredoc stdin to bash -s (hangs under systemd-run --scope) and multiline strings
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -- bash -s <<'EOF'",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -- bash\necho hi",
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(validate_direct_systemd_run_command("   ") is Err(UnsafeSystemdArg(..)))
  assert_true(validate_direct_systemd_run_argv([]) is Err(UnsafeSystemdArg(..)))

  // Accept clean materialized .sh invocation including valid CPUQuota=<N>%
  assert_true(
    validate_direct_systemd_run_command(
      "systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -p CPUQuota=400% -- bash /mnt/ai-scratch/cell-10/run.sh",
    ) is Ok(_),
  )
  assert_true(
    validate_direct_systemd_run_argv([
      "systemd-run",
      "--user",
      "--scope",
      "-p",
      "MemoryMax=16G",
      "-p",
      "MemorySwapMax=2G",
      "-p",
      "CPUQuota=400%",
      "--",
      "bash",
      "/mnt/ai-scratch/cell-10/run.sh",
    ]) is Ok(_),
  )
}

///|
test "systemd_scope_materializes_clean_sh_script_and_argv" {
  // Limit validation boundaries
  assert_true(SystemdScopeLimits::default().validate() is Ok(_))
  assert_true(SystemdScopeLimits::git_job().validate() is Ok(_))
  assert_true(
    ({ memory_max_mb: 32, memory_swap_max_mb: 0, tasks_max: None, cpu_quota_pct: None } : SystemdScopeLimits).validate()
      is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    ({ memory_max_mb: 200_000, memory_swap_max_mb: 0, tasks_max: None, cpu_quota_pct: None } : SystemdScopeLimits).validate()
      is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    ({ memory_max_mb: 1024, memory_swap_max_mb: -1, tasks_max: None, cpu_quota_pct: None } : SystemdScopeLimits).validate()
      is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    ({ memory_max_mb: 1024, memory_swap_max_mb: 32_768, tasks_max: None, cpu_quota_pct: None } : SystemdScopeLimits).validate()
      is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    ({ memory_max_mb: 1024, memory_swap_max_mb: 512, tasks_max: Some(8), cpu_quota_pct: None } : SystemdScopeLimits).validate()
      is Err(UsageError(_)),
  )
  assert_true(
    ({ memory_max_mb: 1024, memory_swap_max_mb: 512, tasks_max: None, cpu_quota_pct: Some(0) } : SystemdScopeLimits).validate()
      is Err(UnsafeSystemdArg(..)),
  )

  // Clean materialization with 16G/2G/512/400%, agent-env.sh, literal cleanup trap, and safe ${VAR:?} inside body
  let limits : SystemdScopeLimits = {
    memory_max_mb: 16_384,
    memory_swap_max_mb: 2_048,
    tasks_max: Some(512),
    cpu_quota_pct: Some(400),
  }
  let spec = SystemdScopeScriptSpec::new(
    "/mnt/ai-scratch/cell-10/run-tests.sh",
    [
      "TARGET_DIR=/mnt/ai-scratch/mbt-cells/cell-10",
      "moon test --target-dir \"${TARGET_DIR:?}\" --deny-warn",
      "rm -rf \"${TARGET_DIR:?}\"",
    ],
    limits~,
    unit_name=Some("selune-cell-10.scope"),
    working_dir=Some("/home/hoskinson/moonbit-agentic-platform/libs/cells"),
    source_agent_env=true,
    env_vars=[("GIT_NO_LAZY_FETCH", "1"), ("LABEL", "cell's-run")],
    cleanup_literal_paths=["/mnt/ai-scratch/mbt-cells/cell-10"],
  )
  let mat = materialize_systemd_scope_script(spec).unwrap()

  assert_eq(mat.script_path, "/mnt/ai-scratch/cell-10/run-tests.sh")
  assert_eq(mat.argv, [
    "systemd-run",
    "--user",
    "--scope",
    "--unit=selune-cell-10.scope",
    "-p",
    "MemoryMax=16G",
    "-p",
    "MemorySwapMax=2G",
    "-p",
    "TasksMax=512",
    "-p",
    "CPUQuota=400%",
    "--",
    "bash",
    "/mnt/ai-scratch/cell-10/run-tests.sh",
  ])
  assert_eq(
    mat.command_line,
    "systemd-run --user --scope --unit=selune-cell-10.scope -p MemoryMax=16G -p MemorySwapMax=2G -p TasksMax=512 -p CPUQuota=400% -- bash /mnt/ai-scratch/cell-10/run-tests.sh",
  )
  assert_true(validate_direct_systemd_run_argv(mat.argv) is Ok(_))
  assert_true(validate_direct_systemd_run_command(mat.command_line) is Ok(_))

  // Inspect script body guarantees
  assert_true(has_prefix(mat.script_body, "#!/usr/bin/env bash\nset -euo pipefail\n"))
  assert_true(contains_substring(mat.script_body, "agent-env.sh"))
  assert_true(contains_substring(mat.script_body, "_selune_cleanup() {"))
  assert_true(
    contains_substring(mat.script_body, "rm -rf -- '/mnt/ai-scratch/mbt-cells/cell-10'"),
  )
  assert_true(contains_substring(mat.script_body, "trap _selune_cleanup EXIT"))
  assert_true(contains_substring(mat.script_body, "export GIT_NO_LAZY_FETCH='1'"))
  assert_true(contains_substring(mat.script_body, "export LABEL='cell'\\''s-run'"))
  assert_true(
    contains_substring(
      mat.script_body,
      "cd '/home/hoskinson/moonbit-agentic-platform/libs/cells'",
    ),
  )
  assert_true(
    contains_substring(
      mat.script_body,
      "moon test --target-dir \"${TARGET_DIR:?}\" --deny-warn",
    ),
  )

  // Explicit agent_env_path without cleanup trap works cleanly
  let spec_explicit = SystemdScopeScriptSpec::new(
    "/mnt/ai-scratch/cell-10/min.sh",
    ["moon check --deny-warn"],
    source_agent_env=true,
    agent_env_path=Some("/home/hoskinson/.config/ai-scratch/agent-env.sh"),
  )
  let mat_explicit = materialize_systemd_scope_script(spec_explicit).unwrap()
  assert_true(
    contains_substring(
      mat_explicit.script_body,
      ". '/home/hoskinson/.config/ai-scratch/agent-env.sh'",
    ),
  )
  assert_false(contains_substring(mat_explicit.script_body, "_selune_cleanup"))

  // Negative controls on materialization
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new("relative.sh", ["echo ok"]),
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new("/mnt/ai-scratch/no-ext", ["echo ok"]),
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new("/mnt/ai-scratch/%u/run.sh", ["echo ok"]),
    ) is Err(UnsafeSystemdArg(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new("/mnt/ai-scratch/run.sh", ["rm -rf $TMP"]),
    ) is Err(UnsafeRmCommand(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new(
        "/mnt/ai-scratch/run.sh",
        ["echo ok"],
        cleanup_literal_paths=["/mnt/ai-scratch"],
      ),
    ) is Err(UnsafeRmCommand(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new(
        "/mnt/ai-scratch/run.sh",
        ["echo ok"],
        cleanup_literal_paths=["/"],
      ),
    ) is Err(UnsafeRmCommand(..)),
  )
  assert_true(
    materialize_systemd_scope_script(
      SystemdScopeScriptSpec::new("/mnt/ai-scratch/run.sh", ["   ", "# comment"]),
    ) is Err(UnsafeSystemdArg(..)),
  )
}

///|
test "validate_rm_command_enforces_literal_paths_and_guarded_vars" {
  // Valid literal absolute paths
  assert_true(validate_rm_command("rm -rf /mnt/ai-scratch/mbt-cells/cell-10") is Ok(_))
  assert_true(validate_rm_command("rm -rf -- '/mnt/ai-scratch/mbt-cells/cell-10'") is Ok(_))
  assert_true(validate_rm_command("rm -f \"/tmp/selune-unit-test.log\"") is Ok(_))
  assert_true(
    validate_rm_command(
      "rm -rf /home/hoskinson/moonbit-agentic-platform/libs/cells/_build",
    ) is Ok(_),
  )

  // Valid guarded "${VAR:?}" expansions
  assert_true(validate_rm_command("rm -rf \"${TMP:?}\"") is Ok(_))
  assert_true(validate_rm_command("rm -rf \"${SCRATCH_DIR:?}/sub/dir\"") is Ok(_))
  assert_true(validate_rm_command("rm -rf -- \"${CELL_TMP:?unset cell tmp}\"") is Ok(_))

  // Valid compound / wrapped / non-rm commands
  assert_true(
    validate_rm_command(
      "du -sh /mnt/ai-scratch/mbt-cells/cell-10 && rm -rf /mnt/ai-scratch/mbt-cells/cell-10",
    ) is Ok(_),
  )
  assert_true(
    validate_rm_command("sudo -A rm -rf -- /mnt/ai-scratch/mbt-cells/cell-10") is Ok(_),
  )
  assert_true(validate_rm_command("moon test --deny-warn") is Ok(_))

  // Rejected bare $VAR and unguarded ${VAR}
  assert_true(validate_rm_command("rm -rf $TMP") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf \"$TMP\"") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf \"${TMP}\"") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf \"${TMP:-/}\"") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf ${TMP:?}") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf '${TMP:?}'") is Err(UnsafeRmCommand(..)))

  // Rejected root, system directories, mount roots, and $HOME
  assert_true(validate_rm_command("rm -rf /") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf ///") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /*") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /tmp") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /home") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /home/hoskinson") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /home/hoskinson/") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf /mnt/ai-scratch") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf $HOME") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf \"$HOME\"") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf \"${HOME:?}\"") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("rm -rf ~/scratch") is Err(UnsafeRmCommand(..)))

  // Rejected relative paths, traversals, globs, --no-preserve-root, empty targets, compound/subshell leaks
  assert_true(validate_rm_command("rm -rf relative/dir") is Err(UnsafeRmCommand(..)))
  assert_true(
    validate_rm_command("rm -rf /mnt/ai-scratch/cell-10/../other") is Err(UnsafeRmCommand(..)),
  )
  assert_true(
    validate_rm_command("rm -rf /mnt/ai-scratch/mbt-cells/cell-*") is Err(UnsafeRmCommand(..)),
  )
  assert_true(
    validate_rm_command("rm -rf --no-preserve-root /mnt/ai-scratch/cell-10") is Err(UnsafeRmCommand(..)),
  )
  assert_true(validate_rm_command("rm -rf") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("echo ok && rm -rf $LEAK") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("echo $(rm -rf $LEAK)") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("/bin/rm -rf $LEAK") is Err(UnsafeRmCommand(..)))
  assert_true(validate_rm_command("") is Err(UnsafeRmCommand(..)))
}

///|
test "scratch_accounting_invariants_json_and_cell_completion_integration" {
  // Empty accounting is valid
  let empty = ScratchAccounting::empty()
  assert_true(empty.validate() is Ok(_))
  assert_eq(empty.net_retained_bytes(), 0L)
  assert_eq(empty.deleted_paths(), [])
  assert_eq(empty.cleanup_commands().unwrap(), [])

  // Partial retention: 1 scratch dir freed + 1 deliverable report retained
  let acct = ScratchAccounting::new(
    [
      "/mnt/ai-scratch/mbt-cells/cell-10",
      "/mnt/ai-scratch/selune-ecdsa-prep/cell-10-REPORT.md",
    ],
    104_857_600L,
    104_845_312L,
    ["/mnt/ai-scratch/selune-ecdsa-prep/cell-10-REPORT.md"],
  ).unwrap()
  assert_eq(acct.net_retained_bytes(), 12_288L)
  assert_eq(acct.deleted_paths(), ["/mnt/ai-scratch/mbt-cells/cell-10"])
  assert_eq(
    acct.cleanup_commands().unwrap(),
    ["rm -rf -- '/mnt/ai-scratch/mbt-cells/cell-10'"],
  )
  let acct_json = acct.to_json()
  assert_true(contains_substring(acct_json, "\"bytes_created\":104857600"))
  assert_true(contains_substring(acct_json, "\"bytes_freed\":104845312"))
  assert_true(contains_substring(acct_json, "\"net_retained_bytes\":12288"))
  assert_true(
    contains_substring(
      acct_json,
      "\"retained_deliverables\":[\"/mnt/ai-scratch/selune-ecdsa-prep/cell-10-REPORT.md\"]",
    ),
  )

  // All-deleted accounting is valid when bytes_freed == bytes_created
  let all_freed = ScratchAccounting::new(
    ["/mnt/ai-scratch/mbt-cells/tmp-only"],
    4096L,
    4096L,
    [],
  ).unwrap()
  assert_eq(all_freed.net_retained_bytes(), 0L)
  assert_eq(
    all_freed.cleanup_commands().unwrap(),
    ["rm -rf -- '/mnt/ai-scratch/mbt-cells/tmp-only'"],
  )

  // Invariant violation negative controls
  assert_true(
    ScratchAccounting::new(["/mnt/ai-scratch/c/a"], -1L, 0L, []) is Err(InvalidScratchAccounting(..)),
  )
  assert_true(
    ScratchAccounting::new(["/mnt/ai-scratch/c/a"], 100L, -1L, []) is Err(InvalidScratchAccounting(..)),
  )
  assert_true(
    ScratchAccounting::new(["/mnt/ai-scratch/c/a"], 100L, 101L, []) is Err(InvalidScratchAccounting(..)),
  )
  assert_true(
    ScratchAccounting::new([], 100L, 100L, []) is Err(InvalidScratchAccounting(..)),
  )
  // Unfreed bytes with zero retained deliverables -> rejected
  assert_true(
    ScratchAccounting::new(["/mnt/ai-scratch/c/a"], 1000L, 400L, []) is Err(InvalidScratchAccounting(..)),
  )
  // Claimed bytes freed when ALL created paths were retained -> rejected
  assert_true(
    ScratchAccounting::new(
      ["/mnt/ai-scratch/c/report.md"],
      1000L,
      200L,
      ["/mnt/ai-scratch/c/report.md"],
    ) is Err(InvalidScratchAccounting(..)),
  )
  // Retained deliverable not listed in created_paths -> rejected
  assert_true(
    ScratchAccounting::new(
      ["/mnt/ai-scratch/c/a"],
      1000L,
      800L,
      ["/mnt/ai-scratch/c/other.md"],
    ) is Err(InvalidScratchAccounting(..)),
  )
  // Duplicate created_paths or protected root paths -> rejected
  assert_true(
    ScratchAccounting::new(
      ["/mnt/ai-scratch/c/a", "/mnt/ai-scratch/c/a"],
      1000L,
      1000L,
      [],
    ) is Err(InvalidScratchAccounting(..)),
  )
  assert_true(
    ScratchAccounting::new(["/home/hoskinson"], 1000L, 1000L, []) is Err(InvalidScratchAccounting(..)),
  )
  assert_true(
    ScratchAccounting::new(["relative/scratch"], 1000L, 1000L, []) is Err(InvalidScratchAccounting(..)),
  )

  // Full integration with CellRegistry + CellCompletionRecord + aggregate_scratch_accounting
  let reg = make_test_registry()
  let r1 = reg.create_cell(Supervisor, "t-scratch", "muninn", "base0", 2048L, false).unwrap()
  let r2 = reg.start_running(Supervisor, r1.cell, r1.version).unwrap()

  // Running cell cannot build a completion record yet
  assert_true(
    build_cell_completion_record(r2, acct, reg.clock_ms()) is Err(InvalidTransition(..)),
  )

  // Submitting invalid ScratchAccounting fails closed without advancing version
  let bad_acct : ScratchAccounting = {
    created_paths: ["/mnt/ai-scratch/c/a"],
    bytes_created: 100L,
    bytes_freed: 200L,
    retained_deliverables: [],
  }
  assert_true(
    reg.submit_cell(Supervisor, r2.cell, r2.version, "oid-1", scratch=Some(bad_acct))
      is Err(InvalidScratchAccounting(..)),
  )
  assert_eq(reg.get(r2.cell).unwrap().version, r2.version)

  // Submitting valid ScratchAccounting stores it on CellRecord and serializes in to_json()
  let _ = reg.advance_clock(5_000L)
  let r3 = reg.submit_cell(Supervisor, r2.cell, r2.version, "oid-1", scratch=Some(acct)).unwrap()
  assert_eq(r3.scratch_accounting, Some(acct))
  assert_true(contains_substring(r3.to_json(), "\"scratch_accounting\":{\"created_paths\":"))

  // Build verified CellCompletionRecord
  let comp = build_cell_completion_record(r3, acct, reg.clock_ms()).unwrap()
  assert_eq(comp.cell, r3.cell)
  assert_eq(comp.state, Submitted)
  assert_eq(comp.scratch, acct)
  assert_eq(comp.cleanup_commands, ["rm -rf -- '/mnt/ai-scratch/mbt-cells/cell-10'"])
  let comp_json = comp.to_json()
  assert_true(contains_substring(comp_json, "\"cleanup_commands\":[\"rm -rf -- '/mnt/ai-scratch/mbt-cells/cell-10'\"]"))
  assert_true(contains_substring(comp_json, "\"net_retained_bytes\":12288"))

  // Reject completion timestamp earlier than created_ms
  assert_true(
    build_cell_completion_record(r3, acct, r3.created_ms - 1L) is Err(InvalidScratchAccounting(..)),
  )

  // Reclaim preserves/updates scratch accounting and aggregate_scratch_accounting sums cleanly
  let claimed = reg.claim_for_reclaim(Collector, r3.cell, r3.version, "col-1", "done").unwrap()
  let sealed_rec = reg.seal_cell(
    Collector,
    claimed.cell,
    claimed.version,
    claimed.collector_fence,
    ConfirmedEmpty,
    None,
    "seal",
  ).unwrap()
  let reclaimed = reg.mark_reclaimed(
    Collector,
    sealed_rec.cell,
    sealed_rec.version,
    sealed_rec.collector_fence,
    "reclaimed",
  ).unwrap()
  assert_eq(reclaimed.scratch_accounting, Some(acct))

  let r_other1 = reg.create_cell(Supervisor, "t-other", "muninn", "base0", 1024L, false).unwrap()
  let r_other2 = reg.start_running(Supervisor, r_other1.cell, r_other1.version).unwrap()
  let _ = reg.submit_cell(
    Supervisor,
    r_other2.cell,
    r_other2.version,
    "oid-2",
    scratch=Some(all_freed),
  ).unwrap()

  let (tot_created, tot_freed, tot_retained) = aggregate_scratch_accounting(reg.all_records())
  assert_eq(tot_created, 104_857_600L + 4096L)
  assert_eq(tot_freed, 104_845_312L + 4096L)
  assert_eq(tot_retained, 12_288L)
}

///|
fn argv_index_of(argv : Array[String], tok : String) -> Int {
  let mut i = 0
  while i < argv.length() {
    if argv[i] == tok {
      return i
    }
    i = i + 1
  }
  -1
}

///|
test "macos_sandbox_exec_os_switch_cell_builder_and_hermetic_audit" {
  let cfg = HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash")
  let cell_path = "/lab/cells/c-mac1"
  let argv = build_sandbox_exec_args(
    cfg,
    SandboxPolicy::default(),
    "c-mac1",
    cell_path,
    ["git", "status"],
    use_userns=true,
    host_os=Darwin,
  )
  // Seatbelt backend shape: absolute entrypoint + inline profile + env -i
  assert_eq(argv[0], "/usr/bin/sandbox-exec")
  assert_eq(argv[1], "-p")
  let profile = argv[2]
  assert_true(profile.length() > 0)
  assert_true(!argv.contains("bwrap"))
  assert_true(!argv.contains("systemd-run"))
  assert_true(verify_sandbox_argv_hermetic(argv) is Ok(_))
  // Cleared-environment parity with bwrap --clearenv/--setenv
  let env_idx = argv_index_of(argv, "/usr/bin/env")
  assert_true(env_idx > 0)
  assert_eq(argv[env_idx + 1], "-i")
  assert_true(argv.contains("LC_ALL=C"))
  assert_true(argv.contains("TZ=UTC"))
  assert_true(argv.contains("CELL_ID=c-mac1"))
  assert_true(argv.contains("CELL_ROLE=agent"))
  assert_true(argv.contains("HOME=" + cell_path + "/.cell_home"))
  assert_true(argv.contains("TMPDIR=" + cell_path + "/.cell_tmp"))
  assert_true(argv.contains("GIT_OBJECT_DIRECTORY=" + cell_path + "/.cell_objects"))
  assert_true(
    argv.contains("GIT_ALTERNATE_OBJECT_DIRECTORIES=/lab/hub.git/objects"),
  )
  // ulimit wrapper (prlimit parity): NOFILE/FSIZE/CORE=0
  let mut has_ulimit_n = false
  let mut has_ulimit_c = false
  let mut ui = 0
  while ui < argv.length() {
    if contains_substring(argv[ui], "ulimit -n 1024") {
      has_ulimit_n = true
    }
    if contains_substring(argv[ui], "ulimit -c 0") {
      has_ulimit_c = true
    }
    ui = ui + 1
  }
  assert_true(has_ulimit_n)
  assert_true(has_ulimit_c)
  // Profile hermetic invariants
  assert_true(contains_substring(profile, "(version 1)"))
  assert_true(contains_substring(profile, "(deny default)"))
  assert_true(contains_substring(profile, "(deny network*)"))
  assert_true(!contains_substring(profile, "(allow network"))
  assert_true(!contains_substring(profile, "(allow default)"))
  // Writes confined to this cell + own worktree only
  assert_true(
    contains_substring(profile, "(allow file-write* (subpath \"" + cell_path + "\"))"),
  )
  assert_true(
    contains_substring(
      profile,
      "(allow file-write* (subpath \"/lab/hub.git/worktrees/c-mac1\"))",
    ),
  )
  assert_true(
    !contains_substring(profile, "(allow file-write* (subpath \"/lab/hub.git\"))"),
  )
  // Sibling worktrees hidden AFTER the hub read allow (last match wins)
  let hub_allow = contains_substring(profile, "(allow file-read* (subpath \"/lab/hub.git\"))")
  let wt_deny = contains_substring(
    profile,
    "(deny file-read* (subpath \"/lab/hub.git/worktrees\"))",
  )
  let own_wt_allow = contains_substring(
    profile,
    "(allow file-read* (subpath \"/lab/hub.git/worktrees/c-mac1\"))",
  )
  assert_true(hub_allow)
  assert_true(wt_deny)
  assert_true(own_wt_allow)
  assert_true(
    index_of_substring(profile, "(allow file-read* (subpath \"/lab/hub.git\"))", 0) <
    index_of_substring(profile, "(deny file-read* (subpath \"/lab/hub.git/worktrees\"))", 0),
  )
  assert_true(
    index_of_substring(profile, "(deny file-read* (subpath \"/lab/hub.git/worktrees\"))", 0) <
    index_of_substring(
      profile,
      "(allow file-read* (subpath \"/lab/hub.git/worktrees/c-mac1\"))",
      0,
    ),
  )
  // Gap L5: held_out_tests denied AFTER the cell read allow
  assert_true(
    index_of_substring(profile, "(allow file-read* (subpath \"" + cell_path + "\"))", 0) <
    index_of_substring(
      profile,
      "(deny file-read* (subpath \"" + cell_path + "/held_out_tests\"))",
      0,
    ),
  )
  assert_true(
    contains_substring(
      profile,
      "(deny file-write* (subpath \"" + cell_path + "/held_out_tests\"))",
    ),
  )
  // Sibling cells hidden via cells_root deny before the cell allow
  assert_true(
    index_of_substring(profile, "(deny file-read* (subpath \"/lab/cells\"))", 0) <
    index_of_substring(profile, "(allow file-read* (subpath \"" + cell_path + "\"))", 0),
  )
  // Exec restricted to system prefixes + cell-built artifacts
  assert_true(contains_substring(profile, "(allow process-exec (subpath \"/usr/bin\"))"))
  assert_true(contains_substring(profile, "(allow process-exec (subpath \"" + cell_path + "\"))"))
  assert_true(!contains_substring(profile, "(allow process-exec*)"))

  // HostOS default stays Linux (bwrap pipeline untouched)
  let linux_argv = build_sandbox_exec_args(
    cfg,
    SandboxPolicy::default(),
    "c-mac1",
    cell_path,
    ["git", "status"],
  )
  assert_true(linux_argv.contains("bwrap"))
  assert_true(linux_argv.contains("systemd-run"))
  assert_true(verify_sandbox_argv_hermetic(linux_argv) is Ok(_))
}

///|
test "macos_sandbox_exec_os_switch_validation_builder_and_audit_rejections" {
  let val_argv = build_validation_sandbox_args(
    "/lab/hub.git",
    "/lab/validation/slot-0",
    "val-mac-0",
    ["moon", "test"],
    host_os=Darwin,
  )
  assert_eq(val_argv[0], "/usr/bin/sandbox-exec")
  assert_true(!val_argv.contains("bwrap"))
  assert_true(!val_argv.contains("systemd-run"))
  assert_true(verify_sandbox_argv_hermetic(val_argv) is Ok(_))
  let profile = val_argv[2]
  // Validation slot is the ONLY write root; worktrees are hidden
  assert_true(
    contains_substring(profile, "(allow file-write* (subpath \"/lab/validation/slot-0\"))"),
  )
  assert_true(
    contains_substring(
      profile,
      "(deny file-read* (subpath \"/lab/hub.git/worktrees\"))",
    ),
  )
  // Validator keeps held_out_tests readable (executes them): no deny rule
  assert_true(!contains_substring(profile, "held_out_tests"))
  // Sibling validation slots hidden after the parent deny
  assert_true(
    contains_substring(profile, "(deny file-read* (subpath \"/lab/validation\"))"),
  )
  assert_true(
    index_of_substring(profile, "(deny file-read* (subpath \"/lab/validation\"))", 0) <
    index_of_substring(
      profile,
      "(allow file-read* (subpath \"/lab/validation/slot-0\"))",
      0,
    ),
  )

  // Audit rejects: sandbox-exec not first (no wrapper allowed on Darwin)
  let wrapped : Array[String] = [
    "systemd-run", "--user", "--scope", "--",
    "/usr/bin/sandbox-exec", "-p", "(version 1)(deny default)", "/usr/bin/env", "-i", "LC_ALL=C", "TZ=UTC", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(wrapped) is Err(InvalidPath(_)))
  // Audit rejects: profile allowing network
  let net_profile = "(version 1)\n(deny default)\n(allow network-outbound)\n(deny network*)\n"
  let net_argv : Array[String] = [
    "/usr/bin/sandbox-exec", "-p", net_profile, "/usr/bin/env", "-i", "LC_ALL=C", "TZ=UTC", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(net_argv) is Err(InvalidPath(_)))
  // Audit rejects: missing env -i (clearenv parity)
  let no_env : Array[String] = [
    "/usr/bin/sandbox-exec", "-p", "(version 1)(deny default)(deny network*)", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(no_env) is Err(InvalidPath(_)))
  // Audit rejects: secret env key
  let secret_argv = build_macos_sandbox_exec_argv(
    "(version 1)(deny default)(deny network*)",
    ["LC_ALL=C", "TZ=UTC", "GITHUB_TOKEN=leak"],
    ["true"],
  ).unwrap()
  assert_true(verify_sandbox_argv_hermetic(secret_argv) is Err(InvalidPath(_)))
  // Audit rejects: missing LC_ALL=C / TZ=UTC
  let no_lc : Array[String] = [
    "/usr/bin/sandbox-exec", "-p", "(version 1)(deny default)(deny network*)", "/usr/bin/env", "-i", "TZ=UTC", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(no_lc) is Err(InvalidPath(_)))
  // Audit rejects: credential allow in profile (e.g. /home/u/.ssh)
  let cred_profile = "(version 1)\n(deny default)\n(deny network*)\n(allow file-read* (subpath \"/home/u/.ssh\"))\n"
  let cred_argv : Array[String] = [
    "/usr/bin/sandbox-exec", "-p", cred_profile, "/usr/bin/env", "-i", "LC_ALL=C", "TZ=UTC", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(cred_argv) is Err(InvalidPath(_)))
  // Audit rejects: non-absolute sandbox-exec (PATH hijack)
  let rel : Array[String] = [
    "sandbox-exec", "-p", "(version 1)(deny default)(deny network*)", "/usr/bin/env", "-i", "LC_ALL=C", "TZ=UTC", "true",
  ]
  assert_true(verify_sandbox_argv_hermetic(rel) is Err(InvalidPath(_)))

  // Fail-closed builder: unsafe profile path characters (quote injection)
  let bad_policy : SandboxPolicy = {
    ..SandboxPolicy::default(),
    extra_ro_binds: ["/lab/ok\", \") (allow default)"],
  }
  let bad_argv = build_sandbox_exec_args(
    HubConfig::default("/lab/hub.git", "/lab/cells", "/lab/cells/.trash"),
    bad_policy,
    "c-mac-bad",
    "/lab/cells/c-mac-bad",
    ["true"],
    host_os=Darwin,
  )
  assert_eq(bad_argv[0], "/usr/bin/false")
  assert_true(verify_sandbox_argv_hermetic(bad_argv) is Err(InvalidPath(_)))

  // HostOS wire round-trip
  assert_eq(HostOS::from_wire_string("darwin"), Some(Darwin))
  assert_eq(HostOS::from_wire_string("linux"), Some(Linux))
  assert_eq(HostOS::from_wire_string("plan9"), None)
  assert_eq(HostOS::Darwin.as_wire_string(), "darwin")
  assert_eq(HostOS::Linux.as_wire_string(), "linux")
}
