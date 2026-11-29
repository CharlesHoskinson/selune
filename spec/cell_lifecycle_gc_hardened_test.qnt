// Scenario & Audit Tests for `cell_lifecycle_gc_hardened` in `spec/cell_lifecycle.qnt`.
// Exercises all 5 GC-hardening invariants (`invMonotonicFence`, `invStartingCellSafe`,
// `invRow3NeverDeletesRegistered`, `invSalvageNeverLostAcrossCrash`, `invSealedConfirmedDead`),
// their conjunction `invAllGcHardened`, and all 3 reachability witnesses
// (`witTakeoverOccurred`, `witSalvageRecoveredAndExpired`, `witPruneNowSafe`).
module cell_lifecycle_gc_hardened_test {
  import cell_lifecycle_gc_hardened.* from "./cell_lifecycle"

  // W9.6: Row 3 reconcile must not quarantine a registered cell whose git metadata is still pending.
  run row3CreateRaceSafeTest =
    init
      .then(supervisorCreateRegisterAndDir(1))
      .expect(cells.get(1).state == GcCreated and cells.get(1).dirExists and not(cells.get(1).metaExists) and invRow3NeverDeletesRegistered and invAllGcHardened)
      .then(supervisorFinishMeta(1))
      .expect(cells.get(1).metaExists and invRow3NeverDeletesRegistered and invAllGcHardened)
      .then(supervisorBeginStart(1))
      .expect(cells.get(1).state == GcStarting and invStartingCellSafe and invAllGcHardened)
      .then(supervisorObserveCgroupAndRun(1))
      .expect(cells.get(1).state == GcRunning and invAllGcHardened)

  // W7.3 / W5.2 / W9.2: Starting cell stays safe during live lease; ObsError blocks abandon & seal
  // until positive GcObsEmpty confirms processes are dead.
  run startingCellGraceAndObsErrorTest =
    init
      .then(supervisorCreateRegisterAndDir(1))
      .then(supervisorFinishMeta(1))
      .then(supervisorBeginStart(1))
      .expect(cells.get(1).state == GcStarting and clock < cells.get(1).leaseExpires and invStartingCellSafe)
      .then(tickClock)
      .expect(cells.get(1).state == GcStarting and clock < cells.get(1).leaseExpires and invStartingCellSafe and invAllGcHardened)
      .then(supervisorObserveCgroupAndRun(1))
      .then(envSetProcObs(1, GcObsError))
      .expect(cells.get(1).state == GcRunning and cells.get(1).procObs == GcObsError and invAllGcHardened)
      .then(envSetProcObs(1, GcObsEmpty))
      .then(collectorRow7Abandon(1))
      .expect(cells.get(1).state == GcAbandoned and invAllGcHardened)
      .then(collectorClaimInitial(1, 1))
      .then(collectorSealChecked(1, 1))
      .expect(cells.get(1).state == GcSealed and invSealedConfirmedDead and invAllGcHardened)
      .then(collectorFinish(1, 1))
      .expect(cells.get(1).state == GcReclaimed and invSealedConfirmedDead and invAllGcHardened)

  // W9.4: Crashed collector takeover strictly increases collectorFence after lease expiry.
  run collectorTakeoverMonotonicFenceTest =
    init
      .then(supervisorCreateRegisterAndDir(1))
      .then(supervisorFinishMeta(1))
      .then(supervisorBeginStart(1))
      .then(supervisorObserveCgroupAndRun(1))
      .then(envSetProcObs(1, GcObsEmpty))
      .then(collectorRow7Abandon(1))
      .then(collectorClaimInitial(1, 1))
      .expect(cells.get(1).collectorOwner == 1 and cells.get(1).collectorFence == 1 and invMonotonicFence)
      .then(tickClock)
      .then(tickClock)
      .then(collectorTakeover(2, 1))
      .expect(cells.get(1).collectorOwner == 2 and cells.get(1).collectorFence == 2 and witTakeoverOccurred and invMonotonicFence and invAllGcHardened)
      .then(collectorSealChecked(2, 1))
      .then(collectorFinish(2, 1))
      .expect(cells.get(1).state == GcReclaimed and invMonotonicFence and invAllGcHardened)

  // W7.2 & W9.2: Collector writes salvage ref then crashes before seal; takeover collector
  // detects salvageOnDisk, records expiry, finishes reclaim, expires salvage, and safely prunes.
  run salvageCrashRecoveryAndPruneNowTest =
    init
      .then(supervisorCreateRegisterAndDir(1))
      .then(supervisorFinishMeta(1))
      .then(supervisorBeginStart(1))
      .then(supervisorObserveCgroupAndRun(1))
      .then(envSetProcObs(1, GcObsEmpty))
      .then(collectorRow7Abandon(1))
      .then(collectorClaimInitial(1, 1))
      .then(collectorWriteSalvageRef(1, 1))
      .expect(cells.get(1).salvageOnDisk and not(cells.get(1).salvageRecorded) and invAllGcHardened)
      .then(tickClock)
      .then(tickClock)
      .then(collectorTakeover(2, 1))
      .then(collectorSealChecked(2, 1))
      .expect(cells.get(1).state == GcSealed and cells.get(1).salvageOnDisk and cells.get(1).salvageRecorded and cells.get(1).salvageExpires > 0 and invSalvageNeverLostAcrossCrash and invAllGcHardened)
      .then(collectorFinish(2, 1))
      .expect(cells.get(1).state == GcReclaimed and invSalvageNeverLostAcrossCrash and invAllGcHardened)
      .then(tickClock)
      .then(tickClock)
      .then(collectorExpireSalvageRef(1))
      .expect(not(cells.get(1).salvageOnDisk) and not(cells.get(1).salvageRecorded) and witSalvageRecoveredAndExpired and invAllGcHardened)
      .then(collectorHubPruneNow)
      .expect(witPruneNowSafe and invAllGcHardened)
}
