///|
/// Bounded Web Worker pool state machine (`SWB3-048`..`SWB3-057`).
/// Enforces:
/// - `WORKER_MAX_IN_FLIGHT = 4` admission cap backed by `@proofs.v3_worker_admit`
/// - Monotonic `4,000 ms` per-request deadline settlement
/// - 3-consecutive-timeout dead-worker latch (reset ONLY on a valid current reply)
/// - Full composite identity fencing `(worker_gen, req_id, world_epoch, cx, cz, residency)`
/// - Targeted per-key sync fallback when healthy vs bounded fallback when dead
/// - Clean world-switch shutdown settling all outstanding work once without publication

///|
priv struct InFlightEntry {
  tag : WorkerRequestTag
  deadline_ms : Int64
}

///|
pub struct WorkerPool {
  priv port : &WorkerPort
  priv config : WorkerModuleConfig
  priv mut lifecycle : WorkerLifecycle
  priv mut worker_gen : UInt
  priv mut start_deadline_ms : Int64
  priv mut world_epoch : UInt64
  priv mut next_req_id : UInt64
  priv mut consecutive_timeouts : Int
  priv max_retries : Int
  priv in_flight : Array[InFlightEntry]
  priv pending_queue : Array[PendingJob]
  priv retry_counts : Map[ChunkKey, Int]
  priv targeted_fallbacks : Array[ChunkKey]
  priv requeue_keys : Array[(ChunkKey, UInt64)]
  priv active_residency : Map[ChunkKey, UInt64]
  priv loaded_residency : Map[ChunkKey, UInt64]
  priv metrics : PoolMetrics
}

///|
pub fn WorkerPool::new(
  port : &WorkerPort,
  config : WorkerModuleConfig,
  max_retries? : Int = WORKER_DEFAULT_MAX_RETRIES,
) -> WorkerPool {
  let clamped_retries = if max_retries < 0 { 0 } else { max_retries }
  {
    port,
    config,
    lifecycle: Idle,
    worker_gen: 0U,
    start_deadline_ms: 0L,
    world_epoch: 1UL,
    next_req_id: 1UL,
    consecutive_timeouts: 0,
    max_retries: clamped_retries,
    in_flight: [],
    pending_queue: [],
    retry_counts: {},
    targeted_fallbacks: [],
    requeue_keys: [],
    active_residency: {},
    loaded_residency: {},
    metrics: PoolMetrics::empty(),
  }
}

///|
pub fn WorkerPool::lifecycle(self : WorkerPool) -> WorkerLifecycle {
  self.lifecycle
}

///|
pub fn WorkerPool::is_available(self : WorkerPool) -> Bool {
  match self.lifecycle {
    Ready | Starting => true
    _ => false
  }
}

///|
pub fn WorkerPool::world_epoch(self : WorkerPool) -> UInt64 {
  self.world_epoch
}

///|
pub fn WorkerPool::worker_gen(self : WorkerPool) -> UInt {
  self.worker_gen
}

///|
pub fn WorkerPool::in_flight_count(self : WorkerPool) -> Int {
  self.in_flight.length()
}

///|
pub fn WorkerPool::pending_count(self : WorkerPool) -> Int {
  self.pending_queue.length()
}

///|
pub fn WorkerPool::consecutive_timeouts(self : WorkerPool) -> Int {
  self.consecutive_timeouts
}

///|
pub fn WorkerPool::metrics(self : WorkerPool) -> PoolMetrics {
  self.metrics
}

///|
/// Validates the pinned worker module config and starts a worker generation (`SWB3-048`).
/// The pool stays in `Starting` until a valid `HandshakeReply` arrives.
pub fn WorkerPool::start(self : WorkerPool) -> Result[Unit, WorkerError] {
  match validate_module_config(self.config) {
    Err(err) => {
      self.lifecycle = Unavailable("startup validation failed")
      Err(err)
    }
    Ok(_) =>
      match self.port.spawn(self.config) {
        Ok(gen_id) => {
          self.worker_gen = gen_id
          self.start_deadline_ms = self.port.now_ms() +
            WORKER_REQUEST_DEADLINE_MS
          self.consecutive_timeouts = 0
          self.lifecycle = Starting
          Ok(())
        }
        Err(err) => {
          self.lifecycle = Unavailable("worker spawn failed")
          Err(err)
        }
      }
  }
}

