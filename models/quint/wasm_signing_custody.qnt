// Bounded Quint specification of the Selune browser & WebAssembly custody,
// single-attempt worker lifecycle, OPFS dual-slot A/B authenticated WAL,
// exclusive Web Lock, P-256 opaque handle lifecycle, and recovery fencing.
//
// Covers obligations:
//   WASM-SIGN-010 (single-attempt dedicated worker)
//   WASM-SIGN-021 (one-use user approval bound to epoch/request/digest)
//   WASM-SIGN-024 (durable OPFS reservation before key use)
//   WASM-SIGN-025 (in-module wipe + full-memory zero readback before commit & release)
//   WASM-SIGN-026 (monotonic recovery & divergent/corrupt slot refusal)
//   WASM-SIGN-044 (interrupted worker death fencing without signature release)
//   WASM-SIGN-045 (exclusive vault Web Lock across A/B writes, flush, handle close)
//   WASM-SIGN-046 (P-256 journal revocation flushed before IndexedDB handle deletion)
//
// Non-upgradable trust boundaries intentionally excluded from this bounded protocol model:
//   WASM-SIGN-030 (browser/OS integrity, RNG quality, authenticator semantics)
//   WASM-SIGN-047 (OS process placement)
//   WASM-SIGN-048 (erasure beyond observed linear memory and owned buffers)
//   WASM-SIGN-049 (whole-store snapshot rollback freshness)

module wasm_signing_custody_core {
  // Mutant switches (all false in the clean specification)
  const MUT_OMITTED_WIPE: bool
  const MUT_LOST_RESERVATION: bool
  const MUT_EARLY_RELEASE: bool
  const MUT_WORKER_REUSE: bool
  const MUT_STALE_EPOCH_REPLAY: bool
  const MUT_P256_DELETE_BEFORE_REVOKE: bool
  const MUT_LOCKLESS_SLOT_WRITE: bool
  const MUT_ACCEPT_DIVERGENT_SLOTS: bool

  type WorkerPhase =
    | WUnallocated
    | WSpawned
    | WReserved
    | WSecretLoaded
    | WSignedVerified
    | WInModuleWiped
    | WFullCleared
    | WCommitted
    | WTerminated
    | WDead

  type SlotState =
    | SEmpty
    | SActive
    | SReserved
    | SCompleted
    | SRevoked
    | STorn
    | SCorruptMac

  type P256KeyState =
    | P256None
    | P256Inactive
    | P256Active
    | P256Revoked

  type SlotRecord = {
    state: SlotState,
    gen: int,
    counter: int,
    attemptId: int,
    prevGen: int,
    reqId: int,
    epoch: int,
    digest: int,
    macValid: bool,
    flushed: bool,
  }

  type Approval = {
    issued: bool,
    reqId: int,
    keyEpoch: int,
    digest: int,
    consumed: bool,
  }

  type WorkerState = {
    phase: WorkerPhase,
    reqId: int,
    keyEpoch: int,
    digest: int,
    counter: int,
    attemptsStarted: int,
    secretInArena: bool,
    secretInHostMem: bool,
    preFallbackZeroed: bool,
    fullMemZeroed: bool,
    verified: bool,
    receiptIssued: bool,
    hasSyncHandle: bool,
  }

  pure val WORKERS: Set[int] = Set(1, 2, 3)
  pure val REQUESTS: Set[int] = Set(1, 2, 3)
  pure val DIGESTS: Set[int] = Set(1, 2)
  pure val SLOTS: Set[str] = Set("A", "B")
  pure val CONTROLLER_LOCK_ID: int = 99
  pure val MAX_GEN: int = 12
  pure val MAX_COUNTER: int = 6

  var activeEpoch: int
  var vaultFenced: bool
  var vaultLockHolder: int
  var opfsSlots: str -> SlotRecord
  var highWaterGen: int
  var highWaterCounter: int
  var approvals: int -> Approval
  var consumedReqs: Set[int]
  var reservedCounters: Set[int]
  var committedReqs: Set[int]
  var fencedAttempts: Set[int]
  var releasedSigs: Set[int]
  var workers: int -> WorkerState
  var p256JournalState: P256KeyState
  var p256IdbPresent: bool
  var p256ReopenVerified: bool
  var recoveryNeeded: bool

  // Ghost safety trackers for transition-order obligations
  var usedWithoutDurableReserve: bool
  var slotWriteWithoutLock: bool
  var releasedWithoutWipeAndCommit: bool
  var p256DeletedWhileJournalActive: bool
  var staleOrReplayedApprovalUsed: bool
  var divergentAcceptedByRecovery: bool

  // Witness counters to prove every branch is live and reachable
  var cleanReleasesCount: int
  var workerDeathsCount: int
  var tornRecoveriesCount: int
  var divergentFencesCount: int
  var p256ActivationsCount: int
  var p256RevocationsCount: int
  var epochRotationsCount: int

  pure val emptySlot: SlotRecord = {
    state: SEmpty,
    gen: 0,
    counter: 0,
    attemptId: 0,
    prevGen: 0,
    reqId: 0,
    epoch: 0,
    digest: 0,
    macValid: false,
    flushed: false,
  }

  pure val initialActiveSlot: SlotRecord = {
    state: SActive,
    gen: 1,
    counter: 0,
    attemptId: 0,
    prevGen: 0,
    reqId: 0,
    epoch: 1,
    digest: 0,
    macValid: true,
    flushed: true,
  }

  pure val freshWorker: WorkerState = {
    phase: WUnallocated,
    reqId: 0,
    keyEpoch: 0,
    digest: 0,
    counter: 0,
    attemptsStarted: 0,
    secretInArena: false,
    secretInHostMem: false,
    preFallbackZeroed: false,
    fullMemZeroed: false,
    verified: false,
    receiptIssued: false,
    hasSyncHandle: false,
  }

  pure def emptyApproval(r: int): Approval = {
    issued: false,
    reqId: r,
    keyEpoch: 0,
    digest: 0,
    consumed: false,
  }

  pure def isCompleteValidSlot(s: SlotRecord): bool =
    s.macValid and s.flushed and s.gen > 0 and s.state != SEmpty and s.state != STorn and s.state != SCorruptMac

  pure def slotsEqualPayload(a: SlotRecord, b: SlotRecord): bool =
    a.state == b.state and a.gen == b.gen and a.counter == b.counter and a.attemptId == b.attemptId and
    a.prevGen == b.prevGen and a.reqId == b.reqId and a.epoch == b.epoch and a.digest == b.digest

  pure def hasDivergentEqualGen(slots: str -> SlotRecord): bool = {
    val a = slots.get("A")
    val b = slots.get("B")
    isCompleteValidSlot(a) and isCompleteValidSlot(b) and a.gen == b.gen and not(slotsEqualPayload(a, b))
  }

  pure def activeSlotName(slots: str -> SlotRecord): str = {
    val a = slots.get("A")
    val b = slots.get("B")
    if (isCompleteValidSlot(a) and isCompleteValidSlot(b))
      if (a.gen >= b.gen) "A" else "B"
    else if (isCompleteValidSlot(a)) "A"
    else if (isCompleteValidSlot(b)) "B"
    else "NONE"
  }

  pure def inactiveSlotName(slots: str -> SlotRecord): str =
    if (activeSlotName(slots) == "A") "B" else "A"

  pure def newestValidSlot(slots: str -> SlotRecord): SlotRecord = {
    val name = activeSlotName(slots)
    if (name == "A") slots.get("A")
    else if (name == "B") slots.get("B")
    else emptySlot
  }

  pure def hasFlushedSlotFor(slots: str -> SlotRecord, reqId: int, attemptId: int, targetState: SlotState): bool = {
    val a = slots.get("A")
    val b = slots.get("B")
    (isCompleteValidSlot(a) and a.reqId == reqId and a.attemptId == attemptId and a.state == targetState) or
    (isCompleteValidSlot(b) and b.reqId == reqId and b.attemptId == attemptId and b.state == targetState)
  }

