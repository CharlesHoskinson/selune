///|
/// Deterministic multi-handle mock OPFS cluster & port (`SWB3-033`..`SWB3-045`).
/// Simulates multiple independent tabs / `getDirectory()` handles sharing one
/// backing OPFS directory, canonical region lock coordinator, Web Locks probe,
/// whole-region corruption quarantine, and fake clock.

///|
priv enum PendingOpKind {
  ReadChunk(Int, Int, (Result[ChunkReadOutcome, OpfsError]) -> Unit)
  LoadRegion(Int, Int, (Result[DecodedRegion, OpfsError]) -> Unit)
  WriteChunk(Int, Int, UInt64, Bytes, (ChunkWriteOutcome) -> Unit)
}

///|
#derive(Eq)
priv enum ActiveWriteStage {
  PausedBeforeCommit
  PausedInClose
  PausedInReadback
}

///|
priv struct ActiveWriteTx {
  ticket : UInt64
  lock_key : String
  world_id : String
  rx : Int
  rz : Int
  cx : Int
  cz : Int
  revision : UInt64
  payload : Bytes
  encoded_region : Bytes
  mut stage : ActiveWriteStage
  mut aborted_before_close : Bool
  mut lock_released : Bool
  on_done : (ChunkWriteOutcome) -> Unit
}

///|
priv struct QueuedOp {
  lock_key : String
  world_id : String
  rx : Int
  rz : Int
  kind : PendingOpKind
}

///|
/// Shared backing storage + lock coordinator + monotonic clock for simulating
/// multi-handle / multi-tab OPFS concurrency deterministically across all targets.
pub struct MockOpfsCluster {
  priv mut now_ms : Int64
  priv locks : RegionLockCoordinator
  priv files : Map[String, Bytes]
  priv world_authorities : Map[String, StorageAuthority]
  priv world_quarantined : Map[String, Array[QuarantinedSlot]]
  priv world_whole_quarantined : Map[String, Array[WholeRegionQuarantine]]
  priv queued_ops : Map[UInt64, QueuedOp]
  priv active_writes : Array[ActiveWriteTx]
  priv mut opfs_available : Bool
  priv mut web_locks_available : Bool
  priv mut idb_available : Bool
  priv mut fail_opfs_probe : Bool
  priv mut pause_next_before_commit : Bool
  priv mut pause_next_in_close : Bool
  priv mut pause_next_in_readback : Bool
  priv mut fail_next_readback : Bool
  priv mut abort_count : Int
  priv mut close_after_abort_count : Int
  priv mut readback_verifications : Int
  priv mut probe_count : Int
  priv lock_keys_seen : Array[String]
}

///|
pub fn MockOpfsCluster::new(
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
  max_waiters? : Int = DEFAULT_MAX_WAITERS,
) -> MockOpfsCluster {
  {
    now_ms: 0L,
    locks: RegionLockCoordinator::new(
      waiter_deadline_ms~,
      pre_commit_deadline_ms~,
      max_waiters~,
    ),
    files: {},
    world_authorities: {},
    world_quarantined: {},
    world_whole_quarantined: {},
    queued_ops: {},
    active_writes: [],
    opfs_available: true,
    web_locks_available: true,
    idb_available: true,
    fail_opfs_probe: false,
    pause_next_before_commit: false,
    pause_next_in_close: false,
    pause_next_in_readback: false,
    fail_next_readback: false,
    abort_count: 0,
    close_after_abort_count: 0,
    readback_verifications: 0,
    probe_count: 0,
    lock_keys_seen: [],
  }
}

///|
/// Creates an independent tab/handle bound to this shared backing OPFS cluster (`SWB3-035`).
pub fn MockOpfsCluster::open_handle(
  self : MockOpfsCluster,
  handle_id : String,
) -> MockOpfsPort {
  { handle_id, cluster: self, closed: false }
}

///|
pub fn MockOpfsCluster::now_ms(self : MockOpfsCluster) -> Int64 {
  self.now_ms
}

///|
pub fn MockOpfsCluster::set_opfs_available(
  self : MockOpfsCluster,
  available : Bool,
) -> Unit {
  self.opfs_available = available
}

///|
pub fn MockOpfsCluster::set_web_locks_available(
  self : MockOpfsCluster,
  available : Bool,
) -> Unit {
  self.web_locks_available = available
}

