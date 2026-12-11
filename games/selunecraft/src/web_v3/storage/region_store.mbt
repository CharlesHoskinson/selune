///|
/// Unified SelûneCraft v3 Region Store (`SWB3-061`, `SWB3-033`..`SWB3-045`, `SC3-A-013`).
/// Fail-closed authority verification (`Audit P0-2`, `Audit P2-15`):
/// - Existing-world reopen FAILS CLOSED (`AuthorityMetadataUnavailable`) whenever
///   authority metadata cannot be read (e.g. OPFS restored + IDB denied NEVER
///   silently picks OPFS and hides IDB chunks!).
/// - New-world authority is published ONLY after its durable metadata write commits.
/// - `UnsavedAuthority` returns `Unsaved` (never `Durable`) and never fakes durable metadata.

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
pub fn[O, I] V3RegionStore::set_fail_next_authority_write(
  self : V3RegionStore[O, I],
  fail : Bool,
) -> Unit {
  self.idb.set_fail_next_authority_write(fail)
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
/// Opens `world_id` with strict fail-closed authority verification (`Audit P0-1`, `Audit P0-2`, `Audit P2-6`, `Audit P2-15`):
/// - When `create_new=false` and `migrate_legacy=false` (default existing-world reopen),
///   if authority metadata is missing (`Ok(None)`), unreadable (`!idb_ok`), or malformed (`Err`),
///   FAILS CLOSED leaving both OPFS and IDB untouched!
/// - Only `create_new=true` or explicit `migrate_legacy=true` may initialize a new authority.
/// - Durable worlds (`OpfsAuthority` or `IndexedDbAuthority`) publish into `AuthorityRegistry`
///   ONLY AFTER `write_persisted_authority` commits `Ok(())`.
/// - Only admits `UnsavedAuthority` when `create_new=true` and BOTH OPFS & IDB are unavailable.
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3RegionStore::open_world(
  self : V3RegionStore[O, I],
  world_id : String,
  create_new? : Bool = false,
  migrate_legacy? : Bool = false,
  on_done : (Result[@jopfs.StorageAuthority, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  self.active_world = world_id
  self.active_authority = None
  let allow_init = create_new || migrate_legacy
  let finalize_choice = fn(opfs_ok : Bool, idb_ok : Bool) {
    match self.authorities.check_reopen(world_id, opfs_ok, idb_ok) {
      Err(e) => {
        self.active_authority = None
        on_done(Err(e))
      }
      Ok((chosen, is_new)) =>
        if !is_new {
          self.active_authority = Some(chosen)
          on_done(Ok(chosen))
        } else if !allow_init {
          self.active_authority = None
          on_done(
            Err(
              AuthorityMetadataUnavailable(
                "missing persisted authority record on existing-world reopen: " +
                world_id,
              ),
            ),
          )
        } else {
          match chosen {
            UnsavedAuthority =>
              if create_new {
                self.authorities.record(world_id, UnsavedAuthority)
                self.active_authority = Some(UnsavedAuthority)
                on_done(Ok(UnsavedAuthority))
              } else {
                self.active_authority = None
                on_done(
                  Err(
                    AuthorityMetadataUnavailable(
                      "cannot reopen or migrate world without durable storage authority: " +
                      world_id,
                    ),
                  ),
                )
              }
            OpfsAuthority | IndexedDbAuthority => {
              // Publish durable authority ONLY AFTER metadata commit succeeds (`Audit P2-15`)!
              let _ = self.idb.write_persisted_authority(world_id, chosen, fn(
                wres,
              ) {
                match wres {
                  Ok(_) => {
                    self.authorities.record(world_id, chosen)
                    self.active_authority = Some(chosen)
                    on_done(Ok(chosen))
                  }
                  Err(err) => {
                    self.active_authority = None
                    on_done(Err(err))
                  }
                }
              })
            }
          }
        }
    }
  }
  self.idb.open_and_probe("world:" + world_id, fn(idb_res) {
    let idb_ok = idb_res is Ok(_)
    if !idb_ok {
      // Metadata store is unavailable/denied (`Audit P0-2`)!
      match self.authorities.get(world_id) {
        Some(UnsavedAuthority) => {
          self.active_authority = Some(UnsavedAuthority)
          on_done(Ok(UnsavedAuthority))
        }
        Some(IndexedDbAuthority) => {
          self.active_authority = None
          on_done(
            Err(
              AuthorityUnavailable(
                "recorded IndexedDB authority unavailable on reopen for " +
                world_id,
              ),
            ),
          )
        }
        Some(OpfsAuthority) => {
          // Already verified in this session's registry: check OPFS directly
          let _ = @jopfs.OpfsPort::open_world(self.opfs, world_id, fn(ores) {
            let opfs_ok = match ores {
              Ok(OpfsAuthority) => true
              _ => false
            }
            finalize_choice(opfs_ok, false)
          })
        }
        None =>
          if create_new {
            // New world creation when IDB is unavailable: probe OPFS; if OPFS is available,
            // we STILL cannot persist authority metadata (`Audit P2-15`), so fail closed unless
            // BOTH OPFS and IDB are unavailable (explicit UnsavedAuthority).
            let _ = @jopfs.OpfsPort::open_world(self.opfs, world_id, fn(ores) {
              let opfs_ok = match ores {
                Ok(OpfsAuthority) => true
                _ => false
              }
              if opfs_ok {
                self.active_authority = None
                on_done(
                  Err(
                    AuthorityMetadataUnavailable(
                      "cannot persist OPFS authority metadata while IDB metadata store is unavailable: " +
                      world_id,
                    ),
                  ),
                )
              } else {
                finalize_choice(false, false)
              }
            })
          } else {
            // Existing-world reopen with unreadable authority metadata -> FAIL CLOSED (`Audit P0-2`)!
            self.active_authority = None
            on_done(
              Err(
                AuthorityMetadataUnavailable(
                  "cannot verify recorded world authority while metadata store is unavailable: " +
                  world_id,
                ),
              ),
            )
          }
      }
      return
    }
    let proceed_with_opfs = fn() {
      match self.authorities.get(world_id) {
        Some(IndexedDbAuthority) => finalize_choice(false, true)
        Some(UnsavedAuthority) => finalize_choice(false, true)
        _ => {
          let _ = @jopfs.OpfsPort::open_world(self.opfs, world_id, fn(
            opfs_res,
          ) {
            let opfs_ok = match opfs_res {
              Ok(OpfsAuthority) => true
              _ => false
            }
            finalize_choice(opfs_ok, true)
          })
        }
      }
    }
    if self.authorities.get(world_id) is None {
      let _ = self.idb.read_persisted_authority(world_id, fn(persisted_res) {
        match persisted_res {
          Err(AuthorityMetadataMalformed(msg)) => {
            self.active_authority = None
            on_done(Err(AuthorityMetadataMalformed(msg)))
          }
          Err(e) => {
            self.active_authority = None
            on_done(
              Err(
                AuthorityMetadataUnavailable(
                  "failed to read persisted authority metadata: " +
                  @debug.to_string(e),
                ),
              ),
            )
          }
          Ok(Some(saved_auth)) => {
            self.authorities.hydrate_persisted(world_id, saved_auth)
            proceed_with_opfs()
          }
          Ok(None) =>
            if allow_init {
              proceed_with_opfs()
            } else {
              // Existing-world reopen with missing persisted authority -> FAIL CLOSED (`Audit P0-1`)!
              // Leaves BOTH OPFS and IDB completely untouched.
              self.active_authority = None
              on_done(
                Err(
                  AuthorityMetadataUnavailable(
                    "missing persisted authority record on existing-world reopen: " +
                    world_id,
                  ),
                ),
              )
            }
        }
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
/// Writes durable world metadata (player/inventory/tod/moon/rev) into IndexedDB.
/// NEVER fakes durable verification in a memory-only map (`Audit P2-14`)!
pub fn[O, I : @jidb.IndexedDbPort] V3RegionStore::write_world_meta(
  self : V3RegionStore[O, I],
  world_id : String,
  bytes : Bytes,
  on_done : (Result[Unit, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  match self.active_authority {
    Some(OpfsAuthority) | Some(IndexedDbAuthority) =>
      if self.idb.is_available() {
        self.idb.write_meta_bytes(world_id, bytes, on_done)
      } else {
        on_done(
          Err(
            AuthorityMetadataUnavailable(
              "durable metadata store unavailable for " + world_id,
            ),
          ),
        )
        @jweb.AbortHandle::noop()
      }
    _ => {
      on_done(
        Err(
          AuthorityUnavailable(
            "durable world metadata requires OPFS or IndexedDB authority: " +
            world_id,
          ),
        ),
      )
      @jweb.AbortHandle::noop()
    }
  }
}

///|
/// Reads durable world metadata for fresh readback verification (`Audit P2-14`).
pub fn[O, I : @jidb.IndexedDbPort] V3RegionStore::read_world_meta(
  self : V3RegionStore[O, I],
  world_id : String,
  on_done : (Result[Bytes?, @jopfs.OpfsError]) -> Unit,
) -> @jweb.AbortHandle {
  match self.active_authority {
    Some(OpfsAuthority) | Some(IndexedDbAuthority) =>
      if self.idb.is_available() {
        self.idb.read_meta_bytes(world_id, on_done)
      } else {
        on_done(
          Err(
            AuthorityMetadataUnavailable(
              "durable metadata store unavailable for " + world_id,
            ),
          ),
        )
        @jweb.AbortHandle::noop()
      }
    _ => {
      on_done(
        Err(
          AuthorityUnavailable(
            "durable world metadata requires OPFS or IndexedDB authority: " +
            world_id,
          ),
        ),
      )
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
