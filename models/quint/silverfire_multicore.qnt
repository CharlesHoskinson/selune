// Selune Safe Multicore Architecture Formal Quint Model (`SCR-024`..`SCR-035`, `SFC-014`..`SFC-016`, `SFC-031`, `SFC-038`).
//
// Models the persistent Linux `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)`
// + `execveat` verification-only worker pool, monotonic epoch fencing, poison-initialized
// slot tables, confirmed pidfd quiescence on cancel/timeout/crash (`waitid(P_PIDFD, ...,
// WEXITED | WNOHANG | __WALL)` + `PIDFD_GET_INFO`), pidfd-only `pidfd_send_signal`
// signaling, typed `ENOSYS`/`EPERM`/`EINVAL` route unavailability with explicit
// `route=serial` opt-in, W-invariant canonical merge, hostile-worker reply rejection,
// adversarial lying-worker parent re-verification (`E4`), transient reap failures with
// orphan tracking (`osAlive`, `MED-02`), and strict secret custody isolation.
//
// Modules in this file:
// - `silverfire_multicore_core`      : parametric batch/epoch state machine with 8 mutant flags
// - `silverfire_multicore`           : clean instance (all 8 mutant flags false), 7 invariants,
//                                      6 positive witnesses (+ negated helpers), and `quint test` runs
// - `MTM1` .. `MTM8`                 : in-file batch/epoch mutant aliases (standalone files live in
//                                      `models/quint/silverfire_multicore_mutants/mtm1..mtm8`)
// - `silverfire_worker_ownership_core` : finite Linux worker ownership model (`SFC-014..016, 031, 038`)
// - `silverfire_worker_ownership`    : clean Apalache-verified instance (5 invariants, `invOwnershipAll`)
// - `MTM9_SigchldWaitClassSteal`, `MTM10_DelayedPidfdChurn`,
//   `MTM11_NumericPidReuseKill`, `MTM12_SilentFallbackOnEnosys` : <= 5-step negative-control mutants

module silverfire_multicore_core {
  const MUT_ALLOW_DUP_OR_POISON_COMMIT : bool
  const MUT_ACCEPT_STALE_EPOCH : bool
  const MUT_RETURN_BEFORE_REAP : bool
  const MUT_WORKER_DEAD_FAKE_REJECT : bool
  const MUT_COMPLETION_ORDER_MERGE : bool
  const MUT_DISPATCH_SECRET_TO_WORKER : bool
  const MUT_SKIP_PARENT_REVERIFY : bool
  const MUT_SKIP_REAP_RETRY : bool

  type WorkerState =
    | Idle
    | Ready
    | Busy
    | Dead
    | Reaped

  type SlotState =
    | Poison
    | Assigned({ worker: int, epoch: int })
    | Done({ verdict: int, epoch: int })

  type BatchOutcome =
    | Running
    | Committed({ firstErr: int, digest: int })
    | FailedWorkerLost
    | FailedTimeout
    | FailedCancelled

  type ReplyMsg = {
    worker: int,
    epoch: int,
    slot: int,
    verdict: int
  }

  pure val WORKERS : Set[int] = Set(1, 2, 3)
  pure val SLOTS : Set[int] = Set(0, 1, 2)
  pure val TEMPLATES : Set[int] = Set(0, 1, 2)
  pure val SECRET_KEYS : Set[int] = Set(101, 102)
  pure val HOSTILE_VERDICTS : Set[int] = Set(-1, 0, 5, 7, 9, 99)
  pure val MAX_EPOCHS : int = 8

  // Deterministic serial verification oracle for each batch template:
  //   template 0: all valid       [0, 0, 0] -> first_error = -1
  //   template 1: error at slot 2 [0, 0, 7] -> first_error =  2
  //   template 2: errors at 0 & 2 [5, 0, 9] -> first_error =  0 (sensitive to arrival order!)
  pure def serialVerdict(tmpl: int, s: int): int =
    if (tmpl == 0) 0
    else if (tmpl == 1) (if (s == 2) 7 else 0)
    else (if (s == 0) 5 else if (s == 2) 9 else 0)

  pure def serialFirstError(tmpl: int): int =
    if (tmpl == 0) -1
    else if (tmpl == 1) 2
    else 0

  // Exact rolling canonical digest over ordered verdicts `(v0, v1, v2)` (zero magic offsets).
  pure def foldDigest(v0: int, v1: int, v2: int): int =
    (v0 * 31 + v1) * 31 + v2

  pure def serialCanonicalDigest(tmpl: int): int =
    foldDigest(
      serialVerdict(tmpl, 0),
      serialVerdict(tmpl, 1),
      serialVerdict(tmpl, 2)
    )

  pure def slotVerdictOrNeg(st: SlotState): int =
    match st {
      | Done(rec) => rec.verdict
      | _ => -1
    }

  pure def slotIsDone(st: SlotState): bool =
    match st {
      | Done(_) => true
      | _ => false
    }

  pure def slotEpochValid(st: SlotState, curEpoch: int): bool =
    match st {
      | Poison => true
      | Assigned(rec) => rec.epoch == curEpoch
      | Done(rec) => rec.epoch == curEpoch and rec.verdict >= 0
    }

  pure def slotIsAssignedTo(st: SlotState, w: int, ep: int): bool =
    match st {
      | Assigned(rec) => rec.worker == w and rec.epoch == ep
      | _ => false
    }

  pure def canonicalFirstErrorFromSlots(slots: int -> SlotState): int =
    if (slotVerdictOrNeg(slots.get(0)) > 0) 0
    else if (slotVerdictOrNeg(slots.get(1)) > 0) 1
    else if (slotVerdictOrNeg(slots.get(2)) > 0) 2
    else -1

  pure def canonicalDigestFromSlots(slots: int -> SlotState): int =
    foldDigest(
      slotVerdictOrNeg(slots.get(0)),
      slotVerdictOrNeg(slots.get(1)),
      slotVerdictOrNeg(slots.get(2))
    )

  pure def workerIsQuiescent(ws: WorkerState): bool =
    ws == Idle or ws == Reaped

  var workers : int -> WorkerState
  var osAlive : int -> bool
  var epoch : int
  var activeBatch : bool
  var batchTemplate : int
  var workerCount : int
  var chunk_cursor : int
  var slot_state : int -> SlotState
  var slot_write_count : int -> int
  var pending_replies : Set[ReplyMsg]
  var committed_root : int
  var committed_first_error : int
  var outcome : BatchOutcome
  var quiescent : bool
  var cancelling : str
  var arrival_first_err : int
  var arrival_digest_acc : int
  var worker_died_in_batch : bool
  var secret_custody_keys : Set[int]
  var worker_inputs_seen : Set[int]
  var commit_count : int
  var timeout_quiesce_count : int
  var worker_lost_count : int
  var stale_dropped_count : int
  var hostile_rejected_count : int
  var lying_rejected_count : int
  var reap_retry_count : int

  val poisonSlotTable : int -> SlotState = SLOTS.mapBy(_ => Poison)
  val zeroWriteCounts : int -> int = SLOTS.mapBy(_ => 0)

  action init = all {
    workers' = WORKERS.mapBy(_ => Idle),
    osAlive' = WORKERS.mapBy(_ => false),
    epoch' = 0,
    activeBatch' = false,
    batchTemplate' = 0,
    workerCount' = 1,
    chunk_cursor' = 0,
    slot_state' = poisonSlotTable,
    slot_write_count' = zeroWriteCounts,
    pending_replies' = Set(),
    committed_root' = -1,
    committed_first_error' = -2,
    outcome' = Running,
    quiescent' = true,
    cancelling' = "none",
    arrival_first_err' = -1,
    arrival_digest_acc' = 0,
    worker_died_in_batch' = false,
    secret_custody_keys' = SECRET_KEYS,
    worker_inputs_seen' = Set(),
    commit_count' = 0,
    timeout_quiesce_count' = 0,
    worker_lost_count' = 0,
    stale_dropped_count' = 0,
    hostile_rejected_count' = 0,
    lying_rejected_count' = 0,
    reap_retry_count' = 0,
  }

