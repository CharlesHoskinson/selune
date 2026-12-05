// Mutant M15 (`C8(2)`): Drop digest from RFC 6979 `kInput` nonce derivation
// -> two different digests (`"z1"`, `"z2"`) signed with the same `(material, retryIdx)`
// reuse the exact same nonce `kInput`, violating `invSameKInputSameDigest` and
// `invOneReleasePerKInput`.
module ecdsa_custody_m15_drop_digest_from_kinput {
  import ecdsa_custody_core(
    MUT_OMIT_DIGEST_BINDING = false,
    MUT_CLEAR_UNRESOLVED_ON_RESTART = false,
    MUT_RELEASE_BEFORE_RECORD = false,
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
    MUT_DROP_DIGEST_FROM_KINPUT = true,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "../ecdsa_custody_core"

  run m15DropDigestFromKInputBreaksInvTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(writePending)
      .then(fsyncFile)
      .then(fsyncDir)
      .then(ackCommit)
      .then(release)
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z2"))
      .then(reserve(0))
      .then(deriveK("z2"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(writePending)
      .then(fsyncFile)
      .then(fsyncDir)
      .then(ackCommit)
      .then(release)
      .expect(
        not(invSameKInputSameDigest) and
        not(invOneReleasePerKInput) and
        not(invSingleDigestPerNonce)
      )
  }
}
