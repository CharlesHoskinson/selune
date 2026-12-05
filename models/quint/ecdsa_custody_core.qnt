// Parameterized Quint custody model for ECDSA signing (`ECDSA-015`..`ECDSA-019`,
// `ECDSA-022`, `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`, `C2`, `C8`).
//
// State space:
//   - Distinct label domain (`"h1"`, `"h2"`, `"h3"`) and physical key material
//     domain (`"d1"`, `"d2"`), with physical key identity derived from key material
//     (or erroneously from label under mutant `M12`).
//   - 2 curves (`"secp256k1"`, `"p256"`), each material bound strictly to one curve
//   - 2 profiles (`"cip49"`, `"strict_der"`)
//   - 2 digests mod n (`"z1"`, `"z2"`)
//   - 2 epochs (`1`, `2`) with generation fencing
//   - 2 retry slots (`retryIdx` in `{0, 1}`)
//   - Real RFC 6979 nonce identity `kInput = { material, digest, retryIdx }`
//     enforcing `invSameKInputSameDigest` and `invOneReleasePerKInput` (`M15`)
//   - Full key lifecycle: `importKey`, `revoke` (unloading every label holding the
//     revoked material), `restartAndReload`, `takeBackup`, `rollbackRestore` guarded
//     by an external monotonic rollback anchor (`M12`, `M13`, `M14`)
//   - Ghost-free stored-Q signature binding: `Signature = { sigQ, digest }` verified
//     against authenticated `storedQ` via `verifySig(sig, storedQ, digest)` (`M6`)
//   - Explicit split storage commit pipeline (`writePending` -> `fsyncFile` ->
//     `fsyncDir` -> `ackCommit`) with crash boundaries at every stage (`M16`)
//
// Instantiated cleanly (all 16 `MUT_*` flags false) in `ecdsa_custody.qnt`,
// and with one single mutant enabled per file in `ecdsa_custody_mutants/m1..m16`.

module ecdsa_custody_core {
  const MUT_OMIT_DIGEST_BINDING: bool
  const MUT_CLEAR_UNRESOLVED_ON_RESTART: bool
  const MUT_RELEASE_BEFORE_RECORD: bool
  const MUT_SKIP_GENERATION_FENCE: bool
  const MUT_REUSE_RETRY_IDX: bool
  const MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q: bool
  const MUT_ALIAS_AS_DISTINCT_KEY: bool
  const MUT_PREHASHED_WITHOUT_CAP: bool
  const MUT_CROSS_CURVE_KEY_REUSE: bool
  const MUT_DIGEST_TOCTOU: bool
  const MUT_DROP_PENDING_ON_RESTART: bool
  const MUT_IDENTITY_FROM_LABEL: bool
  const MUT_ANCHOR_INSIDE_JOURNAL: bool
  const MUT_RELOAD_CURVE_SWAP: bool
  const MUT_DROP_DIGEST_FROM_KINPUT: bool
  const MUT_SKIP_DIR_FSYNC: bool

  pure val LABELS: Set[str] = Set("h1", "h2", "h3")
  pure val HANDLES: Set[str] = LABELS
  pure val MATERIALS: Set[str] = Set("d1", "d2")
  pure val CURVES: Set[str] = Set("secp256k1", "p256")
  pure val PROFILES: Set[str] = Set("cip49", "strict_der")
  pure val DIGESTS: Set[str] = Set("z1", "z2")
  pure val EPOCHS: Set[int] = Set(1, 2)
  pure val RETRIES: Set[int] = Set(0, 1)
  pure val MODES: Set[str] = Set("transcript", "prehashed")

  // Physical key id is derived from key material (or erroneously from label under M12).
  pure def computePhysicalKeyId(label: str, mat: str): str =
    if (MUT_IDENTITY_FROM_LABEL) label else mat

  pure def flipDigest(d: str): str =
    if (d == "z1") "z2" else "z1"

  // Real RFC 6979 nonce input identity (`C8` / `CRYPTO-Q3`).
  type KInput = {
    material: str,
    digest: str,
    retryIdx: int,
  }

  // 6-tuple durable reservation key (`FM-Q3`, `CRYPTO-Q3`)
  type ResKey = {
    curve: str,
    profile: str,
    physKey: str,
    epoch: int,
    digest: str,
    retryIdx: int,
  }

  // Handle-keyed reservation key used ONLY under buggy mutant M7
  type AliasResKey = {
    handle: str,
    curve: str,
    profile: str,
    epoch: int,
    digest: str,
    retryIdx: int,
  }

  // Per-digest base attempt key for monotonic retry tracking (`M5`)
  type BaseKey = {
    curve: str,
    profile: str,
    physKey: str,
    epoch: int,
    digest: str,
  }

  // Authenticated public key Q = d * G stored at key creation / epoch rotation
  type StoredPublicKey = {
    mat: str,
    curve: str,
    epoch: int,
  }

  // Signature value carrying effective signing public key Q_used and signed digest
  type Signature = {
    sigQ: StoredPublicKey,
    digest: str,
  }

  type KeyPolicy = {
    allowPrehashed: bool,
  }

  type PersistedKeyMeta = {
    revoked: bool,
    curve: str,
    storedQ: StoredPublicKey,
    policy: KeyPolicy,
  }

  type LoadedKey = {
    mat: str,
    curve: str,
    epoch: int,
    policy: KeyPolicy,
    storedQ: StoredPublicKey,
  }

  type MaterialOrigin = {
    mat: str,
    curve: str,
    policy: KeyPolicy,
  }

  type ReloadEvent = {
    label: str,
    mat: str,
    curve: str,
    policy: KeyPolicy,
    storedQ: StoredPublicKey,
  }

  pure def verifySig(sig: Signature, q: StoredPublicKey, expectedDigest: str): bool =
    sig.sigQ.mat == q.mat and
    sig.sigQ.curve == q.curve and
    sig.sigQ.epoch == q.epoch and
    sig.digest == expectedDigest

  pure val EMPTY_STORED_Q: StoredPublicKey = { mat: "", curve: "", epoch: 0 }
  pure val EMPTY_SIG: Signature = { sigQ: EMPTY_STORED_Q, digest: "" }
  pure val EMPTY_KINPUT: KInput = { material: "", digest: "", retryIdx: -1 }

