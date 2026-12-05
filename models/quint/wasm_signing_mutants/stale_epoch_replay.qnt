// Live Mutant 5: stale_epoch_replay -> admits a stale-epoch or already-consumed
// user approval, violating invApprovalOneUseAndEpoch (WASM-SIGN-021).
module stale_epoch_replay {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = true,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run staleEpochReplayBreaksInvTest = {
    init
      .then(issueApproval(1, 1))
      .then(rotateEpoch)
      .then(spawnWorkerForApproval(1, 1))
      .expect(not(invApprovalOneUseAndEpoch))
  }
}
