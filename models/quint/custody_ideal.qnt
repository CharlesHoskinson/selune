// UC-Style Ideal Custody Signing Functionality `F_SIG` (`E3`, `E6`).
//
// Models the ideal functional specification of ECDSA custody signing with:
//   - State: `{ keyMaterial, revokedSet, epoch, curve, policy, signedSet }`
//     plus monotonic external rollback anchor and per-stage emulation log
//   - Named adversary ports: `advImport`, `advRevoke`, `advSign`, `advReload`,
//     `advRollback` (plus `advTakeBackup` and `advRotateEpoch`)
//   - Per-stage refinement predicates (`E6`): `parse`, `verify`, `sign`, `journal`
//     and sequential composition invariant `invIdealStageComposition`
//
// Note (`E3`): This checks functional emulation & invariant preservation via
// bounded simulation; cryptographic indistinguishability is outside finite-state
// Quint simulation.

module custody_ideal {
  type CurveId = str
  type MaterialId = str
  type LabelId = str
  type DigestId = str
  type ModeId = str
  type StageId = str

  pure val LABELS: Set[LabelId] = Set("h1", "h2", "h3")
  pure val MATERIALS: Set[MaterialId] = Set("d1", "d2")
  pure val CURVES: Set[CurveId] = Set("secp256k1", "p256")
  pure val DIGESTS: Set[DigestId] = Set("z1", "z2")
  pure val RETRIES: Set[int] = Set(0, 1)
  pure val MODES: Set[ModeId] = Set("transcript", "prehashed")
  pure val STAGES: Set[StageId] = Set("parse", "verify", "sign", "journal")
  pure val MAX_EPOCH: int = 2

  type IdealPolicy = {
    allowPrehashed: bool,
  }

  type IdealKInput = {
    material: MaterialId,
    digest: DigestId,
    retryIdx: int,
  }

  type SignedEntry = {
    signSeq: int,
    material: MaterialId,
    curve: CurveId,
    epoch: int,
    digest: DigestId,
    retryIdx: int,
    mode: ModeId,
    usedPrehashCap: bool,
  }

  type StageObservation = {
    stage: StageId,
    signSeq: int,
    material: MaterialId,
    curve: CurveId,
    epoch: int,
    digest: DigestId,
    retryIdx: int,
    ok: bool,
  }

  type FSigState = {
    keyMaterial: Set[MaterialId],
    revokedSet: Set[MaterialId],
    revokedAtSeq: MaterialId -> int,
    epoch: int,
    curve: MaterialId -> CurveId,
    policy: MaterialId -> IdealPolicy,
    labelMap: LabelId -> MaterialId,
    signedSet: Set[SignedEntry],
    usedNonces: Set[IdealKInput],
    anchorSeq: int,
    backupTaken: bool,
    backupAnchor: int,
    stageLog: Set[StageObservation],
    blockedAdvOps: int,
    prevRevokedCount: int,
    prevSignedCount: int,
  }

  var fsig: FSigState

  // =========================================================================
  // Pure Guards & Per-Stage Refinement Predicates (`E6`: parse, verify, sign, journal)
  // =========================================================================

  pure def canImportClean(s: FSigState, l: LabelId, m: MaterialId, c: CurveId, allowPre: bool): bool =
    l.in(LABELS) and
    m.in(MATERIALS) and
    c.in(CURVES) and
    not(l.in(s.labelMap.keys())) and
    not(m.in(s.revokedSet)) and
    (not(m.in(s.keyMaterial)) or (s.curve.get(m) == c and s.policy.get(m).allowPrehashed == allowPre))

  pure def canSignClean(
    s: FSigState,
    l: LabelId,
    c: CurveId,
    mode: ModeId,
    hasCap: bool,
    d: DigestId,
    rIdx: int
  ): bool =
    l.in(s.labelMap.keys()) and
    c.in(CURVES) and
    mode.in(MODES) and
    d.in(DIGESTS) and
    rIdx.in(RETRIES) and
    (
      val m = s.labelMap.get(l)
      val ki: IdealKInput = { material: m, digest: d, retryIdx: rIdx }
      m.in(s.keyMaterial) and
      not(m.in(s.revokedSet)) and
      s.curve.get(m) == c and
      ((mode == "prehashed") implies (hasCap and s.policy.get(m).allowPrehashed)) and
      not(ki.in(s.usedNonces))
    )

