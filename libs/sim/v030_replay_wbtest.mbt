///|
/// Whitebox tests for Selune v0.3.0 deterministic typed-effect replay (`SCR-014`, `SCR-015`).

///|
test "v030_replay: distinct scheduler and actor PRNG streams never perturb each other (SCR-014)" {
  let seed = 0x5E10BEEF00030014UL
  let a = DualStreamRng::new(seed)
  let b = DualStreamRng::new(seed)

  // Baseline draws on `a`: scheduler draws 10 values, actor 1 draws 5, actor 2 draws 5
  let sched_a : Array[UInt64] = []
  for _i = 0; _i < 10; _i = _i + 1 {
    sched_a.push(a.scheduler_rng().next_u64())
  }
  let actor1_a : Array[UInt64] = []
  for _i = 0; _i < 5; _i = _i + 1 {
    actor1_a.push(a.actor_rng(1).next_u64())
  }
  let actor2_a : Array[UInt64] = []
  for _i = 0; _i < 5; _i = _i + 1 {
    actor2_a.push(a.actor_rng(2).next_u64())
  }

  // On `b`, interleave heavy extra draws on actor 99 and actor 2 BEFORE scheduler & actor 1 draw!
  for _i = 0; _i < 250; _i = _i + 1 {
    let _ = b.actor_rng(99).next_u64()
  }
  let actor2_b : Array[UInt64] = []
  for _i = 0; _i < 5; _i = _i + 1 {
    actor2_b.push(b.actor_rng(2).next_u64())
  }
  for _i = 0; _i < 100; _i = _i + 1 {
    let _ = b.actor_rng(2).next_u64()
  }
  let sched_b : Array[UInt64] = []
  for _i = 0; _i < 10; _i = _i + 1 {
    sched_b.push(b.scheduler_rng().next_u64())
  }
  let actor1_b : Array[UInt64] = []
  for _i = 0; _i < 5; _i = _i + 1 {
    actor1_b.push(b.actor_rng(1).next_u64())
  }

  assert_eq(sched_a, sched_b)
  assert_eq(actor1_a, actor1_b)
  assert_eq(actor2_a, actor2_b)
  assert_true(actor1_a[0] != actor2_a[0])
  assert_true(sched_a[0] != actor1_a[0])
  assert_eq(b.scheduler_draws(), 10UL)
  assert_eq(b.actor_draws(1), 5UL)
  assert_eq(b.actor_draws(2), 105UL)
  assert_eq(b.actor_draws(99), 250UL)
}

