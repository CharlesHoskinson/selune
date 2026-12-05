///|
/// Unified SelûneCraft v3 Region Store (`SWB3-061`, `SWB3-033`..`SWB3-045`, `SC3-A-013`).
/// Persists chosen `StorageAuthority` per world across reloads (never silently
/// switching IDB->OPFS or OPFS->IDB) and returns `Unsaved` (never `Durable`) on
/// memory-only `UnsavedAuthority` worlds.

///|
pub struct V3RegionStore[O, I] {
  priv opfs : O
  priv idb : IdbFallbackAdapter[I]
  priv authorities : AuthorityRegistry
  priv mut active_world : String
  priv mut active_authority : @jopfs.StorageAuthority?
  priv unsaved_chunks : Map[String, @jopfs.ChunkRecord]
  priv mem_meta : Map[String, Bytes]
}

///|
pub fn[O, I] V3RegionStore::new(
  opfs : O,
  idb_port : I,
  authorities? : AuthorityRegistry = AuthorityRegistry::new(),
) -> V3RegionStore[O, I] {
  {
    opfs,
    idb: IdbFallbackAdapter::new(idb_port),
    authorities,
    active_world: "",
    active_authority: None,
    unsaved_chunks: {},
    mem_meta: {},
  }
}

///|
pub fn[O, I] V3RegionStore::set_idb_available(
  self : V3RegionStore[O, I],
  available : Bool,
) -> Unit {
  self.idb.set_available(available)
}

///|
pub fn[O, I] V3RegionStore::authority_for(
  self : V3RegionStore[O, I],
  world_id : String,
) -> @jopfs.StorageAuthority? {
  self.authorities.get(world_id)
}

///|
pub fn[O, I] V3RegionStore::active_world(
  self : V3RegionStore[O, I],
) -> String {
  self.active_world
}

///|
pub fn[O, I] V3RegionStore::active_authority(
  self : V3RegionStore[O, I],
) -> @jopfs.StorageAuthority? {
  self.active_authority
}

