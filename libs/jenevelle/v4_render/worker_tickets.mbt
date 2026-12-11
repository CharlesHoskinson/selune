///|
/// Worker reply identity and lease-releasing settlement coordinator (`SWB4-024`).
/// Reuses frozen v3 `@proofs.v3_worker_admit`, `@worker.WorkerPool`, and
/// dual-prelude proved `@v4_proofs.v4_worker_ticket_admit`.

///|
#derive(Eq, Debug)
pub(all) struct V4WorkerTicket {
  scene_revision : Int
  clip_id : String
  artifact_digest : String
  request_gen : Int
  world_epoch : UInt64
  chunk_cx : Int
  chunk_cz : Int
  residency : UInt64
  lease_id : Int
}

///|
#derive(Eq, Debug)
pub(all) struct V4WorkerReply {
  ticket : V4WorkerTicket
  payload : Bytes
  timed_out : Bool
  error_msg : String?
}

///|
#derive(Eq, Debug)
pub(all) enum V4TicketSettlement {
  Settled(V4WorkerTicket, Bytes)
  DiscardedStale(V4WorkerTicket, String)
  CancelledReleased(V4WorkerTicket, String)
  TimedOutReleased(V4WorkerTicket)
}

///|
struct TrackedTicket {
  ticket : V4WorkerTicket
  mut active : Bool
  mut cancelled : Bool
}

///|
/// Exported pure predicate (reusing frozen v3 `@proofs.v3_worker_admit`):
/// Checks whether dispatching a new in-flight worker job stays within the
/// v3/v4 bounded queue ceiling (`WORKER_MAX_IN_FLIGHT == 4`).
pub fn check_worker_dispatch_admit(outstanding : Int) -> (Bool, Int) {
  if outstanding < 0 || outstanding > @worker.WORKER_MAX_IN_FLIGHT {
    return (false, outstanding)
  }
  let next = @proofs.v3_worker_admit(outstanding)
  (next > outstanding, next)
}

///|
/// Exported pure predicate (for N04 formal alignment, `SWB4-024`):
/// Delegates to dual-prelude proved `@v4_proofs.v4_worker_ticket_admit`.
pub fn check_worker_reply_admit(
  active_gen : Int,
  active_rev : Int,
  reply_gen : Int,
  reply_rev : Int,
  cancelled : Bool,
  outstanding : Int,
) -> (Bool, Int) {
  if active_gen < 0 ||
    active_gen > 1000000 ||
    active_rev < 0 ||
    active_rev > 1000000 ||
    reply_gen < 0 ||
    reply_gen > 1000000 ||
    reply_rev < 0 ||
    reply_rev > 1000000 ||
    outstanding < 0 ||
    outstanding > @worker.WORKER_MAX_IN_FLIGHT {
    return (false, outstanding)
  }
  @v4_proofs.v4_worker_ticket_admit(
    active_gen,
    active_rev,
    reply_gen,
    reply_rev,
    if cancelled { 1 } else { 0 },
    outstanding,
  )
}

///|
/// V4 worker ticket coordinator layered cleanly over frozen v3 `@worker.WorkerPool`.
/// Enforces:
/// - Bounded in-flight queue via `@proofs.v3_worker_admit` (<= 4)
/// - Exact active ticket identity match on `(scene_revision, clip_id, artifact_digest, request_gen, world_epoch, residency)`
/// - Lease release by original `ticket.lease_id` on settled, stale, cancelled, replaced-world, or timed-out replies
/// - Zero mutation to active request or active scene on stale replies
pub struct V4WorkerCoordinator {
  pool : @worker.WorkerPool
  mut active_scene_revision : Int
  mut active_world_epoch : UInt64
  mut next_request_gen : Int
  mut outstanding : Int
  tracked : Array[TrackedTicket]
  released_leases : Array[Int]
  settled_payloads : Array[(V4WorkerTicket, Bytes)]
  mut stale_discarded : Int
  mut timed_out_count : Int
  mut cancelled_count : Int
}

///|
pub fn V4WorkerCoordinator::new(
  pool : @worker.WorkerPool,
  initial_scene_revision? : Int = 1,
) -> V4WorkerCoordinator {
  {
    pool,
    active_scene_revision: initial_scene_revision,
    active_world_epoch: pool.world_epoch(),
    next_request_gen: 1,
    outstanding: 0,
    tracked: [],
    released_leases: [],
    settled_payloads: [],
    stale_discarded: 0,
    timed_out_count: 0,
    cancelled_count: 0,
  }
}

