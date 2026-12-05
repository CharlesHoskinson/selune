// Mutant M9: Cross-curve key reuse on same scalar d (`CRYPTO-Q3`) -> violates `invKeyBoundToSingleCurve`.
module m9_cross_curve_key_reuse {
  import ecdsa_custody_core(
    MUT_OMIT_DIGEST_BINDING = false,
    MUT_CLEAR_UNRESOLVED_ON_RESTART = false,
    MUT_RELEASE_BEFORE_RECORD = false,
    MUT_SKIP_GENERATION_FENCE = false,
    MUT_REUSE_RETRY_IDX = false,
    MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q = false,
    MUT_ALIAS_AS_DISTINCT_KEY = false,
    MUT_PREHASHED_WITHOUT_CAP = false,
    MUT_CROSS_CURVE_KEY_REUSE = true,
    MUT_DIGEST_TOCTOU = false,
    MUT_DROP_PENDING_ON_RESTART = false,
    MUT_IDENTITY_FROM_LABEL = false,
    MUT_ANCHOR_INSIDE_JOURNAL = false,
    MUT_RELOAD_CURVE_SWAP = false,
    MUT_DROP_DIGEST_FROM_KINPUT = false,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "../ecdsa_custody_core"

  run m9BreaksInvKeyBoundToSingleCurveTest = {
    init
      .then(authorize("h1", "p256", "strict_der", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .expect(not(invKeyBoundToSingleCurve))
  }
}