  // Pre-seeded compact reachable initial state for MTM5 (`V032-H-041` <= 5 transitions):
  // Exact state reached after `init -> spawnPoolAndOpenBatch(3, 2) -> dispatchSlot(1..3)`.
  // Satisfies `invAll`; MTM5 violates `InvCanonicalMergeMatchesSerial` in 4 transitions
  // (3 out-of-order replies + `commitBatch`).
  action initCompactMtm5 = all {
    workers' = Map(1 -> Busy, 2 -> Busy, 3 -> Busy),
    osAlive' = Map(1 -> true, 2 -> true, 3 -> true),
    epoch' = 1,
    activeBatch' = true,
    batchTemplate' = 2,
    workerCount' = 3,
    chunk_cursor' = 3,
    slot_state' = Map(
      0 -> Assigned({ worker: 1, epoch: 1 }),
      1 -> Assigned({ worker: 2, epoch: 1 }),
      2 -> Assigned({ worker: 3, epoch: 1 })
    ),
    slot_write_count' = zeroWriteCounts,
    pending_replies' = Set(
      { worker: 1, epoch: 1, slot: 0, verdict: 5 },
      { worker: 2, epoch: 1, slot: 1, verdict: 0 },
      { worker: 3, epoch: 1, slot: 2, verdict: 9 }
    ),
    committed_root' = -1,
    committed_first_error' = -2,
    outcome' = Running,
    quiescent' = false,
    cancelling' = "none",
    arrival_first_err' = -1,
    arrival_digest_acc' = 0,
    worker_died_in_batch' = false,
    secret_custody_keys' = SECRET_KEYS,
    worker_inputs_seen' = Set(0, 1, 2),
    commit_count' = 0,
    timeout_quiesce_count' = 0,
    worker_lost_count' = 0,
    stale_dropped_count' = 0,
    hostile_rejected_count' = 0,
    lying_rejected_count' = 0,
    reap_retry_count' = 0,
  }

  // Pre-seeded compact reachable initial state for MTM7 (`V032-H-041` <= 5 transitions):
  // Exact state reached after `init -> spawnPoolAndOpenBatch(2, 1) -> dispatchSlot(1..2)
  // -> receiveCurrentReply(slot 0, slot 1) -> dispatchSlot(1)` (slot 2 in flight, verdict 7).
  // Satisfies `invAll`; MTM7 violates `InvCanonicalMergeMatchesSerial` in 2 transitions
  // (`lyingReply` + `commitBatch`).
  action initCompactMtm7 = all {
    workers' = Map(1 -> Busy, 2 -> Ready, 3 -> Idle),
    osAlive' = Map(1 -> true, 2 -> true, 3 -> false),
    epoch' = 1,
    activeBatch' = true,
    batchTemplate' = 1,
    workerCount' = 2,
    chunk_cursor' = 3,
    slot_state' = Map(
      0 -> Done({ verdict: 0, epoch: 1 }),
      1 -> Done({ verdict: 0, epoch: 1 }),
      2 -> Assigned({ worker: 1, epoch: 1 })
    ),
    slot_write_count' = Map(0 -> 1, 1 -> 1, 2 -> 0),
    pending_replies' = Set(
      { worker: 1, epoch: 1, slot: 2, verdict: 7 }
    ),
    committed_root' = -1,
    committed_first_error' = -2,
    outcome' = Running,
    quiescent' = false,
    cancelling' = "none",
    arrival_first_err' = -1,
    arrival_digest_acc' = 0,
    worker_died_in_batch' = false,
    secret_custody_keys' = SECRET_KEYS,
    worker_inputs_seen' = Set(0, 1, 2),
    commit_count' = 0,
    timeout_quiesce_count' = 0,
    worker_lost_count' = 0,
    stale_dropped_count' = 0,
    hostile_rejected_count' = 0,
    lying_rejected_count' = 0,
    reap_retry_count' = 0,
  }

  // Spawn W in {1, 2, 3} verification-only workers via posix_spawn + exec and open a batch.
  action spawnPoolAndOpenBatch(wCount: int, tmpl: int): bool = all {
    quiescent,
    not(activeBatch),
    cancelling == "none",
    epoch < MAX_EPOCHS,
    wCount >= 1 and wCount <= 3,
    TEMPLATES.contains(tmpl),
    WORKERS.forall(w => workerIsQuiescent(workers.get(w))),
    workers' = WORKERS.mapBy(w => if (w <= wCount) Ready else Idle),
    osAlive' = WORKERS.mapBy(w => w <= wCount),
    epoch' = epoch + 1,
    activeBatch' = true,
    batchTemplate' = tmpl,
    workerCount' = wCount,
    chunk_cursor' = 0,
    slot_state' = poisonSlotTable,
    slot_write_count' = zeroWriteCounts,
    pending_replies' = pending_replies,
    committed_root' = -1,
    committed_first_error' = -2,
    outcome' = Running,
    quiescent' = false,
    cancelling' = "none",
    arrival_first_err' = -1,
    arrival_digest_acc' = 0,
    worker_died_in_batch' = false,
    secret_custody_keys' = secret_custody_keys,
    worker_inputs_seen' = worker_inputs_seen,
    commit_count' = commit_count,
    timeout_quiesce_count' = timeout_quiesce_count,
    worker_lost_count' = worker_lost_count,
    stale_dropped_count' = stale_dropped_count,
    hostile_rejected_count' = hostile_rejected_count,
    lying_rejected_count' = lying_rejected_count,
    reap_retry_count' = reap_retry_count,
  }

  // Reuse an already-warm persistent pool for a subsequent batch epoch.
  action openNextBatchOnWarmPool(tmpl: int): bool = all {
    not(quiescent),
    not(activeBatch),
    cancelling == "none",
    epoch < MAX_EPOCHS,
    TEMPLATES.contains(tmpl),
    WORKERS.exists(w => workers.get(w) == Ready),
    WORKERS.forall(w => workers.get(w) == Ready or workerIsQuiescent(workers.get(w))),
    workers' = workers,
    osAlive' = osAlive,
    epoch' = epoch + 1,
    activeBatch' = true,
    batchTemplate' = tmpl,
    workerCount' = workerCount,
    chunk_cursor' = 0,
    slot_state' = poisonSlotTable,
    slot_write_count' = zeroWriteCounts,
    pending_replies' = pending_replies,
    committed_root' = -1,
    committed_first_error' = -2,
    outcome' = Running,
    quiescent' = false,
    cancelling' = "none",
    arrival_first_err' = -1,
    arrival_digest_acc' = 0,
    worker_died_in_batch' = false,
    secret_custody_keys' = secret_custody_keys,
    worker_inputs_seen' = worker_inputs_seen,
    commit_count' = commit_count,
    timeout_quiesce_count' = timeout_quiesce_count,
    worker_lost_count' = worker_lost_count,
    stale_dropped_count' = stale_dropped_count,
    hostile_rejected_count' = hostile_rejected_count,
    lying_rejected_count' = lying_rejected_count,
    reap_retry_count' = reap_retry_count,
  }

  // Dispatch the next public slot chunk to a Ready verification worker.
  action dispatchSlot(w: int): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    WORKERS.contains(w),
    workers.get(w) == Ready,
    chunk_cursor < 3,
    slot_state.get(chunk_cursor) == Poison,
    val s = chunk_cursor
    val v = serialVerdict(batchTemplate, s)
    val dispatchedInput = if (MUT_DISPATCH_SECRET_TO_WORKER) 101 else s
    val msg : ReplyMsg = {
      worker: w,
      epoch: epoch,
      slot: s,
      verdict: v
    }
    all {
      workers' = workers.set(w, Busy),
      osAlive' = osAlive,
      chunk_cursor' = s + 1,
      slot_state' = slot_state.set(s, Assigned({ worker: w, epoch: epoch })),
      pending_replies' = pending_replies.union(Set(msg)),
      worker_inputs_seen' = worker_inputs_seen.union(Set(dispatchedInput)),
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      slot_write_count' = slot_write_count,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Receive an honest in-flight reply frame for the current active epoch.
  action receiveCurrentReply(msg: ReplyMsg): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    pending_replies.contains(msg),
    msg.epoch == epoch,
    msg.verdict >= 0,
    workers.get(msg.worker) == Busy,
    slotIsAssignedTo(slot_state.get(msg.slot), msg.worker, epoch),
    val nextArrivalErr =
      if (arrival_first_err == -1 and msg.verdict != 0) msg.slot
      else arrival_first_err
    val nextArrivalDigest = arrival_digest_acc * 31 + msg.verdict
    all {
      workers' = workers.set(msg.worker, Ready),
      osAlive' = osAlive,
      slot_state' = slot_state.set(msg.slot, Done({ verdict: msg.verdict, epoch: msg.epoch })),
      slot_write_count' = slot_write_count.set(msg.slot, slot_write_count.get(msg.slot) + 1),
      pending_replies' = pending_replies.exclude(Set(msg)),
      arrival_first_err' = nextArrivalErr,
      arrival_digest_acc' = nextArrivalDigest,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Adversarial lying worker (`E4`, `C8(4)`): a legitimately leased Busy worker
  // returns a well-formed forged OK verdict (`0`) for a slot whose real serial
  // verdict is non-zero (`msg.verdict != 0`).
  // - Clean (`MUT_SKIP_PARENT_REVERIFY = false`): parent re-verifies every claimed
  //   OK verdict, detects the mismatch against `serialVerdict`, rejects the frame,
  //   and fails the batch closed by marking the compromised worker Dead (still
  //   requiring OS reap before quiescent exit).
  // - Mutant MTM7 (`MUT_SKIP_PARENT_REVERIFY = true`): parent blindly accepts the
  //   forged OK verdict into `slot_state`, violating `InvCanonicalMergeMatchesSerial`.
  action lyingReply(msg: ReplyMsg): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    pending_replies.contains(msg),
    msg.epoch == epoch,
    msg.verdict != 0,
    workers.get(msg.worker) == Busy,
    slotIsAssignedTo(slot_state.get(msg.slot), msg.worker, epoch),
    if (MUT_SKIP_PARENT_REVERIFY) all {
      workers' = workers.set(msg.worker, Ready),
      osAlive' = osAlive,
      slot_state' = slot_state.set(msg.slot, Done({ verdict: 0, epoch: msg.epoch })),
      slot_write_count' = slot_write_count.set(msg.slot, slot_write_count.get(msg.slot) + 1),
      pending_replies' = pending_replies.exclude(Set(msg)),
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc * 31,
      worker_died_in_batch' = worker_died_in_batch,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      reap_retry_count' = reap_retry_count,
    } else all {
      // Parent re-verifies forged OK (`0 != serialVerdict(batchTemplate, msg.slot)`) -> fail closed!
      serialVerdict(batchTemplate, msg.slot) != 0,
      workers' = workers.set(msg.worker, Dead),
      osAlive' = osAlive,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies.exclude(Set(msg)),
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = true,
      hostile_rejected_count' = hostile_rejected_count + 1,
      lying_rejected_count' = lying_rejected_count + 1,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Handle a late/stale in-flight wire reply whose epoch != current epoch.
  action receiveStaleReply(msg: ReplyMsg): bool = all {
    pending_replies.contains(msg),
    msg.epoch != epoch,
    if (MUT_ACCEPT_STALE_EPOCH) all {
      // MTM2 bug: accepts stale-epoch frame directly into `slot_state` with its old epoch.
      slot_state' = slot_state.set(msg.slot, Done({ verdict: msg.verdict, epoch: msg.epoch })),
      pending_replies' = pending_replies.exclude(Set(msg)),
      stale_dropped_count' = stale_dropped_count,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_write_count' = slot_write_count,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    } else all {
      pending_replies' = pending_replies.exclude(Set(msg)),
      stale_dropped_count' = stale_dropped_count + 1,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Nondeterministic hostile/faulty worker reply frame:
  // injects wrong-lease worker ID, duplicate reply for an already-Done slot,
  // stale epoch (`repEpoch != epoch`), or malformed status (`verdict < 0`).
  // Clean model rejects EVERY hostile reply without mutating `slot_state`.
  action receiveHostileReply(w: int, repEpoch: int, s: int, verdict: int): bool = all {
    WORKERS.contains(w),
    SLOTS.contains(s),
    HOSTILE_VERDICTS.contains(verdict),
    repEpoch >= 0 and repEpoch <= epoch,
    // Strictly hostile/unsolicited (not a valid current assigned reply):
    (
      repEpoch != epoch or
      verdict < 0 or
      not(activeBatch) or
      cancelling != "none" or
      outcome != Running or
      workers.get(w) != Busy or
      not(slotIsAssignedTo(slot_state.get(s), w, epoch))
    ),
    if (
      MUT_ALLOW_DUP_OR_POISON_COMMIT and
      activeBatch and
      cancelling == "none" and
      outcome == Running and
      repEpoch == epoch and
      verdict >= 0 and
      slotIsDone(slot_state.get(s))
    ) all {
      // MTM1 real bug: fails to reject duplicate reply on an already-Done slot (+1 real write).
      slot_state' = slot_state.set(s, Done({ verdict: verdict, epoch: repEpoch })),
      slot_write_count' = slot_write_count.set(s, slot_write_count.get(s) + 1),
      hostile_rejected_count' = hostile_rejected_count,
      stale_dropped_count' = stale_dropped_count,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    } else if (
      MUT_ACCEPT_STALE_EPOCH and
      repEpoch != epoch and
      repEpoch >= 1 and
      verdict >= 0
    ) all {
      // MTM2 real bug: fails to reject stale-epoch reply frame, writing old epoch into slot_state.
      slot_state' = slot_state.set(s, Done({ verdict: verdict, epoch: repEpoch })),
      hostile_rejected_count' = hostile_rejected_count,
      stale_dropped_count' = stale_dropped_count,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    } else all {
      // Clean fail-closed rejection: drop hostile frame without touching slot_state or workers.
      hostile_rejected_count' = hostile_rejected_count + 1,
      stale_dropped_count' = stale_dropped_count + (if (repEpoch != epoch) 1 else 0),
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Worker crashes unexpectedly mid-batch (SIGKILL / EOF / OOM).
  // Process remains unreaped in OS (`osAlive[w]` stays true) until `reapDeadWorker`.
  action workerCrash(w: int): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    WORKERS.contains(w),
    workers.get(w) == Ready or workers.get(w) == Busy,
    workers' = workers.set(w, Dead),
    osAlive' = osAlive,
    worker_died_in_batch' = true,
    epoch' = epoch,
    activeBatch' = activeBatch,
    batchTemplate' = batchTemplate,
    workerCount' = workerCount,
    chunk_cursor' = chunk_cursor,
    slot_state' = slot_state,
    slot_write_count' = slot_write_count,
    pending_replies' = pending_replies,
    committed_root' = committed_root,
    committed_first_error' = committed_first_error,
    outcome' = outcome,
    quiescent' = quiescent,
    cancelling' = cancelling,
    arrival_first_err' = arrival_first_err,
    arrival_digest_acc' = arrival_digest_acc,
    secret_custody_keys' = secret_custody_keys,
    worker_inputs_seen' = worker_inputs_seen,
    commit_count' = commit_count,
    timeout_quiesce_count' = timeout_quiesce_count,
    worker_lost_count' = worker_lost_count,
    stale_dropped_count' = stale_dropped_count,
    hostile_rejected_count' = hostile_rejected_count,
    lying_rejected_count' = lying_rejected_count,
    reap_retry_count' = reap_retry_count,
  }

  // Mutant MTM4 only: converts a Dead worker into a fake crypto rejection and commits!
  action mutantFakeRejectOnDeadWorker: bool = all {
    MUT_WORKER_DEAD_FAKE_REJECT,
    activeBatch,
    worker_died_in_batch,
    WORKERS.exists(w => workers.get(w) == Dead),
    val fakeSlots = SLOTS.mapBy(s =>
      if (slotIsDone(slot_state.get(s))) slot_state.get(s)
      else Done({ verdict: 99, epoch: epoch })
    )
    val fakeFirstErr = canonicalFirstErrorFromSlots(fakeSlots)
    val fakeDigest = canonicalDigestFromSlots(fakeSlots)
    all {
      slot_state' = fakeSlots,
      slot_write_count' = SLOTS.mapBy(_ => 1),
      committed_root' = fakeDigest,
      committed_first_error' = fakeFirstErr,
      outcome' = Committed({ firstErr: fakeFirstErr, digest: fakeDigest }),
      activeBatch' = false,
      commit_count' = commit_count + 1,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      pending_replies' = pending_replies,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Commit the slot-ordered canonical batch receipt once every slot is Done and zero workers died.
  action commitBatch: bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    not(worker_died_in_batch),
    WORKERS.forall(w => workers.get(w) != Dead),
    if (MUT_ALLOW_DUP_OR_POISON_COMMIT) true
    else SLOTS.forall(s => slotIsDone(slot_state.get(s))),
    val firstErr =
      if (MUT_COMPLETION_ORDER_MERGE) arrival_first_err
      else canonicalFirstErrorFromSlots(slot_state)
    val digest =
      if (MUT_COMPLETION_ORDER_MERGE) arrival_digest_acc
      else canonicalDigestFromSlots(slot_state)
    all {
      committed_root' = digest,
      committed_first_error' = firstErr,
      outcome' = Committed({ firstErr: firstErr, digest: digest }),
      activeBatch' = false,
      commit_count' = commit_count + 1,
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Initiate abort due to deadline expiry, explicit cancel, or detected dead worker:
  // revokes epoch, poisons in-flight slot table, and kills all remaining live workers.
  action initiateAbort(reason: str): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    epoch < MAX_EPOCHS,
    reason == "timeout" or reason == "cancel" or (reason == "worker_lost" and worker_died_in_batch),
    val killedWorkers = WORKERS.mapBy(w =>
      if (workers.get(w) == Ready or workers.get(w) == Busy) Dead else workers.get(w)
    )
    if (MUT_RETURN_BEFORE_REAP and (reason == "timeout" or reason == "cancel")) all {
      // MTM3 real bug: returns FailedTimeout/FailedCancelled while Dead workers remain unreaped!
      workers' = killedWorkers,
      osAlive' = osAlive,
      epoch' = epoch + 1,
      slot_state' = poisonSlotTable,
      slot_write_count' = zeroWriteCounts,
      activeBatch' = false,
      outcome' = if (reason == "timeout") FailedTimeout else FailedCancelled,
      quiescent' = false,
      cancelling' = "none",
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    } else all {
      workers' = killedWorkers,
      osAlive' = osAlive,
      epoch' = epoch + 1,
      slot_state' = poisonSlotTable,
      slot_write_count' = zeroWriteCounts,
      cancelling' = reason,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = false,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Reap a single Dead worker via successful waitpid: clears OS process liveness `osAlive[w]`.
  action reapDeadWorker(w: int): bool = all {
    cancelling != "none",
    WORKERS.contains(w),
    workers.get(w) == Dead,
    workers' = workers.set(w, Reaped),
    osAlive' = osAlive.set(w, false),
    epoch' = epoch,
    activeBatch' = activeBatch,
    batchTemplate' = batchTemplate,
    workerCount' = workerCount,
    chunk_cursor' = chunk_cursor,
    slot_state' = slot_state,
    slot_write_count' = slot_write_count,
    pending_replies' = pending_replies,
    committed_root' = committed_root,
    committed_first_error' = committed_first_error,
    outcome' = outcome,
    quiescent' = quiescent,
    cancelling' = cancelling,
    arrival_first_err' = arrival_first_err,
    arrival_digest_acc' = arrival_digest_acc,
    worker_died_in_batch' = worker_died_in_batch,
    secret_custody_keys' = secret_custody_keys,
    worker_inputs_seen' = worker_inputs_seen,
    commit_count' = commit_count,
    timeout_quiesce_count' = timeout_quiesce_count,
    worker_lost_count' = worker_lost_count,
    stale_dropped_count' = stale_dropped_count,
    hostile_rejected_count' = hostile_rejected_count,
    lying_rejected_count' = lying_rejected_count,
    reap_retry_count' = reap_retry_count,
  }

  // Transient waitpid failure (`EINTR`/`EAGAIN` on a Dead worker, `C8(4)` / `MED-02`):
  // - Clean (`MUT_SKIP_REAP_RETRY = false`): keeps worker `Dead` and `osAlive[w] = true`
  //   so caller must retry `reapDeadWorker(w)` before `finalizeQuiescentExit`.
  // - Mutant MTM8 (`MUT_SKIP_REAP_RETRY = true`): discards reap error and marks
  //   worker `Reaped` while leaving `osAlive[w] = true` (zombie/orphan leak!),
  //   violating `InvNoOrphanWorkers`.
  action reapFails(w: int): bool = all {
    cancelling != "none",
    WORKERS.contains(w),
    workers.get(w) == Dead,
    osAlive.get(w),
    if (MUT_SKIP_REAP_RETRY) all {
      workers' = workers.set(w, Reaped),
      osAlive' = osAlive,
      reap_retry_count' = reap_retry_count,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
    } else all {
      workers' = workers,
      osAlive' = osAlive,
      reap_retry_count' = reap_retry_count + 1,
      epoch' = epoch,
      activeBatch' = activeBatch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      outcome' = outcome,
      quiescent' = quiescent,
      cancelling' = cancelling,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      timeout_quiesce_count' = timeout_quiesce_count,
      worker_lost_count' = worker_lost_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
    }
  }

  // Return typed batch failure ONLY after every worker is confirmed Reaped (or Idle).
  action finalizeQuiescentExit: bool = all {
    cancelling != "none",
    WORKERS.forall(w => workerIsQuiescent(workers.get(w))),
    val finalOutcome =
      if (cancelling == "worker_lost") FailedWorkerLost
      else if (cancelling == "timeout") FailedTimeout
      else FailedCancelled
    all {
      outcome' = finalOutcome,
      activeBatch' = false,
      quiescent' = true,
      cancelling' = "none",
      timeout_quiesce_count' =
        timeout_quiesce_count + (if (cancelling == "timeout" or cancelling == "cancel") 1 else 0),
      worker_lost_count' =
        worker_lost_count + (if (cancelling == "worker_lost") 1 else 0),
      workers' = workers,
      osAlive' = osAlive,
      epoch' = epoch,
      batchTemplate' = batchTemplate,
      workerCount' = workerCount,
      chunk_cursor' = chunk_cursor,
      slot_state' = slot_state,
      slot_write_count' = slot_write_count,
      pending_replies' = pending_replies,
      committed_root' = committed_root,
      committed_first_error' = committed_first_error,
      arrival_first_err' = arrival_first_err,
      arrival_digest_acc' = arrival_digest_acc,
      worker_died_in_batch' = worker_died_in_batch,
      secret_custody_keys' = secret_custody_keys,
      worker_inputs_seen' = worker_inputs_seen,
      commit_count' = commit_count,
      stale_dropped_count' = stale_dropped_count,
      hostile_rejected_count' = hostile_rejected_count,
      lying_rejected_count' = lying_rejected_count,
      reap_retry_count' = reap_retry_count,
    }
  }

  // Clean pool close after a committed batch: kills & reaps all Ready workers.
  action closePoolClean: bool = all {
    not(activeBatch),
    cancelling == "none",
    not(quiescent),
    WORKERS.forall(w => workers.get(w) == Ready or workerIsQuiescent(workers.get(w))),
    workers' = WORKERS.mapBy(w => if (workers.get(w) == Ready) Reaped else workers.get(w)),
    osAlive' = WORKERS.mapBy(_ => false),
    quiescent' = true,
    epoch' = epoch,
    activeBatch' = activeBatch,
    batchTemplate' = batchTemplate,
    workerCount' = workerCount,
    chunk_cursor' = chunk_cursor,
    slot_state' = slot_state,
    slot_write_count' = slot_write_count,
    pending_replies' = pending_replies,
    committed_root' = committed_root,
    committed_first_error' = committed_first_error,
    outcome' = outcome,
    cancelling' = cancelling,
    arrival_first_err' = arrival_first_err,
    arrival_digest_acc' = arrival_digest_acc,
    worker_died_in_batch' = worker_died_in_batch,
    secret_custody_keys' = secret_custody_keys,
    worker_inputs_seen' = worker_inputs_seen,
    commit_count' = commit_count,
    timeout_quiesce_count' = timeout_quiesce_count,
    worker_lost_count' = worker_lost_count,
    stale_dropped_count' = stale_dropped_count,
    hostile_rejected_count' = hostile_rejected_count,
    lying_rejected_count' = lying_rejected_count,
    reap_retry_count' = reap_retry_count,
  }

  // Normal progress vs fault/adversary step split (1-in-4 fault roll):
  // preserves 100% of reachable transitions while ensuring multi-batch warm-pool
  // commits AND every adversarial/reap-failure witness are reached at 20000 x 40.
  action stepNormalProgress = any {
    nondet wCount = oneOf(WORKERS)
    nondet tmpl = oneOf(TEMPLATES)
    spawnPoolAndOpenBatch(wCount, tmpl),

    nondet tmpl = oneOf(TEMPLATES)
    openNextBatchOnWarmPool(tmpl),

    nondet w = oneOf(WORKERS)
    dispatchSlot(w),

    nondet msg = oneOf(pending_replies)
    receiveCurrentReply(msg),

    commitBatch,

    nondet w = oneOf(WORKERS)
    reapDeadWorker(w),

    finalizeQuiescentExit,

    closePoolClean,
  }

  action stepFaultOrAdversary = any {
    nondet lmsg = oneOf(pending_replies)
    lyingReply(lmsg),

    nondet msg = oneOf(pending_replies)
    receiveStaleReply(msg),

    nondet w = oneOf(WORKERS)
    nondet repEpoch = oneOf(0.to(epoch))
    nondet s = oneOf(SLOTS)
    nondet v = oneOf(HOSTILE_VERDICTS)
    receiveHostileReply(w, repEpoch, s, v),

    nondet w = oneOf(WORKERS)
    workerCrash(w),

    mutantFakeRejectOnDeadWorker,

    nondet reason = oneOf(Set("timeout", "cancel", "worker_lost"))
    initiateAbort(reason),

    nondet w = oneOf(WORKERS)
    reapFails(w),
  }

  action step = {
    nondet faultRoll = Set(0, 1, 2, 3).oneOf()
    if (faultRoll == 0)
      stepFaultOrAdversary
    else
      stepNormalProgress
  }

  // ==================== 7 Real-State Safety Invariants ====================

  // 1. Every slot written at most once per epoch; poison slots strictly rejected before commit.
  val InvNoSlotLostOrDuplicated : bool =
    SLOTS.forall(s => slot_write_count.get(s) <= 1) and
    (match outcome {
      | Committed(_) =>
        SLOTS.forall(s => slotIsDone(slot_state.get(s)) and slot_write_count.get(s) == 1)
      | _ => true
    })

  // 2. Every Assigned and Done slot in `slot_state` matches the current batch `epoch`
  //    and carries a non-negative verdict (stale-epoch and malformed frames never enter `slot_state`).
  val InvStaleEpochRejected : bool =
    SLOTS.forall(s => slotEpochValid(slot_state.get(s), epoch))

  // 3. Timeout/cancel/worker-loss NEVER returns until every worker is confirmed Reaped (or Idle).
  val InvConfirmedQuiescenceOnExit : bool =
    match outcome {
      | FailedTimeout => quiescent and WORKERS.forall(w => workerIsQuiescent(workers.get(w)))
      | FailedCancelled => quiescent and WORKERS.forall(w => workerIsQuiescent(workers.get(w)))
      | FailedWorkerLost => quiescent and WORKERS.forall(w => workerIsQuiescent(workers.get(w)))
      | _ => true
    }

  // 4. Any Dead worker forces whole-batch WorkerLost, never partial commit or fake crypto rejection.
  val InvWorkerFaultFailClosed : bool =
    if (worker_died_in_batch)
      (match outcome {
        | Committed(_) => false
        | _ => true
      })
    else true

  // 5. Committed `first_error_slot` and `canonical_digest` equal the serial reference independent of W & order.
  val InvCanonicalMergeMatchesSerial : bool =
    match outcome {
      | Committed(rec) =>
        rec.firstErr == serialFirstError(batchTemplate) and
        rec.digest == serialCanonicalDigest(batchTemplate) and
        committed_first_error == serialFirstError(batchTemplate) and
        committed_root == serialCanonicalDigest(batchTemplate)
      | _ => true
    }

  // 6. Worker inputs contain public data only; signing custody keys are strictly disjoint.
  val InvSecretIsolation : bool =
    worker_inputs_seen.intersect(secret_custody_keys) == Set()

  // 7. No worker marked Idle/Reaped (and no quiescent pool) may remain alive/unreaped in OS (`MED-02`, `CAG-28`).
  val InvNoOrphanWorkers : bool =
    WORKERS.forall(w => workerIsQuiescent(workers.get(w)) implies not(osAlive.get(w))) and
    (quiescent implies WORKERS.forall(w => not(osAlive.get(w))))

  val invAll : bool =
    InvNoSlotLostOrDuplicated and
    InvStaleEpochRejected and
    InvConfirmedQuiescenceOnExit and
    InvWorkerFaultFailClosed and
    InvCanonicalMergeMatchesSerial and
    InvSecretIsolation and
    InvNoOrphanWorkers

  // ==================== 6 Positive Reachability Witnesses ====================

  // W1: Out-of-order parallel completion commits exact serial canonical digest & first_error_slot.
  val witnessParallelCanonicalCommit : bool =
    commit_count >= 1 and
    batchTemplate == 2 and
    committed_first_error == 0 and
    committed_root == serialCanonicalDigest(2)

  // W2: Timeout revokes epoch, achieves confirmed quiescence, and drops stale/hostile replies cleanly.
  val witnessTimeoutQuiescenceAndStaleDrop : bool =
    timeout_quiesce_count >= 1 and
    stale_dropped_count >= 1 and
    hostile_rejected_count >= 1 and
    quiescent

  // W3: Dead worker forces whole-batch FailedWorkerLost with confirmed quiescence.
  val witnessWorkerCrashFailClosed : bool =
    worker_lost_count >= 1 and
    outcome == FailedWorkerLost and
    quiescent

  // W4: Persistent warm pool serves multiple sequential batch epochs cleanly.
  val witnessWarmPoolMultiBatch : bool =
    commit_count >= 2

  // W5: Adversarial lying worker is caught by parent re-verification and failed closed with confirmed quiescence.
  val witnessLyingWorkerCaught : bool =
    lying_rejected_count >= 1 and
    outcome == FailedWorkerLost and
    quiescent

  // W6: Transient waitpid failure retries cleanly until OS process is genuinely reaped and quiescent.
  val witnessReapRetryRecovered : bool =
    reap_retry_count >= 1 and
    quiescent

  // Negated reachability targets for `quint run --invariant=...` non-vacuity checks:
  val noWitnessParallelCommit : bool = not(witnessParallelCanonicalCommit)
  val noWitnessTimeoutStaleDrop : bool = not(witnessTimeoutQuiescenceAndStaleDrop)
  val noWitnessWorkerCrashFailClosed : bool = not(witnessWorkerCrashFailClosed)
  val noWitnessWarmPoolMultiBatch : bool = not(witnessWarmPoolMultiBatch)
  val noWitnessLyingWorkerCaught : bool = not(witnessLyingWorkerCaught)
  val noWitnessReapRetryRecovered : bool = not(witnessReapRetryRecovered)
}

module silverfire_multicore {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*

  // Witness 1: Out-of-order W=3 execution on template 2 (slot 2 finishes BEFORE slot 0!)
  // plus rejected hostile wrong-lease, duplicate, and malformed worker frames.
  run witness1OutOfOrderCanonicalMergeTest =
    init
      .then(spawnPoolAndOpenBatch(3, 2))
      .then(dispatchSlot(1)) // slot 0 (err 5)
      .then(dispatchSlot(2)) // slot 1 (ok 0)
      .then(dispatchSlot(3)) // slot 2 (err 9)
      .then(receiveHostileReply(2, 1, 0, 99))
      .then(receiveHostileReply(3, 1, 2, -1))
      .then(receiveCurrentReply({ worker: 3, epoch: 1, slot: 2, verdict: 9 }))
      .then(receiveHostileReply(3, 1, 2, 0))
      .then(receiveCurrentReply({ worker: 2, epoch: 1, slot: 1, verdict: 0 }))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 5 }))
      .then(commitBatch)
      .expect(
        invAll and
        witnessParallelCanonicalCommit and
        committed_first_error == 0 and
        committed_root == serialCanonicalDigest(2) and
        hostile_rejected_count == 3
      )

  // Witness 2: Timeout revokes epoch, kills & reaps all workers BEFORE returning,
  // and both in-flight stale reply and hostile stale reply from epoch 1 are dropped cleanly.
  run witness2TimeoutQuiescenceAndStaleDropTest =
    init
      .then(spawnPoolAndOpenBatch(2, 1))
      .then(dispatchSlot(1))
      .then(initiateAbort("timeout"))
      .then(reapDeadWorker(1))
      .then(reapDeadWorker(2))
      .then(finalizeQuiescentExit)
      .then(receiveStaleReply({ worker: 1, epoch: 1, slot: 0, verdict: 0 }))
      .then(receiveHostileReply(1, 1, 0, 7))
      .expect(
        invAll and
        witnessTimeoutQuiescenceAndStaleDrop and
        outcome == FailedTimeout and
        quiescent and
        stale_dropped_count == 2 and
        hostile_rejected_count == 1
      )

  // Witness 3: Worker crash mid-batch fails closed with whole-batch FailedWorkerLost
  // after confirmed quiescence (reaping all workers) — never partial commit.
  run witness3WorkerCrashFailClosedTest =
    init
      .then(spawnPoolAndOpenBatch(2, 0))
      .then(dispatchSlot(1))
      .then(dispatchSlot(2))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 0 }))
      .then(workerCrash(2))
      .then(initiateAbort("worker_lost"))
      .then(reapDeadWorker(1))
      .then(reapDeadWorker(2))
      .then(finalizeQuiescentExit)
      .expect(
        invAll and
        witnessWorkerCrashFailClosed and
        commit_count == 0 and
        quiescent
      )

  // Witness 4: Warm persistent pool runs two sequential epochs and closes cleanly.
  run witness4WarmPoolReuseAndCleanCloseTest =
    init
      .then(spawnPoolAndOpenBatch(1, 0))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 0 }))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 1, verdict: 0 }))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 2, verdict: 0 }))
      .then(commitBatch)
      .then(openNextBatchOnWarmPool(1))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 2, slot: 0, verdict: 0 }))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 2, slot: 1, verdict: 0 }))
      .then(dispatchSlot(1))
      .then(receiveCurrentReply({ worker: 1, epoch: 2, slot: 2, verdict: 7 }))
      .then(commitBatch)
      .then(closePoolClean)
      .expect(
        invAll and
        witnessWarmPoolMultiBatch and
        committed_first_error == 2 and
        quiescent
      )

  // Witness 5: Lying worker forging OK on invalid slot 0 (template 2) is caught by parent
  // re-verification, failed closed, and reaped to confirmed quiescence (`E4`, `C8(4)`).
  run witness5LyingWorkerCaughtTest =
    init
      .then(spawnPoolAndOpenBatch(2, 2))
      .then(dispatchSlot(1))
      .then(lyingReply({ worker: 1, epoch: 1, slot: 0, verdict: 5 }))
      .then(initiateAbort("worker_lost"))
      .then(reapDeadWorker(1))
      .then(reapDeadWorker(2))
      .then(finalizeQuiescentExit)
      .expect(
        invAll and
        witnessLyingWorkerCaught and
        commit_count == 0 and
        quiescent
      )

  // Witness 6: Transient waitpid failure retries without marking Dead worker Reaped
  // until real reap succeeds (`C8(4)`, `MED-02`).
  run witness6ReapFailureRetriesCleanlyTest =
    init
      .then(spawnPoolAndOpenBatch(2, 0))
      .then(dispatchSlot(1))
      .then(initiateAbort("timeout"))
      .then(reapFails(1))
      .then(reapDeadWorker(1))
      .then(reapDeadWorker(2))
      .then(finalizeQuiescentExit)
      .expect(
        invAll and
        witnessReapRetryRecovered and
        InvNoOrphanWorkers and
        quiescent
      )
}