///|
pub fn MockOpfsCluster::set_fail_opfs_probe(
  self : MockOpfsCluster,
  fail : Bool,
) -> Unit {
  self.fail_opfs_probe = fail
}

///|
pub fn MockOpfsCluster::set_idb_available(
  self : MockOpfsCluster,
  available : Bool,
) -> Unit {
  self.idb_available = available
}

///|
pub fn MockOpfsCluster::recorded_authority(
  self : MockOpfsCluster,
  world_id : String,
) -> StorageAuthority? {
  self.world_authorities.get(world_id)
}

///|
pub fn MockOpfsCluster::probe_count(self : MockOpfsCluster) -> Int {
  self.probe_count
}

///|
pub fn MockOpfsCluster::whole_region_quarantined(
  self : MockOpfsCluster,
  world_id : String,
) -> Array[WholeRegionQuarantine] {
  match self.world_whole_quarantined.get(world_id) {
    Some(list) => list.copy()
    None => []
  }
}

///|
pub fn MockOpfsCluster::pause_next_before_commit(
  self : MockOpfsCluster,
  enabled : Bool,
) -> Unit {
  self.pause_next_before_commit = enabled
}

///|
pub fn MockOpfsCluster::pause_next_in_close(
  self : MockOpfsCluster,
  enabled : Bool,
) -> Unit {
  self.pause_next_in_close = enabled
}

///|
pub fn MockOpfsCluster::pause_next_in_readback(
  self : MockOpfsCluster,
  enabled : Bool,
) -> Unit {
  self.pause_next_in_readback = enabled
}

///|
pub fn MockOpfsCluster::set_fail_next_readback(
  self : MockOpfsCluster,
  enabled : Bool,
) -> Unit {
  self.fail_next_readback = enabled
}

///|
pub fn MockOpfsCluster::set_premature_release_mutant(
  self : MockOpfsCluster,
  enabled : Bool,
) -> Unit {
  self.locks.set_unsafe_premature_release_mutant(enabled)
}

///|
pub fn MockOpfsCluster::abort_count(self : MockOpfsCluster) -> Int {
  self.abort_count
}

///|
pub fn MockOpfsCluster::close_after_abort_count(self : MockOpfsCluster) -> Int {
  self.close_after_abort_count
}

///|
pub fn MockOpfsCluster::readback_verifications(self : MockOpfsCluster) -> Int {
  self.readback_verifications
}

///|
pub fn MockOpfsCluster::lock_keys_seen(self : MockOpfsCluster) -> Array[String] {
  self.lock_keys_seen.copy()
}

///|
pub fn MockOpfsCluster::is_region_locked(
  self : MockOpfsCluster,
  world_id : String,
  rx : Int,
  rz : Int,
) -> Bool {
  self.locks.is_locked(canonical_lock_key(world_id, rx, rz))
}

///|
pub fn MockOpfsCluster::active_paused_write_count(
  self : MockOpfsCluster,
) -> Int {
  self.active_writes.length()
}

///|
fn region_storage_path(world_id : String, rx : Int, rz : Int) -> String {
  world_id + "/" + region_file_name(rx, rz)
}

///|
/// Injects raw region bytes directly into backing storage (for corruption/quarantine tests).
pub fn MockOpfsCluster::put_raw_region_bytes(
  self : MockOpfsCluster,
  world_id : String,
  rx : Int,
  rz : Int,
  raw : Bytes,
) -> Unit {
  self.files.set(region_storage_path(world_id, rx, rz), raw)
}

///|
fn MockOpfsCluster::record_quarantined(
  self : MockOpfsCluster,
  world_id : String,
  list : Array[QuarantinedSlot],
) -> Unit {
  if list.length() == 0 {
    return
  }
  let arr = match self.world_quarantined.get(world_id) {
    Some(existing) => existing
    None => {
      let a : Array[QuarantinedSlot] = []
      self.world_quarantined.set(world_id, a)
      a
    }
  }
  for i = 0; i < list.length(); i = i + 1 {
    let q = list[i]
    let mut exists = false
    for j = 0; j < arr.length(); j = j + 1 {
      if arr[j].slot == q.slot &&
        arr[j].revision == q.revision &&
        arr[j].reason == q.reason {
        exists = true
      }
    }
    if !exists {
      arr.push(q)
    }
  }
}

