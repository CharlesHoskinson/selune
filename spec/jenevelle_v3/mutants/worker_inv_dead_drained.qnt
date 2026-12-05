module worker_inv_dead_drained {
  // Outstanding requests share one worker and one admission limit.
  // A replacement changes epoch. Eventual progress requires fair delivery or deadline events.
  pure val defect = 2
  type Pool = {
    outstanding: int, streak: int, available: bool, epoch: int,
    lastPublishedEpoch: int, validPublished: bool
  }
  var s: Pool
  action init = s' = {
    outstanding: 0, streak: 0, available: true, epoch: 0,
    lastPublishedEpoch: -1, validPublished: false
  }
  action post = all {
    s.available,
    s.outstanding < (if (defect == 1) 5 else 4),
    s' = s.with("outstanding", s.outstanding + 1)
  }
  action validReply = all {
    s.available,
    s.outstanding > 0,
    s' = s.with("outstanding", s.outstanding - 1).with("streak", 0)
      .with("lastPublishedEpoch", s.epoch)
      .with("validPublished", true)
  }
  action timeout = all {
    s.available,
    s.outstanding > 0,
    val dead = s.streak + 1 >= 3
    s' = s.with("streak", s.streak + 1).with("available", not(dead))
      .with("outstanding", if (dead and defect != 2) 0 else s.outstanding - 1)
  }
  action replaceWorld = all {
    s.epoch == 0,
    s' = s.with("epoch", 1).with("outstanding", 0)
      .with("streak", 0).with("available", true)
      .with("lastPublishedEpoch", -1)
  }
  // Real epoch comparison: an obsolete reply carries replyEpoch = 0 after
  // replaceWorld advanced s.epoch to 1. Safe mode checks replyEpoch == s.epoch;
  // mutant defect == 3 omits the epoch check and publishes replyEpoch = 0.
  action oldReply = all {
    s.epoch == 1,
    val replyEpoch = 0
    val admit = if (defect == 3) true else (replyEpoch == s.epoch)
    s' = if (admit) s.with("lastPublishedEpoch", replyEpoch) else s
  }
  action step = any { post, validReply, timeout, replaceWorld, oldReply }
  val inv_cap = s.outstanding >= 0 and s.outstanding <= 4
  val inv_dead_drained = s.available or s.outstanding == 0
  val inv_epoch = (s.lastPublishedEpoch == -1) or (s.lastPublishedEpoch == s.epoch)
  val inv_all = and { inv_cap, inv_dead_drained, inv_epoch }
  val wit_timeout = not(s.available) and s.streak == 3

  // This conditional temporal goal is separate from the simulated safety checks.
  temporal silentWorkerBecomesUnavailable = and {
    timeout.weakFair(Set(s)),
    always(not(s.validPublished)),
    always(s.epoch == 0),
    eventually(always(not(s.available) or s.outstanding > 0)),
  }.implies(eventually(not(s.available)))
}