  type ActiveAttempt = {
    phase: str,
    handle: str,
    mat: str,
    physKey: str,
    curve: str,
    profile: str,
    epoch: int,
    allowPrehashed: bool,
    mode: str,
    hasPrehashedCap: bool,
    digestBound: str,
    digestLive: str,
    digestAtDerive: str,
    digestAtSign: str,
    digestAtVerify: str,
    retryIdx: int,
    kInput: KInput,
    reservedDigest: str,
    sig: Signature,
    selfVerified: bool,
  }

  type AdmittedReqEvent = {
    mat: str,
    curve: str,
    mode: str,
    hasPrehashedCap: bool,
    policyAllowsPrehashed: bool,
  }

  // Immutable append-only reservation history entry (`D4-15`: no mutable map dependence)
  type ReserveHistoryEvent = {
    seq: int,
    baseKey: BaseKey,
    retryIdx: int,
  }

  type PhysReservationEvent = {
    handle: str,
    physResKey: ResKey,
  }

  type DispatchedSignEvent = {
    mat: str,
    kInput: KInput,
    curve: str,
    reservedDigest: str,
    digestAtDerive: str,
    digestAtSign: str,
    epochAtSign: int,
    currentEpochAtSign: int,
    revokedBefore: bool,
  }

  type VerifiedEvent = {
    digestAtDerive: str,
    digestAtSign: str,
    digestAtVerify: str,
  }

  // Ghost-free released signature record: verified purely via `verifySig(sig, authQ, digest)`
  // and durable `journal` state (zero mutant-only ghost booleans).
  type ReleasedSigEvent = {
    releaseSeq: int,
    resKey: ResKey,
    mat: str,
    kInput: KInput,
    sig: Signature,
    selfVerified: bool,
    epochAtRelease: int,
    currentEpochAtRelease: int,
    revokedBefore: bool,
  }

  pure val IDLE_ATTEMPT: ActiveAttempt = {
    phase: "idle",
    handle: "",
    mat: "",
    physKey: "",
    curve: "",
    profile: "",
    epoch: 0,
    allowPrehashed: false,
    mode: "",
    hasPrehashedCap: false,
    digestBound: "",
    digestLive: "",
    digestAtDerive: "",
    digestAtSign: "",
    digestAtVerify: "",
    retryIdx: -1,
    kInput: EMPTY_KINPUT,
    reservedDigest: "",
    sig: EMPTY_SIG,
    selfVerified: false,
  }

  pure def activeResKey(a: ActiveAttempt): ResKey = {
    curve: a.curve,
    profile: a.profile,
    physKey: a.physKey,
    epoch: a.epoch,
    digest: a.digestBound,
    retryIdx: a.retryIdx,
  }

  pure def activeAliasResKey(a: ActiveAttempt): AliasResKey = {
    handle: a.handle,
    curve: a.curve,
    profile: a.profile,
    epoch: a.epoch,
    digest: a.digestBound,
    retryIdx: a.retryIdx,
  }

  pure def activeBaseKey(a: ActiveAttempt): BaseKey = {
    curve: a.curve,
    profile: a.profile,
    physKey: a.physKey,
    epoch: a.epoch,
    digest: a.digestBound,
  }

  pure val INIT_Q_D1: StoredPublicKey = { mat: "d1", curve: "secp256k1", epoch: 1 }
  pure val INIT_META_D1: PersistedKeyMeta = {
    revoked: false,
    curve: "secp256k1",
    storedQ: INIT_Q_D1,
    policy: { allowPrehashed: true },
  }
  pure val INIT_LOADED_D1: LoadedKey = {
    mat: "d1",
    curve: "secp256k1",
    epoch: 1,
    policy: { allowPrehashed: true },
    storedQ: INIT_Q_D1,
  }

  var currentEpoch: int
  var crashed: bool
  var recoveredCount: int
  var retryZeroEvents: int
  var reserveSeq: int
  var releaseSeq: int

  // Key lifecycle & durable rollback-defended storage state (`C2`)
  var persistedKeys: str -> PersistedKeyMeta
  var loadedKeys: str -> LoadedKey
  var materialOrigin: str -> MaterialOrigin
  var everRevoked: Set[str]
  var journalSeq: int
  var extAnchor: int
  var backupTaken: bool
  var backupPersistedKeys: str -> PersistedKeyMeta
  var backupJournal: ResKey -> str
  var backupSeq: int
  var revokeBlockedCount: int
  var rollbackBlockedCount: int
  var reloadEvents: Set[ReloadEvent]

  // Split durable vs volatile journal state (`C8(3)`):
  // - `journal`: truly durable on-disk journal (updated on `reserve` and `fsyncDir`).
  // - `volatileJournal`: in-process/page-cache view (updated on `writePending`; lost on crash).
  var journal: ResKey -> str
  var volatileJournal: ResKey -> str
  var aliasJournal: AliasResKey -> str
  var usedKInputs: Set[KInput]
  var maxRetryUsed: BaseKey -> int
  var active: ActiveAttempt

  var everUnresolved: Set[ResKey]
  var everCrashedPending: Set[ResKey]
  var admittedRequests: Set[AdmittedReqEvent]
  var reserveHistory: Set[ReserveHistoryEvent]
  var physicalReservations: Set[PhysReservationEvent]
  var dispatchedSigns: Set[DispatchedSignEvent]
  var verifiedEvents: Set[VerifiedEvent]
  var releasedSigs: Set[ReleasedSigEvent]

  action init = {
    val initPersisted: str -> PersistedKeyMeta =
      if (MUT_IDENTITY_FROM_LABEL)
        Map("h1" -> INIT_META_D1, "h2" -> INIT_META_D1)
      else
        Map("d1" -> INIT_META_D1)
    all {
      currentEpoch' = 1,
      crashed' = false,
      recoveredCount' = 0,
      retryZeroEvents' = 0,
      reserveSeq' = 0,
      releaseSeq' = 0,
      persistedKeys' = initPersisted,
      loadedKeys' = Map("h1" -> INIT_LOADED_D1, "h2" -> INIT_LOADED_D1),
      materialOrigin' = Map("d1" -> { mat: "d1", curve: "secp256k1", policy: { allowPrehashed: true } }),
      everRevoked' = Set(),
      journalSeq' = 1,
      extAnchor' = 1,
      backupTaken' = false,
      backupPersistedKeys' = Map(),
      backupJournal' = Map(),
      backupSeq' = 0,
      revokeBlockedCount' = 0,
      rollbackBlockedCount' = 0,
      reloadEvents' = Set(),
      journal' = Map(),
      volatileJournal' = Map(),
      aliasJournal' = Map(),
      usedKInputs' = Set(),
      maxRetryUsed' = Map(),
      active' = IDLE_ATTEMPT,
      everUnresolved' = Set(),
      everCrashedPending' = Set(),
      admittedRequests' = Set(),
      reserveHistory' = Set(),
      physicalReservations' = Set(),
      dispatchedSigns' = Set(),
      verifiedEvents' = Set(),
      releasedSigs' = Set(),
    }
  }