  pure def chainConsistent(slots: str -> SlotRecord): bool = {
    val a = slots.get("A")
    val b = slots.get("B")
    if (isCompleteValidSlot(a) and isCompleteValidSlot(b))
      if (a.gen == b.gen) slotsEqualPayload(a, b)
      else if (a.gen > b.gen) (a.gen == b.gen + 1 and a.prevGen == b.gen and a.counter >= b.counter)
      else (b.gen == a.gen + 1 and b.prevGen == a.gen and b.counter >= a.counter)
    else
      isCompleteValidSlot(a) or isCompleteValidSlot(b)
  }

  action init: bool = all {
    activeEpoch' = 1,
    vaultFenced' = false,
    vaultLockHolder' = 0,
    opfsSlots' = Map("A" -> initialActiveSlot, "B" -> emptySlot),
    highWaterGen' = 1,
    highWaterCounter' = 0,
    approvals' = REQUESTS.mapBy(r => emptyApproval(r)),
    consumedReqs' = Set(),
    reservedCounters' = Set(),
    committedReqs' = Set(),
    fencedAttempts' = Set(),
    releasedSigs' = Set(),
    workers' = WORKERS.mapBy(_ => freshWorker),
    p256JournalState' = P256None,
    p256IdbPresent' = false,
    p256ReopenVerified' = false,
    recoveryNeeded' = false,
    usedWithoutDurableReserve' = false,
    slotWriteWithoutLock' = false,
    releasedWithoutWipeAndCommit' = false,
    p256DeletedWhileJournalActive' = false,
    staleOrReplayedApprovalUsed' = false,
    divergentAcceptedByRecovery' = false,
    cleanReleasesCount' = 0,
    workerDeathsCount' = 0,
    tornRecoveriesCount' = 0,
    divergentFencesCount' = 0,
    p256ActivationsCount' = 0,
    p256RevocationsCount' = 0,
    epochRotationsCount' = 0,
  }