// ==================== 8 In-File Mutant Aliases (Standalone Files in silverfire_multicore_mutants/) ====================

module MTM1 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = true,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*
}

module MTM2 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = true,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*
}

module MTM3 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = true,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*
}

module MTM4 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = true,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*
}

module MTM5 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = true,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ) as Core

  action init = Core::initCompactMtm5
  action step = Core::step
  val invAll = Core::invAll
  val InvCanonicalMergeMatchesSerial = Core::InvCanonicalMergeMatchesSerial

  run mtm5CompactInitValidTest =
    init.expect(invAll)

  run mtm5CompactArrivalOrderRefutedIn4StepsTest =
    init
      .then(Core::receiveCurrentReply({ worker: 3, epoch: 1, slot: 2, verdict: 9 }))
      .then(Core::receiveCurrentReply({ worker: 2, epoch: 1, slot: 1, verdict: 0 }))
      .then(Core::receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 5 }))
      .then(Core::commitBatch)
      .expect(not(InvCanonicalMergeMatchesSerial) and not(invAll))
}

module MTM6 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = true,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).*
}

module MTM7 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = true,
    MUT_SKIP_REAP_RETRY = false
  ) as Core

  action init = Core::initCompactMtm7
  action step = Core::step
  val invAll = Core::invAll
  val InvCanonicalMergeMatchesSerial = Core::InvCanonicalMergeMatchesSerial

  run mtm7CompactInitValidTest =
    init.expect(invAll)

  run mtm7CompactLyingWorkerRefutedIn2StepsTest =
    init
      .then(Core::lyingReply({ worker: 1, epoch: 1, slot: 2, verdict: 7 }))
      .then(Core::commitBatch)
      .expect(not(InvCanonicalMergeMatchesSerial) and not(invAll))
}