///|
test "v030_replay: full typed-effect fault script preserves safety, queue bounds, and bit-identical replay (SCR-014, SCR-015)" {
  let bounds : QueueBoundsConfig = {
    max_net_inflight: 4,
    max_disk_pending: 4,
    max_timers: 3,
    max_commit_queue: 2,
  }
  let schedule : Array[ScheduledStep] = [
    AdvanceClock(10L),
    ScheduleTimer(1, 100, 15L, "heartbeat"),
    ScheduleTimer(2, 101, 20L, "lease-renew"),
    ScheduleTimer(1, 102, 5L, "cancel-me"),
    // Exceed timer bound (3) -> backpressure recorded, never overflows!
    ScheduleTimer(2, 103, 10L, "overflow-timer"),
    CancelTimer(1, 102),
    ActorDrawEntropy(1, "nonce-a"),
    ActorDrawEntropy(2, "nonce-b"),
    SendNet(1, 2, "msg-normal", 10L),
    SendNet(1, 2, "msg-dup", 10L),
    InjectDuplicateNet(2),
    SendNet(2, 1, "msg-byz", 5L),
    InjectByzantineNet(4, "forged-payload"),
    InjectPartition(1, 3, true),
    SendNet(1, 3, "msg-partitioned", 5L),
    AdvanceClock(25L),
    DeliverDueStep,
    DeliverDueStep,
    DeliverDueStep,
    DeliverDueStep,
    DeliverDueStep,
    // Bounded commit queue + cancellation resource release
    SubmitCommit(1, 1, "blk-1"),
    SubmitCommit(1, 2, "blk-2"),
    // 3rd submit hits max_commit_queue=2 backpressure cleanly
    SubmitCommit(1, 3, "blk-3-backpressure"),
    CancelCommit(1, 2),
    // Crash before journal write -> old root valid
    FlushCommit(1, BeforeJournal),
    RecoverNode(1),
    // Crash after journal write before sync -> discarded on recovery
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, AfterJournalBeforeSync),
    RecoverNode(1),
    // Torn journal write -> discarded on recovery
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, TornJournal),
    RecoverNode(1),
    // Sync failure -> discarded on recovery
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, SyncFailure),
    RecoverNode(1),
    // Crash after sync before publish -> discarded on recovery
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, AfterSyncBeforePublish),
    RecoverNode(1),
    // Crash after publish before ack -> durable! Retry resolves idempotently!
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, AfterPublishBeforeAck),
    RecoverNode(1),
    SubmitCommit(1, 1, "blk-1"),
    FlushCommit(1, NoCrash),
    // Stall + unstall + clean block 2 + liveness check
    InjectQueueStall(true),
    SubmitCommit(2, 2, "blk-2-final"),
    FlushCommit(2, NoCrash),
    InjectQueueStall(false),
    FlushCommit(2, AfterAck),
    RecoverNode(2),
    CheckLiveness,
  ]
  let file : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "v030-full-fault-matrix",
    master_seed: 0x123456789ABCDEF0UL,
    bounds,
    liveness: LivenessAssumptions::eventual_progress(),
    schedule,
    minimized_schedule: None,
    expected_verdict: Some(Passed),
    expected_trace_digest: None,
  }

  let run1 = verify_v030_replay_determinism(file).unwrap()
  assert_eq(run1.trace.verdict, Passed)
  assert_eq(run1.trace.first_failing_event, None)
  assert_eq(run1.committed_blocks, 2)
  assert_true(run1.max_net_observed <= bounds.max_net_inflight)
  assert_true(run1.max_disk_observed <= bounds.max_disk_pending)
  assert_true(run1.max_timers_observed <= bounds.max_timers)
  assert_true(run1.max_commit_queue_observed <= bounds.max_commit_queue)
  assert_true(run1.trace.trace_digest.has_prefix("sha256:"))
  assert_eq(run1.trace.trace_digest.length(), 71)

  // Pin expected_trace_digest into ReplayFile, round-trip JSON, and verify zero divergence!
  let pinned = {
    ..file,
    expected_trace_digest: Some(run1.trace.trace_digest),
  }
  let json_text = pinned.to_canonical_json()
  let reparsed = ReplayFile::from_json_str(json_text).unwrap()
  assert_eq(reparsed, pinned)
  assert_eq(reparsed.to_canonical_json(), json_text)
  let run2 = run_v030_replay(reparsed)
  assert_eq(run2.divergence_vs_expected, None)
  assert_eq(find_first_divergent_event(run1.trace, run2.trace), None)
  assert_eq(run2.trace.trace_digest, run1.trace.trace_digest)
}

///|
test "v030_replay: versioned JSON decoder rejects unsupported format, scheduler, and trace versions (SCR-014)" {
  let valid : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "version-check",
    master_seed: 42UL,
    bounds: QueueBoundsConfig::default_v030(),
    liveness: LivenessAssumptions::default_safety_only(),
    schedule: [AdvanceClock(5L)],
    minimized_schedule: None,
    expected_verdict: None,
    expected_trace_digest: None,
  }
  assert_eq(ReplayFile::from_json_str(valid.to_canonical_json()), Ok(valid))

  let bad_fmt = { ..valid, format_version: 99 }.to_canonical_json()
  match ReplayFile::from_json_str(bad_fmt) {
    Err(msg) => assert_true(msg.contains("format_version"))
    Ok(_) => fail("expected rejection for unsupported format_version")
  }
  let bad_sched = { ..valid, scheduler_version: 7 }.to_canonical_json()
  match ReplayFile::from_json_str(bad_sched) {
    Err(msg) => assert_true(msg.contains("scheduler_version"))
    Ok(_) => fail("expected rejection for unsupported scheduler_version")
  }
  let bad_trace = { ..valid, trace_version: 3 }.to_canonical_json()
  match ReplayFile::from_json_str(bad_trace) {
    Err(msg) => assert_true(msg.contains("trace_version"))
    Ok(_) => fail("expected rejection for unsupported trace_version")
  }
}

