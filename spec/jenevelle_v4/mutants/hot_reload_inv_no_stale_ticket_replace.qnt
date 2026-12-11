// Jenevelle v4 HotReloadModel (SWB4-243).
// Covers: asset ticket admission and digest verification at activation boundary so
// completions from earlier tickets cannot replace the active scene.
// Out of scope: file watcher notifications and WebGL/WebGPU asset upload.
module hot_reload {
  pure val defect = 1

  type ReloadGate = {
    currentTicket: int,
    activeTicket: int,
    activeDigest: int,
    pendingTicket: int,
    pendingDigest: int,
    pendingVerified: bool,
    activeVerified: bool,
    staleReplaced: bool
  }

  var s: ReloadGate

  action init = s' = {
    currentTicket: 1,
    activeTicket: 1,
    activeDigest: 1,
    pendingTicket: 1,
    pendingDigest: 1,
    pendingVerified: true,
    activeVerified: true,
    staleReplaced: false
  }

  action offerReload = all {
    s.currentTicket < 4,
    val nextT = s.currentTicket + 1
    s' = s.with("currentTicket", nextT)
          .with("pendingTicket", nextT)
          .with("pendingDigest", nextT)
          .with("pendingVerified", false)
  }

  action verifyPending = all {
    s.pendingTicket == s.currentTicket,
    not(s.pendingVerified),
    s' = s.with("pendingVerified", true)
  }

  action activateCurrent = all {
    s.pendingTicket == s.currentTicket,
    s.pendingVerified,
    s' = s.with("activeTicket", s.pendingTicket)
          .with("activeDigest", s.pendingDigest)
          .with("activeVerified", true)
  }

  // Delayed decode completion from an earlier asset ticket after newer activation.
  action deliverStaleCompletion = all {
    s.activeTicket >= 2,
    val oldTicket = s.activeTicket - 1
    val admit = if (defect == 1) true else (oldTicket == s.currentTicket and oldTicket >= s.activeTicket)
    s' = if (admit)
      s.with("activeTicket", oldTicket)
       .with("activeDigest", oldTicket)
       .with("staleReplaced", true)
    else s
  }

  // Attempt to activate current ticket before payload digest verification passes.
  action activateUnverifiedAttempt = all {
    s.pendingTicket == s.currentTicket,
    not(s.pendingVerified),
    val admit = if (defect == 2) true else s.pendingVerified
    s' = if (admit)
      s.with("activeTicket", s.pendingTicket)
       .with("activeDigest", s.pendingDigest)
       .with("activeVerified", false)
    else s
  }

  action idle = s' = s

  action step = any {
    offerReload,
    verifyPending,
    activateCurrent,
    deliverStaleCompletion,
    activateUnverifiedAttempt,
    idle
  }

  val inv_no_stale_ticket_replace = not(s.staleReplaced) and s.activeTicket <= s.currentTicket
  val inv_active_digest_verified = s.activeVerified
  val inv_all = and { inv_no_stale_ticket_replace, inv_active_digest_verified }
  val wit_hot_reload_activated =
    s.activeTicket >= 2 and s.activeTicket == s.currentTicket and s.activeVerified and not(s.staleReplaced)
  val not_wit_hot_reload_activated = not(wit_hot_reload_activated)
}