module MTM8 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = true
  ).*
}

// ============================================================================
// SFC-014..016, 031, 038: Finite Linux Worker Process Ownership Model (L2)
//
// Finite Domain:
//   - OWN_SLOTS = {1, 2}      (2 worker pool slots)
//   - OS_PIDS   = {10, 11}    (2 finite numeric PIDs to model wrap/PID reuse)
//   - MAX_GEN   = 5           (unique monotonic struct pid generations 1..5)
//   - CLONE3_ERRS = {"ENOSYS", "EPERM", "EINVAL"}
//
// Models atomic `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal = 0)` +
// `execveat`, competing default-class host `waitpid(-1, 0)` reaper,
// `SIGCHLD = SIG_IGN` / `SA_NOCLDWAIT`, PID reuse by unrelated OS processes,
// exclusive `pidfd_send_signal` signaling, `waitid(P_PIDFD, ..., WEXITED |
// WNOHANG | __WALL)` + `PIDFD_GET_INFO(PIDFD_INFO_EXIT)` exit confirmation,
// and typed `ENOSYS`/`EPERM`/`EINVAL` unavailability vs explicit `route=serial`.
// ============================================================================

module silverfire_worker_ownership_core {
  const MUT_SIGCHLD_WAIT_CLASS : bool
  const MUT_DELAYED_PIDFD_ACQUIRE : bool
  const MUT_NUMERIC_PID_KILL : bool
  const MUT_SILENT_UNISOLATED_FALLBACK : bool

