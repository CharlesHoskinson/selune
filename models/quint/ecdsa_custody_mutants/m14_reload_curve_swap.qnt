// Mutant M14 (`C2`): Reload after restart drops persisted curve/storedQ/policy check
// -> caller reloads material `"d1"` on curve `"p256"` (or altered prehash policy),
// violating `invReloadMatchesStoredQAndPolicy` and `invMaterialSingleCurve`.
module ecdsa_custody_m14_reload_curve_swap {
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
    MUT_RELOAD_CURVE_SWAP = true,
    MUT_DROP_DIGEST_FROM_KINPUT = false,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "../ecdsa_custody_core"

  run m14ReloadOtherCurveBreaksInvTest = {
    init
      .then(restartAndReload("h1", "d1", "p256", true))
      .then(authorize("h1", "p256", "strict_der", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .expect(
        not(invReloadMatchesStoredQAndPolicy) and
        not(invMaterialSingleCurve) and
        not(invKeyBoundToSingleCurve)
      )
  }

  run m14ReloadPolicySwapBreaksInvTest = {
    init
      .then(restartAndReload("h1", "d1", "secp256k1", false))
      .expect(not(invReloadMatchesStoredQAndPolicy))
  }
}
