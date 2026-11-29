// Formal Quint Specification: Agent Worktree Cells (Iteration 2 — Audit Hardened)
// Models:
// - 6-state cell lifecycle (`Created -> Running -> Submitted | Abandoned -> Sealed -> Reclaimed`)
// - Collector CAS lease-version fencing BEFORE any process signal or FS mutation (`P1-02 / C10`)
// - Positive process-termination observation (`ObsConfirmedDead` vs `ObsPopulated` vs `ObsError`,
//   never sealing/reclaiming on I/O error or missing worktree directory — `P0-12 / F03`)
// - Concrete host worktree inventory (`hostWts`) containing BOTH marked cell worktrees AND
//   an unmanaged hand-made human worktree (`UNMANAGED_WT`, `hasMarker == false`) — `P1-03 / F05`
// - Split crash-restartable durable operations across Git, SQLite, and FS:
//     * Submit: `supervisorPublishRef` (Git) -> `supervisorCommitSubmit` (SQLite)
//     * Reclaim: `collectorClaimFence` (SQLite) -> `collectorObserveDead`/`Error` -> `collectorSeal`
//       -> `collectorQuarantine` (FS) -> `collectorPruneMeta` (Git) -> `collectorFinishReclaim` (trash + SQLite)
//     * Land: `queuePrepareAndValidate` (exclusive `valSlotHolder` + observed `prepHead` + `validatedTree`)
//       -> `queueLandCas` (exact `prepHead == mainRev` CAS) -> `queueFinalizeLand` (drop ref + SQLite)
//       vs `queueStaleCasRefused` (clears stale prep when `prepHead != mainRev`)
//
// Authoritative spec: Agent_Worktrees_Isolation_GC_Convergence (28 Nov 2026) + Round-1 Audit F03/F05.
// Veil 2.0 / Lean 4 alignment: parameterized `cell_lifecycle_param` + concrete `cell_lifecycle`,
// zero Veil reserved tokens (`temporal`, `action`, `theory`, `pick`, `distinct`, `type`).

module cell_lifecycle_param {

  // =========================================================================
  // Parameters
  // =========================================================================

  const CELLS: Set[int]
  const UNMANAGED_WT: int
  const LEASE_TTL: int
  const SALVAGE_TTL: int
  const MAX_CLOCK: int

  // =========================================================================
  // Types
  // =========================================================================

  type CellState =
    | Unused
    | Created
    | Running
    | Submitted
    | Abandoned
    | Sealed
    | Reclaimed

  // Positive process-group observation (P0-12 / F03)
  type ProcObs =
    | ObsUnknown
    | ObsPopulated
    | ObsError
    | ObsConfirmedDead

  // Concrete host worktree inventory entry (P1-03 / F05)
  type HostWt = {
    exists: bool,
    metaExists: bool,
    locked: bool,
    hasMarker: bool,
    quarantined: bool,
  }

  type CellRec = {
    state: CellState,
    version: int,
    collectorClaimed: bool,
    collectorFence: int,
    baseRev: int,
    leaseExpires: int,
    procsAlive: bool,
    procObs: ProcObs,
    hasUnsubmittedEdits: bool,
    committedOid: int,
    candidateRefSet: bool,
    salvageRefSet: bool,
    salvageExpires: int,
    inQueue: bool,
    holdActive: bool,
    // Convergence preparation: observed head & validated tree OID (F05)
    prepHead: int,
    validatedTree: int,
    gitLanded: bool,
    landed: bool,
    conflictReturned: bool,
  }

  pure val EMPTY_WT: HostWt = {
    exists: false,
    metaExists: false,
    locked: false,
    hasMarker: false,
    quarantined: false,
  }

  pure val HUMAN_WT: HostWt = {
    exists: true,
    metaExists: true,
    locked: false,
    hasMarker: false,
    quarantined: false,
  }

  pure val EMPTY_CELL: CellRec = {
    state: Unused,
    version: 0,
    collectorClaimed: false,
    collectorFence: 0,
    baseRev: 0,
    leaseExpires: 0,
    procsAlive: false,
    procObs: ObsUnknown,
    hasUnsubmittedEdits: false,
    committedOid: 0,
    candidateRefSet: false,
    salvageRefSet: false,
    salvageExpires: 0,
    inQueue: false,
    holdActive: false,
    prepHead: 0,
    validatedTree: 0,
    gitLanded: false,
    landed: false,
    conflictReturned: false,
  }

  // =========================================================================
  // State Variables
  // =========================================================================

  var clock: int
  var registryHealthy: bool
  var diskPressure: bool
  var mainRev: int
  var mainHistory: List[int]
  var cells: int -> CellRec
  // Concrete host inventory over CELLS ∪ {UNMANAGED_WT} (F05)
  var hostWts: int -> HostWt
  // Exclusive validation slot lease: 0 = free, c ∈ CELLS = exclusively leased by c (P0-10)
  var valSlotHolder: int
  var submittedWorkIds: Set[int]
  var staleCasRefusals: int
  var lastOp: str

  // =========================================================================
  // Pure Guards & Helpers
  // =========================================================================

  pure def isLeaseLive(rec: CellRec, now: int): bool =
    (rec.state == Created or rec.state == Running) and not(rec.collectorClaimed) and now < rec.leaseExpires

  pure def canSupervisorCreate(rec: CellRec, healthy: bool, pressure: bool): bool =
    healthy and not(pressure) and rec.state == Unused

  pure def canSupervisorStart(rec: CellRec, healthy: bool, now: int): bool =
    healthy and rec.state == Created and not(rec.collectorClaimed) and now < rec.leaseExpires