///|
test "v030_replay: exact first-divergent-event detection across index, length, and verdict mismatches (SCR-014)" {
  let file : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "divergence-probe",
    master_seed: 0xCAFEBABEUL,
    bounds: QueueBoundsConfig::default_v030(),
    liveness: LivenessAssumptions::default_safety_only(),
    schedule: [
      AdvanceClock(10L),
      ActorDrawEntropy(1, "e0"),
      AdvanceClock(10L),
      ActorDrawEntropy(2, "e1"),
      SendNet(1, 2, "hello", 5L),
      AdvanceClock(5L),
      DeliverDueStep,
      SubmitCommit(1, 1, "p1"),
      FlushCommit(1, NoCrash),
      AdvanceClock(10L),
    ],
    minimized_schedule: None,
    expected_verdict: None,
    expected_trace_digest: None,
  }
  let base = run_v030_replay(file)
  assert_true(base.trace.events.length() >= 10)
  assert_eq(find_first_divergent_event(base.trace, base.trace), None)

  // Perturb exact event indices 0, 4, and 8 -> detector must pinpoint the exact index!
  for target_idx in [0, 4, 8] {
    let mutated = run_v030_replay(file, mutant=DivergeAtEvent(target_idx))
    let div = find_first_divergent_event(base.trace, mutated.trace).unwrap()
    assert_eq(div.event_index, target_idx)
    assert_true(div.expected_event != div.actual_event)
    assert_true(div.expected_trace_digest != div.actual_trace_digest)
    assert_eq(div.expected_event, base.trace.canonical_lines[target_idx])
    assert_eq(div.actual_event, mutated.trace.canonical_lines[target_idx])
  }

  // Shorter schedule diverges at exact truncation boundary
  let shorter = {
    ..file,
    schedule: [AdvanceClock(10L), ActorDrawEntropy(1, "e0")],
  }
  let short_run = run_v030_replay(shorter)
  let trunc_div = find_first_divergent_event(base.trace, short_run.trace).unwrap()
  assert_eq(trunc_div.event_index, 2)
  assert_eq(trunc_div.actual_event, "<end-of-trace>")
}