///|
/// Bounded respawn: guarantees any prior generation is terminated before starting a new one (`SWB3-051`, `SWB3-055`).
pub fn WorkerPool::respawn(self : WorkerPool) -> Result[Unit, WorkerError] {
  if self.worker_gen != 0U {
    self.port.terminate(self.worker_gen)
  }
  self.in_flight.clear()
  self.consecutive_timeouts = 0
  self.metrics.respawns = self.metrics.respawns + 1
  self.start()
}

///|
/// Marks a chunk as already loaded (e.g. from authoritative OPFS/IDB hydration `SWB3-055`)
/// and removes any stale pending generation jobs for that key.
pub fn WorkerPool::mark_loaded(
  self : WorkerPool,
  cx : Int,
  cz : Int,
  residency : UInt64,
) -> Unit {
  let key : ChunkKey = { cx, cz }
  self.active_residency[key] = residency
  self.loaded_residency[key] = residency
  self.retry_counts.remove(key)
  let kept : Array[PendingJob] = []
  for job in self.pending_queue {
    if job.cx != cx || job.cz != cz {
      kept.push(job)
    }
  }
  self.pending_queue.clear()
  for job in kept {
    self.pending_queue.push(job)
  }
}

///|
/// Evicts a chunk from active residency (`SWB3-052`): any in-flight reply for this
/// evicted residency will be fenced and discarded without releasing unrelated leases.
pub fn WorkerPool::evict_chunk(
  self : WorkerPool,
  cx : Int,
  cz : Int,
) -> Unit {
  let key : ChunkKey = { cx, cz }
  self.active_residency.remove(key)
  self.loaded_residency.remove(key)
  self.retry_counts.remove(key)
  let kept : Array[PendingJob] = []
  for job in self.pending_queue {
    if job.cx != cx || job.cz != cz {
      kept.push(job)
    }
  }
  self.pending_queue.clear()
  for job in kept {
    self.pending_queue.push(job)
  }
}

///|
fn WorkerPool::has_key_in_flight(
  self : WorkerPool,
  cx : Int,
  cz : Int,
  residency : UInt64,
) -> Bool {
  for entry in self.in_flight {
    if entry.tag.cx == cx &&
      entry.tag.cz == cz &&
      entry.tag.residency == residency {
      return true
    }
  }
  false
}

///|
fn WorkerPool::has_key_pending(
  self : WorkerPool,
  cx : Int,
  cz : Int,
  residency : UInt64,
) -> Bool {
  for job in self.pending_queue {
    if job.cx == cx && job.cz == cz && job.residency == residency {
      return true
    }
  }
  false
}

///|
/// Queues a chunk generation job for the active world and immediately dispatches
/// up to the `WORKER_MAX_IN_FLIGHT = 4` cap if the worker is `Ready` (`SWB3-049`).
pub fn WorkerPool::enqueue_chunk(
  self : WorkerPool,
  cx : Int,
  cz : Int,
  residency : UInt64,
  seed_lo : Int,
  seed_hi : Int,
  gen_ver : Int,
) -> Result[Bool, WorkerError] {
  let key : ChunkKey = { cx, cz }
  self.active_residency[key] = residency
  match self.loaded_residency.get(key) {
    Some(loaded_res) if loaded_res == residency => return Ok(false)
    _ => ()
  }
  if self.has_key_in_flight(cx, cz, residency) ||
    self.has_key_pending(cx, cz, residency) {
    return Ok(false)
  }
  let job : PendingJob = { cx, cz, residency, seed_lo, seed_hi, gen_ver }
  self.pending_queue.push(job)
  match self.lifecycle {
    Ready => {
      let _ = self.pump_dispatch()
      Ok(true)
    }
    Starting | Idle => Ok(true)
    Unavailable(reason) => Err(WorkerUnavailable(reason))
    Terminated => Err(WorkerUnavailable("worker terminated"))
  }
}