  pure def canSupervisorRenew(rec: CellRec, healthy: bool, now: int, maxClock: int): bool =
    healthy and rec.state == Running and not(rec.collectorClaimed) and
    now < rec.leaseExpires and rec.leaseExpires < maxClock

  pure def canAgentEdit(rec: CellRec): bool =
    rec.state == Running and rec.procsAlive and not(rec.hasUnsubmittedEdits)

  pure def canAgentCommit(rec: CellRec): bool =
    rec.state == Running and rec.procsAlive and rec.committedOid == 0

  // Split durable submit Step A: import objects & create Git candidate ref
  pure def canSupervisorPublishRef(rec: CellRec, healthy: bool, now: int): bool =
    healthy and rec.state == Running and not(rec.collectorClaimed) and
    now < rec.leaseExpires and rec.committedOid > 0 and not(rec.candidateRefSet)

  // Split durable submit Step B: CAS SQLite Submitted & enqueue
  pure def canSupervisorCommitSubmit(rec: CellRec, healthy: bool, now: int): bool =
    healthy and rec.state == Running and not(rec.collectorClaimed) and
    now < rec.leaseExpires and rec.committedOid > 0 and rec.candidateRefSet

  pure def canSupervisorAbandon(rec: CellRec, healthy: bool): bool =
    healthy and rec.state == Running and not(rec.collectorClaimed)

  // P1-02: Collector atomically claims & fences observed lease BEFORE signaling or touching FS!
  pure def canCollectorClaimFence(rec: CellRec, healthy: bool, now: int): bool =
    healthy and not(rec.collectorClaimed) and (
      rec.state == Submitted or
      rec.state == Abandoned or
      ((rec.state == Created or rec.state == Running) and now >= rec.leaseExpires)
    )

  // P0-12: Positive observation of process termination (requires prior collector fence!)
  pure def canCollectorObserveDead(rec: CellRec, healthy: bool): bool =
    healthy and rec.collectorClaimed and rec.state != Sealed and rec.state != Reclaimed and
    rec.procObs != ObsConfirmedDead

  // P0-12: Process-inspection I/O error (blocks sealing, retains recoverable state!)
  pure def canCollectorObserveError(rec: CellRec, healthy: bool): bool =
    healthy and rec.collectorClaimed and rec.state != Sealed and rec.state != Reclaimed and
    rec.procObs != ObsConfirmedDead and rec.procObs != ObsError

  // P0-12 & P1-02: Seal REQUIRES prior collector fence AND positive ObsConfirmedDead!
  pure def canCollectorSeal(rec: CellRec, healthy: bool): bool =
    healthy and rec.collectorClaimed and
    (rec.state == Submitted or rec.state == Abandoned) and
    rec.procObs == ObsConfirmedDead and not(rec.procsAlive)

  // Split reclaim Step 3-4: Unlock + atomic quarantine (ONLY on Sealed + marked worktree!)
  pure def canCollectorQuarantine(rec: CellRec, wt: HostWt, healthy: bool, pressure: bool): bool =
    healthy and rec.collectorClaimed and rec.state == Sealed and
    rec.procObs == ObsConfirmedDead and not(rec.procsAlive) and
    wt.hasMarker and wt.exists and (not(rec.holdActive) or pressure)

  // Split reclaim Step 5: `git worktree prune` (ONLY on Sealed + marked + dir already gone!)
  pure def canCollectorPruneMeta(rec: CellRec, wt: HostWt, healthy: bool, pressure: bool): bool =
    healthy and rec.collectorClaimed and rec.state == Sealed and
    rec.procObs == ObsConfirmedDead and not(rec.procsAlive) and
    wt.hasMarker and not(wt.exists) and wt.metaExists and (not(rec.holdActive) or pressure)

  // Split reclaim Step 6 & 8: Delete trash & CAS-mark Reclaimed (ONLY after dir & meta are gone!)
  pure def canCollectorFinishReclaim(rec: CellRec, wt: HostWt, healthy: bool): bool =
    healthy and rec.collectorClaimed and rec.state == Sealed and
    rec.procObs == ObsConfirmedDead and not(rec.procsAlive) and
    not(wt.exists) and not(wt.metaExists) and not(wt.locked)

  pure def canCollectorExpireSalvage(rec: CellRec, healthy: bool, now: int): bool =
    healthy and rec.salvageRefSet and now >= rec.salvageExpires

  // P0-03 & P0-10 & F05: Acquire exclusive validation slot & freeze observed head!
  pure def canQueueAcquireValSlot(rec: CellRec, slotHolder: int): bool =
    slotHolder == 0 and rec.candidateRefSet and rec.inQueue and
    rec.committedOid > 0 and not(rec.gitLanded) and not(rec.landed) and
    rec.prepHead == 0

  // Complete sandboxed validation in the exclusively leased slot & release slot
  pure def canQueueFinishValidation(rec: CellRec, slotHolder: int, c: int): bool =
    slotHolder == c and rec.prepHead > 0 and rec.validatedTree == 0 and not(rec.gitLanded)

  // Exact CAS landing in bare object store: requires observed prepHead == current mainRev & validatedTree > 0!
  pure def canQueueLandCas(rec: CellRec, curHead: int): bool =
    rec.candidateRefSet and rec.inQueue and
    rec.committedOid > 0 and not(rec.gitLanded) and
    rec.prepHead == curHead and rec.validatedTree > 0

