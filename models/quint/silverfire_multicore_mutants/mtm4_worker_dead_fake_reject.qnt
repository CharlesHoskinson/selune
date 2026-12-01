// Mutant MTM4: Convert a Dead worker into a fake crypto rejection and commit
// -> violates `InvWorkerFaultFailClosed` (and `InvCanonicalMergeMatchesSerial`).
module silverfire_multicore_mtm4 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = true,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm4DeadWorkerFakeRejectBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(2, 0))
      .then(dispatchSlot(1))
      .then(workerCrash(1))
      .then(mutantFakeRejectOnDeadWorker)
      .expect(not(InvWorkerFaultFailClosed))
}
