// Live Mutant 2: lost_reservation -> loads secret without flushing durable OPFS
// Reserved record first, violating invDurableReservationBeforeKeyUse (WASM-SIGN-024).
module lost_reservation {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = true,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run lostReservationBreaksInvTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerLoadSecret(1))
      .expect(not(invDurableReservationBeforeKeyUse))
  }
}
