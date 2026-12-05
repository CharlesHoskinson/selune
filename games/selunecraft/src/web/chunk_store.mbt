///|
/// Authoritative per-world chunk storage with OPFS region files, IndexedDB fallback,
/// unsaved-world marking, retry queuing, stale/conflict revision checks, and
/// per-(world, chunk) serialized validate-and-publish publication
/// (`SC3-A-013`, `SC3-A-014`, `SC3-A-015`, `SC3-A-021`, `SC3-A-022`, `SC3-A-024`, `SC3-A-025`).

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct StoreChunkKey {
  cx : Int32
  cz : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum Persistence {
  Opfs
  Idb
  Unsaved
}

///|
#derive(Eq, Debug)
pub(all) enum WriteResult {
  Durable
  RejectedStale
  RejectedConflict
  Failed(String)
}

///|
#derive(Eq, Debug)
pub(all) struct DurableChunkRecord {
  world_id : String
  key : StoreChunkKey
  rev : Int64
  format_version : Int32
  generator_version : Int32
  bytes : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct QueuedChunkWrite {
  key : StoreChunkKey
  rev : Int64
  format_version : Int32
  generator_version : Int32
  bytes : Bytes
  last_error : String
}

///|
#derive(Eq, Debug)
pub(all) struct WriteTicket {
  id : Int64
  world_id : String
  key : StoreChunkKey
  rev : Int64
  format_version : Int32
  generator_version : Int32
  bytes : Bytes
  prelim_ok : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum WriteStepOutcome {
  Completed(WriteResult)
  Waiting(WriteTicket)
}

///|
/// Transactional IndexedDB chunk backend (`SC3-A-013`).
/// Records only become visible on reload when transactions commit (`auto_commit = true`).
pub struct IdbChunkStore {
  priv committed : Map[(String, StoreChunkKey), DurableChunkRecord]
  priv uncommitted : Map[(String, StoreChunkKey), DurableChunkRecord]
  priv mut write_attempts : Int32
  priv mut fail_next_write : String?
  priv mut auto_commit : Bool
}

///|
pub fn IdbChunkStore::new() -> IdbChunkStore {
  {
    committed: Map([]),
    uncommitted: Map([]),
    write_attempts: 0,
    fail_next_write: None,
    auto_commit: true,
  }
}

///|
pub fn IdbChunkStore::set_fail_next_write(
  self : IdbChunkStore,
  err : String?,
) -> Unit {
  self.fail_next_write = err
}

///|
/// Controls whether transactions commit (`true`, default) or stay uncommitted
/// (`false`, for negative-control testing of uncommitted IDB writes).
pub fn IdbChunkStore::set_auto_commit(
  self : IdbChunkStore,
  commit : Bool,
) -> Unit {
  self.auto_commit = commit
}

///|
pub fn IdbChunkStore::write_tx(
  self : IdbChunkStore,
  world : String,
  key : StoreChunkKey,
  rev : Int64,
  format_version : Int32,
  generator_version : Int32,
  bytes : Bytes,
) -> Result[Unit, String] {
  self.write_attempts = self.write_attempts + 1
  match self.fail_next_write {
    Some(err) => {
      self.fail_next_write = None
      return Err(err)
    }
    None => ()
  }
  let rec : DurableChunkRecord = {
    world_id: world,
    key,
    rev,
    format_version,
    generator_version,
    bytes,
  }
  if self.auto_commit {
    self.committed.set((world, key), rec)
  } else {
    self.uncommitted.set((world, key), rec)
  }
  Ok(())
}

///|
pub fn IdbChunkStore::read(
  self : IdbChunkStore,
  world : String,
  key : StoreChunkKey,
) -> DurableChunkRecord? {
  self.committed.get((world, key))
}

///|
pub fn IdbChunkStore::all_for_world(
  self : IdbChunkStore,
  world : String,
) -> Array[DurableChunkRecord] {
  let out : Array[DurableChunkRecord] = []
  for pair in self.committed {
    let ((w, _), rec) = pair
    if w == world {
      out.push(rec)
    }
  }
  out
}

///|
pub fn IdbChunkStore::write_count(self : IdbChunkStore) -> Int32 {
  self.write_attempts
}

///|
pub fn IdbChunkStore::committed_count(
  self : IdbChunkStore,
  world : String,
) -> Int32 {
  let mut count : Int32 = 0
  for pair in self.committed {
    if pair.0.0 == world {
      count = count + 1
    }
  }
  count
}

///|
/// Authoritative per-world chunk store enforcing single-authority pinning,
/// serialized per-(world, chunk) validate-and-publish, stale/conflict detection,
/// retry queuing, and unsaved-world signaling.
pub struct ChunkStore {
  world_id : String
  authority : Persistence
  priv opfs : OpfsRegionStore?
  priv idb : IdbChunkStore?
  priv durable : Map[StoreChunkKey, DurableChunkRecord]
  priv retries : Map[StoreChunkKey, QueuedChunkWrite]
  priv lock_holder : Map[(String, StoreChunkKey), Int64]
  priv waiters : Map[(String, StoreChunkKey), Array[WriteTicket]]
  priv paused_keys : Map[StoreChunkKey, Bool]
  priv paused_tickets : Map[StoreChunkKey, WriteTicket]
  priv aborted_tickets : Map[Int64, Bool]
  priv published_revs : Map[StoreChunkKey, Array[Int64]]
  priv mut next_ticket_id : Int64
  priv mut fail_next_write : String?
  priv mut disconnected : Bool
}

///|
fn hydrate_from_backend(
  world_id : String,
  authority : Persistence,
  opfs : OpfsRegionStore?,
  idb : IdbChunkStore?,
) -> Map[StoreChunkKey, DurableChunkRecord] {
  let durable : Map[StoreChunkKey, DurableChunkRecord] = Map([])
  match authority {
    Opfs =>
      match opfs {
        Some(store) => {
          let _ = store.reload_from_files()
          for entry in store.all_entries() {
            durable.set(entry.key, {
              world_id,
              key: entry.key,
              rev: entry.rev,
              format_version: entry.format_version,
              generator_version: entry.generator_version,
              bytes: entry.bytes,
            })
          }
        }
        None => ()
      }
    Idb =>
      match idb {
        Some(store) =>
          for rec in store.all_for_world(world_id) {
            durable.set(rec.key, rec)
          }
        None => ()
      }
    Unsaved => ()
  }
  durable
}

///|
fn make_chunk_store(
  world_id : String,
  authority : Persistence,
  opfs : OpfsRegionStore?,
  idb : IdbChunkStore?,
) -> ChunkStore {
  let durable = hydrate_from_backend(world_id, authority, opfs, idb)
  {
    world_id,
    authority,
    opfs,
    idb,
    durable,
    retries: Map([]),
    lock_holder: Map([]),
    waiters: Map([]),
    paused_keys: Map([]),
    paused_tickets: Map([]),
    aborted_tickets: Map([]),
    published_revs: Map([]),
    next_ticket_id: 1L,
    fail_next_write: None,
    disconnected: false,
  }
}

///|
/// Creates a brand-new world store, choosing the permanent authoritative backend:
/// `Opfs` when available, otherwise `Idb` (`SC3-A-013`), otherwise `Unsaved` (`SC3-A-015`).
pub fn ChunkStore::create_with_backends(
  world_id : String,
  opfs_avail : Bool,
  idb_avail : Bool,
  opfs : OpfsRegionStore?,
  idb : IdbChunkStore?,
) -> ChunkStore {
  if opfs_avail {
    let backend = match opfs {
      Some(s) => s
      None => OpfsRegionStore::new(world_id)
    }
    make_chunk_store(world_id, Opfs, Some(backend), None)
  } else if idb_avail {
    let backend = match idb {
      Some(s) => s
      None => IdbChunkStore::new()
    }
    make_chunk_store(world_id, Idb, None, Some(backend))
  } else {
    make_chunk_store(world_id, Unsaved, None, None)
  }
}

///|
/// Creates a brand-new world store with default in-memory backend instances.
pub fn ChunkStore::create(
  world_id : String,
  opfs_avail : Bool,
  idb_avail : Bool,
) -> ChunkStore {
  ChunkStore::create_with_backends(world_id, opfs_avail, idb_avail, None, None)
}

///|
/// Opens an existing world with its pinned `authority` and attached backends.
/// Never switches an existing world's authoritative backend (`SC3-A-021`, `SC3-A-013`).
pub fn ChunkStore::open_with_backends(
  world_id : String,
  authority : Persistence,
  opfs_avail : Bool,
  idb_avail : Bool,
  opfs : OpfsRegionStore?,
  idb : IdbChunkStore?,
) -> Result[ChunkStore, String] {
  match authority {
    Opfs =>
      if !opfs_avail {
        Err(
          "world save unavailable: authoritative OPFS backend is not available for " +
          world_id,
        )
      } else {
        let backend = match opfs {
          Some(s) => s
          None => OpfsRegionStore::new(world_id)
        }
        Ok(make_chunk_store(world_id, Opfs, Some(backend), None))
      }
    Idb =>
      if !idb_avail {
        Err(
          "world save unavailable: authoritative IndexedDB backend is not available for " +
          world_id,
        )
      } else {
        let backend = match idb {
          Some(s) => s
          None => IdbChunkStore::new()
        }
        Ok(make_chunk_store(world_id, Idb, None, Some(backend)))
      }
    Unsaved => Ok(make_chunk_store(world_id, Unsaved, None, None))
  }
}

///|
/// Opens an existing world with its pinned `authority`.
/// Never switches an authoritative backend once chosen (`SC3-A-021`).
pub fn ChunkStore::open(
  world_id : String,
  authority : Persistence,
  opfs_avail : Bool,
  idb_avail : Bool,
) -> Result[ChunkStore, String] {
  ChunkStore::open_with_backends(
    world_id,
    authority,
    opfs_avail,
    idb_avail,
    None,
    None,
  )
}

///|
pub fn ChunkStore::persistence(self : ChunkStore) -> Persistence {
  self.authority
}

///|
pub fn ChunkStore::world_id(self : ChunkStore) -> String {
  self.world_id
}

///|
pub fn ChunkStore::is_unsaved(self : ChunkStore) -> Bool {
  self.authority == Unsaved
}

///|
/// Save-menu status message (`SC3-A-015`).
pub fn ChunkStore::save_menu_status(self : ChunkStore) -> String {
  match self.authority {
    Opfs => "Saved in OPFS region files"
    Idb => "Saved in IndexedDB"
    Unsaved => "Unsaved world: nothing is stored"
  }
}

///|
pub fn ChunkStore::stored_chunk_count(self : ChunkStore) -> Int32 {
  if self.authority == Unsaved {
    0
  } else {
    self.durable.length()
  }
}

///|
pub fn ChunkStore::durable_revision(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Int64 {
  match self.durable.get(key) {
    Some(rec) => rec.rev
    None => 0L
  }
}

///|
pub fn ChunkStore::read(
  self : ChunkStore,
  key : StoreChunkKey,
) -> DurableChunkRecord? {
  self.durable.get(key)
}

///|
pub fn ChunkStore::set_fail_next_write(
  self : ChunkStore,
  err : String?,
) -> Unit {
  self.fail_next_write = err
}

///|
pub fn ChunkStore::set_disconnected(
  self : ChunkStore,
  disconnected : Bool,
) -> Unit {
  self.disconnected = disconnected
}

///|
pub fn ChunkStore::pause_after_validation(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Unit {
  self.paused_keys.set(key, true)
}

///|
pub fn ChunkStore::resume_after_validation(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Unit {
  self.paused_keys.remove(key)
  match self.paused_tickets.get(key) {
    Some(ticket) => {
      self.paused_tickets.remove(key)
      let _ = self.finish_serialized_step(ticket)
    }
    None => ()
  }
}

///|
pub fn ChunkStore::paused_ticket(
  self : ChunkStore,
  key : StoreChunkKey,
) -> WriteTicket? {
  self.paused_tickets.get(key)
}

///|
pub fn ChunkStore::is_locked(self : ChunkStore, key : StoreChunkKey) -> Bool {
  self.lock_holder.get((self.world_id, key)) is Some(_)
}

///|
pub fn ChunkStore::waiter_count(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Int32 {
  match self.waiters.get((self.world_id, key)) {
    Some(q) => q.length()
    None => 0
  }
}

///|
pub fn ChunkStore::publish_log(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Array[Int64] {
  match self.published_revs.get(key) {
    Some(xs) => xs.copy()
    None => []
  }
}

///|
pub fn ChunkStore::retry_queue(self : ChunkStore) -> Array[QueuedChunkWrite] {
  let out : Array[QueuedChunkWrite] = []
  for pair in self.retries {
    out.push(pair.1)
  }
  out
}

///|
pub fn ChunkStore::retry_queue_len(self : ChunkStore) -> Int32 {
  self.retries.length()
}

///|
pub fn ChunkStore::has_pending_retry(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Bool {
  self.retries.get(key) is Some(_)
}

///|
fn ChunkStore::enqueue_retry(
  self : ChunkStore,
  ticket : WriteTicket,
  err : String,
) -> Unit {
  match self.retries.get(ticket.key) {
    Some(existing) if existing.rev > ticket.rev => ()
    _ =>
      self.retries.set(ticket.key, {
        key: ticket.key,
        rev: ticket.rev,
        format_version: ticket.format_version,
        generator_version: ticket.generator_version,
        bytes: ticket.bytes,
        last_error: err,
      })
  }
}

///|
fn ChunkStore::record_publish(
  self : ChunkStore,
  key : StoreChunkKey,
  rev : Int64,
) -> Unit {
  match self.published_revs.get(key) {
    Some(xs) => xs.push(rev)
    None => self.published_revs.set(key, [rev])
  }
}

///|
/// Validates revision ordering and same-revision byte equality against the
/// current durable record (`SC3-A-022`, `SC3-A-025`).
/// Returns `None` when the write should proceed to durable publication, or
/// `Some(result)` when validation settles immediately (`Durable`, `RejectedStale`,
/// or `RejectedConflict`).
fn ChunkStore::validate_against_durable(
  self : ChunkStore,
  key : StoreChunkKey,
  rev : Int64,
  bytes : Bytes,
) -> WriteResult? {
  if rev <= 0L {
    return Some(RejectedStale)
  }
  match self.durable.get(key) {
    None => None
    Some(cur) =>
      if rev < cur.rev {
        Some(RejectedStale)
      } else if rev == cur.rev {
        if bytes == cur.bytes {
          Some(Durable)
        } else {
          Some(RejectedConflict)
        }
      } else {
        None
      }
  }
}

///|
fn ChunkStore::write_to_authoritative_backend(
  self : ChunkStore,
  ticket : WriteTicket,
) -> Result[Unit, String] {
  if self.disconnected {
    return Err("storage backend disconnected")
  }
  match self.fail_next_write {
    Some(err) => {
      self.fail_next_write = None
      return Err(err)
    }
    None => ()
  }
  match self.authority {
    Opfs =>
      match self.opfs {
        Some(store) =>
          store.write_chunk(
            ticket.key,
            ticket.rev,
            ticket.format_version,
            ticket.generator_version,
            ticket.bytes,
          )
        None => Err("OPFS backend handle missing")
      }
    Idb =>
      match self.idb {
        Some(store) =>
          store.write_tx(
            self.world_id,
            ticket.key,
            ticket.rev,
            ticket.format_version,
            ticket.generator_version,
            ticket.bytes,
          )
        None => Err("IndexedDB backend handle missing")
      }
    Unsaved => Err("unsaved world: no persistent storage backend available")
  }
}

///|
/// Executes the critical-section validate-and-publish body while the caller
/// holds `self.lock_holder[(self.world_id, ticket.key)] == ticket.id`.
fn ChunkStore::execute_locked_validate_and_publish(
  self : ChunkStore,
  ticket : WriteTicket,
) -> WriteResult {
  if self.aborted_tickets.get(ticket.id) is Some(true) {
    return RejectedStale
  }
  if self.authority == Unsaved {
    return Failed("unsaved world: no persistent storage backend available")
  }
  match self.validate_against_durable(ticket.key, ticket.rev, ticket.bytes) {
    Some(res) => {
      match res {
        Durable | RejectedStale =>
          match self.retries.get(ticket.key) {
            Some(q) if q.rev <= ticket.rev => self.retries.remove(ticket.key)
            _ => ()
          }
        _ => ()
      }
      return res
    }
    None => ()
  }
  match self.write_to_authoritative_backend(ticket) {
    Ok(_) => {
      let rec : DurableChunkRecord = {
        world_id: self.world_id,
        key: ticket.key,
        rev: ticket.rev,
        format_version: ticket.format_version,
        generator_version: ticket.generator_version,
        bytes: ticket.bytes,
      }
      self.durable.set(ticket.key, rec)
      self.record_publish(ticket.key, ticket.rev)
      match self.retries.get(ticket.key) {
        Some(q) if q.rev <= ticket.rev => self.retries.remove(ticket.key)
        _ => ()
      }
      Durable
    }
    Err(err) => {
      self.enqueue_retry(ticket, err)
      Failed(err)
    }
  }
}

///|
fn ChunkStore::drain_waiters(
  self : ChunkStore,
  key : StoreChunkKey,
) -> Array[(Int64, WriteResult)] {
  let outcomes : Array[(Int64, WriteResult)] = []
  let lock_key = (self.world_id, key)
  while true {
    if self.lock_holder.get(lock_key) is Some(_) {
      break
    }
    match self.waiters.get(lock_key) {
      None => break
      Some(queue) =>
        if queue.is_empty() {
          self.waiters.remove(lock_key)
          break
        } else {
          let next = queue.remove(0)
          self.lock_holder.set(lock_key, next.id)
          let res = self.execute_locked_validate_and_publish(next)
          self.lock_holder.remove(lock_key)
          outcomes.push((next.id, res))
        }
    }
  }
  outcomes
}

///|
/// Performs preliminary (unlocked) checks and returns a `WriteTicket` staged
/// *before* entering the serialized validate-and-publish step (`SC3-A-024` case A).
pub fn ChunkStore::begin_write(
  self : ChunkStore,
  key : StoreChunkKey,
  rev : Int64,
  bytes : Bytes,
  format_version? : Int32 = 1,
  generator_version? : Int32 = 1,
) -> WriteTicket {
  let id = self.next_ticket_id
  self.next_ticket_id = id + 1L
  let prelim_ok = match self.validate_against_durable(key, rev, bytes) {
    None => true
    Some(Durable) => true
    _ => false
  }
  {
    id,
    world_id: self.world_id,
    key,
    rev,
    format_version,
    generator_version,
    bytes,
    prelim_ok,
  }
}

///|
/// Enters the per-`(world, chunk)` serialized validate-and-publish step for
/// `ticket`, acquires the lock, validates inside the lock, and pauses *inside*
/// the critical section until `finish_serialized_step` or `abort_serialized_step`
/// is called (`SC3-A-024` case B).
pub fn ChunkStore::enter_serialized_step(
  self : ChunkStore,
  ticket : WriteTicket,
) -> Result[Bool, WriteResult] {
  if self.aborted_tickets.get(ticket.id) is Some(true) {
    return Err(RejectedStale)
  }
  let lock_key = (self.world_id, ticket.key)
  if self.lock_holder.get(lock_key) is Some(_) {
    return Err(Failed("chunk lock already held by another in-flight write"))
  }
  self.lock_holder.set(lock_key, ticket.id)
  if self.authority == Unsaved {
    self.lock_holder.remove(lock_key)
    let _ = self.drain_waiters(ticket.key)
    return Err(Failed("unsaved world: no persistent storage backend available"))
  }
  match self.validate_against_durable(ticket.key, ticket.rev, ticket.bytes) {
    Some(settled) => {
      self.lock_holder.remove(lock_key)
      let _ = self.drain_waiters(ticket.key)
      Err(settled)
    }
    None => Ok(true)
  }
}

///|
/// Completes a `ticket` currently paused inside the serialized critical section,
/// publishes it, releases the lock, and executes any queued overlapping writes
/// in serialized order (`SC3-A-024` case B wait path).
pub fn ChunkStore::finish_serialized_step(
  self : ChunkStore,
  ticket : WriteTicket,
) -> (WriteResult, Array[(Int64, WriteResult)]) {
  match self.paused_tickets.get(ticket.key) {
    Some(paused) if paused.id == ticket.id =>
      self.paused_tickets.remove(ticket.key)
    _ => ()
  }
  let lock_key = (self.world_id, ticket.key)
  match self.lock_holder.get(lock_key) {
    Some(holder) if holder == ticket.id => {
      let res = self.execute_locked_validate_and_publish(ticket)
      self.lock_holder.remove(lock_key)
      let drained = self.drain_waiters(ticket.key)
      (res, drained)
    }
    _ => (RejectedStale, [])
  }
}

///|
/// Aborts a `ticket` currently paused inside the serialized critical section
/// without publishing, releases the lock, and immediately executes waiting writes
/// (`SC3-A-024` case B abort path).
pub fn ChunkStore::abort_serialized_step(
  self : ChunkStore,
  ticket : WriteTicket,
) -> Array[(Int64, WriteResult)] {
  self.aborted_tickets.set(ticket.id, true)
  match self.paused_tickets.get(ticket.key) {
    Some(paused) if paused.id == ticket.id =>
      self.paused_tickets.remove(ticket.key)
    _ => ()
  }
  let lock_key = (self.world_id, ticket.key)
  match self.lock_holder.get(lock_key) {
    Some(holder) if holder == ticket.id => {
      self.lock_holder.remove(lock_key)
      self.drain_waiters(ticket.key)
    }
    _ => []
  }
}

///|
/// Commits a previously staged `ticket` by entering the per-`(world, chunk)`
/// serialized validate-and-publish step, re-validating against the current
/// durable revision, and publishing atomically (`SC3-A-024` case A).
pub fn ChunkStore::commit_staged(
  self : ChunkStore,
  ticket : WriteTicket,
) -> WriteResult {
  if self.aborted_tickets.get(ticket.id) is Some(true) {
    return RejectedStale
  }
  if self.authority == Unsaved {
    return Failed("unsaved world: no persistent storage backend available")
  }
  let lock_key = (self.world_id, ticket.key)
  if self.lock_holder.get(lock_key) is Some(_) {
    let err = "chunk lock held by in-flight write"
    self.enqueue_retry(ticket, err)
    return Failed(err)
  }
  self.lock_holder.set(lock_key, ticket.id)
  let res = self.execute_locked_validate_and_publish(ticket)
  self.lock_holder.remove(lock_key)
  let _ = self.drain_waiters(ticket.key)
  res
}

///|
/// Submits a write that may overlap an in-flight serialized write on `(world, key)`.
/// If the per-`(world, chunk)` lock is currently held, the write waits in the
/// serialized queue and returns `Waiting(ticket)`; otherwise it completes immediately.
pub fn ChunkStore::write_overlapping(
  self : ChunkStore,
  key : StoreChunkKey,
  rev : Int64,
  bytes : Bytes,
  format_version? : Int32 = 1,
  generator_version? : Int32 = 1,
) -> WriteStepOutcome {
  let ticket = self.begin_write(
    key,
    rev,
    bytes,
    format_version~,
    generator_version~,
  )
  let lock_key = (self.world_id, key)
  if self.lock_holder.get(lock_key) is Some(_) {
    match self.waiters.get(lock_key) {
      Some(q) => q.push(ticket)
      None => self.waiters.set(lock_key, [ticket])
    }
    Waiting(ticket)
  } else {
    Completed(self.commit_staged(ticket))
  }
}

///|
/// Standard serialized chunk write (`SC3-A-014`, `SC3-A-015`, `SC3-A-022`,
/// `SC3-A-024`, `SC3-A-025`).
pub fn ChunkStore::write(
  self : ChunkStore,
  key : StoreChunkKey,
  rev : Int64,
  bytes : Bytes,
  format_version? : Int32 = 1,
  generator_version? : Int32 = 1,
) -> WriteResult {
  let ticket = self.begin_write(
    key,
    rev,
    bytes,
    format_version~,
    generator_version~,
  )
  if self.paused_keys.get(key) is Some(true) {
    match self.enter_serialized_step(ticket) {
      Ok(_) => {
        self.paused_tickets.set(key, ticket)
        Failed("write paused inside serialized step")
      }
      Err(res) => {
        match res {
          Failed(err) if self.authority != Unsaved =>
            self.enqueue_retry(ticket, err)
          _ => ()
        }
        res
      }
    }
  } else {
    self.commit_staged(ticket)
  }
}

///|
/// Retries all queued failed writes (`SC3-A-014`).
/// Entries that become durable or are superseded by a newer durable revision
/// leave the queue; entries that fail again remain queued.
pub fn ChunkStore::retry_pending(
  self : ChunkStore,
) -> Array[(StoreChunkKey, WriteResult)] {
  let pending = self.retry_queue()
  let results : Array[(StoreChunkKey, WriteResult)] = []
  for item in pending {
    let res = self.write(
      item.key,
      item.rev,
      item.bytes,
      format_version=item.format_version,
      generator_version=item.generator_version,
    )
    results.push((item.key, res))
  }
  results
}
