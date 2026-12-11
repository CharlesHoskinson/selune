// Jenevelle v4 JobSettlementModel (SWB4-204, SWB4-206).
// Covers: Blender headless authoring job cancellation epoch, retry attempt
// supersession, and single terminal settlement discipline.
// Out of scope: Blender bpy operator execution and filesystem cleanup.
module job_settlement {
  pure val defect = 3

  type Job = {
    cancelEpoch: int,
    curAttempt: int,
    running: bool,
    settled: bool,
    settledEpoch: int,
    settledAttempt: int,
    doubleSettled: bool
  }

  var s: Job

  action init = s' = {
    cancelEpoch: 0,
    curAttempt: 1,
    running: false,
    settled: false,
    settledEpoch: -1,
    settledAttempt: -1,
    doubleSettled: false
  }

  action startJob = all {
    not(s.running),
    not(s.settled),
    s' = s.with("running", true)
  }

  action cancelJob = all {
    s.cancelEpoch < 2,
    s' = s.with("cancelEpoch", s.cancelEpoch + 1)
          .with("running", false)
          .with("settled", false)
          .with("settledEpoch", -1)
          .with("settledAttempt", -1)
  }

  action retryJob = all {
    s.curAttempt < 3,
    s' = s.with("curAttempt", s.curAttempt + 1)
          .with("running", true)
          .with("settled", false)
          .with("settledEpoch", -1)
          .with("settledAttempt", -1)
  }

  action settleCurrent = all {
    s.running,
    not(s.settled),
    s' = s.with("running", false)
          .with("settled", true)
          .with("settledEpoch", s.cancelEpoch)
          .with("settledAttempt", s.curAttempt)
  }

  // Late result from cancelled epoch 0 after cancelEpoch advanced.
  action lateCancelledResult = all {
    s.cancelEpoch > 0,
    not(s.settled),
    val resEpoch = 0
    val admit = if (defect == 1) true else (resEpoch == s.cancelEpoch)
    s' = if (admit)
      s.with("running", false)
       .with("settled", true)
       .with("settledEpoch", resEpoch)
       .with("settledAttempt", s.curAttempt)
    else s
  }

  // Late result from superseded attempt 1 after curAttempt retried.
  action lateSupersededAttempt = all {
    s.curAttempt > 1,
    not(s.settled),
    val resAttempt = 1
    val admit = if (defect == 2) true else (resAttempt == s.curAttempt)
    s' = if (admit)
      s.with("running", false)
       .with("settled", true)
       .with("settledEpoch", s.cancelEpoch)
       .with("settledAttempt", resAttempt)
    else s
  }

  // Second callback arriving after an attempt already settled terminally.
  action duplicateSettleAttempt = all {
    s.settled,
    val admit = if (defect == 3) true else not(s.settled)
    s' = if (admit) s.with("doubleSettled", true) else s
  }

  action idle = s' = s

  action step = any {
    startJob,
    cancelJob,
    retryJob,
    settleCurrent,
    lateCancelledResult,
    lateSupersededAttempt,
    duplicateSettleAttempt,
    idle
  }

  val inv_no_cancelled_settlement = not(s.settled) or (s.settledEpoch == s.cancelEpoch)
  val inv_no_superseded_settlement = not(s.settled) or (s.settledAttempt == s.curAttempt)
  val inv_single_terminal_result = not(s.doubleSettled)
  val inv_all = and {
    inv_no_cancelled_settlement,
    inv_no_superseded_settlement,
    inv_single_terminal_result
  }
  val wit_settled_after_retry =
    s.settled and s.curAttempt >= 2 and s.settledAttempt == s.curAttempt and s.settledEpoch == s.cancelEpoch
  val not_wit_settled_after_retry = not(wit_settled_after_retry)
}
