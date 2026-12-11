module render_inv_preallocated {
  // One owned resource slot and the warmed submission window.
  // The browser acceptance case measures allocation counters and real GL operations.
  pure val defect = 2
  type Frame = {
    live: bool, generation: int, activeHandles: int, warm: bool,
    lastSubmittedGen: int, allocs: int, frames: int
  }
  var s: Frame
  action init = s' = {
    live: true, generation: 0, activeHandles: 1, warm: false,
    lastSubmittedGen: -1, allocs: 0, frames: 0
  }
  action warm = all {
    s.live,
    s' = s.with("warm", true).with("allocs", 0)
  }
  // Real cumulative allocation counter: warmed path reuses preallocated arena
  // (0 new allocs); defect == 2 allocates a fresh staging buffer on each submit.
  action submit = all {
    s.live, s.warm, s.activeHandles > 0, s.frames < 3,
    val frameAlloc = if (defect == 2) 1 else 0
    s' = s.with("allocs", s.allocs + frameAlloc)
      .with("lastSubmittedGen", s.generation)
      .with("frames", s.frames + 1)
  }
  // Real handle-count disposal: context loss releases active handles to 0;
  // defect == 3 leaks the prior active handle across context loss.
  action lose = all {
    s.live,
    val nextHandles = if (defect == 3) s.activeHandles else 0
    s' = s.with("live", false).with("activeHandles", nextHandles).with("warm", false)
  }
  action restore = all {
    not(s.live),
    s.generation == 0,
    s' = s.with("live", true).with("activeHandles", 1)
      .with("generation", 1).with("lastSubmittedGen", -1)
  }
  // Real generation comparison: a stale handle carries handleGen = 0 after
  // restore bumped s.generation to 1. Safe mode checks handleGen == s.generation;
  // defect == 1 omits the generation check and submits handleGen = 0.
  action priorSubmit = all {
    s.live, s.generation == 1,
    val handleGen = 0
    val admit = if (defect == 1) true else (handleGen == s.generation)
    s' = if (admit) s.with("lastSubmittedGen", handleGen) else s
  }
  action step = any { warm, submit, lose, restore, priorSubmit }
  val inv_handle = (s.lastSubmittedGen == -1) or (s.lastSubmittedGen == s.generation)
  val inv_preallocated = not(s.warm) or s.allocs == 0
  val inv_disposed = s.live or s.activeHandles == 0
  val inv_all = and { inv_handle, inv_preallocated, inv_disposed }
  val wit_submit = s.generation == 1 and s.frames > 0
}