///|
/// Dispatches pending jobs up to `WORKER_MAX_IN_FLIGHT = 4` (`SWB3-049`).
pub fn WorkerPool::pump_dispatch(self : WorkerPool) -> Int {
  match self.lifecycle {
    Ready => ()
    _ => return 0
  }
  let mut posted_now = 0
  while self.pending_queue.length() > 0 &&
    self.in_flight.length() < WORKER_MAX_IN_FLIGHT {
    let next_count = @proofs.v3_worker_admit(self.in_flight.length())
    if next_count <= self.in_flight.length() {
      break
    }
    let job = self.pending_queue.remove(0)
    let key : ChunkKey = { cx: job.cx, cz: job.cz }
    // Skip jobs superseded or evicted while waiting in queue.
    match self.active_residency.get(key) {
      Some(cur_res) if cur_res == job.residency => ()
      _ => continue
    }
    let req_id = self.next_req_id
    self.next_req_id = self.next_req_id + 1UL
    let tag : WorkerRequestTag = {
      worker_gen: self.worker_gen,
      req_id,
      world_epoch: self.world_epoch,
      cx: job.cx,
      cz: job.cz,
      residency: job.residency,
      seed_lo: job.seed_lo,
      seed_hi: job.seed_hi,
      gen_ver: job.gen_ver,
    }
    match self.port.post_request(self.worker_gen, tag, None) {
      Ok(_) => {
        let deadline_ms = self.port.now_ms() + WORKER_REQUEST_DEADLINE_MS
        self.in_flight.push({ tag, deadline_ms })
        self.metrics.posted = self.metrics.posted + 1
        if self.in_flight.length() > self.metrics.peak_in_flight {
          self.metrics.peak_in_flight = self.in_flight.length()
        }
        posted_now = posted_now + 1
      }
      Err(_) => {
        self.pending_queue.insert(0, job)
        self.lifecycle = Unavailable("postMessage failed")
        self.port.terminate(self.worker_gen)
        break
      }
    }
  }
  posted_now
}

///|
fn WorkerPool::record_requeue_key(
  self : WorkerPool,
  key : ChunkKey,
  residency : UInt64,
) -> Unit {
  for pair in self.requeue_keys {
    let (k, r) = pair
    if k == key && r == residency {
      return
    }
  }
  self.requeue_keys.push((key, residency))
}

///|
fn WorkerPool::requeue_tag_for_dead_fallback(
  self : WorkerPool,
  tag : WorkerRequestTag,
) -> Unit {
  let key : ChunkKey = { cx: tag.cx, cz: tag.cz }
  match self.loaded_residency.get(key) {
    Some(loaded_res) if loaded_res == tag.residency => return
    _ => ()
  }
  match self.active_residency.get(key) {
    Some(cur_res) if cur_res == tag.residency => {
      self.record_requeue_key(key, tag.residency)
      if !self.has_key_pending(tag.cx, tag.cz, tag.residency) {
        self.pending_queue.push({
          cx: tag.cx,
          cz: tag.cz,
          residency: tag.residency,
          seed_lo: tag.seed_lo,
          seed_hi: tag.seed_hi,
          gen_ver: tag.gen_ver,
        })
      }
    }
    _ => ()
  }
}

///|
fn WorkerPool::mark_unavailable_and_drain(
  self : WorkerPool,
  reason : String,
  err : WorkerError,
  out : Array[Settlement],
) -> Unit {
  self.lifecycle = Unavailable(reason)
  if self.worker_gen != 0U {
    self.port.terminate(self.worker_gen)
  }
  while self.in_flight.length() > 0 {
    let entry = self.in_flight.remove(0)
    self.requeue_tag_for_dead_fallback(entry.tag)
    out.push(Failed(entry.tag, err))
  }
}