  // Split durable landing Step B: drop candidate ref + mark SQLite queue landed
  pure def canQueueFinalizeLand(rec: CellRec): bool =
    rec.gitLanded and not(rec.landed)

  // Stale CAS refusal: fires ONLY when prepared head != current mainRev; clears stale prep so it must re-validate!
  pure def canQueueStaleCasRefused(rec: CellRec, curHead: int): bool =
    rec.prepHead > 0 and rec.prepHead != curHead and not(rec.gitLanded)

  pure def canQueueRejectConflict(rec: CellRec, slotHolder: int, c: int): bool =
    rec.candidateRefSet and rec.inQueue and not(rec.gitLanded) and
    (slotHolder == 0 or slotHolder == c)

  // =========================================================================
  // Init
  // =========================================================================

  action init: bool = all {
    clock' = 0,
    registryHealthy' = true,
    diskPressure' = false,
    mainRev' = 1,
    mainHistory' = List(1),
    cells' = CELLS.mapBy(_ => EMPTY_CELL),
    hostWts' = CELLS.union(Set(UNMANAGED_WT)).mapBy(w =>
      if (CELLS.contains(w)) EMPTY_WT else HUMAN_WT
    ),
    valSlotHolder' = 0,
    submittedWorkIds' = Set(),
    staleCasRefusals' = 0,
    lastOp' = "init",
  }

  // =========================================================================
  // Actions
  // =========================================================================

  action supervisorCreateCell(c: int): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorCreate(rec, registryHealthy, diskPressure),
      cells' = cells.put(c, {
        ...rec,
        state: Created,
        version: 1,
        baseRev: mainRev,
        leaseExpires: clock + LEASE_TTL,
        procsAlive: false,
        procObs: ObsUnknown,
      }),
      hostWts' = hostWts.put(c, {
        exists: true,
        metaExists: true,
        locked: true,
        hasMarker: true,
        quarantined: false,
      }),
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorCreateCell",
    }
  }

  action supervisorStartRunning(c: int): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorStart(rec, registryHealthy, clock),
      cells' = cells.put(c, {
        ...rec,
        state: Running,
        version: rec.version + 1,
        leaseExpires: clock + LEASE_TTL,
        procsAlive: true,
        procObs: ObsPopulated,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorStartRunning",
    }
  }

  action supervisorRenewLease(c: int): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorRenew(rec, registryHealthy, clock, MAX_CLOCK),
      cells' = cells.put(c, {
        ...rec,
        version: rec.version + 1,
        leaseExpires: clock + LEASE_TTL,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorRenewLease",
    }
  }

  action agentWriteEdits(c: int): bool = {
    val rec = cells.get(c)
    all {
      canAgentEdit(rec),
      cells' = cells.put(c, { ...rec, hasUnsubmittedEdits: true }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "agentWriteEdits",
    }
  }

  action agentLocalCommit(c: int): bool = {
    val rec = cells.get(c)
    all {
      canAgentCommit(rec),
      cells' = cells.put(c, {
        ...rec,
        committedOid: c * 100 + rec.version,
        hasUnsubmittedEdits: false,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "agentLocalCommit",
    }
  }

  // Split durable submit Step A: import private cell objects & publish Git refs/candidates/<c>
  action supervisorPublishRef(c: int): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorPublishRef(rec, registryHealthy, clock),
      cells' = cells.put(c, { ...rec, candidateRefSet: true }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorPublishRef",
    }
  }

  // Split durable submit Step B: CAS SQLite state=Submitted & enqueue
  action supervisorCommitSubmit(c: int): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorCommitSubmit(rec, registryHealthy, clock),
      cells' = cells.put(c, {
        ...rec,
        state: Submitted,
        version: rec.version + 1,
        procsAlive: false,
        inQueue: true,
      }),
      submittedWorkIds' = submittedWorkIds.union(Set(c)),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorCommitSubmit",
    }
  }

  action supervisorAbandonOnCrash(c: int, placeHold: bool): bool = {
    val rec = cells.get(c)
    all {
      canSupervisorAbandon(rec, registryHealthy),
      cells' = cells.put(c, {
        ...rec,
        state: Abandoned,
        version: rec.version + 1,
        holdActive: placeHold,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "supervisorAbandonOnCrash",
    }
  }

  // P1-02: Collector atomically claims & fences observed lease version BEFORE signaling or touching FS!
  action collectorClaimFence(c: int): bool = {
    val rec = cells.get(c)
    val nextState = if (rec.state == Created or rec.state == Running) Abandoned else rec.state
    all {
      canCollectorClaimFence(rec, registryHealthy, clock),
      cells' = cells.put(c, {
        ...rec,
        state: nextState,
        version: rec.version + 1,
        collectorClaimed: true,
        collectorFence: rec.collectorFence + 1,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorClaimFence",
    }
  }

  // P0-12: Positive confirmation of cgroup kill / empty cgroup
  action collectorObserveDead(c: int): bool = {
    val rec = cells.get(c)
    all {
      canCollectorObserveDead(rec, registryHealthy),
      cells' = cells.put(c, {
        ...rec,
        procsAlive: false,
        procObs: ObsConfirmedDead,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorObserveDead",
    }
  }

  // P0-12: Process-inspection I/O error -> blocks sealing, retains recoverable state!
  action collectorObserveError(c: int): bool = {
    val rec = cells.get(c)
    all {
      canCollectorObserveError(rec, registryHealthy),
      cells' = cells.put(c, { ...rec, procObs: ObsError }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorObserveError",
    }
  }

  // P0-12 & P1-02: Seal ONLY after collector fence AND positive ObsConfirmedDead!
  action collectorSeal(c: int): bool = {
    val rec = cells.get(c)
    val shouldSalvage = not(rec.candidateRefSet) and rec.hasUnsubmittedEdits and not(rec.salvageRefSet)
    all {
      canCollectorSeal(rec, registryHealthy),
      cells' = cells.put(c, {
        ...rec,
        state: Sealed,
        version: rec.version + 1,
        salvageRefSet: if (shouldSalvage) true else rec.salvageRefSet,
        salvageExpires: if (shouldSalvage) clock + SALVAGE_TTL else rec.salvageExpires,
        hasUnsubmittedEdits: false,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorSeal",
    }
  }

  // Split reclaim Step 3-4: Unlock + atomic quarantine on marked Sealed worktree ONLY
  action collectorQuarantine(c: int): bool = {
    val rec = cells.get(c)
    val wt = hostWts.get(c)
    all {
      canCollectorQuarantine(rec, wt, registryHealthy, diskPressure),
      hostWts' = hostWts.put(c, {
        ...wt,
        locked: false,
        exists: false,
        quarantined: true,
      }),
      cells' = cells.put(c, { ...rec, holdActive: false }),
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorQuarantine",
    }
  }

  // Split reclaim Step 5: Checked `git worktree prune` after dir is gone
  action collectorPruneMeta(c: int): bool = {
    val rec = cells.get(c)
    val wt = hostWts.get(c)
    all {
      canCollectorPruneMeta(rec, wt, registryHealthy, diskPressure),
      hostWts' = hostWts.put(c, { ...wt, locked: false, metaExists: false }),
      cells' = cells.put(c, { ...rec, holdActive: false }),
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorPruneMeta",
    }
  }

  // Split reclaim Step 6 & 8: Delete trash synchronously & CAS-mark Reclaimed
  action collectorFinishReclaim(c: int): bool = {
    val rec = cells.get(c)
    val wt = hostWts.get(c)
    all {
      canCollectorFinishReclaim(rec, wt, registryHealthy),
      hostWts' = hostWts.put(c, { ...wt, quarantined: false }),
      cells' = cells.put(c, {
        ...rec,
        state: Reclaimed,
        version: rec.version + 1,
      }),
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorFinishReclaim",
    }
  }

  action collectorExpireSalvage(c: int): bool = {
    val rec = cells.get(c)
    all {
      canCollectorExpireSalvage(rec, registryHealthy, clock),
      cells' = cells.put(c, { ...rec, salvageRefSet: false }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "collectorExpireSalvage",
    }
  }

  // F05: Acquire exclusive validation slot & freeze observed head
  action queueAcquireValSlot(c: int): bool = {
    val rec = cells.get(c)
    all {
      canQueueAcquireValSlot(rec, valSlotHolder),
      valSlotHolder' = c,
      cells' = cells.put(c, {
        ...rec,
        prepHead: mainRev,
        validatedTree: 0,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "queueAcquireValSlot",
    }
  }

  // F05: Finish sandboxed validation inside exclusive slot & release slot
  action queueFinishValidation(c: int): bool = {
    val rec = cells.get(c)
    all {
      canQueueFinishValidation(rec, valSlotHolder, c),
      valSlotHolder' = 0,
      cells' = cells.put(c, {
        ...rec,
        validatedTree: c * 100 + rec.prepHead,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "queueFinishValidation",
    }
  }

  // Split landing Step A: Exact CAS update of refs/heads/main when prepHead == mainRev & validatedTree > 0
  action queueLandCas(c: int): bool = {
    val rec = cells.get(c)
    val nextRev = mainRev + 1
    all {
      canQueueLandCas(rec, mainRev),
      mainRev' = nextRev,
      mainHistory' = mainHistory.append(nextRev),
      valSlotHolder' = valSlotHolder,
      cells' = cells.put(c, {
        ...rec,
        prepHead: 0,
        gitLanded: true,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "queueLandCas",
    }
  }

  // Split landing Step B (crash-restartable): drop Git candidate ref & mark SQLite landed
  action queueFinalizeLand(c: int): bool = {
    val rec = cells.get(c)
    all {
      canQueueFinalizeLand(rec),
      cells' = cells.put(c, {
        ...rec,
        candidateRefSet: false,
        inQueue: false,
        landed: true,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "queueFinalizeLand",
    }
  }

  // Stale CAS refusal: fires ONLY when prepared head != current mainRev; clears stale prep!
  action queueStaleCasRefused(c: int): bool = {
    val rec = cells.get(c)
    all {
      canQueueStaleCasRefused(rec, mainRev),
      staleCasRefusals' = staleCasRefusals + 1,
      valSlotHolder' = if (valSlotHolder == c) 0 else valSlotHolder,
      cells' = cells.put(c, { ...rec, prepHead: 0, validatedTree: 0 }),
      hostWts' = hostWts,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      submittedWorkIds' = submittedWorkIds,
      lastOp' = "queueStaleCasRefused",
    }
  }

  action queueRejectConflict(c: int): bool = {
    val rec = cells.get(c)
    all {
      canQueueRejectConflict(rec, valSlotHolder, c),
      valSlotHolder' = if (valSlotHolder == c) 0 else valSlotHolder,
      cells' = cells.put(c, {
        ...rec,
        candidateRefSet: false,
        inQueue: false,
        prepHead: 0,
        validatedTree: 0,
        conflictReturned: true,
      }),
      hostWts' = hostWts,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "queueRejectConflict",
    }
  }

  // Environment fault: user deletes cell directory by hand (does NOT stop processes or allow sealing!)
  action hostMissingDirFault(c: int): bool = {
    val rec = cells.get(c)
    val wt = hostWts.get(c)
    all {
      rec.state == Abandoned,
      wt.hasMarker and wt.exists,
      hostWts' = hostWts.put(c, { ...wt, exists: false }),
      cells' = cells,
      clock' = clock,
      registryHealthy' = registryHealthy,
      diskPressure' = diskPressure,
      mainRev' = mainRev,
      mainHistory' = mainHistory,
      valSlotHolder' = valSlotHolder,
      submittedWorkIds' = submittedWorkIds,
      staleCasRefusals' = staleCasRefusals,
      lastOp' = "hostMissingDirFault",
    }
  }

  action tickClock: bool = all {
    clock < MAX_CLOCK,
    clock' = clock + 1,
    registryHealthy' = registryHealthy,
    diskPressure' = diskPressure,
    mainRev' = mainRev,
    mainHistory' = mainHistory,
    cells' = cells,
    hostWts' = hostWts,
    valSlotHolder' = valSlotHolder,
    submittedWorkIds' = submittedWorkIds,
    staleCasRefusals' = staleCasRefusals,
    lastOp' = "tickClock",
  }

  action setRegistryHealth(healthy: bool): bool = all {
    registryHealthy != healthy,
    registryHealthy' = healthy,
    clock' = clock,
    diskPressure' = diskPressure,
    mainRev' = mainRev,
    mainHistory' = mainHistory,
    cells' = cells,
    hostWts' = hostWts,
    valSlotHolder' = valSlotHolder,
    submittedWorkIds' = submittedWorkIds,
    staleCasRefusals' = staleCasRefusals,
    lastOp' = "setRegistryHealth",
  }

  action setDiskPressure(pressure: bool): bool = all {
    diskPressure != pressure,
    diskPressure' = pressure,
    clock' = clock,
    registryHealthy' = registryHealthy,
    mainRev' = mainRev,
    mainHistory' = mainHistory,
    cells' = cells,
    hostWts' = hostWts,
    valSlotHolder' = valSlotHolder,
    submittedWorkIds' = submittedWorkIds,
    staleCasRefusals' = staleCasRefusals,
    lastOp' = "setDiskPressure",
  }

  // =========================================================================
  // Step
  // =========================================================================

  action step: bool = {
    nondet c = CELLS.oneOf()
    any {
      supervisorCreateCell(c),
      supervisorStartRunning(c),
      supervisorRenewLease(c),
      agentWriteEdits(c),
      agentLocalCommit(c),
      supervisorPublishRef(c),
      supervisorCommitSubmit(c),
      supervisorAbandonOnCrash(c, false),
      supervisorAbandonOnCrash(c, true),
      collectorClaimFence(c),
      collectorObserveDead(c),
      collectorObserveError(c),
      collectorSeal(c),
      collectorQuarantine(c),
      collectorPruneMeta(c),
      collectorFinishReclaim(c),
      collectorExpireSalvage(c),
      queueAcquireValSlot(c),
      queueFinishValidation(c),
      queueLandCas(c),
      queueFinalizeLand(c),
      queueStaleCasRefused(c),
      queueRejectConflict(c),
      hostMissingDirFault(c),
      tickClock,
      setRegistryHealth(false),
      setRegistryHealth(true),
      setDiskPressure(true),
      setDiskPressure(false),
    }
  }

  // =========================================================================
  // Safety Invariants (All 10 + Master Conjunction)
  // =========================================================================

  // I1: Never delete/quarantine/unlock a worktree while its lease is live.
  val invNeverDeleteLiveLease: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      val wt = hostWts.get(c)
      isLeaseLive(rec, clock) implies
        (wt.exists and wt.metaExists and wt.locked and not(wt.quarantined))
    })

  // I2: Collector never quarantines or prunes metadata before Sealing.
  val invNoDeleteBeforeSeal: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      val wt = hostWts.get(c)
      (rec.state == Created or rec.state == Running or rec.state == Submitted or rec.state == Abandoned)
        implies (wt.metaExists and not(wt.quarantined))
    })

  // I3 (P0-12 / F03): Sealing requires collector fence + positive ObsConfirmedDead + zero live procs.
  val invProcsDeadOnceSealed: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      (rec.state == Sealed or rec.state == Reclaimed) implies
        (rec.collectorClaimed and rec.procObs == ObsConfirmedDead and not(rec.procsAlive))
    })

  // I4: Reclaimed cells leave zero host residue (no procs, no dir, no meta, no lock, no trash).
  val invReclaimedClean: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      val wt = hostWts.get(c)
      (rec.state == Reclaimed) implies
        (not(rec.procsAlive) and not(wt.exists) and not(wt.metaExists) and
         not(wt.locked) and not(wt.quarantined))
    })

  // I5 (F05): Concrete unmanaged human worktree in hostWts is NEVER unlocked/quarantined/deleted.
  val invUnmanagedUntouched: bool =
    not(CELLS.contains(UNMANAGED_WT)) implies {
      val hwt = hostWts.get(UNMANAGED_WT)
      hwt.exists and hwt.metaExists and not(hwt.hasMarker) and not(hwt.quarantined)
    }

  // I6: Zero lost submitted work across split Git/SQLite crashes.
  val invSubmittedNeverLost: bool =
    submittedWorkIds.forall(c => {
      val rec = cells.get(c)
      rec.candidateRefSet or rec.gitLanded or rec.landed or rec.conflictReturned
    })

  // I7: Monotonic CAS main history.
  val invMonotonicMainCas: bool =
    mainRev == mainHistory.length() and mainRev >= 1

  // I8: Every submitted, git-landed, or landed cell has a valid commit OID.
  val invSubmittedHasCommit: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      (rec.state == Submitted or rec.gitLanded or rec.landed) implies (rec.committedOid > 0)
    })

  // I9 (P0-10): Exclusive validation slot lease — at most one active in-flight validation holds the slot.
  val invExclusiveValSlot: bool =
    valSlotHolder == 0 or (CELLS.contains(valSlotHolder) and cells.get(valSlotHolder).prepHead > 0 and cells.get(valSlotHolder).validatedTree == 0)

  // I10 (P1-02): Collector fence exclusivity — once collectorClaimed, cell is never live-leased.
  val invFencedExcludesLiveLease: bool =
    CELLS.forall(c => {
      val rec = cells.get(c)
      rec.collectorClaimed implies (rec.state != Created and rec.state != Running and rec.collectorFence >= 1)
    })

  val invAllSafety: bool = and {
    invNeverDeleteLiveLease,
    invNoDeleteBeforeSeal,
    invProcsDeadOnceSealed,
    invReclaimedClean,
    invUnmanagedUntouched,
    invSubmittedNeverLost,
    invMonotonicMainCas,
    invSubmittedHasCommit,
    invExclusiveValSlot,
    invFencedExcludesLiveLease,
  }

  // =========================================================================
  // Reachability Witnesses
  // =========================================================================

  val witCreated: bool = CELLS.exists(c => cells.get(c).state == Created)
  val witRunning: bool = CELLS.exists(c => cells.get(c).state == Running)
  val witSubmitted: bool = CELLS.exists(c => cells.get(c).state == Submitted)
  val witAbandoned: bool = CELLS.exists(c => cells.get(c).state == Abandoned)
  val witSealed: bool = CELLS.exists(c => cells.get(c).state == Sealed)
  val witReclaimed: bool = CELLS.exists(c => cells.get(c).state == Reclaimed)
  val witSalvaged: bool = CELLS.exists(c => cells.get(c).salvageRefSet)
  val witObsErrorBlocked: bool = CELLS.exists(c => cells.get(c).procObs == ObsError)
  val witLandedAfterReclaim: bool =
    CELLS.exists(c => cells.get(c).state == Reclaimed and cells.get(c).landed)
  val witConflictReturned: bool =
    CELLS.exists(c => cells.get(c).conflictReturned)
  val witStaleCasRefused: bool = staleCasRefusals > 0
}

