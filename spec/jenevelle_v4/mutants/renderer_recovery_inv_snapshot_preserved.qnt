// Jenevelle v4 RendererRecoveryModel (SWB4-026).
// Covers: preservation of accepted playback snapshot across GPU context loss
// and monotonic invalidation of prior renderer generations on restore.
// Out of scope: browser DOM focus styling and GPU texture re-upload timing.
module renderer_recovery {
  pure val defect = 1

  type RecoveryState = {
    live: bool,
    generation: int,
    acceptedRev: int,
    acceptedClip: int,
    acceptedFrame: int,
    snapshotRev: int,
    snapshotClip: int,
    snapshotFrame: int,
    oldGenInvalidated: bool,
    restoredCount: int
  }

  var s: RecoveryState

  action init = s' = {
    live: true,
    generation: 0,
    acceptedRev: 1,
    acceptedClip: 0,
    acceptedFrame: 0,
    snapshotRev: 1,
    snapshotClip: 0,
    snapshotFrame: 0,
    oldGenInvalidated: true,
    restoredCount: 0
  }

  action advancePlayback = all {
    s.live,
    s.acceptedFrame < 4,
    val nextFrame = s.acceptedFrame + 1
    s' = s.with("acceptedFrame", nextFrame).with("snapshotFrame", nextFrame)
  }

  action switchClip = all {
    s.live,
    s.acceptedClip < 2,
    val nextClip = s.acceptedClip + 1
    val nextRev = s.acceptedRev + 1
    s' = s.with("acceptedClip", nextClip)
          .with("acceptedRev", nextRev)
          .with("snapshotClip", nextClip)
          .with("snapshotRev", nextRev)
  }

  // Context loss must keep snapshot intact; defect == 1 clears snapshotFrame to 0.
  action loseContext = all {
    s.live,
    val nextSnapFrame = if (defect == 1) 0 else s.snapshotFrame
    s' = s.with("live", false).with("snapshotFrame", nextSnapFrame)
  }

  // Restore must advance generation and invalidate old handles; defect == 2 reuses generation.
  action restoreContext = all {
    not(s.live),
    s.restoredCount < 3,
    val nextGen = if (defect == 2) s.generation else s.generation + 1
    s' = s.with("live", true)
          .with("generation", nextGen)
          .with("oldGenInvalidated", defect != 2)
          .with("restoredCount", s.restoredCount + 1)
  }

  action idle = s' = s

  action step = any {
    advancePlayback,
    switchClip,
    loseContext,
    restoreContext,
    idle
  }

  val inv_snapshot_preserved =
    s.snapshotRev == s.acceptedRev and
    s.snapshotClip == s.acceptedClip and
    s.snapshotFrame == s.acceptedFrame
  val inv_generation_invalidated =
    (s.restoredCount > 0) implies (s.generation >= s.restoredCount and s.oldGenInvalidated)
  val inv_all = and { inv_snapshot_preserved, inv_generation_invalidated }
  val wit_recovered_snapshot =
    s.live and s.restoredCount >= 1 and s.acceptedFrame >= 1 and s.snapshotFrame == s.acceptedFrame and s.generation >= 1
  val not_wit_recovered_snapshot = not(wit_recovered_snapshot)
}