///|
fn WorkerPool::handle_key_failure(
  self : WorkerPool,
  tag : WorkerRequestTag,
  err : WorkerError,
  out : Array[Settlement],
) -> Unit {
  let key : ChunkKey = { cx: tag.cx, cz: tag.cz }
  // If already loaded at this residency, corrupt duplicate is ignored, never requeued (`SWB3-054`).
  match self.loaded_residency.get(key) {
    Some(loaded_res) if loaded_res == tag.residency => {
      self.metrics.stale_discarded = self.metrics.stale_discarded + 1
      out.push(DiscardedStale(tag, "corrupt duplicate for loaded chunk"))
      return
    }
    _ => ()
  }
  // If evicted or superseded, drop silently.
  match self.active_residency.get(key) {
    Some(cur_res) if cur_res == tag.residency => ()
    _ => {
      self.metrics.stale_discarded = self.metrics.stale_discarded + 1
      out.push(DiscardedStale(tag, "inactive key failure"))
      return
    }
  }
  self.record_requeue_key(key, tag.residency)
  let attempts = match self.retry_counts.get(key) {
    Some(prev) => prev + 1
    None => 1
  }
  self.retry_counts[key] = attempts
  if attempts <= self.max_retries {
    if !self.has_key_pending(tag.cx, tag.cz, tag.residency) {
      self.pending_queue.push({
        cx: tag.cx,
        cz: tag.cz,
        residency: tag.residency,
        seed_lo: tag.seed_lo,
        seed_hi: tag.seed_hi,
        gen_ver: tag.gen_ver,
      })
    }
    out.push(Requeued(tag, attempts))
  } else {
    // Exhausted retries for THIS live key ONLY -> targeted sync fallback (`SWB3-053`).
    // Worker remains Ready for all unrelated keys!
    self.targeted_fallbacks.push(key)
    self.metrics.targeted_fallbacks = self.metrics.targeted_fallbacks + 1
    out.push(TargetedFallback(key, tag.residency, err))
  }
}

///|
fn WorkerPool::find_and_remove_in_flight(
  self : WorkerPool,
  tag : WorkerRequestTag,
) -> Bool {
  for i in 0..<self.in_flight.length() {
    let e = self.in_flight[i].tag
    if e.worker_gen == tag.worker_gen &&
      e.req_id == tag.req_id &&
      e.world_epoch == tag.world_epoch &&
      e.cx == tag.cx &&
      e.cz == tag.cz &&
      e.residency == tag.residency {
      let _ = self.in_flight.remove(i)
      return true
    }
  }
  false
}

