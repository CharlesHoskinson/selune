///|
/// SelûneCraft v3 IndexedDB chunk fallback, persisted world-authority metadata,
/// and migrated world metadata adapter (`SC3-A-013`, `SWB3-044`, `SC3-A-018`).

///|
pub struct IdbFallbackAdapter[I] {
  priv port : I
  priv mut opened : Bool
  priv mut available : Bool
  priv mut fail_next_authority_write : Bool
}

///|
pub fn[I] IdbFallbackAdapter::new(port : I) -> IdbFallbackAdapter[I] {
  { port, opened: false, available: true, fail_next_authority_write: false }
}

///|
pub fn[I] IdbFallbackAdapter::set_fail_next_authority_write(
  self : IdbFallbackAdapter[I],
  fail : Bool,
) -> Unit {
  self.fail_next_authority_write = fail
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
/// Reads the durably persisted `StorageAuthority` for `world_id` across reloads (`SWB3-044`, `SWB3-045`).
/// Returns `Ok(None)` ONLY when the key is genuinely absent; unrecognized or non-text
/// bytes return `Err(AuthorityMetadataMalformed(_))` (`Audit P0-1`, `Audit P2-6`).
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::read_persisted_authority(
  self : IdbFallbackAdapter[I],
  world_id : String,
  on_done : (Result[@jopfs.StorageAuthority?, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(
      Err(
        AuthorityMetadataUnavailable(
          "authority metadata store unavailable for " + world_id,
        ),
      ),
    )
    return @jweb.AbortHandle::noop()
  }
  let key = @jidb.StringKey("authority:" + world_id)
  let plan = @jidb.TxPlan::new(
    [@jidb.CHUNK_V3_PROBE_STORE_NAME],
    ReadOnly,
    [Get(store=@jidb.CHUNK_V3_PROBE_STORE_NAME, key~)],
  )
  @jidb.IndexedDbPort::run_tx(self.port, plan, fn(res) {
    match res {
      Err(e) => on_done(Err(IoFailure(@debug.to_string(e))))
      Ok(outcome) =>
        if outcome.results.length() > 0 {
          match outcome.results[0] {
            ValueResult(None) => on_done(Ok(None))
            ValueResult(Some(TextVal(tag))) =>
              match decode_storage_authority(tag) {
                Some(auth) => on_done(Ok(Some(auth)))
                None =>
                  on_done(
                    Err(
                      AuthorityMetadataMalformed(
                        "unrecognized persisted authority tag '" +
                        tag +
                        "' for world " +
                        world_id,
                      ),
                    ),
                  )
              }
            ValueResult(Some(_)) =>
              on_done(
                Err(
                  AuthorityMetadataMalformed(
                    "non-text persisted authority record for world " + world_id,
                  ),
                ),
              )
            _ =>
              on_done(
                Err(
                  AuthorityMetadataMalformed(
                    "unexpected persisted authority result for world " +
                    world_id,
                  ),
                ),
              )
          }
        } else {
          on_done(Ok(None))
        }
    }
  })
}

///|
/// Persists the chosen `StorageAuthority` for `world_id` so reloads never silently switch backends.
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::write_persisted_authority(
  self : IdbFallbackAdapter[I],
  world_id : String,
  auth : @jopfs.StorageAuthority,
  on_done : (Result[Unit, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.fail_next_authority_write {
    self.fail_next_authority_write = false
    on_done(
      Err(
        AuthorityMetadataUnavailable(
          "injected authority metadata write failure for " + world_id,
        ),
      ),
    )
    return @jweb.AbortHandle::noop()
  }
  if !self.available || !self.opened {
    on_done(
      Err(
        AuthorityMetadataUnavailable(
          "authority metadata store unavailable for " + world_id,
        ),
      ),
    )
    return @jweb.AbortHandle::noop()
  }
  let key = @jidb.StringKey("authority:" + world_id)
  let value = @jidb.TextVal(encode_storage_authority(auth))
  let plan = @jidb.TxPlan::new(
    [@jidb.CHUNK_V3_PROBE_STORE_NAME],
    ReadWrite,
    [Put(store=@jidb.CHUNK_V3_PROBE_STORE_NAME, key~, value~)],
    durability=StrictDurability,
  )
  @jidb.IndexedDbPort::run_tx(self.port, plan, fn(res) {
    match res {
      Ok(_) => on_done(Ok(()))
      Err(e) => on_done(Err(AuthorityMetadataUnavailable(@debug.to_string(e))))
    }
  })
}

///|
/// Stores a world metadata payload (migrated player/inventory/tod/moon/rev) durably in IDB.
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::write_meta_bytes(
  self : IdbFallbackAdapter[I],
  meta_key : String,
  bytes : Bytes,
  on_done : (Result[Unit, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(Err(AuthorityUnavailable("IndexedDB metadata store not open")))
    return @jweb.AbortHandle::noop()
  }
  let key = @jidb.StringKey("meta:" + meta_key)
  let plan = @jidb.TxPlan::new(
    [@jidb.CHUNK_V3_PROBE_STORE_NAME],
    ReadWrite,
    [Put(store=@jidb.CHUNK_V3_PROBE_STORE_NAME, key~, value=BytesVal(bytes))],
    durability=StrictDurability,
  )
  @jidb.IndexedDbPort::run_tx(self.port, plan, fn(res) {
    match res {
      Ok(_) => on_done(Ok(()))
      Err(e) => on_done(Err(IoFailure(@debug.to_string(e))))
    }
  })
}

///|
/// Reads a world metadata payload from IDB for fresh readback verification.
pub fn[I : @jidb.IndexedDbPort] IdbFallbackAdapter::read_meta_bytes(
  self : IdbFallbackAdapter[I],
  meta_key : String,
  on_done : (Result[Bytes?, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if !self.available || !self.opened {
    on_done(Err(AuthorityUnavailable("IndexedDB metadata store not open")))
    return @jweb.AbortHandle::noop()
  }
  let key = @jidb.StringKey("meta:" + meta_key)
  let plan = @jidb.TxPlan::new(
    [@jidb.CHUNK_V3_PROBE_STORE_NAME],
    ReadOnly,
    [Get(store=@jidb.CHUNK_V3_PROBE_STORE_NAME, key~)],
  )
  @jidb.IndexedDbPort::run_tx(self.port, plan, fn(res) {
    match res {
      Err(e) => on_done(Err(IoFailure(@debug.to_string(e))))
      Ok(outcome) =>
        if outcome.results.length() > 0 {
          match outcome.results[0] {
            ValueResult(Some(BytesVal(b))) => on_done(Ok(Some(b)))
            _ => on_done(Ok(None))
          }
        } else {
          on_done(Ok(None))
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
