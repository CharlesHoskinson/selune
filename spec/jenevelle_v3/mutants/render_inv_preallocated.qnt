module render_inv_preallocated {
  // One owned resource slot and the warmed submission window.
  // The browser acceptance case measures allocation counters and real GL operations.
  pure val defect = 2
  type Frame = {
    live: bool, generation: int, bound: bool, warm: bool,
    staleAccepted: bool, allocs: int, frames: int
  }
  var s: Frame
  action init = s' = {
    live: true, generation: 0, bound: true, warm: false,
    staleAccepted: false, allocs: 0, frames: 0
  }
  action warm = all {
    s.live,
    s' = s.with("warm", true).with("allocs", 0)
  }
  action submit = all {
    s.live, s.warm, s.bound, s.frames < 3,
    s' = s.with("allocs", if (defect == 2) 1 else 0).with("frames", s.frames + 1)
  }
  action lose = all {
    s.live,
    s' = s.with("live", false).with("bound", defect == 3).with("warm", false)
  }
  action restore = all {
    not(s.live),
    s.generation == 0,
    s' = s.with("live", true).with("bound", true).with("generation", 1)
  }
  action priorSubmit = all {
    s.live, s.generation == 1,
    s' = s.with("staleAccepted", defect == 1)
  }
  action step = any { warm, submit, lose, restore, priorSubmit }
  val inv_handle = not(s.staleAccepted)
  val inv_preallocated = not(s.warm) or s.allocs == 0
  val inv_disposed = s.live or not(s.bound)
  val inv_all = and { inv_handle, inv_preallocated, inv_disposed }
  val wit_submit = s.generation == 1 and s.frames > 0
}