///|
fn MockOpfsCluster::record_whole_quarantine(
  self : MockOpfsCluster,
  world_id : String,
  q : WholeRegionQuarantine,
) -> Unit {
  let arr = match self.world_whole_quarantined.get(world_id) {
    Some(existing) => existing
    None => {
      let a : Array[WholeRegionQuarantine] = []
      self.world_whole_quarantined.set(world_id, a)
      a
    }
  }
  arr.push(q)
}

///|
fn MockOpfsCluster::read_region_raw(
  self : MockOpfsCluster,
  world_id : String,
  rx : Int,
  rz : Int,
) -> DecodedRegion {
  let path = region_storage_path(world_id, rx, rz)
  match self.files.get(path) {
    None => { rx, rz, chunks: [], quarantined: [] }
    Some(raw) => {
      let (reg, whole_q) = decode_region_or_quarantine_whole(raw, rx, rz)
      match whole_q {
        Some(wq) => self.record_whole_quarantine(world_id, wq)
        None => ()
      }
      self.record_quarantined(world_id, reg.quarantined)
      reg
    }
  }
}

///|
fn MockOpfsCluster::release_and_pump(
  self : MockOpfsCluster,
  ticket : UInt64,
) -> Unit {
  match self.locks.release(ticket, self.now_ms) {
    Some(next_ticket) => self.run_granted_ticket(next_ticket)
    None => ()
  }
}

///|
fn MockOpfsCluster::verify_durable_readback(
  self : MockOpfsCluster,
  tx : ActiveWriteTx,
) -> ChunkWriteOutcome {
  if self.fail_next_readback {
    self.fail_next_readback = false
    return Failed(
      ReadbackMismatch(
        "injected readback verification failure for (" +
        tx.cx.to_string() +
        "," +
        tx.cz.to_string() +
        ")",
      ),
    )
  }
  let path = region_storage_path(tx.world_id, tx.rx, tx.rz)
  let raw = match self.files.get(path) {
    Some(r) => r
    None => return Failed(ReadbackMismatch("region missing on fresh readback"))
  }
  match decode_region(raw, expected_rx=Some(tx.rx), expected_rz=Some(tx.rz)) {
    Err(e) =>
      Failed(
        ReadbackMismatch(
          "fresh readback decode failed: " + @debug.to_string(e),
        ),
      )
    Ok(reg) => {
      for i = 0; i < reg.chunks.length(); i = i + 1 {
        let rec = reg.chunks[i]
        if rec.cx == tx.cx && rec.cz == tx.cz {
          if rec.revision == tx.revision && bytes_equal(rec.payload, tx.payload) {
            self.readback_verifications = self.readback_verifications + 1
            return Durable(revision=tx.revision, unchanged=false)
          }
          return Failed(
            ReadbackMismatch(
              "fresh readback revision/payload mismatch for (" +
              tx.cx.to_string() +
              "," +
              tx.cz.to_string() +
              ")",
            ),
          )
        }
      }
      Failed(ReadbackMismatch("chunk missing on fresh durable readback"))
    }
  }
}

///|
fn MockOpfsCluster::finish_readback_and_release(
  self : MockOpfsCluster,
  tx : ActiveWriteTx,
) -> Unit {
  let outcome = self.verify_durable_readback(tx)
  if !tx.lock_released {
    tx.lock_released = true
    self.release_and_pump(tx.ticket)
  }
  (tx.on_done)(outcome)
}

///|
fn MockOpfsCluster::perform_close_step(
  self : MockOpfsCluster,
  tx : ActiveWriteTx,
) -> Unit {
  if tx.aborted_before_close {
    self.close_after_abort_count = self.close_after_abort_count + 1
    return
  }
  self.files.set(
    region_storage_path(tx.world_id, tx.rx, tx.rz),
    tx.encoded_region,
  )
  if self.pause_next_in_readback {
    self.pause_next_in_readback = false
    tx.stage = PausedInReadback
    self.active_writes.push(tx)
    return
  }
  self.finish_readback_and_release(tx)
}

