// Parameterized Quint custody model for ECDSA signing (`ECDSA-015`..`ECDSA-019`,
// `ECDSA-022`, `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`).
//
// State space:
//   - 1 physical key ("pk1"), 2 handle aliases ("h1", "h2") resolving to "pk1"
//   - 2 curves ("secp256k1", "p256"), physical key bound to single curve "secp256k1"
//   - 2 profiles ("cip49", "strict_der")
//   - 2 digests mod n ("z1", "z2")
//   - 2 epochs (1, 2) with generation fencing
//   - 2 retry slots (retry_idx in {0, 1})
//   - ordinary ("transcript") + capability-gated ("prehashed") admission
//   - stored authenticated public key Q bound at key creation/epoch rotation
//   - all 3 crash boundaries (before dispatch, after dispatch before record, after record before release)
//
// Instantiated cleanly (all 11 MUT_* flags false) in `ecdsa_custody.qnt`,
// and with one single mutant enabled per file in `ecdsa_custody_mutants/m1..m11`.
//
// Hardened R1 (`D4-15`):
// - Separates durable `pending` journal write (`reserve`) from `signCore` dispatch
//   with a crash point between them (`crashBeforeDispatch` / `crashAfterDispatchBeforeRecord`).
// - Crash actions NEVER write `"unresolved"`: they leave `"pending"` in the durable
//   journal so `restartRecover` genuinely promotes `"pending" -> "unresolved"` (`M11` kills
//   dropping `"pending"` on restart, `M2` kills clearing `"unresolved"` on restart).
// - `invMonotonicRetryIdx` is stated purely over the immutable `reserveHistory` log
//   (zero dependence on the mutable `maxRetryUsed` map).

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

  pure val PHYS_KEY: str = "pk1"
  pure val HANDLES: Set[str] = Set("h1", "h2")
  pure val CURVES: Set[str] = Set("secp256k1", "p256")
  pure val PROFILES: Set[str] = Set("cip49", "strict_der")
  pure val DIGESTS: Set[str] = Set("z1", "z2")
  pure val EPOCHS: Set[int] = Set(1, 2)
  pure val RETRIES: Set[int] = Set(0, 1)
  pure val MODES: Set[str] = Set("transcript", "prehashed")

  pure def resolvePhysicalKey(h: str): str =
    if (h.in(HANDLES)) PHYS_KEY else h

  pure def flipDigest(d: str): str =
    if (d == "z1") "z2" else "z1"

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

  type StoredPublicKey = {
    pk: str,
    curve: str,
    epoch: int,
    faulted: bool,
  }

  type ActiveAttempt = {
    phase: str,
    handle: str,
    physKey: str,
    curve: str,
    profile: str,
    epoch: int,
    mode: str,
    hasPrehashedCap: bool,
    digestBound: str,
    digestLive: str,
    digestAtDerive: str,
    digestAtSign: str,
    digestAtVerify: str,
    retryIdx: int,
    nonceId: int,
    reservedDigest: str,
    faultOnD: bool,
    selfVerified: bool,
    verifiedAgainstStoredQ: bool,
  }

  type AdmittedReqEvent = {
    curve: str,
    mode: str,
    hasPrehashedCap: bool,
  }

  // Immutable append-only reservation history entry (`D4-15`: no mutable map dependence!)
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
    nonceId: int,
    curve: str,
    reservedDigest: str,
    digestAtDerive: str,
    digestAtSign: str,
    epochAtSign: int,
    currentEpochAtSign: int,
  }

  type VerifiedEvent = {
    digestAtDerive: str,
    digestAtSign: str,
    digestAtVerify: str,
  }

  type ReleasedSigEvent = {
    resKey: ResKey,
    nonceId: int,
    recordedAtRelease: bool,
    selfVerified: bool,
    verifiedAgainstStoredQ: bool,
    faultedD: bool,
    epochAtRelease: int,
    currentEpochAtRelease: int,
  }

  pure val IDLE_ATTEMPT: ActiveAttempt = {
    phase: "idle",
    handle: "",
    physKey: "",
    curve: "",
    profile: "",
    epoch: 0,
    mode: "",
    hasPrehashedCap: false,
    digestBound: "",
    digestLive: "",
    digestAtDerive: "",
    digestAtSign: "",
    digestAtVerify: "",
    retryIdx: -1,
    nonceId: 0,
    reservedDigest: "",
    faultOnD: false,
    selfVerified: false,
    verifiedAgainstStoredQ: false,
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

  var keyBoundCurve: str
  var currentEpoch: int
  var storedQ: StoredPublicKey
  var crashed: bool
  var recoveredCount: int
  var retryZeroEvents: int
  var nextNonceId: int
  var reserveSeq: int

  var journal: ResKey -> str
  var aliasJournal: AliasResKey -> str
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

  action init = all {
    keyBoundCurve' = "secp256k1",
    currentEpoch' = 1,
    storedQ' = { pk: PHYS_KEY, curve: "secp256k1", epoch: 1, faulted: false },
    crashed' = false,
    recoveredCount' = 0,
    retryZeroEvents' = 0,
    nextNonceId' = 1,
    reserveSeq' = 0,
    journal' = Map(),
    aliasJournal' = Map(),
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

  // Epoch rotation (1 -> 2), updating stored authenticated Q to new epoch
  action rotateEpoch = all {
    not(crashed),
    currentEpoch == 1,
    currentEpoch' = 2,
    storedQ' = { pk: PHYS_KEY, curve: keyBoundCurve, epoch: 2, faulted: false },
    keyBoundCurve' = keyBoundCurve,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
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

  // Step 1: authorize opaque key handle bound to a single curve and current epoch
  action authorize(h: str, c: str, prof: str, ep: int): bool = all {
    not(crashed),
    active.phase == "idle",
    h.in(HANDLES),
    c.in(CURVES),
    prof.in(PROFILES),
    ep.in(EPOCHS),
    MUT_CROSS_CURVE_KEY_REUSE or (c == keyBoundCurve),
    MUT_SKIP_GENERATION_FENCE or (ep == currentEpoch),
    active' = {
      ...IDLE_ATTEMPT,
      phase: "authorized",
      handle: h,
      physKey: resolvePhysicalKey(h),
      curve: c,
      profile: prof,
      epoch: ep,
    },
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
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

  // Step 2: bind domain-separated transcript OR capability-gated prehashed digest (`ECDSA-018`)
  action bindInput(m: str, hasCap: bool, d: str): bool = all {
    not(crashed),
    active.phase == "authorized",
    m.in(MODES),
    d.in(DIGESTS),
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    MUT_PREHASHED_WITHOUT_CAP or ((m == "prehashed") implies hasCap),
    active' = {
      ...active,
      phase: "bound",
      mode: m,
      hasPrehashedCap: hasCap,
      digestBound: d,
      digestLive: d,
    },
    admittedRequests' = admittedRequests.union(Set({
      curve: active.curve,
      mode: m,
      hasPrehashedCap: hasCap,
    })),
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
  }

  // Step 3: durable one-use 6-tuple "pending" reservation (`ECDSA-016`, `FM-Q3`, `M5`, `M7`, `D4-15`)
  // Persists `"pending"` BEFORE nonce derivation or `signCore` dispatch, leaving an explicit
  // crash point between durable `"pending"` write and dispatch.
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
    val bk: BaseKey = activeBaseKey(active)
    val priorMax: int = if (bk.in(maxRetryUsed.keys())) maxRetryUsed.get(bk) else -1
    val newMax: int = if (rIdx > priorMax) rIdx else priorMax
    val slotUnused: bool =
      if (MUT_ALIAS_AS_DISTINCT_KEY)
        not(ark.in(aliasJournal.keys()))
      else if (MUT_REUSE_RETRY_IDX)
        true
      else
        not(rk.in(journal.keys()))
    val monotonicOk: bool =
      if (MUT_REUSE_RETRY_IDX or MUT_ALIAS_AS_DISTINCT_KEY)
        true
      else
        rIdx > priorMax
    // Preserve any prior "unresolved" status in `journal` when M5/M7 erroneously re-reserve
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
      aliasJournal' = aliasJournal.put(ark, "pending"),
      maxRetryUsed' = maxRetryUsed.put(bk, newMax),
      nextNonceId' = nextNonceId + 1,
      reserveSeq' = reserveSeq + 1,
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
        nonceId: nextNonceId,
        reservedDigest: active.digestBound,
      },
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      everUnresolved' = everUnresolved,
      everCrashedPending' = everCrashedPending,
      admittedRequests' = admittedRequests,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Step 4: RFC 6979 nonce derivation (`M1` omits digest binding from reservation)
  action deriveK(dDerive: str): bool = all {
    not(crashed),
    active.phase == "pending",
    dDerive.in(DIGESTS),
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    MUT_OMIT_DIGEST_BINDING or (dDerive == active.reservedDigest),
    active' = {
      ...active,
      phase: "k_derived",
      digestLive: dDerive,
      digestAtDerive: dDerive,
    },
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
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

  // Mutant M10 only: TOCTOU digest buffer mutation between derive_k and sign_core / self_verify
  action mutateDigestToctou = all {
    MUT_DIGEST_TOCTOU,
    not(crashed),
    active.phase == "k_derived" or active.phase == "signed",
    active' = {
      ...active,
      digestLive: flipDigest(active.digestLive),
    },
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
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

  // Step 5a: custody-confined sign_core (with optional scalar-d fault injection `CRYPTO-Q4`)
  action signCore(faultD: bool): bool = all {
    not(crashed),
    active.phase == "k_derived",
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    active' = {
      ...active,
      phase: "signed",
      digestAtSign: active.digestLive,
      faultOnD: faultD,
      selfVerified: false,
      verifiedAgainstStoredQ: false,
    },
    dispatchedSigns' = dispatchedSigns.union(Set({
      nonceId: active.nonceId,
      curve: active.curve,
      reservedDigest: active.reservedDigest,
      digestAtDerive: active.digestAtDerive,
      digestAtSign: active.digestLive,
      epochAtSign: active.epoch,
      currentEpochAtSign: currentEpoch,
    })),
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    verifiedEvents' = verifiedEvents,
    releasedSigs' = releasedSigs,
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
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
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

  // Step 6a: clean self_verify against stored authenticated Q and independent digest copy (`ECDSA-017`, `CRYPTO-Q4`)
  action selfVerifyPass = all {
    not(crashed),
    active.phase == "signed",
    MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
    not(active.faultOnD),
    not(storedQ.faulted),
    storedQ.pk == active.physKey,
    MUT_CROSS_CURVE_KEY_REUSE or (storedQ.curve == active.curve),
    MUT_SKIP_GENERATION_FENCE or (storedQ.epoch == active.epoch),
    MUT_DIGEST_TOCTOU or (active.digestLive == active.digestAtSign),
    active' = {
      ...active,
      phase: "self_verified",
      digestAtVerify: active.digestLive,
      selfVerified: true,
      verifiedAgainstStoredQ: true,
    },
    verifiedEvents' = verifiedEvents.union(Set({
      digestAtDerive: active.digestAtDerive,
      digestAtSign: active.digestAtSign,
      digestAtVerify: active.digestLive,
    })),
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    releasedSigs' = releasedSigs,
  }

  // Step 6b: clean self_verify detects faulted scalar d against stored Q -> fail closed (no release!)
  action selfVerifyFailClosed = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase == "signed",
      active.faultOnD,
      journal' = journal.put(rk, "unresolved"),
      everUnresolved' = everUnresolved.union(Set(rk)),
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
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

  // Mutant M6 only: recompute Q from faulted d' so faulted signature falsely passes self_verify!
  action selfVerifyBuggyRecomputeQ = all {
    MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q,
    not(crashed),
    active.phase == "signed",
    active.faultOnD,
    active' = {
      ...active,
      phase: "self_verified",
      digestAtVerify: active.digestLive,
      selfVerified: true,
      verifiedAgainstStoredQ: false,
    },
    verifiedEvents' = verifiedEvents.union(Set({
      digestAtDerive: active.digestAtDerive,
      digestAtSign: active.digestAtSign,
      digestAtVerify: active.digestLive,
    })),
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    crashed' = crashed,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
    maxRetryUsed' = maxRetryUsed,
    everUnresolved' = everUnresolved,
    everCrashedPending' = everCrashedPending,
    admittedRequests' = admittedRequests,
    reserveHistory' = reserveHistory,
    physicalReservations' = physicalReservations,
    dispatchedSigns' = dispatchedSigns,
    releasedSigs' = releasedSigs,
  }

  // Step 7: durable record before release (`ECDSA-016`)
  // Under M6, may also bypass self_verify directly from "signed"
  action record = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      (active.phase == "self_verified") or (MUT_BYPASS_SELF_VERIFY_OR_RECOMPUTE_Q and active.phase == "signed"),
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      not(rk.in(everUnresolved)),
      not(rk.in(everCrashedPending)),
      journal' = journal.put(rk, "recorded"),
      active' = {
        ...active,
        phase: "recorded",
      },
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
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

  // Step 8: release signature after durable record (`ECDSA-019`)
  action release = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase == "recorded",
      rk.in(journal.keys()),
      journal.get(rk) == "recorded",
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      releasedSigs' = releasedSigs.union(Set({
        resKey: rk,
        nonceId: active.nonceId,
        recordedAtRelease: true,
        selfVerified: active.selfVerified,
        verifiedAgainstStoredQ: active.verifiedAgainstStoredQ,
        faultedD: active.faultOnD,
        epochAtRelease: active.epoch,
        currentEpochAtRelease: currentEpoch,
      })),
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      journal' = journal,
      aliasJournal' = aliasJournal,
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

  // Mutant M3 only: release signature directly from self_verified BEFORE durable record
  action releaseBypassRecord = {
    val rk = activeResKey(active)
    all {
      MUT_RELEASE_BEFORE_RECORD,
      not(crashed),
      active.phase == "self_verified",
      active.selfVerified,
      active.verifiedAgainstStoredQ,
      MUT_SKIP_GENERATION_FENCE or (active.epoch == currentEpoch),
      releasedSigs' = releasedSigs.union(Set({
        resKey: rk,
        nonceId: active.nonceId,
        recordedAtRelease: false,
        selfVerified: active.selfVerified,
        verifiedAgainstStoredQ: active.verifiedAgainstStoredQ,
        faultedD: active.faultOnD,
        epochAtRelease: active.epoch,
        currentEpochAtRelease: currentEpoch,
      })),
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      crashed' = crashed,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      journal' = journal,
      aliasJournal' = aliasJournal,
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

  // Crash boundary 1: crash before sign_core dispatch (including RIGHT AFTER durable "pending" write!).
  // Leaves durable `journal` UNCHANGED (`"pending"` stays `"pending"` on disk; crash never writes `"unresolved"`!).
  action crashBeforeDispatch = {
    val hasPending = active.phase == "pending" or active.phase == "k_derived"
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase.in(Set("authorized", "bound", "pending", "k_derived")),
      journal' = journal,
      everCrashedPending' = if (hasPending) everCrashedPending.union(Set(rk)) else everCrashedPending,
      crashed' = true,
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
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

  // Crash boundary 2: crash after sign_core dispatch and BEFORE durable record (`FM-Q3`, `D4-15`).
  // Leaves `"pending"` on disk so `restartRecover` must genuinely promote `"pending" -> "unresolved"`.
  action crashAfterDispatchBeforeRecord = {
    val rk = activeResKey(active)
    all {
      not(crashed),
      active.phase.in(Set("signed", "self_verified")),
      journal' = journal,
      everCrashedPending' = everCrashedPending.union(Set(rk)),
      crashed' = true,
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      recoveredCount' = recoveredCount,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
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

  // Crash boundary 3: crash after durable record and BEFORE release
  action crashAfterRecordBeforeRelease = all {
    not(crashed),
    active.phase == "recorded",
    crashed' = true,
    active' = IDLE_ATTEMPT,
    keyBoundCurve' = keyBoundCurve,
    currentEpoch' = currentEpoch,
    storedQ' = storedQ,
    recoveredCount' = recoveredCount,
    retryZeroEvents' = retryZeroEvents,
    nextNonceId' = nextNonceId,
    reserveSeq' = reserveSeq,
    journal' = journal,
    aliasJournal' = aliasJournal,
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

  // Restart recovery (`D4-15`, aligns with `libs/crypto_custody/journal.mbt`):
  // - Clean: promotes ALL `"pending"` entries in `journal` to `"unresolved"` and retains every `"unresolved"` entry.
  // - M2 (`MUT_CLEAR_UNRESOLVED_ON_RESTART`): clears `"unresolved"` entries on restart.
  // - M11 (`MUT_DROP_PENDING_ON_RESTART`): drops `"pending"` entries instead of promoting them to `"unresolved"`.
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
      everUnresolved' = nextEverUnresolved,
      everCrashedPending' = everCrashedPending,
      active' = IDLE_ATTEMPT,
      keyBoundCurve' = keyBoundCurve,
      currentEpoch' = currentEpoch,
      storedQ' = storedQ,
      retryZeroEvents' = retryZeroEvents,
      nextNonceId' = nextNonceId,
      reserveSeq' = reserveSeq,
      aliasJournal' = aliasJournal,
      maxRetryUsed' = maxRetryUsed,
      admittedRequests' = admittedRequests,
      reserveHistory' = reserveHistory,
      physicalReservations' = physicalReservations,
      dispatchedSigns' = dispatchedSigns,
      verifiedEvents' = verifiedEvents,
      releasedSigs' = releasedSigs,
    }
  }

  // Non-deterministic step transition for model checking & simulation.
  // Restricts nondet domains to enabled choices under the active mutant flags so
  // simulation explores deep clean and mutant traces without spurious guard rejections.
  action step = any {
    restartRecover,
    rotateEpoch,
    {
      val availCurves = if (MUT_CROSS_CURVE_KEY_REUSE) CURVES else Set(keyBoundCurve)
      val availEpochs = if (MUT_SKIP_GENERATION_FENCE) EPOCHS else Set(currentEpoch)
      nondet h = HANDLES.oneOf()
      nondet c = availCurves.oneOf()
      nondet prof = PROFILES.oneOf()
      nondet ep = availEpochs.oneOf()
      authorize(h, c, prof, ep)
    },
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
    record,
    release,
    releaseBypassRecord,
    crashBeforeDispatch,
    crashAfterDispatchBeforeRecord,
    crashAfterRecordBeforeRelease,
  }

  // =========================================================================
  // 10 Safety Invariants (`ECDSA-022`, `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`)
  // =========================================================================

  // 1. Single digest bound per nonce reservation (`M1`)
  val invSingleDigestPerNonce: bool =
    dispatchedSigns.forall(e => e.digestAtSign == e.reservedDigest) and
    dispatchedSigns.forall(e1 =>
      dispatchedSigns.forall(e2 =>
        (e1.nonceId == e2.nonceId) implies (e1.digestAtSign == e2.digestAtSign)
      )
    )

  // 2. Crash-pending reservations are promoted Pending -> Unresolved on restart and durably retained (`M2`, `M11`, `D4-15`)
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

  // 3. Durable journal record MUST precede any signature release (`M3`)
  val invRecordBeforeRelease: bool =
    releasedSigs.forall(rel =>
      rel.recordedAtRelease and
      rel.resKey.in(journal.keys()) and
      journal.get(rel.resKey) == "recorded"
    )

  // 4. Stale key epochs cannot sign or release after epoch rotation (`M4`)
  val invGenerationFence: bool =
    dispatchedSigns.forall(e => e.epochAtSign == e.currentEpochAtSign) and
    releasedSigs.forall(r => r.epochAtRelease == r.currentEpochAtRelease)

  // 5. Retry index strictly monotonic per (curve, profile, physKey, epoch, digest)
  //    stated purely over immutable `reserveHistory` (`M5`, `D4-15` — zero reliance on `maxRetryUsed`)
  val invMonotonicRetryIdx: bool =
    reserveHistory.forall(e1 =>
      reserveHistory.forall(e2 =>
        (e1.baseKey == e2.baseKey and e1.seq < e2.seq) implies (e1.retryIdx < e2.retryIdx)
      )
    )

  // 6. Released signatures MUST pass self_verify against stored authenticated Q (`M6`, `CRYPTO-Q4`)
  val invSelfVerifyStoredQBeforeRelease: bool =
    releasedSigs.forall(rel =>
      rel.selfVerified and rel.verifiedAgainstStoredQ and not(rel.faultedD)
    )

  // 7. Distinct handle aliases mapping to one physical key cannot reserve the same physical slot (`M7`, `FM-Q3`)
  val invAliasExclusion: bool =
    physicalReservations.forall(r1 =>
      physicalReservations.forall(r2 =>
        (r1.physResKey == r2.physResKey) implies (r1.handle == r2.handle)
      )
    )

  // 8. Prehashed digest admission MUST hold PrehashedSignCap (`M8`, `ECDSA-018`)
  val invPrehashedCapabilityGated: bool =
    admittedRequests.forall(req =>
      (req.mode == "prehashed") implies req.hasPrehashedCap
    )

  // 9. One physical key scalar d is bound strictly to ONE curve (`M9`, `CRYPTO-Q3`)
  val invKeyBoundToSingleCurve: bool =
    admittedRequests.forall(req => req.curve == keyBoundCurve) and
    dispatchedSigns.forall(e => e.curve == keyBoundCurve)

  // 10. Bound digest cannot mutate between derive_k, sign_core, and self_verify (`M10`, `CRYPTO-Q3`)
  val invDigestImmutableAcrossSignAndVerify: bool =
    dispatchedSigns.forall(e => e.digestAtDerive == e.digestAtSign) and
    verifiedEvents.forall(v =>
      v.digestAtDerive == v.digestAtSign and v.digestAtSign == v.digestAtVerify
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
    invDigestImmutableAcrossSignAndVerify

  // =========================================================================
  // 3 Reachability Witnesses (+ negated helpers for `quint run` checks)
  // =========================================================================

  val witnessCleanRelease: bool =
    releasedSigs.size() >= 1 and
    releasedSigs.exists(r =>
      r.selfVerified and r.verifiedAgainstStoredQ and r.recordedAtRelease
    )

  val witnessCrashUnresolvedRecovery: bool =
    not(crashed) and
    recoveredCount >= 1 and
    everUnresolved.size() >= 1 and
    invCrashUnresolvedRetained

  val witnessRetrySuccess: bool =
    retryZeroEvents >= 1 and
    releasedSigs.exists(r => r.resKey.retryIdx == 1)

  val notWitnessCleanRelease: bool = not(witnessCleanRelease)
  val notWitnessCrashUnresolvedRecovery: bool = not(witnessCrashUnresolvedRecovery)
  val notWitnessRetrySuccess: bool = not(witnessRetrySuccess)
}