///|
/// Opens `world_id`:
/// 1. Opens/probes IDB and loads any persisted `StorageAuthority` for `world_id` across reloads.
/// 2. Probes OPFS (`open_world`) ONLY if authority is unset or recorded as `OpfsAuthority`.
/// 3. Validates against recorded authority (never silently switching IDB->OPFS or OPFS->IDB)
///    and durably persists newly chosen authority on creation (`SWB3-044`, `SWB3-045`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3RegionStore::open_world(
  self : V3RegionStore[O, I],
  world_id : String,
  on_done : (Result[@jopfs.StorageAuthority, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  self.active_world = world_id
  self.active_authority = None
  let finalize_choice = fn(opfs_ok : Bool, idb_ok : Bool) {
    match self.authorities.check_reopen(world_id, opfs_ok, idb_ok) {
      Err(e) => {
        self.active_authority = None
        on_done(Err(e))
      }
      Ok((chosen, is_new)) => {
        self.active_authority = Some(chosen)
        if is_new && idb_ok {
          let _ = self.idb.write_persisted_authority(world_id, chosen, fn(_w) {
            on_done(Ok(chosen))
          })
        } else {
          on_done(Ok(chosen))
        }
      }
    }
  }
  self.idb.open_and_probe("world:" + world_id, fn(idb_res) {
    let idb_ok = idb_res is Ok(_)
    let proceed_with_opfs = fn() {
      match self.authorities.get(world_id) {
        Some(IndexedDbAuthority) =>
          // World was created on IDB: NEVER silently switch to OPFS even if OPFS is now available!
          finalize_choice(false, idb_ok)
        Some(UnsavedAuthority) => finalize_choice(false, idb_ok)
        _ => {
          let _ = @jopfs.OpfsPort::open_world(self.opfs, world_id, fn(
            opfs_res,
          ) {
            let opfs_ok = match opfs_res {
              Ok(OpfsAuthority) => true
              _ => false
            }
            finalize_choice(opfs_ok, idb_ok)
          })
        }
      }
    }
    if idb_ok && self.authorities.get(world_id) is None {
      let _ = self.idb.read_persisted_authority(world_id, fn(persisted_res) {
        match persisted_res {
          Ok(Some(saved_auth)) =>
            self.authorities.hydrate_persisted(world_id, saved_auth)
          _ => ()
        }
        proceed_with_opfs()
      })
    } else {
      proceed_with_opfs()
    }
  })
}

///|
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3RegionStore::read_chunk(
  self : V3RegionStore[O, I],
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  match self.authorities.get(world_id) {
    Some(OpfsAuthority) =>
      @jopfs.OpfsPort::read_chunk(self.opfs, world_id, cx, cz, on_done)
    Some(IndexedDbAuthority) =>
      self.idb.read_chunk(world_id, cx, cz, on_done)
    Some(UnsavedAuthority) => {
      let key = world_id + ":" + @jopfs.chunk_coord_key(cx, cz)
      match self.unsaved_chunks.get(key) {
        Some(rec) => on_done(Ok(Found(rec)))
        None => on_done(Ok(Missing))
      }
      @jweb.AbortHandle::noop()
    }
    None => {
      on_done(Err(AuthorityUnavailable("world not opened: " + world_id)))
      @jweb.AbortHandle::noop()
    }
  }
}

///|
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3RegionStore::write_chunk(
  self : V3RegionStore[O, I],
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  require_canonical? : Bool = false,
  on_done : (@jopfs.ChunkWriteOutcome) -> Unit,
) -> @jweb.AbortHandle {
  if require_canonical && !@jopfs.is_canonical_sc3c_payload(payload) {
    on_done(
      Failed(
        CorruptRegion(
          "chunk payload failed canonical 24588-byte SC3C validation",
        ),
      ),
    )
    return @jweb.AbortHandle::noop()
  }
  match self.authorities.get(world_id) {
    Some(OpfsAuthority) =>
      @jopfs.OpfsPort::write_chunk(
        self.opfs,
        world_id,
        cx,
        cz,
        revision,
        payload,
        on_done,
      )
    Some(IndexedDbAuthority) =>
      self.idb.write_chunk(world_id, cx, cz, revision, payload, on_done)
    Some(UnsavedAuthority) => {
      // Memory-only `UnsavedAuthority` MUST return `Unsaved`, NEVER `Durable`!
      let key = world_id + ":" + @jopfs.chunk_coord_key(cx, cz)
      match self.unsaved_chunks.get(key) {
        Some(existing) =>
          if revision < existing.revision {
            on_done(RejectedStale(durable_revision=existing.revision))
          } else if revision == existing.revision {
            if @jopfs.bytes_equal(existing.payload, payload) {
              on_done(Unsaved(revision=existing.revision, unchanged=true))
            } else {
              on_done(RejectedConflict(durable_revision=existing.revision))
            }
          } else {
            self.unsaved_chunks.set(key, { cx, cz, revision, payload })
            on_done(Unsaved(revision~, unchanged=false))
          }
        None => {
          self.unsaved_chunks.set(key, { cx, cz, revision, payload })
          on_done(Unsaved(revision~, unchanged=false))
        }
      }
      @jweb.AbortHandle::noop()
    }
    None => {
      on_done(Failed(AuthorityUnavailable("world not opened: " + world_id)))
      @jweb.AbortHandle::noop()
    }
  }
}

///|
/// Writes atomic world metadata (e.g. migrated player/inventory/tod/moon/rev) for `world_id`.
pub fn[O, I : @jidb.IndexedDbPort] V3RegionStore::write_world_meta(
  self : V3RegionStore[O, I],
  world_id : String,
  bytes : Bytes,
  on_done : (Result[Unit, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  self.mem_meta.set(world_id, bytes)
  if self.idb.is_available() {
    self.idb.write_meta_bytes(world_id, bytes, on_done)
  } else {
    on_done(Ok(()))
    @jweb.AbortHandle::noop()
  }
}

///|
/// Reads world metadata for fresh readback verification.
pub fn[O, I : @jidb.IndexedDbPort] V3RegionStore::read_world_meta(
  self : V3RegionStore[O, I],
  world_id : String,
  on_done : (Result[Bytes?, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.idb.is_available() {
    self.idb.read_meta_bytes(world_id, on_done)
  } else {
    on_done(Ok(self.mem_meta.get(world_id)))
    @jweb.AbortHandle::noop()
  }
}

///|
pub fn[O, I : @jidb.IndexedDbPort] V3RegionStore::count_idb_chunks(
  self : V3RegionStore[O, I],
  on_done : (Result[Int, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  self.idb.count_all(on_done)
}

///|
pub fn[O : @jopfs.OpfsPort, I] V3RegionStore::quarantined(
  self : V3RegionStore[O, I],
  world_id : String,
) -> Array[@jopfs.QuarantinedSlot] {
  @jopfs.OpfsPort::quarantined(self.opfs, world_id)
}

///|
pub fn[O : @jopfs.OpfsPort, I] V3RegionStore::close(
  self : V3RegionStore[O, I],
) -> Unit {
  @jopfs.OpfsPort::close(self.opfs)
}