///|
/// Advances deadline settlement (`4,000 ms`), processes inbound worker replies
/// under full composite identity fencing, and pumps new dispatches up to `4`.
pub fn WorkerPool::tick(self : WorkerPool) -> Array[Settlement] {
  let out : Array[Settlement] = []
  let now = self.port.now_ms()

  // 0. Check Starting startup handshake deadline (monotonic 4,000 ms, gen-fenced).
  //    A silent worker that never completes handshake latches Unavailable so
  //    bounded synchronous fallback can proceed with zero permanent terrain holes.
  match self.lifecycle {
    Starting if now >= self.start_deadline_ms => {
      self.metrics.timed_out = self.metrics.timed_out + 1
      self.mark_unavailable_and_drain(
        "worker startup handshake timed out",
        WorkerUnavailable("worker startup handshake timed out"),
        out,
      )
    }
    _ => ()
  }

  // 1. Settle expired in-flight deadlines first (`SWB3-050`, `SWB3-051`).
  //    Route both healthy timeouts and dead-worker drains through key recovery
  //    so no timed-out chunk becomes a permanent terrain hole.
  let mut idx = 0
  while idx < self.in_flight.length() {
    if now >= self.in_flight[idx].deadline_ms {
      let expired = self.in_flight.remove(idx)
      self.metrics.timed_out = self.metrics.timed_out + 1
      self.consecutive_timeouts = self.consecutive_timeouts + 1
      let became_dead = self.consecutive_timeouts >=
        WORKER_MAX_CONSECUTIVE_TIMEOUTS
      out.push(TimedOut(expired.tag, became_dead))
      if became_dead {
        self.requeue_tag_for_dead_fallback(expired.tag)
        self.mark_unavailable_and_drain(
          "3 consecutive worker timeouts",
          WorkerUnavailable("3 consecutive worker timeouts"),
          out,
        )
        break
      } else {
        self.handle_key_failure(
          expired.tag,
          RequestTimedOut(expired.tag.req_id),
          out,
        )
      }
    } else {
      idx = idx + 1
    }
  }

  // 2. Drain inbound messages from the host port (`SWB3-048`, `SWB3-051`..`054`).
  let msgs = self.port.drain_messages()
  for pair in msgs {
    let (msg_gen, msg) = pair
    if msg_gen != self.worker_gen {
      // Stale generation message: release any transferable buffer immediately (`SWB3-057`).
      match msg {
        ChunkPayload(tag, transfer) => {
          transfer.release()
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "stale worker generation"))
        }
        JobError(tag, _) => {
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "stale worker generation"))
        }
        _ => ()
      }
      continue
    }
    match msg {
      HandshakeReply(hs) =>
        match self.lifecycle {
          Starting =>
            match validate_handshake(self.config, hs) {
              Ok(_) => self.lifecycle = Ready
              Err(err) =>
                self.mark_unavailable_and_drain("handshake mismatch", err, out)
            }
          _ => ()
        }
      RuntimeCrash(reason) =>
        match self.lifecycle {
          Ready | Starting =>
            self.mark_unavailable_and_drain(reason, WorkerCrashed(reason), out)
          _ => ()
        }
      ChunkPayload(tag, transfer) => {
        // Always consume single-use transfer handle so buffers never linger (`SWB3-057`).
        let bytes_res = transfer.take_transfer()
        if tag.world_epoch != self.world_epoch {
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "mismatched world epoch"))
          continue
        }
        let matched_slot = self.find_and_remove_in_flight(tag)
        if !matched_slot {
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "unmatched or expired request identity"))
          continue
        }
        let key : ChunkKey = { cx: tag.cx, cz: tag.cz }
        match self.active_residency.get(key) {
          Some(cur_res) if cur_res == tag.residency => ()
          _ => {
            self.metrics.stale_discarded = self.metrics.stale_discarded + 1
            out.push(DiscardedStale(tag, "mismatched residency"))
            continue
          }
        }
        match self.loaded_residency.get(key) {
          Some(loaded_res) if loaded_res == tag.residency => {
            self.metrics.stale_discarded = self.metrics.stale_discarded + 1
            out.push(DiscardedStale(tag, "duplicate for loaded chunk"))
            continue
          }
          _ => ()
        }
        match bytes_res {
          Err(err) => self.handle_key_failure(tag, err, out)
          Ok(payload) =>
            match
              validate_worker_envelope(
                payload,
                tag.cx,
                tag.cz,
                tag.residency,
                tag.seed_lo,
                tag.seed_hi,
              ) {
              Ok(_) => {
                // Valid current reply resets consecutive timeout streak (`SWB3-051`).
                self.consecutive_timeouts = 0
                self.loaded_residency[key] = tag.residency
                self.retry_counts.remove(key)
                self.metrics.completed = self.metrics.completed + 1
                out.push(Published(tag, payload))
              }
              Err(err) => self.handle_key_failure(tag, err, out)
            }
        }
      }
      JobError(tag, reason) => {
        if tag.world_epoch != self.world_epoch {
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "mismatched world epoch"))
          continue
        }
        if !self.find_and_remove_in_flight(tag) {
          self.metrics.stale_discarded = self.metrics.stale_discarded + 1
          out.push(DiscardedStale(tag, "unmatched or expired request identity"))
          continue
        }
        self.handle_key_failure(tag, WorkerCrashed(reason), out)
      }
    }
  }

  // 3. Fill any newly freed in-flight slots up to `WORKER_MAX_IN_FLIGHT = 4`.
  let _ = self.pump_dispatch()
  out
}

