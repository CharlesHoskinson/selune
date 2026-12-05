// Mutant MTM1: Allow duplicate slot write on Done slot or commit with Poison slot
// -> violates `InvNoSlotLostOrDuplicated` (and `InvCanonicalMergeMatchesSerial`).
module silverfire_multicore_mtm1 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = true,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm1PoisonCommitBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(1, 0))
      .then(commitBatch)
      .expect(not(InvNoSlotLostOrDuplicated))
}
