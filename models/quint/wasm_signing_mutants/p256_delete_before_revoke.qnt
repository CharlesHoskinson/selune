// Live Mutant 6: p256_delete_before_revoke -> deletes the IndexedDB P-256 private
// handle before flushing journal revocation, violating invP256RevokeBeforeDelete (WASM-SIGN-046).
module p256_delete_before_revoke {
  import wasm_signing_custody_core(
    MUT_OMITTED_WIPE = false,
    MUT_LOST_RESERVATION = false,
    MUT_EARLY_RELEASE = false,
    MUT_WORKER_REUSE = false,
    MUT_STALE_EPOCH_REPLAY = false,
    MUT_P256_DELETE_BEFORE_REVOKE = true,
    MUT_LOCKLESS_SLOT_WRITE = false,
    MUT_ACCEPT_DIVERGENT_SLOTS = false,
  ).* from "../wasm_signing_custody"

  run p256DeleteBeforeRevokeBreaksInvTest = {
    init
      .then(p256EnrollStoreHandle)
      .then(p256ReopenVerifyAndActivate)
      .then(p256DeleteIdbHandle)
      .expect(not(invP256RevokeBeforeDelete))
  }
}
