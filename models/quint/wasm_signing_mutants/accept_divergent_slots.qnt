// Live Mutant 8: accept_divergent_slots -> resumes recovery instead of fencing
// when both OPFS slots contain divergent equal-generation records, violating invMonotonicRecovery (WASM-SIGN-026).
module accept_divergent_slots {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = true,
  ).* from "../wasm_signing_custody"

  run acceptDivergentSlotsBreaksInvTest = {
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
      .then(injectDivergentEqualGen)
      .then(recoverVault)
      .expect(not(invMonotonicRecovery))
  }
}