  // 1. User approves a signing request in the top-level signer window (WASM-SIGN-021)
  action issueApproval(reqId: int, digest: int): bool = {
    val cur = approvals.get(reqId)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      not(cur.issued),
      approvals' = approvals.put(reqId, {
        issued: true,
        reqId: reqId,
        keyEpoch: activeEpoch,
        digest: digest,
        consumed: false,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 2. Rotate key epoch (invalidates older unconsumed approvals)
  action rotateEpoch: bool = all {
    not(vaultFenced),
    not(recoveryNeeded),
    vaultLockHolder == 0,
    activeEpoch == 1,
    activeEpoch' = 2,
    epochRotationsCount' = epochRotationsCount + 1,
    vaultFenced' = vaultFenced,
    vaultLockHolder' = vaultLockHolder,
    opfsSlots' = opfsSlots,
    highWaterGen' = highWaterGen,
    highWaterCounter' = highWaterCounter,
    approvals' = approvals,
    consumedReqs' = consumedReqs,
    reservedCounters' = reservedCounters,
    committedReqs' = committedReqs,
    fencedAttempts' = fencedAttempts,
    releasedSigs' = releasedSigs,
    workers' = workers,
    p256JournalState' = p256JournalState,
    p256IdbPresent' = p256IdbPresent,
    p256ReopenVerified' = p256ReopenVerified,
    recoveryNeeded' = recoveryNeeded,
    usedWithoutDurableReserve' = usedWithoutDurableReserve,
    slotWriteWithoutLock' = slotWriteWithoutLock,
    releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
    p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
    staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
    divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
    cleanReleasesCount' = cleanReleasesCount,
    workerDeathsCount' = workerDeathsCount,
    tornRecoveriesCount' = tornRecoveriesCount,
    divergentFencesCount' = divergentFencesCount,
    p256ActivationsCount' = p256ActivationsCount,
    p256RevocationsCount' = p256RevocationsCount,
  }

  // 3. Spawn a fresh dedicated signing worker consuming an approval (WASM-SIGN-010, 021)
  action spawnWorkerForApproval(w: int, reqId: int): bool = {
    val ws = workers.get(w)
    val ap = approvals.get(reqId)
    val workerAllowed =
      if (MUT_WORKER_REUSE) (ws.phase == WUnallocated or ws.phase == WTerminated)
      else (ws.phase == WUnallocated and ws.attemptsStarted == 0)
    val approvalAllowed =
      if (MUT_STALE_EPOCH_REPLAY) ap.issued
      else (ap.issued and not(ap.consumed) and ap.keyEpoch == activeEpoch and not(consumedReqs.contains(reqId)))
    val isBadApproval = ap.consumed or ap.keyEpoch != activeEpoch or consumedReqs.contains(reqId)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      workerAllowed,
      approvalAllowed,
      approvals' = approvals.put(reqId, { ...ap, consumed: true }),
      consumedReqs' = consumedReqs.union(Set(reqId)),
      staleOrReplayedApprovalUsed' = (staleOrReplayedApprovalUsed or isBadApproval),
      workers' = workers.put(w, {
        ...ws,
        phase: WSpawned,
        reqId: reqId,
        keyEpoch: ap.keyEpoch,
        digest: ap.digest,
        counter: 0,
        attemptsStarted: ws.attemptsStarted + 1,
        secretInArena: false,
        secretInHostMem: false,
        preFallbackZeroed: false,
        fullMemZeroed: false,
        verified: false,
        receiptIssued: false,
        hasSyncHandle: false,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 4. Acquire exclusive vault Web Lock (WASM-SIGN-045)
  action workerAcquireVaultLock(w: int): bool = {
    val ws = workers.get(w)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      vaultLockHolder == 0,
      (ws.phase == WSpawned),
      vaultLockHolder' = w,
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 5. Write and flush durable OPFS A/B Reserved record under exclusive Web Lock, then close handle & release lock (WASM-SIGN-024, 045)
  action workerReserveAndFlush(w: int): bool = {
    val ws = workers.get(w)
    val latest = newestValidSlot(opfsSlots)
    val targetSlot = inactiveSlotName(opfsSlots)
    val nextGen = latest.gen + 1
    val nextCounter = latest.counter + 1
    val lockOk = if (MUT_LOCKLESS_SLOT_WRITE) true else (vaultLockHolder == w)
    val missingLock = (vaultLockHolder != w)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      ws.phase == WSpawned,
      lockOk,
      latest.gen > 0,
      nextGen <= MAX_GEN,
      nextCounter <= MAX_COUNTER,
      not(reservedCounters.contains(nextCounter)),
      opfsSlots' = opfsSlots.put(targetSlot, {
        state: SReserved,
        gen: nextGen,
        counter: nextCounter,
        attemptId: nextCounter,
        prevGen: latest.gen,
        reqId: ws.reqId,
        epoch: ws.keyEpoch,
        digest: ws.digest,
        macValid: true,
        flushed: true,
      }),
      highWaterGen' = if (nextGen > highWaterGen) nextGen else highWaterGen,
      highWaterCounter' = if (nextCounter > highWaterCounter) nextCounter else highWaterCounter,
      reservedCounters' = reservedCounters.union(Set(nextCounter)),
      committedReqs' = committedReqs,
      slotWriteWithoutLock' = (slotWriteWithoutLock or missingLock),
      // Keep exclusive vault Web Lock held through sign, wipe, receipt, and Completed flush
      vaultLockHolder' = vaultLockHolder,
      workers' = workers.put(w, {
        ...ws,
        phase: WReserved,
        counter: nextCounter,
        hasSyncHandle: false,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 6. Unwrap private key material into Wasm linear memory (requires flushed reservation: WASM-SIGN-024)
  action workerLoadSecret(w: int): bool = {
    val ws = workers.get(w)
    val allowedPhase =
      if (MUT_LOST_RESERVATION) (ws.phase == WSpawned or ws.phase == WReserved)
      else (ws.phase == WReserved)
    val durableReservePresent = hasFlushedSlotFor(opfsSlots, ws.reqId, ws.counter, SReserved)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      allowedPhase,
      usedWithoutDurableReserve' = (usedWithoutDurableReserve or not(durableReservePresent)),
      workers' = workers.put(w, {
        ...ws,
        phase: WSecretLoaded,
        secretInArena: true,
        secretInHostMem: true,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 7. Sign once in linear-memory Wasm and pass post-sign self-verification
  action workerSignAndSelfVerify(w: int): bool = {
    val ws = workers.get(w)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      ws.phase == WSecretLoaded,
      ws.secretInArena,
      workers' = workers.put(w, {
        ...ws,
        phase: WSignedVerified,
        verified: true,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 8. Execute in-module ws_clear() + pre-fallback OR readback of declared secret arena (WASM-SIGN-025)
  action workerInModuleWipe(w: int): bool = {
    val ws = workers.get(w)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      ws.phase == WSignedVerified,
      ws.verified,
      workers' = workers.put(w, {
        ...ws,
        phase: WInModuleWiped,
        secretInArena: if (MUT_OMITTED_WIPE) true else false,
        preFallbackZeroed: if (MUT_OMITTED_WIPE) false else true,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 9. Host worker glue locks out Wasm re-entry, zeroes full 4 MiB memory + OR-readback, issues CleanupReceipt
  action workerFullClearAndReceipt(w: int): bool = {
    val ws = workers.get(w)
    val preCheckOk = if (MUT_OMITTED_WIPE) true else (ws.preFallbackZeroed and not(ws.secretInArena))
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      ws.phase == WInModuleWiped,
      preCheckOk,
      workers' = workers.put(w, {
        ...ws,
        phase: WFullCleared,
        secretInArena: false,
        secretInHostMem: false,
        fullMemZeroed: true,
        receiptIssued: true,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 10. Write & flush terminal Completed record to inactive OPFS slot AFTER cleanup receipt exists, close handle & release lock (WASM-SIGN-025, 045)
  action workerCommitCompleted(w: int): bool = {
    val ws = workers.get(w)
    val latest = newestValidSlot(opfsSlots)
    val targetSlot = inactiveSlotName(opfsSlots)
    val nextGen = latest.gen + 1
    val lockOk = if (MUT_LOCKLESS_SLOT_WRITE) true else (vaultLockHolder == w)
    val missingLock = (vaultLockHolder != w)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      ws.phase == WFullCleared,
      ws.receiptIssued,
      ws.fullMemZeroed,
      lockOk,
      latest.gen > 0,
      nextGen <= MAX_GEN,
      opfsSlots' = opfsSlots.put(targetSlot, {
        state: SCompleted,
        gen: nextGen,
        counter: latest.counter,
        attemptId: ws.counter,
        prevGen: latest.gen,
        reqId: ws.reqId,
        epoch: ws.keyEpoch,
        digest: ws.digest,
        macValid: true,
        flushed: true,
      }),
      highWaterGen' = if (nextGen > highWaterGen) nextGen else highWaterGen,
      slotWriteWithoutLock' = (slotWriteWithoutLock or missingLock),
      vaultLockHolder' = if (vaultLockHolder == w) 0 else vaultLockHolder,
      workers' = workers.put(w, {
        ...ws,
        phase: WCommitted,
        hasSyncHandle: false,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs.union(Set(ws.reqId)),
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 11. Signer Window verifies receipt, calls worker.terminate(), and releases verified signature (WASM-SIGN-025)
  action terminateAndReleaseSignature(w: int): bool = {
    val ws = workers.get(w)
    val allowedPhase =
      if (MUT_EARLY_RELEASE) (ws.phase == WSignedVerified or ws.phase == WCommitted)
      else (ws.phase == WCommitted)
    val committedFlushed = committedReqs.contains(ws.reqId)
    val cleanGateSatisfied =
      ws.verified and ws.preFallbackZeroed and ws.fullMemZeroed and ws.receiptIssued and committedFlushed and ws.phase == WCommitted
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      allowedPhase,
      not(fencedAttempts.contains(ws.reqId)),
      releasedWithoutWipeAndCommit' = (releasedWithoutWipeAndCommit or not(cleanGateSatisfied)),
      releasedSigs' = releasedSigs.union(Set(ws.reqId)),
      cleanReleasesCount' = cleanReleasesCount + 1,
      workers' = workers.put(w, {
        ...ws,
        phase: if (ws.phase == WCommitted) WTerminated else ws.phase,
        hasSyncHandle: false,
      }),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 12. Worker dies or times out before cleanup acknowledgment -> withhold signature & fence attempt (WASM-SIGN-044)
  action workerDieBeforeAck(w: int): bool = {
    val ws = workers.get(w)
    all {
      (ws.phase == WReserved or ws.phase == WSecretLoaded or ws.phase == WSignedVerified or ws.phase == WInModuleWiped),
      workers' = workers.put(w, {
        ...ws,
        phase: WDead,
        secretInArena: false,
        secretInHostMem: false,
        hasSyncHandle: false,
      }),
      // Browser releases Web Lock when worker terminates unexpectedly
      vaultLockHolder' = if (vaultLockHolder == w) 0 else vaultLockHolder,
      fencedAttempts' = fencedAttempts.union(Set(ws.reqId)),
      workerDeathsCount' = workerDeathsCount + 1,
      recoveryNeeded' = true,
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      releasedSigs' = releasedSigs,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 13. Fault injection: torn inactive slot write (e.g., power/tab crash mid-write of inactive slot)
  action injectTornInactiveSlot: bool = {
    val target = inactiveSlotName(opfsSlots)
    val latest = newestValidSlot(opfsSlots)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      vaultLockHolder == 0,
      latest.gen > 0,
      opfsSlots.get(target).state != STorn,
      opfsSlots' = opfsSlots.put(target, {
        state: STorn,
        gen: latest.gen + 1,
        counter: latest.counter,
        attemptId: 0,
        prevGen: latest.gen,
        reqId: 0,
        epoch: activeEpoch,
        digest: 0,
        macValid: false,
        flushed: false,
      }),
      recoveryNeeded' = true,
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 14. Fault injection: divergent equal-generation slots (split-brain / storage tampering)
  action injectDivergentEqualGen: bool = {
    val latest = newestValidSlot(opfsSlots)
    val target = inactiveSlotName(opfsSlots)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      vaultLockHolder == 0,
      latest.gen >= 2,
      opfsSlots' = opfsSlots.put(target, {
        state: SCompleted,
        gen: latest.gen,
        counter: latest.counter + 1,
        attemptId: 3,
        prevGen: latest.prevGen,
        reqId: 3,
        epoch: latest.epoch,
        digest: 2,
        macValid: true,
        flushed: true,
      }),
      recoveryNeeded' = true,
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 15. Vault recovery under exclusive Web Lock (WASM-SIGN-026, 044, 045)
  action recoverVault: bool = {
    val a = opfsSlots.get("A")
    val b = opfsSlots.get("B")
    val div = hasDivergentEqualGen(opfsSlots)
    val consistent = chainConsistent(opfsSlots)
    val latest = newestValidSlot(opfsSlots)
    val hasTorn = (a.state == STorn or b.state == STorn)
    val noRegress = latest.gen >= highWaterGen and latest.counter >= highWaterCounter
    val validRecovery = not(div) and consistent and latest.gen > 0 and noRegress
    val shouldFence = not(validRecovery)
    all {
      recoveryNeeded,
      vaultLockHolder == 0,
      if (shouldFence and not(MUT_ACCEPT_DIVERGENT_SLOTS)) all {
        vaultFenced' = true,
        divergentFencesCount' = divergentFencesCount + 1,
        divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
        tornRecoveriesCount' = tornRecoveriesCount,
        fencedAttempts' = fencedAttempts,
        recoveryNeeded' = false,
      } else all {
        vaultFenced' = false,
        divergentFencesCount' = divergentFencesCount,
        divergentAcceptedByRecovery' = (divergentAcceptedByRecovery or shouldFence),
        tornRecoveriesCount' = if (hasTorn) tornRecoveriesCount + 1 else tornRecoveriesCount,
        // Preserve any unresolved Reserved attempt as permanently fenced & consumed
        fencedAttempts' =
          if (latest.state == SReserved and latest.reqId > 0)
            fencedAttempts.union(Set(latest.reqId))
          else fencedAttempts,
        recoveryNeeded' = false,
      },
      activeEpoch' = activeEpoch,
      vaultLockHolder' = 0,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 16. P-256 Enrollment Step 1: write InactiveEnrollment journal record + store opaque IDB handle
  action p256EnrollStoreHandle: bool = all {
    not(vaultFenced),
    not(recoveryNeeded),
    vaultLockHolder == 0,
    p256JournalState == P256None,
    not(p256IdbPresent),
    p256JournalState' = P256Inactive,
    p256IdbPresent' = true,
    p256ReopenVerified' = false,
    activeEpoch' = activeEpoch,
    vaultFenced' = vaultFenced,
    vaultLockHolder' = vaultLockHolder,
    opfsSlots' = opfsSlots,
    highWaterGen' = highWaterGen,
    highWaterCounter' = highWaterCounter,
    approvals' = approvals,
    consumedReqs' = consumedReqs,
    reservedCounters' = reservedCounters,
    committedReqs' = committedReqs,
    fencedAttempts' = fencedAttempts,
    releasedSigs' = releasedSigs,
    workers' = workers,
    recoveryNeeded' = recoveryNeeded,
    usedWithoutDurableReserve' = usedWithoutDurableReserve,
    slotWriteWithoutLock' = slotWriteWithoutLock,
    releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
    p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
    staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
    divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
    cleanReleasesCount' = cleanReleasesCount,
    workerDeathsCount' = workerDeathsCount,
    tornRecoveriesCount' = tornRecoveriesCount,
    divergentFencesCount' = divergentFencesCount,
    p256ActivationsCount' = p256ActivationsCount,
    p256RevocationsCount' = p256RevocationsCount,
    epochRotationsCount' = epochRotationsCount,
  }

  // 17. P-256 Enrollment Step 2: fresh worker reopens IDB handle, verifies challenge, activates in journal
  action p256ReopenVerifyAndActivate: bool = all {
    not(vaultFenced),
    not(recoveryNeeded),
    vaultLockHolder == 0,
    p256JournalState == P256Inactive,
    p256IdbPresent,
    p256ReopenVerified' = true,
    p256JournalState' = P256Active,
    p256ActivationsCount' = p256ActivationsCount + 1,
    activeEpoch' = activeEpoch,
    vaultFenced' = vaultFenced,
    vaultLockHolder' = vaultLockHolder,
    opfsSlots' = opfsSlots,
    highWaterGen' = highWaterGen,
    highWaterCounter' = highWaterCounter,
    approvals' = approvals,
    consumedReqs' = consumedReqs,
    reservedCounters' = reservedCounters,
    committedReqs' = committedReqs,
    fencedAttempts' = fencedAttempts,
    releasedSigs' = releasedSigs,
    workers' = workers,
    p256IdbPresent' = p256IdbPresent,
    recoveryNeeded' = recoveryNeeded,
    usedWithoutDurableReserve' = usedWithoutDurableReserve,
    slotWriteWithoutLock' = slotWriteWithoutLock,
    releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
    p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
    staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
    divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
    cleanReleasesCount' = cleanReleasesCount,
    workerDeathsCount' = workerDeathsCount,
    tornRecoveriesCount' = tornRecoveriesCount,
    divergentFencesCount' = divergentFencesCount,
    p256RevocationsCount' = p256RevocationsCount,
    epochRotationsCount' = epochRotationsCount,
  }

  // 18. P-256 Revocation Step 1: flush journal revocation BEFORE IndexedDB handle deletion (WASM-SIGN-046)
  action p256FlushJournalRevoke: bool = {
    val latest = newestValidSlot(opfsSlots)
    val targetSlot = inactiveSlotName(opfsSlots)
    val nextGen = latest.gen + 1
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      vaultLockHolder == 0,
      p256JournalState == P256Active,
      latest.gen > 0,
      nextGen <= MAX_GEN,
      opfsSlots' = opfsSlots.put(targetSlot, {
        state: SRevoked,
        gen: nextGen,
        counter: latest.counter,
        attemptId: 0,
        prevGen: latest.gen,
        reqId: 0,
        epoch: activeEpoch,
        digest: 0,
        macValid: true,
        flushed: true,
      }),
      highWaterGen' = if (nextGen > highWaterGen) nextGen else highWaterGen,
      p256JournalState' = P256Revoked,
      p256RevocationsCount' = p256RevocationsCount + 1,
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256IdbPresent' = p256IdbPresent,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      p256DeletedWhileJournalActive' = p256DeletedWhileJournalActive,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  // 19. P-256 Revocation Step 2: delete IndexedDB private handle ONLY after journal revocation flushed (WASM-SIGN-046)
  action p256DeleteIdbHandle: bool = {
    val allowedState =
      if (MUT_P256_DELETE_BEFORE_REVOKE) (p256JournalState == P256Active or p256JournalState == P256Revoked)
      else (p256JournalState == P256Revoked)
    all {
      not(vaultFenced),
      not(recoveryNeeded),
      vaultLockHolder == 0,
      p256IdbPresent,
      allowedState,
      p256IdbPresent' = false,
      p256DeletedWhileJournalActive' = (p256DeletedWhileJournalActive or (p256JournalState != P256Revoked)),
      activeEpoch' = activeEpoch,
      vaultFenced' = vaultFenced,
      vaultLockHolder' = vaultLockHolder,
      opfsSlots' = opfsSlots,
      highWaterGen' = highWaterGen,
      highWaterCounter' = highWaterCounter,
      approvals' = approvals,
      consumedReqs' = consumedReqs,
      reservedCounters' = reservedCounters,
      committedReqs' = committedReqs,
      fencedAttempts' = fencedAttempts,
      releasedSigs' = releasedSigs,
      workers' = workers,
      p256JournalState' = p256JournalState,
      p256ReopenVerified' = p256ReopenVerified,
      recoveryNeeded' = recoveryNeeded,
      usedWithoutDurableReserve' = usedWithoutDurableReserve,
      slotWriteWithoutLock' = slotWriteWithoutLock,
      releasedWithoutWipeAndCommit' = releasedWithoutWipeAndCommit,
      staleOrReplayedApprovalUsed' = staleOrReplayedApprovalUsed,
      divergentAcceptedByRecovery' = divergentAcceptedByRecovery,
      cleanReleasesCount' = cleanReleasesCount,
      workerDeathsCount' = workerDeathsCount,
      tornRecoveriesCount' = tornRecoveriesCount,
      divergentFencesCount' = divergentFencesCount,
      p256ActivationsCount' = p256ActivationsCount,
      p256RevocationsCount' = p256RevocationsCount,
      epochRotationsCount' = epochRotationsCount,
    }
  }

  action step: bool = {
    nondet w = WORKERS.oneOf()
    nondet r = REQUESTS.oneOf()
    nondet d = DIGESTS.oneOf()
    any {
      issueApproval(r, d),
      rotateEpoch,
      spawnWorkerForApproval(w, r),
      workerAcquireVaultLock(w),
      workerReserveAndFlush(w),
      workerLoadSecret(w),
      workerSignAndSelfVerify(w),
      workerInModuleWipe(w),
      workerFullClearAndReceipt(w),
      workerCommitCompleted(w),
      terminateAndReleaseSignature(w),
      recoverVault,
      p256EnrollStoreHandle,
      p256ReopenVerifyAndActivate,
      p256FlushJournalRevoke,
      p256DeleteIdbHandle,
      any {
        workerDieBeforeAck(w),
        injectTornInactiveSlot,
        injectDivergentEqualGen,
      },
    }
  }

  // ==================== SAFETY INVARIANTS ====================

  // WASM-SIGN-010: Single-attempt dedicated worker lifecycle
  val invSingleAttemptWorker: bool =
    WORKERS.forall(w => workers.get(w).attemptsStarted <= 1)

  // WASM-SIGN-021: Top-level one-use approval bound to live key epoch
  val invApprovalOneUseAndEpoch: bool =
    not(staleOrReplayedApprovalUsed)

  // WASM-SIGN-024: Durable OPFS reservation flushed before private key use
  val invDurableReservationBeforeKeyUse: bool =
    not(usedWithoutDurableReserve)

  // WASM-SIGN-025: In-module wipe + full-memory zero readback + terminal commit + terminate before release
  val invWipeBeforeCommitAndRelease: bool =
    not(releasedWithoutWipeAndCommit) and
    WORKERS.forall(w => {
      val ws = workers.get(w)
      (ws.receiptIssued implies (ws.preFallbackZeroed and ws.fullMemZeroed and not(ws.secretInArena) and not(ws.secretInHostMem))) and
      (ws.phase == WCommitted implies ws.receiptIssued)
    })

  // WASM-SIGN-044: Interrupted worker death fenced without signature release
  val invInterruptedWorkerFenced: bool =
    releasedSigs.intersect(fencedAttempts).size() == 0 and
    WORKERS.forall(w => {
      val ws = workers.get(w)
      (ws.phase == WDead) implies (not(releasedSigs.contains(ws.reqId)) and fencedAttempts.contains(ws.reqId))
    })

  // WASM-SIGN-045: Exclusive vault Web Lock across A/B writes, flush, and handle close
  val invExclusiveVaultLock: bool =
    not(slotWriteWithoutLock) and
    WORKERS.forall(w => workers.get(w).hasSyncHandle implies vaultLockHolder == w)

  // WASM-SIGN-026: Monotonic recovery and divergent/corrupt slot refusal
  val invMonotonicRecovery: bool =
    not(divergentAcceptedByRecovery) and
    ((not(recoveryNeeded) and not(vaultFenced)) implies (
      not(hasDivergentEqualGen(opfsSlots)) and
      chainConsistent(opfsSlots) and
      newestValidSlot(opfsSlots).gen >= highWaterGen and
      newestValidSlot(opfsSlots).counter >= highWaterCounter
    ))

  // WASM-SIGN-046: P-256 journal revocation flushed before IndexedDB handle deletion (and activation requires reopen verify)
  val invP256RevokeBeforeDelete: bool =
    not(p256DeletedWhileJournalActive) and
    (p256JournalState == P256Active implies (p256IdbPresent and p256ReopenVerified))

  val invAll: bool = and {
    invSingleAttemptWorker,
    invApprovalOneUseAndEpoch,
    invDurableReservationBeforeKeyUse,
    invWipeBeforeCommitAndRelease,
    invInterruptedWorkerFenced,
    invExclusiveVaultLock,
    invMonotonicRecovery,
    invP256RevokeBeforeDelete,
  }

  // ==================== REACHABILITY WITNESSES ====================

  val witnessCleanSignAndRelease: bool = cleanReleasesCount >= 1
  val witnessTwoDistinctReleases: bool = releasedSigs.size() >= 2
  val witnessWorkerDeathFenced: bool = workerDeathsCount >= 1 and fencedAttempts.size() >= 1 and not(recoveryNeeded)
  val witnessTornSlotRecovery: bool = tornRecoveriesCount >= 1 and not(vaultFenced)
  val witnessDivergentSlotFenced: bool = divergentFencesCount >= 1 and vaultFenced
  val witnessP256EnrollAndRevoke: bool = p256ActivationsCount >= 1 and p256RevocationsCount >= 1 and not(p256IdbPresent)
  val witnessEpochRotation: bool = epochRotationsCount >= 1
}

// Clean instantiated specification (all mutant flags disabled)
module wasm_signing_custody {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).*

  // Deterministic run test 1: full clean signing lifecycle + second fresh worker release
  run cleanTwoAttemptReleaseTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerAcquireVaultLock(1))
      .then(workerReserveAndFlush(1))
      .then(workerLoadSecret(1))
      .then(workerSignAndSelfVerify(1))
      .then(workerInModuleWipe(1))
      .then(workerFullClearAndReceipt(1))
      .then(workerCommitCompleted(1))
      .then(terminateAndReleaseSignature(1))
      .then(issueApproval(2, 2))
      .then(spawnWorkerForApproval(2, 2))
      .then(workerAcquireVaultLock(2))
      .then(workerReserveAndFlush(2))
      .then(workerLoadSecret(2))
      .then(workerSignAndSelfVerify(2))
      .then(workerInModuleWipe(2))
      .then(workerFullClearAndReceipt(2))
      .then(workerCommitCompleted(2))
      .then(terminateAndReleaseSignature(2))
      .expect(invAll and witnessCleanSignAndRelease and witnessTwoDistinctReleases)
  }

