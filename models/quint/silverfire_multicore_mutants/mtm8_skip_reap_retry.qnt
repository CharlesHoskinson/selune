// Mutant MTM8 (`C8(4)`, `MED-02`): Discard transient `waitpid` reap failure and mark
// worker `Reaped` without retrying -> OS process remains alive/unreaped (`osAlive`),
// violating `InvNoOrphanWorkers`.
module silverfire_multicore_mtm8 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = true
  ).* from "../silverfire_multicore"

  run mtm8SkipReapRetryBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(2, 0))
      .then(dispatchSlot(1))
      .then(initiateAbort("timeout"))
      .then(reapFails(1))
      .then(reapDeadWorker(2))
      .then(finalizeQuiescentExit)
      .expect(not(InvNoOrphanWorkers))
}
