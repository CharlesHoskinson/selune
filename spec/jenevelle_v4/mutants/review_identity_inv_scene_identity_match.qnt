// Jenevelle v4 ReviewIdentityModel (SWB4-123).
// Covers: binding motion review evidence strictly to the current scene revision,
// clip identity, and rational sample clock key.
// Out of scope: visual contact-sheet rasterization and metric threshold math.
module review_identity {
  pure val defect = 1

  type ReviewStore = {
    curSceneRev: int,
    curClipId: int,
    curClockKey: int,
    attachedCount: int,
    attachedSceneRev: int,
    attachedClipId: int,
    attachedClockKey: int
  }

  var s: ReviewStore

  action init = s' = {
    curSceneRev: 0,
    curClipId: 0,
    curClockKey: 24,
    attachedCount: 0,
    attachedSceneRev: -1,
    attachedClipId: -1,
    attachedClockKey: -1
  }

  action attachMatchingEvidence = all {
    s.attachedCount < 4,
    s' = s.with("attachedCount", s.attachedCount + 1)
          .with("attachedSceneRev", s.curSceneRev)
          .with("attachedClipId", s.curClipId)
          .with("attachedClockKey", s.curClockKey)
  }

  action advanceSceneRev = all {
    s.curSceneRev < 3,
    s' = s.with("curSceneRev", s.curSceneRev + 1)
          .with("attachedCount", 0)
          .with("attachedSceneRev", -1)
          .with("attachedClipId", -1)
          .with("attachedClockKey", -1)
  }

  action switchClip = all {
    s.curClipId < 2,
    s' = s.with("curClipId", s.curClipId + 1)
          .with("attachedCount", 0)
          .with("attachedSceneRev", -1)
          .with("attachedClipId", -1)
          .with("attachedClockKey", -1)
  }

  // Stale receipt from prior scene revision 0 after curSceneRev advanced.
  action offerStaleSceneEvidence = all {
    s.curSceneRev > 0,
    val evScene = 0
    val admit = if (defect == 1) true else (evScene == s.curSceneRev)
    s' = if (admit)
      s.with("attachedCount", s.attachedCount + 1)
       .with("attachedSceneRev", evScene)
       .with("attachedClipId", s.curClipId)
       .with("attachedClockKey", s.curClockKey)
    else s
  }

  // Evidence for wrong clip identity 0 after curClipId changed.
  action offerWrongClipEvidence = all {
    s.curClipId > 0,
    val evClip = 0
    val admit = if (defect == 2) true else (evClip == s.curClipId)
    s' = if (admit)
      s.with("attachedCount", s.attachedCount + 1)
       .with("attachedSceneRev", s.curSceneRev)
       .with("attachedClipId", evClip)
       .with("attachedClockKey", s.curClockKey)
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

  val inv_scene_identity_match = (s.attachedCount == 0) or (s.attachedSceneRev == s.curSceneRev)
  val inv_clip_identity_match =
    (s.attachedCount == 0) or
    (s.attachedClipId == s.curClipId and s.attachedClockKey == s.curClockKey)
  val inv_all = and { inv_scene_identity_match, inv_clip_identity_match }
  val wit_current_evidence_attached =
    s.curSceneRev >= 1 and s.curClipId >= 1 and s.attachedCount >= 1 and
    s.attachedSceneRev == s.curSceneRev and s.attachedClipId == s.curClipId
  val not_wit_current_evidence_attached = not(wit_current_evidence_attached)
}
