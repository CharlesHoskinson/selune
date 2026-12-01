// Mutant MTM2: Accept late/stale reply from cancelled or dead epoch into `slot_state`
// -> violates `InvStaleEpochRejected`.
module silverfire_multicore_mtm2 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = true,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm2StaleEpochAcceptedBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(1, 0))
      .then(dispatchSlot(1))
      .then(initiateAbort("timeout"))
      .then(receiveStaleReply({ worker: 1, epoch: 1, slot: 0, verdict: 0 }))
      .expect(not(InvStaleEpochRejected))
}