///|
fn MockOpfsCluster::begin_commit_or_abort(
  self : MockOpfsCluster,
  tx : ActiveWriteTx,
) -> Unit {
  if tx.aborted_before_close || !self.locks.enter_commit_phase(tx.ticket) {
    tx.aborted_before_close = true
    return
  }
  if self.pause_next_in_close {
    self.pause_next_in_close = false
    tx.stage = PausedInClose
    self.active_writes.push(tx)
    return
  }
  self.perform_close_step(tx)
}

///|
fn MockOpfsCluster::run_granted_ticket(
  self : MockOpfsCluster,
  ticket : UInt64,
) -> Unit {
  match self.queued_ops.get(ticket) {
    None => ()
    Some(op) => {
      self.queued_ops.remove(ticket)
      match op.kind {
        LoadRegion(rx, rz, on_done) => {
          let reg = self.read_region_raw(op.world_id, rx, rz)
          self.release_and_pump(ticket)
          on_done(Ok(reg))
        }
        ReadChunk(cx, cz, on_done) => {
          let reg = self.read_region_raw(op.world_id, op.rx, op.rz)
          let mut found : ChunkReadOutcome? = None
          for i = 0; i < reg.chunks.length(); i = i + 1 {
            if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
              found = Some(Found(reg.chunks[i]))
              break
            }
          }
          let res = match found {
            Some(f) => Ok(f)
            None => {
              let mut qfound : ChunkReadOutcome = Missing
              for i = 0; i < reg.quarantined.length(); i = i + 1 {
                if reg.quarantined[i].cx == cx && reg.quarantined[i].cz == cz {
                  qfound = Quarantined(reg.quarantined[i])
                  break
                }
              }
              Ok(qfound)
            }
          }
          self.release_and_pump(ticket)
          on_done(res)
        }
        WriteChunk(cx, cz, rev, payload, on_done) => {
          let reg = self.read_region_raw(op.world_id, op.rx, op.rz)
          let mut existing_idx = -1
          for i = 0; i < reg.chunks.length(); i = i + 1 {
            if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
              existing_idx = i
              break
            }
          }
          if existing_idx >= 0 {
            let existing = reg.chunks[existing_idx]
            if rev < existing.revision {
              self.release_and_pump(ticket)
              on_done(RejectedStale(durable_revision=existing.revision))
              return
            }
            if rev == existing.revision {
              self.release_and_pump(ticket)
              if bytes_equal(existing.payload, payload) {
                on_done(Durable(revision=existing.revision, unchanged=true))
              } else {
                on_done(RejectedConflict(durable_revision=existing.revision))
              }
              return
            }
            reg.chunks[existing_idx] = { cx, cz, revision: rev, payload }
          } else {
            reg.chunks.push({ cx, cz, revision: rev, payload })
          }
          let kept_q : Array[QuarantinedSlot] = []
          for i = 0; i < reg.quarantined.length(); i = i + 1 {
            let q = reg.quarantined[i]
            if !(q.cx == cx && q.cz == cz) {
              kept_q.push(q)
            }
          }
          match encode_region(op.rx, op.rz, reg.chunks, quarantined=kept_q) {
            Err(e) => {
              self.release_and_pump(ticket)
              on_done(Failed(e))
            }
            Ok(encoded) => {
              let tx : ActiveWriteTx = {
                ticket,
                lock_key: op.lock_key,
                world_id: op.world_id,
                rx: op.rx,
                rz: op.rz,
                cx,
                cz,
                revision: rev,
                payload,
                encoded_region: encoded,
                stage: PausedBeforeCommit,
                aborted_before_close: false,
                lock_released: false,
                on_done,
              }
              if self.pause_next_before_commit {
                self.pause_next_before_commit = false
                self.active_writes.push(tx)
              } else {
                self.begin_commit_or_abort(tx)
              }
            }
          }
        }
      }
    }
  }
}