  type OsProcEntry = {
    alive: bool,
    zombie: bool,
    gen: int,
    isWorker: bool,
    exitClass: str,
    exitRecordedPidfs: bool,
    stolenByHost: bool
  }

  type WorkerSlotEntry = {
    phase: str,
    pid: int,
    pidfdBound: bool,
    pidfdGen: int,
    execDone: bool,
    exitConfirmed: bool
  }

  pure val OWN_SLOTS : Set[int] = Set(1, 2)
  pure val OS_PIDS : Set[int] = Set(10, 11)
  pure val CLONE3_ERRS : Set[str] = Set("ENOSYS", "EPERM", "EINVAL")
  pure val MAX_GEN : int = 5

  pure val emptyOsProc : OsProcEntry = {
    alive: false,
    zombie: false,
    gen: 0,
    isWorker: false,
    exitClass: "none",
    exitRecordedPidfs: false,
    stolenByHost: false
  }

  pure val idleSlot : WorkerSlotEntry = {
    phase: "Idle",
    pid: 0,
    pidfdBound: false,
    pidfdGen: 0,
    execDone: false,
    exitConfirmed: false
  }

  var nextGen : int
  var osProc : int -> OsProcEntry
  var slotState : int -> WorkerSlotEntry
  var hostSigchldIgn : bool
  var explicitSerialCfg : bool
  var activeRoute : str
  var innocentSignaled : bool
  var numericKillCount : int
  var unisolatedFallbackCount : int
  var stolenWorkerCount : int
  var reusedBeforeConfirm : bool
  var confirmedClone3Exits : int
  var hostReaperBlockedCount : int
  var pidfdSignalsSent : int
  var typedRefusalsSeen : Set[str]
  var explicitSerialRuns : int

