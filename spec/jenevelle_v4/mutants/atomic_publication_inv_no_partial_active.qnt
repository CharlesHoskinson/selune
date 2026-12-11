// Jenevelle v4 AtomicPublicationModel (SWB4-242, SWB4-246).
// Covers: verified-bytes readback before atomic compare-and-swap revision advance,
// single-step monotonic progression, and zero partial/unverified active visibility.
// Out of scope: IndexedDB transaction scheduling and browser OPFS handle locking.
module atomic_publication {
  pure val defect = 1

  type PubStore = {
    activeRev: int,
    activeBytesVerified: bool,
    stagedRev: int,
    stagedBytesVerified: bool,
    lastStepDelta: int,
    casCompetingRejected: bool
  }

  var s: PubStore

  action init = s' = {
    activeRev: 0,
    activeBytesVerified: true,
    stagedRev: 0,
    stagedBytesVerified: false,
    lastStepDelta: 0,
    casCompetingRejected: false
  }

  action stageNext = all {
    s.activeRev < 4,
    s.stagedRev <= s.activeRev,
    s' = s.with("stagedRev", s.activeRev + 1).with("stagedBytesVerified", false)
  }

  action verifyReadback = all {
    s.stagedRev == s.activeRev + 1,
    not(s.stagedBytesVerified),
    s' = s.with("stagedBytesVerified", true)
  }

  action commitCas = all {
    s.stagedRev == s.activeRev + 1,
    s.stagedBytesVerified,
    s' = s.with("activeRev", s.stagedRev)
          .with("activeBytesVerified", true)
          .with("lastStepDelta", s.stagedRev - s.activeRev)
          .with("stagedBytesVerified", false)
  }

  // Process interruption between staging and readback verification must leave activeRev intact.
  action interruptBeforeVerify = all {
    s.stagedRev == s.activeRev + 1,
    not(s.stagedBytesVerified),
    val exposePartial = if (defect == 1) true else false
    s' = if (exposePartial)
      s.with("activeRev", s.stagedRev)
       .with("activeBytesVerified", false)
       .with("lastStepDelta", s.stagedRev - s.activeRev)
    else s
  }

  // Competing/skipping publish attempting to jump 2 revisions without matching prior base.
  action competingCasAttempt = all {
    s.activeRev < 3,
    val expectedBase = s.activeRev + 1
    val candidateRev = s.activeRev + 2
    val casOk = if (defect == 2) true else (expectedBase == s.activeRev and candidateRev == s.activeRev + 1)
    s' = if (casOk)
      s.with("activeRev", candidateRev).with("lastStepDelta", candidateRev - s.activeRev)
    else
      s.with("casCompetingRejected", true)
  }

  action idle = s' = s

  action step = any {
    stageNext,
    verifyReadback,
    commitCas,
    interruptBeforeVerify,
    competingCasAttempt,
    idle
  }

  val inv_no_partial_active = s.activeBytesVerified
  val inv_single_step_advance =
    (s.lastStepDelta == 0 or s.lastStepDelta == 1) and
    s.activeRev >= 0 and s.activeRev <= 4
  val inv_all = and { inv_no_partial_active, inv_single_step_advance }
  val wit_atomic_advance_and_cas_reject =
    s.activeRev >= 2 and s.casCompetingRejected and s.activeBytesVerified
  val not_wit_atomic_advance_and_cas_reject = not(wit_atomic_advance_and_cas_reject)
}