// Concrete bounded 3-cell instance for quint run & Apalache BMC
module cell_lifecycle {
  import cell_lifecycle_param(
    CELLS = Set(1, 2, 3),
    UNMANAGED_WT = 99,
    LEASE_TTL = 2,
    SALVAGE_TTL = 2,
    MAX_CLOCK = 8,
  ).*
}

// =============================================================================
// Opus 01b GC Hardening Extension (`W7.3`/`W5.2`, `W9.6`, `W9.4`, `W7.2`, `W9.2`)
// Models:
// - Multi-collector lease & explicit takeover fencing (`W9.4`, COLLECTORS = {1, 2})
// - Starting-cell cgroup-observation grace window (`W7.3`/`W5.2`): never abandon
//   a Starting cell before cgroup creation is observed or on observation error
// - Concurrent create vs Row-3 reconcile check (`W9.6`): Row 3 re-checks SQLite
//   and never quarantines a registered non-reclaimed cell directory
// - Crash after salvage update-ref (`W7.2`): recovery before seal preserves
//   existing `refs/salvage/<cell>` and its expiry timestamp
// - Live-cell guard on `prune_now` (`W9.2`): refuses immediate prune while any
//   cell is Created, Starting, or Running
// =============================================================================
module cell_lifecycle_gc_hardened {
  pure val CELLS: Set[int] = Set(1, 2)
  pure val COLLECTORS: Set[int] = Set(1, 2)
  pure val LEASE_TTL: int = 2
  pure val COLLECTOR_LEASE_TTL: int = 2
  pure val STARTUP_GRACE: int = 1
  pure val SALVAGE_TTL: int = 2
  pure val MAX_CLOCK: int = 8

