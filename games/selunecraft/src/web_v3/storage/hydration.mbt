///|
/// Pure-MoonBit OPFS/IDB hydration, latest-edit-aware reject-and-reconcile retry,
/// conflict snapshot preservation, dirty-residency pin, in-flight drain, and
/// world-epoch fencing session (`SWB3-040`..`SWB3-047`, replaces `main.js` OPFS logic).

///|
#derive(Eq, @debug.Debug)
pub(all) enum HydrationResult {
  HydratedFromStorage(@jopfs.ChunkRecord)
  NeedsWorkerGeneration
  HydrationFailed(@jopfs.OpfsError)
  HydrationIgnoredStaleEpoch
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum PersistResult {
  PersistedDurable(UInt64)
  PersistedUnsaved(UInt64)
  ReconciledAndPersisted(UInt64, attempts~ : Int)
  PersistSuperseded
  PreservedDiskConflict(UInt64)
  DeferredRetry(delay_ms~ : Int64, retry_count~ : Int)
  PersistFailed(@jopfs.OpfsError)
  QueuedWhileOpening
  PersistRefused(@jopfs.OpfsError)
  PersistIgnoredStaleEpoch
}

///|
pub struct V3HydrationSession[O, I] {
  priv store : V3RegionStore[O, I]
  priv ctrl : @jopfs.ChunkEditController
  priv max_reconcile_attempts : Int
  priv queued_callbacks : Map[String, (UInt64, (PersistResult) -> Unit)]
}

///|
pub fn[O, I] V3HydrationSession::new(
  store : V3RegionStore[O, I],
  world_id : String,
  max_reconcile_attempts? : Int = 4,
) -> V3HydrationSession[O, I] {
  {
    store,
    ctrl: @jopfs.ChunkEditController::new(world_id),
    max_reconcile_attempts,
    queued_callbacks: Map([]),
  }
}

///|
pub fn[O, I] V3HydrationSession::world_id(
  self : V3HydrationSession[O, I],
) -> String {
  self.ctrl.world_id()
}

///|
pub fn[O, I] V3HydrationSession::world_epoch(
  self : V3HydrationSession[O, I],
) -> UInt64 {
  self.ctrl.world_epoch()
}

///|
pub fn[O, I] V3HydrationSession::authority(
  self : V3HydrationSession[O, I],
) -> @jopfs.StorageAuthority {
  self.ctrl.authority()
}

///|
pub fn[O, I] V3HydrationSession::is_store_open(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.is_store_open()
}

///|
pub fn[O, I] V3HydrationSession::is_writable_refused(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.is_writable_refused()
}

///|
pub fn[O, I] V3HydrationSession::is_chunk_pinned_dirty(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
) -> Bool {
  self.ctrl.is_chunk_pinned_dirty(cx, cz)
}

///|
pub fn[O, I] V3HydrationSession::pending_count(
  self : V3HydrationSession[O, I],
) -> Int {
  self.ctrl.pending_count()
}

///|
/// Authoritative count of active non-conflicted, non-terminally-failed pending edits (`Audit P1-3`).
pub fn[O, I] V3HydrationSession::active_non_conflicted_pending_count(
  self : V3HydrationSession[O, I],
) -> Int {
  self.ctrl.active_non_conflicted_pending_count()
}

///|
pub fn[O, I] V3HydrationSession::has_conflicts(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.has_conflicts()
}

///|
pub fn[O, I] V3HydrationSession::conflict_count(
  self : V3HydrationSession[O, I],
) -> Int {
  self.ctrl.conflict_count()
}

///|
pub fn[O, I] V3HydrationSession::has_terminal_failures(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.has_terminal_failures()
}

///|
pub fn[O, I] V3HydrationSession::terminal_failure_count(
  self : V3HydrationSession[O, I],
) -> Int {
  self.ctrl.terminal_failure_count()
}

///|
pub fn[O, I] V3HydrationSession::unsaved_indicator_visible(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.unsaved_indicator_visible()
}

///|
pub fn[O, I] V3HydrationSession::conflict_snapshot(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
) -> @jopfs.ConflictSnapshot? {
  self.ctrl.conflict_snapshot(cx, cz)
}

///|
pub fn[O, I] V3HydrationSession::in_flight_persist_count(
  self : V3HydrationSession[O, I],
) -> Int {
  self.ctrl.in_flight_persist_count()
}

///|
/// Invokes `cb` immediately if no persist is in flight, else once all in-flight
/// persists settle (call before `switch_world` so active edits flush cleanly).
pub fn[O, I] V3HydrationSession::when_persists_idle(
  self : V3HydrationSession[O, I],
  cb : () -> Unit,
) -> Unit {
  self.ctrl.when_persists_idle(cb)
}

///|
pub fn[O, I] V3HydrationSession::all_conflicts(
  self : V3HydrationSession[O, I],
) -> Array[@jopfs.ConflictSnapshot] {
  self.ctrl.all_conflicts()
}

///|
pub fn[O, I] V3HydrationSession::first_conflict(
  self : V3HydrationSession[O, I],
) -> @jopfs.ConflictSnapshot? {
  self.ctrl.first_conflict()
}

///|
/// Explicitly resolves a preserved divergent conflict by keeping durable disk bytes
/// and dropping the conflicting local edit (`Audit P1-3`, `Audit P2-13`).
/// Returns `Some((disk_revision, disk_payload))` so the live engine chunk can be re-hydrated & re-meshed.
pub fn[O, I] V3HydrationSession::resolve_conflict_keep_disk(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
) -> (UInt64, Bytes)? {
  self.ctrl.resolve_conflict_keep_disk(cx, cz)
}

///|
/// Explicitly resolves a preserved divergent conflict by advancing past the disk
/// revision and deliberately persisting `fresh_payload` (re-read from live engine,
/// NOT stale queued bytes!) at `disk_rev + 1` (`Audit P1-3`, `Audit P2-13`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::resolve_conflict_overwrite(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
  fresh_payload : Bytes,
  now_ms : Int64,
  on_done : (PersistResult) -> Unit,
) -> @jweb.AbortHandle {
  match self.ctrl.resolve_conflict_overwrite(cx, cz, fresh_payload, now_ms) {
    Err(e) => {
      on_done(PersistRefused(e))
      @jweb.AbortHandle::noop()
    }
    Ok(_) =>
      match self.ctrl.latest_pending_edit(cx, cz) {
        None => {
          on_done(PersistSuperseded)
          @jweb.AbortHandle::noop()
        }
        Some(edit) =>
          self.dispatch_write_loop(
            edit.world_epoch,
            edit.world_id,
            cx,
            cz,
            edit.edit_seq,
            now_ms,
            1,
            on_done,
          )
      }
  }
}

