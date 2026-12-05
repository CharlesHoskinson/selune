// Mutant M12 (`C2`): Derive physical key identity from caller label instead of key material
// -> revoking `"h1"` leaves alias `"h2"` active and allows re-importing revoked material `"d1"`
// under label `"h3"`, violating `invRevokedMaterialNeverSigns`.
module ecdsa_custody_m12_identity_from_label {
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
    MUT_IDENTITY_FROM_LABEL = true,
    MUT_ANCHOR_INSIDE_JOURNAL = false,
    MUT_RELOAD_CURVE_SWAP = false,
    MUT_DROP_DIGEST_FROM_KINPUT = false,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "../ecdsa_custody_core"

  run m12RelabelAfterRevokeSignsBreaksInvTest = {
    init
      .then(revoke("h1"))
      .then(importKey("h3", "d1", "secp256k1", true))
      .then(authorize("h3", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .expect(not(invRevokedMaterialNeverSigns))
  }

  run m12AliasSurvivesRevokeBreaksInvTest = {
    init
      .then(revoke("h1"))
      .then(authorize("h2", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .expect(not(invRevokedMaterialNeverSigns))
  }
}
