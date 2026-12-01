// Mutant M3: Release signature before durable journal record -> violates `invRecordBeforeRelease`.
module m3_release_before_record {
  import ecdsa_custody_core(
    MUT_OMIT_DIGEST_BINDING = false,
    MUT_CLEAR_UNRESOLVED_ON_RESTART = false,
    MUT_RELEASE_BEFORE_RECORD = true,
    MUT_SKIP_GENERATION_FENCE = false,
    MUT_REUSE_RETRY_IDX = false,
    MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q = false,
    MUT_ALIAS_AS_DISTINCT_KEY = false,
    MUT_PREHASHED_WITHOUT_CAP = false,
    MUT_CROSS_CURVE_KEY_REUSE = false,
    MUT_DIGEST_TOCTOU = false,
    MUT_DROP_PENDING_ON_RESTART = false,
    MUT_IDENTITY_FROM_LABEL = false,
    MUT_ANCHOR_INSIDE_JOURNAL = false,
    MUT_RELOAD_CURVE_SWAP = false,
    MUT_DROP_DIGEST_FROM_KINPUT = false,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "../ecdsa_custody_core"

  run m3BreaksInvRecordBeforeReleaseTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(releaseBypassRecord)
      .expect(not(invRecordBeforeRelease))
  }
}
