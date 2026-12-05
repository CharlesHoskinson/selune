///|
/// JS browser target `BrowserOpfsPort` thin WebIDL host adapter (`SWB3-033`..`SWB3-045`).
/// All `SCR3`/`SCC3` binary encoding, CRC32, quarantine, and revision comparison run in
/// pure MoonBit (`codec.mbt`); only minimal WebIDL OPFS & Web Locks calls cross FFI.

///|
extern "js" fn js_opfs_is_available() -> Bool =
  #| () => Boolean(typeof navigator !== "undefined" && navigator.storage && typeof navigator.storage.getDirectory === "function")

///|
extern "js" fn js_opfs_open_regions_dir(
  world_id : String,
  on_ok : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (worldId, onOk, onErr) => {
  #|   if (typeof navigator === "undefined" || !navigator.storage || typeof navigator.storage.getDirectory !== "function") {
  #|     onErr("opfs_unavailable");
  #|     return;
  #|   }
  #|   const reg = (globalThis.__jv3_opfs = globalThis.__jv3_opfs || { next: 1, map: new Map(), locks: new Map() });
  #|   navigator.storage.getDirectory()
  #|     .then((root) => root.getDirectoryHandle("selunecraft-v3", { create: true }))
  #|     .then((app) => app.getDirectoryHandle(worldId, { create: true }))
  #|     .then((wdir) => wdir.getDirectoryHandle("regions", { create: true }))
  #|     .then((rdir) => { const id = reg.next++; reg.map.set(id, rdir); onOk(id); })
  #|     .catch((e) => onErr(String(e && e.message ? e.message : e)));
  #| }

///|
extern "js" fn js_opfs_read_file(
  dir_handle : Int,
  file_name : String,
  on_ok : (Bytes) -> Unit,
  on_missing : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (dh, fileName, onOk, onMissing, onErr) => {
  #|   const reg = globalThis.__jv3_opfs;
  #|   const dir = reg ? reg.map.get(dh) : null;
  #|   if (!dir) { onErr("dir_handle_missing"); return; }
  #|   dir.getFileHandle(fileName, { create: false })
  #|     .then((fh) => fh.getFile())
  #|     .then((f) => f.arrayBuffer())
  #|     .then((ab) => onOk(new Uint8Array(ab)))
  #|     .catch((e) => {
  #|       if (e && (e.name === "NotFoundError" || e.code === 8)) onMissing();
  #|       else onErr(String(e && e.message ? e.message : e));
  #|     });
  #| }

///|
/// Writes `encoded` via `createWritable()` -> `write()` (guarded by `pre_commit_ms`) ->
/// disarms timer before `close()` -> fresh `getFileHandle()` + `arrayBuffer()` readback
/// while the caller still holds the canonical region Web Lock (`SWB3-036`, `SWB3-037`, `SWB3-039`).
extern "js" fn js_opfs_write_and_readback(
  dir_handle : Int,
  file_name : String,
  encoded : Bytes,
  pre_commit_ms : Int,
  on_readback : (Bytes) -> Unit,
  on_timeout : (String) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (dh, fileName, encoded, preCommitMs, onReadback, onTimeout, onErr) => {
  #|   const reg = globalThis.__jv3_opfs;
  #|   const dir = reg ? reg.map.get(dh) : null;
  #|   if (!dir) { onErr("dir_handle_missing"); return; }
  #|   const ms = preCommitMs > 0 ? preCommitMs : 15000;
  #|   let aborted = false;
  #|   let committed = false;
  #|   let writable = null;
  #|   const timer = setTimeout(() => {
  #|     if (committed || aborted) return;
  #|     aborted = true;
  #|     if (writable && typeof writable.abort === "function") {
  #|       writable.abort().catch(() => {});
  #|     }
  #|     onTimeout("pre_commit_timeout:" + fileName);
  #|   }, ms);
  #|   (async () => {
  #|     try {
  #|       const fh = await dir.getFileHandle(fileName, { create: true });
  #|       if (aborted) return;
  #|       writable = await fh.createWritable();
  #|       if (aborted) { await writable.abort().catch(() => {}); return; }
  #|       await writable.write(encoded.slice());
  #|       if (aborted) { await writable.abort().catch(() => {}); return; }
  #|       committed = true;
  #|       clearTimeout(timer);
  #|       await writable.close();
  #|       const freshFh = await dir.getFileHandle(fileName, { create: false });
  #|       const freshFile = await freshFh.getFile();
  #|       const freshAb = await freshFile.arrayBuffer();
  #|       onReadback(new Uint8Array(freshAb));
  #|     } catch (e) {
  #|       clearTimeout(timer);
  #|       if (!committed && writable && typeof writable.abort === "function") {
  #|         await writable.abort().catch(() => {});
  #|       }
  #|       if (!aborted) onErr(String(e && e.message ? e.message : e));
  #|     }
  #|   })();
  #| }

///|
/// Acquires canonical Web Lock (with fallback module-level string queue) guarded by `waiter_ms`.
/// Calls `on_acquired(release_fn)` and holds lock until `release_fn()` runs (`SWB3-035`, `SWB3-037`, `SWB3-038`).
extern "js" fn js_opfs_with_lock(
  lock_key : String,
  waiter_ms : Int,
  on_acquired : (() -> Unit) -> Unit,
  on_waiter_timeout : (String) -> Unit,
) -> Int =
  #| (key, waiterMs, onAcquired, onWaiterTimeout) => {
  #|   const reg = (globalThis.__jv3_opfs = globalThis.__jv3_opfs || { next: 1, map: new Map(), locks: new Map() });
  #|   const ms = waiterMs > 0 ? waiterMs : 15000;
  #|   let cancelled = false;
  #|   const ac = typeof AbortController === "function" ? new AbortController() : null;
  #|   const timer = setTimeout(() => {
  #|     if (cancelled) return;
  #|     cancelled = true;
  #|     if (ac) ac.abort();
  #|     onWaiterTimeout("waiter_timeout:" + key);
  #|   }, ms);
  #|   const cancelId = reg.next++;
  #|   reg.map.set(cancelId, () => {
  #|     if (!cancelled) { cancelled = true; clearTimeout(timer); if (ac) ac.abort(); }
  #|   });
  #|   const runBody = () => new Promise((resolve) => {
  #|     clearTimeout(timer);
  #|     reg.map.delete(cancelId);
  #|     if (cancelled) { resolve(); return; }
  #|     let released = false;
  #|     const release = () => { if (!released) { released = true; resolve(); } };
  #|     onAcquired(release);
  #|   });
  #|   if (typeof navigator !== "undefined" && navigator.locks && typeof navigator.locks.request === "function") {
  #|     const opts = ac ? { signal: ac.signal } : {};
  #|     navigator.locks.request(key, opts, runBody).catch(() => {});
  #|   } else {
  #|     const prev = reg.locks.get(key) || Promise.resolve();
  #|     const next = prev.then(runBody, runBody);
  #|     const tail = next.then(
  #|       () => { if (reg.locks.get(key) === tail) reg.locks.delete(key); },
  #|       () => { if (reg.locks.get(key) === tail) reg.locks.delete(key); }
  #|     );
  #|     reg.locks.set(key, tail);
  #|   }
  #|   return cancelId;
  #| }

///|
extern "js" fn js_opfs_cancel_waiter(cancel_id : Int) -> Unit =
  #| (id) => {
  #|   const reg = globalThis.__jv3_opfs;
  #|   const fn = reg ? reg.map.get(id) : null;
  #|   if (typeof fn === "function") { reg.map.delete(id); fn(); }
  #| }

///|
extern "js" fn js_opfs_release_handle(handle : Int) -> Unit =
  #| (h) => { const reg = globalThis.__jv3_opfs; if (reg) reg.map.delete(h); }

///|
pub struct BrowserOpfsPort {
  priv arena : @arena.StagingArena
  priv waiter_deadline_ms : Int64
  priv pre_commit_deadline_ms : Int64
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv world_dirs : Map[String, Int]
  priv world_quarantined : Map[String, Array[QuarantinedSlot]]
}

///|
pub fn BrowserOpfsPort::new_headless(
  arena : @arena.StagingArena,
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
) -> BrowserOpfsPort {
  {
    arena,
    waiter_deadline_ms,
    pre_commit_deadline_ms,
    inst_id: 0,
    bootstrapped: false,
    disposed: false,
    world_dirs: {},
    world_quarantined: {},
  }
}

///|
pub fn BrowserOpfsPort::bootstrap(self : BrowserOpfsPort, inst_id : Int) -> Unit {
  if !self.disposed && inst_id > 0 {
    self.inst_id = inst_id
    self.bootstrapped = true
  }
}

///|
pub fn BrowserOpfsPort::is_live(self : BrowserOpfsPort) -> Bool {
  self.bootstrapped &&
  self.inst_id > 0 &&
  !self.disposed &&
  !self.arena.is_disposed()
}

///|
pub fn BrowserOpfsPort::dispose_port(self : BrowserOpfsPort) -> Unit {
  self.disposed = true
  self.bootstrapped = false
  self.world_dirs.each(fn(_k, h) { js_opfs_release_handle(h) })
  self.world_dirs.clear()
}

///|
pub fn BrowserOpfsPort::waiter_deadline_ms(self : BrowserOpfsPort) -> Int64 {
  self.waiter_deadline_ms
}

///|
pub fn BrowserOpfsPort::pre_commit_deadline_ms(
  self : BrowserOpfsPort,
) -> Int64 {
  self.pre_commit_deadline_ms
}

///|
fn BrowserOpfsPort::record_quarantined(
  self : BrowserOpfsPort,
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
    arr.push(list[i])
  }
}

///|
fn BrowserOpfsPort::ensure_dir(
  self : BrowserOpfsPort,
  world_id : String,
  on_ok : (Int) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  if !self.is_live() {
    on_err(UnsupportedTarget("NotBootstrapped"))
    return
  }
  match self.world_dirs.get(world_id) {
    Some(h) => on_ok(h)
    None =>
      js_opfs_open_regions_dir(
        world_id,
        fn(h) {
          self.world_dirs.set(world_id, h)
          on_ok(h)
        },
        fn(msg) { on_err(AuthorityUnavailable(msg)) },
      )
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with open_world(self, world_id, on_done) {
  if !self.is_live() {
    on_done(Err(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  if !js_opfs_is_available() {
    on_done(Err(AuthorityUnavailable("OPFS unavailable in host")))
    return @web.AbortHandle::noop()
  }
  self.ensure_dir(
    world_id,
    fn(_h) { on_done(Ok(OpfsAuthority)) },
    fn(e) { on_done(Err(e)) },
  )
  @web.AbortHandle::noop()
}

///|
pub impl OpfsPort for BrowserOpfsPort with load_region(
  self,
  world_id,
  rx,
  rz,
  on_done,
) {
  if !self.is_live() {
    on_done(Err(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  let key = canonical_lock_key(world_id, rx, rz)
  let file_name = region_file_name(rx, rz)
  let cid = js_opfs_with_lock(
    key,
    self.waiter_deadline_ms.to_int(),
    fn(release) {
      self.ensure_dir(
        world_id,
        fn(dh) {
          js_opfs_read_file(
            dh,
            file_name,
            fn(raw) {
              let res = if raw.length() == 0 {
                Ok({ rx, rz, chunks: [], quarantined: [] })
              } else {
                decode_region(raw, expected_rx=Some(rx), expected_rz=Some(rz))
              }
              match res {
                Ok(reg) => self.record_quarantined(world_id, reg.quarantined)
                Err(_) => ()
              }
              release()
              on_done(res)
            },
            fn() {
              release()
              on_done(Ok({ rx, rz, chunks: [], quarantined: [] }))
            },
            fn(msg) {
              release()
              on_done(Err(IoFailure(msg)))
            },
          )
        },
        fn(e) {
          release()
          on_done(Err(e))
        },
      )
    },
    fn(msg) { on_done(Err(WaiterTimeout(msg))) },
  )
  @web.AbortHandle::new(fn() { js_opfs_cancel_waiter(cid) })
}

///|
pub impl OpfsPort for BrowserOpfsPort with read_chunk(
  self,
  world_id,
  cx,
  cz,
  on_done,
) {
  let rc = region_of(cx, cz)
  OpfsPort::load_region(self, world_id, rc.rx, rc.rz, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(reg) => {
        for i = 0; i < reg.chunks.length(); i = i + 1 {
          if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
            on_done(Ok(Found(reg.chunks[i])))
            return
          }
        }
        for i = 0; i < reg.quarantined.length(); i = i + 1 {
          if reg.quarantined[i].cx == cx && reg.quarantined[i].cz == cz {
            on_done(Ok(Quarantined(reg.quarantined[i])))
            return
          }
        }
        on_done(Ok(Missing))
      }
    }
  })
}

///|
pub impl OpfsPort for BrowserOpfsPort with write_chunk(
  self,
  world_id,
  cx,
  cz,
  revision,
  payload,
  on_done,
) {
  if !self.is_live() {
    on_done(Failed(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  let rc = region_of(cx, cz)
  let key = canonical_lock_key(world_id, rc.rx, rc.rz)
  let file_name = region_file_name(rc.rx, rc.rz)
  let cid = js_opfs_with_lock(
    key,
    self.waiter_deadline_ms.to_int(),
    fn(release) {
      self.ensure_dir(
        world_id,
        fn(dh) {
          let finish_with_region = fn(reg : DecodedRegion) {
            let mut existing_idx = -1
            for i = 0; i < reg.chunks.length(); i = i + 1 {
              if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
                existing_idx = i
                break
              }
            }
            if existing_idx >= 0 {
              let existing = reg.chunks[existing_idx]
              if revision < existing.revision {
                release()
                on_done(RejectedStale(durable_revision=existing.revision))
                return
              }
              if revision == existing.revision {
                release()
                if bytes_equal(existing.payload, payload) {
                  on_done(Durable(revision=existing.revision, unchanged=true))
                } else {
                  on_done(RejectedConflict(durable_revision=existing.revision))
                }
                return
              }
              reg.chunks[existing_idx] = { cx, cz, revision, payload }
            } else {
              reg.chunks.push({ cx, cz, revision, payload })
            }
            let kept_q : Array[QuarantinedSlot] = []
            for i = 0; i < reg.quarantined.length(); i = i + 1 {
              let q = reg.quarantined[i]
              if !(q.cx == cx && q.cz == cz) {
                kept_q.push(q)
              }
            }
            match
              encode_region(rc.rx, rc.rz, reg.chunks, quarantined=kept_q) {
              Err(e) => {
                release()
                on_done(Failed(e))
              }
              Ok(encoded) =>
                js_opfs_write_and_readback(
                  dh,
                  file_name,
                  encoded,
                  self.pre_commit_deadline_ms.to_int(),
                  fn(fresh_raw) {
                    let outcome = match
                      decode_region(
                        fresh_raw,
                        expected_rx=Some(rc.rx),
                        expected_rz=Some(rc.rz),
                      ) {
                      Err(e) => Failed(ReadbackMismatch(@debug.to_string(e)))
                      Ok(fresh_reg) => {
                        let mut verified = false
                        for i = 0; i < fresh_reg.chunks.length(); i = i + 1 {
                          let rec = fresh_reg.chunks[i]
                          if rec.cx == cx &&
                            rec.cz == cz &&
                            rec.revision == revision &&
                            bytes_equal(rec.payload, payload) {
                            verified = true
                            break
                          }
                        }
                        if verified {
                          Durable(revision~, unchanged=false)
                        } else {
                          Failed(
                            ReadbackMismatch("fresh OPFS readback mismatch"),
                          )
                        }
                      }
                    }
                    release()
                    on_done(outcome)
                  },
                  fn(msg) {
                    release()
                    on_done(Failed(LockTimeout(msg)))
                  },
                  fn(msg) {
                    release()
                    on_done(Failed(IoFailure(msg)))
                  },
                )
            }
          }
          js_opfs_read_file(
            dh,
            file_name,
            fn(raw) {
              if raw.length() == 0 {
                finish_with_region({
                  rx: rc.rx,
                  rz: rc.rz,
                  chunks: [],
                  quarantined: [],
                })
              } else {
                match
                  decode_region(
                    raw,
                    expected_rx=Some(rc.rx),
                    expected_rz=Some(rc.rz),
                  ) {
                  Err(e) => {
                    release()
                    on_done(Failed(e))
                  }
                  Ok(reg) => {
                    self.record_quarantined(world_id, reg.quarantined)
                    finish_with_region(reg)
                  }
                }
              }
            },
            fn() {
              finish_with_region({
                rx: rc.rx,
                rz: rc.rz,
                chunks: [],
                quarantined: [],
              })
            },
            fn(msg) {
              release()
              on_done(Failed(IoFailure(msg)))
            },
          )
        },
        fn(e) {
          release()
          on_done(Failed(e))
        },
      )
    },
    fn(msg) { on_done(Failed(WaiterTimeout(msg))) },
  )
  @web.AbortHandle::new(fn() { js_opfs_cancel_waiter(cid) })
}

///|
pub impl OpfsPort for BrowserOpfsPort with quarantined(self, world_id) {
  match self.world_quarantined.get(world_id) {
    Some(list) => list.copy()
    None => []
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with close(self) {
  self.dispose_port()
}

///|
pub fn BrowserOpfsPort::open_world(
  self : BrowserOpfsPort,
  world_id : String,
  on_done : (Result[StorageAuthority, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::open_world(self, world_id, on_done)
}

///|
pub fn BrowserOpfsPort::read_chunk(
  self : BrowserOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[ChunkReadOutcome, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::read_chunk(self, world_id, cx, cz, on_done)
}

///|
pub fn BrowserOpfsPort::write_chunk(
  self : BrowserOpfsPort,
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
pub fn BrowserOpfsPort::load_region(
  self : BrowserOpfsPort,
  world_id : String,
  rx : Int,
  rz : Int,
  on_done : (Result[DecodedRegion, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::load_region(self, world_id, rx, rz, on_done)
}

///|
pub fn BrowserOpfsPort::quarantined(
  self : BrowserOpfsPort,
  world_id : String,
) -> Array[QuarantinedSlot] {
  OpfsPort::quarantined(self, world_id)
}

///|
pub fn BrowserOpfsPort::close(self : BrowserOpfsPort) -> Unit {
  OpfsPort::close(self)
}