///|
pub fn[O, I] V3HydrationSession::is_edit_in_flight(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
) -> Bool {
  self.ctrl.is_edit_in_flight(cx, cz)
}

///|
/// Switches active world, advancing `world_epoch` and fencing all in-flight callbacks (`SWB3-043`).
pub fn[O, I] V3HydrationSession::switch_world(
  self : V3HydrationSession[O, I],
  world_id : String,
) -> UInt64 {
  let stale : Array[(PersistResult) -> Unit] = []
  self.queued_callbacks.each(fn(_k, pair) { stale.push(pair.1) })
  self.queued_callbacks.clear()
  let next_epoch = self.ctrl.switch_world(world_id)
  for i = 0; i < stale.length(); i = i + 1 {
    (stale[i])(PersistIgnoredStaleEpoch)
  }
  next_epoch
}

///|
/// Opens the active world's authoritative store and flushes pre-open edits once ready (`SWB3-043`..`SWB3-045`).
/// On `Err(err)`, marks all queued pre-open edits permanently failed and notifies their callbacks
/// so `active_non_conflicted_pending_count()` drops to `0` (`Audit P2-4`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::open_active_world(
  self : V3HydrationSession[O, I],
  now_ms : Int64,
  create_new? : Bool = false,
  migrate_legacy? : Bool = false,
  on_done : (Result[@jopfs.StorageAuthority, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  let my_epoch = self.ctrl.world_epoch()
  let wid = self.ctrl.world_id()
  self.store.open_world(wid, create_new~, migrate_legacy~, fn(res) {
    if !self.ctrl.on_store_opened(my_epoch, res) {
      return
    }
    match res {
      Ok(auth) => {
        let ready = self.ctrl.ready_edits(now_ms)
        for i = 0; i < ready.length(); i = i + 1 {
          let e = ready[i]
          let key = @jopfs.chunk_coord_key(e.cx, e.cz)
          let cb = match self.queued_callbacks.get(key) {
            Some((ep, f)) => {
              self.queued_callbacks.remove(key)
              if ep == my_epoch {
                f
              } else {
                fn(_r) { () }
              }
            }
            None => fn(_r) { () }
          }
          let _ = self.dispatch_write_loop(
            my_epoch,
            e.world_id,
            e.cx,
            e.cz,
            e.edit_seq,
            now_ms,
            1,
            cb,
          )
        }
        on_done(Ok(auth))
      }
      Err(err) => {
        let failed_cbs : Array[(PersistResult) -> Unit] = []
        let remove_keys : Array[String] = []
        self.queued_callbacks.each(fn(k, pair) {
          if pair.0 == my_epoch {
            failed_cbs.push(pair.1)
            remove_keys.push(k)
          }
        })
        for i = 0; i < remove_keys.length(); i = i + 1 {
          self.queued_callbacks.remove(remove_keys[i])
        }
        for i = 0; i < failed_cbs.length(); i = i + 1 {
          (failed_cbs[i])(PersistFailed(err))
        }
        on_done(Err(err))
      }
    }
  })
}

///|
/// Hydrates chunk `(cx, cz)` from authoritative storage before worker generation (`SWB3-055`, `SWB3-061`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::hydrate_chunk(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
  on_done : (HydrationResult) -> Unit,
) -> @jweb.AbortHandle {
  let my_epoch = self.ctrl.world_epoch()
  let wid = self.ctrl.world_id()
  self.store.read_chunk(wid, cx, cz, fn(res) {
    if my_epoch != self.ctrl.world_epoch() {
      on_done(HydrationIgnoredStaleEpoch)
      return
    }
    match res {
      Err(e) => on_done(HydrationFailed(e))
      Ok(Found(rec)) => {
        let _ = self.ctrl.mark_hydrated(my_epoch, cx, cz, rec.revision)
        on_done(HydratedFromStorage(rec))
      }
      Ok(Missing) => {
        let _ = self.ctrl.mark_hydrated(my_epoch, cx, cz, 0UL)
        on_done(NeedsWorkerGeneration)
      }
      Ok(Quarantined(_)) => {
        let _ = self.ctrl.mark_hydrated(my_epoch, cx, cz, 0UL)
        on_done(NeedsWorkerGeneration)
      }
    }
  })
}

