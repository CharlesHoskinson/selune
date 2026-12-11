// Jenevelle v4 ReviewIdentityModel (SWB4-123).
// Covers: binding motion review evidence strictly to the current 5-tuple identity:
// scene revision, artifact digest id, clip identity, rational sample clock key,
// and review criteria version.
// Out of scope: visual contact-sheet rasterization and metric threshold math.
module review_identity {
  pure val defect = 1

  type ReviewStore = {
    curSceneRev: int,
    curArtifactId: int,
    curClipId: int,
    curClockKey: int,
    curCriteriaVer: int,
    attachedCount: int,
    attachedSceneRev: int,
    attachedArtifactId: int,
    attachedClipId: int,
    attachedClockKey: int,
    attachedCriteriaVer: int
  }

  var s: ReviewStore

  action init = s' = {
    curSceneRev: 0,
    curArtifactId: 1,
    curClipId: 0,
    curClockKey: 24,
    curCriteriaVer: 1,
    attachedCount: 0,
    attachedSceneRev: -1,
    attachedArtifactId: -1,
    attachedClipId: -1,
    attachedClockKey: -1,
    attachedCriteriaVer: -1
  }

  action attachMatchingEvidence = all {
    s.attachedCount < 4,
    s' = s.with("attachedCount", s.attachedCount + 1)
          .with("attachedSceneRev", s.curSceneRev)
          .with("attachedArtifactId", s.curArtifactId)
          .with("attachedClipId", s.curClipId)
          .with("attachedClockKey", s.curClockKey)
          .with("attachedCriteriaVer", s.curCriteriaVer)
  }

  action advanceSceneRev = all {
    s.curSceneRev < 3,
    s' = s.with("curSceneRev", s.curSceneRev + 1)
          .with("curArtifactId", s.curArtifactId + 1)
          .with("attachedCount", 0)
          .with("attachedSceneRev", -1)
          .with("attachedArtifactId", -1)
          .with("attachedClipId", -1)
          .with("attachedClockKey", -1)
          .with("attachedCriteriaVer", -1)
  }

  action switchClip = all {
    s.curClipId < 2,
    s' = s.with("curClipId", s.curClipId + 1)
          .with("curCriteriaVer", s.curCriteriaVer + 1)
          .with("attachedCount", 0)
          .with("attachedSceneRev", -1)
          .with("attachedArtifactId", -1)
          .with("attachedClipId", -1)
          .with("attachedClockKey", -1)
          .with("attachedCriteriaVer", -1)
  }

  // Stale receipt from prior scene revision 0 / artifact 1 after curSceneRev advanced.
  action offerStaleSceneEvidence = all {
    s.curSceneRev > 0,
    val evScene = 0
    val evArtifact = 1
    val admit = if (defect == 1) true else (evScene == s.curSceneRev and evArtifact == s.curArtifactId)
    s' = if (admit)
      s.with("attachedCount", s.attachedCount + 1)
       .with("attachedSceneRev", evScene)
       .with("attachedArtifactId", evArtifact)
       .with("attachedClipId", s.curClipId)
       .with("attachedClockKey", s.curClockKey)
       .with("attachedCriteriaVer", s.curCriteriaVer)
    else s
  }

  // Evidence for wrong clip identity 0 / criteria 1 after curClipId changed.
  action offerWrongClipEvidence = all {
    s.curClipId > 0,
    val evClip = 0
    val evCriteria = 1
    val admit = if (defect == 2) true else (evClip == s.curClipId and evCriteria == s.curCriteriaVer)
    s' = if (admit)
      s.with("attachedCount", s.attachedCount + 1)
       .with("attachedSceneRev", s.curSceneRev)
       .with("attachedArtifactId", s.curArtifactId)
       .with("attachedClipId", evClip)
       .with("attachedClockKey", s.curClockKey)
       .with("attachedCriteriaVer", evCriteria)
    else s
  }

  action idle = s' = s

  action step = any {
    attachMatchingEvidence,
    advanceSceneRev,
    switchClip,
    offerStaleSceneEvidence,
    offerWrongClipEvidence,
    idle
  }

  val inv_scene_identity_match =
    (s.attachedCount == 0) or
    (s.attachedSceneRev == s.curSceneRev and s.attachedArtifactId == s.curArtifactId)
  val inv_clip_identity_match =
    (s.attachedCount == 0) or
    (s.attachedClipId == s.curClipId and s.attachedClockKey == s.curClockKey and s.attachedCriteriaVer == s.curCriteriaVer)
  val inv_all = and { inv_scene_identity_match, inv_clip_identity_match }
  val wit_current_evidence_attached =
    s.curSceneRev >= 1 and s.curClipId >= 1 and s.attachedCount >= 1 and
    s.attachedSceneRev == s.curSceneRev and s.attachedArtifactId == s.curArtifactId and
    s.attachedClipId == s.curClipId and s.attachedCriteriaVer == s.curCriteriaVer
  val not_wit_current_evidence_attached = not(wit_current_evidence_attached)
}