  action init = all {
    nextGen' = 1,
    osProc' = OS_PIDS.mapBy(_ => emptyOsProc),
    slotState' = OWN_SLOTS.mapBy(_ => idleSlot),
    hostSigchldIgn' = false,
    explicitSerialCfg' = false,
    activeRoute' = "none",
    innocentSignaled' = false,
    numericKillCount' = 0,
    unisolatedFallbackCount' = 0,
    stolenWorkerCount' = 0,
    reusedBeforeConfirm' = false,
    confirmedClone3Exits' = 0,
    hostReaperBlockedCount' = 0,
    pidfdSignalsSent' = 0,
    typedRefusalsSeen' = Set(),
    explicitSerialRuns' = 0,
  }

  // Host flips SIGCHLD = SIG_IGN / SA_NOCLDWAIT disposition at any time.
  action toggleHostSigchldIgn = all {
    hostSigchldIgn' = not(hostSigchldIgn),
    nextGen' = nextGen,
    osProc' = osProc,
    slotState' = slotState,
    explicitSerialCfg' = explicitSerialCfg,
    activeRoute' = activeRoute,
    innocentSignaled' = innocentSignaled,
    numericKillCount' = numericKillCount,
    unisolatedFallbackCount' = unisolatedFallbackCount,
    stolenWorkerCount' = stolenWorkerCount,
    reusedBeforeConfirm' = reusedBeforeConfirm,
    confirmedClone3Exits' = confirmedClone3Exits,
    hostReaperBlockedCount' = hostReaperBlockedCount,
    pidfdSignalsSent' = pidfdSignalsSent,
    typedRefusalsSeen' = typedRefusalsSeen,
    explicitSerialRuns' = explicitSerialRuns,
  }

  // Caller explicitly configures serial verification route (`SFC-016`).
  action configureExplicitSerial = all {
    not(explicitSerialCfg),
    explicitSerialCfg' = true,
    nextGen' = nextGen,
    osProc' = osProc,
    slotState' = slotState,
    hostSigchldIgn' = hostSigchldIgn,
    activeRoute' = activeRoute,
    innocentSignaled' = innocentSignaled,
    numericKillCount' = numericKillCount,
    unisolatedFallbackCount' = unisolatedFallbackCount,
    stolenWorkerCount' = stolenWorkerCount,
    reusedBeforeConfirm' = reusedBeforeConfirm,
    confirmedClone3Exits' = confirmedClone3Exits,
    hostReaperBlockedCount' = hostReaperBlockedCount,
    pidfdSignalsSent' = pidfdSignalsSent,
    typedRefusalsSeen' = typedRefusalsSeen,
    explicitSerialRuns' = explicitSerialRuns,
  }

  // Execute batch on explicit serial route, emitting `route=serial`.
  action runExplicitSerial = all {
    explicitSerialCfg,
    activeRoute' = "serial",
    explicitSerialRuns' = explicitSerialRuns + 1,
    nextGen' = nextGen,
    osProc' = osProc,
    slotState' = slotState,
    hostSigchldIgn' = hostSigchldIgn,
    explicitSerialCfg' = explicitSerialCfg,
    innocentSignaled' = innocentSignaled,
    numericKillCount' = numericKillCount,
    unisolatedFallbackCount' = unisolatedFallbackCount,
    stolenWorkerCount' = stolenWorkerCount,
    reusedBeforeConfirm' = reusedBeforeConfirm,
    confirmedClone3Exits' = confirmedClone3Exits,
    hostReaperBlockedCount' = hostReaperBlockedCount,
    pidfdSignalsSent' = pidfdSignalsSent,
    typedRefusalsSeen' = typedRefusalsSeen,
  }