  pure def canReloadClean(s: FSigState, l: LabelId, m: MaterialId, c: CurveId, allowPre: bool): bool =
    l.in(LABELS) and
    m.in(s.keyMaterial) and
    c.in(CURVES) and
    not(m.in(s.revokedSet)) and
    s.curve.get(m) == c and
    s.policy.get(m).allowPrehashed == allowPre

  // Stage 1 (`parse`): parsed request references an authentic imported material on its bound curve.
  pure def refineParseStage(obs: StageObservation, s: FSigState): bool =
    obs.stage == "parse" implies (
      obs.ok implies (
        obs.material.in(s.keyMaterial) and
        obs.curve == s.curve.get(obs.material) and
        obs.epoch >= 1 and obs.epoch <= s.epoch
      )
    )

  // Stage 2 (`verify`): self-verify checks the signature against the material's stored curve & epoch.
  pure def refineVerifyStage(obs: StageObservation, s: FSigState): bool =
    obs.stage == "verify" implies (
      obs.ok implies (
        obs.material.in(s.keyMaterial) and
        obs.curve == s.curve.get(obs.material) and
        obs.epoch >= 1 and obs.epoch <= s.epoch and
        s.stageLog.exists(p => p.stage == "parse" and p.signSeq == obs.signSeq and p.ok)
      )
    )

  // Stage 3 (`sign`): signing stage binds a unique `(material, digest, retryIdx)` nonce and
  // executes strictly before any revocation of that material.
  pure def refineSignStage(obs: StageObservation, s: FSigState): bool =
    obs.stage == "sign" implies (
      obs.ok implies (
        obs.material.in(s.keyMaterial) and
        obs.curve == s.curve.get(obs.material) and
        { material: obs.material, digest: obs.digest, retryIdx: obs.retryIdx }.in(s.usedNonces) and
        (obs.material.in(s.revokedSet) implies obs.signSeq < s.revokedAtSeq.get(obs.material))
      )
    )

  // Stage 4 (`journal`): durable commit stage persists every released signature in `signedSet`
  // only after parse, sign, and verify succeeded.
  pure def refineJournalStage(obs: StageObservation, s: FSigState): bool =
    obs.stage == "journal" implies (
      obs.ok implies (
        s.signedSet.exists(e =>
          e.signSeq == obs.signSeq and
          e.material == obs.material and
          e.curve == obs.curve and
          e.digest == obs.digest and
          e.retryIdx == obs.retryIdx
        ) and
        s.stageLog.exists(v => v.stage == "verify" and v.signSeq == obs.signSeq and v.ok)
      )
    )

  // =========================================================================
  // Initialization & Named Adversary Ports (`E3`)
  // =========================================================================