///|
test "v030_replay: schedule minimization shrinks noisy failing schedules while preserving exact FailureIdentity (SCR-014)" {
  // Build a noisy 18-step schedule triggering DoubleApplyOnRetry on actor 1
  let noisy_double_apply : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "noisy-double-apply",
    master_seed: 0xAA55AA55AA55AA55UL,
    bounds: QueueBoundsConfig::default_v030(),
    liveness: LivenessAssumptions::default_safety_only(),
    schedule: [
      AdvanceClock(5L),
      ActorDrawEntropy(7, "noise-1"),
      ScheduleTimer(3, 1, 100L, "noise-timer"),
      SendNet(3, 4, "chatter-1", 10L),
      AdvanceClock(10L),
      DeliverDueStep,
      SubmitCommit(1, 42, "transfer-100"),
      ActorDrawEntropy(8, "noise-2"),
      FlushCommit(1, AfterPublishBeforeAck),
      AdvanceClock(5L),
      SendNet(4, 3, "chatter-2", 5L),
      RecoverNode(1),
      ActorDrawEntropy(9, "noise-3"),
      SubmitCommit(1, 42, "transfer-100"),
      AdvanceClock(2L),
      FlushCommit(1, NoCrash),
      ActorDrawEntropy(10, "noise-4"),
      AdvanceClock(1L),
    ],
    minimized_schedule: None,
    expected_verdict: None,
    expected_trace_digest: None,
  }
  let min_double = minimize_failing_schedule(
    noisy_double_apply,
    mutant=DoubleApplyOnRetry,
  ).unwrap()
  assert_eq(min_double.original_len, 18)
  assert_true(min_double.minimized_len <= 5)
  assert_eq(min_double.preserved_failure.invariant_id, "INV-NO-DOUBLE-APPLY")
  assert_eq(
    min_double.preserved_failure.error_class,
    "duplicate_commit_applied_twice",
  )
  assert_eq(min_double.preserved_failure.actor_id, 1)
  // Saved beside original master_seed and survives canonical JSON round-trip!
  assert_eq(min_double.minimized_file.master_seed, 0xAA55AA55AA55AA55UL)
  let saved_json = min_double.minimized_file.to_canonical_json()
  let loaded = ReplayFile::from_json_str(saved_json).unwrap()
  let min_steps = loaded.minimized_schedule.unwrap()
  assert_eq(min_steps.length(), min_double.minimized_len)
  // Replaying minimized schedule reproduces the EXACT same FailureIdentity!
  let replayed_min = run_v030_replay(
    { ..loaded, schedule: min_steps },
    mutant=DoubleApplyOnRetry,
  )
  assert_eq(replayed_min.trace.verdict, Failed(min_double.preserved_failure))

  // Second mutant: LeakSlotOnCancel shrinks to exact 2-step reproducer
  let noisy_leak : ReplayFile = {
    ..noisy_double_apply,
    scenario: "noisy-cancel-leak",
    schedule: [
      AdvanceClock(3L),
      ActorDrawEntropy(2, "noise"),
      SubmitCommit(5, 9, "cancellable"),
      SendNet(1, 2, "noise", 2L),
      AdvanceClock(10L),
      CancelCommit(5, 9),
      ActorDrawEntropy(3, "trailing-noise"),
      AdvanceClock(1L),
    ],
  }
  let min_leak = minimize_failing_schedule(
    noisy_leak,
    mutant=LeakSlotOnCancel,
  ).unwrap()
  assert_eq(min_leak.minimized_len, 2)
  assert_eq(min_leak.preserved_failure.invariant_id, "INV-CANCEL-RELEASE")
  assert_eq(min_leak.preserved_failure.actor_id, 5)

  // Third mutant: CorruptRootOnTornWrite shrinks to exact 3-step reproducer
  let noisy_torn : ReplayFile = {
    ..noisy_double_apply,
    scenario: "noisy-torn-root",
    schedule: [
      AdvanceClock(1L),
      ActorDrawEntropy(1, "noise"),
      SubmitCommit(2, 7, "payload-torn"),
      AdvanceClock(4L),
      FlushCommit(2, TornJournal),
      SendNet(2, 3, "noise", 1L),
      RecoverNode(2),
      AdvanceClock(2L),
    ],
  }
  let min_torn = minimize_failing_schedule(
    noisy_torn,
    mutant=CorruptRootOnTornWrite,
  ).unwrap()
  assert_eq(min_torn.minimized_len, 3)
  assert_eq(min_torn.preserved_failure.invariant_id, "INV-COMMIT-ROOT")
  assert_eq(min_torn.preserved_failure.actor_id, 2)

  // Minimizing a clean passing schedule must return Err
  match minimize_failing_schedule(noisy_double_apply, mutant=Clean) {
    Err(_) => ()
    Ok(_) => fail("expected Err when minimizing a passing schedule")
  }
}