  // Deterministic run test 2: worker death before cleanup ack -> withheld & fenced
  run workerDeathFenceRecoveryTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerAcquireVaultLock(1))
      .then(workerReserveAndFlush(1))
      .then(workerLoadSecret(1))
      .then(workerSignAndSelfVerify(1))
      .then(workerDieBeforeAck(1))
      .then(recoverVault)
      .expect(invAll and witnessWorkerDeathFenced and releasedSigs.size() == 0)
  }

  // Deterministic run test 3: torn inactive slot recovers to intact slot; divergent equal gen fences vault
  run tornAndDivergentRecoveryTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerAcquireVaultLock(1))
      .then(workerReserveAndFlush(1))
      .then(workerLoadSecret(1))
      .then(workerSignAndSelfVerify(1))
      .then(workerInModuleWipe(1))
      .then(workerFullClearAndReceipt(1))
      .then(workerCommitCompleted(1))
      .then(terminateAndReleaseSignature(1))
      .then(injectTornInactiveSlot)
      .then(recoverVault)
      .expect(invAll and witnessTornSlotRecovery)
      .then(injectDivergentEqualGen)
      .then(recoverVault)
      .expect(invAll and witnessDivergentSlotFenced)
  }

  // Deterministic run test 4: P-256 enroll -> reopen verify -> activate -> journal revoke -> IDB delete
  run p256LifecycleTest = {
    init
      .then(p256EnrollStoreHandle)
      .then(p256ReopenVerifyAndActivate)
      .then(p256FlushJournalRevoke)
      .then(p256DeleteIdbHandle)
      .expect(invAll and witnessP256EnrollAndRevoke)
  }
}