  type GcCellState =
    | GcUnused
    | GcCreated
    | GcStarting
    | GcRunning
    | GcAbandoned
    | GcSealed
    | GcReclaimed

  type GcProcObs =
    | GcObsAbsent
    | GcObsPopulated
    | GcObsEmpty
    | GcObsError

  type GcCellRec = {
    state: GcCellState,
    startedAt: int,
    cgroupObserved: bool,
    leaseExpires: int,
    collectorOwner: int,
    collectorFence: int,
    collectorLeaseExpires: int,
    salvageOnDisk: bool,
    salvageRecorded: bool,
    salvageExpires: int,
    dirExists: bool,
    metaExists: bool,
    quarantined: bool,
    procObs: GcProcObs,
  }

  pure val EMPTY_GC_CELL: GcCellRec = {
    state: GcUnused,
    startedAt: 0,
    cgroupObserved: false,
    leaseExpires: 0,
    collectorOwner: 0,
    collectorFence: 0,
    collectorLeaseExpires: 0,
    salvageOnDisk: false,
    salvageRecorded: false,
    salvageExpires: 0,
    dirExists: false,
    metaExists: false,
    quarantined: false,
    procObs: GcObsAbsent,
  }

  var clock: int
  var healthy: bool
  var cells: int -> GcCellRec
  var maxFenceSeen: int -> int
  var pruneNowCount: int
  var staleRow3DeletedRegistered: bool

