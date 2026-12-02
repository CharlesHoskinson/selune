// Live Mutant 7: lockless_slot_write -> writes an OPFS A/B journal slot without
// holding the exclusive vault Web Lock, violating invExclusiveVaultLock (WASM-SIGN-045).
module lockless_slot_write {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = false,
    MUT_LOCKLESS_SLOT_WRITE = true,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run locklessSlotWriteBreaksInvTest = {
    init
      .then(issueApproval(1, 1))
      .then(spawnWorkerForApproval(1, 1))
      .then(workerReserveAndFlush(1))
      .expect(not(invExclusiveVaultLock))
  }
}