  // Kernel or seccomp rejects `clone3` with ENOSYS, EPERM, or EINVAL (`SFC-016`).
  // Clean: record typed refusal, zero unisolated fallback, zero automatic serial.
  // Mutant MTM12: silently falls back to unisolated spawn or unconfigured serial.
  action clone3Unavailable(errKind: str): bool = all {
    CLONE3_ERRS.contains(errKind),
    if (MUT_SILENT_UNISOLATED_FALLBACK) all {
      activeRoute' = "serial",
      unisolatedFallbackCount' = unisolatedFallbackCount + 1,
      typedRefusalsSeen' = typedRefusalsSeen,
      nextGen' = nextGen,
      osProc' = osProc,
      slotState' = slotState,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      explicitSerialRuns' = explicitSerialRuns,
    } else all {
      activeRoute' = if (errKind == "ENOSYS") "unavailable_ENOSYS"
                     else if (errKind == "EPERM") "unavailable_EPERM"
                     else "unavailable_EINVAL",
      typedRefusalsSeen' = typedRefusalsSeen.union(Set(errKind)),
      unisolatedFallbackCount' = unisolatedFallbackCount,
      nextGen' = nextGen,
      osProc' = osProc,
      slotState' = slotState,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // Spawn worker in `slot` with numeric OS `pid`:
  // - Clean: atomic `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)` + `execveat`.
  // - MTM9 (`MUT_SIGCHLD_WAIT_CLASS`): SIGCHLD-class exit ownership (`pidfd_spawn` /
  //   non-autoreap `execve` resetting `exit_signal = SIGCHLD`).
  // - MTM10 (`MUT_DELAYED_PIDFD_ACQUIRE`): two-step spawn with unbound pidfd window.
  action spawnWorker(slot: int, pid: int): bool = all {
    OWN_SLOTS.contains(slot),
    OS_PIDS.contains(pid),
    nextGen <= MAX_GEN,
    val cur = slotState.get(slot)
    val pe = osProc.get(pid)
    all {
      cur.phase == "Idle" or cur.phase == "ConfirmedExited",
      not(pe.alive),
      not(pe.zombie),
      val newExitClass = if (MUT_SIGCHLD_WAIT_CLASS) "sigchld" else "autoreap_exit0"
      val newProc : OsProcEntry = {
        alive: true,
        zombie: false,
        gen: nextGen,
        isWorker: true,
        exitClass: newExitClass,
        exitRecordedPidfs: false,
        stolenByHost: false
      }
      val newSlot : WorkerSlotEntry =
        if (MUT_DELAYED_PIDFD_ACQUIRE) {
          phase: "SpawningUnbound",
          pid: pid,
          pidfdBound: false,
          pidfdGen: 0,
          execDone: true,
          exitConfirmed: false
        } else {
          phase: "Running",
          pid: pid,
          pidfdBound: true,
          pidfdGen: nextGen,
          execDone: true,
          exitConfirmed: false
        }
      all {
        nextGen' = nextGen + 1,
        osProc' = osProc.set(pid, newProc),
        slotState' = slotState.set(slot, newSlot),
        activeRoute' = "isolated_clone3",
        hostSigchldIgn' = hostSigchldIgn,
        explicitSerialCfg' = explicitSerialCfg,
        innocentSignaled' = innocentSignaled,
        numericKillCount' = numericKillCount,
        unisolatedFallbackCount' = unisolatedFallbackCount,
        stolenWorkerCount' = stolenWorkerCount,
        reusedBeforeConfirm' = reusedBeforeConfirm,
        confirmedClone3Exits' = confirmedClone3Exits,
        hostReaperBlockedCount' = hostReaperBlockedCount,
        pidfdSignalsSent' = pidfdSignalsSent,
        typedRefusalsSeen' = typedRefusalsSeen,
        explicitSerialRuns' = explicitSerialRuns,
      }
    }
  }

  // Two-step delayed `pidfd_open(pid)` (only reachable under MTM10):
  // binds to whatever process currently occupies numeric `slot.pid` (possibly reused!).
  action delayedPidfdOpen(slot: int): bool = all {
    MUT_DELAYED_PIDFD_ACQUIRE,
    OWN_SLOTS.contains(slot),
    val cur = slotState.get(slot)
    val pe = osProc.get(cur.pid)
    all {
      cur.phase == "SpawningUnbound",
      pe.alive,
      slotState' = slotState.set(slot, {
        phase: "Running",
        pid: cur.pid,
        pidfdBound: true,
        pidfdGen: pe.gen,
        execDone: cur.execDone,
        exitConfirmed: false
      }),
      nextGen' = nextGen,
      osProc' = osProc,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // Admitted worker exits (immediately after exec or during operation):
  // - `autoreap_exit0`: kernel records exit status in pidfs (`exitRecordedPidfs = true`)
  //   and frees the PID table entry immediately (immune to `waitpid(-1)` and `SIG_IGN`).
  // - `sigchld`: if `hostSigchldIgn`, autoreaped and lost (`stolenByHost = true`);
  //   else becomes a SIGCHLD zombie exposed to competing `waitpid(-1, 0)`.
  action workerExits(slot: int): bool = all {
    OWN_SLOTS.contains(slot),
    val cur = slotState.get(slot)
    val pe = osProc.get(cur.pid)
    all {
      cur.phase == "Running" or cur.phase == "SpawningUnbound",
      pe.alive,
      pe.isWorker,
      if (pe.exitClass == "autoreap_exit0") all {
        osProc' = osProc.set(cur.pid, {
          alive: false,
          zombie: false,
          gen: pe.gen,
          isWorker: true,
          exitClass: pe.exitClass,
          exitRecordedPidfs: true,
          stolenByHost: false
        }),
        slotState' = slotState.set(slot, {
          phase: if (cur.phase == "SpawningUnbound") "SpawningUnbound" else "ExitedPendingConfirm",
          pid: cur.pid,
          pidfdBound: cur.pidfdBound,
          pidfdGen: cur.pidfdGen,
          execDone: cur.execDone,
          exitConfirmed: false
        }),
        stolenWorkerCount' = stolenWorkerCount,
      } else if (hostSigchldIgn) all {
        osProc' = osProc.set(cur.pid, {
          alive: false,
          zombie: false,
          gen: pe.gen,
          isWorker: true,
          exitClass: pe.exitClass,
          exitRecordedPidfs: false,
          stolenByHost: true
        }),
        slotState' = slotState.set(slot, {
          phase: "OwnershipLost",
          pid: cur.pid,
          pidfdBound: cur.pidfdBound,
          pidfdGen: cur.pidfdGen,
          execDone: cur.execDone,
          exitConfirmed: false
        }),
        stolenWorkerCount' = stolenWorkerCount + 1,
      } else all {
        osProc' = osProc.set(cur.pid, {
          alive: false,
          zombie: true,
          gen: pe.gen,
          isWorker: true,
          exitClass: pe.exitClass,
          exitRecordedPidfs: false,
          stolenByHost: false
        }),
        slotState' = slotState.set(slot, {
          phase: if (cur.phase == "SpawningUnbound") "SpawningUnbound" else "ExitedPendingConfirm",
          pid: cur.pid,
          pidfdBound: cur.pidfdBound,
          pidfdGen: cur.pidfdGen,
          execDone: cur.execDone,
          exitConfirmed: false
        }),
        stolenWorkerCount' = stolenWorkerCount,
      },
      nextGen' = nextGen,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // Competing host default-class `waitpid(-1, ..., 0)` reaper:
  // - Cannot touch `autoreap_exit0` workers (blocked with `ECHILD`).
  // - Steals any `sigchld`-class zombie worker, defeating exclusive exit ownership!
  action hostDefaultWaitpidSteal(pid: int): bool = all {
    OS_PIDS.contains(pid),
    val pe = osProc.get(pid)
    if (pe.zombie and pe.exitClass == "sigchld") all {
      osProc' = osProc.set(pid, {
        alive: false,
        zombie: false,
        gen: pe.gen,
        isWorker: pe.isWorker,
        exitClass: pe.exitClass,
        exitRecordedPidfs: false,
        stolenByHost: true
      }),
      slotState' = OWN_SLOTS.mapBy(s => {
        val cur = slotState.get(s)
        if (cur.pid == pid and cur.pidfdGen == pe.gen) {
          phase: "OwnershipLost",
          pid: cur.pid,
          pidfdBound: cur.pidfdBound,
          pidfdGen: cur.pidfdGen,
          execDone: cur.execDone,
          exitConfirmed: false
        } else cur
      }),
      stolenWorkerCount' = stolenWorkerCount + 1,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      nextGen' = nextGen,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    } else all {
      // Ordinary waitpid(-1, 0) sees ECHILD on autoreap_exit0 workers!
      pe.exitClass == "autoreap_exit0" and pe.exitRecordedPidfs,
      hostReaperBlockedCount' = hostReaperBlockedCount + 1,
      osProc' = osProc,
      slotState' = slotState,
      stolenWorkerCount' = stolenWorkerCount,
      nextGen' = nextGen,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // OS recycles a free numeric PID for an unrelated innocent host process (`PID churn`).
  // Note: for `autoreap_exit0`, the pool's held `pidfd` STILL retains `exitRecordedPidfs`
  // independently on its `pidfs` inode even if the numeric PID is recycled by the OS!
  action osSpawnUnrelatedOnFreePid(pid: int): bool = all {
    OS_PIDS.contains(pid),
    nextGen <= MAX_GEN,
    val pe = osProc.get(pid)
    all {
      not(pe.alive),
      not(pe.zombie),
      osProc' = osProc.set(pid, {
        alive: true,
        zombie: false,
        gen: nextGen,
        isWorker: false,
        exitClass: "sigchld",
        exitRecordedPidfs: false,
        stolenByHost: false
      }),
      nextGen' = nextGen + 1,
      slotState' = slotState,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // Signal a worker slot (`SFC-031`):
  // - Clean: `pidfd_send_signal` checks exact `struct pid` generation (`pe.gen == cur.pidfdGen`);
  //   if the numeric PID was recycled for an unrelated process, `pidfd_send_signal` returns ESRCH
  //   and NEVER signals the innocent process!
  // - Mutant MTM11 (`MUT_NUMERIC_PID_KILL`): signals numeric `cur.pid` via `kill()`, hitting
  //   an unrelated innocent process occupying `cur.pid` after PID reuse!
  action signalWorker(slot: int): bool = all {
    OWN_SLOTS.contains(slot),
    val cur = slotState.get(slot)
    val pe = osProc.get(cur.pid)
    all {
      cur.phase == "Running" or cur.phase == "ExitedPendingConfirm",
      if (MUT_NUMERIC_PID_KILL) all {
        numericKillCount' = numericKillCount + 1,
        if (pe.alive and (not(pe.isWorker) or pe.gen != cur.pidfdGen)) all {
          innocentSignaled' = true,
          osProc' = osProc.set(cur.pid, {
            alive: false,
            zombie: false,
            gen: pe.gen,
            isWorker: pe.isWorker,
            exitClass: pe.exitClass,
            exitRecordedPidfs: false,
            stolenByHost: false
          }),
          slotState' = slotState,
        } else if (pe.alive) all {
          innocentSignaled' = innocentSignaled,
          osProc' = osProc.set(cur.pid, {
            alive: false,
            zombie: pe.exitClass == "sigchld",
            gen: pe.gen,
            isWorker: true,
            exitClass: pe.exitClass,
            exitRecordedPidfs: pe.exitClass == "autoreap_exit0",
            stolenByHost: false
          }),
          slotState' = slotState.set(slot, {
            phase: "ExitedPendingConfirm",
            pid: cur.pid,
            pidfdBound: cur.pidfdBound,
            pidfdGen: cur.pidfdGen,
            execDone: cur.execDone,
            exitConfirmed: false
          }),
        } else all {
          innocentSignaled' = innocentSignaled,
          osProc' = osProc,
          slotState' = slotState,
        },
        pidfdSignalsSent' = pidfdSignalsSent,
      } else all {
        cur.pidfdBound,
        numericKillCount' = numericKillCount,
        innocentSignaled' = innocentSignaled,
        pidfdSignalsSent' = pidfdSignalsSent + 1,
        if (pe.alive and pe.gen == cur.pidfdGen) all {
          osProc' = osProc.set(cur.pid, {
            alive: false,
            zombie: pe.exitClass == "sigchld",
            gen: pe.gen,
            isWorker: true,
            exitClass: pe.exitClass,
            exitRecordedPidfs: pe.exitClass == "autoreap_exit0",
            stolenByHost: false
          }),
          slotState' = slotState.set(slot, {
            phase: "ExitedPendingConfirm",
            pid: cur.pid,
            pidfdBound: cur.pidfdBound,
            pidfdGen: cur.pidfdGen,
            execDone: cur.execDone,
            exitConfirmed: false
          }),
        } else all {
          // pidfd_send_signal returns ESRCH when bound process already exited,
          // even if numeric `cur.pid` was recycled for an unrelated process!
          osProc' = osProc,
          slotState' = slotState,
        },
      },
      nextGen' = nextGen,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      confirmedClone3Exits' = confirmedClone3Exits,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  // Confirm worker exit via `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)`
  // paired with `PIDFD_GET_INFO(PIDFD_INFO_EXIT)` (`SFC-038`).
  // For `autoreap_exit0`, the `pidfs` inode preserves exit confirmation even if
  // the OS has already recycled the numeric PID!
  action confirmExitPidfd(slot: int): bool = all {
    OWN_SLOTS.contains(slot),
    val cur = slotState.get(slot)
    val pe = osProc.get(cur.pid)
    all {
      cur.phase == "ExitedPendingConfirm",
      cur.pidfdBound,
      if (not(MUT_SIGCHLD_WAIT_CLASS)) all {
        // Owned CLONE_AUTOREAP pidfd ALWAYS holds confirmed exit status in pidfs.
        slotState' = slotState.set(slot, {
          phase: "ConfirmedExited",
          pid: 0,
          pidfdBound: false,
          pidfdGen: 0,
          execDone: true,
          exitConfirmed: true
        }),
        confirmedClone3Exits' = confirmedClone3Exits + 1,
        osProc' = osProc,
      } else if (pe.gen == cur.pidfdGen and pe.zombie and not(pe.stolenByHost)) all {
        slotState' = slotState.set(slot, {
          phase: "ConfirmedExited",
          pid: 0,
          pidfdBound: false,
          pidfdGen: 0,
          execDone: true,
          exitConfirmed: true
        }),
        confirmedClone3Exits' = confirmedClone3Exits + 1,
        osProc' = osProc.set(cur.pid, {
          alive: false,
          zombie: false,
          gen: pe.gen,
          isWorker: true,
          exitClass: pe.exitClass,
          exitRecordedPidfs: false,
          stolenByHost: false
        }),
      } else all {
        slotState' = slotState.set(slot, {
          phase: "OwnershipLost",
          pid: cur.pid,
          pidfdBound: false,
          pidfdGen: 0,
          execDone: cur.execDone,
          exitConfirmed: false
        }),
        confirmedClone3Exits' = confirmedClone3Exits,
        osProc' = osProc,
      },
      nextGen' = nextGen,
      hostSigchldIgn' = hostSigchldIgn,
      explicitSerialCfg' = explicitSerialCfg,
      activeRoute' = activeRoute,
      innocentSignaled' = innocentSignaled,
      numericKillCount' = numericKillCount,
      unisolatedFallbackCount' = unisolatedFallbackCount,
      stolenWorkerCount' = stolenWorkerCount,
      reusedBeforeConfirm' = reusedBeforeConfirm,
      hostReaperBlockedCount' = hostReaperBlockedCount,
      pidfdSignalsSent' = pidfdSignalsSent,
      typedRefusalsSeen' = typedRefusalsSeen,
      explicitSerialRuns' = explicitSerialRuns,
    }
  }

  action step = any {
    toggleHostSigchldIgn,
    configureExplicitSerial,
    runExplicitSerial,
    nondet err = oneOf(CLONE3_ERRS)
    clone3Unavailable(err),
    nondet slot = oneOf(OWN_SLOTS)
    nondet pid = oneOf(OS_PIDS)
    spawnWorker(slot, pid),
    nondet slot = oneOf(OWN_SLOTS)
    delayedPidfdOpen(slot),
    nondet slot = oneOf(OWN_SLOTS)
    workerExits(slot),
    nondet pid = oneOf(OS_PIDS)
    hostDefaultWaitpidSteal(pid),
    nondet pid = oneOf(OS_PIDS)
    osSpawnUnrelatedOnFreePid(pid),
    nondet slot = oneOf(OWN_SLOTS)
    signalWorker(slot),
    nondet slot = oneOf(OWN_SLOTS)
    confirmExitPidfd(slot),
  }

  // ==================== 5 Worker Process Ownership Invariants ====================

  // O1 (`SFC-015`): Every active worker acquires an owned pidfd atomically on creation
  // and its pidfd generation ALWAYS matches the owned worker (never unbound or hijacked).
  val InvAtomicPidfdIdentity : bool =
    OWN_SLOTS.forall(s => {
      val cur = slotState.get(s)
      cur.phase != "SpawningUnbound" and
      ((cur.phase == "Running") implies (
        cur.pidfdBound and
        osProc.get(cur.pid).alive and
        osProc.get(cur.pid).isWorker and
        osProc.get(cur.pid).gen == cur.pidfdGen
      ))
    })

  // O2 (`SFC-014`, `SFC-038`): Under ordinary host `waitpid(-1, 0)` competition or
  // `SIGCHLD = SIG_IGN` / `SA_NOCLDWAIT`, the pool retains exclusive exit ownership.
  val InvExclusiveExitOwnership : bool =
    stolenWorkerCount == 0 and
    OS_PIDS.forall(p => not(osProc.get(p).stolenByHost)) and
    OWN_SLOTS.forall(s => slotState.get(s).phase != "OwnershipLost")

  // O3 (`SFC-031`): All worker signaling uses `pidfd_send_signal`; zero numeric-PID
  // `kill`/`killpg` calls and zero signals ever delivered to unrelated processes.
  val InvPidfdOnlySignaling : bool =
    not(innocentSignaled) and numericKillCount == 0

  // O4 (`SFC-016`): `clone3` unavailability (`ENOSYS`/`EPERM`/`EINVAL`) never silently
  // downgrades to unisolated spawn or automatic serial; `route=serial` requires opt-in.
  val InvRouteIsolationFailClosed : bool =
    unisolatedFallbackCount == 0 and
    ((activeRoute == "serial") implies explicitSerialCfg)

  // O5 (`SFC-038`): Worker slots are never reused before confirmed pidfd exit.
  val InvConfirmedExitBeforeReuse : bool =
    not(reusedBeforeConfirm)

  val invOwnershipAll : bool =
    InvAtomicPidfdIdentity and
    InvExclusiveExitOwnership and
    InvPidfdOnlySignaling and
    InvRouteIsolationFailClosed and
    InvConfirmedExitBeforeReuse
}