  // =========================================================================
  // Key Lifecycle Actions (`C2`: importKey, revoke, restartAndReload, backup, rollback)
  // =========================================================================

  // Import a key material under an unused label with explicit curve and prehash policy.
  action importKey(l: str, m: str, c: str, allowPre: bool): bool = {
    val pid = computePhysicalKeyId(l, m)
    val q: StoredPublicKey = { mat: m, curve: c, epoch: currentEpoch }
    val pol: KeyPolicy = { allowPrehashed: allowPre }
    val existingMetaOk: bool =
      not(pid.in(persistedKeys.keys())) or (
        not(persistedKeys.get(pid).revoked) and
        persistedKeys.get(pid).curve == c and
        persistedKeys.get(pid).policy == pol
      )
    val nextOrigin: str -> MaterialOrigin =
      if (m.in(materialOrigin.keys())) materialOrigin
      else materialOrigin.put(m, { mat: m, curve: c, policy: pol })
    all {
      not(crashed),
      active.phase == "idle",
      l.in(LABELS),
      m.in(MATERIALS),
      c.in(CURVES),
      not(l.in(loadedKeys.keys())),
      existingMetaOk,
      persistedKeys' = persistedKeys.put(pid, {
        revoked: false,
        curve: c,
        storedQ: q,
        policy: pol,
      }),
      loadedKeys' = loadedKeys.put(l, {
        mat: m,
        curve: c,
        epoch: currentEpoch,
        policy: pol,
        storedQ: q,
      }),
      materialOrigin' = nextOrigin,
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      everRevoked' = everRevoked,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = active,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Revoke key held by label `l`: persists revocation by physical id and unloads
  // EVERY loaded label holding that material (under M12, unloads only `l`).
  action revoke(l: str): bool = all {
    not(crashed),
    active.phase == "idle",
    l.in(loadedKeys.keys()),
    val m = loadedKeys.get(l).mat
    val pid = computePhysicalKeyId(l, m)
    val nextLoaded = loadedKeys.keys()
      .filter(k => k != l and (MUT_IDENTITY_FROM_LABEL or loadedKeys.get(k).mat != m))
      .mapBy(k => loadedKeys.get(k))
    all {
      persistedKeys' = persistedKeys.put(pid, { ...persistedKeys.get(pid), revoked: true }),
      loadedKeys' = nextLoaded,
      everRevoked' = everRevoked.union(Set(m)),
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      materialOrigin' = materialOrigin,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = active,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Observable refusal when a caller attempts to import/reload a revoked physical key.
  action rejectRevokedAccess(l: str, m: str): bool = {
    val pid = computePhysicalKeyId(l, m)
    all {
      not(crashed),
      active.phase == "idle",
      l.in(LABELS),
      m.in(MATERIALS),
      pid.in(persistedKeys.keys()),
      persistedKeys.get(pid).revoked,
      revokeBlockedCount' = revokeBlockedCount + 1,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = active,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Clean restart and explicit reload of `(label, material, curve, prehashFlag)`.
  // Clean model enforces curve, storedQ, and policy equality against persisted metadata;
  // mutant M14 drops the curve/policy check on reload.
  action restartAndReload(l: str, m: str, c: str, prehashFlag: bool): bool = {
    val pid = computePhysicalKeyId(l, m)
    val q: StoredPublicKey = { mat: m, curve: c, epoch: currentEpoch }
    val pol: KeyPolicy = { allowPrehashed: prehashFlag }
    val pendingKeys = journal.keys().filter(k => journal.get(k) == "pending")
    val promotedJournal = journal.keys().mapBy(k =>
      if (journal.get(k) == "pending") "unresolved" else journal.get(k)
    )
    all {
      not(crashed),
      active.phase == "idle",
      l.in(LABELS),
      m.in(MATERIALS),
      c.in(CURVES),
      pid.in(persistedKeys.keys()),
      not(persistedKeys.get(pid).revoked),
      MUT_RELOAD_CURVE_SWAP or (
        persistedKeys.get(pid).curve == c and
        persistedKeys.get(pid).storedQ.mat == m and
        persistedKeys.get(pid).storedQ.curve == c and
        persistedKeys.get(pid).policy.allowPrehashed == prehashFlag
      ),
      loadedKeys' = Map(l -> {
        mat: m,
        curve: c,
        epoch: currentEpoch,
        policy: pol,
        storedQ: q,
      }),
      reloadEvents' = reloadEvents.union(Set({
        label: l,
        mat: m,
        curve: c,
        policy: pol,
        storedQ: q,
      })),
      journal' = promotedJournal,
      volatileJournal' = promotedJournal,
      everUnresolved' = everUnresolved.union(pendingKeys),
      recoveredCount' = recoveredCount + 1,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = IDLE_ATTEMPT,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Capture an authentic backup snapshot of the durable journal & key metadata.
  action takeBackup = all {
    not(crashed),
    active.phase == "idle",
    not(backupTaken) or backupSeq < journalSeq,
    backupTaken' = true,
    backupPersistedKeys' = persistedKeys,
    backupJournal' = journal,
    backupSeq' = journalSeq,
    currentEpoch' = currentEpoch,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    journal' = journal,
    volatileJournal' = volatileJournal,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    active' = active,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Attempt to restore an older authentic journal backup.
  // Clean model checks external monotonic `extAnchor` and blocks rollback;
  // mutant M13 reads anchor from inside the backup file and allows rollback.
  action rollbackRestore = all {
    not(crashed),
    active.phase == "idle",
    backupTaken,
    backupSeq < journalSeq,
    if (MUT_ANCHOR_INSIDE_JOURNAL or backupSeq >= extAnchor) all {
      persistedKeys' = backupPersistedKeys,
      journal' = backupJournal,
      volatileJournal' = backupJournal,
      journalSeq' = backupSeq,
      loadedKeys' = Map(),
      rollbackBlockedCount' = rollbackBlockedCount,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = IDLE_ATTEMPT,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    } else all {
      rollbackBlockedCount' = rollbackBlockedCount + 1,
      persistedKeys' = persistedKeys,
      journal' = journal,
      volatileJournal' = volatileJournal,
      journalSeq' = journalSeq,
      loadedKeys' = loadedKeys,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      active' = active,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Epoch rotation (1 -> 2), updating stored authenticated Q on persisted & loaded keys
  action rotateEpoch = all {
    not(crashed),
    currentEpoch == 1,
    currentEpoch' = 2,
    persistedKeys' = persistedKeys.keys().mapBy(pid => {
      ...persistedKeys.get(pid),
      storedQ: { ...persistedKeys.get(pid).storedQ, epoch: 2 },
    }),
    loadedKeys' = loadedKeys.keys().mapBy(l => {
      ...loadedKeys.get(l),
      epoch: 2,
      storedQ: { ...loadedKeys.get(l).storedQ, epoch: 2 },
    }),
    journalSeq' = journalSeq + 1,
    extAnchor' = extAnchor + 1,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    journal' = journal,
    volatileJournal' = volatileJournal,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    active' = active,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // =========================================================================
  // Core Signing Pipeline (Steps 1..8 with Split Storage Commit)
  // =========================================================================

  // Step 1: authorize loaded key label bound to its single curve and current epoch
  action authorize(h: str, c: str, prof: str, ep: int): bool = all {
    not(crashed),
    active.phase == "idle",
    h.in(loadedKeys.keys()),
    c.in(CURVES),
    prof.in(PROFILES),
    ep.in(EPOCHS),
    val lk = loadedKeys.get(h)
    val pid = computePhysicalKeyId(h, lk.mat)
    all {
      pid.in(persistedKeys.keys()),
      not(persistedKeys.get(pid).revoked),
      MUT_CROSS_CURVE_KEY_REUSE or (c == lk.curve),
      MUT_SKIP_GENERATION_FENCE or (ep == currentEpoch),
      active' = {
        ...IDLE_ATTEMPT,
        phase: "authorized",
        handle: h,
        mat: lk.mat,
        physKey: pid,
        curve: c,
        profile: prof,
        epoch: ep,
        allowPrehashed: lk.policy.allowPrehashed,
      },
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 2: bind domain-separated transcript OR capability-gated prehashed digest (`ECDSA-018`)
  action bindInput(m: str, hasCap: bool, d: str): bool = all {
    not(crashed),
    active.phase == "authorized",
    m.in(MODES),
    d.in(DIGESTS),
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    MUT_PREHASHED_WITHOUT_CAP or ((m == "prehashed") implies (hasCap and active.allowPrehashed)),
    active' = {
      ...active,
      phase: "bound",
      mode: m,
      hasPrehashedCap: hasCap,
      digestBound: d,
      digestLive: d,
    },
    admittedRequests' = admittedRequests.union(Set({
      mat: active.mat,
      curve: active.curve,
      mode: m,
      hasPrehashedCap: hasCap,
      policyAllowsPrehashed: active.allowPrehashed,
    })),
    currentEpoch' = currentEpoch,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    journal' = journal,
    volatileJournal' = volatileJournal,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Step 3: durable one-use 6-tuple + kInput "pending" reservation (`ECDSA-016`, `FM-Q3`, `M5`, `M7`)
  action reserve(rIdx: int): bool = {
    val rk: ResKey = {
      curve: active.curve,
      profile: active.profile,
      physKey: active.physKey,
      epoch: active.epoch,
      digest: active.digestBound,
      retryIdx: rIdx,
    }
    val ark: AliasResKey = {
      handle: active.handle,
      curve: active.curve,
      profile: active.profile,
      epoch: active.epoch,
      digest: active.digestBound,
      retryIdx: rIdx,
    }
    val resKInput: KInput = {
      material: active.mat,
      digest: active.digestBound,
      retryIdx: rIdx,
    }
    val bk: BaseKey = activeBaseKey(active)
    val priorMax: int = if (bk.in(maxRetryUsed.keys())) maxRetryUsed.get(bk) else -1
    val newMax: int = if (rIdx > priorMax) rIdx else priorMax
    val slotUnused: bool =
      if (MUT_ALIAS_AS_DISTINCT_KEY)
        not(ark.in(aliasJournal.keys()))
      else if (MUT_REUSE_RETRY_IDX)
        true
      else
        not(rk.in(journal.keys())) and not(resKInput.in(usedKInputs))
    val monotonicOk: bool =
      if (MUT_REUSE_RETRY_IDX or MUT_ALIAS_AS_DISTINCT_KEY)
        true
      else
        rIdx > priorMax
    val nextJournalVal: str =
      if (rk.in(journal.keys()) and journal.get(rk) == "unresolved")
        "unresolved"
      else
        "pending"
    all {
      not(crashed),
      active.phase == "bound",
      rIdx.in(RETRIES),
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      slotUnused,
      monotonicOk,
      journal' = journal.put(rk, nextJournalVal),
      volatileJournal' = volatileJournal.put(rk, nextJournalVal),
      aliasJournal' = aliasJournal.put(ark, "pending"),
      usedKInputs' = usedKInputs.union(Set(resKInput)),
      maxRetryUsed' = maxRetryUsed.put(bk, newMax),
      reserveSeq' = reserveSeq + 1,
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      reserveHistory' = reserveHistory.union(Set({
        seq: reserveSeq,
        baseKey: bk,
        retryIdx: rIdx,
      })),
      physicalReservations' = physicalReservations.union(Set({
        handle: active.handle,
        physResKey: rk,
      })),
      active' = {
        ...active,
        phase: "pending",
        retryIdx: rIdx,
        kInput: resKInput,
        reservedDigest: active.digestBound,
      },
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 4: RFC 6979 nonce derivation (`M1` omits digest binding from reservation;
  // `M15` drops digest from real `kInput` nonce derivation).
  action deriveK(dDerive: str): bool = {
    val derivedKInput: KInput = {
      material: active.mat,
      digest: if (MUT_DROP_DIGEST_FROM_KINPUT) "" else dDerive,
      retryIdx: active.retryIdx,
    }
    all {
      not(crashed),
      active.phase == "pending",
      dDerive.in(DIGESTS),
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      MUT_OMIT_DIGEST_BINDING or (dDerive == active.reservedDigest),
      active' = {
        ...active,
        phase: "k_derived",
        kInput: derivedKInput,
        digestLive: dDerive,
        digestAtDerive: dDerive,
      },
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Mutant M10 only: TOCTOU digest buffer mutation between derive_k and sign_core / self_verify
  action mutateDigestToctou = all {
    MUT_DIGEST_TOCTOU,
    not(crashed),
    active.phase == "k_derived" or active.phase == "signed",
    active' = {
      ...active,
      digestLive: flipDigest(active.digestLive),
    },
    currentEpoch' = currentEpoch,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    journal' = journal,
    volatileJournal' = volatileJournal,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Step 5a: custody-confined sign_core (produces explicit Signature `{ sigQ, digest }`;
  // scalar-d fault injection yields `sigQ.mat = "faulted_d"` instead of true `active.mat`).
  action signCore(faultD: bool): bool = {
    val producedSig: Signature = {
      sigQ: {
        mat: if (faultD) "faulted_d" else active.mat,
        curve: active.curve,
        epoch: active.epoch,
      },
      digest: active.digestLive,
    }
    all {
      not(crashed),
      active.phase == "k_derived",
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      active' = {
        ...active,
        phase: "signed",
        digestAtSign: active.digestLive,
        sig: producedSig,
        selfVerified: false,
      },
      dispatchedSigns' = dispatchedSigns.union(Set({
        mat: active.mat,
        kInput: active.kInput,
        curve: active.curve,
        reservedDigest: active.reservedDigest,
        digestAtDerive: active.digestAtDerive,
        digestAtSign: active.digestLive,
        epochAtSign: active.epoch,
        currentEpochAtSign: currentEpoch,
        revokedBefore: active.mat.in(everRevoked),
      })),
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 5b: RFC 6979 candidate produced r=0 or s=0 -> consume slot and return to idle for retry_idx + 1
  action signCoreRetryZero = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase == "k_derived",
      active.retryIdx == 0,
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      retryZeroEvents' = retryZeroEvents + 1,
      journal' = journal.put(rk, "recorded"),
      volatileJournal' = volatileJournal.put(rk, "recorded"),
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 6a: Ghost-free self_verify against stored authenticated Q (`ECDSA-017`, `CRYPTO-Q4`, `C8(1)`).
  // Checks `active.sig` ONLY against authenticated `storedQ` — no redundant `faultOnD` guard.
  action selfVerifyPass = all {
    not(crashed),
    active.phase == "signed",
    active.physKey.in(persistedKeys.keys()),
    val authQ = persistedKeys.get(active.physKey).storedQ
    val qMatches =
      active.sig.sigQ.mat == authQ.mat and
      (MUT_CROSS_CURVE_KEY_REUSE or active.sig.sigQ.curve == authQ.curve) and
      (MUT_SKIP_GENERATION_FENCE or active.sig.sigQ.epoch == authQ.epoch)
    val digestMatches = MUT_DIGEST_TOCTOU or (active.sig.digest == active.digestLive)
    all {
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      qMatches,
      digestMatches,
      active' = {
        ...active,
        phase: "self_verified",
        digestAtVerify: active.digestLive,
        selfVerified: true,
      },
      verifiedEvents' = verifiedEvents.union(Set({
        digestAtDerive: active.digestAtDerive,
        digestAtSign: active.digestAtSign,
        digestAtVerify: active.digestLive,
      })),
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 6b: self_verify detects signature mismatch against stored Q -> fail closed (no release)
  action selfVerifyFailClosed = all {
    not(crashed),
    active.phase == "signed",
    active.physKey.in(persistedKeys.keys()),
    val rk = activeResKey(active)
    val authQ = persistedKeys.get(active.physKey).storedQ
    all {
      not(verifySig(active.sig, authQ, active.digestLive)),
      journal' = journal.put(rk, "unresolved"),
      volatileJournal' = volatileJournal.put(rk, "unresolved"),
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      everUnresolved' = everUnresolved.union(Set(rk)),
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Mutant M6 only: recomputes Q' = d'*G from the faulted scalar (i.e. `active.sig.sigQ`)
  // instead of checking stored authenticated Q -> faulted sig passes verify with zero ghost flags!
  action selfVerifyBuggyRecomputeQ = all {
    MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q,
    not(crashed),
    active.phase == "signed",
    active.physKey.in(persistedKeys.keys()),
    val authQ = persistedKeys.get(active.physKey).storedQ
    val recomputedQ = active.sig.sigQ
    all {
      not(verifySig(active.sig, authQ, active.digestLive)),
      verifySig(active.sig, recomputedQ, active.digestLive),
      active' = {
        ...active,
        phase: "self_verified",
        digestAtVerify: active.digestLive,
        selfVerified: true,
      },
      verifiedEvents' = verifiedEvents.union(Set({
        digestAtDerive: active.digestAtDerive,
        digestAtSign: active.digestAtSign,
        digestAtVerify: active.digestLive,
      })),
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 7a: Stage `"recorded"` entry into volatile/temp file (NOT yet fsynced to disk).
  // Under M6, may also bypass self_verify directly from `"signed"`.
  action writePending = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      (active.phase == "self_verified") or (MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q and active.phase == "signed"),
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      not(rk.in(everUnresolved)),
      not(rk.in(everCrashedPending)),
      volatileJournal' = volatileJournal.put(rk, "recorded"),
      active' = {
        ...active,
        phase: "write_pending",
      },
      journal' = journal,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 7b: fsync temp/data file (data flushed, directory rename NOT yet durable).
  action fsyncFile = all {
    not(crashed),
    active.phase == "write_pending",
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    active' = {
      ...active,
      phase: "file_fsynced",
    },
    journal' = journal,
    volatileJournal' = volatileJournal,
    currentEpoch' = currentEpoch,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Step 7c: fsync parent directory -> entry is now genuinely durable in `journal`.
  action fsyncDir = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase == "file_fsynced",
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      journal' = journal.put(rk, "recorded"),
      volatileJournal' = volatileJournal.put(rk, "recorded"),
      journalSeq' = journalSeq + 1,
      extAnchor' = extAnchor + 1,
      active' = {
        ...active,
        phase: "dir_fsynced",
      },
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 7d: acknowledge commit to signer (`M16` skips `fsyncDir` and acknowledges from `file_fsynced`).
  action ackCommit = all {
    not(crashed),
    (active.phase == "dir_fsynced") or (MUT_SKIP_DIR_FSYNC and active.phase == "file_fsynced"),
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    active' = {
      ...active,
      phase: "recorded",
    },
    journal' = journal,
    volatileJournal' = volatileJournal,
    currentEpoch' = currentEpoch,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Step 8: release signature after acknowledged commit (`ECDSA-019`)
  action release = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase == "recorded",
      rk.in(volatileJournal.keys()),
      volatileJournal.get(rk) == "recorded",
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      releasedSigs' = releasedSigs.union(Set({
        releaseSeq: releaseSeq,
        resKey: rk,
        mat: active.mat,
        kInput: active.kInput,
        sig: active.sig,
        selfVerified: active.selfVerified,
        epochAtRelease: active.epoch,
        currentEpochAtRelease: currentEpoch,
        revokedBefore: active.mat.in(everRevoked),
      })),
      releaseSeq' = releaseSeq + 1,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
    }
  }

  // Mutant M3 only: release signature directly from self_verified BEFORE durable commit
  action releaseBypassRecord = {
    val rk = activeResKey(active)
    all {
      MUT_RELEASE_BEFORE_RECORD,
      not(crashed),
      active.phase == "self_verified",
      active.selfVerified,
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      releasedSigs' = releasedSigs.union(Set({
        releaseSeq: releaseSeq,
        resKey: rk,
        mat: active.mat,
        kInput: active.kInput,
        sig: active.sig,
        selfVerified: active.selfVerified,
        epochAtRelease: active.epoch,
        currentEpochAtRelease: currentEpoch,
        revokedBefore: active.mat.in(everRevoked),
      })),
      releaseSeq' = releaseSeq + 1,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      journal' = journal,
      volatileJournal' = volatileJournal,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
    }
  }

  // =========================================================================
  // Crash Boundaries & Recovery (All Commit Boundaries Included)
  // =========================================================================

  // Crash boundary 1: crash before sign_core dispatch (including right after durable `"pending"` write).
  action crashBeforeDispatch = {
    val hasPending = active.phase == "pending" or active.phase == "k_derived"
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase.in(Set("authorized", "bound", "pending", "k_derived")),
      journal' = journal,
      volatileJournal' = journal,
      everCrashedPending' = if (hasPending) everCrashedPending.union(Set(rk)) else everCrashedPending,
      crashed' = true,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Crash boundary 2: crash after sign_core dispatch and BEFORE durable `fsyncDir`
  // (covers `"signed"`, `"self_verified"`, `"write_pending"`, and `"file_fsynced"`).
  // Volatile page-cache writes are lost; durable `journal` retains `"pending"`.
  action crashAfterDispatchBeforeRecord = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase.in(Set("signed", "self_verified", "write_pending", "file_fsynced")),
      journal' = journal,
      volatileJournal' = journal,
      everCrashedPending' = everCrashedPending.union(Set(rk)),
      crashed' = true,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      everUnresolved' = everUnresolved,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Crash boundary 3: ambiguous commit crash (after durable `fsyncDir`, before `ackCommit` or `release`).
  action crashAfterRecordBeforeRelease = all {
    not(crashed),
    active.phase.in(Set("dir_fsynced", "recorded")),
    crashed' = true,
    active' = IDLE_ATTEMPT,
    journal' = journal,
    volatileJournal' = journal,
    currentEpoch' = currentEpoch,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    reserveSeq' = reserveSeq,
    releaseSeq' = releaseSeq,
    persistedKeys' = persistedKeys,
    loadedKeys' = loadedKeys,
    materialOrigin' = materialOrigin,
    everRevoked' = everRevoked,
    journalSeq' = journalSeq,
    extAnchor' = extAnchor,
    backupTaken' = backupTaken,
    backupPersistedKeys' = backupPersistedKeys,
    backupJournal' = backupJournal,
    backupSeq' = backupSeq,
    revokeBlockedCount' = revokeBlockedCount,
    rollbackBlockedCount' = rollbackBlockedCount,
    reloadEvents' = reloadEvents,
    aliasJournal' = aliasJournal,
    usedKInputs' = usedKInputs,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Restart recovery: promotes ALL durable `"pending"` entries to `"unresolved"` and retains them.
  // - M2 (`MUT_CLEAR_UNRESOLVED_ON_RESTART`): clears `"unresolved"` entries on restart.
  // - M11 (`MUT_DROP_PENDING_ON_RESTART`): drops `"pending"` entries instead of promoting.
  action restartRecover = {
    val pendingKeys = journal.keys().filter(k => journal.get(k) == "pending")
    val promotedJournal = journal.keys().mapBy(k =>
      if (journal.get(k) == "pending") "unresolved" else journal.get(k)
    )
    val nextJournal =
      if (MUT_DROP_PENDING_ON_RESTART)
        journal.keys().filter(k => journal.get(k) != "pending").mapBy(k => journal.get(k))
      else if (MUT_CLEAR_UNRESOLVED_ON_RESTART)
        promotedJournal.keys().filter(k => promotedJournal.get(k) != "unresolved").mapBy(k => promotedJournal.get(k))
      else
        promotedJournal
    val nextEverUnresolved =
      if (MUT_DROP_PENDING_ON_RESTART) everUnresolved
      else everUnresolved.union(pendingKeys)
    all {
      crashed,
      crashed' = false,
      recoveredCount' = recoveredCount + 1,
      journal' = nextJournal,
      volatileJournal' = nextJournal,
      everUnresolved' = nextEverUnresolved,
      everCrashedPending' = everCrashedPending,
      active' = IDLE_ATTEMPT,
      currentEpoch' = currentEpoch,
      retryZeroEvents' = retryZeroEvents,
      reserveSeq' = reserveSeq,
      releaseSeq' = releaseSeq,
      persistedKeys' = persistedKeys,
      loadedKeys' = loadedKeys,
      materialOrigin' = materialOrigin,
      everRevoked' = everRevoked,
      journalSeq' = journalSeq,
      extAnchor' = extAnchor,
      backupTaken' = backupTaken,
      backupPersistedKeys' = backupPersistedKeys,
      backupJournal' = backupJournal,
      backupSeq' = backupSeq,
      revokeBlockedCount' = revokeBlockedCount,
      rollbackBlockedCount' = rollbackBlockedCount,
      reloadEvents' = reloadEvents,
      aliasJournal' = aliasJournal,
      usedKInputs' = usedKInputs,
      maxRetryUsed' = maxRetryUsed,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Helper step combining forward progress with 1-in-5 crash injection at active phases
  // so every crash boundary stays 100% reachable while multi-release & retry traces
  // achieve high coverage within 20000 x 40 simulation bounds.
  action activeCrashOrAdvance = all {
    not(crashed),
    active.phase != "idle",
    nondet faultRoll = Set(0, 1, 2, 3, 4).oneOf()
    if (faultRoll == 0)
      any {
        crashBeforeDispatch,
        crashAfterDispatchBeforeRecord,
        crashAfterRecordBeforeRelease,
      }
    else
      any {
        {
          nondet d = DIGESTS.oneOf()
          bindInput("transcript", false, d)
        },
        {
          nondet d = DIGESTS.oneOf()
          bindInput("prehashed", true, d)
        },
        {
          all {
            MUT_PREHASHED_WITHOUT_CAP,
            nondet d = DIGESTS.oneOf()
            bindInput("prehashed", false, d)
          }
        },
        reserve(0),
        reserve(1),
        {
          val availDigests = if (MUT_OMIT_DIGEST_BINDING) DIGESTS else Set(active.reservedDigest)
          nondet dDerive = availDigests.oneOf()
          deriveK(dDerive)
        },
        mutateDigestToctou,
        signCore(false),
        signCore(true),
        signCoreRetryZero,
        selfVerifyPass,
        selfVerifyFailClosed,
        selfVerifyBuggyRecomputeQ,
        writePending,
        fsyncFile,
        fsyncDir,
        ackCommit,
        release,
        releaseBypassRecord,
      }
  }

  action idleStep = all {
    not(crashed),
    active.phase == "idle",
    any {
      {
        val availHandles = loadedKeys.keys()
        val availEpochs = if (MUT_SKIP_GENERATION_FENCE) EPOCHS else Set(currentEpoch)
        all {
          availHandles.size() > 0,
          nondet h = availHandles.oneOf()
          val availCurves = if (MUT_CROSS_CURVE_KEY_REUSE) CURVES else Set(loadedKeys.get(h).curve)
          nondet c = availCurves.oneOf()
          nondet prof = PROFILES.oneOf()
          nondet ep = availEpochs.oneOf()
          authorize(h, c, prof, ep)
        }
      },
      {
        val freeLabels = LABELS.exclude(loadedKeys.keys())
        all {
          freeLabels.size() > 0,
          nondet l = freeLabels.oneOf()
          nondet m = MATERIALS.oneOf()
          nondet c = CURVES.oneOf()
          nondet allowPre = Set(true, false).oneOf()
          importKey(l, m, c, allowPre)
        }
      },
      {
        all {
          loadedKeys.keys().size() > 0,
          nondet l = loadedKeys.keys().oneOf()
          revoke(l)
        }
      },
      {
        all {
          everRevoked.size() > 0,
          nondet l = LABELS.oneOf()
          nondet m = everRevoked.oneOf()
          rejectRevokedAccess(l, m)
        }
      },
      {
        nondet l = LABELS.oneOf()
        nondet m = MATERIALS.oneOf()
        nondet c = CURVES.oneOf()
        nondet allowPre = Set(true, false).oneOf()
        restartAndReload(l, m, c, allowPre)
      },
      takeBackup,
      rollbackRestore,
    }
  }

  // Non-deterministic step transition for bounded simulation.
  action step = any {
    restartRecover,
    rotateEpoch,
    activeCrashOrAdvance,
    idleStep,
  }

  // =========================================================================
  // 15 Safety Invariants (`ECDSA-022`, `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`, `C2`, `C8`)
  // =========================================================================

  // 1. Single digest bound per nonce reservation & real kInput (`M1`, `M15`)
  val invSingleDigestPerNonce: bool =
    dispatchedSigns.forall(e => e.digestAtSign == e.reservedDigest) and
    dispatchedSigns.forall(e1 =>
      dispatchedSigns.forall(e2 =>
        (e1.kInput == e2.kInput) implies (e1.digestAtSign == e2.digestAtSign)
      )
    )

  // 2. Crash-pending reservations are promoted Pending -> Unresolved on restart and durably retained (`M2`, `M11`)
  val invCrashUnresolvedRetained: bool =
    everUnresolved.forall(rk =>
      rk.in(journal.keys()) and journal.get(rk) == "unresolved"
    ) and
    (if (crashed)
      everCrashedPending.forall(rk =>
        rk.in(journal.keys()) and
        (journal.get(rk) == "pending" or journal.get(rk) == "unresolved")
      )
    else
      everCrashedPending.forall(rk =>
        rk.in(journal.keys()) and journal.get(rk) == "unresolved"
      ))

  // 3. Durable journal record (after fsyncDir) MUST precede any signature release (`M3`, `M16`) — ghost-free
  val invRecordBeforeRelease: bool =
    releasedSigs.forall(rel =>
      rel.resKey.in(journal.keys()) and
      journal.get(rel.resKey) == "recorded"
    )

  // 4. Stale key epochs cannot sign or release after epoch rotation (`M4`)
  val invGenerationFence: bool =
    dispatchedSigns.forall(e => e.epochAtSign == e.currentEpochAtSign) and
    releasedSigs.forall(r => r.epochAtRelease == r.currentEpochAtRelease)

  // 5. Retry index strictly monotonic per (curve, profile, physKey, epoch, digest)
  //    stated purely over immutable `reserveHistory` (`M5`)
  val invMonotonicRetryIdx: bool =
    reserveHistory.forall(e1 =>
      reserveHistory.forall(e2 =>
        (e1.baseKey == e2.baseKey and e1.seq < e2.seq) implies (e1.retryIdx < e2.retryIdx)
      )
    )

  // 6. Released signatures MUST pass ghost-free `verifySig(sig, storedQ, digest)` against authenticated Q (`M6`, `C8(1)`)
  val invSelfVerifyStoredQBeforeRelease: bool =
    releasedSigs.forall(rel =>
      rel.selfVerified and
      rel.mat.in(materialOrigin.keys()) and
      verifySig(
        rel.sig,
        { mat: rel.mat, curve: materialOrigin.get(rel.mat).curve, epoch: rel.epochAtRelease },
        rel.resKey.digest
      )
    )

  val invStoredQSelfVerify: bool = invSelfVerifyStoredQBeforeRelease

  // 7. Distinct handle aliases mapping to one physical key cannot reserve the same physical slot (`M7`, `FM-Q3`)
  val invAliasExclusion: bool =
    physicalReservations.forall(r1 =>
      physicalReservations.forall(r2 =>
        (r1.physResKey == r2.physResKey) implies (r1.handle == r2.handle)
      )
    )

  // 8. Prehashed digest admission MUST hold PrehashedSignCap and key policy (`M8`, `ECDSA-018`)
  val invPrehashedCapabilityGated: bool =
    admittedRequests.forall(req =>
      (req.mode == "prehashed") implies (req.hasPrehashedCap and req.policyAllowsPrehashed)
    )

  // 9. One physical key scalar d is bound strictly to ONE curve (`M9`, `CRYPTO-Q3`)
  val invKeyBoundToSingleCurve: bool =
    admittedRequests.forall(req =>
      req.mat.in(materialOrigin.keys()) and req.curve == materialOrigin.get(req.mat).curve
    ) and
    dispatchedSigns.forall(e =>
      e.mat.in(materialOrigin.keys()) and e.curve == materialOrigin.get(e.mat).curve
    )

  // 10. Bound digest cannot mutate between derive_k, sign_core, and self_verify (`M10`, `CRYPTO-Q3`)
  val invDigestImmutableAcrossSignAndVerify: bool =
    dispatchedSigns.forall(e => e.digestAtDerive == e.digestAtSign) and
    verifiedEvents.forall(v =>
      v.digestAtDerive == v.digestAtSign and v.digestAtSign == v.digestAtVerify
    )

  // 11. Revoked physical material is never loaded under any label and never signs (`C2`, `M12`, `M13`)
  val invRevokedMaterialNeverSigns: bool =
    loadedKeys.keys().forall(l => not(loadedKeys.get(l).mat.in(everRevoked))) and
    dispatchedSigns.forall(e => not(e.revokedBefore)) and
    releasedSigs.forall(r => not(r.revokedBefore))

  // 12. Every physical key material signs and loads strictly on a single curve (`C2`, `M9`, `M14`)
  val invMaterialSingleCurve: bool =
    loadedKeys.keys().forall(l =>
      loadedKeys.get(l).mat.in(materialOrigin.keys()) and
      loadedKeys.get(l).curve == materialOrigin.get(loadedKeys.get(l).mat).curve
    ) and
    dispatchedSigns.forall(a =>
      dispatchedSigns.forall(b =>
        (a.mat == b.mat) implies (a.curve == b.curve)
      )
    )

  // 13. Every reload matches the material's stored authenticated Q, curve, and policy (`C2`, `M14`)
  val invReloadMatchesStoredQAndPolicy: bool =
    reloadEvents.forall(ev =>
      ev.mat.in(materialOrigin.keys()) and
      ev.curve == materialOrigin.get(ev.mat).curve and
      ev.policy == materialOrigin.get(ev.mat).policy and
      ev.storedQ.mat == ev.mat and
      ev.storedQ.curve == materialOrigin.get(ev.mat).curve
    ) and
    loadedKeys.keys().forall(l =>
      loadedKeys.get(l).mat.in(materialOrigin.keys()) and
      loadedKeys.get(l).curve == materialOrigin.get(loadedKeys.get(l).mat).curve and
      loadedKeys.get(l).policy == materialOrigin.get(loadedKeys.get(l).mat).policy and
      loadedKeys.get(l).storedQ.mat == loadedKeys.get(l).mat and
      loadedKeys.get(l).storedQ.curve == materialOrigin.get(loadedKeys.get(l).mat).curve
    )

  // 14. Same RFC 6979 kInput always signs the exact same digest (`C8(2)`, `M15`)
  val invSameKInputSameDigest: bool =
    dispatchedSigns.forall(e1 =>
      dispatchedSigns.forall(e2 =>
        (e1.kInput == e2.kInput) implies (e1.digestAtSign == e2.digestAtSign)
      )
    ) and
    releasedSigs.forall(r1 =>
      releasedSigs.forall(r2 =>
        (r1.kInput == r2.kInput) implies (r1.sig.digest == r2.sig.digest)
      )
    )

  // 15. At most one signature release per RFC 6979 kInput (`C8(2)`, `M15`)
  val invOneReleasePerKInput: bool =
    releasedSigs.forall(r1 =>
      releasedSigs.forall(r2 =>
        (r1.kInput == r2.kInput) implies (r1.releaseSeq == r2.releaseSeq)
      )
    )

  val invAll: bool =
    invSingleDigestPerNonce and
    invCrashUnresolvedRetained and
    invRecordBeforeRelease and
    invGenerationFence and
    invMonotonicRetryIdx and
    invSelfVerifyStoredQBeforeRelease and
    invAliasExclusion and
    invPrehashedCapabilityGated and
    invKeyBoundToSingleCurve and
    invDigestImmutableAcrossSignAndVerify and
    invRevokedMaterialNeverSigns and
    invMaterialSingleCurve and
    invReloadMatchesStoredQAndPolicy and
    invSameKInputSameDigest and
    invOneReleasePerKInput

  // =========================================================================
  // Reachability Witnesses & Negated Coverage Targets (`20000 x 40`, `C8(5)`)
  // =========================================================================

  val witnessCleanRelease: bool =
    releasedSigs.size() >= 1 and
    releasedSigs.exists(r =>
      r.selfVerified and
      r.resKey.in(journal.keys()) and
      journal.get(r.resKey) == "recorded"
    )

  val witnessSecondRelease: bool =
    releasedSigs.size() >= 2

  val witnessCrashUnresolvedRecovery: bool =
    not(crashed) and
    recoveredCount >= 1 and
    everUnresolved.size() >= 1 and
    invCrashUnresolvedRetained

  val witnessRetrySuccess: bool =
    retryZeroEvents >= 1 and
    releasedSigs.exists(r => r.resKey.retryIdx == 1)

  val witnessRevokeBlocked: bool =
    everRevoked.size() >= 1 and
    revokeBlockedCount >= 1

  val witnessBackupRollbackBlocked: bool =
    backupTaken and
    rollbackBlockedCount >= 1

  // Explicit negated reachability witnesses (MUST be violated at 20000 x 40 on clean model)
  val notWitnessCleanRelease: bool = not(witnessCleanRelease)
  val notWitnessCrashUnresolvedRecovery: bool = not(witnessCrashUnresolvedRecovery)
  val notWitnessRetrySuccess: bool = not(witnessRetrySuccess)
  val negWitnessSecondRelease: bool = not(witnessSecondRelease)
  val negWitnessRetrySucceeded: bool = not(witnessRetrySuccess)
  val negWitnessRevokeBlocked: bool = not(witnessRevokeBlocked)
  val negWitnessBackupRollbackBlocked: bool = not(witnessBackupRollbackBlocked)
}