///|
/// Drains keys that timed out or failed so the caller can mirror requeues into
/// `mc_v3_requeue_gen_request` (preventing permanent terrain holes).
pub fn WorkerPool::take_requeue_keys(
  self : WorkerPool,
) -> Array[(ChunkKey, UInt64)] {
  let out : Array[(ChunkKey, UInt64)] = []
  for item in self.requeue_keys {
    out.push(item)
  }
  self.requeue_keys.clear()
  out
}

///|
/// Drains keys that exhausted their retries while the worker stayed healthy (`SWB3-053`).
pub fn WorkerPool::take_targeted_fallbacks(self : WorkerPool) -> Array[ChunkKey] {
  let out : Array[ChunkKey] = []
  for k in self.targeted_fallbacks {
    out.push(k)
  }
  self.targeted_fallbacks.clear()
  out
}

///|
/// Drains at most `max_per_frame` pending jobs for bounded synchronous fallback
/// ONLY when the worker is `Unavailable` (`SWB3-053`). Returns empty while healthy.
pub fn WorkerPool::take_dead_worker_fallbacks(
  self : WorkerPool,
  max_per_frame : Int,
) -> Array[PendingJob] {
  let out : Array[PendingJob] = []
  match self.lifecycle {
    Unavailable(_) => ()
    _ => return out
  }
  if max_per_frame <= 0 {
    return out
  }
  let mut taken = 0
  while taken < max_per_frame && self.pending_queue.length() > 0 {
    let job = self.pending_queue.remove(0)
    let key : ChunkKey = { cx: job.cx, cz: job.cz }
    match self.active_residency.get(key) {
      Some(cur_res) if cur_res == job.residency => {
        out.push(job)
        taken = taken + 1
        self.metrics.bounded_dead_fallbacks = self.metrics.bounded_dead_fallbacks + 1
      }
      _ => ()
    }
  }
  out
}

///|
/// World-replacement shutdown (`SWB3-057`): advances `world_epoch`, settles every
/// in-flight and queued job once without publication, clears world state, and
/// terminates the current worker generation before any respawn.
pub fn WorkerPool::replace_world(self : WorkerPool) -> Array[Settlement] {
  let out : Array[Settlement] = []
  let old_epoch = self.world_epoch
  let old_gen = self.worker_gen
  self.world_epoch = self.world_epoch + 1UL
  while self.in_flight.length() > 0 {
    let entry = self.in_flight.remove(0)
    out.push(CancelledByWorldSwitch(entry.tag))
  }
  while self.pending_queue.length() > 0 {
    let job = self.pending_queue.remove(0)
    let req_id = self.next_req_id
    self.next_req_id = self.next_req_id + 1UL
    let tag : WorkerRequestTag = {
      worker_gen: old_gen,
      req_id,
      world_epoch: old_epoch,
      cx: job.cx,
      cz: job.cz,
      residency: job.residency,
      seed_lo: job.seed_lo,
      seed_hi: job.seed_hi,
      gen_ver: job.gen_ver,
    }
    out.push(CancelledByWorldSwitch(tag))
  }
  self.retry_counts.clear()
  self.targeted_fallbacks.clear()
  self.requeue_keys.clear()
  self.active_residency.clear()
  self.loaded_residency.clear()
  self.consecutive_timeouts = 0
  if old_gen != 0U {
    self.port.terminate(old_gen)
  }
  self.lifecycle = Terminated
  out
}