// ============================================================================
// SFC-028 / SFC-010 / SFC-027 / SFC-037:
// Finite-state L2 crash-atomic OPFS WAL A/B v1->v2 migration & retirement model.
//
// Models explicit scoped consent, stage-and-sync v2 before WAL publish,
// precommit crash recovery, postcommit crash recovery before logical retirement,
// mid-retirement torn inactive-slot crash recovery, idempotent repeated recovery,
// corrupt/missing committed pair fencing, and postcommit v1 floor enforcement.
//
// Permanent non-upgradable boundaries intentionally outside local store freshness:
//   WASM-SIGN-048 (OPFS removal is logical only; zero physical erasure credit)
//   WASM-SIGN-049 (deleted WAL or wholesale A/B snapshot rollback without external authority)
// ============================================================================
module wasm_wal_migration_core {
  const MUT_REVIVE_V1_AFTER_FLOOR: bool
  const MUT_PUBLISH_BEFORE_STAGE: bool
  const MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED: bool
  const MUT_CRASH_LEAVES_NEITHER_SLOT: bool

  type WalSlotState =
    | WSEmpty
    | WSValid
    | WSTorn
    | WSCorruptMac

  type WalMigSlot = {
    state: WalSlotState,
    gen: int,
    prevGen: int,
    minEnvVer: int,
    committedDigest: int,
    legacyRefPresent: bool,
    retiredFlag: bool,
  }

