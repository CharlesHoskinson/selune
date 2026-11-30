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