///|
pub fn V4WorkerCoordinator::active_scene_revision(
  self : V4WorkerCoordinator,
) -> Int {
  self.active_scene_revision
}

///|
pub fn V4WorkerCoordinator::active_world_epoch(
  self : V4WorkerCoordinator,
) -> UInt64 {
  self.active_world_epoch
}

///|
pub fn V4WorkerCoordinator::outstanding_count(
  self : V4WorkerCoordinator,
) -> Int {
  self.outstanding
}

///|
pub fn V4WorkerCoordinator::stale_discarded_count(
  self : V4WorkerCoordinator,
) -> Int {
  self.stale_discarded
}

///|
pub fn V4WorkerCoordinator::timed_out_count(
  self : V4WorkerCoordinator,
) -> Int {
  self.timed_out_count
}

///|
pub fn V4WorkerCoordinator::released_leases(
  self : V4WorkerCoordinator,
) -> Array[Int] {
  self.released_leases
}

///|
pub fn V4WorkerCoordinator::settled_payloads(
  self : V4WorkerCoordinator,
) -> Array[(V4WorkerTicket, Bytes)] {
  self.settled_payloads
}

///|
pub fn V4WorkerCoordinator::pool(
  self : V4WorkerCoordinator,
) -> @worker.WorkerPool {
  self.pool
}

///|
fn V4WorkerCoordinator::record_lease_release(
  self : V4WorkerCoordinator,
  lease_id : Int,
) -> Unit {
  if lease_id <= 0 {
    return
  }
  for i = 0; i < self.released_leases.length(); i = i + 1 {
    if self.released_leases[i] == lease_id {
      return
    }
  }
  self.released_leases.push(lease_id)
}

///|
fn V4WorkerCoordinator::find_tracked_index(
  self : V4WorkerCoordinator,
  request_gen : Int,
) -> Int? {
  for i = 0; i < self.tracked.length(); i = i + 1 {
    if self.tracked[i].ticket.request_gen == request_gen {
      return Some(i)
    }
  }
  None
}

///|
/// Submits a new v4 worker ticket, checking queue capacity via `@proofs.v3_worker_admit`
/// and optionally registering the chunk job on the underlying v3 `@worker.WorkerPool`.
pub fn V4WorkerCoordinator::submit_ticket(
  self : V4WorkerCoordinator,
  clip_id : String,
  artifact_digest : String,
  lease_id : Int,
  chunk_cx? : Int = 0,
  chunk_cz? : Int = 0,
  residency? : UInt64 = 1UL,
  enqueue_v3_chunk? : Bool = false,
) -> Result[V4WorkerTicket, RenderError] {
  let (admitted, next_out) = check_worker_dispatch_admit(self.outstanding)
  if !admitted {
    return Err(
      WorkerQueueSaturated(
        outstanding=self.outstanding,
        limit=@worker.WORKER_MAX_IN_FLIGHT,
      ),
    )
  }
  if enqueue_v3_chunk {
    match
      self.pool.enqueue_chunk(
        chunk_cx,
        chunk_cz,
        residency,
        self.active_scene_revision,
        lease_id,
        self.next_request_gen,
      ) {
      Err(e) => return Err(WorkerPoolError(e))
      Ok(_) => ()
    }
  }
  let req_gen = self.next_request_gen
  self.next_request_gen = self.next_request_gen + 1
  self.outstanding = next_out
  let ticket : V4WorkerTicket = {
    scene_revision: self.active_scene_revision,
    clip_id,
    artifact_digest,
    request_gen: req_gen,
    world_epoch: self.active_world_epoch,
    chunk_cx,
    chunk_cz,
    residency,
    lease_id,
  }
  self.tracked.push({ ticket, active: true, cancelled: false })
  Ok(ticket)
}

///|
/// Cancels a specific active ticket and immediately releases its lease by original ticket.
pub fn V4WorkerCoordinator::cancel_ticket(
  self : V4WorkerCoordinator,
  request_gen : Int,
  reason? : String = "cancelled",
) -> V4TicketSettlement? {
  match self.find_tracked_index(request_gen) {
    None => None
    Some(idx) => {
      let entry = self.tracked[idx]
      if !entry.active {
        return None
      }
      entry.active = false
      entry.cancelled = true
      if self.outstanding > 0 {
        self.outstanding = self.outstanding - 1
      }
      self.cancelled_count = self.cancelled_count + 1
      self.record_lease_release(entry.ticket.lease_id)
      Some(CancelledReleased(entry.ticket, reason))
    }
  }
}