  type MigState = {
    slotA: WalMigSlot,
    slotB: WalMigSlot,
    v1FilePresent: bool,
    v2FileStaged: bool,
    v2FileIntact: bool,
    v2FileDigest: int,
    consentGranted: bool,
    vaultFenced: bool,
    crashed: bool,
    highWaterFloor: int,
    highWaterGen: int,
    admittedEnvVer: int,
    v1AdmittedPostCommit: bool,
    publishedWithoutStage: bool,
    recoveredNeitherSlotUnfenced: bool,
    recoveredDivergentOrUnretired: bool,
    repeatedRecoveries: int,
    preCommitRecoveries: int,
    postCommitRecoveries: int,
    tornRetirementRecoveries: int,
    corruptPairFences: int,
  }

  var mig: MigState

  pure val emptyMigSlot: WalMigSlot = {
    state: WSEmpty,
    gen: 0,
    prevGen: 0,
    minEnvVer: 0,
    committedDigest: 0,
    legacyRefPresent: false,
    retiredFlag: false,
  }

  pure val initialV1Slot: WalMigSlot = {
    state: WSValid,
    gen: 1,
    prevGen: 0,
    minEnvVer: 1,
    committedDigest: 1,
    legacyRefPresent: true,
    retiredFlag: false,
  }

  pure def slotValid(s: WalMigSlot): bool =
    s.state == WSValid and s.gen > 0

  pure def slotsEqual(a: WalMigSlot, b: WalMigSlot): bool =
    a.state == b.state and a.gen == b.gen and a.prevGen == b.prevGen and
    a.minEnvVer == b.minEnvVer and a.committedDigest == b.committedDigest and
    a.legacyRefPresent == b.legacyRefPresent and a.retiredFlag == b.retiredFlag

  pure def hasDivergent(a: WalMigSlot, b: WalMigSlot): bool =
    slotValid(a) and slotValid(b) and a.gen == b.gen and not(slotsEqual(a, b))

  pure def chainOk(a: WalMigSlot, b: WalMigSlot): bool =
    if (slotValid(a) and slotValid(b))
      if (a.gen == b.gen) slotsEqual(a, b)
      else if (a.gen > b.gen) (a.gen == b.gen + 1 and a.prevGen == b.gen and a.minEnvVer >= b.minEnvVer)
      else (b.gen == a.gen + 1 and b.prevGen == a.gen and b.minEnvVer >= a.minEnvVer)
    else
      slotValid(a) or slotValid(b)

  pure def activeIsA(st: MigState): bool =
    slotValid(st.slotA) and (not(slotValid(st.slotB)) or st.slotA.gen >= st.slotB.gen)

  pure def activeSlot(st: MigState): WalMigSlot =
    if (activeIsA(st)) st.slotA
    else if (slotValid(st.slotB)) st.slotB
    else emptyMigSlot

  pure def inactiveSlot(st: MigState): WalMigSlot =
    if (activeIsA(st)) st.slotB else st.slotA

  pure def bothSlotsRetiredClean(st: MigState): bool =
    slotValid(st.slotA) and slotValid(st.slotB) and
    not(hasDivergent(st.slotA, st.slotB)) and
    st.slotA.minEnvVer >= 2 and st.slotB.minEnvVer >= 2 and
    not(st.slotA.legacyRefPresent) and not(st.slotB.legacyRefPresent) and
    (st.slotA.retiredFlag or st.slotB.retiredFlag)

