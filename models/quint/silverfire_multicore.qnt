// Selune Safe Multicore Architecture Formal Quint Model (`SCR-024`..`SCR-035`).
//
// Models the persistent `posix_spawn` + `exec` verification-only worker pool,
// monotonic epoch fencing, poison-initialized slot tables, confirmed quiescence
// on cancel/timeout/crash, W-invariant canonical merge, hostile-worker reply
// rejection, and strict secret custody isolation.
//
// Hardened R1 (`D2-14` / `D4-14`):
// - ZERO mutant-only ghost booleans or rigged counter/digest offsets.
// - `Done({ verdict, epoch })` stores the reply's real epoch in `slot_state` so
//   `InvStaleEpochRejected` checks real slot-table state unconditionally.
// - Explicit nondeterministic `receiveHostileReply` action injects wrong-lease,
//   duplicate-slot, stale-epoch, and malformed-status worker frames that the
//   clean model rejects while `MTM1`..`MTM6` violate real safety invariants.
//
// Modules in this file:
// - `silverfire_multicore_core` : parametric state machine with 6 mutant flags
// - `silverfire_multicore`      : clean instance (all mutant flags false), 6 invariants,
//                                 4 positive witnesses, and deterministic `quint test` runs
// - `MTM1` .. `MTM6`            : 6 single-fault mutant modules verifying real invariant kills

module silverfire_multicore_core {
  const MUT_ALLOW_DUP_OR_POISON_COMMIT : bool
  const MUT_ACCEPT_STALE_EPOCH : bool
  const MUT_RETURN_BEFORE_REAP : bool
  const MUT_WORKER_DEAD_FAKE_REJECT : bool
  const MUT_COMPLETION_ORDER_MERGE : bool
  const MUT_DISPATCH_SECRET_TO_WORKER : bool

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

  val poisonSlotTable : int -> SlotState = SLOTS.mapBy(_ => Poison)
  val zeroWriteCounts : int -> int = SLOTS.mapBy(_ => 0)

  action init = all {
    workers' = WORKERS.mapBy(_ => Idle),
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
    } else all {
      pending_replies' = pending_replies.exclude(Set(msg)),
      stale_dropped_count' = stale_dropped_count + 1,
      workers' = workers,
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
    } else all {
      // Clean fail-closed rejection: drop hostile frame without touching slot_state or workers.
      hostile_rejected_count' = hostile_rejected_count + 1,
      stale_dropped_count' = stale_dropped_count + (if (repEpoch != epoch) 1 else 0),
      workers' = workers,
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
    }
  }

  // Worker crashes unexpectedly mid-batch (SIGKILL / EOF / OOM).
  action workerCrash(w: int): bool = all {
    activeBatch,
    cancelling == "none",
    outcome == Running,
    WORKERS.contains(w),
    workers.get(w) == Ready or workers.get(w) == Busy,
    workers' = workers.set(w, Dead),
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
    } else all {
      workers' = killedWorkers,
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
    }
  }

  // Reap a single Dead worker via waitpid before returning from an aborted batch.
  action reapDeadWorker(w: int): bool = all {
    cancelling != "none",
    WORKERS.contains(w),
    workers.get(w) == Dead,
    workers' = workers.set(w, Reaped),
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
    }
  }

  // Clean pool close after a committed batch: transitions all Ready workers to Reaped.
  action closePoolClean: bool = all {
    not(activeBatch),
    cancelling == "none",
    not(quiescent),
    WORKERS.forall(w => workers.get(w) == Ready or workerIsQuiescent(workers.get(w))),
    workers' = WORKERS.mapBy(w => if (workers.get(w) == Ready) Reaped else workers.get(w)),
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
  }

  action step = any {
    nondet wCount = oneOf(WORKERS)
    nondet tmpl = oneOf(TEMPLATES)
    spawnPoolAndOpenBatch(wCount, tmpl),

    nondet tmpl = oneOf(TEMPLATES)
    openNextBatchOnWarmPool(tmpl),

    nondet w = oneOf(WORKERS)
    dispatchSlot(w),

    nondet msg = oneOf(pending_replies)
    receiveCurrentReply(msg),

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

    commitBatch,

    nondet reason = oneOf(Set("timeout", "cancel", "worker_lost"))
    initiateAbort(reason),

    nondet w = oneOf(WORKERS)
    reapDeadWorker(w),

    finalizeQuiescentExit,

    closePoolClean,
  }

  // ==================== 6 Real-State Safety Invariants (Zero Ghost Flags) ====================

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

  val invAll : bool =
    InvNoSlotLostOrDuplicated and
    InvStaleEpochRejected and
    InvConfirmedQuiescenceOnExit and
    InvWorkerFaultFailClosed and
    InvCanonicalMergeMatchesSerial and
    InvSecretIsolation

  // ==================== 4 Positive Reachability Witnesses ====================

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

  // Negated reachability targets for `quint run --invariant=...` non-vacuity checks:
  val noWitnessParallelCommit : bool = not(witnessParallelCanonicalCommit)
  val noWitnessTimeoutStaleDrop : bool = not(witnessTimeoutQuiescenceAndStaleDrop)
  val noWitnessWorkerCrashFailClosed : bool = not(witnessWorkerCrashFailClosed)
}

module silverfire_multicore {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*

  // Witness 1: Out-of-order W=3 execution on template 2 (slot 2 finishes BEFORE slot 0!)
  // plus rejected hostile wrong-lease, duplicate, and malformed worker frames.
  run witness1OutOfOrderCanonicalMergeTest =
    init
      .then(spawnPoolAndOpenBatch(3, 2))
      .then(dispatchSlot(1)) // slot 0 (err 5)
      .then(dispatchSlot(2)) // slot 1 (ok 0)
      .then(dispatchSlot(3)) // slot 2 (err 9)
      // Hostile wrong-lease and malformed frames rejected cleanly before real replies
      .then(receiveHostileReply(2, 1, 0, 99))
      .then(receiveHostileReply(3, 1, 2, -1))
      // Slot 2 (err 9) arrives BEFORE Slot 0 (err 5)!
      .then(receiveCurrentReply({ worker: 3, epoch: 1, slot: 2, verdict: 9 }))
      // Hostile duplicate reply on already-Done slot 2 rejected cleanly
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
      .then(dispatchSlot(1)) // slot 0 in epoch 1 (reply left in flight)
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
}

// ==================== 6 Deliberate Single-Fault Mutants (Zero Ghost Flags) ====================

// MTM1: Breaks InvNoSlotLostOrDuplicated (accepts duplicate write on Done slot / poison commit bypass)
module MTM1 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = true,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*
}

// MTM2: Breaks InvStaleEpochRejected (accepts stale-epoch reply into slot_state with old epoch)
module MTM2 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = true,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*
}

// MTM3: Breaks InvConfirmedQuiescenceOnExit (returns on timeout/cancel while Dead workers are unreaped)
module MTM3 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = true,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*
}

// MTM4: Breaks InvWorkerFaultFailClosed (turns dead worker into fake crypto rejection & commits)
module MTM4 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = true,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*
}

// MTM5: Breaks InvCanonicalMergeMatchesSerial (uses arrival order instead of canonical slot order)
module MTM5 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = true,
    MUT_DISPATCH_SECRET_TO_WORKER = false
  ).*
}

// MTM6: Breaks InvSecretIsolation (dispatches signing custody key ID to verification worker)
module MTM6 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = true
  ).*
}
