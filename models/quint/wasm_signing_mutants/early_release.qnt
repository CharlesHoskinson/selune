// Live Mutant 3: early_release -> releases signature before wipe, receipt, terminal
// OPFS commit, and worker termination, violating invWipeBeforeCommitAndRelease (WASM-SIGN-025).
module early_release {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = true,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run earlyReleaseBreaksInvTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerAcquireVaultLock(1))
      .then(workerReserveAndFlush(1))
      .then(workerLoadSecret(1))
      .then(workerSignAndSelfVerify(1))
      .then(terminateAndReleaseSignature(1))
      .expect(not(invWipeBeforeCommitAndRelease))
  }
}
