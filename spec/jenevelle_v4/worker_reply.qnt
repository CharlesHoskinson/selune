// Jenevelle v4 WorkerReplyModel (SWB4-024).
// Covers: worker ticket generation, scene revision binding, cancellation, and queue cap.
// Out of scope: browser postMessage transfer mechanics and payload decoding.
module worker_reply {
  pure val defect = 0
  pure val QUEUE_CAP = 4

  type Pool = {
    sceneRev: int,
    gen: int,
    outstanding: int,
    ticketActive: bool,
    ticketCancelled: bool,
    publishedGen: int,
    publishedSceneRev: int,
    publishedCancelled: bool
  }

  var s: Pool

  action init = s' = {
    sceneRev: 0,
    gen: 0,
    outstanding: 0,
    ticketActive: false,
    ticketCancelled: false,
    publishedGen: -1,
    publishedSceneRev: -1,
    publishedCancelled: false
  }

  action submitTicket = all {
    s.outstanding < (if (defect == 3) QUEUE_CAP + 1 else QUEUE_CAP),
    s' = s.with("outstanding", s.outstanding + 1)
          .with("ticketActive", true)
          .with("ticketCancelled", false)
  }

  action cancelActiveTicket = all {
    s.ticketActive,
    not(s.ticketCancelled),
    s' = s.with("ticketCancelled", true)
  }

  action advanceSceneAndGen = all {
    s.gen < 3,
    s' = s.with("gen", s.gen + 1)
          .with("sceneRev", s.sceneRev + 1)
          .with("outstanding", 0)
          .with("ticketActive", false)
          .with("ticketCancelled", false)
          .with("publishedGen", -1)
          .with("publishedSceneRev", -1)
  }

  action deliverCurrentReply = all {
    s.ticketActive,
    not(s.ticketCancelled),
    s.outstanding > 0,
    s' = s.with("outstanding", s.outstanding - 1)
          .with("ticketActive", false)
          .with("publishedGen", s.gen)
          .with("publishedSceneRev", s.sceneRev)
  }

  // Obsolete reply from generation 0 after gen advanced.
  action deliverStaleGenReply = all {
    s.gen > 0,
    val replyGen = 0
    val replyRev = 0
    val admit = if (defect == 1) true else (replyGen == s.gen and replyRev == s.sceneRev)
    s' = if (admit) s.with("publishedGen", replyGen).with("publishedSceneRev", replyRev) else s
  }

  // Late reply for a cancelled current-generation ticket.
  action deliverCancelledReply = all {
    s.ticketCancelled,
    val admit = if (defect == 2) true else not(s.ticketCancelled)
    s' = if (admit)
      s.with("publishedGen", s.gen)
       .with("publishedSceneRev", s.sceneRev)
       .with("publishedCancelled", true)
    else s
  }

  action idle = s' = s

  action step = any {
    submitTicket,
    cancelActiveTicket,
    advanceSceneAndGen,
    deliverCurrentReply,
    deliverStaleGenReply,
    deliverCancelledReply,
    idle
  }

  val inv_valid_generation = (s.publishedGen == -1) or (s.publishedGen == s.gen and s.publishedSceneRev == s.sceneRev)
  val inv_not_cancelled = not(s.publishedCancelled)
  val inv_queue_bounded = s.outstanding >= 0 and s.outstanding <= QUEUE_CAP
  val inv_all = and { inv_valid_generation, inv_not_cancelled, inv_queue_bounded }
  val wit_valid_reply = s.gen >= 1 and s.publishedGen == s.gen and s.publishedSceneRev == s.sceneRev and not(s.publishedCancelled)
  val not_wit_valid_reply = not(wit_valid_reply)
}
