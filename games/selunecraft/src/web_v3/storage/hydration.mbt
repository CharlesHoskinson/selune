///|
/// Pure-MoonBit OPFS/IDB hydration, reject-and-reconcile retry, dirty-residency pin,
/// and world-epoch fencing session (`SWB3-040`..`SWB3-047`, replaces `main.js` OPFS logic).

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
  ReconciledAndPersisted(UInt64, attempts~ : Int)
  PreservedDiskConflict(UInt64)
  DeferredRetry(delay_ms~ : Int64, retry_count~ : Int)
  QueuedWhileOpening
  PersistRefused(@jopfs.OpfsError)
  PersistIgnoredStaleEpoch
}

///|
pub struct V3HydrationSession[O, I] {
  priv store : V3RegionStore[O, I]
  priv ctrl : @jopfs.ChunkEditController
  priv max_reconcile_attempts : Int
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
pub fn[O, I] V3HydrationSession::unsaved_indicator_visible(
  self : V3HydrationSession[O, I],
) -> Bool {
  self.ctrl.unsaved_indicator_visible()
}

///|
/// Switches active world, advancing `world_epoch` and fencing all in-flight callbacks (`SWB3-043`).
pub fn[O, I] V3HydrationSession::switch_world(
  self : V3HydrationSession[O, I],
  world_id : String,
) -> UInt64 {
  self.ctrl.switch_world(world_id)
}

///|
/// Opens the active world's authoritative store and flushes pre-open edits once ready (`SWB3-043`..`SWB3-045`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::open_active_world(
  self : V3HydrationSession[O, I],
  now_ms : Int64,
  on_done : (Result[@jopfs.StorageAuthority, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  let my_epoch = self.ctrl.world_epoch()
  let wid = self.ctrl.world_id()
  self.store.open_world(wid, fn(res) {
    if !self.ctrl.on_store_opened(my_epoch, res) {
      return
    }
    match res {
      Ok(auth) => {
        // Flush any edits queued while store was opening (`SWB3-043`)
        let ready = self.ctrl.ready_edits(now_ms)
        for i = 0; i < ready.length(); i = i + 1 {
          let e = ready[i]
          let _ = self.dispatch_write_loop(
            my_epoch,
            e.world_id,
            e.cx,
            e.cz,
            e.target_revision,
            e.payload,
            now_ms,
            1,
            fn(_r) { () },
          )
        }
        on_done(Ok(auth))
      }
      Err(err) => on_done(Err(err))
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
fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::dispatch_write_loop(
  self : V3HydrationSession[O, I],
  my_epoch : UInt64,
  wid : String,
  cx : Int,
  cz : Int,
  rev : UInt64,
  payload : Bytes,
  now_ms : Int64,
  attempt : Int,
  on_done : (PersistResult) -> Unit,
) -> @jweb.AbortHandle {
  self.store.write_chunk(wid, cx, cz, rev, payload, fn(outcome) {
    if my_epoch != self.ctrl.world_epoch() {
      on_done(PersistIgnoredStaleEpoch)
      return
    }
    match
      self.ctrl.on_write_outcome(my_epoch, cx, cz, rev, outcome, now_ms) {
      IgnoredStaleEpoch => on_done(PersistIgnoredStaleEpoch)
      AcknowledgedDurable(durable_rev) =>
        if attempt > 1 {
          on_done(ReconciledAndPersisted(durable_rev, attempts=attempt))
        } else {
          on_done(PersistedDurable(durable_rev))
        }
      PreserveDiskAndWarn(disk_revision~) =>
        on_done(PreservedDiskConflict(disk_revision))
      ScheduleImmediateRetry(next_rev) =>
        if attempt < self.max_reconcile_attempts {
          let _ = self.dispatch_write_loop(
            my_epoch,
            wid,
            cx,
            cz,
            next_rev,
            payload,
            now_ms,
            attempt + 1,
            on_done,
          )
        } else {
          on_done(DeferredRetry(delay_ms=500L, retry_count=attempt))
        }
      ScheduleBackoffRetry(delay_ms~, retry_count~) =>
        on_done(DeferredRetry(delay_ms~, retry_count~))
    }
  })
}

///|
/// Persists a locally edited chunk with pre-open queuing, reject-and-reconcile retry,
/// un-hydrated disk conflict preservation, and dirty residency pinning (`SWB3-040`..`SWB3-047`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3HydrationSession::persist_edit(
  self : V3HydrationSession[O, I],
  cx : Int,
  cz : Int,
  payload : Bytes,
  now_ms : Int64,
  on_done : (PersistResult) -> Unit,
) -> @jweb.AbortHandle {
  match self.ctrl.record_edit(cx, cz, payload, now_ms) {
    Err(e) => {
      on_done(PersistRefused(e))
      @jweb.AbortHandle::noop()
    }
    Ok(edit) => {
      if !self.ctrl.is_store_open() {
        on_done(QueuedWhileOpening)
        return @jweb.AbortHandle::noop()
      }
      self.dispatch_write_loop(
        edit.world_epoch,
        edit.world_id,
        cx,
        cz,
        edit.target_revision,
        payload,
        now_ms,
        1,
        on_done,
      )
    }
  }
}

///|
/// Flushes any edits whose retry backoff timer has elapsed at `now_ms`.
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
      e.target_revision,
      e.payload,
      now_ms,
      1,
      fn(r) { on_each(e.cx, e.cz, r) },
    )
  }
  due.length()
}
