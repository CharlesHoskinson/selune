// Live Mutant 4: worker_reuse -> reuses a dedicated worker for a second signing
// attempt, violating invSingleAttemptWorker (WASM-SIGN-010).
module worker_reuse {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = true,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run workerReuseBreaksInvTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerAcquireVaultLock(1))
      .then(workerReserveAndFlush(1))
      .then(workerLoadSecret(1))
      .then(workerSignAndSelfVerify(1))
      .then(workerInModuleWipe(1))
      .then(workerFullClearAndReceipt(1))
      .then(workerCommitCompleted(1))
      .then(terminateAndReleaseSignature(1))
      .then(issueApproval(2, 2))
      .then(spawnWorkerForApproval(1, 2))
      .expect(not(invSingleAttemptWorker))
  }
}