  action init = all {
    fsig' = {
      keyMaterial: Set("d1"),
      revokedSet: Set(),
      revokedAtSeq: Map(),
      epoch: 1,
      curve: Map("d1" -> "secp256k1"),
      policy: Map("d1" -> { allowPrehashed: true }),
      labelMap: Map("h1" -> "d1", "h2" -> "d1"),
      signedSet: Set(),
      usedNonces: Set(),
      anchorSeq: 1,
      backupTaken: false,
      backupAnchor: 0,
      stageLog: Set(),
      blockedAdvOps: 0,
      prevRevokedCount: 0,
      prevSignedCount: 0,
    },
  }

  // Adversary Port 1: Import key material under a label (rejects revoked material or curve/policy mismatch).
  action advImport(l: LabelId, m: MaterialId, c: CurveId, allowPre: bool): bool = all {
    l.in(LABELS),
    m.in(MATERIALS),
    c.in(CURVES),
    if (canImportClean(fsig, l, m, c, allowPre)) {
      val nextCurve = if (m.in(fsig.keyMaterial)) fsig.curve else fsig.curve.put(m, c)
      val nextPolicy = if (m.in(fsig.keyMaterial)) fsig.policy else fsig.policy.put(m, { allowPrehashed: allowPre })
      fsig' = {
        ...fsig,
        keyMaterial: fsig.keyMaterial.union(Set(m)),
        curve: nextCurve,
        policy: nextPolicy,
        labelMap: fsig.labelMap.put(l, m),
        anchorSeq: fsig.anchorSeq + 1,
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    } else {
      fsig' = {
        ...fsig,
        blockedAdvOps: fsig.blockedAdvOps + 1,
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    }
  }

  // Adversary Port 2: Revoke key held by label `l` (permanently revokes material & unloads all alias labels).
  action advRevoke(l: LabelId): bool = all {
    l.in(fsig.labelMap.keys()),
    val m = fsig.labelMap.get(l)
    val revSeq = fsig.anchorSeq + 1
    val nextLabels = fsig.labelMap.keys()
      .filter(k => fsig.labelMap.get(k) != m)
      .mapBy(k => fsig.labelMap.get(k))
    fsig' = {
      ...fsig,
      revokedSet: fsig.revokedSet.union(Set(m)),
      revokedAtSeq: if (m.in(fsig.revokedAtSeq.keys())) fsig.revokedAtSeq else fsig.revokedAtSeq.put(m, revSeq),
      labelMap: nextLabels,
      anchorSeq: revSeq,
      prevRevokedCount: fsig.revokedSet.size(),
      prevSignedCount: fsig.signedSet.size(),
    }
  }

  // Adversary Port 3: Request signing on `(label, curve, mode, hasCap, digest, retryIdx)`.
  // Admitted queries emit coupled `(parse, sign, verify, journal)` stage observations and record into `signedSet`;
  // adversarial queries (revoked key, wrong curve, missing capability, duplicate nonce) fail closed.
  action advSign(
    l: LabelId,
    c: CurveId,
    mode: ModeId,
    hasCap: bool,
    d: DigestId,
    rIdx: int
  ): bool = all {
    l.in(LABELS),
    c.in(CURVES),
    mode.in(MODES),
    d.in(DIGESTS),
    rIdx.in(RETRIES),
    if (canSignClean(fsig, l, c, mode, hasCap, d, rIdx)) {
      val m = fsig.labelMap.get(l)
      val seq = fsig.anchorSeq + 1
      val ki: IdealKInput = { material: m, digest: d, retryIdx: rIdx }
      val entry: SignedEntry = {
        signSeq: seq,
        material: m,
        curve: c,
        epoch: fsig.epoch,
        digest: d,
        retryIdx: rIdx,
        mode: mode,
        usedPrehashCap: hasCap,
      }
      val stageObs: Set[StageObservation] = STAGES.map(st => {
        stage: st,
        signSeq: seq,
        material: m,
        curve: c,
        epoch: fsig.epoch,
        digest: d,
        retryIdx: rIdx,
        ok: true,
      })
      fsig' = {
        ...fsig,
        signedSet: fsig.signedSet.union(Set(entry)),
        usedNonces: fsig.usedNonces.union(Set(ki)),
        anchorSeq: seq,
        stageLog: fsig.stageLog.union(stageObs),
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    } else {
      fsig' = {
        ...fsig,
        blockedAdvOps: fsig.blockedAdvOps + 1,
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    }
  }

  // Adversary Port 4: Restart and reload `(label, material, curve, allowPre)`.
  // Enforces non-revocation, bound curve equality, and policy equality.
  action advReload(l: LabelId, m: MaterialId, c: CurveId, allowPre: bool): bool = all {
    l.in(LABELS),
    m.in(MATERIALS),
    c.in(CURVES),
    if (canReloadClean(fsig, l, m, c, allowPre)) {
      fsig' = {
        ...fsig,
        labelMap: Map(l -> m),
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    } else {
      fsig' = {
        ...fsig,
        blockedAdvOps: fsig.blockedAdvOps + 1,
        prevRevokedCount: fsig.revokedSet.size(),
        prevSignedCount: fsig.signedSet.size(),
      }
    }
  }

  // Auxiliary Adversary Action: capture a backup snapshot anchor.
  action advTakeBackup = all {
    not(fsig.backupTaken) or fsig.backupAnchor < fsig.anchorSeq,
    fsig' = {
      ...fsig,
      backupTaken: true,
      backupAnchor: fsig.anchorSeq,
      prevRevokedCount: fsig.revokedSet.size(),
      prevSignedCount: fsig.signedSet.size(),
    },
  }

  // Adversary Port 5: Attempt journal rollback to captured backup anchor.
  // Ideal `F_SIG` ALWAYS rejects stale backups (`backupAnchor < anchorSeq`), preserving monotonicity.
  action advRollback = all {
    fsig.backupTaken,
    fsig.backupAnchor < fsig.anchorSeq,
    fsig' = {
      ...fsig,
      blockedAdvOps: fsig.blockedAdvOps + 1,
      prevRevokedCount: fsig.revokedSet.size(),
      prevSignedCount: fsig.signedSet.size(),
    },
  }

  // Auxiliary Adversary Action: advance key-generation epoch (`1 -> 2`).
  action advRotateEpoch = all {
    fsig.epoch < MAX_EPOCH,
    fsig' = {
      ...fsig,
      epoch: fsig.epoch + 1,
      anchorSeq: fsig.anchorSeq + 1,
      prevRevokedCount: fsig.revokedSet.size(),
      prevSignedCount: fsig.signedSet.size(),
    },
  }

  action step = any {
    {
      nondet l = LABELS.oneOf()
      nondet m = MATERIALS.oneOf()
      nondet c = CURVES.oneOf()
      nondet allowPre = Set(true, false).oneOf()
      advImport(l, m, c, allowPre)
    },
    {
      nondet l = LABELS.oneOf()
      advRevoke(l)
    },
    {
      nondet l = LABELS.oneOf()
      nondet c = CURVES.oneOf()
      nondet mode = MODES.oneOf()
      nondet hasCap = Set(true, false).oneOf()
      nondet d = DIGESTS.oneOf()
      nondet rIdx = RETRIES.oneOf()
      advSign(l, c, mode, hasCap, d, rIdx)
    },
    {
      nondet l = LABELS.oneOf()
      nondet m = MATERIALS.oneOf()
      nondet c = CURVES.oneOf()
      nondet allowPre = Set(true, false).oneOf()
      advReload(l, m, c, allowPre)
    },
    advTakeBackup,
    advRollback,
    advRotateEpoch,
  }

  // =========================================================================
  // Ideal Functionality Invariants (`E3`) & Per-Stage Refinement (`E6`)
  // =========================================================================

  // 1. Revoked material is never loaded under any label and never signs after revocation.
  val invIdealRevocationMonotonic: bool =
    fsig.labelMap.keys().forall(l => not(fsig.labelMap.get(l).in(fsig.revokedSet))) and
    fsig.signedSet.forall(e =>
      e.material.in(fsig.revokedSet) implies (e.signSeq < fsig.revokedAtSeq.get(e.material))
    )

  // 2. Each physical key material is strictly bound to one curve across all signatures.
  val invIdealSingleCurveBinding: bool =
    fsig.signedSet.forall(e =>
      e.material.in(fsig.keyMaterial) and e.curve == fsig.curve.get(e.material)
    ) and
    fsig.signedSet.forall(a =>
      fsig.signedSet.forall(b =>
        (a.material == b.material) implies (a.curve == b.curve)
      )
    )

  // 3. One ideal signature per `(material, digest, retryIdx)` nonce identity.
  val invIdealOneNoncePerKInput: bool =
    fsig.signedSet.forall(a =>
      fsig.signedSet.forall(b =>
        (a.material == b.material and a.digest == b.digest and a.retryIdx == b.retryIdx) implies (a == b)
      )
    )

  // 4. Prehashed signatures require both capability and key policy authorization.
  val invIdealPrehashedPolicyGated: bool =
    fsig.signedSet.forall(e =>
      (e.mode == "prehashed") implies (e.usedPrehashCap and fsig.policy.get(e.material).allowPrehashed)
    )

  // 5. External anchor, revocation set, and signed set never regress under rollback.
  val invIdealNoRollbackRegression: bool =
    fsig.anchorSeq >= fsig.backupAnchor and
    fsig.revokedSet.size() >= fsig.prevRevokedCount and
    fsig.signedSet.size() >= fsig.prevSignedCount

  // 6-9. Per-stage refinement invariants (`E6`: parse, verify, sign, journal).
  val invIdealParseRefinement: bool =
    fsig.stageLog.forall(obs => refineParseStage(obs, fsig))

  val invIdealVerifyRefinement: bool =
    fsig.stageLog.forall(obs => refineVerifyStage(obs, fsig))

  val invIdealSignRefinement: bool =
    fsig.stageLog.forall(obs => refineSignStage(obs, fsig))

  val invIdealJournalRefinement: bool =
    fsig.stageLog.forall(obs => refineJournalStage(obs, fsig))

  // 10. Sequential stage composition: every ideal signature passed parse -> sign -> verify -> journal.
  val invIdealStageComposition: bool =
    fsig.signedSet.forall(e =>
      STAGES.forall(st =>
        fsig.stageLog.exists(obs =>
          obs.stage == st and
          obs.signSeq == e.signSeq and
          obs.material == e.material and
          obs.curve == e.curve and
          obs.digest == e.digest and
          obs.retryIdx == e.retryIdx and
          obs.ok
        )
      )
    )

  val invIdealAll: bool =
    invIdealRevocationMonotonic and
    invIdealSingleCurveBinding and
    invIdealOneNoncePerKInput and
    invIdealPrehashedPolicyGated and
    invIdealNoRollbackRegression and
    invIdealParseRefinement and
    invIdealVerifyRefinement and
    invIdealSignRefinement and
    invIdealJournalRefinement and
    invIdealStageComposition

  // Reachability witnesses (+ negated helpers)
  val witnessIdealSignAndAdversaryBlocked: bool =
    fsig.signedSet.size() >= 2 and
    fsig.revokedSet.size() >= 1 and
    fsig.blockedAdvOps >= 1

  val negWitnessIdealSignAndAdversaryBlocked: bool = not(witnessIdealSignAndAdversaryBlocked)

  // Deterministic scenario tests covering all 5 adversary ports & per-stage refinement
  run idealAdversaryPortsAndCompositionTest = {
    init
      .then(advTakeBackup)
      .then(advImport("h3", "d2", "p256", false))
      .then(advSign("h1", "secp256k1", "transcript", false, "z1", 0))
      // Duplicate nonce attempt via alias h2 is blocked
      .then(advSign("h2", "secp256k1", "transcript", false, "z1", 0))
      // Cross-curve attempt on d2 is blocked
      .then(advSign("h3", "secp256k1", "transcript", false, "z1", 0))
      // Valid sign on d2/p256 succeeds
      .then(advSign("h3", "p256", "transcript", false, "z1", 0))
      // Revoke d1 via h1 (unloads both h1 and h2), then attempt re-import, reload, rollback
      .then(advRevoke("h1"))
      .then(advImport("h1", "d1", "secp256k1", true))
      .then(advReload("h1", "d1", "secp256k1", true))
      .then(advRollback)
      // Reloading d2 with wrong curve is blocked; reloading with authentic curve/policy succeeds
      .then(advReload("h3", "d2", "secp256k1", false))
      .then(advReload("h3", "d2", "p256", false))
      .expect(
        invIdealAll and
        witnessIdealSignAndAdversaryBlocked and
        fsig.signedSet.size() == 2 and
        fsig.blockedAdvOps == 6
      )
  }
}
