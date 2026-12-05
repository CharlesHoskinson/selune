///|
/// Unified SelûneCraft v3 Region Store (`SWB3-061`, `SWB3-033`..`SWB3-045`, `SC3-A-013`).
/// Pure-MoonBit replacement for `games/selunecraft/web/opfs_regions.js` (819 LOC).

///|
pub struct V3RegionStore[O, I] {
  priv opfs : O
  priv idb : IdbFallbackAdapter[I]
  priv authorities : AuthorityRegistry
  priv mut active_world : String
  priv mut active_authority : @jopfs.StorageAuthority?
  priv unsaved_chunks : Map[String, @jopfs.ChunkRecord]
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
/// Opens `world_id`, probing OPFS -> IDB -> Unsaved on creation (`SWB3-044`)
/// and refusing writable access on reopen if the recorded authority is unavailable (`SWB3-045`).
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3RegionStore::open_world(
  self : V3RegionStore[O, I],
  world_id : String,
  on_done : (Result[@jopfs.StorageAuthority, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  self.active_world = world_id
  self.active_authority = None
  @jopfs.OpfsPort::open_world(self.opfs, world_id, fn(opfs_res) {
    let opfs_ok = match opfs_res {
      Ok(OpfsAuthority) => true
      _ => false
    }
    let _ = self.idb.open_and_probe("world:" + world_id, fn(idb_res) {
      let idb_ok = idb_res is Ok(_)
      match self.authorities.check_reopen(world_id, opfs_ok, idb_ok) {
        Ok(chosen) => {
          self.active_authority = Some(chosen)
          on_done(Ok(chosen))
        }
        Err(e) => {
          self.active_authority = None
          on_done(Err(e))
        }
      }
    })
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
      let key = world_id + ":" + @jopfs.chunk_coord_key(cx, cz)
      match self.unsaved_chunks.get(key) {
        Some(existing) =>
          if revision < existing.revision {
            on_done(RejectedStale(durable_revision=existing.revision))
          } else if revision == existing.revision {
            if @jopfs.bytes_equal(existing.payload, payload) {
              on_done(Durable(revision=existing.revision, unchanged=true))
            } else {
              on_done(RejectedConflict(durable_revision=existing.revision))
            }
          } else {
            self.unsaved_chunks.set(key, { cx, cz, revision, payload })
            on_done(Durable(revision~, unchanged=false))
          }
        None => {
          self.unsaved_chunks.set(key, { cx, cz, revision, payload })
          on_done(Durable(revision~, unchanged=false))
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