///|
/// Dispatches a chunk persist using the LATEST pending edit bytes & revision.
/// - Marks the edit in-flight so `flush_due_retries` never re-dispatches an active
///   write (`Audit P1-8`).
/// - Drops superseded stale attempts (`edit_seq`) so edit A never overwrites edit B.
/// - On `RejectedConflict` OR `RejectedStale`, reads durable disk bytes FIRST:
///   - If disk bytes are already byte-identical, converges cleanly as `Durable(unchanged=true)`.
///   - If disk bytes differ, preserves `ConflictSnapshot` and surfaces `PreservedDiskConflict`
///     — NEVER silently increments revision and overwrites another tab's edit (`Audit P1-3`, `Audit P2-13`).
fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::dispatch_write_loop(
  self : V3HydrationSession[O, I],
  my_epoch : UInt64,
  wid : String,
  cx : Int,
  cz : Int,
  expected_seq : UInt64,
  now_ms : Int64,
  attempt : Int,
  on_done : (PersistResult) -> Unit,
) -> @jweb.AbortHandle {
  if my_epoch != self.ctrl.world_epoch() {
    on_done(PersistIgnoredStaleEpoch)
    return @jweb.AbortHandle::noop()
  }
  // Always re-read the LATEST pending edit before issuing a write!
  let latest = match self.ctrl.latest_pending_edit(cx, cz) {
    None => {
      on_done(PersistSuperseded)
      return @jweb.AbortHandle::noop()
    }
    Some(e) =>
      if e.edit_seq > expected_seq {
        // Newer edit B already superseded this stale attempt for edit A -> drop A!
        on_done(PersistSuperseded)
        return @jweb.AbortHandle::noop()
      } else if e.in_flight_seq == e.edit_seq {
        // Already in-flight for this exact edit_seq -> avoid duplicate storm (`Audit P1-8`).
        on_done(PersistSuperseded)
        return @jweb.AbortHandle::noop()
      } else {
        e
      }
  }
  let rev = latest.target_revision
  let payload = latest.payload
  let seq = latest.edit_seq
  self.ctrl.set_edit_in_flight(cx, cz, seq)
  self.ctrl.begin_persist_inflight()
  let finish = fn(r : PersistResult) {
    self.ctrl.end_persist_inflight()
    on_done(r)
  }
  let reconcile_outcome = fn(outcome : @jopfs.ChunkWriteOutcome) {
    if my_epoch != self.ctrl.world_epoch() {
      finish(PersistIgnoredStaleEpoch)
      return
    }
    match
      self.ctrl.on_write_outcome(
        my_epoch,
        cx,
        cz,
        rev,
        outcome,
        now_ms,
        attempted_seq=seq,
      ) {
      IgnoredStaleEpoch => finish(PersistIgnoredStaleEpoch)
      SupersededByNewerEdit(..) => finish(PersistSuperseded)
      AcknowledgedDurable(durable_rev) =>
        if attempt > 1 {
          finish(ReconciledAndPersisted(durable_rev, attempts=attempt))
        } else {
          finish(PersistedDurable(durable_rev))
        }
      AcknowledgedUnsaved(mem_rev) => finish(PersistedUnsaved(mem_rev))
      PreserveDiskAndWarn(disk_revision~) =>
        finish(PreservedDiskConflict(disk_revision))
      ScheduleImmediateRetry(_) =>
        if attempt < self.max_reconcile_attempts {
          // End current in-flight slot before launching recursive retry slot
          self.ctrl.end_persist_inflight()
          let _ = self.dispatch_write_loop(
            my_epoch,
            wid,
            cx,
            cz,
            seq,
            now_ms,
            attempt + 1,
            on_done,
          )
        } else {
          finish(DeferredRetry(delay_ms=500L, retry_count=attempt))
        }
      ScheduleBackoffRetry(delay_ms~, retry_count~) =>
        finish(DeferredRetry(delay_ms~, retry_count~))
      TerminalFailure(err) => finish(PersistFailed(err))
    }
  }
  self.store.write_chunk(wid, cx, cz, rev, payload, fn(outcome) {
    if my_epoch != self.ctrl.world_epoch() {
      finish(PersistIgnoredStaleEpoch)
      return
    }
    match outcome {
      RejectedConflict(durable_revision=drev)
      | RejectedStale(durable_revision=drev) => {
        let is_conflict = outcome is RejectedConflict(..)
        // If superseded by a newer edit already, do not clobber conflict state with stale attempt
        match self.ctrl.latest_pending_edit(cx, cz) {
          Some(cur) if cur.edit_seq > seq => {
            reconcile_outcome(outcome)
            return
          }
          _ => ()
        }
        // Read durable disk bytes FIRST and preserve ConflictSnapshot (`Audit P1-3`, `Audit P2-13`)!
        let _ = self.store.read_chunk(wid, cx, cz, fn(rres) {
          if my_epoch != self.ctrl.world_epoch() {
            finish(PersistIgnoredStaleEpoch)
            return
          }
          match self.ctrl.latest_pending_edit(cx, cz) {
            Some(cur) if cur.edit_seq > seq => {
              reconcile_outcome(outcome)
              return
            }
            _ => ()
          }
          match rres {
            Ok(Found(disk_rec)) => {
              let cur_local = match self.ctrl.latest_pending_edit(cx, cz) {
                Some(e) => e.payload
                None => payload
              }
              self.ctrl.record_conflict_snapshot({
                cx,
                cz,
                disk_revision: disk_rec.revision,
                disk_payload: disk_rec.payload,
                local_payload: cur_local,
              })
              // Only converge silently if disk ALREADY holds byte-identical bytes!
              // Divergent disk bytes MUST be preserved as `PreservedDiskConflict`.
              if @jopfs.bytes_equal(disk_rec.payload, cur_local) {
                reconcile_outcome(
                  Durable(revision=disk_rec.revision, unchanged=true),
                )
              } else if is_conflict {
                reconcile_outcome(
                  RejectedConflict(durable_revision=disk_rec.revision),
                )
              } else {
                reconcile_outcome(
                  RejectedStale(durable_revision=disk_rec.revision),
                )
              }
            }
            _ =>
              if is_conflict {
                reconcile_outcome(RejectedConflict(durable_revision=drev))
              } else {
                reconcile_outcome(RejectedStale(durable_revision=drev))
              }
          }
        })
      }
      other => reconcile_outcome(other)
    }
  })
}

