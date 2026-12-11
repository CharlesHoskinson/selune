///|
/// Pure-MoonBit two-phase region lock coordinator (`SWB3-035`..`SWB3-039`) and
/// edit/hydration/residency controller (`SWB3-040`..`SWB3-047`) guarded by
/// `@proofs.v3_next_revision`.

///|
priv struct LockHolder {
  ticket : UInt64
  acquired_ms : Int64
  mut phase : LockPhase
}

///|
priv struct LockWaiter {
  ticket : UInt64
  enqueued_ms : Int64
  mut cancelled : Bool
}

///|
priv struct KeyQueue {
  mut holder : LockHolder?
  waiters : Array[LockWaiter]
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum LockAcquireOutcome {
  Granted(UInt64)
  Queued(UInt64)
  QueueFull
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LockTickReport {
  timed_out_waiters : Array[UInt64]
  aborted_pre_commit_holders : Array[UInt64]
  granted_waiters : Array[(String, UInt64)]
}

///|
/// Deterministic two-phase lock & deadline coordinator keyed by canonical
/// `opfs:<world>:<rx>:<rz>` strings (`SWB3-035`..`SWB3-039`).
pub struct RegionLockCoordinator {
  waiter_deadline_ms : Int64
  pre_commit_deadline_ms : Int64
  max_waiters : Int
  priv mut next_ticket : UInt64
  priv queues : Map[String, KeyQueue]
  priv ticket_keys : Map[UInt64, String]
  priv aborted_tickets : Map[UInt64, OpfsError]
  priv mut unsafe_premature_release : Bool
}

///|
pub fn RegionLockCoordinator::new(
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
  max_waiters? : Int = DEFAULT_MAX_WAITERS,
) -> RegionLockCoordinator {
  {
    waiter_deadline_ms,
    pre_commit_deadline_ms,
    max_waiters,
    next_ticket: 1UL,
    queues: {},
    ticket_keys: {},
    aborted_tickets: {},
    unsafe_premature_release: false,
  }
}

///|
/// Negative-control mutant toggle: when `true`, allows releasing the lock
/// during `Committing` (before `close()` / readback completes) to verify
/// tests detect premature lock release (`SWB3-037`, `SWB3-039`).
pub fn RegionLockCoordinator::set_unsafe_premature_release_mutant(
  self : RegionLockCoordinator,
  enabled : Bool,
) -> Unit {
  self.unsafe_premature_release = enabled
}

///|
pub fn RegionLockCoordinator::is_premature_release_mutant(
  self : RegionLockCoordinator,
) -> Bool {
  self.unsafe_premature_release
}

///|
fn RegionLockCoordinator::get_or_create_queue(
  self : RegionLockCoordinator,
  key : String,
) -> KeyQueue {
  match self.queues.get(key) {
    Some(q) => q
    None => {
      let q : KeyQueue = { holder: None, waiters: [] }
      self.queues.set(key, q)
      q
    }
  }
}

///|
/// Acquires or queues a lock ticket for `key` at monotonic timestamp `now_ms`.
pub fn RegionLockCoordinator::acquire(
  self : RegionLockCoordinator,
  key : String,
  now_ms : Int64,
) -> LockAcquireOutcome {
  let q = self.get_or_create_queue(key)
  let ticket = self.next_ticket
  self.next_ticket = self.next_ticket + 1UL
  match q.holder {
    None => {
      q.holder = Some({ ticket, acquired_ms: now_ms, phase: PreCommit })
      self.ticket_keys.set(ticket, key)
      Granted(ticket)
    }
    Some(_) => {
      let mut active_waiters = 0
      for i = 0; i < q.waiters.length(); i = i + 1 {
        if !q.waiters[i].cancelled {
          active_waiters = active_waiters + 1
        }
      }
      if active_waiters >= self.max_waiters {
        return QueueFull
      }
      q.waiters.push({ ticket, enqueued_ms: now_ms, cancelled: false })
      self.ticket_keys.set(ticket, key)
      Queued(ticket)
    }
  }
}

///|
/// Disarms the pre-commit deadline right before `writable.close()` starts (`SWB3-036`, `SWB3-037`).
pub fn RegionLockCoordinator::enter_commit_phase(
  self : RegionLockCoordinator,
  ticket : UInt64,
) -> Bool {
  if self.aborted_tickets.contains(ticket) {
    return false
  }
  match self.ticket_keys.get(ticket) {
    None => false
    Some(key) =>
      match self.queues.get(key) {
        None => false
        Some(q) =>
          match q.holder {
            Some(h) if h.ticket == ticket && h.phase == PreCommit => {
              h.phase = Committing
              true
            }
            _ => false
          }
      }
  }
}

///|
pub fn RegionLockCoordinator::ticket_phase(
  self : RegionLockCoordinator,
  ticket : UInt64,
) -> LockPhase {
  if self.aborted_tickets.contains(ticket) {
    return Released
  }
  match self.ticket_keys.get(ticket) {
    None => Released
    Some(key) =>
      match self.queues.get(key) {
        None => Released
        Some(q) => {
          match q.holder {
            Some(h) if h.ticket == ticket => return h.phase
            _ => ()
          }
          for i = 0; i < q.waiters.length(); i = i + 1 {
            if q.waiters[i].ticket == ticket && !q.waiters[i].cancelled {
              return WaiterQueued
            }
          }
          Released
        }
      }
  }
}

///|
pub fn RegionLockCoordinator::abort_reason(
  self : RegionLockCoordinator,
  ticket : UInt64,
) -> OpfsError? {
  self.aborted_tickets.get(ticket)
}

///|
pub fn RegionLockCoordinator::is_locked(
  self : RegionLockCoordinator,
  key : String,
) -> Bool {
  match self.queues.get(key) {
    Some(q) => q.holder is Some(_)
    None => false
  }
}

///|
pub fn RegionLockCoordinator::holder_ticket(
  self : RegionLockCoordinator,
  key : String,
) -> UInt64? {
  match self.queues.get(key) {
    Some(q) =>
      match q.holder {
        Some(h) => Some(h.ticket)
        None => None
      }
    None => None
  }
}

///|
fn RegionLockCoordinator::promote_next_waiter(
  self : RegionLockCoordinator,
  key : String,
  q : KeyQueue,
  now_ms : Int64,
) -> UInt64? {
  while q.waiters.length() > 0 {
    let w = q.waiters.remove(0)
    if !w.cancelled && !self.aborted_tickets.contains(w.ticket) {
      q.holder = Some({ ticket: w.ticket, acquired_ms: now_ms, phase: PreCommit })
      return Some(w.ticket)
    }
    self.ticket_keys.remove(w.ticket)
  }
  q.holder = None
  self.queues.remove(key)
  None
}

///|
pub fn RegionLockCoordinator::release(
  self : RegionLockCoordinator,
  ticket : UInt64,
  now_ms : Int64,
) -> UInt64? {
  match self.ticket_keys.get(ticket) {
    None => None
    Some(key) => {
      self.ticket_keys.remove(ticket)
      match self.queues.get(key) {
        None => None
        Some(q) =>
          match q.holder {
            Some(h) if h.ticket == ticket =>
              self.promote_next_waiter(key, q, now_ms)
            _ => {
              for i = 0; i < q.waiters.length(); i = i + 1 {
                if q.waiters[i].ticket == ticket {
                  q.waiters[i].cancelled = true
                }
              }
              None
            }
          }
      }
    }
  }
}

///|
pub fn RegionLockCoordinator::tick(
  self : RegionLockCoordinator,
  now_ms : Int64,
) -> LockTickReport {
  let timed_out_waiters : Array[UInt64] = []
  let aborted_pre_commit_holders : Array[UInt64] = []
  let granted_waiters : Array[(String, UInt64)] = []
  let keys : Array[String] = []
  self.queues.each(fn(k, _v) { keys.push(k) })
  for ki = 0; ki < keys.length(); ki = ki + 1 {
    let key = keys[ki]
    match self.queues.get(key) {
      None => ()
      Some(q) => {
        for wi = 0; wi < q.waiters.length(); wi = wi + 1 {
          let w = q.waiters[wi]
          if !w.cancelled && now_ms - w.enqueued_ms >= self.waiter_deadline_ms {
            w.cancelled = true
            self.aborted_tickets.set(
              w.ticket,
              WaiterTimeout("waiter deadline exceeded for " + key),
            )
            self.ticket_keys.remove(w.ticket)
            timed_out_waiters.push(w.ticket)
          }
        }
        match q.holder {
          Some(h) =>
            if h.phase == PreCommit &&
              now_ms - h.acquired_ms >= self.pre_commit_deadline_ms {
              self.aborted_tickets.set(
                h.ticket,
                LockTimeout("pre-commit deadline exceeded for " + key),
              )
              self.ticket_keys.remove(h.ticket)
              aborted_pre_commit_holders.push(h.ticket)
              match self.promote_next_waiter(key, q, now_ms) {
                Some(next_t) => granted_waiters.push((key, next_t))
                None => ()
              }
            } else if self.unsafe_premature_release &&
              h.phase == Committing &&
              now_ms - h.acquired_ms >= self.pre_commit_deadline_ms {
              self.ticket_keys.remove(h.ticket)
              match self.promote_next_waiter(key, q, now_ms) {
                Some(next_t) => granted_waiters.push((key, next_t))
                None => ()
              }
            }
          None => ()
        }
      }
    }
  }
  { timed_out_waiters, aborted_pre_commit_holders, granted_waiters }
}

///|
/// Pending chunk edit tracked by `ChunkEditController` (`SWB3-042`, `SWB3-043`, `SWB3-046`, `SWB3-047`).
/// Carries a strictly monotonic `edit_seq` so retries ALWAYS use the latest edit
/// bytes & revision and superseded in-flight attempts are cleanly dropped!
#derive(Eq, @debug.Debug)
pub(all) struct PendingChunkEdit {
  world_id : String
  world_epoch : UInt64
  cx : Int
  cz : Int
  mut edit_seq : UInt64
  mut in_flight_seq : UInt64
  mut conflict_blocked : Bool
  mut permanently_failed : Bool
  mut target_revision : UInt64
  mut payload : Bytes
  mut retry_count : Int
  mut next_retry_ms : Int64
  mut last_error : String?
}

///|
/// Outcome of reconciling a `ChunkWriteOutcome` in `ChunkEditController`.
#derive(Eq, @debug.Debug)
pub(all) enum EditReconcileAction {
  AcknowledgedDurable(UInt64)
  AcknowledgedUnsaved(UInt64)
  SupersededByNewerEdit(latest_seq~ : UInt64)
  ScheduleImmediateRetry(UInt64)
  ScheduleBackoffRetry(delay_ms~ : Int64, retry_count~ : Int)
  TerminalFailure(OpfsError)
  PreserveDiskAndWarn(disk_revision~ : UInt64)
  IgnoredStaleEpoch
}

///|
/// Pure-MoonBit edit, hydration, dirty-residency pin, conflict snapshot, retry,
/// in-flight persist drain, and unsaved-indicator state machine (`SWB3-042`..`SWB3-047`).
pub struct ChunkEditController {
  priv mut world_id : String
  priv mut world_epoch : UInt64
  priv mut authority : StorageAuthority
  priv mut store_open : Bool
  priv mut writable_refused : Bool
  priv mut next_edit_seq : UInt64
  priv mut in_flight_persists : Int
  priv revision_ceiling : Int
  priv hydrated : Map[String, Bool]
  priv known_revs : Map[String, UInt64]
  priv pending : Map[String, PendingChunkEdit]
  priv conflicts : Map[String, ConflictSnapshot]
  priv idle_waiters : Array[() -> Unit]
  priv mut has_failed_write : Bool
}

///|
pub fn ChunkEditController::new(
  world_id : String,
  revision_ceiling? : Int = DEFAULT_REVISION_CEILING,
) -> ChunkEditController {
  {
    world_id,
    world_epoch: 1UL,
    authority: UnsavedAuthority,
    store_open: false,
    writable_refused: false,
    next_edit_seq: 1UL,
    in_flight_persists: 0,
    revision_ceiling,
    hydrated: {},
    known_revs: {},
    pending: {},
    conflicts: {},
    idle_waiters: [],
    has_failed_write: false,
  }
}

///|
pub fn ChunkEditController::world_id(self : ChunkEditController) -> String {
  self.world_id
}

///|
pub fn ChunkEditController::world_epoch(self : ChunkEditController) -> UInt64 {
  self.world_epoch
}

///|
pub fn ChunkEditController::authority(
  self : ChunkEditController,
) -> StorageAuthority {
  self.authority
}

///|
pub fn ChunkEditController::is_store_open(self : ChunkEditController) -> Bool {
  self.store_open
}

///|
pub fn ChunkEditController::is_writable_refused(
  self : ChunkEditController,
) -> Bool {
  self.writable_refused
}

///|
pub fn ChunkEditController::is_hydrated(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> Bool {
  self.hydrated.contains(chunk_coord_key(cx, cz))
}

///|
pub fn ChunkEditController::latest_pending_edit(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> PendingChunkEdit? {
  self.pending.get(chunk_coord_key(cx, cz))
}

///|
pub fn ChunkEditController::conflict_snapshot(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> ConflictSnapshot? {
  self.conflicts.get(chunk_coord_key(cx, cz))
}

///|
pub fn ChunkEditController::record_conflict_snapshot(
  self : ChunkEditController,
  snap : ConflictSnapshot,
) -> Unit {
  self.conflicts.set(chunk_coord_key(snap.cx, snap.cz), snap)
}

///|
/// Marks `(cx, cz)` as currently in flight for `seq` (or `0UL` when settled)
/// so `ready_edits` skips active in-flight edits and avoids 4ms re-dispatch storms (`Audit P1-8`).
pub fn ChunkEditController::set_edit_in_flight(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
  seq : UInt64,
) -> Unit {
  let key = chunk_coord_key(cx, cz)
  match self.pending.get(key) {
    Some(edit) => edit.in_flight_seq = seq
    None => ()
  }
}

///|
pub fn ChunkEditController::is_edit_in_flight(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> Bool {
  let key = chunk_coord_key(cx, cz)
  match self.pending.get(key) {
    Some(edit) => edit.in_flight_seq > 0UL
    None => false
  }
}

///|
pub fn ChunkEditController::all_conflicts(
  self : ChunkEditController,
) -> Array[ConflictSnapshot] {
  let out : Array[ConflictSnapshot] = []
  self.conflicts.each(fn(_k, snap) { out.push(snap) })
  out
}

///|
pub fn ChunkEditController::first_conflict(
  self : ChunkEditController,
) -> ConflictSnapshot? {
  let mut found : ConflictSnapshot? = None
  self.conflicts.each(fn(_k, snap) {
    if found is None {
      found = Some(snap)
    }
  })
  found
}

///|
/// Explicitly resolves a preserved conflict by adopting the disk revision & dropping the local edit.
/// Returns `Some((disk_revision, disk_payload))` so callers can re-hydrate the live chunk from disk (`Audit P1-3`).
pub fn ChunkEditController::resolve_conflict_keep_disk(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> (UInt64, Bytes)? {
  let key = chunk_coord_key(cx, cz)
  match self.conflicts.get(key) {
    None => None
    Some(snap) => {
      self.known_revs.set(key, snap.disk_revision)
      self.hydrated.set(key, true)
      self.conflicts.remove(key)
      self.pending.remove(key)
      if self.pending.length() == 0 && self.conflicts.length() == 0 {
        self.has_failed_write = false
      }
      Some((snap.disk_revision, snap.disk_payload))
    }
  }
}

///|
/// Explicitly resolves a preserved conflict by advancing past `disk_revision` and replacing
/// any stale queued bytes with `fresh_payload` so the live chunk state persists deliberately (`Audit P1-3`).
pub fn ChunkEditController::resolve_conflict_overwrite(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
  fresh_payload : Bytes,
  now_ms : Int64,
) -> Result[UInt64, OpfsError] {
  let key = chunk_coord_key(cx, cz)
  let had_conflict = self.conflicts.contains(key)
  let disk_rev = match self.conflicts.get(key) {
    Some(snap) => snap.disk_revision
    None => self.known_revs.get(key).unwrap_or(0UL)
  }
  let next_rev = match
    next_chunk_revision(disk_rev, ceiling=self.revision_ceiling) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  self.hydrated.set(key, true)
  self.known_revs.set(key, next_rev)
  self.conflicts.remove(key)
  let seq = self.next_edit_seq
  self.next_edit_seq = self.next_edit_seq + 1UL
  match self.pending.get(key) {
    Some(edit) => {
      edit.edit_seq = seq
      edit.in_flight_seq = 0UL
      edit.conflict_blocked = false
      edit.permanently_failed = false
      edit.retry_count = 0
      edit.target_revision = next_rev
      edit.payload = fresh_payload
      edit.next_retry_ms = now_ms
      edit.last_error = None
      Ok(next_rev)
    }
    None =>
      if had_conflict {
        self.pending.set(key, {
          world_id: self.world_id,
          world_epoch: self.world_epoch,
          cx,
          cz,
          edit_seq: seq,
          in_flight_seq: 0UL,
          conflict_blocked: false,
          permanently_failed: false,
          target_revision: next_rev,
          payload: fresh_payload,
          retry_count: 0,
          next_retry_ms: now_ms,
          last_error: None,
        })
        Ok(next_rev)
      } else {
        Err(IoFailure("no pending edit to overwrite-resolve"))
      }
  }
}

///|
pub fn ChunkEditController::begin_persist_inflight(
  self : ChunkEditController,
) -> Unit {
  self.in_flight_persists = self.in_flight_persists + 1
}

///|
pub fn ChunkEditController::end_persist_inflight(
  self : ChunkEditController,
) -> Unit {
  if self.in_flight_persists > 0 {
    self.in_flight_persists = self.in_flight_persists - 1
  }
  if self.in_flight_persists == 0 && self.idle_waiters.length() > 0 {
    let waiters = self.idle_waiters.copy()
    self.idle_waiters.clear()
    for i = 0; i < waiters.length(); i = i + 1 {
      (waiters[i])()
    }
  }
}

///|
pub fn ChunkEditController::in_flight_persist_count(
  self : ChunkEditController,
) -> Int {
  self.in_flight_persists
}

///|
/// Invokes `cb` immediately if no persist is in flight, else once all in-flight
/// persists settle (used before `switch_world`).
pub fn ChunkEditController::when_persists_idle(
  self : ChunkEditController,
  cb : () -> Unit,
) -> Unit {
  if self.in_flight_persists == 0 {
    cb()
  } else {
    self.idle_waiters.push(cb)
  }
}

///|
/// Switches to a new world, bumping `world_epoch` and clearing previous-epoch state (`SWB3-043`).
pub fn ChunkEditController::switch_world(
  self : ChunkEditController,
  world_id : String,
) -> UInt64 {
  self.world_id = world_id
  self.world_epoch = self.world_epoch + 1UL
  self.authority = UnsavedAuthority
  self.store_open = false
  self.writable_refused = false
  self.hydrated.clear()
  self.known_revs.clear()
  self.pending.clear()
  self.conflicts.clear()
  self.has_failed_write = false
  self.world_epoch
}

///|
/// Completes opening the authoritative store for `epoch` (`SWB3-043`, `SWB3-044`, `SWB3-045`).
pub fn ChunkEditController::on_store_opened(
  self : ChunkEditController,
  epoch : UInt64,
  result : Result[StorageAuthority, OpfsError],
) -> Bool {
  if epoch != self.world_epoch {
    return false
  }
  match result {
    Ok(auth) => {
      self.authority = auth
      self.store_open = true
      self.writable_refused = false
      true
    }
    Err(err) => {
      self.store_open = false
      self.writable_refused = true
      let err_msg = @debug.to_string(err)
      if self.pending.length() > 0 {
        self.has_failed_write = true
        self.pending.each(fn(_k, edit) {
          if edit.world_epoch == self.world_epoch {
            edit.permanently_failed = true
            edit.in_flight_seq = 0UL
            edit.last_error = Some(err_msg)
          }
        })
      }
      true
    }
  }
}

///|
/// Marks `(cx, cz)` as hydrated from authoritative storage and records `disk_revision`.
pub fn ChunkEditController::mark_hydrated(
  self : ChunkEditController,
  epoch : UInt64,
  cx : Int,
  cz : Int,
  disk_revision : UInt64,
) -> Bool {
  if epoch != self.world_epoch {
    return false
  }
  let key = chunk_coord_key(cx, cz)
  self.hydrated.set(key, true)
  let cur = self.known_revs.get(key).unwrap_or(0UL)
  if disk_revision > cur {
    self.known_revs.set(key, disk_revision)
  }
  true
}

///|
/// Records a local chunk edit, using `@proofs.v3_next_revision` as a real guard
/// and assigning a monotonic `edit_seq` so superseded writes never overwrite newer edits.
pub fn ChunkEditController::record_edit(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
  payload : Bytes,
  now_ms : Int64,
) -> Result[PendingChunkEdit, OpfsError] {
  if self.writable_refused {
    return Err(
      AuthorityUnavailable(
        "recorded authoritative store unavailable for world " + self.world_id,
      ),
    )
  }
  let key = chunk_coord_key(cx, cz)
  // NEVER clear or bypass an unresolved divergent conflict (`Audit P1-2`, `Audit P1-1`)!
  // Preserve the conflict until explicit `resolve_conflict_keep_disk` / `resolve_conflict_overwrite`.
  match self.conflicts.get(key) {
    Some(snap) => return Err(ConflictPreserved(snap.disk_revision))
    None => ()
  }
  match self.pending.get(key) {
    Some(existing) if existing.conflict_blocked => {
      let disk_rev = self.known_revs.get(key).unwrap_or(existing.target_revision)
      return Err(ConflictPreserved(disk_rev))
    }
    _ => ()
  }
  let cur_rev = self.known_revs.get(key).unwrap_or(0UL)
  let next_rev = match
    next_chunk_revision(cur_rev, ceiling=self.revision_ceiling) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  self.known_revs.set(key, next_rev)
  let seq = self.next_edit_seq
  self.next_edit_seq = self.next_edit_seq + 1UL
  let prev_in_flight = match self.pending.get(key) {
    Some(prev) => prev.in_flight_seq
    None => 0UL
  }
  let edit : PendingChunkEdit = {
    world_id: self.world_id,
    world_epoch: self.world_epoch,
    cx,
    cz,
    edit_seq: seq,
    in_flight_seq: prev_in_flight,
    conflict_blocked: false,
    permanently_failed: false,
    target_revision: next_rev,
    payload,
    retry_count: 0,
    next_retry_ms: now_ms,
    last_error: None,
  }
  self.pending.set(key, edit)
  Ok(edit)
}

///|
/// Returns all edits ready to dispatch once the store is open (`SWB3-043`).
/// Skips edits that are already in flight (`in_flight_seq > 0`), blocked on an
/// unresolved divergent conflict (`conflict_blocked == true`), or permanently
/// failed after exhausting retries (`permanently_failed == true`).
pub fn ChunkEditController::ready_edits(
  self : ChunkEditController,
  now_ms : Int64,
) -> Array[PendingChunkEdit] {
  let out : Array[PendingChunkEdit] = []
  if !self.store_open || self.writable_refused {
    return out
  }
  self.pending.each(fn(_k, edit) {
    if edit.world_epoch == self.world_epoch &&
      edit.in_flight_seq == 0UL &&
      !edit.conflict_blocked &&
      !edit.permanently_failed &&
      edit.next_retry_ms <= now_ms {
      out.push(edit)
    }
  })
  out
}

///|
/// Whether `(cx, cz)` must remain pinned in resident memory awaiting durable ack (`SWB3-046`).
pub fn ChunkEditController::is_chunk_pinned_dirty(
  self : ChunkEditController,
  cx : Int,
  cz : Int,
) -> Bool {
  self.pending.contains(chunk_coord_key(cx, cz))
}

///|
pub fn ChunkEditController::pending_count(self : ChunkEditController) -> Int {
  self.pending.length()
}

///|
/// Count of active pending edits excluding conflict-blocked and permanently failed edits,
/// so save/idle waiters never hang on unresolved conflicts or exhausted retries (`Audit P1-3`).
pub fn ChunkEditController::active_non_conflicted_pending_count(
  self : ChunkEditController,
) -> Int {
  let mut count = 0
  self.pending.each(fn(_k, edit) {
    if edit.world_epoch == self.world_epoch &&
      !edit.conflict_blocked &&
      !edit.permanently_failed {
      count = count + 1
    }
  })
  count
}

///|
pub fn ChunkEditController::conflict_count(self : ChunkEditController) -> Int {
  let seen : Map[String, Bool] = Map([])
  self.conflicts.each(fn(k, _v) { seen.set(k, true) })
  self.pending.each(fn(k, edit) {
    if edit.world_epoch == self.world_epoch && edit.conflict_blocked {
      seen.set(k, true)
    }
  })
  seen.length()
}

///|
pub fn ChunkEditController::has_conflicts(self : ChunkEditController) -> Bool {
  self.conflict_count() > 0
}

///|
pub fn ChunkEditController::terminal_failure_count(
  self : ChunkEditController,
) -> Int {
  let mut count = 0
  self.pending.each(fn(_k, edit) {
    if edit.world_epoch == self.world_epoch && edit.permanently_failed {
      count = count + 1
    }
  })
  count
}

///|
pub fn ChunkEditController::has_terminal_failures(
  self : ChunkEditController,
) -> Bool {
  self.terminal_failure_count() > 0
}

///|
/// Whether the UI must display the unsaved-world indicator (`SWB3-047`).
pub fn ChunkEditController::unsaved_indicator_visible(
  self : ChunkEditController,
) -> Bool {
  self.authority == UnsavedAuthority ||
  self.writable_refused ||
  self.has_conflicts() ||
  self.has_terminal_failures() ||
  (self.has_failed_write && self.pending.length() > 0)
}

///|
fn retry_backoff_ms(retry_count : Int) -> Int64 {
  if retry_count <= 1 {
    500L
  } else if retry_count == 2 {
    1500L
  } else {
    3000L
  }
}

///|
/// Reconciles a storage write outcome against pending edits (`SWB3-040`, `SWB3-042`, `SWB3-046`, `SWB3-047`).
/// If `attempted_seq` is provided (`> 0`) and a newer edit already superseded it,
/// returns `SupersededByNewerEdit` without dropping the newer edit's dirty pin or
/// letting stale edit bytes retry over newer edit bytes!
pub fn ChunkEditController::on_write_outcome(
  self : ChunkEditController,
  epoch : UInt64,
  cx : Int,
  cz : Int,
  attempted_rev : UInt64,
  outcome : ChunkWriteOutcome,
  now_ms : Int64,
  attempted_seq? : UInt64 = 0UL,
) -> EditReconcileAction {
  if epoch != self.world_epoch {
    return IgnoredStaleEpoch
  }
  let key = chunk_coord_key(cx, cz)
  // Clear matching in-flight slot now that this attempt settled
  match self.pending.get(key) {
    Some(cur) =>
      if attempted_seq == 0UL || cur.in_flight_seq == attempted_seq {
        cur.in_flight_seq = 0UL
      }
    None => ()
  }
  // Check if a newer edit superseded this in-flight attempt!
  if attempted_seq > 0UL {
    match self.pending.get(key) {
      Some(latest) if latest.edit_seq > attempted_seq => {
        match outcome {
          Durable(revision~, ..) | Unsaved(revision~, ..) => {
            let cur = self.known_revs.get(key).unwrap_or(0UL)
            if revision > cur {
              self.known_revs.set(key, revision)
            }
          }
          RejectedStale(durable_revision~) | RejectedConflict(durable_revision~) => {
            let cur = self.known_revs.get(key).unwrap_or(0UL)
            if durable_revision > cur {
              self.known_revs.set(key, durable_revision)
            }
          }
          Failed(_) => ()
        }
        return SupersededByNewerEdit(latest_seq=latest.edit_seq)
      }
      _ => ()
    }
  }
  match outcome {
    Durable(revision~, unchanged~) => {
      let cur_known = self.known_revs.get(key).unwrap_or(0UL)
      if revision > cur_known {
        self.known_revs.set(key, revision)
      }
      self.conflicts.remove(key)
      match self.pending.get(key) {
        Some(edit) =>
          if revision >= edit.target_revision || unchanged {
            self.pending.remove(key)
          }
        None => ()
      }
      if self.pending.length() == 0 {
        self.has_failed_write = false
      }
      AcknowledgedDurable(revision)
    }
    Unsaved(revision~, unchanged~) => {
      let cur_known = self.known_revs.get(key).unwrap_or(0UL)
      if revision > cur_known {
        self.known_revs.set(key, revision)
      }
      match self.pending.get(key) {
        Some(edit) =>
          if revision >= edit.target_revision || unchanged {
            self.pending.remove(key)
          }
        None => ()
      }
      AcknowledgedUnsaved(revision)
    }
    RejectedStale(durable_revision~) | RejectedConflict(durable_revision~) => {
      // NEVER silently bump revision and overwrite another tab's divergent disk edit!
      // Preserve the conflicting local edit (`conflict_blocked = true`), keep dirty pin
      // and unsaved indicator ON, and surface `PreserveDiskAndWarn` (`Audit P1-3`, `Audit P2-13`).
      let cur_known = self.known_revs.get(key).unwrap_or(0UL)
      if durable_revision > cur_known {
        self.known_revs.set(key, durable_revision)
      }
      self.has_failed_write = true
      match self.pending.get(key) {
        Some(edit) => {
          edit.conflict_blocked = true
          edit.last_error = Some("divergent_disk_conflict")
          edit.next_retry_ms = now_ms + 3000L
        }
        None => ()
      }
      let _ = attempted_rev
      PreserveDiskAndWarn(disk_revision=durable_revision)
    }
    Failed(err) => {
      self.has_failed_write = true
      let mut rc = 1
      let mut delay = 500L
      let mut exhausted = false
      match self.pending.get(key) {
        Some(edit) => {
          edit.retry_count = edit.retry_count + 1
          rc = edit.retry_count
          edit.last_error = Some(@debug.to_string(err))
          if rc >= MAX_RETRY_ATTEMPTS {
            edit.permanently_failed = true
            edit.in_flight_seq = 0UL
            exhausted = true
          } else {
            delay = retry_backoff_ms(rc)
            edit.next_retry_ms = now_ms + delay
          }
        }
        None => ()
      }
      if exhausted {
        TerminalFailure(err)
      } else {
        ScheduleBackoffRetry(delay_ms=delay, retry_count=rc)
      }
    }
  }
}