  pure def hasLiveCell(cs: int -> GcCellRec): bool =
    CELLS.exists(c => {
      val s = cs.get(c).state
      s == GcCreated or s == GcStarting or s == GcRunning
    })

  action init: bool = all {
    clock' = 0,
    healthy' = true,
    cells' = CELLS.mapBy(_ => EMPTY_GC_CELL),
    maxFenceSeen' = CELLS.mapBy(_ => 0),
    pruneNowCount' = 0,
    staleRow3DeletedRegistered' = false,
  }

  // W9.6 Step A: SQLite record allocated and cell directory created BEFORE git metadata finishes
  action supervisorCreateRegisterAndDir(c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcUnused,
      cells' = cells.put(c, {
        ...r,
        state: GcCreated,
        leaseExpires: clock + LEASE_TTL,
        dirExists: true,
        metaExists: false,
      }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W9.6 Step B: Git worktree metadata completes
  action supervisorFinishMeta(c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcCreated,
      r.dirExists and not(r.metaExists),
      cells' = cells.put(c, { ...r, metaExists: true }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W9.6 Reconcile Row 3: re-checks SQLite before quarantining a dir with missing git metadata!
  action collectorReconcileRow3Check(c: int): bool = {
    val r = cells.get(c)
    val inRegistryNonReclaimed = r.state != GcUnused and r.state != GcReclaimed
    all {
      healthy,
      r.dirExists and not(r.metaExists),
      // Fixed W9.6 guard: only quarantine if NOT registered in SQLite!
      not(inRegistryNonReclaimed),
      cells' = cells.put(c, { ...r, dirExists: false, quarantined: true }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.3 Step A: Begin spawning sandboxed process — keep cell in GcStarting until cgroup observed!
  action supervisorBeginStart(c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcCreated,
      r.metaExists,
      clock < r.leaseExpires,
      cells' = cells.put(c, {
        ...r,
        state: GcStarting,
        startedAt: clock,
        cgroupObserved: false,
        procObs: GcObsAbsent,
      }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.3 Step B: Positive cgroup creation observed -> transition Starting -> Running!
  action supervisorObserveCgroupAndRun(c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcStarting,
      clock < r.leaseExpires,
      cells' = cells.put(c, {
        ...r,
        state: GcRunning,
        cgroupObserved: true,
        procObs: GcObsPopulated,
      }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // Process dies or cgroup observation fails
  action envSetProcObs(c: int, obs: GcProcObs): bool = {
    val r = cells.get(c)
    all {
      r.state == GcRunning or r.state == GcAbandoned,
      r.procObs != obs,
      cells' = cells.put(c, { ...r, procObs: obs }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.3 / W5.2 Row 7: ONLY abandon Running cell when confirmed dead (NEVER Starting, NEVER on ObsError!)
  action collectorRow7Abandon(c: int): bool = {
    val r = cells.get(c)
    val deadOk =
      (r.procObs == GcObsEmpty) or
      (r.procObs == GcObsAbsent and (r.cgroupObserved or clock >= r.startedAt + STARTUP_GRACE))
    all {
      healthy,
      r.state == GcRunning,
      r.procObs != GcObsError and r.procObs != GcObsPopulated,
      deadOk,
      cells' = cells.put(c, { ...r, state: GcAbandoned }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W9.4 Initial collector claim (no existing owner)
  action collectorClaimInitial(col: int, c: int): bool = {
    val r = cells.get(c)
    val eligible =
      r.state == GcAbandoned or
      ((r.state == GcCreated or r.state == GcStarting or r.state == GcRunning) and clock >= r.leaseExpires)
    val nf = r.collectorFence + 1
    all {
      healthy,
      eligible,
      r.collectorOwner == 0,
      cells' = cells.put(c, {
        ...r,
        state: GcAbandoned,
        collectorOwner: col,
        collectorFence: nf,
        collectorLeaseExpires: clock + COLLECTOR_LEASE_TTL,
      }),
      maxFenceSeen' = maxFenceSeen.put(c, nf),
      clock' = clock,
      healthy' = healthy,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W9.4 Crashed collector takeover: ONLY when previous collector's lease has expired!
  action collectorTakeover(col: int, c: int): bool = {
    val r = cells.get(c)
    val nf = r.collectorFence + 1
    all {
      healthy,
      r.state == GcAbandoned or r.state == GcSealed,
      r.collectorOwner != 0,
      r.collectorOwner != col,
      clock >= r.collectorLeaseExpires,
      cells' = cells.put(c, {
        ...r,
        collectorOwner: col,
        collectorFence: nf,
        collectorLeaseExpires: clock + COLLECTOR_LEASE_TTL,
      }),
      maxFenceSeen' = maxFenceSeen.put(c, nf),
      clock' = clock,
      healthy' = healthy,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.2 Step A: Collector writes refs/salvage/<c> to hub.git and may crash BEFORE SQLite seal!
  action collectorWriteSalvageRef(col: int, c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcAbandoned,
      r.collectorOwner == col,
      clock < r.collectorLeaseExpires,
      r.procObs == GcObsAbsent or r.procObs == GcObsEmpty,
      not(r.salvageOnDisk),
      cells' = cells.put(c, { ...r, salvageOnDisk: true }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.2 Step B: Seal checks hub.git for pre-existing refs/salvage/<c> so salvage ref & expiry are ALWAYS preserved!
  action collectorSealChecked(col: int, c: int): bool = {
    val r = cells.get(c)
    val hasSalvage = r.salvageRecorded or r.salvageOnDisk
    val sexp = if (hasSalvage) clock + SALVAGE_TTL else 0
    all {
      healthy,
      r.state == GcAbandoned,
      r.collectorOwner == col,
      r.collectorFence >= 1,
      clock < r.collectorLeaseExpires,
      r.procObs == GcObsAbsent or r.procObs == GcObsEmpty,
      cells' = cells.put(c, {
        ...r,
        state: GcSealed,
        salvageRecorded: hasSalvage,
        salvageExpires: sexp,
      }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // Finish reclaim for sealed cell
  action collectorFinish(col: int, c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.state == GcSealed,
      r.collectorOwner == col,
      clock < r.collectorLeaseExpires,
      cells' = cells.put(c, {
        ...r,
        state: GcReclaimed,
        dirExists: false,
        metaExists: false,
        quarantined: false,
      }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W7.2 Expire recorded salvage ref after TTL
  action collectorExpireSalvageRef(c: int): bool = {
    val r = cells.get(c)
    all {
      healthy,
      r.salvageRecorded,
      clock >= r.salvageExpires,
      cells' = cells.put(c, { ...r, salvageOnDisk: false, salvageRecorded: false }),
      clock' = clock,
      healthy' = healthy,
      maxFenceSeen' = maxFenceSeen,
      pruneNowCount' = pruneNowCount,
      staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
    }
  }

  // W9.2: `git gc --prune=now` guarded — ONLY enabled when ZERO cells are Created/Starting/Running!
  action collectorHubPruneNow: bool = all {
    healthy,
    not(hasLiveCell(cells)),
    pruneNowCount' = pruneNowCount + 1,
    clock' = clock,
    healthy' = healthy,
    cells' = cells,
    maxFenceSeen' = maxFenceSeen,
    staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
  }

  action tickClock: bool = all {
    clock < MAX_CLOCK,
    clock' = clock + 1,
    healthy' = healthy,
    cells' = cells,
    maxFenceSeen' = maxFenceSeen,
    pruneNowCount' = pruneNowCount,
    staleRow3DeletedRegistered' = staleRow3DeletedRegistered,
  }

  action step: bool = {
    nondet c = CELLS.oneOf()
    nondet col = COLLECTORS.oneOf()
    any {
      supervisorCreateRegisterAndDir(c),
      supervisorFinishMeta(c),
      collectorReconcileRow3Check(c),
      supervisorBeginStart(c),
      supervisorObserveCgroupAndRun(c),
      envSetProcObs(c, GcObsEmpty),
      envSetProcObs(c, GcObsAbsent),
      envSetProcObs(c, GcObsError),
      collectorRow7Abandon(c),
      collectorClaimInitial(col, c),
      collectorTakeover(col, c),
      collectorWriteSalvageRef(col, c),
      collectorSealChecked(col, c),
      collectorFinish(col, c),
      collectorExpireSalvageRef(c),
      collectorHubPruneNow,
      tickClock,
    }
  }

  // W9.4: Monotonic collector fences (never decreases, positive whenever owned)
  val invMonotonicFence: bool =
    CELLS.forall(c => {
      val r = cells.get(c)
      r.collectorFence == maxFenceSeen.get(c) and
      (r.collectorOwner != 0 implies r.collectorFence >= 1)
    })

  // W7.3 / W5.2: Starting cell is NEVER prematurely claimed/sealed/reclaimed while lease is live
  val invStartingCellSafe: bool =
    CELLS.forall(c => {
      val r = cells.get(c)
      (r.state == GcStarting and clock < r.leaseExpires) implies
        (r.collectorOwner == 0 and r.dirExists and not(r.quarantined))
    })

  // W9.6: No registered non-reclaimed cell directory is ever quarantined by Row 3
  val invRow3NeverDeletesRegistered: bool =
    not(staleRow3DeletedRegistered) and
    CELLS.forall(c => {
      val r = cells.get(c)
      (r.state == GcCreated or r.state == GcStarting or r.state == GcRunning) implies
        (r.dirExists and not(r.quarantined))
    })

  // W7.2: Any Sealed or Reclaimed cell with an existing salvage ref on disk MUST have it recorded with expiry!
  val invSalvageNeverLostAcrossCrash: bool =
    CELLS.forall(c => {
      val r = cells.get(c)
      ((r.state == GcSealed or r.state == GcReclaimed) and r.salvageOnDisk) implies
        (r.salvageRecorded and r.salvageExpires > 0)
    })

  // W9.2: Sealed/Reclaimed always requires confirmed dead observation (never ObsError/ObsPopulated)
  val invSealedConfirmedDead: bool =
    CELLS.forall(c => {
      val r = cells.get(c)
      (r.state == GcSealed or r.state == GcReclaimed) implies
        (r.collectorOwner != 0 and (r.procObs == GcObsAbsent or r.procObs == GcObsEmpty))
    })

  val invAllGcHardened: bool = and {
    invMonotonicFence,
    invStartingCellSafe,
    invRow3NeverDeletesRegistered,
    invSalvageNeverLostAcrossCrash,
    invSealedConfirmedDead,
  }

  // Witnesses proving takeover, salvage recovery, and prune_now are all reachable
  val witTakeoverOccurred: bool = CELLS.exists(c => cells.get(c).collectorFence >= 2)
  val witSalvageRecoveredAndExpired: bool =
    CELLS.exists(c => cells.get(c).state == GcReclaimed and not(cells.get(c).salvageOnDisk))
  val witPruneNowSafe: bool = pruneNowCount > 0
}