///|
test "v030_replay: liveness assumptions gate eventual progress checks cleanly (SCR-015)" {
  let stalled_steps : Array[ScheduledStep] = [
    InjectQueueStall(true),
    SubmitCommit(1, 1, "waiting"),
    CheckLiveness,
  ]
  let safety_only : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "stalled-safety-only",
    master_seed: 99UL,
    bounds: QueueBoundsConfig::default_v030(),
    liveness: LivenessAssumptions::default_safety_only(),
    schedule: stalled_steps,
    minimized_schedule: None,
    expected_verdict: None,
    expected_trace_digest: None,
  }
  // Safety-only schedule skips liveness assertion -> Passed
  assert_eq(run_v030_replay(safety_only).trace.verdict, Passed)
  // Eventual-progress assumptions enabled while queue remains stalled -> Failed(INV-LIVENESS-PROGRESS)
  let with_liveness = {
    ..safety_only,
    liveness: LivenessAssumptions::eventual_progress(),
  }
  match run_v030_replay(with_liveness).trace.verdict {
    Failed(fid) => assert_eq(fid.invariant_id, "INV-LIVENESS-PROGRESS")
    Passed => fail("expected INV-LIVENESS-PROGRESS failure on stalled queue")
  }
  // BypassQueueBound mutant caught cleanly on tight commit queue bound
  let overflow_file : ReplayFile = {
    ..safety_only,
    bounds: { ..QueueBoundsConfig::default_v030(), max_commit_queue: 1 },
    schedule: [SubmitCommit(1, 1, "a"), SubmitCommit(1, 2, "b")],
  }
  assert_eq(run_v030_replay(overflow_file, mutant=Clean).trace.verdict, Passed)
  match run_v030_replay(overflow_file, mutant=BypassQueueBound).trace.verdict {
    Failed(fid) => assert_eq(fid.invariant_id, "INV-QUEUE-BOUND")
    Passed => fail("expected INV-QUEUE-BOUND failure on BypassQueueBound mutant")
  }
}

///|
test "v030_replay: delayed disk writes, crash before delayed sync, and multi-failure minimization identity preservation (SCR-014, SCR-015)" {
  // 1. Delayed disk write lost on crash before sync, then re-staged and committed cleanly after clock advance
  let delayed_file : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "delayed-disk-write-crash",
    master_seed: 0x0F0F0F0F0F0F0F0FUL,
    bounds: {
      max_net_inflight: 4,
      max_disk_pending: 2,
      max_timers: 4,
      max_commit_queue: 4,
    },
    liveness: LivenessAssumptions::eventual_progress(),
    schedule: [
      StageDelayedDiskWrite(1, 10, "blk-delayed-1", 50L),
      AdvanceClock(20L),
      // Still not due at t=20 -> DeliverDueStep does not publish it yet
      DeliverDueStep,
      // Power loss at t=20 discards unsynced delayed write!
      RecoverNode(1),
      // Re-stage delayed write and advance past ready_at_ms -> syncs and publishes cleanly
      StageDelayedDiskWrite(1, 10, "blk-delayed-1", 30L),
      StageDelayedDiskWrite(1, 11, "blk-delayed-2", 30L),
      // 3rd delayed write hits max_disk_pending=2 backpressure
      StageDelayedDiskWrite(1, 12, "blk-delayed-overflow", 30L),
      AdvanceClock(35L),
      DeliverDueStep,
      DeliverDueStep,
      CheckLiveness,
    ],
    minimized_schedule: None,
    expected_verdict: Some(Passed),
    expected_trace_digest: None,
  }
  let res = verify_v030_replay_determinism(delayed_file).unwrap()
  assert_eq(res.trace.verdict, Passed)
  assert_eq(res.committed_blocks, 2)
  assert_true(res.max_disk_observed <= 2)

  // 2. Dual-failure minimization test: actor 5 fails FIRST with LeakSlotOnCancel,
  //    actor 7 would ALSO fail later; minimizer MUST preserve actor 5's FailureIdentity!
  let dual_fail : ReplayFile = {
    ..delayed_file,
    scenario: "dual-failure-identity-guard",
    liveness: LivenessAssumptions::default_safety_only(),
    schedule: [
      AdvanceClock(1L),
      SubmitCommit(5, 1, "first-actor"),
      AdvanceClock(1L),
      CancelCommit(5, 1),
      AdvanceClock(1L),
      SubmitCommit(7, 2, "second-actor"),
      CancelCommit(7, 2),
      AdvanceClock(1L),
    ],
    expected_verdict: None,
  }
  let min_dual = minimize_failing_schedule(dual_fail, mutant=LeakSlotOnCancel).unwrap()
  assert_eq(min_dual.minimized_len, 2)
  assert_eq(min_dual.preserved_failure.invariant_id, "INV-CANCEL-RELEASE")
  assert_eq(min_dual.preserved_failure.actor_id, 5)
  let min_steps = min_dual.minimized_file.minimized_schedule.unwrap()
  assert_eq(
    run_v030_replay({ ..dual_fail, schedule: min_steps }, mutant=LeakSlotOnCancel).trace.verdict,
    Failed({
      invariant_id: "INV-CANCEL-RELEASE",
      error_class: "slot_resource_leak",
      actor_id: 5,
    }),
  )
}

