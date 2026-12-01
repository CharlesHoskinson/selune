// Mutant MTM5: Merge verdicts in completion arrival order instead of canonical slot order
// -> violates `InvCanonicalMergeMatchesSerial`.
module silverfire_multicore_mtm5 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = true,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = false,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm5ArrivalOrderMergeBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(3, 2))
      .then(dispatchSlot(1))
      .then(dispatchSlot(2))
      .then(dispatchSlot(3))
      .then(receiveCurrentReply({ worker: 3, epoch: 1, slot: 2, verdict: 9 }))
      .then(receiveCurrentReply({ worker: 2, epoch: 1, slot: 1, verdict: 0 }))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 5 }))
      .then(commitBatch)
      .expect(not(InvCanonicalMergeMatchesSerial))
}
