// Clean ECDSA Custody Quint Specification (`ECDSA-015`..`ECDSA-019`, `ECDSA-022`,
// `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`, `C2`, `C8`).
//
// Instantiates `ecdsa_custody_core` with ALL 16 mutant flags disabled (`false`),
// checks all 15 invariants (`invAll`) via bounded simulation, witnesses reachability of
// clean release, second release, crash-pending-to-unresolved recovery, monotonic retry
// success, revocation refusal, and external-anchor rollback refusal, and runs
// deterministic scenario tests via `quint test`.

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
    MUT_IDENTITY_FROM_LABEL = false,
    MUT_ANCHOR_INSIDE_JOURNAL = false,
    MUT_RELOAD_CURVE_SWAP = false,
    MUT_DROP_DIGEST_FROM_KINPUT = false,
    MUT_SKIP_DIR_FSYNC = false,
  ).* from "./ecdsa_custody_core"

  // Deterministic Witness 1: Clean transcript signing + split durable commit + release (`witnessCleanRelease`)
  run cleanTranscriptReleaseTest = {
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
      .then(writePending)
      .then(fsyncFile)
      .then(fsyncDir)
      .then(ackCommit)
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
      .then(writePending)
      .then(fsyncFile)
      .then(fsyncDir)
      .then(ackCommit)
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

  // Deterministic Test 6: Crash boundaries (before dispatch, file_fsynced, dir_fsynced, recorded) + epoch rotation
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
      .then(writePending)
      .then(fsyncFile)
      .then(fsyncDir)
      .then(ackCommit)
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

  // Deterministic Test 7: Full lifecycle — backup, revoke unloads all aliases, post-revoke refusal, rollback blocked (`C2`)
  run lifecycleRevokeAndRollbackDefendedTest = {
    init
      .then(takeBackup)
      .then(importKey("h3", "d2", "p256", false))
      .then(revoke("h1"))
      .then(rejectRevokedAccess("h2", "d1"))
      .then(rollbackRestore)
      .then(restartAndReload("h3", "d2", "p256", false))
      .expect(
        invAll and
        witnessRevokeBlocked and
        witnessBackupRollbackBlocked and
        not("h1".in(loadedKeys.keys())) and
        not("h2".in(loadedKeys.keys())) and
        "h3".in(loadedKeys.keys())
      )
  }

  // Deterministic Test 8: Crash between fsyncFile and fsyncDir loses uncommitted volatile write safely (`C8(3)`)
  run crashBeforeDirFsyncPromotesUnresolvedTest = {
    init
      .then(authorize("h1", "secp256k1", "cip49", 1))
      .then(bindInput("transcript", false, "z1"))
      .then(reserve(0))
      .then(deriveK("z1"))
      .then(signCore(false))
      .then(selfVerifyPass)
      .then(writePending)
      .then(fsyncFile)
      .then(crashAfterDispatchBeforeRecord)
      .then(restartRecover)
      .expect(
        invAll and
        everUnresolved.size() == 1 and
        releasedSigs.size() == 0
      )
  }
}