  action init: bool = all {
    mig' = {
      slotA: initialV1Slot,
      slotB: emptyMigSlot,
      v1FilePresent: true,
      v2FileStaged: false,
      v2FileIntact: false,
      v2FileDigest: 0,
      consentGranted: false,
      vaultFenced: false,
      crashed: false,
      highWaterFloor: 1,
      highWaterGen: 1,
      admittedEnvVer: 0,
      v1AdmittedPostCommit: false,
      publishedWithoutStage: false,
      recoveredNeitherSlotUnfenced: false,
      recoveredDivergentOrUnretired: false,
      repeatedRecoveries: 0,
      preCommitRecoveries: 0,
      postCommitRecoveries: 0,
      tornRetirementRecoveries: 0,
      corruptPairFences: 0,
    },
  }

  // 1. Grant explicit scoped (vault, key, epoch) legacy v1->v2 migration consent (SFC-027)
  action grantExplicitConsent: bool = all {
    not(mig.vaultFenced),
    not(mig.crashed),
    not(mig.consentGranted),
    activeSlot(mig).minEnvVer == 1,
    mig' = { ...mig, consentGranted: true },
  }

  // 2. Stage and sync authenticated v2 envelope BEFORE publishing WAL commitment (SFC-028)
  action stageV2Envelope: bool = all {
    not(mig.vaultFenced),
    not(mig.crashed),
    mig.consentGranted,
    activeSlot(mig).minEnvVer == 1,
    not(mig.v2FileStaged),
    mig' = {
      ...mig,
      v2FileStaged: true,
      v2FileIntact: true,
      v2FileDigest: 2,
    },
  }

  // 3. Crash BEFORE WAL publish (must recover precommit v1 state)
  action crashBeforePublish: bool = all {
    not(mig.vaultFenced),
    not(mig.crashed),
    activeSlot(mig).minEnvVer == 1,
    mig.v2FileStaged,
    mig' = { ...mig, crashed: true, admittedEnvVer: 0 },
  }

  // 4. Publish new committed v2 generation to inactive WAL slot (SFC-010, SFC-028)
  action publishV2Commit: bool = {
    val act = activeSlot(mig)
    val nextGen = act.gen + 1
    val stagedOk = mig.v2FileStaged and mig.v2FileIntact and mig.v2FileDigest == 2
    val allowed = if (MUT_PUBLISH_BEFORE_STAGE) true else stagedOk
    val publishedSlot: WalMigSlot = {
      state: WSValid,
      gen: nextGen,
      prevGen: act.gen,
      minEnvVer: 2,
      committedDigest: 2,
      legacyRefPresent: false,
      retiredFlag: false,
    }
    val tornActive: WalMigSlot = { ...act, state: WSTorn }
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      mig.consentGranted,
      act.minEnvVer == 1,
      act.gen < 4,
      allowed,
      if (MUT_CRASH_LEAVES_NEITHER_SLOT) {
        // Mutant: overwrites active slot in place and crashes, leaving neither slot valid
        mig' = {
          ...mig,
          slotA: if (activeIsA(mig)) tornActive else emptyMigSlot,
          slotB: if (activeIsA(mig)) emptyMigSlot else tornActive,
          crashed: true,
          admittedEnvVer: 0,
        }
      } else {
        mig' = {
          ...mig,
          slotA: if (activeIsA(mig)) mig.slotA else publishedSlot,
          slotB: if (activeIsA(mig)) publishedSlot else mig.slotB,
          highWaterFloor: 2,
          highWaterGen: nextGen,
          admittedEnvVer: 0,
          publishedWithoutStage: mig.publishedWithoutStage or not(stagedOk),
        }
      },
    }
  }

  // 5. Crash AFTER publish and BEFORE logical retirement of v1 (SFC-028, SFC-037)
  action crashAfterPublishBeforeRetire: bool = {
    val act = activeSlot(mig)
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      act.minEnvVer == 2,
      not(act.retiredFlag),
      mig' = { ...mig, crashed: true, admittedEnvVer: 0 },
    }
  }

  // 6. Crash DURING retirement write -> tears inactive slot while keeping published v2 slot intact
  action crashMidRetirementTornInactive: bool = {
    val act = activeSlot(mig)
    val tornSlot: WalMigSlot = { ...inactiveSlot(mig), state: WSTorn }
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      act.minEnvVer == 2,
      not(act.retiredFlag),
      mig' = {
        ...mig,
        slotA: if (activeIsA(mig)) mig.slotA else tornSlot,
        slotB: if (activeIsA(mig)) tornSlot else mig.slotB,
        crashed: true,
        admittedEnvVer: 0,
      },
    }
  }

  // 7. Logical retirement across BOTH WAL A/B slots + logical OPFS v1 removal (SFC-037)
  action retireLegacyLogicalAndOverwriteOlderSlot: bool = {
    val act = activeSlot(mig)
    val nextGen = act.gen + 1
    val v2Intact = mig.v2FileStaged and mig.v2FileIntact and mig.v2FileDigest == 2
    val retiredSlot: WalMigSlot = {
      state: WSValid,
      gen: nextGen,
      prevGen: act.gen,
      minEnvVer: 2,
      committedDigest: 2,
      legacyRefPresent: false,
      retiredFlag: true,
    }
    val badUnretiredActive: WalMigSlot = { ...act, retiredFlag: true }
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      act.minEnvVer == 2,
      not(bothSlotsRetiredClean(mig)),
      act.gen < 6,
      if (not(v2Intact)) {
        mig' = {
          ...mig,
          vaultFenced: true,
          corruptPairFences: if (mig.corruptPairFences < 2) mig.corruptPairFences + 1 else 2,
        }
      } else if (MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED) {
        // Mutant: marks active slot retired WITHOUT overwriting the older v1 slot!
        mig' = {
          ...mig,
          slotA: if (activeIsA(mig)) badUnretiredActive else mig.slotA,
          slotB: if (activeIsA(mig)) mig.slotB else badUnretiredActive,
          v1FilePresent: false,
          recoveredDivergentOrUnretired: true,
        }
      } else {
        mig' = {
          ...mig,
          slotA: if (activeIsA(mig)) mig.slotA else retiredSlot,
          slotB: if (activeIsA(mig)) retiredSlot else mig.slotB,
          v1FilePresent: false,
          highWaterGen: nextGen,
        }
      },
    }
  }

  // 8. Inject corrupt/missing committed v2 pair -> recovery MUST fence the vault (SFC-037)
  action corruptCommittedV2Pair: bool = {
    val act = activeSlot(mig)
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      act.minEnvVer == 2,
      mig.v2FileIntact,
      mig' = { ...mig, v2FileIntact: false, crashed: true, admittedEnvVer: 0 },
    }
  }

  // 9. Crash recovery + idempotent repeated recovery (SFC-028, SFC-037)
  action recoverFromCrash: bool = {
    val act = activeSlot(mig)
    val inact = inactiveSlot(mig)
    val hasAnyValid = slotValid(mig.slotA) or slotValid(mig.slotB)
    val div = hasDivergent(mig.slotA, mig.slotB)
    val chain = chainOk(mig.slotA, mig.slotB)
    val noRegress = act.gen >= mig.highWaterGen and act.minEnvVer >= mig.highWaterFloor
    val v2PairOk = act.minEnvVer != 2 or (mig.v2FileStaged and mig.v2FileIntact and mig.v2FileDigest == 2)
    val validRecovery = hasAnyValid and not(div) and chain and noRegress and v2PairOk
    val wasTorn = inact.state == WSTorn
    val needsRetire = act.minEnvVer == 2 and (not(bothSlotsRetiredClean(mig)) or mig.v1FilePresent)
    val nextGen = act.gen + 1
    val nextRep = if (mig.repeatedRecoveries < 2) mig.repeatedRecoveries + 1 else 2
    val retiredSlot: WalMigSlot = {
      state: WSValid,
      gen: nextGen,
      prevGen: act.gen,
      minEnvVer: 2,
      committedDigest: 2,
      legacyRefPresent: false,
      retiredFlag: true,
    }
    all {
      not(mig.vaultFenced),
      mig.crashed or mig.repeatedRecoveries < 2,
      if (not(validRecovery)) {
        if (MUT_CRASH_LEAVES_NEITHER_SLOT and not(hasAnyValid)) {
          // Mutant: fails to fence when neither slot is intact
          mig' = {
            ...mig,
            crashed: false,
            vaultFenced: false,
            recoveredNeitherSlotUnfenced: true,
          }
        } else if (MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED and div) {
          mig' = {
            ...mig,
            crashed: false,
            vaultFenced: false,
            recoveredDivergentOrUnretired: true,
          }
        } else {
          mig' = {
            ...mig,
            crashed: false,
            vaultFenced: true,
            corruptPairFences: if (mig.corruptPairFences < 2) mig.corruptPairFences + 1 else 2,
          }
        }
      } else if (act.minEnvVer == 1) {
        // Precommit recovery: drop uncommitted staged v2, preserve v1
        mig' = {
          ...mig,
          crashed: false,
          v2FileStaged: false,
          v2FileIntact: false,
          v2FileDigest: 0,
          preCommitRecoveries: if (mig.preCommitRecoveries < 2) mig.preCommitRecoveries + 1 else 2,
          repeatedRecoveries: nextRep,
        }
      } else if (needsRetire and act.gen < 6) {
        // Postcommit crash recovery: idempotently finish logical retirement across both slots
        mig' = {
          ...mig,
          slotA: if (activeIsA(mig)) mig.slotA else retiredSlot,
          slotB: if (activeIsA(mig)) retiredSlot else mig.slotB,
          v1FilePresent: false,
          crashed: false,
          highWaterGen: nextGen,
          postCommitRecoveries: if (mig.postCommitRecoveries < 2) mig.postCommitRecoveries + 1 else 2,
          tornRetirementRecoveries:
            if (wasTorn)
              (if (mig.tornRetirementRecoveries < 2) mig.tornRetirementRecoveries + 1 else 2)
            else mig.tornRetirementRecoveries,
          repeatedRecoveries: nextRep,
        }
      } else {
        // Already retired across both slots: idempotent no-op (no generation burn!)
        mig' = {
          ...mig,
          crashed: false,
          repeatedRecoveries: nextRep,
        }
      },
    }
  }

  // 10. Envelope admission gate (SFC-010, SFC-027, SFC-028):
  // Admits ONLY the envelope version authorized by the committed WAL generation.
  action attemptAdmitEnvelope(envVer: int): bool = {
    val act = activeSlot(mig)
    val postCommit = act.minEnvVer >= 2 or mig.highWaterFloor >= 2
    val v1AllowedClean = envVer == 1 and not(postCommit) and mig.v1FilePresent
    val v2AllowedClean = envVer == 2 and act.minEnvVer == 2 and mig.v2FileStaged and mig.v2FileIntact and mig.v2FileDigest == 2
    val v1MutantRevive = MUT_REVIVE_V1_AFTER_FLOOR and envVer == 1 and postCommit
    all {
      not(mig.vaultFenced),
      not(mig.crashed),
      v1AllowedClean or v2AllowedClean or v1MutantRevive,
      mig' = {
        ...mig,
        admittedEnvVer: envVer,
        v1AdmittedPostCommit: mig.v1AdmittedPostCommit or (envVer == 1 and postCommit),
      },
    }
  }

  action step: bool = any {
    grantExplicitConsent,
    stageV2Envelope,
    crashBeforePublish,
    publishV2Commit,
    crashAfterPublishBeforeRetire,
    crashMidRetirementTornInactive,
    retireLegacyLogicalAndOverwriteOlderSlot,
    corruptCommittedV2Pair,
    recoverFromCrash,
    attemptAdmitEnvelope(1),
    attemptAdmitEnvelope(2),
  }

  // ==================== SFC-028 SAFETY INVARIANTS ====================

  // Postcommit states can NEVER admit v1 (even with consent or after crash before deletion)
  val invNoV1AfterCommit: bool =
    not(mig.v1AdmittedPostCommit) and
    ((mig.highWaterFloor >= 2 and not(mig.vaultFenced)) implies (
      activeSlot(mig).minEnvVer >= 2 and mig.admittedEnvVer != 1
    ))

  // WAL publish NEVER precedes staged & synced v2 envelope
  val invStageBeforePublish: bool =
    not(mig.publishedWithoutStage) and
    ((mig.highWaterFloor >= 2 and not(mig.vaultFenced) and not(mig.crashed)) implies mig.v2FileStaged)

  // Once retired, NEITHER WAL A/B slot retains legacy v1 metadata/reference and v1 file is logically removed
  val invRetiredSlotsNoLegacy: bool =
    not(mig.recoveredDivergentOrUnretired) and
    ((not(mig.vaultFenced) and not(mig.crashed) and activeSlot(mig).retiredFlag) implies (
      not(mig.v1FilePresent) and
      bothSlotsRetiredClean(mig)
    ))

  // Atomic inactive-slot write discipline: unfenced recovered states ALWAYS have >= 1 valid chained slot
  val invAtomicSlotPreservation: bool =
    not(mig.recoveredNeitherSlotUnfenced) and
    ((not(mig.vaultFenced) and not(mig.crashed)) implies (
      (slotValid(mig.slotA) or slotValid(mig.slotB)) and
      chainOk(mig.slotA, mig.slotB) and
      not(hasDivergent(mig.slotA, mig.slotB))
    ))

  // Unfenced postcommit state MUST have an intact authenticated v2 envelope pair
  val invCommittedPairOrFenced: bool =
    ((not(mig.vaultFenced) and not(mig.crashed) and activeSlot(mig).minEnvVer == 2) implies (
      mig.v2FileStaged and mig.v2FileIntact and mig.v2FileDigest == 2
    ))

  val invWalMigration: bool = and {
    invNoV1AfterCommit,
    invStageBeforePublish,
    invRetiredSlotsNoLegacy,
    invAtomicSlotPreservation,
    invCommittedPairOrFenced,
  }

  // ==================== REACHABILITY WITNESSES ====================
  val witnessMigrationRetiredAndV2Admitted: bool =
    not(mig.vaultFenced) and bothSlotsRetiredClean(mig) and not(mig.v1FilePresent) and mig.admittedEnvVer == 2
  val witnessPreCommitCrashRecovered: bool =
    not(mig.vaultFenced) and mig.preCommitRecoveries >= 1 and activeSlot(mig).minEnvVer == 1
  val witnessPostCommitCrashRecovered: bool =
    not(mig.vaultFenced) and mig.postCommitRecoveries >= 1 and bothSlotsRetiredClean(mig)
  val witnessTornRetirementRecovered: bool =
    not(mig.vaultFenced) and mig.tornRetirementRecoveries >= 1 and bothSlotsRetiredClean(mig)
  val witnessCorruptPairFenced: bool =
    mig.vaultFenced and mig.corruptPairFences >= 1
}

