module opfs_inv_commit_owner {
  // One canonical region shared by two writer handles. Deadlines drive events.
  // This finite model checks safety, with no assumption that browser close returns.
  pure val defect = 1
  type Region = {
    phase: int, locked: bool, waiter: bool, expired: bool,
    expiredAdmitted: bool, acknowledged: bool, verified: bool
  }
  var s: Region
  action init = s' = {
    phase: 0, locked: false, waiter: false, expired: false,
    expiredAdmitted: false, acknowledged: false, verified: false
  }
  action start = all {
    s.phase == 0,
    s' = s.with("phase", 1).with("locked", true)
  }
  action queue = all {
    s.locked,
    not(s.waiter),
    not(s.expired),
    s' = s.with("waiter", true)
  }
  action timeoutWaiter = all {
    s.waiter,
    s' = s.with("expired", true).with("waiter", defect == 2)
  }
  action admitWaiter = all {
    s.waiter,
    not(s.locked),
    s' = s.with("waiter", false).with("phase", 1).with("locked", true)
      .with("expiredAdmitted", s.expired)
  }
  action precommitAbort = all {
    s.phase == 1,
    s' = s.with("phase", 0).with("locked", false)
  }
  action enterCommit = all {
    s.phase == 1,
    s' = s.with("phase", 2)
  }
  action callerTimeout = all {
    s.phase == 2,
    s' = s.with("locked", defect != 1)
  }
  action closeSettles = all {
    s.phase == 2,
    s' = s.with("phase", 3)
  }
  action verifyReadback(ok: bool): bool = all {
    s.phase == 3,
    s' = s.with("phase", 0).with("locked", false)
      .with("acknowledged", ok or defect == 3).with("verified", ok)
  }
  action step = any {
    start, queue, timeoutWaiter, admitWaiter, precommitAbort,
    enterCommit, callerTimeout, closeSettles, verifyReadback(true), verifyReadback(false)
  }
  val inv_commit_owner = (s.phase != 2 and s.phase != 3) or s.locked
  val inv_waiter = not(s.expiredAdmitted)
  val inv_readback = not(s.acknowledged) or s.verified
  val inv_all = and { inv_commit_owner, inv_waiter, inv_readback }
  val wit_close = s.acknowledged and s.verified
}
