// Scenario & Audit-Hardening Tests for spec/cell_lifecycle.qnt
module cell_lifecycle_test {
  import cell_lifecycle_param(
    CELLS = Set(1, 2, 3),
    UNMANAGED_WT = 99,
    LEASE_TTL = 2,
    SALVAGE_TTL = 2,
    MAX_CLOCK = 8,
  ).* from "./cell_lifecycle"

  run domainAssumptionsTest = all {
    CELLS.size() == 3,
    not(CELLS.contains(UNMANAGED_WT)),
    LEASE_TTL > 0,
    SALVAGE_TTL > 0,
    MAX_CLOCK > LEASE_TTL,
  }

  // Gate 6 + F05: Split submit -> fenced reclaim -> prepare & validate -> CAS land -> finalize with ZERO worktrees alive!
  run submitReclaimThenLandTest =
    init
      .then(supervisorCreateCell(1))
      .then(supervisorStartRunning(1))
      .then(agentLocalCommit(1))
      .then(supervisorPublishRef(1))
      .then(supervisorCommitSubmit(1))
      .then(collectorClaimFence(1))
      .then(collectorObserveDead(1))
      .then(collectorSeal(1))
      .then(collectorQuarantine(1))
      .then(collectorPruneMeta(1))
      .then(collectorFinishReclaim(1))
      .expect(cells.get(1).state == Reclaimed and not(hostWts.get(1).exists) and cells.get(1).candidateRefSet)
      .then(queueAcquireValSlot(1))
      .expect(valSlotHolder == 1 and cells.get(1).prepHead == 1 and cells.get(1).validatedTree == 0)
      .then(queueFinishValidation(1))
      .expect(valSlotHolder == 0 and cells.get(1).prepHead == 1 and cells.get(1).validatedTree > 0)
      .then(queueLandCas(1))
      .expect(mainRev == 2 and cells.get(1).gitLanded)
      .then(queueFinalizeLand(1))
      .expect(cells.get(1).landed and not(cells.get(1).candidateRefSet) and invAllSafety)

  // P0-12 / F03: Process observation I/O error & missing dir MUST block sealing until positive ObsConfirmedDead!
  run obsErrorAndMissingDirBlockSealTest =
    init
      .then(supervisorCreateCell(2))
      .then(supervisorStartRunning(2))
      .then(agentWriteEdits(2))
      .then(tickClock)
      .then(tickClock)
      .then(collectorClaimFence(2))
      .expect(cells.get(2).collectorClaimed and cells.get(2).state == Abandoned)
      .then(hostMissingDirFault(2))
      .expect(not(hostWts.get(2).exists) and cells.get(2).procsAlive)
      .then(collectorObserveError(2))
      .expect(cells.get(2).procObs == ObsError and not(canCollectorSeal(cells.get(2), registryHealthy)))
      .then(collectorObserveDead(2))
      .then(collectorSeal(2))
      .expect(cells.get(2).state == Sealed and cells.get(2).salvageRefSet and not(cells.get(2).procsAlive))
      .then(collectorPruneMeta(2))
      .then(collectorFinishReclaim(2))
      .expect(cells.get(2).state == Reclaimed and invAllSafety)
      .then(tickClock)
      .then(tickClock)
      .then(collectorExpireSalvage(2))
      .expect(not(cells.get(2).salvageRefSet) and invAllSafety)

  // P1-02: Collector claim fence blocks late supervisor renewal/publish; registry outage fails closed!
  run collectorFenceAndFailClosedTest =
    init
      .then(supervisorCreateCell(1))
      .then(supervisorStartRunning(1))
      .then(tickClock)
      .then(tickClock)
      .then(setRegistryHealth(false))
      .expect(not(canCollectorClaimFence(cells.get(1), registryHealthy, clock)))
      .then(setRegistryHealth(true))
      .then(collectorClaimFence(1))
      .expect(cells.get(1).collectorClaimed and not(canSupervisorRenew(cells.get(1), registryHealthy, clock, MAX_CLOCK)))
      .expect(invAllSafety)

  // F05: Concrete unmanaged human worktree in hostWts stays 100% untouched throughout full cell reclaim!
  run unmanagedHumanWorktreeUntouchedTest =
    init
      .then(supervisorCreateCell(1))
      .then(supervisorStartRunning(1))
      .then(supervisorAbandonOnCrash(1, false))
      .then(collectorClaimFence(1))
      .then(collectorObserveDead(1))
      .then(collectorSeal(1))
      .then(collectorQuarantine(1))
      .then(collectorPruneMeta(1))
      .then(collectorFinishReclaim(1))
      .expect(not(hostWts.get(1).exists) and hostWts.get(UNMANAGED_WT).exists and not(hostWts.get(UNMANAGED_WT).quarantined) and invAllSafety)

  // P0-10 & F05: Exclusive validation slot prevents concurrent validation; racing head triggers real stale CAS refusal!
  run exclusiveSlotAndStaleCasRaceTest =
    init
      .then(supervisorCreateCell(1))
      .then(supervisorCreateCell(2))
      .then(supervisorStartRunning(1))
      .then(supervisorStartRunning(2))
      .then(agentLocalCommit(1))
      .then(agentLocalCommit(2))
      .then(supervisorPublishRef(1))
      .then(supervisorCommitSubmit(1))
      .then(supervisorPublishRef(2))
      .then(supervisorCommitSubmit(2))
      .then(queueAcquireValSlot(1))
      .expect(valSlotHolder == 1 and not(canQueueAcquireValSlot(cells.get(2), valSlotHolder)))
      .then(queueFinishValidation(1))
      .expect(valSlotHolder == 0 and cells.get(1).prepHead == 1 and cells.get(1).validatedTree > 0)
      .then(queueAcquireValSlot(2))
      .then(queueFinishValidation(2))
      .then(queueLandCas(2))
      .then(queueFinalizeLand(2))
      .expect(mainRev == 2 and not(canQueueLandCas(cells.get(1), mainRev)))
      .then(queueStaleCasRefused(1))
      .expect(staleCasRefusals == 1 and cells.get(1).prepHead == 0 and cells.get(1).validatedTree == 0)
      .then(queueAcquireValSlot(1))
      .then(queueFinishValidation(1))
      .expect(cells.get(1).prepHead == 2 and cells.get(1).validatedTree > 0)
      .then(queueLandCas(1))
      .then(queueFinalizeLand(1))
      .expect(mainRev == 3 and cells.get(1).landed and cells.get(2).landed and invAllSafety)
}

// Compact 2-cell bounded instance for exhaustive compiled Veil explicit-state model checking
module cell_lifecycle_mc {
  import cell_lifecycle_param(
    CELLS = Set(1, 2),
    UNMANAGED_WT = 99,
    LEASE_TTL = 1,
    SALVAGE_TTL = 1,
    MAX_CLOCK = 1,
  ).* from "./cell_lifecycle"

  val mcStateBound: bool =
    staleCasRefusals <= 1 and CELLS.forall(c => cells.get(c).version <= 6)
}