///|
/// Replaces the active world/scene: invokes frozen v3 `pool.replace_world()`,
/// advances `active_world_epoch` and `active_scene_revision`, invalidates every
/// prior in-flight ticket, and releases all prior leases by original ticket.
pub fn V4WorkerCoordinator::replace_world_and_scene(
  self : V4WorkerCoordinator,
  new_scene_revision : Int,
) -> Array[V4TicketSettlement] {
  let _ = self.pool.replace_world()
  self.active_world_epoch = self.pool.world_epoch()
  self.active_scene_revision = new_scene_revision
  let cancelled : Array[V4TicketSettlement] = []
  for i = 0; i < self.tracked.length(); i = i + 1 {
    let entry = self.tracked[i]
    if entry.active {
      entry.active = false
      entry.cancelled = true
      self.cancelled_count = self.cancelled_count + 1
      self.record_lease_release(entry.ticket.lease_id)
      cancelled.push(CancelledReleased(entry.ticket, "world_or_scene_replaced"))
    }
  }
  self.outstanding = 0
  cancelled
}

///|
/// Terminates a timed-out ticket through the same settlement reducer, releasing
/// its original lease and decrementing `outstanding`.
pub fn V4WorkerCoordinator::timeout_ticket(
  self : V4WorkerCoordinator,
  request_gen : Int,
) -> V4TicketSettlement? {
  match self.find_tracked_index(request_gen) {
    None => None
    Some(idx) => {
      let entry = self.tracked[idx]
      if !entry.active {
        return None
      }
      let synthetic_reply : V4WorkerReply = {
        ticket: entry.ticket,
        payload: b"",
        timed_out: true,
        error_msg: Some("deadline_exceeded"),
      }
      Some(self.settle_reply(synthetic_reply))
    }
  }
}

///|
/// Single settlement reducer (`SWB4-024`):
/// - Releases `reply.ticket.lease_id` by original ticket even when stale/cancelled/timed-out.
/// - Settles ONLY when the reply matches an active, non-cancelled ticket on ALL
///   identity fields (`scene_revision`, `clip_id`, `artifact_digest`, `request_gen`,
///   `world_epoch`, `residency`) and passes `@v4_proofs.v4_worker_ticket_admit`.
/// - Leaves active requests and active scene completely untouched on stale replies.
pub fn V4WorkerCoordinator::settle_reply(
  self : V4WorkerCoordinator,
  reply : V4WorkerReply,
) -> V4TicketSettlement {
  // Always release the lease associated with the reply's original ticket.
  self.record_lease_release(reply.ticket.lease_id)

  match self.find_tracked_index(reply.ticket.request_gen) {
    None => {
      self.stale_discarded = self.stale_discarded + 1
      DiscardedStale(reply.ticket, "unknown_request_gen")
    }
    Some(idx) => {
      let entry = self.tracked[idx]
      if !entry.active || entry.cancelled {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "ticket_already_settled_or_cancelled")
      }
      if reply.ticket.world_epoch != self.active_world_epoch ||
        reply.ticket.world_epoch != entry.ticket.world_epoch {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "stale_world_epoch")
      }
      if reply.ticket.scene_revision != self.active_scene_revision ||
        reply.ticket.scene_revision != entry.ticket.scene_revision {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "stale_scene_revision")
      }
      if reply.ticket.clip_id != entry.ticket.clip_id {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "clip_id_mismatch")
      }
      if reply.ticket.artifact_digest != entry.ticket.artifact_digest {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "artifact_digest_mismatch")
      }
      if reply.ticket.residency != entry.ticket.residency {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "residency_mismatch")
      }
      let (admit, next_out) = check_worker_reply_admit(
        entry.ticket.request_gen,
        self.active_scene_revision,
        reply.ticket.request_gen,
        reply.ticket.scene_revision,
        entry.cancelled,
        self.outstanding,
      )
      if !admit {
        self.stale_discarded = self.stale_discarded + 1
        return DiscardedStale(reply.ticket, "formal_ticket_admit_rejected")
      }
      entry.active = false
      self.outstanding = next_out
      if reply.timed_out {
        self.timed_out_count = self.timed_out_count + 1
        TimedOutReleased(reply.ticket)
      } else {
        match reply.error_msg {
          Some(msg) => {
            self.cancelled_count = self.cancelled_count + 1
            CancelledReleased(reply.ticket, msg)
          }
          None => {
            self.settled_payloads.push((reply.ticket, reply.payload))
            Settled(reply.ticket, reply.payload)
          }
        }
      }
    }
  }
}
