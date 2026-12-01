// Mutant MTM7 (`E4`, `C8(4)`): Skip parent re-verification of worker OK verdicts
// -> a legitimately leased adversarial worker forging verdict 0 on an invalid slot
// corrupts the committed receipt, violating `InvCanonicalMergeMatchesSerial`.
module silverfire_multicore_mtm7 {
  import silverfire_multicore_core(
    MUT_ALLOW_DUP_OR_POISON_COMMIT = false,
    MUT_ACCEPT_STALE_EPOCH = false,
    MUT_RETURN_BEFORE_REAP = false,
    MUT_WORKER_DEAD_FAKE_REJECT = false,
    MUT_COMPLETION_ORDER_MERGE = false,
    MUT_DISPATCH_SECRET_TO_WORKER = false,
    MUT_SKIP_PARENT_REVERIFY = true,
    MUT_SKIP_REAP_RETRY = false
  ).* from "../silverfire_multicore"

  run mtm7SkipParentReverifyBreaksInvTest =
    init
      .then(spawnPoolAndOpenBatch(2, 1))
      .then(dispatchSlot(1))
      .then(dispatchSlot(2))
      .then(receiveCurrentReply({ worker: 1, epoch: 1, slot: 0, verdict: 0 }))
      .then(receiveCurrentReply({ worker: 2, epoch: 1, slot: 1, verdict: 0 }))
      .then(dispatchSlot(1))
      .then(lyingReply({ worker: 1, epoch: 1, slot: 2, verdict: 7 }))
      .then(commitBatch)
      .expect(not(InvCanonicalMergeMatchesSerial))
}