module silverfire_worker_ownership {
  import silverfire_worker_ownership_core(
    MUT_SIGCHLD_WAIT_CLASS = false,
    MUT_DELAYED_PIDFD_ACQUIRE = false,
    MUT_NUMERIC_PID_KILL = false,
    MUT_SILENT_UNISOLATED_FALLBACK = false
  ).*

  // Positive witness: atomic clone3 spawn under SIG_IGN, immediate exit, competing
  // waitpid(-1) blocked, PID reused by unrelated process, pidfd_send_signal safe (ESRCH),
  // and confirmed exit via pidfd!
  run witnessClone3SurvivesReaperSigIgnAndPidChurnTest =
    init
      .then(toggleHostSigchldIgn)
      .then(spawnWorker(1, 10))
      .then(workerExits(1))
      .then(hostDefaultWaitpidSteal(10))
      .then(osSpawnUnrelatedOnFreePid(10))
      .then(signalWorker(1))
      .then(confirmExitPidfd(1))
      .expect(
        invOwnershipAll and
        confirmedClone3Exits == 1 and
        hostReaperBlockedCount == 1 and
        pidfdSignalsSent == 1 and
        not(innocentSignaled)
      )

  // Positive witness: typed ENOSYS/EPERM/EINVAL refusals + explicit route=serial opt-in.
  run witnessTypedUnavailableAndExplicitSerialTest =
    init
      .then(clone3Unavailable("ENOSYS"))
      .then(clone3Unavailable("EPERM"))
      .then(clone3Unavailable("EINVAL"))
      .then(configureExplicitSerial)
      .then(runExplicitSerial)
      .expect(
        invOwnershipAll and
        typedRefusalsSeen == Set("ENOSYS", "EPERM", "EINVAL") and
        activeRoute == "serial" and
        explicitSerialRuns == 1
      )
}

// Negative Control MTM9 (<= 3 steps): SIGCHLD wait class (`posix_spawn` / `pidfd_spawn`
// / non-autoreap `execve`) allows competing `waitpid(-1, 0)` to steal exit status.
module MTM9_SigchldWaitClassSteal {
  import silverfire_worker_ownership_core(
    MUT_SIGCHLD_WAIT_CLASS = true,
    MUT_DELAYED_PIDFD_ACQUIRE = false,
    MUT_NUMERIC_PID_KILL = false,
    MUT_SILENT_UNISOLATED_FALLBACK = false
  ).*

  run mtm9CompetingWaitpidStealsIn3StepsTest =
    init
      .then(spawnWorker(1, 10))
      .then(workerExits(1))
      .then(hostDefaultWaitpidSteal(10))
      .expect(not(InvExclusiveExitOwnership) and not(invOwnershipAll))

  run mtm9SigchldIgnAutoreapsIn3StepsTest =
    init
      .then(toggleHostSigchldIgn)
      .then(spawnWorker(1, 10))
      .then(workerExits(1))
      .expect(not(InvExclusiveExitOwnership) and not(invOwnershipAll))
}

// Negative Control MTM10 (<= 4 steps): Delayed two-step `pidfd_open` under PID churn
// binds `pidfd` to an unrelated reused OS process.
module MTM10_DelayedPidfdChurn {
  import silverfire_worker_ownership_core(
    MUT_SIGCHLD_WAIT_CLASS = false,
    MUT_DELAYED_PIDFD_ACQUIRE = true,
    MUT_NUMERIC_PID_KILL = false,
    MUT_SILENT_UNISOLATED_FALLBACK = false
  ).*

  run mtm10DelayedPidfdBindsUnrelatedIn4StepsTest =
    init
      .then(spawnWorker(1, 10))
      .then(workerExits(1))
      .then(osSpawnUnrelatedOnFreePid(10))
      .then(delayedPidfdOpen(1))
      .expect(not(InvAtomicPidfdIdentity) and not(invOwnershipAll))
}

// Negative Control MTM11 (<= 4 steps): Numeric-PID `kill(pid, SIGKILL)` kills an
// unrelated innocent process occupying a recycled PID.
module MTM11_NumericPidReuseKill {
  import silverfire_worker_ownership_core(
    MUT_SIGCHLD_WAIT_CLASS = false,
    MUT_DELAYED_PIDFD_ACQUIRE = false,
    MUT_NUMERIC_PID_KILL = true,
    MUT_SILENT_UNISOLATED_FALLBACK = false
  ).*

  run mtm11NumericKillHitsInnocentIn4StepsTest =
    init
      .then(spawnWorker(1, 10))
      .then(workerExits(1))
      .then(osSpawnUnrelatedOnFreePid(10))
      .then(signalWorker(1))
      .expect(not(InvPidfdOnlySignaling) and not(invOwnershipAll))
}

// Negative Control MTM12 (1 step): Silent downgrade / unconfigured serial fallback
// when `clone3` returns `ENOSYS`.
module MTM12_SilentFallbackOnEnosys {
  import silverfire_worker_ownership_core(
    MUT_SIGCHLD_WAIT_CLASS = false,
    MUT_DELAYED_PIDFD_ACQUIRE = false,
    MUT_NUMERIC_PID_KILL = false,
    MUT_SILENT_UNISOLATED_FALLBACK = true
  ).*

  run mtm12SilentFallbackIn1StepTest =
    init
      .then(clone3Unavailable("ENOSYS"))
      .expect(not(InvRouteIsolationFailClosed) and not(invOwnershipAll))
}
