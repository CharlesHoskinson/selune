// Mutant MTM3: Return FailedTimeout/FailedCancelled before reaping all Dead workers
// -> violates `InvConfirmedQuiescenceOnExit`.
module silverfire_multicore_mtm3 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = true,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm3ReturnBeforeReapBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(2, 0))
      .then(dispatchSlot(1))
      .then(initiateAbort("timeout"))
      .expect(not(InvConfirmedQuiescenceOnExit))
}
