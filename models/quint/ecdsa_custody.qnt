// Clean ECDSA Custody Quint Specification (`ECDSA-015`..`ECDSA-019`, `ECDSA-022`,
// `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`).
//
// Instantiates `ecdsa_custody_core` with ALL 11 mutant flags disabled (`false`),
// proves all 10 invariants (`invAll`) via simulation, witnesses reachability of
// clean release, crash-pending-to-unresolved recovery, and monotonic retry success,
// and runs deterministic scenario tests via `quint test`.

module ecdsa_custody {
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
  ).* from "./ecdsa_custody_core"

  // Deterministic Witness 1: Clean 8-step transcript signing + release (`witnessCleanRelease`)
  run cleanTranscriptReleaseTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(record)
      .then(release)
      .expect(invAll and witnessCleanRelease and releasedSigs.size() == 1)
  }

  // Deterministic Witness 2: Crash after sign_core before record -> restart retains Unresolved (`witnessCrashUnresolvedRecovery`)
  run crashUnresolvedRecoveryTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(crashAfterDispatchBeforeRecord)
      .then(restartRecover)
      .expect(
        invAll and
        witnessCrashUnresolvedRecovery and
        everUnresolved.size() == 1 and
        releasedSigs.size() == 0
      )
  }

  // Deterministic Witness 3: RFC 6979 r=0/s=0 retry -> monotonic retry_idx=1 succeeds (`witnessRetrySuccess`)
  run retrySuccessTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCoreRetryZero)
      .then(authorize("h2", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(1))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(record)
      .then(release)
      .expect(
        invAll and
        witnessRetrySuccess and
        witnessCleanRelease and
        retryZeroEvents == 1
      )
  }

  // Deterministic Test 4: Prehashed signing succeeds when PrehashedSignCap is held (`ECDSA-018`)
  run prehashedWithCapTest = {
    init
      .then(authorize("h2", "secp256k1", "strict_der", 1))
      .then(bindInput("prehashed", true, "z2"))
      .then(reserve(0))
      .then(deriveK("z2"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(record)
      .then(release)
      .expect(invAll and invPrehashedCapabilityGated and witnessCleanRelease)
  }

  // Deterministic Test 5: Faulted scalar d is caught by self_verify against stored Q and fails closed (`CRYPTO-Q4`)
  run faultedDFailsClosedTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(true))
      .then(selfVerifyFailClosed)
      .expect(
        invAll and
        invSelfVerifyStoredQBeforeRelease and
        releasedSigs.size() == 0 and
        everUnresolved.size() == 1
      )
  }

  // Deterministic Test 6: Crash before dispatch and crash after record before release keep invAll intact
  run allCrashBoundariesAndEpochRotationTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(crashBeforeDispatch)
      .then(restartRecover)
      .then(rotateEpoch)
      .then(authorize("h2", "secp256k1", "cip49", 2))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(record)
      .then(crashAfterRecordBeforeRelease)
      .then(restartRecover)
      .expect(
        invAll and
        invGenerationFence and
        currentEpoch == 2 and
        recoveredCount == 2 and
        releasedSigs.size() == 0
      )
  }
}