///|
pub fn MockOpfsCluster::advance_time(
  self : MockOpfsCluster,
  delta_ms : Int64,
) -> Unit {
  self.now_ms = self.now_ms + delta_ms
  let report = self.locks.tick(self.now_ms)
  for i = 0; i < report.timed_out_waiters.length(); i = i + 1 {
    let t = report.timed_out_waiters[i]
    let err = self.locks
      .abort_reason(t)
      .unwrap_or(WaiterTimeout("waiter deadline exceeded"))
    match self.queued_ops.get(t) {
      None => ()
      Some(op) => {
        self.queued_ops.remove(t)
        match op.kind {
          ReadChunk(_, _, cb) => cb(Err(err))
          LoadRegion(_, _, cb) => cb(Err(err))
          WriteChunk(_, _, _, _, cb) => cb(Failed(err))
        }
      }
    }
  }
  for i = 0; i < report.aborted_pre_commit_holders.length(); i = i + 1 {
    let t = report.aborted_pre_commit_holders[i]
    let err = self.locks
      .abort_reason(t)
      .unwrap_or(LockTimeout("pre-commit deadline exceeded"))
    for j = 0; j < self.active_writes.length(); j = j + 1 {
      let tx = self.active_writes[j]
      if tx.ticket == t && tx.stage == PausedBeforeCommit {
        tx.aborted_before_close = true
        tx.lock_released = true
        self.abort_count = self.abort_count + 1
        (tx.on_done)(Failed(err))
      }
    }
  }
  if self.locks.is_premature_release_mutant() {
    for j = 0; j < self.active_writes.length(); j = j + 1 {
      let tx = self.active_writes[j]
      if tx.stage == PausedInClose || tx.stage == PausedInReadback {
        match self.locks.holder_ticket(tx.lock_key) {
          Some(cur) if cur == tx.ticket => ()
          _ => tx.lock_released = true
        }
      }
    }
  }
  for i = 0; i < report.granted_waiters.length(); i = i + 1 {
    let (_, next_t) = report.granted_waiters[i]
    self.run_granted_ticket(next_t)
  }
}

///|
pub fn MockOpfsCluster::resume_oldest_paused_write(
  self : MockOpfsCluster,
) -> Bool {
  if self.active_writes.length() == 0 {
    return false
  }
  let tx = self.active_writes.remove(0)
  match tx.stage {
    PausedBeforeCommit => {
      if tx.aborted_before_close {
        return true
      }
      self.begin_commit_or_abort(tx)
      true
    }
    PausedInClose => {
      self.perform_close_step(tx)
      true
    }
    PausedInReadback => {
      self.finish_readback_and_release(tx)
      true
    }
  }
}

///|
fn MockOpfsCluster::can_admit_opfs(self : MockOpfsCluster) -> Bool {
  if !self.opfs_available || !self.web_locks_available || self.fail_opfs_probe {
    return false
  }
  self.probe_count = self.probe_count + 1
  true
}

///|
/// Independent handle implementing `OpfsPort` against a shared `MockOpfsCluster`.
pub struct MockOpfsPort {
  handle_id : String
  priv cluster : MockOpfsCluster
  priv mut closed : Bool
}

///|
pub fn MockOpfsPort::handle_id(self : MockOpfsPort) -> String {
  self.handle_id
}