///|
/// Persists a locally edited chunk with pre-open queuing, latest-edit-aware retry,
/// conflict snapshot reconciliation, and dirty residency pinning (`SWB3-040`..`SWB3-047`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::persist_edit(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
  payload : Bytes,
  now_ms : Int64,
  on_done : (PersistResult) -> Unit,
) -> @jweb.AbortHandle {
  match self.ctrl.record_edit(cx, cz, payload, now_ms) {
    Err(ConflictPreserved(disk_rev)) => {
      on_done(PreservedDiskConflict(disk_rev))
      @jweb.AbortHandle::noop()
    }
    Err(e) => {
      on_done(PersistRefused(e))
      @jweb.AbortHandle::noop()
    }
    Ok(edit) => {
      if !self.ctrl.is_store_open() {
        let key = @jopfs.chunk_coord_key(cx, cz)
        match self.queued_callbacks.get(key) {
          Some((prev_ep, prev_cb)) =>
            if prev_ep == edit.world_epoch {
              prev_cb(PersistSuperseded)
            }
          None => ()
        }
        self.queued_callbacks.set(key, (edit.world_epoch, on_done))
        on_done(QueuedWhileOpening)
        return @jweb.AbortHandle::noop()
      }
      self.dispatch_write_loop(
        edit.world_epoch,
        edit.world_id,
        cx,
        cz,
        edit.edit_seq,
        now_ms,
        1,
        on_done,
      )
    }
  }
}

///|
/// Flushes any edits whose retry backoff timer has elapsed at `now_ms`,
/// always re-reading the LATEST pending edit bytes & revision!
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::flush_due_retries(
  self : V3HydrationSession[O, I],
  now_ms : Int64,
  on_each : (Int, Int, PersistResult) -> Unit,
) -> Int {
  let due = self.ctrl.ready_edits(now_ms)
  let my_epoch = self.ctrl.world_epoch()
  for i = 0; i < due.length(); i = i + 1 {
    let e = due[i]
    let _ = self.dispatch_write_loop(
      my_epoch,
      e.world_id,
      e.cx,
      e.cz,
      e.edit_seq,
      now_ms,
      1,
      fn(r) { on_each(e.cx, e.cz, r) },
    )
  }
  due.length()
}