// Clean instantiated L2 WAL migration model (all mutant switches false)
module wasm_wal_migration {
  import wasm_wal_migration_core(
    MUT_REVIVE_V1_AFTER_FLOOR = false,
    MUT_PUBLISH_BEFORE_STAGE = false,
    MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED = false,
    MUT_CRASH_LEAVES_NEITHER_SLOT = false,
  ).*

  // Test 1: Precommit crash after staging recovers clean v1 precommit state
  run preCommitCrashRecoveryTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(crashBeforePublish)
      .then(recoverFromCrash)
      .then(attemptAdmitEnvelope(1))
      .expect(invWalMigration and witnessPreCommitCrashRecovered and mig.admittedEnvVer == 1)
  }

  // Test 2: Crash AFTER publish and BEFORE deletion -> recovery retires both slots idempotently & admits v2
  run postCommitCrashIdempotentRetirementTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(crashAfterPublishBeforeRetire)
      .then(recoverFromCrash)
      .then(recoverFromCrash)
      .then(attemptAdmitEnvelope(2))
      .expect(invWalMigration and witnessPostCommitCrashRecovered and witnessMigrationRetiredAndV2Admitted and mig.highWaterGen == 3)
  }

  // Test 3: Crash mid-retirement tearing inactive slot -> recovery ignores torn slot and completes retirement
  run tornMidRetirementRecoveryTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(crashMidRetirementTornInactive)
      .then(recoverFromCrash)
      .then(attemptAdmitEnvelope(2))
      .expect(invWalMigration and witnessTornRetirementRecovered and witnessMigrationRetiredAndV2Admitted)
  }

  // Test 4: Corrupt committed v2 pair fences vault on recovery
  run corruptCommittedPairFencesTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(corruptCommittedV2Pair)
      .then(recoverFromCrash)
      .expect(invWalMigration and witnessCorruptPairFenced)
  }
}

// Negative-Control Mutant M1 (<= 5 steps): revives/admits v1 after WAL floor raise (violates invNoV1AfterCommit)
module mut_revive_v1_after_floor {
  import wasm_wal_migration_core(
    MUT_REVIVE_V1_AFTER_FLOOR = true,
    MUT_PUBLISH_BEFORE_STAGE = false,
    MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED = false,
    MUT_CRASH_LEAVES_NEITHER_SLOT = false,
  ).*

  run reviveV1AfterFloorBreaksInvTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(attemptAdmitEnvelope(1))
      .expect(not(invNoV1AfterCommit))
  }
}

// Negative-Control Mutant M2 (<= 5 steps): publishes WAL v2 commit before staging v2 (violates invStageBeforePublish)
module mut_publish_before_stage {
  import wasm_wal_migration_core(
    MUT_REVIVE_V1_AFTER_FLOOR = false,
    MUT_PUBLISH_BEFORE_STAGE = true,
    MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED = false,
    MUT_CRASH_LEAVES_NEITHER_SLOT = false,
  ).*

  run publishBeforeStageBreaksInvTest = {
    init
      .then(grantExplicitConsent)
      .then(publishV2Commit)
      .expect(not(invStageBeforePublish))
  }
}

// Negative-Control Mutant M3 (<= 5 steps): claims retirement while leaving older v1 slot unretired (violates invRetiredSlotsNoLegacy)
module mut_crash_leaves_both_slots_unretired {
  import wasm_wal_migration_core(
    MUT_REVIVE_V1_AFTER_FLOOR = false,
    MUT_PUBLISH_BEFORE_STAGE = false,
    MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED = true,
    MUT_CRASH_LEAVES_NEITHER_SLOT = false,
  ).*

  run bothSlotsUnretiredBreaksInvTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(retireLegacyLogicalAndOverwriteOlderSlot)
      .expect(not(invRetiredSlotsNoLegacy))
  }
}

// Negative-Control Mutant M4 (<= 5 steps): crash overwrites active slot in-place leaving neither slot valid without fencing (violates invAtomicSlotPreservation)
module mut_crash_leaves_neither_slot {
  import wasm_wal_migration_core(
    MUT_REVIVE_V1_AFTER_FLOOR = false,
    MUT_PUBLISH_BEFORE_STAGE = false,
    MUT_CRASH_LEAVES_BOTH_SLOTS_UNRETIRED = false,
    MUT_CRASH_LEAVES_NEITHER_SLOT = true,
  ).*

  run neitherSlotUnfencedBreaksInvTest = {
    init
      .then(grantExplicitConsent)
      .then(stageV2Envelope)
      .then(publishV2Commit)
      .then(recoverFromCrash)
      .expect(not(invAtomicSlotPreservation))
  }
}