///|
pub fn MockOpfsPort::open_world(
  self : MockOpfsPort,
  world_id : String,
  on_done : (Result[StorageAuthority, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::open_world(self, world_id, on_done)
}

///|
pub fn MockOpfsPort::read_chunk(
  self : MockOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[ChunkReadOutcome, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::read_chunk(self, world_id, cx, cz, on_done)
}

///|
pub fn MockOpfsPort::write_chunk(
  self : MockOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  on_done : (ChunkWriteOutcome) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::write_chunk(self, world_id, cx, cz, revision, payload, on_done)
}

///|
pub fn MockOpfsPort::load_region(
  self : MockOpfsPort,
  world_id : String,
  rx : Int,
  rz : Int,
  on_done : (Result[DecodedRegion, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::load_region(self, world_id, rx, rz, on_done)
}

///|
pub fn MockOpfsPort::quarantined(
  self : MockOpfsPort,
  world_id : String,
) -> Array[QuarantinedSlot] {
  OpfsPort::quarantined(self, world_id)
}

///|
pub fn MockOpfsPort::close(self : MockOpfsPort) -> Unit {
  OpfsPort::close(self)
}

///|
pub impl OpfsPort for MockOpfsPort with open_world(self, world_id, on_done) {
  if self.closed {
    on_done(Err(IoFailure("handle closed")))
    return @web.AbortHandle::noop()
  }
  match self.cluster.world_authorities.get(world_id) {
    Some(recorded) =>
      match recorded {
        OpfsAuthority =>
          if self.cluster.can_admit_opfs() {
            on_done(Ok(OpfsAuthority))
          } else {
            on_done(
              Err(
                AuthorityUnavailable(
                  "recorded OPFS authority (or Web Locks probe) unavailable on reopen for " +
                  world_id,
                ),
              ),
            )
          }
        IndexedDbAuthority =>
          if self.cluster.idb_available {
            on_done(Ok(IndexedDbAuthority))
          } else {
            on_done(
              Err(
                AuthorityUnavailable(
                  "recorded IndexedDB authority unavailable on reopen for " +
                  world_id,
                ),
              ),
            )
          }
        UnsavedAuthority => on_done(Ok(UnsavedAuthority))
      }
    None => {
      let chosen = if self.cluster.can_admit_opfs() {
        OpfsAuthority
      } else if self.cluster.idb_available {
        IndexedDbAuthority
      } else {
        UnsavedAuthority
      }
      self.cluster.world_authorities.set(world_id, chosen)
      on_done(Ok(chosen))
    }
  }
  @web.AbortHandle::noop()
}

///|
fn MockOpfsPort::enqueue_locked(
  self : MockOpfsPort,
  world_id : String,
  rx : Int,
  rz : Int,
  kind : PendingOpKind,
  on_queue_full : (OpfsError) -> Unit,
) -> @web.AbortHandle {
  let key = canonical_lock_key(world_id, rx, rz)
  self.cluster.lock_keys_seen.push(key)
  match self.cluster.locks.acquire(key, self.cluster.now_ms) {
    QueueFull => {
      on_queue_full(LockTimeout("waiter queue full for " + key))
      @web.AbortHandle::noop()
    }
    Granted(ticket) => {
      self.cluster.queued_ops.set(ticket, {
        lock_key: key,
        world_id,
        rx,
        rz,
        kind,
      })
      self.cluster.run_granted_ticket(ticket)
      @web.AbortHandle::noop()
    }
    Queued(ticket) => {
      self.cluster.queued_ops.set(ticket, {
        lock_key: key,
        world_id,
        rx,
        rz,
        kind,
      })
      @web.AbortHandle::new(fn() {
        self.cluster.queued_ops.remove(ticket)
        let _ = self.cluster.locks.release(ticket, self.cluster.now_ms)
      })
    }
  }
}

///|
pub impl OpfsPort for MockOpfsPort with read_chunk(
  self,
  world_id,
  cx,
  cz,
  on_done,
) {
  if self.closed {
    on_done(Err(IoFailure("handle closed")))
    return @web.AbortHandle::noop()
  }
  let rc = region_of(cx, cz)
  self.enqueue_locked(
    world_id,
    rc.rx,
    rc.rz,
    ReadChunk(cx, cz, on_done),
    fn(e) { on_done(Err(e)) },
  )
}

///|
pub impl OpfsPort for MockOpfsPort with load_region(
  self,
  world_id,
  rx,
  rz,
  on_done,
) {
  if self.closed {
    on_done(Err(IoFailure("handle closed")))
    return @web.AbortHandle::noop()
  }
  self.enqueue_locked(
    world_id,
    rx,
    rz,
    LoadRegion(rx, rz, on_done),
    fn(e) { on_done(Err(e)) },
  )
}

///|
pub impl OpfsPort for MockOpfsPort with write_chunk(
  self,
  world_id,
  cx,
  cz,
  revision,
  payload,
  on_done,
) {
  if self.closed {
    on_done(Failed(IoFailure("handle closed")))
    return @web.AbortHandle::noop()
  }
  let rc = region_of(cx, cz)
  self.enqueue_locked(
    world_id,
    rc.rx,
    rc.rz,
    WriteChunk(cx, cz, revision, payload, on_done),
    fn(e) { on_done(Failed(e)) },
  )
}

///|
pub impl OpfsPort for MockOpfsPort with quarantined(self, world_id) {
  match self.cluster.world_quarantined.get(world_id) {
    Some(list) => list.copy()
    None => []
  }
}

///|
pub impl OpfsPort for MockOpfsPort with close(self) {
  self.closed = true
}
