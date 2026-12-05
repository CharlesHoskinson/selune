///|
/// SelûneCraft v3 IndexedDB chunk fallback adapter (`SC3-A-013`, `SWB3-044`).
/// Wraps `libs/jenevelle/idb/chunk_v3` so worlds created without OPFS persist
/// >= 1,024 chunks atomically with SHA-256 verification and fresh readback.

///|
pub struct IdbFallbackAdapter[I] {
  priv port : I
  priv mut opened : Bool
  priv mut available : Bool
}

///|
pub fn[I] IdbFallbackAdapter::new(port : I) -> IdbFallbackAdapter[I] {
  { port, opened: false, available: true }
}

///|
pub fn[I] IdbFallbackAdapter::set_available(
  self : IdbFallbackAdapter[I],
  available : Bool,
) -> Unit {
  self.available = available
}

///|
pub fn[I] IdbFallbackAdapter::is_available(
  self : IdbFallbackAdapter[I],
) -> Bool {
  self.available
}

///|
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::open_and_probe(
  self : IdbFallbackAdapter[I],
  probe_id : String,
  on_done : (Result[Unit, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available {
    on_done(Err(AuthorityUnavailable("IndexedDB fallback disabled/unavailable")))
    return @jweb.AbortHandle::noop()
  }
  let run_probe = fn() {
    let _ = @jidb.chunk_v3_probe_writable(self.port, probe_id, fn(pres) {
      match pres {
        Ok(_) => on_done(Ok(()))
        Err(e) => on_done(Err(AuthorityUnavailable(@debug.to_string(e))))
      }
    })
  }
  if self.opened {
    run_probe()
    return @jweb.AbortHandle::noop()
  }
  let schema = @jidb.chunk_v3_schema()
  @jidb.IndexedDbPort::open(self.port, schema, fn(_st) { () }, fn(res) {
    match res {
      Err(e) => on_done(Err(AuthorityUnavailable(@debug.to_string(e))))
      Ok(_) => {
        self.opened = true
        run_probe()
      }
    }
  })
}

///|
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::read_chunk(
  self : IdbFallbackAdapter[I],
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(Err(AuthorityUnavailable("IndexedDB fallback not open")))
    return @jweb.AbortHandle::noop()
  }
  @jidb.chunk_v3_read(self.port, world_id, cx, cz, fn(res) {
    match res {
      Err(e) => on_done(Err(IoFailure(@debug.to_string(e))))
      Ok(None) => on_done(Ok(Missing))
      Ok(Some(rec)) =>
        on_done(
          Ok(
            Found({
              cx: rec.cx,
              cz: rec.cz,
              revision: rec.revision,
              payload: rec.payload,
            }),
          ),
        )
    }
  })
}

///|
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::write_chunk(
  self : IdbFallbackAdapter[I],
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  on_done : (@jopfs.ChunkWriteOutcome) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(Failed(AuthorityUnavailable("IndexedDB fallback not open")))
    return @jweb.AbortHandle::noop()
  }
  @jidb.chunk_v3_write_atomic(self.port, world_id, cx, cz, revision, payload, fn(
    res,
  ) {
    match res {
      ChunkV3Durable(revision=r, unchanged=u) =>
        on_done(Durable(revision=r, unchanged=u))
      ChunkV3RejectedStale(durable_revision=d) =>
        on_done(RejectedStale(durable_revision=d))
      ChunkV3RejectedConflict(durable_revision=d) =>
        on_done(RejectedConflict(durable_revision=d))
      ChunkV3Failed(CommitReadbackFailed(reason~, ..)) =>
        on_done(Failed(ReadbackMismatch(reason)))
      ChunkV3Failed(e) => on_done(Failed(IoFailure(@debug.to_string(e))))
    }
  })
}

///|
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::count_all(
  self : IdbFallbackAdapter[I],
  on_done : (Result[Int, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(Err(AuthorityUnavailable("IndexedDB fallback not open")))
    return @jweb.AbortHandle::noop()
  }
  @jidb.chunk_v3_count_all(self.port, fn(res) {
    match res {
      Ok(n) => on_done(Ok(n))
      Err(e) => on_done(Err(IoFailure(@debug.to_string(e))))
    }
  })
}
