// Mutant MTM6: Dispatch signing custody key material into verification worker input
// -> violates `InvSecretIsolation`.
module silverfire_multicore_mtm6 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = true,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm6DispatchSecretBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(1, 0))
      .then(dispatchSlot(1))
      .expect(not(InvSecretIsolation))
}