///|
test "RB-26: end-to-end real Ed25519 + Coordinator + BlockWriter + SimDurableStorageAdapter + AuthenticatedStore SMT parity & pinned trace digest" {
  let schedule : Array[ScheduledStep] = [
    AdvanceClock(10L),
    ActorDrawEntropy(1, "block1-propose"),
    // Block 1: worker timeout + crash before journal -> recovers genesis SMT root
    ExecSpeculativeBlock(1, 1, "rb26-blk1", "timeout", BeforeJournal),
    RecoverNode(1),
    // Block 1 retry: worker crash + SQLITE_BUSY -> durable root unchanged
    ExecSpeculativeBlock(1, 1, "rb26-blk1", "worker_crash", TransientBusy),
    // Block 1 retry: channel drop + sync error -> recovers genesis SMT root
    ExecSpeculativeBlock(1, 1, "rb26-blk1", "channel_drop", SyncFailure),
    RecoverNode(1),
    // Block 1 retry: worker cancel/quiesce + lost ack after durable commit -> recovers NEW SMT root!
    ExecSpeculativeBlock(
      1,
      1,
      "rb26-blk1",
      "cancel_and_quiesce",
      AfterPublishBeforeAck,
    ),
    RecoverNode(1),
    // Block 1 idempotent retry -> zero double-apply (apply_count remains 1)!
    ExecSpeculativeBlock(1, 1, "rb26-blk1", "none", NoCrash),
    AdvanceClock(25L),
    // Block 2: cancel pending seal -> BlockWriter rejects with StaleTicket!
    ExecSpeculativeBlock(2, 2, "rb26-blk2-cancel", "cancel_pending_seal", NoCrash),
    // Block 2: duplicate stale worker reply + crash after sync before publish -> recovers Block 1 SMT root
    ExecSpeculativeBlock(
      2,
      2,
      "rb26-blk2",
      "duplicate_stale_reply",
      AfterSyncBeforePublish,
    ),
    RecoverNode(2),
    // Block 2: mid-block Coordinator crash_restart + clean AfterAck commit -> recovers Block 2 SMT root
    ExecSpeculativeBlock(
      2,
      2,
      "rb26-blk2",
      "coordinator_crash_restart",
      AfterAck,
    ),
    RecoverNode(2),
    CheckLiveness,
  ]
  let file : ReplayFile = {
    format_version: V030_REPLAY_FORMAT_VERSION,
    scheduler_version: V030_SCHEDULER_FORMAT_VERSION,
    trace_version: V030_TRACE_FORMAT_VERSION,
    scenario: "rb26-real-exec-store-fault-matrix",
    master_seed: 0x5E102600CAFE0013UL,
    bounds: QueueBoundsConfig::default_v030(),
    liveness: LivenessAssumptions::eventual_progress(),
    schedule,
    minimized_schedule: None,
    expected_verdict: Some(Passed),
    expected_trace_digest: None,
  }
  let res = verify_v030_replay_determinism(file).unwrap()
  assert_eq(res.trace.verdict, Passed)
  assert_eq(res.committed_blocks, 2)
  assert_eq(res.writer_apply_count, 2)
  assert_true(res.ed25519_verifications >= 16)
  assert_true(res.serial_parity_checks >= 8)

  // Pin exact reproducible normalized trace digest, depth-256 SMT root, and StateStore root (RB-26)
  let pinned_trace_digest = "sha256:b71d10018c48f2893da7588b3e7d2e6c2ab383b6c6abcf64603eed812426bc50"
  let pinned_smt_root = "2bcaac7662f258715107d0c754fd75f0faa370c6127190b8f0d8a8507b3648b8"
  let pinned_exec_root = "b77eaf58cf5f646de5df13c268872455343c37644da272837c6895c296e6f272"
  assert_eq(res.trace.trace_digest, pinned_trace_digest)
  assert_eq(res.committed_root_hex, pinned_smt_root)
  assert_eq(res.execution_state_root_hex, pinned_exec_root)

  // Verify JSON round-trip + fresh replay matches pinned digest with zero divergent events
  let pinned_file = {
    ..file,
    expected_trace_digest: Some(pinned_trace_digest),
  }
  let encoded = pinned_file.to_canonical_json()
  let decoded = ReplayFile::from_json_str(encoded).unwrap()
  assert_eq(decoded, pinned_file)
  let fresh = run_v030_replay(decoded)
  assert_eq(fresh.divergence_vs_expected, None)
  assert_eq(find_first_divergent_event(res.trace, fresh.trace), None)
  assert_eq(fresh.trace.trace_digest, pinned_trace_digest)
  assert_eq(fresh.committed_root_hex, pinned_smt_root)
  assert_eq(fresh.execution_state_root_hex, pinned_exec_root)
}

///|
test "RB-26: direct SimDurableStorageAdapter + BlockWriter boundary faults, stale-parent rejection, pinned snapshot isolation, and SMT proofs" {
  let keys = build_sim_ledger_keys()
  let genesis = build_genesis_account_store(keys)
  let adapter = SimDurableStorageAdapter::new(genesis)
  let writer = @cexec.BlockWriter::with_adapter(adapter)
  let sched_rng = SimRng::new(0x5E1026UL)

  // Pin concurrent snapshots at genesis BEFORE Block 1 commits
  let snap0 = writer.pinned_snapshot()
  let smt_snap0 = adapter.auth_store.open_snapshot().unwrap()
  let genesis_smt_root = adapter.smt_root()

  // Seal Block 1 using REAL Ed25519 precheck + REAL Coordinator + serial_reference_fold
  let b1 = execute_and_seal_real_block(
    keys,
    snap0,
    1L,
    100L,
    1,
    1,
    "direct-b1",
    "cancel_and_quiesce",
    sched_rng,
  ).unwrap()
  assert_true(b1.budget_ok)
  assert_true(b1.serial_matched)
  assert_eq(b1.ed25519_checks, 2)

  // 1. Fail-before-commit (CrashBeforeWrite)
  adapter.arm_crash_point(@cstore.CrashPoint::BeforeJournalWrite)
  match writer.publish(b1.sealed_block) {
    @cexec.PublishOutcome::CrashBeforeWrite(..) => ()
    other => fail("expected CrashBeforeWrite, got " + @debug.to_string(other))
  }
  assert_eq(writer.apply_count(), 0)
  assert_eq(adapter.smt_root(), genesis_smt_root)

  // 2. Transient SQLITE_BUSY at adapter boundary
  adapter.arm_crash_point(@cstore.CrashPoint::SqliteBusyActiveTx)
  match writer.publish(b1.sealed_block) {
    @cexec.PublishOutcome::TransientBusy(..) => ()
    other => fail("expected TransientBusy, got " + @debug.to_string(other))
  }
  assert_eq(writer.apply_count(), 0)
  assert_eq(adapter.smt_root(), genesis_smt_root)

  // 3. SyncFailure + recovery preserves genesis root
  adapter.arm_crash_point(@cstore.CrashPoint::SyncError)
  match writer.publish(b1.sealed_block) {
    @cexec.PublishOutcome::SyncFailure(..) => ()
    other => fail("expected SyncFailure, got " + @debug.to_string(other))
  }
  let (rec_old, recovered_root_old) = adapter.recover_after_crash().unwrap()
  assert_eq(rec_old.outcome, @cstore.RecoveryOutcome::RecoveredOldState)
  assert_eq(recovered_root_old, genesis_smt_root)
  assert_eq(writer.apply_count(), 0)

  // 4. Fail-after-commit lost ack (AfterPublishBeforeAck) -> durable commit landed once!
  adapter.arm_crash_point(@cstore.CrashPoint::AfterPublishBeforeAck)
  match writer.publish(b1.sealed_block) {
    @cexec.PublishOutcome::AmbiguousCommitLostAck(block_id~) =>
      assert_eq(block_id, b1.sealed_block.block_id())
    other =>
      fail("expected AmbiguousCommitLostAck, got " + @debug.to_string(other))
  }
  assert_eq(writer.apply_count(), 1)
  let b1_smt_root = adapter.smt_root()
  assert_true(b1_smt_root != genesis_smt_root)
  let (rec_new, recovered_root_new) = adapter.recover_after_crash().unwrap()
  assert_eq(rec_new.outcome, @cstore.RecoveryOutcome::RecoveredNewState)
  assert_eq(recovered_root_new, b1_smt_root)

  // 5. Idempotent retry of exact SealedBlock resolves without second application!
  match writer.publish(b1.sealed_block) {
    @cexec.PublishOutcome::Published(cb) => {
      assert_true(cb.is_idempotent_replay())
      assert_eq(cb.state_root(), b1.sealed_block.state_root())
      assert_eq(cb.receipt_root(), b1.sealed_block.receipt_root())
    }
    other =>
      fail("expected idempotent Published, got " + @debug.to_string(other))
  }
  assert_eq(writer.apply_count(), 1)

  // 6. Stale-parent rejection for a distinct block built against genesis snap0
  let stale_b = execute_and_seal_real_block(
    keys,
    snap0,
    1L,
    101L,
    2,
    99,
    "stale-other",
    "none",
    sched_rng,
  ).unwrap()
  match writer.publish(stale_b.sealed_block) {
    @cexec.PublishOutcome::Rejected(@ct.ProtocolErrorCode::StaleParent) => ()
    other => fail("expected StaleParent, got " + @debug.to_string(other))
  }
  assert_eq(writer.apply_count(), 1)

  // 7. Concurrent snapshot isolation + depth-256 SMT proof verification
  let alice_k = v030_utf8_encode(@cexec.account_key("alice"))
  let (old_alice_raw, old_proof) = smt_snap0.read_verified(alice_k).unwrap()
  let old_alice = @cexec.decode_account_record(old_alice_raw.unwrap()).unwrap()
  assert_eq(old_alice.balance, 1000000L)
  assert_eq(old_alice.nonce, 0L)
  // Genesis proof validates against genesis SMT root and FAILS against Block 1 SMT root!
  assert_eq(
    @cstore.verify_smt_proof(genesis_smt_root, old_proof),
    Ok(old_alice_raw),
  )
  assert_eq(
    @cstore.verify_smt_proof(b1_smt_root, old_proof),
    Err(@ct.ProtocolErrorCode::InvalidProof),
  )

  // Live store proof validates against Block 1 SMT root with updated balance/nonce!
  let (new_alice_raw, new_proof) = adapter.auth_store
    .read_verified(alice_k)
    .unwrap()
  let new_alice = @cexec.decode_account_record(new_alice_raw.unwrap()).unwrap()
  assert_true(new_alice.balance < 1000000L)
  assert_eq(new_alice.nonce, 1L)
  assert_eq(
    @cstore.verify_smt_proof(b1_smt_root, new_proof),
    Ok(new_alice_raw),
  )
  assert_eq(
    adapter.verify_smt_state_parity(b1.sealed_block.final_store_snapshot()),
    Ok(b1_smt_root),
  )
  assert_true(adapter.auth_store.close_snapshot(smt_snap0.snapshot_id))
}
